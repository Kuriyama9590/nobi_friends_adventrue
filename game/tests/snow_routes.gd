extends SceneTree
## 雪街室外寻路自测：直接实例化街区，只经 allows(p) 验证路线和端点。

const Walk = preload("res://snow_street/walk.gd")
const Routes = preload("res://snow_street/routes.gd")
const START := Vector2(10, 23)
const TARGETS: Array[Vector2] = [
	Vector2(-49, -9),
	Vector2(6, 59),
	Vector2(-51, 33),
	Vector2(46, -37),
	Vector2(-37, 53),
	Vector2(-54, 51),
]
const MORE_TARGETS: Array[Vector2] = [
	Vector2(95, 23),
	Vector2(80, 23),
	Vector2(80, 31),
	Vector2(0, -41),
	Vector2(50, -41),
	Vector2(-60, -41),
	Vector2(-49, 10),
	Vector2(10, 31),
	Vector2(-51, 31),
	Vector2(55, 31),
	Vector2(-34, 34),
	Vector2(46, 34),
	Vector2(6, 51.5),
	Vector2(6, 58),
	Vector2(5.5, 58),
	Vector2(-42, 49),
]

class TwoIslands:
	extends RefCounted
	func allows(p: Vector2) -> bool:
		return Rect2(-70, -35, 10, 10).has_point(p) or Rect2(75, -35, 10, 10).has_point(p)

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("FAIL ", label)

func _run() -> void:
	var scene: PackedScene = load("res://snow_street/district.scn")
	var district := scene.instantiate()
	var paths: Array = district.get_meta("paths")
	district.free()
	var nav = Walk.new(paths)
	var routes = Routes.new(nav)
	check(routes is RefCounted, "Routes 继承 RefCounted")

	check(routes.clear_line(START, Vector2(10, 31)), "clear_line 斑马线直线可达")
	check(routes.clear_line(Vector2(10, 31), START), "clear_line 反向一致")
	check(not routes.clear_line(Vector2(-15, 23), Vector2(-15, 31)), "clear_line 非斑马线不可横穿")
	check(not routes.clear_line(START, Vector2(7.65, 31.05)), "clear_line 拦截擦过斑马线角点的斜线")
	check(routes.clear_line(Vector2(6, 50), Vector2(6, 59)), "clear_line 园门中轴直线可达")
	check(not routes.clear_line(Vector2(4.4, 50), Vector2(6, 54)), "clear_line 拦截斜穿园墙")
	check(not routes.clear_line(Vector2(-90, 20), Vector2(-80, 20)), "clear_line 街区外非法")
	check(not routes.clear_line(Vector2(INF, 0), START), "clear_line 非有限坐标非法")

	check(routes.solve(Vector2(0, 26), START).is_empty(), "非法起点返回空")
	check(routes.solve(START, Vector2(0, 26)).is_empty(), "非法终点返回空")
	check(routes.solve(START, Vector2(200, 200)).is_empty(), "远处终点返回空")
	var same := routes.solve(START, START)
	check(same.size() == 1 and same[0] == START, "合法重合输出终点")
	check(routes.solve(Vector2(0, 26), Vector2(0, 26)).is_empty(), "非法重合返回空")
	var straight := routes.solve(START, Vector2(10, 31))
	check(straight.size() == 1 and straight[0] == Vector2(10, 31), "可直接到达时只输出终点")

	var islands = TwoIslands.new()
	var split = Routes.new(islands)
	check(islands.allows(Vector2(-65, -30)) and islands.allows(Vector2(80, -30)), "测试双岛端点合法")
	check(split.solve(Vector2(-65, -30), Vector2(80, -30)).is_empty(), "合法但不连通返回空")
	check(not split.clear_line(Vector2(-65, -30), Vector2(80, -30)), "跨岛直线不通")
	var island_route := split.solve(Vector2(-65, -30), Vector2(-61, -26))
	check(island_route.size() >= 1 and island_route[island_route.size() - 1] == Vector2(-61, -26)
		and _allowed_dense(islands, island_route, Vector2(-65, -30), 0.01), "只依赖 allows 的接口可复用")

	var cold_start := Time.get_ticks_usec()
	var first: PackedVector2Array = routes.solve(START, TARGETS[0])
	var cold_usec := Time.get_ticks_usec() - cold_start
	print("cold_usec=", cold_usec, " points=", first.size())

	for target in TARGETS:
		var route: PackedVector2Array = routes.solve(START, target)
		print("route ", START, " -> ", target, " points=", route.size(), " length=", _length(START, route))
		_check_route(nav, routes, START, target, route, "主线", 0.002)
		check(route == routes.solve(START, target), "重复求解一致 %s" % target)

	for target in MORE_TARGETS:
		check(nav.allows(target), "扩展目标本身合法 %s" % target)
		var route: PackedVector2Array = routes.solve(START, target)
		_check_route(nav, routes, START, target, route, "扩展", 0.004)
	for target in TARGETS:
		var route: PackedVector2Array = routes.solve(target, START)
		_check_route(nav, routes, target, START, route, "返程", 0.004)

	var edge_pairs := [
		[Vector2(10.2, 22.87), Vector2(6.15, 58.9)],
		[Vector2(-77.6, 23), Vector2(-49, -9)],
		[Vector2(5.46, 58), START],
	]
	for pair in edge_pairs:
		check(nav.allows(pair[0]) and nav.allows(pair[1]), "边缘端点合法 %s -> %s" % pair)
		var route: PackedVector2Array = routes.solve(pair[0], pair[1])
		_check_route(nav, routes, pair[0], pair[1], route, "边缘端点", 0.002)

	var rounds := 20
	var warm_start := Time.get_ticks_usec()
	var slowest := 0
	for _round in range(rounds):
		for target in TARGETS:
			var call_start := Time.get_ticks_usec()
			var route: PackedVector2Array = routes.solve(START, target)
			slowest = maxi(slowest, Time.get_ticks_usec() - call_start)
			check(not route.is_empty() and route[route.size() - 1] == target, "热调用可达 %s" % target)
	var warm_usec := Time.get_ticks_usec() - warm_start
	var warm_calls := rounds * TARGETS.size()
	var warm_avg := float(warm_usec) / float(warm_calls)
	print("warm_calls=", warm_calls, " warm_total_usec=", warm_usec,
		" warm_avg_usec=", warm_avg, " warm_slowest_usec=", slowest)
	check(warm_avg < 50000.0, "热调用平均耗时低于 50ms")

	print("snow_routes ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)

func _check_route(nav, routes, start: Vector2, goal: Vector2, route: PackedVector2Array, label: String, step: float) -> void:
	check(not route.is_empty(), "%s 非空 %s -> %s" % [label, start, goal])
	if route.is_empty():
		return
	check(route[route.size() - 1] == goal, "%s 终点精确 %s" % [label, goal])
	check(route[0].distance_to(start) > 0.0001, "%s 不含起点 %s" % [label, start])
	check(route.size() <= 48, "%s 折线不过碎 %s" % [label, route.size()])
	check(_allowed_dense(nav, route, start, step), "%s 线段逐点允许 %s -> %s" % [label, start, goal])
	var lines_ok := true
	var previous := start
	for point in route:
		check(point.is_finite(), "%s 有限坐标" % label)
		check(nav.allows(point), "%s 节点允许 %s" % [label, point])
		check(point.distance_to(previous) > 0.0001, "%s 无重复点 %s" % [label, point])
		if not routes.clear_line(previous, point):
			lines_ok = false
		previous = point
	check(lines_ok, "%s clear_line 全程通过" % label)

func _allowed_dense(nav, route: PackedVector2Array, start: Vector2, step: float) -> bool:
	var previous := start
	for point in route:
		var delta := point - previous
		var distance := delta.length()
		var steps := maxi(1, int(ceil(distance / step)))
		for i in range(steps + 1):
			if not nav.allows(previous + delta * (float(i) / float(steps))):
				return false
		previous = point
	return true

func _length(start: Vector2, route: PackedVector2Array) -> float:
	var previous := start
	var total := 0.0
	for point in route:
		total += previous.distance_to(point)
		previous = point
	return total
