extends Node2D

## 磨坊前的空地。草色、磨损、岸石和林子只画一次，流水有独立的小画布。
const FIELD := Vector2i(1280, 760)
const LEAF_INK := Color("425830")
const STEM := Color("779731")
const GRASS := Color("97b642")
const DAISY := Color("fffdee")
const BUTTERCUP := Color("ffe545")
var _rng := RandomNumberGenerator.new()
var _background := SubViewport.new()
var _pen := Node2D.new()
var _current := Node2D.new()
var _turf_texture: ImageTexture
var _paper_texture: ImageTexture
var _time := 0.0


func _ready() -> void:
	_background.size = FIELD
	_background.disable_3d = true
	_background.render_target_update_mode = SubViewport.UPDATE_ONCE
	_background.msaa_2d = Viewport.MSAA_2X
	_background.gui_disable_input = true
	add_child(_background)
	_background.add_child(_pen)
	_pen.draw.connect(_paint_meadow)
	add_child(_current)
	_current.draw.connect(_draw_current)


func _draw() -> void:
	draw_texture(_background.get_texture(), Vector2.ZERO)


func _process(delta: float) -> void:
	_time += delta
	_current.queue_redraw()


func _rand(lo: float, hi: float) -> float:
	return _rng.randf_range(lo, hi)


func _oval(p: Vector2, w: float, h: float, tint: Color, angle := 0.0) -> void:
	var radius := maxf(w, h)
	_pen.draw_set_transform(p, angle, Vector2(w, h) / radius)
	_pen.draw_circle(Vector2.ZERO, radius, tint)
	_pen.draw_set_transform(Vector2.ZERO)


func _paint_meadow() -> void:
	_rng.seed = 82732
	_paint_grass()
	_tree_shadow(Vector2(8, 359), 97)
	_tree_shadow(Vector2(927, 174), 79)
	_tree_shadow(Vector2(1270, 285), 103)
	_tree_shadow(Vector2(1227, 595), 97)
	for i in 125:
		var p := Vector2(_rand(5, 1275), _rand(94, 755))
		if p.x > 150 and p.x < 1130 and p.y > 260 and p.y < 650 and i > 35:
			continue
		_tuft(p, _rand(0.36, 1.04), Color("91af3ba6"))
	_paint_brook()
	_path()
	_grove()
	for pos: Vector2 in [Vector2(75, 248), Vector2(114, 248), Vector2(10, 280),
			Vector2(46, 268), Vector2(256, 221), Vector2(279, 228)]:
		_bush(pos, _rand(27, 45))
	for pos: Vector2 in [Vector2(22, 252), Vector2(47, 277), Vector2(106, 238),
			Vector2(82, 254), Vector2(125, 258), Vector2(265, 197)]:
		_flower(pos, _rand(7.2, 11.5), BUTTERCUP if pos.x < 60 else DAISY)
	for pos: Vector2 in [Vector2(113, 311), Vector2(55, 521), Vector2(271, 692),
			Vector2(1122, 664), Vector2(1211, 410), Vector2(667, 149)]:
		_tuft(pos + Vector2(1, 5), 0.72, GRASS)
		_flower(pos, 4.1, DAISY)
		_flower(pos + Vector2(9, 2), 2.9, BUTTERCUP)


func _paint_grass() -> void:
	# 在斜视地面上画一圈被踩淡的草。粗噪声决定草色，细噪声打散土路边缘。
	var noise := FastNoiseLite.new()
	noise.seed = 82
	noise.frequency = 0.014
	noise.fractal_octaves = 4
	var turf := Image.create(FIELD.x / 2, FIELD.y / 2, false, Image.FORMAT_RGB8)
	var shade := Color("b9d756")
	var sunny := Color("e4f278")
	var sand := Color("ffe49b")
	for y in turf.get_height():
		var v := (y - 216.0) / 91.0
		var vv := sqrt(v * v + 0.035)
		for x in turf.get_width():
			var u := (x - 314.0) / 228.0
			var mottling := noise.get_noise_2d(x, y * 1.55)
			var fleck := noise.get_noise_2d(x * 5.0, y * 9.0)
			var edge := sqrt(u * u + 0.04) + vv - 1.14 + 0.18 * mottling
			var wear := 1.0 - smoothstep(0.02, 0.51, absf(edge))
			var sun := 0.95 - 0.13 * u * u - 0.09 * v * v + 0.38 * mottling + 0.13 * fleck
			var grass := shade.lerp(sunny, clampf(sun, 0.0, 1.0))
			var dirt := smoothstep(0.12, 1.28, wear * 0.88 + 0.54 * fleck + 0.32 * mottling)
			turf.set_pixel(x, y, grass.lerp(sand, dirt * 0.85))
	var field_rect := Rect2(Vector2.ZERO, FIELD)
	_turf_texture = ImageTexture.create_from_image(turf)
	_pen.draw_texture_rect(_turf_texture, field_rect, false)
	noise.frequency = 0.25
	noise.fractal_octaves = 2
	var tooth := noise.get_image(FIELD.x, FIELD.y)
	_paper_texture = ImageTexture.create_from_image(tooth)
	_pen.draw_texture_rect(_paper_texture, field_rect, false, Color("ffffff0a"))


func _tree_shadow(p: Vector2, radius: float) -> void:
	for i in 20:
		var angle := _rand(-PI, PI)
		var c := p + Vector2.from_angle(angle) * Vector2(1.0, 0.48) * _rand(0, radius)
		var r := _rand(7.0, 18.0)
		for j in 5:
			var a := j * TAU / 5.0
			var d := Vector2.from_angle(a) * Vector2(1.0, 0.54)
			_oval(c + d * r * 0.7, r * 0.71, r * 0.42, Color("aac64f"), d.angle())


func _tuft(p: Vector2, s: float, tint := GRASS) -> void:
	for i in [-1, 0, 1]:
		var base := p + Vector2(i * 7.0, _rand(0.0, 2.4)) * s
		var bend := Vector2(i * 4.0 + 2.0, -_rand(4.2, 7.6) - (3 if i == 0 else 0)) * s
		var tip := base + bend
		var elbow := base + bend * Vector2(0.37, 0.71)
		_pen.draw_polyline([base, elbow, tip, tip + Vector2(2, 0) * s], tint, s * 1.8, true)


func _river_y(x: float, bank := 0.0) -> float:
	var center := 145.0 - 0.40 * (x - 351) - 0.22 * maxf(0, x - 686)
	# 水轮下面的近岸向外弯，让出桨板落水和泡沫散开的位置。
	center += 31.0 * (1.0 - smoothstep(65.0, 120.0, absf(x - 350.0)))
	center -= 34.0 * (1.0 - smoothstep(260.0, 310.0, x))
	return center + 4.2 * sin(x * 0.032) + bank * (40.5 + 4.0 * cos(x * 0.064))


func _paint_brook() -> void:
	# 两岸往水心逐层提亮，水流从上游拐向水车。
	var colors := [Color("839944"), Color("907761"), Color("226f72"),
		Color("41b6b3"), Color("50ceca"), Color("68e0d3")]
	var widths := [1.17, 1.08, 1.0, 0.91, 0.79, 0.58]
	for band in colors.size():
		var strip := PackedVector2Array()
		for x in range(266, 806, 3):
			strip.append(Vector2(x, _river_y(x, -widths[band]) + _rand(-2, 2)))
		for x in range(805, 265, -3):
			strip.append(Vector2(x, _river_y(x, widths[band]) + _rand(-2, 2)))
		_pen.draw_colored_polygon(strip, colors[band])
	for i in 177:
		var x := _rand(322, 751)
		var p := Vector2(x, _river_y(x, _rand(-0.94, 0.94)))
		_oval(p, _rand(2, 13), _rand(0.5, 2.4),
			Color("ecfffb77") if i % 3 else Color("1da89c69"), _rand(-0.4, -0.05))
	for bank in [-1.0, 1.0]:
		for i in 20:
			var x := 305.0 + i * 21.5
			var p := Vector2(x, _river_y(x, bank))
			var r := _rand(10, 21)
			_oval(p + Vector2(0, -bank * 4), r + 2, r * 0.43, Color("ceffff"))
			_stone(p, r, r * _rand(0.54, 0.81))
			if bank > 0:
				_tuft(p + Vector2(6, r * 0.66), _rand(0.47, 1.0))
	for p: Vector2 in [Vector2(397, 63), Vector2(445, 51), Vector2(493, 36),
			Vector2(527, 40), Vector2(617, 9), Vector2(578, 125),
			Vector2(623, 112), Vector2(662, 102), Vector2(722, 55)]:
		_bush(p, _rand(24, 39))
	for p: Vector2 in [Vector2(455, 25), Vector2(486, 11), Vector2(654, 85),
			Vector2(676, 91), Vector2(726, 32)]:
		_flower(p, _rand(6.0, 10.0), BUTTERCUP if p.x < 500 else DAISY)


func _stone(p: Vector2, w: float, h: float) -> void:
	var rim := PackedVector2Array()
	var crown := PackedVector2Array()
	_oval(p + Vector2(1.7, h * 0.76), w * 1.14, h * 0.63, Color("58612448"))
	for i in 16:
		var angle := i * TAU / 16
		var d := Vector2.from_angle(angle) * _rand(0.91, 1.04)
		rim.append(p + Vector2(w, h) * d)
		crown.append(p + Vector2(-w * 0.03, -h * 0.24) + Vector2(w * 0.95, h * 0.69) * d)
	_pen.draw_colored_polygon(rim, Color("c69f84"))
	_pen.draw_colored_polygon(crown, Color("f6dcbc").lerp(Color("fff0d3"), _rand(0, 0.86)))
	rim.append(rim[0])
	_pen.draw_polyline(rim, Color("956d59"), 1.4, true)
	_pen.draw_polyline(crown.slice(8, 14), Color("fff6e0"), 1.45, true)
	_pen.draw_line(p + Vector2(0.46 * w, 0.82 * h), p + Vector2(0.34 * w, 0.31 * h),
		Color("a47661"), 1.25, true)
	_oval(p + Vector2(-0.37 * w, -0.05 * h), 0.13 * w, 0.12 * h, Color("c5907957"), -0.25)


func _path() -> void:
	var stones := [Vector2(799, -5), Vector2(781, 11), Vector2(803, 22),
		Vector2(782, 37), Vector2(806, 47), Vector2(780, 58),
		Vector2(756, 70), Vector2(781, 76), Vector2(754, 91),
		Vector2(728, 102), Vector2(762, 112), Vector2(705, 121)]
	for i in stones.size():
		var w := 16.0 + i * 0.86
		var p: Vector2 = stones[i]
		_stone(p, w, w * _rand(0.36, 0.46))
		if i % 2:
			_tuft(p + Vector2(-w, 4), 0.53, Color("a5b446"))


func _clover(p: Vector2, size: float, leaf: Color) -> void:
	var angle := _rand(0.0, 1.26)
	for edge in [true, false]:
		for i in 5:
			var a := angle + TAU * i / 5
			var center := p + Vector2.from_angle(a) * size * 0.49
			var border := 1.38 if edge else 0.0
			_oval(center, size * 0.57 + border, size * 0.39 + border,
				LEAF_INK if edge else leaf, a)
	for i in 5:
		var d := Vector2.from_angle(angle + TAU * i / 5)
		_pen.draw_line(p, p + d * size * 0.63, Color("57883367"), 1.1, true)
	_oval(p - Vector2(0.29, 0.59) * size, size * 0.21, size * 0.09, Color("ffffbb64"), -0.44)


func _bush(p: Vector2, radius: float) -> void:
	_oval(p, radius * 1.2, radius * 0.28, Color("4e661b74"))
	var c := p - Vector2(0, radius * 0.58)
	var centers := PackedVector2Array()
	var sizes := PackedFloat32Array()
	for i in 11:
		var offset := Vector2.from_angle(i * TAU / 11) * Vector2(0.72, 0.46)
		centers.append(c + offset * radius)
		sizes.append(_rand(0.24, 0.39) * radius)
	for edge in [true, false]:
		for i in centers.size():
			_pen.draw_circle(centers[i], sizes[i] + (1.7 if edge else 0.0),
				LEAF_INK if edge else Color("508940"))
	_pen.draw_circle(c, radius * 0.61, Color("508940"))
	for i in 11:
		var light := 0.64 - (centers[i].y - c.y) / radius
		_pen.draw_circle(centers[i] - Vector2(0, sizes[i] * 0.16), sizes[i] * 0.84,
			Color("398149").lerp(Color("abcc39"), light))
	for i in 8:
		var dot := Vector2(_rand(-0.7, 0.7), _rand(-0.46, 0.23)) * radius
		_oval(c + dot, radius * 0.17, radius * 0.1, Color("deef5a64"), _rand(-1, 1))
	_clover(c + Vector2(-0.16, -0.21) * radius, radius * 0.56, Color("beda45"))
	_clover(c + Vector2(0.36, 0.04) * radius, radius * 0.31, Color("dae94b"))
	_tuft(p + Vector2(radius * 0.72, 1), 0.68)


func _flower(p: Vector2, r: float, tint: Color) -> void:
	_pen.draw_line(p, p + Vector2(-r * 0.19, r * 1.28), STEM, r * 0.17, true)
	var rotation_offset := _rand(-0.4, 0.4)
	for edge in [true, false]:
		var border := 0.95 if edge else 0.0
		for i in 6:
			var a := TAU * i / 6 + rotation_offset
			var pos := p + Vector2.from_angle(a) * Vector2(0.62, 0.53) * r
			_oval(pos, r * 0.48 + border, r * 0.33 + border, Color("b56d3b") if edge else tint, a)
	_oval(p, r * 0.4, r * 0.33, Color("f39e24"))
	_oval(p - Vector2(0.06, 0.09) * r, r * 0.29, r * 0.21, Color("ffdc43"))
	_oval(p - Vector2(0.13, 0.14) * r, r * 0.12, r * 0.09, Color("fff7bc"))


func _grove() -> void:
	# 林子沿围栏下倾，留出顶部石径的出口。
	_pen.draw_colored_polygon([Vector2(856, -1), Vector2(1280, -1),
		Vector2(1280, 205), Vector2(849, 86)], Color("376940"))
	for i in 10:
		var x := 872.0 + i * 47
		_bush(Vector2(x, 76 + (x - 860) * 0.26), _rand(41, 55))
	for i in 4:
		var foot := Vector2(920 + i * 113, 76 + i * 25)
		for side in [-1, 1]:
			var branch := PackedVector2Array([foot, foot - Vector2(1, 45),
				foot + Vector2(side * 54, -94)])
			_pen.draw_polyline(branch, Color("584033"), 21.0, true)
			_pen.draw_polyline(branch, Color("9d6440"), 15.0, true)
			_pen.draw_polyline(branch, Color("c48a51"), 4.0, true)
	for i in 11:
		var x := 879.0 + i * 43
		_bush(Vector2(x, 108 + (x - 860) * 0.30 + _rand(-8, 7)), _rand(30, 48))
	for i in 16:
		var x := 900.0 + i * 26
		var shade := Color("5a9e40").lerp(Color("a8d23d"), _rand(0, 0.7))
		_clover(Vector2(x, 5 + (x - 900) * 0.17 + _rand(-8, 13)), _rand(27, 44), shade)
	for i in 11:
		_clover(Vector2(910 + i * 39, _rand(-22, 10)), _rand(29, 51),
			Color("a6ca35").lerp(Color("d4ea46"), _rand(0, 1)))
	for p: Vector2 in [Vector2(865, 68), Vector2(894, 73), Vector2(913, 53),
			Vector2(943, 62), Vector2(1244, 145), Vector2(1267, 158),
			Vector2(1235, 216), Vector2(1254, 224)]:
		_flower(p, _rand(6, 11), BUTTERCUP if p.x == 913 else DAISY)


func _draw_current() -> void:
	# 只重绘水上的亮线，使用错开的周期让它们在两岸之间消长。
	for i in 36:
		var t := fposmod(_time * (0.11 + 0.015 * (i % 4)) + i * 0.618, 1.0)
		var x := lerpf(687.0, 419.0, t)
		var y := _river_y(x, sin(i * 2.6) * 0.39) + 1.6 * sin(_time * 2 + i)
		var p := Vector2(x, y)
		var length := (6.0 + i % 11) * sin(t * PI)
		var color := Color(0.91, 1, 0.98, 0.72 * sin(t * PI))
		_current.draw_polyline([p, p + Vector2(length * 0.4, -length * 0.17),
			p + Vector2(length, -length * 0.27)], color, 1.44, true)
	for i in 7:
		var x := 445.0 + i * 35
		var p := Vector2(x, _river_y(x, 0.26 * cos(i * 4.0)))
		var a := pow(maxf(0.0, sin(_time * 2.2 + i * 17.1)), 5.0)
		var h := Vector2.RIGHT * (4.4 * a)
		var v := Vector2.DOWN * (5.7 * a)
		if a > 0.08:
			_current.draw_colored_polygon([p - h, p - (v + h) * 0.2, p - v,
				p + (h - v) * 0.2, p + h, p + (h + v) * 0.2, p + v,
				p + (v - h) * 0.2], Color(1, 1, 0.91, a))
