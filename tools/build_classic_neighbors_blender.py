# -*- coding: utf-8 -*-
"""
圣诞 Demo 六位经典常驻街坊动物（栗色小熊/赤狐/三花猫/大熊猫/垂耳犬/花栗鼠）Blender 5.2 无头建模脚本。

运行（仓库根目录，全程后台静音，不开窗口、不播放声音）：
  & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" ^
      --background --factory-startup --python-exit-code 1 --python tools/build_classic_neighbors_blender.py

默认产物（自包含 512x512 打包 PBR 底色/ORM/法线贴图 + 8 根标准骨骼）：
  game/art/creatures/neighbor_bear.glb      栗色小熊（栗香记店主气质：栗棕圆耳、奶杏吻、蜂蜜金莓条围巾 + 蔓越莓毛衣）
  game/art/creatures/neighbor_fox.glb       赤狐（奶白大围兜脸、尖耳深棕耳尖、白尖蓬松大尾、深咖小靴掌）
  game/art/creatures/neighbor_calico.glb    三花猫（奶白底、暖橘左斑 + 深棕右斑 + 脸颊一点橘不对称花斑、细长 J 形翘尾）
  game/art/creatures/neighbor_panda.glb     大熊猫（黑白分色、八字黑眼圈 + 双高光眼、黑圆耳黑四肢、圆胖体型）
  game/art/creatures/neighbor_dog.glb       垂耳犬（暖棕柔顺长垂耳、圆鼻 + 亲切笑嘴与粉小舌、一侧浅焦糖眼斑）
  game/art/creatures/neighbor_chipmunk.glb  花栗鼠（额头三栗纹、前低后高毛衣摆下露出背部棕色纵纹、鼓鼓奶颊囊与小门牙、蓬松松鼠尾）

坐标与约定：
  内部建模使用 canonical（Godot 轴向：X 右、Y 上、Z 前），写入 Blender 转为 (x, -z, y)，
  导出 export_yup=True 后为 Y-up、面向 +Z；统一缩放并平移使包围盒底面中心为 (0,0,0)，
  Blender 静息 minZ=0.000 且 glTF minY=0.000，目标身高按包围盒 Y 高度精确校准。
  每只 8 根骨骼：Root/Pelvis/Torso/Head/ArmL/ArmR/LegL/LegR（左在 -X，右在 +X）。
  尾巴与耳朵不设额外骨骼：耳朵权重归 Head（颈部平滑过渡），尾巴平滑绑定到 Torso/Pelvis。
  面数目标 2,800–3,200 三角形（硬验收区间 2,500–3,200）；贴图固定 512x512 PNG 打包内嵌。
可选参数（放在 -- 之后）：
  --out-dir <目录>       GLB 输出目录（默认 game/art/creatures）
  --report <报告.json>   另存质检报告（默认只打印，不写仓库额外文件）
  --render-dir <目录>    用 Cycles CPU 后台渲染每只四视图预览拼图（6 张）与六只合照到指定临时目录
  --count-only           只统计各模型分组三角形数与目标身高，不导出、不渲染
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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_neighbors_blender as base  # noqa: E402

IDX = base.IDX
GLOSS = base.GLOSS
DIRECT_UV = base.DIRECT_UV
UP = base.UP
TEX_SIZE = base.TEX_SIZE
to_bl = base.to_bl
MIN_TRIS = 2500
TARGET_MIN_TRIS = 2800
MAX_TRIS = 3200

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO_ROOT, "game", "art", "creatures")

BONE_NAMES = ["Root", "Pelvis", "Torso", "Head", "ArmL", "ArmR", "LegL", "LegR"]

# 各物种眼睛朝向（canonical 方向向量），几何眼球与脸谱黑眼圈/眼斑共用同一中心，保证零错位。
EYE_DIRS = {
    "bear": (0.32, 0.08, 1.0),
    "fox": (0.33, 0.09, 1.0),
    "calico": (0.33, 0.10, 1.0),
    "panda": (0.30, 0.075, 1.0),
    "dog": (0.33, 0.11, 1.0),
    "chipmunk": (0.32, 0.16, 1.0),
}


# =====================================================================
# 一、512x512 脸谱 PBR（沿用前 6 只的球面 UV 细绒底 + 柔雾腮红 + ORM/法线）
# =====================================================================

def build_classic_face_material(spec_key: str, kind: str):
    u = (np.arange(TEX_SIZE, dtype=np.float64) + 0.5) / TEX_SIZE
    v = (np.arange(TEX_SIZE, dtype=np.float64) + 0.5) / TEX_SIZE
    uu, vv = np.meshgrid(u, v)
    theta = uu * 2.0 * np.pi
    phi = (vv - 0.5) * np.pi
    x = np.sin(theta) * np.cos(phi)
    y = np.sin(phi)
    z = np.cos(theta) * np.cos(phi)
    ax = np.abs(x)
    front = base._np_smooth(0.06, 0.26, z)

    fur_noise = base.pnoise(uu, vv, 56, 14, 41) * 0.6 + base.pnoise(uu, vv, 112, 28, 43) * 0.4
    mottle = base.pnoise(uu, vv, 9, 9, 53)
    patch_n = base.pnoise(uu, vv, 14, 14, 61) - 0.5

    hx = base.hex_rgb
    blend = base._blend
    sm = base._np_smooth
    rough = np.full_like(uu, 0.85)

    en = Vector(EYE_DIRS[kind]).normalized()
    ex, ey = abs(en.x), en.y

    def blush(alpha, px=0.50, py=-0.12, col="F39C8D", wx=0.125, wy=0.075):
        nonlocal col_arr
        cm = np.exp(-(((ax - px) / wx) ** 2 + ((y - py) / wy) ** 2) * 1.6) * (z > 0.25)
        col_arr = blend(col_arr, hx(col), cm * alpha)

    if kind == "bear":
        base_hex = "C68762"
        cream_hex = "F7E2BC"
        col_arr = hx(base_hex) * (0.92 + 0.12 * fur_noise[..., None] + 0.05 * (mottle[..., None] - 0.5))
        # 额头暖金柔弧高光（呼应栗香记小熊画稿）
        crown_hi = np.exp(-(((ax / 0.42) ** 2 + ((y - 0.42) / 0.11) ** 2))) * front
        col_arr = blend(col_arr, hx("D89B68"), crown_hi * 0.30)
        # 吻部浅奶杏底色晕染（与 3D 奶杏吻同色系，边缘柔化无缝）
        mz = np.exp(-((x / 0.30) ** 2 + ((y + 0.24) / 0.22) ** 2) * 1.35) * front
        col_arr = blend(col_arr, hx(cream_hex), mz * 0.72)
        blush(0.50)

    elif kind == "fox":
        col_arr = hx("F2964C") * (0.93 + 0.11 * fur_noise[..., None])
        # 奶白大围兜：下巴最低，沿两侧脸颊斜挑上去的经典赤狐白脸弧
        chin_line = -0.085 + 0.50 * x * x
        bib = sm(chin_line + 0.028, chin_line - 0.028, y) * sm(0.90, 0.68, ax) * front
        col_arr = blend(col_arr, hx("FFF1DC"), bib)
        # 额头三道极淡的深橙短毛纹
        hair = (np.exp(-(x / 0.018) ** 2) * 0.7
                + np.exp(-((ax - 0.11) / 0.015) ** 2) * 0.5) * sm(0.24, 0.34, y) * sm(0.52, 0.42, y) * front
        col_arr = blend(col_arr, hx("C95E28"), hair * 0.38)
        blush(0.34, px=0.54, py=-0.04, col="F49A8B")

    elif kind == "calico":
        cream_base = hx("FFF5E7")
        col_arr = cream_base * (0.975 + 0.035 * fur_noise[..., None])
        # 不对称花斑：一侧暖橘大斑盖额/耳基/眼周上缘，另一侧深棕大斑，中央留奶白鼻梁通带
        orange_d = ((x + 0.40 + patch_n * 0.22) / 0.37) ** 2 + ((y - 0.36 + patch_n * 0.18) / 0.33) ** 2
        orange_m = sm(1.08, 0.90, orange_d) * sm(-0.055, -0.145, x) * front
        dark_d = ((x - 0.41 + patch_n * 0.20) / 0.36) ** 2 + ((y - 0.38 + patch_n * 0.18) / 0.31) ** 2
        dark_m = sm(1.08, 0.90, dark_d) * sm(0.055, 0.145, x) * front
        # 暖橘侧延伸到耳根的颊边暖斑 + 深棕侧脸颊一点橘
        cheek_spot = sm(1.12, 0.86, ((ax - 0.60 + patch_n * 0.1) / 0.105) ** 2 + ((y + 0.19) / 0.088) ** 2) * front
        orange_side = sm(0.0, -0.1, x)  # 仅在对侧脸（x>0 深棕侧）点一点橘
        cheek_orange = cheek_spot * orange_side
        col_arr = blend(col_arr, hx("EE9D50") * (0.96 + 0.06 * fur_noise[..., None]), orange_m)
        col_arr = blend(col_arr, hx("584038") * (0.95 + 0.07 * fur_noise[..., None]), dark_m)
        col_arr = blend(col_arr, hx("EE9D50"), cheek_orange * 0.96)
        blush(0.36, px=0.54, py=-0.13, col="F49E91")

    elif kind == "panda":
        white_col = hx("FFF9EF") * (0.985 + 0.025 * fur_noise[..., None])
        col_arr = white_col
        # 经典八字黑眼圈（大而圆润的斜挑椭圆，完整包住眼球并在四周留出宽黑边）
        dx = ax - (ex + 0.008)
        dy = y - (ey - 0.012)
        a = 0.32
        u_rot = dx * math.cos(a) - dy * math.sin(a)
        v_rot = dx * math.sin(a) + dy * math.cos(a)
        ed = np.sqrt((u_rot / 0.20) ** 2 + (v_rot / 0.265) ** 2) + patch_n * 0.04
        eye_patch = sm(1.04, 0.94, ed) * front
        patch_col = hx("33323A") * (0.96 + 0.06 * fur_noise[..., None])
        col_arr = blend(col_arr, patch_col, eye_patch)
        blush(0.42, px=0.58, py=-0.16, col="F4A193", wx=0.10, wy=0.065)
        rough = np.where(eye_patch > 0.5, 0.87, 0.84)

    elif kind == "dog":
        col_arr = hx("F6D397") * (0.95 + 0.075 * fur_noise[..., None])
        # 奶白下巴与嘴周浅奶底（与 3D 奶油吻相接）
        chin_line = -0.15 + 0.34 * x * x
        jaw = sm(chin_line + 0.03, chin_line - 0.03, y) * sm(0.82, 0.62, ax) * front
        col_arr = blend(col_arr, hx("FFF1D6"), jaw)
        # 一侧浅焦糖小狗眼斑（柔边椭圆，围绕眼球中心）
        ed = ((x + ex) / 0.175) ** 2 + ((y - (ey - 0.01)) / 0.20) ** 2 + patch_n * 0.12
        ep = sm(1.10, 0.84, ed) * front
        col_arr = blend(col_arr, hx("D59C5E") * (0.96 + 0.05 * fur_noise[..., None]), ep * 0.85)
        blush(0.42, px=0.51, py=-0.11, col="F09E8C")

    else:  # chipmunk
        col_arr = hx("D49659") * (0.93 + 0.11 * fur_noise[..., None])
        # 额头三道深栗柔纹（两端渐细，位置落在眼上方额头，不压眼）
        wobble = 0.008 * np.sin(y * 22.0)
        stripe_d = np.minimum(np.abs(ax + wobble), np.abs(ax - 0.205 + wobble))
        stripe_w = 0.020 * (1.0 - 0.45 * sm(0.42, 0.70, y)) * (0.7 + 0.3 * sm(0.28, 0.38, y))
        stripes = sm(stripe_w + 0.008, stripe_w - 0.008, stripe_d) * sm(0.27, 0.36, y) * sm(0.78, 0.66, y) * front
        col_arr = blend(col_arr, hx("5C3822"), stripes * 0.88)
        # 两团圆润奶杏颊底（平顶柔边圆斑落在鼓颊凸起上，中央留金棕鼻梁，绝不连成白胡子）
        cheek_d = np.sqrt(((ax - 0.53) / 0.155) ** 2 + ((y + 0.27) / 0.135) ** 2)
        cheek_m = sm(1.08, 0.86, cheek_d) * front
        col_arr = blend(col_arr, hx("F6DCB0"), cheek_m * 0.94)
        blush(0.36, px=0.53, py=-0.26, col="F09A86", wx=0.07, wy=0.048)

    h = fur_noise * 0.4
    dxn = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dyn = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx, ny = -dxn * 3.0, -dyn * 3.0
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm = np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1)
    orm = np.ones((TEX_SIZE, TEX_SIZE, 3), dtype=np.float64)
    orm[..., 1] = rough

    ib = base.make_packed_image(spec_key + "_FaceAlbedo512", col_arr, True)
    io = base.make_packed_image(spec_key + "_FaceORM512", orm, False)
    inrm = base.make_packed_image(spec_key + "_FaceNormal512", nrm, False)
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


# =====================================================================
# 二、造型辅助（圆润掌趾、贴面五官、耳朵、平滑权重）
# =====================================================================

def add_round_paw(mb, bone, side, wrist_center, paw_dir, slot, length=0.068, width=0.044, depth=0.038,
                  n=10, tag="paws", patch_slot=None):
    """圆润连指小掌：整片曲面微鼓三圆趾丘（不画尖叉爪），手腕深插袖口。"""
    wc = Vector(wrist_center)
    d = Vector(paw_dir).normalized()
    # 用局部基构建沿掌向延伸的圆润掌体（横截面轴向 = 掌向 d）
    rot = base.basis_from_z(d)
    # 截面轴：ux 横向（左右宽），uy 掌厚方向
    ux = Vector((1, 0, 0)) - d * d.x
    if ux.length_squared < 1e-6:
        ux = Vector((0, 0, 1)) - d * d.z
    ux.normalize()
    uy = d.cross(ux).normalized()
    sections = []
    prof = [
        (-0.010, 0.80, 0.82),  # 腕根收进袖口
        (0.18, 1.00, 0.96),
        (0.52, 1.06, 1.00),
        (0.84, 0.98, 0.90),
        (1.00, 0.76, 0.66),
    ]
    for t, wf, df in prof:
        c = wc + d * (length * t)
        sections.append((c, ux, uy, width * wf, depth * df))

    def mod(i, j, th):
        # 指尖端（靠外侧 i 大）轻微三圆趾起伏，幅度小保持圆润肉感
        tip_w = max(0.0, (i - 1.0) / 3.0)
        lobe = max(0.0, math.cos(th)) ** 2
        return 1.0 + 0.055 * tip_w * lobe * math.cos(th * 6.0)

    def sfn(i, j, pt):
        if patch_slot is not None and i >= 2 and (pt - wc).dot(ux) * side > width * 0.25:
            return patch_slot
        return slot

    mb.loft_sections(sections, n=n, bone=bone, slot=slot, tag=tag, slot_fn=sfn, mod_fn=mod)


def add_round_feet(mb, side, fx, foot_radii, leg_top_y, slot, n=12, sole_slot=None, tag="feet"):
    """平底贴地圆脚掌 + 同曲面脚背小腿（y=0 精确贴地，无尖爪，柔和趾丘）。"""
    fsec = []
    # (y, rx, rz, zc)
    rows = [
        (0.0, foot_radii[0] * 0.94, foot_radii[1] * 0.95, 0.018),
        (0.012, foot_radii[0], foot_radii[1], 0.020),
        (0.038, foot_radii[0] * 1.02, foot_radii[1] * 0.98, 0.020),
        (0.075, foot_radii[0] * 0.88, foot_radii[1] * 0.78, 0.012),
        (leg_top_y, foot_radii[0] * 0.72, foot_radii[1] * 0.60, 0.0),
    ]
    for y, rx, rz, zc in rows:
        fsec.append((Vector((fx, y, zc)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz))

    def toe_mod(i, j, th):
        front = max(0.0, math.cos(th)) ** 2
        amp = 0.0 if i == 0 else 0.045
        return 1.0 + amp * front * math.cos(th * 6.0)

    def sfn(i, j, pt):
        if sole_slot is not None and i == 0:
            return sole_slot
        return slot

    mb.loft_sections(fsec, n=n, bone="LegL" if side < 0 else "LegR", slot=slot, tag=tag,
                     slot_fn=sfn, mod_fn=toe_mod)


def add_muzzle_face(mb, mc, mr, nose_size=(0.022, 0.016, 0.015), nose_slot=GLOSS,
                    mouth_dx=0.58, mouth_rise=0.24, mouth_y=-0.22, nose_up=0.40,
                    tongue=False, buck_teeth=False, cat_w=False):
    """在 3D 吻椭球表面精确放置圆鼻、鼻高光、人中与笑弧；全部封闭圆头管避免开口接头黑斑。"""
    mc, mr = Vector(mc), Vector(mr)
    nose_dir = Vector((0.0, nose_up, 1.0))
    nose_p, nose_n = base.hsurf(mc, mr, nose_dir, out=0.0015)
    rot_n = base.basis_from_z(nose_n)
    mb.ellipsoid(nose_p, nose_size, n=10, k=3, bone="Head", slot=nose_slot, rot=rot_n, tag="nose")
    hl_p = nose_p + rot_n @ Vector((-nose_size[0] * 0.28, nose_size[1] * 0.30, nose_size[2] * 0.92))
    mb.ellipsoid(hl_p, (nose_size[0] * 0.30, nose_size[0] * 0.30, nose_size[0] * 0.24), n=6, k=2,
                 bone="Head", slot=IDX["white"], rot=rot_n, tag="nose")

    # 人中起点在鼻头下缘之外（nose_up - 0.20），底端接嘴心上方一点点
    mouth_join_y = mouth_y + 0.015
    nose_bot, _ = base.hsurf(mc, mr, Vector((0.0, nose_up - 0.20, 1.0)), out=0.003)
    mouth_j, _ = base.hsurf(mc, mr, Vector((0.0, mouth_join_y, 1.0)), out=0.0034)
    mb.tube([nose_bot, mouth_j], [0.0024, 0.0030], n=4, bone="Head", slot=GLOSS, tag="mouth")

    for side in (-1.0, 1.0):
        pts = []
        for t in (0.0, 0.33, 0.67, 1.0):
            if cat_w:
                dy = mouth_y + 0.025 - 0.03 * math.sin(math.pi * t) + mouth_rise * (t ** 2)
            else:
                dy = mouth_y + 0.025 + mouth_rise * (t ** 1.6)
            dx = side * mouth_dx * t
            p, _ = base.hsurf(mc, mr, Vector((dx, dy, 1.0)), out=0.0038)
            pts.append(p)
        mb.tube(pts, [0.0034, 0.0036, 0.0030, 0.0018], n=4, bone="Head", slot=GLOSS, tag="mouth")

    if tongue:
        # 小粉舌：上半截嵌进吻下缘、下半截微吐，位于笑弧正下方
        tp, tn = base.hsurf(mc, mr, Vector((0.0, mouth_y - 0.08, 1.0)), out=-0.004)
        trot = base.basis_from_z(tn)
        mb.ellipsoid(tp, (0.015, 0.020, 0.010), n=10, k=3, bone="Head", slot=IDX["pink"], rot=trot, tag="tongue")
    if buck_teeth:
        # 两颗整齐小门牙：紧贴嘴心下方、上沿抵住嘴线、下半颗露出吻面
        for sd in (-1.0, 1.0):
            bp, bn = base.hsurf(mc, mr, Vector((sd * 0.11, mouth_y - 0.11, 1.0)), out=0.0005)
            mb.ellipsoid(bp, (0.0075, 0.0115, 0.008), n=6, k=2, bone="Head", slot=IDX["white"],
                         rot=base.basis_from_z(bn), tag="teeth")


def add_pointy_ear(mb, root, u_dir, length, w_scale, nrm_dir, outer_slot, tip_slot, inner_slot, bone="Head"):
    """圆润尖耳（猫/狐）：外侧毛面在 t>0.64 换深色耳尖，内嵌奶油/粉内耳垫，圆钝不扎人。"""
    root = Vector(root)
    u = Vector(u_dir).normalized()
    nrm = Vector(nrm_dir)
    side = u.cross(nrm).normalized()
    n = side.cross(u).normalized()
    prof = [(0.0, 1.00, 1.00), (0.22, 1.08, 0.95), (0.46, 0.88, 0.80), (0.70, 0.60, 0.58),
            (0.90, 0.30, 0.32), (1.00, 0.07, 0.09)]
    rings = []
    n_rad = 10
    for t, wf, tf in prof:
        c = root + u * (length * t) + n * (0.010 * math.sin(math.pi * t))
        ring = []
        for j in range(n_rad):
            a = 2.0 * math.pi * j / n_rad
            p = c + side * (math.sin(a) * 0.048 * w_scale * wf) + n * (math.cos(a) * 0.028 * w_scale * tf)
            ring.append(p)
        rings.append(ring)

    def eslot(i, j, pt):
        # 耳尖段深棕
        return tip_slot if i >= 3 and tip_slot is not None else outer_slot

    mb.loft(rings, n_rad, bone, outer_slot, tag="ears", slot_fn=eslot if tip_slot is not None else None)
    # 内耳浅凹色垫贴在耳片前下方
    ic = root + u * (length * 0.38) + n * (0.025 * w_scale)
    mb.ellipsoid(ic, (0.024 * w_scale, length * 0.24, 0.008), n=8, k=3, bone=bone, slot=inner_slot,
                 rot=base.basis_from_z(n, y_hint=u), tag="ear_inner")


def add_sparkle_eyes(mb, hc, hr, eye_dir_pair, size=(0.022, 0.026, 0.017), hl2=True, out=0.004):
    """豆豆眼 + 大高光（可带第二颗小高光，熊猫黑眼圈里更亮）。"""
    for d in eye_dir_pair:
        surf, n = base.hsurf(hc, hr, d, out=out)
        basis = base.basis_from_z(n)
        mb.ellipsoid(surf, size, n=10, k=4, bone="Head", slot=GLOSS, rot=basis, tag="eyes")
        hl1 = surf + basis @ Vector((-size[0] * 0.28, size[1] * 0.32, size[2] * 0.92))
        mb.ellipsoid(hl1, (size[0] * 0.34, size[0] * 0.34, size[0] * 0.28), n=6, k=2, bone="Head",
                     slot=IDX["white"], rot=basis, tag="eyes")
        if hl2:
            hl2p = surf + basis @ Vector((size[0] * 0.30, -size[1] * 0.28, size[2] * 0.92))
            mb.ellipsoid(hl2p, (size[0] * 0.19, size[0] * 0.19, size[0] * 0.22), n=6, k=2, bone="Head",
                         slot=IDX["white"], rot=basis, tag="eyes")


def bezier_tail(mb, ctrl, n_pts, n_rad, rad_fn, slot_fn, bone="TailPart", tag="tail", up_hint=UP):
    pts = [base.bezier(*[Vector(c) for c in ctrl], i / (n_pts - 1)) for i in range(n_pts)]
    rads = [rad_fn(i / (n_pts - 1)) for i in range(n_pts)]
    mb.tube(pts, rads, n=n_rad, bone=bone, slot=IDX["fur"], tag=tag, up_hint=up_hint,
            squash=1.0, slot_fn=slot_fn)
    return pts


# =====================================================================
# 三、8 骨骨架（Root/Pelvis/Torso/Head/ArmL/ArmR/LegL/LegR）与平滑蒙皮
# =====================================================================

def make_bone_spec(rig):
    hip_y, neck_y, crown_y = rig["hip_y"], rig["neck_y"], rig["crown_y"]
    sh_x, sh_y, sh_z = rig["shoulder"]
    wr_x, wr_y, wr_z = rig["wrist"]
    ft_x, ft_top_y, ft_z = rig["foot"]
    return [
        ("Root", None, (0.0, 0.0, 0.0), (0.0, max(0.10, hip_y * 0.6), 0.0)),
        ("Pelvis", "Root", (0.0, hip_y, 0.0), (0.0, hip_y + (neck_y - hip_y) * 0.32, 0.0)),
        ("Torso", "Pelvis", (0.0, hip_y + 0.035, 0.0), (0.0, neck_y, 0.0)),
        ("Head", "Torso", (0.0, neck_y, 0.0), (0.0, crown_y, 0.0)),
        ("ArmL", "Torso", (-sh_x, sh_y, sh_z), (-wr_x, wr_y, wr_z)),
        ("ArmR", "Torso", (sh_x, sh_y, sh_z), (wr_x, wr_y, wr_z)),
        ("LegL", "Pelvis", (-ft_x, ft_top_y, ft_z), (-ft_x, 0.02, ft_z + 0.06)),
        ("LegR", "Pelvis", (ft_x, ft_top_y, ft_z), (ft_x, 0.02, ft_z + 0.06)),
    ]


def _wmap_add(d, name, w):
    if w > 1e-4:
        d[name] = d.get(name, 0.0) + w


def compute_vertex_weights(mb: MeshBuilderAlias, lm: dict, rig_norm: dict):
    """lm: 归一化后的关键位（hip_y/neck_y/sh_y/wr_y/hem_y/tail_root_y 等）。"""
    out = []
    sh_y = lm["sh_y"]
    wr_y = lm["wr_y"]
    leg_top = lm["leg_top_y"]
    hip_y = lm["hip_y"]
    neck_y = lm["neck_y"]
    hem_y = lm["hem_y"]
    tail_root_y = lm["tail_root_y"]
    for i, p in enumerate(mb.verts):
        label = mb.vbone[i]
        w = {}
        if label == "Head":
            t = base.smoothstep(neck_y - 0.025, neck_y + 0.035, p.y)
            _wmap_add(w, "Head", t)
            _wmap_add(w, "Torso", 1.0 - t)
        elif label in ("ArmL", "ArmR"):
            ab = "ArmL" if label == "ArmL" else "ArmR"
            t = max(0.0, min(1.0, (sh_y - p.y) / max(0.05, sh_y - wr_y + 0.05)))
            wa = 0.78 + 0.22 * t
            _wmap_add(w, ab, wa)
            _wmap_add(w, "Torso", 1.0 - wa)
        elif label in ("LegL", "LegR"):
            lb = "LegL" if label == "LegL" else "LegR"
            t = max(0.0, min(1.0, (leg_top - p.y) / max(0.05, leg_top - 0.03)))
            wl = 0.80 + 0.20 * t
            _wmap_add(w, lb, wl)
            _wmap_add(w, "Pelvis", 1.0 - wl)
        elif label == "NeckPart":
            t = base.smoothstep(neck_y - 0.08, neck_y + 0.02, p.y)
            wh = 0.55 * t
            _wmap_add(w, "Head", wh)
            _wmap_add(w, "Torso", 1.0 - wh)
        elif label == "TailPart":
            t = base.smoothstep(tail_root_y - 0.05, tail_root_y + 0.14, p.y)
            wt = 0.72 + 0.28 * t
            _wmap_add(w, "Torso", wt)
            _wmap_add(w, "Pelvis", 1.0 - wt)
        else:  # Torso 及默认
            t = base.smoothstep(hip_y - 0.02, hip_y + 0.09, p.y)
            w_pel = 1.0 - t
            w_tor = t
            # 下摆最底一圈给 Root 少量权重，保证 Root 顶点组非空且稳住毛衣下摆
            if p.y < hem_y + 0.025:
                _wmap_add(w, "Root", 0.12)
                w_pel *= 0.88
                w_tor *= 0.88
            _wmap_add(w, "Pelvis", w_pel)
            _wmap_add(w, "Torso", w_tor)
        s = sum(w.values())
        out.append({k: v / s for k, v in w.items()})
    return out


MeshBuilderAlias = base.MeshBuilder


def normalize_and_create_rig(mb, bone_spec, target_height: float, spec_key: str, rig):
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
        hp, tp = xf(Vector(h)), xf(Vector(t))
        if (tp - hp).length < 0.01:
            tp = hp + Vector((0, 0.05, 0))
        shifted_bones.append((name, parent, to_bl(hp), to_bl(tp)))

    lm = {
        "hip_y": xf(Vector((0, rig["hip_y"], 0))).y,
        "neck_y": xf(Vector((0, rig["neck_y"], 0))).y,
        "sh_y": xf(Vector((0, rig["shoulder"][1], 0))).y,
        "wr_y": xf(Vector((0, rig["wrist"][1], 0))).y,
        "leg_top_y": xf(Vector((0, rig["foot"][1], 0))).y,
        "hem_y": xf(Vector((0, rig["hem_y"], 0))).y,
        "tail_root_y": xf(Vector(rig["tail_root"])).y,
    }
    weights = compute_vertex_weights(mb, lm, rig)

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
    return arm_obj, weights


# =====================================================================
# 四、六位经典街坊独立建模
# =====================================================================

def common_pal(fur, dark, cream, white, accent, pink, ear, hoof,
               cloth, cloth_dark, scarf, scarf_alt, mark, horn="D8B88A"):
    return base.common_palette(
        fur=fur, dark=dark, cream=cream, white=white, accent=accent, pink=pink, ear=ear, horn=horn,
        hoof=hoof, cloth=cloth, cloth_dark=cloth_dark, scarf=scarf, scarf_alt=scarf_alt,
        beak="E89A3C", quill=dark, mark=mark,
    )


def add_hem_sweater(mb, rows, n=20, main=IDX["cloth"], hem=IDX["cloth_dark"], stripe=IDX["cream"], tag="clothes"):
    """标准毛衣身：下摆罗纹 + 第 2 道细提花条。末两环为收进颈柱内的领口内塞圈，绝不穿出围巾。"""
    secs = [(Vector((x, y, z)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz) for y, x, z, rx, rz in rows]
    m = len(rows)

    def slot_fn(i, j, pt):
        if i == 0:
            return hem
        if i == 2 and m >= 8 and stripe is not None:
            return stripe
        return main

    mb.loft_sections(secs, n=n, bone="Torso", slot=main, tag=tag, slot_fn=slot_fn)


def collar_neck_params(scarf_y, scarf_rx, thickness):
    """围巾内孔半径 R_in 与贴合的颈柱半径 r_neck（颈柱略小于内孔 3mm，不擦围巾内壁）。"""
    r_in = scarf_rx - thickness
    return r_in - 0.004, r_in - 0.012


def fit_sweater_collar(rows, scarf_y, thickness, neck_r):
    """保留围巾下沿以下的肩胸行，再补两圈在围巾下沿之下收进颈柱的闭合领圈（零穿围巾黑点）。"""
    y_keep = scarf_y - 0.048
    kept = [r for r in rows if r[0] < y_keep - 0.012]
    # 最后一行肩胸（在围巾下沿正下方）
    last = rows[len(kept) - 1] if kept else rows[0]
    sh_rx, sh_rz = last[3] * 0.94, last[4] * 0.94
    kept.append((y_keep, 0.0, 0.0, sh_rx, sh_rz))
    # 顶圈收小塞进颈柱内部，高度低于围巾最底缘
    plug_r = min(neck_r - 0.012, sh_rx * 0.6)
    kept.append((scarf_y - thickness * 0.90 - 0.006, 0.0, 0.0, plug_r, plug_r * 0.92))
    return kept


def add_winter_scarf(mb, sweater_rows, y, rx, rz, thickness, hang_side=1, main_slot=None, alt_slot=None, droop=0.012):
    """圆润 8 边形截面针织围脖 + 垂在毛衣前片外侧的宽围巾尾（两道横条纹 + 4 根粗穗），不埋进毛衣、不像领带。"""
    main_slot = IDX["scarf"] if main_slot is None else main_slot
    alt_slot = IDX["scarf_alt"] if alt_slot is None else alt_slot
    n_loop, n_cross = 20, 8
    rings = []
    for i in range(n_loop):
        phi = 2.0 * math.pi * i / n_loop
        front = max(0.0, math.cos(phi))
        lc = Vector((rx * math.sin(phi), y - droop * front, rz * math.cos(phi)))
        outward = Vector((math.sin(phi), 0.0, math.cos(phi))).normalized()
        ring = []
        for j in range(n_cross):
            beta = 2.0 * math.pi * j / n_cross
            p = lc + outward * (math.cos(beta) * thickness) + UP * (math.sin(beta) * thickness * 0.92)
            ring.append(p)
        rings.append(ring)

    # 围脖外上侧面一圈对比细提花（j=0 为外侧偏上环带，正面背面都能看见一圈织纹）
    def loop_slot(i, j, pt):
        return alt_slot if j == 0 else main_slot

    mb.loft(rings, n_cross, "Torso", main_slot, tag="scarf", closed=True, slot_fn=loop_slot)

    # 毛衣前表面 z 插值（按椭圆截面估算给定 x,y 处的前片高度）
    sr = sorted(sweater_rows, key=lambda r: r[0])

    def front_z_at(xq, yq):
        if yq <= sr[0][0]:
            _, _, _, rx0, rz0 = sr[0]
        elif yq >= sr[-1][0]:
            _, _, _, rx0, rz0 = sr[-1]
        else:
            for k in range(len(sr) - 1):
                if sr[k][0] <= yq <= sr[k + 1][0]:
                    t = (yq - sr[k][0]) / max(1e-6, sr[k + 1][0] - sr[k][0])
                    rx0 = sr[k][3] * (1 - t) + sr[k + 1][3] * t
                    rz0 = sr[k][4] * (1 - t) + sr[k + 1][4] * t
                    break
        f = math.sqrt(max(0.12, 1.0 - (xq / max(1e-4, rx0)) ** 2))
        return rz0 * f

    hx0 = hang_side * (rx * 0.42)
    n_sec = 7
    sec_list = []
    for i in range(n_sec):
        t = i / (n_sec - 1)
        yy = y - 0.006 - 0.165 * t
        xx = hx0 + hang_side * (0.010 * t)
        if i == 0:
            zz = rz * 0.80  # 顶端埋入围脖前圈体内
            hw, hd = 0.028, 0.010
        else:
            # 中段起贴在毛衣前片外表面（背部浅嵌 3mm、正面鼓出 ~13mm）
            fz = front_z_at(xx, yy)
            zz = fz + 0.007
            hw = 0.033 + 0.002 * math.sin(math.pi * t)
            hd = 0.011
        sec_list.append((Vector((xx, yy, zz)), Vector((1, 0, 0)), Vector((0, 0, 1)), hw, hd))

    def end_slot(i, j, pt):
        # 尾端两道横向奶白提花条（横向环带，不再纵向像领带）
        return alt_slot if i in (4,) else main_slot

    mb.loft_sections(sec_list, n=8, bone="Torso", slot=main_slot, tag="scarf_end", slot_fn=end_slot)

    # 底端 4 根圆润粗穗（短圆管，不露尖针）
    bottom_c = sec_list[-1][0]
    for f in range(4):
        off = (f - 1.5) * 0.016
        p0 = bottom_c + Vector((off, 0.005, 0.002))
        p1 = bottom_c + Vector((off + hang_side * 0.002, -0.026 - 0.003 * (f % 2), 0.004))
        mb.tube([p0, p1], [0.0055, 0.0042], n=5, bone="Torso", slot=alt_slot, tag="scarf_end", up_hint=Vector((0, 0, 1)))


def add_sleeve_pair(mb, arms, n=10, main=IDX["cloth"], cuff=IDX["cloth_dark"]):
    """arms: [(side(-1/1), [(x,y,z,r), ...]), ...]"""
    for s, pts in arms:
        bone = "ArmL" if s < 0 else "ArmR"
        base.add_sleeves(mb, [(bone, pts)], n=n, main_slot=main, cuff_slot=cuff)


# ---------------------------------------------------------------------
# 1 栗色小熊（栗香记店主）：1.08m
# ---------------------------------------------------------------------

def build_bear():
    key = "neighbor_bear"
    pal = common_pal(
        fur="C68762", dark="81523D", cream="F7E2BC", white="FFFBF2", accent="A66838", pink="F09E8F",
        ear="E6B883", hoof="81523D", cloth="9E4439", cloth_dark="742B24", scarf="E4A843",
        scarf_alt="B84247", mark="5B3422",
    )
    mb = MeshBuilderAlias()
    mb.face_kind = "bear"

    # 圆胖蔓越莓针织毛衣 + 奶杏提花条 + 蜂蜜金围巾（配莓果红细条，呼应栗香记店主）
    sy, srx, sth = 0.515, 0.156, 0.034
    nr0, nr1 = collar_neck_params(sy, srx, sth)
    sw_rows = fit_sweater_collar([
        (0.14, 0.0, 0.0, 0.205, 0.178), (0.15, 0.0, 0.0, 0.222, 0.192),
        (0.185, 0.0, 0.0, 0.232, 0.20), (0.25, 0.0, 0.0, 0.236, 0.202),
        (0.32, 0.0, 0.0, 0.234, 0.20), (0.39, 0.0, 0.0, 0.22, 0.188),
        (0.44, 0.0, 0.0, 0.196, 0.168),
    ], sy, sth, nr1)
    add_hem_sweater(mb, sw_rows, n=20, stripe=IDX["cream"])
    base.add_buttons(mb, [(0.0, 0.235, 0.205), (0.0, 0.32, 0.203)], radius=0.012, slot=IDX["horn"])
    base.add_neck(mb, 0.43, 0.62, nr0, nr0 * 0.90, IDX["fur"], bone="NeckPart")
    add_winter_scarf(mb, sw_rows, y=sy, rx=srx, rz=0.142, thickness=sth, hang_side=1,
                     main_slot=IDX["scarf"], alt_slot=IDX["scarf_alt"], droop=0.014)

    hc = Vector((0.0, 0.665, 0.022))
    hr = Vector((0.206, 0.160, 0.186))
    mb.ellipsoid(hc, hr, n=26, k=9, bone="Head", slot=DIRECT_UV, tag="head")
    # 奶杏圆鼓吻（与脸谱奶油晕染同色）
    mc, _ = base.hsurf(hc, hr, Vector((0.0, -0.24, 1.0)), out=-0.010)
    mr = Vector((0.080, 0.056, 0.052))
    mb.ellipsoid(mc, mr, n=14, k=4, bone="Head", slot=IDX["cream"], tag="muzzle")
    add_muzzle_face(mb, mc, mr, nose_size=(0.022, 0.016, 0.015), nose_up=0.40, mouth_dx=0.58,
                    mouth_rise=0.23, mouth_y=-0.22)
    ed = EYE_DIRS["bear"]
    add_sparkle_eyes(mb, hc, hr, [Vector((-ed[0], ed[1], ed[2])), Vector(ed)], size=(0.022, 0.026, 0.017), hl2=False)

    # 圆熊耳：暖棕外耳 + 浅杏内耳（ear 槽为 fur_soft 绒面）
    for s in (-1.0, 1.0):
        ec = Vector((s * 0.156, 0.792, 0.012))
        nrm = Vector((s * 0.42, 0.34, 0.84)).normalized()
        rot = base.basis_from_z(nrm)
        mb.ellipsoid(ec, (0.056, 0.058, 0.028), n=14, k=5, bone="Head", slot=IDX["accent"], rot=rot, tag="ears")
        mb.ellipsoid(ec + nrm * 0.019, (0.033, 0.034, 0.012), n=10, k=4, bone="Head", slot=IDX["ear"], rot=rot, tag="ear_inner")

    # 袖子与圆润连指小掌（深栗棕掌）
    arms = []
    for s in (-1.0, 1.0):
        pts = [(s * 0.19, 0.44, 0.012, 0.058), (s * 0.228, 0.40, 0.038, 0.055),
               (s * 0.248, 0.355, 0.064, 0.049), (s * 0.255, 0.335, 0.078, 0.045)]
        arms.append((s, pts))
    add_sleeve_pair(mb, arms, n=10)
    for s in (-1.0, 1.0):
        bone = "ArmL" if s < 0 else "ArmR"
        add_round_paw(mb, bone, s, Vector((s * 0.255, 0.338, 0.080)), Vector((s * 0.08, -0.82, 0.56)),
                      IDX["dark"], length=0.066, width=0.043, depth=0.037)

    for s in (-1.0, 1.0):
        add_round_feet(mb, s, s * 0.096, (0.060, 0.086), 0.155, IDX["dark"], n=12)

    # 短圆小熊尾（露出毛衣后摆之外，平齐圆球）
    mb.ellipsoid(Vector((0.0, 0.215, -0.205)), (0.044, 0.042, 0.042), n=12, k=4,
                 bone="TailPart", slot=IDX["fur"], tag="tail")

    rig = dict(hip_y=0.24, neck_y=0.50, crown_y=0.85, shoulder=(0.19, 0.44, 0.012), wrist=(0.255, 0.335, 0.08),
               foot=(0.096, 0.155, 0.02), hem_y=0.14, tail_root=(0, 0.21, -0.19))
    return key, pal, mb, rig, 1.08


# ---------------------------------------------------------------------
# 2 赤狐：1.05m，蓬松白尖大尾 + 尖耳 + 奶白大围兜
# ---------------------------------------------------------------------

def build_fox():
    key = "neighbor_fox"
    pal = common_pal(
        fur="F2964C", dark="4D3026", cream="FFF1DC", white="FFF8EC", accent="DF7A36", pink="F29C8E",
        ear="F8D8B6", hoof="4D3026", cloth="336F6D", cloth_dark="234E4D", scarf="D99B38",
        scarf_alt="FAF0DA", mark="7C4326",
    )
    mb = MeshBuilderAlias()
    mb.face_kind = "fox"

    sy, srx, sth = 0.506, 0.14, 0.031
    nr0, nr1 = collar_neck_params(sy, srx, sth)
    sw_rows = fit_sweater_collar([
        (0.135, 0.0, 0.0, 0.170, 0.148), (0.145, 0.0, 0.0, 0.186, 0.162),
        (0.18, 0.0, 0.0, 0.196, 0.17), (0.25, 0.0, 0.0, 0.198, 0.172),
        (0.33, 0.0, 0.0, 0.192, 0.166), (0.40, 0.0, 0.0, 0.178, 0.155),
        (0.435, 0.0, 0.0, 0.164, 0.144),
    ], sy, sth, nr1)
    add_hem_sweater(mb, sw_rows, n=20, stripe=IDX["cream"])
    base.add_buttons(mb, [(0.0, 0.23, 0.175), (0.0, 0.32, 0.17)], radius=0.010, slot=IDX["horn"])
    base.add_neck(mb, 0.42, 0.61, nr0, nr0 * 0.90, IDX["fur"], bone="NeckPart")
    add_winter_scarf(mb, sw_rows, y=sy, rx=srx, rz=0.13, thickness=sth, hang_side=-1,
                     main_slot=IDX["scarf"], alt_slot=IDX["scarf_alt"], droop=0.012)

    hc = Vector((0.0, 0.655, 0.026))
    hr = Vector((0.186, 0.150, 0.180))

    def fox_deform(lp, d):
        # 下颌前吻略前送收窄，两侧颊毛在网格内轮廓微微外扩（不另贴外凸毛块）
        snout = max(0.0, d.z) * max(0.0, -d.y + 0.28)
        cheek = max(0.0, 1.0 - abs(d.y + 0.18) * 3.0) * abs(d.x) * 0.10
        return Vector((lp.x * (1.0 - 0.14 * snout + cheek), lp.y - 0.006 * snout, lp.z + 0.024 * snout))

    mb.ellipsoid(hc, hr, n=22, k=8, bone="Head", slot=DIRECT_UV, deform_fn=fox_deform, tag="head")
    mc, _ = base.hsurf(hc, hr, Vector((0.0, -0.25, 1.0)), out=-0.008)
    mc.z += 0.014
    mr = Vector((0.068, 0.048, 0.050))
    mb.ellipsoid(mc, mr, n=14, k=4, bone="Head", slot=IDX["cream"], tag="muzzle")
    add_muzzle_face(mb, mc, mr, nose_size=(0.021, 0.015, 0.015), nose_up=0.42, mouth_dx=0.56,
                    mouth_rise=0.22, mouth_y=-0.22)
    ed = EYE_DIRS["fox"]
    add_sparkle_eyes(mb, hc, hr, [Vector((-ed[0], ed[1], ed[2])), Vector(ed)], size=(0.021, 0.025, 0.016), hl2=False)

    # 尖耳（深巧克力耳尖 + 奶油内耳）
    for s in (-1.0, 1.0):
        add_pointy_ear(mb, Vector((s * 0.112, 0.768, 0.012)), Vector((s * 0.26, 1.0, -0.04)),
                       length=0.205, w_scale=1.12, nrm_dir=Vector((s * 0.1, 0.06, 1.0)),
                       outer_slot=IDX["fur"], tip_slot=IDX["dark"], inner_slot=IDX["ear"])

    # 招牌蓬松大白尖尾：向后垂弯再高高蓬起，白尖占末端约 36%
    def tail_r(t):
        r = 0.056 + 0.042 * math.sin(math.pi * min(1.0, t * 1.12))
        if t > 0.80:
            r *= math.sqrt(max(0.05, 1.0 - ((t - 0.80) / 0.20) ** 2))
        return (r, r * 0.94)

    def tail_slot(i, j, pt):
        t = (i + 0.5) / 15.0
        return IDX["white"] if t >= 0.64 else IDX["fur"]

    bezier_tail(mb, [(0.0, 0.235, -0.155), (0.02, 0.15, -0.36), (0.07, 0.43, -0.52), (0.055, 0.575, -0.35)],
                n_pts=16, n_rad=12, rad_fn=tail_r, slot_fn=tail_slot)

    arms = []
    for s in (-1.0, 1.0):
        arms.append((s, [(s * 0.172, 0.43, 0.012, 0.052), (s * 0.208, 0.39, 0.036, 0.05),
                         (s * 0.228, 0.348, 0.062, 0.044), (s * 0.234, 0.328, 0.074, 0.041)]))
    add_sleeve_pair(mb, arms, n=9)
    for s in (-1.0, 1.0):
        bone = "ArmL" if s < 0 else "ArmR"
        add_round_paw(mb, bone, s, Vector((s * 0.234, 0.33, 0.075)), Vector((s * 0.06, -0.84, 0.54)),
                      IDX["dark"], length=0.062, width=0.039, depth=0.034)

    # 赤狐深咖小靴袜腿（裤摆下露出一截深毛，圆脚掌贴地）
    for s in (-1.0, 1.0):
        add_round_feet(mb, s, s * 0.09, (0.052, 0.078), 0.15, IDX["dark"], n=10)

    rig = dict(hip_y=0.23, neck_y=0.495, crown_y=0.85, shoulder=(0.172, 0.43, 0.012), wrist=(0.234, 0.328, 0.075),
               foot=(0.09, 0.15, 0.02), hem_y=0.135, tail_root=(0, 0.235, -0.155))
    return key, pal, mb, rig, 1.05


# ---------------------------------------------------------------------
# 3 三花猫：0.96m，奶白底不对称橘/深棕花斑 + 细长翘尾
# ---------------------------------------------------------------------

def build_calico():
    key = "neighbor_calico"
    pal = common_pal(
        fur="FFF5E7", dark="584038", cream="FAF0E2", white="FFFBF5", accent="EE9D50", pink="EE8F97",
        ear="F2A7AD", hoof="D8C4AC", cloth="AE454A", cloth_dark="7D2F35", scarf="3E6E68",
        scarf_alt="F8EBD4", mark="544344",
    )
    mb = MeshBuilderAlias()
    mb.face_kind = "calico"

    sy, srx, sth = 0.488, 0.132, 0.029
    nr0, nr1 = collar_neck_params(sy, srx, sth)
    sw_rows = fit_sweater_collar([
        (0.13, 0.0, 0.0, 0.162, 0.14), (0.14, 0.0, 0.0, 0.178, 0.154),
        (0.175, 0.0, 0.0, 0.188, 0.162), (0.24, 0.0, 0.0, 0.19, 0.164),
        (0.31, 0.0, 0.0, 0.186, 0.16), (0.375, 0.0, 0.0, 0.172, 0.15),
        (0.415, 0.0, 0.0, 0.156, 0.136),
    ], sy, sth, nr1)
    add_hem_sweater(mb, sw_rows, n=20, stripe=IDX["cream"])
    base.add_buttons(mb, [(0.0, 0.22, 0.167), (0.0, 0.305, 0.163)], radius=0.009, slot=IDX["horn"])
    base.add_neck(mb, 0.40, 0.59, nr0, nr0 * 0.90, IDX["fur"], bone="NeckPart")
    add_winter_scarf(mb, sw_rows, y=sy, rx=srx, rz=0.121, thickness=sth, hang_side=1,
                     main_slot=IDX["scarf"], alt_slot=IDX["scarf_alt"], droop=0.012)

    hc = Vector((0.0, 0.628, 0.022))
    hr = Vector((0.172, 0.146, 0.162))
    mb.ellipsoid(hc, hr, n=22, k=8, bone="Head", slot=DIRECT_UV, tag="head")
    mc, _ = base.hsurf(hc, hr, Vector((0.0, -0.26, 1.0)), out=-0.008)
    mr = Vector((0.060, 0.042, 0.040))
    mb.ellipsoid(mc, mr, n=14, k=4, bone="Head", slot=IDX["cream"], tag="muzzle")
    add_muzzle_face(mb, mc, mr, nose_size=(0.016, 0.011, 0.011), nose_slot=IDX["pink"], nose_up=0.42,
                    mouth_dx=0.64, mouth_rise=0.22, mouth_y=-0.22, cat_w=True)

    # 猫胡须：每侧三根细弧管向后外弯（mark 柔面材质）
    for s in (-1.0, 1.0):
        for k in range(3):
            w0 = Vector((s * 0.056, 0.578 - 0.010 * k, mc.z + 0.032))
            w1 = Vector((s * 0.102, 0.584 - 0.016 * k, mc.z + 0.020 - 0.006 * k))
            w2 = Vector((s * 0.140, 0.598 - 0.022 * k, mc.z + 0.000 - 0.012 * k))
            mb.tube([w0, w1, w2], [0.0024, 0.0020, 0.0009], n=3, bone="Head", slot=IDX["mark"],
                    tag="whiskers")

    ed = EYE_DIRS["calico"]
    add_sparkle_eyes(mb, hc, hr, [Vector((-ed[0], ed[1], ed[2])), Vector(ed)], size=(0.021, 0.025, 0.016), hl2=False)

    # 双耳异色：左（-X）暖橘、右（+X）深棕，粉内耳
    for s in (-1.0, 1.0):
        outer = IDX["accent"] if s < 0 else IDX["dark"]
        add_pointy_ear(mb, Vector((s * 0.104, 0.744, 0.012)), Vector((s * 0.28, 1.0, -0.03)),
                       length=0.165, w_scale=1.05, nrm_dir=Vector((s * 0.1, 0.06, 1.0)),
                       outer_slot=outer, tip_slot=None, inner_slot=IDX["pink"])

    # 细长翘尾：细长 J 形从臀后高高翘起，奶白底带橘斑与深棕尾尖
    tpts_count = 15

    def cat_tail_r(t):
        r = 0.027 + 0.006 * math.sin(math.pi * t)
        if t > 0.84:
            r *= math.sqrt(max(0.06, 1.0 - ((t - 0.84) / 0.16) ** 2))
        return (r, r)

    def cat_tail_slot(i, j, pt):
        t = (i + 0.5) / (tpts_count - 1)
        if t >= 0.76:
            return IDX["dark"]
        if 0.34 <= t < 0.52:
            return IDX["accent"]
        return IDX["fur"]

    bezier_tail(mb, [(0.0, 0.19, -0.14), (0.0, 0.14, -0.33), (0.055, 0.55, -0.41), (0.035, 0.675, -0.235)],
                n_pts=tpts_count, n_rad=10, rad_fn=cat_tail_r, slot_fn=cat_tail_slot)

    arms = []
    for s in (-1.0, 1.0):
        arms.append((s, [(s * 0.162, 0.42, 0.01, 0.048), (s * 0.196, 0.38, 0.034, 0.046),
                         (s * 0.214, 0.338, 0.058, 0.04), (s * 0.22, 0.318, 0.07, 0.037)]))
    add_sleeve_pair(mb, arms, n=9)
    for s in (-1.0, 1.0):
        bone = "ArmL" if s < 0 else "ArmR"
        add_round_paw(mb, bone, s, Vector((s * 0.22, 0.32, 0.072)), Vector((s * 0.06, -0.85, 0.52)),
                      IDX["fur"], length=0.056, width=0.035, depth=0.031)

    for s in (-1.0, 1.0):
        add_round_feet(mb, s, s * 0.082, (0.048, 0.072), 0.14, IDX["fur"], n=12,
                       sole_slot=IDX["hoof"])

    rig = dict(hip_y=0.22, neck_y=0.48, crown_y=0.81, shoulder=(0.162, 0.42, 0.01), wrist=(0.22, 0.318, 0.072),
               foot=(0.082, 0.14, 0.02), hem_y=0.13, tail_root=(0, 0.19, -0.14))
    return key, pal, mb, rig, 0.96


# ---------------------------------------------------------------------
# 4 大熊猫：1.12m，经典黑白分色 + 八字黑眼圈 + 圆胖体型
# ---------------------------------------------------------------------

def build_panda():
    key = "neighbor_panda"
    pal = common_pal(
        fur="3B3A40", dark="3B3A40", cream="FFF9EF", white="FFFDF7", accent="5A5962", pink="F4A193",
        ear="3B3A40", hoof="2E2D33", cloth="52809A", cloth_dark="3B6076", scarf="C6544B",
        scarf_alt="FFF3E2", mark="2A272C",
    )
    # 注意：head 用 DIRECT_UV（奶白底），身体外露颈毛用 white（奶白绒）；四肢掌用 dark（黑绒）
    mb = MeshBuilderAlias()
    mb.face_kind = "panda"

    sy, srx, sth = 0.525, 0.172, 0.034
    nr0, nr1 = collar_neck_params(sy, srx, sth)
    sw_rows = fit_sweater_collar([
        (0.14, 0.0, 0.0, 0.222, 0.192), (0.15, 0.0, 0.0, 0.242, 0.208),
        (0.19, 0.0, 0.0, 0.254, 0.218), (0.26, 0.0, 0.0, 0.258, 0.222),
        (0.34, 0.0, 0.0, 0.252, 0.216), (0.41, 0.0, 0.0, 0.234, 0.202),
        (0.45, 0.0, 0.0, 0.216, 0.188),
    ], sy, sth, nr1)
    add_hem_sweater(mb, sw_rows, n=22, stripe=IDX["cream"])
    base.add_buttons(mb, [(0.0, 0.23, 0.224), (0.0, 0.325, 0.222)], radius=0.013, slot=IDX["cream"])
    # 白绒颈圈（熊猫白颈胸，填充围巾内圈）
    base.add_neck(mb, 0.44, 0.64, nr0, nr0 * 0.90, IDX["white"], bone="NeckPart")
    add_winter_scarf(mb, sw_rows, y=sy, rx=srx, rz=0.158, thickness=sth, hang_side=-1,
                     main_slot=IDX["scarf"], alt_slot=IDX["scarf_alt"], droop=0.014)

    hc = Vector((0.0, 0.695, 0.022))
    hr = Vector((0.222, 0.172, 0.192))
    mb.ellipsoid(hc, hr, n=26, k=10, bone="Head", slot=DIRECT_UV, tag="head")
    mc, _ = base.hsurf(hc, hr, Vector((0.0, -0.26, 1.0)), out=-0.010)
    mr = Vector((0.080, 0.054, 0.048))
    mb.ellipsoid(mc, mr, n=14, k=4, bone="Head", slot=IDX["cream"], tag="muzzle")
    add_muzzle_face(mb, mc, mr, nose_size=(0.025, 0.018, 0.016), nose_up=0.40, mouth_dx=0.58,
                    mouth_rise=0.23, mouth_y=-0.22)
    ed = EYE_DIRS["panda"]
    # 黑眼圈里的豆豆眼配双高光，黑白分明；眼球微收少遮黑眼圈
    add_sparkle_eyes(mb, hc, hr, [Vector((-ed[0], ed[1], ed[2])), Vector(ed)], size=(0.019, 0.022, 0.015), hl2=True, out=0.002)

    # 黑圆耳
    for s in (-1.0, 1.0):
        ec = Vector((s * 0.168, 0.838, 0.0))
        nrm = Vector((s * 0.42, 0.34, 0.84)).normalized()
        rot = base.basis_from_z(nrm)
        mb.ellipsoid(ec, (0.064, 0.064, 0.030), n=14, k=5, bone="Head", slot=IDX["dark"], rot=rot, tag="ears")

    # 袖口与黑绒圆掌
    arms = []
    for s in (-1.0, 1.0):
        arms.append((s, [(s * 0.21, 0.455, 0.012, 0.060), (s * 0.25, 0.41, 0.04, 0.058),
                         (s * 0.272, 0.362, 0.068, 0.052), (s * 0.28, 0.34, 0.082, 0.048)]))
    add_sleeve_pair(mb, arms, n=10)
    for s in (-1.0, 1.0):
        bone = "ArmL" if s < 0 else "ArmR"
        add_round_paw(mb, bone, s, Vector((s * 0.28, 0.342, 0.084)), Vector((s * 0.08, -0.82, 0.56)),
                      IDX["dark"], length=0.070, width=0.046, depth=0.040)

    for s in (-1.0, 1.0):
        add_round_feet(mb, s, s * 0.106, (0.066, 0.094), 0.16, IDX["dark"], n=12)

    # 熊猫小圆尾
    mb.ellipsoid(Vector((0.0, 0.215, -0.222)), (0.046, 0.044, 0.042), n=12, k=4,
                 bone="TailPart", slot=IDX["dark"], tag="tail")

    rig = dict(hip_y=0.25, neck_y=0.515, crown_y=0.88, shoulder=(0.21, 0.455, 0.012), wrist=(0.28, 0.34, 0.084),
               foot=(0.106, 0.16, 0.02), hem_y=0.14, tail_root=(0, 0.215, -0.20))
    return key, pal, mb, rig, 1.12


# ---------------------------------------------------------------------
# 5 垂耳犬：1.00m，暖棕柔顺垂耳 + 圆鼻 + 亲切笑脸
# ---------------------------------------------------------------------

def build_dog():
    key = "neighbor_dog"
    pal = common_pal(
        fur="F6D397", dark="82432D", cream="FFF1D6", white="FFFBF0", accent="C88F58", pink="EF8F98",
        ear="A56838", hoof="B57E4E", cloth="687E51", cloth_dark="4C5E39", scarf="365D81",
        scarf_alt="F4E8D0", mark="6E452C",
    )
    mb = MeshBuilderAlias()
    mb.face_kind = "dog"

    sy, srx, sth = 0.502, 0.138, 0.031
    nr0, nr1 = collar_neck_params(sy, srx, sth)
    sw_rows = fit_sweater_collar([
        (0.135, 0.0, 0.0, 0.172, 0.15), (0.145, 0.0, 0.0, 0.188, 0.164),
        (0.18, 0.0, 0.0, 0.198, 0.172), (0.25, 0.0, 0.0, 0.202, 0.175),
        (0.33, 0.0, 0.0, 0.196, 0.17), (0.39, 0.0, 0.0, 0.182, 0.158),
        (0.432, 0.0, 0.0, 0.164, 0.144),
    ], sy, sth, nr1)
    add_hem_sweater(mb, sw_rows, n=20, stripe=IDX["cream"])
    base.add_buttons(mb, [(0.0, 0.23, 0.176), (0.0, 0.32, 0.172)], radius=0.011, slot=IDX["horn"])
    base.add_neck(mb, 0.42, 0.61, nr0, nr0 * 0.90, IDX["fur"], bone="NeckPart")
    add_winter_scarf(mb, sw_rows, y=sy, rx=srx, rz=0.128, thickness=sth, hang_side=1,
                     main_slot=IDX["scarf"], alt_slot=IDX["scarf_alt"], droop=0.012)

    hc = Vector((0.0, 0.642, 0.024))
    hr = Vector((0.180, 0.152, 0.172))
    mb.ellipsoid(hc, hr, n=22, k=9, bone="Head", slot=DIRECT_UV, tag="head")
    mc, _ = base.hsurf(hc, hr, Vector((0.0, -0.25, 1.0)), out=-0.009)
    mr = Vector((0.074, 0.052, 0.048))
    mb.ellipsoid(mc, mr, n=14, k=4, bone="Head", slot=IDX["cream"], tag="muzzle")
    add_muzzle_face(mb, mc, mr, nose_size=(0.025, 0.020, 0.018), nose_up=0.40, mouth_dx=0.58,
                    mouth_rise=0.24, mouth_y=-0.22, tongue=True)
    ed = EYE_DIRS["dog"]
    add_sparkle_eyes(mb, hc, hr, [Vector((-ed[0], ed[1], ed[2])), Vector(ed)], size=(0.022, 0.026, 0.017), hl2=False)

    # 暖棕柔顺长垂耳：从头侧耳根沿圆润曲线垂到围巾外侧（外宽内扁椭圆截面，圆钝下垂尖）
    for s in (-1.0, 1.0):
        ear_pts = [
            Vector((s * 0.132, 0.748, 0.028)),
            Vector((s * 0.172, 0.730, 0.046)),
            Vector((s * 0.198, 0.680, 0.060)),
            Vector((s * 0.212, 0.618, 0.070)),
            Vector((s * 0.215, 0.560, 0.076)),
            Vector((s * 0.210, 0.520, 0.078)),
            Vector((s * 0.202, 0.502, 0.076)),
        ]
        ear_r = [(0.026, 0.020), (0.038, 0.022), (0.042, 0.023), (0.042, 0.022),
                 (0.038, 0.020), (0.027, 0.015), (0.012, 0.008)]
        mb.tube(ear_pts, ear_r, n=10, bone="Head", slot=IDX["ear"], tag="ears",
                up_hint=Vector((0, 0, 1)), cap_start=True, cap_end=True)
        # 椭圆柔片内耳垫（自然耳心弧度，非长条方片）
        ec = ear_pts[2].lerp(ear_pts[4], 0.35) + Vector((-s * 0.003, 0.0, 0.017))
        e_dir = (ear_pts[4] - ear_pts[1]).normalized()
        mb.ellipsoid(ec, (0.019, 0.042, 0.006), n=8, k=3, bone="Head", slot=IDX["accent"],
                     rot=base.basis_from_z(Vector((s * 0.10, 0.05, 1.0)), y_hint=e_dir), tag="ear_inner")

    arms = []
    for s in (-1.0, 1.0):
        arms.append((s, [(s * 0.172, 0.425, 0.012, 0.052), (s * 0.21, 0.385, 0.036, 0.05),
                         (s * 0.23, 0.34, 0.062, 0.044), (s * 0.238, 0.32, 0.076, 0.041)]))
    add_sleeve_pair(mb, arms, n=9)
    for s in (-1.0, 1.0):
        bone = "ArmL" if s < 0 else "ArmR"
        add_round_paw(mb, bone, s, Vector((s * 0.238, 0.322, 0.078)), Vector((s * 0.06, -0.85, 0.52)),
                      IDX["fur"], length=0.060, width=0.038, depth=0.034)

    for s in (-1.0, 1.0):
        add_round_feet(mb, s, s * 0.09, (0.053, 0.080), 0.15, IDX["fur"], n=12, sole_slot=IDX["hoof"])

    # 欢快微翘小尾巴（奶白圆尾尖）
    def dog_tail_r(t):
        r = 0.030 - 0.006 * t
        if t > 0.78:
            r *= math.sqrt(max(0.08, 1.0 - ((t - 0.78) / 0.22) ** 2))
        return r

    bezier_tail(mb, [(0.0, 0.21, -0.155), (0.0, 0.23, -0.24), (0.0, 0.35, -0.29), (0.0, 0.41, -0.25)],
                n_pts=9, n_rad=10, rad_fn=dog_tail_r,
                slot_fn=lambda i, j, pt: IDX["white"] if i >= 5 else IDX["fur"])

    rig = dict(hip_y=0.23, neck_y=0.49, crown_y=0.83, shoulder=(0.172, 0.425, 0.012), wrist=(0.238, 0.32, 0.078),
               foot=(0.09, 0.15, 0.02), hem_y=0.135, tail_root=(0, 0.21, -0.155))
    return key, pal, mb, rig, 1.00


# ---------------------------------------------------------------------
# 6 花栗鼠：0.88m，背部棕色条纹 + 鼓鼓颊囊 + 蓬松松鼠尾
# ---------------------------------------------------------------------

def build_chipmunk():
    key = "neighbor_chipmunk"
    pal = common_pal(
        fur="D49659", dark="6E3F26", cream="F6DCB0", white="FFFBF2", accent="E8B87D", pink="F09A86",
        ear="F2CFA0", hoof="6E3F26", cloth="A64632", cloth_dark="7B2F20", scarf="D89A3D",
        scarf_alt="FAEBD0", mark="553521",
    )
    mb = MeshBuilderAlias()
    mb.face_kind = "chipmunk"

    # 圆润毛臀与后背（5 条深栗背部纵纹，按截面整数段号精确着色，不错位不漏纹）：
    # 底部收在毛衣前摆之内（不从两腿间露毛片），仅在高后低前毛衣后摆抬起的后背窗口露出。
    def rump_slot(i, j, pt):
        return IDX["dark"] if j in (8, 10, 12, 14, 16) else IDX["fur"]

    rump_rows = [
        (0.148, 0.066, 0.058), (0.162, 0.112, 0.098), (0.205, 0.144, 0.124),
        (0.275, 0.150, 0.128), (0.32, 0.142, 0.122),
    ]
    rump_secs = [(Vector((0, y0, -0.016)), Vector((1, 0, 0)), Vector((0, 0, 1)), rx, rz)
                 for y0, rx, rz in rump_rows]
    mb.loft_sections(rump_secs, n=24, bone="Torso", slot=IDX["fur"], tag="rump_fur", slot_fn=rump_slot)

    # 前低后高弧形下摆针织毛衣（后背摆抬至 y≈0.272，前摆保持 0.132）
    sy, srx, sth = 0.488, 0.136, 0.029
    nr0, nr1 = collar_neck_params(sy, srx, sth)
    n_sw = 20
    rows = [
        # (base_y, rx, rz, back_lift)：后缘高度 = base_y + lift，单调递增不折叠
        (0.132, 0.178, 0.162, 0.140),   # 前 0.132 / 后 0.272
        (0.138, 0.190, 0.172, 0.140),   # 后 0.278
        (0.152, 0.198, 0.178, 0.134),   # 后 0.286（奶油提花条带）
        (0.195, 0.200, 0.180, 0.098),   # 后 0.293
        (0.250, 0.200, 0.180, 0.050),   # 后 0.300
        (0.310, 0.194, 0.174, 0.012),
        (0.424, 0.166, 0.148, 0.0),
    ]
    # 领口内塞两圈（低于围巾底缘并收进颈柱）
    plug_r = min(nr1 - 0.010, 0.09)
    rows.append((sy - sth * 0.90 - 0.006, plug_r, plug_r * 0.92, 0.0))
    rings = []
    for i, (y0, rx, rz, lift) in enumerate(rows):
        ring = []
        for j in range(n_sw):
            th = 2.0 * math.pi * j / n_sw  # th=0 正前 +Z，th=pi 正后 -Z
            bw = max(0.0, -math.cos(th)) ** 1.25
            yy = y0 + lift * bw
            ring.append(Vector((rx * math.sin(th), yy, rz * math.cos(th))))
        rings.append(ring)

    def sw_slot(i, j, pt):
        if i == 0:
            return IDX["cloth_dark"]
        if i == 2:
            return IDX["cream"]
        return IDX["cloth"]

    # 用普通高度行喂给围巾尾插值（前片无抬升，直接用 rows 的 y0/rx/rz 即可精确贴前胸）
    mb.loft(rings, n_sw, "Torso", IDX["cloth"], tag="clothes", slot_fn=sw_slot)
    sw_rows_for_scarf = [(r[0], 0.0, 0.0, r[1], r[2]) for r in rows]
    base.add_buttons(mb, [(0.0, 0.215, 0.184), (0.0, 0.30, 0.182)], radius=0.010, slot=IDX["horn"])
    base.add_neck(mb, 0.40, 0.59, nr0, nr0 * 0.90, IDX["fur"], bone="NeckPart")
    add_winter_scarf(mb, sw_rows_for_scarf, y=sy, rx=srx, rz=0.125, thickness=sth, hang_side=-1,
                     main_slot=IDX["scarf"], alt_slot=IDX["scarf_alt"], droop=0.012)

    hc = Vector((0.0, 0.628, 0.024))
    hr = Vector((0.170, 0.142, 0.158))

    def cheek_pouch_deform(lp, d):
        # 在主头网格上直接鼓起左右对称颊囊（连续曲面零叠球接缝），峰值与脸谱奶杏颊斑中心对齐
        cheek_g = math.exp(-(((abs(d.x) - 0.53) / 0.19) ** 2 + ((d.y + 0.27) / 0.17) ** 2) * 1.2) * max(0.0, d.z)
        return Vector((lp.x + math.copysign(1.0, d.x) * 0.022 * cheek_g, lp.y - 0.004 * cheek_g,
                       lp.z + 0.012 * cheek_g))

    mb.ellipsoid(hc, hr, n=22, k=9, bone="Head", slot=DIRECT_UV, deform_fn=cheek_pouch_deform, tag="head")

    # 小奶吻前突于双颊之间 + 小圆鼻 + 清晰笑弧与两颗小门牙（与两侧鼓颊完全分离，互不穿插）
    mc, _ = base.hsurf(hc, hr, Vector((0.0, -0.18, 1.0)), out=0.002)
    mc.z += 0.010
    mr = Vector((0.046, 0.033, 0.032))
    mb.ellipsoid(mc, mr, n=14, k=4, bone="Head", slot=IDX["cream"], tag="muzzle")
    add_muzzle_face(mb, mc, mr, nose_size=(0.015, 0.011, 0.010), nose_up=0.44, mouth_dx=0.56,
                    mouth_rise=0.22, mouth_y=-0.26, buck_teeth=True)

    ed = EYE_DIRS["chipmunk"]
    add_sparkle_eyes(mb, hc, hr, [Vector((-ed[0], ed[1], ed[2])), Vector(ed)], size=(0.021, 0.025, 0.016), hl2=False)

    # 圆小耳（金棕外耳 + 奶杏内耳）
    for s in (-1.0, 1.0):
        ec = Vector((s * 0.122, 0.752, 0.012))
        nrm = Vector((s * 0.42, 0.34, 0.84)).normalized()
        rot = base.basis_from_z(nrm)
        mb.ellipsoid(ec, (0.042, 0.044, 0.022), n=10, k=3, bone="Head", slot=IDX["fur"], rot=rot, tag="ears")
        mb.ellipsoid(ec + nrm * 0.015, (0.024, 0.026, 0.010), n=8, k=2, bone="Head", slot=IDX["ear"], rot=rot, tag="ear_inner")

    # 蓬松圆胖松鼠尾：尾根从臀下伸出（不遮后背条纹窗），大 C 弧饱满鼓起，外弧中央一道栗线
    n_t = 14

    def sq_tail_r(t):
        r = 0.042 + 0.052 * (math.sin(math.pi * (t ** 0.75)) ** 0.75)
        if t > 0.82:
            r *= math.sqrt(max(0.06, 1.0 - ((t - 0.82) / 0.18) ** 2))
        return r

    t_ctrl = [Vector((0.0, 0.165, -0.125)), Vector((0.0, 0.12, -0.38)), Vector((0.0, 0.56, -0.52)), Vector((0.0, 0.74, -0.26))]
    t_centers = [base.bezier(*t_ctrl, i / (n_t - 1)) for i in range(n_t)]
    t_radii = [sq_tail_r(i / (n_t - 1)) for i in range(n_t)]

    def sq_tail_slot(i, j, pt):
        ci = min(i, len(t_centers) - 1)
        rel = Vector(pt) - t_centers[ci]
        rr = t_radii[ci]
        # 尾外背弧（z 负向）中央一条柔和栗棕纵线
        if rel.z < -0.35 * rr and abs(rel.x) < 0.22 * rr:
            return IDX["dark"]
        return IDX["fur"]

    bezier_tail(mb, t_ctrl, n_pts=n_t, n_rad=12, rad_fn=sq_tail_r, slot_fn=sq_tail_slot,
                up_hint=Vector((0, 0, -1)))

    arms = []
    for s in (-1.0, 1.0):
        arms.append((s, [(s * 0.162, 0.42, 0.012, 0.047), (s * 0.196, 0.38, 0.036, 0.045),
                         (s * 0.214, 0.338, 0.06, 0.04), (s * 0.22, 0.318, 0.072, 0.037)]))
    add_sleeve_pair(mb, arms, n=9)
    for s in (-1.0, 1.0):
        bone = "ArmL" if s < 0 else "ArmR"
        add_round_paw(mb, bone, s, Vector((s * 0.22, 0.32, 0.074)), Vector((s * 0.06, -0.85, 0.52)),
                      IDX["dark"], length=0.056, width=0.035, depth=0.030)

    for s in (-1.0, 1.0):
        add_round_feet(mb, s, s * 0.082, (0.048, 0.072), 0.14, IDX["dark"], n=10)

    rig = dict(hip_y=0.21, neck_y=0.48, crown_y=0.79, shoulder=(0.162, 0.42, 0.012), wrist=(0.22, 0.318, 0.074),
               foot=(0.082, 0.14, 0.02), hem_y=0.132, tail_root=(0, 0.165, -0.125))
    return key, pal, mb, rig, 0.88


BUILDERS = [build_bear, build_fox, build_calico, build_panda, build_dog, build_chipmunk]


# =====================================================================
# 五、导出 GLB、二进制质检、蒙皮自检与 Cycles 后台四视图预览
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
    if sorted(joint_names) != sorted(BONE_NAMES) or len(joint_names) != 8:
        raise RuntimeError(f"{path} 骨骼名/数量不符: {joint_names}")

    tris = 0
    bmin = [1e9, 1e9, 1e9]
    bmax = [-1e9, -1e9, -1e9]
    prim_count = 0
    max_weight_err = 0.0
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
            # 抽读 WEIGHTS_0 校验权重和为 1
            wacc = gltf["accessors"][attrs["WEIGHTS_0"]]
            bv = gltf["bufferViews"][wacc["bufferView"]]
            stride = bv.get("byteStride", 8)
            base_off = bv.get("byteOffset", 0) + wacc.get("byteOffset", 0)
            for vi in range(0, wacc["count"], max(1, wacc["count"] // 128)):
                off = base_off + vi * stride
                vals = struct.unpack_from("<4f", bin_chunk, off)
                max_weight_err = max(max_weight_err, abs(sum(vals) - 1.0))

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
            "roughnessFactor": pbr.get("roughnessFactor", 1.0),
            "has_baseColorTexture": "baseColorTexture" in pbr,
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
        "bounds_gltf_min": [round(v, 6) for v in bmin],
        "bounds_gltf_max": [round(v, 6) for v in bmax],
        "size_xyz_m": [round(bmax[k] - bmin[k], 4) for k in range(3)],
        "max_weight_sum_err": round(max_weight_err, 6),
        "images_px": image_sizes,
        "texture_count": len(gltf.get("textures", [])),
    }


def build_one(builder, out_dir: str, render_dir: str | None = None):
    key, pal, mb, rig, target_h = builder()
    arm_obj, weights = normalize_and_create_rig(mb, make_bone_spec(rig), target_height=target_h,
                                               spec_key=key, rig=rig)
    materials = base.build_materials(key, pal)
    materials.append(build_classic_face_material(key, mb.face_kind))

    me = mb.build_mesh(key + "_Mesh", materials)
    mesh_obj = bpy.data.objects.new(key, me)
    bpy.context.scene.collection.objects.link(mesh_obj)
    mesh_obj.parent = arm_obj
    mesh_obj.location = (0, 0, 0)
    mesh_obj.rotation_euler = (0, 0, 0)
    mesh_obj.scale = (1, 1, 1)

    # 按权重值分组批量写入顶点组（每顶点 1–2 个骨影响，权重和 = 1）
    group_count = {b: 0 for b in BONE_NAMES}
    for bname in BONE_NAMES:
        vg = mesh_obj.vertex_groups.new(name=bname)
        buckets = {}
        for vi, wmap in enumerate(weights):
            wv = wmap.get(bname, 0.0)
            if wv > 1e-5:
                wk = round(wv, 4)
                buckets.setdefault(wk, []).append(vi)
        for wk, vids in buckets.items():
            vg.add(vids, wk, "REPLACE")
            group_count[bname] += len(vids)
        if not buckets:
            raise RuntimeError(f"{key} 骨骼 {bname} 顶点组为空")

    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    bpy.context.view_layer.update()

    tri_count = len(me.loop_triangles)
    if tri_count > MAX_TRIS or tri_count < MIN_TRIS:
        raise RuntimeError(f"{key} 三角面超区间: {tri_count} 不在 [{MIN_TRIS}, {MAX_TRIS}]，分组: {mb.group_tris}")

    # Blender 静息坐标 Z min 检查（精确贴地）
    deps = bpy.context.evaluated_depsgraph_get()
    ev = mesh_obj.evaluated_get(deps)
    eme = ev.to_mesh()
    zmin_bl = min(v.co.z for v in eme.vertices)
    ev.to_mesh_clear()
    if abs(zmin_bl) > 1e-5:
        raise RuntimeError(f"{key} Blender 静息 minZ 未归零: {zmin_bl}")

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
    info["group_vertex_counts"] = group_count
    info["target_height_m"] = target_h
    info["output"] = out_path
    info["minZ_blender_rest"] = round(zmin_bl, 7)

    if tri_count != info["triangles"]:
        raise RuntimeError(f"{key} Blender 面数 {tri_count} 与 GLB 面数 {info['triangles']} 不一致")
    if not (MIN_TRIS <= info["triangles"] <= MAX_TRIS):
        raise RuntimeError(f"{key} GLB 面数超预算: {info['triangles']}")
    if info["max_weight_sum_err"] > 1e-4:
        raise RuntimeError(f"{key} 蒙皮权重和不为 1: {info['max_weight_sum_err']}")
    if any(sz != [512, 512] for sz in info["images_px"]) or len(info["images_px"]) != 6:
        raise RuntimeError(f"{key} 贴图尺寸/数量异常: {info['images_px']}")
    bmin, bmax = info["bounds_gltf_min"], info["bounds_gltf_max"]
    if abs(bmin[1]) > 1e-4 or abs(bmin[0] + bmax[0]) > 4e-3 or abs(bmin[2] + bmax[2]) > 4e-3:
        raise RuntimeError(f"{key} 包围盒未底面中心归零: {bmin} {bmax}")
    if abs((bmax[1] - bmin[1]) - target_h) > 0.005:
        raise RuntimeError(f"{key} 身高 {bmax[1] - bmin[1]} 偏离目标 {target_h}")

    # 蒙皮姿态自检：Head / ArmL / LegL / Torso 旋转后顶点平滑位移并干净复位
    test_bones = {"Head": (0.20, 0.16, 0.0), "ArmL": (0.30, 0.0, -0.25),
                  "Torso": (0.10, 0.12, 0.0), "LegR": (-0.22, 0.0, 0.0)}
    for bn in test_bones:
        arm_obj.pose.bones[bn].rotation_mode = "XYZ"
    for bn, rot in test_bones.items():
        arm_obj.pose.bones[bn].rotation_euler = rot
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = mesh_obj.evaluated_get(dg)
    eme = ev.to_mesh()
    posed_co = [v.co.copy() for v in eme.vertices]
    ev.to_mesh_clear()
    max_disp = max((posed_co[i] - me.vertices[i].co).length for i in range(len(posed_co)))
    for bn in test_bones:
        arm_obj.pose.bones[bn].rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = mesh_obj.evaluated_get(dg)
    eme = ev.to_mesh()
    restore_err = max((Vector(v.co) - me.vertices[i].co).length for i, v in enumerate(eme.vertices))
    zmin_restored = min(v.co.z for v in eme.vertices)
    ev.to_mesh_clear()
    if max_disp < 0.02 or max_disp > 0.8 or restore_err > 1e-5 or abs(zmin_restored) > 1e-5:
        raise RuntimeError(f"{key} 蒙皮自检失败: max_disp={max_disp:.4f} restore_err={restore_err:.6f} zmin={zmin_restored}")
    info["pose_test_max_displacement_m"] = round(max_disp, 4)
    info["pose_test_restore_err_m"] = round(restore_err, 7)

    if render_dir:
        os.makedirs(render_dir, exist_ok=True)
        base.setup_render_studio(target_h)
        render_four_views(os.path.join(render_dir, key + "_sheet.png"), target_h)
    print(f"BUILT {key}: tris={tri_count} size={info['size_xyz_m']} minZ_bl={zmin_bl:.6f} minY_gltf={bmin[1]:.6f} "
          f"bones={info['joint_count']} tex512={len(info['images_px'])} pose_disp={info['pose_test_max_displacement_m']:.3f}",
          flush=True)
    return info


def render_four_views(out_path: str, target_h: float):
    """每只四视角横排拼图：正面（查脸谱/黑眼圈/花斑）、左前 3/4、正侧（查颈缝/垂耳/口鼻）、右后 3/4（查背纹/尾巴/毛衣后摆）。"""
    scene = bpy.context.scene
    scene.render.resolution_x = 420
    scene.render.resolution_y = 420
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "PERSP"
    cam_data.lens = 56
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    k = target_h / 1.0
    views = [
        ("front", Vector((0.0, -2.05 * k, target_h * 0.68))),
        ("front34", Vector((1.15 * k, -1.85 * k, target_h * 0.80))),
        ("side", Vector((2.05 * k, -0.25 * k, target_h * 0.74))),
        ("back34", Vector((-1.35 * k, 1.80 * k, target_h * 0.92))),
    ]
    paths = []
    for tag, loc in views:
        cam.location = loc
        target = Vector((0, 0, target_h * 0.49))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        p = out_path.replace(".png", f"_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths.append(p)

    imgs = [bpy.data.images.load(p) for p in paths]
    w, h = imgs[0].size
    canvas = np.zeros((h, w * len(imgs), 4), dtype=np.float32)
    canvas[..., 3] = 1.0
    for idx, im in enumerate(imgs):
        arr = np.zeros((h, w, 4), dtype=np.float32)
        im.pixels.foreach_get(arr.ravel())
        canvas[:, idx * w:(idx + 1) * w, :] = arr
    out = bpy.data.images.new("ContactSheet", width=w * len(imgs), height=h, alpha=True)
    out.pixels.foreach_set(canvas.ravel())
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()
    for im in imgs:
        bpy.data.images.remove(im)
    for p in paths:
        if os.path.exists(p):
            os.remove(p)


def render_lineup(glb_paths: list[str], out_path: str):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    xs = [-1.85, -1.12, -0.39, 0.34, 1.07, 1.80]
    for path, x in zip(glb_paths, xs):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new_objs = [o for o in bpy.data.objects if o not in before]
        roots = [o for o in new_objs if o.parent is None]
        for r in roots:
            r.location.x += x
    base.setup_render_studio(1.12)
    scene.render.resolution_x = 1680
    scene.render.resolution_y = 620
    cam_data = bpy.data.cameras.new("LineupCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 4.5
    cam = bpy.data.objects.new("LineupCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = Vector((0.0, -5.2, 1.42))
    target = Vector((0.0, 0.0, 0.54))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)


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
    glb_paths = []
    for builder in BUILDERS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.scene.unit_settings.system = "METRIC"
        bpy.context.scene.unit_settings.scale_length = 1.0
        info = build_one(builder, args.out_dir, args.render_dir or None)
        results.append(info)
        glb_paths.append(info["output"])

    if args.render_dir:
        lineup_path = os.path.join(args.render_dir, "classic_neighbors_lineup.png")
        render_lineup(glb_paths, lineup_path)

    summary = {
        "generator": "tools/build_classic_neighbors_blender.py",
        "blender_version": bpy.app.version_string,
        "elapsed_sec": round(time.time() - t0, 2),
        "tri_budget": [MIN_TRIS, MAX_TRIS],
        "target_min_tris": TARGET_MIN_TRIS,
        "bones": BONE_NAMES,
        "all_ok": True,
        "assets": results,
    }
    text = json.dumps(summary, ensure_ascii=False, indent=2)
    if args.report:
        os.makedirs(os.path.dirname(os.path.abspath(args.report)), exist_ok=True)
        with open(args.report, "w", encoding="utf-8") as f:
            f.write(text)
    brief = [{k: r[k] for k in ("triangles", "size_xyz_m", "minZ_blender_rest", "bounds_gltf_min", "file_bytes")}
             for r in results]
    print("CLASSIC_NEIGHBORS_SUMMARY " + json.dumps(brief, ensure_ascii=False), flush=True)
    print(f"ALL 6 CLASSIC NEIGHBORS OK in {time.time() - t0:.1f}s", flush=True)


if __name__ == "__main__":
    main()
