extends RefCounted
## 门店小玩法的手绘台布插画：铜木双盘秤、双层草莓奶油圆蛋糕与窗边沏茶。
## 只由画布的 _draw 调用，使用 600×400 本地坐标，四周保留 8 像素留白。

const MenuArt = preload("res://snow_street/menu_art.gd")

const INK: Color = Color("5a3d31")
const SOFT_INK: Color = Color("82614d")
const PAPER: Color = Color("fbf2df")
const CREAM: Color = Color("fff6e4")
const CREAM_SHADE: Color = Color("e4cca6")
const PLUM: Color = Color("a22e41")
const BERRY: Color = Color("c94555")
const PINE: Color = Color("21594e")
const PINE_LIGHT: Color = Color("4d8665")
const HONEY: Color = Color("f3bc62")
const GOLD_DARK: Color = Color("7f5525")
const GOLD_MID: Color = Color("c9953f")
const GOLD_LIGHT: Color = Color("f2cf7c")
const WOOD_DARK: Color = Color("5f3824")
const WOOD_MID: Color = Color("8c5635")
const WOOD_LIGHT: Color = Color("be8452")

static var _tex_cache: Dictionary = {}


static func paint(c: Control, kind: String, s: Dictionary, t: float) -> void:
	_cloth(c, kind)
	match kind:
		"scale":
			_paint_scale(c, s, t)
		"cake":
			_paint_cake(c, s, t)
		"tea":
			_paint_tea(c, s, t)


static func _h(n: float) -> float:
	return fposmod(sin(n * 12.9898 + 78.233) * 43758.5453, 1.0)


static func _box(pos: Vector2, rot: float = 0.0, k: float = 1.0) -> Transform2D:
	var r := Transform2D(rot, Vector2.ZERO)
	return Transform2D(r.x * k, r.y * k, pos)


static func _k_of(xf: Transform2D) -> float:
	return maxf(0.05, xf.x.length())


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	if out.size() >= 2 and out[0] != out[out.size() - 1]:
		out.append(out[0])
	return out


static func _map_pts(pts: PackedVector2Array, xf: Transform2D) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in range(pts.size()):
		out[i] = xf * pts[i]
	return out


static func _poly(c: Control, pts: PackedVector2Array, col: Color, edge: Color = Color(0, 0, 0, 0), w: float = 1.4) -> void:
	var clean := pts
	if pts.size() >= 2 and pts[0] == pts[pts.size() - 1]:
		clean = pts.slice(0, pts.size() - 1)
	if clean.size() < 3:
		return
	c.draw_colored_polygon(clean, col)
	if edge.a > 0.002 and w > 0.0:
		c.draw_polyline(_closed(clean), edge, w, true)


static func _lpoly(c: Control, local_pts: PackedVector2Array, xf: Transform2D, col: Color, edge: Color = Color(0, 0, 0, 0), w: float = 1.4) -> void:
	_poly(c, _map_pts(local_pts, xf), col, edge, w * _k_of(xf))


static func _pline(c: Control, pts: PackedVector2Array, col: Color, w: float = 1.4, close_loop: bool = false) -> void:
	if pts.size() < 2 or w <= 0.0:
		return
	c.draw_polyline(_closed(pts) if close_loop else pts, col, w, true)


static func _lpline(c: Control, local_pts: PackedVector2Array, xf: Transform2D, col: Color, w: float = 1.4, close_loop: bool = false) -> void:
	_pline(c, _map_pts(local_pts, xf), col, w * _k_of(xf), close_loop)


static func _line(c: Control, a: Vector2, b: Vector2, col: Color, w: float = 1.3) -> void:
	if w > 0.0:
		c.draw_line(a, b, col, w, true)


static func _lline(c: Control, a: Vector2, b: Vector2, xf: Transform2D, col: Color, w: float = 1.3) -> void:
	_line(c, xf * a, xf * b, col, w * _k_of(xf))


static func _circle(c: Control, pos: Vector2, r: float, col: Color, edge: Color = Color(0, 0, 0, 0), w: float = 1.2) -> void:
	if r <= 0.0:
		return
	c.draw_circle(pos, r, col, true, -1.0, true)
	if edge.a > 0.002 and w > 0.0:
		c.draw_arc(pos, r, 0.0, TAU, 32, edge, w, true)


static func _lcircle(c: Control, pos: Vector2, r: float, xf: Transform2D, col: Color, edge: Color = Color(0, 0, 0, 0), w: float = 1.2) -> void:
	_circle(c, xf * pos, r * _k_of(xf), col, edge, w * _k_of(xf))


static func _oval_pts(center: Vector2, rx: float, ry: float, rot: float = 0.0, xf: Transform2D = Transform2D(), n: int = 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(maxi(8, n))
	for i in range(pts.size()):
		var a := TAU * float(i) / float(pts.size())
		pts[i] = xf * (center + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	return pts


static func _oval(c: Control, center: Vector2, rx: float, ry: float, col: Color, edge: Color = Color(0, 0, 0, 0), w: float = 1.4, rot: float = 0.0, xf: Transform2D = Transform2D(), n: int = 40) -> void:
	_poly(c, _oval_pts(center, rx, ry, rot, xf, n), col, edge, w)


static func _loval(c: Control, center: Vector2, rx: float, ry: float, xf: Transform2D, col: Color, edge: Color = Color(0, 0, 0, 0), w: float = 1.4, rot: float = 0.0, n: int = 40) -> void:
	_oval(c, center, rx, ry, col, edge, w, rot, xf, n)


static func _arc_pts(center: Vector2, rx: float, ry: float, a0: float, a1: float, xf: Transform2D = Transform2D(), n: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(maxi(2, n + 1))
	for i in range(pts.size()):
		var a := lerpf(a0, a1, float(i) / float(pts.size() - 1))
		pts[i] = xf * (center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func _arc(c: Control, center: Vector2, rx: float, ry: float, a0: float, a1: float, col: Color, w: float = 1.4, xf: Transform2D = Transform2D(), n: int = 24) -> void:
	_pline(c, _arc_pts(center, rx, ry, a0, a1, xf, n), col, w)


static func _dash_arc(c: Control, center: Vector2, r: float, col: Color, w: float = 1.4, count: int = 12, duty: float = 0.52, rot: float = 0.0) -> void:
	for i in range(maxi(1, count)):
		var a0 := rot + TAU * float(i) / float(maxi(1, count))
		var a1 := a0 + TAU / float(maxi(1, count)) * duty
		_arc(c, center, r, r, a0, a1, col, w, Transform2D(), 5)


static func _cubic(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps: int = 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(steps + 1)
	for i in range(steps + 1):
		var u := float(i) / float(steps)
		var v := 1.0 - u
		pts[i] = p0 * (v * v * v) + p1 * (3.0 * v * v * u) + p2 * (3.0 * v * u * u) + p3 * (u * u * u)
	return pts


static func _cubic_at(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, u: float) -> Vector2:
	var v := 1.0 - u
	return p0 * (v * v * v) + p1 * (3.0 * v * v * u) + p2 * (3.0 * v * u * u) + p3 * (u * u * u)


static func _soft_shadow(c: Control, pos: Vector2, rx: float, ry: float, alpha: float = 0.14, col: Color = Color("5b3b28")) -> void:
	for i in range(4):
		var u := float(i) / 4.0
		_oval(c, pos + Vector2(0, u * 2.0), rx * (1.0 + u * 0.22), ry * (1.0 + u * 0.24), Color(col, alpha * (0.34 - u * 0.22)), Color(0, 0, 0, 0), 0.0, 0.0, Transform2D(), 32)


static func _color3(ca: Color, cm: Color, cb: Color, u: float) -> Color:
	return ca.lerp(cm, u * 2.0) if u <= 0.5 else cm.lerp(cb, (u - 0.5) * 2.0)


static func _grad_x(c: Control, local_poly: PackedVector2Array, xf: Transform2D, x0: float, x1: float, steps: int, ca: Color, cm: Color, cb: Color) -> void:
	# 一次遍历多边形边并分桶到采样列，避免每列重复扫描全部边
	var count := steps + 1
	var xs := PackedFloat32Array()
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	xs.resize(count)
	lo.resize(count)
	hi.resize(count)
	lo.fill(INF)
	hi.fill(-INF)
	var step_w := (x1 - x0) / float(maxi(1, steps))
	for j in range(count):
		xs[j] = x0 + step_w * float(j)
	for e in range(local_poly.size()):
		var a := local_poly[e]
		var b := local_poly[(e + 1) % local_poly.size()]
		var dx := b.x - a.x
		if absf(dx) < 0.000001:
			continue
		var minx := minf(a.x, b.x)
		var maxx := maxf(a.x, b.x)
		var j0 := maxi(0, floori((minx - x0) / maxf(0.000001, step_w)) - 1)
		var j1 := mini(count - 1, ceili((maxx - x0) / maxf(0.000001, step_w)) + 1)
		var slope := (b.y - a.y) / dx
		for j in range(j0, j1 + 1):
			var x := xs[j]
			if x >= minx and x < maxx:
				var y := a.y + (x - a.x) * slope
				lo[j] = minf(lo[j], y)
				hi[j] = maxf(hi[j], y)
	for i in range(steps):
		if lo[i] > hi[i] or lo[i + 1] > hi[i + 1]:
			continue
		var u0 := float(i) / float(steps)
		var u1 := float(i + 1) / float(steps)
		var lx0 := xs[i]
		var lx1 := xs[i + 1]
		var quad := PackedVector2Array([
			xf * Vector2(lx0, lo[i]), xf * Vector2(lx1, lo[i + 1]),
			xf * Vector2(lx1, hi[i + 1]), xf * Vector2(lx0, hi[i])])
		var c0 := _color3(ca, cm, cb, u0)
		var c1 := _color3(ca, cm, cb, u1)
		c.draw_polygon(quad, PackedColorArray([c0, c1, c1, c0]))


static func _round_rect_pts(r: Rect2, rad: float, steps: int = 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var centers := [
		Vector2(r.end.x - rad, r.position.y + rad),
		Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.position.y + rad)]
	for k in range(4):
		var a0 := -PI * 0.5 + float(k) * PI * 0.5
		for i in range(steps + 1):
			var a := a0 + float(i) / float(steps) * PI * 0.5
			pts.append(centers[k] + Vector2(cos(a), sin(a)) * rad)
	return pts


static func _cloth(c: Control, kind: String) -> void:
	var bg := Color("fbf1dc") if kind == "scale" else (Color("fdf0e5") if kind == "cake" else Color("f5f1e3"))
	_poly(c, _round_rect_pts(Rect2(8, 8, 584, 384), 26.0, 8), Color(bg, 0.94))
	for i in range(10):
		var px := 50.0 + _h(float(i) * 3.1 + 1.0) * 500.0
		var py := 45.0 + _h(float(i) * 5.7 + 2.0) * 310.0
		_oval(c, Vector2(px, py), 60.0 + _h(i + 9.0) * 70.0, 32.0 + _h(i + 19.0) * 34.0, Color("fffaf0", 0.11) if i % 2 == 0 else Color("dec7a2", 0.045), Color(0, 0, 0, 0), 0.0, _h(i) * 0.5, Transform2D(), 28)
	if kind == "cake":
		for x in range(32, 580, 44):
			c.draw_line(Vector2(x, 18), Vector2(x, 382), Color("c75c6d", 0.032), 6.0, true)
		for y in range(32, 380, 44):
			c.draw_line(Vector2(18, y), Vector2(582, y), Color("c75c6d", 0.032), 6.0, true)
	for x in range(22, 582, 18):
		_line(c, Vector2(x, 18), Vector2(x, 382), Color("b69b75", 0.032), 0.8)
	for y in range(22, 384, 18):
		_line(c, Vector2(18, y), Vector2(582, y), Color("b69b75", 0.03), 0.8)
	for i in range(52):
		var p := Vector2(20.0 + _h(i * 7.3 + 0.4) * 560.0, 20.0 + _h(i * 11.9 + 4.0) * 360.0)
		var a := _h(i * 3.7) * PI
		_line(c, p, p + Vector2(cos(a), sin(a)) * (2.5 + _h(i) * 3.0), Color("9c7d58", 0.075), 0.8)


static func _to_array(v: Variant) -> Array:
	if v is Array:
		return v
	return []


# ---------------------------------------------------------------------------
# 一、老式铜木双盘秤
# ---------------------------------------------------------------------------

static func _paint_scale(c: Control, s: Dictionary, t: float) -> void:
	var raw_items := _to_array(s.get("items", []))
	var raw_counts := _to_array(s.get("counts", []))
	var names: Array[String] = []
	var counts: Array[int] = []
	var used_count := 0
	for i in range(3):
		var fallback_names := ["苹果", "胡萝卜", "草莓"]
		names.append(str(raw_items[i]) if i < raw_items.size() else fallback_names[i])
		var cnt := clampi(int(raw_counts[i]), 0, 6) if i < raw_counts.size() else 0
		cnt = mini(cnt, 6 - used_count)
		counts.append(maxi(0, cnt))
		used_count += counts[i]
	var target := maxf(0.0, float(s.get("target", 0.0)))
	var total := maxf(0.0, float(s.get("total", 0.0)))
	var diff := total - target
	var pivot := Vector2(300, 132)
	var angle := 0.0
	if absf(diff) >= 0.001:
		var ratio := clampf(absf(diff) / maxf(40.0, target * 0.35), 0.0, 1.0)
		var deg := -(1.0 if diff > 0.0 else -1.0) * (3.2 + 8.3 * ratio)
		deg += sin(t * 4.2) * 0.55 * clampf(absf(diff) / 20.0, 0.0, 1.0)
		angle = deg_to_rad(deg)
	_oval(c, Vector2(300, 202), 224, 152, Color("fff8e6", 0.28), Color(0, 0, 0, 0), 0.0, 0.0, Transform2D(), 56)
	_soft_shadow(c, Vector2(300, 369), 166.0, 15.0, 0.22)
	_scale_base(c, t)
	_scale_dial(c, pivot)
	var xf := _box(pivot, angle)
	var left_end := xf * Vector2(-182, 0)
	var right_end := xf * Vector2(182, 0)
	_scale_beam(c, pivot, angle, xf)
	var left_hook := xf * Vector2(-182, 14)
	var right_hook := xf * Vector2(182, 14)
	var left_pc := Vector2(left_end.x, left_hook.y + 84.0)
	var right_pc := Vector2(right_end.x, right_hook.y + 84.0)
	_scale_left_pan(c, left_hook, left_pc, names, counts)
	_scale_right_pan(c, right_hook, right_pc)


static func _scale_base(c: Control, t: float) -> void:
	for foot in [Vector2(188, 367), Vector2(300, 371), Vector2(412, 367)]:
		_oval(c, foot, 12.0, 7.5, GOLD_MID, GOLD_DARK, 1.3)
		_oval(c, foot + Vector2(-2, -1.5), 6.0, 3.0, GOLD_LIGHT, Color(0, 0, 0, 0), 0.0)
	# 木雕托脚与底座线脚
	for side in [-1.0, 1.0]:
		var corbel := _cubic(Vector2(300.0 + float(side) * 22.0, 328), Vector2(300.0 + float(side) * 52.0, 316), Vector2(300.0 + float(side) * 58.0, 282), Vector2(300.0 + float(side) * 38.0, 266), 16)
		_pline(c, corbel, WOOD_DARK, 13.0)
		_pline(c, corbel, WOOD_MID, 9.0)
		_pline(c, corbel, WOOD_LIGHT, 2.6)
		_arc(c, Vector2(300 + side * 35, 272), 7.0, 7.0, 0.0, PI * 1.65, GOLD_DARK, 2.2)
	_oval(c, Vector2(300, 330), 44.0, 10.0, WOOD_DARK, WOOD_DARK, 1.2)
	_oval(c, Vector2(300, 327), 42.0, 9.0, WOOD_LIGHT, WOOD_DARK, 1.2)
	var body_pts := _round_rect_pts(Rect2(172, 340, 256, 31), 11.0, 6)
	_poly(c, body_pts, WOOD_MID, WOOD_DARK, 1.8)
	_poly(c, PackedVector2Array([Vector2(184, 333), Vector2(416, 333), Vector2(428, 343), Vector2(172, 343)]), WOOD_LIGHT, WOOD_DARK, 1.4)
	_poly(c, _round_rect_pts(Rect2(174, 351, 252, 5), 2.5, 4), GOLD_MID, GOLD_DARK, 0.9)
	_poly(c, _round_rect_pts(Rect2(176, 361, 248, 6), 3.0, 4), Color("6e4129"), Color(0, 0, 0, 0), 0.0)
	for i in range(7):
		var yy := 344.5 + float(i) * 3.1
		var pts := PackedVector2Array()
		for k in range(13):
			var xx := 184.0 + float(k) * 19.3
			pts.append(Vector2(xx, yy + sin(xx * 0.035 + i * 1.7) * 1.4))
		_pline(c, pts, Color("5c3320", 0.32), 0.9)
	_oval(c, Vector2(300, 357), 21.0, 6.2, GOLD_MID, GOLD_DARK, 1.1)
	_oval(c, Vector2(300, 357), 16.0, 4.2, Color("dfb35c"), GOLD_LIGHT, 0.8)
	_poly(c, PackedVector2Array([Vector2(300, 353.5), Vector2(304, 357), Vector2(300, 360.5), Vector2(296, 357)]), PLUM, Color(0, 0, 0, 0), 0.0)
	# 铜木立柱与车削铜箍
	var widths := [14.0, 10.5, 9.0, 11.0, 9.5, 16.0, 24.0]
	var ys := [132.0, 158.0, 196.0, 246.0, 286.0, 318.0, 334.0]
	var shaft_local := PackedVector2Array()
	for i in range(ys.size()):
		shaft_local.append(Vector2(-widths[i], ys[i]))
	for i in range(ys.size() - 1, -1, -1):
		shaft_local.append(Vector2(widths[i], ys[i]))
	_poly(c, _map_pts(shaft_local, Transform2D(0.0, Vector2(300, 0))), Color("c48e3b"))
	_grad_x(c, shaft_local, Transform2D(0.0, Vector2(300, 0)), -24.0, 24.0, 24, GOLD_DARK, Color("f7d989"), Color("986628"))
	_pline(c, _map_pts(shaft_local, Transform2D(0.0, Vector2(300, 0))), Color("6e4820"), 1.4, true)
	for xoff in [-5.0, 3.0]:
		_line(c, Vector2(300 + xoff, 154), Vector2(300 + xoff * 0.8, 314), Color("fff0b5", 0.36), 1.0)
	for collar in [[315.0, 23.0], [246.0, 14.5], [143.0, 18.0]]:
		_oval(c, Vector2(300, collar[0]), collar[1], 5.2, GOLD_MID, GOLD_DARK, 1.2)
		_oval(c, Vector2(300, collar[0] - 1.5), collar[1] - 3.0, 2.2, GOLD_LIGHT, Color(0, 0, 0, 0), 0.0)
	# 冬青松枝与红丝带，给旧秤一点圣诞暖意
	var knot := Vector2(300, 295)
	for side in [-1.0, 1.0]:
		for j in range(7):
			var a := (0.15 + float(j) * 0.20) * float(side)
			var tip := knot + Vector2(float(side) * (20.0 + float(j) * 3.2), -14.0 + float(j) * 4.0 + sin(a) * 8.0)
			_line(c, knot + Vector2(float(side) * 3.0, float(j - 3) * 1.4), tip, PINE if j % 2 == 0 else PINE_LIGHT, 2.2)
	for b in [Vector2(-12, 1), Vector2(11, 3), Vector2(1, -4)]:
		_circle(c, knot + b, 4.6, BERRY, PLUM, 1.0)
		_circle(c, knot + b + Vector2(-1.3, -1.4), 1.3, Color("ffd6c8"))
	var sway := sin(t * 2.1) * 2.2
	_oval(c, knot + Vector2(-8, 8), 7.0, 4.2, Color("c84555"), PLUM, 1.1, 0.38)
	_oval(c, knot + Vector2(8, 8), 7.0, 4.2, Color("c84555"), PLUM, 1.1, -0.38)
	_poly(c, PackedVector2Array([knot + Vector2(-3, 10), knot + Vector2(-10 + sway, 25), knot + Vector2(-4 + sway, 27), knot + Vector2(1, 11)]), Color("b73748"), PLUM, 0.9)
	_poly(c, PackedVector2Array([knot + Vector2(3, 10), knot + Vector2(10 - sway, 24), knot + Vector2(5 - sway, 28), knot + Vector2(0, 11)]), Color("d45462"), PLUM, 0.9)
	_circle(c, knot, 3.6, Color("e06a73"), PLUM, 1.0)


static func _scale_dial(c: Control, pivot: Vector2) -> void:
	# 扇形刻度牌通过铜颈固定在立柱顶端，不悬空
	_poly(c, PackedVector2Array([pivot + Vector2(-10, -25), pivot + Vector2(10, -25), pivot + Vector2(8, -3), pivot + Vector2(-8, -3)]), GOLD_MID, GOLD_DARK, 1.1)
	var outer := _arc_pts(pivot, 84.0, 84.0, -PI * 0.5 - 0.50, -PI * 0.5 + 0.50, Transform2D(), 32)
	var inner := _arc_pts(pivot, 32.0, 32.0, -PI * 0.5 + 0.50, -PI * 0.5 - 0.50, Transform2D(), 20)
	outer.append_array(inner)
	_poly(c, outer, Color("f8ecd2"), GOLD_DARK, 1.4)
	_arc(c, pivot, 82.5, 82.5, -PI * 0.5 - 0.49, -PI * 0.5 + 0.49, GOLD_MID, 4.4)
	_arc(c, pivot, 80.0, 80.0, -PI * 0.5 - 0.48, -PI * 0.5 + 0.48, GOLD_LIGHT, 1.2)
	_arc(c, pivot, 32.0, 32.0, -PI * 0.5 - 0.49, -PI * 0.5 + 0.49, SOFT_INK, 1.0)
	_arc(c, pivot, 45.0, 45.0, -PI * 0.5 - 0.42, -PI * 0.5 + 0.42, Color("c8a36a", 0.45), 0.85)
	for j in range(-10, 11):
		var a := -PI * 0.5 + deg_to_rad(float(j) * 2.55)
		var major := j % 5 == 0
		var r0 := 76.5
		var r1 := 63.0 if major else 69.0
		var col := INK if major else Color("7d6046", 0.8)
		var w := 1.8 if major else 1.15
		if j == 0:
			r1 = 59.5
			col = PLUM
			w = 2.7
		_line(c, pivot + Vector2(cos(a), sin(a)) * r0, pivot + Vector2(cos(a), sin(a)) * r1, col, w)
	var top_mark := pivot + Vector2(0, -53.5)
	_poly(c, PackedVector2Array([top_mark + Vector2(0, -4), top_mark + Vector2(3.4, 0), top_mark + Vector2(0, 4), top_mark + Vector2(-3.4, 0)]), PLUM, Color(0, 0, 0, 0), 0.0)


static func _scale_beam(c: Control, pivot: Vector2, angle: float, xf: Transform2D) -> void:
	var local := PackedVector2Array()
	for i in range(29):
		var x := lerpf(-187.0, 187.0, float(i) / 28.0)
		local.append(Vector2(x, -9.5 + 3.8 * (x / 187.0) * (x / 187.0)))
	for i in range(28, -1, -1):
		var x := lerpf(-187.0, 187.0, float(i) / 28.0)
		local.append(Vector2(x, 8.0 - 2.5 * (x / 187.0) * (x / 187.0)))
	_poly(c, _map_pts(local, _box(pivot + Vector2(2, 5), angle)), Color("5b3b28", 0.18))
	_grad_x(c, local, xf, -187.0, 187.0, 36, Color("b37d31"), Color("f5d581"), Color("a76f2b"))
	_lpline(c, local, xf, GOLD_DARK, 1.6, true)
	var wood_local := PackedVector2Array([Vector2(-76, -4.2), Vector2(76, -4.2), Vector2(82, 0), Vector2(76, 4.2), Vector2(-76, 4.2), Vector2(-82, 0)])
	_lpoly(c, wood_local, xf, WOOD_MID, WOOD_DARK, 1.2)
	_lpline(c, PackedVector2Array([Vector2(-66, -0.8), Vector2(-20, -1.5), Vector2(26, -0.4), Vector2(66, -1.1)]), xf, WOOD_LIGHT, 1.0)
	for side in [-1.0, 1.0]:
		_lcircle(c, Vector2(side * 178, 0), 3.0, xf, GOLD_LIGHT, GOLD_DARK, 0.8)
		_lcircle(c, Vector2(side * 182, 0), 8.5, xf, GOLD_MID, GOLD_DARK, 1.3)
		_lcircle(c, Vector2(side * 182, 0), 4.0, xf, Color("f4e7cc"), GOLD_DARK, 1.0)
		_lcircle(c, Vector2(side * 182, 13), 4.5, xf, GOLD_MID, GOLD_DARK, 1.1)
	# 紫铜指针与宝石轴帽
	var dir := Vector2.UP.rotated(angle)
	var side_v := Vector2(dir.y, -dir.x)
	var needle := PackedVector2Array([pivot + dir * 72.5, pivot + side_v * 3.2 - dir * 2.0, pivot - dir * 17.0, pivot - side_v * 3.2 - dir * 2.0])
	_poly(c, needle, Color("c97843"), Color("6f3b22"), 1.3)
	_line(c, pivot + dir * 66.0, pivot + dir * 4.0, Color("ffd69a"), 1.4)
	_circle(c, pivot - dir * 17.5, 5.4, Color("d98d52"), Color("6f3b22"), 1.2)
	_circle(c, pivot, 15.0, GOLD_MID, GOLD_DARK, 1.4)
	_circle(c, pivot, 10.5, GOLD_LIGHT, Color("9c6b2a"), 1.0)
	_circle(c, pivot, 6.2, Color("a33c4d"), Color("6b2734"), 1.0)
	_circle(c, pivot + Vector2(-1.8, -2.0), 2.0, Color("ffd5d2"))


static func _chain(c: Control, a: Vector2, b: Vector2, back: bool = false) -> void:
	var dark := Color("6e4b24", 0.72) if back else Color("68451f", 0.95)
	var light := Color("c59b4c", 0.7) if back else Color("f0cb73", 0.96)
	c.draw_dashed_line(a, b, dark, 3.0, 4.6, true, true)
	c.draw_dashed_line(a, b, light, 1.7, 4.6, true, true)


static func _pan_back(c: Control, pc: Vector2, rx: float, ry: float) -> void:
	_oval(c, pc, rx, ry, Color("946a2f"), GOLD_DARK, 1.2, 0.0, Transform2D(), 48)
	_oval(c, pc + Vector2(-3, -1.5), rx * 0.86, ry * 0.76, Color("b68b46", 0.75), Color(0, 0, 0, 0), 0.0, 0.0, Transform2D(), 40)
	_arc(c, pc, rx, ry, PI, TAU, Color("6e4a22"), 5.0, Transform2D(), 28)
	_arc(c, pc, rx, ry, PI, TAU, Color("e3bc66"), 3.0, Transform2D(), 28)
	_arc(c, pc, rx - 1.0, ry - 0.8, PI * 1.08, PI * 1.86, Color("fff0bd"), 1.1, Transform2D(), 20)


static func _pan_body_pts(rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(5):
		var u := float(i) / 4.0
		pts.append(Vector2(lerpf(-rx, -rx * 0.6, u) - sin(u * PI) * 10.0, 24.0 * u))
	for i in range(1, 18):
		var a := PI * (1.0 - float(i) / 18.0)
		pts.append(Vector2(cos(a) * rx * 0.6, 24.0 + sin(a) * 10.5))
	for i in range(5):
		var u := 1.0 - float(i) / 4.0
		pts.append(Vector2(lerpf(rx, rx * 0.6, u) + sin(u * PI) * 10.0, 24.0 * u))
	for i in range(1, 24):
		var a := PI * float(i) / 24.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func _pan_front(c: Control, pc: Vector2, rx: float, ry: float) -> void:
	var body := _pan_body_pts(rx, ry)
	_poly(c, _map_pts(body, Transform2D(0.0, pc + Vector2(2, 3))), Color("5b3b1f", 0.16))
	_poly(c, _map_pts(body, Transform2D(0.0, pc)), Color("c9973f"))
	_grad_x(c, body, Transform2D(0.0, pc), -rx, rx, 26, Color("9c6b2b"), Color("efc86e"), Color("9b6928"))
	_lpline(c, body, Transform2D(0.0, pc), GOLD_DARK, 1.5, true)
	_arc(c, pc, rx, ry, 0.0, PI, Color("8a5d26"), 5.6, Transform2D(), 30)
	_arc(c, pc, rx, ry, 0.0, PI, Color("e7c06a"), 3.4, Transform2D(), 30)
	_arc(c, pc, rx - 1.5, ry - 1.0, 0.32, 1.42, Color("fff3c4"), 1.3, Transform2D(), 18)
	_arc(c, pc + Vector2(0, 7), rx * 0.88, ry * 0.72, 0.22, PI - 0.22, Color("8d6028", 0.45), 0.9, Transform2D(), 24)
	for a in [0.55, PI * 0.5, PI - 0.55]:
		var p := pc + Vector2(cos(float(a)) * (rx - 4.0), sin(float(a)) * (ry - 3.0) + 5.5)
		_circle(c, p, 1.7, GOLD_LIGHT, GOLD_DARK, 0.7)
	for i in range(9):
		var a := 0.35 + float(i) * 0.30
		var x := cos(a) * rx * 0.72
		_arc(c, pc + Vector2(x, 15.0 + sin(a) * 7.0), 2.6, 1.4, PI * 1.1, PI * 1.9, Color("fff0b8", 0.45), 0.8, Transform2D(), 6)


static func _scale_left_pan(c: Control, hook: Vector2, pc: Vector2, names: Array[String], counts: Array[int]) -> void:
	var rx := 78.0
	var ry := 18.5
	_chain(c, hook, pc + Vector2(0, -ry * 0.8), true)
	_pan_back(c, pc, rx, ry)
	var slots := [Vector2(0, -13), Vector2(-31, -12), Vector2(31, -12), Vector2(-18, 6), Vector2(19, 6), Vector2(0, -25)]
	var sizes := [44.0, 41.0, 41.0, 43.0, 43.0, 39.0]
	var remaining := counts.duplicate()
	var entries: Array[String] = []
	while entries.size() < 6:
		var added := false
		for i in range(3):
			if remaining[i] > 0 and entries.size() < 6:
				entries.append(names[i])
				remaining[i] -= 1
				added = true
		if not added:
			break
	var draw_order := [5, 1, 2, 0, 3, 4]
	for idx in draw_order:
		if idx < entries.size():
			var p: Vector2 = pc + slots[idx]
			_oval(c, p + Vector2(1, 12), 16.0, 5.0, Color("5d3c1d", 0.16), Color(0, 0, 0, 0), 0.0)
			var rot := (_h(float(idx) * 4.3 + float(entries.size()) * 1.7) - 0.5) * 0.30
			_draw_food(c, entries[idx], p, sizes[idx], rot)
	_pan_front(c, pc, rx, ry)
	_chain(c, hook, pc + Vector2(-rx * 0.95, -1.5))
	_chain(c, hook, pc + Vector2(rx * 0.95, -1.5))
	for side in [-1.0, 0.0, 1.0]:
		var p := pc + Vector2(float(side) * rx * 0.95, -1.5 if float(side) != 0.0 else -ry * 0.8)
		_circle(c, p, 3.2, GOLD_MID, GOLD_DARK, 1.0)


static func _weight(c: Control, base: Vector2, rx: float, h: float) -> void:
	var ry := rx * 0.29
	_oval(c, base + Vector2(1.5, 2.5), rx * 1.12, ry * 1.25, Color("4f3316", 0.26), Color(0, 0, 0, 0), 0.0)
	_oval(c, Vector2(base.x, base.y - h - rx * 0.62), rx * 0.42, rx * 0.40, Color(0, 0, 0, 0), GOLD_DARK, 4.8, 0.0, Transform2D(), 24)
	_oval(c, Vector2(base.x, base.y - h - rx * 0.62), rx * 0.42, rx * 0.40, Color(0, 0, 0, 0), Color("ecc56b"), 2.4, 0.0, Transform2D(), 24)
	_lpoly(c, PackedVector2Array([Vector2(-rx * 0.25, -h), Vector2(rx * 0.25, -h), Vector2(rx * 0.22, -h - 6), Vector2(-rx * 0.22, -h - 6)]), Transform2D(0.0, base), GOLD_MID, GOLD_DARK, 1.0)
	var body := PackedVector2Array([Vector2(-rx, -h), Vector2(-rx, 0)])
	for i in range(1, 15):
		var a := PI * (1.0 - float(i) / 14.0)
		body.append(Vector2(cos(a) * rx, sin(a) * ry))
	body.append(Vector2(rx, -h))
	for i in range(1, 15):
		var a := PI * float(i) / 14.0
		body.append(Vector2(cos(a) * rx, -h + sin(a) * ry))
	_poly(c, _map_pts(body, Transform2D(0.0, base)), GOLD_MID)
	_grad_x(c, body, Transform2D(0.0, base), -rx, rx, 18, Color("8e5e23"), Color("f4d27d"), Color("8b5a22"))
	_lpline(c, body, Transform2D(0.0, base), GOLD_DARK, 1.3, true)
	_oval(c, Vector2(base.x, base.y - h), rx, ry, GOLD_LIGHT, GOLD_DARK, 1.1)
	_oval(c, Vector2(base.x - rx * 0.12, base.y - h - 0.6), rx * 0.62, ry * 0.55, Color("fff0b8", 0.55), Color(0, 0, 0, 0), 0.0)
	_line(c, Vector2(base.x - rx * 0.52, base.y - h + 2), Vector2(base.x - rx * 0.52, base.y - 1.5), Color("fff3c4", 0.65), 1.6)
	var stamp := Vector2(base.x, base.y - h * 0.48)
	_arc(c, stamp, rx * 0.36, rx * 0.36, 0.0, TAU, Color("7b5120", 0.62), 1.0, Transform2D(), 24)
	_poly(c, PackedVector2Array([stamp + Vector2(0, -2.0), stamp + Vector2(1.7, 0), stamp + Vector2(0, 2.0), stamp + Vector2(-1.7, 0)]), Color("8a5b24", 0.65))


static func _scale_right_pan(c: Control, hook: Vector2, pc: Vector2) -> void:
	var rx := 78.0
	var ry := 18.5
	_chain(c, hook, pc + Vector2(0, -ry * 0.8), true)
	_pan_back(c, pc, rx, ry)
	_weight(c, pc + Vector2(-15, 3), 18.0, 27.0)
	_weight(c, pc + Vector2(27, 6), 15.0, 22.0)
	_weight(c, pc + Vector2(-45, 8), 11.5, 17.0)
	_weight(c, pc + Vector2(47, 9), 10.0, 14.0)
	_weight(c, pc + Vector2(5, 12), 9.0, 12.0)
	_pan_front(c, pc, rx, ry)
	_chain(c, hook, pc + Vector2(-rx * 0.95, -1.5))
	_chain(c, hook, pc + Vector2(rx * 0.95, -1.5))
	for side in [-1.0, 0.0, 1.0]:
		var p := pc + Vector2(float(side) * rx * 0.95, -1.5 if float(side) != 0.0 else -ry * 0.8)
		_circle(c, p, 3.2, GOLD_MID, GOLD_DARK, 1.0)


# ---------------------------------------------------------------------------
# 手绘小蔬果与商品点缀（非蔬果的已知商品再复用图集抠白底）
# ---------------------------------------------------------------------------

static func _food_kind(name: String) -> String:
	if "草莓" in name:
		return "strawberry"
	if "苹果" in name or "林檎" in name:
		return "apple"
	if "橘" in name or "柑" in name or "橙" in name:
		return "orange"
	if "红提" in name or "葡萄" in name or "提子" in name:
		return "grapes"
	if "胡萝卜" in name:
		return "carrot"
	if "白菜" in name or "青菜" in name or "卷心菜" in name:
		return "cabbage"
	if "香菇" in name or "蘑菇" in name:
		return "mushroom"
	if "土豆" in name or "马铃薯" in name:
		return "potato"
	if "核桃" in name:
		return "walnut"
	if "红枣" in name:
		return "jujube"
	if "桂圆" in name:
		return "longan"
	if "松子" in name:
		return "pinenut"
	if "栗子" in name and "糕" not in name and "酱" not in name:
		return "chestnut"
	if "鸡蛋" in name or name == "鸡蛋":
		return "egg"
	if "牛奶" in name:
		return "milk"
	if "面粉" in name:
		return "flour"
	return ""


static func _leaf_pts(base: Vector2, tip: Vector2, width: float, serrated: bool = false, bend: float = 0.06) -> PackedVector2Array:
	var delta := tip - base
	var length := maxf(1.0, delta.length())
	var dir := delta / length
	var side := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array()
	var steps := 10
	for k in range(steps + 1):
		var u := float(k) / float(steps)
		var env := pow(sin(u * PI), 0.85) * width * 0.5
		if serrated and k > 0 and k < steps:
			env *= 1.18 if k % 2 == 1 else 0.84
		pts.append(base.lerp(tip, u) + side * (env + sin(u * PI) * length * bend))
	for k in range(steps - 1, 0, -1):
		var u := float(k) / float(steps)
		var env := pow(sin(u * PI), 0.85) * width * 0.5
		if serrated and k > 0 and k < steps:
			env *= 1.18 if k % 2 == 1 else 0.84
		pts.append(base.lerp(tip, u) - side * (env - sin(u * PI) * length * bend))
	return pts


static func _lleaf(c: Control, base: Vector2, tip: Vector2, width: float, xf: Transform2D, col: Color, vein: Color = Color("d9efc2")) -> void:
	var pts := _leaf_pts(base, tip, width, false, 0.05)
	_lpoly(c, pts, xf, col, Color("2c5b3f", 0.85), 1.1)
	_lline(c, base.lerp(tip, 0.08), base.lerp(tip, 0.9), xf, Color(vein, 0.85), 0.9)
	var d := (tip - base).normalized()
	var side := Vector2(-d.y, d.x) * width * 0.26
	var lv := PackedVector2Array()
	var rv := PackedVector2Array()
	for u in [0.28, 0.48, 0.66]:
		var p := base.lerp(tip, float(u))
		var root := p + d * width * 0.05
		lv.append(root)
		lv.append(p + d * width * 0.22 + side)
		rv.append(root)
		rv.append(p + d * width * 0.22 - side)
	_lpline(c, lv, xf, Color(vein, 0.55), 0.7)
	_lpline(c, rv, xf, Color(vein, 0.55), 0.7)


static func _draw_food(c: Control, name: String, pos: Vector2, size: float, rot: float = 0.0) -> void:
	var kind := _food_kind(name)
	var xf := _box(pos, rot, size / 44.0)
	match kind:
		"strawberry":
			_food_strawberry(c, xf)
		"apple":
			_food_apple(c, xf)
		"orange":
			_food_orange(c, xf)
		"grapes":
			_food_grapes(c, xf)
		"carrot":
			_food_carrot(c, xf)
		"cabbage":
			_food_cabbage(c, xf)
		"mushroom":
			_food_mushroom(c, xf)
		"potato":
			_food_potato(c, xf)
		"walnut":
			_food_walnut(c, xf)
		"jujube":
			_food_jujube(c, xf)
		"longan":
			_food_longan(c, xf)
		"pinenut":
			_food_pinenut(c, xf)
		"chestnut":
			_food_chestnut(c, xf)
		"egg":
			_food_egg(c, xf)
		"milk":
			_food_milk(c, xf)
		"flour":
			_food_flour(c, xf)
		_:
			var tex := _item_texture(name)
			if tex != null:
				var ts := tex.get_size()
				var fit := minf(size / maxf(1.0, ts.x), size / maxf(1.0, ts.y))
				var ds := ts * fit
				_oval(c, pos + Vector2(0, size * 0.31), ds.x * 0.4, ds.y * 0.15, Color("4d321a", 0.18), Color(0, 0, 0, 0), 0.0)
				c.draw_texture_rect(tex, Rect2(pos - ds * 0.5, ds), false, Color("fff9ec"))
			else:
				_food_parcel(c, xf, pos, size)


static func _food_strawberry(c: Control, xf: Transform2D) -> void:
	var body := _cubic(Vector2(-14, -7), Vector2(-17, 3), Vector2(-6, 13), Vector2(0, 16), 14)
	body.append_array(_cubic(Vector2(0, 16), Vector2(6, 13), Vector2(17, 3), Vector2(14, -7), 14))
	body.append_array(_cubic(Vector2(14, -7), Vector2(10, -15), Vector2(-10, -15), Vector2(-14, -7), 12))
	_lpoly(c, body, xf, Color("d93f4e"), Color("7f2633"), 1.35)
	_loval(c, Vector2(-3.5, -4), 9.5, 9.0, xf, Color("f26a72", 0.46), Color(0, 0, 0, 0), 0.0, -0.25, 28)
	_lpline(c, _arc_pts(Vector2(0, -1), 12.5, 13.0, 0.35, 1.25, Transform2D(), 12), xf, Color("a42638", 0.55), 2.2)
	_loval(c, Vector2(-6.5, -6.5), 2.4, 4.2, xf, Color("ffe1d8", 0.85), Color(0, 0, 0, 0), 0.0, -0.4, 18)
	var seeds := [Vector2(-7, -3), Vector2(0, -4), Vector2(7, -3), Vector2(-10, 3), Vector2(-3.5, 3), Vector2(3.5, 3), Vector2(10, 3), Vector2(-5, 9), Vector2(2, 9)]
	for p in seeds:
		_loval(c, p, 0.95, 1.5, xf, Color("ffd982"), Color(0, 0, 0, 0), 0.0, 0.0, 10)
	# 五裂萼片与短果柄
	var cap := PackedVector2Array()
	for i in range(10):
		var a := -PI * 0.5 + float(i) * PI / 5.0
		var r := 11.0 if i % 2 == 0 else 4.6
		cap.append(Vector2(cos(a) * r, -11.5 + sin(a) * r * 0.62))
	_lpoly(c, cap, xf, PINE_LIGHT, PINE, 1.0)
	_lline(c, Vector2(0, -13), Vector2(-1.5, -20.5), xf, Color("4d6d38"), 2.6)
	_lline(c, Vector2(-0.5, -14), Vector2(-1.8, -19.5), xf, Color("9fbe6d"), 1.0)


static func _food_apple(c: Control, xf: Transform2D) -> void:
	var body := _cubic(Vector2(0, -10), Vector2(-6, -16), Vector2(-18, -13), Vector2(-17, 0), 12)
	body.append_array(_cubic(Vector2(-17, 0), Vector2(-16, 12), Vector2(-6, 16), Vector2(0, 14), 12))
	body.append_array(_cubic(Vector2(0, 14), Vector2(6, 16), Vector2(16, 12), Vector2(17, 0), 12))
	body.append_array(_cubic(Vector2(17, 0), Vector2(18, -13), Vector2(6, -16), Vector2(0, -10), 12))
	_lpoly(c, body, xf, Color("d84640"), Color("7c2a2b"), 1.4)
	_loval(c, Vector2(-5, -2), 9.5, 11.0, xf, Color("f17a57", 0.55), Color(0, 0, 0, 0), 0.0, -0.2, 28)
	_lpline(c, _arc_pts(Vector2(1, 0), 13.0, 13.0, -0.3, 1.35, Transform2D(), 14), xf, Color("9e2a31", 0.55), 2.8)
	_loval(c, Vector2(-8, -5), 3.0, 5.8, xf, Color("ffe4cf", 0.82), Color(0, 0, 0, 0), 0.0, 0.32, 18)
	_lpline(c, _cubic(Vector2(0, -10), Vector2(-1, -15), Vector2(-3, -18), Vector2(-2, -21), 8), xf, Color("5f3d26"), 2.8)
	_lleaf(c, Vector2(-1, -16), Vector2(11, -21), 6.5, xf, Color("4d8b54"))


static func _food_orange(c: Control, xf: Transform2D) -> void:
	_loval(c, Vector2(0, 1.5), 16.0, 14.2, xf, Color("eb8a33"), Color("9e4f1f"), 1.35)
	_loval(c, Vector2(-4, -2.5), 10.5, 9.0, xf, Color("ffc568", 0.48), Color(0, 0, 0, 0), 0.0, -0.2, 28)
	_lpline(c, _arc_pts(Vector2(0, 1), 14.0, 12.5, 0.2, 1.4, Transform2D(), 12), xf, Color("c36223", 0.65), 2.2)
	for i in range(14):
		var a := _h(i * 3.7 + 1.0) * TAU
		var r := 4.0 + _h(i * 8.1) * 9.0
		_lcircle(c, Vector2(cos(a) * r, 1.5 + sin(a) * r * 0.84), 0.75, xf, Color("b65a22", 0.42))
	_lcircle(c, Vector2(0, -11.5), 2.6, xf, Color("7a8b3e"), Color("4e5f2b"), 0.8)
	_lleaf(c, Vector2(1, -11.5), Vector2(14, -18), 7.5, xf, Color("458252"))


static func _food_grapes(c: Control, xf: Transform2D) -> void:
	_lline(c, Vector2(0, -6), Vector2(4, -20), xf, Color("6d4b2d"), 2.8)
	_lleaf(c, Vector2(2, -15), Vector2(-13, -21), 9.0, xf, Color("4c8751"))
	var positions := [Vector2(0, -8), Vector2(-8.5, -4), Vector2(8.5, -4), Vector2(-5, 4.5), Vector2(5.5, 4.5), Vector2(0.5, 12)]
	var cols := [Color("8e629c"), Color("774d89"), Color("966da6"), Color("6c4581"), Color("875b96"), Color("5f3b73")]
	for i in range(positions.size()):
		_lcircle(c, positions[i], 7.4, xf, cols[i], Color("432750", 0.85), 1.15)
		_lcircle(c, positions[i] + Vector2(-2.0, -2.2), 2.4, xf, Color("d8c4e4", 0.55))
		_lcircle(c, positions[i] + Vector2(-2.6, -3.0), 1.0, xf, Color("fff5ff", 0.8))


static func _food_carrot(c: Control, xf: Transform2D) -> void:
	for i in range(5):
		var dx := float(i - 2) * 4.2
		_lpline(c, _cubic(Vector2(0, -8), Vector2(dx * 0.5, -13), Vector2(dx * 1.2, -17), Vector2(dx * 1.6, -22 + absf(dx) * 0.3), 8), xf, PINE if i % 2 == 0 else PINE_LIGHT, 2.6)
	var root := _cubic(Vector2(-9, -8), Vector2(-10, 0), Vector2(0, 13), Vector2(3, 18), 12)
	root.append_array(_cubic(Vector2(3, 18), Vector2(7, 10), Vector2(11, -1), Vector2(9, -8), 12))
	root.append_array(_arc_pts(Vector2(0, -8), 9.0, 3.4, 0.0, -PI, Transform2D(), 10))
	_lpoly(c, root, xf, Color("eb7a2e"), Color("8e421c"), 1.3)
	_lpline(c, _cubic(Vector2(-4, -6), Vector2(-4, 2), Vector2(-1, 8), Vector2(2, 13), 10), xf, Color("ffc06a", 0.75), 2.4)
	for p in [Vector2(-5, -2), Vector2(1, 3), Vector2(-1, 8)]:
		_lline(c, p, p + Vector2(4, -0.6), xf, Color("b95020", 0.65), 1.1)


static func _food_cabbage(c: Control, xf: Transform2D) -> void:
	# 外叶与奶白菜帮层叠
	for side in [-1.0, 1.0]:
		var leaf := _cubic(Vector2(0, 16), Vector2(float(side) * 16.0, 14), Vector2(float(side) * 20.0, -2), Vector2(float(side) * 11.0, -18), 12)
		leaf.append_array(_cubic(Vector2(float(side) * 11.0, -18), Vector2(float(side) * 4.0, -12), Vector2(float(side) * 3.0, 4), Vector2(0, 16), 10))
		_lpoly(c, leaf, xf, Color("86b878") if side < 0 else Color("9bc98c"), Color("4a7648"), 1.25)
		_lline(c, Vector2(float(side) * 2.0, 12), Vector2(float(side) * 10.0, -13), xf, Color("e8f0cf"), 2.6)
		for u in [0.3, 0.55, 0.75]:
			var p := Vector2(lerpf(float(side) * 2.0, float(side) * 10.0, float(u)), lerpf(12.0, -13.0, float(u)))
			_lline(c, p, p + Vector2(float(side) * 5.5, -2.5), xf, Color("5f8e58", 0.65), 0.8)
	var heart := _cubic(Vector2(0, 16), Vector2(-11, 10), Vector2(-10, -8), Vector2(0, -20), 12)
	heart.append_array(_cubic(Vector2(0, -20), Vector2(10, -8), Vector2(11, 10), Vector2(0, 16), 12))
	_lpoly(c, heart, xf, Color("f2efd2"), Color("6e945d"), 1.2)
	_lline(c, Vector2(0, 14), Vector2(0, -16), xf, Color("d5dcb2"), 1.6)
	for u in [0.2, 0.45, 0.7]:
		_lline(c, Vector2(0, lerpf(10, -12, u)), Vector2(-6, lerpf(6, -16, u)), xf, Color("a9c28d", 0.8), 0.8)
		_lline(c, Vector2(0, lerpf(10, -12, u)), Vector2(6, lerpf(6, -16, u)), xf, Color("a9c28d", 0.8), 0.8)


static func _food_mushroom(c: Control, xf: Transform2D) -> void:
	var stem := PackedVector2Array([Vector2(-6.5, 1), Vector2(-8.5, 14), Vector2(8.5, 14), Vector2(6.5, 1)])
	_lpoly(c, stem, xf, Color("efe1c4"), Color("8f7353"), 1.25)
	_loval(c, Vector2(3, 9), 4.0, 5.0, xf, Color("d2bc96", 0.55), Color(0, 0, 0, 0), 0.0)
	_loval(c, Vector2(0, 2.2), 17.0, 4.6, xf, Color("c5a57a"), Color("7c5c3d"), 1.0)
	for x in [-11.0, -6.0, 0.0, 6.0, 11.0]:
		_lline(c, Vector2(x * 0.55, 2.5), Vector2(x, 4.8), xf, Color("8b6b48", 0.65), 0.8)
	var cap := _cubic(Vector2(-18, 2), Vector2(-20, -15), Vector2(20, -15), Vector2(18, 2), 22)
	cap.append_array(_arc_pts(Vector2(0, 2), 18.0, 4.2, 0.0, PI, Transform2D(), 16))
	_lpoly(c, cap, xf, Color("8f5b38"), Color("563620"), 1.35)
	_loval(c, Vector2(-4, -6), 11.0, 6.5, xf, Color("bc8458", 0.62), Color(0, 0, 0, 0), 0.0, -0.12, 26)
	for p in [Vector2(-9, -4), Vector2(-3, -9), Vector2(5, -7), Vector2(10, -3), Vector2(0, -3), Vector2(-12, -1)]:
		_loval(c, p, 1.7, 1.2, xf, Color("dfc29a", 0.8), Color(0, 0, 0, 0), 0.0)


static func _food_potato(c: Control, xf: Transform2D) -> void:
	var pts := PackedVector2Array()
	for i in range(32):
		var a := TAU * float(i) / 32.0
		var mod := 1.0 + 0.06 * sin(a * 3.0 + 0.6) + 0.04 * cos(a * 5.0)
		pts.append(Vector2(cos(a) * 16.5 * mod, sin(a) * 12.5 * mod))
	_lpoly(c, pts, xf, Color("c89b62"), Color("765533"), 1.35)
	_loval(c, Vector2(-4, -3), 10.0, 7.0, xf, Color("e6c38d", 0.55), Color(0, 0, 0, 0), 0.0)
	for p in [Vector2(-8, -4), Vector2(4, -6), Vector2(9, 3), Vector2(-3, 6), Vector2(-11, 4), Vector2(2, 1)]:
		_lcircle(c, p, 1.2, xf, Color("8c6339", 0.72))
		_arc(c, xf * p, 2.3 * _k_of(xf), 1.4 * _k_of(xf), PI, TAU, Color("f1d7aa", 0.7), 0.8)


static func _food_walnut(c: Control, xf: Transform2D) -> void:
	_loval(c, Vector2(0, 2), 15.0, 12.0, xf, Color("c48a4d"), Color("714723"), 1.3)
	var lobes := [Vector2(-8, -3), Vector2(0, -6), Vector2(8, -3), Vector2(-8, 5), Vector2(0, 7), Vector2(8, 5)]
	for i in range(lobes.size()):
		_loval(c, lobes[i], 6.2, 5.6, xf, Color("d59e60") if i % 2 == 0 else Color("c88e52"), Color("8c5a2d", 0.7), 0.85)
		_arc(c, xf * (lobes[i] + Vector2(-1.5, -1.5)), 3.4 * _k_of(xf), 2.5 * _k_of(xf), PI, PI * 1.8, Color("f4cf92", 0.8), 1.0)
	_lpline(c, PackedVector2Array([Vector2(0, -12), Vector2(-2, -6), Vector2(2, 0), Vector2(-1, 6), Vector2(0, 13)]), xf, Color("7a4c25"), 1.4)


static func _food_jujube(c: Control, xf: Transform2D) -> void:
	for pair in [[Vector2(-7, 2), -0.35], [Vector2(8, -1), 0.32]]:
		var sub := xf * Transform2D(float(pair[1]), Vector2(pair[0]))
		_loval(c, Vector2.ZERO, 8.2, 13.0, sub, Color("aa2e34"), Color("5e1b22"), 1.25)
		_loval(c, Vector2(-2.5, -2), 3.5, 8.5, sub, Color("dc5c55", 0.62), Color(0, 0, 0, 0), 0.0)
		_lpline(c, PackedVector2Array([Vector2(-3, -8), Vector2(-4, -2), Vector2(-2.5, 5)]), sub, Color("771f27", 0.55), 0.9)
		_lcircle(c, Vector2(0, -12), 1.5, sub, Color("6b4428"))


static func _food_longan(c: Control, xf: Transform2D) -> void:
	_lcircle(c, Vector2(-8, -3), 9.6, xf, Color("b98b53"), Color("6f4f2c"), 1.2)
	_lcircle(c, Vector2(9, -5), 9.2, xf, Color("c39861"), Color("6f4f2c"), 1.2)
	for p in [Vector2(-11, -6), Vector2(-5, 0), Vector2(7, -8), Vector2(12, -2)]:
		_lcircle(c, p, 0.85, xf, Color("7e5933", 0.65))
	# 剥开半颗露出琥珀果肉
	_lcircle(c, Vector2(1, 8), 10.2, xf, Color("a77b48"), Color("6f4f2c"), 1.2)
	_lcircle(c, Vector2(1, 8), 8.0, xf, Color("f2cf85"), Color("d29e52"), 1.0)
	_loval(c, Vector2(3.5, 9.5), 3.4, 3.0, xf, Color("4e2f22"), Color(0, 0, 0, 0), 0.0)
	_lcircle(c, Vector2(-2.5, 5.2), 2.2, xf, Color("fff1c4", 0.75))


static func _food_pinenut(c: Control, xf: Transform2D) -> void:
	var tri := PackedVector2Array()
	tri.append_array(_cubic(Vector2(0, -10), Vector2(7, -5), Vector2(7, 7), Vector2(0, 10), 10))
	tri.append_array(_cubic(Vector2(0, 10), Vector2(-7, 7), Vector2(-7, -5), Vector2(0, -10), 10))
	for pair in [[Vector2(-9, 3), -0.42], [Vector2(9, 4), 0.38], [Vector2(0, -5), 0.06]]:
		var sub := xf * Transform2D(float(pair[1]), Vector2(pair[0]))
		_lpoly(c, tri, sub, Color("dfc18d"), Color("7f5a32"), 1.15)
		_lpline(c, PackedVector2Array([Vector2(-1.8, -7), Vector2(-2.2, 0), Vector2(-1, 7)]), sub, Color("f8e6bd"), 1.3)
		_lcircle(c, Vector2(0, 9), 1.8, sub, Color("8c6338"))


static func _food_chestnut(c: Control, xf: Transform2D) -> void:
	for pair in [[Vector2(-8, 2), -0.22], [Vector2(9, 0), 0.28]]:
		var sub := xf * Transform2D(float(pair[1]), Vector2(pair[0]))
		_loval(c, Vector2(0, -1), 11.0, 12.5, sub, Color("6e3524"), Color("3f1e15"), 1.3)
		_loval(c, Vector2(-3, -4), 4.8, 6.0, sub, Color("b7643e", 0.62), Color(0, 0, 0, 0), 0.0)
		_loval(c, Vector2(0, 9.5), 7.5, 3.2, sub, Color("d9b47d"), Color("8a6038"), 0.9)
		_loval(c, Vector2(-3.5, -6.5), 1.8, 3.0, sub, Color("ffd5a8", 0.7), Color(0, 0, 0, 0), 0.0, -0.3)


static func _food_egg(c: Control, xf: Transform2D) -> void:
	var pts := PackedVector2Array()
	for i in range(32):
		var a := TAU * float(i) / 32.0
		var w := 11.2 * (0.88 + 0.12 * (1.0 - sin(a)))
		pts.append(Vector2(cos(a) * w, sin(a) * 14.8))
	_lpoly(c, pts, xf, Color("f4e6c8"), Color("977b58"), 1.3)
	_loval(c, Vector2(3.5, 4), 6.0, 9.0, xf, Color("d8bf96", 0.48), Color(0, 0, 0, 0), 0.0)
	_loval(c, Vector2(-4.2, -5.5), 2.8, 5.5, xf, Color("fffaf0", 0.9), Color(0, 0, 0, 0), 0.0, -0.25)
	for p in [Vector2(-4, 3), Vector2(4, 6), Vector2(2, -4), Vector2(-2, 9)]:
		_lcircle(c, p, 0.65, xf, Color("b48d60", 0.6))


static func _food_milk(c: Control, xf: Transform2D) -> void:
	var bottle := _cubic(Vector2(-5.5, -19), Vector2(-5.5, -12), Vector2(-11, -11), Vector2(-11, -4), 8)
	bottle.append_array(_cubic(Vector2(-11, -4), Vector2(-11, 16), Vector2(11, 16), Vector2(11, -4), 10))
	bottle.append_array(_cubic(Vector2(11, -4), Vector2(11, -11), Vector2(5.5, -12), Vector2(5.5, -19), 8))
	bottle.append_array(_arc_pts(Vector2(0, -19), 5.5, 2.0, 0.0, -PI, Transform2D(), 8))
	_lpoly(c, bottle, xf, Color("f6f2e4"), Color("758e95"), 1.3)
	_lpoly(c, PackedVector2Array([Vector2(-10, -2), Vector2(10, -2), Vector2(10, 5), Vector2(-10, 5)]), xf, Color("7fa9b8"), Color(0, 0, 0, 0), 0.0)
	# 水滴小标记，无文字
	_lpoly(c, PackedVector2Array([Vector2(0, -1), Vector2(2.8, 2.6), Vector2(0, 4.2), Vector2(-2.8, 2.6)]), xf, Color("f6fbff"), Color(0, 0, 0, 0), 0.0)
	_loval(c, Vector2(0, -20.5), 6.8, 2.8, xf, Color("b8cfd6"), Color("5d7a84"), 1.1)
	_lline(c, Vector2(-7.5, -2), Vector2(-7.5, 12), xf, Color("ffffff", 0.85), 2.2)


static func _food_flour(c: Control, xf: Transform2D) -> void:
	var bag := _cubic(Vector2(-7, -13), Vector2(-17, -7), Vector2(-17, 10), Vector2(-11, 15), 10)
	bag.append_array(_arc_pts(Vector2(0, 14), 11.0, 3.2, PI, 0.0, Transform2D(), 10))
	bag.append_array(_cubic(Vector2(11, 15), Vector2(17, 10), Vector2(17, -7), Vector2(7, -13), 10))
	_lpoly(c, bag, xf, Color("ead7b7"), Color("8c6d48"), 1.35)
	_lpoly(c, PackedVector2Array([Vector2(-7, -13), Vector2(-10, -21), Vector2(-2, -18), Vector2(2, -21), Vector2(10, -20), Vector2(7, -13)]), xf, Color("e2cca6"), Color("8c6d48"), 1.2)
	_lpline(c, PackedVector2Array([Vector2(-8, -12), Vector2(8, -12)]), xf, Color("a65d3b"), 2.2)
	# 麦穗纹样
	_lline(c, Vector2(0, 10), Vector2(0, -5), xf, Color("b68a3e"), 1.3)
	for u in [0.0, 3.5, 7.0]:
		_lleaf(c, Vector2(0, 6 - u), Vector2(-4.5, 1.5 - u), 3.0, xf, Color("d8ad56"), Color("f4d994"))
		_lleaf(c, Vector2(0, 6 - u), Vector2(4.5, 1.5 - u), 3.0, xf, Color("d8ad56"), Color("f4d994"))
	_lpline(c, PackedVector2Array([Vector2(-10, 12), Vector2(10, 12)]), xf, Color("b4966c", 0.7), 1.0)


static func _food_parcel(c: Control, xf: Transform2D, pos: Vector2, size: float) -> void:
	_oval(c, pos + Vector2(0, size * 0.3), size * 0.38, size * 0.14, Color("5d3c1d", 0.2), Color(0, 0, 0, 0), 0.0)
	_lpoly(c, _round_rect_pts(Rect2(-14, -11, 28, 24), 6.0, 5), xf, Color("d8b17a"), Color("7d5935"), 1.3)
	_lline(c, Vector2(0, -11), Vector2(0, 13), xf, Color("8f4434"), 2.0)
	_lline(c, Vector2(-14, 1), Vector2(14, 1), xf, Color("8f4434"), 2.0)
	_oval(c, xf * Vector2(-4, -12), 4.5 * _k_of(xf), 3.0 * _k_of(xf), Color("b95544"), PLUM, 0.9, 0.4)
	_oval(c, xf * Vector2(4, -12), 4.5 * _k_of(xf), 3.0 * _k_of(xf), Color("b95544"), PLUM, 0.9, -0.4)


static func _is_bg(data: PackedByteArray, idx: int) -> bool:
	var o := idx * 4
	var r := int(data[o])
	var g := int(data[o + 1])
	var b := int(data[o + 2])
	var mn := mini(r, mini(g, b))
	var mx := maxi(r, maxi(g, b))
	return mn >= 202 and (mx - mn) <= 42


static func _item_texture(name: String) -> Texture2D:
	if _tex_cache.has(name):
		return _tex_cache[name]
	if not (MenuArt.ITEMS.has(name) or MenuArt.EXTRA.has(name)):
		return null
	var src: AtlasTexture = MenuArt.image(name)
	var im := src.get_image() if src != null else null
	if im == null or im.is_empty():
		return null
	im.convert(Image.FORMAT_RGBA8)
	im.clear_mipmaps()
	var w := im.get_width()
	var h := im.get_height()
	var data := im.get_data()
	var stack: Array[int] = []
	for x in range(w):
		for id in [x, (h - 1) * w + x]:
			var idx := int(id)
			if data[idx * 4 + 3] != 0 and _is_bg(data, idx):
				data[idx * 4 + 3] = 0
				stack.append(idx)
	for y in range(h):
		for id in [y * w, y * w + w - 1]:
			var idx := int(id)
			if data[idx * 4 + 3] != 0 and _is_bg(data, idx):
				data[idx * 4 + 3] = 0
				stack.append(idx)
	while not stack.is_empty():
		var idx: int = stack.pop_back()
		var px := idx % w
		if px > 0 and data[(idx - 1) * 4 + 3] != 0 and _is_bg(data, idx - 1):
			data[(idx - 1) * 4 + 3] = 0
			stack.append(idx - 1)
		if px < w - 1 and data[(idx + 1) * 4 + 3] != 0 and _is_bg(data, idx + 1):
			data[(idx + 1) * 4 + 3] = 0
			stack.append(idx + 1)
		var py := floori(float(idx) / float(w))
		if py > 0:
			var nup := idx - w
			if data[nup * 4 + 3] != 0 and _is_bg(data, nup):
				data[nup * 4 + 3] = 0
				stack.append(nup)
		if py < h - 1:
			var ndown := idx + w
			if data[ndown * 4 + 3] != 0 and _is_bg(data, ndown):
				data[ndown * 4 + 3] = 0
				stack.append(ndown)
	var before := data.duplicate()
	for i in range(w * h):
		var o := i * 4
		if before[o + 3] == 0:
			continue
		var px := i % w
		var edge := (px > 0 and before[(i - 1) * 4 + 3] == 0) or (px < w - 1 and before[(i + 1) * 4 + 3] == 0)
		if not edge and i >= w and i < (h - 1) * w:
			edge = before[(i - w) * 4 + 3] == 0 or before[(i + w) * 4 + 3] == 0
		if edge:
			var mn := mini(int(before[o]), mini(int(before[o + 1]), int(before[o + 2])))
			if mn >= 192:
				data[o + 3] = clampi(int((248.0 - float(mn)) * 4.8), 35, 230)
	var clean := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	var used := clean.get_used_rect()
	if used.size.x < 4 or used.size.y < 4:
		return null
	var x0 := maxi(0, used.position.x - 3)
	var y0 := maxi(0, used.position.y - 3)
	var x1 := mini(w, used.end.x + 3)
	var y1 := mini(h, used.end.y + 3)
	var sub := clean.get_region(Rect2i(x0, y0, x1 - x0, y1 - y0))
	var out := ImageTexture.create_from_image(sub)
	if out != null:
		_tex_cache[name] = out
	return out


# ---------------------------------------------------------------------------
# 二、略高视角的双层草莓奶油圆蛋糕
# ---------------------------------------------------------------------------

static func _cake_spots(s: Dictionary) -> Array[Vector2]:
	var raw := _to_array(s.get("spots", []))
	var out: Array[Vector2] = []
	for i in range(5):
		if i < raw.size() and raw[i] is Vector2:
			out.append(raw[i])
		else:
			var a := float(i) * TAU / 5.0
			out.append(Vector2(300.0 + 174.0 * sin(a), 161.0 - 95.0 * cos(a)))
	return out


static func _cake_band(off0: float, off1: float, wobble: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(45):
		var a := PI * (1.0 - float(i) / 44.0)
		pts.append(Vector2(196.0 * cos(a), 107.0 * sin(a) + off0))
	for i in range(45):
		var a := PI * float(i) / 44.0
		var x := 196.0 * cos(a)
		var wav := wobble * sin(x * 0.095) + wobble * 0.45 * sin(x * 0.23 + 1.2)
		pts.append(Vector2(x, 107.0 * sin(a) + off1 + wav))
	return pts


static func _cake_yfront(x: float, off: float = 0.0) -> float:
	var a := acos(clampf(x / 196.0, -0.9995, 0.9995))
	return 161.0 + 107.0 * sin(a) + off


static func _paint_cake(c: Control, s: Dictionary, t: float) -> void:
	var spots := _cake_spots(s)
	var raw_top := _to_array(s.get("toppings", []))
	var tops: Array[int] = []
	for i in range(5):
		var v := int(raw_top[i]) if i < raw_top.size() else -1
		tops.append(v if v >= -1 and v <= 2 else -1)
	var cursor := int(s.get("cursor", 0))
	_cake_plate(c)
	_cake_props(c, t)
	_cake_side(c)
	_cake_top(c, t)
	_bottom_cream_ribbon(c)
	_top_cream_ribbon(c)
	if cursor >= 0 and cursor < 5:
		var cp := spots[cursor]
		_circle(c, cp, 37.0, Color("ffd36b", 0.04))
		_circle(c, cp, 31.5, Color("ffd36b", 0.055))
		_circle(c, cp, 26.5, Color("ffe9a8", 0.055))
	var order := [0, 1, 2, 3, 4]
	for a in range(1, 5):
		var key: int = order[a]
		var b := a - 1
		while b >= 0 and spots[order[b]].y > spots[key].y:
			order[b + 1] = order[b]
			b -= 1
		order[b + 1] = key
	for idx in order:
		var p := spots[idx]
		if tops[idx] == -1:
			_cake_empty_nest(c, p, t)
		elif tops[idx] == 0:
			_cream_shell(c, p + Vector2(0, 10), 10.5)
			_draw_food(c, "草莓", p, 37.0, (_h(float(idx) * 5.1) - 0.5) * 0.22)
			for off in [Vector2(-6, -5), Vector2(4, -3), Vector2(-2, 3)]:
				_circle(c, p + off, 0.9, Color("ffffff", 0.9))
		elif tops[idx] == 1:
			_blueberry_cluster(c, p)
		else:
			_mint_topping(c, p)
	if cursor >= 0 and cursor < 5:
		_cursor_ring(c, spots[cursor], t)


static func _cake_plate(c: Control) -> void:
	_soft_shadow(c, Vector2(300, 275), 228.0, 86.0, 0.20)
	_oval(c, Vector2(300, 262), 234.0, 108.0, Color("fbf5e8"), Color("8c7b67"), 1.4, 0.0, Transform2D(), 64)
	_oval(c, Vector2(300, 261), 226.0, 102.0, Color("fffaf0"), Color("9cb9b0"), 1.2, 0.0, Transform2D(), 64)
	_arc(c, Vector2(300, 261), 219.0, 96.0, 0.0, TAU, Color("5d8b80", 0.62), 2.0, Transform2D(), 64)
	_arc(c, Vector2(300, 261), 213.0, 91.0, 0.15, PI - 0.15, Color("ffffff", 0.92), 2.4, Transform2D(), 40)
	for i in range(20):
		var a := TAU * float(i) / 20.0
		var p := Vector2(300.0 + cos(a) * 221.0, 261.0 + sin(a) * 98.5)
		_circle(c, p, 1.6, Color("c45a67", 0.52))
	# 金边蛋糕垫纸与前缘蕾丝小孔
	_oval(c, Vector2(300, 253), 204.0, 110.0, Color("d6af63"), Color("967031"), 1.2, 0.0, Transform2D(), 56)
	_oval(c, Vector2(300, 251), 200.0, 107.0, Color("fff7e6"), Color("d5bfa0"), 1.0, 0.0, Transform2D(), 56)
	for i in range(22):
		var a := PI * float(i) / 21.0
		var p := Vector2(300.0 + cos(a) * 201.0, 252.0 + sin(a) * 108.5)
		_circle(c, p, 2.2, Color("d6b778", 0.65))


static func _cake_props(c: Control, _t: float) -> void:
	# 右侧银蛋糕铲与左侧散落的小草莓、薄荷
	_soft_shadow(c, Vector2(538, 344), 38.0, 10.0, 0.16)
	var xf := _box(Vector2(534, 334), -0.32)
	_lpoly(c, PackedVector2Array([Vector2(-34, -5), Vector2(-3, -16), Vector2(5, 8)]), xf, Color("d9dfdc"), Color("6f7c7b"), 1.3)
	_lpoly(c, PackedVector2Array([Vector2(-31, -4.5), Vector2(-4, -13.5), Vector2(0, -8)]), xf, Color("ffffff", 0.78), Color(0, 0, 0, 0), 0.0)
	_lpline(c, PackedVector2Array([Vector2(-24, -2), Vector2(-8, -4), Vector2(-2, 1)]), xf, Color("c84c5c", 0.7), 2.2)
	_lpline(c, PackedVector2Array([Vector2(2, -2), Vector2(15, -1)]), xf, Color("aab5b3"), 6.0)
	_lpoly(c, _round_rect_pts(Rect2(11, -6.5, 38, 13), 6.0, 5), xf, WOOD_MID, WOOD_DARK, 1.3)
	_lpline(c, PackedVector2Array([Vector2(16, -3), Vector2(43, -2.5)]), xf, WOOD_LIGHT, 1.8)
	_lcircle(c, Vector2(18, 0), 1.8, xf, GOLD_LIGHT, GOLD_DARK, 0.7)
	_lcircle(c, Vector2(41, 0), 1.8, xf, GOLD_LIGHT, GOLD_DARK, 0.7)
	_draw_food(c, "草莓", Vector2(88, 290), 31.0, -0.22)
	_draw_food(c, "草莓", Vector2(58, 344), 32.0, -0.34)
	_draw_food(c, "草莓", Vector2(86, 356), 29.0, 0.28)
	_mint_leaf(c, Vector2(76, 350), Vector2(104, 336), 11.0, Color("4e915b"))
	_mint_leaf(c, Vector2(76, 351), Vector2(64, 330), 10.0, Color("3f7d4d"))
	for i in range(12):
		var p := Vector2(450.0 + _h(i * 4.7) * 46.0, 362.0 + _h(i * 9.3) * 12.0)
		_circle(c, p, 1.1 + _h(i) * 0.9, Color("d9a760", 0.72))


static func _cake_side(c: Control) -> void:
	var xf := Transform2D(0.0, Vector2(300, 161))
	_poly(c, _map_pts(_cake_band(0, 91), Transform2D(0.0, Vector2(303, 166))), Color("6b3b1d", 0.18))
	_poly(c, _map_pts(_cake_band(0, 91), xf), Color("e8b56b"))
	# 两层海绵与草莓奶油夹心
	_lpoly(c, _cake_band(10, 36), xf, Color("efc57d"))
	_lpoly(c, _cake_band(35, 55), xf, Color("fff0dc"))
	_lpoly(c, _cake_band(38, 41.5), xf, Color("f6cfd0"))
	_lpoly(c, _cake_band(42.5, 49.5, 1.3), xf, Color("cc4054"))
	_lpoly(c, _cake_band(50, 53), xf, Color("f8d8d3"))
	_lpoly(c, _cake_band(54, 85), xf, Color("e7b268"))
	# 海绵气孔与草莓果粒
	for layer in range(2):
		var lo := 16.0 if layer == 0 else 58.0
		var hi := 32.0 if layer == 0 else 80.0
		for i in range(26):
			var x := -172.0 + _h(i * 5.3 + layer * 91.0) * 344.0
			var y := _cake_yfront(x, lerpf(lo, hi, _h(i * 8.9 + layer * 31.0)))
			_oval(c, Vector2(300 + x, y), 1.2 + _h(i + 3.0) * 0.9, 0.8 + _h(i + 8.0) * 0.6, Color("b87d3b", 0.46), Color(0, 0, 0, 0), 0.0)
			if i % 3 == 0:
				_circle(c, Vector2(300 + x - 0.9, y - 0.8), 0.65, Color("fff0c8", 0.7))
	for i in range(22):
		var x := -166.0 + _h(i * 13.7 + 4.0) * 332.0
		var y := _cake_yfront(x, lerpf(43.0, 49.0, _h(i * 2.9 + 5.0)))
		_oval(c, Vector2(300 + x, y), 2.8, 1.7, Color("e56a74") if i % 2 == 0 else Color("a82b3e"), Color(0, 0, 0, 0), 0.0)
	# 圆柱体体积明暗
	_grad_x(c, _cake_band(3, 88), xf, -194.0, 194.0, 24, Color("6d3c1c", 0.10), Color("fff4d6", 0.0), Color("542b12", 0.23))
	# 果酱自然垂滴
	for drip in [[-142.0, 28.0], [-68.0, 22.0], [24.0, 30.0], [118.0, 24.0], [164.0, 19.0]]:
		var x: float = drip[0]
		var len_d: float = drip[1]
		var y0 := _cake_yfront(x, 4.0)
		var pts := PackedVector2Array([Vector2(300 + x - 4.5, y0), Vector2(300 + x - 3.6, y0 + len_d), Vector2(300 + x + 3.6, y0 + len_d), Vector2(300 + x + 4.5, y0)])
		_poly(c, pts, Color("d64d60", 0.9), Color("a52e41", 0.7), 0.8)
		_circle(c, Vector2(300 + x, y0 + len_d), 4.0, Color("d64d60"), Color("a52e41", 0.7), 0.8)
		_circle(c, Vector2(300 + x - 1.2, y0 + len_d - 1.2), 1.2, Color("ffd0d0", 0.8))
	# 顶面淋下来的波浪奶油裙边
	var glaze_local := _cake_band(-1.0, 13.0, 3.3)
	_lpoly(c, glaze_local, xf, Color("fff7e7"), Color("d3b186", 0.85), 1.2)
	_arc(c, Vector2(300, 161 + 7), 192.0, 105.0, 0.2, PI - 0.2, Color("ffffff", 0.95), 2.2, Transform2D(), 36)
	_poly(c, _map_pts(_cake_band(84, 91), xf), Color("d6984f", 0.5))
	_pline(c, _map_pts(_cake_band(89.5, 89.5), xf), Color("8f5a2c", 0.55), 1.3)


static func _cake_top(c: Control, t: float) -> void:
	_oval(c, Vector2(300, 161), 196.0, 107.0, Color("fff3df"), Color("b98d62"), 1.5, 0.0, Transform2D(), 64)
	_oval(c, Vector2(300, 159), 188.0, 100.0, Color("fff9ee"), Color(0, 0, 0, 0), 0.0, 0.0, Transform2D(), 64)
	_oval(c, Vector2(292, 151), 150.0, 78.0, Color("ffffff", 0.36), Color(0, 0, 0, 0), 0.0, 0.0, Transform2D(), 56)
	# 抹刀旋纹与淡淡草莓酱大理石纹
	for i in range(7):
		var r := 42.0 + float(i) * 23.0
		var a0 := -0.4 + float(i) * 0.9
		_arc(c, Vector2(300, 161), r, r * 0.545, a0, a0 + PI * 1.25, Color("dfc097", 0.35), 2.0, Transform2D(), 28)
		_arc(c, Vector2(300, 159.5), r - 2.0, (r - 2.0) * 0.545, a0 + 0.2, a0 + PI * 1.1, Color("ffffff", 0.78), 1.8, Transform2D(), 24)
	for r in [76.0, 122.0, 154.0]:
		_arc(c, Vector2(300, 161), r, r * 0.54, -0.2 + r * 0.03, 1.6 + r * 0.03, Color("df7180", 0.14), 6.0, Transform2D(), 24)
	# 铺粉：奶粉团与细白糖粒
	for i in range(9):
		var a := _h(i * 6.1 + 2.0) * TAU
		var rr := sqrt(_h(i * 3.3 + 1.0)) * 138.0
		_oval(c, Vector2(300 + cos(a) * rr, 161 + sin(a) * rr * 0.54), 16.0 + _h(i) * 16.0, 7.0 + _h(i + 4) * 8.0, Color("ffffff", 0.24), Color(0, 0, 0, 0), 0.0, _h(i) * 0.5)
	for i in range(90):
		var a := _h(i * 7.71 + 3.0) * TAU
		var rr := sqrt(_h(i * 11.3 + 9.0)) * 176.0
		var p := Vector2(300.0 + cos(a) * rr, 161.0 + sin(a) * rr * 0.545)
		_circle(c, p, 0.75 + _h(i * 2.3) * 1.05, Color("ffffff", 0.9))
	# 正在落下的糖粉细雪（t=0 时也是完整构图）
	for i in range(20):
		var speed := 8.0 + _h(i + 70.0) * 7.0
		var yy := 20.0 + fposmod(_h(i * 9.7) * 68.0 + t * speed, 68.0)
		var xx := 208.0 + _h(i * 4.3 + 12.0) * 184.0 + sin(t * 1.4 + float(i)) * 3.0
		_circle(c, Vector2(xx, yy), 0.9 + _h(i * 2.1) * 0.8, Color("ffffff", 0.78))


static func _cream_shell(c: Control, p: Vector2, r: float) -> void:
	_oval(c, p + Vector2(0.8, r * 0.42), r * 1.12, r * 0.64, Color("c89f73", 0.34), Color(0, 0, 0, 0), 0.0)
	_oval(c, p, r * 1.05, r * 0.88, Color("fff5e2"), Color("c9a67d", 0.72), 0.95, 0.0, Transform2D(), 24)
	_poly(c, PackedVector2Array([p + Vector2(-r * 0.42, -r * 0.12), p + Vector2(r * 0.38, -r * 0.12), p + Vector2(r * 0.08, -r * 1.02)]), Color("fffaf0"))
	_arc(c, p + Vector2(0, r * 0.05), r * 0.64, r * 0.44, PI * 1.1, PI * 1.85, Color("ffffff"), 1.1, Transform2D(), 10)


static func _cream_bud(c: Control, p: Vector2, r: float) -> void:
	_oval(c, p, r * 1.08, r * 0.9, Color("fff5e2"), Color("c9a67d", 0.65), 0.9, 0.0, Transform2D(), 20)
	_oval(c, p + Vector2(-r * 0.1, -r * 0.22), r * 0.62, r * 0.58, Color("fffbf2"), Color(0, 0, 0, 0), 0.0, 0.0, Transform2D(), 16)


static func _sorted_ring_pts(center: Vector2, rx: float, ry: float, a0: float, a1: float, count: int) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for i in range(count):
		var a := lerpf(a0, a1, (float(i) + 0.5) / float(maxi(1, count)))
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	for a in range(1, pts.size()):
		var key := pts[a]
		var b := a - 1
		while b >= 0 and pts[b].y > key.y:
			pts[b + 1] = pts[b]
			b -= 1
		pts[b + 1] = key
	return pts


static func _top_cream_ribbon(c: Control) -> void:
	var center := Vector2(300, 161)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var mid := PackedVector2Array()
	var waves := 28
	var n := waves * 4
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var wav := sin(a * float(waves))
		var rxo := 188.0 + 9.0 + wav * 2.6
		var ryo := 102.0 + 5.0 + wav * 1.5
		outer.append(center + Vector2(cos(a) * rxo, sin(a) * ryo))
		inner.append(center + Vector2(cos(a) * (188.0 - 8.0), sin(a) * (102.0 - 4.5)))
		if i % 2 == 0:
			mid.append(center + Vector2(cos(a) * (188.0 + wav * 1.2), sin(a) * (102.0 + wav * 0.7)))
	for i in range(n - 1, -1, -1):
		outer.append(inner[i])
	_poly(c, outer, Color("fff4e1"), Color("c69e72", 0.78), 1.1)
	_pline(c, mid, Color("ffffff", 0.92), 1.6)
	var buds := _sorted_ring_pts(center, 188.0, 102.0, 0.0, TAU, 26)
	for p in buds:
		_cream_bud(c, p, 8.8)


static func _bottom_cream_ribbon(c: Control) -> void:
	var center := Vector2(300, 249)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var mid := PackedVector2Array()
	var n := 48
	for i in range(n + 1):
		var a := lerpf(0.05, PI - 0.05, float(i) / float(n))
		var wav := sin(a * 18.0)
		inner.append(center + Vector2(cos(a) * 184.0, sin(a) * 100.0))
		outer.append(center + Vector2(cos(a) * (193.0 + wav * 1.6), sin(a) * (109.0 + wav * 1.1)))
		mid.append(center + Vector2(cos(a) * 189.0, sin(a) * (104.0 + wav * 0.5)))
	# 沿内沿向左、外沿向右闭合。相同方向会横切圆弧，遮住夹心。
	outer.reverse()
	inner.append_array(outer)
	_poly(c, inner, Color("fff4e1"), Color("c69e72", 0.72), 1.0)
	_pline(c, mid, Color("ffffff", 0.85), 1.4)
	var buds := _sorted_ring_pts(center, 188.0, 104.0, 0.1, PI - 0.1, 15)
	for p in buds:
		_cream_bud(c, p, 7.4)


static func _mint_leaf(c: Control, base: Vector2, tip: Vector2, width: float, col: Color, vein: Color = Color("d7eec2")) -> void:
	var pts := _leaf_pts(base, tip, width, true, 0.05)
	_poly(c, pts, col, Color("275a3b", 0.85), 1.1)
	var delta := tip - base
	var side := Vector2(-delta.y, delta.x).normalized()
	var fold := PackedVector2Array()
	for i in range(7):
		var u := float(i) / 6.0
		fold.append(base.lerp(tip, u) + side * sin(u * PI) * width * 0.13)
	_pline(c, fold, Color("1e5034", 0.20), maxf(2.0, width * 0.28))
	_line(c, base.lerp(tip, 0.06), base.lerp(tip, 0.92), vein, 1.05)
	var dir := delta.normalized()
	var lv := PackedVector2Array()
	var rv := PackedVector2Array()
	for u in [0.26, 0.44, 0.62, 0.77]:
		var p := base.lerp(tip, float(u))
		var spread := width * 0.25 * (1.0 - float(u) * 0.45)
		var root := p + dir * width * 0.04
		lv.append(root)
		lv.append(p + dir * width * 0.18 + side * spread)
		rv.append(root)
		rv.append(p + dir * width * 0.18 - side * spread)
	_pline(c, lv, Color(vein, 0.62), 0.8)
	_pline(c, rv, Color(vein, 0.62), 0.8)


static func _star_pts(center: Vector2, r_out: float, r_in: float, count: int = 5, rot: float = -PI * 0.5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(count * 2):
		var a := rot + float(i) * PI / float(count)
		var r := r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts


static func _sparkle(c: Control, p: Vector2, r: float, col: Color) -> void:
	_poly(c, PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.24, 0), p + Vector2(0, r), p + Vector2(-r * 0.24, 0)]), col)
	_poly(c, PackedVector2Array([p + Vector2(-r, 0), p + Vector2(0, -r * 0.24), p + Vector2(r, 0), p + Vector2(0, r * 0.24)]), col)
	_circle(c, p, r * 0.2, Color("fffdf2"))


static func _cake_empty_nest(c: Control, p: Vector2, t: float) -> void:
	_oval(c, p + Vector2(0, 3.5), 17.5, 10.5, Color("b98d63", 0.35), Color(0, 0, 0, 0), 0.0)
	_oval(c, p, 14.8, 9.6, Color("fff5e2"), Color("caa57b", 0.85), 1.0, 0.0, Transform2D(), 28)
	for i in range(6):
		var a := TAU * float(i) / 6.0
		_circle(c, p + Vector2(cos(a) * 8.8, sin(a) * 5.8), 4.4, Color("fffaf0"))
	_oval(c, p, 8.8, 5.2, Color("ead3b0"), Color("caa57b", 0.75), 0.9, 0.0, Transform2D(), 22)
	_arc(c, p, 4.6, 2.4, 0.1, PI - 0.1, Color("b99268", 0.5), 1.0, Transform2D(), 10)
	_dash_arc(c, p, 22.5, Color("a64d5e", 0.72), 1.55, 12, 0.58, t * 0.14)


static func _blueberry_one(c: Control, p: Vector2, r: float, base_col: Color) -> void:
	_circle(c, p, r, base_col, Color("272e4e"), 1.2)
	_circle(c, p + Vector2(-r * 0.2, -r * 0.22), r * 0.66, Color("8595bd", 0.34))
	_circle(c, p + Vector2(-r * 0.36, -r * 0.38), r * 0.19, Color("e9efff", 0.88))
	_poly(c, _star_pts(p + Vector2(r * 0.12, -r * 0.2), r * 0.33, r * 0.14, 5, -PI * 0.5), Color("293252"))
	_circle(c, p + Vector2(r * 0.12, -r * 0.2), r * 0.08, Color("6d79a3"))


static func _blueberry_cluster(c: Control, p: Vector2) -> void:
	_oval(c, p + Vector2(0, 12), 20.0, 6.5, Color("9a7352", 0.34), Color(0, 0, 0, 0), 0.0)
	_mint_leaf(c, p + Vector2(-4, 9), p + Vector2(-20, 10), 8.0, Color("4b8b5a"))
	_cream_shell(c, p + Vector2(0, 8), 11.0)
	_blueberry_one(c, p + Vector2(0, -6), 11.0, Color("56648f"))
	_blueberry_one(c, p + Vector2(-9, 4), 10.4, Color("47547e"))
	_blueberry_one(c, p + Vector2(9, 4.5), 10.6, Color("616f9b"))
	for off in [Vector2(-10, 0), Vector2(2, -11), Vector2(11, 1)]:
		_circle(c, p + off, 0.8, Color("ffffff", 0.85))


static func _mint_topping(c: Control, p: Vector2) -> void:
	_oval(c, p + Vector2(0, 12), 19.0, 6.5, Color("9a7352", 0.28), Color(0, 0, 0, 0), 0.0)
	_cream_shell(c, p + Vector2(0, 11), 10.5)
	_line(c, p + Vector2(0, 13), p + Vector2(0, -7), Color("3e7548"), 2.2)
	_mint_leaf(c, p + Vector2(-2, 7), p + Vector2(-25, -4), 13.5, Color("4a955c"))
	_mint_leaf(c, p + Vector2(2, 7), p + Vector2(25, -5), 13.5, Color("559f63"))
	_mint_leaf(c, p + Vector2(-1, 4), p + Vector2(-14, -21), 11.5, Color("3e8652"))
	_mint_leaf(c, p + Vector2(1, 4), p + Vector2(14, -20), 11.5, Color("62ad6c"))
	_mint_leaf(c, p + Vector2(0, 5), p + Vector2(1, -23), 9.5, Color("6ab474"))
	_circle(c, p + Vector2(-12, -4), 1.8, Color("eafff5", 0.88), Color("ffffff", 0.9), 0.6)
	_circle(c, p + Vector2(11, -9), 1.4, Color("eafff5", 0.88))


static func _cursor_ring(c: Control, p: Vector2, t: float) -> void:
	var r := 29.5 + sin(t * 3.2) * 0.8
	_arc(c, p, r, r, 0.0, TAU, Color("e9b645", 0.58), 1.05, Transform2D(), 64)
	for i in range(16):
		var a := TAU * float(i) / 16.0 + t * 0.38
		var pos := p + Vector2(cos(a), sin(a)) * r
		var pulse := 0.5 + 0.5 * sin(t * 4.2 + float(i) * 1.7)
		_circle(c, pos, 2.2 + pulse * 0.5, Color("f4c453"))
		_circle(c, pos, 0.95, Color("fffbe8"))
	var a1 := -PI * 0.5 + t * 0.8
	var a2 := PI * 0.72 - t * 0.55
	_sparkle(c, p + Vector2(cos(a1), sin(a1)) * (r + 2.5), 5.4, Color("f6c85f", 0.95))
	_sparkle(c, p + Vector2(cos(a2), sin(a2)) * (r + 2.0), 4.0, Color("ffe08a", 0.9))


# ---------------------------------------------------------------------------
# 三、窗格光影里的木茶托、薄瓷杯与倾壶注水
# ---------------------------------------------------------------------------

static func _cup_level_y(amount: float) -> float:
	return lerpf(304.0, 243.0, clampf(amount, 0.0, 1.0))


static func _pot_xform(pouring: bool, t: float) -> Transform2D:
	if pouring:
		var pos := Vector2(278.0 + sin(t * 6.5) * 1.0, 110.0 + sin(t * 8.2) * 1.1)
		var rot := 1.03 + sin(t * 5.4) * 0.01
		return _box(pos, rot)
	return _box(Vector2(184, 232), 0.0)


static func _tea_colors(dark: bool) -> Array[Color]:
	if dark:
		return [Color("6d2d1b", 0.90), Color("984428", 0.96), Color("421a12", 0.65), Color("d57b45", 0.42), Color("7a311c", 0.95)]
	return [Color("d68a2b", 0.86), Color("e9ab48", 0.95), Color("a95d1e", 0.55), Color("ffd980", 0.50), Color("d98c2c", 0.94)]


static func _paint_tea(c: Control, s: Dictionary, t: float) -> void:
	var amount := clampf(float(s.get("amount", 0.0)), 0.0, 1.0)
	var target := clampf(float(s.get("target", 0.0)), 0.0, 1.0)
	var pouring := bool(s.get("pouring", false))
	var dark := bool(s.get("dark", false))
	var cols := _tea_colors(dark)
	_tea_window(c, t)
	_tea_trivet(c)
	_tea_saucer(c, amount, dark, cols)
	_tea_scoop(c)
	_winter_sprig(c, Vector2(534, 356))
	_tea_cup_back(c, amount, dark, t)
	_oval(c, Vector2(190 if pouring else 184, 293), 50.0 if pouring else 58.0, 12.0, Color("4b2d19", 0.08 if pouring else 0.2))
	var pxf := _pot_xform(pouring, t)
	_tea_pot(c, pxf, pouring, amount, t)
	if pouring:
		var mouth := pxf * Vector2(127, -18)
		var land_y := _cup_level_y(amount) if amount > 0.01 else 302.0
		var landing := Vector2(398.0 + sin(t * 7.5) * 2.2, land_y)
		var flow_ang := Vector2(14, -18).angle() + pxf.get_rotation()
		_tea_stream(c, mouth, landing, flow_ang, cols, t)
	_tea_cup_front(c, amount, target, dark, t)
	# 热气在杯口、壶盖气孔与注水落点轻轻升起
	var steam_alpha := 0.34 + 0.46 * clampf(amount * 2.0, 0.0, 1.0)
	var sy := minf(_cup_level_y(amount), 244.0) - 3.0
	_steam_wisp(c, Vector2(392, sy), 78.0, 0.2, t, steam_alpha)
	_steam_wisp(c, Vector2(414, sy - 3), 92.0, 1.9, t, steam_alpha * 0.95)
	_steam_wisp(c, Vector2(435, sy), 74.0, 3.6, t, steam_alpha * 0.85)
	var vent := pxf * Vector2(11, -66)
	_steam_wisp(c, vent, 38.0 if pouring else 68.0, 0.8, t, 0.42)
	_steam_wisp(c, vent + Vector2(5, 2), 33.0 if pouring else 58.0, 2.7, t, 0.32)
	if pouring and amount > 0.04:
		_steam_wisp(c, Vector2(398, sy - 1), 48.0, 4.4, t * 1.4, 0.42)


static func _win_pt(u: float, v: float) -> Vector2:
	return Vector2(20, 18) + Vector2(82, 22) * u + Vector2(36, 62) * v


static func _tea_window(c: Control, t: float) -> void:
	_oval(c, Vector2(290, 210), 260.0, 152.0, Color("8ea7ad", 0.07), Color(0, 0, 0, 0), 0.0, -0.12, Transform2D(), 48)
	for u in range(5):
		for v in range(4):
			var quad := PackedVector2Array([_win_pt(u, v), _win_pt(u + 1, v), _win_pt(u + 1, v + 1), _win_pt(u, v + 1)])
			var alpha := 0.20 if (u + v) % 2 == 0 else 0.14
			_poly(c, quad, Color("fff0c2", alpha))
			if (u + v) % 3 == 0:
				_line(c, _win_pt(u, v), _win_pt(u + 1, v + 1), Color("5b4636", 0.10), 4.5)
	for u in range(6):
		var a := _win_pt(float(u), 0.0)
		var b := _win_pt(float(u), 4.0)
		_line(c, a, b, Color("5b4636", 0.045), 15.0)
		_line(c, a, b, Color("5b4636", 0.125), 6.5)
		_line(c, a + Vector2(2.5, 2.5), b + Vector2(2.5, 2.5), Color("fff8df", 0.28), 2.0)
	for v in range(5):
		var a := _win_pt(0.0, float(v))
		var b := _win_pt(5.0, float(v))
		_line(c, a, b, Color("5b4636", 0.045), 15.0)
		_line(c, a, b, Color("5b4636", 0.125), 6.5)
		_line(c, a + Vector2(2.5, 2.5), b + Vector2(2.5, 2.5), Color("fff8df", 0.28), 2.0)
	for i in range(16):
		var p := _win_pt(0.4 + _h(i * 5.1) * 4.3, 0.4 + _h(i * 9.7) * 3.2)
		p += Vector2(sin(t * 0.8 + float(i)) * 3.5, cos(t * 0.65 + float(i) * 1.3) * 3.0)
		_circle(c, p, 1.1 + _h(i) * 1.1, Color("fff9de", 0.52))


static func _line_on_oval(c: Control, a: Vector2, b: Vector2, center: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var run := PackedVector2Array()
	for i in range(29):
		var p := a.lerp(b, float(i) / 28.0)
		var dx := (p.x - center.x) / rx
		var dy := (p.y - center.y) / ry
		if dx * dx + dy * dy <= 1.0:
			run.append(p)
		else:
			if run.size() >= 2:
				_pline(c, run, col, w)
			run = PackedVector2Array()
	if run.size() >= 2:
		_pline(c, run, col, w)


static func _tea_trivet(c: Control) -> void:
	var pc := Vector2(184, 296)
	_soft_shadow(c, pc + Vector2(0, 6), 122.0, 27.0, 0.20)
	_oval(c, pc, 118.0, 28.0, Color("6f452c"), WOOD_DARK, 1.5, 0.0, Transform2D(), 56)
	_oval(c, pc + Vector2(0, -1), 113.0, 25.0, Color("b67e49"), Color("7c4f2e"), 1.0, 0.0, Transform2D(), 56)
	_oval(c, pc + Vector2(0, -1), 108.0, 22.0, Color("c9945d"), Color("9b683b"), 1.0, 0.0, Transform2D(), 56)
	for k in range(4):
		_arc(c, pc + Vector2(-3 + k, 0), 30.0 + float(k) * 19.0, 6.0 + float(k) * 3.8, 0.0, TAU, Color("8a5932", 0.28), 1.0, Transform2D(), 36)
	# 竹木垫上的窗格投影
	_line_on_oval(c, Vector2(82, 275), Vector2(265, 320), pc, 104.0, 20.0, Color("4b3526", 0.11), 5.5)
	_line_on_oval(c, Vector2(98, 316), Vector2(272, 282), pc, 104.0, 20.0, Color("4b3526", 0.09), 4.5)
	_arc(c, pc, 110.0, 23.5, PI * 1.05, PI * 1.85, Color("efd0a0", 0.6), 1.6, Transform2D(), 24)


static func _tea_saucer(c: Control, amount: float, dark: bool, cols: Array[Color]) -> void:
	var pc := Vector2(414, 316)
	_soft_shadow(c, pc + Vector2(0, 7), 101.0, 29.0, 0.22)
	var scallop := PackedVector2Array()
	for i in range(64):
		var a := TAU * float(i) / 64.0
		var m := 1.0 + 0.042 * cos(a * 8.0)
		scallop.append(pc + Vector2(cos(a) * 97.0 * m, sin(a) * 29.5 * m))
	_poly(c, scallop, Color("6c422a"), Color("4b2d1e"), 1.5)
	_oval(c, pc, 91.0, 26.5, Color("a86d3f"), Color("75492c"), 1.0, 0.0, Transform2D(), 56)
	for i in range(16):
		var a := TAU * float(i) / 16.0
		_line(c, pc + Vector2(cos(a) * 74.0, sin(a) * 20.0), pc + Vector2(cos(a) * 89.0, sin(a) * 25.5), Color("633b23", 0.38), 1.4)
	_oval(c, pc + Vector2(0, 1), 75.0, 20.5, Color("8b5835"), Color("633c24"), 1.2, 0.0, Transform2D(), 48)
	_oval(c, pc + Vector2(0, 1.5), 69.0, 18.0, Color("9e6740"), Color("b98251", 0.6), 1.0, 0.0, Transform2D(), 48)
	_line_on_oval(c, Vector2(326, 296), Vector2(506, 338), pc, 89.0, 25.0, Color("4b3526", 0.11), 6.0)
	_line_on_oval(c, Vector2(344, 338), Vector2(494, 294), pc, 89.0, 25.0, Color("4b3526", 0.09), 5.0)
	# 茶汤透过薄瓷映在木托上的暖色光斑
	var glow_a := clampf(amount * 2.0, 0.0, 1.0) * (0.24 if dark else 0.32)
	_oval(c, Vector2(414, 312), 52.0, 14.5, Color(cols[3], glow_a), Color(0, 0, 0, 0), 0.0)
	_arc(c, pc, 86.0, 24.0, PI * 1.08, PI * 1.78, Color("f0c78d", 0.72), 2.0, Transform2D(), 24)
	_oval(c, Vector2(414, 313), 44.0, 11.0, Color("3f2718", 0.22), Color(0, 0, 0, 0), 0.0)


static func _dry_leaf(c: Control, base: Vector2, tip: Vector2, width: float, col: Color) -> void:
	var pts := _leaf_pts(base, tip, width, false, 0.12)
	_poly(c, pts, col, Color("2a2115", 0.8), 0.85)
	_line(c, base.lerp(tip, 0.12), base.lerp(tip, 0.88), Color("9b8352", 0.55), 0.75)


static func _tea_scoop(c: Control) -> void:
	var xf := _box(Vector2(176, 350), -0.20)
	var outer := PackedVector2Array([Vector2(-52, 4), Vector2(-42, -8), Vector2(-12, -12), Vector2(24, -11), Vector2(50, -3), Vector2(46, 7), Vector2(14, 13), Vector2(-28, 12), Vector2(-48, 9)])
	_lpoly(c, outer, _box(Vector2(177, 355), -0.20), Color("5a3c22", 0.18), Color(0, 0, 0, 0), 0.0)
	_lpoly(c, outer, xf, Color("d5ab66"), Color("8a6232"), 1.3)
	var inner := PackedVector2Array([Vector2(-43, 3), Vector2(-32, -5), Vector2(20, -7), Vector2(42, -2), Vector2(36, 5), Vector2(10, 8), Vector2(-28, 8)])
	_lpoly(c, inner, xf, Color("b98a49"), Color("946936"), 0.9)
	for yy in [-3.5, 0.0, 3.5]:
		_lline(c, Vector2(-38, yy), Vector2(36, yy * 0.7), xf, Color("8f6532", 0.32), 0.8)
	_lpline(c, PackedVector2Array([Vector2(-33, -9), Vector2(-32, 11)]), xf, Color("8a5e2d", 0.75), 2.0)
	_lpline(c, PackedVector2Array([Vector2(-30, -8), Vector2(-29, 10)]), xf, Color("f0d194", 0.7), 1.0)
	var leaf_cols := [Color("4b3d25"), Color("382d1b"), Color("6a552f"), Color("5b4728"), Color("3f3521")]
	for i in range(20):
		var lx := -26.0 + _h(i * 4.1 + 2.0) * 62.0
		var ly := -4.0 + _h(i * 7.3 + 1.0) * 8.0
		var ang := -0.6 + _h(i * 11.7) * 2.4
		var lb := xf * Vector2(lx, ly)
		var lt := xf * Vector2(lx + cos(ang) * 11.0, ly + sin(ang) * 7.0)
		_dry_leaf(c, lb, lt, 4.4, leaf_cols[i % leaf_cols.size()])
	# 洒在米纸上的几片茶叶
	for pair in [[Vector2(108, 350), Vector2(120, 346)], [Vector2(116, 364), Vector2(128, 365)], [Vector2(248, 360), Vector2(260, 355)], [Vector2(270, 348), Vector2(279, 343)], [Vector2(92, 366), Vector2(102, 361)]]:
		_line(c, (pair[0] as Vector2) + Vector2(0, 2), (pair[1] as Vector2) + Vector2(0, 2), Color("5d4026", 0.15), 3.0)
		_dry_leaf(c, pair[0], pair[1], 4.5, Color("4c3d24"))


static func _winter_sprig(c: Control, base: Vector2) -> void:
	var tip := base + Vector2(42, -22)
	_line(c, base + Vector2(-22, 8), tip, Color("5b3c28"), 3.0)
	for i in range(9):
		var u := float(i) / 9.0
		var root := (base + Vector2(-18, 6)).lerp(tip, u)
		for side in [-1.0, 1.0]:
			var ntip := root + Vector2(12.0 + u * 5.0, float(side) * (10.0 - u * 3.0) - 7.0)
			_line(c, root, ntip, PINE if (i + int(side)) % 2 == 0 else PINE_LIGHT, 2.0)
	for off in [Vector2(4, 2), Vector2(17, -7), Vector2(-7, 9)]:
		_circle(c, base + off, 5.0, Color("c83d4c"), Color("76222f"), 1.1)
		_circle(c, base + off + Vector2(-1.5, -1.6), 1.5, Color("ffd8cf"))


static func _steam_wisp(c: Control, origin: Vector2, height: float, phase: float, t: float, alpha: float) -> void:
	var pts := PackedVector2Array()
	for i in range(25):
		var u := float(i) / 24.0
		var x := origin.x + sin(u * 5.4 - t * 2.1 + phase) * (3.0 + 9.5 * u) + u * u * 7.0
		pts.append(Vector2(x, origin.y - u * height))
	var ranges := [[0, 10, 1.0], [8, 19, 0.72], [17, 25, 0.42]]
	for r in ranges:
		var lo: int = r[0]
		var hi: int = mini(pts.size(), int(r[1]))
		var sub := pts.slice(lo, hi)
		var fac: float = r[2]
		_pline(c, sub, Color("fffdf6", alpha * fac * 0.20), 8.0)
		_pline(c, sub, Color("fffef9", alpha * fac * 0.48), 3.0)


static func _quad(p0: Vector2, p1: Vector2, p2: Vector2, steps: int = 28) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(steps + 1)
	for i in range(steps + 1):
		var u := float(i) / float(steps)
		var v := 1.0 - u
		pts[i] = p0 * (v * v) + p1 * (2.0 * u * v) + p2 * (u * u)
	return pts


static func _tea_pot_body_pts() -> PackedVector2Array:
	var pts := _cubic(Vector2(-32, -44), Vector2(8, -52), Vector2(56, -46), Vector2(70, -22), 16)
	pts.append_array(_cubic(Vector2(70, -22), Vector2(88, 12), Vector2(62, 52), Vector2(36, 58), 18))
	pts.append_array(_cubic(Vector2(36, 58), Vector2(14, 64), Vector2(-14, 64), Vector2(-36, 58), 12))
	pts.append_array(_cubic(Vector2(-36, 58), Vector2(-64, 50), Vector2(-88, 12), Vector2(-70, -22), 18))
	pts.append_array(_cubic(Vector2(-70, -22), Vector2(-56, -46), Vector2(-48, -48), Vector2(-32, -44), 14))
	return pts


static func _tea_pot(c: Control, xf: Transform2D, pouring: bool, amount: float, t: float) -> void:
	# 藤编侧把（在壶身后方）
	var hc := _cubic(Vector2(-56, -6), Vector2(-108, 2), Vector2(-114, 46), Vector2(-52, 38), 32)
	_lpline(c, hc, xf, Color("4f3220"), 17.5)
	_lpline(c, hc, xf, Color("bc8b50"), 13.5)
	_lpline(c, hc, xf, Color("d8b173"), 4.5)
	for i in range(1, 31, 2):
		var p0 := hc[i]
		var tang := (hc[mini(i + 1, 32)] - hc[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-tang.y, tang.x)
		_lline(c, p0 - nrm * 7.0, p0 + nrm * 7.0, xf, Color("6f492b", 0.62), 1.6)
		_lline(c, p0 - nrm * 6.5 + tang * 1.8, p0 + nrm * 6.5 + tang * 1.8, xf, Color("ecd096", 0.55), 0.9)
	for fp in [Vector2(-57, -4), Vector2(-53, 37)]:
		_loval(c, fp, 8.0, 6.2, xf, Color("d5aa54"), Color("7c5725"), 1.2, 0.3)
	# 弯壶嘴，先画嘴根让壶腹自然盖住接口
	var low := _cubic(Vector2(48, 22), Vector2(92, 26), Vector2(112, 4), Vector2(126, -14), 18)
	var up := _cubic(Vector2(121, -23), Vector2(104, -27), Vector2(88, 2), Vector2(48, -7), 18)
	var spout := low.duplicate()
	spout.append_array(up)
	_poly(c, _map_pts(spout, _box(xf.origin + Vector2(2, 4), xf.x.angle())), Color("5b3b28", 0.16))
	_lpoly(c, spout, xf, Color("efe6d0"), Color("6c5c49", 0.85), 1.45)
	_lpline(c, low, xf, Color("b9c7b8", 0.65), 4.2)
	_lpline(c, up.slice(2, 16), xf, Color("ffffff", 0.85), 2.5)
	_loval(c, Vector2(122.5, -18.5), 7.4, 4.4, xf, Color("5b3420"), Color("d7c9ab"), 1.5, 0.66)
	# 壶腹暖白釉 + 青白瓷冷色背光
	var body := _tea_pot_body_pts()
	_poly(c, _map_pts(body, _box(xf.origin + Vector2(2, 5), xf.x.angle())), Color("4d3220", 0.16))
	_lpoly(c, body, xf, Color("efe6d1"))
	_grad_x(c, body, xf, -86.0, 86.0, 28, Color("d7cdb6", 0.96), Color("fffaf0", 0.98), Color("c0ccbe", 0.96))
	_lpline(c, body, xf, Color("645644"), 1.65, true)
	# 青白瓷弦纹与底足
	_lpline(c, PackedVector2Array([Vector2(-55, -32), Vector2(-28, -37), Vector2(0, -38.5), Vector2(28, -37), Vector2(55, -32)]), xf, Color("5f8b7e"), 2.1)
	_lpline(c, PackedVector2Array([Vector2(-57, -28), Vector2(-28, -33), Vector2(0, -34.5), Vector2(28, -33), Vector2(57, -28)]), xf, Color("6c9a8b", 0.75), 1.1)
	_lpline(c, PackedVector2Array([Vector2(-40, 53), Vector2(-18, 57), Vector2(0, 58), Vector2(18, 57), Vector2(40, 53)]), xf, Color("5f8b7e"), 3.0)
	_lpline(c, PackedVector2Array([Vector2(-34, 59), Vector2(0, 62), Vector2(34, 59)]), xf, Color("c8b293"), 2.0)
	# 釉下彩绘：松枝、红山茶与细雪
	_lpline(c, _cubic(Vector2(-40, 22), Vector2(-20, 14), Vector2(4, 4), Vector2(38, -4), 16), xf, Color("6a4630"), 2.4)
	_lpline(c, _cubic(Vector2(-10, 11), Vector2(-13, 2), Vector2(-18, -6), Vector2(-15, -13), 10), xf, Color("6a4630"), 1.7)
	for node in [Vector2(-27, 15), Vector2(-14, -5), Vector2(5, 6), Vector2(27, -1)]:
		for j in range(6):
			var a := -PI * 0.92 + float(j) * 0.30
			var tip := Vector2(node) + Vector2(cos(a), sin(a)) * 11.5
			_lline(c, node, tip, xf, Color("2c6951") if j % 2 == 0 else Color("4f8b68"), 1.45)
			_lcircle(c, Vector2(node).lerp(tip, 0.78), 0.9, xf, Color("fffdf5", 0.85))
	for flower in [Vector2(-11, 16), Vector2(21, -6)]:
		for k in range(5):
			var a := TAU * float(k) / 5.0 - PI * 0.5
			_lcircle(c, flower + Vector2(cos(a), sin(a)) * 3.8, 3.8, xf, Color("cf4352"), Color("8e2836", 0.8), 0.7)
		_lcircle(c, flower, 2.2, xf, Color("f4c96e"), Color("9c6c26"), 0.5)
	_loval(c, Vector2(38, -4), 3.2, 4.4, xf, Color("d95360"), Color("8e2836"), 0.8, 0.5)
	# 极淡冰裂纹与釉面高光（盖在彩绘之上，像罩了一层亮釉）
	_lpline(c, PackedVector2Array([Vector2(30, 22), Vector2(36, 27), Vector2(33, 34), Vector2(39, 38)]), xf, Color("8c927f", 0.25), 0.7)
	_lpline(c, PackedVector2Array([Vector2(-28, 30), Vector2(-23, 35), Vector2(-26, 41)]), xf, Color("8c927f", 0.22), 0.7)
	_lpline(c, _cubic(Vector2(-48, -24), Vector2(-61, -8), Vector2(-60, 18), Vector2(-45, 34), 16), xf, Color("ffffff", 0.26), 8.0)
	_lpline(c, _cubic(Vector2(-48, -24), Vector2(-59, -8), Vector2(-58, 16), Vector2(-45, 32), 16), xf, Color("ffffff", 0.68), 2.6)
	_loval(c, Vector2(45, 20), 3.2, 8.0, xf, Color("ffffff", 0.38), Color(0, 0, 0, 0), 0.0, -0.35)
	# 壶盖与盖钮
	_loval(c, Vector2(0, -43), 43.0, 9.5, xf, Color("e7deca"), Color("5f8b7e"), 1.5)
	var dome := _cubic(Vector2(-43, -44), Vector2(-34, -65), Vector2(34, -65), Vector2(43, -44), 22)
	_lpoly(c, dome, xf, Color("faf3e2"), Color("6c5c49", 0.8), 1.3)
	_larc_on(c, Vector2(0, -45), 39.0, 6.5, 0.1, PI - 0.1, xf, Color("5f8b7e"), 1.8)
	_larc_on(c, Vector2(0, -43), 42.0, 9.0, 0.1, PI - 0.1, xf, Color("ffffff", 0.85), 1.6)
	for p in [Vector2(-20, -50), Vector2(0, -53), Vector2(20, -50)]:
		_lcircle(c, p, 1.4, xf, Color("d6a64c"))
	_lpoly(c, PackedVector2Array([Vector2(-5, -64), Vector2(5, -64), Vector2(4, -60), Vector2(-4, -60)]), xf, Color("d5aa54"), Color("7c5725"), 0.8)
	_loval(c, Vector2(0, -69), 9.5, 8.0, xf, GOLD_MID, GOLD_DARK, 1.2)
	_loval(c, Vector2(-2, -71), 4.5, 3.2, xf, GOLD_LIGHT, Color(0, 0, 0, 0), 0.0)
	_lcircle(c, Vector2(11, -56), 1.8, xf, Color("5e5344"))
	if not pouring and amount > 0.05:
		var drop := xf * Vector2(126.5, -12.5)
		_circle(c, drop, 2.5, Color("d98c2c", 0.9), Color("8c521e", 0.8), 0.7)
		_circle(c, drop + Vector2(-0.7, -0.8), 0.8, Color("fff4d4"))


static func _larc_on(c: Control, center: Vector2, rx: float, ry: float, a0: float, a1: float, xf: Transform2D, col: Color, w: float) -> void:
	_arc(c, center, rx, ry, a0, a1, col, w, xf, 20)


static func _tea_stream(c: Control, p0: Vector2, landing: Vector2, flow_ang: float, cols: Array[Color], t: float) -> void:
	var dir0 := Vector2(cos(flow_ang), sin(flow_ang))
	var ctrl := p0 + dir0 * 38.0
	var curve := _quad(p0, ctrl, landing, 28)
	_pline(c, curve, Color(cols[4], 0.28), 10.5)
	_pline(c, curve, cols[4], 7.2)
	_pline(c, curve, cols[1], 4.2)
	_pline(c, _map_pts(curve, Transform2D(0.0, Vector2(-1.3, -0.4))), Color("ffe9ad", 0.78), 1.4)
	for i in range(4):
		var u := fposmod(t * 2.6 + float(i) * 0.27, 1.0)
		var idx := clampi(int(u * 22.0), 0, curve.size() - 1)
		var dp := curve[idx] + Vector2((-1.0 if i % 2 == 0 else 1.0) * (4.0 + u * 5.0), 0)
		_circle(c, dp, 1.8, cols[4])
		_circle(c, dp + Vector2(-0.5, -0.5), 0.65, Color("fff4d4"))
	for i in range(3):
		var rr := 5.0 + fposmod(t * 20.0 + float(i) * 7.0, 19.0)
		var fade := 1.0 - (rr - 5.0) / 19.0
		_arc(c, landing, rr, rr * 0.27, 0.0, TAU, Color(cols[3], fade * 1.6), 1.3, Transform2D(), 24)
	for i in range(4):
		var a := float(i) * 1.55 + 0.3
		var jump := 4.0 + absf(sin(t * 9.0 + float(i) * 2.1)) * 7.0
		_circle(c, landing + Vector2(cos(a) * 9.0, -jump * 0.7), 1.4, cols[4])


static func _clip_convex(subject: PackedVector2Array, clip: PackedVector2Array) -> PackedVector2Array:
	var out := subject.duplicate()
	if clip.size() < 3:
		return PackedVector2Array()
	for i in range(clip.size()):
		if out.size() < 3:
			return PackedVector2Array()
		var a := clip[i]
		var b := clip[(i + 1) % clip.size()]
		var e := b - a
		var input := out
		out = PackedVector2Array()
		for j in range(input.size()):
			var s := input[j]
			var p := input[(j + 1) % input.size()]
			var s_in := e.cross(s - a) >= -0.0001
			var p_in := e.cross(p - a) >= -0.0001
			if s_in:
				out.append(s)
			if s_in != p_in:
				var d := p - s
				var den := d.cross(e)
				if absf(den) > 0.000001:
					var tt := (a - s).cross(e) / den
					out.append(s + d * clampf(tt, 0.0, 1.0))
	return out


static func _cup_body_pts() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(13):
		var u := float(i) / 12.0
		var hw := lerpf(60.0, 37.0, pow(u, 0.82))
		pts.append(Vector2(414.0 - hw, lerpf(236.0, 307.0, u)))
	for i in range(1, 21):
		var a := PI * (1.0 - float(i) / 20.0)
		pts.append(Vector2(414.0 + cos(a) * 37.0, 307.0 + sin(a) * 10.0))
	for i in range(1, 13):
		var u := 1.0 - float(i) / 12.0
		var hw := lerpf(60.0, 37.0, pow(u, 0.82))
		pts.append(Vector2(414.0 + hw, lerpf(236.0, 307.0, u)))
	return pts


static func _water_top_curve(amount: float) -> PackedVector2Array:
	var y_s := _cup_level_y(amount)
	var u_h := clampf((307.0 - y_s) / 71.0, 0.0, 1.0)
	var hw_s := lerpf(34.0, 56.5, pow(u_h, 0.82))
	var ry_s := hw_s * 0.258
	var w_top := minf(hw_s, 55.8)
	var pts := PackedVector2Array()
	for i in range(37):
		var x := lerpf(-w_top, w_top, float(i) / 36.0)
		var ys1 := y_s + ry_s * sqrt(maxf(0.0, 1.0 - (x / maxf(1.0, hw_s)) * (x / maxf(1.0, hw_s))))
		var yr1 := 236.0 + 14.4 * sqrt(maxf(0.0, 1.0 - (x / 56.5) * (x / 56.5)))
		pts.append(Vector2(414.0 + x, minf(ys1, yr1)))
	return pts


static func _tea_cup_back(c: Control, amount: float, dark: bool, t: float) -> void:
	# 纤细杯耳：多道釉色线叠加，中间透出窗格与台布
	var hcurve := _cubic(Vector2(456, 248), Vector2(504, 234), Vector2(510, 298), Vector2(455, 290), 26)
	_pline(c, _arc_offset(hcurve, Vector2(2, 3)), Color("5b3b28", 0.14), 13.5)
	_pline(c, hcurve, Color("b6a58d", 0.9), 12.0)
	_pline(c, hcurve, Color("f8f2e4", 0.96), 9.0)
	_pline(c, _arc_offset(hcurve, Vector2(-1.5, -1.5)), Color("ffffff", 0.95), 2.4)
	_oval(c, Vector2(456, 249), 6.0, 4.5, Color("f8f2e4"), Color("b6a58d", 0.8), 0.8)
	_oval(c, Vector2(455, 289), 6.0, 4.5, Color("f8f2e4"), Color("b6a58d", 0.8), 0.8)
	var body := _cup_body_pts()
	_poly(c, body, Color("f8f2e4", 0.46))
	_oval(c, Vector2(414, 236), 56.5, 14.6, Color("eadfca", 0.78), Color("a99982", 0.55), 1.0, 0.0, Transform2D(), 44)
	_oval(c, Vector2(414, 238.5), 50.0, 11.0, Color("d8ccb4", 0.35), Color(0, 0, 0, 0), 0.0, 0.0, Transform2D(), 36)
	if amount > 0.004:
		var cols := _tea_colors(dark)
		var top_curve := _water_top_curve(amount)
		var liq := top_curve.duplicate()
		var p_l := top_curve[0]
		var p_r := top_curve[top_curve.size() - 1]
		var b_r := Vector2(448.0, 307.0)
		var b_l := Vector2(380.0, 307.0)
		for k in range(1, 9):
			liq.append(p_r.lerp(b_r, float(k) / 8.0))
		for i in range(1, 16):
			var a := PI * float(i) / 16.0
			liq.append(Vector2(414.0 + cos(a) * 34.0, 307.0 + sin(a) * 8.2))
		for k in range(1, 9):
			liq.append(b_l.lerp(p_l, float(k) / 8.0))
		_poly(c, liq, cols[0])
		_grad_x(c, liq, Transform2D(), 378.0, 450.0, 20, Color(cols[2], 0.48), Color(cols[0], 0.0), Color(cols[2], 0.55))
		var y_s := _cup_level_y(amount)
		var u_h := clampf((307.0 - y_s) / 71.0, 0.0, 1.0)
		var hw_s := lerpf(34.0, 56.5, pow(u_h, 0.82))
		var ry_s := hw_s * 0.258
		var surf := _oval_pts(Vector2(414, y_s), hw_s, ry_s, 0.0, Transform2D(), 44)
		var clip_oval := _oval_pts(Vector2(414, 236), 56.2, 14.4, 0.0, Transform2D(), 44)
		var clipped := _clip_convex(surf, clip_oval)
		_poly(c, clipped, cols[1])
		if clipped.size() >= 3 and amount > 0.06:
			var leaf_col := Color("3d2718", 0.78) if dark else Color("5a4222", 0.76)
			for pair in [[Vector2(-0.40, -0.12), Vector2(0.12, 0.2)], [Vector2(0.16, 0.32), Vector2(-0.1, 0.12)], [Vector2(0.38, -0.28), Vector2(0.14, -0.1)]]:
				var off: Vector2 = pair[0]
				var dir: Vector2 = pair[1]
				var base: Vector2 = Vector2(414.0 + off.x * hw_s, y_s + off.y * ry_s) + Vector2(sin(t * 1.7 + off.x * 10.0) * 1.2, 0)
				_dry_leaf(c, base, base + Vector2(dir.x * hw_s, dir.y * hw_s) * 0.32, 3.2, leaf_col)
			for i in range(3):
				var bp := Vector2(414 + (-12.0 + float(i) * 11.0) * minf(1.0, hw_s / 45.0), y_s + (float(i % 2) - 0.5) * ry_s * 0.5)
				_circle(c, bp, 1.15 + 0.35 * sin(t * 4.0 + float(i)), Color("fff0c2", 0.48))
	else:
		_oval(c, Vector2(414, 306), 32.0, 7.8, Color("d8ccb4", 0.62), Color("b7a78d", 0.5), 0.9)
		_dry_leaf(c, Vector2(405, 306), Vector2(413, 303), 3.6, Color("5a462a"))
		_dry_leaf(c, Vector2(418, 308), Vector2(425, 305), 3.4, Color("4b3a22"))


static func _arc_offset(pts: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := pts.duplicate()
	for i in range(out.size()):
		out[i] += d
	return out


static func _scale_x(y: float) -> float:
	return 414.0 + 26.0 + 3.0 * (y - 236.0) / 71.0


static func _tea_cup_front(c: Control, amount: float, target: float, dark: bool, t: float) -> void:
	var body := _cup_body_pts()
	_poly(c, body, Color("fffaf0", 0.14))
	# 杯腹手绘青绿弦纹与冬梅小枝
	var band := PackedVector2Array([Vector2(370, 292), Vector2(392, 300), Vector2(414, 303), Vector2(436, 300), Vector2(458, 292)])
	_pline(c, band, Color("5f8c83", 0.52), 1.6)
	_pline(c, _arc_offset(band, Vector2(0, -3.2)), Color("6f9d92", 0.36), 0.9)
	var twig := PackedVector2Array([Vector2(378, 286), Vector2(388, 277), Vector2(398, 273), Vector2(406, 268)])
	_pline(c, twig, Color("6b4632", 0.72), 1.4)
	_line(c, Vector2(389, 276), Vector2(386, 267), Color("6b4632", 0.65), 1.1)
	for fp in [Vector2(385, 279), Vector2(397, 272), Vector2(387, 267)]:
		for k in range(5):
			var a := TAU * float(k) / 5.0
			_circle(c, fp + Vector2(cos(a), sin(a)) * 2.0, 1.8, Color("cf4d5d", 0.76))
		_circle(c, fp, 1.0, Color("f6cc6c", 0.9))
	_lleaf(c, Vector2(399, 273), Vector2(407, 279), 4.0, Transform2D(), Color("5b9270", 0.78), Color("d7efda"))
	# 半透白瓷罩光与左侧长高光
	_pline(c, _cubic(Vector2(365, 242), Vector2(370, 262), Vector2(377, 283), Vector2(385, 299), 16), Color("ffffff", 0.30), 10.0)
	_pline(c, _cubic(Vector2(365, 242), Vector2(370, 262), Vector2(377, 283), Vector2(385, 299), 16), Color("ffffff", 0.82), 3.4)
	_pline(c, _cubic(Vector2(463, 244), Vector2(460, 262), Vector2(455, 282), Vector2(447, 297), 14), Color("b8d0d0", 0.34), 3.0)
	# 杯侧水线分度：细刻线与白釉反光
	_line(c, Vector2(_scale_x(246), 246), Vector2(_scale_x(304), 304), Color("5f726b", 0.40), 1.0)
	for i in range(11):
		var f := float(i) / 10.0
		var y := lerpf(304.0, 243.0, f)
		var xs := _scale_x(y)
		var major := i % 2 == 0
		var len_t := 11.0 if major else 7.0
		_line(c, Vector2(xs - len_t, y), Vector2(xs, y), Color("4f635c", 0.82 if major else 0.66), 1.55 if major else 1.15)
		_line(c, Vector2(xs - len_t, y + 1.3), Vector2(xs, y + 1.3), Color("ffffff", 0.62), 0.75)
	# 目标刻度：梅红刻线与左侧小三角标
	var yt := lerpf(304.0, 243.0, target)
	var xs_t := _scale_x(yt)
	_line(c, Vector2(xs_t - 18, yt), Vector2(xs_t + 4, yt), Color("d94f60", 0.16), 7.0)
	_line(c, Vector2(xs_t - 16, yt), Vector2(xs_t + 4, yt), PLUM, 2.3)
	_poly(c, PackedVector2Array([Vector2(xs_t - 24, yt), Vector2(xs_t - 18, yt - 4.2), Vector2(xs_t - 18, yt + 4.2)]), PLUM, Color("7c2230"), 0.8)
	# 当前液面与指针珠
	if amount > 0.004:
		var men := _water_top_curve(amount)
		var men_col := Color("ffd29a", 0.92) if dark else Color("fff6d8", 0.95)
		_pline(c, men, men_col, 2.0)
		var yc := _cup_level_y(amount)
		var xs_c := _scale_x(yc)
		_circle(c, Vector2(xs_c, yc), 3.2, HONEY, GOLD_DARK, 1.0)
		_circle(c, Vector2(xs_c - 0.9, yc - 0.9), 1.0, Color("fffbe8"))
	else:
		_circle(c, Vector2(_scale_x(304), 304), 2.2, HONEY, GOLD_DARK, 0.8)
	if absf(amount - target) <= 0.02:
		_arc(c, Vector2(xs_t - 7, yt), 6.5, 5.0, 0.0, TAU, Color("f2bd45", 0.78), 1.4, Transform2D(), 20)
		_sparkle(c, Vector2(xs_t - 26, yt - 9), 4.2, Color("f5c451"))
		_sparkle(c, Vector2(xs_t + 10, yt - 10), 3.4, Color("f8d56e"))
		_sparkle(c, Vector2(xs_t - 14, yt + 11), 2.8, Color("ffe08a"))
	# 薄瓷杯口
	_arc(c, Vector2(414, 236), 60.0, 16.5, 0.0, TAU, Color("8f7d68", 0.72), 1.3, Transform2D(), 56)
	_arc(c, Vector2(414, 236), 56.5, 14.6, 0.0, TAU, Color("ffffff", 0.92), 2.2, Transform2D(), 56)
	_arc(c, Vector2(414, 236), 54.8, 13.8, 0.0, TAU, Color("6d9b91", 0.55), 0.95, Transform2D(), 56)
	_arc(c, Vector2(414, 236), 57.5, 15.0, PI * 1.08, PI * 1.86, Color("ffffff"), 2.8, Transform2D(), 22)
