extends Node2D
## 木架脚底是排序原点。外部命中时调用 interact()，靶面和星光独立于输入。

const CENTER := Vector2(-5, -89)
const INK := Color("633721")
const BARK := Color("945331")
const WOOD := Color("dc9453")
const HONEY := Color("f1ae65")
const EDGE := Color("ffdb92")
const CREAM := Color("fff5d8")
const RED := Color("f66548")
const DURATION := 0.82

var _face := Node2D.new()
var _sparks := Node2D.new()
var _bursts: Array[float] = []
var _direction := 1.0


func _ready() -> void:
	_face.name = "Board"
	_face.position = CENTER
	_face.draw.connect(_draw_face)
	add_child(_face)
	_sparks.name = "Stars"
	_sparks.draw.connect(_draw_sparks)
	add_child(_sparks)
	set_process(not _bursts.is_empty())


func interact() -> void:
	_direction *= -1
	# 连续触发时，保留前两次的尾星。
	if _bursts.size() == 3:
		_bursts.pop_front()
	_bursts.append(0.0)
	set_process(true)


func _process(delta: float) -> void:
	for i in _bursts.size():
		_bursts[i] += delta
	while not _bursts.is_empty() and _bursts[0] >= DURATION:
		_bursts.pop_front()
	_sparks.queue_redraw()
	if _bursts.is_empty():
		_face.transform = Transform2D(0, CENTER)
		set_process(false)
		return
	var t := _bursts[-1]
	var rebound := sin(29.0*t) * exp(-5.7*t)
	_face.position = CENTER + Vector2(10.0 * _direction, 7.0) * rebound
	_face.rotation = 0.24 * _direction * rebound
	_face.scale = Vector2(1 + 0.12*rebound, 1 - 0.19*rebound)


func _draw() -> void:
	draw_set_transform(Vector2(3, -7), 0.07, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, 62, Color("58622c4f"), true, -1, true)
	draw_circle(Vector2.ZERO, 49, Color("59612844"), true, -1, true)
	_leg(Vector2(8, -18), Vector2(18, -154), 17, BARK)
	_leg(Vector2(-47, -7), Vector2(-3, -88), 17, WOOD)
	_leg(Vector2(44, -1), Vector2(13, -95), 18, WOOD)
	draw_set_transform(Vector2.ZERO)
	for base: Vector2 in [Vector2(-59, -5), Vector2(36, 1)]:
		for i in 3:
			var bend := Vector2(6*(i-1), -6 - 5*(i%2))
			draw_polyline([base, base + bend*Vector2(0.35, 0.78), base+bend],
					Color("84a939"), 1.8, true)


func _leg(foot: Vector2, top: Vector2, w: float, color: Color) -> void:
	var h := foot.distance_to(top)
	var r := w * 0.5
	draw_set_transform(foot, (top-foot).angle()+PI*0.5)
	var rail := PackedVector2Array([Vector2(-r,-2), Vector2(-r,-h+2), Vector2(-r+3,-h),
		Vector2(r-3,-h), Vector2(r,-h+2), Vector2(r,0), Vector2(r-5,2), Vector2(-r,0)])
	draw_colored_polygon(rail, color)
	draw_colored_polygon([Vector2(r-5,-h+2), Vector2(r,-h+2), Vector2(r,0), Vector2(r-5,1)], BARK)
	draw_line(Vector2(-r+2,-h+3), Vector2(-r+2,-2), EDGE, 1.8, true)
	draw_line(Vector2(r-5,-h+2), Vector2(r-5,1), INK, 1.2, true)
	draw_line(Vector2(-r+1,-h+1), Vector2(r-2,-h+2), HONEY, 2.0, true)
	draw_polyline([Vector2(-3,-4), Vector2(-2,-12), Vector2(-3,-19), Vector2(-3,-32)], BARK, 1, true)
	draw_arc(Vector2(0,-16), 2, 0, TAU, 10, BARK, 1.2, true)
	rail.append(rail[0])
	draw_polyline(rail, INK, 2.2, true)


func _draw_face() -> void:
	# 正面白漆、侧面的分块木料与外圈铆钉共用同一斜视投影。
	var depth := Vector2(10, -3)
	_face.draw_set_transform_matrix(Transform2D(Vector2(0.90, 0.095), Vector2(-0.11, 1), Vector2.ZERO))
	_face.draw_circle(depth, 56, INK, true, -1, true)
	_face.draw_circle(depth, 53.8, BARK, true, -1, true)
	_face.draw_arc(depth, 52, -2.2, -0.15, 32, WOOD, 3.2, true)
	for i in 6:
		var p := Vector2.from_angle(-1.41 + i * 0.52) * 54
		_face.draw_line(p, p + depth, INK, 1.35, true)
	for band in [[56, INK], [53.8, WOOD], [51.7, HONEY], [46.5, BARK], [45, CREAM],
			[35.0, RED], [24.6, CREAM], [13.5, RED]]:
		_face.draw_circle(Vector2.ZERO, band[0], band[1], true, -1, true)
	_face.draw_arc(Vector2.ZERO, 52, 3.24, 5.38, 38, EDGE, 2.8, true)
	_face.draw_arc(Vector2.ZERO, 47.7, 0.02, 2.42, 38, Color("ffcc7b"), 2, true)
	for i in 8:
		var angle := PI * (i + 0.35) / 4.0
		var d := Vector2.from_angle(angle)
		_face.draw_line(d*46, d*54, BARK, 1, true)
		_face.draw_arc(Vector2.ZERO, 50, angle+0.11, angle+0.53, 12, Color("ac5e3686"), 0.9, true)
		if i%2 == 0:
			var p := d.rotated(0.4)*50
			_face.draw_circle(p, 2.45, INK, true, -1, true)
			_face.draw_circle(p, 1.6, HONEY, true, -1, true)
			_face.draw_circle(p-Vector2(0.6,0.6), 0.85, CREAM, true, -1, true)
	for r in [13, 34.5]:
		_face.draw_arc(Vector2.ZERO, r-1, 3.5, 4.53, 18, Color("ffb885"), 1.7, true)
		_face.draw_arc(Vector2.ZERO, r, 0.3, 2.6, 24, Color("d6493280"), 1.4, true)
	# 淡淡的竖木纹透过彩漆。
	for x in [-32, -12, 9, 29]:
		var h := sqrt(44*44 - int(x)*int(x))
		_face.draw_line(Vector2(x,-h), Vector2(x,h), Color("ab543620"), 1, true)
		_face.draw_line(Vector2(x+1,-h), Vector2(x+1,h), Color("ffffff40"), 1, true)


func _draw_sparks() -> void:
	for i in _bursts.size():
		var t := _bursts[i] / DURATION
		var side := _direction if (_bursts.size()-i)%2 == 1 else -_direction
		var fade := smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.48, 1.0, t))
		if fade < 0.02:
			continue
		for k in 3:
			var v := Vector2((k-1) * side * (0.95 + k * 0.06), -1.0)
			var p := CENTER + v.normalized() * 40 + v * (76*t) + Vector2(side*8*t, 148*t*(t-0.97))
			_star(p, (13.0 if k == 1 else 10.0)*fade, side*(t*4+k-2))
		for k in 6:
			var d := Vector2.from_angle((k-2.5) * 0.58 - PI*0.5)
			var p := CENTER + d*(53+46*t) + Vector2(0, -35*t*(1-t))
			var r := (5.3 + 2.7*sin(k + 12*t)) * fade
			_sparks.draw_set_transform(p)
			_sparks.draw_colored_polygon([Vector2(0,-r), Vector2(0.2*r,-0.2*r), Vector2(0.7*r,0),
				Vector2(0.2*r,0.2*r), Vector2(0,r), Vector2(-0.2*r,0.2*r), Vector2(-0.7*r,0),
				Vector2(-0.2*r,-0.2*r)], Color("fffef2"))


func _star(p: Vector2, radius: float, angle: float) -> void:
	_sparks.draw_set_transform(p, angle)
	var points := PackedVector2Array()
	for i in 10:
		var r := radius if i%2 == 0 else radius*0.56
		points.append(Vector2.from_angle(PI*i/5-PI/2) * r)
	# 切两遍角，得到表情包里柔软的圆角星。
	for pass_index in 2:
		var rounded := PackedVector2Array()
		for i in points.size():
			var next := points[(i+1)%points.size()]
			rounded.append(points[i].lerp(next, 0.16))
			rounded.append(points[i].lerp(next, 0.84))
		points = rounded
	_sparks.draw_colored_polygon(points, Color("ffdf38"))
	points.append(points[0])
	_sparks.draw_polyline(points, Color("ad5a22"), minf(1.65, radius*0.2), true)
	_sparks.draw_circle(Vector2(-0.21,-0.19)*radius, radius*0.155, CREAM, true, -1, true)
