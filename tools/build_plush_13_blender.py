# -*- coding: utf-8 -*-
"""
电玩城抓娃娃机 13 款玩偶 .glb 批产（Blender 5.2 无头建模 + 暖绒毛调色板图集 PBR）。

运行（仓库根目录，后台无头静音）：
  "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" ^
      --background --factory-startup --python tools/build_plush_13_blender.py

输入依据（只读）：
  - game/snow_street/arcade.gd:97  TOYS 13 款中文名（plush_01..13 ↔ TOYS[0..12]）
  - tools/snow_arcade.js plush07()（第 235-287 行）造型比例、plushCoats07 与 cabinetPaint07

产物（均在授权路径内）：
  - game/art/props/plush/plush_01.glb .. plush_13.glb
      单 Mesh / 单材质 / 单 primitive（单 DrawCall），内嵌 512x512 BaseColor + ORM + Normal。
      Godot Y-up，正面 +Z，底面 min_y=0.000，高度 0.24-0.32m，三角面 <=1500。
  - game/art/props/plush/index.json
      每款与原目录中文名、TOYS 下标、存档键 plush_<id> 的精确映射与包围盒/面数/SHA256。

坐标约定：Blender 内 Z-up、米制、-Y 为正面；原型局部 (u, v, w) 对应 Blender (x, y, z) = (u, -w, v)，
原型绕局部 X 的俯仰角 t 对应 Blender 绕 X 轴旋转 +t（export_yup=True 后映射回 Godot Basis(RIGHT, t)）。
"""

import hashlib
import json
import math
import os
import struct
import time

import bpy
import numpy as np
from mathutils import Matrix, Vector

TEX_SIZE = 512
ATLAS_COLS = 8
CELL_PX = TEX_SIZE // ATLAS_COLS  # 64 px / cell
MAX_TRIS = 1500

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO_ROOT, "game", "art", "props", "plush")

TOYS = ["雪兔", "蜂蜜熊", "小企鹅", "橘子猫", "薄荷蛙", "小海豹", "草莓兔", "焦糖熊", "蓝莓企鹅", "奶牛猫", "荷叶蛙", "桃子海豹", "云朵兔"]
KIND_NAMES = {0: "rabbit", 1: "bear", 2: "penguin", 3: "cat", 4: "frog", 5: "seal"}
KIND_ZH = {0: "兔子（长耳）", 1: "熊（圆耳）", 2: "企鹅（白腹白面/橙喙/绒球帽）", 3: "猫（尖耳/胡须/口鼻）", 4: "青蛙（头顶圆眼突/大眼白）", 5: "海豹（圆身白面/胡须/绒球帽）"}

COATS = ["#fff3df", "#cb804d", "#354b6a", "#ed9456", "#78bb8a", "#c1dedf", "#f5b8bd", "#865142", "#6375ab", "#40475a", "#69b9b7", "#efbfa3", "#e4e6fc"]
CABINET_PAINT = ["#ba5472", "#ce793b", "#417ca2", "#d55842", "#418c77", "#5b98b2", "#db8096", "#965744", "#655ba2", "#376073", "#458d8e", "#d76e56", "#7f76b1"]

CREAM = "#fff4dd"
PINK = "#f29d99"
EAR_INNER = "#efb28d"
EYE = "#382737"
HIGHLIGHT = "#fffef5"
NOSE_PINK = "#ac5c55"
BEAK = "#f3a64b"
FOOT_ORANGE = "#f2ac53"
BUCKLE = "#ffcf78"
FROG_MOUTH = "#2f5d43"
TABBY_STRIPE = "#cf7438"
LEAF_GREEN = "#58a877"
LEAF_DARK = "#3f8a5f"
LOTUS_PINK = "#f49ab4"
LOTUS_YELLOW = "#f5c84c"
CLOUD_WHITE = "#fbfaff"

# 每款目标总高（含耳/帽，米）：均在 0.24-0.32m 区间
TARGET_HEIGHTS = [0.298, 0.276, 0.286, 0.282, 0.272, 0.286, 0.296, 0.276, 0.286, 0.282, 0.270, 0.286, 0.296]


# =====================================================================
# 一、程序化暖绒毛调色板图集（numpy -> packed image -> glTF PBR）
# =====================================================================

def hex_rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float64)


def srgb_to_linear(c):
    c = np.asarray(c, dtype=np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * (c ** (1.0 / 2.4)) - 0.055)


def smoothstep01(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def pnoise(u, v, pu, pv, seed):
    x = u * pu
    y = v * pv
    ix = np.floor(x).astype(np.int64)
    iy = np.floor(y).astype(np.int64)
    fx = smoothstep01(x - ix)
    fy = smoothstep01(y - iy)

    def lattice(a, b):
        a = np.mod(a, pu).astype(np.uint64)
        b = np.mod(b, pv).astype(np.uint64)
        s = np.uint64((seed * 2654435761) % 4294967295 + 1013904223)
        n = a * np.uint64(374761393) + b * np.uint64(668265263) + s
        n = (n ^ (n >> np.uint64(13))) * np.uint64(1274126177)
        n = n ^ (n >> np.uint64(16))
        return (n & np.uint64(0xFFFFFF)).astype(np.float64) / float(0xFFFFFF)

    a00 = lattice(ix, iy)
    a10 = lattice(ix + 1, iy)
    a01 = lattice(ix, iy + 1)
    a11 = lattice(ix + 1, iy + 1)
    return (a00 * (1.0 - fx) + a10 * fx) * (1.0 - fy) + (a01 * (1.0 - fx) + a11 * fx) * fy


def pfbm(u, v, pu, pv, seed, octaves=3, gain=0.5):
    total = np.zeros_like(u)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        total += amp * pnoise(u, v, pu * (2 ** o), pv * (2 ** o), seed + o * 31)
        norm += amp
        amp *= gain
    return total / norm


def height_to_normal_rgb(h, strength=3.0):
    """OpenGL(+Y) 切线空间法线；numpy 第 0 行对应 Blender v=0（底部）。"""
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1)


def make_packed_image(name, rgb, is_srgb):
    size = rgb.shape[0]
    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 1.0).astype(np.float32)
    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.colorspace_settings.name = "sRGB" if is_srgb else "Non-Color"
    # 与 tools/build_yard_props_blender.py 一致：byte float 图像缓冲直接写入 sRGB 显示值，导出器原样写 PNG 字节。
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


class PaletteAtlas:
    """每个色块 64x64 px，部件 UV 落在色块中心半径 ~0.038（约 19px）内，不跨块、防 mipmap 串色。"""

    def __init__(self, name, seed):
        self.name = name
        self.seed = seed
        self.cells = {}  # key -> (col, row, hex, kind)
        self.cell_order = []
        self.albedo = np.zeros((TEX_SIZE, TEX_SIZE, 3), dtype=np.float64)
        self.orm = np.ones((TEX_SIZE, TEX_SIZE, 3), dtype=np.float64)
        self.height = np.zeros((TEX_SIZE, TEX_SIZE), dtype=np.float64)
        self._build_done = False

    def register(self, key, hex_color, kind="fur"):
        if key in self.cells:
            return
        idx = len(self.cell_order)
        if idx >= 64:
            raise RuntimeError("调色板色块超出 64 上限")
        col, row = idx % ATLAS_COLS, idx // ATLAS_COLS
        self.cells[key] = (col, row, hex_color, kind)
        self.cell_order.append(key)

    def cell_uv(self, key):
        col, row, _, _ = self.cells[key]
        return ((col + 0.5) / ATLAS_COLS, (row + 0.5) / ATLAS_COLS)

    def bake(self):
        n = CELL_PX
        lu = (np.arange(n, dtype=np.float64) + 0.5) / n
        lv = (np.arange(n, dtype=np.float64) + 0.5) / n
        uu, vv = np.meshgrid(lu, lv)
        for idx, key in enumerate(self.cell_order):
            col, row, hex_color, kind = self.cells[key]
            base = hex_rgb(hex_color)
            if kind == "fur":
                # 细短绒毛：横向/纵向双层交错纤维 + 微团簇起伏
                fuzz1 = pnoise(uu + 0.18 * pnoise(uu, vv, 10, 10, self.seed), vv, 34, 20, self.seed + 7)
                fuzz2 = pnoise(uu, vv + 0.12 * pnoise(uu, vv, 9, 9, self.seed + 3), 22, 38, self.seed + 19)
                clump = pfbm(uu, vv, 8, 8, self.seed + 41, octaves=3)
                fiber = 0.5 * fuzz1 + 0.35 * fuzz2 + 0.15 * clump
                shade = 0.91 + 0.18 * fiber
                tint_warm = np.array([1.015, 1.0, 0.985])
                rgb = np.clip(base[None, None, :] * shade[..., None] * tint_warm, 0.0, 1.0)
                height = 0.65 * (0.5 * fuzz1 + 0.5 * fuzz2) + 0.35 * clump
                rough = np.full((n, n), 0.92, dtype=np.float64)
            elif kind == "knit":
                # 针织围巾：规则细线圈纹理
                row_wave = 0.5 + 0.5 * np.sin(2.0 * np.pi * (vv * 16.0 + 0.18 * np.sin(2.0 * np.pi * uu * 12.0)))
                col_wave = 0.5 + 0.5 * np.cos(2.0 * np.pi * uu * 12.0)
                knit = 0.65 * row_wave + 0.35 * col_wave
                shade = 0.92 + 0.14 * knit
                rgb = np.clip(base[None, None, :] * shade[..., None], 0.0, 1.0)
                height = 0.7 * knit + 0.3 * pnoise(uu, vv, 24, 24, self.seed + 5)
                rough = np.full((n, n), 0.90, dtype=np.float64)
            elif kind == "gloss":
                # 眼珠/高光/鼻扣：细腻半哑光树脂，粗糙度仍贴近 0.9（约 0.88），靠柔光出高光点
                fine = pnoise(uu, vv, 24, 24, self.seed + 11)
                shade = 0.97 + 0.05 * fine
                rgb = np.clip(base[None, None, :] * shade[..., None], 0.0, 1.0)
                height = 0.5 + 0.06 * fine
                rough = np.full((n, n), 0.88, dtype=np.float64)
            else:
                fine = pfbm(uu, vv, 12, 12, self.seed + 23, octaves=3)
                rgb = np.clip(base[None, None, :] * (0.94 + 0.1 * fine)[..., None], 0.0, 1.0)
                height = fine
                rough = np.full((n, n), 0.90, dtype=np.float64)
            r0, c0 = row * CELL_PX, col * CELL_PX
            self.albedo[r0:r0 + n, c0:c0 + n] = rgb
            self.height[r0:r0 + n, c0:c0 + n] = height
            self.orm[r0:r0 + n, c0:c0 + n, 0] = 1.0
            self.orm[r0:r0 + n, c0:c0 + n, 1] = rough
            self.orm[r0:r0 + n, c0:c0 + n, 2] = 0.0
        # Blender 图像第 0 行 = v=0（底部）；row=0 的色块放在底部行，cell_uv 同步用 (row+0.5)/8
        self.albedo = np.flipud(self.albedo)
        self.orm = np.flipud(self.orm)
        self.height = np.flipud(self.height)
        # flipud 后 cell_uv 的 v 需要镜像：v_blender = 1 - v_top_origin
        self._build_done = True

    def cell_uv_blender(self, key):
        col, row, _, _ = self.cells[key]
        # bake() 将 row=0 翻转到图像顶部（v≈1），所以行号 r 的中心 v = 1 - (r+0.5)/8
        return ((col + 0.5) / ATLAS_COLS, 1.0 - (row + 0.5) / ATLAS_COLS)

    def make_material(self):
        if not self._build_done:
            self.bake()
        normal_rgb = height_to_normal_rgb(self.height, strength=2.6)
        img_base = make_packed_image(self.name + "_BaseColor", self.albedo, True)
        img_orm = make_packed_image(self.name + "_ORM", self.orm, False)
        img_nrm = make_packed_image(self.name + "_Normal", normal_rgb, False)

        mat = bpy.data.materials.new(self.name + "_Mat")
        mat.use_backface_culling = True
        coat = hex_rgb(self.cells["coat"][2]) if "coat" in self.cells else np.array([0.9, 0.85, 0.8])
        mat.diffuse_color = (float(coat[0]), float(coat[1]), float(coat[2]), 1.0)

        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        bsdf.inputs["Specular IOR Level"].default_value = 0.42

        ti_base = nt.nodes.new("ShaderNodeTexImage")
        ti_base.image = img_base
        ti_base.extension = "EXTEND"
        ti_base.interpolation = "Linear"
        nt.links.new(ti_base.outputs["Color"], bsdf.inputs["Base Color"])

        ti_orm = nt.nodes.new("ShaderNodeTexImage")
        ti_orm.image = img_orm
        ti_orm.extension = "EXTEND"
        sep_node = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(ti_orm.outputs["Color"], sep_node.inputs["Color"])
        nt.links.new(sep_node.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep_node.outputs["Blue"], bsdf.inputs["Metallic"])

        ti_nrm = nt.nodes.new("ShaderNodeTexImage")
        ti_nrm.image = img_nrm
        ti_nrm.extension = "EXTEND"
        nrm_node = nt.nodes.new("ShaderNodeNormalMap")
        nrm_node.inputs["Strength"].default_value = 0.75
        nt.links.new(ti_nrm.outputs["Color"], nrm_node.inputs["Color"])
        nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])
        return mat


# =====================================================================
# 二、几何构建器（原型坐标 u=右, v=上, w=前 -> Blender x=u, y=-w, z=v）
# =====================================================================

def rx_mat(t):
    c, s = math.cos(t), math.sin(t)
    return Matrix(((1, 0, 0), (0, c, -s), (0, s, c)))


def ry_mat(t):
    c, s = math.cos(t), math.sin(t)
    return Matrix(((c, 0, s), (0, 1, 0), (-s, 0, c)))


def rz_mat(t):
    c, s = math.cos(t), math.sin(t)
    return Matrix(((c, -s, 0), (s, c, 0), (0, 0, 1)))


class MeshBuilder:
    def __init__(self, atlas):
        self.atlas = atlas
        self.verts = []
        self.faces = []
        self.face_uvs = []

    def add_part(self, local_verts, faces, uvs_local, pos_proto, radii_proto, cell, rot_bl=None):
        """local_verts 为 Blender 轴向单位椭球顶点（z 对应 v 上，y 对应 -w 前），uvs_local 为方向向量。"""
        base = len(self.verts)
        uc, vc = self.atlas.cell_uv_blender(cell)
        px, py, pz = pos_proto[0], -pos_proto[2], pos_proto[1]
        rx, ry, rz = radii_proto[0], radii_proto[2], radii_proto[1]  # Blender (x=u, y=-w, z=v)
        rot = rot_bl if rot_bl is not None else Matrix.Identity(3)
        for lv, uv_dir in zip(local_verts, uvs_local):
            sx = lv[0] * rx
            sy = lv[1] * ry
            sz = lv[2] * rz
            p = rot @ Vector((sx, sy, sz))
            self.verts.append((p.x + px, p.y + py, p.z + pz))
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            uvs = []
            for i in f:
                du = max(-1.0, min(1.0, uvs_local[i][0]))
                dv = max(-1.0, min(1.0, uvs_local[i][2]))  # 用高度方向作 v 向纹理偏移
                uvs.append((uc + du * 0.036, vc + dv * 0.036))
            self.face_uvs.append(uvs)

    def ellipsoid(self, pos, size, cell, u=8, rings=4, rot=None, pitch=0.0, yaw=0.0):
        """size 为原型完整宽高深 (a, b, d)。rings 为南北极间纬度区间数。"""
        radii = (size[0] * 0.5, size[1] * 0.5, size[2] * 0.5)
        lverts = []
        udirs = []
        # 北极 (z_b = +1 对应 v 向上)
        lverts.append((0.0, 0.0, 1.0))
        udirs.append((0.0, 0.0, 1.0))
        for j in range(1, rings):
            phi = math.pi * j / rings  # 0..pi 从北极到南极
            sp, cp = math.sin(phi), math.cos(phi)
            for i in range(u):
                th = 2.0 * math.pi * i / u
                # Blender: x 右(u), y 后(-w), z 上(v)；正面在 -y
                x = sp * math.sin(th)
                y = -sp * math.cos(th)
                z = cp
                lverts.append((x, y, z))
                udirs.append((x, y, z))
        south_idx = len(lverts)
        lverts.append((0.0, 0.0, -1.0))
        udirs.append((0.0, 0.0, -1.0))

        faces = []
        # 解析外法线绕序：P(phi, th) = (sin phi sin th, -sin phi cos th, cos phi)，∂phi × ∂th 朝外
        for i in range(u):
            a0 = 1 + i
            a1 = 1 + (i + 1) % u
            faces.append((0, a0, a1))  # 北极扇面
        for j in range(rings - 2):
            r0 = 1 + j * u
            r1 = r0 + u
            for i in range(u):
                a0, a1 = r0 + i, r0 + (i + 1) % u
                b0, b1 = r1 + i, r1 + (i + 1) % u
                faces.append((a0, b0, b1, a1))
        last_r = 1 + (rings - 2) * u
        for i in range(u):
            a0 = last_r + i
            a1 = last_r + (i + 1) % u
            faces.append((a0, south_idx, a1))  # 南极扇面

        rot_full = (rot if rot is not None else Matrix.Identity(3)) @ rz_mat(yaw) @ rx_mat(pitch)
        self.add_part(lverts, faces, udirs, pos, radii, cell, rot_full)

    def rounded_cone(self, pos, radius, height, cell, n=10, top_ratio=0.22, rot=None):
        """圆尖锥（猫耳/叶蒂），底面在局部 z=-h/2，圆尖顶在 z=+h/2。"""
        lverts = []
        udirs = []
        # 底环
        for i in range(n):
            th = 2.0 * math.pi * i / n
            x, y = math.cos(th), math.sin(th)
            lverts.append((x, y, -1.0))
            udirs.append((x, 0.0, -0.3))
        # 上小圆环（圆润耳尖）
        for i in range(n):
            th = 2.0 * math.pi * i / n
            x, y = math.cos(th), math.sin(th)
            lverts.append((top_ratio * x, top_ratio * y, 0.72))
            udirs.append((x, 0.0, 0.6))
        tip_idx = len(lverts)
        lverts.append((0.0, 0.0, 1.0))
        udirs.append((0.0, 0.0, 1.0))
        bot_c = len(lverts)
        lverts.append((0.0, 0.0, -1.0))
        udirs.append((0.0, 0.0, -0.5))
        faces = []
        for i in range(n):
            a0, a1 = i, (i + 1) % n
            b0, b1 = n + i, n + (i + 1) % n
            faces.append((a0, a1, b1, b0))   # 侧面外法线
            faces.append((b0, b1, tip_idx))   # 顶扇
            faces.append((bot_c, a1, a0))     # 底盖朝 -Z
        radii = (radius, height * 0.5, radius)  # proto (a, b, d): 注意映射
        # add_part 的 radii_proto 顺序为 (a=宽, b=高, d=深)，lverts z 对应高度 -> 用专门映射
        # 这里直接在 Blender 空间构造：local z 是高度 h/2，x/y 是半径 r
        base = len(self.verts)
        uc, vc = self.atlas.cell_uv_blender(cell)
        px, py, pz = pos[0], -pos[2], pos[1]
        rmat = rot if rot is not None else Matrix.Identity(3)
        for lv, uv_dir in zip(lverts, udirs):
            p = rmat @ Vector((lv[0] * radius, lv[1] * radius, lv[2] * height * 0.5))
            self.verts.append((p.x + px, p.y + py, p.z + pz))
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            self.face_uvs.append([(uc + max(-1.0, min(1.0, udirs[k][0])) * 0.03,
                                  vc + max(-1.0, min(1.0, udirs[k][2])) * 0.03) for k in f])

    def disc_leaf(self, pos, radius, thickness, cell, n=14, rot=None):
        """扁平荷叶圆片（带波浪边缘感），局部 Z 向上；rot 为 Blender 局部空间旋转矩阵。"""
        lverts = []
        udirs = []
        # 顶面中心
        lverts.append((0.0, 0.0, 0.0))
        udirs.append((0.0, 0.0, 0.0))
        # 顶环 / 底环
        for i in range(n):
            th = 2.0 * math.pi * i / n
            rr = 1.0 + 0.06 * math.sin(th * 5.0)
            lverts.append((rr * math.cos(th), rr * math.sin(th), 0.65 + 0.1 * math.sin(th * 5.0)))
            udirs.append((math.cos(th), 0.0, 0.8))
        for i in range(n):
            th = 2.0 * math.pi * i / n
            rr = 1.0 + 0.06 * math.sin(th * 5.0)
            lverts.append((rr * math.cos(th), rr * math.sin(th), -0.65))
            udirs.append((math.cos(th), 0.0, 0.8))
        bot_c = len(lverts)
        lverts.append((0.0, 0.0, -0.65))
        udirs.append((0.0, 0.0, -0.8))
        faces = []
        for i in range(n):
            j = (i + 1) % n
            t0, t1 = 1 + i, 1 + j
            b0, b1 = 1 + n + i, 1 + n + j
            faces.append((0, t0, t1))
            faces.append((t0, b0, b1, t1))
            faces.append((bot_c, b1, b0))
        base = len(self.verts)
        uc, vc = self.atlas.cell_uv_blender(cell)
        px, py, pz = pos[0], -pos[2], pos[1]
        rmat = rot if rot is not None else Matrix.Identity(3)
        for k, lv in enumerate(lverts):
            v = Vector((lv[0] * radius, lv[1] * radius, lv[2] * thickness))
            v = rmat @ v
            self.verts.append((v.x + px, v.y + py, v.z + pz))
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            self.face_uvs.append([(uc + udirs[k][0] * 0.032, vc + udirs[k][2] * 0.032) for k in f])

    def build_object(self, name, material):
        mesh = bpy.data.meshes.new(name + "_Mesh")
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.update()
        for poly in mesh.polygons:
            poly.use_smooth = True
        uv_layer = mesh.uv_layers.new(name="UVMap")
        flat_uvs = []
        for fuv in self.face_uvs:
            for uv in fuv:
                flat_uvs.extend(uv)
        uv_layer.data.foreach_set("uv", flat_uvs)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.data.materials.append(material)
        # 所有面使用单一材质槽 0
        for poly in mesh.polygons:
            poly.material_index = 0
        return obj


# =====================================================================
# 三、13 款造型构建（忠实复刻 plush07 比例 + 强化名称物种特征）
# =====================================================================

def build_plush(toy_id, name):
    kind = toy_id % 6
    coat_hex = COATS[toy_id]
    scarf_hex = CABINET_PAINT[(toy_id + 3) % 13]
    target_h = TARGET_HEIGHTS[toy_id]

    atlas = PaletteAtlas("Plush%02d" % (toy_id + 1), seed=1000 + toy_id * 137)
    atlas.register("coat", coat_hex, "fur")
    atlas.register("cream", CREAM, "fur")
    atlas.register("pink", PINK, "fur")
    atlas.register("ear_inner", EAR_INNER, "fur")
    atlas.register("eye", EYE, "gloss")
    atlas.register("hi", HIGHLIGHT, "gloss")
    atlas.register("scarf", scarf_hex, "knit")
    atlas.register("buckle", BUCKLE, "gloss")
    if kind == 3 and toy_id == 3:
        atlas.register("stripe", TABBY_STRIPE, "fur")
    if kind == 2:
        atlas.register("beak", BEAK, "matte")
        atlas.register("foot_o", FOOT_ORANGE, "fur")
    if kind == 3:
        atlas.register("nose_pink", NOSE_PINK, "matte")
    atlas.register("nose_dark", EYE, "matte")
    if kind == 4:
        atlas.register("frog_mouth", FROG_MOUTH, "matte")
    if kind == 0:
        atlas.register("tail_cream", CREAM, "fur")
    if toy_id == 10:
        atlas.register("leaf", LEAF_GREEN, "matte")
        atlas.register("leaf_dark", LEAF_DARK, "matte")
        atlas.register("lotus_pink", LOTUS_PINK, "fur")
        atlas.register("lotus_yellow", LOTUS_YELLOW, "matte")
    if toy_id == 12:
        atlas.register("cloud", CLOUD_WHITE, "fur")

    mat = atlas.make_material()
    mb = MeshBuilder(atlas)
    o = mb.ellipsoid

    # 头部参数（原型完整宽高深）
    head_pos = (0.0, 0.521, 0.0)
    head_size = (0.587, 0.487, 0.488)
    hrx, hry, hrz = 0.2935, 0.2435, 0.244

    def head_front_w(u, v):
        q = 1.0 - (u / hrx) ** 2 - ((v - head_pos[1]) / hry) ** 2
        return head_pos[2] + hrz * math.sqrt(max(0.04, q))

    # 身体与肚皮
    o((0, 0.247, 0), (0.426, 0.438, 0.36), "coat", u=10, rings=6)
    belly_size = (0.354, 0.33, 0.19) if toy_id == 9 else (0.334, 0.312, 0.186)
    o((0, 0.234, 0.108), belly_size, "cream", u=8, rings=5)

    # 脚与手
    for q in (-1, 1):
        foot_col = "foot_o" if kind == 2 else ("cream" if toy_id == 9 else "coat")
        o((q * 0.14, 0.092, 0.095), (0.178, 0.149, 0.227), foot_col, u=8, rings=4)
        o((q * 0.208, 0.232, 0.039), (0.133, 0.235, 0.156), "coat", u=8, rings=4, pitch=0.49)

    # 大头
    o(head_pos, head_size, "coat", u=12, rings=8)

    # 面罩（企鹅、海豹用奶白面罩）
    if kind in (2, 5):
        o((0, 0.48, 0.128), (0.49, 0.327, 0.233), "cream", u=10, rings=6)

    # 耳朵 / 头顶眼突
    for q in (-1, 1):
        ex = 0.154 * q
        if kind == 0:
            ear_rot = ry_mat(q * 0.09) @ rx_mat(0.06)
            o((ex, 0.805, 0), (0.146, 0.391, 0.137), "coat", u=8, rings=4, rot=ear_rot)
            o((ex + q * 0.012, 0.824, 0.052), (0.082, 0.266, 0.058), "pink", u=6, rings=4, rot=ear_rot)
        elif kind == 1:
            o((q * 0.221, 0.697, 0), (0.19, 0.199, 0.128), "coat", u=8, rings=4)
            o((q * 0.221, 0.697, 0.052), (0.122, 0.126, 0.068), "ear_inner", u=6, rings=4)
        elif kind == 3:
            ear_rot = ry_mat(q * 0.22) @ rx_mat(0.05)
            mb.rounded_cone((q * 0.179, 0.747, 0.0), 0.113, 0.212, "coat", n=8, rot=ear_rot)
            iw = 0.048
            o((q * 0.179 + q * 0.014, 0.722, iw), (0.094, 0.108, 0.072), "pink", u=6, rings=4, rot=ry_mat(q * 0.22))
        elif kind == 4:
            o((ex, 0.705, 0), (0.225, 0.222, 0.235), "coat", u=8, rings=5)
            o((ex, 0.724, 0.073), (0.166, 0.147, 0.112), "cream", u=8, rings=4)

    # 眼睛、高光、腮红
    for q in (-1, 1):
        u = q * (0.154 if kind == 4 else 0.124)
        v = 0.722 if kind == 4 else 0.533
        if kind == 4:
            ring_front = 0.073 + 0.056 * math.sqrt(max(0.05, 1.0 - ((v - 0.724) / 0.0735) ** 2))
            w_eye = ring_front + 0.004
        else:
            w_eye = head_front_w(u, v) + 0.006
        o((u, v, w_eye), (0.054, 0.066, 0.042), "eye", u=8, rings=4)
        o((u - 0.009, v + 0.016, w_eye + 0.019), (0.021, 0.022, 0.016), "hi", u=6, rings=3)
        # 腮红贴合头部曲面
        bu, bv = q * 0.186, 0.466
        bw = head_front_w(bu, bv) + 0.002
        if kind in (2, 5):
            fcx, fcy, frx, fry, frz = 0.0, 0.48, 0.245, 0.1635, 0.1165
            fq = 1.0 - ((bu - fcx) / frx) ** 2 - ((bv - fcy) / fry) ** 2
            bw = 0.128 + frz * math.sqrt(max(0.05, fq)) + 0.002
        o((bu, bv, bw), (0.084, 0.042, 0.03), "pink", u=6, rings=3)

    # 口鼻与胡须
    if kind == 2:
        w_beak = head_front_w(0.0, 0.48) + 0.026
        o((0, 0.482, w_beak), (0.128, 0.072, 0.1), "beak", u=10, rings=5)
    elif kind == 4:
        for q in (-1, 1):
            nu, nv = q * 0.032, 0.505
            o((nu, nv, head_front_w(nu, nv) + 0.004), (0.024, 0.02, 0.026), "frog_mouth", u=6, rings=3)
        # 4 段重叠连成柔和微笑弧（右端向下为正 tilt）
        for su in (-0.06, -0.02, 0.02, 0.06):
            sv = 0.426 + 0.022 * (su / 0.088) ** 2
            sw = head_front_w(su, sv) + 0.005
            slope = 0.022 * 2.0 * su / (0.088 ** 2)
            tilt = math.atan(slope)
            o((su, sv, sw), (0.058, 0.016, 0.028), "frog_mouth", u=8, rings=3, rot=ry_mat(tilt))
    else:
        mu, mv = 0.0, 0.456
        mw = head_front_w(mu, mv) + 0.028
        o((0, mv, mw), (0.202, 0.128, 0.106), "cream", u=10, rings=5)
        nose_cell = "nose_pink" if toy_id in (3, 9) else "nose_dark"
        nw = head_front_w(mu, mv) + 0.028 + 0.042
        nose_sz = (0.076, 0.052, 0.046) if kind == 5 else (0.064, 0.044, 0.04)
        o((0, 0.482, nw), nose_sz, nose_cell, u=6, rings=3)
        for q in (-1, 1):
            su, sv = q * 0.024, 0.44
            sw = mw + 0.046
            o((su, sv, sw), (0.054, 0.016, 0.022), "eye", u=6, rings=3, rot=ry_mat(q * 0.22))
        if kind == 3:
            for q in (-1, 1):
                for j in range(2):
                    du = q * (0.155 + j * 0.042)
                    dv = 0.442 - j * 0.015
                    dw = head_front_w(du, dv) + 0.004
                    o((du, dv, dw), (0.02, 0.02, 0.026), "eye", u=6, rings=3)

    # 物种特征补丁
    if toy_id == 3:
        # 橘子猫额头三道深橘虎斑竖纹（凸出低多边形头部表面）
        for su, sv, sh in ((-0.07, 0.625, 0.062), (0.0, 0.642, 0.082), (0.07, 0.625, 0.062)):
            sw = head_front_w(su, sv) + 0.004
            yaw = math.atan2(su, max(0.08, sw))
            o((su, sv, sw), (0.042, sh, 0.055), "stripe", u=8, rings=4, rot=rz_mat(-yaw))
    if toy_id == 9:
        sw = head_front_w(-0.045, 0.648) + 0.004
        o((-0.045, 0.648, sw), (0.13, 0.12, 0.036), "cream", u=8, rings=4, rot=ry_mat(-0.18))
        o((0.15, 0.14, -0.165), (0.065, 0.22, 0.065), "coat", u=8, rings=4, rot=ry_mat(-0.35))

    # 兔子小圆尾
    if kind == 0:
        o((0, 0.13, -0.175), (0.11, 0.105, 0.11), "tail_cream", u=6, rings=4)
    # 海豹身后一对贴身扁平小尾鳍（大半嵌入臀部后下方，不外挂）
    if kind == 5:
        for q in (-1, 1):
            o((q * 0.068, 0.062, -0.152), (0.11, 0.042, 0.13), "coat", u=6, rings=3, rot=ry_mat(q * 0.28))

    # 围巾与围巾扣
    o((0, 0.325, 0), (0.486, 0.104, 0.428), "scarf", u=12, rings=5)
    o((0.117, 0.256, 0.172), (0.1, 0.176, 0.064), "scarf", u=6, rings=4, pitch=0.14)
    o((0.108, 0.311, 0.2), (0.104, 0.09, 0.072), "buckle", u=6, rings=4)

    # 企鹅 / 海豹绒球帽
    if kind in (2, 5):
        o((0, 0.748, 0), (0.351, 0.071, 0.313), "scarf", u=10, rings=4)
        o((0, 0.79, 0), (0.283, 0.125, 0.271), "scarf", u=10, rings=5)
        o((0.038, 0.865, 0), (0.096, 0.096, 0.096), "cream", u=6, rings=4)

    # 荷叶蛙的小荷叶帽 + 荷花苞（帽檐前倾使正面清晰可见）
    if toy_id == 10:
        leaf_rot = rx_mat(0.34)
        mb.disc_leaf((0.0, 0.776, 0.012), 0.175, 0.022, "leaf", n=10, rot=leaf_rot)
        o((0.0, 0.804, 0.012), (0.032, 0.07, 0.032), "leaf_dark", u=6, rings=3)
        for k in range(3):
            ang = 2.0 * math.pi * k / 3.0
            px = 0.026 * math.cos(ang)
            pz_front = 0.026 * math.sin(ang)
            o((0.02 + px, 0.852, 0.012 + pz_front), (0.054, 0.096, 0.048), "lotus_pink", u=6, rings=4,
              rot=ry_mat(-0.24 * math.cos(ang)) @ rx_mat(0.24 * math.sin(ang)))
        o((0.02, 0.882, 0.012), (0.034, 0.04, 0.034), "lotus_yellow", u=6, rings=3)

    # 云朵兔额角的三球小云朵发夹（凸出于前额表面）
    if toy_id == 12:
        for (cu, cv, cs) in ((-0.062, 0.708, 0.092), (-0.106, 0.69, 0.072), (-0.018, 0.69, 0.07)):
            cw = head_front_w(cu, cv) + 0.016
            o((cu, cv, cw), (cs, cs * 0.88, cs * 0.8), "cloud", u=8, rings=4)

    mat.node_tree.update_tag()
    obj = mb.build_object("Plush_%02d_%s" % (toy_id + 1, name), mat)

    # 缩放到目标总高、水平居中、底面精确归零（Blender Z=0 -> Godot min_y=0）
    zs = [v[2] for v in mb.verts]
    xs = [v[0] for v in mb.verts]
    ys = [v[1] for v in mb.verts]
    natural_h = max(zs) - min(zs)
    s = target_h / natural_h
    cx = 0.5 * (max(xs) + min(xs))
    cy = 0.5 * (max(ys) + min(ys))
    z0 = min(zs)
    for v in obj.data.vertices:
        v.co.x = (v.co.x - cx) * s
        v.co.y = (v.co.y - cy) * s
        v.co.z = (v.co.z - z0) * s
    # 消除浮点残差：精确平移使 min(z) == 0.0
    min_z = min(v.co.z for v in obj.data.vertices)
    for v in obj.data.vertices:
        v.co.z -= min_z
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    obj.data.update()

    mesh = obj.data
    mesh.calc_loop_triangles()
    return obj, atlas, {
        "triangles_blender": len(mesh.loop_triangles),
        "natural_proto_height": natural_h,
        "target_height_m": target_h,
    }


# =====================================================================
# 四、导出与 GLB 回读校验、index.json 生成
# =====================================================================

def parse_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2:
        raise RuntimeError("无效 GLB: " + path)
    off = 12
    js = None
    bin_chunk = b""
    while off < length:
        clen, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            bin_chunk = chunk
        off += 8 + clen
    return js, bin_chunk


def glb_metrics(path):
    js, bin_chunk = parse_glb(path)
    meshes = js.get("meshes", [])
    tri_total = 0
    prim_count = 0
    pos_min = [float("inf")] * 3
    pos_max = [float("-inf")] * 3
    for m in meshes:
        for p in m["primitives"]:
            prim_count += 1
            if "indices" in p:
                tri_total += js["accessors"][p["indices"]]["count"] // 3
            else:
                tri_total += js["accessors"][p["attributes"]["POSITION"]]["count"] // 3
            acc = js["accessors"][p["attributes"]["POSITION"]]
            for k in range(3):
                pos_min[k] = min(pos_min[k], acc["min"][k])
                pos_max[k] = max(pos_max[k], acc["max"][k])
    mats = js.get("materials", [])
    imgs = js.get("images", [])
    ext_uris = [img["uri"] for img in imgs if "uri" in img]
    tex_dims = []
    for img in imgs:
        if "bufferView" in img:
            bv = js["bufferViews"][img["bufferView"]]
            boff = bv.get("byteOffset", 0)
            png = bin_chunk[boff: boff + bv["byteLength"]]
            w, h = struct.unpack_from(">II", png, 16)
            tex_dims.append([w, h])
    return {
        "triangles": tri_total,
        "mesh_count": len(meshes),
        "primitive_count": prim_count,
        "material_count": len(mats),
        "image_count": len(imgs),
        "embedded_textures_only": len(ext_uris) == 0 and len(imgs) >= 1,
        "external_uris": ext_uris,
        "texture_dims": tex_dims,
        "min_m": [round(v, 6) for v in pos_min],
        "max_m": [round(v, 6) for v in pos_max],
        "bounds_m": [round(pos_max[k] - pos_min[k], 6) for k in range(3)],
        "min_y": round(pos_min[1], 6),
        "height_m": round(pos_max[1] - pos_min[1], 6),
        "roughness_factor": mats[0].get("pbrMetallicRoughness", {}).get("roughnessFactor", 1.0) if mats else None,
        "has_orm_texture": bool(mats and "metallicRoughnessTexture" in mats[0].get("pbrMetallicRoughness", {})),
        "has_normal_texture": bool(mats and "normalTexture" in mats[0]),
        "has_base_texture": bool(mats and "baseColorTexture" in mats[0].get("pbrMetallicRoughness", {})),
    }


def main():
    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT_DIR, exist_ok=True)
    items = []
    for toy_id, name in enumerate(TOYS):
        kind = toy_id % 6
        obj, atlas, info = build_plush(toy_id, name)
        file_name = "plush_%02d.glb" % (toy_id + 1)
        out_path = os.path.join(OUT_DIR, file_name)

        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.scene.view_layers[0].objects.active = obj

        tri_b = info["triangles_blender"]
        if tri_b > MAX_TRIS:
            raise RuntimeError("%s 三角面 %d 超出上限 %d" % (file_name, tri_b, MAX_TRIS))

        bpy.ops.export_scene.gltf(
            filepath=out_path,
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=True,
            export_image_format="AUTO",
            export_materials="EXPORT",
            export_normals=True,
            export_texcoords=True,
            export_cameras=False,
            export_lights=False,
        )

        gm = glb_metrics(out_path)
        if gm["triangles"] > MAX_TRIS or gm["triangles"] != tri_b:
            raise RuntimeError("%s 导出后三角数异常: blender=%d glb=%d" % (file_name, tri_b, gm["triangles"]))
        if not (0.24 <= gm["height_m"] <= 0.32):
            raise RuntimeError("%s 高度越界: %.4f" % (file_name, gm["height_m"]))
        if abs(gm["min_y"]) > 1e-5:
            raise RuntimeError("%s 底面未贴地: min_y=%.6f" % (file_name, gm["min_y"]))
        if not (gm["embedded_textures_only"] and gm["primitive_count"] == 1
                and gm["mesh_count"] == 1 and gm["material_count"] == 1):
            raise RuntimeError("%s 材质/贴图/网格结构不合规: %s" % (file_name, gm))
        for tw, th in gm["texture_dims"]:
            if not (256 <= tw <= 512 and 256 <= th <= 512):
                raise RuntimeError("%s 贴图尺寸越界: %dx%d" % (file_name, tw, th))

        with open(out_path, "rb") as f:
            sha = hashlib.sha256(f.read()).hexdigest()

        rel_glb = "game/art/props/plush/" + file_name
        items.append({
            "index": toy_id,
            "id": "plush_%02d" % (toy_id + 1),
            "name": name,
            "file": file_name,
            "path": rel_glb,
            "glb_path": rel_glb,
            "res_path": "res://art/props/plush/" + file_name,
            "plush_key": "plush_%d" % toy_id,
            "toy_index": toy_id,
            "machine_id": toy_id,
            "save_key": "plush_%d" % toy_id,
            "arcade_toy_name": TOYS[toy_id],
            "kind": KIND_NAMES[kind],
            "species": KIND_ZH[kind],
            "kind_id": kind,
            "coat_color": COATS[toy_id],
            "scarf_color": CABINET_PAINT[(toy_id + 3) % 13],
            "category": "props",
            "source": "game/snow_street/arcade.gd TOYS[%d]; tools/snow_arcade.js plush07(id=%d)" % (toy_id, toy_id),
            "generator": "Blender 5.2 tools/build_plush_13_blender.py",
            "triangles": gm["triangles"],
            "height_m": gm["height_m"],
            "min_y": gm["min_y"],
            "bounds_m": gm["bounds_m"],
            "sha256": sha,
            "texture_max_px": max(max(t) for t in gm["texture_dims"]),
            "texture_size": gm["texture_dims"][0] if gm["texture_dims"] else None,
            "texture_count": gm["image_count"],
            "draw_calls": gm["primitive_count"],
            "front_axis": "+Z",
            "status": "generated_local_checked",
        })
        print("[PLUSH] %02d %s kind=%s tris=%d h=%.4f bounds=%s minY=%.6f size=%.1fKB"
              % (toy_id + 1, name, KIND_NAMES[kind], gm["triangles"], gm["height_m"],
                 gm["bounds_m"], gm["min_y"], os.path.getsize(out_path) / 1024.0))

        # 清理场景对象与已内嵌图像，避免下一只残留（对象名唯一即可，但清空省内存）
        bpy.data.objects.remove(obj, do_unlink=True)
        for block_collection in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
            for block in list(block_collection):
                if block.users == 0:
                    block_collection.remove(block)

    index_doc = {
        "schema_version": 1,
        "count": 13,
        "source": {
            "toy_names": "game/snow_street/arcade.gd (TOYS, line 97)",
            "prototype": "tools/snow_arcade.js plush07 / plushCoats07 / cabinetPaint07 (lines 235-287)",
        },
        "generator": "Blender 5.2 tools/build_plush_13_blender.py",
        "units": "米（1 glTF 单位 = 1 米）",
        "coordinate_convention": "Godot/glTF Y-up，正面朝 +Z（面向玩家），原点位于底面中心，min_y=0.000",
        "naming_mapping": "plush_01.glb..plush_13.glb 一一对应 TOYS[0]..TOYS[12]（机台 machine_id=0..12，玩偶存档键 plush_0..plush_12）",
        "accessory_mapping_note": "plush_home.gd 当前复制 Hall/Prize%d（MultiMesh），后续接入独立 GLB 时按 toy_index 或 plush_key 从本清单映射，本单未改动 GDScript。",
        "triangles_max": MAX_TRIS,
        "roughness_nominal": 0.9,
        "items": items,
    }
    index_path = os.path.join(OUT_DIR, "index.json")
    with open(index_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(index_doc, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("[PLUSH] 全部 13 款导出与回读校验通过，耗时 %.1fs，清单: %s" % (time.time() - t0, index_path))


if __name__ == "__main__":
    main()
