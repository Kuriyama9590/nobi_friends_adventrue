extends "res://tests/family_touch_driver.gd"
## N05。日常厨房开局，摇杆走到电视角。只经视口发触点，帧间用正式生活循环推进。
## 无头默认 960×720，--compact 为 1440×648。隔离渲染沿用启动器窗口尺寸。
const Film = preload("res://snow_street/family_film.gd")
const FilmMenu = preload("res://snow_street/family_film_menu.gd")
const Ski = preload("res://snow_street/sofa_ski.gd")
const DRINK := "橘子汽水"
const SLOT := "user://film-walk.daily.cfg"
var film: Film
var initial_view: Array
var groups: Array
var busy: Dictionary
var moments := 0
var walks := 0
var prints := 0
var inserts := 0
var insert_prints := 0
var tuck_caption: Label
var tuck_photo: Button
var tucked_frames := 0
var tucked_prints := 0
var nap_lens: Array
var nap_hand: Vector3
var seated_once := false
var offered_at := Vector3.ZERO
var offered_tray: int
var offered_pixel := Vector2.ZERO
var offered_lens: Array
var tale_before: Dictionary


func _view() -> Array:
	return [game.yaw, game.height_m, game.distance, game.tilt, game.bird, game.camera.cull_mask,
		game.camera.fov, game.camera.h_offset, game.camera.v_offset, game.oblique, game.camera.projection]


func _lines() -> Array:
	var today: Dictionary = sim.days.diary.pages.get(Diary.day(sim), {})
	return today.get("lines", []).filter(func(line): return line.kind == "沙发电影夜")


func _advance(frames := 1) -> void:
	for i in frames:
		game._process(.05)


func _prepare() -> bool:
	if not check(touch, "必须带 --touch-preview"): return false
	if not rendered:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.size = Vector2i(1440, 648) if "--compact" in OS.get_cmdline_user_args() else Vector2i(960, 720)
	game = Life.instantiate()
	if not check(change_scene_to_node(game) == OK, "进入 life.tscn"): return false
	await settle(4)
	game.set_process(false)
	game.music.enabled = false
	game.chatter.enabled = false
	game.eve.audio = false
	AudioServer.set_bus_mute(0, true)
	ui = game.ui
	ui.motion_off = true
	sim = game.sim
	film = game.lounge.film
	# 夹具只准备日常初始条件。由正式开局决定五人站位，留一人忙，备两份苹果查重扣。
	game.tale.begin_daily()
	sim.choose_preset(0)
	sim.minutes = 19. * 60.
	if not check(sim.bag.buy(0, "苹果") and sim.bag.buy(0, "苹果"), "备两份点心"): return false
	if not check(sim.save_at(SLOT) and sim.read_at(SLOT), "独立日常档保存重读"): return false
	game.user_save = SLOT
	game.autosave.bind(SLOT, true)
	game.resume_loaded()
	tale_before = sim.days.tale.save().duplicate(true)
	if not check(sim.queue(3, 1, sim.people[3].p, "等朋友", "日常", "", 120.), "忙人夹具"): return false
	busy = sim.people[3].tasks[0]
	groups = team_snapshot()
	_advance(4)
	await settle(4)
	print("START ", root.size, " canvas=", root.get_visible_rect(), " kitchen=", locations_snapshot())
	return check(ui.phone and sim.days.daily_home() and sim.selected == 0 and sim.actor().zone == 1
		and game.touch_walk.enabled and _lines().is_empty() and sim.days.photos.is_empty()
		and sim.bag.quantity(0, "苹果") == 2 and sim.bag.quantity(0, DRINK) == 0, "日常厨房独立开局")


func _walk(goal: Vector2, spot: String) -> bool:
	# 导航仅供选摇杆方向，不下达移动任务，也不改人物位置或速度。
	var actor: Dictionary = sim.actor()
	var path: PackedVector2Array = sim.nav.solve(1, actor.p, goal)
	var stick = game.touch_walk.view
	var center: Vector2 = stick.stick_center
	var finger := center
	var steps := 0
	var start: Vector2 = actor.p
	if not check(not path.is_empty() and game.touch_walk.enabled, "摇杆可出发 " + spot, start): return false
	send_pointer(center, true, 5)
	for point in path:
		while actor.p.distance_to(point) > .045 and steps < 320:
			var delta: Vector2 = point - actor.p
			var power := clampf(delta.length() / (.05 * 2.75), .14, .96)
			var drag := InputEventScreenDrag.new()
			drag.index = 5
			drag.position = center + delta.normalized().rotated(game.yaw) * stick.stick_radius * (.12 + .88 * power)
			drag.relative = drag.position - finger
			finger = drag.position
			root.push_input(drag, true)
			_advance()
			steps += 1
	send_pointer(finger, false, 5)
	_advance(4)
	await settle(4)
	print("WALK ", spot, " from=", start, " to=", actor.p, " steps=", steps, " near=", game.near_name)
	walks += 1
	return check(steps > 0 and steps < 320 and actor.p.distance_to(goal) <= .05 and not sim.manual
		and not actor.moving and actor.tasks.is_empty() and game.near_name == spot, "摇杆实走 " + spot, path)


func _open(spot: String) -> bool:
	if not check(game.near_name == spot and game._page_clear(), "现场互动 " + spot): return false
	if not await click_control(ui.touch.first, spot): return false
	taps += 1
	_advance()
	await settle(3)
	if not check(ui.page == spot and not game.skiing.visible and not game.eve.active, "进入 " + spot, ui.page): return false
	if spot != Film.PAGE: return true
	return check(film.step == Film.Step.TV and find_prefix("选片") != null and find_prefix("滑雪") != null
		and film.viewers == [0] and film.item == "" and not film.blanket, "电视先分流，无上场残留")


func _disabled(prefix: String) -> bool:
	for b: Button in buttons():
		if b.text.begins_with(prefix) and b.disabled and b.is_visible_in_tree():
			if not check(await scroll_to(b, prefix), "滑到禁用项 " + prefix): return false
			var p := visible_rect(b).get_center()
			send_pointer(p, true)
			await settle(2)
			send_pointer(p, false)
			taps += 1
			await settle(3)
			return true
	return check(false, "应为禁用 " + prefix)


func _sit(three := false) -> bool:
	if not await _open(Film.PAGE) or not await tap_prefix("选片"): return false
	if not await _disabled(sim.HEROES[3]): return false
	if not check(film.step == Film.Step.INVITE and film.viewers == [0] and find_exact("一起入座") == null,
			"忙人不可带走，单人不开片"): return false
	if not await tap_prefix(sim.HEROES[1]): return false
	if three:
		if not await tap_prefix(sim.HEROES[2]) or not await _disabled(sim.HEROES[4]): return false
	var expected := [0, 1, 2] if three else [0, 1]
	if not check(film.viewers == expected, "邀请名单与上限", film.viewers): return false
	if not await tap_exact("一起入座"): return false
	if not check(film.step == Film.Step.WALK, "先走再坐"): return false
	var steps := 0
	for tick in 600:
		_advance()
		if sim.people[1].moving: steps += 1
		if film.step != Film.Step.WALK: break
	await settle(4)
	print("SEATS ", film.viewers, " mate steps=", steps, " p=", locations_snapshot())
	if not seated_once and not check(steps > 0, "首次邀请伙伴从厨房实走"): return false
	seated_once = true
	if not _screen(0): return false
	return check(film.step == Film.Step.PICK and film.viewers == expected and not game.skiing.visible
		and not game.eve.active
		and expected.all(func(id): return sim.days.furniture.seated(sim, id) == id), "同行者到座才开片")


func _returned(tag: String) -> bool:
	_advance(5)
	await settle(4)
	if not _cleared(tag): return false
	var tasks: Array = sim.people[3].tasks
	if not check(game.lounge.film_menu.screen == null and game.lounge.film_menu.tray == null
		and sim.days.tale.save() == tale_before and not sim.days.tale.active() and sim.story <= 0.,
		tag + " 撤下画片与餐具，原剧未介入"): return false
	if not check(tasks.size() == 1 and is_same(tasks[0], busy) and sim.people[3].remaining > 0.
		and sim.people[3].remaining < 120. and sim.teams == groups, tag + " 保留无关行程和原分队"): return false
	return check(game._page_clear() and ui.visible and not game.eve.active and not game.skiing.visible
		and not game.snapping and game.touch_walk.enabled and film.step == Film.Step.CLOSED
		and film.viewers.is_empty() and [0, 1, 2].all(func(id): return sim.people[id].tasks.is_empty())
		and _view() == initial_view, tag + " 释放座位，恢复机位和操作", [_view(), initial_view])


func _hands(slot: int, mirrored := false) -> bool:
	for row in ui.content.get_children():
		if not row is HBoxContainer or row.get_child_count() != 5: continue
		var icon := FilmMenu.MenuArt.image("苹果")
		for i in 5:
			var cell := row.get_child(i) as TextureRect
			if cell == null or not cell.is_visible_in_tree() or not visible_rect(cell).encloses(canvas_rect(cell)): return false
			var art := cell.texture as AtlasTexture
			if i in [0, 4]:
				var lead := i == (4 if mirrored else 0)
				if art == null or art.atlas != FilmMenu.FACES or art.region.position.x != (0 if lead else 192): return false
			elif i == slot:
				if art == null or art.atlas != icon.atlas or art.region != icon.region: return false
			elif cell.texture != null: return false
		return true
	return false


func _on_tv(index: int) -> bool:
	var screen: Sprite3D = game.lounge.film_menu.screen
	var room: Node3D = game.get_node("Rooms/Lounge")
	if not check(is_instance_valid(screen) and screen.is_visible_in_tree() and screen.get_parent() == room
			and screen.texture == FilmMenu.CARDS and screen.region_enabled
			and screen.region_rect == Rect2(index % 2 * 512, index / 2 * 288, 512, 288)
			and not game.eve.active and not game.skiing.visible and sim.days.tale.save() == tale_before,
			"电视播放所选片的原图集第 %d 帧" % (index + 1)): return false
	# 取客厅实物黑色内屏的批次数据，核对画片贴合内框且朝向沙发。
	var wood: MultiMeshInstance3D = room.get_node("Batch4")
	var data := wood.multimesh.get_buffer()
	# 踏脚凳会拆出同批的部分实例，按玻璃位置找，不能假定仍是母版第 463 号。
	var k := -1
	for row in range(0, data.size(), 16):
		if Vector3(data[row+3], data[row+7], data[row+11]).distance_to(Vector3(2.533, 1.951, 12.83)) < .003:
			k = row
			break
	if not check(k >= 0, "找到现有电视玻璃"): return false
	var glass := Vector3(data[k+3], data[k+7], data[k+11] + data[k+10] * .5)
	var extent := screen.region_rect.size * screen.pixel_size * .5
	return check(wood.is_visible_in_tree() and glass.distance_to(screen.position) < .012
			and glass.z > screen.position.z and screen.basis.z.dot(Vector3.FORWARD) > .99
			and extent.x * 2. <= absf(data[k]) and extent.y * 2. <= data[k+5],
			"片幅落在一楼电视玻璃前", [glass, screen.position, extent])


func _screen(index: int) -> bool:
	if not _on_tv(index): return false
	var screen: Sprite3D = game.lounge.film_menu.screen
	var camera: Camera3D = game.camera
	var area := root.get_visible_rect()
	area.end.x = canvas_rect(ui.panel).position.x
	var extent := screen.region_rect.size * screen.pixel_size * .5
	var bounds := Rect2(camera.unproject_position(screen.global_position), Vector2.ZERO)
	for x in [-extent.x, extent.x]:
		for y in [-extent.y, extent.y]:
			var p := screen.to_global(Vector3(x, y, 0.))
			if not check(camera.is_position_in_frustum(p), "画片四角入镜", p): return false
			bounds = bounds.expand(camera.unproject_position(p))
	var mask: int = game.photo_subjects()
	print("SCREEN ", index, " bounds=", bounds, " open=", area, " viewers=", film.viewers, " mask=", mask)
	if not check(area.encloses(bounds) and bounds.size.x > area.size.y * .2, "整块荧屏在操作栏外", bounds): return false
	for id: int in film.viewers:
		var person: Node3D = game.art.models[id]
		var pixel := camera.unproject_position(person.global_position + Vector3.UP * .5)
		if not check((mask & (1 << id)) != 0 and area.has_point(pixel) and pixel.y > bounds.end.y,
			"同框且在电视下方 " + sim.HEROES[id], pixel): return false
	return true


func _reverse() -> bool:
	# 菜单仍在正常位置。反拍不可能同时拍到镜后电视，画片 2 的全幅另在不吃点心时检查。
	if not _on_tv(1): return false
	var camera: Camera3D = game.camera
	var area := root.get_visible_rect()
	area.end.x = canvas_rect(ui.panel).position.x
	var mask: int = game.photo_subjects()
	if not check(ui.panel.is_visible_in_tree() and camera.global_position.z < FilmMenu.TV.z
			and camera.global_basis.z.z > .78, "电视前反拍，操作栏正常显示"): return false
	for id: int in film.viewers:
		var model: Node3D = game.art.models[id]
		var head: Node3D = model.parts.head
		var center := head.to_global(Vector3(0., -6., 0.))
		var face := camera.unproject_position(center)
		var hit: Dictionary = game.contact.pick(game, face)
		print("REVERSE ", id, " face=", face, " hit=", hit, " area=", area)
		if not check((mask & (1 << id)) != 0 and hit.get("id") == id and hit.get("part") == "face"
				and head.global_basis.z.normalized().dot(center.direction_to(camera.get_camera_transform().origin)) > .5,
				"看到正脸 " + sim.HEROES[id], hit): return false
		for local in [Vector3(-86., -6., 0.), Vector3(86., -6., 0.), Vector3(0., 85., 0.)]:
			var pixel := camera.unproject_position(head.to_global(local))
			if not check(area.has_point(pixel), "侧栏不压脸与耳朵 " + sim.HEROES[id], pixel): return false
		for hand in [model.parts.left_hand, model.parts.right_hand]:
			var pixel := camera.unproject_position(hand.global_position)
			var paw: Dictionary = game.contact.pick(game, pixel)
			if not check(area.grow(-8.).has_point(pixel) and paw.get("id") == id and paw.get("part") == "paw",
					"手在侧栏外且身体未挡手 " + sim.HEROES[id], [pixel, paw]): return false
	return true


func _dish(index: int) -> bool:
	var tray: Node3D = game.lounge.film_menu.tray
	if not check(is_instance_valid(tray) and tray.is_visible_in_tree() and tray.cups[1].is_visible_in_tree()
			and tray.cups[1].get_child_count() > 0 and not tray.drinking, "实际递出点心碟"): return false
	var lead: Node3D = game.art.models[0]
	var mate: Node3D = game.art.models[1]
	var pos := tray.global_position
	var p: Vector2 = game.camera.unproject_position(pos)
	var grip: Vector3 = (mate.parts.left_hand.global_position + mate.parts.right_hand.global_position) * .5
	var hit: Dictionary = game.contact.pick(game, p)
	print("TRAY ", index, " pos=", pos, " pixel=", p, " hands=", lead.parts.right_hand.global_position,
		" ", mate.parts.left_hand.global_position, " ", mate.parts.right_hand.global_position, " hit=", hit)
	if not check(game.camera.is_position_in_frustum(pos) and p.x < canvas_rect(ui.panel).position.x,
			"餐具在操作栏外"): return false
	var arm: Vector3 = game.camera.project_ray_origin(p) - pos
	var depth := arm.length()
	check(game.boom.available(game.boom.grids.home1, pos, arm) >= depth - .01, "家具不挡点心中心")
	check(hit.get("depth", INF) >= depth, "点心中心未被头、耳朵或身体挡住", hit)
	var area := root.get_visible_rect()
	area.end.x = canvas_rect(ui.panel).position.x
	var rim: Vector2 = game.camera.unproject_position(pos + Vector3.RIGHT * .14)
	if not check(area.grow(-p.distance_to(rim)).has_point(p), "完整点心碟在侧栏外", p): return false
	var lens := [game.camera.transform, game.camera.h_offset, game.camera.fov]
	if index == 2:
		offered_at = pos
		offered_tray = tray.get_instance_id()
		offered_lens = lens
		offered_pixel = p
		return check(pos.distance_to(lead.parts.right_hand.global_position) < .22 and pos.x > lead.position.x
				and pos.x < mate.position.x, "从递者手边伸向同伴")
	print("HANDOFF dx=", p.x - offered_pixel.x, " world=", offered_at.distance_to(pos))
	if not check(lens == offered_lens and p.x - offered_pixel.x > area.size.y * .20 and pos.x - offered_at.x > .48,
			"同机位向右跨过两人之间，实物位移超过 48 厘米", [p, offered_pixel]): return false
	return check(tray.get_instance_id() == offered_tray and pos.distance_to(grip) < .15 and pos.distance_to(offered_at) > .2
		and pos.distance_to(mate.position) < pos.distance_to(lead.position), "接住后随接者双手，离开递者")


func _blind(index: int, expected: int) -> bool:
	# 先验正常操作栏，再把整层二维界面遮掉。保留实景、实物和原镜头。
	_advance(2)
	await settle(3)
	if not check(index == moments + 1 and film.step == expected and AudioServer.is_bus_mute(0), "静音分镜 " + str(index)): return false
	var handoff := index in [2, 3]
	if handoff and not check(_hands(index), "原菜单两头像与点心完整可见 " + str(index)): return false
	if handoff and (not _dish(index) or not _reverse()): return false
	if index == 4 and not _standing(): return false
	for id in [0, 1]:
		var model: Node3D = game.art.models[id]
		var target: Vector3 = sim.at(id) if index == 4 else sim.days.furniture.SEATS[id]
		if not check(model.is_visible_in_tree() and model.position.distance_to(target) < .06,
			"实景角色落在座位或散场站位 " + sim.HEROES[id], [model.position, target]): return false
	await _silent("film-%02d" % index)
	if rendered: prints += 1
	moments += 1
	return true


func _silent(key: String, insert := false) -> void:
	var masked := []
	for node in ui.get_children():
		if node is CanvasItem and node.visible:
			masked.append([node, node.modulate])
			node.modulate = Color.TRANSPARENT
	check(not ui.panel.is_visible_in_tree() or ui.panel.modulate.a == 0., "整张侧栏及子项遮掉")
	var markers := []
	for node in game.art.dots + game.art.icons + [game.art.ring, game.story_log.entry]:
		if node.visible:
			markers.append(node)
			node.hide()
	var mask: int = game.photo_subjects()
	print("TUCKED " if key == "film-tucked" else ("INSERT " if insert else "FRAME "), key, " stage=", film.step, " rendered=", rendered, " photo_mask=", mask)
	check((mask & 3) == 3, key + " 生活镜头两人脸部射线均可达", mask)
	if rendered:
		await shot(key)
	for pair in masked: pair[0].modulate = pair[1]
	for node in markers: node.show()


func _cleared(tag: String) -> bool:
	var menu: FilmMenu = game.lounge.film_menu
	return check(menu.tuck == null and not film.blanket and menu._reaction_at == INF and menu._tuck_line == null
			and game.get_node_or_null("Rooms/Lounge/FilmQuiltTuck") == null, tag + " 清除被角和插镜")


func _under_quilt(linen: MeshInstance3D, faces: PackedVector3Array, foot: Vector3) -> bool:
	# 直接检查镜头到脚心之间有没有实物。仅看包围盒会放过只盖一只的圆被角。
	var a := linen.to_local(game.camera.get_camera_transform().origin)
	var b := linen.to_local(foot)
	for i in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i+1], faces[i+2]) != null:
			return true
	return false


func _tuck_in_frame(tuck: Node3D, area: Rect2, head: Node3D) -> bool:
	var camera: Camera3D = game.camera
	var cloth := tuck.get_node_or_null("TeaCloth") as Node3D
	var original: Node3D = game.art.supper.piece("餐桌茶巾")
	original.queue_free()
	if not check(cloth != null and cloth.is_visible_in_tree() and cloth.basis == Basis.IDENTITY
			and cloth.get_child_count() == original.get_child_count() and tuck.scale.is_equal_approx(Vector3.ONE * tuck.scale.x),
			"整件餐桌茶巾等比复用，保留原织边"): return false
	var bounds := Rect2(camera.unproject_position(tuck.global_position), Vector2.ZERO)
	for source: MeshInstance3D in original.get_children():
		var part := cloth.get_node_or_null(NodePath(source.name)) as MeshInstance3D
		if not check(part != null and part.is_visible_in_tree() and part.mesh == source.mesh
				and part.transform == source.transform and part.material_override == source.material_override,
				"原布面和两侧织条未改动 " + source.name): return false
		for vertex in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			bounds = bounds.expand(camera.unproject_position(part.to_global(vertex)))
	if not check(area.encloses(bounds), "整张毯子在侧栏外完整入镜", bounds): return false
	var linen: MeshInstance3D = cloth.get_node("Fold")
	# 在原布面的上表面取中央、前沿左中右，并查两条浅色织边各自的中心和前端。
	var samples := [linen.to_global(Vector3.UP * .5)]
	for x in [-.5, 0., .5]:
		samples.append(linen.to_global(Vector3(x, .5, .5)))
	for stripe in [cloth.get_node("StripeA"), cloth.get_node("StripeB")]:
		for z in [0., .5]:
			samples.append(stripe.to_global(Vector3(0., .5, z)))
	for point: Vector3 in samples:
		var p := camera.unproject_position(point)
		var hit: Dictionary = game.contact.pick(game, p)
		var ray := camera.project_ray_origin(p) - point
		var free: float = game.boom.available(game.boom.grids.home1, point, ray)
		print("COVER bounds=", bounds, " edge=", p, " hit=", hit, " depth=", ray.length(), " free=", free)
		if not check(p.y > camera.unproject_position(head.global_position).y
				and hit.get("depth", INF) >= ray.length() and free >= ray.length() - .01,
				"织边和前沿不被人物或家具挡住", point): return false
	var faces := linen.mesh.get_faces()
	for id in [0, 1]:
		var actor: Node3D = game.art.models[id]
		for foot in [actor.parts.left_foot, actor.parts.right_foot]:
			if not check(_under_quilt(linen, faces, foot.global_position),
					"同座两人各自的双脚都在毯下 " + sim.HEROES[id], foot.global_position): return false
	return true


func _care(stage: int, capture := false, tucked := false) -> bool:
	# 只推进真实生活循环。电视和沙发同框后看同轴反拍，不移动相机或替换人物。
	_advance(20)
	await settle(3)
	var nap := stage == Film.Step.NAP
	if not check(film.step == stage and AudioServer.is_bus_mute(0) and game.lounge.film_menu.tray == null,
			"打盹与片尾静音，杯碟已撤"): return false
	if not _on_tv(2 if nap else 3): return false
	var camera: Camera3D = game.camera
	var lens := [camera.transform, camera.h_offset, camera.fov]
	var area := root.get_visible_rect()
	area.end.x = canvas_rect(ui.panel).position.x
	if not check(camera.global_basis.z.z > .78 and ui.panel.is_visible_in_tree(), "正常操作栏下电视前反拍"): return false
	var mask: int = game.photo_subjects()
	for id in film.viewers:
		var actor: Node3D = game.art.models[id]
		var face: Vector3 = actor.parts.head.to_global(Vector3.DOWN * 6.)
		var pixel := camera.unproject_position(face)
		var hit: Dictionary = game.contact.pick(game, pixel)
		if not check(area.has_point(pixel) and (mask & (1 << id)) != 0 and hit.get("id") == id
				and hit.get("part") == "face" and actor.ink.cel == ("sleep" if (nap or tucked) and id == 1 else "smile"),
				"只有第一位同伴闭眼，片尾全部醒着 " + sim.HEROES[id], [hit, actor.ink.cel]): return false
	var mate: Node3D = game.art.models[1]
	var lead: Node3D = game.art.models[0]
	var head: Node3D = mate.parts.head
	var side := signf(lead.position.x - mate.position.x)
	var arm: Node3D = mate.parts.right_hand if side < 0. else mate.parts.left_hand
	var tuck: Node3D = game.lounge.film_menu.tuck
	print("CARE ", stage, " side=", side, " head=", head.global_basis.y.normalized(), " outer=", arm.global_position,
			" lead=", lead.parts.right_hand.global_position, " mate=", mate.parts.left_hand.global_position)
	if nap:
		nap_lens = lens
		nap_hand = arm.global_position
		if not check(not film.blanket and tuck == null and head.global_basis.y.normalized().x * side > .2,
				"选择之前向实际邻座歪头，无被角"): return false
	else:
		if tucked:
			if not check(lens == nap_lens and film.blanket and head.global_basis.y.normalized().x * side > .2
					and arm.global_position.is_equal_approx(nap_hand), "盖好仍闭眼歪头，外侧手未抬起"): return false
			tuck_caption = game.lounge.film_menu._tuck_line
			tuck_photo = find_exact("一起拍张照")
			if not check(tuck_photo != null and find_prefix("散场") != null and is_instance_valid(tuck_caption)
					and "两人腿上" in tuck_caption.text and "醒了" not in tuck_caption.text, "闭眼时已合盖，能合照和散场"): return false
		elif not check(lens == nap_lens and absf(head.global_basis.y.normalized().x) < .08, "原机位醒来抬头"): return false
		if film.blanket:
			if not check(is_instance_valid(tuck) and tuck.is_visible_in_tree() and tuck.get_child_count() > 0
					and (tuck.position.x - mate.position.x) * side > .1 and tuck.position.z > mate.position.z
					and (tucked or head.global_basis.z.normalized().x * side > .25), "被角在身前偏向邻座，醒来回望"): return false
			var palm: Node3D = lead.parts.right_hand if side < 0. else lead.parts.left_hand
			var grip := tuck.to_local(palm.global_position)
			print("TUCK asleep=", tucked, " cloth=", tuck.global_position, " inner_hand=", grip)
			if not check(absf(grip.x) < .41 and grip.z > -.255 and grip.z < 0. and grip.y > .013
					and (grip.y - .013) * tuck.scale.y < .09, "主角内侧手搭在毯面靠身侧", grip): return false
			if not tucked and not check(is_instance_valid(tuck_caption) and "醒了" in tuck_caption.text
					and find_exact("一起拍张照") == tuck_photo, "醒来只换说明，保留原合照按钮"): return false
			if not _tuck_in_frame(tuck, area, head): return false
		else:
			var point := camera.unproject_position(arm.global_position)
			var paw: Dictionary = game.contact.pick(game, point)
			if not check(tuck == null and arm.global_position.z > nap_hand.z + .04
					and arm.global_position.y > nap_hand.y + .04 and area.has_point(point)
					and paw.get("id") == 1 and paw.get("part") == "paw", "不盖时抬外侧手朝电视，无被角", paw): return false
	if capture and tucked:
		if not check(tucked_frames == 0 and inserts == 1 and lens == offered_lens, "闭眼已盖单独取一拍"): return false
		await _silent("film-tucked", true)
		tucked_frames += 1
		if rendered: tucked_prints += 1
	elif capture:
		if not check(inserts == (0 if nap else 1) and lens == offered_lens, "与递接共用原机位，插镜另计"): return false
		await _silent("film-nap" if nap else "film-end", true)
		inserts += 1
		if rendered: insert_prints += 1
	return true


func _standing() -> bool:
	var camera: Camera3D = game.camera
	var frame := root.get_visible_rect()
	var eye := camera.get_camera_transform().origin
	if not check(camera.global_basis.z.y < .45 and sim.manual and game._page_clear(),
			"散场实走时避开电视柜顶视", eye): return false
	for id in [0, 1]:
		var actor: Node3D = game.art.models[id]
		var head := camera.unproject_position(actor.parts.head.global_position)
		var feet := camera.unproject_position(actor.global_position)
		var seat: Vector3 = sim.days.furniture.SEATS[id] + Vector3.UP * .025
		var cushion := camera.unproject_position(seat)
		var ray := eye - seat
		var hit: Dictionary = game.contact.pick(game, cushion)
		print("EXIT ", id, " eye=", eye, " head=", head, " feet=", feet, " seat=", cushion, " hit=", hit)
		if not check(frame.has_point(feet) and feet.y - head.y > frame.size.y * .10
				and frame.has_point(cushion) and cushion.y < head.y and sim.days.furniture.seated(sim, id) < 0
				and hit.get("depth", INF) >= ray.length()
				and game.boom.available(game.boom.grids.home1, seat, ray) >= ray.length() - .01,
				"头脚分开，身后的空座中心没有被人或家具挡住 " + sim.HEROES[id]): return false
	return true


func _turn_back(dx: float) -> bool:
	var p := root.get_visible_rect().size * .5 + Vector2.UP * 110.
	send_pointer(p, true, 8)
	var drag := InputEventScreenDrag.new()
	drag.index = 8
	drag.relative = Vector2(dx, 0.)
	drag.position = p + drag.relative
	root.push_input(drag, true)
	var turned: bool = game.orbit_left
	send_pointer(drag.position, false, 8)
	return check(turned and not game.pointing and not game.orbit_left, "空白处单指转镜并松开")


func _step_out() -> bool:
	# _returned 已核对归还原镜头。单指横拖绕开电视柜，实走一小步拍第四帧，再反向拖回。
	var start: Vector2 = sim.actor().p
	var stick = game.touch_walk.view
	if not check(sim.people[0].face < 0. and sim.people[1].face > 0. and game.touch_walk.enabled,
			"两人起身转向客厅两侧，摇杆可用"): return false
	if not _turn_back(96.): return false
	var p: Vector2 = stick.stick_center + Vector2(-.79, .41).rotated(game.yaw) * stick.stick_radius
	send_pointer(p, true, 5)
	var captured := await _blind(4, Film.Step.CLOSED)
	var moved: Vector2 = sim.actor().p - start
	var walking: bool = sim.manual and sim.actor().moving and game.touch_walk.stick_finger == 5
	send_pointer(p, false, 5)
	if not _turn_back(-96.): return false
	_advance(3)
	await settle(2)
	print("STEP ", moved, " walking=", walking, " spot=", game.near_name)
	return captured and check(walking and moved.x < -.05 and moved.y > .05 and not sim.manual
			and game.near_name == Film.PAGE and _view() == initial_view, "散场能立刻走、停、再看")


func _two_fingers(label: String) -> bool:
	# 第二指在旧按钮上按住，等首指触发换页后再松手。
	var b := find_prefix(label)
	if not check(b != null and await scroll_to(b, label), "可双指点按 " + label): return false
	var p := visible_rect(b).get_center()
	var hits := [0]
	b.pressed.connect(func(): hits[0] += 1)
	send_pointer(p, true, 6)
	send_pointer(p + Vector2(8, 0), true, 7)
	await settle(2)
	if not check(b.is_pressed() and hits[0] == 0, "首指持有 " + label): return false
	send_pointer(p, false, 6)
	await settle(4)
	send_pointer(p + Vector2(8, 0), false, 7)
	await settle(4)
	taps += 2
	print("TWO ", label, " hits=", hits[0], " stage=", film.step)
	return check(hits[0] == 1, "旧页第二指不补触发 " + label)


func _photo() -> bool:
	var lens := [game.camera.transform, game.camera.h_offset, game.camera.fov]
	if not await tap_exact("一起拍张照"): return false
	for i in 8:
		if not game.snapping: break
		await settle(1)
	if not check(not game.snapping and ui.visible and film.step == Film.Step.END and _lines().is_empty()
		and lens == [game.camera.transform, game.camera.h_offset, game.camera.fov], "合影归还镜头且不结算"): return false
	if not rendered:
		return check(sim.days.photos.is_empty() and ui.notice_text == "请在图形试玩中拍照", "无头拒拍不写相册", ui.notice_text)
	if not check(sim.days.photos.size() == 1, "一次快门一张照片", ui.notice_text): return false
	var id: String = sim.days.photos[0].id
	var page: Dictionary = sim.days.diary.pages[Diary.day(sim)]
	var image := Image.load_from_file(game.photo_path(id))
	return check(image != null and not image.is_empty() and image.get_size() == root.size
		and page.photos.count(id) == 1 and (int(page.framed.get(id, 0)) & 3) == 3, "两位观众在同一张原片中")


func _ski_key(rect: Rect2) -> bool:
	var point: Vector2 = game.skiing.margin + rect.get_center() * game.skiing.scale_ui
	if not check(root.get_visible_rect().has_point(point), "滑雪键在屏内", point): return false
	send_pointer(point, true, 4)
	await settle(2)
	send_pointer(point, false, 4)
	taps += 1
	_advance()
	await settle(3)
	return true


func _ski() -> bool:
	var before := locations_snapshot()
	var ski = game.skiing
	if not await _open(Film.PAGE) or not await tap_prefix("滑雪"): return false
	if not check(ski.visible and ski.stage == "choose" and film.step == Film.Step.CLOSED
		and not ui.visible and ui.page == "" and not game.eve.active, "电视只开滑雪"): return false
	if not await _ski_key(Ski.CARDS[0]) or not await _ski_key(Ski.GO): return false
	if not check(ski.hero == 0 and ski.stage == "running", "触屏选人开滑"): return false
	var point: Vector2 = ski.margin + Vector2(640, 395) * ski.scale_ui
	send_pointer(point, true, 8)
	_advance(3)
	if not check(ski.finger == 8, "滑雪接管触点"): return false
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	send_pointer(point, false, 8)
	if not check(ski.stage == "pause" and ski.finger == -1, "切后台暂停并清指"): return false
	if not await _ski_key(Ski.GO) or not check(ski.stage == "running", "继续滑"): return false
	if not await _ski_key(Ski.PAUSE) or not check(ski.stage == "pause", "主动暂停"): return false
	if not await _ski_key(Ski.HOME) or not await _returned("滑雪退出"): return false
	return check(before == locations_snapshot() and _lines().size() == 1, "滑雪不换位、不补电影日记")


func _interruptions() -> bool:
	# 通过行程和库存接口制造并发变化，不改机位、场次、坐标或角色姿势。
	if not await _open(Film.PAGE) or not await tap_prefix("选片") or not await tap_prefix(sim.HEROES[1]): return false
	if not check(sim.queue(1, 1, sim.people[1].p, "等朋友", "日常", "", 1.), "Bobo 临开场有事"): return false
	_advance(2)
	await settle(3)
	if not await _disabled("一起入座"): return false
	if not check(film.step == Film.Step.INVITE and sim.actor().tasks.is_empty()
			and sim.people[1].busy == "等朋友", "Bobo 正忙不强占座位"): return false
	if not await tap_exact("提前离开"): return false
	_advance(24)
	if not await _returned("邀请中止"): return false
	if not await _sit(): return false
	var bag: Dictionary = sim.bag.dump()
	if not check(sim.bag.transfer(0, 5, DRINK), "选择前最后一瓶转入公共包"): return false
	if not await tap_prefix("递出 " + DRINK): return false
	if not check(film.step == Film.Step.PICK and film.item.is_empty() and not film.message.is_empty()
			and find_prefix("递出 " + DRINK) == null and game.lounge.film_menu.tray == null, "取不到不空递，可重挑"): return false
	if not await tap_prefix("递出 苹果"): return false
	_advance(2)
	if not check(sim.bag.transfer(0, 5, "苹果") and sim.bag.transfer(0, 5, "苹果")
			and sim.bag.transfer(5, 0, DRINK), "接住前苹果转走，汽水还在"): return false
	if not await tap_prefix(sim.HEROES[1] + " 接住了"): return false
	if not check(film.step == Film.Step.PICK and film.item.is_empty() and game.lounge.film_menu.tray == null
			and sim.bag.quantity(5, "苹果") == 2 and sim.bag.quantity(0, DRINK) == 1, "接空不误扣，撤下物件"): return false
	if not await tap_prefix("递出 " + DRINK): return false
	_advance(2)
	if not check(film.step == Film.Step.PASS and game.lounge.film_menu.tray.drinking
			and game.lounge.film_menu.tray.is_visible_in_tree(), "重挑后实物换成杯子"): return false
	sim.clear(1)
	if not await _returned("Bobo 离座"): return false
	return check(sim.bag.transfer(5, 0, "苹果") and sim.bag.transfer(5, 0, "苹果")
		and sim.bag.dump() == bag and _lines().is_empty(), "离座后无消耗无结算，转回原库存")


func _away() -> bool:
	if not check(sim.queue(4, 2, Vector2(13., 6.1), "游戏室"), "Yesbi 独自上楼"): return false
	for tick in 500:
		_advance()
		if sim.people[4].tasks.is_empty(): break
	if not check(sim.people[4].zone == 2 and sim.people[4].tasks.is_empty(), "Yesbi 不在客厅且空闲"): return false
	if not await _open(Film.PAGE) or not await tap_prefix("选片") or not await _disabled(sim.HEROES[4]): return false
	if not check(film.viewers == [0] and sim.people[4].zone == 2 and sim.people[4].tasks.is_empty(),
			"空闲但在二楼，不跨层拉人"): return false
	return await tap_exact("提前离开") and await _returned("同伴不在")


func _borrow_and_reload() -> bool:
	# 伙伴先坐左边，邀请者只能从右向左递。试映结束仍归原来的落座任务。
	var room = sim.days.furniture
	room._queue(sim, 1, 0)
	for tick in 90:
		_advance()
		if room.seated(sim, 1) == 0: break
	if not check(room.seated(sim, 1) == 0, "先借用左座"): return false
	var borrowed: Dictionary = sim.people[1].tasks[0]
	var bag: Dictionary = sim.bag.dump()
	var logged := _lines().duplicate(true)
	for reload in [false, true]:
		if not await _open(Film.PAGE) or not await tap_prefix("选片") or not await tap_prefix(sim.HEROES[1]): return false
		if not await tap_exact("一起入座"): return false
		for tick in 100:
			_advance()
			if film.step != Film.Step.WALK: break
		await settle(3)
		if not check(film.step == Film.Step.PICK and room.seated(sim, 0) == 1
				and room.seated(sim, 1) == 0 and is_same(sim.people[1].tasks[0], borrowed),
				"反向借座不调换两人座号"): return false
		if not await tap_prefix("递出 苹果"): return false
		_advance(2)
		if not _reverse() or not check(_hands(2, true), "纸签左 Bobo 右 Nobi 与反打同向"): return false
		var tray: Node3D = game.lounge.film_menu.tray
		var left: Vector3 = game.art.models[0].parts.left_hand.global_position
		print("BORROW tray=", tray.global_position, " palm=", left, " reload=", reload)
		if not check(tray.global_position.distance_to(left) < .22 and tray.global_position.x < room.SEATS[1].x
				and tray.global_position.x > room.SEATS[0].x, "借座反向递到本人左手边"): return false
		var b := find_prefix(sim.HEROES[1] + " 接住了")
		if not check(b != null and await scroll_to(b, "接住了"), "借座可点接住"): return false
		var p := visible_rect(b).get_center()
		send_pointer(p, true, 6)
		await settle(2)
		if not check(b.is_pressed(), "接住前手指按住"): return false
		if reload:
			if not check(sim.save_at(SLOT) and sim.read_at(SLOT), "持碟原档重读"): return false
			game.resume_loaded()
		else:
			game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		send_pointer(p, false, 6)
		taps += 1
		_advance(2)
		await settle(4)
		if not check(sim.bag.dump() == bag and _lines() == logged, "失焦或重读后的抬手不扣不记"): return false
		if not reload:
			if not check(film.step == Film.Step.PASS and is_instance_valid(tray) and not b.is_pressed(),
					"失焦只清旧触点，仍在本人手中"): return false
			if not await tap_exact("提前离开"): return false
			_advance(2)
			if not check(is_same(sim.people[1].tasks[0], borrowed) and sim.actor().tasks.is_empty()
					and _view() == initial_view, "中止保留借座和手动机位"): return false
	return check(film.step == Film.Step.CLOSED and game._page_clear() and game.lounge.film_menu.tray == null
			and game.lounge.film_menu.screen == null and sim.days.furniture.seated(sim, 1) == 0
			and sim.days.furniture.seated(sim, 0) == 1 and game.touch_walk.enabled,
			"持有者重读只保留普通落座，纸签及餐具失效")


func _borrowed_ending() -> bool:
	# 上次持碟重读留下两份普通落座。反向借座再看，打盹时主动离开，片尾带被角重读。
	var a: Dictionary = sim.people[0].tasks[0]
	var b: Dictionary = sim.people[1].tasks[0]
	var logged := _lines().duplicate(true)
	var bag: Dictionary = sim.bag.dump()
	var view := _view()
	for leave in [true, false]:
		if not await _open(Film.PAGE) or not await tap_prefix("选片") or not await tap_prefix(sim.HEROES[1]): return false
		if not await tap_exact("一起入座"): return false
		_advance(14)
		await settle(4)
		if not check(film.step == Film.Step.PICK and _screen(0) and is_same(sim.people[0].tasks[0], a)
				and is_same(sim.people[1].tasks[0], b), "两份原座位重新开场"): return false
		if not await tap_prefix("先不吃") or not await tap_exact("看看锅里"): return false
		if not await _care(Film.Step.NAP): return false
		if leave:
			if not await tap_exact("提前离开"): return false
			_advance(2)
			await settle(3)
			if not _cleared("打盹中止") or not check(game._page_clear() and _view() == view
					and is_same(sim.people[0].tasks[0], a) and is_same(sim.people[1].tasks[0], b)
					and game.art.models[1].ink.cel == "smile", "中止归还原坐姿、两份原任务和机位"): return false
		else:
			if not await tap_exact("把毯子盖在伙伴腿上") or not await _care(Film.Step.END, false, true): return false
			_advance(2)
			if not await _care(Film.Step.END): return false
			if not check(sim.save_at(SLOT) and sim.read_at(SLOT), "盖好后原档重读"): return false
			game.resume_loaded()
			_advance(2)
			await settle(3)
	return _cleared("盖好后读档") and check(game._page_clear() and game.touch_walk.enabled
			and film.step == Film.Step.CLOSED and game.lounge.film_menu.screen == null
			and sim.days.furniture.seated(sim, 0) == 1 and sim.days.furniture.seated(sim, 1) == 0
			and _lines() == logged and sim.bag.dump() == bag, "两次均不结算，读档仅保留普通落座")


func _exercise() -> bool:
	if not await _prepare(): return false
	if not await _walk(Vector2(5.29, 11.47), "饮料冰箱"): return false
	if not await _open("饮料冰箱") or not await tap_exact(DRINK): return false
	_advance(3)
	if not await _open("饮料冰箱") or not await _disabled(DRINK): return false
	if not check(ui.page == "饮料冰箱" and sim.bag.quantity(0, DRINK) == 1, "当天第二次取被拒绝"): return false
	if not await tap_exact("关上冰箱"): return false
	_advance(4)
	if not await _walk(Vector2(3.76, 11.47), Film.PAGE): return false
	initial_view = _view()
	if not await _interruptions(): return false
	if not await _sit() or not await tap_prefix("递出 " + DRINK): return false
	if not await tap_prefix("收回") or not check(film.step == Film.Step.PICK and sim.bag.quantity(0, DRINK) == 1, "收回不扣"): return false
	if not await tap_prefix("递出 " + DRINK) or not await tap_exact("提前离开"): return false
	if not await _returned("提前离场"): return false
	if not check(sim.bag.quantity(0, DRINK) == 1 and _lines().is_empty(), "接住前中止不扣不记"): return false
	if not await _sit() or not await tap_prefix("先不吃"): return false
	_advance(2)
	if not _screen(1) or not await tap_exact("提前离开") or not await _returned("双人跳过点心"): return false

	if not await _sit() or not await _blind(1, Film.Step.PICK): return false
	if not await tap_prefix("递出 苹果") or not await _blind(2, Film.Step.PASS): return false
	if not check(sim.bag.quantity(0, "苹果") == 2, "递到中间未吃"): return false
	if not await _two_fingers(sim.HEROES[1] + " 接住了") or not await _blind(3, Film.Step.CAUGHT): return false
	if not check(sim.bag.quantity(0, "苹果") == 1, "两份只扣一份"): return false
	if not await tap_exact("看看锅里") or not check(film.step == Film.Step.NAP, "伙伴睡着"): return false
	_advance(2)
	if not _screen(2): return false
	if not await _care(Film.Step.NAP, true): return false
	if not await tap_exact("把毯子盖在伙伴腿上") or not check(film.blanket and film.step == Film.Step.END, "盖毯到片尾"): return false
	_advance(2)
	if not _screen(3): return false
	if not await _care(Film.Step.END, true, true): return false
	if not await _care(Film.Step.END, true): return false
	if not await _photo() or not await _two_fingers("散场"): return false
	if not await _returned("正常散场") or not await _step_out(): return false
	var logged := _lines().duplicate(true)
	if not check(logged.size() == 1 and logged[0].who == [0, 1] and "苹果" in logged[0].detail
		and "毯子" in logged[0].detail and sim.bag.quantity(0, "苹果") == 1, "散场只记一次，人物和选择正确"): return false

	if not await _ski(): return false
	# 盲审结束后经生活场景的手动转镜、平移、缩放入口改变参数，覆盖非默认镜头。
	game.orbit_drag(Vector2(-31., 14.), false)
	game.orbit_drag(Vector2(0., 24.), true)
	game.pinch_zoom(.89)
	_advance(3)
	if not check(_view() != initial_view and game.tilt > 0., "手动机位已改变"): return false
	initial_view = _view()
	print("MANUAL ", initial_view)
	var lines := []
	for replay in [false, true]:
		if not await _sit(true): return false
		if not replay:
			if not await tap_prefix("递出 " + DRINK): return false
			_advance(2)
			if not _reverse() or not await tap_prefix("收回"): return false
			_advance(2)
			if not _screen(0): return false
		if not await tap_prefix("先不吃"): return false
		_advance(2)
		if not _screen(1) or not await tap_exact("看看锅里"): return false
		if not await _care(Film.Step.NAP) or not await tap_prefix("让伙伴"): return false
		if not await _care(Film.Step.END): return false
		if not check(not film.blanket and film.item == "" and film.step == Film.Step.END, "重进不吃不盖"): return false
		if not await tap_prefix("散场") or not await _returned("同日重看" if replay else "第二场"): return false
		if replay:
			if not check(_lines() == lines, "同日同伴同内容不重复记账"): return false
		else:
			lines = _lines().duplicate(true)
			if not check(lines.size() == 2 and lines[0] == logged[0] and lines[1].who == [0, 1, 2]
				and "苹果" not in lines[1].detail and "毯子" not in lines[1].detail, "新场独立结算"): return false
	if not await _away(): return false
	if not await _open(Film.PAGE) or not await tap_prefix("选片") or not await tap_prefix(sim.HEROES[1]): return false
	if not await tap_exact("返回电视") or not check(film.step == Film.Step.TV and film.viewers == [0]
			and film.item == "" and game.lounge.film_menu.screen == null and _cleared("返回电视"), "重新选片不带邀请"): return false
	if not await tap_exact("关电视") or not await _returned("关电视"): return false
	if not await _borrow_and_reload(): return false
	if not await _borrowed_ending(): return false
	if not await _walk(Vector2(5.29, 11.47), "饮料冰箱"): return false
	if not check(_lines() == lines and sim.bag.quantity(0, DRINK) == 1 and sim.bag.quantity(0, "苹果") == 1
		and sim.days.photos.size() == int(rendered), "再次离开不补结算，摇杆恢复"): return false
	var copy = sim.get_script().new(game.district.get_meta("paths"))
	return check(sim.save_at(SLOT) and copy.read_at(SLOT) and copy.days.daily_home()
		and copy.bag.dump() == sim.bag.dump() and copy.days.diary.pages == sim.days.diary.pages
		and copy.days.photos == sim.days.photos, "隔离日常档重读保留日记、相册与背包")


func run() -> void:
	check(await _exercise(), "电影夜和电视滑雪全程")
	check(moments == 4 and prints == (4 if rendered else 0) and walks == 3 and taps == 115, "四帧、三段实走与 115 次点按完整")
	check(inserts == 2 and insert_prints == (2 if rendered else 0), "打盹和片尾另计两张")
	check(tucked_frames == 1 and tucked_prints == int(rendered), "盖好仍打盹另计一张")
	print("SNOW_FILM_TUCKED ", tucked_frames, " moments, ", tucked_prints, " PNG")
	print("SNOW_FILM_INSERTS ", inserts, " moments, ", insert_prints, " PNG")
	await end_home()
	print("SNOW_FILM_WALK ", checks, " checks, ", failed, " failures, ", walks, " walks, ",
		taps, " taps, ", swipes, " swipes, ", moments, " moments, ", prints, " PNG")
	quit(int(failed > 0))
