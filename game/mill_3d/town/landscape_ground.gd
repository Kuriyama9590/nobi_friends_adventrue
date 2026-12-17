extends RefCounted

## 街区、路心和水道只参与布景选址。地形和水面由 valley.gd 生成。
const COURTS := [Rect2(16,59,45,23),Rect2(127,80,33,29),Rect2(5,28,35,20),Rect2(66.5,59,22,22),
	Rect2(127,5,42,14),Rect2(127,38,31,10),Rect2(2,86,10,22),Rect2(2,117,15,17),Rect2(127,117,27,17)]
var roads: Array
var streams: Array
var _occupied := {}


func setup(plan: RefCounted) -> void:
	roads = plan.get("roads").duplicate()
	for place in plan.get("places").values():
		if place.levels<1 or place.face=="西": continue
		var door: Vector2 = place.door
		var side := -1.0 if place.face=="北" else 1.0
		var end := door+Vector2(0,450*side)
		for road in plan.get("roads"):
			var v: PackedVector2Array = road.points
			for i in range(1,v.size()):
				var p := Geometry2D.get_closest_point_to_segment(door,v[i-1],v[i])
				if absf(p.x-door.x)<60 and (p.y-door.y)*side>=0 and p.distance_to(door)<end.distance_to(door):
					end = p
		if end.distance_to(door)<450:
			roads.append({"points":PackedVector2Array([door-Vector2(0,88*side),end]),"width":112.0})
	streams = plan.get("waters")
	for route in roads: _reserve(route,.555)
	for route in streams: _reserve(route,.5)


func _reserve(route: Dictionary,width_factor: float) -> void:
	var path: PackedVector2Array = route.points
	var reach := ceili(route.width*width_factor/48.0)
	for i in range(1,path.size()):
		var a := path[i-1]
		var p := path[i]
		var steps := maxi(1,ceili(a.distance_to(p)/46.0))
		for j in steps+1:
			var center := Vector2i(a.lerp(p,float(j)/steps)/48.0)
			for x in range(-reach,reach+1):
				for y in range(-reach,reach+1): _occupied[center+Vector2i(x,y)] = true


func cultivated(p: Vector2,pad: float) -> bool:
	for court in COURTS:
		if court.grow(pad/48.0).has_point(p/48.0): return true
	var cell := Vector2i(p/48.0)
	for i in range(-1,2):
		for j in range(-1,2):
			if _occupied.has(cell+Vector2i(i,j)): return true
	return false
