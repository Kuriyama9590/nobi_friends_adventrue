extends Node2D

## 训练场边界。木头、干草和前景不动，只有绳上的布旗随风摆动。
const BARK := Color("663b22")
const WOOD := Color("d99358")
const GRAIN := Color("a5633c")
const LIT := Color("ffdc93")
const LEAF_INK := Color("3e5628")
const IVORY := Color("fffdf0")
const YELLOW := Color("ffde38")
const POSTS := [Vector2(850, 110), Vector2(923, 126), Vector2(994, 143),
		Vector2(1068, 163), Vector2(1143, 184), Vector2(1218, 207), Vector2(1292, 235)]
const COLORS := [Color("fc8691"), Color("ffde48"), Color("ff734b"),
		Color("9cd9e1"), Color("ffe062"), Color("f8835f"), Color("f9bc51")]
var _rng := RandomNumberGenerator.new()
var _flags := Node2D.new()
var _wind := 0.0
var _elapsed := 0.0


func _ready() -> void:
	add_child(_flags)
	_flags.draw.connect(_draw_flags)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 1.0 / 24.0:
		_wind += _elapsed
		_elapsed = 0.0
		_flags.queue_redraw()


func _r(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


func _shape(points: PackedVector2Array, tint: Color, edge := BARK, width := 1.7) -> void:
	draw_colored_polygon(points, tint)
	if width > 0:
		var outline := points.duplicate()
		outline.append(points[0])
		draw_polyline(outline, edge, width, true)


func _oval(p: Vector2, radii: Vector2, color: Color, angle := 0.0) -> void:
	var points := PackedVector2Array()
	for i in 20:
		points.append(p + (Vector2.from_angle(TAU * i / 20) * radii).rotated(angle))
	draw_colored_polygon(points, color)


func _draw() -> void:
	_rng.seed = 817
	for i in POSTS.size() - 1:
		var a: Vector2 = POSTS[i]
		var b: Vector2 = POSTS[i + 1]
		_oval(a.lerp(b, 0.5) + Vector2(7, -3), Vector2(54, 9), Color("5361264f"), (b-a).angle())
		for height in [18, 43]:
			_rail(a + Vector2(2, -height), b + Vector2(2, -height))
	for i in POSTS.size():
		var h := 57.0 + i * 1.2
		if i == 2 or i == 5:
			h = 130.0 if i == 2 else 144.0
		_post(POSTS[i], h)
	_hay(Vector2(930, 171), 0.87)
	_hay(Vector2(988, 202), 1.03)
	_corners()


func _rail(a: Vector2, b: Vector2) -> void:
	var w := a.distance_to(b)
	draw_set_transform(a, (b - a).angle())
	_shape([Vector2(0, -7), Vector2(w, -7), Vector2(w, 8), Vector2(0, 8)], Color("8f5330"))
	_shape([Vector2(0, -7), Vector2(w, -7), Vector2(w, 4), Vector2(0, 4)], WOOD, BARK, 1.0)
	draw_line(Vector2(1, -5.8), Vector2(w - 1, -5.8), LIT, 1.65, true)
	_shape([Vector2(1, -6), Vector2(14, -6), Vector2(20, 4), Vector2(1, 4)],
			Color("813e284e"), BARK, 0)
	var knot := Vector2(_r(25, w - 21), _r(-2.5, 0.5))
	_oval(knot, Vector2(5.4, 2.6), Color("ecb272"))
	_oval(knot, Vector2(3.6, 1.4), GRAIN)
	draw_polyline([Vector2(19, 0), knot - Vector2(8, 1), knot - Vector2(2, 3.4),
		knot + Vector2(7, -2), Vector2(w - 7, 0)], Color("a054339e"), 0.9, true)
	draw_line(Vector2(w * 0.47, 2), Vector2(w - 7, 2.5), Color("ffcd809c"), 1.1, true)
	draw_set_transform(Vector2.ZERO)


func _post(foot: Vector2, height: float) -> void:
	draw_set_transform(foot, 0.06)
	var y := -height
	_shape([Vector2(-9, y), Vector2(8, y), Vector2(9, -1), Vector2(1, 2),
		Vector2(-8, 0)], Color("995835"), BARK, 2.1)
	_shape([Vector2(-8, y), Vector2(4, y), Vector2(4, -1), Vector2(-7, 0)], WOOD, BARK, 0)
	draw_line(Vector2(-6.5, y + 1), Vector2(-5.8, -3), Color("ffcd85"), 2.1, true)
	draw_polyline([Vector2(0, y + 6), Vector2(0.4, y + 17), Vector2(-1.5, y + 24),
		Vector2(-1, y + 33)], GRAIN, 1.1, true)
	draw_line(Vector2(2.0, -7), Vector2(2.1, -26), GRAIN, 1.1, true)
	var cap := Vector2(0, y)
	_oval(cap, Vector2(10, 4.8), BARK)
	_oval(cap, Vector2(8.1, 3.3), Color("ffdb9e"))
	_oval(cap, Vector2(5.3, 2), Color("e5a362"))
	_oval(cap, Vector2(3.8, 1.4), LIT)
	for h in [18.0, 43.0]:
		var p := Vector2(-1.5, -h)
		_oval(p, Vector2(2.8, 3.35), Color("8f4f30"))
		_oval(p - Vector2(0.5, 0.7), Vector2(1.9, 2.45), Color("ecb377"))
		draw_circle(p - Vector2(0.9, 1.8), 0.86, IVORY)
	if height > 100:
		for j in [0, 1]:
			var dy: float = y + 11.0 + j * 3.4
			var rope := PackedVector2Array([Vector2(-10, dy), Vector2(-4, dy + 2),
				Vector2(4, dy + 2.4), Vector2(10, dy + 1)])
			draw_polyline(rope, BARK, 5.1, true)
			draw_polyline(rope, Color("ffe1ab"), 2.7, true)
		draw_polyline([cap + Vector2(-7, 14), cap + Vector2(-14, 18),
			cap + Vector2(-17, 25)], BARK, 3.5, true)
	draw_set_transform(Vector2.ZERO)
	_tuft(foot + Vector2(-6, 4), 1.0)
	_tuft(foot + Vector2(10, 5), 0.72)


func _rope(t: float) -> Vector2:
	return Vector2(1009 + t * 210, 27 + 50 * t + sin(t * PI) * 19.0)


func _draw_flags() -> void:
	var points := PackedVector2Array()
	for i in 36:
		points.append(_rope(i / 35.0))
	_flags.draw_polyline(points, BARK, 3.5, true)
	_flags.draw_polyline(points, LIT, 1.3, true)
	for i in COLORS.size():
		var a := _rope((i + 0.055) / COLORS.size())
		var b := _rope((i + 0.94) / COLORS.size())
		var breeze := sin(_wind * 2.1 - i * 0.8) * 3.2 + sin(_wind * 4.6 - i * 1.3) * 1.5
		var tip := (a + b) * 0.5 + Vector2(-4 + breeze, 26 - absf(breeze) * 0.55)
		var fold := b.lerp(tip, 0.5) + Vector2(breeze * 0.5, 1)
		_flags.draw_colored_polygon([a, b, fold, tip], COLORS[i])
		_flags.draw_colored_polygon([a, a.lerp(b, 0.52), tip], Color("fffbee29"))
		_flags.draw_line(a + Vector2(1, 2.3), b + Vector2(-1, 2.3), Color("fff6cfa1"), 1.9, true)
		_flags.draw_polyline([a, b, fold, tip, a], Color("6b4128"), 1.65, true)


func _hay(foot: Vector2, s: float) -> void:
	draw_set_transform(foot, 0.0, Vector2.ONE * s)
	_oval(Vector2(3, -3), Vector2(50, 12), Color("55621e68"), 0.1)
	var a := Vector2(-42, -44)
	var b := Vector2(20, -34)
	var depth := Vector2(22, -13)
	var tray := Vector2(0, 38)
	var outline := Color("9b5420")
	_shape([a, a + depth, b + depth, b], Color("ffe595"), outline)
	_shape([b, b + depth, b + depth + tray, b + tray], Color("dd9133"), outline)
	_shape([a, b, b + tray, a + tray], Color("ffc35a"), outline)
	for i in 99:
		var side := i % 3
		var from := a if side != 2 else b
		var u := b - a if side != 2 else depth
		var v := depth if side == 0 else tray
		var p := from + u * _r(0.0, 1.0) + v * _r(0.0, 1.0)
		var d := u.normalized() if side == 0 else Vector2.DOWN
		var ink := Color("b2682485") if i % 2 else Color("fff8bbba")
		draw_line(p - 2.7 * d, p + d.rotated(_r(-0.45, 0.45)) * _r(2, 5), ink, _r(1, 2), true)
	draw_line(a + Vector2(2, 2.5), b + Vector2(-1, 2.5), Color("fff5a1"), 2.5, true)
	var ties := []
	for t in [0.23, 0.76]:
		var p := a.lerp(b, t)
		ties.append(PackedVector2Array([p + tray, p + Vector2(-1, 5), p, p + depth]))
	ties.append(PackedVector2Array([a + tray * 0.54, b + tray * 0.53, b + tray * 0.51 + depth]))
	for tie in ties:
		draw_polyline(tie, outline, 4.6, true)
		draw_polyline(tie, Color("efb66a"), 2.35, true)
		draw_polyline(tie, Color("ffe9a3"), 0.84, true)
	draw_set_transform(Vector2.ZERO)
	_tuft(foot + Vector2(31, 3), 0.71)


func _tuft(p: Vector2, s: float) -> void:
	for i in [-1, 0, 1]:
		var base := p + Vector2(i * 5, 0) * s
		var tip := base + Vector2(i * 4, -_r(4, 10)) * s
		draw_polyline([base, base.lerp(tip, 0.6) + Vector2(-1, -1), tip],
				Color("93ae3d"), 2.2 * s, true)


func _rosette(p: Vector2, size: float, shade: Color, flower := false) -> void:
	var count := 6 if flower else 5
	var a := _r(0.0, PI)
	var rim := Color("875226") if flower else LEAF_INK
	for border in [true, false]:
		for i in count:
			var angle := a + i * TAU / count
			var offset := Vector2.from_angle(angle) * Vector2(0.54, 0.46) * size
			var radii := size * Vector2(0.54, 0.34 if flower else 0.42)
			if border:
				radii += Vector2.ONE * (1.45 if flower else 1.88)
			_oval(p + offset, radii, rim if border else shade, angle)
	if flower:
		_oval(p, Vector2(0.4, 0.35) * size, Color("ea9320"))
		_oval(p + Vector2(-0.5, -1), Vector2(0.32, 0.24) * size, Color("ffd834"))
		draw_circle(p + Vector2(-1.7, -2), size * 0.12, Color("fff6c0"))
	else:
		for i in count:
			var d := Vector2.from_angle(a + i * TAU / count)
			draw_line(p, p + d * size * 0.68, Color("436f318e"), 1.3, true)
		_oval(p + Vector2(-0.37, -0.51) * size, Vector2(0.22, 0.1) * size,
				Color("efff9777"), -0.47)


func _corners() -> void:
	for side in [-1, 1]:
		var base := Vector2(0 if side == 1 else 1280, 760)
		_oval(base, Vector2(176, 34), Color("51642164"))
		var rock := base + Vector2(side * 157, -25)
		_oval(rock, Vector2(36, 23), Color("8b6044"))
		_oval(rock, Vector2(34, 21), Color("cba28e"))
		_oval(rock + Vector2(-3, -8), Vector2(27, 13), Color("f1d4af"))
		_oval(rock + Vector2(-11, -14), Vector2(10, 3), Color("ffefd0"), -0.25)
		for i in 8:
			_tuft(rock + Vector2(_r(-42, 34), _r(-5, 17)), _r(0.65, 1.4))
		for row in 3:
			for i in 7:
				var dx: float = i * 24.0 + _r(-9, 5)
				var dy: float = -115.0 + i * 17 + row * 38 + _r(-9, 9)
				var c := base + Vector2(side * dx, dy)
				var green := Color("4b8a43").lerp(Color("8abb40"), _r(0, 0.94))
				_rosette(c, _r(25, 39), green)
		for pos: Vector2 in [Vector2(13, -114), Vector2(27, -44), Vector2(103, -16),
				Vector2(156, -8), Vector2(180, 2)]:
			_rosette(base + Vector2(side, 1) * pos, _r(15, 28), Color("bdd840"))
		for pos: Vector2 in [Vector2(53, -104), Vector2(80, -82), Vector2(49, -63),
				Vector2(80, -41), Vector2(117, -30)]:
			var p := base + Vector2(side, 1) * pos + Vector2(_r(-5, 5), _r(-3, 3))
			draw_line(p, p + Vector2(side * 3, 21), Color("81a53a"), 3.0, true)
			_rosette(p, _r(10.5, 15.5), IVORY if pos.y < -55 else YELLOW, true)
