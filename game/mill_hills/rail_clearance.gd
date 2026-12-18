extends RefCounted
## 桥面护栏的可建区间：沿护栏线等距采样，避开其他道路、湖亭亭心和船板尽头。只读路和桥，不改。
const STEP := 0.1
const GAP := 0.13
const LEAST := 0.5
const PAVILION := "湖亭栈道"
const SHIP := "船板"
const HUB := Vector2(127., 52.)
const HUB_R := 3.35 + GAP
const SHIP_X := 175.85

# 本次计算独占外接矩形，路宽、折线原地变更时不会命中旧数据。
static func _prepare(roads: Array) -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	for road: Dictionary in roads:
		var r: Rect2 = Rect2(road.xy[0], Vector2.ZERO)
		for p: Vector2 in road.xy:
			r = r.expand(p)
		boxes.append(r.grow(float(road.width) * .5 + GAP))
	return boxes

# 点到折线各线段的最近距离。
static func _gap(p: Vector2, pts: PackedVector2Array) -> float:
	var best: float = INF
	for i in pts.size() - 1:
		var s: Vector2 = pts[i]
		var d: Vector2 = pts[i + 1] - s
		var l2: float = d.length_squared()
		var t: float = clampf((p - s).dot(d) / l2, 0., 1.) if l2 > 0. else 0.
		var e: Vector2 = p - s - d * t
		best = minf(best, sqrt(e.x * e.x + e.y * e.y))
	return best

# 采样点能否立护栏柱。
static func _clear(p: Vector2, route: String, roads: Array, boxes: Array[Rect2]) -> bool:
	if route == PAVILION and p.distance_to(HUB) <= HUB_R:
		return false
	if route == SHIP and p.x > SHIP_X:
		return false
	for i in roads.size():
		var road: Dictionary = roads[i]
		if road.name == route or not boxes[i].has_point(p):
			continue
		if _gap(p, road.xy) <= float(road.width) * .5 + GAP:
			return false
	return true

# x 为区间起点、y 为终点，都是沿 a 到 b 的米数；不足 0.5 米的残段丢弃。
static func spans(a: Vector2, b: Vector2, route: String, roads: Array) -> Array[Vector2]:
	var boxes := _prepare(roads)
	var out: Array[Vector2] = []
	var length: float = a.distance_to(b)
	if length < LEAST:
		return out
	var n: int = ceili(length / STEP)
	var dir: Vector2 = (b - a) / length
	var start := -1.
	var last := 0.
	for i in n + 1:
		var t := length * i / n
		var clear := _clear(a + dir * t, route, roads, boxes)
		if clear != (start >= 0.):
			# 从可建侧逼近交界，保留刚够安一段栏杆的短边。
			var inside := t if clear else last
			var outside := last if clear else t
			for j in 10:
				var mid := (inside + outside) * .5
				if _clear(a + dir * mid, route, roads, boxes): inside = mid
				else: outside = mid
			if clear: start = inside
			else:
				if inside - start >= LEAST: out.append(Vector2(start, inside))
				start = -1.
		last = t
	if start >= 0. and length - start >= LEAST: out.append(Vector2(start, length))
	return out
