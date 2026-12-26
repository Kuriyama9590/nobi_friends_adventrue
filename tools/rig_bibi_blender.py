#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Bibi 骨骼化先导试点：Blender 5.2 后台绑定与 GLB 导出。

用法（仓库根目录，全程后台静音）：
  & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" --background --factory-startup --python-exit-code 1 --python tools/rig_bibi_blender.py

可选参数（放在 -- 之后）：
  -- --raw <Bibi.glb 路径> --out <bibi_rig.glb 路径> --report <报告 json 路径>

坐标与尺度约定：
  - 输入 Bibi.glb 为 Godot 米制素体（HOME_UNIT = 1.06/211 m/像素，Bibi 身高比 RATIO=1），脚底地面 y=0，正面 +Z。
  - Blender 内部坐标自动由 glTF 导入转换（Godot x,y,z -> Blender x,-z,y）。本脚本骨骼位置用 Godot 本地像素单位书写，
    经 S 换算为米、再映射到 Blender 坐标，往返后精确回到 Godot 米制坐标。
  - 骨骼名严格采用派单指定的 20 根：Root/Pelvis/Spine/Neck/Head/EarL_01..02/EarR_01..02/
    ShoulderL/ArmL/PawL/ShoulderR/ArmR/PawR/LegL/FootL/LegR/FootR/Tail。
  - 拓扑与面数：各分件绑定前按比例 Decimate（head 3200 / body 900 / 四肢与尾各 320，合计约 5,700 面，预算 <=8,000），
    保持平滑法线与圆润轮廓；脚底减面后最低高度精确归零。
  - UV0（UV_Map，TEXCOORD_0）为非重叠图集展开 UV，供打包在 Bibi_Fur 中的 512x512 暖杏 BaseColor 贴图采样；
    UV1（UV_Ear，TEXCOORD_1，Godot 中 UV2）保存原耳瓣遮罩 u（x）与弯折权重 w（y），非头部件为 (0,0)。
  - 所有动作内部谐波频率均为整数周期，首尾相位严格一致，且逐帧对全部脚底顶点做地面防穿修正（0.5mm 余量）。
  - 蒙皮权重：豆手/脚/尾球 100% 刚体绑定对应骨保证不走形；头骨主体归 Head，左右耳分别平滑归属 EarL_01/02 与 EarR_01/02；
    头耳过渡采用带种子约束的图拉普拉斯平滑（无硬锁台阶），躯干为空间连续骨盆/脊柱/颈/肩/腿平滑权重。
"""
import argparse
import json
import math
import os
import struct
import sys
import time
import zlib

import numpy as np
from mathutils.bvhtree import BVHTree

import bpy
import bmesh
from mathutils import Matrix, Quaternion, Vector

S = 1.06 / 211.0  # 米 / 原画本地单位（Cast.HOME_UNIT，Bibi ratio=1）
FPS = 60

# (bone, parent, head 本地像素 (x,y,z) Godot 轴向, tail 本地像素 (x,y,z))
BONES = [
    ("Root", None, (0.0, 0.0, 0.0), (0.0, 30.0, 0.0)),
    ("Pelvis", "Root", (0.0, 26.0, 0.0), (0.0, 42.0, 0.0)),
    ("Spine", "Pelvis", (0.0, 42.0, 0.0), (0.0, 64.0, 0.0)),
    ("Neck", "Spine", (0.0, 64.0, 0.0), (0.0, 86.0, 0.0)),
    ("Head", "Neck", (0.0, 109.0, 0.0), (0.0, 175.0, 0.0)),
    ("EarL_01", "Head", (-38.0, 149.0, -12.0), (-58.0, 172.0, -20.0)),
    ("EarL_02", "EarL_01", (-58.0, 172.0, -20.0), (-48.0, 200.0, -6.0)),
    ("EarR_01", "Head", (42.0, 160.0, 38.0), (61.0, 137.0, 78.0)),
    ("EarR_02", "EarR_01", (61.0, 137.0, 78.0), (62.0, 104.0, 82.0)),
    ("ShoulderL", "Spine", (-34.0, 52.0, 6.0), (-50.0, 45.0, 8.0)),
    ("ArmL", "ShoulderL", (-50.0, 45.0, 8.0), (-56.0, 43.0, 9.0)),
    ("PawL", "ArmL", (-61.0, 42.0, 10.0), (-75.0, 42.0, 10.0)),
    ("ShoulderR", "Spine", (34.0, 52.0, 6.0), (50.0, 45.0, 8.0)),
    ("ArmR", "ShoulderR", (50.0, 45.0, 8.0), (56.0, 43.0, 9.0)),
    ("PawR", "ArmR", (61.0, 42.0, 10.0), (75.0, 42.0, 10.0)),
    ("LegL", "Pelvis", (-30.0, 26.0, 4.0), (-39.0, 12.0, 6.0)),
    ("FootL", "LegL", (-43.0, 10.0, 6.0), (-43.0, 10.0, 24.0)),
    ("LegR", "Pelvis", (30.0, 26.0, 4.0), (39.0, 12.0, 6.0)),
    ("FootR", "LegR", (43.0, 10.0, 6.0), (43.0, 10.0, 24.0)),
    ("Tail", "Pelvis", (0.0, 29.0, -28.0), (0.0, 29.0, -48.0)),
]
BONE_NAMES = [b[0] for b in BONES]
BONE_PARENT = {b[0]: b[1] for b in BONES}

PARTS = ["head", "body", "left_hand", "right_hand", "left_foot", "right_foot", "tail"]
# 减面目标（三角形）：合计约 5,700 面（预算上限 8,000，目标区间 5,200–7,200）
DECIMATE_TARGETS = {
    "head": 3200,
    "body": 900,
    "left_hand": 320,
    "right_hand": 320,
    "left_foot": 320,
    "right_foot": 320,
    "tail": 320,
}
TEX_SIZE = 512

# (挂点节点名, 所在骨骼, Godot 本地像素位置)
SOCKETS = [
    ("Attach_Hat", "Head", (0.0, 187.0, -2.0)),       # 头局部 (0,78,-2)，沿用 wardrobe._hat 位置
    ("Attach_Face", "Head", (0.0, 109.0, 72.0)),      # 面部中心前方，供表情面片/挂饰
    ("Attach_Collar", "Neck", (0.0, 39.0, 0.0)),      # 原点与 parts.body 一致，原围巾局部坐标可直接复用
    ("Attach_Back", "Spine", (0.0, 44.0, -38.0)),     # 背包挂点
    ("Attach_PropL", "PawL", (-61.0, 42.0, 10.0)),    # 左豆豆手中心道具握点
    ("Attach_PropR", "PawR", (61.0, 42.0, 10.0)),     # 右豆豆手中心道具握点
]

ACTIONS = ["idle", "walk", "run", "sit", "hold", "wave", "nod", "cheer", "sleep"]
ACTION_FRAMES = {
    "idle": 192,   # 3.2 s，沿用 nobi.gd 待机呼吸周期
    "walk": 48,    # 0.8 s，沿用 studio.gd 步频
    "run": 27,     # 0.45 s
    "sit": 192,    # 3.2 s
    "hold": 144,   # 2.4 s
    "wave": 144,   # 2.4 s，沿用 gestures.gd 招手周期
    "nod": 96,     # 1.6 s（2 次点头）
    "cheer": 96,   # 1.6 s（2 次跃动）
    "sleep": 240,  # 4.0 s
}


def g_to_bl(gx, gy, gz):
    """Godot 本地像素 (x,y,z) -> Blender 米制 (x, -z, y)。"""
    return Vector((gx * S, -gz * S, gy * S))


def bl_to_g_local(co):
    """Blender 米制坐标 -> Godot 本地像素坐标 (x, y, z)。"""
    return (co.x / S, co.z / S, -co.y / S)


def clamp01(x):
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def smoothstep(e0, e1, x):
    t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def make_material(name, srgb_hex):
    r = int(srgb_hex[0:2], 16) / 255.0
    g = int(srgb_hex[2:4], 16) / 255.0
    b = int(srgb_hex[4:6], 16) / 255.0
    mat = bpy.data.materials.new(name)
    if mat.node_tree is None:
        mat.use_nodes = True
    lin = (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b))
    mat.diffuse_color = (lin[0], lin[1], lin[2], 1.0)
    bsdf = mat.node_tree.nodes.get("Principled BSDF") if mat.node_tree else None
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (lin[0], lin[1], lin[2], 1.0)
        bsdf.inputs["Metallic"].default_value = 0.0
        bsdf.inputs["Roughness"].default_value = 0.85
    return mat


def clean_part_mesh(obj, dissolve=False):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    before_v = len(bm.verts)
    tris_before = sum(len(f.verts) - 2 for f in bm.faces)
    if dissolve:
        bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
    # 只清理完全不属于任何面的游离顶点，不动共享拓扑与 UV 缝
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    # 三角化计数与退化面复检（不改动网格，只统计）
    bm2 = bmesh.new()
    bm2.from_mesh(obj.data)
    bm2.faces.ensure_lookup_table()
    tris_after = sum(len(f.verts) - 2 for f in bm2.faces)
    zero_area = sum(1 for f in bm2.faces if f.calc_area() < 1e-12)
    non_finite = sum(1 for v in bm2.verts if not all(math.isfinite(c) for c in v.co))
    bm2.free()
    return {
        "verts_before": before_v,
        "verts_after": len(obj.data.vertices),
        "tris_before": tris_before,
        "tris_after": tris_after,
        "zero_area_faces": zero_area,
        "non_finite_verts": non_finite,
    }


def decimate_part(obj, target_tris, part_name):
    """按比例 COLLAPSE 减面到目标面数附近，保持闭合流形、纯三角面与平滑法线。
    减面后脚底部最低 Z 精确归零；提取原头模耳瓣 UV 存为 POINT 属性，供权重与贴图生成使用。
    """
    me = obj.data
    tris_before = sum(len(p.vertices) - 2 for p in me.polygons)
    verts_orig = [v.co.copy() for v in me.vertices]
    polys_orig = [list(p.vertices) for p in me.polygons]
    bvh = BVHTree.FromPolygons(verts_orig, polys_orig)
    orig_poly_u = None
    if part_name == "head" and len(me.uv_layers) > 0:
        uv0_orig = me.uv_layers[0]
        orig_poly_u = [[uv0_orig.data[li].uv.x for li in p.loop_indices] for p in me.polygons]
        global _BIBI_HEAD_RAY_CTX, _BIBI_SKULL_Z_CACHE
        _BIBI_HEAD_RAY_CTX = (bvh, verts_orig, polys_orig, orig_poly_u)
        _BIBI_SKULL_Z_CACHE = {}

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("Decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = min(1.0, float(target_tris) / max(1, tris_before))
    mod.use_collapse_triangulate = True
    mod.delimit = set()  # 不让 UV/法线缝阻挡轮廓最优塌陷
    bpy.ops.object.modifier_apply(modifier=mod.name)

    me = obj.data
    # 先做 bmesh 清理与三角化（bmesh 保留 UV0），清理后再读取耳遮罩 UV，彻底避免顶点重排错位
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-6, edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    me.update()

    # 减面后的 UV0 即 Decimate 插值后的原头模耳瓣 UV（u 耳遮罩, w 弯折权重）
    if part_name == "head" and len(me.uv_layers) > 0:
        uv0 = me.uv_layers[0]
        acc = [[0.0, 0.0, 0] for _ in range(len(me.vertices))]
        for poly in me.polygons:
            for li in poly.loop_indices:
                vi = me.loops[li].vertex_index
                uv = uv0.data[li].uv
                acc[vi][0] += uv.x
                acc[vi][1] += uv.y
                acc[vi][2] += 1
        ear_uv = [(a[0] / max(1, a[2]), a[1] / max(1, a[2])) for a in acc]
    else:
        # 非头部件 Blender UV 约定写 (0,1)，导出 glTF 翻转后在 Godot 中为 (0,0)
        ear_uv = [(0.0, 1.0)] * len(me.vertices)
    us = [e[0] for e in ear_uv]
    ws = [e[1] for e in ear_uv]

    # 贴图专用干净耳遮罩：在单个原三角形内做重心插值，不跨 UV 接缝平均（不用于权重或 UV_Ear，导出前删除）
    mask_u = [0.0] * len(me.vertices)
    if part_name == "head" and orig_poly_u is not None:
        for i, v in enumerate(me.vertices):
            loc, _nrm, pidx, _dist = bvh.find_nearest(v.co)
            if loc is None or pidx is None or pidx >= len(polys_orig):
                continue
            vs = polys_orig[pidx]
            if len(vs) < 3:
                continue
            a, b, c = verts_orig[vs[0]], verts_orig[vs[1]], verts_orig[vs[2]]
            e0, e1, e2 = b - a, c - a, loc - a
            d00, d01, d11 = e0.dot(e0), e0.dot(e1), e1.dot(e1)
            d20, d21 = e2.dot(e0), e2.dot(e1)
            den = d00 * d11 - d01 * d01
            if abs(den) < 1e-20:
                continue
            bv = (d11 * d20 - d01 * d21) / den
            bw = (d00 * d21 - d01 * d20) / den
            ba = 1.0 - bv - bw
            us_tri = orig_poly_u[pidx]
            if len(us_tri) >= 3:
                mask_u[i] = clamp01(ba * us_tri[0] + bv * us_tri[1] + bw * us_tri[2])

    # 脚趾底面精确归零（保证全角色 min_y=0.0）
    if part_name in ("left_foot", "right_foot"):
        min_z = min(v.co.z for v in me.vertices)
        for v in me.vertices:
            v.co.z -= min_z
        me.update()

    # 清理自定义分裂法线并启用平滑着色，获得自然圆润受光
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    if hasattr(me, "shade_smooth"):
        me.shade_smooth()
    for p in me.polygons:
        p.use_smooth = True
    me.update()

    # 清空 UV 层并新建唯一 UV_Map（供 smart_project 非重叠展开，避免槽位错乱）
    while len(me.uv_layers) > 0:
        me.uv_layers.remove(me.uv_layers[0])
    uv_map = me.uv_layers.new(name="UV_Map")
    me.uv_layers.active_index = 0
    me.update()

    # 将耳瓣 UV 数据以 POINT float2 属性保存（join 与 smart_project 均原样保留 POINT 属性）
    attr = me.attributes.get("ear_uv_store")
    if attr is not None:
        me.attributes.remove(attr)
    attr = me.attributes.new(name="ear_uv_store", type="FLOAT2", domain="POINT")
    flat = []
    for u, v in zip(us, ws):
        flat.extend((u, v))
    attr.data.foreach_set("vector", flat)
    me.update()
    if "ear_u_face_mask" in me.attributes:
        me.attributes.remove(me.attributes["ear_u_face_mask"])
    mask_attr = me.attributes.new(name="ear_u_face_mask", type="FLOAT", domain="POINT")
    mask_attr.data.foreach_set("value", mask_u)
    me.update()

    # 复检：纯三角、零面积面、边界边与 >2 面非流形边分开统计、最大轮廓偏差
    bm2 = bmesh.new()
    bm2.from_mesh(me)
    bm2.faces.ensure_lookup_table()
    tris_after = sum(len(f.verts) - 2 for f in bm2.faces)
    zero_area = sum(1 for f in bm2.faces if f.calc_area() < 1e-12)
    boundary_edges = sum(1 for e in bm2.edges if len(e.link_faces) == 1)
    bad_nonmanifold_edges = sum(1 for e in bm2.edges if len(e.link_faces) > 2)
    verts = len(bm2.verts)
    edges = len(bm2.edges)
    faces = len(bm2.faces)
    euler = verts - edges + faces
    bm2.free()
    non_manifold_edges = bad_nonmanifold_edges

    devs = []
    step = max(1, len(me.vertices) // 500)
    for i in range(0, len(me.vertices), step):
        res = bvh.find_nearest(me.vertices[i].co)
        if res[0] is not None:
            devs.append(res[3])
    max_dev = max(devs) if devs else 0.0
    mean_dev = (sum(devs) / len(devs)) if devs else 0.0
    return {
        "target_tris": target_tris,
        "tris_before": tris_before,
        "verts_after": len(me.vertices),
        "tris_after": tris_after,
        "zero_area_faces": zero_area,
        "boundary_edges": boundary_edges,
        "nonmanifold_edges": bad_nonmanifold_edges,
        "euler_v_e_f": euler,
        "max_dev_to_orig_surface_m": round(max_dev, 6),
        "mean_dev_to_orig_surface_m": round(mean_dev, 6),
        "has_custom_normals_after": bool(me.has_custom_normals),
    }


def write_png_rgb8(path, rgb_uint8):
    """纯 Python 写 8-bit RGB PNG（精确 sRGB 字节，无色彩空间歧义）。"""
    h, w, _ = rgb_uint8.shape
    raw = bytearray()
    for y in range(h):
        raw.append(0)  # filter None
        raw.extend(rgb_uint8[y].tobytes())

    def chunk(tag, data_b):
        return struct.pack(">I", len(data_b)) + tag + data_b + struct.pack(">I", zlib.crc32(tag + data_b) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def np_smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# Bibi 默认 smile 表情五官矢量参数，严格取自 game/actor/art.gd 与 game/nobi_study/ink.gd。
# 画稿坐标 u 向右、v 向下；头局部（Godot 轴向）p 满足 u = p.x, v = -p.y（fur.gdshader /192 采样约定）。
BIBI_INK_RGB = np.array([17.0, 15.0, 17.0])
BIBI_MOUTH_RGB = np.array([172.0, 57.0, 56.0])
BIBI_IRIS_RGB = np.array([255.0, 155.0, 157.0])
BIBI_EYE_OUTLINE = [-21, -10, 2, -12, 12, -16, 16, -16, 31, 2, 14, 21, 0, 21, -15, 21, -27, 7, -21, -10]
BIBI_EYE_WHITE = [-17, -6, -9, -7, 4, -9, 13, -12, 24, 1, 6, 1, -2, 1, -8, 1, -17, 1, -17, -6]
BIBI_BROW = [-13, -22, -7, -23, 0, -25, 5, -26]
BIBI_EYE_ACCENT = [-16, 9, -19, 11, -21, 13, -24, 14]
BIBI_MOUTH_CURVE = [-13, 0, -12, 5, -4, 6, 0, 1, 3, 6, 11, 6, 13, 0]

# 原头完整闭合网格的 BVH 与单三角形耳遮罩 UV，仅用于贴图烘焙时识别头壳前表面深度，不进导出数据。
_BIBI_HEAD_RAY_CTX = None
_BIBI_SKULL_Z_CACHE = {}


def _orig_poly_u_at(pidx, loc, verts_orig, polys_orig, orig_poly_u):
    vs = polys_orig[pidx]
    if len(vs) < 3 or pidx >= len(orig_poly_u):
        return 1.0
    a, b, c = verts_orig[vs[0]], verts_orig[vs[1]], verts_orig[vs[2]]
    e0, e1, e2 = b - a, c - a, loc - a
    d00, d01, d11 = e0.dot(e0), e0.dot(e1), e1.dot(e1)
    d20, d21 = e2.dot(e0), e2.dot(e1)
    den = d00 * d11 - d01 * d01
    us = orig_poly_u[pidx]
    if len(us) < 3 or abs(den) < 1e-20:
        return sum(us) / max(1, len(us))
    bv = (d11 * d20 - d01 * d21) / den
    bw = (d00 * d21 - d01 * d20) / den
    ba = 1.0 - bv - bw
    return ba * us[0] + bv * us[1] + bw * us[2]


def skull_front_z_at(lx, ly):
    """在头局部 (lx, ly) 处沿 +Z -> -Z 做完整头网格多重射线，跳过垂耳层(u>=0.06 或背面)，返回头壳前表面 lz。"""
    key = (int(round(lx)), int(round(ly)))
    if key in _BIBI_SKULL_Z_CACHE:
        return _BIBI_SKULL_Z_CACHE[key]
    kx, ky = key
    result = None
    if _BIBI_HEAD_RAY_CTX is not None:
        bvh, verts_orig, polys_orig, orig_poly_u = _BIBI_HEAD_RAY_CTX
        step = Vector((0.0, 1.0, 0.0))  # Blender +Y 对应 Godot -Z（由脸前向后）
        cur = Vector((kx * S, -320.0 * S, (ky + 109.0) * S))
        for _ in range(16):
            loc, nrm, pidx, _dist = bvh.ray_cast(cur, step)
            if loc is None or pidx is None or pidx >= len(polys_orig):
                break
            u_hit = _orig_poly_u_at(pidx, loc, verts_orig, polys_orig, orig_poly_u)
            if u_hit < 0.06 and (-nrm.y) > 0.2:
                result = -loc.y / S
                break
            cur = loc + step * (0.05 * S)
    _BIBI_SKULL_Z_CACHE[key] = result
    return result


def bez_curve(coords, steps=16):
    pts = [Vector((float(coords[0]), float(coords[1])))]
    cur = pts[0].copy()
    for i in range(2, len(coords) - 5, 6):
        a = Vector((float(coords[i]), float(coords[i + 1])))
        b = Vector((float(coords[i + 2]), float(coords[i + 3])))
        e = Vector((float(coords[i + 4]), float(coords[i + 5])))
        for k in range(1, steps + 1):
            t = k / float(steps)
            mt = 1.0 - t
            p = cur * (mt * mt * mt) + a * (3 * mt * mt * t) + b * (3 * mt * t * t) + e * (t * t * t)
            pts.append(p)
        cur = e.copy()
    return np.array([[p.x, p.y] for p in pts], dtype=np.float64)


def offset_pts(pts, cx, cy, scale=1.0, mirror=1.0):
    out = pts.copy() * scale
    out[:, 0] *= mirror
    out[:, 0] += cx
    out[:, 1] += cy
    return out


class FacePainter:
    """1024 高分辨率预乘 alpha 五官图层，覆盖 [-112,112]^2 画稿区域，随后按 UV 采样。"""

    N = 1024
    SPAN = 224.0

    def __init__(self):
        self.pm = np.zeros((self.N, self.N, 3), dtype=np.float64)
        self.a = np.zeros((self.N, self.N, 1), dtype=np.float64)

    def _patch(self, bbox):
        x0, y0, x1, y1 = bbox
        ix0 = max(0, int(math.floor((x0 + 112.0) / self.SPAN * (self.N - 1))) - 2)
        ix1 = min(self.N - 1, int(math.ceil((x1 + 112.0) / self.SPAN * (self.N - 1))) + 2)
        iy0 = max(0, int(math.floor((y0 + 112.0) / self.SPAN * (self.N - 1))) - 2)
        iy1 = min(self.N - 1, int(math.ceil((y1 + 112.0) / self.SPAN * (self.N - 1))) + 2)
        if ix1 < ix0 or iy1 < iy0:
            return None
        yy, xx = np.mgrid[iy0:iy1 + 1, ix0:ix1 + 1]
        uu = -112.0 + xx / float(self.N - 1) * self.SPAN
        vv = -112.0 + yy / float(self.N - 1) * self.SPAN
        return ix0, ix1, iy0, iy1, uu, vv

    def _compose(self, patch, alpha, col, opacity):
        if patch is None:
            return
        ix0, ix1, iy0, iy1, _, _ = patch
        a = np.clip(alpha * opacity, 0.0, 1.0)[:, :, None]
        sub_pm = self.pm[iy0:iy1 + 1, ix0:ix1 + 1]
        sub_a = self.a[iy0:iy1 + 1, ix0:ix1 + 1]
        col_arr = np.asarray(col, dtype=np.float64).reshape(1, 1, 3)
        self.pm[iy0:iy1 + 1, ix0:ix1 + 1] = col_arr * a + sub_pm * (1.0 - a)
        self.a[iy0:iy1 + 1, ix0:ix1 + 1] = a + sub_a * (1.0 - a)

    def ellipse(self, cx, cy, rx, ry, col, opacity=1.0):
        pad = 3.0
        patch = self._patch((cx - rx - pad, cy - ry - pad, cx + rx + pad, cy + ry + pad))
        if patch is None:
            return
        _, _, _, _, uu, vv = patch
        d = (np.sqrt(((uu - cx) / rx) ** 2 + ((vv - cy) / ry) ** 2) - 1.0) * min(rx, ry)
        alpha = 1.0 - np_smoothstep(-0.6, 0.6, d)
        self._compose(patch, alpha, col, opacity)

    def stroke(self, pts, width, col, opacity=1.0, close=False):
        pts = np.asarray(pts, dtype=np.float64)
        if len(pts) < 2:
            return
        hw = width * 0.5
        xs, ys = pts[:, 0], pts[:, 1]
        pad = hw + 4.0
        patch = self._patch((xs.min() - pad, ys.min() - pad, xs.max() + pad, ys.max() + pad))
        if patch is None:
            return
        _, _, _, _, uu, vv = patch
        d2 = np.full(uu.shape, 1e20, dtype=np.float64)
        segs = len(pts) if close else len(pts) - 1
        for i in range(segs):
            p0 = pts[i]
            p1 = pts[(i + 1) % len(pts)]
            vx, vy = p1[0] - p0[0], p1[1] - p0[1]
            l2 = vx * vx + vy * vy + 1e-20
            t = np.clip(((uu - p0[0]) * vx + (vv - p0[1]) * vy) / l2, 0.0, 1.0)
            dx = uu - (p0[0] + t * vx)
            dy = vv - (p0[1] + t * vy)
            d2 = np.minimum(d2, dx * dx + dy * dy)
        d = np.sqrt(d2)
        alpha = 1.0 - np_smoothstep(hw - 0.55, hw + 0.55, d)
        self._compose(patch, alpha, col, opacity)

    def poly_fill(self, pts, col, opacity=1.0):
        pts = np.asarray(pts, dtype=np.float64)
        if np.allclose(pts[0], pts[-1]):
            pts = pts[:-1]
        xs, ys = pts[:, 0], pts[:, 1]
        patch = self._patch((xs.min() - 2, ys.min() - 2, xs.max() + 2, ys.max() + 2))
        if patch is None:
            return
        _, _, _, _, uu, vv = patch
        inside = np.zeros(uu.shape, dtype=bool)
        j = len(pts) - 1
        for i in range(len(pts)):
            xi, yi = pts[i]
            xj, yj = pts[j]
            cond = ((yi > vv) != (yj > vv)) & (uu < (xj - xi) * (vv - yi) / (yj - yi + 1e-20) + xi)
            inside ^= cond
            j = i
        self._compose(patch, inside.astype(np.float64), col, opacity)

    def sample(self, u, v):
        fx = np.clip((u + 112.0) / self.SPAN * (self.N - 1), 0.0, self.N - 1.001)
        fy = np.clip((v + 112.0) / self.SPAN * (self.N - 1), 0.0, self.N - 1.001)
        ix = np.floor(fx).astype(np.int32)
        iy = np.floor(fy).astype(np.int32)
        dx = (fx - ix)[:, None]
        dy = (fy - iy)[:, None]
        pm00, pm01 = self.pm[iy, ix], self.pm[iy, ix + 1]
        pm10, pm11 = self.pm[iy + 1, ix], self.pm[iy + 1, ix + 1]
        a00, a01 = self.a[iy, ix], self.a[iy, ix + 1]
        a10, a11 = self.a[iy + 1, ix], self.a[iy + 1, ix + 1]
        pm = (pm00 * (1 - dx) + pm01 * dx) * (1 - dy) + (pm10 * (1 - dx) + pm11 * dx) * dy
        a = (a00 * (1 - dx) + a01 * dx) * (1 - dy) + (a10 * (1 - dx) + a11 * dx) * dy
        pm = np.minimum(np.maximum(pm, 0.0), a * 255.0)
        return pm, a


def build_bibi_face_painter():
    """Bibi 默认 smile：双侧垂眼（黑描边、白眼弧、短眉、粉瞳 #ff9b9d）、外眼角短撇、腮红与 ω 嘴。"""
    fp = FacePainter()
    for side in (-1, 1):
        cx, cy, mirror = 41.0 * side, 7.0, -float(side)
        outline = offset_pts(bez_curve(BIBI_EYE_OUTLINE), cx, cy, mirror=mirror)
        fp.poly_fill(outline, BIBI_INK_RGB)
        fp.stroke(outline, 1.6, BIBI_INK_RGB, close=True)
        white = offset_pts(bez_curve(BIBI_EYE_WHITE), cx, cy, mirror=mirror)
        fp.poly_fill(white, (255.0, 255.0, 255.0))
        brow = offset_pts(bez_curve(BIBI_BROW), cx, cy, mirror=mirror)
        fp.stroke(brow, 3.3, BIBI_INK_RGB)
        fp.ellipse(cx, cy + 10.0, 11.7, 7.1, BIBI_IRIS_RGB)
        accent = offset_pts(bez_curve(BIBI_EYE_ACCENT), cx, cy, mirror=mirror)
        fp.stroke(accent, 3.8, BIBI_INK_RGB)
        blush_x = side * 72.0
        fp.ellipse(blush_x, 23.0, 15.5, 10.5, (255.0, 135.0, 143.0), 0.40)
        for off in (-4.5, 0.0, 4.5):
            bx = blush_x + off
            fp.stroke(np.array([[bx, 23.0 - 6.5], [bx, 23.0 + 6.5]]), 2.4, (255.0, 120.0, 128.0), 0.52)
    mouth = offset_pts(bez_curve(BIBI_MOUTH_CURVE), 0.0, 24.0)
    fp.stroke(mouth, 4.6, BIBI_MOUTH_RGB)
    return fp


def generate_fur_basecolor_image(mesh_obj, png_path):
    """按 UV_Map 非重叠图集逐像素栅格化烘焙：奶白绒毛 + 暖杏垂耳渐变 + 左耳暖杏内染 + 原色口鼻 + 腮红 + smile 眼嘴。
    外扩 16px 颜色边距防止 mipmap 串色，然后载入 Blender 并 pack() 打包进 GLB。
    """
    me = mesh_obj.data
    uv_layer = me.uv_layers["UV_Map"]
    ear_attr = me.attributes["ear_uv_store"]  # POINT 属性在 smart_project 后仍在（此处从 UV_Ear 或属性读）
    ear_store = []
    vec_list = list(ear_attr.data)
    for d in vec_list:
        v = d.vector
        ear_store.append((v[0], v[1]))
    del vec_list

    # 先备好每顶点 3D 位置与耳 UV 数组（numpy）
    nv = len(me.vertices)
    cos = np.zeros((nv, 3), dtype=np.float64)
    for i, v in enumerate(me.vertices):
        cos[i] = (v.co.x, v.co.y, v.co.z)
    norms_bl = np.zeros((nv, 3), dtype=np.float64)
    for i, v in enumerate(me.vertices):
        norms_bl[i] = (v.normal.x, v.normal.y, v.normal.z)
    # Blender 法线 -> Godot 轴向法线后取朝前 z 分量（-normal.y）
    n_front_g = -norms_bl[:, 1]
    ear_u = np.zeros(nv, dtype=np.float64)
    for i, (u, w) in enumerate(ear_store):
        ear_u[i] = u
    mask_attr = me.attributes.get("ear_u_face_mask")
    if mask_attr is not None:
        ear_mask_u = np.array([d.value for d in mask_attr.data], dtype=np.float64)
    else:
        ear_mask_u = ear_u.copy()
    uv_px = np.zeros((len(me.loops), 2), dtype=np.float64)
    for li, d in enumerate(uv_layer.data):
        # PNG 行向下对应 v 减小：r = (1 - v) * (H - 1)
        uv_px[li] = (d.uv.x * (TEX_SIZE - 1), (1.0 - d.uv.y) * (TEX_SIZE - 1))

    face_fp = build_bibi_face_painter()
    rgb = np.zeros((TEX_SIZE, TEX_SIZE, 3), dtype=np.float64)
    base_prio = np.full((TEX_SIZE, TEX_SIZE), -1.0, dtype=np.float64)
    covered = np.zeros((TEX_SIZE, TEX_SIZE), dtype=bool)
    non_face_uv = np.zeros((TEX_SIZE, TEX_SIZE), dtype=bool)

    def iter_tri_pixels():
        for poly in me.polygons:
            lis = list(poly.loop_indices)
            vis = [me.loops[li].vertex_index for li in lis]
            for k in range(1, len(lis) - 1):
                i0, i1, i2 = vis[0], vis[k], vis[k + 1]
                l0, l1, l2 = uv_px[lis[0]], uv_px[lis[k]], uv_px[lis[k + 1]]
                min_x = max(0, int(math.floor(min(l0[0], l1[0], l2[0]))))
                max_x = min(TEX_SIZE - 1, int(math.ceil(max(l0[0], l1[0], l2[0]))))
                min_y = max(0, int(math.floor(min(l0[1], l1[1], l2[1]))))
                max_y = min(TEX_SIZE - 1, int(math.ceil(max(l0[1], l1[1], l2[1]))))
                if min_x > max_x or min_y > max_y:
                    continue
                den = (l1[1] - l2[1]) * (l0[0] - l2[0]) + (l2[0] - l1[0]) * (l0[1] - l2[1])
                if abs(den) < 1e-10:
                    continue
                yy, xx = np.mgrid[min_y:max_y + 1, min_x:max_x + 1]
                w0 = ((l1[1] - l2[1]) * (xx - l2[0]) + (l2[0] - l1[0]) * (yy - l2[1])) / den
                w1 = ((l2[1] - l0[1]) * (xx - l2[0]) + (l0[0] - l2[0]) * (yy - l2[1])) / den
                w2 = 1.0 - w0 - w1
                inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
                if not np.any(inside):
                    continue
                w0i, w1i, w2i = w0[inside], w1[inside], w2[inside]
                c0, c1, c2 = cos[i0], cos[i1], cos[i2]
                bx = w0i * c0[0] + w1i * c1[0] + w2i * c2[0]
                by = w0i * c0[1] + w1i * c1[1] + w2i * c2[1]
                bz = w0i * c0[2] + w1i * c1[2] + w2i * c2[2]
                gx, gy, gz = bx / S, bz / S, -by / S
                lx, ly, lz = gx, gy - 109.0, gz
                u = w0i * ear_u[i0] + w1i * ear_u[i1] + w2i * ear_u[i2]
                um = w0i * ear_mask_u[i0] + w1i * ear_mask_u[i1] + w2i * ear_mask_u[i2]
                nf = w0i * n_front_g[i0] + w1i * n_front_g[i1] + w2i * n_front_g[i2]
                # 头壳前表面软遮罩：耳遮罩 u、前向法线与“跳过多重垂耳命中的头壳前深度”共同约束。
                face_soft = np.zeros_like(lx)
                cand = (um < 0.15) & (nf > 0.15)
                if _BIBI_HEAD_RAY_CTX is not None:
                    if np.any(cand):
                        lxc, lyc, lzc = lx[cand], ly[cand], lz[cand]
                        z_list = [skull_front_z_at(x, y) for x, y in zip(lxc.tolist(), lyc.tolist())]
                        has_z = np.array([z is not None for z in z_list], dtype=bool)
                        zval = np.array([float(z) if z is not None else 0.0 for z in z_list], dtype=np.float64)
                        fs = np.zeros_like(lzc)
                        if np.any(has_z):
                            dz = np.abs(lzc[has_z] - zval[has_z])
                            fs[has_z] = (
                                (1.0 - np_smoothstep(0.04, 0.10, um[cand][has_z]))
                                * np_smoothstep(0.20, 0.40, nf[cand][has_z])
                                * (1.0 - np_smoothstep(2.0, 3.5, dz))
                            )
                        face_soft[cand] = fs
                else:
                    face_soft = np_smoothstep(0.15, 0.40, nf) * (1.0 - np_smoothstep(0.04, 0.12, um)) * np_smoothstep(15.0, 30.0, lz)
                yield min_x, max_x, min_y, max_y, inside, lx, ly, lz, u, face_soft

    # 预扫描：UV 图集重叠纹素只要被耳瓣/非头壳面覆盖，就标记为禁画面部墨迹，避免眼嘴跨耳投射。
    # 同时预烘焙基础毛色：共享纹素按耳遮罩优先级取暖杏耳色，避免面颊奶白底色盖到垂耳表面形成白块。
    for min_x, max_x, min_y, max_y, inside, lx, ly, lz, u, face_soft in iter_tri_pixels():
        sub = non_face_uv[min_y:max_y + 1, min_x:max_x + 1]
        bad_face = np.zeros(inside.shape, dtype=bool)
        bad_face[inside] = (face_soft <= 0.25)
        sub[bad_face] = True

        gy = ly + 109.0
        col = np.tile(np.array([255.0, 250.0, 243.0]), (len(lx), 1))
        a_ear = np_smoothstep(0.10, 0.55, u)[:, None]
        p0 = np.array([40.0, 72.0, 16.0])
        p2 = np.array([61.0, -4.0, 81.0])
        ax = p2 - p0
        t_ear = np.clip(((np.stack([lx, ly, lz], axis=1) - p0) @ ax) / float(ax @ ax), 0.0, 1.0)
        t_grad = np_smoothstep(0.15, 0.95, t_ear)[:, None]
        c_root = np.array([248.0, 218.0, 192.0])
        c_tip = np.array([233.0, 176.0, 133.0])
        col_ear = c_root * (1.0 - t_grad) + c_tip * t_grad
        col = col * (1.0 - a_ear) + col_ear * a_ear

        m_l = np_smoothstep(-22.0, -42.0, lx) * np_smoothstep(38.0, 54.0, ly) * (1.0 - np_smoothstep(18.0, 34.0, lz))
        a_l = (0.80 * m_l)[:, None]
        col_l = np.array([243.0, 199.0, 165.0])
        col = col * (1.0 - a_l) + col_l * a_l

        dm = np.sqrt((lx * 0.95) ** 2 + (ly + 1.0) ** 2)
        a_muz = (1.0 - np_smoothstep(14.0, 22.0, dm)) * np_smoothstep(25.0, 42.0, lz)
        a_muz = (0.88 * a_muz)[:, None]
        col_muz = np.array([238.0, 192.0, 155.0])
        col = col * (1.0 - a_muz) + col_muz * a_muz

        cd = ((np.abs(lx) - 68.0) / 17.0) ** 2 + ((ly + 22.0) / 13.0) ** 2
        a_bl = (np.maximum(0.0, 1.0 - cd) ** 2 * np_smoothstep(20.0, 40.0, lz) * 0.42)[:, None]
        col_bl = np.array([255.0, 158.0, 178.0])
        col = col * (1.0 - a_bl) + col_bl * a_bl

        prio = np_smoothstep(0.05, 0.30, u)
        sub_prio = base_prio[min_y:max_y + 1, min_x:max_x + 1]
        sub_rgb = rgb[min_y:max_y + 1, min_x:max_x + 1]
        prio_full = np.full(inside.shape, -1.0, dtype=np.float64)
        prio_full[inside] = prio
        col_full = np.zeros((inside.shape[0], inside.shape[1], 3), dtype=np.float64)
        col_full[inside] = col
        win = inside & (prio_full >= sub_prio)
        sub_prio[win] = prio_full[win]
        sub_rgb[win] = col_full[win]
    # 外扩 1 纹素隔离带，防止相邻 UV 岛边缘的线性采样把墨迹滤到耳面上。
    nf_pad = np.pad(non_face_uv, 1, mode="constant", constant_values=False)
    nf_dil = np.zeros_like(non_face_uv)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
        nf_dil |= nf_pad[1 + dy:1 + dy + TEX_SIZE, 1 + dx:1 + dx + TEX_SIZE]
    non_face_uv = nf_dil | non_face_uv

    base_rgb = rgb.copy()
    for min_x, max_x, min_y, max_y, inside, lx, ly, lz, u, face_soft in iter_tri_pixels():
        gy = ly + 109.0
        gz = lz
        col = base_rgb[min_y:max_y + 1, min_x:max_x + 1][inside].copy()

        # Bibi smile 眼嘴图层：只画在未被垂耳/侧面共享的头壳前表面纹素上，自然几何遮挡由深度缓冲保留。
        uv_free = (~non_face_uv[min_y:max_y + 1, min_x:max_x + 1][inside]).astype(np.float64)
        face_cov = face_soft * uv_free
        pm, fa = face_fp.sample(lx, -ly)
        a_face = (fa[:, 0] * face_cov)[:, None]
        col = col * (1.0 - a_face) + (pm * face_cov[:, None])

        # 豆手岛也填粉嫩杏粉（Bibi_Paw 本身为纯色材质，这里填充避免纹理空白）
        d_pl = np.sqrt(((lx + 61.0) / 16.0) ** 2 + ((gy - 42.0) / 16.0) ** 2 + ((gz - 10.0) / 16.0) ** 2)
        d_pr = np.sqrt(((lx - 61.0) / 16.0) ** 2 + ((gy - 42.0) / 16.0) ** 2 + ((gz - 10.0) / 16.0) ** 2)
        paw_m = np.maximum(1.0 - np_smoothstep(0.85, 1.05, d_pl), 1.0 - np_smoothstep(0.85, 1.05, d_pr))[:, None]
        paw_m = np.maximum(paw_m, (1.0 - np_smoothstep(16.0, 22.0, gy))[:, None])
        col_paw = np.array([245.0, 196.0, 178.0])
        col = col * (1.0 - paw_m) + col_paw * paw_m

        rgb[min_y:max_y + 1, min_x:max_x + 1][inside] = col
        covered[min_y:max_y + 1, min_x:max_x + 1][inside] = True

    # 16px 八邻域边距扩张（padding 外扩，不环绕图像边界），确保 mipmap 边缘纯净无白边
    for _ in range(16):
        c_pad = np.pad(covered, 1, mode="constant", constant_values=False)
        r_pad = np.pad(rgb, ((1, 1), (1, 1), (0, 0)), mode="constant", constant_values=0.0)
        sums = np.zeros_like(rgb)
        counts = np.zeros((TEX_SIZE, TEX_SIZE), dtype=np.float64)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            y0 = 1 + dy
            x0 = 1 + dx
            sub_c = c_pad[y0:y0 + TEX_SIZE, x0:x0 + TEX_SIZE]
            sub_rgb = r_pad[y0:y0 + TEX_SIZE, x0:x0 + TEX_SIZE]
            mask_f = sub_c.astype(np.float64)
            sums += sub_rgb * mask_f[:, :, None]
            counts += mask_f
        fill = (~covered) & (counts > 0)
        rgb[fill] = sums[fill] / counts[fill][:, None]
        covered = covered | fill
    rgb[~covered] = np.array([255.0, 250.0, 243.0])
    rgb8 = np.clip(np.round(rgb), 0, 255).astype(np.uint8)
    write_png_rgb8(png_path, rgb8)

    img = bpy.data.images.load(png_path, check_existing=False)
    img.name = "Bibi_Fur_BaseColor"
    img.colorspace_settings.name = "sRGB"
    img.pack()  # 打包进内存数据，glTF 导出内嵌二进制图像
    return img


def vertex_ear_uv(obj):
    """按顶点序号返回耳瓣 (u, w)（优先读 ear_uv_store POINT 属性，兼容 UV_Ear 层）。"""
    me = obj.data
    attr = me.attributes.get("ear_uv_store")
    if attr is not None:
        out = []
        for i in range(len(me.vertices)):
            v = attr.data[i].vector
            out.append((v[0], v[1]))
        return out
    acc = [[0.0, 0.0, 0] for _ in range(len(me.vertices))]
    uv_layer = me.uv_layers["UV_Ear"]
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            u, v = uv_layer.data[li].uv
            acc[vi][0] += u
            acc[vi][1] += v
            acc[vi][2] += 1
    out = []
    for a in acc:
        n = max(1, a[2])
        out.append((a[0] / n, a[1] / n))
    return out


def clean_weights(raw):
    """去极小权重、最多保留 4 骨、归一化到权重和严格为 1。"""
    items = [(k, float(v)) for k, v in raw.items() if v > 0.004]
    items.sort(key=lambda kv: -kv[1])
    items = items[:4]
    total = sum(v for _, v in items)
    if total <= 0.0:
        return {}
    return {k: v / total for k, v in items}


HEAD_WBONES = ["Head", "EarR_01", "EarR_02", "EarL_01", "EarL_02"]
BODY_WBONES = ["Pelvis", "Spine", "Neck", "ShoulderL", "ShoulderR", "LegL", "LegR"]


def graph_smooth(vec_weights, adj, locked, iterations, alpha=0.5, beta=0.0):
    """图拉普拉斯平滑 + 种子约束（beta 拉回种子防止耳瓣峰值被扩散稀释，消除窄岛突变）。"""
    n = len(vec_weights)
    dims = len(vec_weights[0]) if n else 0
    seed = [row[:] for row in vec_weights]
    cur = [row[:] for row in vec_weights]
    nb_w = 1.0 - (1.0 - alpha - beta) - beta  # 邻域总权重 = alpha（保留参数含义）
    self_w = 1.0 - alpha - beta
    for _ in range(iterations):
        nxt = [row[:] for row in cur]
        for i in range(n):
            if locked[i]:
                continue
            nb = adj[i]
            if not nb:
                continue
            acc = [0.0] * dims
            for j in nb:
                rj = cur[j]
                for k in range(dims):
                    acc[k] += rj[k]
            inv = 1.0 / len(nb)
            si = seed[i]
            for k in range(dims):
                nxt[i][k] = self_w * cur[i][k] + alpha * acc[k] * inv + beta * si[k]
            s = sum(nxt[i])
            if s > 0.0:
                nxt[i] = [v / s for v in nxt[i]]
        cur = nxt
    return cur


def build_adjacency(me):
    adj = [[] for _ in range(len(me.vertices))]
    for e in me.edges:
        a, b = e.vertices
        adj[a].append(b)
        adj[b].append(a)
    return adj


def weights_for_part(part_name, obj):
    n = len(obj.data.vertices)
    ear_uvs = vertex_ear_uv(obj) if part_name == "head" else []
    if part_name == "head":
        adj = build_adjacency(obj.data)
        vecs = []
        locked = []
        p0 = Vector((40.0, 72.0, 16.0))
        p2 = Vector((61.0, -4.0, 81.0))
        axis = p2 - p0
        axis_len2 = axis.dot(axis)
        for i in range(n):
            co = obj.data.vertices[i].co
            gx, gy, gz = bl_to_g_local(co)
            lx, ly, lz = gx, gy - 109.0, gz  # 头模局部坐标（头关节原点 (0,109,0)）
            u = ear_uvs[i][0]
            # 右垂耳：纵向参数沿耳根 (40,72,16) -> 耳尖 (61,-4,81)，保证上耳冠归 EarR_01、下耳瓣与耳尖归 EarR_02
            t_ear = clamp01((Vector((lx, ly, lz)) - p0).dot(axis) / axis_len2)
            m_r = smoothstep(0.10, 0.55, u)
            t2_r = smoothstep(0.28, 0.88, t_ear)
            # 左白耳（-X 头顶圆耳）：平滑空间种子
            m_x = smoothstep(-24.0, -44.0, lx)
            m_y = smoothstep(38.0, 52.0, ly)
            m_z = 1.0 - smoothstep(18.0, 34.0, lz)
            m_l = m_x * m_y * m_z
            t2_l = smoothstep(52.0, 86.0, ly)
            w_head = max(0.0, 1.0 - m_r - m_l)
            vecs.append([
                w_head,
                m_r * (1.0 - t2_r), m_r * t2_r,
                m_l * (1.0 - t2_l), m_l * t2_l,
            ])
            # 不锁死任何顶点：避免锁死点与相邻耳权重顶点间形成跨边权重台阶；纯面颊深处由种子拉力维持 100% Head
            locked.append(False)
        # 50 次带种子约束的平滑：alpha=0.58 邻域扩散保证跨边权重连续，beta=0.05 维持耳瓣归属与面颊纯净
        sm = graph_smooth(vecs, adj, locked, iterations=50, alpha=0.58, beta=0.05)
        result = []
        max_sum_err = 0.0
        for row in sm:
            cw = clean_weights({HEAD_WBONES[k]: row[k] for k in range(len(row))})
            max_sum_err = max(max_sum_err, abs(sum(cw.values()) - 1.0))
            result.append(cw)
        return result, max_sum_err

    result = []
    max_sum_err = 0.0
    for i in range(n):
        co = obj.data.vertices[i].co
        gx, gy, gz = bl_to_g_local(co)
        if part_name == "body":
            w_pelvis = 1.0 - smoothstep(26.0, 48.0, gy)
            w_neck = smoothstep(52.0, 72.0, gy)
            w_spine = max(0.0, 1.0 - w_pelvis - w_neck)
            w_shl = 0.30 * smoothstep(-32.0, -52.0, gx) * smoothstep(34.0, 48.0, gy)
            w_shr = 0.30 * smoothstep(32.0, 52.0, gx) * smoothstep(34.0, 48.0, gy)
            w_ll = 0.22 * smoothstep(-16.0, -34.0, gx) * (1.0 - smoothstep(10.0, 22.0, gy))
            w_lr = 0.22 * smoothstep(16.0, 34.0, gx) * (1.0 - smoothstep(10.0, 22.0, gy))
            w = {
                "Pelvis": w_pelvis, "Spine": w_spine, "Neck": w_neck,
                "ShoulderL": w_shl, "ShoulderR": w_shr, "LegL": w_ll, "LegR": w_lr,
            }
        elif part_name == "left_hand":
            w = {"PawL": 1.0}
        elif part_name == "right_hand":
            w = {"PawR": 1.0}
        elif part_name == "left_foot":
            w = {"FootL": 1.0}
        elif part_name == "right_foot":
            w = {"FootR": 1.0}
        else:
            w = {"Tail": 1.0}
        cw = clean_weights(w)
        max_sum_err = max(max_sum_err, abs(sum(cw.values()) - 1.0))
        result.append(cw)
    if part_name == "body":
        adj = build_adjacency(obj.data)
        vecs = [[cw.get(b, 0.0) for b in BODY_WBONES] for cw in result]
        sm = graph_smooth(vecs, adj, [False] * n, iterations=6, alpha=0.4)
        result = []
        for row in sm:
            cw = clean_weights({BODY_WBONES[k]: row[k] for k in range(len(row))})
            max_sum_err = max(max_sum_err, abs(sum(cw.values()) - 1.0))
            result.append(cw)
    return result, max_sum_err


def assign_weights(obj, weights_list):
    # 只为该部件用到的骨骼建组
    used = set()
    for w in weights_list:
        used.update(w.keys())
    groups = {}
    for bname in BONE_NAMES:
        if bname in used:
            groups[bname] = obj.vertex_groups.new(name=bname)
    for i, w in enumerate(weights_list):
        for bname, val in w.items():
            groups[bname].add([i], val, "REPLACE")


def build_armature():
    arm_data = bpy.data.armatures.new("BibiSkeleton")
    arm = bpy.data.objects.new("BibiRig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, h_g, t_g in BONES:
        eb = arm_data.edit_bones.new(name)
        eb.head = g_to_bl(*h_g)
        eb.tail = g_to_bl(*t_g)
        eb.use_connect = False
        eb.use_deform = True
        if parent:
            eb.parent = arm_data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.show_in_front = False
    assert len(arm.data.bones) == 20 and set(arm.data.bones.keys()) == set(BONE_NAMES)
    return arm


def add_sockets(arm):
    bpy.context.view_layer.update()
    sockets = []
    for name, bone_name, pos_g in SOCKETS:
        e = bpy.data.objects.new(name, None)
        e.empty_display_type = "PLAIN_AXES"
        e.empty_display_size = 0.04
        bpy.context.collection.objects.link(e)
        e.parent = arm
        e.parent_type = "BONE"
        e.parent_bone = bone_name
        bpy.context.view_layer.update()
        e.matrix_world = Matrix.Translation(g_to_bl(*pos_g))
        bpy.context.view_layer.update()
        actual = e.matrix_world.translation
        expected = g_to_bl(*pos_g)
        assert (actual - expected).length < 1e-5, f"挂点位置偏差 {name}: {tuple(actual)} != {tuple(expected)}"
        sockets.append(e)
    return sockets


class PoseRig:
    """纯矩阵计算的 FK 绑定姿态器：所有角度以角色骨架静止时的 Blender 骨架空间轴书写。"""

    def __init__(self, arm, foot_bottom_world):
        self.arm = arm
        self.rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
        self.rest_rot = {b.name: self.rest[b.name].to_3x3() for b in arm.data.bones}
        self.rest_rel = {}
        for name in BONE_NAMES:
            p = BONE_PARENT[name]
            self.rest_rel[name] = self.rest[p].inverted() @ self.rest[name] if p else self.rest[name].copy()
        self.ax_x = {b: self.rest_rot[b].inverted() @ Vector((1.0, 0.0, 0.0)) for b in BONE_NAMES}
        self.ax_y = {b: self.rest_rot[b].inverted() @ Vector((0.0, 1.0, 0.0)) for b in BONE_NAMES}
        self.ax_z = {b: self.rest_rot[b].inverted() @ Vector((0.0, 0.0, 1.0)) for b in BONE_NAMES}
        # 脚底最低点相对足骨原点的局部坐标（用于纯矩阵防穿地检查）
        self.foot_rel = {}
        for fb in ("FootL", "FootR"):
            self.foot_rel[fb] = [self.rest[fb].inverted() @ p for p in foot_bottom_world[fb]]

    def local_rot(self, b, pitch=0.0, roll=0.0, yaw=0.0):
        """pitch 绕角色左右轴 X（正=前倾/点头），roll 绕前后轴 Y（正=顶部向 +X 倾），yaw 绕竖轴 Z。"""
        q = Quaternion(self.ax_x[b], pitch) @ Quaternion(self.ax_y[b], roll) @ Quaternion(self.ax_z[b], yaw)
        return q

    def compute_mdes(self, spec, pelvis_z_extra=0.0):
        """按父子顺序计算所有骨骼在骨架空间的目标矩阵 M_des。"""
        mdes = {}
        for b in BONE_NAMES:
            p = BONE_PARENT[b]
            params = spec.get(b, {})
            pitch = params.get("pitch", 0.0)
            roll = params.get("roll", 0.0)
            yaw = params.get("yaw", 0.0)
            off_arm = Vector(params.get("off", (0.0, 0.0, 0.0)))
            if b == "Pelvis" and pelvis_z_extra:
                off_arm = off_arm + Vector((0.0, 0.0, pelvis_z_extra))

            base = (mdes[p] @ self.rest_rel[b]) if p else self.rest[b].copy()
            # 绝对位置目标（如双手持物/招手精确落点）：直接指定骨架空间骨骼头坐标与旋转
            if "abs_head_g" in params:
                hg = params["abs_head_g"]
                pos = g_to_bl(*hg) + Vector(params.get("abs_off_m", (0.0, 0.0, 0.0)))
                rot_m = (self.rest_rot[b] @ self.local_rot(b, pitch, roll, yaw).to_matrix()).to_4x4()
                mdes[b] = Matrix.Translation(pos) @ rot_m
            else:
                rot_local = self.local_rot(b, pitch, roll, yaw).to_matrix().to_4x4()
                base_rot = base.to_3x3()
                t_local = base_rot.inverted() @ off_arm
                mdes[b] = base @ Matrix.Translation(t_local) @ rot_local
        return mdes

    def ground_extra(self, mdes, target_z=0.0005):
        min_z = 1e9
        for fb in ("FootL", "FootR"):
            m = mdes[fb]
            for pr in self.foot_rel[fb]:
                z = (m @ pr).z
                if z < min_z:
                    min_z = z
        return max(0.0, target_z - min_z)

    def apply_and_key(self, mdes, frame):
        for b in BONE_NAMES:
            pb = self.arm.pose.bones[b]
            mb = self._basis_for(b, mdes)
            loc, quat, scale = mb.decompose()
            if quat.w < 0.0:
                quat.negate()
            # 避免相邻帧四元数符号翻转导致插值绕远路
            prev = pb.rotation_quaternion.copy()
            if frame > 0 and prev.dot(quat) < 0.0:
                quat.negate()
            pb.rotation_quaternion = quat
            pb.location = loc
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            pb.keyframe_insert(data_path="location", frame=frame)

    def _basis_for(self, b, mdes):
        p = BONE_PARENT[b]
        c = (mdes[p] @ self.rest_rel[b]) if p else self.rest[b].copy()
        return c.inverted() @ mdes[b]


def pose_spec_for(action, s):
    """s 为 [0,1] 循环相位。所有频率为整数周期，s=0 与 s=1 姿态完全一致。"""
    tau = math.tau
    spec = {}
    # 通用短助手
    def pitch(b, v):
        spec.setdefault(b, {})["pitch"] = spec.get(b, {}).get("pitch", 0.0) + v

    def roll(b, v):
        spec.setdefault(b, {})["roll"] = spec.get(b, {}).get("roll", 0.0) + v

    def yaw(b, v):
        spec.setdefault(b, {})["yaw"] = spec.get(b, {}).get("yaw", 0.0) + v

    def off_g(b, dx, dy, dz):
        """以本地像素单位给出偏移（dx 右，dy 上，dz 前），转 Blender 米制向量。"""
        cur = spec.setdefault(b, {}).get("off", Vector((0.0, 0.0, 0.0)))
        spec[b]["off"] = cur + Vector((dx * S, -dz * S, dy * S))

    def abs_paw(b, gx, gy, gz, pitch_r=0.0, roll_r=0.0, yaw_r=0.0):
        sp = spec.setdefault(b, {})
        sp["abs_head_g"] = (gx, gy, gz)
        sp["pitch"] = pitch_r
        sp["roll"] = roll_r
        sp["yaw"] = yaw_r

    if action == "idle":
        b = math.sin(tau * s)
        off_g("Spine", 0, 1.2 * b, 0)
        pitch("Spine", 0.012 * b)
        pitch("Neck", 0.010 * b)
        pitch("Head", -0.018 * b)
        roll("Head", 0.020 * math.sin(tau * s + 0.5))
        yaw("Head", 0.030 * math.sin(tau * s))
        off_g("ShoulderL", -0.8 * b, 1.5 * b, 0)
        off_g("ShoulderR", 0.8 * b, 1.5 * b, 0)
        pitch("EarR_01", 0.035 * math.sin(tau * s - 0.5))
        roll("EarR_01", 0.040 * math.sin(tau * s))
        pitch("EarR_02", 0.030 * math.sin(tau * s - 0.9))
        roll("EarR_02", 0.025 * math.sin(tau * s - 0.4))
        roll("EarL_02", -0.025 * math.sin(tau * s - 0.6))
        yaw("Tail", 0.16 * math.sin(tau * s))

    elif action in ("walk", "run"):
        run = action == "run"
        w = tau * s
        amp_leg = 0.62 if run else 0.36
        amp_sh = 0.46 if run else 0.26
        lift_h = 10.0 if run else 5.5
        step_l = math.sin(w)
        step_r = -step_l
        # 腿前摆：绕 +X 负角使向下的腿向 -Y（前方）摆 -> pitch 参数取负值表示向前
        pitch("LegL", -amp_leg * step_l)
        pitch("LegR", -amp_leg * step_r)
        lift_l = max(0.0, math.cos(w))
        lift_r = max(0.0, math.cos(w + math.pi))
        off_g("FootL", 0, lift_h * lift_l, 0)
        off_g("FootR", 0, lift_h * lift_r, 0)
        pitch("FootL", -0.22 * step_l + 0.15 * lift_l)
        pitch("FootR", -0.22 * step_r + 0.15 * lift_r)
        # 骨盆与躯干
        off_g("Pelvis", (1.0 if run else 1.3) * math.sin(w), (3.6 if run else 2.4) * math.cos(2 * w), 0)
        roll("Pelvis", (0.05 if run else 0.03) * math.sin(w))
        yaw("Pelvis", -0.05 * math.sin(w))
        pitch("Spine", 0.16 if run else 0.045)
        yaw("Spine", 0.08 * math.sin(w) if run else 0.05 * math.sin(w))
        # 手臂与对侧腿反相摆动
        pitch("ShoulderL", amp_sh * step_l)
        pitch("ShoulderR", amp_sh * step_r)
        off_g("PawL", -2.0 * lift_r, 3.0 * lift_r, 0)
        off_g("PawR", 2.0 * lift_l, 3.0 * lift_l, 0)
        # 头与垂耳错峰跟随（沿用原动的 -0.65/-0.4 相位滞后思路）
        pitch("Neck", -0.03 if run else 0.0)
        pitch("Head", (0.035 if run else 0.02) * math.cos(2 * w))
        pitch("EarR_01", (0.12 if run else 0.07) * math.sin(w - 0.65))
        pitch("EarR_02", (0.10 if run else 0.06) * math.sin(w - 1.05))
        roll("EarR_02", (0.07 if run else 0.04) * math.sin(w - 0.4))
        roll("EarL_02", -(0.06 if run else 0.03) * math.sin(w - 0.6))
        yaw("Tail", 0.22 * math.sin(w))

    elif action == "sit":
        b = math.sin(tau * s)
        off_g("Pelvis", 0, -9.0 + 0.4 * b, 0)
        pitch("Pelvis", -0.06)
        pitch("LegL", -1.05)
        pitch("LegR", -1.05)
        roll("LegL", -0.12)
        roll("LegR", 0.12)
        pitch("FootL", 0.65)
        pitch("FootR", 0.65)
        pitch("Spine", 0.05 + 0.015 * b)
        pitch("Neck", 0.02)
        pitch("Head", 0.03 - 0.015 * b)
        roll("Head", 0.03 * math.sin(tau * s + 0.3))
        # 双手轻放身前膝上
        abs_paw("PawL", -42.0, 42.0 + 0.5 * b, 38.0, pitch_r=0.15, roll_r=0.15, yaw_r=-0.2)
        abs_paw("PawR", 42.0, 42.0 + 0.5 * b, 38.0, pitch_r=0.15, roll_r=-0.15, yaw_r=0.2)
        pitch("ShoulderL", -0.12)
        pitch("ShoulderR", -0.12)
        pitch("EarR_01", 0.04 + 0.02 * b)
        pitch("EarR_02", 0.05 + 0.025 * math.sin(tau * s - 0.5))
        yaw("Tail", 0.12 * math.sin(tau * s))

    elif action == "hold":
        b = math.sin(tau * s)
        off_g("Spine", 0, 0.8 * b, 0)
        pitch("Spine", 0.04)
        pitch("Neck", 0.04)
        pitch("Head", 0.14 + 0.018 * b)  # 低头注视怀中物品
        pitch("ShoulderL", -0.10)
        pitch("ShoulderR", -0.10)
        # 双手对称合抱，掌心略向内
        abs_paw("PawL", -21.0, 47.0 + 0.6 * b, 55.0 + 0.5 * b, pitch_r=0.25, roll_r=0.12, yaw_r=-0.22)
        abs_paw("PawR", 21.0, 47.0 + 0.6 * b, 55.0 + 0.5 * b, pitch_r=0.25, roll_r=-0.12, yaw_r=0.22)
        pitch("EarR_01", 0.03)
        pitch("EarR_02", 0.04 + 0.015 * b)

    elif action == "wave":
        wave = math.sin(tau * 3.0 * s)  # 2.4s 内挥 3 次
        b = math.sin(tau * s)
        pitch("Spine", 0.01 * b)
        roll("Spine", 0.03)
        # 右手举在头侧外方（不遮眼不压耳，掌心左右挥动）
        abs_paw("PawR", 110.0 + 9.0 * wave, 126.0 + 4.0 * math.cos(tau * 3.0 * s), 24.0,
                pitch_r=0.1, roll_r=0.25 * wave - 0.15, yaw_r=-0.25)
        pitch("ShoulderR", -0.25)
        roll("ShoulderR", 0.35)
        off_g("PawL", -1.5 * b, 1.5 * b, 0)
        roll("Head", 0.09 + 0.02 * wave)
        yaw("Head", 0.06)
        roll("EarR_01", 0.03 * wave)
        roll("EarR_02", 0.045 * math.sin(tau * 3.0 * s - 0.6))
        yaw("Tail", 0.24 * math.sin(tau * 3.0 * s))

    elif action == "nod":
        # 1.6s 内两次平滑点头；相位后移保持严格周期
        def nod_pulse(phase_s):
            v = math.sin(tau * 2.0 * phase_s)
            return v * v * v
        n_neck = nod_pulse(s)
        n_head = nod_pulse(s - 0.015)
        pitch("Neck", 0.12 * n_neck)
        pitch("Head", 0.26 * n_head)
        roll("Head", 0.015 * n_head)
        off_g("Spine", 0, -0.8 * max(0.0, n_neck), 2.0 * max(0.0, n_neck))
        pitch("EarR_01", 0.09 * nod_pulse(s - 0.05))
        pitch("EarR_02", 0.11 * nod_pulse(s - 0.085))
        roll("EarL_02", -0.05 * nod_pulse(s - 0.05))

    elif action == "cheer":
        hop = 0.5 - 0.5 * math.cos(tau * 2.0 * s)  # 2 次轻快小跳，落点精确回零
        wave = math.sin(tau * 4.0 * s)
        off_g("Pelvis", 0, 8.0 * hop, 0)
        pitch("Spine", -0.04 + 0.04 * hop)
        pitch("Head", -0.07 + 0.04 * math.sin(tau * 2.0 * s - 0.4))
        roll("Head", 0.06 * math.sin(tau * 2.0 * s))
        abs_paw("PawL", -88.0 - 3.0 * hop, 158.0 + 12.0 * hop, 22.0, pitch_r=-0.1, roll_r=0.25, yaw_r=0.1)
        abs_paw("PawR", 88.0 + 3.0 * hop, 158.0 + 12.0 * hop, 22.0, pitch_r=-0.1, roll_r=-0.25, yaw_r=-0.1)
        pitch("ShoulderL", -0.35)
        pitch("ShoulderR", -0.35)
        roll("EarL_02", -0.10 * math.sin(tau * 2.0 * s - 0.8))
        pitch("EarR_01", 0.08 * math.sin(tau * 2.0 * s - 0.7))
        pitch("EarR_02", 0.12 * math.sin(tau * 2.0 * s - 1.1))
        yaw("Tail", 0.35 * wave)

    elif action == "sleep":
        b = math.sin(tau * s)  # 4s 一次缓慢呼吸
        off_g("Pelvis", 0, -9.0, 0)
        pitch("Pelvis", -0.05)
        pitch("LegL", -0.80)
        pitch("LegR", -0.80)
        pitch("FootL", 0.48)
        pitch("FootR", 0.48)
        pitch("Spine", 0.05 + 0.022 * b)
        pitch("Neck", 0.08 + 0.025 * b)
        pitch("Head", 0.22 + 0.05 * b)
        roll("Head", -0.12)
        yaw("Head", 0.05)
        abs_paw("PawL", -33.0, 30.0 + 0.4 * b, 34.0, pitch_r=0.2, roll_r=0.15, yaw_r=-0.18)
        abs_paw("PawR", 33.0, 30.0 + 0.4 * b, 34.0, pitch_r=0.2, roll_r=-0.15, yaw_r=0.18)
        pitch("EarR_01", 0.06 + 0.015 * b)
        pitch("EarR_02", 0.08 + 0.02 * math.sin(tau * s - 0.4))
        roll("EarL_02", -0.04)
        yaw("Tail", 0.05 * b)
    return spec


def build_animations(arm, foot_bottom_world):
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.render.fps_base = 1.0
    bpy.context.view_layer.objects.active = arm
    arm.animation_data_create()
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"

    pr = PoseRig(arm, foot_bottom_world)
    summary = {}
    for name in ACTIONS:
        n_frames = ACTION_FRAMES[name]
        act = bpy.data.actions.new(name)
        arm.animation_data.action = act
        min_ground_z = 1e9
        for f in range(0, n_frames + 1):
            s = f / float(n_frames)
            spec = pose_spec_for(name, s)
            mdes0 = pr.compute_mdes(spec)
            z_extra = pr.ground_extra(mdes0)
            mdes = pr.compute_mdes(spec, z_extra) if z_extra > 0.0 else mdes0
            # 记录最终脚底最低 Z（验证防穿修正）
            mz = min(min((mdes[fb] @ pr.foot_rel[fb][k]).z for k in range(len(pr.foot_rel[fb]))) for fb in ("FootL", "FootR"))
            min_ground_z = min(min_ground_z, mz)
            pr.apply_and_key(mdes, f)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, act)
        strip.name = name
        summary[name] = {
            "duration_target_s": n_frames / FPS,
            "frames": n_frames + 1,
            "min_sampled_foot_z_m": round(min_ground_z, 7),
        }
    arm.animation_data.action = None
    bpy.context.view_layer.update()
    return summary


def bone_world_aabb(obj, arm):
    """静态静止姿态下的整体包围盒（米制，Godot 轴向 y 向上换算回报告用 Blender Z）。"""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    coords = [ev.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    mn = Vector((min(c.x for c in coords), min(c.y for c in coords), min(c.z for c in coords)))
    mx = Vector((max(c.x for c in coords), max(c.y for c in coords), max(c.z for c in coords)))
    return mn, mx


def main():
    t0 = time.time()
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    here = os.path.dirname(os.path.abspath(__file__))
    repo = os.path.dirname(here)
    parser = argparse.ArgumentParser()
    parser.add_argument("--raw", default=os.path.join(repo, "game", "builds", "art-work", "cast_raw", "Bibi.glb"))
    parser.add_argument("--out", default=os.path.join(repo, "game", "art", "characters", "bibi", "bibi_rig.glb"))
    parser.add_argument("--report", default=os.path.join(repo, "game", "builds", "art-work", "cast_raw", "bibi_rig_build_report.json"))
    parser.add_argument("--tex-png", default="", help="可选 BaseColor PNG 输出路径（默认沿用 cast_raw，避免候选验证覆盖旧产物）")
    args = parser.parse_args(argv)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0

    bpy.ops.import_scene.gltf(filepath=args.raw)
    imported_objs = list(bpy.context.scene.objects)
    mesh_objs = {o.name: o for o in imported_objs if o.type == "MESH"}
    missing = [p for p in PARTS if p not in mesh_objs]
    if missing:
        raise RuntimeError(f"导入素体缺少部件：{missing}；实际对象：{list(mesh_objs.keys())}")

    # 解除原始父级并保持世界变换，然后删除空父节点
    for name in PARTS:
        obj = mesh_objs[name]
        mw = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = mw
    for o in imported_objs:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    mat_fur = make_material("Bibi_Fur", "ffffff")
    mat_paw = make_material("Bibi_Paw", "f5c4b2")  # 粉嫩小爪（暖粉杏色，Roughness 0.88 非塑料感）

    part_stats = {}
    foot_bottom_world = {"FootL": [], "FootR": []}
    max_w_err = 0.0
    for name in PARTS:
        obj = mesh_objs[name]
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        # 先清理原球部件极点退化面，再按比例 Decimate 减面至目标预算
        clean_part_mesh(obj, dissolve=(name != "head"))
        part_stats[name] = decimate_part(obj, DECIMATE_TARGETS[name], name)
        if part_stats[name]["zero_area_faces"] != 0 or part_stats[name]["nonmanifold_edges"] != 0:
            raise RuntimeError(f"减面后网格非闭合或含退化面：{name} {part_stats[name]}")

        # 记录减面后全部脚底静止顶点（用于动作逐帧地面防穿计算）
        if name in ("left_foot", "right_foot"):
            key = "FootL" if name == "left_foot" else "FootR"
            foot_bottom_world[key] = [v.co.copy() for v in obj.data.vertices]

        obj.data.materials.clear()
        obj.data.materials.append(mat_paw if name in ("left_hand", "right_hand", "left_foot", "right_foot") else mat_fur)
        for poly in obj.data.polygons:
            poly.material_index = 0
            poly.use_smooth = True

        wlist, werr = weights_for_part(name, obj)
        max_w_err = max(max_w_err, werr)
        assign_weights(obj, wlist)

    # 合并为减面后的单一蒙皮网格（此时每个部件只有 1 层 UV_Map，join 干净）
    bpy.ops.object.select_all(action="DESELECT")
    for name in PARTS:
        mesh_objs[name].select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs["head"]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = "Bibi"
    joined.data.name = "Bibi_Mesh"
    if [l.name for l in joined.data.uv_layers] != ["UV_Map"]:
        raise RuntimeError(f"减面合并后 UV 层异常：{[l.name for l in joined.data.uv_layers]}")

    # 在单一 UV_Map 上做非重叠图集展开（仅 1 层 UV，不进任何多余 UV 槽，无槽位错乱风险）
    bpy.context.view_layer.objects.active = joined
    joined.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    joined.data.uv_layers.active_index = 0
    sp_kwargs = dict(
        angle_limit=math.radians(66.0),
        margin_method="SCALED",
        rotate_method="AXIS_ALIGNED",
        island_margin=0.006,
        area_weight=0.5,
        correct_aspect=True,
        scale_to_bounds=True,
    )
    sp_props = bpy.ops.uv.smart_project.get_rna_type().properties.keys()
    bpy.ops.uv.smart_project(**{k: v for k, v in sp_kwargs.items() if k in sp_props})
    bpy.ops.object.mode_set(mode="OBJECT")
    joined.data.update()

    # 创建第二层 UV_Ear（导出后对应 Godot UV2）：保存原耳遮罩 u 与弯折权重 w
    me = joined.data
    uv_ear_layer = me.uv_layers.new(name="UV_Ear")
    ear_attr = me.attributes["ear_uv_store"]
    ear_vecs = [tuple(d.vector) for d in ear_attr.data]
    for poly in me.polygons:
        for li in poly.loop_indices:
            u, w = ear_vecs[me.loops[li].vertex_index]
            uv_ear_layer.data[li].uv = (u, w)
    me.uv_layers.active_index = 0
    for i, layer in enumerate(me.uv_layers):
        layer.active_render = (i == 0)
    me.update()
    us_all = [d.uv.x for d in uv_ear_layer.data]
    ws_all = [d.uv.y for d in uv_ear_layer.data]
    if max(us_all) < 0.85 or max(ws_all) < 0.4:
        raise RuntimeError(f"减面后耳瓣 UV 遮罩异常：max_u={max(us_all)} max_w={max(ws_all)}")

    # 生成 512x512 暖杏绘本 BaseColor 贴图并打包进 Bibi_Fur（Roughness 0.88）
    tex_dir = os.path.join(repo, "game", "builds", "art-work", "cast_raw")
    png_path = os.path.abspath(args.tex_png) if args.tex_png else os.path.join(tex_dir, "bibi_fur_basecolor_512.png")
    os.makedirs(os.path.dirname(png_path), exist_ok=True)
    tex_img = generate_fur_basecolor_image(joined, png_path)
    me.attributes.remove(me.attributes["ear_uv_store"])  # 已转存进 UV_Ear，移除临时属性
    if "ear_u_face_mask" in me.attributes:
        me.attributes.remove(me.attributes["ear_u_face_mask"])

    # 更新材质节点：Bibi_Fur 贴 BaseColor 贴图、Roughness 0.88；Bibi_Paw 纯色粉嫩、Roughness 0.88
    mat_fur.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.88
    bsdf_fur = mat_fur.node_tree.nodes.get("Principled BSDF")
    if "Specular IOR Level" in bsdf_fur.inputs:
        bsdf_fur.inputs["Specular IOR Level"].default_value = 0.3
    tex_node = mat_fur.node_tree.nodes.new("ShaderNodeTexImage")
    tex_node.name = "BibiFurBaseColor"
    tex_node.image = tex_img
    tex_node.interpolation = "Linear"
    tex_node.extension = "EXTEND"
    mat_fur.node_tree.links.new(tex_node.outputs["Color"], bsdf_fur.inputs["Base Color"])

    bsdf_paw = mat_paw.node_tree.nodes.get("Principled BSDF")
    bsdf_paw.inputs["Roughness"].default_value = 0.88
    if "Specular IOR Level" in bsdf_paw.inputs:
        bsdf_paw.inputs["Specular IOR Level"].default_value = 0.3

    arm = build_armature()
    # 蒙皮顶点检查：Head 顶点权重应恰好在 Head 或耳骨上，Paw 100% Paw 骨
    parent_map = {b.name: (b.parent.name if b.parent else None) for b in arm.data.bones}
    for bname, want_parent in BONE_PARENT.items():
        if parent_map[bname] != want_parent:
            raise RuntimeError(f"骨骼父子关系错误 {bname}: {parent_map[bname]} != {want_parent}")

    sockets = add_sockets(arm)

    joined.parent = arm
    joined.matrix_parent_inverse = Matrix.Identity(4)
    mod = joined.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    mod.use_deform_preserve_volume = False  # glTF 标准线性蒙皮

    anim_summary = build_animations(arm, foot_bottom_world)

    # 静止姿态整体检查（切换回第 0 帧或清动作后统计绑定静止姿态）
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    mn, mx = bone_world_aabb(joined, arm)
    # 转换回 Godot 米制描述：x 左右，y=z_blender 高度，z=-y_blender
    aabb_min_g = (mn.x, mn.z, -mx.y)
    aabb_max_g = (mx.x, mx.z, -mn.y)
    height_m = aabb_max_g[1] - aabb_min_g[1]
    if abs(aabb_min_g[1] - 0.0) > 0.002 or abs(height_m - 1.011281) > 0.004:
        raise RuntimeError(f"绑定静止包围盒偏离定稿尺度：min={aabb_min_g}, max={aabb_max_g}")
    arm.data.pose_position = "POSE"
    bpy.context.view_layer.update()

    # 场景对象白名单清理：确保只剩 BibiRig 骨架、Bibi 蒙皮网格与 6 个 Attach_* 空节点（绝无 Icosphere 或其他辅助体）
    expected_obj_names = {"BibiRig", "Bibi"} | {s.name for s in sockets}
    for o in list(bpy.context.scene.objects):
        if o.name not in expected_obj_names:
            bpy.data.objects.remove(o, do_unlink=True)
    # 清理未使用网格数据块（如残留 Icosphere mesh data）
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)
    bpy.context.scene.objects.get("BibiRig").hide_render = False
    joined.hide_render = False
    joined.select_set(False)
    assert set(o.name for o in bpy.context.scene.objects) == expected_obj_names, f"场景存在白名单外对象：{[o.name for o in bpy.context.scene.objects]}"

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    export_kwargs = dict(
        filepath=args.out,
        export_format="GLB",
        use_selection=False,
        export_yup=True,
        export_apply=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
        export_frame_range=False,
        export_skins=True,
        export_normals=True,
        export_texcoords=True,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
        export_image_format="AUTO",
        export_def_bones=False,
        export_extras=False,
    )
    # 仅传递当前 Blender 版本 glTF 导出器支持的参数
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    dropped = [k for k in export_kwargs if k not in props]
    export_kwargs = {k: v for k, v in export_kwargs.items() if k in props}
    result = bpy.ops.export_scene.gltf(**export_kwargs)
    if "FINISHED" not in result:
        raise RuntimeError(f"glTF 导出未完成：{result}")

    # 统计总面数与顶点组覆盖
    bm = bmesh.new()
    bm.from_mesh(joined.data)
    total_tris = sum(len(f.verts) - 2 for f in bm.faces)
    bm.free()
    if total_tris > 8000 or total_tris < 5200:
        raise RuntimeError(f"减面后总面数 {total_tris} 超出 [5200, 8000] 区间")

    # 直接解析 GLB 二进制 JSON 块做最终节点、网格、贴图与材质审计
    with open(args.out, "rb") as f:
        raw_bytes = f.read()
    jlen, _ = struct.unpack_from("<II", raw_bytes, 12)
    gltf_json = json.loads(raw_bytes[20:20 + jlen].decode("utf-8"))
    gltf_nodes = gltf_json.get("nodes", [])
    node_names = [n.get("name", "") for n in gltf_nodes]
    mesh_nodes = [n.get("name", "") for n in gltf_nodes if "mesh" in n]
    ico_nodes = [n for n in node_names if "icosphere" in n.lower()]
    images_meta = gltf_json.get("images", [])
    embedded_images = sum(1 for im in images_meta if "bufferView" in im)
    fur_mat_json = next((m for m in gltf_json.get("materials", []) if m.get("name") == "Bibi_Fur"), None)
    fur_pbr = (fur_mat_json or {}).get("pbrMetallicRoughness", {})
    expected_nodes = {"BibiRig", "Bibi"} | set(BONE_NAMES) | {s.name for s in sockets}
    extra_nodes = sorted(set(node_names) - expected_nodes)

    glb_audit = {
        "total_nodes": len(gltf_nodes),
        "expected_node_names_exact": sorted(node_names) == sorted(expected_nodes),
        "extra_nodes": extra_nodes,
        "mesh_count": len(gltf_json.get("meshes", [])),
        "mesh_node_names": mesh_nodes,
        "icosphere_count": len(ico_nodes),
        "images_total": len(images_meta),
        "images_embedded_in_glb": embedded_images,
        "textures_count": len(gltf_json.get("textures", [])),
        "materials_count": len(gltf_json.get("materials", [])),
        "bibi_fur_has_basecolor_texture": "baseColorTexture" in fur_pbr,
        "bibi_fur_roughness": fur_pbr.get("roughnessFactor"),
        "glb_size_bytes": len(raw_bytes),
    }
    if mesh_nodes != ["Bibi"] or ico_nodes or extra_nodes or not glb_audit["expected_node_names_exact"]:
        raise RuntimeError(f"GLB 节点/网格审计失败：{glb_audit}")
    if embedded_images != 1 or not glb_audit["bibi_fur_has_basecolor_texture"]:
        raise RuntimeError(f"GLB 贴图打包审计失败：{glb_audit}")

    report = {
        "status": "ok",
        "elapsed_s": round(time.time() - t0, 3),
        "raw_glb": args.raw,
        "out_glb": args.out,
        "dropped_export_kwargs": dropped,
        "bone_count": len(arm.data.bones),
        "bone_names": [b.name for b in arm.data.bones],
        "bone_parents": parent_map,
        "vertex_group_count": len(joined.vertex_groups),
        "max_weight_sum_error": round(max_w_err, 8),
        "mesh_vertices": len(joined.data.vertices),
        "mesh_triangles": total_tris,
        "mesh_surfaces_material_slots": [m.name for m in joined.data.materials],
        "uv_layers": [l.name for l in joined.data.uv_layers],
        "rest_aabb_godot_m": {
            "min": [round(v, 6) for v in aabb_min_g],
            "max": [round(v, 6) for v in aabb_max_g],
            "size": [round(aabb_max_g[i] - aabb_min_g[i], 6) for i in range(3)],
        },
        "part_topology": part_stats,
        "sockets": [{"node": s.name, "bone": s.parent_bone} for s in sockets],
        "animations": anim_summary,
        "texture_file": png_path,
        "texture_size": [TEX_SIZE, TEX_SIZE],
        "glb_audit": glb_audit,
    }
    os.makedirs(os.path.dirname(os.path.abspath(args.report)), exist_ok=True)
    with open(args.report, "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
    print("BIBI_RIG_REPORT_JSON=" + json.dumps(report, ensure_ascii=False))
    print("BIBI_RIG_EXPORT_OK", args.out, "size_bytes=", os.path.getsize(args.out))


if __name__ == "__main__":
    main()
