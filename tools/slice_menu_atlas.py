"""把菜单图集 0.png-3.png 精准切分为 100 张纯白底 512x512 单品图。

图集来自 docs/圣诞小屋/建模素材库.md 的 100 个品名，4 张图集每张 5x5、
从左到右从上到下排列。输出目录 game/builds/art-work/menu_items/，同时生成
index.json 记录每个单品的名称、来源格号、编号和输出路径。

用法::

    python -X utf8 tools/slice_menu_atlas.py [--check]
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import sys
import tempfile
from typing import Any

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ATLAS_DIR = ROOT / "docs" / "圣诞小屋" / "菜单图集"
DOC_PATH = ROOT / "docs" / "圣诞小屋" / "建模素材库.md"
OUT_DIR = ROOT / "game" / "builds" / "art-work" / "menu_items"
OUTPUT_PX = 512
GRID = 5
SHEETS = 4
EXPECTED_ITEMS = SHEETS * GRID * GRID
WHITE = (255, 255, 255)
PAPER_LEVEL = 250       # 原稿纸白约为 254，低于此值视为可见墨迹/色彩
BLEED_LEVEL = 235       # 明显有色渗透，需要裁掉


def parse_names(doc: Path = DOC_PATH) -> list[str]:
    """从建模素材库.md 的 ImageGen 原始提示按行序提取 100 个品名。"""
    text = doc.read_text(encoding="utf-8")
    blocks = text.split("```text")
    names: list[str] = []
    for block in blocks[1:1 + SHEETS]:
        body = block.split("```")[0]
        for line in body.splitlines():
            if "|" not in line:
                continue
            for part in line.split("|"):
                name = part.strip()
                if name:
                    names.append(name)
    if len(names) != EXPECTED_ITEMS:
        raise ValueError("品名数量不符：期望 %d，实际 %d" % (EXPECTED_ITEMS, len(names)))
    return names


def cell_slices(size: int, grid: int = GRID) -> list[tuple[int, int]]:
    """按最近整数均等切分，不产生缝隙或重叠。"""
    edges = [round(k * size / grid) for k in range(grid + 1)]
    return list(zip(edges[:-1], edges[1:]))


def content_bounds(cell: np.ndarray) -> tuple[int, int, int, int] | None:
    """找到单元格内真实插画内容的边界（去掉纸张与透色边缘）。"""
    dist = 255 - cell.min(axis=2)
    mask = dist > (255 - PAPER_LEVEL)
    ys, xs = np.where(mask)
    if len(xs) == 0:
        return None
    h, w = cell.shape[:2]

    # 沿四条边向内收缩明显透色的窄条（相邻格颜料渗透），避免把邻格残影切进来
    left, right, top, bottom = 0, w, 0, h
    strong = dist > (255 - BLEED_LEVEL)
    for x in range(min(20, w)):
        col = strong[:, x]
        if col.mean() > 0.09:
            left = x + 1
        else:
            break
    for x in range(min(20, w)):
        col = strong[:, w - 1 - x]
        if col.mean() > 0.09:
            right = w - 1 - x
        else:
            break
    for y in range(min(20, h)):
        row = strong[y, :]
        if row.mean() > 0.09:
            top = y + 1
        else:
            break
    for y in range(min(20, h)):
        row = strong[h - 1 - y, :]
        if row.mean() > 0.09:
            bottom = h - 1 - y
        else:
            break

    inner = mask[top:bottom, left:right]
    ys, xs = np.where(inner)
    if len(xs) == 0:
        return None
    return (left + int(xs.min()), top + int(ys.min()),
            left + int(xs.max()) + 1, top + int(ys.max()) + 1)


def make_tile(cell: Image.Image) -> tuple[Image.Image, dict[str, Any]]:
    """提取单品内容，按短边缩放到 75% 画布（约 384px）并白底居中。"""
    arr = np.asarray(cell.convert("RGB"))
    box = content_bounds(arr)
    if box is None:
        raise ValueError("单元格没有可检测内容")
    x0, y0, x1, y1 = box
    crop = cell.convert("RGB").crop((x0, y0, x1, y1))
    cw, ch = crop.size
    target = int(OUTPUT_PX * 0.75)
    scale = min(target / cw, target / ch)
    nw, nh = max(1, int(round(cw * scale))), max(1, int(round(ch * scale)))
    scaled = crop.resize((nw, nh), Image.Resampling.LANCZOS)

    # 纸白按亮度平滑推到纯白，保留水彩与墨线
    rgb = np.asarray(scaled).astype(np.float32)
    lo, hi = 242.0, 255.0
    t = np.clip((rgb - lo) / (hi - lo), 0.0, 1.0)
    rgb = rgb * (1.0 - t) + 255.0 * t
    scaled = Image.fromarray(np.clip(np.rint(rgb), 0, 255).astype(np.uint8), "RGB")

    tile = Image.new("RGB", (OUTPUT_PX, OUTPUT_PX), WHITE)
    px = (OUTPUT_PX - nw) // 2
    py = (OUTPUT_PX - nh) // 2
    tile.paste(scaled, (px, py))
    meta = {
        "content_box_in_cell": [x0, y0, x1, y1],
        "content_size_in_tile": [nw, nh],
        "content_offset_in_tile": [px, py],
    }
    return tile, meta


def atomic_write_png(image: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".png", dir=str(path.parent), delete=False) as f:
        tmp = Path(f.name)
    try:
        image.save(tmp, format="PNG", optimize=True)
        tmp.replace(path)
    finally:
        if tmp.exists():
            tmp.unlink()


def slice_all(atlas_dir: Path = ATLAS_DIR, out_dir: Path = OUT_DIR,
              doc_path: Path = DOC_PATH) -> dict[str, Any]:
    names = parse_names(doc_path)
    out_dir.mkdir(parents=True, exist_ok=True)
    entries: list[dict[str, Any]] = []
    for sheet in range(SHEETS):
        path = atlas_dir / ("%d.png" % sheet)
        if not path.is_file():
            raise FileNotFoundError("缺少图集: %s" % path)
        with Image.open(path) as im:
            atlas = im.convert("RGB")
        w, h = atlas.size
        if w != h:
            raise ValueError("图集必须是正方形: %s %s" % (path, atlas.size))
        xs = cell_slices(w)
        ys = cell_slices(h)
        for row in range(GRID):
            for col in range(GRID):
                index = sheet * GRID * GRID + row * GRID + col
                cell = atlas.crop((xs[col][0], ys[row][0], xs[col][1], ys[row][1]))
                tile, meta = make_tile(cell)
                filename = "%03d.png" % index
                atomic_write_png(tile, out_dir / filename)
                entries.append({
                    "index": index,
                    "id": "menu_item_%03d" % index,
                    "name": names[index],
                    "sheet": sheet,
                    "row": row,
                    "column": col,
                    "file": filename,
                    "path": "game/builds/art-work/menu_items/" + filename,
                    "size": [OUTPUT_PX, OUTPUT_PX],
                    "background": "#FFFFFF",
                    **meta,
                })
    index_doc = {
        "schema_version": 1,
        "source": "docs/圣诞小屋/建模素材库.md",
        "atlas_dir": "docs/圣诞小屋/菜单图集",
        "grid": [SHEETS, GRID, GRID],
        "output_size": [OUTPUT_PX, OUTPUT_PX],
        "count": len(entries),
        "items": entries,
    }
    index_path = out_dir / "index.json"
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=str(out_dir),
                                     suffix=".json", delete=False) as f:
        tmp = Path(f.name)
        json.dump(index_doc, f, ensure_ascii=False, indent=2)
    tmp.replace(index_path)
    return index_doc


def check_all(out_dir: Path = OUT_DIR, doc_path: Path = DOC_PATH) -> int:
    index_path = out_dir / "index.json"
    if not index_path.is_file():
        print("缺少 index.json", file=sys.stderr)
        return 1
    doc = json.loads(index_path.read_text(encoding="utf-8"))
    errors = []
    names = parse_names(doc_path)
    if doc.get("count") != EXPECTED_ITEMS or len(doc.get("items", [])) != EXPECTED_ITEMS:
        errors.append("条目数量不是 100")
    for entry in doc.get("items", []):
        p = out_dir / entry["file"]
        if not p.is_file():
            errors.append("缺少 " + str(p))
            continue
        with Image.open(p) as im:
            arr = np.asarray(im.convert("RGB"))
            if im.size != (OUTPUT_PX, OUTPUT_PX):
                errors.append("%s 尺寸不是 512x512" % p.name)
            if arr[0, 0].tolist() != [255, 255, 255] or arr[-1, -1].tolist() != [255, 255, 255]:
                errors.append("%s 边角不是纯白" % p.name)
            ox, oy = entry["content_offset_in_tile"]
            nw, nh = entry["content_size_in_tile"]
            if ox < 32 or oy < 32 or ox + nw > OUTPUT_PX - 32 or oy + nh > OUTPUT_PX - 32:
                errors.append("%s 留白不足或越界" % p.name)
            if (255 - arr.min(axis=2) > 16).sum() == 0:
                errors.append("%s 内容为空" % p.name)
        if entry["name"] != names[entry["index"]]:
            errors.append("%s 品名与素材库不一致" % p.name)
    if errors:
        for e in errors[:20]:
            print("CHECK_FAIL:", e, file=sys.stderr)
        return 1
    print("CHECK_OK: 100 张 512x512 纯白底单品图与 index.json 一致")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="切分菜单图集为 100 张单品 PNG")
    parser.add_argument("--atlas-dir", type=Path, default=ATLAS_DIR)
    parser.add_argument("--out-dir", type=Path, default=OUT_DIR)
    parser.add_argument("--doc", type=Path, default=DOC_PATH)
    parser.add_argument("--check", action="store_true", help="只校验已生成结果")
    args = parser.parse_args(argv)
    if args.check:
        return check_all(args.out_dir, args.doc)
    doc = slice_all(args.atlas_dir, args.out_dir, args.doc)
    print("SLICE_OK: %d 张 -> %s" % (doc["count"], args.out_dir))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
