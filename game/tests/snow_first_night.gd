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

func shown(node: Control) -> Rect2:
	return node.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, node.size)

func shots(pixels: Vector2) -> Array:
	# 缩略图与大图都是 TextureRect，且指向本次实拍的原图纹理；大图在 app 下的独立画布里，整树查可见控件。
	return app.find_children("*", "TextureRect", true, false).filter(func(n):
		return n.is_visible_in_tree() and not n.is_queued_for_deletion() and n.texture != null and n.texture.get_size() == pixels)

func poke(node: Control) -> void:
	# 排版完成后再取点击位置；按下与抬起是不同对象，都走 viewport.push_input。
	app.ui.render()
	await RenderingServer.frame_post_draw
	# push_input 默认接收窗口坐标，先套上画布缩放和宽屏留边。
	var at: Vector2 = root.get_final_transform() * shown(node).get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	press.global_position = at
	root.push_input(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = at
	release.global_position = at
	root.push_input(release)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

func tap_key(code: Key) -> void:
	var tap := InputEventKey.new()
	tap.keycode = code
	tap.pressed = true
	root.push_input(tap)
	tap.pressed = false
	root.push_input(tap)
	await RenderingServer.frame_post_draw

func album_check(pic: Image) -> void:
	# 相册回归：走 UI 打开相册，真实鼠标点缩略图看大图，Esc 只返回相册。
	if pic == null or pic.is_empty(): return
	key(KEY_J)
	if not choose("相册"): return
	await RenderingServer.frame_post_draw
	check(app.ui.page == "手帐" and app.ui.section_name == "留影", "打开相册页")
	var pixels := Vector2(pic.get_width(), pic.get_height())
	var grid: Array = shots(pixels)
	if not check(grid.size() >= 1, "相册出现首晚照片"): return
	var thumb: Control = grid[0]
	for n in grid:
		if shown(n).get_area() < shown(thumb).get_area(): thumb = n
	var small: float = shown(thumb).get_area()
	await poke(thumb)
	var big: Array = shots(pixels).filter(func(n): return shown(n).get_area() > small * 2.25)
	if not check(big.size() == 1, "点缩略图出现一张大图"): return
	var view: Rect2 = shown(big[0])
	check(app.ui.page == "手帐" and app.ui.section_name == "留影", "大图停在相册页")
	check(view.has_area() and root.get_visible_rect().encloses(view) and big[0].modulate.a > 0., "大图完整落在可视窗内")
	await tap_key(KEY_ESCAPE)
	check(app.ui.page == "手帐" and app.ui.section_name == "留影", "Esc 只返回相册")
	check(shots(pixels).filter(func(n): return shown(n).get_area() > small * 2.25).is_empty(), "Esc 收起大图")

## 存读结果和团聚字幕须同屏。只有 sim.message 正确仍可能被倒数或菜单盖住。
func check_story_notice(text: String) -> void:
	app.ui.render()
	await RenderingServer.frame_post_draw
	var caption: Label = app.ui.current
	check(caption.is_visible_in_tree() and "P 留影" in caption.text and "Esc 离开" in caption.text, "保留团聚操作提示")
	var visible := 0
	for node in app.ui.find_children("*", "Label", true, false):
		if not node.is_visible_in_tree() or node.is_queued_for_deletion() or not text in node.text:
			continue
		var rect: Rect2 = node.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, node.size)
		if rect.has_area() and root.get_visible_rect().encloses(rect) and node.modulate.a > 0.0:
			visible += 1
			check(not rect.intersects(caption.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, caption.size)), "反馈不遮住团聚字幕")
	check(visible == 1, "屏幕内恰有一条" + text)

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
	check("00:00" in app.ui.compact.text and "00:00" in app.ui.current.text, "剧情与菜单同一时刻")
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
	await check_story_notice("进度已保存到本机")

func resume() -> void:
	key(KEY_M)
	if not choose("继续上次"): return
	check(sim.days.night.ending and sim.days.night.closer and sim.selected == 2, "恢复拥抱选择和角色")
	await check_story_notice("已继续上次的生活进度")
	if not check(sim.days.photos.size() == 1, "相册记录"): return
	var label: String = sim.days.photos[0].label
	check("00:00" in label and "围炉" in label, "合影沿用镜头中的零点")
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
	await album_check(photo)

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
	else: await resume()
	print("First night ", args[0], " ", checks, " checks, ", failures, " failures")
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
