extends SceneTree
## 分两次启动，同一场景分别传 --free-life --isolated 和另加 --touch-preview。
## 只查最终可见控件和提示属性，不用无头视口推断真机裁切、字号或触摸命中。
const Song = preload("res://snow_street/drum_song.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
var game
var sim
var ui
var phone := false
var checks := 0
var failures := 0
var keys := RegEx.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "--isolated" not in args or "--free-life" not in args \
			or not "builds/verify/" in OS.get_user_data_dir().replace("\\", "/"):
		printerr("需要隔离副本、builds/verify 下的用户目录和无头静音参数")
		quit(2)
		return
	phone = "--touch-preview" in args
	keys.compile(r"(?<![A-Za-z0-9_])(?:[A-Z]|WASD|Esc|Enter|Shift|Ctrl|Tab)(?![A-Za-z0-9_])|键盘|鼠标|滚轮|右键|左键|按住空格")
	run.call_deferred()


func check(ok: bool, title: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", title)
	return ok


func words(title: String, control: Control, touch: String, desktop: String, tip := false) -> void:
	var line: String = control.tooltip_text if tip else control.text
	var expected := touch if phone else desktop
	print(title, " = ", line)
	check(control.is_visible_in_tree() and expected in line and (not phone or keys.search(line) == null),
			title + " 期望 " + expected + "，得到 " + line)


func page_words(title: String, touch: String, desktop: String) -> void:
	var lines := PackedStringArray()
	for node in ui.content.find_children("*", "Control", true, false):
		if (node is Label or node is Button or node is RichTextLabel) and node.is_visible_in_tree():
			lines.append(node.text)
	var text := "\n".join(lines)
	var expected := touch if phone else desktop
	check(expected in text and (not phone or keys.search(text) == null), title + " 期望 " + expected + "\n" + text)


func clear_jobs() -> void:
	for i in 5:
		sim.clear(i)
	sim.manual = false
	sim.flash_until = 0.


func open_menu() -> void:
	if phone:
		# 从根视口点一次，确认团聚提示确实能从 HUD 打开。
		await process_frame
		var b: Button = ui.compact
		var at := b.get_global_transform_with_canvas() * (b.size * .5)
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = at
			event.pressed = down
			root.push_input(event, true)
			await process_frame
	else:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_M
			event.pressed = down
			root.push_input(event, true)
	check(ui.expanded, "从场景打开菜单")
	ui.render()


func street() -> void:
	ui.render()
	words("电玩城直达", ui.current, "点「互动」", "按 F")
	words("菜单按钮", ui.compact, "菜单", "菜单   M")
	words("菜单提示属性", ui.compact, "存档", "存档    ·    M", true)
	if phone:
		words("街面动作", ui.touch.first, "互动", "")
	sim.flash_until = 0.
	ui.toggle_menu()
	ui.render()
	check(not ui.current.is_visible_in_tree(), "展开时不显示待办的 WASD 接管提示")
	words("菜单拍照", ui.drawer.photo_button, "拍照", "拍照")
	words("拍照提示属性", ui.drawer.photo_button, "拍下", "·    P", true)
	ui.toggle_menu()
	clear_jobs()
	for i in 5:
		sim.people[i].p = Vector2(10., 22.75) + sim.LINE[i]
	game._update_view()
	ui.render()
	if phone:
		check(not ui.current.is_visible_in_tree(), "开场 WASD、J、M 不应出现在触屏底栏")
	else:
		words("开场", ui.current, "", "WASD 走动")
	var ground: bool = game.allow_ground
	game.toggle_ground()
	ui.render()
	if phone:
		check(game.allow_ground == ground and not ui.current.is_visible_in_tree(), "触屏拒绝切换点地")
	else:
		check(game.allow_ground != ground, "桌面保留点地开关")
		if game.allow_ground:
			game.toggle_ground()
			ui.render()
		words("关闭点地", ui.current, "", "按 WASD 走动")
	game.remember_view()
	ui.render()
	words("跟随镜头", ui.current, "复位", "按 R")
	ui.travel("练习鼓")
	ui.render()
	words("出发导航", ui.current, "点「互动」", "按 F")
	clear_jobs()
	ui.go_photo()
	ui.render()
	words("留影导航", ui.current, "点「拍照」", "按 P")
	sim.days.tracking = false
	clear_jobs()
	sim.story = 8.
	sim.days.wishes = true
	await open_menu()
	words("节日团聚菜单", ui.drawer.status, "拍照", "按 P")
	if ui.expanded:
		ui.toggle_menu()
	sim.story = 0.
	ui.show_page("时光")
	ui.daily.clock_tab = "声音与操作"
	ui.rebuild()
	ui.render()
	page_words("操作说明", "左下摇杆", "按住 Shift")
	ui.show_page("")


func dining(zone: int) -> void:
	clear_jobs()
	var a: Dictionary = sim.actor()
	a.zone = zone
	a.p = Shops.aisle(zone, sim.selected)
	game._update_view()
	ui.render()
	if phone:
		check(not ui.current.is_visible_in_tree(), "普通桌边提示已由触屏动作替代")
		words("入座", ui.touch.sit, "入座", "")
	game.shop_sit()
	for step in 80:
		sim.update(.06, Vector2.ZERO, true)
		game.art.update_table(zone)
		if game.art.diners.get(sim.selected, -1.) >= 0.:
			break
	ui.render()
	check(game.art.diners.get(sim.selected, -1.) >= 0., "实际落座 %d" % zone)
	words("落座 %d" % zone, ui.current, "点单 / 分享", "F 一起享用    ·    G 起身")
	if phone:
		words("分享", ui.touch.first, "点单 / 分享", "")
		words("离席", ui.touch.sit, "起身", "")
	game.art.leave_table()


func hide_and_seek() -> void:
	clear_jobs()
	sim.days.tale.key = "end"
	sim.date = 25
	sim.minutes = 770.
	game.tale.complete()
	for i in 5:
		sim.people[i].zone = 1
		sim.people[i].p = sim.PARTY[i]
	game._update_view()
	var games = sim.days.games
	ui.show_page(games.PAGE)
	ui.render()
	page_words("躲猫猫说明", "点「找人」", "按 F")
	ui.show_page("")
	if not check(games.start(sim), "开始躲猫猫 " + games.message):
		return
	for step in 1800:
		sim.update(.06, Vector2.ZERO, true)
		if not games.active() or games.session.ready:
			break
	if check(games.active() and games.session.ready, "四只藏好"):
		ui.show_page(games.PAGE)
		ui.render()
		page_words("藏好后重开", "点「找人」", "按 F 找人")
		ui.show_page("")
		var spot: Array = games.SPOTS[games.session.spots[0]]
		sim.actor().zone = spot[0]
		sim.actor().p = spot[1]
		games.update(sim, .06)
		game._update_view()
		ui.render()
		words("找人按钮", ui.games_menu.shortcut, "找人", "F 找人")
		if phone:
			words("右下找人", ui.touch.first, "找人", "")
	games.cancel(sim)


func spoon() -> void:
	var echo = game.after.echo
	echo.enter()
	if not check(echo.active, "进入厨房木勺"):
		return
	words("木勺开局", echo.again, "再听一遍", "再听一遍   R")
	for turn in 3:
		for step in 10:
			if echo.phase == "answer":
				break
			echo.frame(echo.left + .01)
		if not check(echo.phase == "answer" and echo.turn == turn, "木勺轮次 %d" % turn):
			break
		for beat in echo.pattern:
			echo.pads[beat].pressed.emit()
	check(echo.phase == "done", "木勺完成")
	words("木勺结算", echo.again, "再来一局", "再来一局   R")
	echo.again.pressed.emit()
	words("木勺重开", echo.again, "再听一遍", "再听一遍   R")
	echo.leave()


func run() -> void:
	set_meta("arcade_fast", true)
	game = load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	ui = game.ui
	sim = game.sim
	ui.motion_off = true
	game.eve.audio = false
	check(ui.phone == phone, "平台分支必须与启动参数一致")
	await street()
	sim.time = 12.
	sim.minutes = 18. * 60.
	dining(28)
	dining(0)
	hide_and_seek()
	spoon()
	# 鼓谱的 R 是鼓边。验证实际谱面解析，避免把谱面当作键盘提示清理。
	for piece in [Song.Repertoire.SNOW, Song.Repertoire.KITCHEN, Song.Repertoire.RIVER]:
		var notes := Song._build_notes(0, 2, false, piece)
		check(notes.any(func(n): return n.rim) and notes.any(func(n): return not n.rim), "鼓心与鼓边 %d" % piece)
	game.free()
	print("SNOW_PHONE_WORDS phone=", phone, " checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
