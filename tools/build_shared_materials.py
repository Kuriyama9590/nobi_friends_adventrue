#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成圣诞小镇 0.5.0 基础美术资产（纯后台，不打开任何窗口）。

产出：
1. 7 类通用无缝风格化 PBR 贴图（Albedo / Normal / Roughness，512x512 PNG）
   -> game/art/textures/<material>_{albedo,normal,roughness}.png
2. 材质与贴图参数登记 -> game/art/materials/palette.json
3. 84 款全衣橱标准清单 -> game/art/outfits/catalog.json
   （第1批 12 款 + 第2批 62 款 + 日常冬装 5 款 + 圣诞装 5 款；FAMILY[22] 开场薄毛衫不计入 84）

依赖：Python 3.10+、numpy、Pillow（无需 Blender 或 Godot 窗口）。
运行：python -X utf8 tools/build_shared_materials.py
"""

from __future__ import annotations

import csv
import json
import re
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
TEX_DIR = ROOT / "game" / "art" / "textures"
MATERIAL_PALETTE_PATH = ROOT / "game" / "art" / "materials" / "palette.json"
OUTFIT_CATALOG_PATH = ROOT / "game" / "art" / "outfits" / "catalog.json"

TEX_SIZE = 512
NORMAL_STRENGTH_PX = 3.0

HEROES = ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
HERO_INDEX = {h: i for i, h in enumerate(HEROES)}
RABBIT_HEROES = {"Nobi", "Bobo", "Bibi"}
HERO_BODY_FAMILY = {
    "Nobi": "rabbit",
    "Bobo": "rabbit",
    "Bibi": "rabbit",
    "Banban": "cat",
    "Yesbi": "carrot",
}

# wardrobe.gd PLACE：1=Coat(body), 2=Hat(head/-X), 3=Scarf(body), 4=Bottom(body), 5=HatRight(head/+X)
SLOT_META = {
    1: ("body", "Coat", "衣身/主体"),
    2: ("head_left", "Hat", "左帽位（画面左侧 -X）/头饰"),
    3: ("neck_waist", "Scarf", "围巾/颈饰/斜挎配件"),
    4: ("bottom", "Bottom", "下装/裙摆"),
    5: ("head_right", "HatRight", "右帽位（画面右侧 +X）/头饰"),
}


def hex_color(rgb: np.ndarray) -> str:
    vals = np.clip(np.round(rgb), 0, 255).astype(int)
    return "#{:02X}{:02X}{:02X}".format(int(vals[0]), int(vals[1]), int(vals[2]))


def rgb(hex_str: str) -> np.ndarray:
    h = hex_str.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float64)


def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------------------
# 周期噪声与贴图工具（FFT 频域合成天然满足 512x512 周期边界，无横向/纵向接缝）
# ---------------------------------------------------------------------------

def tile_noise(h: int, w: int, freq_x: float, freq_y: float, rng: np.random.Generator) -> np.ndarray:
    """带通高斯谱周期随机场，freq_x/freq_y 为特征周期对应的周期数（频率中心）。"""
    white = rng.standard_normal((h, w))
    fy = np.fft.fftfreq(h) * h
    fx = np.fft.fftfreq(w) * w
    FX, FY = np.meshgrid(fx, fy)
    # 径向谱包络：以 0 为中心低通，带宽由 freq_x/freq_y 控制（越大越细碎）
    sigma_x = max(freq_x, 0.6)
    sigma_y = max(freq_y, 0.6)
    spec = np.exp(-2.0 * (FX / sigma_x) ** 2 - 2.0 * (FY / sigma_y) ** 2)
    spec[0, 0] = 0.0
    field = np.fft.ifft2(np.fft.fft2(white) * spec).real
    std = field.std()
    if std > 1e-9:
        field /= std
    return field


def fbm(h: int, w: int, base_freq: float, octaves: int, rng: np.random.Generator,
        aniso_x: float = 1.0, aniso_y: float = 1.0, persistence: float = 0.5) -> np.ndarray:
    total = np.zeros((h, w), dtype=np.float64)
    amp = 1.0
    norm = 0.0
    freq = base_freq
    for _ in range(octaves):
        total += amp * tile_noise(h, w, freq * aniso_x, freq * aniso_y, rng)
        norm += amp
        amp *= persistence
        freq *= 2.0
    total /= norm
    return total


def height_to_normal(height: np.ndarray, strength: float = NORMAL_STRENGTH_PX) -> np.ndarray:
    """OpenGL 切线空间法线（+Y 向上，对应 Godot 默认 normal map）。"""
    dh_dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dh_dy_img = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    nx = -dh_dx * strength
    ny = -dh_dy_img * strength
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx * inv_len, ny * inv_len, nz * inv_len
    packed = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], axis=-1)
    return (np.clip(packed, 0.0, 1.0) * 255.0).round().astype(np.uint8)


def save_rgb(path: Path, arr_float_or_u8: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if arr_float_or_u8.dtype == np.uint8:
        arr = arr_float_or_u8
    else:
        arr = np.clip(arr_float_or_u8.round(), 0, 255).astype(np.uint8)
    Image.fromarray(arr, mode="RGB").save(path, format="PNG", optimize=False)


def wrap_dist(a: np.ndarray, center: float, period: float) -> np.ndarray:
    return (a - center + period * 0.5) % period - period * 0.5


# ---------------------------------------------------------------------------
# 7 类材质生成器
# ---------------------------------------------------------------------------

def gen_warm_wood(size: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, dict]:
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    n_boards = 8
    bw = size / n_boards
    board_pos = x / bw
    bi = np.floor(board_pos).astype(int) % n_boards
    u = board_pos - np.floor(board_pos)  # 0..1 within plank
    dist_seam_px = np.minimum(u, 1.0 - u) * bw

    grain_macro = fbm(size, size, base_freq=5, octaves=4, rng=rng, aniso_x=2.6, aniso_y=0.35)
    grain_fine = fbm(size, size, base_freq=16, octaves=3, rng=rng, aniso_x=4.0, aniso_y=0.3)
    plank_tone = rng.uniform(-0.09, 0.09, n_boards)[bi]

    # 木纹年轮线：u*周期数 + 周期扰动，保证左右无缝
    ring_phase = u * 14.0 + grain_macro * 1.15 + (bi % 3) * 0.37
    rings = 0.5 + 0.5 * np.sin(2.0 * np.pi * ring_phase)
    rings = rings ** 1.6

    # 木节（包裹坐标，跨边界无缝）
    knot_mask = np.zeros((size, size), dtype=np.float64)
    knot_ring = np.zeros((size, size), dtype=np.float64)
    for _ in range(7):
        cx = rng.uniform(20, size - 20)
        cy = rng.uniform(0, size)
        dx = wrap_dist(x, cx, size) / rng.uniform(9, 15)
        dy = wrap_dist(y, cy, size) / rng.uniform(20, 34)
        # 让木节靠近板心，避开板缝
        r2 = dx * dx + dy * dy
        km = np.exp(-r2 * 1.8)
        kr = np.exp(-r2 * 0.35) * (0.5 + 0.5 * np.cos(np.sqrt(r2) * 5.0))
        knot_mask = np.maximum(knot_mask, km)
        knot_ring = np.maximum(knot_ring, kr)

    bevel = smoothstep(0.0, 4.2, dist_seam_px)
    grain_val = np.clip(0.55 + 0.20 * grain_macro + 0.14 * grain_fine + 0.16 * rings + plank_tone, 0, 1)
    base_dark = rgb("#8C552F")
    base_mid = rgb("#B97843")
    base_light = rgb("#D69B60")
    col = np.where(
        (grain_val < 0.5)[..., None],
        base_dark + (base_mid - base_dark) * (grain_val * 2.0)[..., None],
        base_mid + (base_light - base_mid) * ((grain_val - 0.5) * 2.0)[..., None],
    )
    col *= (1.0 - 0.22 * knot_ring[..., None])
    col = col * (1.0 - 0.38 * knot_mask[..., None]) + rgb("#5A331C") * (0.38 * knot_mask[..., None])
    seam_dark = 1.0 - bevel
    col = col * (1.0 - 0.62 * seam_dark[..., None]) + rgb("#4B2B17") * (0.62 * seam_dark[..., None])

    height = (
        0.55 * bevel
        + 0.16 * rings
        + 0.20 * grain_fine
        + 0.08 * grain_macro
        - 0.35 * knot_mask
    )
    rough = np.clip(0.66 + 0.06 * grain_fine + 0.05 * rings + 0.22 * seam_dark - 0.04 * bevel, 0.45, 0.95)
    info = {
        "plank_count_per_tile": n_boards,
        "grain_direction": "vertical",
    }
    return col, height_to_normal(height), rough, info


def gen_plaster_wall(size: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, dict]:
    rng = np.random.default_rng(seed)
    mottle = fbm(size, size, base_freq=3.2, octaves=5, rng=rng, persistence=0.55)
    brush = fbm(size, size, base_freq=7.0, octaves=4, rng=rng, aniso_x=1.4, aniso_y=2.4)
    trowel = tile_noise(size, size, 9.0, 6.0, rng)
    grit = tile_noise(size, size, 48.0, 48.0, rng)

    t = np.clip(0.5 + 0.22 * mottle + 0.10 * brush, 0, 1)
    c_ochre = rgb("#DFCBA7")
    c_cream = rgb("#EFE3CC")
    c_chalk = rgb("#FAF3E5")
    col = np.where(
        (t < 0.5)[..., None],
        c_ochre + (c_cream - c_ochre) * (t * 2.0)[..., None],
        c_cream + (c_chalk - c_cream) * ((t - 0.5) * 2.0)[..., None],
    )
    # 手绘抹子浅痕与细小砂粒
    col *= (1.0 + (0.018 * brush + 0.012 * grit)[..., None])

    height = 0.55 * mottle + 0.30 * trowel + 0.16 * brush + 0.05 * grit
    rough = np.clip(0.88 + 0.05 * brush + 0.03 * grit, 0.75, 0.98)
    return col, height_to_normal(height, strength=2.2), rough, {"surface_style": "hand_troweled_matte"}


def gen_cobble_stone(size: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, dict]:
    rng = np.random.default_rng(seed)
    rows, cols = 8, 8
    cell_w = size / cols
    cell_h = size / rows
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)

    # 交错排布：奇数行偏移半块，8 行为偶数保证上下周期一致
    row_idx = np.floor(y / cell_h).astype(int)
    shift = np.where(row_idx % 2 == 1, 0.5, 0.0)
    gx = x / cell_w - shift
    gy = y / cell_h
    ci = np.floor(gx).astype(int)
    ri = np.floor(gy).astype(int)
    stone_colors_hex = ["#8F97A3", "#A2A8B0", "#7C8592", "#AAA69C", "#969DA8", "#878E99"]
    stone_colors = np.array([rgb(c) for c in stone_colors_hex])

    # 3x3 包裹邻域圆角石 SDF，保证跨边界石块形状与抖动完全周期
    best_sdf = np.full((size, size), 1e6, dtype=np.float64)
    best_stone_id = np.zeros((size, size), dtype=np.int32)
    best_dome = np.zeros((size, size), dtype=np.float64)

    for dr in (-1, 0, 1):
        for dc in (-1, 0, 1):
            wr = (ri + dr) % rows
            wc = (ci + dc) % cols
            # 由包裹后的行列号生成确定性随机参数（用哈希避免周期断点）
            hval = (wr * 73856093) ^ (wc * 19349663) ^ (seed & 0xFFFF)
            h1 = ((hval & 0xFF) / 255.0 - 0.5)
            h2 = (((hval >> 8) & 0xFF) / 255.0 - 0.5)
            h3 = (((hval >> 16) & 0xFF) / 255.0)
            # 当前像素相对邻格中心的局部坐标（格心抖动由包裹后的行列哈希决定，跨边界一致）
            px = (gx - (ci + dc + 0.5) - (h1 * 0.12)) * cell_w
            py = (gy - (ri + dr + 0.5) - (h2 * 0.12)) * cell_h
            hx = cell_w * 0.44 * (0.94 + 0.10 * h3)
            hy = cell_h * 0.42 * (0.94 + 0.10 * (1.0 - h3))
            radius = 11.0
            qx = np.abs(px) - (hx - radius)
            qy = np.abs(py) - (hy - radius)
            sdf = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - radius
            inside_dome = np.sqrt(np.clip(1.0 - np.clip(-sdf / 26.0, 0, 1) ** 2, 0, 1))
            take = sdf < best_sdf
            best_sdf = np.where(take, sdf, best_sdf)
            best_stone_id = np.where(take, wc + wr * cols, best_stone_id)
            best_dome = np.where(take, inside_dome, best_dome)

    stone_mask = smoothstep(1.2, -1.2, best_sdf)
    micro = fbm(size, size, base_freq=14, octaves=4, rng=rng)
    stone_var = fbm(size, size, base_freq=4, octaves=2, rng=rng)
    # 每块石头固定明度差（基于 best_stone_id 的周期哈希）
    stone_tone = (((best_stone_id * 37 + 11) % 101) / 100.0 - 0.5) * 0.18

    cidx = np.floor(stone_var * 2.4 + best_stone_id % 6).astype(int) % len(stone_colors)
    stone_col = stone_colors[cidx]
    edge_ao = np.clip(best_dome, 0.25, 1.0)
    stone_col = stone_col * (0.72 + 0.28 * edge_ao[..., None]) * (1.0 + stone_tone[..., None])
    stone_col *= (1.0 + 0.06 * micro[..., None])

    mortar_col = np.broadcast_to(rgb("#5B626E"), (size, size, 3)).copy()
    mortar_col *= (1.0 + 0.08 * micro[..., None])

    # 石缝冬日薄雪/霜：沟缝积聚 + 局部成片霜斑，周期噪声天然无缝
    frost_clump = fbm(size, size, base_freq=5.0, octaves=3, rng=rng)
    mortar_snow = (1.0 - stone_mask) * smoothstep(-0.35, 0.75, frost_clump)
    rim_frost = np.exp(-np.maximum(best_sdf, 0) / 4.0) * stone_mask * smoothstep(0.25, 1.1, frost_clump) * 0.65
    snow_mask = np.clip(mortar_snow + rim_frost, 0.0, 1.0) * 0.92

    col = mortar_col * (1.0 - stone_mask[..., None]) + stone_col * stone_mask[..., None]
    snow_col = rgb("#EAF2FA")
    col = col * (1.0 - snow_mask[..., None]) + snow_col * snow_mask[..., None]

    stone_h = 0.75 * best_dome * stone_mask + 0.06 * micro * stone_mask
    snow_h = snow_mask * (0.28 + 0.06 * micro)
    height = np.maximum(stone_h, snow_h) + 0.10 * stone_mask
    rough = np.clip(0.70 + 0.06 * micro + 0.16 * snow_mask + 0.15 * (1.0 - stone_mask), 0.45, 0.98)

    return col, height_to_normal(height, strength=3.8), rough, {
        "stones_per_tile": [cols, rows],
        "pattern": "running_bond_rounded_setts_with_frost",
    }


def gen_interior_tile(size: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, dict]:
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    n = 4
    ts = size / n
    tx = np.floor(x / ts).astype(int) % n
    ty = np.floor(y / ts).astype(int) % n
    ux = (x % ts) / ts
    uy = (y % ts) / ts
    flip = (tx + ty) % 2 == 1  # 拼花木地砖相邻块纹理方向交替

    grain_u = np.where(flip, uy, ux)
    warp = fbm(size, size, base_freq=5, octaves=3, rng=rng)
    fine = fbm(size, size, base_freq=18, octaves=3, rng=rng, aniso_x=3.0, aniso_y=0.5)
    rings = 0.5 + 0.5 * np.sin(2.0 * np.pi * (grain_u * 11.0 + warp * 1.1))
    rings = rings ** 1.4

    tile_tone = rng.uniform(-0.07, 0.07, (n, n))[ty, tx]
    val = np.clip(0.55 + 0.18 * warp + 0.12 * fine + 0.14 * rings + tile_tone, 0, 1)
    c_dark = rgb("#9A6438")
    c_mid = rgb("#BE8752")
    c_light = rgb("#D7A56E")
    col = np.where(
        (val < 0.5)[..., None],
        c_dark + (c_mid - c_dark) * (val * 2.0)[..., None],
        c_mid + (c_light - c_mid) * ((val - 0.5) * 2.0)[..., None],
    )

    d_edge_px = np.minimum(np.minimum(ux, 1.0 - ux), np.minimum(uy, 1.0 - uy)) * ts
    bevel = smoothstep(0.0, 3.2, d_edge_px)
    grout = 1.0 - smoothstep(0.0, 1.6, d_edge_px)
    col = col * (0.55 + 0.45 * bevel[..., None])
    col = col * (1.0 - grout[..., None]) + rgb("#5E3B22") * grout[..., None]

    height = 0.6 * bevel + 0.12 * rings + 0.10 * fine - 0.3 * grout
    # 木蜡油半光：中心略亮滑，砖缝哑光
    rough = np.clip(0.44 + 0.06 * fine + 0.08 * (1.0 - bevel) + 0.30 * grout, 0.30, 0.90)
    return col, height_to_normal(height, strength=2.8), rough, {
        "tiles_per_tile": [n, n],
        "layout": "basketweave_wood_parquet",
    }


def gen_soft_snow(size: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, dict]:
    rng = np.random.default_rng(seed)
    drift = fbm(size, size, base_freq=3.0, octaves=3, rng=rng, persistence=0.45)
    lumps = fbm(size, size, base_freq=10.0, octaves=3, rng=rng, persistence=0.5)
    grain = tile_noise(size, size, 40.0, 40.0, rng)
    sparkle_noise = tile_noise(size, size, 96.0, 96.0, rng)
    sparkles = smoothstep(2.4, 3.2, sparkle_noise)

    shade_t = np.clip(0.5 + 0.16 * drift + 0.10 * lumps + 0.04 * grain, 0, 1)
    c_shadow = rgb("#DCE8F6")
    c_mid = rgb("#EFF5FC")
    c_white = rgb("#FFFFFF")
    col = np.where(
        (shade_t < 0.5)[..., None],
        c_shadow + (c_mid - c_shadow) * (shade_t * 2.0)[..., None],
        c_mid + (c_white - c_mid) * ((shade_t - 0.5) * 2.0)[..., None],
    )
    col = col + (c_white - col) * (0.55 * sparkles[..., None])

    height = 0.55 * drift + 0.28 * lumps + 0.07 * grain
    rough = np.clip(0.64 + 0.08 * grain - 0.10 * sparkles + 0.05 * lumps, 0.40, 0.88)
    return col, height_to_normal(height, strength=2.6), rough, {
        "surface_style": "soft_drift_fine_crystals",
        "sparkle_hint": True,
    }


def gen_knit_fabric(size: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, dict]:
    rng = np.random.default_rng(seed)
    cols, rows = 32, 16  # 512/16=32 列，512/32=16 行 -> 严格整数周期
    sw = size / cols
    sh = size / rows
    y, x = np.mgrid[0:size, 0:size].astype(np.float64)
    u = (x % sw) / sw  # 0..1 一针宽
    v = (y % sh) / sh  # 0..1 一针高

    # 到周期延伸的 V 字连续纱线求最短距离：对相邻周期副本 (-1,0,1) 同时取样，
    # 纱线端点越过单元格边界并与下一针自然衔接，保证距离场严格周期无缝。
    def seg_dist(px, py, ax, ay, bx, by):
        best_d2 = np.full_like(px, 1e9)
        for du in (-1, 0, 1):
            for dv in (-1, 0, 1):
                ox, oy = ax + du * sw, ay + dv * sh
                vx, vy = (bx + du * sw) - ox, (by + dv * sh) - oy
                wx, wy = px - ox, py - oy
                t = np.clip((wx * vx + wy * vy) / (vx * vx + vy * vy), 0.0, 1.0)
                d2 = (wx - t * vx) ** 2 + (wy - t * vy) ** 2
                best_d2 = np.minimum(best_d2, d2)
        return np.sqrt(best_d2)

    px, py = u * sw, v * sh
    # 左臂：从上边左交界外侧 (u=-0.08, v=-0.15) 斜向右下针底 (u=0.48, v=1.06)
    # 右臂：从针底 (u=0.52, v=1.06) 斜向右上右边交界外侧 (u=1.08, v=-0.15)
    # 跨周期延伸后形成首尾相连的 V 字针脚链
    dl = seg_dist(px, py, sw * (-0.06), sh * (-0.12), sw * 0.50, sh * 1.06)
    dr = seg_dist(px, py, sw * 0.50, sh * 1.06, sw * 1.06, sh * (-0.12))
    yarn_r = sw * 0.29
    # 左纱略压右纱，形成真实针织叠压次序
    prof_l = np.sqrt(np.clip(1.0 - (dl / (yarn_r * 1.06)) ** 2, 0, 1))
    prof_r = np.sqrt(np.clip(1.0 - (dr / yarn_r) ** 2, 0, 1)) * 0.95
    yarn_h = np.maximum(prof_l, prof_r)

    # 针脚列间凹沟（位于 u=0/1 交界，周期对称）
    col_groove = np.exp(-(np.minimum(u, 1.0 - u) ** 2) / 0.012)

    fiber = fbm(size, size, base_freq=36, octaves=3, rng=rng, aniso_x=1.8, aniso_y=1.0)
    fuzz = tile_noise(size, size, 80.0, 80.0, rng)

    height = yarn_h * 0.98 - 0.25 * col_groove + 0.05 * fiber + 0.02 * fuzz
    ao = np.clip(0.34 + 0.66 * yarn_h - 0.20 * col_groove, 0, 1)

    # 中性象牙白（可在 Godot 材质中乘 dye 染色为任意毛衣色）
    c_shadow = rgb("#C6B9A6")
    c_base = rgb("#F2EAE0")
    c_high = rgb("#FCF9F3")
    shade = np.clip(ao * 1.12, 0, 1)
    col = np.where(
        (shade < 0.55)[..., None],
        c_shadow + (c_base - c_shadow) * (shade / 0.55)[..., None],
        c_base + (c_high - c_base) * ((shade - 0.55) / 0.45)[..., None],
    )
    col *= (1.0 + 0.025 * fiber[..., None])

    rough = np.clip(0.90 + 0.04 * fuzz - 0.03 * yarn_h, 0.80, 0.98)
    return col, height_to_normal(height, strength=4.2), rough, {
        "stitches_per_tile": [cols, rows],
        "knit_type": "stockinette_v_stitch_chunky",
        "tintable_albedo": True,
    }


def gen_frosted_glass(size: int, seed: int) -> tuple[np.ndarray, np.ndarray, np.ndarray, dict]:
    rng = np.random.default_rng(seed)
    glow = fbm(size, size, base_freq=3.5, octaves=4, rng=rng, persistence=0.55)
    frost = fbm(size, size, base_freq=8.0, octaves=4, rng=rng, persistence=0.6)
    crystal = tile_noise(size, size, 56.0, 56.0, rng)
    wave = tile_noise(size, size, 4.0, 4.0, rng)

    warm_t = np.clip(0.5 + 0.26 * glow, 0, 1)
    c_amber = rgb("#E3A756")
    c_honey = rgb("#F5C87E")
    c_cream = rgb("#FCE7B8")
    col = np.where(
        (warm_t < 0.5)[..., None],
        c_amber + (c_honey - c_amber) * (warm_t * 2.0)[..., None],
        c_honey + (c_cream - c_honey) * ((warm_t - 0.5) * 2.0)[..., None],
    )
    frost_mask = smoothstep(-0.15, 0.95, frost) * 0.78
    frost_col = rgb("#F3EFE6") * (1.0 + 0.03 * crystal[..., None])
    col = col * (1.0 - frost_mask[..., None]) + frost_col * frost_mask[..., None]

    height = 0.35 * wave + 0.10 * frost + 0.04 * crystal
    rough = np.clip(0.26 + 0.42 * frost_mask + 0.06 * crystal, 0.18, 0.85)
    return col, height_to_normal(height, strength=1.8), rough, {
        "emission_color": "#F5C676",
        "emission_energy_hint": 0.35,
        "alpha_hint": 0.90,
    }


MATERIAL_SPECS = [
    ("warm_wood", "暖木板", gen_warm_wood, 0.68, [0.55, 0.88], 0.85, 1.6, "#B97843", False,
     ["#8C552F", "#B97843", "#D69B60", "#5A331C", "#4B2B17"],
     "外墙木柱、门廊护墙板、木屋外立面与柴架；竖板 8 拼，沟缝已做倒角与暗部。"),
    ("plaster_wall", "手绘抹灰墙", gen_plaster_wall, 0.88, [0.80, 0.96], 0.65, 1.8, "#EFE3CC", True,
     ["#DFCBA7", "#EFE3CC", "#FAF3E5"],
     "小镇外立面与室内抹灰墙；低对比暖奶油底，可直接乘环境染色。"),
    ("cobble_stone", "冬日石砖路", gen_cobble_stone, 0.72, [0.45, 0.98], 1.05, 2.4, "#8F97A3", False,
     ["#8F97A3", "#A2A8B0", "#7C8592", "#5B626E", "#EAF2FA"],
     "8x8 错缝圆角石砖，沟缝与石边带自然积聚薄霜雪；适合街面与广场。"),
    ("interior_tile", "室内木地砖", gen_interior_tile, 0.45, [0.30, 0.90], 0.80, 2.0, "#BE8752", False,
     ["#9A6438", "#BE8752", "#D7A56E", "#5E3B22"],
     "4x4 拼花木地砖（田字交替纹理方向），木蜡油半光泽；用于住宅、商店与室内地面。"),
    ("soft_snow", "细腻积雪", gen_soft_snow, 0.64, [0.40, 0.88], 0.75, 1.6, "#EFF5FC", False,
     ["#DCE8F6", "#EFF5FC", "#FFFFFF"],
     "屋顶积雪、地面雪被、窗台雪檐；冷蓝凹部与柔和雪粒高光，避免死白过曝。"),
    ("knit_fabric", "针织毛衣织物", gen_knit_fabric, 0.90, [0.80, 0.98], 1.15, 0.45, "#F1E8DA", True,
     ["#B7A58E", "#F1E8DA", "#FBF6EE"],
     "32x16 粗针平针 V 字针脚；Albedo 为中性象牙白，可在材质层乘 dye 色复用为红/粉/蓝毛衣。"),
    ("frosted_glass", "磨砂暖窗玻璃", gen_frosted_glass, 0.40, [0.18, 0.85], 0.45, 1.0, "#F5C87E", False,
     ["#E3A756", "#F5C87E", "#FCE7B8", "#F3EFE6"],
     "暖色发光磨砂窗面；建议配合 emission（#F5C676）与适度透明混合，粗糙度随霜花分布。"),
]


# ---------------------------------------------------------------------------
# 84 款衣橱清单
# ---------------------------------------------------------------------------

def parse_designs(designs_path: Path) -> tuple[dict, dict, dict, set]:
    txt = designs_path.read_text(encoding="utf-8")
    fam_block = re.search(r"const FAMILY:=\{(.*?)\n\}", txt, re.S).group(1)
    family: dict[int, list[str]] = {}
    for m in re.finditer(r"(\d+):\[([^\]]+)\]", fam_block):
        family[int(m.group(1))] = json.loads("[" + m.group(2) + "]")

    src_block = re.search(r"const SOURCE:=\{(.*?)\n\}", txt, re.S).group(1)
    source = {int(k): v for k, v in re.findall(r"(\d+):\"(\w+)\"", src_block)}

    rows_block = re.search(r"const ROWS:=\{(.*?)\n\}", txt, re.S).group(1)
    rows = {}
    for lid, name, whos, cat in re.findall(r"(\d+):\[\"([^\"]+)\",\[([^\]]*)\],\"([^\"]+)\"\]", rows_block):
        who_list = [int(w.strip()) for w in whos.split(",") if w.strip() != ""]
        rows[int(lid)] = {"name": name, "who": who_list, "category": cat}

    studio_block = re.search(r"const STUDIO:=\[([^\]]+)\]", txt).group(1)
    studio = {int(s) for s in studio_block.split(",") if s.strip()}
    return family, source, rows, studio


def parse_turnaround_notes(md_path: Path) -> tuple[dict, dict]:
    txt = md_path.read_text(encoding="utf-8")
    item_notes = {}
    hero_fit = {}
    cur_hero = None
    for line in txt.splitlines():
        if line.startswith("## "):
            cur_hero = line[3:].strip()
            continue
        if cur_hero and line.startswith("- **"):
            m = re.match(r"- \*\*([^*]+)\*\*[　\s]*(.*)$", line)
            if not m:
                continue
            key, body = m.group(1).strip(), m.group(2).strip()
            if key == "适配":
                hero_fit[cur_hero] = body
            else:
                item_notes[(cur_hero, key)] = body
    return item_notes, hero_fit


def extract_winter_palettes(winter_path: Path) -> dict[str, list[str]]:
    txt = winter_path.read_text(encoding="utf-8")
    out = {}
    for fn, hero in [("_nobi", "Nobi"), ("_bobo", "Bobo"), ("_bibi", "Bibi"), ("_banban", "Banban"), ("_yesbi", "Yesbi")]:
        m = re.search(r"static func " + fn + r"\(.*?\n(?=static func |\Z)", txt, re.S)
        cols = list(dict.fromkeys(re.findall(r'"([0-9a-fA-F]{6})"', m.group(0)))) if m else []
        out[hero] = ["#" + c.upper() for c in cols[:5]]
    return out


def extract_gala_palettes(gala_path: Path) -> dict[str, list[str]]:
    """从 gala.gd 提取公共圣诞配色与各角色分支特征色。"""
    txt = gala_path.read_text(encoding="utf-8")
    common = {k: "#" + v.upper() for k, v in re.findall(r'const (\w+) = "([0-9a-f]{6})"', txt)}
    palettes = {
        # Nobi 双帽小披肩：红帽白绒披肩红褶裙铃结
        "Nobi": [common["RED"], common["CREAM"], common["WINE"], common["GOLD"], common["PINE"]],
        # Bobo 胡桃夹子礼兵：红礼帽金扣藏青短裤
        "Bobo": [common["RED"], common["NAVY"], common["GOLD"], common["CREAM"], common["INK"]],
        # Bibi 冬青小精灵：绿尖帽叶片披肩格纹裙
        "Bibi": [common["PINE"], "#28563C", common["RED"], common["CREAM"], common["GOLD"]],
        # Banban 姜饼驯鹿：鹿角夹糖霜披肩红结红褶裙
        "Banban": ["#864734", common["CREAM"], common["RED"], common["GOLD"], common["PINE"]],
        # Yesbi 松针邮差：红背心藏蓝短裤信封包
        "Yesbi": [common["RED"], common["NAVY"], common["CREAM"], "#854833", common["GOLD"]],
    }
    return palettes


# 第1批与第2批（除 pine.gd 已核对的 211–223 外）按名称与原图复核说明核定的建模配色。
CURATED_ROW_PALETTES = {
    101: ["#26242E", "#3A3746", "#D93845", "#FFF6EC"],
    102: ["#E8B63E", "#D49A2A", "#5F8F45", "#8BB25C"],
    103: ["#D63844", "#2E8B5A", "#FFF5E8", "#F2C14E"],
    104: ["#D63240", "#FFF4E4", "#F2BE4A", "#A82432"],
    105: ["#F6C93F", "#FBE38A", "#2E2B33", "#FFF6E8"],
    106: ["#F48FB1", "#F7B8CF", "#E06790", "#FFF4F7"],
    107: ["#F7F4EC", "#E2DCCF", "#26242C", "#D8D1C2"],
    108: ["#FAF8F2", "#E6E1D5", "#3B3A42", "#D94A4A"],
    109: ["#C93A3A", "#EAD7B8", "#FFF8EE", "#253B63"],
    110: ["#F5C832", "#5EA8E6", "#FFF8EE", "#C98B4B"],
    111: ["#F2A2B6", "#344E8C", "#F8F3EA", "#D98A9E"],
    112: ["#2C2A32", "#FFF8F0", "#F2C43C", "#D94343"],
    # pine.gd 实装模块对应配色（与源码常量一致）
    211: ["#2A8B4A", "#237A40", "#FFD058", "#D63C3A", "#FFD447"],
    212: ["#D93845", "#FFF8F2", "#B92A35"],
    213: ["#F5A5BA", "#E24950", "#FFF1D2", "#8F8D90"],
    221: ["#F5A5BA", "#E24950", "#FFF1D2", "#8F8D90"],
    222: ["#82C1EE", "#6FB2E4", "#F8FDFF", "#CDEFFF"],
    223: ["#A4CC62", "#B9DC7E", "#7EA845"],
    231: ["#F5A8C0", "#FFFFFF", "#E689A6", "#FBD0DC"],
    232: ["#2B2D35", "#3F424D", "#C9CDD6", "#F2B63D"],
    233: ["#9FD0F2", "#82B8E2", "#FFF9F0", "#D8ECFA"],
    241: ["#C83C46", "#A82E3A", "#F2C57C", "#C88B8B"],
    242: ["#6AA9E9", "#FFF9EE", "#F6CB3A", "#E59B2C"],
    243: ["#FFF8F2", "#F29BB5", "#E86D92", "#F7D3DF"],
    251: ["#4B7EC4", "#FFF9F0", "#2E5B9B", "#E8B84B"],
    252: ["#5B92D6", "#F7CD3C", "#FFF7EC", "#C8874E"],
    253: ["#F4C335", "#4F8CD8", "#D93845", "#FFF6E8"],
    261: ["#E5C57C", "#C99F4E", "#FBF7EE", "#8E6B3E"],
    262: ["#E4C47B", "#6AA857", "#F4EFE6", "#5F9E55"],
    263: ["#7FC241", "#5E9B2E", "#B5DF7A", "#F4C84A"],
    271: ["#F6C62D", "#2E3A52", "#FFF7E6", "#D99E18"],
    272: ["#253E6E", "#FBF7EE", "#F2C94C", "#C93B3B"],
    273: ["#FBF8F0", "#F5E19A", "#D9BE62", "#C94040"],
    281: ["#25252D", "#3B3B48", "#F5B82E", "#C93240"],
    282: ["#292832", "#FFF8F2", "#E8E0D4", "#E58AA0"],
    283: ["#FFF9F2", "#D8343E", "#8D939E", "#F2F2F2"],
    291: ["#C42B64", "#9E1F50", "#F4C74E", "#FFF4E8"],
    292: ["#F28B30", "#5DA448", "#5B8FD6", "#FFF6EC"],
    293: ["#9CC8EE", "#F4F9FF", "#5E93C9", "#FFF5E1"],
    301: ["#D22E3D", "#A81E2D", "#F4C246", "#7A4B2A"],
    302: ["#F2F5FA", "#8FA6BC", "#C7D6E4", "#F29C38", "#5E6B7C"],
    303: ["#6C3FA0", "#4E2B7A", "#FFC83D", "#D9C2F2"],
    311: ["#F0B246", "#F29BB4", "#D98A2B", "#F47CA2", "#6FAE5A"],
    312: ["#8B5A3C", "#6B422B", "#C89B7B", "#F2C94C"],
    313: ["#4A90E2", "#2E6BBD", "#A8D4FA", "#F4C842"],
    321: ["#2ED3C6", "#1FAFA3", "#F24B88", "#FFF7FA", "#4A4E5E"],
    322: ["#3BA55D", "#1E5E36", "#6FCF8B"],
    323: ["#2A2B33", "#444754", "#D94040", "#BFC4CE"],
    331: ["#E03A3E", "#B9242C", "#6BAE4E", "#8A5432"],
    332: ["#F7A8B8", "#FFD6C2", "#EC7E96", "#62A852"],
    333: ["#E9B438", "#C98D22", "#5E9440"],
    341: ["#F6D13B", "#D9AE22", "#7A5A32", "#FFF7DC"],
    342: ["#3F7D4A", "#2C5E36", "#6FA368", "#D63A3A"],
    343: ["#DE3B40", "#FFF2DF", "#B6272E", "#7B5130", "#6BAE4E"],
    351: ["#F4C6DE", "#9B6BCB", "#FFE9F3", "#7D4EB0"],
    352: ["#F4C6DE", "#9B6BCB", "#FFE9F3", "#7D4EB0"],
    353: ["#D94A4A", "#B63236", "#F6EFE2", "#5F8F3E", "#7A5232"],
    361: ["#D82E3F", "#A91E2E", "#F0525E"],
    362: ["#F49BB8", "#E07598", "#D8D2DC", "#FFF3F7"],
    363: ["#F27D72", "#D85C55", "#F5A8BE", "#E07E9A"],
    371: ["#D92B3A", "#B31E2C", "#F05662"],
    372: ["#F3A4BC", "#FFF2F6", "#DE7E9C"],
    373: ["#C92938", "#9E1B28", "#E04956", "#F6D7D9"],
    381: ["#58A447", "#3B7D31", "#8CCB73"],
    382: ["#F3A6C0", "#E382A2", "#FFF0F5", "#8E6B78"],
    383: ["#FAF6EE", "#E3DCCF", "#F2B6A8"],
    391: ["#F5EFE2", "#A7D3D8", "#E0D5C0"],
    392: ["#F6C945", "#FFD969", "#D49E24"],
    393: ["#D92E3D", "#B21F2D", "#F0545F"],
    401: ["#CE3442", "#FFF4E6", "#2E8B57", "#F4C44E"],
    402: ["#D93845", "#FFF8F2", "#B92A35"],
    403: ["#C93A3E", "#A8292F", "#E86363", "#FFF0E0"],
    411: ["#D83543", "#FFF5E8", "#D93845", "#F2C04E"],
    412: ["#4A505C", "#323742", "#F2C632", "#FFF4DC"],
}

# 未实装模块的槽位推断（有 pine.gd / winter_clothes.gd / gala.gd 源码者一律以源码 SLOTS 为准）。
INFERRED_ROW_SLOTS = {
    101: [1, 2, 4],       # 黑色连体衣：身 + 头罩分件（槽2）
    102: [1, 2],          # 菠萝装：躯干菱格 + 耳间绿叶冠
    103: [1, 2, 4, 5],    # 圣诞袜：袜身藏脚 + 双耳小帽
    104: [1, 2],          # 红冬衣：白毛领红上衣 + 单顶毛球帽
    105: [1, 2],          # 小黄领结：小帽（槽2）+ 领结上衣片
    106: [1, 3],          # 大粉蝶结：胸口宽结（上衣或颈饰槽）
    107: [1, 4],          # 白色练功服：衣身 + 黑腰带下装
    108: [1, 2],          # 白色厨师服：双排扣衣身 + 高帽
    109: [1, 4],          # 红领带背心：背心衬衣 + 窄下装
    110: [1, 2, 4],       # 黄帽背带裤
    111: [1, 4],          # 粉衫背带裤
    112: [1, 3],          # 名牌背心：背心 + 领结颈饰
    231: [1, 5],          # 粉色圆点睡衣：睡衣 + 粉睡帽（对应 Bobo 222 的槽5，耳位按建模适配）
    232: [1],             # 黑色拉链棉服
    233: [1],             # 蓝绒连帽衫（连帽与抽绳归入上衣主体）
    241: [1, 2, 5],       # 双耳罩盘扣衣：盘扣衣 + 双豆沙耳罩
    242: [1],             # 小黄鸭蓝衫
    243: [1, 2, 4],       # 粉花冠波点裙：裙身 + 花冠头饰 + 裙摆
    251: [1, 2],          # 蓝圆帽制服
    252: [1, 3, 4],       # 黄领巾背带裤
    253: [1, 2, 4, 5],    # 黄帽红书包：帽、背带裤、后背红书包
    261: [1, 2, 4],       # 麦色草帽白衫（锄头另作道具）
    262: [1, 2, 4],       # 草帽条纹绿裤
    263: [1, 2],          # 青苹果雨衣：大翻领雨衣 + 帽片（红伞另作道具）
    271: [1, 2, 4],       # 黄色配送服
    272: [1, 2, 4],       # 深蓝帽餐厅制服（薯条另作道具）
    273: [1, 2, 4],       # 条纹围裙厨师：厨师服 + 高帽 + 系带围裙
    281: [2, 3],          # 学士帽披领：学士帽 + 披领（保留白身）
    282: [1, 2, 4],       # 黑白花边女仆裙：裙 + 发箍 + 后腰白结围裙
    283: [1, 2, 4],       # 运动发带套装：发带、运动上衣、灰短裤
    291: [1, 2, 3],       # 玫红宽檐软帽：宽檐帽 + 蝴蝶结（帽带颌下系结挂颈位/帽位）-> 上衣小领结
    292: [1, 2],          # 胡萝卜纹裹衣 + 蓝色头饰
    293: [1, 4, 5],       # 蓝条纹睡衣 + 绒球睡帽（暂按绒球睡帽理解，色值待核）
    301: [1, 3],          # 红披风勇者：披风主体槽1 + 胸前短结颈槽3
    302: [1, 2],          # 太空服：宇航服 + 圆盔/背部氧气盒
    303: [1, 3, 5],       # 紫色巫师：巫师长袍 + 胸前黄领结 + 金球尖帽（帽尖独立）
    311: [1, 4],          # 粉花鱼尾：鱼尾下身 + 粉花头饰改槽2更合适 -> 见下方修正
    312: [1, 2],          # 棕色触角玩偶装：玩偶装 + 触角
    313: [1, 2],          # 蓝色蝶翼：背翼与金色触角挂身体/头部 -> 槽1(背翼衣片)+槽2(触角头饰)
    321: [1, 2, 5],       # 青色双马尾舞台装：舞台装 + 双马尾假发分件（槽2/槽5）+ 耳麦
    322: [2],             # 绿色墨镜（贴脸挂头关节）
    323: [2, 5],          # 黑色耳机（头梁跨两耳，双耳侧分件）
    331: [1],             # 红苹果壳（包裹全身主体）
    332: [1, 3],          # 水蜜桃套：桃壳主体 + 颈部合拢叶片
    333: [1, 2],          # 菠萝头套：菱格头罩（头位）+ 主体内衬
    341: [1],             # 香蕉套（只露脸与手）
    342: [1],             # 粽叶包裹（叶片交叠主体 + 侧前红绳）
    343: [1, 2],          # 半颗苹果壳：后高前低坐壳 + 独立苹果梗（头/背挂点）
    351: [1],             # 糖果装（糖纸主体 + 紫色束环）
    352: [1],             # 糖果装 Bobo 版
    353: [1],             # 双人荔枝壳（两人各自绑定果壳与枝叶，双人连枝为道具联动件）
    361: [3],             # 胸前红蝶结（挂颈胸位，短飘带止于腹部上方）
    362: [3, 5],          # 粉色耳麦与挎包：挎包斜跨（槽3）+ 耳麦（头侧槽5）
    363: [1, 3],          # 珊瑚蝶结（额头一侧槽1/头饰）与斜跨粉包 -> 包槽3 + 头结槽2
    371: [3],             # 红领巾
    372: [3],             # 条纹粉围巾
    373: [3],             # 长红围巾
    381: [5],             # 小绿叶（正面右耳瓣 -> 画面右侧 +X 耳位槽5）
    382: [2],             # 粉色睡眠眼罩（推上额头挂头关节）
    383: [5],             # 耳瓣绷带（正面左侧耳瓣 -> 画面左侧 -X 耳位，对应槽2/左位；见下修正）
    391: [2],             # 温泉毛巾（横放双耳之间）
    392: [2],             # 天使光环（头顶悬浮挂头关节）
    393: [2],             # 红色发结（固定前额，头关节）
    401: [1, 2],          # Bibi 垂耳圣诞短外套 + 垂耳根部帽子（原稿仅上衣槽亦可，这里给衣身与帽饰分件）
    402: [5],             # Bobo 单耳圣诞帽（只戴在咖色耳瓣上；Bobo 咖耳位于 +X/画面左侧按原身标定，暂记槽5）
    403: [1],             # Banban 红色短毛衣（针织毛衣上衣槽）
    411: [1, 2, 5],       # 双帽红冬衣：红冬衣 + 双耳两顶圣诞帽
    412: [1, 2, 4],       # Banban 深灰配送服：深灰上衣、避开眼罩带的黄帽、裤装
}
INFERRED_ROW_SLOTS[311] = [2, 4]   # 粉花头饰挂头关节槽2，鱼尾裙身挂下装/主体槽4
INFERRED_ROW_SLOTS[363] = [2, 3]   # 额头珊瑚蝶结槽2 + 斜跨粉包槽3
INFERRED_ROW_SLOTS[383] = [2]      # 耳瓣绷带绕正面左侧耳瓣（-X 侧，槽2 挂头关节）
INFERRED_ROW_SLOTS[105] = [2, 3]   # 额前小帽（槽2）+ 小黄领结（颈胸槽3），不遮挡白身
INFERRED_ROW_SLOTS[106] = [3]      # 大粉蝶结横跨胸口，独立颈胸配饰（不改白身）
INFERRED_ROW_SLOTS[281] = [2, 3]   # 原图仅见帽子与披领，保留白身

# rabbit_shared=True 的非整身衣：标准躯干衣片/普通帽饰/围巾/额前或头顶配饰可在兔系共版。
ROW_RABBIT_NOT_SHARED = {
    101,  # 头罩包双立耳，Bibi 垂耳需改脸口
    103,  # 藏脚袜身 + 双立耳尖小帽
    112,  # Banban 猫体专属名牌背心与后腰猫尾口
    212,  # 双耳圣诞帽依赖双立耳瓣位置
    241,  # 双豆沙耳罩包裹立耳瓣
    312,  # 带触角玩偶头套包耳廓形
    321,  # 双马尾假发与耳麦覆盖耳部轮廓
    331, 332, 333, 341, 342, 351, 352, 353,  # 全包果壳/裹身糖纸/双人连枝或包头菱格罩
    362,  # 耳麦贴耳佩戴 + 挎包组合，耳位随垂耳变化
    381,  # 单耳瓣贴叶，立耳/垂耳贴合面不同
    383,  # 耳瓣绷带缠绕耳瓣
    401,  # Bibi 垂耳专属短外套与垂耳根部帽位
    402,  # Bobo 咖色单耳瓣圣诞帽
    403,  # Banban 猫体红毛衣（保留长猫尾开口）
    411,  # 搭配双耳圣诞帽双立耳位
    412,  # Banban 猫体深灰配送服与猫尾口
}


def make_slot_parts(slot_numbers: list[int], hero: str) -> list[dict]:
    parts = []
    for s in sorted(set(slot_numbers)):
        key, legacy_name, default_label = SLOT_META[s]
        joint = "root" if hero == "Yesbi" else ("head" if s in (2, 5) else "body")
        parts.append({
            "slot": s,
            "key": key,
            "label": default_label,
            "legacy_name": legacy_name,
            "joint": joint,
        })
    return parts


def customize_part_labels(parts: list[dict], name: str, category: str) -> None:
    """给槽位补充贴近服装款式的部件语义标签，方便 OutfittSpec 建模直接阅读。"""
    for p in parts:
        s = p["slot"]
        if s == 1:
            if category == "包裹":
                p["label"] = name + "主体壳/裹衣"
            elif category == "配件":
                p["label"] = name + "衣身/配饰片"
            else:
                p["label"] = "上衣/衣身（" + name + "）"
        elif s in (2, 5):
            side = "左位" if s == 2 else "右位"
            p["label"] = name + "·帽饰/头饰（" + side + "）"
            if category == "配件" and name in ("绿色墨镜", "粉色睡眠眼罩"):
                p["key"] = "face_wear"
                p["label"] = name + "（贴脸/额头，头关节）"
            elif "耳机" in name or "耳麦" in name:
                p["key"] = "headphone"
                p["label"] = name + "（耳侧部件）"
        elif s == 3:
            if any(k in name for k in ["包", "挎包", "书包", "信封"]):
                p["key"] = "bag"
                p["label"] = name + "·包体与背带"
            elif any(k in name for k in ["巾", "领结", "蝶结", "披领", "结"]):
                p["key"] = "neck_accessory"
                p["label"] = name + "·颈胸结饰/披领"
        elif s == 4:
            if "鱼尾" in name:
                p["key"] = "tail_fin"
                p["label"] = "鱼尾与尾鳍（替代双脚展示）"
            else:
                p["label"] = "下装/裙摆（" + name + "）"


def build_catalog() -> dict:
    designs_path = ROOT / "game" / "nobi_study" / "atelier" / "designs.gd"
    winter_path = ROOT / "game" / "nobi_study" / "winter_clothes.gd"
    gala_path = ROOT / "game" / "nobi_study" / "atelier" / "gala.gd"
    pine_path = ROOT / "game" / "nobi_study" / "atelier" / "pine.gd"
    knits_path = ROOT / "game" / "nobi_study" / "atelier" / "knits.gd"

    family, source_map, rows, studio_ids = parse_designs(designs_path)
    turn_notes, hero_fit = parse_turnaround_notes(ROOT / "game" / "builds" / "五小只服装转面-01" / "建模交接.md")
    winter_palettes = extract_winter_palettes(winter_path)
    gala_palettes = extract_gala_palettes(gala_path)

    pine_txt = pine_path.read_text(encoding="utf-8")
    pine_slots_block = re.search(r"const SLOTS = \{(.*?)\}", pine_txt, re.S).group(1)
    pine_slots = {int(k): [int(x) for x in v.split(",")] for k, v in re.findall(r"(\d+):\s*\[([^\]]*)\]", pine_slots_block)}

    winter_slots_block = re.search(r"const SLOTS = \{(.*?)\n\}", (winter_path.read_text(encoding="utf-8")), re.S).group(1)
    winter_slots = {
        k: [int(x) for x in v.split(",")]
        for k, v in re.findall(r'"(\w+)"\s*:\s*\[([^\]]*)\]', winter_slots_block)
    }
    gala_txt = gala_path.read_text(encoding="utf-8")
    gala_slots_block = re.search(r"const SLOTS = \{(.*?)\n\}", gala_txt, re.S).group(1)
    gala_slots = {
        k: [int(x) for x in v.split(",")]
        for k, v in re.findall(r'"(\w+)"\s*:\s*\[([^\]]*)\]', gala_slots_block)
    }

    # 读取第1批来源索引
    b1_csv = {}
    b1_csv_path = ROOT / "game" / "builds" / "表情包衣橱-01" / "来源索引.csv"
    with open(b1_csv_path, encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            use = r["用途"].strip()
            m = re.match(r"(\d+)(上排|下排)$", use)
            if m:
                key = (int(m.group(1)), 1 if m.group(2) == "上排" else 2)
                b1_csv.setdefault(key, []).append(r)

    # 读取第2批来源索引与 data.json 图板图路径
    b2_csv = {}
    b2_csv_path = ROOT / "game" / "builds" / "表情包衣橱-02" / "来源索引.csv"
    with open(b2_csv_path, encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            key = (int(r["图板"]), int(r["排"]))
            b2_csv.setdefault(key, []).append(r)
    b2_data = json.loads((ROOT / "game" / "builds" / "表情包衣橱-02" / "data.json").read_text(encoding="utf-8"))

    outfits = []

    # --- 第1批 12 款（101..112） ---
    for lid in range(101, 113):
        info = rows[lid]
        board_num = (lid - 101) // 2 + 1
        row_num = (lid - 101) % 2 + 1
        board_img = sorted((ROOT / "game" / "builds" / "表情包衣橱-01" / "四面稿").glob(f"{board_num:02d}-*.png"))
        csv_entries = b1_csv.get((board_num, row_num), [])
        ref_imgs = []
        local_sources = []
        notes = []
        for e in csv_entries:
            # CSV 中 01上排 等在“本地出处或来图编号”或“图册内文件”
            ref_rel = e.get("本地出处或来图编号") or e.get("图册内文件") or ""
            local_rel = e.get("图册内文件") or ""
            if ref_rel and ref_rel not in ref_imgs:
                ref_imgs.append(ref_rel)
            if local_rel and local_rel not in local_sources:
                local_sources.append(local_rel)
            if e.get("说明") and e["说明"] not in notes:
                notes.append(e["说明"])
        primary_hero = HEROES[info["who"][0]]
        heroes = [HEROES[w] for w in info["who"]]
        slot_nums = INFERRED_ROW_SLOTS[lid]
        sp = make_slot_parts(slot_nums, primary_hero)
        customize_part_labels(sp, info["name"], info["category"])
        rabbit_shared = lid not in ROW_RABBIT_NOT_SHARED and primary_hero in RABBIT_HEROES and len(heroes) == 1
        source_name = source_map.get(lid)
        module_res = f"res://nobi_study/atelier/{source_name}.gd" if source_name else None
        module_exists = bool(module_res and (ROOT / "game" / "nobi_study" / "atelier" / f"{source_name}.gd").exists())
        outfits.append({
            "id": f"outfit_{lid:03d}",
            "name": info["name"],
            "hero": primary_hero,
            "rabbit_shared": rabbit_shared,
            "slot_parts": sp,
            "palette": CURATED_ROW_PALETTES[lid],
            "ref_board": {
                "source": "表情包衣橱-01",
                "board": board_num,
                "row": row_num,
                "row_label": "上排" if row_num == 1 else "下排",
                "board_image": f"game/builds/表情包衣橱-01/四面稿/{board_img[0].name}" if board_img else "",
                "reference_images": [f"game/builds/表情包衣橱-01/{p}" for p in ref_imgs] + [f"game/builds/表情包衣橱-01/{p}" for p in local_sources if f"game/builds/表情包衣橱-01/{p}" not in [f"game/builds/表情包衣橱-01/{q}" for q in ref_imgs]],
            },
            "legacy_code": f"{lid}",
            "legacy_id": lid,
            "batch": 1,
            "category": info["category"],
            "heroes": heroes,
            "body_family": HERO_BODY_FAMILY[primary_hero],
            "slot_ids": {str(s): lid for s in slot_nums},
            "design_module": module_res if module_exists else None,
            "planned_module_source": source_name,
            "studio_only": lid in studio_ids,
            "fit_notes": notes,
        })

    # --- 第2批 62 款（211..412） ---
    for board_num in range(1, 22):
        for row_num in (1, 2, 3):
            key = (board_num, row_num)
            if key not in b2_csv:
                continue
            lid = 200 + board_num * 10 + row_num
            info = rows[lid]
            csv_entries = b2_csv[key]
            # 校验 CSV 展示名与 designs.gd 名称一致
            names_in_csv = {e["展示名"] for e in csv_entries}
            assert info["name"] in names_in_csv, f"批次2名称不一致: {lid} {info['name']} vs {names_in_csv}"
            ref_imgs = []
            notes = []
            for e in csv_entries:
                if e["原图"] and e["原图"] not in ref_imgs:
                    ref_imgs.append(e["原图"])
                if e.get("复核说明") and e["复核说明"] not in notes:
                    notes.append(e["复核说明"])
            who_list = info["who"]
            primary_hero = HEROES[who_list[0]]
            heroes = [HEROES[w] for w in who_list]
            heroes_csv = csv_entries[0]["角色"]
            if lid in pine_slots:
                slot_nums = pine_slots[lid]
            else:
                slot_nums = INFERRED_ROW_SLOTS[lid]
            sp = make_slot_parts(slot_nums, primary_hero)
            customize_part_labels(sp, info["name"], info["category"])
            if lid == 353:
                sp[0]["label"] = "双人荔枝壳各自果壳主体（Nobi/Bobo 分别绑定，连枝另作联动道具）"
            rabbit_shared = lid not in ROW_RABBIT_NOT_SHARED and primary_hero in RABBIT_HEROES and len(heroes) == 1
            source_name = source_map.get(lid)
            module_exists = bool(source_name and (ROOT / "game" / "nobi_study" / "atelier" / f"{source_name}.gd").exists())
            board_rel = b2_data[board_num - 1]["image"]
            outfits.append({
                "id": f"outfit_{lid:03d}",
                "name": info["name"],
                "hero": primary_hero,
                "rabbit_shared": rabbit_shared,
                "slot_parts": sp,
                "palette": CURATED_ROW_PALETTES[lid],
                "ref_board": {
                    "source": "表情包衣橱-02",
                    "board": board_num,
                    "row": row_num,
                    "row_label": f"第{board_num:02d}板第{row_num}排",
                    "board_image": f"game/builds/表情包衣橱-02/{board_rel}",
                    "reference_images": [f"game/builds/表情包衣橱-02/{p}" for p in ref_imgs],
                    "source_character_label": heroes_csv,
                },
                "legacy_code": f"{lid}",
                "legacy_id": lid,
                "batch": 2,
                "category": info["category"],
                "heroes": heroes,
                "body_family": HERO_BODY_FAMILY[primary_hero],
                "slot_ids": {str(s): lid for s in slot_nums},
                "design_module": f"res://nobi_study/atelier/{source_name}.gd" if module_exists else None,
                "planned_module_source": source_name,
                "studio_only": lid in studio_ids,
                "fit_notes": notes,
            })

    # --- 冬装/圣诞装 10 款（FAMILY[20] 日常冬装 + FAMILY[21] 圣诞装） ---
    for set_kind, lid, category, row_label in [
        ("daily_winter", 20, "冬装", "下排"),
        ("christmas", 21, "圣诞装", "上排"),
    ]:
        for h_idx, hero in enumerate(HEROES):
            name = family[lid][h_idx]
            slot_nums = (winter_slots if lid == 20 else gala_slots).get(hero, [])
            sp = make_slot_parts(slot_nums, hero)
            customize_part_labels(sp, name, category)
            note = turn_notes.get((hero, name), "")
            fit = hero_fit.get(hero, "")
            fit_notes = [n for n in [note, f"通用适配：{fit}" if fit else ""] if n]
            pal = winter_palettes.get(hero, []) if lid == 20 else gala_palettes.get(hero, [])
            turn_img = f"game/builds/五小只服装转面-01/{hero}.png"
            outfits.append({
                "id": f"outfit_{lid:03d}_{hero.lower()}",
                "name": name,
                "hero": hero,
                "rabbit_shared": False,
                "slot_parts": sp,
                "palette": pal,
                "ref_board": {
                    "source": "五小只服装转面-01",
                    "board": 1,
                    "row": 2 if lid == 20 else 1,
                    "row_label": row_label,
                    "board_image": turn_img,
                    "reference_images": [
                        turn_img,
                        f"game/builds/五小只服装转面-01/原身/{hero}.png",
                        f"game/builds/五小只服装转面-01/设计底稿/{'日常冬装' if lid == 20 else '圣诞装'}.png",
                    ],
                    "modeling_handoff_doc": "game/builds/五小只服装转面-01/建模交接.md",
                    "hero_section": hero,
                },
                "legacy_code": f"{lid}:{hero}",
                "legacy_id": lid,
                "batch": "winter_christmas",
                "set_kind": set_kind,
                "category": category,
                "heroes": [hero],
                "body_family": HERO_BODY_FAMILY[hero],
                "slot_ids": {str(s): lid for s in slot_nums},
                "design_module": "res://nobi_study/winter_clothes.gd" if lid == 20 else "res://nobi_study/atelier/gala.gd",
                "planned_module_source": "winter_clothes" if lid == 20 else "gala",
                "studio_only": False,
                "fit_notes": fit_notes,
                "rabbit_shared_note": "角色专属设计款，不与其它角色共版；Nobi/Bobo/Bibi 同属兔系骨架，仅共享关节与骨骼绑定规范。"
                if hero in RABBIT_HEROES else "非兔系素体，不共用兔系版型。",
            })

    # 排序：批次1 -> 批次2 -> 冬装(20) -> 圣诞装(21)，各自按编号/角色序
    hero_order = {h: i for i, h in enumerate(HEROES)}

    def sort_key(o):
        b = o["batch"]
        if b == "winter_christmas":
            return (3 if o["legacy_id"] == 20 else 4, hero_order[o["hero"]])
        return (b, o["legacy_id"], 0)

    outfits.sort(key=sort_key)
    assert len(outfits) == 84, f"衣橱总数应为 84，实际 {len(outfits)}"
    assert len({o["id"] for o in outfits}) == 84, "衣橱 id 必须唯一"
    batch1_n = sum(1 for o in outfits if o["batch"] == 1)
    batch2_n = sum(1 for o in outfits if o["batch"] == 2)
    winter_n = sum(1 for o in outfits if o["batch"] == "winter_christmas")
    assert (batch1_n, batch2_n, winter_n) == (12, 62, 10)

    # 附加 legacy 造型编号 1–12 在圣诞 Demo 内的对应关系说明，便于旧存档映射核对
    return {
        "version": "0.5.0",
        "count": len(outfits),
        "breakdown": {
            "batch1_count": batch1_n,
            "batch2_count": batch2_n,
            "daily_winter_count": 5,
            "christmas_count": 5,
            "excluded_note": "FAMILY[22]（杏粉/雾蓝/蜂蜜/丁香/青苔毛衫，id=22）为开场默认薄毛衫，不计入 84 款升级清单，继续沿用 id=22。",
        },
        "conventions": {
            "id": "新标准清单唯一字符串 ID。批次1/2 为 outfit_<legacy_id 三位>；冬装/圣诞装 10 款因共享 legacy_id=20/21，追加 _<hero 小写> 后缀。",
            "legacy_code": "旧代码中的定位码：ROWS 款为字符串数字（如 '101'、'211'、'353'），可直接传给 wardrobe.change(slot, legacy_id)；FAMILY 20/21 款为 '<20|21>:<Hero>'，对应 wardrobe.change 时 5 个槽位均传 legacy_id（由模块 SLOTS 决定实际生成槽位）。",
            "legacy_id": "传给 game/nobi_study/wardrobe.gd 的 change(actor, slot, id) 的整数 id。slot_ids 给出该套服装实际有衣片的槽位 -> id 映射。",
            "slot_parts": "槽位定义沿用 wardrobe.gd PLACE：1=Coat(衣身, body关节)、2=Hat(画面左侧/-X 帽位, head关节)、3=Scarf(颈饰/围巾/斜挎包, body关节)、4=Bottom(下装, body关节)、5=HatRight(画面右侧/+X 帽位, head关节)。Yesbi 全部槽位改挂 root_joint（joint='root'）。未实装源码模块的款式槽位为美术推断值，建模时按版型确认。",
            "rabbit_shared": "true 表示该套服装主体版型可由 Nobi/Bobo/Bibi 兔系骨架直接共版（耳部小配饰挂点仍可微调）；false 表示角色专属设计、Banban/Yesbi 专属、双人款，或依赖特定耳型/毛色/包耳头罩/裹身轮廓而不宜直接共版。所有兔系角色均带 body_family='rabbit'。",
            "palette": "十六进制 sRGB 主配色（主色在前，含高光/暗部/点缀色）。id 20/21/211–223 取自现有 GDScript 实现常量，其余依据原图名称与复核说明核定。",
            "ref_board": "原画/转面参考图板定位（仓库相对路径）。batch 1 对应表情包衣橱-01 六张四面稿，batch 2 对应表情包衣橱-02 二十一板（CSV 图板/排 与 legacy_id=200+图板*10+排 一一对应），冬装/圣诞装对应五小只服装转面-01 各角色四面稿（上排圣诞装、下排日常冬装）。",
            "module_availability": "design_module 非 null 表示仓库中已有对应 GDScript 立体实现（当前仅 20、21、211–223 具备；22 开场毛衫在 knits.gd）。其余 planned_module_source 仅为 designs.gd 规划名，模型待 0.5.0 批产。",
        },
        "outfits": outfits,
    }


def build_material_palette() -> dict:
    mats = {}
    for key, display_name, _fn, rough_default, rough_range, normal_scale, uv_tile_m, base_hex, tintable, swatches, notes in MATERIAL_SPECS:
        mats[key] = {
            "display_name": display_name,
            "textures": {
                "albedo": f"res://art/textures/{key}_albedo.png",
                "normal": f"res://art/textures/{key}_normal.png",
                "roughness": f"res://art/textures/{key}_roughness.png",
            },
            "repo_files": {
                "albedo": f"game/art/textures/{key}_albedo.png",
                "normal": f"game/art/textures/{key}_normal.png",
                "roughness": f"game/art/textures/{key}_roughness.png",
            },
            "resolution": [TEX_SIZE, TEX_SIZE],
            "seamless": True,
            "base_color": base_hex,
            "palette": swatches,
            "metallic": 0.0,
            "roughness": rough_default,
            "roughness_range": rough_range,
            "normal_scale": normal_scale,
            "uv_tile_size_meters": [uv_tile_m, uv_tile_m],
            "tintable": tintable,
            "notes": notes,
        }
        if key == "frosted_glass":
            mats[key]["emission_color"] = "#F5C676"
            mats[key]["emission_energy_hint"] = 0.35
            mats[key]["alpha_hint"] = 0.90
        elif key == "knit_fabric":
            mats[key]["default_dye_examples"] = {
                "christmas_red": "#D52C43",
                "strawberry_pink": "#F6B6A9",
                "blueberry_blue": "#7FA2C7",
                "lilac": "#C09FE4",
                "sage_green": "#92B083",
            }

    return {
        "version": "0.5.0",
        "generator": "tools/build_shared_materials.py",
        "style": "Christmas Town stylized hand-painted PBR",
        "texture_size": [TEX_SIZE, TEX_SIZE],
        "channels": {
            "albedo": "RGB sRGB（Godot 导入默认开启 sRGB）",
            "normal": "RGB Linear，OpenGL 切线空间（+Y 向上），Godot 导入 normal_map",
            "roughness": "RGB Linear，取 R 通道（G/B 同值）",
        },
        "godot_material_hint": {
            "normal_enabled": True,
            "roughness_texture_channel": "roughness",
            "texture_filter": "线性 mipmap（像素风像素颗粒材质另议，本套为平滑手绘风格）",
            "uv1_triplanar_suggestion": "建筑与石路非统一 UV 模型可开启 triplanar，uv_tile_size_meters 给出建议世界尺寸",
        },
        "shared_swatches": {
            "christmas_red": "#D52C43",
            "wine_red": "#9A1D38",
            "pine_green": "#176C53",
            "cream_white": "#FFF3D9",
            "star_gold": "#FFC353",
            "night_navy": "#203559",
            "warm_wood": "#B97843",
            "snow_white": "#F3F7FC",
            "window_glow": "#F5C87E",
        },
        "materials": mats,
    }


# ---------------------------------------------------------------------------
# 自检
# ---------------------------------------------------------------------------

def verify_outputs(catalog: dict, palette: dict) -> list[str]:
    logs = []
    # 1) 21 张 PNG 全部存在、512x512、可解码、法线通道合法
    for key in palette["materials"]:
        for kind in ("albedo", "normal", "roughness"):
            rel = palette["materials"][key]["repo_files"][kind]
            p = ROOT / rel
            assert p.exists(), f"缺少贴图 {rel}"
            with Image.open(p) as im:
                im.load()
                assert im.size == (TEX_SIZE, TEX_SIZE), f"{rel} 尺寸错误 {im.size}"
                assert im.format == "PNG", f"{rel} 非 PNG"
                if kind == "normal":
                    arr = np.asarray(im, dtype=np.float32)
                    assert np.all(arr[..., 2] > 120), f"{rel} 法线 Z 通道异常"
        logs.append(f"PNG OK: {key}_albedo/normal/roughness 512x512 RGB")

    # 2) JSON 重新解析校验
    cat_reload = json.loads(OUTFIT_CATALOG_PATH.read_text(encoding="utf-8"))
    pal_reload = json.loads(MATERIAL_PALETTE_PATH.read_text(encoding="utf-8"))
    assert cat_reload["count"] == 84 and len(cat_reload["outfits"]) == 84
    assert set(pal_reload["materials"].keys()) == {m[0] for m in MATERIAL_SPECS}

    required_fields = {"id", "name", "hero", "rabbit_shared", "slot_parts", "palette", "ref_board", "legacy_code"}
    ids = set()
    for o in cat_reload["outfits"]:
        missing = required_fields - set(o.keys())
        assert not missing, f"{o.get('id')} 缺字段 {missing}"
        assert isinstance(o["id"], str) and o["id"] not in ids
        ids.add(o["id"])
        assert isinstance(o["name"], str) and o["name"]
        assert o["hero"] in HEROES
        assert isinstance(o["rabbit_shared"], bool)
        assert isinstance(o["slot_parts"], list) and len(o["slot_parts"]) >= 1
        for sp in o["slot_parts"]:
            assert sp["slot"] in (1, 2, 3, 4, 5)
        assert isinstance(o["palette"], list) and len(o["palette"]) >= 3
        for c in o["palette"]:
            assert re.fullmatch(r"#[0-9A-Fa-f]{6}", c), f"非法色值 {c}"
        assert isinstance(o["ref_board"], dict) and o["ref_board"].get("board_image")
        assert isinstance(o["legacy_code"], str) and o["legacy_code"]
        # 验证参考图板文件真实存在
        board_file = ROOT / o["ref_board"]["board_image"]
        assert board_file.exists(), f"参考图板不存在: {board_file}"

    logs.append(f"catalog.json OK: {len(ids)} 款唯一 ID（12 + 62 + 10），必填字段与参考图路径全部有效")
    return logs


def main() -> None:
    TEX_DIR.mkdir(parents=True, exist_ok=True)
    MATERIAL_PALETTE_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUTFIT_CATALOG_PATH.parent.mkdir(parents=True, exist_ok=True)

    for idx, (key, _name, fn, *_rest) in enumerate(MATERIAL_SPECS):
        col, normal, rough, _info = fn(TEX_SIZE, 20261225 + idx * 97)
        save_rgb(TEX_DIR / f"{key}_albedo.png", col)
        Image.fromarray(normal, mode="RGB").save(TEX_DIR / f"{key}_normal.png", format="PNG")
        rough_rgb = np.repeat(np.clip(rough * 255.0, 0, 255)[..., None], 3, axis=2)
        save_rgb(TEX_DIR / f"{key}_roughness.png", rough_rgb)
        print(f"[textures] {key}: albedo / normal / roughness 512x512 已生成")

    palette = build_material_palette()
    MATERIAL_PALETTE_PATH.write_text(json.dumps(palette, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[palette] 已写入 {MATERIAL_PALETTE_PATH.relative_to(ROOT)}（7 类材质参数）")

    catalog = build_catalog()
    OUTFIT_CATALOG_PATH.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[catalog] 已写入 {OUTFIT_CATALOG_PATH.relative_to(ROOT)}（{catalog['count']} 款）")

    logs = verify_outputs(catalog, palette)
    for line in logs:
        print("[verify]", line)
    print("[done] 全部资产产出与自检通过。")


if __name__ == "__main__":
    main()
