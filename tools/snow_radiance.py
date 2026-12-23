"""雪灯街坊离线漫反射体积。Y 层沿图像纵向拼合，运行时还原为三维纹理。"""
import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "game/builds/verify/street-bake"


def bake(inside):
    key = "rooms" if inside else "scene"
    layers = json.loads((ROOT / (key + ".json")).read_text(encoding="utf8"))["layers"]
    # 保留底部一格和外圈，避免光越界绕回。参数与 radiance.gdshaderinc 对齐。
    nx, nz, ny, step, x0, z0 = (112, 88, 40, .22, -2, -2) if inside else (400, 400, 32, .55, -110, -110)
    shape = ny, nz, nx
    cover = np.zeros(shape, np.float32)
    emission = np.zeros((*shape, 3), np.float32)
    albedo = np.full_like(emission, .82)
    for name, items in layers.items():
        if name.startswith(("Shops/", "Tableware/", "Car", "Friend", "Tram", "Hall/", "Served", "Folded")):
            continue
        for mesh, x, y, z, w, h, d, red, green, blue, tag, yaw, pitch in items:
            if tag == 11 or mesh in (46, 47, 48):
                continue
            if mesh == 49:
                x += math.sin(yaw)*d*.2945
                z += math.cos(yaw)*d*.2945
                y += h*.19
                w, h, d = w*.68, h*.36, d*.589
            c, s = abs(math.cos(pitch)), abs(math.sin(pitch))
            d, h = d*c+h*s, h*c+d*s
            c, s = abs(math.cos(yaw)), abs(math.sin(yaw))
            w, d = w*c+d*s, d*c+w*s
            if tag != 1 and (max(w, h, d) < step*.8 or w*d*h < .012*step**3):
                continue
            if y + h*.5 < .16 or min(w,d) > 55:
                continue
            def span(v, size, limit):
                return slice(max(0, math.floor((v-.5*size)/step)), max(0, min(limit, math.ceil((v+.5*size)/step))))
            region = span(y+step, h, ny), span(z-z0, d, nz), span(x-x0, w, nx)
            tint = np.array([red, green, blue], np.float32)
            if tag == 1:
                strength = min(1., .24 + (w*d+w*h+h*d)**.5/step*.52)
                light = emission[region]
                np.maximum(light, strength*tint**2, out=light)
            else:
                opacity = min(1., (w*d*h/step**3)**.55)
                if mesh not in (0, 4) or abs(math.sin(2*yaw)) > .3:
                    opacity *= .44
                mask = cover[region]
                if opacity > .26:
                    albedo[region] = .48 + .5*tint
                np.maximum(mask, opacity, out=mask)
    # 从天空向下积分可见度；每下降一层扩散天光，形成宽半影。
    sky = np.ones_like(cover)
    for j in range(ny-2, -1, -1):
        top = sky[j+1]*(1-.66*cover[j+1])
        sky[j] = .065+.935*(.32*top + .17*sum(np.roll(top, k, axis) for k in (-1,1) for axis in (0,1)))
    # 六邻域能量传递，墙内衰减，接近物体的部分按表面反照率回染。
    transfer = (.96-.64*cover[...,None]) * ((1-cover[...,None]) + cover[...,None]*albedo) / 6
    light = emission.copy()
    for _ in range(13):
        incoming = np.zeros_like(light)
        for axis in range(3):
            a = [slice(None)] * 3
            b = a.copy()
            a[axis], b[axis] = slice(1,None), slice(None,-1)
            a,b = tuple(a),tuple(b)
            incoming[a] += light[b]
            incoming[b] += light[a]
        np.maximum(emission, incoming*transfer, out=light)
    result = np.empty((*shape,4), np.uint8)
    result[...,:3] = np.sqrt(light)*255
    result[...,3] = np.clip(sky*255, 0,255)
    Image.fromarray(result.reshape(ny*nz,nx,4)).save(ROOT / (key+"-radiance.png"))
    print(key, "radiance", nx,nz,ny)
    if not inside:
        from snow_room_light import bake_shops
        bake_shops(layers, ROOT)


if __name__ == "__main__":
    bake("--inside" in sys.argv)
