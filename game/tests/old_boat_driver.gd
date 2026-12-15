extends RefCounted

## 只在回归测试里模拟连续方向输入，不改角色位置。剧情和地图均不引用此脚本。
const Party = preload("res://old_boat/party.gd")
const Paths = Party.Paths
const SCALE := 16
const MARGIN := SCALE*0.5
enum Area { SHORE, DECK, ROOM }
var delta := 0.0
var _party: Party
var _paths: Paths
var _grids: Dictionary[int,AStarGrid2D] = {}
var _grid: AStarGrid2D
var _corners := PackedVector2Array()
var _area := Area.SHORE


func _init(party: Party) -> void:
	_party = party
	_paths = party.paths


func _current_area() -> Area:
	if _party.indoor: return Area.ROOM
	return Area.DECK if _party.aboard else Area.SHORE


func begin(goal: Vector2) -> bool:
	_area = _current_area()
	_corners = route(_party.leader.position,goal)
	return not _corners.is_empty()


# 到拐点时只按住方向键一小段时间，保证下一步能从桥头或桌角转弯。
func heading(running: bool) -> Vector2:
	# 场景切换只由交互触发。旧地图的剩余方向不能带到新场景。
	if _current_area() != _area: _corners.clear()
	var foot := _party.leader.position
	while not _corners.is_empty() and foot.distance_to(_corners[0]) < 1.5:
		_corners.remove_at(0)
	if _corners.is_empty(): return Vector2.ZERO
	delta = minf(1.0/30,foot.distance_to(_corners[0])/_party.travel_speed(running))
	return foot.direction_to(_corners[0])


# 桥头和河岸预留半格。甲板和舱内仍按实际脚底宽度通行。
func _safe(p: Vector2) -> bool:
	if not _paths.allows(p): return false
	if p.x < 0 or _party.aboard: return true
	if Paths.NORTH.grow(-MARGIN).has_point(p) or Paths.SOUTH.grow(-MARGIN).has_point(p):
		return true
	return p.x <= Paths.Bank.bank_x(p.y)-28-MARGIN or p.x >= Paths.Bank.east_x(p.y)+28+MARGIN


func _clear(a: Vector2,b: Vector2) -> bool:
	var count := ceili(a.distance_to(b)/6)
	for i in count:
		if not _safe(a.lerp(b,(i+1.0)/count)): return false
	return true


# 甲板在河岸图中是水域，不能共用一份可行走网格。
func _select_grid(area: Area) -> void:
	if _grids.has(area):
		_grid = _grids[area]
		return
	var bounds := Rect2(Paths.ORIGIN,Paths.SIZE)
	if area == Area.DECK:
		bounds = Rect2(Paths.BOAT-Vector2(320,160),Vector2(640,320))
	elif area == Area.ROOM:
		bounds = Rect2(Paths.ROOM,Paths.CABIN_SIZE)
	_grid = AStarGrid2D.new()
	_grids[area] = _grid
	_grid.region = Rect2i(Vector2i((bounds.position/SCALE).floor()),Vector2i((bounds.size/SCALE).ceil()))
	_grid.cell_size = Vector2.ONE*SCALE
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for y in range(_grid.region.position.y,_grid.region.end.y):
		for x in range(_grid.region.position.x,_grid.region.end.x):
			var id := Vector2i(x,y)
			if not _safe(Vector2(id)*SCALE):
				_grid.set_point_solid(id)


func _nearest(point: Vector2) -> Vector2i:
	var id := Vector2i((point/SCALE).round())
	var best := Vector2i(-1,-1)
	var score := INF
	for j in range(-2,3):
		for i in range(-2,3):
			var q := id+Vector2i(i,j)
			if _grid.is_in_boundsv(q) and not _grid.is_point_solid(q):
				var d := point.distance_squared_to(Vector2(q)*SCALE)
				if d < score and _paths.clear_line(point,Vector2(q)*SCALE):
					score = d
					best = q
	return best


func route(from: Vector2,to: Vector2) -> PackedVector2Array:
	if _party.indoor != (from.x >= Paths.ROOM.x) or _party.indoor != (to.x >= Paths.ROOM.x):
		return PackedVector2Array()
	if not _paths.allows(from) or not _paths.allows(to): return PackedVector2Array()
	_select_grid(_current_area())
	var start := _nearest(from)
	var end := _nearest(to)
	if start.y < 0 or end.y < 0: return PackedVector2Array()
	var points := _grid.get_point_path(start,end)
	if points.is_empty(): return points
	points.append(to)
	var corners := PackedVector2Array()
	var previous := from
	var i := 0
	while i < points.size():
		var far := i
		while far+1 < points.size() and _clear(previous,points[far+1]):
			far += 1
		corners.append(points[far])
		previous = points[far]
		i = far+1
	return corners
