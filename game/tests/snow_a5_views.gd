extends SceneTree
## A5 隔离实拍：只走真实完曲、次日邀请、在家接拍和手帐回看。
## 桌面批次用键盘；触屏批次用 --touch-preview 与模拟触摸。所有输入只发给本进程。

const Life = preload("res://snow_street/life.tscn")
const PARTICLE := [3, 4]

var game
var sim
var batch := ""
var folder := ""
var checks := 0
var failures := 0
var photos := 0
var key_count := 0
var mouse_count := 0
var touch_count := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
	return ok


func frames(count: int = 2) -> void:
	for i in count:
		await process_frame


func key(code: Key, ctrl := false) -> void:
	key_count += 1
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event, true)


func tap_control(control: Control) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree() and not control.disabled,
			"可触控按钮 " + (control.text if control else "缺失")):
		return false
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	if not check(root.get_visible_rect().has_point(point), "屏内 " + (control.text if control else "控件")):
		return false
	touch_count += 1
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 7
		event.position = point
		event.pressed = down
		root.push_input(event, true)
		await frames(2)
	return true


func find_button(parent: Node, label: String) -> Button:
	if parent == null or not is_instance_valid(parent):
		return null
	for child in parent.find_children("*", "BaseButton", true, false):
		var button := child as Button
		if button != null and is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
			if button.text == label:
				return button
	return null


func capture(label: String, required_labels: PackedStringArray = []) -> bool:
	await frames(4)
	await RenderingServer.frame_post_draw
	var picture: Image = root.get_texture().get_image()
	if not check(picture != null and not picture.is_empty(), label + " 没有画面"):
		return false
	check(picture.get_width() == 1280 and picture.get_height() == 800, "画面尺寸 " + label)
	var average := 0.0
	var average2 := 0.0
	for x in 32:
		for y in 20:
			var value: float = picture.get_pixel(x * picture.get_width() / 32, y * picture.get_height() / 20).get_luminance()
			average += value / 640.0
			average2 += value * value / 640.0
	check(average > 0.02 and average < 0.985 and average2 - average * average > 0.0005, "画面亮度 " + label)
	if not required_labels.is_empty():
		var found: PackedStringArray = []
		for item in game.ui.content.find_children("*", "Label", true, false):
			if item.is_visible_in_tree():
				for required in required_labels:
					if required in item.text and not required in found:
						found.append(required)
		check(found.size() == required_labels.size(), "画面文字 " + label + " " + " / ".join(required_labels))
	if not check(picture.save_png(folder + "/" + label + ".png") == OK, "写入 " + label):
		return false
	print("SHOT ", label, " ", picture.get_size(), " mean=", snappedf(average, 0.01))
	photos += 1
	return true


func setup() -> bool:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--batch")
	if index >= 0 and index + 1 < args.size():
		batch = args[index + 1]
	var shot_index := args.find("--shot-dir")
	if shot_index >= 0 and shot_index + 1 < args.size():
		folder = args[shot_index + 1]
	if not check(batch in ["desktop", "touch"], "实拍批次有效"):
		return false
	var wants_touch := batch == "touch"
	check(wants_touch == ("--touch-preview" in args), "触屏预览与批次一致")
	check(DisplayServer.get_name() != "headless", "实拍不在无头模式")
	check("glm-a5" in OS.get_user_data_dir(), "APPDATA 隔离目录")
	check("glm-a5" in folder and folder.is_absolute_path(), "截图独立目录")
	check(root.size == Vector2i(1280, 800), "实拍窗口尺寸")
	if failures > 0:
		return false
	DirAccess.make_dir_recursive_absolute(folder)

	game = Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.tick(0.0)
	sim = game.sim
	game.ui.motion_off = true
	sim.year = 2026
	sim.month = 12
	sim.date = 31
	sim.minutes = 720.0
	sim.pace = 1.0
	sim.selected = 3
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.saved_teams = []
	sim.story = 0.0
	sim.days.tale.key = "end"
	sim.story_seen = true
	sim.days.purse.unlock()
	sim.arcade = {}
	for i in 5:
		sim.clear(i)
		var person: Dictionary = sim.people[i]
		person.zone = 5
		person.p = sim.position_for(5, Vector2(-49.0, -64.6), i)
		person.auto = i in PARTICLE
		person.busy = ""
		person.moving = false
		person.path = PackedVector2Array()
		person.remaining = 0.0
		person.stair = -1.0
		person.waiting = false
		person.bath_wait = false
		person.next_idle = 999999.0
	game._update_view()
	game.ui.render()
	await frames(3)
	return check(game.near_name == "双鼓舞台" and sim.days.purse.unlocked and sim.selected == 3,
			"完曲前处于双鼓舞台")


func complete_song() -> bool:
	key(KEY_F)
	await frames(3)
	if not check(game.arcade.active and game.arcade.phase == "choose" and game.arcade.station == "双鼓舞台",
			"F 进入双鼓舞台"):
		return false
	for i in 5:
		if game.arcade.cast[game.arcade.partner] == 4:
			break
		key(KEY_TAB)
		await frames(2)
	if not check(game.arcade.cast[game.arcade.partner] == 4, "选中 Yesbi 为搭档"):
		return false
	key(KEY_2)
	key(KEY_ENTER)
	for i in 600:
		game._process(0.02)
		if game.arcade.phase != "loading":
			break
		game.arcade.prepare_music()
		await process_frame
	if not check(game.arcade.phase == "play" and game.arcade.mode == 1, "实际开曲"):
		return false
	game.arcade.track.stop()
	var song = game.arcade.song
	var note_index := 0
	for i in 3600:
		if game.arcade.phase != "play":
			break
		while note_index < song.notes.size() and song.notes[note_index].t <= game.arcade.t + 0.01:
			var note: Dictionary = song.notes[note_index]
			if not note.cpu:
				key([KEY_D, KEY_F, KEY_J, KEY_K][int(note.lane) * 2 + int(note.rim)])
			note_index += 1
		game._process(0.02)
	if not check(game.arcade.phase == "end" and song.ended and song.score > 0 and song.tickets > 0,
			"获奖完曲真实结算"):
		return false
	check(sim.days.duet.save().get("state") == "waiting" and sim.arcade.has("stub"), "完曲留下回忆与票根")
	if not await capture("01_completed_song"):
		return false
	key(KEY_ESCAPE)
	await frames(4)
	game.interrupt_moment()
	return check(not game.arcade.active and sim.days.duet.save().get("state") == "waiting", "退出机台保留待接续")


func wait_for_next_day() -> bool:
	sim.minutes = 1439.0
	sim.pace = 4.0
	for i in 5:
		sim.clear(i)
		var person: Dictionary = sim.people[i]
		person.zone = 1
		person.p = sim.position_for(1, Vector2(5.6, 5.2), i)
		person.auto = i in PARTICLE
		person.busy = ""
		person.moving = false
		person.path = PackedVector2Array()
		person.remaining = 0.0
		person.stair = -1.0
		person.waiting = false
		person.bath_wait = false
		person.next_idle = 999999.0
	# 完曲记录是 Banban 先、Yesbi 后；次日由原曲的另一只 Banban 主动敲。
	sim.selected = 4
	game.ui.show_page("")
	game._update_view()
	game.interrupt_moment()
	for i in 900:
		game._process(0.06)
		if sim.date == 1 and sim.days.duet.state == "invited" and sim.days.duet.action == "invite":
			break
	print("NEXT_DAY_DEBUG date=", sim.year, "-", sim.month, "-", sim.date,
			" state=", sim.days.duet.state, " action=", sim.days.duet.action,
			" lead=", sim.days.duet.lead, " at_home=", sim.days.duet.at_home(sim),
			" available=", sim.days.duet.available.call(),
			" moment=", game.art.moments.current, game.art.moments.pending,
			" ui=", game.ui.visible, game.ui.page, game.ui.expanded)
	if not check(sim.date == 1 and sim.days.duet.state == "invited" and sim.days.duet.lead == 3
			and sim.days.duet.action == "invite", "次日 Banban 主动邀约"):
		return false
	for i in 4:
		game._process(0.06)
	if batch == "desktop":
		check(game.ui.prompt.visible and "接上最后一拍" in game.ui.prompt.text, "桌面邀约提示可见")
	else:
		check(is_instance_valid(game.ui.touch.first) and game.ui.touch.first.visible
				and game.ui.touch.first.text == "接拍", "触屏邀约按钮可见")
	return await capture("02_next_day_invitation")


func answer_at_home() -> bool:
	if batch == "desktop":
		key(KEY_F)
	else:
		if not await tap_control(game.ui.touch.first):
			return false
	await frames(1)
	game._process(0.06)
	await frames(3)
	if not check(sim.days.duet.state == "answered" and sim.days.duet.action == "answer",
			"在家接上最后一拍"):
		return false
	var recorded := false
	for date in sim.days.diary.pages:
		for line in sim.days.diary.pages[date].lines:
			if line.who == [3, 4] and "最后一拍" in line.detail:
				recorded = true
	check(recorded, "回应只记 Banban 和 Yesbi")
	return await capture("03_home_answer")


func open_record() -> bool:
	if batch == "desktop":
		key(KEY_J)
	else:
		game.ui.show_page("")
		await frames(3)
		if not await tap_control(game.ui.compact):
			return false
		var journal := find_button(game.ui.drawer.drawer, "冬日手帐")
		if not await tap_control(journal):
			return false
	await frames(5)
	if not check(game.ui.page == "手帐" and game.ui.section_name == "约好了", "打开约好了手帐"):
		return false
	var has_record := false
	for item in game.ui.content.find_children("*", "Label", true, false):
		if item.is_visible_in_tree() and "接上了最后一拍" in item.text:
			has_record = true
	if not check(has_record, "手帐可见接拍记录"):
		return false
	return await capture("04_handbook_record", ["接上了最后一拍"])


func run() -> void:
	if not await setup():
		print("A5_VIEW ", batch, " checks=", checks, " photos=", photos, " failures=", failures,
				" keyboard=", key_count, " mouse=", mouse_count, " touch=", touch_count)
		quit(1)
		return
	if await complete_song():
		if await wait_for_next_day():
			if await answer_at_home():
				await open_record()
			else:
				check(false, "在家接拍完整")
		else:
			check(false, "次日邀约完整")
	else:
		check(false, "完曲完整")
	game.music.finish()
	game.eve.sound.stop_all()
	game.chatter.silence()
	await frames(2)
	print("A5_VIEW_CHECKS ", checks, " checks, ", failures, " failures")
	print("A5_VIEW ", batch, " checks=", checks, " photos=", photos, " failures=", failures,
			" keyboard=", key_count, " mouse=", mouse_count, " touch=", touch_count)
	quit(0 if failures == 0 and photos == 4 else 1)
