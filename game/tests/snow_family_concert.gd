extends SceneTree
## 只跑隔离内存档。拍照探针只计调用，不创建照片。触点经过 Viewport 和实际 GUI 控件。
const Sim = preload("res://snow_street/life_state.gd")
const Games = preload("res://snow_street/home_games.gd")
const Menu = preload("res://snow_street/family_concert_menu.gd")
var cases := 0
var failures := 0


class Music:
	var enabled := false
	func silence() -> void:
		pass


class App:
	var sim: Sim
	var music := Music.new()
	var arcade := {"active": false, "worker": Thread.new()}
	var eve := {"active": false, "audio": false}
	var snapping := false
	var framed := 0
	var calls := 0
	func photo_subjects() -> int:
		return framed
	func take_photo() -> void:
		calls += 1


class UI extends CanvasLayer:
	var game := App.new()
	var sim: Sim
	var page := "小家音乐会"
	var phone := true
	var content := VBoxContainer.new()
	var hint := ""

	func show_page(next: String) -> void:
		page = next

	func notice(words: String) -> void:
		hint = words

	func bar(parent: Control) -> HBoxContainer:
		var row := HBoxContainer.new()
		parent.add_child(row)
		return row

	func label(parent: Control, words: String, size: int, color: String) -> Label:
		var l := Label.new()
		l.text = words
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", Color(color))
		parent.add_child(l)
		return l

	func button(parent: Control, words: String, fn: Callable, _main: bool, _size := 16) -> Button:
		var b := Button.new()
		b.text = words
		b.add_theme_stylebox_override("normal", StyleBoxFlat.new())
		b.add_theme_stylebox_override("hover", StyleBoxFlat.new())
		b.add_theme_stylebox_override("pressed", StyleBoxFlat.new())
		b.pressed.connect(fn)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		parent.add_child(b)
		return b

	func find(words: String) -> Button:
		for b: Button in content.find_children("*", "Button", true, false):
			if b.is_visible_in_tree() and b.text == words:
				return b
		return null


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, name: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("FAIL ", name)


func household() -> Sim:
	var sim := Sim.new([])
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.teams = [[3, 1], [0, 2, 4]]
	sim.arcade = {"tickets": 17, "delay": 0}
	for i in 5:
		sim.people[i].p = Sim.PARTY[i]
		sim.people[i].zone = 1
		sim.people[i].auto = i % 2 == 0
	return sim


func rules() -> void:
	var sim := household()
	var games := sim.days.games
	var c := games.concert
	var old := games.save()
	var before := sim.snapshot().encode_to_text()
	for pair: Array in [[2], [1, 1], [0, 1], [-1, 1], [1, 5], [1., 3]]:
		check(not c.begin(sim, pair, false), "拒绝无效领奏 %s" % [pair])
	check(c.begin(sim, [2, 4], true) and not c.begin(sim, [1, 3], false), "排练互斥")
	check(c.tap(sim, 4.8) and c.tap(sim, 14.4), "排练两段")
	c.advance(sim, 24.)
	check(not c.running and sim.snapshot().encode_to_text() == before, "排练不改原档")
	check(c.begin(sim, [1, 2], false), "自愿跳过排练")
	c.advance(sim, 40.)
	check(c.program.is_empty(), "挂机不记场次")
	c.begin(sim, [1, 2], false)
	c.tap(sim, 4.8)
	c.advance(sim, 40.)
	check(c.program.is_empty(), "只参与一段不记场次")
	c.begin(sim, [3, 1], false)
	check(not c.tap(sim, NAN) and not c.tap(sim, 4.4) and not c.tap(sim, 0.), "非数、抢拍和回拨")
	for i in 28:
		check(c.tap(sim, 4.8 + 1.2 * i) and not c.tap(sim, c.clock), "一拍只算一次 %d" % i)
	check(c.hits == [8, 8, 12] and games.save() == old, "完整跟拍仍须听完尾声")
	c.advance(sim, 40.)
	c.advance(sim, 42.)
	var saved := games.save()
	check(saved.version == 2 and saved.concert.shows == 1 and saved.concert.leads == [3, 1], "一次节目单")
	var copy := Games.new()
	check(copy.restore(saved) and copy.save() == saved, "节目单存读")
	for patch: Dictionary in [{"leads": [3, 3]}, {"player": 1}, {"hits": [1, 1, 13]}, {"hits": [0, 8, 2]},
			{"hits": [1, 1, 2.]}, {"shows": 0}, {"photo": "fake"}]:
		var bad := saved.duplicate(true)
		bad.concert.merge(patch, true)
		check(not copy.restore(bad) and copy.save() == saved, "节目单坏档原子拒绝 %s" % patch)
	for patch: Dictionary in [{"version": 1}, {"version": 3}, {"concert": null}, {"session": {"bad": 1}}]:
		var bad := saved.duplicate(true)
		bad.merge(patch, true)
		check(not copy.restore(bad) and copy.save() == saved, "不放宽原有结构 %s" % patch)
	check(copy.restore(old) and copy.save() == old and copy.concert.program.is_empty(), "旧档无节目单")
	var restored := Sim.new([])
	var cfg := ConfigFile.new()
	check(cfg.parse(sim.snapshot().encode_to_text()) == OK and restored.read_config(cfg)
			and restored.days.games.save() == saved, "生活 ConfigFile 文本往返")
	check(games.start(sim) and not c.begin(sim, [1, 3], false), "躲猫猫中拒绝开演")
	var hidden := games.save()
	check(copy.restore(hidden) and copy.save() == hidden and copy.active(), "躲猫猫中局与节目单同存")


func touch(at: Vector2, finger: int, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	root.push_input(event, true)


func push(ui: UI, words: String) -> void:
	var b := ui.find(words)
	check(b != null and not b.disabled, "按钮可用 " + words)
	if b and not b.disabled:
		b.pressed.emit()


func run() -> void:
	rules()
	var ui := UI.new()
	var sim := household()
	ui.sim = sim
	ui.game.sim = sim
	root.add_child(ui)
	var scroll := ScrollContainer.new()
	scroll.size = Vector2(630, 640)
	ui.add_child(scroll)
	ui.content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(ui.content)
	var menu := Menu.new()
	menu.page(ui)
	var c := sim.days.games.concert
	var before := sim.snapshot().encode_to_text()
	check(ui.find("开演 · 40 秒").disabled, "未选不能演")
	push(ui, sim.HEROES[2])
	push(ui, sim.HEROES[4])
	push(ui, "开演 · 40 秒")
	check(menu.active() and c.leads == [2, 4], "按顺序选伙伴")
	menu._sheet.set_process(false)
	await process_frame
	await process_frame
	check(menu._pad.size.y >= 100 and scroll.get_global_rect().encloses(menu._pad.get_global_rect()), "拍点落在触控区")
	var at := menu._pad.get_global_rect().get_center()
	menu._frame(4.8)
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.pressed = true
	emulated.position = at
	root.push_input(emulated, true)
	emulated.pressed = false
	root.push_input(emulated, true)
	check(c.cursor == 0, "模拟鼠标不重复打拍")
	touch(at, 0, true)
	touch(at, 1, true)
	touch(at, 0, false)
	touch(at, 1, false)
	check(c.hits == [1, 0, 0] and menu._faces[2].modulate == Color.WHITE, "双指同拍只中一次，观众跟拍")
	menu._frame(2.4)
	touch(at, 1, true)
	touch(at, 1, false)
	check(c.hits == [2, 0, 0] and c.missed == 1 and c.reply.contains("接回"), "漏拍后接回")
	menu._sheet.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	menu._frame(8.)
	check(menu.active() and c.paused and is_equal_approx(c.clock, 7.2), "失焦暂停")
	push(ui, "继续")
	menu._frame(7.2)
	check(c.part() == 1 and menu._faces[1].modulate == Color.WHITE, "第二位接手")
	push(ui, "暂停")
	push(ui, "重来")
	check(c.clock == 0. and c.hits == [0, 0, 0] and c.missed == 0 and not c.paused, "暂停中重来")
	push(ui, "离开")
	check(not menu.active() and sim.snapshot().encode_to_text() == before, "提前离开整档不变")
	ui.page = "小家音乐会"
	menu.page(ui)
	push(ui, sim.HEROES[1])
	push(ui, sim.HEROES[3])
	var old_play := ui.find("开演 · 40 秒")
	push(ui, "先排练")
	old_play.pressed.emit()
	menu._frame(24.)
	check(not menu.active() and c.practice and c.program.is_empty(), "旧按钮不把排练变为正式演出")
	push(ui, "开演 · 40 秒")
	c.tap(sim, 4.8)
	c.tap(sim, 14.4)
	menu._frame(25.6)
	menu._frame(1.)
	check(not menu.active() and c.program.shows == 1 and c.program.hits == [1, 1, 0], "演完只记一次")
	check(sim.arcade == {"tickets": 17, "delay": 0} and sim.days.photos.is_empty(), "机台和相册未变")
	var photo := ui.find("回到屋里拍合照")
	push(ui, "回到屋里拍合照")
	check(ui.game.calls == 0 and ui.hint.contains("框进来"), "不在画内不代拍")
	ui.page = "小家音乐会"
	menu.page(ui)
	ui.game.framed = 31
	photo.pressed.emit()
	check(ui.game.calls == 0, "跨页面旧合照按钮无效")
	push(ui, "回到屋里拍合照")
	check(ui.game.calls == 1 and ui.page == "" and sim.days.photos.is_empty(), "真实合照回调一次，不写假照")
	ui.page = "小家音乐会"
	menu.page(ui)
	push(ui, sim.HEROES[1])
	push(ui, sim.HEROES[4])
	ui.game.music.enabled = true
	push(ui, "开演 · 40 秒")
	check(menu._track.playing and is_equal_approx(menu._track.stream.get_length(), 40.), "既有双鼓曲目启动")
	push(ui, "暂停")
	check(menu._track.stream_paused, "暂停音轨")
	push(ui, "继续")
	check(not menu._track.stream_paused, "恢复音轨")
	c.tap(sim, 4.8)
	c.tap(sim, 14.4)
	c.advance(sim, 39.95)
	menu._track.stop()
	menu._frame(.1)
	check(not menu.active() and c.program.shows == 1, "尾声主动停播不发节目单")
	push(ui, "开演 · 40 秒")
	menu._sheet.set_process(false)
	c.tap(sim, 4.8)
	c.tap(sim, 14.4)
	menu._track.seek(39.96)
	await menu._track.finished
	menu._frame(0.)
	check(not menu.active() and c.program.shows == 2, "原曲自然结束信号只结算一次")
	push(ui, "开演 · 40 秒")
	sim.queue(4, 1, Vector2(6., 1.18), "原有任务")
	var jobs: Array = sim.people[4].tasks.duplicate(true)
	menu._frame(1.)
	check(not menu.active() and not menu._track.playing and sim.people[4].tasks == jobs and c.program.shows == 2, "新任务打断不清行程")
	push(ui, "开演 · 40 秒")
	check(not menu.active() and sim.people[4].tasks == jobs, "有行程时不抢人")
	sim.clear(4)
	ui.game.music.enabled = false
	push(ui, "开演 · 40 秒")
	var restart := ui.find("重来")
	c.tap(sim, 4.8)
	c.tap(sim, 14.4)
	check(sim.read_config(household().snapshot()), "演出中切档")
	restart.pressed.emit()
	menu._frame(30.)
	check(not menu.active() and c.program.shows == 2 and sim.days.games.concert.program.is_empty(), "旧局和按钮不能结算到新档")
	menu.page(ui)
	push(ui, sim.HEROES[4])
	push(ui, sim.HEROES[1])
	push(ui, "开演 · 40 秒")
	var next := sim.days.games.concert
	next.tap(sim, 4.8)
	next.tap(sim, 14.4)
	var sheet := menu._sheet
	ui.content.remove_child(sheet)
	sheet.queue_free()
	check(not menu.active() and not next.running and next.program.is_empty(), "父页拆除立即释放互斥，不记未完的一局")
	ui.queue_free()
	await process_frame
	print("snow_family_concert cases=", cases, " failures=", failures)
	quit(1 if failures else 0)
