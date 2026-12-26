# 月夜手提唱机 · 可编辑 Blender 道具母版
# 在 master080.py 前 181 行的全局命名空间中 exec，默认已有 group、材质和毫米制辅助函数。
# 输出米制，正面朝 -Y，Z 向上，底面中心在世界原点；不建相机、地面或灯。

import math

_p_leather = mat('唱机 · 酒红荔枝皮', '8B1E29', .37, .02, .28)
grain(_p_leather, '69111C', '9E2834', 155.0, .26, 3, (1.0, 1.0, 1.0), .000045)
_p_thread = mat('唱机 · 米白缝线', 'ECD9B4', .54, .0, .04)
_p_velvet = mat('唱机 · 墨绿天鹅绒', '135047', .82, .0, .0)
grain(_p_velvet, '0B3832', '1B5E52', 90.0, .12, 2, (1.0, 1.0, 1.0), .00003)
_vp = _p_velvet.node_tree.nodes.get('Principled BSDF')
if _vp is not None and 'Sheen Weight' in _vp.inputs:
    _vp.inputs['Sheen Weight'].default_value = .45
_p_deckwood = mat('唱机 · 蜂蜜木顶盘', 'B97B42', .35, .0, .2)
grain(_p_deckwood, '8B5224', 'CF9458', 5.0, .17, 4, (1.2, 14.0, 2.0), .00008)
_p_vinyl = mat('唱机 · 黑胶唱片', '111316', .23, .05, .36)
_p_label = mat('唱机 · 酒红唱片标', 'A61E2B', .42, .0, .14)
_p_rubber = mat('唱机 · 黑胶脚垫', '1D1B1C', .62, .0, .0)
_p_sprig = mat('唱机 · 松枝金绿绣线', '9AA468', .58, .08, .0)

Z_CREST = 142.8
PUFF_H = 3.2


def p_curves(n, m, paths, r, taper=None, res=2, closed=False):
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


def p_revolve(n, m, loc, profile, N=64, rot=None, b=0):
    prof = [(float(p[0]), float(p[1])) for p in profile]
    area = sum(prof[i][0] * prof[(i + 1) % len(prof)][1] - prof[(i + 1) % len(prof)][0] * prof[i][1] for i in range(len(prof)))
    if area < 0:
        prof.reverse()
    M = len(prof)
    v = []
    for k in range(N):
        t = 2 * pi * k / N
        for r, z in prof:
            v.append((r * cos(t), r * sin(t), z))
    f = []
    for k in range(N):
        kn = (k + 1) % N
        for j in range(M):
            jn = (j + 1) % M
            f.append((k * M + j, kn * M + j, kn * M + jn, k * M + jn))
    return mesh(n, v, f, m, loc, b, True, rot)


def p_shell(n, m, w, d, r, thick, z0, z1, cx=0.0, cy=0.0, b=1.0):
    po = roundrect(w, d, r, 6)
    pi_pts = roundrect(w - 2 * thick, d - 2 * thick, max(1.5, r - thick), 6)
    N = len(po)
    v = []
    for z, loop in ((z0, po), (z1, po), (z0, pi_pts), (z1, pi_pts)):
        for x, y in loop:
            v.append((x, y, z))
    f = []
    for k in range(N):
        kn = (k + 1) % N
        f.append((k, kn, N + kn, N + k))
        f.append((2 * N + k, 3 * N + k, 3 * N + kn, 2 * N + kn))
        f.append((N + k, N + kn, 3 * N + kn, 3 * N + k))
        f.append((k, 2 * N + k, 2 * N + kn, kn))
    return mesh(n, v, f, m, (cx, cy, 0), b, True)


def p_pivot(n, loc, circle_r=40):
    o = put(bpy.data.objects.new(n, None), n, None, loc, None)
    o.empty_display_type = 'CIRCLE'
    o.empty_display_size = circle_r * U
    o.show_in_front = True
    return o


def p_attach(objs, p):
    bpy.context.view_layer.update()
    for o in objs:
        if o is p:
            continue
        mw = o.matrix_world.copy()
        o.parent = p
        o.matrix_parent_inverse = p.matrix_world.inverted()
        o.matrix_world = mw


def p_dash_segments(pts, dash, gap, closed):
    vv = [V(p) for p in pts]
    if closed:
        vv = vv + [vv[0]]
    seg = []
    total = 0.0
    for i in range(len(vv) - 1):
        L = (vv[i + 1] - vv[i]).length
        seg.append((total, total + L, vv[i], vv[i + 1]))
        total += L

    def at(s):
        s = min(max(s, 0.0), total)
        for a, b, p0, p1 in seg:
            if s <= b or (a, b) == seg[-1][:2]:
                t = 0.0 if b == a else (s - a) / (b - a)
                return p0.lerp(p1, max(0.0, min(1.0, t)))
        return vv[-1]

    out = []
    step = dash + gap
    count = max(1, int(total / step))
    s0 = 0.0
    while s0 < total - .5:
        s1 = min(total, s0 + dash)
        if closed and s1 > total:
            out.append([at(s0), vv[0]])
            out.append([vv[0], at(s1 - total)])
        else:
            out.append([at(s0), at(s1)])
        s0 += step
    return out


def p_stitch(n, paths, dash=4.2, gap=3.1, r=.62, closed=True):
    dashes = []
    for p in paths:
        dashes.extend(p_dash_segments(p, dash, gap, closed))
    return p_curves(n, _p_thread, dashes, r, None, 2)


def p_rr3d(w, d, r, z):
    return [(x, y, z) for x, y in roundrect(w, d, r, 8)]


def p_arc_band(n, m, cx, cy, r_in, r_out, sx, sy, z0, z1, N=14):
    v = []
    for r, z in ((r_out, z0), (r_out, z1), (r_in, z0), (r_in, z1)):
        for k in range(N + 1):
            a = pi * .5 * k / N
            v.append((cx + r * sx * cos(a), cy + r * sy * sin(a), z))
    M = N + 1
    f = []
    for k in range(N):
        f.append((k, k + 1, M + k + 1, M + k))
        f.append((2 * M + k, 3 * M + k, 3 * M + k + 1, 2 * M + k + 1))
        f.append((M + k, M + k + 1, 3 * M + k + 1, 3 * M + k))
        f.append((k, 2 * M + k, 2 * M + k + 1, k + 1))
    f.append((0, M, 3 * M, 2 * M))
    f.append((N, 2 * M + N, 3 * M + N, M + N))
    return mesh(n, v, f, m, (0, 0, 0), .55, True)


def p_band(n, m, path, width, thick, b=1.0):
    ch = min(thick * .25, width * .12)
    hw, ht = width / 2, thick / 2
    cs = [(-ht + ch, -hw), (ht - ch, -hw), (ht, -hw + ch), (ht, hw - ch), (ht - ch, hw), (-ht + ch, hw), (-ht, hw - ch), (-ht, -hw + ch)]
    v = []
    M = len(cs)
    for i, p in enumerate(path):
        P = V(p)
        p0 = V(path[max(0, i - 1)])
        p1 = V(path[min(len(path) - 1, i + 1)])
        t = p1 - p0
        Nh = V((t.y, -t.x, 0))
        Nh = Nh.normalized() if Nh.length > 1e-6 else V((0, -1, 0))
        for sn, sz in cs:
            v.append(P + Nh * sn + V((0, 0, sz)))
    f = []
    for j in range(len(path) - 1):
        for k in range(M):
            kn = (k + 1) % M
            f.append((j * M + k, j * M + kn, (j + 1) * M + kn, (j + 1) * M + k))
    f.append(tuple(reversed(range(M))))
    f.append(tuple(range((len(path) - 1) * M, len(path) * M)))
    return mesh(n, v, f, m, (0, 0, 0), b, False)


def p_lattice_paths(w, h, spacing, angle):
    a = radians(angle)
    dx, dy = cos(a), sin(a)
    nx, ny = -dy, dx
    dmax = abs(nx * w * .5) + abs(ny * h * .5)
    paths = []
    k = -int(dmax / spacing) - 1
    while k <= int(dmax / spacing) + 1:
        dd = k * spacing
        smin, smax = -1e9, 1e9
        for coord, vel, lim in ((dd * nx, dx, w * .5), (dd * ny, dy, h * .5)):
            if abs(vel) < 1e-8:
                continue
            t1 = (-lim - coord) / vel
            t2 = (lim - coord) / vel
            smin = max(smin, min(t1, t2))
            smax = min(smax, max(t1, t2))
        if smax - smin > 4.0:
            paths.append([(dd * nx + smin * dx, dd * ny + smin * dy), (dd * nx + smax * dx, dd * ny + smax * dy)])
        k += 1
    return paths


def p_emb_poly(n, m, mx, my, uv, proud_mm, b=.45):
    poly = [(u, -v) for u, v in uv]
    depth = proud_mm + 2.8
    z_front = Z_CREST - proud_mm
    return extrude(n, m, poly, depth, (mx, my, z_front + depth * .5), 'Z', b)


def p_star_uv(cx, cy, long_r, short_r, points=4, diag_ratio=.56):
    uv = []
    total = points * 2
    for k in range(total):
        ang = pi * .5 + k * pi / points
        if points == 8:
            rr = short_r if k % 2 == 1 else (long_r if (k // 2) % 2 == 0 else long_r * diag_ratio)
        else:
            rr = long_r if k % 2 == 0 else short_r
        uv.append((cx + rr * cos(ang), cy + rr * sin(ang)))
    return uv


def p_crescent_uv(r0, r1, ox, oy, n0=48, n1=40):
    d = math.hypot(ox, oy)
    a = (r0 * r0 - r1 * r1 + d * d) / (2 * d)
    h = math.sqrt(max(0.0, r0 * r0 - a * a))
    ux, uy = ox / d, oy / d
    px, py = a * ux, a * uy
    i1 = (px - h * uy, py + h * ux)
    i2 = (px + h * uy, py - h * ux)
    a1, a2 = atan2(i1[1], i1[0]), atan2(i2[1], i2[0])

    def arc(cx, cy, rr, ang1, ang2, sign, n):
        da = ((ang2 - ang1) % (2 * pi)) if sign > 0 else -((ang1 - ang2) % (2 * pi))
        return [(cx + rr * cos(ang1 + da * k / n), cy + rr * sin(ang1 + da * k / n)) for k in range(n + 1)]

    o1 = arc(0, 0, r0, a1, a2, 1, n0)
    o2 = arc(0, 0, r0, a1, a2, -1, n0)

    def outside1(p):
        return (p[0] - ox) ** 2 + (p[1] - oy) ** 2 > r1 * r1

    outer = o1 if outside1(o1[n0 // 2]) else o2
    e0, e1 = outer[0], outer[-1]
    b0, b1 = atan2(e0[1] - oy, e0[0] - ox), atan2(e1[1] - oy, e1[0] - ox)
    q1 = arc(ox, oy, r1, b1, b0, 1, n1)
    q2 = arc(ox, oy, r1, b1, b0, -1, n1)
    inner = q1 if q1[n1 // 2][0] ** 2 + q1[n1 // 2][1] ** 2 < r0 * r0 else q2
    return outer + inner[1:-1]


# 01 皮箱底座、五金、提手与侧扬声器
group = newcoll('01 皮箱底座与黄铜五金')
FEET = []
for sx in (-1, 1):
    for sy in (-1, 1):
        FEET.append(disc('唱机圆形黑脚垫', _p_rubber, (sx * 146, sy * 110, 6.5), 14, 13, 3.2, 'Z', 40))
p_shell('酒红皮革箱身', _p_leather, 350, 280, 14, 8, 11, 139, 0, 0, 1.2)
block('箱底皮衬板', _p_leather, (0, 0, 16), (334, 264, 10), 8, 1.5)
block('蜂蜜木顶盘', _p_deckwood, (0, 0, 133), (333, 263, 7), 7, 1.2)
tube('顶盘细铜嵌线', ox, [(x, y, 136.55) for x, y in roundrect(321, 251, 6.5, 8)], .75, True)

p_stitch('箱体双排米白缝线', [p_rr3d(350.5, 280.5, 14, z) for z in (131.5, 127.3, 24.2, 20.0)], 4.4, 3.2, .62, True)
p_stitch('顶盘内沿细缝线', [p_rr3d(326, 256, 7, 136.7)], 3.4, 2.8, .5, True)

for sx in (-1, 1):
    for sy in (-1, 1):
        cxa, cya = sx * 161, sy * 126
        for z0, z1 in ((113, 139.2), (14.5, 37.5)):
            p_arc_band('箱体转角铜包角 · 弧面', rim, cxa, cya, 13.8, 16.2, sx, sy, z0, z1, 14)
            tpoly = [(0, 0), (20, 0), (20, 9), (15, 17), (7, 22), (0, 22)]
            ztop = z1 if z1 > 100 else z1
            extrude('箱体转角铜包角 · 前侧翼', rim, [(cxa - sx * u, ztop - v) for u, v in tpoly], 1.8, (0, sy * 140.7, 0), 'Y', .5)
            extrude('箱体转角铜包角 · 左右翼', rim, [(cya - sy * u, ztop - v) for u, v in tpoly], 1.8, (sx * 175.7, 0, 0), 'X', .5)
            oval('箱体包角铆钉 · 前后', gold, (cxa - sx * 10, sy * 142.1, ztop - 8), (2.6, 1.5, 2.6), N=16, L=8)
            oval('箱体包角铆钉 · 侧面', gold, (sx * 177.1, cya - sy * 10, ztop - 8), (1.5, 2.6, 2.6), N=16, L=8)

for lx in (-104, 104):
    block('前锁扣铜底板', rim, (lx, -141, 86), (36, 44, 2.4), 5, .6, 'Y')
    oval('锁扣底板铆钉', gold, (lx - 12, -142.3, 103), (2.3, 1.3, 2.3), N=14, L=8)
    oval('锁扣底板铆钉', gold, (lx + 12, -142.3, 103), (2.3, 1.3, 2.3), N=14, L=8)
    block('前锁扣铰链座', rim, (lx, -144, 88), (22, 26, 5), 3, .8, 'Y')
    block('前锁扣扳片', gold, (lx, -147.2, 85), (14, 30, 3), 2.5, .7, 'Y')
    tube('锁扣下挂环', rim, [(lx - 11, -143.5, 74), (lx - 11, -143.5, 64), (lx - 6, -143.5, 60), (lx + 6, -143.5, 60), (lx + 11, -143.5, 64), (lx + 11, -143.5, 74)], 2.5, False)

for sx in (-1, 1):
    block('提手铜耳座', rim, (sx * 58, -141.2, 78), (30, 26, 3), 4, .6, 'Y')
    disc('提手铜销轴', gold, (sx * 52, -145, 78), 4.5, 6, 1.0, 'Y', 32)
strap_path = bez([(-52, -147, 78), (-44, -179, 71), (44, -179, 71), (52, -147, 78)], 28)
p_band('酒红皮手提带', _p_leather, strap_path, 22, 7, 1.2)
handle_stitches = []
for sz in (-7.5, 7.5):
    pts = []
    for i, p in enumerate(strap_path):
        t = strap_path[min(len(strap_path) - 1, i + 1)] - strap_path[max(0, i - 1)]
        nh = V((t.y, -t.x, 0)).normalized()
        pts.append(V(p) + nh * 3.65 + V((0, 0, sz)))
    handle_stitches.append(pts)
p_stitch('手提带边缘米白缝线', handle_stitches, 3.8, 2.8, .55, False)

block('右侧扬声器暗腔', drk, (173, 6, 76), (4, 196, 70), 3, .6)
grille_pts = [(176.2, 6 + x, 76 + y) for x, y in roundrect(200, 74, 10, 8)]
tube('扬声器铜外框', rim, grille_pts, 3.1, True)
grille_in = [(177.0, 6 + x, 76 + y) for x, y in roundrect(191, 65, 8, 8)]
tube('扬声器内细铜圈', gold, grille_in, .85, True)
lat_a = [[(176.0, 6 + u, 76 + v) for u, v in seg] for seg in p_lattice_paths(190, 62, 10.5, 45)]
lat_b = [[(177.1, 6 + u, 76 + v) for u, v in seg] for seg in p_lattice_paths(190, 62, 10.5, -45)]
p_curves('扬声器镂空斜格栅 · 左斜', rim, lat_a, 1.25, None, 2)
p_curves('扬声器镂空斜格栅 · 右斜', gold, lat_b, 1.2, None, 2)
for yy in (-84, 96):
    for zz in (48, 104):
        disc('扬声器框螺丝', ox, (178.0, yy, zz), 2.7, 2.2, .5, 'X', 20)

# 后侧铰链的固定件
for hx in (-104, 104):
    block('后铰链底座铜叶', rim, (hx, 134, 137.2), (44, 12, 3.2), 2.5, .5)
    oval('后铰链铆钉', gold, (hx - 13, 133, 138.9), (2.2, 2.2, 1.2), N=14, L=8)
    oval('后铰链铆钉', gold, (hx + 13, 133, 138.9), (2.2, 2.2, 1.2), N=14, L=8)
    disc('后铰链铜轴套', ox, (hx, 136, 142), 4.7, 30, .8, 'X', 32)

# 02 唱盘与黑胶（唱盘整体绕 Z 旋转）
group = newcoll('02 唱盘与黑胶')
PX, PY = -28.0, -6.0
Z_VINYL_TOP = 153.5
platter_coll = newcoll('02b 唱盘旋转从动件')
old_g = group
group = platter_coll
disc('唱盘铸铁底盘', drk, (PX, PY, 141.5), 102, 8, 1.2, 'Z', 96)
p_revolve('唱盘黄铜包边', rim, (PX, PY, 148), [(96.0, -6.5), (103.5, -6.5), (104.8, -5.0), (104.8, 4.8), (103.2, 6.5), (96.0, 6.5)], 112)

vin_prof = [(4.6, -2.0), (50.0, -2.0), (94.8, -2.0), (96.0, -1.3), (96.0, 1.2), (95.0, 2.0)]
g_num = 42
for g in range(g_num):
    r_a = 95.0 - (95.0 - 38.6) * g / g_num
    r_b = 95.0 - (95.0 - 38.6) * (g + .55) / g_num
    vin_prof.append((r_a, 2.0))
    vin_prof.append((r_b, 1.72))
vin_prof += [(38.5, 2.0), (4.6, 2.0)]
p_revolve('黑胶唱片 · 几何声槽中孔', _p_vinyl, (PX, PY, Z_VINYL_TOP - 2.0), vin_prof, 96)
p_revolve('唱片酒红中孔标签', _p_label, (PX, PY, Z_VINYL_TOP + .25), [(4.6, -.3), (38.0, -.3), (38.0, .3), (4.6, .3)], 72)
ring('标签奶油外环', paper, (PX, PY, Z_VINYL_TOP + .58), 33.0, .34, 'Z', 80)
ring('标签奶油内环', paper, (PX, PY, Z_VINYL_TOP + .58), 21.0, .3, 'Z', 72)
platter_parts = list(platter_coll.objects)
group = old_g
lathe('中心固定铜主轴', rim, (PX, PY, 139), [(5.8, 0), (5.8, 10), (4.2, 11), (4.2, 28.5), (3.8, 30.5), (.8, 31.5)], 36)

# 03 唱臂组件与旋钮
group = newcoll('03 唱臂组件与旋钮')
TX, TY = 112.0, 54.0
lathe('唱臂立柱底座', rim, (TX, TY, 136.0), [(24, 0), (24, 4), (20, 7), (18, 9), (15, 11), (15, 23), (12.5, 26)], 56)
p_revolve('立柱底部铜饰环', ox, (TX, TY, 139.5), [(22.5, -1.4), (24.5, -1.4), (24.5, 1.4), (22.5, 1.4)], 56)

arm_coll = newcoll('03b 唱臂旋转从动件')
old_g = group
group = arm_coll
lathe('唱臂上轴承杯', rim, (TX, TY, 159), [(13.5, 0), (13.5, 9), (11.6, 12), (11.6, 20), (9.6, 22), (8.2, 22)], 56)
disc('唱臂轴承顶盖', gold, (TX, TY, 182), 10.4, 3.0, 1.0, 'Z', 48)
oval('唱臂顶盖圆心', rim, (TX, TY, 183.6), (5.5, 5.5, 1.5), N=24, L=10)
disc('唱臂侧面配重滚轮', rim, (TX + 14, TY + 4, 173), 11, 6, 1.0, 'X', 48)
knurl_ring_pts = []
for k in range(36):
    t = 2 * pi * k / 36
    knurl_ring_pts.append([(TX + 11.2, TY + 4 + 11.1 * cos(t), 173 + 11.1 * sin(t)), (TX + 16.8, TY + 4 + 11.1 * cos(t), 173 + 11.1 * sin(t))])
p_curves('配重轮滚花直纹', ox, knurl_ring_pts, .55, None, 1)

S_ANG = radians(-32)
SX = PX + 84.0 * cos(S_ANG)
SY = PY + 84.0 * sin(S_ANG)
hdx, hdy = SX - TX, SY - TY
hl = math.hypot(hdx, hdy)
hx_u, hy_u = hdx / hl, hdy / hl
EX, EY = SX - hx_u * 17.0, SY - hy_u * 17.0
yaw = atan2(hy_u, hx_u)

arm_curve = join([(TX - 10, TY - 6, 176.5), (TX - 28, TY - 32, 175.5), (EX - hx_u * 30, EY - hy_u * 30, 171.0), (EX, EY, 169.5)], 28)
tube('S 形黄铜唱臂管', rim, arm_curve, 4.5, False, [1.12 - .22 * i / (len(arm_curve) - 1) for i in range(len(arm_curve))], 4)

hx_c, hy_c = EX + hx_u * 8, EY + hy_u * 8
block('唱头黄铜壳', rim, (hx_c, hy_c, 167.0), (30, 20, 6), 2.2, .8, 'Z', (0, 0, yaw))
block('唱头顶盖板', gold, (hx_c, hy_c, 170.5), (26, 16, 1.6), 1.8, .4, 'Z', (0, 0, yaw))
for off in (-7, 7):
    disc('唱头固定小螺丝', ox, (hx_c + hx_u * off, hy_c + hy_u * off, 171.5), 1.7, 1.2, .3, 'Z', 20)
lift_a = (hx_c - hx_u * 4 - hy_u * 10, hy_c - hy_u * 4 + hx_u * 10, 167.5)
lift_b = (hx_c - hx_u * 6 - hy_u * 17, hy_c - hy_u * 6 + hx_u * 17, 165.0)
lift_c = (hx_c - hx_u * 10 - hy_u * 17, hy_c - hy_u * 10 + hx_u * 17, 163.5)
tube('唱头抬手小柄', rim, [lift_a, lift_b, lift_c], 1.15, False)

cx_c, cy_c = EX + hx_u * 15, EY + hy_u * 15
block('奶油唱头唱针盒', paper, (cx_c, cy_c, 161.2), (16, 13, 6), 1.5, .6, 'Z', (0, 0, yaw))
p_st = (cx_c, cy_c, 158.5)
p_tip = (SX, SY, 156.05)
tube('唱针铜悬臂', rim, [p_st, p_tip], .78, False)
oval('唱针针尖 · 离盘悬空', gold, (SX, SY, 155.85), (1.05, 1.05, 1.15), N=14, L=8)
arm_parts = list(arm_coll.objects)
group = old_g

for kx, ky, rotz in ((110.0, -76.0, .3), (126.0, -32.0, -.5)):
    p_revolve('旋钮黄铜底圈', rim, (kx, ky, 137.4), [(10.5, -1.5), (17.0, -1.5), (17.0, 1.5), (10.5, 1.5)], 56)
    fp = []
    for i in range(128):
        a = 2 * pi * i / 128
        rr = 13.2 + 1.15 * cos(16 * a)
        fp.append((rr * cos(a), rr * sin(a)))
    extrude('象牙色十六棱旋钮', paper, fp, 15.0, (kx, ky, 146.5), 'Z', 1.1)
    box('旋钮指示刻线', drk, (kx + 3.5 * sin(rotz), ky + 3.5 * cos(rotz), 154.15), (1.5, 8.2, .7), .2, (0, 0, -rotz))

# 04 上盖、后侧铰链从动叶与月夜绒绣
group = newcoll('04 箱盖绒绣与箱盖五金')
Y_HINGE, Z_HINGE = 134.0, 140.0
LID_CY, LID_D = -1.5, 291.0
LID_FRONT_Y = LID_CY - LID_D / 2
LID_BACK_Y = LID_CY + LID_D / 2
LID_OPEN_DEG = -95.0

lid_coll = newcoll('04b 箱盖整体从动件')
old_g = group
group = lid_coll
p_shell('上盖酒红皮围边', _p_leather, 350, LID_D, 14, 8, 140, 160, 0, LID_CY, 1.1)
block('上盖外层真皮顶板', _p_leather, (0, LID_CY, 163), (350, LID_D, 8), 14, 1.6)
block('盖内墨绿绒底衬', _p_velvet, (0, LID_CY, 152), (332, 270, 6), 10, .8)

qx0, qx1, qy0, qy1 = -161.0, 161.0, LID_CY - 130.0, LID_CY + 130.0
nxq, nyq = 89, 73
qv = []
qf = []
PD_Q = 38.0
for j in range(nyq):
    y = qy0 + (qy1 - qy0) * j / (nyq - 1)
    for i in range(nxq):
        x = qx0 + (qx1 - qx0) * i / (nxq - 1)
        uq = (x + y) / PD_Q
        vq = (x - y) / PD_Q
        puff = (abs(sin(pi * uq)) ** .55) * (abs(sin(pi * vq)) ** .55)
        qv.append((x, y, Z_CREST + PUFF_H * (1.0 - puff)))
for j in range(nyq - 1):
    for i in range(nxq - 1):
        a = j * nxq + i
        qf.append((a, a + nxq, a + nxq + 1, a + 1))
qob = mesh('盖内菱格绗缝绒面', qv, qf, _p_velvet, (0, 0, 0), 0, True)
qsol = qob.modifiers.new('绒面厚度', 'SOLIDIFY')
qsol.thickness = .007
qsol.offset = -1.0
p_shell('盖内绒布圆角框', _p_velvet, 334, LID_D - 18, 12, 9, 141.5, 148.5, 0, LID_CY, .8)

s1 = [(x, y + LID_CY, 139.85) for x, y in roundrect(340, LID_D - 10, 11, 8)]
s2 = [(x, y + LID_CY, 140.95) for x, y in roundrect(328, LID_D - 22, 9, 8)]
s3 = [(x, y + LID_CY, 167.3) for x, y in roundrect(334, LID_D - 16, 11, 8)]
p_stitch('盖内米白双缝线', [s1, s2], 4.0, 3.0, .58, True)
p_stitch('盖背米白缝线', [s3], 4.2, 3.1, .58, True)

l_poly = [(9, 0), (32, 0), (32, 9), (10, 10), (9, 32), (0, 32), (0, 9)]
for sx in (-1, 1):
    for sy in (-1, 1):
        ye = LID_FRONT_Y if sy < 0 else LID_BACK_Y
        xy = [(sx * (175 - u), ye - sy * v) for u, v in l_poly]
        extrude('箱盖内沿铜角码', rim, xy, 2.0, (0, 0, 139.4), 'Z', .45)
        oval('箱盖角码铆钉甲', gold, (sx * (175 - 18), ye - sy * 4.6, 137.95), (2.5, 2.5, 1.2), N=14, L=8)
        oval('箱盖角码铆钉乙', gold, (sx * (175 - 4.6), ye - sy * 18, 137.95), (2.5, 2.5, 1.2), N=14, L=8)

for hx in (-104, 104):
    block('后铰链箱盖铜叶', rim, (hx, 133.5, 143.5), (40, 11, 3), 2.2, .5)

btn_pts = []
for k in range(-7, 8):
    for m in range(-7, 8):
        bx = (k + m) * PD_Q * .5
        by = (k - m) * PD_Q * .5 + LID_CY
        if abs(bx) < 138 and abs(by - LID_CY) < 108 and (abs(bx) > 102 or by < LID_CY - 88 or by > LID_CY + 82):
            btn_pts.append((bx, by))
for bx, by in btn_pts:
    oval('菱格绒面铜扣点', gold, (bx, by, Z_CREST + 1.6), (2.6, 2.6, 2.0), N=16, L=8)

MX, MY = 0.0, -18.0
MOON_U, MOON_V = -24.0, 24.0
moon_uv_local = p_crescent_uv(38.0, 31.0, 13.0, 6.0)
moon_uv = [(MOON_U + u, MOON_V + v) for u, v in moon_uv_local]
p_emb_poly('金线弯月浮雕底', gold, MX, MY, moon_uv, 1.2, .5)

moon_stitches = []
for i in range(25):
    u = -35.5 + i * 2.65
    rr_y = math.sqrt(max(0.0, 38.0 ** 2 - u * u))
    intervals = [(-rr_y, rr_y)]
    dy_c = 6.0
    discr = 31.0 ** 2 - (u - 13.0) ** 2
    if discr > 0:
        h2 = math.sqrt(discr)
        lo, hi = dy_c - h2, dy_c + h2
        nxt = []
        for a0, b0 in intervals:
            if hi <= a0 or lo >= b0:
                nxt.append((a0, b0))
            else:
                if lo > a0:
                    nxt.append((a0, lo))
                if hi < b0:
                    nxt.append((hi, b0))
        intervals = nxt
    best = None
    for ab in intervals:
        if best is None or ab[1]-ab[0] > best[1]-best[0]:
            best = ab
    if best and best[1] - best[0] > 5:
        a0, b0 = best
        for q in range(2):
            ya = a0 + (b0 - a0) * q * .48 + .6
            yb = a0 + (b0 - a0) * (q * .48 + .44) - .6
            if yb - ya > 1.5:
                ym = (ya + yb) * .5
                moon_stitches.append([(MX + MOON_U + u - .5, MY - (MOON_V + ya), Z_CREST - 1.34), (MX + MOON_U + u, MY - (MOON_V + ym), Z_CREST - 1.42), (MX + MOON_U + u + .5, MY - (MOON_V + yb), Z_CREST - 1.34)])
p_curves('金线弯月 · 缎面绣线', rim, moon_stitches, .44, None, 1)

p_emb_poly('八角星芒绣章 · 大星', gold, MX, MY, p_star_uv(36, 28, 22, 4.8, 8, .58), 1.2, .4)
oval('大星中心金结', rim, (MX + 36, MY - 28, Z_CREST - 1.45), (3.0, 3.0, 1.4), N=18, L=8)
for su, sv, sr in ((-84, 44, 8.5), (-68, 22, 7.0), (6, 68, 9.0), (64, 62, 8.0), (74, 20, 7.0)):
    p_emb_poly('四芒小星绣章', gold, MX, MY, p_star_uv(su, sv, sr, sr * .24, 4), 1.2, .35)

knot_paths = []
for du, dv in ((-38, -14), (54, 46), (-50, 62), (18, 46), (92, 36), (-94, 22)):
    knot_paths.append([(MX + du + 2.1 * cos(2 * pi * k / 12), MY - (dv + 2.1 * sin(2 * pi * k / 12)), Z_CREST - .85) for k in range(12)])
p_curves('星点法式结粒绣', gold, knot_paths, 1.05, None, 2, True)

stems = []
needles = []
for s in (-1, 1):
    bz1 = bez([(s * 10, -42), (s * 44, -38), (s * 90, -8), (s * 106, 34)], 30)
    bz2 = bez([(s * 50, -25), (s * 64, -6), (s * 80, 12), (s * 88, 34)], 20)
    stems.append([(MX + u, MY - v, Z_CREST - .5) for u, v in bz1])
    stems.append([(MX + u, MY - v, Z_CREST - .5) for u, v in bz2])
    for curve_pts, count_n in ((bz1, 24), (bz2, 15)):
        for q in range(1, count_n):
            t = q / count_n
            idx = min(len(curve_pts) - 2, int(t * (len(curve_pts) - 1)))
            u0, v0 = curve_pts[idx]
            u1, v1 = curve_pts[idx + 1]
            du, dv = u1 - u0, v1 - v0
            dl = math.hypot(du, dv) or 1.0
            du, dv = du / dl, dv / dl
            ln = 12.5 * (.6 + .45 * sin(pi * t))
            for side in (-1, 1):
                ang_off = .72 * side
                ndu = du * cos(ang_off) - dv * sin(ang_off)
                ndv = du * sin(ang_off) + dv * cos(ang_off)
                p_start = (u0, v0)
                p_mid = (u0 + ndu * ln * .55, v0 + ndv * ln * .55)
                p_end = (u0 + ndu * ln, v0 + ndv * ln)
                needles.append([(MX + p_start[0], MY - p_start[1], Z_CREST - .45), (MX + p_mid[0], MY - p_mid[1], Z_CREST - 1.05), (MX + p_end[0], MY - p_end[1], Z_CREST - 1.65)])
p_curves('松枝绣 · 主分枝梗', gold, stems, 1.15, None, 2)
p_curves('松枝绣 · 细密针叶', _p_sprig, needles, .72, [1.0, .7, .25], 1)

for su, sv in ((-86, -14), (86, -14)):
    for du, dv in ((-5.5, 1.5), (5.0, -1.5), (0.0, 7.5)):
        oval('冬青红果绣珠', red, (MX + su + du, MY - (sv + dv), Z_CREST - 1.8), (4.5, 4.5, 2.6), N=20, L=12)

left_loop = [(-2, -36), (-16, -24), (-32, -25), (-37, -38), (-28, -50), (-12, -48), (-2, -42)]
right_loop = [(-u, v) for u, v in reversed(left_loop)]
p_emb_poly('红蝴蝶结 · 左翼', red, MX, MY, left_loop, 2.0, .55)
p_emb_poly('红蝴蝶结 · 右翼', red, MX, MY, right_loop, 2.0, .55)
left_tail = [(-5, -42), (-15, -44), (-32, -74), (-23, -70), (-20, -80), (-9, -58), (-2, -48)]
right_tail = [(-u, v) for u, v in reversed(left_tail)]
p_emb_poly('红蝴蝶结 · 左飘带', red, MX, MY, left_tail, 2.0, .5)
p_emb_poly('红蝴蝶结 · 右飘带', red, MX, MY, right_tail, 2.0, .5)
oval('红蝴蝶结中心结', red, (MX, MY + 40, Z_CREST - 3.0), (6.5, 5.2, 1.8), N=24, L=12)

lid_parts = list(lid_coll.objects)
group = old_g

ctrl_coll = newcoll('00 可动件 · 月夜手提唱机')
old_g = group
group = ctrl_coll
platter_ctrl = p_pivot('唱盘枢轴 · 绕 Z 旋转', (PX, PY, Z_VINYL_TOP - 2.0), 106)
platter_ctrl.lock_location = (True, True, True)
platter_ctrl.lock_rotation = (True, True, False)
platter_ctrl.lock_scale = (True, True, True)
platter_ctrl['axis'] = 'Z'
p_attach(platter_parts, platter_ctrl)

arm_ctrl = p_pivot('唱臂枢轴 · 绕 Z 摆动', (TX, TY, 172.0), 32)
arm_ctrl.lock_location = (True, True, True)
arm_ctrl.lock_rotation = (True, True, False)
arm_ctrl.lock_scale = (True, True, True)
arm_ctrl['axis'] = 'Z'
arm_ctrl['stylus_hover_mm'] = 1.2
p_attach(arm_parts, arm_ctrl)

lid_ctrl = p_pivot('箱盖枢轴 · 绕后侧 X 铰链开合', (0, Y_HINGE, Z_HINGE), 150)
lid_ctrl.lock_location = (True, True, True)
lid_ctrl.lock_rotation = (False, True, True)
lid_ctrl.lock_scale = (True, True, True)
lid_ctrl['axis'] = 'X'
lid_ctrl['closed_rotation_x_rad'] = 0.0
p_attach(lid_parts, lid_ctrl)
lid_ctrl.rotation_euler.x = radians(LID_OPEN_DEG)
lim = lid_ctrl.constraints.new('LIMIT_ROTATION')
lim.name = '箱盖开合范围'
lim.owner_space = 'LOCAL'
lim.use_transform_limit = True
lim.use_limit_x = True
lim.min_x = radians(min(LID_OPEN_DEG, 0.0))
lim.max_x = radians(max(LID_OPEN_DEG, 0.0))
lid_ctrl['open_angle_deg'] = LID_OPEN_DEG
group = old_g
