# -*- coding: utf-8 -*-
"""第五版新建筑分层平面图（14 栋、16 层）。

只用 Python 标准库生成同目录的《新建筑分层.svg》，并在生成后解析 XML 自测。
用法：python -B 分层.py
"""
from __future__ import annotations

import math
import re
import sys
import xml.etree.ElementTree as ET
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path

PX = 24.0                   # 平面比例：1 m = 24 px
CARD_W, CARD_H = 524.0, 438.0
GAP_X, GAP_Y = 20.0, 18.0
COLS, ROWS = 4, 4
MARGIN_X = 54.0
HEADER_H = 164.0
SHEET_W = MARGIN_X * 2 + CARD_W * COLS + GAP_X * (COLS - 1)
SHEET_H = HEADER_H + CARD_H * ROWS + GAP_Y * (ROWS - 1) + 46.0
PLAN_ZONE_TOP, PLAN_ZONE_H, BELOW_PX = 61.0, 339.0, 45.0
ROOM_FS, FURN_FS = 12.4, 10.6
REACH_LIMIT = 1.05          # 动线到互动家具的最大距离（米）
EPS = 1e-6

# 配色：米白底、墨绿字、红褐强调
BG = "#F3EDDD"
CARD = "#FFFCF4"
IVORY = "#FBF7EC"
INK = "#173F35"
INK_SOFT = "#45665B"
WALL_IN = "#2B5B4D"
ACCENT = "#A6472D"
ACCENT_DARK = "#7E3522"
ACCENT_SOFT = "#F1D9CB"
ACCENT_PALE = "#FAEEE5"
SAGE = "#DCE8DC"
LINE_SOFT = "#D6CEBC"
ROUTE = "#3E6E5F"
ROOM_TONES = ["#E3ECE0", "#F3E9D3", "#E9E7D8", "#DDE9E2", "#F0E2D4", "#E6ECD9"]
FONT = "Microsoft YaHei, Noto Sans CJK SC, PingFang SC, sans-serif"


def n(v: float) -> str:
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def esc(s: str) -> str:
    return (s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
             .replace('"', "&quot;"))


def text_width(text: str, size: float, weight: int = 400) -> float:
    w = 0.0
    for ch in text:
        if ch == " ":
            w += 0.30 * size
        elif ch in "·•":
            w += 0.50 * size
        elif ch in "→←↑↓":
            w += 1.0 * size
        elif ord(ch) < 128:
            if ch.isupper() or ch.isdigit():
                w += 0.62 * size
            elif ch.isalpha():
                w += 0.56 * size
            else:
                w += 0.40 * size
        else:
            w += 1.0 * size
    if weight >= 600:
        w *= 1.025
    return w


def bbox(x: float, y: float, s: str, size: float, weight: int, anchor: str):
    tw = text_width(s, size, weight)
    if anchor == "middle":
        x0 = x - tw / 2
    elif anchor == "end":
        x0 = x - tw
    else:
        x0 = x
    return (x0, y - 0.86 * size, x0 + tw, y + 0.14 * size)


def text_el(x: float, y: float, s: str, size: float, fill: str = INK,
            weight: int = 400, anchor: str = "start", extra: str = "") -> str:
    return (f'<text x="{n(x)}" y="{n(y)}" font-size="{n(size)}" font-weight="{weight}" '
            f'fill="{fill}" text-anchor="{anchor}"{extra}>{esc(s)}</text>')


# ---------------------------------------------------------------------------
# 图纸数据
# ---------------------------------------------------------------------------
@dataclass(frozen=True)
class Room:
    x: float
    y: float
    w: float
    h: float
    name: str
    tone: int = 0
    align: str = "center"     # 房间名的水平对齐：center / left / right


@dataclass(frozen=True)
class Furn:
    kind: str
    x: float
    y: float
    w: float
    h: float
    label: str
    pos: str = "below"        # below / inside / above
    fs: float = FURN_FS


@dataclass(frozen=True)
class Gap:
    orient: str               # h: 在 y=coord 的墙留口；v: 在 x=coord 的墙留口
    coord: float
    a: float
    b: float


def gh(y: float, center: float, width: float = 0.9) -> Gap:
    return Gap("h", y, center - width / 2, center + width / 2)


def gv(x: float, center: float, width: float = 0.9) -> Gap:
    return Gap("v", x, center - width / 2, center + width / 2)


@dataclass(frozen=True)
class Stair:
    x: float
    y: float
    w: float = 2.4
    h: float = 3.4
    down: bool = False


@dataclass
class FloorPlan:
    floor: int
    rooms: list[Room]
    furns: list[Furn]
    gaps: list[Gap] = field(default_factory=list)
    stair: Stair | None = None
    paths: list[list[tuple[float, float]]] = field(default_factory=list)


@dataclass
class Building:
    code: str
    name: str
    w: float
    d: float
    floors: list[FloorPlan]
    daily: str                 # 页脚右：五人日常或专项约定
    footer_left: str | None = None


# ---------------------------------------------------------------------------
# 几何与墙线
# ---------------------------------------------------------------------------
def rect_of(f: Furn):
    return (f.x, f.y, f.x + f.w, f.y + f.h)


def rects_overlap(a, b, tol: float = 1e-6) -> bool:
    return (min(a[2], b[2]) - max(a[0], b[0]) > tol and
            min(a[3], b[3]) - max(a[1], b[1]) > tol)


def point_seg_dist(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    if abs(dx) < EPS and abs(dy) < EPS:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def orient(a, b, c):
    return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])


def segs_intersect(a, b, c, d) -> bool:
    """含端点接触与共线重叠。"""
    o1, o2 = orient(a, b, c), orient(a, b, d)
    o3, o4 = orient(c, d, a), orient(c, d, b)
    if ((o1 > EPS and o2 < -EPS) or (o1 < -EPS and o2 > EPS)) and \
       ((o3 > EPS and o4 < -EPS) or (o3 < -EPS and o4 > EPS)):
        return True

    def on(p, q, r):
        return (abs(orient(p, q, r)) <= 1e-7 and
                min(p[0], q[0]) - 1e-7 <= r[0] <= max(p[0], q[0]) + 1e-7 and
                min(p[1], q[1]) - 1e-7 <= r[1] <= max(p[1], q[1]) + 1e-7)

    return on(a, b, c) or on(a, b, d) or on(c, d, a) or on(c, d, b)


def seg_rect_hit(a, b, rect, pad: float = 0.0) -> bool:
    x0, y0, x1, y1 = rect[0] - pad, rect[1] - pad, rect[2] + pad, rect[3] + pad
    dx, dy = b[0] - a[0], b[1] - a[1]
    t0, t1 = 0.0, 1.0
    for p, q in ((-dx, a[0] - x0), (dx, x1 - a[0]), (-dy, a[1] - y0), (dy, y1 - a[1])):
        if abs(p) < EPS:
            if q < -EPS:
                return False
        else:
            t = q / p
            if p < 0:
                if t > t1 + EPS:
                    return False
                t0 = max(t0, t)
            else:
                if t < t0 - EPS:
                    return False
                t1 = min(t1, t)
    return t0 <= t1 + EPS


def seg_rect_dist(a, b, rect) -> float:
    x0, y0, x1, y1 = rect
    if seg_rect_hit(a, b, rect):
        return 0.0
    corners = [(x0, y0), (x0, y1), (x1, y0), (x1, y1)]
    edges = [((x0, y0), (x0, y1)), ((x1, y0), (x1, y1)),
             ((x0, y0), (x1, y0)), ((x0, y1), (x1, y1))]
    best = min(point_seg_dist(p[0], p[1], a[0], a[1], b[0], b[1]) for p in corners)
    for e0, e1 in edges:
        best = min(best, point_seg_dist(e0[0], e0[1], a[0], a[1], b[0], b[1]),
                   point_seg_dist(e1[0], e1[1], a[0], a[1], b[0], b[1]),
                   point_seg_dist(a[0], a[1], e0[0], e0[1], e1[0], e1[1]),
                   point_seg_dist(b[0], b[1], e0[0], e0[1], e1[0], e1[1]))
    return best


def _merge(intervals):
    out = []
    for a, b in sorted(intervals):
        if not out or a > out[-1][1] + 1e-6:
            out.append([a, b])
        else:
            out[-1][1] = max(out[-1][1], b)
    return [(a, b) for a, b in out]


def _subtract(intervals, gaps):
    cur = list(intervals)
    for ga, gb in sorted(gaps):
        nxt = []
        for a, b in cur:
            if gb <= a + 1e-7 or ga >= b - 1e-7:
                nxt.append((a, b))
            else:
                if ga > a + 1e-4:
                    nxt.append((a, ga))
                if gb < b - 1e-4:
                    nxt.append((gb, b))
        cur = nxt
    return cur


def compute_walls(plan: FloorPlan, W: float, D: float, check_gaps=True):
    """返回 (h墙, v墙, 去门洞前墙)；h=(y,x0,x1)，v=(x,y0,y1)。"""
    hraw, vraw = defaultdict(list), defaultdict(list)
    for rm in plan.rooms:
        if rm.y > EPS:
            hraw[round(rm.y, 4)].append((rm.x, rm.x + rm.w))
        if rm.y + rm.h < D - EPS:
            hraw[round(rm.y + rm.h, 4)].append((rm.x, rm.x + rm.w))
        if rm.x > EPS:
            vraw[round(rm.x, 4)].append((rm.y, rm.y + rm.h))
        if rm.x + rm.w < W - EPS:
            vraw[round(rm.x + rm.w, 4)].append((rm.y, rm.y + rm.h))
    hraw = {k: _merge(v) for k, v in hraw.items()}
    vraw = {k: _merge(v) for k, v in vraw.items()}
    hg, vg = defaultdict(list), defaultdict(list)
    for g in plan.gaps:
        if g.orient == "h":
            hg[round(g.coord, 4)].append((g.a, g.b))
        else:
            vg[round(g.coord, 4)].append((g.a, g.b))
    if check_gaps:
        for coord, gs in hg.items():
            raw = hraw.get(coord, [])
            for ga, gb in gs:
                cover = sum(max(0.0, min(gb, b) - max(ga, a)) for a, b in raw)
                if cover < (gb - ga) - 1e-4:
                    raise AssertionError(f"门洞不落在内墙上: h y={coord} [{ga},{gb}]")
        for coord, gs in vg.items():
            raw = vraw.get(coord, [])
            for ga, gb in gs:
                cover = sum(max(0.0, min(gb, b) - max(ga, a)) for a, b in raw)
                if cover < (gb - ga) - 1e-4:
                    raise AssertionError(f"门洞不落在内墙上: v x={coord} [{ga},{gb}]")
    hwalls, vwalls = [], []
    for coord, segs in hraw.items():
        for a, b in _subtract(segs, hg.get(coord, [])):
            hwalls.append((coord, a, b))
    for coord, segs in vraw.items():
        for a, b in _subtract(segs, vg.get(coord, [])):
            vwalls.append((coord, a, b))
    return hwalls, vwalls, (hraw, vraw)


# ---------------------------------------------------------------------------
# 图元：家具、楼梯、图例
# ---------------------------------------------------------------------------
def icon_svg(kind: str, x: float, y: float, w: float, h: float) -> str:
    """家具图标；均为红褐描边、浅红褐底，表示可互动。"""
    st = f'fill="{ACCENT_PALE}" stroke="{ACCENT}" stroke-width="1.3"'
    parts = []
    if kind in ("table", "desk"):
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="3" {st}/>')
        if w > 20 and h > 11:
            parts.append(f'<rect x="{n(x + 3.2)}" y="{n(y + 3.2)}" width="{n(w - 6.4)}" height="{n(h - 6.4)}" rx="1.5" fill="none" stroke="{ACCENT}" stroke-width="0.55" opacity="0.5"/>')
        if w > 44 and h > 18:
            for k in (-1, 1):
                parts.append(f'<line x1="{n(x + w / 2 + k * 7)}" y1="{n(y + 5)}" x2="{n(x + w / 2 + k * 7)}" y2="{n(y + h - 5)}" stroke="{ACCENT}" stroke-width="0.5" opacity="0.35"/>')
    elif kind == "counter":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="2.5" {st}/>')
        ly = y + h * 0.34
        parts.append(f'<line x1="{n(x + 2.5)}" y1="{n(ly)}" x2="{n(x + w - 2.5)}" y2="{n(ly)}" stroke="{ACCENT}" stroke-width="0.6" opacity="0.55"/>')
        if w > 28:
            for i in range(3):
                parts.append(f'<circle cx="{n(x + 7 + i * 8)}" cy="{n(y + h * 0.67)}" r="1.25" fill="none" stroke="{ACCENT}" stroke-width="0.6" opacity="0.65"/>')
    elif kind == "shelf":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="2" {st}/>')
        if h > 13:
            for frac in (0.34, 0.67):
                parts.append(f'<line x1="{n(x + 1.5)}" y1="{n(y + h * frac)}" x2="{n(x + w - 1.5)}" y2="{n(y + h * frac)}" stroke="{ACCENT}" stroke-width="0.55" opacity="0.55"/>')
            i = 0
            bx = x + 4.5
            while bx < x + w - 3:
                top = y + 3.0 if i % 2 == 0 else y + h * 0.36
                parts.append(f'<line x1="{n(bx)}" y1="{n(top)}" x2="{n(bx)}" y2="{n(top + h * 0.20 + (i % 3) * 1.2)}" stroke="{ACCENT}" stroke-width="0.7" opacity="0.55"/>')
                bx += 6.5
                i += 1
    elif kind == "locker":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="2" {st}/>')
        cnt = max(2, int(round(w / 15)))
        for i in range(1, cnt):
            lx = x + w * i / cnt
            parts.append(f'<line x1="{n(lx)}" y1="{n(y + 1.5)}" x2="{n(lx)}" y2="{n(y + h - 1.5)}" stroke="{ACCENT}" stroke-width="0.6" opacity="0.55"/>')
        for i in range(cnt):
            cx = x + w * (i + 0.5) / cnt
            parts.append(f'<circle cx="{n(cx)}" cy="{n(y + h * 0.52)}" r="0.95" fill="{ACCENT}" opacity="0.75"/>')
    elif kind in ("pool", "tub"):
        rx = min(9.0, h / 2)
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="{n(rx)}" {st}/>')
        for k, frac in enumerate((0.76, 0.88)):
            yy = y + h * frac
            x1, x2 = x + 5, x + w - 5
            if x2 - x1 > 12:
                seg = (x2 - x1) / 4
                d = f"M{n(x1)} {n(yy)} q{n(seg / 2)} -2.2 {n(seg)} 0 t{n(seg)} 0 t{n(seg)} 0 t{n(seg)} 0"
                parts.append(f'<path d="{d}" fill="none" stroke="{ACCENT}" stroke-width="0.65" opacity="0.55"/>')
    elif kind == "bed":
        rx = min(6.0, h / 2)
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="{n(rx)}" {st}/>')
        pw = min(13.0, w * 0.23)
        parts.append(f'<rect x="{n(x + 3)}" y="{n(y + 3)}" width="{n(pw)}" height="{n(h - 6)}" rx="2" fill="{CARD}" stroke="{ACCENT}" stroke-width="0.65"/>')
        parts.append(f'<line x1="{n(x + pw + 7)}" y1="{n(y + 1.5)}" x2="{n(x + pw + 7)}" y2="{n(y + h - 1.5)}" stroke="{ACCENT}" stroke-width="0.6" opacity="0.55"/>')
        parts.append(f'<line x1="{n(x + pw + 11)}" y1="{n(y + 4)}" x2="{n(x + w - 4)}" y2="{n(y + h - 4)}" stroke="{ACCENT}" stroke-width="0.45" opacity="0.32"/>')
    elif kind == "stove":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="2.5" {st}/>')
        cnt = 3 if w > 48 else 2
        for i in range(cnt):
            cx = x + w * (i + 0.5) / cnt
            cy = y + h * 0.52
            rr = min(h * 0.24, 5.3, w / (cnt * 2.6))
            parts.append(f'<circle cx="{n(cx)}" cy="{n(cy)}" r="{n(rr)}" fill="{CARD}" stroke="{ACCENT}" stroke-width="0.7"/>')
            parts.append(f'<circle cx="{n(cx)}" cy="{n(cy)}" r="{n(rr * 0.35)}" fill="{ACCENT}" opacity="0.65"/>')
    elif kind == "piano":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="2.5" {st}/>')
        kh = max(5.0, h * 0.36)
        ky = y + h - kh - 2.0
        parts.append(f'<rect x="{n(x + 2.5)}" y="{n(ky)}" width="{n(w - 5)}" height="{n(kh)}" rx="1" fill="{CARD}" stroke="{ACCENT}" stroke-width="0.6"/>')
        kx = x + 6.5
        while kx < x + w - 4:
            parts.append(f'<rect x="{n(kx)}" y="{n(ky)}" width="1.8" height="{n(kh * 0.6)}" fill="{ACCENT}" opacity="0.75"/>')
            kx += 5.0
    elif kind == "bench":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="3" {st}/>')
        sx = x + 7.0
        while sx < x + w - 4:
            parts.append(f'<line x1="{n(sx)}" y1="{n(y + 2.2)}" x2="{n(sx)}" y2="{n(y + h - 2.2)}" stroke="{ACCENT}" stroke-width="0.55" opacity="0.45"/>')
            sx += 7.0
    elif kind == "plant":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="2.5" {st}/>')
        cnt = max(2, int(w // 15))
        for i in range(cnt):
            cx = x + w * (i + 0.5) / cnt
            cy = y + h * 0.44
            rr = min(h * 0.25, 4.5, w / (cnt * 3.2))
            parts.append(f'<circle cx="{n(cx - rr * 0.55)}" cy="{n(cy + rr * 0.2)}" r="{n(rr)}" fill="#D5E4D2" stroke="#4F7C6C" stroke-width="0.6"/>')
            parts.append(f'<circle cx="{n(cx + rr * 0.55)}" cy="{n(cy - rr * 0.15)}" r="{n(rr)}" fill="#E1EBD8" stroke="#4F7C6C" stroke-width="0.6"/>')
            parts.append(f'<line x1="{n(cx)}" y1="{n(cy + rr * 0.7)}" x2="{n(cx)}" y2="{n(y + h - 2.5)}" stroke="#4F7C6C" stroke-width="0.7"/>')
    elif kind == "stage":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="2.5" {st}/>')
        fy = y + h - 3.6
        fx = x + 7
        while fx < x + w - 4:
            parts.append(f'<circle cx="{n(fx)}" cy="{n(fy)}" r="1.15" fill="{ACCENT}" opacity="0.7"/>')
            fx += 10
        parts.append(f'<line x1="{n(x + 4)}" y1="{n(y + 4)}" x2="{n(x + w - 4)}" y2="{n(y + 4)}" stroke="{ACCENT}" stroke-width="0.5" opacity="0.35" stroke-dasharray="3 2.5"/>')
    elif kind == "mirror":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="{n(min(6, h / 2))}" {st}/>')
        parts.append(f'<rect x="{n(x + 3)}" y="{n(y + 2.8)}" width="{n(w - 6)}" height="{n(h - 5.6)}" rx="2" fill="{CARD}" stroke="{ACCENT}" stroke-width="0.55" opacity="0.8"/>')
        if w > 24:
            parts.append(f'<line x1="{n(x + 6)}" y1="{n(y + h * 0.62)}" x2="{n(x + 6 + min(12, w * 0.25))}" y2="{n(y + h * 0.30)}" stroke="{ACCENT}" stroke-width="0.6" opacity="0.55"/>')
    elif kind == "camera":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="3" {st}/>')
        bump_w = w * 0.36
        parts.append(f'<rect x="{n(x + w * 0.18)}" y="{n(y - 2.4)}" width="{n(bump_w)}" height="4.5" rx="1.2" fill="{ACCENT_PALE}" stroke="{ACCENT}" stroke-width="1.1"/>')
        rr = min(h * 0.28, 5.8, w * 0.22)
        parts.append(f'<circle cx="{n(x + w * 0.55)}" cy="{n(y + h * 0.54)}" r="{n(rr)}" fill="{CARD}" stroke="{ACCENT}" stroke-width="0.85"/>')
        parts.append(f'<circle cx="{n(x + w * 0.55)}" cy="{n(y + h * 0.54)}" r="{n(rr * 0.45)}" fill="{ACCENT}" opacity="0.65"/>')
        parts.append(f'<circle cx="{n(x + w - 7)}" cy="{n(y + h * 0.32)}" r="1.25" fill="{ACCENT}" opacity="0.7"/>')
    elif kind == "trough":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="3" {st}/>')
        cx = x + 7
        while cx < x + w - 5:
            parts.append(f'<circle cx="{n(cx)}" cy="{n(y + h * 0.5)}" r="1.15" fill="{ACCENT}" opacity="0.5"/>')
            cx += 7.5
    elif kind == "shower":
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="2.5" {st}/>')
        cnt = 3 if w > 34 else 2
        for i in range(cnt):
            cx = x + w * (i + 0.5) / cnt
            parts.append(f'<line x1="{n(cx)}" y1="{n(y + 3)}" x2="{n(cx)}" y2="{n(y + h * 0.46)}" stroke="{ACCENT}" stroke-width="1.1"/>')
            parts.append(f'<path d="M{n(cx - 3.6)} {n(y + h * 0.46)} L{n(cx + 3.6)} {n(y + h * 0.46)} L{n(cx + 2)} {n(y + h * 0.62)} L{n(cx - 2)} {n(y + h * 0.62)} Z" fill="{ACCENT}" opacity="0.65"/>')
            for k in (-1, 0, 1):
                parts.append(f'<circle cx="{n(cx + k * 3.2)}" cy="{n(y + h * 0.82)}" r="0.85" fill="{ACCENT}" opacity="0.6"/>')
    else:
        parts.append(f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="3" {st}/>')
    return "".join(parts)


def stair_svg(st: Stair) -> str:
    sx, sy, sw, sh = st.x * PX, st.y * PX, st.w * PX, st.h * PX
    out = [f'<g data-role="stair" data-x="{n(st.x)}" data-y="{n(st.y)}" data-w="{n(st.w)}" data-h="{n(st.h)}">']
    out.append(f'<rect x="{n(sx)}" y="{n(sy)}" width="{n(sw)}" height="{n(sh)}" rx="2.5" fill="{SAGE}" stroke="{INK}" stroke-width="1.35"/>')
    ty = sy + 7.0
    while ty < sy + sh - 3.5:
        out.append(f'<line x1="{n(sx + 2)}" y1="{n(ty)}" x2="{n(sx + sw - 2)}" y2="{n(ty)}" stroke="#6B8C7C" stroke-width="0.75" opacity="0.75"/>')
        ty += 7.4
    # 右侧上行/下行箭头
    ax = sx + sw - 8.5
    if st.down:
        y_tail, y_tip = sy + 8.0, sy + sh - 7.0
    else:
        y_tail, y_tip = sy + sh - 8.0, sy + 7.0
    out.append(f'<line x1="{n(ax)}" y1="{n(y_tail)}" x2="{n(ax)}" y2="{n(y_tip)}" stroke="{ACCENT}" stroke-width="1.5"/>')
    sgn = 1 if y_tip > y_tail else -1
    out.append(f'<path d="M{n(ax)} {n(y_tip)} L{n(ax - 3.6)} {n(y_tip - sgn * 6)} L{n(ax + 3.6)} {n(y_tip - sgn * 6)} Z" fill="{ACCENT}"/>')
    # 居中标签牌，遮住踏步线
    pw, ph = 39.0, 27.0
    px0 = sx + 3.5
    py0 = sy + sh / 2 - ph / 2
    out.append(f'<rect x="{n(px0)}" y="{n(py0)}" width="{n(pw)}" height="{n(ph)}" rx="4" fill="{CARD}" stroke="#8C9E90" stroke-width="0.8"/>')
    cx = px0 + pw / 2
    out.append(text_el(cx, py0 + 11.2, "楼梯", 10.5, INK, 700, "middle"))
    out.append(text_el(cx, py0 + 22.4, "下至一层" if st.down else "上至二层", 8.8, ACCENT, 600, "middle"))
    out.append("</g>")
    return "".join(out)


# ---------------------------------------------------------------------------
# 面板绘制（含文字框、重叠、可达性检查）
# ---------------------------------------------------------------------------
class Panel:
    def __init__(self, b: Building, plan: FloorPlan):
        self.b = b
        self.plan = plan
        self.labels = []          # (x0,y0,x1,y1,text,kind,room_name)
        self.card_x = 0.0
        self.card_y = 0.0
        self.bx = (CARD_W - b.w * PX) / 2
        self.bh = b.d * PX
        self.bw = b.w * PX
        self.plan_top = PLAN_ZONE_TOP + (PLAN_ZONE_H - (self.bh + BELOW_PX)) / 2
        self.parts = []

    def lab(self, x, y, s, size, fill=INK, weight=400, anchor="start",
            kind="note", room=None):
        self.parts.append(text_el(x, y, s, size, fill, weight, anchor))
        x0, y0, x1, y1 = bbox(x, y, s, size, weight, anchor)
        self.labels.append((x0, y0, x1, y1, s, kind, room))
        return (x0, y0, x1, y1)

    def plab(self, lx, ly, s, size, fill=INK, weight=400, anchor="middle",
             kind="note", room=None):
        # 平面组内的文字用组内坐标绘制；文字框仍记到面板坐标，便于统一查重叠。
        self.parts.append(text_el(lx, ly, s, size, fill, weight, anchor))
        x0, y0, x1, y1 = bbox(lx + self.bx, ly + self.plan_top, s, size, weight, anchor)
        self.labels.append((x0, y0, x1, y1, s, kind, room))
        return (x0, y0, x1, y1)

    def render(self, gx: float, gy: float) -> str:
        b, plan = self.b, self.plan
        self.card_x, self.card_y = gx, gy
        bx, pt, bw, bh = self.bx, self.plan_top, self.bw, self.bh
        P = self.parts
        P.append(f'<g class="floor-panel" data-code="{esc(b.code)}" data-floor="{plan.floor}" '
                 f'data-w="{n(b.w)}" data-d="{n(b.d)}" data-scale="{n(PX)}" '
                 f'transform="translate({n(gx)} {n(gy)})">')
        # 卡片底与顶栏
        P.append(f'<rect x="0" y="0" width="{n(CARD_W)}" height="{n(CARD_H)}" rx="12" fill="{CARD}" stroke="#C8D0C2" stroke-width="1.2"/>')
        id_w = 44.0
        P.append(f'<rect x="20" y="12" width="{n(id_w)}" height="22" rx="6" fill="{INK}"/>')
        P.append(text_el(20 + id_w / 2, 27.2, b.code, 11.6, CARD, 700, "middle",
                         ' letter-spacing="0.4"'))
        self.labels.append((*bbox(20 + id_w / 2, 27.2, b.code, 11.6, 700, "middle"), b.code, "header", None))
        P.append(text_el(72, 30.5, b.name, 21.0, INK, 700))
        self.labels.append((*bbox(72, 30.5, b.name, 21.0, 700, "start"), b.name, "header", None))
        badge = f"{'一层' if plan.floor == 1 else '二层'} · {plan.floor}F"
        bwid = text_width(badge, 12.4, 700) + 22.0
        bx0 = CARD_W - 20.0 - bwid
        P.append(f'<rect x="{n(bx0)}" y="10.5" width="{n(bwid)}" height="24" rx="12" fill="{ACCENT}"/>')
        P.append(text_el(bx0 + bwid / 2, 26.6, badge, 12.4, CARD, 700, "middle"))
        self.labels.append((*bbox(bx0 + bwid / 2, 26.6, badge, 12.4, 700, "middle"), badge, "header", None))
        meta = f"外廓 {n(b.w)} × {n(b.d)} m　·　{'共 2 层' if len(b.floors) == 2 else '单层'}"
        P.append(text_el(20, 50.5, meta, 11.8, INK_SOFT, 500))
        self.labels.append((*bbox(20, 50.5, meta, 11.8, 500, "start"), meta, "meta", None))
        P.append(f'<line x1="20" y1="61" x2="{n(CARD_W - 20)}" y2="61" stroke="{LINE_SOFT}" stroke-width="1"/>')

        # 平面组
        P.append(f'<g class="plan" transform="translate({n(bx)} {n(pt)})">')
        # 房间底色
        for rm in plan.rooms:
            P.append(f'<rect data-role="room" data-name="{esc(rm.name)}" x="{n(rm.x * PX)}" y="{n(rm.y * PX)}" '
                     f'width="{n(rm.w * PX)}" height="{n(rm.h * PX)}" fill="{ROOM_TONES[rm.tone % len(ROOM_TONES)]}"/>')
        # 通行线
        for poly in plan.paths:
            pts = " ".join(f"{n(x * PX)},{n(y * PX)}" for x, y in poly)
            P.append(f'<polyline data-role="route" points="{pts}" fill="none" stroke="{ROUTE}" '
                     f'stroke-width="1.6" stroke-dasharray="4 3" stroke-linecap="round" stroke-linejoin="round" opacity="0.9"/>')
        if plan.paths:
            ends = {}
            for poly in plan.paths:
                for pt_ in (poly[0], poly[-1]):
                    ends[(round(pt_[0], 3), round(pt_[1], 3))] = pt_
            for x, y in ends.values():
                P.append(f'<circle cx="{n(x * PX)}" cy="{n(y * PX)}" r="1.7" fill="{ROUTE}"/>')
        # 家具图标 + 家具名
        furn_label_specs = []
        for f in plan.furns:
            fx, fy, fw, fh = f.x * PX, f.y * PX, f.w * PX, f.h * PX
            P.append(f'<g data-role="furn" data-kind="{f.kind}" data-label="{esc(f.label)}">')
            P.append(icon_svg(f.kind, fx, fy, fw, fh))
            P.append("</g>")
            if f.pos == "inside":
                base = fy + fh * 0.48 if f.kind in ("pool", "tub") else fy + fh / 2 + f.fs * 0.36
                anchor = "middle"
                tx = fx + fw / 2
            elif f.pos == "above":
                base = fy - 3.2
                anchor = "middle"
                tx = fx + fw / 2
            else:
                base = fy + fh + f.fs + 1.0
                anchor = "middle"
                tx = fx + fw / 2
            furn_label_specs.append((tx, base, f.label, f.fs, anchor, f))
        # 楼梯
        if plan.stair:
            P.append(stair_svg(plan.stair))
        # 墙线
        hwalls, vwalls, _ = compute_walls(plan, b.w, b.d)
        for y, x0, x1 in hwalls:
            P.append(f'<line data-role="wall-in" x1="{n(x0 * PX)}" y1="{n(y * PX)}" x2="{n(x1 * PX)}" y2="{n(y * PX)}" stroke="{WALL_IN}" stroke-width="1.35" stroke-linecap="square"/>')
        for x, y0, y1 in vwalls:
            P.append(f'<line data-role="wall-in" x1="{n(x * PX)}" y1="{n(y0 * PX)}" x2="{n(x * PX)}" y2="{n(y1 * PX)}" stroke="{WALL_IN}" stroke-width="1.35" stroke-linecap="square"/>')
        door_l, door_r = b.w / 2 - 0.9, b.w / 2 + 0.9
        if plan.floor == 1:
            pts = [(door_l * PX, bh), (0, bh), (0, 0), (bw, 0), (bw, bh), (door_r * PX, bh)]
            P.append(f'<polyline data-role="outer" points="{" ".join(f"{n(x)},{n(y)}" for x, y in pts)}" fill="none" stroke="{INK}" stroke-width="2.4" stroke-linejoin="miter" stroke-linecap="butt"/>')
            # 原门门槛、门框与向内箭头
            P.append(f'<rect data-role="south-door" x="{n(door_l * PX)}" y="{n(bh - 1.3)}" width="{n(1.8 * PX)}" height="2.6" fill="{ACCENT}"/>')
            for xx in (door_l * PX, door_r * PX):
                P.append(f'<line x1="{n(xx)}" y1="{n(bh - 4)}" x2="{n(xx)}" y2="{n(bh + 4)}" stroke="{ACCENT}" stroke-width="1.6"/>')
            cx = b.w / 2 * PX
            P.append(f'<line x1="{n(cx)}" y1="{n(bh + 11.5)}" x2="{n(cx)}" y2="{n(bh - 5)}" stroke="{ACCENT}" stroke-width="1.8"/>')
            P.append(f'<path d="M{n(cx)} {n(bh - 11.5)} L{n(cx - 4.2)} {n(bh - 4.4)} L{n(cx + 4.2)} {n(bh - 4.4)} Z" fill="{ACCENT}"/>')
        else:
            P.append(f'<polyline data-role="outer" points="0,0 {n(bw)},0 {n(bw)},{n(bh)} 0,{n(bh)} 0,0" fill="none" stroke="{INK}" stroke-width="2.4" stroke-linejoin="miter"/>')
        # 房间名
        for rm in plan.rooms:
            fs = ROOM_FS
            if rm.align == "left":
                tx = rm.x * PX + 6.0
                anc = "start"
            elif rm.align == "right":
                tx = (rm.x + rm.w) * PX - 6.0
                anc = "end"
            else:
                tx = (rm.x + rm.w / 2) * PX
                anc = "middle"
            ty = rm.y * PX + 16.5
            self.plab(tx, ty, rm.name, fs, INK, 700, anc, "room", rm.name)
        # 家具名
        for tx, base, s, fs, anc, f in furn_label_specs:
            self.plab(tx, base, s, fs, INK, 600, anc, "furn", None)
        # 指北针
        ccx, ctop = bw + 26.0, -1.0
        P.append(f'<g data-role="north">')
        self.plab(ccx, ctop + 10.5, "北", 10.8, INK, 700, "middle", "compass", None)
        P.append(f'<line x1="{n(ccx)}" y1="{n(ctop + 34)}" x2="{n(ccx)}" y2="{n(ctop + 20)}" stroke="{INK}" stroke-width="1.5"/>')
        P.append(f'<path d="M{n(ccx)} {n(ctop + 13.5)} L{n(ccx - 4.4)} {n(ctop + 22)} L{n(ccx + 4.4)} {n(ctop + 22)} Z" fill="{ACCENT}"/>')
        P.append("</g>")
        P.append("</g>")  # end plan（尺寸线、页脚改用面板坐标，不再吃 plan 平移）
        # 尺寸线：进深（左）与面宽（下）
        dim_col = INK_SOFT
        lx = bx - 25.0
        P.append(f'<g data-role="dim-depth">')
        P.append(f'<line x1="{n(lx)}" y1="{n(pt)}" x2="{n(lx)}" y2="{n(pt + bh)}" stroke="{dim_col}" stroke-width="1"/>')
        for yy in (pt, pt + bh):
            P.append(f'<line x1="{n(lx - 4)}" y1="{n(yy)}" x2="{n(bx - 3)}" y2="{n(yy)}" stroke="{dim_col}" stroke-width="0.9"/>')
            P.append(f'<line x1="{n(lx - 3)}" y1="{n(yy + 3)}" x2="{n(lx + 3)}" y2="{n(yy - 3)}" stroke="{dim_col}" stroke-width="1.1"/>')
        P.append(text_el(bx - 37.0, pt + bh / 2, f"{n(b.d)} m", 11.2, dim_col, 600, "middle",
                         f' transform="rotate(-90 {n(bx - 37.0)} {n(pt + bh / 2)})"'))
        self.labels.append((bx - 37.0 - 6.4, pt + bh / 2 - 13, bx - 37.0 + 6.4, pt + bh / 2 + 13,
                            f"{n(b.d)} m", "dim", None))
        P.append("</g>")
        dim_y = pt + bh + 43.0
        P.append(f'<g data-role="dim-width">')
        P.append(f'<line x1="{n(bx)}" y1="{n(dim_y)}" x2="{n(bx + bw)}" y2="{n(dim_y)}" stroke="{dim_col}" stroke-width="1"/>')
        for xx in (bx, bx + bw):
            P.append(f'<line x1="{n(xx)}" y1="{n(pt + bh + 3)}" x2="{n(xx)}" y2="{n(dim_y + 4)}" stroke="{dim_col}" stroke-width="0.9"/>')
            P.append(f'<line x1="{n(xx - 3)}" y1="{n(dim_y + 3)}" x2="{n(xx + 3)}" y2="{n(dim_y - 3)}" stroke="{dim_col}" stroke-width="1.1"/>')
        wtext = f"{n(b.w)} m"
        wtw = text_width(wtext, 11.2, 600)
        P.append(f'<rect x="{n(bx + bw / 2 - wtw / 2 - 4)}" y="{n(dim_y - 16.8)}" width="{n(wtw + 8)}" height="14" rx="2" fill="{CARD}"/>')
        P.append(text_el(bx + bw / 2, dim_y - 5, wtext, 11.2, dim_col, 600, "middle"))
        self.labels.append((*bbox(bx + bw / 2, dim_y - 5, wtext, 11.2, 600, "middle"), wtext, "dim", None))
        P.append("</g>")
        if plan.floor == 1:
            self.lab(bx + b.w / 2 * PX, pt + bh + 25.0, "南门 1.8 m", 11.2, ACCENT, 700, "middle", "door", None)
        else:
            self.lab(bx + b.w / 2 * PX, pt + bh + 25.0, "楼梯同位返回一层", 10.8, ACCENT, 600, "middle", "stair-note", None)
        # 页脚（已在面板坐标内）
        P.append(f'<line x1="20" y1="404" x2="{n(CARD_W - 20)}" y2="404" stroke="{LINE_SOFT}" stroke-width="1"/>')
        if b.footer_left:
            left = b.footer_left
        elif plan.floor == 1:
            left = "原门进出：南门居中 1.8 m"
        elif len(b.floors) == 2:
            left = "原门进出：一层南门 · 二层经同位楼梯返回"
        else:
            left = "原门进出：南门居中 1.8 m"
        self.lab(20, 423, left, 10.2, INK_SOFT, 500, "start", "footer", None)
        self.lab(CARD_W - 20, 423, b.daily, 10.2, ACCENT, 600, "end", "footer", None)
        P.append("</g>")
        return "".join(P)

    def check(self):
        b, plan = self.b, self.plan
        errs = []
        # 1) 文字框不越卡片、不互相压叠
        for x0, y0, x1, y1, s, kind, room in self.labels:
            if x0 < 2 or y0 < 2 or x1 > CARD_W - 2 or y1 > CARD_H - 2:
                errs.append(f"文字越出卡片: {s} ({x0:.1f},{y0:.1f},{x1:.1f},{y1:.1f})")
        L = self.labels
        for i in range(len(L)):
            a = L[i]
            for j in range(i + 1, len(L)):
                c = L[j]
                if min(a[2], c[2]) - max(a[0], c[0]) > 0.15 and min(a[3], c[3]) - max(a[1], c[1]) > 0.15:
                    errs.append(f"文字重叠: 「{a[4]}」×「{c[4]}」")
        # 2) 房间名在家具、楼梯、房间边界内；家具名不出房间
        fx0, fy0 = self.bx, self.plan_top
        offset_labels = []
        for x0, y0, x1, y1, s, kind, room in self.labels:
            offset_labels.append((x0 - fx0, y0 - fy0, x1 - fx0, y1 - fy0, s, kind, room))
        for rm in plan.rooms:
            rb = (rm.x * PX, rm.y * PX, (rm.x + rm.w) * PX, (rm.y + rm.h) * PX)
            rl = [l for l in offset_labels if l[5] == "room" and l[6] == rm.name]
            for l in rl:
                if l[0] < rb[0] + 2 or l[2] > rb[2] - 2 or l[1] < rb[1] + 2 or l[3] > rb[3] - 2:
                    errs.append(f"房间名越出房间: {rm.name} ({l[0]:.1f},{l[1]:.1f},{l[2]:.1f},{l[3]:.1f}) vs {rb}")
                for f in plan.furns:
                    fr = (f.x * PX, f.y * PX, (f.x + f.w) * PX, (f.y + f.h) * PX)
                    if rects_overlap(l[:4], fr, 0.1):
                        errs.append(f"房间名压住家具: {rm.name} × {f.label}")
                if plan.stair:
                    sr = (plan.stair.x * PX, plan.stair.y * PX, (plan.stair.x + plan.stair.w) * PX, (plan.stair.y + plan.stair.h) * PX)
                    if rects_overlap(l[:4], sr, 0.1):
                        errs.append(f"房间名压住楼梯: {rm.name}")
            # 家具名: 在本房间内，不压图标/其他家具
            for f in plan.furns:
                fr = (f.x * PX, f.y * PX, (f.x + f.w) * PX, (f.y + f.h) * PX)
                if fr[0] >= rb[0] - 0.01 and fr[2] <= rb[2] + 0.01 and fr[1] >= rb[1] - 0.01 and fr[3] <= rb[3] + 0.01:
                    for l in offset_labels:
                        if l[5] == "furn" and l[4] == f.label and rects_overlap(l[:4], fr, 0.1) is False:
                            # 只挑与图标相交或落在房间外的同名标签（用最近位置判定）
                            pass
        # 更稳妥：逐个房间找“标签中心在房间内”的家具标签，要求它完整落在同一房间
        for rm in plan.rooms:
            rb = (rm.x * PX, rm.y * PX, (rm.x + rm.w) * PX, (rm.y + rm.h) * PX)
            for f in plan.furns:
                fr = (f.x * PX, f.y * PX, (f.x + f.w) * PX, (f.y + f.h) * PX)
                if fr[0] >= rb[0] - 1e-3 and fr[2] <= rb[2] + 1e-3 and fr[1] >= rb[1] - 1e-3 and fr[3] <= rb[3] + 1e-3:
                    for l in offset_labels:
                        if l[5] != "furn" or l[4] != f.label:
                            continue
                        cx, cy = (l[0] + l[2]) / 2, (l[1] + l[3]) / 2
                        if rb[0] - 1 <= cx <= rb[2] + 1 and rb[1] - 1 <= cy <= rb[3] + 1:
                            if l[0] < rb[0] + 1 or l[2] > rb[2] - 1 or l[1] < rb[1] + 1 or l[3] > rb[3] - 1:
                                errs.append(f"家具名越出房间 {rm.name}: {f.label} ({l[0]:.1f},{l[1]:.1f},{l[2]:.1f},{l[3]:.1f}) room={rb}")
                        for g in plan.furns:
                            gr = (g.x * PX, g.y * PX, (g.x + g.w) * PX, (g.y + g.h) * PX)
                            if g is not f and rects_overlap(l[:4], gr, 0.1):
                                errs.append(f"家具名压住别家家具: {f.label} × {g.label} ({rm.name})")
                        if plan.stair:
                            sr = (plan.stair.x * PX, plan.stair.y * PX, (plan.stair.x + plan.stair.w) * PX, (plan.stair.y + plan.stair.h) * PX)
                            if rects_overlap(l[:4], sr, 0.1):
                                errs.append(f"家具名压住楼梯: {f.label}")
        # 3) 通行线不穿文字框
        for poly in plan.paths:
            for (ax, ay), (bx_, by_) in zip(poly, poly[1:]):
                a = (ax * PX, ay * PX)
                c = (bx_ * PX, by_ * PX)
                for l in offset_labels:
                    if l[5] not in ("room", "furn", "stair-note"):
                        continue
                    box = (l[0] - 0.4, l[1] - 0.4, l[2] + 0.4, l[3] + 0.4)
                    if seg_rect_hit(a, c, box):
                        errs.append(f"动线穿过文字「{l[4]}」 at {poly}")
                        break
        if errs:
            tag = f"{b.code} {b.name} {plan.floor}F"
            raise AssertionError(tag + " 面板检查失败:\n  - " + "\n  - ".join(errs[:12]))


# ---------------------------------------------------------------------------
# 平面数据自测
# ---------------------------------------------------------------------------
def validate_plan(b: Building, plan: FloorPlan):
    tag = f"{b.code}-{plan.floor}F"
    W, D = b.w, b.d
    errs = []
    # 房间
    rbs = []
    for rm in plan.rooms:
        rb = (rm.x, rm.y, rm.x + rm.w, rm.y + rm.h)
        if rm.x < -EPS or rm.y < -EPS or rm.x + rm.w > W + EPS or rm.y + rm.h > D + EPS:
            errs.append(f"房间越界: {rm.name}")
        for name, ob in rbs:
            if rects_overlap(rb, ob, 1e-5):
                errs.append(f"房间重叠: {rm.name} × {name}")
        rbs.append((rm.name, rb))
    # 家具
    for f in plan.furns:
        fr = rect_of(f)
        if fr[0] < -EPS or fr[1] < -EPS or fr[2] > W + EPS or fr[3] > D + EPS:
            errs.append(f"家具越界: {f.label}")
        if not any(rects_overlap(fr, rb, -0.02) and fr[0] >= rb[0] - 0.011 and fr[2] <= rb[2] + 0.011 and
                   fr[1] >= rb[1] - 0.011 and fr[3] <= rb[3] + 0.011 for _, rb in rbs):
            errs.append(f"家具不在房间内: {f.label} {fr}")
        if plan.stair:
            sr = (plan.stair.x, plan.stair.y, plan.stair.x + plan.stair.w, plan.stair.y + plan.stair.h)
            if rects_overlap(fr, sr, 1e-5):
                errs.append(f"家具压住楼梯: {f.label}")
    for i, f in enumerate(plan.furns):
        for g in plan.furns[i + 1:]:
            if rects_overlap(rect_of(f), rect_of(g), 0.02):
                errs.append(f"家具重叠: {f.label} × {g.label}")
    # 楼梯
    if plan.stair:
        st = plan.stair
        if st.x < EPS or st.y < EPS or st.x + st.w > W - EPS or st.y + st.h > D - EPS:
            errs.append("楼梯越界")
        if st.down != (plan.floor == 2):
            errs.append("楼梯方向与楼层不符")
        if abs(st.w - 2.4) > 1e-6 or abs(st.h - 3.4) > 1e-6:
            errs.append("楼梯尺寸应为 2.4 × 3.4 m")
    if len(b.floors) == 1 and plan.stair:
        errs.append("单层建筑不应有楼梯")
    if len(b.floors) == 2:
        if not plan.stair:
            errs.append("二层建筑缺少楼梯")
        elif plan.floor == 1 and plan.rooms and not plan.stair.down:
            pass
    # 墙与门洞
    try:
        hwalls, vwalls, _ = compute_walls(plan, W, D)
    except AssertionError as exc:
        errs.append(str(exc))
        hwalls, vwalls = [], []
    for g in plan.gaps:
        if g.b - g.a < 0.6 - EPS:
            errs.append(f"门洞过窄: {g}")
    # 通行线
    if not plan.paths:
        errs.append("缺少通行线")
    start_pt = (W / 2, D) if plan.floor == 1 else None
    all_segs = []
    for poly in plan.paths:
        if len(poly) < 2:
            errs.append("通行线少于 2 点")
            continue
        for x, y in poly:
            if x < -0.02 or x > W + 0.02 or y < -0.02 or y > D + 0.02:
                errs.append(f"动线越出建筑: {(x, y)}")
        for a, c in zip(poly, poly[1:]):
            all_segs.append((a, c))
            for f in plan.furns:
                if seg_rect_hit(a, c, rect_of(f), pad=0.02):
                    errs.append(f"动线穿过家具: {f.label} seg={a}->{c}")
            if plan.stair:
                sr = (plan.stair.x, plan.stair.y, plan.stair.x + plan.stair.w, plan.stair.y + plan.stair.h)
                if seg_rect_hit(a, c, sr, pad=0.02):
                    errs.append(f"动线穿过楼梯: seg={a}->{c}")
            for y, x0, x1 in hwalls:
                if segs_intersect(a, c, (x0, y), (x1, y)):
                    errs.append(f"动线穿墙(h y={y}): {a}->{c}")
            for x, y0, y1 in vwalls:
                if segs_intersect(a, c, (x, y0), (x, y1)):
                    errs.append(f"动线穿墙(v x={x}): {a}->{c}")
    # 连通性
    if len(plan.paths) >= 2:
        parent = list(range(len(plan.paths)))

        def find(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i

        def union(i, j):
            parent[find(i)] = find(j)

        for i in range(len(plan.paths)):
            for j in range(i + 1, len(plan.paths)):
                hit = False
                for a, c in zip(plan.paths[i], plan.paths[i][1:]):
                    for d, e in zip(plan.paths[j], plan.paths[j][1:]):
                        if segs_intersect(a, c, d, e):
                            hit = True
                            break
                        if min(point_seg_dist(d[0], d[1], a[0], a[1], c[0], c[1]),
                               point_seg_dist(e[0], e[1], a[0], a[1], c[0], c[1]),
                               point_seg_dist(a[0], a[1], d[0], d[1], e[0], e[1]),
                               point_seg_dist(c[0], c[1], d[0], d[1], e[0], e[1])) <= 0.03:
                            hit = True
                            break
                    if hit:
                        break
                if hit:
                    union(i, j)
        if len({find(i) for i in range(len(plan.paths))}) != 1:
            errs.append("通行线不连通")
    if start_pt:
        if plan.paths and not any(math.hypot(x - start_pt[0], y - start_pt[1]) <= 0.06
                                  for poly in plan.paths for x, y in poly):
            errs.append("一层动线未从南门起步")
    # 家具可达（动线在家具 1.05 m 内）
    for f in plan.furns:
        fr = rect_of(f)
        best = min((seg_rect_dist(a, c, fr) for a, c in all_segs), default=99.0)
        if best > REACH_LIMIT + 1e-6:
            errs.append(f"互动家具超出可达范围({best:.2f} m): {f.label}")
    if plan.stair:
        sr = (plan.stair.x, plan.stair.y, plan.stair.x + plan.stair.w, plan.stair.y + plan.stair.h)
        best = min((seg_rect_dist(a, c, sr) for a, c in all_segs), default=99.0)
        if best > 0.3 + 1e-6:
            errs.append(f"楼梯未接通行动线({best:.2f} m)")
    # 南门净空：门前 0.7 m 深、1.8 m 宽内无家具/楼梯
    if plan.floor == 1:
        door_zone = (W / 2 - 0.9, D - 0.75, W / 2 + 0.9, D)
        for f in plan.furns:
            if rects_overlap(rect_of(f), door_zone, 0.01):
                errs.append(f"南门净空被家具占用: {f.label}")
        if plan.stair:
            sr = (plan.stair.x, plan.stair.y, plan.stair.x + plan.stair.w, plan.stair.y + plan.stair.h)
            if rects_overlap(sr, door_zone, 0.01):
                errs.append("南门净空被楼梯占用")
    if errs:
        raise AssertionError(tag + " 数据检查失败:\n  - " + "\n  - ".join(errs[:14]))


# ---------------------------------------------------------------------------
# 图例与页面
# ---------------------------------------------------------------------------
def legend_svg(x: float, y: float, w: float, h: float) -> str:
    out = [f'<g data-role="legend">',
           f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" rx="14" fill="#FBF8EE" stroke="{LINE_SOFT}" stroke-width="1.2"/>']
    colw = (w - 44.0) / 4.0
    xs = [x + 24.0 + i * colw for i in range(4)]
    rows = [y + 34.0, y + 86.0]

    def item(x0, cy, label):
        return text_el(x0 + 38.0, cy + 4.4, label, 12.2, INK, 500)

    # 1 南门
    x0, cy = xs[0], rows[0]
    out.append(f'<line x1="{n(x0)}" y1="{n(cy - 8)}" x2="{n(x0 + 9)}" y2="{n(cy - 8)}" stroke="{INK}" stroke-width="2.4"/>')
    out.append(f'<line x1="{n(x0 + 21)}" y1="{n(cy - 8)}" x2="{n(x0 + 30)}" y2="{n(cy - 8)}" stroke="{INK}" stroke-width="2.4"/>')
    out.append(f'<rect x="{n(x0 + 9)}" y="{n(cy - 9.2)}" width="12" height="2.4" fill="{ACCENT}"/>')
    out.append(f'<line x1="{n(x0 + 15)}" y1="{n(cy + 7)}" x2="{n(x0 + 15)}" y2="{n(cy - 1)}" stroke="{ACCENT}" stroke-width="1.6"/>')
    out.append(f'<path d="M{n(x0 + 15)} {n(cy - 6)} L{n(x0 + 11.5)} {n(cy)} L{n(x0 + 18.5)} {n(cy)} Z" fill="{ACCENT}"/>')
    out.append(item(x0, cy, "南门 1.8 m（居中）"))
    # 2 楼梯
    x0, cy = xs[1], rows[0]
    out.append(f'<rect x="{n(x0)}" y="{n(cy - 11)}" width="24" height="22" rx="2.5" fill="{SAGE}" stroke="{INK}" stroke-width="1.2"/>')
    for i in range(1, 4):
        out.append(f'<line x1="{n(x0 + 2)}" y1="{n(cy - 11 + i * 5.5)}" x2="{n(x0 + 22)}" y2="{n(cy - 11 + i * 5.5)}" stroke="#6B8C7C" stroke-width="0.8"/>')
    out.append(f'<line x1="{n(x0 + 17)}" y1="{n(cy + 7)}" x2="{n(x0 + 17)}" y2="{n(cy - 6)}" stroke="{ACCENT}" stroke-width="1.4"/>')
    out.append(f'<path d="M{n(x0 + 17)} {n(cy - 9)} L{n(x0 + 14)} {n(cy - 3.5)} L{n(x0 + 20)} {n(cy - 3.5)} Z" fill="{ACCENT}"/>')
    out.append(item(x0, cy, "楼梯（二层同位上下）"))
    # 3 互动家具
    x0, cy = xs[2], rows[0]
    out.append(f'<rect x="{n(x0)}" y="{n(cy - 9)}" width="26" height="18" rx="3" fill="{ACCENT_PALE}" stroke="{ACCENT}" stroke-width="1.3"/>')
    out.append(f'<rect x="{n(x0 + 4)}" y="{n(cy - 5)}" width="18" height="10" rx="1.5" fill="none" stroke="{ACCENT}" stroke-width="0.6" opacity="0.55"/>')
    out.append(item(x0, cy, "红褐家具可互动"))
    # 4 动线
    x0, cy = xs[3], rows[0]
    out.append(f'<line x1="{n(x0)}" y1="{n(cy)}" x2="{n(x0 + 28)}" y2="{n(cy)}" stroke="{ROUTE}" stroke-width="1.8" stroke-dasharray="4 3" stroke-linecap="round"/>')
    out.append(f'<circle cx="{n(x0)}" cy="{n(cy)}" r="2.1" fill="{ROUTE}"/><circle cx="{n(x0 + 28)}" cy="{n(cy)}" r="2.1" fill="{ROUTE}"/>')
    out.append(item(x0, cy, "虚线为玩家可达动线"))
    # 5 房间分区
    x0, cy = xs[0], rows[1]
    out.append(f'<rect x="{n(x0)}" y="{n(cy - 9)}" width="13" height="18" rx="2" fill="{ROOM_TONES[0]}" stroke="{INK_SOFT}" stroke-width="0.9"/>')
    out.append(f'<rect x="{n(x0 + 15)}" y="{n(cy - 9)}" width="13" height="18" rx="2" fill="{ROOM_TONES[1]}" stroke="{INK_SOFT}" stroke-width="0.9"/>')
    out.append(item(x0, cy, "房间分区"))
    # 6 方向
    x0, cy = xs[1], rows[1]
    out.append(text_el(x0 + 13, cy - 1.5, "北", 9.8, INK, 700, "middle"))
    out.append(f'<line x1="{n(x0 + 13)}" y1="{n(cy + 10)}" x2="{n(x0 + 13)}" y2="{n(cy + 2)}" stroke="{INK}" stroke-width="1.4"/>')
    out.append(f'<path d="M{n(x0 + 13)} {n(cy)} L{n(x0 + 9.6)} {n(cy + 5.5)} L{n(x0 + 16.4)} {n(cy + 5.5)} Z" fill="{ACCENT}"/>')
    out.append(item(x0, cy, "上北下南"))
    # 7 Yesbi 背包
    x0, cy = xs[2], rows[1]
    out.append(f'<rect x="{n(x0 + 5)}" y="{n(cy - 6)}" width="17" height="17" rx="4" fill="{ACCENT_PALE}" stroke="{ACCENT}" stroke-width="1.3"/>')
    out.append(f'<path d="M{n(x0 + 9.5)} {n(cy - 5)} q3.5 -5 7 0" fill="none" stroke="{ACCENT}" stroke-width="1.3"/>')
    out.append(f'<line x1="{n(x0 + 5)}" y1="{n(cy + 1)}" x2="{n(x0 + 22)}" y2="{n(cy + 1)}" stroke="{ACCENT}" stroke-width="0.8" opacity="0.65"/>')
    out.append(f'<circle cx="{n(x0 + 13.5)}" cy="{n(cy + 5)}" r="1.4" fill="{ACCENT}"/>')
    out.append(item(x0, cy, "Yesbi 场外管理背包"))
    # 8 比例尺
    x0, cy = xs[3], rows[1]
    out.append(f'<line x1="{n(x0)}" y1="{n(cy - 1)}" x2="{n(x0 + 24)}" y2="{n(cy - 1)}" stroke="{INK}" stroke-width="2"/>')
    for dx in (0, 12, 24):
        out.append(f'<line x1="{n(x0 + dx)}" y1="{n(cy - 5)}" x2="{n(x0 + dx)}" y2="{n(cy + 2)}" stroke="{INK}" stroke-width="1.2"/>')
    out.append(item(x0, cy + 1.0, "1 m = 24 px"))
    out.append("</g>")
    return "".join(out)


def render_svg(buildings: list[Building]) -> str:
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{n(SHEET_W)}" height="{n(SHEET_H)}" '
           f'viewBox="0 0 {n(SHEET_W)} {n(SHEET_H)}" font-family="{FONT}">',
           '<title>磨坊镇第五版 · 新建筑分层平面图</title>',
           '<desc>C01–C04、L01–L10 共 14 栋 16 层平面示意；米白底、墨绿字、红褐强调。</desc>',
           f'<rect width="100%" height="100%" fill="{BG}"/>']
    # 页眉
    out.append(f'<circle cx="60" cy="27" r="4" fill="{ACCENT}"/>')
    out.append(text_el(72, 32, "磨坊镇 · 第五版新增建筑", 13.2, ACCENT, 700, "start", ' letter-spacing="0.6"'))
    out.append(text_el(54, 82, "新建筑分层平面图", 38.0, INK, 700))
    out.append(text_el(54, 112, "14 栋 · 16 层　|　C01、C04 为二层，其余单层　|　南门居中 1.8 m，原门进出", 14.2, INK_SOFT, 500))
    out.append(legend_svg(SHEET_W - MARGIN_X - 1230.0, 22.0, 1230.0, 124.0))
    # 面板
    panels = []
    for b in buildings:
        for plan in b.floors:
            panels.append(Panel(b, plan))
    if len(panels) != COLS * ROWS:
        raise AssertionError(f"面板数 {len(panels)} 与 {COLS}×{ROWS} 格不符")
    for idx, panel in enumerate(panels):
        r, c = divmod(idx, COLS)
        gx = MARGIN_X + c * (CARD_W + GAP_X)
        gy = HEADER_H + r * (CARD_H + GAP_Y)
        out.append(panel.render(gx, gy))
    # 页脚
    fy = SHEET_H - 14.0
    out.append(f'<line x1="{n(MARGIN_X)}" y1="{n(fy - 20)}" x2="{n(SHEET_W - MARGIN_X)}" y2="{n(fy - 20)}" stroke="#C9C0AE" stroke-width="1"/>')
    out.append(text_el(MARGIN_X, fy, "比例：平面 1 m = 24 px　·　单位：米　·　外廓为外包尺寸，门净宽 1.8 m　·　共 14 栋 16 层", 11.2, INK_SOFT, 500))
    out.append(text_el(SHEET_W - MARGIN_X, fy, "第五版 · 新建筑分层提案", 11.2, ACCENT, 600, "end"))
    out.append("</svg>")
    return "\n".join(out)


def b_l03() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 2.8, 4.0, "更衣间", 0), R(2.8, 0, 6.2, 4.0, "摄影棚", 1),
        R(0, 5.2, 2.8, 2.8, "暗房", 4), R(2.8, 5.2, 3.4, 2.8, "门厅", 2, "left"),
        R(6.2, 5.2, 2.8, 2.8, "取相间", 3),
    ], [
        F("counter", 0.45, 1.2, 1.8, 0.7, "化妆台"), F("mirror", 0.55, 2.7, 1.55, 0.55, "试衣镜"),
        F("stage", 3.35, 1.35, 3.1, 1.4, "合影布景", "inside", 10.8),
        F("camera", 7.05, 1.55, 1.0, 0.8, "相机"),
        F("counter", 0.4, 6.2, 1.7, 0.7, "显影台"),
        F("counter", 4.95, 6.15, 1.0, 0.7, "前台"),
        F("counter", 6.5, 6.2, 1.85, 0.7, "取相台"),
    ], [
        gh(4.0, 2.4, 0.7), gh(4.0, 5.0, 1.0),
        gh(5.2, 2.42, 0.6), gh(5.2, 4.5), gh(5.2, 8.6, 0.65),
    ], None, [
        [(2.45, 4.6), (8.6, 4.6)],
        [(2.48, 4.6), (2.48, 2.05)],
        [(5.0, 4.6), (5.0, 3.12)], [(5.0, 3.12), (7.55, 3.12)],
        [(2.45, 4.6), (2.45, 7.55)],
        [(4.5, 8.0), (4.5, 4.6)], [(4.5, 7.62), (5.45, 7.62)],
        [(8.6, 4.6), (8.6, 7.55)],
    ])
    return Building("L03", "照相馆", 9, 8, [fl], "五人日常：合影取相")


def b_l04() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 3.2, 4.2, "琴房", 0), R(3.2, 0, 6.8, 4.2, "合奏厅", 1),
        R(0, 5.4, 3.0, 2.6, "试听区", 4), R(3.0, 5.4, 3.6, 2.6, "门厅", 2, "right"),
        R(6.6, 5.4, 3.4, 2.6, "乐谱间", 3),
    ], [
        F("piano", 0.55, 1.45, 1.8, 0.85, "立式钢琴"), F("bench", 1.05, 2.95, 1.0, 0.45, "琴凳"),
        F("stage", 3.65, 1.4, 2.7, 1.4, "五人合奏台", "inside"),
        F("shelf", 6.85, 1.45, 2.0, 0.7, "乐谱架"),
        F("counter", 0.4, 6.35, 1.95, 0.7, "试听台"),
        F("locker", 6.9, 6.35, 2.2, 0.7, "乐谱柜"),
    ], [
        gh(4.2, 2.62, 0.7), gh(4.2, 6.3, 1.0),
        gh(5.4, 2.66, 0.6), gh(5.4, 5.0, 0.9), gh(5.4, 9.55, 0.65),
    ], None, [
        [(2.62, 4.8), (9.55, 4.8)],
        [(2.62, 4.8), (2.62, 2.2)],
        [(6.3, 4.8), (6.3, 3.15)], [(5.0, 3.15), (7.85, 3.15)],
        [(2.66, 4.8), (2.66, 7.55)],
        [(5.0, 8.0), (5.0, 4.8)],
        [(9.55, 4.8), (9.55, 7.6)],
    ])
    return Building("L04", "音乐屋", 10, 8, [fl], "五人日常：合奏听曲")


def b_l07() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 2.8, 5.4, "器材室", 0), R(2.8, 0, 10.4, 7.0, "训练厅", 1),
        R(13.2, 0, 2.8, 5.4, "补给站", 4), R(0, 5.4, 2.8, 5.6, "更衣室", 3),
        R(2.8, 7.0, 10.4, 4.0, "门厅", 2, "left"), R(13.2, 5.4, 2.8, 5.6, "休息室", 5),
    ], [
        F("shelf", 0.45, 1.35, 1.9, 0.75, "器材架"), F("locker", 0.45, 2.9, 1.8, 0.65, "护具柜"),
        F("shelf", 3.25, 1.45, 1.3, 0.75, "兵器架"),
        F("stage", 5.35, 1.7, 5.3, 2.2, "训练垫", "inside", 11.0),
        F("shelf", 11.45, 1.45, 1.3, 0.75, "靶架"),
        F("bench", 5.7, 5.2, 4.6, 0.65, "五人热身凳"),
        F("shelf", 13.55, 1.35, 1.9, 0.75, "药水架"), F("counter", 13.85, 2.9, 1.5, 0.65, "补给台"),
        F("locker", 0.45, 6.55, 1.8, 0.75, "更衣柜"), F("bench", 0.55, 8.25, 1.7, 0.6, "更衣凳"),
        F("shelf", 3.3, 8.4, 1.6, 0.7, "背包架"), F("counter", 11.1, 8.4, 1.8, 0.7, "饮水台"),
        F("bench", 13.75, 6.55, 1.6, 0.6, "歇脚凳"), F("counter", 13.75, 8.0, 1.6, 0.7, "茶水台"),
    ], [
        gv(2.8, 3.2), gv(13.2, 3.2), gh(7.0, 8.0, 1.6),
        gv(2.8, 10.25, 0.8), gv(13.2, 10.25, 0.8),
    ], None, [
        [(8.0, 11.0), (8.0, 7.0), (8.0, 6.67)],
        [(4.95, 6.67), (11.05, 6.67)],
        [(4.95, 6.67), (4.95, 1.85)], [(11.05, 6.67), (11.05, 1.85)],
        [(4.95, 3.2), (2.55, 3.2), (2.55, 2.55)],
        [(11.05, 3.2), (13.45, 3.2), (13.45, 2.55)],
        [(8.0, 9.95), (4.1, 9.95)], [(8.0, 9.95), (12.0, 9.95)],
        [(8.0, 10.25), (2.48, 10.25), (2.48, 7.15)],
        [(8.0, 10.25), (13.5, 10.25), (13.5, 7.0)],
    ])
    return Building("L07", "冒险者训练场", 16, 11, [fl], "五人日常体练 · Yesbi 场外管背包")


def b_l08() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 8.2, 5.2, "畜舍", 0), R(8.2, 0, 4.8, 2.6, "草料间", 1),
        R(8.2, 2.6, 4.8, 2.6, "护理间", 2), R(0, 5.2, 3.4, 3.8, "挤奶间", 3),
        R(3.4, 5.2, 6.2, 3.8, "门厅", 4, "left"), R(9.6, 5.2, 3.4, 3.8, "歇脚区", 5),
    ], [
        F("trough", 0.8, 1.45, 3.0, 0.7, "草料槽"), F("bench", 4.4, 1.45, 2.0, 0.7, "挤奶位"),
        F("shelf", 6.65, 1.45, 1.2, 0.7, "刷毛台"),
        F("shelf", 8.85, 1.05, 1.75, 0.6, "草料架"), F("plant", 11.0, 1.05, 1.55, 0.6, "干草堆"),
        F("counter", 8.8, 3.75, 1.4, 0.7, "护理台"), F("locker", 11.0, 3.75, 1.5, 0.7, "药草柜"),
        F("tub", 0.5, 6.55, 1.4, 0.9, "挤奶桶"), F("counter", 2.15, 6.6, 0.9, 0.8, "消毒台"),
        F("counter", 4.15, 6.65, 1.8, 0.75, "鲜奶台"),
        F("table", 10.15, 6.6, 2.5, 0.95, "歇脚桌"),
    ], [
        gh(5.2, 5.6, 1.0), gh(5.2, 8.52, 0.6), gh(2.6, 8.52, 0.6),
        gv(3.4, 8.3, 0.8), gv(9.6, 6.0, 1.0),
    ], None, [
        [(6.5, 9.0), (6.5, 5.65)],
        [(5.6, 5.65), (9.9, 5.65)],
        [(6.5, 8.15), (1.2, 8.15)],
        [(5.6, 5.65), (5.6, 3.05)], [(2.3, 3.05), (7.25, 3.05)],
        [(8.52, 5.65), (8.52, 3.56), (11.75, 3.56)],
        [(8.52, 3.56), (8.52, 2.36), (11.775, 2.36)],
        [(9.9, 5.65), (9.9, 7.1)],
    ])
    return Building("L08", "牧场", 13, 9, [fl], "五人日常：照料与挤奶")


def b_l09() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 4.0, 3.6, "育苗区", 0), R(4.0, 0, 4.0, 3.6, "花架区", 1),
        R(8.0, 0, 4.0, 3.6, "盆栽区", 4), R(0, 4.8, 3.6, 3.2, "赏花区", 3),
        R(3.6, 4.8, 4.8, 3.2, "门厅", 2, "left"), R(8.4, 4.8, 3.6, 3.2, "工具间", 5),
    ], [
        F("plant", 0.55, 1.25, 2.9, 0.75, "五人育苗台"),
        F("shelf", 4.35, 1.25, 1.3, 0.75, "攀花架"), F("shelf", 5.95, 1.25, 1.6, 0.75, "多肉架"),
        F("shelf", 8.4, 1.25, 1.8, 0.75, "盆栽架"), F("shelf", 10.5, 1.25, 1.15, 0.75, "兰花架"),
        F("bench", 0.55, 6.15, 2.2, 0.7, "赏花凳"),
        F("counter", 4.1, 6.15, 1.4, 0.7, "花籽台"), F("bench", 6.75, 6.15, 1.3, 0.7, "歇脚凳"),
        F("shelf", 8.8, 6.15, 2.2, 0.75, "园艺架"),
    ], [
        gh(3.6, 2.0, 1.0), gh(3.6, 6.0, 1.0), gh(3.6, 10.0, 1.0),
        gh(4.8, 3.1, 0.6), gh(4.8, 6.0, 1.0), gh(4.8, 11.6, 0.65),
    ], None, [
        [(2.0, 4.2), (11.65, 4.2)],
        [(2.0, 4.2), (2.0, 3.6), (2.0, 2.95)],
        [(6.0, 4.2), (6.0, 3.6), (6.0, 2.95)], [(5.0, 2.95), (6.75, 2.95)],
        [(10.0, 4.2), (10.0, 3.6), (10.0, 2.95)], [(9.3, 2.95), (11.075, 2.95)],
        [(3.1, 4.2), (3.1, 4.8), (3.1, 7.55)],
        [(6.0, 8.0), (6.0, 4.2)],
        [(11.65, 4.2), (11.65, 7.55)],
    ])
    return Building("L09", "玻璃花房", 12, 8, [fl], "五人日常：育苗赏花")


def b_l10() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 3.3, 3.6, "卡牌区", 0), R(3.3, 0, 3.4, 3.6, "棋类区", 1),
        R(6.7, 0, 3.3, 3.6, "茶点区", 2), R(0, 4.8, 3.2, 3.2, "策略区", 4),
        R(3.2, 4.8, 3.6, 3.2, "门厅", 3, "left"), R(6.8, 4.8, 3.2, 3.2, "合作区", 5),
    ], [
        F("table", 0.4, 1.25, 2.4, 0.8, "卡牌桌"),
        F("table", 3.65, 1.25, 1.6, 0.8, "棋盘桌"), F("locker", 5.55, 1.25, 0.8, 0.8, "棋子柜"),
        F("counter", 7.05, 1.25, 2.0, 0.75, "茶点台"),
        F("table", 0.25, 6.05, 2.2, 0.85, "五人策略桌"),
        F("shelf", 3.5, 6.35, 0.85, 0.7, "桌游架"), F("counter", 5.55, 6.05, 0.9, 0.75, "收银台"),
        F("table", 7.1, 6.05, 2.2, 0.85, "五人合作桌"),
    ], [
        gh(3.6, 1.65), gh(3.6, 5.0, 1.0), gh(3.6, 8.35),
        gh(4.8, 2.8, 0.6), gh(4.8, 5.0, 1.0), gh(4.8, 9.65, 0.6),
    ], None, [
        [(1.65, 4.2), (9.65, 4.2)],
        [(1.65, 4.2), (1.65, 3.6), (1.65, 3.0)],
        [(5.0, 4.2), (5.0, 3.6), (5.0, 2.95)], [(4.45, 2.95), (5.95, 2.95)],
        [(8.35, 4.2), (8.35, 3.6), (8.35, 2.95)],
        [(2.8, 4.2), (2.8, 4.8), (2.8, 7.55)],
        [(5.0, 8.0), (5.0, 4.2)],
        [(9.65, 4.2), (9.65, 4.8), (9.65, 7.55)],
    ])
    return Building("L10", "桌游屋", 10, 8, [fl], "五人日常：桌游茶歇")


def b_l05() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 2.8, 3.4, "后台", 3), R(2.8, 0, 9.4, 3.4, "舞台间", 1),
        R(12.2, 0, 2.8, 3.4, "控制室", 5), R(0, 3.4, 15.0, 4.4, "观众厅", 0),
        R(0, 7.8, 4.2, 3.2, "衣帽间", 4), R(4.2, 7.8, 6.6, 3.2, "门厅", 2, "left"),
        R(10.8, 7.8, 4.2, 3.2, "排练室", 1),
    ], [
        F("mirror", 0.55, 1.35, 1.7, 0.65, "化妆镜"),
        F("stage", 5.45, 1.25, 4.1, 1.4, "五人舞台", "inside", 10.8),
        F("shelf", 10.0, 1.35, 1.7, 0.7, "道具台"),
        F("counter", 12.55, 1.35, 2.1, 0.7, "灯控台"),
        F("bench", 5.5, 4.55, 4.0, 0.65, "五人座"), F("bench", 5.5, 5.95, 4.0, 0.65, "观众长凳"),
        F("locker", 0.55, 8.85, 1.6, 0.7, "衣帽架"), F("locker", 2.45, 8.85, 0.9, 0.7, "寄存柜"),
        F("counter", 4.65, 8.95, 1.6, 0.7, "售票台"), F("counter", 8.7, 8.95, 1.6, 0.7, "小卖台"),
        F("mirror", 11.1, 8.9, 1.55, 0.65, "排练镜"), F("table", 12.9, 8.9, 1.35, 0.65, "台词桌"),
    ], [
        gh(3.4, 2.35, 0.7), gh(3.4, 4.4, 1.0), gh(3.4, 12.6, 0.6),
        gh(7.8, 3.7, 0.65), gh(7.8, 7.5, 1.6), gh(7.8, 14.45, 0.6),
    ], None, [
        [(7.5, 11.0), (7.5, 7.35)],
        [(7.5, 10.42), (5.45, 10.42)], [(7.5, 10.42), (9.5, 10.42)],
        [(2.35, 7.35), (7.5, 7.35)],
        [(2.35, 7.35), (2.35, 2.95)],
        [(3.7, 7.35), (3.7, 10.35), (1.35, 10.35)],
        [(4.9, 7.35), (4.9, 4.42), (14.45, 4.42), (14.45, 10.35), (11.875, 10.35)],
        [(4.9, 4.42), (4.4, 4.42), (4.4, 3.0), (10.85, 3.0)],
        [(12.6, 4.42), (12.6, 3.4), (12.6, 2.95)],
    ])
    return Building("L05", "小剧场", 15, 11, [fl], "五人日常：排练看戏")


def b_l06() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 3.2, 3.8, "卷轴区", 0), R(3.2, 0, 3.4, 3.8, "法器区", 1),
        R(6.6, 0, 3.4, 3.8, "药水区", 2), R(0, 5.0, 3.2, 3.0, "体验区", 4),
        R(3.2, 5.0, 3.6, 3.0, "门厅", 3, "left"), R(6.8, 5.0, 3.2, 3.0, "包装区", 5),
    ], [
        F("shelf", 0.45, 1.3, 2.3, 0.75, "卷轴架"),
        F("shelf", 3.55, 1.3, 1.6, 0.75, "法杖架"), F("locker", 5.45, 1.3, 0.8, 0.75, "水晶匣"),
        F("shelf", 6.95, 1.3, 1.4, 0.75, "药水架"), F("table", 8.65, 1.3, 1.0, 0.75, "试饮台"),
        F("table", 0.35, 6.05, 2.2, 0.8, "魔法体验台"),
        F("shelf", 3.55, 6.35, 0.9, 0.7, "背包架"), F("counter", 5.55, 6.0, 0.9, 0.7, "收银台"),
        F("counter", 7.45, 6.05, 2.0, 0.75, "包装台"),
    ], [
        gh(3.8, 1.6, 1.0), gh(3.8, 4.9, 1.0), gh(3.8, 8.3, 1.0),
        gh(5.0, 2.82, 0.6), gh(5.0, 5.0, 1.0), gh(5.0, 7.18, 0.6),
    ], None, [
        [(5.0, 8.0), (5.0, 4.4)],
        [(1.6, 4.4), (8.3, 4.4)],
        [(1.6, 4.4), (1.6, 3.8), (1.6, 2.95)],
        [(4.9, 4.4), (4.9, 3.8), (4.9, 2.95)], [(4.35, 2.95), (5.85, 2.95)],
        [(8.3, 4.4), (8.3, 3.8), (8.3, 2.95)], [(7.65, 2.95), (9.15, 2.95)],
        [(2.82, 4.4), (2.82, 5.0), (2.82, 7.55)],
        [(7.18, 4.4), (7.18, 5.0), (7.18, 7.55)],
    ])
    return Building("L06", "魔法道具店", 10, 8, [fl], "五人日常：试玩淘道具")


def b_l01() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 3.4, 3.7, "烘焙间", 1), R(3.4, 0, 5.6, 3.7, "堂食区", 0),
        R(0, 3.7, 6.0, 3.3, "点单区", 2, "left"), R(6.0, 3.7, 3.0, 3.3, "备料间", 3),
    ], [
        F("stove", 0.4, 1.35, 1.2, 0.75, "烤炉"), F("table", 1.85, 1.35, 1.25, 0.75, "裱花台"),
        F("table", 4.0, 1.45, 2.4, 1.05, "五人卡座"), F("bench", 6.85, 1.85, 1.6, 0.65, "窗边凳"),
        F("counter", 0.55, 5.15, 1.9, 0.7, "甜品柜"), F("counter", 2.7, 5.1, 1.3, 0.7, "收银台"),
        F("shelf", 6.35, 5.0, 2.3, 0.75, "原料架"),
    ], [
        gh(3.7, 2.6), gh(3.7, 5.35), gv(6.0, 6.55, 0.8),
    ], None, [
        [(4.5, 7.0), (4.5, 6.68), (4.5, 4.2), (5.35, 4.2), (5.35, 3.38)],
        [(4.5, 6.68), (1.5, 6.68)], [(4.5, 6.68), (3.35, 6.68)], [(4.5, 6.68), (7.5, 6.68)],
        [(5.2, 3.38), (7.65, 3.38)],
        [(4.5, 4.2), (2.6, 4.2), (2.6, 3.02), (1.0, 3.02)], [(2.6, 3.02), (2.475, 3.02)],
    ])
    return Building("L01", "甜品店", 9, 7, [fl], "五人日常：下午茶")


def b_l02() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 3.2, 3.2, "玩偶区", 0), R(3.2, 0, 3.3, 3.2, "积木区", 1),
        R(6.5, 0, 2.5, 3.2, "礼盒区", 2), R(0, 4.2, 3.4, 2.8, "试玩区", 4),
        R(3.4, 4.2, 2.8, 2.8, "门厅", 3, "right"), R(6.2, 4.2, 2.8, 2.8, "展示区", 5),
    ], [
        F("shelf", 0.45, 1.25, 2.3, 0.75, "玩偶架"), F("table", 3.55, 1.2, 2.6, 0.8, "积木桌"),
        F("shelf", 6.8, 1.2, 1.9, 0.75, "礼盒架"), F("table", 0.55, 5.15, 2.2, 0.8, "试玩桌"),
        F("counter", 4.85, 5.15, 1.1, 0.7, "收银台"), F("shelf", 6.45, 5.15, 1.8, 0.75, "展示架"),
    ], [
        gh(3.2, 1.6), gh(3.2, 4.85), gh(3.2, 7.75),
        gh(4.2, 3.0, 0.7), gh(4.2, 4.5), gh(4.2, 8.62, 0.7),
    ], None, [
        [(1.6, 3.7), (8.62, 3.7)],
        [(1.6, 3.7), (1.6, 2.82)], [(4.85, 3.7), (4.85, 2.82)], [(7.75, 3.7), (7.75, 2.8)],
        [(3.0, 3.7), (3.0, 6.7)],
        [(4.5, 7.0), (4.5, 3.7)], [(4.5, 6.62), (5.4, 6.62)],
        [(8.62, 3.7), (8.62, 6.7)],
    ])
    return Building("L02", "玩具店", 9, 7, [fl], "五人日常：试玩选礼")


def b_c02() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 3.2, 5.0, "淋浴区", 0), R(3.2, 0, 6.8, 5.0, "汤池厅", 1),
        R(10.0, 0, 4.0, 10.0, "休息区", 3), R(0, 5.0, 4.0, 5.0, "更衣区", 2),
        R(4.0, 5.0, 6.0, 5.0, "门厅", 4, "left"),
    ], [
        F("shower", 0.55, 1.45, 2.0, 0.8, "冲淋位"),
        F("pool", 3.75, 1.45, 4.15, 2.7, "五人汤池", "inside", 11.0),
        F("counter", 8.45, 1.45, 1.2, 0.7, "饮水台"),
        F("locker", 0.45, 6.0, 3.0, 0.8, "五人储物柜"), F("bench", 0.85, 7.95, 2.2, 0.6, "更衣凳"),
        F("counter", 4.85, 6.0, 1.7, 0.65, "前台"), F("locker", 8.35, 6.0, 1.1, 0.7, "鞋柜"),
        F("bench", 10.45, 1.45, 2.9, 0.65, "歇脚凳"), F("counter", 10.45, 3.3, 2.9, 0.68, "茶水台"),
        F("table", 10.95, 6.45, 2.4, 1.05, "五人茶桌"),
    ], [
        gh(5.0, 7.05, 1.6), gv(3.2, 3.5), gv(4.0, 7.4), gv(10.0, 8.5, 1.0),
    ], None, [
        [(7.0, 10.0), (7.0, 9.5), (7.15, 9.15), (7.15, 5.05)],
        [(7.15, 5.05), (7.15, 4.55), (3.47, 4.55), (3.47, 3.5), (3.2, 3.5), (2.85, 3.5), (2.85, 2.85)],
        [(7.15, 4.55), (9.05, 4.55), (9.05, 3.15)],
        [(7.15, 7.66), (0.65, 7.66)], [(7.15, 7.66), (8.9, 7.66)],
        [(7.15, 8.5), (10.35, 8.5), (13.65, 8.5), (13.65, 1.85)],
    ])
    return Building("C02", "公共浴场", 14, 10, [fl], "五人日常：泡汤闲谈")


def b_c03() -> Building:
    R, F = Room, Furn
    fl = FloorPlan(1, [
        R(0, 0, 3.5, 4.2, "药材房", 0), R(3.5, 0, 3.7, 4.2, "制药房", 1),
        R(7.2, 0, 3.8, 4.2, "诊室", 2), R(0, 5.8, 7.2, 3.2, "候诊区", 3),
        R(7.2, 5.8, 3.8, 3.2, "回血室", 4),
    ], [
        F("locker", 0.3, 1.45, 1.65, 0.8, "药材柜"), F("plant", 2.2, 1.45, 0.9, 0.75, "采药篮"),
        F("stove", 3.9, 1.45, 2.9, 1.0, "制药台"),
        F("bed", 7.55, 1.5, 2.1, 0.9, "诊床"), F("locker", 9.85, 1.55, 0.8, 0.7, "药箱"),
        F("bench", 0.55, 6.9, 2.3, 0.62, "候诊凳"), F("counter", 3.15, 6.9, 1.55, 0.68, "分诊台"),
        F("bed", 7.65, 7.1, 2.5, 0.95, "回血床"),
    ], [
        gh(4.2, 1.6), gh(4.2, 5.35, 1.0), gh(4.2, 9.4), gh(5.8, 5.5, 1.0), gh(5.8, 10.3),
    ], None, [
        [(5.5, 9.0), (5.5, 5.0)],
        [(5.5, 8.45), (1.7, 8.45)], [(5.5, 8.45), (3.925, 8.45)],
        [(1.6, 5.0), (10.3, 5.0)],
        [(1.6, 5.0), (1.6, 4.2), (1.6, 3.12)], [(1.125, 3.12), (2.65, 3.12)],
        [(5.35, 5.0), (5.35, 4.2), (5.35, 3.38)],
        [(9.4, 5.0), (9.4, 4.2), (9.4, 3.28)], [(8.6, 3.28), (10.25, 3.28)],
        [(10.3, 5.0), (10.3, 5.8), (10.3, 6.3), (10.55, 6.7), (10.55, 8.1)],
    ])
    return Building("C03", "诊所", 11, 9, [fl], "药材→制药→回血 · Yesbi 场外管背包")


def b_c04() -> Building:
    R, F = Room, Furn
    f1 = FloorPlan(1, [
        R(0, 0, 4.6, 4.2, "藏书区", 0), R(4.6, 0, 4.9, 4.2, "阅览区", 1),
        R(9.5, 0, 4.5, 4.2, "报刊区", 2), R(0, 5.8, 4.8, 4.2, "共读区", 4),
        R(4.8, 5.8, 6.5, 4.2, "门厅", 3),
    ], [
        F("shelf", 0.55, 1.45, 2.3, 0.8, "藏书架"), F("locker", 3.05, 1.45, 1.0, 0.75, "索引柜"),
        F("table", 5.0, 1.55, 3.9, 1.1, "五人长桌"),
        F("shelf", 9.9, 1.45, 1.5, 0.8, "报刊架"), F("table", 11.8, 1.45, 1.7, 0.85, "读报桌"),
        F("table", 0.7, 7.15, 2.5, 0.85, "共读桌"), F("shelf", 3.4, 7.15, 1.0, 0.85, "绘本架"),
        F("counter", 5.15, 6.75, 1.4, 0.7, "借阅台"),
    ], [
        gh(4.2, 2.3), gh(4.2, 7.05), gh(4.2, 11.75), gh(5.8, 1.0), gh(5.8, 7.0, 1.4), gv(11.3, 8.4),
    ], Stair(11.3, 6.0, 2.4, 3.4, False), [
        [(7.0, 10.0), (7.0, 9.45), (7.12, 9.1), (7.12, 5.0)],
        [(5.85, 8.4), (11.2, 8.4)],
        [(1.0, 5.0), (11.75, 5.0)],
        [(2.3, 5.0), (2.3, 4.2), (2.3, 3.15)], [(1.7, 3.15), (3.55, 3.15)],
        [(7.05, 5.0), (7.05, 4.2), (7.05, 3.5)],
        [(11.75, 5.0), (11.75, 4.2), (11.75, 3.18)], [(10.65, 3.18), (12.65, 3.18)],
        [(1.0, 5.0), (1.0, 5.8), (1.0, 6.3), (0.35, 6.65), (0.35, 8.95), (3.9, 8.95)],
    ])
    f2 = FloorPlan(2, [
        R(0, 0, 4.8, 4.2, "书库", 0), R(4.8, 0, 4.6, 4.2, "自习区", 1),
        R(9.4, 0, 4.6, 4.2, "档案区", 2), R(0, 5.8, 4.6, 4.2, "研究室", 4),
        R(4.6, 5.8, 5.4, 4.2, "分享厅", 3),
    ], [
        F("shelf", 0.55, 1.45, 2.3, 0.8, "书库架"), F("table", 3.1, 1.45, 1.45, 0.85, "编目桌"),
        F("table", 5.1, 1.45, 3.85, 1.1, "五人自习桌"),
        F("locker", 9.8, 1.45, 2.4, 0.75, "档案柜"), F("table", 12.45, 1.45, 1.2, 0.85, "查阅桌"),
        F("table", 0.7, 7.0, 3.3, 1.05, "五人研讨桌"), F("table", 5.2, 7.15, 3.8, 1.1, "五人分享桌"),
    ], [
        gh(4.2, 2.4), gh(4.2, 7.1), gh(4.2, 11.7), gh(5.8, 0.95), gh(5.8, 5.15, 0.8),
    ], Stair(11.3, 6.0, 2.4, 3.4, True), [
        [(11.2, 8.4), (10.6, 8.4), (10.6, 5.0)],
        [(0.95, 5.0), (11.7, 5.0)],
        [(2.4, 5.0), (2.4, 4.2), (2.4, 3.2)], [(1.7, 3.2), (3.825, 3.2)],
        [(7.1, 5.0), (7.1, 4.2), (7.1, 3.5)],
        [(11.7, 5.0), (11.7, 4.2), (11.7, 3.2)], [(11.0, 3.2), (13.05, 3.2)],
        [(0.95, 5.0), (0.95, 5.8), (0.95, 6.3), (0.36, 6.65), (0.36, 9.08), (2.35, 9.08)],
        [(5.15, 5.0), (5.15, 5.8), (5.15, 6.35), (4.9, 6.65), (4.9, 9.2), (7.1, 9.2)],
    ])
    return Building("C04", "图书馆", 14, 10, [f1, f2], "五人日常：共读与抄录")


def b_c01() -> Building:
    R, F = Room, Furn
    f1 = FloorPlan(1, [
        R(0, 0, 4.9, 4.2, "教室", 0), R(4.9, 0, 4.6, 4.2, "音乐室", 1),
        R(9.5, 0, 3.3, 4.2, "美术室", 2), R(12.8, 0, 3.2, 4.2, "器材室", 3),
        R(0, 6.0, 5.0, 5.0, "图书角", 4),
    ], [
        F("table", 0.5, 1.45, 2.6, 1.0, "五人课桌"), F("locker", 3.35, 1.55, 1.0, 0.65, "书包柜"),
        F("piano", 5.25, 1.45, 1.9, 0.8, "钢琴"), F("bench", 7.45, 1.5, 1.6, 0.55, "合唱凳"),
        F("table", 9.85, 1.45, 1.45, 0.85, "画桌"), F("shelf", 11.55, 1.45, 1.0, 0.7, "颜料架"),
        F("shelf", 13.15, 1.5, 2.5, 0.78, "器材架"),
        F("shelf", 0.7, 7.05, 2.8, 0.78, "书架"), F("table", 2.15, 8.85, 2.55, 1.0, "共读桌"),
    ], [
        gh(4.2, 3.9), gh(4.2, 7.6), gh(4.2, 11.15), gh(4.2, 14.4), gh(6.0, 0.95),
    ], Stair(13.4, 6.7, 2.4, 3.4, False), [
        [(8.0, 11.0), (8.0, 5.1)],
        [(0.95, 5.1), (14.4, 5.1)],
        [(8.0, 5.1), (13.25, 5.1), (13.25, 8.4)],
        [(3.9, 5.1), (3.9, 3.35), (1.8, 3.35)],
        [(3.9, 3.35), (4.62, 3.35), (4.62, 2.45)],
        [(7.6, 5.1), (7.6, 3.08)], [(6.2, 3.08), (8.25, 3.08)],
        [(11.15, 5.1), (11.15, 3.12)], [(10.575, 3.12), (12.05, 3.12)],
        [(14.4, 5.1), (14.4, 3.1)],
        [(0.95, 5.1), (0.95, 6.55), (0.35, 6.9), (0.35, 8.65), (1.95, 8.65), (1.95, 9.35)],
    ])
    f2 = FloorPlan(2, [
        R(0, 0, 4.9, 4.2, "教室", 0), R(4.9, 0, 4.6, 4.2, "科学室", 1),
        R(9.5, 0, 3.3, 4.2, "阅览室", 2), R(12.8, 0, 3.2, 4.2, "社团室", 3),
        R(0, 6.0, 4.9, 5.0, "手工室", 4), R(4.9, 6.0, 4.3, 5.0, "排练室", 5),
    ], [
        F("table", 0.65, 1.45, 2.4, 1.0, "小组桌"), F("shelf", 3.35, 1.45, 0.95, 0.7, "作业架"),
        F("table", 5.25, 1.45, 2.3, 0.9, "实验台"), F("shelf", 7.85, 1.45, 1.25, 0.75, "标本架"),
        F("table", 9.9, 1.45, 2.5, 0.95, "共读桌"), F("shelf", 13.35, 1.5, 2.1, 0.78, "作品架"),
        F("table", 0.85, 7.45, 3.2, 1.05, "手工桌"), F("shelf", 1.2, 9.35, 2.5, 0.65, "材料架"),
        F("stage", 5.7, 7.55, 2.8, 1.35, "排练台", "inside"), F("shelf", 5.9, 9.5, 2.4, 0.65, "乐器架"),
    ], [
        gh(4.2, 3.9), gh(4.2, 7.6), gh(4.2, 11.15), gh(4.2, 14.4), gh(6.0, 0.95), gh(6.0, 5.7),
    ], Stair(13.4, 6.7, 2.4, 3.4, True), [
        [(13.25, 8.4), (12.6, 8.4), (12.6, 5.1)],
        [(0.95, 5.1), (14.4, 5.1)],
        [(14.4, 5.1), (14.4, 4.2), (14.4, 3.12)],
        [(11.15, 5.1), (11.15, 4.2), (11.15, 3.08)],
        [(7.6, 5.1), (7.6, 4.2), (7.6, 3.1)], [(6.4, 3.1), (8.475, 3.1)],
        [(3.9, 5.1), (3.9, 4.2), (3.9, 3.35), (1.9, 3.35)],
        [(3.9, 3.35), (4.58, 3.35), (4.58, 2.55)],
        [(0.95, 5.1), (0.95, 6.0), (0.95, 6.55), (0.4, 6.85), (0.4, 9.95)],
        [(5.7, 5.1), (5.7, 6.0), (5.7, 6.95), (5.3, 6.95), (5.3, 9.95)],
    ])
    return Building("C01", "小学校", 16, 11, [f1, f2], "五人日常：共读与玩耍")


def build_all() -> list[Building]:
    return [b_c01(), b_c02(), b_c03(), b_c04(), b_l01(), b_l02(), b_l03(), b_l04(),
            b_l05(), b_l06(), b_l07(), b_l08(), b_l09(), b_l10()]


BUILDINGS = build_all()


# ---------------------------------------------------------------------------
# 自测与入口
# ---------------------------------------------------------------------------
EXPECTED = {
    "C01": ("小学校", 16, 11, 2),
    "C02": ("公共浴场", 14, 10, 1),
    "C03": ("诊所", 11, 9, 1),
    "C04": ("图书馆", 14, 10, 2),
    "L01": ("甜品店", 9, 7, 1),
    "L02": ("玩具店", 9, 7, 1),
    "L03": ("照相馆", 9, 8, 1),
    "L04": ("音乐屋", 10, 8, 1),
    "L05": ("小剧场", 15, 11, 1),
    "L06": ("魔法道具店", 10, 8, 1),
    "L07": ("冒险者训练场", 16, 11, 1),
    "L08": ("牧场", 13, 9, 1),
    "L09": ("玻璃花房", 12, 8, 1),
    "L10": ("桌游屋", 10, 8, 1),
}


def run_checks(buildings: list[Building], panels: list[Panel], svg_text: str):
    # 数据与面板检查
    codes = [b.code for b in buildings]
    if len(buildings) != 14 or set(codes) != set(EXPECTED):
        raise AssertionError(f"建筑清单不符: {codes}")
    for b in buildings:
        name, w, d, nf = EXPECTED[b.code]
        assert b.name == name and abs(b.w - w) < 1e-9 and abs(b.d - d) < 1e-9 and len(b.floors) == nf, b.code
        assert [p.floor for p in b.floors] == list(range(1, nf + 1)), b.code
        if len(b.floors) == 2:
            s1, s2 = b.floors[0].stair, b.floors[1].stair
            assert s1 and s2 and not s1.down and s2.down, f"{b.code} 楼梯方向"
            assert all(abs(getattr(s1, k) - getattr(s2, k)) < 1e-9 for k in ("x", "y", "w", "h")), f"{b.code} 楼梯未同位"
        for plan in b.floors:
            validate_plan(b, plan)
    # 专项内容
    by = {b.code: b for b in buildings}
    all_labels = {b.code: " ".join(f.label for fl in b.floors for f in fl.furns) + " " + " ".join(r.name for fl in b.floors for r in fl.rooms) + " " + b.daily for b in buildings}
    c3 = all_labels["C03"]
    for kw in ("药材", "制药", "回血", "Yesbi", "背包"):
        assert kw in c3, f"诊所缺少：{kw}"
    assert any(r.name == "训练厅" for fl in by["L07"].floors for r in fl.rooms), "训练场缺少训练厅"
    assert any(r.name == "畜舍" for fl in by["L08"].floors for r in fl.rooms), "牧场缺少畜舍"
    for b in buildings:
        if b.code not in ("C03", "L07"):
            assert b.daily.startswith("五人日常"), f"{b.code} 未写明五人日常"
    # 面板级标签/动线检查
    for p in panels:
        p.check()
    # SVG XML 解析自测
    root = ET.fromstring(svg_text)
    ns = "{http://www.w3.org/2000/svg}"
    assert root.tag == ns + "svg"
    assert root.attrib.get("viewBox") == f"0 0 {n(SHEET_W)} {n(SHEET_H)}"
    pgs = [g for g in root.iter(ns + "g") if g.attrib.get("class") == "floor-panel"]
    assert len(pgs) == 16, len(pgs)
    got = [(g.attrib["data-code"], int(g.attrib["data-floor"]), float(g.attrib["data-w"]), float(g.attrib["data-d"])) for g in pgs]
    want = []
    for code, (_, w, d, nf) in EXPECTED.items():
        for fl in range(1, nf + 1):
            want.append((code, fl, float(w), float(d)))
    assert got == want, (got, want)
    for g in pgs:
        assert any(e.attrib.get("data-role") == "outer" for e in g.iter(ns + "polyline"))
        assert any(e.attrib.get("data-role") == "room" for e in g.iter(ns + "rect"))
        assert any(e.attrib.get("data-role") == "furn" for e in g.iter(ns + "g"))
        code, fl = g.attrib["data-code"], int(g.attrib["data-floor"])
        if fl == 1:
            sd = [e for e in g.iter(ns + "rect") if e.attrib.get("data-role") == "south-door"]
            assert len(sd) == 1
            door_w = float(sd[0].attrib["width"])
            assert abs(door_w - 43.2) < 1e-6, (code, door_w)
            assert any(e.attrib.get("data-role") == "dim-depth" for e in g.iter(ns + "g"))
            assert any(e.attrib.get("data-role") == "dim-width" for e in g.iter(ns + "g"))
        if EXPECTED[code][3] == 2:
            st = [e for e in g.iter(ns + "g") if e.attrib.get("data-role") == "stair"]
            assert len(st) == 1
        # —— 回归检查：平面组只累计一次平移，尺寸线和门注不落在平面组内 ——
        _, ww, dd, _ = EXPECTED[code]
        bw, bd = ww * PX, dd * PX
        plan_gs = [ch for ch in list(g) if ch.tag == ns + "g" and ch.attrib.get("class") == "plan"]
        assert len(plan_gs) == 1, (code, fl)
        pg = plan_gs[0]
        mt = re.fullmatch(r"translate\(([-\d.]+) ([-\d.]+)\)", pg.attrib["transform"])
        assert mt, pg.attrib["transform"]
        bxp, ptp = float(mt.group(1)), float(mt.group(2))
        assert abs(bxp - (CARD_W - bw) / 2) < 1e-6, (code, fl, "plan-bx", bxp, bw)
        assert abs(ptp - (PLAN_ZONE_TOP + (PLAN_ZONE_H - (bd + BELOW_PX)) / 2)) < 1e-6, (code, fl, "plan-pt", ptp, bd)
        # 平面组内文字（房间名、家具名、指北针）只用组内坐标，必须落在建筑或右侧指北针范围内
        ptxts = list(pg.iter(ns + "text"))
        assert ptxts, (code, fl, "平面组无文字")
        for t in ptxts:
            tx, ty = float(t.attrib["x"]), float(t.attrib["y"])
            assert -6 <= tx <= bw + 46 and -6 <= ty <= bd + 4, (code, fl, "平面文字二次偏移", t.text, tx, ty)
        # 外廓与门：外廓折线包围盒等于 W×D；南门宽 43.2 px 且居中，位于南墙
        outer = [e for e in pg.findall(ns + "polyline") if e.attrib.get("data-role") == "outer"]
        assert len(outer) == 1
        pts = [tuple(float(v) for v in pair.split(",")) for pair in outer[0].attrib["points"].split()]
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        assert abs(min(xs)) < 1e-6 and abs(max(xs) - bw) < 1e-6
        assert abs(min(ys)) < 1e-6 and abs(max(ys) - bd) < 1e-6
        if fl == 1:
            assert abs(float(sd[0].attrib["x"]) - (bw / 2 - 0.9 * PX)) < 1e-6
            assert abs(float(sd[0].attrib["y"]) - (bd - 1.3)) < 1e-6
        # 尺寸组、门注是 floor-panel 的直接内容（不在 plan 组里）
        dim_d = [ch for ch in list(g) if ch.tag == ns + "g" and ch.attrib.get("data-role") == "dim-depth"]
        dim_w = [ch for ch in list(g) if ch.tag == ns + "g" and ch.attrib.get("data-role") == "dim-width"]
        assert len(dim_d) == 1 and len(dim_w) == 1, (code, fl, "尺寸线不在面板坐标层")
        dline = [e for e in dim_d[0].iter(ns + "line")
                 if abs(float(e.attrib["x1"]) - float(e.attrib["x2"])) < 1e-6
                 and abs(float(e.attrib["y2"]) - float(e.attrib["y1"])) > 40]
        wline = [e for e in dim_w[0].iter(ns + "line")
                 if abs(float(e.attrib["y1"]) - float(e.attrib["y2"])) < 1e-6
                 and abs(float(e.attrib["x2"]) - float(e.attrib["x1"])) > 100]
        assert len(dline) == 1 and len(wline) == 1
        assert abs(float(dline[0].attrib["x1"]) - (bxp - 25)) < 1e-6
        assert abs(float(dline[0].attrib["y1"]) - ptp) < 1e-6 and abs(float(dline[0].attrib["y2"]) - (ptp + bd)) < 1e-6
        assert abs(float(wline[0].attrib["x1"]) - bxp) < 1e-6 and abs(float(wline[0].attrib["x2"]) - (bxp + bw)) < 1e-6
        assert abs(float(wline[0].attrib["y1"]) - (ptp + bd + 43)) < 1e-6
        wtext = [e for e in dim_w[0].iter(ns + "text") if (e.text or "").strip() == f"{n(ww)} m"]
        assert len(wtext) == 1
        assert abs(float(wtext[0].attrib["x"]) - (bxp + bw / 2)) < 1e-6
        assert abs(float(wtext[0].attrib["y"]) - (ptp + bd + 38)) < 1e-6
        expect_note = "南门 1.8 m" if fl == 1 else "楼梯同位返回一层"
        nt = [e for e in list(g) if e.tag == ns + "text" and (e.text or "").strip() == expect_note]
        assert len(nt) == 1, (code, fl, expect_note)
        assert abs(float(nt[0].attrib["x"]) - (bxp + bw / 2)) < 1e-6
        assert abs(float(nt[0].attrib["y"]) - (ptp + bd + 25)) < 1e-6
        # 直接文字全部在卡片内
        for e in list(g):
            if e.tag == ns + "text":
                ex, ey = float(e.attrib["x"]), float(e.attrib["y"])
                assert 0 <= ex <= CARD_W and 0 <= ey <= CARD_H, (code, fl, "直接文字越出卡片", e.text, ex, ey)
    texts = [t.text or "" for t in root.iter(ns + "text")]
    for kw in ("新建筑分层平面图", "南门 1.8 m", "Yesbi 场外管理背包", "上北下南"):
        assert any(kw in t for t in texts), kw
    return {
        "panels": len(pgs), "rooms": sum(len(fl.rooms) for b in buildings for fl in b.floors),
        "furns": sum(len(fl.furns) for b in buildings for fl in b.floors),
        "labels": sum(len(p.labels) for p in panels),
    }


def main():
    here = Path(__file__).resolve().parent
    out_path = here / "新建筑分层.svg"
    panels = [Panel(b, p) for b in BUILDINGS for p in b.floors]
    svg = render_svg(BUILDINGS)
    for idx, panel in enumerate(panels):
        r, c = divmod(idx, COLS)
        panel.render(MARGIN_X + c * (CARD_W + GAP_X), HEADER_H + r * (CARD_H + GAP_Y))
    stats = run_checks(BUILDINGS, panels, svg)
    out_path.write_text(svg + "\n", encoding="utf-8")
    # 写盘后再从磁盘解析一次，确认 UTF-8 与 XML 完整
    ET.parse(out_path)
    print(f"已生成 {out_path.name}: {stats['panels']} 层 / {len(BUILDINGS)} 栋 / {stats['rooms']} 房间 / {stats['furns']} 件互动家具 / {stats['labels']} 处文字，XML 解析通过")


if __name__ == "__main__":
    try:
        main()
    except AssertionError as exc:
        print("自测失败：", exc)
        sys.exit(1)
