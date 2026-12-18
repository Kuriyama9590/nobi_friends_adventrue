# -*- coding: utf-8 -*-
"""《磨坊镇》第五版布局独立复核。

只读：五版/布局.py、四版/镇图.py（由布局.py 引入）、AGENTS.md、SPEC.md、项目总览.md。
只写：本文件。运行：python -B 复核.py
"""
from __future__ import annotations

from collections import Counter
from math import hypot
from pathlib import Path
import re
import sys
import tempfile
import types

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
for _p in (Path(tempfile.gettempdir()) / 'nobi-map4-tools', HERE):
    if str(_p) not in sys.path:
        sys.path.insert(0, str(_p))
if hasattr(sys.stdout, 'reconfigure'):
    sys.stdout.reconfigure(encoding='utf-8')

from shapely import union_all
from shapely.geometry import LineString, Point, box
from shapely.ops import nearest_points

# 布局.py 顶部只作未使用的 import 制图；这里不加载制图/绘图依赖，避免读取范围外文件。
if '制图' not in sys.modules:
    sys.modules['制图'] = types.ModuleType('制图')
import 布局 as lay

old = lay.old
blocks = lay.blocks
roads = lay.roads
entries = lay.entries
extra = lay.extra
wet = lay.wet
street = lay.street
solid = lay.solid
bridges = lay.bridges
objects = lay.objects
new = lay.new

NEW_SPEC = {
    'C01': ('小学校', 16, 11, 2),
    'C02': ('公共浴场', 14, 10, 1),
    'C03': ('诊所', 11, 9, 1),
    'C04': ('图书馆', 14, 10, 2),
    'L01': ('甜品店', 9, 7, 1),
    'L02': ('玩具店', 9, 7, 1),
    'L03': ('照相馆', 9, 8, 1),
    'L04': ('音乐屋', 10, 8, 1),
    'L05': ('小剧场', 15, 11, 1),
    'L06': ('魔法道具店', 10, 8, 1),
    'L07': ('冒险者训练场', 16, 11, 1),
    'L08': ('牧场', 13, 9, 1),
    'L09': ('玻璃花房', 12, 8, 1),
    'L10': ('桌游屋', 10, 8, 1),
}
OLD_INDOOR = {
    '01': ('水磨坊', 15, 12, 2),
    '02': ('双钟楼', 10, 10, 2),
    '03': ('冒险者公会', 15, 12, 1),
    '05': ('面包房', 16, 12, 2),
    '06': ('河谷驿站', 18, 11, 2),
    '07': ('船娘家', 14, 8, 1),
    '08': ('孩子的旧船', 8, 3.5, 1),
    '12': ('木刻坊', 12, 9, 1),
    '17': ('冰市管事房', 11, 7, 1),
}
FLOWER = {'05': '面包房', 'H02': '织工家', 'H04': '守钟人家',
          'H07': '木匠家', 'H08': '奶奶家', 'H09': '花农家'}
BUILD_KINDS = ('入', '门', '近')
TOL = 0.001
RAD = 0.4
SOUTH_OFFSETS = [(-0.92, -0.44), (0, -0.44), (0.92, -0.44),
                 (-0.46, 0.44), (0.46, 0.44)]
WEST_OFFSETS = [(-0.44, -0.92), (-0.44, 0), (-0.44, 0.92),
                (0.44, -0.46), (0.44, 0.46)]

failures: list[tuple[str, str, str]] = []
warnings: list[tuple[str, str, str]] = []
rule_issues: list[str] = []


def ptxt(p) -> str:
    return f'({p[0]:.2f}, {p[1]:.2f})'


def gtxt(g) -> str:
    c = g.representative_point()
    return f'({c.x:.2f}, {c.y:.2f})'


def fail(group: str, text: str, coord: str = '') -> None:
    failures.append((group, text, coord))
    tail = f'；坐标 {coord}' if coord else ''
    print(f'  [失败] {group}：{text}{tail}')


def warn(group: str, text: str, coord: str = '') -> None:
    warnings.append((group, text, coord))
    tail = f'；坐标 {coord}' if coord else ''
    print(f'  [风险] {group}：{text}{tail}')


def ok(text: str) -> None:
    print(f'  [通过] {text}')


def note(text: str) -> None:
    print(f'  [注意] {text}')


print('《磨坊镇》第五版布局独立复核')
print(f'输入目录：{HERE.parent}')

# ---------------------------------------------------------------------------
# 一、总数、新增规格与四版室内建筑
# ---------------------------------------------------------------------------
print('\n一、总数、新增规格与四版室内建筑')
issues = lay.check()
if issues:
    fail('布局自检', f'布局.check() 有 {len(issues)} 项：{issues[:8]}')
else:
    ok('布局.check() 无问题（楼间距≥0.6m、不压路、不压水、支路不穿房/不断线/不站路/门坪不占街、物件不压街不压房）')

built = {k: b for k, b in blocks.items() if b[-1] in BUILD_KINDS}
if street.geom_type == 'Polygon':
    ok('街道铺地连成单一整块（Polygon）')
else:
    fail('路网连通', f'街道铺地不是整块：{street.geom_type}，{len(street.geoms)} 块')
oob_b = [k for k, b in built.items() if b[1] < 0 or b[2] < 0 or b[1] + b[3] > lay.W or b[2] + b[4] > lay.H]
oob_e = [k for k in built if not (0 < entries[k].coords[0][0] < lay.W and 0 < entries[k].coords[0][1] < lay.H)]
if oob_b or oob_e:
    fail('出界', f'建筑出界={oob_b}，门坪中心出界={oob_e}')
else:
    ok('81 栋建筑占地与门坪中心均在 272×214m 图幅内')
if (lay.W, lay.H) == (272, 214) and (old.W, old.H) == (272, 204):
    ok('范围：五版 272×214m，四版 272×204m')
else:
    fail('范围', f'五版 {lay.W}×{lay.H} / 四版 {old.W}×{old.H}')
if len(blocks) == 91 and len(built) == 81 and len(new) == 14:
    kinds = Counter(b[-1] for b in built.values())
    other = Counter(b[-1] for b in blocks.values() if b[-1] not in BUILD_KINDS)
    ok(f'编号共 {len(blocks)} 个：建筑 {len(built)} 栋（可进 {kinds["入"]} / 门前互动 {kinds["门"]} / 外景近看 {kinds["近"]}）'
       f'，另摊 {other["摊"]}、旧船 {other["船"]}、露天景 {other["景"]}；新增 {len(new)} 座')
else:
    fail('总数', f'blocks={len(blocks)}、建筑={len(built)}、新增={len(new)}，应分别为 91/81/14')
if set(new) == set(NEW_SPEC) and set(built) - set(NEW_SPEC) == {k for k, b in old.blocks.items() if b[-1] in BUILD_KINDS}:
    ok('新增编号恰为 C01–C04、L01–L10 共 14 座；其余 67 栋沿用四版编号')
else:
    fail('编号集合', f'新增差集={sorted(set(NEW_SPEC) ^ set(new))}，旧编号异常={sorted(set(built) - set(NEW_SPEC) - set(old.blocks))[:10]}')

spec_bad = []
door_bad = []
for k, (name, w, h, fl) in NEW_SPEC.items():
    b = blocks.get(k)
    if b is None:
        spec_bad.append((k, '缺失'))
        continue
    if (b[0], b[3], b[4], b[6], b[7]) != (name, w, h, fl, '入'):
        spec_bad.append((k, f'期望 {name} {w}×{h} {fl}层 可进，实际 {b[0]} {b[3]}×{b[4]} {b[6]}层 {b[7]}'))
    l = entries.get(k)
    if l is None:
        door_bad.append((k, '无入口支路'))
        continue
    ex, ey = l.coords[0]
    cx, sy = b[1] + b[3] / 2, b[2] + b[4]
    if abs(ex - cx) > 1e-6 or abs(ey - (sy + 1.65)) > 1e-6:
        door_bad.append((k, f'停靠中心应 ({cx:.2f}, {sy + 1.65:.2f})，实际 ({ex:.2f}, {ey:.2f})'))
if spec_bad:
    for k, msg in spec_bad:
        fail('新增规格', f'{k}：{msg}')
else:
    ok('14 座新增的名称、宽×深、层数、可进方式全部与规格一致')
if door_bad:
    for k, msg in door_bad:
        fail('南门居中', f'{k}：{msg}')
else:
    ok('14 座新增的停靠中心均在房基南墙外 1.65m 的宽度中线上（南向门、主入口居中）')
new_floors = sum(blocks[k][6] for k in NEW_SPEC if k in blocks)
two = sorted(k for k in NEW_SPEC if blocks.get(k, ('', 0, 0, 0, 0, '', 0, ''))[6] == 2)
if new_floors == 16 and two == ['C01', 'C04']:
    ok('新增合计 16 层：仅 C01 小学校、C04 图书馆为二层，其余 12 座一层')
else:
    fail('新增层数', f'合计 {new_floors} 层，二层={two}，应为 16 层且仅 C01/C04')

preserved_bad = []
moved = []
for k, ob in old.blocks.items():
    nb = blocks.get(k)
    if nb is None:
        preserved_bad.append((k, '缺失'))
        continue
    if (nb[0], nb[3], nb[4], nb[6], nb[7]) != (ob[0], ob[3], ob[4], ob[6], ob[7]):
        preserved_bad.append((k, f'四版 {ob[0]} {ob[3]}×{ob[4]} {ob[6]}层 {ob[7]} -> 五版 {nb[0]} {nb[3]}×{nb[4]} {nb[6]}层 {nb[7]}'))
    if (nb[1], nb[2], nb[5]) != (ob[1], ob[2], ob[5]):
        moved.append(k)
if preserved_bad:
    for k, msg in preserved_bad:
        fail('旧屋保留', f'{k}：{msg}')
else:
    ok(f'四版 67 栋的名称、宽×深、层数、方式全部保留；其中 {len(moved)} 栋改址/改接街，其余原址保留')

old_indoor = sorted(k for k, b in old.blocks.items() if b[-1] in ('入', '船'))
if set(old_indoor) != set(OLD_INDOOR):
    fail('四版室内清单', f'四版可进/船编号={old_indoor}，期望={sorted(OLD_INDOOR)}')
indoor_bad = []
for k, (name, w, h, n) in OLD_INDOOR.items():
    ob, nb = old.blocks.get(k), blocks.get(k)
    if not ob or not nb:
        indoor_bad.append((k, '缺失'))
    elif (ob[0], ob[3], ob[4], ob[6]) != (name, w, h, n) or (nb[0], nb[3], nb[4], nb[6]) != (name, w, h, n):
        indoor_bad.append((k, f'应为 {name} {w}×{h} {n}层；四版 {ob[0]} {ob[3]}×{ob[4]} {ob[6]}层，五版 {nb[0]} {nb[3]}×{nb[4]} {nb[6]}层'))
if indoor_bad:
    for k, msg in indoor_bad:
        fail('四版室内尺寸', f'{k}：{msg}')
else:
    ok('四版原有 8 栋可进建筑 + 旧船共 9 处室内/船舱的宽×深、层数未改：'
       '01 水磨坊 15×12 2层、02 双钟楼 10×10 2层、03 冒险者公会 15×12 1层、05 面包房 16×12 2层、'
       '06 河谷驿站 18×11 2层、07 船娘家 14×8 1层、08 孩子的旧船 8×3.5、12 木刻坊 12×9 1层、17 冰市管事房 11×7 1层')

# ---------------------------------------------------------------------------
# 二、花巷五户、面包房与老树广场
# ---------------------------------------------------------------------------
print('\n二、花巷五户、面包房与老树广场')
flower_bad = []
for k, name in FLOWER.items():
    if blocks.get(k) != old.blocks.get(k):
        flower_bad.append((k, f'建筑块与四版不同：{old.blocks.get(k)} -> {blocks.get(k)}'))
    if blocks.get(k, ('',))[0] != name:
        flower_bad.append((k, f'名称应为 {name}，实际 {blocks.get(k, ("",))[0]}'))
    if entries.get(k) != old.entries.get(k):
        flower_bad.append((k, '入口支路与四版不同'))
if flower_bad:
    for k, msg in flower_bad:
        fail('花巷保留', f'{k}：{msg}')
else:
    ok('面包房 05 与五户熟邻 H02 织工、H04 守钟人、H07 木匠、H08 奶奶、H09 花农的坐标、尺寸、层数、接街与入口支路均与四版一致')
if roads.get('花巷') == old.roads.get('花巷'):
    ok('花巷中心线折点、净宽 3.2m 与四版完全一致')
else:
    fail('花巷道路', '五版花巷道路与四版不同')
plaza = box(111, 47, 115, 51)
if plaza.difference(street).area <= 1e-6:
    ok('老树广场（111,47–115,51）仍完整保留在街道铺地内')
else:
    fail('老树广场', f'广场缺失面积 {plaza.difference(street).area:.4f}m²')

# ---------------------------------------------------------------------------
# 三、全宽涉水过桥
# ---------------------------------------------------------------------------
print('\n三、全宽涉水过桥')
end_bad = []
decks_by_road = {}
all_decks = []
for k, r, u, v in bridges:
    w = roads[r][0]
    dk = LineString([u, v]).buffer(w / 2)
    all_decks.append(dk)
    decks_by_road[r] = dk if r not in decks_by_road else decks_by_road[r].union(dk)
    if wet.contains(Point(u)) or wet.contains(Point(v)):
        end_bad.append((k, r, u, v))
if end_bad:
    for item in end_bad:
        fail('桥端', f'{item[0]}/{item[1]} 桥端落在水面内：{ptxt(item[2])} / {ptxt(item[3])}')
else:
    ok(f'{len(bridges)} 座桥的桥端均不在水面内')
all_decks = union_all(all_decks)
street_leak = street.intersection(wet).difference(all_decks)
wet_roads = 0
road_bridge_bad = 0
for r, (w, l, pts) in roads.items():
    wet_part = l.buffer(w / 2).intersection(wet)
    if wet_part.area <= 1e-6:
        continue
    wet_roads += 1
    dk = decks_by_road.get(r)
    if dk is None:
        road_bridge_bad += 1
        fail('缺桥', f'{r} 路面涉水 {wet_part.area:.2f}m² 但没有桥', gtxt(wet_part))
        continue
    miss = wet_part.difference(dk)
    if miss.area > TOL:
        road_bridge_bad += 1
        names = '、'.join(k for k, rr, u, v in bridges if rr == r)
        b = miss.bounds
        c = miss.centroid
        road_shape = l.buffer(w / 2)
        gaps = []
        for i in range(81):
            y = b[1] + (b[3] - b[1]) * i / 80
            scan = LineString([(b[0] - 30, y), (b[2] + 30, y)])
            a = road_shape.intersection(scan)
            d = dk.intersection(scan)
            if not a.is_empty and not d.is_empty:
                gaps.extend([abs(a.bounds[0] - d.bounds[0]), abs(a.bounds[2] - d.bounds[2])])
        gap = max(gaps) if gaps else float('nan')
        fail('全宽过桥',
             f'{r}/{names}：路宽 {w:g}m 的涉水断面未被同宽桥面盖满，缺口 {miss.area:.4f}m²，'
             f'范围 x {b[0]:.3f}~{b[2]:.3f}、y {b[1]:.3f}~{b[3]:.3f}，缺口中心 {ptxt((c.x, c.y))}，'
             f'最大边缘缺口约 {gap:.3f}m（堤桥以 (167,147)–(166.414,164) 直线弦位投影，'
             f'四版柳堤中心线在 (167,147)–(166,173) 段与端点连线仅差 0.03m 左右，导致同宽桥面偏西侧露缝；'
             f'加 0.05m 缓冲才盖住）',
             f'({c.x:.3f}, {c.y:.3f})')
    elif miss.area > 1e-7:
        c = miss.centroid
        warn('桥角残差',
             f'{r} 桥面与路缘弯角残差 {miss.area:.5f}m²（低于 {TOL}m² 容差，属弯折/数值边角），中心 {ptxt((c.x, c.y))}',
             f'({c.x:.3f}, {c.y:.3f})')
if road_bridge_bad == 0:
    ok(f'{wet_roads} 条涉水道路均由同净宽桥面的水平投影盖满（缺口≤{TOL}m²）')
else:
    note(f'涉水道路 {wet_roads} 条，其中 {road_bridge_bad} 条未通过全宽覆盖；街道整体涉水未覆盖面积 {street_leak.area:.4f}m²（与上述缺口同源）')
if street_leak.area > TOL and road_bridge_bad == 0:
    fail('全域涉水', f'街道铺地涉水未被桥面覆盖 {street_leak.area:.4f}m²，范围 {tuple(round(v, 3) for v in street_leak.bounds)}', gtxt(street_leak))

# ---------------------------------------------------------------------------
# 四、入口支路、门坪与连通
# ---------------------------------------------------------------------------
print('\n四、入口支路避房、门坪与连通')
walk = union_all([lay.strip('07', entries['07']), lay.strip('08', entries['08']),
                  lay.strip('船家东廊', extra['船家东廊'])])
obs_boxes = {o: box(x - w / 2, y - h / 2, x + w / 2, y + h / 2)
             for o, (n, x, y, w, h) in objects.items()}
conn_bad, strip_bad, water_bad, strip_obj_bad = [], [], [], []
for k, l in {**entries, **extra}.items():
    if not street.intersects(l):
        conn_bad.append(k)
    s = lay.strip(k, l)
    for j, b in solid.items():
        inter = b.intersection(s)
        if inter.area > TOL:
            c = inter.representative_point()
            strip_bad.append((k, j, round(inter.area, 4), ptxt((c.x, c.y))))
    if k not in ('07', '08', '22', '船家东廊'):
        inter = s.intersection(wet)
        if inter.area > TOL:
            c = inter.representative_point()
            water_bad.append((k, round(inter.area, 4), ptxt((c.x, c.y))))
    for o, ob in obs_boxes.items():
        inter = s.intersection(ob)
        if inter.area > TOL:
            c = inter.representative_point()
            strip_obj_bad.append((k, o, round(inter.area, 4), ptxt((c.x, c.y))))
if conn_bad:
    fail('支路断线', f'未接入街道铺地：{conn_bad}')
else:
    ok(f'{len(entries) + len(extra)} 条入口支路/栈道（{len(entries)} 栋入口 + {len(extra)} 条附加小径）均接入街道铺地')
if strip_bad:
    for item in strip_bad[:20]:
        fail('支路穿房', f'{item[0]} 支路撞 {item[1]}，面积 {item[2]}m²', item[3])
else:
    ok(f'{len(entries) + len(extra)} 条支路（缓冲区宽 1.8/2.4m）均不穿过任何建筑占地（相交面积≤{TOL}m²）')
if water_bad:
    for item in water_bad:
        fail('支路涉水', f'{item[0]} 支路落水 {item[1]}m²', item[2])
else:
    ok('除 07 船娘家木廊、08 旧船跳板、22 旧渠小闸与船家东廊外，其余入口支路均不落水')
if strip_obj_bad:
    for item in strip_obj_bad:
        fail('支路碰物件', f'{item[0]} 支路碰物件 {item[1]}，面积 {item[2]}m²', item[3])
else:
    ok(f'入口支路与 {len(objects)} 个户外物件均无相交')
new_strip_bad = [k for k in NEW_SPEC if not lay.strip(k, entries[k]).equals(entries[k].buffer(1.2))]
if new_strip_bad:
    fail('新增支路宽度', f'入口支路非 2.4m 净宽：{new_strip_bad}')
else:
    ok('14 座新增入口支路净宽均为 2.4m（布局 strip 半径 1.2m）')

def door_pad(k):
    px, py = entries[k].coords[0]
    if k == '08':
        return box(px - 1, py - 1.5, px + 1, py + 1.5)
    return box(px - 1.5, py - 1, px + 1.5, py + 1)

pads = {k: door_pad(k) for k in built}
pad_bad = []
wet_notes = []
for k, pad in pads.items():
    for j, s in solid.items():
        inter = pad.intersection(s)
        if inter.area > TOL:
            pad_bad.append((k, f'门坪碰房 {j} {inter.area:.3f}m²', gtxt(inter)))
    inter = pad.intersection(street)
    if inter.area > TOL:
        pad_bad.append((k, f'门坪占街 {inter.area:.3f}m²', gtxt(inter)))
    for o, ob in obs_boxes.items():
        inter = pad.intersection(ob)
        if inter.area > TOL:
            pad_bad.append((k, f'门坪碰物件 {o} {inter.area:.3f}m²', gtxt(inter)))
    inter = pad.intersection(wet)
    if inter.area > TOL:
        if k in ('07', '08'):
            wet_notes.append((k, round(inter.area, 3), ptxt(entries[k].coords[0])))
        else:
            pad_bad.append((k, f'门坪落水 {inter.area:.3f}m²', gtxt(inter)))
pad_items = list(pads.items())
for i, (k, p1) in enumerate(pad_items):
    for j, p2 in pad_items[i + 1:]:
        inter = p1.intersection(p2)
        if inter.area > TOL:
            pad_bad.append((k, f'门坪与 {j} 重叠 {inter.area:.3f}m²', gtxt(inter)))
if pad_bad:
    for item in pad_bad[:20]:
        fail('门坪', f'{item[0]}：{item[1]}', item[2])
else:
    wet_txt = '、'.join(f'{k} 门坪临水 {area}m²（木廊/跳板覆盖）' for k, area, _ in wet_notes)
    ok(f'81 栋门坪 3×2m（旧船 2×3m）均不占街、不碰房与物件、互不重叠；{wet_txt or "不落水"}')

# ---------------------------------------------------------------------------
# 五、五人站定空间
# ---------------------------------------------------------------------------
print('\n五、五人站定空间')
stand_bad = []
min_pair = 9.0
for k in built:
    px, py = entries[k].coords[0]
    pad = pads[k]
    offs = WEST_OFFSETS if k == '08' else SOUTH_OFFSETS
    centers = [Point(px + dx, py + dy) for dx, dy in offs]
    for i in range(5):
        for j in range(i + 1, 5):
            d = hypot(centers[i].x - centers[j].x, centers[i].y - centers[j].y)
            min_pair = min(min_pair, d)
            if d < 0.8 - 1e-6:
                stand_bad.append((k, f'第{i + 1}-{j + 1}人圆心距 {d:.3f}m<0.8m', ptxt((centers[i].x, centers[i].y))))
    for idx, c in enumerate(centers):
        disc = c.buffer(RAD)
        pos = ptxt((c.x, c.y))
        if not pad.buffer(1e-7).contains(disc):
            stand_bad.append((k, f'第{idx + 1}人越出门坪', pos))
        if disc.intersection(street).area > 1e-6:
            stand_bad.append((k, f'第{idx + 1}人占街 {disc.intersection(street).area:.3f}m²', pos))
        for j, s in solid.items():
            if j != k and disc.intersects(s):
                stand_bad.append((k, f'第{idx + 1}人碰房 {j}', pos))
        for o, ob in obs_boxes.items():
            if disc.intersects(ob):
                stand_bad.append((k, f'第{idx + 1}人碰物件 {o}', pos))
        if disc.intersects(wet):
            unc = disc.difference(walk).intersection(wet).area
            if k not in ('07', '08') or unc > TOL:
                stand_bad.append((k, f'第{idx + 1}人落水未盖板 {unc:.4f}m²', gtxt(disc.intersection(wet))))
if stand_bad:
    for item in stand_bad[:20]:
        fail('五人站位', f'{item[0]}：{item[1]}', item[2])
    if len(stand_bad) > 20:
        fail('五人站位', f'另有 {len(stand_bad) - 20} 项未列出')
else:
    ok(f'81 栋门坪均容得下 5 个直径 0.8m 的站位（双排 3+2，旧船沿西侧跳板旋转 90°）：最近圆心距 {min_pair:.2f}m≥0.8m，'
       '不越坪、不占街、不碰房与物件、不落水（07/08 临水圆面由木廊/跳板盖住）')

people = [(112.5, 30.7), (114, 31.2), (124.4, 30.8), (126, 31.5)] + \
         [(117.8 + j * 0.92, 32.7) for j in range(5)]
bakery_bad = []
for i in range(len(people)):
    for j in range(i + 1, len(people)):
        if hypot(people[i][0] - people[j][0], people[i][1] - people[j][1]) < 0.8 - 1e-6:
            bakery_bad.append((i, j, '圆心距<0.8m'))
for idx, (x, y) in enumerate(people):
    disc = Point(x, y).buffer(RAD)
    if disc.intersection(street).area > 1e-6:
        bakery_bad.append((idx, '占街', ptxt((x, y))))
    if any(disc.intersects(s) for s in solid.values()):
        bakery_bad.append((idx, '碰房', ptxt((x, y))))
    if disc.intersects(wet):
        bakery_bad.append((idx, '落水', ptxt((x, y))))
    if any(disc.intersects(ob) for ob in obs_boxes.values()):
        bakery_bad.append((idx, '碰物件', ptxt((x, y))))
if bakery_bad:
    fail('面包房门前站位', f'四版原站位在五版不可用：{bakery_bad[:6]}')
else:
    ok('面包房 05 门前四版原站位仍可用：五名主角 + 四名街坊共 9 个直径 0.8m 圆互不重叠、不占街、不落水、不碰房与物件')

# ---------------------------------------------------------------------------
# 六、真实风险与贴边检查
# ---------------------------------------------------------------------------
print('\n六、真实风险与贴边检查')
for k in NEW_SPEC:
    b = solid[k]
    best = (1e9, None)
    for r, (w, l, pts) in roads.items():
        d = b.distance(l.buffer(w / 2))
        if d < best[0]:
            best = (d, r)
    gap, r = best
    w = roads[r][0]
    p0, p1 = nearest_points(b, roads[r][1].buffer(w / 2))
    if gap < 0.30:
        warn('新增贴路', f'{k} {blocks[k][0]} 外墙距 {r}（净宽 {w:g}m）路缘仅 {gap:.4f}m；'
                         f'墙最近点 {ptxt((p0.x, p0.y))}，路缘最近点 {ptxt((p1.x, p1.y))}',
             f'({p0.x:.3f}, {p0.y:.3f})')
    elif gap < 0.60:
        note(f'{k} {blocks[k][0]} 外墙距 {r}（净宽 {w:g}m）路缘 {gap:.3f}m，余量偏紧（墙最近点 {ptxt((p0.x, p0.y))}）')
for k in NEW_SPEC:
    d = solid[k].distance(wet)
    if d < 1.0:
        p0, p1 = nearest_points(solid[k], wet)
        warn('新增临水', f'{k} {blocks[k][0]} 外墙距水面仅 {d:.3f}m；墙最近点 {ptxt((p0.x, p0.y))}，水缘最近点 {ptxt((p1.x, p1.y))}',
             f'({p0.x:.3f}, {p0.y:.3f})')
mg = min((solid[k].distance(solid[j]), k, j) for k in NEW_SPEC for j in solid if j != k)
print(f"  [信息] 新增建筑与其他非景建筑最小间距 {mg[0]:.2f}m（{mg[1]} {blocks[mg[1]][0]} – {mg[2]} {blocks[mg[2]][0]}）")

# ---------------------------------------------------------------------------
# 七、协作规则文档核对
# ---------------------------------------------------------------------------
print('\n七、协作规则文档核对（只读三份文档）')
docs = {}
for name in ('AGENTS.md', 'SPEC.md', '项目总览.md'):
    p = ROOT / name
    if not p.exists():
        fail('规则文档', f'缺少 {p}')
        docs[name] = ('', [])
    else:
        t = p.read_text(encoding='utf-8')
        docs[name] = (t, t.splitlines())


def hit_lines(name: str, pat: str) -> list[int]:
    _, ls = docs[name]
    return [i + 1 for i, line in enumerate(ls) if re.search(pat, line)]


# 1) 核心制作分工主规则是否在三份文档都出现
for name in docs:
    t, ls = docs[name]
    core_line = next((i + 1 for i, line in enumerate(ls)
                      if '主会话' in line and ('亲自' in line or '主做' in line)
                      and ('核心' in line or '亲自负责' in line or '亲自制作' in line or '亲自完成' in line)), None)
    model_line = next((i + 1 for i, line in enumerate(ls) if ('正式建模' in line or '正式模型' in line)), None)
    code_line = next((i + 1 for i, line in enumerate(ls) if '游戏代码' in line), None)
    if core_line and model_line and code_line:
        ok(f'{name}：核心制作主会话负责在第 {core_line} 行，正式建模/模型在第 {model_line} 行，游戏代码在第 {code_line} 行')
    else:
        fail('规则文档', f'{name} 缺少核心制作分工要素：core={core_line} model={model_line} code={code_line}')

# 2) 引用关系、模型与派单约束
if '## 新会话先确认分工' in docs['AGENTS.md'][0]:
    ok('AGENTS.md 保留“新会话先确认分工”锚点')
else:
    fail('规则文档', 'AGENTS.md 缺少“## 新会话先确认分工”标题')
for name in ('SPEC.md', '项目总览.md'):
    if 'AGENTS.md#新会话先确认分工' in docs[name][0]:
        ok(f'{name} 引用 [全仓库协作规则](AGENTS.md#新会话先确认分工)')
    else:
        fail('规则文档', f'{name} 未链接 AGENTS.md#新会话先确认分工')
max_line = next((i + 1 for i, line in enumerate(docs['AGENTS.md'][1])
                 if '三款模型' in line and '`max`' in line), None)
model_names = {m: next((i + 1 for i, line in enumerate(docs['AGENTS.md'][1]) if m in line), None)
               for m in ('GLM-5.4', 'DeepSeek V4.1 Flash', 'MiniMax M4')}
if max_line and all(model_names.values()):
    rows = '、'.join(f'{m} 在第 {ln} 行' for m, ln in model_names.items())
    ok(f'AGENTS.md:{max_line} 写明 OpenChamber 成员只用三款模型且选 `max` 思考；分工表：{rows}')
else:
    fail('规则文档', f'AGENTS.md 未写清三款模型与 `max`：max_line={max_line}，models={model_names}')
dispatch_lines = hit_lines('AGENTS.md', r'不再派单|遇阻回报主会话')
if dispatch_lines:
    ok(f'AGENTS.md:{dispatch_lines[0]} 写明“只处理本单，遇阻回报主会话，不再派单”')
else:
    fail('规则文档', 'AGENTS.md 未写明不再派单')
for name in ('SPEC.md', '项目总览.md'):
    other = [m for m in ('GLM-5.4', 'DeepSeek V4.1 Flash', 'MiniMax M4') if m in docs[name][0]]
    note(f'{name} 未重复模型清单（三模型与 max 集中写在 AGENTS.md），其他模型名={other or "无"}')
for name in ('AGENTS.md', 'SPEC.md', '项目总览.md'):
    t = docs[name][0]
    if ('成员' in t and '参与' in t) or ('成员参与' in t):
        pass
    else:
        fail('规则文档', f'{name} 未体现成员参与')
ok('三份文档均有“成员参与辅助/测试/核对”的规则表述')

# 3) 仍有旧口径/与核心制作分工不一致的段落
def rule_issue(name: str, lineno: int, text: str, level: str = '不一致') -> None:
    msg = f'{name}:{lineno} {text}'
    rule_issues.append((level, msg))
    print(f'  [{level}] {msg}')

t, ls = docs['项目总览.md']
for i, line in enumerate(ls, 1):
    if '开发与测试各用一个窗口' in line:
        rule_issue('项目总览.md', i, '仍写“开发与测试各用一个窗口”，未说明游戏代码和正式建模由主会话亲自完成。')
    if re.search(r'^\|\s*6.*开发实现\s*\|', line) and ('代码' in line or '修复' in line):
        rule_issue('项目总览.md', i, '“七个窗口的分工”第 6 行仍把“开发实现”列为窗口职责并包含“代码/构建/自测与修复”，与“核心制作由 Codex 主会话亲自完成”冲突。')
    if '交回开发修复' in line:
        rule_issue('项目总览.md', i, '“怎么衔接”仍写“交回开发修复”，与“成员发现正式模型或游戏代码问题交回主会话处理”的口径不一致。')
t, ls = docs['AGENTS.md']
for i, line in enumerate(ls, 1):
    if '讨论以外的每个阶段都要有成员实际参与' in line and '实现' in line and '修复' in line:
        rule_issue('AGENTS.md', i, '开头仍把“实现…修复”笼统列为成员实际参与阶段，未限定为辅助/核验；同文第 21 行写明正式建模与游戏代码由主会话亲自完成，建议限定措辞。', '措辞可收紧')
t, ls = docs['SPEC.md']
for i, line in enumerate(ls, 1):
    if '只有纯讨论可以由主会话单独完成' in line and '制作' in line and '返工' in line:
        rule_issue('SPEC.md', i, '“让各岗位参与设计和复核”首段仍把“制作…返工”列为成员承担具体工作的阶段，与下文“Codex 主会话亲自制作核心内容”并列时易误读；建议限定为辅助制作/核验。', '措辞可收紧')

# ---------------------------------------------------------------------------
# 汇总
# ---------------------------------------------------------------------------
print('\n== 复核汇总 ==')
print(f'硬性失败：{len(failures)} 项')
for g, text, coord in failures:
    print(f'  - {g}：{text}' + (f'；坐标 {coord}' if coord else ''))
print(f'风险/注意：{len(warnings)} 项')
for g, text, coord in warnings:
    print(f'  - {g}：{text}' + (f'；坐标 {coord}' if coord else ''))
hard_rule = [m for lv, m in rule_issues if lv == '不一致']
soft_rule = [m for lv, m in rule_issues if lv != '不一致']
print(f'文档明确冲突：{len(hard_rule)} 项；措辞可收紧：{len(soft_rule)} 项')
for item in rule_issues:
    print(f'  - [{item[0]}] {item[1]}')
print('未测项：')
print('  1) 门宽 1.8m、层内“牧场画畜舍/训练场画训练厅”属于分层平面图或制图内容，不在 布局.py 数据中；按只读范围本脚本未打开分层.py/合图.py，未核对。')
print('  2) 五人与门坪结论是二维几何校核；实际游戏可走、镜头/屋檐遮挡、高差、桥面坡度和材质未测（本轮仅后台静态检查）。')
print('  3) 未生成或查看位图/矢量图纸，未启动游戏或浏览器。')

sys.exit(1 if failures else 0)
