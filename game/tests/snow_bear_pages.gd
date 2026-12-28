extends SceneTree
## 隔离运行。用实际舞台、对话选项和沙发演出检查书页，所有距离以米计。
const LIFE = preload("res://snow_street/life.tscn")
var game
var tale
var prints := []
var checks := 0
var failures := 0

func _initialize() -> void:
	var flags := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "--free-life" in flags or not "--isolated" in flags \
			or not "snow_bear_pages" in OS.get_user_data_dir():
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", context)

func enter(key: String, line: int, low := false) -> void:
	tale.reset()
	game.ui.motion_off = low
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

func ink(surface: MeshInstance3D, page: int) -> bool:
	return surface.is_visible_in_tree() and surface.material_override.albedo_texture == prints[page]

func flat(book, page: int, where: String) -> void:
	check(ink(book.left, page) and ink(book.right, page) and not book.leaf.visible and not book.back.visible, where)

func surface_pair(book, start: int, end: int, tag: String) -> void:
	check(ink(book.left, start) and ink(book.right, end), tag + " 底页")
	check(ink(book.leaf, start) and ink(book.back, end), tag + " 正反插画")
	check(book.leaf.material_override.cull_mode == BaseMaterial3D.CULL_BACK and
			book.back.material_override.cull_mode == BaseMaterial3D.CULL_FRONT, tag + " 剔除方向")
	var mesh: Mesh = book.leaf.mesh
	var n := mesh.get_surface_count()
	check(n > 1 and n == book.back.mesh.get_surface_count(), tag + " 纸带")
	for j in n:
		var a := mesh.surface_get_arrays(j)
		var b: Array = book.back.mesh.surface_get_arrays(j)
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var front: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var back: PackedVector2Array = b[Mesh.ARRAY_TEX_UV]
		check(points == b[Mesh.ARRAY_VERTEX] and points.size() >= 6, tag + " 纸面重合")
		var valid := true
		var arc := 0.
		for k in points.size():
			valid = valid and points[k].is_finite() and front[k].x >= .5 and back[k].x <= .5
			valid = valid and back[k].is_equal_approx(Vector2(1. - front[k].x, front[k].y))
			if k >= 2 and k % 2 == 0:
				arc += points[k].distance_to(points[k - 2])
		check(valid and absf(arc - .201) < .001, tag + " 半页 UV、弧长 %d" % j)

func edge(book, opening := false) -> void:
	for side in [-1, 1]:
		var prefix := "note_paw_fcf5f1sofa" if opening else "note_paw_cda789book" if side < 0 else "note_paw_fffaf1book"
		var paw: Node3D = tale.stage.props.cached[prefix + str(side)]
		var local: Vector3 = book.to_local(paw.global_position)
		var border: Vector3 = book.to_global(Vector3(.201 * side, .065, clampf(local.z, -.115, .115)))
		var gap := border.distance_to(paw.global_position)
		print(prefix, side, " 爪心到书边 ", gap)
		check(paw.is_visible_in_tree() and gap < .05, prefix + str(side))

# 把靠近读者的纸边变换到爪子的球网格空间，逐段求最近点。
# 比值小于 1 表示纸边碰到了椭球，独立于动画给出的抓点。
func edge_ratio(book, paw: MeshInstance3D) -> float:
	var mesh: Mesh = book.leaf.mesh
	var strip := mesh.surface_get_arrays(mesh.get_surface_count() - 1)
	var points: PackedVector3Array = strip[Mesh.ARRAY_VERTEX]
	var local: Transform3D = paw.global_transform.affine_inverse() * book.leaf.global_transform
	var nearest := INF
	for i in range(3, points.size(), 2):
		var p := Geometry3D.get_closest_point_to_segment(
			Vector3.ZERO, local * points[i - 2], local * points[i])
		nearest = minf(nearest, p.length())
	return nearest / paw.mesh.radius

## 弯后纸边（每帧实际送给 surface_update_vertex_region 的 page_pose）到爪球距离。
## Dummy 下 surface_get_arrays 读不到上传后的顶点，必须用 page_pose。
## 半径用爪网格原点到 AABB 外沿（比内置 radius 更接近实际视觉边界）。
func page_edge_ratio(book, paw: MeshInstance3D) -> float:
	if book.page_pose.is_empty():
		return INF
	var strip: PackedVector3Array = book.page_pose[book.page_pose.size() - 1]
	var box := paw.mesh.get_aabb()
	var radius: float = maxf(Vector3(box.position).length(), Vector3(box.end).length())
	var local: Transform3D = paw.global_transform.affine_inverse() * book.leaf.global_transform
	var nearest := INF
	for i in range(3, strip.size(), 2):
		var p := Geometry3D.get_closest_point_to_segment(
			Vector3.ZERO, local * strip[i - 2], local * strip[i])
		nearest = minf(nearest, p.length())
	return nearest / radius

## 每条纸带弯后弧长必须与原始静态条带一致（弯而不伸）。原始弧长取 Dummy 下的静态网格。
func page_arc(book, tag: String) -> void:
	var mesh: Mesh = book.leaf.mesh
	var n := mesh.get_surface_count()
	check(book.page_pose.size() == n, tag + " 姿势条带数")
	for j in n:
		if j >= book.page_pose.size():
			check(false, tag + " 姿势缺失 %d" % j)
			continue
		var rest: PackedVector3Array = mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]
		var bent: PackedVector3Array = book.page_pose[j]
		check(bent.size() == rest.size(), tag + " 姿势顶点数 %d" % j)
		var arc0 := 0.
		var arc1 := 0.
		for k in range(2, rest.size(), 2):
			arc0 += rest[k].distance_to(rest[k - 2])
			arc1 += bent[k].distance_to(bent[k - 2])
		check(absf(arc1 - arc0) < .001, tag + " 弯后弧长守恒 %d" % j)

func street(low: bool) -> void:
	enter("street", 2, low)
	var book = current_book()
	edge(book)
	if low:
		flat(book, 0, "少动效无风")
	else:
		surface_pair(book, 0, 1, "风")
		var wind: float = book.breeze
		show_at(.42)
		check(wind != book.breeze, "纸角随风")
	tale.choose()
	show_at(1.7)
	check(tale.action == "turn" and tale.st.line == 3, "等玩家翻页")
	flat(book, 0, "未点击")
	tale.choose()
	show_at(0.)
	check(tale.action == "" and tale.talking and tale.st.line == 3, "已点击")
	if low:
		flat(book, 1, "少动效直接落页")
		return
	flat(book, 0, "翻页起点")
	var previous := Vector3(.201, .065, -.1145)
	var jump := 0.
	var peak := 0.
	var prior := 0.
	var paw: MeshInstance3D = tale.stage.props.cached.note_paw_86452dcarrot.get_child(0)
	var last_paw := paw.global_position
	var max_step := 0.
	var samples := 0
	var max_ratio := 0.
	for frame in range(1, 82):
		var age := frame / 60.
		tale.age = age
		tale.stage.paint(tale, 1. / 60.)
		var step := paw.global_position.distance_to(last_paw)
		max_step = maxf(max_step, step)
		last_paw = paw.global_position
		check(paw.is_visible_in_tree() and step < .04, "翻页爪位移 %d %.5f" % [frame, step])
		var corner := Vector3(-.201, .065, -.1145) if book.progress >= .999 else Vector3(.201, .065, -.1145)
		if book.leaf.visible and book.page_pose.size() > 0 and book.page_pose[0].size() > 0:
			corner = book.page_pose[0][0]
			if book.progress < .5:
				var ratio := page_edge_ratio(book, paw)
				samples += 1
				max_ratio = maxf(max_ratio, ratio)
				check(ratio <= 1., "纸边脱爪 %d 距离/半径 %.4f" % [frame, ratio])
		if frame in [19, 41, 60]:
			surface_pair(book, 0, 1, "翻页 %d" % frame)
			page_arc(book, "翻页 %d" % frame)
		check(book.progress >= prior and book.progress <= 1., "进度单调 %d" % frame)
		prior = book.progress
		jump = maxf(jump, previous.distance_to(corner))
		peak = maxf(peak, corner.y)
		previous = corner
	print("掀页前半段 ", samples, " 帧，最大距离/半径 ", max_ratio, " 全程最大单帧爪位移 ", max_step)
	check(samples >= 30, "接触采样覆盖前半段")
	print("北口纸角单帧最大位移 ", jump, " 最高点 ", peak)
	check(peak > .215 and jump < .04, "纸角抬起后连续落下")
	flat(book, 1, "翻到清晨")
	for n in [4, 5]:
		tale.choose()
		show_at(.3)
		check(tale.st.line == n, "连续对话 %d" % n)
		flat(book, 1, "保持清晨 %d" % n)
	for n in [6, 7, 8]:
		tale.choose()
		show_at(0.)
		check(tale.st.line == n and not book.is_visible_in_tree(), "暖脚时收书 %d" % n)
	var before := warmth()
	show_at(1.2)
	var after := warmth()
	print("暖脚前后爪心到脚心 ", before, " -> ", after)
	check(after < before and after < .15, "靠近脚心")

func warmth() -> float:
	var paw: Node3D = game.art.models[3].parts.left_hand
	return paw.global_position.distance_to(game.art.models[2].parts.right_foot.global_position)

func sofa(peek: bool) -> void:
	enter("book", 0)
	tale.choose()
	var eve = game.eve
	check(eve.active and eve.story.scene == "book", "进入沙发")
	if not eve.active:
		return
	var book = eve.scene.book.get_node("BearBook")
	flat(book, 2, "沙发重读")
	check(not current_book().is_visible_in_tree(), "主线道具已收")
	var bent := false
	var settled := false
	for i in 220:
		if not eve.active:
			break
		if eve.story.phase == "listen":
			if peek:
				check(eve.story.choose("leaf"), "叶尖互动")
			else:
				while eve.story.u() < 1.:
					eve.step(.05)
				check(eve.story.waiting_for_choice() and eve.story.result == "",
						"手动满窗不默认翻页")
				check(eve.story.choose("bibi"), "Bibi 翻页互动")
		eve.step(.08)
		if not eve.active:
			break
		if eve.story.phase == "turn" and not bent and book.progress > .4:
			surface_pair(book, 2, 0, "沙发")
			bent = true
		if eve.story.phase == "settle" and not settled:
			flat(book, 2 if peek else 0, "沙发落页")
			settled = true
	check(settled and bent != peek and not eve.active, "完整演出 peek=%s" % peek)
	check(not book.is_visible_in_tree(), "离开沙发收书")
	await process_frame
	check(not is_instance_valid(book), "沙发道具释放")

func run() -> void:
	for i in 3:
		var tex := load("res://snow_street/bear_spread%d.res" % i) as Texture2D
		check(tex != null and tex.get_width() > tex.get_height() and not prints.has(tex), "跨页 %d" % i)
		prints.append(tex)
	game = LIFE.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio = false
	tale = game.tale
	tale.begin()
	game.tick(0.)
	await process_frame
	enter("paper", 3)
	var book = current_book()
	flat(book, 0, "开场")
	edge(book, true)
	enter("pages", 2)
	flat(book, 2, "睡前")
	edge(book)
	street(false)
	street(true)
	tale.leave()
	check(not book.is_visible_in_tree(), "离开收书")
	await sofa(false)
	await sofa(true)
	enter("paper", 3)
	flat(current_book(), 0, "重读开场")
	game.queue_free()
	await process_frame
	print("snow_bear_pages checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
