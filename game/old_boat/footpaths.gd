extends RefCounted

## 统一用脚底判定。按键分段滑动和鼠标路径都检查同一个水边、跳板和障碍集合。
const Bank = preload("res://old_boat/riverbank.gd")
const ORIGIN := Bank.ORIGIN
const SIZE := Bank.SIZE
const NORTH := Rect2(1590,415,1240,230)
const SOUTH := Rect2(1590,2240,1240,200)
const BOAT := Vector2(2130,1030)
const PLANK := Rect2(1610,1031,292,72)
const TABLE := Rect2(1928,842,271,176)
const ROOM := Vector2(6144,0)
const CABIN_SIZE := Vector2(1600,1040)
const FLOOR := Rect2(220,435,1158,403)
const DESK := Rect2(775,370,322,148)
const SCALE := 16
# 按区块取出附近的树根和摊位。地图增大后，五人的每一步仍只检查脚下这一块。
const BLOCK := 256.0
var _blocks := {}
var _obstacles: Array[Rect2] = []
var _grid := AStarGrid2D.new()


func block(r: Rect2) -> void:
	_obstacles.append(r)
	for y in range(floori(r.position.y/BLOCK),floori(r.end.y/BLOCK)+1):
		for x in range(floori(r.position.x/BLOCK),floori(r.end.x/BLOCK)+1):
			_blocks.get_or_add(Vector2i(x,y),[]).append(r)


func allows(p: Vector2) -> bool:
	if p.x >= ROOM.x:
		var q := p-ROOM
		return FLOOR.has_point(q) and not DESK.has_point(q) and not Rect2(220,435,116,85).has_point(q)
	if not _terrain(p): return false
	for r in _blocks.get(Vector2i((p/BLOCK).floor()),[]):
		if r.has_point(p): return false
	return true


func _terrain(p: Vector2) -> bool:
	if p.y < 83 or p.x < ORIGIN.x+51 or p.x > Bank.END.x-51 or p.y > SIZE.y-53:
		return false
	if p.x < 0: return ((p-Bank.LAKE)/(Bank.RADII+Vector2(22,16))).length_squared() >= 1
	if NORTH.has_point(p) or SOUTH.has_point(p) or PLANK.has_point(p):
		return true
	if p.x >= 1870 and p.x < 2530:
		var local := p-BOAT
		return (Rect2(-244,-44,424,126).has_point(local) or Rect2(176,-6,56,46).has_point(local)) and not TABLE.has_point(p)
	return p.x <= Bank.bank_x(p.y)-28.0 or p.x >= Bank.east_x(p.y)+28.0


func slide(from: Vector2,delta: Vector2) -> Vector2:
	var point := from
	var count := maxi(1,ceili(delta.length()/5))
	var offset := delta/count
	for i in count:
		if allows(point+offset):
			point += offset
		elif allows(point+Vector2(offset.x,0)):
			point.x += offset.x
		elif allows(point+Vector2(0,offset.y)):
			point.y += offset.y
	return point


func clear_line(a: Vector2,b: Vector2) -> bool:
	var n := ceili(a.distance_to(b)/6)
	for i in n:
		if not allows(a.lerp(b,(i+1.0)/n)):
			return false
	return true


func _build() -> void:
	_grid.region = Rect2i(Vector2i(ORIGIN/SCALE),Vector2i((Vector2(ROOM.x+CABIN_SIZE.x,SIZE.y)-ORIGIN)/SCALE))
	_grid.cell_size = Vector2.ONE*SCALE
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for y in _grid.region.size.y:
		for x in range(_grid.region.position.x,_grid.region.end.x):
			var id := Vector2i(x,y)
			var p := Vector2(id)*SCALE
			if not (allows(p) if p.x >= ROOM.x else _terrain(p)):
				_grid.set_point_solid(id)
	# 树根和摊位逐块填充，避免对每个网格点遍历全地图景物。
	for r in _obstacles:
		var start := Vector2i((r.position/SCALE).ceil())
		var end := Vector2i((r.end/SCALE).ceil())
		var area := Rect2i(start,end-start).intersection(_grid.region)
		if area.has_area(): _grid.fill_solid_region(area)


func _nearest(point: Vector2,limit: int) -> Vector2i:
	var id := Vector2i((point/SCALE).round())
	var best := Vector2i(-1,-1)
	var score := INF
	for j in range(-limit,limit+1):
		for i in range(-limit,limit+1):
			var q := id+Vector2i(i,j)
			if _grid.is_in_boundsv(q) and not _grid.is_point_solid(q):
				var d := point.distance_squared_to(Vector2(q)*SCALE)
				if d < score and (limit > 2 or clear_line(point,Vector2(q)*SCALE)):
					score = d
					best = q
	return best


func route(from: Vector2,to: Vector2) -> PackedVector2Array:
	if (from.x >= ROOM.x) != (to.x >= ROOM.x):
		return PackedVector2Array()
	if _grid.region.size.x == 0:
		_build()
	var start := _nearest(from,2)
	var end := _nearest(to,7)
	if start.y < 0 or end.y < 0:
		return PackedVector2Array()
	var points := _grid.get_point_path(start,end)
	if points.is_empty():
		return points
	if allows(to) and clear_line(points[-1],to):
		points.append(to)
	var corners := PackedVector2Array()
	var previous := from
	var i := 0
	while i < points.size():
		var far := i
		while far+1 < points.size() and clear_line(previous,points[far+1]):
			far += 1
		corners.append(points[far])
		previous = points[far]
		i = far+1
	return corners
