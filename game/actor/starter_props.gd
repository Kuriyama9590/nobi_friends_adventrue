extends Node2D

## 前爪后、脸和围巾前的道具层。每个坐标系的原点都是动画传入的手心或物件中心。
const Art = preload("res://actor/art.gd")
const LINE := Color("39261e")
const LIGHT := Color("edbd80")
const WOOD := Color("ce9059")
const DARK := Color("a2613e")
const GRAIN := Color("b57847")
const BINDING := Color("84533b")
var items: Array[Dictionary] = []


func put(kind: String, point: Vector2, degrees := 0.0, size := 1.0, flip := false, aspect := 1.0) -> void:
	if size > 0.01:
		items.append({"kind":kind, "at":point, "angle":deg_to_rad(degrees),
			"size":Vector2((-size if flip else size) * aspect, size)})


func _draw() -> void:
	for p in items:
		draw_set_transform(p.at, p.angle, p.size)
		match p.kind:
			"long", "short": _wooden_toy(p.kind == "short")
			"shield": _shield()
			"buckler": _buckler()
			"bud": _sprout()
			"bag": _bag()
			"biscuit": _biscuit()
			"heart": _heart()


func _paint(coords: Array, color: Color, weight := 3.8) -> void:
	var path := Art._curve(coords)
	if path[0].is_equal_approx(path[-1]):
		path.resize(path.size() - 1)
	draw_colored_polygon(path, color)
	if weight > 0:
		path.append(path[0])
		draw_polyline(path, LINE, weight, true)


func _stroke(coords: Array, color := GRAIN, width := 2.4) -> void:
	var path := Art._curve(coords)
	draw_polyline(path, color, width, true)
	for point in [path[0],path[-1]]:
		draw_circle(point, width * 0.5, color, true, -1, true)


func _dot(x: float, y: float, radius: float, color: Color, rim := 0.0) -> void:
	var p := Vector2(x,y)
	draw_circle(p, radius, color, true, -1, true)
	if rim > 0:
		draw_arc(p, radius, 0, TAU, 64, LINE, rim, true)


func _wooden_toy(short: bool) -> void:
	_paint([-7,17, -8,7,-8,-16,-8,-22, -4,-27,5,-26,8,-22,
		9,-15,8,9,7,17, 5,23,-6,23,-7,17], DARK)
	if short:
		_paint([-11,-20, -12,-42,-16,-67,-5,-77, -2,-81,4,-81,7,-76,
			16,-64,12,-34,11,-20, 5,-16,-5,-16,-11,-20], WOOD)
		_paint([-8,-24, -9,-44,-13,-70,-2,-77, 1,-78,2,-78,4,-75,
			10,-64,4,-36,3,-24, 1,-22,-4,-22,-8,-24], LIGHT, 0)
		_stroke([-3,-60, -1,-52,-4,-45,-2,-39])
	else:
		_paint([-14,-20, -14,-43,-17,-93,-14,-103, -12,-109,-5,-119,0,-119,
			5,-119,14,-106,15,-101, 17,-83,14,-42,14,-20, 6,-17,-6,-17,-14,-20], WOOD)
		_paint([-11,-23, -12,-52,-14,-92,-12,-101, -11,-105,-4,-116,0,-116,
			3,-115,6,-109,8,-104, 8,-86,5,-50,5,-23, 0,-21,-7,-21,-11,-23], LIGHT, 0)
		_stroke([-5,-96, -6,-85,-3,-82,-5,-77])
		_stroke([0,-69, -5,-63,2,-54,-2,-43])
		_stroke([-9,-100, -9,-104,-5,-108,-3,-110], Color("ffe0a8"), 3)
	_paint([-23,-17, -26,-21,-25,-28,-20,-29, -10,-31,11,-31,21,-29,
		26,-28,26,-17,21,-16, 9,-14,-14,-13,-23,-17], DARK)
	_stroke([-18,-25, -10,-26,-3,-26,4,-26], LIGHT, 2.6)


func _buckler() -> void:
	_dot(0,0,33,DARK,3.9)
	_dot(0,0,25.5,LIGHT,2.7)
	for side in [-1,1]:
		_stroke([side*9,-23, side*10,-5,side*8,8,side*9,23],GRAIN,2.6)
		for y in [-21,21]:
			_dot(side*21,y,1.9,LIGHT)
	_stroke([-17,-8, -19,-3,-16,3,-17,7])
	_dot(0,0,9.5,WOOD,2.9)
	_stroke([-5,-3, -4,-5,-3,-5,-2,-5],Color("ffe0a8"),2.1)


func _shield() -> void:
	_paint([-54,-32, -53,-41,-30,-40,-17,-46, -8,-48,-5,-50,0,-50,
		5,-50,8,-48,17,-46, 30,-40,53,-41,54,-32,
		56,-10,50,18,34,34, 24,45,9,54,0,54,
		-9,54,-24,45,-34,34, -50,18,-56,-10,-54,-32], DARK, 4.3)
	_paint([-44,-30, -38,-33,-12,-35,0,-40, 12,-35,38,-33,44,-30,
		46,-10,39,13,27,26, 19,35,8,42,0,44,
		-8,42,-19,35,-27,26, -39,13,-46,-10,-44,-30], WOOD, 3)
	_paint([-14,-34, -7,-36,-3,-38,0,-38, 3,-38,7,-36,14,-34,
		13,-19,15,26,14,35, 10,39,4,42,0,42,
		-4,42,-10,39,-14,35, -15,26,-13,-19,-14,-34], LIGHT, 0)
	for side in [-1,1]:
		_stroke([side*14,-35, side*13,-24,side*16,12,side*14,36], BINDING, 2.8)
		_dot(side*43,-36,2.4,LIGHT)
		_dot(side*31,30,2.4,LIGHT)
	_stroke([-32,-19, -27,-13,-33,-8,-30,-3], DARK)
	_stroke([31,-8, 34,-1,27,7,31,13], DARK)
	_stroke([-6,-32, -2,-30,-6,-27,-5,-25])
	# 小船烙印。
	_paint([-23,5, -10,6,13,6,23,5, 13,23,-13,25,-23,5], BINDING, 0)
	_paint([-1,1, -1,-7,-1,-13,-1,-22, 4,-21,15,-10,18,1,
		11,1,5,1,-1,1], BINDING, 0)
	_paint([-5,1, -8,1,-12,1,-18,1, -16,-4,-10,-11,-5,-15,
		-5,-10,-5,-4,-5,1], BINDING, 0)


func _sprout() -> void:
	_paint([-5,32, -7,5,-7,-43,-12,-65, -13,-76,-27,-83,-25,-92,
		-21,-98,-12,-91,-7,-85, -4,-98,3,-113,12,-116,
		22,-117,22,-109,15,-101, 2,-86,4,-57,6,-38,
		8,-10,7,25,5,32, 3,38,-4,38,-5,32], WOOD)
	_stroke([-4,-78, 0,-94,4,-104,13,-110], LIGHT, 3.2)
	_stroke([-4,-61, -1,-49,-5,-43,-1,-33], DARK)
	_paint([11,-109, 9,-131,30,-135,44,-134, 46,-115,32,-103,11,-109], Color("8eb46b"), 3.4)
	_stroke([11,-109, 16,-112,23,-118,30,-122], Color("4a693e"), 2.7)
	_paint([-12,-90, -28,-82,-42,-96,-41,-111, -26,-114,-13,-108,-12,-90], Color("b6cb77"), 3.4)
	_stroke([-12,-90, -17,-93,-22,-99,-29,-102], Color("688045"), 2.7)


func _bag() -> void:
	_paint([-17,-28, -18,-53,18,-53,17,-28, 13,-22,7,-21,6,-28,
		7,-38,-7,-38,-6,-28, -10,-26,-13,-26,-17,-28], DARK, 3.2)
	_paint([-37,23, -42,6,-40,-18,-34,-28, -24,-36,26,-36,34,-27,
		40,-18,43,10,37,24, 31,36,-30,36,-37,23], Color("92b784"))
	_paint([-36,-25, -32,-38,29,-38,36,-26, 39,-21,39,-11,35,-6,
		25,4,-27,4,-35,-6, -39,-10,-38,-20,-36,-25], Color("c8d798"), 3.4)
	_paint([-8,-6, -8,-11,8,-11,8,-6, 9,-4,9,9,7,11,
		4,15,-5,15,-8,11, -9,7,-9,-3,-8,-6], LIGHT, 3.1)
	_dot(0,6,2.6,LINE)
	_stroke([-28,16, -20,21,16,21,29,16], Color("6a915d"), 2.6)


func _biscuit() -> void:
	_dot(0,0,21,Color("ffc86b"),3.3)
	draw_arc(Vector2.ZERO,17,0.16,2.95,22,Color("e49846"),3.0,true)
	for d in [Vector2(-12,1),Vector2(3,10),Vector2(11,0),Vector2(-5,-11),Vector2(6,-8)]:
		_dot(d.x,d.y,3.25,Color("8c492f"))


func _heart() -> void:
	_paint([0,-9, -13,-28,-36,-7,-19,9, -14,14,-6,19,0,22,
		12,16,29,4,23,-9, 18,-20,6,-18,0,-9], Color("ff9290"), 3.2)
	_stroke([-16,-4, -16,-7,-14,-9,-11,-9], Color("ffe8d2"), 3.1)
