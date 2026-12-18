"""不依赖 Godot 或制图包的图纸与运行时位置核验。运行 python -B game/tests/hills_plan.py。"""
import json
from math import dist
from pathlib import Path

root = Path(__file__).resolve().parents[2]


def read(name):
    return json.loads((root / name).read_text(encoding="utf-8"))


def distance_to_segment(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    length_squared = dx*dx + dy*dy
    if not length_squared:
        return dist(p, a)
    t = ((p[0]-a[0])*dx + (p[1]-a[1])*dy) / length_squared
    t = max(0., min(1., t))
    return dist(p, (a[0] + t*dx, a[1] + t*dy))


def audit():
    plan = read("docs/磨坊镇/五版/朝向.json")
    lanes = read("docs/磨坊镇/街巷试排/街巷.json")
    data = read("game/mill_hills/layout.json")
    houses = {h["id"]: h for h in data["houses"]}
    assert len(houses) == len(plan) == 81
    assert houses.keys() == {h["id"] for h in plan}
    changed = set()
    for src in plan:
        h = houses[src["id"]]
        assert h["name"] == src["name"] and h["floors"] == src["floors"]
        if (h["outline"], h["angle"], h["door"], h["stop"]) != (
                src["corners"], src["angle"], src["door"], src["stop"]):
            changed.add(h["id"])
    assert changed == {"04", "L01", "L02", "N02", "N03"}, changed
    outlines = {h["name"]: h["outline"] for h in houses.values()}
    outlines.update(data["fixed"])
    for prop in lanes["obstacles"]:
        assert outlines[prop["name"]] == [[round(v, 4) for v in pt] for pt in prop["xy"]], prop["name"]
    assert data["roads"][-2:] == lanes["paths"]
    # 只检查落点。长凳、木栏全长与队伍运动由引擎另测。
    samples = [(121.8,43.1),(140,43),(151,64),(116,73),
               (120,109),(136,109),(120,117),(136,117),
               (230,183),(146.5,178.5),(122,110),(228,146),(223,24),
               (21.7,121),(23.23,121),(24.76,121),(32,122),(34.7,122),
               (14,199),(18,202),(24,198),(32,202),(37,199),(40,202)]
    assert data["trees"] and data["roads"]
    for p in samples:
        assert all(dist(p, tree[:2]) >= 2 for tree in data["trees"]), ("树", p)
        assert all(dist(p, h["stop"]) >= 1.6 for h in houses.values()), ("门", p)
        for road in data["roads"]:
            line = road["xy"]
            width = road["width"]
            assert all(distance_to_segment(p, a, b) >= width/2 + .3
                       for a, b in zip(line, line[1:])), (road["name"], p)
    print("五版一致", len(plan)-len(changed), "街巷调整", sorted(changed),
          "街巷轮廓", len(lanes["obstacles"]), "树", len(data["trees"]), "外景落点", len(samples))


if __name__ == "__main__":
    audit()
