extends SceneTree
## GLM 隔离实拍：听雪亭、电玩城窗栽、入口错落与前庭灯树定向环境基线。
const Life := preload("res://snow_street/life.tscn")
const Wishes := preload("res://snow_street/snow_wishes.gd")
const Cycle := preload("res://snow_street/cycle.gd")
const LEGACY_FAR_PAIRS: Array = [
	["ridgeFir24#93", "ridgeFir24#232"], ["ridgeFir24#133", "ridgeFir24#140"],
	["ridgeFir24#165", "ridgeFir24#172"], ["ridgeFir24#227", "ridgeFir24#233"],
	["ridgeFir24#152", "ridgeFir24#197"], ["ridgeFir24#134", "ridgeFir24#239"],
	["ridgeFir24#140", "ridgeFir24#202"], ["ridgeFir24#111", "ridgeFir24#230"],
	["ridgeFir24#127", "ridgeFir24#161"], ["ridgeFir24#133", "ridgeFir24#202"],
	["ridgeFir24#89", "ridgeFir24#158"], ["snowCedar#15", "ridgeFir24#158"],
	["ridgeFir24#227", "ridgeFir24#255"], ["ridgeFir24#148", "ridgeFir24#195"],
	["ridgeFir24#136", "ridgeFir24#201"], ["ridgeFir24#95", "ridgeFir24#104"],
]

var game
var sim
var sites := {}
var folder := ""
var photos := 0
var failures := 0
var field_checks := 0
var field_mode := false
var route_file: FileAccess
var route_samples := 0
var input_photos := 0
var direct_photos := 0
var state_photos := 0
var input_seconds := 0.0
var field_meshes: Array = []
var yard_mode := ""
var yard_checks := 0
var try_mode := false
var art_mode := false
var hearth_mode := false
var tableware_mode := false
var decor_mode := false
var art_notes: Array[String] = []


func verify(ok: bool, label: String) -> void:
	checks_guard()
	if not ok:
		printerr("FAIL " + label)
		failures += 1


func checks_guard() -> void:
	if field_mode:
		field_checks += 1


func capture(label: String) -> bool:
	if game.ui.visible:
		game.ui.render()
	for i in 3:
		await RenderingServer.frame_post_draw
	var picture: Image = root.get_texture().get_image()
	verify(picture != null and not picture.is_empty(), label + " 没有画面")
	if picture == null or picture.is_empty():
		return false
	var saved: bool = picture.save_png(folder + label + ".png") == OK
	verify(saved, "写入 " + label)
	if not saved:
		return false
	var mean := 0.0
	for x in 32:
		for y in 20:
			mean += picture.get_pixel(x * picture.get_width() / 32,
					y * picture.get_height() / 20).get_luminance() / 640.0
	verify(mean > .015 and mean < .988, "画面亮度 " + label)
	print("SPRUCE_SHOT ", label, " ", picture.get_size(), " mean=", snappedf(mean, .01))
	photos += 1
	return true


func field_check(ok: bool, label: String, detail := "") -> void:
	field_checks += 1
	if not ok:
		failures += 1
		printerr("FAIL FIELD " + label + ((" [" + detail + "]") if detail != "" else ""))


func field_record(mode: String, phase: String, keys: String, note := "") -> void:
	if route_file == null:
		return
	var a: Dictionary = sim.actor()
	var ground: float = sim.nav.ground(a.zone, a.p)
	var feet: Vector3 = sim.at(sim.selected)
	var worst_ground := 0.0
	var visible_models := 0
	var frustum_models := 0
	for i in 5:
		var person: Dictionary = sim.people[i]
		var expected: float = sim.nav.ground(person.zone, person.p)
		worst_ground = maxf(worst_ground, absf(sim.at(i).y - expected))
		if game.art.models[i].visible:
			visible_models += 1
		var head: Vector3 = game.art.models[i].global_position \
				+ Vector3.UP * (.72 * 1.0)
		if game.camera.is_position_in_frustum(head):
			frustum_models += 1
	var mesh_nodes := 0
	var mesh_instances := 0
	for node: MultiMeshInstance3D in field_meshes:
		if node.visible and node.multimesh != null:
			mesh_nodes += 1
			mesh_instances += node.multimesh.visible_instance_count
	var cells := PackedStringArray([
		str(Time.get_ticks_msec()), phase, mode, keys,
		"%.3f" % a.p.x, "%.3f" % a.p.y,
		"%.3f" % feet.y, "%.3f" % ground, "%.3f" % worst_ground,
		"%.2f" % game.camera.global_position.x,
		"%.2f" % game.camera.global_position.y,
		"%.2f" % game.camera.global_position.z,
		"%.1f" % Performance.get_monitor(Performance.TIME_FPS),
		str(RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
		str(RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)),
		str(mesh_nodes), str(mesh_instances), str(visible_models),
		str(frustum_models), sim.clock_text(), note,
	])
	route_file.store_line("\t".join(cells))
	route_file.flush()
	route_samples += 1


func field_settle(frames := 2) -> void:
	for i in frames:
		await process_frame


func field_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event, true)


func field_release_all() -> void:
	for code: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]:
		field_key(code, false)


func field_photo(label: String, mode: String, note := "") -> void:
	var saved: bool = await capture(label)
	if saved:
		if mode == "actual-input":
			input_photos += 1
		elif mode == "direct":
			direct_photos += 1
		elif mode == "script-state":
			state_photos += 1
	else:
		field_check(false, "现场截图保存 " + label)
	field_record(mode, label, "photo", note)


func field_place(point: Vector2, label: String) -> void:
	var goal: Vector2 = point if sim.nav.allows(0, point) else sim.nav.point(0, point, 1.25)
	field_check(goal.is_finite() and sim.nav.allows(0, goal),
			"实走起点可落脚 " + label, str(goal))
	if not goal.is_finite() or not sim.nav.allows(0, goal):
		return
	for i in 5:
		sim.clear(i)
		var p: Vector2 = sim.position_for(0, goal, i)
		field_check(sim.nav.allows(0, p), "实走队伍落脚 " + label + " #" + str(i), str(p))
		var person: Dictionary = sim.people[i]
		person.zone = 0
		person.p = p
		person.stair = -1.0
		person.busy = ""
		person.tasks = []
		person.path = PackedVector2Array()
	sim.selected = 0
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.manual = false
	sim.history.clear()
	game.last_zone = -1
	game.tracked = Vector3.INF
	game.tail = 0.0
	game.reset_camera()
	game._update_view()
	await field_settle(5)
	field_record("direct", label, "setup", "start=" + str(goal))


func field_time(minutes: int, label: String, note := "") -> void:
	sim.minutes = float(minutes)
	game.dusk = -1.0
	game.flurries = -1.0
	game._update_view()
	await field_settle(5)
	field_record("script-state", label, "time", note + " clock=" + sim.clock_text())
	await field_photo("Field-Time-" + label, "script-state", note)


func field_visible(label: String) -> void:
	for i in 5:
		field_check(game.art.models[i].visible and game.art.shadows[i].visible,
				"队伍角色可见 " + label + " #" + str(i))
	var selected_head: Vector3 = game.art.models[0].global_position + Vector3.UP * .72
	field_check(game.camera.is_position_in_frustum(selected_head),
			"领队保留在默认跟拍画面 " + label)
	field_check(not game.camera.is_position_behind(selected_head),
			"领队不在镜头后方 " + label)


func yard_check(ok: bool, label: String, detail := "") -> void:
	yard_checks += 1
	if not ok:
		failures += 1
		printerr("FAIL YARD " + label + ((" [" + detail + "]") if detail != "" else ""))
	else:
		print("YARD_OK " + label + ((" [" + detail + "]") if detail != "" else ""))


func field_walk(label: String, code: Key, target: float, axis_x: bool,
		max_seconds := 10.0) -> bool:
	var started_msec := Time.get_ticks_msec()
	var start: Vector2 = sim.actor().p
	field_key(code, true)
	await field_settle(1)
	field_check(game.held.has(code), "实际按键进入移动状态 " + label, str(code))
	field_record("actual-input", label, String.chr(int(code)), "press")
	var reached := false
	var frames := 0
	while Time.get_ticks_msec() - started_msec < int(max_seconds * 1000.0):
		await process_frame
		frames += 1
		if frames % 4 == 1:
			field_record("actual-input", label, String.chr(int(code)), "moving")
		var p: Vector2 = sim.actor().p
		reached = (p.x >= target) if axis_x and code == KEY_D \
				else ((p.x <= target) if axis_x and code == KEY_A \
				else ((p.y >= target) if code == KEY_S else (p.y <= target)))
		if reached:
			break
	field_key(code, false)
	await field_settle(2)
	input_seconds += float(Time.get_ticks_msec() - started_msec) / 1000.0
	var moved: float = sim.actor().p.distance_to(start)
	field_record("actual-input", label, String.chr(int(code)),
			"release moved=%.3f reached=%s" % [moved, str(reached)])
	field_check(game.held.is_empty(), "按键全部释放 " + label, str(game.held.keys()))
	field_check(reached, "实际输入到达 " + label,
			"target=%s p=%s moved=%.3f" % [str(target), str(sim.actor().p), moved])
	if not reached:
		await field_photo("Field-Blocked-" + label, "actual-input", "timeout")
	else:
		await field_photo("Field-Input-" + label, "actual-input", "reached")
	field_visible(label)
	return reached


func field_team_round(label: String) -> void:
	var before: Array[Vector3] = []
	for i in 5:
		before.append(sim.at(i))
	await field_walk(label + "-up-east", KEY_D, 68.35, true, 12.0)
	var midpoints: Array[Vector3] = []
	for i in 5:
		midpoints.append(sim.at(i))
		var moved: float = sim.at(i).distance_to(before[i])
		field_check(moved > .8, "五人实走上行随队 " + label + " #" + str(i), "%.3f" % moved)
	await field_orientations(label + "-up-fixed", "河阶上行终点")
	await field_walk(label + "-down-west", KEY_A, 57.55, true, 12.0)
	for i in 5:
		var moved: float = sim.at(i).distance_to(midpoints[i])
		field_check(moved > .8, "五人实走下行随队 " + label + " #" + str(i), "%.3f" % moved)
	await field_orientations(label + "-down-fixed", "河阶下行终点")


func field_orientations(label: String, note := "") -> void:
	for item: Array in [[0.0, "south"], [PI * .5, "east"], [PI, "north"], [PI * 1.5, "west"]]:
		var angle: float = item[0]
		var heading: String = item[1]
		game.reset_camera()
		game.yaw = angle
		game._update_view()
		await field_settle(4)
		var camera: Vector3 = game.camera.position
		var detail := "yaw=%.3f camera=%s " % [angle, str(camera)] + note
		await field_photo("Field-Fixed-" + label + "-" + heading, "direct", detail)
	game.reset_camera()
	await field_settle(4)


func field_setup() -> void:
	game.set_process(false)
	game.tick(0.0)
	sim = game.sim
	sites = load("res://snow_street/library/spruces.res").get_meta("sites", {})
	field_meshes = game.find_children("*", "MultiMeshInstance3D", true, false)
	sim.days.tale.key = "end"
	sim.date = 25
	sim.tree_on = true
	game.tale.complete()
	sim.pace = 1.0
	sim.selected = 0
	sim.teams = [[0, 1, 2, 3, 4]]
	for i in 5:
		sim.people[i].auto = false
	game.ui.motion_off = false
	game.ui.show()
	game.ui.page = ""
	game.north.active = ""
	route_file = FileAccess.open(folder + "FIELD_ROUTE.tsv", FileAccess.WRITE)
	field_check(route_file != null, "路线记录可写", folder + "FIELD_ROUTE.tsv")
	if route_file != null:
		route_file.store_line("\t".join(PackedStringArray([
			"msec", "phase", "mode", "keys", "x", "z", "foot_y", "ground_y",
			"worst_ground_delta", "camera_x", "camera_y", "camera_z", "fps",
			"draw_calls", "primitives", "visible_multimesh_nodes",
			"visible_multimesh_instances", "visible_models", "models_in_frustum",
			"clock", "note",
		])))
	game.set_process(true)
	await field_settle(6)
	field_check(game.ui.phone, "横屏触控预览开启")
	field_check(game.ui.touch.actions != null, "触控 HUD 已安装")
	field_check(root.size.x > root.size.y, "画面为横屏", str(root.size))
	field_check(sim.teams.size() == 1 and sim.teams[0].size() == 5, "五人同队")
	field_check(not game.tale.guiding(), "剧情不接管输入")
	field_check(game.sim.story <= 0.0, "自由生活状态")
	field_check(game.camera.projection == Camera3D.PROJECTION_PERSPECTIVE,
			"玩家默认透视跟拍")
	field_check(not game.oblique and not game.bird, "未切俯视或鸟瞰")


func field_run() -> void:
	await field_setup()
	await field_time(13 * 60 + 20, "AfterLunch", "午饭后起始")

	await field_place(Vector2(10.5, 17.5), "front-start")
	await field_photo("Field-Direct-FrontYard-Before", "direct", "C85/C86 观感")
	await field_walk("front-yard-west", KEY_A, 9.5, true, 8.0)
	await field_walk("front-yard-south", KEY_S, 18.5, false, 8.0)
	await field_walk("front-yard-east", KEY_D, 11.4, true, 8.0)

	await field_place(Vector2(46.5, -37.0), "quiet-garden")
	await field_photo("Field-Direct-QuietGarden", "direct", "静雪花园坡边")
	await field_walk("quiet-garden-south", KEY_S, -33.2, false, 8.0)
	await field_walk("quiet-garden-west", KEY_A, 45.5, true, 8.0)

	await field_place(Vector2(60.0, -26.75), "river-houses")
	await field_photo("Field-Direct-RiverHouses", "direct", "坡边住宅与树")
	await field_walk("river-houses-west", KEY_A, 54.2, true, 10.0)
	await field_walk("river-houses-east", KEY_D, 65.8, true, 10.0)
	await field_orientations("river-houses-east", "坡边住宅东端")

	await field_time(16 * 60 + 40, "LowSun", "低太阳")
	await field_place(Vector2(57.0, -41.0), "river-stairs-low-sun")
	await field_photo("Field-Direct-RiverStairs-LowSun", "direct", "夜市河阶下方")
	await field_team_round("low-sun-stairs")

	await field_place(Vector2(69.0, 12.0), "riverside")
	await field_photo("Field-Direct-Riverside", "direct", "河滨步道")
	await field_walk("riverside-west", KEY_A, 58.2, true, 10.0)
	await field_walk("riverside-east", KEY_D, 67.8, true, 10.0)

	await field_place(Vector2(47.0, -42.0), "tea-planter")
	await field_photo("Field-Direct-TeaPlanter", "direct", "茶屋花坛与树根")
	await field_walk("tea-planter-south", KEY_S, -44.15, false, 7.0)
	await field_walk("tea-planter-east", KEY_D, 50.7, true, 7.0)
	await field_walk("tea-planter-west", KEY_A, 45.1, true, 7.0)

	await field_time(19 * 60 + 40, "NightMarket", "夜市夜态")
	await field_place(Vector2(8.0, -41.0), "night-market")
	await field_photo("Field-Direct-NightMarket", "direct", "夜市街面")
	await field_walk("night-market-south", KEY_S, -44.2, false, 7.0)
	await field_walk("night-market-west", KEY_A, 4.4, true, 7.0)
	await field_walk("night-market-east", KEY_D, 11.6, true, 7.0)

	await field_place(Vector2(57.0, -41.0), "river-stairs-night")
	await field_team_round("night-market-stairs")
	await field_visible("field-finish")
	_finish_field()


func _finish_field() -> void:
	field_release_all()
	game.set_process(false)
	if route_file != null:
		route_file.flush()
		route_file = null
	var report := FileAccess.open(folder + "FIELD_REPORT.txt", FileAccess.WRITE)
	if report != null:
		report.store_line("mode=actual-input-first")
		report.store_line("route_samples=%d" % route_samples)
		report.store_line("checks=%d failures=%d" % [field_checks, failures])
		report.store_line("photos=%d actual_input=%d direct=%d script_state=%d" % [
			photos, input_photos, direct_photos, state_photos])
		report.store_line("script_movement_photos=0")
		report.store_line("input_seconds=%.3f" % input_seconds)
		report.store_line("camera=default-player-follow")
		report.store_line("touch_preview=landscape-1280x800")
		report.close()
	print("SPRUCE_FIELD samples=", route_samples, " checks=", field_checks,
			" failures=", failures, " input_seconds=", snappedf(input_seconds, .01))
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("SPRUCE_VIEWS ", photos, " photos, ", failures, " failures")
	quit(0 if failures == 0 and photos > 0 else 1)


func art_note(label: String, detail: String) -> void:
	art_notes.append(label + "\t" + detail)


func art_settle(frames := 2) -> void:
	for i in frames:
		await process_frame


func art_tap(code: Key) -> void:
	field_key(code, true)
	await art_settle(1)
	field_key(code, false)
	await art_settle(1)


func art_shot(label: String, detail := "") -> void:
	await capture("Yard-Art-" + label)
	art_note(label, detail)


func art_wait_phase(target, timeout_frames := 120) -> bool:
	var waited := 0
	while game.yard.phase != target and waited < timeout_frames:
		await process_frame
		waited += 1
	return game.yard.phase == target


func art_hold_meter(target: float, note: String, shot: String) -> void:
	var y = game.yard
	field_key(KEY_SPACE, true)
	await art_settle(1)
	var guard := 0
	while y.meter < target and y.phase in [y.Step.BODY, y.Step.HEAD] and guard < 900:
		await process_frame
		guard += 1
	await art_settle(1)
	yard_check(y.meter >= target - .02, "长按推雪到目标刻度 " + note,
			"meter=%.3f frames=%d" % [y.meter, guard])
	art_note(shot + "-meter", "%.3f" % y.meter)
	if shot != "":
		await art_shot(shot, "meter=%.3f" % y.meter)
	field_key(KEY_SPACE, false)
	await art_settle(2)


func yard_art_run() -> void:
	game.set_process(true)
	sim = game.sim
	sim.days.tale.key = "end"
	sim.date = 25
	sim.tree_on = true
	game.tale.complete()
	game.ui.motion_off = false
	game.ui.show()
	game.ui.page = ""
	game.north.active = ""
	sim.pace = 1.
	sim.selected = 0
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.manual = false
	sim.history.clear()
	sim.story = 0.
	sim.meeting = false
	sim.days.night.active = -1
	for i in 5:
		sim.clear(i)
		var person: Dictionary = sim.people[i]
		person.zone = 0
		person.p = game.yard.LANDING[i]
		person.busy = ""
		person.tasks = []
		person.path = PackedVector2Array()
	sim.minutes = 13 * 60 + 20
	game.dusk = -1.
	game.flurries = -1.
	await art_settle(4)
	var y = game.yard
	y.visit()
	yard_check(y.active, "生产入口 visit() 在到齐后直接开局")
	if not y.active:
		await art_shot("Blocked-Entry", "phase=%s" % str(y.phase))
		art_finish()
		return
	var stage = y.stage
	yard_check(y.phase == y.Step.INVITE, "进入邀请阶段")
	yard_check(stage.snowman != null and stage.snowman.visible, "邀请阶段雪人容器可见")
	yard_check(not stage.snowman._left.visible and not stage.snowman._right.visible,
			"邀请阶段空作品无树枝")
	yard_check(not stage.snowman._nose.visible and not stage.snowman._body_trim.visible,
			"邀请阶段空作品无鼻子石扣")
	yard_check(not stage.snowman._smile.visible, "邀请阶段空作品无石子脸")
	await art_settle(8)
	await art_shot("0-Invite-SmallBall", "title=%s" % y.paper._title)
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.BODY, "空格开始滚大雪球")
	await art_settle(3)
	var belly_scale: Vector3 = stage.snowman.belly.global_basis.get_scale()
	yard_check(belly_scale.x < .62, "大雪球从小尺寸起步", str(belly_scale))
	await art_shot("1-Ball-Small", "meter=%.3f" % y.meter)
	await art_hold_meter(.45, "大雪球中段", "2-Ball-Mid")
	yard_check(y.phase == y.Step.BODY, "中段松手未到金色区仍滚大球")
	await art_hold_meter(.84, "大雪球金色区", "3-Ball-Gold")
	yard_check(y.phase == y.Step.HEAD, "金色区松手自动拍实进入小雪球")
	await art_settle(3)
	await art_shot("4-Head-Small", "meter=%.3f" % y.meter)
	await art_hold_meter(.84, "小雪球金色区", "5-Head-Gold")
	yard_check(y.phase == y.Step.STACK, "两球拍实进入叠球")
	yard_check(y.rules.good_count() == 2, "两球都落在金色好球区", str(y.rules.good_count()))
	yard_check(not stage.snowman._left.visible and not stage.snowman._right.visible,
			"叠球阶段树枝尚未出现")
	yard_check(not stage.snowman._smile.visible and not stage.snowman._nose.visible,
			"叠球阶段表情鼻子尚未出现")
	yard_check(not stage.snowman._body_trim.visible
			and not stage.snowman._scarf_nodes[0].visible, "叠球阶段石扣围巾尚未出现")
	await art_settle(3)
	await art_shot("6-Stack-UI", "title=%s" % y.paper._title)
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.LIFT or y.phase == y.Step.LEFT_BRANCH,
			"放上去进入抬起或直接左手", str(y.phase))
	if y.phase == y.Step.LIFT:
		await art_settle(8)
		await art_shot("7-Lift-Mid", "stack动画中段")
	var lifted := await art_wait_phase(y.Step.LEFT_BRANCH)
	yard_check(lifted, "抬起完成进入左手阶段")
	yard_check(not stage.snowman._left.visible, "左手步骤中树枝尚未出现")
	await art_settle(3)
	await art_shot("8-LeftMark", "title=%s" % y.paper._title)
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.RIGHT_BRANCH, "插左树枝后进入右手阶段")
	await art_shot("9-LeftTwig-SlideIn", "左手刚出现")
	yard_check(stage.snowman._left.visible, "左树枝在右手阶段可见")
	yard_check(not stage.snowman._right.visible, "右树枝在右手阶段尚未出现")
	await art_settle(6)
	await art_shot("10-LeftTwig-Set", "title=%s" % y.paper._title)
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.EYES, "插右树枝后进入石子眼阶段")
	await art_shot("11-RightTwig-SlideIn", "右手刚出现")
	yard_check(stage.snowman._right.visible, "右树枝在石子眼阶段可见")
	yard_check(not stage.snowman._smile.visible, "石子眼阶段表情尚未出现")
	await art_settle(6)
	await art_shot("12-BothTwigs", "双树枝")
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.NOSE, "嵌石子后进入鼻子阶段")
	yard_check(stage.snowman._smile.visible, "石子脸在鼻子阶段可见")
	yard_check(not stage.snowman._nose.visible, "鼻子步骤中胡萝卜尚未出现")
	await art_settle(3)
	await art_shot("13-EyesStones-On", "笑石眼睛")
	await art_settle(6)
	await art_shot("14-Nose-Mark", "金圈在鼻子上")
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.STONES, "插胡萝卜后进入石扣阶段")
	await art_shot("15-Carrot-SlideIn", "插鼻子瞬间")
	yard_check(stage.snowman._nose.visible, "胡萝卜在石扣阶段可见")
	await art_settle(6)
	await art_shot("16-Nose-Set", "鼻子落位")
	yard_check(not stage.snowman._body_trim.visible, "石扣步骤中石扣尚未出现")
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.SCARF, "按石扣后进围巾阶段")
	await art_shot("17-Stones-SlideIn", "按上石扣瞬间")
	yard_check(stage.snowman._body_trim.visible, "石扣在围巾阶段可见")
	await art_settle(6)
	await art_shot("18-Stones-Set", "石扣落位")
	yard_check(not stage.snowman._scarf_nodes[0].visible, "围巾步骤中围巾尚未出现")
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.DRESS, "系围巾后进入装扮阶段")
	yard_check(stage.snowman._scarf_nodes[0].visible, "莓果红围巾在装扮阶段可见")
	yard_check(y.outfit == [0, 1, -1], "装扮默认裸头红围巾圆眼睛", str(y.outfit))
	for i in 4:
		yard_check(not stage.snowman._hat_nodes[i].visible, "默认裸头 帽子%d隐藏" % i)
	yard_check(y.paper.primary.text == "就这样啦", "装扮主按钮")
	yard_check(y.paper.scarf.visible and y.paper.face.visible and y.paper.hat.visible,
			"三个换装按钮可见")
	await art_settle(3)
	await art_shot("19-Dress-BareHead", "裸头红围巾圆眼石子脸 帽=-1")
	await art_tap(KEY_E)
	yard_check(y.outfit[2] == 0, "E键换上绒线帽", str(y.outfit))
	yard_check(stage.snowman._hat_nodes[0].visible, "绒线帽可见")
	await art_settle(3)
	await art_shot("20-Dress-Hat0", "旧帽1 绒线帽")
	await art_tap(KEY_E)
	yard_check(y.outfit[2] == 1, "E键换上小鹿角", str(y.outfit))
	await art_settle(3)
	await art_shot("21-Dress-Hat1", "旧帽2 小鹿角")
	var photos_before: int = sim.days.photos.size()
	await art_tap(KEY_SPACE)
	yard_check(y.phase == y.Step.FINISH, "提交进入完成阶段")
	yard_check(not Wishes.current(sim).is_empty(), "提交后写入作品")
	await art_settle(10)
	await art_shot("22-Finish-Scene", "title=%s result=%s" % [y.paper._title, y.result])
	await art_tap(KEY_2)
	var waited := 0
	while waited < 240 and not y.layer.visible:
		await process_frame
		waited += 1
	yard_check(y.layer.visible, "拍照后回到纸签")
	yard_check(sim.days.photos.size() > photos_before, "合影实际写入相册",
			"%d->%d" % [photos_before, sim.days.photos.size()])
	await art_settle(4)
	await art_shot("23-AfterPhoto", "last_flash=%s" % y.last_flash)
	await art_tap(KEY_ESCAPE)
	yard_check(not y.active, "退出回到生活层")
	game.set_process(false)
	sim.minutes = 19 * 60 + 40
	game.dusk = -1.
	game.flurries = -1.
	game._update_view()
	y.stage.display(game, true)
	await art_settle(6)
	yard_check(stage.snowman.visible, "夜态旧作仍在雪堆上")
	yard_check(stage.snowman._night > .5, "夜景材质调暗生效", str(stage.snowman._night))
	var center: Vector3 = Vector3(8., .05, 16.5)
	await art_view("24-Night-Standing-Front", center + Vector3(0., 2., 5.4),
			center + Vector3(0., .75, .5), 47.0, "夜景正面")
	await art_view("25-Night-Standing-Side", center + Vector3(3.4, 1.6, 3.8),
			center + Vector3(0., .7, .2), 49.0, "夜景侧后")
	art_finish()


func art_view(label: String, eye: Vector3, focus: Vector3, fov: float, note: String) -> void:
	game.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	game.camera.position = eye
	game.camera.look_at(focus)
	game.camera.fov = fov
	game.camera.h_offset = 0.
	game.camera.v_offset = 0.
	game.art.paint(eye, 0)
	await art_shot(label, note)
## 试摆实拍：真实触点、鼠标与按键事件经 push_input 走完整输入管线。
func try_push(event: InputEvent) -> void:
	root.push_input(event, true)
	await art_settle(1)


func try_touch(index: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = down
	await try_push(e)


func try_drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	await try_push(e)


func try_mouse(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	await try_push(e)


func try_finish() -> void:
	for line in art_notes:
		print("YARD_TRY_NOTE ", line)
	var file := FileAccess.open(folder + "YARD_TRY_REPORT.txt", FileAccess.WRITE)
	if file != null:
		file.store_line("mode=try-real-input")
		file.store_line("input=real touch/mouse/key events via push_input on isolated desktop")
		for line in art_notes:
			file.store_line(line)
		file.store_line("checks=%d failures=%d photos=%d" % [yard_checks, failures, photos])
		file.close()
	print("YARD_TRY checks=", yard_checks, " failures=", failures, " photos=", photos)
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("SPRUCE_VIEWS ", photos, " photos, ", failures, " failures")
	quit(0 if failures == 0 and photos > 0 and yard_checks > 0 else 1)
func yard_try_run() -> void:
	game.set_process(true)
	sim = game.sim
	sim.days.tale.key = "end"
	sim.date = 25
	sim.tree_on = true
	game.tale.complete()
	game.ui.motion_off = false
	game.ui.show()
	game.ui.page = ""
	game.north.active = ""
	sim.pace = 1.
	sim.selected = 0
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.manual = false
	sim.history.clear()
	sim.story = 0.
	sim.meeting = false
	sim.days.night.active = -1
	for i in 5:
		sim.clear(i)
		var person: Dictionary = sim.people[i]
		person.zone = 0
		person.p = game.yard.LANDING[i]
		person.busy = ""
		person.tasks = []
		person.path = PackedVector2Array()
	sim.minutes = 13 * 60 + 20
	game.dusk = -1.
	game.flurries = -1.
	await art_settle(4)
	var y = game.yard
	var stage = y.stage
	y.visit()
	yard_check(y.active and y.phase == y.Step.INVITE, "试摆实拍进入邀请")
	if not y.active:
		await art_shot("T0-Blocked-Entry", "visit failed")
		await try_finish()
		return
	await art_tap(KEY_SPACE)
	await art_hold_meter(.84, "实拍大球", "")
	await art_hold_meter(.84, "实拍小球", "")
	yard_check(y.phase == y.Step.STACK, "实拍两球就绪")
	await art_tap(KEY_SPACE)
	var lifted := await art_wait_phase(y.Step.LEFT_BRANCH)
	yard_check(lifted, "实拍放上去完成进入左手")
	await art_settle(4)
	var sm = stage.snowman
	var mark_idle: Vector2 = y._mark
	art_note("T1-mark", "%.1f,%.1f r=%.1f" % [mark_idle.x, mark_idle.y, y._radius])
	await art_shot("T1-LeftMark-Idle", "金圈静置")
	await try_touch(0, mark_idle, true)
	var guard := 0
	while not sm._left.visible and guard < 160:
		await process_frame
		guard += 1
	yard_check(sm._left.visible and y.phase == y.Step.LEFT_BRANCH, "按住试摆左枝预览")
	art_note("T2-hold", "frames=%d guide_hidden=%s" % [guard, str(not y.paper._guide.is_finite())])
	await art_settle(2)
	await art_shot("T2-Left-Hold-Preview", "按住试摆左枝")
	await try_drag(0, mark_idle + Vector2(280., 0.))
	await art_settle(3)
	yard_check(not sm._left.visible, "移出金圈预览收回")
	await art_shot("T3-Left-MovedAway", "移出金圈")
	await try_drag(0, mark_idle)
	await art_settle(2)
	yard_check(sm._left.visible, "移回金圈预览恢复")
	await try_touch(0, mark_idle + Vector2(280., 0.), false)
	await art_settle(3)
	yard_check(y.phase == y.Step.LEFT_BRANCH and not sm._left.visible, "圈外松手取消不提交")
	await art_shot("T4-Left-Cancel", "圈外松手取消")
	await try_touch(0, mark_idle, true)
	await art_settle(1)
	await try_touch(0, mark_idle, false)
	await art_settle(3)
	yard_check(y.phase == y.Step.RIGHT_BRANCH and sm._left.visible, "圈内松手提交左枝")
	await art_shot("T5-Left-Committed", "左枝提交")
	await create_timer(.45).timeout
	var btn: Vector2 = y.paper.primary.get_global_rect().get_center()
	await try_mouse(btn, true)
	guard = 0
	while not sm._right.visible and guard < 160:
		await process_frame
		guard += 1
	yard_check(sm._right.visible and y.phase == y.Step.RIGHT_BRANCH, "主按钮按住试摆右枝预览")
	art_note("T6-button-hold", "frames=%d held=primary" % guard)
	await art_settle(2)
	await art_shot("T6-Button-Hold-Preview", "主按钮按住试摆")
	await try_mouse(btn + Vector2(240., 0.), false)
	await art_settle(3)
	yard_check(y.phase == y.Step.RIGHT_BRANCH, "按钮外松手不提交")
	await try_mouse(btn, true)
	await art_settle(2)
	await try_mouse(btn, false)
	await art_settle(3)
	yard_check(y.phase == y.Step.EYES, "按钮松手提交进入石眼")
	await art_shot("T7-Button-Committed", "右枝提交双枝")
	art_note("T8-eyes-mark", "%.1f,%.1f r=%.1f" % [y._mark.x, y._mark.y, y._radius])
	await art_shot("T8-Eyes-Mark-Idle", "石眼金圈静置")
	await try_touch(1, y._mark, true)
	guard = 0
	while not sm._smile.visible and guard < 160:
		await process_frame
		guard += 1
	yard_check(sm._smile.visible, "石眼按住试摆石脸预览")
	await art_settle(2)
	await art_shot("T9-Eyes-Hold-Preview", "按住试摆石脸")
	game.get_window().focus_exited.emit()
	await art_settle(2)
	yard_check(not sm._smile.visible and y.phase == y.Step.EYES, "焦点丢失收回预览")
	await try_touch(1, y._mark, false)
	await art_settle(2)
	yard_check(y.phase == y.Step.EYES, "焦点丢失后残触不提交")
	await art_shot("T10-Eyes-Cancel", "焦点丢失取消")
	game.ui.phone = true
	game.ui.touch.install(game.ui)
	y.close()
	yard_check(not y.active, "切横屏前退出")
	y.visit()
	yard_check(y.active, "横屏重进前院")
	if not y.active:
		await try_finish()
		return
	y.paper.setup(game.ui)
	await art_settle(4)
	await art_tap(KEY_SPACE)
	await art_hold_meter(.84, "横屏大球", "")
	await art_hold_meter(.84, "横屏小球", "")
	yard_check(y.phase == y.Step.STACK, "横屏两球就绪")
	await art_tap(KEY_SPACE)
	var lifted2 := await art_wait_phase(y.Step.LEFT_BRANCH)
	yard_check(lifted2, "横屏放上去完成")
	await art_settle(4)
	yard_check(y._radius > 20., "横屏金圈加大", "r=%.1f" % y._radius)
	var mark_phone: Vector2 = y._mark
	await try_touch(2, mark_phone, true)
	guard = 0
	while not sm._left.visible and guard < 160:
		await process_frame
		guard += 1
	yard_check(sm._left.visible, "横屏触点按住试摆左枝")
	await art_settle(2)
	await art_shot("T11-Phone-Hold-Preview", "横屏触点按住试摆")
	await try_touch(2, mark_phone, false)
	await art_settle(3)
	yard_check(y.phase == y.Step.RIGHT_BRANCH, "横屏松手提交")
	await art_shot("T12-Phone-Committed", "横屏提交")
	for b in [y.paper.primary, y.paper.secondary, y.paper.extra, y.paper.leave]:
		if b != null and b.visible and b.text != "":
			yard_check(b.size.x + .5 >= b.get_minimum_size().x, "按钮文字完整 " + b.text,
				"size=%.1f min=%.1f" % [b.size.x, b.get_minimum_size().x])
	game.ui.phone = false
	await try_finish()



func art_finish() -> void:
	for line in art_notes:
		print("YARD_ART_NOTE ", line)
	var file := FileAccess.open(folder + "YARD_ART_REPORT.txt", FileAccess.WRITE)
	if file != null:
		file.store_line("mode=art-real-input")
		file.store_line("input=real key events via push_input: space/2/E/escape")
		for line in art_notes:
			file.store_line(line)
		file.store_line("checks=%d failures=%d photos=%d" % [yard_checks, failures, photos])
		file.close()
	print("YARD_ART checks=", yard_checks, " failures=", failures, " photos=", photos)
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("SPRUCE_VIEWS ", photos, " photos, ", failures, " failures")
	quit(0 if failures == 0 and photos > 0 and yard_checks > 0 else 1)


func view(label: String, eye: Vector3, focus: Vector3, fov := 49.0) -> void:
	game.camera.position = eye
	game.camera.look_at(focus)
	game.camera.fov = fov
	game.camera.h_offset = 0.0
	game.art.paint(eye, sim.actor().zone)
	await capture(label)


func hide_cast() -> void:
	for node: Node3D in game.art.models:
		node.hide()
	for node: Node3D in game.art.shadows:
		node.hide()
	for node: Node3D in game.art.bags:
		node.hide()
	for node: Node3D in game.art.icons:
		node.hide()
	for node: Node3D in game.art.dots:
		node.hide()
	game.art.ring.hide()


func group_a() -> void:
	await view("A-overhead-C69-C78", Vector3(6.0, 13.0, 57.5), Vector3(6.0, .4, 65.5), 58.0)
	await view("A-upper-west-front-back-C69-C71-C73", Vector3(-6.0, 5.6, 57.2),
			Vector3(3.4, .6, 65.6), 58.0)
	await view("A-upper-east-front-back-C72-C74-C76", Vector3(16.0, 5.8, 57.2),
			Vector3(4.0, .6, 65.4), 58.0)
	await view("A-upper-south-C69-C72", Vector3(12.0, 5.0, 58.0),
			Vector3(2.6, .6, 65.6), 56.0)
	await view("A-west-context-C69-C78", Vector3(-8.0, 2.4, 65.5), Vector3(7.0, .7, 65.5), 54.0)
	await view("A-east-context-C69-C78", Vector3(20.0, 2.4, 65.5), Vector3(5.0, .7, 65.5), 54.0)
	await view("A-south-context-C69-C78", Vector3(6.0, 2.2, 55.5), Vector3(6.0, .7, 65.8), 55.0)
	await view("A-north-context-C69-C78", Vector3(6.0, 2.2, 75.0), Vector3(6.0, .7, 65.2), 55.0)
	await view("A-pair-C69-C72", Vector3(4.27, 1.7, 58.0), Vector3(4.27, .7, 64.6), 48.0)
	await view("A-pair-C70-C73", Vector3(2.31, 1.7, 59.0), Vector3(2.31, .7, 65.9), 48.0)
	await view("A-pair-C74-C77", Vector3(7.73, 1.7, 58.5), Vector3(7.73, .7, 66.1), 48.0)
	await view("A-pair-C75-C78", Vector3(9.69, 1.7, 57.5), Vector3(9.69, .7, 64.5), 48.0)


func group_b() -> void:
	await view("B-overhead-C87-C93", Vector3(-49.0, 13.0, -41.5), Vector3(-49.0, .4, -50.5), 58.0)
	await view("B-west-context-C87-C93", Vector3(-76.0, 2.4, -50.5), Vector3(-47.0, .7, -50.5), 54.0)
	await view("B-east-context-C87-C93", Vector3(-22.0, 2.4, -50.5), Vector3(-49.0, .7, -50.5), 54.0)
	await view("B-north-context-C87-C93", Vector3(-49.0, 2.2, -41.0), Vector3(-49.0, .7, -51.0), 55.0)
	await view("B-south-context-C87-C93", Vector3(-49.0, 2.2, -58.0), Vector3(-49.0, .7, -49.5), 55.0)
	await view("B-pair-C87-C88", Vector3(-58.85, 1.7, -45.5), Vector3(-58.85, .7, -51.8), 48.0)
	await view("B-planter-C87-C88-front", Vector3(-58.85, 1.35, -49.0),
			Vector3(-58.85, .55, -51.9), 52.0)
	await view("B-planter-C87-C88-west", Vector3(-55.6, 1.55, -48.3),
			Vector3(-59.4, .5, -51.8), 54.0)
	await view("B-planter-C87-C88-east", Vector3(-61.8, 1.55, -48.3),
			Vector3(-58.1, .5, -51.8), 54.0)
	await view("B-planter-C89-front", Vector3(-40.148, 1.35, -49.0),
			Vector3(-40.148, .55, -51.9), 52.0)
	await view("B-planter-C89-west", Vector3(-37.0, 1.55, -48.3),
			Vector3(-40.3, .5, -51.8), 54.0)
	await view("B-planter-C89-east", Vector3(-43.3, 1.55, -48.3),
			Vector3(-39.9, .5, -51.8), 54.0)
	await view("B-entrance-left-stagger-C90-C91", Vector3(-59.8, 2.4, -41.5),
			Vector3(-65.6, .6, -48.2), 54.0)
	await view("B-entrance-right-stagger-C92-C93", Vector3(-38.2, 2.4, -41.5),
			Vector3(-32.6, .6, -48.3), 54.0)
	await view("B-pair-C90-C91", Vector3(-65.45, 1.7, -42.5), Vector3(-65.45, .7, -49.0), 48.0)
	await view("B-pair-C92-C93", Vector3(-32.55, 1.7, -42.5), Vector3(-32.55, .7, -49.0), 48.0)
	await view("B-east-drink-context", Vector3(-24.5, 1.8, -38.0), Vector3(-42.0, .5, -50.5), 54.0)


func group_front() -> void:
	await view("F-overhead-C85-C86", Vector3(10.0, 9.0, 11.0),
			Vector3(10.0, .4, 16.45), 58.0)
	await view("F-left-C85", Vector3(1.55, 1.5, 20.2), Vector3(1.55, .45, 16.55), 46.0)
	await view("F-right-C86", Vector3(18.44, 1.5, 20.2), Vector3(18.44, .45, 16.38), 46.0)
	await view("F-left-right-stagger-C85-C86", Vector3(10.0, 2.2, 21.5),
			Vector3(10.0, .5, 16.45), 62.0)


func group_bed954() -> void:
	# 低机位贴近街道硬铺上缘，斜视 #954 东段；另留顶视和背面作足印对照。
	await view("Bed954-overhead", Vector3(52.810, 4.4, -49.740),
			Vector3(52.810, .020, -49.750), 54.0)
	await view("Bed954-west-low", Vector3(48.20, .38, -45.80),
			Vector3(52.95, .020, -49.90), 50.0)
	await view("Bed954-east-road-low", Vector3(58.40, .32, -46.60),
			Vector3(52.65, .020, -49.90), 51.0)
	await view("Bed954-east-edge-close", Vector3(55.60, .115, -48.10),
			Vector3(52.70, .020, -49.80), 47.0)
	await view("Bed954-north-back-low", Vector3(56.10, .32, -53.50),
			Vector3(52.80, .020, -49.40), 50.0)


func group_window_interior() -> void:
	# 从电玩城室内穿过玻璃看两只窗栽，另各补一个柜内侧斜角。
	await view("C87-C88-inside-window", Vector3(-58.840, 1.35, -52.60),
			Vector3(-58.840, .70, -50.70), 52.0)
	await view("C87-inside-side", Vector3(-60.950, .95, -52.35),
			Vector3(-59.300, .70, -50.90), 51.0)
	await view("C88-inside-side", Vector3(-57.300, .80, -52.35),
			Vector3(-58.450, .60, -50.95), 51.0)


func group_far_pairs() -> void:
	var points: Array = []
	for id: Variant in sites:
		var row: Array = sites[id]
		points.append([id, row[0], row[1], row[2], row[5], row[4]])
	points.sort_custom(func(a, b): return a[0] < b[0])

	var by_id := {}
	for point: Array in points:
		by_id[point[0]] = point
	var pairs: Array = []
	for pair: Array in LEGACY_FAR_PAIRS:
		var left: String = pair[0]
		var right: String = pair[1]
		verify(by_id.has(left), "远山实拍点存在 " + left)
		verify(by_id.has(right), "远山实拍点存在 " + right)
		if by_id.has(left) and by_id.has(right):
			pairs.append([left, right])
	# 最终版动态 1 米内对应为 0；旧报告清单全部保留为固定回归实拍。
	var current_pair: Array = []
	for i in points.size():
		for j in range(i + 1, points.size()):
			var a: Array = points[i]
			var b: Array = points[j]
			var gap: float = Vector2(a[1].x, a[1].z).distance_to(Vector2(b[1].x, b[1].z))
			if gap <= 1.0:
				current_pair = [a[0], b[0]]
	verify(current_pair.is_empty(), "当前远山不应有1米内对 size=" + str(current_pair.size()))
	verify(pairs.size() == 16, "远山旧报告实拍应有16对 size=" + str(pairs.size()))
	for index in pairs.size():
		var a: Array = by_id[pairs[index][0]]
		var b: Array = by_id[pairs[index][1]]
		var root_a: Vector3 = a[1]
		var root_b: Vector3 = b[1]
		var mid := (root_a + root_b) * .5
		var delta := Vector2(root_b.x - root_a.x, root_b.z - root_a.z)
		var side := Vector3.ONE
		if delta.length_squared() > .000001:
			side = Vector3(delta.y, 0.0, -delta.x).normalized()
		# 与两根连线垂直侧看，让极近树冠位移落在画面横向；镜头保持低位，避免只看顶面。
		var pair_gap := root_a.distance_to(root_b)
		var eye := Vector3(mid.x + side.x * maxf(5.6, pair_gap * .85), 2.25,
				mid.z + side.z * maxf(5.6, pair_gap * .85))
		var focus := Vector3(mid.x, 2.0, mid.z)
		var prefix := "FarLegacy" if index < LEGACY_FAR_PAIRS.size() else "FarCurrent"
		var label := "%s-%02d-r%d-r%d" % [prefix, index + 1,
				int(String(a[0]).get_slice("#", 1)), int(String(b[0]).get_slice("#", 1))]
		await view(label, eye, focus, 41.0)
		print("SPRUCE_FAR_SHOT ", label, " gap_m=", snappedf(pair_gap, .000),
				" types=", a[5], "/", b[5], " roots=", root_a, "/", root_b)


func group_old_houses() -> void:
	# 四栋远景老房重点：低位穿过两排屋间看根点，正东西看屋檐横向，顶视定位冠幅。
	await view("OldHouses-overhead", Vector3(48.9, 18.0, 108.5),
			Vector3(48.9, .2, 104.0), 58.0)
	await view("OldHouses-south-low", Vector3(48.9, .35, 85.5),
			Vector3(48.9, .0, 106.5), 54.0)
	await view("OldHouses-north-low", Vector3(48.9, .35, 125.5),
			Vector3(48.9, .0, 104.5), 54.0)
	await view("OldHouses-west-low", Vector3(31.0, .35, 105.5),
			Vector3(57.0, .0, 105.0), 54.0)
	await view("OldHouses-east-low", Vector3(67.5, .35, 105.5),
			Vector3(42.0, .0, 105.0), 54.0)
	await view("OldHouses-front-ridge", Vector3(48.9, 3.0, 89.0),
			Vector3(48.9, 3.5, 102.0), 52.0)
	await view("OldHouses-back-ridge", Vector3(48.9, 3.0, 124.0),
			Vector3(48.9, 3.5, 110.0), 52.0)


func yard_report(label: String, detail: String) -> void:
	var file := FileAccess.open(folder + "YARD_REPORT.txt", FileAccess.READ_WRITE)
	var body := ""
	if file != null:
		body = file.get_as_text()
		file.seek_end()
	else:
		file = FileAccess.open(folder + "YARD_REPORT.txt", FileAccess.WRITE)
		if file == null:
			return
		body = "mode=" + yard_mode + "\n"
	file.store_line(label + "\t" + detail)
	file.close()
	if body.is_empty() or not body.contains("summary="):
		var writer := FileAccess.open(folder + "YARD_REPORT.txt", FileAccess.READ_WRITE)
		if writer != null:
			writer.seek_end()
			writer.store_line("summary=checks=%d failures=%d photos=%d" % [
					yard_checks, failures, photos])
			writer.close()
	print("YARD_REPORT ", label, " ", detail)


func yard_set_time(minutes: int) -> void:
	sim.minutes = float(minutes)
	game.dusk = -1.0
	game.flurries = -1.0
	game._update_view()
	await field_settle(3)


func yard_view(label: String, eye: Vector3, focus: Vector3, fov := 48.0) -> void:
	game.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	game.camera.position = eye
	game.camera.look_at(focus)
	game.camera.fov = fov
	game.camera.h_offset = 0.0
	game.camera.v_offset = 0.0
	game.art.paint(eye, sim.actor().zone)
	await capture(label)


func yard_geometry_ids(node: Node) -> Dictionary:
	var rows := {}
	for child: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var path := String(child.get_path()).replace(String(node.get_path()), "")
		rows[path] = {
			"mesh": child.mesh.get_instance_id() if child.mesh != null else 0,
			"material": child.material_override.get_instance_id()
					if child.material_override != null else 0,
			"cast_shadow": child.cast_shadow,
			"layers": child.layers,
		}
	return rows


func yard_setup_common() -> void:
	game.set_process(false)
	game.tick(0.0)
	sim = game.sim
	sim.days.tale.key = "end"
	sim.date = 25
	sim.tree_on = true
	game.tale.complete()
	game.ui.motion_off = true
	game.ui.hide()
	await process_frame
	for i in 5:
		sim.clear(i)
		var person: Dictionary = sim.people[i]
		person.zone = 0
		person.p = game.yard.LANDING[i]
		person.busy = ""
		person.tasks = []
		person.path = PackedVector2Array()
	sim.selected = 0
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.manual = false
	sim.history.clear()
	await yard_set_time(13 * 60 + 20)


func yard_check_components() -> void:
	var stage = game.yard.stage
	var friend = stage.snowman
	yard_check(is_instance_valid(friend.belly) and is_instance_valid(friend.head),
			"雪人双球枢轴都在")
	var belly_parts: Array[String] = ["BodyTrim", "TwigLeft", "TwigRight",
			"Scarf0", "Scarf1", "Scarf2", "Scarf3"]
	var head_parts: Array[String] = ["Carrot", "Pebbles", "Face0", "Face1", "Face2",
			"Hat0", "Hat1", "Hat2", "Hat3"]
	for part: String in belly_parts:
		yard_check(friend.belly.get_node_or_null(part) != null, "腹部挂点存在 " + part)
	for part: String in head_parts:
		yard_check(friend.head.get_node_or_null(part) != null, "头部挂点存在 " + part)
	for f in 3:
		var face: Node = friend.head.get_node_or_null("Face%d" % f)
		if face != null:
			var kids := face.get_children()
			yard_check(kids.size() > 0, "表情%d保留子分支" % f, str(kids.size()))
			var all_gloss := true
			var names := PackedStringArray()
			for kid: Node in kids:
				names.append(String(kid.name))
				if not String(kid.name).ends_with("_gloss"):
					all_gloss = false
			yard_check(all_gloss, "表情%d子节点只有_gloss分支" % f, " ".join(names))
	var center: Vector3 = stage.CENTER
	var world_center := Vector3(8.0, .05, 16.5)
	yard_check(is_instance_valid(friend), "运行雪人已由迁移资源装配")
	yard_check(is_instance_valid(stage.base_shadow), "接触落影存在")
	yard_check(is_instance_valid(stage.powder), "落雪雪屑存在")
	if not is_instance_valid(friend):
		return

	var bank := game.district.get_node_or_null("House/Snowbank") as Node3D
	yard_check(bank != null, "House/Snowbank 存在")
	if bank != null:
		yard_check(bank.position.distance_to(center) < .0005,
				"雪堆局部锚点与舞台CENTER一致", str(bank.position))
		yard_check(bank.global_position.distance_to(world_center) < .0005,
				"雪堆根锚点为 CENTER(8,.05,16.5)", str(bank.global_position))
		yard_check(bank.global_basis.get_scale().distance_to(Vector3.ONE) < .0005,
				"雪堆无意外缩放", str(bank.global_basis.get_scale()))
		var bank_batch := bank as MultiMeshInstance3D
		yard_check(bank_batch != null, "雪堆以一个MultiMesh运行")
		if bank_batch != null:
			yard_check(bank_batch.visible
					and bank_batch.material_override == game.surface,
					"雪堆使用街面共享材质且可见")
			yard_check(bank_batch.multimesh != null
					and bank_batch.multimesh.instance_count == 13,
					"雪堆批包含13个实例",
					str(bank_batch.multimesh.instance_count if bank_batch.multimesh != null else -1))
			yard_check(bank_batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
					"雪堆保留投影")

	var belly_count: int = friend.belly.find_children("*", "MeshInstance3D", true, false).size()
	var head_count: int = friend.head.find_children("*", "MeshInstance3D", true, false).size()
	yard_check(belly_count > 0 and head_count > 0, "雪人双球枢轴都带网格",
			"belly=%d head=%d" % [belly_count, head_count])
	yard_check(friend.belly_rest.origin.distance_to(friend.BELLY_POS) < .0005,
			"腹部挂点保持(0,.555,0)", str(friend.belly_rest.origin))
	yard_check(friend.head_rest.origin.distance_to(friend.HEAD_POS) < .0005,
			"头部挂点保持常量 HEAD_POS", str(friend.head_rest.origin))
	yard_check(friend.position.distance_to(center) < .0005
			and friend.scale.distance_to(Vector3.ONE * .82) < .0005,
			"雪人根在雪堆中心且保留.82舞台缩放",
			str(friend.global_position) + " / " + str(friend.scale))

	for twig: String in ["TwigLeft", "TwigRight"]:
		var twig_node: Node3D = friend.belly.get_node_or_null(twig)
		if twig_node != null:
			yard_check(twig_node.global_position.distance_to(friend.belly.global_position) > .001,
					"树枝挂点有实际偏移 " + twig, str(twig_node.global_position))
			var twig_meshes := twig_node.find_children("*", "MeshInstance3D", true, false)
			yard_check(twig_meshes.size() > 0, "树枝带网格 " + twig)
	var carrot: Node3D = friend.head.get_node_or_null("Carrot")
	if carrot != null:
		yard_check(carrot.global_position.distance_to(friend.head.global_position) > .001,
				"鼻子挂点有实际偏移", str(carrot.global_position))
	friend.assemble(0, 1, -1, 3, true, true, true)
	friend.seat_piece(1.0)
	yard_check(friend._sliding == null, "装配滑入动画收尾无残留件", str(friend._remaining))

	for s in 4:
		friend.dress(s, 1, 2)
		for i in 4:
			yard_check(stage.snowman._scarf_nodes[i].visible == (i == s),
					"围巾%d切换唯一可见" % s, "slot%d" % i)
		yard_check(stage.snowman._body_trim.visible, "围巾%d保留领部装饰" % s)
		for i in 3:
			yard_check(stage.snowman._face_nodes[i].visible == (i == 1),
					"表情1在围巾%d下唯一可见" % s)
		for i in 4:
			yard_check(stage.snowman._hat_nodes[i].visible == (i == 2),
					"帽子2在围巾%d下唯一可见" % s)
	for f in 3:
		friend.dress(0, f, 0)
		for i in 3:
			yard_check(stage.snowman._face_nodes[i].visible == (i == f),
					"表情%d切换唯一可见" % f)
	for h in 4:
		friend.dress(0, 0, h)
		for i in 4:
			yard_check(stage.snowman._hat_nodes[i].visible == (i == h),
					"帽子%d切换唯一可见" % h)

	var second = load("res://snow_street/snow_friend.gd").new()
	second.name = "YardSharedProbe"
	game.district.get_node("House").add_child(second)
	await process_frame
	var first_geometry := yard_geometry_ids(friend.belly)
	first_geometry.merge(yard_geometry_ids(friend.head), true)
	var second_geometry := yard_geometry_ids(second.belly)
	second_geometry.merge(yard_geometry_ids(second.head), true)
	var shared_count := 0
	var independent_count := 0
	for path: String in first_geometry:
		yard_check(second_geometry.has(path), "第二实例保留部件 " + path)
		if not second_geometry.has(path):
			continue
		yard_check(first_geometry[path]["mesh"] == second_geometry[path]["mesh"],
				"网格跨实例共享 " + path)
		if first_geometry[path]["mesh"] == second_geometry[path]["mesh"]:
			shared_count += 1
		yard_check(first_geometry[path]["material"] != second_geometry[path]["material"],
				"材质跨实例独立 " + path)
		if first_geometry[path]["material"] != second_geometry[path]["material"]:
			independent_count += 1
	yard_check(first_geometry.size() > 0, "新资源带有可共享网格")
	yard_check(shared_count == first_geometry.size(), "全部部件网格跨实例共享",
			str(shared_count) + "/" + str(first_geometry.size()))
	yard_check(independent_count == first_geometry.size(), "全部部件材质跨实例独立",
			str(independent_count) + "/" + str(first_geometry.size()))
	second.free()

	yard_check(stage.base_shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"接触落影不参与实体投影")
	yard_check(stage.base_shadow.mesh.get_instance_id() == stage.head_shadow.mesh.get_instance_id(),
			"底球与头球落影共享网格")
	yard_check(not stage.powder.visible and stage.powder.multimesh.instance_count == 19
			and stage.powder.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"雪屑默认隐藏且19粒不投影",
			str(stage.powder.visible) + "/" + str(stage.powder.multimesh.instance_count))
	yard_check(game.boom.available(game.boom.grids.street, center,
			center + Vector3(0., 2.84, 6.23) - center) > 4.5,
			"正面合影机位可用遮挡净空",
			str(game.boom.available(game.boom.grids.street, center,
					center + Vector3(0., 2.84, 6.23) - center)))


func yard_check_baseline_components() -> void:
	var stage = game.yard.stage
	var friend = stage.snowman
	yard_check(is_instance_valid(friend), "基线雪人已装配")
	yard_check(is_instance_valid(stage.base_shadow), "基线接触落影存在")
	yard_check(is_instance_valid(stage.powder), "基线落雪雪屑存在")
	if not is_instance_valid(friend):
		return
	yard_check(friend.position.distance_to(stage.CENTER) < .001
			and friend.scale.distance_to(Vector3.ONE * .82) < .0005,
			"基线雪人在前院中心且保留舞台缩放",
			str(friend.global_position) + " / " + str(friend.scale))
	yard_check(friend.belly.position.distance_to(friend.BELLY_POS) < .0005
			and friend.head.position.distance_to(friend.HEAD_POS) < .0005,
			"基线两颗球挂点与旧常量一致",
			str(friend.belly.position) + " / " + str(friend.head.position))
	for s in 4:
		friend.dress(s, 1, 2)
		for i in 4:
			yard_check(stage.snowman._scarf_nodes[i].visible == (i == s),
					"基线围巾%d切换唯一可见" % s)
	for f in 3:
		friend.dress(0, f, 0)
		for i in 3:
			yard_check(stage.snowman._face_nodes[i].visible == (i == f),
					"基线表情%d切换唯一可见" % f)
	for h in 4:
		friend.dress(0, 0, h)
		for i in 4:
			yard_check(stage.snowman._hat_nodes[i].visible == (i == h),
					"基线帽子%d切换唯一可见" % h)


func yard_run() -> void:
	await yard_setup_common()
	var stage = game.yard.stage
	stage.start(game)
	stage.frame(game, 0., 1., 1., 1., [0, 0, 0], true)
	await field_settle(3)
	if yard_mode == "production":
		await yard_check_components()
	else:
		await yard_check_baseline_components()

	var center: Vector3 = stage.CENTER
	var views := [
		["Front", center + Vector3(0., 2.84, 6.23), center + Vector3(0., .78, .85), 46.0],
		["East", center + Vector3(5.2, 1.35, 1.2), center + Vector3(0., .68, .1), 48.0],
		["West", center + Vector3(-5.2, 1.35, 1.2), center + Vector3(0., .68, .1), 48.0],
		["Back", center + Vector3(0., 1.75, -4.75), center + Vector3(0., .78, -.05), 49.0],
		["Low", center + Vector3(2.55, .42, 2.35), center + Vector3(-.1, .52, -.1), 52.0],
		["Overhead", center + Vector3(0., 10.5, 2.6), center + Vector3(0., .1, .2), 58.0],
	]
	for outfit: Array in [[0, 0, 0], [1, 1, 1], [2, 2, 2], [3, 0, 3]]:
		stage.frame(game, 0., 1., 1., 1., outfit, true)
		await field_settle(2)
		for i in views.size():
			var row: Array = views[i]
			await yard_view("Yard-%s-%d-%d-%d-%s" % [
					"Prod" if yard_mode == "production" else "Base",
					outfit[0], outfit[1], outfit[2], row[0]],
					row[1], row[2], row[3])

	stage.frame(game, 0., 1., 1., .55, [], true)
	await field_settle(1)
	stage.frame(game, 1.0 / 24.0, 1., 1., .79, [], true)
	await field_settle(1)
	await yard_view("Yard-%s-Powder" % ["Prod" if yard_mode == "production" else "Base"],
			center + Vector3(1.8, 1.45, 3.4), center + Vector3(0., .85, .1), 51.0)
	await yard_set_time(16 * 60 + 40)
	stage.frame(game, 0., 1., 1., 1., [2, 1, 2], true)
	await yard_view("Yard-%s-LowSun-Front" % ["Prod" if yard_mode == "production" else "Base"],
			center + Vector3(0., 1.9, 5.5), center + Vector3(0., .75, .7), 47.0)
	await yard_set_time(19 * 60 + 40)
	stage.frame(game, 0., 1., 1., 1., [3, 2, 1], true)
	await yard_view("Yard-%s-Night-Front" % ["Prod" if yard_mode == "production" else "Base"],
			center + Vector3(0., 2.2, 5.2), center + Vector3(0., .72, .7), 47.0)

	var file := FileAccess.open(folder + "YARD_REPORT.txt", FileAccess.WRITE)
	if file != null:
		file.store_line("mode=" + yard_mode)
		file.store_line("anchor=CENTER(8,.05,16.5)")
		file.store_line("photos=direct_staged")
		file.store_line("checks=%d failures=%d photos=%d" % [
				yard_checks, failures, photos])
		file.close()
	print("YARD_TRANSFER mode=", yard_mode, " checks=", yard_checks,
			" failures=", failures, " photos=", photos)
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("SPRUCE_VIEWS ", photos, " photos, ", failures, " failures")
	quit(0 if failures == 0 and photos > 0 and yard_checks > 0 else 1)


func hearth_sync() -> void:
	game.tale.dawn.hearth.sync(game, 1.0 / 60.0)


func hearth_look_state(look: Array, label: String) -> void:
	hearth_sync()
	await process_frame
	var hearth = game.tale.dawn.hearth
	var box = hearth.box
	yard_check(box != null and box.visible, label + " 礼盒在架可见")
	if box == null or not box.visible:
		return
	yard_check(box.position.distance_to(hearth.SHELF) < .002,
			label + " 礼盒位置", str(box.position))
	yard_check(absf(box.scale.x - .985) < .01 and absf(box.rotation.y - hearth.FRONT) < .02,
			label + " 开封姿态", str(box.scale))
	yard_check(Wishes.memory_look(sim) == look, label + " 记忆装扮", str(Wishes.memory_look(sim)))
	var friend = box._snowman
	for i in friend._scarf_nodes.size():
		yard_check(friend._scarf_nodes[i].visible == (i == look[0]),
				label + " 围巾%d显隐" % i)
	for i in friend._face_nodes.size():
		yard_check(friend._face_nodes[i].visible == (i == look[1]),
				label + " 表情%d显隐" % i)
	for i in friend._hat_nodes.size():
		yard_check(friend._hat_nodes[i].visible == (i == look[2]),
				label + " 帽子%d显隐" % i)
	yard_check(friend._left.visible and friend._right.visible
			and friend._nose.visible and friend._smile.visible
			and friend._body_trim.visible, label + " 树枝鼻子石扣齐全")


func hearth_globe_run() -> void:
	game.set_process(false)
	game.tick(0.0)
	sim = game.sim
	sim.days.tale.key = "hearth"
	sim.days.tale.away = true
	sim.days.tale.line = 5
	sim.date = 25
	sim.tree_on = true
	game.ui.motion_off = true
	game.ui.hide()
	await process_frame
	for i in 5:
		sim.clear(i)
		var person: Dictionary = sim.people[i]
		person.p = game.yard.LANDING[i]
		person.busy = ""
		person.tasks = []
		person.path = PackedVector2Array()
		person.zone = 0
	sim.selected = 0
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.manual = false
	sim.history.clear()
	sim.actor().p = Vector2(8.9, 6.2)
	sim.actor().zone = 1
	await yard_set_time(20 * 60 + 10)
	hearth_sync()
	await process_frame
	var hearth = game.tale.dawn.hearth
	yard_check(sim.actor().zone == 1, "领队处于客厅区")
	yard_check(not hearth.near, "未触发驻足特写", str(hearth.near))
	var snowman_path: Node = hearth.box.find_child("Snowman", true, false)
	yard_check(snowman_path != null and snowman_path.get_node_or_null("Head/Pebbles") != null,
			"球内雪人石子节点同源")
	yard_check(snowman_path != null and snowman_path.get_node_or_null("Belly/TwigLeft") != null,
			"球内雪人树枝节点同源")
	var states := [
		["Default-None", [0, 0, 0], null],
		["Legacy-Scarf", [2, 0, 0], {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": 2, "rounds": 1}],
		["Keepsake-Bare", [2, 2, -1], {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": 2, "rounds": 1, "keepsake": [2, -1]}],
		["Keepsake-Antler", [2, 1, 1], {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": 2, "rounds": 1, "keepsake": [1, 1]}],
		["Bad-Keepsake-Round1", [0, 0, 0], {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": 2, "rounds": 1, "keepsake": [1, 2]}],
		["Round2-Orange", [2, 2, 2], {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": 2, "rounds": 2, "keepsake": [2, 2]}],
		["Round5-Bucket", [2, 0, 3], {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": 2, "rounds": 5, "keepsake": [0, 3]}],
	]
	print("NOTE 首晚帽子只解锁 0/1，小鹿角为 hat1；小橘子 hat2 需 rounds>=2，小黄桶 hat3 需 rounds>=5；Bad-Keepsake-Round1 为坏档负例，生产应整条拒绝并回退默认款 [0,0,0]。")
	var focus: Vector3 = hearth.SHELF + Vector3(0., .30, 0.)
	for row: Array in states:
		if row[2] == null:
			sim.done.erase("yard_snow")
		else:
			sim.done["yard_snow"] = row[2].duplicate()
		await hearth_look_state(row[1], "Globe-" + row[0])
		await yard_view("Globe-%s-Front" % row[0], focus + Vector3(-.78, .10, .05), focus, 36.0)
		await yard_view("Globe-%s-Side" % row[0], focus + Vector3(-.50, .34, .56), focus, 42.0)
	var rec: Dictionary = sim.done["yard_snow"]
	rec.scarf = 0
	rec.face = 2
	rec.hat = 1
	await hearth_look_state([2, 0, 3], "Globe-Redress")
	await yard_view("Globe-Redress-Still", focus + Vector3(-.78, .10, .05), focus, 36.0)
	await yard_view("Globe-Shelf-Wide", Vector3(8.9, 2.5, 7.35), Vector3(10.97, 2.35, 6.6), 55.0)
	# 正常游玩跟拍核对：站在礼盒近旁，由生产 _update_view 自己摆机位，测试不改相机参数。
	sim.days.tale.line = 5
	sim.actor().p = Vector2(10.05, 6.69)
	sim.actor().zone = 1
	hearth_sync()
	for i in 3:
		game._update_view(1.0 / 60.0)
		await process_frame
	var box_pos: Vector3 = hearth.box.global_position
	yard_check(game.camera.is_position_in_frustum(box_pos) and not game.camera.is_position_behind(box_pos),
			"跟拍机位含礼盒", str(game.camera.position))
	await capture("Globe-Player-Follow")
	sim.days.tale.line = 1
	hearth_sync()
	await process_frame
	yard_check(hearth.box.position.distance_to(hearth.SHELF) < .002 and absf(hearth.box.scale.x - .82) < .01,
			"包装态在架缩放", str(hearth.box.position) + " " + str(hearth.box.scale))
	await yard_view("Globe-Wrapped-Shelf-Front", focus + Vector3(-1.18, .02, .10), focus, 46.0)
	sim.days.tale.line = 0
	hearth_sync()
	await process_frame
	yard_check(hearth.box.position.distance_to(hearth.GRATE) < .002,
			"包装态在壁炉口", str(hearth.box.position))
	await yard_view("Globe-Wrapped-Grate-Front", hearth.GRATE + Vector3(-.92, .52, .46),
			hearth.GRATE + Vector3(0., .14, 0.), 48.0)
	var file := FileAccess.open(folder + "HEARTH_REPORT.txt", FileAccess.WRITE)
	if file != null:
		file.store_line("mode=hearth-globe")
		file.store_line("states=default/legacy/keepsake-bare/antler-round1/bad-keepsake-rejects-to-default/orange-round2/bucket-round5/redress-keeps-look")
		file.store_line("checks=%d failures=%d photos=%d" % [yard_checks, failures, photos])
		file.close()
	print("HEARTH_GLOBE checks=", yard_checks, " failures=", failures, " photos=", photos)
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("SPRUCE_VIEWS ", photos, " photos, ", failures, " failures")
	quit(0 if failures == 0 and photos > 0 and yard_checks > 0 else 1)


func table_place(key: String, n: int) -> void:
	var a: Array = sim.Plan.PLACES[key]
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = a[0]
		sim.people[i].p = sim.position_for(a[0], Vector2(a[1], a[2]), i)
		sim.people[i].face = 0.0


func table_step() -> void:
	sim.update(.05, Vector2.ZERO, Cycle._street_cycle(2.95 + sim.time).walk)


func tableware_run() -> void:
	# 04:36 批次复摄：捧杯/捧碗/开盖热气/木勺改由真实吃饭与烹饪任务驱动，静物为局部补拍机位。
	game.set_process(false)
	game.tick(0.0)
	sim = game.sim
	sim.choose_preset(0)
	game.ui.motion_off = true
	game.ui.hide()
	await process_frame
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.manual = false
	sim.history.clear()
	sim.minutes = 17 * 60 + 30
	game.dusk = -1.0
	game.flurries = -1.0
	sim.pace = 1.0
	game.tracked = Vector3.INF
	table_place("厨房", 1)
	await process_frame
	var pot = game.art.supper
	yard_check(pot != null, "supper 组件就绪")
	var models: Dictionary = load("res://snow_street/library/tableware.res").get_meta("models", {})
	yard_check(models.size() == 19, "部件集合数", str(models.size()))
	var labels := ["Banban 的杯子", "Banban 的汤碗", "Bibi 的杯子", "Bibi 的汤碗",
			"Bobo 的杯子", "Bobo 的汤碗", "Nobi 的杯子", "Nobi 的汤碗",
			"Yesbi 的杯子", "Yesbi 的汤碗", "敲击亮点", "木踏凳", "松绿汤锅",
			"珐琅锅盖", "长柄汤勺", "随身小汤碗", "随身点心碟", "随身马克杯", "餐桌茶巾"]
	var missing: Array = []
	for label: String in labels:
		if not models.has(label):
			missing.append(label)
	yard_check(missing.is_empty(), "十九件名单齐全", str(missing))
	# 真实流程（snow_actions 同法）：原料入袋 → 厨房烹饪 → 公共盒出汤 → 餐桌吃饭 → 捧碗归位。
	sim.select(4)
	for ingredient: String in ["胡萝卜", "胡萝卜", "牛奶"]:
		sim.bag.buy(4, ingredient)
	sim.visit("厨房", true, "烹饪", "胡萝卜浓汤", 5.0, true)
	var stir_done := false
	for frame_i in 1200:
		table_step()
		var cook: Dictionary = sim.actor()
		if cook.tasks.is_empty():
			break
		if cook.remaining > 1.5 and cook.remaining < 3.5 and not stir_done:
			stir_done = true
			game.art.animate(4, sim.at(4))
			var stir_phase: float = 1.0 - cook.remaining / 5.0
			yard_check(stir_phase > .3 and stir_phase < .7, "搅拌进行到中段", str(stir_phase))
			yard_check(pot.ladle.visible, "木勺搅拌中")
			var tip: Vector3 = pot.spoon_tip
			var stir_hand: Vector3 = game.art.models[4].parts.left_hand.global_position
			yard_check(tip.length() > .001
					and pot.ladle.global_position.distance_to(stir_hand) < .15,
					"木勺贴合搅拌手位", str(pot.ladle.global_position.distance_to(stir_hand)))
			yard_check(pot.cooker.visible and pot.broth.visible and pot.steam.visible,
					"开盖锅有汤有热气")
			await yard_view("Table-Spoon-Stir", tip + Vector3(-.5, .32, -.85), tip, 44.0)
			await yard_view("Table-Pot-Steam-Open", pot.POT + Vector3(-1.55, .95, -1.2),
					pot.POT + Vector3(0, .2, 0), 46.0)
			break
	yard_check(stir_done, "真实烹饪推进到搅拌窗口")
	for frame_i in 300:
		table_step()
		if sim.actor().tasks.is_empty():
			break
	yard_check(sim.bag.items(7).get("胡萝卜浓汤") == 1, "成品入公共盒只上一份")
	table_place("餐桌", 1)
	for i in [1, 2, 3, 4]:
		sim.people[i].p = Vector2(10.5 + .7 * i, 4.3)
	sim.select(0)
	sim.visit("餐桌", true, "吃饭", "胡萝卜浓汤", 5.6, true)
	var bowl_done := false
	for frame_i in 1200:
		table_step()
		var eater: Dictionary = sim.actor()
		if eater.tasks.is_empty():
			break
		if eater.remaining > 2.52 and eater.remaining < 3.81 and not bowl_done:
			bowl_done = true
			game.art.animate(0, sim.at(0))
			var phase: float = 1.0 - eater.remaining / 5.6
			yard_check(phase > .25 and phase < .62, "捧碗进行到中段", str(phase))
			var hand_mid: Vector3 = ((game.art.models[0].parts.left_hand.global_position
					+ game.art.models[0].parts.right_hand.global_position) * .5)
			var bowl_pos: Vector3 = pot.bowls[0].global_position
			yard_check(pot.bowls[0].visible and bowl_pos.distance_to(hand_mid) < .12,
					"捧碗在手位", str(bowl_pos.distance_to(hand_mid)))
			yard_check(pot.bowls[0].get_node("Steam").visible, "捧碗热气开启")
			var facing: Vector3 = game.art.models[0].global_transform.basis.z
			facing.y = 0.0
			facing = facing.normalized() if facing.length() > .01 else Vector3(0, 0, 1)
			await yard_view("Table-Sip-Bowl", bowl_pos + facing * 1.3 + Vector3(.3, .5, 0),
					bowl_pos + Vector3(0, -.05, 0), 40.0)
			yard_check(game.camera.is_position_in_frustum(bowl_pos)
					and not game.camera.is_position_behind(bowl_pos), "捧碗机位含碗", str(bowl_pos))
			break
	yard_check(bowl_done, "真实吃饭推进到捧碗窗口")
	for frame_i in 1200:
		table_step()
		if sim.actor().tasks.is_empty():
			break
	game._update_view()
	yard_check(sim.bag.items(7).is_empty(), "吃完清空公共盒")
	yard_check(not pot.bowls[0].visible, "捧碗归位")
	# 桌面静物：沿用 kitchen_echo.props() 生产摆位，局部补拍机位。
	var dishes: Node3D = pot.piece("餐桌茶巾")
	game.add_child(dishes)
	dishes.position = pot.POT
	var lid: Node3D = pot.piece("珐琅锅盖")
	var bowl2: Node3D = pot.bowls[2].duplicate()
	var glow: Node3D = pot.piece("敲击亮点")
	var satchel_cup: Node3D = pot.piece("随身马克杯", {"Ceramic": "b8463e", "Drink": "ffdfa6"})
	var satchel_bowl: Node3D = pot.piece("随身小汤碗", {"Ceramic": "458493"})
	var satchel_dish: Node3D = pot.piece("随身点心碟", {"Ceramic": "306153", "Snack": "d84637", "Garnish": "83b651"})
	yard_check(satchel_cup != null and satchel_bowl != null and satchel_dish != null,
			"随身餐具按 meal_tray 色号实例化")
	yard_check(lid != null and glow != null, "锅盖与节拍亮点实例化")
	for pair in [[lid, Vector3(.447, .034, .116)], [glow, Vector3(-.25, .312, .14)],
			[satchel_cup, Vector3(-.72, .02, .34)], [satchel_bowl, Vector3(-1.02, .02, .08)],
			[satchel_dish, Vector3(-.88, .02, -.28)]]:
		if pair[0] != null:
			dishes.add_child(pair[0])
			pair[0].position = pair[1]
	lid.scale = Vector3.ONE * .62
	bowl2.position = Vector3(.846, .128, .056)
	bowl2.rotation = Vector3.ZERO
	bowl2.scale = Vector3.ONE * 1.32
	bowl2.show()
	bowl2.get_node("Steam").hide()
	dishes.add_child(bowl2)
	for side in [-1., 1.]:
		var seat: Node3D = pot.booster.duplicate()
		dishes.add_child(seat)
		seat.position = Vector3(.28 + 1.07 * side, -.816, -.98)
		seat.scale = Vector3.ONE
		seat.show()
	var staff: Node3D = pot.ladle.duplicate()
	dishes.add_child(staff)
	staff.show()
	await yard_view("Table-Lid-Bowl", pot.POT + Vector3(-.85, .95, -.5),
			pot.POT + Vector3(.6, .12, .08), 44.0)
	await yard_view("Table-Beat-Glow", pot.POT + Vector3(-.9, .7, -.62),
			pot.POT + Vector3(-.25, .312, .14), 42.0)
	await yard_view("Table-Satchel-Trio", pot.POT + Vector3(-1.55, .8, -.78),
			pot.POT + Vector3(-.85, .04, .05), 40.0)
	await yard_view("Table-Stool-Wide", pot.POT + Vector3(.1, 1.5, -2.25),
			pot.POT + Vector3(0, -.5, -.8), 50.0)
	await yard_view("Table-Full-Wide", pot.POT + Vector3(-2.35, 1.8, -2.15),
			pot.POT + Vector3(-.2, 0, .2), 52.0)
	var file := FileAccess.open(folder + "TABLE_REPORT.txt", FileAccess.WRITE)
	if file != null:
		file.store_line("mode=tableware-reshoot")
		file.store_line("note=捧碗/木勺/开盖锅为真实厨房烹饪与餐桌吃饭任务帧（snow_actions 同法）；捧杯动作本轮未拍；静物沿用 kitchen_echo 生产摆位")
		file.store_line("labels=19 pieces")
		file.store_line("checks=%d failures=%d photos=%d" % [yard_checks, failures, photos])
		file.close()
	print("TABLEWARE checks=", yard_checks, " failures=", failures, " photos=", photos)
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("SPRUCE_VIEWS ", photos, " photos, ", failures, " failures")
	quit(0 if failures == 0 and photos > 0 and yard_checks > 0 else 1)


func _initialize() -> void:
	var appdata := OS.get_environment("APPDATA").replace("\\", "/")
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not appdata.contains("/builds/verify/glm-trees") \
			or not OS.get_user_data_dir().replace("\\", "/").begins_with(appdata):
		printerr("请使用隔离不可见桌面和 glm-trees 独立档运行")
		quit(2)
		return
	folder = appdata.get_base_dir() + "/"
	yard_mode = OS.get_environment("NOBI_YARD_TRANSFER")
	field_mode = OS.get_environment("NOBI_SPRUCE_FIELD") == "1"
	try_mode = OS.get_environment("NOBI_YARD_TRY") == "1"
	art_mode = OS.get_environment("NOBI_YARD_ART") == "1"
	hearth_mode = OS.get_environment("NOBI_HEARTH_GLOBE") == "1"
	tableware_mode = OS.get_environment("NOBI_TABLEWARE") == "1"
	decor_mode = OS.get_environment("NOBI_WINTER_DECOR") == "1"
	_run.call_deferred()


func _run() -> void:
	game = Life.instantiate()
	if yard_mode in ["production", "baseline"]:
		root.add_child(game)
		await yard_run()
		return
	if try_mode:
		root.add_child(game)
		await yard_try_run()
		return
	if hearth_mode:
		root.add_child(game)
		await hearth_globe_run()
		return
	if decor_mode:
		root.add_child(game)
		await decor_globe_run()
		return
	if tableware_mode:
		root.add_child(game)
		await tableware_run()
		return
	if art_mode:
		root.add_child(game)
		await yard_art_run()
		return
	if field_mode:
		game.ui.phone = true
	root.add_child(game)
	if field_mode:
		await field_run()
		return
	game.set_process(false)
	game.tick(0.0)
	sim = game.sim
	sites = load("res://snow_street/library/spruces.res").get_meta("sites", {})
	sim.days.tale.key = "end"
	sim.date = 25
	sim.tree_on = true
	game.tale.complete()
	game.ui.motion_off = true
	game.ui.hide()
	await process_frame
	sim.minutes = 17 * 60 + 40
	await process_frame
	hide_cast()
	await group_a()
	hide_cast()
	await group_b()
	hide_cast()
	await group_front()
	hide_cast()
	await group_bed954()
	hide_cast()
	await group_window_interior()
	hide_cast()
	await group_old_houses()
	hide_cast()
	await group_far_pairs()
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("SPRUCE_VIEWS ", photos, " photos, ", failures, " failures")
	quit(0 if failures == 0 and photos == 64 else 1)


func decor_friend_checks(shown_look: Array, label: String) -> void:
	var friend = game.art.decor.snowman
	yard_check(is_instance_valid(friend), label + " 水晶球内有雪人")
	if friend == null or not is_instance_valid(friend):
		return
	for i in friend._scarf_nodes.size():
		yard_check(friend._scarf_nodes[i].visible == (i == shown_look[0]),
				label + " 围巾%d显隐" % i)
	for i in friend._face_nodes.size():
		yard_check(friend._face_nodes[i].visible == (i == shown_look[1]),
				label + " 表情%d显隐" % i)
	for i in friend._hat_nodes.size():
		yard_check(friend._hat_nodes[i].visible == (i == shown_look[2]),
				label + " 帽子%d显隐" % i)
	yard_check(friend._left.visible and friend._right.visible
			and friend._nose.visible and friend._smile.visible
			and friend._body_trim.visible, label + " 树枝手、胡萝卜鼻与胸口石扣齐全")


func decor_glass_sphere(label: String) -> Dictionary:
	var globe: Node3D = game.art.decor.globe
	var glass: MeshInstance3D = globe.find_child("Glass", true, false)
	if glass == null:
		var best := 0.0
		for node in globe.find_children("*", "MeshInstance3D", true, false):
			var hop: Node = node
			var under_seat := false
			while hop != null and hop != globe:
				if hop.name == "SnowSeat":
					under_seat = true
					break
				hop = hop.get_parent()
			if under_seat or String(node.name).begins_with("Flake"):
				continue
			var part: AABB = (node as MeshInstance3D).global_transform * (node as MeshInstance3D).get_aabb()
			if part.size.length() > best:
				best = part.size.length()
				glass = node
		print("NOTE 玻璃壳未按名找到，改用最大网格 ", glass.name if glass != null else "无")
	if glass != null:
		var mat: Material = glass.get_active_material(0)
		yard_check(mat is ShaderMaterial and (mat as ShaderMaterial).shader != null
				and String((mat as ShaderMaterial).shader.resource_path).contains("globe.gdshader"),
				label + " 玻璃壳用雪景球着色器")
	yard_check(glass != null, label + " 玻璃壳网格存在")
	if glass == null:
		return {}
	var box: AABB = glass.global_transform * glass.get_aabb()
	var center: Vector3 = box.get_center()
	var radius := 0.0
	for i in 8:
		radius = maxf(radius, center.distance_to(box.get_endpoint(i)))
	yard_check(radius > .1, label + " 玻璃壳是实体球", str(radius))
	return {"box": box, "center": center, "radius": radius,
			"real_radius": maxf(box.size.x, maxf(box.size.y, box.size.z)) / 2.0,
			"name": String(glass.name)}


func decor_contain_checks(sphere: Dictionary, label: String) -> void:
	if sphere.is_empty():
		return
	var snowman = game.art.decor.snowman
	var merged := AABB()
	var found := false
	for node in snowman.find_children("*", "MeshInstance3D", true, false):
		var part: AABB = (node as MeshInstance3D).global_transform * (node as MeshInstance3D).get_aabb()
		merged = part if not found else merged.merge(part)
		found = true
	yard_check(found, label + " 雪人网格可测")
	if not found:
		return
	var vmax := 0.0
	for node in snowman.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		if mi.mesh == null:
			continue
		var faces: PackedVector3Array = mi.mesh.get_faces()
		var xf := mi.global_transform
		for i in faces.size():
			vmax = maxf(vmax, sphere.center.distance_to(xf * faces[i]))
	yard_check(vmax < sphere.real_radius - .02, label + " 雪人顶点在真实玻璃半径内(≥2cm)",
			str(vmax) + " / " + str(sphere.real_radius))
	var worst := 0.0
	for i in 8:
		worst = maxf(worst, sphere.center.distance_to(merged.get_endpoint(i)))
	yard_check(worst < sphere.radius - .02, label + " 雪人整体缩在玻璃内(≥2cm 余量)",
			str(worst) + " / " + str(sphere.radius))
	yard_check(merged.position.y > sphere.box.position.y + .005
			and merged.end.y < sphere.box.end.y - .005, label + " 雪人上下沿不顶玻璃",
			str(merged.position.y) + " .. " + str(merged.end.y))


func decor_walk_checks(sphere: Dictionary) -> void:
	var globe: Node3D = game.art.decor.globe
	var pxz: Vector2 = Vector2(globe.position.x, globe.position.z)
	var straight: bool = sim.nav.clear(1, pxz + Vector2(-1.8, 0), pxz + Vector2(1.8, 0))
	yard_check(not straight, "穿过水晶球基座的直线路径不可走", str(straight))
	if sphere.is_empty():
		return
	var bottom: float = sphere.box.position.y
	yard_check(bottom > 1.0, "玻璃球下沿高于站立角色", str(bottom))
	var cx: float = sphere.center.x
	var cz: float = sphere.center.z
	var gap := INF
	for rect: Array in sim.nav.BLOCKS[1]:
		var inside_x: bool = cx >= rect[0] and cx <= rect[2]
		var inside_z: bool = cz >= rect[1] and cz <= rect[3]
		if inside_x and inside_z:
			gap = 0.0
		elif inside_x:
			gap = minf(gap, minf(absf(cz - rect[1]), absf(cz - rect[3])))
		elif inside_z:
			gap = minf(gap, minf(absf(cx - rect[0]), absf(cx - rect[2])))
	yard_check(bottom > 1.0 or gap >= sphere.radius,
			"玻璃球投影压在阻挡内，或下方净空允许走人",
			"gap=" + str(gap) + " radius=" + str(sphere.radius))


func decor_gap_checks(label: String) -> void:
	var globe: Node3D = game.art.decor.globe
	var snowman = game.art.decor.snowman
	var tris: Array = []
	for node in snowman.find_children("*", "MeshInstance3D", true, false):
		var mesh_child: MeshInstance3D = node
		if mesh_child.mesh == null:
			continue
		var faces: PackedVector3Array = mesh_child.mesh.get_faces()
		var xf := mesh_child.global_transform
		var i := 0
		while i + 2 < faces.size():
			tris.append([xf * faces[i], xf * faces[i + 1], xf * faces[i + 2]])
			i += 3
	if tris.is_empty():
		return
	var worst := INF
	var worst_name := ""
	var fir_count := 0
	for node in globe.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node
		var n := String(mesh_node.name)
		if n.begins_with("Flake") or n.begins_with("Foot"):
			continue
		if not n.begins_with("Fir"):
			continue
		fir_count += 1
		var aabb := mesh_node.global_transform * mesh_node.get_aabb()
		var axis := Vector2((aabb.position.x + aabb.end.x) / 2.0,
				(aabb.position.z + aabb.end.z) / 2.0)
		var dist := INF
		for tri: Array in tris:
			dist = minf(dist, decor_axis_tri(axis, tri))
		if dist < worst:
			worst = dist
			worst_name = n
	if fir_count == 0:
		print("NOTE 球内未找到 Fir* 松树网格，间距未测（Foot* 平台接触视为正常）")
	else:
		yard_check(worst > .008, label + " 雪人可见三角面到松树(Fir)轴心最短间距>8mm",
				worst_name + " 间距 " + str(worst))


func decor_axis_tri(axis: Vector2, tri: Array) -> float:
	var a: Vector3 = tri[0]
	var b: Vector3 = tri[1]
	var c: Vector3 = tri[2]
	var n := (b - a).cross(c - a)
	if absf(n.y) > 1e-7:
		var t := n.dot(a - Vector3(axis.x, 0.0, axis.y)) / n.y
		var p := Vector3(axis.x, t, axis.y)
		var pos := 0
		var neg := 0
		for e in [[a, b], [b, c], [c, a]]:
			var side: float = n.dot(((e[1] as Vector3) - (e[0] as Vector3))
					.cross(p - (e[0] as Vector3)))
			if side > 0.0:
				pos += 1
			elif side < 0.0:
				neg += 1
		if pos == 3 or neg == 3:
			return 0.0
	var best := INF
	for e in [[a, b], [b, c], [c, a]]:
		var p0 := Vector2((e[0] as Vector3).x, (e[0] as Vector3).z)
		var p1 := Vector2((e[1] as Vector3).x, (e[1] as Vector3).z)
		var seg := p1 - p0
		var den := seg.length_squared()
		var s := 0.0 if den < 1e-9 else clampf((axis - p0).dot(seg) / den, 0.0, 1.0)
		best = minf(best, (p0 + seg * s - axis).length())
	return best


func decor_shell_diagnostics() -> Array[String]:
	var notes: Array[String] = []
	var globe: Node3D = game.art.decor.globe
	var models: Dictionary = load("res://snow_street/library/room_details.res").get_meta("models", {})
	for record: Dictionary in models.get("雪夜水晶球", []):
		var inks: Array[String] = []
		for surface: Array in record.get("parts", []):
			inks.append(str(surface[1]))
		notes.append("res " + str(record.get("name")) + " layers=" + str(record.get("layers"))
				+ " visible=" + str(record.get("visible")) + " shadow=" + str(record.get("shadow"))
				+ " ink=" + ",".join(inks))
	for node in globe.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		var n := String(mi.name)
		if not (n.begins_with("Shell") or n.begins_with("Rim") or n.begins_with("Glass")):
			continue
		var aabb := mi.global_transform * mi.get_aabb()
		var mat: Material = mi.get_active_material(0)
		var mode := ""
		var path := ""
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
			var sh: Shader = (mat as ShaderMaterial).shader
			path = String(sh.resource_path)
			for line in sh.code.split("\n"):
				if line.begins_with("render_mode"):
					mode = line.strip_edges()
		notes.append(n + " visible=" + str(mi.visible) + " tree=" + str(mi.is_visible_in_tree())
				+ " layers=" + str(mi.layers) + " fade=" + str(mi.transparency)
				+ " aabb=" + str(aabb.size) + " real_radius=" + str(maxf(aabb.size.x,
				maxf(aabb.size.y, aabb.size.z)) / 2.0)
				+ " mat=" + (mat.get_class() if mat != null else "无")
				+ " shader=" + path + " {" + mode + "}")
	var cam: Camera3D = game.camera
	notes.append("相机 cull_mask=" + str(cam.cull_mask) + " bit1=" + str((cam.cull_mask & 1) != 0)
			+ " bit2=" + str((cam.cull_mask & 2) != 0) + " near=" + str(cam.near)
			+ " far=" + str(cam.far) + " current=" + str(cam.current))
	for node in root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (node as WorldEnvironment).environment
		if env != null:
			notes.append("环境 glow=" + str(env.glow_enabled) + " ssr=" + str(env.ssr_enabled)
					+ " ssao=" + str(env.ssao_enabled) + " tonemap=" + str(env.tonemap_mode)
					+ " bg=" + str(env.background_mode))
	var finish: GeometryInstance3D = game.get("finish")
	if finish != null:
		notes.append("finish层=" + str(finish.layers) + " (MAIN_ONLY=" + str(1 << 19) + ")")
	for note in notes:
		print("SHELL_DIAG " + note)
	return notes


func decor_face_checks(label: String) -> void:
	var seat: Node3D = game.art.decor.globe.get_node_or_null("SnowSeat")
	if seat == null:
		return
	var rot: Vector3 = seat.global_transform.basis.get_euler()
	print("NOTE SnowSeat 欧拉角 ", rot, "（母版正面为 +Z，近景从 +Z 侧 x≈5.2-5.6 拍摄）")
	yard_check(rot.length() < .02, label + " 雪座保持母版朝向无自转", str(rot))


func decor_globe_run() -> void:
	await yard_setup_common()
	sim.actor().p = Vector2(6.1, 4.7)
	sim.actor().zone = 1
	for i in 5:
		sim.people[i].p = Vector2(5.6 + .9 * i, 4.55)
		sim.people[i].zone = 1
	sim.bag.money = 300
	var decor = game.art.decor
	yard_check(decor != null, "decor 组件就绪")
	yard_check(decor.globe.position.distance_to(Vector3(4.904, 1.087, 7.302)) < .002,
			"水晶球在客厅展位", str(decor.globe.position))
	yard_check(decor.globe.get_node_or_null("SnowSeat") != null, "球内雪座挂载")
	yard_check(decor.flakes.size() == 44, "球内雪花 44 片", str(decor.flakes.size()))
	yard_check(decor.stars.size() == 11, "星星灯串 11 颗", str(decor.stars.size()))
	yard_check(decor.cups.size() == 5, "可可杯 5 只", str(decor.cups.size()))
	yard_check(decor.keepsakes.size() == 10, "纪念挂件 10 枚", str(decor.keepsakes.size()))
	yard_check(sim.days.buy(sim, "globe"), "生产购买并摆上水晶球")
	yard_check(sim.days.buy(sim, "lamps"), "生产购买并摆上星星灯串")
	yard_check(sim.days.buy(sim, "tea"), "生产购买并摆上冬青茶具")
	var visits = sim.days.night
	visits.counts[0] = 1
	visits.counts[7] = 2
	visits.arrange(0, 0)
	visits.arrange(7, 3)
	await yard_set_time(20 * 60 + 5)
	sim.time = 20.0
	yard_check(sim.days.use(sim, "tea"), "生产入口使用冬青茶具")
	decor.paint(sim, 1)
	await process_frame
	yard_check(decor.globe.visible, "水晶球摆出后可见")
	var shell_notes := decor_shell_diagnostics()
	sim.done.erase("yard_snow")
	decor.paint(sim, 1)
	await process_frame
	yard_check(Wishes.current(sim) == [], "默认无记录读出空造型", str(Wishes.current(sim)))
	decor_friend_checks([0, 1, -1], "默认无记录")
	var sphere := decor_glass_sphere("默认无记录")
	decor_contain_checks(sphere, "默认无记录")
	decor_face_checks("默认无记录")
	decor_gap_checks("默认无记录")
	await yard_view("Globe-Default-Front", Vector3(5.35, 1.8, 9.1),
			Vector3(4.904, 1.68, 7.302), 42.0)
	await yard_view("Globe-Default-Side", Vector3(6.9, 1.8, 8.2),
			Vector3(4.904, 1.68, 7.302), 42.0)
	sim.done["yard_snow"] = {"v": 1, "scarf": 2, "face": 1, "hat": 1,
			"memory": 2, "rounds": 1, "keepsake": [1, 1]}
	decor.paint(sim, 1)
	await process_frame
	yard_check(Wishes.current(sim) == [2, 1, 1], "记录读出小鹿角装扮", str(Wishes.current(sim)))
	decor_friend_checks([2, 1, 1], "换装-红围巾小鹿角")
	decor_contain_checks(sphere, "换装-红围巾小鹿角")
	decor_gap_checks("换装-红围巾小鹿角")
	await yard_view("Globe-Dressed-Antler-Front", Vector3(5.35, 1.8, 9.1),
			Vector3(4.904, 1.68, 7.302), 42.0)
	sim.done["yard_snow"] = {"v": 1, "scarf": 0, "face": 2, "hat": 0,
			"memory": -1, "rounds": 0, "bare": true}
	decor.paint(sim, 1)
	await process_frame
	yard_check(Wishes.current(sim) == [0, 2, -1], "裸头记录读出不戴帽", str(Wishes.current(sim)))
	decor_friend_checks([0, 2, -1], "换装-裸头")
	decor_gap_checks("换装-裸头")
	await yard_view("Globe-Bare-Front", Vector3(5.35, 1.8, 9.1),
			Vector3(4.904, 1.68, 7.302), 42.0)
	sim.done["yard_snow"] = {"v": 1, "scarf": 2, "face": 1, "hat": 2,
			"memory": 2, "rounds": 1}
	decor.paint(sim, 1)
	await process_frame
	yard_check(Wishes.current(sim) == [], "坏档整条拒绝读出空造型", str(Wishes.current(sim)))
	decor_friend_checks([0, 1, -1], "坏档负例")
	await yard_view("Globe-Bad-Record-Front", Vector3(5.35, 1.8, 9.1),
			Vector3(4.904, 1.68, 7.302), 42.0)
	sim.days.night.settings.globe = 2
	sim.time = 20.0
	decor.paint(sim, 1)
	await process_frame
	var drift_a: Vector3 = decor.flakes[0].position
	sim.time = 24.0
	decor.paint(sim, 1)
	await process_frame
	var drift_b: Vector3 = decor.flakes[0].position
	yard_check(drift_a.distance_to(drift_b) > .001, "雪花随时间飘动",
			str(drift_a) + " -> " + str(drift_b))
	await yard_view("Globe-Flakes-Move", Vector3(4.16, 1.7, 7.62),
			Vector3(4.904, 1.48, 7.302), 40.0)
	decor.paint(sim, 1)
	await process_frame
	var shown := 0
	for j in decor.keepsakes.size():
		var token: Node3D = decor.keepsakes[j]
		var spot: int = visits.slots.find(j)
		if spot >= 0:
			shown += 1
			yard_check(token.visible, "挂件%d 在展" % j)
			yard_check(token.position.distance_to(
					Vector3(3.32 + spot * 1.24, 2.24, 1.52)) < .01,
					"挂件%d 展架位" % j, str(token.position))
		else:
			yard_check(not token.visible, "挂件%d 收起" % j)
	yard_check(shown == 2, "展架同时摆两枚小物", str(shown))
	var star_up := 0
	for j in decor.stars.size():
		if decor.stars[j].visible:
			star_up += 1
	yard_check(star_up == 11, "灯串星星全部挂载可见", str(star_up))
	await yard_view("Keepsake-Shelf", Vector3(5.18, 2.62, 3.35),
			Vector3(5.18, 2.2, 1.55), 46.0)
	yard_check(decor.mugs.visible, "热可可摆上茶桌")
	yard_check(decor.vapors.visible, "茶桌热气开启")
	await yard_view("Tea-Mugs-Steam", Vector3(6.55, 1.62, 4.95),
			Vector3(7.72, 1.2, 6.46), 44.0)
	yard_check(decor.steam.size() >= 6, "茶桌热气至少壶嘴加五杯沿", str(decor.steam.size()))
	var steam_up := 0
	for j in decor.steam.size():
		if decor.steam[j].visible:
			steam_up += 1
	yard_check(steam_up == decor.steam.size(), "使用茶具后杯口壶嘴薄雾全开",
			str(steam_up) + "/" + str(decor.steam.size()))
	for v in 3:
		sim.days.night.settings.tea = v
		decor.paint(sim, 1)
		await process_frame
		var want: float = [0.0, PI * .5, PI][v]
		yard_check(absf(decor.tea.rotation.y - want) < .01,
				"茶壶朝向随设置%d正确" % v, str(decor.tea.rotation.y))
	sim.days.night.settings.tea = 0
	decor.paint(sim, 1)
	await process_frame
	decor_walk_checks(sphere)
	await yard_view("Globe-Wide-Living", Vector3(11.6, 2.6, 2.0),
			Vector3(4.9, 1.5, 7.3), 55.0)
	var rec_saved := {"v": 1, "scarf": 2, "face": 1, "hat": 1,
			"memory": 2, "rounds": 1, "keepsake": [1, 1]}
	sim.done["yard_snow"] = rec_saved.duplicate(true)
	decor.paint(sim, 1)
	await process_frame
	var saved_ok: bool = sim.save_at(game.user_save, 0, false, null, 350,
			Callable(game.autosave, "prepare_save"))
	yard_check(saved_ok, "生产存档写入", str(sim.last_save_result))
	yard_check(FileAccess.file_exists(game.user_save), "存档文件落盘")
	sim.done["yard_snow"] = {"v": 1, "scarf": 0, "face": 0, "hat": 0,
			"memory": -1, "rounds": 0}
	decor.paint(sim, 1)
	await process_frame
	decor_friend_checks([0, 0, 0], "篡改后回退记录默认")
	var loaded_ok: bool = game.autosave.read(game)
	yard_check(loaded_ok, "生产读档成功")
	game.resume_loaded()
	await process_frame
	sim = game.sim
	var back: Variant = sim.done.get("yard_snow", {})
	var same := back is Dictionary and (back as Dictionary).size() == rec_saved.size()
	if same:
		for key: String in rec_saved:
			if back.get(key) != rec_saved[key]:
				same = false
	yard_check(same, "读档后记录完整保留(含 keepsake)", str(back))
	decor = game.art.decor
	decor.paint(sim, 1)
	await process_frame
	decor_friend_checks([2, 1, 1], "读档后水晶球恢复装扮")
	decor_contain_checks(sphere, "读档后")
	decor_gap_checks("读档后")
	await yard_view("Globe-After-Load-Front", Vector3(5.35, 1.8, 9.1),
			Vector3(4.904, 1.68, 7.302), 42.0)
	var file := FileAccess.open(folder + "DECOR_REPORT.txt", FileAccess.WRITE)
	if file != null:
		file.store_line("mode=winter-decor-globe")
		file.store_line("states=default-no-record/dressed-antler/bare/load-restore")
		for note in shell_notes:
			file.store_line(note)
		file.store_line("checks=%d failures=%d photos=%d" % [yard_checks, failures, photos])
		file.close()
	print("WINTER_DECOR checks=", yard_checks, " failures=", failures, " photos=", photos)
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await create_timer(.18).timeout
	game.free()
	await process_frame
	print("SPRUCE_VIEWS ", photos, " photos, ", failures, " failures")
	quit(0 if failures == 0 and photos > 0 and yard_checks > 0 else 1)
