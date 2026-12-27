"""离线清点交接快照中的树木并生成逐批剔除方案。无场景写入、无几何生成。"""
import argparse
import csv
import hashlib
import io
import json
import math
import os
from collections import Counter, defaultdict
from functools import lru_cache
from pathlib import Path

os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["OMP_NUM_THREADS"] = "1"
import numpy as np
from layout import Layout

ROOT = Path(__file__).resolve().parents[2]
WINTER = ROOT / "artwork/winter"
EXCHANGE = WINTER / "exchange"
VERIFY = ROOT / "game/builds/verify"
OUT = VERIFY / "agent-tree-inventory"
SCENE = ROOT / "game/snow_street"
CONIFERS = ("ridgeFir24", "snowCedar")
BROADLEAF = ("yardTree10", "plum06", "illumination08")
EXCLUDE = ("spruceTree", "moonPine", "pineScreen", "firRing08")
NAMES = CONIFERS + BROADLEAF + EXCLUDE

PARK_SITES = json.loads(Path(__file__).with_name("tree_inventory_park.json").read_bytes())


def require(ok, text):
    if not ok:
        raise ValueError(text)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    return json.loads(path.read_bytes())


def dump(obj):
    return json.dumps(obj, ensure_ascii=False, indent=2, allow_nan=False).encode()


def csv_table(header, rows):
    buffer = io.StringIO(newline="")
    writer = csv.writer(buffer)
    writer.writerow(header)
    writer.writerows(rows)
    return buffer.getvalue().encode("utf-8-sig")


def vec(x):
    return [round(float(n), 6) for n in x]


class Inventory:
    def __init__(self, folder=OUT, selection=VERIFY / "agent-mapdata/selection.csv"):
        self.layout = Layout(EXCHANGE)
        self.calls = read(EXCHANGE / "calls.json")
        self.assemblies = read(EXCHANGE / "assemblies.json")
        self.static = read(folder / "static.json")
        self.blob = (folder / "static.bin").read_bytes()
        self.selection = selection
        self.cut = {}
        self.by_uid = {}
        self.units = {}
        self.groups = defaultdict(list)
        self.records = {}
        self.batches = {}
        self.shift = {}
        self.placements = []
        self.parts = []
        self.adjacent = []
        self.excluded = Counter()
        self.meta = defaultdict(list)
        self._check_sources()

    def _check_sources(self):
        require(self.layout.digest == self.calls["layout"] == self.assemblies["layout"], "索引快照不一致")
        for name, digest in self.static["hashes"].items():
            # 旧摆设脚本的摘要仅记录历史来源，静态街区批次不依赖它。
            if name == "river_furnish.gd":
                continue
            require(sha((SCENE / name).read_bytes()) == digest, name)
        for name in ("district.scn", "winter_layout.res"):
            require(self.static["hashes"][name] == sha((EXCHANGE / "original" / name).read_bytes()), name)
        with self.selection.open(encoding="utf-8-sig") as source:
            for row in csv.DictReader(source):
                if row["action"] != "review":
                    self.cut[int(row["uid"])] = (row["reason"], int(row["residuals"]))
        for key, file in self.assemblies["files"].items():
            report = read(WINTER / "records" / (key + ".model.json"))
            require((WINTER / "rooms" / (key + ".blend")).is_file(), key)
            require(report["units"] == len(file["groups"]), key)
            for n, (zone, title, uids, _) in enumerate(file["groups"]):
                require(report["items"][str(n)] == [zone, title, len(uids)], f"{key}:{n}")
                self.units[key, n] = (zone, title, uids)
                for uid in uids:
                    require(uid not in self.by_uid, "重复组号")
                    self.by_uid[uid] = (key, n)
        require(len(self.assemblies["files"]) == 61, "母版数变化")

    def bytes_at(self, ref):
        offset, size = ref
        part = self.blob[offset:offset + size]
        require(len(part) == size, "静态数据切片越界")
        return part

    def index(self):
        definitions = self.calls["definitions"]
        for uid, indexes in self.calls["calls"].items():
            chain = tuple((definitions[k][0], definitions[k][1]) for k in indexes)
            found = next((pair for pair in reversed(chain) if pair[0] in NAMES), None)
            if found is None:
                continue
            uid = int(uid)
            if found[0] in EXCLUDE:
                self.excluded[found[0]] += 1
                continue
            self.groups[found].append(uid)
            self.records[uid] = chain
        # 静雪花园花树无独立调用。手工组还含两件围栏灯，另有散落的花瓣。
        zone, title, uids = self.units["dining", 30]
        require((zone, title) == ("静雪花园", "庭院花树"), "花树母版组变化")
        for uid in uids:
            chain = tuple(tuple(definitions[i]) for i in self.calls["calls"][str(uid)])
            if ("sideFence", 2) not in chain:
                self.groups["gardenFlower", 1].append(uid)
                self.records[uid] = chain
        for i, row in enumerate(self.layout.rows):
            if row["phase"] == "native" or not row["path"].startswith("District/"):
                continue
            path = row["path"].removeprefix("District/")
            if path.startswith("Shops/Room"):
                continue
            offset, length = row["buf"]
            original = self.layout.bank[offset:offset + length]
            if row["phase"] == "decor":
                require(self.bytes_at(self.static["decor"][path]) == original, path)
            else:
                header = self.static["headers"]["./" + path]
                require(header[:5] == [row["count"], 1, True, False, -1], path)
            if path in self.static["cut"]:
                count, digest, ref = self.static["cut"][path]
                require(count == row["count"] and sha(original) == digest, path)
                current = self.bytes_at(ref)
            else:
                current = original
            start = self.layout.start[i]
            slot = 0
            for index in range(row["count"]):
                uid = start + index
                if uid in self.cut:
                    slot += self.cut[uid][1]
                    continue
                if uid in self.records:
                    self.shift[uid] = slot
                if current is not original:
                    require(original[index * 64:index * 64 + 64] == current[slot * 64:slot * 64 + 64],
                            f"裁切后错位 {path} {uid}")
                slot += 1
            require(slot * 64 == len(current), path)
            self.batches[path] = current

    @lru_cache(maxsize=None)
    def vertices(self, shape):
        surface, = self.layout.src["meshes"][shape]["surfaces"]
        def read_array(key):
            offset, size = surface[key]
            return np.frombuffer(self.layout.bank, "<f4", size // 4, offset).reshape(-1, 3)
        points = read_array("v")
        rounded = abs(points[:, 0]) > 1.5
        return points, rounded, read_array("n") if rounded.any() else None

    def geometry(self, uid):
        row = self.layout.rows[self.layout.at[uid]]
        record = np.array(self.layout.record(uid), dtype=np.float64)
        matrix = record[:12].reshape(3, 4)
        points, rounded, normals = self.vertices(row["shape"])
        if normals is not None:
            scale = np.linalg.norm(matrix[:, :3], axis=0)
            radius = min(.135, min(scale) * .31)
            points = points.copy()
            points[rounded] = (np.sign(points[rounded]) * (.5 * scale - radius)
                               + normals[rounded] * radius) / scale
        return points @ matrix[:, :3].T + matrix[:, 3]

    def path(self, uid):
        return self.layout.rows[self.layout.at[uid]]["path"].removeprefix("District/")

    def root(self, kind, ids):
        if kind in CONIFERS:
            suffix = "Batch91" if kind == "ridgeFir24" else "Batch24"
            trunk, = [u for u in ids if self.path(u).endswith("/" + suffix)]
            r = self.layout.record(trunk)
            if kind == "ridgeFir24":
                thickness = [self.layout.record(u)[5] for u in ids if self.path(u).endswith("/Batch79")]
                require(len(thickness) == 8, f"山杉层数 {trunk}")
                height = max(thickness) / .253
                base = r[7] - r[5] * .5 + height * .018
                yaw = math.atan2(r[2], r[0])
                variant = "ridge_far" if any(self.path(u).endswith("/Batch84") for u in ids) else "ridge_near"
            else:
                height = r[5] / .9
                base = r[7] - height * .46
                yaw = 0.
                variant = "cedar_lit" if len(ids) == 184 else "cedar_plain"
                require(len(ids) in (184, 106), f"雪松组数 {trunk}")
            return trunk, [r[3], base, r[11]], height, yaw, variant
        if kind == "illumination08":
            candidates = [u for u in ids if self.path(u).endswith("/Batch0")]
            trunk = max(candidates, key=lambda u: abs(self.layout.record(u)[6]))
            r = self.layout.record(trunk)
            return trunk, [r[3], .64, r[11]], None, 0., "light_tree"
        if kind == "plum06":
            trunk = min(u for u in ids if self.path(u).endswith("/Batch0"))
            r = self.layout.record(trunk)
            sign = -1 if r[3] < 6 else 1
            return trunk, [r[3] + sign * .1175, 0., r[11] - .023], None, 0., "plum"
        if kind == "gardenFlower":
            return 103982, [50.15, -.02, -30.3], None, 0., "garden_flower"
        # 阔叶庭院树根段有倾斜，取主干最低一段轴的下端；只供参照。
        trunk = min((u for u in ids if self.path(u).endswith("/Batch62")),
                    key=lambda u: self.layout.record(u)[7])
        r = self.layout.record(trunk)
        center = np.array(r[3:12:4])
        axis = np.array(r[1:10:4])
        base = center - axis * ((center[1] + .05) / axis[1])
        return trunk, base, None, 0., "yard"

    def scan_tree(self, key, ids):
        kind, number = key
        tag = f"{kind}#{number}"
        trunk, root, height, yaw, variant = self.root(kind, ids)
        layer = self.path(trunk).split("/")[0]
        retired = set(ids).intersection(self.cut)
        require(not retired or len(retired) == len(ids), f"部分裁切 {tag}")
        status = "retired" if retired else "replace" if kind in CONIFERS else "reference"
        unit_keys = sorted({self.by_uid[u] for u in ids})
        units = []
        for file, n in unit_keys:
            zone, title, group_ids = self.units[file, n]
            included = len(set(group_ids).intersection(ids))
            units.append({"file": file + ".blend", "unit_id": n, "region": zone, "name": title,
                          "selected": included, "total": len(group_ids)})
        points = np.vstack([self.geometry(uid) for uid in ids])
        lo, hi = points.min(axis=0), points.max(axis=0)
        radius = float(np.max(np.linalg.norm(points[:, [0, 2]] - np.array(root)[[0, 2]], axis=1)))
        sources = "/".join(f"{name}#{n}" for name, n in self.records[trunk])
        lamps = 0
        for uid in sorted(ids):
            row = self.layout.rows[self.layout.at[uid]]
            slot = uid - self.layout.start[self.layout.at[uid]]
            r = self.layout.record(uid)
            if int(r[15]) == 1:
                lamps += 1
            file, unit = self.by_uid[uid]
            self.parts.append([tag, status, uid, file, unit, self.path(uid), slot,
                               self.shift.get(uid, -1), row["shape"], "lamp" if int(r[15]) == 1 else "body"])
            if status == "replace":
                self.meta[tuple(r[3:12:4])].append((tag, uid, int(r[15])))
        self.placements.append({
            "id": tag, "status": status, "layer": layer, "source": sources,
            "units": units, "prototype": variant, "trunk_uid": trunk,
            "position": vec(root), "yaw_rad": round(yaw, 6),
                "source_height": round(height, 6) if height is not None else None,
            "visible_height": round(float(hi[1] - root[1]), 6), "radius": round(radius, 6),
            "bounds_min": vec(lo), "bounds_max": vec(hi),
            "parts": len(ids), "lamp_parts": lamps,
            "cut_reason": self.cut[trunk][0] if retired else "",
        })

    def inspect_park(self):
        snapshot = self.static.get("parks", [])
        if snapshot:
            require(len(snapshot) == len(PARK_SITES), "河滨点位数变化")
            for n, (site, old) in enumerate(zip(PARK_SITES, snapshot), 1):
                require(not old[4] and np.allclose(site, old[:4], rtol=0, atol=1.e-6),
                        f"河滨点位或通行性变化 {n}")
        for n, (x, y, z, h) in enumerate(PARK_SITES, 1):
            self.placements.append({
                "id": f"river_furnish#cedar{n:02d}", "status": "replace_at_source",
                "layer": "RiverPark", "source": "river_furnish.gd/_cedar",
                "units": [], "prototype": "park", "trunk_uid": None, "position": vec([x, y, z]),
                "yaw_rad": 0., "source_height": h, "visible_height": round(h * 1.0665, 6),
                "radius": round(h * .265, 6), "measurement": "source_envelope",
                "fixture_radius": round(h * .18, 6),
                "occluder_half_extents": vec([h * .082, h * .48, h * .082]),
                "parts": 66, "lamp_parts": 0, "cut_reason": "",
            })

    def inspect_metadata(self):
        street = np.frombuffer(self.bytes_at(self.static["street"]), "<f4").reshape(-1, 3, 3)
        bulbs = np.frombuffer(self.bytes_at(self.static["lights"]), "<f4").reshape(-1, 4)
        colors = np.frombuffer(self.bytes_at(self.static["colors"]), "<f4").reshape(-1, 4)
        for i, shape in enumerate(street):
            candidates = self.meta.get(tuple(shape[0]), [])
            if candidates:
                require(len({c[0] for c in candidates}) == 1, f"遮挡盒中心冲突 {i}")
                self.adjacent.append(["occluders.street", i, candidates[0][0], *vec(shape[0]), *vec(shape[1])])
        for i, light in enumerate(bulbs):
            candidates = [c for c in self.meta.get(tuple(light[:3]), []) if c[2] == 1]
            if candidates:
                require(len(candidates) == 1, f"灯点冲突 {i}")
                self.adjacent.append(["bulbs+bulb_colors", i, candidates[0][0], *vec(light[:3]), *vec(colors[i, :3])])

    def make_plan(self, selected):
        removed = defaultdict(list)
        for tag, status, uid, _, _, path, _, slot, _, _ in self.parts:
            if status == "replace" and tag in selected:
                removed[path].append(slot)
        patch, bank = [], bytearray()
        for path, slots in sorted(removed.items()):
            before = self.batches[path]
            count = len(before) // 64
            require(len(set(slots)) == len(slots) and all(0 <= i < count for i in slots), path)
            keep = np.ones(count, dtype=bool)
            keep[slots] = False
            after = np.frombuffer(before, dtype="V64")[keep].tobytes()
            require(len(after) + 64 * len(slots) == len(before), path)
            patch.append({"path": path, "count": count, "sha256": sha(before), "slots": sorted(slots),
                          "after_sha256": sha(after), "bytes": [len(bank), len(after)]})
            bank.extend(after)
        return {"version": 1, "sources": self.static["hashes"], "layout": self.layout.digest,
                "after": "river_cut.apply", "before": "merge_static_batches",
                "trees": sorted(selected), "batches": patch, "bytes_sha256": sha(bank),
                "occluder_rows": [v[1] for v in self.adjacent if v[0] == "occluders.street" and v[2] in selected],
                "lamp_rows": [v[1] for v in self.adjacent if v[0] == "bulbs+bulb_colors" and v[2] in selected]}, bank

    def export(self, select):
        self.index()
        for key, ids in sorted(self.groups.items()):
            self.scan_tree(key, ids)
        self.inspect_park()
        self.inspect_metadata()
        candidates = {p["id"] for p in self.placements if p["status"] == "replace"}
        selected = set(select) if select else candidates
        require(selected <= candidates, "只能选择交接快照中未裁掉的针叶树")
        plan, bank = self.make_plan(selected)
        counts = Counter(p["status"] for p in self.placements)
        require(counts["replace"] == 373 and counts["retired"] == 46, "针叶树总数变化")
        require(counts["replace_at_source"] == 20, "新河滨总数变化")
        report = {"source_hashes": self.static["hashes"], "layout": self.layout.digest,
                  "masters": len(self.assemblies["files"]), "trees": dict(counts),
                  "layers": dict(Counter(p["layer"] for p in self.placements if p["status"] == "replace")),
                  "prototypes": dict(Counter(p["prototype"] for p in self.placements if p["status"] == "replace")),
                  "excluded_parts": dict(self.excluded), "selected_trees": len(selected),
                  "selected_parts": sum(len(b["slots"]) for b in plan["batches"]),
                  "batches": len(plan["batches"]), "occluders": len(plan["occluder_rows"]),
                  "lights": len(plan["lamp_rows"])}
        report["envelopes_m"] = {}
        for prototype in sorted({p["prototype"] for p in self.placements}):
            group = [p for p in self.placements if p["prototype"] == prototype and p["status"] != "retired"]
            fields = ("source_height", "visible_height", "radius")
            report["envelopes_m"][prototype] = {k: [min(p[k] for p in group), max(p[k] for p in group)]
                                                    for k in fields if group[0][k] is not None}
        report["indoor_spruce_exclusion"] = {"master": "house_bottom.blend", "unit_id": 93,
                                             "source": "spruceTree#1", "parts": 640}
        output = {"report.json": dump(report), "tree_points.json": dump(self.placements),
                  "remove.json": dump(plan), "remove.bin": bytes(bank),
                  "tree_parts.csv": csv_table(["tree", "status", "uid", "master", "unit_id", "path",
                                               "original_slot", "post_cut_slot", "shape", "role"], self.parts),
                  "metadata.csv": csv_table(["field", "row", "tree", "x", "y", "z", "half_x_or_r",
                                             "half_y_or_g", "half_z_or_b"], self.adjacent)}
        print(json.dumps(report, ensure_ascii=False))
        return output


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--folder", type=Path, default=OUT, help="静态快照和清单的工作目录")
    args.add_argument("--selection", type=Path, default=VERIFY / "agent-mapdata/selection.csv",
                      help="同一基线导出的河岸裁切清单")
    args.add_argument("--select", nargs="+", help="以树编号指定选区；默认全选现存旧针叶树")
    args.add_argument("--check", action="store_true", help="只复算核对输出")
    options = args.parse_args()
    output = Inventory(options.folder, options.selection).export(options.select)
    destination = options.folder / "subset" if options.select else options.folder
    if options.check:
        for name, data in output.items():
            require((destination / name).read_bytes() == data, name)
    else:
        destination.mkdir(parents=True, exist_ok=True)
        for name, data in output.items():
            (destination / name).write_bytes(data)
    print("OK", len(output), "files")


if __name__ == "__main__":
    main()
