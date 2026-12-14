extends Node2D
## 磨坊的原点设在地面，方便和走过门前的角色一起按脚底排序。

const ORIGIN := Vector2(0, -215)
const FRONT := Vector2(351, 114) + ORIGIN
const AXLE := Vector2(36, 14)
const PROJECTION := Transform2D(Vector2(0.83, -0.165), Vector2(0.025, 0.98), Vector2.ZERO)
const SPOKES := 10
const INK := Color("623720")
const SEAM := Color("915638")
const TIMBER := Color("cf8954")
const HONEY := Color("e9a75f")
const EDGE := Color("ffda94")
const MILK := Color("fff8de")
const FOAM := Color("f1ffff")
const LEAF := Color("456535")

var fast := false
var _phase := 0.0
var _flow := 0.0
var _timer := 0.0
var _wheels: Array[Node2D] = []
var _paddles: Node2D
var _foam: Node2D
var _pen: Node2D


func interact() -> void:
	fast = not fast
	if is_node_ready():
		_foam.queue_redraw()


func _ready() -> void:
	_wheel(false)
	_paddles = _layer("Paddles", FRONT, _draw_paddles)
	_paddles.show_behind_parent = true
	_wheel(true)
	_layer("Flume", ORIGIN, _draw_flume)
	_foam = _layer("Water", ORIGIN, _draw_water)


func _layer(title: String, at: Vector2, paint: Callable) -> Node2D:
	var node := Node2D.new()
	node.name = title
	node.position = at
	node.draw.connect(paint.bind(node))
	add_child(node)
	return node


func _wheel(front: bool) -> void:
	# 轮辋和辐条只画一次。在斜视投影之下旋转，轮缘始终保持椭圆。
	var plane := Node2D.new()
	plane.name = "Near" if front else "Far"
	plane.transform = PROJECTION
	plane.position = FRONT if front else FRONT - AXLE
	plane.show_behind_parent = not front
	add_child(plane)
	var disc := Node2D.new()
	disc.name = "Wheel"
	disc.draw.connect(_draw_disc.bind(disc, front))
	plane.add_child(disc)
	_wheels.append(disc)


func _process(delta: float) -> void:
	_timer += delta
	if _timer < 1.0 / (36 if fast else 24):
		return
	_phase = fposmod(_phase + _timer * (1.65 if fast else 0.21), TAU)
	_flow = fposmod(_flow + _timer * (1.85 if fast else 0.8), 100.0)
	_timer = 0
	for wheel in _wheels:
		wheel.rotation = _phase
	_paddles.queue_redraw()
	_foam.queue_redraw()


func _shape(points: PackedVector2Array, color: Color, edge: Color = INK, width := 1.65) -> void:
	_pen.draw_colored_polygon(points, color)
	if width > 0:
		var border := points.duplicate()
		border.append(points[0])
		_pen.draw_polyline(border, edge, width, true)


func _poly(xy: Array, color: Color, edge: Color = INK, width := 1.65) -> void:
	var points := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		points.append(Vector2(xy[i], xy[i + 1]))
	_shape(points, color, edge, width)


func _line(a: Vector2, b: Vector2, color: Color, width := 1.0) -> void:
	_pen.draw_line(a, b, color, width, true)


func _dot(p: Vector2, radius: float, color: Color) -> void:
	_pen.draw_circle(p, radius, color, true, -1, true)


func _oval(p: Vector2, w: float, h: float, color: Color, angle := 0.0) -> void:
	var points := PackedVector2Array()
	for i in 20:
		points.append(p + (Vector2.from_angle(TAU * i / 20.0) * Vector2(w, h)).rotated(angle))
	_pen.draw_colored_polygon(points, color)


func _peg(p: Vector2, r: float) -> void:
	_dot(p, r, INK)
	_dot(p, r * 0.75, Color("bc8660"))
	_dot(p - Vector2.ONE * (r * 0.28), r * 0.32, MILK)


func _beam(a: Vector2, b: Vector2, size: float, wood := TIMBER) -> void:
	var half := (b - a).normalized().rotated(PI / 2) * size * 0.5
	_shape([a + half, b + half, b - half, a - half], wood)
	_line(a + half * 0.68, b + half * 0.68, Color("92492580"), size * 0.21)
	_line(a - half * 0.76, b - half * 0.76, Color("ffdc92cb"), size * 0.11)
	_line(a.lerp(b, 0.15), a.lerp(b, 0.49) - half * 0.1, Color("aa5d36a1"))
	_line(a.lerp(b, 0.57) - half * 0.28, a.lerp(b, 0.87) - half * 0.33, Color("ad623953"))


func _draw() -> void:
	_pen = self
	draw_set_transform(ORIGIN)
	_oval(Vector2(118, 208), 172, 22, Color("62622849"), -0.17)
	_poly([247, -20, 313, 1, 312, 142, 261, 160], Color("834529"))
	_beam(Vector2(265, 70), Vector2(317, 99), 28, Color("8d492e"))
	# 正面各部件共用一组倾斜轴，门窗和石阶随墙根一起透视。
	draw_set_transform_matrix(Transform2D(Vector2(1, -0.17), Vector2(0.035, 1), ORIGIN + Vector2(0, 204)))
	_poly([-44, -236, 272, -236, 272, 0, -44, 0], Color("fff1d3"), INK, 2.4)
	_poly([-40, -147, 271, -147, 271, -98, 126, -108, 121, -78, -40, -74],
			Color("dca66d48"), INK, 0)
	for x in [8, 99, 147, 206, 249]:
		var y := -50 - int(x) % 46
		_line(Vector2(x, y), Vector2(x + 9, y), Color("edcc9f"), 2)
		_line(Vector2(x + 6, y - 3), Vector2(x + 12, y - 3), Color("f4dab4"), 2)
	for row in 2:
		for i in 11:
			var x := -34 + i * 31 + row * 15
			if x >= 272:
				continue
			_block(x, -32 + 16 * row, mini(31, 272 - x), 16, i + row)
	# 石缝边的苔痕，靠水的一侧更密。
	for p: Vector2 in [Vector2(15, -14), Vector2(96, -5), Vector2(232, -12), Vector2(258, -29)]:
		for i in 9:
			var moss := p + Vector2(i*2.6-10, sin(i*2.5) * 1.8)
			_oval(moss, 3.4, 2.7, Color("89984a"))
			_dot(moss + Vector2(0, -1.7), 1.6, Color("b6c755"))
	_beam(Vector2(122, 1), Vector2(122, -151), 17)
	_beam(Vector2(264, -28), Vector2(264, -152), 14)
	_beam(Vector2(116, -127), Vector2(279, -127), 15)
	_peg(Vector2(265, -127), 2.6)
	_beam(Vector2(138, -136), Vector2(163, -169), 12)
	_beam(Vector2(244, -137), Vector2(266, -165), 11)
	_door()
	_window(57, -44, 30, 61, true)
	_window(204, -131, 24, 54, false)
	_lantern()
	_roof()
	_steps()
	draw_set_transform(ORIGIN)
	_bush(Vector2(259, 174), 0.92)
	_bush(Vector2(92, 212), 0.94)
	_bush(Vector2(28, 227), 1.22)


func _block(x: float, y: float, w: float, h: float, index: int) -> void:
	var stone: Color = [Color("dfc5ad"), Color("efd8c0"), Color("e8d0b9")][index % 3]
	_poly([x, y+3, x+3, y, x+w-2, y, x+w, y+3, x+w, y+h-1, x+2, y+h, x, y+h-2],
			stone, Color("ae846e"), 1.1)
	_line(Vector2(x+3, y+1.5), Vector2(x+w-2, y+1.5), MILK, 1.8)
	_line(Vector2(x+2, y+h-2), Vector2(x+w-2, y+h-2), Color("c2957d88"), 2)


func _steps() -> void:
	for row in 2:
		var x := 138 + 13 * row
		var y := 13 * row
		_poly([x, y, x+88, y, x+101, y+6, x+12, y+6], MILK, SEAM, 1.4)
		_poly([x, y, x+12, y+6, x+12, y+15, x, y+9], Color("ae8473"), SEAM, 1.3)
		for j in 3:
			var sx := x + 12 + j * 30
			_block(sx, y+6, 30, 9, row+j)
			_line(Vector2(sx-11, y), Vector2(sx, y+6), Color("c39379"))


func _arch(x: float, bottom: float, radius: float, h: float, paint: Color) -> void:
	var arc := PackedVector2Array([Vector2(x-radius, bottom)])
	for i in 21:
		arc.append(Vector2(x, bottom-h+radius) + Vector2.from_angle(PI + i * PI/20.0) * radius)
	arc.append(Vector2(x+radius, bottom))
	_shape(arc, paint)


func _door() -> void:
	_arch(179, 0, 36, 104, Color("c28a55"))
	_arch(179, 0, 29, 97, Color("75412b"))
	_arch(178, -1, 26, 91, HONEY)
	for i in range(-2, 3):
		var x := 178 + i * 10
		var y := -65 - sqrt(26 * 26 - i * i * 100)
		_line(Vector2(x, y), Vector2(x, -2), Color("a35934"), 1.25)
		_line(Vector2(x+1.6, y+1), Vector2(x+1.6, -3), Color("ffda8a"), 1.2)
		_line(Vector2(x+4, -64+i*3), Vector2(x+5, -48+i*3), Color("be723b"))
	_oval(Vector2(163, -29), 1.45, 4.5, Color("ac6839"))
	_line(Vector2(146, -67), Vector2(146, -5), EDGE, 2)
	_peg(Vector2(193, -47), 6.5)
	var pull := Vector2(193, -39)
	for color_width in [[Color("533327"), 6.0], [Color("bf8551"), 2.6]]:
		_pen.draw_arc(pull, 8, 0, TAU, 30, color_width[0], color_width[1], true)
	_pen.draw_arc(pull, 8, 2.4, 3.8, 8, EDGE, 1.25, true)
	_beam(Vector2(136, -113), Vector2(136, -74), 7)
	_beam(Vector2(136, -83), Vector2(157, -104), 6)
	_beam(Vector2(135, -108), Vector2(168, -99), 8)
	_peg(Vector2(167, -99), 5)


func _window(x: int, y: int, r: int, h: int, shutters: bool) -> void:
	_arch(x, y, r, h, TIMBER)
	_arch(x, y-1, r-6, h-6, Color("4b8395"))
	_poly([x-r+7, y-21, x+r-7, y-36, x+r-7, y-1, x-r+7, y-1],
			Color("8ed6dc"), INK, 0)
	_line(Vector2(x-r+10, y-7), Vector2(x-5, y-25), Color("d8ffffa1"), 4)
	_beam(Vector2(x, y-h+6), Vector2(x, y), 5, HONEY)
	_beam(Vector2(x-r+5, y-26), Vector2(x+r-5, y-26), 5, HONEY)
	if shutters:
		for side in [-1, 1]:
			var a: int = x + side * r
			var b: int = a + side * 22
			_poly([a, y, a, y-46, a+side*7, y-53, b-side*3, y-55, b, y-53, b, y], TIMBER)
			_line(Vector2(a+side*10, y-52), Vector2(a+side*10, y), SEAM)
			for dy in [-33, -12]:
				_beam(Vector2(a, y+dy), Vector2(b, y+dy), 5, HONEY)
	_poly([x-r-1, y, x+r+4, y, x+r+2, y+15, x-r+6, y+15], Color("c37b42"))
	_poly([x-r-2, y-1, x-r+5, y+2, x-r+6, y+15, x-r-2, y+11], SEAM)
	_line(Vector2(x-r+6, y+6), Vector2(x+r, y+6), Color("a36139"), 1.5)
	for j in 10:
		_dot(Vector2(x-r+3 + j * r * 0.2, y-2+cos(j*4)*3), 6.1, LEAF)
	for j in 9:
		_oval(Vector2(x-r+5 + j * r * 0.22, y-4+sin(j*2)*2), 4, 7, Color("92b73d"), j * 2.4)
	for j in 3:
		_flower(Vector2(x + (j-1) * r * 0.66, y-7-5*(j%2)), 8 if shutters else 6, Color("fffef5"))


func _lantern() -> void:
	# 支架与罩体
	_oval(Vector2(237, -76), 24, 31, Color("ffcf4022"))
	_oval(Vector2(237, -76), 20, 25, Color("ffc84445"))
	_peg(Vector2(229, -101), 6.5)
	_pen.draw_arc(Vector2(237, -99), 7, PI, TAU + 0.9, 15, INK, 4, true)
	_poly([223,-88, 252,-88, 248,-64, 228,-64], Color("ffb82a"), INK, 2.6)
	_poly([225,-87, 237,-86, 237,-66, 229,-66], Color("ffe878"), INK, 0)
	_oval(Vector2(233,-76), 3, 6, MILK)
	_line(Vector2(239,-87), Vector2(239,-65), SEAM, 2)
	_poly([220,-88, 236,-97, 242,-96, 255,-87, 241,-84, 221,-85], Color("754634"))
	_line(Vector2(241,-94), Vector2(250,-88), Color("f2bd79"), 2)
	_beam(Vector2(226,-64), Vector2(250,-64), 4, Color("855040"))
	_dot(Vector2(238,-59), 3, INK)


func _roof() -> void:
	# 山墙斜梁和脊瓦
	_beam(Vector2(202,-227), Vector2(294,-112), 18, Color("995632"))
	_beam(Vector2(116,-114), Vector2(202,-227), 15, Color("ab6035"))
	for i in 5:
		var x := 283 - 19 * i
		var y := -129 - 24 * i
		_poly([x-19,y-16, x-3,y+4, x+4,y+7, x+11,y+5, x+15,y-4, x-2,y-28],
				Color("e76a46"), SEAM, 1.4)
		_line(Vector2(x-6, y-25), Vector2(x+12, y-5), Color("ffae72"), 2)
	_beam(Vector2(-45,-102), Vector2(142,-102), 17, Color("904932"))
	_poly([-75,-217, 63,-217, 146,-107, -48,-106], Color("943e2a"))
	var reds := [Color("ef7852"), Color("ff935d"), Color("f58559"), Color("f78051")]
	for row in 5:
		for col in 6:
			var x := 113 - 16 * row - 31 * col
			if x < -55:
				continue
			var y := -111 - 22 * row + (col + row) % 3
			_poly([x-22,y-33, x+12,y-33, x+31,y-6, x+31,y, x+26,y+5, x+16,y+7,
				x+7,y+5, x+2,y+1], Color("c25036"), Color("863c29"), 1.6)
			_poly([x-21,y-33, x+11,y-33, x+30,y-7, x+29,y-2, x+24,y+2, x+15,y+3,
				x+6,y+1], reds[(col*3+row) % 4], INK, 0)
			_line(Vector2(x+12,y-29), Vector2(x+26,y-9), Color("ffb673"), 1.3)
			_dot(Vector2(x+13, y-7), 1.5, Color("d95c37aa"))


func _flower(center: Vector2, r: float, color: Color) -> void:
	for i in 5:
		_dot(center + Vector2.from_angle(i * TAU / 5 - PI/2) * r * 0.63, r * 0.46, color)
	_dot(center, r*0.42, Color("eca92b"))
	_dot(center + Vector2(-0.7,-0.7), r*0.29, Color("ffdf48"))


func _bush(center: Vector2, s: float) -> void:
	for k in 2:
		for j in 9:
			var p := center + Vector2(cos(j*2.4)*28, sin(j*2.4)*15) * s
			_dot(p, (14.7 - 2*k)*s, LEAF if k == 0 else Color("68923c"))
	for j in 7:
		var p := center + Vector2(cos(j*2.5)*26, sin(j*2.5)*16-4) * s
		for k in 4:
			var angle := k*PI/2 + j*0.8
			_oval(p + Vector2.from_angle(angle)*7*s, 8*s, 5*s,
					Color("bcd94d") if j%2 else Color("89bb3d"), angle)
		if j%3 == 1:
			_flower(p, 9*s, MILK)
	_flower(center + Vector2(2, -6)*s, 10*s, Color("ffd844"))


func _draw_disc(disc: Node2D, front: bool) -> void:
	_pen = disc
	var wood := HONEY if front else Color("aa633e")
	for i in SPOKES:
		var d := Vector2.from_angle(i * TAU / SPOKES)
		_beam(d*7, d*81, 13, wood)
	for ring in [[79, 25, INK], [79, 21, SEAM], [81, 17, wood], [88, 1.6, EDGE]]:
		disc.draw_arc(Vector2.ZERO, ring[0], 0, TAU, 96, ring[2], ring[1], true)
	for i in SPOKES:
		var d := Vector2.from_angle(i * TAU / SPOKES)
		_peg(d * 81, 4.6)
		disc.draw_arc(Vector2.ZERO, 77, d.angle()+0.09, d.angle()+0.37, 8, Color("9a52265c"), 1.3, true)
	_dot(Vector2.ZERO, 22, INK)
	_dot(Vector2.ZERO, 19.5, wood)
	_dot(Vector2.ZERO, 15, SEAM)
	_peg(Vector2.ZERO, 11.5)


func _draw_paddles(node: Node2D) -> void:
	_pen = node
	# 轴向厚度固定，板面沿轮子的半径转动。
	for i in SPOKES:
		var d := PROJECTION * Vector2.from_angle(i * TAU / SPOKES + _phase)
		var outer := d * 88
		var inner := d * 65
		if absf(d.cross(AXLE)) < 0.03:
			continue
		_shape([inner - AXLE, outer - AXLE, outer, inner], TIMBER if d.y < 0 else SEAM)
		_line(outer-AXLE, outer, INK, 7)
		_line(outer-AXLE, outer, HONEY, 4)
		_line(outer-AXLE-Vector2(0,1), outer-Vector2(0,1), EDGE, 1.2)


func _draw_flume(node: Node2D) -> void:
	_pen = node
	_poly([285,-12, 341,-16, 405,4, 407,25, 354,36, 286,14], SEAM)
	_poly([285,-12, 340,-15, 402,7, 352,17], Color("72d6ce"))
	_beam(Vector2(346,-15), Vector2(402,5), 11)
	_beam(Vector2(270,-13), Vector2(355,16), 18)
	_beam(Vector2(352,7), Vector2(352,26), 8, HONEY)
	_peg(Vector2(351,14), 2.8)
	_poly([357,14, 403,7, 407,16, 406,23, 401,28, 392,27, 388,34, 382,30,
		376,34, 371,32, 365,39, 359,29], FOAM, INK, 0)
	_poly([357,14, 402,7, 405,16, 402,21, 395,18, 390,26, 380,23, 376,28,
		367,23, 362,31], Color("7cdadc"), INK, 0)
	_line(Vector2(359,9), Vector2(389,5), FOAM, 2.1)


func _draw_water(node: Node2D) -> void:
	_pen = node
	_oval(Vector2(353, 192), 70, 10, Color("5bcaca"), -0.17)
	for i in 3:
		var ripple := Vector2(323 + i*30 + sin(_flow*TAU+i)*3, 200 - i*5)
		_line(ripple, ripple + Vector2(18, -3), FOAM, 1.4)
	for i in 15:
		var level := sin(_flow * TAU + i * 1.8)
		var p := Vector2(296 + i * 8, 197 - i * 1.32 + 1.8 * level)
		_dot(p, 5 + (4 if fast else 1.7) * (1 + level), FOAM)
	for i in (22 if fast else 6):
		var t := fposmod(_flow + i * 0.619, 1.0)
		var side := 1 if i % 2 else -1
		var dx := side * (34 + (22 if fast else 9) * t + 9 * sin(i * 3.3))
		var jump := (24 if fast else 7) + sin(i * 1.7) * 6
		var p := Vector2(350+dx, 188-dx*0.17 - 4*t*(1-t)*jump)
		_oval(p, 1.3 + (i%3)*0.6, 3.4, FOAM, side*(1.2 - t*2.4))
	for i in 6:
		var t := fposmod(_flow * 2.0 + i * 0.73, 1.0)
		var p := Vector2(365 + i * 7 + t * 4, 28-i*1.6+t*t*16)
		_dot(p, (1-t) * 2.2 + 0.6, FOAM)
