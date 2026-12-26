# -*- coding: utf-8 -*-
"""
圣诞 Demo 后院标准 .glb 试点道具（Blender 5.2 无头批处理建模 + 程序化烘焙 PBR 贴图）。

运行（仓库根目录，后台无头）：
  "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" ^
      --background --factory-startup --python tools/build_yard_props_blender.py

产物（自包含内嵌 512x512 底色/ORM(粗糙度+金属度)/法线贴图的 .glb）：
  game/art/props/yard_woodrack.glb   带榫卯顶棚、积雪斜檐、年轮圆木与捆绳柴捆的木柴架（<=1800 三角面）
  game/art/props/yard_shovel.glb     弧形木柄、铆钉金属铲斗与挂绳雪铲（<=900 三角面）

坐标与单位：
  Blender 建模为 Z-up、米制，-Y 为正面（屋顶低檐朝向、圆木年轮端面、铲斗开口朝 -Y）。
  glTF 导出 export_yup=True 后转换为 Y-up，正面映射为 Godot / glTF 的 +Z。
  每个模型合并为单一 Mesh 对象（多材质槽，控制 DrawCall），原点位于包围盒底面中心（min_y=0、x/z 中心=0）。

参考：game/snow_street/backyard_handmade.gd 的柴架（约 1.46m 宽、单坡向院内、端面 +Z）与
雪铲尺度，以及色票（杉木/桧木暖棕、浅色心边材年轮、深蓝调白雪、暗铁/钢与少量朱红点缀）。
所有贴图由脚本内 numpy 周期噪声/高度场程序化生成并烘焙为 PNG 像素缓冲内嵌，无外部贴图依赖。
"""

import math
import os
import random
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

TEX_SIZE = 512
REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO_ROOT, "game", "art", "props")


# =====================================================================
# 一、程序化贴图合成与烘焙（numpy -> Blender Packed Image -> glTF PBR）
# =====================================================================

def hex_rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float64)


def smoothstep01(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def pnoise(u, v, pu, pv, seed):
    """严格周期 (pu, pv) 的二维值噪声，u/v 在 [0,1) 内可无缝平铺。"""
    x = u * pu
    y = v * pv
    ix = np.floor(x).astype(np.int64)
    iy = np.floor(y).astype(np.int64)
    fx = smoothstep01(x - ix)
    fy = smoothstep01(y - iy)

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
    return (a00 * (1.0 - fx) + a10 * fx) * (1.0 - fy) + (a01 * (1.0 - fx) + a11 * fx) * fy


def pfbm(u, v, pu, pv, seed, octaves=4, gain=0.5):
    total = np.zeros_like(u)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        total += amp * pnoise(u, v, pu * (2 ** o), pv * (2 ** o), seed + o * 31)
        norm += amp
        amp *= gain
    return total / norm


def height_to_normal_rgb(h, strength=4.0, wrap=True):
    """从高度场烘焙 OpenGL(+Y) 切线空间法线（glTF/Godot 标准）。"""
    if wrap:
        dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
        dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    else:
        dx = np.empty_like(h)
        dy = np.empty_like(h)
        dx[:, 1:-1] = (h[:, 2:] - h[:, :-2]) * 0.5
        dx[:, 0] = h[:, 1] - h[:, 0]
        dx[:, -1] = h[:, -1] - h[:, -2]
        dy[1:-1, :] = (h[2:, :] - h[:-2, :]) * 0.5
        dy[0, :] = h[1, :] - h[0, :]
        dy[-1, :] = h[-1, :] - h[-2, :]
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1)


def mix_color(c1, c2, t):
    t = np.asarray(t)
    if t.ndim == 2:
        t = t[..., None]
    return c1 * (1.0 - t) + c2 * t


def uv_grid(size=TEX_SIZE):
    # numpy 行序即 Blender 像素缓冲自下而上的 v 坐标（第 0 行 = v=0）
    v = (np.arange(size, dtype=np.float64) + 0.5) / size
    u = (np.arange(size, dtype=np.float64) + 0.5) / size
    uu, vv = np.meshgrid(u, v)
    return uu, vv


def make_packed_image(name, rgb, is_srgb):
    size = rgb.shape[0]
    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 1.0).astype(np.float32)
    img = bpy.data.images.new(name, width=size, height=size, alpha=True)
    img.colorspace_settings.name = "sRGB" if is_srgb else "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def build_pbr_material(name, albedo, height, roughness, metallic, normal_strength=4.0,
                       wrap_normal=True, tex_ext="REPEAT", preview_rgb=None, spec_level=0.5):
    tex_ext = "REPEAT"  # 统一 REPEAT，确保共享采样器不产生 wrap 警告；圆盘/木柄 UV 均落在 [0,1] 内
    """把底色/高度/粗糙度/金属度烘焙成三张贴图并搭建标准 glTF 材质节点。"""
    normal_rgb = height_to_normal_rgb(height, strength=normal_strength, wrap=wrap_normal)
    size = albedo.shape[0]
    orm = np.ones((size, size, 3), dtype=np.float64)
    orm[..., 1] = np.clip(roughness, 0.03, 1.0)
    orm[..., 2] = np.clip(metallic, 0.0, 1.0)

    img_base = make_packed_image(name + "_BaseColor", albedo, True)
    img_orm = make_packed_image(name + "_ORM", orm, False)
    img_nrm = make_packed_image(name + "_Normal", normal_rgb, False)

    mat = bpy.data.materials.new(name)
    mat.use_backface_culling = True  # 导出单面材质，避免移动端双面 overdraw
    if preview_rgb is None:
        preview_rgb = np.mean(albedo.reshape(-1, 3), axis=0)
    mat.diffuse_color = (float(preview_rgb[0]), float(preview_rgb[1]), float(preview_rgb[2]), 1.0)

    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Specular IOR Level"].default_value = spec_level

    ti_base = nt.nodes.new("ShaderNodeTexImage")
    ti_base.image = img_base
    ti_base.extension = tex_ext
    ti_base.interpolation = "Linear"
    nt.links.new(ti_base.outputs["Color"], bsdf.inputs["Base Color"])

    ti_orm = nt.nodes.new("ShaderNodeTexImage")
    ti_orm.image = img_orm
    ti_orm.extension = tex_ext
    sep_node = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(ti_orm.outputs["Color"], sep_node.inputs["Color"])
    nt.links.new(sep_node.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep_node.outputs["Blue"], bsdf.inputs["Metallic"])

    ti_nrm = nt.nodes.new("ShaderNodeTexImage")
    ti_nrm.image = img_nrm
    ti_nrm.extension = tex_ext
    nrm_node = nt.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = 1.0
    nt.links.new(ti_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def tex_yard_wood(seed=11):
    """暖杉/桧木：沿 V 向长木纹、深浅早材晚材带、细木孔与温和光泽差。"""
    u, v = uv_grid()
    warp = pfbm(u, v, 4, 2, seed, 3) * 0.09
    streak = pnoise(u + warp * 0.3, v, 26, 3, seed + 5)
    fine = 0.5 + 0.5 * np.sin(2.0 * np.pi * (u * 92.0 + warp * 26.0 + 1.6 * pnoise(u, v, 10, 2, seed + 9)))
    broad = pfbm(u, v, 5, 2, seed + 20, 3)
    grain = np.clip(0.58 * streak + 0.42 * fine, 0, 1)

    dark = hex_rgb("#7c482c")
    mid = hex_rgb("#a86e42")
    honey = hex_rgb("#c9935d")
    col = mix_color(dark, mid, smoothstep01(grain * 1.2 - 0.1))
    col = mix_color(col, honey, smoothstep01((broad - 0.38) * 1.5) * 0.65)
    pores = pnoise(u, v, 150, 22, seed + 40)
    pore_mask = smoothstep01((pores - 0.72) * 4.0) * 0.35
    col = mix_color(col, dark * 0.8, pore_mask)

    height = 0.55 * grain + 0.25 * broad - 0.2 * pore_mask
    rough = np.clip(0.58 + 0.20 * (1.0 - grain) + 0.08 * (broad - 0.5), 0.5, 0.86)
    return col, height, rough, 0.0, 4.2, True, "REPEAT", hex_rgb("#b98050"), 0.42


def tex_log_bark(seed=23):
    """圆木外皮：交错断裂的纵向深裂沟、块状树皮鳞片与少量风化灰褐高光。"""
    u, v = uv_grid()
    warp = pfbm(u, v, 7, 8, seed, 4) * 0.16
    fiss_phase = (u + warp) * 24.0
    ridge = np.abs(np.sin(np.pi * fiss_phase))
    plates = ridge ** 0.42
    # 横向错断纹让树皮呈错落的鳞块，而不是贯通整面的等距竖条
    block_n = pnoise(u, v, 20, 16, seed + 19)
    cross_cut = smoothstep01((0.34 - block_n) * 5.0)
    detail = pfbm(u, v, 48, 20, seed + 7, 3)
    val = np.clip(plates * (0.78 + 0.22 * detail) - cross_cut * 0.72, 0, 1)

    crevice = hex_rgb("#332016")
    bark_mid = hex_rgb("#734a34")
    bark_hi = hex_rgb("#a37352")
    weather = hex_rgb("#948171")
    col = mix_color(crevice, bark_mid, smoothstep01(val * 1.9))
    col = mix_color(col, bark_hi, smoothstep01((val - 0.58) * 2.4) * 0.65)
    col = mix_color(col, weather, smoothstep01((detail - 0.62) * 3.0) * 0.20)

    height = val * 0.88 + detail * 0.12
    rough = np.clip(0.95 - 0.1 * val, 0.8, 0.97)
    return col, height, rough, 0.0, 10.0, True, "REPEAT", hex_rgb("#6e4632"), 0.32


def tex_log_end(seed=37):
    """圆木端面：外圈树皮、浅边材、心材同心年轮（非均匀间距）、髓心、木射线与干燥裂口。
    几何 UV 圆盘映射到 (0.5,0.5)、半径约 0.455 处，正对树皮外缘。
    """
    u, v = uv_grid()
    dx = u - 0.496
    dy = v - 0.504
    r = np.sqrt(dx * dx + dy * dy)
    th = np.arctan2(dy, dx)

    ang_warp = 0.008 * np.sin(3.0 * th + 0.6) + 0.005 * np.sin(5.0 * th + 2.1) + 0.003 * np.sin(9.0 * th + 4.0)
    rw = np.maximum(0.0, r + ang_warp)
    # 非线性拉伸让外圈年轮略密，内圈宽
    ring_coord = rw * 31.0 + rw * rw * 38.0
    fr = ring_coord - np.floor(ring_coord)
    latewood = smoothstep01((fr - 0.58) / 0.30) * (1.0 - smoothstep01((fr - 0.92) / 0.08))
    grain_soft = pnoise(u, v, 60, 60, seed + 3)

    pith_c = hex_rgb("#a87743")
    heart_a = hex_rgb("#d8a86d")
    heart_b = hex_rgb("#c48d52")
    late_c = hex_rgb("#9e6736")
    sap_c = hex_rgb("#e9cc97")
    bark_c = hex_rgb("#5a3827")

    heart_grad = np.clip(rw / 0.40, 0, 1)
    wood = mix_color(heart_a, heart_b, heart_grad * 0.75 + grain_soft * 0.25)
    wood = mix_color(wood, pith_c, np.exp(-((r / 0.024) ** 2)) * 0.8)
    wood = mix_color(wood, late_c, latewood * 0.62)
    # 木射线细亮纹
    rays = np.power(np.maximum(0.0, np.sin(th * 41.0 + 2.2 * np.sin(th * 6.0))), 18.0)
    wood = mix_color(wood, hex_rgb("#f0cf98"), rays * 0.14 * smoothstep01(r / 0.05))

    # 三条干缩裂口：角度略弯、从外皮向内延伸
    crack = np.zeros_like(r)
    for ang0, r_start, bend in [(0.82, 0.13, 0.10), (3.42, 0.24, -0.12), (5.18, 0.18, 0.08)]:
        d_ang = (th - ang0 - bend * (0.45 - np.minimum(r, 0.45)))
        d_ang = (d_ang + np.pi) % (2.0 * np.pi) - np.pi
        half_w = 0.010 * smoothstep01((r - r_start) / 0.22) * (0.65 + 0.35 * np.sin(r * 70.0))
        cmask = (r > r_start) & (r < 0.462) & (np.abs(d_ang) < np.maximum(half_w, 1e-4))
        crack = np.maximum(crack, np.where(cmask, smoothstep01((half_w - np.abs(d_ang)) / np.maximum(half_w, 1e-4)), 0.0))
    crack = crack * (1.0 - smoothstep01((r - 0.445) / 0.018))

    bark_mask = smoothstep01((r - 0.448) / 0.008)
    sap_mask = smoothstep01((r - 0.398) / 0.010) * (1.0 - bark_mask)
    bark_tex = pnoise(u, v, 64, 64, seed + 55)
    bark_col = mix_color(hex_rgb("#472b1d"), hex_rgb("#7d5239"), bark_tex)
    col = mix_color(wood, sap_c, sap_mask * 0.92)
    col = mix_color(col, bark_col, bark_mask)
    col = mix_color(col, hex_rgb("#4d2e1b"), crack * 0.88)

    height = 0.62 - 0.16 * latewood + 0.06 * grain_soft + 0.28 * bark_mask * bark_tex - 0.65 * crack
    rough = 0.62 + 0.12 * latewood + 0.26 * bark_mask - 0.08 * sap_mask
    return col, height, rough, 0.0, 4.0, False, "EXTEND", hex_rgb("#c7985d"), 0.4


def tex_snow(seed=51):
    """粉雪：柔蓝阴影、奶油白雪粒与少量低粗糙度微闪点，法线保持柔和不碎石感。"""
    u, v = uv_grid()
    drift = pfbm(u, v, 5, 5, seed, 3)
    gran = pnoise(u, v, 120, 120, seed + 9)
    white = hex_rgb("#f4f8ff")
    cool = hex_rgb("#d5e3f6")
    col = mix_color(white, cool, smoothstep01((0.52 - drift) * 1.8) * 0.65 + gran * 0.08)

    # 微闪晶点（稀疏高光低粗糙度像素簇）
    rng = np.random.default_rng(seed + 77)
    spark_mask = np.zeros_like(u, dtype=bool)
    idx = rng.choice(u.size, size=240, replace=False)
    spark_mask.flat[idx] = True
    col = np.where(spark_mask[..., None], hex_rgb("#ffffff"), col)

    height = drift * 0.7 + gran * 0.3
    rough = np.where(spark_mask, 0.28, np.clip(0.80 + 0.10 * (gran - 0.5) + 0.04 * drift, 0.74, 0.94))
    return col, height, rough, 0.0, 2.6, True, "REPEAT", hex_rgb("#eef4ff"), 0.52


def tex_twine(seed=67):
    """麻/棉捆绳：三股斜向绞纹（整数频率确保 UV 双向无缝）与细纤维丝。"""
    u, v = uv_grid()
    phase = np.mod(u * 3.0 + v * 12.0, 1.0)
    strand = np.sin(np.pi * phase) ** 0.72
    fiber = 0.5 + 0.5 * np.sin(2.0 * np.pi * (u * 18.0 + v * 72.0))
    fuzz = pnoise(u, v, 90, 90, seed + 4)
    val = np.clip(strand * 0.72 + fiber * 0.18 + fuzz * 0.10, 0, 1)

    crev = hex_rgb("#86603b")
    body = hex_rgb("#c8a271")
    hi = hex_rgb("#e3c493")
    col = mix_color(crev, body, smoothstep01(val * 1.4))
    col = mix_color(col, hi, smoothstep01((val - 0.72) * 3.0) * 0.55)

    height = strand * 0.8 + fiber * 0.2
    rough = np.clip(0.92 - 0.06 * strand + 0.04 * fuzz, 0.8, 0.98)
    return col, height, rough, 0.0, 7.0, True, "REPEAT", hex_rgb("#c8a271"), 0.3


def tex_handle_wood(seed=83):
    """弧形雪铲木柄专用（V=0 底端 -> V=1 柄顶）：顺纹白蜡/榉木 + 上端朱红漆环与奶白细线。
    局部映射 V 严格在 [0,1]，故沿 V 的漆环位置精确可控；U 向 1 次周期无缝环绕。
    """
    u, v = uv_grid()
    warp = pfbm(u, v, 4, 2, seed, 3) * 0.06
    grain = 0.5 + 0.5 * np.sin(2.0 * np.pi * (u * 34.0 + warp * 30.0 + 1.2 * pnoise(u, v, 8, 2, seed + 3)))
    long_streak = pnoise(u, v, 16, 3, seed + 8)
    val = np.clip(grain * 0.55 + long_streak * 0.45, 0, 1)

    wood_dark = hex_rgb("#a46e3d")
    wood_mid = hex_rgb("#c99258")
    wood_hi = hex_rgb("#ddb27b")
    col = mix_color(wood_dark, wood_mid, smoothstep01(val * 1.3))
    col = mix_color(col, wood_hi, smoothstep01((val - 0.65) * 2.5) * 0.6)

    rough = np.clip(0.52 + 0.12 * (1.0 - val), 0.45, 0.68)
    height = 0.5 * val

    # 朱红手涂漆环（微磨损斑点让木底隐约露出）与上方奶油细线
    red_mask = smoothstep01((v - 0.838) / 0.004) * (1.0 - smoothstep01((v - 0.878) / 0.004))
    line_mask = smoothstep01((v - 0.890) / 0.003) * (1.0 - smoothstep01((v - 0.899) / 0.003))
    wear = smoothstep01((pnoise(u, v, 48, 96, seed + 31) - 0.74) * 5.0) * 0.55
    red_col = mix_color(hex_rgb("#b62228"), hex_rgb("#dc363b"), pnoise(u, v, 24, 40, seed + 41))
    col = mix_color(col, red_col, red_mask * (1.0 - wear * 0.5))
    col = mix_color(col, hex_rgb("#f1dfba"), line_mask * 0.95)

    height = height + 0.18 * red_mask * (1.0 - 0.4 * wear) + 0.12 * line_mask
    rough = mix_color(rough[..., None], np.array([0.40, 0.40, 0.40]), red_mask * 0.9)[..., 0]
    rough = np.where(line_mask > 0.5, 0.44, rough)
    return col, height, rough, 0.0, 4.0, False, "EXTEND", hex_rgb("#c99258"), 0.42


def tex_scoop_steel(seed=97):
    """镀锌铲斗钢板：锌花云斑、推雪擦痕、边缘磨亮金属高光与杆套根部微暗色沉积。UV 映射 [0,1]。"""
    u, v = uv_grid()
    spangle = pfbm(u, v, 9, 9, seed, 3)
    cloud = pfbm(u, v, 4, 5, seed + 5, 3)
    base_a = hex_rgb("#9fb1c1")
    base_b = hex_rgb("#b9c8d5")
    dark_scuff = hex_rgb("#7c8d9c")
    col = mix_color(base_a, base_b, spangle)
    col = mix_color(col, hex_rgb("#aebfce"), cloud * 0.35)

    # 顺铲雪方向的细长擦痕（沿 U 拉长的高频条纹）
    scr = pnoise(u, v, 5, 180, seed + 17)
    scr_bright = smoothstep01((scr - 0.76) * 5.0)
    scr_dark = smoothstep01((0.22 - scr) * 5.0)
    col = mix_color(col, hex_rgb("#d7e1ea"), scr_bright * 0.55)
    col = mix_color(col, dark_scuff, scr_dark * 0.25)

    # 边缘亮刃磨损与靠杆套侧（v 接近 1）微暗使用痕
    edge_d = np.minimum(np.minimum(u, 1.0 - u), np.minimum(v * 0.85, 1.0 - v))
    edge_wear = 1.0 - smoothstep01(edge_d / 0.045)
    col = mix_color(col, hex_rgb("#dce6ef"), edge_wear * 0.55)
    grime = smoothstep01((v - 0.84) / 0.15) * (0.4 + 0.6 * cloud)
    col = mix_color(col, hex_rgb("#7d8b98"), grime * 0.35)

    height = 0.5 + 0.25 * (cloud - 0.5) + 0.08 * (scr - 0.5)
    rough = np.clip(0.46 + 0.12 * (spangle - 0.5) - 0.14 * edge_wear + 0.14 * grime - 0.08 * scr_bright, 0.26, 0.66)
    return col, height, rough, 0.84, 3.2, False, "EXTEND", hex_rgb("#a8b8c7"), 0.5


def tex_dark_iron(seed=113):
    """锻打暗铁（杆套、铆钉、铁箍）：锤纹微坑与磨亮铁灰棱线。"""
    u, v = uv_grid()
    hammer = pnoise(u, v, 26, 26, seed)
    wear = pnoise(u, v, 10, 10, seed + 6)
    fine = pnoise(u, v, 80, 80, seed + 12)
    dark = hex_rgb("#38424c")
    mid = hex_rgb("#55626e")
    bright = hex_rgb("#8595a3")
    col = mix_color(dark, mid, hammer * 0.8 + fine * 0.2)
    col = mix_color(col, bright, smoothstep01((wear - 0.62) * 3.0) * 0.65)

    height = hammer * 0.7 + fine * 0.3
    rough = np.clip(0.48 + 0.12 * hammer - 0.1 * wear, 0.34, 0.68)
    return col, height, rough, 0.78, 5.0, True, "REPEAT", hex_rgb("#4c5864"), 0.5


# =====================================================================
# 二、网格构建器（纯 Python 顶点/面/UV/材质/平滑与锐边，闭合岛法线自动朝外）
# =====================================================================

class MeshBuilder:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv_layer = self.bm.loops.layers.uv.new("UVMap")
        self.materials = []

    def slot(self, mat):
        if mat not in self.materials:
            self.materials.append(mat)
        return self.materials.index(mat)

    def v(self, p):
        return self.bm.verts.new((float(p[0]), float(p[1]), float(p[2])))

    def face(self, verts, uvs, mat, smooth=False):
        if len(verts) < 3:
            return None
        try:
            f = self.bm.faces.new(verts)
        except ValueError as exc:
            raise RuntimeError("重复或非法面: %s" % (verts,)) from exc
        f.material_index = self.slot(mat)
        f.smooth = smooth
        for loop, uv in zip(f.loops, uvs):
            loop[self.uv_layer].uv = (float(uv[0]), float(uv[1]))
        if not smooth:
            for e in f.edges:
                e.smooth = False
        return f

    def to_object(self, name):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.normal_update()
        # 包围盒底面中心归零（Blender Z 为底，导出后 Godot Y=0 且 X/Z 居中）
        xs = [v.co.x for v in self.bm.verts]
        ys = [v.co.y for v in self.bm.verts]
        zs = [v.co.z for v in self.bm.verts]
        shift = Vector((-0.5 * (min(xs) + max(xs)), -0.5 * (min(ys) + max(ys)), -min(zs)))
        for v in self.bm.verts:
            v.co += shift

        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.materials:
            mesh.materials.append(m)
        mesh.update()

        # 额外保证 sharp_edge 布尔属性与边平滑标记一致（Blender 4.1+ 法线体系）
        bm2 = bmesh.new()
        bm2.from_mesh(mesh)
        edge_smooth = {}
        for e in bm2.edges:
            key = tuple(sorted((e.verts[0].index, e.verts[1].index)))
            edge_smooth[key] = e.smooth
        bm2.free()
        if "sharp_edge" not in mesh.attributes:
            mesh.attributes.new("sharp_edge", "BOOLEAN", "EDGE")
        sharp_attr = mesh.attributes["sharp_edge"]
        for e in mesh.edges:
            key = tuple(sorted((e.vertices[0], e.vertices[1])))
            sharp_attr.data[e.index].value = not edge_smooth.get(key, False)

        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.location = (0.0, 0.0, 0.0)
        obj.rotation_euler = (0.0, 0.0, 0.0)
        obj.scale = (1.0, 1.0, 1.0)
        return obj


def _box_local_uvs(pts_local, n_local, long_axis, scale_u, scale_v, offset):
    la = {"x": 0, "y": 1, "z": 2}[long_axis]
    others = [i for i in (0, 1, 2) if i != la]
    if abs(n_local[la]) > 0.72:
        # 端头横截面
        return [(p[others[0]] / 0.16 + offset[0], p[others[1]] / 0.16 + offset[1]) for p in pts_local]
    across = others[0] if abs(n_local[others[0]]) < abs(n_local[others[1]]) else others[1]
    return [(p[across] / scale_u + offset[0], p[la] / scale_v + offset[1]) for p in pts_local]


def add_box(mb, center, size, rot=None, bevel=0.004, long_axis="z", mat=None,
            uv_scale=(0.34, 0.85), seed_off=0.0):
    """bevel_axis='long' 只倒长边轮廓（10 面 / 28 三角面），bevel=0 为普通方料（12 三角面）。"""
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    bm.normal_update()
    if bevel > 0.0:
        la_idx = {"x": 0, "y": 1, "z": 2}[long_axis]
        b = min(bevel, min(sx, sy, sz) * 0.30)
        # 只倒与长轴平行的 4 条轮廓长棱（端头木帽八角收口，三角面开销低）
        edges = [e for e in bm.edges if abs(e.verts[0].co[la_idx] - e.verts[1].co[la_idx]) > 0.5 * size[la_idx]]
        bmesh.ops.bevel(bm, geom=edges, offset=b, segments=1, affect="EDGES", profile=0.5, clamp_overlap=True)
    bm.normal_update()

    R = rot if rot is not None else Matrix.Identity(3)
    c = Vector(center)
    off = (seed_off * 0.173 % 0.8, seed_off * 0.319 % 0.8)
    # 记录 temp bm 的每个面局部坐标与法线
    face_data = []
    for f in bm.faces:
        pts = [v.co.copy() for v in f.verts]
        n = f.normal.copy()
        uvs = _box_local_uvs(pts, n, long_axis, uv_scale[0], uv_scale[1], off)
        face_data.append((pts, uvs))
    bm.free()

    for pts, uvs in face_data:
        wverts = [mb.v(R @ p + c) for p in pts]
        mb.face(wverts, uvs, mat, smooth=False)


def add_round_log(mb, cx, cy, cz, length, r_front, r_back, seed, mat_bark, mat_cut, sides=10):
    """沿 Y 轴的圆木（前切面在 -Y = glTF +Z）。切面 UV 映射完整年轮圆盘。"""
    rng = random.Random(seed)
    a1 = rng.uniform(0, 2 * math.pi)
    a2 = rng.uniform(0, 2 * math.pi)
    a3 = rng.uniform(0, 2 * math.pi)
    phase_rot = rng.uniform(0, 2 * math.pi)
    y_front = cy - length * 0.5
    y_back = cy + length * 0.5

    back_ring = []
    front_ring = []
    radii_front = []
    rmax = 0.0
    for i in range(sides):
        th = i * 2.0 * math.pi / sides
        k = 1.0 + 0.062 * math.sin(2 * th + a1) + 0.045 * math.cos(3 * th + a2) + 0.022 * math.sin(5 * th + a3)
        rf = r_front * k
        rb = r_back * k
        rmax = max(rmax, rf)
        radii_front.append((th, rf))
        back_ring.append(mb.v((cx + rb * math.cos(th), y_back, cz + rb * math.sin(th))))
        front_ring.append(mb.v((cx + rf * math.cos(th), y_front, cz + rf * math.sin(th))))

    for i in range(sides):
        j = (i + 1) % sides
        u0 = i / sides * 2.0
        u1 = (i + 1) / sides * 2.0
        v0 = 0.0
        v1 = length / 0.36
        # 圆柱侧面（绕周平滑、端面交界锐边由切面非 smooth 决定）
        mb.face([back_ring[i], back_ring[j], front_ring[j], front_ring[i]],
                [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], mat_bark, smooth=True)

    # 前切面年轮 UV（外径对应纹理半径约 0.452），逐根随机旋转花纹
    front_uvs = []
    back_uvs = []
    for i in range(sides):
        th, rf = radii_front[i]
        rr = 0.452 * (rf / rmax)
        a_uv = th + phase_rot
        front_uvs.append((0.5 + rr * math.cos(a_uv), 0.5 + rr * math.sin(a_uv)))
        th_b = th * -1.0 + phase_rot * 0.7  # 背面镜像视角保持向外
        back_uvs.append((0.5 + rr * math.cos(th_b), 0.5 + rr * math.sin(th_b)))
    mb.face(list(reversed(front_ring)), list(reversed(front_uvs)), mat_cut, smooth=False)
    mb.face(back_ring, back_uvs, mat_cut, smooth=False)


def add_tube(mb, points, closed, radius, sides, mat, v_scale=0.04, u_repeat=1.0,
             smooth=True, cap_ends=False, radius_profile=None):
    """沿路径扫掠圆截面管（平行传输标架防扭转），closed=True 时 UV 周期自动取整无缝。"""
    n = len(points)
    pts = [Vector(p) for p in points]
    tangents = []
    for i in range(n):
        if closed:
            t = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
        elif i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        tangents.append(t)

    # 初始法线参考
    ref = Vector((1, 0, 0)) if abs(tangents[0].x) < 0.85 else Vector((0, 1, 0))
    normal0 = (ref - tangents[0] * ref.dot(tangents[0])).normalized()
    normals = [normal0]
    for i in range(1, n):
        ni = normals[-1] - tangents[i] * normals[-1].dot(tangents[i])
        if ni.length < 1e-6:
            ni = tangents[i].orthogonal()
        normals.append(ni.normalized())

    rings = []
    arc = [0.0]
    for i in range(1, n):
        arc.append(arc[-1] + (pts[i] - pts[i - 1]).length)
    total_len = arc[-1] + ((pts[0] - pts[-1]).length if closed else 0.0)
    if closed and v_scale > 0:
        n_rep = max(1, int(round(total_len * v_scale)))
        v_vals = [a / max(total_len, 1e-6) * n_rep for a in arc]
    else:
        v_vals = [a * v_scale for a in arc]

    for i in range(n):
        b = tangents[i].cross(normals[i]).normalized()
        r = radius_profile[i] if radius_profile is not None else radius
        ring = []
        for k in range(sides):
            a = k * 2.0 * math.pi / sides
            pos = pts[i] + (math.cos(a) * normals[i] + math.sin(a) * b) * r
            ring.append(mb.v(pos))
        rings.append(ring)

    seg_count = n if closed else n - 1
    for i in range(seg_count):
        j = (i + 1) % n
        v0 = v_vals[i]
        v1 = v_vals[j] if j != 0 else (n_rep if (closed and v_scale > 0) else v0 + (pts[j] - pts[i]).length * v_scale)
        for k in range(sides):
            k2 = (k + 1) % sides
            u0 = k / sides * u_repeat
            u1 = (k + 1) / sides * u_repeat
            mb.face([rings[i][k], rings[j][k], rings[j][k2], rings[i][k2]],
                    [(u0, v0), (u0, v1), (u1, v1), (u1, v0)], mat, smooth=smooth)

    if not closed and cap_ends:
        mb.face(list(reversed(rings[0])), [(0.5, 0.4)] * sides, mat, smooth=False)
        mb.face(rings[-1], [(0.5, 0.4)] * sides, mat, smooth=False)


def add_rivet(mb, surface_pt, normal_dir, radius, height, mat):
    """5 面圆头铆钉：埋入式底座环 + 上收圆肩环 + 中心顶点小扇面（光滑圆顶）。"""
    nrm = Vector(normal_dir).normalized()
    ref = Vector((1, 0, 0)) if abs(nrm.x) < 0.85 else Vector((0, 1, 0))
    u_dir = (ref - nrm * ref.dot(nrm)).normalized()
    v_dir = nrm.cross(u_dir).normalized()
    base_p = Vector(surface_pt) - nrm * 0.0015
    ring0, ring1 = [], []
    sides = 5
    for k in range(sides):
        a = k * 2.0 * math.pi / sides
        d = math.cos(a) * u_dir + math.sin(a) * v_dir
        ring0.append(mb.v(base_p + d * radius))
        ring1.append(mb.v(base_p + nrm * (height * 0.68) + d * (radius * 0.68)))
    apex = mb.v(base_p + nrm * height)
    for k in range(sides):
        k2 = (k + 1) % sides
        u0 = k / sides
        u1 = (k + 1) / sides
        mb.face([ring0[k], ring0[k2], ring1[k2], ring1[k]], [(u0, 0.0), (u1, 0.0), (u1, 0.7), (u0, 0.7)], mat, smooth=True)
        mb.face([ring1[k], ring1[k2], apex], [(u0, 0.7), (u1, 0.7), (0.5 * (u0 + u1), 1.0)], mat, smooth=True)


# =====================================================================
# 三、道具 1：yard_woodrack（柴架 + 榫卯顶棚 + 积雪斜檐 + 年轮圆木与柴捆）
# =====================================================================

ROOF_SLOPE = 0.19
ROOF_Z0 = 0.985


def roof_deck_z(y):
    return ROOF_Z0 + ROOF_SLOPE * y


def slope_matrix():
    ang = math.atan(ROOF_SLOPE)
    return Matrix.Rotation(ang, 3, "X")


def build_woodrack(mats):
    mb = MeshBuilder()
    wood = mats["wood"]
    bark = mats["bark"]
    cut = mats["cut"]
    snow = mats["snow"]
    twine = mats["twine"]

    R_id = Matrix.Identity(3)
    R_roof = slope_matrix()

    # 1) 地面枕木（落雪地面 Z=0）与垫木横梁
    for idx, sy in enumerate((-0.165, 0.175)):
        add_box(mb, (0.0, sy, 0.026), (1.40, 0.078, 0.052), R_id, bevel=0.0,
                long_axis="x", mat=wood, uv_scale=(0.34, 0.9), seed_off=idx + 1)
    for idx, bx in enumerate((-0.50, 0.0, 0.50)):
        add_box(mb, (bx, 0.005, 0.070), (0.054, 0.45, 0.036), R_id, bevel=0.0,
                long_axis="y", mat=wood, uv_scale=(0.3, 0.8), seed_off=idx + 7)

    # 2) 四根立柱（插在枕木上，柱顶嵌入椽底）与侧横档、背横档
    beam_drop = 0.072 * math.sqrt(1.0 + ROOF_SLOPE * ROOF_SLOPE)
    for px in (-0.66, 0.66):
        for py in (-0.165, 0.175):
            top_z = roof_deck_z(py) - beam_drop + 0.004
            h = top_z - 0.048
            add_box(mb, (px, py, 0.048 + h * 0.5), (0.062, 0.062, h), R_id, bevel=0.005,
                    long_axis="z", mat=wood, uv_scale=(0.30, 0.78), seed_off=px * 10 + py * 7)

    for sx in (-0.66, 0.66):
        for rz in (0.255, 0.715):
            add_box(mb, (sx, 0.005, rz), (0.034, 0.286, 0.040), R_id, bevel=0.0,
                    long_axis="y", mat=wood, uv_scale=(0.26, 0.7), seed_off=rz * 5 + sx)
    for by in (0.345, 0.685):
        add_box(mb, (0.0, 0.216, by), (1.36, 0.018, 0.048), R_id, bevel=0.0,
                long_axis="x", mat=wood, uv_scale=(0.34, 0.8), seed_off=by * 9)

    # 3) 前后檐枋（出挑柱外、露明榫头）+ 斜椽 + 横向屋面板（板缝留阴）
    for idx, py in enumerate((-0.165, 0.175)):
        bz = roof_deck_z(py) - beam_drop - 0.028
        add_box(mb, (0.0, py, bz), (1.50, 0.052, 0.056), R_id, bevel=0.005,
                long_axis="x", mat=wood, uv_scale=(0.32, 0.8), seed_off=idx + 21)

        # 露明榫头上的深色木楔（垂直敲入榫头的楔块，强化榫卯辨识度）
        for sx in (-0.705, 0.705):
            add_box(mb, (sx, py - 0.028, bz + 0.004), (0.014, 0.016, 0.046), R_id, bevel=0.0,
                    long_axis="z", mat=wood, uv_scale=(0.2, 0.4), seed_off=sx * 3 + bz)

    # 榫卯特征由柱顶收口、出挑檐枋与露明木楔共同表达（省面数预算留给年轮与捆绳）

    # 4 根斜椽：上承屋面板，出檐挑出椽头
    rafter_h = 0.048
    rafter_len = 0.64
    slope_len_mid_y = -0.005
    for i, rx in enumerate((-0.66, -0.22, 0.22, 0.66)):
        top_pt = Vector((rx, slope_len_mid_y, roof_deck_z(slope_len_mid_y)))
        center = top_pt - (R_roof @ Vector((0, 0, 0.024 + rafter_h * 0.5)))
        add_box(mb, center, (0.048, rafter_len, rafter_h), R_roof, bevel=0.0,
                long_axis="y", mat=wood, uv_scale=(0.3, 0.8), seed_off=i + 31)

    # 5 块屋面板（沿 X 横向铺钉在斜椽上：板长 X=1.54m，板宽沿斜面合计 0.57m，7mm 板缝）
    deck_width = 1.54
    slope_len_deck = 0.57
    plank_gap = 0.007
    n_planks = 5
    plank_w = (slope_len_deck - (n_planks - 1) * plank_gap) / n_planks
    for i in range(n_planks):
        # 沿斜面局部坐标居中排布，再旋转回世界坡面
        along = (i - (n_planks - 1) * 0.5) * (plank_w + plank_gap)
        local_c = Vector((0.0, along, -0.012))
        wc = Vector((0.0, slope_len_mid_y, roof_deck_z(slope_len_mid_y))) + (R_roof @ local_c)
        add_box(mb, wc, (deck_width, plank_w, 0.024), R_roof, bevel=0.0,
                long_axis="x", mat=wood, uv_scale=(0.34, 0.6), seed_off=i + 51)

    # 4) 堆叠圆木（年轮面朝 +Z，前后错落不共面）+ 顶部两捆麻绳柴捆
    log_specs = []  # (cx, cz, length, r_front, r_back, seed)
    # 底层 6 根、二层 5 根、三层 6 根错缝堆叠
    layers = [
        (6, 0.182, -0.455, 0.171, 0.081),
        (5, 0.182, -0.364, 0.317, 0.079),
        (6, 0.182, -0.455, 0.462, 0.080),
    ]
    rng = random.Random(2026)
    seed_i = 100
    for row, (cnt, pitch, x0, z0, r_base) in enumerate(layers):
        for i in range(cnt):
            cx = x0 + i * pitch + rng.uniform(-0.005, 0.005)
            cz = z0 + rng.uniform(-0.004, 0.004)
            rf = r_base * rng.uniform(0.96, 1.05)
            rb = rf * rng.uniform(0.92, 0.99)
            length = rng.uniform(0.34, 0.375)
            cy = rng.uniform(0.0, 0.016)  # 端面前后自然错开 1-4cm
            add_round_log(mb, cx, cy, cz, length, rf, rb, seed_i, bark, cut, sides=10)
            seed_i += 1
            log_specs.append((cx, cz, rf))

    # 顶部两捆 3 木柴捆（每捆底二顶一成小三角，前后两道麻绳捆扎）
    bundle_specs = [(-0.273, 0.585), (0.273, 0.585)]
    for b_idx, (bx, bz) in enumerate(bundle_specs):
        rb = 0.055
        offsets = [(-0.049, 0.0), (0.049, 0.002), (0.0, 0.086)]
        centers_local = []
        for j, (dx, dz) in enumerate(offsets):
            cx = bx + dx + rng.uniform(-0.002, 0.002)
            cz = bz + dz
            rf = rb * rng.uniform(0.97, 1.04)
            cy = -0.004 + rng.uniform(-0.006, 0.006)
            length = rng.uniform(0.335, 0.36)
            add_round_log(mb, cx, cy, cz, length, rf, rb * 0.95, 500 + b_idx * 10 + j, bark, cut, sides=10)
            centers_local.append((cx - bx, cz - bz, rf))

        # 两道麻绳箍：沿三圆中心凸包的外法线转角做圆角等距偏移（直边相切、圆角相切，不切入圆木）
        avg_rr = sum(c[2] for c in centers_local) / len(centers_local)
        rc_off = avg_rr + 0.025  # 补偿 8 段圆角弦高后，绳内表面恰贴住树皮（0~4mm 微小间隙，不切入木头）
        pts_c_local = [Vector((c[0], c[1], 0.0)) for c in centers_local]
        c_mean = (pts_c_local[0] + pts_c_local[1] + pts_c_local[2]) / 3.0
        # 逆时针三点顺序：左下、右下、顶
        order = sorted(range(3), key=lambda idx: math.atan2(pts_c_local[idx].y - c_mean.y, pts_c_local[idx].x - c_mean.x))
        poly = [Vector((pts_c_local[i].x, pts_c_local[i].y)) for i in order]
        normals_out = []
        for i in range(3):
            d = poly[(i + 1) % 3] - poly[i]
            normals_out.append(Vector((d.y, -d.x)).normalized())
        arcs = []
        total_turn = 0.0
        for i in range(3):
            n_in = normals_out[i - 1]
            n_out = normals_out[i]
            a0 = math.atan2(n_in.y, n_in.x)
            a1 = math.atan2(n_out.y, n_out.x)
            while a1 <= a0:
                a1 += 2.0 * math.pi
            arcs.append((poly[i].x, poly[i].y, a0, a1))
            total_turn += (a1 - a0)
        cum_turn = [0.0]
        for a in arcs:
            cum_turn.append(cum_turn[-1] + (a[3] - a[2]) / total_turn)

        for hoop_y in (-0.088, 0.092):
            loop_pts = []
            for k in range(8):
                s = k / 8.0
                for ci in range(3):
                    if (cum_turn[ci] <= s < cum_turn[ci + 1]) or (ci == 2 and s <= 1.0):
                        f = (s - cum_turn[ci]) / max(cum_turn[ci + 1] - cum_turn[ci], 1e-6)
                        ax, az, a0, a1 = arcs[ci]
                        ang = a0 + (a1 - a0) * f
                        px = bx + c_mean.x + ax + math.cos(ang) * rc_off
                        pz = bz + c_mean.y + az + math.sin(ang) * rc_off
                        loop_pts.append((px, hoop_y, pz))
                        break
            add_tube(mb, loop_pts, closed=True, radius=0.0075, sides=4, mat=twine,
                     v_scale=1.0, u_repeat=1.0, smooth=True, cap_ends=False)

    # 5) 积雪斜檐：起伏雪被 + 前檐微垂雪唇 + 5 枚小冰凌
    nx, ny = 8, 4
    x_min, x_max = -0.792, 0.792
    y_front_snow, y_back_snow = -0.306, 0.292
    top_grid = []
    bot_grid = []
    for j in range(ny + 1):
        tj = j / ny
        y = y_front_snow + (y_back_snow - y_front_snow) * tj
        top_row, bot_row = [], []
        for i in range(nx + 1):
            ti = i / nx
            x = x_min + (x_max - x_min) * ti
            # 边缘柔肩衰减 + 多波叠加的蓬松积雪起伏
            edge_f = min(ti, 1.0 - ti) * 2.0
            shoulder = 0.62 + 0.38 * smoothstep01(edge_f * 2.6)
            wave = (0.060
                    + 0.015 * math.sin(5.2 * x + 0.7) * math.cos(4.1 * y - 0.4)
                    + 0.009 * math.sin(11.3 * x - 2.3 * y + 1.4)
                    + 0.006 * math.cos(7.4 * y + 3.0 * x))
            h = wave * shoulder
            zt = roof_deck_z(y) + h
            zb = roof_deck_z(y) - 0.002 - (0.012 if j == 0 else 0.0)  # 前檐下垂雪唇
            top_row.append(mb.v((x, y, zt)))
            bot_row.append(mb.v((x, y, zb)))
        top_grid.append(top_row)
        bot_grid.append(bot_row)

    for j in range(ny):
        for i in range(nx):
            x0 = x_min + (x_max - x_min) * (i / nx)
            x1 = x_min + (x_max - x_min) * ((i + 1) / nx)
            y0 = y_front_snow + (y_back_snow - y_front_snow) * (j / ny)
            y1 = y_front_snow + (y_back_snow - y_front_snow) * ((j + 1) / ny)
            mb.face([top_grid[j][i], top_grid[j][i + 1], top_grid[j + 1][i + 1], top_grid[j + 1][i]],
                    [(x0 / 0.55, y0 / 0.55), (x1 / 0.55, y0 / 0.55), (x1 / 0.55, y1 / 0.55), (x0 / 0.55, y1 / 0.55)],
                    snow, smooth=True)
            mb.face([bot_grid[j][i], bot_grid[j + 1][i], bot_grid[j + 1][i + 1], bot_grid[j][i + 1]],
                    [(0, 0), (0, 1), (1, 1), (1, 0)], snow, smooth=True)

    # 闭合四周裙边（前后裙边下垂包住屋面板檐口）
    perim_top, perim_bot = [], []
    for i in range(nx):
        perim_top.append(top_grid[0][i]); perim_bot.append(bot_grid[0][i])
    for j in range(ny):
        perim_top.append(top_grid[j][nx]); perim_bot.append(bot_grid[j][nx])
    for i in range(nx, 0, -1):
        perim_top.append(top_grid[ny][i]); perim_bot.append(bot_grid[ny][i])
    for j in range(ny, 0, -1):
        perim_top.append(top_grid[j][0]); perim_bot.append(bot_grid[j][0])
    pn = len(perim_top)
    for k in range(pn):
        k2 = (k + 1) % pn
        u0, u1 = k / pn * 4.0, (k + 1) / pn * 4.0
        mb.face([perim_bot[k], perim_bot[k2], perim_top[k2], perim_top[k]],
                [(u0, 0.0), (u1, 0.0), (u1, 0.35), (u0, 0.35)], snow, smooth=True)
    # 底面网格已在上方逐格闭合（埋入屋面板内 2mm），此处不再重复叠面

    # 冰凌：顶环埋在雪唇内，下尖微弯
    icicles = [(-0.56, 0.042, 0.011), (-0.29, 0.068, 0.012), (-0.04, 0.050, 0.010),
               (0.24, 0.082, 0.013), (0.58, 0.046, 0.010)]
    for ix, (cx, length, rad) in enumerate(icicles):
        y_ic = -0.298
        z_base = roof_deck_z(y_front_snow) - 0.002
        ring = []
        for k in range(5):
            a = k * 2.0 * math.pi / 5.0
            ring.append(mb.v((cx + rad * math.cos(a), y_ic + rad * math.sin(a), z_base + 0.018)))
        apex = mb.v((cx + 0.002 * (ix % 2 - 0.5), y_ic - 0.002, z_base - length))
        for k in range(5):
            k2 = (k + 1) % 5
            mb.face([ring[k], ring[k2], apex], [(k / 5.0, 0.0), ((k + 1) / 5.0, 0.0), (0.5, 1.0)], snow, smooth=True)
        mb.face(list(reversed(ring)), [(0.5, 0.5)] * 5, snow, smooth=False)

    return mb.to_object("yard_woodrack")


# =====================================================================
# 四、道具 2：yard_shovel（弧形木柄 + 铆钉金属铲斗 + 挂绳）
# =====================================================================

def bezier3(p0, p1, p2, p3, t):
    u = 1.0 - t
    return (p0 * (u ** 3) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t ** 3))


def handle_point(t):
    p0 = Vector((0.0, 0.078, 0.058))
    p1 = Vector((0.0, 0.032, 0.38))
    p2 = Vector((0.0, -0.056, 0.78))
    p3 = Vector((0.0, -0.050, 1.125))
    return bezier3(p0, p1, p2, p3, t)


def smooth_profile(t, keys):
    for i in range(len(keys) - 1):
        t0, v0 = keys[i]
        t1, v1 = keys[i + 1]
        if t <= t1:
            s = (t - t0) / max(t1 - t0, 1e-6)
            s = s * s * (3.0 - 2.0 * s)
            return v0 + (v1 - v0) * s
    return keys[-1][1]


HANDLE_R_KEYS = [
    (0.0, 0.0175), (0.20, 0.0165), (0.55, 0.0168), (0.80, 0.0182),
    (0.90, 0.0152), (0.945, 0.0170), (0.978, 0.0255), (1.0, 0.0175),
]


def handle_radius(t):
    return smooth_profile(t, HANDLE_R_KEYS)


def handle_frame(t):
    eps = 0.002
    ta = max(0.0, t - eps)
    tb = min(1.0, t + eps)
    tangent = (handle_point(tb) - handle_point(ta)).normalized()
    # 木柄截面在 XZ 平面弯曲，保持横轴严格为世界 X，纵轴在切平面内
    x_axis = Vector((1.0, 0.0, 0.0))
    y_axis = tangent.cross(x_axis).normalized()  # 约朝 -Y 或 +Y
    return tangent, x_axis, y_axis


def build_shovel(mats):
    mb = MeshBuilder()
    hwood = mats["hwood"]
    steel = mats["steel"]
    iron = mats["iron"]
    twine = mats["twine"]

    # 1) 弧形木柄一体扫掠（含顶部车削圆头柄帽），V 严格映射 0..1 供漆环对位
    ring_ts = [0.0, 0.07, 0.20, 0.38, 0.58, 0.78, 0.90, 0.945, 0.978, 1.0]
    sides = 10
    rings = []
    arc_v = [0.0]
    pts_c = [handle_point(t) for t in ring_ts]
    for i in range(1, len(ring_ts)):
        # 以真实弧长近似累加（细分插值精确弧长比例）
        steps = 12
        acc = 0.0
        prev = handle_point(ring_ts[i - 1])
        for s in range(1, steps + 1):
            tt = ring_ts[i - 1] + (ring_ts[i] - ring_ts[i - 1]) * (s / steps)
            cur = handle_point(tt)
            acc += (cur - prev).length
            prev = cur
        arc_v.append(arc_v[-1] + acc)
    total_arc = arc_v[-1]

    for i, t in enumerate(ring_ts):
        tangent, x_axis, y_axis = handle_frame(t)
        r = handle_radius(t)
        ring = []
        for k in range(sides):
            a = k * 2.0 * math.pi / sides
            pos = pts_c[i] + (math.cos(a) * x_axis + math.sin(a) * y_axis) * r
            ring.append(mb.v(pos))
        rings.append(ring)

    for i in range(len(ring_ts) - 1):
        v0 = arc_v[i] / total_arc
        v1 = arc_v[i + 1] / total_arc
        for k in range(sides):
            k2 = (k + 1) % sides
            u0, u1 = k / sides, (k + 1) / sides
            mb.face([rings[i][k], rings[i + 1][k], rings[i + 1][k2], rings[i][k2]],
                    [(u0, v0), (u0, v1), (u1, v1), (u1, v0)], hwood, smooth=True)
    mb.face(list(reversed(rings[0])), [(0.5, 0.03)] * sides, hwood, smooth=False)
    # 顶帽圆盘用顶部木纹位置
    top_uvs = []
    for k in range(sides):
        a = k * 2.0 * math.pi / sides
        top_uvs.append((0.5 + 0.06 * math.cos(a), 0.995))
    mb.face(rings[-1], top_uvs, hwood, smooth=False)

    # 2) 金属铲斗（U 形横弧 + 纵向弯升，双层壳体闭合，底面贴地 y=0）
    nu, nt = 8, 5
    y_front, y_back = -0.212, 0.108

    def pan_point(u_norm, t, is_bottom):
        y = y_front + (y_back - y_front) * t
        w = 0.158 + 0.013 * math.sin(math.pi * t * 0.85) - 0.012 * t
        # 前缘两角圆润收口
        corner = max(0.0, (0.14 - t) / 0.14)
        w *= (1.0 - 0.07 * corner * corner)
        x = u_norm * w
        base_z = 0.0115 + 0.030 * t + 0.078 * (t ** 2.7)
        curl = 0.041 * (1.0 - 0.22 * t)
        z = base_z + curl * (u_norm * u_norm)
        thick = 0.0042 if t > 0.02 else 0.0026
        if is_bottom:
            z -= thick
        return Vector((x, y, z))

    top_g, bot_g = [], []
    for j in range(nt + 1):
        t = j / nt
        tr, br = [], []
        for i in range(nu + 1):
            u_norm = -1.0 + 2.0 * (i / nu)
            tr.append(mb.v(pan_point(u_norm, t, False)))
            br.append(mb.v(pan_point(u_norm, t, True)))
        top_g.append(tr)
        bot_g.append(br)

    for j in range(nt):
        t0, t1 = j / nt, (j + 1) / nt
        for i in range(nu):
            u0, u1 = 0.06 + 0.88 * (i / nu), 0.06 + 0.88 * ((i + 1) / nu)
            mb.face([top_g[j][i], top_g[j][i + 1], top_g[j + 1][i + 1], top_g[j + 1][i]],
                    [(u0, t0), (u1, t0), (u1, t1), (u0, t1)], steel, smooth=True)
            mb.face([bot_g[j][i], bot_g[j + 1][i], bot_g[j + 1][i + 1], bot_g[j][i + 1]],
                    [(u0, t0), (u0, t1), (u1, t1), (u1, t0)], steel, smooth=True)

    # 铲斗壳体周边厚度侧壁（铁边锐边）
    rim_pairs = []
    for i in range(nu):
        rim_pairs.append((bot_g[0][i], bot_g[0][i + 1], top_g[0][i + 1], top_g[0][i]))
        rim_pairs.append((bot_g[nt][i + 1], bot_g[nt][i], top_g[nt][i], top_g[nt][i + 1]))
    for j in range(nt):
        rim_pairs.append((bot_g[j + 1][0], bot_g[j][0], top_g[j][0], top_g[j + 1][0]))
        rim_pairs.append((bot_g[j][nu], bot_g[j + 1][nu], top_g[j + 1][nu], top_g[j][nu]))
    for a, b, c, d in rim_pairs:
        mb.face([a, b, c, d], [(0, 0), (1, 0), (1, 0.08), (0, 0.08)], iron, smooth=False)

    # 前缘耐磨亮钢包刃（弧形钢条沿前唇曲线贴合，刃底最低点即雪地面）
    wear_pts = []
    for k in range(7):
        u_norm = -0.98 + 1.96 * (k / 6.0)
        p = pan_point(u_norm, 0.0, False)
        wear_pts.append(Vector((p.x, p.y - 0.003, p.z - 0.0015)))
    # 用沿路径管做扁平钢刃：sides=4 旋转使宽面贴刃口
    add_flat_bar(mb, wear_pts, half_w=0.0065, half_h=0.0038, mat=steel, width_axis=Vector((0, 1, 0)))

    # 3) 杆套铁箍（空心套筒包住木柄下端，底端外撇、顶口翻边）与木柄颈部麻绳缠圈
    outer_t = [0.012, 0.085, 0.175]
    outer_r = [0.0255, 0.0225, 0.0242]
    inner_r = 0.0160
    out_rings, in_top_ring = [], []
    for t, ro in zip(outer_t, outer_r):
        _, xa, ya = handle_frame(t)
        c = handle_point(t)
        oring, iring = [], []
        for k in range(10):
            a = k * 2.0 * math.pi / 10.0
            d = math.cos(a) * xa + math.sin(a) * ya
            oring.append(mb.v(c + d * ro))
            iring.append(mb.v(c + d * inner_r))
        out_rings.append(oring)
        in_top_ring = iring  # 仅顶口内圈参与翻边环面

    for i in range(len(out_rings) - 1):
        for k in range(10):
            k2 = (k + 1) % 10
            u0, u1 = k / 10.0, (k + 1) / 10.0
            mb.face([out_rings[i][k], out_rings[i + 1][k], out_rings[i + 1][k2], out_rings[i][k2]],
                    [(u0, i * 0.5), (u0, (i + 1) * 0.5), (u1, (i + 1) * 0.5), (u1, i * 0.5)], iron, smooth=True)
    for k in range(10):
        k2 = (k + 1) % 10
        # 顶口铁环翻边与底口闭合（内壁自然插入木柄，不镂空穿帮）
        mb.face([out_rings[-1][k], in_top_ring[k], in_top_ring[k2], out_rings[-1][k2]],
                [(k / 10.0, 0.9), (k / 10.0, 1.0), ((k + 1) / 10.0, 1.0), ((k + 1) / 10.0, 0.9)], iron, smooth=False)
    mb.face(list(reversed(out_rings[0])), [(0.5, 0.5)] * 10, iron, smooth=False)

    # 杆套表面 4 颗侧铆钉（朝向铲斗内外可见两侧）
    for t in (0.048, 0.125):
        _, xa, _ = handle_frame(t)
        c = handle_point(t)
        r_here = 0.0238 if t > 0.1 else 0.0248
        for sgn in (-1.0, 1.0):
            pos = c + xa * (sgn * r_here * 0.92)
            add_rivet(mb, pos, xa * sgn, 0.0075, 0.0055, iron)

    # 铲斗背面/内侧根部 4 颗固定铆钉（沿 t=0.84 排列，前视清晰可读）
    for u_norm in (-0.62, -0.21, 0.21, 0.62):
        p = pan_point(u_norm, 0.83, False)
        # 铲面局部法线（近似朝上略朝前）
        n_local = Vector((0.0, -0.22, 1.0)).normalized()
        add_rivet(mb, p, n_local, 0.0085, 0.0058, iron)

    # 杆套底端横向加强铁箍片（横跨铲面后部的 U 形护板，增强金属结构感）
    strap_pts = []
    for k in range(6):
        u_norm = -0.76 + 1.52 * (k / 5.0)
        p = pan_point(u_norm, 0.75, False)
        strap_pts.append(Vector((p.x, p.y, p.z + 0.0028)))
    add_flat_bar(mb, strap_pts, half_w=0.009, half_h=0.0032, mat=iron, width_axis=Vector((0, 1, 0)))

    # 4) 挂绳：柄颈麻绳缠圈 + 垂落侧面的闭合水滴形绳套 + 绳结与小绳尾
    t_collar = 0.905
    c_col, _, _ = handle_frame(t_collar)
    center_col = handle_point(t_collar)
    collar_rings = []
    for dt in (-0.008, 0.008):
        _, xa, ya = handle_frame(t_collar + dt)
        ring = []
        rr = handle_radius(t_collar) + 0.0036
        for k in range(10):
            a = k * 2.0 * math.pi / 10.0
            ring.append(mb.v(handle_point(t_collar + dt) + (math.cos(a) * xa + math.sin(a) * ya) * rr))
        collar_rings.append(ring)
    for k in range(10):
        k2 = (k + 1) % 10
        u0, u1 = k / 10.0, (k + 1) / 10.0
        mb.face([collar_rings[0][k], collar_rings[1][k], collar_rings[1][k2], collar_rings[0][k2]],
                [(u0, 0.0), (u0, 0.45), (u1, 0.45), (u1, 0.0)], twine, smooth=True)

    # 挂绳闭合水滴环（悬在柄右侧 +X，前视与侧视均有清晰轮廓）
    z_knot = center_col.z - 0.022
    ctrl_loop = [
        Vector((0.022, center_col.y - 0.006, z_knot)),
        Vector((0.060, center_col.y - 0.004, z_knot - 0.012)),
        Vector((0.086, center_col.y + 0.004, z_knot - 0.058)),
        Vector((0.080, center_col.y + 0.010, z_knot - 0.118)),
        Vector((0.050, center_col.y + 0.004, z_knot - 0.132)),
        Vector((0.028, center_col.y - 0.008, z_knot - 0.096)),
        Vector((0.022, center_col.y - 0.012, z_knot - 0.042)),
    ]
    loop_pts = catmull_rom_closed(ctrl_loop, samples_per_seg=2)  # 7*2 = 14 点
    add_tube(mb, loop_pts, closed=True, radius=0.0044, sides=4, mat=twine,
             v_scale=1.0, u_repeat=1.0, smooth=True)

    # 绳结（10 面短桶形珠结）
    knot_c = Vector((0.030, center_col.y - 0.008, z_knot - 0.004))
    knot_pts = [knot_c + Vector((0, 0, dz)) for dz in (-0.010, 0.0, 0.010)]
    add_tube(mb, knot_pts, closed=False, radius=0.0085, sides=8, mat=twine,
             v_scale=18.0, u_repeat=1.0, smooth=True, cap_ends=True,
             radius_profile=[0.0062, 0.0088, 0.0062])

    # 两条短短垂穗绳尾
    tail1 = [knot_c + Vector((0.003, -0.002, -0.008)), knot_c + Vector((0.010, -0.006, -0.030))]
    tail2 = [knot_c + Vector((-0.002, 0.002, -0.008)), knot_c + Vector((-0.006, -0.003, -0.026))]
    add_tube(mb, tail1, closed=False, radius=0.0034, sides=4, mat=twine, v_scale=20.0, cap_ends=True)
    add_tube(mb, tail2, closed=False, radius=0.0032, sides=4, mat=twine, v_scale=20.0, cap_ends=True)

    return mb.to_object("yard_shovel")


def catmull_rom_closed(ctrl, samples_per_seg=2):
    out = []
    n = len(ctrl)
    for i in range(n):
        p0 = ctrl[(i - 1) % n]
        p1 = ctrl[i]
        p2 = ctrl[(i + 1) % n]
        p3 = ctrl[(i + 2) % n]
        for s in range(samples_per_seg):
            t = s / samples_per_seg
            t2 = t * t
            t3 = t2 * t
            p = 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                       + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
            out.append(p)
    return out


def add_flat_bar(mb, points, half_w, half_h, mat, width_axis=Vector((0, 1, 0))):
    """沿折线路径生成矩形截面金属扁条（圆角倒棱由两端小斜切表现，低成本高轮廓）。"""
    n = len(points)
    w = Vector(width_axis).normalized()
    rings = []
    for i in range(n):
        t = (points[min(i + 1, n - 1)] - points[max(i - 1, 0)]).normalized()
        w_i = (w - t * w.dot(t)).normalized()
        h_i = t.cross(w_i).normalized()
        p = Vector(points[i])
        ring = [
            mb.v(p - w_i * half_w - h_i * half_h),
            mb.v(p + w_i * half_w - h_i * half_h),
            mb.v(p + w_i * half_w + h_i * half_h),
            mb.v(p - w_i * half_w + h_i * half_h),
        ]
        rings.append(ring)
    for i in range(n - 1):
        u0 = i / (n - 1)
        u1 = (i + 1) / (n - 1)
        for k in range(4):
            k2 = (k + 1) % 4
            mb.face([rings[i][k], rings[i + 1][k], rings[i + 1][k2], rings[i][k2]],
                    [(u0, k * 0.2), (u1, k * 0.2), (u1, k * 0.2 + 0.15), (u0, k * 0.2 + 0.15)], mat, smooth=False)
    mb.face(list(reversed(rings[0])), [(0, 0), (1, 0), (1, 1), (0, 1)], mat, smooth=False)
    mb.face(rings[-1], [(0, 0), (1, 0), (1, 1), (0, 1)], mat, smooth=False)


# =====================================================================
# 五、主流程：清场 -> 贴图 -> 建模 -> 归位导出 -> 面数与坐标自检
# =====================================================================

def reset_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for item in list(col):
            try:
                col.remove(item)
            except Exception:
                pass


def export_prop(obj, filename, max_tris):
    scene = bpy.context.scene
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    scene.view_layers[0].objects.active = obj

    mesh = obj.data
    mesh.calc_loop_triangles()
    tri_count = len(mesh.loop_triangles)
    poly_count = len(mesh.polygons)
    print("[BUILD] %s: Blender polys=%d, exported tris=%d, materials=%d (budget %d tris)"
          % (obj.name, poly_count, tri_count, len(mesh.materials), max_tris))
    if tri_count > max_tris:
        raise RuntimeError("%s 三角面 %d 超出上限 %d" % (obj.name, tri_count, max_tris))
    if poly_count > max_tris:
        raise RuntimeError("%s 多边形面 %d 超出上限 %d" % (obj.name, poly_count, max_tris))

    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    size_blender = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    print("[BUILD] %s Blender size (X,Y_depth,Z_up) = (%.4f, %.4f, %.4f) m; base min_z=%.5f center=(%.4f,%.4f)"
          % (obj.name, size_blender[0], size_blender[1], size_blender[2], min(zs),
             0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys))))

    out_path = os.path.join(OUT_DIR, filename)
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
    print("[BUILD] Exported: %s (%.2f MB)" % (out_path, os.path.getsize(out_path) / (1024.0 * 1024.0)))


def main():
    t0 = time.time()
    reset_scene()
    os.makedirs(OUT_DIR, exist_ok=True)

    print("[TEX] Synthesizing procedural 512px PBR texture sets...")
    yard_mats = {
        "wood": build_pbr_material("YardWood", *tex_yard_wood()),
        "bark": build_pbr_material("LogBark", *tex_log_bark()),
        "cut": build_pbr_material("LogEnd", *tex_log_end()),
        "snow": build_pbr_material("SnowPBR", *tex_snow()),
        "twine": build_pbr_material("Twine", *tex_twine(seed=67)),
    }
    woodrack = build_woodrack(yard_mats)
    export_prop(woodrack, "yard_woodrack.glb", 1800)

    # 雪铲独立一套材质名，避免跨 GLB 贴图引用混乱
    shovel_mats = {
        "hwood": build_pbr_material("HandleWood", *tex_handle_wood()),
        "steel": build_pbr_material("ScoopSteel", *tex_scoop_steel()),
        "iron": build_pbr_material("DarkIron", *tex_dark_iron()),
        "twine": build_pbr_material("ShovelTwine", *tex_twine(seed=131)),
    }
    shovel = build_shovel(shovel_mats)
    export_prop(shovel, "yard_shovel.glb", 900)
    print("[BUILD] All yard props done in %.1fs" % (time.time() - t0))


if __name__ == "__main__":
    main()
