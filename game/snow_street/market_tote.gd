extends RefCounted
## 暖蜂蜜色帆布采购袋：顶部敞开中空，正面朝 +Z，正反两面都有胡萝卜布贴与绿色叶柄刺绣。
## 用法：MarketTote.build(p, root)，root 原点即道具原点，不修改 root 变换。
## 尺寸约定：袋底中心 y=-0.2035，袋口 y=0.111，袋身包边外宽 x=.39、外厚 z=.18；
## 两道浅麻细提绳芯固定在 z=±0.070，沿 x 拱起，x=0 绳芯 y=.16，提手最高 y=.17，两端 x=±.077 落入织带加固片。

const G = preload("res://snow_street/christmas_gifts.gd")

const Y_BOTTOM: float = -0.2035
const Y_MOUTH: float = 0.111
const RIM_Y: float = 0.1068
const RIM_R: float = 0.0042
const RIM_HX: float = 0.1908
const RIM_HZ: float = 0.0858
const BOT_HX: float = 0.1795
const BOT_HZ: float = 0.0770
const BOT_R: float = 0.0032
const FLOOR_IN_Y: float = -0.1915
const WALL_T: float = 0.0050
const SQ_P: float = 2.0 / 5.2
const SQ_Q: float = 2.0 - SQ_P

const ROPE_Z: float = 0.070
const ROPE_HALF_X: float = 0.077
const ROPE_APEX_Y: float = 0.160
const ROPE_END_Y: float = 0.070
const ROPE_R: float = 0.0100

const CANVAS_MID := "dca65f"
const CANVAS_LIGHT := "e6b46f"
const CANVAS_SOFT := "cf9854"
const CANVAS_SHADE := "c28b48"
const HEM_LIGHT := "e4b66f"
const HEM_SHADE := "c8924e"
const HEM_BAND := "e2b16b"
const SEAM_BIND := "b87e40"
const BOTTOM_HEX := "b57c3f"
const INNER_LOW := "b0793c"
const INNER_MID := "c48f4f"
const INNER_TOP := "d7a461"
const INNER_FLOOR := "9e6730"
const WEBBING := "e2be85"
const WEBBING_EDGE := "c48f4c"
const THREAD_CREAM := "fff2d6"
const HEMP_LIGHT := "e4c795"
const HEMP_MID := "dcc08c"
const HEMP_DARK := "c49c62"
const HEMP_BIND := "b3874d"
const PATCH_CREAM := "f4e6c6"
const PATCH_EDGE := "dfc697"
const STITCH_TAN := "b98043"
const CARROT_HEX := "eb7c2e"
const CARROT_LIGHT := "f79c4b"
const CARROT_SIDE := "c65b1d"
const LEAF_MID := "4f8f3f"
const LEAF_LIGHT := "66a64e"
const LEAF_DARK := "3c7432"
const LABEL_RED := "c9473f"


static func build(p, root: Node3D) -> void:
	var batch := G.Batch.new()
	_build_shell(batch)
	_build_piping_and_seams(batch)
	_build_reinforcements(batch)
	_build_ropes(batch)
	_build_applique(batch, 1.0)
	_build_applique(batch, -1.0)
	_build_label(batch)
	batch.flush(p.kit, root)


# ---------------------------------------------------------------------------
# 袋身截面与软褶（外壁、内壁、内底、外底分离，袋口无任何封顶面）
# ---------------------------------------------------------------------------

static func _smooth01(u: float) -> float:
	var x: float = clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _dims(t: float) -> Vector2:
	var tc: float = clampf(t, 0.0, 1.0)
	var tuck: float = _smooth01(tc / 0.10)
	var belly: float = sin(PI * tc)
	var hx: float = lerpf(BOT_HX, RIM_HX, tuck) + 0.0018 * belly
	var hz: float = lerpf(BOT_HZ, RIM_HZ, tuck) + 0.0005 * belly
	return Vector2(hx, hz)


static func _sgn(v: float) -> float:
	if v > 0.0:
		return 1.0
	if v < 0.0:
		return -1.0
	return 0.0


static func _ring_nor(a: float, hx: float, hz: float) -> Vector3:
	var ca: float = cos(a)
	var sa: float = sin(a)
	var nx: float = _sgn(ca) * pow(absf(ca), SQ_Q) / hx
	var nz: float = _sgn(sa) * pow(absf(sa), SQ_Q) / hz
	var l: float = sqrt(nx * nx + nz * nz)
	if l < 1e-9:
		return Vector3(0.0, 0.0, 1.0)
	return Vector3(nx / l, 0.0, nz / l)


static func _fold_disp(bx: float, bz: float, hx: float, hz: float, t: float) -> float:
	var tc: float = clampf(t, 0.0, 1.0)
	var env: float = pow(sin(PI * tc), 0.65)
	var fb: float = pow(absf(bz) / hz, 2.0)
	var pleat: float = (0.0024 * sin(bx * 62.0 + 0.45) + 0.0011 * sin(bx * 121.0 - 0.8)) * env * fb
	var sw: float = pow(absf(bx) / hx, 4.0)
	var gus: float = -0.0052 * sw * exp(-pow(bz / 0.024, 2.0)) * env
	return pleat + gus


static func _fold_at(a: float, t: float) -> float:
	var d: Vector2 = _dims(t)
	var ca: float = cos(a)
	var sa: float = sin(a)
	var bx: float = d.x * _sgn(ca) * pow(absf(ca), SQ_P)
	var bz: float = d.y * _sgn(sa) * pow(absf(sa), SQ_P)
	return _fold_disp(bx, bz, d.x, d.y, t)


static func _outer_point(a: float, t: float) -> Vector3:
	var tc: float = clampf(t, 0.0, 1.0)
	var d: Vector2 = _dims(tc)
	var ca: float = cos(a)
	var sa: float = sin(a)
	var bx: float = d.x * _sgn(ca) * pow(absf(ca), SQ_P)
	var bz: float = d.y * _sgn(sa) * pow(absf(sa), SQ_P)
	var n: Vector3 = _ring_nor(a, d.x, d.y)
	var disp: float = _fold_disp(bx, bz, d.x, d.y, tc)
	return Vector3(bx + n.x * disp, lerpf(Y_BOTTOM, RIM_Y, tc), bz + n.z * disp)


static func _outer_nor(a: float, t: float) -> Vector3:
	var da: float = 0.004
	var dt: float = 0.004
	var pa: Vector3 = _outer_point(a + da, t) - _outer_point(a - da, t)
	var pt: Vector3 = _outer_point(a, clampf(t + dt, 0.0, 1.0)) - _outer_point(a, clampf(t - dt, 0.0, 1.0))
	var n: Vector3 = pt.cross(pa)
	if n.length_squared() < 1e-14:
		var d: Vector2 = _dims(t)
		return _ring_nor(a, d.x, d.y)
	return n.normalized()


static func _t_outer_at_y(y: float) -> float:
	return clampf((y - Y_BOTTOM) / (RIM_Y - Y_BOTTOM), 0.0, 1.0)


static func _s_inner_at_y(y: float) -> float:
	return clampf((y - FLOOR_IN_Y) / (RIM_Y - FLOOR_IN_Y), 0.0, 1.0)


static func _inner_inset(s: float) -> float:
	return lerpf(WALL_T, 0.0025, _smooth01((s - 0.86) / 0.14))


static func _inner_point(a: float, s: float) -> Vector3:
	var sc: float = clampf(s, 0.0, 1.0)
	var y: float = lerpf(FLOOR_IN_Y, RIM_Y, sc)
	var t: float = _t_outer_at_y(y)
	var po: Vector3 = _outer_point(a, t)
	var n: Vector3 = _ring_nor(a, _dims(t).x, _dims(t).y)
	var inset: float = _inner_inset(sc)
	return Vector3(po.x - n.x * inset, y, po.z - n.z * inset)


static func _inner_cav_nor(a: float, s: float) -> Vector3:
	var t: float = _t_outer_at_y(lerpf(FLOOR_IN_Y, RIM_Y, clampf(s, 0.0, 1.0)))
	var d: Vector2 = _dims(t)
	return -_ring_nor(a, d.x, d.y)


static func _wall_x_at(a: float, y: float, inner: bool) -> float:
	if inner:
		return _inner_point(a, _s_inner_at_y(y)).x
	return _outer_point(a, _t_outer_at_y(y)).x


static func _angle_for_x(px: float, y: float, side: float, inner: bool) -> float:
	var target: float = clampf(px, -0.184, 0.184)
	var lo: float = 0.12 if side > 0.0 else PI + 0.12
	var hi: float = PI - 0.12 if side > 0.0 else TAU - 0.12
	var x_lo: float = _wall_x_at(lo, y, inner) - target
	for i in 18:
		var m: float = (lo + hi) * 0.5
		var xm: float = _wall_x_at(m, y, inner) - target
		if x_lo * xm <= 0.0:
			hi = m
		else:
			lo = m
			x_lo = xm
	return (lo + hi) * 0.5


static func _wall_pos_lift(px: float, py: float, side: float, lift: float) -> Vector3:
	var a: float = _angle_for_x(px, py, side, false)
	var t: float = _t_outer_at_y(py)
	return _outer_point(a, t) + _outer_nor(a, t) * lift


static func _quad(batch, hex: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	batch.tri(hex, a, b, c, na, nb, nc)
	batch.tri(hex, a, c, d, na, nc, nd)


static func _canvas_hex(disp: float) -> String:
	if disp > 0.0011:
		return CANVAS_LIGHT
	if disp >= 0.0:
		return CANVAS_MID
	if disp < -0.0014:
		return CANVAS_SHADE
	return CANVAS_SOFT


static func _build_shell(batch) -> void:
	const NU: int = 88
	const NV_OUT: int = 22
	const NV_IN: int = 18
	var out_grid: Array = []
	var in_grid: Array = []
	for j in range(NV_OUT + 1):
		var row: PackedVector3Array = PackedVector3Array()
		var t: float = float(j) / float(NV_OUT)
		for i in NU + 1:
			var a: float = TAU * float(i % NU) / float(NU)
			row.append(_outer_point(a, t))
		out_grid.append(row)
	for j in range(NV_IN + 1):
		var row_i: PackedVector3Array = PackedVector3Array()
		var s: float = float(j) / float(NV_IN)
		for i in NU + 1:
			var a_i: float = TAU * float(i % NU) / float(NU)
			row_i.append(_inner_point(a_i, s))
		in_grid.append(row_i)

	# 外壁：按软褶起伏分色，让无光照材质也能读出暖光褶皱与侧褶凹谷
	for j in NV_OUT:
		var t_mid: float = (float(j) + 0.5) / float(NV_OUT)
		var row0: PackedVector3Array = out_grid[j]
		var row1: PackedVector3Array = out_grid[j + 1]
		for i in NU:
			var a_mid: float = TAU * (float(i) + 0.5) / float(NU)
			var disp: float = _fold_at(a_mid, t_mid)
			var hex: String = _canvas_hex(disp)
			var d: Vector2 = _dims(t_mid)
			var n: Vector3 = _ring_nor(a_mid, d.x, d.y)
			_quad(batch, hex, row0[i], row0[i + 1], row1[i + 1], row1[i], n, n, n, n)

	# 内壁：朝内法线，颜色由底到口渐暖，明确读出深口袋空腔
	for j in NV_IN:
		var s_mid: float = (float(j) + 0.5) / float(NV_IN)
		var hex_in: String = INNER_LOW if s_mid < 0.34 else (INNER_MID if s_mid < 0.76 else INNER_TOP)
		var irow0: PackedVector3Array = in_grid[j]
		var irow1: PackedVector3Array = in_grid[j + 1]
		for i in NU:
			var ai: float = TAU * (float(i) + 0.5) / float(NU)
			var nin: Vector3 = _inner_cav_nor(ai, s_mid)
			_quad(batch, hex_in, irow0[i], irow0[i + 1], irow1[i + 1], irow1[i], nin, nin, nin, nin)

	# 外底平贴桌面（精确 y=-0.2035）与内底空腔地板（y=-0.1915）
	var b0: PackedVector3Array = out_grid[0]
	var i0: PackedVector3Array = in_grid[0]
	var cb := Vector3(0.0, Y_BOTTOM, 0.0)
	var ci := Vector3(0.0, FLOOR_IN_Y, 0.0)
	var ndown := Vector3.DOWN
	var nup := Vector3.UP
	for i in NU:
		batch.tri(BOTTOM_HEX, cb, b0[i], b0[i + 1], ndown, ndown, ndown)
		batch.tri(INNER_FLOOR, ci, i0[i], i0[i + 1], nup, nup, nup)


# ---------------------------------------------------------------------------
# 包边、卷口、绣线与织唛
# ---------------------------------------------------------------------------

static func _ring_torus(batch, centers: PackedVector3Array, normals: PackedVector3Array, radius: float, sides: int, hex_top: String, hex_bot: String) -> void:
	var nc: int = centers.size()
	for i in nc:
		var i2: int = (i + 1) % nc
		var c0: Vector3 = centers[i]
		var c1: Vector3 = centers[i2]
		var n0: Vector3 = normals[i]
		var n1: Vector3 = normals[i2]
		for k in sides:
			var b0: float = TAU * float(k) / float(sides)
			var b1: float = TAU * float(k + 1) / float(sides)
			var d00: Vector3 = n0 * (radius * cos(b0)) + Vector3.UP * (radius * sin(b0))
			var d01: Vector3 = n0 * (radius * cos(b1)) + Vector3.UP * (radius * sin(b1))
			var d10: Vector3 = n1 * (radius * cos(b0)) + Vector3.UP * (radius * sin(b0))
			var d11: Vector3 = n1 * (radius * cos(b1)) + Vector3.UP * (radius * sin(b1))
			var vn0: Vector3 = (n0 * cos(b0) + Vector3.UP * sin(b0)).normalized()
			var vn1: Vector3 = (n0 * cos(b1) + Vector3.UP * sin(b1)).normalized()
			var vn2: Vector3 = (n1 * cos(b1) + Vector3.UP * sin(b1)).normalized()
			var vn3: Vector3 = (n1 * cos(b0) + Vector3.UP * sin(b0)).normalized()
			var bm: float = TAU * (float(k) + 0.5) / float(sides)
			var hex: String = hex_top if sin(bm) >= 0.0 else hex_bot
			_quad(batch, hex, c0 + d00, c0 + d01, c1 + d11, c1 + d10, vn0, vn1, vn2, vn3)


static func _build_piping_and_seams(batch) -> void:
	# 顶部卷边圆唇：中心 y=.1068、管径 .0042 → 袋口最高精确 .111，外沿精确 x=.195、z=.09
	var rim_c := PackedVector3Array()
	var rim_n := PackedVector3Array()
	for i in 96:
		var a: float = TAU * float(i) / 96.0
		rim_c.append(Vector3(RIM_HX * _sgn(cos(a)) * pow(absf(cos(a)), SQ_P), RIM_Y, RIM_HZ * _sgn(sin(a)) * pow(absf(sin(a)), SQ_P)))
		rim_n.append(_ring_nor(a, RIM_HX, RIM_HZ))
	_ring_torus(batch, rim_c, rim_n, RIM_R, 12, HEM_LIGHT, HEM_SHADE)

	# 底部包边条：最低点精确落在 y=-0.2035，与桌面平齐
	var bot_c := PackedVector3Array()
	var bot_n := PackedVector3Array()
	for i in 88:
		var ab: float = TAU * float(i) / 88.0
		var p: Vector3 = _outer_point(ab, 0.0)
		bot_c.append(Vector3(p.x, Y_BOTTOM + BOT_R, p.z))
		bot_n.append(_ring_nor(ab, BOT_HX, BOT_HZ))
	_ring_torus(batch, bot_c, bot_n, BOT_R, 8, SEAM_BIND, SEAM_BIND)

	# 袋口下方折边贴带（贴合外壁曲面，不封袋口）
	const NH: int = 88
	var y0: float = 0.0945
	var y1: float = 0.1035
	var t0: float = _t_outer_at_y(y0)
	var t1: float = _t_outer_at_y(y1)
	for i in NH:
		var a0: float = TAU * float(i) / float(NH)
		var a1: float = TAU * float(i + 1) / float(NH)
		var d0: Vector2 = _dims(t0)
		var d1: Vector2 = _dims(t1)
		var n00: Vector3 = _ring_nor(a0, d0.x, d0.y)
		var n01: Vector3 = _ring_nor(a1, d0.x, d0.y)
		var n10: Vector3 = _ring_nor(a0, d1.x, d1.y)
		var n11: Vector3 = _ring_nor(a1, d1.x, d1.y)
		_quad(batch, HEM_BAND, _outer_point(a0, t0) + n00 * 0.0012, _outer_point(a1, t0) + n01 * 0.0012, _outer_point(a1, t1) + n11 * 0.0012, _outer_point(a0, t1) + n10 * 0.0012, n00, n01, n11, n10)

	# 折边下方的奶油色手缝平针（沿整圈圆弧排布）
	for k in 60:
		var ak0: float = TAU * (float(k) + 0.12) / 60.0
		var ak1: float = TAU * (float(k) + 0.72) / 60.0
		var tk: float = _t_outer_at_y(0.0985)
		var dk: Vector2 = _dims(tk)
		var p0: Vector3 = _outer_point(ak0, tk) + _ring_nor(ak0, dk.x, dk.y) * 0.0015
		var p1: Vector3 = _outer_point(ak1, tk) + _ring_nor(ak1, dk.x, dk.y) * 0.0015
		_add_thread3d(batch, p0, p1, 0.00072, THREAD_CREAM)

	# 两侧侧缝公主线小针脚（顺着侧褶凹谷走线）
	for side_a: float in [0.0, PI]:
		var ay: float = -0.182
		while ay < 0.082:
			var ta: float = _t_outer_at_y(ay)
			var tb: float = _t_outer_at_y(minf(ay + 0.0045, 0.084))
			var da: Vector2 = _dims(ta)
			var db: Vector2 = _dims(tb)
			var pa: Vector3 = _outer_point(side_a, ta) + _ring_nor(side_a, da.x, da.y) * 0.0011
			var pb: Vector3 = _outer_point(side_a, tb) + _ring_nor(side_a, db.x, db.y) * 0.0011
			_add_thread3d(batch, pa, pb, 0.00062, SEAM_BIND)
			ay += 0.0082


# ---------------------------------------------------------------------------
# 织带加固片与浅麻提绳
# ---------------------------------------------------------------------------

static func _rr_poly(w: float, h: float, r: float, segs: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var hw: float = w * 0.5 - r
	var hh: float = h * 0.5 - r
	for corner in 4:
		var cx: float = hw if (corner == 0 or corner == 3) else -hw
		var cy: float = hh if corner < 2 else -hh
		var a_start: float = float(corner) * PI * 0.5
		for j in segs:
			var a: float = a_start + (PI * 0.5) * float(j) / float(segs)
			pts.append(Vector2(cx + r * cos(a), cy + r * sin(a)))
	return pts


static func _xf(pts: PackedVector2Array, origin: Vector2, ang: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c: float = cos(ang)
	var s: float = sin(ang)
	for i in pts.size():
		var p: Vector2 = pts[i]
		out.append(Vector2(p.x * c - p.y * s, p.x * s + p.y * c) + origin)
	return out


static func _xf_pt(p: Vector2, origin: Vector2, ang: float) -> Vector2:
	var c: float = cos(ang)
	var s: float = sin(ang)
	return Vector2(p.x * c - p.y * s, p.x * s + p.y * c) + origin


static func _mirror_poly(pts: PackedVector2Array, mx: float) -> PackedVector2Array:
	if mx > 0.0:
		return pts
	var out := PackedVector2Array()
	for i in pts.size():
		var p: Vector2 = pts[i]
		out.append(Vector2(-p.x, p.y))
	return out


static func _mirror_pt(p: Vector2, mx: float) -> Vector2:
	return Vector2(p.x * mx, p.y)


static func _add_wall_layer(batch, side: float, poly: PackedVector2Array, ox: float, oy: float, h0: float, h1: float, top_hex: String, side_hex: String) -> void:
	var npts: int = poly.size()
	if npts < 3:
		return
	var top_pts := PackedVector3Array()
	var bot_pts := PackedVector3Array()
	var top_nors := PackedVector3Array()
	var centroid := Vector2.ZERO
	for i in npts:
		var q: Vector2 = poly[i]
		centroid += q
		var a: float = _angle_for_x(ox + q.x, oy + q.y, side, false)
		var t: float = _t_outer_at_y(oy + q.y)
		var wp: Vector3 = _outer_point(a, t)
		var wn: Vector3 = _outer_nor(a, t)
		top_pts.append(wp + wn * h1)
		bot_pts.append(wp + wn * h0)
		top_nors.append(wn)
	centroid /= float(npts)

	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
	var k: int = 0
	while k + 2 < tris.size():
		var i0: int = tris[k]
		var i1: int = tris[k + 1]
		var i2: int = tris[k + 2]
		batch.tri(top_hex, top_pts[i0], top_pts[i1], top_pts[i2], top_nors[i0], top_nors[i1], top_nors[i2])
		k += 3

	for i in npts:
		var i2: int = (i + 1) % npts
		var e: Vector2 = poly[i2] - poly[i]
		var mid: Vector2 = (poly[i] + poly[i2]) * 0.5
		var n2 := Vector2(e.y, -e.x)
		if n2.length_squared() > 1e-14:
			n2 = n2.normalized()
		if n2.dot(mid - centroid) < 0.0:
			n2 = -n2
		var sn := Vector3(n2.x * side, n2.y, 0.0)
		if sn.length_squared() < 1e-10:
			sn = Vector3(0.0, 0.0, side)
		sn = sn.normalized()
		_quad(batch, side_hex, bot_pts[i], bot_pts[i2], top_pts[i2], top_pts[i], sn, sn, sn, sn)


static func _add_thread3d(batch, p0: Vector3, p1: Vector3, r: float, hex: String) -> void:
	var d: Vector3 = p1 - p0
	var l: float = d.length()
	if l < 0.00015:
		return
	var axis: Vector3 = d / l
	var helper := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var e1: Vector3 = axis.cross(helper).normalized()
	var e2: Vector3 = axis.cross(e1).normalized()
	const NS: int = 5
	for k in NS:
		var a0: float = TAU * float(k) / float(NS)
		var a1: float = TAU * float(k + 1) / float(NS)
		var n0: Vector3 = e1 * cos(a0) + e2 * sin(a0)
		var n1: Vector3 = e1 * cos(a1) + e2 * sin(a1)
		_quad(batch, hex, p0 + n0 * r, p0 + n1 * r, p1 + n1 * r, p1 + n0 * r, n0, n1, n1, n0)
		batch.tri(hex, p0, p0 + n1 * r, p0 + n0 * r, -axis, -axis, -axis)
		batch.tri(hex, p1, p1 + n0 * r, p1 + n1 * r, axis, axis, axis)


static func _thread_bag(batch, side: float, a_xy: Vector2, b_xy: Vector2, lift_a: float, lift_b: float, r: float, hex: String) -> void:
	var w0: Vector3 = _wall_pos_lift(a_xy.x, a_xy.y, side, lift_a)
	var w1: Vector3 = _wall_pos_lift(b_xy.x, b_xy.y, side, lift_b)
	_add_thread3d(batch, w0, w1, r, hex)


static func _dashed_line(batch, side: float, a_xy: Vector2, b_xy: Vector2, lift: float, r: float, dash: float, gap: float, hex: String) -> void:
	var seg: Vector2 = b_xy - a_xy
	var l: float = seg.length()
	if l < 0.0004:
		return
	var dir: Vector2 = seg / l
	var t: float = 0.0
	while t < l - 0.0003:
		var e: float = minf(t + dash, l)
		_thread_bag(batch, side, a_xy + dir * t, a_xy + dir * e, lift, lift, r, hex)
		t += dash + gap


static func _poly_at(poly: PackedVector2Array, closed: bool, cum: PackedFloat64Array, dist: float) -> Vector2:
	var n: int = poly.size()
	var edges: int = n if closed else n - 1
	for i in edges:
		if dist <= cum[i + 1] or i == edges - 1:
			var seg_len: float = cum[i + 1] - cum[i]
			var f: float = clampf((dist - cum[i]) / maxf(seg_len, 1e-9), 0.0, 1.0)
			return poly[i].lerp(poly[(i + 1) % n], f)
	return poly[0]


static func _dashed_poly(batch, side: float, poly: PackedVector2Array, ox: float, oy: float, closed: bool, lift: float, r: float, dash: float, gap: float, hex: String) -> void:
	var n: int = poly.size()
	if n < 2:
		return
	var edges: int = n if closed else n - 1
	var cum := PackedFloat64Array()
	cum.append(0.0)
	for i in edges:
		cum.append(cum[i] + poly[i].distance_to(poly[(i + 1) % n]))
	var total: float = cum[edges]
	var s: float = 0.0
	while s < total - 0.0003:
		var e: float = minf(s + dash, total)
		var p0: Vector2 = _poly_at(poly, closed, cum, s)
		var p1: Vector2 = _poly_at(poly, closed, cum, e)
		_thread_bag(batch, side, Vector2(ox + p0.x, oy + p0.y), Vector2(ox + p1.x, oy + p1.y), lift, lift, r, hex)
		s += dash + gap


static func _build_reinforcements(batch) -> void:
	# 外壁织带加固片：x=±.077 居中，配盒形交叉刺绣（box-X）
	for side: float in [-1.0, 1.0]:
		for sx: float in [-1.0, 1.0]:
			var ax: float = sx * 0.077
			var poly := _rr_poly(0.036, 0.068, 0.0045, 4)
			_add_wall_layer(batch, side, poly, ax, 0.072, 0.0006, 0.0030, WEBBING, WEBBING_EDGE)
			var lx0: float = ax - 0.0115
			var lx1: float = ax + 0.0115
			var ly0: float = 0.044
			var ly1: float = 0.100
			_dashed_line(batch, side, Vector2(lx0, ly0), Vector2(lx1, ly0), 0.0033, 0.00062, 0.0032, 0.0022, THREAD_CREAM)
			_dashed_line(batch, side, Vector2(lx0, ly1), Vector2(lx1, ly1), 0.0033, 0.00062, 0.0032, 0.0022, THREAD_CREAM)
			_dashed_line(batch, side, Vector2(lx0, ly0), Vector2(lx0, ly1), 0.0033, 0.00062, 0.0032, 0.0022, THREAD_CREAM)
			_dashed_line(batch, side, Vector2(lx1, ly0), Vector2(lx1, ly1), 0.0033, 0.00062, 0.0032, 0.0022, THREAD_CREAM)
			_dashed_line(batch, side, Vector2(lx0 + 0.001, ly0 + 0.001), Vector2(lx1 - 0.001, ly1 - 0.001), 0.00335, 0.00068, 0.0034, 0.0018, THREAD_CREAM)
			_dashed_line(batch, side, Vector2(lx0 + 0.001, ly1 - 0.001), Vector2(lx1 - 0.001, ly0 + 0.001), 0.00335, 0.00068, 0.0034, 0.0018, THREAD_CREAM)

			# 内壁同色织带加固片：提绳末端（z=±.070）正好落入此片前表面
			_build_inner_tab(batch, side, ax)


static func _inner_tab_pt(a_lo: float, a_hi: float, u: float, y: float, lift: float) -> Vector3:
	var a: float = lerpf(a_lo, a_hi, u)
	var s: float = _s_inner_at_y(y)
	return _inner_point(a, s) + _inner_cav_nor(a, s) * lift


static func _build_inner_tab(batch, side: float, ax: float) -> void:
	var a1: float = _angle_for_x(ax - 0.016, 0.072, side, true)
	var a2: float = _angle_for_x(ax + 0.016, 0.072, side, true)
	var a_lo: float = minf(a1, a2)
	var a_hi: float = maxf(a1, a2)
	const NU_T: int = 6
	const NV_T: int = 8
	const Y0: float = 0.038
	const Y1: float = 0.104
	for iv in NV_T:
		var y0: float = lerpf(Y0, Y1, float(iv) / float(NV_T))
		var y1t: float = lerpf(Y0, Y1, float(iv + 1) / float(NV_T))
		for iu in NU_T:
			var u0: float = float(iu) / float(NU_T)
			var u1: float = float(iu + 1) / float(NU_T)
			var n0: Vector3 = _inner_cav_nor(lerpf(a_lo, a_hi, u0), _s_inner_at_y(y0))
			var n1: Vector3 = _inner_cav_nor(lerpf(a_lo, a_hi, u1), _s_inner_at_y(y0))
			_quad(batch, WEBBING, _inner_tab_pt(a_lo, a_hi, u0, y0, 0.0032), _inner_tab_pt(a_lo, a_hi, u1, y0, 0.0032), _inner_tab_pt(a_lo, a_hi, u1, y1t, 0.0032), _inner_tab_pt(a_lo, a_hi, u0, y1t, 0.0032), n0, n1, n1, n0)

	# 内片上下两排小针脚，露出袋口时也能看到加固做工
	for row_y: float in [0.044, 0.098]:
		for k in 5:
			var u0: float = (float(k) + 0.15) / 5.0
			var u1: float = (float(k) + 0.78) / 5.0
			_add_thread3d(batch, _inner_tab_pt(a_lo, a_hi, u0, row_y, 0.0034), _inner_tab_pt(a_lo, a_hi, u1, row_y, 0.0034), 0.0006, THREAD_CREAM)


static func _rope_center(x: float, z_rope: float) -> Vector3:
	var tn: float = x / ROPE_HALF_X
	return Vector3(x, ROPE_APEX_Y + (ROPE_END_Y - ROPE_APEX_Y) * tn * tn, z_rope)


static func _rope_frame(x: float) -> Vector3:
	# 返回曲线在 XY 平面内的上法向单位向量（切向为 (1, dy/dx, 0)）
	var dydx: float = 2.0 * (ROPE_END_Y - ROPE_APEX_Y) * x / (ROPE_HALF_X * ROPE_HALF_X)
	var t := Vector3(1.0, dydx, 0.0).normalized()
	return Vector3(-t.y, t.x, 0.0)


static func _build_ropes(batch) -> void:
	for side: float in [-1.0, 1.0]:
		_build_rope(batch, side * ROPE_Z)


static func _build_rope(batch, z_rope: float) -> void:
	const NR: int = 40
	const NS: int = 12
	var centers := PackedVector3Array()
	var ups := PackedVector3Array()
	for i in NR + 1:
		var x: float = lerpf(-ROPE_HALF_X, ROPE_HALF_X, float(i) / float(NR))
		centers.append(_rope_center(x, z_rope))
		ups.append(_rope_frame(x))

	var z_axis := Vector3(0.0, 0.0, 1.0)
	for i in NR:
		var twist: float = float(i) / float(NR) * 25.0
		for k in NS:
			var p0: float = TAU * float(k) / float(NS)
			var p1: float = TAU * float(k + 1) / float(NS)
			var d00: Vector3 = ups[i] * (ROPE_R * sin(p0)) + z_axis * (ROPE_R * cos(p0))
			var d01: Vector3 = ups[i] * (ROPE_R * sin(p1)) + z_axis * (ROPE_R * cos(p1))
			var d10: Vector3 = ups[i + 1] * (ROPE_R * sin(p0)) + z_axis * (ROPE_R * cos(p0))
			var d11: Vector3 = ups[i + 1] * (ROPE_R * sin(p1)) + z_axis * (ROPE_R * cos(p1))
			var n00: Vector3 = (d00 / ROPE_R).normalized()
			var n01: Vector3 = (d01 / ROPE_R).normalized()
			var n10: Vector3 = (d10 / ROPE_R).normalized()
			var n11: Vector3 = (d11 / ROPE_R).normalized()
			var phase: float = sin(TAU * (float(k) + 0.5) / float(NS) + twist)
			var hex: String = HEMP_LIGHT if phase > 0.42 else (HEMP_DARK if phase < -0.42 else HEMP_MID)
			_quad(batch, hex, centers[i] + d00, centers[i] + d01, centers[i + 1] + d11, centers[i + 1] + d10, n00, n01, n11, n10)

	# 绳端封口与两端麻线缠头
	var t_start := Vector3(1.0, 2.0 * (ROPE_END_Y - ROPE_APEX_Y) * (-ROPE_HALF_X) / (ROPE_HALF_X * ROPE_HALF_X), 0.0).normalized()
	var t_end := Vector3(1.0, 2.0 * (ROPE_END_Y - ROPE_APEX_Y) * ROPE_HALF_X / (ROPE_HALF_X * ROPE_HALF_X), 0.0).normalized()
	for k in NS:
		var a0: float = TAU * float(k) / float(NS)
		var a1: float = TAU * float(k + 1) / float(NS)
		var o00: Vector3 = ups[0] * (ROPE_R * sin(a0)) + z_axis * (ROPE_R * cos(a0))
		var o01: Vector3 = ups[0] * (ROPE_R * sin(a1)) + z_axis * (ROPE_R * cos(a1))
		batch.tri(HEMP_MID, centers[0], centers[0] + o01, centers[0] + o00, -t_start, -t_start, -t_start)
		var e00: Vector3 = ups[NR] * (ROPE_R * sin(a0)) + z_axis * (ROPE_R * cos(a0))
		var e01: Vector3 = ups[NR] * (ROPE_R * sin(a1)) + z_axis * (ROPE_R * cos(a1))
		batch.tri(HEMP_MID, centers[NR], centers[NR] + e00, centers[NR] + e01, t_end, t_end, t_end)

	# 两端各做一小段略粗的缠线套
	for uc: float in [0.075, 0.925]:
		var c_a: float = lerpf(-ROPE_HALF_X, ROPE_HALF_X, uc - 0.012)
		var c_b: float = lerpf(-ROPE_HALF_X, ROPE_HALF_X, uc + 0.012)
		var cc: PackedVector3Array = PackedVector3Array([_rope_center(c_a, z_rope), _rope_center(c_b, z_rope)])
		var uu: PackedVector3Array = PackedVector3Array([_rope_frame(c_a), _rope_frame(c_b)])
		for k in 10:
			var q0: float = TAU * float(k) / 10.0
			var q1: float = TAU * float(k + 1) / 10.0
			var r_col: float = ROPE_R * 1.12
			var o00: Vector3 = uu[0] * (r_col * sin(q0)) + z_axis * (r_col * cos(q0))
			var o01: Vector3 = uu[0] * (r_col * sin(q1)) + z_axis * (r_col * cos(q1))
			var o10: Vector3 = uu[1] * (r_col * sin(q0)) + z_axis * (r_col * cos(q0))
			var o11: Vector3 = uu[1] * (r_col * sin(q1)) + z_axis * (r_col * cos(q1))
			var n00: Vector3 = o00.normalized()
			var n01: Vector3 = o01.normalized()
			var n10: Vector3 = o10.normalized()
			var n11: Vector3 = o11.normalized()
			_quad(batch, HEMP_BIND, cc[0] + o00, cc[0] + o01, cc[1] + o11, cc[1] + o10, n00, n01, n11, n10)


# ---------------------------------------------------------------------------
# 胡萝卜布贴、绿色叶柄、刺绣缝线（正反两面）
# ---------------------------------------------------------------------------

static func _carrot_poly() -> PackedVector2Array:
	var right := PackedVector2Array()
	var left := PackedVector2Array()
	for k in 11:
		var u: float = float(k) / 10.0
		var v: float = lerpf(-0.034, 0.022, u)
		var hw: float = 0.0185 * pow(maxf(u, 0.04), 0.78) * (1.0 - 0.08 * u * u)
		right.append(Vector2(hw, v))
		left.append(Vector2(-hw, v))
	var poly := PackedVector2Array()
	poly.append(right[0])
	for i in range(1, right.size()):
		poly.append(right[i])
	var hw_top: float = right[right.size() - 1].x
	for j in range(1, 7):
		var a: float = PI * float(j) / 7.0
		poly.append(Vector2(hw_top * cos(a), 0.022 + 0.007 * sin(a)))
	for i in range(left.size() - 1, 0, -1):
		poly.append(left[i])
	return poly


static func _leaf_poly(length: float, wid: float, bend: float) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for k in 8:
		var t: float = float(k) / 7.0
		var hw: float = maxf(wid * 0.5 * sin(PI * (0.12 + 0.88 * t)), 0.0004)
		poly.append(Vector2(bend * t * t + hw, length * t))
	for k in range(7, -1, -1):
		var t2: float = float(k) / 7.0
		var hw2: float = maxf(wid * 0.5 * sin(PI * (0.12 + 0.88 * t2)), 0.0004)
		poly.append(Vector2(bend * t2 * t2 - hw2, length * t2))
	return poly


static func _bag_pt(local_p: Vector2, ox: float, oy: float, side: float) -> Vector2:
	return Vector2(ox + side * local_p.x, oy + local_p.y)


static func _build_applique(batch, side: float) -> void:
	const OX: float = 0.0
	const OY: float = -0.048
	const PATCH_ANG: float = -0.10
	const CAR_ANG: float = -0.42
	var car_org := Vector2(0.0, -0.010)

	# 1) 奶油色毛毡底贴（圆角厚贴布）
	var back_local := _xf(_rr_poly(0.118, 0.112, 0.025, 6), Vector2(0.0, -0.003), 0.0)
	back_local = _xf(back_local, Vector2.ZERO, PATCH_ANG)
	var back_bag := _mirror_poly(back_local, side)
	_add_wall_layer(batch, side, back_bag, OX, OY, 0.0005, 0.0024, PATCH_CREAM, PATCH_EDGE)

	# 底贴内圈棕色平针绣框
	var frame_local := _xf(_rr_poly(0.100, 0.094, 0.020, 6), Vector2(0.0, -0.003), 0.0)
	frame_local = _xf(frame_local, Vector2.ZERO, PATCH_ANG)
	_dashed_poly(batch, side, _mirror_poly(frame_local, side), OX, OY, true, 0.00275, 0.00062, 0.0042, 0.0030, STITCH_TAN)

	# 2) 三片扇形绿菜叶与细叶柄（从胡萝卜肩部自然伸出）
	var leaf_specs: Array[Vector4] = [
		Vector4(0.042, 0.0125, -0.0035, 0.46),
		Vector4(0.048, 0.0120, 0.0030, -0.06),
		Vector4(0.040, 0.0125, 0.0040, -0.52),
	]
	var leaf_hexes: Array[String] = [LEAF_MID, LEAF_LIGHT, LEAF_DARK]
	for li in 3:
		var spec: Vector4 = leaf_specs[li]
		var crown := Vector2(0.0, 0.023)
		var lp_car := _xf(_leaf_poly(spec.x, spec.y, spec.z), crown, spec.w)
		var lp_patch := _xf(_xf(lp_car, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
		_add_wall_layer(batch, side, _mirror_poly(lp_patch, side), OX, OY, 0.0020, 0.0040, leaf_hexes[li], LEAF_DARK)
		# 叶柄中脉奶白绣线
		var v0_car := _xf_pt(Vector2(spec.z * 0.08, spec.x * 0.24), crown, spec.w)
		var v1_car := _xf_pt(Vector2(spec.z * 0.56, spec.x * 0.78), crown, spec.w)
		var v0_patch := _xf_pt(_xf_pt(v0_car, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
		var v1_patch := _xf_pt(_xf_pt(v1_car, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
		_thread_bag(batch, side, _bag_pt(v0_patch, OX, OY, side), _bag_pt(v1_patch, OX, OY, side), 0.0043, 0.0043, 0.00052, THREAD_CREAM)

	# 3) 饱满小胡萝卜布贴（覆盖叶柄根部，层次像真实缝上去的一样）
	var cp_car := _carrot_poly()
	var cp_patch := _xf(_xf(cp_car, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
	_add_wall_layer(batch, side, _mirror_poly(cp_patch, side), OX, OY, 0.0020, 0.0044, CARROT_HEX, CARROT_SIDE)

	# 胡萝卜左上方柔亮布面条
	var hl_car := _xf(_rr_poly(0.0068, 0.028, 0.0032, 4), Vector2(-0.0050, -0.004), 0.05)
	var hl_patch := _xf(_xf(hl_car, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
	_add_wall_layer(batch, side, _mirror_poly(hl_patch, side), OX, OY, 0.0040, 0.00475, CARROT_LIGHT, CARROT_HEX)

	# 三道胡萝卜横纹刺绣
	var crease_v: Array[float] = [-0.020, -0.008, 0.004]
	var crease_w: Array[float] = [0.0048, 0.0062, 0.0045]
	for ci in 3:
		var cv: float = crease_v[ci]
		var cw: float = crease_w[ci]
		var a_c := Vector2(-cw, cv - 0.0012)
		var b_c := Vector2(cw, cv + 0.0012)
		var a_p := _xf_pt(_xf_pt(a_c, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
		var b_p := _xf_pt(_xf_pt(b_c, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
		_thread_bag(batch, side, _bag_pt(a_p, OX, OY, side), _bag_pt(b_p, OX, OY, side), 0.0048, 0.0048, 0.00058, CARROT_SIDE)

	# 胡萝卜轮廓一圈奶油色锁边绣：内端贴在胡萝卜面，外端落回奶油底布
	var n_car: int = cp_car.size()
	var c_center := Vector2(0.0, -0.004)
	for k in 24:
		var idx: int = int(round(float(k) * float(n_car) / 24.0)) % n_car
		var pt: Vector2 = cp_car[idx]
		var rad: Vector2 = pt - c_center
		if rad.length_squared() < 1e-10:
			continue
		rad = rad.normalized()
		var p_in_car := pt - rad * 0.0018
		var p_out_car := pt + rad * 0.0026
		var p_in_p := _xf_pt(_xf_pt(p_in_car, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
		var p_out_p := _xf_pt(_xf_pt(p_out_car, car_org, CAR_ANG), Vector2.ZERO, PATCH_ANG)
		_thread_bag(batch, side, _bag_pt(p_in_p, OX, OY, side), _bag_pt(p_out_p, OX, OY, side), 0.00455, 0.00285, 0.0006, THREAD_CREAM)


static func _build_label(batch) -> void:
	# 右下侧缝旁的小织唛，一点手作品牌感
	const LX: float = 0.126
	const LY: float = -0.152
	var lp := _rr_poly(0.026, 0.018, 0.003, 4)
	_add_wall_layer(batch, 1.0, lp, LX, LY, 0.0005, 0.0020, PATCH_CREAM, PATCH_EDGE)
	_dashed_line(batch, 1.0, Vector2(LX - 0.009, LY + 0.003), Vector2(LX + 0.009, LY + 0.003), 0.0023, 0.00048, 0.0022, 0.0016, LABEL_RED)
	_thread_bag(batch, 1.0, Vector2(LX - 0.005, LY - 0.003), Vector2(LX - 0.001, LY - 0.003), 0.0023, 0.0023, 0.0005, LEAF_MID)
	_thread_bag(batch, 1.0, Vector2(LX + 0.002, LY - 0.003), Vector2(LX + 0.006, LY - 0.003), 0.0023, 0.0023, 0.0005, LEAF_MID)
