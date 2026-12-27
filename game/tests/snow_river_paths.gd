extends SceneTree
## 从 district 读取旧路矩形，使用街坊实际的通行规则、寻路与逐轴移动。
const Park := preload("res://snow_street/river_park.gd")
const Routes := preload("res://snow_street/routes.gd")
const Walk := preload("res://snow_street/walk.gd")
const District := preload("res://snow_street/district.scn")


var checks := 0
var errors := 0
var samples := 0


func check(ok: bool, label: String, point: Vector2 = Vector2.ZERO) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors <= 20:
			printerr("FAIL ", label, " ", point)


func check_height(p: Vector2, expected: float) -> void:
	check(absf(Park.height_at(p) - expected) < 0.0001, "标高 %.4f" % expected, p)


func check_profiles() -> void:
	for sample: Vector2 in [Vector2(-54, 70.93), Vector2(-41, 72.50), Vector2(-32, 73.84),
			Vector2(-26.75, 74.18), Vector2(-21.5, 74.26), Vector2(-4, 75.40),
			Vector2(12, 79.27), Vector2(26.8, 75.40)]:
		check(absf(Park.shore_x(sample.x) - sample.y) < 0.01, "原河道", sample)
	for p: Vector2 in [Vector2(52, -41), Vector2(53, -26.75), Vector2(53, 12),
			Vector2(54, 20), Vector2(54, 21), Vector2(81, 23), Vector2(58, -4),
			Vector2(62, -7), Vector2(62, 1.4), Vector2(46.5, -26.75)]:
		check_height(p, 0.0)
	for p: Vector2 in [Vector2(73, -26.75), Vector2(71, 12), Vector2(71, 16)]:
		check_height(p, -2.3)
	for i in range(17):
		var x := 61.5 + i * 0.35
		if i > 8:
			x += 1.95
		check_height(Vector2(x, -41.0), -2.3 * i / 16.0)
	for i in range(40):
		check_height(Vector2(64.3 + 0.05 * i, -41), -1.15)
	for i in range(41):
		for j in range(101):
			check_height(Vector2(71.0 + 0.1 * i, 7.0 + 0.1 * j), -2.3)
	for house: Vector2 in [Vector2(73.84, -32), Vector2(74.26, -21.5)]:
		for x in [house.x - 9.0, house.x - 6.4, house.x - 3.8]:
			for dz in [-3.1, 0.0, 3.1]:
				var p := Vector2(x, house.y + dz)
				check_height(p, 0.0)
				check(not Park.allows(p), "住宅占地", p)
	for segment: Array in [[Vector2(53, -26.75), Vector2(73, -26.75)],
			[Vector2(53, 12), Vector2(71, 12)], [Vector2(54, 20), Vector2(71, 16)]]:
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var previous := 0.0
		for i in range(1, 201):
			var p := a.lerp(b, i / 200.0)
			var height := Park.height_at(p)
			check(height <= previous + 0.00001 and previous - height < a.distance_to(b) * 0.17 / 200.0,
					"坡度和方向", p)
			previous = height


func check_edges() -> void:
	for p: Vector2 in [Vector2(0, 0), Vector2(46.5, -33), Vector2(43.35, -28),
			Vector2(52, 4), Vector2(53.55, 0), Vector2(53.55, 16), Vector2(53, 20),
			Vector2(74.24, 21.15), Vector2(81, 23), Vector2(83, 14), Vector2(84, -41),
			Vector2(70, -55), Vector2(NAN, 0), Vector2(0, INF)]:
		check(not Park.allows(p), "公园边界", p)
	for i in range(616):
		var z := -54.5 + i * 0.1
		var center := Park.path_x(z)
		for dx in [-0.49, 0.0, 0.49]:
			var p := Vector2(center + dx, z)
			check(Park.allows(p), "沿岸净宽", p)
			check_height(p, -2.3)
		check(not Park.allows(Vector2(Park.shore_x(z) + 0.01, z)), "北岸禁下水", Vector2(center, z))
	for i in range(101):
		var z := 7.0 + 0.1 * i
		var shore := Park.shore_x(z)
		var limit := Park.wade_width(z)
		check_height(Vector2(shore, z), -2.81)
		check(not Park.allows(Vector2(shore + limit + 0.001, z)), "水域边界", Vector2(shore, z))
		var deep := Vector2(shore + 5.0, z)
		check(Park.depth(deep) > 0.32 and not Park.allows(deep) and Park.float_blend(deep) == 0.0, "深水", deep)
		var previous := 0.0
		var previous_blend := 0.0
		for j in range(121):
			var p := Vector2(shore - 0.1 + (limit + 0.1) * j / 120.0, z)
			var water := Park.depth(p)
			check(Park.allows(p) and water <= 0.32001 and water >= previous - 0.00001, "浅水及退路", p)
			var blend := Park.float_blend(p)
			var support := Park.support_y(p)
			check(blend >= previous_blend - 0.00001 and blend <= 1.0, "漂浮权重", p)
			check(support >= Park.height_at(p) and (water == 0.0 or support < -2.81), "角色根节点", p)
			if water <= 0.12:
				check(blend == 0.0 and support == Park.height_at(p), "浅处落脚", p)
			if water >= 0.26:
				check(blend == 1.0 and absf(support + 2.96) < 0.00001, "完整漂浮", p)
			previous = water
			previous_blend = blend
		if z <= 11.0:
			check(limit == 0.0, "北侧岸钓", Vector2(shore, z))
		if z >= 12.0 and z <= 15.5:
			check(absf(previous - 0.32) < 0.00001 and limit == 3.0, "浅湾深度和宽度", Vector2(shore, z))
	for label: String in Park.PLACES:
		var entry: Array = Park.PLACES[label]
		var p := Vector2(entry[1], entry[2])
		check(entry[0] == 0 and Park.allows(p), label, p)
		check((Park.depth(p) > 0.0) == (label == "浅水湾"), "站位水深 " + label, p)
		check(Park.float_blend(p) == (1.0 if label == "浅水湾" else 0.0), "漂浮站位 " + label, p)


func check_mesh() -> void:
	# 对可走点检查 5 厘米相邻网格的落差，保留逐级阶梯的实际坡度。
	for row in range(1527):
		var z := -54.5 + 0.05 * row
		for col in range(731):
			var p := Vector2(46.5 + 0.05 * col, z)
			if not Park.allows(p):
				continue
			samples += 1
			var y := Park.height_at(p)
			check(is_finite(y) and y <= 0.0 and y >= -3.13001, "可走地面范围", p)
			var max_delta := 0.032 if absf(z + 41.0) < 1.0 else 0.016
			for offset: Vector2 in [Vector2(0.05, 0), Vector2(0, 0.05)]:
				var q := p + offset
				if Park.allows(q):
					check(absf(Park.height_at(q) - y) <= max_delta, "网格落差", p)


func check_route(walk: Walk, routes: Routes, a: Vector2, b: Vector2) -> void:
	var path := routes.solve(a, b)
	check(not path.is_empty(), "寻路 %s → %s" % [a, b])
	if path.is_empty():
		return
	var current := a
	for target in path:
		check(walk.clear(current, target), "折线可走", target)
		var count := ceili(current.distance_to(target) / 0.075)
		# 旧街转角可能先沿一轴滑动，下一帧再朝原目标修正。
		for i in range(count + 2):
			var remaining := target - current
			if remaining.length() < 0.0001:
				break
			var motion := remaining.limit_length(0.075)
			var next := walk.advance(current, motion)
			if not walk.clear(current, next) or Park.depth(next) > 0.32001 \
					or next.distance_to(target) >= remaining.length() or next.distance_to(current) > 0.07501:
				check(false, "移动或水深 %s → %s，当前 %s，目标 %s" % [a, b, current, target], next)
				return
			current = next
		check(current.distance_to(target) < 0.0001, "抵达折点", target)
	check(current.distance_to(b) < 0.0001, "到达", b)


func check_connections() -> void:
	var district := District.instantiate()
	var rects: Array = district.get_meta("paths", [])
	district.free()
	check(not rects.is_empty(), "街坊路径元数据")
	var walk := Walk.new(rects)
	var routes := Routes.new(walk)
	for start: Vector2 in [Vector2(51, -41), Vector2(46.0, -26.75), Vector2(51, 12), Vector2(54, 23)]:
		check(walk.allows(start) and not Park.allows(start), "旧路接驳", start)
		for label: String in Park.PLACES:
			var place: Array = Park.PLACES[label]
			var goal := Vector2(place[1], place[2])
			check_route(walk, routes, start, goal)
			check_route(walk, routes, goal, start)
	for z in [12.0, 13.5, 15.5]:
		var shore := Park.shore_x(z)
		var start := Vector2(shore - 1.5, z)
		var stop := walk.advance(start, Vector2(10, 0))
		check(stop.x > shore + 2.9 and stop.x <= shore + 3.0, "深水拦截", stop)
		check(walk.advance(stop, start - stop).distance_to(start) < 0.0001, "上岸", stop)


func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify").replace("\\", "/").simplify_path().to_lower().trim_suffix("/")
	var data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not data.begins_with(base + "/"):
		printerr("仅允许隔离的后台静音运行")
		quit(2)
		return
	print("ENV ", Engine.get_version_info().string, " ", DisplayServer.get_name(), " ", AudioServer.get_driver_name())
	check_profiles()
	check_edges()
	check_mesh()
	check_connections()
	print("RIVER_PATHS checks=", checks, " failed=", errors, " walkable_samples=", samples)
	quit(1 if errors else 0)
