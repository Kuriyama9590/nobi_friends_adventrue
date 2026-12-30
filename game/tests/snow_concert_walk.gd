extends "res://tests/family_touch_driver.gd"
## N17。新家庭从街上步行回家。演奏只按屏幕，不调用选人、开场、命中或结算接口。
const SLOT := "user://concert-walk.cfg"
const PLAY := "开演 · 40 秒"
const LEADS := [1, 2]
const MASK := 7 # Nobi、Bobo、Bibi
# --concert-clip 只在正式场插入两段等间距取景。秒数从整帧换算，不累加近似小数。
const CLIP_FPS := 20
const CLIP_START := [84, 260] # 4.20、13.00 秒
const CLIP_LENGTH := 48
var clipping := false
var samples := 0
var clip_frames := 0
var clip_steps := 0
var clip_last := 0.
var clip_area := Rect2()
var clip_region := Rect2i()
var menu
var concert
var arcade: Dictionary
var keys := 0
var cues := 0
var seats: Array[float] = []
var frames := 0
var prints := 0
var spoon_id := 0
var pot_id := 0
var first_pot := Vector2.ZERO
var raised := Vector2.ZERO


func _drawer(entry: String) -> bool:
	if not await click_control(ui.compact, "菜单"): return false
	if not check(ui.expanded and ui.drawer.drawer.visible, "点开抽屉"): return false
	var b: Button = ui.drawer.life_card if entry == "生活" else locate(entry)
	if not await click_control(b, entry): return false
	taps += 2
	return check(ui.page == entry and not ui.expanded, "抽屉进入" + entry, ui.page)


func _open() -> bool:
	if not await _drawer("生活"): return false
	if not await tap_exact("小家的日常") or not await tap_exact("小家音乐会"): return false
	if not check(ui.page == "小家音乐会" and not menu.active() and not concert.running, "从在家页入场"): return false
	for who in LEADS:
		if not check(find_exact(PLAY) == null, "不足两位不能开演"): return false
		if not await tap_exact(sim.HEROES[who]): return false
	return check(find_exact(PLAY) != null and find_exact("先排练") != null, "两位都选好")


func _home() -> bool:
	if not rendered:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.size = Vector2i(1440, 648) if "--compact" in OS.get_cmdline_user_args() else Vector2i(960, 720)
	game = Life.instantiate()
	if not check(change_scene_to_node(game) == OK, "正式生活场景"): return false
	await settle(4)
	game.set_process(false)
	game.tick(0.)
	game.eve.audio = false
	game.music.enabled = false
	game.chatter.enabled = false
	sim = game.sim
	ui = game.ui
	ui.motion_off = true
	menu = ui.concert_menu
	# 独立日常夹具。沿用生活入口生成的队伍和坐标，保留非零奖券哨兵。
	sim.days.tale.key = "daily"
	sim.days.purse.unlock()
	sim.arcade = {"tickets": 17, "delay": 0}
	arcade = sim.arcade.duplicate(true)
	concert = sim.days.games.concert
	await stage_view()
	print("SCREEN ", root.size, " viewport=", root.get_visible_rect(), " rendered=", rendered)
	if not check(touch and ui.phone and sim.selected == 0 and sim.actor().zone == 0
			and sim.days.photos.is_empty() and concert.program.is_empty(), "空白日常档，街上起步"): return false
	if not await _open() or not await tap_exact(PLAY): return false
	if not check(not menu.active() and not concert.running and concert.program.is_empty()
			and find_exact(PLAY) != null, "户外不能开演"): return false
	if not await tap_exact("离开") or not await _drawer("出发") or not await tap_exact("客厅"): return false
	if not check(ui.page == "" and sim.people.all(func(a): return not a.tasks.is_empty()), "五只实收回家行程"): return false
	var steps := [0, 0, 0, 0, 0]
	for n in 600:
		game.tick(.07)
		sim.update(.07, Vector2.ZERO, true)
		for i in 5:
			if sim.people[i].moving: steps[i] += 1
		if sim.people.all(func(a): return a.tasks.is_empty() and not a.moving): break
	await stage_view()
	print("WALK 客厅 steps=", steps, " end=", locations_snapshot(), " mask=", game.photo_subjects())
	if not check(steps.min() > 0 and game.near_name == "客厅" and sim.people.all(
			func(a): return a.zone == 1 and a.tasks.is_empty() and not a.moving), "五只各自走回客厅", game.near_name): return false
	# 只通过场景空白处横拖镜头找三位，不能移动人物凑入镜。
	var before := locations_snapshot()
	for n in 8:
		if (game.photo_subjects() & MASK) == MASK: break
		var p := root.get_visible_rect().size * Vector2(.68, .36)
		send_pointer(p, true, 5)
		await settle(1)
		for j in 6:
			var drag := InputEventScreenDrag.new()
			drag.index = 5
			drag.relative = Vector2(-23.8, 0.)
			p += drag.relative
			drag.position = p
			root.push_input(drag, true)
		send_pointer(p, false, 5)
		await stage_view()
		print("CAMERA ", game.yaw, " mask=", game.photo_subjects())
	return check(before == locations_snapshot() and (game.photo_subjects() & MASK) == MASK, "跟拍和两位领奏都在画内")


func _start(practice: bool) -> bool:
	if not await tap_exact("先排练" if practice else PLAY): return false
	if not check(menu.active() and concert.practice == practice and concert.leads == LEADS
			and concert.player == 0 and not concert.paused, "按选择顺序开场", sim.message): return false
	# 实际帧先推进，随后固定步长驱动原 Sheet，避免机器帧率和截图阻塞改变落点。
	if menu._sheet.is_processing():
		if not check(concert.clock > 0. and concert.clock < 4.8, "正式时钟起跑", concert.clock): return false
		menu._sheet.set_process(false)
	return check(menu._track.stream == null and not menu._strike.playing, "无声曲目计时")


func _responses_ok() -> bool:
	# 以玩家上次实际命中为准。不能跟着飞行中的领奏音符、自动落勺或报拍鼓亮起。
	var age: float = concert.clock - concert.applause
	var responding: bool = not concert.paused and concert.applause >= 0. and age >= 0. and age < .38
	var band := visible_rect(menu._band)
	for i in 2:
		var smile: Control = menu._cheers[i]
		var note = smile.get_node_or_null("EchoNote")
		var face: Control = menu._faces[i + 2]
		if note == null or note.kind != "音乐" or note.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				or smile.is_visible_in_tree() != responding or note.is_visible_in_tree() != responding \
				or (face.modulate == Color.WHITE) != responding or (face.scale.x > 1.) != responding:
			return false
		if not responding: continue
		var music := canvas_rect(note)
		var blue := canvas_rect(smile)
		var center := point_of(face)
		if not band.encloses(music) or not band.encloses(blue) or music.end.y >= blue.position.y \
				or music.size.x <= blue.size.x or music.position.x <= center.x or music.get_center().y >= center.y:
			return false
		for symbol: Control in menu._notes:
			if symbol.visible and music.intersects(canvas_rect(symbol)): return false
		for portrait: Control in menu._faces:
			var inner := Rect2(portrait.size * .22, portrait.size * .56)
			if music.intersects(portrait.get_global_transform_with_canvas() * inner): return false
		# 普通档两人同时朝领奏倾身，音符随人落回。减动档只原位亮起。
		var height := (center.y - band.position.y) / band.size.y
		var note_height := (music.get_center().y - band.position.y) / band.size.y
		if menu._reduced:
			if not is_equal_approx(height, .66): return false
		elif age < .08:
			if height >= .5 or note_height >= .25 or face.rotation_degrees >= -10.: return false
		elif age > .34 and (height <= .62 or note_height <= .29): return false
	return true


func _advance_to(seconds: float) -> bool:
	for i in 1250:
		# 不能用近似相等提前离开，末帧即使只差浮点尾数也尚未触发自然收尾。
		if not menu.active() or concert.paused or concert.clock >= seconds: break
		menu._sheet._process(minf(1. / 30., seconds - concert.clock))
		if menu.active() and not _responses_ok(): return false
	return concert.clock == seconds


func _until(seconds: float) -> bool:
	return check(_advance_to(seconds), "曲目走到 %s，沿途观众只应命中拍" % seconds, concert.clock)


func _hit(index: int, fingers := 1) -> bool:
	# 以十分之一秒计数后再换算，暂停后重复定位 8.4 秒时仍是同一时刻。
	if not _until((48 + index * 12) / 10.): return false
	var pad: Button = menu._pad
	var p := point_of(pad)
	if not check(visible_rect(pad).has_point(p) and not pad.disabled and concert.cursor == index, "可跟拍 %d" % index): return false
	for i in fingers: send_pointer(p + Vector2(24 * i, 0), true, i)
	for i in fingers: send_pointer(p + Vector2(24 * i, 0), false, i)
	taps += fingers
	await settle(1)
	return check(concert.cursor == index + 1 and is_equal_approx(concert.clock, concert.applause)
			and menu._faces[2].modulate == Color.WHITE and menu._faces[3].modulate == Color.WHITE and _responses_ok(),
			"每拍只中一次，两位观众回应 %d" % index, [concert.hits, concert.missed, concert.reply])


func _area() -> Rect2:
	# 按实际控件取景，姓名、轮次与跟拍键都在画外。
	return canvas_rect(menu._band).merge(canvas_rect(menu._meter))


func _bowl() -> Vector2:
	return menu._spoon.get_global_transform_with_canvas() * menu._spoon.pivot_offset


func _grip() -> Vector2:
	# kitchen_mat._ladle 的勺柄末端。经旋转、缩放和面板平移后再查归属。
	return menu._spoon.get_global_transform_with_canvas() * (menu._spoon.pivot_offset + Vector2(49., -24.))


func _utensils(lead: int) -> bool:
	var spoon: Control = menu._spoon
	var pot: Control = menu._pot
	var band := visible_rect(menu._band)
	var face: Control = menu._faces[lead]
	var grip := _grip()
	var center := point_of(pot)
	var hand := face.get_global_transform_with_canvas().affine_inverse() * grip / face.size
	if not check(pot.is_visible_in_tree() and spoon.is_visible_in_tree() and menu._pot.kind == "家庭厨房"
			and spoon.has_method("_ladle") and band.encloses(canvas_rect(pot)) and band.encloses(canvas_rect(spoon))
			and band.has_point(grip) and band.has_point(_bowl()), "实物与握柄在舞台内", [band, canvas_rect(spoon), canvas_rect(pot)]): return false
	if not check(absf(center.x - _bowl().x) < 1. and seats[0] < center.x and center.x < seats[1]
			and (center.x < (seats[0] + seats[1]) * .5) == (lead == 0)
			and (grip.x < center.x) == (lead == 0) and absf(hand.x - .5) > .32
			and absf(hand.x - .5) < .65 and absf(hand.y - .5) < .3,
			"勺尾在领奏者手边，勺头对着锅盖", [hand, grip, _bowl(), center, seats]): return false
	for i in 4:
		var portrait: Control = menu._faces[i]
		var inverse := portrait.get_global_transform_with_canvas().affine_inverse()
		for item: Control in [pot, spoon] + menu._notes + menu._cheers:
			if not item.visible: continue
			# 在头像自身坐标中检查。只允许握柄靠近侧边，不能扫过五官。
			var local: Transform2D = inverse * item.get_global_transform_with_canvas()
			var polygon := PackedVector2Array([Vector2.ZERO, Vector2(item.size.x, 0), item.size, Vector2(0, item.size.y)])
			var inner := Rect2(portrait.size * .22, portrait.size * .56)
			var face_poly := PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y),
					inner.end, Vector2(inner.position.x, inner.end.y)])
			if not check(Geometry2D.intersect_polygons(face_poly, local * polygon).is_empty(),
					"图标不压脸", [i, item, canvas_rect(item)]): return false
	return true


func _framing_ok(index: int, lead: int, clap: bool) -> bool:
	var faces: Array = menu._faces
	var meter: ProgressBar = menu._meter
	var area := _area()
	if not check(visible_rect(menu._sheet).encloses(area) and not meter.show_percentage
			and not menu._track.playing and not menu._strike.playing, "无声且取景完整", area): return false
	if not check(not area.intersects(canvas_rect(menu._pad)) and visible_rect(menu._pad).encloses(canvas_rect(menu._pad))
			and not area.intersects(canvas_rect(menu._turn)), "演奏独立取景，拍区完整可点", area): return false
	if not check(meter.get_theme_stylebox("fill") is StyleBoxEmpty and meter.get_theme_stylebox("background") is StyleBoxLine
			and meter.mouse_filter == Control.MOUSE_FILTER_IGNORE and menu._pad.mouse_filter == Control.MOUSE_FILTER_STOP
			and menu._pad.size.y >= 100 and not menu._pad.disabled, "鼓报拍，无填充输赢条，原拍区可按"): return false
	for label: Label in menu._sheet.find_children("*", "Label", true, false):
		if not check(not label.is_visible_in_tree() or not area.intersects(canvas_rect(label)), "四帧区域无字", label): return false
	for i in 4:
		var badge: AtlasTexture = faces[i].texture
		if not check(badge != null and badge.atlas != null and badge.region == Rect2((i + 1) * 192, 0, 192, 192)
				and menu._names[i].text == sim.HEROES[i + 1] and not area.intersects(canvas_rect(menu._names[i]))
				and (faces[i].modulate == Color.WHITE) == (i == lead or (clap and i >= 2)), "台上角色和回应 %d/%d" % [index, i]): return false
		var x := point_of(faces[i]).x
		if seats.size() == i: seats.append(x)
		if not check(is_equal_approx(x, seats[i]) and faces[i].modulate.a == 1. and area.encloses(canvas_rect(faces[i])),
				"头像不换座、不隐退 %d/%d" % [index, i], [x, seats[i], canvas_rect(faces[i]), area]): return false
		if i >= 2 and not check(menu._cheers[i - 2].is_visible_in_tree() == clap
				and menu._cheers[i - 2].kind == "说话" and (faces[i].scale.x > 1.) == clap
				and _responses_ok(), "笑脸、同谱音符与观众同时回应"): return false
	for item: Control in menu._band.get_children() + [menu._drum]:
		if not check(item.mouse_filter == Control.MOUSE_FILTER_IGNORE and not item is BaseButton
				and (not item.visible or area.encloses(canvas_rect(item))), "演奏提示完整且不抢触点", [item, canvas_rect(item), area]): return false
	return true


func _stage_ok(index: int, lead: int, clap: bool) -> bool:
	return _framing_ok(index, lead, clap) and _utensils(lead)


func _cue(index: int, lead: int, clap: bool) -> bool:
	# 保留原前奏、第三次命中前、换手前后四处拍条和台上状态检查。
	var meter: ProgressBar = menu._meter
	if not check(index == cues + 1 and (meter.value > .9 if index in [2, 3] else meter.value < .1),
			"依次起拍、领奏、换手、观众跟拍，拍条变化", meter.value): return false
	if not _stage_ok(index, lead, clap): return false
	cues += 1
	return true


func _phrase_ok(index: int, lead: int, clap: bool) -> bool:
	var area := _area()
	if not _stage_ok(index, lead, clap): return false
	if not check(menu._drum.kind == "鼓" and menu._drum.is_visible_in_tree()
			and (point_of(menu._drum).x > area.get_center().x) == (index in [1, 3])
			and (concert.clock == concert.applause) == clap, "跟拍前后鼓位与命中时机", index): return false
	var notes: Array = menu._notes
	for i in 3:
		if not check(notes[i].kind == "音乐" and notes[i].is_visible_in_tree() == (i == lead or i == 2 or index == 3),
				"领奏音符与交接尾音 %d/%d" % [index, i]): return false
	if index == 3:
		if not check(seats[0] < point_of(notes[0]).x and point_of(notes[0]).x < point_of(notes[2]).x
				and point_of(notes[2]).x < point_of(notes[1]).x and point_of(notes[1]).x < seats[1]
				and notes[0].scale.x < notes[1].scale.x, "尾音从第一位递向第二位"): return false
	elif not check(seats[lead] < point_of(notes[lead]).x and point_of(notes[lead]).x < point_of(notes[2]).x
			and point_of(notes[2]).x < seats[lead + 1] and menu._faces[lead].scale.x > menu._faces[1 - lead].scale.x,
			"音符在领奏者身边，另一位留座听"): return false
	return true


func _ink(image: Image, scale: Vector2, item: Control, color: Color) -> bool:
	# 实拍时另查笔触。空节点、透明贴图或被遮住的道具不能靠控件矩形过关。
	var rect := canvas_rect(item)
	var origin := (rect.position * scale).ceil()
	var end := (rect.end * scale).floor()
	var found := 0
	for y in range(int(origin.y), int(end.y)):
		for x in range(int(origin.x), int(end.x)):
			var pixel := image.get_pixel(x, y)
			if absf(pixel.r - color.r) + absf(pixel.g - color.g) + absf(pixel.b - color.b) < .13:
				found += 1
				if found >= 6: return true
	return false


func _blind(index: int, lead: int, clap: bool) -> bool:
	if not _phrase_ok(index, lead, clap): return false
	var area := _area()
	var pot := point_of(menu._pot)
	var head := _bowl()
	if not check(index == keys + 1 and lead == int(index >= 3) and clap == (index == 4),
			"起拍、领奏、换手、观众回应依次取景"): return false
	if index == 1:
		if not clipping:
			spoon_id = menu._spoon.get_instance_id()
			pot_id = menu._pot.get_instance_id()
		first_pot = pot
		raised = head
	if not check(spoon_id == menu._spoon.get_instance_id() and pot_id == menu._pot.get_instance_id()
			and (pot.x - first_pot.x > canvas_rect(menu._pot).size.x * .5) == (index >= 3)
			and canvas_rect(menu._pot).has_point(head) == (index in [2, 4]), "同一把勺、同一口锅，举起和落盖分明", [head, pot]): return false
	if index == 2 and not check(head.y - raised.y > canvas_rect(menu._pot).size.y * .35
			and menu._faces[0].rotation_degrees > 5., "第一位俯身敲下，不借观众代演"): return false
	if index == 3 and not check(menu._faces[0].rotation_degrees > 0. and menu._faces[1].rotation_degrees < 0.,
			"交接时两位相向倾身"): return false
	print("KEY ", index, " clock=", concert.clock, " meter=", menu._meter.value, " hits=", concert.hits,
			" area=", area, " pad=", canvas_rect(menu._pad), " grip=", _grip(), " head=", head, " pot=", pot)
	if clipping and not check(area == clip_area, "四帧和连拍同一舞台"): return false
	if rendered:
		if not await _save_stage("concert-%d.png" % index, area, clap): return false
		frames += 1
	keys += 1
	return true


func _save_stage(name: String, area: Rect2, clap: bool) -> bool:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var origin := (area.position * scale).floor()
	var region := Rect2i(origin, (area.end * scale).ceil() - origin)
	if not check(region.has_area() and Rect2i(Vector2i.ZERO, image.get_size()).encloses(region), "实拍边缘完整"): return false
	if clipping:
		if not clip_region.has_area(): clip_region = region
		if not check(region == clip_region, "四帧与连拍逐像素同框", region): return false
	if not check(_ink(image, scale, menu._spoon, Color("bb722f")) and _ink(image, scale, menu._pot, Color("ff9280"))
			and _ink(image, scale, menu._drum, Color("d95e50")), "实拍可见木勺、锅和节拍鼓"): return false
	if clap:
		for cheer: Control in menu._cheers:
			var note: Control = cheer.get_node("EchoNote")
			if not check(_ink(image, scale, cheer, Color("a6d4ec")) and _ink(image, scale, note, Color("ff9280"))
					and _ink(image, scale, note, Color("ffd16b")), "实拍有观众蓝笑脸和双色音符"): return false
	var path := output.path_join(name)
	return check(image.get_region(region).save_png(path) == OK, "保存盲审帧", path)


func _clip_sample(tick: int) -> bool:
	var t := tick / float(CLIP_FPS)
	if not _until(t): return false
	if samples == 0:
		clip_area = _area()
		spoon_id = menu._spoon.get_instance_id()
		pot_id = menu._pot.get_instance_id()
	if samples % CLIP_LENGTH != 0:
		if not check(absf(concert.clock - clip_last - 1. / CLIP_FPS) < .000001,
				"段内实走 50 ms", [samples, clip_last, concert.clock]): return false
		clip_steps += 1
	clip_last = concert.clock
	var clap := (t >= 4.8 and t < 5.18) or (t >= 13.2 and t < 13.58) or (t >= 14.4 and t < 14.78)
	if not _framing_ok(samples, int(t >= 13.85), clap): return false
	if not check(_area() == clip_area and not menu._reduced and AudioServer.is_bus_mute(0)
			and menu._spoon.is_visible_in_tree() and menu._pot.is_visible_in_tree() and menu._drum.is_visible_in_tree()
			and clip_area.has_point(_grip()) and clip_area.has_point(_bowl()), "静音连续取景", t): return false
	if not check(menu._spoon.get_instance_id() == spoon_id and menu._pot.get_instance_id() == pot_id
			and absf(_bowl().x - point_of(menu._pot).x) < 1., "同一把勺始终正对锅盖", t): return false
	# 首段两短一长，再漏过 6 秒的正拍。换手段看柄过中线、第二位接下第一拍再抬起。
	var down := canvas_rect(menu._pot).has_point(_bowl())
	if t in [4.75, 4.9]:
		var travel := (_bowl().y - raised.y) / canvas_rect(menu._pot).size.y
		if not check(travel > .05 and travel < .4, "首拍下落、回弹都经过中间姿态", [t, travel]): return false
	if t in [4.7, 5., 5.3, 5.9, 14.65] and not check(not down, "拍间抬勺", t): return false
	if t in [4.8, 5.1, 5.4, 6., 14.4, 15., 15.3] and not check(down, "谱面落勺", t): return false
	if t in [14.1, 14.15] and not check((_grip().x < (seats[0] + seats[1]) * .5) == (t == 14.1),
			"换手连续过中线", [t, _grip()]): return false
	if rendered:
		if not await _save_stage("concert-clip-%03d.png" % samples, clip_area, clap): return false
		clip_frames += 1
	samples += 1
	return true


# 严格只走到下一事件之前。同刻先由原 _hit 实点，下一次调用才拍下该帧。
# 原四帧、14.125 秒中线等非整帧检查也照走，不挪到附近帧。
func _clip_before(seconds: float) -> bool:
	while clipping and samples < CLIP_LENGTH * CLIP_START.size():
		var segment := floori(float(samples) / CLIP_LENGTH)
		var tick: int = CLIP_START[segment] + samples % CLIP_LENGTH
		if tick / float(CLIP_FPS) >= seconds: break
		if not await _clip_sample(tick): return false
		if samples % CLIP_LENGTH == 0:
			print("CONCERT_SEGMENT ", segment + 1, " range=%03d-%03d" % [samples - CLIP_LENGTH, samples - 1],
					" first=", CLIP_START[segment] / float(CLIP_FPS), " last=", clip_last,
					" area=", clip_area, " pixels=", clip_region)
	return true


func _show_until(seconds: float) -> bool:
	return await _clip_before(seconds) and _until(seconds)


func _miss_from_audience() -> bool:
	# 首拍后双指按住两枚可见回音。减动档不漂移，消退后在下一拍滑入拍区松开。
	var origins: Array[Vector2] = []
	for i in 2:
		origins.append(point_of(menu._cheers[i].get_node("EchoNote")))
		send_pointer(origins[i], true, i)
		taps += 1
	await settle(1)
	if not _advance_to(5.179): return false
	for i in 2:
		if point_of(menu._cheers[i].get_node("EchoNote")) != origins[i]: return false
	if not _advance_to(5.181) or not _advance_to(6.): return false
	for i in 2:
		var drag := InputEventScreenDrag.new()
		drag.index = i
		drag.position = point_of(menu._pad) + Vector2(-72. if i == 0 else 72., 0.)
		drag.relative = drag.position - origins[i]
		root.push_input(drag, true)
		send_pointer(drag.position, false, i)
	await settle()
	# 刚过 220 ms 再按拍区。晚按不能补拍，也不能重放上一对回音。
	if not _advance_to(6.221): return false
	var p := point_of(menu._pad)
	send_pointer(p, true, 0)
	send_pointer(p, false, 0)
	taps += 1
	await settle(1)
	print("ECHO 双指从回音滑入拍区，晚 221 ms 再按 clock=", concert.clock,
			" hits=", concert.hits, " missed=", concert.missed, " applause=", concert.applause)
	return concert.hits == [1, 0, 0] and concert.applause == 4.8 and concert.cursor == 2 and _responses_ok()


func _interrupt() -> bool:
	if not await _open() or not await _start(false) or not _until(4.4): return false
	if not check(ui.motion_off and menu._reduced, "减动模式进入演出"): return false
	# 在窗口外按下、正拍上被系统取消。释放不能补拍，也不能锁死下一指。
	var cancel := InputEventScreenTouch.new()
	cancel.index = 0
	cancel.position = point_of(menu._pad)
	send_pointer(cancel.position, true, cancel.index)
	taps += 1
	await settle(1)
	if not _until(4.8): return false
	cancel.canceled = true
	root.push_input(cancel, true)
	await settle()
	if not check(concert.cursor == 0 and not menu._pad.button_pressed, "系统撤销触点不代打拍"): return false
	var grip := _grip()
	var head := _bowl()
	var tilt: float = menu._faces[0].rotation
	# 在有效窗口内点领奏头像，不能换人、命中或引来观众回应。
	var portrait := point_of(menu._faces[0])
	send_pointer(portrait, true)
	send_pointer(portrait, false)
	taps += 1
	await settle()
	if not check(menu.active() and concert.leads == LEADS and concert.cursor == 0 and concert.applause < 0.
			and not menu._cheers[0].visible and not menu._cheers[1].visible, "点头像不换人、不算拍"): return false
	for point: Vector2 in [_grip(), _bowl(), point_of(menu._pot), point_of(menu._drum), point_of(menu._notes[0])]:
		send_pointer(point, true)
		send_pointer(point, false)
		taps += 1
		await settle(1)
		if not check(menu.active() and concert.cursor == 0 and concert.applause < 0. and concert.leads == LEADS,
				"有效拍内点道具与报拍鼓无效", point): return false
	if not await _hit(0, 2): return false
	# 第一指压住跟拍区，第二指不能抢按离开。下一拍有意放过。
	var pad := point_of(menu._pad)
	var leave := find_exact("离开")
	if not check(leave != null and visible_rect(leave).has_point(point_of(leave)), "同屏退出键"): return false
	var end := point_of(leave)
	send_pointer(pad, true, 0)
	send_pointer(end, true, 1)
	send_pointer(pad, false, 0)
	send_pointer(end, false, 1)
	taps += 2
	await settle()
	if not check(menu.active() and concert.hits == [1, 0, 0], "第二指不抢退，同拍不叠加"): return false
	var missed_cleanly := await _miss_from_audience()
	if not _until(6.4) or not check(missed_cleanly and concert.missed == 1 and not menu._cheers[0].visible
			and not menu._cheers[1].visible and menu._notes[0].visible, "漏拍仍领奏，观众不误应"): return false
	if not check(_grip() == grip and _bowl() == head and menu._faces[0].rotation == tilt,
			"减动保留领奏姿态，拍间不摇动"): return false
	if not await _hit(2): return false
	if not check(concert.hits == [2, 0, 0] and concert.missed == 1 and "接回" in concert.reply, "漏拍后接回"): return false
	if not _until(8.4): return false
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await settle()
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await settle()
	var p := point_of(menu._pad)
	send_pointer(p, true)
	send_pointer(p, false)
	taps += 1
	menu._sheet._process(2.)
	if not check(menu.active() and concert.paused and is_equal_approx(concert.clock, 8.4)
			and concert.hits == [2, 0, 0], "恢复后等手动继续，拍点冻结"): return false
	if not await tap_exact("继续") or not await _hit(3): return false
	if not await tap_exact("暂停") or not check(concert.paused and _responses_ok(), "主动暂停收起回音"): return false
	if not await tap_exact("重来"): return false
	if not check(menu.active() and not concert.paused and concert.clock == 0. and concert.hits == [0, 0, 0]
			and concert.missed == 0 and concert.cursor == 0, "暂停重来清空本局"): return false
	if not await _hit(0) or not await _hit(8): return false
	if not check(_grip().x > _bowl().x and _bowl().x > head.x, "减动仍换到第二位"): return false
	if not _until(39.9): return false
	if not await tap_exact("离开"): return false
	return check(ui.page == "" and not menu.active() and not concert.running and concert.program.is_empty()
			and sim.arcade == arcade and sim.days.photos.is_empty(), "两段有命中，尾声主动离开仍不结算")


func _show() -> bool:
	if not await _open() or not await _start(true): return false
	if not await _hit(0) or not await _hit(8) or not _until(24.): return false
	await settle()
	if not check(not menu.active() and concert.program.is_empty() and sim.arcade == arcade, "完整排练不留节目单"): return false
	ui.motion_off = false
	if not await _start(false): return false
	if not check(not menu._reduced, "正常动作演出"): return false
	if not _until(3.5) or not _cue(1, 0, false): return false
	if not await _show_until(4.72) or not await _blind(1, 0, false): return false
	for i in 28:
		if i == 1: continue
		if i == 8:
			if not await _show_until(14.125): return false
			if not check(absf(_grip().x - (seats[0] + seats[1]) * .5) < 2. and _grip().y < _bowl().y
					and visible_rect(menu._band).encloses(canvas_rect(menu._spoon))
					and menu._spoon.get_instance_id() == spoon_id, "换手中途勺柄经过两人中间"): return false
		if i == 3 or i == 8:
			if not await _show_until(4.8 + i * 1.2 - .08) or not _cue(2 if i == 3 else 3, int(i == 8), false): return false
		if i == 8 and not await _blind(3, 1, false): return false
		if not await _clip_before((48 + i * 12) / 10.): return false
		if not await _hit(i, 2 if i == 8 else 1): return false
		if i == 0:
			# 首拍命中和换手回应消退仍单测。四图只在最后一帧出现观众回应。
			if not _phrase_ok(2, 0, true) or not await _show_until(5.39) or not await _blind(2, 0, false): return false
		if i == 8:
			if not _cue(4, 1, true) or not await _blind(4, 1, true): return false
			if not await _show_until(14.88) or not _phrase_ok(4, 1, false): return false
	ui.motion_off = true
	if not _until(39.95) or not check(concert.program.is_empty() and concert.missed == 1, "尾音前不结算"): return false
	# 手指跨过尾音，旧拍区松手不能触发新页上的控件，也不能再结算。
	var p := point_of(menu._pad)
	send_pointer(p, true)
	if not _until(40.): return false
	await settle()
	send_pointer(p, false)
	taps += 1
	menu._sheet._process(41.)
	await settle()
	print("PROGRAM ", concert.program, " arcade=", sim.arcade)
	if not check(not menu.active() and not concert.running and ui.page == "小家音乐会"
			and concert.program == {"shows": 1, "player": 0, "leads": LEADS, "hits": [7, 8, 12]}
			and sim.arcade == arcade and not game.arcade.active and sim.days.photos.is_empty(), "节目单一次，不发机台奖励、不代拍"): return false
	if not check(menu._sheet.find_children("*", "Label", true, false).any(
			func(l): return l.is_visible_in_tree() and l.text.begins_with("第 1 场节目单")), "手帐显示第一场节目单"): return false
	await shot("concert-program")
	return true


func _photo() -> bool:
	var program: Dictionary = concert.program.duplicate(true)
	if not await tap_exact("回到屋里拍合照"): return false
	if not check(ui.page == "" and not game.snapping and not menu.active(), "快门后回到家里"): return false
	if rendered:
		if not check(sim.days.photos.size() == 1, "只冲印一张合照"): return false
		var id: String = sim.days.photos[0].id
		var path: String = game.photo_path(id)
		var page: Dictionary = sim.days.diary.pages.get(Diary.day(sim), {})
		if not check((int(page.get("framed", {}).get(id, 0)) & MASK) == MASK and FileAccess.file_exists(path), "原片有三位参演者"): return false
		var image := Image.load_from_file(path)
		if not check(image != null and image.get_size() == DisplayServer.window_get_size()
				and DirAccess.copy_absolute(ProjectSettings.globalize_path(path), output.path_join("concert-photo.png")) == OK, "归档实拍原片"): return false
		prints += 1
	else:
		if not check(sim.days.photos.is_empty() and ui.notice_text == "请在图形试玩中拍照", "无头实际进入快门并拒写假照", ui.notice_text): return false
	if not check(sim.save_at(SLOT) and sim.read_at(SLOT), "节目单整档落盘重读"): return false
	game.resume_loaded()
	await stage_view()
	concert = sim.days.games.concert
	if not check(concert.program == program and sim.days.photos.size() == prints and sim.arcade == arcade, "重读仍然只记一场"): return false
	if not await _open() or not await _start(false): return false
	if not await _hit(0) or not _until(40.): return false
	await settle()
	print("REPLAY clock=", concert.clock, " active=", menu.active(), " missed=", concert.missed, " program=", concert.program)
	if not check(not menu.active() and concert.missed == 27 and concert.program == program, "新场漏掉整段不能再次结算"): return false
	if not await tap_exact("离开"): return false
	return check(ui.page == "" and not concert.running and sim.arcade == arcade and sim.days.photos.size() == prints
			and concert.program == program, "散场只留原场次与照片")


func run() -> void:
	clipping = "--concert-clip" in OS.get_cmdline_user_args()
	if clipping: AudioServer.set_bus_mute(0, true)
	var complete := false
	if await _home():
		var positions := locations_snapshot()
		var teams := team_snapshot()
		var jobs := tasks_snapshot()
		if await _interrupt() and await _show():
			ensure_unchanged("中止、排练和演完", jobs, teams, positions)
			complete = await _photo()
	await end_home()
	check(complete and keys == 4 and cues == 4, "四个拍点、合照、重读与再次结算反例完整走通")
	check(frames == (4 if rendered else 0) and prints == int(rendered), "盲审帧与冲印数")
	if clipping:
		check(samples == 96 and clip_steps == 94 and clip_frames == (96 if rendered else 0), "两段连拍各 48 帧、47 次有效步进")
		print("CONCERT_CLIP fps=", CLIP_FPS, " samples=", samples, " steps=", clip_steps, " frames=", clip_frames)
	print("CONCERT_WALK ", checks, " checks, ", failed, " failures, ", frames, " frames, ", prints, " photos, ", taps, " taps")
	quit(int(failed > 0))
