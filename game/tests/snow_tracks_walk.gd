extends "res://tests/family_touch_driver.gd"
## N13。正式日常厨房开局，整队走出家门。视口触摸派发所有选择、行走和转镜。
## --free-life --isolated --touch-preview，无头默认 960×720，--compact 为 1440×648。
## --tracks-clip 在首次相认的原有 4 + 4 + 32 步逐帧取证，不另走一趟。
const Tracks = preload("res://snow_street/family_tracks.gd")
const SLOT := "user://tracks-walk.daily.cfg"
const DUE_SLOT := "user://tracks-due.daily.cfg"
const START := "听听院门里的脚步声"
const PHOTO := "找到啦，一起拍照"
const FOUND := "找到你啦"
const GROUPS := [[0, 2, 3, 4], [1]]
const APPROACH := Vector2(7.46, 18.53)
const MEET := Vector2(6.97, 17.08)
const SIDE := 2.26
const SECOND_SIDE := -1.09
const CLIP_FPS := 20
var clipping := false
var clip_frames := 0
var clip_steps := 0
var _clip_start := 0.
var _clip_event: Dictionary
var _paws := [[], []]
var _paw_gaps: Array[float] = []
var _root_gaps: Array[float] = []
var trail: Tracks
var marks := 0
var views := 0
var walks := 0
var finishes := 0
var repeat_walk := false
var _surfaces := {}
var _obstacles := []
var _corridor: AABB
var _approach_axis: Vector3
var _approach_gap := 0.
var _other_side := false
var _due_view: Vector3


func settle(count := 3) -> void:
	await super.settle(count)
	# 实拍用正常动作幅度，翻页时等实际退场结束再派下一指。
	if is_instance_valid(ui) and ui.page_motion and ui.page_motion.is_running():
		await ui.page_motion.finished


func _advance(count := 1) -> void:
	for i in count: game._process(.05)


func _lines() -> Array:
	var book: Dictionary = sim.days.diary.pages.get(Diary.day(sim), {})
	return book.get("lines", []).filter(func(row): return row.kind == Tracks.TITLE)


func _prepare() -> bool:
	if not check(touch, "必须启用 --touch-preview"): return false
	if not rendered:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.size = Vector2i(1440, 648) if "--compact" in OS.get_cmdline_user_args() else Vector2i(960, 720)
	AudioServer.set_bus_mute(0, true)
	game = Life.instantiate()
	if not check(change_scene_to_node(game) == OK, "进入 life.tscn"): return false
	await settle(4)
	game.set_process(false)
	game.music.enabled = false
	game.chatter.enabled = false
	game.eve.audio = false
	sim = game.sim
	ui = game.ui
	repeat_walk = not rendered and "--repeat-walk" in OS.get_cmdline_user_args()
	clipping = "--tracks-clip" in OS.get_cmdline_user_args()
	ui.motion_off = not rendered and not repeat_walk and not clipping
	trail = game.tracks
	game.tale.begin_daily()
	if not check(sim.save_at(SLOT) and sim.read_at(SLOT), "日常初始档独立往返"): return false
	game.resume_loaded()
	_advance(3)
	await settle(3)
	print("START ", root.size, " canvas=", root.get_visible_rect(), " kitchen=", locations_snapshot())
	return check(ui.phone and game.touch_walk.enabled and sim.days.daily_home() and sim.selected == 0
		and sim.actor().zone == 1 and sim.team(0).size() == 5 and sim.days.photos.is_empty()
		and _lines().is_empty() and not sim.done.has(Tracks.STAMP), "厨房出发，无既往记录")


func _open(page: String) -> bool:
	if not check(game._page_clear() and not ui.expanded, "从街面打开 " + page, ui.page): return false
	if not await click_control(ui.compact, "菜单"): return false
	if not check(ui.expanded and ui.drawer.drawer.visible, "展开抽屉"): return false
	if not await click_control(ui.tools[ui.PAGES.find(page)], page): return false
	taps += 2
	return check(ui.page == page and not ui.expanded, "打开 " + page, ui.page)


func _sheet() -> bool:
	if not await _open("生活") or not await tap_exact("小家的日常"): return false
	if not await tap_exact("出游") or not await tap_exact(Tracks.TITLE): return false
	_advance()
	await settle(3)
	return check(ui.page == Tracks.TITLE and game.art.dots.all(func(d): return not d.visible)
		and _hidden(),
		"出游进入纸签，菜单下收起脚印", ui.page)


func _read(words: String) -> bool:
	for line: Label in ui.content.find_children("*", "Label", true, false):
		if not line.is_visible_in_tree() or words not in line.text: continue
		if not check(await scroll_to(line, words), "能滑到提示 " + words): return false
		print("READ ", line.text)
		return check(visible_rect(line).size.y >= line.size.y * .8, "读到提示 " + words)
	return check(false, "缺少提示 " + words, trail.message)


func _gate() -> bool:
	var group: Array = sim.team(sim.selected).duplicate()
	var before := locations_snapshot()
	if not await _open("出发") or not await tap_exact("街坊") or not await tap_exact("家门口"): return false
	if not check(ui.page == "" and group.all(func(i): return not sim.people[i].tasks.is_empty()), "点按派出本队"): return false
	var steps := 0
	for i in 420:
		_advance()
		if sim.actor().moving: steps += 1
		if group.all(func(j): return sim.people[j].tasks.is_empty() and not sim.people[j].moving): break
	await settle(3)
	print("GATE ", group, " steps=", steps, " from=", before, " to=", locations_snapshot())
	for i in 5:
		var person: Dictionary = sim.people[i]
		if i in group:
			check(person.zone == 0 and person.p.distance_to(Tracks.GATE) <= 2.65 and not person.moving
				and person.tasks.is_empty(), "走到家门口 " + sim.HEROES[i], person.p)
		else:
			check(before[i] == [person.zone, person.p], "另一队留在原地 " + sim.HEROES[i])
	return check(steps > 0 and sim.actor().p.distance_to(Tracks.GATE) < .05, "领队走到家门口")


func _leader(id: int) -> bool:
	if not await tap_exact("领队") or not await tap_exact(sim.HEROES[id]): return false
	return check(sim.selected == id and sim.teams == GROUPS, "更换领队，不改队形") and await tap_exact("同行")


func _toggle(enabled: bool) -> bool:
	if not await _leader(1) or not await tap_exact("自由活动"): return false
	var choice := find_exact("自由活动")
	if not check(sim.people[1].auto == enabled and not sim.people[0].auto and choice != null
			and ("已开启" if enabled else "未开启") in choice.get_node("Summary").text,
			"只切换伙伴自由活动 " + str(enabled)): return false
	if not await _leader(0) or not await button_at("收起"): return false
	_advance()
	return check(game._page_clear() and sim.selected == 0, "回原领队")


func _split() -> bool:
	if not await _sheet() or not await _read("分开走"): return false
	if not check(find_exact(START) == null, "同行状态不能开局"): return false
	if not await tap_exact("看看编队") or not await tap_exact(sim.HEROES[1]): return false
	if not check(sim.teams == GROUPS, "从同行页分出一位", sim.teams): return false
	if not await _toggle(true) or not await _sheet(): return false
	if not await _read("邀请一位空闲的独行伙伴"): return false
	if not check(sim.save_at(DUE_SLOT), "留存家门口已开启自由活动的独立测试档"): return false
	var prefs: Array = sim.people.map(func(p): return [p.auto, p.next_idle])
	var labels: Array = ui.content.find_children("*", "Label", true, false)
	if not check(labels.all(func(l): return sim.HEROES.all(func(name): return name not in l.text))
			and sim.people[1].auto, "邀请前只显示资格与操作，不透露姓名"): return false
	if not await tap_exact(START): return false
	_advance(20)
	if not check(trail.active() and trail.friend == 1 and _impressions() and sim.teams == GROUPS
			and sim.selected == 0 and sim.people.map(func(p): return [p.auto, p.next_idle]) == prefs,
			"一键邀请已开启自由活动的独行伙伴，实走留印，未改偏好或计时"): return false
	if not await _sheet() or not await tap_exact("结束寻找"): return false
	_advance()
	if not check(not trail.active() and sim.people.map(func(p): return [p.auto, p.next_idle]) == prefs
			and sim.teams == GROUPS and sim.selected == 0, "主动退出保留分队和偏好"): return false
	if not await _select_hero(1) or not await _gate() or not await _select_hero(0): return false
	if not await _open("编队"): return false
	return await _toggle(false)


func _start() -> bool:
	if not await _sheet() or not await tap_exact(START): return false
	return check(game._page_clear() and trail.active() and trail.finder == 0 and trail.friend == 1
		and trail.prints.is_empty() and trail.followed == 0 and trail.guess == -1 and trail.message == "",
		"开局只派出刚离队的伙伴，清空上次线索", sim.message)


func _hidden() -> bool:
	var snow := trail.snow
	if snow.mode != "" or not snow.visible_landings().is_empty() or not snow._fallback.is_empty(): return false
	for node in snow.receivers:
		if node.material_override != game.surface: return false
	return not RenderingServer.frame_pre_draw.is_connected(snow._sync)


func _on_snow(expected: Array[Transform3D]) -> bool:
	var snow := trail.snow
	var visible := snow.visible_landings()
	if snow.mode != "snow" or visible.is_empty() or visible != expected or not snow._fallback.is_empty(): return false
	if snow.receivers.size() != 2 or snow.skins.size() != 2 or not snow.grid or not snow.cells: return false
	for j in snow.receivers.size():
		var node: MultiMeshInstance3D = snow.receivers[j]
		var skin: ShaderMaterial = snow.skins[j]
		if not is_instance_valid(node) or not node.is_visible_in_tree() or not (node.layers & game.camera.cull_mask) \
				or not skin or node.material_override != skin or skin == game.surface: return false
		var mask: Vector4i = skin.get_shader_parameter("snow_mask")
		if mask == Vector4i.ZERO or mask != snow._mask(node, j == 0): return false
	for j in visible.size():
		var t := visible[j]
		var axis := t.basis.x.normalized()
		if not Vector4(t.origin.x, t.origin.z, axis.x, axis.z).is_equal_approx(snow.steps[j]): return false
	return true


func _impressions(allow_dots := false) -> bool:
	if not allow_dots and game.art.dots.any(func(d): return d.visible): return false
	var start := maxi(0, trail.followed - 3)
	var visible := trail.snow.visible_landings()
	if visible.size() != trail.prints.size() - start or not _on_snow(trail._landings.slice(start)): return false
	for local_index in visible.size():
		var i := start + local_index
		var t := visible[local_index]
		if not t.is_finite(): return false
		var p := trail.prints[i]
		var at := t.origin
		var foot := Vector2(at.x, at.z)
		if not Tracks.on_snow(sim, foot) or not sim.nav.clear(0, p, foot) or p.distance_to(foot) > .106 \
				or not is_equal_approx(at.y, sim.nav.ground(0, foot)): return false
		var step := (p - trail.prints[i - 1]).normalized() if i else p.direction_to(Tracks.FORK)
		var axis := t.basis.x.normalized()
		if Vector2(axis.x, axis.z).dot(step) < .999: return false
		if (foot - p).dot(Vector2(step.y, -step.x)) * (1. if i % 2 else -1.) < .10: return false
		if i > start:
			var gap := trail._landings[i - 1].origin.distance_to(at)
			if gap < .18 or gap > .79: return false
	return true


func _reunion_prints() -> bool:
	return not trail._reply.is_empty() and not trail.active() and trail._landings.is_empty() \
		and _on_snow(trail._reunion_view._landings)


func _view() -> Vector3:
	return Vector3(game.yaw, game.height_m, game.distance)


func _normal_path() -> bool:
	var dots: Array = game.art.dots.duplicate()
	var material: StandardMaterial3D = dots[0].material_override
	var color := material.albedo_color
	var mesh: Mesh = dots[0].mesh
	var origin: Vector2 = sim.actor().p
	var view := _view()
	for goal: Vector2 in [origin + Vector2(.95, 0.), origin]:
		if not check(sim.order(0, goal, "路标", false, "", "", 0., true), "寻踪中另点普通路标"): return false
		_advance()
		var p: Vector2 = sim.actor().p
		var used := 0
		for point: Vector2 in sim.actor().path:
			for j in range(1, ceili(p.distance_to(point) / .42) + 1):
				var at := p.move_toward(point, j * .42)
				var dot: MeshInstance3D = dots[used]
				if not check(dot.is_visible_in_tree() and dot.position.is_equal_approx(Vector3(at.x, sim.nav.ground(0, at) + .057, at.y)),
						"普通导航仍按 .42 米引路", dot.position): return false
				used += 1
			p = point
		if not check(used > 0 and dots == game.art.dots and dots.slice(used).all(func(d): return not d.visible)
				and dots.all(func(d): return d.mesh == mesh and d.material_override == material and d.material_override.albedo_color == color and d.get_child_count() == 0)
				and _impressions(true),
				"两条路同时可见，原指针、颜色、显隐及子节点不受寻踪影响"): return false
		for i in 24:
			_advance()
			if sim.actor().tasks.is_empty() and not sim.actor().moving: break
		if not check(sim.actor().p.distance_to(goal) < .04 and _impressions() and _view() == view,
				"普通路标走完只余真实脚印，镜头不动"): return false
	return true


func _abort() -> bool:
	if not await _start(): return false
	_advance(25)
	if not check(_impressions() and not trail.can_confirm(sim), "中途已留印，不能远程领奖"): return false
	if not await _camera(.41, -45.) or not _normal_path(): return false
	var view := _view()
	var old := trail.snow.visible_landings()
	if not await _sheet() or not await tap_exact("结束寻找"): return false
	_advance(4)
	if not check(not trail.active() and trail.prints.is_empty() and trail._landings.is_empty() and sim.teams == GROUPS and _lines().is_empty()
			and not old.is_empty() and _hidden() and _view() == view
			and game.art.dots.all(func(d): return not d.visible) and not sim.done.has(Tracks.STAMP)
			and sim.days.photos.is_empty() and game.touch_walk.enabled, "退出释放实物印，不结算、不改队、不重置玩家镜头"): return false
	return await _return_gate(false)


func _interruptions() -> bool:
	for reason in ["换人", "读档"]:
		if not await _start(): return false
		_advance(25)
		if not check(_impressions() and trail.active(), reason + "前有印"): return false
		var old := trail.snow.visible_landings()
		var p: Vector2 = sim.people[1].p
		if reason == "换人":
			var first := root.get_visible_rect().size * Vector2(.54, .4)
			var end := first + Vector2(55, 30)
			send_pointer(first, true, 6)
			_drag(6, first, end)
			if not check(game.orbit_left and game.pointing, "失焦前正在转镜"): return false
			var view := _view()
			game.notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
			game.notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN)
			_drag(6, end, first)
			send_pointer(first, false, 6)
			if not check(not game.pointing and not game.orbit_left and game.contact.fingers.is_empty()
					and _view() == view and _impressions(), "失焦清转镜触点，不丢脚印、不接受旧拖动"): return false
			if not await _select_hero(1): return false
			if not check(_view() == view, "换队不重置镜头"): return false
		else:
			if not check(sim.save_at(SLOT) and sim.read_at(SLOT), "半路用隔离日常档往返"): return false
			game.resume_loaded()
			_advance(3)
		await settle(2)
		if not check(not trail.active() and trail.prints.is_empty() and trail._landings.is_empty() and trail.guess == -1
				and not old.is_empty() and _hidden()
				and sim.people[1].p.distance_to(p) < .001 and sim.people[1].tasks.is_empty()
				and game.art.dots.all(func(d): return not d.visible) and not sim.done.has(Tracks.STAMP)
				and sim.teams == GROUPS and _lines().is_empty() and game.touch_walk.enabled,
				reason + "后原地散场，保留分队和操作"): return false
		if reason == "换人":
			if not await _gate() or not await _select_hero(0): return false
		elif not await _return_gate(false): return false
	return true


func _select_hero(id: int) -> bool:
	if not await click_control(ui.compact, "菜单") or not await click_control(ui.roster[id], sim.HEROES[id]): return false
	taps += 2
	_advance()
	return check(game._page_clear() and not ui.expanded and sim.selected == id, "头像换人 " + sim.HEROES[id])


func _return_gate(both: bool) -> bool:
	if not await _select_hero(1) or not await _gate() or not await _select_hero(0): return false
	if both and not await _gate(): return false
	return check(sim.teams == GROUPS and not sim.people[1].auto, "原四加一编队各自走回起点")


func _drag(id: int, from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = to
	event.relative = to - from
	root.push_input(event, true)


func _camera(angle: float, lift := 0.) -> bool:
	# 正常单指拖镜。第一段超过触控死区，其余帧只移动同一指。
	var origin: Vector2 = sim.actor().p
	var delta := Vector2((game.yaw - angle) / .007, lift)
	var first := root.get_visible_rect().size * Vector2(.54, .4)
	var last := first + delta
	if not check(root.get_visible_rect().has_point(last) and game.touch_walk.enabled, "转镜触点可用", last): return false
	send_pointer(first, true, 6)
	_drag(6, first, last)
	send_pointer(last, false, 6)
	await stage_view()
	return check(absf(game.yaw - angle) < .002 and sim.actor().p == origin, "单指转镜不移步", [game.yaw, angle])


func _pinch(closer: bool, span := 160) -> bool:
	var before: float = game.distance
	var here := locations_snapshot()
	var anchor := root.get_visible_rect().size * Vector2(.39, .36)
	var start := anchor + Vector2(span if closer else 260, 0)
	var finish := anchor + Vector2(260 if closer else span, 0)
	send_pointer(anchor, true, 4)
	send_pointer(start, true, 5)
	_drag(5, start, finish)
	send_pointer(finish, false, 5)
	send_pointer(anchor, false, 4)
	await stage_view()
	return check((game.distance < before * .75 if closer else game.distance > before * 1.4)
		and locations_snapshot() == here and not game.pointing and game.contact.fingers.is_empty(),
		"双指拉近" if closer else "双指退回全景", [before, game.distance])


func _closer() -> bool:
	_advance()
	return await _pinch(true) and check(trail.can_confirm(sim) and (game.photo_subjects() & 3) == 3,
		"收纸签后双指拉近，两位仍然入镜", [game.distance, game.photo_subjects()])


# 只读当前帧。先用局部包围盒粗筛，再查实际三角面，不能把围栏中间的空隙算成遮挡。
func _obstacles_in_view() -> void:
	_obstacles.clear()
	_corridor = AABB(game.camera.get_camera_transform().origin, Vector3.ZERO)
	for id in 2: _corridor = _corridor.expand(sim.at(id))
	for t in trail.snow.visible_landings(): _corridor = _corridor.expand(t.origin)
	_corridor = _corridor.grow(1.35)
	for node: GeometryInstance3D in game.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or not (node.layers & game.camera.cull_mask) \
				or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
				or game.camera.is_ancestor_of(node): continue
		if node is MeshInstance3D and node.mesh:
			_add_surface(node, node.mesh, node.global_transform)
		elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
			var mm: MultiMesh = node.multimesh
			var n := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			# 4.8 无头的逐实例 getter 可能只回单位矩阵，按实际缓冲的三行仿射变换取样。
			var raw := mm.buffer
			var stride := 12 + 4 * (int(mm.use_colors) + int(mm.use_custom_data))
			# Dummy 不保留逐个 set_instance_transform 写入的灯晕。沿用 stage._make_glints
			# 的街区灯点和原网格做同一条射线检查。实拍始终读取渲染后端的实例缓冲。
			if node == game.glints:
				print("GLINTS ", node.get_path(), " visible=", n, " buffer=", raw.size(),
					" aabb=", mm.mesh.get_aabb(), " eye=", game.camera.get_camera_transform().origin)
				if raw.is_empty() and not rendered:
					var points: PackedVector4Array = game.district.get_meta("bulbs", PackedVector4Array())
					if not check(points.size() == mm.instance_count and n > 0, "灯点与灯晕实例一一对应"): continue
					for i in n:
						var p := points[i]
						_add_surface(node, mm.mesh, node.global_transform.translated_local(Vector3(p.x, p.y, p.z)))
					continue
			# 其他无缓冲的动态特效仍留给实拍核对。
			if raw.is_empty() and not rendered: continue
			if mm.transform_format != MultiMesh.TRANSFORM_3D or raw.size() != stride * mm.instance_count:
				check(false, "读取可见批次变换", node.get_path())
				continue
			for i in n:
				var j := i * stride
				var local := Transform3D(Vector3(raw[j], raw[j+4], raw[j+8]),
					Vector3(raw[j+1], raw[j+5], raw[j+9]), Vector3(raw[j+2], raw[j+6], raw[j+10]),
					Vector3(raw[j+3], raw[j+7], raw[j+11]))
				_add_surface(node, mm.mesh, node.global_transform * local, i)


func _add_surface(node: Node3D, mesh: Mesh, pose: Transform3D, instance := -1) -> void:
	if pose.basis.determinant() == 0.: return
	var box := mesh.get_aabb()
	# town.gdshader 的圆角块把角点编码成 ±2。用着色后 ±0.5 的外包络保守排障。
	var rounded := node is MultiMeshInstance3D and box.size.is_equal_approx(Vector3.ONE * 4.)
	if rounded: box = AABB(-Vector3.ONE * .5, Vector3.ONE)
	if (pose * box).intersects(_corridor):
		_obstacles.append([node, mesh, pose.affine_inverse(), box, rounded, instance])


# 脚心沿铅垂线取所有已绑定且掩码开启的实例中的最高交点。裸石没有承接面。
func _snow_top(at: Vector3) -> Vector3:
	var top := -INF
	for item in _obstacles:
		if not item[0] is MultiMeshInstance3D: continue
		var batch := trail.snow.receivers.find(item[0])
		var index: int = item[5]
		if batch < 0 or index < 0: continue
		var mask: Vector4i = trail.snow.skins[batch].get_shader_parameter("snow_mask")
		if not (mask[index >> 5] & (1 << (index & 31))): continue
		var inv: Transform3D = item[2]
		var a := inv * (at + Vector3.UP)
		var b := inv * (at + Vector3.DOWN)
		var hit: Variant = item[3].intersects_segment(a, b)
		if hit == null: continue
		if not item[4]:
			var mesh: Mesh = item[1]
			if not _surfaces.has(mesh): _surfaces[mesh] = mesh.generate_triangle_mesh()
			var shape: TriangleMesh = _surfaces[mesh]
			if not shape: continue
			var face := shape.intersect_segment(a, b)
			if face.is_empty(): continue
			hit = face.position
		var world: Vector3 = inv.affine_inverse() * (hit as Vector3)
		top = maxf(top, world.y)
	return Vector3(at.x, top, at.z)


func _clear_ray(target: Vector3, own: Node3D = null) -> bool:
	var eye: Vector3 = game.camera.get_camera_transform().origin
	for item in _obstacles:
		var node: Node3D = item[0]
		if own and (node == own or own.is_ancestor_of(node)): continue
		var inv: Transform3D = item[2]
		var a := inv * eye
		var b := inv * target
		if item[3].intersects_segment(a, b) == null: continue
		if item[4]: return false
		var mesh: Mesh = item[1]
		if not _surfaces.has(mesh): _surfaces[mesh] = mesh.generate_triangle_mesh()
		var shape: TriangleMesh = _surfaces[mesh]
		if shape and not shape.intersect_segment(a, b).is_empty():
			print("OCC ", node.get_path(), " -> ", own.name if own else "雪印", " ", target,
				" instance=", inv.affine_inverse().origin, " glint=", node == game.glints)
			return false
	return true


# 相册只判断是否入镜，朝背面也可能取到人物编号。用头部实际前轴另查侧脸。
func _profiles(reverse := false) -> bool:
	var camera: Camera3D = game.camera
	var eye := camera.get_camera_transform().origin
	var frame := root.get_visible_rect()
	var faces := PackedVector2Array()
	var heights := PackedFloat32Array()
	var fronts := PackedFloat32Array()
	for id in 5:
		var model: Node3D = game.art.models[id]
		var joint: Node3D = model.root_joint if id == 4 else model.parts.head
		var at := joint.to_global(Vector3.UP * (10. if id == 4 else -6.))
		var top := camera.unproject_position(joint.to_global(Vector3.UP * 85.))
		var feet := camera.unproject_position(sim.at(id))
		var axis := joint.global_basis.z.normalized()
		faces.append(camera.unproject_position(at))
		heights.append(feet.y - top.y)
		fronts.append(axis.dot(at.direction_to(eye)))
		if id >= 2: continue
		var minimum: float = [.10, .06, .14, .17][marks - 1]
		if not check(model.is_visible_in_tree() and frame.has_point(top) and frame.has_point(feet)
				and heights[id] >= minimum * frame.size.y and _clear_ray(at, model),
				"头脚在画内，脸前无遮挡 " + sim.HEROES[id], [top, feet, heights[id]]): return false
		if marks == 4:
			var near_left := (id == 0) != reverse
			var hand: Node3D = model.parts.left_hand if near_left else model.parts.right_hand
			var local := model.to_local(hand.global_position)
			print("PAIR ", sim.HEROES[id], " hand=", local)
			if not check(hand.is_visible_in_tree() and local.y > 47. and local.z > 15.
					and camera.is_position_in_frustum(hand.global_position) and _clear_ray(hand.global_position, hand)
					and axis.dot(model.global_basis.z.normalized()) > .90,
					"近侧爪抬起前伸且未被头身挡住，仍向着伙伴 " + sim.HEROES[id], local): return false
	print("PAIR ", marks, " centers=", faces, " height=", heights, " front=", fronts)
	if marks == 1:
		return check((game.photo_subjects() & 3) == 3 and fronts[1] < 0.,
			"反例：留印时背向镜头，合影编号齐全仍不能认作正侧脸")
	if marks == 2: return true
	var gap: float = sim.actor().p.distance_to(sim.people[1].p)
	print("SPACING ", gap, " behind=", sim.actor().p.distance_to(sim.people[2].p),
		" pair_px=", absf(faces[0].x - faces[1].x), " behind_px=", absf(faces[0].x - faces[2].x))
	if marks == 3:
		_approach_axis = camera.global_basis.z
		_approach_gap = gap
		var chase: Vector2 = sim.actor().p.direction_to(sim.people[1].p)
		var lead: Vector3 = game.art.models[0].global_basis.z.normalized()
		var ahead: Vector3 = game.art.models[1].global_basis.z.normalized()
		if not check(Vector2(lead.x, lead.z).dot(chase) > .9 and Vector2(ahead.x, ahead.z).dot(chase) > .8,
				"Nobi 正朝 Bobo 走，Bobo 仍背对 Nobi", [lead, ahead, chase]): return false
	elif not check(_approach_gap - gap > .5 and gap > 1. and _facing_each_other(),
			"又走近半米，两人互看，仍有举爪空间", [_approach_gap, gap]): return false
	var threshold := .24 if marks == 3 else .30
	if reverse:
		if not check(_approach_axis.dot(camera.global_basis.z) < -.8 and faces[1].x < faces[0].x
				and fronts[0] > threshold and fronts[1] > threshold, "从另一侧看，左 Bobo 右 Nobi 都露侧脸", fronts): return false
	elif not check(_approach_axis.dot(camera.global_basis.z) > .995 and faces[0].x < faces[1].x
			and fronts[0] > threshold and fronts[1] > threshold, "同方向左 Nobi 右 Bobo，都能看见侧脸", fronts): return false
	for j in range(2, 5):
		var back: Vector2 = sim.people[j].p - sim.actor().p
		if not check(back.dot(sim.people[1].p.direction_to(sim.actor().p)) > .95
				and (marks == 3 or back.length() > gap + .15)
				and (faces[j].x > faces[0].x if reverse else faces[j].x < faces[0].x)
				and game.art.moments.frame(game, j).is_empty(),
				"三位留在来路一侧，不参与举爪 " + sim.HEROES[j], back): return false
	for id in 2:
		for j in range(id + 1, 5):
			if not frame.has_point(faces[j]): continue
			if not check(absf(faces[id].x - faces[j].x) > .48 * (heights[id] + heights[j]),
					"主角与其他人横向分开", [id, j, faces]): return false
	return true


func _frame(tag: String, minimum: int, reverse := false) -> bool:
	var view := _view()
	var here := locations_snapshot()
	# 连拍的第八步已在当前机位绘制相认帧，不插入 stage_view 的六次更新。
	if not (clipping and marks == 3): await stage_view()
	ui.hide()
	var log_visible: bool = game.story_log.visible
	game.story_log.hide()
	await settle(2)
	if not reverse: marks += 1
	_obstacles_in_view()
	var count := 0
	var impressions := 0
	var sight := []
	var widths := PackedFloat32Array()
	var tops := []
	for dot in game.art.dots:
		if dot.is_visible_in_tree() and game.camera.is_position_in_frustum(dot.global_position): count += 1
	var visible := trail.snow.visible_landings()
	var start := maxi(0, trail.followed - 3) if trail._reply.is_empty() else 0
	var blocked_last := false
	for local_index in visible.size():
		var i := start + local_index
		var t := visible[local_index]
		var surface := _snow_top(t.origin)
		tops.append(snappedf(surface.y, .001) if surface.is_finite() else null)
		if not surface.is_finite() or not game.camera.is_position_in_frustum(surface): continue
		var arm := t.basis.x.normalized() * .161
		var a: Vector2 = game.camera.unproject_position(surface - arm)
		var b: Vector2 = game.camera.unproject_position(surface + arm)
		widths.append(a.distance_to(b))
		# 仅抬高射线终点消除共面误差，不跳过承接批次或街区里的任何遮挡物。
		var clear := _clear_ray(surface + Vector3.UP * .0005)
		if marks == 3 and i == trail.prints.size() - 1: blocked_last = not clear
		if widths[-1] >= root.get_visible_rect().size.y * .018 and clear: sight.append(i)
		impressions += 1
	var mask: int = game.photo_subjects()
	var readable := _profiles(reverse)
	print("SNOW start=", start, " mode=", trail.snow.mode, " tops=", tops)
	print("VIS ", marks, " ", sight, " mesh=", _obstacles.size(), " shapes=", _surfaces.size())
	if marks == 2:
		var fork := trail.prints.find(Tracks.FORK)
		readable = check(fork - 1 in sight and fork in sight and fork + 1 in sight and fork + 4 in sight,
			"能沿着可见的印从门道读到灯间转折", sight) and readable
	if marks == 3:
		readable = check(blocked_last and impressions > sight.size() and trail.prints.size() - 1 not in sight,
			"反例：伙伴踩住的最后一印虽在视锥内，不能算作可见", sight) and readable
	print("ANGLE " if reverse else "MARK %d " % marks, tag, " p=", sim.actor().p, " other=", sim.people[1].p,
		" camera=", game.camera.position, " yaw=", game.yaw, " in_frustum=", count, " mask=", mask,
		" impressions=", impressions, " projected_px=", widths, " team=", locations_snapshot())
	var ok := check(not ui.visible and not game.story_log.visible and AudioServer.is_bus_mute(0)
		and not game.music.enabled and not game.chatter.enabled and not game.eve.audio
		and _view() == view and locations_snapshot() == here and count == 0 and readable
		and sight.size() >= minimum and (impressions >= minimum and _impressions() if minimum > 0 else _reunion_prints())
		and (mask & 1) == 1 and (marks == 2 or (mask & 3) == 3), "关字静音，镜头内有目标 " + tag, [count, mask])
	if rendered and ok:
		await shot("tracks-angle" if reverse else "tracks-%02d" % marks)
		if not reverse: views += 1
	game.story_log.visible = log_visible
	ui.show()
	return ok


func _leave_prints(first: bool) -> bool:
	var origin: Vector2 = sim.actor().p
	var prev: Vector2 = sim.people[1].p
	var steps := 0
	var max_gap := 0.
	var valid := true
	for i in 180:
		var n := trail.prints.size()
		_advance()
		var now: Vector2 = sim.people[1].p
		if prev != now:
			steps += 1
			valid = valid and sim.nav.clear(0, prev, now) and prev.distance_to(now) <= Tracks.STEP * .05 + .0002
		prev = now
		if not trail.active(): return check(false, "途中意外散场", now)
		if trail.prints.size() != n:
			valid = valid and trail.prints.size() == n + 1 and trail.prints[n] == now and Tracks.on_snow(sim, now)
			if n > 0:
				valid = valid and sim.nav.clear(0, trail.prints[n-1], now)
				max_gap = maxf(max_gap, now.distance_to(trail.prints[n-1]))
		if not trail.prints.is_empty(): valid = valid and _impressions()
		if first and marks == 0 and now.y <= 18.43 and now.y > Tracks.FORK.y:
			if not check(sim.people[1].moving and not sim.actor().moving and not trail.prints.has(Tracks.FORK)
					and now.distance_to(origin) > 2.8, "一人已经走远，领队停在门外，脚印还没到岔口"): return false
			# 从门灯侧后方看过门道，少拉近一点，4:3 里也给右侧的 Bobo 留出画边。
			if not await _pinch(true, 184) or not await _frame("留印", 5) or not await _pinch(false, 184): return false
		if now == Tracks.HIDE: break
	_advance(2)
	print("PRINTS steps=", steps, " prints=", trail.prints.size(), " max_gap=", max_gap, " followed=", trail.followed)
	return check(valid and steps > 60 and max_gap < .75 and trail.prints.size() >= 16 and Tracks.FORK in trail.prints
		and trail.prints[-1] == Tracks.HIDE and sim.actor().p == origin and not trail.can_confirm(sim),
		"每印来自实走，雪地连续，蹄印朝向、交替、间距和落脚同步", prev)


func _walk(goal: Vector2, label: String, capture := false) -> bool:
	_advance() # 收起纸签的下一帧更新摇杆命中区域。
	var stick = game.touch_walk.view
	var center: Vector2 = stick.stick_center
	var finger := center
	var start: Vector2 = sim.actor().p
	if not check(game.touch_walk.enabled and root.get_visible_rect().has_point(center), "摇杆可用 " + label): return false
	send_pointer(center, true, 5)
	var steps := 0
	var valid := true
	while steps < 96 and sim.actor().p.distance_to(goal) > .035:
		var before: Vector2 = sim.actor().p
		var d := goal - before
		var power := clampf(d.length() / (.05 * 2.75), .1, .90 if goal == MEET else .96)
		var next: Vector2 = center + d.normalized().rotated(game.yaw) * stick.stick_radius * (.12 + .88 * power)
		_drag(5, finger, next)
		finger = next
		_advance()
		steps += 1
		valid = valid and sim.nav.clear(0, before, sim.actor().p) and before.distance_to(sim.actor().p) < .139 and _impressions()
		if capture and marks == 1 and sim.actor().p.y <= Tracks.FORK.y + 1.8:
			var fork := trail.prints.find(Tracks.FORK)
			if not check(sim.actor().moving and fork >= trail.followed and fork + 6 < trail.prints.size()
					and trail.prints[fork - 1].y > Tracks.FORK.y and trail.prints[fork + 1].x < Tracks.FORK.x,
					"还没选路，入院和灯间的印迹同时保留"): return false
			if not await _frame("辨路", 6): return false
		elif capture and marks == 2 and label == "追上伙伴" and sim.actor().p.distance_to(Tracks.HIDE) < 1.72:
			if not check(sim.actor().moving and not trail.can_confirm(sim) and not sim.people[1].moving
					and sim.actor().p.distance_to(Tracks.HIDE) > Tracks.REACH, "还差一步，伙伴尚未回身"): return false
			if not await _frame("追上", 2): return false
	send_pointer(finger, false, 5)
	_advance(3)
	await settle(2)
	walks += 1
	print("WALK ", label, " steps=", steps, " from=", start, " to=", sim.actor().p, " followed=", trail.followed)
	return check(valid and steps > 0 and steps < 96 and sim.actor().p.distance_to(goal) <= .04
		and not sim.manual and not sim.actor().moving and sim.actor().tasks.is_empty() and trail.active(),
		"摇杆逐步到达 " + label, [sim.actor().p, sim.message])


func _pause_at_fork() -> bool:
	var at: Vector2 = sim.actor().p
	var progress := trail.followed
	var view = game.touch_walk.view
	send_pointer(view.stick_center, true, 5)
	send_pointer(view.run_center, true, 7)
	if not check(game.touch_walk.stick_finger == 5 and game.touch_walk.running, "两指分别按住摇杆和跑步"): return false
	game.notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(MainLoop.NOTIFICATION_APPLICATION_RESUMED)
	_drag(5, view.stick_center, view.stick_center + Vector2.RIGHT * view.stick_radius)
	_advance(20)
	send_pointer(view.stick_center, false, 5)
	send_pointer(view.run_center, false, 7)
	return check(trail.active() and not game.touch_walk.running and game.touch_walk.stick_finger < 0
		and sim.actor().p == at and not sim.actor().moving and progress == trail.followed and _impressions(),
		"岔路停一秒，后台回来旧触点不接管、不误走")


func _guess(index: int) -> bool:
	if not await tap_exact("是 " + sim.HEROES[index] + " 吗？"): return false
	if not check(trail.guess == index and trail.active(), "由纸签猜名", trail.guess): return false
	return await _read("一声回应" if index == 1 else "没答应")


func _fork() -> bool:
	if not await _camera(1.05) or not _pause_at_fork(): return false
	if not await _sheet() or not await tap_exact("问问路") or not await _read("街坊"): return false
	if not await _guess(2) or not await _guess(1): return false
	if not check(find_exact(FOUND) == null and find_exact(PHOTO) == null and _lines().is_empty(), "猜中也不能远程相认"): return false
	if not await tap_exact("继续跟脚印") or not await _walk(Vector2(14, 16.2), "误入玄关"): return false
	if not await _sheet() or not await tap_exact("问问路") or not await _read("别进玄关"): return false
	for page in ["小家的日常", "生活", ""]:
		game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		_advance()
		await settle(3)
		if not check(ui.page == page and trail.active() and trail.guess == 1, "系统逐层返回 " + page, ui.page): return false
		if page == "小家的日常" and not check(ui.daily.home_tab == "出游", "保留出游页签"): return false
	if not check(game._page_clear() and trail.active() and _impressions(), "返回街面时脚印恢复"): return false
	return await _walk(Tracks.FORK, "折返岔路")


func _route(first: bool) -> bool:
	if not await _start() or not await _leave_prints(first): return false
	if first and (not await _camera(.52, -121.) or not await _pinch(true)): return false
	if not await _walk(Tracks.FORK, "岔路", first): return false
	if first and (not await _pinch(false) or not await _fork()): return false
	if not await _walk(Vector2(11.2, 18.12), "两盏灯间"): return false
	if not await _walk(Vector2(9.3, 18.12), "雪堆东侧"): return false
	if first:
		if not await _walk(Vector2(9.3, 16.2), "雪堆遮挡"): return false
		if not check(not sim.nav.clear(0, sim.actor().p, Tracks.HIDE) and not trail.can_confirm(sim)
				and trail.followed < trail.prints.size(), "实走到雪堆对面不能隔障认领"): return false
		if not await _sheet() or not await tap_exact("问问路") or not await _read("雪堆"): return false
		if not check(find_exact(FOUND) == null, "隔雪堆猜对也无确认入口"): return false
		if not await tap_exact("继续跟脚印") or not await _walk(Vector2(9.3, 18.12), "重拾脚印"): return false
	if not await _walk(APPROACH, "绕过雪堆"): return false
	# 沿雪堆南缘多走半步再往院里转，追上和相认之间只做双指拉近。
	if first and not await _camera(SIDE, 332.): return false
	if not await _walk(MEET, "追上伙伴", first): return false
	if not check(trail.can_confirm(sim) and trail.followed == trail.prints.size(), "逐段跟完并停稳"): return false
	if first and not check(_facing_each_other(), "实走停稳后双方互看"): return false
	if finishes == 1:
		# 靠得更近时，原先的斜后方可能看不见 Bobo。保留该角度的记录，再手动转开。
		print("PHOTO before yaw=", game.yaw, " mask=", game.photo_subjects())
		if not await _camera(1.67): return false
	if finishes == 2 and not await _camera(SECOND_SIDE): return false
	if not await _sheet(): return false
	if first:
		if not check(find_exact(FOUND) != null, "先前猜中的名字保留"): return false
		if not await tap_exact("收起纸签，调调镜头") or not await _closer() or not await _sheet(): return false
	else:
		if not await _guess(3) or not check(find_exact(FOUND) == null, "近处猜错不能确认"): return false
		if not await _guess(1): return false
	return check(find_exact(FOUND) != null and trail.active(), "可以亲手确认")


func _facing_each_other() -> bool:
	var d: Vector2 = sim.people[1].p - sim.actor().p
	var angle := atan2(d.x, d.y)
	return absf(angle_difference(sim.actor().face, angle)) < .01 \
		and absf(angle_difference(sim.people[1].face, angle + PI)) < .01


func _reply_steps(count: int, here: Array, view: Vector3) -> bool:
	if not clipping:
		_advance(count)
		return true
	var moments = game.art.moments
	if clip_steps == 0:
		_clip_start = sim.time
		_clip_event = moments.current
		if not check(_clip_event.get("ids") == [1, 0] and _clip_event.get("kind") == "greet"
				and moments.elapsed == 0., "点按相认后从招呼起点连拍"): return false
	for i in count:
		_advance()
		clip_steps += 1
		var t := clip_steps / float(CLIP_FPS)
		var playing := t < float(_clip_event.length)
		if not check(absf(sim.time - _clip_start - t) < .00001 and (
				(is_same(moments.current, _clip_event) and is_same(trail._greeting, _clip_event)
				and absf(moments.elapsed - t) < .00001) if playing else moments.current.is_empty()),
				"每步 50 ms，同一段回应直到自然收尾", [t, moments.elapsed]): return false
		if not check(_view() == view and locations_snapshot() == here and _facing_each_other()
				and game._page_clear() and not ui.motion_off and (game.photo_subjects() & 3) == 3
				and _approach_axis.dot(game.camera.global_basis.z) > .995,
				"沿用追上后的双指近景，两人原地相向入镜", t): return false
		var roots := PackedVector3Array()
		var hands := PackedVector3Array()
		for id in 2:
			var model: Node3D = game.art.models[id]
			var hand: Node3D = model.parts.left_hand if id == 0 else model.parts.right_hand
			if not check(hand.is_visible_in_tree() and game.camera.is_position_in_frustum(hand.global_position)
					and game.camera.is_position_in_frustum(model.parts.head.global_position)
					and absf(angle_difference(model.rotation.y, sim.people[id].face)) < .01,
					"头和近侧爪在画内，身体朝向伙伴 " + sim.HEROES[id], t): return false
			roots.append(model.global_position)
			hands.append(hand.global_position)
			# 只读实物关节。以各自朝向伙伴的轴量前伸，单独量高度，避免一只爪代替两人。
			var axis: Vector3 = sim.at(id).direction_to(sim.at(1 - id))
			var offset := hand.global_position - model.global_position
			_paws[id].append(Vector2(offset.dot(axis), offset.y))
		_paw_gaps.append(hands[0].distance_to(hands[1]))
		_root_gaps.append(roots[0].distance_to(roots[1]))
		print("TRACKS_POSE t=", t, " Nobi=", _paws[0][-1], " Bobo=", _paws[1][-1],
			" paw_m=", _paw_gaps[-1], " root_m=", _root_gaps[-1])
		var log_visible: bool = game.story_log.visible
		var ui_visible: bool = ui.visible
		ui.hide()
		game.story_log.hide()
		var ok := check(not ui.visible and not game.story_log.visible and not moments.bubble.is_visible_in_tree()
			and AudioServer.is_bus_mute(0) and not game.music.enabled and not game.chatter.enabled
			and not game.eve.audio, "连拍关字静音", t)
		if ok and rendered:
			var before := failed
			await shot("tracks-clip-%03d" % (clip_steps - 1))
			ok = failed == before
			if ok: clip_frames += 1
		game.story_log.visible = log_visible
		ui.visible = ui_visible
		if not ok: return false
	return true


func _clip_curves() -> bool:
	# 下标 0 是 0.05 秒的起势。爪心靠近不代表人物迈步，也不证明两爪接触。
	for id in 2:
		var curve: Array = _paws[id]
		var start: Vector2 = curve[0]
		var early: Vector2 = curve[3] - start
		var raised: Vector2 = curve[7] - start
		var middle: Vector2 = curve[17] - start
		var again: Vector2 = curve[21] - start
		var falling: Vector2 = curve[27] - start
		var rest: Vector2 = curve[-1] - start
		if not check((early.x > .04 and early.y > .02) if id == 0 else early.length() < .01,
				"0.20 秒 Nobi 先举爪，Bobo 未跟上 " + sim.HEROES[id], early): return false
		if not check(raised.x > .08 and raised.y > .04 and middle.x > .07 and again.x > .07
				and raised.y > middle.y + .01 and again.y > middle.y + .008
				and falling.x > .02 and falling.x < raised.x * .8 and rest.length() < .02,
				"前伸后上下挥动，再逐渐收回并落爪 " + sim.HEROES[id],
				[raised, middle, again, falling, rest]): return false
	print("TRACKS_DISTANCE root_m=", _root_gaps[0], " min_root_m=", _root_gaps.min(),
		" paw_m=", _paw_gaps[0], " min_paw_m=", _paw_gaps.min(), " end_paw_m=", _paw_gaps[-1])
	return check(_paw_gaps[7] < _paw_gaps[0] - .16 and _paw_gaps.min() > .05
		and absf(_paw_gaps[-1] - _paw_gaps[0]) < .03, "两爪实际间距缩小后恢复，未重合")


func _finish(photo: bool) -> bool:
	var old_serial := trail.serial
	var full := trail._landings.duplicate()
	var view := _view()
	if finishes == 0: _due_view = view
	var here := locations_snapshot()
	if photo:
		print("PHOTO shutter yaw=", game.yaw, " mask=", game.photo_subjects())
		if not check((game.photo_subjects() & 3) == 3, "纸签内快门可同时取到两位", game.photo_subjects()): return false
		if not await tap_exact(PHOTO): return false
		if rendered:
			for i in 10:
				if not game.snapping: break
				await settle(1)
			if not check(not game.snapping and sim.days.photos.size() == 1, "真实合影只写一张", sim.message): return false
			var id: String = sim.days.photos[0].id
			var book: Dictionary = sim.days.diary.pages[Diary.day(sim)]
			var image := Image.load_from_file(game.photo_path(id))
			check(image != null and image.get_size() == root.size and book.photos == [id]
				and (book.framed.get(id, 0) & 3) == 3, "合影解码、人物和日记编号一致")
		else:
			if not check(trail.active() and trail.serial == old_serial and sim.days.photos.is_empty()
					and ui.page == Tracks.TITLE and sim.done.get(Tracks.Menu.PHOTO_DAY, 0) == 0, "无头拒拍不代确认、不记照片"): return false
	if not photo or not rendered:
		if not await tap_exact(FOUND): return false
	if marks == 3:
		if not await _reply_steps(4, here, view): return false
		var call: Vector3 = game.art.models[0].parts.left_hand.position
		var answer: Vector3 = game.art.models[1].parts.right_hand.position
		print("WAVE call=", call, " waiting=", answer)
		if not check(call.z > answer.z + 5. and call.y > answer.y + 3. and _facing_each_other()
				and locations_snapshot() == here and _view() == view, "Nobi 先招手，Bobo 还没举爪"): return false
		if not await _reply_steps(4, here, view): return false
		if not check(game.art.models[1].parts.right_hand.position.z > answer.z + 5.,
				"Bobo 随后才伸爪回应"): return false
	else: _advance(12)
	var lines := _lines()
	finishes += 1
	return check(game._page_clear() and sim.teams == GROUPS and not trail.active() and trail.prints.is_empty()
		and trail.serial == old_serial + 1 and sim.done.get(Tracks.STAMP) == Diary.day(sim)
		and trail._landings.is_empty() and _view() == view and locations_snapshot() == here
		and ((_hidden() and trail._reply.is_empty()) if photo and rendered else
			(_reunion_prints() and trail._reunion_view._landings == full))
		and game.art.dots.all(func(d): return not d.visible) and lines.size() == 1 and lines[0].who == [0, 1],
		"只结算一次，追踪交给相认或拍照收印，保留机位、站位、分队和一条相认记录", lines)


func _verify() -> bool:
	if not await _prepare() or not await _gate() or not await _split(): return false
	if not await _abort() or not await _interruptions() or not await _camera(1.70, -196.): return false
	if not await _route(true) or not await _finish(false): return false
	var greeting: Dictionary = game.art.moments.current
	if not check(greeting.get("kind") == "greet" and greeting.lead == 1, "被找到的伙伴回应"): return false
	if not check(greeting.friend == 0 and greeting.ids == [1, 0] and greeting.part == "paw"
			and _facing_each_other(), "两人共同举爪回应"): return false
	for id in greeting.ids:
		var model: Node3D = game.art.models[id]
		if not check(model.is_visible_in_tree() and absf(angle_difference(model.rotation.y, sim.people[id].face)) < .01
				and game.art.moments.frame(game, id).pose.left_hand.origin.z > 5.,
				"相认时实物朝向对方并举爪 " + sim.HEROES[id], [model.rotation.y, sim.people[id].face]): return false
	if not await _frame("相认", 0): return false
	var pair := locations_snapshot()
	var view := Vector3(game.yaw, game.height_m, game.distance)
	if not await _reply_steps(32, pair, view): return false
	if clipping and not _clip_curves(): return false
	if not check(game.art.moments.current.is_empty() and trail._reply.is_empty() and trail._greeting.is_empty() and _hidden()
			and locations_snapshot() == pair and _facing_each_other()
			and Vector3(game.yaw, game.height_m, game.distance) == view and game.touch_walk.enabled,
			"回应结束不移位、不切镜，原队仍能操作"): return false
	# 双人回应结束后，玩家主动转向开阔侧，下一趟单独验证纸签里的快门。
	if not await _camera(.92): return false
	var original := _lines().duplicate(true)
	if not await _sheet() or not await _read("家门口"): return false
	if not check(find_exact(FOUND) == null and find_exact(PHOTO) == null, "重新打开无旧结算按钮"): return false
	if not await tap_exact("回到街上") or not await _return_gate(true): return false
	if not await _route(false) or not await _finish(true): return false
	if rendered:
		if not await _return_gate(true) or not await _route(false): return false
		if not check(find_exact(PHOTO) == null, "同日再次通关不重复记照") or not await _read("已经收进相册"): return false
		if not await _finish(false): return false
	elif repeat_walk:
		if not await _return_gate(true) or not await _route(false): return false
		if not check(find_exact(PHOTO) != null, "拒拍后仍有快门入口"): return false
		if not await _finish(false): return false
	if rendered or repeat_walk:
		if not check(game.art.moments.current.get("ids", []) == [1, 0], "另一侧仍只有两人回应"): return false
		_other_side = await _frame("反向相认", 0, true)
		if not _other_side: return false
	return check(_lines() == original and sim.days.photos.size() == int(rendered), "同日重玩不覆盖首条，不重复记照")


## 另从同一次实走的家门口档重走。行走用方向输入加速复跑，相认前后走正式场景逐帧调度。
func _due_step(direction := Vector2.ZERO) -> void:
	sim.tracks_occupant = trail.occupant(sim)
	sim.update(.05, direction, true)
	sim.tracks_occupant = -1
	trail.step(sim)


func _due_route(photo: bool) -> bool:
	if not check(sim.read_at(DUE_SLOT), "重读自由活动档"): return false
	game.resume_loaded()
	var mate: Dictionary = sim.people[1]
	var due: float = mate.next_idle
	if not check(mate.auto and sim.teams == GROUPS and trail.start(sim) and trail.friend == 1, "独行伙伴应邀"): return false
	for i in 160:
		_due_step()
		if mate.p == Tracks.HIDE: break
	for goal: Vector2 in [Tracks.FORK, Vector2(11.2, 18.12), Vector2(9.3, 18.12), APPROACH, MEET]:
		for i in 90:
			var delta: Vector2 = goal - sim.actor().p
			if delta.length() < .035: break
			_due_step(delta.limit_length(.13) / .05)
		if not check(sim.actor().p.distance_to(goal) < .035 and trail.active(), "沿雪路追上", goal): return false
	for i in 320:
		_due_step()
		if sim.time > due: break
	if not check(trail.can_confirm(sim) and trail.try_name(sim, 1) and mate.auto and mate.tasks.is_empty()
			and mate.next_idle == due and due < sim.time and _lines().is_empty(), "到期未派走，未改原排期"): return false
	game.yaw = _due_view.x
	game.height_m = _due_view.y
	game.distance = _due_view.z
	_advance(3)
	await stage_view()
	ui.show_page(Tracks.TITLE)
	await settle(3)
	var action := PHOTO if photo else FOUND
	if not check(not photo or (game.photo_subjects() & 3) == 3, "到期伙伴与领队同框"): return false
	if not await click_control(find_exact(action), action): return false
	for i in 10:
		if not game.snapping: break
		await settle(1)
	return check(not game.snapping and not trail.active() and mate.tasks.is_empty() and mate.next_idle == due
		and _lines().size() == 1 and _lines()[0].who == [0, 1] and sim.days.photos.size() == int(photo)
		and sim.done.has(Tracks.Menu.PHOTO_DAY) == photo, "相认一次，只有实拍记照", action)


func _due_case(reason: String) -> bool:
	var photo := reason == "photo"
	if not await _due_route(photo): return false
	var moments = game.art.moments
	var event: Dictionary = moments.current
	var mate: Dictionary = sim.people[1]
	var due: float = mate.next_idle
	var here := locations_snapshot()
	var view := _view()
	var steps := 0
	if photo:
		if not check(event.is_empty() and trail._reply.is_empty() and trail._greeting.is_empty(), "快门无招手或延后占用"): return false
	else:
		if not check(event.get("ids") == [1, 0] and event.kind == "greet" and event.part == "paw"
				and moments.elapsed == 0., "本次相认刚起手"): return false
	if reason == "auto":
		var waiting: Vector3
		while steps < 60 and is_same(event, moments.current):
			_advance()
			steps += 1
			var t := steps * .05
			if not check(is_same(event, moments.current) == (t < event.length) and mate.tasks.is_empty()
					and mate.auto and mate.next_idle == due and locations_snapshot() == here and _view() == view
					and _facing_each_other() and sim.teams == GROUPS, "自动伙伴完整回应至自然收手", t): return false
			if steps in [4, 8]:
				var call: Vector3 = game.art.models[0].parts.left_hand.position
				var answer: Vector3 = game.art.models[1].parts.right_hand.position
				if steps == 4: waiting = answer
				if not check((call.z > answer.z + 5. and call.y > answer.y + 3.) if steps == 4
						else answer.z > waiting.z + 5., "先举爪再回应", [steps, call, answer]): return false
				var log_visible: bool = game.story_log.visible
				ui.hide()
				game.story_log.hide()
				check(not moments.bubble.is_visible_in_tree() and AudioServer.is_bus_mute(0)
					and not game.music.enabled and not game.chatter.enabled and not game.eve.audio, "到期相认关字静音")
				if rendered: await shot("tracks-auto-%02d" % steps)
				game.story_log.visible = log_visible
				ui.show()
	if reason in ["auto", "photo"]:
		_advance()
		if not check(mate.auto and mate.next_idle > sim.time and not mate.tasks.is_empty()
				and mate.p == here[1][1], "下一步原排期接手", reason): return false
		_advance()
		if not check(mate.p != here[1][1], "伙伴照常离开", reason): return false
	elif reason in ["stick", "hold"]:
		var stick = game.touch_walk.view
		var center: Vector2 = stick.stick_center
		var target: Vector2 = center + Vector2.RIGHT.rotated(game.yaw) * stick.stick_radius
		send_pointer(center, true, 5)
		if reason == "stick": _drag(5, center, target)
		_advance()
		var held: bool = game.touch_walk.stick_finger == 5
		send_pointer(target if reason == "stick" else center, false, 5)
		if not check(held and sim.manual == (reason == "stick") and (sim.actor().p != here[0][1]) == sim.manual
				and mate.next_idle > sim.time, "摇杆接管当步释放，按住不拖不移步", reason): return false
	elif reason == "replace":
		# 参数完全相同的新事件也不能承接上一次的回应或改姿势。
		var other := event.duplicate(true)
		moments.start(game, other)
		if not check(trail.occupant(sim, game) == -1 and is_same(moments.current, other)
				and trail._reply.is_empty(), "同两人新招呼不占用，也不被旧事件取消"): return false
		_advance()
		if not check(not mate.tasks.is_empty(), "新招呼照常让位给到期行程"): return false
	elif reason == "task":
		if not check(sim.queue(1, 0, Tracks.GATE, "另排行程"), "相认途中插单"): return false
		_advance()
		if not check(mate.p != here[1][1] and mate.tasks.size() == 1 and mate.tasks[0].label == "另排行程",
				"已排任务首步接手，不被自动行程覆盖"): return false
	if not check(moments.current.is_empty() and trail._reply.is_empty() and trail._greeting.is_empty()
			and mate.auto and sim.teams == GROUPS and _lines().size() == 1 and sim.days.photos.size() == int(photo),
			"及时释放，无重复结算", reason): return false
	print("TRACKS_RELEASE case=", reason, " natural_steps=", steps, " diary=1 photos=", sim.days.photos.size())
	return true


func run() -> void:
	var complete := check(await _verify(), "完整触屏往返")
	check(walks == (19 if rendered or repeat_walk else 14) and marks == 4 and views == (4 if rendered else 0) and finishes == (3 if rendered or repeat_walk else 2),
		"关键帧与完成次数", [marks, views, finishes])
	check(_other_side == (rendered or repeat_walk), "第三次实走额外留反向对照")
	if clipping:
		check(clip_steps == 40 and _paw_gaps.size() == 40 and clip_frames == (40 if rendered else 0),
			"首次相认两秒连拍，常规四帧及反向对照另计")
		print("TRACKS_CLIP fps=", CLIP_FPS, " samples=", _paw_gaps.size(), " steps=", clip_steps, " frames=", clip_frames)
	if complete:
		ui.motion_off = false
		for reason in ["auto", "stick", "hold", "replace", "task", "photo"]:
			if reason == "photo" and not rendered: continue
			if not check(await _due_case(reason), "到期相认 " + reason): break
	await end_home()
	print("TRACKS_WALK ", checks, " checks, ", failed, " failures, ", walks, " walks, ", taps,
		" taps, ", swipes, " swipes, ", finishes, " finishes, ", marks, " marks, ", views, " PNG")
	quit(int(failed > 0))
