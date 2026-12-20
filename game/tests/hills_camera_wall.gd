extends SceneTree
## 山镇街头镜头贴墙回归，只读 town 接口，不改游戏逻辑与地图。
## 判据：街头跟随时镜头留在全部房屋壳外；自动俯角不超过 LIMIT，另报 WALL_STEEP；
## 领队入镜、镜头不入地、楼体挡住领队视线时已开窗；离墙后回到原俯仰与距离；
## 右拖、滚轮和 Home 在开阔处与贴墙处都按输入生效。
## 覆盖：面包房验收点 (119,29.52) 十六向与沿墙横走、81 处门前和 9 个定位点八向、
## 全镇墙边三档距离、外墙角、两条窄巷、贴墙原地转镜、走向墙再离开、手调、廊下与沿廊，
## 以及鸟瞰、地图、斜俯视、逐栋巡览和近看返回街头。
## 开阔站位须同时满足背后无楼体、平地、队尾不触发拉远，只在这种站位和朝向上要求严格等于手调值。
## 用法：Godot --headless --audio-driver Dummy --path game --script res://tests/hills_camera_wall.gd
## 追加 -- --quick 只查门前、定位点、验收点、窄巷、四栋靠墙与交接；追加 -- --strict 把受限机位计为失败。
## 受限机位指站位本身落在房屋壳体包围盒内，只在非矩形轮廓的住宅旁出现。
const LIMIT := 0.38
const ACCEPT := Vector2(119, 29.52)
const STEP := 1.0 / 60.0
const SPEED := 3.5 * STEP
const ALLEYS := [
	[Vector2(48.6, 103.7), Vector2(48.6, 86.8), Vector2(48.6, 83.0), Vector2(48.6, 78.11)],
	[Vector2(120.4, 101.0), Vector2(120.4, 91.0), Vector2(120.4, 89.5), Vector2(122.6, 87.3), Vector2(122.6, 82.9)]]
const GALLERY := [Vector2(113, 49), Vector2(120, 47.5), Vector2(127, 46), Vector2(134, 46.5), Vector2(141, 47), Vector2(145.5, 49.5), Vector2(150, 52), Vector2(127, 49), Vector2(127, 52)]
const WALK := ["05", "01", "02", "03", "N02", "N03", "L01", "L02", "N42", "C01", "H05", "N11"]
const MANUAL := [[.045, 4.], [.045, 9.], [.045, 15.], [.6, 4.], [.6, 9.], [.6, 15.], [1.33, 4.], [1.33, 9.], [1.33, 15.]]
var town
var quick := false
var strict := false
var poses := 0
var limited := 0
var total := 0
var samples := 0
var pitch0 := 0.0
var reach0 := 0.0
var steep: Variant = null
var counts: Dictionary = {}
var fails: Dictionary = {}
var notes: Dictionary = {}
var models: Dictionary = {}
var roof := PackedVector3Array()

func _initialize() -> void:
	_run.call_deferred()

func fail(kind: String, note: String) -> void:
	total += 1
	counts[kind] = int(counts.get(kind, 0)) + 1
	if not fails.has(kind): fails[kind] = []
	if (fails[kind] as Array).size() < 8: (fails[kind] as Array).append(note)

func _tilt() -> float:
	var rot: Vector3 = town.view.rotation
	return -rot.x

func _arm() -> float:
	return (town.view.position as Vector3).distance_to(town.look as Vector3)

func _perspective() -> bool:
	return town.view.projection == Camera3D.PROJECTION_PERSPECTIVE

# 在 at 站定并按街头跟随摆好队伍。不可站的点返回 false。
func _stand(at: Vector2) -> bool:
	if not bool(town.walkable(at)): return false
	town.reset_at(at)
	if town.pos != at: return false
	town.street_view = true
	town.street_pitch = town.STREET_TILT
	town.street_reach = town.STREET_REACH
	town.scenic_offset = Vector3.ZERO
	return true

# light 为真时只重算镜头，适合大批量扫描。镜头朝向取自 _shot_yaw，
# 平时由 _process 在近看结束后同步，这里不经过 _process，须先同步再算。
func _aim(yaw: float, light: bool) -> void:
	town.yaw = yaw
	if light:
		town._shot_yaw = yaw
		town._camera(0.)
	else:
		town._process(0.)

func _sweep(label: String, yaws: int, light: bool) -> void:
	for j in yaws:
		_aim(float(j) * TAU / yaws, light)
		_check("%s 朝向%d" % [label, j])

func _inside(cam: Vector3) -> Dictionary:
	for item in town.occluders:
		var lot: Dictionary = item
		if not lot.has("shell"): continue
		var box: AABB = lot.shell
		if box.has_point((lot.world_to_lot as Transform3D) * cam): return lot
	return {}

# 站位本身是否落在某栋房屋的壳体余量内。这时镜头无法既贴近队伍又留在该壳外。
func _embedded(id: String) -> bool:
	for item in town.occluders:
		var lot: Dictionary = item
		if not lot.has("shell") or String(lot.mesh.name) != "Lot_" + id: continue
		var box: AABB = (lot.shell as AABB).grow(.18)
		return box.has_point((lot.world_to_lot as Transform3D) * (town.look as Vector3))
	return false

func _shape(mesh: MeshInstance3D) -> TriangleMesh:
	if not models.has(mesh):
		var surface := TriangleMesh.new()
		models[mesh] = surface if surface.create_from_faces(mesh.mesh.get_faces()) else null
	return models[mesh]

# 每个机位的通用判据。开窗只读取几何并补算一次 _shade，不改镜头与队伍。
func _check(tag: String) -> void:
	poses += 1
	var cam: Vector3 = town.view.position
	var tilt := _tilt()
	var arm := _arm()
	# 自动俯角只在默认俯仰下统计，手调后的俯角是玩家输入。
	if is_equal_approx(float(town.street_pitch), pitch0): notes["自动俯角最大"] = maxf(float(notes.get("自动俯角最大", 0.)), tilt)
	notes["机臂最长"] = maxf(float(notes.get("机臂最长", 0.)), arm)
	notes["视场最小"] = minf(float(notes.get("视场最小", 180.)), float(town.view.fov))
	if not _perspective(): fail("街头未用透视", tag)
	# 玩家自己调到比上限更陡时照按手调值，只约束自动抬高的部分。
	if tilt > maxf(LIMIT, float(town.street_pitch)) + 1e-4: fail("自动俯角超过上限", "%s 俯角 %.3f" % [tag, tilt])
	var leader: Vector3 = town.party.leader
	if not town.view.is_position_in_frustum(leader) or not town.view.is_position_in_frustum(leader + Vector3.UP * .42):
		fail("领队离屏", "%s 俯角 %.2f 机臂 %.1f" % [tag, tilt, arm])
	if cam.y < float(town.ground_y(Vector2(cam.x, cam.z))) - .001: fail("镜头低于地表", tag)
	var inside := _inside(cam)
	if not inside.is_empty():
		var id := String((inside.mesh as MeshInstance3D).name).trim_prefix("Lot_")
		var where := "%s 进入 %s %s" % [tag, id, str(cam)]
		if Geometry2D.is_point_in_polygon(Vector2(cam.x, cam.z), town.sites[id].outline):
			fail("镜头入墙", where)
		elif strict or not _embedded(id): fail("镜头陷入壳体", where)
		else: limited += 1
	var head := leader + Vector3.UP
	for item in town.occluders:
		var lot: Dictionary = item
		if not lot.has("shell"): continue
		if (lot.box as AABB).intersects_segment(head, cam) == null: continue
		var mesh: MeshInstance3D = lot.mesh
		var shape := _shape(mesh)
		if shape == null or shape.intersect_segment(head, cam).is_empty(): continue
		town._shade()
		var rect: Variant = mesh.get_instance_shader_parameter("window_rect")
		var uv: Vector2 = town.view.unproject_position(head) / town.get_viewport().get_visible_rect().size
		var open := bool(town._fade_keys.has(mesh))
		if open and rect is Vector4:
			open = ((uv - Vector2(rect.x, rect.y)) / Vector2(rect.z, rect.w)).length() < .9
		if not open: fail("视线被楼体挡住且未开窗", "%s 挡在 %s 后" % [tag, String(mesh.name).trim_prefix("Lot_")])
		else: notes["开窗机位"] = int(notes.get("开窗机位", 0)) + 1

# 独立于相机模块的净空：站位沿单位射线到最近房屋的距离，不指向房屋时为 60。
# 站位落在某栋壳体包围盒的余量内时，包围盒大于真实轮廓，改按墙线。
func _free(ray: Vector3) -> float:
	var aim: Vector3 = town.look
	var best := 60.
	var flat := Vector2(ray.x, ray.z)
	for item in town.occluders:
		var lot: Dictionary = item
		if not lot.has("shell"): continue
		var to_lot: Transform3D = lot.world_to_lot
		var box: AABB = (lot.shell as AABB).grow(.18)
		var local: Vector3 = to_lot * aim
		if box.has_point(local):
			if flat.length() < 1e-6: continue
			var loop: PackedVector2Array = town.sites[String(lot.mesh.name).trim_prefix("Lot_")].outline
			var gap := _wall_gap(loop, Vector2(aim.x, aim.z), flat.normalized())
			if is_finite(gap): best = minf(best, maxf(0., gap - .38) / flat.length())
			continue
		var span: Vector3 = to_lot.basis * ray
		var enter := 0.
		var leave := 1.e9
		var hit := true
		for axis in 3:
			var start: float = local[axis]
			var delta: float = span[axis]
			if absf(delta) < 1e-6:
				if start < box.position[axis] or start > box.end[axis]:
					hit = false
					break
				continue
			var near_t: float = (box.position[axis] - start) / delta
			var far_t: float = (box.end[axis] - start) / delta
			enter = maxf(enter, minf(near_t, far_t))
			leave = minf(leave, maxf(near_t, far_t))
		if hit and enter <= leave and enter < best: best = enter
	return best

# 射线水平投影与墙线的最近交点到站位的水平距离，不指向该房屋时为 INF。
func _wall_gap(loop: PackedVector2Array, origin: Vector2, dir: Vector2) -> float:
	var far := origin + dir * 60.
	var best := INF
	for i in loop.size():
		var at: Variant = Geometry2D.segment_intersects_segment(origin, far, loop[i - 1], loop[i])
		if at != null: best = minf(best, (at as Vector2).distance_to(origin))
	return best

# 队尾在镜头后方的最远距离。超过 2.4 米时相机会为队尾拉远，这种朝向不算开阔。
func _tail_of(yaw: float) -> float:
	var back := Vector3(sin(yaw), 0., cos(yaw))
	var aim: Vector3 = town.look
	var tail := 0.
	for item in town.party.soles:
		tail = maxf(tail, ((item as Vector3) - aim).dot(back))
	return tail

# 镜头脚下不能比站位高出许多，背坡上的机位不算开阔。
func _flat(at: Vector2) -> bool:
	var cam: Vector3 = town.view.position
	return float(town.ground_y(Vector2(cam.x, cam.z))) <= float(town.ground_y(at)) + .3

# 站位在该朝向上是否真正开阔：背后没有楼体，平地，队尾不触发拉远。
func _open(yaw: float, at: Vector2, reach: float, pitch: float) -> bool:
	var ray := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	return _free(ray) >= reach + .05 and _tail_of(yaw) <= 2.4 and _flat(at)

# 某栋第一条长墙的外侧：p 为站位，n 为指向墙的外法线，t 为沿墙方向。没有可站处时为空。
func _side(h: Dictionary, off: float) -> Dictionary:
	var loop: PackedVector2Array = h.outline
	for i in loop.size():
		var a: Vector2 = loop[i]
		var b: Vector2 = loop[(i + 1) % loop.size()]
		var e := b - a
		if e.length() < 2.2: continue
		var normal := Vector2(-e.y, e.x).normalized()
		var mid := (a + b) * .5
		for s: float in [1., -1.]:
			var p := mid + normal * off * s
			if bool(town.walkable(p)) and not Geometry2D.is_point_in_polygon(p, loop):
				return {"p": p, "n": normal * s, "t": e.normalized()}
	return {}

func _fronts() -> void:
	var points: Array[Vector2] = []
	var labels: Array[String] = []
	for item in town.houses:
		var h: Dictionary = item
		points.append(h.stop)
		labels.append(String(h.id))
	for i in town.SPOTS.size():
		points.append(town.SPOTS[i])
		labels.append("定位%d" % i)
	for i in points.size():
		if not _stand(points[i]):
			fail("门前不可站", labels[i])
			continue
		_sweep("%s 门前" % labels[i], 8, false)

func _accept() -> void:
	if not _stand(ACCEPT):
		fail("验收点不可站", str(ACCEPT))
		return
	_aim(PI, false)
	_check("验收点 yaw=PI")
	print("ACCEPT | (119,29.52) yaw=PI | 俯角 %.3f 机臂 %.2f 视场 %.1f°" % [_tilt(), _arm(), float(town.view.fov)])
	_sweep("验收点", 16, false)
	# 镜头留在墙的一侧沿墙横走，再换到顺着墙看的两个朝向。
	for heading: float in [PI, PI * .5, -PI * .5]:
		if not _stand(ACCEPT): return
		_aim(heading, false)
		var last := ACCEPT.x
		for i in 240:
			town.pos = town.move_step(town.pos, Vector2(SPEED, 0.))
			var now: float = town.pos.x
			if now - last < 1e-5: break
			last = now
			town._process(STEP)
			_check("验收点沿墙横走 朝向%.0f°" % rad_to_deg(heading))
			if now > 125.: break

func _alley() -> void:
	for line in ALLEYS:
		var pts: Array = line
		for i in range(1, pts.size()):
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			var n := int(a.distance_to(b) / .6)
			for k in n:
				var p: Vector2 = a.lerp(b, (k + .5) / n)
				if not _stand(p): continue
				_sweep("窄巷 %s" % str(p), 8, true)

func _edges(off: float) -> void:
	for item in town.houses:
		var h: Dictionary = item
		var loop: PackedVector2Array = h.outline
		for i in loop.size():
			var a: Vector2 = loop[i]
			var b: Vector2 = loop[(i + 1) % loop.size()]
			var e := b - a
			if e.length() < 2.2: continue
			var normal := Vector2(-e.y, e.x).normalized()
			for k in 2:
				var mid := a.lerp(b, (k + .5) / 2.)
				for s: float in [1., -1.]:
					var p := mid + normal * off * s
					if not _stand(p) or Geometry2D.is_point_in_polygon(p, loop): continue
					_sweep("%s 墙边%.2f米" % [String(h.id), off], 8, true)

func _corners(extra: float) -> void:
	for item in town.houses:
		var h: Dictionary = item
		var loop: PackedVector2Array = h.outline
		var area := 0.
		for i in loop.size():
			area += loop[i].x * loop[(i + 1) % loop.size()].y - loop[(i + 1) % loop.size()].x * loop[i].y
		var orient := 1. if area > 0. else -1.
		for i in loop.size():
			var v: Vector2 = loop[i]
			var r1: Vector2 = loop[(i - 1 + loop.size()) % loop.size()] - v
			var r2: Vector2 = loop[(i + 1) % loop.size()] - v
			var d := (Vector2(-r2.y, r2.x).normalized() - Vector2(-r1.y, r1.x).normalized()) * orient
			if d.length() < .2 or r1.length() < .3 or r2.length() < .3: continue
			d = d.normalized()
			var off := clampf(.5 / maxf(sin(absf(r1.angle_to(r2)) * .5), .25), .7, 2.)
			var p := v - d * (off + extra)
			if not _stand(p) or Geometry2D.is_point_in_polygon(p, loop): continue
			_sweep("%s 墙角%.1f米" % [String(h.id), extra], 8, true)

# 贴墙原地转镜一周，每帧 15 度。俯角逐帧变化超过 0.12 弧度记为跳变。
func _spin() -> void:
	for item in town.houses:
		var spot := _side(item, .6)
		if spot.is_empty() or not _stand(spot.p): continue
		_aim(0., false)
		var last := _tilt()
		for k in range(1, 25):
			town.yaw = float(k) * TAU / 24.
			town._process(STEP)
			_check("%s 转镜%03d°" % [String(item.id), k * 15])
			var tilt := _tilt()
			notes["转镜俯角帧差"] = maxf(float(notes.get("转镜俯角帧差", 0.)), absf(tilt - last))
			if absf(tilt - last) > .12: fail("转镜时俯角跳变", "%s 第%d步 %.3f→%.3f" % [String(item.id), k, last, tilt])
			last = tilt

# 从墙边沿法线找一处开阔地：镜头朝墙站定时背后没有楼体、是平地、队尾不拉远。
func _field(wall: Vector2, outward: Vector2) -> Dictionary:
	var yaw := atan2(outward.x, outward.y)
	for d: float in [9.5, 8.5, 7.5, 6.5, 5.5, 4.5]:
		var p := wall + outward * d
		if not _stand(p): continue
		_aim(yaw, false)
		if _open(yaw, p, reach0, pitch0): return {"p": p, "yaw": yaw}
	return {}

# 走向墙再退回开阔地：途中每帧守住判据，退回后两秒半内稳定在原俯仰与距离，
# 队伍站定后俯角不再回升。
func _recover(label: String, field: Dictionary, wall: Vector2) -> void:
	var open: Vector2 = field.p
	if not _stand(open): return
	_aim(float(field.yaw), false)
	var frames := 0
	while float(town.pos.distance_to(wall)) > .04 and frames < 300:
		town.pos = town.move_step(town.pos, (wall - (town.pos as Vector2)).limit_length(SPEED))
		town._process(STEP)
		frames += 1
		_check(label + " 靠墙")
	if float(town.pos.distance_to(wall)) > .3:
		notes["靠墙途中受阻"] = int(notes.get("靠墙途中受阻", 0)) + 1
		return
	notes["贴墙俯角最大"] = maxf(float(notes.get("贴墙俯角最大", 0.)), _tilt())
	notes["贴墙机臂最长"] = maxf(float(notes.get("贴墙机臂最长", 0.)), _arm())
	var since := -1.
	var calm := 0.
	var low := -1.
	var settled := -1.
	var last := _tilt()
	var last_arm := _arm()
	frames = 0
	while frames < 480 and settled < 0.:
		if float(town.pos.distance_to(open)) > .04:
			town.pos = town.move_step(town.pos, (open - (town.pos as Vector2)).limit_length(SPEED))
		town._process(STEP)
		frames += 1
		_check(label + " 离墙")
		if float(town.pos.distance_to(open)) > .04: continue
		since = 0. if since < 0. else since + STEP
		var tilt := _tilt()
		# 队伍停下四分之一秒后重新排开，之前队尾仍在收拢，不判回升。
		if since >= .35:
			low = tilt if low < 0. else minf(low, tilt)
			if tilt > low + .03: fail("站定后俯角回升", "%s 俯角 %.3f→%.3f" % [label, low, tilt])
		calm = calm + STEP if absf(tilt - last) < .003 and absf(_arm() - last_arm) < .01 else 0.
		last = tilt
		last_arm = _arm()
		if calm >= .3 and absf(tilt - pitch0) < .01 and absf(_arm() - reach0) < .03: settled = since
		if since > 2.5: break
	if settled < 0.: fail("离墙后未及时稳定", "%s 俯角 %.3f 机臂 %.2f" % [label, _tilt(), _arm()])
	elif absf(_tilt() - pitch0) > .01 or absf(_arm() - reach0) > .03:
		fail("离墙后未回到原俯仰与距离", "%s 俯角 %.3f 机臂 %.2f" % [label, _tilt(), _arm()])
	else:
		notes["恢复用时"] = maxf(float(notes.get("恢复用时", 0.)), settled)
		samples += 1

# 贴墙站定后顺着墙走，镜头留在墙的一侧。
func _along(label: String, from: Vector2, dir: Vector2, yaw: float) -> void:
	if not _stand(from): return
	_aim(yaw, false)
	var last := from
	for i in 120:
		town.pos = town.move_step(town.pos, dir * SPEED)
		var now: Vector2 = town.pos
		if now.distance_to(last) < 1e-5: break
		last = now
		town._process(STEP)
		_check(label + " 沿墙走")

# 反向接近，让镜头实际落到墙后。末端有空间重新排成横队。
func _behind_wall() -> void:
	for id: String in ["01", "N03", "N11"]:
		var spot := _side(town.sites[id], .6)
		var p: Vector2
		var yaw := atan2(-float(spot.n.x), -float(spot.n.y))
		var start_count := samples
		for d: float in [9.5, 8.5, 7.5, 6.5, 5.5, 4.5]:
			p = spot.p + (spot.n as Vector2) * d
			if not _stand(p): continue
			_aim(yaw, false)
			var can_spread := true
			for offset: Vector2 in town.party.ARC:
				for step in range(1, 7):
					if not town.walkable(p + offset * (step / 6.)): can_spread = false
			if not can_spread or not _open(yaw, p, reach0, pitch0): continue
			_recover(id, {"p":p, "yaw":yaw}, spot.p)
			if samples > start_count: break
		if samples == start_count: fail("未完成镜头在墙后的往返", id)

# 逐栋靠墙：找到开阔站位的做走向墙再退回，全部顺着墙走一段。
func _paths(ids: Array, along: bool) -> void:
	var fields: Array[Dictionary] = []
	var walls: Array[Vector2] = []
	for item in ids:
		var id := String(item)
		var spot := _side(town.sites[id], .6)
		if spot.is_empty(): continue
		var wall: Vector2 = spot.p
		var yaw := atan2((spot.n as Vector2).x, (spot.n as Vector2).y)
		var field := _field(wall, spot.n)
		if not field.is_empty():
			_recover(id, field, wall)
			fields.append(field)
		if along: _along(id, wall - (spot.t as Vector2) * 2.2, spot.t, yaw)
		walls.append(wall)
	notes["有开阔站位的栋数"] = fields.size()
	if fields.is_empty(): fail("找不到无遮挡的开阔站位", "%d 栋都没有" % ids.size())
	_manual(walls, fields)
	_inputs(walls, fields)

# 三档俯仰乘三档距离：开阔处严格等于手调值，贴墙处不压低、不改动比上限更大的俯角。
func _manual(walls: Array[Vector2], fields: Array[Dictionary]) -> void:
	var used := 0
	for item in MANUAL:
		var pitch: float = item[0]
		var reach: float = item[1]
		var ray := Vector3(0., sin(pitch), cos(pitch))
		for i in mini(4, fields.size()):
			var field: Dictionary = fields[i]
			if not _stand(field.p): continue
			town.street_pitch = pitch
			town.street_reach = reach
			for j in 8:
				var yaw := float(j) * TAU / 8.
				_aim(yaw, false)
				var tag := "手调 俯%.2f 距%.0f 开阔%d 朝向%d" % [pitch, reach, i, j]
				_check(tag)
				# 换朝向后可能对着别的楼、坡或队尾，只在该朝向真正开阔时要求严格等于手调值。
				if not _open(yaw, field.p, reach, pitch): continue
				used += 1
				if absf(_tilt() - pitch) > 2e-3: fail("开阔处未按手调俯仰", "%s 实得 %.3f" % [tag, _tilt()])
				if absf(_arm() - reach) > .03: fail("开阔处未按手调距离", "%s 实得 %.2f" % [tag, _arm()])
		for i in mini(6, walls.size()):
			if not _stand(walls[i]): continue
			town.street_pitch = pitch
			town.street_reach = reach
			for j in 8:
				_aim(float(j) * TAU / 8., false)
				var tag := "手调 俯%.2f 距%.0f 贴墙%d 朝向%d" % [pitch, reach, i, j]
				_check(tag)
				var tilt := _tilt()
				if tilt < pitch - 2e-3: fail("贴墙时压低了手调俯仰", tag)
				if pitch > LIMIT and absf(tilt - pitch) > 2e-3: fail("贴墙时改动了更大的手调俯角", "%s 实得 %.3f" % [tag, tilt])
	notes["手调开阔样本"] = used
	if used < (8 if quick else 24): fail("开阔的手调样本不足", "只有 %d 个站位朝向同时无楼体、平地、队尾不拉远" % used)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	town._input(event)

func _drag(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	town.rotating = true
	town._input(event)
	town.rotating = false

func _wheel(code: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = code
	event.pressed = true
	town._input(event)

# 右拖、滚轮与 Home 在贴墙处逐项生效，Home 在开阔处恢复默认俯仰与距离。
func _inputs(walls: Array[Vector2], fields: Array[Dictionary]) -> void:
	if not walls.is_empty() and _stand(walls[0]):
		_aim(PI, false)
		for rel: Vector2 in [Vector2(0, 120), Vector2(-200, 0), Vector2(0, -300), Vector2(140, 60)]:
			var before_p: float = town.street_pitch
			var before_y: float = town.yaw
			_drag(rel)
			var want_p := clampf(before_p + rel.y * .005, .045, 1.33)
			var want_y := before_y - rel.x * .007
			if absf(float(town.street_pitch) - want_p) > 1e-4 or absf(angle_difference(float(town.yaw), want_y)) > 1e-4:
				fail("右拖未按输入修改俯仰或朝向", str(rel))
			town._process(STEP)
			_check("右拖 %s" % str(rel))
			if _tilt() < float(town.street_pitch) - 2e-3: fail("右拖后俯角低于手调值", str(rel))
		var before_r: float = town.street_reach
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
		if absf(float(town.street_reach) - clampf(before_r + .78, 4., 15.)) > 1e-4: fail("滚轮未拉远", "实得 %.2f" % float(town.street_reach))
		town._process(STEP)
		_check("滚轮拉远")
		_wheel(MOUSE_BUTTON_WHEEL_UP)
		_wheel(MOUSE_BUTTON_WHEEL_UP)
		if absf(float(town.street_reach) - clampf(before_r - .78, 4., 15.)) > 1e-4: fail("滚轮未收近", "实得 %.2f" % float(town.street_reach))
		town._process(STEP)
		_check("滚轮收近")
		_key(KEY_HOME)
		if absf(float(town.street_pitch) - pitch0) > 1e-6 or absf(float(town.street_reach) - reach0) > 1e-6 or absf(float(town.yaw)) > 1e-6:
			fail("Home 未复位", "贴墙处")
		town._process(STEP)
		_check("贴墙处 Home 复位")
	if not fields.is_empty() and _stand((fields[0].p as Vector2)):
		town.street_pitch = 1.1
		town.street_reach = 11.
		_aim(float(fields[0].yaw), false)
		_key(KEY_HOME)
		town._process(0.)
		if absf(_tilt() - pitch0) > 1e-3 or absf(_arm() - reach0) > .02: fail("Home 后未回到默认俯仰与距离", "开阔处 俯角 %.3f 机臂 %.2f" % [_tilt(), _arm()])

# 廊顶和梁柱保持实形：镜头不开窗，领队到镜头的视线不穿廊顶。
# 沿廊转镜和廊下九处站位均检测最近柱距。
func _cover(gallery: MeshInstance3D, tag: String) -> void:
	var eye: Vector3 = town.view.position
	var nearest := 99.
	for post in town.gallery_posts:
		nearest = minf(nearest, Vector2(eye.x, eye.z).distance_to(post))
	if nearest <= .35: fail("镜头贴柱", tag)
	notes["廊下最近柱距"] = minf(float(notes.get("廊下最近柱距", 99.)), nearest)
	var aperture: Variant = gallery.get_instance_shader_parameter("window_rect")
	if town._fade_keys.has(gallery) or (aperture != null and aperture != Vector4.ZERO): fail("游廊被裁切", tag)
	var head: Vector3 = town.xyz(town.pos, 1.18)
	for i in range(0, roof.size(), 3):
		if Geometry3D.segment_intersects_triangle(head, eye, roof[i], roof[i + 1], roof[i + 2]) != null:
			fail("廊顶遮住领队", tag)
			break

func _gallery() -> void:
	var gallery: MeshInstance3D = town.get_node_or_null("LakesideGallery")
	if gallery == null:
		fail("缺少游廊", "LakesideGallery")
		return
	var faces: PackedVector3Array = gallery.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		if minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y)) < 9.: continue
		roof.append(faces[i])
		roof.append(faces[i + 1])
		roof.append(faces[i + 2])
	for at in GALLERY:
		var p: Vector2 = at
		if not _stand(p):
			fail("廊下不可站", str(p))
			continue
		for j in 12:
			_aim(float(j) * TAU / 12., false)
			_check("廊下 %s 朝向%d" % [str(p), j])
			_cover(gallery, "廊下 %s 朝向%d" % [str(p), j])
	if _stand(Vector2(134, 46.5)):
		for i in 81:
			_aim(PI * .5 + (i - 40) * .01, false)
			_check("沿廊 %d" % i)
			_cover(gallery, "沿廊 %d" % i)

# 鸟瞰、地图、斜俯视、逐栋巡览和近看返回街头后，镜头立即满足全部判据。
func _handover() -> void:
	if not _stand(ACCEPT): return
	_aim(PI, false)
	_key(KEY_V)
	town._process(0.)
	if not bool(town.overview) or _perspective(): fail("未进入鸟瞰", str(ACCEPT))
	_key(KEY_V)
	town._process(0.)
	_check("鸟瞰返回街头")
	_key(KEY_TAB)
	town._process(0.)
	if not bool(town.map_open): fail("未展开地图", str(ACCEPT))
	_key(KEY_TAB)
	town._process(0.)
	_check("地图收起后")
	_key(KEY_C)
	town._process(0.)
	if bool(town.street_view) or _perspective(): fail("未切到斜俯视", str(ACCEPT))
	_key(KEY_C)
	town._process(0.)
	_check("斜俯视返回街头")
	var count: int = preload("res://mill_hills/designs.gd").RECORDS.size()
	for i in count:
		_key(KEY_PAGEDOWN)
		town._process(0.)
		if town.scenic_offset == Vector3.ZERO: continue
		town.scenic_offset = Vector3.ZERO
		town._process(0.)
		_check("巡览第%d栋回跟随" % i)
	for id: String in ["05", "01", "02", "03", "L01", "N42"]:
		var stop: Vector2 = town.sites[id].stop
		if not _stand(stop): continue
		town.interact()
		if String(town.focus) != id:
			fail("未能近看", id)
			continue
		for i in 60:
			town._process(STEP)
			if float(town.fader) >= 1.: break
		_key(KEY_ESCAPE)
		var frames := 0
		while (String(town.focus) != "" or float(town.fader) > 0.) and frames < 150:
			town._process(STEP)
			frames += 1
		_check("近看返回 " + id)

func _report() -> void:
	var kinds := counts.keys()
	kinds.sort()
	for k in kinds:
		print("FAIL | %s: %d" % [str(k), int(counts[k])])
		for note in (fails[k] as Array): print("  - " + str(note))
	if limited > 0: print("UNTESTED | 受限机位（站位落在壳体包围盒内，镜头同在壳内）: %d" % limited)
	var keys := notes.keys()
	keys.sort()
	var line := "INFO"
	for k in keys: line += "  %s=%s" % [str(k), str(snappedf(float(notes[k]), .001))]
	print(line)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--quick": quick = true
		elif a == "--strict": strict = true
	town = load("res://mill_hills/hills.tscn").instantiate()
	root.add_child(town)
	await process_frame
	town.set_process(false)
	pitch0 = town.STREET_TILT
	reach0 = town.STREET_REACH
	steep = (town.get_script() as Script).get_script_constant_map().get("WALL_STEEP")
	print("=== hills_camera_wall | %s | 自动俯角上限 WALL_STEEP=%s 验收上限 %.2f | 默认俯仰 %.2f 距离 %.1f ===" % ["精简" if quick else "全量", "未声明" if steep == null else str(steep), LIMIT, pitch0, reach0])
	if steep is float and float(steep) > LIMIT + 1e-6: fail("上限常量超过验收上限", "WALL_STEEP=%s" % str(steep))
	_fronts()
	_accept()
	_alley()
	if quick:
		_paths(WALK.slice(0, 4), false)
	else:
		for off: float in [.55, 1.3, 2.4]: _edges(off)
		for extra: float in [0., .7]: _corners(extra)
		_spin()
		_behind_wall()
		_paths(town.houses.map(func(h: Dictionary) -> String: return String(h.id)), true)
	_gallery()
	_handover()
	_report()
	print("RESULT: %s (fails=%d, limited=%d, poses=%d, 恢复与手调开阔样本=%d)" % ["FAIL" if total > 0 else "PASS", total, limited, poses, samples])
	print("CAMERA_WALL failures=%d" % total)
	quit(1 if total > 0 else 0)
