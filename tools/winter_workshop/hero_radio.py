# 松林日出收音机 · 可编辑 Blender 道具母版
# 在 form.py 的全局命名空间中直接拼接执行（纯 bpy、math、mathutils 与既有函数）。
# 输出米制，正面朝 -Y，Z 向上，底面中心在原点；总高 320 mm。不建相机、地面或灯。

_r_roof_red = mat('收音机 · 茜红屋面漆', '8B1D29', .34, .05, .24)
grain(_r_roof_red, '64121C', 'A42A37', 6.0, .20, 4, (10.0, 1.3, 10.0), .00009)
_r_wood_body = mat('收音机 · 红胡桃箱体木', '8C431F', .37, .03, .14)
grain(_r_wood_body, '5B2610', 'AA572C', 4.2, .22, 5, (1.0, 9.0, 11.0), .00011)
_r_oak = mat('收音机 · 蜂蜜橡木拱框', 'B56B32', .35, .03, .18)
grain(_r_oak, '86441C', 'CC8646', 5.0, .18, 4, (1.3, 5.0, 7.0), .00009)
_r_walnut = mat('收音机 · 深色胡桃雕件', '4F2413', .39, .02, .12)
grain(_r_walnut, '2E1107', '6C341B', 6.0, .20, 4, (3.0, 6.0, 2.0), .00010)
_r_teal = mat('收音机 · 深松绿侧板', '134A4B', .39, .08, .18)
grain(_r_teal, '0C3435', '1C5C5D', 22.0, .20, 3, (8.0, 8.0, 1.2), .00008)
_r_cloth_base = mat('收音机 · 麻布底衬', 'B9986B', .86, .0, .0)
grain(_r_cloth_base, '8F6E44', 'CCA97B', 95.0, .42, 3, (1.0, 1.0, 1.0), .00012)
_r_flax = mat('收音机 · 亚麻织线', 'E6D1AA', .78, .0, .0)
_r_snow = mat('收音机 · 奶油雪岭浮雕', 'F5E5C6', .35, .0, .20)
_r_sun = mat('收音机 · 日出暖金圆盘', 'E3A128', .33, .36, .12)
grain(_r_sun, 'BE7A16', 'F0B943', 9.0, .16, 3, (1.0, 1.0, 1.0), .00008)
_r_amber = mat('收音机 · 调谐琥珀灯窗', 'F6BE46', .25, .04, .36)
_ap = _r_amber.node_tree.nodes.get('Principled BSDF')
if _ap is not None:
    if 'Emission Color' in _ap.inputs:
        _ap.inputs['Emission Color'].default_value = (1.0, .56, .14, 1.0)
    if 'Emission Strength' in _ap.inputs:
        _ap.inputs['Emission Strength'].default_value = .24
_r_knob_red = mat('收音机 · 酒红珐琅钮心', '76101D', .22, .07, .40)
_r_louver_dark = mat('收音机 · 散热腔暗衬', '101B1B', .85, .0, .0)


def r_curves(n, m_mat, paths, r, res=2, closed=False, taper=None):
    c = bpy.data.curves.new(n, 'CURVE')
    c.dimensions = '3D'
    c.resolution_u = 5
    c.bevel_depth = r * U
    c.bevel_resolution = res
    c.use_fill_caps = True
    for path in paths:
        if len(path) < 2:
            continue
        sp = c.splines.new('POLY')
        sp.points.add(len(path) - 1)
        sp.use_cyclic_u = closed
        for i, co in enumerate(path):
            sp.points[i].co = (*tuple(V(co) * U), 1.)
            if taper is not None and len(taper) == len(path):
                sp.points[i].radius = taper[i]
    return put(bpy.data.objects.new(n, c), n, m_mat)


def r_revolve(n, m_mat, loc, profile, N=64, rot=None, b=0):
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
    return mesh(n, v, f, m_mat, loc, b, True, rot)


def r_pt(u, v, d, axis):
    if axis == 'Y':
        return (u, -d, v)
    if axis == 'X':
        return (d, u, v)
    return (u, v, d)


def r_area2(poly):
    return sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))


def r_frame(n, m_mat, outer2d, inner2d, depth, at, axis='Y', b=.4):
    o = list(outer2d)
    inn = list(inner2d)
    if r_area2(o) < 0:
        o.reverse()
        inn.reverse()
    N = len(o)
    half = depth * .5
    v = []
    for d, loop in ((-half, o), (-half, inn), (half, o), (half, inn)):
        for u, w in loop:
            v.append(r_pt(u, w, d, axis))
    f = []
    for k in range(N):
        kn = (k + 1) % N
        f.append((k, kn, 2 * N + kn, 2 * N + k))
    for k in range(N):
        kn = (k + 1) % N
        f.append((N + k, 3 * N + k, 3 * N + kn, N + kn))
    for k in range(N):
        kn = (k + 1) % N
        f.append((2 * N + k, 2 * N + kn, 3 * N + kn, 3 * N + k))
        f.append((k, N + k, N + kn, kn))
    ob = mesh(n, v, f, m_mat, at, b, False)
    for poly in list(ob.data.polygons)[:2 * N]:
        poly.use_smooth = True
    return ob


def r_batch_prisms(n, m_mat, polys, depth, at=(0, 0, 0), axis='Y', b=0):
    v = []
    f = []
    half = depth * .5
    for poly in polys:
        p = [(pt[0], pt[1]) for pt in poly]
        if len(p) < 3:
            continue
        if r_area2(p) < 0:
            p.reverse()
        cnt = len(p)
        base = len(v)
        for d in (-half, half):
            for u, w in p:
                v.append(r_pt(u, w, d, axis))
        f.append(tuple(reversed(range(base, base + cnt))))
        f.append(tuple(range(base + cnt, base + 2 * cnt)))
        for k in range(cnt):
            kn = (k + 1) % cnt
            f.append((base + k, base + kn, base + cnt + kn, base + cnt + k))
    return mesh(n, v, f, m_mat, at, b, False)


def r_multilayer(n, m_mat, polys, y_offs, thick, b=.4):
    v = []
    f = []
    half = thick * .5
    for poly, yo in zip(polys, y_offs):
        p = [(pt[0], pt[1]) for pt in poly]
        if len(p) < 3:
            continue
        if r_area2(p) < 0:
            p.reverse()
        cnt = len(p)
        base = len(v)
        for d in (-half, half):
            for u, w in p:
                pt = r_pt(u, w, d, 'Y')
                v.append((pt[0], pt[1] + yo, pt[2]))
        f.append(tuple(reversed(range(base, base + cnt))))
        f.append(tuple(range(base + cnt, base + 2 * cnt)))
        for k in range(cnt):
            kn = (k + 1) % cnt
            f.append((base + k, base + kn, base + cnt + kn, base + cnt + k))
    return mesh(n, v, f, m_mat, (0, 0, 0), b, False)


def r_star_contour(poly, cx, cy, N):
    out = []
    cnt = len(poly)
    for k in range(N):
        a = 2 * pi * k / N
        dx, dy = cos(a), sin(a)
        best_t = 1e9
        for i in range(cnt):
            x0, y0 = poly[i]
            x1, y1 = poly[(i + 1) % cnt]
            ex, ey = x1 - x0, y1 - y0
            den = dx * ey - dy * ex
            if abs(den) < 1e-9:
                continue
            rx, ry = x0 - cx, y0 - cy
            t = (rx * ey - ry * ex) / den
            s = (rx * dy - ry * dx) / den
            if t > 1e-6 and -1e-5 <= s <= 1.00001 and t < best_t:
                best_t = t
        if best_t > 1e8:
            best_t = 1.0
        out.append((cx + best_t * dx, cy + best_t * dy))
    return out


def r_star_frame(n, m_mat, outer2d, inner2d, center2d, depth, at, axis='Y', b=.4, N=96):
    o = r_star_contour(outer2d, center2d[0], center2d[1], N)
    inn = r_star_contour(inner2d, center2d[0], center2d[1], N)
    return r_frame(n, m_mat, o, inn, depth, at, axis, b)


def r_arch_loop(hw, z_bot, z_spring, z_crown, n_side=8, n_arch=36):
    pts = []
    for i in range(n_side + 1):
        pts.append((-hw, z_bot + (z_spring - z_bot) * i / n_side))
    for i in range(1, 2 * n_arch):
        a = pi - pi * i / (2 * n_arch)
        pts.append((-hw * cos(a), z_spring + (z_crown - z_spring) * sin(a)))
    for i in range(n_side + 1):
        pts.append((hw, z_spring - (z_spring - z_bot) * i / n_side))
    return pts


def r_curved_slab(n, m_mat, outer_xz, inner_xz, y0, y1, b=.8):
    M = len(outer_xz)
    yc = (y0 + y1) * .5
    v = []
    for yy, loop in ((y0, outer_xz), (y0, inner_xz), (y1, outer_xz), (y1, inner_xz)):
        for x, z in loop:
            v.append((x, yy - yc, z))
    f = []
    for k in range(M - 1):
        kn = k + 1
        f.append((k, M + k, M + kn, kn))
        f.append((2 * M + k, 2 * M + kn, 3 * M + kn, 3 * M + k))
        f.append((k, kn, 2 * M + kn, 2 * M + k))
        f.append((M + k, 3 * M + k, 3 * M + kn, M + kn))
    f.append((0, 2 * M, 3 * M, M))
    f.append((M - 1, 2 * M - 1, 4 * M - 1, 3 * M - 1))
    return mesh(n, v, f, m_mat, (0, yc, 0), b, False)


def r_interp_z(curve, x):
    if x <= curve[0][0]:
        return curve[0][1]
    for i in range(len(curve) - 1):
        x0, z0 = curve[i]
        x1, z1 = curve[i + 1]
        if x <= x1:
            t = (x - x0) / (x1 - x0) if x1 != x0 else 0.0
            return z0 + (z1 - z0) * t
    return curve[-1][1]


def r_pivot(n, loc, circle_r=40):
    o = put(bpy.data.objects.new(n, None), n, None, loc, None)
    o.empty_display_type = 'CIRCLE'
    o.empty_display_size = circle_r * U
    o.show_in_front = True
    return o


def r_attach(objs, p):
    bpy.context.view_layer.update()
    for o in objs:
        if o is p:
            continue
        mw = o.matrix_world.copy()
        o.parent = p
        o.matrix_parent_inverse = p.matrix_world.inverted()
        o.matrix_world = mw


def r_rot_limit(o, axis, lo_deg, hi_deg):
    lim = o.constraints.new('LIMIT_ROTATION')
    lim.name = '开合转角限位'
    lim.owner_space = 'LOCAL'
    lim.use_transform_limit = True
    if axis == 'Y':
        lim.use_limit_y = True
        lim.min_y = radians(lo_deg)
        lim.max_y = radians(hi_deg)
    else:
        lim.use_limit_z = True
        lim.min_z = radians(lo_deg)
        lim.max_z = radians(hi_deg)


def r_inner_hw(z):
    if z <= 198.0:
        return 103.5
    rr = 1.0 - ((z - 198.0) / 89.0) ** 2
    return 103.5 * sqrt(max(0.0, rr))


def r_pine_tier_poly(cx, z_apex, w, h):
    right = []
    steps = 24
    for i in range(steps + 1):
        u = i / steps
        lobe = sin(3 * pi * u) ** 2
        off = w * .13 * (lobe - .18) * (sin(pi * u) ** .5 if 0 < u < 1 else 0.0)
        bx = cx + u * w + off * .92
        bz = z_apex - u * h + off * .38
        right.append((bx, bz))
    left_up = [(2 * cx - x, z) for x, z in reversed(right)]
    bot = []
    for j in range(1, 12):
        t = j / 12.0
        bx = cx + w - 2 * w * t
        bz = z_apex - h + h * .11 * sin(pi * t)
        bot.append((bx, bz))
    return right + bot + left_up[:-1]


def r_pine_snow_poly(cx, z_apex, w, h, idx):
    top = []
    us = []
    n = 28
    for i in range(n + 1):
        u = -.84 + 1.68 * i / n
        us.append(u)
        au = abs(u)
        lobe = sin(3 * pi * au) ** 2
        off = w * .13 * (lobe - .18) * (sin(pi * au) ** .5 if au < 1 else 0.0)
        sgn = 1.0 if u >= 0 else -1.0
        x = cx + sgn * au * w + sgn * off * .92
        z = z_apex - au * h + off * .38 + .55
        top.append((x, z))
    bot = []
    for u in reversed(us):
        au = abs(u)
        lobe = sin(3 * pi * au) ** 2
        off = w * .13 * (lobe - .18) * (sin(pi * au) ** .5 if au < 1 else 0.0)
        sgn = 1.0 if u >= 0 else -1.0
        tx = cx + sgn * au * w + sgn * off * .92
        tz = z_apex - au * h + off * .38 + .55
        taper = max(0.0, 1.0 - max(0.0, au - .62) / .24)
        drop = h * (.16 + .11 * (sin(3 * pi * au + idx) ** 2)) * (.35 + .65 * taper)
        bot.append((cx + (tx - cx) * .93, tz - drop))
    return top + bot


group = newcoll('01 车木底脚与底座线脚')
FOOT_PROF = [(16.0, 0), (19.4, 0), (20.2, 1.2), (20.2, 5.4), (18.6, 6.6), (21.4, 10.5), (23.4, 16.0), (22.8, 23.0), (20.4, 28.5), (18.6, 30.5), (19.4, 32.4), (19.4, 35.0)]
for sx in (-1, 1):
    for sy in (-1, 1):
        fx, fy = sx * 102.0, (-80.0 if sy < 0 else 80.0)
        lathe('车木圆鼓底脚', _r_wood_body, (fx, fy, 0), FOOT_PROF, 56)
        r_revolve('底脚黄铜底箍', rim, (fx, fy, 0), [(19.6, 1.1), (20.8, 1.1), (20.8, 5.7), (19.6, 5.7)], 56)
        r_revolve('底脚上铜箍线', rim, (fx, fy, 0), [(18.8, 30.0), (20.6, 30.0), (20.6, 31.8), (18.8, 31.8)], 56)

block('底座下层托木', _r_wood_body, (0, 0, 37.0), (274, 208, 6), 12, 1.6)
r_frame('底座黄铜腰线环', rim, roundrect(276.5, 210.5, 12.5, 8), roundrect(270, 204, 10, 8), 2.4, (0, 0, 40.8), 'Z', .4)
block('底座上层圆唇挑檐', _r_wood_body, (0, 0, 45.5), (280, 214, 7), 14, 2.0)
r_curves('底座顶沿细铜嵌线', rim, [[(x, y, 48.95) for x, y in roundrect(274, 208, 13, 10)]], .75, 2, True)
block('底座顶平托板', _r_wood_body, (0, 0, 50.5), (268, 202, 4), 10, 1.0)

group = newcoll('02 松绿侧墙与散热深槽')
for sx in (-1, 1):
    box('侧墙下段松绿板', _r_teal, (sx * 124.5, 0, 79.0), (7.0, 188.0, 54.0), .8)
    box('侧墙上段松绿板', _r_teal, (sx * 124.5, 0, 220.25), (7.0, 188.0, 76.5), .8)
    box('散热区前立柱板', _r_teal, (sx * 124.5, -70.0, 142.0), (7.0, 48.0, 80.0), .8)
    box('散热区后立柱板', _r_teal, (sx * 124.5, 70.0, 142.0), (7.0, 48.0, 80.0), .8)
    bh = 5.6
    sh = (80.0 - 6 * bh) / 5
    zc = 102.0
    for j in range(6):
        zmid = zc + bh * .5
        box('散热槽间圆唇隔板', _r_teal, (sx * 124.5, 0, zmid), (7.0, 92.0, bh), .85)
        zc += bh
        if j < 5:
            zc += sh
    box('散热腔内壁暗板', _r_louver_dark, (sx * 115.0, 0, 142.0), (2.0, 108.0, 92.0), .4)
    side_loop = [(sx * 128.4, y, z + 153.5) for y, z in roundrect(184, 197, 10, 8)]
    tube('侧墙外沿黄铜包线', rim, side_loop, 1.3, True)
    tube('侧板下沿金线', gold, [(sx * 128.3, -88, 55.0), (sx * 128.3, 88, 55.0)], .7, False)
    block('侧提梁黄铜底板', rim, (sx * 129.6, 0, 212.0), (54.0, 30.0, 3.2), 5.0, .7, 'X')
    for ey in (-21.0, 21.0):
        for ez in (201.0, 223.0):
            oval('提梁底板圆铆钉', gold, (sx * 131.8, ey, ez), (1.5, 2.5, 2.5), N=18, L=10)
    for ey in (-23.0, 23.0):
        box('提梁销轴铜耳', rim, (sx * 134.0, ey, 212.0), (10.0, 6.0, 9.0), 1.2)
    disc('提梁贯通铜销轴', ox, (sx * 137.5, 0, 212.0), 2.5, 54.0, .4, 'Y', 32)

box('机身内部暗挡板', _r_louver_dark, (0, 62.0, 165.0), (232, 3, 220), 1.0)
box('机身内部底暗板', _r_walnut, (0, 0, 55.0), (242, 184, 5), 1.0)

group = newcoll('03 拱屋顶与三层包边')
left_b = tread(bez([(-162, 216), (-158, 256), (-104, 302), (0, 306)], 36))
ROOF_OUT = left_b + [(-x, z) for x, z in reversed(left_b[:-1])]
ROOF_IN = [(x, z - 10.5) for x, z in ROOF_OUT]
r_curved_slab('茜红弧形屋顶木板', _r_roof_red, ROOF_OUT, ROOF_IN, -118.0, 112.0, 1.0)

seam_paths = []
for sxpos in (-122, -96, -70, -44, -18, 18, 44, 70, 96, 122):
    zz = r_interp_z(ROOF_OUT, sxpos) + .35
    seam_paths.append([(sxpos, -116.0, zz), (sxpos, 110.0, zz)])
r_curves('屋面纵向木板细缝', ox, seam_paths, .62, 1)

FO = [(x * 1.006, z + 4.2) for x, z in ROOF_OUT]
FI = [(x * .994, z - 8.4) for x, z in ROOF_OUT]
r_curved_slab('前檐立面宽黄铜包边', rim, FO, FI, -124.5, -118.2, .9)
BO = [(x * 1.003, z + 2.4) for x, z in ROOF_OUT]
BI = [(x, z - .4) for x, z in ROOF_OUT]
r_curved_slab('屋檐顶部包铜护带', rim, BO, BI, -123.0, -103.0, .7)

bead_paths = []
for zoff in (2.6, -6.6):
    bead_paths.append([(x * .998, -125.1, z + zoff) for x, z in ROOF_OUT[3:-3]])
r_curves('前檐铜边双道圆凸线', gold, bead_paths, .72, 2)
for k in (4, 11, 18, 25, 31, 42, 48, 55, 62, 69):
    xx, zz = ROOF_OUT[k]
    oval('前檐黄铜包边铆钉', gold, (xx * .998, -124.9, zz - 2.1), (2.8, 1.9, 2.8), N=20, L=10)
oval('前檐正顶铜铆钉', gold, (0, -124.9, r_interp_z(ROOF_OUT, 0) - 2.1), (2.8, 1.9, 2.8), N=20, L=10)

MID_O = [(x, z + 2.0) for x, z in ROOF_OUT]
MID_I = [(x, z - .3) for x, z in ROOF_OUT]
r_curved_slab('屋顶中段黄铜箍带', rim, MID_O, MID_I, -18.0, -3.0, .7)
for k in (6, 14, 22, 29, 44, 51, 59, 67):
    xx, zz = ROOF_OUT[k]
    oval('中段铜箍铆钉', gold, (xx, -10.5, zz + 2.5), (2.5, 2.5, 1.3), N=18, L=18)

r_curved_slab('后檐立面宽黄铜包边', rim, FO, FI, 112.0, 116.8, .8)
r_curved_slab('后檐顶部包铜护带', rim, BO, BI, 104.0, 115.5, .6)
back_bead = []
for zoff in (2.6, -6.6):
    back_bead.append([(x * .998, 117.3, z + zoff) for x, z in ROOF_OUT[3:-3]])
r_curves('后檐铜边双道圆凸线', gold, back_bead, .68, 2)
for k in (5, 15, 25, 36, 47, 57, 67):
    xx, zz = ROOF_OUT[k]
    oval('后檐铜包边铆钉', gold, (xx * .998, 117.1, zz - 2.1), (2.5, 1.7, 2.5), N=18, L=10)

block('屋脊红胡桃脊木梁', _r_wood_body, (0, -5.0, 310.2), (76.0, 196.0, 14.0), 7.0, 2.0)
cap_poly = [(-40, 296.0), (-40, 302.0), (-34, 310.0), (-24, 317.5), (-20, 320.0), (20, 320.0), (24, 317.5), (34, 310.0), (40, 302.0), (40, 296.0)]
extrude('屋脊黄铜拱顶包帽', rim, cap_poly, 8.0, (0, -101.0, 0), 'Y', 1.2)
cap_in_poly = [(-33, 299.5), (-33, 303.0), (-26, 310.5), (-18, 315.5), (18, 315.5), (26, 310.5), (33, 303.0), (33, 299.5)]
extrude('屋脊包帽嵌木心', _r_wood_body, cap_in_poly, 1.6, (0, -105.6, 0), 'Y', .4)
for sx in (-1, 1):
    oval('屋脊包帽铆钉', gold, (sx * 35.0, -105.3, 303.5), (2.4, 1.4, 2.4), N=18, L=10)

group = newcoll('04 前拱框线脚与花章')
r_frame('前拱深色胡桃内框', _r_walnut, r_arch_loop(108.5, 126.5, 198, 291, 8, 40), r_arch_loop(103.5, 128.5, 198, 286.5, 8, 40), 10.0, (0, -100.0, 0), 'Y', 1.0)
r_frame('前拱蜂蜜橡木宽框', _r_oak, r_arch_loop(125, 122, 198, 306, 8, 40), r_arch_loop(105, 128, 198, 287, 8, 40), 19.0, (0, -109.5, 0), 'Y', 1.4)
r_frame('前拱内沿黄铜细框', rim, r_arch_loop(109.5, 126, 198, 291.5, 8, 40), r_arch_loop(104.5, 128.5, 198, 286.5, 8, 40), 2.4, (0, -119.6, 0), 'Y', .45)
outer_bead_path = [(x, -119.35, z) for x, z in r_arch_loop(121.8, 123.6, 198, 302.6, 8, 52)]
r_curves('橡木拱框外沿金线', gold, [outer_bead_path], .85, 2, True)

shield_outer = [(-16, 301), (0, 304.5), (16, 301), (17.5, 291), (11, 282), (0, 275.5), (-11, 282), (-17.5, 291)]
shield_inner = [(u * .76, 291 + (v - 291) * .76) for u, v in shield_outer]
extrude('拱顶花章古铜盾托', ox, shield_outer, 4.0, (0, -120.2, 0), 'Y', .8)
extrude('拱顶花章金内盾', gold, shield_inner, 1.8, (0, -122.8, 0), 'Y', .45)
petal_polys = []
for k in range(8):
    a = k * pi / 4
    ca, sa = cos(a), sin(a)
    plen, pw = 10.5, 3.2
    local = [(1.5, -pw * .45), (plen * .55, -pw * .62), (plen, 0), (plen * .55, pw * .62), (1.5, pw * .45)]
    petal_polys.append([(u * ca - v * sa, 291.5 + u * sa + v * ca) for u, v in local])
r_batch_prisms('花章八瓣奶油花饰', _r_snow, petal_polys, 1.4, (0, -124.2, 0), 'Y', .2)
oval('花章中心金蕊', rim, (0, -125.1, 291.5), (2.8, 1.4, 2.8), N=20, L=10)

for sx in (-1, 1):
    block('拱肩垂花托木', _r_oak, (sx * 56, -109.0, 268.0), (13.0, 16.0, 18.0), 2.5, .9)
    box('托木铜箍线', rim, (sx * 56, -109.0, 260.5), (13.4, 16.4, 1.4), .3)
    fl_polys = []
    for k in range(4):
        a = pi * .25 + k * pi * .5
        ca, sa = cos(a), sin(a)
        locp = [(1.0, -1.6), (5.8, -2.7), (8.2, 0), (5.8, 2.7), (1.0, 1.6)]
        fl_polys.append([(sx * 115 + u * ca - v * sa, 161 + u * sa + v * ca) for u, v in locp])
    r_batch_prisms('拱腿四瓣花嵌饰', _r_snow, fl_polys, 1.4, (0, -119.3, 0), 'Y', .2)
    oval('拱腿四瓣花金心', gold, (sx * 115, -120.3, 161), (1.7, 1.0, 1.7), N=16, L=8)
    disc('拱腿下方铜圆花钉', rim, (sx * 115, -119.6, 140.0), 5.2, 2.4, .7, 'Y', 32)
    oval('拱腿铜钉高光顶', gold, (sx * 115, -120.9, 140.0), (2.8, .9, 2.8), N=20, L=10)

box('拱下暗色凹腰线', ox, (0, -101.0, 118.0), (248, 8, 8), 1.0)
tube('拱下暗腰线金边', gold, [(-122, -105.3, 116.0), (122, -105.3, 116.0)], .7, False)

group = newcoll('05 松林日出格栅浮雕')
cloth_poly = r_arch_loop(106.0, 126.0, 198, 289.0, 8, 40)
extrude('格栅麻布底衬', _r_cloth_base, cloth_poly, 5.0, (0, -91.0, 0), 'Y', .4)

warp_paths = []
weft_paths = []
xv = -100.5
while xv <= 100.6:
    rr = 1.0 - (xv / 102.5) ** 2
    ztop = 198.0 + 88.0 * sqrt(max(0.0, rr)) - 1.2
    if ztop > 131.0:
        warp_paths.append([(xv, -94.25, 129.0), (xv, -94.25, ztop)])
    xv += 3.1
zv = 130.5
while zv <= 285.0:
    if zv > 198.0:
        rr2 = 1.0 - ((zv - 198.0) / 88.0) ** 2
    else:
        rr2 = 1.0
    hwz = 102.5 * sqrt(max(0.0, rr2)) - 1.2
    if hwz > 6.0:
        weft_paths.append([(-hwz, -94.95, zv), (hwz, -94.95, zv)])
    zv += 3.1
r_curves('麻布经线 · 真几何织线', _r_flax, warp_paths, .76, 2)
r_curves('麻布纬线 · 真几何织线', _r_flax, weft_paths, .76, 2)

spoke_polys = []
for i in range(13):
    a = radians(11.0 + i * (158.0 / 12.0))
    ca, sa = cos(a), sin(a)
    oz0 = 209.0 - 198.0
    A = (ca / 103.0) ** 2 + (sa / 89.0) ** 2
    B = 2 * oz0 * sa / (89.0 ** 2)
    C = (oz0 / 89.0) ** 2 - 1.0
    t_end = (-B + sqrt(max(0.0, B * B - 4 * A * C))) / (2 * A) - 3.0
    t_start = 30.0
    if t_end > t_start + 8:
        nx, nz = -sa, ca
        p0 = (t_start * ca, 209.0 + t_start * sa)
        p1 = (t_end * ca, 209.0 + t_end * sa)
        spoke_polys.append([(p0[0] + nx * 2.9, p0[1] + nz * 2.9), (p1[0] + nx * 2.2, p1[1] + nz * 2.2), (p1[0] - nx * 2.2, p1[1] - nz * 2.2), (p0[0] - nx * 2.9, p0[1] - nz * 2.9)])
r_batch_prisms('日出放射木扇骨', _r_oak, spoke_polys, 2.2, (0, -97.4, 0), 'Y', .35)
box('格栅日出横档木线', _r_oak, (0, -97.4, 192.0), (196.0, 2.2, 5.0), .7)
disc('日出暖金圆盘', _r_sun, (0, -100.2, 209.0), 45.0, 3.4, 1.0, 'Y', 96)

mountain_poly = [(-96, 148), (-96, 174), (-62, 202), (-34, 215), (-2, 241), (24, 225), (46, 214), (96, 176), (96, 148)]
extrude('远山胡桃木雕轮廓', _r_walnut, mountain_poly, 3.2, (0, -103.9, 0), 'Y', .6)
snow_mtn_poly = [(-52, 212), (-32, 222), (-2, 242.2), (18, 228), (38, 217), (58, 207), (48, 199), (37, 209), (26, 203), (13, 215), (1, 207), (-11, 219), (-22, 208), (-34, 214), (-44, 203)]
extrude('远山奶油雪帽浮雕', _r_snow, snow_mtn_poly, 2.0, (0, -106.35, 0), 'Y', .45)

tree_specs = [
    ('左大雪松', -68.0, 128.0, 112.0, 38.0, 4, -106.8),
    ('中后小雪松', -2.0, 128.0, 65.0, 21.0, 3, -106.8),
    ('右大雪松', 68.0, 128.0, 106.0, 38.0, 4, -106.8),
    ('左前小松', -88.0, 128.0, 58.0, 14.0, 3, -113.0),
    ('左中松', -45.0, 128.0, 62.0, 16.0, 3, -113.0),
    ('右前细松', 19.0, 128.0, 48.0, 11.0, 3, -113.0),
    ('右中松', 48.0, 128.0, 57.0, 15.0, 3, -113.0),
]
for name, cx, zb, hh, hw0, nt, yc in tree_specs:
    wood_polys = []
    snow_polys = []
    if nt == 4:
        fracs = [.36, .57, .80, 1.0]
        hfs = [.20, .23, .25, .28]
    else:
        fracs = [.44, .74, 1.0]
        hfs = [.24, .28, .32]
    trunk_top = zb + hh * .24
    wood_polys.append([(cx - 3.6, zb), (cx + 3.6, zb), (cx + 2.3, trunk_top + 8), (cx - 2.3, trunk_top + 8)])
    for ti in range(nt):
        if ti == 0:
            apex_z = zb + hh
        else:
            apex_z = zb + hh * (1.0 - sum(hfs[:ti]) * .70)
        tier_h = hh * hfs[ti] * 1.45
        w_raw = hw0 * fracs[ti]
        z_bot_est = apex_z - tier_h
        lim_hw = r_inner_hw(min(z_bot_est + 3.0, 197.0)) - 2.5
        w_use = min(w_raw, max(6.0, lim_hw - abs(cx)))
        z_apex_use = min(apex_z, r_inner_hw(abs(cx) + w_use * .3) - 4.0)
        wood_polys.append(r_pine_tier_poly(cx, z_apex_use, w_use, tier_h))
        snow_polys.append(r_pine_snow_poly(cx, z_apex_use, w_use, tier_h, ti))
    y_woods = [yc + .3]
    y_snows = []
    for ti in range(nt):
        yw = yc - ti * .5
        y_woods.append(yw)
        wood_front = yw - 1.1
        y_snows.append(wood_front - .45)
    r_multilayer(name + ' · 胡桃木雕枝层', _r_walnut, wood_polys, y_woods, 2.2, .4)
    r_multilayer(name + ' · 枝头奶油积雪', _r_snow, snow_polys, y_snows, 1.5, .35)

drift_specs = [(-60.0, -121.2, 20.0), (2.0, -122.5, 23.0), (63.0, -123.8, 19.0)]
for idx, (dcx, dyc, rise) in enumerate(drift_specs):
    top_pts = []
    for k in range(33):
        u = k / 32.0
        xx = max(-99.0, min(99.0, dcx - 36 + 72 * u))
        zz = 129.5 + rise * (sin(pi * u) ** .78) + 2.0 * sin(3 * pi * u + idx)
        top_pts.append((xx, zz))
    poly = [(top_pts[0][0], 125.0)] + top_pts + [(top_pts[-1][0], 125.0)]
    clean = []
    for p in poly:
        if not clean or abs(p[0] - clean[-1][0]) + abs(p[1] - clean[-1][1]) > .05:
            clean.append(p)
    extrude('窗底起伏雪浪 %d' % (idx + 1), _r_snow, clean, 1.8, (0, dyc, 0), 'Y', .4)

group = newcoll('06 调谐台与琥珀刻度窗')
block('调谐控制台面木板', _r_wood_body, (0, -99.0, 83.0), (260.0, 14.0, 62.0), 7.0, 1.8)
tube('控制台顶沿铜线', rim, [(-126, -106.3, 112.2), (126, -106.3, 112.2)], .85, False)
tube('控制台底沿铜线', rim, [(-126, -106.3, 53.8), (126, -106.3, 53.8)], .85, False)
for sx in (-1, 1):
    block('控制台端头铜护角', rim, (sx * 126.5, -106.4, 83.0), (9.0, 46.0, 2.4), 2.0, .5, 'Y')
    for zz in (65.0, 101.0):
        oval('端头护角铆钉', gold, (sx * 126.5, -108.0, zz), (1.8, 1.0, 1.8), N=16, L=8)

DIAL_CZ = 82.0
r_frame('调谐窗黄铜外框', rim, roundrect(118, 42, 6, 10), roundrect(101, 27, 4, 10), 5.0, (0, -108.5, DIAL_CZ), 'Y', .7)
r_frame('调谐窗内金细框', gold, roundrect(104.5, 30.5, 4.8, 10), roundrect(101, 27, 4, 10), 1.4, (0, -110.8, DIAL_CZ), 'Y', .25)
box('调谐窗深棕底衬边', drk, (0, -106.7, DIAL_CZ), (104.0, 1.6, 30.0), .6)
box('调谐琥珀发光窗片', _r_amber, (0, -107.1, DIAL_CZ), (101.0, 2.2, 27.0), .5)

tick_polys = []
z_base = DIAL_CZ - 5.0
for i in range(31):
    tx = -45.0 + i * 3.0
    if i % 5 == 0:
        up, dn, tw = 13.5, 4.0, 1.05
    elif i % 2 == 0:
        up, dn, tw = 10.0, 3.0, .85
    else:
        up, dn, tw = 6.8, 2.2, .72
    tick_polys.append([(tx - tw * .5, z_base - dn), (tx + tw * .5, z_base - dn), (tx + tw * .5, z_base + up), (tx - tw * .5, z_base + up)])
tick_polys.append([(-47.5, z_base - .55), (47.5, z_base - .55), (47.5, z_base + .55), (-47.5, z_base + .55)])
for i in range(15):
    tx = -42.0 + i * 6.0
    tick_polys.append([(tx - .7, z_base - 6.8), (tx + .7, z_base - 6.8), (tx + .7, z_base - 5.4), (tx - .7, z_base - 5.4)])
r_batch_prisms('调谐频率刻度与基线', drk, tick_polys, .6, (0, -108.35, 0), 'Y', 0)

needle_poly = [(15.0, DIAL_CZ - 9.0), (18.6, DIAL_CZ - 9.0), (17.2, DIAL_CZ + 12.2), (16.6, DIAL_CZ + 12.2)]
extrude('调谐红色指针', red, needle_poly, 1.6, (0, -109.1, 0), 'Y', .18)

for sx in (-1, 1):
    for sz in (-1, 1):
        disc('调谐框角部螺丝', rim, (sx * 53.0, -111.0, DIAL_CZ + sz * 16.2), 3.1, 2.0, .55, 'Y', 28)
        box('调谐框螺丝一字槽', drk, (sx * 53.0, -112.05, DIAL_CZ + sz * 16.2), (4.2, .4, .75), .12, (0, radians(24 * sx + 18 * sz), 0))

knob_specs = []
for sx in (-1, 1):
    kx, kz = sx * 92.0, 82.0
    label = '左' if sx < 0 else '右'
    r_revolve('旋钮固定底座铜盘 · ' + label, ox, (kx, -106.0, kz), [(20.0, 0), (29.6, 0), (30.2, 1.0), (30.2, 3.0), (28.8, 4.2), (21.0, 4.2), (20.0, 3.4)], 80, (pi / 2, 0, 0))
    rot_coll = newcoll('06' + ('b' if sx < 0 else 'c') + ' ' + label + '旋钮旋转从动件')
    old_g = group
    group = rot_coll
    r_revolve('旋钮滚花铜鼓身 · ' + label, ox, (kx, -106.0, kz), [(20.5, 3.5), (27.2, 3.5), (28.0, 4.5), (28.0, 14.5), (27.2, 16.0), (20.5, 16.0)], 80, (pi / 2, 0, 0))

    knurl = []
    r_in, r_out = 21.2, 27.2
    for ang_deg in (45.0, -45.0):
        a = radians(ang_deg)
        dx, dz = cos(a), sin(a)
        nx, nz = -dz, dx
        cc = -26.0
        while cc <= 26.01:
            if abs(cc) < r_out:
                tm = sqrt(r_out * r_out - cc * cc)
                t0 = sqrt(max(0.0, r_in * r_in - cc * cc))
                for lo, hi in ((-tm, -t0), (t0, tm)):
                    if hi - lo > 1.4:
                        p_a = (kx + cc * nx + lo * dx, -122.28, kz + cc * nz + lo * dz)
                        p_b = (kx + cc * nx + hi * dx, -122.28, kz + cc * nz + hi * dz)
                        knurl.append([p_a, p_b])
            cc += 2.7
    r_curves('旋钮菱形滚花网纹 · ' + label, gold, knurl, .38, 1)

    side_ribs = []
    for k in range(36):
        a = 2 * pi * k / 36
        side_ribs.append([(kx + 28.05 * cos(a), -110.6, kz + 28.05 * sin(a)), (kx + 28.05 * cos(a), -120.4, kz + 28.05 * sin(a))])
    r_curves('旋钮鼓身直纹 · ' + label, rim, side_ribs, .42, 1)

    r_revolve('旋钮抛光铜内圈 · ' + label, rim, (kx, -106.0, kz), [(18.8, 14.5), (23.0, 14.5), (23.6, 15.4), (23.6, 17.6), (22.6, 18.8), (19.2, 18.8), (18.8, 17.8)], 80, (pi / 2, 0, 0))
    dome_prof = [(0.2, 14.6), (18.5, 14.6), (18.9, 16.4), (18.2, 19.6), (15.8, 22.6), (11.4, 25.0), (6.0, 26.6), (0.2, 27.2)]
    lathe('酒红珐琅圆顶钮心 · ' + label, _r_knob_red, (kx, -106.0, kz), dome_prof, 72, (pi / 2, 0, 0))
    rot_parts = list(rot_coll.objects)
    group = old_g
    knob_specs.append((sx, kx, kz, rot_parts))

group = newcoll('07 背部木质检修壳')
box('后背板下段木板', _r_wood_body, (0, 94.0, 60.0), (248, 6, 16), 1.0)
rear_arch_curve = tread(bez([(-126, 246), (-118, 278), (-60, 296), (0, 296.5)], 24))
rear_arch_curve += [(-x, z) for x, z in reversed(rear_arch_curve[:-1])]
rear_upper_poly = [(-126, 195), (-126, rear_arch_curve[0][1])] + rear_arch_curve[1:] + [(126, 195)]
extrude('后背板上拱木板', _r_wood_body, rear_upper_poly, 6.0, (0, 94.0, 0), 'Y', 1.2)
box('后背板左立板', _r_wood_body, (-102.0, 94.0, 131.5), (52.0, 6.0, 127.0), 1.2)
box('后背板右立板', _r_wood_body, (86.0, 94.0, 131.5), (84.0, 6.0, 127.0), 1.2)
box('检修口内暗衬', _r_louver_dark, (-16.0, 80.0, 131.5), (124.0, 3.0, 132.0), 1.0)

rear_seams = []
for xx in (-104, -78, -52, 64, 92):
    ztop = r_interp_z(rear_arch_curve, xx) - 5.0
    rear_seams.append([(xx, 97.2, 199.0), (xx, 97.2, ztop)])
for xx in (-90, -45, 0, 45, 90):
    rear_seams.append([(xx, 97.2, 53.0), (xx, 97.2, 66.0)])
r_curves('后背板木板接缝线', drk, rear_seams, .55, 1)

for j in range(3):
    zz = 218.0 + j * 15.0
    hw_slot = 72.0 - j * 6.0
    block('后背装饰凹槽铜唇', ox, (0, 97.4, zz), (hw_slot * 2 + 8, 9.0, 2.0), 3.0, .5, 'Y')
    block('后背凹槽暗面', _r_louver_dark, (0, 98.1, zz), (hw_slot * 2, 8.0, 1.8), 2.5, .4, 'Y')

for zz in (92.0, 170.0):
    box('后铰链固定铜叶', rim, (50.0, 99.15, zz), (13.0, 4.7, 20.0), .6)
    for zseg in (zz - 6.5, zz + 6.5):
        disc('后铰链外轴节', ox, (45.5, 101.0, zseg), 4.4, 5.5, .7, 'Z', 32)

hatch_coll = newcoll('07b 后盖检修门从动件')
old_g = group
group = hatch_coll
block('木质后检修门', _r_wood_body, (-16.0, 100.8, 131.5), (121.6, 6.4, 128.6), 6.0, 1.2)
block('后检修门凸起内板', _r_oak, (-16.0, 104.5, 131.5), (100.0, 1.6, 106.0), 5.0, .6)
r_frame('后检修门黄铜内框', rim, roundrect(110, 116, 5, 8), roundrect(103, 109, 3.5, 8), 1.6, (-16.0, 105.0, 131.5), 'Y', .35)
for dx in (-52.0, 20.0):
    for zz in (77.0, 186.0):
        disc('后检修门螺丝', rim, (dx, 104.8, zz), 3.0, 2.0, .5, 'Y', 28)
        box('后检修门螺丝槽', drk, (dx, 105.85, zz), (4.0, .4, .7), .1)
block('后检修门黄铜拉手座', rim, (-63.0, 105.1, 131.5), (12.0, 24.0, 2.6), 2.5, .5, 'Y')
tube('后检修门小铜拉手', rim, [(-63.0, 106.4, 141.0), (-63.0, 111.5, 139.0), (-63.0, 112.0, 124.0), (-63.0, 106.4, 122.0)], 2.0, False)
for zz in (92.0, 170.0):
    disc('后铰链中轴节', rim, (45.5, 101.0, zz), 4.4, 7.0, .6, 'Z', 32)
    box('后铰链随门铜叶', rim, (39.5, 105.0, zz), (12.0, 2.0, 13.0), .5)
block('后检修门铜铭牌', gold, (-16.0, 105.7, 151.0), (48.0, 18.0, 1.4), 3.0, .3, 'Y')
tube('铭牌菱形刻线', ox, [(-16.0, 106.5, 157.0), (-5.0, 106.5, 151.0), (-16.0, 106.5, 145.0), (-27.0, 106.5, 151.0)], .55, True)
hatch_parts = list(hatch_coll.objects)
group = old_g

side_handle_parts = {-1: [], 1: []}
for sx in (-1, 1):
    hc = newcoll('02b 侧提梁从动件 · ' + ('左' if sx < 0 else '右'))
    old_g = group
    group = hc
    ring('侧提梁转动铜耳环', rim, (sx * 137.5, -15.5, 212.0), 5.2, 2.0, 'Y', 40)
    ring('侧提梁转动铜耳环', rim, (sx * 137.5, 15.5, 212.0), 5.2, 2.0, 'Y', 40)
    l_seg = bez([(sx * 143.0, -15.5, 209.0), (sx * 150.0, -16.0, 204.0), (sx * 151.0, -10.0, 189.0), (sx * 150.0, 0.0, 189.0)], 20)
    r_seg = bez([(sx * 150.0, 0.0, 189.0), (sx * 151.0, 10.0, 189.0), (sx * 150.0, 16.0, 204.0), (sx * 143.0, 15.5, 209.0)], 20)
    full3d = [tuple(p) for p in l_seg] + [tuple(p) for p in r_seg[1:]]
    tube('侧提梁 U 形黄铜弯杆', rim, full3d, 3.8, False, None, 4)
    for yy in (-8.5, 8.5):
        disc('提梁横把铜箍套', gold, (sx * 150.0, yy, 189.0), 4.9, 3.2, .6, 'Y', 36)
    side_handle_parts[sx] = list(hc.objects)
    group = old_g

ctrl_coll = newcoll('00 可动件 · 松林日出收音机')
old_g = group
group = ctrl_coll
for sx, kx, kz, parts in knob_specs:
    label = '左' if sx < 0 else '右'
    kp = r_pivot(label + '旋钮枢轴 · 绕 Y 旋转', (kx, -106.0, kz), 34)
    kp.lock_location = (True, True, True)
    kp.lock_rotation = (True, False, True)
    kp.lock_scale = (True, True, True)
    kp['axis'] = 'Y'
    kp['note'] = label + '侧独立旋钮，连滚花圈与珐琅钮心整组绕本地 Y 轴转动。'
    r_attach(parts, kp)

for sx in (-1, 1):
    label = '左' if sx < 0 else '右'
    hp = r_pivot(label + '侧提梁枢轴 · 绕 Y 摆动', (sx * 137.5, 0.0, 212.0), 24)
    hp.lock_location = (True, True, True)
    hp.lock_rotation = (True, False, True)
    hp.lock_scale = (True, True, True)
    hp['axis'] = 'Y'
    r_attach(side_handle_parts[sx], hp)
    r_rot_limit(hp, 'Y', -80.0, 80.0)

rear_piv = r_pivot('箱体后盖枢轴 · 绕 Z 开合', (45.5, 101.0, 131.5), 62)
rear_piv.lock_location = (True, True, True)
rear_piv.lock_rotation = (True, True, False)
rear_piv.lock_scale = (True, True, True)
rear_piv['axis'] = 'Z'
rear_piv['closed_rotation_z_rad'] = 0.0
r_attach(hatch_parts, rear_piv)
r_rot_limit(rear_piv, 'Z', -105.0, 0.0)
rear_piv['open_angle_deg'] = -105.0
group = old_g
