"""从河岸差分后的只读快照制作旧树清理包。仅改保留灯球和灯点的平移。"""
import csv
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

from layout import Layout

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parents[1]
GAME = ROOT / "game"
STREET = GAME / "snow_street"
SNAPSHOT = GAME / "builds/verify/agent-tree-inventory"
LAMPS = ROOT / ".asset-local/daily/trees/lamps.json"
OUTPUT = STREET / "library/tree_patch.res"
SCRIPT = TOOLS / "tree_patch_pack.gd"
SOURCE_FILES = ("district.scn", "winter_layout.res", "river_cut.res")
POSITION = (3, 7, 11)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_json(path):
    return json.loads(path.read_bytes())


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"灯球 UID 重复 {key}")
        result[key] = value
    return result


def lamp_targets(lamps=LAMPS):
    raw = lamps.read_bytes()
    data = json.loads(raw, object_pairs_hook=unique_keys)
    require(isinstance(data, dict), "灯位表需为 UID 字典")
    positions = {}
    for uid, point in data.items():
        require(uid.isascii() and uid.isdecimal() and uid == str(int(uid)), f"无效 UID {uid}")
        require(isinstance(point, list) and len(point) == 3 and all(
            type(v) in (int, float) and math.isfinite(v) for v in point), f"无效坐标 {uid}")
        positions[int(uid)] = struct.pack("<3f", *point)
    return positions, sha(raw)


def original_parts(layout, plan, source_dir=SNAPSHOT):
    """以原 UID 与裁切后槽号双重定位。原槽号只用于核实来源。"""
    groups = {}
    trees = set()
    parts = set()
    lamps = set()
    with (source_dir / "tree_parts.csv").open(encoding="utf-8-sig", newline="") as source:
        for row in csv.DictReader(source):
            if row["status"] != "replace":
                continue
            uid = int(row["uid"])
            path = row["path"]
            index = layout.indices["District/" + path]
            record = layout.rows[index]
            slot = int(row["post_cut_slot"])
            require(uid not in parts and uid == layout.start[index] + int(row["original_slot"])
                    and layout.at[uid] == index and int(row["shape"]) == record["shape"]
                    and slot >= 0, f"原始索引不符 {uid}")
            parts.add(uid)
            trees.add(row["tree"])
            group = groups.setdefault(path, {})
            require(slot not in group, f"批次槽重复 {path} {slot}")
            role = row["role"]
            require(role in ("body", "lamp"), f"未知角色 {uid}")
            group[slot] = uid, role
            if role == "lamp":
                lamps.add(uid)
    require(trees == set(plan["trees"]) and len(trees) == 373 and len(parts) == 29419, "旧树范围不符")
    require(len(lamps) == 574, f"旧灯球数 {len(lamps)}")
    return groups, lamps


def span(data, ref):
    offset, size = ref
    require(0 <= offset <= len(data) and 0 <= size <= len(data) - offset, "静态数据越界")
    return data[offset:offset+size]


def append_blob(out, data):
    offset = len(out)
    out.extend(data)
    return [offset, len(data)]


def batch_source(layout, static, snapshot, path):
    row = layout.rows[layout.indices["District/" + path]]
    raw = span(layout.bank, row["buf"])
    if row["phase"] == "decor":
        require(raw == span(snapshot, static["decor"][path]), f"装配批次 {path}")
        mesh_class = ""
    else:
        header = static["headers"]["./" + path]
        require(header[:5] == [row["count"], 1, True, False, -1], f"场景批次 {path}")
        mesh_class = header[5]
    if path in static["cut"]:
        count, digest, ref = static["cut"][path]
        require(count == row["count"] and digest == sha(raw), f"河岸原始批次 {path}")
        raw = span(snapshot, ref)
    surface, = layout.src["meshes"][row["shape"]]["surfaces"]
    vertices = surface["v"][1] // 12
    return raw, mesh_class, vertices


def translate(source, target):
    record = bytearray(source)
    for axis, offset in enumerate(POSITION):
        record[4*offset:4*offset+4] = target[4*axis:4*axis+4]
    return record


def build_batches(layout, static, snapshot, plan, groups, targets, out, source_dir=SNAPSHOT):
    removed = (source_dir / "remove.bin").read_bytes()
    require(sha(removed) == plan["bytes_sha256"], "旧剔除包摘要不符")
    records = []
    by_center = {}
    paths = set()
    for entry in plan["batches"]:
        path = entry["path"]
        require(path not in paths and path in groups, f"批次重复或缺失 {path}")
        paths.add(path)
        group = groups[path]
        require(sorted(group) == entry["slots"], f"树部件槽位不符 {path}")
        raw, mesh_class, vertices = batch_source(layout, static, snapshot, path)
        count = entry["count"]
        require(len(raw) == count * 64 and sha(raw) == entry["sha256"], f"裁切后缓冲 {path}")
        require(all(0 <= slot < count for slot in group), f"槽位越界 {path}")
        retained = bytearray()
        revised = bytearray()
        for slot in range(count):
            source = raw[slot*64:slot*64+64]
            if slot not in group:
                retained.extend(source)
                revised.extend(source)
                continue
            uid, role = group[slot]
            require(source == struct.pack("<16f", *layout.record(uid)), f"原 UID 与裁切后槽位错位 {uid}")
            if role == "lamp":
                center = struct.unpack("<16f", source)[3:12:4]
                require(center not in by_center, f"灯球中心重叠 {uid}")
                by_center[center] = uid
                revised.extend(translate(source, targets[uid]))
        require(retained == span(removed, entry["bytes"]) and sha(retained) == entry["after_sha256"],
                f"非树实例顺序或内容不符 {path}")
        records.append({"path": path, "count": count, "mesh": mesh_class, "vertices": vertices,
                        "before": entry["sha256"], "after": sha(revised),
                        "buffer": append_blob(out, revised)})
    require(paths == groups.keys() and len(by_center) == len(targets), "批次或灯球覆盖不全")
    return records, by_center


def build_metadata(static, snapshot, plan, by_center, targets, out):
    street = span(snapshot, static["street"])
    lights = span(snapshot, static["lights"])
    colors = span(snapshot, static["colors"])
    require(len(street) % 36 == 0 and len(lights) == len(colors) and len(lights) % 16 == 0, "灯光或遮挡格式")
    boxes = set(plan["occluder_rows"])
    rows = set(plan["lamp_rows"])
    require(len(boxes) == len(plan["occluder_rows"]) == 6627 and all(
        0 <= i < len(street)//36 for i in boxes), "遮挡行号")
    require(len(rows) == len(plan["lamp_rows"]) == 532 and all(
        0 <= i < len(lights)//16 for i in rows), "灯点行号")
    remaining = b"".join(street[i:i+36] for i in range(0, len(street), 36) if i//36 not in boxes)
    moved = bytearray(lights)
    matched = set()
    for i in sorted(rows):
        center = struct.unpack_from("<3f", lights, 16*i)
        uid = by_center.get(center)
        require(uid is not None and uid not in matched, f"灯点无法唯一关联小球 {i}")
        matched.add(uid)
        moved[16*i:16*i+12] = targets[uid]
    return {"counts": [len(street)//12, len(lights)//16, len(colors)//16],
            "before": [sha(street), sha(lights), sha(colors)],
            "street": append_blob(out, remaining), "bulbs": append_blob(out, moved)}


def prepare(folder, source_dir=SNAPSHOT, lamp_path=LAMPS):
    static = read_json(source_dir / "static.json")
    snapshot = (source_dir / "static.bin").read_bytes()
    plan = read_json(source_dir / "remove.json")
    layout = Layout(ROOT / "artwork/winter/exchange")
    require(plan["version"] == 1 and plan["layout"] == layout.digest
            and plan["after"] == "river_cut.apply", "裁切顺序或布局版本不符")
    sources = {key: static["hashes"][key] for key in SOURCE_FILES}
    for name, digest in sources.items():
        require(digest == plan["sources"][name] == sha((STREET / name).read_bytes()), name)
    groups, lamps = original_parts(layout, plan, source_dir)
    targets, lamp_hash = lamp_targets(lamp_path)
    require(targets.keys() == lamps, f"缺失灯球 {sorted(lamps - targets.keys())[:8]}，"
            f"多余灯球 {sorted(targets.keys() - lamps)[:8]}")
    bank = bytearray()
    batches, centers = build_batches(layout, static, snapshot, plan, groups, targets, bank, source_dir)
    meta = build_metadata(static, snapshot, plan, centers, targets, bank)
    doc = {"version": 1, "sources": sources, "lamps": lamp_hash, "batches": batches,
           "metadata": meta, "sha256": sha(bank)}
    (folder / "tree_patch.bin").write_bytes(bank)
    (folder / "tree_patch.json").write_text(json.dumps(doc, ensure_ascii=False), encoding="utf-8")
    print("tree_patch batches", len(batches), "lamps", len(lamps), "bodies", 29419-len(lamps))


def main():
    require(sys.platform == "win32", "仅允许 Windows 隐藏进程打包")
    godot = Path(os.environ["LOCALAPPDATA"]) / "Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe"
    for path in (godot, SCRIPT, GAME / "project.godot", LAMPS):
        require(path.is_absolute() and path.is_file(), f"缺少生产输入 {path}")
    require(OUTPUT.parent.is_dir(), "运行库目录缺失")
    with tempfile.TemporaryDirectory(prefix="tree_patch_", dir=TOOLS) as temp:
        folder = Path(temp)
        prepare(folder)
        target = folder / "tree_patch.res"
        env = os.environ.copy()
        for key in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "USERPROFILE"):
            directory = folder / key.lower()
            directory.mkdir()
            env[key] = str(directory)
        argv = [str(godot), "--headless", "--audio-driver", "Dummy", "--path", str(GAME),
                "--log-file", str(folder / "tree_patch.log"), "--script", str(SCRIPT),
                "--", str(folder), str(target)]
        result = subprocess.run(argv, shell=False, cwd=folder, env=env, stdin=subprocess.DEVNULL,
                                capture_output=True, creationflags=subprocess.CREATE_NO_WINDOW |
                                subprocess.BELOW_NORMAL_PRIORITY_CLASS)
        if result.returncode or not target.is_file() or b"TREE_PATCH_SAVED" not in result.stdout:
            raise RuntimeError(f"Godot 打包失败 {result.returncode}: "
                               f"{result.stderr.decode('utf-8', errors='replace')}")
        os.replace(target, OUTPUT)
        print("TREE_PATCH_SAVED", OUTPUT)


if __name__ == "__main__":
    main()
