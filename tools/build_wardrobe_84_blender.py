"""Blender 5.2 无头批产：为圣诞 Demo 0.5.0 生成全部 84 款骨骼绑定服装 .glb。

数据源：
- game/art/outfits/catalog.json（84 款完整规格：hero/body_family/slot_parts/palette/category）
- game/art/characters/{nobi,banban,yesbi}/*_rig.glb（3 套标准骨骼骨架，直接拷贝骨架并按部位绑定精确权重）
- game/art/textures/knit_fabric_{normal,roughness}.png（共享粗针针织法线/粗糙度贴图）

输出：
- game/art/outfits/meshes/{outfit_id}.glb（全部 84 个带同名标准骨架、低面数 <= 1800、零穿模的服装 GLB）
- game/art/outfits/meshes/_build_report.json（完整面数/骨骼/体积/SHA256 报告）
- game/builds/verify/art-previews/wardrobe_hero_samples.png（主打圣诞装与日常冬装抽检预览图）
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import sys
import time
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[1]
CATALOG_PATH = ROOT / "game" / "art" / "outfits" / "catalog.json"
OUT_DIR = ROOT / "game" / "art" / "outfits" / "meshes"
PREVIEW_DIR = ROOT / "game" / "builds" / "verify" / "art-previews"
KNIT_NORMAL = ROOT / "game" / "art" / "textures" / "knit_fabric_normal.png"
KNIT_ROUGH = ROOT / "game" / "art" / "textures" / "knit_fabric_roughness.png"

REFINED_IDS = ("outfit_302", "outfit_311", "outfit_313", "outfit_322", "outfit_373", "outfit_382")

RIG_PATHS = {
    "rabbit": ROOT / "game" / "art" / "characters" / "nobi" / "nobi_rig.glb",
    "cat": ROOT / "game" / "art" / "characters" / "banban" / "banban_rig.glb",
    "carrot": ROOT / "game" / "art" / "characters" / "yesbi" / "yesbi_rig.glb",
}

# 3 套标准素体的衣身/颈部/头耳安全包络参数（米，Blender Z-up，经试穿实拍校准零穿模）
FAMILY_SPEC = {
    "rabbit": {
        "z_bot": 0.095, "z_mid": 0.215, "z_top": 0.335,
        "rx_bot": 0.295, "ry_bot": 0.258,
        "rx_mid": 0.305, "ry_mid": 0.268,
        "rx_top": 0.285, "ry_top": 0.250,
        "neck_z": 0.330, "neck_rx": 0.286, "neck_ry": 0.252,
        "head_z": 0.915, "ear_x": 0.210, "ear_z": 0.945,
        "scale": 1.0,
    },
    "cat": {
        "z_bot": 0.072, "z_mid": 0.162, "z_top": 0.252,
        "rx_bot": 0.228, "ry_bot": 0.198,
        "rx_mid": 0.236, "ry_mid": 0.206,
        "rx_top": 0.222, "ry_top": 0.194,
        "neck_z": 0.248, "neck_rx": 0.224, "neck_ry": 0.196,
        "head_z": 0.695, "ear_x": 0.150, "ear_z": 0.705,
        "scale": 0.75,
    },
    "carrot": {
        # Yesbi 五官在 z=0.22..0.32，服饰穿在下半身 z=0.075..0.198，完整露出笑脸与腮红
        "z_bot": 0.075, "z_mid": 0.138, "z_top": 0.198,
        "rx_bot": 0.168, "ry_bot": 0.145,
        "rx_mid": 0.212, "ry_mid": 0.168,
        "rx_top": 0.224, "ry_top": 0.176,
        "neck_z": 0.196, "neck_rx": 0.225, "neck_ry": 0.178,
        "head_z": 0.445, "ear_x": 0.095, "ear_z": 0.475,
        "scale": 0.58,
    },
}


def hex_to_linear(hex_str: str) -> tuple[float, float, float, float]:
    h = hex_str.strip().lstrip("#")
    if len(h) < 6:
        h = "D94854"
    r, g, b = int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0
    def s2l(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (s2l(r), s2l(g), s2l(b), 1.0)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    h.update(path.read_bytes())
    return h.hexdigest()


def make_fabric_material(name: str, hex_col: str, rough: float = 0.86, use_knit: bool = True,
                         knit_norm_img=None, knit_rough_img=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_to_linear(hex_col)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    if use_knit and knit_norm_img is not None:
        tex_coord = nt.nodes.new("ShaderNodeTexCoord")
        mapping = nt.nodes.new("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = (4.0, 4.0, 4.0)
        nt.links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

        n_tex = nt.nodes.new("ShaderNodeTexImage")
        n_tex.image = knit_norm_img
        nt.links.new(mapping.outputs["Vector"], n_tex.inputs["Vector"])
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.45
        nt.links.new(n_tex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

        if knit_rough_img is not None:
            r_tex = nt.nodes.new("ShaderNodeTexImage")
            r_tex.image = knit_rough_img
            nt.links.new(mapping.outputs["Vector"], r_tex.inputs["Vector"])
            nt.links.new(r_tex.outputs["Color"], bsdf.inputs["Roughness"])
    return mat


def add_loft_shell(bm: bmesh.types.BMesh, rings: list[tuple[float, float, float]],
                   segs: int = 20, mat_idx: int = 0, y_shift: float = 0.0,
                   tail_cutout: bool = False, z_tail: float = 0.146,
                   band_mats: list[int] | None = None):
    """沿 Z 轴放样平滑无缝椭圆衣身（带底部/顶部自然收边厚度，留出后方尾孔）。"""
    vert_rings = []
    for z, rx, ry in rings:
        ring = []
        for s in range(segs):
            a = 2.0 * math.pi * s / segs
            x = math.cos(a) * rx
            y = math.sin(a) * ry + y_shift
            # 尾部轻微向后拱出，避免夹住小圆尾
            if tail_cutout and math.sin(a) > 0.65 and abs(z - z_tail) < 0.06:
                y += 0.018 * (math.sin(a) - 0.65)
            v = bm.verts.new((x, y, z))
            ring.append(v)
        vert_rings.append(ring)

    uv_layer = bm.loops.layers.uv.verify()
    n_rings = len(vert_rings)
    for r in range(n_rings - 1):
        r0, r1 = vert_rings[r], vert_rings[r + 1]
        v0 = r / max(1, n_rings - 1)
        v1 = (r + 1) / max(1, n_rings - 1)
        for s in range(segs):
            s1 = (s + 1) % segs
            try:
                f = bm.faces.new((r0[s], r0[s1], r1[s1], r1[s]))
                f.material_index = band_mats[r] if band_mats is not None else mat_idx
                f.smooth = True
                u0 = s / float(segs)
                u1 = (s + 1) / float(segs)
                for lp, uv in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                    lp[uv_layer].uv = uv
            except ValueError:
                pass


def add_torus_part(bm: bmesh.types.BMesh, center: Vector, rx: float, ry: float, tube: float,
                   maj_segs: int = 20, min_segs: int = 8, mat_idx: int = 1, rot: Matrix = Matrix.Identity(3)):
    uv_layer = bm.loops.layers.uv.verify()
    rings = []
    for i in range(maj_segs):
        a = 2.0 * math.pi * i / maj_segs
        ca, sa = math.cos(a), math.sin(a)
        c_pt = Vector((ca * rx, sa * ry, 0.0))
        rad_dir = Vector((ca, sa, 0.0)).normalized()
        ring = []
        for j in range(min_segs):
            b = 2.0 * math.pi * j / min_segs
            pt = c_pt + rad_dir * (math.cos(b) * tube) + Vector((0.0, 0.0, math.sin(b) * tube))
            ring.append(bm.verts.new(center + rot @ pt))
        rings.append(ring)
    for i in range(maj_segs):
        r0, r1 = rings[i], rings[(i + 1) % maj_segs]
        for j in range(min_segs):
            j1 = (j + 1) % min_segs
            try:
                f = bm.faces.new((r0[j], r1[j], r1[j1], r0[j1]))
                f.material_index = mat_idx
                f.smooth = True
                for lp in f.loops:
                    lp[uv_layer].uv = (i / maj_segs, j / min_segs)
            except ValueError:
                pass


def add_sphere_part(bm: bmesh.types.BMesh, center: Vector, radii: Vector,
                    u_segs: int = 10, v_segs: int = 6, mat_idx: int = 2, rot: Matrix = Matrix.Identity(3)):
    ret = bmesh.ops.create_uvsphere(bm, u_segments=u_segs, v_segments=v_segs, radius=1.0)
    verts = ret["verts"]
    scale_m = Matrix.Diagonal((radii.x, radii.y, radii.z, 1.0))
    xf = Matrix.Translation(center) @ rot.to_4x4() @ scale_m
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    uv_layer = bm.loops.layers.uv.verify()
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = (0.5, 0.5)


def add_cone_part(bm: bmesh.types.BMesh, base_center: Vector, r_bot: float, r_top: float, height: float,
                  segs: int = 14, mat_idx: int = 0, rot: Matrix = Matrix.Identity(3)):
    ret = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r_bot, radius2=r_top, depth=height
    )
    verts = ret["verts"]
    xf = Matrix.Translation(base_center) @ rot.to_4x4() @ Matrix.Translation((0.0, 0.0, height * 0.5))
    bmesh.ops.transform(bm, matrix=xf, verts=verts)
    uv_layer = bm.loops.layers.uv.verify()
    vset = set(verts)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = (0.5, 0.5)


class SurfaceProbe:
    """从素体网格建立世界坐标射线探针，只读一次，用于贴合额头、颈圈和镜腿。"""

    def __init__(self, obj: bpy.types.Object):
        self.verts = [obj.matrix_world @ v.co for v in obj.data.vertices]
        self.polys = [tuple(p.vertices) for p in obj.data.polygons]
        self.bvh = BVHTree.FromPolygons(self.verts, self.polys)
        groups = {g.index: g.name for g in obj.vertex_groups}
        self.foot_points = []
        for v in obj.data.vertices:
            if not v.groups:
                continue
            dom = max(v.groups, key=lambda g: g.weight)
            if groups.get(dom.group, "") in ("FootL", "FootR", "LegL", "LegR"):
                self.foot_points.append(self.verts[v.index])

    @staticmethod
    def _outward(normal: Vector, ray_dir: Vector) -> Vector:
        return -normal if normal.dot(ray_dir) > 0.0 else normal

    def front_point(self, x: float, z: float):
        d = Vector((0.0, 1.0, 0.0))
        hit, norm, _idx, _dist = self.bvh.ray_cast(Vector((x, -1.6, z)), d, 3.2)
        if hit is None:
            return None
        return hit, self._outward(norm, d)

    def back_point(self, x: float, z: float):
        d = Vector((0.0, -1.0, 0.0))
        hit, norm, _idx, _dist = self.bvh.ray_cast(Vector((x, 1.6, z)), d, 3.2)
        if hit is None:
            return None
        return hit, self._outward(norm, d)

    def top_z(self, x: float, y: float, fallback: float = 0.95) -> float:
        d = Vector((0.0, 0.0, -1.0))
        hit, _norm, _idx, _dist = self.bvh.ray_cast(Vector((x, y, 2.0)), d, 3.0)
        return hit.z if hit is not None else fallback

    def radial(self, theta: float, z: float, skip_paws: bool = False) -> float:
        # theta=0 为 -Y 正前方，theta=pi/2 为 +X。
        d = Vector((math.sin(theta), -math.cos(theta), 0.0))
        start = Vector((0.0, 0.0, z)) + d * 1.6
        pos = start.copy()
        for _ in range(14):
            hit, _norm, _idx, _dist = self.bvh.ray_cast(pos, -d, 3.2)
            if hit is None:
                break
            if skip_paws and z < 0.295 and abs(hit.x) > 0.29:
                pos = hit - d * 0.004
                continue
            return max(0.05, (Vector((hit.x, hit.y, 0.0))).dot(Vector((d.x, d.y, 0.0))))
        return 0.20


def basis_on_normal(n: Vector, ref_x: Vector = Vector((1.0, 0.0, 0.0))) -> Matrix:
    tz = n.normalized()
    tx = ref_x - tz * ref_x.dot(tz)
    if tx.length < 1e-5:
        tx = Vector((0.0, 1.0, 0.0)) - tz * tz.y
    tx.normalize()
    ty = tz.cross(tx).normalized()
    m = Matrix.Identity(3)
    m.col[0] = tx
    m.col[1] = ty
    m.col[2] = tz
    return m


def add_chamfer_box(bm: bmesh.types.BMesh, center: Vector, dims: Vector, bevel: float,
                    mat_idx: int = 0, rot: Matrix = Matrix.Identity(3)):
    uv_layer = bm.loops.layers.uv.verify()
    before = set(bm.verts)
    ret = bmesh.ops.create_cube(bm, size=1.0)
    xf = Matrix.Translation(center) @ rot.to_4x4() @ Matrix.Diagonal((dims.x, dims.y, dims.z, 1.0))
    bmesh.ops.transform(bm, matrix=xf, verts=ret["verts"])
    new_verts = [v for v in bm.verts if v not in before]
    edges = list({e for v in new_verts for e in v.link_edges})
    bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", profile=0.5)
    vset = {v for v in bm.verts if v not in before}
    for f in bm.faces:
        if f.verts and all(v in vset for v in f.verts):
            f.material_index = mat_idx
            f.smooth = False
            for lp in f.loops:
                lp[uv_layer].uv = (0.5, 0.5)


def add_petal_lobe(bm: bmesh.types.BMesh, root: Vector, tip: Vector, width: float, thickness: float,
                   pref_width_dir: Vector, mat_idx: int = 0, steps: int = 5, segs: int = 8):
    """两端收束的花瓣/翼瓣扁体，root 端较窄、tip 端圆润。"""
    uv_layer = bm.loops.layers.uv.verify()
    axis = tip - root
    d = axis.normalized()
    w_dir = pref_width_dir - d * pref_width_dir.dot(d)
    if w_dir.length < 1e-4:
        w_dir = Vector((1.0, 0.0, 0.0)) - d * d.x
    w_dir.normalize()
    n_dir = d.cross(w_dir).normalized()
    rings = []
    for i in range(steps + 1):
        t = i / float(steps)
        center = root.lerp(tip, t)
        prof_w = math.sin(math.pi * (t ** 0.78)) ** 0.72
        prof_t = math.sin(math.pi * t) ** 0.55
        w_r = max(0.003, width * 0.5 * prof_w)
        t_r = max(0.0025, thickness * 0.5 * prof_t)
        ring = []
        for s in range(segs):
            b = 2.0 * math.pi * s / segs
            pt = center + w_dir * (math.cos(b) * w_r) + n_dir * (math.sin(b) * t_r)
            ring.append(bm.verts.new(pt))
        rings.append(ring)
    for i in range(steps):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            s1 = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[s1], r1[s1], r1[s]))
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = (0.5, 0.5)
    for ring in (rings[0], rings[-1]):
        try:
            f = bm.faces.new(list(reversed(ring)))
            f.material_index = mat_idx
        except ValueError:
            pass


def add_round_paddle(bm: bmesh.types.BMesh, root: Vector, tip: Vector, width: float, thickness: float,
                     face_normal_pref: Vector, mat_idx: int = 0, u_segs: int = 12, v_segs: int = 7,
                     center_extra: Vector = Vector((0.0, 0.0, 0.0))):
    """两端圆润的椭圆扁翼瓣/尾鳍瓣：root 到 tip 为长轴，宽与厚沿局部正交基展开。"""
    d = (tip - root).normalized()
    length = (tip - root).length
    nf = face_normal_pref - d * face_normal_pref.dot(d)
    if nf.length < 1e-4:
        nf = Vector((0.0, 0.0, 1.0)) - d * d.z
    nf.normalize()
    b = Matrix.Identity(3)
    b.col[0] = d
    b.col[1] = nf.cross(d).normalized()
    b.col[2] = nf
    center = (root + tip) * 0.5 + center_extra
    add_sphere_part(bm, center, Vector((length * 0.5, width * 0.5, thickness * 0.5)), u_segs, v_segs, mat_idx, rot=b)
    return center, b


def add_super_paddle(bm: bmesh.types.BMesh, root: Vector, tip: Vector, width: float, thickness: float,
                     face_normal_pref: Vector, mat_idx: int = 0, steps: int = 8, segs: int = 12):
    """饱满钝圆扇瓣：极点为圆滑鼓形而非尖叶，用于鱼尾双瓣尾鳍。"""
    uv_layer = bm.loops.layers.uv.verify()
    d = (tip - root).normalized()
    nf = face_normal_pref - d * face_normal_pref.dot(d)
    if nf.length < 1e-4:
        nf = Vector((0.0, 0.0, 1.0)) - d * d.z
    nf.normalize()
    wd = nf.cross(d).normalized()
    rings = []
    for i in range(1, steps):
        phi = math.pi * i / float(steps)
        t = (1.0 - math.cos(phi)) * 0.5
        prof = math.sin(phi) ** 0.62
        c = root.lerp(tip, t)
        ring = []
        for s in range(segs):
            b = 2.0 * math.pi * s / segs
            pt = c + wd * (math.cos(b) * width * 0.5 * prof) + nf * (math.sin(b) * thickness * 0.5 * prof)
            ring.append(bm.verts.new(pt))
        rings.append(ring)
    v0 = bm.verts.new(root)
    v1 = bm.verts.new(tip)
    for s in range(segs):
        s1 = (s + 1) % segs
        for fverts in ((v0, rings[0][s1], rings[0][s]),
                       (rings[-1][s], rings[-1][s1], v1)):
            f = bm.faces.new(fverts)
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = (0.5, 0.5)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            s1 = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[s1], r1[s1], r1[s]))
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = (s / float(segs), (i + 1) / float(steps))


def add_tube_along_points(bm: bmesh.types.BMesh, pts: list[Vector], radius: float,
                          segs: int = 8, mat_idx: int = 0):
    uv_layer = bm.loops.layers.uv.verify()
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        ref = Vector((0.0, 0.0, 1.0)) if abs(t.z) < 0.88 else Vector((1.0, 0.0, 0.0))
        u = t.cross(ref).normalized()
        v = t.cross(u).normalized()
        ring = [bm.verts.new(p + u * (math.cos(2 * math.pi * s / segs) * radius)
                             + v * (math.sin(2 * math.pi * s / segs) * radius)) for s in range(segs)]
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            s1 = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[s1], r1[s1], r1[s]))
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = (s / segs, i / max(1, len(rings) - 1))
    for ring in (list(reversed(rings[0])), rings[-1]):
        try:
            f = bm.faces.new(ring)
            f.material_index = mat_idx
        except ValueError:
            pass


def add_conformal_band(bm: bmesh.types.BMesh, probe: SurfaceProbe, z_fn, n_ang: int,
                       half_h: float, in_off: float, thick: float, mat_idx: int = 0,
                       skip_paws: bool = False):
    """内外壁分别按上下边缘表面半径贴合的闭合环带，不陷入皮肤也不断线。"""
    uv_layer = bm.loops.layers.uv.verify()
    rings = []
    for i in range(n_ang):
        th = 2.0 * math.pi * i / n_ang
        z = z_fn(th)
        d = Vector((math.sin(th), -math.cos(th), 0.0))
        r_top = probe.radial(th, z + half_h, skip_paws=skip_paws) + in_off
        r_bot = probe.radial(th, z - half_h, skip_paws=skip_paws) + in_off
        quad_pts = [
            Vector((d.x * r_bot, d.y * r_bot, z - half_h)),
            Vector((d.x * (r_bot + thick), d.y * (r_bot + thick), z - half_h)),
            Vector((d.x * (r_top + thick), d.y * (r_top + thick), z + half_h)),
            Vector((d.x * r_top, d.y * r_top, z + half_h)),
        ]
        rings.append([bm.verts.new(p) for p in quad_pts])
    for i in range(n_ang):
        r0, r1 = rings[i], rings[(i + 1) % n_ang]
        for k in range(4):
            k1 = (k + 1) % 4
            f = bm.faces.new((r0[k], r0[k1], r1[k1], r1[k]))
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = (i / n_ang, k / 4.0)


def catmull_rom(points: list[Vector], per_seg: int = 4) -> list[Vector]:
    out = []
    n = len(points)
    for i in range(n - 1):
        p0 = points[max(0, i - 1)]
        p1 = points[i]
        p2 = points[i + 1]
        p3 = points[min(n - 1, i + 2)]
        for k in range(per_seg):
            t = k / float(per_seg)
            t2, t3 = t * t, t * t * t
            p = 0.5 * ((2 * p1) + (-p0 + p2) * t
                       + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                       + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            out.append(p)
    out.append(points[-1].copy())
    return out


def add_ribbon_part(bm: bmesh.types.BMesh, ctrl_pts: list[Vector], width: float, thickness: float,
                    pref_width_dir: Vector, mat_idx: int = 0, notch: float = 0.032,
                    presampled: bool = False):
    """带厚度与燕尾 V 形缺口的圆角飘带，末端中点内收形成双尖角。"""
    uv_layer = bm.loops.layers.uv.verify()
    pts = [p.copy() for p in ctrl_pts] if presampled else catmull_rom(ctrl_pts, per_seg=4)
    n_rings = len(pts)
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(n_rings - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
        w = pref_width_dir - t * pref_width_dir.dot(t)
        if w.length < 1e-4:
            w = Vector((1.0, 0.0, 0.0)) - t * t.x
        w.normalize()
        nrm = t.cross(w).normalized()
        hw, ht = width * 0.5, thickness * 0.5
        bev = min(ht * 0.45, hw * 0.15)
        cross = [
            (-hw + bev, -ht), (hw - bev, -ht), (hw, -ht + bev), (hw, ht - bev),
            (hw - bev, ht), (-hw + bev, ht), (-hw, ht - bev), (-hw, -ht + bev),
        ]
        ring = []
        for ci, (a, b) in enumerate(cross):
            shift = 0.0
            if i == n_rings - 1:
                # 偶数角点外推、奇数边中点内收，形成自然燕尾口。
                shift = (0.022 if ci % 2 == 0 else -notch)
            ring.append(bm.verts.new(p + w * a + nrm * b + t * shift))
        rings.append(ring)
    for i in range(n_rings - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(8):
            s1 = (s + 1) % 8
            f = bm.faces.new((r0[s], r0[s1], r1[s1], r1[s]))
            f.material_index = mat_idx
            f.smooth = True
            for lp in f.loops:
                lp[uv_layer].uv = (s / 8.0, i / (n_rings - 1))
    for ring in (list(reversed(rings[0])), rings[-1]):
        try:
            f = bm.faces.new(ring)
            f.material_index = mat_idx
        except ValueError:
            pass


def make_scale_pattern_material(name: str):
    """生成金粉珊瑚分格扇鳞贴图：每片保留完整描边，铺在粉色底上接近原画。"""
    import numpy as np

    w, h = 512, 512
    ncols, nrows = 16, 5
    phys_w, phys_h = 1.835, 0.210
    pitch_x = phys_w / ncols
    pitch_y = phys_h / nrows
    rx_m, ry_m = pitch_x * 0.455, pitch_y * 0.45
    pad_x, pad_y = 0.0024, 0.0016

    base = np.array(hex_to_linear("#F6A9C2")[:3], dtype=np.float32)
    fills = [
        (np.array(hex_to_linear("#F2B544")[:3], dtype=np.float32),
         np.array(hex_to_linear("#D89427")[:3], dtype=np.float32)),
        (np.array(hex_to_linear("#F47CA2")[:3], dtype=np.float32),
         np.array(hex_to_linear("#D95882")[:3], dtype=np.float32)),
    ]

    xs = (np.arange(w, dtype=np.float32) + 0.5) / w * phys_w
    ys = (np.arange(h, dtype=np.float32) + 0.5) / h * phys_h
    xx = xs[None, :] + np.zeros((h, 1), dtype=np.float32)
    yy = ys[:, None] + np.zeros((1, w), dtype=np.float32)
    rgb = np.broadcast_to(base, (h, w, 3)).copy()

    for row in range(0, nrows):
        cy = (row + 0.5) * pitch_y
        stagger = 0.5 if row % 2 else 0.0
        for col in range(-1, ncols + 1):
            cx = (col + stagger) * pitch_x
            dx = (xx - cx + phys_w * 0.5) % phys_w - phys_w * 0.5
            dy = yy - cy
            # 上窄下圆的扇鳞形。
            taper = 1.0 - 0.18 * (dy / ry_m)
            nx = dx / (rx_m * taper)
            ny = dy / ry_m
            r_in = nx * nx + ny * ny
            nxt = dx / ((rx_m + pad_x) * taper)
            r_out = nxt * nxt + (dy / (ry_m + pad_y)) ** 2
            fill_c, edge_c = fills[(row + col) % 2]
            rgb[r_out <= 1.0] = edge_c
            rgb[r_in <= 1.0] = fill_c

    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, :3] = rgb
    img = bpy.data.images.new(f"{name}_Img", width=w, height=h, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.pixels.foreach_set(rgba.ravel())
    img.update()
    img.pack()

    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.58
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def make_special_materials(oid: str, outfit: dict, knit_n, knit_r) -> list:
    pal = outfit.get("palette") or []
    c0 = pal[0] if pal else "#D94854"
    c1 = pal[1] if len(pal) > 1 else "#FFF3D9"
    c2 = pal[2] if len(pal) > 2 else "#FFC353"
    if oid == "outfit_302":
        # 0 白服身 1 蓝灰框 2 浅蓝内板 3 红钮 4 深灰蓝风口 5 透明圆盔 6 高光白
        mats = [
            make_fabric_material(f"{oid}_Main", c0, 0.66, False),
            make_fabric_material(f"{oid}_Frame", c1, 0.42, False),
            make_fabric_material(f"{oid}_Inner", c2, 0.50, False),
            make_fabric_material(f"{oid}_RedBtn", "#D94545", 0.38, False),
            make_fabric_material(f"{oid}_Slate", "#5E6B7C", 0.48, False),
            make_fabric_material(f"{oid}_Glass", "#A9D2EE", 0.10, False),
            make_fabric_material(f"{oid}_Highlight", "#FFFFFF", 0.18, False),
        ]
        glass = mats[5]
        bsdf = glass.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Alpha"].default_value = 0.20
        glass.diffuse_color = (0.58, 0.80, 0.95, 0.20)
        glass.surface_render_method = "BLENDED"
        glass.use_backface_culling = True
        return mats
    if oid == "outfit_311":
        # 0 纯金尾鳍 1 粉底鱼尾 2 深金描边 3 粉金鳞纹贴图 4 花瓣粉 5 花心浅粉
        mats = [
            make_fabric_material(f"{oid}_FinGold", "#F2B544", 0.48, False),
            make_fabric_material(f"{oid}_TailBase", c1, 0.62, False),
            make_fabric_material(f"{oid}_DeepGold", "#DE9428", 0.52, False),
            make_scale_pattern_material(f"{oid}_ScalePattern"),
            make_fabric_material(f"{oid}_FlowerPink", "#F26E9C", 0.56, False),
            make_fabric_material(f"{oid}_FlowerHeart", "#FFD9E5", 0.62, False),
        ]
        return mats
    if oid == "outfit_313":
        # 0 青蓝蝶翼 1 蓝边 2 金触角球 3 触角柄
        return [
            make_fabric_material(f"{oid}_WingCyan", "#5CC8EC", 0.52, False),
            make_fabric_material(f"{oid}_WingBlue", c0, 0.55, False),
            make_fabric_material(f"{oid}_AntGold", "#F4C842", 0.42, False),
            make_fabric_material(f"{oid}_AntStem", "#4B3F35", 0.72, False),
        ]
    if oid == "outfit_322":
        # 0 亮绿框 1 深绿 2 镜片高光 3 深色镜片
        return [
            make_fabric_material(f"{oid}_FrameGreen", c0, 0.40, False),
            make_fabric_material(f"{oid}_DarkGreen", c1, 0.45, False),
            make_fabric_material(f"{oid}_LensShine", "#E4F6EA", 0.28, False),
            make_fabric_material(f"{oid}_LensDark", "#18261E", 0.26, False),
        ]
    if oid == "outfit_373":
        return [
            make_fabric_material(f"{oid}_RedMain", c0, 0.80, False),
            make_fabric_material(f"{oid}_RedDeep", c1, 0.84, False),
            make_fabric_material(f"{oid}_RedBright", c2, 0.76, False),
        ]
    # outfit_382
    return [
        make_fabric_material(f"{oid}_PinkMain", c0, 0.78, False),
        make_fabric_material(f"{oid}_PinkStrap", c1, 0.74, False),
        make_fabric_material(f"{oid}_PinkSoft", "#FFC4D8", 0.76, False),
    ]


def _new_part(parts, mats, bm, part_name, bone_hint):
    if len(bm.faces) == 0:
        bm.free()
        return
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(part_name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    obj = bpy.data.objects.new(part_name, me)
    bpy.context.scene.collection.objects.link(obj)
    parts.append((bone_hint, obj))


def _tail_profile(rings: list, z: float):
    if z <= rings[0][0]:
        return rings[0][1:]
    if z >= rings[-1][0]:
        return rings[-1][1:]
    for i in range(len(rings) - 1):
        z0, z1 = rings[i][0], rings[i + 1][0]
        if z0 <= z <= z1:
            t = (z - z0) / max(1e-6, z1 - z0)
            return tuple(rings[i][k] + (rings[i + 1][k] - rings[i][k]) * t for k in range(1, 5))
    return rings[-1][1:]


def _build_302(outfit, spec, mats, probe):
    parts = []
    # Body：白色连体服、蓝灰双条纹下摆、领口圈、胸前控制盒与背部氧气盒。
    bm = bmesh.new()
    rings = [
        (0.074, 0.302, 0.212),
        (0.084, 0.314, 0.220),
        (0.098, 0.316, 0.221),
        (0.110, 0.318, 0.222),
        (0.124, 0.319, 0.222),
        (0.138, 0.320, 0.222),
        (0.190, 0.315, 0.218),
        (0.250, 0.292, 0.206),
        (0.298, 0.262, 0.190),
        (0.306, 0.248, 0.180),
    ]
    add_loft_shell(bm, rings, segs=20, mat_idx=0, tail_cutout=True, z_tail=0.146,
                   band_mats=[1, 0, 1, 0, 0, 0, 0, 0, 0])
    cz, tube = 0.310, 0.025
    rf, rb = probe.radial(0.0, cz), probe.radial(math.pi, cz)
    rs = probe.radial(math.pi * 0.5, cz)
    rx_c = rs + tube + 0.006
    ry_c = (rf + rb) * 0.5 + tube + 0.006
    cy_c = (rb - rf) * 0.5
    add_torus_part(bm, Vector((0.0, cy_c, cz)), rx_c, ry_c, tube, maj_segs=20, min_segs=5, mat_idx=1)
    fy_body = -probe.radial(0.0, 0.195)
    add_chamfer_box(bm, Vector((0.0, fy_body - 0.014, 0.195)), Vector((0.190, 0.034, 0.092)), 0.008, mat_idx=1)
    add_chamfer_box(bm, Vector((0.0, fy_body - 0.029, 0.195)), Vector((0.164, 0.018, 0.068)), 0.005, mat_idx=0)
    add_sphere_part(bm, Vector((-0.034, fy_body - 0.042, 0.195)), Vector((0.021, 0.012, 0.021)), 8, 5, mat_idx=3)
    for dz in (-0.012, 0.012):
        add_sphere_part(bm, Vector((0.044, fy_body - 0.041, 0.195 + dz)), Vector((0.009, 0.008, 0.009)), 6, 4, mat_idx=4)
    by_pack, bz_pack = 0.272, 0.242
    add_chamfer_box(bm, Vector((0.0, by_pack, bz_pack)), Vector((0.240, 0.086, 0.128)), 0.012, mat_idx=1)
    add_chamfer_box(bm, Vector((0.0, by_pack + 0.044, bz_pack)), Vector((0.204, 0.018, 0.100)), 0.005, mat_idx=0)
    for sx in (-0.036, 0.036):
        add_chamfer_box(bm, Vector((sx, by_pack + 0.055, bz_pack)), Vector((0.018, 0.012, 0.052)), 0.003, mat_idx=4)
    add_sphere_part(bm, Vector((-0.126, by_pack, bz_pack - 0.004)), Vector((0.016, 0.025, 0.025)), 8, 5, mat_idx=3)
    add_sphere_part(bm, Vector((0.126, by_pack, bz_pack - 0.004)), Vector((0.016, 0.025, 0.025)), 8, 5, mat_idx=1)
    _new_part(parts, mats, bm, f"{outfit['id']}_Body", "BODY")

    # Headgear：蓝灰透明圆盔 + 球内左上连续高光弧与小高光点，不再加竖直外框杆。
    bm = bmesh.new()
    h_center = Vector((0.0, -0.015, 0.680))
    h_radii = Vector((0.535, 0.445, 0.400))
    add_sphere_part(bm, h_center, h_radii, u_segs=20, v_segs=10, mat_idx=5)
    # 高光弧放在轮廓内部前表面，避开正前看白毛高光太弱的位置，圆头收边。
    arc_pts = []
    for k in range(5):
        t = k / 4.0
        nx = -0.62 + 0.28 * t
        nz = 0.66 + 0.14 * math.sin(math.pi * (0.15 + 0.7 * t))
        rem = max(0.05, 1.0 - nx * nx - nz * nz)
        px = h_center.x + h_radii.x * nx
        pz = h_center.z + h_radii.z * nz
        py = h_center.y - h_radii.y * math.sqrt(rem) - 0.009
        arc_pts.append(Vector((px, py, pz)))
    add_tube_along_points(bm, arc_pts, 0.020, segs=8, mat_idx=6)
    add_sphere_part(bm, arc_pts[0], Vector((0.020, 0.020, 0.020)), 8, 5, mat_idx=6)
    add_sphere_part(bm, arc_pts[-1], Vector((0.019, 0.019, 0.019)), 8, 5, mat_idx=6)
    dot_pos = arc_pts[0] + Vector((-0.018, 0.025, -0.052))
    add_sphere_part(bm, dot_pos, Vector((0.016, 0.012, 0.018)), 8, 5, mat_idx=6)
    _new_part(parts, mats, bm, f"{outfit['id']}_Headgear", "HEAD")
    return parts, {}


def _build_311(outfit, spec, mats, probe):
    parts = []
    # Bottom：粉金珊瑚叠瓦鳞纹包脚鱼尾。底部椭圆包络已按 3 只兔子 8 个走路时点脚顶点校核。
    bm = bmesh.new()
    tail_rings = [
        (0.002, 0.0, -0.015, 0.322, 0.162),
        (0.026, 0.0, -0.012, 0.336, 0.205),
        (0.062, 0.0, -0.006, 0.346, 0.224),
        (0.100, 0.0,  0.010, 0.346, 0.252),
        (0.140, 0.0,  0.016, 0.344, 0.258),
        (0.178, 0.0,  0.016, 0.330, 0.246),
        (0.208, 0.0,  0.012, 0.302, 0.230),
    ]
    segs = 28
    vert_rings = []
    uv_layer = bm.loops.layers.uv.verify()
    z_lo, z_hi = tail_rings[0][0], tail_rings[-1][0]
    for z, cx, cy, rx, ry in tail_rings:
        vert_rings.append([bm.verts.new((cx + rx * math.cos(2 * math.pi * s / segs),
                                         cy + ry * math.sin(2 * math.pi * s / segs), z)) for s in range(segs)])
    for r in range(len(vert_rings) - 1):
        r0, r1 = vert_rings[r], vert_rings[r + 1]
        # 顶圈留一段纯粉腰边，其余全部使用鳞纹材质。
        mat_band = 1 if r == len(vert_rings) - 2 else 3
        v0 = (tail_rings[r][0] - z_lo) / (z_hi - z_lo)
        v1 = (tail_rings[r + 1][0] - z_lo) / (z_hi - z_lo)
        for s in range(segs):
            s1 = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[s1], r1[s1], r1[s]))
            f.material_index = mat_band
            f.smooth = True
            u0, u1 = s / float(segs), (s + 1) / float(segs)
            for lp, uv in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                lp[uv_layer].uv = uv

    # 平底封口略低于最低鞋底（z=-0.008），底圈宽大，走路脚尖不再从裙底穿出。
    z_bot_cap = -0.008
    cv = bm.verts.new((tail_rings[0][1], tail_rings[0][2], z_bot_cap))
    for s in range(segs):
        s1 = (s + 1) % segs
        f = bm.faces.new((cv, vert_rings[0][s1], vert_rings[0][s]))
        f.material_index = 1
        for lp in f.loops:
            lp[uv_layer].uv = (0.5, 0.0)
    tv = bm.verts.new((tail_rings[-1][1], tail_rings[-1][2], 0.208))
    for s in range(segs):
        s1 = (s + 1) % segs
        f = bm.faces.new((tv, vert_rings[-1][s], vert_rings[-1][s1]))
        f.material_index = 1
        for lp in f.loops:
            lp[uv_layer].uv = (0.5, 1.0)

    # 双瓣金尾鳍：饱满纯金钝圆双瓣，深金描边底层托底，正侧背三面清晰不混鳞纹。
    for sgn in (-1.0, 1.0):
        root = Vector((sgn * 0.048, 0.228, 0.100))
        tip = Vector((sgn * 0.352, 0.305, 0.046))
        span = tip - root
        r_back = root - span * 0.04 + Vector((0.0, -0.010, 0.0))
        t_back = tip + span * 0.025 + Vector((0.0, -0.010, 0.0))
        add_super_paddle(bm, r_back, t_back, width=0.130, thickness=0.032,
                         face_normal_pref=Vector((0.0, 1.0, 0.0)), mat_idx=2, steps=8, segs=12)
        add_super_paddle(bm, root, tip, width=0.114, thickness=0.046,
                         face_normal_pref=Vector((0.0, 1.0, 0.0)), mat_idx=0, steps=8, segs=12)
    add_sphere_part(bm, Vector((0.0, 0.234, 0.096)), Vector((0.066, 0.038, 0.030)), 10, 6, mat_idx=0)
    _new_part(parts, mats, bm, f"{outfit['id']}_Bottom", "PELVIS")

    # 脚底包裹自检（椭圆截面余量）。
    outside = 0
    max_ratio = 0.0
    for p in probe.foot_points:
        z_use = max(p.z, tail_rings[0][0])
        cx, cy, rx, ry = _tail_profile(tail_rings, z_use)
        ratio = ((p.x - cx) / (rx - 0.004)) ** 2 + ((p.y - cy) / (ry - 0.004)) ** 2
        max_ratio = max(max_ratio, ratio)
        if ratio > 1.0 or p.z < z_bot_cap:
            outside += 1

    # Headgear：粉花头饰移到左侧 -X 额头高位（避开 Bibi +X 垂耳，也高于眼眶睫毛线）。
    bm = bmesh.new()
    p_f, n_skin = probe.front_point(-0.275, 0.760)
    n_f = Vector((n_skin.x, n_skin.y, max(0.06, n_skin.z))).normalized()
    t_basis = basis_on_normal(n_f)
    tx, ty = t_basis.col[0], t_basis.col[1]
    for k in range(5):
        a = math.radians(90.0) + k * (2.0 * math.pi / 5.0)
        radial_dir = (tx * math.cos(a) + ty * math.sin(a)).normalized()
        # 花瓣沿头面外凸方向微倾，外瓣不扎入头皮。
        n_p = (n_f + radial_dir * 0.30).normalized()
        x_dir = (radial_dir - n_p * radial_dir.dot(n_p)).normalized()
        y_dir = n_p.cross(x_dir).normalized()
        rot = Matrix.Identity(3)
        rot.col[0], rot.col[1], rot.col[2] = x_dir, y_dir, n_p
        c_p = p_f + radial_dir * 0.043 + n_f * 0.022 + n_p * 0.004
        add_sphere_part(bm, c_p, Vector((0.041, 0.032, 0.020)), 10, 5, mat_idx=4, rot=rot)
    add_sphere_part(bm, p_f + n_f * 0.042, Vector((0.026, 0.026, 0.018)), 10, 5, mat_idx=5, rot=t_basis)
    _new_part(parts, mats, bm, f"{outfit['id']}_Headgear", "HEAD")
    return parts, {"foot_vertices_checked": len(probe.foot_points),
                   "foot_vertices_outside_tail": outside, "foot_max_radius_ratio": round(max_ratio, 4),
                   "flower_center_xyz": [round(p_f.x, 4), round(p_f.y, 4), round(p_f.z, 4)]}


def _build_313(outfit, spec, mats, probe):
    parts = []
    # Wings：四片圆润椭圆蓝蝶翼加大外张，上翼避开头背下缘，四翼中央露出白尾。
    bm = bmesh.new()
    for sgn in (-1.0, 1.0):
        # 上翼：略高靠外、向外张开，内缘让出白圆尾上方。
        u_root = Vector((sgn * 0.146, 0.194, 0.244))
        u_tip = Vector((sgn * 0.446, 0.236, 0.274))
        # 下翼：在尾侧下方向外张开，四翼环绕白圆尾形成中央窗口。
        l_root = Vector((sgn * 0.134, 0.190, 0.134))
        l_tip = Vector((sgn * 0.382, 0.230, 0.108))
        for root, tip, wd, th in ((u_root, u_tip, 0.150, 0.056),
                                  (l_root, l_tip, 0.118, 0.052)):
            span = tip - root
            r_back = root - span * 0.022 + Vector((0.0, -0.006, 0.0))
            t_back = tip + span * 0.030 + Vector((0.0, -0.006, 0.0))
            add_round_paddle(bm, r_back, t_back, width=wd + 0.018, thickness=0.030,
                             face_normal_pref=Vector((sgn * 0.06, 1.0, 0.08)),
                             mat_idx=1, u_segs=12, v_segs=7)
            add_round_paddle(bm, root, tip, width=wd, thickness=th,
                             face_normal_pref=Vector((sgn * 0.06, 1.0, 0.08)),
                             mat_idx=0, u_segs=12, v_segs=7)
    _new_part(parts, mats, bm, f"{outfit['id']}_Body", "BODY")

    # Headgear：蓝灰透明圆盔 + 球内左上连续高光弧与小高光点，不再加竖直外框杆。
    bm = bmesh.new()
    h_center = Vector((0.0, -0.015, 0.680))
    h_radii = Vector((0.535, 0.445, 0.400))
    add_sphere_part(bm, h_center, h_radii, u_segs=22, v_segs=11, mat_idx=5)
    # 高光弧放在轮廓内部前表面，避开正前看白毛高光太弱的位置，圆头收边。
    arc_pts = []
    for k in range(5):
        t = k / 4.0
        nx = -0.62 + 0.28 * t
        nz = 0.66 + 0.14 * math.sin(math.pi * (0.15 + 0.7 * t))
        rem = max(0.05, 1.0 - nx * nx - nz * nz)
        px = h_center.x + h_radii.x * nx
        pz = h_center.z + h_radii.z * nz
        py = h_center.y - h_radii.y * math.sqrt(rem) - 0.009
        arc_pts.append(Vector((px, py, pz)))
    add_tube_along_points(bm, arc_pts, 0.020, segs=8, mat_idx=6)
    add_sphere_part(bm, arc_pts[0], Vector((0.020, 0.020, 0.020)), 8, 5, mat_idx=6)
    add_sphere_part(bm, arc_pts[-1], Vector((0.019, 0.019, 0.019)), 8, 5, mat_idx=6)
    dot_pos = arc_pts[0] + Vector((-0.018, 0.025, -0.052))
    add_sphere_part(bm, dot_pos, Vector((0.016, 0.012, 0.018)), 8, 5, mat_idx=6)
    _new_part(parts, mats, bm, f"{outfit['id']}_Headgear", "HEAD")
    return parts, {}


def _build_311(outfit, spec, mats, probe):
    parts = []
    # Bottom：粉金珊瑚叠瓦鳞纹包脚鱼尾。底部椭圆包络已按 3 只兔子 8 个走路时点脚顶点校核。
    bm = bmesh.new()
    tail_rings = [
        (0.002, 0.0, -0.015, 0.322, 0.162),
        (0.026, 0.0, -0.012, 0.336, 0.205),
        (0.062, 0.0, -0.006, 0.346, 0.224),
        (0.100, 0.0,  0.010, 0.346, 0.252),
        (0.140, 0.0,  0.016, 0.344, 0.258),
        (0.178, 0.0,  0.016, 0.330, 0.246),
        (0.208, 0.0,  0.012, 0.302, 0.230),
    ]
    segs = 28
    vert_rings = []
    uv_layer = bm.loops.layers.uv.verify()
    z_lo, z_hi = tail_rings[0][0], tail_rings[-1][0]
    for z, cx, cy, rx, ry in tail_rings:
        vert_rings.append([bm.verts.new((cx + rx * math.cos(2 * math.pi * s / segs),
                                         cy + ry * math.sin(2 * math.pi * s / segs), z)) for s in range(segs)])
    for r in range(len(vert_rings) - 1):
        r0, r1 = vert_rings[r], vert_rings[r + 1]
        # 顶圈留一段纯粉腰边，其余全部使用鳞纹材质。
        mat_band = 1 if r == len(vert_rings) - 2 else 3
        v0 = (tail_rings[r][0] - z_lo) / (z_hi - z_lo)
        v1 = (tail_rings[r + 1][0] - z_lo) / (z_hi - z_lo)
        for s in range(segs):
            s1 = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[s1], r1[s1], r1[s]))
            f.material_index = mat_band
            f.smooth = True
            u0, u1 = s / float(segs), (s + 1) / float(segs)
            for lp, uv in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                lp[uv_layer].uv = uv

    # 平底封口略低于最低鞋底（z=-0.008），底圈宽大，走路脚尖不再从裙底穿出。
    z_bot_cap = -0.008
    cv = bm.verts.new((tail_rings[0][1], tail_rings[0][2], z_bot_cap))
    for s in range(segs):
        s1 = (s + 1) % segs
        f = bm.faces.new((cv, vert_rings[0][s1], vert_rings[0][s]))
        f.material_index = 1
        for lp in f.loops:
            lp[uv_layer].uv = (0.5, 0.0)
    tv = bm.verts.new((tail_rings[-1][1], tail_rings[-1][2], 0.208))
    for s in range(segs):
        s1 = (s + 1) % segs
        f = bm.faces.new((tv, vert_rings[-1][s], vert_rings[-1][s1]))
        f.material_index = 1
        for lp in f.loops:
            lp[uv_layer].uv = (0.5, 1.0)

    # 双瓣金尾鳍：饱满纯金钝圆双瓣，深金描边底层托底，正侧背三面清晰不混鳞纹。
    for sgn in (-1.0, 1.0):
        root = Vector((sgn * 0.048, 0.228, 0.100))
        tip = Vector((sgn * 0.352, 0.305, 0.046))
        span = tip - root
        r_back = root - span * 0.04 + Vector((0.0, -0.010, 0.0))
        t_back = tip + span * 0.025 + Vector((0.0, -0.010, 0.0))
        add_super_paddle(bm, r_back, t_back, width=0.130, thickness=0.032,
                         face_normal_pref=Vector((0.0, 1.0, 0.0)), mat_idx=2, steps=8, segs=12)
        add_super_paddle(bm, root, tip, width=0.114, thickness=0.046,
                         face_normal_pref=Vector((0.0, 1.0, 0.0)), mat_idx=0, steps=8, segs=12)
    add_sphere_part(bm, Vector((0.0, 0.234, 0.096)), Vector((0.066, 0.038, 0.030)), 10, 6, mat_idx=0)
    _new_part(parts, mats, bm, f"{outfit['id']}_Bottom", "PELVIS")

    # 脚底包裹自检（椭圆截面余量）。
    outside = 0
    max_ratio = 0.0
    for p in probe.foot_points:
        z_use = max(p.z, tail_rings[0][0])
        cx, cy, rx, ry = _tail_profile(tail_rings, z_use)
        ratio = ((p.x - cx) / (rx - 0.004)) ** 2 + ((p.y - cy) / (ry - 0.004)) ** 2
        max_ratio = max(max_ratio, ratio)
        if ratio > 1.0 or p.z < z_bot_cap:
            outside += 1

    # Headgear：粉花头饰移到左侧 -X 额头高位（避开 Bibi +X 垂耳，也高于眼眶睫毛线）。
    bm = bmesh.new()
    p_f, n_skin = probe.front_point(-0.275, 0.760)
    n_f = Vector((n_skin.x, n_skin.y, max(0.06, n_skin.z))).normalized()
    t_basis = basis_on_normal(n_f)
    tx, ty = t_basis.col[0], t_basis.col[1]
    for k in range(5):
        a = math.radians(90.0) + k * (2.0 * math.pi / 5.0)
        radial_dir = (tx * math.cos(a) + ty * math.sin(a)).normalized()
        # 花瓣沿头面外凸方向微倾，外瓣不扎入头皮。
        n_p = (n_f + radial_dir * 0.30).normalized()
        x_dir = (radial_dir - n_p * radial_dir.dot(n_p)).normalized()
        y_dir = n_p.cross(x_dir).normalized()
        rot = Matrix.Identity(3)
        rot.col[0], rot.col[1], rot.col[2] = x_dir, y_dir, n_p
        c_p = p_f + radial_dir * 0.043 + n_f * 0.022 + n_p * 0.004
        add_sphere_part(bm, c_p, Vector((0.041, 0.032, 0.020)), 10, 5, mat_idx=4, rot=rot)
    add_sphere_part(bm, p_f + n_f * 0.042, Vector((0.026, 0.026, 0.018)), 10, 5, mat_idx=5, rot=t_basis)
    _new_part(parts, mats, bm, f"{outfit['id']}_Headgear", "HEAD")
    return parts, {"foot_vertices_checked": len(probe.foot_points),
                   "foot_vertices_outside_tail": outside, "foot_max_radius_ratio": round(max_ratio, 4),
                   "flower_center_xyz": [round(p_f.x, 4), round(p_f.y, 4), round(p_f.z, 4)]}


def _build_313(outfit, spec, mats, probe):
    parts = []
    # Wings：四片圆润椭圆蓝蝶翼加大外张，上翼避开头背下缘，四翼中央露出白尾。
    bm = bmesh.new()
    for sgn in (-1.0, 1.0):
        # 上翼：靠外端略抬高、向后展开，正背侧三面都能看到完整大翼瓣。
        u_root = Vector((sgn * 0.112, 0.206, 0.206))
        u_tip = Vector((sgn * 0.452, 0.250, 0.248))
        # 下翼：略低于上翼、向外张开，内缘留出 |x|<0.10 给白圆尾。
        l_root = Vector((sgn * 0.108, 0.202, 0.156))
        l_tip = Vector((sgn * 0.378, 0.242, 0.128))
        for root, tip, wd, th in ((u_root, u_tip, 0.172, 0.062),
                                  (l_root, l_tip, 0.134, 0.056)):
            span = tip - root
            r_back = root - span * 0.035 + Vector((0.0, -0.008, 0.0))
            t_back = tip + span * 0.035 + Vector((0.0, -0.008, 0.0))
            add_round_paddle(bm, r_back, t_back, width=wd + 0.020, thickness=0.034,
                             face_normal_pref=Vector((sgn * 0.06, 1.0, 0.08)),
                             mat_idx=1, u_segs=12, v_segs=7)
            add_round_paddle(bm, root, tip, width=wd, thickness=th,
                             face_normal_pref=Vector((sgn * 0.06, 1.0, 0.08)),
                             mat_idx=0, u_segs=12, v_segs=7)
    _new_part(parts, mats, bm, f"{outfit['id']}_Body", "BODY")

    # Headgear：头顶双金色触角球与细柄，不戴帽。
    bm = bmesh.new()
    for sgn in (-1.0, 1.0):
        x0, y0 = sgn * 0.165, -0.015
        z_root = probe.top_z(x0, y0, fallback=0.95)
        pts = [
            Vector((x0, y0, z_root - 0.012)),
            Vector((x0 + sgn * 0.018, y0, z_root + 0.042)),
            Vector((x0 + sgn * 0.040, y0, z_root + 0.095)),
        ]
        add_tube_along_points(bm, pts, 0.0105, segs=6, mat_idx=3)
        add_sphere_part(bm, pts[-1] + Vector((sgn * 0.004, 0.0, 0.012)),
                        Vector((0.035, 0.035, 0.035)), 10, 6, mat_idx=2)
    _new_part(parts, mats, bm, f"{outfit['id']}_Headgear", "HEAD")
    return parts, {}


def _build_322(outfit, spec, mats, probe):
    parts = []
    bm = bmesh.new()
    rx_f, ry_f, tube = 0.160, 0.112, 0.016
    centers = {}
    normals = {}
    bases = {}
    for sgn, tag in ((-1.0, "L"), (1.0, "R")):
        xc, zc = sgn * 0.205, 0.505
        p_s, n_s = probe.front_point(xc, zc)
        b = basis_on_normal(n_s)
        tx, ty = b.col[0], b.col[1]
        # 自动求最小外推距离：镜圈内缘与镜片背面均离皮肤 >= 1cm。
        samples = [p_s + tx * (rx_f * math.cos(2 * math.pi * k / 24))
                   + ty * (ry_f * math.sin(2 * math.pi * k / 24)) - n_s * tube for k in range(24)]
        off = 0.012
        for _ in range(40):
            worst = 99.0
            for q in samples:
                cand = q + n_s * off
                hit = probe.front_point(cand.x, cand.z)
                if hit is not None:
                    worst = min(worst, hit[0].y - cand.y)
            if worst >= 0.010:
                break
            off += 0.004
        c_frame = p_s + n_s * off
        # 局部 XY 圆环经基矩阵 b 旋转后正好落在贴脸切平面上，外法线为 n_s。
        add_torus_part(bm, c_frame, rx_f, ry_f, tube, maj_segs=20, min_segs=5, mat_idx=0, rot=b)
        c_lens = p_s + n_s * (off - 0.005)
        add_sphere_part(bm, c_lens, Vector((rx_f - 0.009, ry_f - 0.009, 0.011)),
                        12, 6, mat_idx=3, rot=b)
        # 镜片左上两道斜高光纹。
        for sx in (-0.030, 0.016):
            c_shine = c_lens + tx * (sx - 0.012) + ty * 0.012 + n_s * 0.011
            shine_rot = Matrix.Identity(3)
            lx = (tx * 0.55 + ty * 0.83).normalized()
            ly = n_s.cross(lx).normalized()
            shine_rot.col[0] = lx
            shine_rot.col[1] = ly
            shine_rot.col[2] = n_s
            add_sphere_part(bm, c_shine, Vector((0.008, 0.062, 0.004)), 6, 4, mat_idx=2, rot=shine_rot)
        centers[tag] = c_frame
        normals[tag] = n_s
        bases[tag] = (b, tx, ty)

    # 鼻梁：连接左右镜框内上侧的绿色弧形短梁，精确取面部表面前方。
    b_l, tx_l, _ = bases["L"]
    b_r, tx_r, _ = bases["R"]
    p_l = centers["L"] + tx_l * (rx_f - 0.012) + Vector((0.0, 0.0, 0.022))
    p_r = centers["R"] - tx_r * (rx_f - 0.012) + Vector((0.0, 0.0, 0.022))
    bridge_pts = []
    for k in range(5):
        t = k / 4.0
        q = p_l.lerp(p_r, t) + Vector((0.0, 0.0, 0.010 * math.sin(math.pi * t)))
        hit = probe.front_point(q.x, q.z)
        if hit is not None and q.y > hit[0].y - 0.020:
            q.y = hit[0].y - 0.022
        bridge_pts.append(q)
    add_tube_along_points(bm, bridge_pts, 0.0135, segs=7, mat_idx=0)

    # 镜腿：从镜框外侧铰点沿两侧头表外缘水平向后收束至侧后方，内缘离毛 >= 0.8cm。
    arm_z = 0.534
    for sgn, tag in ((-1.0, "L"), (1.0, "R")):
        b, tx, _ty = bases[tag]
        hinge = centers[tag] + tx * (sgn * (rx_f - 0.004)) + Vector((0.0, 0.0, arm_z - centers[tag].z))
        th_start = math.atan2(hinge.x, -hinge.y)
        th_end = math.radians(98.0)
        arm_pts = [hinge]
        for k in range(1, 8):
            s = k / 7.0
            th = th_start + (th_end - th_start) * s
            zz = arm_z + 0.004 * math.sin(math.pi * s)
            rr = probe.radial(th, zz) + 0.017
            arm_pts.append(Vector((rr * math.sin(th), -rr * math.cos(th), zz)))
        add_tube_along_points(bm, arm_pts, 0.0125, segs=8, mat_idx=0)
    _new_part(parts, mats, bm, f"{outfit['id']}_FaceWear", "HEAD")
    return parts, {}


def _build_373(outfit, spec, mats, probe):
    parts = []
    bm = bmesh.new()
    # 颈部围圈：整圈连续贴合颈根。
    band_z = 0.260
    add_conformal_band(bm, probe, lambda th: band_z - 0.004 * math.cos(th), n_ang=36,
                       half_h=0.026, in_off=0.006, thick=0.028, mat_idx=0, skip_paws=True)
    band_out = 0.006 + 0.028  # 围领外表面超出皮肤 0.034

    # 胸前蝴蝶结：双瓣独立留出结心间隙，整体推到围领外表面之前，不再沉入围领只露下缘。
    for sgn in (-1.0, 1.0):
        cx_loop = sgn * 0.098
        cz_loop = 0.256
        hit = probe.front_point(cx_loop, cz_loop)
        p_s = hit[0] if hit is not None else Vector((cx_loop, -0.195, cz_loop))
        n_b = Vector((sgn * 0.14, -0.985, 0.02)).normalized()
        x_dir = Vector((sgn * 0.985, 0.0, 0.17))
        x_dir = (x_dir - n_b * x_dir.dot(n_b)).normalized()
        y_dir = n_b.cross(x_dir).normalized()
        rot = Matrix.Identity(3)
        rot.col[0], rot.col[1], rot.col[2] = x_dir, y_dir, n_b
        # 围领外表面在 p_s + n_b*0.034；结瓣厚 0.026，中心再前移使背缘落在围领之外。
        c_loop = Vector((p_s.x, p_s.y, p_s.z)) + n_b * (band_out + 0.026 + 0.008)
        add_sphere_part(bm, c_loop, Vector((0.082, 0.044, 0.026)), 12, 7, mat_idx=0, rot=rot)
    hit_m = probe.front_point(0.0, 0.256)
    p_m = hit_m[0] if hit_m is not None else Vector((0.0, -0.195, 0.256))
    c_knot = Vector((0.0, p_m.y, 0.256)) + Vector((0.0, -1.0, 0.0)) * (band_out + 0.030 + 0.020)
    add_sphere_part(bm, c_knot, Vector((0.035, 0.036, 0.030)), 10, 6, mat_idx=2,
                    rot=basis_on_normal(Vector((0.0, -1.0, 0.0))))

    # 背后两条扁平双燕尾飘带：宽度方向垂直于流向，沿背部平滑贴合下飘并绕开白圆尾。
    raw_a = [
        Vector((0.020, 0.210, 0.250)),
        Vector((0.110, 0.210, 0.236)),
        Vector((0.200, 0.200, 0.214)),
        Vector((0.285, 0.190, 0.190)),
        Vector((0.362, 0.180, 0.166)),
    ]
    raw_b = [
        Vector((-0.040, 0.200, 0.230)),
        Vector((0.050, 0.200, 0.216)),
        Vector((0.140, 0.195, 0.194)),
        Vector((0.225, 0.185, 0.170)),
        Vector((0.302, 0.180, 0.148)),
    ]
    def drape(ctrl, clearance):
        dense = catmull_rom(ctrl, per_seg=3)
        pts = []
        for p in dense:
            hit = probe.back_point(p.x, p.z)
            yy = max(p.y, hit[0].y + clearance) if hit is not None else p.y
            pts.append(Vector((p.x, yy, p.z)))
        return pts

    # 流向在 XZ 内约为 (+0.82, -0.57)，横向宽度方向取其正交方向 (0.57, 0, 0.82) 使布面朝向背视。
    add_ribbon_part(bm, drape(raw_a, 0.042), width=0.068, thickness=0.016,
                    pref_width_dir=Vector((0.57, 0.0, 0.82)), mat_idx=0, notch=0.028, presampled=True)
    add_ribbon_part(bm, drape(raw_b, 0.025), width=0.064, thickness=0.015,
                    pref_width_dir=Vector((0.57, 0.0, 0.82)), mat_idx=1, notch=0.026, presampled=True)
    _new_part(parts, mats, bm, f"{outfit['id']}_Neck", "NECK")
    return parts, {}


def _build_382(outfit, spec, mats, probe):
    parts = []
    bm = bmesh.new()
    # 松紧带：额前较高、绕后脑微降，连续一圈不断线。
    def strap_z(th):
        frac = (1.0 - math.cos(th)) * 0.5
        return 0.736 - 0.126 * frac

    add_conformal_band(bm, probe, strap_z, n_ang=40, half_h=0.020, in_off=0.007,
                       thick=0.016, mat_idx=1, skip_paws=False)

    # 推上额头的连片云朵眼罩：相邻椭圆大比例重叠消除珠状缝隙，深粉描边底层 + 浅粉主面。
    xs = (-0.205, -0.1025, 0.0, 0.1025, 0.205)
    zs = (0.764, 0.778, 0.786, 0.778, 0.764)
    for x, z in zip(xs, zs):
        p_s, n_s = probe.front_point(x, z)
        b = basis_on_normal(n_s)
        add_sphere_part(bm, p_s + n_s * 0.010, Vector((0.103, 0.098, 0.022)),
                        10, 6, mat_idx=1, rot=b)
        add_sphere_part(bm, p_s + n_s * 0.024, Vector((0.097, 0.092, 0.025)),
                        10, 6, mat_idx=0, rot=b)
    # 两端小袢把云罩外缘和松紧带平滑衔接。
    for sgn in (-1.0, 1.0):
        x = sgn * 0.286
        p_s, n_s = probe.front_point(x, 0.724)
        add_sphere_part(bm, p_s + n_s * 0.012, Vector((0.030, 0.026, 0.016)),
                        8, 4, mat_idx=1, rot=basis_on_normal(n_s))
    _new_part(parts, mats, bm, f"{outfit['id']}_FaceWear", "HEAD")
    return parts, {}


def build_refined_geometry(outfit: dict, spec: dict, mats: list, probe: SurfaceProbe):
    builders = {
        "outfit_302": _build_302,
        "outfit_311": _build_311,
        "outfit_313": _build_313,
        "outfit_322": _build_322,
        "outfit_373": _build_373,
        "outfit_382": _build_382,
    }
    return builders[outfit["id"]](outfit, spec, mats, probe)


def build_outfit_geometry(outfit: dict, spec: dict, mats: list, probe: SurfaceProbe | None = None):
    """根据 catalog 条目生成精致绘本风多部件服装网格，并按部位标记骨骼归属。"""
    if outfit["id"] in REFINED_IDS:
        if probe is None:
            raise RuntimeError(f"{outfit['id']} 精修需要素体表面探针")
        parts, checks = build_refined_geometry(outfit, spec, mats, probe)
        outfit["_refine_checks"] = checks
        return parts

    name = outfit["name"]
    cat = outfit.get("category", "日常")
    slots = {s["key"] for s in outfit.get("slot_parts", [])}
    sc = spec["scale"]

    parts: list[tuple[str, bpy.types.Object]] = []  # (bone_group_hint, mesh_obj)

    def finalize_bm(bm: bmesh.types.BMesh, part_name: str, bone_hint: str):
        if len(bm.faces) == 0:
            bm.free()
            return
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new(part_name)
        bm.to_mesh(me)
        bm.free()
        for m in mats:
            me.materials.append(m)
        obj = bpy.data.objects.new(part_name, me)
        bpy.context.scene.collection.objects.link(obj)
        parts.append((bone_hint, obj))

    # 1. 上衣 / 披肩 / 外套 / 背心 / 连体衣 (body)
    if "body" in slots or not slots:
        bm = bmesh.new()
        is_cape = any(k in name for k in ("披肩", "斗篷", "披风", "精灵", "圣诞袍", "大衣"))
        is_vest = any(k in name for k in ("背心", "马甲", "背带"))
        flare = 1.15 if is_cape else (1.03 if is_vest else 1.07)
        zb, zm, zt = spec["z_bot"], spec["z_mid"], spec["z_top"]
        rings = [
            (zb + 0.015 * sc, spec["rx_bot"] * flare * 0.96, spec["ry_bot"] * flare * 0.96),
            (zb, spec["rx_bot"] * flare, spec["ry_bot"] * flare),
            (zm - 0.02 * sc, spec["rx_mid"] * (1.06 if is_cape else 1.02), spec["ry_mid"] * (1.06 if is_cape else 1.02)),
            (zm + 0.04 * sc, spec["rx_mid"] * 1.01, spec["ry_mid"] * 1.01),
            (zt, spec["rx_top"], spec["ry_top"]),
            (zt - 0.012 * sc, spec["rx_top"] * 0.92, spec["ry_top"] * 0.92),
        ]
        add_loft_shell(bm, rings, segs=22, mat_idx=0, tail_cutout=True, z_tail=0.146 * sc)
        # 领口滚边 + 下摆滚边
        add_torus_part(bm, Vector((0, 0, zt)), spec["rx_top"] * 0.98, spec["ry_top"] * 0.98, 0.018 * sc, 20, 8, mat_idx=1)
        add_torus_part(bm, Vector((0, 0, zb + 0.008 * sc)), spec["rx_bot"] * flare, spec["ry_bot"] * flare, 0.016 * sc, 20, 8, mat_idx=1)
        # 前襟 2-3 颗小圆扣或牛角扣（-Y 为正面）
        btn_n = 3 if is_cape or "礼兵" in name or "大衣" in name else 2
        for bi in range(btn_n):
            fz = zb + (zt - zb) * (0.34 + 0.24 * bi)
            fy = -(spec["ry_mid"] * 1.04 + 0.010 * sc)
            if "牛角" in name:
                add_sphere_part(bm, Vector((0, fy, fz)), Vector((0.036, 0.012, 0.012)) * sc, 8, 5, mat_idx=2)
            else:
                add_sphere_part(bm, Vector((0, fy, fz)), Vector((0.018, 0.012, 0.018)) * sc, 8, 5, mat_idx=2)
        finalize_bm(bm, f"{outfit['id']}_Body", "BODY")

    # 2. 下装 / 裙摆 / 荷叶边 / 背带 (bottom)
    if "bottom" in slots:
        bm = bmesh.new()
        zb = spec["z_bot"]
        fl = 1.18 if any(k in name for k in ("裙", "礼服", "精灵", "草莓", "连体")) else 1.09
        rings = [
            (zb - 0.028 * sc, spec["rx_bot"] * fl, spec["ry_bot"] * fl),
            (zb + 0.006 * sc, spec["rx_bot"] * (fl * 0.98), spec["ry_bot"] * (fl * 0.98)),
            (zb + 0.055 * sc, spec["rx_bot"] * 1.03, spec["ry_bot"] * 1.03),
        ]
        add_loft_shell(bm, rings, segs=22, mat_idx=1, tail_cutout=True, z_tail=0.146 * sc)
        finalize_bm(bm, f"{outfit['id']}_Bottom", "PELVIS")

    # 3. 颈饰 / 围巾 / 领结 / 蝴蝶结 / 邮差带 (neck_accessory / neck_waist)
    if "neck_accessory" in slots or "neck_waist" in slots or any(k in name for k in ("围巾", "领结", "蝶结", "领带", "披肩", "邮差")):
        bm = bmesh.new()
        nz = spec["neck_z"]
        nrx, nry = spec["neck_rx"], spec["neck_ry"]
        if any(k in name for k in ("领结", "蝶结")):
            # 精致大蝴蝶结（正面 -Y）
            fy = -(nry + 0.025 * sc)
            add_sphere_part(bm, Vector((0, fy, nz)), Vector((0.032, 0.022, 0.028)) * sc, 8, 6, mat_idx=0)
            for sgn in (-1.0, 1.0):
                rot = Matrix.Rotation(sgn * 0.25, 3, 'Y')
                add_sphere_part(bm, Vector((sgn * 0.075 * sc, fy - 0.006 * sc, nz)),
                                Vector((0.068, 0.024, 0.048)) * sc, 10, 6, mat_idx=0, rot=rot)
                add_cone_part(bm, Vector((sgn * 0.032 * sc, fy, nz - 0.075 * sc)),
                              0.022 * sc, 0.010 * sc, 0.075 * sc, 8, mat_idx=1, rot=Matrix.Rotation(-sgn * 0.18, 3, 'Y'))
        elif "领带" in name:
            fy = -(nry + 0.022 * sc)
            add_torus_part(bm, Vector((0, 0, nz)), nrx * 1.01, nry * 1.01, 0.016 * sc, 18, 6, mat_idx=1)
            add_cone_part(bm, Vector((0, fy, nz - 0.12 * sc)), 0.008 * sc, 0.032 * sc, 0.12 * sc, 6, mat_idx=0)
        else:
            # 蓬松冬日围巾 + 垂巾端
            add_torus_part(bm, Vector((0, 0, nz)), nrx * 1.03, nry * 1.03, 0.036 * sc, 22, 8, mat_idx=1)
            fy = -(nry + 0.030 * sc)
            add_sphere_part(bm, Vector((0.06 * sc, fy, nz - 0.075 * sc)), Vector((0.042, 0.018, 0.078)) * sc, 8, 6, mat_idx=1)
            add_sphere_part(bm, Vector((0.06 * sc, fy - 0.004 * sc, nz - 0.135 * sc)), Vector((0.044, 0.018, 0.022)) * sc, 8, 5, mat_idx=2)
        finalize_bm(bm, f"{outfit['id']}_Neck", "NECK")

    # 4. 头饰 / 帽饰 (head_left / head_right)
    has_hl = "head_left" in slots
    has_hr = "head_right" in slots
    if has_hl or has_hr:
        bm = bmesh.new()
        hz = spec["head_z"]
        ex = spec["ear_x"]
        ez = spec["ear_z"]
        is_santa = any(k in name for k in ("圣诞", "双帽", "精灵", "冬青", "红冬", "小帽"))
        is_chef = "厨师" in name
        is_reindeer = "驯鹿" in name or "鹿" in name
        is_pineapple = "菠萝" in name
        is_soldier = "礼兵" in name or "胡桃" in name

        if is_reindeer:
            # 双侧分叉小鹿角 + 红绒球
            for sgn in (-1.0, 1.0):
                base = Vector((sgn * ex * 0.72, 0.0, hz + 0.03 * sc))
                rot = Matrix.Rotation(sgn * 0.32, 3, 'Y')
                add_cone_part(bm, base, 0.026 * sc, 0.012 * sc, 0.17 * sc, 8, mat_idx=0, rot=rot)
                add_cone_part(bm, base + Vector((sgn * 0.035 * sc, 0, 0.08 * sc)),
                              0.015 * sc, 0.008 * sc, 0.075 * sc, 6, mat_idx=0, rot=Matrix.Rotation(sgn * 0.95, 3, 'Y'))
            add_sphere_part(bm, Vector((0, -0.05 * sc, hz + 0.05 * sc)), Vector((0.042, 0.042, 0.042)) * sc, 10, 6, mat_idx=2)
        elif is_pineapple:
            # 菠萝翠绿叶冠
            for k in range(5):
                ang = (k - 2) * 0.35
                add_cone_part(bm, Vector((math.sin(ang) * 0.04 * sc, 0, hz + 0.02 * sc)),
                              0.036 * sc, 0.006 * sc, 0.14 * sc, 6, mat_idx=2, rot=Matrix.Rotation(ang, 3, 'Y'))
        elif is_chef:
            # 蓬松厨师高帽
            add_cone_part(bm, Vector((0, 0, hz + 0.01 * sc)), 0.16 * sc, 0.17 * sc, 0.11 * sc, 16, mat_idx=0)
            for k in range(5):
                a = 2.0 * math.pi * k / 5.0
                add_sphere_part(bm, Vector((math.cos(a) * 0.085 * sc, math.sin(a) * 0.085 * sc, hz + 0.145 * sc)),
                                Vector((0.095, 0.095, 0.085)) * sc, 10, 6, mat_idx=0)
        elif is_soldier:
            # 胡桃夹子高筒礼兵帽 + 金帽徽
            pos = Vector((ex * 0.55 if has_hr and not has_hl else 0.0, 0.0, hz + 0.01 * sc))
            add_cone_part(bm, pos, 0.14 * sc, 0.155 * sc, 0.21 * sc, 16, mat_idx=1)
            add_torus_part(bm, pos + Vector((0, 0, 0.02 * sc)), 0.145 * sc, 0.145 * sc, 0.018 * sc, 16, 6, mat_idx=2)
            add_sphere_part(bm, pos + Vector((0, -0.145 * sc, 0.11 * sc)), Vector((0.034, 0.018, 0.045)) * sc, 8, 6, mat_idx=2)
        elif has_hl and has_hr and is_santa:
            # 标志性双耳小圣诞帽（左右各一顶+白毛边+毛球）
            for sgn in (-1.0, 1.0):
                pos = Vector((sgn * ex * 0.95, 0.0, ez + 0.02 * sc))
                rot = Matrix.Rotation(sgn * 0.22, 3, 'Y')
                add_torus_part(bm, pos, 0.125 * sc, 0.125 * sc, 0.026 * sc, 16, 6, mat_idx=1, rot=rot)
                add_cone_part(bm, pos, 0.115 * sc, 0.018 * sc, 0.21 * sc, 14, mat_idx=0, rot=rot)
                tip = pos + rot @ Vector((0, 0, 0.215 * sc))
                add_sphere_part(bm, tip, Vector((0.042, 0.042, 0.042)) * sc, 8, 6, mat_idx=1)
        else:
            # 单顶经典针织帽/贝雷帽/圣诞尖帽（依左右位微倾）
            side = -1.0 if (has_hl and not has_hr) else (1.0 if (has_hr and not has_hl) else 0.0)
            pos = Vector((side * ex * 0.68, 0.0, hz + 0.015 * sc))
            rot = Matrix.Rotation(side * 0.24, 3, 'Y')
            add_torus_part(bm, pos, 0.155 * sc, 0.155 * sc, 0.028 * sc, 18, 6, mat_idx=1, rot=rot)
            if is_santa:
                add_cone_part(bm, pos, 0.145 * sc, 0.020 * sc, 0.24 * sc, 16, mat_idx=0, rot=rot)
                add_sphere_part(bm, pos + rot @ Vector((0, 0, 0.245 * sc)), Vector((0.046, 0.046, 0.046)) * sc, 8, 6, mat_idx=1)
            else:
                add_sphere_part(bm, pos + rot @ Vector((0, 0, 0.065 * sc)), Vector((0.165, 0.165, 0.105)) * sc, 14, 8, mat_idx=0, rot=rot)
                add_sphere_part(bm, pos + rot @ Vector((0, 0, 0.165 * sc)), Vector((0.040, 0.040, 0.040)) * sc, 8, 6, mat_idx=2)
        finalize_bm(bm, f"{outfit['id']}_Headgear", "HEAD")

    # 5. 斜挎包 (bag)
    if "bag" in slots:
        bm = bmesh.new()
        zm = spec["z_mid"]
        rx, ry = spec["rx_mid"], spec["ry_mid"]
        # 斜挎肩带
        strap_rot = Matrix.Rotation(0.52, 3, 'Y')
        add_torus_part(bm, Vector((0, 0, zm + 0.04 * sc)), rx * 1.04, ry * 1.04, 0.015 * sc, 20, 6, mat_idx=1, rot=strap_rot)
        # 右侧圆润斜挎小包 + 包盖 + 金扣
        bx, by, bz = rx * 0.96, -0.05 * sc, zm - 0.04 * sc
        add_sphere_part(bm, Vector((bx, by, bz)), Vector((0.055, 0.095, 0.085)) * sc, 12, 8, mat_idx=0)
        add_sphere_part(bm, Vector((bx + 0.015 * sc, by, bz + 0.025 * sc)), Vector((0.048, 0.088, 0.045)) * sc, 10, 6, mat_idx=1)
        add_sphere_part(bm, Vector((bx + 0.052 * sc, by, bz - 0.005 * sc)), Vector((0.014, 0.018, 0.018)) * sc, 8, 5, mat_idx=2)
        finalize_bm(bm, f"{outfit['id']}_Bag", "BODY")

    # 6. 墨镜 / 睡眠眼罩 (face_wear)
    if "face_wear" in slots:
        bm = bmesh.new()
        ez = spec["z_top"] + 0.255 * sc
        fy = -(spec["ry_top"] * 1.48)
        if "眼罩" in name:
            # 柔软弧形睡眠眼罩 + 绕头松紧带
            add_sphere_part(bm, Vector((0, fy, ez)), Vector((0.20, 0.032, 0.072)) * sc, 14, 8, mat_idx=0)
            add_torus_part(bm, Vector((0, 0, ez)), spec["rx_top"] * 1.50, spec["ry_top"] * 1.40, 0.014 * sc, 20, 6, mat_idx=1)
        else:
            # 时尚墨镜：左右双圆镜片 + 鼻梁 + 镜框
            for sgn in (-1.0, 1.0):
                c = Vector((sgn * 0.115 * sc, fy, ez))
                add_torus_part(bm, c, 0.072 * sc, 0.018 * sc, 0.012 * sc, 14, 6, mat_idx=1, rot=Matrix.Rotation(math.pi * 0.5, 3, 'X'))
                add_sphere_part(bm, c, Vector((0.066, 0.014, 0.058)) * sc, 10, 6, mat_idx=0)
            add_sphere_part(bm, Vector((0, fy, ez + 0.01 * sc)), Vector((0.048, 0.012, 0.012)) * sc, 8, 5, mat_idx=2)
        finalize_bm(bm, f"{outfit['id']}_FaceWear", "HEAD")

    # 7. 头戴耳机 / 耳麦 (headphone)
    if "headphone" in slots:
        bm = bmesh.new()
        hz = spec["head_z"]
        ez = spec["z_top"] + 0.30 * sc
        rx_h = spec["rx_top"] * 1.56
        # 头梁半环
        add_torus_part(bm, Vector((0, 0, ez + 0.04 * sc)), rx_h, 0.025 * sc, 0.020 * sc, 20, 6, mat_idx=0, rot=Matrix.Rotation(math.pi * 0.5, 3, 'X'))
        # 左右大耳罩
        for sgn in (-1.0, 1.0):
            add_sphere_part(bm, Vector((sgn * rx_h, 0, ez)), Vector((0.048, 0.095, 0.105)) * sc, 12, 8, mat_idx=0)
            add_sphere_part(bm, Vector((sgn * (rx_h - 0.02 * sc), 0, ez)), Vector((0.032, 0.082, 0.090)) * sc, 10, 6, mat_idx=1)
        finalize_bm(bm, f"{outfit['id']}_Headphone", "HEAD")

    return parts


def assign_skin_weights(obj: bpy.types.Object, arm: bpy.types.Object, bone_hint: str, spec: dict):
    """按高度平滑分配与目标骨架 100% 同名的骨骼蒙皮权重。"""
    bone_names = {b.name for b in arm.data.bones}
    sc = spec["scale"]
    zb, zt = spec["z_bot"], spec["z_top"]

    def get_vg(name: str):
        if name not in bone_names:
            name = "Spine" if "Spine" in bone_names else "Root"
        vg = obj.vertex_groups.get(name)
        if vg is None:
            vg = obj.vertex_groups.new(name=name)
        return vg

    if bone_hint == "HEAD":
        vg = get_vg("Head")
        vg.add([v.index for v in obj.data.vertices], 1.0, 'REPLACE')
    elif bone_hint == "NECK":
        bname = "Neck" if "Neck" in bone_names else "Spine"
        vg = get_vg(bname)
        vg.add([v.index for v in obj.data.vertices], 1.0, 'REPLACE')
    elif bone_hint == "PELVIS":
        vg_p = get_vg("Pelvis")
        vg_s = get_vg("Spine")
        for v in obj.data.vertices:
            t = max(0.0, min(1.0, (v.co.z - zb) / max(1e-4, 0.10 * sc)))
            vg_p.add([v.index], 1.0 - 0.35 * t, 'REPLACE')
            if t > 0.01:
                vg_s.add([v.index], 0.35 * t, 'REPLACE')
    else:  # BODY: Pelvis -> Spine -> Neck 平滑梯度
        vg_p = get_vg("Pelvis")
        vg_s = get_vg("Spine")
        vg_n = get_vg("Neck" if "Neck" in bone_names else "Spine")
        for v in obj.data.vertices:
            f = max(0.0, min(1.0, (v.co.z - zb) / max(1e-4, zt - zb)))
            if f < 0.45:
                w_s = f / 0.45
                vg_p.add([v.index], 1.0 - w_s, 'REPLACE')
                vg_s.add([v.index], w_s, 'REPLACE')
            else:
                w_n = (f - 0.45) / 0.55 * 0.45
                vg_s.add([v.index], 1.0 - w_n, 'REPLACE')
                vg_n.add([v.index], w_n, 'REPLACE')

    mod = obj.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm
    obj.parent = arm


def _resolve_cli_path(text: str) -> Path:
    p = Path(text)
    return p if p.is_absolute() else (ROOT / p).resolve()


def main():
    t0 = time.time()
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser(description="生成 84 款衣橱 GLB；可用 --only-ids 与 --out-dir 只导出指定款到独立目录")
    ap.add_argument("--only-ids", default="", help="逗号分隔款号，支持 302 或 outfit_302；留空为全量")
    ap.add_argument("--out-dir", default="", help="GLB 输出目录，默认 game/art/outfits/meshes")
    ap.add_argument("--report-path", default="", help="构建报告 JSON 路径，默认 <out-dir>/_build_report.json")
    args = ap.parse_args(argv)

    only_ids = set()
    if args.only_ids.strip():
        for token in args.only_ids.split(","):
            tok = token.strip()
            if not tok:
                continue
            only_ids.add(tok if tok.startswith("outfit_") else f"outfit_{tok}")

    out_dir = _resolve_cli_path(args.out_dir) if args.out_dir else OUT_DIR
    report_path = _resolve_cli_path(args.report_path) if args.report_path else (out_dir / "_build_report.json")
    out_dir.mkdir(parents=True, exist_ok=True)
    if not only_ids and out_dir == OUT_DIR:
        PREVIEW_DIR.mkdir(parents=True, exist_ok=True)

    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    outfits = catalog["outfits"]
    known_ids = {o["id"] for o in outfits}
    unknown = sorted(only_ids - known_ids)
    if unknown:
        raise ValueError(f"--only-ids 包含目录中不存在的款号: {unknown}")
    selected = [o for o in outfits if not only_ids or o["id"] in only_ids]

    report_items = []
    for idx, outfit in enumerate(selected):
        oid = outfit["id"]
        is_refined = oid in REFINED_IDS
        family = outfit.get("body_family", "rabbit")
        if family not in FAMILY_SPEC:
            family = "rabbit"
        spec = FAMILY_SPEC[family]
        pal = outfit.get("palette") or ["#D52C43", "#FFF3D9", "#FFC353"]
        c0 = pal[0]
        c1 = pal[1] if len(pal) > 1 else "#FFF3D9"
        c2 = pal[2] if len(pal) > 2 else "#FFC353"

        bpy.ops.wm.read_factory_settings(use_empty=True)
        scene = bpy.context.scene
        scene.unit_settings.system = "METRIC"
        scene.unit_settings.scale_length = 1.0

        # 导入标准骨架，删除素体网格与动画，仅保留纯同名骨骼树
        bpy.ops.import_scene.gltf(filepath=str(RIG_PATHS[family]))
        arm = next(o for o in scene.objects if o.type == "ARMATURE")
        probe = None
        if is_refined:
            base_mesh = next((o for o in scene.objects if o.type == "MESH" and len(o.vertex_groups) > 0), None)
            if base_mesh is None:
                raise RuntimeError(f"{oid} 找不到带蒙皮权重的素体网格以建立贴合探针")
            probe = SurfaceProbe(base_mesh)
        for o in list(scene.objects):
            if o != arm:
                bpy.data.objects.remove(o, do_unlink=True)
        for act in list(bpy.data.actions):
            bpy.data.actions.remove(act)

        knit_n = bpy.data.images.load(str(KNIT_NORMAL), check_existing=True) if KNIT_NORMAL.is_file() else None
        if knit_n:
            knit_n.colorspace_settings.name = "Non-Color"
            knit_n.pack()
        knit_r = bpy.data.images.load(str(KNIT_ROUGH), check_existing=True) if KNIT_ROUGH.is_file() else None
        if knit_r:
            knit_r.colorspace_settings.name = "Non-Color"
            knit_r.pack()

        if is_refined:
            mats = make_special_materials(oid, outfit, knit_n, knit_r)
        else:
            m0 = make_fabric_material(f"{oid}_Main", c0, 0.86, True, knit_n, knit_r)
            m1 = make_fabric_material(f"{oid}_Trim", c1, 0.88, True, knit_n, knit_r)
            m2 = make_fabric_material(f"{oid}_Accent", c2, 0.55, False)
            mats = [m0, m1, m2]

        parts = build_outfit_geometry(outfit, spec, mats, probe=probe)
        tris = 0
        part_stats = []
        for bone_hint, obj in parts:
            assign_skin_weights(obj, arm, bone_hint, spec)
            obj.data.calc_loop_triangles()
            n_tris = len(obj.data.loop_triangles)
            tris += n_tris
            part_stats.append({
                "name": obj.name,
                "triangles": n_tris,
                "vertices": len(obj.data.vertices),
                "vertex_groups": [g.name for g in obj.vertex_groups],
                "materials": len(obj.data.materials),
            })

        # 只选中骨架与服装部件导出干净 GLB
        bpy.ops.object.select_all(action='DESELECT')
        arm.select_set(True)
        for _, obj in parts:
            obj.select_set(True)

        out_glb = out_dir / f"{oid}.glb"
        bpy.ops.export_scene.gltf(
            filepath=str(out_glb),
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_skins=True,
            export_animations=False,
        )
        item_entry = {
            "id": oid,
            "name": outfit["name"],
            "hero": outfit["hero"],
            "family": family,
            "triangles": tris,
            "bones": len(arm.data.bones),
            "bytes": out_glb.stat().st_size,
            "sha256": sha256_file(out_glb),
        }
        if is_refined:
            item_entry["parts"] = part_stats
            item_entry["refine_checks"] = outfit.get("_refine_checks", {})
            item_entry["max_part_triangles"] = max(p["triangles"] for p in part_stats)
        report_items.append(item_entry)
        if (idx + 1) % 21 == 0 or idx == len(selected) - 1 or is_refined:
            print(f"[WARDROBE-84] {idx + 1}/{len(selected)} {oid} ({outfit['name']}) tris={tris}", flush=True)

    rep = {
        "schema_version": 1,
        "only_ids": sorted(only_ids) if only_ids else None,
        "out_dir": str(out_dir),
        "count": len(report_items),
        "max_triangles": max(r["triangles"] for r in report_items),
        "min_triangles": min(r["triangles"] for r in report_items),
        "elapsed_s": round(time.time() - t0, 1),
        "items": report_items,
    }
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(rep, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"WARDROBE_84_OK count={rep['count']} max_tris={rep['max_triangles']} elapsed={rep['elapsed_s']}s", flush=True)


if __name__ == "__main__":
    main()
