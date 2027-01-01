extends SceneTree
## WorkBuddy HY 独立验收：自主日常真实触发、边界、任务/剧情/摇杆打断、无头与隔离实拍。
## 只读生产代码，使用独立隔离用户目录和存档；不写生产配置、不碰玩家档。

const Life = preload("res://snow_street/life.tscn")
const Sim = preload("res://snow_street/life_state.gd")
const Autonomous = preload("res://snow_street/autonomous_daily.gd")
const Furniture = preload("res://snow_street/family_furniture.gd")
const SLOT := "user://hy_autonomous_daily.cfg"
const DT := 0.06

var app: Node
var sim
var moments
var daily
var checks := 0
var failures := 0
var images := 0
var output := ""
var rendered := false
var screenshot := false

func _initialize() -> void:
	output = OS.get_environment("APPDATA").replace("\\", "/").simplify_path() + "/"
	var user := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	var args := OS.get_cmdline_user_args()
	screenshot = "--hy-autonomous-shot" in args
	rendered = DisplayServer.get_name() != "headless"
	var isolated := "--isolated" in args and "/builds/verify/" in user and user.begins_with(output.to_lower())
	if not isolated or AudioServer.get_driver_name() != "Dummy":
		printerr("只允许独立用户目录、隔离验证和 Dummy 声音驱动")
		quit(2)
		return
	if screenshot and not rendered:
		printerr("实拍分支需要隔离图形桌面")
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok

func frames(n := 3) -> void:
	for step in n:
		await process_frame

func shot(name: String) -> void:
	if not rendered:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(not image.is_empty() and image.save_png(output + name + ".png") == OK, "截图 " + name)
	images += 1

func setup_game() -> void:
	app = Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.music.enabled = false
	app.eve.audio = false
	app.chatter.enabled = false
	app.user_save = SLOT
	app.autosave.bind(SLOT, true)
	app.allow_ground = true
	sim = app.sim
	moments = app.art.moments
	daily = moments.autonomous

func reset_scene() -> void:
	app.interrupt_moment()
	moments.reset()
	moments.rng.seed = 20270101
	moments.delay = 0.0
	moments.quiet = 0.0
	sim.pace = 1.0
	sim.story = 0.0
	sim.meeting = false
	sim.manual = false
	sim.tracks_occupant = -1
	sim.selected = 0
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.history.clear()
	sim.minutes = 750.0
	sim.date = 24
	sim.time = 100.0
	sim.days.tale.key = "daily"
	sim.days.tale.line = 0
	sim.days.tale.away = false
	sim.days.tale.auto_read = true
	sim.days.tale.bear = -1
	sim.days.tale.puck = -1
	sim.days.tale.bowl = -1
	sim.days.purse.unlock()
	sim.days.night.active = -1
	sim.days.night.ending = false
	sim.days.night.closer = false
	sim.days.river.fisher = -1
	sim.days.river.host = -1
	sim.days.river.party.clear()
	sim.days.using = ""
	sim.days.until = 0.0
	sim.days.duet.action = ""
	sim.days.habits.invite.clear()
	sim.days.habits.runs.clear()
	app.pointing = false
	app.snapping = false
	app.stop_motion = false
	app.navigating = false
	app.arcade.active = false
	app.north.active = ""
	app.held.clear()
	app.art.table_zone = -1
	app.ui.speaker.hide()
	if app.ui.expanded:
		app.ui.toggle_menu()
	if app.ui.page != "":
		app.ui.show_page("")
	for i in 5:
		sim.clear(i)
		var person: Dictionary = sim.people[i]
		person.zone = 1
		person.p = Sim.PARTY[i]
		person.face = 0.0
		person.auto = false
		person.look = 12
		person.next_idle = sim.time + 999.0
		person.bath_wait = false
	moments.reset()
	moments.rng.seed = 20270101
	moments.delay = 0.0
	daily.nap_cooldown = 0.0

func by_kind(pool: Array, kind: String) -> Dictionary:
	for event in pool:
		if String(event.get("kind", "")) == kind:
			return event
	return {}

func play_frame(dt := DT, direction := Vector2.ZERO) -> void:
	if direction.length_squared() > 0.0:
		app.held[KEY_D] = true
		sim.update(dt, direction, true)
		app.held.clear()
	else:
		sim.update(dt, Vector2.ZERO, true)
	moments.step(app, dt)
	app._update_view(dt)
	app.art.paint(app.camera.position, sim.actor().zone)
	for i in 5:
		app.art.animate(i, sim.at(i))
	moments.after_paint(app)

func drive_until(condition: Callable, limit: int) -> bool:
	for step in limit:
		if condition.call():
			return true
		play_frame()
	return condition.call()

func closest_pair() -> void:
	var points: Array = [Sim.PARTY[0], Sim.PARTY[0] + Vector2(-0.95, 0.0),
		Sim.PARTY[0] + Vector2(0.95, 0.0), Sim.PARTY[0] + Vector2(0.0, 0.95),
		Sim.PARTY[0] + Vector2(0.0, -0.95)]
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = 1
		sim.people[i].p = points[i]
		check(sim.nav.allows(1, points[i]), "近身站位可站 %d" % i)

func snapshot_state() -> Dictionary:
	return {
		"bag": sim.bag.dump(),
		"purse": sim.days.purse.save(),
		"furniture": sim.days.furniture.save(),
		"done": sim.done.duplicate(true),
		"book": sim.book.duplicate(true),
		"teams": sim.teams.duplicate(true),
		"auto": sim.people.map(func(person): return person.auto),
		"selected": sim.selected,
	}

func baseline_checks() -> void:
	reset_scene()
	check(sim.teams == [[0, 1, 2, 3, 4]], "默认整队")
	check(sim.people.all(func(person): return not person.auto), "初始自由活动关闭")
	var pool: Array = daily.list(app, 0.0)
	check(not by_kind(pool, "nudge").is_empty(), "默认整队原地呼应真实抽池")
	check(by_kind(pool, "echo_nobi").is_empty(), "默认初始站位不误触拥抱贴身")
	check(daily.list(app, 0.0).all(func(event): return bool(event.get("daily", false))), "抽池带自主标记")

	var bag0: Dictionary = sim.bag.dump()
	var purse0: Dictionary = sim.days.purse.save()
	var state0 := snapshot_state()
	var save_path := ProjectSettings.globalize_path(SLOT)
	check(sim.save_at(SLOT), "隔离存档可写")
	var hash0 := FileAccess.get_md5(save_path)
	var started := drive_until(func(): return not moments.current.is_empty(), 100)
	check(started, "真实 step 自然触发伙伴互动")
	if started:
		var live: Dictionary = moments.current.duplicate()
		check(bool(live.get("daily", false)), "真实触发是自主日常")
		check(String(live.get("kind", "")) in Autonomous.KINDS, "触发不是空标志 " + String(live.get("kind", "")))
		var lead := int(live.get("lead", -1))
		var lead_pose: Dictionary = {}
		var poses_changed := false
		for step in 14:
			play_frame()
			var current_pose: Dictionary = moments.frame(app, lead)
			if not lead_pose.is_empty() and not current_pose.is_empty() and str(current_pose) != str(lead_pose):
				poses_changed = true
			if not current_pose.is_empty() and current_pose.get("pose") is Dictionary:
				lead_pose = current_pose
			if moments.current.is_empty():
				break
		check(not lead_pose.is_empty(), "触发后真实姿势生效")
		check(poses_changed, "姿势随真实时间推进")
		check(moments.bubble.speaker == -1 and not moments.bubble.visible, "自主日常无对白气泡")
		check(sim.bag.dump() == bag0 and sim.days.purse.save() == purse0, "自主互动不花钱不消耗")
		check(sim.teams == state0.teams and sim.people.map(func(person): return person.auto) == state0.auto, "不改队伍和自由开关")
		check(sim.people[0].p == Sim.PARTY[0], "主控站位不动")
		check(FileAccess.get_md5(save_path) == hash0, "自主互动不写存档")
		moments.halt()

func division_checks() -> void:
	reset_scene()
	closest_pair()
	var pool: Array = daily.list(app, 0.0)
	check(["nudge", "echo_yesbi", "echo_nobi"].all(func(kind): return not by_kind(pool, kind).is_empty()), "五只分工三类近身互动齐备")
	var lead_n: Dictionary = by_kind(pool, "nudge")
	check(int(lead_n.get("lead", -1)) == 0 and int(lead_n.get("friend", -1)) == 1, "Nobi 主动肩碰 Bobo")
	check(int(by_kind(pool, "echo_yesbi").get("lead", -1)) == 2, "Bibi 先起、Yesbi 模仿")
	check(int(by_kind(pool, "echo_nobi").get("friend", -1)) == 1, "Nobi/Bobo 贴贴回应分工")
	var seen: Array = []
	for turn in 4:
		var event: Dictionary = by_kind(daily.list(app, 0.0), "nudge")
		seen.append(int(event.get("friend", -1)))
		daily.note(event)
	check(seen == [1, 3, 2, 4], "Nobi 搭档轮换 " + str(seen))
	check(float(by_kind(daily.list(app, 0.0), "nudge").get("weight", 99.0)) < 3.95, "重复组合权重下降")

func detached_checks() -> void:
	reset_scene()
	closest_pair()
	sim.select(0)
	sim.teams = [[0], [1, 2, 3, 4]]
	var pool: Array = daily.list(app, 0.0)
	check(pool.is_empty(), "拆队后默认整队原地呼应停手")
	check(daily.nap_cooldown >= 0.0 and not daily.active(), "拆队不遗留趴睡标志")
	var purse0: Dictionary = sim.days.purse.save()
	var bag0: Dictionary = sim.bag.dump()
	for step in 90:
		play_frame()
	check(sim.people[0].p == Sim.PARTY[0], "拆队主控不动")
	check(sim.days.purse.save() == purse0 and sim.bag.dump() == bag0, "拆队不花钱不动物资")
	check(moments.current.is_empty(), "拆队不擅自起演")
	sim.teams = [[0, 1, 2, 3, 4]]

func auto_and_nap_checks() -> void:
	reset_scene()
	check(sim.save_at(SLOT), "趴睡测试写隔离档")
	var save_path := ProjectSettings.globalize_path(SLOT)
	var hash0 := FileAccess.get_md5(save_path)
	check(daily.can_start_nap(app), "整队停稳可启动 Banban 选座")
	check(daily.try_start_nap(app), "真实选座进入走位")
	check(daily.nap_phase == "approach", "走位阶段")
	check(sim.people[3].tasks.size() == 1 and sim.people[2].tasks.size() == 1, "Banban 与 Bibi 各领内部任务")
	var reached := drive_until(func(): return not moments.current.is_empty(), 500)
	check(reached, "Banban/Bibi 真实走到座位")
	if not reached:
		return
	check(moments.current.get("kind") == "nap_form" and bool(moments.current.get("daily", false)), "到达后真实趴睡")
	var slots: Array = moments.current.get("nap_slots", [])
	check(slots.size() == 2 and slots[0] in range(5) and slots[1] in range(5) and slots[0] == 0 and slots[1] == 1,
			"首轮落在沙发与相邻陪座 " + str(slots))
	check(sim.people[2].p.distance_to(Furniture.LANDINGS[int(slots[1])]) <= 0.18, "Bibi 实际在陪座落脚点")
	check(sim.people[3].p.distance_to(Furniture.LANDINGS[int(slots[0])]) <= 0.18, "Banban 实际在沙发落脚点")
	check(Furniture._reserved(sim.people[2]) == int(slots[1]) and Furniture._reserved(sim.people[3]) == int(slots[0]),
			"座位逻辑占用防重复落座")
	for step in 35:
		play_frame()
	var banban: Dictionary = moments.frame(app, 3)
	var bibi: Dictionary = moments.frame(app, 2)
	check(not banban.is_empty() and not bibi.is_empty(), "趴睡与陪睡都产出真实姿势")
	check(String(banban.get("kind", "")) == "nap_form" and String(bibi.get("kind", "")) == "nap_guard", "角色分工与睡姿匹配")
	check((banban.offset - (Furniture.SEATS[int(slots[0])] - sim.at(3))).length() < 0.05, "Banban 趴到沙发软垫")
	check((bibi.offset - (Furniture.SEATS[int(slots[1])] - sim.at(2))).length() < 0.05, "Bibi 落到陪座软垫")
	check(sim.people[0].p == Sim.PARTY[0], "趴睡时主控不动")
	var state0 := snapshot_state()
	for step in 5:
		play_frame()
	check(sim.bag.dump() == state0.bag and sim.days.purse.save() == state0.purse and sim.days.furniture.save() == state0.furniture,
			"趴睡不动钱物家具")
	check(absf(app.art.shadows[3].position.x - app.art.models[3].position.x) < 0.01, "趴睡影子跟随模型水平位置")
	check(absf(app.art.shadows[3].position.y - (sim.at(3).y + 0.016)) < 0.01, "趴睡影子贴地不浮空")
	var finished := drive_until(func(): return moments.current.is_empty(), 900)
	check(finished, "趴睡自然收尾")
	check(not daily.active() and sim.people[2].tasks.is_empty() and sim.people[3].tasks.is_empty(), "收尾不残留空标志和内部任务")
	check(FileAccess.get_md5(save_path) == hash0, "趴睡全程不写存档")

func interruption_checks() -> void:
	for target in [1, 3]:
		reset_scene()
		closest_pair()
		var event := make_live_event(target)
		moments.start(app, event)
		check(not moments.current.is_empty(), "准备打断测试的真实近身互动 %d" % target)
		var kept: bool = sim.queue(target, 1, sim.people[target].p + Vector2(0.3, 0.0), "玩家安排")
		check(kept, "任务真实入队 %d" % target)
		play_frame()
		check(moments.current.is_empty(), "任务打断自主演出 %d" % target)
		check(sim.people[target].tasks.size() >= 1 and sim.people[target].tasks[0].label == "玩家安排", "玩家任务保留 %d" % target)
		sim.clear(target)

	reset_scene()
	closest_pair()
	var started: bool = drive_until(func(): return not moments.current.is_empty(), 100)
	check(started, "准备剧情打断的真实互动")
	sim.story = 0.4
	play_frame()
	check(moments.current.is_empty(), "剧情打断自主演出")
	sim.story = 0.0

	reset_scene()
	closest_pair()
	started = drive_until(func(): return not moments.current.is_empty(), 100)
	check(started, "准备摇杆打断的真实互动")
	var before: Vector2 = sim.people[0].p
	play_frame(DT, Vector2(1.0, 0.0))
	check(sim.manual, "摇杆输入真实接管")
	check(moments.current.is_empty(), "摇杆打断自主演出")
	check(sim.people[0].p != before, "主控按摇杆移动")
	sim.clear(0)
	sim.manual = false

	reset_scene()
	check(daily.try_start_nap(app), "准备暂停打断的趴睡走位")
	sim.pace = 0.0
	play_frame()
	check(not daily.active() and sim.people[2].tasks.is_empty() and sim.people[3].tasks.is_empty(), "暂停立即收回趴睡")
	sim.pace = 1.0

func make_live_event(friend: int) -> Dictionary:
	var lead := 0
	var kind := "echo_nobi" if friend == 1 else "nudge"
	return {"kind": kind, "daily": true, "lead": lead, "friend": friend,
		"ids": [lead, friend], "variant": 0, "length": 6.4 if kind == "echo_nobi" else 5.8,
		"item": "", "owner": -1}

func recovery_checks() -> void:
	reset_scene()
	var state0 := snapshot_state()
	check(sim.save_at(SLOT), "恢复测试写隔离档")
	var cfg: ConfigFile = sim.snapshot()
	var district: Node = load("res://snow_street/district.scn").instantiate()
	var paths: Array = district.get_meta("paths")
	district.free()
	var restored = Sim.new(paths)
	check(restored.read_config(cfg), "隔离档真实恢复")
	check(restored.bag.dump() == state0.bag and restored.days.purse.save() == state0.purse, "恢复后钱物一致")
	check(restored.teams == state0.teams and restored.selected == state0.selected, "恢复后编队主控一致")
	var probe = load("res://snow_street/autonomous_daily.gd").new()
	probe.sanitize(restored)
	check(not probe.active() and restored.people[2].tasks.is_empty() and restored.people[3].tasks.is_empty(),
			"读档清理内部演出任务")

func closer_shot(name: String, focus_pos: Vector3, camera_pos: Vector3) -> void:
	app.yaw = 0.0
	app.oblique = false
	app.bird = false
	app.stop_motion = true
	await frames(2)
	app.camera.position = camera_pos
	app.camera.look_at(focus_pos + Vector3(0.0, 0.42, 0.0))
	app.camera.force_update_transform()
	await frames(2)
	await shot(name)

func visual_checks() -> void:
	reset_scene()
	check(daily.try_start_nap(app), "实拍触发 Banban 选座")
	var reached := drive_until(func(): return not moments.current.is_empty(), 500)
	check(reached, "实拍 Banban/Bibi 到座")
	if not reached:
		return
	var slots: Array = moments.current.get("nap_slots", [])
	var sofa: Vector3 = (Furniture.SEATS[int(slots[0])] + Furniture.SEATS[int(slots[1])]) * 0.5
	sofa.y = 0.0
	sim.people[0].p = Vector2(2.4, 12.35)
	sim.people[1].p = Vector2(1.7, 12.65)
	sim.people[4].p = Vector2(3.3, 12.6)
	for step in 90:
		play_frame()
		var banban: Dictionary = moments.frame(app, 3)
		var bibi: Dictionary = moments.frame(app, 2)
		if moments.elapsed > 2.0:
			break
	check(not moments.frame(app, 3).is_empty() and not moments.frame(app, 2).is_empty(), "实拍帧角色有真实姿势")
	await closer_shot("hy_nap_sofa", sofa, sofa + Vector3(0.0, 2.75, 3.45))
	await closer_shot("hy_nap_side", sofa, sofa + Vector3(-2.1, 2.45, 3.15))

	for target in [1, 4]:
		reset_scene()
		closest_pair()
		moments.start(app, make_live_event(target))
		check(not moments.current.is_empty(), "实拍触发近身互动 %d" % target)
		for step in 18:
			play_frame()
		var close_focus: Vector3 = (sim.at(0) + sim.at(target)) * 0.5
		close_focus.y = 0.0
		await closer_shot("hy_closeup_%d" % target, close_focus, close_focus + Vector3(0.0, 2.55, 3.25))
	moments.halt()

func run() -> void:
	setup_game()
	if screenshot:
		await visual_checks()
		print("HY_AUTONOMOUS_VISUAL checks=%d failures=%d images=%d" % [checks, failures, images])
	else:
		baseline_checks()
		division_checks()
		detached_checks()
		auto_and_nap_checks()
		interruption_checks()
		recovery_checks()
		print("HY_AUTONOMOUS_DAILY checks=%d failures=%d" % [checks, failures])
	app.queue_free()
	await frames(2)
	quit(1 if failures else 0)
