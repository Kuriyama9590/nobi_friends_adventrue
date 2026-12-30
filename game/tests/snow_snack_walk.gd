extends "res://tests/snow_film_walk.gd"
## 沿用电影夜的隔离日常开局、根视口摇杆、双指及换页。只用 _process 推进游戏。
const TABLE := "零食台"
const STAR := "星星饼干"
const TINY := 4
const Eve = preload("res://snow_street/eve_dressing.gd")
var snack
var stock: Dictionary
var clip_frames := 0


func _entries() -> Array:
	var page: Dictionary = sim.days.diary.pages.get(Diary.day(sim), {})
	return page.get("lines", []).filter(func(line): return line.kind == TABLE)


func _off() -> bool:
	return snack.who < 0 and snack.food == null and ui.page == "" and game.touch_walk.enabled


func _change(id: int) -> bool:
	if not await click_control(ui.compact, "菜单") or not await click_control(ui.roster[id], sim.HEROES[id]):return false
	taps += 2
	_advance(3)
	await settle()
	return check(sim.selected == id and not ui.expanded and _off(), "换人不带走上一只的点心")


func _miss() -> bool:
	if not await _open(TABLE):return false
	var b := find_exact(STAR)
	if not await scroll_to(b, STAR):return false
	if not await press_control(b, STAR):return false
	await release_outside(b, STAR)
	if not check(ui.page == TABLE and _entries().is_empty() and snack.who < 0, "划出按钮不取餐"):return false
	var old: int = game.lounge._revision
	if not await tap_exact("吃好啦"):return false
	_advance(4)
	if not check(_off() and _entries().is_empty(), "空手关页"):return false
	if not await _open(TABLE):return false
	# 故障注入只回放上一页已失效的回调，正常取餐全部走触屏。
	game.lounge._pick(ui, TABLE, STAR, sim.selected, Diary.day(sim), old)
	game.lounge._close(ui, old)
	if not check(ui.page == TABLE and _entries().is_empty() and snack.who < 0, "同人同日重开，旧页选取与关闭均无效"):return false
	b = find_exact(STAR)
	if not await scroll_to(b, STAR):return false
	var p := visible_rect(b).get_center()
	send_pointer(p, true, 6)
	await settle(2)
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	send_pointer(p, false, 6)
	await settle()
	return check(ui.page == TABLE and _entries().is_empty() and snack.who < 0, "后台补松手无效") and await tap_exact("吃好啦")


func _frame(label: String) -> void:
	moments += 1
	if rendered:
		await shot(label)
		prints += 1
	print("FRAME ", label, " actor=", sim.selected, " t=", snack.age, " spot=", game.near_name)


# 单帧记录保留正常触屏层；盲审用的连续段另拍，镜头、手部和食物位置不变。
func _quiet_sample() -> void:
	var hidden := []
	for node in [ui, game.story_log.entry, game.art.ring, game.art.moments.bubble] + game.art.icons + game.art.dots:
		if node.visible:
			hidden.append(node)
			node.hide()
	check(not ui.visible and AudioServer.is_bus_mute(0) and not game.story_log.entry.is_visible_in_tree(),
			"连续帧关字静音 " + str(clip_frames))
	await shot("clip_%03d" % clip_frames)
	clip_frames += 1
	for node in hidden:node.show()


func _sample(frames: int, capture: bool) -> void:
	for i in frames:
		_advance()
		if capture and rendered and "--snack-clip" in OS.get_cmdline_user_args():
			await _quiet_sample()
		if snack.item == STAR and snack.age >= .19 and snack.age < 1.48:
			check(is_instance_valid(snack.food) and snack.food.is_visible_in_tree(), "换缺口时手中不断帧", snack.age)
		if snack.who < 0 or not is_instance_valid(snack.food) or not snack.food.visible:continue
		var m: Node3D = game.art.models[snack.who]
		for side in ["left_hand", "right_hand"]:
			var palm := m.to_local(m.parts[side].global_position)
			var gap := _gap(palm, m)
			check(gap <= 13., "托起至入口全程点心贴爪 " + side, [snack.who, snack.item, snack.age, gap])


# 对照独立取出的 Blender 原件和嘴边实际顶点。缺口必须是刚才咬到的角。
func _star_step(label: String, face: String, touch: bool, corner := -1) -> bool:
	var m: Node3D = game.art.models[sim.selected]
	var cookie := snack.food as MeshInstance3D
	if not check(is_instance_valid(cookie) and cookie.is_visible_in_tree(), "手中仍有" + label):return false
	var ref := Eve.part(label, {}, {"Icing":cookie.material_override})
	var same_mesh := cookie.mesh == ref.mesh
	ref.free()
	var mouth := _mouth(m)
	var lip := _gap(mouth, m)
	var hand := m.to_local(m.parts.right_hand.global_position)
	print("BITE ", sim.selected, " ", label, " t=", snack.age, " lip=", lip, " hand_y=", hand.y, " face=", m.ink.cel)
	check(same_mesh and m.ink.cel == face, label + "与表情 " + face, m.ink.cel)
	check(lip <= 5. if touch else lip >= 12., "咬住实物" if touch else "放下露出缺口", lip)
	if corner >= 0:
		var tip := Vector3(31., 0., -4.).rotated(Vector3.BACK, corner * TAU / 5.)
		check(m.to_local(cookie.to_global(tip)).distance_to(mouth) <= 1., "这次送入口的是第 %d 个角" % (corner + 1))
	if not touch:
		check(hand.y < 47. and m.to_local(m.parts.left_hand.global_position).y < 47., "咬后双爪已放低")
		for i in (2 if label == "两口星星饼" else 1):
			var tip := Vector3(31., 0., -4.).rotated(Vector3.BACK, i * TAU / 5.)
			var old := m.to_local(cookie.to_global(tip))
			check(_gap(old, m) >= 5. and old.y > hand.y + 10., "原星尖已缺，缺口高于手掌", old)
	return true


func _one(choice: String, capture := false) -> bool:
	var id: int = sim.selected
	var before: Array = _view()
	var eye: Transform3D = game.camera.transform
	var pos: Vector2 = sim.actor().p
	var count := _entries().size()
	if not await _open(TABLE):return false
	ui.motion_off = choice == "爆米花"
	if capture:
		_advance(5)
		await _frame("01_menu")
		if not await _two_fingers(choice):return false
	elif not await tap_exact(choice):return false
	await _sample(8, capture)
	if not check(ui.page == "" and game.touch_walk.enabled and snack.who == id and snack.item == choice
			and sim.actor().tasks.is_empty() and _entries().size() == count + 1
			and _entries().back().who == [id] and _entries().back().detail == "在窗边吃了" + choice + "。",
			"本人拿到 " + choice + "，日记只记一次且已交还操作", _entries()):return false
	if capture:await _frame("02_take")
	var model: Node3D = game.art.models[id]
	var held: Node3D = snack.food
	var start: Vector3 = model.parts.right_hand.global_position
	if not _contact(choice, false):return false
	await _sample(4, capture)
	if choice == STAR and not _star_step("整块星星饼", "bite", true, 0):return false
	await _sample(4, capture)
	if choice == STAR and not _star_step("一口星星饼", "munch", false):return false
	await _sample(4, capture)
	if capture:await _frame("03_bite")
	if not _contact(choice, true):return false
	if not check(model.parts.right_hand.global_position.y > start.y + .015, "拿到后举爪送入口"):return false
	if choice == STAR and not _star_step("一口星星饼", "bite", true, 1):return false
	await _sample(4, capture)
	if choice == STAR and not _star_step("两口星星饼", "chew", false):return false
	await _sample(3, capture)
	if choice == STAR and not _star_step("两口星星饼", "bite", true):return false
	await _sample(2, capture)
	if choice == STAR and not _star_step("最后一小口", "munch", true):return false
	await _sample(3, capture)
	if capture:await _frame("04_done")
	check(is_same(held, snack.food), "全程使用同一件手持物")
	if not check(not snack.food.visible and model.ink.cel == "beam"
			and model.to_local(model.parts.right_hand.global_position).x > 52.
			and model.to_local(model.parts.left_hand.global_position).x < -52.,
			"咽下后双爪松开回到身侧、笑脸仍在"):return false
	await _sample(3, capture)
	check(snack.who == id and is_equal_approx(snack.age, 1.75), "第 35 帧仍在收尾")
	await _sample(1, capture)
	check(_off(), "36 帧内已结束")
	_advance(10)
	await settle()
	check(not is_instance_valid(held), "收尾回收手持物")
	ui.motion_off = true
	print("RESTORE ", id, " ", choice, " view=", _view(), " eye_delta=", game.camera.position.distance_to(eye.origin))
	return check(_off() and _view() == before and game.camera.transform.is_equal_approx(eye)
			and sim.actor().p == pos and sim.actor().tasks.is_empty() and _entries().size() == count + 1
			and sim.bag.dump() == stock and film.step == Film.Step.CLOSED and not game.skiing.visible,
			"回原取景、站位、任务与库存 " + choice, before)


# 在模型局部测量实际网格。Batch4 的圆角砖在 town.gdshader 顶点阶段按半边长收边，
# 对其用烘焙实例的六个面作为外包络，其他部件直接取 Blender 网格顶点。
func _gap(p: Vector3, model: Node3D) -> float:
	var obj: Node3D = snack.food
	var rel := model.global_transform.affine_inverse() * obj.global_transform
	var best := INF
	if obj is MeshInstance3D:
		for v in obj.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			best = minf(best, p.distance_to(rel * v))
		return best
	for b: MultiMeshInstance3D in obj.get_children():
		var data := b.multimesh.get_buffer()
		var vertices: PackedVector3Array = b.multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for n in b.multimesh.instance_count:
			var k := n * 16
			var basis := Basis(Vector3(data[k], data[k+4], data[k+8]),
				Vector3(data[k+1], data[k+5], data[k+9]), Vector3(data[k+2], data[k+6], data[k+10]))
			var at := rel * Transform3D(basis, Vector3(data[k+3], data[k+7], data[k+11]))
			if b.name == "Base":
				var q := at.affine_inverse() * p
				best = minf(best, p.distance_to(at * q.clampf(-.5, .5)))
			else:
				for v in vertices:best = minf(best, p.distance_to(at * v))
	return best


func _mouth(m: Node3D) -> Vector3:
	return m.to_local(m.root_joint.to_global(Vector3(0,-28,61)) if sim.selected == TINY else m.parts.head.to_global(Vector3(0,-28,84)))


func _contact(choice: String, bite: bool) -> bool:
	var id: int = sim.selected
	var m: Node3D = game.art.models[id]
	var food: Node3D = snack.food
	if not check(is_instance_valid(food) and m.is_visible_in_tree() and food.is_visible_in_tree(), "本人和实物可见"):return false
	if choice == STAR:
		check(food is MeshInstance3D and food.name == "Cookie", "原星饼")
	else:
		var rows := {"小蛋糕":[2,2,"cb2729"],"水果":[2,1,"b42c31"],"爆米花":[13,0,"df954d"]}
		var spec: Array = rows[choice]
		var mm: MultiMesh = food.get_node("Topping").multimesh
		var data := mm.get_buffer()
		check(mm.instance_count == spec[0] and (food.get_node("Base").multimesh.instance_count if food.has_node("Base") else 0) == spec[1]
			and Color(data[12], data[13], data[14]).to_html(false) == spec[2], "烘焙部件和首件色号 " + choice)
	var mouth := _mouth(m)
	var particle := m.to_local(food.global_position)
	var lip := _gap(mouth, m)
	var hand_gap := 0.
	for key in ["left_hand", "right_hand"]:
		var paw: Node3D = m.parts[key]
		var hand := m.to_local(paw.global_position)
		var gap := _gap(hand, m)
		hand_gap = maxf(hand_gap, gap)
		check(hand.z > 30. and hand.z < 65. and absf(hand.x) < 32., "手在身前、没有拉长 " + key, hand)
		# 和 snow_eve_contacts 一样，躯干网格必须有点落在爪子包络里。
		var body: MeshInstance3D = (m.root_joint if id == TINY else m.parts.body).get_child(0)
		var tip: MeshInstance3D = paw.get_child(0)
		var box := tip.mesh.get_aabb()
		var rel := tip.global_transform.affine_inverse() * body.global_transform
		var closest := INF
		for v in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			closest = minf(closest, ((rel * v - box.get_center()) / (box.size * .5)).length())
			if closest < .92: break
		check(closest <= 1., "手与躯干连接 " + key, closest)
		var pixel: Vector2 = game.camera.unproject_position(paw.global_position)
		check(root.get_visible_rect().has_point(pixel), "手在镜内 " + key, pixel)
	print("GRIP ", id, " ", choice, " bite=", bite, " palm=", m.to_local(m.parts.right_hand.global_position),
		" prop=", particle, " lip=", mouth, " gaps=", Vector2(hand_gap,lip))
	check(hand_gap <= 13., "两爪到点心均在爪半径内", hand_gap)
	check(lip <= 5. if bite else lip >= 8., "嘴接触" if bite else "未提前入口", lip)
	return true


func _reduced() -> bool:
	var prior := _entries().duplicate(true)
	var before := _view()
	ui.motion_off = true
	if not await _open(TABLE) or not await tap_exact(STAR):return false
	var held: Node3D = snack.food
	await _sample(8, false)
	if not _contact(STAR, false):return false
	await _sample(4, false)
	if not _star_step("整块星星饼", "bite", true, 0):return false
	await _sample(8, false)
	if not _star_step("两口星星饼", "chew", false):return false
	var still := held.transform
	await _sample(4, false)
	check(held.transform.is_equal_approx(still), "减动时缺口定格不翻转")
	await _sample(4, false)
	if not _star_step("最后一小口", "munch", true):return false
	await _sample(4, false)
	check(not held.visible and game.art.models[sim.selected].ink.cel == "beam", "减动收尾空手笑")
	_advance(4)
	await settle()
	return check(_off() and not is_instance_valid(held) and _view() == before and _entries() == prior
			and sim.bag.dump() == stock, "减动回收，原取景与账目不变")


func _interrupt() -> bool:
	var prior := _entries().duplicate(true)
	if not await _open(TABLE) or not await tap_exact(STAR):return false
	_advance(7)
	if not check(snack.who == 0 and snack.food.visible and _entries() == prior, "同日同人重复吃不补日记"):return false
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_advance(2)
	if not check(_off() and _entries() == prior, "后台回来不续旧动作"):return false
	if not await _open(TABLE) or not await tap_exact(STAR):return false
	_advance(6)
	if not await _open(TABLE) or not check(snack.who < 0 and snack.food == null, "表演中重新开台即撤"):return false
	if not check(sim.queue(0, 1, sim.actor().p, "等朋友", "日常", "", 1.), "临时插入真实行程"):return false
	var job: Dictionary = sim.actor().tasks[0]
	if not await tap_exact(STAR):return false
	_advance(2)
	if not check(snack.who < 0 and is_same(sim.actor().tasks[0], job) and _entries() == prior, "忙时不抢行程"):return false
	_advance(24)
	if not await _open(TABLE) or not await tap_exact(STAR):return false
	_advance(6)
	if not await _change(TINY) or not await _change(0):return false
	if not await _open(TABLE) or not await tap_exact(STAR):return false
	_advance(6)
	game.orbit_drag(Vector2(-11., 5.), true)
	_advance(2)
	if not check(_off() and _entries() == prior, "手动调镜随时退出"):return false
	if not await _open(TABLE) or not await tap_exact(STAR):return false
	_advance(6)
	var held: Node3D = snack.food
	var stick = game.touch_walk.view
	var start: Vector2 = sim.actor().p
	var point: Vector2 = stick.stick_center + Vector2.UP.rotated(game.yaw) * stick.stick_radius * .82
	send_pointer(point, true, 5)
	_advance(2)
	check(_off() and sim.actor().moving and sim.manual and start.distance_to(sim.actor().p) > .05, "持物时摇杆立即接管")
	check(not is_instance_valid(held) or (not held.visible and held.is_queued_for_deletion()), "移动立即撤下手持物")
	_advance(8)
	send_pointer(point, false, 5)
	_advance(4)
	await settle()
	check(not is_instance_valid(held), "移动打断后回收手持物")
	return check(_off() and game.near_name != TABLE and not sim.manual and _entries() == prior, "走出范围不补记账")


func _route() -> bool:
	if not await _prepare():return false
	snack = game.lounge.snack
	stock = sim.bag.dump().duplicate(true)
	if not await _walk(Vector2(8., 10.31), TABLE):return false
	# 玩家已有的偏转和俯仰，沿用当前生活相机输入接口。
	game.orbit_drag(Vector2(27., 19.), true)
	_advance(4)
	if not await _miss():return false
	game.pinch_zoom(.01)
	_advance(5)
	check(game.distance == 1.35, "玩家最短镜臂")
	for choice in [STAR, "小蛋糕", "水果", "爆米花"]:
		if not await _one(choice, choice == STAR):return false
	if not await _reduced():return false
	if not await _interrupt() or not await _change(TINY):return false
	if not await _walk(Vector2(11.18, 11.62), TABLE):return false
	game.pinch_zoom(100.)
	_advance(5)
	check(game.distance == 26., "玩家最长镜臂")
	for choice in [STAR, "小蛋糕", "水果", "爆米花"]:
		if not await _one(choice):return false
	if not await _change(1) or not await _walk(Vector2(9.6, 10.31), TABLE):return false
	if not await _one(STAR):return false
	check(walks == 3, "三位角色从厨房走到台前与侧面")
	var copy = sim.get_script().new(game.district.get_meta("paths"))
	return check(sim.save_at(SLOT) and copy.read_at(SLOT) and copy.days.diary.pages == sim.days.diary.pages
		and copy.bag.dump() == stock and _entries().size() == 9 and _lines().is_empty() and sim.teams == groups
		and is_same(sim.people[3].tasks[0], busy) and film.viewers.is_empty(), "旧路径读档，未动其他任务、观影、背包和分队")


func run() -> void:
	check(await _route(), "零食台触屏全程")
	check(clip_frames == (36 if rendered and "--snack-clip" in OS.get_cmdline_user_args() else 0), "可选连续帧完整")
	check(moments == 4 and prints == (4 if rendered else 0), "四帧对照完整")
	await end_home()
	print("SNOW_SNACK_WALK ", checks, " checks, ", failed, " failures, ", walks, " walks, ",
		taps, " taps, ", swipes, " swipes, ", moments, " moments, ", prints, " PNG")
	quit(int(failed > 0))
