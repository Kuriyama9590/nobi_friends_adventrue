extends SceneTree
## tools/build_snow_street.ps1 -FirstNight。两个隔离进程共用一次性 APPDATA。
const SLOT := "user://first_night_test.cfg"
var app
var sim
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label, " ", sim.message)
	return ok

func key(code: Key, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.ctrl_pressed = ctrl
	app._unhandled_input(event)
	event.pressed = false
	app._input(event)

func choose(label: String) -> bool:
	for b in app.ui.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.is_queued_for_deletion() and not b.disabled and b.text == label:
			b.pressed.emit()
			return check(true, label)
	return check(false, label)

func arrive(gathering := false) -> bool:
	for i in 3600:
		sim.update(.08, Vector2.ZERO, i % 220 < 88)
		if sim.people.all(func(a): return a.tasks.is_empty()):
			app._process(.02)
			if gathering:
				check(not sim.meeting and sim.people.all(func(a):
					return a.p.distance_to(Vector2(5.75, 5.02)) < 2.), "围炉站位")
			return check(sim.people.all(func(a): return a.zone == 1), "全部到家")
	return check(false, "行程超时")

func start() -> void:
	if not check(not FileAccess.file_exists(SLOT) and sim.days.visits == 0, "空档"): return
	key(KEY_J)
	if not choose("一起准备晚饭"): return
	check(sim.people.all(func(a): return a.tasks.size() == 1), "五只各有一项任务")
	key(KEY_3)
	check(sim.selected == 2, "切换到 Bibi")
	if not arrive(): return
	check(sim.days.warm(sim) == "胡萝卜浓汤", "汤上桌")
	key(KEY_J)
	if not choose("回家吃饭") or not arrive(true): return
	check(sim.days.shared == "胡萝卜浓汤" and sim.days.visits == 1, "首次分享")
	for i in 190: sim.update(.1, Vector2.ZERO, true)
	app._update_view()
	app.ui.render()
	check(sim.days.night.ending and app.ui.prompt.visible, "拥抱提示")
	key(KEY_F)
	check(sim.days.night.closer, "回应")
	# 给第二次拥抱留出走近的时间，让照片记录选择后的画面。
	for i in 44: app._process(.08)
	for i in 6: await RenderingServer.frame_post_draw
	key(KEY_P)
	# 同一帧就保存，不能等照片已经进手帐才按键。
	key(KEY_S, true)
	for i in 8:
		await process_frame
		if not app.snapping: break
	check(sim.days.photos.size() == 1 and app.ui.visible, "拍照并恢复界面")
	check(FileAccess.file_exists(SLOT), "保存")

func resume() -> void:
	key(KEY_M)
	if not choose("继续上次"): return
	check(sim.days.night.ending and sim.days.night.closer and sim.selected == 2, "恢复拥抱选择和角色")
	if not check(sim.days.photos.size() == 1, "相册记录"): return
	var label: String = sim.days.photos[0].label
	check("Bibi" in label and not label.begins_with("★") and sim.days.stamps == 0, "自由拍照不误发主题星章")
	var photo := Image.load_from_file(app.photo_path(sim.days.photos[0].id))
	check(photo != null and not photo.is_empty(), "重新打开照片")
	for i in 100: sim.update(.1, Vector2.ZERO, true)
	check(sim.story == 0 and sim.days.visits == 1 and sim.dirty_dishes == 1, "读档后只分一次汤")
	sim.minutes = 1439.95
	sim.update(.1, Vector2.ZERO, true)
	check(sim.date == 25 and sim.story_seen and sim.story == 0, "错过零点")
	var bag = sim.bag.dump()
	app.ui.show_page("时光")
	if not choose("平安夜  ·  一起回家") or not arrive(true): return
	check(sim.story > 0 and sim.days.shared == "" and sim.days.visits == 2, "空手重聚")
	key(KEY_ESCAPE)
	check(sim.story == 0 and sim.dirty_dishes == 1 and sim.bag.dump() == bag, "跳过不重复结算")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() != 1 or args[0] not in ["start", "resume"]:
		quit(2)
		return
	app = load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save = SLOT
	app.ui.motion_off = true
	sim = app.sim
	if args[0] == "start": await start()
	else: resume()
	print("First night ", args[0], " ", checks, " checks, ", failures, " failures")
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
