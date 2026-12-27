extends RefCounted
## 雪街室外寻路。只通过传入对象的 allows(p) 读取通行规则，网格在首次需要时建立并复用。

const GRID_STEP := 0.3
const GRID_MIN := Vector2(-78.0, -72.0)
const GRID_MAX := Vector2(97.0, 60.6)
const CLEAR_STEP := 0.1
const CLEAR_MIN_STEP := 0.0002
const SAME_EPS := 0.0001

var _nav
var _astar: AStarGrid2D
var _free := PackedByteArray()
var _width := 0
var _height := 0

func _init(nav) -> void:
	_nav = nav

## 检查线段上每一点都允许通行，包含两个端点。
func clear_line(a: Vector2, b: Vector2) -> bool:
	return segment_clear(_nav, a, b)

static func segment_clear(nav, a: Vector2, b: Vector2) -> bool:
	if nav == null or not a.is_finite() or not b.is_finite():
		return false
	if not nav.allows(a) or not nav.allows(b):
		return false
	var delta := b - a
	var length := delta.length()
	if length <= SAME_EPS:
		return true
	var count := int(ceil(length / CLEAR_STEP))
	var inv := 1.0 / float(count)
	var previous := a
	for i in range(1, count + 1):
		var next := a + delta * (float(i) * inv)
		if i < count and not nav.allows(next):
			return false
		if not _interval_clear(nav, previous, next):
			return false
		previous = next
	return true

## 细分靠近边界的区间，避免粗采样从墙角或斑马线角点的微小缺口跨过去。
static func _interval_clear(nav, a: Vector2, b: Vector2) -> bool:
	var delta := b - a
	var length := delta.length()
	var diagonal := delta.x != 0.0 and delta.y != 0.0
	if length <= CLEAR_MIN_STEP:
		# 最后一小段仍可能跨过车筐尖角。保守收在可走一侧，避免整条路径
		# 恰好漏采这一段，走到拐角时单帧的采样却落在陈设里面。
		return not diagonal or (nav.allows(Vector2(a.x,b.y)) and nav.allows(Vector2(b.x,a.y)))
	var middle := (a + b) * 0.5
	if not nav.allows(middle):
		return false
	# 斜线擦过矩形墙角时，两侧垂线可能恰好都落在墙外。额外试探包围框的
	# 另两个角，只有靠近障碍才细分，避免路点全程可走而某一帧切过车筐。
	var perpendicular := Vector2(-delta.y, delta.x)
	if not nav.allows(middle + perpendicular) or not nav.allows(middle - perpendicular) or (
			diagonal and (not nav.allows(Vector2(a.x,b.y)) or not nav.allows(Vector2(b.x,a.y)))):
		return _interval_clear(nav, a, middle) and _interval_clear(nav, middle, b)
	return true

## 返回不含起点、包含终点的折线；起点或终点非法、二者不连通时返回空。
func solve(start: Vector2, goal: Vector2) -> PackedVector2Array:
	var empty := PackedVector2Array()
	if _nav == null or not start.is_finite() or not goal.is_finite():
		return empty
	if not _nav.allows(start) or not _nav.allows(goal):
		return empty
	if start == goal:
		var same := PackedVector2Array()
		same.append(goal)
		return same
	if clear_line(start, goal):
		var straight := PackedVector2Array()
		straight.append(goal)
		return straight
	_ensure_grid()
	var from_id := _attach(start)
	if from_id.x < 0:
		return empty
	var to_id := _attach(goal)
	if to_id.x < 0:
		return empty
	var ids := _astar.get_id_path(from_id, to_id)
	if ids.is_empty():
		return empty
	var raw := PackedVector2Array()
	raw.append(start)
	for id in ids:
		raw.append(_center(id))
	if raw[raw.size() - 1].distance_squared_to(goal) <= 1e-12:
		raw[raw.size() - 1] = goal
	else:
		raw.append(goal)
	var polyline := _simplify(raw)
	if polyline.size() < 2 or polyline[0].distance_squared_to(start) > 1e-12 \
			or polyline[polyline.size() - 1].distance_squared_to(goal) > 1e-12:
		return empty
	var result := PackedVector2Array()
	for i in range(1, polyline.size()):
		result.append(polyline[i])
	return result

func _ensure_grid() -> void:
	if _astar != null:
		return
	_width = int(ceil((GRID_MAX.x - GRID_MIN.x) / GRID_STEP))
	_height = int(ceil((GRID_MAX.y - GRID_MIN.y) / GRID_STEP))
	_free.resize(_width * _height)
	var x0 := GRID_MIN.x + GRID_STEP * 0.5
	var z0 := GRID_MIN.y + GRID_STEP * 0.5
	var idx := 0
	for j in range(_height):
		var z := z0 + float(j) * GRID_STEP
		for i in range(_width):
			_free[idx] = 1 if _nav.allows(Vector2(x0 + float(i) * GRID_STEP, z)) else 0
			idx += 1
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, _width, _height)
	grid.cell_size = Vector2(GRID_STEP, GRID_STEP)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	grid.fill_solid_region(Rect2i(0, 0, _width, _height), true)
	idx = 0
	for j in range(_height):
		for i in range(_width):
			if _free[idx] != 0:
				grid.set_point_solid(Vector2i(i, j), false)
			idx += 1
	_astar = grid

func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(
		int(floor((p.x - GRID_MIN.x) / GRID_STEP)),
		int(floor((p.y - GRID_MIN.y) / GRID_STEP))
	)

func _center(id: Vector2i) -> Vector2:
	return Vector2(
		GRID_MIN.x + (float(id.x) + 0.5) * GRID_STEP,
		GRID_MIN.y + (float(id.y) + 0.5) * GRID_STEP
	)

func _attach(p: Vector2) -> Vector2i:
	var cell := _cell_of(p)
	for radius in [4, 8]:
		var min_i := maxi(0, cell.x - radius)
		var max_i := mini(_width - 1, cell.x + radius)
		var min_j := maxi(0, cell.y - radius)
		var max_j := mini(_height - 1, cell.y + radius)
		var candidates: Array = []
		for j in range(min_j, max_j + 1):
			for i in range(min_i, max_i + 1):
				if _free[j * _width + i] == 0:
					continue
				var q := _center(Vector2i(i, j))
				candidates.append([q.distance_squared_to(p), Vector2i(i, j), q])
		candidates.sort_custom(func(left, right): return left[0] < right[0])
		for candidate in candidates:
			if clear_line(p, candidate[2]):
				return candidate[1]
	return Vector2i(-1, -1)

## 粗查只读预计算网格，用来快速淘汰大部分不可直达的平滑候选。
func _rough_clear(a: Vector2, b: Vector2) -> bool:
	if _free.is_empty():
		return false
	var delta := b - a
	var length := delta.length()
	if length <= SAME_EPS:
		return true
	var count := int(ceil(length / (GRID_STEP * 0.5)))
	var inv := 1.0 / float(count)
	for i in range(1, count):
		var p := a + delta * (float(i) * inv)
		var ix := int(floor((p.x - GRID_MIN.x) / GRID_STEP))
		var iz := int(floor((p.y - GRID_MIN.y) / GRID_STEP))
		if ix < 0 or ix >= _width or iz < 0 or iz >= _height:
			return false
		if _free[iz * _width + ix] == 0:
			return false
	return true

func _simplify(raw: PackedVector2Array) -> PackedVector2Array:
	# 先合并同一方向的网格小步，再保留最远的可直线到达节点。
	var points := PackedVector2Array()
	points.append(raw[0])
	for i in range(1, raw.size() - 1):
		var previous := points[points.size() - 1]
		var current := raw[i]
		var following := raw[i + 1]
		var first := current - previous
		var second := following - current
		if absf(first.cross(second)) <= 1e-7 and first.dot(second) >= 0.0:
			continue
		points.append(current)
	if points[points.size() - 1].distance_squared_to(raw[raw.size() - 1]) > 1e-12:
		points.append(raw[raw.size() - 1])
	var result := PackedVector2Array()
	result.append(points[0])
	var anchor := 0
	while anchor < points.size() - 1:
		var pick := -1
		for j in range(points.size() - 1, anchor, -1):
			if _rough_clear(points[anchor], points[j]) and clear_line(points[anchor], points[j]):
				pick = j
				break
		if pick < 0:
			if clear_line(points[anchor], points[anchor + 1]):
				pick = anchor + 1
			else:
				return PackedVector2Array()
		result.append(points[pick])
		anchor = pick
	return result
