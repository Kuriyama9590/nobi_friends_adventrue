extends Node2D

## 布制练习偶。坐标原点在脚底，回弹时间由预演的帧号决定。
const Art = preload("res://actor/art.gd")
const LINE := Color("452924")
const CLOTH := [Color("ffcf78"), Color("ff916c"), Color("c7b7ed")]
const ROPE := Color("90533b")
var variant := 0
var doll := Node2D.new()


func _ready() -> void:
	add_child(doll)
	doll.draw.connect(_sew)


func sample(elapsed: float) -> void:
	var wobble := 0.0
	if elapsed > 0 and elapsed < 0.66:
		wobble = sin(21 * elapsed) * exp(-5.5 * elapsed)
	doll.rotation = 0.16 * wobble
	doll.scale = Vector2(1 + 0.18 * wobble,1 - 0.17 * wobble)


func _draw() -> void:
	draw_colored_polygon(Art._oval(0,0,77,15), Color("70533329"))
	draw_colored_polygon(Art._oval(0,0,57,11), Color("6d402827"))


func _fill(path: PackedVector2Array, color: Color, width := 4.3) -> void:
	if path[0].is_equal_approx(path[-1]):
		path.resize(path.size()-1)
	doll.draw_colored_polygon(path,color)
	if width > 0:
		path.append(path[0])
		doll.draw_polyline(path,LINE,width,true)


func _line(a: Vector2, b: Vector2, color: Color, w: float) -> void:
	doll.draw_line(a,b,color,w,true)
	doll.draw_circle(a,0.5*w,color)
	doll.draw_circle(b,0.5*w,color)


func _sew() -> void:
	var cloth: Color = CLOTH[variant]
	var edge := cloth.darkened(0.23)
	for side in [-1,1]:
		_fill(Art._oval(side*36,-12,21,12),ROPE)
		_fill(Art._oval(side*75,-49,16,21),edge)
	_fill(Art._curve([-80,-57, -86,-107,-62,-142,-7,-144, 44,-146,82,-117,81,-67,
		81,-18,52,-9,1,-9, -59,-9,-78,-21,-80,-57]),cloth)
	_fill(Art._curve([-75,-50,-64,-26,38,-19,56,-56,68,-79,66,-102,49,-123,
		67,-111,79,-95,78,-67,76,-20,48,-12,1,-12,-47,-12,-70,-18,-75,-50]),edge,0)
	# 贴布、露出的粗线和纽扣眼。
	_fill(Art._curve([-66,-74,-65,-97,-41,-100,-19,-93,1,-99,27,-97,29,-75,
		32,-52,12,-49,-16,-50,-47,-49,-68,-53,-66,-74]),Color("fff0cb"),0)
	for x in [-45,6]:
		_fill(Art._oval(x,-74,10,11),LINE,0)
		for d in [-1,1]:
			_line(Vector2(x-3,-74+3*d),Vector2(x+3,-74-3*d),Color("f6d3ae"),1.8)
	_line(Vector2(-28,-60),Vector2(-12,-60),ROPE,3.5)
	for x in [-24,-17]:
		_line(Vector2(x-1,-63),Vector2(x+1,-57),ROPE,2.3)
	for j in 7:
		var t := (j-3)*0.29
		var p := Vector2(10+46*cos(t),-73+58*sin(t))
		_line(p,p+Vector2(-7,3),ROPE,2.5)
	_line(Vector2(-47,-112),Vector2(-39,-117),Color("fff1be"),5)
	# 顶端的芽叶随练习偶的配色和编号变化。
	doll.draw_set_transform(Vector2(-3,-141),[-0.28,0.05,0.42][variant])
	_fill(Art._curve([0,0,-26,3,-34,-13,-35,-26,-14,-28,-3,-21,0,0]),Color("a6c762"),3.8)
	_fill(Art._curve([0,0,-5,-27,11,-39,40,-36,39,-12,24,3,0,0]),Color("76b678"),3.8)
	_line(Vector2(0,0),Vector2(20,-20),Color("41664a"),3)
	_line(Vector2(-1,0),Vector2(-19,-14),Color("567236"),3)
