#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""独立核验同目录 朝向.json：81 栋转向矩形、门、停靠点与支线首点。仅用标准库。"""
import json
import math
import sys
from collections import Counter
from pathlib import Path

COUNT = 81
TOL = 0.003
STOP_GAP = 1.65
FIELDS = ("id", "name", "angle", "center", "w", "h", "corners", "door", "stop", "link")
HERE = Path(__file__).resolve().parent


def is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def is_pt(p):
    return isinstance(p, list) and len(p) == 2 and is_num(p[0]) and is_num(p[1])


def close(a, b, tol=TOL):
    return abs(a - b) <= tol


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def rotate(x, y, deg):
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    return x * c - y * s, x * s + y * c


def check_item(it, idx):
    tag = "第%d栋" % (idx + 1)
    if not isinstance(it, dict):
        return [tag + " 不是对象"]
    missing = [k for k in FIELDS if k not in it]
    if missing:
        return ["%s 缺少字段：%s" % (tag, "、".join(missing))]
    tag = "%s(%s)" % (tag, it.get("id"))
    errs = []
    if it.get("id") is None or str(it.get("id")).strip() == "":
        errs.append(tag + " id 为空")
    if it.get("name") is None or str(it.get("name")).strip() == "":
        errs.append(tag + " name 为空")
    if not all(is_num(it.get(k)) for k in ("angle", "w", "h")):
        return errs + [tag + " angle/w/h 不是有限数值"]
    angle, w, h = float(it["angle"]), float(it["w"]), float(it["h"])
    if w <= 0 or h <= 0:
        errs.append("%s w/h 必须为正：%s×%s" % (tag, w, h))
    pts = {}
    for k in ("center", "door", "stop"):
        if is_pt(it[k]):
            pts[k] = (float(it[k][0]), float(it[k][1]))
        else:
            errs.append("%s %s 不是[x,y]数值点" % (tag, k))
    corners, link = it["corners"], it["link"]
    c_ok = isinstance(corners, list) and len(corners) == 4 and all(is_pt(p) for p in corners)
    if not c_ok:
        errs.append(tag + " corners 必须是4个[x,y]数值点")
    l_ok = isinstance(link, list) and len(link) > 0 and all(is_pt(p) for p in link)
    if not l_ok:
        errs.append(tag + " link 必须是非空[x,y]数值点数组")
    if errs or w <= 0 or h <= 0:
        return errs
    cx, cy = pts["center"]
    for key, base in (("door", h / 2), ("stop", h / 2 + STOP_GAP)):
        rx, ry = rotate(0.0, base, angle)
        ex, ey = cx + rx, cy + ry
        d = dist(pts[key], (ex, ey))
        if d > TOL:
            errs.append("%s %s 偏离旋转点 %.4f m（期望 %.4f,%.4f；实际 %.4f,%.4f）"
                        % (tag, key, d, ex, ey, pts[key][0], pts[key][1]))
    if l_ok and dist(link[0], pts["stop"]) > TOL:
        errs.append("%s link[0] 距 stop %.4f m，首点必须是 stop" % (tag, dist(link[0], pts["stop"])))
    if not c_ok:
        return errs
    cps = [(float(p[0]), float(p[1])) for p in corners]
    seen = set()
    for j, (x, y) in enumerate(cps):
        rx, ry = rotate(x - cx, y - cy, -angle)
        if not (close(abs(rx), w / 2) and close(abs(ry), h / 2)):
            errs.append("%s corners[%d] 不是中心旋转的 %.4g×%.4g 矩形角：局部(%.4f,%.4f)"
                        % (tag, j, w, h, rx, ry))
        seen.add((1 if rx >= 0 else -1, 1 if ry >= 0 else -1))
    if len(seen) != 4:
        errs.append(tag + " corners 未覆盖矩形的四个不同角")
    ordered = sorted(cps, key=lambda p: math.atan2(p[1] - cy, p[0] - cx))
    edges = [(ordered[(k + 1) % 4][0] - ordered[k][0], ordered[(k + 1) % 4][1] - ordered[k][1]) for k in range(4)]
    lens = [math.hypot(e[0], e[1]) for e in edges]
    short, long = sorted((w, h))
    sl = sorted(lens)
    if not (close(sl[0], short) and close(sl[1], short) and close(sl[2], long) and close(sl[3], long)):
        errs.append("%s 四边长不符 %.4f/%.4f：%s" % (tag, w, h, [round(v, 4) for v in sl]))
    for k in range(4):
        a, b = edges[k - 1], edges[k]
        if abs(a[0] * b[0] + a[1] * b[1]) > TOL * max(lens[k - 1], lens[k]):
            errs.append("%s 第%d个转角不正交" % (tag, k + 1))
            break
    area = 0.5 * abs(sum(ordered[k][0] * ordered[(k + 1) % 4][1] - ordered[(k + 1) % 4][0] * ordered[k][1] for k in range(4)))
    if not close(area, w * h):
        errs.append("%s 面积 %.4f 与 w×h=%.4f 相差 %.4f" % (tag, area, w * h, abs(area - w * h)))
    return errs


def angle_stats(data):
    angles, rotated = Counter(), 0
    for it in data:
        if not isinstance(it, dict) or not is_num(it.get("angle")):
            continue
        a = round(float(it["angle"]) % 360.0, 4) % 360.0
        angles[a] += 1
        if a > 1e-9:
            rotated += 1
    total = sum(angles.values())
    return total, rotated, angles


def validate(data):
    if not isinstance(data, list):
        return ["根节点必须是数组"], (0, 0, Counter())
    errs = []
    if len(data) != COUNT:
        errs.append("总数应为 %d 栋，实际 %d 栋" % (COUNT, len(data)))
    ids = Counter()
    for i, it in enumerate(data):
        errs.extend(check_item(it, i))
        if isinstance(it, dict) and it.get("id") is not None:
            ids[str(it["id"])] += 1
    dup = [k for k, v in ids.items() if v > 1]
    if dup:
        errs.append("id 重复：" + "、".join(dup))
    return errs, angle_stats(data)


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE / "朝向.json"
    if not path.exists():
        print("未找到 %s；请先由主会话输出该文件，再运行本脚本。" % path)
        return 2
    try:
        data = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, UnicodeError, ValueError) as exc:
        print("读取或解析失败：%s" % exc)
        return 2
    errs, (total, rotated, angles) = validate(data)
    print("文件：%s" % path)
    dist_text = "，".join("%g°×%d" % (a, n) for a, n in sorted(angles.items())) or "无"
    print("旋转统计：可读 %d 栋，已旋转 %d 栋，未旋转 %d 栋；角度分布：%s"
          % (total, rotated, total - rotated, dist_text))
    if errs:
        print("核验未通过：%d 项问题" % len(errs))
        for e in errs[:80]:
            print(" - " + e)
        if len(errs) > 80:
            print(" ... 另有 %d 项" % (len(errs) - 80))
        return 1
    print("核验通过：%d 栋全部符合，容差 %.3f m。" % (len(data), TOL))
    return 0


if __name__ == "__main__":
    sys.exit(main())
