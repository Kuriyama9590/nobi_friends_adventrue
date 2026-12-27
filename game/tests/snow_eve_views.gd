extends SceneTree
## GLM 独立取景：小熊绘本翻页三阶段（抬起、翻过、落下）与落定。
## 只允许 glm-days 专用隔离桌面跑器调用；纸角阈值沿用 snow_bear_pages 原判据，不放宽。
const LIFE = preload("res://snow_street/life.tscn")

var game
var tale
var photos := 0
var failures := 0

func _initialize() -> void:
	var flags := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "--isolated" in flags \
			or not "glm-days" in OS.get_user_data_dir():
		quit(2)
		return
	run.call_deferred()

func fail(context: String) -> void:
	failures += 1
	printerr("FAIL ", context)

func check(ok: bool, context: String) -> void:
	if not ok:
		fail(context)

func out_dir() -> String:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--shot-dir" and i + 1 < args.size():
			return args[i + 1] + "/"
	return "res://builds/verify/glm-days/shots/eve-views/"

func enter(key: String, line: int) -> void:
	tale.reset()
	game.ui.motion_off = false
	var sim = game.sim
	for i in 5:
		sim.clear(i)
	sim.meeting = false
	sim.story = 0.
	sim.done.erase("tale_cue")
	game.art.leave_table()
	game.last_zone = -1
	tale.st.key = key
	tale.st.line = line
	tale.st.away = false
	tale.go_to(true)
	tale.st.auto_read = false
	show_at(0.)
	check(tale.stage.current == key and tale.stage.line == line, "%s:%d" % [key, line])

func show_at(age: float) -> void:
	tale.age = age
	game._update_view()

func current_book():
	return tale.stage.props.cached.bear_in_blue.get_node("BearBook")

func snap(path: String, tag: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im == null or im.is_empty():
		fail("空图 " + tag)
		return
	if im.save_png(path) != OK:
		fail("保存 " + tag)
		return
	photos += 1
	print("SNAP ", tag, " ", path, " ", im.get_width(), "x", im.get_height())

func run() -> void:
	var dir := out_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	game = LIFE.instantiate()
	root.add_child(game)
	game.eve.audio = false
	tale = game.tale
	tale.begin()
	game.tick(0.)
	await process_frame
	enter("street", 2)
	var book = current_book()
	show_at(.42)
	await snap(dir + "turn-0-hold.png", "持书")
	tale.choose()
	show_at(1.7)
	if tale.action != "turn" or tale.st.line != 3:
		fail("等待玩家翻页")
	tale.choose()
	show_at(0.)
	var marks: Array[float] = [.22, .52, .86]
	var names := ["lift", "flip", "land"]
	var got := 0
	var peak := 0.
	var previous := Vector3(.201, .065, -.1145)
	var jump := 0.
	for frame in range(1, 82):
		tale.age = frame / 60.
		tale.stage.paint(tale, 1. / 60.)
		game._update_view()
		if book.page_pose.size() > 0 and book.page_pose[0].size() > 0:
			var corner: Vector3 = book.page_pose[0][0]
			peak = maxf(peak, corner.y)
			jump = maxf(jump, previous.distance_to(corner))
			previous = corner
		while got < marks.size() and book.progress >= marks[got]:
			await snap(dir + "turn-%d-%s.png" % [got + 1, names[got]],
					"%s frame=%d progress=%.3f" % [names[got], frame, book.progress])
			got += 1
	if got != marks.size():
		fail("三阶段截图不足 %d/3" % got)
	print("GPU 纸角峰值 ", peak, " 单帧最大位移 ", jump)
	if peak <= .215:
		fail("GPU 纸角峰值不足")
	if jump >= .04:
		fail("GPU 纸角跳变")
	show_at(2.2)
	await snap(dir + "turn-4-settled.png", "落定")
	print("EVE_VIEWS photos=", photos, " failures=", failures)
	quit(1 if failures else 0)
