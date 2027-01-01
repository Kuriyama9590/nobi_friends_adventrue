extends SceneTree
## 第二批 05 自主生活独立专测。只在后台无界面、独立用户目录的隔离副本运行。
## 覆盖新事件的真实抽取路径、自然收尾、可见性、角色轮换、钱物不变及介入/暂离。

const Life = preload("res://snow_street/life.tscn")
const Sim = preload("res://snow_street/life_state.gd")
const Autonomous = preload("res://snow_street/autonomous_daily.gd")
const Choices = preload("res://snow_street/companion_choices.gd")
const Furniture = preload("res://snow_street/family_furniture.gd")
const SLOT := "user://hy_autonomous_daily_05.cfg"
const AUTO_SLOT := "user://hy_autonomous_daily_05_away.cfg"
const DT := 0.06

var app: Node
var sim
var moments
var daily
var checks := 0
var failures := 0
var samples: Array[String] = []

func _initialize() -> void:
	var normalized := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	var isolated := "--isolated" in OS.get_cmdline_user_args() and "/builds/verify/" in normalized
	if not isolated or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		printerr("只允许后台无界面、Dummy 声音、独立用户目录的隔离验证")
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok

func sample(text: String) -> void:
	samples.append(text)
	print("SAMPLE ", text)

func approx(a: float, b: float, tolerance: float) -> bool:
	return absf(a - b) <= tolerance

func cleanup_test_slots() -> void:
	for path in [SLOT, AUTO_SLOT] + Array(AutoPaths.paths_for(SLOT)) + Array(AutoPaths.paths_for(AUTO_SLOT)):
		var absolute := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(absolute):
			DirAccess.remove_absolute(absolute)

const AutoPaths = preload("res://snow_street/winter_checkpoint.gd")

func setup_game() -> void:
	cleanup_test_slots()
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
	daily.nap_cooldown = 42.0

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

func trigger_kind(kind: String, selected := 0, clear_recent := false) -> bool:
	if selected != sim.selected:
		sim.select(selected)
	if clear_recent:
		moments.recent.clear()
		moments.previous = -1
	moments.quiet = 0.0
	moments.delay = 0.0
	daily.nap_cooldown = 42.0
	var pool: Array = Choices.list(app, moments.run_left)
	pool.append_array(daily.list(app, moments.run_left))
	var found := -1
	for candidate in range(1, 4096):
		var probe_rng := RandomNumberGenerator.new()
		probe_rng.seed = candidate
		var chosen: Dictionary = Choices.choose(pool, moments.recent, moments.previous, probe_rng)
		if String(chosen.get("kind", "")) == kind:
			found = candidate
			break
	if found < 0:
		printerr("NO_KIND ", kind, " pool=", pool.map(func(event): return String(event.get("kind", ""))),
			" eligible=", daily._eligible_ids(app), " selected=", sim.selected,
			" allowed=", daily._allowed(sim), " hidden_turn=", daily.hide_turn)
		return false
	moments.rng.seed = found
	play_frame()
	if kind in Autonomous.STAGED_KINDS:
		return daily.route_kind == kind and daily.route_phase == "approach"
	return not moments.current.is_empty() and String(moments.current.get("kind", "")) == kind

func invariants() -> Dictionary:
	return {
		"bag": sim.bag.dump(),
		"purse": sim.days.purse.save(),
		"furniture": sim.days.furniture.save(),
		"kitchen": sim.days.kitchen.save(),
		"photos": sim.days.photos.duplicate(true),
		"wall": sim.days.wall.save(),
		"done": sim.done.duplicate(true),
		"book": sim.book.duplicate(true),
		"teams": sim.teams.duplicate(true),
		"auto": sim.people.map(func(person): return person.auto),
		"selected": sim.selected,
		"dirty_dishes": sim.dirty_dishes,
		"tree_on": sim.tree_on,
	}

func camera_state() -> Dictionary:
	return {"pos": app.camera.global_position, "basis": app.camera.global_basis, "yaw": app.yaw}

func camera_still(before: Dictionary, tolerance := 0.06) -> bool:
	var pos: Vector3 = before.pos
	var basis_before: Basis = before.basis
	var now: Basis = app.camera.global_basis
	var dot_ok := basis_before.x.dot(now.x) > 0.999 and basis_before.y.dot(now.y) > 0.999 \
			and basis_before.z.dot(now.z) > 0.999
	return pos.distance_to(app.camera.global_position) <= tolerance and dot_ok \
			and absf(float(before.yaw) - app.yaw) < 0.0001

func own_tasks_for(who: int) -> int:
	var count := 0
	for task in sim.people[who].tasks:
		if task is Dictionary and String(task.get("kind", "")) == "" \
				and String(task.get("item", "")) in Autonomous.OWN_ITEMS:
			count += 1
	return count

func total_own_tasks() -> int:
	var count := 0
	for who in 5:
		count += own_tasks_for(who)
	return count

func all_tasks_empty() -> bool:
	return sim.people.all(func(person): return person.tasks.is_empty())

func observer_positions(observers: Array) -> Dictionary:
	var result := {}
	for raw in observers:
		var who := int(raw)
		result[who] = sim.people[who].p
	return result

func observers_still(before: Dictionary) -> bool:
	for raw in before.keys():
		if sim.people[int(raw)].p.distance_to(before[raw]) > 0.001:
			return false
	return true

func models_and_shadows_visible(ids: Array) -> bool:
	for raw in ids:
		var who := int(raw)
		if not app.art.models[who].visible or not app.art.shadows[who].visible:
			return false
	return true

func shadows_follow(ids: Array) -> bool:
	for raw in ids:
		var who := int(raw)
		var model: Node3D = app.art.models[who]
		var shadow: Node3D = app.art.shadows[who]
		if absf(shadow.position.x - model.position.x) > 0.012 or absf(shadow.position.z - model.position.z) > 0.012:
			return false
		if absf(shadow.position.y - (sim.at(who).y + 0.016)) > 0.012:
			return false
	return true

func descriptor_checks() -> void:
	reset_scene()
	var pool: Array = daily.list(app, 0.0)
	check(not by_kind(pool, "bibi_read").is_empty(), "默认安静抽池含 Bibi 独处阅读")
	check(not by_kind(pool, "bobo_kitchen").is_empty(), "默认安静抽池含 Bobo 厨房小事")
	check(not by_kind(pool, "banban_pad").is_empty(), "默认安静抽池含 Banban 换垫")
	check(not by_kind(pool, "nobi_play").is_empty(), "默认安静抽池含 Nobi 新玩闹")
	check(by_kind(pool, "hide_seek").is_empty(), "主控是 Nobi 时不把主控排进捉迷藏走位")
	var bib: Dictionary = by_kind(pool, "bibi_read")
	check(int(bib.get("lead", -1)) == 2 and int(bib.get("friend", -2)) == -1 and bib.get("ids", []) == [2],
			"Bibi 阅读为单人事件")
	var bob: Dictionary = by_kind(pool, "bobo_kitchen")
	check(int(bob.get("lead", -1)) == 1 and (bob.get("target", Vector2.INF) as Vector2).distance_to(Autonomous.KITCHEN_COUNTER) < 0.01
			and sim.nav.allows(1, Autonomous.KITCHEN_COUNTER), "Bobo 厨房目标为可达料理台前")
	var pad: Dictionary = by_kind(pool, "banban_pad")
	var pad_slot := int(pad.get("slot", -1))
	check(pad_slot in range(5) and Furniture._reserved(sim.people[3]) == -1
			and sim.nav.solve(1, sim.people[3].p, Furniture.LANDINGS[pad_slot]).size() > 0,
			"Banban 候选垫位空置且可达")
	var play: Dictionary = by_kind(pool, "nobi_play")
	var play_friend := int(play.get("friend", -1))
	check(int(play.get("lead", -1)) == 0 and play_friend in [1, 2, 3, 4]
			and sim.people[0].p.distance_to(sim.people[play_friend].p) >= Autonomous.CONTACT_MIN
			and sim.people[0].p.distance_to(sim.people[play_friend].p) <= Autonomous.CONTACT_MAX,
			"Nobi 新玩闹选到可接触朋友")
	sim.select(2)
	pool = daily.list(app, 0.0)
	var hide: Dictionary = by_kind(pool, "hide_seek")
	check(not hide.is_empty() and int(hide.get("hider", -1)) == 0 and int(hide.get("seeker", -1)) == 4,
			"主控换成 Bibi 后抽池出现首轮 Nobi 藏、Yesbi 找")
	if not hide.is_empty():
		check(sim.nav.solve(1, sim.people[0].p, hide.hide_spot).size() > 0
				and sim.nav.solve(1, sim.people[4].p, hide.watch_spot).size() > 0
				and sim.nav.clear(1, hide.watch_spot, hide.hide_spot),
				"捉迷藏藏点与观看点真实可达且视线保持")
	# 四名可接触朋友齐全时，新玩闹按轮次完整轮换。
	var close_points: Array = [Sim.PARTY[0], Sim.PARTY[0] + Vector2(-0.95, 0.0),
		Sim.PARTY[0] + Vector2(0.95, 0.0), Sim.PARTY[0] + Vector2(0.0, 0.95),
		Sim.PARTY[0] + Vector2(0.0, -0.95)]
	for i in 5:
		sim.clear(i)
		sim.people[i].p = close_points[i]
	sim.select(0)
	var seen_play: Array = []
	for turn in 4:
		var event_play: Dictionary = by_kind(daily.list(app, 0.0), "nobi_play")
		seen_play.append(int(event_play.get("friend", -1)))
		daily.note(event_play)
	check(seen_play == [1, 3, 2, 4], "Nobi 新玩闹四轮朋友轮换 " + str(seen_play))

func bibi_read_checks() -> void:
	reset_scene()
	var inv := invariants()
	var bibi_p: Vector2 = sim.people[2].p
	var hero_p: Vector2 = sim.people[0].p
	check(trigger_kind("bibi_read"), "真实 step 无输入抽中 Bibi 阅读")
	check(String(moments.current.get("kind", "")) == "bibi_read" and bool(moments.current.get("daily", false)),
			"Bibi 阅读以自主事件起演")
	check(sim.people[2].tasks.is_empty() and total_own_tasks() == 0, "Bibi 阅读不排走位任务")
	var started: float = sim.time
	var first_pose := ""
	var pose_changed := false
	var saw_book := false
	var visible_ok := true
	var quiet_ok := true
	var frames := 0
	while not moments.current.is_empty() and frames < 500:
		play_frame()
		frames += 1
		if moments.current.is_empty():
			break
		visible_ok = visible_ok and models_and_shadows_visible([2])
		if not shadows_follow([2]):
			visible_ok = false
		quiet_ok = quiet_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		var fr: Dictionary = moments.frame(app, 2)
		if not fr.is_empty():
			saw_book = saw_book or (String(fr.get("prop", "")) == "Storybook" and float(fr.get("reveal", 0.0)) > 0.75)
			var current_pose := str(fr.get("pose", {}))
			if first_pose == "":
				first_pose = current_pose
			elif current_pose != first_pose:
				pose_changed = true
	var duration: float = sim.time - started
	check(approx(duration, float(Autonomous.LENGTH[&"bibi_read"]), DT * 2.2),
			"Bibi 阅读持续时间真实 %.2f 秒" % duration)
	check(pose_changed and saw_book, "Bibi 阅读有真实翻页姿势与既有 Storybook")
	check(visible_ok and quiet_ok, "Bibi 阅读全程模型影子可见且无对白")
	check(moments.current.is_empty() and not daily.active() and all_tasks_empty(), "Bibi 阅读自然收尾无残留")
	check(sim.people[2].p == bibi_p and sim.people[0].p == hero_p, "Bibi 阅读只动展示关节不挪逻辑站位")
	check(invariants() == inv, "Bibi 阅读不动钱物家具厨房照片队伍与主控")
	sample("bibi_read frames=%d duration=%.2f prop=Storybook logical_delta=0" % [frames, duration])

func bobo_kitchen_checks() -> void:
	reset_scene()
	var inv := invariants()
	var origin: Vector2 = sim.people[1].p
	var observers := observer_positions([0, 2, 3, 4])
	check(trigger_kind("bobo_kitchen"), "真实 step 无输入抽中 Bobo 厨房小事")
	check(daily.active() and daily.route_kind == "bobo_kitchen" and daily.route_phase == "approach",
			"Bobo 厨房先进入真实走位")
	check(sim.people[1].tasks.size() == 1 and own_tasks_for(1) == 1 and own_tasks_for(0) == 0,
			"Bobo 只领一件自己的内部走位任务")
	var task0: Dictionary = sim.people[1].tasks[0]
	check(String(task0.get("item", "")) == Autonomous.KITCHEN_ITEM
			and (task0.goal as Vector2).distance_to(Autonomous.KITCHEN_COUNTER) < 0.01
			and String(task0.get("kind", "x")) == "" and String(task0.get("label", "")) == "厨房 · 翻看食谱",
			"厨房任务目标、标签和归属明确")
	var cam := camera_state()
	var walk_frames := 0
	var saw_moving := false
	var saw_live := false
	var visible_ok := true
	var camera_ok := true
	var observers_ok := true
	while not saw_live and walk_frames < 500:
		play_frame()
		walk_frames += 1
		if not moments.current.is_empty():
			saw_live = true
			break
		saw_moving = saw_moving or bool(sim.people[1].moving)
		visible_ok = visible_ok and models_and_shadows_visible([1])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observers)
	check(saw_live, "Bobo 实际走到料理台前")
	check(saw_moving and visible_ok, "Bobo 步行段有真实移动且模型影子可见")
	check(observers_ok and camera_ok, "Bobo 路过伙伴时不吸附他人、不强制转镜")
	check(sim.people[1].p.distance_to(Autonomous.KITCHEN_COUNTER) <= 0.13, "Bobo 落脚到可达料理台点")
	check(String(moments.current.get("kind", "")) == "bobo_kitchen", "到点后接正式自主姿态")
	var live_start: float = sim.time
	var saw_book := false
	var first_pose := ""
	var pose_changed := false
	var live_frames := 0
	var quiet_ok := true
	while not moments.current.is_empty() and live_frames < 500:
		play_frame()
		live_frames += 1
		if moments.current.is_empty():
			break
		visible_ok = visible_ok and models_and_shadows_visible([1])
		quiet_ok = quiet_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observers)
		var fr: Dictionary = moments.frame(app, 1)
		if not fr.is_empty():
			saw_book = saw_book or (String(fr.get("prop", "")) == "Storybook" and float(fr.get("reveal", 0.0)) > 0.75)
			var pose_text := str(fr.get("pose", {}))
			if first_pose == "":
				first_pose = pose_text
			elif pose_text != first_pose:
				pose_changed = true
	var live_duration: float = sim.time - live_start
	check(approx(live_duration, float(Autonomous.LENGTH[&"bobo_kitchen"]), DT * 2.2),
			"Bobo 厨房演出持续 %.2f 秒" % live_duration)
	check(saw_book and pose_changed, "Bobo 厨房有既有 Storybook 与翻看姿态")
	check(quiet_ok, "Bobo 厨房姿态期间无对白")
	check(not moments.current.is_empty() or daily.route_phase == "return", "Bobo 演出后切入真实回程")
	check(daily.active() and daily.route_kind == "bobo_kitchen" and daily.route_phase == "return",
			"Bobo 回程阶段独立于演出标记")
	check(sim.people[1].tasks.size() == 1 and String(sim.people[1].tasks[0].item) == Autonomous.KITCHEN_RETURN_ITEM,
			"回程任务切为 kitchen_return 不残留厨房占用")
	var back_target: Vector2 = daily.route_event.return_targets[1]
	check(back_target.distance_to(Autonomous.KITCHEN_COUNTER) > 3.0 and sim.nav.allows(1, back_target),
			"回程目标离开料理台且真实可站")
	var return_frames := 0
	while daily.active() and return_frames < 500:
		play_frame()
		return_frames += 1
		visible_ok = visible_ok and models_and_shadows_visible([1])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observers)
	check(not daily.active() and all_tasks_empty(), "Bobo 回到伙伴旁后清空自主任务")
	check(sim.people[1].p.distance_to(back_target) <= 0.13 and sim.people[1].p.distance_to(origin) <= 0.26,
			"Bobo 回程回到原站位附近")
	check(visible_ok and camera_ok and observers_ok, "Bobo 全程可见、不拉人、不转镜")
	check(invariants() == inv, "Bobo 往返不动钱物厨房家具照片队伍或代买状态")
	sample("bobo_kitchen walk_frames=%d live=%.2f return_frames=%d back_delta=%.3f camera_fixed=true" % [
		walk_frames, live_duration, return_frames, sim.people[1].p.distance_to(origin)])

func run_banban_round(round_index: int) -> Dictionary:
	check(trigger_kind("banban_pad", 0, round_index > 0), "Banban 换垫第 %d 轮由真实 step 抽中" % (round_index + 1))
	var slot := int(daily.route_event.get("slot", -1))
	var info := {"slot": slot, "frames_walk": 0, "frames_live": 0, "duration": 0.0, "rested": false}
	check(slot in range(5) and daily.route_kind == "banban_pad" and daily.route_phase == "approach", "Banban 换垫进入走位")
	check(sim.people[3].tasks.size() == 1 and own_tasks_for(3) == 1, "Banban 只领自己的座位任务")
	var task: Dictionary = sim.people[3].tasks[0]
	check(String(task.get("item", "")) == Autonomous.NAP_ITEM_BANBAN and String(task.get("kind", "x")) == ""
			and int(task.get("nap_slot", -1)) == slot and task.goal == Furniture.LANDINGS[slot]
			and String(task.get("label", "")) == Furniture.LABELS[slot] and float(task.get("duration", 0.0)) == Furniture.NAP_HOLD,
			"Banban 换垫复用家具可识别的座位占用字段")
	check(Furniture._reserved(sim.people[3]) == slot and not (slot in sim.days.furniture._free_slots(sim)),
			"Banban 占住目标软垫不重复落座")
	var origin: Vector2 = sim.people[3].p
	var observers := observer_positions([0, 1, 2, 4])
	var cam := camera_state()
	var eyes_ok := true
	var camera_ok := true
	var observers_ok := true
	while moments.current.is_empty() and int(info.frames_walk) < 500:
		play_frame()
		info.frames_walk += 1
		eyes_ok = eyes_ok and models_and_shadows_visible([3])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observers)
		if not daily.active():
			break
	check(String(moments.current.get("kind", "")) == "banban_pad" and daily.route_phase == "live", "Banban 到垫后进入自主姿态")
	check(sim.people[3].p.distance_to(Furniture.LANDINGS[slot]) <= 0.13,
			"Banban 步行到真实落脚点 %s" % str(Furniture.LANDINGS[slot]))
	var live_start: float = sim.time
	var first_pose := ""
	var changed := false
	var prop_ok := true
	var quiet_ok := true
	var shadow_ok := true
	var on_pad := false
	while not moments.current.is_empty() and int(info.frames_live) < 500:
		play_frame()
		info.frames_live += 1
		if moments.current.is_empty():
			break
		eyes_ok = eyes_ok and models_and_shadows_visible([3])
		shadow_ok = shadow_ok and shadows_follow([3])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observers)
		quiet_ok = quiet_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		var fr: Dictionary = moments.frame(app, 3)
		if not fr.is_empty():
			prop_ok = prop_ok and String(fr.get("kind", "")) == "banban_pad" and String(fr.get("prop", "")) == ""
			var pose_text := str(fr.get("pose", {}))
			if first_pose == "":
				first_pose = pose_text
			elif pose_text != first_pose:
				changed = true
			if moments.elapsed > 1.15 and moments.elapsed < float(moments.current.length) - 1.4 and fr.get("offset") is Vector3:
				var target: Vector3 = Furniture.SEATS[slot] - sim.at(3)
				if (fr.offset as Vector3).distance_to(target) < 0.06:
					on_pad = true
	info.duration = sim.time - live_start
	check(approx(float(info.duration), float(Autonomous.LENGTH[&"banban_pad"]), DT * 2.2),
			"Banban 换垫演出持续 %.2f 秒" % float(info.duration))
	check(changed and prop_ok and on_pad, "Banban 在目标软垫上蜷身变化且不伪造道具")
	check(eyes_ok and shadow_ok and quiet_ok, "Banban 换垫全程可见、影子贴地、无对白")
	check(moments.current.is_empty() and not daily.active() and all_tasks_empty(), "Banban 换垫自然收尾且座位占用清空")
	check(Furniture._reserved(sim.people[3]) == -1 and int(daily.pad_last_slot) == slot, "换垫结束释放占用并记住刚用软垫")
	check(sim.people[3].p.distance_to(origin) > 0.3 and sim.people[3].p.distance_to(Furniture.LANDINGS[slot]) <= 0.13,
			"Banban 逻辑位置已换到新的软垫落脚点")
	info["camera_ok"] = camera_ok and observers_ok
	info["rested"] = on_pad and changed
	return info

func banban_pad_checks() -> void:
	reset_scene()
	var inv := invariants()
	var first := run_banban_round(0)
	var inv_mid := invariants()
	check(inv_mid == inv, "Banban 首轮换垫不动钱物家具厨房照片队伍")
	check(int(daily.pad_turn) == 1, "Banban 换垫轮次推进一次")
	var second := run_banban_round(1)
	check(int(second.slot) != int(first.slot), "Banban 第二轮实际换到另一块软垫 %d→%d" % [int(first.slot), int(second.slot)])
	check(int(daily.pad_turn) == 2 and bool(first.camera_ok) and bool(second.camera_ok) and bool(first.rested) and bool(second.rested),
			"Banban 两轮换垫均完成可见演出且不吸附不转镜")
	check(invariants() == inv, "Banban 两轮换垫钱物家具厨房照片队伍不变")
	sample("banban_pad round0 slot=%d walk=%d live=%.2f | round1 slot=%d walk=%d live=%.2f" % [
		int(first.slot), int(first.frames_walk), float(first.duration),
		int(second.slot), int(second.frames_walk), float(second.duration)])

func run_hide_round(round_index: int) -> Dictionary:
	var expected_hider := 0 if round_index == 0 else 4
	var expected_seeker := 4 - expected_hider
	check(trigger_kind("hide_seek", 2, round_index > 0), "捉迷藏第 %d 轮由真实 step 抽中" % (round_index + 1))
	var hider := int(daily.route_event.get("hider", -1))
	var seeker := int(daily.route_event.get("seeker", -1))
	var watch: Vector2 = daily.route_event.get("watch_spot", Vector2.INF)
	var info := {"hider": hider, "seeker": seeker, "watch": watch, "walk": 0, "live": 0, "return": 0, "duration": 0.0}
	check(hider == expected_hider and seeker == expected_seeker, "捉迷藏本轮藏者 %d、寻者 %d 正确换手" % [hider, seeker])
	check(daily.route_kind == "hide_seek" and daily.route_phase == "approach", "捉迷藏先进入真实走位")
	check(sim.people[hider].tasks.size() == 1 and String(sim.people[hider].tasks[0].item) == Autonomous.HIDE_HIDER_ITEM
			and sim.people[hider].tasks[0].goal == Autonomous.HIDE_SPOT
			and String(sim.people[hider].tasks[0].label) == "捉迷藏 · 躲到家具侧",
			"藏者只领一件到家具侧的真实任务")
	check(sim.people[seeker].tasks.size() == 1 and String(sim.people[seeker].tasks[0].item) == Autonomous.HIDE_SEEK_ITEM
			and sim.people[seeker].tasks[0].goal == watch
			and String(sim.people[seeker].tasks[0].label) == "捉迷藏 · 去找伙伴",
			"寻者只领一件到观看点的真实任务")
	check(watch in Autonomous.HIDE_WATCH_SPOTS and watch.distance_to(Autonomous.HIDE_SPOT) >= 1.05
			and sim.nav.clear(1, watch, Autonomous.HIDE_SPOT), "观看点与藏点保持可达视线且位置分离")
	var origins: Dictionary = {hider: sim.people[hider].p, seeker: sim.people[seeker].p}
	var observers: Array = [1, 2, 3]
	var observer_before := observer_positions(observers)
	var selected_before: int = sim.selected
	var cam := camera_state()
	var moved_hider := false
	var moved_seeker := false
	var eyes_ok := true
	var camera_ok := true
	var observer_tasks_ok := true
	var observers_ok := true
	while moments.current.is_empty() and int(info.walk) < 800:
		play_frame()
		info.walk += 1
		moved_hider = moved_hider or bool(sim.people[hider].moving)
		moved_seeker = moved_seeker or bool(sim.people[seeker].moving)
		eyes_ok = eyes_ok and models_and_shadows_visible([hider, seeker])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observer_before)
		for other in observers:
			observer_tasks_ok = observer_tasks_ok and sim.people[other].tasks.is_empty()
		if not daily.active():
			break
	check(String(moments.current.get("kind", "")) == "hide_seek" and daily.route_phase == "live", "藏者与寻者都到位后进入自主演出")
	check(moved_hider and moved_seeker and eyes_ok, "两名参与者真实步行到家具侧和观看点且全程可见")
	check(sim.people[hider].p.distance_to(Autonomous.HIDE_SPOT) <= 0.13
			and sim.people[seeker].p.distance_to(watch) <= 0.13, "藏者与寻者落在真实可达坐标")
	check(observer_tasks_ok and observers_ok and sim.selected == selected_before and camera_ok,
			"捉迷藏走位不拉路过伙伴、不改主控、不强制转镜")
	var live_start: float = sim.time
	var hider_pose_first := ""
	var seeker_pose_first := ""
	var hider_changed := false
	var seeker_changed := false
	var hider_flick := 0.0
	var seeker_flick := 0.0
	var hider_visual_offset := 0.0
	var seeker_visual_offset := 0.0
	var hider_head_delta := 0.0
	var seeker_head_delta := 0.0
	var saw_hider_peek := false
	var saw_seeker_shrug := false
	var props_empty := true
	var quiet_ok := true
	var shadow_ok := true
	var return_planned := false
	var return_targets := {}
	while int(info.live) < 500:
		if moments.current.is_empty():
			if daily.route_phase == "return" and not return_planned:
				return_planned = true
				return_targets = daily.route_event.return_targets.duplicate()
			break
		play_frame()
		info.live += 1
		if moments.current.is_empty():
			if daily.route_phase == "return":
				return_planned = true
				return_targets = daily.route_event.return_targets.duplicate()
			break
		eyes_ok = eyes_ok and models_and_shadows_visible([hider, seeker])
		shadow_ok = shadow_ok and shadows_follow([hider, seeker])
		camera_ok = camera_ok and camera_still(cam)
		quiet_ok = quiet_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		var fh: Dictionary = moments.frame(app, hider)
		var fs: Dictionary = moments.frame(app, seeker)
		if not fh.is_empty():
			props_empty = props_empty and String(fh.get("prop", "")) == "" and String(fh.get("kind", "")) == "hide_seek"
			hider_flick = maxf(hider_flick, absf(float(fh.get("flick", 0.0))))
			hider_visual_offset = maxf(hider_visual_offset, (app.art.models[hider].position - sim.at(hider)).length())
			var hp: Dictionary = fh.get("pose", {})
			if hp.get("head") is Transform3D:
				hider_head_delta = maxf(hider_head_delta, (hp.head as Transform3D).basis.get_euler().length())
			saw_hider_peek = saw_hider_peek or String(fh.get("cel", "")) == "wink"
			var ht := str(hp)
			if hider_pose_first == "":
				hider_pose_first = ht
			elif ht != hider_pose_first:
				hider_changed = true
		if not fs.is_empty():
			props_empty = props_empty and String(fs.get("prop", "")) == "" and String(fs.get("kind", "")) == "hide_seek"
			seeker_flick = maxf(seeker_flick, absf(float(fs.get("flick", 0.0))))
			seeker_visual_offset = maxf(seeker_visual_offset, (app.art.models[seeker].position - sim.at(seeker)).length())
			var sp: Dictionary = fs.get("pose", {})
			if sp.get("head") is Transform3D:
				seeker_head_delta = maxf(seeker_head_delta, (sp.head as Transform3D).basis.get_euler().length())
			saw_seeker_shrug = saw_seeker_shrug or String(fs.get("cel", "")) == "pout"
			var st := str(sp)
			if seeker_pose_first == "":
				seeker_pose_first = st
			elif st != seeker_pose_first:
				seeker_changed = true
	info.duration = sim.time - live_start
	check(approx(float(info.duration), float(Autonomous.LENGTH[&"hide_seek"]), DT * 2.2),
			"捉迷藏演出持续 %.2f 秒" % float(info.duration))
	check(return_planned and moments.current.is_empty() and daily.route_phase == "return",
			"捉迷藏找不到时自然退回真实回程，不假装找到或结算")
	check(hider_changed and seeker_changed, "藏者与寻者均有逐帧变化的真实姿势")
	check(hider_flick > 0.02 and seeker_flick > 0.02 and hider_head_delta > 0.05 and seeker_head_delta > 0.05,
			"探耳与探头由现有头部和耳部关节产生")
	check(hider_visual_offset > 0.035 and seeker_visual_offset > 0.035, "藏到家具侧与寻者侧移不只是逻辑标签")
	check(saw_hider_peek and saw_seeker_shrug, "藏者探头与寻者找不到的自然摊手均有表情帧")
	check(props_empty and quiet_ok and shadow_ok and eyes_ok, "捉迷藏无假道具无对白，角色与影子全程可见贴地")
	var r0: Vector2 = return_targets.get(hider, Vector2.INF)
	var r1: Vector2 = return_targets.get(seeker, Vector2.INF)
	check(r0.is_finite() and r1.is_finite() and r0.distance_to(r1) >= 0.70
			and r0.distance_to(Autonomous.HIDE_SPOT) >= 0.65 and r1.distance_to(Autonomous.HIDE_SPOT) >= 0.65
			and sim.nav.allows(1, r0) and sim.nav.allows(1, r1),
			"回程为两人规划互不重叠的可达安全落点")
	check(sim.people[hider].tasks.size() == 1 and sim.people[seeker].tasks.size() == 1
			and String(sim.people[hider].tasks[0].item) == Autonomous.ROUTE_RETURN_ITEM
			and String(sim.people[seeker].tasks[0].item) == Autonomous.ROUTE_RETURN_ITEM,
			"两人各领独立回程任务")
	while daily.active() and int(info.return) < 600:
		play_frame()
		info.return += 1
		eyes_ok = eyes_ok and models_and_shadows_visible([hider, seeker])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observer_before)
	check(not daily.active() and all_tasks_empty(), "捉迷藏回程结束清空全部自主任务")
	check(sim.people[hider].p.distance_to(r0) <= 0.13 and sim.people[seeker].p.distance_to(r1) <= 0.13,
			"藏者与寻者都落到各自安全回程点")
	check(sim.people[hider].p.distance_to(origins[hider]) <= 0.28 and sim.people[seeker].p.distance_to(origins[seeker]) <= 0.28,
			"换手前两人回到队伍原站位附近")
	check(camera_ok and observers_ok and sim.selected == selected_before, "捉迷藏全程不吸附他人不改主控不转镜")
	info["camera_ok"] = camera_ok and observers_ok
	return info

func hide_seek_checks() -> void:
	reset_scene()
	sim.select(2)
	var inv := invariants()
	var first := run_hide_round(0)
	check(invariants() == inv and int(daily.hide_turn) == 1, "首轮捉迷藏不改钱物队伍且轮次推进")
	var second := run_hide_round(1)
	check(int(second.hider) == 4 and int(second.seeker) == 0
			and (second.watch as Vector2) in Autonomous.HIDE_WATCH_SPOTS
			and (second.watch as Vector2).distance_to(Autonomous.HIDE_SPOT) >= 1.05,
			"第二轮实际交换藏者寻者，并保住安全可达观看点")
	check(int(daily.hide_turn) == 2 and bool(first.camera_ok) and bool(second.camera_ok), "两轮捉迷藏轮换与安全回程均完成")
	check(invariants() == inv, "两轮捉迷藏不动钱物厨房照片队伍主控")
	sample("hide_seek r0 hider=%d seeker=%d watch=%s walk=%d live=%.2f return=%d | r1 hider=%d seeker=%d watch=%s walk=%d live=%.2f return=%d" % [
		int(first.hider), int(first.seeker), str(first.watch), int(first.walk), float(first.duration), int(first.return),
		int(second.hider), int(second.seeker), str(second.watch), int(second.walk), float(second.duration), int(second.return)])

func run_nobi_round(round_index: int, previous_friend: int) -> Dictionary:
	check(trigger_kind("nobi_play", 0, round_index > 0), "Nobi 新玩闹第 %d 轮由真实 step 抽中" % (round_index + 1))
	check(String(moments.current.get("kind", "")) == "nobi_play" and bool(moments.current.get("daily", false)),
			"Nobi 新玩闹以自主事件起演")
	var lead := int(moments.current.get("lead", -1))
	var friend := int(moments.current.get("friend", -1))
	var ids: Array = moments.current.get("ids", [])
	var info := {"friend": friend, "frames": 0, "duration": 0.0, "changed": false}
	check(lead == 0 and friend in [1, 2, 3, 4] and friend != lead and ids == [0, friend],
			"Nobi 新玩闹只邀一位可接触朋友")
	check(sim.people[0].p.distance_to(sim.people[friend].p) >= Autonomous.CONTACT_MIN
			and sim.people[0].p.distance_to(sim.people[friend].p) <= Autonomous.CONTACT_MAX,
			"Nobi 与朋友处于真实接触带")
	if round_index > 0:
		check(friend != previous_friend, "Nobi 新玩闹按轮次换到另一位可接触朋友 %d→%d" % [previous_friend, friend])
	check(sim.people[0].tasks.is_empty() and sim.people[friend].tasks.is_empty() and total_own_tasks() == 0,
			"Nobi 新玩闹为即时近身自主事件，不排走位任务")
	var p0: Vector2 = sim.people[0].p
	var pf: Vector2 = sim.people[friend].p
	var cam := camera_state()
	var pose0 := ""
	var posef := ""
	var changed0 := false
	var changedf := false
	var eye_ok := true
	var shadow_ok := true
	var quiet_ok := true
	var props_ok := true
	var saw_tap := false
	var saw_reply := false
	var saw_laugh := false
	var max_tilt := 0.0
	var started: float = sim.time
	while not moments.current.is_empty() and int(info.frames) < 400:
		play_frame()
		info.frames += 1
		if moments.current.is_empty():
			break
		eye_ok = eye_ok and models_and_shadows_visible([0, friend])
		shadow_ok = shadow_ok and shadows_follow([0, friend])
		quiet_ok = quiet_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		if not camera_still(cam):
			check(false, "Nobi 玩闹不强制转镜")
		var f0: Dictionary = moments.frame(app, 0)
		var ff: Dictionary = moments.frame(app, friend)
		if not f0.is_empty():
			props_ok = props_ok and String(f0.get("prop", "")) == "" and String(f0.get("kind", "")) == "nobi_play"
			max_tilt = maxf(max_tilt, absf(float(f0.get("tilt", 0.0))))
			var cel0 := String(f0.get("cel", ""))
			saw_tap = saw_tap or cel0 == "wink"
			saw_laugh = saw_laugh or cel0 == "laugh"
			var text0 := str(f0.get("pose", {}))
			if pose0 == "":
				pose0 = text0
			elif text0 != pose0:
				changed0 = true
		if not ff.is_empty():
			props_ok = props_ok and String(ff.get("prop", "")) == "" and String(ff.get("kind", "")) == "nobi_play"
			max_tilt = maxf(max_tilt, absf(float(ff.get("tilt", 0.0))))
			var celf := String(ff.get("cel", ""))
			saw_reply = saw_reply or celf in ["beam", "laugh"]
			var textf := str(ff.get("pose", {}))
			if posef == "":
				posef = textf
			elif textf != posef:
				changedf = true
	info.duration = sim.time - started
	check(approx(float(info.duration), float(Autonomous.LENGTH[&"nobi_play"]), DT * 2.2),
			"Nobi 新玩闹持续 %.2f 秒" % float(info.duration))
	check(changed0 and changedf and saw_tap and saw_reply and saw_laugh and max_tilt > 0.03,
			"Nobi 邀拍、朋友回应、双方笑闹均有逐帧姿势")
	check(eye_ok and shadow_ok and quiet_ok and props_ok, "Nobi 玩闹双方全程可见、影子贴地、无道具无对白")
	check(moments.current.is_empty() and not daily.active() and all_tasks_empty(), "Nobi 玩闹自然结束且不留任务")
	check(sim.people[0].p == p0 and sim.people[friend].p == pf, "Nobi 玩闹只做展示位移，逻辑站位不互相吸附")
	info["changed"] = changed0 and changedf
	return info

func nobi_play_checks() -> void:
	reset_scene()
	var inv := invariants()
	var first := run_nobi_round(0, -1)
	check(invariants() == inv and int(daily.nobi_play_turn) == 1, "首轮 Nobi 玩闹不动钱物队伍且轮次推进")
	var second := run_nobi_round(1, int(first.friend))
	check(int(daily.nobi_play_turn) == 2 and bool(first.changed) and bool(second.changed),
			"Nobi 新玩闹两轮自然完成并实际换朋友")
	check(invariants() == inv, "Nobi 两轮玩闹后钱物厨房家具照片队伍不变")
	sample("nobi_play r0 friend=%d frames=%d duration=%.2f | r1 friend=%d frames=%d duration=%.2f" % [
		int(first.friend), int(first.frames), float(first.duration),
		int(second.friend), int(second.frames), float(second.duration)])

func interruption_checks() -> void:
	# 即时演出被真实移动、开菜单和切人打断。
	reset_scene()
	check(trigger_kind("nobi_play"), "准备摇杆打断新玩闹")
	var before_move: Vector2 = sim.people[0].p
	play_frame(DT, Vector2(1.0, 0.0))
	check(sim.manual and sim.people[0].p != before_move, "摇杆真实接管主控")
	check(moments.current.is_empty() and not daily.active() and total_own_tasks() == 0, "摇杆立即中止自主演出且无内部任务")
	sim.clear(0)
	sim.manual = false

	reset_scene()
	check(trigger_kind("bibi_read"), "准备切人打断 Bibi 阅读")
	sim.select(2)
	play_frame()
	check(moments.current.is_empty() and not daily.active(), "切人立即收回旧主控的自主演出")

	reset_scene()
	check(trigger_kind("bibi_read"), "准备菜单打断 Bibi 阅读")
	app.ui.expanded = true
	play_frame()
	check(moments.current.is_empty() and not daily.active(), "打开菜单立即中止自主演出")
	app.ui.expanded = false

	# 走位段在剧情、暂停、专用玩法、菜单页和 `using` 占用介入时立即安全收回。
	var staged_stops := [
		["story", func(): sim.story = 0.4],
		["pause", func(): sim.pace = 0.0],
		["arcade", func(): app.arcade.active = true],
		["member_using", func(): sim.days.using = "专属小事"; sim.days.until = sim.time + 2.0],
		["page", func(): app.ui.expanded = true],
	]
	for item in staged_stops:
		reset_scene()
		check(trigger_kind("bobo_kitchen"), "准备 %s 打断自主走位" % String(item[0]))
		item[1].call()
		play_frame()
		check(not daily.active() and moments.current.is_empty() and total_own_tasks() == 0,
				"%s 介入立即清掉自主内部走位任务" % String(item[0]))
	reset_scene()

	# 玩家在走位途中追加真实任务，只撤自主任务，后来追加的真实待办完整留队。
	reset_scene()
	check(trigger_kind("bobo_kitchen"), "准备 Bobo 半途追加真实任务")
	check(sim.queue(1, 1, sim.people[1].p + Vector2(0.3, 0.0), "玩家安排"), "真实任务成功追加在自主任务后")
	play_frame()
	check(not daily.active() and total_own_tasks() == 0, "追加任务后自主层撤回自己的任务")
	check(sim.people[1].tasks.size() == 1 and String(sim.people[1].tasks[0].label) == "玩家安排"
			and String(sim.people[1].tasks[0].item) == "" and String(sim.people[1].tasks[0].kind) == "",
			"玩家追加的真实任务字段完整保留")
	sim.clear(1)

	reset_scene()
	sim.select(2)
	check(trigger_kind("hide_seek", 2), "准备双人捉迷藏半途介入")
	check(sim.queue(4, 1, sim.people[4].p + Vector2(0.25, 0.0), "玩家安排"), "寻者途中追加真实任务")
	play_frame()
	check(not daily.active() and total_own_tasks() == 0, "双人走位只撤两条自主任务")
	check(sim.people[4].tasks.size() == 1 and String(sim.people[4].tasks[0].label) == "玩家安排"
			and sim.people[0].tasks.is_empty(), "寻者真实任务保留，藏者内部任务清除")
	sim.clear(4)

	# 已安排的真实任务不被覆盖；过期或伪造的候选也不能写入队伍。
	reset_scene()
	var stale_bob: Dictionary = by_kind(daily.list(app, 0.0), "bobo_kitchen").duplicate(true)
	check(sim.queue(1, 1, sim.people[1].p + Vector2(0.25, 0.0), "已安排的真实任务"), "Bobo 先排好真实任务")
	check(by_kind(daily.list(app, 0.0), "bobo_kitchen").is_empty(), "有真实任务的 Bobo 不再进入自主抽池")
	check(not daily.begin_staged(app, stale_bob), "过期厨房候选不能覆盖已排任务")
	check(not daily.active() and sim.people[1].tasks.size() == 1
			and String(sim.people[1].tasks[0].label) == "已安排的真实任务", "已排真实任务完整保持")
	sim.clear(1)
	reset_scene()
	sim.select(2)
	var stale_hide: Dictionary = by_kind(daily.list(app, 0.0), "hide_seek").duplicate(true)
	check(sim.queue(4, 1, sim.people[4].p + Vector2(0.25, 0.0), "Yesbi 的真实任务"), "Yesbi 先排好真实任务")
	check(by_kind(daily.list(app, 0.0), "hide_seek").is_empty(), "任一参与者忙时不再抽捉迷藏")
	check(not daily.begin_staged(app, stale_hide), "过期捉迷藏候选不能覆盖真实任务")
	check(not daily.active() and sim.people[4].tasks.size() == 1 and sim.people[0].tasks.is_empty()
			and String(sim.people[4].tasks[0].label) == "Yesbi 的真实任务", "过期双人候选不动任何真实待办")
	sim.clear(4)

	# 拆队/换编队按队伍边界安全收手，队尾与非参与者任务位置不被吸附。
	reset_scene()
	sim.select(2)
	check(trigger_kind("hide_seek", 2), "准备捉迷藏中途拆队")
	check(drive_until(func(): return sim.people[4].moving, 12),
			"捉迷藏开始真实走动")
	sim.detach(4)
	play_frame()
	check(sim.teams == [[0, 1, 2, 3], [4]], "拆队后真实队伍结构保持不变")
	check(not daily.active() and moments.current.is_empty() and total_own_tasks() == 0,
			"拆队立即收回跨队自主走位且不残留任务")
	# 把非参与者（队尾 Banban）放到客厅另一处可行走点，捉迷藏仍只使用自己的目标，不吸附也不改变他。
	reset_scene()
	sim.select(2)
	var tail_spot := Vector2.INF
	for ring in 20:
		for spoke in 16:
			var candidate: Vector2 = Vector2(7.5, 5.3) + Vector2.RIGHT.rotated(float(spoke) * TAU / 16.0) * (0.35 + float(ring) * 0.22)
			if not sim.nav.allows(1, candidate) or sim.nav.solve(1, Sim.PARTY[3], candidate).is_empty():
				continue
			var clear := true
			for raw in Autonomous.HIDE_WATCH_SPOTS:
				if candidate.distance_to(raw as Vector2) < 1.10:
					clear = false
			if candidate.distance_to(Autonomous.HIDE_SPOT) < 1.50 or candidate.distance_to(Sim.PARTY[2]) < 1.10:
				clear = false
			if clear:
				tail_spot = candidate
				break
		if tail_spot.is_finite():
			break
	check(tail_spot.is_finite(), "找到不影响所有捉迷藏站点的队尾远点")
	sim.people[3].p = tail_spot
	var tail_before := observer_positions([3])
	check(trigger_kind("hide_seek", 2), "准备带远处置身队尾的捉迷藏")
	var chosen_watch: Vector2 = daily.route_event.watch_spot
	check(chosen_watch.is_finite() and chosen_watch.distance_to(tail_spot) > 1.0, "队尾远点不占用捉迷藏观看位")
	check(drive_until(func(): return not moments.current.is_empty(), 500), "队尾在远处时仍能到位起演")
	moments.halt()
	check(observers_still(tail_before) and total_own_tasks() == 0, "中止或演出均不吸附队尾、不遗留自主任务")

	# 切人打断已在上面单测；此处补齐剧情打断即时新玩闹。
	reset_scene()
	check(trigger_kind("nobi_play"), "准备剧情打断即时新玩闹")
	sim.story = 0.4
	play_frame()
	check(moments.current.is_empty() and not daily.active(), "即时新玩闹遇剧情立即中止")

func autosave_checks() -> void:
	# 进入走位后先追加真实任务，再模拟系统暂离触发自动档 writing。
	reset_scene()
	check(trigger_kind("bobo_kitchen"), "准备自动档暂离保护")
	check(sim.queue(1, 1, sim.people[1].p + Vector2(0.28, 0.0), "玩家真实任务"), "暂离前追加玩家任务")
	var inv_before := invariants()
	var title_was: bool = app.title.active
	var welcome_was: bool = app.welcome.active
	app.title.active = false
	app.welcome.active = false
	app.user_save = AUTO_SLOT
	app.autosave.bind(AUTO_SLOT, true)
	app.autosave.begin(app, false)
	var flushed: bool = app.autosave.flush(app)
	check(flushed, "自动档暂离真实写入成功")
	check(not daily.active() and total_own_tasks() == 0, "自动档 writing 钩子先撤自主任务")
	check(sim.people[1].tasks.size() == 1 and String(sim.people[1].tasks[0].label) == "玩家真实任务",
			"自动档清理保留玩家真实任务")
	var written_path := String(app.autosave._last_path)
	check(FileAccess.file_exists(ProjectSettings.globalize_path(written_path)), "自动档文件真实存在")
	var auto_cfg := ConfigFile.new()
	check(auto_cfg.load(ProjectSettings.globalize_path(written_path)) == OK, "自动档可回读")
	var saved_people: Array = auto_cfg.get_value("life", "people", [])
	var saved_own := 0
	for person in saved_people:
		for task in person.get("tasks", []):
			if task is Dictionary and String(task.get("kind", "")) == "" \
					and String(task.get("item", "")) in Autonomous.OWN_ITEMS:
				saved_own += 1
	check(saved_own == 0, "自动档磁盘内容不含空 kind 内部任务")
	var district: Node = load("res://snow_street/district.scn").instantiate()
	var nav_paths: Array = district.get_meta("paths")
	district.free()
	var restored = Sim.new(nav_paths)
	check(restored.read_config(auto_cfg), "自动档真实读回生活状态")
	var probe := Autonomous.new()
	probe.sanitize(restored)
	check(restored.people[1].tasks.size() == 1 and String(restored.people[1].tasks[0].label) == "玩家真实任务",
			"暂离读回后保留真实待办且无内部任务")
	check(restored.bag.dump() == inv_before.bag and restored.days.purse.save() == inv_before.purse,
			"暂离读回钱物一致")
	check(not probe.active(), "暂离读回不恢复自主层在途标志")
	sample("autosave_away written=true saved_own=%d restored_real=%d restored_own=0 active=false" % [
		saved_own, restored.people[1].tasks.size()])
	app.user_save = SLOT
	app.autosave.bind(SLOT, true)
	app.title.active = title_was
	app.welcome.active = welcome_was
	sim.clear(1)
	cleanup_test_slots()

func manual_save_audit() -> void:
	reset_scene()
	check(trigger_kind("bobo_kitchen"), "准备手动存档空 kind 审计")
	check(total_own_tasks() == 1 and sim.people[1].tasks.size() == 1, "手动存档前确有在途内部走位任务")
	var saved: bool = sim.save_at(SLOT, 0, false, null, 0, Callable(app.autosave, "prepare_save"))
	check(saved, "隔离手动档路径可写")
	var path := ProjectSettings.globalize_path(SLOT)
	var cfg := ConfigFile.new()
	check(cfg.load(path) == OK, "隔离手动档能回读")
	var leaked := 0
	var saved_people: Array = cfg.get_value("life", "people", [])
	for person in saved_people:
		for task in person.get("tasks", []):
			if task is Dictionary and String(task.get("kind", "")) == "" \
					and String(task.get("item", "")) in Autonomous.OWN_ITEMS:
				leaked += 1
	# 这是公共手动保存入口缺少写盘前钩子的真实审计，不用跳例或弱断言遮蔽。
	check(leaked == 0, "手动档磁盘内容不应泄漏空 kind 内部任务（实测 leaked=%d，待公共入口写盘前清理）" % leaked)
	sample("manual_save_audit leaked_own_tasks=%d route_active=%s" % [leaked, str(daily.active())])
	if leaked > 0:
		var district: Node = load("res://snow_street/district.scn").instantiate()
		var nav_paths: Array = district.get_meta("paths")
		district.free()
		var restored = Sim.new(nav_paths)
		check(restored.read_config(cfg), "泄漏样本仍可由正式读档器解析")
		var probe := Autonomous.new()
		probe.sanitize(restored)
		var restored_own := 0
		for who in 5:
			for task in restored.people[who].tasks:
				if task is Dictionary and String(task.get("kind", "")) == "" \
						and String(task.get("item", "")) in Autonomous.OWN_ITEMS:
					restored_own += 1
		check(restored_own == 0 and restored.people[1].tasks.is_empty(), "正式读档后的自主层清理仍能移除泄漏任务")
	check(total_own_tasks() == 1, "手动写盘快照不反向改动内存中的在途状态")
	cleanup_test_slots()

func run() -> void:
	setup_game()
	descriptor_checks()
	bibi_read_checks()
	bobo_kitchen_checks()
	banban_pad_checks()
	hide_seek_checks()
	nobi_play_checks()
	interruption_checks()
	autosave_checks()
	manual_save_audit()
	print("HY_AUTONOMOUS_DAILY_05 checks=%d failures=%d samples=%d" % [checks, failures, samples.size()])
	app.queue_free()
	cleanup_test_slots()
	quit(1 if failures > 0 else 0)
