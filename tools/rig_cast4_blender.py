#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""四主角（Nobi / Bobo / Banban / Yesbi）全量骨骼化与通用动作库构建（Blender 5.2 后台静音）。

用法（仓库根目录，不开前台窗口、不播放声音）：
  & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" --background --factory-startup -noaudio --python-exit-code 1 --python tools/rig_cast4_blender.py

可选参数（放在 -- 后）：
  --only Nobi,Yesbi      只构建指定角色（用于局部调试；正式交付默认全量四只）
  --report <路径>        汇总 JSON 报告路径（默认 cast_raw/cast4_report.json）
  --preview-dir <路径>   预览图目录（默认 cast_raw/previews）
  --skip-previews        跳过 Cycles 后台预览渲染

规范要点：
  1. Nobi/Bobo 与 Bibi 试点完全同名 20 根兔系骨骼；Banban 同名主干 + 单节尖猫耳
     (EarL_01/EarR_01) + 双节长猫尾 (Tail_01/Tail_02) 共 19 骨；Yesbi 按派单逐一枚举的
     15 个骨骼名全部落地（派单写“12 骨”但括号实际列出 15 个名字，以显式名单为准）。
     四只均含 Attach_Hat/Face/Collar/Back/PropL/PropR 六个挂点。
  2. 单蒙皮网格、单 BaseColor 材质（Roughness=0.88、Metallic=0），各自烘焙并内嵌 512x512
     暖绘本贴图。毛色分界、斑纹、腮红、五官与心形眼罩全部锁定在头/果实本地三维坐标，
     不再随镜头或朝向二次投影，根治侧脸错位与衣领漂移。
  3. 每只在 GLB 内嵌 idle, walk, run, sit, hold, wave, nod, cheer, sleep, talk 十段同名动画。
     全部整数谐波保证首尾闭合；逐帧对整网格蒙皮最低点做防穿修正（1.5mm 余量抗插值下潜）；
     talk 全周期 Head 世界偏转角严格 <= 22 度（目标约 8–12 度）。
  4. 导出后做 GLB 二进制审计、Blender 回读审计（含骨骼、挂点、动作、贴图、静止贴地与动画形变），
     并用 Cycles CPU 后台渲染 3/4、正面、wave 姿态与四只同框比例图。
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
import bpy
import bmesh
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

S_HOME = 1.06 / 211.0
FPS = 60
TEX_SIZE = 512
GROUND_TARGET_Z = 0.0015  # 1.5mm 动画防穿余量（覆盖关键帧间插值曲率与跨引擎 float32 误差，仍 >=0）

SOCKET_NAMES = [
    "Attach_Hat", "Attach_Face", "Attach_Collar",
    "Attach_Back", "Attach_PropL", "Attach_PropR",
]
ACTIONS = ["idle", "walk", "run", "sit", "hold", "wave", "nod", "cheer", "sleep", "talk"]
ACTION_FRAMES = {
    "idle": 192, "walk": 48, "run": 27, "sit": 192, "hold": 144,
    "wave": 144, "nod": 96, "cheer": 96, "sleep": 240, "talk": 144,
}

# 设计像素（角色原画局部单位，已按 ratio 反映在米制换算系数 U=S_HOME*ratio 中）
BODY_BONES = [
    ("Root", None, (0.0, 0.0, 0.0), (0.0, 30.0, 0.0)),
    ("Pelvis", "Root", (0.0, 26.0, 0.0), (0.0, 42.0, 0.0)),
    ("Spine", "Pelvis", (0.0, 42.0, 0.0), (0.0, 64.0, 0.0)),
    ("Neck", "Spine", (0.0, 64.0, 0.0), (0.0, 86.0, 0.0)),
    ("Head", "Neck", (0.0, 109.0, 0.0), (0.0, 175.0, 0.0)),
]
LIMB_BONES = [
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
]
RABBIT_BONES = (
    BODY_BONES[:5]
    + [
        ("EarL_01", "Head", (-32.0, 132.0, 0.0), (-45.0, 166.0, -2.0)),
        ("EarL_02", "EarL_01", (-45.0, 166.0, -2.0), (-47.0, 199.0, -4.0)),
        ("EarR_01", "Head", (32.0, 132.0, 0.0), (45.0, 166.0, -2.0)),
        ("EarR_02", "EarR_01", (45.0, 166.0, -2.0), (47.0, 199.0, -4.0)),
    ]
    + LIMB_BONES
    + [("Tail", "Pelvis", (0.0, 29.0, -38.5), (0.0, 29.0, -56.0))]
)
BANBAN_BONES = (
    BODY_BONES[:5]
    + [
        ("EarL_01", "Head", (-28.0, 132.0, -2.0), (-45.0, 193.0, -2.0)),
        ("EarR_01", "Head", (28.0, 132.0, -2.0), (45.0, 193.0, -2.0)),
    ]
    + LIMB_BONES
    + [
        ("Tail_01", "Pelvis", (2.0, 29.0, -28.0), (52.0, 29.0, -40.0)),
        ("Tail_02", "Tail_01", (52.0, 29.0, -40.0), (108.0, 62.0, -19.0)),
    ]
)
YESBI_BONES = [
    ("Root", None, (0.0, 0.0, 0.0), (0.0, 24.0, 0.0)),
    ("Pelvis", "Root", (0.0, 24.0, 0.0), (0.0, 48.0, 0.0)),
    ("Spine", "Pelvis", (0.0, 48.0, 0.0), (0.0, 102.0, 0.0)),
    ("Head", "Spine", (0.0, 102.0, 0.0), (0.0, 154.0, 0.0)),
    ("Leaf_01", "Head", (-8.0, 145.0, -6.0), (-54.0, 176.0, -6.0)),
    ("Leaf_02", "Head", (-5.0, 145.0, 1.0), (-19.0, 199.0, 1.0)),
    ("Leaf_03", "Head", (-2.0, 145.0, -6.0), (32.0, 187.0, -6.0)),
    ("ArmL", "Spine", (-36.0, 96.0, 6.0), (-52.0, 82.0, 9.0)),
    ("PawL", "ArmL", (-60.0, 78.0, 9.0), (-71.0, 78.0, 9.0)),
    ("ArmR", "Spine", (36.0, 96.0, 6.0), (52.0, 82.0, 9.0)),
    ("PawR", "ArmR", (60.0, 78.0, 9.0), (71.0, 78.0, 9.0)),
    ("LegL", "Pelvis", (-20.0, 28.0, 0.0), (-31.0, 12.0, 0.0)),
    ("FootL", "LegL", (-31.0, 10.8, 0.0), (-31.0, 10.8, 14.0)),
    ("LegR", "Pelvis", (20.0, 28.0, 0.0), (31.0, 12.0, 0.0)),
    ("FootR", "LegR", (31.0, 10.8, 0.0), (31.0, 10.8, 14.0)),
]

HERO_SPECS = {
    "Nobi": {
        "ratio": 1.0, "bones": RABBIT_BONES, "bone_tree": "rabbit_20",
        "parts": ["head", "body", "left_hand", "right_hand", "left_foot", "right_foot", "tail"],
        "decimate": {"head": 3400, "body": 850, "left_hand": 300, "right_hand": 300, "left_foot": 300, "right_foot": 300, "tail": 300},
        "budget": [4500, 7500], "paw_hex": "ceccd1",
        "sockets": [
            ("Attach_Hat", "Head", (0.0, 187.0, -2.0)),
            ("Attach_Face", "Head", (0.0, 109.0, 72.0)),
            ("Attach_Collar", "Neck", (0.0, 39.0, 0.0)),
            ("Attach_Back", "Spine", (0.0, 44.0, -38.0)),
            ("Attach_PropL", "PawL", (-61.0, 42.0, 10.0)),
            ("Attach_PropR", "PawR", (61.0, 42.0, 10.0)),
        ],
    },
    "Bobo": {
        "ratio": 1.0, "bones": RABBIT_BONES, "bone_tree": "rabbit_20",
        "parts": ["head", "body", "left_hand", "right_hand", "left_foot", "right_foot", "tail"],
        "decimate": {"head": 3400, "body": 850, "left_hand": 300, "right_hand": 300, "left_foot": 300, "right_foot": 300, "tail": 300},
        "budget": [4500, 7500], "paw_hex": "c8ab93",
        "sockets": [
            ("Attach_Hat", "Head", (0.0, 187.0, -2.0)),
            ("Attach_Face", "Head", (0.0, 109.0, 72.0)),
            ("Attach_Collar", "Neck", (0.0, 39.0, 0.0)),
            ("Attach_Back", "Spine", (0.0, 44.0, -38.0)),
            ("Attach_PropL", "PawL", (-61.0, 42.0, 10.0)),
            ("Attach_PropR", "PawR", (61.0, 42.0, 10.0)),
        ],
    },
    "Banban": {
        "ratio": 0.75, "bones": BANBAN_BONES, "bone_tree": "cat_19",
        "parts": ["head", "body", "left_hand", "right_hand", "left_foot", "right_foot", "tail"],
        "decimate": {"head": 3400, "body": 850, "left_hand": 300, "right_hand": 300, "left_foot": 300, "right_foot": 300, "tail": 600},
        "budget": [4500, 7500], "paw_hex": "c4c4c3",
        "sockets": [
            ("Attach_Hat", "Head", (0.0, 187.0, -2.0)),
            ("Attach_Face", "Head", (0.0, 109.0, 72.0)),
            ("Attach_Collar", "Neck", (0.0, 39.0, 0.0)),
            ("Attach_Back", "Spine", (0.0, 44.0, -40.0)),
            ("Attach_PropL", "PawL", (-61.0, 42.0, 10.0)),
            ("Attach_PropR", "PawR", (61.0, 42.0, 10.0)),
        ],
    },
    "Yesbi": {
        "ratio": 0.58, "bones": YESBI_BONES, "bone_tree": "carrot_15_enumerated",
        "parts": ["fruit", "greens_0", "greens_1", "greens_2", "left_hand", "right_hand", "left_foot", "right_foot"],
        "decimate": {"fruit": 2300, "greens_0": 320, "greens_1": 320, "greens_2": 320, "left_hand": 170, "right_hand": 170, "left_foot": 170, "right_foot": 170},
        "budget": [3000, 5000], "paw_hex": "613a2b",
        "sockets": [
            ("Attach_Hat", "Head", (0.0, 151.0, 22.0)),
            ("Attach_Face", "Head", (0.0, 96.0, 56.0)),
            ("Attach_Collar", "Spine", (0.0, 56.0, 0.0)),
            ("Attach_Back", "Spine", (0.0, 66.0, -48.0)),
            ("Attach_PropL", "PawL", (-60.0, 78.0, 9.0)),
            ("Attach_PropR", "PawR", (60.0, 78.0, 9.0)),
        ],
    },
}

PART_ID_MAP = {
    "head": 0, "fruit": 0, "body": 1,
    "left_hand": 2, "right_hand": 3, "left_foot": 4, "right_foot": 5, "tail": 6,
    "greens_0": 7, "greens_1": 8, "greens_2": 9,
}


def g_to_bl(gx, gy, gz, u):
    return Vector((gx * u, -gz * u, gy * u))


def bl_to_g(co, u):
    return (co.x / u, co.z / u, -co.y / u)


def clamp01(x):
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def smoothstep(e0, e1, x):
    t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def np_smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def srgb_hex_to_tuple(hex_s):
    return tuple(int(hex_s[i:i + 2], 16) for i in (0, 2, 4))


def srgb_to_linear_arr(c):
    c = np.asarray(c, dtype=np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def make_fur_material(name):
    mat = bpy.data.materials.new(name)
    if mat.node_tree is None:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (1.0, 0.985, 0.96, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = 0.88
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.3
    mat.roughness = 0.88
    mat.metallic = 0.0
    return mat


def clean_part_mesh(obj):
    """预清理：合并极点重合顶点、溶解退化边、删除零面积面并闭合小边界环。"""
    me = obj.data
    for _ in range(2):
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=2e-6)
        bmesh.ops.dissolve_degenerate(bm, dist=2e-6, edges=bm.edges[:])
        bad = [f for f in bm.faces if f.calc_area() < 1e-12]
        if bad:
            bmesh.ops.delete(bm, geom=bad, context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        boundary = [e for e in bm.edges if len(e.link_faces) == 1]
        if boundary:
            bmesh.ops.holes_fill(bm, edges=boundary, sides=0)
        bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
        bm.to_mesh(me)
        bm.free()
    me.update()


def post_decimate_closed(me):
    """减面后清理残余退化面并闭合边界，确保闭合流形纯三角网格。"""
    for _ in range(2):
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.dissolve_degenerate(bm, dist=5e-7, edges=bm.edges[:])
        bad = [f for f in bm.faces if f.calc_area() < 1e-12]
        if bad:
            bmesh.ops.delete(bm, geom=bad, context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        boundary = [e for e in bm.edges if len(e.link_faces) == 1]
        if boundary:
            bmesh.ops.holes_fill(bm, edges=boundary, sides=0)
        bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
        bm.to_mesh(me)
        bm.free()
    me.update()


def decimate_part(obj, target_tris, part_name):
    me = obj.data
    tris_before = sum(len(p.vertices) - 2 for p in me.polygons)
    verts_orig = [v.co.copy() for v in me.vertices]
    polys_orig = [list(p.vertices) for p in me.polygons]
    bvh = BVHTree.FromPolygons(verts_orig, polys_orig)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("Decimate", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = min(1.0, float(target_tris) / max(1, tris_before))
    mod.use_collapse_triangulate = True
    mod.delimit = set()
    bpy.ops.object.modifier_apply(modifier=mod.name)

    me = obj.data
    post_decimate_closed(me)

    if part_name in ("left_foot", "right_foot"):
        min_z = min(v.co.z for v in me.vertices)
        for v in me.vertices:
            v.co.z -= min_z
        me.update()

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if hasattr(bpy.ops.mesh, "customdata_custom_splitnormals_clear"):
        try:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        except RuntimeError:
            pass
    if hasattr(me, "shade_smooth"):
        me.shade_smooth()
    for p in me.polygons:
        p.use_smooth = True
    me.update()

    while len(me.uv_layers) > 0:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UV_Map")
    me.uv_layers.active_index = 0

    attr = me.attributes.get("part_id_store")
    if attr is not None:
        me.attributes.remove(attr)
    attr = me.attributes.new(name="part_id_store", type="INT", domain="POINT")
    pid = PART_ID_MAP[part_name]
    attr.data.foreach_set("value", [pid] * len(me.vertices))
    me.update()

    bm2 = bmesh.new()
    bm2.from_mesh(me)
    tris_after = sum(len(f.verts) - 2 for f in bm2.faces)
    zero_area = sum(1 for f in bm2.faces if f.calc_area() < 1e-12)
    boundary_edges = sum(1 for e in bm2.edges if len(e.link_faces) == 1)
    nonmanifold_edges = sum(1 for e in bm2.edges if len(e.link_faces) > 2)
    bm2.free()

    devs = []
    step = max(1, len(me.vertices) // 400)
    for i in range(0, len(me.vertices), step):
        res = bvh.find_nearest(me.vertices[i].co)
        if res[0] is not None:
            devs.append(res[3])
    return {
        "target_tris": target_tris,
        "tris_before": tris_before,
        "verts_after": len(me.vertices),
        "tris_after": tris_after,
        "zero_area_faces": zero_area,
        "boundary_edges": boundary_edges,
        "nonmanifold_edges": nonmanifold_edges,
        "max_dev_to_orig_surface_m": round(max(devs) if devs else 0.0, 6),
        "mean_dev_to_orig_surface_m": round(float(np.mean(devs)) if devs else 0.0, 6),
    }


# ---------------------------------------------------------------------------
# 五官矢量层（在 (u,v) 画稿坐标绘制，u=右、v=下；映射到局部 3D 为 x=u, y=-v）
# ---------------------------------------------------------------------------

MOUTH_LOCAL = [-13, 0, -12, 5, -4, 6, 0, 1, 3, 6, 11, 6, 13, 0]
WHITE_CAP = [-18, -3, -18, -12, -8, -18, 0, -18, 10, -18, 18, -11, 18, -3, 18, 2, -18, 1, -18, -3]
LASH_UP = [0, -18, 0, -23, 0, -27, 0, -31]
HEART_LOCAL = [
    0, -6, -12, -21, -33, -12, -26, 5,
    -22, 15, -9, 24, 0, 28, 10, 23, 27, 12,
    26, -2, 25, -17, 7, -17, 0, -6,
]
INK_RGB = np.array([23.0, 18.0, 23.0])
MOUTH_RGB = np.array([172.0, 57.0, 56.0])
YESBI_MOUTH_RGB = np.array([198.0, 12.0, 14.0])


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


def offset_pts(pts, cx, cy, scale=1.0):
    out = pts.copy() * scale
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
        """双线性采样预乘颜色与 alpha，u/v 为数组。返回 (pm_rgb, alpha)。"""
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


def draw_smile_mouth(fp, cx, cy, scale=1.0, col=MOUTH_RGB, width=4.6):
    local = bez_curve(MOUTH_LOCAL)
    pts = offset_pts(local, cx, cy, scale)
    fp.stroke(pts, max(3.5, width * scale), col)


def draw_open_eye(fp, cx, cy, iris_rgb, with_lash=False):
    if with_lash:
        fp.stroke(offset_pts(bez_curve(LASH_UP), cx, cy), 4.1, INK_RGB)
    fp.ellipse(cx, cy, 23.7, 22.3, INK_RGB)
    fp.poly_fill(offset_pts(bez_curve(WHITE_CAP), cx, cy), (255.0, 253.0, 248.0))
    fp.ellipse(cx, cy + 10.0, 11.7, 7.1, iris_rgb)


def draw_blush(fp, cx, cy, scale=1.0, col=(255.0, 148.0, 166.0), line_col=(234.0, 104.0, 122.0)):
    fp.ellipse(cx, cy, 15.5 * scale, 10.0 * scale, col, 0.48)
    for off in (-5.0, 0.0, 5.0):
        x = cx + off * scale
        pts = np.array([[x - 0.5 * scale, cy - 6.5 * scale], [x + 0.5 * scale, cy + 6.5 * scale]])
        fp.stroke(pts, 2.6 * scale, line_col, 0.78)


def build_face_painter(hero):
    fp = FacePainter()
    if hero in ("Nobi", "Bobo", "Banban"):
        for side in (-1, 1):
            draw_blush(fp, side * 72.0, 23.0)
        if hero == "Nobi":
            draw_open_eye(fp, -39.0, 5.0, (255.0, 227.0, 155.0), with_lash=True)
            draw_open_eye(fp, 39.0, 5.0, (255.0, 227.0, 155.0), with_lash=True)
        elif hero == "Bobo":
            fp.ellipse(-39.0, 5.0, 6.0, 6.0, INK_RGB)
            fp.ellipse(39.0, 5.0, 6.0, 6.0, INK_RGB)
        elif hero == "Banban":
            draw_open_eye(fp, -35.0, 6.0, (180.0, 217.0, 109.0), with_lash=False)
        if hero in ("Nobi", "Bobo"):
            fp.stroke(np.array([[0.0, -60.0], [0.0, -36.0]]), 4.1, INK_RGB)
        if hero == "Banban":
            heart = offset_pts(bez_curve(HEART_LOCAL), 35.0, 0.0)
            fp.poly_fill(heart, INK_RGB)
            fp.stroke(heart, 2.7, INK_RGB, close=True)
        draw_smile_mouth(fp, 0.0, 24.0, 1.0, MOUTH_RGB, 4.6)
    else:
        # Yesbi 果实本地画稿：普通表情整体上移 9px（ink.gd draw_set_transform(0,-9)）
        for side in (-1, 1):
            cx = side * 50.0
            cy = 14.0
            fp.ellipse(cx, cy, 12.5, 8.0, (241.0, 99.0, 47.0), 0.28)
            for off in (-4.2, 0.0, 4.2):
                x = cx + off
                fp.stroke(np.array([[x, cy - 5.5], [x, cy + 5.5]]), 2.3, (236.0, 92.0, 42.0), 0.78)
        fp.ellipse(-26.0, 1.0, 6.5, 6.5, INK_RGB)
        fp.ellipse(26.0, 1.0, 6.5, 6.5, INK_RGB)
        draw_smile_mouth(fp, 0.0, 20.0, 0.68, YESBI_MOUTH_RGB, 4.6)
    return fp


def write_png_rgb8(path, rgb_uint8):
    h, w, _ = rgb_uint8.shape
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(rgb_uint8[y].tobytes())

    def chunk(tag, data_b):
        return struct.pack(">I", len(data_b)) + tag + data_b + struct.pack(">I", zlib.crc32(tag + data_b) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def generate_basecolor_image(hero, spec, mesh_obj, u_scale, png_path):
    """按 UV_Map 图集栅格化 512 BaseColor：毛色分界/眼斑/斜带用精确 3D 局部坐标，五官用锁定图层。"""
    me = mesh_obj.data
    uv_layer = me.uv_layers["UV_Map"]
    part_attr = me.attributes["part_id_store"]
    part_ids = np.array([d.value for d in part_attr.data], dtype=np.int32)

    nv = len(me.vertices)
    cos_bl = np.zeros((nv, 3), dtype=np.float64)
    norms_bl = np.zeros((nv, 3), dtype=np.float64)
    for i, v in enumerate(me.vertices):
        cos_bl[i] = (v.co.x, v.co.y, v.co.z)
        norms_bl[i] = (v.normal.x, v.normal.y, v.normal.z)
    # 转为设计像素 (gx,gy,gz) 与 Godot 轴向法线（z 向前）
    gx = cos_bl[:, 0] / u_scale
    gy = cos_bl[:, 2] / u_scale
    gz = -cos_bl[:, 1] / u_scale
    n_front_g = -norms_bl[:, 1]

    uv_px = np.zeros((len(me.loops), 2), dtype=np.float64)
    for li, d in enumerate(uv_layer.data):
        uv_px[li] = (d.uv.x * (TEX_SIZE - 1), (1.0 - d.uv.y) * (TEX_SIZE - 1))

    fp = build_face_painter(hero)
    paw_rgb = np.array(srgb_hex_to_tuple(spec["paw_hex"]), dtype=np.float64)
    white_fur = np.array([255.0, 251.0, 245.0])

    leaf_info = {}
    for b in spec["bones"]:
        if b[0].startswith("Leaf_"):
            h = np.array(b[2], dtype=np.float64)
            t = np.array(b[3], dtype=np.float64)
            dvec = t - h
            length = float(np.linalg.norm(dvec))
            axis = dvec / length
            perp = np.array([-axis[1], axis[0], 0.0])
            perp /= max(1e-9, np.linalg.norm(perp))
            leaf_info[b[0]] = (h, axis, length, perp)

    rgb = np.zeros((TEX_SIZE, TEX_SIZE, 3), dtype=np.float64)
    covered = np.zeros((TEX_SIZE, TEX_SIZE), dtype=bool)

    for poly in me.polygons:
        lis = list(poly.loop_indices)
        if len(lis) < 3:
            continue
        vis = [me.loops[li].vertex_index for li in lis]
        pids = part_ids[vis]
        pid = int(np.bincount(pids).argmax())

        l0, l1, l2 = uv_px[lis[0]], uv_px[lis[1]], uv_px[lis[2]]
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
        px, py = xx.astype(np.float64), yy.astype(np.float64)
        w0 = ((l1[1] - l2[1]) * (px - l2[0]) + (l2[0] - l1[0]) * (py - l2[1])) / den
        w1 = ((l2[1] - l0[1]) * (px - l2[0]) + (l0[0] - l2[0]) * (py - l2[1])) / den
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not np.any(inside):
            continue
        w0i, w1i, w2i = w0[inside], w1[inside], w2[inside]
        vx, vy, vz = gx[vis], gy[vis], gz[vis]
        x = w0i * vx[0] + w1i * vx[1] + w2i * vx[2]
        y = w0i * vy[0] + w1i * vy[1] + w2i * vy[2]
        z = w0i * vz[0] + w1i * vz[1] + w2i * vz[2]
        nf = w0i * n_front_g[vis[0]] + w1i * n_front_g[vis[1]] + w2i * n_front_g[vis[2]]
        front_mask = np_smoothstep(0.12, 0.38, nf)
        n_cnt = len(w0i)
        col = np.tile(white_fur, (n_cnt, 1))

        if pid == 0 and hero in ("Nobi", "Bobo", "Banban"):
            ly = y - 109.0
            ly_x = x
            if hero == "Nobi":
                hairline = 13.0 * np.exp(-np.power(np.abs(ly_x) * 0.052, 1.73)) - 2.0 + 0.00048 * ly_x * ly_x
                hairline = hairline - (1.0 - np_smoothstep(-28.0, 28.0, z)) * 9.0
                a_grey = np_smoothstep(hairline - 1.2, hairline + 1.2, ly)[:, None]
                col = col * (1.0 - a_grey) + np.array([222.0, 221.0, 225.0]) * a_grey
            elif hero == "Bobo":
                lobe = 1.0 - np.sqrt(((ly_x - 66.0) / 66.0) ** 2 + ((ly - 42.0) / 49.0) ** 2)
                lobe = 48.0 * np.maximum(lobe, np.minimum((ly_x - 1.0) / 66.0, (ly - 42.0) / 49.0))
                spot = 20.5 - np.sqrt((ly_x + 39.0) ** 2 + (ly + 5.0) ** 2)
                patch = np.maximum(lobe, np.where(z > -1.0, spot * np_smoothstep(-1.5, 1.5, z), -10.0))
                a_br = np_smoothstep(-0.8, 0.8, patch)[:, None]
                col = col * (1.0 - a_br) + np.array([205.0, 175.0, 152.0]) * a_br
            else:
                split = 6.0 - 0.067 * ly
                a_grey = (1.0 - np_smoothstep(split - 0.9, split + 0.9, ly_x))[:, None]
                col = col * (1.0 - a_grey) + np.array([197.0, 196.0, 198.0]) * a_grey

            # 预乘五官层按局部画稿 u=x, v=-(y-109) 采样，仅贴于前半球
            u = x
            v = -(y - 109.0)
            pm, fa = fp.sample(u, v)
            a_face = (fa[:, 0] * front_mask)[:, None]
            pm_front = pm * (front_mask[:, None])
            col = col * (1.0 - a_face) + pm_front

            if hero == "Banban":
                # 3D 斜向黑色绑带环绕头侧，心形已在五官层覆于其上
                band_y = -0.396 * x + 0.212 * z + 6.0 * np_smoothstep(0.0, 50.0, -x)
                a_band = (1.0 - np_smoothstep(2.1, 3.1, np.abs(ly - band_y)))[:, None] * 0.96
                col = col * (1.0 - a_band) + np.array([18.0, 13.0, 18.0]) * a_band
        elif pid == 1:
            # 身体奶白，下腹与颈部轻暖阴影（原 feature==2 tint）
            shade = 0.035 * np_smoothstep(-25.0, 20.0, y - 39.0) + 0.04 * np_smoothstep(12.0, 45.0, y - 39.0)
            col = white_fur[None, :] * (1.0 - shade[:, None]) + np.array([238.0, 230.0, 224.0])[None, :] * shade[:, None]
        elif pid in (2, 3, 4, 5):
            col = np.tile(paw_rgb, (n_cnt, 1))
            # 豆豆手/脚轻微柔和高光层次，非塑料感
            warm = np.array([min(255.0, c + 8.0) for c in paw_rgb])[None, :]
            hi = (0.22 * np.clip(front_mask, 0.0, 1.0))[:, None]
            col = col * (1.0 - hi) + warm * hi
        elif pid == 6:
            if hero == "Banban":
                col = np.tile(paw_rgb, (n_cnt, 1))
            else:
                col = white_fur[None, :].copy()
        elif pid == 0 and hero == "Yesbi":
            fy_local = y - 102.0
            golden = np_smoothstep(-76.0, 60.0, fy_local)[:, None]
            c_bot = np.array([252.0, 151.0, 64.0])
            c_top = np.array([255.0, 193.0, 99.0])
            col = c_bot[None, :] * (1.0 - golden) + c_top[None, :] * golden
            u = x
            v = -(y - 102.0)
            pm, fa = fp.sample(u, v)
            a_face = (fa[:, 0] * front_mask)[:, None]
            pm_front = pm * front_mask[:, None]
            col = col * (1.0 - a_face) + pm_front
        elif pid in (7, 8, 9):
            lname = f"Leaf_0{pid - 6}"
            h, axis, length, perp = leaf_info[lname]
            rel_x, rel_y, rel_z = x - h[0], y - h[1], z - h[2]
            along = rel_x * axis[0] + rel_y * axis[1] + rel_z * axis[2]
            side_p = rel_x * perp[0] + rel_y * perp[1] + rel_z * perp[2]
            base_c = {7: np.array([109.0, 181.0, 54.0]), 8: np.array([128.0, 197.0, 68.0]), 9: np.array([115.0, 184.0, 60.0])}[pid]
            tip_c = np.array([142.0, 206.0, 76.0])
            t_grad = np_smoothstep(0.0, length, along)[:, None] * 0.35
            col = base_c[None, :] * (1.0 - t_grad) + tip_c[None, :] * t_grad
            # 中央短叶脉与两条小叶脉（前后均可辨，正面更清晰）
            vein_main = (1.0 - np_smoothstep(1.5, 2.9, np.abs(side_p))) * np_smoothstep(5.0, 10.0, along) * (1.0 - np_smoothstep(length * 0.78, length * 0.88, along))
            vein_branch = np.zeros_like(vein_main)
            for a0, sgn in ((15.0, -1.0), (15.0, 1.0), (26.0, -1.0), (26.0, 1.0)):
                target_side = sgn * (along - a0) * 0.62
                active = (along >= a0) & (along <= a0 + 11.0) & (np.abs(side_p) > 1.2)
                b_alpha = (1.0 - np_smoothstep(1.0, 2.2, np.abs(side_p - target_side))) * active
                vein_branch = np.maximum(vein_branch, b_alpha)
            v_alpha = np.maximum(vein_main, vein_branch * 0.82)[:, None]
            col = col * (1.0 - v_alpha) + np.array([47.0, 111.0, 29.0])[None, :] * v_alpha

        rgb[min_y:max_y + 1, min_x:max_x + 1][inside] = np.clip(col, 0.0, 255.0)
        covered[min_y:max_y + 1, min_x:max_x + 1][inside] = True

    # 12px 颜色外扩，防 mipmap 边缘串色/黑边
    for _ in range(12):
        c_pad = np.pad(covered, 1, mode="constant", constant_values=False)
        r_pad = np.pad(rgb, ((1, 1), (1, 1), (0, 0)), mode="constant", constant_values=0.0)
        sums = np.zeros_like(rgb)
        counts = np.zeros((TEX_SIZE, TEX_SIZE), dtype=np.float64)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            y0, x0 = 1 + dy, 1 + dx
            sub_c = c_pad[y0:y0 + TEX_SIZE, x0:x0 + TEX_SIZE]
            sub_rgb = r_pad[y0:y0 + TEX_SIZE, x0:x0 + TEX_SIZE]
            mf = sub_c.astype(np.float64)
            sums += sub_rgb * mf[:, :, None]
            counts += mf
        fill = (~covered) & (counts > 0)
        rgb[fill] = sums[fill] / counts[fill][:, None]
        covered = covered | fill
    rgb[~covered] = white_fur
    rgb8 = np.clip(np.round(rgb), 0, 255).astype(np.uint8)
    write_png_rgb8(png_path, rgb8)

    img = bpy.data.images.load(png_path, check_existing=False)
    img.name = f"{hero}_Fur_BaseColor"
    img.colorspace_settings.name = "sRGB"
    img.pack()
    return img, rgb8


def sample_baked_texture_at_point(me, rgb8, pos_design, u_scale):
    """从角色正前方向 -Z 发射线命中前表面，重心插值 UV0 后读取该三维位置烘焙的贴图颜色。"""
    gx, gy, _ = pos_design
    origin_bl = Vector((gx * u_scale, -400.0 * u_scale, gy * u_scale))
    verts = [v.co.copy() for v in me.vertices]
    polys = [list(p.vertices) for p in me.polygons]
    bvh = BVHTree.FromPolygons(verts, polys)
    co, _, fidx, ray_dist = bvh.ray_cast(origin_bl, Vector((0.0, 1.0, 0.0)), 800.0 * u_scale)
    if co is None:
        co, _, fidx, _ = bvh.find_nearest(g_to_bl(*pos_design, u_scale))
    poly = me.polygons[fidx]
    lis = list(poly.loop_indices)
    vis = [me.loops[li].vertex_index for li in lis]
    uv_l = [me.uv_layers["UV_Map"].data[li].uv.copy() for li in lis]
    p0, p1, p2 = [me.vertices[vi].co for vi in vis[:3]]
    rel = co - p0
    bary = None
    v1, v2 = p1 - p0, p2 - p0
    denom = v1.dot(v1) * v2.dot(v2) - v1.dot(v2) ** 2
    if abs(denom) > 1e-20:
        rv1, rv2 = rel.dot(v1), rel.dot(v2)
        u_b = (rv1 * v2.dot(v2) - rv2 * v1.dot(v2)) / denom
        v_b = (rv2 * v1.dot(v1) - rv1 * v1.dot(v2)) / denom
        b0 = max(0.0, 1.0 - u_b - v_b)
        b1, b2 = max(0.0, u_b), max(0.0, v_b)
        bsum = b0 + b1 + b2
        bary = (b0 / bsum, b1 / bsum, b2 / bsum)
    if bary is None:
        bary = (1 / 3.0, 1 / 3.0, 1 / 3.0)
    uv = uv_l[0] * bary[0] + uv_l[1] * bary[1] + uv_l[2] * bary[2]
    tx = min(TEX_SIZE - 1, max(0, int(round(uv.x * (TEX_SIZE - 1)))))
    ty = min(TEX_SIZE - 1, max(0, int(round((1.0 - uv.y) * (TEX_SIZE - 1)))))
    hit_g = (co.x / u_scale, co.z / u_scale, -co.y / u_scale)
    return {
        "rgb": [int(v) for v in rgb8[ty, tx]],
        "surface_point_design_px": [round(c, 2) for c in hit_g],
        "ray_distance_m": round(float(ray_dist), 6) if ray_dist is not None else None,
        "uv": [round(float(uv.x), 4), round(float(uv.y), 4)],
    }


# ---------------------------------------------------------------------------
# 蒙皮权重
# ---------------------------------------------------------------------------

def clean_weights(raw):
    items = [(k, float(v)) for k, v in raw.items() if v > 0.004]
    items.sort(key=lambda kv: -kv[1])
    items = items[:4]
    total = sum(v for _, v in items)
    if total <= 0.0:
        return {"Pelvis": 1.0}
    return {k: v / total for k, v in items}


def graph_smooth(vec_weights, adj, iterations, alpha=0.5, beta=0.05):
    n = len(vec_weights)
    dims = len(vec_weights[0]) if n else 0
    seed = [row[:] for row in vec_weights]
    cur = [row[:] for row in vec_weights]
    self_w = 1.0 - alpha - beta
    for _ in range(iterations):
        nxt = [row[:] for row in cur]
        for i in range(n):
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


def project_polyline_s(px, py, pz, line_pts):
    best_d = 1e20
    best_s = 0.0
    seg_lens = []
    total = 0.0
    for i in range(len(line_pts) - 1):
        a = np.array(line_pts[i], dtype=np.float64)
        b = np.array(line_pts[i + 1], dtype=np.float64)
        l = float(np.linalg.norm(b - a))
        seg_lens.append(l)
        total += l
    acc = 0.0
    p = np.array([px, py, pz], dtype=np.float64)
    for i in range(len(line_pts) - 1):
        a = np.array(line_pts[i], dtype=np.float64)
        b = np.array(line_pts[i + 1], dtype=np.float64)
        ab = b - a
        l2 = float(ab @ ab)
        t = clamp01(float((p - a) @ ab) / max(1e-12, l2))
        q = a + t * ab
        d = float(np.sum((p - q) ** 2))
        if d < best_d:
            best_d = d
            best_s = (acc + t * seg_lens[i]) / max(1e-9, total)
        acc += seg_lens[i]
    return best_s


def weights_for_part(hero, part_name, obj, u_scale, bone_specs):
    n = len(obj.data.vertices)
    bone_names = {b[0] for b in bone_specs}
    result = []

    if part_name == "head":
        if hero in ("Nobi", "Bobo"):
            wnames = ["Head", "EarL_01", "EarL_02", "EarR_01", "EarR_02"]
            vecs = []
            for v in obj.data.vertices:
                gx, gy, gz = bl_to_g(v.co, u_scale)
                lx, ly = gx, gy - 109.0
                m_l = smoothstep(-13.0, -30.0, lx) * smoothstep(24.0, 48.0, ly)
                m_r = smoothstep(13.0, 30.0, lx) * smoothstep(24.0, 48.0, ly)
                t_l = smoothstep(154.0, 184.0, gy)
                t_r = t_l
                w_h = max(0.0, 1.0 - m_l - m_r)
                vecs.append([w_h, m_l * (1 - t_l), m_l * t_l, m_r * (1 - t_r), m_r * t_r])
            sm = graph_smooth(vecs, build_adjacency(obj.data), 36, alpha=0.56, beta=0.05)
            for row in sm:
                result.append(clean_weights({wnames[k]: row[k] for k in range(len(wnames))}))
            return result
        else:  # Banban 单节尖猫耳
            wnames = ["Head", "EarL_01", "EarR_01"]
            vecs = []
            for v in obj.data.vertices:
                gx, gy, _ = bl_to_g(v.co, u_scale)
                lx, ly = gx, gy - 109.0
                m_l = smoothstep(-14.0, -32.0, lx) * smoothstep(26.0, 52.0, ly)
                m_r = smoothstep(14.0, 32.0, lx) * smoothstep(26.0, 52.0, ly)
                w_h = max(0.0, 1.0 - m_l - m_r)
                vecs.append([w_h, m_l, m_r])
            sm = graph_smooth(vecs, build_adjacency(obj.data), 24, alpha=0.5, beta=0.05)
            for row in sm:
                result.append(clean_weights({wnames[k]: row[k] for k in range(len(wnames))}))
            return result

    for v in obj.data.vertices:
        gx, gy, gz = bl_to_g(v.co, u_scale)
        if part_name == "body":
            w_pelvis = 1.0 - smoothstep(26.0, 48.0, gy)
            w_neck = smoothstep(52.0, 72.0, gy)
            w_spine = max(0.0, 1.0 - w_pelvis - w_neck)
            w_shl = 0.30 * smoothstep(-32.0, -52.0, gx) * smoothstep(34.0, 48.0, gy)
            w_shr = 0.30 * smoothstep(32.0, 52.0, gx) * smoothstep(34.0, 48.0, gy)
            w_ll = 0.22 * smoothstep(-16.0, -34.0, gx) * (1.0 - smoothstep(10.0, 22.0, gy))
            w_lr = 0.22 * smoothstep(16.0, 34.0, gx) * (1.0 - smoothstep(10.0, 22.0, gy))
            w = {"Pelvis": w_pelvis, "Spine": w_spine, "Neck": w_neck,
                 "ShoulderL": w_shl, "ShoulderR": w_shr, "LegL": w_ll, "LegR": w_lr}
        elif part_name == "fruit":
            w_pelvis = 1.0 - smoothstep(22.0, 52.0, gy)
            w_head = smoothstep(70.0, 102.0, gy)
            w_spine = max(0.0, 1.0 - w_pelvis - w_head)
            w = {"Pelvis": w_pelvis, "Spine": w_spine, "Head": w_head}
        elif part_name.startswith("greens_"):
            idx = int(part_name.split("_")[1])
            binfo = next(b for b in bone_specs if b[0] == f"Leaf_0{idx + 1}")
            h = np.array(binfo[2], dtype=np.float64)
            t = np.array(binfo[3], dtype=np.float64)
            ab = t - h
            p = np.array([gx, gy, gz]) - h
            tp = clamp01(float(p @ ab) / float(ab @ ab))
            wl = smoothstep(0.06, 0.72, tp)
            w = {"Head": 1.0 - wl, binfo[0]: wl}
        elif part_name == "left_hand":
            w = {"PawL": 1.0}
        elif part_name == "right_hand":
            w = {"PawR": 1.0}
        elif part_name == "left_foot":
            w = {"FootL": 1.0}
        elif part_name == "right_foot":
            w = {"FootR": 1.0}
        elif part_name == "tail":
            if hero == "Banban":
                s_par = project_polyline_s(gx, gy, gz, [(2.0, 29.0, -28.0), (52.0, 29.0, -40.0), (108.0, 62.0, -19.0)])
                w2 = smoothstep(0.34, 0.66, s_par)
                w = {"Tail_01": 1.0 - w2, "Tail_02": w2}
            else:
                w = {"Tail": 1.0}
        else:
            w = {"Pelvis": 1.0}
        result.append(clean_weights({k: v for k, v in w.items() if k in bone_names}))

    if part_name in ("body", "fruit", "tail") or part_name.startswith("greens_"):
        wnames = sorted({wname for wdict in result for wname in wdict.keys()})
        vecs = [[wdict.get(bn, 0.0) for bn in wnames] for wdict in result]
        iters = 6 if part_name != "tail" else 8
        sm = graph_smooth(vecs, build_adjacency(obj.data), iters, alpha=0.38, beta=0.0)
        result = [clean_weights({wnames[k]: row[k] for k in range(len(wnames)) if row[k] > 0.0}) for row in sm]
    return result


def assign_weights(obj, weights_list, bone_order):
    used = set()
    for w in weights_list:
        used.update(w.keys())
    groups = {}
    for bname in bone_order:
        if bname in used:
            groups[bname] = obj.vertex_groups.new(name=bname)
    for i, w in enumerate(weights_list):
        for bname, val in w.items():
            groups[bname].add([i], val, "REPLACE")


def build_armature(spec, hero):
    arm_data = bpy.data.armatures.new(f"{hero}Skeleton")
    arm = bpy.data.objects.new(f"{hero}Rig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    u = S_HOME * spec["ratio"]
    for name, parent, h_g, t_g in spec["bones"]:
        eb = arm_data.edit_bones.new(name)
        eb.head = g_to_bl(*h_g, u)
        eb.tail = g_to_bl(*t_g, u)
        eb.use_connect = False
        eb.use_deform = True
        if parent:
            eb.parent = arm_data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.show_in_front = False
    bone_names = [b[0] for b in spec["bones"]]
    assert len(arm.data.bones) == len(bone_names) and set(arm.data.bones.keys()) == set(bone_names)
    return arm


def add_sockets(arm, spec):
    bpy.context.view_layer.update()
    u = S_HOME * spec["ratio"]
    sockets = []
    for name, bone_name, pos_g in spec["sockets"]:
        e = bpy.data.objects.new(name, None)
        e.empty_display_type = "PLAIN_AXES"
        e.empty_display_size = 0.035
        bpy.context.collection.objects.link(e)
        e.parent = arm
        e.parent_type = "BONE"
        e.parent_bone = bone_name
        bpy.context.view_layer.update()
        e.matrix_world = Matrix.Translation(g_to_bl(*pos_g, u))
        bpy.context.view_layer.update()
        actual = e.matrix_world.translation
        expected = g_to_bl(*pos_g, u)
        assert (actual - expected).length < 1e-5, f"挂点位置偏差 {name}: {tuple(actual)} != {tuple(expected)}"
        sockets.append(e)
    return sockets


# ---------------------------------------------------------------------------
# FK 姿态器与 10 段动画
# ---------------------------------------------------------------------------

class PoseRig:
    def __init__(self, arm, spec, foot_bottom_bl, weights_list):
        self.arm = arm
        self.spec = spec
        self.u = S_HOME * spec["ratio"]
        self.bone_names = [b[0] for b in spec["bones"]]
        self.bone_set = set(self.bone_names)
        self.parent = {b[0]: b[1] for b in spec["bones"]}
        self.rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
        self.rest_rot = {b.name: self.rest[b.name].to_3x3() for b in arm.data.bones}
        self.rest_rel = {}
        for name in self.bone_names:
            p = self.parent[name]
            self.rest_rel[name] = self.rest[p].inverted() @ self.rest[name] if p else self.rest[name].copy()
        self.ax_x = {b: self.rest_rot[b].inverted() @ Vector((1.0, 0.0, 0.0)) for b in self.bone_names}
        self.ax_y = {b: self.rest_rot[b].inverted() @ Vector((0.0, 1.0, 0.0)) for b in self.bone_names}
        self.ax_z = {b: self.rest_rot[b].inverted() @ Vector((0.0, 0.0, 1.0)) for b in self.bone_names}

        # 脚底 100% Foot 骨，直接算变换后最低点
        self.foot_hom = {}
        for fb, pts in foot_bottom_bl.items():
            m_inv = self.rest[fb].inverted()
            rows = []
            for p in pts:
                q = m_inv @ p
                rows.append((q.x, q.y, q.z, 1.0))
            self.foot_hom[fb] = np.array(rows, dtype=np.float64)

    def local_rot(self, b, pitch=0.0, roll=0.0, yaw=0.0):
        return Quaternion(self.ax_x[b], pitch) @ Quaternion(self.ax_y[b], roll) @ Quaternion(self.ax_z[b], yaw)

    def compute_mdes(self, spec_dict, pelvis_z_extra=0.0):
        mdes = {}
        u = self.u
        for b in self.bone_names:
            p = self.parent[b]
            params = spec_dict.get(b, {})
            pitch = params.get("pitch", 0.0)
            roll = params.get("roll", 0.0)
            yaw = params.get("yaw", 0.0)
            off_arm = Vector(params.get("off", (0.0, 0.0, 0.0)))
            if b == "Pelvis" and pelvis_z_extra:
                off_arm = off_arm + Vector((0.0, 0.0, pelvis_z_extra))
            base = (mdes[p] @ self.rest_rel[b]) if p else self.rest[b].copy()
            if "abs_head_g" in params:
                hg = params["abs_head_g"]
                pos = g_to_bl(*hg, u) + Vector((0.0, 0.0, params.get("abs_off_z_m", 0.0)))
                rot_m = (self.rest_rot[b] @ self.local_rot(b, pitch, roll, yaw).to_matrix()).to_4x4()
                mdes[b] = Matrix.Translation(pos) @ rot_m
            else:
                rot_local = self.local_rot(b, pitch, roll, yaw).to_matrix().to_4x4()
                t_local = base.to_3x3().inverted() @ off_arm
                mdes[b] = base @ Matrix.Translation(t_local) @ rot_local
        return mdes

    def foot_min_z(self, mdes):
        mz = 1e9
        for fb in ("FootL", "FootR"):
            m = np.array(mdes[fb], dtype=np.float64)
            z = (self.foot_hom[fb] @ m.T)[:, 2]
            mz = min(mz, float(z.min()))
        return mz

    def head_deflection_deg(self, mdes):
        rel = self.rest_rot["Head"].inverted() @ mdes["Head"].to_3x3()
        q = rel.to_quaternion()
        q.normalize()
        return math.degrees(2.0 * math.acos(min(1.0, abs(q.w))))

    def apply_and_key(self, mdes, frame):
        for b in self.bone_names:
            pb = self.arm.pose.bones[b]
            p = self.parent[b]
            c = (mdes[p] @ self.rest_rel[b]) if p else self.rest[b].copy()
            mb = c.inverted() @ mdes[b]
            loc, quat, _ = mb.decompose()
            if quat.w < 0.0:
                quat.negate()
            prev = pb.rotation_quaternion.copy()
            if frame > 0 and prev.dot(quat) < 0.0:
                quat.negate()
            pb.rotation_quaternion = quat
            pb.location = loc
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            pb.keyframe_insert(data_path="location", frame=frame)


def pose_spec_for(hero, action, s, bone_set, u):
    """s∈[0,1]，全部频率整数周期；角度单位弧度，偏移参数用设计像素。"""
    tau = math.tau
    spec = {}

    def pitch(b, v):
        if b in bone_set:
            spec.setdefault(b, {})["pitch"] = spec.get(b, {}).get("pitch", 0.0) + v

    def roll(b, v):
        if b in bone_set:
            spec.setdefault(b, {})["roll"] = spec.get(b, {}).get("roll", 0.0) + v

    def yaw(b, v):
        if b in bone_set:
            spec.setdefault(b, {})["yaw"] = spec.get(b, {}).get("yaw", 0.0) + v

    def off_g(b, dx, dy, dz):
        if b not in bone_set:
            return
        cur = spec.setdefault(b, {}).get("off", Vector((0.0, 0.0, 0.0)))
        spec[b]["off"] = cur + Vector((dx * u, -dz * u, dy * u))

    def abs_paw(b, gx, gy, gz, pitch_r=0.0, roll_r=0.0, yaw_r=0.0):
        if b not in bone_set:
            return
        sp = spec.setdefault(b, {})
        sp["abs_head_g"] = (gx, gy, gz)
        sp["pitch"] = pitch_r
        sp["roll"] = roll_r
        sp["yaw"] = yaw_r

    sh_l = "ShoulderL" if "ShoulderL" in bone_set else "ArmL"
    sh_r = "ShoulderR" if "ShoulderR" in bone_set else "ArmR"
    fruit = hero == "Yesbi"

    def tail_sway(amp, phase=0.0):
        if "Tail" in bone_set:
            yaw("Tail", amp * math.sin(tau * s + phase))
        elif "Tail_01" in bone_set:
            yaw("Tail_01", 0.62 * amp * math.sin(tau * s + phase))
            yaw("Tail_02", 0.82 * amp * math.sin(tau * s + phase - 0.7))

    def ear_idle_sway(scale=1.0):
        if "EarL_02" in bone_set:
            pitch("EarL_01", 0.022 * scale * math.sin(tau * s - 0.3))
            roll("EarL_02", -0.025 * scale * math.sin(tau * s - 0.6))
            pitch("EarR_01", 0.028 * scale * math.sin(tau * s - 0.5))
            roll("EarR_01", 0.03 * scale * math.sin(tau * s))
            pitch("EarR_02", 0.03 * scale * math.sin(tau * s - 0.9))
            roll("EarR_02", 0.024 * scale * math.sin(tau * s - 0.4))
        else:
            roll("EarL_01", -0.04 * scale * math.sin(tau * s - 0.4))
            roll("EarR_01", 0.04 * scale * math.sin(tau * s - 0.1))
            pitch("EarR_01", 0.025 * scale * math.sin(tau * s - 0.8))

    def leaf_sway(scale=1.0):
        if not fruit:
            return
        roll("Leaf_01", 0.10 * scale * math.sin(tau * s - 0.2))
        pitch("Leaf_01", 0.05 * scale * math.sin(tau * s - 0.6))
        roll("Leaf_02", 0.08 * scale * math.sin(tau * s - 0.65))
        pitch("Leaf_02", 0.06 * scale * math.sin(tau * s - 0.95))
        roll("Leaf_03", 0.10 * scale * math.sin(tau * s - 1.1))
        pitch("Leaf_03", 0.05 * scale * math.sin(tau * s - 1.3))

    if action == "idle":
        b = math.sin(tau * s)
        off_g("Spine", 0, 1.0 * b, 0)
        pitch("Spine", 0.010 * b)
        pitch("Neck", 0.010 * b)
        pitch("Head", -0.014 * b)
        roll("Head", 0.014 * math.sin(tau * s + 0.5))
        yaw("Head", 0.018 * math.sin(tau * s))
        off_g(sh_l, -0.7 * b, 1.2 * b, 0)
        off_g(sh_r, 0.7 * b, 1.2 * b, 0)
        ear_idle_sway(1.0)
        tail_sway(0.14)
        leaf_sway(1.0)

    elif action in ("walk", "run"):
        run = action == "run"
        w = tau * s
        amp_leg = (0.48 if fruit else 0.60) if run else 0.34
        amp_arm = 0.40 if run else 0.24
        lift_h = (7.0 if fruit else 10.0) if run else (4.0 if fruit else 5.5)
        step_l, step_r = math.sin(w), -math.sin(w)
        pitch("LegL", -amp_leg * step_l)
        pitch("LegR", -amp_leg * step_r)
        lift_l = max(0.0, math.cos(w))
        lift_r = max(0.0, math.cos(w + math.pi))
        off_g("FootL", 0, lift_h * lift_l, 0)
        off_g("FootR", 0, lift_h * lift_r, 0)
        pitch("FootL", -0.20 * step_l + 0.14 * lift_l)
        pitch("FootR", -0.20 * step_r + 0.14 * lift_r)
        off_g("Pelvis", 0.9 * math.sin(w), (3.2 if run else 2.0) * math.cos(2 * w), 0)
        roll("Pelvis", (0.04 if run else 0.025) * math.sin(w))
        yaw("Pelvis", -0.04 * math.sin(w))
        pitch("Spine", 0.14 if run else 0.04)
        yaw("Spine", (0.06 if run else 0.035) * math.sin(w))
        pitch(sh_l, amp_arm * step_l)
        pitch(sh_r, amp_arm * step_r)
        off_g("PawL", 0, 2.5 * lift_r, 0)
        off_g("PawR", 0, 2.5 * lift_l, 0)
        pitch("Neck", -0.02 if run else 0.0)
        pitch("Head", (0.028 if run else 0.016) * math.cos(2 * w))
        roll("Head", 0.018 * math.sin(w))
        ear_idle_sway(1.7 if run else 1.2)
        tail_sway(0.20, 0.4)
        leaf_sway(1.8 if run else 1.3)

    elif action == "sit":
        b = math.sin(tau * s)
        off_g("Pelvis", 0, -9.0 + 0.35 * b, 0)
        pitch("Pelvis", -0.05)
        pitch("LegL", -1.02)
        pitch("LegR", -1.02)
        roll("LegL", -0.10)
        roll("LegR", 0.10)
        pitch("FootL", 0.62)
        pitch("FootR", 0.62)
        pitch("Spine", 0.04 + 0.012 * b)
        pitch("Neck", 0.02)
        pitch("Head", 0.025 - 0.012 * b)
        roll("Head", 0.022 * math.sin(tau * s + 0.3))
        if fruit:
            abs_paw("PawL", -41.0, 60.0 + 0.4 * b, 64.0, pitch_r=0.12, roll_r=0.12, yaw_r=-0.15)
            abs_paw("PawR", 41.0, 60.0 + 0.4 * b, 64.0, pitch_r=0.12, roll_r=-0.12, yaw_r=0.15)
        else:
            abs_paw("PawL", -42.0, 42.0 + 0.4 * b, 44.0, pitch_r=0.15, roll_r=0.15, yaw_r=-0.2)
            abs_paw("PawR", 42.0, 42.0 + 0.4 * b, 44.0, pitch_r=0.15, roll_r=-0.15, yaw_r=0.2)
        ear_idle_sway(0.7)
        tail_sway(0.10)
        leaf_sway(0.6)

    elif action == "hold":
        b = math.sin(tau * s)
        off_g("Spine", 0, 0.6 * b, 0)
        pitch("Spine", 0.035)
        pitch("Neck", 0.03)
        pitch("Head", 0.11 + 0.014 * b)  # 约 6.3° 轻低头看怀中物，衣领与侧脸稳定
        if fruit:
            abs_paw("PawL", -23.0, 72.0 + 0.5 * b, 62.0 + 0.4 * b, pitch_r=0.2, roll_r=0.1, yaw_r=-0.18)
            abs_paw("PawR", 23.0, 72.0 + 0.5 * b, 62.0 + 0.4 * b, pitch_r=0.2, roll_r=-0.1, yaw_r=0.18)
        else:
            abs_paw("PawL", -21.0, 47.0 + 0.5 * b, 55.0 + 0.4 * b, pitch_r=0.25, roll_r=0.12, yaw_r=-0.22)
            abs_paw("PawR", 21.0, 47.0 + 0.5 * b, 55.0 + 0.4 * b, pitch_r=0.25, roll_r=-0.12, yaw_r=0.22)
        ear_idle_sway(0.5)
        leaf_sway(0.5)

    elif action == "wave":
        wave = math.sin(tau * 3.0 * s)
        b = math.sin(tau * s)
        pitch("Spine", 0.01 * b)
        roll("Spine", 0.025)
        if fruit:
            abs_paw("PawR", 102.0 + 7.0 * wave, 142.0 + 3.0 * math.cos(tau * 3.0 * s), 24.0,
                    pitch_r=0.08, roll_r=0.25 * wave - 0.12, yaw_r=-0.2)
        else:
            abs_paw("PawR", 142.0 + 8.0 * wave, 138.0 + 4.0 * math.cos(tau * 3.0 * s), 26.0,
                    pitch_r=0.1, roll_r=0.25 * wave - 0.15, yaw_r=-0.25)
        pitch(sh_r, -0.22)
        roll(sh_r, 0.30)
        off_g("PawL", -1.2 * b, 1.2 * b, 0)
        roll("Head", 0.065 + 0.016 * wave)
        yaw("Head", 0.04)
        ear_idle_sway(0.8)
        tail_sway(0.22)
        leaf_sway(1.3)

    elif action == "nod":
        def nod_pulse(ph):
            v = math.sin(tau * 2.0 * ph)
            return v * v * v
        pitch("Neck", 0.10 * nod_pulse(s))
        pitch("Head", 0.22 * nod_pulse(s - 0.015))
        roll("Head", 0.012 * nod_pulse(s))
        off_g("Spine", 0, -0.6 * max(0.0, nod_pulse(s)), 1.5 * max(0.0, nod_pulse(s)))
        ear_idle_sway(1.1)
        tail_sway(0.10)

    elif action == "cheer":
        hop = 0.5 - 0.5 * math.cos(tau * 2.0 * s)
        wave = math.sin(tau * 4.0 * s)
        off_g("Pelvis", 0, 8.0 * hop, 0)
        pitch("Spine", -0.03 + 0.03 * hop)
        pitch("Head", -0.05 + 0.03 * math.sin(tau * 2.0 * s - 0.4))
        roll("Head", 0.04 * math.sin(tau * 2.0 * s))
        if fruit:
            abs_paw("PawL", -78.0 - 2.0 * hop, 176.0 + 12.0 * hop, 16.0, pitch_r=-0.1, roll_r=0.22, yaw_r=0.1)
            abs_paw("PawR", 62.0 + 2.0 * hop, 176.0 + 12.0 * hop, 16.0, pitch_r=-0.1, roll_r=-0.22, yaw_r=-0.1)
        else:
            abs_paw("PawL", -88.0 - 3.0 * hop, 158.0 + 12.0 * hop, 22.0, pitch_r=-0.1, roll_r=0.25, yaw_r=0.1)
            abs_paw("PawR", 88.0 + 3.0 * hop, 158.0 + 12.0 * hop, 22.0, pitch_r=-0.1, roll_r=-0.25, yaw_r=-0.1)
        pitch(sh_l, -0.30)
        pitch(sh_r, -0.30)
        ear_idle_sway(1.6)
        tail_sway(0.30)
        leaf_sway(2.0)

    elif action == "sleep":
        b = math.sin(tau * s)
        off_g("Pelvis", 0, -9.0, 0)
        pitch("Pelvis", -0.05)
        pitch("LegL", -0.80)
        pitch("LegR", -0.80)
        pitch("FootL", 0.48)
        pitch("FootR", 0.48)
        pitch("Spine", 0.045 + 0.018 * b)
        pitch("Neck", 0.07 + 0.02 * b)
        pitch("Head", 0.20 + 0.04 * b)
        roll("Head", -0.10)
        yaw("Head", 0.035)
        if fruit:
            abs_paw("PawL", -36.0, 55.0 + 0.4 * b, 58.0, pitch_r=0.2, roll_r=0.12, yaw_r=-0.15)
            abs_paw("PawR", 36.0, 55.0 + 0.4 * b, 58.0, pitch_r=0.2, roll_r=-0.12, yaw_r=0.15)
        else:
            abs_paw("PawL", -33.0, 30.0 + 0.4 * b, 34.0, pitch_r=0.2, roll_r=0.15, yaw_r=-0.18)
            abs_paw("PawR", 33.0, 30.0 + 0.4 * b, 34.0, pitch_r=0.2, roll_r=-0.15, yaw_r=0.18)
        ear_idle_sway(0.35)
        tail_sway(0.05)
        leaf_sway(0.35)

    elif action == "talk":
        # 对话专用：自然轻微点头 + 呼吸，头肩平稳，头部总偏转 <12°（硬上限 22°）
        b = math.sin(tau * s)
        syl = math.sin(tau * 3.0 * s - 0.25)  # 2.4s 内 3 个柔和语调节奏
        nod_wave = math.sin(tau * 2.0 * s - 0.2)
        pitch("Spine", 0.008 * b)
        off_g("Spine", 0, 0.65 * b, 0.35 * b)
        pitch("Neck", 0.030 * b + 0.016 * syl)
        pitch("Head", 0.062 * nod_wave + 0.020 * syl)
        yaw("Head", 0.050 * math.sin(tau * s + 0.3))
        roll("Head", 0.030 * math.sin(tau * s - 0.4))
        # 双手仅有极轻微说话强调，不做大挥手，避免擦糖渍/递吐司偏离
        pitch(sh_l, 0.045 * math.sin(tau * 2.0 * s + 0.6))
        pitch(sh_r, -0.045 * math.sin(tau * 2.0 * s + 0.6))
        off_g("PawL", 0, 1.0 * max(0.0, syl), 0.6 * max(0.0, syl))
        off_g("PawR", 0, 0.8 * max(0.0, -syl), 0.5 * max(0.0, -syl))
        ear_idle_sway(0.45)
        tail_sway(0.08)
        leaf_sway(0.55)

    return spec


def build_animations(hero, arm, spec, foot_bottom_bl, weights_list):
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.render.fps_base = 1.0
    bpy.context.view_layer.objects.active = arm
    arm.animation_data_create()
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"

    pr = PoseRig(arm, spec, foot_bottom_bl, weights_list)
    bone_set = pr.bone_set

    # 静止网格点（用于抽检整网格地面与边长拉伸）
    mesh_obj = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.parent == arm)
    me = mesh_obj.data
    v_rest = np.zeros((len(me.vertices), 3), dtype=np.float64)
    me.vertices.foreach_get("co", v_rest.ravel())
    edges = np.zeros((len(me.edges), 2), dtype=np.int32)
    me.edges.foreach_get("vertices", edges.ravel())
    l0 = np.linalg.norm(v_rest[edges[:, 0]] - v_rest[edges[:, 1]], axis=1)
    valid_e = l0 > 1e-5
    edges, l0 = edges[valid_e], l0[valid_e]

    # 稀疏骨权重矩阵（按骨骼循环变换顶点）
    nb = len(pr.bone_names)
    wmat = np.zeros((len(me.vertices), nb), dtype=np.float64)
    bcol = {b: i for i, b in enumerate(pr.bone_names)}
    group_idx_to_name = {g.index: g.name for g in mesh_obj.vertex_groups}
    for vi, v in enumerate(me.vertices):
        for ge in v.groups:
            bn = group_idx_to_name.get(ge.group)
            if bn in bcol:
                wmat[vi, bcol[bn]] += ge.weight
    active_cols = [(b, wmat[:, bcol[b]], np.linalg.inv(np.array(pr.rest[b], dtype=np.float64))) for b in pr.bone_names if wmat[:, bcol[b]].max() > 1e-8]

    def skin_all(mdes):
        out = np.zeros_like(v_rest)
        for b, wcol, rest_inv in active_cols:
            m = np.array(mdes[b], dtype=np.float64) @ rest_inv
            out += wcol[:, None] * (v_rest @ m[:3, :3].T + m[:3, 3])
        return out

    summary = {}
    actions_created = []
    for name in ACTIONS:
        n_frames = ACTION_FRAMES[name]
        act = bpy.data.actions.new(name)
        arm.animation_data.action = act
        min_foot_z = 1e9
        min_full_z = 1e9
        max_stretch, stretch_samples = 0.0, []
        max_head_deg = 0.0
        skin0 = None
        seam_diff = 0.0
        sample_step = max(1, n_frames // 12)

        for f in range(0, n_frames + 1):
            s = f / float(n_frames)
            p_spec = pose_spec_for(hero, name, s, bone_set, pr.u)
            z_extra = 0.0
            mdes = pr.compute_mdes(p_spec, 0.0)
            spos = skin_all(mdes)
            # 两遍精确整网格蒙皮防穿修正（覆盖脚、躯干与尾部最低点）
            for _ in range(2):
                mz_full = float(spos[:, 2].min())
                if mz_full >= GROUND_TARGET_Z - 1e-7:
                    break
                z_extra += max(0.0, GROUND_TARGET_Z - mz_full)
                mdes = pr.compute_mdes(p_spec, z_extra)
                spos = skin_all(mdes)
            fz = pr.foot_min_z(mdes)
            min_foot_z = min(min_foot_z, fz)
            min_full_z = min(min_full_z, float(spos[:, 2].min()))
            max_head_deg = max(max_head_deg, pr.head_deflection_deg(mdes))
            pr.apply_and_key(mdes, f)

            if f % sample_step == 0 or f in (0, n_frames):
                ratios = np.linalg.norm(spos[edges[:, 0]] - spos[edges[:, 1]], axis=1) / l0
                max_stretch = max(max_stretch, float(ratios.max()))
                stretch_samples.extend(ratios.tolist())
                if f == 0:
                    skin0 = spos.copy()
                if f == n_frames and skin0 is not None:
                    seam_diff = float(np.linalg.norm(spos - skin0, axis=1).max())

        track = arm.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, act)
        strip.name = name
        actions_created.append(act)
        summary[name] = {
            "duration_target_s": round(n_frames / FPS, 6),
            "frames": n_frames + 1,
            "min_sampled_foot_y_m": round(min_foot_z, 7),
            "min_sampled_fullmesh_y_m": round(min_full_z, 7),
            "loop_seam_vertex_diff_m": round(seam_diff, 8),
            "edge_stretch_max": round(max_stretch, 4),
            "edge_stretch_p99": round(float(np.percentile(np.array(stretch_samples), 99)), 4) if stretch_samples else 1.0,
            "head_max_deflection_deg": round(max_head_deg, 4),
        }
        if min_foot_z < 0.0 or min_full_z < -0.0002:
            raise RuntimeError(f"{hero}/{name} 地面穿透：foot={min_foot_z}, full={min_full_z}")
        if name == "talk" and max_head_deg > 22.0:
            raise RuntimeError(f"{hero} talk 头部偏转超限：{max_head_deg:.3f} deg > 22")
        if seam_diff > 1e-5:
            raise RuntimeError(f"{hero}/{name} 循环接缝不闭合：{seam_diff}")

    arm.animation_data.action = None
    for t in arm.animation_data.nla_tracks:
        t.mute = False
    bpy.context.view_layer.update()
    return summary, actions_created


# ---------------------------------------------------------------------------
# 导出、GLB 审计、Blender 回读审计
# ---------------------------------------------------------------------------

def bone_world_aabb(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    coords = np.zeros((len(me.vertices), 3), dtype=np.float64)
    me.vertices.foreach_get("co", coords.ravel())
    mw = np.array(ev.matrix_world, dtype=np.float64)
    coords_h = np.hstack([coords, np.ones((len(coords), 1))]) @ mw.T
    ev.to_mesh_clear()
    return coords_h[:, 0].min(), coords_h[:, 2].min(), coords_h[:, 2].max()


def export_glb(path):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    export_kwargs = dict(
        filepath=path, export_format="GLB", use_selection=False, export_yup=True,
        export_apply=False, export_animations=True, export_animation_mode="NLA_TRACKS",
        export_force_sampling=True, export_frame_range=False, export_skins=True,
        export_normals=True, export_texcoords=True, export_materials="EXPORT",
        export_cameras=False, export_lights=False, export_image_format="AUTO",
        export_def_bones=False, export_extras=False,
    )
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    export_kwargs = {k: v for k, v in export_kwargs.items() if k in props}
    result = bpy.ops.export_scene.gltf(**export_kwargs)
    if "FINISHED" not in result:
        raise RuntimeError(f"glTF 导出未完成：{result}")


def blender_reimport_audit(path, hero, spec):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    imp_kwargs = dict(filepath=path)
    if "disable_bone_shape" in bpy.ops.import_scene.gltf.get_rna_type().properties.keys():
        imp_kwargs["disable_bone_shape"] = True
    bpy.ops.import_scene.gltf(**imp_kwargs)

    # 删除任何可能的骨骼形状控件集合对象
    for c in list(bpy.data.collections):
        if c.name.startswith("glTF_not_exported"):
            for o in list(c.objects):
                bpy.data.objects.remove(o, do_unlink=True)

    arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert len(arms) == 1 and len(meshes) == 1, f"回读对象异常 arms={len(arms)} meshes={len(meshes)}"
    arm, mesh = arms[0], meshes[0]
    bone_names = [b.name for b in arm.data.bones]
    want_bones = [b[0] for b in spec["bones"]]

    # 回读静止 AABB（Blender Z 即 Godot Y）
    arm.data.pose_position = "REST"
    arm.animation_data.action = None
    nla_names = []
    if arm.animation_data:
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
            nla_names.append(tr.name)
    bpy.context.view_layer.update()
    mn_x, min_z, max_z = bone_world_aabb(mesh)

    # 动作与平滑法线、UV、贴图检查
    action_names = sorted({a.name for a in bpy.data.actions})
    smooth_cnt = sum(1 for p in mesh.data.polygons if p.use_smooth)
    mats = [m for m in mesh.data.materials if m is not None]
    mat_info = []
    for m in mats:
        bsdf = m.node_tree.nodes.get("Principled BSDF") if m.node_tree else None
        tex_img = None
        if bsdf and "Base Color" in bsdf.inputs:
            for lk in m.node_tree.links:
                if lk.to_socket == bsdf.inputs["Base Color"] and lk.from_node.type == "TEX_IMAGE":
                    tex_img = lk.from_node.image
                    break
        mat_info.append({
            "name": m.name,
            "roughness": round(float(bsdf.inputs["Roughness"].default_value), 4) if bsdf else None,
            "image_size": list(tex_img.size) if tex_img else None,
            "image_packed": bool(tex_img and tex_img.packed_file),
        })

    socket_nodes = [o.name for o in bpy.context.scene.objects if o.name in SOCKET_NAMES]
    obj_names = sorted(o.name for o in bpy.context.scene.objects if not o.name.startswith("Camera") and not o.name.startswith("Light"))
    vg_nonzero = {}
    for g in mesh.vertex_groups:
        cnt = sum(1 for v in mesh.data.vertices if any(ge.group == g.index and ge.weight > 0.001 for ge in v.groups))
        vg_nonzero[g.name] = cnt
    required_weighted = ["Head", "Pelvis", "FootL", "FootR", "PawL", "PawR"]
    if hero == "Banban":
        required_weighted += ["Tail_01", "Tail_02", "EarL_01", "EarR_01", "Spine"]
    elif hero == "Yesbi":
        required_weighted += ["Leaf_01", "Leaf_02", "Leaf_03", "Spine"]
    else:
        required_weighted += ["Tail", "Spine", "Neck"]
    missing_weighted = [b for b in required_weighted if vg_nonzero.get(b, 0) <= 0]
    if missing_weighted:
        raise RuntimeError(f"{hero} 回读后关键骨骼无蒙皮权重：{missing_weighted}，统计={vg_nonzero}")

    # 回读动作表驱动检测：找出 idle/wave 动作并让骨骼实际动一下
    wave_act = next((a for a in bpy.data.actions if a.name.split("|")[-1] == "wave"), None)
    wave_motion = None
    if wave_act is not None:
        arm.data.pose_position = "POSE"
        arm.animation_data_create()
        arm.animation_data.action = wave_act
        if len(wave_act.slots) > 0 and hasattr(arm.animation_data, "action_slot"):
            arm.animation_data.action_slot = wave_act.slots[0]
        bpy.context.scene.render.fps = FPS
        bpy.context.scene.frame_set(30)
        bpy.context.view_layer.update()
        ev = mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
        em = ev.to_mesh()
        co = np.zeros((len(em.vertices), 3), dtype=np.float64)
        em.vertices.foreach_get("co", co.ravel())
        ev.to_mesh_clear()
        _, w_minz, _ = bone_world_aabb(mesh)
        # 与静止包围盒最高点对比，wave 应抬高右爪但不致破坏地面
        dg = bpy.context.evaluated_depsgraph_get()
        ev = mesh.evaluated_get(dg)
        em = ev.to_mesh()
        arr = np.zeros((len(em.vertices), 3), dtype=np.float64)
        em.vertices.foreach_get("co", arr.ravel())
        ev.to_mesh_clear()
        wave_motion = {
            "action_name": wave_act.name,
            "sampled_frame_30_min_y_m": round(float(arr[:, 2].min()), 6),
            "max_y_m": round(float(arr[:, 2].max()), 6),
        }
        arm.animation_data.action = None

    return {
        "object_names": obj_names,
        "armature_name": arm.name,
        "mesh_object_name": mesh.name,
        "bone_count": len(bone_names),
        "bone_names_exact": set(bone_names) == set(want_bones) and len(bone_names) == len(want_bones),
        "socket_nodes_found": sorted(socket_nodes),
        "all_6_sockets_found": sorted(socket_nodes) == sorted(SOCKET_NAMES),
        "triangles": sum(len(p.vertices) - 2 for p in mesh.data.polygons),
        "smooth_poly_fraction": round(smooth_cnt / max(1, len(mesh.data.polygons)), 6),
        "uv_layers": [l.name for l in mesh.data.uv_layers],
        "materials": mat_info,
        "rest_min_y_m": round(min_z, 7),
        "rest_max_y_m": round(max_z, 7),
        "rest_height_m": round(max_z - min_z, 7),
        "actions_in_blend_data": action_names,
        "nla_tracks_seen": nla_names,
        "wave_motion_check": wave_motion,
        "icosphere_objects": [n for n in obj_names if "icosphere" in n.lower()],
        "vertex_group_weighted_counts": vg_nonzero,
    }


# ---------------------------------------------------------------------------
# 构建单只角色
# ---------------------------------------------------------------------------

def build_one_hero(hero, spec, repo, tex_dir):
    t0 = time.time()
    raw_glb = os.path.join(repo, "game", "builds", "art-work", "cast_raw", f"{hero}.glb")
    out_glb = os.path.join(repo, "game", "art", "characters", hero.lower(), f"{hero.lower()}_rig.glb")
    report_dir = os.path.join(repo, "game", "builds", "art-work", "cast_raw")
    os.makedirs(tex_dir, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0

    bpy.ops.import_scene.gltf(filepath=raw_glb)
    imported_objs = list(bpy.context.scene.objects)
    mesh_objs = {o.name: o for o in imported_objs if o.type == "MESH"}
    missing = [p for p in spec["parts"] if p not in mesh_objs]
    if missing:
        raise RuntimeError(f"{hero} 素体缺少部件：{missing}，现有 {list(mesh_objs)}")

    for name in spec["parts"]:
        obj = mesh_objs[name]
        mw = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = mw
    for o in imported_objs:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    u = S_HOME * spec["ratio"]
    # 原始素体总高与底面（Godot 米制 y）
    raw_z_min, raw_z_max = 1e9, -1e9
    for name in spec["parts"]:
        for v in mesh_objs[name].data.vertices:
            wz = (mesh_objs[name].matrix_world @ v.co).z
            raw_z_min, raw_z_max = min(raw_z_min, wz), max(raw_z_max, wz)
    raw_height = raw_z_max - raw_z_min

    mat_fur = make_fur_material(f"{hero}_Fur")
    part_stats = {}
    foot_bottom_bl = {"FootL": [], "FootR": []}
    part_weights = {}
    max_w_err = 0.0

    for name in spec["parts"]:
        obj = mesh_objs[name]
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        clean_part_mesh(obj)
        st = decimate_part(obj, spec["decimate"][name], name)
        if st["zero_area_faces"] != 0 or st["nonmanifold_edges"] != 0:
            raise RuntimeError(f"{hero} {name} 网格退化或非流形：{st}")
        part_stats[name] = st

        if name in ("left_foot", "right_foot"):
            key = "FootL" if name == "left_foot" else "FootR"
            foot_bottom_bl[key] = [v.co.copy() for v in obj.data.vertices]

        obj.data.materials.clear()
        obj.data.materials.append(mat_fur)
        for p in obj.data.polygons:
            p.material_index = 0
            p.use_smooth = True

        wlist = weights_for_part(hero, name, obj, u, spec["bones"])
        max_w_err = max(max_w_err, max(abs(sum(w.values()) - 1.0) for w in wlist))
        part_weights[name] = wlist
        assign_weights(obj, wlist, [b[0] for b in spec["bones"]])

    # 合并所有部件为单网格
    bpy.ops.object.select_all(action="DESELECT")
    for name in spec["parts"]:
        mesh_objs[name].select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[spec["parts"][0]]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = hero
    joined.data.name = f"{hero}_Mesh"

    # 权重求和复核（合并后按 vertex_groups 实测）
    gn = {g.index: g.name for g in joined.vertex_groups}
    min_wsum, max_influences, unweighted = 1e9, 0, 0
    for v in joined.data.vertices:
        ws = [ge.weight for ge in v.groups if ge.weight > 0.0]
        s = sum(ws)
        min_wsum = min(min_wsum, s)
        max_influences = max(max_influences, len(ws))
        if s <= 0.0:
            unweighted += 1
    if unweighted != 0 or abs(min_wsum - 1.0) > 1e-4 or max_influences > 4:
        raise RuntimeError(f"{hero} 蒙皮权重异常 unweighted={unweighted} min_sum={min_wsum} max_inf={max_influences}")

    # 非重叠 UV0 图集
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    joined.data.uv_layers.active_index = 0
    sp_kwargs = dict(
        angle_limit=math.radians(66.0), margin_method="SCALED", rotate_method="AXIS_ALIGNED",
        island_margin=0.010, area_weight=0.5, correct_aspect=True, scale_to_bounds=True,
    )
    sp_props = bpy.ops.uv.smart_project.get_rna_type().properties.keys()
    bpy.ops.uv.smart_project(**{k: v for k, v in sp_kwargs.items() if k in sp_props})
    bpy.ops.object.mode_set(mode="OBJECT")
    joined.data.update()
    for p in joined.data.polygons:
        p.use_smooth = True

    png_path = os.path.join(tex_dir, f"{hero.lower()}_fur_basecolor_512.png")
    tex_img, rgb8 = generate_basecolor_image(hero, spec, joined, u, png_path)
    joined.data.attributes.remove(joined.data.attributes["part_id_store"])

    bsdf = mat_fur.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.88
    tex_node = mat_fur.node_tree.nodes.new("ShaderNodeTexImage")
    tex_node.name = f"{hero}BaseColor"
    tex_node.image = tex_img
    tex_node.interpolation = "Linear"
    tex_node.extension = "EXTEND"
    mat_fur.node_tree.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])

    # 贴图探针（按三维设计像素取静止表面 UV 对应贴图颜色）
    probe_defs = {
        "Nobi": [("grey_crown", (24, 165, 0)), ("white_cheek", (0, 96, 0)), ("blush_cheek", (72, 86, 0)), ("ear_seam", (0, 155, 0))],
        "Bobo": [("brown_crown", (58, 155, 0)), ("brown_spot_ring", (-52, 100, 0)), ("white_cheek", (0, 96, 0)), ("brown_spot_dot_eye", (-39, 104, 0))],
        "Banban": [("grey_side", (-52, 125, 0)), ("white_side", (52, 125, 0)), ("heart_eyepatch_center", (35, 109, 0)), ("black_band_wrap", (-35, 140.5, 0))],
        "Yesbi": [("carrot_upper_orange", (0, 120, 0)), ("carrot_lower_orange", (0, 40, 0)), ("leaf_1_green", (-38, 163, 0)), ("brown_hand", (-60, 78, 0))],
    }
    probes = {}
    for label, ppos in probe_defs.get(hero, []):
        probes[label] = {"pos_design_px": list(ppos), **sample_baked_texture_at_point(joined.data, rgb8, ppos, u)}

    # 骨骼与蒙皮
    arm = build_armature(spec, hero)
    bone_order = [b[0] for b in spec["bones"]]
    parent_map = {b.name: (b.parent.name if b.parent else None) for b in arm.data.bones}
    for bname, parent, _, _ in spec["bones"]:
        if parent_map[bname] != parent:
            raise RuntimeError(f"{hero} 骨骼父子关系错误 {bname}")

    sockets = add_sockets(arm, spec)
    joined.parent = arm
    joined.matrix_parent_inverse = Matrix.Identity(4)
    mod = joined.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    mod.use_deform_preserve_volume = False

    anim_summary, _ = build_animations(hero, arm, spec, foot_bottom_bl, None)

    # 导出前静止姿态精确贴地验证
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    mn_x, rest_min_y, rest_max_y = bone_world_aabb(joined)
    rest_height = rest_max_y - rest_min_y
    if abs(rest_min_y) > 2e-6:
        raise RuntimeError(f"{hero} 静止 min_y 未精确归零：{rest_min_y}")
    if abs(rest_height - raw_height) > 0.003:
        raise RuntimeError(f"{hero} 身高偏离原素体：{rest_height} vs {raw_height}")
    arm.data.pose_position = "POSE"
    bpy.context.view_layer.update()

    arm_name = f"{hero}Rig"
    expected_obj_names = {arm_name, hero} | set(SOCKET_NAMES)
    for o in list(bpy.context.scene.objects):
        if o.name not in expected_obj_names:
            bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)
    bpy.context.scene.objects[arm_name].hide_render = False
    joined.hide_render = False
    joined.select_set(False)
    assert set(o.name for o in bpy.context.scene.objects) == expected_obj_names

    export_glb(out_glb)
    glb_audit = audit_glb_file(out_glb, arm_name, hero, bone_order)
    total_tris = glb_audit["glb_triangles"]
    lo_b, hi_b = spec["budget"]
    if not (lo_b <= total_tris <= hi_b):
        raise RuntimeError(f"{hero} 面数 {total_tris} 超出预算 [{lo_b}, {hi_b}]")
    if not glb_audit["expected_node_names_exact"] or not glb_audit["animation_names_exact"]:
        raise RuntimeError(f"{hero} GLB 节点或动画名审计失败：{glb_audit}")
    if not glb_audit["images_embedded_png_512"] or not glb_audit["skin_joints_exact"]:
        raise RuntimeError(f"{hero} GLB 贴图或 skin 审计失败：{glb_audit}")

    vg_count = len(joined.vertex_groups)
    uv_layers_pre = [l.name for l in joined.data.uv_layers]
    re_audit = blender_reimport_audit(out_glb, hero, spec)
    if abs(re_audit["rest_min_y_m"]) > 2e-5 or re_audit["triangles"] != total_tris:
        raise RuntimeError(f"{hero} Blender 回读面数/贴地失败：{re_audit}")
    if not re_audit["bone_names_exact"] or not re_audit["all_6_sockets_found"] or re_audit["icosphere_objects"]:
        raise RuntimeError(f"{hero} Blender 回读骨骼/挂点失败：{re_audit}")

    # 单角色构建报告（沿用 bibi_rig_build_report.json 风格）
    char_report = {
        "status": "ok",
        "hero": hero,
        "elapsed_s": round(time.time() - t0, 3),
        "raw_glb": raw_glb,
        "out_glb": out_glb,
        "bone_tree": spec["bone_tree"],
        "bone_count": len(bone_order),
        "bone_names": bone_order,
        "bone_parents": parent_map,
        "vertex_group_count": vg_count,
        "max_weight_sum_error": round(max_w_err, 8),
        "mesh_triangles": total_tris,
        "budget_triangles": [lo_b, hi_b],
        "uv_layers_exported": uv_layers_pre,
        "raw_aabb_min_y_m": round(raw_z_min, 7),
        "raw_height_m": round(raw_height, 7),
        "rest_aabb_godot_m": {
            "min_y": re_audit["rest_min_y_m"],
            "max_y": re_audit["rest_max_y_m"],
            "height_m": re_audit["rest_height_m"],
        },
        "part_topology": part_stats,
        "sockets": [{"node": n, "bone": b} for n, b, _ in spec["sockets"]],
        "animations": anim_summary,
        "texture_file": png_path,
        "texture_size": [512, 512],
        "texture_probes_srgb": probes,
        "glb_audit": glb_audit,
        "blender_reimport_audit": re_audit,
    }
    per_report_path = os.path.join(report_dir, f"{hero.lower()}_rig_build_report.json")
    with open(per_report_path, "w", encoding="utf-8") as f:
        json.dump(char_report, f, ensure_ascii=False, indent=2)
    print(f"[CAST4] {hero} built OK: tris={total_tris}, bones={len(bone_order)}, height={rest_height:.6f}m, "
          f"talk_head_max={anim_summary['talk']['head_max_deflection_deg']} deg, elapsed={time.time() - t0:.2f}s")
    return char_report


def audit_glb_file(path, arm_name, mesh_name, bone_names):
    raw_bytes = open(path, "rb").read()
    jlen, _ = struct.unpack_from("<II", raw_bytes, 12)
    j = json.loads(raw_bytes[20:20 + jlen].decode("utf-8"))
    nodes = j.get("nodes", [])
    node_names = [n.get("name", "") for n in nodes]
    expected_nodes = {arm_name, mesh_name} | set(bone_names) | set(SOCKET_NAMES)
    total_tris = 0
    for m in j.get("meshes", []):
        for p in m.get("primitives", []):
            if "indices" in p:
                total_tris += j["accessors"][p["indices"]]["count"] // 3
            else:
                total_tris += j["accessors"][p["attributes"]["POSITION"]]["count"] // 3
    images = j.get("images", [])
    embedded_png_ok = False
    for im in images:
        if "bufferView" in im:
            bv = j["bufferViews"][im["bufferView"]]
            bin_start = 20 + jlen + 8
            data = raw_bytes[bin_start + bv.get("byteOffset", 0):bin_start + bv.get("byteOffset", 0) + bv["byteLength"]]
            if data[:8] == b"\x89PNG\r\n\x1a\n":
                w, h = struct.unpack_from(">II", data, 16)
                embedded_png_ok = embedded_png_ok or (w == 512 and h == 512)
    anims = j.get("animations", [])
    anim_names = [a.get("name") for a in anims]
    anim_durations = {}
    for a in anims:
        mt = 0.0
        for s in a.get("samplers", []):
            mx = j["accessors"][s["input"]].get("max")
            if mx:
                mt = max(mt, float(mx[0]))
        anim_durations[a.get("name")] = round(mt, 6)
    skins = j.get("skins", [])
    joint_names = [nodes[i].get("name") for i in skins[0].get("joints", [])] if skins else []
    return {
        "total_nodes": len(nodes),
        "expected_node_names_exact": sorted(node_names) == sorted(expected_nodes),
        "extra_nodes": sorted(set(node_names) - expected_nodes),
        "mesh_node_names": [n.get("name", "") for n in nodes if "mesh" in n],
        "mesh_primitives": sum(len(m.get("primitives", [])) for m in j.get("meshes", [])),
        "glb_triangles": total_tris,
        "images_total": len(images),
        "images_embedded_png_512": embedded_png_ok,
        "materials": [
            {
                "name": m.get("name"),
                "roughness": m.get("pbrMetallicRoughness", {}).get("roughnessFactor"),
                "metallic": m.get("pbrMetallicRoughness", {}).get("metallicFactor"),
                "has_basecolor_texture": "baseColorTexture" in m.get("pbrMetallicRoughness", {}),
            }
            for m in j.get("materials", [])
        ],
        "skin_joint_count": len(joint_names),
        "skin_joints_exact": set(joint_names) == set(bone_names) and len(joint_names) == len(bone_names),
        "animation_names": anim_names,
        "animation_names_exact": set(anim_names) == set(ACTIONS) and len(anim_names) == len(ACTIONS),
        "animation_durations_s": anim_durations,
        "glb_size_bytes": len(raw_bytes),
    }


# ---------------------------------------------------------------------------
# Blender Cycles CPU 后台预览（独立场景，不进 GLB）
# ---------------------------------------------------------------------------

def setup_cycles_studio(res_x, res_y, bg_color=(0.90, 0.89, 0.86)):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0

    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    if world.node_tree is None:
        world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.82, 0.81, 0.79, 1.0)
    bg.inputs["Strength"].default_value = 0.55

    # 地面（暖白纸面）
    bpy.ops.mesh.primitive_plane_add(size=40.0, location=(0.0, 0.0, -0.0012))
    plane = bpy.context.active_object
    plane.name = "PreviewGround"
    pm = bpy.data.materials.new("PreviewGroundMat")
    if pm.node_tree is None:
        pm.use_nodes = True
    pbsdf = pm.node_tree.nodes["Principled BSDF"]
    pbsdf.inputs["Base Color"].default_value = (0.86, 0.84, 0.80, 1.0)
    pbsdf.inputs["Roughness"].default_value = 1.0
    plane.data.materials.append(pm)

    def area_light(name, loc, energy, size, color):
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.shape = "DISK"
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        direction = Vector((0.0, 0.0, 0.45)) - Vector(loc)
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    area_light("KeyWarm", (-2.4, -3.2, 3.4), 42.0, 2.6, (1.0, 0.95, 0.88))
    area_light("FillSoft", (2.6, -2.0, 2.0), 22.0, 3.0, (0.90, 0.95, 1.0))
    area_light("RimBack", (0.5, 2.8, 3.0), 28.0, 2.4, (1.0, 0.97, 0.92))


def point_camera_ortho(loc, target, ortho_scale):
    cd = bpy.data.cameras.new("PreviewCam")
    cd.type = "ORTHO"
    cd.ortho_scale = ortho_scale
    cam = bpy.data.objects.new("PreviewCam", cd)
    bpy.context.collection.objects.link(cam)
    cam.location = loc
    direction = Vector(target) - Vector(loc)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    return cam


def import_glb_clean(path):
    kwargs = dict(filepath=path)
    if "disable_bone_shape" in bpy.ops.import_scene.gltf.get_rna_type().properties.keys():
        kwargs["disable_bone_shape"] = True
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(**kwargs)
    new_objs = [o for o in bpy.context.scene.objects if o not in before]
    for c in list(bpy.data.collections):
        if c.name.startswith("glTF_not_exported"):
            for o in list(c.objects):
                if o in new_objs:
                    new_objs.remove(o)
                bpy.data.objects.remove(o, do_unlink=True)
    return new_objs


def render_previews(report_paths, preview_dir):
    os.makedirs(preview_dir, exist_ok=True)
    preview_info = {}
    positions = {}
    for path, hero in report_paths:
        positions[hero] = (path, None)
        bpy.ops.wm.read_factory_settings(use_empty=True)
        setup_cycles_studio(560, 560)
        objs = import_glb_clean(path)
        arm = next(o for o in objs if o.type == "ARMATURE")
        mesh = next(o for o in objs if o.type == "MESH")
        h = report_paths_height_hint(path)
        center_z = h * 0.5

        # 1) 3/4 静止标准照
        arm.data.pose_position = "REST"
        arm.animation_data.action = None
        if arm.animation_data:
            for tr in arm.animation_data.nla_tracks:
                tr.mute = True
        bpy.context.scene.frame_set(1)
        bpy.context.view_layer.update()
        point_camera_ortho((h * 1.45, -h * 1.95, h * 1.02), (0.0, 0.0, center_z), h * 1.36)
        p34 = os.path.join(preview_dir, f"{hero.lower()}_rig_34.png")
        bpy.context.scene.render.filepath = p34
        bpy.ops.render.render(write_still=True)

        # 2) 正面静止照（核对五官、毛色分界、心形眼罩与叶簇）
        point_camera_ortho((0.0, -h * 2.4, h * 0.53), (0.0, 0.0, center_z), h * 1.32)
        pfront = os.path.join(preview_dir, f"{hero.lower()}_rig_front.png")
        bpy.context.scene.render.filepath = pfront
        bpy.ops.render.render(write_still=True)

        # 3) wave 动作第 30 帧姿态（核对蒙皮动作与抬手形变）
        wave_act = next((a for a in bpy.data.actions if a.name.split("|")[-1] == "wave"), None)
        pwave = None
        wave_paw_lift_m = None
        if wave_act is not None:
            arm.data.pose_position = "POSE"
            arm.animation_data_create()
            for tr in arm.animation_data.nla_tracks:
                tr.mute = True
            arm.animation_data.action = wave_act
            if len(wave_act.slots) > 0 and hasattr(arm.animation_data, "action_slot"):
                arm.animation_data.action_slot = wave_act.slots[0]
            bpy.context.scene.render.fps = FPS
            bpy.context.scene.frame_set(30)
            bpy.context.view_layer.update()
            # 比对 PawR 骨骼头位置相对静止的抬升
            pb = arm.pose.bones["PawR"]
            rest_head = (arm.matrix_world @ arm.data.bones["PawR"].matrix_local).translation
            cur_head = (arm.matrix_world @ pb.matrix).translation
            wave_paw_lift_m = round(float((cur_head - rest_head).z), 5)
            point_camera_ortho((h * 1.55, -h * 2.05, h * 1.05), (0.0, 0.0, h * 0.54), h * 1.48)
            pwave = os.path.join(preview_dir, f"{hero.lower()}_rig_wave.png")
            bpy.context.scene.render.filepath = pwave
            bpy.ops.render.render(write_still=True)

        positions[hero] = (path, pwave)
        preview_info[hero] = {
            "three_quarter_rest": p34,
            "front_rest": pfront,
            "wave_action_frame30": pwave,
            "wave_paw_r_z_lift_m": wave_paw_lift_m,
            "resolution_px": [560, 560],
        }

    # 4) 四只同框真实身高比例 3/4 合照
    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup_cycles_studio(1600, 520)
    # 灯与相机目标高度统一按 1.0m 兔系高度设，补柔光覆盖全部角色
    offsets = {"Nobi": -1.20, "Bobo": -0.12, "Banban": 0.90, "Yesbi": 1.64}
    for hero in ("Nobi", "Bobo", "Banban", "Yesbi"):
        glb_path = positions[hero][0]
        objs = import_glb_clean(glb_path)
        for o in objs:
            if o.parent is None:
                o.location.x += offsets[hero]
    bpy.context.view_layer.update()
    point_camera_ortho((0.45, -6.5, 1.35), (0.22, 0.0, 0.50), 3.95)
    lineup = os.path.join(preview_dir, "cast4_34_lineup.png")
    bpy.context.scene.render.filepath = lineup
    bpy.ops.render.render(write_still=True)

    return {"images": preview_info, "lineup_four": lineup, "lineup_offsets_m": offsets,
            "renderer": "Blender Cycles CPU background (no window, no audio)"}


def report_paths_height_hint(_path):
    return 0.60


def main():
    t0 = time.time()
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    here = os.path.dirname(os.path.abspath(__file__))
    repo = os.path.dirname(here)
    raw_dir = os.path.join(repo, "game", "builds", "art-work", "cast_raw")
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", default="")
    parser.add_argument("--report", default=os.path.join(raw_dir, "cast4_report.json"))
    parser.add_argument("--preview-dir", default=os.path.join(raw_dir, "previews"))
    parser.add_argument("--skip-previews", action="store_true")
    args = parser.parse_args(argv)

    heroes = ["Nobi", "Bobo", "Banban", "Yesbi"]
    if args.only:
        wanted = {x.strip() for x in args.only.split(",") if x.strip()}
        heroes = [h for h in heroes if h in wanted]

    characters = {}
    for hero in heroes:
        characters[hero] = build_one_hero(hero, HERO_SPECS[hero], repo, raw_dir)

    previews = {}
    if not args.skip_previews:
        heights_map = {}
        for h, r in characters.items():
            heights_map[h] = r["rest_aabb_godot_m"]["height_m"]
        # 传入真实高度用于相机构图
        orig_hint = report_paths_height_hint

        def hint_for(path):
            for h, r in characters.items():
                if os.path.abspath(r["out_glb"]) == os.path.abspath(path):
                    return heights_map[h]
            return 0.60
        globals()["report_paths_height_hint"] = hint_for
        previews = render_previews([(characters[h]["out_glb"], h) for h in heroes], args.preview_dir)
        globals()["report_paths_height_hint"] = orig_hint

    all_ok = all(r["status"] == "ok" for r in characters.values())
    report = {
        "status": "ok" if all_ok else "error",
        "elapsed_s": round(time.time() - t0, 3),
        "blender_version": bpy.app.version_string,
        "action_names_standard": ACTIONS,
        "action_count_per_character": len(ACTIONS),
        "talk_max_head_angle_limit_deg": 22.0,
        "ground_rule": {"rest_min_y_exact_m": 0.0, "anim_min_y_rule": ">= 0.0", "anim_clearance_target_m": GROUND_TARGET_Z},
        "note_yesbi_bone_count": "派单文字写 12 骨但括号内枚举了 15 个骨骼名；本交付完整实现全部 15 个枚举骨名。",
        "note_attach_face": "Attach_Face 与 Bibi 试点一致位于面部中心前方（兔/猫 (0,109,72) 设计像素），非嘴心。",
        "characters": characters,
        "previews": previews,
    }
    os.makedirs(os.path.dirname(os.path.abspath(args.report)), exist_ok=True)
    with open(args.report, "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
    print("CAST4_REPORT_PATH=" + args.report)
    print("CAST4_BUILD_OK", ",".join(heroes))


if __name__ == "__main__":
    main()
