extends "res://old_boat/ink.gd"

## 试稿。脚底是原点，桌面、账本、圆手与手里的物件能分别排序。
const Props = preload("res://old_boat/props.gd")
const Table = preload("res://old_boat/table.gd")
const POSES := ["stand","write","take","show"]
const SKIN := Color("ffdfbd")
const HAIR := Color("754532")
const GOLD := Color("ffbe4f")
const KNIT := Color("419f99")
const BLUE := Color("36576a")
const CREAM := Color("fff7d4")
var desk := Table.new()
var book := Props.new("book")
var token := Props.new("token")
var note := Props.new("note")
var hand := Vector2.ZERO
var _other := Vector2.ZERO
var _pose := "stand"
var _t := 0.0
var _arms := Node2D.new()
var _grip := Node2D.new()
var pen_tip := Vector2.ZERO
var head_pose := Transform2D.IDENTITY
var portrait_only := false


func _ready() -> void:
	desk.position = Vector2(0,-45)
	book.position = Vector2(0,-46)
	book.scale = Vector2.ONE*0.79
	token.scale = Vector2.ONE*0.8
	note.scale = Vector2.ONE*0.84
	for part in [desk,book,_arms,token,note,_grip]:
		add_child(part)
		if portrait_only: part.hide()
	if portrait_only: return
	_arms.draw.connect(_draw_arms)
	_grip.draw.connect(_draw_grip)
	sample(_pose,_t)


func sample(pose: String, phase: float) -> void:
	_pose = pose if pose in POSES else "stand"
	_t = clampf(phase,0,1)
	var u := smoothstep(0.08,0.82,_t)
	var side := 1 if _pose == "show" else -1
	hand = Vector2(side*46,-62)
	_other = Vector2(-side*46,-62)
	match _pose:
		"write":
			pen_tip = Vector2(-39+22*_t,-34+sin(_t*TAU*3)*3)
			hand = pen_tip-Vector2(16,17)
			_other = Vector2(49,-48)
		"take":
			hand = Vector2(-70,-73).lerp(Vector2(-44,-74),u)
		"show":
			hand = Vector2(49,-60).lerp(Vector2(55,-89),u)
	var lean := _pose == "write"
	var angle := -0.055 if lean else 0.055 if _pose == "show" else -0.035
	var at := Vector2(-14+6*_t,-151) if lean else Vector2(0,-164)
	head_pose = Transform2D(angle,at+Vector2(0,1.3*sin(TAU*_t)))
	token.position = hand+Vector2(-7,-14)
	token.rotation = -0.13 + u*0.18
	note.position = hand+Vector2(31,-21)
	note.rotation = 0.18 - sin(u*PI)*0.32
	desk.visible = _pose == "write"
	book.visible = desk.visible
	token.visible = _pose == "take"
	note.visible = _pose == "show"
	if is_node_ready():
		queue_redraw()
		_arms.queue_redraw()
		_grip.queue_redraw()


func _draw() -> void:
	if portrait_only:
		_head()
		return
	for side in [-1,1]:
		draw_set_transform(Vector2.ZERO,0,Vector2(side,1))
		box(Rect2(4,-53,28,43),BLUE,9,4,INK)
		curve([4,-10, 4,-20,9,-23,19,-23, 29,-23,37,-18,37,-10,
			37,-3,31,-2,20,-2, 9,-2,4,-3,4,-10],Color("a6603e"),3.8)
		arc_line([21,-18,25,-18,28,-17,29,-15],Color("e6a465"),2.5)
	draw_set_transform(Vector2.ZERO)
	curve([-45,-52, -45,-93,-40,-118,-20,-121, 0,-124,24,-122,32,-114,
		48,-100,49,-60,45,-44, 42,-34,-45,-30,-45,-52],GOLD,4)
	curve([-42,-49, -25,-44,28,-44,44,-50, 44,-30,14,-31,0,-31,
		-31,-31,-43,-34,-42,-49],BLUE,3)
	for s in [-1,1]:
		var x: int = s*26
		line(Vector2(x,-102),Vector2(x,-46),INK,15)
		line(Vector2(x,-102),Vector2(x,-46),BLUE,9)
		oval(x,-59,5,5,Color("ffd781"),2)
	line(Vector2(-12,-55),Vector2(12,-55),Color("c4782a"),2)
	curve([11,-100, 26,-90,44,-92,52,-72, 24,-65,10,-82,11,-100],Color("e55739"),3)
	oval(0,-102,42,16,Color("ee6846"),3)
	draw_set_transform_matrix(head_pose)
	_head()


func _head() -> void:
	# 一顶织着小浪花的旧毛帽，侧边只留一枚麦穗色织标。
	oval(0,-8,78,67,HAIR,4)
	for s in [-1,1]:
		oval(s*71,22,13,14,SKIN,4)
		oval(s*72,23,6,6,Color("f6aa8b"))
	curve([-67,2, -70,-57,65,-62,68,1, 74,44,51,60,1,60,
		-54,60,-75,43,-67,2],SKIN,4)
	if _pose == "write":
		draw_set_transform_matrix(head_pose.translated_local(Vector2(0,10)))
	curve([-74,-30, -34,-66,42,-59,72,-28, 80,-11,72,5,66,12,
		56,10,49,-2,48,-16, 29,3,7,-3,3,-5, 11,-9,16,-15,15,-22,
		-4,-4,-20,-2,-32,-5, -24,-11,-22,-16,-23,-18,
		-32,-6,-45,-6,-53,-9, -54,-1,-61,9,-67,11, -75,6,-78,-16,-74,-30],HAIR,3.6)
	arc_line([-46,-18,-41,-16,-36,-19,-34,-22],Color("a56543"),3)
	arc_line([-14,-15,-8,-17,-4,-19,-1,-24],Color("a56543"),3)
	curve([-74,-35, -80,-83,-39,-92,-15,-94, 3,-95,16,-102,40,-94,
		72,-86,88,-55,77,-26, 29,-47,-28,-50,-74,-35],Color("2e787a"),4)
	arc_line([-60,-50,-46,-86,-14,-77,6,-86],Color("49a099"),6)
	arc_line([24,-93,45,-89,55,-74,55,-52],Color("245859"),2)
	oval(47,-91,16,13,GOLD,3.8)
	oval(42,-96,6,3,CREAM)
	curve([-80,-28,-81,-54,-56,-59,-17,-61, 33,-64,72,-54,79,-43,
		85,-31,79,-17,73,-18, 33,-38,-33,-36,-73,-17, -79,-15,-80,-21,-80,-28],KNIT,4)
	arc_line([-70,-41,-37,-62,39,-57,69,-40],Color("79caba"),3.8)
	for i in range(-5,6):
		var x := i*12
		var y := -43+0.003*x*x
		line(Vector2(x-4,y-3),Vector2(x,y+2),CREAM,2.3)
		line(Vector2(x,y+2),Vector2(x+4,y-3),CREAM,2.3)
	box(Rect2(-61,-43,16,17),GOLD,3,2,INK)
	line(Vector2(-54,-32),Vector2(-51,-38),Color("ab5e38"),2.3)
	draw_set_transform_matrix(head_pose)
	_face()


func _face() -> void:
	var writing := _pose == "write"
	var proud := _pose == "show" and _t > 0.45
	for s in [-1,1]:
		var x := float(s)*28
		var y := 28.0 if writing else 18.0
		arc_line([x-6,y-14,x-4,y-18,x+4,y-18,x+7,y-15],HAIR,2.8)
		if proud:
			arc_line([x-7,y+2,x-3,y-7,x+4,y-7,x+7,y+2],INK,4)
		elif writing:
			var iris := gaze(Vector2(x,y))
			oval(x,y,8.3,9.2,Color("fffaf0"))
			oval(iris.x,iris.y,5.8,6.4,INK)
			oval(iris.x-1.5,iris.y-2.4,1.8,1.8,Color.WHITE)
		else:
			x -= 3 if _pose == "take" else 0
			oval(x,y,5.5,7,INK)
			oval(x-1.4,y-2.5,1.8,2,Color.WHITE)
		oval(s*45,36 if writing else 32,14,7,Color("ffab94"))
		for k in 3:
			oval(s*(37+6*k),(34 if writing else 30)+2*(k%2),1.3,1.3,Color("ba6045"))
	if proud:
		curve([-10,30, -2,32,3,32,10,30, 8,48,-6,49,-10,30],Color("ca5c53"),3.4)
	elif writing:
		arc_line([-6,43,-3,46,2,46,5,43],INK,3.0)
	else:
		arc_line([-8,32,-4,39,6,39,9,32],INK,3.3)


func gaze(center: Vector2) -> Vector2:
	var local_tip := head_pose.affine_inverse()*pen_tip
	return center+center.direction_to(local_tip)*3.5


func _draw_arms() -> void:
	if _pose == "write":
		_arms.draw_colored_polygon(Art._oval(_other.x,_other.y+10,16,7),Color("95583d52"))
		_arms.draw_colored_polygon(Art._oval(hand.x,hand.y+10,16,7),Color("95583d52"))
	_paw(_arms,_other)
	if _pose == "stand":
		_paw(_arms,hand)
	if _pose == "write":
		var butt := hand+Vector2(-24,-26)
		_arms.draw_line(butt,pen_tip-Vector2(4,5),INK,9,true)
		_arms.draw_line(butt,pen_tip-Vector2(4,5),Color("de6942"),5,true)
		_arms.draw_line(butt+Vector2(3,4),butt+Vector2(6,8),CREAM,5,true)
		_arms.draw_line(pen_tip-Vector2(5,6),pen_tip,INK,3.2,true)


func _draw_grip() -> void:
	if _pose == "stand":
		return
	_paw(_grip,hand)


# 和伙伴用同一种轮廓。掌心是动作挂点，笔杆和纸边压在手后。
func _paw(layer: Node2D,at: Vector2) -> void:
	var rest := _pose == "stand" or (at == _other and _pose != "write")
	var shape_points := Art._oval(at.x,at.y,12 if rest else 15,16 if rest else 14)
	layer.draw_colored_polygon(shape_points,SKIN)
	shape_points.append(shape_points[0])
	layer.draw_polyline(shape_points,INK,3.8,true)
