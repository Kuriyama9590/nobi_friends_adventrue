extends RefCounted
## 路灯落点。沿每条街的累计弧长，从上一盏前进 12 到 17 米，左右交错选路旁草地。
## 只读图纸、town.walkable 与地面掩码，不含随机，结果次序固定。

const TARGET := 105 # 期望盏数。按路网总长反推基准间距，让结果落在 65 到 135 之间
const MAX_LAMPS := 135
const MIN_GAP := 12.0
const MAX_GAP := 17.0
const LAMP_SPACE := 7.0 # 任意两盏灯的最小间距
const EDGE := 0.4 # 离每条路心至少半宽 + EDGE
const LATERAL := [0.7, 1.2, 1.7] # 路沿外的草地偏移，依次尝试
const NUDGE := [0.0, -2.5, 2.5, -5.0, 5.0] # 纵向补试
const WOBBLE := [0.0, 1.6, -1.2, 2.0, -1.8, 0.9] # 间距起伏，结果仍夹在 MIN_GAP 与 MAX_GAP 之间
const RING := [Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)] # 灯脚周围半米同样要成立
const DOOR_CLEAR := 1.4 # 门前与入户径两侧的净空
const PATH_REACH := 3.0 # 从 stop 沿出门方向再让出的入户径长度
const SLOPE := 0.3 # 灯脚周围半米内允许的高差
const PRIORITY := [["邮路"], ["花巷"], ["环湖径"], ["广场", "主街"]] # 依此次序铺灯，间距略密

class Zone:
	var pts: PackedVector2Array = PackedVector2Array()
	var box: Rect2 = Rect2()

class Road:
	var pts: PackedVector2Array = PackedVector2Array()
	var cum: PackedFloat32Array = PackedFloat32Array() # 各顶点的累计弧长
	var box: Rect2 = Rect2()
	var length: float = 0.0
	var half: float = 1.5
	var step: float = 14.5
	var rank: int = 4
	var order: int = 0

class Context:
	var roads: Array[Road] = []
	var doors: Array[Zone] = []
	var water: Array[Zone] = []


@warning_ignore("unsafe_method_access", "unsafe_property_access")
static func choose(town) -> Array[Vector2]:
	var lamps: Array[Vector2] = []
	var layout: Dictionary = town.layout
	var ctx: Context = Context.new()
	var raw: Array = layout.roads
	var order: Array[Road] = []
	var total: float = 0.0
	for i in raw.size():
		var item: Dictionary = raw[i]
		var road_name: String = item.name
		var width: float = item.width
		var road: Road = Road.new()
		road.order = i
		road.rank = _rank(road_name)
		road.half = width * 0.5
		for q: Vector2 in item.xy:
			if road.pts.is_empty() or road.pts[road.pts.size() - 1].distance_squared_to(q) > 0.0001:
				road.pts.append(q)
				road.cum.append(0.0)
		if road.pts.size() < 2: continue
		for j in range(1, road.pts.size()):
			road.cum[j] = road.cum[j - 1] + road.pts[j - 1].distance_to(road.pts[j])
		road.length = road.cum[road.pts.size() - 1]
		road.box = _bounds(road.pts, road.half + EDGE)
		order.append(road)
		total += road.length
	# 按路网总长定基准间距：主街略密，其余略疏。同级保持图纸次序，不做排序。
	var base: float = clampf(total / float(TARGET), MIN_GAP, MAX_GAP)
	for rank in PRIORITY.size() + 1:
		for road in order:
			if road.rank != rank: continue
			var want: float = base - 1.5 if rank < PRIORITY.size() else base + 1.5
			road.step = clampf(want, MIN_GAP, MAX_GAP)
			ctx.roads.append(road)
	# 门前与入户径：门到 stop，再沿出门方向让出 PATH_REACH
	var sites: Dictionary = town.sites
	for site: Dictionary in sites.values():
		var door: Vector2 = site.door
		var stop: Vector2 = site.stop
		var reach:=stop + door.direction_to(stop) * PATH_REACH
		var entry: Zone = Zone.new()
		entry.pts = PackedVector2Array([door, reach])
		entry.box = _bounds(entry.pts, DOOR_CLEAR)
		ctx.doors.append(entry)
	# 水域
	for pts: PackedVector2Array in layout.water:
		var lake := Zone.new()
		lake.pts = pts
		lake.box = _bounds(pts, 0.0)
		ctx.water.append(lake)
	# 铺灯：每盏从上一盏的落点沿弧长前进 12 到 17 米，左右交错，首选一侧不成再换另一侧
	for road in ctx.roads:
		if lamps.size() >= MAX_LAMPS: break
		var side: float = 1.0 if road.order % 2 == 0 else -1.0
		var k: int = 0
		var t: float = road.step * 0.5
		while t < road.length and lamps.size() < MAX_LAMPS:
			var at: float = -1.0
			for nudge: float in NUDGE:
				var tn: float = t + nudge
				if tn < 0.0 or tn >= road.length: continue
				var pose: Transform2D = _pose(road, tn)
				var got: float = _try_side(town, ctx, pose, side, road.half, lamps)
				if got == 0.0:
					got = _try_side(town, ctx, pose, -side, road.half, lamps)
				if got != 0.0:
					side = -got
					at = tn
					break
			var next: float = _gap(road.step, k)
			k += 1
			t = (at + next) if at >= 0.0 else (t + next)
	return lamps


static func _try_side(town, ctx: Context, pose: Transform2D, side: float, half: float, lamps: Array[Vector2]) -> float:
	for lat: float in LATERAL:
		var p: Vector2 = pose.origin + pose.y * side * (half + lat)
		if _fits(town, ctx, p, lamps):
			lamps.append(p)
			return side
	return 0.0


@warning_ignore("unsafe_method_access", "unsafe_property_access")
static func _fits(town, ctx: Context, p: Vector2, lamps: Array[Vector2]) -> bool:
	# 先做便宜的排除：路心距离、门前与入户径、灯距
	for road in ctx.roads:
		if not road.box.has_point(p): continue
		var need: float = road.half + EDGE
		var need2: float = need * need
		var pts: PackedVector2Array = road.pts
		for i in range(1, pts.size()):
			if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i])) <= need2:
				return false
	for entry in ctx.doors:
		if entry.box.has_point(p) and Geometry2D.get_closest_point_to_segment(p, entry.pts[0], entry.pts[1]).distance_squared_to(p) < DOOR_CLEAR * DOOR_CLEAR:
			return false
	for lamp in lamps:
		if p.distance_squared_to(lamp) < LAMP_SPACE * LAMP_SPACE: return false
	# 再看灯脚和周围半米：可站、是草地、不在水里，地面平缓
	if not _ground(town, ctx, p): return false
	var y0: float = town.ground_y(p)
	for q: Vector2 in RING:
		var pq: Vector2 = p + q
		if not _ground(town, ctx, pq): return false
		var yq: float = town.ground_y(pq)
		if absf(yq - y0) > SLOPE: return false
	return true


@warning_ignore("unsafe_method_access", "unsafe_property_access")
static func _ground(town, ctx: Context, q: Vector2) -> bool:
	if not town.walkable(q): return false
	if town._surface[town._surface_index(q)] != 0: return false
	for lake in ctx.water:
		if lake.box.has_point(q) and Geometry2D.is_point_in_polygon(q, lake.pts): return false
	return true


static func _pose(road: Road, t: float) -> Transform2D:
	var i: int = 0
	while i < road.pts.size() - 2 and road.cum[i + 1] <= t:
		i += 1
	var a: Vector2 = road.pts[i]
	var b: Vector2 = road.pts[i + 1]
	var span: float = road.cum[i + 1] - road.cum[i]
	var dir: Vector2 = (b - a) / span
	# x 轴沿路，y 轴为左侧法线
	return Transform2D(dir, Vector2(-dir.y, dir.x), a.lerp(b, clampf((t - road.cum[i]) / span, 0.0, 1.0)))


static func _gap(step: float, k: int) -> float:
	var wobble: float = WOBBLE[k % WOBBLE.size()]
	return clampf(step + wobble, MIN_GAP, MAX_GAP)


static func _bounds(pts: PackedVector2Array, grow: float) -> Rect2:
	var r: Rect2 = Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		r = r.expand(q)
	return r.grow(grow)


static func _rank(road_name: String) -> int:
	for i in PRIORITY.size():
		var words: Array = PRIORITY[i]
		for word: String in words:
			if road_name.contains(word): return i
	return PRIORITY.size()
