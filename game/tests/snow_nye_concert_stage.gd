extends "res://tests/snow_concert_walk.gd"
## 保留原跟拍、暂停、换手和重读断言。另走反序排练，检查观众的视线和休止。
var first_turn: float
var second_turn: float
var reopen_pending := false
var watch_exit := false
var exit_point := Vector2.ZERO

func _interrupt() -> bool:
	if not await super._interrupt(): return false
	var positions := locations_snapshot()
	var teams := team_snapshot()
	var jobs := tasks_snapshot()
	if not await _drawer("生活") or not await tap_exact("小家的日常") or not await tap_exact("小家音乐会"): return false
	for id in [2, 1]:
		if not await tap_exact(sim.HEROES[id]): return false
	ui.motion_off = false
	if not await tap_exact("先排练"): return false
	if not check(concert.leads == [2, 1] and concert.practice and menu.active(), "反序排练"): return false
	menu._sheet.set_process(false)
	var pulses := 0
	var previous := 0.
	for tick in range(ceili(concert.clock * 20.), 61):
		if not _until(tick / 20.): return false
		var note: Control = menu._notes[2]
		if note.scale.x > 1.05 and previous <= 1.05: pulses += 1
		previous = note.scale.x
		if not check(note.visible and _area().encloses(canvas_rect(note)) and not menu._cheers[0].visible
				and not menu._cheers[1].visible and concert.cursor == 0 and AudioServer.is_bus_mute(0),
				"前三秒静音，音符在舞台内，观众尚未回应"): return false
	print("INTRO seconds=3 pulses=", pulses)
	check(pulses >= 4, "前奏能看到连续的旋律提示")
	if not _until(4.7): return false
	var first := point_of(menu._pot)
	first_turn = menu._faces[2].rotation_degrees
	if not check(menu._names[0].text == sim.HEROES[2] and menu._names[1].text == sim.HEROES[1]
			and _grip().x < first.x and not menu._cheers[0].visible, "第一位举勺，观众静候"): return false
	if not await _hit(0) or not _until(5.2): return false
	if not check(not menu._cheers[0].visible and not menu._cheers[1].visible, "跟拍结束收回回应"): return false
	if not _until(14.4): return false
	second_turn = menu._faces[2].rotation_degrees
	print("AUDIENCE lead1=", first_turn, " lead2=", second_turn, " pot1=", first, " pot2=", point_of(menu._pot))
	check(first_turn < second_turn - 2. and second_turn < 0. and menu._faces[3].rotation_degrees < 0.
			and _grip().x > point_of(menu._pot).x and point_of(menu._pot).x > first.x,
			"观众随木勺换手转向右侧领奏者")
	if not await _hit(8) or not await tap_exact("暂停"): return false
	if not check(concert.paused and not menu._cheers[0].visible and not menu._cheers[1].visible,
			"暂停即收回应"): return false
	watch_exit = true
	if not await tap_exact("离开"): return false
	ensure_unchanged("反序排练中途退出", jobs, teams, positions)
	if not check(not concert.running and not menu.active() and concert.program.is_empty()
			and sim.arcade == arcade and ui.page == "", "还权且无奖励"): return false
	if not await _wait_closed(): return false
	ui.motion_off = true
	reopen_pending = true
	return true

func send_pointer(point: Vector2, down: bool, touch_index := 1) -> void:
	super.send_pointer(point, down, touch_index)
	# 通用按钮松手后还会等六帧。直接在离开手势归还视口时取样，避免跨过退场。
	if not watch_exit or down or touch_index != 3: return
	watch_exit = false
	var guard = ui.drawer.guard
	var closing: Tween = ui.page_motion
	exit_point = point_of(ui.compact)
	if not check(touch and guard.closing and ui.panel.visible and closing and closing.is_running()
			and ui.compact.is_visible_in_tree() and root.get_visible_rect().has_point(exit_point),
			"反序排练仍在退场，菜单触点可见"): return
	# 与父类打开抽屉的触点相同。退场内完成整次手势，先核对拦截，再核对松手。
	super.send_pointer(exit_point, true)
	var blocked: bool = guard.closing and guard._blocked.get(1, false)
	super.send_pointer(exit_point, false)
	if not check(blocked and guard.closing and not guard._blocked.has(1)
			and not ui.expanded and not ui.drawer.drawer.visible and ui.page == ""
			and not game.pointing and game.contact.fingers.is_empty(),
			"退场旧按未穿透，松手未补点"): return
	print("CONCERT_EXIT blocked=true released=true drawer=false")

func _wait_closed() -> bool:
	var guard = ui.drawer.guard
	var closing: Tween = ui.page_motion
	if not check(not watch_exit and closing != null, "离开触点已松开并启动退场"): return false
	var deadline := Time.get_ticks_msec() + 2000
	for frame in 120:
		if not guard.closing and not ui.panel.visible and not closing.is_running():
			return check(ui.page == "" and not ui.expanded and not ui.drawer.drawer.visible
					and not game.pointing and game.contact.fingers.is_empty()
					and point_of(ui.compact) == exit_point, "退场结束仍未补点，菜单位置不变")
		if Time.get_ticks_msec() >= deadline: break
		await process_frame
	return check(false, "退场未在限时内结束", [guard.closing, ui.panel.visible, closing.is_running()])

func _drawer(entry: String) -> bool:
	if not reopen_pending: return await super._drawer(entry)
	reopen_pending = false
	if not check(entry == "生活" and not ui.drawer.guard.closing and not ui.panel.visible,
			"退场结束后首次进入生活"): return false
	if not await super._drawer(entry): return false
	print("CONCERT_REOPEN first=true page=生活")
	return true

func _clip_sample(tick: int) -> bool:
	if not await super._clip_sample(tick): return false
	if not menu._cheers[0].visible:
		check(menu._faces[2].rotation_degrees < 0. and menu._faces[3].rotation_degrees < 0.
				and not menu._cheers[1].visible and menu._notes[2].is_visible_in_tree(),
				"观众静候朝向演奏席，保留音乐提示")
	return true
