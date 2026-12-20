extends "res://actor/art.gd"

# 复用原画笔触。立体模型中眼线水平、耳缝居中，歪头由动作控制。
# 新增五种手绘表情生成绝对墨迹坐标，再回放到 CanvasItem；原表情继续走父类笔触。
const EXTRA_CELS := ["wink", "shy", "pout", "tear", "love"]
const VIEW_LIMIT := 96.0
const PINK := Color("ff5d78")
const PINK_LINE := Color("dd4c63")
const BLUSH_FILL := Color(1.0, 0.40, 0.50, 0.44)
const TONGUE := Color("ff8581")
const TEAR := Color("86d6ff")
const TEAR_POOL := Color(0.72, 0.89, 1.0, 0.88)
const IRIS := {"Nobi": Color("ffe39b"), "Bibi": Color("ff9b9d"), "Banban": Color("b4d96d")}
const HEART_COORDS := [0,-6, -12,-21, -33,-12, -26,5,
	-22,15, -9,24, 0,28, 10,23, 27,12, 26,-2, 25,-17, 7,-17, 0,-6]

func _draw() -> void:
	if cel in EXTRA_CELS:
		_draw_marks(expression_marks(hero, cel))
		return
	if hero=="Yesbi":
		draw_set_transform(Vector2(0,-9))
		for side in [-1,1]:
			var eye:=Vector2(26*side,10.)
			if cel=="smile":draw_circle(eye,6.5,INK)
			else:_eye(eye,side)
		_mouth()
		draw_set_transform(Vector2.ZERO)
		return
	if hero=="Banban":
		_eye(Vector2(-35,6),-1)
		_heart(Vector2(35,0))
		_mouth()
		return
	if hero=="Bibi":
		for side in [-1,1]:
			draw_set_transform(Vector2(41*side,7),0.,Vector2(-side,1))
			_eye(Vector2.ZERO,-1)
			if cel=="smile":
				_stroke(_curve([-16,9,-19,11,-21,13,-24,14]),INK,3.8)
		draw_set_transform(Vector2.ZERO,0.)
		_mouth()
		return
	for side in [-1,1]:
		_eye(Vector2(39*side,5),side)
	if cel=="joy":
		_stroke(_curve([-18,-25, -16,-22, -13,-19, -10,-18]), INK, 3.5)
		_stroke(_curve([10,-18, 14,-20, 16,-22, 18,-25]), INK, 3.5)
	_mouth()
	_stroke(_curve([0,-60,0,-52,0,-46,0,-36]),INK,4.1)

# ---- 新增五种手绘表情：先生成墨迹，再统一回放 ----

func expression_marks(who: String, face: String) -> Array:
	var marks: Array = []
	match face:
		"wink": _wink(marks, who)
		"shy": _shy(marks, who)
		"pout": _pout(marks, who)
		"tear": _tear(marks, who)
		"love": _love(marks, who)
	# 兔头原有的额顶竖耳缝只在 Nobi/Bobo 的旧绘法里由 ink 画出，新表情保持同一笔。
	if who in ["Nobi", "Bobo"]:
		_stroke_mark(marks, _curve([0,-60, 0,-52, 0,-46, 0,-36], Vector2.ZERO), INK, 4.1, "ear_seam")
	return marks

func _draw_marks(marks: Array) -> void:
	for mark in marks:
		match mark.kind:
			"stroke":
				var pts: PackedVector2Array = mark.points
				if pts.size() < 2: continue
				draw_polyline(pts, mark.color, mark.width, true)
				draw_circle(pts[0], mark.width * 0.5, mark.color)
				draw_circle(pts[-1], mark.width * 0.5, mark.color)
			"fill":
				var poly: PackedVector2Array = mark.points
				if poly.size() < 3: continue
				if mark.outline > 0.0:
					_paint(poly.duplicate(), mark.color, mark.outline)
				else:
					draw_colored_polygon(poly, mark.color)
			"circle":
				draw_circle(mark.center, mark.radius, mark.color)

func _stroke_mark(marks: Array, points: PackedVector2Array, color: Color, width: float, role: String) -> void:
	marks.append({"kind": "stroke", "points": points, "color": color, "width": width, "role": role})

func _fill_mark(marks: Array, points: PackedVector2Array, color: Color, outline: float, role: String) -> void:
	if points.size() > 1 and points[0].is_equal_approx(points[-1]):
		points.remove_at(points.size() - 1)
	marks.append({"kind": "fill", "points": points, "color": color, "outline": outline, "role": role})

func _circle_mark(marks: Array, center: Vector2, radius: float, color: Color, role: String) -> void:
	marks.append({"kind": "circle", "center": center, "radius": radius, "color": color, "role": role})

func _map(points: PackedVector2Array, center: Vector2, sx := 1.0, sy := 1.0, mirror := 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(center + Vector2(p.x * sx * mirror, p.y * sy))
	return out

func _scaled(points: PackedVector2Array, pivot: Vector2, k: float, offset := Vector2.ZERO) -> PackedVector2Array:
	# 入参是以原点为中心的局部路径，直接缩放后平移到 pivot。
	var out := PackedVector2Array()
	for p in points:
		out.append(pivot + offset + p * k)
	return out

func _mcol(hero: String) -> Color:
	return Color("c60c0e") if hero == "Yesbi" else MOUTH

# 大眼：沿用原画眼白弧、竖瞳和睫毛。
func _eye_big(marks: Array, c: Vector2, iris: Color, role: String, sx := 1.0, sy := 1.0, lash := true) -> void:
	if lash:
		_stroke_mark(marks, _map(_curve([0,-18, 0,-23, 0,-27, 0,-31]), c, sx, sy), INK, 4.1, role)
	_fill_mark(marks, _map(_oval(0, 0, 23.7, 22.3), c, sx, sy), INK, 0.0, role)
	_fill_mark(marks, _map(_curve([-18,-3, -18,-12, -8,-18, 0,-18, 10,-18, 18,-11, 18,-3,
		18,2, -18,1, -18,-3]), c, sx, sy), Color.WHITE, 0.0, role)
	_fill_mark(marks, _map(_oval(0, 10, 11.7, 7.1), c, sx, sy), iris, 0.0, role)

func _eye_dot(marks: Array, c: Vector2, radius: float, role: String, glint := 0.0) -> void:
	_circle_mark(marks, c, radius, INK, role)
	if glint > 0.0:
		_circle_mark(marks, c + Vector2(-radius * 0.32, -radius * 0.34), glint, Color.WHITE, role)

# Bibi 垂眼：右眼沿用父类水平翻转；眼下短弧沿用原画。
func _eye_bibi(marks: Array, c: Vector2, mirror: float, role: String, sx := 1.0, sy := 1.0, accent := false) -> void:
	_fill_mark(marks, _map(_curve([-21,-10, 2,-12, 12,-16, 16,-16, 31,2, 14,21, 0,21,
		-15,21, -27,7, -21,-10]), c, sx, sy, mirror), INK, 1.6, role)
	_fill_mark(marks, _map(_curve([-17,-6, -9,-7, 4,-9, 13,-12, 24,1, 6,1, -2,1,
		-8,1, -17,1, -17,-6]), c, sx, sy, mirror), Color.WHITE, 0.0, role)
	_stroke_mark(marks, _map(_curve([-13,-22, -7,-23, 0,-25, 5,-26]), c, sx, sy, mirror), INK, 3.3, role)
	_fill_mark(marks, _map(_oval(0, 10, 11.7, 7.1), c, sx, sy, mirror), IRIS["Bibi"], 0.0, role)
	if accent:
		_stroke_mark(marks, _map(_curve([-16,9, -19,11, -21,13, -24,14]), c, sx, sy, mirror), INK, 3.8, role)

func _heart_path(center: Vector2, scale: float, angle: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in _curve(HEART_COORDS):
		out.append(center + ((p - Vector2(0, 3.5)) * scale).rotated(angle))
	if out.size() > 1 and out[0].is_equal_approx(out[-1]):
		out.remove_at(out.size() - 1)
	return out

func _heart_eye(marks: Array, center: Vector2, scale: float, fill: Color, angle: float, role: String, outline: float, glint: bool) -> void:
	_fill_mark(marks, _heart_path(center, scale, angle), fill, outline, role)
	if glint:
		var rel := (Vector2(-14.0, -11.5) * scale).rotated(angle)
		_circle_mark(marks, center + rel, maxf(1.6, 4.0 * scale), Color.WHITE, role)

# 弯弧闭眼或害羞眼，外侧带一小笔睫毛。
func _eye_u(marks: Array, c: Vector2, half_w: float, depth: float, width: float, lash: float, role: String) -> void:
	_stroke_mark(marks, _curve([-half_w, 0.0, -half_w * 0.6, depth, half_w * 0.6, depth, half_w, 0.0], c), INK, width, role)
	if lash > 0.0:
		_stroke_mark(marks, PackedVector2Array([c + Vector2(-half_w, -0.5), c + Vector2(-half_w - lash, -3.0)]), INK, width * 0.66, role)
		_stroke_mark(marks, PackedVector2Array([c + Vector2(half_w, -0.5), c + Vector2(half_w + lash, -3.0)]), INK, width * 0.66, role)

func _brow(marks: Array, outer: Vector2, inner: Vector2, width: float, role: String, lift := 1.5) -> void:
	var c1 := outer.lerp(inner, 0.34) + Vector2(0.0, -lift)
	var c2 := outer.lerp(inner, 0.68) + Vector2(0.0, -lift)
	_stroke_mark(marks, _curve([outer.x, outer.y, c1.x, c1.y, c2.x, c2.y, inner.x, inner.y], Vector2.ZERO), INK, width, role)

# 害羞腮红：半透明粉底叠斜线，覆盖并强化着色器原有的竖线腮红。
func _blush_patch(marks: Array, c: Vector2, rx: float, ry: float, offsets: Array, half_h: float, slant: float, width: float) -> void:
	_fill_mark(marks, _oval(c.x, c.y, rx, ry), BLUSH_FILL, 0.0, "blush")
	for dx in offsets:
		var a: Vector2 = c + Vector2(dx - slant, half_h)
		var b: Vector2 = c + Vector2(dx + slant, -half_h)
		_stroke_mark(marks, PackedVector2Array([a, b]), PINK_LINE, width, "blush")

func _shy_mouth(marks: Array, m: Vector2, color: Color, k: float) -> void:
	var pts := _scaled(_curve([-10,0, -8,5, -4,5, 0,0, 4,5, 8,5, 10,0]), m, k)
	_stroke_mark(marks, pts, color, maxf(3.6, 4.0 * k), "mouth")

# 鼓腮时的两道脸颊弧和嘴角下撇。
func _puff_cheeks(marks: Array, m: Vector2, k: float) -> void:
	var width := maxf(3.2, 4.0 * k)
	_stroke_mark(marks, _scaled(_curve([-17,3, -24,4, -27,9, -23,14]), m, k), INK, width, "cheek")
	_stroke_mark(marks, _scaled(_curve([17,3, 24,4, 27,9, 23,14]), m, k), INK, width, "cheek")

func _frown(marks: Array, m: Vector2, color: Color, k: float) -> void:
	var pts := _scaled(_curve([-11,6, -8,1, -3,-1, 0,-1, 3,-1, 8,1, 11,6]), m, k)
	_stroke_mark(marks, pts, color, maxf(3.8, 4.6 * k), "mouth")

# 十字青筋：四段同形圆角弧绕中心旋转四次。
func _vein(marks: Array, c: Vector2, s: float) -> void:
	var base := _curve([4,-10, 4,-5, 5,-3, 10,-3], Vector2.ZERO)
	for q in 4:
		var pts := PackedVector2Array()
		for p in base:
			pts.append(c + (p * s).rotated(q * PI * 0.5))
		_stroke_mark(marks, pts, INK, maxf(2.6, 3.4 * s), "vein")

func _tear_bead(marks: Array, c: Vector2, rx: float, ry: float) -> void:
	_fill_mark(marks, _oval(c.x, c.y, rx, ry), TEAR, 2.0, "tear")

func _drop(marks: Array, c: Vector2, s: float) -> void:
	var pts := _scaled(_curve([0,-10, 2,-5, 8,-1, 8,4, 8,9, 4,12, 0,12,
		-4,12, -8,9, -8,4, -8,-1, -2,-5, 0,-10]), c, s)
	_fill_mark(marks, pts, TEAR, 2.5, "tear")
	_circle_mark(marks, c + Vector2(-2.6 * s, 4.0 * s), maxf(1.0, 2.2 * s), Color.WHITE, "tear")

func _wavy_mouth(marks: Array, m: Vector2, color: Color, k: float, width: float) -> void:
	var pts := _scaled(_curve([-12,2, -10,-2, -7,-3, -4,-1, -1,1, 1,1, 4,-1,
		7,-3, 10,-2, 12,2]), m, k)
	_stroke_mark(marks, pts, color, width, "mouth")

func _wink_mouth(marks: Array, m: Vector2, color: Color, k: float) -> void:
	# 沿用原画微笑的两段弧线，眨眼时嘴型保持不变。
	var pts := _scaled(_curve([-13,0, -12,5, -4,6, 0,1, 3,6, 11,6, 13,0]), m, k)
	_stroke_mark(marks, pts, color, maxf(3.4, 4.6 * k), "mouth")

func _love_mouth(marks: Array, m: Vector2, color: Color, k: float) -> void:
	var pts := _scaled(_curve([-12,0, -9,-3, -3,-4, 0,-4, 3,-4, 9,-3, 12,0,
		13,6, 8,12, 0,14, -8,12, -13,6, -12,0]), m, k)
	_fill_mark(marks, pts, color, 0.0, "mouth")
	_fill_mark(marks, _oval(m.x, m.y + 9.0 * k, 6.4 * k, 3.6 * k), TONGUE, 0.0, "tongue")

# ---- 五种表情 ----

func _wink(marks: Array, hero: String) -> void:
	var color := _mcol(hero)
	match hero:
		"Yesbi":
			var el := Vector2(-26, 1)
			_stroke_mark(marks, _curve([-10,2, -8,-7, 6,-8, 10,2], el), INK, 4.6, "eye_closed")
			_stroke_mark(marks, PackedVector2Array([el + Vector2(-8,-1), el + Vector2(-14,-3)]), INK, 3.0, "eye_closed")
			_eye_dot(marks, Vector2(26, 1), 8.5, "eye_open", 2.0)
			_wink_mouth(marks, Vector2(0, 20), color, 0.62)
		"Banban":
			var el := Vector2(-35, 6)
			_stroke_mark(marks, _curve([-13,2, -10,-10, 8,-11, 13,2], el), INK, 5.2, "eye_closed")
			_stroke_mark(marks, PackedVector2Array([el + Vector2(-11,-1), el + Vector2(-18,-4)]), INK, 3.4, "eye_closed")
			_heart_eye(marks, Vector2(35, 3.5), 1.0, INK, 0.0, "eye_heart", 2.7, false)
			_wink_mouth(marks, Vector2(0, 24), color, 1.0)
		"Bibi":
			var el := Vector2(-41, 7)
			_stroke_mark(marks, _curve([-13,2, -10,-10, 8,-11, 13,2], el), INK, 5.2, "eye_closed")
			_stroke_mark(marks, PackedVector2Array([el + Vector2(-11,-1), el + Vector2(-18,-4)]), INK, 3.4, "eye_closed")
			_eye_bibi(marks, Vector2(41, 7), -1.0, "eye_open", 1.0, 1.0, true)
			_wink_mouth(marks, Vector2(0, 24), color, 1.0)
		"Bobo":
			var el := Vector2(-39, 5)
			_stroke_mark(marks, _curve([-12,2, -9,-9, 7,-10, 12,2], el), INK, 5.0, "eye_closed")
			_stroke_mark(marks, PackedVector2Array([el + Vector2(-10,-1), el + Vector2(-17,-4)]), INK, 3.4, "eye_closed")
			_eye_dot(marks, Vector2(39, 5), 6.2, "eye_open", 1.6)
			_wink_mouth(marks, Vector2(0, 24), color, 1.0)
		_:
			var el := Vector2(-39, 5)
			_stroke_mark(marks, _curve([-13,2, -10,-10, 8,-11, 13,2], el), INK, 5.2, "eye_closed")
			_stroke_mark(marks, PackedVector2Array([el + Vector2(-11,-1), el + Vector2(-18,-4)]), INK, 3.4, "eye_closed")
			_eye_big(marks, Vector2(39, 5), IRIS["Nobi"], "eye_open", 1.0, 1.0, true)
			_wink_mouth(marks, Vector2(0, 24), color, 1.0)

func _shy(marks: Array, hero: String) -> void:
	var color := _mcol(hero)
	if hero == "Yesbi":
		_eye_u(marks, Vector2(-26, 2), 9.0, 5.5, 4.4, 4.0, "eye_shy")
		_eye_u(marks, Vector2(26, 2), 9.0, 5.5, 4.4, 4.0, "eye_shy")
		_brow(marks, Vector2(-38, -12), Vector2(-16, -18), 3.2, "brow_soft", 3.0)
		_brow(marks, Vector2(38, -12), Vector2(16, -18), 3.2, "brow_soft", 3.0)
		_blush_patch(marks, Vector2(-51, 11), 12.0, 7.0, [-4.5, 0.0, 4.5], 3.6, 1.6, 2.4)
		_blush_patch(marks, Vector2(51, 11), 12.0, 7.0, [-4.5, 0.0, 4.5], 3.6, 1.6, 2.4)
		_shy_mouth(marks, Vector2(0, 20), color, 0.72)
		return
	var bobo := hero == "Bobo"
	var el := Vector2(-41, 8) if hero == "Bibi" else Vector2(-35, 7) if hero == "Banban" else Vector2(-39, 6)
	var er := Vector2(41, 8) if hero == "Bibi" else Vector2(39, 6)
	var half := 10.5 if bobo else 12.0
	var depth := 6.0 if bobo else 7.0
	var lash := 5.0 if bobo else 6.0
	_eye_u(marks, el, half, depth, 5.0, lash, "eye_shy")
	if hero == "Banban":
		_heart_eye(marks, Vector2(35, 3.5), 1.0, INK, 0.0, "eye_heart", 2.7, false)
	else:
		_eye_u(marks, er, half, depth, 5.0, lash, "eye_shy")
	if hero == "Bibi":
		_brow(marks, Vector2(-56, -11), Vector2(-27, -20), 3.6, "brow_soft", 4.0)
		_brow(marks, Vector2(56, -11), Vector2(27, -20), 3.6, "brow_soft", 4.0)
	elif hero == "Banban":
		_brow(marks, Vector2(-53, -13), Vector2(-18, -23), 3.6, "brow_soft", 4.0)
		_brow(marks, Vector2(62, -15), Vector2(24, -25), 3.6, "brow_soft", 4.0)
	elif bobo:
		_brow(marks, Vector2(-53, -16), Vector2(-24, -23), 3.6, "brow_soft", 4.0)
		_brow(marks, Vector2(53, -16), Vector2(24, -23), 3.6, "brow_soft", 4.0)
	else:
		_brow(marks, Vector2(-55, -15), Vector2(-25, -23), 3.6, "brow_soft", 4.0)
		_brow(marks, Vector2(55, -15), Vector2(25, -23), 3.6, "brow_soft", 4.0)
	if hero == "Banban":
		_blush_patch(marks, Vector2(-70, 22), 13.5, 9.0, [-5.0, 0.0, 5.0], 5.2, 2.2, 2.8)
		_blush_patch(marks, Vector2(70, 22), 13.5, 9.0, [-5.0, 0.0, 5.0], 5.2, 2.2, 2.8)
	else:
		_blush_patch(marks, Vector2(-67, 22), 16.0, 9.5, [-7.0, 0.0, 7.0], 5.5, 2.6, 2.8)
		_blush_patch(marks, Vector2(67, 22), 16.0, 9.5, [-7.0, 0.0, 7.0], 5.5, 2.6, 2.8)
	_shy_mouth(marks, Vector2(0, 24), color, 1.0)

func _pout(marks: Array, hero: String) -> void:
	var color := _mcol(hero)
	if hero == "Yesbi":
		_eye_dot(marks, Vector2(-26, 2), 7.8, "eye_squint", 0.0)
		_eye_dot(marks, Vector2(26, 2), 7.8, "eye_squint", 0.0)
		_brow(marks, Vector2(-40, -17), Vector2(-14, -6), 3.8, "brow_angry", 1.2)
		_brow(marks, Vector2(40, -17), Vector2(14, -6), 3.8, "brow_angry", 1.2)
		_puff_cheeks(marks, Vector2(0, 20), 0.7)
		_vein(marks, Vector2(-36, -25), 0.62)
		_frown(marks, Vector2(0, 20), color, 0.66)
		return
	if hero == "Banban":
		_eye_big(marks, Vector2(-35, 7), IRIS["Banban"], "eye_squint", 1.0, 0.78, true)
		_heart_eye(marks, Vector2(35, 3.5), 1.0, INK, 0.0, "eye_heart", 2.7, false)
		_brow(marks, Vector2(-54, -23), Vector2(-15, -11), 5.0, "brow_angry", 1.5)
		_brow(marks, Vector2(63, -27), Vector2(20, -13), 5.0, "brow_angry", 1.5)
		_vein(marks, Vector2(-59, -35), 1.0)
	elif hero == "Bibi":
		_eye_bibi(marks, Vector2(-41, 8), 1.0, "eye_squint", 1.0, 0.76, false)
		_eye_bibi(marks, Vector2(41, 8), -1.0, "eye_squint", 1.0, 0.76, false)
		_brow(marks, Vector2(-61, -22), Vector2(-21, -9), 5.0, "brow_angry", 1.5)
		_brow(marks, Vector2(61, -22), Vector2(21, -9), 5.0, "brow_angry", 1.5)
		_vein(marks, Vector2(-58, -34), 1.0)
	elif hero == "Bobo":
		_eye_dot(marks, Vector2(-39, 7), 5.6, "eye_squint", 0.0)
		_eye_dot(marks, Vector2(39, 7), 5.6, "eye_squint", 0.0)
		_brow(marks, Vector2(-58, -23), Vector2(-20, -10), 5.0, "brow_angry", 1.5)
		_brow(marks, Vector2(58, -23), Vector2(20, -10), 5.0, "brow_angry", 1.5)
		_vein(marks, Vector2(-58, -33), 1.0)
	else:
		_eye_big(marks, Vector2(-39, 6), IRIS["Nobi"], "eye_squint", 1.0, 0.78, true)
		_eye_big(marks, Vector2(39, 6), IRIS["Nobi"], "eye_squint", 1.0, 0.78, true)
		_brow(marks, Vector2(-60, -24), Vector2(-20, -11), 5.0, "brow_angry", 1.5)
		_brow(marks, Vector2(60, -24), Vector2(20, -11), 5.0, "brow_angry", 1.5)
		_vein(marks, Vector2(-58, -33), 1.0)
	_puff_cheeks(marks, Vector2(0, 24), 1.0)
	_frown(marks, Vector2(0, 24), color, 1.0)

func _tear(marks: Array, hero: String) -> void:
	var color := _mcol(hero)
	if hero == "Yesbi":
		_brow(marks, Vector2(-39, -11), Vector2(-15, -19), 3.6, "brow_worry", 2.0)
		_brow(marks, Vector2(39, -11), Vector2(15, -19), 3.6, "brow_worry", 2.0)
		_eye_dot(marks, Vector2(-26, 1), 9.2, "eye_tear", 2.4)
		_eye_dot(marks, Vector2(26, 1), 9.2, "eye_tear", 2.4)
		_tear_bead(marks, Vector2(-27, 12.2), 3.4, 4.2)
		_tear_bead(marks, Vector2(27, 12.2), 3.4, 4.2)
		_drop(marks, Vector2(38, 25), 0.55)
		_wavy_mouth(marks, Vector2(0, 20), color, 0.68, 3.8)
		return
	if hero == "Banban":
		_brow(marks, Vector2(-55, -10), Vector2(-17, -25), 4.0, "brow_worry", 2.0)
		_brow(marks, Vector2(63, -13), Vector2(25, -29), 4.0, "brow_worry", 2.0)
		_eye_big(marks, Vector2(-35, 6), IRIS["Banban"], "eye_tear", 1.04, 1.04, true)
		_fill_mark(marks, _oval(-35, 22.5, 15.0, 3.6), TEAR_POOL, 0.0, "tear")
		_heart_eye(marks, Vector2(35, 3.5), 1.0, INK, 0.0, "eye_heart", 2.7, false)
		_drop(marks, Vector2(57, 33), 0.8)
		_wavy_mouth(marks, Vector2(0, 24), color, 1.0, 4.2)
		return
	if hero == "Bobo":
		_brow(marks, Vector2(-58, -10), Vector2(-22, -26), 4.0, "brow_worry", 2.0)
		_brow(marks, Vector2(58, -10), Vector2(22, -26), 4.0, "brow_worry", 2.0)
		_eye_dot(marks, Vector2(-39, 5), 6.6, "eye_tear", 1.9)
		_eye_dot(marks, Vector2(39, 5), 6.6, "eye_tear", 1.9)
		_tear_bead(marks, Vector2(-39, 14.2), 3.6, 4.6)
		_tear_bead(marks, Vector2(39, 14.2), 3.6, 4.6)
		_drop(marks, Vector2(54, 32), 0.82)
		_wavy_mouth(marks, Vector2(0, 24), color, 1.0, 4.2)
		return
	if hero == "Bibi":
		_brow(marks, Vector2(-60, -12), Vector2(-25, -27), 4.0, "brow_worry", 2.0)
		_brow(marks, Vector2(60, -12), Vector2(25, -27), 4.0, "brow_worry", 2.0)
		_eye_bibi(marks, Vector2(-41, 7), 1.0, "eye_tear", 1.03, 1.03, false)
		_eye_bibi(marks, Vector2(41, 7), -1.0, "eye_tear", 1.03, 1.03, false)
		_fill_mark(marks, _oval(-41, 22.7, 9.5, 2.8), TEAR_POOL, 0.0, "tear")
		_fill_mark(marks, _oval(41, 22.7, 9.5, 2.8), TEAR_POOL, 0.0, "tear")
		_drop(marks, Vector2(-55, 32), 0.82)
		_wavy_mouth(marks, Vector2(0, 24), color, 1.0, 4.2)
		return
	_brow(marks, Vector2(-58, -10), Vector2(-22, -26), 4.0, "brow_worry", 2.0)
	_brow(marks, Vector2(58, -10), Vector2(22, -26), 4.0, "brow_worry", 2.0)
	_eye_big(marks, Vector2(-39, 5), IRIS["Nobi"], "eye_tear", 1.04, 1.04, true)
	_eye_big(marks, Vector2(39, 5), IRIS["Nobi"], "eye_tear", 1.04, 1.04, true)
	_fill_mark(marks, _oval(-39, 22.0, 14.5, 3.4), TEAR_POOL, 0.0, "tear")
	_fill_mark(marks, _oval(39, 22.0, 14.5, 3.4), TEAR_POOL, 0.0, "tear")
	_drop(marks, Vector2(56, 33), 0.82)
	_wavy_mouth(marks, Vector2(0, 24), color, 1.0, 4.2)

func _love(marks: Array, hero: String) -> void:
	var color := _mcol(hero)
	if hero == "Yesbi":
		_heart_eye(marks, Vector2(-26, 1), 0.48, PINK, -0.12, "eye_heart", 3.0, true)
		_heart_eye(marks, Vector2(26, 1), 0.48, PINK, 0.12, "eye_heart", 3.0, true)
		_heart_eye(marks, Vector2(-40, -20), 0.17, PINK, -0.15, "heart_small", 2.0, false)
		_heart_eye(marks, Vector2(40, -22), 0.14, PINK, 0.15, "heart_small", 2.0, false)
		_love_mouth(marks, Vector2(0, 20), color, 0.64)
		return
	if hero == "Banban":
		# 左眼换成粉色爱心；右眼眼罩固定为原位的墨色心眼，眼罩与头带保持原样。
		_heart_eye(marks, Vector2(-35, 3.5), 0.9, PINK, -0.08, "eye_heart", 3.4, true)
		_heart_eye(marks, Vector2(35, 3.5), 1.0, INK, 0.0, "eye_heart", 2.7, false)
		_heart_eye(marks, Vector2(-64, -32), 0.17, PINK, -0.15, "heart_small", 2.0, false)
		_heart_eye(marks, Vector2(64, -34), 0.14, PINK, 0.15, "heart_small", 2.0, false)
		_love_mouth(marks, Vector2(0, 24), color, 1.0)
		return
	var k := 0.68 if hero == "Nobi" else 0.64 if hero == "Bobo" else 0.66
	var x := 41.0 if hero == "Bibi" else 39.0
	var y := 7.0 if hero == "Bibi" else 5.0
	_heart_eye(marks, Vector2(-x, y), k, PINK, -0.10, "eye_heart", 3.4, true)
	_heart_eye(marks, Vector2(x, y), k, PINK, 0.10, "eye_heart", 3.4, true)
	_heart_eye(marks, Vector2(-60, -31), 0.18, PINK, -0.15, "heart_small", 2.2, false)
	_heart_eye(marks, Vector2(60, -33), 0.15, PINK, 0.15, "heart_small", 2.2, false)
	_love_mouth(marks, Vector2(0, 24), color, 1.0)
