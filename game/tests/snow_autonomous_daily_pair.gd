extends SceneTree
## 第二批 05 修补专测。只在后台无界面、Dummy 声音和独立用户目录的隔离副本运行。
## 验证两人同行时保留真实双人候选，以及多人、无人搭档和玩家操作优先行为。

const Life = preload("res://snow_street/life.tscn")
const Sim = preload("res://snow_street/life_state.gd")
const Autonomous = preload("res://snow_street/autonomous_daily.gd")
const Choices = preload("res://snow_street/companion_choices.gd")
const Furniture = preload("res://snow_street/family_furniture.gd")
const SLOT := "user://hy_autonomous_daily_pair.cfg"
const DT := 0.06

var app: Node
var sim
var moments
var daily
var checks := 0
var failures := 0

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
	print("PAIR_SAMPLE ", text)

func cleanup_test_slots() -> void:
	var absolute := ProjectSettings.globalize_path(SLOT)
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
	var folder := absolute.get_base_dir()
	var prefix := absolute.get_file().get_basename()
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	for name in dir.get_files():
		if name.begins_with(prefix):
			DirAccess.remove_absolute(folder.path_join(name))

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

func reset_scene(teams: Array, selected: int) -> void:
	app.interrupt_moment()
	moments.reset()
	moments.recent.clear()
	moments.previous = -1
	moments.delay = 0.0
	moments.quiet = 0.0
	sim.pace = 1.0
	sim.story = 0.0
	sim.meeting = false
	sim.manual = false
	sim.tracks_occupant = -1
	sim.teams = teams.duplicate(true)
	sim.selected = selected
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
	daily.nap_cooldown = 42.0
	app.photo_wall.invalidate()
	app.reset_camera()
	app._update_view()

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

func real_tasks_snapshot() -> Array:
	var result: Array = []
	for person in sim.people:
		var real: Array = []
		for task in person.tasks:
			if not (task is Dictionary and String(task.get("kind", "")) == "" \
					and String(task.get("item", "")) in Autonomous.OWN_ITEMS):
				real.append(task.duplicate(true))
		result.append(real)
	return result

func own_tasks_total() -> int:
	var count := 0
	for person in sim.people:
		for task in person.tasks:
			if task is Dictionary and String(task.get("kind", "")) == "" \
					and String(task.get("item", "")) in Autonomous.OWN_ITEMS:
				count += 1
	return count

func prepare_two(selected := 4) -> void:
	reset_scene([[0], [1], [2], [4, 3]], selected)
	# 与 NC031 pair 场景相同的两人近身关系：主控与同行伙伴相距 1.2 米。
	sim.people[selected].p = Vector2(4.15, 4.47)
	var other := 3 if selected == 4 else 4
	sim.people[other].p = sim.people[selected].p + Vector2(1.2, 0.0)
	app._update_view()

func pair_states_checks() -> void:
	var pair_kinds := {}
	var bad_pool := 0
	var bad_draw := 0
	var bad_state := 0
	var seeds_used := 0
	for candidate in range(1, 97):
		prepare_two()
		var before_real := real_tasks_snapshot()
		var inv := invariants()
		var choice_pool: Array = Choices.list(app, moments.run_left)
		var choice_pairs := 0
		for event in choice_pool:
			if (event.get("ids", []) as Array).size() == 2:
				choice_pairs += 1
		var own_pool: Array = daily.list(app, moments.run_left)
		if choice_pairs < 2 or not by_kind(own_pool, "banban_pad").is_empty():
			bad_pool += 1
		moments.rng.seed = candidate
		moments.quiet = 0.0
		moments.delay = 0.0
		moments.step(app, 0.05)
		seeds_used += 1
		var ids: Array = moments.current.get("ids", [])
		if moments.current.is_empty() or ids.size() != 2 or not (3 in ids and 4 in ids):
			bad_draw += 1
		else:
			pair_kinds[String(moments.current.get("kind", ""))] = true
		if daily.active() or own_tasks_total() != 0 or real_tasks_snapshot() != before_real or invariants() != inv:
			bad_state += 1
	check(seeds_used == 96 and bad_pool == 0, "两人贴近时实际候选始终含双人互动且不抽 Banban 离队")
	check(bad_draw == 0 and pair_kinds.size() >= 2, "同一自驱路径 96 个随机状态都抽到非空双人回应")
	check(bad_state == 0, "双人抽取不改队伍、钱物、家具、照片或真实任务")
	sample("pair_states=%d distinct_kinds=%d bad_pool=%d bad_draw=%d bad_state=%d" % [
		seeds_used, pair_kinds.size(), bad_pool, bad_draw, bad_state])

func multi_pad_checks() -> void:
	# 多人同行仍保留 Banban 垫子机会，并通过真实 step 抽中、走位到座。
	var found := -1
	var slot := -1
	for candidate in range(1, 1025):
		reset_scene([[0, 1, 2, 3, 4]], 0)
		var pool: Array = daily.list(app, moments.run_left)
		if by_kind(pool, "banban_pad").is_empty():
			continue
		moments.rng.seed = candidate
		moments.quiet = 0.0
		moments.delay = 0.0
		moments.step(app, 0.05)
		if daily.route_kind == "banban_pad" and daily.route_phase == "approach":
			found = candidate
			slot = int(daily.route_event.get("slot", -1))
			break
	check(found > 0 and slot in range(5), "多人同行时真实 step 仍可抽中 Banban 换垫")
	if found > 0:
		var origin: Vector2 = sim.people[3].p
		var arrived := false
		for frame in 500:
			play_frame()
			if String(moments.current.get("kind", "")) == "banban_pad" and daily.route_phase == "live":
				arrived = true
				break
			if not daily.active() and moments.current.is_empty():
				break
		check(arrived and sim.people[3].p.distance_to(Furniture.LANDINGS[slot]) <= 0.13,
			"多人同行的 Banban 仍能真实走到新垫位")
		check(sim.people[3].p.distance_to(origin) > 0.3, "多人同行时 Banban 确实离原站位走位")
		app.interrupt_moment()
		check(not daily.active() and own_tasks_total() == 0, "多人换垫介入后可干净收回")

func solo_or_far_pad_checks() -> void:
	# 无搭档：两人相距超出实际双人互动范围，原有 Banban 垫子机会保留。
	var far_found := false
	var far_slot := -1
	for candidate in range(1, 257):
		reset_scene([[0], [1], [2], [4, 3]], 4)
		sim.people[3].p = Sim.PARTY[3]
		sim.people[4].p = Autonomous.KITCHEN_COUNTER
		app._update_view()
		var choice_pairs := 0
		for event in Choices.list(app, moments.run_left):
			if (event.get("ids", []) as Array).size() == 2:
				choice_pairs += 1
		if choice_pairs != 0:
			continue
		var pool: Array = daily.list(app, moments.run_left)
		if by_kind(pool, "banban_pad").is_empty():
			continue
		moments.rng.seed = candidate
		moments.quiet = 0.0
		moments.delay = 0.0
		moments.step(app, 0.05)
		if daily.route_kind == "banban_pad" and daily.route_phase == "approach":
			far_found = true
			far_slot = int(daily.route_event.get("slot", -1))
			break
	check(far_found, "无可用双人搭档时 Banban 垫子仍可自然抽中走位")
	if far_found:
		var far_origin: Vector2 = sim.people[3].p
		var far_arrived := false
		for frame in 500:
			play_frame()
			if String(moments.current.get("kind", "")) == "banban_pad" and daily.route_phase == "live":
				far_arrived = true
				break
			if not daily.active() and moments.current.is_empty():
				break
		check(far_arrived and sim.people[3].p.distance_to(Furniture.LANDINGS[far_slot]) <= 0.13
				and sim.people[3].p.distance_to(far_origin) > 0.3,
				"无可用双人搭档时 Banban 仍实际走到新垫位")
		app.interrupt_moment()
		check(not daily.active() and own_tasks_total() == 0, "无人搭档换垫介入后无内部任务残留")

func player_priority_checks() -> void:
	# 玩家先给 Banban 派真实任务：自主不覆盖、不追加，真实任务排程优先。
	reset_scene([[0], [1], [2], [4, 3]], 4)
	var goal := Vector2(8.0, 4.8)
	check(sim.queue(3, 1, goal, "玩家委托 · 帮拿东西"), "玩家给 Banban 派真实任务")
	var before: Array = real_tasks_snapshot()
	var pool: Array = daily.list(app, moments.run_left)
	check(by_kind(pool, "banban_pad").is_empty(), "Banban 有真实任务时不再参与自主离队抽池")
	moments.rng.seed = 7
	moments.quiet = 0.0
	moments.delay = 0.0
	moments.step(app, 0.05)
	check(real_tasks_snapshot() == before and own_tasks_total() == 0 and not daily.active(),
		"玩家真实任务不被自主抽取覆盖或追加")

	# 换到多人时，自主走位半途收到玩家真实任务：只撤回自主项并保留玩家任务。
	var found := false
	for candidate in range(1, 1025):
		reset_scene([[0, 1, 2, 3, 4]], 0)
		moments.rng.seed = candidate
		moments.quiet = 0.0
		moments.delay = 0.0
		moments.step(app, 0.05)
		if daily.route_kind == "banban_pad" and daily.route_phase == "approach":
			found = true
			break
	check(found and own_tasks_total() == 1, "准备自主垫子走位中的玩家接管反例")
	if found:
		play_frame()
		check(sim.queue(3, 1, goal, "玩家临时改派"), "自主走位中玩家追加真实任务")
		var real_before: Array = real_tasks_snapshot()
		var inv := invariants()
		play_frame()
		check(not daily.active() and own_tasks_total() == 0 and real_tasks_snapshot() == real_before,
			"玩家任务介入后自主项退场且真实任务原样保留")
		check(invariants() == inv, "接管只改任务归属不扣钱物或改队伍")
		check(not daily._ours(sim.people[3].tasks[0]) and String(sim.people[3].tasks[0].get("label", "")) == "玩家临时改派",
			"退场后 Banban 队首为玩家真实任务")

	# 双人互动开始后，玩家给其中一只追加真实任务，互动即时停止而真实任务保留。
	prepare_two()
	var pair_kinds := {}
	var seed_ok := -1
	for candidate in range(1, 97):
		prepare_two()
		moments.rng.seed = candidate
		moments.quiet = 0.0
		moments.delay = 0.0
		moments.step(app, 0.05)
		if moments.current.get("ids", []).size() == 2:
			var kind := String(moments.current.get("kind", ""))
			if not pair_kinds.has(kind):
				pair_kinds[kind] = candidate
				seed_ok = candidate
			if pair_kinds.size() >= 2:
				break
	check(pair_kinds.size() >= 2, "玩家介入反例前覆盖至少两种真实双人回应")
	if seed_ok > 0:
		prepare_two()
		moments.rng.seed = seed_ok
		moments.quiet = 0.0
		moments.delay = 0.0
		moments.step(app, 0.05)
		var started: bool = not moments.current.is_empty() and moments.current.get("ids", []).size() == 2
		check(started, "双人回应启动样本有效")
		if started:
			var inv := invariants()
			var mate := 4 if sim.selected == 3 else 3
			check(sim.queue(mate, 1, goal, "玩家委托 · 中途派活"), "玩家可给双人互动中的伙伴派真实任务")
			var real_before: Array = real_tasks_snapshot()
			moments.step(app, 0.05)
			check(moments.current.is_empty() and not daily.active() and own_tasks_total() == 0,
				"真实任务介入后双人互动立即让位")
			check(real_tasks_snapshot() == real_before, "让位后玩家真实任务保持队首且内容不变")
			check(invariants() == inv, "双人互动中断不扣钱物、不改队伍或照片")

func bobo_scope_checks() -> void:
	# 同一规则覆盖两人同行时的 Bobo 厨房；多人或没有双人候选时仍可继续厨房小事。
	reset_scene([[0, 1]], 0)
	sim.people[0].p = Sim.PARTY[0]
	sim.people[1].p = Sim.PARTY[1]
	app._update_view()
	var two_pool: Array = daily.list(app, moments.run_left)
	var pair_count := 0
	for event in Choices.list(app, moments.run_left):
		if (event.get("ids", []) as Array).size() == 2:
			pair_count += 1
	check(pair_count >= 2 and by_kind(two_pool, "bobo_kitchen").is_empty(),
		"两人贴近且已有双人候选时 Bobo 不独自离队去厨房")
	reset_scene([[0, 1, 2]], 0)
	sim.people[0].p = Sim.PARTY[0]
	sim.people[1].p = Sim.PARTY[1]
	sim.people[2].p = Sim.PARTY[2]
	app._update_view()
	check(not by_kind(daily.list(app, moments.run_left), "bobo_kitchen").is_empty(),
		"多人同行时 Bobo 厨房原有自主机会保留")
	reset_scene([[0, 1]], 0)
	sim.people[0].p = Autonomous.HIDE_SPOT
	sim.people[1].p = Autonomous.KITCHEN_COUNTER
	app._update_view()
	var far_pair := false
	for event in Choices.list(app, moments.run_left):
		if (event.get("ids", []) as Array).size() == 2:
			far_pair = true
	check(not far_pair and not by_kind(daily.list(app, moments.run_left), "bobo_kitchen").is_empty(),
		"没有双人候选时 Bobo 厨房仍按原规则进入抽池")

func natural_pair_finish_checks() -> void:
	prepare_two()
	var inv := invariants()
	moments.rng.seed = 1
	moments.quiet = 0.0
	moments.delay = 0.0
	moments.step(app, 0.05)
	var kind := String(moments.current.get("kind", ""))
	var length := float(moments.current.get("length", 0.0))
	var frames := 0
	var visible_ok := true
	while not moments.current.is_empty() and frames < 300:
		play_frame()
		frames += 1
		for who in [3, 4]:
			visible_ok = visible_ok and app.art.models[who].visible and app.art.shadows[who].visible
	check(kind in ["signal", "shadow"] and length > 0.0, "自然收尾样本为原双人回应")
	check(moments.current.is_empty() and not daily.active() and own_tasks_total() == 0, "双人回应到时自然结束且无内部任务")
	check(visible_ok and invariants() == inv, "双人全程模型影子可见且钱物队伍不变")
	sample("natural kind=%s length=%.2f frames=%d" % [kind, length, frames])

func run() -> void:
	setup_game()
	pair_states_checks()
	multi_pad_checks()
	solo_or_far_pad_checks()
	player_priority_checks()
	bobo_scope_checks()
	natural_pair_finish_checks()
	check(own_tasks_total() == 0, "专测结束无自主临时任务泄漏")
	cleanup_test_slots()
	app.free()
	print("HY_AUTONOMOUS_DAILY_PAIR checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
