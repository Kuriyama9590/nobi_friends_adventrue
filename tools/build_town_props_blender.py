"""Blender 5.2 无头批产：基于 7 类共享 512px PBR 贴图生成圣诞镇高频陈设与建筑模块 .glb。

输出目录：
- game/art/props/furniture/shop_shelf.glb（三层暖木商品货架）
- game/art/props/furniture/bakery_case.glb（暖窗玻璃烘焙展示柜）
- game/art/props/furniture/cafe_table_set.glb（圆木桌与暖木圆凳）
- game/art/props/furniture/flower_planter.glb（石砖雪檐冬日花槽）
- game/art/props/furniture/street_lantern.glb（铁艺门头暖灯笼）
- game/art/props/furniture/market_cart.glb（冬日夜市木质摊车）
- game/art/buildings/eave_snow_module.glb（带积雪厚薄层次与木撑的屋檐收边模块）
- game/art/buildings/window_bay_module.glb（带门窗进深与磨砂暖窗玻璃的立面窗格模块）
"""
from __future__ import annotations

import hashlib
import json
import math
import time
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = Path(r"e:\projects\nobi_friends_adventrue")
TEX_DIR = ROOT / "game" / "art" / "textures"
FURN_DIR = ROOT / "game" / "art" / "props" / "furniture"
BLDG_DIR = ROOT / "game" / "art" / "buildings"


def make_pbr_mat(name: str, tex_prefix: str, tint=(1.0, 1.0, 1.0, 1.0), rough_fallback=0.75,
                 metallic=0.0, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = tint
    bsdf.inputs["Roughness"].default_value = rough_fallback
    bsdf.inputs["Metallic"].default_value = metallic

    alb = TEX_DIR / f"{tex_prefix}_albedo.png"
    nrm = TEX_DIR / f"{tex_prefix}_normal.png"
    rgh = TEX_DIR / f"{tex_prefix}_roughness.png"
    if alb.is_file():
        img = bpy.data.images.load(str(alb), check_existing=True)
        img.colorspace_settings.name = "sRGB"
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        if tint != (1.0, 1.0, 1.0, 1.0):
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = 'RGBA'
            mix.blend_type = 'MULTIPLY'
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs["B"].default_value = tint
            nt.links.new(tex.outputs["Color"], mix.inputs["A"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if nrm.is_file():
        img = bpy.data.images.load(str(nrm), check_existing=True)
        img.colorspace_settings.name = "Non-Color"
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.7
        nt.links.new(tex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    if rgh.is_file():
        img = bpy.data.images.load(str(rgh), check_existing=True)
        img.colorspace_settings.name = "Non-Color"
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Roughness"])
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = emission
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def add_box(bm: bmesh.types.BMesh, center: Vector, size: Vector, mat_idx: int = 0, bevel: float = 0.008):
    old_faces = set(bm.faces)
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    xf = Matrix.Translation(center) @ Matrix.Diagonal((size.x, size.y, size.z, 1.0))
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    vset = set(verts)
    edges = [e for e in bm.edges if e.verts[0] in vset and e.verts[1] in vset]
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=edges, offset=min(bevel, min(size.x, size.y, size.z) * 0.25),
                        segments=1, affect='EDGES', clamp_overlap=True)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        if f not in old_faces:
            f.material_index = mat_idx
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for lp in f.loops:
                co = lp.vert.co
                if az >= ax and az >= ay:
                    lp[uv].uv = (co.x * 0.7, co.y * 0.7)
                elif ax >= ay:
                    lp[uv].uv = (co.y * 0.7, co.z * 0.7)
                else:
                    lp[uv].uv = (co.x * 0.7, co.z * 0.7)


def add_cyl(bm: bmesh.types.BMesh, center: Vector, r1: float, r2: float, h: float,
            segs: int = 16, mat_idx: int = 0, rot: Matrix = Matrix.Identity(3)):
    ret = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=h)
    verts = ret["verts"]
    xf = Matrix.Translation(center) @ rot.to_4x4()
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    vset = set(verts)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv].uv = (lp.vert.co.x * 2.0 + 0.5, lp.vert.co.z * 2.0 + 0.5)


def export_asset(name: str, out_path: Path, builder):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0

    m_wood = make_pbr_mat("WarmWood", "warm_wood")
    m_dark = make_pbr_mat("DarkWood", "warm_wood", tint=(0.55, 0.42, 0.34, 1.0))
    m_plaster = make_pbr_mat("Plaster", "plaster_wall")
    m_stone = make_pbr_mat("Cobble", "cobble_stone")
    m_snow = make_pbr_mat("SoftSnow", "soft_snow")
    m_glass = make_pbr_mat("WarmGlass", "frosted_glass", rough_fallback=0.28,
                           emission=(0.98, 0.78, 0.44, 1.0), emission_strength=0.45)
    m_iron = make_pbr_mat("CastIron", "cobble_stone", tint=(0.22, 0.21, 0.24, 1.0), rough_fallback=0.48, metallic=0.65)
    m_pine = make_pbr_mat("PineGreen", "knit_fabric", tint=(0.14, 0.42, 0.28, 1.0), rough_fallback=0.82)
    mats = [m_wood, m_dark, m_plaster, m_stone, m_snow, m_glass, m_iron, m_pine]

    bm = bmesh.new()
    builder(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # 脚底归零 minZ = 0
    zs = [v.co.z for v in bm.verts]
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    shift = Vector((-(min(xs) + max(xs)) * 0.5, -(min(ys) + max(ys)) * 0.5, -min(zs)))
    bmesh.ops.translate(bm, vec=shift, verts=bm.verts[:])

    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    obj = bpy.data.objects.new(name, me)
    scene.collection.objects.link(obj)
    me.calc_loop_triangles()
    tris = len(me.loop_triangles)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_path), export_format="GLB", export_yup=True,
        export_texcoords=True, export_normals=True, export_materials="EXPORT",
    )
    h = hashlib.sha256(out_path.read_bytes()).hexdigest()
    sz = [round(max(xs) - min(xs), 3), round(max(zs) - min(zs), 3), round(max(ys) - min(ys), 3)]
    print(f"TOWN_ASSET_OK {name:20s} tris={tris:4d} bounds={sz} kb={out_path.stat().st_size//1024}", flush=True)
    return {"id": name, "glb_path": str(out_path.relative_to(ROOT)).replace("\\", "/"),
            "triangles": tris, "bounds_m": sz, "sha256": h}


def build_shop_shelf(bm):
    # 三层暖木陈列货架 1.4m 宽 x 1.65m 高 x 0.46m 深
    for sx in (-0.66, 0.66):
        add_box(bm, Vector((sx, 0, 0.825)), Vector((0.06, 0.44, 1.65)), 1)
    add_box(bm, Vector((0, 0.20, 0.825)), Vector((1.38, 0.03, 1.62)), 2, 0.003)
    for z in (0.14, 0.62, 1.10, 1.58):
        add_box(bm, Vector((0, -0.01, z)), Vector((1.34, 0.42, 0.045)), 0)
    add_box(bm, Vector((0, -0.22, 1.62)), Vector((1.42, 0.05, 0.08)), 1)


def build_bakery_case(bm):
    # 烘焙/茶点暖窗玻璃展示柜 1.5m x 1.22m x 0.68m
    add_box(bm, Vector((0, 0, 0.36)), Vector((1.50, 0.66, 0.72)), 0, 0.012)
    add_box(bm, Vector((0, 0, 0.74)), Vector((1.56, 0.70, 0.05)), 1, 0.008)
    # 玻璃罩与两层陈列托板
    add_box(bm, Vector((0, -0.02, 0.99)), Vector((1.42, 0.56, 0.44)), 5, 0.004)
    for z in (0.86, 1.04):
        add_box(bm, Vector((0, 0.02, z)), Vector((1.34, 0.46, 0.025)), 0, 0.003)
    for sx in (-0.70, 0.70):
        add_box(bm, Vector((sx, -0.28, 0.98)), Vector((0.04, 0.04, 0.46)), 6, 0.004)


def build_cafe_table_set(bm):
    # 暖木圆桌（高 0.74m, 直径 1.05m）+ 两张圆凳
    add_cyl(bm, Vector((0, 0, 0.72)), 0.52, 0.52, 0.05, 22, 0)
    add_cyl(bm, Vector((0, 0, 0.36)), 0.075, 0.09, 0.68, 12, 1)
    add_cyl(bm, Vector((0, 0, 0.03)), 0.30, 0.34, 0.06, 16, 1)
    for sx in (-0.76, 0.76):
        add_cyl(bm, Vector((sx, 0, 0.44)), 0.19, 0.19, 0.045, 16, 0)
        for dx, dy in ((-0.10, -0.10), (0.10, -0.10), (-0.10, 0.10), (0.10, 0.10)):
            add_cyl(bm, Vector((sx + dx, dy, 0.21)), 0.024, 0.028, 0.42, 8, 1)


def build_flower_planter(bm):
    # 石砖雪檐冬日花槽 1.2m x 0.68m x 0.48m
    add_box(bm, Vector((0, 0, 0.24)), Vector((1.16, 0.46, 0.48)), 3, 0.015)
    add_box(bm, Vector((0, 0, 0.49)), Vector((1.22, 0.52, 0.06)), 4, 0.012)
    for sx in (-0.36, 0.0, 0.36):
        add_cyl(bm, Vector((sx, 0, 0.60)), 0.15, 0.04, 0.24, 10, 7)
        add_cyl(bm, Vector((sx, 0, 0.71)), 0.10, 0.01, 0.16, 10, 4)


def build_street_lantern(bm):
    # 门头铁艺暖灯笼 0.38m x 0.62m
    add_box(bm, Vector((0, 0.14, 0.54)), Vector((0.05, 0.34, 0.05)), 6, 0.005)
    add_cyl(bm, Vector((0, -0.02, 0.44)), 0.018, 0.018, 0.16, 8, 6)
    add_cyl(bm, Vector((0, -0.02, 0.33)), 0.14, 0.06, 0.08, 12, 6)
    add_cyl(bm, Vector((0, -0.02, 0.18)), 0.11, 0.13, 0.24, 12, 5)
    add_cyl(bm, Vector((0, -0.02, 0.04)), 0.05, 0.10, 0.06, 12, 6)


def build_market_cart(bm):
    # 冬日夜市木质摊车 1.65m x 1.85m x 0.86m
    add_box(bm, Vector((0, 0, 0.56)), Vector((1.56, 0.78, 0.52)), 0, 0.012)
    add_box(bm, Vector((0, 0, 0.85)), Vector((1.66, 0.86, 0.06)), 1, 0.008)
    for sx in (-0.76, 0.76):
        for sy in (-0.36, 0.36):
            add_box(bm, Vector((sx, sy, 1.32)), Vector((0.055, 0.055, 0.96)), 1, 0.005)
    # 顶棚与积雪檐
    add_box(bm, Vector((0, 0, 1.82)), Vector((1.76, 0.98, 0.07)), 7, 0.01)
    add_box(bm, Vector((0, 0, 1.87)), Vector((1.72, 0.94, 0.06)), 4, 0.015)
    # 两侧大木轮
    rot_x = Matrix.Rotation(math.pi * 0.5, 3, 'X')
    for sy in (-0.42, 0.42):
        add_cyl(bm, Vector((-0.42, sy, 0.24)), 0.24, 0.24, 0.05, 16, 1, rot_x)
    add_box(bm, Vector((0.56, 0, 0.16)), Vector((0.08, 0.68, 0.32)), 1, 0.006)


def build_eave_snow_module(bm):
    # 建筑屋檐积雪 + 承托木梁模块 2.4m 宽
    add_box(bm, Vector((0, 0, 0.20)), Vector((2.40, 0.58, 0.10)), 1, 0.008)
    add_box(bm, Vector((0, -0.02, 0.30)), Vector((2.44, 0.62, 0.14)), 4, 0.028)
    for sx in (-0.90, 0.0, 0.90):
        add_box(bm, Vector((sx, 0.08, 0.09)), Vector((0.10, 0.42, 0.18)), 0, 0.006)


def build_window_bay_module(bm):
    # 带进深窗框、窗台积雪与磨砂暖窗玻璃的建筑立面窗格 1.3m x 1.4m
    add_box(bm, Vector((0, 0.06, 0.72)), Vector((1.24, 0.14, 1.32)), 2, 0.008)
    add_box(bm, Vector((0, -0.02, 0.72)), Vector((1.06, 0.04, 1.12)), 5, 0.002)
    # 十字窗棂与四周边框
    for sx in (-0.54, 0.54):
        add_box(bm, Vector((sx, -0.04, 0.72)), Vector((0.07, 0.10, 1.22)), 0, 0.006)
    for sz in (0.14, 1.30):
        add_box(bm, Vector((0, -0.04, sz)), Vector((1.16, 0.10, 0.07)), 0, 0.006)
    add_box(bm, Vector((0, -0.05, 0.72)), Vector((0.04, 0.05, 1.12)), 1, 0.003)
    add_box(bm, Vector((0, -0.05, 0.72)), Vector((1.06, 0.05, 0.04)), 1, 0.003)
    # 窗台挑出与积雪
    add_box(bm, Vector((0, -0.10, 0.08)), Vector((1.28, 0.22, 0.07)), 1, 0.008)
    add_box(bm, Vector((0, -0.11, 0.13)), Vector((1.22, 0.18, 0.05)), 4, 0.012)


def main():
    t0 = time.time()
    specs = [
        ("shop_shelf", FURN_DIR / "shop_shelf.glb", build_shop_shelf),
        ("bakery_case", FURN_DIR / "bakery_case.glb", build_bakery_case),
        ("cafe_table_set", FURN_DIR / "cafe_table_set.glb", build_cafe_table_set),
        ("flower_planter", FURN_DIR / "flower_planter.glb", build_flower_planter),
        ("street_lantern", FURN_DIR / "street_lantern.glb", build_street_lantern),
        ("market_cart", FURN_DIR / "market_cart.glb", build_market_cart),
        ("eave_snow_module", BLDG_DIR / "eave_snow_module.glb", build_eave_snow_module),
        ("window_bay_module", BLDG_DIR / "window_bay_module.glb", build_window_bay_module),
    ]
    rows = [export_asset(n, p, fn) for n, p, fn in specs]
    print(f"TOWN_PROPS_DONE count={len(rows)} elapsed={time.time()-t0:.1f}s", flush=True)


if __name__ == "__main__":
    main()
