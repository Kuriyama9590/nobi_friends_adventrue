extends RefCounted
## 28 位街坊的冬装头部配饰（纯表现层，只调用批次建模器的 box/soft/ball/cyl/cone/rod）。
## b.frame 已对齐头部原点，+Y 向上、+Z 朝脸前方，尺寸为未乘 k 的局部尺度。
## 头部近似椭球：中心 (0,.07,0)，半径 (.83,.65,.755)，顶 .72，底 -.58。
## 正面眼鼻口禁区 |x|<.47 且 -.32<y<.22 全程留空，不改动毛色、五官与动作。

const HX := 0.83
const HY := 0.65
const HZ := 0.755
const HCY := 0.07

static func build(b, index: int) -> void:
    if index < 0 or index >= 28:
        return
    if index == 0:
        _look_00(b)
    elif index == 1:
        _look_01(b)
    elif index == 2:
        _look_02(b)
    elif index == 3:
        _look_03(b)
    elif index == 4:
        _look_04(b)
    elif index == 5:
        _look_05(b)
    elif index == 6:
        _look_06(b)
    elif index == 7:
        _look_07(b)
    elif index == 8:
        _look_08(b)
    elif index == 9:
        _look_09(b)
    elif index == 10:
        _look_10(b)
    elif index == 11:
        _look_11(b)
    elif index == 12:
        _look_12(b)
    elif index == 13:
        _look_13(b)
    elif index == 14:
        _look_14(b)
    elif index == 15:
        _look_15(b)
    elif index == 16:
        _look_16(b)
    elif index == 17:
        _look_17(b)
    elif index == 18:
        _look_18(b)
    elif index == 19:
        _look_19(b)
    elif index == 20:
        _look_20(b)
    elif index == 21:
        _look_21(b)
    elif index == 22:
        _look_22(b)
    elif index == 23:
        _look_23(b)
    elif index == 24:
        _look_24(b)
    elif index == 25:
        _look_25(b)
    elif index == 26:
        _look_26(b)
    elif index == 27:
        _look_27(b)

# ---------- 基础曲面与局部坐标工具 ----------

static func _nrm(p: Vector3) -> Vector3:
    return Vector3(p.x / (HX * HX), (p.y - HCY) / (HY * HY), p.z / (HZ * HZ)).normalized()

static func _z_at(x: float, y: float, front: bool = true) -> float:
    var q = maxf(0.0, 1.0 - (x * x) / (HX * HX) - ((y - HCY) * (y - HCY)) / (HY * HY))
    var s = sqrt(q)
    return HZ * s if front else -HZ * s

static func _surf_dir(d: Vector3, out: float = 0.0) -> Vector3:
    var n = d.normalized()
    var k = sqrt((n.x * n.x) / (HX * HX) + (n.y * n.y) / (HY * HY) + (n.z * n.z) / (HZ * HZ))
    var p = Vector3(0.0, HCY, 0.0) + n * (1.0 / k)
    return p + _nrm(p) * out

static func _basis_up(n: Vector3) -> Basis:
    var z = n.normalized()
    var ref = Vector3(0.0, 0.0, -1.0) if absf(z.dot(Vector3(0.0, 1.0, 0.0))) > 0.93 else Vector3(0.0, 1.0, 0.0)
    var y = (ref - z * ref.dot(z)).normalized()
    var x = y.cross(z).normalized()
    return Basis(x, y, z)

static func _frame_at(x: float, y: float, front: bool = true, roll: float = 0.0) -> Array:
    var z = _z_at(x, y, front)
    var n = _nrm(Vector3(x, y, z))
    var o = Vector3(x, y, z) + n * 0.012
    var rot = _basis_up(n)
    return [o, rot * Basis(Vector3(0.0, 0.0, 1.0), roll)]

static func _box(b, o: Vector3, r: Basis, p: Vector3, s: Vector3, col: String, lr: Basis = Basis.IDENTITY) -> void:
    b.box(o + r * p, s, col, r * lr)

static func _soft(b, o: Vector3, r: Basis, p: Vector3, s: Vector3, col: String, lr: Basis = Basis.IDENTITY) -> void:
    b.soft(o + r * p, s, col, r * lr)

static func _ball(b, o: Vector3, r: Basis, p: Vector3, s: Vector3, col: String) -> void:
    b.ball(o + r * p, s, col, r)

static func _cyl(b, o: Vector3, r: Basis, p: Vector3, s: Vector3, col: String, lr: Basis = Basis.IDENTITY) -> void:
    b.cyl(o + r * p, s, col, r * lr)

static func _cone(b, o: Vector3, r: Basis, p: Vector3, s: Vector3, col: String, lr: Basis = Basis.IDENTITY) -> void:
    b.cone(o + r * p, s, col, r * lr)

static func _chain(b, pts: Array, rad: float, col: String, closed: bool = false) -> void:
    var n = pts.size()
    var cnt = n if closed else n - 1
    for i in range(cnt):
        b.rod(pts[i], pts[(i + 1) % n], rad, col)

# 局部水平环（soft 圆角段）组成帽箍/翻边，segs 个零件
static func _ring(b, o: Vector3, r: Basis, rx: float, rz: float, y_tilt: float, h: float, thick: float, col: String, segs: int) -> void:
    var seg_len = TAU * sqrt(rx * rx + rz * rz) * 0.5 / segs * 1.26
    for i in range(segs):
        var a = TAU * (i + 0.5) / segs
        var lp = Vector3(rx * cos(a), y_tilt * sin(a), rz * sin(a))
        var zb = (r * Vector3(cos(a), 0.0, sin(a))).normalized()
        var yb = (r * Vector3(0.0, 1.0, 0.0)).normalized()
        var xb = yb.cross(zb).normalized()
        b.soft(o + r * lp, Vector3(seg_len, h, thick), col, Basis(xb, yb, zb))

# 局部水平细环（rod 嵌边），n 根圆棒
static func _ring_rods(b, o: Vector3, r: Basis, rx: float, rz: float, y_local: float, n: int, rad: float, col: String) -> void:
    var pts = []
    for i in range(n):
        var a = TAU * i / n
        pts.append(o + r * Vector3(rx * cos(a), y_local, rz * sin(a)))
    _chain(b, pts, rad, col, true)

# 竖直平面椭圆环（镜框圆环等），n 根圆棒
static func _loop(b, o: Vector3, r: Basis, rx: float, ry: float, zl: float, n: int, rad: float, col: String) -> void:
    var pts = []
    for i in range(n):
        var a = TAU * i / n
        pts.append(o + r * Vector3(rx * cos(a), ry * sin(a), zl))
    _chain(b, pts, rad, col, true)

# 额头到后脑顶部的拱形软垫发箍，返回中心线点列以便加嵌边
static func _arch_band(b, z: float, half_w: float, thick: float, width: float, col: String, segs: int, sink: float = 0.018) -> Array:
    var lift = thick * 0.5 - sink
    var pts = _arch_pts(z, half_w, lift, segs)
    for i in range(segs):
        var a: Vector3 = pts[i]
        var c: Vector3 = pts[i + 1]
        var t = (c - a).normalized()
        var yv = Vector3(-t.y, t.x, 0.0).normalized()
        b.soft((a + c) * 0.5, Vector3((c - a).length() * 1.12, thick, width), col, Basis(t, yv, Vector3(0.0, 0.0, 1.0)))
    return pts

static func _arch_pts(z: float, half_w: float, lift: float, segs: int) -> Array:
    var pts = []
    for i in range(segs + 1):
        var x = -half_w + 2.0 * half_w * i / segs
        var q = maxf(0.0, 1.0 - (x * x) / (HX * HX) - (z * z) / (HZ * HZ))
        var y = HCY + HY * sqrt(q) + lift
        pts.append(Vector3(x, y, z))
    return pts

static func _arch_y(x: float, z: float, lift: float) -> float:
    var q = maxf(0.0, 1.0 - (x * x) / (HX * HX) - (z * z) / (HZ * HZ))
    return HCY + HY * sqrt(q) + lift

# 织物蝴蝶结：结心 + 双翅 + 双飘带，共 5 件
static func _bow_knot(b, o: Vector3, r: Basis, c: Vector3, sc: float, col: String, knot_col: String) -> void:
    _ball(b, o, r, c, Vector3(0.10, 0.10, 0.09) * sc, knot_col)
    _soft(b, o, r, c + Vector3(-0.10, 0.02, 0.0) * sc, Vector3(0.19, 0.11, 0.06) * sc, col, Basis(Vector3(0.0, 0.0, 1.0), 0.34))
    _soft(b, o, r, c + Vector3(0.10, 0.02, 0.0) * sc, Vector3(0.19, 0.11, 0.06) * sc, col, Basis(Vector3(0.0, 0.0, 1.0), -0.34))

static func _bow(b, o: Vector3, r: Basis, c: Vector3, sc: float, col: String, knot_col: String) -> void:
    _ball(b, o, r, c, Vector3(0.10, 0.10, 0.10) * sc, knot_col)
    _soft(b, o, r, c + Vector3(-0.10, 0.02, 0.0) * sc, Vector3(0.20, 0.12, 0.07) * sc, col, Basis(Vector3(0.0, 0.0, 1.0), 0.34))
    _soft(b, o, r, c + Vector3(0.10, 0.02, 0.0) * sc, Vector3(0.20, 0.12, 0.07) * sc, col, Basis(Vector3(0.0, 0.0, 1.0), -0.34))
    _rod_pair(b, o, r, c + Vector3(-0.03, -0.02, -0.01) * sc, c + Vector3(-0.11, -0.19, -0.01) * sc, 0.022 * sc, col)
    _rod_pair(b, o, r, c + Vector3(0.03, -0.02, -0.01) * sc, c + Vector3(0.11, -0.19, -0.01) * sc, 0.022 * sc, col)

static func _rod_pair(b, o: Vector3, r: Basis, a: Vector3, c: Vector3, rad: float, col: String) -> void:
    b.rod(o + r * a, o + r * c, rad, col)

# 头面贴合小布托：底托嵌入绒毛 .02，正面朝外；附金属夹边与小铆钉，共 3 件
static func _pin_base(b, o: Vector3, r: Basis, w: float, h: float, col: String, round_back: bool = false) -> void:
    if round_back:
        _ball(b, o, r, Vector3(0.0, 0.0, -0.004), Vector3(w, h, 0.055), col)
    else:
        _soft(b, o, r, Vector3(0.0, 0.0, -0.004), Vector3(w, h, 0.055), col)
    _box(b, o, r, Vector3(0.0, -h * 0.44, 0.016), Vector3(w * 0.52, 0.026, 0.028), "mD2B46C")
    _ball(b, o, r, Vector3(0.0, h * 0.43, 0.022), Vector3(0.036, 0.036, 0.028), "mD2B46C")

# 按方向在头面贴软布片（内面嵌入 .03），用于针织兜帽与头巾布面
static func _patch_dir(b, d: Vector3, w: float, h: float, thick: float, col: String, roll: float = 0.0) -> void:
    var o = _surf_dir(d, thick * 0.5 - 0.03)
    var r = _basis_up(_nrm(o))
    b.soft(o, Vector3(w, h, thick), col, r * Basis(Vector3(0.0, 0.0, 1.0), roll))

# ---------- 可复用帽型/配饰骨架 ----------

# 画家贝雷基础 18 件：帽箍 10 + 织物嵌边 6 + 帽冠 1 + 帽柄 1
static func _beret_base(b, crown_col: String, band_col: String, pipe_col: String, tz: float, tx: float, rx: float = 0.40) -> Array:
    var o = Vector3(0.0, 0.68, -0.02)
    var r = Basis(Vector3(0.0, 0.0, 1.0), tz) * Basis(Vector3(1.0, 0.0, 0.0), tx)
    _ring(b, o, r, rx, 0.45, 0.0, 0.14, 0.11, band_col, 10)
    _ring_rods(b, o, r, rx + 0.015, 0.465, 0.03, 6, 0.021, pipe_col)
    _ball(b, o, r, Vector3(-0.02, 0.13, -0.01), Vector3(1.12, 0.32, 1.08), crown_col)
    _cyl(b, o, r, Vector3(-0.04, 0.30, -0.01), Vector3(0.11, 0.07, 0.11), band_col)
    return [o, r]

# 圆润毛线帽基础 3 件：椭球翻边帽箍 + 椭球帽冠 + 圆绒球，无折段硬角
static func _round_knit_hat(b, body_col: String, cuff_col: String, pom_col: String) -> void:
    b.ball(Vector3(0.0, 0.63, -0.02), Vector3(1.02, 0.23, 1.08), cuff_col)
    b.ball(Vector3(0.0, 0.83, -0.03), Vector3(0.98, 0.52, 1.06), body_col)
    b.ball(Vector3(0.0, 1.15, -0.03), Vector3(0.34, 0.34, 0.34), pom_col)

# 在帽冠椭球表面嵌圆绒提花点（半嵌半露，贴合帽面）
static func _hat_dot(b, c: Vector3, rr: Vector3, x: float, y: float, col: String, front: bool, sz: float = 0.062) -> void:
    var dx = (x - c.x) / rr.x
    var dy = (y - c.y) / rr.y
    var q = maxf(0.0, 1.0 - dx * dx - dy * dy)
    var z = c.z + (rr.z * sqrt(q) if front else -rr.z * sqrt(q))
    b.ball(Vector3(x, y, z), Vector3(sz, sz, sz * 0.8), col)

# 帽箍前后段的圆针织竖纹豆粒（只排在双耳之间，避开两侧圆耳）
static func _cuff_ribs(b, c: Vector3, rr: Vector3, angles: Array, col: String) -> void:
    for deg in angles:
        var a = deg * PI / 180.0
        var p = Vector3(c.x + rr.x * cos(a) * 0.97, c.y, c.z + rr.z * sin(a) * 0.97)
        b.ball(p, Vector3(0.06, 0.135, 0.06), col)

# 圆润耳罩基础 20 件：贴头低拱软带 8 段 soft + 前缘细嵌边 6 + 双侧圆润椭球耳包与外盖与扣 6 球
static func _earmuff_base(b, band_col: String, cup_col: String, cap_col: String, pipe_col: String, cup_x: float, cup_scale: float) -> void:
    var rx = cup_x + 0.02
    var ry = 0.275
    var cy = 0.495
    var pts = []
    for i in range(9):
        var a = PI - PI * i / 8.0
        pts.append(Vector3(rx * cos(a), cy + ry * sin(a), -0.045))
    for i in range(8):
        var pa: Vector3 = pts[i]
        var pc: Vector3 = pts[i + 1]
        var t = (pc - pa).normalized()
        var yv = Vector3(-t.y, t.x, 0.0).normalized()
        b.soft((pa + pc) * 0.5, Vector3((pc - pa).length() * 1.14, 0.11, 0.14), band_col, Basis(t, yv, Vector3(0.0, 0.0, 1.0)))
    var pipe_pts = []
    for i in range(7):
        var ap = PI * (0.86 - 0.72 * i / 6.0)
        pipe_pts.append(Vector3(rx * cos(ap), cy + ry * sin(ap), 0.008))
    _chain(b, pipe_pts, 0.018, pipe_col)
    for s in [-1.0, 1.0]:
        b.ball(Vector3(s * cup_x, 0.46, -0.045), Vector3(0.26, 0.54 * cup_scale, 0.54 * cup_scale), cup_col)
        b.ball(Vector3(s * (cup_x + 0.10), 0.46, -0.045), Vector3(0.16, 0.40 * cup_scale, 0.40 * cup_scale), cap_col)
        b.ball(Vector3(s * (cup_x + 0.175), 0.46, -0.045), Vector3(0.05, 0.11, 0.11), band_col)

# 圆润针织包头基础 25 件：8 个椭球拼出饱满柔软帽壳（无方框）+ 17 段圆绳滚边沿脸周头形贴合
static func _hood_base(b, main_col: String, trim_col: String, accent_col: String) -> void:
    b.ball(Vector3(0.0, 0.65, -0.18), Vector3(1.42, 0.64, 1.22), main_col)
    b.ball(Vector3(0.0, 0.48, -0.50), Vector3(1.24, 0.50, 0.50), main_col)
    b.ball(Vector3(0.0, -0.46, -0.42), Vector3(0.92, 0.26, 0.50), main_col)
    b.ball(Vector3(0.0, -0.48, 0.08), Vector3(1.06, 0.24, 0.70), main_col)
    for s in [-1.0, 1.0]:
        b.ball(Vector3(s * 0.74, 0.18, -0.12), Vector3(0.52, 1.08, 1.12), main_col)
        b.ball(Vector3(s * 0.65, -0.34, -0.20), Vector3(0.34, 0.42, 0.56), main_col)
    var p2 = [Vector2(-0.12, 0.66), Vector2(0.12, 0.66), Vector2(0.32, 0.62), Vector2(0.50, 0.51), Vector2(0.60, 0.33), Vector2(0.65, 0.10), Vector2(0.65, -0.14), Vector2(0.59, -0.37), Vector2(0.40, -0.50), Vector2(0.0, -0.55), Vector2(-0.40, -0.50), Vector2(-0.59, -0.37), Vector2(-0.65, -0.14), Vector2(-0.65, 0.10), Vector2(-0.60, 0.33), Vector2(-0.50, 0.51), Vector2(-0.32, 0.62)]
    var pts = []
    for v in p2:
        pts.append(Vector3(v.x, v.y, _z_at(v.x, v.y) + 0.04))
    _chain(b, pts, 0.048, trim_col, true)

# 滑雪镜框基础（不含头带）：弯框 7 + 镜片 2 + 镜片高光 2 + 顶嵌边 5 + 鼻梁标 1 = 17 件
static func _goggle_frame(b, frame_col: String, lens_col: String, pipe_col: String, y_base: float) -> Array:
    var frame_pts = []
    var co = Vector3.ZERO
    var cr = Basis.IDENTITY
    for i in range(7):
        var x = -0.51 + 1.02 * i / 6.0
        var y = y_base + 0.04 * (1.0 - (x / 0.53) * (x / 0.53))
        var fr = _frame_at(x, y, true)
        if i == 3:
            co = fr[0]
            cr = fr[1]
        _soft(b, fr[0], fr[1], Vector3(0.0, 0.0, 0.045), Vector3(0.20, 0.29, 0.13), frame_col)
        frame_pts.append(Vector3(x, y + 0.145, _z_at(x, y + 0.145) + 0.085))
    for s in [-1.0, 1.0]:
        var lx = s * 0.26
        var ly = y_base + 0.035
        var fr2 = _frame_at(lx, ly, true)
        _soft(b, fr2[0], fr2[1], Vector3(0.0, 0.0, 0.115), Vector3(0.41, 0.20, 0.05), lens_col)
        _box(b, fr2[0], fr2[1], Vector3(-0.07, 0.045, 0.145), Vector3(0.11, 0.026, 0.016), "F5FAFF", Basis(Vector3(0.0, 0.0, 1.0), 0.45))
    var pipe_pts = []
    for i in range(6):
        var px = -0.48 + 0.96 * i / 5.0
        var py = y_base + 0.04 * (1.0 - (px / 0.53) * (px / 0.53)) + 0.145
        pipe_pts.append(Vector3(px, py, _z_at(px, py) + 0.085))
    _chain(b, pipe_pts, 0.022, pipe_col)
    _soft(b, co, cr, Vector3(0.0, -0.135, 0.11), Vector3(0.14, 0.05, 0.05), pipe_col)
    var end_r = _frame_at(0.51, y_base, true)
    var end_l = _frame_at(-0.51, y_base, true)
    return [end_l[0] + end_l[1] * Vector3(-0.08, 0.0, 0.04), end_r[0] + end_r[1] * Vector3(0.08, 0.0, 0.04)]

# 圆耳/垂耳雪镜贴头环绕带：10 段圆棒贴合头面并绕到后脑
static func _goggle_strap_wrap(b, strap_col: String, buckle_col: String, y_end: float, y_side: float, y_back: float) -> void:
    var pts = []
    var a0 = 0.92
    var span = PI - a0
    for i in range(9):
        var a = a0 + (TAU - 2.0 * a0) * i / 8.0
        var u = absf(a - PI) / span
        var y = y_side + (y_back - y_side) * (1.0 - u) + (y_end - y_back) * u * u
        var ky = sqrt(maxf(0.05, 1.0 - ((y - HCY) / HY) * ((y - HCY) / HY)))
        pts.append(Vector3(0.845 * ky * sin(a), y, 0.765 * ky * cos(a)))
    _chain(b, pts, 0.028, strap_col)
    b.box(pts[4], Vector3(0.15, 0.08, 0.065), buckle_col)

# 学究圆框镜基础 25 件：双圆环 16 + 鼻梁 1 + 镜腿 6 + 耳后软套 2
static func _spectacles(b, rim_col: String, temple_col: String, tip_col: String, rad_rim: float, y_c: float, rr: float) -> void:
    var zl = 0.045
    for s in [-1.0, 1.0]:
        var fr = _frame_at(s * 0.255, y_c, true)
        _loop(b, fr[0], fr[1], rr, rr, zl, 8, rad_rim, rim_col)
        var outer = fr[0] + fr[1] * Vector3(s * rr, 0.03, zl)
        var t1 = _surf_dir(Vector3(s * 1.0, y_c - 0.02, 0.62), 0.022)
        var tm = _surf_dir(Vector3(s * 1.0, y_c + 0.04, -0.08), 0.11)
        var t3 = _surf_dir(Vector3(s * 0.62, y_c + 0.06, -0.95), 0.02)
        _chain(b, [outer, t1, tm, t3], rad_rim * 0.78, temple_col)
        b.ball(t3, Vector3(0.05, 0.05, 0.05), tip_col)
    var fl = _frame_at(-0.255, y_c, true)
    var fr2 = _frame_at(0.255, y_c, true)
    b.rod(fl[0] + fl[1] * Vector3(rr, 0.04, zl), fr2[0] + fr2[1] * Vector3(-rr, 0.04, zl), rad_rim, rim_col)

# ---------- 28 位街坊各自造型 ----------

# 00 栗色小熊：莓红画家贝雷 + 侧插画笔 + 松绿滚边与背后蝴蝶结
static func _look_00(b) -> void:
    var res = _beret_base(b, "f9E4439", "f406E61", "fBFD9C4", 0.11, -0.10)
    var o: Vector3 = res[0]
    var r: Basis = res[1]
    var p0 = Vector3(0.42, 0.05, 0.14)
    var dir = Vector3(0.52, 0.854, 0.0)
    var rot_b = Basis(Vector3(0.0, 0.0, 1.0), -0.55)
    _rod_pair(b, o, r, p0 - dir * 0.11, p0 + dir * 0.18, 0.024, "pB9834F")
    _cyl(b, o, r, p0 + dir * 0.215, Vector3(0.056, 0.08, 0.056), "mC9A44E", rot_b)
    _cone(b, o, r, p0 + dir * 0.295, Vector3(0.062, 0.09, 0.062), "gE8B23C", rot_b)
    _bow(b, o, r, Vector3(0.0, 0.01, -0.53), 1.0, "f406E61", "f9E4439")

# 01 赤狐：耳后奶油细软绒头带 + 松绿嵌边 + 侧上大蝴蝶结
static func _look_01(b) -> void:
    var z = -0.26
    var thick = 0.12
    var width = 0.15
    var lift = thick * 0.5 - 0.018
    _arch_band(b, z, 0.60, thick, width, "fF6F2DC", 9)
    var ppts = _arch_pts(z + width * 0.5 - 0.012, 0.58, lift, 7)
    _chain(b, ppts, 0.018, "f4F8079")
    var by = _arch_y(0.34, z, lift) + thick * 0.5 + 0.03
    _bow(b, Vector3(0.34, by, z + 0.02), Basis(Vector3(1.0, 0.0, 0.0), -0.42), Vector3.ZERO, 1.0, "fD65A4B", "fBFD9C4")

# 02 三花猫：玳瑁粗圆框学究镜推到额头 + 奶白铆钉
static func _look_02(b) -> void:
    _spectacles(b, "p5C3A2C", "p6B4230", "f3E2E2E", 0.022, 0.50, 0.19)
    for s in [-1.0, 1.0]:
        var fr = _frame_at(s * 0.255, 0.50, true)
        _ball(b, fr[0], fr[1], Vector3(s * 0.15, 0.12, 0.05), Vector3(0.042, 0.042, 0.03), "fF2E5C4")

# 03 大熊猫：竹绿圆润绒耳罩（低拱贴头带）+ 前带竹叶 + 顶后红蝴蝶结
static func _look_03(b) -> void:
    _earmuff_base(b, "f4E7D64", "fF4EFE8", "f4E7D64", "fF4EFE8", 0.85, 0.96)
    var lx = -0.38
    var ly = 0.50 + 0.275 * sqrt(maxf(0.0, 1.0 - (lx / 0.87) * (lx / 0.87)))
    b.soft(Vector3(lx - 0.04, ly + 0.01, 0.026), Vector3(0.12, 0.045, 0.04), "f5B8F58", Basis(Vector3(0.0, 0.0, 1.0), 0.42))
    b.soft(Vector3(lx + 0.05, ly - 0.01, 0.026), Vector3(0.12, 0.045, 0.04), "f5B8F58", Basis(Vector3(0.0, 0.0, 1.0), -0.38))
    _bow(b, Vector3(0.0, 0.84, -0.11), Basis(Vector3(1.0, 0.0, 0.0), -0.42), Vector3.ZERO, 0.88, "fC6544B", "fF4EFE8")

# 04 垂耳犬：雾蓝波点围巾头套 + 下巴绒结飘带（全在禁区外）
static func _look_04(b) -> void:
    var main_col = "f4C6F8A"
    var dot_col = "fF6F2DC"
    var rim2 = [Vector2(-0.58, -0.36), Vector2(-0.64, 0.06), Vector2(-0.60, 0.25), Vector2(-0.34, 0.31), Vector2(0.0, 0.33), Vector2(0.34, 0.31), Vector2(0.60, 0.25), Vector2(0.64, 0.06), Vector2(0.58, -0.36)]
    var rpts = []
    for v in rim2:
        rpts.append(Vector3(v.x, v.y, _z_at(v.x, v.y) + 0.03))
    _chain(b, rpts, 0.03, "fBFD9C4")
    _patch_dir(b, Vector3(0.0, 1.0, -0.05), 0.58, 0.56, 0.10, main_col)
    _patch_dir(b, Vector3(0.55, 1.0, -0.1), 0.52, 0.52, 0.10, main_col)
    _patch_dir(b, Vector3(-0.55, 1.0, -0.1), 0.52, 0.52, 0.10, main_col)
    _patch_dir(b, Vector3(0.0, 1.0, -0.85), 0.56, 0.50, 0.10, main_col)
    _patch_dir(b, Vector3(1.12, -0.10, -0.85), 0.36, 0.42, 0.10, main_col)
    _patch_dir(b, Vector3(-1.12, -0.10, -0.85), 0.36, 0.42, 0.10, main_col)
    _patch_dir(b, Vector3(1.0, 0.05, -0.62), 0.36, 0.42, 0.10, main_col)
    _patch_dir(b, Vector3(-1.0, 0.05, -0.62), 0.36, 0.42, 0.10, main_col)
    b.ball(Vector3(-0.72, -0.25, 0.39), Vector3(0.19, 0.17, 0.16), main_col)
    b.soft(Vector3(-0.81, -0.41, 0.40), Vector3(0.10, 0.25, 0.06), main_col, Basis(Vector3(0.0, 0.0, 1.0), 0.28))
    b.soft(Vector3(-0.67, -0.43, 0.44), Vector3(0.09, 0.24, 0.06), main_col, Basis(Vector3(0.0, 0.0, 1.0), -0.20))
    var dots = [Vector3(0.0, 1.0, -0.05), Vector3(0.55, 1.0, -0.1), Vector3(-0.55, 1.0, -0.1), Vector3(0.0, 1.0, -0.85), Vector3(1.12, -0.10, -0.85), Vector3(-1.12, -0.10, -0.85), Vector3(1.0, 0.05, -0.62), Vector3(-1.0, 0.05, -0.62)]
    for d in dots:
        b.ball(_surf_dir(d, 0.066), Vector3(0.065, 0.065, 0.05), dot_col)

# 05 花栗鼠：圆头玩具感小鹿角 + 奶白耳前针织发箍 + 侧叶红果饰
static func _look_05(b) -> void:
    var z = 0.16
    var lift = 0.055 * 0.5 - 0.018
    _arch_band(b, z, 0.64, 0.11, 0.15, "fF6F2DC", 9)
    for s in [-1.0, 1.0]:
        var by = _arch_y(s * 0.38, z, lift) + 0.03
        var o = Vector3(0.0, 0.0, 0.0)
        var r = Basis.IDENTITY
        _rod_pair(b, o, r, Vector3(s * 0.38, by, z), Vector3(s * 0.46, 1.02, z - 0.01), 0.035, "wD9B985")
        _rod_pair(b, o, r, Vector3(s * 0.41, by + 0.14, z), Vector3(s * 0.29, by + 0.31, z + 0.01), 0.026, "wD9B985")
        _rod_pair(b, o, r, Vector3(s * 0.44, by + 0.22, z - 0.01), Vector3(s * 0.61, by + 0.33, z - 0.01), 0.024, "wD9B985")
        b.ball(Vector3(s * 0.46, 1.03, z - 0.01), Vector3(0.075, 0.075, 0.075), "wD9B985")
        b.ball(Vector3(s * 0.29, by + 0.32, z + 0.01), Vector3(0.062, 0.062, 0.062), "wD9B985")
        b.ball(Vector3(s * 0.62, by + 0.34, z - 0.01), Vector3(0.06, 0.06, 0.06), "wD9B985")
        b.cyl(Vector3(s * 0.38, by - 0.02, z), Vector3(0.11, 0.06, 0.11), "fAF4733")
    var lz = z + 0.075
    b.soft(Vector3(-0.19, _arch_y(-0.19, z, lift) + 0.03, lz), Vector3(0.12, 0.045, 0.03), "f4E7D64", Basis(Vector3(0.0, 0.0, 1.0), 0.45))
    b.soft(Vector3(-0.11, _arch_y(-0.11, z, lift) + 0.03, lz), Vector3(0.12, 0.045, 0.03), "f4E7D64", Basis(Vector3(0.0, 0.0, 1.0), -0.35))
    b.ball(Vector3(-0.17, _arch_y(-0.17, z, lift) + 0.055, lz + 0.012), Vector3(0.05, 0.05, 0.05), "gC93A3A")
    b.ball(Vector3(-0.12, _arch_y(-0.12, z, lift) + 0.055, lz + 0.012), Vector3(0.05, 0.05, 0.05), "gC93A3A")

# 06 栗色小熊：圆润松绿毛线帽（椭球帽箍帽冠）+ 芥末罗纹豆粒与绒球提花
static func _look_06(b) -> void:
    _round_knit_hat(b, "f3D6E60", "fBFD9C4", "fCE8E37")
    _cuff_ribs(b, Vector3(0.0, 0.63, -0.02), Vector3(0.51, 0.115, 0.54), [66, 78, 90, 102, 114, 246, 258, 270, 282, 294], "fCE8E37")
    var c = Vector3(0.0, 0.83, -0.03)
    var rr = Vector3(0.49, 0.26, 0.53)
    var dots = [Vector2(-0.20, 0.86), Vector2(0.0, 0.91), Vector2(0.20, 0.86), Vector2(-0.11, 0.78), Vector2(0.11, 0.78)]
    for d in dots:
        _hat_dot(b, c, rr, d.x, d.y, "fCE8E37", true)
        _hat_dot(b, c, rr, d.x, d.y, "fCE8E37", false)

# 07 赤狐：圆润玫瑰粉毛线帽（卡在尖耳之间、双尖耳外露）+ 奶白绒球与雪花绒点
static func _look_07(b) -> void:
    b.ball(Vector3(0.0, 0.67, -0.02), Vector3(0.80, 0.20, 0.98), "fF4EFE8")
    b.ball(Vector3(0.0, 0.81, -0.02), Vector3(0.92, 0.44, 1.04), "fC46B7B")
    b.ball(Vector3(0.0, 1.09, -0.02), Vector3(0.30, 0.30, 0.30), "fF4EFE8")
    var c = Vector3(0.0, 0.81, -0.02)
    var rr = Vector3(0.46, 0.22, 0.52)
    var pts7 = [Vector2(0.0, 0.81), Vector2(0.11, 0.81), Vector2(-0.11, 0.81), Vector2(0.055, 0.905), Vector2(-0.055, 0.905), Vector2(0.055, 0.715), Vector2(-0.055, 0.715)]
    for d in pts7:
        _hat_dot(b, c, rr, d.x, d.y, "fF4EFE8", true)
        _hat_dot(b, c, rr, d.x, d.y, "fF4EFE8", false)

# 08 三花猫：奶油框冰蓝片滑雪镜推到额头 + 珊瑚织带绕尖耳外至脑后扣
static func _look_08(b) -> void:
    var ends = _goggle_frame(b, "fF4EFE8", "g6FB3C4", "fCA6150", 0.51)
    var pr = [
        ends[1],
        _surf_dir(Vector3(0.95, 0.54, 0.62), 0.025),
        Vector3(0.83, 0.54, -0.02),
        _surf_dir(Vector3(0.86, 0.64, -0.72), 0.025),
        _surf_dir(Vector3(0.46, 0.66, -1.0), 0.025),
        _surf_dir(Vector3(0.0, 0.66, -1.0), 0.025)
    ]
    var pl = [Vector3(-pr[4].x, pr[4].y, pr[4].z), Vector3(-pr[3].x, pr[3].y, pr[3].z), Vector3(-pr[2].x, pr[2].y, pr[2].z), Vector3(-pr[1].x, pr[1].y, pr[1].z), ends[0]]
    var full = pr + pl
    _chain(b, full, 0.028, "fCA6150")
    var bp = pr[5] + Vector3(0.0, 0.0, -0.02)
    b.box(bp, Vector3(0.15, 0.08, 0.06), "mC9A44E")

# 09 大熊猫：圆润钢蓝毛线帽（椭球帽箍帽冠）+ 奶白雪花绒点与拼色绒球
static func _look_09(b) -> void:
    _round_knit_hat(b, "f577C96", "fF5E8D8", "f577C96")
    b.ball(Vector3(0.0, 1.28, -0.03), Vector3(0.18, 0.18, 0.18), "fF5E8D8")
    _cuff_ribs(b, Vector3(0.0, 0.63, -0.02), Vector3(0.51, 0.115, 0.54), [72, 90, 108, 252, 270, 288], "f577C96")
    var c = Vector3(0.0, 0.83, -0.03)
    var rr = Vector3(0.49, 0.26, 0.53)
    var pts7 = [Vector2(0.0, 0.83), Vector2(0.11, 0.83), Vector2(-0.11, 0.83), Vector2(0.055, 0.925), Vector2(-0.055, 0.925), Vector2(0.055, 0.735), Vector2(-0.055, 0.735)]
    for d in pts7:
        _hat_dot(b, c, rr, d.x, d.y, "fF5E8D8", true)
        _hat_dot(b, c, rr, d.x, d.y, "fF5E8D8", false)

# 10 垂耳犬：松绿宽发箍 + 小个子分叉鹿角与金铃 + 正面红结
static func _look_10(b) -> void:
    var z = 0.10
    var thick = 0.12
    var lift = thick * 0.5 - 0.018
    _arch_band(b, z, 0.66, thick, 0.16, "f406E61", 10)
    var o = Vector3(0.0, 0.0, 0.0)
    var r = Basis.IDENTITY
    for s in [-1.0, 1.0]:
        var by = _arch_y(s * 0.38, z, lift) + 0.03
        b.rod(Vector3(s * 0.38, by, z), Vector3(s * 0.47, 1.05, z), 0.033, "pD7B88E")
        b.rod(Vector3(s * 0.42, by + 0.17, z), Vector3(s * 0.28, by + 0.34, z + 0.01), 0.025, "pD7B88E")
        b.rod(Vector3(s * 0.45, by + 0.25, z), Vector3(s * 0.63, by + 0.34, z), 0.024, "pD7B88E")
        var cord_top = Vector3(s * 0.41, by + 0.06, z + 0.05)
        var bell_p = Vector3(s * 0.43, by - 0.04, z + 0.09)
        b.rod(cord_top, bell_p, 0.011, "fC6544B")
        b.ball(bell_p, Vector3(0.085, 0.085, 0.085), "mE0B84C")
    _bow(b, Vector3(0.0, _arch_y(0.0, z, lift) + 0.05, z + 0.08), Basis(Vector3(1.0, 0.0, 0.0), -0.35), Vector3.ZERO, 0.9, "fC6544B", "fBFD9C4")

# 11 花栗鼠：燕麦圆润耳罩（低拱贴头带、小耳包外移贴合）+ 豆沙粉芯与钩花
static func _look_11(b) -> void:
    var cx = 0.80
    _earmuff_base(b, "fD9BFA0", "fD9BFA0", "fC98A82", "fF6F2DC", cx, 0.85)
    var oR = Vector3(cx + 0.18, 0.46, -0.045)
    var rR = Basis(Vector3(0.0, 1.0, 0.0), PI * 0.5)
    for i in range(5):
        var a = TAU * i / 5.0
        _ball(b, oR, rR, Vector3(0.052 * cos(a), 0.052 * sin(a), 0.006), Vector3(0.062, 0.062, 0.035), "fF6F2DC")
    _ball(b, oR, rR, Vector3(0.0, 0.0, 0.012), Vector3(0.046, 0.046, 0.035), "gD9A44E")

# 12 栗色小熊：仅有橡果羊毛毡小别针（森林收集爱好）
static func _look_12(b) -> void:
    var fr = _frame_at(0.45, 0.55, true, -0.24)
    var o: Vector3 = fr[0]
    var r: Basis = fr[1]
    _pin_base(b, o, r, 0.34, 0.42, "f3E6252")
    _ball(b, o, r, Vector3(0.0, -0.03, 0.05), Vector3(0.21, 0.24, 0.10), "pC98E52")
    _ball(b, o, r, Vector3(0.0, -0.15, 0.05), Vector3(0.05, 0.05, 0.05), "p7B4B32")
    _soft(b, o, r, Vector3(0.0, 0.07, 0.065), Vector3(0.26, 0.10, 0.10), "p7B4B32")
    for x in [-0.07, 0.0, 0.07]:
        _rod_pair(b, o, r, Vector3(x - 0.03, 0.045, 0.118), Vector3(x + 0.03, 0.095, 0.118), 0.011, "pA5824F")
    _rod_pair(b, o, r, Vector3(0.0, 0.12, 0.07), Vector3(0.03, 0.20, 0.07), 0.02, "p7B4B32")
    _soft(b, o, r, Vector3(-0.12, 0.03, 0.04), Vector3(0.07, 0.19, 0.04), "f5E8A4B", Basis(Vector3(0.0, 0.0, 1.0), 0.55))
    _ball(b, o, r, Vector3(-0.12, -0.09, 0.05), Vector3(0.04, 0.04, 0.04), "mD9A84E")
    _ball(b, o, r, Vector3(0.12, -0.08, 0.05), Vector3(0.04, 0.04, 0.04), "mD9A84E")

# 13 赤狐：大雪花发卡 + 右侧迷你雪花发夹（一大一小对称点缀，仅发夹）
static func _look_13(b) -> void:
    var f1 = _frame_at(-0.44, 0.55, true, 0.18)
    var o1: Vector3 = f1[0]
    var r1: Basis = f1[1]
    _pin_base(b, o1, r1, 0.45, 0.45, "f577C96", true)
    _ball(b, o1, r1, Vector3(0.0, 0.0, 0.035), Vector3(0.085, 0.085, 0.06), "g8AD8D8")
    for i in range(6):
        var a = TAU * i / 6.0
        var e = Vector3(cos(a) * 0.25, sin(a) * 0.25, 0.035)
        _rod_pair(b, o1, r1, Vector3(0.0, 0.0, 0.035), e, 0.02, "fF6F5E8")
        _ball(b, o1, r1, e, Vector3(0.048, 0.048, 0.045), "fF6F5E8")
    var f2 = _frame_at(0.44, 0.55, true, -0.2)
    o1 = f2[0]
    r1 = f2[1]
    _pin_base(b, o1, r1, 0.30, 0.30, "f577C96", true)
    _ball(b, o1, r1, Vector3(0.0, 0.0, 0.032), Vector3(0.06, 0.06, 0.05), "g8AD8D8")
    for i in range(3):
        var a2 = PI * i / 3.0
        _rod_pair(b, o1, r1, Vector3(-cos(a2) * 0.12, -sin(a2) * 0.12, 0.03), Vector3(cos(a2) * 0.12, sin(a2) * 0.12, 0.03), 0.016, "fF6F5E8")

# 14 三花猫：梅子酒红画家贝雷 + 芥末滚边 + 侧挂毛线球与脑后皮标铜扣
static func _look_14(b) -> void:
    var res = _beret_base(b, "f963C4E", "fCE8E37", "fCE8E37", -0.12, -0.10, 0.36)
    var o: Vector3 = res[0]
    var r: Basis = res[1]
    _ball(b, o, r, Vector3(0.47, 0.08, 0.14), Vector3(0.18, 0.18, 0.18), "fF2E5C4")
    _rod_pair(b, o, r, Vector3(0.49, 0.14, 0.21), Vector3(0.40, 0.20, 0.18), 0.016, "fF2E5C4")
    _rod_pair(b, o, r, Vector3(0.44, 0.06, 0.23), Vector3(0.37, 0.11, 0.21), 0.014, "fC9A3B0")
    _rod_pair(b, o, r, Vector3(0.46, 0.01, 0.12), Vector3(0.38, 0.04, 0.20), 0.016, "fF2E5C4")
    _soft(b, o, r, Vector3(0.0, 0.0, -0.48), Vector3(0.20, 0.11, 0.05), "p7A4E32")
    for s in [-1.0, 1.0]:
        _ball(b, o, r, Vector3(s * 0.065, 0.0, -0.51), Vector3(0.032, 0.032, 0.03), "mD9A84E")

# 15 大熊猫：圆润莓红椭球拼接包头 + 奶白圆绳脸周 + 外侧熊猫耳贴与顶绒球
static func _look_15(b) -> void:
    _hood_base(b, "fB8454E", "fF5E8D8", "fF5E8D8")
    for s in [-1.0, 1.0]:
        b.ball(Vector3(s * 0.94, 0.50, -0.12), Vector3(0.10, 0.30, 0.30), "f3F3941")
    b.ball(Vector3(0.0, 1.04, -0.18), Vector3(0.26, 0.26, 0.26), "fF5E8D8")

# 16 垂耳犬：仅有姜饼人小别针（烘焙爱好，领巾呼应芥末围巾）
static func _look_16(b) -> void:
    var fr = _frame_at(-0.45, 0.55, true, 0.18)
    var o: Vector3 = fr[0]
    var r: Basis = fr[1]
    _pin_base(b, o, r, 0.36, 0.50, "fF2E5C4")
    var g = "pB9743C"
    _ball(b, o, r, Vector3(0.0, 0.12, 0.05), Vector3(0.19, 0.19, 0.08), g)
    _soft(b, o, r, Vector3(0.0, -0.04, 0.05), Vector3(0.19, 0.20, 0.075), g)
    _rod_pair(b, o, r, Vector3(-0.07, 0.03, 0.05), Vector3(-0.16, -0.01, 0.05), 0.04, g)
    _rod_pair(b, o, r, Vector3(0.07, 0.03, 0.05), Vector3(0.16, -0.01, 0.05), 0.04, g)
    _rod_pair(b, o, r, Vector3(-0.04, -0.11, 0.05), Vector3(-0.09, -0.20, 0.05), 0.042, g)
    _rod_pair(b, o, r, Vector3(0.04, -0.11, 0.05), Vector3(0.09, -0.20, 0.05), 0.042, g)
    _ball(b, o, r, Vector3(0.0, -0.03, 0.09), Vector3(0.034, 0.034, 0.03), "fF6F2DC")
    _ball(b, o, r, Vector3(0.0, -0.085, 0.09), Vector3(0.034, 0.034, 0.03), "fF6F2DC")
    _soft(b, o, r, Vector3(0.0, 0.035, 0.09), Vector3(0.17, 0.036, 0.035), "fCE8E37")
    _soft(b, o, r, Vector3(0.045, -0.005, 0.095), Vector3(0.036, 0.075, 0.03), "fCE8E37", Basis(Vector3(0.0, 0.0, 1.0), 0.3))
    _ball(b, o, r, Vector3(-0.038, 0.13, 0.088), Vector3(0.024, 0.024, 0.024), "p4A2B22")
    _ball(b, o, r, Vector3(0.038, 0.13, 0.088), Vector3(0.024, 0.024, 0.024), "p4A2B22")
    _rod_pair(b, o, r, Vector3(-0.035, 0.095, 0.088), Vector3(0.035, 0.095, 0.088), 0.009, "fF6F2DC")

# 17 花栗鼠：圆润焦糖榛果色椭球拼接包头 + 奶白圆绳脸周与后颈松绿小结
static func _look_17(b) -> void:
    _hood_base(b, "fC58B3E", "fF5E8D8", "fC58B3E")
    _bow_knot(b, Vector3(0.0, -0.45, -0.68), Basis(Vector3(0.0, 1.0, 0.0), PI), Vector3.ZERO, 0.85, "f4E7D64", "fC58B3E")

# 18 北街栗色小熊：松绿框琥珀金片滑雪镜推到额头 + 奶白织带与侧扣
static func _look_18(b) -> void:
    _goggle_frame(b, "f406E61", "gD99A3B", "fF5E8D8", 0.50)
    _goggle_strap_wrap(b, "fF5E8D8", "mC9A44E", 0.49, 0.27, 0.30)
    for s in [-1.0, 1.0]:
        var fr = _frame_at(s * 0.47, 0.53, true)
        _box(b, fr[0], fr[1], Vector3(0.0, 0.0, 0.11), Vector3(0.06, 0.09, 0.04), "mC9A44E")

# 19 北街花栗鼠：仅有迷你圣诞花环别针
static func _look_19(b) -> void:
    var fr = _frame_at(0.44, 0.55, true, -0.1)
    var o: Vector3 = fr[0]
    var r: Basis = fr[1]
    _pin_base(b, o, r, 0.42, 0.42, "fF5E8D8", true)
    for i in range(8):
        var a = TAU * i / 8.0
        var col = "f4E7D64" if i % 2 == 0 else "f3B6B48"
        _soft(b, o, r, Vector3(0.135 * cos(a), 0.135 * sin(a), 0.05), Vector3(0.10, 0.055, 0.045), col, Basis(Vector3(0.0, 0.0, 1.0), a + PI * 0.5))
    for i in range(4):
        var b_ang = TAU * (i + 0.35) / 4.0
        _ball(b, o, r, Vector3(0.135 * cos(b_ang), 0.135 * sin(b_ang), 0.072), Vector3(0.05, 0.05, 0.045), "gC43D35")
    _bow(b, o, r, Vector3(0.0, -0.14, 0.08), 0.48, "fC6544B", "fBFD9C4")

# 20 北街三花猫：蔓越莓奶油蝴蝶结小发夹一对
static func _look_20(b) -> void:
    for s in [-1.0, 1.0]:
        var fr = _frame_at(s * 0.44, 0.55, true, s * -0.28)
        var o: Vector3 = fr[0]
        var r: Basis = fr[1]
        _pin_base(b, o, r, 0.36, 0.25, "fF5E8D8")
        _bow(b, o, r, Vector3(0.0, 0.015, 0.055), 0.85, "fAB4350" if s < 0.0 else "fAB4350", "fBFD9C4")
        _ball(b, o, r, Vector3(0.0, 0.015, 0.102), Vector3(0.04, 0.04, 0.03), "gE8B83E")

# 21 北街垂耳犬：牛仔蓝框琥珀片滑雪镜推到额头 + 奶白带绕垂耳上方后扣
static func _look_21(b) -> void:
    _goggle_frame(b, "f365D81", "gD99A3B", "fCE8E37", 0.51)
    _goggle_strap_wrap(b, "fF5E8D8", "mC9A44E", 0.52, 0.60, 0.56)
    for s in [-1.0, 1.0]:
        var fr = _frame_at(s * 0.46, 0.55, true)
        _ball(b, fr[0], fr[1], Vector3(0.0, 0.0, 0.12), Vector3(0.05, 0.05, 0.04), "gCE8E37")

# 22 北街赤狐：苔绿宽软绒头带 + 奶白双毛球与前侧芥末木扣
static func _look_22(b) -> void:
    var z = -0.24
    var thick = 0.14
    var width = 0.22
    var lift = thick * 0.5 - 0.018
    _arch_band(b, z, 0.62, thick, width, "f467D63", 10)
    var ppts = _arch_pts(z + width * 0.5 - 0.012, 0.60, lift, 7)
    _chain(b, ppts, 0.018, "fF4EFE8")
    for s in [-1.0, 1.0]:
        var px = s * 0.26
        var py = _arch_y(px, z, lift) + thick * 0.5
        b.cyl(Vector3(px, py, z), Vector3(0.14, 0.05, 0.14), "fCE8E37")
        b.ball(Vector3(px, py + 0.13, z), Vector3(0.27, 0.27, 0.27), "fF4EFE8")
    var by = _arch_y(0.0, z, lift)
    var bz = z + width * 0.5
    b.cyl(Vector3(0.0, by, bz), Vector3(0.12, 0.035, 0.12), "pD9A84E", Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5))
    b.rod(Vector3(-0.03, by - 0.025, bz + 0.02), Vector3(0.03, by + 0.025, bz + 0.02), 0.008, "p7A4E32")
    b.rod(Vector3(-0.03, by + 0.025, bz + 0.02), Vector3(0.03, by - 0.025, bz + 0.02), 0.008, "p7A4E32")

# 23 北街大熊猫：仅有圣诞树羊毛毡小别针
static func _look_23(b) -> void:
    var fr = _frame_at(0.45, 0.54, true, -0.12)
    var o: Vector3 = fr[0]
    var r: Basis = fr[1]
    _pin_base(b, o, r, 0.36, 0.52, "fF6F2DC")
    _cone(b, o, r, Vector3(0.0, -0.11, 0.055), Vector3(0.32, 0.19, 0.065), "f3F7A52")
    _cone(b, o, r, Vector3(0.0, -0.005, 0.06), Vector3(0.26, 0.17, 0.065), "f4E7D64")
    _cone(b, o, r, Vector3(0.0, 0.095, 0.065), Vector3(0.19, 0.15, 0.06), "f3F7A52")
    _box(b, o, r, Vector3(0.0, -0.225, 0.05), Vector3(0.07, 0.065, 0.06), "p8A5A3A")
    _ball(b, o, r, Vector3(0.0, 0.19, 0.075), Vector3(0.075, 0.085, 0.05), "gE8B83E")
    _ball(b, o, r, Vector3(-0.08, -0.12, 0.09), Vector3(0.042, 0.042, 0.04), "gC94A3A")
    _ball(b, o, r, Vector3(0.08, -0.12, 0.09), Vector3(0.042, 0.042, 0.04), "g5D93C4")
    _ball(b, o, r, Vector3(0.0, -0.01, 0.095), Vector3(0.04, 0.04, 0.04), "gE8B83E")
    _ball(b, o, r, Vector3(0.0, 0.095, 0.098), Vector3(0.036, 0.036, 0.036), "gC94A3A")

# 24 北街花栗鼠：细金圆框学究镜推到额头 + 胡桃镜腿与小金扣
static func _look_24(b) -> void:
    _spectacles(b, "mD4A844", "p6E4632", "f7B3B2B", 0.015, 0.50, 0.185)
    var fr = _frame_at(-0.40, 0.63, true)
    var o: Vector3 = fr[0]
    var r: Basis = fr[1]
    _soft(b, o, r, Vector3(0.0, 0.0, 0.01), Vector3(0.12, 0.06, 0.05), "f4E7D64", Basis(Vector3(0.0, 0.0, 1.0), 0.4))
    _ball(b, o, r, Vector3(-0.02, 0.01, 0.045), Vector3(0.055, 0.055, 0.045), "gC94A3A")
    _ball(b, o, r, Vector3(0.03, 0.03, 0.045), Vector3(0.048, 0.048, 0.045), "gC94A3A")

# 25 北街三花猫：奶油软绒头带 + 蔓越莓嵌边与侧垂双樱桃
static func _look_25(b) -> void:
    var z = 0.20
    var thick = 0.11
    var width = 0.14
    var lift = thick * 0.5 - 0.018
    _arch_band(b, z, 0.62, thick, width, "fF6F2DC", 9)
    var ppts = _arch_pts(z + width * 0.5 - 0.01, 0.60, lift + 0.035, 7)
    _chain(b, ppts, 0.016, "fAB4350")
    var y0 = _arch_y(0.52, z, lift)
    var anchor = Vector3(0.52, y0 + 0.01, z + width * 0.5)
    var c1 = Vector3(0.63, 0.42, _z_at(0.63, 0.42) + 0.055)
    var c2 = Vector3(0.51, 0.45, _z_at(0.51, 0.45) + 0.055)
    b.rod(anchor, c1, 0.012, "p4E6E3A")
    b.rod(anchor, c2, 0.012, "p4E6E3A")
    b.ball(c1, Vector3(0.13, 0.13, 0.13), "gC93A3A")
    b.ball(c2, Vector3(0.13, 0.13, 0.13), "gC93A3A")
    b.soft(Vector3(0.55, y0 + 0.03, z + width * 0.5 + 0.01), Vector3(0.12, 0.045, 0.04), "f4E7D64", Basis(Vector3(0.0, 0.0, 1.0), 0.45))
    b.soft(Vector3(0.48, y0 + 0.03, z + width * 0.5 + 0.01), Vector3(0.12, 0.045, 0.04), "f4E7D64", Basis(Vector3(0.0, 0.0, 1.0), -0.45))
    b.ball(Vector3(anchor.x, anchor.y, anchor.z + 0.012), Vector3(0.045, 0.045, 0.04), "fAB4350")

# 26 北街栗色小熊：松绿带莓红耳包耳罩 + 外侧雪花扣与织带缝线
static func _look_26(b) -> void:
    _earmuff_base(b, "f406E61", "fAE454A", "fF5E8D8", "fF5E8D8", 0.86, 1.0)
    _bow_knot(b, Vector3(0.0, 0.84, -0.11), Basis(Vector3(1.0, 0.0, 0.0), -0.42), Vector3.ZERO, 0.8, "fC6544B", "fF5E8D8")
    var oR = Vector3(0.86 + 0.18, 0.46, -0.045)
    var rR = Basis(Vector3(0.0, 1.0, 0.0), PI * 0.5)
    _ball(b, oR, rR, Vector3(0.0, 0.0, 0.004), Vector3(0.06, 0.06, 0.035), "mD8E2EC")

# 27 北街赤狐：仅有冬青红果小别针
static func _look_27(b) -> void:
    var fr = _frame_at(-0.45, 0.55, true, 0.22)
    var o: Vector3 = fr[0]
    var r: Basis = fr[1]
    _pin_base(b, o, r, 0.36, 0.36, "fF2E5C4", true)
    _soft(b, o, r, Vector3(-0.085, 0.035, 0.045), Vector3(0.11, 0.25, 0.04), "f3F7A52", Basis(Vector3(0.0, 0.0, 1.0), 0.72))
    _soft(b, o, r, Vector3(0.085, 0.035, 0.045), Vector3(0.11, 0.25, 0.04), "f52825A", Basis(Vector3(0.0, 0.0, 1.0), -0.72))
    _rod_pair(b, o, r, Vector3(-0.14, 0.12, 0.066), Vector3(-0.03, -0.02, 0.066), 0.01, "f9FD4AE")
    _rod_pair(b, o, r, Vector3(0.14, 0.12, 0.066), Vector3(0.03, -0.02, 0.066), 0.01, "f9FD4AE")
    _ball(b, o, r, Vector3(0.0, -0.02, 0.082), Vector3(0.088, 0.088, 0.075), "gC93A3A")
    _ball(b, o, r, Vector3(-0.06, -0.08, 0.078), Vector3(0.085, 0.085, 0.075), "gC93A3A")
    _ball(b, o, r, Vector3(0.06, -0.08, 0.078), Vector3(0.085, 0.085, 0.075), "gC93A3A")
    _ball(b, o, r, Vector3(-0.018, 0.002, 0.118), Vector3(0.025, 0.025, 0.02), "fF6F2DC")
    _ball(b, o, r, Vector3(-0.078, -0.062, 0.114), Vector3(0.024, 0.024, 0.02), "fF6F2DC")
