extends SceneTree
## 独立 A5 验收。仅使用隔离目录中的合成存档。所有结算经过生活场景的输入和帧循环。
const Life = preload("res://snow_street/life.tscn")
const LifeState = preload("res://snow_street/life_state.gd")
var proof_index := 0
var slot := "user://review_a5.cfg"
var game
var sim
var checks := 0
var failures := 0
var touch_count := 0
var mouse_count := 0
var key_count := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
	return ok

func key(code: Key, ctrl := false) -> void:
	key_count += 1
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event, true)

func frames(count: int = 2) -> void:
	for i in count:
		await process_frame

func press(button: Button, touch := true) -> bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled, "可操作按钮 " + (button.text if button else "缺失")):
		return false
	var scroll := button.get_parent()
	while scroll and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll:
		scroll.ensure_control_visible(button)
		await frames()
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	if not check(root.get_visible_rect().has_point(point), "屏内 " + button.text):
		print("outside ", point, " ", root.get_visible_rect())
		return false
	if touch:
		touch_count += 1
		for down in [true, false]:
			var tap := InputEventScreenTouch.new()
			tap.position = point
			tap.pressed = down
			root.push_input(tap, true)
			await process_frame
	else:
		mouse_count += 1
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = point
			click.global_position = point
			click.pressed = down
			root.push_input(click, true)
	if not game.title.active and not game.welcome.active:
		game.ui.render()
	await frames(5)
	return true

func find_button(parent: Node, label: String, exact := false) -> Button:
	if parent == null or not is_instance_valid(parent):
		return null
	for child in parent.find_children("*", "BaseButton", true, false):
		var b := child as Button
		if b != null and is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled:
			if (exact and b.text == label) or (not exact and b.text.begins_with(label)):
				return b
	return null

func button(parent: Node, label: String) -> Button:
	var b := find_button(parent, label)
	if label != "接上最后一拍":
		print("missing ", label, " page=", game.ui.page, " section=", game.ui.section_name)
	return b

func choose_destination(label: String) -> bool:
	var b := find_button(game.ui.content, label, true)
	if b != null:
		return await press(b, game.ui.phone)
	for area in game.ui.daily.GROUPS:
		var tab := find_button(game.ui.content, area, true)
		if tab == null or not await press(tab, game.ui.phone):
			continue
		b = find_button(game.ui.content, label, true)
		if b != null:
			return await press(b, game.ui.phone)
	return await press(null, game.ui.phone)

func choose(label: String, touch := true) -> bool:
	await frames()
	return await press(button(game.ui.content, label), touch)

func menu(label: String) -> bool:
	if game.ui.page != "":
		key(KEY_ESCAPE)
	game.ui.render()
	await frames(5)
	if not game.ui.expanded:
		await press(game.ui.compact)
	await frames()
	game.ui.render()
	await frames(4)
	check(game.ui.expanded, "菜单已展开")
	return await press(find_button(game.ui.drawer.drawer, label), game.ui.phone)

func step(count: int) -> void:
	for i in count:
		game._process(0.06)

func resume() -> bool:
	game = Life.instantiate()
	game.user_save = slot
	if not check(change_scene_to_node(game) == OK, "启动 life.tscn"):
		return false
	await frames(3)
	game.set_process(false)
	game.ui.motion_off = true
	sim = game.sim
	if not check(game.title.active and game.title.panel.resume.visible, "标题页继续上次"):
		return false
	await press(game.title.panel.resume)
	if game.welcome.active:
		# 隔离环境直接关闭首次登记层，不读取或填写任何信息。
		game.welcome.close()
	await frames()
	print("loaded ", game.autosave.loaded, " ", sim.days.tale.key, " ", sim.days.duet.save())
	return check(not game.title.active and not game.welcome.active and not game.autosave.loaded.is_empty(), "实际续档")

func make_old() -> bool:
	var scene = Life.instantiate()
	root.add_child(scene)
	scene.set_process(false)
	var s = scene.sim
	s.days.tale.key = "lunch"
	s.days.tale.line = 17
	s.date = 25
	s.story_seen = true
	s.minutes = 726.0
	for i in 5:
		s.people[i].p = Vector2(-1.0, -43.32) + s.LINE[i]
	var cfg: ConfigFile = s.snapshot()
	var days: Dictionary = cfg.get_value("life", "days")
	for name in ["duet", "diary", "kitchen", "purse"]:
		days.erase(name)
	cfg.set_value("life", "days", days)
	cfg.set_value("life", "bag", s.bag.dump())
	scene.queue_free()
	await frames()
	return check(cfg.save(slot) == OK, "生成午饭前旧格式档")

func state() -> Dictionary:
	return sim.days.duet.save()

func coins() -> int:
	return sim.days.purse.coins

func tickets() -> int:
	return sim.arcade.get("tickets", 0)

func live() -> bool:
	return game.arcade.active and game.arcade.phase == "choose"

func wait_for_stage() -> bool:
	sim.pace = 4.0
	for i in 1600:
		if game.arcade.active:
			break
		step(1)
	print("stage ", sim.clock_text(), " ", sim.actor().zone, " ", game.near_name, " ", game.arcade.cast)
	return check(live() and game.arcade.station == "双鼓舞台" and game.arcade.cast[game.arcade.partner] == 4, "邀约自动抵达双鼓台并选中 Yesbi")

func round_trip(mode: int, score: bool, abort := false) -> bool:
	var machine = game.arcade
	var old := state()
	var before := coins()
	var total := tickets()
	key([KEY_1, KEY_2, KEY_3][mode])
	key(KEY_ENTER)
	for i in 600:
		step(1)
		if machine.phase != "loading":
			break
		OS.delay_msec(10)
	if not check(machine.phase == "play" and machine.mode == mode, "实际开曲，模式 %d" % mode):
		return false
	# Dummy 输出没有可控的播放时钟。停止音轨后由机台原有的 delta 分支驱动谱面。
	machine.track.stop()
	var song = machine.song
	var note_index := 0
	for i in 3000:
		if machine.phase != "play":
			break
		if abort and machine.t >= 2.0:
			key(KEY_ESCAPE)
			return check(not machine.active and not song.ended and old == state() and before == coins() and total == tickets(), "中途退出无回忆、奖券和萝卜币")
		if score:
			while note_index < song.notes.size() and song.notes[note_index].t <= machine.t + 0.01:
				var note: Dictionary = song.notes[note_index]
				if not note.cpu:
					key([KEY_D, KEY_F, KEY_J, KEY_K][int(note.lane) * 2 + int(note.rim)])
				note_index += 1
		game._process(0.02)
	print("played ", machine.station, " ", machine.mode, " ", machine.t, " ", song.score, " tickets=", tickets(), " coins=", coins(), " ", state())
	if not check(machine.phase == "end" and song.ended and (song.tickets > 0) == score, "完曲真实结算，获奖=%s" % score):
		return false
	check(tickets() == total + song.tickets and coins() == before + (4 if score else 0), "奖券和萝卜币按成绩结算")
	if mode == 0:
		check(state() == old, "独奏无共同经历")
	var recorded := state()
	step(3)
	machine.finish(song.tickets, "重复结算")
	check(recorded == state() and tickets() == total + song.tickets and coins() == before + (4 if score else 0), "重复结算不再计次或发奖")
	return true

func save_restart(label: String, automatic := false) -> bool:
	var old := state()
	var wallet: Dictionary = sim.days.purse.save()
	var arcade: Dictionary = sim.arcade.duplicate(true)
	var diary: Dictionary = sim.days.diary.save()
	var date: int = sim.date
	if automatic:
		for i in 320:
			step(1)
			if game.autosave.has_auto() and not game.autosave._changed and game.autosave._event == game.autosave._progress(game):
				break
		check(game.autosave.has_auto(), label + " 自动档已写入")
	else:
		key(KEY_S, true)
		if game.confirming_save():
			await frames()
			await press(button(game.save_prompt, "覆盖保存"), false)
		check(FileAccess.file_exists(slot) and not game.confirming_save() and sim.last_save_result == 0, label + " Ctrl+S")
	if not await resume():
		return false
	if automatic:
		check(".auto_" in game.autosave.loaded, label + " 标题选中自动档")
	if proof_index < 6:
		# 保留标题实际选中的原始档，用第二个进程原样重开。
		var copy := "user://proof_%d.cfg" % proof_index
		check(DirAccess.copy_absolute(game.autosave.loaded, copy) == OK, label + " 留存冷启动样本")
		proof_index += 1
	return check(old == state() and wallet == sim.days.purse.save() and arcade == sim.arcade and diary == sim.days.diary.save() and date == sim.date, label + " 重建场景后账本、票根、日记、日期和邀请一致")

func travel(where: String, zone: int) -> bool:
	await menu("出发")
	if not await choose_destination(where):
		return false
	sim.pace = 4.0
	for i in 1800:
		if sim.team(sim.selected).all(func(id): return sim.people[id].tasks.is_empty()):
			break
		step(1)
	print("arrived ", where, " ", game.near_name, " ", sim.people.map(func(a): return [a.zone, a.p, a.tasks.size()]))
	return check(sim.team(sim.selected).all(func(id): return sim.people[id].zone == zone and sim.people[id].tasks.is_empty()), "出发到" + where)

func toggle_auto(id: int) -> void:
	key(KEY_1 + id)
	await menu("编队")
	await choose("自由活动")
	key(KEY_ESCAPE)
	check(sim.people[id].auto, "开启自由活动 " + sim.HEROES[id])

func clock_to(hour: String) -> void:
	await menu("时光")
	if not await choose(hour):
		return
	key(KEY_ESCAPE)
	step(1)

func choose_life(tab: String, label: String) -> bool:
	if not await menu("生活") or not await choose(tab):
		return false
	return await choose(label)

func lunch() -> bool:
	if not await make_old() or not await resume():
		return false
	check(sim.days.tale.key == "lunch" and not sim.days.purse.unlocked and state().is_empty(), "旧档午饭未结束，无邀请")
	for i in 180:
		step(1)
		if game.tale.action == "end":
			break
	key(KEY_F)
	step(3)
	if not check(sim.days.tale.key == "end" and sim.days.purse.unlocked and sim.date == 25, "吃好啦后解锁约好了"):
		return false
	await menu("冬日手帐")
	check(game.ui.page == "手帐" and game.ui.section_name == "约好了", "触屏菜单打开约好了")
	if not await choose("上一张", false) or not await choose("约好啦，去合奏"):
		check(false, "手帐赴约")
		return false
	if not check(game.after.walking == 2 and sim.days.purse.quest == 2, "手帐赴约"):
		return false
	if not await wait_for_stage() or not round_trip(1, false):
		return false
	check(state().pairs.get("3:4", {}).get("count") == 1 and state().state == "waiting" and not sim.days.purse.ready and not sim.arcade.has("stub"), "无奖完曲有回忆，未完成旧约且无票根")
	if not round_trip(2, true):
		return false
	check(state().pairs["3:4"].count == 2 and sim.days.purse.ready and sim.arcade.stub == "12/25  Banban × Yesbi", "双人获奖完成原约，首张票根准确")
	key(KEY_ESCAPE)
	key(KEY_J)
	await choose("把便条贴进手帐")
	check(coins() == sim.bag.INITIAL_MONEY + 12 and sim.days.purse.cleared == 4, "首奖只领取一次")
	key(KEY_ESCAPE)
	if not await save_restart("完曲后"):
		return false
	if not await travel("客厅", 1):
		return false
	await toggle_auto(3)
	await toggle_auto(4)
	step(10)
	print("home ", state(), " available=",sim.days.duet.available.call())
	check(state().state == "waiting", "当天不邀请")
	await clock_to("23:59")
	if not await save_restart("邀约前"):
		return false
	step(45)
	print("next ",state(), " ", sim.days.duet.action, " ",sim.days.duet.available.call())
	if not check(sim.date == 26 and state().state == "invited" and state().lead == 3 and sim.days.duet.action == "invite", "次日 Banban 主动敲两下"):
		return false
	await menu("冬日手帐")
	await choose("接上最后一拍")
	check(state().state == "answered" and sim.days.duet.action == "answer", "触控接拍")
	var lines: Array = sim.days.diary.pages[20261226].lines
	check(lines.size() == 1 and lines[0].who == [3, 4] and "最后一拍" in lines[0].detail, "回应只记两只，日记唯一")
	if not await save_restart("回应后"):
		return false
	step(20)
	check(sim.days.duet.action == "" and state().greeted == 0, "读档不重放开场或接拍")
	key(KEY_J)
	await frames(6)
	check(has_label("2026/12/26") and has_label("接上了最后一拍"), "手帐保存回应日期与搭档")
	await choose("家庭日记")
	check(has_label("最后一拍"), "家庭日记可回看")
	key(KEY_ESCAPE)
	await menu("生活")
	await choose_life("家务", "扫地")
	key(KEY_ESCAPE)
	check(not sim.actor().tasks.is_empty(), "真实扫地待办")
	for i in 280:
		step(1)
		if sim.days.duet.action == "greet":
			break
	print("greet ", state(), " ", sim.days.duet.action, " ", game.ui.page, " ", sim.actor().tasks)
	check(state().greeted == 20261226 and sim.days.duet.action == "greet", "忙过再闲下来重现招呼")
	step(70)
	check(sim.days.duet.action == "" and state().greeted == 20261226, "当天招呼仅一次")
	return true

func has_label(fragment: String) -> bool:
	for item in game.ui.content.find_children("*", "Label", true, false):
		if item.is_visible_in_tree() and fragment in item.text:
			return true
	return false

func fixture(id: String, stage: bool, stub: String = "", legacy := false) -> bool:
	slot = "user://a5_" + id + ".cfg"
	var s = LifeState.new(game.district.get_meta("paths"))
	s.days.tale.key = "end"
	s.story_seen = true
	s.days.purse.unlock()
	var cfg: ConfigFile = s.snapshot()
	var days: Dictionary = cfg.get_value("life", "days")
	if legacy:
		for name in ["duet", "diary", "kitchen", "purse"]:
			days.erase(name)
		cfg.set_value("life", "bag", s.bag.dump())
	cfg.set_value("life", "days", days)
	var arc := {"tickets": 8} if legacy else {}
	if not stub.is_empty():
		arc.stub = stub
	cfg.set_value("life", "arcade", arc)
	cfg.set_value("life", "month", 12)
	cfg.set_value("life", "year", 2026)
	cfg.set_value("life", "date", 31)
	cfg.set_value("life", "minutes", 720.0)
	cfg.set_value("life", "selected", 3)
	cfg.set_value("life", "teams", [[0,1,2,3,4]])
	var people: Array = cfg.get_value("life", "people").duplicate(true)
	for i in 5:
		var a: Dictionary = people[i]
		a.zone = 5 if stage else 1
		a.p = s.position_for(a.zone, Vector2(-49, -64.6) if stage else Vector2(5.6, 5.2), i)
		a.auto = i in [3,4]
		a.tasks = []
		a.busy = ""
		a.moving = false
		a.path = PackedVector2Array()
		a.remaining = 0.0
		a.stair = -1.0
		a.waiting = false
		a.bath_wait = false
	cfg.set_value("life", "people", people)
	if not check(cfg.save(slot) == OK, "生成对照档 " + id):
		return false
	game.user_save = slot
	game.autosave.bind(slot)
	game.load_game()
	sim.pace = 1.0
	step(2)
	return check(game.autosave.loaded == slot and sim.days.purse.unlocked and sim.date == 31 and sim.selected == 3, "读取 " + id)

func drum(where: String, mate: int) -> bool:
	if not check(game.near_name == where, "站在 " + where):
		return false
	key(KEY_F)
	if not check(live() and game.arcade.station == where, "F 进入 " + where):
		return false
	for i in 5:
		if game.arcade.cast[game.arcade.partner] == mate:
			return true
		key(KEY_TAB)
	return check(false, "找不到搭档 " + str(mate))

func blockers() -> void:
	if not fixture("busy", false, "12/31  Banban × Yesbi", true):
		return
	await clock_to("23:59")
	key(KEY_SPACE)
	var before: float = sim.minutes
	step(35)
	check(sim.minutes == before and state().state == "waiting", "暂停不推进或插入邀请")
	key(KEY_SPACE)
	await menu("生活")
	await choose_life("家务", "扫地")
	key(KEY_ESCAPE)
	step(30)
	print("busy check ", sim.pace, " ", sim.date, " ", sim.minutes, " ", sim.actor().tasks, " ", state().state)
	check(sim.year == 2027 and state().state == "waiting" and not sim.actor().tasks.is_empty(), "跨年时有待办就顺延")
	var route: Array = sim.actor().tasks.duplicate(true)
	step(4)
	check(sim.actor().tasks == route and sim.selected == 3, "顺延不清空待办或切人")
	for i in 240:
		step(1)
		if state().state == "invited":
			break
	check(state().state == "invited" and sim.actor().tasks.is_empty(), "待办结束后自然发起")
	await menu("编队")
	if not await choose("领队"):
		return
	if not await choose("单独行动"):
		return
	key(KEY_ESCAPE)
	if not await travel("家门口", 0):
		return
	key(KEY_J)
	await choose("接上最后一拍")
	check(state().state == "invited" and game.ui.page == "手帐" and sim.people[4].zone == 1, "外出时不能接拍，邀约仍在")
	key(KEY_ESCAPE)
	if not await travel("客厅", 1):
		return
	# 进屋后等镜头完成跟随，再使用手帐。
	step(12)
	key(KEY_J)
	await choose("接上最后一拍")
	print("home after ", sim.days.duet.at_home(sim), " ", state().state)
	check(state().state == "answered", "回家后原邀约仍能接拍")
	if not fixture("show", false, "12/31  Banban × Yesbi", true):
		return
	await clock_to("23:59")
	key(KEY_J)
	await frames(6)
	await press(button(game.ui.index_page, "今晚，挤一挤"))
	await choose("过一次平安夜")
	var during: float = sim.minutes
	step(55)
	check(game.eve.active and state().state == "waiting" and sim.minutes == during, "真实演出期间冻结生活时钟，不发邀请")
	key(KEY_ESCAPE)
	if game.ui.page != "":
		key(KEY_ESCAPE)
	step(45)
	print("after show ", game.eve.active, " ", game.ui.page, " ", sim.minutes, " ", state().state, " ", sim.days.duet.available.call())
	check(not game.eve.active and state().state == "invited", "演出退出后恢复接续")

func controls() -> void:
	for stub in ["", "12/30  Banban × Banban", "12/30  Banban × nobody", "02/30  Banban × Yesbi", "12/30  Nobi × Bobo", "12/30  Yesbi × Banban"]:
		var id := "legacy_" + str(checks)
		if not fixture(id, false, stub, true):
			return
		step(24)
		var pair: Dictionary = state().pairs
		print("legacy ", stub, " ", state())
		if stub.ends_with("Yesbi × Banban"):
			check(pair.size() == 1 and pair["3:4"].count == 1 and pair["3:4"].first.date == 1230 and state().state == "invited", "旧票根按真实姓名补一次")
			await save_restart("旧票根补录")
			step(20)
			check(state().pairs["3:4"].count == 1 and sim.days.duet.action == "", "旧票根重读不重发")
		elif stub.ends_with("Nobi × Bobo"):
			check(pair.size() == 1 and pair.has("0:1") and state().state == "", "其他票根不触发目标邀约")
		else:
			check(pair.is_empty() and state().state == "", "无有效搭档证据不补录 " + stub)
	if not fixture("solo", true) or not drum("双鼓舞台", 4):
		return
	if not round_trip(1, false, true) or not drum("双鼓舞台", 4):
		return
	if not round_trip(0, true):
		return
	key(KEY_ESCAPE)
	check(not sim.arcade.has("stub") and state().pairs.is_empty() and sim.days.diary.pages.is_empty(), "纯独奏档没有合奏回忆")
	await save_restart("独奏")
	await travel("客厅", 1)
	await clock_to("23:59")
	step(40)
	check(sim.year == 2027 and state().state == "" and sim.days.duet.action == "", "独奏次日无邀请")

func fresh() -> bool:
	if not fixture("fresh", true) or not drum("双鼓舞台", 0):
		return false
	if not round_trip(1, true):
		return false
	check(state().pairs.size() == 1 and state().pairs.has("0:3") and state().state == "", "换搭档仅记录实际两只")
	var stub: String = sim.arcade.stub
	key(KEY_ESCAPE)
	if not await travel("练习鼓", 5) or not drum("练习鼓", 4):
		return false
	if not round_trip(1, false):
		return false
	check(state().pairs["3:4"].first.station == "练习鼓" and state().pairs["3:4"].first.easy, "练习鼓轮奏也记入首曲")
	key(KEY_ESCAPE)
	key(KEY_5)
	if not await travel("选曲台", 5) or not drum("选曲台", 3):
		return false
	if not round_trip(2, true):
		return false
	var row: Dictionary = state().pairs["3:4"]
	check(row.count == 2 and row.last.who == 4 and row.last.mate == 3 and row.last.station == "选曲台" and row.first.who == 3 and state().pairs.size() == 2, "互换声部仍是同一对，首曲和最近一曲保留实际左右")
	check(sim.arcade.stub == stub and coins() == sim.bag.INITIAL_MONEY + 8 and not sim.days.purse.ready, "首票根不覆盖，其他机台不触发首奖")
	key(KEY_ESCAPE)
	if not await save_restart("新档完曲后", true):
		return false
	if not await travel("客厅", 1):
		return false
	await clock_to("09:00")
	step(15)
	check(state().state == "waiting", "当天倒拨时间不发邀请")
	await menu("编队")
	await choose("自由活动")
	key(KEY_ESCAPE)
	await clock_to("23:59")
	if not await save_restart("新档邀约前"):
		return false
	step(36)
	check(sim.year == 2027 and sim.month == 1 and sim.date == 1 and state().state == "waiting", "跨年且自由活动关闭时顺延")
	await toggle_auto(4)
	var teams: Array = sim.teams.duplicate(true)
	step(20)
	if not check(state().state == "invited" and state().day == 20270101 and state().lead == 3 and sim.selected == 4 and teams == sim.teams, "重新开启后发起，不换人不拆队"):
		return false
	key(KEY_4)
	step(2)
	check(state().state == "invited" and sim.days.duet.action == "", "切人中止动作，手帐保留邀请")
	key(KEY_J)
	await choose("明天再约")
	key(KEY_ESCAPE)
	step(25)
	check(state().state == "later" and sim.days.duet.action == "", "推迟后当天不再催")
	await clock_to("23:59")
	step(26)
	check(state().state == "invited" and state().day == 20270102 and state().lead == 4, "第二天由另一只发起")
	key(KEY_J)
	await choose("这次算啦", false)
	key(KEY_ESCAPE)
	await clock_to("23:59")
	step(25)
	check(state().state == "declined" and sim.days.duet.action == "", "婉拒后隔天仍不重发")
	if not await save_restart("新档回应后", true):
		return false
	key(KEY_J)
	await frames(6)
	check(has_label("这次先歇歇") and button(game.ui.content, "接上最后一拍") == null, "婉拒后手帐无接拍按钮")
	key(KEY_ESCAPE)
	if not await travel("双鼓舞台", 5) or not drum("双鼓舞台", 4):
		return false
	if not round_trip(1, true):
		return false
	check(state().state == "waiting" and state().pairs["3:4"].count == 3 and coins() == sim.bag.INITIAL_MONEY + 12, "婉拒后新合奏重新排约")
	key(KEY_ESCAPE)
	if not await travel("客厅", 1):
		return false
	await clock_to("23:59")
	step(35)
	check(state().state == "invited" and state().day == 20270104, "重新赴约次日发出邀请")
	key(KEY_J)
	await choose("接上最后一拍", false)
	check(state().state == "answered" and state().day == 20270104, "鼠标接拍")
	await sleep_twice()
	key(KEY_J)
	await choose("和老搭档再去双鼓舞台")
	if not await wait_for_stage() or not round_trip(1, true):
		return false
	check(state().state == "answered" and state().pairs["3:4"].count == 4 and sim.days.purse.ready, "回应后原约入口继续演奏，不重发邀请")
	key(KEY_ESCAPE)
	return true

func sleep_twice() -> void:
	for n in 2:
		await menu("生活")
		await choose_life("家务", "五只一起睡")
		for i in 400:
			step(1)
			if sim.actor().busy == "睡觉":
				break
		check(sim.actor().busy == "睡觉" and sim.days.duet.action == "", "第 %d 次入睡不插入邀请" % (n + 1))
		await clock_to("23:59")
		step(10)
		check(sim.actor().busy == "睡觉" and sim.days.duet.action == "", "睡眠跨日仍静默")
		for i in 300:
			step(1)
			if not sim.is_bedtime():
				break
		check(not sim.is_bedtime() and state().state == "answered", "自然醒后保留回应")
		step(20)
		print("awake ", sim.date, " ", sim.days.duet.action, " ", state().greeted)
		check(state().pairs["3:4"].count == 3 and coins() == sim.bag.INITIAL_MONEY + 12, "连睡不重发回忆或奖励")
		check(state().greeted == 20270105 + n and sim.days.duet.action == "greet", "醒后当天仅一次招呼")
		step(60)



func cold_start() -> void:
	var expected := ["waiting", "waiting", "answered", "waiting", "waiting", "declined"]
	var dates := [20261225, 20261225, 20261226, 20261231, 20261231, 20270103]
	for i in expected.size():
		slot = "user://proof_%d.cfg" % i
		if not await resume():
			return
		var date: int = sim.year * 10000 + sim.month * 100 + sim.date
		check(date == dates[i] and state().get("state") == expected[i] and state().get("pairs", {}).get("3:4", {}).get("count") == 2, "独立进程恢复样本 %d 的日期和状态" % i)
		check(tickets() == (8 if i < 3 else 16) and coins() == sim.bag.INITIAL_MONEY + (12 if i < 3 else 8), "样本 %d 保留旧奖券和萝卜币" % i)
		var old := state()
		var purse: Dictionary = sim.days.purse.save()
		var arcade: Dictionary = sim.arcade.duplicate(true)
		for read in 2:
			game.load_game(true)
			check(state() == old and sim.days.purse.save() == purse and sim.arcade == arcade, "样本 %d 第 %d 次读档不重发" % [i, read + 1])
		if i == 1 or i == 4:
			step(42)
			check(state().state == ("invited" if i == 1 else "waiting"), "跨日自动接续遵守自由活动设置")
		elif i == 2 or i == 5:
			step(20)
			check(sim.days.duet.action == "" and state() == old, "回应后冷启动不重播")

func run() -> void:
	if not check(DisplayServer.get_name() == "headless" and "glm-a5" in OS.get_user_data_dir(), "隔离用户目录"):
		quit(2)
		return
	for path in ["life.gd", "life_menu.gd", "kitchen_menu.gd"]:
		var script: Script = load("res://snow_street/" + path)
		if not check(script != null and script.can_instantiate(), "入口依赖可实例化 " + path):
			quit(2)
			return
	if "--blockers" in OS.get_cmdline_user_args():
		if await make_old() and await resume():
			await blockers()
	elif "--cold-start" in OS.get_cmdline_user_args():
		await cold_start()
	else:
		if not await lunch():
			check(false, "旧档两日路线完整")
		if not await fresh():
			check(false, "新档跨年路线完整")
		await controls()
		await blockers()
		check(proof_index == 6, "两条路线各留三个冷启动样本")
	print("A5 checks=", checks, " failures=", failures, " keyboard=", key_count, " mouse=", mouse_count, " touch=", touch_count)
	quit(1 if failures else 0)
