extends RefCounted
## 第二批图板 01–02 的六款立体衣物（id 211/212/213/221/222/223）。
## 仅在被路由到对应槽位且有衣片时创建 root；其余槽位保持 w.cloth = null。
## 槽位分配（主会话上架与试衣台全槽位遍历一致）：
##   211: 1=双层圣诞树裙，2=头顶居中金星
##   212: 2=左耳(-X)迷你圣诞帽，5=右耳(+X)迷你圣诞帽（正侧面两顶重合）
##   213/221: 1=粉开衫与米黄内搭，3=红围巾与短结，4=灰色下摆带
##   222: 1=蓝圆点睡衣，5=棕色耳瓣(+X)条纹小睡帽
##   223: 3=草绿斜挎翻盖包（身体关节，背带从白尾上方绕过）

const W = preload("res://nobi_study/winter_clothes.gd")

const SLOTS = {
	211: [1, 2],
	212: [2, 5],
	213: [1, 3, 4],
	221: [1, 3, 4],
	222: [1, 5],
	223: [3],
}
const HERO_FOR = {
	211: "Nobi",
	212: "Nobi",
	213: "Nobi",
	221: "Bobo",
	222: "Bobo",
	223: "Bobo",
}

const TREE_GREEN = "2a8b4a"
const TREE_RIM = "237a40"
const GOLD = "ffd058"
const STAR_GOLD = "ffd15a"
const BAUBLE_RED = "d63c3a"
const BAUBLE_YEL = "ffd447"
const HAT_RED = "d93845"
const WOOL_WHITE = "fff8f2"
const PINK = "f5a5ba"
const PINK_RIB = "ea8ca6"
const ROSE = "cf7d91"
const CREAM = "fff1d2"
const CREAM_LINE = "dcc59c"
const GREY_BAND = "8f8d90"
const SCARF_RED = "e24950"
const SCARF_DARK = "c43340"
const PJ_BLUE = "82c1ee"
const PJ_BAND = "6fb2e4"
const PJ_PALE = "cdeaff"
const PJ_DOT = "f8fdff"
const INK_DARK = "20242f"
const BAG_GREEN = "a4cc62"
const BAG_FLAP = "b9dc7e"
const BAG_LIGHT = "c9e793"
const BAG_SEAM = "7ea845"


static func dress(w, actor: Node3D, slot: int, joint: Node3D, id: int) -> void:
	w.cloth = null
	if not SLOTS.has(id) or HERO_FOR[id] != actor.hero or not (slot in SLOTS[id]):
		return
	if joint == null:
		return
	var root = Node3D.new()
	root.name = w.PLACE[slot]
	joint.add_child(root)
	w.cloth = root
	var d = W.Dresser.new(w, actor, root)
	match id:
		211:
			if slot == 1:
				_tree_dress(d, joint)
			else:
				_center_star(d, joint)
		212:
			_ear_santa_hat(d, joint, -1 if slot == 2 else 1)
		213, 221:
			if slot == 1:
				_cardigan(d, joint)
			elif slot == 3:
				_red_scarf(d, joint)
			else:
				_grey_band(d, joint)
		222:
			if slot == 1:
				_polka_pajama(d, joint)
			else:
				_sleep_cap(d, joint)
		223:
			_crossbody_bag(d, joint)
	d.finish()
	w.cloth = root


# ---------------------------------------------------------------------------
# 参数曲面与曲线工具
# ---------------------------------------------------------------------------

# 基于 ShellSurf 的放样，支持任意点函数与四边形剔除回调（用于前襟开口、袖窿与尾孔）。
static func _loft_mask(surf: W.ShellSurf, rows: Array, n_seg: int, point_fn: Callable,
		skip_fn: Callable = Callable(), a_min: float = -PI, a_max: float = PI,
		closed_loop: bool = true) -> W.Geo:
	var g = W.Geo.new()
	var rcount = rows.size()
	var grid = []
	for i in rcount:
		var row: Dictionary = rows[i]
		var rrow = []
		for j in n_seg + 1:
			var jj = (j % n_seg) if closed_loop else j
			var u = float(jj) / float(n_seg) if closed_loop else float(j) / float(n_seg)
			var a = lerpf(a_min, a_max, u)
			rrow.append(point_fn.call(row, a))
		grid.append(rrow)
	var ngrid = []
	for i in rcount:
		var nrow = []
		var row: Dictionary = rows[i]
		var center = Vector3(float(row.get("cx", 0.0)), grid[i][0].y, float(row.get("cz", 0.0)))
		for j in n_seg + 1:
			var jp = ((j + 1) % n_seg) if closed_loop else mini(j + 1, n_seg)
			var jm = ((j - 1 + n_seg) % n_seg) if closed_loop else maxi(j - 1, 0)
			var arc: Vector3 = grid[i][jp] - grid[i][jm]
			var up: Vector3 = grid[mini(i + 1, rcount - 1)][j % n_seg] - grid[maxi(i - 1, 0)][j % n_seg]
			var nn = arc.cross(up)
			var radial = Vector3(grid[i][j].x - center.x, 0.0, grid[i][j].z - center.z)
			if nn.length_squared() < 0.000001:
				nn = radial if radial.length_squared() > 0.001 else Vector3.UP
			nn = nn.normalized()
			if radial.length_squared() > 0.01 and nn.dot(radial) < 0.0:
				nn = -nn
			nrow.append(nn)
		ngrid.append(nrow)
	var a_span = a_max - a_min
	for i in range(1, rcount):
		for j in range(1, n_seg + 1):
			var p_a: Vector3 = grid[i - 1][j - 1]
			var p_b: Vector3 = grid[i][j - 1]
			var p_c: Vector3 = grid[i - 1][j]
			var p_d: Vector3 = grid[i][j]
			if skip_fn.is_valid():
				var mid = (p_a + p_b + p_c + p_d) * 0.25
				var a_mid = a_min + a_span * (float(j) - 0.5) / float(n_seg)
				var y_mid = (float(rows[i - 1]["y"]) + float(rows[i]["y"])) * 0.5
				if bool(skip_fn.call(mid, a_mid, y_mid)):
					continue
			var ua0 = float(j - 1) / n_seg
			var ua1 = float(j) / n_seg
			var rv0 = float(i - 1) / float(maxi(1, rcount - 1))
			var rv1 = float(i) / float(maxi(1, rcount - 1))
			g.tri(p_a, p_b, p_d, ngrid[i - 1][j - 1], ngrid[i][j - 1], ngrid[i][j],
				Vector2(ua0, rv0), Vector2(ua0, rv1), Vector2(ua1, rv1))
			g.tri(p_a, p_d, p_c, ngrid[i - 1][j - 1], ngrid[i][j], ngrid[i - 1][j],
				Vector2(ua0, rv1), Vector2(ua1, rv1), Vector2(ua1, rv0))
	return g


static func _skip_fn(tail: Dictionary, arm_ra: float = 0.0, arm_ry: float = 0.0, arm_y: float = 3.0, arm_a: float = 1.35) -> Callable:
	return func(p: Vector3, _a: float, _y: float) -> bool:
		if not tail.is_empty() and p.z < 0.0:
			var tx = (p.x - float(tail["x"])) / float(tail["rx"])
			var ty = (p.y - float(tail["y"])) / float(tail["ry"])
			if tx * tx + ty * ty < 1.0:
				return true
		if arm_ra > 0.0 and arm_ry > 0.0:
			var pa = atan2(p.x, p.z)
			for s in [-1.0, 1.0]:
				var da = wrapf(pa - s * arm_a, -PI, PI)
				var dy = (p.y - arm_y) / arm_ry
				var dx = da / arm_ra
				if dx * dx + dy * dy < 1.0:
					return true
		return false


# 袖窿滚边：精确贴合椭圆裁剪线。
static func _armhole_rim(surf: W.ShellSurf, side: float, a_c: float, y_c: float, ra: float, ry: float,
		lift: float, tube: float) -> W.Geo:
	var n = 72
	var pts = PackedVector3Array()
	var nrms = PackedVector3Array()
	for k in n:
		var t = TAU * float(k) / float(n)
		var a = side * a_c + ra * cos(t)
		var yy = y_c + ry * sin(t)
		pts.append(surf.pt(yy, a, lift))
		nrms.append(surf.nrm(yy, a))
	return W._sweep(pts, nrms, tube, tube * 0.78, 3.0, true, 1, 8)


static func _vertical_cord(surf: W.ShellSurf, a: float, y0: float, y1: float, lift: float, r: float) -> W.Geo:
	var pts = PackedVector3Array()
	var nrms = PackedVector3Array()
	for i in 13:
		var y = lerpf(y0, y1, float(i) / 12.0)
		pts.append(surf.pt(y, a, lift))
		nrms.append(surf.nrm(y, a))
	return W._sweep(pts, nrms, r, r * 0.7, 3.0, false, 2, 8, true)


static func _add_ball(g: W.Geo, center: Vector3, nrm: Vector3, size: Vector3, scallop: float = 0.0, lobes: int = 9) -> void:
	g.append_geo(W._ellipsoid(size, scallop, lobes, 20, 14),
		Transform3D(W._frame_basis(nrm, Vector3.UP), center))


# ---------------------------------------------------------------------------
# 211 Nobi 圣诞树裙（槽1）与居中金星（槽2）
# ---------------------------------------------------------------------------

static func _tree_dress(d: W.Dresser, joint: Node3D) -> void:
	var bf = d.field_of(joint, "body")
	if bf == null:
		return
	var tail = {"x": 0.0, "y": -10.0, "rx": 14.6, "ry": 12.2}

	# 下层裙：上端收进上层裙内，下摆外展，表面柔和褶皱由 ShellSurf 统一驱动，保证缎带贴合。
	var low = W.ShellSurf.new()
	low.field = bf
	low.table = [[-29.0, 13.2], [-23.0, 12.2], [-16.0, 8.4], [-8.0, 6.2], [10.0, 4.8]]
	low.pleat_amp = 0.85
	low.pleat_n = 20
	low.pleat_phase = 0.15
	low.pleat_y_top = 9.0
	low.pleat_y_bot = -26.0
	var low_y_hem = -22.6
	var low_y_top = 9.5
	var low_amp = 3.5
	var low_phase = 0.0
	var low_fn = func(row: Dictionary, a: float) -> Vector3:
		var u = float(row["u"])
		var span = low_y_top - low_y_hem
		var yy = low_y_hem + span * u
		var fade = pow(maxf(0.0, 1.0 - clampf(u, 0.0, 1.0)), 1.4)
		var wave = pow(0.5 + 0.5 * cos(10.0 * a + low_phase), 0.72)
		var side_arch = 1.8 * pow(absf(sin(a)), 8.0)
		yy += fade * (-low_amp * wave + side_arch)
		return low.pt(yy, a, float(row["add"]))

	var low_skip = _skip_fn(tail)
	var low_rows = []
	for i in 18:
		var u = float(i) / 17.0
		low_rows.append({"y": lerpf(low_y_hem, low_y_top, u), "u": u, "add": 0.0})
	d.emit(_loft_mask(low, low_rows, 160, low_fn, low_skip), TREE_GREEN, 0.78, 0, GOLD)

	# 下层金色扇贝缎带：从裙摆外缘回折包住面料厚度，再加圆润金线滚边。
	var low_gold_fn = func(row: Dictionary, a: float) -> Vector3:
		var u = float(row["u"]) # 0=下缘唇口，1=缎带上沿
		var t_cl = clampf(u, 0.0, 1.0)
		var yy = low_y_hem + 4.3 * (u * 0.92 - 0.12)
		var wave = pow(0.5 + 0.5 * cos(10.0 * a + low_phase), 0.72)
		var side_arch = 1.8 * pow(absf(sin(a)), 8.0)
		yy += (1.0 - t_cl * 0.55) * (-low_amp * wave + side_arch)
		return low.pt(yy, a, float(row["add"]))
	var low_gold_rows = [
		{"y": low_y_hem, "u": 0.0, "add": -0.9},
		{"y": low_y_hem, "u": 0.18, "add": 1.15},
		{"y": low_y_hem, "u": 0.85, "add": 1.2},
		{"y": low_y_hem, "u": 1.0, "add": -0.4},
	]
	d.emit(_loft_mask(low, low_gold_rows, 180, low_gold_fn, low_skip), GOLD, 0.62, 0, GOLD)

	# 上层小松树披肩：base_surf 叠在下层裙上，始终压在下层外侧。
	var up = W.ShellSurf.new()
	up.base_surf = low
	up.table = [[0.0, 1.6], [8.0, 1.8], [16.5, 1.2]]
	up.pleat_amp = 0.45
	up.pleat_n = 16
	up.pleat_y_top = 16.0
	up.pleat_y_bot = 2.0
	var up_y_hem = 5.8
	var up_y_top = 16.6
	var up_amp = 2.7
	var up_fn = func(row: Dictionary, a: float) -> Vector3:
		var u = float(row["u"])
		var yy = up_y_hem + (up_y_top - up_y_hem) * u
		var fade = pow(maxf(0.0, 1.0 - clampf(u, 0.0, 1.0)), 1.35)
		var wave = pow(0.5 + 0.5 * cos(10.0 * a + 0.3), 0.72)
		yy -= fade * up_amp * wave
		# 下摆圆角内折，侧腰略收露手
		var add = float(row["add"]) - (1.8 * pow(absf(sin(a)), 4.0)) * (1.0 - u)
		return up.pt(yy, a, add)
	var up_rows = []
	for i in 13:
		var u = float(i) / 12.0
		up_rows.append({"y": lerpf(up_y_hem, up_y_top, u), "u": u, "add": 0.2 if u < 0.92 else -0.8})
	d.emit(_loft_mask(up, up_rows, 160, up_fn, low_skip), TREE_GREEN, 0.78, 0, GOLD)

	var up_gold_fn = func(row: Dictionary, a: float) -> Vector3:
		var u = float(row["u"])
		var t_cl = clampf(u, 0.0, 1.0)
		var yy = up_y_hem + 4.0 * (u * 0.92 - 0.12)
		var wave = pow(0.5 + 0.5 * cos(10.0 * a + 0.3), 0.72)
		yy -= (1.0 - t_cl * 0.55) * up_amp * wave
		var side_trim = 1.8 * pow(absf(sin(a)), 4.0)
		return up.pt(yy, a, float(row["add"]) - side_trim * 0.8)
	var up_gold_rows = [
		{"y": up_y_hem, "u": 0.0, "add": -0.6},
		{"y": up_y_hem, "u": 0.18, "add": 1.35},
		{"y": up_y_hem, "u": 0.85, "add": 1.4},
		{"y": up_y_hem, "u": 1.0, "add": -0.2},
	]
	d.emit(_loft_mask(up, up_gold_rows, 180, up_gold_fn, low_skip), GOLD, 0.62, 0, GOLD)

	# 两道金色滚圆下缘线（按扇贝曲线取样，绕开尾孔）。
	var low_piping = func(a: float) -> float:
		var wave = pow(0.5 + 0.5 * cos(10.0 * a + low_phase), 0.72)
		return low_y_hem + 0.1 - low_amp * wave + 1.8 * pow(absf(sin(a)), 8.0)
	# _around_surf 的 lift 基于 low.base_r，需另加 low 行 add；此处直接构造曲面曲线点。
	d.emit(_curve_sweep(low, low_piping, 0.0, 1.35, true, tail), GOLD, 0.5, 0, GOLD)
	var up_piping = func(a: float) -> float:
		var wave = pow(0.5 + 0.5 * cos(10.0 * a + 0.3), 0.72)
		return up_y_hem + 0.1 - up_amp * wave - 1.4 * pow(absf(sin(a)), 4.0)
	d.emit(_curve_sweep(up, up_piping, 0.55, 1.2, true, tail), GOLD, 0.5, 0, GOLD)

	# 领口细绿滚边
	var neck_fn = func(a: float) -> float:
		return up_y_top - 0.4
	d.emit(_curve_sweep(up, neck_fn, 0.1, 1.0, true, {}), TREE_RIM, 0.0, 0.0, TREE_RIM)

	# 白尾孔滚边（下层裙外沿，孔边略高于缎带外表面）
	var rim = _tail_rim_lift(low, 0.0, -10.0, 14.2, 11.8, 1.65)
	d.emit(rim, TREE_RIM, 0.45)

	# 彩灯小球：上层暗红圆灯沿扇贝带上方排列；下层红黄交替并避开尾孔。
	var reds = W.Geo.new()
	for k in 12:
		var a = TAU * float(k) / 12.0 + 0.12
		# 上层绿带中段（在金色带上沿之上约 3.5 单位）
		var yc = up_y_hem + 7.6 - up_amp * pow(0.5 + 0.5 * cos(10.0 * a + 0.3), 0.72) * 0.5
		var p = up.pt(yc, a, 1.0)
		_add_ball(reds, p, up.nrm(yc, a), Vector3(2.8, 2.8, 2.0))
	d.emit(reds, "b93b36", 0.45, 0, GOLD)

	var baubles_r = W.Geo.new()
	var baubles_y = W.Geo.new()
	for k in 16:
		var a = TAU * float(k) / 16.0 + 0.08
		var yc = low_y_hem + 10.6 - low_amp * pow(0.5 + 0.5 * cos(10.0 * a + low_phase), 0.72) * 0.35
		var p = low.pt(yc, a, 0.8)
		if p.z < 0.0 and Vector2(p.x / (float(tail["rx"]) + 3.2), (yc - float(tail["y"])) / (float(tail["ry"]) + 3.0)).length() < 1.0:
			continue
		if k % 2 == 0:
			_add_ball(baubles_r, p, low.nrm(yc, a), Vector3(2.85, 2.85, 2.0))
		else:
			_add_ball(baubles_y, p, low.nrm(yc, a), Vector3(2.7, 2.7, 2.0))
	d.emit(baubles_r, BAUBLE_RED, 0.45, 0, GOLD)
	d.emit(baubles_y, BAUBLE_YEL, 0.4, 0, GOLD)


# 直接以“已含表偏移的绝对 y”在 ShellSurf 上采样曲线并扫描。
static func _curve_sweep(surf: W.ShellSurf, y_abs_fn: Callable, extra_lift: float, tube: float,
		closed: bool, tail: Dictionary) -> W.Geo:
	var n = 240
	var pts = PackedVector3Array()
	var nrms = PackedVector3Array()
	var keep: Array = []
	for i in n:
		var a = TAU * (float(i) / float(n) - 0.5)
		var yy: float = float(y_abs_fn.call(a))
		pts.append(surf.pt(yy, a, extra_lift))
		nrms.append(surf.nrm(yy, a))
		var inside = false
		if not tail.is_empty() and cos(a) < -0.15:
			var hx = (pts[i].x - float(tail["x"])) / (float(tail["rx"]) + 1.2)
			var hy = (yy - float(tail["y"])) / (float(tail["ry"]) + 1.0)
			inside = hx * hx + hy * hy < 1.0
		keep.append(not inside)
	var out = W.Geo.new()
	if closed:
		var all_ok = true
		for k in keep:
			if not k:
				all_ok = false
				break
		if all_ok:
			return W._sweep(pts, nrms, tube, tube * 0.8, 2.6, true, 1, 8)
	var i = 0
	while i < n:
		if not keep[i]:
			i += 1
			continue
		var j = i
		var sp = PackedVector3Array()
		var sn = PackedVector3Array()
		while j < n and keep[j]:
			sp.append(pts[j])
			sn.append(nrms[j])
			j += 1
		if sp.size() > 1:
			out.append_geo(W._sweep(sp, sn, tube, tube * 0.8, 2.6, false, 1, 8, true))
		i = j + 1
	return out


# 尾孔滚边：提升 lift_extra 使其压在缎带之上。
static func _tail_rim_lift(surf: W.ShellSurf, hx: float, hy: float, hrx: float, hry: float, tube_r: float) -> W.Geo:
	var pts = PackedVector3Array()
	var nrms = PackedVector3Array()
	for i in 56:
		var t = TAU * float(i) / 56.0
		var lx = hx + hrx * cos(t)
		var yy = hy + hry * sin(t)
		var a = PI - asin(clampf(lx / 45.0, -0.92, 0.92))
		for k in 3:
			var p0 = surf.pt(yy, a, 0.0)
			var rr = Vector2(p0.x, p0.z).length()
			if rr > 1.0:
				a = PI - asin(clampf(lx / rr, -0.92, 0.92))
		pts.append(surf.pt(yy, a, 1.35))
		nrms.append(surf.nrm(yy, a))
	return W._sweep(pts, nrms, tube_r, tube_r * 0.85, 2.0, true, 1, 10)


static func _center_star(d: W.Dresser, joint: Node3D) -> void:
	var hf = d.field_of(joint, "head")
	if hf == null:
		return
	var hit = hf.cast_from(Vector3(0.0, 140.0, 9.0), Vector3.DOWN)
	var base_pos: Vector3 = hit["pos"] if bool(hit["ok"]) else Vector3(0.0, 74.4, 9.0)
	# 五角星圆角枕形轮廓：底尖埋进耳沟凹处，正面略前倾，侧背均有饱满体积。
	var star_poly = _chaikin(_star_poly(12.6, 6.2), 2)
	var geo = _pillow_poly(star_poly, 3.5)
	var center = Vector3(0.0, base_pos.y + 11.0, base_pos.z + 1.6)
	var xf = Transform3D(Basis.from_euler(Vector3(-0.10, 0.0, 0.0)), center)
	d.emit(geo, STAR_GOLD, 0.8, 6, "ffe49a", null, xf)


static func _star_poly(r_out: float, r_in: float) -> PackedVector2Array:
	var out = PackedVector2Array()
	for i in 10:
		var a = PI * 0.5 + float(i) * PI / 5.0
		var r = r_out if i % 2 == 0 else r_in
		out.append(Vector2(cos(a) * r, sin(a) * r))
	return out


static func _chaikin(poly: PackedVector2Array, iterations: int) -> PackedVector2Array:
	var cur = poly
	for _it in iterations:
		var nxt = PackedVector2Array()
		for i in cur.size():
			var p = cur[i]
			var q = cur[(i + 1) % cur.size()]
			nxt.append(p.lerp(q, 0.25))
			nxt.append(p.lerp(q, 0.75))
		cur = nxt
	return cur


static func _pillow_poly(poly: PackedVector2Array, half_d: float) -> W.Geo:
	var g = W.Geo.new()
	var n = poly.size()
	# 截面环：(缩放, z)
	var prof = [
		[0.38, -half_d], [0.82, -half_d * 0.82], [1.0, 0.0],
		[0.82, half_d * 0.82], [0.38, half_d],
	]
	var rings = []
	var nrms = []
	for r in prof:
		var s = float(r[0])
		var z = float(r[1])
		var row = []
		var nrow = []
		for i in n:
			var p = poly[i] * s
			row.append(Vector3(p.x, p.y, z))
			var t2 = (poly[(i + 1) % n] - poly[(i - 1 + n) % n]).normalized()
			var out2 = Vector2(t2.y, -t2.x)
			var nz = signf(z) * (1.0 - s) * 1.35
			nrow.append(Vector3(out2.x * (0.55 if s > 0.9 else 0.8), out2.y * (0.55 if s > 0.9 else 0.8), nz).normalized())
		rings.append(row)
		nrms.append(nrow)
	var back_c = Vector3(0, 0, -half_d)
	var front_c = Vector3(0, 0, half_d)
	for i in n:
		var i2 = (i + 1) % n
		g.tri(back_c, rings[0][i2], rings[0][i], Vector3.BACK, nrms[0][i2], nrms[0][i])
		g.tri(front_c, rings[4][i], rings[4][i2], Vector3.FORWARD, nrms[4][i], nrms[4][i2])
		for r in 4:
			g.tri(rings[r][i], rings[r][i2], rings[r + 1][i2], nrms[r][i], nrms[r][i2], nrms[r + 1][i2])
			g.tri(rings[r][i], rings[r + 1][i2], rings[r + 1][i], nrms[r][i], nrms[r + 1][i2], nrms[r + 1][i])
	return g


# ---------------------------------------------------------------------------
# 212 双耳迷你圣诞帽（槽2 = -X 耳，槽5 = +X 耳）
# ---------------------------------------------------------------------------

static func _ear_santa_hat(d: W.Dresser, joint: Node3D, side: int) -> void:
	var hf = d.field_of(joint, "head")
	if hf == null:
		return
	var hit = hf.cast_from(Vector3(side * 36.0, 140.0, -1.0), Vector3.DOWN)
	var surface_p: Vector3 = hit["pos"] if bool(hit["ok"]) else Vector3(side * 36.0, 90.5, -1.0)
	# 左右完全镜像：同一 y、z 与对称倾角，保证正侧面两顶重合。
	var origin = Vector3(side * 36.0, surface_p.y - 4.6, -1.0)
	var xf = W._place(Vector3(-0.05, 0.0, -side * 0.17), origin)

	# 白绒帽口芯 + 11 朵云朵绒球组成蓬松波浪白边，全部合并到同一白色网格。
	var brim = W.Geo.new()
	var brim_fn = func(row: Dictionary, a: float) -> Vector3:
		var puff = 0.75 * cos(11.0 * a)
		return Vector3((float(row["rx"]) + puff) * sin(a), float(row["y"]), (float(row["rz"]) + puff) * cos(a))
	var brim_rows = [
		{"y": -4.4, "rx": 24.0, "rz": 29.5},
		{"y": -3.6, "rx": 26.8, "rz": 32.2},
		{"y": 0.0, "rx": 27.4, "rz": 32.8},
		{"y": 3.6, "rx": 26.6, "rz": 32.0},
		{"y": 4.4, "rx": 23.6, "rz": 29.2},
	]
	brim.append_geo(W._loft_fn(brim_rows, 88, brim_fn))
	for k in 10:
		var a = TAU * float(k) / 10.0
		var center = Vector3(26.4 * sin(a), -0.3, 31.6 * cos(a))
		var nrm = Vector3(sin(a), 0.0, cos(a)).normalized()
		brim.append_geo(W._ellipsoid(Vector3(8.7, 6.2, 6.4), 0.08, 7, 18, 12),
			Transform3D(W._frame_basis(nrm, Vector3.UP), center))

	# 红色小三角帽身，帽尖向外侧弯（cx 随高度向 side 偏移）。
	var cone_rows = [
		{"y": 1.2, "rx": 21.6, "rz": 26.4, "cx": 0.0},
		{"y": 6.5, "rx": 20.4, "rz": 25.0, "cx": side * 1.8},
		{"y": 13.0, "rx": 16.4, "rz": 20.4, "cx": side * 5.4},
		{"y": 20.0, "rx": 11.4, "rz": 14.4, "cx": side * 10.0},
		{"y": 26.0, "rx": 6.0, "rz": 7.8, "cx": side * 14.5},
		{"y": 30.4, "rx": 1.4, "rz": 1.8, "cx": side * 18.0},
		{"y": 31.0, "rx": 0.15, "rz": 0.15, "cx": side * 18.3},
	]
	d.emit(W._loft(cone_rows, 56), HAT_RED, 0.75, 0, CREAM, null, xf)

	# 顶部绒球压在帽尖上。
	brim.append_geo(W._ellipsoid(Vector3(9.4, 9.0, 8.8), 0.14, 9, 32, 20),
		Transform3D(Basis.IDENTITY, Vector3(side * 19.0, 34.6, 0.0)))
	d.emit(brim, WOOL_WHITE, 0.68, 0, CREAM, null, xf)


# ---------------------------------------------------------------------------
# 213 / 221 粉开衫（槽1）、红围巾短结（槽3）、灰色下摆带（槽4）
# ---------------------------------------------------------------------------

static func _cardigan(d: W.Dresser, joint: Node3D) -> void:
	var bf = d.field_of(joint, "body")
	if bf == null:
		return
	var tail = {"x": 0.0, "y": -10.0, "rx": 14.3, "ry": 12.0}
	var gap_a = 0.25
	var a_min = gap_a
	var a_max = TAU - gap_a
	var arm_ra = 0.20
	var arm_ry = 10.6
	var arm_y = 3.0
	var arm_a = 1.35

	# 米黄内搭：完整贴身衣片，前中露出，配竖向浅驼针织纹。
	var inner = W.ShellSurf.new()
	inner.field = bf
	inner.table = [[-26.0, 2.4], [-14.0, 2.8], [2.0, 2.8], [13.0, 2.5], [16.5, 1.0]]
	var in_skip = _skip_fn(tail, arm_ra * 0.94, arm_ry * 0.94, arm_y, arm_a)
	var in_rows = []
	for i in 14:
		var y = lerpf(-24.0, 15.5, float(i) / 13.0)
		in_rows.append({"y": y, "add": 0.0 if i > 0 and i < 13 else -0.5})
	var in_fn = func(row: Dictionary, a: float) -> Vector3:
		return inner.pt(float(row["y"]), a, float(row["add"]))
	d.emit(_loft_mask(inner, in_rows, 108, in_fn, in_skip), CREAM, 0.55, 5, CREAM)
	# 竖纹贴在可见前开口内
	for a_t in [-0.125, 0.0, 0.125]:
		d.emit(_vertical_cord(inner, a_t, -19.5, 13.5, 0.45, 0.72), CREAM_LINE, 0.0, 0, CREAM)

	# 粉色开衫主片：前中开口露出内搭，后背连续并开尾孔，两侧袖窿裁剪让手完全探出。
	var card = W.ShellSurf.new()
	card.field = bf
	card.table = [[-23.0, 5.4], [-16.0, 5.8], [-4.0, 5.6], [8.0, 5.4], [16.5, 4.6]]
	var c_skip = _skip_fn(tail, arm_ra, arm_ry, arm_y, arm_a)
	var c_fn = func(row: Dictionary, a: float) -> Vector3:
		var y = float(row["y"])
		# 前领微微下落，后背略高
		y -= 1.6 * maxf(0.0, cos(a)) * smoothstep(10.0, 15.8, y)
		return card.pt(y, a, float(row["add"]))
	var c_rows = []
	for i in 20:
		var u = float(i) / 19.0
		var add = 0.0
		if i == 0:
			add = -0.8
		elif i == 19:
			add = -1.2
		c_rows.append({"y": lerpf(-21.2, 15.8, u), "add": add})
	d.emit(_loft_mask(card, c_rows, 150, c_fn, c_skip, a_min, a_max, false), PINK, 0.72, 5, PINK)
	d.emit(W._tail_rim(card, 0.0, -10.0, 13.9, 11.7, 1.65), PINK, 0.72, 5, PINK)

	# 下摆罗纹边与两侧袖窿滚边（同材质合并为一个网格）。
	var rib_fn = func(row: Dictionary, a: float) -> Vector3:
		return card.pt(float(row["y"]), a, float(row["add"]))
	var rib_rows = [
		{"y": -21.4, "add": -0.8}, {"y": -20.8, "add": 0.55},
		{"y": -17.6, "add": 0.55}, {"y": -17.0, "add": -0.2},
	]
	d.emit(_loft_mask(card, rib_rows, 150, rib_fn, c_skip, a_min, a_max, false), PINK_RIB, 0.55, 5, PINK_RIB)
	var arm_geo = W.Geo.new()
	for s in [-1.0, 1.0]:
		arm_geo.append_geo(_armhole_rim(card, s, arm_a, arm_y, arm_ra, arm_ry, 0.85, 1.55))
	d.emit(arm_geo, PINK_RIB, 0.55, 5, PINK_RIB)

	# 前襟左右贴边与玫瑰粉内缝细线
	var placket_geo = W.Geo.new()
	var placket_seam = W.Geo.new()
	for s in [-1.0, 1.0]:
		var aa = gap_a if s > 0.0 else TAU - gap_a
		var pts = PackedVector3Array()
		var nrms = PackedVector3Array()
		for k in 22:
			var y = lerpf(-20.6, 14.2, float(k) / 21.0)
			y -= 1.6 * smoothstep(10.0, 15.8, y)
			pts.append(card.pt(y, aa, 1.15))
			nrms.append(card.nrm(y, aa))
		placket_geo.append_geo(W._sweep(pts, nrms, 2.0, 1.15, 4.0, false, 2, 8, true))
		placket_seam.append_geo(_vertical_cord(card, s * (gap_a - 0.028), -20.0, 12.5, 1.5, 0.48))
	d.emit(placket_geo, PINK, 0.72, 5, PINK)
	d.emit(placket_seam, ROSE, 0.0, 0, CREAM)

	# 两侧贴袋：粉底袋片（与衣身合并）、玫瑰粉 U 形袋框、袋口横袢与小口袋符号。
	var pockets_base = W.Geo.new()
	var pockets_trim = W.Geo.new()
	for s in [-1.0, 1.0]:
		var a_p = s * 0.55
		var y_p = -11.8
		pockets_base.append_geo(W._patch(card, a_p, y_p, 21.5, 14.5, 2.4, 1.35, 2.0))
		var pm = W.PatchMap.new(card, a_p, y_p, 1.95)
		pockets_trim.append_geo(W._box_patch(pm, Vector2(0.0, -6.1), Vector2.RIGHT, 9.2, 0.85, 0.65))
		pockets_trim.append_geo(W._box_patch(pm, Vector2(-9.1, 0.1), Vector2.UP, 6.3, 0.8, 0.65))
		pockets_trim.append_geo(W._box_patch(pm, Vector2(9.1, 0.1), Vector2.UP, 6.3, 0.8, 0.65))
		pockets_trim.append_geo(W._box_patch(pm, Vector2(0.0, 6.0), Vector2.RIGHT, 9.4, 1.0, 0.7))
		# 口袋内的小方框符号（呼应原稿口袋上的线迹小图标）
		pockets_trim.append_geo(W._box_patch(pm, Vector2(-1.5, -1.2), Vector2.RIGHT, 3.6, 0.62, 0.55))
		pockets_trim.append_geo(W._box_patch(pm, Vector2(-1.5, 1.6), Vector2.RIGHT, 3.6, 0.62, 0.55))
		pockets_trim.append_geo(W._box_patch(pm, Vector2(-5.1, 0.2), Vector2.UP, 1.6, 0.62, 0.55))
		pockets_trim.append_geo(W._box_patch(pm, Vector2(2.1, 0.2), Vector2.UP, 1.6, 0.62, 0.55))
		pockets_trim.append_geo(W._box_patch(pm, Vector2(4.2, 4.2), Vector2.UP, 2.4, 0.6, 0.55))
	d.emit(pockets_base, PINK, 0.72, 5, PINK)
	d.emit(pockets_trim, ROSE, 0.0, 0, CREAM)

	# 右襟三枚玫瑰粉小袢圈（原稿内搭旁的三个小圈符号），与口袋线迹同组。
	var loops = W.Geo.new()
	for y_l in [3.2, -2.4, -8.0]:
		var a_l = 0.30
		var pm_l = W.PatchMap.new(card, a_l, y_l, 1.85)
		var lp = PackedVector3Array()
		var ln = PackedVector3Array()
		for k in 16:
			var t = TAU * float(k) / 16.0
			var lx = 1.85 * cos(t)
			var ly = 2.1 * sin(t)
			lp.append(pm_l.pt(lx, ly, 0.0))
			ln.append(pm_l.nrm(lx, ly))
		loops.append_geo(W._sweep(lp, ln, 0.62, 0.55, 2.4, true, 1, 8))
	d.emit(loops, ROSE, 0.0, 0, CREAM)


static func _rot_poly(poly: PackedVector2Array, ang: float) -> PackedVector2Array:
	var out = PackedVector2Array()
	var c = cos(ang)
	var s = sin(ang)
	for p in poly:
		out.append(Vector2(p.x * c - p.y * s, p.x * s + p.y * c))
	return out


# 在曲面 (a, y) 上铺一块有厚度的弯曲衣片：lift 按高度在 lift_bot..lift_top 间插值，避免悬在胸腹外。
static func _drape_slab(surf: W.ShellSurf, a0: float, y_center: float, poly_local: PackedVector2Array,
		lift_top: float, lift_bot: float, depth: float, span_y: float, lift_extra: float = 0.0) -> W.Geo:
	var map_pt = func(lx: float, ly: float, lz: float) -> Vector3:
		var yy = y_center + ly
		var rr = maxf(14.0, surf.base_r(yy, a0))
		var t = clampf((yy - (y_center - span_y * 0.5)) / maxf(0.001, span_y), 0.0, 1.0)
		var lift = lerpf(lift_bot, lift_top, t) + lift_extra + lz
		return surf.pt(yy, a0 + lx / rr, lift)
	var map_nrm = func(lx: float, ly: float) -> Vector3:
		var yy = y_center + ly
		var rr = maxf(14.0, surf.base_r(yy, a0))
		return surf.nrm(yy, a0 + lx / rr)
	return W._curved_slab(poly_local, depth, map_pt, map_nrm, 2.2)


static func _red_scarf(d: W.Dresser, joint: Node3D) -> void:
	var bf = d.field_of(joint, "body")
	if bf == null:
		return
	# 外放 10~12 单位让粗围巾环包住下巴下缘并压在开衫领口外。
	var scarf = W.ShellSurf.new()
	scarf.field = bf
	scarf.table = [[4.0, 8.2], [7.0, 11.2], [12.0, 11.8], [16.0, 10.8], [20.0, 7.8]]
	scarf.pleat_amp = 0.22
	scarf.pleat_n = 36
	scarf.pleat_y_top = 19.0
	scarf.pleat_y_bot = 5.0
	var rows = [
		{"y": 6.2, "add": -1.8}, {"y": 7.0, "add": 0.2}, {"y": 9.5, "add": 0.4},
		{"y": 12.0, "add": 0.45}, {"y": 14.8, "add": 0.3}, {"y": 17.4, "add": 0.0}, {"y": 18.8, "add": -3.2},
	]
	d.emit(W._loft_shell(scarf, rows, 108), SCARF_RED, 0.75, 5, SCARF_RED)
	# 围巾下缘细折痕线（避开 knot 正前方也无妨，短结会自然盖在上面）
	var seam_fn = func(a: float) -> float:
		return 7.3 - 0.6 * maxf(0.0, cos(a))
	var seam_pts = PackedVector3Array()
	var seam_nr = PackedVector3Array()
	for i in 97:
		var a = TAU * (float(i) / 96.0 - 0.5)
		var yy: float = seam_fn.call(a)
		seam_pts.append(scarf.pt(yy, a, 0.5))
		seam_nr.append(scarf.nrm(yy, a))
	d.emit(W._sweep(seam_pts, seam_nr, 0.55, 0.4, 3.0, false, 1, 8, false), SCARF_DARK, 0.0)

	# 短结挂在 Drop 子节点（单位变换，所有衣片直接按身体曲面贴合建模，避免切线平面悬空）。
	# scarf 外表面相对 card 表面约高 6.4 单位；右环贴在围巾上，短尾从结下披到开衫上，避开下方口袋。
	var card_ref = W.ShellSurf.new()
	card_ref.field = bf
	card_ref.table = [[-23.0, 5.4], [-16.0, 5.8], [-4.0, 5.6], [8.0, 5.4], [16.5, 4.6]]
	var drop = Node3D.new()
	drop.name = "Drop"
	d.cloth.add_child(drop)

	# 右横环与左小环：贴围巾面铺放
	var loop_r = W._rr_poly(23.0, 8.4, 4.0, 5)
	d.emit(_drape_slab(scarf, 0.135, 11.2, _rot_poly(loop_r, 0.06), 0.8, 0.6, 2.4, 9.0), SCARF_RED, 0.72, 5, SCARF_RED, drop)
	var loop_l = W._rr_poly(14.0, 6.8, 3.2, 4)
	d.emit(_drape_slab(scarf, -0.17, 12.0, _rot_poly(loop_l, -0.12), 0.5, 0.4, 2.2, 7.0), SCARF_RED, 0.72, 5, SCARF_RED, drop)

	# 短围巾尾：从 y≈9 高位的结心下缘一路贴合到 y≈-2 的开衫表面，左下倾斜且高于口袋上沿。
	var tail_poly = _rot_poly(W._rr_poly(11.2, 13.6, 2.6, 5), -0.68)
	d.emit(_drape_slab(card_ref, -0.19, 4.0, tail_poly, 9.0, 2.7, 2.2, 13.6), SCARF_RED, 0.72, 5, SCARF_RED, drop)
	# 短尾末端两道细针织纹（与短尾同一局部坐标系旋转，精确贴在短尾外表面上方）
	var marks = W.Geo.new()
	for ly_off in [-4.7, -2.8]:
		var ang = -0.68
		var off_x = -sin(ang) * ly_off
		var off_y = cos(ang) * ly_off
		var bar = _rot_poly(W._rr_poly(6.4, 0.85, 0.35, 3), ang)
		var placed = PackedVector2Array()
		for p in bar:
			placed.append(p + Vector2(off_x, off_y))
		marks.append_geo(_drape_slab(card_ref, -0.19, 4.0, placed, 9.0, 2.7, 0.6, 13.6, 0.45))
	d.emit(marks, SCARF_DARK, 0.0, 0, CREAM, drop)

	# 中央圆润结心压在最上层（位置在 card_ref 表面外 10.4，正面高出围巾面约 7 单位）
	var k_pos = card_ref.pt(11.0, -0.055, 10.4)
	var k_n = card_ref.nrm(11.0, -0.055)
	d.emit(W._ellipsoid(Vector3(7.0, 6.2, 3.8), 0.04, 9, 26, 18), SCARF_RED, 0.74, 5, SCARF_RED, drop,
		Transform3D(W._frame_basis(k_n, Vector3.UP), k_pos) * W._place(Vector3(0.0, 0.0, 0.10), Vector3.ZERO))


static func _grey_band(d: W.Dresser, joint: Node3D) -> void:
	var bf = d.field_of(joint, "body")
	if bf == null:
		return
	var g_s = W.ShellSurf.new()
	g_s.field = bf
	g_s.table = [[-29.0, 3.5], [-24.0, 3.9], [-19.0, 3.4]]
	var y_bot = -27.4
	var y_top = -19.8
	var fn = func(row: Dictionary, a: float) -> Vector3:
		var u = float(row["u"])
		var yy = lerpf(y_bot, y_top, u) + 2.4 * pow(absf(sin(a)), 6.0) * (1.0 - u)
		return g_s.pt(yy, a, float(row["add"]))
	var rows = []
	for i in 9:
		var u = float(i) / 8.0
		rows.append({"y": lerpf(y_bot, y_top, u), "u": u, "add": 0.0 if i > 0 and i < 8 else -0.4})
	d.emit(_loft_mask(g_s, rows, 108, fn), GREY_BAND, 0.72, 0, CREAM)
	var hem_line = func(a: float) -> float:
		return y_bot + 1.1 + 2.4 * pow(absf(sin(a)), 6.0)
	d.emit(_curve_sweep(g_s, hem_line, 0.35, 0.65, true, {}), "747276", 0.0)


# ---------------------------------------------------------------------------
# 222 Bobo 蓝圆点睡衣（槽1）与棕色耳瓣(+X)条纹睡帽（槽5）
# ---------------------------------------------------------------------------

static func _polka_pajama(d: W.Dresser, joint: Node3D) -> void:
	var bf = d.field_of(joint, "body")
	if bf == null:
		return
	var tail = {"x": 0.0, "y": -10.0, "rx": 14.3, "ry": 12.0}
	var s = W.ShellSurf.new()
	s.field = bf
	s.table = [[-25.0, 4.8], [-20.0, 5.4], [-8.0, 5.6], [5.0, 5.4], [14.0, 4.8], [18.0, 3.4]]
	var arm_ra = 0.20
	var arm_ry = 10.4
	var arm_y = 3.0
	var arm_a = 1.35
	var skip = _skip_fn(tail, arm_ra, arm_ry, arm_y, arm_a)
	var rows = []
	for i in 19:
		var u = float(i) / 18.0
		rows.append({"y": lerpf(-23.6, 16.8, u), "add": -0.8 if i == 0 or i == 18 else 0.0})
	var pj_fn = func(row: Dictionary, a: float) -> Vector3:
		return s.pt(float(row["y"]), a, float(row["add"]))
	d.emit(_loft_mask(s, rows, 120, pj_fn, skip), PJ_BLUE, 0.72, 0, CREAM)

	# 下摆浅蓝收口带与袖窿滚边
	var band_fn = func(row: Dictionary, a: float) -> Vector3:
		return s.pt(float(row["y"]), a, float(row["add"]))
	var band_rows = [
		{"y": -24.2, "add": -0.8}, {"y": -23.5, "add": 0.55},
		{"y": -20.2, "add": 0.55}, {"y": -19.6, "add": -0.3},
	]
	d.emit(_loft_mask(s, band_rows, 120, band_fn, skip), PJ_BAND, 0.6, 0, CREAM)
	d.emit(W._tail_rim(s, 0.0, -10.0, 13.9, 11.7, 1.6), PJ_BAND, 0.6, 0, CREAM)
	var arm_geo = W.Geo.new()
	for side in [-1.0, 1.0]:
		arm_geo.append_geo(_armhole_rim(s, side, arm_a, arm_y, arm_ra, arm_ry, 0.8, 1.5))
	d.emit(arm_geo, PJ_BAND, 0.6, 0, CREAM)

	# 白色立体圆点（薄曲面圆片，不带描边，避开扣子/口袋/尾孔/袖窿/领口）
	var dots = W.Geo.new()
	var ys = [-15.8, -8.4, -1.0, 6.4]
	for r in ys.size():
		var ncol = 12
		for c in ncol:
			var a = TAU * (float(c) / float(ncol) - 0.5) + (0.0 if r % 2 == 0 else PI / ncol)
			var y: float = ys[r]
			if absf(wrapf(a, -PI, PI)) < 0.17 and y < 8.0:
				continue
			if absf(wrapf(a, -PI, PI)) > PI - 0.28 and absf(y - float(tail["y"])) < 15.5:
				continue
			if cos(a) < -0.2 and absf(sin(a)) < 0.34 and absf(y - float(tail["y"])) < 14.5:
				continue
			if absf(absf(wrapf(a, -PI, PI)) - 0.58) < 0.25 and absf(y + 11.2) < 4.6:
				continue
			var da_test = 0.0
			var in_arm = false
			for side in [-1.0, 1.0]:
				da_test = wrapf(a - side * arm_a, -PI, PI)
				if pow(da_test / (arm_ra + 0.08), 2.0) + pow((y - arm_y) / (arm_ry + 2.5), 2.0) < 1.0:
					in_arm = true
			if in_arm:
				continue
			var pm = W.PatchMap.new(s, a, y, 1.0)
			dots.append_geo(W._curved_slab(W._disc_poly(3.95, 3.95, 18), 1.3,
				Callable(pm, "pt"), Callable(pm, "nrm"), 2.0))
	d.emit(dots, PJ_DOT, 0.0)

	# 彼得潘翻领：后背浅蓝领圈 + 左右圆润翻领瓣，中间留小 V 口。
	var cs = W.ShellSurf.new()
	cs.base_surf = s
	cs.table = [[12.0, 1.2], [18.5, 1.0]]
	var cb_rows = [
		{"y": 14.0, "add": -0.4}, {"y": 14.8, "add": 0.6}, {"y": 17.2, "add": 0.6}, {"y": 18.8, "add": -2.5},
	]
	d.emit(W._loft_shell(cs, cb_rows, 96), PJ_PALE, 0.62, 0, CREAM)
	for side in [-1.0, 1.0]:
		var base_poly = W._rr_poly(26.5, 12.2, 5.4, 5)
		var lobe_poly = PackedVector2Array()
		for p in base_poly:
			# 内下缘略收尖，形成彼得潘双圆瓣
			var px = p.x
			var py = p.y
			if py < 0.0 and -px * side < 0.0:
				py += 1.6 * clampf((-px * side) / 10.0, 0.0, 1.0)
			lobe_poly.append(Vector2(px, py))
		var pm_l = W.PatchMap.new(cs, side * 0.37, 12.4, 1.6)
		d.emit(W._curved_slab(lobe_poly, 2.2, Callable(pm_l, "pt"), Callable(pm_l, "nrm"), 2.2), PJ_PALE, 0.62, 0, CREAM)

	# 两颗黑色小圆扣
	for y_b in [3.4, -4.2]:
		var pos = s.pt(y_b, 0.0, 1.2)
		var nrm = s.nrm(y_b, 0.0)
		d.emit(W._ellipsoid(Vector3(2.55, 2.55, 1.65), 0.0, 9, 20, 12), INK_DARK, 0.35, 0, CREAM, null,
			Transform3D(W._frame_basis(nrm, Vector3.UP), pos))

	# 两侧斜向小插袋口（浅蓝双线框，与翻领同材质合批）
	var welts = W.Geo.new()
	for side in [-1.0, 1.0]:
		var pm_w = W.PatchMap.new(s, side * 0.60, -11.4, 0.9)
		var ux = Vector2(1.0, -side * 0.22).normalized()
		welts.append_geo(W._box_patch(pm_w, Vector2(0.0, 1.1), ux, 7.2, 0.85, 0.7))
		welts.append_geo(W._box_patch(pm_w, Vector2(0.0, -1.5), ux, 7.2, 0.7, 0.65))
		welts.append_geo(W._box_patch(pm_w, ux * -7.0, Vector2(-ux.y, ux.x), 1.5, 0.7, 0.65))
		welts.append_geo(W._box_patch(pm_w, ux * 7.0, Vector2(-ux.y, ux.x), 1.5, 0.7, 0.65))
	d.emit(welts, PJ_PALE, 0.62, 0, CREAM)


static func _sleep_cap(d: W.Dresser, joint: Node3D) -> void:
	var hf = d.field_of(joint, "head")
	if hf == null:
		return
	# Bobo 棕色耳瓣在 +X（画面右耳，朝左侧面可见棕色大块斑纹）。
	var hit = hf.cast_from(Vector3(38.0, 140.0, -1.0), Vector3.DOWN)
	var sp: Vector3 = hit["pos"] if bool(hit["ok"]) else Vector3(38.0, 90.5, -1.0)
	var xf = W._place(Vector3(-0.06, 0.0, -0.19), Vector3(38.0, sp.y - 3.8, -1.0))

	# 冰白光滑卷边帽口
	var brim_rows = [
		{"y": -4.0, "rx": 21.8, "rz": 27.5},
		{"y": -3.2, "rx": 24.2, "rz": 30.0},
		{"y": 0.0, "rx": 24.8, "rz": 30.6},
		{"y": 3.2, "rx": 24.0, "rz": 29.8},
		{"y": 4.0, "rx": 21.6, "rz": 27.4},
	]
	d.emit(W._loft(brim_rows, 84), "f2f9ff", 0.62, 0, CREAM, null, xf)

	# 天蓝弯尖帽身
	var crown_rows = [
		{"y": 2.0, "rx": 20.2, "rz": 25.6, "cx": 0.0},
		{"y": 8.0, "rx": 19.2, "rz": 24.3, "cx": 1.4},
		{"y": 14.0, "rx": 15.6, "rz": 19.6, "cx": 4.6},
		{"y": 20.0, "rx": 10.6, "rz": 13.2, "cx": 8.8},
		{"y": 25.0, "rx": 5.0, "rz": 6.6, "cx": 12.2},
		{"y": 27.2, "rx": 1.0, "rz": 1.2, "cx": 13.6},
	]
	d.emit(W._loft(crown_rows, 64), PJ_BLUE, 0.72, 0, CREAM, null, xf)

	# 两道立体白色弧纹绕过帽身（细窄放样环，不带黑描边）
	var stripes = W.Geo.new()
	var s1 = [
		{"y": 6.4, "rx": 19.9, "rz": 25.1, "cx": 1.1},
		{"y": 7.3, "rx": 19.6, "rz": 24.8, "cx": 1.25},
		{"y": 8.5, "rx": 19.2, "rz": 24.3, "cx": 1.45},
		{"y": 9.2, "rx": 18.8, "rz": 23.9, "cx": 1.65},
	]
	var s2 = [
		{"y": 12.0, "rx": 17.0, "rz": 21.3, "cx": 3.6},
		{"y": 12.8, "rx": 16.7, "rz": 21.0, "cx": 3.85},
		{"y": 13.9, "rx": 16.2, "rz": 20.4, "cx": 4.4},
		{"y": 14.6, "rx": 15.8, "rz": 19.9, "cx": 4.7},
	]
	for r in [s1, s2]:
		var fn = func(row: Dictionary, a: float) -> Vector3:
			var lift = 0.38
			return Vector3((float(row["rx"]) + lift) * sin(a) + float(row["cx"]), float(row["y"]), (float(row["rz"]) + lift) * cos(a))
		stripes.append_geo(W._loft_fn(r, 64, fn))
	d.emit(stripes, PJ_DOT, 0.0, 0, CREAM, null, xf)

	# 白色小球
	d.emit(W._ellipsoid(Vector3(8.0, 7.8, 7.8), 0.12, 9, 28, 18), WOOL_WHITE, 0.6, 0, CREAM, null,
		xf * W._place(Vector3.ZERO, Vector3(14.8, 30.2, 0.0)))


# ---------------------------------------------------------------------------
# 223 Bobo 草绿斜挎翻盖包（槽3，挂身体关节）
# ---------------------------------------------------------------------------

static func _bag_y_center(a: float) -> float:
	# 闭环周期控制点：正面左肩(-X, a<0)斜向右胯(+X)小包，背面从白尾上方绕过。
	var ctrl = [
		Vector2(-PI, 9.8), Vector2(-2.45, 11.4), Vector2(-1.85, 15.5), Vector2(-1.15, 17.0),
		Vector2(-0.45, 9.0), Vector2(0.10, 4.2), Vector2(0.52, -0.5), Vector2(0.90, -5.0),
		Vector2(1.35, -2.0), Vector2(1.85, 2.5), Vector2(2.35, 5.4), Vector2(PI, 9.8),
	]
	var aw = wrapf(a, -PI, PI)
	for i in range(1, ctrl.size()):
		var p1: Vector2 = ctrl[i]
		if aw <= p1.x:
			var p0: Vector2 = ctrl[i - 1]
			var t = clampf((aw - p0.x) / maxf(0.0001, p1.x - p0.x), 0.0, 1.0)
			var e = 0.5 - 0.5 * cos(PI * t)
			return lerpf(p0.y, p1.y, e)
	return 10.2


static func _crossbody_bag(d: W.Dresser, joint: Node3D) -> void:
	var bf = d.field_of(joint, "body")
	if bf == null:
		return
	var s = W.ShellSurf.new()
	s.field = bf
	s.table = [[-32.0, 1.8], [32.0, 1.8]]

	# 连续闭环斜跨扁背带（贴合身体曲面）
	var n = 200
	var pts = PackedVector3Array()
	var nrms = PackedVector3Array()
	for i in n:
		var a = -PI + TAU * float(i) / float(n)
		var y = _bag_y_center(a)
		pts.append(s.pt(y, a, 0.0))
		nrms.append(s.nrm(y, a))
	d.emit(W._sweep(pts, nrms, 4.3, 1.25, 3.8, true, 2, 12), BAG_GREEN, 0.78, 0, BAG_GREEN)

	# 背带浅绿中脊细织条
	var stripe_pts = PackedVector3Array()
	for i in n:
		var a = -PI + TAU * float(i) / float(n)
		stripe_pts.append(s.pt(_bag_y_center(a), a, 1.25))
	d.emit(W._sweep(stripe_pts, nrms, 0.72, 0.34, 3.0, true, 2, 6), BAG_LIGHT, 0.0)

	# 翻盖小包位于右前腰侧（+X，a≈0.86），包体弧形贴合胯部且向后压到背带上。
	var a_bag = 0.86
	var y_bag = -11.0
	var pm_bag = W.PatchMap.new(s, a_bag, y_bag, 12.4)
	d.emit(W._curved_slab(W._rr_poly(28.0, 23.0, 5.2, 5), 10.8,
		Callable(pm_bag, "pt"), Callable(pm_bag, "nrm"), 2.4), BAG_GREEN, 0.82, 0, BAG_GREEN)

	# 浅草绿翻盖压在包体上半部，下缘微弧。
	var flap_poly = W._rr_poly(28.8, 17.2, 5.4, 6)
	var shifted_flap = PackedVector2Array()
	for p in flap_poly:
		var py = p.y
		# 下缘向下微微拱出圆弧感
		if py < -3.0:
			py -= 1.1 * (1.0 - pow(p.x / 14.4, 2.0))
		shifted_flap.append(Vector2(p.x, py + 3.6))
	var pm_flap = W.PatchMap.new(s, a_bag, y_bag, 14.15)
	d.emit(W._curved_slab(shifted_flap, 2.5, Callable(pm_flap, "pt"), Callable(pm_flap, "nrm"), 2.3),
		BAG_FLAP, 0.8, 0, BAG_GREEN)

	# 翻盖下方细弧线缝与侧袋细棱
	var seam_pts = PackedVector3Array()
	var seam_nr = PackedVector3Array()
	var pm_seam = W.PatchMap.new(s, a_bag, y_bag, 12.85)
	for i in 17:
		var lx = lerpf(-11.5, 11.5, float(i) / 16.0)
		var ly = -5.35 + 1.1 * pow(lx / 12.0, 2.0) - 1.1 * (1.0 - pow(lx / 14.4, 2.0))
		seam_pts.append(pm_seam.pt(lx, ly, 0.0))
		seam_nr.append(pm_seam.nrm(lx, ly))
	d.emit(W._sweep(seam_pts, seam_nr, 0.52, 0.42, 3.0, false, 2, 8, true), BAG_SEAM, 0.0)
