# -*- coding: utf-8 -*-
"""切分 84 款衣橱参考图并统一输出到 game/builds/art-work/outfit_refs/。

输入：
  - game/art/outfits/catalog.json                    84 款清单（ref_board 定位图板与排）
  - game/builds/表情包衣橱-01/来源索引.csv            批次 1 本地出处（直排 + 同款对照）
  - game/builds/表情包衣橱-02/来源索引.csv            批次 2 图板/排 -> 本地出处
  - game/builds/五小只服装转面-01/*.png              冬装/圣诞装五张四面稿（上下两排各 4 视图）

输出（每款独立标准命名，512x512 纯白底、留白居中）：
  - <id>.png          该款图板所在排的 4 视图 2x2 拼图
  - <id>_srcNN.png    该款对应的本地参考原图（catalog reference_images + 来源索引本地出处），逐张输出
  - index.json        每款 id / hero / name / rabbit_shared / ref_images / missing

用法：
  python -X utf8 tools/slice_outfit_refs.py [--dry-run]

说明：
  - GIF 取第一帧；带透明通道的图先合成到白底。
  - 图板按内容投影检测行/列边界，行内不足 4 格时按内部空隙再切分，
    仍不足 4 格则回退整幅均分并记入 missing。
  - 退出码非 0 表示存在「一款参考图都没有」的款式（覆盖率不足）。

依赖：Pillow、numpy（仅本地批处理使用，不进入游戏运行时）。
"""

from __future__ import annotations

import argparse
import csv
import datetime as _dt
import json
import os
import sys

import numpy as np
from PIL import Image

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

CATALOG_PATH = os.path.join(REPO, "game", "art", "outfits", "catalog.json")
CSV1_PATH = os.path.join(REPO, "game", "builds", "表情包衣橱-01", "来源索引.csv")
CSV2_PATH = os.path.join(REPO, "game", "builds", "表情包衣橱-02", "来源索引.csv")
DIR1 = os.path.join(REPO, "game", "builds", "表情包衣橱-01")
OUT_DIR = os.path.join(REPO, "game", "builds", "art-work", "outfit_refs")

CANVAS = 512          # 输出画布边长
TILE = CANVAS // 2    # 2x2 拼图单格
FIT_PAD = 10          # 拼图单格内留白
SRC_FIT = int(CANVAS * 0.92)  # 单图内容最大边（留白 4%）
VIEWS_PER_ROW = 4     # 每排 4 视图

# 内容检测：与图板背景色最大通道差超过该值视为内容
MASK_THR = 18
# 白底化：仅贴近背景色（dev<=6）的像素洗成纯白，6~10 窄过渡；
# 角色白色毛发与背景色差通常 >=15，不会被洗掉。
WHITE_LO, WHITE_HI = 6, 10


# ---------------------------------------------------------------- 基础工具

def load_rgb(path: str) -> Image.Image:
    """任意格式（含 GIF 首帧、带透明通道）读成 RGB，透明部分落在白底上。"""
    im = Image.open(path)
    try:
        im.seek(0)  # GIF 取第一帧
    except (AttributeError, EOFError):
        pass
    if im.mode in ("RGBA", "LA", "P") or "transparency" in im.info:
        im = im.convert("RGBA")
        base = Image.new("RGBA", im.size, (255, 255, 255, 255))
        base.alpha_composite(im)
        return base.convert("RGB")
    return im.convert("RGB")


def bg_color(arr: np.ndarray) -> np.ndarray:
    """用四角样本估计背景色。"""
    h, w, _ = arr.shape
    k = min(40, h // 4, w // 4)
    corners = np.concatenate([
        arr[:k, :k].reshape(-1, 3),
        arr[:k, -k:].reshape(-1, 3),
        arr[-k:, :k].reshape(-1, 3),
        arr[-k:, -k:].reshape(-1, 3),
    ])
    return np.median(corners, axis=0)


def whiten(arr: np.ndarray, bg: np.ndarray) -> np.ndarray:
    """背景软白底化：贴近背景色（dev<=WHITE_LO）的像素置纯白，
    dev>=WHITE_HI 的内容像素原样保留，两者之间线性过渡。"""
    dev = np.abs(arr - bg).max(axis=2, keepdims=True).astype(float)
    t = np.clip((WHITE_HI - dev) / (WHITE_HI - WHITE_LO), 0.0, 1.0)  # 1=背景, 0=内容
    out = 255.0 * t + arr * (1.0 - t)
    return np.rint(out).clip(0, 255).astype(np.uint8)


def content_bbox(arr: np.ndarray, bg: np.ndarray, thr: int = MASK_THR, pad: int = 0):
    """内容包围盒（相对背景色），pad 为外扩像素。"""
    mask = np.abs(arr - bg).max(axis=2) > thr
    ys, xs = np.where(mask)
    if len(xs) == 0:
        return None
    h, w, _ = arr.shape
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(w - 1, int(xs.max()) + pad)
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(h - 1, int(ys.max()) + pad)
    return x0, y0, x1, y1


def fit_paste(canvas: Image.Image, tile: Image.Image, box: int, ox: int, oy: int) -> None:
    """tile 缩放到 box 内（只缩不放）后，在 (ox,oy) 起始的区域内居中粘贴。"""
    w, h = tile.size
    scale = min(box / w, box / h, 1.0)
    if scale < 1.0:
        tile = tile.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS)
        w, h = tile.size
    canvas.paste(tile, (ox + (box - w) // 2, oy + (box - h) // 2))


def save_square(tile_img: Image.Image, path: str) -> None:
    """单图输出：内容缩放到 92% 内，512x512 纯白底居中。"""
    arr = np.asarray(tile_img).astype(int)
    bg = bg_color(arr)
    bbox = content_bbox(arr, bg, pad=8)
    canvas = Image.new("RGB", (CANVAS, CANVAS), (255, 255, 255))
    if bbox is not None:
        x0, y0, x1, y1 = bbox
        crop = Image.fromarray(whiten(arr[y0:y1 + 1, x0:x1 + 1], bg))
        fit_paste(canvas, crop, SRC_FIT, (CANVAS - SRC_FIT) // 2, (CANVAS - SRC_FIT) // 2)
    canvas.save(path, "PNG")


# ---------------------------------------------------------------- 图板切分

def bands_1d(proj: np.ndarray, merge_gap: int, min_run: int = 8):
    """一维投影 -> 内容区段 [(start,end), ...]。"""
    idx = np.where(proj)[0]
    if len(idx) == 0:
        return []
    runs = []
    s = p = idx[0]
    for i in idx[1:]:
        if i - p > merge_gap:
            runs.append((s, p))
            s = i
        p = i
    runs.append((s, p))
    return [(a, b) for a, b in runs if b - a + 1 >= min_run]


def internal_gaps(mask: np.ndarray, lo: int, hi: int, min_gap: int = 6):
    """mask[:, lo:hi] 列投影的最大空白隙列表（按宽度降序）。"""
    proj = mask[:, lo:hi + 1].any(axis=0)
    gaps = []
    run = None
    for x in range(lo, hi + 1):
        if not proj[x - lo]:
            if run is None:
                run = [x, x]
            else:
                run[1] = x
        else:
            if run is not None:
                if run[1] - run[0] + 1 >= min_gap:
                    gaps.append(tuple(run))
                run = None
    gaps.sort(key=lambda g: g[1] - g[0], reverse=True)
    return gaps


def split_to_cells(mask: np.ndarray, row_band, width: int, target: int = VIEWS_PER_ROW):
    """在行区段内切出 target 个列区段；不足时按最大内部空隙再分，仍不足回退均分。"""
    y0, y1 = row_band
    sub = mask[y0:y1 + 1]
    cells = bands_1d(sub.any(axis=0), merge_gap=18)
    # 超出 target 时合并最窄相邻段
    while len(cells) > target:
        widths = [b - a for a, b in cells]
        i = int(np.argmin([widths[i] + widths[i + 1] for i in range(len(cells) - 1)]))
        cells[i] = (cells[i][0], cells[i + 1][1])
        del cells[i + 1]
    # 不足 target 时按最大内部空隙递归再分
    while len(cells) < target:
        best = None  # (gap宽, 段序号, gap)
        for ci, (a, b) in enumerate(cells):
            for g in internal_gaps(sub, a, b):
                w = g[1] - g[0]
                if best is None or w > best[0]:
                    best = (w, ci, g)
        if best is None:
            break
        _, ci, (ga, gb) = best
        a, b = cells[ci]
        cut = (ga + gb) // 2
        cells[ci:ci + 1] = [(a, cut - 1), (cut + 1, b)]
    if len(cells) != target:
        # 回退：整幅均分 target 列
        step = width / target
        cells = [(round(i * step), round((i + 1) * step) - 1) for i in range(target)]
        fallback = True
    else:
        fallback = False
    return cells, fallback


def slice_board_row(board_path: str, row: int, expect_rows: int):
    """从图板取第 row 排的 4 个视图。

    返回 (tiles, warnings)：tiles 为 RGB Image 列表；warnings 为字符串列表。
    """
    im = load_rgb(board_path)
    arr = np.asarray(im).astype(int)
    h, w, _ = arr.shape
    bg = bg_color(arr)
    mask = np.abs(arr - bg).max(axis=2) > MASK_THR

    warnings = []
    rows = bands_1d(mask.any(axis=1), merge_gap=24)
    if len(rows) != expect_rows:
        step = h / expect_rows
        rows = [(round(i * step), round((i + 1) * step) - 1) for i in range(expect_rows)]
        warnings.append(f"行投影数 {len(rows)} 与预期 {expect_rows} 不符，已回退均分")
    if not (1 <= row <= len(rows)):
        return [], [f"排号 {row} 超出范围 1..{len(rows)}"]
    cells, fallback = split_to_cells(mask, rows[row - 1], w)
    if fallback:
        warnings.append("列投影不足 4 格且无可靠空隙，已回退均分")

    tiles = []
    for (x0, x1) in cells:
        x0c, x1c = max(0, x0 - 6), min(w - 1, x1 + 6)
        cell = arr[rows[row - 1][0]:rows[row - 1][1] + 1, x0c:x1c + 1]
        bbox = content_bbox(cell, bg, pad=0)
        if bbox is None:
            warnings.append("存在空视图格")
            tiles.append(None)
            continue
        cx0, cy0, cx1, cy1 = bbox
        crop = cell[cy0:cy1 + 1, cx0:cx1 + 1]
        tiles.append(Image.fromarray(whiten(crop, bg)))
    return tiles, warnings


def save_board_composite(tiles, path: str) -> None:
    """4 视图 2x2 拼成 512x512 白底图；缺失视图格画浅灰提示框。"""
    canvas = Image.new("RGB", (CANVAS, CANVAS), (255, 255, 255))
    box = TILE - FIT_PAD * 2
    for i, tile in enumerate(tiles[:VIEWS_PER_ROW]):
        ox = (i % 2) * TILE + FIT_PAD
        oy = (i // 2) * TILE + FIT_PAD
        if tile is None:
            continue
        fit_paste(canvas, tile, box, ox, oy)
    canvas.save(path, "PNG")


# ---------------------------------------------------------------- 来源索引

def read_csv2():
    """表情包衣橱-02：(图板,排) -> [本地出处, ...]（保序）。"""
    out = {}
    with open(CSV2_PATH, encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            key = (int(r["图板"]), int(r["排"]))
            out.setdefault(key, []).append(r["本地出处"])
    return out


def read_csv1():
    """表情包衣橱-01：返回 (direct, same_name)。

    direct: (板,排) -> [图册内文件, ...]
    same_name: (hero, name) -> [图册内文件/本地出处, ...]
    """
    direct, same = {}, {}
    with open(CSV1_PATH, encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            use, title = r["用途"].strip(), r["暂名"].strip()
            files = []
            for col in ("图册内文件", "本地出处或来图编号"):
                v = r.get(col, "").strip()
                if v:
                    files.append(v)
            m = None
            if use == "同款对照" and "·" in title:
                hero, name = title.split("·", 1)
                m = (hero.strip(), name.strip())
            elif len(use) >= 4 and use[:2].isdigit() and use[2:4] in ("上排", "下排"):
                direct.setdefault((int(use[:2]), 1 if use[2:4] == "上排" else 2), []).extend(files)
                continue
            if m:
                same.setdefault(m, []).extend(files)
    return direct, same


def resolve_path(p: str) -> str | None:
    """把索引里的相对路径解析到仓库内实际文件；无法解析返回 None。"""
    p = p.replace("\\", "/").strip()
    cand = [os.path.join(REPO, p)]
    if not p.startswith(("game/", "参考资料/")):
        cand.insert(0, os.path.join(DIR1, p))  # csv01 的 图册内文件 相对衣橱-01 目录
    for c in cand:
        if os.path.isfile(c):
            return os.path.normpath(c)
    return None


def is_path_like(p: str) -> bool:
    p = p.replace("\\", "/")
    root, ext = os.path.splitext(p)
    return bool(ext) and ext.lower() in (".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp")


# ---------------------------------------------------------------- 主流程

def collect_sources(outfit, csv1_direct, csv1_same, csv2_map):
    """汇总该款的本地参考原图：返回 (顺序路径列表, missing 列表)。"""
    rb = outfit["ref_board"]
    sources, missing = [], []
    seen = set()

    def add(path_str: str, origin: str):
        rp = resolve_path(path_str)
        if rp is not None:
            if rp not in seen:
                seen.add(rp)
                sources.append(rp)
        elif is_path_like(path_str) or path_str.startswith(("game/", "参考资料/")):
            if is_path_like(path_str):
                reason = f"{origin}：文件不存在"
            else:
                reason = f"{origin}：描述性引用（原图未单独归档为文件，参考由来图/对照补齐）"
            missing.append({"source": path_str, "reason": reason})

    # 1) catalog 引用图（冬装款里含原身与设计底稿；board_image 本身不作 src）
    for ref in outfit["ref_board"].get("reference_images", []):
        if ref == rb.get("board_image"):
            continue
        add(ref, "catalog.reference_images")

    # 2) 来源索引
    batch = outfit["batch"]
    if batch == 1:
        board, row = rb["board"], rb["row"]
        for f in csv1_direct.get((board, row), []):
            if is_path_like(f):
                add(f, "来源索引-01 直排行")
        for f in csv1_same.get((outfit["hero"], outfit["name"]), []):
            add(f, "来源索引-01 同款对照")
    elif batch == 2:
        board, row = rb["board"], rb["row"]
        for f in csv2_map.get((board, row), []):
            add(f, "来源索引-02 本地出处")
    # winter_christmas：catalog 引用已覆盖（原身 + 设计底稿），无来源索引
    return sources, missing


def main() -> int:
    ap = argparse.ArgumentParser(description="切分 84 款衣橱参考图")
    ap.add_argument("--dry-run", action="store_true", help="只统计与校验，不写文件")
    args = ap.parse_args()

    catalog = json.load(open(CATALOG_PATH, encoding="utf-8"))
    outfits = catalog["outfits"]
    csv1_direct, csv1_same = read_csv1()
    csv2_map = read_csv2()

    os.makedirs(OUT_DIR, exist_ok=True)
    if not args.dry_run:
        for name in os.listdir(OUT_DIR):
            if name.lower().endswith(".png") or name == "index.json":
                os.remove(os.path.join(OUT_DIR, name))

    # 预读图板预期行数（按 catalog 中该板最大排号）
    board_rows: dict[str, int] = {}
    for o in outfits:
        p = o["ref_board"]["board_image"]
        board_rows[p] = max(board_rows.get(p, 0), o["ref_board"]["row"])

    entries = []
    total_images = 0
    for o in outfits:
        oid = o["id"]
        rb = o["ref_board"]
        missing: list[dict] = []

        # 1) 图板排切片
        board_path = resolve_path(rb["board_image"])
        board_file = None
        if board_path is None:
            missing.append({"source": rb["board_image"], "reason": "图板文件不存在"})
        else:
            tiles, warns = slice_board_row(board_path, rb["row"], board_rows[rb["board_image"]])
            for wmsg in warns:
                missing.append({"source": rb["board_image"], "reason": wmsg})
            board_file = f"{oid}.png"
            if not args.dry_run:
                save_board_composite(tiles, os.path.join(OUT_DIR, board_file))

        # 2) 本地参考原图
        src_paths, miss2 = collect_sources(o, csv1_direct, csv1_same, csv2_map)
        missing.extend(miss2)
        src_files = []
        for i, sp in enumerate(src_paths, 1):
            fname = f"{oid}_src{i:02d}.png"
            if not args.dry_run:
                save_square(load_rgb(sp), os.path.join(OUT_DIR, fname))
            src_files.append(fname)

        ref_images = ([board_file] if board_file else []) + src_files
        total_images += len(ref_images)
        entries.append({
            "id": oid,
            "hero": o["hero"],
            "name": o["name"],
            "rabbit_shared": o["rabbit_shared"],
            "ref_images": ref_images,
            "missing": missing,
        })

    with_ref = sum(1 for e in entries if e["ref_images"])
    with_missing = sum(1 for e in entries if e["missing"])
    index = {
        "version": "1.0",
        "generated_at": _dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        "source_catalog": os.path.relpath(CATALOG_PATH, REPO).replace("\\", "/"),
        "canvas": {"size": CANVAS, "background": "#FFFFFF", "board_layout": "4视图2x2拼图", "gif": "取第一帧"},
        "summary": {
            "total_outfits": len(entries),
            "outfits_with_refs": with_ref,
            "total_images": total_images,
            "outfits_with_missing": with_missing,
        },
        "outfits": entries,
    }
    if not args.dry_run:
        with open(os.path.join(OUT_DIR, "index.json"), "w", encoding="utf-8") as f:
            json.dump(index, f, ensure_ascii=False, indent=2)

    # 汇报
    print(f"款式总数           : {len(entries)}")
    print(f"有参考图的款式     : {with_ref}")
    print(f"生成参考图总数     : {total_images}")
    print(f"带 missing 记录款式: {with_missing}")
    for e in entries:
        if e["missing"]:
            for m in e["missing"]:
                print(f"  [missing] {e['id']}: {m['source']} -> {m['reason']}")
    if with_ref < len(entries):
        for e in entries:
            if not e["ref_images"]:
                print(f"  [无参考图] {e['id']}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
