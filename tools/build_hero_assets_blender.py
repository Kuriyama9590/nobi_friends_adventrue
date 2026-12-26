"""圣诞 Demo 英雄级资产 Blender 5.2 生成脚本。

运行（仓库根目录，后台）：
  "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" --background --python tools/build_hero_assets_blender.py

产出（贴图全部嵌入 glb，不在仓库留下外部贴图文件）：
  game/art/creatures/reindeer_rig.glb     驯鹿骨骼蒙皮 + 5 段步态动画 + 1024px 冬毛 PBR
  game/art/props/chestnut_roaster.glb     栗子炉 + Axle/IronDrum 旋转子层级 + 512px PBR

坐标约定：Godot 米制、Y 向上、正面（顾客/前方）朝 +Z，底面中心 y=0。
Blender 内部 (x, y, z) 经 export_yup 转为 Godot (x, z, -y)，脚本用 G(x, y, z) 从 Godot 坐标转 Blender。
"""

from __future__ import annotations

import math
import os
import struct
import sys
import tempfile
import zlib
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_REINDEER = REPO_ROOT / "game" / "art" / "creatures" / "reindeer_rig.glb"
OUT_ROASTER = REPO_ROOT / "game" / "art" / "props" / "chestnut_roaster.glb"
TEX_DIR = Path(tempfile.gettempdir()) / "nobi_hero_assets_tex"
TEX_DIR.mkdir(parents=True, exist_ok=True)


def G(x: float, y: float, z: float) -> Vector:
    """Godot 坐标 -> Blender 坐标。"""
    return Vector((x, -z, y))


def hex_rgb(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    # 转到线性空间，供 COLOR_0 与材质系数使用
    srgb = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb)


def srgb_hex(h: str) -> tuple[float, float, float]:
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def lerp(a, b, t: float):
    return a + (b - a) * t


def clamp(x: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return max(lo, min(hi, x))


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = clamp((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def color_lerp(a, b, t: float):
    return tuple(lerp(a[i], b[i], clamp(t)) for i in range(3))


# ---------------------------------------------------------------------------
# 程序化贴图（numpy + 纯 Python PNG 编码，Blender 内嵌 GLB）
# ---------------------------------------------------------------------------

def write_png(path: Path, arr: np.ndarray) -> None:
    arr = np.ascontiguousarray(np.clip(arr, 0, 255).astype(np.uint8))
    h, w, c = arr.shape
    raw = b"".join(b"\x00" + arr[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6 if c == 4 else 2, 0, 0, 0)
    blob = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    path.write_bytes(blob)


def tile_noise(size: int, cells: int, rng: np.random.Generator) -> np.ndarray:
    grid = rng.random((cells, cells), dtype=np.float32)
    yy = np.arange(size, dtype=np.float32) * cells / size
    xx = np.arange(size, dtype=np.float32) * cells / size
    y0 = np.floor(yy).astype(int) % cells
    x0 = np.floor(xx).astype(int) % cells
    fy = yy - np.floor(yy)
    fx = xx - np.floor(xx)
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    g00 = grid[np.ix_(y0, x0)]
    g10 = grid[np.ix_((y0 + 1) % cells, x0)]
    g01 = grid[np.ix_(y0, (x0 + 1) % cells)]
    g11 = grid[np.ix_((y0 + 1) % cells, (x0 + 1) % cells)]
    return (g00 * (1 - fx)[None, :] + g01 * fx[None, :]) * (1 - fy)[:, None] + \
           (g10 * (1 - fx)[None, :] + g11 * fx[None, :]) * fy[:, None]


def fbm(size: int, base_cells: int, octaves: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    out = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    total = 0.0
    for o in range(octaves):
        cells = base_cells * (2 ** o)
        if cells > size:
            break
        out += tile_noise(size, cells, rng) * amp
        total += amp
        amp *= 0.5
    return out / total


def normal_from_height(height: np.ndarray, strength: float = 2.5) -> np.ndarray:
    h = height
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    nx = -dx
    ny = dy  # OpenGL 法线约定（Blender 默认），图像上方为 +v
    nz = np.ones_like(h)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([nx / length, ny / length, nz / length], axis=-1)
    return np.clip((rgb * 0.5 + 0.5) * 255.0, 0, 255)


def build_pbr_material(name: str, alb: np.ndarray, orm: np.ndarray, nrm: np.ndarray,
                       rough_fallback: float = 0.7, metal_fallback: float = 0.0,
                       emissive_np: np.ndarray | None = None) -> bpy.types.Material:
    p = TEX_DIR / name
    alb_path = p.with_name(name + "_albedo.png")
    orm_path = p.with_name(name + "_orm.png")
    nrm_path = p.with_name(name + "_normal.png")
    write_png(alb_path, alb)
    write_png(orm_path, orm)
    write_png(nrm_path, nrm)

    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Metallic"].default_value = 1.0

    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = bpy.data.images.load(str(alb_path))
    t_alb.image.colorspace_settings.name = "sRGB"
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    t_orm = nt.nodes.new("ShaderNodeTexImage")
    t_orm.image = bpy.data.images.load(str(orm_path))
    t_orm.image.colorspace_settings.name = "Non-Color"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(t_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    grp = bpy.data.node_groups.get("glTF Material Output")
    if grp is None:
        grp = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        grp.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    go = nt.nodes.new("ShaderNodeGroup")
    go.node_tree = grp
    nt.links.new(sep.outputs["Red"], go.inputs["Occlusion"])

    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = bpy.data.images.load(str(nrm_path))
    t_nrm.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 1.0
    nt.links.new(t_nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

    if emissive_np is not None:
        em_path = p.with_name(name + "_emissive.png")
        write_png(em_path, emissive_np)
        t_em = nt.nodes.new("ShaderNodeTexImage")
        t_em.image = bpy.data.images.load(str(em_path))
        t_em.image.colorspace_settings.name = "sRGB"
        nt.links.new(t_em.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.6
    return mat


def simple_material(name: str, color_hex: str, roughness: float, metallic: float = 0.0,
                    coat: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    r, g, b = hex_rgb(color_hex)
    bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if coat > 0:
        bsdf.inputs["Coat Weight"].default_value = coat
    return mat


def make_roaster_materials() -> dict[str, bpy.types.Material]:
    S = 512
    # 1. 铸铁（暖黑锻铁，微锤纹与烟熏色差）
    n = fbm(S, 8, 5, 101)
    fine = fbm(S, 64, 2, 102)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    streak = 0.5 + 0.5 * np.sin(xx * 0.35 + fbm(S, 12, 2, 103) * 9.0)
    tone = 0.72 + 0.5 * n + 0.12 * (fine - 0.5) - 0.08 * streak
    base = np.array(srgb_hex("3b3538"), dtype=np.float32)[None, None, :] * tone[:, :, None]
    alb = np.clip(base, 0, 255)
    rough = np.clip(0.44 + 0.24 * n + 0.08 * streak, 0.3, 0.8)
    metal = np.clip(0.82 - 0.18 * (1 - n), 0.55, 0.95)
    ao = np.clip(0.78 + 0.22 * n, 0, 1)
    orm = np.stack([ao, rough, metal], axis=-1) * 255.0
    nrm = normal_from_height(n * 0.6 + fine * 0.4, 3.0)
    iron = build_pbr_material("RoasterCastIron", alb, orm, nrm)

    # 2. 紫铜/黄铜箍与铆钉
    n2 = fbm(S, 10, 4, 201)
    brush = tile_noise(S, 4, np.random.default_rng(202))
    brush_y = np.repeat(brush.mean(axis=1, keepdims=True), S, axis=1)
    brush = 0.7 * brush_y + 0.3 * fine
    base2 = np.array(srgb_hex("c4814e"), dtype=np.float32)[None, None, :] * (0.78 + 0.42 * n2[:, :, None])
    patina = np.clip((fbm(S, 16, 3, 203) - 0.64) * 4.0, 0, 1) * 0.28
    patina_col = np.array(srgb_hex("4f7d6b"), dtype=np.float32)[None, None, :]
    alb2 = base2 * (1 - patina[:, :, None]) + patina_col * patina[:, :, None]
    orm2 = np.stack([np.full_like(n2, 0.96), np.clip(0.26 + 0.22 * n2 + 0.2 * patina, 0.2, 0.7),
                     np.full_like(n2, 0.94)], axis=-1) * 255.0
    nrm2 = normal_from_height(brush * 0.25 + n2 * 0.35, 1.8)
    copper = build_pbr_material("RoasterCopper", np.clip(alb2, 0, 255), orm2, nrm2)

    # 3. 耐火砖石炉座（错缝砖纹 + 灰缝，全部在 512px 贴图内，省面数）
    mortar = np.zeros((S, S), dtype=np.float32)
    rows = 16
    cols = 8
    rh = S / rows
    cw = S / cols
    brick_id = np.zeros((S, S), dtype=np.float32)
    for r in range(rows):
        y0, y1 = int(r * rh), int((r + 1) * rh)
        off = 0.5 * cw if r % 2 else 0.0
        for c in range(-1, cols + 1):
            x0 = int(c * cw + off)
            x1 = int((c + 1) * cw + off)
            xs0, xs1 = max(0, x0), min(S, x1)
            if xs1 > xs0:
                sub = brick_id[y0:y1, xs0:xs1]
                sub[:] = ((r * 31 + (c % cols) * 17) % 13) / 13.0
    mortar_mask = np.zeros((S, S), dtype=np.float32)
    for r in range(rows):
        ya = int(round(r * rh))
        yb = int(round((r + 1) * rh)) - 1
        mortar_mask[max(0, ya - 1):min(S, ya + 2), :] = 1.0
        mortar_mask[max(0, yb - 1):min(S, yb + 1), :] = 1.0
        off = 0.5 * cw if r % 2 else 0.0
        for c in range(cols + 1):
            xc = int(round(c * cw + off)) % S
            mortar_mask[ya:yb, :] = mortar_mask[ya:yb, :]
            mortar_mask[ya:yb, max(0, xc - 1):min(S, xc + 2)] = 1.0
    grit = fbm(S, 48, 2, 301)
    warm = fbm(S, 6, 3, 302)
    brick_cols = np.array([srgb_hex("8c4630"), srgb_hex("7a3b2b"), srgb_hex("96553b"), srgb_hex("6b3529")],
                          dtype=np.float32)
    idx = np.clip((brick_id * 4).astype(int), 0, 3)
    bcol = brick_cols[idx] * (0.8 + 0.4 * warm[:, :, None]) * (0.88 + 0.24 * grit[:, :, None])
    mcol = np.array(srgb_hex("5d544c"), dtype=np.float32)[None, None, :] * (0.85 + 0.3 * grit[:, :, None])
    # 底部烟熏加深
    soot = np.clip(1.0 - yy / S, 0, 1) ** 2 * 0.35
    alb3 = (bcol * (1 - mortar_mask[:, :, None]) + mcol * mortar_mask[:, :, None]) * (1 - soot[:, :, None] * 0.5)
    height3 = (1 - mortar_mask) * 0.75 + grit * 0.25 - warm * 0.1
    orm3 = np.stack([np.clip(0.55 + 0.45 * (1 - mortar_mask), 0, 1),
                     np.clip(0.86 - 0.08 * grit, 0.7, 0.95),
                     np.zeros_like(n)], axis=-1) * 255.0
    nrm3 = normal_from_height(height3, 5.5)
    brick = build_pbr_material("RoasterHearthBrick", np.clip(alb3, 0, 255), orm3, nrm3)

    # 4. 红热炭床（自发光裂隙）
    c1 = fbm(S, 12, 4, 401)
    c2 = fbm(S, 28, 2, 402)
    crack = np.clip(1.0 - np.abs(c1 - 0.5) * 11.0, 0, 1) * np.clip(c2 * 1.5, 0, 1)
    hot = np.clip(crack + (c1 > 0.62).astype(np.float32) * 0.55, 0, 1)
    em_dark = np.array([0.04, 0.005, 0.0])[None, None, :]
    em_mid = np.array([0.95, 0.16, 0.01])[None, None, :]
    em_hot = np.array([1.0, 0.62, 0.12])[None, None, :]
    em = np.where(hot[:, :, None] < 0.55,
                  em_dark + (em_mid - em_dark) * (hot[:, :, None] / 0.55),
                  em_mid + (em_hot - em_mid) * ((hot[:, :, None] - 0.55) / 0.45))
    em_srgb = np.clip(np.power(np.clip(em, 0, 1), 1 / 2.2) * 255.0, 0, 255)
    alb4 = np.array(srgb_hex("21191a"), dtype=np.float32)[None, None, :] * (0.8 + 0.5 * c2[:, :, None])
    orm4 = np.stack([np.ones_like(n), np.full_like(n, 0.88), np.zeros_like(n)], axis=-1) * 255.0
    nrm4 = normal_from_height(c1 * 0.8 + c2 * 0.2, 6.0)
    ember = build_pbr_material("RoasterEmberCoal", np.clip(alb4, 0, 255), orm4, nrm4, emissive_np=em_srgb)

    # 5. 糖炒栗子壳（油亮栗褐 + 底部浅黄蒂痕）
    c5 = fbm(S, 14, 3, 501)
    alb5 = np.array(srgb_hex("7a3218"), dtype=np.float32)[None, None, :] * (0.85 + 0.35 * c5[:, :, None])
    orm5 = np.stack([np.full_like(n, 0.95), np.clip(0.3 + 0.15 * c5, 0.25, 0.55), np.zeros_like(n)], axis=-1) * 255.0
    nrm5 = normal_from_height(c5, 1.5)
    shell = build_pbr_material("RoasterChestnutShell", np.clip(alb5, 0, 255), orm5, nrm5)
    return {"iron": iron, "copper": copper, "brick": brick, "ember": ember, "shell": shell}


def make_reindeer_materials() -> dict[str, bpy.types.Material]:
    S = 1024
    # 1024px 冬毛贴图：细密顺毛丝缕 + 绒毛团簇明暗。整体偏亮，配合 COLOR_0 毛色阶还原部位色。
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    strand1 = 0.5 + 0.5 * np.sin(xx * 1.55 + fbm(S, 16, 3, 601) * 7.0 + yy * 0.12)
    strand2 = 0.5 + 0.5 * np.sin(xx * 3.3 + yy * 0.22 + fbm(S, 32, 2, 602) * 6.0)
    clump = fbm(S, 28, 4, 603)
    soft = fbm(S, 8, 3, 604)
    lum = np.clip(0.68 + 0.22 * strand1 + 0.12 * strand2 + 0.22 * (clump - 0.5) + 0.12 * (soft - 0.5), 0.45, 1.12)
    warm_tint = np.stack([lum * 1.0, lum * 0.985, lum * 0.96], axis=-1)
    alb = np.clip(warm_tint * 238.0, 0, 255)
    orm = np.stack([np.clip(0.82 + 0.18 * clump, 0, 1),
                    np.clip(0.8 + 0.14 * (1 - strand1) - 0.08 * clump, 0.65, 0.96),
                    np.zeros_like(lum)], axis=-1) * 255.0
    height = strand1 * 0.45 + strand2 * 0.2 + clump * 0.35
    nrm = normal_from_height(height, 3.2)
    fur = build_pbr_material("ReindeerWinterFur", alb, orm, nrm)
    return {
        "fur": fur,
        # 鹿角底色设白，颜色完全由 COLOR_0（antler_burr -> antler_tip 渐变）决定，避免二次叠乘变暗
        "bone": simple_material("ReindeerAntlerBone", "ffffff", 0.62, 0.0),
        "dark": simple_material("ReindeerKeratinNose", "2f2728", 0.36, 0.0, coat=0.15),
        "eye": simple_material("ReindeerEye", "2a1710", 0.11, 0.0, coat=0.6),
    }


# ---------------------------------------------------------------------------
# 网格构建器：顶点、面、UV、点域顶点色、蒙皮权重、逐面材质
# ---------------------------------------------------------------------------

class MeshBuilder:
    def __init__(self, name: str):
        self.name = name
        self.verts: list[Vector] = []
        self.faces: list[tuple[int, ...]] = []
        self.uvs: list[tuple[float, float]] = []  # 与 faces 内角点对应
        self.colors: list[tuple[float, float, float]] = []
        self.weights: list[list[tuple[str, float]]] = []
        self.mat_idx: list[int] = []

    def add_vert(self, p: Vector, col=(0.8, 0.8, 0.8), weights=None) -> int:
        self.verts.append(p.copy())
        self.colors.append(col)
        self.weights.append(list(weights or []))
        return len(self.verts) - 1

    def add_face(self, idxs, uvs, mat: int = 0) -> None:
        self.faces.append(tuple(idxs))
        self.uvs.extend(uvs)
        self.mat_idx.append(mat)

    def tri_count(self) -> int:
        return sum(len(f) - 2 for f in self.faces)

    def merge(self, other: "MeshBuilder", xform: Matrix | None = None, weights=None) -> None:
        base = len(self.verts)
        m = xform or Matrix.Identity(4)
        for i, v in enumerate(other.verts):
            w = weights if weights is not None else other.weights[i]
            self.add_vert(m @ v, other.colors[i], w)
        loop_cursor = 0
        for fi, f in enumerate(other.faces):
            self.faces.append(tuple(base + i for i in f))
            n = len(f)
            self.uvs.extend(other.uvs[loop_cursor:loop_cursor + n])
            loop_cursor += n
            self.mat_idx.append(other.mat_idx[fi])

    def to_object(self, materials: list[bpy.types.Material], smooth: bool = True,
                  sharp_angle_deg: float | None = None, armature: bpy.types.Object | None = None,
                  bevel: float = 0.0, bevel_segs: int = 2) -> bpy.types.Object:
        me = bpy.data.meshes.new(self.name + "Mesh")
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        me.update()
        uv_layer = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li in poly.loop_indices:
                uv_layer.data[li].uv = self.uvs[li]
        ca = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
        for i, c in enumerate(self.colors):
            ca.data[i].color = (c[0], c[1], c[2], 1.0)
        for m in materials:
            me.materials.append(m)
        for poly, mi in zip(me.polygons, self.mat_idx):
            poly.material_index = mi
            poly.use_smooth = smooth

        # 顶点组
        bone_names = set()
        for ws in self.weights:
            for bname, w in ws:
                if w > 1e-5:
                    bone_names.add(bname)
        obj = bpy.data.objects.new(self.name, me)
        scene = bpy.context.scene
        scene.collection.objects.link(obj)
        vgroups = {}
        for bn in sorted(bone_names):
            vgroups[bn] = obj.vertex_groups.new(name=bn)
        for vi, ws in enumerate(self.weights):
            for bn, w in ws:
                if w > 1e-5 and bn in vgroups:
                    vgroups[bn].add([vi], float(w), "REPLACE")

        if armature is not None:
            obj.parent = armature
            mod = obj.modifiers.new("Armature", "ARMATURE")
            mod.object = armature
            mod.use_deform_preserve_volume = False

        if bevel > 0.0:
            mod = obj.modifiers.new("Bevel", "BEVEL")
            mod.width = bevel
            mod.segments = bevel_segs
            mod.limit_method = "ANGLE"
            mod.angle_limit = math.radians(32)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=mod.name)

        if smooth and sharp_angle_deg is not None:
            me.set_sharp_from_angle(angle=math.radians(sharp_angle_deg))

        # 记录干净 UV 的最大值统计用
        me.update()
        return obj


# ---------------------------------------------------------------------------
# 通用几何体
# ---------------------------------------------------------------------------

def loft_rings(builder: MeshBuilder, rings: list[list[Vector]], cols: list,
               wss: list, uv_u_scale: float = 1.0, uv_v_scale: float = 1.0,
               mat: int = 0, cap_start: bool = True, cap_end: bool = True,
               v_coords: list[float] | None = None) -> None:
    n = len(rings)
    m = len(rings[0])
    vs = v_coords if v_coords is not None else [float(i) for i in range(n)]
    # 计算环绕周长方向 u，沿轴长度 v
    ring_u = []
    for i in range(n):
        u = [0.0]
        for j in range(1, m + 1):
            d = (rings[i][j % m] - rings[i][j - 1]).length
            u.append(u[-1] + d)
        total = max(u[-1], 1e-5)
        ring_u.append([x / total * m * uv_u_scale for x in u])

    ids = []
    for i in range(n):
        row = []
        for j in range(m):
            row.append(builder.add_vert(rings[i][j], cols[i][j % m], wss[i][j % m]))
        ids.append(row)

    centers = [sum(r, Vector()) / m for r in rings]
    for i in range(n - 1):
        seg = centers[i + 1] - centers[i]
        seg_len2 = seg.length_squared
        mid_c = (centers[i] + centers[i + 1]) * 0.5
        for j in range(m):
            j1 = (j + 1) % m
            u00, u10 = ring_u[i][j], ring_u[i][j + 1]
            u01, u11 = ring_u[i + 1][j], ring_u[i + 1][j + 1]
            # 处理接缝处 u 回绕，保持三角形 UV 连续
            if u10 - u00 < 0:
                u10 += m * uv_u_scale
            if u11 - u01 < 0:
                u11 += m * uv_u_scale
            v0, v1 = vs[i] * uv_v_scale, vs[i + 1] * uv_v_scale
            a, b, c, d = ids[i][j], ids[i][j1], ids[i + 1][j1], ids[i + 1][j]
            t1 = ([a, b, c], [(u00, v0), (u10, v0), (u11, v1)])
            t2 = ([a, c, d], [(u00, v0), (u11, v1), (u01, v1)])
            # 径向朝外自动校正（星形截面以环心径向为外法线参考）
            qmid = (builder.verts[a] + builder.verts[b] + builder.verts[c] + builder.verts[d]) * 0.25
            out_v = qmid - mid_c
            if seg_len2 > 1e-12:
                out_v = out_v - seg * (out_v.dot(seg) / seg_len2)
            va, vb, vc = (builder.verts[k] for k in t1[0])
            if (vb - va).cross(vc - va).dot(out_v) < 0.0:
                t1 = ([t1[0][0], t1[0][2], t1[0][1]], [t1[1][0], t1[1][2], t1[1][1]])
                t2 = ([t2[0][0], t2[0][2], t2[0][1]], [t2[1][0], t2[1][2], t2[1][1]])
            builder.add_face(t1[0], t1[1], mat)
            builder.add_face(t2[0], t2[1], mat)

    if cap_start:
        ci = builder.add_vert(centers[0], cols[0][0], wss[0][0])
        out_v = (centers[0] - centers[1]).normalized() if n > 1 else Vector((0, 0, 1))
        for j in range(m):
            j1 = (j + 1) % m
            f_idx = [ids[0][j1], ids[0][j], ci]
            f_uv = [(ring_u[0][j1], vs[0] * uv_v_scale), (ring_u[0][j], vs[0] * uv_v_scale),
                    (m * 0.5 * uv_u_scale, vs[0] * uv_v_scale - 0.05)]
            va, vb, vc = (builder.verts[k] for k in f_idx)
            if (vb - va).cross(vc - va).dot(out_v) < 0.0:
                f_idx = [f_idx[0], f_idx[2], f_idx[1]]
                f_uv = [f_uv[0], f_uv[2], f_uv[1]]
            builder.add_face(f_idx, f_uv, mat)
    if cap_end:
        ci = builder.add_vert(centers[-1], cols[-1][0], wss[-1][0])
        out_v = (centers[-1] - centers[-2]).normalized() if n > 1 else Vector((0, 0, 1))
        for j in range(m):
            j1 = (j + 1) % m
            f_idx = [ids[-1][j], ids[-1][j1], ci]
            f_uv = [(ring_u[-1][j], vs[-1] * uv_v_scale), (ring_u[-1][j1], vs[-1] * uv_v_scale),
                    (m * 0.5 * uv_u_scale, vs[-1] * uv_v_scale + 0.05)]
            va, vb, vc = (builder.verts[k] for k in f_idx)
            if (vb - va).cross(vc - va).dot(out_v) < 0.0:
                f_idx = [f_idx[0], f_idx[2], f_idx[1]]
                f_uv = [f_uv[0], f_uv[2], f_uv[1]]
            builder.add_face(f_idx, f_uv, mat)


def parallel_transport_frames(pts: list[Vector], up_hint: Vector = Vector((0, 0, 1))):
    tangents = []
    for i in range(len(pts)):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        tangents.append(t)
    u = up_hint - tangents[0] * up_hint.dot(tangents[0])
    if u.length < 1e-4:
        u = Vector((1, 0, 0)) - tangents[0] * tangents[0].x
    u.normalize()
    frames = []
    for t in tangents:
        u = (u - t * u.dot(t)).normalized()
        v = t.cross(u).normalized()
        frames.append((u, v, t))
    return frames


def tube_along_path(builder: MeshBuilder, pts_g: list[Vector], r_x: list[float], r_y: list[float],
                    sides: int = 10, col_fn=None, weight_fn=None, mat: int = 0,
                    cap_start: bool = True, cap_end: bool = True, flatten_exponent: float = 1.0,
                    sub_len: float | None = None) -> None:
    # 输入为 Godot 坐标点，内部转 Blender 构建
    pts = [G(p.x, p.y, p.z) for p in pts_g]
    if sub_len is not None:
        dense = []
        for i in range(len(pts) - 1):
            seg = pts[i + 1] - pts[i]
            steps = max(1, int(math.ceil(seg.length / sub_len)))
            for s in range(steps):
                t = s / steps
                dense.append(lerp(pts[i], pts[i + 1], t))
        dense.append(pts[-1])
        # 重采样半径
        new_rx, new_ry = [], []
        for k, p in enumerate(dense):
            # 找到原路径最近参数
            best_t = 0.0
            best_d = 1e9
            acc = 0.0
            total = sum((pts[i + 1] - pts[i]).length for i in range(len(pts) - 1))
            for i in range(len(pts) - 1):
                seg = pts[i + 1] - pts[i]
                sl = seg.length
                proj = clamp((p - pts[i]).dot(seg) / max(sl * sl, 1e-8))
                q = pts[i] + seg * proj
                d = (q - p).length_squared
                if d < best_d:
                    best_d = d
                    best_t = (acc + proj * sl) / max(total, 1e-8)
                acc += sl
            # 线性插值原半径
            pos = best_t * (len(r_x) - 1)
            i0 = min(int(pos), len(r_x) - 2)
            ft = pos - i0
            new_rx.append(lerp(r_x[i0], r_x[i0 + 1], ft))
            new_ry.append(lerp(r_y[i0], r_y[i0 + 1], ft))
        pts, r_x, r_y = dense, new_rx, new_ry

    frames = parallel_transport_frames(pts)
    rings, cols, wss, vs = [], [], [], []
    dist = 0.0
    for i, p in enumerate(pts):
        if i > 0:
            dist += (pts[i] - pts[i - 1]).length
        vs.append(dist)
        u, v, t = frames[i]
        row, crow, wrow = [], [], []
        for j in range(sides):
            a = 2 * math.pi * j / sides
            ca, sa = math.cos(a), math.sin(a)
            if flatten_exponent != 1.0:
                # 超椭圆指数使横截面更方正（驯鹿鼻梁/鹿角掌）
                ca = math.copysign(abs(ca) ** flatten_exponent, ca)
                sa = math.copysign(abs(sa) ** flatten_exponent, sa)
            row.append(p + u * (ca * r_x[i]) + v * (sa * r_y[i]))
            t_norm = i / max(1, len(pts) - 1)
            crow.append(col_fn(t_norm, a, j) if col_fn else (0.8, 0.8, 0.8))
            wrow.append(weight_fn(t_norm, i, a) if weight_fn else [])
        rings.append(row)
        cols.append(crow)
        wss.append(wrow)
    loft_rings(builder, rings, cols, wss, uv_u_scale=0.35, uv_v_scale=0.9, mat=mat,
               cap_start=cap_start, cap_end=cap_end, v_coords=vs)


def ellipsoid_into(builder: MeshBuilder, center_g: Vector, radii: tuple[float, float, float],
                   segs: int = 12, rings: int = 8, col=(0.8, 0.8, 0.8), weights=None,
                   mat: int = 0, basis_blender: Matrix | None = None) -> None:
    c = G(center_g.x, center_g.y, center_g.z)
    R = basis_blender or Matrix.Identity(3)
    # 旋转基（列向量）在 Blender 中
    # 极点封闭椭球（无退化面），自动按相对球心的径向保证外法线朝外
    def pt_at(i, j):
        th = math.pi * i / rings
        ph = math.tau * j / segs
        local = Vector((math.sin(th) * math.cos(ph) * radii[0],
                        -math.sin(th) * math.sin(ph) * radii[2],
                        math.cos(th) * radii[1]))
        return c + R @ local

    col_at = lambda i, j: (col if not callable(col) else col(i / rings, (j % segs) / segs))
    w_at = lambda i, j: (weights if not callable(weights) else weights(i / rings))
    mid_rows = [[builder.add_vert(pt_at(i, j), col_at(i, j), w_at(i, j)) for j in range(segs)]
                for i in range(1, rings)]
    top_i = builder.add_vert(pt_at(0, 0), col_at(0, 0), w_at(0, 0))
    bot_i = builder.add_vert(pt_at(rings, 0), col_at(rings, 0), w_at(rings, 0))

    def emit_tri(p0, p1, p2, uv0, uv1, uv2):
        out_v = (builder.verts[p0] + builder.verts[p1] + builder.verts[p2]) / 3.0 - c
        if (builder.verts[p1] - builder.verts[p0]).cross(builder.verts[p2] - builder.verts[p0]).dot(out_v) < 0:
            builder.add_face([p0, p2, p1], [uv0, uv2, uv1], mat)
        else:
            builder.add_face([p0, p1, p2], [uv0, uv1, uv2], mat)

    for j in range(segs):
        j1 = (j + 1) % segs
        u0, u1 = j / segs, (j + 1) / segs
        emit_tri(top_i, mid_rows[0][j], mid_rows[0][j1], ((u0 + u1) * 0.5, 0.0), (u0, 1 / rings), (u1, 1 / rings))
    for i in range(len(mid_rows) - 1):
        v0, v1 = (i + 1) / rings, (i + 2) / rings
        for j in range(segs):
            j1 = (j + 1) % segs
            u0, u1 = j / segs, (j + 1) / segs
            emit_tri(mid_rows[i][j], mid_rows[i + 1][j], mid_rows[i + 1][j1], (u0, v0), (u0, v1), (u1, v1))
            emit_tri(mid_rows[i][j], mid_rows[i + 1][j1], mid_rows[i][j1], (u0, v0), (u1, v1), (u1, v0))
    for j in range(segs):
        j1 = (j + 1) % segs
        u0, u1 = j / segs, (j + 1) / segs
        emit_tri(mid_rows[-1][j], bot_i, mid_rows[-1][j1],
                 (u0, (rings - 1) / rings), ((u0 + u1) * 0.5, 1.0), (u1, (rings - 1) / rings))


def box_into(builder: MeshBuilder, center_g: Vector, size_g: tuple[float, float, float],
             col=(0.8, 0.8, 0.8), weights=None, mat: int = 0, rot_euler_blender=(0, 0, 0),
             bevel: float = 0.0, uv_scale: float = 1.5) -> None:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", profile=0.5)
    bm.verts.ensure_lookup_table()
    R = Euler_to_mat(rot_euler_blender)
    c = G(center_g.x, center_g.y, center_g.z)
    vmap = {}
    for v in bm.verts:
        local = Vector((v.co.x * size_g[0], -v.co.z * size_g[2], v.co.y * size_g[1]))
        wp = c + R @ local
        vmap[v.index] = builder.add_vert(wp, col, weights)
    for f in bm.faces:
        idxs = [vmap[v.index] for v in f.verts]
        # 按主导法线做平面投影 UV
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        uvs = []
        for idx in idxs:
            p = builder.verts[idx] - c
            if ax >= ay and ax >= az:
                uv = (p.y * uv_scale, p.z * uv_scale)
            elif ay >= ax and ay >= az:
                uv = (p.x * uv_scale, p.z * uv_scale)
            else:
                uv = (p.x * uv_scale, p.y * uv_scale)
            uvs.append(uv)
        builder.faces.append(tuple(idxs))
        builder.uvs.extend(uvs)
        builder.mat_idx.append(mat)
    bm.free()


def Euler_to_mat(rot) -> Matrix:
    from mathutils import Euler
    return Euler(rot, "XYZ").to_matrix()


def lathe_profile(builder: MeshBuilder, profile_rz: list[tuple[float, float]], segs: int,
                  center_blender: Vector, axis_dir_blender: Vector, up_hint: Vector,
                  mat_fn=None, uv_scale: float = 1.0) -> None:
    """绕 axis_dir 旋转截面 (r, s)（s 沿轴向）。profile 按顺序闭合或开放。"""
    ax = axis_dir_blender.normalized()
    u = up_hint - ax * up_hint.dot(ax)
    u.normalize()
    v = u.cross(ax).normalized()
    rings, cols, wss, vs = [], [], [], []
    dist = 0.0
    for i, (r, s) in enumerate(profile_rz):
        if i > 0:
            dist += math.hypot(r - profile_rz[i - 1][0], s - profile_rz[i - 1][1])
        row = []
        for j in range(segs):
            a = 2 * math.pi * j / segs
            p = center_blender + ax * s + (u * math.cos(a) + v * math.sin(a)) * r
            row.append(p)
        rings.append(row)
        cols.append([(0.8, 0.8, 0.8)] * segs)
        wss.append([[]] * segs)
        vs.append(dist)
    # 直接构建以支持逐面材质
    ids = [[builder.add_vert(rings[i][j], (0.8, 0.8, 0.8), []) for j in range(segs)] for i in range(len(rings))]
    for i in range(len(rings) - 1):
        mi = mat_fn(i) if mat_fn else 0
        for j in range(segs):
            j1 = (j + 1) % segs
            u0 = j / segs * 3.0 * uv_scale
            u1 = (j + 1) / segs * 3.0 * uv_scale
            v0, v1 = vs[i] * uv_scale, vs[i + 1] * uv_scale
            a, b, c, d = ids[i][j], ids[i][j1], ids[i + 1][j1], ids[i + 1][j]
            dr = profile_rz[i + 1][0] - profile_rz[i][0]
            ds = profile_rz[i + 1][1] - profile_rz[i][1]
            # 截面外法线在 (r, ax) 平面为 (ds, -dr)
            out_dir = u * ds - ax * dr
            p_a, p_d, p_c = builder.verts[a], builder.verts[d], builder.verts[c]
            if (p_d - p_a).cross(p_c - p_a).dot(out_dir) < 0:
                builder.add_face([a, b, c], [(u0, v0), (u1, v0), (u1, v1)], mi)
                builder.add_face([a, c, d], [(u0, v0), (u1, v1), (u0, v1)], mi)
            else:
                builder.add_face([a, d, c], [(u0, v0), (u0, v1), (u1, v1)], mi)
                builder.add_face([a, c, b], [(u0, v0), (u1, v1), (u1, v0)], mi)


# ---------------------------------------------------------------------------
# 1. 栗子炉 chestnut_roaster.glb
# ---------------------------------------------------------------------------

def build_chestnut_roaster(mats: dict[str, bpy.types.Material]) -> None:
    scene = bpy.context.scene
    scene.render.fps = 30

    # 材质槽顺序固定：0 brick, 1 iron, 2 copper, 3 ember, 4 shell
    mat_order = ["brick", "iron", "copper", "ember", "shell"]

    # --- Frame：砖石炉座 + 石台 + 支架轴承 + 前炉口炉排 + 收集盘（严格控面） ---
    frame_mb = MeshBuilder("RoasterFrame")

    def add_box_b(mb, c, sz, mat_i, bevel=0.0, rot=(0, 0, 0), uv_scale=1.3):
        if bevel <= 0.0005:
            # 无倒角素盒子：12 面，使用光滑渲染但开启角度锐边，靠法线贴图出倒角感
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1.0)
            bm.verts.ensure_lookup_table()
            R = Euler_to_mat(rot)
            center_b = G(c[0], c[1], c[2])
            vmap = {}
            for v in bm.verts:
                local = Vector((v.co.x * sz[0], -v.co.z * sz[2], v.co.y * sz[1]))
                vmap[v.index] = mb.add_vert(center_b + R @ local, (1, 1, 1), [])
            for f in bm.faces:
                idxs = [vmap[v.index] for v in f.verts]
                n = R @ Vector((f.normal.x, -f.normal.z, f.normal.y))
                ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
                uvs = []
                for idx in idxs:
                    p = mb.verts[idx] - center_b
                    if ax >= ay and ax >= az:
                        uv = (p.y * uv_scale, p.z * uv_scale)
                    elif ay >= ax and ay >= az:
                        uv = (p.x * uv_scale, p.z * uv_scale)
                    else:
                        uv = (p.x * uv_scale, p.y * uv_scale)
                    uvs.append(uv)
                mb.faces.append(tuple(idxs))
                mb.uvs.extend(uvs)
                mb.mat_idx.append(mat_i)
            bm.free()
        else:
            box_into(mb, Vector(c), sz, col=(1, 1, 1), mat=mat_i, rot_euler_blender=rot,
                     bevel=bevel, uv_scale=uv_scale)

    cx, cz = -0.154, -0.493
    # 底部铸铁防潮座脚（4 只）
    for dx in (-0.66, 0.66):
        for dz in (-0.30, 0.30):
            add_box_b(frame_mb, (cx + dx, 0.035, cz + dz), (0.14, 0.07, 0.14), 1)
    # 主砖砌炉体 + 铸铁底圈 + 石材压顶
    add_box_b(frame_mb, (cx, 0.36, cz), (1.56, 0.56, 0.74), 0, uv_scale=0.85)
    add_box_b(frame_mb, (cx, 0.085, cz), (1.63, 0.07, 0.81), 1)
    add_box_b(frame_mb, (cx, 0.665, cz), (1.70, 0.06, 0.86), 0, uv_scale=0.9)
    # 正面凸出砌砖（错缝，省面但近看有砖层台阶；砖体 5 面外露面）
    for row in range(3):
        y = 0.16 + row * 0.17
        off = 0.11 if row % 2 else 0.0
        for k in range(-3, 4):
            bx = cx + k * 0.225 + off
            if abs(bx - cx) < 0.44 and y < 0.56:
                continue
            if abs(bx - cx) > 0.48 and row == 1:
                continue  # 保留两侧主砖层台阶，次砖靠砖纹贴图表现
            add_box_b(frame_mb, (bx, y, cz + 0.368), (0.208, 0.15, 0.028), 0, uv_scale=2.4)
    # 正面炉膛开口：铁框 + 竖炉排 + 铜横档
    front_z = cz + 0.375
    for sy in (-1, 1):
        add_box_b(frame_mb, (cx, 0.36 + sy * 0.19, front_z + 0.012), (0.94, 0.034, 0.04), 1)
    for sx in (-1, 1):
        add_box_b(frame_mb, (cx + sx * 0.45, 0.36, front_z + 0.012), (0.036, 0.38, 0.04), 1)
    for i in range(-4, 5):
        add_box_b(frame_mb, (cx + i * 0.09, 0.36, front_z + 0.02), (0.018, 0.34, 0.018), 1)
    add_box_b(frame_mb, (cx, 0.28, front_z + 0.026), (0.82, 0.02, 0.018), 2)

    # 两侧托架立柱、斜撑、轴承座（轴承中心贴 AXIS=(-0.154, 0.752, -0.248)，倾角 -0.224）
    axis_g = Vector((-0.154, 0.752, -0.248))
    tilt = -0.224
    axis_dir_g = Vector((0, -math.sin(tilt), math.cos(tilt))).normalized()
    axis_b_dir = G(0, axis_dir_g.y, axis_dir_g.z).normalized()
    for d in (-1, 1):
        sx = cx + 0.58 * d
        add_box_b(frame_mb, (sx, 0.83, -0.245), (0.07, 0.26, 0.10), 1)
        for dz in (-0.16, 0.16):
            tpts = [Vector((sx, 0.74, -0.245 + dz)),
                    Vector((axis_g.x + 0.47 * d, axis_g.y - 0.085, axis_g.z + dz * 0.6))]
            tube_along_path(frame_mb, tpts, [0.018, 0.018], [0.018, 0.018], sides=5,
                            col_fn=lambda t, a, j: (1, 1, 1), cap_start=False, cap_end=False)
        bearing_c = Vector((axis_g.x + 0.50 * d, axis_g.y, axis_g.z))
        lathe_profile(frame_mb, [(0.07, -0.05), (0.10, -0.04), (0.10, 0.04), (0.07, 0.05)],
                      12, G(bearing_c.x, bearing_c.y, bearing_c.z), axis_b_dir,
                      Vector((1, 0, 0)), mat_fn=lambda i: 1)

    # 修正 frame_mb 中支架斜撑材质索引：按几何位置判定（砖体以外、高度 0.73~0.71 处细管）
    # 改为在 tube_along_path 支持 mat 参数（下面统一重跑一次修正）
    # 左侧驱动电机壳与散热铜条
    motor_c = Vector((cx - 0.80, 0.50, cz - 0.06))
    add_box_b(frame_mb, tuple(motor_c), (0.20, 0.28, 0.36), 1)
    for k in range(-2, 3):
        add_box_b(frame_mb, (motor_c.x, motor_c.y + k * 0.045, motor_c.z + 0.182), (0.15, 0.018, 0.016), 2)

    # 炉口下方铜边接栗托盘
    tray_c = Vector((cx + 0.05, 0.72, front_z - 0.03))
    add_box_b(frame_mb, tuple(tray_c), (0.78, 0.02, 0.27), 2, uv_scale=2.0)
    add_box_b(frame_mb, (tray_c.x, tray_c.y + 0.025, tray_c.z + 0.13), (0.78, 0.035, 0.014), 2)
    for sx in (-1, 1):
        add_box_b(frame_mb, (tray_c.x + sx * 0.385, tray_c.y + 0.025, tray_c.z), (0.014, 0.035, 0.27), 2)
    # 铜铲
    tube_along_path(frame_mb, [Vector((tray_c.x + 0.29, tray_c.y + 0.02, tray_c.z - 0.05)),
                               Vector((tray_c.x + 0.36, tray_c.y + 0.03, tray_c.z + 0.11))],
                    [0.01, 0.01], [0.01, 0.01], sides=6, mat=2)
    add_box_b(frame_mb, (tray_c.x + 0.27, tray_c.y + 0.018, tray_c.z - 0.09), (0.07, 0.01, 0.075), 2)

    # 托盘上炒栗子簇 7 颗（低模圆栗，油亮栗褐材质）
    rng = np.random.default_rng(42)
    for i in range(7):
        ox = float(rng.uniform(-0.28, 0.28)) + tray_c.x
        oz = tray_c.z + float(rng.uniform(-0.08, 0.08))
        oy = tray_c.y + 0.032 + (0.026 if i >= 5 else 0.0)
        s = float(rng.uniform(0.034, 0.042))
        _chestnut_mesh(frame_mb, Vector((ox, oy, oz)), s, float(rng.uniform(0, math.tau)),
                       col=(1.0, 0.95, 0.9), mat_i=4, segs=5, rings=2)

    # 修复 frame 中细圆管默认材质槽：凡 z 位于后侧斜撑且 y>0.7 的 brick 面改为铁
    for fi, f in enumerate(frame_mb.faces):
        if frame_mb.mat_idx[fi] == 0 and len(f) == 3:
            # 圆管三角面：顶点平均 z 在 -0.42~-0.15 之间且 y>0.70 且不在炉座主体上
            cy = sum(frame_mb.verts[i].z for i in f) / 3.0  # Blender z = Godot y
            if cy > 0.71:
                frame_mb.mat_idx[fi] = 1

    frame_mb.to_object([mats[k] for k in mat_order], smooth=True, sharp_angle_deg=34)

    # --- Embers：炉膛内红热炭床（自发光背板 + 炭块，透过炉排可见） ---
    ember_mb = MeshBuilder("EmberCoalBed")
    add_box_b(ember_mb, (cx, 0.36, front_z - 0.16), (0.80, 0.32, 0.02), 0)
    for i in range(8):
        ex = cx - 0.30 + i * (0.60 / 7.0) + float(rng.uniform(-0.02, 0.02))
        ez = front_z - float(rng.uniform(0.04, 0.13))
        ey = 0.18 + float(rng.uniform(-0.01, 0.03))
        ellipsoid_into(ember_mb, Vector((ex, ey, ez)),
                       (float(rng.uniform(0.05, 0.07)), float(rng.uniform(0.03, 0.045)), float(rng.uniform(0.045, 0.06))),
                       segs=6, rings=3)
    ember_mb.to_object([mats["ember"]], smooth=True)

    # --- Axle（朝街略仰，固定倾角） -> IronDrum（绕局部 Z 旋转） ---
    axle = bpy.data.objects.new("Axle", None)
    scene.collection.objects.link(axle)
    axle.location = G(axis_g.x, axis_g.y, axis_g.z)
    axle.rotation_mode = "XYZ"
    axle.rotation_euler = (tilt, 0.0, 0.0)

    drum = bpy.data.objects.new("IronDrum", None)
    scene.collection.objects.link(drum)
    drum.parent = axle
    drum.location = (0, 0, 0)
    drum.rotation_mode = "XYZ"

    # 铁桶壳体（中空、前后压边、背板、铜箍、加强筋、齿圈、铆钉）全部建模在 Godot 局部 XY + Z 轴向
    shell_mb = MeshBuilder("DrumShell")
    # 旋转轴局部系：Blender 局部 (x, y, z) 中 barrel 轴沿 y（因为 Godot z -> Blender -y）。
    # 直接用 Godot 局部坐标构建，再用矩阵 G 转换坐标函数 T_g2b：Vector(gx,gy,gz) -> Vector(gx, -gz, gy)
    # 轴沿 Godot z：在 Blender 中轴沿 (0, -1, 0)。lathe_profile 接受 Blender 轴方向。
    lathe_profile(
        shell_mb,
        [(0.474, -0.34), (0.504, -0.31), (0.504, 0.31), (0.492, 0.342), (0.474, 0.342), (0.474, -0.325)],
        28, Vector((0, 0, 0)), Vector((0, -1, 0)), Vector((1, 0, 0)), uv_scale=1.4)
    # 背板（实心圆盘扇面）+ 中心轴毂
    _disc_fan_b(shell_mb, -0.335, 0.476, 28, -1.0)
    lathe_profile(shell_mb, [(0.0, -0.355), (0.05, -0.355), (0.05, 0.35), (0.0, 0.35)],
                  10, Vector((0, 0, 0)), Vector((0, -1, 0)), Vector((1, 0, 0)))
    # 外壁纵向加强扁铁（6 根，素盒子靠平滑法线与锐边呈现铁条）
    for i in range(6):
        a = math.tau * i / 6.0 + 0.15
        center_b = Vector((math.cos(a) * 0.507, 0.0, math.sin(a) * 0.507))
        _oriented_box_b(shell_mb, center_b, (0.014, 0.56, 0.026),
                        Matrix.Rotation(-a + math.pi / 2, 4, "Y"), mat_i=0, bevel=0.0)

    shell_mb.to_object([mats["iron"]], smooth=True, sharp_angle_deg=32)
    shell_obj = bpy.data.objects["DrumShell"]
    shell_obj.parent = drum
    shell_obj.location = (0, 0, 0)

    # 铜箍 + 铜铆钉（低面圆头钉）
    copper_mb = MeshBuilder("DrumHoops")
    for z_g, r_out, w in [(0.246, 0.526, 0.068), (-0.246, 0.526, 0.068)]:
        lathe_profile(copper_mb, [(0.502, -w * 0.5), (r_out, -w * 0.5), (r_out, w * 0.5), (0.502, w * 0.5)],
                      24, Vector((0, r_g_to_b_y(z_g), 0)), Vector((0, -1, 0)), Vector((1, 0, 0)))
    # 前口铜包边圆环（圆润牛鼻沿）
    lathe_profile(copper_mb, [(0.474, 0.352), (0.518, 0.358), (0.514, 0.378), (0.474, 0.378)],
                  24, Vector((0, 0, 0)), Vector((0, -1, 0)), Vector((1, 0, 0)))
    # 铜铆钉：前后铜箍与前包边共 18 颗圆头铆钉
    for z_g, rr in ((0.246, 0.528), (-0.246, 0.528), (0.362, 0.520)):
        for i in range(6):
            a = math.tau * (i + (0.5 if z_g == 0.362 else 0.0)) / 6.0
            p = Vector((math.cos(a) * rr, r_g_to_b_y(z_g), math.sin(a) * rr))
            ellipsoid_b(copper_mb, p, (0.014, 0.014, 0.014), 5, 2, mat_i=0)
    copper_mb.to_object([mats["copper"]], smooth=True, sharp_angle_deg=40).parent = drum

    # 内部扬料拨片（严格对齐 chestnut_tumble：5 片，FIN_TIP=0.347 到 BORE=0.475，中心 z_g=0）
    paddle_mb = MeshBuilder("DrumPaddles")
    bore, fin_tip, fin_count = 0.475, 0.347, 5
    span = bore - fin_tip
    for i in range(fin_count):
        a = math.tau * i / fin_count  # Godot 初始相位与 angle=0 完全一致
        rc = (fin_tip + bore) * 0.5
        # 右手正交基：列向量 r_dir=(cos a,0,sin a), y_dir=(0,1,0), t_dir = r_dir.cross(y_dir)
        r_dir = Vector((math.cos(a), 0, math.sin(a)))
        y_dir = Vector((0, 1, 0))
        t_dir = r_dir.cross(y_dir).normalized()  # (-sin a, 0, cos a)
        basis_b = Matrix(((r_dir.x, y_dir.x, t_dir.x), (r_dir.y, y_dir.y, t_dir.y), (r_dir.z, y_dir.z, t_dir.z)))
        # 拨片主板：局部 X=径向 span，Y=轴向长 0.62，Z=切向厚 0.02
        _oriented_box_b(paddle_mb, r_dir * rc, (span, 0.62, 0.02), basis_b, mat_i=0, bevel=0.0)
        # 拨片前缘铜压条
        _oriented_box_b(paddle_mb, r_dir * (fin_tip + 0.012), (0.026, 0.62, 0.03),
                        basis_b, mat_i=1, bevel=0.0)
    paddle_obj = paddle_mb.to_object([mats["iron"], mats["copper"]], smooth=True, sharp_angle_deg=34)
    paddle_obj.parent = drum

    # 外露驱动齿圈与手摇轮辐（随桶转）
    gear_mb = MeshBuilder("DrumGearRing")
    lathe_profile(gear_mb, [(0.504, -0.16), (0.528, -0.16), (0.528, -0.09), (0.504, -0.09)],
                  20, Vector((0, r_g_to_b_y(-0.125), 0)), Vector((0, -1, 0)), Vector((1, 0, 0)))
    for j in range(10):
        a = math.tau * j / 10.0
        r_dir = Vector((math.cos(a), 0, math.sin(a)))
        y_dir = Vector((0, 1, 0))
        t_dir = r_dir.cross(y_dir).normalized()
        basis_b = Matrix(((r_dir.x, y_dir.x, t_dir.x), (r_dir.y, y_dir.y, t_dir.y), (r_dir.z, y_dir.z, t_dir.z)))
        _oriented_box_b(gear_mb, r_dir * 0.536 + Vector((0, r_g_to_b_y(-0.125), 0)), (0.028, 0.05, 0.03),
                        basis_b, mat_i=0, bevel=0.0)
    gear_mb.to_object([mats["iron"]], smooth=True, sharp_angle_deg=34).parent = drum

    # 滚落栗子簇：桶内下壁栗子（随 IronDrum 一起旋转翻动）
    nut_mb = MeshBuilder("DrumChestnutCluster")
    nrng = np.random.default_rng(7)
    for lane_z in (0.16, -0.06, -0.26):
        for k in range(3):
            ang = -math.pi * 0.5 + (k - 1) * 0.34 + float(nrng.uniform(-0.08, 0.08))
            rr = float(nrng.uniform(0.39, 0.43))
            gx = math.cos(ang) * rr
            gy = math.sin(ang) * rr
            gz = lane_z + float(nrng.uniform(-0.03, 0.03))
            s = float(nrng.uniform(0.038, 0.046))
            _chestnut_mesh(nut_mb, Vector((gx, gy, gz)), s, float(nrng.uniform(0, math.tau)),
                           col=(1, 1, 1), mat_i=0, segs=6, rings=2)
    nut_obj = nut_mb.to_object([mats["shell"]], smooth=True)
    nut_obj.parent = drum

    OUT_ROASTER.parent.mkdir(parents=True, exist_ok=True)
    _export_glb(OUT_ROASTER, with_anim=False)


def r_g_to_b_y(gz: float) -> float:
    return -gz


def _disc_fan_b(mb: MeshBuilder, y_b: float, radius: float, segs: int, normal_sign_y: float) -> None:
    # 位于 Blender 局部 XZ 平面、法线沿 ±Y 的圆盘（用于桶背板）
    ci = mb.add_vert(Vector((0, y_b, 0)), (1, 1, 1), [])
    ring = [mb.add_vert(Vector((math.cos(math.tau * j / segs) * radius, y_b,
                                math.sin(math.tau * j / segs) * radius)), (1, 1, 1), [])
            for j in range(segs)]
    for j in range(segs):
        j1 = (j + 1) % segs
        u0, u1 = j / segs, (j + 1) / segs
        uvs = [((0.5), 0.5), (0.5 + 0.5 * math.cos(math.tau * j / segs), 0.5 + 0.5 * math.sin(math.tau * j / segs)),
               (0.5 + 0.5 * math.cos(math.tau * j1 / segs), 0.5 + 0.5 * math.sin(math.tau * j1 / segs))]
        p0, p1, p2 = (mb.verts[k] for k in (ci, ring[j], ring[j1]))
        want = Vector((0, normal_sign_y, 0))
        if (p1 - p0).cross(p2 - p0).dot(want) < 0:
            mb.add_face([ci, ring[j1], ring[j]], [uvs[0], uvs[2], uvs[1]], 0)
        else:
            mb.add_face([ci, ring[j], ring[j1]], uvs, 0)


def ellipsoid_b(builder: MeshBuilder, center_b: Vector, radii_b: tuple[float, float, float],
                segs: int, rings: int, mat_i: int = 0) -> None:
    grid, cols, wss, vc = [], [], [], []
    for i in range(rings + 1):
        th = math.pi * i / rings
        row = []
        for j in range(segs):
            ph = math.tau * j / segs
            row.append(center_b + Vector((math.sin(th) * math.cos(ph) * radii_b[0],
                                          math.cos(th) * radii_b[1],
                                          math.sin(th) * math.sin(ph) * radii_b[2])))
        grid.append(row)
        cols.append([(1, 1, 1)] * segs)
        wss.append([[]] * segs)
        vc.append(i / rings)
    # 手写封闭带极点面，按相对球心的径向保证外法线朝外
    ids = []
    for i in range(1, rings):
        ids.append([builder.add_vert(grid[i][j], (1, 1, 1), []) for j in range(segs)])
    top_i = builder.add_vert(grid[0][0], (1, 1, 1), [])
    bot_i = builder.add_vert(grid[-1][0], (1, 1, 1), [])

    def emit_e(p0, p1, p2, uv0, uv1, uv2):
        out_v = (builder.verts[p0] + builder.verts[p1] + builder.verts[p2]) / 3.0 - center_b
        if (builder.verts[p1] - builder.verts[p0]).cross(builder.verts[p2] - builder.verts[p0]).dot(out_v) < 0:
            builder.add_face([p0, p2, p1], [uv0, uv2, uv1], mat_i)
        else:
            builder.add_face([p0, p1, p2], [uv0, uv1, uv2], mat_i)

    for j in range(segs):
        j1 = (j + 1) % segs
        u0, u1 = j / segs, (j + 1) / segs
        emit_e(top_i, ids[0][j], ids[0][j1], ((u0 + u1) * 0.5, 1.0), (u0, 1 - 1 / rings), (u1, 1 - 1 / rings))
    for i in range(len(ids) - 1):
        v0, v1 = 1 - (i + 1) / rings, 1 - (i + 2) / rings
        for j in range(segs):
            j1 = (j + 1) % segs
            u0, u1 = j / segs, (j + 1) / segs
            emit_e(ids[i][j], ids[i + 1][j], ids[i + 1][j1], (u0, v0), (u0, v1), (u1, v1))
            emit_e(ids[i][j], ids[i + 1][j1], ids[i][j1], (u0, v0), (u1, v1), (u1, v0))
    last = len(ids) - 1
    for j in range(segs):
        j1 = (j + 1) % segs
        u0, u1 = j / segs, (j + 1) / segs
        emit_e(ids[last][j], bot_i, ids[last][j1], (u0, 1 / rings), ((u0 + u1) * 0.5, 0.0), (u1, 1 / rings))


def _local_box_b(mb: MeshBuilder, center_b: Vector, size_b: tuple[float, float, float],
                 rot: Matrix, mat_i: int, bevel: float = 0.0) -> None:
    _oriented_box_b(mb, center_b, size_b, rot, mat_i, bevel)


def _oriented_box_b(mb: MeshBuilder, center_b: Vector, size_b: tuple[float, float, float],
                    basis_b: Matrix, mat_i: int, bevel: float = 0.0) -> None:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", profile=0.5)
    bm.verts.ensure_lookup_table()
    vmap = {}
    for v in bm.verts:
        local = Vector((v.co.x * size_b[0], v.co.y * size_b[1], v.co.z * size_b[2]))
        vmap[v.index] = mb.add_vert(center_b + basis_b @ local, (1, 1, 1), [])
    for f in bm.faces:
        idxs = [vmap[v.index] for v in f.verts]
        n = basis_b.inverted().transposed() @ f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        uvs = []
        for idx in idxs:
            p = basis_b.inverted() @ (mb.verts[idx] - center_b)
            if ax >= ay and ax >= az:
                uv = (p.y * 2.0, p.z * 2.0)
            elif ay >= ax and ay >= az:
                uv = (p.x * 2.0, p.z * 2.0)
            else:
                uv = (p.x * 2.0, p.y * 2.0)
            uvs.append(uv)
        mb.faces.append(tuple(idxs))
        mb.uvs.extend(uvs)
        mb.mat_idx.append(mat_i)
    bm.free()


def _chestnut_mesh(mb: MeshBuilder, pos_g: Vector, s: float, yaw: float, col=(1, 1, 1), mat_i: int = 4,
                   segs: int = 8, rings: int = 4) -> None:
    # 栗子：略扁水滴形，一面平一面鼓，顶部小尖芽
    R = Euler_to_mat((0.0, yaw, 0.25))
    grid = []
    for i in range(rings + 1):
        th = math.pi * i / rings
        row = []
        for j in range(segs):
            ph = math.tau * j / segs
            gx = math.sin(th) * math.cos(ph) * s
            gy = math.cos(th) * s * 0.78 + s * 0.18 * max(0, math.cos(th)) ** 3
            gz = math.sin(th) * math.sin(ph) * s * 0.9
            local_g = R @ Vector((gx, gy, gz))
            row.append(pos_g + local_g)
        grid.append(row)
    ids = []
    for i in range(1, rings):
        ids.append([mb.add_vert(G(p.x, p.y, p.z), col, []) for p in grid[i]])
    top_i = mb.add_vert(G(grid[0][0].x, grid[0][0].y, grid[0][0].z), col, [])
    bot_i = mb.add_vert(G(grid[-1][0].x, grid[-1][0].y, grid[-1][0].z), col, [])
    for j in range(segs):
        j1 = (j + 1) % segs
        u0, u1 = j / segs, (j + 1) / segs
        mb.add_face([top_i, ids[0][j1], ids[0][j]], [(u0, 1), (u1, 0.85), (u0, 0.85)], mat_i)
    for i in range(len(ids) - 1):
        v0, v1 = 1 - (i + 1) / rings, 1 - (i + 2) / rings
        for j in range(segs):
            j1 = (j + 1) % segs
            u0, u1 = j / segs, (j + 1) / segs
            mb.add_face([ids[i][j], ids[i][j1], ids[i + 1][j1]], [(u0, v0), (u1, v0), (u1, v1)], mat_i)
            mb.add_face([ids[i][j], ids[i + 1][j1], ids[i + 1][j]], [(u0, v0), (u1, v1), (u0, v1)], mat_i)
    for j in range(segs):
        j1 = (j + 1) % segs
        u0, u1 = j / segs, (j + 1) / segs
        mb.add_face([ids[-1][j], ids[-1][j1], bot_i], [(u0, 0.15), (u1, 0.15), (u0, 0)], mat_i)


# ---------------------------------------------------------------------------
# 2. 驯鹿 reindeer_rig.glb
# ---------------------------------------------------------------------------

def _deer_palette():
    return {
        "coat_back": hex_rgb("5a4439"),
        "coat_top": hex_rgb("7d6352"),
        "coat_side": hex_rgb("9c826b"),
        "coat_flank": hex_rgb("b49a80"),
        "coat_belly": hex_rgb("e3d2b8"),
        "mane_cream": hex_rgb("efe3cb"),
        "rump_cream": hex_rgb("eadcc3"),
        "leg_upper": hex_rgb("967c66"),
        "leg_mid": hex_rgb("7c5f4b"),
        "leg_dark": hex_rgb("43302a"),
        "cheek": hex_rgb("ab8667"),
        "nose_bridge": hex_rgb("7d6759"),
        "nose_pad": hex_rgb("2b2726"),
        "inner_ear": hex_rgb("d9bfa6"),
        "ear_back": hex_rgb("826753"),
        "ear_rim": hex_rgb("e9d8bc"),
        "antler_burr": hex_rgb("6d4b33"),
        "antler_mid": hex_rgb("b9956b"),
        "antler_tip": hex_rgb("e2cca8"),
    }


def _torso_sections():
    # (z_g, y_center, r_back_up, r_side, r_belly_down, 类型标记)
    return [
        (-0.665, 0.985, 0.045, 0.042, 0.045, "rump_tip"),
        (-0.635, 0.99, 0.135, 0.115, 0.13, "rump"),
        (-0.555, 0.99, 0.195, 0.162, 0.19, "rump"),
        (-0.44, 0.985, 0.205, 0.168, 0.19, "hip"),
        (-0.31, 0.98, 0.188, 0.15, 0.165, "waist"),
        (-0.14, 0.985, 0.19, 0.158, 0.18, "rib"),
        (0.05, 0.985, 0.215, 0.176, 0.218, "rib"),
        (0.21, 0.995, 0.235, 0.186, 0.238, "withers"),
        (0.33, 1.005, 0.228, 0.175, 0.238, "brisket"),
        (0.42, 1.045, 0.205, 0.158, 0.235, "neck_base"),
        (0.50, 1.15, 0.168, 0.132, 0.195, "neck"),
        (0.58, 1.265, 0.132, 0.108, 0.152, "neck"),
        (0.645, 1.365, 0.104, 0.09, 0.112, "crest"),
        (0.685, 1.425, 0.088, 0.081, 0.085, "poll"),
        (0.755, 1.432, 0.088, 0.093, 0.092, "brow"),
        (0.845, 1.402, 0.076, 0.09, 0.095, "cheek"),
        (0.935, 1.36, 0.06, 0.074, 0.08, "bridge"),
        (1.03, 1.322, 0.05, 0.062, 0.065, "muzzle"),
        (1.105, 1.298, 0.045, 0.056, 0.055, "muzzle"),
        (1.145, 1.288, 0.04, 0.05, 0.046, "nose"),
        (1.162, 1.285, 0.022, 0.026, 0.024, "nose"),
        (1.166, 1.284, 0.004, 0.004, 0.004, "nose"),
    ]


def _interp_sections(sections, subdiv: int = 2):
    # Catmull-Rom 平滑插值截面参数，保证轮廓像真实骨肉过渡而非折线
    out = []
    n = len(sections)
    for i in range(n - 1):
        s0 = sections[max(0, i - 1)]
        s1 = sections[i]
        s2 = sections[i + 1]
        s3 = sections[min(n - 1, i + 2)]
        for k in range(subdiv):
            t = k / subdiv
            vals = []
            for c in range(0, 5):
                a0, a1, a2, a3 = s0[c], s1[c], s2[c], s3[c]
                v = 0.5 * ((2 * a1) + (-a0 + a2) * t + (2 * a0 - 5 * a1 + 4 * a2 - a3) * t * t +
                           (-a0 + 3 * a1 - 3 * a2 + a3) * t * t * t)
                vals.append(v)
            tag = s1[5] if t < 0.5 else s2[5]
            out.append((vals[0], vals[1], vals[2], vals[3], vals[4], tag))
    last = sections[-1]
    out.append((last[0], last[1], last[2], last[3], last[4], last[5]))
    return out


def _bone_weights_by_height(y_g: float, spine_y: float = 0.96) -> list[tuple[str, float]]:
    # 仅用于躯干/颈部辅助权重，主躯干按 z 轴与骨骼段距离分配
    return [("Spine", 1.0)]


def build_reindeer(mats: dict[str, bpy.types.Material]) -> None:
    scene = bpy.context.scene
    scene.render.fps = 30

    pal = _deer_palette()

    # --- 骨骼 ---
    arm_data = bpy.data.armatures.new("ReindeerSkeleton")
    arm_obj = bpy.data.objects.new("ReindeerRig", arm_data)
    scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    # (name, parent, head_g, tail_g)
    bone_specs = [
        ("Root", None, (0, 0, 0), (0, 0.1, 0.2)),
        ("Spine", "Root", (0, 0.98, -0.36), (0, 1.0, 0.3)),
        ("Neck", "Spine", (0, 1.0, 0.3), (0, 1.425, 0.67)),
        ("Head", "Neck", (0, 1.425, 0.67), (0, 1.285, 1.15)),
        ("Jaw", "Head", (0, 1.335, 0.72), (0, 1.262, 1.11)),
        ("EarL", "Head", (0.088, 1.438, 0.685), (0.175, 1.52, 0.645)),
        ("EarR", "Head", (-0.088, 1.438, 0.685), (-0.175, 1.52, 0.645)),
        ("AntlerL", "Head", (0.056, 1.465, 0.672), (0.135, 1.72, 0.64)),
        ("AntlerR", "Head", (-0.056, 1.465, 0.672), (-0.135, 1.72, 0.64)),
    ]
    leg_defs = [
        ("FL", 1, True, 0.135, 0.29, 0.30, 0.305, 0.315),
        ("FR", -1, True, 0.135, 0.29, 0.30, 0.305, 0.315),
        ("BL", 1, False, 0.145, -0.43, -0.51, -0.47, -0.455),
        ("BR", -1, False, 0.145, -0.43, -0.51, -0.47, -0.455),
    ]
    for code, side, fore, ax, hz, kz, fz, tz in leg_defs:
        x = side * ax
        bone_specs.append((f"UpperLeg{code}", "Spine", (x, 0.94, hz), (x, 0.49, kz)))
        bone_specs.append((f"Knee{code}", f"UpperLeg{code}", (x, 0.49, kz), (x, 0.12, fz)))
        bone_specs.append((f"Hoof{code}", f"Knee{code}", (x, 0.12, fz), (x, 0.0, tz)))

    eb = {}
    for name, parent, hg, tg in bone_specs:
        b = arm_data.edit_bones.new(name)
        b.head = G(*hg)
        b.tail = G(*tg)
        if parent is not None:
            b.parent = eb[parent]
            b.use_connect = False
        eb[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()

    hierarchy_order = [s[0] for s in bone_specs]
    parent_of = {s[0]: s[1] for s in bone_specs}

    # --- 躯干 + 长颈 + 长口鼻连续蒙皮主体 ---
    body_mb = MeshBuilder("ReindeerBody")
    sec = _interp_sections(_torso_sections(), subdiv=1)
    sides = 18
    rings, cols, wss, vs = [], [], [], []
    spine_pts = [Vector((0.0, s[1], s[0])) for s in sec]
    # Godot 下沿身体轴线求切向，再构造正交截面基（right=+X, up=垂直于切向朝上）
    for i, s in enumerate(sec):
        z_c, y_c, r_up, r_side, r_down, tag = s[0], s[1], s[2], s[3], s[4], s[5]
        p_prev = Vector((0, sec[max(0, i - 1)][1], sec[max(0, i - 1)][0]))
        p_next = Vector((0, sec[min(len(sec) - 1, i + 1)][1], sec[min(len(sec) - 1, i + 1)][0]))
        tang = (p_next - p_prev).normalized()  # Godot 空间前向
        right = Vector((1, 0, 0))
        dorsal = right.cross(tang).normalized()  # 指向背部 (+y)
        # 检验方向：tang 为 +Z，right=(1,0,0)，right cross tang = (0,-1,0)? 用 up cross tang
        dorsal = tang.cross(right).normalized()  # (0,0,1)x(1,0,0) = (0,1,0) 正确朝上
        row, crow, wrow = [], [], []
        for j in range(sides):
            a = math.tau * j / sides  # a=0 背中，a=pi 腹中
            sa, ca = math.sin(a), math.cos(a)
            # 毛簇微起伏（颈胸毛与身体轮廓柔和起伏，不是硬塑料面）
            fur_lump = 1.0 + 0.028 * math.sin(a * 7.0 + i * 1.7) + 0.018 * math.sin(a * 11.0 - i * 2.3)
            if tag in ("neck", "neck_base", "crest"):
                fur_lump += 0.035 * max(0.0, -math.cos(a * 3.0))
            is_muzzle = tag in ("muzzle", "bridge", "nose")
            # 口鼻略用超椭圆截面使鼻梁平直、吻部宽厚
            if is_muzzle and sa >= 0:
                ca2 = math.copysign(abs(sa) ** 0.86, sa)
            else:
                ca2 = sa
            ry = r_up if ca >= 0 else r_down
            # 下唇/下巴厚度在吻部下侧补足
            lateral = ca2 * r_side * fur_lump
            vertical = ca * ry * (fur_lump if not is_muzzle else 1.0)
            local = Vector((0, 0, 0)) + right * lateral + dorsal * vertical
            p_g = Vector((0.0, y_c, z_c)) + local
            row.append(G(p_g.x, p_g.y, p_g.z))

            # 毛色分区：背部深褐灰、侧面暖棕灰、腹部浅奶白、臀部浅色臀斑、颈下厚奶白毛领、腿根过渡
            col = color_lerp(pal["coat_side"], pal["coat_flank"], clamp(abs(lateral) / max(r_side, 1e-4)))
            dorsal_fac = clamp(ca, 0, 1) ** 1.4
            ventral_fac = clamp(-ca, 0, 1) ** 1.5
            col = color_lerp(col, pal["coat_back"], dorsal_fac * 0.78)
            col = color_lerp(col, pal["coat_belly"], ventral_fac * 0.85)
            # 背部正中深色脊线
            stripe = math.exp(-((abs(sa) / 0.32) ** 2)) * clamp(ca, 0, 1)
            col = color_lerp(col, pal["coat_back"], stripe * 0.55)
            # 臀部奶白臀斑
            if z_c < -0.38 and tag not in ("neck", "neck_base", "crest"):
                rp = smoothstep(-0.38, -0.58, z_c) * clamp(1.0 - abs(lateral) / 0.22, 0, 1)
                col = color_lerp(col, pal["rump_cream"], rp * 0.8)
            # 颈部与胸前的厚冬毛领（奶白色围脖）
            mane_fac = 0.0
            if z_c > 0.24:
                mane_fac = smoothstep(0.24, 0.40, z_c) * (1.0 - smoothstep(0.58, 0.74, z_c))
                mane_fac *= clamp(0.35 + 0.65 * clamp(-ca * 0.7 + 0.45, 0, 1), 0, 1)
                col = color_lerp(col, pal["mane_cream"], mane_fac * 0.92)
            if tag in ("poll", "brow", "cheek"):
                col = color_lerp(pal["coat_top"], pal["cheek"], clamp(0.55 - ca * 0.45, 0, 1))
                col = color_lerp(col, pal["coat_belly"], ventral_fac * 0.55)
            elif tag in ("bridge", "muzzle"):
                col = color_lerp(pal["cheek"], pal["nose_bridge"], smoothstep(0.86, 1.08, z_c) * (0.4 + 0.6 * clamp(ca, 0, 1)))
                col = color_lerp(col, pal["coat_belly"], ventral_fac * 0.65)
            elif tag == "nose":
                col = color_lerp(pal["nose_bridge"], pal["nose_pad"], smoothstep(1.125, 1.155, z_c))
            # 腿根内侧混入腿色（与四腿网格自然衔接）
            crow.append(col)

            # 蒙皮权重：Spine / Neck / Head / Jaw 平滑过渡
            w = {}
            w_neck = smoothstep(0.20, 0.50, z_c)
            w_head = smoothstep(0.60, 0.74, z_c)
            w_body = max(0.0, 1.0 - w_neck - w_head)
            if w_body > 1e-4:
                w["Spine"] = w_body
            if w_neck > 1e-4:
                w["Neck"] = w_neck
            if w_head > 1e-4:
                w["Head"] = w_head
            # 下唇与下巴交给 Jaw（闭嘴时 JAW 微动带动嘴部，绝不张嘴露笑）
            if z_c > 0.84 and ca < -0.25:
                jaw_w = smoothstep(0.84, 1.06, z_c) * clamp((-ca - 0.25) / 0.55, 0, 1) * 0.85
                for k in list(w.keys()):
                    w[k] *= (1.0 - jaw_w)
                w["Jaw"] = jaw_w
            # 尾部顶端归 Spine，根骨保持不动
            wrow.append([(k, v) for k, v in w.items() if v > 1e-4])
        rings.append(row)
        cols.append(crow)
        wss.append(wrow)
        vs.append(z_c * 1.4)

    loft_rings(body_mb, rings, cols, wss, uv_u_scale=1.1, uv_v_scale=0.85, cap_start=True, cap_end=True, v_coords=vs)

    # 下巴/下颌底托（独立圆润下颌条，强化 Jaw 骨骼蒙皮与收拢嘴线）
    jaw_pts = [(0.74, 1.325, 0.068), (0.86, 1.308, 0.066), (0.98, 1.274, 0.052), (1.09, 1.258, 0.044), (1.13, 1.26, 0.03)]
    tube_along_path(body_mb, [Vector((0, y, z)) for z, y, r in jaw_pts], [r for _, _, r in jaw_pts],
                    [r * 0.78 for _, _, r in jaw_pts], sides=8,
                    col_fn=lambda t, a, j: color_lerp(pal["coat_belly"], pal["cheek"], t * 0.5),
                    weight_fn=lambda t, i, a: [("Jaw", 0.8), ("Head", 0.2)], cap_start=True, cap_end=True)

    # --- 四腿：从肩胯肌团连续放样到球节（膝/踝/蹄 3 骨骼平滑蒙皮） ---
    for code, side, fore, ax, hz, kz, fz, tz in leg_defs:
        x = side * ax
        hip = Vector((x, 0.99, hz))
        upper_mid = Vector((x * 1.02, 0.80, hz + (0.005 if fore else -0.01)))
        joint_mid = Vector((x, 0.49, kz))  # 前腿腕（膝）/ 后腿跗关节（hock）
        fetlock = Vector((x, 0.12, fz))
        # 前腿路径：肩内埋点 -> 肘后 -> 腕 -> 掌骨 -> 球节
        # 后腿路径：髋内埋点 -> 膝前（stifle）-> 跗后（hock）-> 跖骨 -> 球节
        if fore:
            pts_g = [Vector((x, 1.04, hz - 0.01)), Vector((x, 0.90, hz - 0.03)), Vector((x, 0.70, hz - 0.035)),
                     Vector((x, 0.56, kz - 0.012)), joint_mid, Vector((x, 0.39, fz - 0.004)),
                     Vector((x, 0.24, fz)), Vector((x, 0.13, fz))]
            rads = [0.112, 0.098, 0.062, 0.045, 0.041, 0.028, 0.026, 0.033]
        else:
            pts_g = [Vector((x, 1.05, hz + 0.01)), Vector((x, 0.90, hz + 0.055)), Vector((x, 0.74, -0.365)),
                     Vector((x, 0.61, -0.445)), joint_mid, Vector((x, 0.39, -0.495)),
                     Vector((x, 0.24, fz - 0.012)), Vector((x, 0.13, fz))]
            rads = [0.118, 0.106, 0.068, 0.047, 0.042, 0.029, 0.027, 0.034]

        # 细分中心线得到平滑放样环
        dense_pts, dense_r = [], []
        for i in range(len(pts_g) - 1):
            for k in range(2):
                t = k / 2.0
                dense_pts.append(lerp(pts_g[i], pts_g[i + 1], t))
                dense_r.append(lerp(rads[i], rads[i + 1], t))
        dense_pts.append(pts_g[-1])
        dense_r.append(rads[-1])

        b_up, b_kn, b_hf = f"UpperLeg{code}", f"Knee{code}", f"Hoof{code}"

        def leg_col(t, a, j):
            # t=0 身体内侧上端 -> t=1 球节。下部深褐护腿毛色，背侧略浅
            c1 = color_lerp(pal["coat_side"], pal["leg_upper"], smoothstep(0.05, 0.3, t))
            c2 = color_lerp(c1, pal["leg_mid"], smoothstep(0.38, 0.62, t))
            return color_lerp(c2, pal["leg_dark"], smoothstep(0.62, 0.95, t))

        def leg_w(t, i, a):
            yg = (0.0, 0.0, 0.0)
            p = dense_pts[min(i, len(dense_pts) - 1)]
            wy = p.y
            # 在膝/跗 y=0.49 与球节 y=0.12 附近做平滑权重混合
            w_knee = 1.0 - smoothstep(0.40, 0.59, wy)
            w_hoof = (1.0 - smoothstep(0.09, 0.16, wy))
            # 重新分配三段：下段 Hoof，中下段 Knee，上段 UpperLeg + 顶端混入 Spine
            w_up = smoothstep(0.42, 0.61, wy)
            w_kn = smoothstep(0.09, 0.17, wy) * (1.0 - w_up)
            w_hf = 1.0 - smoothstep(0.08, 0.15, wy)
            w_sp = smoothstep(0.86, 1.04, wy) * 0.85
            vals = [(b_up, w_up * (1 - w_sp)), (b_kn, w_kn * (1 - w_sp)), (b_hf, w_hf * (1 - w_sp)), ("Spine", w_sp)]
            tot = sum(v for _, v in vals)
            return [(k, v / tot) for k, v in vals if v / tot > 1e-3]

        tube_along_path(body_mb, dense_pts, dense_r, [r * 0.93 for r in dense_r], sides=8,
                        col_fn=leg_col, weight_fn=leg_w, cap_start=True, cap_end=True)

        # 分趾偶蹄（左右两枚独立角质蹄瓣，蹄缝清晰，底面平齐 y=0）
        hoof_mb = MeshBuilder("HoofTMP")
        for toe_side in (-1, 1):
            hx = x + toe_side * 0.021
            levels = [(0.0, 0.031, 0.026), (0.012, 0.032, 0.027), (0.075, 0.021, 0.018)]
            h_rings, h_cols, h_ws, h_vs = [], [], [], []
            for k, (yy, rx_t, rz_t) in enumerate(levels):
                zc = tz - 0.008 * (yy / 0.075) + 0.004
                row = []
                for j in range(8):
                    a = math.tau * j / 8
                    sa, ca = math.sin(a), math.cos(a)
                    xx_off = ca * rx_t
                    if (toe_side > 0 and xx_off < 0) or (toe_side < 0 and xx_off > 0):
                        xx_off *= 0.45
                    row.append(G(hx + xx_off, yy, zc + sa * rz_t))
                h_rings.append(row)
                h_cols.append([(1, 1, 1)] * 8)
                h_ws.append([[(b_hf, 1.0)]] * 8)
                h_vs.append(yy)
            loft_rings(hoof_mb, h_rings, h_cols, h_ws, mat=0, cap_start=True, cap_end=True, v_coords=h_vs)
        body_mb.merge(hoof_mb, weights=None)
        # 上面 merge 丢失了每点独立 weights（hoof_mb 全是同一骨骼 b_hf），重写刚合并部分的权重：
        # merge 默认保留 other.weights 当 weights=None，因此 b_hf 权重已正确保留。

    # --- 短尾（贴臀微下垂） ---
    tail_pts = [Vector((0, 1.03, -0.63)), Vector((0, 0.97, -0.69)), Vector((0, 0.89, -0.715)), Vector((0, 0.85, -0.705))]
    tube_along_path(body_mb, tail_pts, [0.035, 0.034, 0.026, 0.012], [0.033, 0.031, 0.024, 0.011], sides=8,
                    col_fn=lambda t, a, j: color_lerp(pal["coat_top"], pal["rump_cream"], smoothstep(0.3, 0.9, t)),
                    weight_fn=lambda t, i, a: [("Spine", 1.0)])

    # --- 耳朵（圆厚叶片、耳窝朝前外，根埋进颅侧，100% 挂 EarL/EarR） ---
    for side, bname in ((1, "EarL"), (-1, "EarR")):
        base = Vector((side * 0.082, 1.44, 0.688))
        tip = Vector((side * 0.182, 1.525, 0.648))
        span = tip - base
        ed = span.normalized()
        wd = (Vector((0, 1, 0)) - ed * Vector((0, 1, 0)).dot(ed)).normalized()
        nd = ed.cross(wd).normalized()
        if nd.z < 0:
            nd = -nd
        spec = [(-0.18, 0.018, 0.016), (0.0, 0.031, 0.02), (0.22, 0.044, 0.022), (0.48, 0.052, 0.022),
                (0.72, 0.045, 0.018), (0.9, 0.028, 0.012), (1.0, 0.004, 0.004)]
        e_rings, e_cols, e_ws, e_vs = [], [], [], []
        for k, (t, wh, th) in enumerate(spec):
            c0 = base + span * t
            row, crow = [], []
            for j in range(10):
                b = math.tau * j / 10.0
                sb, cb = math.sin(b), math.cos(b)
                # 正面（耳窝侧）略凹，背面圆润
                depth = (0.35 * cb * cb) if sb >= 0 else -0.85 * abs(sb)
                p = c0 + wd * (cb * wh) + nd * (depth * th * 2.2)
                row.append(G(p.x, p.y, p.z))
                col = color_lerp(pal["ear_back"], pal["inner_ear"], clamp(sb * 0.5 + 0.5)) if sb >= 0 else \
                    color_lerp(pal["ear_back"], pal["ear_rim"], clamp(1 + sb * 2.5) * 0.4)
                crow.append(color_lerp(col, pal["ear_rim"], smoothstep(0.72, 1.0, t) * 0.6))
            e_rings.append(row)
            e_cols.append(crow)
            e_ws.append([[(bname, 1.0)]] * 10)
            e_vs.append(t * 0.2)
        loft_rings(body_mb, e_rings, e_cols, e_ws, uv_u_scale=1.0, uv_v_scale=1.0, cap_start=True, cap_end=True, v_coords=e_vs)

    # --- 分叉鹿角（成年驯鹿掌状角冠 + 眉叉 + 茸根包埋不露缝），挂 AntlerL/AntlerR ---
    antler_mb = MeshBuilder("ReindeerAntlers")
    for side, bname in ((1, "AntlerL"), (-1, "AntlerR")):
        # 主梁：自角根向外上扫，略向后再向额前回钩（参考成年驯鹿 C 形主梁）
        s = float(side)
        beam_pts = [
            Vector((s * 0.052, 1.445, 0.672)),
            Vector((s * 0.068, 1.525, 0.672)),
            Vector((s * 0.092, 1.63, 0.652)),
            Vector((s * 0.122, 1.74, 0.635)),
            Vector((s * 0.145, 1.84, 0.665)),
            Vector((s * 0.158, 1.91, 0.735)),
            Vector((s * 0.162, 1.955, 0.815)),
        ]
        beam_r = [0.03, 0.027, 0.025, 0.023, 0.022, 0.021, 0.016]
        tube_along_path(antler_mb, beam_pts, beam_r, [r * 0.9 for r in beam_r], sides=8,
                        col_fn=lambda t, a, j: color_lerp(pal["antler_burr"], pal["antler_tip"], t),
                        weight_fn=lambda t, i, a: [(bname, 1.0)])
        # 茸根骨瘤圈（包在颅骨皮毛里，遮接缝）
        ellipsoid_into(antler_mb, Vector((s * 0.056, 1.465, 0.67)), (0.036, 0.022, 0.036), 8, 3,
                       col=pal["antler_mid"], weights=[(bname, 1.0)])

        # 掌状角冠：顶部扁宽铲片，外缘分出 3 个指状尖叉
        crown_pts = [Vector((s * 0.146, 1.815, 0.65)), Vector((s * 0.158, 1.875, 0.72)),
                     Vector((s * 0.164, 1.92, 0.795)), Vector((s * 0.165, 1.935, 0.86))]
        _palm_blade(antler_mb, crown_pts, [0.03, 0.052, 0.06, 0.03], thickness=0.016,
                    col0=pal["antler_mid"], col1=pal["antler_tip"], bone=bname)
        # 铲片外缘三支指叉
        for tip_off, r_t in [((s * 0.035, 0.035, 0.06), 0.011), ((0.0, 0.04, 0.085), 0.012), ((-s * 0.03, 0.03, 0.09), 0.01)]:
            p0 = Vector((s * 0.163, 1.91, 0.8)) + Vector(tip_off) * 0.4
            p1 = Vector((s * 0.165, 1.93, 0.84)) + Vector(tip_off)
            tube_along_path(antler_mb, [p0, lerp(p0, p1, 0.55) + Vector((0, 0.012, 0)), p1],
                            [r_t * 1.25, r_t, 0.0025], [r_t * 1.1, r_t * 0.85, 0.002], sides=6,
                            col_fn=lambda t, a, j: pal["antler_tip"],
                            weight_fn=lambda t, i, a: [(bname, 1.0)])

        # 眉叉（驯鹿标志性额前小铲，从主梁下段向前伸到鼻梁上方）
        brow_pts = [Vector((s * 0.066, 1.525, 0.665)), Vector((s * 0.072, 1.56, 0.745)),
                    Vector((s * 0.066, 1.585, 0.83)), Vector((s * 0.06, 1.59, 0.895))]
        tube_along_path(antler_mb, brow_pts[:3], [0.02, 0.016, 0.013], [0.017, 0.013, 0.011], sides=6,
                        col_fn=lambda t, a, j: pal["antler_mid"], weight_fn=lambda t, i, a: [(bname, 1.0)])
        _palm_blade(antler_mb, brow_pts[1:], [0.016, 0.032, 0.036, 0.022], thickness=0.011,
                    col0=pal["antler_mid"], col1=pal["antler_tip"], bone=bname)
        # 小冰叉（bez tine）向后内侧短支
        bez_pts = [Vector((s * 0.086, 1.60, 0.658)), Vector((s * 0.088, 1.69, 0.615)), Vector((s * 0.082, 1.75, 0.598))]
        tube_along_path(antler_mb, bez_pts, [0.015, 0.011, 0.0025], [0.013, 0.009, 0.002], sides=6,
                        col_fn=lambda t, a, j: color_lerp(pal["antler_mid"], pal["antler_tip"], t),
                        weight_fn=lambda t, i, a: [(bname, 1.0)])

    # 合并鹿角到身体网格对象，单独用材质槽 1 (bone)
    # body_mb 当前材质 0 为 fur；鹿角放入独立 MeshInstance 更清爽且材质独立
    body_mb.to_object([mats["fur"]], smooth=True, armature=arm_obj)
    antler_mb.to_object([mats["bone"]], smooth=True, armature=arm_obj)

    # --- 眼睛：侧位杏仁深棕眼 + 毛色眼睑缘（拒绝亮眼圈），眼球与眼睑分离材质 ---
    eye_mb = MeshBuilder("ReindeerEyes")
    for s in (1, -1):
        ec = Vector((s * 0.091, 1.402, 0.842))
        ellipsoid_into(eye_mb, ec, (0.014, 0.019, 0.026), 10, 7, col=(1, 1, 1), weights=[("Head", 1.0)])
    eye_obj = eye_mb.to_object([mats["eye"]], smooth=True, armature=arm_obj)
    dark_clean = MeshBuilder("ReindeerNoseMouth")
    ellipsoid_into(dark_clean, Vector((0, 1.292, 1.148)), (0.047, 0.034, 0.024), 10, 5, col=(1, 1, 1))
    for s in (1, -1):
        ellipsoid_into(dark_clean, Vector((s * 0.033, 1.3, 1.156)), (0.01, 0.0065, 0.008), 6, 3,
                       col=(0.35, 0.3, 0.3), basis_blender=Matrix.Rotation(s * 0.35, 3, "X"))
        m_pts = [Vector((s * 0.058, 1.262, 1.005)), Vector((s * 0.051, 1.26, 1.05)),
                 Vector((s * 0.044, 1.263, 1.10)), Vector((s * 0.026, 1.267, 1.135))]
        tube_along_path(dark_clean, m_pts, [0.0028, 0.0026, 0.0023, 0.0018], [0.0022, 0.002, 0.002, 0.0015],
                        sides=6, col_fn=lambda t, a, j: (1, 1, 1),
                        weight_fn=lambda t, i, a: [("Jaw", 0.7 * t + 0.2), ("Head", 0.8 - 0.7 * t)])
    dark_clean.to_object([mats["dark"]], smooth=True, armature=arm_obj)

    lid_mb = MeshBuilder("ReindeerEyelids")
    for s in (1, -1):
        ec = Vector((s * 0.091, 1.402, 0.842))
        lid_pts = [Vector((ec.x + s * 0.003, ec.y + math.sin(math.tau * k / 12) * 0.021,
                           ec.z + math.cos(math.tau * k / 12) * 0.028)) for k in range(13)]
        tube_along_path(lid_mb, lid_pts, [0.0042] * len(lid_pts), [0.0034] * len(lid_pts), sides=5,
                        col_fn=lambda t, a, j: color_lerp(pal["coat_top"], pal["cheek"], 0.4),
                        weight_fn=lambda t, i, a: [("Head", 1.0)], cap_start=False, cap_end=False)
    lid_mb.to_object([mats["fur"]], smooth=True, armature=arm_obj)

    # --- 挽具肩带与铜环（贴肩胸弧线，不陷进厚毛领）+ 红呢颈圈 ---
    tack_mb = MeshBuilder("ReindeerHarness")
    # 非毛皮材质靠材质底色显色，对应面顶点色统一为 (1,1,1)，避免 Godot vertex_color_use_as_albedo 二次叠乘变暗
    for s in (1, -1):
        pad_c = Vector((s * 0.196, 0.90, 0.235))
        ellipsoid_into(tack_mb, pad_c, (0.018, 0.075, 0.065), 10, 5, col=(1, 1, 1), weights=[("Spine", 1.0)], mat=0)
        band_pts = [Vector((s * 0.06, 1.205, 0.31)), Vector((s * 0.16, 1.14, 0.28)),
                    Vector((s * 0.198, 1.02, 0.25)), Vector((s * 0.202, 0.89, 0.235)),
                    Vector((s * 0.19, 0.78, 0.215)), Vector((s * 0.09, 0.74, 0.205))]
        _strap_ribbon(tack_mb, band_pts, width=0.042, thick=0.009, col=(1, 1, 1), bone="Spine", mat=0)
        ring_pts = []
        for k in range(13):
            a = math.tau * k / 12.0
            ring_pts.append(Vector((s * (0.214 + 0.004 * math.cos(a)), 0.875 + math.sin(a) * 0.046, 0.232 + math.cos(a) * 0.046)))
        tube_along_path(tack_mb, ring_pts, [0.008] * len(ring_pts), [0.008] * len(ring_pts), sides=6,
                        col_fn=lambda t, a, j: (1, 1, 1), weight_fn=lambda t, i, a: [("Spine", 1.0)],
                        cap_start=False, cap_end=False, mat=1)
    collar_pts = []
    for k in range(21):
        a = math.tau * k / 20.0
        collar_pts.append(Vector((math.sin(a) * 0.147, 1.075 + math.cos(a) * 0.155, 0.465 - math.cos(a) * 0.035)))
    _strap_ribbon_closed(tack_mb, collar_pts, width=0.05, thick=0.011, col=(1, 1, 1), bone="Neck", mat=0)

    leather = simple_material("ReindeerHarnessLeather", "7c1f24", 0.55, 0.0, coat=0.15)
    brass = simple_material("ReindeerBrass", "d6a349", 0.3, 0.85)
    tack_obj = tack_mb.to_object([leather, brass], smooth=True, armature=arm_obj)

    # 铃铛挂在颈圈前下方（金色铜材质槽 1，用单独小网格）
    bell_mb = MeshBuilder("ReindeerBell")
    bc = Vector((0, 0.90, 0.60))
    ellipsoid_into(bell_mb, bc, (0.034, 0.036, 0.034), 10, 6, col=(1, 1, 1), weights=[("Neck", 1.0)])
    bell_obj = bell_mb.to_object([brass], smooth=True, armature=arm_obj)

    # --- 骨骼挂点空物体 Socket_ReinL / Socket_ReinR（跟随 Spine，世界静止姿态为单位朝向） ---
    bone_tail_matrix = arm_data.bones["Spine"].matrix_local @ Matrix.Translation((0, arm_data.bones["Spine"].length, 0))
    for sname, gx in (("Socket_ReinL", 0.222), ("Socket_ReinR", -0.222)):
        sock = bpy.data.objects.new(sname, None)
        scene.collection.objects.link(sock)
        sock.empty_display_type = "CIRCLE"
        sock.empty_display_size = 0.05
        sock.parent = arm_obj
        sock.parent_type = "BONE"
        sock.parent_bone = "Spine"
        target_b = Matrix.Translation(G(gx, 0.875, 0.232))  # 环心外侧一点
        sock.matrix_parent_inverse = Matrix.Identity(4)
        sock.matrix_basis = bone_tail_matrix.inverted() @ target_b
    bpy.context.view_layer.update()

    # --- 五段步态动画 ---
    _create_reindeer_animations(arm_obj, hierarchy_order, parent_of, bone_specs)

    OUT_REINDEER.parent.mkdir(parents=True, exist_ok=True)
    _export_glb(OUT_REINDEER, with_anim=True)


def _palm_blade(mb: MeshBuilder, pts_g: list[Vector], widths: list[float], thickness: float,
                col0, col1, bone: str) -> None:
    # 沿路径的扁宽掌片：横截面宽沿掌面横向展开（近似水平偏外）
    pts_b = [G(p.x, p.y, p.z) for p in pts_g]
    frames = parallel_transport_frames(pts_b, Vector((1, 0, 0)))
    rings, cols, wss, vs = [], [], [], []
    for i, p in enumerate(pts_b):
        u, v, t = frames[i]
        row, crow = [], []
        # 横截面：宽向用 v（通常接近前后/侧向），厚向用 u
        wide = v if abs(v.dot(t)) < 0.2 else Vector((1, 0, 0))
        wide = (Vector((1, 0, 0)) - t * t.x).normalized() if abs(t.x) < 0.85 else u
        thick_dir = wide.cross(t).normalized()
        for j in range(8):
            a = math.tau * j / 8.0
            q = p + wide * (math.cos(a) * widths[i]) + thick_dir * (math.sin(a) * thickness * 0.5)
            row.append(q)
            crow.append(color_lerp(col0, col1, i / max(1, len(pts_b) - 1)))
        rings.append(row)
        cols.append(crow)
        wss.append([[(bone, 1.0)]] * 8)
        vs.append(i * 0.06)
    loft_rings(mb, rings, cols, wss, uv_u_scale=0.8, uv_v_scale=0.8, cap_start=True, cap_end=True, v_coords=vs)


def _strap_ribbon(mb: MeshBuilder, pts_g: list[Vector], width: float, thick: float, col, bone: str, mat: int = 0) -> None:
    # 皮带：截面为扁平圆角矩形（4 点超椭圆）
    n = len(pts_g)
    rings, cols, wss, vs = [], [], [], []
    for i in range(n):
        p = G(pts_g[i].x, pts_g[i].y, pts_g[i].z)
        p0 = G(pts_g[max(0, i - 1)].x, pts_g[max(0, i - 1)].y, pts_g[max(0, i - 1)].z)
        p1 = G(pts_g[min(n - 1, i + 1)].x, pts_g[min(n - 1, i + 1)].y, pts_g[min(n - 1, i + 1)].z)
        t = (p1 - p0).normalized()
        # 法向朝外（背离身体中心轴 x=0, y=0.9）
        outward = Vector((pts_g[i].x, (pts_g[i].y - 0.9) * 0.5, 0))
        ob = G(outward.x, outward.y, 0)
        u = ob - t * ob.dot(t)
        if u.length < 1e-4:
            u = Vector((1, 0, 0))
        u.normalize()
        w = t.cross(u).normalized()
        row = []
        for j in range(6):
            a = math.tau * j / 6.0
            q = p + w * (math.cos(a) * width * 0.5) + u * (math.sin(a) * thick * 0.5)
            row.append(q)
        rings.append(row)
        cols.append([col] * 6)
        wss.append([[(bone, 1.0)]] * 6)
        vs.append(i * 0.04)
    loft_rings(mb, rings, cols, wss, uv_u_scale=1.0, uv_v_scale=1.0, mat=mat, cap_start=True, cap_end=True, v_coords=vs)


def _strap_ribbon_closed(mb: MeshBuilder, pts_g: list[Vector], width: float, thick: float, col, bone: str, mat: int = 0) -> None:
    pts = list(pts_g[:-1])
    rings, cols, wss, vs = [], [], [], []
    n = len(pts)
    center_g = sum(pts, Vector()) / n
    for i in range(n):
        p_g = pts[i]
        t_g = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
        out_g = Vector((p_g.x - center_g.x, (p_g.y - center_g.y), 0)).normalized()
        # 皮带宽沿颈圈切线垂直方向（斜切向量），厚度朝外
        w_b = G(t_g.x, t_g.y, t_g.z).cross(G(out_g.x, out_g.y, 0).normalized()).normalized()
        # 简化：宽沿前后方向斜轴
        axis_w = Vector((0, 1, 0))
        ax_b = G(0, 0.35, 1).normalized()  # 颈轴方向
        u_b = G(out_g.x, out_g.y, 0).normalized()
        v_b = u_b.cross(ax_b).normalized()
        p_b = G(p_g.x, p_g.y, p_g.z)
        row = []
        for j in range(6):
            a = math.tau * j / 6.0
            q = p_b + v_b * (math.cos(a) * width * 0.5) + u_b * (math.sin(a) * thick * 0.5)
            row.append(q)
        rings.append(row)
        cols.append([col] * 6)
        wss.append([[(bone, 1.0)]] * 6)
        vs.append(i * 0.03)
    # 闭环放样（首尾相接）
    m = 6
    ids = [[mb.add_vert(rings[i][j], col, [(bone, 1.0)]) for j in range(m)] for i in range(n)]
    for i in range(n):
        i1 = (i + 1) % n
        for j in range(m):
            j1 = (j + 1) % m
            a, b, c, d = ids[i][j], ids[i][j1], ids[i1][j1], ids[i1][j]
            u0, u1 = j / m, (j + 1) / m
            mb.add_face([a, d, c], [(u0, i * 0.06), (u0, (i + 1) * 0.06), (u1, (i + 1) * 0.06)], mat)
            mb.add_face([a, c, b], [(u0, i * 0.06), (u1, (i + 1) * 0.06), (u1, i * 0.06)], mat)


# ---------------------------------------------------------------------------
# 步态动画生成（解析前向运动学 + 地面接触 IK，全骨骼采样，NLA 导出 5 段独立动画）
# ---------------------------------------------------------------------------

def _rot_axis_arm(ax_god: tuple[float, float, float], deg: float) -> Matrix:
    # 绕 Godot 坐标轴旋转 deg 度 -> 对应 Blender 轴
    ax_b = G(ax_god[0], ax_god[1], ax_god[2]).normalized()
    return Matrix.Rotation(math.radians(deg), 4, ax_b)


def _mb_from_arm_rotation(bone_rest: Matrix, parent_posed_rot_delta: Quaternion, ax_god, deg: float) -> Matrix:
    """给定父骨骼当前相对 rest 的旋转增量，计算子骨绕 armature 轴 ax_god 旋转 deg 的 matrix_basis。"""
    # 在 armature 空间绕轴旋转 R_arm 后，局部 basis = (R_rest)^-1 @ (Qp^-1 @ R_arm @ Qp) @ R_rest
    # 简化：直接以局部轴表达（父姿态下的轴近似，对膝/肘单平面关节完全精确）
    q_rest = bone_rest.to_quaternion()
    ax_arm_b = G(ax_god[0], ax_god[1], ax_god[2]).normalized()
    # 局部旋转轴 = rest 旋转逆 * (父增量逆 * arm轴)
    ax_in_parent = parent_posed_rot_delta.inverted() @ ax_arm_b
    ax_local = (q_rest.inverted() @ ax_in_parent).normalized()
    return Matrix.Rotation(math.radians(deg), 4, ax_local)


def _create_reindeer_animations(arm_obj, hierarchy_order, parent_of, bone_specs) -> None:
    scene = bpy.context.scene
    scene.render.fps = 30
    arm_data = arm_obj.data
    rest_mats = {b.name: b.matrix_local.copy() for b in arm_data.bones}
    # 各骨 rest 头部位置
    h_rest = {name: rest_mats[name].to_translation() for name in hierarchy_order}

    # 姿态字典: {bone_name: [(axis_god, deg), ...]} 加特殊平移 ("Root", loc_g, (dx,dy,dz)) 由 mb 组合
    def _fk_all(pose_spec: dict, root_offset_g=(0.0, 0.0, 0.0), spine_offset_g=(0.0, 0.0, 0.0)) -> dict[str, Matrix]:
        m_arm: dict[str, Matrix] = {}
        for name in hierarchy_order:
            p = parent_of[name]
            rest_b = rest_mats[name]
            off_arm = Vector((0, 0, 0))
            if p is None:
                m_base = rest_b.copy()
                if name == "Root":
                    off_arm = G(*root_offset_g)
            else:
                b_rel = rest_mats[p].inverted() @ rest_b
                m_base = m_arm[p] @ b_rel
                if name == "Spine":
                    off_arm = G(*spine_offset_g)

            d_local = Matrix.Identity(3)
            for ax_god, deg in pose_spec.get(name, []):
                if abs(deg) < 1e-6:
                    continue
                ax_arm_b = G(ax_god[0], ax_god[1], ax_god[2]).normalized()
                r_step = Matrix.Rotation(math.radians(deg), 3, ax_arm_b)
                d_local = r_step @ d_local

            r_posed = d_local @ m_base.to_3x3()
            m_arm[name] = Matrix.Translation(m_base.to_translation() + off_arm) @ r_posed.to_4x4()
        return m_arm

    def build_pose(pose_spec: dict, root_offset_g=(0.0, 0.0, 0.0), spine_offset_g=(0.0, 0.0, 0.0)) -> dict[str, Matrix]:
        # 按层级顺序求精确 matrix_basis，使 Blender 实际求值 M_arm[b] = M_arm[p] @ B_rel @ mb[b] 完全吻合目标 FK。
        m_arm = _fk_all(pose_spec, root_offset_g, spine_offset_g)
        mbs = {}
        for name in hierarchy_order:
            p = parent_of[name]
            rest_b = rest_mats[name]
            if p is None:
                m_base = rest_b.copy()
            else:
                m_base = m_arm[p] @ (rest_mats[p].inverted() @ rest_b)
            mbs[name] = m_base.inverted() @ m_arm[name]
        return mbs

    # --- 地面接触解析 IK（绕 Godot X 单平面三关节链：UpperLeg + Knee + Hoof）---
    # 蹄底中心在 Hoof 骨上的局部参考点：rest 世界坐标 G(x, 0, tz) 精确对应分趾蹄底面 y=0。
    leg_ik_info = {}
    for code, side, tz in (("FL", 1, 0.315), ("FR", -1, 0.315), ("BL", 1, -0.455), ("BR", -1, -0.455)):
        b_hf = f"Hoof{code}"
        tip_local = rest_mats[b_hf].inverted() @ G(side * (0.135 if code.startswith("F") else 0.145), 0.0, tz)
        leg_ik_info[code] = (f"UpperLeg{code}", f"Knee{code}", b_hf, tip_local, tz)

    def solve_leg_ik(code: str, target_y: float, target_z: float, pitch_hf_deg: float,
                     base_spec: dict, root_off=(0.0, 0.0, 0.0), spine_off=(0.0, 0.0, 0.0)) -> tuple[float, float, float]:
        """给定蹄底目标高度 y 与前后位置 z（Godot 坐标）以及期望蹄骨总俯角 pitch_hf_deg（0=蹄底水平贴地），
        用数值牛顿迭代求 UpperLeg / Knee 转角（度）。base_spec 提供 Spine 等父级姿态。"""
        b_up, b_kn, b_hf, tip_local, _ = leg_ik_info[code]

        def tip_yz(a1: float, a2: float) -> tuple[float, float]:
            sp = dict(base_spec)
            # 总蹄骨俯角 = a1 + a2 + a3 = pitch_hf_deg（三关节旋转轴同为 Godot X，严格可交换相加）
            a3 = pitch_hf_deg - a1 - a2
            sp[b_up] = [((1, 0, 0), a1)]
            sp[b_kn] = [((1, 0, 0), a2)]
            sp[b_hf] = [((1, 0, 0), a3)]
            m = _fk_all(sp, root_off, spine_off)[b_hf]
            p_bl = m @ tip_local
            # Blender -> Godot: y_g = z_b, z_g = -y_b
            return (p_bl.z, -p_bl.y)

        # 初始猜测：从当前 base_spec 中读取或给中立角
        a1 = 0.0
        a2 = 0.0
        for spec_item in base_spec.get(b_up, []):
            a1 += spec_item[1]
        for spec_item in base_spec.get(b_kn, []):
            a2 += spec_item[1]
        eps = 0.05
        for _ in range(14):
            y0, z0 = tip_yz(a1, a2)
            ey, ez = target_y - y0, target_z - z0
            if math.hypot(ey, ez) < 1e-4:
                break
            ya, za = tip_yz(a1 + eps, a2)
            yb, zb = tip_yz(a1, a2 + eps)
            j11, j21 = (ya - y0) / eps, (za - z0) / eps
            j12, j22 = (yb - y0) / eps, (zb - z0) / eps
            det = j11 * j22 - j12 * j21
            if abs(det) < 1e-7:
                break
            da1 = (ey * j22 - ez * j12) / det
            da2 = (ez * j11 - ey * j21) / det
            # 限制单步幅度防止翻折过膝关节奇异点
            da1 = clamp(da1, -20.0, 20.0)
            da2 = clamp(da2, -25.0, 25.0)
            a1 += da1
            a2 += da2
            a1 = clamp(a1, -65.0, 65.0)
            a2 = clamp(a2, -85.0, 95.0) if code.startswith("F") else clamp(a2, -95.0, 85.0)
        return a1, a2, pitch_hf_deg - a1 - a2

    def neutral_spec() -> dict:
        # 标准自然站姿（颈部挺起、头部自然前伸水平、四肢垂直）
        return {
            "Spine": [], "Neck": [], "Head": [], "Jaw": [],
            "EarL": [((0, 0, 1), -4.0)], "EarR": [((0, 0, 1), 4.0)],
        }

    rest_tz_map = {code: leg_ik_info[code][4] for code in ("FL", "FR", "BL", "BR")}

    def ik_gait_fn(phase: float, offsets: dict, beta: float, stride_half: float, lift_h: float,
                   body_overrides: dict, root_off=(0, 0, 0), spine_off=(0, 0, 0)) -> dict:
        """支撑相蹄底精确锁在 y=0 并沿地面从前往后移动（零滑步零穿地）；摆动相平滑抬蹄回前。"""
        spec = dict(neutral_spec())
        spec.update(body_overrides)
        # 先求父级 FK 以确定各腿足端 z 摆动中心随身体平移的偏移（root_off 为世界平移，目标点已含）
        for code, off in offsets.items():
            u = (phase - off) % 1.0
            fore = code.startswith("F")
            tz0 = rest_tz_map[code]
            if u < beta:
                s = u / beta
                # 支撑相：落蹄在前 (+stride_half) 推到后 (-stride_half)，高度恒为 0
                z_g = tz0 + stride_half * math.cos(math.pi * s)
                y_g = 0.0
                pitch_hf = -4.0 * math.sin(math.pi * s) if fore else 4.0 * math.sin(math.pi * s)
            else:
                s = (u - beta) / (1.0 - beta)
                sw = s * s * s * (s * (s * 6 - 15) + 10)
                z_g = tz0 + stride_half * (-1.0 + 2.0 * sw)
                y_g = lift_h * (math.sin(math.pi * s) ** 0.9)
                pitch_hf = (-14.0 if fore else 10.0) * math.sin(math.pi * s)
            a1, a2, a3 = solve_leg_ik(code, y_g, z_g, pitch_hf, spec, root_off, spine_off)
            spec[f"UpperLeg{code}"] = [((1, 0, 0), a1)]
            spec[f"Knee{code}"] = [((1, 0, 0), a2)]
            spec[f"Hoof{code}"] = [((1, 0, 0), a3)]
        return spec

    anims = []

    # 1. walk（四拍侧对步：FL -> BL -> FR -> BR，周期 1.2s = 36 帧）
    P = 36
    def walk_pose_fn(ph):
        ro = (0, 0.006 * math.sin(math.tau * 2 * ph), 0.0)
        bo = {"Spine": [((1, 0, 0), 2.0 * math.sin(math.tau * 2 * ph))],
              "Neck": [((1, 0, 0), 2.5 * math.sin(math.tau * 2 * ph + 0.8))],
              "Head": [((1, 0, 0), -1.5 * math.sin(math.tau * 2 * ph + 0.8))],
              "Jaw": [((1, 0, 0), 1.2 * max(0, math.sin(math.tau * ph * 2)))],
              "EarL": [((0, 0, 1), -4 - 4 * math.sin(math.tau * ph))],
              "EarR": [((0, 0, 1), 4 + 3 * math.sin(math.tau * ph + 1.2))]}
        return ik_gait_fn(ph, {"FL": 0.0, "BL": 0.25, "FR": 0.5, "BR": 0.75}, beta=0.62,
                          stride_half=0.115, lift_h=0.095, body_overrides=bo, root_off=ro)
    anims.append(("walk", P, walk_pose_fn, lambda ph: (0, 0.006 * math.sin(math.tau * 2 * ph), 0.0), (0, 0, 0)))

    # 2. trot（对角双拍：FL+BR 同相，FR+BL 反相，周期 0.6s = 18 帧）
    P = 18
    def trot_pose_fn(ph):
        ro = (0, 0.018 * math.sin(math.tau * 2 * ph), 0.0)
        bo = {"Spine": [((1, 0, 0), 2.5 * math.sin(math.tau * 2 * ph + 0.4))],
              "Neck": [((1, 0, 0), -4.0 + 3.5 * math.sin(math.tau * 2 * ph))],
              "Head": [((1, 0, 0), 2.5 - 2.5 * math.sin(math.tau * 2 * ph))],
              "Jaw": [((0, 0, 1), 0.0)],
              "EarL": [((0, 0, 1), -6 - 5 * math.sin(math.tau * 2 * ph))],
              "EarR": [((0, 0, 1), 6 + 5 * math.sin(math.tau * 2 * ph))]}
        return ik_gait_fn(ph, {"FL": 0.0, "BR": 0.0, "FR": 0.5, "BL": 0.5}, beta=0.45,
                          stride_half=0.155, lift_h=0.16, body_overrides=bo, root_off=ro)
    anims.append(("trot", P, trot_pose_fn, lambda ph: (0, 0.018 * math.sin(math.tau * 2 * ph), 0.0), (0, 0, 0)))

    # 3. gallop（奔袭四拍带腾空：周期 0.533s = 16 帧）
    P = 16
    def gallop_root_off(ph):
        # 前蹄支撑相（ph≈0~0.3）重心压低蓄力，腾空相（ph≈0.55~0.8）身体拱起越过地面
        return (0, -0.042 * math.cos(math.tau * ph - 0.25), 0.0)

    def gallop_pose_fn(ph):
        ro = gallop_root_off(ph)
        # 正 Spine 角使胸前下压：支撑期略低头压肩，腾空期抬胸前跃
        bo = {"Spine": [((1, 0, 0), 4.5 * math.sin(math.tau * ph + 0.6))],
              "Neck": [((1, 0, 0), -12.0 - 7.0 * math.sin(math.tau * ph + 0.4))],
              "Head": [((1, 0, 0), 6.0 + 4.0 * math.sin(math.tau * ph + 0.4))],
              "Jaw": [((1, 0, 0), 3.0 * (0.5 + 0.5 * math.sin(math.tau * ph)))],
              "EarL": [((0, 0, 1), -12.0)], "EarR": [((0, 0, 1), 12.0)]}
        return ik_gait_fn(ph, {"FL": 0.0, "FR": 0.13, "BL": 0.52, "BR": 0.64}, beta=0.34,
                          stride_half=0.21, lift_h=0.26, body_overrides=bo, root_off=ro)
    anims.append(("gallop", P, gallop_pose_fn, gallop_root_off, (0, 0, 0)))

    # 4. glide（飞行滑翔：四肢优雅收拢悬垂、颈前伸头平视、缓慢波浪摆腿，周期 2.4s = 72 帧）
    P = 72
    def glide_fn(ph):
        w = math.sin(math.tau * ph)
        w2 = math.sin(math.tau * ph + 1.6)
        spec = neutral_spec()
        spec.update({
            "Spine": [((1, 0, 0), 6.0 + 2.5 * w)],  # 身体略前倾俯冲感
            "Neck": [((1, 0, 0), -18.0 + 3.5 * w)],  # 颈向前伸
            "Head": [((1, 0, 0), 11.0 + 2.0 * w2)],  # 头抬起保持视线向前
            "Jaw": [((1, 0, 0), 1.5 * w2)],
            "EarL": [((0, 0, 1), -14.0 + 4 * w2)], "EarR": [((0, 0, 1), 14.0 - 4 * w)],
            "UpperLegFL": [((1, 0, 0), -38.0 + 7.0 * w)], "KneeFL": [((1, 0, 0), 74.0 + 6.0 * w2)],
            "HoofFL": [((1, 0, 0), -24.0)],
            "UpperLegFR": [((1, 0, 0), -30.0 + 7.0 * w2)], "KneeFR": [((1, 0, 0), 68.0 + 6.0 * w)],
            "HoofFR": [((1, 0, 0), -22.0)],
            "UpperLegBL": [((1, 0, 0), 32.0 + 5.0 * w2)], "KneeBL": [((1, 0, 0), -48.0 + 6.0 * w)],
            "HoofBL": [((1, 0, 0), -12.0)],
            "UpperLegBR": [((1, 0, 0), 25.0 + 5.0 * w)], "KneeBR": [((1, 0, 0), -44.0 + 6.0 * w2)],
            "HoofBR": [((1, 0, 0), -10.0)],
        })
        return spec
    anims.append(("glide", P, glide_fn, lambda ph: (0, 0.018 * math.sin(math.tau * ph), 0), (0, 0, 0)))

    # 5. land（落蹄吸震再站稳：26 帧，非循环，首尾干净落地站立）
    # land 触地时序：t=0 空中伸蹄前探 -> t=0.28 前蹄着地吸震 -> t=0.52 后蹄落地站稳
    land_keys = [
        # t, root_y, spine_pitch, neck_pitch, head_pitch, fl_y, bl_y
        (0.00, 0.08, -12.0, 8.0, 4.0, 0.22, 0.20),
        (0.18, 0.03, -8.0, 12.0, 2.0, 0.05, 0.12),
        (0.34, -0.07, 8.0, 16.0, -4.0, 0.0, 0.04),
        (0.52, -0.075, 6.0, 12.0, -2.0, 0.0, 0.0),
        (0.78, -0.02, 2.0, 4.0, 1.0, 0.0, 0.0),
        (1.00, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
    ]

    def land_fn(t):
        def interp_row(col):
            for i in range(len(land_keys) - 1):
                if t <= land_keys[i + 1][0] + 1e-6:
                    t0 = land_keys[i][0]
                    t1 = land_keys[i + 1][0]
                    u = clamp((t - t0) / max(t1 - t0, 1e-5))
                    u = u * u * (3 - 2 * u)
                    return lerp(land_keys[i][col], land_keys[i + 1][col], u)
            return land_keys[-1][col]
        ro = (0, interp_row(1), 0.0)
        bo = {
            "Spine": [((1, 0, 0), interp_row(2))],
            "Neck": [((1, 0, 0), interp_row(3))],
            "Head": [((1, 0, 0), interp_row(4))],
            "Jaw": [((1, 0, 0), 3.0 * math.sin(math.pi * t))],
        }
        spec = dict(neutral_spec())
        spec.update(bo)
        fl_y = interp_row(5)
        bl_y = interp_row(6)
        for code, y_t in (("FL", fl_y), ("FR", fl_y), ("BL", bl_y), ("BR", bl_y)):
            tz0 = rest_tz_map[code]
            # 触地前略前伸，落地后保持中立位不滑步
            z_t = tz0 + (0.05 * clamp(y_t / 0.22, 0, 1) if code.startswith("F") else -0.04 * clamp(y_t / 0.2, 0, 1))
            pitch_hf = -6.0 * clamp(y_t / 0.22, 0, 1)
            a1, a2, a3 = solve_leg_ik(code, y_t, z_t, pitch_hf, spec, ro, (0, 0, 0))
            spec[f"UpperLeg{code}"] = [((1, 0, 0), a1)]
            spec[f"Knee{code}"] = [((1, 0, 0), a2)]
            spec[f"Hoof{code}"] = [((1, 0, 0), a3)]
        return spec

    anims.append(("land", 26, land_fn, lambda t: (0, interp_land_y(t, land_keys), 0), (0, 0, 0)))

    arm_obj.animation_data_create()
    nla_tracks = []
    for name, period, fn, root_off_fn, spine_off_fn in anims:
        act = bpy.data.actions.new(name)
        arm_obj.animation_data.action = act
        total_frames = int(round(period))  # 循环段 period 帧，另加结束帧 period+1 保证闭合
        last_f = period if name == "land" else period + 1
        for f in range(1, last_f + 1):
            if name == "land":
                t_param = (f - 1) / (last_f - 1)
            else:
                t_param = (f - 1) / period
            spec = fn(t_param)
            ro = root_off_fn(t_param) if callable(root_off_fn) else (0, 0, 0)
            so = spine_off_fn(t_param) if callable(spine_off_fn) else (0, 0, 0)
            mbs = build_pose(spec, root_offset_g=ro, spine_offset_g=so)
            for bn in hierarchy_order:
                pb = arm_obj.pose.bones[bn]
                pb.rotation_mode = "QUATERNION"
                mb = mbs[bn]
                pb.rotation_quaternion = mb.to_quaternion()
                pb.location = mb.to_translation()
                pb.keyframe_insert("rotation_quaternion", frame=f)
                pb.keyframe_insert("location", frame=f)
        for fc in act.fcurves if hasattr(act, "fcurves") else []:
            for kp in fc.keyframe_points:
                kp.interpolation = "LINEAR"
        tr = arm_obj.animation_data.nla_tracks.new()
        tr.name = name
        strip = tr.strips.new(name, 1, act)
        strip.name = name
        strip.action_frame_start = 1.0
        strip.action_frame_end = float(last_f)
        strip.frame_start = 1.0
        strip.frame_end = float(last_f)
        tr.mute = True
        nla_tracks.append(tr)
    arm_obj.animation_data.action = None
    # 退出时清理 pose 到 rest，避免静止姿势被记录为非零
    for pb in arm_obj.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = Quaternion((1, 0, 0, 0))


def interp_land_y(t: float, keys) -> float:
    for i in range(len(keys) - 1):
        if t <= keys[i + 1][0] + 1e-6:
            u = clamp((t - keys[i][0]) / max(keys[i + 1][0] - keys[i][0], 1e-5))
            u = u * u * (3 - 2 * u)
            return lerp(keys[i][1], keys[i + 1][1], u)
    return 0.0


def _combine_spec(a: dict, b: dict) -> dict:
    out = dict(a)
    for k, v in b.items():
        out[k] = out.get(k, []) + v
    return out


# ---------------------------------------------------------------------------
# 导出
# ---------------------------------------------------------------------------

def _export_glb(path: Path, with_anim: bool) -> None:
    kwargs = dict(
        filepath=str(path),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_normals=True,
        export_texcoords=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_skins=True,
        export_all_influences=False,
        export_def_bones=False,
        export_vertex_color="ACTIVE",
        export_cameras=False,
        export_lights=False,
    )
    if with_anim:
        kwargs.update(
            export_animation_mode="NLA_TRACKS",
            export_force_sampling=True,
            export_frame_range=False,
            export_anim_single_armature=False,
            export_bake_animation=False,
        )
    else:
        kwargs["export_animations"] = False
    bpy.ops.export_scene.gltf(**kwargs)

    # 统计导出面数
    total_tris = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            me = obj.data
            me.calc_loop_triangles()
            total_tris += len(me.loop_triangles)
    print(f"[HERO] exported {path.name}: {path.stat().st_size} bytes, source_tris={total_tris}")


def main() -> None:
    # 先导出驯鹿，再导出栗子炉（各自先重置场景再建材质）
    bpy.ops.wm.read_factory_settings(use_empty=True)
    deer_mats = make_reindeer_materials()
    build_reindeer(deer_mats)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    roaster_mats = make_roaster_materials()
    build_chestnut_roaster(roaster_mats)
    print("[HERO] ALL_DONE")


if __name__ == "__main__":
    main()
