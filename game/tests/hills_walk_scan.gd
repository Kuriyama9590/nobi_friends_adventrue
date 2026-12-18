extends SceneTree
## 山镇走点回归：逐栋 h.stop 与 9 个 SPOTS 的 8 向机位检查、鸟瞰投影切换、灯位贴路与间距。
## 纯数值检查，无截图；失效按类限量打印示例并统计，失败退出 1。

const Hills := preload("res://mill_hills/hills.gd")

var town: Hills = null
var _total: int = 0
var _cls_total: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func fail(cls: String, note: String) -> void:
	_total += 1
	_cls_total[cls] = int(_cls_total.get(cls, 0)) + 1
	# 单类最多打印 8 条示例，总量在收尾统计。
	if int(_cls_total[cls]) <= 8:
		push_error(cls + "  " + note)

func _check_pose(tag: String, j: int) -> void:
	var cam: Vector3 = town.view.position
	for obj in town.occluders:
		if not obj.has("shell"):
			continue
		var shell: AABB = obj["shell"]
		var to_lot: Transform3D = obj["world_to_lot"]
		if shell.has_point(to_lot * cam):
			var mesh: MeshInstance3D = obj["mesh"]
			fail("镜头陷入shell", "%s yaw%d cam=%s lot=%s" % [tag, j, str(cam), str(mesh.name)])
	var gy: float = town.ground_y(Vector2(cam.x, cam.z))
	if cam.y < gy - 0.001:
		fail("镜头低于地表", "%s yaw%d cam=%s 地面y=%.3f" % [tag, j, str(cam), gy])
	# party.leader 为领队锚点，上抬 0.42 米近似腰位；两点都需在屏内。
	var leader: Vector3 = town.party.leader
	var waist: Vector3 = leader + Vector3.UP * 0.42
	if not town.view.is_position_in_frustum(leader) or not town.view.is_position_in_frustum(waist):
		fail("领队离屏", "%s yaw%d leader=%s view=%s" % [tag, j, str(leader), str(town.view.position)])

func _check_bird() -> void:
	town.reset_at(town.START)
	town.scenic_offset = Vector3.ZERO
	town.yaw = 0.
	town._process(0.)
	var street_y: float = town.view.position.y
	if town.view.projection != Camera3D.PROJECTION_PERSPECTIVE:
		fail("鸟瞰切换", "街头未用透视")
	var key:=InputEventKey.new()
	key.keycode=KEY_V
	key.pressed=true
	town._input(key)
	town._process(0.)
	var bird_y: float = town.view.position.y
	if town.view.projection != Camera3D.PROJECTION_ORTHOGONAL or bird_y <= 150.:
		fail("鸟瞰切换", "进入鸟瞰异常 proj=%d y=%.2f" % [town.view.projection, bird_y])
	town._input(key)
	town._process(0.)
	var back_y: float = town.view.position.y
	if town.view.projection != Camera3D.PROJECTION_PERSPECTIVE or not is_equal_approx(back_y,street_y):
		fail("鸟瞰切换", "返回街景未恢复 proj=%d y=%.2f" % [town.view.projection, back_y])
		return
	print("BIRD ok street_y=%.2f bird_y=%.2f" % [street_y, bird_y])

func _check_lamps() -> void:
	var lamps:=town.lamp_points
	if lamps.size()<65 or lamps.size()>135:fail("灯数",str(lamps.size()))
	var seg_a: PackedVector2Array = PackedVector2Array()
	var seg_b: PackedVector2Array = PackedVector2Array()
	var seg_half: PackedFloat32Array = PackedFloat32Array()
	var raw_roads: Variant = town.layout.get("roads", [])
	var roads: Array = raw_roads
	for item_r in roads:
		var road: Dictionary = item_r
		var poly: PackedVector2Array = road["xy"]
		var half: float = road.width*.5
		for i in range(1, poly.size()):
			seg_a.append(poly[i - 1])
			seg_b.append(poly[i])
			seg_half.append(half)
	if seg_a.is_empty():
		fail("灯位数据", "layout.roads 无可测中心线")
	var min_margin: float = INF
	for lamp in lamps:
		for i in seg_a.size():
			var d: float = lamp.distance_to(Geometry2D.get_closest_point_to_segment(lamp, seg_a[i], seg_b[i]))
			var margin: float = d - seg_half[i]
			if margin < min_margin:
				min_margin = margin
			if margin < 0.35:
				fail("灯位贴路", "灯%s 距道路中心 %.3f，需 >= 半宽%.2f+0.35" % [str(lamp), d, seg_half[i]])
	var min_gap: float = INF
	for a_i in lamps.size():
		for b_i in range(a_i + 1, lamps.size()):
			var g: float = lamps[a_i].distance_to(lamps[b_i])
			if g < min_gap:
				min_gap = g
	if min_gap < 7.:fail("灯位间距","最小距离 %.3f" % min_gap)
	print("LAMPS count=%d min_gap=%.3f min_margin=%.3f" % [lamps.size(),min_gap,min_margin])

func _run() -> void:
	town = preload("res://mill_hills/hills.tscn").instantiate() as Hills
	if town == null:
		push_error("hills.tscn 根节点未挂 hills.gd，无法回归")
		quit(1)
		return
	if not town.street_view:fail("street_view默认","街头透视未启用")
	root.add_child(town)
	await process_frame
	town.set_process(false)
	var points: Array[Vector2] = []
	var labels: Array[String] = []
	for h in town.houses:
		var stop: Vector2 = h["stop"]
		points.append(stop)
		labels.append("房" + str(h["id"]))
	var houses_n: int = points.size()
	var spot_i: int = 0
	for raw_s in town.SPOTS:
		var spot: Vector2 = raw_s
		points.append(spot)
		labels.append("SPOT" + str(spot_i))
		spot_i += 1
	print("POINTS houses=%d spots=%d" % [houses_n, spot_i])
	var poses: int = 0
	for i in points.size():
		var p: Vector2 = points[i]
		town.reset_at(p)
		if town.pos.distance_to(p) > 0.001:
			fail("定位失败", labels[i] + " " + str(p) + " reset_at 未生效（不可走？）")
			continue
		town.scenic_offset = Vector3.ZERO
		for j in 8:
			town.yaw = float(j) * TAU / 8.
			town._process(0.)
			poses += 1
			_check_pose(labels[i] + "@" + str(p), j)
	print("POSES scanned=", poses)
	_check_bird()
	_check_lamps()
	_report()
	print("WALK failures=", _total)
	quit(1 if _total > 0 else 0)

func _report() -> void:
	var keys: Array = _cls_total.keys()
	keys.sort()
	for raw_c in keys:
		var cls: String = raw_c
		print("FAIL %s total=%d" % [cls, _cls_total[cls]])
