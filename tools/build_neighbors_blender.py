# -*- coding: utf-8 -*-
"""
圣诞 Demo 六位新街坊（刺猬/绵羊/浣熊/企鹅/水獭/小鹿）Blender 5.2 无头建模脚本。

运行（仓库根目录，全程后台静音，不开窗口）：
  & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" ^
      --background --factory-startup --python-exit-code 1 --python tools/build_neighbors_blender.py

默认产物（自包含 512x512 PBR 底色/ORM/法线贴图 + 8 根轻量骨骼）：
  game/art/creatures/neighbor_hedgehog.glb   刺猬（满后脑层叠毛刺、桃心奶脸、短爪钝趾）
  game/art/creatures/neighbor_sheep.glb      绵羊（连续卷毛帽 + 立体 C 卷毛簇、双瓣小蹄、小羊角）
  game/art/creatures/neighbor_raccoon.glb    浣熊（黑眼罩奶油眉吻、圆耳奶边、五指细爪、连续色环蓬尾）
  game/art/creatures/neighbor_penguin.glb    企鹅（严格小巧 0.85m、白脸白肚皮、分层橘喙、三趾连蹼掌）
  game/art/creatures/neighbor_otter.glb      水獭（流线头身、双鼓奶吻胡须、宽扁蹼掌、扁平长尾）
  game/art/creatures/neighbor_deer.glb       小鹿（轻盈细腿白袜、尖细双瓣蹄与悬蹄、大叶耳、小分叉角）

坐标与约定：
  内部建模统一使用 Godot 规范坐标（X 右、Y 上、Z 前），写入 Blender 时转为 (x, -z, y)，
  导出 export_yup=True 后精确还原为 Y-up、面向 +Z；统一缩放并平移使包围盒底面中心为 (0,0,0)。
  每只 8 根骨骼：Root/Torso/Head/PawL/PawR/FootL/FootR/Tail（左在 -X，右在 +X）。
  面数上限 3200 三角面；贴图固定 512x512（4x4 色块图集，每块带独立毛/针织/卷毛/角质纹理与粗糙度）。
可选参数（放在 -- 之后）：
  --report <报告.json>   另存质检报告到指定路径（默认只打印，不在仓库写额外文件）
  --render-dir <目录>    额外用 Cycles CPU 后台渲染三视图拼图与六只合照到指定临时目录
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import struct
import sys
import time

import bpy
import numpy as np
from mathutils import Matrix, Vector

TEX_SIZE = 512
TILES_PER_SIDE = 4
TILE_PX = TEX_SIZE // TILES_PER_SIDE
MAX_TRIS = 3200

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO_ROOT, "game", "art", "creatures")

BONE_NAMES = ["Root", "Torso", "Head", "PawL", "PawR", "FootL", "FootR", "Tail"]
# (name, parent, head canonical (x,y,z), tail canonical (x,y,z))，y 高度在各物种中按缩放微调
BASE_BONES = {
    "Root": (None, (0.0, 0.0, 0.0), (0.0, 0.14, 0.0)),
}

SLOT_NAMES = [
    "fur", "dark", "cream", "white", "accent", "pink", "ear", "horn",
    "hoof", "cloth", "cloth_dark", "scarf", "scarf_alt", "beak", "quill", "mark",
]
IDX = {name: i for i, name in enumerate(SLOT_NAMES)}
GLOSS = -1      # 独立高光深咖材质（眼睛/鼻头/嘴线）
DIRECT_UV = -2  # 脸部专用 512x512 绘本脸谱材质（使用完整 UV，不做图集色块映射）

UP = Vector((0.0, 1.0, 0.0))


# =====================================================================
# 坐标与线性代数辅助（canonical = Godot 轴向：x 右，y 上，z 前）
# =====================================================================

def to_bl(v: Vector) -> Vector:
    return Vector((v.x, -v.z, v.y))


def hex_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float64)


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_linear_rgba(h: str):
    r, g, b = hex_rgb(h)
    return (srgb_to_linear(float(r)), srgb_to_linear(float(g)), srgb_to_linear(float(b)), 1.0)


def mix_hex(a: str, b: str, t: float) -> str:
    ca, cb = hex_rgb(a), hex_rgb(b)
    c = np.clip(ca * (1.0 - t) + cb * t, 0.0, 1.0)
    return "#%02x%02x%02x" % tuple(int(round(v * 255)) for v in c)


def clamp(x, a, b):
    return max(a, min(b, x))


def smoothstep(e0, e1, x):
    t = clamp((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def basis_from_z(z_dir: Vector, y_hint: Vector = UP) -> Matrix:
    z = z_dir.normalized()
    y = y_hint - z * y_hint.dot(z)
    if y.length_squared < 1e-6:
        y = Vector((1.0, 0.0, 0.0)) - z * z.x
    y.normalize()
    x = y.cross(z).normalized()
    return Matrix((x, y, z)).transposed()  # 三列为局部 X/Y/Z 轴


def hsurf(center: Vector, radii: Vector, d: Vector, out: float = 0.0, rot: Matrix | None = None):
    """从椭球中心沿方向 d 求表面点与外法线（d 为 canonical 局部方向）。"""
    n = d.normalized()
    k = math.sqrt((n.x / radii.x) ** 2 + (n.y / radii.y) ** 2 + (n.z / radii.z) ** 2)
    local_p = n * (1.0 / k)
    local_n = Vector((local_p.x / (radii.x * radii.x), local_p.y / (radii.y * radii.y), local_p.z / (radii.z * radii.z))).normalized()
    if rot is not None:
        return center + rot @ local_p + (rot @ local_n).normalized() * out, (rot @ local_n).normalized()
    return center + local_p + local_n * out, local_n


def bezier(p0: Vector, p1: Vector, p2: Vector, p3: Vector, t: float) -> Vector:
    u = 1.0 - t
    return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)


# =====================================================================
# 一、512x512 程序化 PBR 图集（4x4 色块，16 种颜色/材质表面）
# =====================================================================

def pnoise(u, v, pu, pv, seed):
    x = u * pu
    y = v * pv
    ix = np.floor(x).astype(np.int64)
    iy = np.floor(y).astype(np.int64)
    fx = x - ix
    fy = y - iy
    fx = fx * fx * (3.0 - 2.0 * fx)
    fy = fy * fy * (3.0 - 2.0 * fy)

    def lattice(a, b):
        a = np.mod(a, pu).astype(np.uint64)
        b = np.mod(b, pv).astype(np.uint64)
        s = np.uint64(seed * 2654435761 % 4294967295 + 1013904223)
        n = a * np.uint64(374761393) + b * np.uint64(668265263) + s
        n = (n ^ (n >> np.uint64(13))) * np.uint64(1274126177)
        n = n ^ (n >> np.uint64(16))
        return (n & np.uint64(0xFFFFFF)).astype(np.float64) / float(0xFFFFFF)

    a00 = lattice(ix, iy)
    a10 = lattice(ix + 1, iy)
    a01 = lattice(ix, iy + 1)
    a11 = lattice(ix + 1, iy + 1)
    return a00 * (1 - fx) * (1 - fy) + a10 * fx * (1 - fy) + a01 * (1 - fx) * fy + a11 * fx * fy


def tile_surface(pattern, seed):
    """返回 128x128 的 (明暗系数, 高度, 粗糙度, 法线强度)。"""
    u = (np.arange(TILE_PX, dtype=np.float64) + 0.5) / TILE_PX
    v = (np.arange(TILE_PX, dtype=np.float64) + 0.5) / TILE_PX
    uu, vv = np.meshgrid(u, v)
    if pattern in ("fur", "fur_soft"):
        strand = pnoise(uu, vv, 84, 16, seed)
        fine = pnoise(uu, vv, 128, 36, seed + 7)
        mottle = pnoise(uu, vv, 10, 10, seed + 19)
        h = 0.5 * strand + 0.32 * fine + 0.18 * mottle
        shade = (0.955 + 0.055 * h) if pattern == "fur" else (0.97 + 0.035 * h)
        return shade, h, 0.87 if pattern == "fur" else 0.84, 1.05 if pattern == "fur" else 0.7
    if pattern == "knit":
        # 细密针织罗纹与线圈（26x26 小针目，柔和凹凸，避免大块波浪纹）
        cx = (uu * 26.0) % 1.0
        cy = (vv * 26.0) % 1.0
        left = 0.5 - 0.24 * cy
        right = 0.5 + 0.24 * cy
        arm_l = np.exp(-((cx - left) / 0.19) ** 2)
        arm_r = np.exp(-((cx - right) / 0.19) ** 2)
        rib = 0.5 + 0.5 * np.cos(2.0 * np.pi * (uu * 26.0))
        fuzz = pnoise(uu, vv, 96, 96, seed + 3)
        h = np.clip((0.5 * (arm_l + arm_r)) * 0.6 + rib * 0.28 + 0.12 * fuzz, 0.0, 1.0)
        shade = 0.91 + 0.11 * h
        return shade, h, 0.89, 1.9
    if pattern == "wool":
        # 交错卷圈纹：正弦涡卷 + 云团噪声，配合实体 C 卷毛簇
        a = 2.0 * np.pi * (uu * 7.0 + 0.38 * np.sin(vv * 2.0 * np.pi * 5.0))
        b = 2.0 * np.pi * (vv * 7.0 + 0.38 * np.cos(uu * 2.0 * np.pi * 6.0))
        rings = 0.5 + 0.25 * np.sin(a + 1.7 * np.sin(b)) + 0.25 * np.cos(b + 1.5 * np.sin(a))
        cloud = pnoise(uu, vv, 14, 14, seed + 11)
        h = np.clip(0.62 * rings + 0.38 * cloud, 0.0, 1.0)
        shade = 0.90 + 0.12 * h
        return shade, h, 0.93, 2.2
    if pattern == "horn":
        grain = pnoise(uu, vv, 40, 4, seed)
        bands = 0.5 + 0.5 * np.sin(2.0 * np.pi * vv * 9.0 + 1.8 * pnoise(uu, vv, 6, 6, seed + 4))
        h = 0.7 * grain + 0.3 * bands
        return 0.92 + 0.11 * h, h, 0.54, 2.4
    if pattern == "hoof":
        grain = pnoise(uu, vv, 30, 8, seed)
        return 0.93 + 0.08 * grain, grain, 0.56, 2.0
    if pattern == "smooth":
        n = pnoise(uu, vv, 36, 36, seed)
        return 0.98 + 0.03 * n, n, 0.42, 1.0
    # smooth_soft
    n = pnoise(uu, vv, 28, 28, seed)
    return 0.97 + 0.04 * n, n, 0.78, 1.2


def make_packed_image(name, rgb, is_srgb):
    size = rgb.shape[0]
    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 1.0).astype(np.float32)
    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.colorspace_settings.name = "sRGB" if is_srgb else "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def build_materials(spec_key: str, palette: dict):
    """palette: {slot_index: (hex, pattern)}；返回 [AtlasMat, GlossMat]。"""
    albedo = np.zeros((TEX_SIZE, TEX_SIZE, 3), dtype=np.float64)
    height = np.zeros((TEX_SIZE, TEX_SIZE), dtype=np.float64)
    rough = np.full((TEX_SIZE, TEX_SIZE), 0.85, dtype=np.float64)
    strength = np.full((TEX_SIZE, TEX_SIZE), 2.5, dtype=np.float64)
    for s in range(16):
        hex_col, pattern = palette[s]
        shade, h, rgh, nstr = tile_surface(pattern, 101 + s * 17 + sum(ord(c) for c in spec_key))
        base = hex_rgb(hex_col)
        col = np.clip(base[None, None, :] * shade[..., None], 0.0, 1.0)
        row, col_i = divmod(s, TILES_PER_SIDE)
        r0, c0 = row * TILE_PX, col_i * TILE_PX
        albedo[r0:r0 + TILE_PX, c0:c0 + TILE_PX] = col
        height[r0:r0 + TILE_PX, c0:c0 + TILE_PX] = h
        rough[r0:r0 + TILE_PX, c0:c0 + TILE_PX] = rgh
        strength[r0:r0 + TILE_PX, c0:c0 + TILE_PX] = nstr

    # OpenGL(+Y) 切线空间法线（glTF / Godot 标准）
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    nx = -dx * strength * 1.5
    ny = -dy * strength * 1.5
    nz = np.ones_like(height)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    normal_rgb = np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1)

    orm = np.ones((TEX_SIZE, TEX_SIZE, 3), dtype=np.float64)
    orm[..., 1] = rough
    orm[..., 2] = 0.0

    img_b = make_packed_image(spec_key + "_Albedo512", albedo, True)
    img_o = make_packed_image(spec_key + "_ORM512", orm, False)
    img_n = make_packed_image(spec_key + "_Normal512", normal_rgb, False)

    mat = bpy.data.materials.new(spec_key + "_PBR")
    mat.use_backface_culling = True
    mat.diffuse_color = (*hex_linear_rgba(palette[0][0])[:3], 1.0)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Specular IOR Level"].default_value = 0.42

    ti_b = nt.nodes.new("ShaderNodeTexImage")
    ti_b.image = img_b
    ti_b.extension = "REPEAT"
    nt.links.new(ti_b.outputs["Color"], bsdf.inputs["Base Color"])

    ti_o = nt.nodes.new("ShaderNodeTexImage")
    ti_o.image = img_o
    ti_o.extension = "REPEAT"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(ti_o.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    ti_n = nt.nodes.new("ShaderNodeTexImage")
    ti_n.image = img_n
    ti_n.extension = "REPEAT"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 1.0
    nt.links.new(ti_n.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

    gloss = bpy.data.materials.new(spec_key + "_EyeNoseGloss")
    gloss.use_backface_culling = True
    gloss.diffuse_color = hex_linear_rgba("#2A1B1C")
    gbsdf = gloss.node_tree.nodes.get("Principled BSDF")
    gbsdf.inputs["Base Color"].default_value = hex_linear_rgba("#2A1B1C")
    gbsdf.inputs["Roughness"].default_value = 0.14
    gbsdf.inputs["Metallic"].default_value = 0.0
    gbsdf.inputs["Specular IOR Level"].default_value = 0.65

    return [mat, gloss]


def _np_smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _blend(c_base, c_top, alpha):
    cb = np.asarray(c_base, dtype=np.float64)
    ct = np.asarray(c_top, dtype=np.float64)
    if cb.ndim == 1:
        cb = cb[None, None, :]
    if ct.ndim == 1:
        ct = ct[None, None, :]
    return cb * (1.0 - alpha[..., None]) + ct * alpha[..., None]


def build_face_material(spec_key: str, kind: str):
    """512x512 抗锯齿暖冬绘本脸谱 PBR（毛色底纹 + 平滑花纹边界 + 柔雾腮红 + 细毛法线）。"""
    u = (np.arange(TEX_SIZE, dtype=np.float64) + 0.5) / TEX_SIZE
    v = (np.arange(TEX_SIZE, dtype=np.float64) + 0.5) / TEX_SIZE
    uu, vv = np.meshgrid(u, v)
    theta = uu * 2.0 * np.pi
    phi = (vv - 0.5) * np.pi
    x = np.sin(theta) * np.cos(phi)
    y = np.sin(phi)
    z = np.cos(theta) * np.cos(phi)
    ax = np.abs(x)

    fur_noise = pnoise(uu, vv, 56, 14, 41) * 0.6 + pnoise(uu, vv, 112, 28, 43) * 0.4
    mottle = pnoise(uu, vv, 8, 8, 51)

    def hx(h):
        return hex_rgb(h)

    rough = np.full_like(uu, 0.84)

    if kind == "hedgehog":
        base = hx("8A5239")
        col = base * (0.90 + 0.16 * fur_noise[..., None] + 0.06 * (mottle[..., None] - 0.5))
        # 桃心奶脸（与 neighbors.gdshaderinc 同源曲线）
        crown = 0.31 + 0.165 * np.sin(4.65 * ax + 0.08) - 0.52 * x * x
        side_b = 0.68 + 0.05 * y
        heart = _np_smooth(0.012, -0.012, np.maximum(np.maximum(y - crown, ax - side_b), -0.70 - y))
        heart *= _np_smooth(0.08, 0.22, z)
        col = _blend(col, hx("F7E8CF"), heart)
        # 奶脸边缘一圈极浅的暖杏过渡
        cream_shade = _blend(hx("F7E8CF"), hx("EDD4AF"), np.clip((y + 0.5) * -0.4, 0, 1) * 0.5)
        col = _blend(col, cream_shade, heart * 0.35)
        # 腮红
        cheek = np.exp(-(((ax - 0.52) / 0.13) ** 2 + ((y + 0.14) / 0.08) ** 2) * 1.6) * (z > 0.2)
        col = _blend(col, hx("F49A8B"), cheek * 0.62)
    elif kind == "sheep":
        wool_col = hx("F6EFE2")
        loop_n = pnoise(uu, vv, 24, 24, 77)
        wool_tex = wool_col * (0.90 + 0.13 * loop_n[..., None])
        fur_col = hx("EFC693") * (0.95 + 0.07 * fur_noise[..., None])
        # 发际：前额弧形刘海线 + 两侧鬓角包边，正前 z>0.25
        hairline = 0.46 - 0.34 * x * x
        in_face = _np_smooth(-0.018, 0.018, np.minimum(
            np.minimum(hairline - y, 0.66 - ax), np.minimum(y + 0.74, (z - 0.22) * 2.0)
        ))
        col = _blend(wool_tex, fur_col, in_face)
        chin = _np_smooth(0.02, -0.02, y - (-0.40 + 0.18 * x * x)) * in_face
        col = _blend(col, hx("F7EBD6"), chin * 0.85)
        cheek = np.exp(-(((ax - 0.44) / 0.12) ** 2 + ((y + 0.14) / 0.08) ** 2) * 1.6) * in_face
        col = _blend(col, hx("F5A28E"), cheek * 0.48)
        # 小绵羊弯眉直接绘进贴图（零面数）
        brow_curve = 0.27 + 0.035 * np.exp(-((ax - 0.31) / 0.1) ** 2)
        brow_m = np.exp(-((y - brow_curve) / 0.018) ** 2) * np.exp(-((ax - 0.32) / 0.075) ** 4) * in_face
        col = _blend(col, hx("7A5238"), brow_m * 0.82)
    elif kind == "raccoon":
        base = hx("968578")
        col = base * (0.93 + 0.11 * fur_noise[..., None])
        # 奶油下颌/吻底
        lower = _np_smooth(-0.02, 0.02, (-0.16 + 0.30 * x * x) - y) * _np_smooth(0.1, 0.3, z) * (1.0 - _np_smooth(0.66, 0.76, ax))
        col = _blend(col, hx("F3E8D4"), lower)
        # 斜挑黑眼罩 + 外圈浅奶眼眶 + 中间灰褐鼻梁
        dx = ax - 0.34
        dy = y - 0.012 - 0.32 * dx
        band_d = np.sqrt(((dx) / 0.34) ** 2 + ((dy + 0.02) / 0.23) ** 2)
        halo = _np_smooth(1.12, 0.98, band_d)
        col = _blend(col, hx("F5EBDA"), halo * _np_smooth(0.15, 0.35, z) * 0.9)
        mask_d = np.sqrt(((dx + 0.01) / 0.31) ** 2 + ((dy + 0.025) / 0.185) ** 2)
        mask = _np_smooth(1.05, 0.93, mask_d)
        bridge = _np_smooth(0.085, 0.05, ax) * _np_smooth(0.13, 0.06, np.abs(y - 0.02))
        front_m = _np_smooth(0.22, 0.42, z)
        col = _blend(col, hx("4A3E3E"), np.maximum(mask, bridge) * front_m)
        # 奶油小眉斑
        brow = np.exp(-(((ax - 0.31) / 0.15) ** 2 + ((y - 0.275) / 0.065) ** 2) * 2.0) * (z > 0.3)
        col = _blend(col, hx("F6ECDC"), brow * 0.92 * front_m)
        # 吻部上方浅奶白三角提亮
        muzzle_hi = np.exp(-((x / 0.22) ** 2 + ((y + 0.17) / 0.12) ** 2) * 2.0) * (z > 0.5)
        col = _blend(col, hx("FAF2E4"), muzzle_hi * 0.55)
        cheek = np.exp(-(((ax - 0.60) / 0.11) ** 2 + ((y + 0.17) / 0.07) ** 2) * 1.8) * lower
        col = _blend(col, hx("F0A08E"), cheek * 0.42)
    elif kind == "otter":
        base = hx("A56941")
        col = base * (0.92 + 0.12 * fur_noise[..., None])
        jaw = _np_smooth(-0.02, 0.02, (-0.24 + 0.24 * x * x) - y) * _np_smooth(0.1, 0.3, z) * (1.0 - _np_smooth(0.65, 0.78, ax))
        col = _blend(col, hx("F2D2A8"), jaw * 0.88)
        # 左右鼓腮圆斑 + 胡茬小点
        puff = np.maximum(
            np.exp(-(((x - 0.13) / 0.17) ** 2 + ((y + 0.15) / 0.14) ** 2) * 1.5),
            np.exp(-(((x + 0.13) / 0.17) ** 2 + ((y + 0.15) / 0.14) ** 2) * 1.5),
        ) * _np_smooth(0.4, 0.65, z)
        col = _blend(col, hx("F5D9B4"), puff * 0.85)
        fleck = np.zeros_like(uu)
        for fx0, fy0 in ((0.13, -0.14), (0.19, -0.165), (0.115, -0.20), (0.175, -0.21)):
            ddot = np.sqrt((np.abs(x) - fx0) ** 2 + (y - fy0) ** 2)
            fleck = np.maximum(fleck, _np_smooth(0.013, 0.007, ddot) * (z > 0.5))
        col = _blend(col, hx("4B2D1E"), fleck * 0.72)
        brow = np.exp(-(((ax - 0.34) / 0.065) ** 2 + ((y - 0.32) / 0.032) ** 2) * 2.0) * (z > 0.4)
        col = _blend(col, hx("F6DDB9"), brow * 0.85)
        cheek = np.exp(-(((ax - 0.56) / 0.11) ** 2 + ((y + 0.06) / 0.065) ** 2) * 1.8) * (z > 0.25)
        col = _blend(col, hx("EC9782"), cheek * 0.42)
    elif kind == "penguin":
        # 企鹅一体化身头 loft 的柱面 UV：v 沿身头轮廓行号线性插值，精确还原表面高度与半径
        ys_prof, rxs_prof, rzs_prof, zcs_prof = penguin_profile_arrays()
        u_idx = vv * (len(ys_prof) - 1)
        yv = np.interp(u_idx, np.arange(len(ys_prof)), ys_prof)
        rxv = np.interp(u_idx, np.arange(len(rxs_prof)), rxs_prof)
        rzv = np.interp(u_idx, np.arange(len(rzs_prof)), rzs_prof)
        zcv = np.interp(u_idx, np.arange(len(zcs_prof)), zcs_prof)
        px = np.sin(theta) * rxv
        pz = zcv + np.cos(theta) * rzv
        front = np.cos(theta)
        navy = hx("34486A") * (0.95 + 0.06 * fur_noise[..., None])
        ivory = hx("FAF7EE") * (0.985 + 0.015 * fur_noise[..., None])
        # 柔和圆润的蛋形白脸（圆拱边界无直线切边）
        face_e = (px / 0.132) ** 2 + ((yv - 0.625) / 0.125) ** 2
        face_m = _np_smooth(1.06, 0.94, face_e)
        # 白肚皮椭圆（与下脸衔接成连贯白领巾白肚）
        belly_e = (px / 0.145) ** 2 + ((yv - 0.37) / 0.235) ** 2
        belly_m = _np_smooth(1.06, 0.94, belly_e)
        white_m = np.maximum(face_m, belly_m) * _np_smooth(0.10, 0.35, front)
        col = _blend(navy, ivory, white_m)
        cheek = np.exp(-(((np.abs(px) - 0.105) / 0.028) ** 2 + ((yv - 0.60) / 0.018) ** 2) * 1.5) * face_m * _np_smooth(0.10, 0.35, front)
        col = _blend(col, hx("F5A292"), cheek * 0.55)
        rough = np.where(white_m > 0.5, 0.8, 0.72)
    else:  # deer
        base = hx("C78A53")
        col = base * (0.93 + 0.11 * fur_noise[..., None])
        muzzle = np.exp(-((x / 0.30) ** 2 + ((y + 0.30) / 0.22) ** 2) * 1.6) * _np_smooth(0.3, 0.55, z)
        col = _blend(col, hx("FAF5EA"), _np_smooth(0.28, 0.6, muzzle))
        # 靠耳根三枚梅花小白点
        speck = np.zeros_like(uu)
        for sx, sy, sr in ((0.56, 0.16, 0.034), (0.63, 0.22, 0.038), (0.62, 0.10, 0.030)):
            sd = np.sqrt((ax - sx) ** 2 + (y - sy) ** 2) / sr
            speck = np.maximum(speck, _np_smooth(1.15, 0.75, sd) * (z > 0.2))
        col = _blend(col, hx("FBF4E6"), speck * 0.95)
        # 鼻梁柔暖浅金高光
        bridge_hi = np.exp(-((x / 0.12) ** 2 + ((y - 0.05) / 0.28) ** 2)) * (z > 0.5)
        col = _blend(col, hx("D99D63"), bridge_hi * 0.35)
        cheek = np.exp(-(((ax - 0.50) / 0.10) ** 2 + ((y + 0.13) / 0.06) ** 2) * 1.8) * (z > 0.25)
        col = _blend(col, hx("F09E8B"), cheek * 0.38)

    # 法线与粗糙度沿用细毛纹理，绘画面保持柔和绒面光泽
    h = fur_noise * 0.4
    dxn = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dyn = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx, ny = -dxn * 3.0, -dyn * 3.0
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm = np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1)
    orm = np.ones((TEX_SIZE, TEX_SIZE, 3), dtype=np.float64)
    orm[..., 1] = rough

    ib = make_packed_image(spec_key + "_FaceAlbedo512", col, True)
    io = make_packed_image(spec_key + "_FaceORM512", orm, False)
    inrm = make_packed_image(spec_key + "_FaceNormal512", nrm, False)
    fmat = bpy.data.materials.new(spec_key + "_FacePBR")
    fmat.use_backface_culling = True
    nt = fmat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Specular IOR Level"].default_value = 0.45
    tib = nt.nodes.new("ShaderNodeTexImage")
    tib.image = ib
    nt.links.new(tib.outputs["Color"], bsdf.inputs["Base Color"])
    tio = nt.nodes.new("ShaderNodeTexImage")
    tio.image = io
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tio.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    tin = nt.nodes.new("ShaderNodeTexImage")
    tin.image = inrm
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tin.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return fmat


def tile_uv(slot: int, u: float, v: float):
    # 内缩 0.018（约 2.3px/128px），防止 mipmap 串色
    row, col = divmod(max(0, slot), TILES_PER_SIDE)
    m = 0.018
    uu = clamp(u, 0.0, 1.0) * (1.0 - 2 * m) + m
    vv = clamp(v, 0.0, 1.0) * (1.0 - 2 * m) + m
    return (col * 0.25 + uu * 0.25, row * 0.25 + vv * 0.25)


# =====================================================================
# 二、网格构建器（canonical 坐标 + 按面图集槽 + 逐顶点骨骼与自定义法线）
# =====================================================================

class MeshBuilder:
    def __init__(self):
        self.verts: list[Vector] = []
        self.vnorm: list[Vector | None] = []
        self.vbone: list[str] = []
        self.faces: list[tuple] = []
        self.fslot: list[int] = []
        self.uvs: list[tuple] = []
        self.group_tris: dict[str, int] = {}
        self.ftags: list[str] = []

    def add_vert(self, p: Vector, bone: str, nrm: Vector | None = None) -> int:
        self.verts.append(Vector(p))
        self.vnorm.append(Vector(nrm).normalized() if nrm is not None and nrm.length_squared > 1e-12 else None)
        self.vbone.append(bone)
        return len(self.verts) - 1

    def add_face(self, vids, uvs_raw, slot, tag, outward=None):
        vids = list(vids)
        uvs_raw = list(uvs_raw)
        if len(vids) < 3:
            return
        a = self.verts[vids[0]]
        # Newell 法求初始法线判断朝向
        nx = ny = nz = 0.0
        for k in range(len(vids)):
            p = self.verts[vids[k]]
            q = self.verts[vids[(k + 1) % len(vids)]]
            nx += (p.y - q.y) * (p.z + q.z)
            ny += (p.z - q.z) * (p.x + q.x)
            nz += (p.x - q.x) * (p.y + q.y)
        if outward is not None and (nx * outward.x + ny * outward.y + nz * outward.z) < 0.0:
            vids.reverse()
            uvs_raw.reverse()
        self.faces.append(tuple(vids))
        self.fslot.append(slot)
        self.ftags.append(tag)
        for u, v in uvs_raw:
            if slot == DIRECT_UV:
                self.uvs.append((clamp(u, 0.0, 1.0), clamp(v, 0.0, 1.0)))
            else:
                self.uvs.append(tile_uv(slot, u, v))
        self.group_tris[tag] = self.group_tris.get(tag, 0) + (len(vids) - 2)

    def ellipsoid(self, center: Vector, radii, n=14, k=6, bone="Torso", slot=0,
                  slot_fn=None, rot: Matrix | None = None, deform_fn=None, tag="body", nrm_mode="analytic"):
        radii = Vector(radii)
        R = rot if rot is not None else Matrix.Identity(3)
        bot_lp0 = deform_fn(Vector((0, -radii.y, 0)), Vector((0, -1, 0))) if deform_fn is not None else Vector((0, -radii.y, 0))
        pole_b = self.add_vert(center + R @ bot_lp0, bone,
                               (R @ Vector((0, -1, 0))) if nrm_mode == "analytic" else None)
        ring_idx = []
        for j in range(1, k + 1):
            phi = -0.5 * math.pi + math.pi * j / (k + 1)
            row = []
            for i in range(n):
                th = 2.0 * math.pi * i / n
                d = Vector((math.sin(th) * math.cos(phi), math.sin(phi), math.cos(th) * math.cos(phi)))
                lp = Vector((d.x * radii.x, d.y * radii.y, d.z * radii.z))
                if deform_fn is not None:
                    lp = deform_fn(lp, d)
                wp = center + R @ lp
                wn = (R @ Vector((d.x / radii.x, d.y / radii.y, d.z / radii.z))).normalized() if nrm_mode == "analytic" else None
                row.append(self.add_vert(wp, bone, wn))
            ring_idx.append(row)
        # 顶极沿 deform 重算
        top_lp = Vector((0, radii.y, 0))
        if deform_fn is not None:
            top_lp = deform_fn(top_lp, Vector((0, 1, 0)))
        pole_t = self.add_vert(center + R @ top_lp, bone,
                               (R @ Vector((0, 1, 0))) if nrm_mode == "analytic" else None)
        # 让底极也走 deform
        bot_lp = deform_fn(Vector((0, -radii.y, 0)), Vector((0, -1, 0))) if deform_fn is not None else Vector((0, -radii.y, 0))
        self.verts[pole_b] = center + R @ bot_lp

        def mat_of(qdir):
            return slot_fn(qdir) if slot_fn is not None else slot

        # 底扇
        for i in range(n):
            i2 = (i + 1) % n
            u0, u1 = i / n, (i + 1) / n
            v0, v1 = 0.0, 1.0 / (k + 1)
            q = (Vector((0, -1, 0)) + Vector((math.sin(2 * math.pi * (i + 0.5) / n) * 0.5, 0, math.cos(2 * math.pi * (i + 0.5) / n) * 0.5))).normalized()
            fc = self.verts[pole_b] * 0.4 + self.verts[ring_idx[0][i]] * 0.3 + self.verts[ring_idx[0][i2]] * 0.3
            self.add_face((pole_b, ring_idx[0][i], ring_idx[0][i2]),
                          [((u0 + u1) * 0.5, v0), (u0, v1), (u1, v1)],
                          mat_of(q), tag, fc - center)
        # 中间环带
        for j in range(k - 1):
            va = (j + 1) / (k + 1)
            vb = (j + 2) / (k + 1)
            vm = 0.5 * (va + vb)
            phi = -0.5 * math.pi + math.pi * (j + 1.5) / (k + 1)
            for i in range(n):
                i2 = (i + 1) % n
                u0, u1 = i / n, (i + 1) / n
                thm = 2.0 * math.pi * (i + 0.5) / n
                q = Vector((math.sin(thm) * math.cos(phi), math.sin(phi), math.cos(thm) * math.cos(phi)))
                fc = (self.verts[ring_idx[j][i]] + self.verts[ring_idx[j][i2]] + self.verts[ring_idx[j + 1][i2]]) / 3.0
                self.add_face((ring_idx[j][i], ring_idx[j][i2], ring_idx[j + 1][i2], ring_idx[j + 1][i]),
                              [(u0, va), (u1, va), (u1, vb), (u0, vb)], mat_of(q), tag, fc - center)
        # 顶扇
        for i in range(n):
            i2 = (i + 1) % n
            u0, u1 = i / n, (i + 1) / n
            v0 = k / (k + 1)
            thm = 2.0 * math.pi * (i + 0.5) / n
            q = Vector((math.sin(thm) * 0.5, 0.86, math.cos(thm) * 0.5)).normalized()
            fc = (self.verts[pole_t] + self.verts[ring_idx[-1][i]] + self.verts[ring_idx[-1][i2]]) / 3.0
            self.add_face((pole_t, ring_idx[-1][i2], ring_idx[-1][i]),
                          [((u0 + u1) * 0.5, 1.0), (u1, v0), (u0, v0)], mat_of(q), tag, fc - center)
        return

    def loft(self, rings: list[list[Vector]], n: int, bone, slot, tag="loft",
             cap_start=True, cap_end=True, slot_fn=None, closed=False):
        """rings: 每层 n 个 canonical 点；slot_fn(band_i, seg_j, point)->slot，closed=True 首尾环相接。"""
        idx_rings = []
        m = len(rings)
        for i, ring in enumerate(rings):
            b = bone(i) if callable(bone) else bone
            row = [self.add_vert(p, b) for p in ring]
            idx_rings.append(row)
        centers = [sum(ring, Vector()) / n for ring in rings]
        band_count = m if closed else m - 1
        for i in range(band_count):
            i_next = (i + 1) % m
            c_mid = (centers[i] + centers[i_next]) * 0.5
            va = i / (m - 1) if m > 1 else 0.0
            vb = (i + 1) / (m - 1) if m > 1 else 1.0
            for j in range(n):
                j2 = (j + 1) % n
                pt = (rings[i][j] + rings[i][j2] + rings[i_next][j2]) * (1.0 / 3.0)
                out = pt - c_mid
                if out.length_squared < 1e-10:
                    out = Vector((0, 1, 0))
                u0, u1 = j / n, (j + 1) / n
                v0 = va
                v1 = vb if not (closed and i == band_count - 1) else 1.0
                if closed and i == band_count - 1:
                    v0 = (m - 1) / m
                    v1 = 1.0
                s_val = slot_fn(i, j, pt) if slot_fn is not None else slot
                self.add_face((idx_rings[i][j], idx_rings[i][j2], idx_rings[i_next][j2], idx_rings[i_next][j]),
                              [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], s_val, tag, out)
        if not closed and cap_start and m >= 2:
            c0 = centers[0]
            nrm = (centers[0] - centers[1]).normalized()
            uv_cap = [(0.5 + 0.4 * math.sin(2 * math.pi * j / n), 0.5 + 0.4 * math.cos(2 * math.pi * j / n)) for j in range(n)]
            s_start = slot_fn(0, 0, c0) if callable(slot_fn) else slot
            self.add_face(list(idx_rings[0]), uv_cap, s_start, tag, nrm)
        if not closed and cap_end and m >= 2:
            c_last = centers[-1]
            nrm = (centers[-1] - centers[-2]).normalized()
            uv_cap = [(0.5 + 0.4 * math.sin(2 * math.pi * j / n), 0.5 + 0.4 * math.cos(2 * math.pi * j / n)) for j in range(n)]
            s_end = slot_fn(m - 2, 0, c_last) if callable(slot_fn) else slot
            self.add_face(list(idx_rings[-1]), uv_cap, s_end, tag, nrm)

    def loft_sections(self, sections, n=12, bone="Torso", slot=0, tag="loft",
                      cap_start=True, cap_end=True, slot_fn=None, mod_fn=None):
        """sections: [(center, ax, ay, r1, r2), ...]；点 = c + ax*sin(th)*r1 + ay*cos(th)*r2。"""
        rings = []
        for i, (c, ax, ay, r1, r2) in enumerate(sections):
            ring = []
            for j in range(n):
                th = 2.0 * math.pi * j / n
                m = mod_fn(i, j, th) if mod_fn is not None else 1.0
                p = c + ax * (math.sin(th) * r1 * m) + ay * (math.cos(th) * r2 * m)
                ring.append(p)
            rings.append(ring)
        return self.loft(rings, n, bone, slot, tag, cap_start, cap_end, slot_fn)

    def tube(self, points, radii, n=8, bone="Torso", slot=0, tag="tube",
             up_hint=UP, cap_start=True, cap_end=True, squash=1.0, slot_fn=None):
        pts = [Vector(p) for p in points]
        m = len(pts)
        # 平行输运标架，避免扭转
        tangents = []
        for i in range(m):
            if i == 0:
                t = pts[1] - pts[0]
            elif i == m - 1:
                t = pts[-1] - pts[-2]
            else:
                t = pts[i + 1] - pts[i - 1]
            tangents.append(t.normalized() if t.length_squared > 1e-12 else Vector((0, 0, 1)))
        t0 = tangents[0]
        nvec = up_hint - t0 * up_hint.dot(t0)
        if nvec.length_squared < 1e-8:
            nvec = Vector((1, 0, 0)) - t0 * t0.x
        nvec.normalize()
        sections = []
        for i in range(m):
            t = tangents[i]
            nvec = (nvec - t * nvec.dot(t)).normalized()
            bvec = t.cross(nvec).normalized()
            r = radii[i]
            ra = r[0] if isinstance(r, (tuple, list)) else r
            rb = (r[1] if isinstance(r, (tuple, list)) else r * squash)
            sections.append((pts[i], bvec, nvec, ra, rb))
        return self.loft_sections(sections, n=n, bone=bone, slot=slot, tag=tag,
                                  cap_start=cap_start, cap_end=cap_end, slot_fn=slot_fn)

    def quill(self, root: Vector, tip_dir: Vector, bend: Vector, length: float, width: float, thick: float,
              slot, bone="Head", tag="quills", face_n: Vector | None = None):
        u = tip_dir.normalized()
        fn = face_n if face_n is not None else UP
        side = u.cross(fn)
        if side.length_squared < 1e-6:
            side = u.cross(Vector((1, 0, 0)))
        side.normalize()
        fwd = side.cross(u).normalized()
        # 宽扁水滴菱形四顶点基底
        offs = [
            (side * 0.5, side * 0.62 + fwd * 0.05),
            (fwd * 0.5, fwd * 0.62 + u * 0.05),
            (-side * 0.5, -side * 0.62 + fwd * 0.05),
            (-fwd * 0.5, -fwd * 0.62 + u * 0.05),
        ]
        vids = []
        for k, (dir_scale, nrm_v) in enumerate(offs):
            pos = root + dir_scale * (width if k % 2 == 0 else thick)
            vids.append(self.add_vert(pos, bone, nrm_v + u * 0.65))
        apex = root + u * length + bend
        ai = self.add_vert(apex, bone, u)
        # 4 个侧三角面，底部开口埋进皮肤/毛帽内（4 面/根，控制面数）
        uv_base = [(0.15, 0.05), (0.85, 0.05), (0.85, 0.35), (0.15, 0.35)]
        for k in range(4):
            k2 = (k + 1) % 4
            mid = (self.verts[vids[k]] + self.verts[vids[k2]]) * 0.5
            out = (mid - root) + u * (length * 0.15)
            self.add_face((vids[k], vids[k2], ai), [uv_base[k], uv_base[k2], (0.5, 1.0)], slot, tag, out)

    def build_mesh(self, name, materials):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(to_bl(p)) for p in self.verts], [], self.faces)
        me.update()
        me.materials.clear()
        for m in materials:
            me.materials.append(m)
        me.polygons.foreach_set("material_index", [(0 if s >= 0 else (1 if s == GLOSS else 2)) for s in self.fslot])
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        uv_layer = me.uv_layers.new(name="UVMap")
        flat_uv = []
        for u, v in self.uvs:
            flat_uv.extend((u, v))
        uv_layer.data.foreach_set("uv", flat_uv)
        uv_layer.active_render = True

        # 未指定自定义法线的顶点用面积加权平滑法线
        acc = [[0.0, 0.0, 0.0] for _ in self.verts]
        for f in self.faces:
            p0 = self.verts[f[0]]
            for k in range(1, len(f) - 1):
                p1 = self.verts[f[k]]
                p2 = self.verts[f[k + 1]]
                c = (p1 - p0).cross(p2 - p0)
                for vi in (f[0], f[k], f[k + 1]):
                    acc[vi][0] += c.x
                    acc[vi][1] += c.y
                    acc[vi][2] += c.z
        custom_normals = []
        for i in range(len(self.verts)):
            n = self.vnorm[i]
            if n is None:
                n = Vector(acc[i])
                if n.length_squared < 1e-14:
                    n = Vector((0, 1, 0))
            custom_normals.append(tuple(to_bl(n).normalized()))
        me.normals_split_custom_set_from_vertices(custom_normals)
        me.calc_loop_triangles()
        return me


# =====================================================================
# 三、骨骼、坐标归零与统一缩放
# =====================================================================

def make_bone_spec(rig):
    """rig 提供 torso_h/head_h 等高度与四肢肩点，生成 8 根骨骼。"""
    hip_y = rig["hip_y"]
    neck_y = rig["neck_y"]
    crown_y = rig["crown_y"]
    sh_x, sh_y, sh_z = rig["shoulder"]
    wrist_x, wrist_y, wrist_z = rig["wrist"]
    ft_x, ft_ank_y, ft_z = rig["foot"]
    tail_root = rig["tail_root"]
    tail_tip = rig["tail_tip"]
    return [
        ("Root", None, (0.0, 0.0, 0.0), (0.0, hip_y * 0.6, 0.0)),
        ("Torso", "Root", (0.0, hip_y, 0.0), (0.0, neck_y, 0.0)),
        ("Head", "Torso", (0.0, neck_y, 0.0), (0.0, crown_y, 0.0)),
        ("PawL", "Torso", (-sh_x, sh_y, sh_z), (-wrist_x, wrist_y, wrist_z)),
        ("PawR", "Torso", (sh_x, sh_y, sh_z), (wrist_x, wrist_y, wrist_z)),
        ("FootL", "Root", (-ft_x, ft_ank_y, ft_z), (-ft_x, 0.02, ft_z + 0.07)),
        ("FootR", "Root", (ft_x, ft_ank_y, ft_z), (ft_x, 0.02, ft_z + 0.07)),
        ("Tail", "Torso", tuple(tail_root), tuple(tail_tip)),
    ]


def normalize_and_create_rig(mb: MeshBuilder, bone_spec, target_height: float, spec_key: str):
    xs = [p.x for p in mb.verts]
    ys = [p.y for p in mb.verts]
    zs = [p.z for p in mb.verts]
    minx, maxx = min(xs), max(xs)
    miny, maxy = min(ys), max(ys)
    minz, maxz = min(zs), max(zs)
    s = target_height / (maxy - miny)
    cx = 0.5 * (minx + maxx)
    cz = 0.5 * (minz + maxz)

    def xf(p):
        return Vector(((p.x - cx) * s, (p.y - miny) * s, (p.z - cz) * s))

    mb.verts = [xf(p) for p in mb.verts]
    shifted_bones = []
    for name, parent, h, t in bone_spec:
        hp = xf(Vector(h))
        tp = xf(Vector(t))
        # 骨骼尾部至少保留非零长度
        if (tp - hp).length < 0.01:
            tp = hp + Vector((0, 0.05, 0))
        shifted_bones.append((name, parent, to_bl(hp), to_bl(tp)))

    arm_data = bpy.data.armatures.new(spec_key + "_Armature")
    arm_obj = bpy.data.objects.new(spec_key + "_Rig", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb_map = {}
    for name, parent, hp, tp in shifted_bones:
        eb = arm_data.edit_bones.new(name)
        eb.head = hp
        eb.tail = tp
        eb.use_deform = True
        eb.roll = 0.0
        if parent is not None:
            eb.parent = eb_map[parent]
            eb.use_connect = False
        eb_map[name] = eb
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


# =====================================================================
# 四、五官与冬衣通用部件
# =====================================================================

def add_eyes(mb: MeshBuilder, center, radii, dirs, size=(0.021, 0.026, 0.018), bone="Head", rot=None, hl=True):
    for d in dirs:
        surf, n = hsurf(center, Vector(radii), d, out=0.004, rot=rot)
        basis = basis_from_z(n)
        mb.ellipsoid(surf, size, n=10, k=4, bone=bone, slot=GLOSS, rot=basis, tag="eyes", nrm_mode="analytic")
        if hl:
            hl_pos = surf + basis @ Vector((-size[0] * 0.28, size[1] * 0.32, size[2] * 0.90))
            mb.ellipsoid(hl_pos, (size[0] * 0.32, size[0] * 0.32, size[0] * 0.28), n=6, k=2, bone=bone,
                         slot=IDX["white"], rot=basis, tag="eyes")


def add_blush(mb: MeshBuilder, center, radii, dirs, size=(0.027, 0.015, 0.009), bone="Head", rot=None):
    for d in dirs:
        surf, n = hsurf(center, Vector(radii), d, out=-0.002, rot=rot)
        mb.ellipsoid(surf, size, n=8, k=2, bone=bone, slot=IDX["pink"], rot=basis_from_z(n), tag="blush")


def add_smile(mb: MeshBuilder, center, radii, mouth_y=-0.27, width_dir=0.14, drop=0.045,
              philtrum_from=None, bone="Head", rot=None, radius=0.0038):
    pts = []
    for t in (-1.0, -0.5, 0.0, 0.5, 1.0):
        d = Vector((t * width_dir, mouth_y + drop * (t * t), 1.0))
        p, n = hsurf(center, Vector(radii), d, out=0.0035, rot=rot)
        pts.append(p)
    # 分两段细弯管，控制面数
    mb.tube([pts[0], pts[1], pts[2]], [radius * 0.65, radius, radius * 0.7], n=4, bone=bone, slot=GLOSS, tag="mouth")
    mb.tube([pts[2], pts[3], pts[4]], [radius * 0.7, radius, radius * 0.65], n=4, bone=bone, slot=GLOSS, tag="mouth")
    if philtrum_from is not None:
        mb.tube([Vector(philtrum_from), pts[2]], [radius * 0.85, radius], n=4, bone=bone, slot=GLOSS, tag="mouth")


def add_scarf(mb: MeshBuilder, y: float, rx: float, rz: float, thickness: float, z_off=0.0,
              main_slot=None, alt_slot=None, hang_side=1, fringe=True, droop=0.018, bone="Torso"):
    main_slot = IDX["scarf"] if main_slot is None else main_slot
    alt_slot = IDX["scarf_alt"] if alt_slot is None else alt_slot
    n_loop, n_cross = 16, 6
    rings = []
    for i in range(n_loop):
        phi = 2.0 * math.pi * i / n_loop
        front = max(0.0, math.cos(phi))
        lc = Vector((rx * math.sin(phi), y - droop * front, z_off + rz * math.cos(phi)))
        outward = Vector((math.sin(phi), 0.0, math.cos(phi))).normalized()
        # 竖直微向外倾，围脖更松软
        b_up = Vector((0.0, 1.0, 0.0))
        ring = []
        for j in range(n_cross):
            beta = 2.0 * math.pi * j / n_cross
            rr = thickness * (1.0 + 0.06 * math.cos(4 * beta))
            p = lc + outward * (math.cos(beta) * rr) + b_up * (math.sin(beta) * rr * 0.92)
            ring.append(p)
        rings.append(ring)

    def slot_fn(i, j, _pt):
        # 跨截面一道对比色条纹，针织围巾一眼可辨
        return alt_slot if j == 1 else main_slot

    mb.loft(rings, n_cross, bone, main_slot, tag="scarf", closed=True, slot_fn=slot_fn)

    # 前侧垂下的围巾尾（略有自然扭转）+ 穗子
    hx = hang_side * (rx * 0.48)
    hz = z_off + rz * 0.88
    end_pts = [
        Vector((hx, y - 0.01, hz - 0.02)),
        Vector((hx + hang_side * 0.012, y - 0.075, hz + 0.020)),
        Vector((hx + hang_side * 0.020, y - 0.14, hz + 0.024)),
        Vector((hx + hang_side * 0.024, y - 0.185, hz + 0.020)),
    ]
    end_r = [0.032, 0.038, 0.040, 0.037]

    def end_slot(i, j, _pt):
        return alt_slot if i in (1,) else main_slot

    mb.tube(end_pts, end_r, n=6, bone=bone, slot=main_slot, tag="scarf_end",
            up_hint=Vector((0, 0, 1)), squash=0.42, slot_fn=end_slot)
    if fringe:
        bottom = end_pts[-1]
        for f in range(4):
            off = (f - 1.5) * 0.016
            p0 = bottom + Vector((off, 0.004, 0.0))
            p1 = bottom + Vector((off + hang_side * 0.003, -0.030 - 0.003 * (f % 2), 0.002))
            mb.tube([p0, p1], [0.005, 0.003], n=3, bone=bone, slot=alt_slot, tag="scarf_end",
                    up_hint=Vector((0, 0, 1)), cap_start=False)


def add_buttons(mb: MeshBuilder, points, normal_dir=Vector((0, 0, 1)), radius=0.012, slot=None, bone="Torso"):
    slot = IDX["horn"] if slot is None else slot
    basis = basis_from_z(normal_dir)
    for p in points:
        mb.ellipsoid(Vector(p), (radius, radius, radius * 0.45), n=6, k=2, bone=bone, slot=slot, rot=basis, tag="buttons")


def sweater_body(mb: MeshBuilder, rows, n=20, bone="Torso", slot_main=None, slot_hem=None, slot_stripe=None, tag="clothes"):
    """rows: [(y, cx_or_0, z_off, rx, rz), ...] 自下而上。下摆罗纹 + 中段细条纹直接由面材质完成。"""
    slot_main = IDX["cloth"] if slot_main is None else slot_main
    slot_hem = IDX["cloth_dark"] if slot_hem is None else slot_hem
    slot_stripe = IDX["scarf_alt"] if slot_stripe is None else slot_stripe
    sections = []
    for y, x0, z0, rx, rz in rows:
        sections.append((Vector((x0, y, z0)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz))
    m = len(rows)

    def slot_fn(i, _j, pt):
        if i in (0, m - 2):
            return slot_hem
        if i == 2 and m >= 7:
            return slot_stripe
        return slot_main

    mb.loft_sections(sections, n=n, bone=bone, slot=slot_main, tag=tag, slot_fn=slot_fn)


def add_sleeves(mb: MeshBuilder, side_data, n=12, main_slot=None, cuff_slot=None, tag="clothes"):
    """side_data: [(bone, [(cx,cy,cz,r), ...], ...), ...] 左右袖子放样。"""
    main_slot = IDX["cloth"] if main_slot is None else main_slot
    cuff_slot = IDX["cloth_dark"] if cuff_slot is None else cuff_slot
    for bone, pts in side_data:
        centers = [Vector((p[0], p[1], p[2])) for p in pts]
        radii = [p[3] for p in pts]
        m = len(centers)
        # 转成水平微倾截面放样
        sections = []
        for i, c in enumerate(centers):
            sections.append((c, Vector((1, 0, 0)), Vector((0, 0, 1)), radii[i], radii[i] * 0.96))
        mb.loft_sections(sections, n=n, bone=bone, slot=main_slot, tag=tag,
                         slot_fn=lambda i, j, pt: cuff_slot if i >= m - 2 else main_slot)
        # 袖口厚滚边圈（无盖外环带，袖子从内穿过）
        wc = centers[-1]
        prev = centers[-2]
        axis = (wc - prev).normalized()
        b = basis_from_z(axis)
        cuff_sec = [
            (wc - axis * 0.014, b @ Vector((1, 0, 0)), b @ Vector((0, 1, 0)), radii[-1] * 1.07, radii[-1] * 1.07),
            (wc + axis * 0.010, b @ Vector((1, 0, 0)), b @ Vector((0, 1, 0)), radii[-1] * 1.08, radii[-1] * 1.08),
        ]
        mb.loft_sections(cuff_sec, n=n, bone=bone, slot=cuff_slot, tag=tag, cap_start=False, cap_end=False)


def hoof_pair(mb: MeshBuilder, center, axis_dir, up_dir, half_w, length, height, hoof_slot, bone,
              sharpness=1.0, dewclaws=False, tag="hooves"):
    """竖直双瓣小蹄：center 为蹄底中心 (y=底面 y)，两瓣向上收拢，蹄尖微前伸，腿干直接插进蹄冠。"""
    base_c = Vector(center)
    ax = Vector((axis_dir.x, 0.0, axis_dir.z))
    if ax.length_squared < 1e-6:
        ax = Vector((0, 0, 1))
    ax.normalize()
    side = Vector((1, 0, 0)) if abs(ax.z) >= abs(ax.x) else Vector((-ax.z, 0, ax.x)).normalized()
    # 水平截面：x 沿 side（左右瓣），z 沿 ax（前后长）
    tip_taper = 0.42 if sharpness > 1 else 0.62
    hw = half_w * 0.225  # 单瓣半径（两瓣中心各偏 ±half_w*0.245，中间留蹄缝）
    depth = length * 0.5
    prof = [
        (0.0, 0.90, 0.94, 0.03),    # 贴地蹄底
        (0.32, 1.0, 1.0, 0.01),     # 蹄壁最宽处
        (0.84, 0.86, 0.86, -0.04),  # 蹄冠收
        (1.0, tip_taper, 0.55, -0.07),
    ]
    for sd in (-1.0, 1.0):
        cx = base_c.x + sd * (hw + half_w * 0.045)
        secs = []
        for hf, wf, df, zt in prof:
            wc = Vector((cx, base_c.y + height * hf, base_c.z + ax.z * (zt * length * 0.25 + hf * 0.04 * length)))
            secs.append((wc, side, ax, hw * wf, depth * df))
        mb.loft_sections(secs, n=6, bone=bone, slot=hoof_slot, tag=tag)
    if dewclaws:
        for sd in (-1.0, 1.0):
            dp = base_c - ax * (length * 0.38) + Vector((0, height * 0.85, 0)) + side * (sd * half_w * 0.48)
            mb.quill(dp, (Vector((0, 0.4, 0)) + ax * 0.9).normalized(), Vector(), 0.018, 0.013, 0.011, hoof_slot, bone=bone, tag=tag)


# =====================================================================
# 五、六个物种独立建模
# =====================================================================

def common_palette(fur, dark, cream, white, accent, pink, ear, horn, hoof,
                   cloth, cloth_dark, scarf, scarf_alt, beak, quill, mark,
                   white_pat="fur_soft", cream_pat="fur_soft"):
    hexes = [fur, dark, cream, white, accent, pink, ear, horn, hoof, cloth, cloth_dark,
             scarf, scarf_alt, beak, quill, mark]
    pats = ["fur", "fur", cream_pat, white_pat, "fur", "smooth_soft", "fur_soft", "horn",
            "hoof", "knit", "knit", "knit", "knit", "smooth", "fur", "smooth_soft"]
    return {i: (hexes[i], pats[i]) for i in range(16)}


# ---------------------------------------------------------------------
# 6 刺猬：后脑 0 秃区（桃心发际外整片层叠水滴刺），短掌四钝爪 + 尖小爪尖
# ---------------------------------------------------------------------

def build_hedgehog():
    key = "neighbor_hedgehog"
    pal = common_palette(
        fur="8A5239", dark="633925", cream="F7E8CF", white="FBF3E4", accent="A86B42",
        pink="F29A8C", ear="6D3E2F", horn="E8CFA6", hoof="5E3728",
        cloth="4E7564", cloth_dark="395A4C", scarf="E2A93B", scarf_alt="FAEFD8",
        beak="A66B45", quill="955B39", mark="5A3526",
    )
    mb = MeshBuilder()

    # 身体：前胸/肚子是松林绿绒衣，后背与体侧后半是毛皮并长满身体刺
    body_center = Vector((0.0, 0.335, -0.012))
    body_rad = Vector((0.212, 0.198, 0.19))

    def body_slot(_i, _j, p):
        return IDX["cloth"] if p.z > 0.012 + 0.012 * (p.y - 0.3) else IDX["fur"]

    bsec = []
    for y, rx, rz in [(0.125, 0.165, 0.15), (0.14, 0.20, 0.175), (0.20, 0.214, 0.19),
                      (0.29, 0.216, 0.19), (0.38, 0.205, 0.18), (0.46, 0.175, 0.155), (0.52, 0.12, 0.11)]:
        bsec.append((Vector((0, y, -0.012)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz))
    mb.loft_sections(bsec, n=18, bone="Torso", slot=IDX["cloth"], tag="body_coat",
                     slot_fn=lambda i, j, p: (IDX["cloth_dark"] if i in (0, 1) else body_slot(i, j, p)))

    # 身体背刺：完整覆盖后背毛区直到围巾下沿（左右肩部与后腰无裸露光面）
    q_rng = np.random.default_rng(66)
    for row in range(7):
        y_frac = -0.52 + row * 0.20
        cnt = 14 - (row // 3)
        for k in range(cnt):
            u = (k + 0.5 * (row % 2)) / (cnt - 1)
            az = -1.72 + 3.44 * u  # 后半圈及侧后腰全部覆盖（约 ±98°），侧腹不留光毛条
            x_c = math.sin(az) * math.cos(y_frac * 1.05)
            y_c = math.sin(y_frac * 1.15)
            z_c = -math.cos(az) * math.cos(y_frac * 1.05)
            d = Vector((x_c, y_c, z_c)).normalized()
            if d.z > 0.03:
                continue
            p, n = hsurf(body_center, body_rad, d, out=-0.012)
            sweep = Vector((d.x * 0.25, -0.12, -1.0)).normalized()  # 向身体后下方顺毛披覆
            tdir = (n * 0.62 + sweep * 0.72).normalized()
            rsel = (k * 7 + row * 3) % 11
            col = IDX["fur"] if rsel < 4 else (IDX["quill"] if rsel < 8 else (IDX["dark"] if rsel < 10 else IDX["accent"]))
            mb.quill(p, tdir, Vector((0, -0.012, -0.012)), 0.074 + 0.008 * float(q_rng.random()),
                     0.050, 0.028, col, bone="Torso", face_n=n)

    add_neck(mb, 0.44, 0.62, 0.125, 0.11, IDX["fur"], bone="Torso")
    # 围巾与衣服细节
    add_scarf(mb, y=0.525, rx=0.158, rz=0.142, thickness=0.034, hang_side=1, droop=0.016)
    add_buttons(mb, [(0.0, 0.24, 0.183), (0.0, 0.33, 0.181)], radius=0.011)

    # 头部桃心奶脸 + 满覆层叠刺
    hc = Vector((0.0, 0.668, 0.022))
    hr = Vector((0.205, 0.16, 0.19))

    def heart_inside(d, inflate=0.0):
        if d.z < 0.12:
            return False
        crown = 0.35 + 0.15 * math.sin(4.6 * abs(d.x)) - 0.55 * d.x * d.x + inflate
        side_lim = 0.66 + inflate - 0.12 * max(0.0, -d.y)
        return (d.y < crown and abs(d.x) < side_lim and d.y > -0.70 - inflate * 0.5)

    def head_slot(d):
        return IDX["cream"] if heart_inside(d, 0.0) else IDX["fur"]

    mb.face_kind = "hedgehog"
    mb.ellipsoid(hc, hr, n=20, k=8, bone="Head", slot=DIRECT_UV, tag="head")
    # 微鼓小尖吻
    mb.ellipsoid(Vector((0.0, 0.632, 0.192)), (0.068, 0.050, 0.052), n=10, k=4,
                 bone="Head", slot=IDX["cream"], tag="muzzle")
    add_eyes(mb, hc, hr, [Vector((-0.29, 0.06, 1.0)), Vector((0.29, 0.06, 1.0))], size=(0.020, 0.024, 0.017))
    mb.ellipsoid(Vector((0.0, 0.642, 0.236)), (0.022, 0.018, 0.018), n=10, k=4, bone="Head", slot=GLOSS, tag="nose")
    add_smile(mb, Vector((0.0, 0.615, 0.20)), Vector((0.06, 0.05, 0.045)), mouth_y=-0.32, width_dir=0.55, drop=0.35, radius=0.0032)

    # 圆耳从头刺里探出（先定耳根位置，刺群避开）
    ear_centers = []
    for s in (-1.0, 1.0):
        ec = Vector((s * 0.172, 0.715, 0.022))
        ear_centers.append(ec)
        basis = basis_from_z(Vector((s * 0.55, 0.15, 0.82)))
        mb.ellipsoid(ec, (0.040, 0.048, 0.024), n=10, k=3, bone="Head", slot=IDX["ear"], rot=basis, tag="ears")
        mb.ellipsoid(ec + basis @ Vector((0, 0, 0.018)), (0.025, 0.030, 0.012), n=8, k=2,
                     bone="Head", slot=IDX["pink"], rot=basis, tag="ears")

    # 头部毛刺：极角 arc 从桃心发际到后脑勺 (2.99 rad)，覆盖枕部与后脑下部
    counts = [20, 22, 22, 21, 20, 18, 17, 15, 13, 10, 7, 5]
    for ring_i, cnt in enumerate(counts):
        frac = ring_i / (len(counts) - 1)
        for j in range(cnt):
            a = 2.0 * math.pi * (j + 0.45 * ring_i + 0.1 * math.sin(j * 3.7 + ring_i)) / cnt
            # a=0 对应 +Y 顶，cos(a)>0 为上半圈
            edge = 1.14 - 0.38 * max(0.0, math.cos(a)) + 0.05 * math.cos(4.0 * a)
            arc = edge + (2.99 - edge) * frac + 0.018 * math.sin(j * 2.3 + ring_i)
            d = Vector((math.sin(arc) * math.sin(a), math.sin(arc) * math.cos(a), math.cos(arc)))
            # 不侵入桃心脸（留一圈安全边）与底部颈圈以下、耳朵位置
            if heart_inside(d, inflate=0.11):
                continue
            if d.y < -0.56:
                continue
            near_ear = False
            for s in (-1.0, 1.0):
                ed = Vector((s * 0.84, 0.36, 0.08)).normalized()
                if d.normalized().dot(ed) > 0.955:
                    near_ear = True
            if near_ear:
                continue
            p, n = hsurf(hc, hr, d, out=-0.012)
            # 全部刺尖向后披梳（后脑向正后下方，头顶刘海向后盖），不再竖成莫西干
            back_comb = Vector((d.x * 0.38, d.y * 0.12 - 0.08, -1.0)).normalized()
            tdir = (n * 0.48 + back_comb * 0.85).normalized()
            length = (0.072 + 0.010 * math.sin(j * 1.9 + ring_i)) * (0.76 if ring_i >= 10 else 1.0)
            width = 0.052 * (0.92 + 0.12 * math.cos(j * 2.7))
            rsel = (j * 3 + ring_i * 5) % 10
            col = IDX["fur"] if rsel < 4 else (IDX["quill"] if rsel < 8 else IDX["dark"])
            mb.quill(p, tdir, back_comb * 0.010, length, width, 0.028, col, bone="Head", face_n=n)

    # 袖子与短掌：一整块四圆趾弧前掌 + 四枚浅色小爪尖（6 面体小锥，非球堆）
    for s in (-1.0, 1.0):
        bone = "PawL" if s < 0 else "PawR"
        arm_pts = [(s * 0.18, 0.45, 0.01, 0.056), (s * 0.215, 0.41, 0.035, 0.056),
                   (s * 0.235, 0.365, 0.065, 0.048), (s * 0.242, 0.335, 0.085, 0.043)]
        add_sleeves(mb, [(bone, arm_pts)], n=8)
        psec = []
        pc = Vector((s * 0.25, 0.30, 0.105))
        for t, r1, r2, dy, dz in [(0.0, 0.032, 0.030, 0.012, -0.016), (0.35, 0.043, 0.040, 0.0, 0.0),
                                  (0.75, 0.044, 0.041, -0.014, 0.022), (1.0, 0.034, 0.031, -0.022, 0.036)]:
            psec.append((pc + Vector((0, dy, dz)), Vector((1, 0, 0)), Vector((0, 0, 1)), r1, r2))

        def four_toe_mod(i, j, th):
            front = max(0.0, math.cos(th)) ** 2
            # 四个趾丘：theta 在 -0.75,-0.25,0.25,0.75 附近凸起
            return 1.0 + 0.13 * front * math.cos(th * 8.0)

        mb.loft_sections(psec, n=12, bone=bone, slot=IDX["fur"], tag="paws", mod_fn=four_toe_mod)
        for off in (-0.025, -0.0085, 0.0085, 0.025):
            c0 = pc + Vector((s * off, -0.022, 0.038))
            mb.quill(c0, Vector((0, -0.18, 1)), Vector(), 0.017, 0.011, 0.009, IDX["horn"], bone=bone, tag="claws")

    # 脚：棕褐圆胖脚掌带四趾丘与浅色小爪，平底 y=0
    for s in (-1.0, 1.0):
        bone = "FootL" if s < 0 else "FootR"
        fx = s * 0.095
        fsec = []
        for y, rx, rz, zc in [(0.0, 0.052, 0.075, 0.028), (0.012, 0.058, 0.082, 0.028),
                              (0.042, 0.056, 0.078, 0.026), (0.082, 0.048, 0.064, 0.02), (0.14, 0.04, 0.045, 0.008)]:
            fsec.append((Vector((fx, y, zc)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz))

        def toe_mod(i, j, th):
            front = max(0.0, math.cos(th)) ** 2
            return 1.0 + 0.10 * front * math.cos(th * 8.0)

        mb.loft_sections(fsec, n=12, bone=bone, slot=IDX["hoof"], tag="feet", mod_fn=toe_mod)
        for off in (-0.03, -0.01, 0.01, 0.03):
            b0 = Vector((fx + off, 0.024, 0.096))
            mb.quill(b0, Vector((0, -0.2, 1)), Vector(), 0.02, 0.012, 0.01, IDX["horn"], bone=bone, tag="claws")

    # 小短尾
    mb.ellipsoid(Vector((0.0, 0.20, -0.205)), (0.036, 0.030, 0.04), n=8, k=3, bone="Tail", slot=IDX["fur"], tag="tail")

    rig = dict(hip_y=0.22, neck_y=0.52, crown_y=0.84, shoulder=(0.19, 0.45, 0.01), wrist=(0.25, 0.30, 0.11),
               foot=(0.095, 0.08, 0.02), tail_root=(0, 0.20, -0.19), tail_tip=(0, 0.23, -0.25))
    return key, pal, mb, rig, 0.90


# ---------------------------------------------------------------------
# 7 绵羊：连续卷毛帽 + 立体 C 卷毛簇，羊毛脚踝 + 浅咖双瓣小蹄
# ---------------------------------------------------------------------

def wool_lock(mb: MeshBuilder, root: Vector, axis_dir: Vector, face_n: Vector, size=0.05, radius=0.019, slot=None, bone="Head"):
    """向外鼓出的 3D 环形卷毛钩：卷弧在切向 u 与外法线 n 平面内，肉眼可见一圈圈立体卷毛。"""
    slot = IDX["white"] if slot is None else slot
    n = face_n.normalized()
    u = (axis_dir - n * axis_dir.dot(n)).normalized()  # 贴头皮向下的切向
    side = u.cross(n).normalized()
    pts = [
        root - n * (size * 0.34),                                  # 深埋发根进毛底，不悬空
        root + u * (size * 0.16) + n * (size * 0.36),              # 外鼓起点
        root + u * (size * 0.58) + n * (size * 0.44) + side * (size * 0.08),  # 卷环底弧
        root + u * (size * 0.66) + n * (size * 0.10) + side * (size * 0.14),  # 回卷圆尖
    ]
    r = radius
    radii = [r * 0.95, r * 1.12, r * 1.0, r * 0.68]  # 饱满圆头卷尖，不收成细针
    mb.tube(pts, radii, n=5, bone=bone, slot=slot, tag="wool_locks",
            up_hint=n, squash=0.95, cap_start=False, cap_end=True)


def add_neck(mb: MeshBuilder, y0: float, y1: float, r0: float, r1: float, slot: int, bone="Head"):
    """填充围巾内圈的短颈段，防止俯视角看到空心黑洞。"""
    secs = [
        (Vector((0, y0, 0.01)), Vector((1, 0, 0)), Vector((0, 0, 1)), r0, r0 * 0.95),
        (Vector((0, 0.5 * (y0 + y1), 0.01)), Vector((1, 0, 0)), Vector((0, 0, 1)), (r0 + r1) * 0.5, (r0 + r1) * 0.48),
        (Vector((0, y1, 0.012)), Vector((1, 0, 0)), Vector((0, 0, 1)), r1, r1 * 0.95),
    ]
    mb.loft_sections(secs, n=12, bone=bone, slot=slot, tag="neck", cap_start=False, cap_end=False)


PENGUIN_PROFILE = [
    (0.055, 0.135, 0.125, 0.0), (0.095, 0.198, 0.175, 0.0), (0.16, 0.242, 0.208, 0.0),
    (0.24, 0.248, 0.214, 0.0), (0.34, 0.232, 0.204, 0.002), (0.44, 0.214, 0.19, 0.005),
    (0.53, 0.204, 0.184, 0.008), (0.62, 0.196, 0.18, 0.012), (0.70, 0.180, 0.164, 0.012),
    (0.77, 0.138, 0.128, 0.01), (0.808, 0.075, 0.075, 0.008),
]


def penguin_profile_arrays():
    arr = np.array(PENGUIN_PROFILE, dtype=np.float64)
    return arr[:, 0], arr[:, 1], arr[:, 2], arr[:, 3]


def build_sheep():
    key = "neighbor_sheep"
    pal = common_palette(
        fur="EFC693", dark="7C5236", cream="F7EBD6", white="F6EFE2", accent="D9AC7F",
        pink="FBC79F", ear="D9AC7F", horn="B48352", hoof="A97E5A",
        cloth="B4544C", cloth_dark="8A3C36", scarf="4F7B6D", scarf_alt="F4E5C9",
        beak="D9AC7F", quill="EBDFC8", mark="5B3E2E", white_pat="wool",
    )
    mb = MeshBuilder()

    # 蔓越莓针织小开衫闭合包裹圆胖躯干（去掉了像白围裙的前襟白块），领口与肩头探出立体羊毛卷
    rows = [(0.14, 0.0, 0.0, 0.228, 0.212), (0.16, 0.0, 0.0, 0.238, 0.22),
            (0.22, 0.0, 0.0, 0.246, 0.228), (0.30, 0.0, 0.0, 0.244, 0.224),
            (0.38, 0.0, 0.0, 0.228, 0.21), (0.45, 0.0, 0.0, 0.19, 0.176)]
    secs = [(Vector((x, y, z)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz) for y, x, z, rx, rz in rows]

    def vest_slot(i, j, pt):
        if i in (0, 4):
            return IDX["cloth_dark"]
        if i == 2:
            return IDX["scarf_alt"]  # 费尔岛提花奶白横纹
        return IDX["cloth"]

    mb.loft_sections(secs, n=20, bone="Torso", slot=IDX["cloth"], tag="vest", slot_fn=vest_slot,
                     mod_fn=lambda i, j, th: 1.0 + (0.025 * math.cos(th * 8.0) if i == 0 else 0.0))
    add_buttons(mb, [(0.0, 0.23, 0.23), (0.0, 0.34, 0.216)], radius=0.011, slot=IDX["horn"])
    add_neck(mb, 0.42, 0.60, 0.145, 0.12, IDX["white"], bone="Head")

    # 围巾（低一圈，让颈部羊毛领露出来）
    add_scarf(mb, y=0.515, rx=0.156, rz=0.148, thickness=0.032, hang_side=-1, droop=0.014)

    # 米色小圆脸 + 脸外整圈起伏卷毛头皮（同一个头网格直接分材质与绒面鼓包，不叠第二层头壳）
    hc = Vector((0.0, 0.715, 0.042))
    hr = Vector((0.162, 0.156, 0.156))

    def face_open(d):
        hairline = 0.46 - 0.34 * d.x * d.x
        return d.z > 0.22 and abs(d.x) < 0.66 and d.y < hairline and d.y > -0.74

    def wool_scalp_deform(lp, d):
        # 毛帽区域（发际线以上及侧后脑）做连续卷毛起伏，发际边缘干净
        hair_dist = (0.46 - 0.34 * d.x * d.x) - d.y
        side_w = smoothstep(0.55, 0.75, abs(d.x))
        back_w = 1.0 - smoothstep(0.15, 0.35, d.z)
        top_w = smoothstep(0.02, 0.12, hair_dist)
        face_w = max(top_w * (1.0 - side_w * 0.0), back_w, side_w) if d.z > -0.2 else 1.0
        face_w = clamp(face_w, 0.0, 1.0)
        curls = math.sin(d.x * 13.0 + d.y * 7.0) * math.sin(d.z * 12.0 - d.x * 5.0) + 0.6 * math.cos(d.y * 15.0 + d.z * 9.0)
        return lp * (1.0 + 0.042 * curls * face_w)

    mb.face_kind = "sheep"
    mb.ellipsoid(hc, hr, n=20, k=8, bone="Head", slot=DIRECT_UV,
                 deform_fn=wool_scalp_deform, tag="head")
    add_eyes(mb, hc, hr, [Vector((-0.34, 0.10, 1.0)), Vector((0.34, 0.10, 1.0))], size=(0.020, 0.024, 0.017))
    nose_p, _ = hsurf(hc, hr, Vector((0, -0.10, 1.0)), out=0.006)
    mb.ellipsoid(nose_p, (0.021, 0.013, 0.014), n=10, k=3, bone="Head", slot=GLOSS, tag="nose")
    add_smile(mb, hc, hr, mouth_y=-0.25, width_dir=0.14, drop=0.04, philtrum_from=nose_p + Vector((0, -0.01, 0)), radius=0.0032)

    # 立体外鼓 C 卷毛簇：沿真实表面法线向外鼓出，发际 8 + 头顶 4 + 侧鬓 4 + 后脑枕部 6 = 22 簇
    def add_head_lock(d, u_dir, size=0.06, radius=0.018, out=0.004):
        rt, sn = hsurf(hc, hr, d, out=out)
        wool_lock(mb, rt, u_dir, sn, size=size, radius=radius)

    for i in range(7):
        u = i / 6.0
        x_d = -0.50 + 1.00 * u
        y_h = 0.50 - 0.34 * x_d * x_d
        d = Vector((x_d, y_h, math.sqrt(max(0.05, 1.0 - x_d * x_d - y_h * y_h)))).normalized()
        add_head_lock(d, Vector((x_d * 0.35, -1.0, 0.25)), size=0.062, radius=0.017, out=0.004)
    for i in range(4):
        az = -0.85 + i * 0.56
        d = Vector((math.sin(az), 0.95, math.cos(az) * 0.28)).normalized()
        add_head_lock(d, Vector((math.sin(az) * 0.3, -0.4, -0.8)), size=0.06, radius=0.018, out=0.004)
    for s in (-1.0, 1.0):
        for k in range(2):
            d = Vector((s * 0.88, 0.30 - 0.22 * k, 0.32 - 0.16 * k)).normalized()
            add_head_lock(d, Vector((s * 0.2, -1.0, 0.1)), size=0.06, radius=0.018, out=0.004)
        for k in range(3):
            d = Vector((s * (0.18 + 0.28 * k), 0.24 - 0.24 * k, -0.94)).normalized()
            add_head_lock(d, Vector((s * 0.1, -1.0, -0.2)), size=0.058, radius=0.018, out=0.006)

    # 领口前胸露出的圆润小卷毛（Torso 骨）左右对称 2 簇点缀在围巾上方
    for i, ang in enumerate((-0.55, 0.55)):
        root_c = Vector((0.125 * math.sin(ang), 0.535, 0.122 * math.cos(ang) + 0.01))
        n_out = Vector((math.sin(ang), 0.25, math.cos(ang))).normalized()
        wool_lock(mb, root_c, Vector((0, -1.0, 0.1)), n_out, size=0.048, radius=0.016, bone="Torso")

    # 下垂小耳（奶油粉内耳）
    for s in (-1.0, 1.0):
        ec = Vector((s * 0.205, 0.715, 0.055))
        basis = basis_from_z(Vector((s * 0.35, 0.1, 0.93)), y_hint=Vector((s * 0.85, -0.5, 0.0)))
        # 沿外下方向拉长的椭圆耳片
        u_ear = Vector((s * 0.84, -0.48, 0.22)).normalized()
        n_ear = Vector((s * 0.25, 0.1, 0.96)).normalized()
        rot = basis_from_z(n_ear, y_hint=u_ear)
        mb.ellipsoid(ec + u_ear * 0.035, (0.042, 0.068, 0.020), n=10, k=3, bone="Head", slot=IDX["ear"], rot=rot, tag="ears")
        mb.ellipsoid(ec + u_ear * 0.036 + n_ear * 0.015, (0.027, 0.047, 0.009), n=8, k=2, bone="Head", slot=IDX["pink"], rot=rot, tag="ears")

    # 淡咖小卷羊角（藏在毛团后上方，向后外弯的小卷）
    for s in (-1.0, 1.0):
        pts, rads = [], []
        for i in range(6):
            t = i / 5.0
            ang = -0.4 + t * 4.4
            x = s * (0.125 + 0.036 * math.sin(ang) + 0.03 * t)
            y = 0.855 + 0.032 * math.cos(ang) + 0.01 * t
            z = 0.015 - 0.085 * t + 0.02 * math.cos(ang)
            pts.append(Vector((x, y, z)))
            rads.append(0.020 * (1.0 - 0.68 * t) + 0.002)
        mb.tube(pts, rads, n=6, bone="Head", slot=IDX["horn"], tag="horns")

    # 袖子与羊蹄手：毛茸腕口下分成两瓣的小前蹄
    for s in (-1.0, 1.0):
        bone = "PawL" if s < 0 else "PawR"
        arm_pts = [(s * 0.185, 0.44, 0.01, 0.055), (s * 0.225, 0.405, 0.035, 0.052),
                   (s * 0.242, 0.365, 0.062, 0.046), (s * 0.248, 0.345, 0.075, 0.043)]
        add_sleeves(mb, [(bone, arm_pts)], n=10)
        # 腕部羊毛绒圈
        wc = Vector((s * 0.25, 0.328, 0.088))
        mb.ellipsoid(wc, (0.039, 0.030, 0.039), n=8, k=2, bone=bone, slot=IDX["white"], tag="paw_wool")
        hoof_pair(mb, Vector((s * 0.25, 0.272, 0.102)), Vector((0, 0, 1)), Vector((0, 1, 0)),
                  half_w=0.062, length=0.08, height=0.056, hoof_slot=IDX["hoof"], bone=bone, sharpness=0.75)

    # 毛茸小腿 + 浅咖双瓣小蹄（足底 y=0）
    for s in (-1.0, 1.0):
        bone = "FootL" if s < 0 else "FootR"
        fx = s * 0.092
        lsec = []
        for y, r in [(0.035, 0.036), (0.10, 0.045), (0.17, 0.048), (0.24, 0.05)]:
            lsec.append((Vector((fx, y, 0.012)), Vector((1, 0, 0)), Vector((0, 0, 1)), r, r * 1.05))

        def leg_mod(i, j, th):
            return 1.0 + 0.06 * math.sin(th * 6.0 + i * 1.7)

        mb.loft_sections(lsec, n=10, bone=bone, slot=IDX["white"], tag="legs", mod_fn=leg_mod)
        hoof_pair(mb, Vector((fx, 0.0, 0.026)), Vector((0, 0, 1)), Vector((0, 1, 0)),
                  half_w=0.096, length=0.12, height=0.06, hoof_slot=IDX["hoof"], bone=bone, sharpness=0.72, tag="feet")

    # 小羊毛卷尾：完整露在背心后摆之外的蓬松小卷尾（不半埋进衣服里）
    tc = Vector((0.0, 0.295, -0.252))
    mb.ellipsoid(tc, (0.044, 0.048, 0.04), n=8, k=3, bone="Tail", slot=IDX["white"], tag="tail")
    for k in range(2):
        ang = -0.45 + k * 0.9
        wool_lock(mb, tc + Vector((math.sin(ang) * 0.024, 0.01, -0.026)), Vector((0, -0.5, -0.8)),
                  Vector((math.sin(ang), 0.2, -1.0)), size=0.036, radius=0.013, bone="Tail")

    rig = dict(hip_y=0.24, neck_y=0.51, crown_y=0.90, shoulder=(0.19, 0.44, 0.01), wrist=(0.25, 0.30, 0.09),
               foot=(0.092, 0.08, 0.01), tail_root=(0, 0.29, -0.24), tail_tip=(0, 0.33, -0.29))
    return key, pal, mb, rig, 1.00


# ---------------------------------------------------------------------
# 8 浣熊：黑眼罩 + 奶油眉吻 + 奶边圆耳 + 侧颊毛簇 + 五指细爪 + 色环蓬尾
# ---------------------------------------------------------------------

def build_raccoon():
    key = "neighbor_raccoon"
    pal = common_palette(
        fur="968578", dark="4A3E3E", cream="F3E8D4", white="FBF4E7", accent="B7A899",
            pink="EA9B90", ear="6E6460", horn="EAD6B8", hoof="3A3032",
        cloth="A6463B", cloth_dark="7C3029", scarf="DDAE4B", scarf_alt="F6EAD2",
        beak="B7A899", quill="6E6058", mark="352B2D",
    )
    pal[IDX["accent"]] = ("D8CCBC", "fur")  # 浣熊尾浅环柔和灰米色，尾巴浅环与白眉用 accent/cream 区分
    mb = MeshBuilder()

    # 莓红针织毛衣 + 奶白雪花/横纹 + 深下摆罗纹 + 小口袋
    sweater_body(mb, [
        (0.135, 0.0, 0.0, 0.172, 0.15), (0.145, 0.0, 0.0, 0.20, 0.178),
        (0.175, 0.0, 0.0, 0.214, 0.19), (0.24, 0.0, 0.0, 0.222, 0.196),
        (0.32, 0.0, 0.0, 0.222, 0.195), (0.40, 0.0, 0.0, 0.206, 0.182),
        (0.465, 0.0, 0.0, 0.175, 0.155), (0.515, 0.0, 0.0, 0.125, 0.112),
    ], n=18)
    add_neck(mb, 0.45, 0.62, 0.115, 0.105, IDX["fur"], bone="Torso")

    add_scarf(mb, y=0.522, rx=0.148, rz=0.136, thickness=0.033, hang_side=1, droop=0.014)

    # 灰褐圆头 + 黑眼罩 + 奶油吻与眉斑
    hc = Vector((0.0, 0.665, 0.018))
    hr = Vector((0.208, 0.162, 0.186))

    def mask_slot(d):
        if d.z < 0.15:
            return IDX["fur"]
        # 奶油吻部与下颌
        if d.y < -0.17 + 0.30 * d.x * d.x and abs(d.x) < 0.72:
            return IDX["cream"]
        # 两侧斜挑黑眼罩（沿脸颊向后收）
        ax = abs(d.x)
        dx = ax - 0.34
        dy = d.y - 0.015 - 0.36 * dx
        mask = (dx / 0.33) ** 2 + (dy / 0.205) ** 2 < 1.0
        bridge = abs(d.x) < 0.075 and abs(d.y - 0.02) < 0.065
        if mask or bridge:
            return IDX["dark"]
        # 眼罩上方奶油小眉斑
        brow = ((ax - 0.32) / 0.17) ** 2 + ((d.y - 0.27) / 0.075) ** 2 < 1.0
        return IDX["cream"] if brow else IDX["fur"]

    mb.face_kind = "raccoon"
    mb.ellipsoid(hc, hr, n=20, k=8, bone="Head", slot=DIRECT_UV, tag="head")
    # 微鼓奶白吻部
    mb.ellipsoid(Vector((0, 0.622, 0.182)), (0.072, 0.05, 0.048), n=10, k=4, bone="Head", slot=IDX["cream"], tag="muzzle")
    add_eyes(mb, hc, hr, [Vector((-0.34, 0.025, 1.0)), Vector((0.34, 0.025, 1.0))], size=(0.023, 0.026, 0.018))
    mb.ellipsoid(Vector((0, 0.644, 0.224)), (0.023, 0.016, 0.016), n=10, k=4, bone="Head", slot=GLOSS, tag="nose")
    add_smile(mb, Vector((0.0, 0.618, 0.184)), Vector((0.068, 0.048, 0.046)), mouth_y=-0.28,
              width_dir=0.42, drop=0.30, philtrum_from=(0.0, 0.630, 0.226), radius=0.0034)

    # 圆耳三层：深褐底 + 奶油耳缘环 + 内耳灰片
    for s in (-1.0, 1.0):
        ec = Vector((s * 0.156, 0.806, -0.006))
        nrm = Vector((s * 0.42, 0.32, 0.85)).normalized()
        rot = basis_from_z(nrm)
        mb.ellipsoid(ec, (0.056, 0.058, 0.026), n=10, k=3, bone="Head", slot=IDX["dark"], rot=rot, tag="ears")
        mb.ellipsoid(ec + nrm * 0.018, (0.044, 0.045, 0.012), n=10, k=2, bone="Head", slot=IDX["cream"], rot=rot, tag="ears")
        mb.ellipsoid(ec + nrm * 0.027, (0.026, 0.027, 0.010), n=8, k=2, bone="Head", slot=IDX["ear"], rot=rot, tag="ears")
        # 侧颊柔毛短撮（顺着颌骨向后下方贴颊收，不横戳成尖针）
        for k in range(2):
            r0 = Vector((s * 0.182, 0.63 - 0.038 * k, 0.075 - 0.015 * k))
            r1 = Vector((s * 0.218, 0.602 - 0.042 * k, 0.035 - 0.02 * k))
            r2 = Vector((s * 0.232, 0.585 - 0.045 * k, 0.0 - 0.02 * k))
            mb.tube([r0, r1, r2], [0.024, 0.020, 0.006], n=5, bone="Head", slot=IDX["fur"], tag="cheek_ruff", cap_start=False)

    # 紧凑圆润蓬尾：贴着臀后向上弯的逗号尾，浅环用柔和灰米 accent，圆钝尾尖
    p0, p1, p2, p3 = Vector((0, 0.26, -0.19)), Vector((0.03, 0.20, -0.36)), Vector((0.07, 0.44, -0.44)), Vector((0.05, 0.53, -0.34))
    tail_pts, tail_r = [], []
    m_tail = 15
    for i in range(m_tail):
        t = i / (m_tail - 1)
        tail_pts.append(bezier(p0, p1, p2, p3, t))
        r = 0.064 + 0.030 * math.sin(math.pi * min(1.0, t * 1.15))
        if t > 0.72:
            r *= math.sqrt(max(0.06, 1.0 - ((t - 0.72) / 0.28) ** 2))  # 圆头收尾
        tail_r.append((r, r * 0.95))

    def tail_band_slot(i, _j, _pt):
        t = (i + 0.5) / (m_tail - 1)
        if t > 0.86:
            return IDX["dark"]
        band = int(t * 6.4)
        return IDX["accent"] if band % 2 == 1 else IDX["dark"]

    mb.tube(tail_pts, tail_r, n=12, bone="Tail", slot=IDX["dark"], tag="tail",
            squash=1.0, slot_fn=tail_band_slot, up_hint=Vector((0, 1, 0)))

    # 细长五指爪（一根五指分管带深色指尖段 + 掌心肉垫色块）
    for s in (-1.0, 1.0):
        bone = "PawL" if s < 0 else "PawR"
        arm_pts = [(s * 0.19, 0.455, 0.01, 0.056), (s * 0.235, 0.415, 0.035, 0.054),
                   (s * 0.26, 0.37, 0.06, 0.046), (s * 0.268, 0.345, 0.075, 0.042)]
        add_sleeves(mb, [(bone, arm_pts)], n=10)
        pc = Vector((s * 0.278, 0.315, 0.10))
        mb.ellipsoid(pc, (0.040, 0.044, 0.032), n=10, k=3, bone=bone, slot=IDX["fur"],
                     slot_fn=lambda d: IDX["mark"] if d.x * s < -0.45 else IDX["fur"], tag="paws")
        xs = [-0.030, -0.015, 0.0, 0.015, 0.030]
        lens = [0.026, 0.034, 0.037, 0.033, 0.025]
        for fi, (xo, fl) in enumerate(zip(xs, lens)):
            b0 = pc + Vector((s * xo, -0.018, 0.020))
            mid = b0 + Vector((s * (xo * 0.1 - 0.002), -fl * 0.42, fl * 0.30))
            t0 = b0 + Vector((s * (xo * 0.15 - 0.006), -fl * 0.85, fl * 0.58))
            mb.tube([b0, mid, t0], [0.010, 0.009, 0.005], n=5, bone=bone, slot=IDX["fur"], tag="fingers",
                    cap_start=False, slot_fn=lambda bi, j, pt: IDX["mark"] if bi == 1 else IDX["fur"])

    # 后脚：浣熊长跖行足 + 五根细长脚趾（趾尖深色段一体完成）
    for s in (-1.0, 1.0):
        bone = "FootL" if s < 0 else "FootR"
        fx = s * 0.096
        fsec = []
        for y, rx, rz, zc in [(0.0, 0.052, 0.088, 0.032), (0.012, 0.058, 0.096, 0.034),
                              (0.036, 0.054, 0.088, 0.030), (0.08, 0.045, 0.062, 0.018), (0.14, 0.04, 0.045, 0.005)]:
            fsec.append((Vector((fx, y, zc)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz))
        mb.loft_sections(fsec, n=10, bone=bone, slot=IDX["dark"], tag="feet")
        # 五趾扇形排开（2 段管 + 尖爪）
        for ti in range(5):
            off = (ti - 2) * 0.019
            b0 = Vector((fx + off * 0.8, 0.018, 0.112))
            t0 = Vector((fx + off * 1.25, 0.010, 0.146 - abs(off) * 0.6))
            mb.tube([b0, t0 + Vector((0, 0.001, 0.008))], [0.010, 0.006], n=5, bone=bone, slot=IDX["hoof"], tag="toes",
                    slot_fn=lambda bi, j, pt: IDX["mark"] if bi == 0 else IDX["hoof"])

    rig = dict(hip_y=0.22, neck_y=0.52, crown_y=0.88, shoulder=(0.19, 0.455, 0.01), wrist=(0.275, 0.315, 0.10),
               foot=(0.096, 0.07, 0.02), tail_root=(0, 0.26, -0.19), tail_tip=(0.05, 0.53, -0.34))
    return key, pal, mb, rig, 0.98


# ---------------------------------------------------------------------
# 9 企鹅：严格 0.85m 小巧比例，白脸白肚皮、分层橘喙、羽尖翅膀、三趾连蹼掌
# ---------------------------------------------------------------------

def build_penguin():
    key = "neighbor_penguin"
    pal = common_palette(
        fur="34486A", dark="23334D", cream="FAF7EE", white="FFFDF8", accent="6C85A8",
        pink="F5A292", ear="34486A", horn="B86B2D", hoof="B86B2D",
        cloth="3F7568", cloth_dark="2C584E", scarf="C6544B", scarf_alt="FBF0DC",
        beak="EA8A38", quill="2B3E5C", mark="D97C2C",
    )
    mb = MeshBuilder()

    # 一体化圆胖蛋形身头（总高精确 0.85m；白脸白肚皮用 FaceMat 平滑绘制，无多边形阶梯边）
    profile = PENGUIN_PROFILE
    secs = [(Vector((0, y, zc)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz) for y, rx, rz, zc in profile]
    mb.face_kind = "penguin"
    mb.loft_sections(secs, n=24, bone="Torso", slot=DIRECT_UV, tag="body")
    # 头部区域加权给 Head 骨（y>0.53 用 Head，0.48..0.53 平滑过渡由重叠不撕裂保证）
    for i in range(len(mb.vbone)):
        p = mb.verts[i]
        if mb.vbone[i] == "Torso" and p.y > 0.505:
            mb.vbone[i] = "Head"

    # 松绿短款针织小背心：尺寸严格按身头轮廓外扩 1.6cm，杜绝身体白肚皮从背心穿出三角
    py_arr, prx_arr, prz_arr, pzc_arr = penguin_profile_arrays()

    def body_radii_at(yv):
        rx_v = float(np.interp(yv, py_arr, prx_arr))
        rz_v = float(np.interp(yv, py_arr, prz_arr))
        zc_v = float(np.interp(yv, py_arr, pzc_arr))
        return rx_v, rz_v, zc_v

    vest_rows = []
    for vy in (0.105, 0.118, 0.16, 0.22, 0.28, 0.33, 0.35):
        brx, brz, bzc = body_radii_at(vy)
        vest_rows.append((vy, brx + 0.016, brz + 0.016, bzc))
    vsec = [(Vector((0.0, y, bzc)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz) for y, rx, rz, bzc in vest_rows]

    def vest_slot(i, j, pt):
        if i in (0, 6):
            return IDX["cloth_dark"]
        if i == 4:
            return IDX["scarf"]  # 细红针织条纹呼应红围巾，不再用白条糊住白肚皮
        return IDX["cloth"]

    mb.loft_sections(vsec, n=20, bone="Torso", slot=IDX["cloth"], tag="vest", slot_fn=vest_slot)
    add_buttons(mb, [(0.0, 0.20, body_radii_at(0.20)[1] + 0.019), (0.0, 0.27, body_radii_at(0.27)[1] + 0.019)],
                radius=0.010, slot=IDX["horn"])

    # 红色条纹针织围巾 + 垂尾穗子
    add_scarf(mb, y=0.485, rx=0.19, rz=0.176, thickness=0.031, hang_side=-1, droop=0.012)

    # 左侧背心小雪花绣纹贴在背心胸前弧面上（贴合不漂浮）
    sx0, sy0 = -0.115, 0.20
    brx_s, brz_s, bzc_s = body_radii_at(sy0)
    vrx_s, vrz_s = brx_s + 0.016, brz_s + 0.016
    sz0 = bzc_s + vrz_s * math.sqrt(max(0.05, 1.0 - (sx0 / vrx_s) ** 2)) + 0.003
    sc = Vector((sx0, sy0, sz0))
    for k in range(3):
        ang = math.pi * k / 3.0
        d = Vector((math.cos(ang), math.sin(ang), 0.0)) * 0.028
        mb.tube([sc - d, sc + d], [0.0038, 0.0038], n=4, bone="Torso", slot=IDX["white"], tag="snowflake")

    # 分层小橘喙（上喙、下喙、微笑缝三线清晰，侧面也能看见厚度）
    b_rot_up = basis_from_z(Vector((0, 0.16, 1)))
    b_rot_dn = basis_from_z(Vector((0, -0.12, 1)))
    mb.ellipsoid(Vector((0, 0.624, 0.196)), (0.054, 0.020, 0.040), n=12, k=4, bone="Head", slot=IDX["beak"], rot=b_rot_up, tag="beak")
    mb.ellipsoid(Vector((0, 0.603, 0.192)), (0.046, 0.015, 0.035), n=12, k=4, bone="Head", slot=IDX["mark"], rot=b_rot_dn, tag="beak")
    mb.ellipsoid(Vector((0, 0.612, 0.218)), (0.034, 0.004, 0.018), n=10, k=2, bone="Head", slot=IDX["dark"], tag="beak")

    # 豆豆眼（略大更萌）+ 奶白高光 + 白脸上粉腮红
    add_eyes(mb, Vector((0, 0.642, 0.012)), Vector((0.196, 0.155, 0.182)),
             [Vector((-0.32, 0.06, 1.0)), Vector((0.32, 0.06, 1.0))], size=(0.022, 0.026, 0.016))


    # 额顶一小撮羽毛（5 片圆润羽簇，最高点之后统一缩放到精确 0.85m）
    tuft_root = Vector((0, 0.802, 0.02))
    mb.ellipsoid(tuft_root, (0.042, 0.018, 0.036), n=8, k=3, bone="Head", slot=IDX["fur"], tag="tuft")
    tuft_dirs = [Vector((0, 0.95, 0.3)), Vector((-0.5, 0.85, -0.1)), Vector((0.5, 0.85, -0.1)),
                 Vector((-0.25, 0.92, 0.35)), Vector((0.25, 0.92, 0.35))]
    for k, td in enumerate(tuft_dirs):
        u = td.normalized()
        p_end = tuft_root + u * (0.062 - 0.006 * (k % 2))
        mb.tube([tuft_root, (tuft_root + p_end) * 0.5, p_end], [0.018, 0.018, 0.006], n=6,
                bone="Head", slot=IDX["dark"] if k % 2 == 1 else IDX["fur"], tag="tuft", squash=0.75)

    # 翅膀（PawL/PawR）：深青扁平桨形翅膀，外深内浅带奶油内缘与三枚圆羽尖
    for s in (-1.0, 1.0):
        bone = "PawL" if s < 0 else "PawR"
        # 水平截面中心从上到下微向外下方弯：薄 x 厚、宽 z 弦
        wing_rows = [
            (0.455, 0.212, 0.012, 0.024, 0.058), (0.42, 0.232, 0.016, 0.028, 0.078),
            (0.36, 0.252, 0.022, 0.030, 0.090), (0.30, 0.266, 0.03, 0.029, 0.088),
            (0.245, 0.272, 0.04, 0.024, 0.072), (0.205, 0.268, 0.05, 0.016, 0.046),
            (0.182, 0.262, 0.058, 0.007, 0.018),
        ]
        wsec = [(Vector((s * cx, y, z)), Vector((1, 0, 0)), Vector((0, 0, 1)), r1, r2)
                for y, cx, z, r1, r2 in wing_rows]

        def wslot(i, j, pt, s=s):
            # 靠身体内侧（|x| 较小）露出一条奶白内翼缘
            return IDX["cream"] if (pt.x * s < 0.222 and i < 5) else (IDX["dark"] if i < 2 else IDX["fur"])

        mb.loft_sections(wsec, n=14, bone=bone, slot=IDX["fur"], tag="wings", slot_fn=wslot)

    # 短腿 + 橙色三趾连蹼掌（前弧两道浅凹口出三瓣圆趾，平底 y=0）
    for s in (-1.0, 1.0):
        bone = "FootL" if s < 0 else "FootR"
        fx = s * 0.088
        mb.tube([Vector((fx, 0.04, 0.01)), Vector((fx, 0.10, 0.008)), Vector((fx, 0.145, 0.006))],
                [0.032, 0.028, 0.032], n=8, bone=bone, slot=IDX["dark"], tag="legs")
        foot_prof = [
            (0.0, 0.062, 0.096, 0.036), (0.008, 0.066, 0.10, 0.036), (0.024, 0.066, 0.10, 0.036),
            (0.042, 0.062, 0.094, 0.035), (0.056, 0.052, 0.08, 0.034), (0.066, 0.032, 0.052, 0.03),
        ]
        fsec = [(Vector((fx, y, zc)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz) for y, rx, rz, zc in foot_prof]

        def web_mod(i, j, th):
            p = abs((th + math.pi) % (2 * math.pi) - math.pi)
            # 正前 th=0 -> 三道圆趾两浅凹口
            f = 1.0 - 0.11 * math.exp(-((p - 0.42) / 0.12) ** 2) - 0.05 * math.exp(-((p - 1.15) / 0.2) ** 2)
            return f

        mb.loft_sections(fsec, n=16, bone=bone, slot=IDX["beak"], tag="feet",
                         slot_fn=lambda i, j, pt: IDX["hoof"] if i == 0 else IDX["beak"], mod_fn=web_mod)

    # 短短小尾扇（背后三层羽片感，一片连续带凹口羽尾）
    tsec = []
    for i in range(5):
        t = i / 4.0
        c = Vector((0, 0.145 - 0.035 * t, -0.175 - 0.095 * t))
        tsec.append((c, Vector((1, 0, 0)), Vector((0, 1, 0)), 0.055 * (1 - 0.25 * t), 0.022 * (1 - 0.5 * t)))

    def tail_mod(i, j, th):
        return 1.0 - 0.08 * (0.5 + 0.5 * math.cos(th * 6.0))

    mb.loft_sections(tsec, n=12, bone="Tail", slot=IDX["dark"], tag="tail", mod_fn=tail_mod)

    rig = dict(hip_y=0.20, neck_y=0.47, crown_y=0.84, shoulder=(0.21, 0.45, 0.01), wrist=(0.265, 0.20, 0.05),
               foot=(0.088, 0.06, 0.01), tail_root=(0, 0.145, -0.17), tail_tip=(0, 0.11, -0.27))
    return key, pal, mb, rig, 0.85


# ---------------------------------------------------------------------
# 10 水獭：流线体态 + 低侧小圆耳 + 双鼓奶吻胡须 + 宽扁蹼掌 + 扁宽渐细长尾
# ---------------------------------------------------------------------

def build_otter():
    key = "neighbor_otter"
    pal = common_palette(
        fur="A56941", dark="7E4730", cream="F2D2A8", white="F9E8D0", accent="C4885B",
        pink="EB9C88", ear="D69C6B", horn="F3E4CA", hoof="5E3826",
        cloth="D39A3C", cloth_dark="A97829", scarf="3F7B78", scarf_alt="F5E7CC",
        beak="834B34", quill="8E5838", mark="4B2D1E",
    )
    mb = MeshBuilder()

    # 流线型略收腰毛衣（水獭身形修长不臃肿）
    sweater_body(mb, [
        (0.14, 0.0, 0.0, 0.155, 0.138), (0.15, 0.0, 0.0, 0.186, 0.162),
        (0.18, 0.0, 0.0, 0.196, 0.172), (0.26, 0.0, 0.0, 0.2, 0.174),
        (0.34, 0.0, 0.0, 0.198, 0.172), (0.42, 0.0, 0.0, 0.182, 0.16),
        (0.48, 0.0, 0.0, 0.152, 0.136), (0.52, 0.0, 0.0, 0.112, 0.102),
    ], n=18, slot_stripe=IDX["scarf"])  # 下摆上一道青绿细条纹呼应围巾
    # 颈前一小片奶油胸毛在围巾上方露出（偏前不绕到后脑形成白脖圈）
    mb.ellipsoid(Vector((0, 0.535, 0.115)), (0.095, 0.052, 0.075), n=10, k=3, bone="Torso", slot=IDX["cream"], tag="chest")
    add_neck(mb, 0.44, 0.61, 0.118, 0.105, IDX["fur"], bone="Torso")
    add_scarf(mb, y=0.515, rx=0.14, rz=0.13, thickness=0.03, hang_side=1, droop=0.012)
    add_buttons(mb, [(0.0, 0.24, 0.175), (0.0, 0.32, 0.173)], radius=0.010, slot=IDX["dark"])

    # 流线宽颊头（略扁长、吻部前伸收窄）
    hc = Vector((0.0, 0.675, 0.032))
    hr = Vector((0.186, 0.148, 0.178))

    def head_deform(lp, d):
        # 下部前吻向前延伸，头顶圆润顺滑
        muzzle_push = max(0.0, d.z) * max(0.0, -d.y + 0.25)
        return lp + Vector((0, 0, 0.026 * muzzle_push))

    mb.face_kind = "otter"
    mb.ellipsoid(hc, hr, n=20, k=8, bone="Head", slot=DIRECT_UV, deform_fn=head_deform, tag="head")
    # 奶油双鼓嘴吻（两团小椭圆拼出标志性水獭鼓腮）
    for s in (-1.0, 1.0):
        mc = Vector((s * 0.038, 0.635, 0.202))
        mb.ellipsoid(mc, (0.048, 0.038, 0.04), n=10, k=4, bone="Head", slot=IDX["cream"], tag="muzzle")
        # 两根细胡须向后外弯
        for k in range(2):
            w0 = Vector((s * 0.056, 0.64 - 0.016 * k, 0.222))
            w1 = Vector((s * 0.115, 0.645 - 0.01 * k, 0.228 - 0.012 * k))
            w2 = Vector((s * 0.165, 0.655 - 0.005 * k, 0.205 - 0.02 * k))
            mb.tube([w0, w1, w2], [0.0018, 0.0015, 0.0006], n=3, bone="Head", slot=IDX["mark"], tag="whiskers")

    # 奶油下巴小托
    mb.ellipsoid(Vector((0, 0.603, 0.188)), (0.052, 0.026, 0.03), n=8, k=3, bone="Head", slot=IDX["cream"], tag="chin")
    add_eyes(mb, hc, hr, [Vector((-0.35, 0.16, 1.0)), Vector((0.35, 0.16, 1.0))], size=(0.021, 0.024, 0.017))
    nose_p = Vector((0, 0.662, 0.242))
    mb.ellipsoid(nose_p, (0.023, 0.016, 0.015), n=8, k=3, bone="Head", slot=GLOSS, tag="nose")
    # 嘴线沿两侧鼓腮前表面走，避免被 3D 鼓腮遮挡
    mb.tube([Vector((-0.038, 0.629, 0.230)), Vector((-0.018, 0.617, 0.240)), Vector((0.0, 0.619, 0.243))],
            [0.0026, 0.0038, 0.004], n=4, bone="Head", slot=GLOSS, tag="mouth")
    mb.tube([Vector((0.0, 0.619, 0.243)), Vector((0.018, 0.617, 0.240)), Vector((0.038, 0.629, 0.230))],
            [0.004, 0.0038, 0.0026], n=4, bone="Head", slot=GLOSS, tag="mouth")
    mb.tube([Vector((0, 0.650, 0.252)), Vector((0, 0.621, 0.245))], [0.0032, 0.0036], n=4,
            bone="Head", slot=GLOSS, tag="mouth")

    # 偏低靠侧的小圆耳（深棕外耳 + 奶咖内耳）
    for s in (-1.0, 1.0):
        sp, n = hsurf(hc, hr, Vector((s * 1.0, 0.20, 0.10)), out=0.006)
        nrm = Vector((s * 0.62, 0.2, 0.75)).normalized()
        rot = basis_from_z(nrm)
        mb.ellipsoid(sp, (0.042, 0.040, 0.022), n=10, k=3, bone="Head", slot=IDX["dark"], rot=rot, tag="ears")
        mb.ellipsoid(sp + nrm * 0.016, (0.026, 0.025, 0.01), n=8, k=2, bone="Head", slot=IDX["ear"], rot=rot, tag="ears")

    # 宽扁蹼掌：四指间带蹼的整片曲面 + 小爪尖 + 掌心肉垫
    for s in (-1.0, 1.0):
        bone = "PawL" if s < 0 else "PawR"
        arm_pts = [(s * 0.175, 0.445, 0.015, 0.052), (s * 0.218, 0.405, 0.04, 0.05),
                   (s * 0.24, 0.368, 0.062, 0.045), (s * 0.246, 0.346, 0.075, 0.042)]
        add_sleeves(mb, [(bone, arm_pts)], n=10)
        # 宽扁圆掌：手腕深插袖口 3cm，前缘 4 枚圆趾蹼丘，不是尖叶片
        psec = []
        base_w = Vector((s * 0.247, 0.352, 0.068))
        for t, r1, r2, dy, dz in [(0.0, 0.036, 0.034, 0.0, 0.0), (0.35, 0.044, 0.030, -0.016, 0.020),
                                  (0.75, 0.048, 0.024, -0.034, 0.040), (1.0, 0.040, 0.018, -0.044, 0.050)]:
            psec.append((base_w + Vector((s * 0.004 * t, dy, dz)), Vector((1, 0, 0)), Vector((0, 0, 1)), r1, r2))

        def web_paw_mod(i, j, th):
            front = max(0.0, math.cos(th)) ** 2
            return 1.0 + 0.10 * front * math.cos(th * 8.0)

        mb.loft_sections(psec, n=12, bone=bone, slot=IDX["fur"], tag="paws", mod_fn=web_paw_mod)
        for off in (-0.024, -0.008, 0.008, 0.024):
            c0 = base_w + Vector((s * off, -0.042, 0.056))
            mb.quill(c0, Vector((0, -0.2, 1)), Vector(), 0.013, 0.009, 0.007, IDX["hoof"], bone=bone, tag="claws")

    # 蹼状圆短后脚（四趾浅蹼缘，平底 y=0）+ 短腿
    for s in (-1.0, 1.0):
        bone = "FootL" if s < 0 else "FootR"
        fx = s * 0.09
        mb.tube([Vector((fx, 0.04, 0.01)), Vector((fx, 0.10, 0.006)), Vector((fx, 0.16, 0.0))],
                [0.036, 0.04, 0.044], n=10, bone=bone, slot=IDX["fur"], tag="legs")
        fprof = [(0.0, 0.058, 0.088, 0.032), (0.01, 0.064, 0.096, 0.034), (0.032, 0.062, 0.092, 0.034),
                 (0.055, 0.05, 0.076, 0.03), (0.075, 0.034, 0.05, 0.022)]
        fsec = [(Vector((fx, y, zc)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz) for y, rx, rz, zc in fprof]
        mb.loft_sections(fsec, n=12, bone=bone, slot=IDX["dark"], tag="feet", mod_fn=web_paw_mod)
        for off in (-0.03, -0.01, 0.01, 0.03):
            c0 = Vector((fx + off, 0.018, 0.116))
            mb.quill(c0, Vector((0, -0.2, 1)), Vector(), 0.013, 0.009, 0.007, IDX["hoof"], bone=bone, tag="claws")

    # 招牌扁平长尾：厚尾根、扁尾腹、宽扁圆头桨尾（末端不收成鼠尾针尖）
    root = Vector((0, 0.23, -0.17))
    a = Vector((0.01, 0.14, -0.32))
    c = Vector((0.04, 0.065, -0.46))
    end = Vector((0.11, 0.095, -0.55))
    tail_pts, tail_r = [], []
    for i in range(14):
        t = i / 11.0 if i < 12 else 1.0
        p = bezier(root, a, c, end, t)
        if i >= 12:
            p = p + (end - bezier(root, a, c, end, 0.92)).normalized() * (0.016 if i == 12 else 0.024)
            w = 0.036 if i == 12 else 0.012  # 末端两级收圆，避免平切木板尾尖
        else:
            w = (0.082 - 0.036 * t) * (1.0 - 0.35 * (t ** 8))
        tail_pts.append(p)
        tail_r.append((w, w * 0.62))  # 宽扁截面（上下压扁）
    sections = []
    for i, p in enumerate(tail_pts):
        t_prev = tail_pts[max(0, i - 1)]
        t_next = tail_pts[min(len(tail_pts) - 1, i + 1)]
        tan = (t_next - t_prev).normalized()
        side_ax = tan.cross(Vector((0, 1, 0))).normalized()
        up_ax = side_ax.cross(tan).normalized()
        w, h = tail_r[i]
        sections.append((p, side_ax, up_ax, w, h))
    mb.loft_sections(sections, n=12, bone="Tail", slot=IDX["fur"], tag="tail",
                     slot_fn=lambda i, j, pt: IDX["dark"] if i >= 10 else IDX["fur"])

    rig = dict(hip_y=0.23, neck_y=0.51, crown_y=0.84, shoulder=(0.175, 0.445, 0.01), wrist=(0.254, 0.31, 0.10),
               foot=(0.09, 0.07, 0.01), tail_root=tuple(root), tail_tip=tuple(end))
    return key, pal, mb, rig, 0.93


# ---------------------------------------------------------------------
# 11 小鹿：轻盈细腿白袜、尖长双瓣蹄 + 悬蹄、大叶耳、稚嫩小分叉角
# ---------------------------------------------------------------------

def build_deer():
    key = "neighbor_deer"
    pal = common_palette(
        fur="C78A53", dark="8C5133", cream="FAF5EA", white="FFF9EE", accent="DDA66E",
        pink="F2B6A0", ear="F0D5C4", horn="D7B47E", hoof="4E3528",
        cloth="46715F", cloth_dark="315344", scarf="B8453D", scarf_alt="F7E9D0",
        beak="C78A53", quill="B57845", mark="6E432C",
    )
    mb = MeshBuilder()

    # 修身的松绿 A 字呢绒针织外套（下摆高至 y=0.32，露出修长小腿）
    sweater_body(mb, [
        (0.32, 0.0, 0.0, 0.172, 0.148), (0.328, 0.0, 0.0, 0.184, 0.158),
        (0.345, 0.0, 0.0, 0.192, 0.164), (0.41, 0.0, 0.0, 0.192, 0.165),
        (0.48, 0.0, 0.0, 0.182, 0.158), (0.55, 0.0, 0.0, 0.162, 0.14),
        (0.60, 0.0, 0.0, 0.128, 0.112), (0.625, 0.0, 0.0, 0.095, 0.088),
    ], n=18, slot_stripe=IDX["scarf"])
    # 前襟浅咖细中线 + 小木扣
    mb.tube([Vector((0, 0.36, 0.164)), Vector((0, 0.46, 0.158)), Vector((0, 0.57, 0.139))],
            [0.0045, 0.0045, 0.004], n=4, bone="Torso", slot=IDX["horn"], tag="placket")
    add_buttons(mb, [(0.0, 0.39, 0.168), (0.0, 0.49, 0.16), (0.0, 0.565, 0.142)], radius=0.009, slot=IDX["horn"])
    add_neck(mb, 0.57, 0.66, 0.084, 0.080, IDX["fur"], bone="Head")
    add_scarf(mb, y=0.622, rx=0.122, rz=0.11, thickness=0.027, hang_side=1, droop=0.01)

    # 小鹿臀侧白斑（衣摆下方两侧露出的梅花斑）
    for s in (-1.0, 1.0):
        for k, (yy, zz) in enumerate([(0.285, -0.07), (0.295, -0.12)]):
            p = Vector((s * (0.172 - 0.012 * k), yy, zz))
            mb.ellipsoid(p, (0.007, 0.011, 0.011), n=6, k=2, bone="Torso", slot=IDX["cream"], tag="spots")

    # 轻盈修长细腿：浅棕毛 + 奶油白袜 + 尖细双瓣蹄与后侧悬蹄，平底 y=0
    for s in (-1.0, 1.0):
        bone = "FootL" if s < 0 else "FootR"
        fx = s * 0.088
        leg_rows = [(0.036, 0.022, 0.024), (0.11, 0.025, 0.027), (0.19, 0.028, 0.03),
                    (0.26, 0.033, 0.035), (0.34, 0.038, 0.04)]

        def leg_slot(i, j, pt):
            return IDX["cream"] if pt.y < 0.185 else IDX["fur"]

        lsec = [(Vector((fx, y, 0.012)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz) for y, rx, rz in leg_rows]
        mb.loft_sections(lsec, n=10, bone=bone, slot=IDX["fur"], tag="legs", slot_fn=leg_slot)
        # 袜口柔和过渡圈
        hoof_pair(mb, Vector((fx, 0.0, 0.02)), Vector((0, 0, 1)), Vector((0, 1, 0)),
                  half_w=0.072, length=0.105, height=0.062, hoof_slot=IDX["hoof"], bone=bone,
                  sharpness=1.45, dewclaws=True, tag="feet")

    # 精致小鹿头（吻部微收）
    hc = Vector((0.0, 0.772, 0.032))
    hr = Vector((0.152, 0.146, 0.172))

    def deer_deform(lp, d):
        snout = max(0.0, d.z) * max(0.0, -d.y + 0.35)
        return Vector((lp.x * (1.0 - 0.24 * snout), lp.y, lp.z + 0.018 * snout))

    def deer_slot(d):
        if d.z > 0.2 and d.y < -0.26 + 0.32 * d.x * d.x:
            return IDX["cream"]
        return IDX["fur"]

    mb.face_kind = "deer"
    mb.ellipsoid(hc, hr, n=20, k=8, bone="Head", slot=DIRECT_UV, deform_fn=deer_deform, tag="head")
    # 大眼睛略外扩，带一点外侧小睫毛；白吻尖小鼻
    add_eyes(mb, hc, hr, [Vector((-0.37, 0.08, 1.0)), Vector((0.37, 0.08, 1.0))], size=(0.023, 0.028, 0.017))
    for s in (-1.0, 1.0):
        ep, en = hsurf(hc, hr, Vector((s * 0.37, 0.08, 1.0)), out=0.012)
        mb.tube([ep + Vector((s * 0.018, 0.012, 0)), ep + Vector((s * 0.036, 0.028, -0.004))],
                [0.0032, 0.001], n=4, bone="Head", slot=GLOSS, tag="lashes", cap_start=False)

    nose_pos = Vector((0, 0.736, 0.218))
    mb.ellipsoid(nose_pos, (0.024, 0.016, 0.015), n=10, k=4, bone="Head", slot=GLOSS, tag="nose")
    mb.tube([Vector((-0.028, 0.707, 0.202)), Vector((0, 0.699, 0.209)), Vector((0.028, 0.707, 0.202))],
            [0.0028, 0.0036, 0.0028], n=4, bone="Head", slot=GLOSS, tag="mouth")
    mb.tube([Vector((0, 0.723, 0.224)), Vector((0, 0.700, 0.211))], [0.003, 0.0034], n=4,
            bone="Head", slot=GLOSS, tag="mouth")

    # 大叶白茸边耳（外层暖棕耳壳、内层粉奶油凹心，留出暖棕外圈）
    for s in (-1.0, 1.0):
        root = Vector((s * 0.118, 0.885, 0.015))
        u = Vector((s * 0.76, 0.62, -0.10)).normalized()
        n = Vector((s * 0.28, 0.12, 0.95)).normalized()
        side = u.cross(n).normalized()
        n = side.cross(u).normalized()
        # 叶片轮廓放样：t=0..1 宽度呈 sin 弧，微弯向前；内层粉色薄垫留出暖棕外耳缘
        outer_rings = []
        for r in range(5):
            t = r / 4.0
            w = (math.sin(math.pi * t) ** 0.72) * 0.048 + 0.003
            c = root + u * (0.185 * t) + n * (0.012 * math.sin(math.pi * t))
            ring_o = []
            for j in range(10):
                a = 2 * math.pi * j / 10
                dip = w * 0.55 * math.cos(a)
                ring_o.append(c + side * (w * math.sin(a)) + n * (0.022 * math.cos(a) - dip * 0.3))
            outer_rings.append(ring_o)
        mb.loft(outer_rings, 10, "Head", IDX["fur"], tag="ears")
        mid_c = root + u * 0.095 + n * 0.022
        mb.ellipsoid(mid_c, (0.024, 0.062, 0.007), n=8, k=2, bone="Head", slot=IDX["ear"],
                     rot=basis_from_z(n, y_hint=u), tag="ear_inner")
        mid_p = root + u * 0.092 + n * 0.027
        mb.ellipsoid(mid_p, (0.016, 0.046, 0.004), n=8, k=2, bone="Head", slot=IDX["pink"],
                     rot=basis_from_z(n, y_hint=u), tag="ear_inner")

    # 稚嫩短分叉鹿角（主干 + 眉枝 + 顶叉，奶油蜂蜜色）
    for s in (-1.0, 1.0):
        base = Vector((s * 0.058, 0.90, 0.032))
        beam = [base, base + Vector((s * 0.012, 0.045, 0.0)), base + Vector((s * 0.03, 0.09, -0.012)),
                base + Vector((s * 0.058, 0.132, -0.022)), base + Vector((s * 0.082, 0.165, -0.018)),
                base + Vector((s * 0.092, 0.18, -0.012))]
        mb.tube(beam, [0.016, 0.014, 0.012, 0.0095, 0.007, 0.0025], n=8, bone="Head", slot=IDX["horn"], tag="antlers")
        brow = [base + Vector((s * 0.01, 0.038, 0.004)), base + Vector((s * 0.022, 0.068, 0.032)),
                base + Vector((s * 0.034, 0.09, 0.052))]
        mb.tube(brow, [0.011, 0.008, 0.002], n=6, bone="Head", slot=IDX["horn"], tag="antlers")
        fork = [base + Vector((s * 0.046, 0.112, -0.016)), base + Vector((s * 0.034, 0.148, 0.002)),
                base + Vector((s * 0.03, 0.172, 0.014))]
        mb.tube(fork, [0.010, 0.007, 0.002], n=6, bone="Head", slot=IDX["horn"], tag="antlers")

    # 额前 5 撮同色系小刘海（贴额头向下弯的圆头毛簇，颜色比底毛深半号）
    for i, x in enumerate((-0.042, -0.02, 0.004, 0.026, 0.046)):
        p0 = Vector((x, 0.908, 0.112))
        p1 = Vector((x * 1.05, 0.875, 0.132))
        p2 = Vector((x * 0.9, 0.848 - 0.008 * (i % 2), 0.142))
        mb.tube([p0, p1, p2], [0.014, 0.013, 0.004], n=5, bone="Head", slot=IDX["quill"], tag="bangs", squash=0.8)

    # 收窄腕掌 + 尖长偶蹄 + 悬蹄前手
    for s in (-1.0, 1.0):
        bone = "PawL" if s < 0 else "PawR"
        arm_pts = [(s * 0.155, 0.565, 0.01, 0.05), (s * 0.192, 0.52, 0.03, 0.048),
                   (s * 0.21, 0.47, 0.055, 0.042), (s * 0.215, 0.445, 0.07, 0.038)]
        add_sleeves(mb, [(bone, arm_pts)], n=10)
        pc = Vector((s * 0.22, 0.415, 0.088))
        mb.ellipsoid(pc, (0.028, 0.034, 0.03), n=8, k=3, bone=bone, slot=IDX["fur"], tag="paws")
        hoof_pair(mb, Vector((s * 0.22, 0.358, 0.092)), Vector((0, 0, 1)), Vector((0, 1, 0)),
                  half_w=0.052, length=0.072, height=0.052, hoof_slot=IDX["hoof"], bone=bone, sharpness=1.5, dewclaws=True)

    # 翘起白尾尖小尾
    tail_pts = [Vector((0, 0.39, -0.155)), Vector((0, 0.42, -0.20)), Vector((0, 0.46, -0.235)), Vector((0, 0.49, -0.248))]
    mb.tube(tail_pts, [0.03, 0.034, 0.028, 0.008], n=10, bone="Tail", slot=IDX["cream"], tag="tail",
            slot_fn=lambda i, j, pt: IDX["fur"] if i == 0 else IDX["white"])

    rig = dict(hip_y=0.34, neck_y=0.62, crown_y=0.95, shoulder=(0.155, 0.565, 0.01), wrist=(0.22, 0.40, 0.09),
               foot=(0.088, 0.07, 0.01), tail_root=(0, 0.39, -0.155), tail_tip=(0, 0.49, -0.25))
    return key, pal, mb, rig, 1.16


BUILDERS = [build_hedgehog, build_sheep, build_raccoon, build_penguin, build_otter, build_deer]


# =====================================================================
# 六、导出 GLB、二进制自检与 Cycles 后台预览
# =====================================================================

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def inspect_glb(path: str) -> dict:
    with open(path, "rb") as f:
        data = f.read()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or length != len(data):
        raise RuntimeError(f"GLB 头无效: {path}")
    pos = 12
    gltf = None
    bin_chunk = b""
    while pos < len(data):
        clen, ctype = struct.unpack_from("<I4s", data, pos)
        chunk = data[pos + 8:pos + 8 + clen]
        pos += 8 + clen
        if ctype == b"JSON":
            gltf = json.loads(chunk.decode("utf-8"))
        elif ctype == b"BIN\x00":
            bin_chunk = chunk
    nodes = gltf.get("nodes", [])
    skins = gltf.get("skins", [])
    if len(skins) != 1:
        raise RuntimeError(f"{path} skins 数量异常: {len(skins)}")
    joint_names = [nodes[j]["name"] for j in skins[0]["joints"]]
    if sorted(joint_names) != sorted(BONE_NAMES):
        raise RuntimeError(f"{path} 骨骼名不符: {joint_names}")

    # 三角形数、 POSITION 包围盒、蒙皮属性
    tris = 0
    bmin = [1e9, 1e9, 1e9]
    bmax = [-1e9, -1e9, -1e9]
    prim_count = 0
    for mesh in gltf.get("meshes", []):
        for prim in mesh.get("primitives", []):
            prim_count += 1
            attrs = prim["attributes"]
            for req in ("POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"):
                if req not in attrs:
                    raise RuntimeError(f"{path} 缺少属性 {req}")
            if "indices" in prim:
                tris += gltf["accessors"][prim["indices"]]["count"] // 3
            else:
                tris += gltf["accessors"][attrs["POSITION"]]["count"] // 3
            pacc = gltf["accessors"][attrs["POSITION"]]
            for k in range(3):
                bmin[k] = min(bmin[k], pacc["min"][k])
                bmax[k] = max(bmax[k], pacc["max"][k])

    # 内嵌贴图 PNG IHDR 尺寸
    image_sizes = []
    for img in gltf.get("images", []):
        bv = gltf["bufferViews"][img["bufferView"]]
        off = bv.get("byteOffset", 0)
        raw = bin_chunk[off:off + bv["byteLength"]]
        if raw[:8] != b"\x89PNG\r\n\x1a\n":
            raise RuntimeError(f"{path} 贴图不是 PNG: {img.get('mimeType')}")
        w, h = struct.unpack_from(">II", raw, 16)
        image_sizes.append([w, h])

    mats_info = []
    for m in gltf.get("materials", []):
        pbr = m.get("pbrMetallicRoughness", {})
        mats_info.append({
            "name": m.get("name"),
            "baseColorFactor": pbr.get("baseColorFactor", [1, 1, 1, 1]),
            "has_baseColorTexture": "baseColorTexture" in pbr,
            "roughnessFactor": pbr.get("roughnessFactor", 1.0),
            "has_mr_texture": "metallicRoughnessTexture" in pbr,
            "has_normal": "normalTexture" in m,
            "doubleSided": m.get("doubleSided", False),
        })

    return {
        "file_bytes": len(data),
        "sha256": sha256_file(path),
        "triangles": tris,
        "vertices": max(gltf["accessors"][p["attributes"]["POSITION"]]["count"]
                        for m in gltf["meshes"] for p in m["primitives"]),
        "primitives": prim_count,
        "materials": mats_info,
        "joint_names": joint_names,
        "joint_count": len(joint_names),
        "bounds_gltf_min": [round(v, 5) for v in bmin],
        "bounds_gltf_max": [round(v, 5) for v in bmax],
        "size_xyz_m": [round(bmax[k] - bmin[k], 4) for k in range(3)],
        "images_px": image_sizes,
        "texture_count": len(gltf.get("textures", [])),
    }


def setup_render_studio(target_h: float):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 460
    scene.render.resolution_y = 460
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0

    world = bpy.data.worlds.new("StudioWorld")
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.80, 0.82, 0.86, 1.0)
    bg.inputs["Strength"].default_value = 0.38
    scene.world = world
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.0

    def add_area(name, loc, energy, size, color):
        ld = bpy.data.lights.new(name, "AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        scene.collection.objects.link(lo)
        lo.location = loc
        # 朝向中心
        target = Vector((0, 0, target_h * 0.5))
        direction = target - Vector(loc)
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return lo

    add_area("KeyLight", (1.6, -2.0, 2.4), 125, 1.8, (1.0, 0.94, 0.86))
    add_area("FillLight", (-2.0, -1.2, 1.4), 60, 2.2, (0.88, 0.93, 1.0))
    add_area("RimLight", (0.4, 2.2, 2.2), 90, 1.5, (1.0, 0.95, 0.88))

    # 地面圆盘（极薄，放在 z=-0.002）
    bpy.ops.mesh.primitive_plane_add(size=8.0, location=(0, 0, -0.002))
    floor = bpy.context.active_object
    fmat = bpy.data.materials.new("FloorMat")
    fmat.use_backface_culling = True
    fmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.78, 0.75, 0.70, 1.0)
    fmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    floor.data.materials.append(fmat)
    return scene


def render_three_views(out_path: str, target_h: float):
    scene = bpy.context.scene
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "PERSP"
    cam_data.lens = 58
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    # Blender 坐标：正面 -Y。视角：左前 3/4、正背 3/4（查后脑）、右侧
    views = [("front34", (0.72, -1.95, target_h * 0.86)),
             ("back34", (-0.85, 1.95, target_h * 0.95)),
             ("side", (2.05, -0.15, target_h * 0.78))]
    paths = []
    for tag, loc in views:
        cam.location = Vector(loc) * (target_h / 0.95)
        target = Vector((0, 0, target_h * 0.50))
        direction = target - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        p = out_path.replace(".png", f"_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths.append(p)

    # numpy 拼接三图横排（像素自下而上）
    imgs = [bpy.data.images.load(p) for p in paths]
    w, h = imgs[0].size
    canvas = np.zeros((h, w * 3, 4), dtype=np.float32)
    canvas[..., 3] = 1.0
    for k, im in enumerate(imgs):
        arr = np.zeros((h, w, 4), dtype=np.float32)
        im.pixels.foreach_get(arr.ravel())
        canvas[:, k * w:(k + 1) * w, :] = arr
    out = bpy.data.images.new("ContactSheet", width=w * 3, height=h, alpha=True)
    out.pixels.foreach_set(canvas.ravel())
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()


def render_lineup(glb_paths: list[str], heights: list[float], out_path: str):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    xs = [-1.85, -1.12, -0.38, 0.38, 1.12, 1.85]
    for path, x in zip(glb_paths, xs):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new_objs = [o for o in bpy.data.objects if o not in before]
        roots = [o for o in new_objs if o.parent is None]
        for r in roots:
            r.location.x += x
    # 高度参考标尺（0.85m 企鹅基准竖杆放在企鹅旁）
    bpy.ops.mesh.primitive_cylinder_add(radius=0.006, depth=1.2, location=(0.38 + 0.30, 0.1, 0.60))
    rod = bpy.context.active_object
    rmat = bpy.data.materials.new("RodMat")
    rmat.diffuse_color = (0.7, 0.2, 0.2, 1.0)
    rmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.75, 0.25, 0.2, 1.0)
    rod.data.materials.append(rmat)
    # 0.85m 刻度横杆
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.68, 0.1, 0.85))
    tick = bpy.context.active_object
    tick.scale = (0.08, 0.012, 0.012)
    tick.data.materials.append(rmat)

    setup_render_studio(1.2)
    scene.render.resolution_x = 1680
    scene.render.resolution_y = 640
    cam_data = bpy.data.cameras.new("LineupCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 4.6
    cam = bpy.data.objects.new("LineupCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = Vector((0.0, -5.2, 1.55))
    target = Vector((0.0, 0.0, 0.55))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)


def build_one(builder, out_dir: str, render_dir: str | None = None):
    key, pal, mb, rig, target_h = builder()
    # 绵羊卷尾辅助默认把毛簇建在 Head 骨，修正 build_sheep 中尾巴区域即可
    arm_obj = normalize_and_create_rig(mb, make_bone_spec(rig), target_h, key)
    materials = build_materials(key, pal)
    face_kind = getattr(mb, "face_kind", None)
    if face_kind is not None:
        materials.append(build_face_material(key, face_kind))

    me = mb.build_mesh(key + "_Mesh", materials)
    mesh_obj = bpy.data.objects.new(key, me)
    bpy.context.scene.collection.objects.link(mesh_obj)
    mesh_obj.parent = arm_obj
    mesh_obj.location = (0, 0, 0)
    mesh_obj.rotation_euler = (0, 0, 0)
    mesh_obj.scale = (1, 1, 1)
    for bname in BONE_NAMES:
        vg = mesh_obj.vertex_groups.new(name=bname)
        vids = [i for i, b in enumerate(mb.vbone) if b == bname]
        if vids:
            vg.add(vids, 1.0, "REPLACE")
        elif bname != "Root":
            raise RuntimeError(f"{key} 骨骼 {bname} 没有任何顶点权重")
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj

    tri_count = len(me.loop_triangles)
    if tri_count > MAX_TRIS:
        raise RuntimeError(f"{key} 三角面超预算: {tri_count} > {MAX_TRIS}，分组: {mb.group_tris}")

    # 清理场景内多余默认物体并导出选中对象
    for o in list(bpy.context.scene.objects):
        o.select_set(False)
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, key + ".glb")
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    kwargs = dict(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_animations=False,
        export_skins=True,
        export_leaf_bone=False,
        export_def_bones=False,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
    )
    if "export_image_format" in props:
        kwargs["export_image_format"] = "AUTO"
    if "export_draco_mesh_compression_enable" in props:
        kwargs["export_draco_mesh_compression_enable"] = False
    bpy.ops.export_scene.gltf(**kwargs)

    info = inspect_glb(out_path)
    info["blender_tris"] = tri_count
    info["group_tris"] = mb.group_tris
    info["target_height_m"] = target_h
    info["output"] = out_path
    if tri_count != info["triangles"]:
        raise RuntimeError(f"{key} Blender 面数 {tri_count} 与 GLB 面数 {info['triangles']} 不一致")
    if info["triangles"] > MAX_TRIS:
        raise RuntimeError(f"{key} GLB 面数超预算: {info['triangles']}")
    if any(sz != [512, 512] for sz in info["images_px"]) or len(info["images_px"]) < 3:
        raise RuntimeError(f"{key} 贴图尺寸/数量异常: {info['images_px']}")
    bmin, bmax = info["bounds_gltf_min"], info["bounds_gltf_max"]
    if abs(bmin[1]) > 2e-3 or abs(bmin[0] + bmax[0]) > 4e-3 or abs(bmin[2] + bmax[2]) > 4e-3:
        raise RuntimeError(f"{key} 包围盒未底面中心归零: {bmin} {bmax}")
    if abs((bmax[1] - bmin[1]) - target_h) > 0.01:
        raise RuntimeError(f"{key} 身高 {bmax[1] - bmin[1]} 偏离目标 {target_h}")

    # 蒙皮姿态局部自检：旋转 Head/PawL/Tail 后评估变形网格，顶点确实随骨骼移动且复位干净
    pb_head = arm_obj.pose.bones["Head"]
    pb_pawl = arm_obj.pose.bones["PawL"]
    pb_tail = arm_obj.pose.bones["Tail"]
    for pb in (pb_head, pb_pawl, pb_tail):
        pb.rotation_mode = "XYZ"
    pb_head.rotation_euler = (0.22, 0.12, 0.0)
    pb_pawl.rotation_euler = (0.35, 0.0, -0.2)
    pb_tail.rotation_euler = (0.0, 0.25, 0.15)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    eval_obj = mesh_obj.evaluated_get(dg)
    eval_me = eval_obj.to_mesh()
    posed_co = [v.co.copy() for v in eval_me.vertices]
    eval_obj.to_mesh_clear()
    max_disp = max((posed_co[i] - me.vertices[i].co).length for i in range(min(len(posed_co), len(me.vertices))))
    for pb in (pb_head, pb_pawl, pb_tail):
        pb.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    if max_disp < 0.01:
        raise RuntimeError(f"{key} 蒙皮自检失败：旋转骨骼后网格最大位移 {max_disp:.5f} 过小")
    info["pose_test_max_displacement_m"] = round(max_disp, 4)

    if render_dir:
        os.makedirs(render_dir, exist_ok=True)
        setup_render_studio(target_h)
        render_three_views(os.path.join(render_dir, key + "_sheet.png"), target_h)
    print(f"BUILT {key}: tris={tri_count} size={info['size_xyz_m']} bones={info['joint_count']} "
          f"tex={len(info['images_px'])}x512 bytes={info['file_bytes']}", flush=True)
    return info


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", default="")
    parser.add_argument("--render-dir", default="")
    parser.add_argument("--out-dir", default=OUT_DIR)
    parser.add_argument("--count-only", action="store_true")
    args = parser.parse_args(argv)

    if args.count_only:
        for builder in BUILDERS:
            key, _pal, mb, _rig, target_h = builder()
            total = sum(mb.group_tris.values())
            print(f"COUNT {key} total={total} target_h={target_h} groups={json.dumps(mb.group_tris)}", flush=True)
        return

    t0 = time.time()
    results = []
    glb_paths, heights = [], []
    for builder in BUILDERS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.scene.unit_settings.system = "METRIC"
        bpy.context.scene.unit_settings.scale_length = 1.0
        info = build_one(builder, args.out_dir, args.render_dir or None)
        results.append(info)
        glb_paths.append(info["output"])
        heights.append(info["target_height_m"])

    if args.render_dir:
        lineup_path = os.path.join(args.render_dir, "neighbor_lineup.png")
        render_lineup(glb_paths, heights, lineup_path)

    summary = {
        "generator": "tools/build_neighbors_blender.py",
        "blender_version": bpy.app.version_string,
        "elapsed_sec": round(time.time() - t0, 2),
        "max_tris_budget": MAX_TRIS,
        "all_ok": True,
        "assets": results,
    }
    text = json.dumps(summary, ensure_ascii=False, indent=2)
    if args.report:
        os.makedirs(os.path.dirname(os.path.abspath(args.report)), exist_ok=True)
        with open(args.report, "w", encoding="utf-8") as f:
            f.write(text)
    print("NEIGHBORS_SUMMARY " + json.dumps([{k: r[k] for k in ("triangles", "size_xyz_m", "joint_names", "file_bytes", "images_px")} for r in results], ensure_ascii=False), flush=True)
    print(f"ALL 6 NEIGHBORS OK in {time.time() - t0:.1f}s", flush=True)


if __name__ == "__main__":
    main()
