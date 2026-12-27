"""只读勘测已交接的街区快照，生成合批前可核对的局部差分。"""
import argparse
import base64
import csv
import hashlib
import io
import json
import os
from collections import Counter, defaultdict
from functools import lru_cache
from pathlib import Path

os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["OMP_NUM_THREADS"] = "1"
import numpy as np
from layout import Layout

ROOT = Path(__file__).resolve().parents[2]
EXCHANGE = ROOT / "artwork/winter/exchange"
OUT = ROOT / "game/builds/verify/agent-mapdata"
WEST = (53., 83., -55., 21.)
GATE = (47.65, 73., -27.95, -25.55)
# 右岸土台、洞顶承重块、侧墙、路面与标线。编号只在这份布局摘要下有效。
EAST_SUPPORT = {47101, 47102, 47103, 47610, 27386, 47104, 47105, 47106,
                47107, 47108, 47611, 47612}
LAYOUT_HASH = "a57d4f3dc97a0558a44ce54296722ab227e95598fca5c92178a05a2e8a6185f3"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, info):
    if not condition:
        raise ValueError(info)


def load():
    layout = Layout(EXCHANGE)
    calls = json.loads((EXCHANGE / "calls.json").read_bytes())
    require(layout.digest == calls["layout"] == LAYOUT_HASH, "布局版本不符")
    hashes = {}
    for name in ("district.scn", "winter_layout.res"):
        hashes[name] = sha((ROOT / "game/snow_street" / name).read_bytes())
        require(hashes[name] == sha((EXCHANGE / "original" / name).read_bytes()), name)
    require(hashes["district.scn"] == layout.src["sources"]["district.scn"], "场景版本不符")
    # 采集后 winter_sun 已改为从 winter_layout.res 挂载。校验采集版与实际摆放包。
    require(sha((EXCHANGE / "original/winter_sun.gd").read_bytes()) ==
            layout.src["sources"]["winter_sun.gd"], "采集入口变化")
    for name in ("winter_joinery.gd", "river_handmade.gd", "bridge_handmade.gd"):
        require(sha((ROOT / "game/snow_street" / name).read_bytes()) ==
                layout.src["sources"][name], name)
    return layout, calls, hashes


def intersects(bounds, area):
    lo, hi = bounds
    return lo[0] < area[1] and hi[0] > area[0] and lo[2] < area[3] and hi[2] > area[2]


def split(record, axis, start, end):
    """沿世界轴裁去一段。仅适用一条局部轴与该世界轴平行的长方体。"""
    matrix = record[:12].reshape(3, 4)
    column = int(np.argmax(abs(matrix[axis, :3])))
    direction = matrix[:3, column]
    require(abs(direction[axis]) > 1e-5 and
            np.max(abs(np.delete(direction, axis))) < 1e-5 and
            np.max(abs(np.delete(matrix[axis, :3], column))) < 1e-5, "非正交裁切")
    length = abs(direction[axis])
    lo, hi = matrix[axis, 3] - length / 2, matrix[axis, 3] + length / 2
    kept = []
    for a, b in ((lo, min(hi, start)), (max(lo, end), hi)):
        if b - a <= 1e-5:
            continue
        piece = record.copy()
        piece[axis * 4 + 3] = (a + b) / 2
        piece[axis * 4 + column] = np.copysign(b - a, direction[axis])
        require(np.array_equal(piece[12:], record[12:]), "材质变化")
        kept.append(piece)
    return kept


class Survey:
    def __init__(self):
        self.layout, self.calls, self.hashes = load()
        self.changes = defaultdict(dict)
        self.audit = []
        self.stats = Counter()
        self.protected = Counter()
        self.batches = {}
        self.seams = []
        self.home = defaultdict(list)
        self.rail = set()
        self.groups = defaultdict(list)
        self.keep = []

    @lru_cache(maxsize=None)
    def shape(self, sid):
        surface, = self.layout.src["meshes"][sid]["surfaces"]
        require(surface["mode"] == 3, "非三角面")
        def array(field):
            offset, size = surface[field]
            return np.frombuffer(self.layout.bank, "<f4", size // 4, offset).reshape(-1, 3)
        vertices = array("v")
        mask = abs(vertices[:, 0]) > 1.5
        if mask.any():
            return vertices, mask, array("n")
        return vertices, None, None

    def bounds(self, sid, record):
        vertices, mask, normals = self.shape(sid)
        matrix = record[:12].reshape(3, 4)
        if mask is not None:
            # town.gdshader 的圆角编码。按每个实例的尺度还原，不能直接取原网格 AABB。
            scale = np.linalg.norm(matrix[:, :3], axis=0)
            radius = min(.135, min(scale) * .31)
            vertices = vertices.copy()
            vertices[mask] = (np.sign(vertices[mask]) * (.5 * scale - radius)
                              + normals[mask] * radius) / scale
        points = vertices @ matrix[:, :3].T + matrix[:, 3]
        return points.min(axis=0), points.max(axis=0)

    def source(self, uid):
        chain = self.calls["calls"].get(str(uid), [])
        return tuple((name, number) for name, number in
                     (self.calls["definitions"][i] for i in chain))

    def scan(self):
        layout = self.layout
        for i, row in enumerate(layout.rows):
            if not row["path"].startswith("District/") or row["phase"] == "native":
                continue
            layer = row["path"].split("/")[1]
            self.stats["district_instances"] += row["count"]
            if layer not in ("Ground", "Horizon", "Neighbors", "Rest", "North", "Tram", "TramNorth",
                             "Garden", "House"):
                continue
            data = np.frombuffer(layout.bank, "<f4", row["count"] * 16, row["buf"][0]).reshape(-1, 16)
            self.batches[i] = data
            if layer not in ("Tram", "TramNorth"):
                require(np.allclose(np.array(row["transform"]).reshape(3, 4), np.eye(3, 4)), row["path"])
            for index, record in enumerate(data):
                uid = layout.start[i] + index
                chain = self.source(uid)
                source = dict(chain)
                tag = layout.tags(uid)[0]
                x, y, z = record[[3, 7, 11]]
                if layer == "Garden":
                    if tag.startswith("yard_stage/snowbank/"):
                        self.add(i, index, "yard_snowbank", [], chain)
                    continue
                if layer == "House":
                    if "snowman" in source and "veranda" in source:
                        self.add(i, index, "front_snowmen", [], chain)
                    elif source.get("veranda") == 1 and len(chain) == 2 and 5 < x < 11 and 15 < z < 19:
                        self.add(i, index, "front_bench", [], chain)
                    elif source.get("snowCedar") == 84 or source.get("smallFir") in range(103, 108):
                        self.add(i, index, "yard_cedar", [], chain)
                    elif source.get("winterBough") in range(31, 35):
                        self.add(i, index, "yard_bough", [], chain)
                    elif source.get("hotSpring") == 1 and source.get("winterBed") == 2:
                        # 第二号种植箱中心 z=-3.96，和旧花槽 z=-3.994 重合。
                        self.add(i, index, "yard_crop_bed", [], chain)
                    elif uid == 78349 and "buildBackyard" in source:
                        self.add(i, index, "yard_cedar_foot", [], chain)
                    continue
                if layer == "TramNorth" or "bridge09" in source or "riverBridge06" in source:
                    self.protected["north_or_road_bridge"] += 1
                    if "riverBridge06" in source and 65 < x < 95 and 14 < z < 34:
                        self.keep_if_inside(i, index, "road_bridge", chain)
                    continue
                if layer == "Tram":
                    self.protected["tram_requires_stage_change"] += 1
                    continue
                if "railwayLine06" in source:
                    self.rail.add(uid)
                    if uid in EAST_SUPPORT or (x >= 93.7 - .001 and y < .1 and abs(z + 4) > 1.9):
                        self.protected["east_support"] += 1
                        continue
                    self.add(i, index, "rail", [], chain)
                    continue
                if "railTunnelHills06" in source:
                    if source.get("buildMountain") == 1 or source.get("tunnelPortal06") == 1 or (
                            "buildMountain" not in source and "tunnelPortal06" not in source and x < 80):
                        self.add(i, index, "west_hill", [], chain)
                    else:
                        self.protected["east_hill"] += 1
                    continue
                if "riverHouse06" in source or tag.startswith("river_handmade/"):
                    if source.get("riverHouse06") == 3 and source.get("hillFir06") == 12:
                        self.add(i, index, "move_house_fir", [], chain)
                        continue
                    self.protected["houses"] += 1
                    if source.get("riverHouse06") in (2, 3) or (tag and 60 < x < 74 and -38 < z < -16):
                        home = source.get("riverHouse06", 2 if z < -26.75 else 3)
                        self.home[home].append(self.bounds(row["shape"], record))
                        self.keep_if_inside(i, index, "home_" + str(home), chain)
                    continue
                if tag.startswith("bridge_handmade/") and not tag.startswith("bridge_handmade/_revetment/"):
                    self.protected["road_bridge_detail"] += 1
                    self.keep_if_inside(i, index, "road_bridge", chain)
                    continue
                if source.get("woodBench") == 1:
                    self.add(i, index, "move_bench", [], chain)
                    continue
                if source.get("flowerBed") == 4 and "gardens07" in source:
                    self.add(i, index, "move_flower_bed", [], chain)
                    continue
                if "gardens07" in source and (source.get("lantern06") == 112 or
                                              (len(chain) == 2 and abs(x - 50.45) < .001
                                               and -27.2 < z < -27.)):
                    self.add(i, index, "move_garden_lamp", [], chain)
                    continue
                if source.get("sideFence") == 2:
                    # 两端保留立柱，整段撤去中间四跨及三根立柱，连同挂灯。
                    if -28.5 < z < -24.65:
                        self.add(i, index, "east_gate_fence", [], chain)
                    continue
                if source.get("border10") == 7:
                    bounds = self.bounds(row["shape"], record)
                    if intersects(bounds, GATE):
                        kept = [] if "hedgeRun10" in source else split(record, 2, *GATE[2:])
                        self.add(i, index, "east_gate_planter", kept, chain)
                    continue
                if "districtGround" in source and y < -.18 and record[0] > 200:
                    if WEST[2] < z < WEST[3]:
                        kept = split(record, 0, *WEST[:2])
                        self.add(i, index, "ground", kept, chain)
                        self.seams.append([float(z), float(x + record[0] / 2)])
                    continue
                if not (40 < x < 96 and -62 < z < 26):
                    continue
                if "riverValley06" in source and y < -3:
                    self.protected["water_and_bed"] += 1
                    self.keep_if_inside(i, index, "water" if y > -3.1 else "bed", chain)
                    continue
                if "riverValley06" in source and min(abs(z - 14), abs(z + 50)) < .001:
                    if x < 83:
                        self.add(i, index, "move_bank_lamp", [], chain)
                    else:
                        self.protected["bank_lamps"] += 1
                    continue
                if "bankSlope" in source and x < 82:
                    if intersects(self.bounds(row["shape"], record), WEST):
                        self.add(i, index, "bank", split(record, 2, *WEST[2:]), chain)
                    continue
                if "snowBoundary06" in source and 57 < x < 74 and -44.5 < z < 21:
                    self.add(i, index, "west_boundary", [], chain)
                    continue
                tree = next((key for key in chain if key[0] in ("smallFir", "hillFir06", "snowCedar")), None)
                if tree and layer in ("Horizon", "Neighbors"):
                    self.groups[tree].append((i, index, chain))
                    continue
                if not (46 < x < 85 and -58 < z < 24):
                    continue
                if not intersects(self.bounds(row["shape"], record), WEST):
                    continue
                if tag.startswith("bridge_handmade/_revetment/") and x < 82:
                    self.add(i, index, "revetment", [], chain)
                elif "riverValley06" in source and x < 82:
                    self.add(i, index, "bank_decor", [], chain)
                else:
                    self.add(i, index, "review", None, chain)
        for group, items in self.groups.items():
            if any(intersects(self.bounds(layout.rows[i]["shape"], self.batches[i][j]), WEST)
                   or intersects(self.bounds(layout.rows[i]["shape"], self.batches[i][j]), GATE)
                   for i, j, _ in items):
                for i, j, chain in items:
                    self.add(i, j, "tree", [], chain)

    def keep_if_inside(self, i, index, reason, chain):
        row = self.layout.rows[i]
        bounds = self.bounds(row["shape"], self.batches[i][index])
        if intersects(bounds, WEST):
            self.keep.append(self.entry(i, index, reason, "keep", chain, bounds, 0))

    def entry(self, i, index, reason, action, chain, bounds, residuals):
        row = self.layout.rows[i]
        uid = self.layout.start[i] + index
        source = "/".join(f"{name}#{number}" for name, number in chain) or self.layout.tags(uid)[0]
        require(bool(source), f"缺失来源 {uid}")
        return [uid, row["path"], row["phase"], index, row["shape"], source, reason,
                action, *[round(float(v), 5) for b in bounds for v in b], residuals]

    def add(self, i, index, reason, pieces, chain):
        row = self.layout.rows[i]
        record = self.batches[i][index]
        uid = self.layout.start[i] + index
        bounds = self.bounds(row["shape"], record)
        action = "review" if pieces is None else "trim" if pieces else "remove"
        if pieces is not None:
            require(index not in self.changes[i], f"重复选择 {uid}")
            self.changes[i][index] = pieces
            require(row["visible"] == -1 and row["stride"] == 16, row["path"])
            for piece in pieces:
                test = self.bounds(row["shape"], piece)
                area = GATE if reason == "east_gate_planter" else WEST
                overlap = min(test[1][0], area[1]) - max(test[0][0], area[0])
                overlap_z = min(test[1][2], area[3]) - max(test[0][2], area[2])
                require(min(overlap, overlap_z) < .0001, f"残片越界 {uid}")
        self.stats[reason] += 1
        self.audit.append(self.entry(i, index, reason, action, chain, bounds, len(pieces or [])))

    def check_gate(self):
        # 直接检查输出几何，包括没有进入选择规则的原批次。
        for i, batch in self.batches.items():
            row = self.layout.rows[i]
            if row["path"].startswith("District/Tram"):
                continue
            for j, record in enumerate(batch):
                if not (43 < record[3] < 78 and -34 < record[11] < -20):
                    continue
                for piece in self.changes[i].get(j, [record]):
                    bounds = self.bounds(row["shape"], piece)
                    if bounds[1][1] > .06 and intersects(bounds, GATE):
                        raise ValueError(f"东门余留障碍 {self.layout.start[i] + j}")

    def generate(self):
        self.scan()
        self.check_gate()
        require(len(self.seams) == 38 and sorted(z for z, _ in self.seams) == list(range(-54, 21, 2)),
                "地面条带缺失")
        require(len(self.rail) == 458 and EAST_SUPPORT <= self.rail, "铁路清单变化")
        require(self.stats["west_hill"] == 2251 and self.stats["move_bench"] == 18, "组数变化")
        require(self.stats["east_gate_fence"] == 21, "围栏跨数变化")
        require(self.stats["move_flower_bed"] == 131 and self.stats["move_garden_lamp"] == 10,
                "庭院摆件变化")
        require(self.stats["bank"] == 35, "西岸坡块数变化")
        require(self.stats["revetment"] == 91, "驳岸数量变化")
        require(self.stats["move_bank_lamp"] == 16 and self.protected["bank_lamps"] == 8,
                "西岸灯组变化")
        require(self.stats["front_bench"] == 16 and self.stats["front_snowmen"] == 30,
                "前院旧装饰变化")
        require(self.stats["yard_snowbank"] == 25 and self.stats["yard_cedar"] == 714 and
                self.stats["yard_bough"] == 43 and self.stats["yard_cedar_foot"] == 1 and
                self.stats["yard_crop_bed"] == 140,
                "后院选区变化")
        require(self.stats["move_house_fir"] > 0 and self.protected["east_support"] == 26,
                "附属杉树或东岸承重件变化")
        require(len(self.home) == 2 and all(self.home.values()), "住宅缺失")
        require(not {v[0] for v in self.keep} & {v[0] for v in self.audit}, "保留件进入差分")
        require(len({v[0] for v in self.audit}) == len(self.audit), "记录重复")
        patches = []
        for i, edits in sorted(self.changes.items()):
            row = self.layout.rows[i]
            before = self.batches[i]
            after = b"".join(piece.tobytes() for index, original in enumerate(before)
                             for piece in edits.get(index, [original]))
            shape = self.layout.src["meshes"][row["shape"]]
            surface, = shape["surfaces"]
            patches.append({"path": row["path"].removeprefix("District/"),
                            "phase": row["phase"], "count": len(before),
                            "mesh": shape["type"], "vertices": surface["v"][1] // 12,
                            "before": sha(before.tobytes()), "after": sha(after),
                            "data": base64.b64encode(after).decode("ascii")})
        homes = {}
        for key, bounds in self.home.items():
            homes[key] = [np.min([b[0] for b in bounds], axis=0).tolist(),
                          np.max([b[1] for b in bounds], axis=0).tolist()]
        report = {"layout": self.layout.digest, "sources": self.hashes,
                  "yard_xxzz": [0.3, 3.3, -8., -1.5], "front_xxzz": [5., 11., 15., 19.],
                  "old_snowbank": [8.58, -6.08], "front_snowmen": [[5.197, 17.32], [6.426, 17.39]],
                  "old_bench": [8.31, 15.932], "old_flower_bed": [1.63, -3.994],
                  "west_xxzz": WEST, "gate_xxzz": GATE, "houses": homes,
                  "gate_axis_z": -26.75, "gate_width": 2.4,
                  "rail_east_support_uids": sorted(self.rail - {v[0] for v in self.audit if v[6] == "rail"}),
                  "preserve": {"river_bed_and_water": "all", "east_bank": "all",
                               "road_bridge": "riverBridge06, bridge_handmade except _revetment",
                               "north": "bridge09, TramNorth", "tram": "District/Tram (stage action required)"},
                  "review": {"tea": "North/teaSideScape09, streetProps09",
                             "street_lamps": "Ground/streetLamp#26..28",
                             "east_bank": "east bank pieces intersecting the rectangle"},
                  "remount": {"bench": [49.55, -28.6], "lamp": [50.45, -27.15],
                              "bed": [50., -25.], "fir": [64.05749, -25.7],
                              "bank_lamps": [[68.27929, -50.], [76.39918, 14.]]},
                  "ground_top": -.137, "water_top": -2.81, "bed_top": -3.22,
                  "old_ground_edges_z_center_x_end": sorted(self.seams),
                  "selection": dict(self.stats), "protected": dict(self.protected),
                  "keep_in_west": dict(Counter(v[6] for v in self.keep)),
                  "road_bridge_min_z": min(v[10] for v in self.keep if v[6] == "road_bridge"),
                  "batches": len(patches), "changed": sum(len(v) for v in self.changes.values()),
                  "residuals": sum(len(p) for v in self.changes.values() for p in v.values())}
        return report, patches


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=OUT, help="裁切清单与场景差分输出目录")
    parser.add_argument("--check", action="store_true", help="只复算比对，不写输出")
    args = parser.parse_args()
    survey = Survey()
    report, patches = survey.generate()
    # 附加已选件的中心和网格编号，供打包时匹配原始遮挡盒、灯点。
    removed = []
    for record in survey.audit:
        if record[7] != "remove" or record[2] != "base":
            continue
        uid = record[0]
        value = survey.layout.record(uid)
        removed.append([uid, record[6], value[3], value[7], value[11], value[15]])
    output = {"report.json": json.dumps(report, ensure_ascii=False, indent=2).encode(),
              "patch.json": json.dumps({"version": 1, "batches": patches, "removed": removed}, indent=2).encode()}
    for name, records in (("selection.csv", survey.audit), ("keep.csv", survey.keep)):
        out = io.StringIO(newline="")
        writer = csv.writer(out)
        writer.writerow(["uid", "path", "phase", "index", "mesh", "source", "reason", "action",
                         "xmin", "ymin", "zmin", "xmax", "ymax", "zmax", "residuals"])
        writer.writerows(sorted(records))
        output[name] = out.getvalue().encode("utf-8-sig")
    if args.check:
        for name, data in output.items():
            require((args.out / name).read_bytes() == data, name)
    else:
        args.out.mkdir(parents=True, exist_ok=True)
        for name, data in output.items():
            (args.out / name).write_bytes(data)
    print(json.dumps({k: v for k, v in report.items() if not k.startswith("old_ground")}, ensure_ascii=False))
    print("OK", len(survey.audit), "audit records", len(patches), "batches")


if __name__ == "__main__":
    main()
