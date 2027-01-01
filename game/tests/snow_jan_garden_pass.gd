extends SceneTree
## 静雪花园拱门左前方与街角空地独立通行基线（无头，真实 game._process + 按键）。
## 仅诊断记录，不修改生产代码；同一脚本可复跑改版并对照坐标、树号与阻挡点。

const Life := preload("res://snow_street/life.tscn")
const Trees := preload("res://snow_street/library/spruces.res")
const Spacing := preload("res://snow_street/party_spacing.gd")
const Sim := preload("res://snow_street/life_state.gd")

const TARGET_ID := "ridgeFir24#193"
const TARGET_ROOT := Vector2(49.05, -36.97)
const TARGET_CROWN := 1.61
const STEP := 1.0 / 30.0

var checks := 0
var failures := 0
var game
var sim
var held: Dictionary = {}
var report: Array[String] = []
var min_party_crown := INF
var min_party_label := ""
var min_target_crown := INF
var min_target_label := ""
var min_target_body := INF
var min_target_body_label := ""
var min_leaving_body := INF
var min_leaving_label := ""
var restricted: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	var state := "PASS" if ok else "FAIL"
	if not ok:
		failures += 1
	report.append(state + " " + label)
	print(state + " ", label)


func key(code: Key, down: bool) -> void:
	if down:
		held[code] = true
		if code not in [KEY_SHIFT, KEY_Q, KEY_E, KEY_X, KEY_Z]:
			var event_press := InputEventKey.new()
			event_press.keycode = code
			event_press.pressed = true
			root.push_input(event_press, true)
	else:
		held.erase(code)
	var event_release := InputEventKey.new()
	event_release.keycode = code
	event_release.pressed = false
	root.push_input(event_release, true)


func hold(codes: Array, seconds: float) -> void:
	for code: Key in codes:
		held[code] = true
		if code not in [KEY_SHIFT, KEY_Q, KEY_E, KEY_X, KEY_Z]:
			var event_press := InputEventKey.new()
			event_press.keycode = code
			event_press.pressed = true
			root.push_input(event_press, true)
	var frames := int(round(seconds / STEP))
	for frame in frames:
		game._process(STEP)
		if frame % 6 == 0:
			_record(str(codes), frame)
			track_clearance("TRACE " + str(codes) + " f=" + str(frame))
	for code: Key in codes:
		held.erase(code)
		var event_release := InputEventKey.new()
		event_release.keycode = code
		event_release.pressed = false
		root.push_input(event_release, true)
	game._process(STEP)


func settle(seconds: float) -> void:
	for frame in int(round(seconds / STEP)):
		game._process(STEP)


func snapshot() -> Dictionary:
	var party: Array = []
	for i in 5:
		var person: Dictionary = sim.people[i]
		party.append({"zone": int(person.zone), "p": Vector2(person.p), "moving": bool(person.moving)})
	return {
		"yaw": game.yaw,
		"selected": int(sim.selected),
		"party": party,
		"paused": bool(game.paused),
		"title": bool(game.title.active),
		"welcome": bool(game.welcome.active),
	}


func _record(tag: String, frame: int) -> void:
	var leader: Dictionary = sim.people[sim.selected]
	var p: Vector2 = leader.p
	var nearest := INF
	var nearest_id := ""
	for id: String in site_map.keys():
		var row: Array = site_map[id]
		var d: Vector2 = p - Vector2(row[0], row[2])
		var clearance := d.length() - float(row[1])
		if clearance < nearest:
			nearest = clearance
			nearest_id = id
	var flag := ""
	if nearest < .15:
		flag = " CROWN_NEAR=" + nearest_id
	if not sim.nav.allows(0, p) or int(sim.people[sim.selected].zone) != 0:
		flag += " NAV_BLOCKED"
	print("TRACE ", tag, " f=", frame, " yaw=", snappedf(game.yaw, .01),
		" leader=(", snappedf(p.x, .02), ",", snappedf(p.y, .02), ") zone=", leader.zone,
		" crown_gap=", snappedf(nearest, .02), flag)


func track_clearance(label: String) -> void:
	var leaving := "place→leg" in label
	for i in 5:
		var person: Dictionary = sim.people[i]
		var p: Vector2 = person.p
		for id: String in site_map.keys():
			var row: Array = site_map[id]
			var center := Vector2(row[0], row[2])
			var crown := float(row[1])
			var gap: float = p.distance_to(center) - crown - Spacing.RADIUS[i]
			if gap < min_party_crown:
				min_party_crown = gap
				min_party_label = label + " " + sim.HEROES[i] + " " + id
			if id == TARGET_ID:
				var target_gap: float = p.distance_to(center) - crown
				if target_gap < min_target_crown:
					min_target_crown = target_gap
					min_target_label = label + " " + sim.HEROES[i]
				var body_gap: float = p.distance_to(center) - .25 - Spacing.RADIUS[i]
				if body_gap < min_target_body:
					min_target_body = body_gap
					min_target_body_label = label + " " + sim.HEROES[i]
				if leaving and body_gap < min_leaving_body:
					min_leaving_body = body_gap
					min_leaving_label = label + " " + sim.HEROES[i]


var site_map: Dictionary = {}


func tree_report() -> void:
	var sites: Dictionary = Trees.get_meta("sites", {})
	var target: Array = sites.get(TARGET_ID, [])
	print("TREE_TARGET ", TARGET_ID, " present=", (not target.is_empty()),
		" root=", (target[0] if not target.is_empty() else null))
	check(not target.is_empty(), "原树号 " + TARGET_ID + " 在雪杉点位表内")
	var target_root := TARGET_ROOT
	if not target.is_empty():
		var root: Vector3 = target[0]
		target_root = Vector2(root.x, root.z)
		check(target_root.distance_to(TARGET_ROOT) < .01,
			"原树根保持 x=49.05 z=-36.97，当前 %s" % str(target_root))
		check(absf(float(target[1]) - TARGET_CROWN) < .05,
			"原树冠半径保持约 1.61，当前 %.3f" % float(target[1]))
		print("TREE_PARAMS crown=", target[1], " height=", target[2], " layer=", target[3],
			" type=", target[4], " species=", target[5])
	for id: String in sites.keys():
		var row: Array = sites[id]
		var root: Vector3 = row[0]
		var p := Vector2(root.x, root.z)
		if p.distance_to(target_root) <= 20.0:
			site_map[id] = [p.x, float(row[1]), p.y, row[3], row[4], row[2], row[5]]
	var near: Array = []
	for id: String in site_map.keys():
		var row: Array = site_map[id]
		var d := Vector2(row[0], row[2]).distance_to(target_root)
		near.append([snappedf(d, .02), id, row[0], row[2], row[1], row[3], row[4], row[5], row[6]])
	near.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	for row in near.slice(0, 20):
		print("TREE_NEAR d=", row[0], " id=", row[1], " x=", row[2], " z=", row[3],
			" crown=", row[4], " height=", row[7], " layer=", row[5], " type=", row[6], " species=", row[8])
	var walk = sim.nav
	var blocked: Array = []
	var crown_hits: Array = []
	for zi in range(-60, -20):
		var z := float(zi) * .25
		for xi in range(140, 240):
			var x := float(xi) * .25
			var p := Vector2(x, z)
			var allows: bool = walk.allows(0, p)
			var tree_clear := INF
			var tree_id := ""
			for id: String in site_map.keys():
				var row: Array = site_map[id]
				var gap := p.distance_to(Vector2(row[0], row[2])) - float(row[1])
				if gap < tree_clear:
					tree_clear = gap
					tree_id = id
			if allows and tree_clear < .25:
				crown_hits.append([snappedf(x, .2), snappedf(z, .2), tree_id, snappedf(tree_clear, .2)])
			if not allows and p.distance_to(target_root) < 6.0:
				blocked.append(p)
	print("TARGET_NAV allows_root=", walk.allows(0, target_root),
		" crown_hits=", crown_hits.size(), " blocked_near_root=", blocked.size())
	for hit in crown_hits.slice(0, 30):
		print("CROWN_HIT x=", hit[0], " z=", hit[1], " id=", hit[2], " gap=", hit[3])
	var stops := [
		["静雪花园原停靠点", Vector2(46.5, -37)],
		["拱门中轴 z=-36.0", Vector2(49.05, -36.0)],
		["树根点", target_root],
		["花园内南侧", Vector2(46.5, -30.0)],
		["街角空地西", Vector2(40.0, -36.9)],
		["商店街拱门南入口", Vector2(46.5, -40.0)],
		["夜市河阶外部", Vector2(55.0, -41.0)],
		["花园东口外", Vector2(61.0, -26.75)],
	]
	for stop: Array in stops:
		var allowed: bool = walk.allows(0, stop[1])
		print("NAV_STOP ", stop[0], " ", stop[1], " allows_zone0=", allowed)
		check(allowed, "合法起点/停靠点 " + stop[0])
	check(walk.allows(0, Vector2(46.5, -37)), "静雪花园原停靠点可走")
	check(crown_hits.is_empty(), "树冠与通行面无重叠（球心到冠边>=0.25m）")
	var routes := [
		["商店街→拱门→树西", Vector2(46.5, -40.0), Vector2(46.5, -37.0)],
		["街角空地→树西", Vector2(40.0, -36.9), Vector2(46.5, -37.0)],
		["拱门→花园内南侧", Vector2(46.5, -37.0), Vector2(46.5, -30.0)],
		["夜市河阶→拱门", Vector2(55.0, -41.0), Vector2(46.5, -40.0)],
		["花园东口→树旁", Vector2(61.0, -26.75), Vector2(46.5, -37.0)],
	]
	for route: Array in routes:
		var open: bool = walk.clear(0, route[1], route[2])
		print("NAV_ROUTE ", route[0], " clear=", open,
			" (诊断：直线穿墙不等于路线不通)")
	print("NAV_GRID2 x=34..56 step=.5 z=-42..-32 step=.5; #=blocked O=target-crown .=open")
	for zi in range(-84, -63):
		var z := float(zi) * .5
		var line := ""
		for xi in range(68, 113):
			var x := float(xi) * .5
			var p := Vector2(x, z)
			var symbol := "#" if not walk.allows(0, p) else "."
			for id: String in site_map.keys():
				var row: Array = site_map[id]
				if p.distance_to(Vector2(row[0], row[2])) < float(row[1]):
					symbol = "O" if id == TARGET_ID else "o"
					break
			line += symbol
		print("z%5.1f %s" % [z, line])
	print("NAV_GRID x=38..60 step=.5 z=-42..-28 step=.5; #=blocked O=target-crown .=open")
	for zi in range(-84, -55):
		var z := float(zi) * .5
		var line := ""
		for xi in range(76, 121):
			var x := float(xi) * .5
			var p := Vector2(x, z)
			var symbol := "#" if not walk.allows(0, p) else "."
			for id: String in site_map.keys():
				var row: Array = site_map[id]
				if p.distance_to(Vector2(row[0], row[2])) < float(row[1]):
					symbol = "O" if id == TARGET_ID else "o"
					break
			line += symbol
		print("z%5.1f %s" % [z, line])


func leg(label: String, goal: Vector2, yaw: float, codes: Array, seconds: float,
		allow_partial := false) -> void:
	var start: Vector2 = sim.people[sim.selected].p
	game.yaw = yaw
	settle(.1)
	var start_legal: bool = sim.nav.allows(0, start) and int(sim.people[sim.selected].zone) == 0
	var goal_legal: bool = sim.nav.allows(0, goal)
	hold(codes, seconds)
	var finish: Vector2 = sim.people[sim.selected].p
	var dist_start := start.distance_to(goal)
	var dist_finish := finish.distance_to(goal)
	var line_clear: bool = sim.nav.clear(0, start, finish)
	var all_legal := true
	for i in 5:
		var person: Dictionary = sim.people[i]
		all_legal = all_legal and int(person.zone) == 0 and sim.nav.allows(0, person.p)
	print("LEG ", label, " yaw=", snappedf(yaw, .2), " keys=", str(codes), " t=", seconds,
		" start=(", snappedf(start.x, .02), ",", snappedf(start.y, .02), ")",
		" end=(", snappedf(finish.x, .02), ",", snappedf(finish.y, .02), ")",
		" goal=(", goal.x, ",", goal.y, ") goal_gap=", snappedf(dist_finish, .02),
		" start_legal=", start_legal, " goal_legal=", goal_legal,
		" line_clear=", line_clear, " legal=", all_legal)
	if dist_finish < dist_start:
		track_clearance(label + " place→leg")
	check(start_legal and goal_legal, label + " 起点与到达点合法")
	check(all_legal and line_clear, label + " 实走合法且无穿墙/瞬移")
	check(dist_finish < dist_start - 1.0 or start.distance_to(finish) > 1.0, label + " 实际前进")


func restricted_leg(label: String, start: Vector2, goal: Vector2, yaw: float,
		codes: Array, seconds: float) -> void:
	var line_clear: bool = sim.nav.clear(0, start, goal)
	for i in 5:
		sim.people[i].zone = 0
		sim.people[i].p = start + Sim.LINE[i]
		sim.people[i].tasks.clear()
		sim.people[i].path = PackedVector2Array()
		sim.people[i].busy = ""
		sim.people[i].remaining = 0.
	settle(.1)
	var before: Vector2 = sim.people[sim.selected].p
	game.yaw = yaw
	hold(codes, seconds)
	var after: Vector2 = sim.people[sim.selected].p
	var legal := true
	for i in 5:
		legal = legal and int(sim.people[i].zone) == 0 and sim.nav.allows(0, sim.people[i].p)
	track_clearance("RESTRICTED " + label)
	print("RESTRICTED ", label, " start=", before, " end=", after,
		" wall_line_clear=", line_clear, " legal=", legal,
		" goal_distance=", snappedf(after.distance_to(goal), .02))
	restricted.append(label + " 起点=" + str(start) + " 向=" + str(goal) +
		" 按键=" + str(codes) + " 实停=" + str(after) + " 直线穿墙=" + str(not line_clear))
	check(not line_clear, label + " 墙体负例：直线确实被阻挡")
	check(legal, label + " 撞墙后仍留在合法通行面，不得穿墙")
	check(after.distance_to(start) <= .05 or after.distance_to(goal) > .5,
		label + " 未穿过墙体到达对面")


func place(label: String, p: Vector2) -> bool:
	var ok := true
	for i in 5:
		var candidate: Vector2 = p + Sim.LINE[i]
		if not sim.nav.allows(0, candidate):
			ok = false
	if not ok:
		gather(p)
		for i in 5:
			if not sim.nav.allows(0, sim.people[i].p):
				ok = false
		print("PLACE_GATHER ", label, " legal=", ok, " leader=", sim.people[0].p)
	for i in 5:
		sim.people[i].zone = 0
		sim.people[i].p = p + Sim.LINE[i]
	settle(.2)
	print("PLACE ", label, " center=", p, " legal=", ok,
		" leader=", sim.people[0].p)
	check(ok, "整队站位合法 " + label)
	return ok


func gather(p: Vector2) -> void:
	var offsets := [Vector2.ZERO, Vector2(-1.15, 0), Vector2(1.15, 0),
		Vector2(0, -1.15), Vector2(0, 1.15), Vector2(-1.6, .35), Vector2(1.6, .35),
		Vector2(0, -1.6), Vector2(0, 1.6)]
	for i in 5:
		if sim.nav.allows(0, p + Sim.LINE[i]):
			sim.people[i].p = p + Sim.LINE[i]
			continue
		for delta: Vector2 in offsets:
			if sim.nav.allows(0, p + delta):
				sim.people[i].p = p + delta
				break


func state_lap(label: String, codes: Array, seconds: float) -> void:
	hold(codes, seconds)
	var snap := snapshot()
	var legal := true
	for person: Dictionary in snap.party:
		legal = legal and int(person.zone) == 0 and sim.nav.allows(0, person.p)
	print("STATE ", label, " ", snap)
	check(legal and not snap.paused and not snap.title and not snap.welcome, label + " 队伍合法、未暂停")


func _run() -> void:
	var user_data := ProjectSettings.globalize_path("user://").replace("\\", "/")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not user_data.contains("builds/verify/jan-garden-pass"):
		printerr("BASELINE_ABORT 需 headless、Dummy 与 builds/verify/jan-garden-pass 隔离目录")
		quit(2)
		return
	var flags := OS.get_cmdline_user_args()
	var baseline := "--baseline" in flags
	game = Life.instantiate()
	root.add_child(game)
	settle(.3)
	game.title.active = false
	game.welcome.active = false
	sim = game.sim
	for i in 5:
		sim.clear(i)
		sim.people[i].tasks.clear()
		sim.people[i].path = PackedVector2Array()
		sim.people[i].busy = ""
		sim.people[i].remaining = 0.
	sim.meeting = false
	sim.story = 0.
	sim.pace = 1.
	sim.manual = true
	game.ui.visible = false
	print("GARDEN_PASS_MODE ", "baseline" if baseline else "candidate",
		" godot=", Engine.get_version_info()["string"], " user=", user_data)
	tree_report()

	# 1. 商店街→拱门→园内往返，停步触发沿路跟随。
	place("A0 商店街南入口", Vector2(46.5, -40.0))
	leg("A1 从商店街按 W 向北入园", Vector2(46.5, -37.0), 0., [KEY_W], 1.2, true)
	state_lap("A2 松键停下", [], .4)
	leg("A3 停步后按 S 向南折返", Vector2(46.5, -40.0), 0., [KEY_S], 1.2, true)
	leg("A4 按 W 复走拱门到原树西", Vector2(46.5, -37.0), 0., [KEY_W], 1.2, true)
	leg("A5 按 D 贴近树冠西侧", Vector2(49.05, -37.0), 0., [KEY_D], .6, true)
	leg("A6 按 A 退回拱门中轴", Vector2(46.5, -37.0), 0., [KEY_A], .8, true)
	leg("A7 继续按 W 进园", Vector2(46.5, -31.0), 0., [KEY_W], 1.8, true)
	leg("A8 按 S 沿园内回拱门", Vector2(46.5, -37.0), 0., [KEY_S], 1.8, true)

	# 2. 同段 Shift 跑，检查整队跟随与树冠/地物。
	place("B0 商店街南入口", Vector2(46.5, -40.0))
	leg("B1 Shift+W 跑向拱门", Vector2(46.5, -37.0), 0., [KEY_SHIFT, KEY_W], .8, true)
	game.yaw = 1.2
	settle(.1)
	hold([KEY_Q], .6)
	hold([], .2)
	leg("B2 旋转低机位后 S 折返", Vector2(46.5, -40.0), game.yaw, [KEY_S], .8, true)
	game.yaw = 0.
	settle(.1)

	# 3. 从街角空地（北巷口）西向东逼近拱门左前方，再反向。
	place("C0 街角空地", Vector2(40.0, -36.9))
	restricted_leg("C1 街角空地按 D 向东撞竖墙", Vector2(40.0, -36.9),
		Vector2(46.5, -37.0), 0., [KEY_D], 1.4)
	leg("C2 按 A 向西折返", Vector2(36.5, -36.9), 0., [KEY_A], 1.4)

	# 4. 从夜市河阶/桥坡方向（东）向西进入拱门，再掉头。
	place("D0 夜市河阶外", Vector2(55.0, -41.0))
	leg("D1 东侧河阶按 A 向西", Vector2(46.5, -40.0), 0., [KEY_A], 1.8, true)
	leg("D2 按 D 向东折返", Vector2(55.0, -41.0), 0., [KEY_D], 1.8, true)
	place("D3 花园东口", Vector2(61.0, -26.75))
	leg("D4 花园东口按 A 向西探树旁", Vector2(51.0, -35.0), 0., [KEY_A], 2.0, true)
	leg("D5 按 D 退回东口", Vector2(61.0, -26.75), 0., [KEY_D], 2.0, true)

	# 5. 拱门相向与街角空地按 1/5 切换单人、整队领队。
	key(KEY_5, true)
	key(KEY_5, false)
	settle(.1)
	check(int(sim.selected) == 4, "按 5 切到单人领队 Yesbi")
	place("E0 拱门南侧", Vector2(46.5, -40.0))
	leg("E1 单人按 W 向北", Vector2(46.5, -37.0), 0., [KEY_W], 1.0, true)
	key(KEY_1, true)
	key(KEY_1, false)
	settle(.1)
	check(int(sim.selected) == 0, "按 1 切回五人领队 Nobi")
	leg("E2 整队按 S 向南", Vector2(46.5, -40.0), 0., [KEY_S], 1.0, true)

	# 6. 街角空地至少三处取证点：北巷西角、拱门西南外侧、花园东北外侧。
	var corners := [
		["J1 北巷西角(40,-36.9)", Vector2(40.0, -36.9), Vector2(36.5, -36.9), [KEY_A]],
		["J2 拱门正南(46.5,-39.0)", Vector2(46.5, -39.0), Vector2(46.5, -36.0), [KEY_W]],
		["J3 街角空地东北(42.0,-39.5)", Vector2(42.0, -39.5), Vector2(46.0, -39.5), [KEY_D]],
	]
	for item: Array in corners:
		var start: Vector2 = item[1]
		place(str(item[0]) + " 站位", start)
		leg(str(item[0]) + " 实走", item[2], 0., item[3], 1.1, true)
		leg(str(item[0]) + " 原路折返", start, 0.,
			[KEY_D if item[3][0] == KEY_A else (KEY_S if item[3][0] == KEY_W else KEY_A)], 1.1, true)

	print("CLEARANCE min_party_crown=", snappedf(min_party_crown, .03),
		" (", min_party_label, ")")
	print("CLEARANCE min_target_crown=", snappedf(min_target_crown, .03),
		" (", min_target_label, ")")
	print("CLEARANCE min_target_trunk_plus_body=", snappedf(min_target_body, .03),
		" (", min_target_body_label, ")")
	print("CLEARANCE min_leaving_body=", snappedf(min_leaving_body, .03),
		" (", min_leaving_label, ")")
	check(min_party_crown > -.12, "全队实走未穿入任一树冠（身体半径+12cm容差）")
	check(min_target_body > -.12, "全队实走未穿入 ridgeFir24#193 树干（0.25m+身体半径）")
	check(min_leaving_body > -.12, "切换站位与起步过渡未穿入 ridgeFir24#193 树干")
	for line in restricted:
		print("RESTRICTED_RECORD ", line)
	print("EVIDENCE 隔离截图=未测 程序覆盖=已测 独立实走=仅无头模拟 真机=未测")

	print("SUMMARY baseline=", baseline, " checks=", checks, " failures=", failures)
	for line in report:
		if line.begins_with("FAIL"):
			print("RECHECK ", line)
	quit(1 if failures > 0 else 0)
