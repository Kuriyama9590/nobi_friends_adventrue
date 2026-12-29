"""圣诞篇 Blender 原件离线交接。只接收指定目录中的数据，永不运行包内脚本。"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import stat
import struct
import tempfile
import zipfile
import zlib
from dataclasses import dataclass, field

if __package__:
    from .winter_workshop.layout import NATIVE_SHOPS, PLACES, TILED, classify
else:
    from winter_workshop.layout import NATIVE_SHOPS, PLACES, TILED, classify

ART = "artwork/winter"
BASE = ".asset-local/winter-sources"
STREET_ZIP = "winter-blender-20261226.zip"
DAILY_ZIP = "winter-library-20261227-lunch.zip"
LAYOUT_SHA = "a57d4f3dc97a0558a44ce54296722ab227e95598fca5c92178a05a2e8a6185f3"
DAILY_SHA = "311f4c730f634b3f979d6485a1a0d65978ee70516110971ed1756ff7409a3c86"
DAILY_NAMES = """garden park outing market furniture craft front_yard hearth_globe tableware
fair_food handgifts notions home_props tailor sleigh_props eve_props room_details street_parts
wardrobe terrace_lunch river_terrain snow_spruce winter_grove tea_foundation""".split()
SHELF = "library/shelf/daily_shelf.blend"
DAILY = {f"library/{name}.blend" for name in DAILY_NAMES} | {SHELF}
PROTECTED = {".gitignore", "README.md", "library/README.md", "library/archive.sha256",
             "library/planting.json", "library/river_terrain.md", "library/shelf/blender_assets.cats.txt"}
SUMS = "SHA256SUMS.txt"
INVENTORY = "exchange/inventory.json"
LAYOUT = "exchange/layout.json"
BANK = "exchange/layout.bin"
ASSEMBLIES = "exchange/assemblies.json"
CALLS = "exchange/calls.json"
EXCHANGE = {LAYOUT, BANK, INVENTORY, ASSEMBLIES, CALLS}
FIXED = EXCHANGE | {SUMS, "index.html"}
# 工作站包不一定带旧场景基线。仅接回固定数据文件；采集脚本只核验，不写出。
ORIGINAL = "exchange/original/"
SCENES = {ORIGINAL + name for name in ("district.scn", "rooms.scn", "winter_layout.res")}
CAPTURE = {ORIGINAL + stem + ".gd" for stem in (
    "winter_joinery winter_sun home_handmade shop_handmade snow_architecture toy_shopfront "
    "winter_shopfronts winter_stalls river_handmade bridge_handmade backyard_handmade "
    "yard_stage arcade_gallery listening_booth").split()}
ROOMS = 61
SHOPS = {f"shop_{n:02d}" for n in NATIVE_SHOPS}
KNOWN = SHOPS | set("house_bottom house_top house_bits house_linen facade garden "
                    "arcade_floor arcade_music arcade_shell north dining".split())
PATTERNS = ("rooms/{}.blend", "preview/{}.png", "records/{}.model.json", "records/{}.check.json")
PRIVATE = re.compile(r"winter-sources-([0-9a-f]{64})\.zip")
CHUNK = 1024 * 1024
MAX_FILE = 2048 * CHUNK
MAX_TOTAL = 8192 * CHUNK


class Problem(ValueError):
    """只放固定说明和经过白名单核实的相对路径，便于直接写入本机报告。"""


def require(ok, message):
    if not ok:
        raise Problem(message)


def _room(key):
    return isinstance(key, str) and (key in SHOPS or key in PLACES and key not in TILED
            or re.fullmatch(r"(?:background|buildings)_[pm]\d{2}_[pm]\d{2}", key, re.ASCII) is not None)


def _key(name):
    for template in PATTERNS:
        left, right = template.split("{}")
        if name.startswith(left) and name.endswith(right):
            key = name[len(left):-len(right)]
            if _room(key):
                return key
    return None


def _valid_name(name):
    # ZIP、清单和本机相对路径共用同一规则。拒绝 Windows 设备名、ADS、短名和路径别名。
    require(isinstance(name, str) and 0 < len(name) <= 240, "路径长度无效")
    for part in name.split("/"):
        require(re.fullmatch(r"[A-Za-z0-9_.-]+", part) and not part.endswith(".")
                and not re.fullmatch(r"(?i:CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])", part.split(".")[0]),
                "路径包含不安全的名称或层级")
    return name


def _regular(path, directory=False):
    info = path.lstat()
    require(not getattr(info, "st_file_attributes", 0) & 0x400 and
            (stat.S_ISDIR(info.st_mode) if directory else stat.S_ISREG(info.st_mode) and info.st_nlink == 1),
            "拒绝链接、重解析点、特殊文件或路径类型冲突")
    return info


def _root(path):
    root = Path(path).absolute()
    require(".." not in root.parts and not root.drive.startswith("\\\\"), "只接受本机项目目录")
    for parent in reversed((root, *root.parents)):
        _regular(parent, True)
    return root


def _path(root, rel, *, directory=False, create=False):
    """逐层 lstat，绝不通过 resolve 把链接转换成看似正常的路径。"""
    path = root
    parts = _valid_name(rel).split("/")
    for i, part in enumerate(parts):
        is_dir = directory or i < len(parts) - 1
        matches = [n for n in os.listdir(path) if n.rstrip(" .").casefold() == part.casefold()]
        require(not matches or matches == [part], f"本机名称大小写冲突 {rel}")
        path = path / part
        if not matches:
            if not create or not is_dir:
                return None
            path.mkdir()
        _regular(path, is_dir)
    return path


def _open(path):
    before = _regular(path)
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_BINARY", 0) | getattr(os, "O_NOFOLLOW", 0))
    handle = os.fdopen(fd, "rb")
    if not os.path.samestat(before, os.fstat(fd)):
        handle.close()
        raise Problem("读取期间文件被替换")
    return handle


def _small(path):
    require(path is not None and _regular(path).st_size <= 2 * CHUNK, "缺少清单或外部摘要，或文件过大")
    with _open(path) as stream:
        return stream.read(2 * CHUNK + 1)


def _sha(data):
    return hashlib.sha256(data).hexdigest()


def _digest(stream):
    stream.seek(0)
    sha = hashlib.sha256()
    for block in iter(lambda: stream.read(CHUNK), b""):
        sha.update(block)
    stream.seek(0)
    return sha.hexdigest()


def _json(data):
    def unique(pairs):
        result = {}
        for name, value in pairs:
            require(name not in result, "JSON 含同名字段")
            result[name] = value
        return result

    doc = json.loads(data.decode("utf-8-sig"), object_pairs_hook=unique)
    require(isinstance(doc, dict), "记录必须为 JSON 对象")
    return doc


def _encode(doc):
    return (json.dumps(doc, ensure_ascii=False, sort_keys=True, separators=(",", ":")) + "\n").encode()


@dataclass(frozen=True)
class Item:
    size: int
    sha256: str
    data: object = field(default=None, compare=False, repr=False)


def _text(value):
    return isinstance(value, str) and bool(value.strip())


def _number(value, minimum=0):
    return type(value) is int and value >= minimum


def _layout_rows(doc):
    # 仅在固定摘要通过后读取布局。沿用 layout.Layout 的顺序，角色占 UID 但没有母版。
    rows = []
    start = 0
    for row in doc["rows"]:
        count = row["count"]
        offset, length = row["buf"]
        require(_number(count, 1) and _number(offset) and length == count * 64
                and row["phase"] in {"base", "decor"}, "布局批次缓冲区不符")
        rows.append((classify(row["path"]), row["phase"], start, count, offset))
        start += count
    require(start == doc["count"], "布局实例总数不符")
    for path, kind, _, _ in doc["standalone"]:
        require(kind == "mesh", "独立网格类型不符")
        rows.append((classify(path), "native", start, 1, None))
        start += 1
    return rows


def _calls(doc):
    definitions = doc.get("definitions")
    calls = doc.get("calls")
    drift = doc.get("max_drift_m")
    require(isinstance(definitions, list) and definitions and isinstance(calls, dict) and calls
            and type(drift) in (int, float) and 0 <= drift <= 3e-5, "calls 缺少定义、调用表或对齐记录")
    labels = []
    for pair in definitions:
        require(isinstance(pair, list) and len(pair) == 2 and _text(pair[0]) and _number(pair[1], 1),
                "调用定义必须是名称和正整数序号")
        labels.append(f"{pair[0]}#{pair[1]}")
    require(len(set(labels)) == len(labels), "重复调用定义")
    # trace_blocks 只导出实际使用的定义。未被包装的基础零件允许空调用链。
    used, chains = set(), {}
    remaining = 128 * CHUNK  # 对应 assemblies.json 的来源文本上限，防止短下标展开成巨量文本。
    for raw, refs in calls.items():
        require(re.fullmatch(r"0|[1-9][0-9]{0,9}", raw) and isinstance(refs, list)
                and all(_number(i) and i < len(labels) for i in refs), "调用 UID 或定义下标无效")
        remaining -= sum(len(labels[i]) + 1 for i in refs)
        require(remaining >= 0, "调用链展开后超出装配表上限")
        used.update(refs)
        chains[int(raw)] = "/".join(labels[i] for i in refs)
    require(len(used) == len(labels), "调用定义未被引用")
    return {"layout": doc.get("layout"), "drift": drift, "chains": chains}


def _cross_check(files, keys):
    index = files[INVENTORY].data["files"] if INVENTORY in files else {}
    plans = files[ASSEMBLIES].data if ASSEMBLIES in files else {}
    calls = files[CALLS].data if CALLS in files else {}
    chains = calls.get("chains", {})
    if plans:
        require(len(plans["files"]) == ROOMS and KNOWN <= plans["files"].keys()
                and all(_room(k) for k in plans["files"]), "装配分区无效")
        if calls:
            require(_number(plans.get("matched")) and plans["matched"] == len(chains)
                    and type(plans.get("call_drift")) in (int, float) and plans["call_drift"] == calls["drift"],
                    "装配与调用对齐记录不符")
    # 对照真实布局的 UID 区间，不能仅凭文件数和每组数量相等接受串区或替换。
    owners = {}
    if LAYOUT in files and BANK in files and files[BANK].data is not None:
        tiles = files[BANK].data
        bases = 0
        batches = {}
        for name, phase, first, count, offset in files[LAYOUT].data["rows"]:
            if name == "actors":
                continue
            if name in TILED:
                name += tiles[offset] if offset is not None else "_p00_p00"
            batches[name] = batches.get(name, 0) + 1
            for uid in range(first, first + count):
                owners[uid] = name
                if phase == "base":
                    bases += 1
                    require(not calls or uid in chains, "基础批次缺少调用记录")
        require(not calls or len(chains) == bases, "调用表含非基础批次或角色")
        if index:
            require(index.keys() == batches.keys() and all(isinstance(index[k], dict)
                    and _number(index[k].get("batches"), 1) and index[k]["batches"] == n
                    for k, n in batches.items()), "布局与分区批次数不符")
    seen = set()
    for key in sorted(keys | plans.get("files", {}).keys()):
        model = f"records/{key}.model.json"
        check = f"records/{key}.check.json"
        report = files[model].data if model in files else None
        if report is not None:
            items = report.get("items")
            require(_text(report.get("title")) and _number(report.get("units"), 1) and isinstance(items, dict)
                    and len(items) == report["units"] and _number(report.get("parts"), 1),
                    f"建模报告缺少标题、分组或零件数 {model}")
            total = 0
            for n in range(len(items)):
                row = items.get(str(n))
                require(isinstance(row, list) and len(row) == 3 and _text(row[0]) and _text(row[1])
                        and _number(row[2], 1), f"建模报告整件条目无效 {model}")
                total += row[2]
            require(total == report["parts"], f"建模报告整件数与零件数不符 {model}")
            if check in files:
                require(_number(files[check].data.get("units"), 1)
                        and files[check].data["units"] == len(items), f"复开整件数不符 {check}")
        if not plans or key not in plans["files"]:
            continue
        plan = plans["files"][key]
        require(isinstance(plan, dict) and isinstance(plan.get("groups"), list) and plan["groups"]
                and isinstance(plan.get("source"), dict), f"装配分组或来源缺失 {key}")
        groups = plan["groups"]
        require(report is None or len(groups) == report["units"], f"装配分组总数不符 {key}")
        total = sources = 0
        for n, group in enumerate(groups):
            require(isinstance(group, list) and len(group) == 4, f"装配组结构无效 {key}")
            zone, title, ids, kinds = group
            require(_text(zone) and _text(title) and isinstance(ids, list) and ids
                    and isinstance(kinds, list) and kinds and all(map(_text, kinds)), f"装配组字段无效 {key}")
            require(report is None or report["items"][str(n)] == [zone, title, len(ids)],
                    f"整件名称、顺序或数量不符 {key}")
            total += len(ids)
            for uid in ids:
                require(_number(uid) and uid not in seen and (not owners or owners.get(uid) == key),
                        f"装配零件 UID 重复或不属于此分区 {key}")
                seen.add(uid)
                if chains.get(uid):
                    require(plan["source"].get(str(uid)) == chains[uid], f"装配来源与调用定义不符 {key}")
                    sources += 1
        require(not calls or len(plan["source"]) == sources, f"多余的装配来源 {key}")
        require(not index or isinstance(index[key], dict) and index[key].get("parts") == total,
                f"装配零件数与清单不符 {key}")
        if key == "dining":
            # tree_inventory.index() 单独读取此组每个零件的调用链。
            require(len(groups) > 30 and groups[30][:2] == ["静雪花园", "庭院花树"]
                    and (not calls or all(uid in chains for uid in groups[30][2])), "静雪花园花树分组与调用不符")
    if plans:
        require((not owners or len(seen) == len(owners)) and chains.keys() <= seen, "装配未覆盖全部静态零件或调用")


def _measure(name, stream, size, sink=None, *, layout=None):
    limit = 2 * CHUNK if name == SUMS else 128 * CHUNK if name.endswith(".json") else MAX_FILE
    require(0 < size <= limit, f"空文件或超出大小上限 {name}")
    sha = hashlib.sha256()
    raw = bytearray()
    total = 0
    # 只截取远景批次的首个变换，按 Layout 的 80 米分块规则还原分区。
    offsets, tail, tiles = [], b"", None
    if name == BANK and layout is not None and sink is None:
        offsets = sorted({off for kind, _, _, _, off in layout.data["rows"]
                          if kind in TILED and off is not None}, reverse=True)
        tiles = {}
    for block in iter(lambda: stream.read(CHUNK), b""):
        if not total and name.endswith(".blend"):
            require(block.startswith((b"BLENDER", b"\x1f\x8b", b"\x28\xb5\x2f\xfd")), f"母版文件头不符 {name}")
        if not total and name.endswith(".png"):
            require(block.startswith(b"\x89PNG\r\n\x1a\n"), f"预览文件头不符 {name}")
        total += len(block)
        require(total <= size, f"文件长度变化 {name}")
        if offsets:
            view = tail + block
            while offsets and offsets[-1] + 64 <= total:
                offset = offsets.pop()
                transform = struct.unpack_from("<16f", view, offset - total + len(view))
                x, z = (math.floor(transform[i] / 80) for i in (3, 11))
                tiles[offset] = f"_{x:+03d}_{z:+03d}".replace("+", "p").replace("-", "m")
            tail = view[-63:]
        sha.update(block)
        if sink is not None:
            sink.write(block)
        elif name == SUMS or name.endswith(".json"):
            raw.extend(block)
    require(total == size and not offsets, f"文件未读全或批次越界 {name}")
    data = tiles
    if raw:
        if name == SUMS:
            data = bytes(raw)
        else:
            doc = _json(raw)
            # 不在报告中保留场景数据、作者信息或机器路径。
            data = {k: doc[k] for k in ("schema", "errors", "sha256", "layout", "size", "parts",
                                        "title", "units", "items", "matched", "call_drift",
                                        "checked", "changes", "file") if k in doc}
            if name == LAYOUT:
                require(sha.hexdigest() == LAYOUT_SHA, "exchange/layout.json 与存档布局摘要不符")
                data["rows"] = _layout_rows(doc)
                data["sources"] = doc["sources"]
            if name == CALLS:
                data = _calls(doc)
            if name in (INVENTORY, ASSEMBLIES):
                require(isinstance(doc.get("files"), dict), f"缺少分区清单 {name}")
                data["files"] = doc["files"]
    return Item(size, sha.hexdigest(), data)


def _local(root):
    names = FIXED | DAILY | SCENES
    for folder in ("rooms", "preview", "records"):
        path = _path(root, f"{ART}/{folder}", directory=True)
        if path:
            for leaf in os.listdir(path):
                name = f"{folder}/{leaf}"
                if _key(name.lower()):
                    require(_key(name), "街区原件名称大小写异常")
                    names.add(name)
    files, allowed_scenes = {}, SCENES
    for name in sorted(names, key=lambda n: (n not in (LAYOUT, SUMS), n)):
        if name in SCENES and name not in allowed_scenes:
            continue  # 独立保存的非本快照基线不随此包带走。
        path = _path(root, f"{ART}/{name}")
        if path:
            with _open(path) as stream:
                files[name] = _measure(name, stream, os.fstat(stream.fileno()).st_size, layout=files.get(LAYOUT))
            if name == SUMS:
                allowed_scenes = SCENES & _sums(files[name].data, False).keys()
    return files


def _canonical(name, daily):
    """旧包只接受约定前缀。输出一定是白名单中的 winter 相对文件名。"""
    _valid_name(name)
    prefixes = (f"{ART}/", "winter/", "")
    for prefix in prefixes:
        if not name.startswith(prefix):
            continue
        rel = name[len(prefix):]
        if daily and not rel.startswith("library/"):
            rel = "library/" + rel
        if rel in PROTECTED or (rel in DAILY if daily else rel in FIXED | SCENES | CAPTURE or _key(rel)):
            return rel
    raise Problem("旧包中有未授权成员或清单路径")


def _sums(data, daily):
    entries, seen = {}, set()
    for line in data.decode("utf-8-sig").splitlines():
        match = re.fullmatch(r"([0-9a-fA-F]{64})[ \t]+[*]?(.+)", line)
        require(match, "逐文件 SHA256SUMS 格式错误")
        name = _canonical(match[2].removeprefix("./"), daily)
        require(name != SUMS and name not in seen, "逐文件 SHA256SUMS 重复或自引用")
        seen.add(name)
        if name not in PROTECTED | CAPTURE:
            entries[name] = match[1].lower()
    return entries


def _audit(files, complete=False, daily_only=False):
    if daily_only:
        require(set(files) == DAILY, "日常旧包必须包含 24 份原件和资产架")
        return
    keys = set(KNOWN)
    if INVENTORY in files:
        inv = files[INVENTORY].data
        index = inv["files"]
        require(inv.get("layout") == LAYOUT_SHA and len(index) == ROOMS and KNOWN <= set(index)
                and all(_room(k) for k in index), "inventory 分区、数量或布局摘要不符")
        keys = set(index)
    observed = {key for name in files if (key := _key(name))}
    require(len(observed) <= ROOMS and (INVENTORY not in files or observed <= keys), "街区分区与清单冲突")
    keys.update(observed)
    if LAYOUT in files:
        layout = files[LAYOUT]
        require(layout.sha256 == LAYOUT_SHA and layout.data.get("schema") == 1 and not layout.data.get("errors"),
                "exchange/layout.json 与存档布局摘要不符")
        if BANK in files:
            require(layout.data.get("sha256") == files[BANK].sha256, "exchange/layout.bin 摘要不符")
        for name in SCENES & files.keys():
            source = name.removeprefix(ORIGINAL)
            if source != "winter_layout.res":
                require(layout.data["sources"].get(source) == files[name].sha256, f"采集基线摘要不符 {name}")
    for name in (ASSEMBLIES, CALLS):
        if name in files:
            require(files[name].data.get("layout") == LAYOUT_SHA, f"交换数据布局不符 {name}")
    if ASSEMBLIES in files and INVENTORY in files:
        require(files[ASSEMBLIES].data["files"].keys() == keys, "装配清单和分区不符")
    expected = FIXED | {p.format(key) for p in PATTERNS for key in keys}
    if SUMS in files:
        sums = _sums(files[SUMS].data, False)
        expected.update(SCENES & sums.keys())
        for name in sorted(files.keys() - DAILY - {SUMS}):
            require(sums.get(name) == files[name].sha256, f"街区逐文件摘要缺失或冲突 {name}")
        if INVENTORY in files:
            require(set(sums) <= expected - {SUMS}, "街区 SHA256SUMS 存在 inventory 之外的文件")
    if complete:
        require(expected <= set(files) and len(keys) == ROOMS, "街区包缺少母版、预览、报告或交换数据")
    for key in sorted(keys):
        room, _, model, check = (p.format(key) for p in PATTERNS)
        if model in files:
            m = files[model].data
            if room in files:
                require((m.get("sha256"), m.get("size")) == (files[room].sha256, files[room].size),
                        f"母版与建模报告不符 {room}")
            if INVENTORY in files:
                require(isinstance(index[key], dict) and _number(m.get("parts"), 1)
                        and _number(index[key].get("parts"), 1) and index[key]["parts"] == m["parts"],
                        f"建模零件数不符 {model}")
        if check in files:
            c = files[check].data
            require(c.get("layout") == LAYOUT_SHA and c.get("file") == key and c.get("changes") == []
                    and _number(c.get("checked"), 1)
                    and (model not in files or c.get("checked") == files[model].data.get("parts")),
                    f"复开记录不符 {check}")
    _cross_check(files, keys)
    return expected


def _manifest(files):
    return _encode({"format": "winter-sources-v1", "layout": LAYOUT_SHA, "files": {
        f"{ART}/{k}": {"sha256": v.sha256, "size": v.size} for k, v in files.items()}})


def _external(root, archive):
    name = archive.name
    if name == DAILY_ZIP:
        data = _small(_path(root, f"{ART}/library/archive.sha256")).decode("utf-8-sig")
        rows = [line.split() for line in data.splitlines() if line.strip()]
        require([r[0].lower() for r in rows if len(r) == 2 and r[1].removeprefix("*").removeprefix("./") == name]
                == [DAILY_SHA],
                "日常包跟踪摘要缺失、重复或不符")
        return DAILY_SHA
    sidecars = [name + ".sha256"]
    if name == STREET_ZIP:
        sidecars.append(archive.stem + ".sha256")
    results = []
    for leaf in sidecars:
        rel = (archive.parent / leaf).relative_to(root).as_posix()
        path = _path(root, rel)
        if path:
            values = _small(path).decode("utf-8-sig").split()
            require(len(values) in (1, 2) and re.fullmatch("[0-9a-fA-F]{64}", values[0])
                    and (len(values) == 1 or values[1].removeprefix("*").removeprefix("./") == name),
                    "外部摘要或文件名无效")
            results.append(values[0].lower())
    require(len(set(results)) == 1, "外部 SHA256 缺失或冲突")
    return results[0]


def _members(zf, private, daily):
    seen, parts, total = set(), {}, 0
    require(len(zf.infolist()) <= 600, "ZIP 成员数量异常")
    prefixes = {"", "artwork/winter/", "winter/"}
    if daily:
        prefixes |= {p + "library/" for p in prefixes}
    for info in zf.infolist():
        name = info.filename
        require(name == info.orig_filename and not info.flag_bits & 1
                and info.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED)
                and not info.external_attr & 0x400, "ZIP 含加密、重解析点或异常成员")
        leaf = _valid_name(name.removesuffix("/"))
        mode = stat.S_IFMT(info.external_attr >> 16)
        require(leaf.casefold() not in seen, "ZIP 重名或大小写冲突")
        seen.add(leaf.casefold())
        total += info.file_size
        require(total <= MAX_TOTAL and info.file_size <= MAX_FILE, "ZIP 数据量过大")
        if info.is_dir():
            require(mode in (0, stat.S_IFDIR) and info.file_size == 0 and not private
                    and (leaf == "artwork" or any(name == p or name in
                         {p + d + "/" for d in ("rooms", "preview", "exchange", "exchange/original", "records", "shelf")}
                         for p in prefixes)), "ZIP 目录异常")
            continue
        require(mode in (0, stat.S_IFREG) and not info.external_attr & 0x10, "ZIP 含链接或特殊成员")
        if private:
            key = name.removeprefix(ART + "/")
            require(name == "manifest.json" or name == f"{ART}/{key}"
                    and (key in DAILY | FIXED | SCENES or _key(key)), "私有包中有清单外文件")
        elif name in {p + SUMS for p in prefixes}:
            key = SUMS
        else:
            key = _canonical(name, daily)
        require(key not in parts, "ZIP 多个成员映射到同一路径")
        parts[key] = info
    return parts


@dataclass
class Package:
    path: Path
    digest: str
    files: dict
    members: dict


def _verify(root, archive, *, local=None):
    private = PRIVATE.fullmatch(archive.name)
    daily = archive.name == DAILY_ZIP
    require(private or daily or archive.name == STREET_ZIP, "只接收指定工作站包和本机私有包")
    rel = archive.relative_to(root).as_posix()
    repair = local is not None
    if repair:
        require(private and archive.parent == root / BASE / "outbox"
                and private[1] == _sha(_manifest(local)), "只能补齐与本机内容相同的发件包")
    sha_rel = rel + ".sha256"
    missing_sha = repair and _path(root, sha_rel) is None
    expected = None if missing_sha else _external(root, archive)
    files = {}
    with _open(archive) as stream:
        digest = _digest(stream)
        require(missing_sha or digest == expected, f"ZIP 外部摘要不符 {archive.name}")
        with zipfile.ZipFile(stream) as zf:
            parts = _members(zf, private, daily)
            for key in sorted(parts, key=lambda k: k != LAYOUT):
                info = parts[key]
                if key in PROTECTED or key == "manifest.json":
                    continue
                with zf.open(info) as src:
                    if key in CAPTURE:
                        require(LAYOUT in files and info.file_size <= 4 * CHUNK and
                                files[LAYOUT].data["sources"].get(key.removeprefix(ORIGINAL)) == _sha(src.read()),
                                "旧包采集脚本与固定布局来源不符")
                        continue
                    files[key] = _measure(key, src, info.file_size, layout=files.get(LAYOUT))
            if private:
                manifest = _manifest(files)
                side = archive.with_suffix(".manifest.json").relative_to(root).as_posix()
                side_path = _path(root, side)
                require(_sha(manifest) == private[1] and ((repair and not side_path) or _small(side_path) == manifest)
                        and "manifest.json" in parts and parts["manifest.json"].file_size == len(manifest)
                        and zf.read(parts["manifest.json"]) == manifest, "私有包内外清单或内容摘要不符")
                require(DAILY <= files.keys(), "私有包缺少日常原件或资产架")
            elif daily:
                require(SUMS in files, "日常包缺少 SHA256SUMS")
                sums = _sums(files.pop(SUMS).data, True)
                require(sums == {k: v.sha256 for k, v in files.items()}, "日常包逐文件校验失败")
            _audit(files, complete=True, daily_only=daily)
    if repair:
        # 只有逐项核对本机、包内原件、内嵌清单和所有已存在的外部文件后才发布缺件。
        require(files == local, "已有私有包与本机内容不符")
        if not side_path or missing_sha:
            # 外部清单可能是在上次中断后才补的。重新核对扫描至今原件没有变化。
            for name, item in local.items():
                src = _path(root, f"{ART}/{name}")
                require(src, f"补齐期间本机原件缺失 {name}")
                with _open(src) as current:
                    require(_digest(current) == item.sha256, f"补齐期间本机原件变化 {name}")
            with _open(archive) as current:
                require(_digest(current) == digest, "发件包在补齐期间发生变化")
            if not side_path:
                _put(root, side, lambda out: out.write(manifest))
            if missing_sha:
                _put(root, sha_rel, lambda out: out.write(f"{digest}  {archive.name}\n".encode()))
            require(_external(root, archive) == digest and _small(_path(root, side)) == manifest,
                    "补齐后外部记录复核失败")
    return Package(archive, digest, files, {k: parts[k].filename for k in files})


def _discover(root, outbox=False):
    result = []
    if not outbox:
        for name in (STREET_ZIP, DAILY_ZIP):
            path = _path(root, name)
            if path:
                result.append(path)
    folder = f"{BASE}/" + ("outbox" if outbox else "inbox")
    path = _path(root, folder, directory=True)
    if path:
        for leaf in sorted(os.listdir(path)):
            if leaf.lower().endswith(".zip"):
                require(PRIVATE.fullmatch(leaf) or not outbox and leaf in (STREET_ZIP, DAILY_ZIP),
                        "收发目录中有未识别的 ZIP")
                result.append(_path(root, f"{folder}/{leaf}"))
    return result


def _publish(root, rel, temp):
    """Windows rename 不替换已有文件；POSIX 用排他硬链接发布同盘临时文件。"""
    require(_path(root, rel) is None, f"目标已存在，拒绝覆盖 {rel}")
    _regular(temp)
    target = root / rel
    if os.name == "nt":
        os.rename(temp, target)
    else:
        os.link(temp, target, follow_symlinks=False)
        temp.unlink()


def _put(root, rel, write, report=False):
    parent = _path(root, rel.rsplit("/", 1)[0], directory=True, create=True)
    with tempfile.NamedTemporaryFile(dir=parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            write(handle)
            handle.flush()
            os.fsync(handle.fileno())
        except BaseException:
            handle.close()
            temp.unlink(missing_ok=True)
            raise
    try:
        if report:
            _path(root, rel)  # 仅刷新本工具的本机状态报告。
            os.replace(temp, root / rel)
        else:
            _publish(root, rel, temp)
    finally:
        temp.unlink(missing_ok=True)


def _pack(root, files):
    _audit(files, complete=True)
    require(DAILY <= files.keys(), "日常原件不完整")
    manifest = _manifest(files)
    rel = f"{BASE}/outbox/winter-sources-{_sha(manifest)}.zip"
    archive = root / rel
    if _path(root, rel):
        return _verify(root, archive, local=files), False
    side = rel[:-4] + ".manifest.json"
    require(not _path(root, side) and not _path(root, rel + ".sha256"), "已有同名清单或摘要，保留原件")
    require(sum(item.size for item in files.values()) + len(manifest) <= MAX_TOTAL, "原件总量超出上限")

    def write(out):
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=1) as zf:
            zf.writestr("manifest.json", manifest)
            for name, item in sorted(files.items()):
                src = _path(root, f"{ART}/{name}")
                require(src, f"打包期间缺件 {name}")
                with _open(src) as incoming, zf.open(f"{ART}/{name}", "w", force_zip64=True) as sink:
                    require(_measure(name, incoming, item.size, sink) == item, f"打包期间原件变化 {name}")

    _put(root, rel, write)
    return _verify(root, archive, local=files), True


def _restore(root, packages, local):
    # 所有包相互核对、本机同名文件核对完毕后才允许落盘。永远不用 ZIP 成员名作目标路径。
    owners = {}
    combined = dict(local)
    for package in packages:
        for key, item in package.files.items():
            if key in combined:
                require(item == combined[key], f"本机或其他包存在不同原件，保留双方 {ART}/{key}")
            else:
                owners[key] = package
                combined[key] = item
    _audit(combined)
    for name in owners:
        require(_path(root, f"{ART}/{name}") is None, f"目标冲突 {ART}/{name}")
    for package in packages:
        todo = sorted(k for k, source in owners.items() if source is package)
        if not todo:
            continue
        with _open(package.path) as stream:
            require(_digest(stream) == package.digest, "待接包在核对后变化")
            with zipfile.ZipFile(stream) as zf:
                for name in todo:
                    item = package.files[name]
                    with zf.open(package.members[name]) as incoming:
                        def copy(out):
                            require(_measure(name, incoming, item.size, out) == item, f"恢复时内容变化 {name}")
                        _put(root, f"{ART}/{name}", copy)
    return sorted(f"{ART}/{k}" for k in owners)


def _summary(files):
    expected = _audit(files) | DAILY
    counts = {"rooms": 0, "previews": 0, "models": 0, "checks": 0}
    observed = {key for name in files if (key := _key(name))}
    for key, template in zip(counts, PATTERNS):
        counts[key] = sum(template.format(k) in files for k in observed)
    counts.update(daily=len((DAILY - {SHELF}) & files.keys()), shelf=int(SHELF in files),
                  exchange=len(EXCHANGE & files.keys()), files=len(files), rooms_missing=ROOMS-counts["rooms"])
    missing = sorted(f"{ART}/{n}" for n in expected - files.keys())
    reasons = []
    if INVENTORY not in files:
        reasons.append("缺少 inventory.json，仅列确知分区，远景缺口按总数统计")
    if missing:
        reasons.append("母版或配套数据未到账")
    return {"counts": counts, "missing": missing, "reasons": reasons,
            "sha256": {f"{ART}/{k}": v.sha256 for k, v in files.items()}}


def _run(root, action):
    root = _root(root)
    report = {"packages": {}, "restored": [], "reasons": []}
    try:
        for folder in ("inbox", "outbox"):
            _path(root, f"{BASE}/{folder}", directory=True, create=True)
        local = _local(root)
        report.update(_summary(local))
        packages = []
        if action in ("restore", "verify"):
            paths = _discover(root)
            if action == "verify":
                paths += _discover(root, outbox=True)
            for path in paths:
                package = _verify(root, path)
                report["packages"][path.relative_to(root).as_posix()] = package.digest
                if action == "restore":
                    packages.append(package)
            if action == "restore" and packages:
                report["restored"] = _restore(root, packages, local)
                report.update(_summary(_local(root)))
            if not report["packages"]:
                report["reasons"].append("本机未收到待接包" if action == "restore" else "本机无可验证包")
        if action == "prepare" and not report["missing"]:
            package, created = _pack(root, local)
            rel = package.path.relative_to(root).as_posix()
            report["packages"][rel] = package.digest
            print("已生成私有包" if created else "内容未变，复用已核验私有包", rel)
        c = report["counts"]
        print(f"圣诞母版：街区 {c['rooms']}/61，预览 {c['previews']}/61，"
              f"报告 {c['models'] + c['checks']}/122，日常 {c['daily']}/24，资产架 {c['shelf']}/1，"
              f"交换数据 {c['exchange']}/5，核验 {len(report['packages'])} 包，补回 {len(report['restored'])} 件")
        if report["reasons"]:
            print("；".join(report["reasons"]), f"（街区缺 {c['rooms_missing']} 份，确知缺件 {len(report['missing'])} 项）")
        return report
    except Problem as exc:
        report["reasons"].append(str(exc))
        raise
    except (OSError, ValueError, RuntimeError, EOFError, OverflowError, struct.error, zipfile.BadZipFile,
            zipfile.LargeZipFile, zlib.error) as exc:
        reason = f"原件、清单或压缩包无法安全读取或写入（{type(exc).__name__}）"
        report["reasons"].append(reason)
        raise Problem(reason) from None
    finally:
        try:
            _put(root, f"{BASE}/status.json", lambda out: out.write(_encode(report)), report=True)
        except OSError:
            raise Problem("无法安全写入本机清点报告") from None


def handoff(root: Path, action: str) -> dict:
    """供主交接调用。缺件返回报告，不完整不打包；坏包、原件冲突或不安全路径抛 ValueError。"""
    require(action in ("restore", "prepare"), "交接动作仅支持 restore 和 prepare")
    try:
        return _run(root, action)
    except OSError:
        raise Problem("本机项目目录不可用") from None


def main(argv=None, *, root=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("action", choices=("status", "pack", "verify", "restore"))
    args = parser.parse_args(argv)
    try:
        _run(Path(__file__).absolute().parents[1] if root is None else root,
             "prepare" if args.action == "pack" else args.action)
    except (ValueError, OSError) as exc:
        print("圣诞母版交接停止：", str(exc) if isinstance(exc, Problem) else "本机目录不可用")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
