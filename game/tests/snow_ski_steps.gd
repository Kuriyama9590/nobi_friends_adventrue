extends "res://tests/family_touch_driver.gd"
## 电视实按。继承隔离目录与 Dummy 检查。图形模式只交给隔离启动器。
const Ski = preload("res://snow_street/sofa_ski.gd")
const JUMP := Vector2(812., 410.)
const DT := 1. / 30.
var ski: Ski
var stills := 0
var frames := 0
var clip := false


func contact(at: Vector2, down: bool, finger := 6, cancel := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = ski.margin + at * ski.scale_ui
	e.pressed = down
	if cancel:e.canceled = true
	root.push_input(e, true)


func key(rect: Rect2) -> void:
	var at := rect.get_center()
	check(root.get_visible_rect().has_point(ski.margin + at * ski.scale_ui), "电视操作在屏内", at)
	contact(at, true)
	contact(at, false)


func open_tv(hero: int) -> bool:
	if touch:
		if not await click_control(ui.touch.first, "电视机"):return false
	else:
		game.interact()
	if not check(ui.page == "电视机" and not ski.visible, "先选节目"):return false
	if ui.page_motion and ui.page_motion.is_running():await ui.page_motion.finished
	if not await tap_prefix("滑雪"):return false
	# 退场期间菜单会拦截新触点，等实际退场信号，避免高帧率下误吞第一按。
	if ui.drawer.guard.closing and ui.page_motion:await ui.page_motion.finished
	if not check(not ui.drawer.guard.closing, "电视菜单已让出触点"):return false
	if not check(ski.stage == "choose" and ski.visible and ski.preview == null, "选角无演员残留"):return false
	key(Ski.CARDS[hero])
	key(Ski.GO)
	if not check(ski.stage == "running" and ski.hero == hero and ski.preview != null, "原触点开赛",
			[ski.stage, ski.hero, ski.scale_ui, ski.margin, game.is_processing_input()]):return false
	ski.hud_hidden = true
	game.story_log.entry.hide()
	ski.board.queue_redraw()
	return check(ski.preview.actor != game.art.models[hero] and ski.preview.own_world_3d
			and ski.preview.actor.get_script() == game.art.models[hero].get_script(), "同款独立演员")


func sample(label := "") -> void:
	if label == "" and not clip:return
	check(ski.hud_hidden and ski.visible and not ui.visible and not game.story_log.entry.visible
			and AudioServer.is_bus_mute(0), "取样关字静音")
	if label != "":
		stills += 1
		print("SAMPLE ", label, " ", ski.preview.phase, " m=", ski.run.distance, " h=", ski.run.height,
				" spin=", ski.run._spin, " hit=", ski.run.hit, " snow=", ski.preview.powder.visible,
				" head=", ski.preview.actor.parts.head.position, " hand=", ski.preview.actor.parts.left_hand.position,
				" foot=", ski.preview.actor.parts.right_foot.position)
	if not rendered:return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if label != "":check(image.save_png(output.path_join("sample-" + label + ".png")) == OK, "存原帧")
	if clip:
		frames += 1
		check(image.save_png(output.path_join("step-%04d.png" % frames)) == OK, "存连续帧")


func joints() -> Array:
	var parts: Dictionary = ski.preview.actor.parts
	return [parts.head.transform, parts.body.transform, parts.left_hand.transform, parts.right_hand.transform,
			parts.left_foot.transform, parts.right_foot.transform]


func different(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i].origin.distance_to(b[i].origin) < 2.:return false
	return true


func jump() -> void:
	var p := ski.preview
	var start := joints()
	check(p.phase == "glide" and not p.powder.visible and p.board_at.is_equal_approx(p.CONTACT), "贴坡起滑")
	await sample()
	contact(JUMP, true)
	var launch: Array
	var airborne: Array
	for tick in range(1, 46):
		game._process(DT)
		var label := ""
		match tick:
			2:
				launch = joints()
				check(p.phase == "push" and p.powder.visible and ski.run.height > 0.
						and different(launch, start), "双脚蹬开，手身展开，雪面发力")
				label = "A-1"
			12:
				airborne = joints()
				check(p.phase == "flip" and absf(ski.run._spin - PI) < .01 and ski.run.height > 2.
						and ski.run.flips == 0 and not p.powder.visible and p.board_at.y < p.center.y
						and different(launch, airborne), "绕腰倒置并收身，空中不结算")
				label = "A-2"
			18:contact(JUMP, false)
			29:check(p.phase == "air" and ski.run.height > 0. and ski.run.flips == 0, "松手续转后展开")
			33:
				var landing := joints()
				check(ski.run.height == 0. and ski.run.flips == 1 and p.phase == "press"
						and p.board_at.is_equal_approx(p.CONTACT) and p.powder.visible, "板底压雪才结算")
				check(different(airborne, landing) and landing[0].origin.y < start[0].origin.y - 8.,
						"落地双脚分开，头低于起滑")
				label = "A-3"
			45:
				check(p.phase == "glide" and not p.powder.visible and joints() == start, "余雪落尽回起滑姿态")
				label = "A-4"
		await sample(label)


func stumble() -> void:
	var p := ski.preview
	for step in 360:
		if ski.run.distance >= 73.:break
		game._process(DT)
	var start := joints()
	check(ski.run.hit == 0. and p.phase == "glide", "首块岩石前")
	await sample("B-1")
	for step in 30:
		if ski.run.hit > 0.:break
		game._process(DT)
		await sample()
	var stopped := ski.run.distance
	check(absf(stopped - 78.) < .6 and ski.run.hit > .4 and p.phase == "fall", "撞首石")
	contact(JUMP, true)
	contact(JUMP, false)
	var fallen: Array
	for tick in range(1, 39):
		game._process(DT)
		var label := ""
		match tick:
			1:
				check(ski.run.distance == stopped and ski.run.height == 0. and p.powder.visible, "硬直误按不起跳")
				label = "B-2"
			5:
				fallen = joints()
				check(p.phase == "fall" and different(fallen, start) and p.board_at.is_equal_approx(p.CONTACT)
						and fallen[2].origin.y < fallen[3].origin.y - 20., "坐倒撑手，板仍贴坡")
				check(fallen[4].origin.y == start[4].origin.y and fallen[5].origin.y == start[5].origin.y
						and fallen[0].origin.x < start[0].origin.x - 25., "脚留在板上，头向后倒")
				label = "B-3"
			10:
				check(p.phase == "recover" and ski.run.distance == stopped and joints() != fallen, "先收手再恢复移动")
			38:
				check(p.phase == "glide" and not p.powder.visible and ski.run.distance > stopped + .5
						and ski.run.hit == 0. and joints() == start, "同一块石头后重新滑出")
				label = "B-4"
		await sample(label)


func finish() -> void:
	var n := 0
	var clean := true
	for tick in 2000:
		if ski.stage != "running":break
		if n < ski.run.obstacles.size() and ski.run.obstacles[n].x - ski.run.distance <= 5.:
			contact(JUMP, true)
			contact(JUMP, false)
			n += 1
		game._process(DT)
		clean = clean and ski.run.hit == 0.
	check(clean and n == 24 and ski.run.flips == 0, "逐个短跳越过 24 障碍，无误计空翻")
	check(ski.stage == "won" and ski.run.distance == 900. and ski.preview.phase == "won"
			and ski.run.height == 0., "实跑冲线")
	var pose := joints()
	print("FINISH paws=", pose[2].origin, " ", pose[3].origin)
	game._process(.09)
	check(ski.run.distance == 900. and joints() == pose, "冲线冻结")
	print("FINISH ", ski.stage, " m=", ski.run.distance, " jumps=", n, " flips=", ski.run.flips)


func exercise() -> bool:
	var here := locations_snapshot()
	var mask: int = game.camera.cull_mask
	var pages: Dictionary = sim.days.diary.pages.duplicate(true)
	var bag: Dictionary = sim.bag.dump().duplicate(true)
	if not await open_tv(0):return false
	await jump()
	await stumble()
	for tick in 1500:
		if ski.stage != "running":break
		game._process(DT)
	check(ski.stage == "lost" and ski.preview.phase == "lost" and ski.run.distance < 900., "继续不操作被追上")
	key(Ski.GO)
	var start := joints()
	check(ski.preview.phase == "glide" and not ski.preview.powder.visible and ski.run.distance == 0.
			and ski.run.flips == 0, "重赛清空翻与雪粉")
	finish()
	check(joints()[2].origin.y > start[2].origin.y + 25. and joints()[3].origin.y > start[3].origin.y + 25.,
			"冲线两爪举起")
	var old: WeakRef = weakref(ski.preview)
	key(Ski.HOME)
	await settle(3)
	check(not ski.visible and ui.visible and old.get_ref() == null and not ski.hud_hidden
			and game.camera.cull_mask == mask and locations_snapshot() == here, "归还镜头和位置，释放样片")
	ui.motion_off = true
	if not await open_tv(1):return false
	contact(JUMP, true)
	game._process(.08)
	contact(JUMP, true, 8)
	contact(JUMP, false, 8)
	check(ski.finger == 6 and not ski.preview.powder.visible, "第二指松开不抢按，减动无飞雪")
	contact(JUMP, false, 6, true)
	game._process(.06)
	check(ski.finger == -1 and ski.run._spin < .01 and ski.run.height > 0., "取消短按回正")
	var saved := joints()
	var d := ski.run.distance
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game._process(.09)
	check(ski.stage == "pause" and d == ski.run.distance and saved == joints(), "失焦冻结已摆姿态")
	key(Ski.GO)
	for i in 39:game._process(DT)
	check(ski.stage == "running" and ski.run.flips == 0 and ski.preview.phase == "glide", "继续后不补空翻")
	key(Ski.PAUSE)
	key(Ski.HOME)
	return check(not ski.visible and ui.visible and mask == game.camera.cull_mask and locations_snapshot() == here
			and sim.bag.dump() == bag and sim.days.diary.pages == pages, "中退不动客厅、背包、日记")


func run() -> void:
	clip = rendered and "--review" in OS.get_cmdline_user_args()
	game = Life.instantiate()
	if not check(change_scene_to_node(game) == OK, "生活场景"):
		quit(2)
		return
	await settle(4)
	game.set_process(false)
	if not rendered:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1280, 800)
	game.tick(0.)
	AudioServer.set_bus_mute(0, true)
	game.music.enabled = false
	game.chatter.enabled = false
	game.eve.audio = false
	sim = game.sim
	ui = game.ui
	ski = game.skiing
	ui.motion_off = false
	sim.days.tale.key = "end"
	game.tale.complete()
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = 1
		sim.people[i].p = Vector2(2.61 + i * .48, 11.4)
	sim.select(0)
	await stage_view()
	print("TV ", game.near_name, " screen=", root.get_visible_rect(), " touch=", touch)
	check(await exercise(), "电视滑雪全程")
	check(stills == 8 and (not clip or frames >= 68), "两组四帧齐全")
	await end_home()
	print("SKI_STEPS ", checks, " checks, ", failed, " failures, ", stills, " samples, ", frames, " frames")
	quit(int(failed != 0))
