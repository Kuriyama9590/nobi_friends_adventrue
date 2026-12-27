"""从可编辑雪杉母版导出原网格和旧街区地标。只计算摆位与灯泡挂点，不生成几何。"""
import csv
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
from layout import Layout


def points(obj):
    """Blender 世界坐标转换为 Godot 的右手坐标。"""
    world = obj.matrix_world
    for v in obj.data.vertices:
        co = world @ v.co
        yield co.x, co.z, -co.y


def export_lod(collection, out, slot):
    collection.hide_render = False
    collection.hide_viewport = False
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    geometry = defaultdict(list)
    for obj in collection.all_objects:
        if obj.type != "MESH":
            continue
        kind = obj["part"]
        geometry[kind].extend(points(obj))
        obj.select_set(True)
        obj.name = kind + "_" + str(slot)
    if not {"trunk", "needles"}.issubset(geometry) or set(geometry) - {"trunk", "branches", "needles", "snow", "support"}:
        raise ValueError("请按母版指定树干和树冠的 part 属性")
    # 底部树干略低于地面。以地面截面中心作脚点，冠幅按所有顶点的实际最大半径计算。
    trunk = geometry["trunk"]
    y0 = min(v[1] for v in trunk)
    base = [v for v in trunk if v[1] < y0 + .06]
    cx, cz = (sum(v[axis] for v in base) / len(base) for axis in (0, 2))
    height = max(y for vs in geometry.values() for _, y, _ in vs)
    radius = max(math.hypot(x - cx, z - cz) for vs in geometry.values() for x, _, z in vs)
    if not 1 < height < 40 or not .4 < radius < 12 or not -.75 < y0 < .02:
        raise ValueError("请以米为单位对齐树根与地面")
    snow = [( (x - cx) / radius, y / height, (z - cz) / radius) for x, y, z in geometry["snow"]]
    filepath = out / f"spruce{slot}.glb"
    result = bpy.ops.export_scene.gltf(filepath=str(filepath), export_format="GLB",
                                      use_selection=True, export_yup=True, export_extras=True,
                                      export_animations=False, export_cameras=False, export_lights=False,
                                      export_normals=True, export_skins=False, export_morph=False)
    if "FINISHED" not in result:
        raise RuntimeError(f"导出失败 {filepath.name}")
    collection.hide_viewport = True
    anchor = {"base": [cx, 0., cz], "height": height, "radius": radius}
    if geometry.get("support"):
        bottom = min(geometry["support"], key=lambda p: p[1])
        anchor["foot"] = [(bottom[0] - cx) / radius, bottom[1] / height, (bottom[2] - cz) / radius]
    return anchor, snow


def lamp_catalog(rows, exchange):
    lamps = defaultdict(list)
    layout = Layout(exchange)
    with (rows / "tree_parts.csv").open(encoding="utf-8-sig") as stream:
        for part in csv.DictReader(stream):
            if part["status"] != "replace" or part["role"] != "lamp":
                continue
            record = layout.record(int(part["uid"]))
            lamps[part["tree"]].append((part["uid"], *record[3:12:4]))
    return lamps


# 一件树木是一个 Blender 资产集合，两档细节用同一树种的前后两个槽位。
SPECIES = ("snowy-spruce", "snowy-pine", "young-spruce", "pruned-garden-pine", "rowan")


def river_sites(manifest, open_file, anchors):
    """坡面跟随母版，换坡时重新导出即更新树根。不上采样或新造地表。"""
    open_file("river_terrain.blend")
    ground = bpy.data.objects["Ground"]
    inv = ground.matrix_world.inverted()
    down = (inv.to_3x3() @ Vector((0, 0, -1))).normalized()
    def surface(x, z):
        hit, point, _, _ = ground.ray_cast(inv @ Vector((x, -z, 12)), down)
        if not hit:
            raise ValueError(f"树位 {x}, {z} 已离开草坡")
        return (ground.matrix_world @ point).z

    custom = {}
    for name, kind, x, z, h, r, heading in manifest["河坡"]:
        angle = math.radians(heading)
        base = surface(x, z) - .017
        slot = 2 * manifest["树种"].index(kind)
        # 庭松有一根偏离树心的竹撑，两档细节都要落地，过陡的树位由美术换朝向。
        y = base
        for anchor in anchors[slot:slot + 2]:
            if "foot" not in anchor:
                continue
            dx, dy, dz = anchor["foot"]
            cs, sn = math.cos(angle), math.sin(angle)
            foot_y = surface(x + r * (cs * dx + sn * dz), z + r * (cs * dz - sn * dx))
            y = min(y, foot_y - h * dy - .012)
        if y < base - .07:
            raise ValueError(f"请调整 {name} 的朝向，让竹撑落在上坡侧")
        custom[name] = (kind, [x, y, z], h, r, angle)
    for name, kind, x, y, z, h, r, heading in manifest["街景"]:
        custom[name] = (kind, [x, y, z], h, r, math.radians(heading))
    return custom


def planting(entries, manifest, custom):
    species = manifest["树种"]
    # 远宅周围的树仍属 Horizon。只改母版的摆位、朝向和比例，不改变公园的显隐和细节层级。
    backdrop = {f"ridgeFir24#{i}": (kind, x, z, height, radius, heading)
                for i, kind, x, z, height, radius, heading in manifest.get("远林", [])}
    choices = {f"snowCedar#{i}": species.index(kind)
               for belt in ("灯树换种", "景观林") for kind, ids in manifest[belt].items() for i in ids}
    for i, item in enumerate(entries):
        if item["status"] not in ("replace", "replace_at_source"):
            continue
        name = item["id"]
        layer = item["layer"]
        variant = item["prototype"]
        tint = .5 + .5 * math.sin(i * 89.42 + item["position"][0])
        if name in backdrop:
            if layer != "Horizon" or variant != "ridge_far" or name in custom:
                raise ValueError(f"远林只可摆放独立的背景树位 {name}")
            kind, x, z, h, r, heading = backdrop.pop(name)
            pos = [x, item["position"][1], z]
            angle = math.radians(heading)
            family = species.index(kind)
        elif name in custom:
            kind, pos, h, r, angle = custom.pop(name)
            family = species.index(kind)
            if variant == "ridge_far":
                # 原背景树移至实际河坡后归公园层，近看也切高精度。
                layer, variant = "RiverPark", "park_edge"
        else:
            pos = item["position"]
            x, _, z = pos
            family = choices.get(name, 0)
            ridge = variant.startswith("ridge_")
            angle = item["yaw_rad"] if ridge else math.remainder(i * 2.39996323, math.tau)
            h, r = item["visible_height"], item["radius"]
            if ridge:
                # 远山以两大树种为主，在林缘夹少量幼树；山肩和路边的轮廓不同。
                mass = math.sin(.32 * x + .12 * z) + .53 * math.cos(.34 * z - .17 * x)
                family = 1 if mass + .87 * math.sin(2.41 * i) > .30 else 0
                if h < 5.1 and math.cos(.734 * i) < -.45:
                    family = 2
                h *= (.79 + .20 * tint) if family != 2 else (.56 + .14 * tint)
                r *= .866 + .126 * math.cos(3.7321 * i)
            elif family == 3:
                h = min(h, r * 1.05)
                r *= .86
            elif family in (2, 4):
                h *= (.60 if family == 2 else .72) + .09 * tint
                r *= .81 + .17 * tint
            else:
                h *= .899 + .101 * tint
                r *= (.79 if family else .742) + .114 * math.cos(1.63 * i)
        yield {"id": name, "layer": layer, "type": variant, "species": family,
               "root": pos, "height": h, "radius": r, "yaw": angle, "tint": tint}, item
    if custom:
        raise ValueError(f"未匹配到树位 {list(custom)}")
    if backdrop:
        raise ValueError(f"未匹配到背景树位 {list(backdrop)}")


def export_locations(rows, out, branches, origin, manifest, custom):
    entries = json.loads((rows / "tree_points.json").read_text(encoding="utf-8"))
    lamps = lamp_catalog(rows, ROOT / "artwork/winter/exchange")
    trees = {}
    for species, snow in branches.items():
        if not snow:
            continue
        sockets = KDTree(len(snow))
        for i, (x, y, z) in enumerate(snow):
            sockets.insert((x, y * 2.45, z), i)
        sockets.balance()
        trees[species] = sockets
    sites, lit = [], {}
    for site, item in planting(entries, manifest, custom):
        sites.append(site)
        parts = lamps.get(site["id"], [])
        if not parts:
            continue
        species = site["species"]
        sockets = trees[species]
        snow = branches[species]
        x0, y0, z0 = site["root"]
        radius, h = site["radius"], site["height"]
        cs, sn = math.cos(site["yaw"]), math.sin(site["yaw"])
        ox, oy, oz = item["position"]
        # 旧分布始终按旧树心归一化，再投到新树的实际雪枝，树位平移不会把灯挤到一边。
        used = []
        for uid, x, y, z in parts:
            dx, dz = (x - ox) / item["radius"], (z - oz) / item["radius"]
            level = (y - oy) / item["visible_height"]
            if species == 1:
                level = .593 + .354 * level
            target = (cs * dx - sn * dz, level * 2.45, sn * dx + cs * dz)
            for _, index, _ in sockets.find_n(target, 384):
                sx, sy, sz = snow[index]
                outward = radius + min(.022, h * .004)
                p = (x0 + outward * (cs * sx + sn * sz), y0 + sy * h, z0 + outward * (-sn * sx + cs * sz))
                if all(math.dist(p, q) > min(.094, h * .033) for q in used):
                    used.append(p)
                    lit[uid] = p
                    break
            if uid not in lit:
                raise ValueError(f"请在 Blender 为 {uid} 调整灯间距")
    if len(sites) != 393 or len(lit) != 574:
        raise ValueError(f"请复核树和灯的清单 {len(sites)}, {len(lit)}")
    for name, doc in [("lamps", lit), ("spruces", {"anchors": origin, "sites": sites})]:
        (out / (name + ".json")).write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"林木点位 {len(sites)}，枝灯挂点 {len(lit)}")
    return sites


def bake_contact(out, sites, bounds):
    """只烘焙树根与石基的近地遮光。共用一张单通道数据图，不加树影模型或逐帧遍历。"""
    # 同 river_terrain.gd 的西岸范围，世界坐标 16 像素/米。
    x = 53. + (np.arange(480, dtype=np.float32)[None, :] + .5) / 16.
    z = -55. + (np.arange(1216, dtype=np.float32)[:, None] + .5) / 16.
    shade = np.zeros((1216, 480), dtype=np.float32)
    for site in sites:
        px, _, pz = site["root"]
        if site["id"] == "snowCedar#102" or not (53. <= px <= 83. and -55. <= pz <= 21.):
            continue
        rad = site["radius"]
        distance = (x - px) ** 2 + (z - pz) ** 2
        # 高干松和花楸的低枝更少，树下能透进更多天光。
        weight = (.17, .085, .193, .13, .115)[site["species"]]
        crown = weight * np.exp(-1.92 * distance / (rad * rad))
        foot = .32 * np.exp(-distance / (.10 + rad * .093) ** 2)
        np.maximum(shade, crown + foot, out=shade)
    x0, x1, z0, z1 = bounds
    wall = np.maximum(np.maximum(x0 - x, x - x1), 0.) ** 2 + np.maximum(np.maximum(z0 - z, z - z1), 0.) ** 2
    np.maximum(shade, .245 * np.exp(-wall * 15.) + .092 * np.exp(-wall * 1.85), out=shade)
    (out / "ground_ao.r8").write_bytes(np.rint(255 * shade).astype(np.uint8).tobytes())


def export_stone(out):
    asset = next(c for c in bpy.context.scene.collection.children if c.get("unit_id") == 955)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in asset.all_objects:
        obj.select_set(True)
    result = bpy.ops.export_scene.gltf(filepath=str(out / "tea_foundation.glb"), export_format="GLB",
                                      use_selection=True, export_yup=True, export_materials="NONE",
                                      export_animations=False, export_cameras=False, export_lights=False)
    if "FINISHED" not in result:
        raise RuntimeError("茶屋石基导出失败")
    (out / "tea_finish.json").write_text(json.dumps(list(asset["finish"])), encoding="utf-8")
    vertices = [v for o in asset.all_objects if o.type == "MESH" for v in points(o)]
    return [fn(p[axis] for p in vertices) for axis in (0, 2) for fn in (min, max)]


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    if len(args) != 3:
        raise SystemExit("spruce_export.py -- snow_spruce.blend 清点目录 输出目录")
    src, rows, out = (Path(v).resolve() for v in args)
    out.mkdir(parents=True, exist_ok=True)

    def open_file(name):
        bpy.ops.wm.open_mainfile(filepath=str(src.with_name(name)), load_ui=False, use_scripts=False)

    manifest = json.loads(src.with_name("planting.json").read_text(encoding="utf-8"))
    meta, branches = [], {}
    for idx, slug in enumerate(SPECIES):
        if idx == 0:
            open_file(src.name)
        if idx == 1:
            open_file("winter_grove.blend")
        groups = {c["detail"]: c for c in bpy.context.scene.collection.children
                  if "detail" in c and c.get("species", "snowy-spruce") == slug}
        for i in (0, 1):
            anchor, branch = export_lod(groups[i], out, idx * 2 + i)
            meta.append(anchor)
            if i == 0:
                branches[idx] = branch
    custom = river_sites(manifest, open_file, meta)
    sites = export_locations(rows, out, branches, meta, manifest, custom)
    open_file("tea_foundation.blend")
    bounds = export_stone(out)
    bake_contact(out, sites, bounds)


if __name__ == "__main__":
    main()
