extends SceneTree

## 家园斜侧正交镜头回归。只读 doll_camera.gd，并用真实的 room.gd、home.gd 核对取景，不改游戏逻辑与地图。
## 判据：四档房间 × 四种横屏下，真实外壳网格（含地台底）与房间盒完整落进留白区且贴边；默认站位不被墙和家具挡脸；
## 远侧高墙后的盲区不超过 1 平方米；近景脚底对准 AIM、头顶与周围地面入镜；推近连续、朝向不变、两端原样返回；
## 屏幕点逆算回地面偏差不超过 2 毫米；异常参数不产生 NaN；真实 home.tscn 里房间不压按钮、卡片正对相机、背景板铺满。
## 用法：Godot --headless --audio-driver Dummy --path game --script res://tests/doll_camera.gd

const Doll = preload("res://christmas/doll_camera.gd")
const Room = preload("res://christmas/room.gd")
const Hearth = preload("res://christmas/hearth.gd")
const Walk = preload("res://christmas/floor_walk.gd")
const Home = preload("res://christmas/home.gd")
const SCREENS := [Vector2i(1280, 800), Vector2i(1720, 800), Vector2i(1280, 960), Vector2i(1778, 800)]
const CANDIDATES := [
	["原全景 正对 40°", 0., 40.],
	["斜侧 20°/34°", 20., 34.],
	["斜侧 22°/34°", 22., 34.],
	["推荐 24°/34°", 24., 34.],
	["斜侧 26°/34°", 26., 34.],
	["斜侧 24°/32°", 24., 32.],
	["斜侧 24°/36°", 24., 36.],
	["反向 −24°/34°", -24., 34.]]
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func board(pixels: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.size = pixels
	root.add_child(view)
	return view

func lens(view: SubViewport) -> Camera3D:
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.make_current()
	return camera

func safe(aspect: float) -> Rect2:
	var canvas: Rect2 = Doll._canvas(aspect)
	return Rect2(canvas.position + Doll.SAFE.position, Doll.SAFE.size)

func corners(box: AABB) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 8: out.append(box.get_endpoint(i))
	return out

func hull(camera: Camera3D, box: AABB) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner in corners(box): out.append(camera.unproject_position(corner))
	return Geometry2D.convex_hull(out)

func poly(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])

## 正对相机的卡片头顶：脚底沿相机竖轴向上 HEAD。
func crown(camera: Camera3D, at: Vector2) -> Vector3:
	return Vector3(at.x, 0., at.y) + camera.global_basis.y * Doll.HEAD

## 多边形到矩形的最近距离，相交时为 −1。
func gap(points: PackedVector2Array, rect: Rect2) -> float:
	if not Geometry2D.intersect_polygons(points, poly(rect)).is_empty(): return -1.
	var best := INF
	for p in points:
		best = minf(best, p.distance_to(p.clamp(rect.position, rect.end)))
	for q in poly(rect):
		for i in points.size():
			best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, points[i - 1], points[i])))
	return best

## 真实的房间：shell 是再调一次 _shell() 得到的外墙、地台和护墙板包围盒，props 是各件默认家具的网格包围盒。
func build(which: int) -> Dictionary:
	var house := Hearth.new()
	house.rooms[0] = house.expand(house.create(0), which)
	var room := Room.new()
	room.house = house
	room.data = house.area()
	root.add_child(room)
	var first := room.get_child_count()
	room._shell()
	var shell: Array[AABB] = []
	for node in room.get_children().slice(first):
		if node is MeshInstance3D: shell.append(node.global_transform * node.get_aabb())
	var props := []
	for holder in room.fixtures:
		var parts: Array[AABB] = []
		_gather(holder, parts)
		props.append(parts)
	return {"room": room, "shell": shell, "props": props, "span": house.bounds(house.area()), "house": house}

func _gather(node: Node, out: Array[AABB]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D: out.append(child.global_transform * child.get_aabb())
		_gather(child, out)

func blocked(point: Vector3, dir: Vector3, boxes: Array) -> bool:
	for box in boxes:
		if (box as AABB).intersects_ray(point, dir) != null: return true
	return false

func direction(yaw: float, tilt: float) -> Vector3:
	return Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt))

## 可站位置里，HEAD 高的伙伴整只被远侧高墙挡住的面积。
func blind_area(built: Dictionary, dir: Vector3) -> float:
	var span: Vector2 = built.span
	var walls: Array[AABB] = []
	for box in built.shell:
		if dir.x > 0. and box.end.x >= span.x - 2.5 or dir.x < 0. and box.position.x <= 2.5: walls.append(box)
	var hidden := 0
	var step := .05
	var x := .24
	while x <= span.x - .24 + 1e-6:
		var z := .24
		while z <= span.y - .24 + 1e-6:
			if blocked(Vector3(x, Doll.HEAD, z), dir, walls): hidden += 1
			z += step
		x += step
	return hidden * step * step

## 家具网格的中心朝相机被外壳挡住的比例。
func hidden_share(parts: Array, shell: Array, dir: Vector3) -> float:
	var hidden := 0
	for box in parts:
		if blocked((box as AABB).get_center(), dir, shell): hidden += 1
	return hidden / maxf(1., parts.size())

## 候选角度的对照表。像素按 1280×800 与模块同一公式估算，盲区和遮挡用真实房间几何。
func _tune(built: Dictionary) -> void:
	var span: Vector2 = built.span
	print("  候选（%d×%d 米，1280×800）" % [int(span.x), int(span.y)])
	print("  角度                 像素/米  伙伴高  侧墙宽  后墙高  盲区m²  许愿树被挡  沙发被挡")
	for row in CANDIDATES:
		var yaw: float = deg_to_rad(row[1])
		var tilt: float = deg_to_rad(row[2])
		var extent := (Doll.WALL + Doll.BASE) * cos(tilt) + sin(tilt) * ((absf(sin(yaw)) * (span.x + Doll.RIM * 2.)) + cos(yaw) * (span.y + Doll.RIM * 2.))
		var k := Doll.SAFE.size.y / extent
		var dir := direction(yaw, tilt)
		print("  %-18s %7.1f %7.0f %7.0f %7.0f %8.2f %9.0f%% %8.0f%%" % [row[0], k, Doll.HEAD * k, 2.54 * absf(sin(yaw)) * k, 2.48 * cos(tilt) * k,
			blind_area(built, dir), hidden_share(built.props[1], built.shell, dir) * 100., hidden_share(built.props[0], built.shell, dir) * 100.])

func _fit() -> void:
	for which in Hearth.SIZES.size():
		var built := build(which)
		var span: Vector2 = built.span
		var box := AABB(Vector3(-Doll.RIM, -Doll.BASE, -Doll.RIM), Vector3(span.x + Doll.RIM * 2., Doll.WALL + Doll.BASE, span.y + Doll.RIM * 2.))
		for pixels in SCREENS:
			var view := board(pixels)
			var camera := lens(view)
			var aspect: float = pixels.x / float(pixels.y)
			var tight := safe(aspect)
			# 房间盒恰好贴边，落在边界上的角点只让 0.01 像素的浮点误差。
			var area := tight.grow(.01)
			Doll.frame(camera, span, aspect)
			var tag := "%d×%d 米 %d×%d" % [int(span.x), int(span.y), pixels.x, pixels.y]
			expect(camera.projection == Camera3D.PROJECTION_ORTHOGONAL and camera.keep_aspect == Camera3D.KEEP_WIDTH, tag + " 应为正交并保持宽度")
			expect(camera.rotation.is_equal_approx(Vector3(-Doll.PITCH, Doll.YAW, 0.)), tag + " 欧拉角应为 (-PITCH, YAW, 0)")
			expect(Rect2(Vector2.ZERO, Vector2(pixels)).encloses(tight), tag + " 留白区应在视口内")
			var outside := 0
			for part in built.shell:
				for corner in corners(part):
					if not area.has_point(camera.unproject_position(corner)): outside += 1
			expect(outside == 0, tag + " 外壳有 %d 个包围盒角点落在留白区外" % outside)
			outside = 0
			for corner in corners(box):
				if not area.has_point(camera.unproject_position(corner)): outside += 1
			expect(outside == 0, tag + " 房间盒有 %d 个角点落在留白区外" % outside)
			var reach := Rect2(camera.unproject_position(box.get_center()), Vector2.ZERO)
			for corner in corners(box): reach = reach.expand(camera.unproject_position(corner))
			var fill := reach.size / tight.size
			expect(fill.x <= 1.0001 and fill.y <= 1.0001 and maxf(fill.x, fill.y) >= .999, tag + " 房间盒应贴边装进留白区，实际 %.3f×%.3f" % [fill.x, fill.y])
			expect(minf(fill.x, fill.y) >= .7, tag + " 房间在留白区里占比过小 %.3f" % minf(fill.x, fill.y))
			if pixels == Vector2i(1280, 800): print("  全景 %s：宽度 %.2f 米，%.1f 像素/米，伙伴约 %.0f 像素高，房间占留白区 %.0f%%×%.0f%%" % [tag, camera.size, 1280. / camera.size, Doll.HEAD * 1280. / camera.size, fill.x * 100., fill.y * 100.])
			view.queue_free()
		built.room.queue_free()
		await process_frame

## 默认站位、门口与合影毯中心：从脚到头都不被外墙和家具挡住。
func _faces(built: Dictionary) -> void:
	var spots := []
	# 回家落脚点按五只各自的身高检查，六个家具或出口站点要容得下最高的伙伴。
	for i in Home.HOME_POINTS.size(): spots.append([Home.HOME_POINTS[i], Home.Cast.RATIO[i] * Doll.HEAD])
	for point in Home.SPOTS: spots.append([point, Doll.HEAD])
	spots.append([built.house.entry(built.house.area()), .8])
	spots.append([Vector2(4, 3.85), .8])
	var walls: Array[AABB] = []
	walls.append_array(built.shell)
	for parts in built.props: walls.append_array(parts)
	var dir := Doll.back()
	for spot in spots:
		var hidden := 0
		var at: Vector2 = spot[0]
		for y in [.05, spot[1] * .4, spot[1] * .75, spot[1]]:
			if blocked(Vector3(at.x, y, at.y), dir, walls): hidden += 1
		expect(hidden == 0, "站位 %s 有 %d 个高度被墙或家具挡住" % [at, hidden])
	# 任何可站位置：脚和头顶都落在留白区内。
	var view := board(Vector2i(1280, 800))
	var camera := lens(view)
	Doll.frame(camera, built.span, 1.6)
	var area := safe(1.6)
	var outside := 0
	var x := .24
	while x <= built.span.x - .24 + 1e-6:
		var z := .24
		while z <= built.span.y - .24 + 1e-6:
			if not area.has_point(camera.unproject_position(Vector3(x, 0., z))) or not area.has_point(camera.unproject_position(crown(camera, Vector2(x, z)))): outside += 1
			z += .5
		x += .5
	expect(outside == 0, "可站位置有 %d 处的脚或头顶落在留白区外" % outside)
	view.queue_free()

## 远侧高墙后的盲区与半墙挡脚的窄条，用真实外壳量。
func _blind(built: Dictionary) -> void:
	var span: Vector2 = built.span
	var dir := Doll.back()
	var area := blind_area(built, dir)
	expect(area <= 1., "远侧高墙后的盲区 %.2f 平方米，超过 1 平方米" % area)
	var east: Array[AABB] = []
	for box in built.shell:
		if (box as AABB).end.x >= span.x - 2.5: east.append(box)
	var feet := 0
	var step := .1
	var x := .24
	while x <= span.x - .24 + 1e-6:
		var z := .24
		while z <= span.y - .24 + 1e-6:
			if not blocked(Vector3(x, Doll.HEAD, z), dir, east) and blocked(Vector3(x, .05, z), dir, east): feet += 1
			z += step
		x += step
	expect(feet * step * step <= 1.5, "半墙挡脚的窄条 %.2f 平方米，超过 1.5 平方米" % (feet * step * step))
	var k: float = 1280. / Doll._wide(span, 1.6, Rect2(Doll.SAFE.position / Doll.DESIGN, Doll.SAFE.size / Doll.DESIGN), Doll._axes()).width
	print("  推荐 %.0f°/%.0f°（8×6 米）：盲区 %.2f 平方米，半墙挡脚 %.2f 平方米，西墙高段内立面 %.0f 像素、半墙内立面 %.0f 像素，后墙 %.0f 像素高，脸宽比 %.3f" % [rad_to_deg(Doll.YAW), rad_to_deg(Doll.PITCH), area, feet * step * step, 2.54 * sin(Doll.YAW) * k, (span.y - 2.54) * sin(Doll.YAW) * k, 2.48 * cos(Doll.PITCH) * k, cos(Doll.YAW)])
	expect(2.54 * sin(Doll.YAW) * k >= 80., "露出的一侧墙太窄，只有 %.0f 像素" % (2.54 * sin(Doll.YAW) * k))
	expect(2.48 * cos(Doll.PITCH) * k >= 165., "后墙太矮，只有 %.0f 像素" % (2.48 * cos(Doll.PITCH) * k))
	expect(Doll.HEAD * k >= 65., "全景里伙伴不足 65 像素高，只有 %.1f" % (Doll.HEAD * k))
	expect(cos(Doll.YAW) >= .9, "卡片不跟随时脸宽比不足 0.9")
	expect(absf(rad_to_deg(Doll.YAW) - 24.) < .05 and absf(rad_to_deg(Doll.PITCH) - 34.) < .05, "推荐值应为 24°/34°")
	expect(Doll.PITCH < .70, "俯角应低于原全景的 40°")

func targets(span: Vector2) -> Array:
	var edge := Vector2(.24, .24)
	return [span * .5, Vector2(span.x * .5, span.y - .5), edge, Vector2(span.x - .24, .24), span - edge, Vector2(.24, span.y - .24),
		Vector2(span.x * .5, .24), Vector2(span.x * .5, span.y - .24), Vector2(span.x * .79, span.y * .34), Vector2(span.x * .25, span.y * .7)]

## 近景：脚底对准 AIM（离前檐不到 2.6 米时按 FRONT 往下让），头顶与周围地面入镜，朝向不变、宽度变小。
func _focus() -> void:
	for which in Hearth.SIZES.size():
		var span: Vector2 = Hearth.SIZES[which]
		for pixels in SCREENS:
			var aspect: float = pixels.x / float(pixels.y)
			var view := board(pixels)
			var camera := lens(view)
			var area := safe(aspect)
			Doll.frame(camera, span, aspect)
			var wide_size := camera.size
			var wide_basis := camera.basis
			var off_aim := 0
			var out := 0
			var short := 0
			for spot in targets(span):
				Doll.frame(camera, span, aspect, spot, 1.)
				var tag := "%d×%d 米 %d×%d 聚焦 %s" % [int(span.x), int(span.y), pixels.x, pixels.y, spot]
				var feet := camera.unproject_position(Vector3(spot.x, 0., spot.y))
				var head := camera.unproject_position(crown(camera, spot))
				if not area.has_point(feet) or not area.has_point(head): out += 1
				if feet.distance_to(head) < 150.: short += 1
				if spot.y <= span.y - 2.6:
					var aim := area.position + Doll.AIM * area.size
					if feet.distance_to(aim) > .5: off_aim += 1
				for i in 12:
					var ring: Vector2 = spot + Vector2.from_angle(TAU * i / 12.) * .6
					if not area.has_point(camera.unproject_position(Vector3(ring.x, 0., ring.y))): out += 1
				expect(camera.size < wide_size and camera.basis.is_equal_approx(wide_basis), tag + " 近景应更近且朝向不变")
			expect(out == 0, "%d×%d 米 %d×%d 近景有 %d 处脚、头顶或周围地面出了留白区" % [int(span.x), int(span.y), pixels.x, pixels.y, out])
			expect(short == 0, "%d×%d 米 %d×%d 近景里伙伴不足 150 像素高" % [int(span.x), int(span.y), pixels.x, pixels.y])
			expect(off_aim == 0, "%d×%d 米 %d×%d 近景有 %d 处脚底没对准 AIM" % [int(span.x), int(span.y), pixels.x, pixels.y, off_aim])
			view.queue_free()
	print("  近景：留白区竖向 %.1f 米，伙伴约 %.0f 像素高" % [Doll.CLOSE, Doll.HEAD * Doll.SAFE.size.y / Doll.CLOSE])

## 推近与返回：宽度按对数、注视点线性、朝向不变，两端原样落在全景和近景。
func _blend() -> void:
	var view := board(Vector2i(1280, 800))
	var camera := lens(view)
	var span := Vector2(8, 6)
	var area := safe(1.6)
	for spot in [Vector2(6.3, 2.01), Vector2(4, 5.5), Vector2(2.24, 2.18)]:
		Doll.frame(camera, span, 1.6)
		var start := camera.global_transform
		var start_size := camera.size
		Doll.frame(camera, span, 1.6, spot, 1.)
		var goal := camera.global_transform
		var goal_size := camera.size
		var broken := [0, 0, 0, 0]
		var last := INF
		var steps := 100
		for i in steps + 1:
			var w := i / float(steps)
			Doll.frame(camera, span, 1.6, spot, w)
			if camera.size > last + 1e-9: broken[0] += 1
			last = camera.size
			if absf(camera.size - start_size * pow(goal_size / start_size, w)) > 1e-5 * start_size: broken[1] += 1
			if camera.position.distance_to(start.origin.lerp(goal.origin, w)) > 1e-4 or not camera.basis.is_equal_approx(start.basis): broken[2] += 1
			if not area.has_point(camera.unproject_position(Vector3(spot.x, 0., spot.y))) or not area.has_point(camera.unproject_position(crown(camera, spot))): broken[3] += 1
		expect(broken[0] == 0 and broken[1] == 0 and broken[2] == 0 and broken[3] == 0, "聚焦 %s 推近过程：变宽 %d、偏离对数 %d、位移或朝向 %d、出画 %d" % [spot, broken[0], broken[1], broken[2], broken[3]])
		Doll.frame(camera, span, 1.6, spot, 0.)
		expect(camera.global_transform == start and camera.size == start_size, "聚焦 %s weight 0 应回到原全景" % spot)
		Doll.frame(camera, span, 1.6, spot, 1.)
		expect(camera.global_transform == goal and camera.size == goal_size, "聚焦 %s weight 1 应落在近景" % spot)
		for pair in [[-INF, 0.], [-0.5, 0.], [NAN, 0.], [1.5, 1.], [INF, 1.]]:
			Doll.frame(camera, span, 1.6, spot, pair[0])
			var want_transform := goal if pair[1] == 1. else start
			var want_size := goal_size if pair[1] == 1. else start_size
			expect(camera.global_transform == want_transform and camera.size == want_size, "聚焦 %s weight %s 应按 %s 取整到端点" % [spot, pair[0], pair[1]])
		for bad in [Vector2(-1, -1), Vector2(3, -1), Vector2(-3, 2), Vector2(NAN, 2), Vector2(INF, 2)]:
			Doll.frame(camera, span, 1.6, bad, .7)
			expect(camera.global_transform == start and camera.size == start_size, "无效焦点 %s 应取全景" % bad)
	# 结果只取决于参数，与相机之前的状态无关。
	Doll.frame(camera, span, 1.6, Vector2(6.3, 2.01), .37)
	var plain := camera.global_transform
	var plain_size := camera.size
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 70.
	camera.size = .5
	camera.rotation = Vector3(1.2, -2.3, .4)
	camera.position = Vector3(19, 9, -7)
	Doll.frame(camera, span, 1.6, Vector2(6.3, 2.01), .37)
	expect(camera.global_transform == plain and camera.size == plain_size and camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "带旧状态的相机应得到相同取景")
	view.queue_free()

## 屏幕点逆算回地面：走 home.gd 用的 Walk.ground，各种房间、横屏和推近程度下偏差不超过 2 毫米。
func _inverse() -> void:
	var walk := Walk.new()
	var misses := 0
	var samples := 0
	var worst := 0.
	for which in Hearth.SIZES.size():
		var span: Vector2 = Hearth.SIZES[which]
		for pixels in SCREENS:
			var aspect: float = pixels.x / float(pixels.y)
			var view := board(pixels)
			var camera := lens(view)
			for w in [0., .25, .5, .75, 1.]:
				Doll.frame(camera, span, aspect, Vector2(span.x * .79, span.y * .34), w)
				var x := -1.
				while x <= span.x + 1.:
					var z := -1.
					while z <= span.y + 1.:
						var got: Vector2 = walk.ground(camera, camera.unproject_position(Vector3(x, 0., z)))
						var miss := got.distance_to(Vector2(x, z))
						samples += 1
						worst = maxf(worst, miss)
						if miss > .002: misses += 1
						z += .5
					x += .5
			view.queue_free()
	expect(misses == 0, "逆算回地面有 %d/%d 处偏差超过 2 毫米" % [misses, samples])
	print("  逆算：%d 个采样点，最大偏差 %.5f 米" % [samples, worst])

## 异常参数不产生 NaN，也不改变朝向。
func _robust() -> void:
	var view := board(Vector2i(1280, 800))
	var camera := lens(view)
	var bad := 0
	for span in [Vector2.ZERO, Vector2(-5, 3), Vector2(NAN, 6), Vector2(8, INF)]:
		for aspect in [0., -1.6, NAN, .5, 9.]:
			for spot in [Vector2(-1, -1), Vector2(NAN, 2), Vector2(4, INF), Vector2(3.3, 4.4)]:
				Doll.frame(camera, span, aspect, spot, aspect)
				var b := camera.basis
				if not camera.position.is_finite() or not is_finite(camera.size) or camera.size <= 0. \
						or not b.x.is_finite() or not b.y.is_finite() or not b.z.is_finite() \
						or absf(b.determinant() - 1.) > 1e-6 or absf(b.x.length() - 1.) > 1e-6 or absf(b.y.length() - 1.) > 1e-6 or absf(b.z.length() - 1.) > 1e-6:
					bad += 1
	expect(bad == 0, "异常参数有 %d 次给出无效取景" % bad)
	Doll.frame(null, Vector2(8, 6), 1.6)
	view.queue_free()

## 真实 home.tscn：房间不压按钮，卡片转到 YAW 后正对相机并完整入镜，背景板铺满，点地逆算准确。
func _home() -> void:
	var base := "user://doll-camera-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var stage := Home.new()
	stage.save_path = base + ".cfg"
	stage.photo_path = base + ".png"
	var holder: SubViewport = null
	for pixels in [Vector2i(1280, 800), Vector2i(1720, 800), Vector2i(1280, 960)]:
		var view := board(pixels)
		if holder == null: view.add_child(stage)
		else:
			holder.remove_child(stage)
			view.add_child(stage)
		holder = view
		stage.set_process(false)
		stage._fit_screen()
		for i in 30: stage._process(1. / 60.)
		await process_frame
		await process_frame
		var aspect: float = pixels.x / float(pixels.y)
		Doll.frame(stage.camera, stage.span, aspect)
		stage.backdrop.update_size()
		var tag := "home.tscn %d×%d" % [pixels.x, pixels.y]
		expect(stage.span == Vector2(8, 6) and stage.mode == "free", tag + " 应停在默认客厅")
		expect(stage.get_viewport().get_visible_rect().size == Vector2(pixels), tag + " 视口尺寸不符")
		var area := safe(aspect)
		var outline := hull(stage.camera, AABB(Vector3(-Doll.RIM, -Doll.BASE, -Doll.RIM), Vector3(stage.span.x + Doll.RIM * 2., Doll.WALL + Doll.BASE, stage.span.y + Doll.RIM * 2.)))
		var bars := [stage.title]
		for bar in [stage.tabs, stage.row, stage.rail]:
			if bar.is_visible_in_tree(): bars += bar.get_children()
		var tight := INF
		var tested := 0
		for widget in bars:
			if not widget.is_visible_in_tree(): continue
			tested += 1
			tight = minf(tight, gap(outline, Rect2(widget.get_global_rect().position + stage.hud.offset, widget.get_global_rect().size).grow(2.)))
		expect(tested >= 10 and tight >= 2., tag + " 房间离按钮太近或相压，最近 %.1f 像素（核对了 %d 个控件）" % [tight, tested])
		for card in stage.cast.sprites:
			card.rotation.y = Doll.YAW
		stage._perform(Doll.PITCH)
		for i in 5:
			var card: Sprite3D = stage.cast.sprites[i]
			expect(card.global_basis.z.dot(stage.camera.global_basis.z) > .9999, tag + " 伙伴 %d 的卡片没有正对相机" % i)
			for corner in corners(card.global_transform * card.get_aabb()):
				expect(area.has_point(stage.camera.unproject_position(corner)), tag + " 伙伴 %d 的卡片出了留白区" % i)
		var low := Vector2(INF, INF)
		var high := -low
		for corner in corners(stage.backdrop.global_transform * stage.backdrop.get_aabb()):
			var at := stage.camera.unproject_position(corner)
			low = low.min(at)
			high = high.max(at)
		expect(Rect2(low, high - low).encloses(Rect2(Vector2.ZERO, Vector2(pixels))), tag + " 背景板没有铺满视口")
		for spot in Home.SPOTS:
			var got: Vector2 = stage.ground(stage.camera.unproject_position(Vector3(spot.x, 0., spot.y)))
			expect(got.distance_to(spot) < .002, tag + " 点地逆算 %s 偏到 %s" % [spot, got])
		print("  %s：房间离最近按钮 %.0f 像素，伙伴脚底在画面里的位置 %s" % [tag, tight, stage.camera.unproject_position(stage.poses[0]).round()])
	stage.queue_free()
	await process_frame
	for ext in [".cfg", ".png"]:
		if FileAccess.file_exists(base + ext): DirAccess.remove_absolute(base + ext)
	# Dummy 音频线程在节点释放后还需一轮混音来归还最后的样本。
	await create_timer(.15).timeout

func run() -> void:
	var started := Time.get_ticks_msec()
	var built := build(0)
	_tune(built)
	_faces(built)
	_blind(built)
	var view := board(Vector2i(1280, 800))
	var camera := lens(view)
	var again := 0
	var began := Time.get_ticks_usec()
	for i in 2000:
		Doll.frame(camera, built.span, 1.6, Vector2(4 + i % 5, 3), i % 101 / 100.)
		if i % 500 == 0: again += 1
	var spent := (Time.get_ticks_usec() - began) / 2000.
	expect(spent < 300., "每帧取景耗时 %.0f 微秒，超过 300 微秒" % spent)
	view.queue_free()
	built.room.queue_free()
	await process_frame
	await _fit()
	_focus()
	_blend()
	_inverse()
	_robust()
	await _home()
	print("Doll camera: %d checks, %d failed；每帧取景 %.0f 微秒，共 %.1f 秒" % [checks, failures, spent, (Time.get_ticks_msec() - started) / 1000.])
	quit(1 if failures else 0)
