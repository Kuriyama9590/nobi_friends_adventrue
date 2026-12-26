# 铜斗飞轮磨豆机 · 可编辑 Blender 道具母版
# 在 master080.py 前 181 行的全局命名空间中 exec，默认已有 group、材质和毫米制辅助函数。
# 输出米制，正面朝 -Y，Z 向上，底面中心在世界原点；不建相机、地面或灯。

import math

_m_oak = mat('磨豆机 · 蜜色橡木', 'A44E20', .38, .04, .12)
grain(_m_oak, '66260C', 'C26B2E', 4.0, .22, 5, (1.0, 2.4, 14.0), .00012)
_m_oak_dark = mat('磨豆机 · 深木榫键', '54220E', .45, .03, .05)
_m_copper = mat('磨豆机 · 红铜斗身', 'B85B33', .29, .82, .16)
grain(_m_copper, '964323', 'C86C41', 16.0, .14, 3, (1.0, 1.0, 3.0), .00006)
_m_bean_dark = mat('磨豆机 · 深烘油亮咖啡豆', '3B170A', .26, .0, .28)
grain(_m_bean_dark, '1E0903', '4E200D', 8.0, .12, 3, (1.0, 1.0, 1.0), .000035)
_m_bean_mid = mat('磨豆机 · 中深烘咖啡豆', '58260F', .28, .0, .25)
grain(_m_bean_mid, '341406', '703317', 8.0, .12, 3, (1.0, 1.0, 1.0), .000035)
_m_bean_light = mat('磨豆机 · 浅油润咖啡豆', '6E3318', .30, .0, .22)
grain(_m_bean_light, '481D09', '874320', 8.0, .12, 3, (1.0, 1.0, 1.0), .000035)
_m_bean_bed = mat('磨豆机 · 豆堆底层暗烘填料', '2A1006', .62, .0, .02)
grain(_m_bean_bed, '140602', '3E1A0B', 46.0, .55, 5, (1.0, 1.0, 1.0), .00028)


def m_curves(n, m, paths, r, taper=None, res=3, closed=False):
    c = bpy.data.curves.new(n, 'CURVE')
    c.dimensions = '3D'
    c.resolution_u = 5
    c.bevel_depth = r * U
    c.bevel_resolution = res
    c.use_fill_caps = True
    for path in paths:
        sp = c.splines.new('POLY')
        sp.points.add(len(path) - 1)
        sp.use_cyclic_u = closed
        for i, co in enumerate(path):
            sp.points[i].co = (*tuple(V(co) * U), 1.)
            if taper is not None:
                sp.points[i].radius = taper[i]
    return put(bpy.data.objects.new(n, c), n, m)


def m_revolve(n, m, loc, profile, N=64, rot=None, wave=None, b=0):
    prof = [(float(p[0]), float(p[1]), float(p[2]) if len(p) > 2 else 0.0) for p in profile]
    area = sum(prof[i][0] * prof[(i + 1) % len(prof)][1] - prof[(i + 1) % len(prof)][0] * prof[i][1] for i in range(len(prof)))
    if area < 0:
        prof.reverse()
    M = len(prof)
    v = []
    for k in range(N):
        t = 2 * pi * k / N
        cw = cos(wave[2] * t) if wave else 0.0
        for r, z, w in prof:
            rr = r + (wave[1] * w * cw if wave else 0.0)
            zz = z + (wave[0] * w * cw if wave else 0.0)
            v.append((rr * cos(t), rr * sin(t), zz))
    f = []
    for k in range(N):
        kn = (k + 1) % N
        for j in range(M):
            jn = (j + 1) % M
            f.append((k * M + j, kn * M + j, kn * M + jn, k * M + jn))
    return mesh(n, v, f, m, loc, b, True, rot)


def m_pivot(n, loc, circle_r=40, rot=None):
    o = put(bpy.data.objects.new(n, None), n, None, loc, rot)
    o.empty_display_type = 'CIRCLE'
    o.empty_display_size = circle_r * U
    o.show_in_front = True
    return o


def m_attach(objs, p):
    bpy.context.view_layer.update()
    for o in objs:
        if o is p:
            continue
        mw = o.matrix_world.copy()
        o.parent = p
        o.matrix_parent_inverse = p.matrix_world.inverted()
        o.matrix_world = mw


def m_limit_local_y(o, y_min_mm, y_max_mm):
    o.lock_location = (True, False, True)
    o.lock_rotation = (True, True, True)
    o.lock_scale = (True, True, True)
    c = o.constraints.new('LIMIT_LOCATION')
    c.name = '抽屉行程'
    c.owner_space = 'LOCAL'
    c.use_transform_limit = True
    c.use_min_x = c.use_min_y = c.use_min_z = True
    c.use_max_x = c.use_max_y = c.use_max_z = True
    c.min_x = c.max_x = o.location.x
    c.min_z = c.max_z = o.location.z
    c.min_y = y_min_mm * U
    c.max_y = y_max_mm * U


def m_bean(n, loc, rot, phase, mat_use):
    rx, ry, rz = 11.4, 7.7, 5.8
    N, L = 20, 13
    v = [(0, 0, -rz)]
    for j in range(1, L):
        phi = pi * (j / L - .5)
        cp = cos(phi)
        for i in range(N):
            t = 2 * pi * i / N + phase
            x = rx * cos(t) * cp
            y = ry * sin(t) * cp * (1.0 - .06 * cos(t))
            z = rz * sin(phi)
            if z > 0:
                z -= 2.25 * exp(-((y / 1.55) ** 2)) * (sin(phi) ** .6)
            v.append((x, y, z))
    v.append((0, 0, rz - .15))
    nf = len(v) - 1
    f = []
    for i in range(N):
        f.append((0, 1 + (i + 1) % N, 1 + i))
        f.append((nf, nf - N + i, nf - N + (i + 1) % N))
    for j in range(L - 2):
        for i in range(N):
            p = 1 + j * N + i
            q = 1 + j * N + (i + 1) % N
            f.append((p, q, q + N, p + N))
    return mesh(n, v, f, mat_use, loc, 0, True, rot)


def m_shell_pull(y_wall):
    loc = V((0, y_wall, 76))
    v = []
    f = []
    n = 72
    for j in range(13):
        t = j / 12
        ang = t * pi * .49
        for k in range(n + 1):
            u = k / n * pi
            rib = 1 + .04 * sin(9 * u + pi / 2) ** 2
            v.append((32 * cos(u) * cos(ang) * rib, -15.5 * sin(u) * cos(ang) * rib, 25 * sin(ang)))
    for j in range(12):
        for k in range(n):
            a = j * (n + 1) + k
            f.append((a, a + n + 1, a + n + 2, a + 1))
    ob = mesh('抽屉贝形拉手 · 铜壳', v, f, rim, loc, 0, True)
    ob.modifiers.new('铸铜厚度', 'SOLIDIFY').thickness = .0013
    ribs = []
    for i in range(10):
        u = i * pi / 9
        ribs.append([loc + V((32.7 * cos(u) * cos(t), -16.2 * sin(u) * cos(t), 25 * sin(t))) for t in [q * pi * .475 / 18 for q in range(19)]])
    m_curves('抽屉贝形拉手 · 放射筋', gold, ribs, .85, None, 2)
    tube('抽屉贝形拉手 · 下唇', gold, [loc + V((32.8 * cos(pi * k / 36), -16.4 * sin(pi * k / 36), 0)) for k in range(37)], 1.35)
    for sx in (-1, 1):
        disc('抽屉贝形拉手 · 耳座', ox, (sx * 33, y_wall - .5, 76), 4.8, 2.8, .7, 'Y', 28)
        oval('抽屉贝形拉手 · 耳钉', gold, (sx * 33, y_wall - 2.6, 76), (3.3, 2.2, 3.3), N=20, L=10)


def m_leaf(cx, cz, angle, length, width, mat_use, y_face):
    a = radians(angle)
    ax, az = cos(a), sin(a)
    nx, nz = -az, ax
    bow = 2.6
    left = []
    right = []
    steps = 28
    for i in range(steps + 1):
        t = i / steps
        edge = sin(pi * t) ** .72 * (1 + .11 * cos(2 * pi * 6 * t))
        w = width * max(0.0, edge)
        u = length * t
        bend = bow * sin(pi * t)
        left.append((cx + ax * u + nx * (w + bend * .4), cz + az * u + nz * (w + bend * .4)))
        if 0 < i < steps:
            right.append((cx + ax * u + nx * (-w + bend * .4), cz + az * u + nz * (-w + bend * .4)))
    poly = left + list(reversed(right))
    y_back = -109.0
    depth = y_back - y_face
    extrude('咖啡浮雕 · 金叶', mat_use, poly, depth, (0, (y_face + y_back) * .5, 0), 'Y', .28)
    veins = []
    spine = []
    for k in range(15):
        t = .03 + .94 * k / 14
        u = length * t
        bend = bow * sin(pi * t)
        spine.append((cx + ax * u + nx * bend * .4, y_face - .26, cz + az * u + nz * bend * .4))
    veins.append(spine)
    for j in range(1, 6):
        t0 = j / 6.6
        for sgn in (-1, 1):
            pts = []
            for q in range(5):
                s = q / 4
                t = min(.97, t0 + .09 * s)
                u = length * t
                w = width * sin(pi * t) ** .72 * .84 * s * sgn
                bend = bow * sin(pi * t)
                px = cx + ax * u + nx * (w + bend * .4)
                pz = cz + az * u + nz * (w + bend * .4)
                pts.append((px, y_face - .26, pz))
            veins.append(pts)
    m_curves('咖啡浮雕 · 叶脉', vein, veins, .38, None, 1)


group = newcoll('01 木座与底抽屉')
for sx in (-1, 1):
    for sy in (-1, 1):
        x, y = sx * 98, sy * 84
        block('橡木弯脚 · 下座', _m_oak, (x, y, 4.5), (42, 40, 9), 5, 1.6)
        block('橡木弯脚 · 上肩', _m_oak, (x, y, 14), (50, 48, 12), 6, 2.2)
        block('弯脚铜底线', ox, (x, y, 9.4), (43, 41, 1.4), 5, .45)

block('底座下托板', _m_oak, (0, 0, 23), (246, 218, 6), 7, 1.8)
block('底座腰线', wood2, (0, 0, 28.5), (241, 213, 5), 6, 1.4)
for sy in (-1, 1):
    box('木柜前后板', _m_oak, (0, sy * 101, 77), (240, 10, 92), 1.2)
for sx in (-1, 1):
    box('木柜左右侧板', _m_oak, (sx * 115, 0, 77), (10, 192, 92), 1.2)
box('木柜底板', wood, (0, 0, 33), (220, 192, 4), .8)

for sx in (-1, 1):
    for k in range(3):
        box('正面深木榫键', _m_oak_dark, (sx * 104, -105.6, 45 + k * 27), (13, 1.6, 14), .3)
    for sy in (-1, 1):
        for k in range(3):
            box('侧面深木榫键', _m_oak_dark, (sx * 119.6, sy * 88, 45 + k * 27), (1.6, 13, 14), .3)

block('台面上挑檐 · 下沿', wood2, (0, 0, 126.5), (248, 220, 5), 8, 1.5)
block('台面上挑檐 · 圆唇', _m_oak, (0, 0, 133.5), (256, 228, 11), 10, 3.0)
block('台面上挑檐 · 顶板', _m_oak, (0, 0, 144.5), (248, 220, 11), 8, 2.4)
block('挑檐嵌铜线', ox, (0, 0, 129.4), (250.5, 222.5, 1.6), 8, .5)

guard_poly = [(0, 0), (24, 0), (24, 8), (19, 16), (10, 23), (0, 23)]
for sx in (-1, 1):
    for sy in (-1, 1):
        extrude('柜顶护角铜片 · 前后', rim, [(sx * (120 - u), 123 - v) for u, v in guard_poly], 1.8, (0, sy * 105.6, 0), 'Y', .55)
        extrude('柜顶护角铜片 · 侧面', rim, [(sy * (105 - u), 123 - v) for u, v in guard_poly], 1.8, (sx * 120.6, 0, 0), 'X', .55)
        oval('柜顶护角铆钉 · 前后', gold, (sx * 110, sy * 107.1, 115.5), (2.7, 1.6, 2.7), N=16, L=8)
        oval('柜顶护角铆钉 · 侧面', gold, (sx * 122.1, sy * 95, 115.5), (1.6, 2.7, 2.7), N=16, L=8)

outline('底抽屉闭合缝', drk, (0, -105.9, 77), (165, 71), 4.5, .95)
drawer_parts = []
drawer_parts.append(block('底抽屉面板', wood2, (0, -108.2, 77), (162, 68, 6.5), 4, 1.5, 'Y'))
drawer_parts.append(block('底抽屉内框', _m_oak, (0, -111.3, 77), (154, 60, 1.6), 3, .6, 'Y'))
drawer_parts.append(box('底抽屉盒底板', wood, (0, -28, 46), (148, 150, 4), .6))
for sx in (-1, 1):
    drawer_parts.append(box('底抽屉盒侧板', wood, (sx * 72, -28, 70), (4, 150, 48), .8))
drawer_parts.append(box('底抽屉盒背板', wood, (0, 45, 70), (148, 4, 48), .8))

pull_coll = newcoll('01b 底抽屉独立拉手')
old_group = group
group = pull_coll
m_shell_pull(-112.0)
drawer_parts.extend(list(pull_coll.objects))
group = old_group

group = newcoll('02 绿铁机身与前板雕饰')
for sx in (-1, 1):
    block('机身铸铁底脚', green, (sx * 68, -36, 157), (44, 96, 16), 6, 2.2)
    block('底脚铜垫片', rim, (sx * 68, -76, 150.8), (40, 22, 3.6), 4, 1.0)

body_prof = [(-86, 150), (86, 150), (86, 232), (82, 256), (68, 276), (44, 290), (18, 295), (-18, 295), (-44, 290), (-68, 276), (-82, 256), (-86, 232)]
extrude('机身圆拱后壳', gshade, body_prof, 172, (0, -4, 0), 'Y', 3.2)
block('背部检修盖', green, (0, 83.2, 214), (126, 96, 5), 12, 1.6, 'Y')
outline('背部检修盖接缝', drk, (0, 85.8, 214), (118, 88), 10, 1.0)
tube('背部铸缝立线', ox, [(0, 82.4, 268), (0, 82.4, 291)], 1.2)
for sx in (-1, 1):
    for zz in (180, 248):
        disc('背盖螺丝', rim, (sx * 53, 86.2, zz), 3.6, 2.2, .6, 'Y', 24)

disc('右侧主轴承座', green, (90, -2, 262), 32, 12, 1.8, 'X', 64)
disc('右侧轴承铜环', ox, (99, -2, 262), 28, 8, 1.4, 'X', 64)
disc('右侧轴承套', rim, (105, -2, 262), 20, 8, 1.2, 'X', 64)
disc('左侧轴承端盖', green, (-89, -2, 262), 30, 10, 1.8, 'X', 64)
disc('左侧端盖铜心', rim, (-94.5, -2, 262), 14, 3, .8, 'X', 48)

Y_PLATE = -100.0
shoulder_r = tread(bez([(84, 216), (85, 236), (93, 240), (88, 254)], 10))
arch_r = tread(bez([(88, 254), (86, 288), (48, 301), (0, 302)], 18))[1:]
plate_poly = [(-84, 149.5), (84, 149.5)] + shoulder_r + arch_r + [(-x, z) for x, z in reversed(arch_r[:-1])] + [(-x, z) for x, z in reversed(shoulder_r[:-1])]
extrude('正面拱形铸铁面板', green, plate_poly, 21, (0, Y_PLATE, 0), 'Y', 2.4)
tube('前板外沿黄铜包线', rim, [(x * .975, -110.4, 151 + (z - 149.5) * .975) for x, z in plate_poly[1:-1]], 1.75, False)
tube('前板内沿金线', gold, [(x * .925, -110.35, 156 + (z - 149.5) * .918) for x, z in plate_poly[1:-1]], .85, False)

for sx in (-1, 1):
    for zz, xx in ((244, 79), (164, 70)):
        disc('面板开槽铜螺丝', rim, (sx * xx, -111.2, zz), 6.4, 3.6, 1.1, 'Y', 36)
        box('螺丝一字槽', drk, (sx * xx, -113.05, zz), (8.6, .5, 1.45), .2, (0, radians(28 * sx + (15 if zz < 200 else -12)), 0))

DIAL_Z = 234
m_revolve('调节钮外铜圈', rim, (0, -111.5, DIAL_Z), [(23.2, -2.6), (30.4, -2.6), (32.2, -1.2), (32.2, 1.2), (30.4, 2.6), (24.6, 2.6), (23.2, 1.4)], 72, (pi / 2, 0, 0))
disc('调节钮刻度底盘', drk, (0, -110.8, DIAL_Z), 23.6, 2.4, .5, 'Y', 64)
disc('调节钮滚花鼓身', ox, (0, -121.5, DIAL_Z), 22.6, 19, 1.4, 'Y', 72)

knurl_a = []
knurl_b = []
for i in range(30):
    t0 = 2 * pi * i / 30
    pa = []
    pb = []
    for k in range(17):
        s = -8.5 + 17 * k / 16
        yy = -121.5 + s
        ta = t0 + s * .19
        tb = t0 - s * .19
        pa.append((22.65 * cos(ta), yy, DIAL_Z + 22.65 * sin(ta)))
        pb.append((22.65 * cos(tb), yy, DIAL_Z + 22.65 * sin(tb)))
    knurl_a.append(pa)
    knurl_b.append(pb)
m_curves('调节钮菱形滚花 · 左纹', rim, knurl_a, .62, None, 2)
m_curves('调节钮菱形滚花 · 右纹', rim, knurl_b, .62, None, 2)
disc('调节钮拉丝铜面', gold, (0, -132.4, DIAL_Z), 20.8, 3.6, 1.3, 'Y', 72)
ring('调节钮端面细圈', rim, (0, -134.25, DIAL_Z), 17.6, .48, 'Y', 72)

for i in range(11):
    ang = radians(26 + i * 12.8)
    rm = 43.2 if i in (0, 5, 10) else 41.8
    ln = 10.5 if i == 5 else (9.2 if i in (0, 10) else 7.6)
    box('调节刻度金线', gold, (rm * cos(ang), -110.5, DIAL_Z + rm * sin(ang)), (2.1, 1.3, ln), .35, (0, pi / 2 - ang, 0))
extrude('调节指针三角', gold, [(-4.6, 281), (4.6, 281), (0, 291)], 2.2, (0, -111.0, 0), 'Y', .45)

stem_paths = [
    [(-28, -110.9, 160), (-14, -111.4, 166), (0, -111.5, 169), (14, -111.4, 166), (28, -110.9, 160)],
    [(0, -111.2, 169), (-10, -111.4, 174), (-20, -111.0, 179)],
    [(0, -111.2, 169), (10, -111.4, 174), (20, -111.0, 179)],
]
m_curves('咖啡浮雕 · 枝干', ox, stem_paths, 1.35, None, 2)
for s in (-1, 1):
    m_leaf(s * 14, 175, 168 if s < 0 else 12, 43, 7.8, rim, -111.7)
    m_leaf(s * 11, 170, -164 if s < 0 else -16, 38, 7.0, gold, -112.4)
    m_leaf(s * 25, 178, 148 if s < 0 else 32, 20, 5.4, gold, -113.1)
for bx, bz in ((-8.5, 176), (8.5, 176), (-5.5, 165.5), (5.5, 165.5)):
    oval('咖啡浮雕 · 咖啡豆果', chest, (bx, -113.4, bz), (5.9, 3.6, 6.1), N=24, L=14)

lathe('机身顶颈', green, (0, -4, 282), [(55, 0), (56, 8), (53, 26), (51, 30)], 64)
m_revolve('豆斗颈铜箍', rim, (0, -4, 315), [(51, -10), (60.5, -10), (62, -8), (62, 8), (60.5, 10), (51, 10)], 72)
for k in range(6):
    ang = -pi / 2 + k * pi / 3
    disc('铜箍六角螺栓', gold, (62.4 * cos(ang), -4 + 62.4 * sin(ang), 315), 5.4, 4.6, .7, 'Z', 6, (pi / 2, 0, ang + pi / 2))

group = newcoll('03 红铜花口豆斗与咖啡豆')
LOBES = 10
WAVE = (-5.5, -1.6, LOBES)


def m_hop_r(s):
    return 58.0 + 64.0 * (s ** 1.28)


def m_hop_z(s):
    return 322.0 + 119.0 * s


def m_hop_w(s):
    return max(0.0, min(1.0, (s - .78) / .22)) ** 1.6


s_outer = [i / 12 for i in range(13)]
hop_prof = [(m_hop_r(s), m_hop_z(s), m_hop_w(s)) for s in s_outer]
hop_prof += [(m_hop_r(1.0) - 4.2, m_hop_z(1.0), 1.0), (m_hop_r(1.0) - 4.2, m_hop_z(1.0) - 1.2, 1.0)]
hop_prof += [(m_hop_r(s) - 4.2, m_hop_z(s), m_hop_w(s)) for s in reversed(s_outer[:-1])]
m_revolve('红铜花口豆斗 · 厚壁敞口', _m_copper, (0, -4, 0), hop_prof, 120, None, WAVE)
disc('豆斗内底板', _m_copper, (0, -4, 323), 55.5, 3.0, .6, 'Z', 48)

s_band = [.875, .91, .95, 1.0, 1.018]
band_prof = [(m_hop_r(s) - .35, m_hop_z(s), m_hop_w(s)) for s in s_band]
band_prof.append((m_hop_r(1.0) + 3.3, m_hop_z(1.018), 1.0))
band_prof += [(m_hop_r(s) + 3.3, m_hop_z(s), m_hop_w(s)) for s in reversed(s_band[:-1])]
m_revolve('豆斗花口铜包边', rim, (0, -4, 0), band_prof, 120, None, WAVE)

s_riv = .935
for k in range(LOBES):
    t = 2 * pi * k / LOBES
    cw = cos(LOBES * t)
    rr = m_hop_r(s_riv) + 3.3 + WAVE[1] * m_hop_w(s_riv) * cw + .4
    zz = m_hop_z(s_riv) + WAVE[0] * m_hop_w(s_riv) * cw
    oval('豆斗包边圆铆钉', gold, (rr * cos(t), -4 + rr * sin(t), zz), (2.2, 3.3, 3.3), (0, 0, t), N=18, L=10)

rng = random.Random(4217)
bean_coll = newcoll('03b 咖啡豆粒')
old_g = group
group = bean_coll
BEAN_Z_LIFT = 2.5315
GOLDEN_ANG = pi * (3.0 - sqrt(5.0))
bean_mats = (_m_bean_dark, _m_bean_mid, _m_bean_light)


def m_bean_pick(weights):
    u_pick = rng.random()
    return bean_mats[0] if u_pick < weights[0] else (bean_mats[1] if u_pick < weights[0] + weights[1] else bean_mats[2])


def m_wall_rj(rj, z_nom):
    s_in = min(1.0, max(0.0, (z_nom - 322.0) / 119.0))
    r_in_wall = m_hop_r(s_in) - 4.2 - abs(WAVE[1]) * m_hop_w(s_in)
    return min(rj, r_in_wall - 12.6)


# 下层豆床先在斗口内均匀铺开
low_xy = []
for j in range(60):
    best_c = None
    best_score = -1.0
    for cand in range(24):
        ang = rng.uniform(0, 2 * pi)
        rr = 95.0 * sqrt(rng.random())
        cx, cy = rr * cos(ang), rr * sin(ang)
        sep = min((math.hypot(cx - px, cy - py) for px, py in low_xy), default=99.0)
        if sep > best_score:
            best_score = sep
            best_c = (cx, cy)
    low_xy.append(best_c)

low_beans = []
for px, py in low_xy:
    rr = math.hypot(px, py)
    z_nom = 433.0 + 9.0 * (1 - (rr / 102.0) ** 2) + rng.uniform(-1.0, 1.0)
    rj = m_wall_rj(rr, z_nom)
    scale = rj / rr if rr > 1e-6 else 1.0
    bx, by = px * scale, py * scale
    bz = z_nom + BEAN_Z_LIFT
    m_bean('咖啡豆 · 下层承托 %02d' % len(low_beans), (bx, by - 4.0, bz), (rng.uniform(-.28, .28), rng.uniform(-.28, .28), rng.uniform(0, 2 * pi)), rng.uniform(0, 1.2), m_bean_pick((.52, .36, .12)))
    low_beans.append((bx, by - 4.0, z_nom))

# 上层豆粒优先落入下层豆间低洼，形成饱满有层次的豆堆冠面
up_xy = []
for j in range(56):
    best_c = None
    best_score = -1.0
    for cand in range(30):
        ang = rng.uniform(0, 2 * pi)
        rr = 101.0 * sqrt(rng.random())
        cx, cy = rr * cos(ang), rr * sin(ang)
        d_low = min((math.hypot(cx - px, cy - py) for px, py in low_xy), default=99.0)
        d_up = min((math.hypot(cx - px, cy - py) for px, py in up_xy), default=99.0)
        score = min(d_low * 1.05, d_up * 1.35)
        if score > best_score:
            best_score = score
            best_c = (cx, cy)
    up_xy.append(best_c)

for j, (px, py) in enumerate(up_xy):
    rr = math.hypot(px, py)
    near_z = [zb for (lx, ly, zb) in low_beans if math.hypot(px - lx, py - (ly + 4.0)) < 26.0]
    support_z = max(near_z) if near_z else 436.0
    dome_target = 438.0 + 13.5 * (1 - (min(rr, 108.0) / 108.0) ** 2)
    z_nom = max(dome_target, support_z + 7.6) + rng.uniform(-.9, .9)
    rj = m_wall_rj(rr, z_nom)
    scale = rj / rr if rr > 1e-6 else 1.0
    bx, by = px * scale, py * scale
    bz = z_nom + BEAN_Z_LIFT
    m_bean('咖啡豆 · 上层豆冠 %02d' % j, (bx, by - 4.0, bz), (rng.uniform(-.32, .32), rng.uniform(-.32, .32), rng.uniform(0, 2 * pi)), rng.uniform(0, 1.2), m_bean_pick((.36, .41, .23)))

# 豆缝下方的暗烘豆床填料，外缘贴合波浪铜斗内壁，不露大片亮铜底
bv = [(0.0, 0.0, 431.0 + 8.0 + BEAN_Z_LIFT)]
bf = []
BN_RINGS, BN_SEG = 10, 72
for ir in range(1, BN_RINGS + 1):
    frac = ir / BN_RINGS
    for k in range(BN_SEG):
        t = 2 * pi * k / BN_SEG
        lo, hi = .0, 1.0
        for _ in range(14):
            mid = (lo + hi) * .5
            if m_hop_z(mid) < 436.0 + BEAN_Z_LIFT:
                lo = mid
            else:
                hi = mid
        s_w = (lo + hi) * .5
        r_wall = m_hop_r(s_w) - 4.4 + WAVE[1] * m_hop_w(s_w) * cos(LOBES * t)
        r_b = r_wall * frac * .985
        ripple = .75 * sin(5 * t + ir * 1.7) * cos(3 * t - ir * 1.1) + .45 * cos(11 * t + ir * 2.3)
        zz = 431.0 + 8.0 * (1 - (frac * .95) ** 2) + ripple * (1 - frac * .4) + BEAN_Z_LIFT
        bv.append((r_b * cos(t), r_b * sin(t), zz))
for k in range(BN_SEG):
    bf.append((0, 1 + k, 1 + (k + 1) % BN_SEG))
for ir in range(BN_RINGS - 1):
    r0 = 1 + ir * BN_SEG
    r1 = r0 + BN_SEG
    for k in range(BN_SEG):
        kn = (k + 1) % BN_SEG
        bf.append((r0 + k, r1 + k, r1 + kn, r0 + kn))
bm = mesh('咖啡豆堆暗色垫底', bv, bf, _m_bean_bed, (0, -4, 0), 0, True)
group = old_g

group = newcoll('04 镂空飞轮与摇柄')
WX, WY, WZ = 124.0, -2.0, 262.0
wheel_coll = newcoll('04b 飞轮与摇柄整体从动件')
old_g = group
group = wheel_coll
m_revolve('飞轮外圈黄铜轮缘', rim, (WX, WY, WZ), [(99.0, -5.6), (100.4, -7.5), (105.4, -7.5), (107.0, -5.8), (107.0, 5.8), (105.4, 7.5), (100.4, 7.5), (99.0, 5.6)], 120, (0, pi / 2, 0))
m_revolve('飞轮酒红内轮圈', red, (WX, WY, WZ), [(90.0, -4.6), (91.0, -5.6), (99.6, -5.6), (100.0, 5.6), (91.0, 5.6), (90.0, 4.6)], 120, (0, pi / 2, 0))


def m_spoke_curve(k, count=18):
    a0 = pi / 2 + k * 2 * pi / 5
    p0 = (15.0 * cos(a0), 15.0 * sin(a0))
    p1 = (53.0 * cos(a0 - .34), 53.0 * sin(a0 - .34))
    p2 = (94.0 * cos(a0 - .70), 94.0 * sin(a0 - .70))
    pts = []
    for i in range(count + 1):
        t = i / count
        u = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t ** 2 * p2[0]
        v = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t ** 2 * p2[1]
        pts.append((u, v))
    return pts


for k in range(5):
    pts = m_spoke_curve(k)
    left = []
    right = []
    for i, (u, v) in enumerate(pts):
        t = i / (len(pts) - 1)
        p_prev = pts[max(0, i - 1)]
        p_next = pts[min(len(pts) - 1, i + 1)]
        dx, dz = p_next[0] - p_prev[0], p_next[1] - p_prev[1]
        dl = math.hypot(dx, dz) or 1.0
        nx, nz = -dz / dl, dx / dl
        hw = 10.2 - 4.4 * t
        left.append((u + nx * hw, v + nz * hw))
        right.append((u - nx * hw, v - nz * hw))
    extrude('飞轮弧形辐条 · %d' % (k + 1), red, left + list(reversed(right)), 10.0, (WX, WY, WZ), 'X', 1.45)

disc('飞轮黄铜轮毂', rim, (WX, WY, WZ), 21.5, 25, 2.0, 'X', 64)
m_revolve('飞轮轮毂外凸环', gold, (WX + 13.5, WY, WZ), [(13.5, -2.5), (18.5, -2.5), (19.5, 0), (18.5, 2.5), (13.5, 2.5)], 64, (0, pi / 2, 0))
lathe('飞轮中心轴帽', rim, (WX + 12, WY, WZ), [(14.5, 0), (14.5, 4), (11.5, 8), (6.5, 11), (2.5, 12)], 48, (0, pi / 2, 0))
disc('飞轮贯通轮轴', ox, (WX - 22, WY, WZ), 11.8, 44, 1.0, 'X', 48)

sp_handle = m_spoke_curve(2)
hp = sp_handle[int(round(.64 * (len(sp_handle) - 1)))]
HY, HZ = WY + hp[0], WZ + hp[1]
disc('摇柄辐条铜座', rim, (WX + 4.5, HY, HZ), 13.5, 11, 1.4, 'X', 48)
disc('摇柄心轴销', ox, (WX + 16, HY, HZ), 6.8, 20, .8, 'X', 36)
m_revolve('摇柄黄铜箍套', rim, (WX + 33, HY, HZ), [(10.2, -6), (13.2, -6), (13.8, -4), (13.8, 4), (13.2, 6), (10.2, 6)], 48, (0, pi / 2, 0))
lathe('摇柄胡桃木握把', wood, (WX + 36, HY, HZ), [(11.5, 0), (12.8, 3), (14.4, 10), (18.6, 24), (20.8, 38), (19.6, 52), (15.6, 64), (12.6, 70), (12.2, 73)], 56, (0, pi / 2, 0))
lathe('摇柄木柄铜顶盖', rim, (WX + 106, HY, HZ), [(12.4, 0), (12.6, 2.5), (10.4, 5.5), (6.8, 8), (3.5, 9)], 48, (0, pi / 2, 0))
oval('摇柄顶端圆钮', gold, (WX + 115.2, HY, HZ), (2.2, 4.2, 4.2), N=20, L=12)
wheel_parts = list(wheel_coll.objects)
group = old_g

ctrl_coll = newcoll('00 可动件 · 磨豆机')
old_g = group
group = ctrl_coll
wheel_ctrl = m_pivot('飞轮与摇柄枢轴 · 绕 X 旋转', (WX, WY, WZ), 112)
wheel_ctrl.lock_location = (True, True, True)
wheel_ctrl.lock_rotation = (False, True, True)
wheel_ctrl.lock_scale = (True, True, True)
wheel_ctrl['axis'] = 'X'
wheel_ctrl['note'] = '飞轮与木柄摇把整组绕本地 X 轴旋转，轮轴伸入机身轴承座。'
m_attach(wheel_parts, wheel_ctrl)

drawer_ctrl = m_pivot('底抽屉滑轨 · 沿 -Y 拉开', (0, -108, 77), 28)
y_closed = drawer_ctrl.location.y / U
m_limit_local_y(drawer_ctrl, y_closed - 85.0, y_closed)
drawer_ctrl['travel_max_mm'] = 85.0
m_attach(drawer_parts, drawer_ctrl)
group = old_g
