extends SceneTree
## A5 地图复核。生活场景生成独立存档，控制输入经 Viewport 传递。
const Life = preload("res://snow_street/life.tscn")
const State = preload("res://snow_street/life_state.gd")
const Park = preload("res://snow_street/river_park.gd")
const Front = preload("res://snow_street/front_yard.gd")
const Bed = preload("res://snow_street/patch_garden.gd")
const Boxes = preload("res://snow_street/patch_garden_mesh.gd")
const Radii = preload("res://snow_street/party_spacing.gd").RADIUS
const SLOT := "user://bank_review.cfg"
const OUT := "res://builds/verify/agent-review-map/2026-12-26/"
var game
var sim
var report: FileAccess
var checks := 0
var failures := 0
var segments := 0
var frames := 0
var samples := 0
var key_count := 0
var fixture_count := 0
var tracked := {}
var hits := {}
var static_hits := {}
var last_zone := -1
var label := ""
var last_points := []
var warning_count := 0

func _initialize() -> void:
	run.call_deferred()

func record(line: String) -> void:
	report.store_line(line)

func check(ok: bool, note: String) -> bool:
	checks += 1
	record(("PASS " if ok else "FAIL ") + note)
	if not ok:
		failures += 1
		if failures < 10:
			print("FAIL ", note)
	return ok

func key(code: Key, down: bool, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.ctrl_pressed = ctrl
	root.push_input(event, true)
	if down:
		key_count += 1

func tap(code: Key, ctrl := false) -> void:
	key(code, true, ctrl)
	key(code, false, ctrl)

func start() -> bool:
	for path in ["life.gd", "life_menu.gd", "kitchen_menu.gd", "winter_days.gd", "weekend_market.gd", "family_mail.gd", "home_games.gd"]:
		var script: Script = load("res://snow_street/" + path)
		if not check(script != null and script.can_instantiate(), "入口依赖 " + path):
			return false
	game = Life.instantiate()
	game.user_save = SLOT
	root.add_child(game)
	game.set_process(false)
	sim = game.sim
	if not check(game.district.has_node("RiverTerrain") and game.district.has_node("RiverPark"), "河岸地形和家具安装"):
		return false
	var seed_state = State.new(game.district.get_meta("paths"))
	seed_state.days.tale.key = "end"
	seed_state.days.purse.unlock()
	seed_state.date = 25
	seed_state.story_seen = true
	seed_state.minutes = 780.0
	var cfg: ConfigFile = seed_state.snapshot()
	if not check(cfg.save(SLOT) == OK, "合成饭后档"):
		return false
	game.load_game(true)
	game.ui.motion_off = true
	game._process(0.06)
	record("角色 " + str(sim.HEROES) + " 半径 " + str(Radii))
	record("街区路径 " + str(sim.nav.street.paths))
	return check(sim.days.purse.unlocked and sim.people.size() == 5 and not game.title.active, "生活入口五只自由探索")

func scan() -> void:
	var furniture: Array = game.winter_sun.river.fixtures
	fixture_count = furniture.size()
	var kinds := {}
	var legal := 0
	var intrusion := 0
	for i in furniture.size():
		var row: Array = furniture[i]
		var point: Vector2 = row[0]
		var radius: float = row[1]
		var kind: String = row[2]
		kinds[kind] = kinds.get(kind, 0) + 1
		var closest := INF
		var where := Vector2.ZERO
		var bound := radius + 0.8
		for x in range(-ceili(bound * 20), ceili(bound * 20) + 1):
			for z in range(-ceili(bound * 20), ceili(bound * 20) + 1):
				var p := point + Vector2(x, z) * 0.05
				var d := point.distance_to(p)
				if d < closest and sim.nav.allows(0, p):
					closest = d
					where = p
		if not is_finite(closest):
			# 扩到 10 米，先按 10 厘米扫边，再细化到 2.5 厘米。
			for x in range(-100, 101):
				for z in range(-100, 101):
					var p := point + Vector2(x, z) * 0.1
					var d := point.distance_to(p)
					if d < closest and sim.nav.allows(0, p):
						closest = d
						where = p
			var around := where
			for x in range(-5, 6):
				for z in range(-5, 6):
					var p := around + Vector2(x, z) * 0.025
					var d := point.distance_to(p)
					if d < closest and sim.nav.allows(0, p):
						closest = d
						where = p
		check(is_finite(closest), "家具周边有可站点 " + str(i))
		var gaps := []
		for r in Radii:
			gaps.append(snappedf(closest - radius - r, 0.001))
		record("家具 %02d %s %s 半径 %.3f 最近可站 %s 缝隙 %s" % [i, kind, point, radius, where, gaps])
		if sim.nav.allows(0, point):
			legal += 1
		if closest < radius + Radii[2] - 0.002:
			intrusion += 1
			static_hits[i] = [kind, point, where, gaps]
			if intrusion < 7:
				print("RISK ", i, " ", static_hits[i])
	check(fixture_count > 0 and legal == 0, "家具中心不可进入")
	print("fixtures ", kinds, " walkable=", legal, " radius_risk=", intrusion)
	var front_bad := 0
	for i in 5:
		var p: Vector2 = Front.LANDING[i]
		var gap: float = p.distance_to(Front.CENTER) - 1.12
		record("前院落脚 %s %s 雪人禁区余量 %.3f" % [sim.HEROES[i], p, gap])
		check(sim.nav.allows(0, p), "前院站位 " + str(i))
	for j in 48:
		var p: Vector2 = Front.CENTER + Vector2.RIGHT.rotated(j * TAU / 48.0) * 0.95
		if sim.nav.allows(0, p):
			front_bad += 1
	check(front_bad == 0, "雪人占位内部不通行")
	for i in Bed.BOXES:
		var width: float = Boxes.length_scale(i)
		var edge: float = Boxes.center_x(i) + 1.325 * width
		var z: float = Bed.BOX_Z[i]
		var closest := INF
		for x in range(20, 86):
			var p := Vector2(x * 0.05, z)
			if sim.nav.allows(3, p):
				closest = minf(closest, p.x)
		record("暖箱 %d 东缘 %.3f 最近可站 %.3f Bibi余量 %.3f" % [i + 1, edge, closest, closest - edge - Radii[2]])
		check(not sim.nav.allows(3, Vector2(Boxes.center_x(i), z)), "暖箱实体 " + str(i + 1))
	var targets := Park.PLACES.duplicate()
	for name in ["前院雪人", "后院菜园", "雪灯桥", "雪灯夜市", "静雪花园", "高架电车", "桥北看台", "家门口", "玄关", "后院", "温泉"]:
		targets[name] = sim.Plan.PLACES[name]
	for name in targets:
		var row: Array = targets[name]
		var point := Vector2(row[1], row[2])
		var positions := []
		for i in 5:
			var pos: Vector2 = sim.position_for(row[0], point, i)
			positions.append(pos)
			check(sim.nav.allows(row[0], pos), name + " 站位 " + str(i))
		record("目标 " + name + " " + str(positions))
		var min_gap := INF
		for i in 5:
			for j in i:
				min_gap = minf(min_gap, positions[i].distance_to(positions[j]) - Radii[i] - Radii[j])
		if min_gap < -0.01:
			print("STAND ", name, " ", snappedf(min_gap, 0.001))
			record("站位交叠 " + name + " " + str(min_gap))
	for z in [-32.0, -21.5]:
		var x := Park.shore_x(z) - 6.4
		record("河宅墙体 x=%.3f..%.3f z=%.2f..%.2f" % [x - 2.6, x + 2.6, z - 3.25, z + 3.25])
		for side in [-1, 1]:
			check(not sim.nav.allows(0, Vector2(x + side * 2.5, z)), "河宅墙体 " + str(z))
		check(sim.nav.allows(0, Vector2(Park.path_x(z), z)), "河宅前面临水步道 " + str(z))
	check(not game.district.get_node("Tram").visible and game.trains.size() == 8, "旧列车隐藏，北口八辆车厢")
	var cut: Resource = preload("res://snow_street/river_cut.res")
	record("旧铁道差分批次 " + str(cut.get_meta("batches").size()))
	check(cut.get_meta("batches").size() > 0, "旧地面差分装载")

func find_ui_button(parent: Node, text: String, exact := false) -> Button:
	if parent == null or not is_instance_valid(parent):
		return null
	for child in parent.find_children("*", "BaseButton", true, false):
		var b := child as Button
		if b == null or not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:
			continue
		if (exact and b.text == text) or (not exact and b.text.begins_with(text)):
			return b
	return null

func click_ui_button(b: Button) -> bool:
	if b == null or not is_instance_valid(b):
		return false
	var scroll := b.get_parent()
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		scroll.ensure_control_visible(b)
		for i in 2:
			await process_frame
	game.ui.render()
	await process_frame
	var point: Vector2 = b.get_global_transform_with_canvas() * (b.size * 0.5)
	if not root.get_visible_rect().has_point(point):
		return false
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	for i in 3:
		await process_frame
	return true

func choose_destination(name: String) -> bool:
	var b := find_ui_button(game.ui.content, name, true)
	if b != null:
		return await click_ui_button(b)
	for area in game.ui.daily.GROUPS:
		var tab := find_ui_button(game.ui.content, area, true)
		if tab == null or not await click_ui_button(tab):
			continue
		b = find_ui_button(game.ui.content, name, true)
		if b != null:
			return await click_ui_button(b)
	return false

func begin(name: String) -> void:
	segments += 1
	label = name
	last_points.clear()
	tracked = {"frames":0, "invalid":0, "obstacles":0, "camera":0, "off":0, "gap":INF, "pair":INF, "tail":0.0, "doors":0, "npc":INF, "eyes":INF, "changed":0, "roof":0, "lift":0.0}
	hits = {}
	last_zone = -1
	record("开始 %s %s %s 领队 %s 倍速 %.1f" % [label, sim.actor().zone, sim.actor().p, sim.HEROES[sim.selected], sim.pace])

func end() -> void:
	var who := []
	for p in sim.people:
		who.append([p.zone, p.p, p.tasks.size()])
	record("结束 %s %s %s %s" % [label, who, tracked, hits])
	var final_gap := INF
	for i in 5:
		for j in i:
			if sim.people[i].zone == sim.people[j].zone:
				final_gap = minf(final_gap, sim.people[i].p.distance_to(sim.people[j].p) - Radii[i] - Radii[j])
	if final_gap < -0.012:
		record("停稳交叠 " + label + " " + str(final_gap))
	check(tracked.invalid == 0 and tracked.camera == 0 and tracked.obstacles == 0, label + " 轨迹、地面、相机有效")
	if tracked.gap < -0.005:
		warning_count += 1
		record("家具净距不足 " + label + " " + str(hits.get("fixture")))
	if tracked.pair < -0.05:
		record("队员瞬时重叠 " + label + " " + str(hits.get("pair")))
	if tracked.off > 0:
		record("领队视锥外 " + label + " " + str(hits.get("camera")))
	if tracked.npc < 0.0:
		record("行人近距 " + label + " " + str(hits.get("npc")))

func sample() -> void:
	var camera: Camera3D = game.camera
	var zone: int = sim.actor().zone
	var eye := camera.position
	if not eye.is_finite() or not camera.basis.is_finite() or not is_finite(camera.fov):
		tracked.camera += 1
	if zone != last_zone:
		tracked.doors += 1
		last_zone = zone
	if zone == 0 and not game.yard.active and game.north.active == "" and not game.arcade.active:
		if not camera.is_position_in_frustum(sim.at(sim.selected) + Vector3.UP * 0.6):
			tracked.off += 1
			hits.camera = [sim.actor().p, eye]
		if eye.x >= 53.0 and eye.x < 83.0 and eye.z > -55.0 and eye.z < 21.0:
			tracked.eyes = minf(tracked.eyes, eye.y - Park.height_at(Vector2(eye.x, eye.z)))
		if not game.winter_sun.river.roof.visible:
			tracked.roof += 1
	var next := []
	for i in 5:
		var a: Dictionary = sim.people[i]
		var p: Vector2 = a.p
		var foot: Vector3 = sim.at(i)
		samples += 1
		if not p.is_finite() or not foot.is_finite() or not sim.nav.allows(a.zone, p):
			tracked.invalid += 1
			hits.invalid = [i, a.zone, p]
		if a.zone == 0 and p.x > 50.0 and p.y < 21.0 and not game.yard.active:
			var ground: float = sim.nav.ground(0, p)
			if absf(ground - foot.y) > 0.001:
				tracked.invalid += 1
		if not last_points.is_empty() and last_points[i][0] == a.zone:
			var old: Vector2 = last_points[i][1]
			var distance := p.distance_to(old)
			if distance > 0.005:
				tracked.lift = maxf(tracked.lift, absf(foot.y - last_points[i][2]))
				if distance > 0.8 or not sim.nav.allows(a.zone, (p + old) * 0.5):
					tracked.obstacles += 1
					hits.obstacle = [i, old, p]
		next.append([a.zone, p, foot.y])
		if a.zone == zone and i in sim.team(sim.selected):
			tracked.tail = maxf(tracked.tail, p.distance_to(sim.actor().p))
		for j in i:
			if sim.people[j].zone != a.zone:
				continue
			var gap: float = p.distance_to(sim.people[j].p) - Radii[i] - Radii[j]
			if gap < tracked.pair:
				tracked.pair = gap
				hits.pair = [i, j, p, sim.people[j].p, gap]
		if a.zone == 3 and p.x < 4.0:
			for b in Bed.BOXES:
				var x_edge: float = Boxes.center_x(b) + 1.325 * Boxes.length_scale(b)
				var z_edge := absf(p.y - Bed.BOX_Z[b]) - 0.66 * Bed.DEPTH
				var gap: float = Vector2(maxf(0.0, p.x - x_edge), maxf(0.0, z_edge)).length() - Radii[i]
				if gap < tracked.gap:
					tracked.gap = gap
					hits.fixture = [i, p, "暖箱 " + str(b + 1), gap]
		if a.zone == 0 and p.x > 48.0 and p.y < 21.0:
			for item in game.winter_sun.river.fixtures:
				var gap: float = p.distance_to(item[0]) - item[1] - Radii[i]
				if gap < tracked.gap:
					tracked.gap = gap
					hits.fixture = [i, p, item, gap]
			if p.x > 75.0 and p.y > 7.0 and p.y < 17.0 and Park.depth(p) > Park.MAX_DEPTH + 0.001:
				tracked.invalid += 1
		if a.zone == 0 and p.y < -38.0 and p.y > -51.0:
			for body in game.strollers:
				if not body.visible:
					continue
				var npc := Vector2(body.position.x, body.position.z)
				var gap: float = p.distance_to(npc) - Radii[i]
				if gap < tracked.npc:
					tracked.npc = gap
					hits.npc = [i, p, npc, gap]
	last_points = next

func tick(count: int = 1) -> void:
	for i in count:
		game._process(0.06 / maxf(sim.pace, 1.0))
		frames += 1
		tracked.frames += 1
		sample()

func rest(limit := 2400) -> bool:
	for i in limit:
		if game.yard.active or sim.people.all(func(a): return a.tasks.is_empty()):
			tick(2)
			return true
		tick()
	return false

func travel(name: String, save_at := -1) -> bool:
	var target: Array = sim.Plan.PLACES[name]
	var p := Vector2(target[1], target[2])
	begin("出发 " + name)
	game.ui.show_page("出发")
	for i in 4:
		await process_frame
	var found: bool = await choose_destination(name)
	if not check(found, "出发页按钮 " + name):
		end()
		return false
	var expected := []
	for a in sim.people:
		expected.append(a.tasks.back().goal if not a.tasks.is_empty() else a.p)
	if save_at > 0:
		tick(save_at)
		roundtrip("途中 " + name)
	var done := rest()
	var arrived: bool = done and sim.actor().p.distance_to(p) < 0.05
	for i in 5:
		arrived = arrived and sim.people[i].zone == target[0] and sim.people[i].p.distance_to(expected[i]) < 0.05
	check(arrived, name + " 五只到达")
	record("目标 " + name + " 近点 " + game.near_name + " 落位 " + str(expected))
	if not arrived:
		print("stopped ", name, " ", sim.actor().p, " ", sim.message)
	end()
	return arrived

func roundtrip(name: String) -> void:
	var before := []
	for a in sim.people:
		before.append([a.zone, a.p, a.tasks.duplicate(true)])
	tap(KEY_S, true)
	var saved: bool = sim.last_save_result == 0 and not game.confirming_save()
	game.load_game(true)
	var after := []
	for a in sim.people:
		after.append([a.zone, a.p, a.tasks.duplicate(true)])
	check(saved and after == before, name + " Ctrl+S 再读档")
	if after != before:
		record("读档差异 " + str(before) + " -> " + str(after))
	last_points.clear()

func focus(name: String, kind: String) -> void:
	begin("F 与 Esc " + name)
	var before: Vector2 = sim.actor().p
	var camera_before: Vector3 = game.camera.position
	tap(KEY_F)
	tick(3)
	var answer := ""
	if game.yard.active:
		answer = "雪人"
	elif game.arcade.active:
		answer = game.arcade.station
	elif game.north.active != "":
		answer = game.north.active
	elif game.ui.page != "":
		answer = game.ui.page
	elif sim.swim.splashed[sim.selected] >= sim.time - 1.0:
		answer = "泼水"
	record("实际响应 %s 角色 %s 相机 %s" % [answer, sim.actor().p, game.camera.position])
	check(answer == kind, name + " 互动 " + answer)
	if answer != "泼水":
		tap(KEY_ESCAPE)
		tick(12)
		check(game.north.active == "" and not game.yard.active and not game.arcade.active and game.ui.page == "" and before.distance_to(sim.actor().p) < 0.05, name + " 退出回到原位")
		record("退出相机位移 " + str(camera_before.distance_to(game.camera.position)))
	end()

func home() -> void:
	sim.pace = 2.0
	await travel("家门口")
	begin("主宅正门入户")
	game.ui.travel("玄关")
	check(rest() and sim.people.all(func(a): return a.zone == 1), "主宅正门入户")
	end()
	await travel("后院菜园", 35)
	focus("后院菜园", "后院菜园")
	await travel("温泉")
	await travel("后院")
	await travel("厨房")
	await travel("玄关")
	begin("主宅出门")
	tap(KEY_F)
	check(rest() and sim.people.all(func(a): return a.zone == 0), "主宅出门")
	end()
	await travel("前院雪人")
	begin("前院雪人五人集合")
	tap(KEY_F)
	check(rest() and game.yard.active, "前院 F 雪人")
	record("前院实站 " + str(sim.people.map(func(a): return a.p)))
	tap(KEY_ESCAPE)
	tick(12)
	check(not game.yard.active and game.ui.visible, "雪人退出")
	roundtrip("前院")
	end()

func bank() -> void:
	sim.pace = 2.0
	for name in ["河畔草地", "浅水湾", "河边钓鱼", "花园小径", "静雪花园", "花园小径", "北端观景点", "夜市河阶", "雪灯夜市", "夜市河阶", "河畔野餐亭", "雪灯桥", "河畔草地", "雪灯桥", "高架电车", "桥北看台", "高架电车", "家门口"]:
		var stop: bool = name in ["河畔草地", "花园小径", "夜市河阶", "雪灯桥"]
		if not await travel(name, 12 if stop else -1):
			continue
		if name in ["浅水湾", "北端观景点", "河畔野餐亭", "河边钓鱼", "桥北看台"]:
			roundtrip(name)
		if name in ["静雪花园", "雪灯夜市", "高架电车", "桥北看台"]:
			focus(name, name)
		elif name == "浅水湾":
			focus(name, "泼水")
		elif name in ["河边钓鱼", "河畔野餐亭"]:
			focus(name, "河畔时光")

func place(p: Vector2, lead: int, zone := 0, single := false, day := 25) -> bool:
	# 只为相互独立的探针设初始读档点，移动全用生活入口。
	var state = State.new(game.district.get_meta("paths"))
	state.days.tale.key = "end"
	state.days.purse.unlock()
	state.date = day
	state.story_seen = true
	state.minutes = 780.0
	state.selected = lead
	if single:
		state.teams = [[0], [1], [2], [3], [4]]
	for i in 5:
		if single and i != lead:
			continue
		var pos: Vector2 = state.position_for(zone, p, posmod(i - lead, 5))
		if not state.nav.allows(zone, pos):
			record("受限起点 %s %s %s" % [zone, pos, i])
			return false
		state.people[i].p = pos
		state.people[i].zone = zone
	var cfg: ConfigFile = state.snapshot()
	if cfg.save(SLOT) != OK:
		return false
	game.load_game(true)
	game.save_guard.mark_current(SLOT)
	game._process(0.06)
	return sim.actor().p.distance_to(p) < 0.001

func walk_axis(code: Key, count: int, fast: bool) -> void:
	if fast:
		key(KEY_SHIFT, true)
	key(code, true)
	tick(count)
	key(code, false)
	if fast:
		key(KEY_SHIFT, false)
	tick(1)

func walk_toward(code: Key, target: Vector2, fast: bool) -> void:
	if fast:
		key(KEY_SHIFT, true)
	key(code, true)
	var waiting := 0
	var last: Vector2 = sim.actor().p
	var axis := (target - last).normalized()
	for i in 520:
		tick()
		if sim.actor().waiting:
			waiting += 1
		if (target - sim.actor().p).dot(axis) < 0.12:
			break
		if sim.actor().p == last and not sim.actor().waiting:
			break
		last = sim.actor().p
	key(code, false)
	if fast:
		key(KEY_SHIFT, false)
	tick()
	record("按键 %s 到 %s 等灯 %d 帧" % [OS.get_keycode_string(code), sim.actor().p, waiting])

func gate(name: String, from: Vector2, to: Vector2, direction: Key, lead: int, run_fast: bool) -> void:
	if not check(place(from, lead), name + " 起点"):
		return
	sim.pace = 1.0
	var reverse := {KEY_A: KEY_D, KEY_D: KEY_A, KEY_W: KEY_S, KEY_S: KEY_W}

	begin(name + " " + ("Shift+" if run_fast else "") + OS.get_keycode_string(direction))
	walk_toward(direction, to, run_fast)
	var point: Vector2 = sim.actor().p
	check(point.distance_to(to) < 0.4, name + " 进 " + str(point))
	tick(14)
	walk_toward(reverse[direction], from, run_fast)
	tick(30)
	check(sim.actor().p.distance_to(from) < 0.55, name + " 折返 " + str(sim.actor().p))
	var tail := 0.0
	for a in sim.people:
		tail = maxf(tail, sim.actor().p.distance_to(a.p))
	record("停止 30 帧后队尾 " + str(tail))
	tick(60)
	var stable := true
	for a in sim.people:
		stable = stable and a.zone == 0 and a.tasks.is_empty() and a.p.distance_to(sim.actor().p) < 6.0
	check(stable, name + " 队尾归位")
	end()

func wall(name: String, from: Vector2, direction: Key, lead: int, zone := 0) -> void:
	if not place(from, lead, zone, true):
		record("受限 " + name + " " + str(from))
		return
	sim.pace = 1.0
	begin(name + " 试跑 " + OS.get_keycode_string(direction))
	var back := {KEY_A: KEY_D, KEY_D: KEY_A, KEY_W: KEY_S, KEY_S: KEY_W}
	walk_axis(direction, 14, true)
	var stopped: Vector2 = sim.actor().p
	tick(3)
	walk_axis(back[direction], 7, false)
	check(sim.actor().p.distance_to(stopped) > 0.3, name + " 反向可离开")
	record("触边 " + str(stopped))
	end()

func manual() -> void:
	for fast in [false, true]:
		gate("夜市台阶", Vector2(55, -41), Vector2(68, -41), KEY_D, 2, fast)
		gate("花园东口", Vector2(46.5, -26.75), Vector2(61, -26.75), KEY_D, 1, fast)
		gate("南草坡", Vector2(51, 12), Vector2(71.5, 12), KEY_D, 0, fast)
		gate("雪灯桥北口", Vector2(54, 23), Vector2(54, 20), KEY_W, 3, fast)
		gate("高架桥下", Vector2(38.5, -56), Vector2(38.5, -67), KEY_W, 4, fast)
		gate("旧铁道南北", Vector2(Park.path_x(0), 0), Vector2(Park.path_x(0), -5), KEY_W, 2, fast)
	for z in [-32.0, -21.5]:
		var name := "河宅 z=" + str(z)
		var x := Park.path_x(z)
		wall(name + " 临水正面", Vector2(x, z), KEY_A, 2)
		wall(name + " 北角", Vector2(Park.path_x(z - 3.2), z - 3.2), KEY_A, 0)
		wall(name + " 南角", Vector2(Park.path_x(z + 3.2), z + 3.2), KEY_A, 1)
		var from := Vector2(60.0, -26.75)
		var direction := KEY_W if z < -25.0 else KEY_S
		wall(name + " 小径侧墙", from, direction, 3)
		wall(name + " 小径西角", Vector2(55.6, -26.75), direction, 4)
		wall(name + " 小径东角", Vector2(67.0, -26.75), direction, 2)
		wall(name + " 背墙", Vector2(52.0, z), KEY_D, 1)
		wall(name + " 外侧墙", Vector2(60.0, -41.0 if z < -25.0 else -12.0), KEY_S if z < -25.0 else KEY_W, 2)
	for i in Bed.BOXES:
		wall("后院暖箱 %d" % (i + 1), Vector2(4.1, Bed.BOX_Z[i]), KEY_A, 2, 3)
	wall("后院长椅", Vector2(8.0, -5.5), KEY_W, 1, 3)
	wall("主宅正面", Vector2(8.0, 18.45), KEY_W, 2)
	wall("主宅背面", Vector2(6, -3.25), KEY_S, 2, 3)
	wall("主宅西角", Vector2(5.3, 17.8), KEY_W, 1)
	wall("主宅东角", Vector2(14, 18.5), KEY_D, 3)
	wall("东灯", Vector2(60.9, 1.4), KEY_D, 2)
	wall("西柱", Vector2(55.0, 0.03), KEY_A, 2)
	wall("西柱南缘", Vector2(53.96, 1.25), KEY_W, 2)
	wall("东柱", Vector2(60.5, 0.1), KEY_D, 2)
	wall("东柱至灯接缝", Vector2(61.28, 1.2), KEY_W, 2)
	wall("西北柱", Vector2(55.2, -5.9), KEY_A, 2)
	wall("东北柱", Vector2(60.5, -5.9), KEY_D, 2)
	wall("亭内长凳", Vector2(56.0, -4.5), KEY_W, 2)
	wall("水湾深水界线", Vector2(81.5, 13.5), KEY_D, 2)
	wall("草地北端", Vector2(73, 8), KEY_A, 3)
	wall("草地南端", Vector2(73, 16), KEY_S, 4)
	wall("桥头栏杆", Vector2(83.5, 23.5), KEY_W, 1)
	wall("夜市摊前", Vector2(8.2, -44.4), KEY_W, 1)
	wall("静雪花园东墙", Vector2(47, -28), KEY_D, 2)
	wall("前院西灯", Vector2(11.2, 17.2), KEY_D, 2)
	wall("前院南灯", Vector2(11.2, 18.45), KEY_D, 2)

func targeted() -> void:
	for pace in [1.0, 2.0]:
		if not check(place(Vector2(65.25, -41), 0), "夜市河阶起点"):
			return
		sim.pace = pace
		await travel("河畔野餐亭")
		await travel("花园小径")
		await travel("北端观景点")
		await travel("夜市河阶")
		await travel("河畔野餐亭")
	for id in 5:
		if not check(place(Vector2(58, -4), id, 0, true), "凉亭半径起点"):
			continue
		sim.pace = 1.0
		begin("凉亭边缘 " + sim.HEROES[id])
		walk_axis(KEY_S, 36, false)
		walk_axis(KEY_D, 27, false)
		walk_axis(KEY_W, 14, false)
		walk_axis(KEY_A, 52, false)
		walk_axis(KEY_S, 15, false)
		record("亭内四边 " + str(sim.actor().p))
		end()
func steer(code: Key, target: Vector2, fast: bool) -> bool:
	var shift := KEY_D if code in [KEY_W, KEY_S] else KEY_S
	var opposite := KEY_A if shift == KEY_D else KEY_W
	var cross := Vector2.RIGHT if shift == KEY_D else Vector2.DOWN
	var ahead := Vector2.UP if code == KEY_W else Vector2.DOWN if code == KEY_S else Vector2.RIGHT if code == KEY_D else Vector2.LEFT
	var side := 0
	if fast:
		key(KEY_SHIFT, true)
	key(code, true)
	for i in 600:
		var delta: Vector2 = target - sim.actor().p
		if delta.dot(ahead) <= 0.12:
			break
		var next := 0
		if delta.dot(cross) > 0.12:
			next = 1
		elif delta.dot(cross) < -0.12:
			next = -1
		if next != side:
			if side != 0:
				key(shift if side == 1 else opposite, false)
			if next != 0:
				key(shift if next == 1 else opposite, true)
			side = next
		tick()
	if side != 0:
		key(shift if side == 1 else opposite, false)
	key(code, false)
	if fast:
		key(KEY_SHIFT, false)
	tick(1)
	return sim.actor().p.distance_to(target) < 0.45

func curve(name: String, path: Array, control: Key, back: Key, lead: int, fast: bool) -> void:
	if not check(place(path[0], lead), name + " 读档起点"):
		return
	sim.pace = 1.0
	begin(name + " " + ("跑" if fast else "走"))
	var arrived := true
	for i in range(1, path.size()):
		if not steer(control, path[i], fast):
			arrived = false
			record("阻断 " + str(path[i]) + " 实际 " + str(sim.actor().p))
			break
	check(arrived, name + " 正向进出")
	if arrived:
		roundtrip(name + " 端点")
		for i in range(path.size() - 2, -1, -1):
			if not steer(back, path[i], fast):
				arrived = false
				record("阻断 " + str(path[i]) + " 实际 " + str(sim.actor().p))
				break
		check(arrived, name + " 反向返回")
	tick(45)
	end()

func shore() -> void:
	var trail := []
	for i in range(4, -55, -1):
		trail.append(Vector2(Park.path_x(i), i))
	var bridge := []
	for i in 18:
		bridge.append(Vector2(54 + i, 20.0 - i * 4.0 / 17.0))
	for fast in [false, true]:
		curve("岸边步道及旧铁路", trail, KEY_W, KEY_S, 2, fast)
		curve("桥头斜径", bridge, KEY_D, KEY_A, 1, fast)
	var selected := 0
	for place_name in ["河畔野餐亭", "夜市河阶", "花园小径", "北端观景点", "浅水湾", "后院菜园", "前院雪人"]:
		var row: Array = sim.Plan.PLACES[place_name]
		if not check(place(Vector2(row[1], row[2]), selected, row[0]), place_name + " 机位起点"):
			continue
		sim.pace = 1.0
		begin("镜头 " + place_name)
		var normal: Vector3 = game.camera.position
		tap(KEY_V)
		tick(10)
		check(game.bird and game.camera.position.y > normal.y, place_name + " 俯看")
		tap(KEY_V)
		tap(KEY_C)
		tick(10)
		check(game.oblique, place_name + " 斜俯视")
		tap(KEY_C)
		tick(12)
		key(KEY_Q, true)
		tick(68)
		key(KEY_Q, false)
		key(KEY_E, true)
		tick(68)
		key(KEY_E, false)
		tick(12)
		check(not game.bird and not game.oblique and absf(game.yaw) < 0.01, place_name + " 转身回位")
		end()
		selected = posmod(selected + 1, 5)

func stalls() -> void:
	for i in game.CART_X.size():
		var point := Vector2(float(game.CART_X[i]), -48.85 if i in [4,5,6] else -44.45)
		var name: String = game.north.STALLS[i]
		if not check(place(point, i % 5, 0, true), "摊位 " + name + " 可接近"):
			continue
		sim.pace = 1.0
		focus(name, name)
	for i in 4:
		var point := Vector2(float(game.CART_X[i]), -44.45)
		var name: String = game.north.STALLS[i]
		if not check(place(point, i, 0, true, 26), "周六旧摊位 " + name):
			continue
		check(sim.days.Market.spot(sim) == i and not sim.days.Market.shortcut(sim), "只路过摊位")
		focus(name + " 周六", name)
	for name in ["栗子炉房", "灯下大排档", "糖画铺", "松风茶屋"]:
		var target: Array = sim.Plan.PLACES[name]
		var p := Vector2(target[1], target[2])
		if not check(place(p, 0), name + " 门口"):
			continue
		sim.pace = 1.0
		begin("街店门前 " + name)
		tap(KEY_F)
		tick(5)
		record("店前 " + name + " 近点 " + game.near_name + " " + game.ui.page + " " + game.north.active)
		check(game.north.active != "" or game.ui.page != "", name + " 交互响应")
		tap(KEY_ESCAPE)
		tick(10)
		check(game.north.active == "" and game.ui.page == "", name + " 返回探索")
		end()
	for i in range(5):
		var start_point := Vector2(11.35, 18.12)
		if not check(place(start_point, i, 0, true), "前院灯道入口"):
			continue
		sim.pace = 1.0
		begin("前院侧道 " + sim.HEROES[i])
		walk_toward(KEY_D, Vector2(14.0, 18.12), false)
		check(sim.actor().p.x > 13.7, "前院穿过两盏灯")
		walk_toward(KEY_A, start_point, false)
		check(sim.actor().p.x < 11.6, "前院返回")
		end()

func click_button(prefix: String) -> bool:
	game.ui.render()
	for i in 6:
		await process_frame
	var b := find_ui_button(game.ui.content, prefix)
	return await click_ui_button(b)

func activities() -> void:
	if not check(place(Vector2(77.6, 9.5), 0), "岸钓独立读档"):
		return
	sim.pace = 1.0
	begin("北岸抛竿与回收")
	tap(KEY_F)
	tick(3)
	check(game.ui.page == "河畔时光" and game.ui.river_menu.tab == 0, "岸钓入口")
	check(await click_button("米香团"), "鼠标选饵抛竿")
	tick(5)
	check(sim.days.river.fisher == sim.selected and game.ui.page == "", "岸钓恢复镜头")
	for i in 130:
		if sim.days.river.biting():
			break
		tick()
	tap(KEY_F)
	tick(3)
	check(not sim.days.river.caught.is_empty() and game.ui.page == "河畔时光", "提竿鱼获")
	tap(KEY_ESCAPE)
	roundtrip("鱼获待定")
	check(not sim.days.river.caught.is_empty(), "读档鱼获保留")
	tap(KEY_F)
	tick(3)
	check(await click_button("放回河里"), "放生操作")
	tap(KEY_ESCAPE)
	tick(2)
	check(sim.days.river.book.size() == 1 and sim.days.river.caught.is_empty(), "岸钓记入鱼册")
	end()
	if not await travel("河畔野餐亭"):
		return
	begin("凉亭铺布、收起与转身")
	tap(KEY_F)
	tick(3)
	check(game.ui.page == "河畔时光" and game.ui.river_menu.tab == 2, "亭内野餐入口")
	check(await click_button("铺开红莓格"), "鼠标铺布")
	tick(16)
	check(sim.days.river.party.size() == 5, "五只坐下")
	var seats := []
	for i in 5:
		var model: Node3D = game.art.models[i]
		var p := Vector2(model.position.x, model.position.z)
		seats.append(p)
		check(sim.nav.allows(0, p), "实际野餐座位 " + str(i))
		for item in game.winter_sun.river.fixtures:
			check(p.distance_to(item[0]) >= item[1] + Radii[i], "座位净距 " + str(i) + " " + str(item[0]))
	record("野餐座位 " + str(seats))
	check(await click_button("坐一会儿"), "返回亭内")
	tick(10)
	tap(KEY_ESCAPE)
	tick(10)
	check(sim.days.river.party.is_empty() and game.ui.page == "", "收布后正常行走")
	roundtrip("野餐结束")
	end()

func run() -> void:
	var env := OS.get_user_data_dir().replace("\\", "/")
	if DisplayServer.get_name() != "headless" or not "/builds/verify/agent-review-map/" in env:
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var name := "scan" if "--scan" in args else "home" if "--home" in args else "walk"
	if "--activities" in args:
		name = "activities"
	if "--shore" in args:
		name = "shore"
	if "--stalls" in args:
		name = "stalls"
	if "--target" in args:
		name = "target"
	if "--manual" in args:
		name = "manual"
	report = FileAccess.open(OUT + name + ".txt", FileAccess.WRITE)
	if not report or not start():
		quit(2)
		return
	scan()
	if "--activities" in args:
		await activities()
	elif "--shore" in args:
		shore()
	elif "--stalls" in args:
		stalls()
	elif "--target" in args:
		await targeted()
	elif "--manual" in args:
		manual()
	elif "--scan" not in args:
		await home()
		if "--home" not in args:
			await bank()
	report.flush()
	print("BANK checks=", checks, " failures=", failures, " routes=", segments, " frames=", frames, " samples=", samples, " fixtures=", fixture_count, " close_routes=", warning_count)
	report.close()
	game.music.finish()
	game.chatter.silence()
	game.eve.sound.stop_all()
	await create_timer(0.18, true, false, true).timeout
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
