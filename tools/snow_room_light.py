"""为每间商铺计算独立的室内光场。坐标轴按高、深、宽排列，网格中心间距 10 厘米。"""
import math

import numpy as np
from PIL import Image

STEP = .1
ORIGIN = np.array([-.4, -.1, -.3])
SIZE = np.array([128, 40, 80])
SHAPE = (40, 80, 128)


def neighbors(a):
    """边缘不环绕，避免把东窗光线直接复制进西墙。"""
    out = np.zeros_like(a)
    for axis in range(a.ndim):
        b = np.swapaxes(out, 0, axis)
        src = np.swapaxes(a, 0, axis)
        b[1:] += src[:-1]
        b[:-1] += src[1:]
    return out


def solid_grid(rows):
    cover = np.zeros(SHAPE, np.float32)
    bulb = np.zeros_like(cover)
    for mesh, x, y, z, w, h, d, red, green, blue, tag, yaw, pitch in rows:
        if y + h * .5 < .082 or tag == 11:
            continue
        cp, sp = abs(math.cos(pitch)), abs(math.sin(pitch))
        h, d = h * cp + d * sp, d * cp + h * sp
        ca, sa = abs(math.cos(yaw)), abs(math.sin(yaw))
        w, d = w * ca + d * sa, d * ca + w * sa
        if tag != 1 and w * h * d < .000037:
            continue
        center = (np.array([x, y, z]) - ORIGIN) / STEP
        radius = np.array([w, h, d]) * (.5 / STEP)
        lo = np.maximum(0, np.floor(center - radius).astype(int))
        hi = np.minimum(SIZE, np.ceil(center + radius).astype(int))
        if np.any(lo >= hi):
            continue
        region = tuple(slice(lo[i], hi[i]) for i in (1, 2, 0))
        if tag == 1:
            power = min(1., .32 + 2.8 * math.sqrt(w * h + w * d + h * d))
            bulb[region] = np.maximum(bulb[region], power * (.72 + .28 * green))
            continue
        # 架板等薄件靠截面积遮光。球形、叶片及旋转件按实际占用比例衰减。
        strength = .55 if mesh not in (0, 4) else .92
        if abs(math.sin(2 * yaw)) > .3:
            strength *= .72
        axes = []
        for i in (1, 2, 0):
            coord = np.arange(lo[i], hi[i], dtype=np.float32) + .5
            axes.append(np.clip(radius[i] + .56 - np.abs(coord - center[i]), 0., 1.))
        amount = axes[0][:, None, None] * axes[1][None, :, None] * axes[2][None, None, :]
        np.maximum(cover[region], strength * np.sqrt(amount), out=cover[region])
    return cover, bulb


def window_fill(cover):
    fill = np.zeros_like(cover)
    # 各扇窗用实际窗楣高度和窗宽。稍微向下散射，让窗下的地板也能接到冷光。
    side = np.zeros(SHAPE[:2], np.float32)
    for z in [1.912, 5.488]:
        center = int(round((z - ORIGIN[2]) / STEP))
        side[14:27, center - 13:center + 13] = 1.
    front = np.zeros((SHAPE[0], SHAPE[2]), np.float32)
    for x in (4.2, 7.2, 10.2):
        center = int(round((x - ORIGIN[0]) / STEP))
        front[14:27, center - 11:center + 11] = .89
    front[2:23, 11:24] = .66
    def sweep(start, target, mask):
        beam = start.copy()
        for depth in range(target.shape[0]):
            target[depth] += beam
            ray = beam * (1. - .78 * mask[depth])
            beam = .372 * ray + .12 * neighbors(ray)
            beam[:-1] += .128 * ray[1:]
    sweep(side, fill.transpose(2, 0, 1)[8:], cover.transpose(2, 0, 1)[8:])
    sweep(side, fill.transpose(2, 0, 1)[-9::-1], cover.transpose(2, 0, 1)[-9::-1])
    sweep(front, fill.transpose(1, 0, 2)[-8::-1], cover.transpose(1, 0, 2)[-8::-1])
    return np.minimum(fill, 1.)


def bake_shops(layers, directory):
    rooms = [name[:-4] for name in layers if name.startswith("Shops/Room") and name.endswith("/Shop")]
    expected = {f"Shops/Room{i}/" for i in range(6, 29) if i != 19}
    if set(rooms) != expected:
        raise ValueError("室内光场与商户表不一致")
    for room in rooms:
        rows = []
        for name, chunks in layers.items():
            if name.startswith(room) and not name.startswith((room + "Clerk", room + "Work", room + "Ceiling")):
                rows.extend(chunks)
        cover, bulb = solid_grid(rows)
        window = window_fill(cover)
        sky = np.ones_like(cover)
        warm = bulb.copy()
        shade = cover.copy()
        for y in range(SHAPE[0] - 2, -1, -1):
            ray = sky[y + 1] * (1. - .81 * cover[y + 1])
            sky[y] = .023 + .977 * (.36 * ray + .16 * neighbors(ray))
            beam = warm[y + 1] * (1. - .83 * cover[y + 1])
            warm[y] = np.maximum(warm[y], .29 * beam + .17 * neighbors(beam))
        # 两个半径区分货品脚下的接触阴影和整个展柜的软阴影。
        for _ in range(3):
            shade = .22 * shade + .13 * neighbors(shade)
        close = shade
        for _ in range(11):
            warm = np.maximum(warm, neighbors(warm) * (.158 - cover * .075))
            shade = .22 * shade + .13 * neighbors(shade)
        shade = np.clip(.74 * close + .66 * shade, 0., 1.)
        channels = np.stack([sky, window, np.sqrt(warm), 1. - shade], axis=-1)
        packed = np.rint(255. * np.clip(channels, 0., 1.)).astype(np.uint8)
        name = room.split("/")[1]
        Image.fromarray(packed.reshape(-1, SHAPE[-1], 4)).save(directory / (name + "-light.png"))
    print("shop light volumes", len(rooms), *SIZE)
