extends Node2D

## 世界坐标以脚底为原点。完整场地 1280 × 760，放大时镜头跟随选中的伙伴。
const Actor = preload("res://actor/actor.gd")
const Friend = preload("res://actor/actor.tscn")
const Meadow = preload("res://world/meadow.gd")
const Fence = preload("res://world/fence.gd")
const Mill = preload("res://world/mill.gd")
const Target = preload("res://world/target.gd")
const RATIO: Array[float] = [1.0, 1.0, 1.0, 0.75, 0.58]
const START := [Vector2(300,455), Vector2(510,460), Vector2(718,455),
	Vector2(903,453), Vector2(1058,462)]
const MILL_STOP := Vector2(380,287)
const TARGET_STOP := Vector2(1023,360)
const TARGET_LOCATION := Vector2(1126,320)
const MIN_FOOT := Vector2(107, 264)
const MAX_FOOT := Vector2(1173, 657)
const SIZE := Vector2(1280,760)
const BASE_SCALE := 0.94
var actors: Array[Node2D] = []
var selected := 0
var mill := Mill.new()
var target := Target.new()
var marker := Node2D.new()
var destination := Vector2.INF
var _objects: Array[Node2D] = []


func _ready() -> void:
	add_child(Meadow.new())
	add_child(Fence.new())
	mill.position = -Mill.ORIGIN
	target.position = TARGET_LOCATION
	add_child(mill)
	add_child(target)
	_objects.append(target)
	add_child(marker)
	marker.z_index = 2
	marker.draw.connect(_draw_marker)
	for i in Actor.HEROES.size():
		var friend := Friend.instantiate()
		friend.name = Actor.HEROES[i]
		add_child(friend)
		friend.set_hero(friend.name)
		actors.append(friend)
		_objects.append(friend)
	reset()


func reset() -> void:
	selected = 0
	destination = Vector2.INF
	for i in actors.size():
		actors[i].position = START[i]
		actors[i].scale = Vector2.ONE * BASE_SCALE * RATIO[i]
	if mill.fast:
		mill.interact()
	sort_feet()


func sort_feet() -> void:
	# 一整只占用连续的层，避免前排的脚被后排的脸盖住。
	_objects.sort_custom(func(a: Node2D,b: Node2D): return a.position.y < b.position.y)
	for index in _objects.size():
		_objects[index].z_index = 12 * (index + 1)
	marker.queue_redraw()


func frame_in(window: Vector2, zoom: float) -> void:
	var k := maxf(window.x / SIZE.x, window.y / SIZE.y) * zoom
	scale = Vector2.ONE * k
	var focus := actors[selected].position - Vector2(0, 104 * RATIO[selected])
	position = (window * 0.5 - focus * k).clamp(window - SIZE * k, Vector2.ZERO)


func pick(at: Vector2) -> int:
	for i in range(_objects.size() - 1, -1, -1):
		var item := _objects[i]
		if item == target:
			if (at - item.position - Target.CENTER).length() <= 65:
				return -1
			continue
		var idx := actors.find(item)
		var center := item.position - Vector2(0,98) * BASE_SCALE * RATIO[idx]
		var local := (at - center) / (BASE_SCALE * RATIO[idx])
		if Rect2(-84,-99,168,112).has_point(local) or Rect2(-61,13,122,86).has_point(local):
			return idx
	return -1


func object_at(at: Vector2) -> String:
	if at.distance_to(mill.position + Mill.FRONT) < 91.0:
		return "mill"
	if at.distance_to(target.position + Target.CENTER) < 64.0 or Rect2(
			target.position - Vector2(46,91), Vector2(92,100)).has_point(at):
		return "target"
	return ""


func closest() -> String:
	var p := actors[selected].position
	return "mill" if p.distance_squared_to(MILL_STOP) < p.distance_squared_to(TARGET_STOP) else "target"


func route(point: Vector2, object: String) -> void:
	destination = point.clamp(MIN_FOOT, MAX_FOOT)
	if object == "mill":
		destination = MILL_STOP
	elif object == "target":
		destination = TARGET_STOP
	marker.queue_redraw()


func move_by(displacement: Vector2) -> void:
	var actor := actors[selected]
	actor.position = (actor.position + displacement).clamp(MIN_FOOT, MAX_FOOT)
	sort_feet()


func _draw_marker() -> void:
	var actor := actors[selected]
	marker.draw_set_transform(actor.position, 0, Vector2(1, 0.24))
	var size := 96.0 * RATIO[selected]
	marker.draw_circle(Vector2.ZERO, size + 6, Color("44772752"))
	marker.draw_circle(Vector2.ZERO, size, Color("fffbde"), false, 7.0, true)
	marker.draw_circle(Vector2.ZERO, size - 6, Color("318c78"), false, 5.0, true)
	if destination != Vector2.INF:
		marker.draw_set_transform(destination, 0, Vector2(1,0.5))
		marker.draw_circle(Vector2.ZERO, 23, Color("347a66aa"))
		marker.draw_circle(Vector2.ZERO, 18, Color.WHITE, false, 4, true)
		marker.draw_circle(Vector2.ZERO, 6, Color("ffe982"))
