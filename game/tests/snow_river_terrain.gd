extends SceneTree
## 核验缓存中的实际顶点、实例坐标、面朝向和交界。测试不需要视口或真实存档。
const Terrain := preload("res://snow_street/river_terrain.gd")
const Park := preload("res://snow_street/river_park.gd")
const Town := preload("res://snow_street/town.gdshader")
const REPORT := "res://builds/verify/agent-mapdata/report.json"


class Street:
	var district := Node3D.new()
	var surface := ShaderMaterial.new()


var checks := 0
var errors := 0
var triangles := 0
var walk_samples := 0
var worst_error := 0.0
var worst_point := Vector2.ZERO
var seams := 0
var points_by_row: Dictionary = {}
var seen_faces: Dictionary = {}
var supports: Dictionary = {}
var ground_rows: Dictionary = {}


func check(ok: bool, label: String, point: Vector3 = Vector3.ZERO) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors <= 30:
			printerr("FAIL ", label, " ", point)


func check_triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	triangles += 1
	var normal := (c - a).cross(b - a)
	check(normal.length_squared() > 0.0000000001, "退化三角形", a)
	if normal.y <= 0.000001:
		return
	var p := (a + b + c) / 3.0
	if p.y > 0.0:
		return
	var key := Vector2(p.x, p.z)
	check(not seen_faces.has(key), "重叠地面", p)
	seen_faces[key] = true
	if not Park.allows(key):
		return
	walk_samples += 1
	var delta := absf(p.y - Park.height_at(key))
	if delta > worst_error:
		worst_error = delta
		worst_point = key
	check(delta < 0.012, "通行面误差 %.5f" % delta, p)


func check_batch(model: MultiMeshInstance3D, payload: Array) -> void:
	var batch := model.multimesh
	var name := String(model.name)
	check(batch.instance_count == 1 and batch.use_custom_data, "实例格式 " + name)
	var buffer: PackedFloat32Array = payload[1]
	check(batch.mesh == payload[0], "安装缓存 " + name)
	if buffer.size() != 16:
		check(false, "缓存缺少实例数据 " + name)
		return
	var shade := Color(buffer[12], buffer[13], buffer[14], buffer[15])
	check(shade.is_equal_approx(Terrain.PALETTE[name]), "材质标记 " + name)
	var axes := Basis(Vector3(buffer[0], buffer[4], buffer[8]),
			Vector3(buffer[1], buffer[5], buffer[9]), Vector3(buffer[2], buffer[6], buffer[10]))
	var xf := Transform3D(axes, Vector3(buffer[3], buffer[7], buffer[11]))
	check(xf.is_equal_approx(Transform3D(Basis.from_scale(Terrain.SIZE), Terrain.ORIGIN)), "缓存变换 " + name)
	var arrays := batch.mesh.surface_get_arrays(0)
	var raw: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var expected := {"Ground": [54595, 108224], "Coping": [208, 104], "Stone": [416, 208], "Foundation": [4184, 2092]}
	check(raw.size() == expected[name][0] and indices.size() == expected[name][1] * 3, "母版拓扑 " + name)
	var curves: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if name == Terrain.GROUND else PackedVector2Array()
	if name == Terrain.GROUND:
		check(curves.size() == raw.size(), "岸线曲线缓存")
	check(raw.size() == normals.size() and indices.size() % 3 == 0 and not indices.is_empty(), "网格格式 " + name)
	var points := PackedVector3Array()
	for i in raw.size():
		var world := xf * raw[i]
		points.append(world)
		if name == Terrain.STEP or name == Terrain.STONE:
			var key := Vector2i(roundi(world.x * 1000.0), roundi(world.z * 1000.0))
			if not supports.has(key):
				supports[key] = []
			var heights: Array = supports[key]
			heights.append(world.y)
		if name == Terrain.GROUND:
			var expected_curve := Vector2(Park.shore_x(world.z), Park.path_x(world.z))
			check(curves[i].distance_to(expected_curve) < 0.0001, "曲线随横断面", world)
			if world.z >= -35.25 and world.z <= -18.25 and world.x >= 69.0 and world.x <= 73.0:
				var row_key := roundi(world.z * 1000.0)
				if not ground_rows.has(row_key):
					ground_rows[row_key] = []
				ground_rows[row_key].append(world)
		check(world.is_finite() and absf(raw[i].x) < 1.5 and normals[i].is_normalized(), "顶点与法线", world)
		check(world.x >= 52.9999 and world.x <= 83.0001 and world.z >= -55.0001 and world.z <= 21.0001,
				"差分范围", world)
		if world.y <= 0.0 and world.y > -3.24 and absf(world.z - roundf(world.z)) < 0.0001:
			var row := roundi(world.z)
			if not points_by_row.has(row):
				points_by_row[row] = {}
			var line: Dictionary = points_by_row[row]
			var x := roundi(world.x * 1000.0)
			line[x] = maxf(line.get(x, -4.0), world.y)
	for i in range(0, indices.size(), 3):
		check_triangle(points[indices[i]], points[indices[i + 1]], points[indices[i + 2]])


func check_edges() -> void:
	if points_by_row.size() != 77:
		check(false, "地面横断面不足")
		return
	for z in range(-55, 22):
		var line: Dictionary = points_by_row[z]
		check(line.has(53000) and line.has(83000), "东西接缝", Vector3(53, 0, z))
		if not Park.allows(Vector2(53, z)):
			check(absf(line[53000] + 0.137) < 0.0001, "雪面接缝", Vector3(53, 0, z))
		check(line[83000] <= -3.12, "水下收边", Vector3(83, 0, z))
	for z in [-55, 21]:
		var line: Dictionary = points_by_row[z]
		for x in range(55 if z == 21 else 53, 62):
			check(absf(line[x * 1000] + 0.137) < 0.0001, "南北地面", Vector3(x, 0, z))
	for z in [-32, -21]:
		var line: Dictionary = points_by_row[z]
		var support := 0
		for x: int in line:
			if x > 69000 and x < 71500 and absf(line[x]) < 0.001:
				support += 1
		check(support > 3, "宅基平台", Vector3(70, 0, z))
	if not FileAccess.file_exists(REPORT):
		print("SKIP 未提供差分测量报告")
		return
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REPORT))
	check(report["west_xxzz"] == [53.0, 83.0, -55.0, 21.0], "差分范围")
	check(report["ground_top"] == Terrain.GROUND_Y and report["water_top"] == Park.WATER_Y \
			and report["bed_top"] == Terrain.BED_Y, "原地面、水面和河床标高")
	for pair: Array in report["old_ground_edges_z_center_x_end"]:
		var row := int(pair[0])
		var end_x: float = pair[1]
		var line: Dictionary = points_by_row[row]
		var before := -INF
		var after := INF
		for x: int in line:
			var px := x * 0.001
			if px <= end_x:
				before = maxf(before, px)
			if px >= end_x:
				after = minf(after, px)
		check(after - before <= 0.4, "覆盖原岸线", Vector3(end_x, 0, row))
		check(line.has(53000) and line.has(83000), "覆盖地面切口", Vector3(end_x, 0, row))
		seams += 1
	check(seams == 38, "地面条带数量")


func check_supports() -> void:
	for house_z: float in [-32.0, -21.5]:
		var facade := Park.shore_x(house_z) - 3.8
		for i in range(14):
			var z := house_z - 3.25 + i * 0.5
			var x := -INF
			for point: Vector2i in supports:
				if point.y == roundi(z * 1000.0):
					x = maxf(x, point.x * 0.001)
			if not is_finite(x):
				check(false, "挡土墙支撑点缺失", Vector3(0, 0, z))
				continue
			var key := Vector2i(roundi(x * 1000.0), roundi(z * 1000.0))
			var heights: Array = supports.get(key, [])
			check(not heights.is_empty(), "挡土墙支撑点", Vector3(x, 0.0, z))
			if heights.is_empty():
				continue
			check(heights.max() >= 0.17 and heights.min() <= -2.3, "门廊压顶到坡脚", Vector3(x, 0.0, z))
			check(x > facade and x <= Park.path_x(z) - 1.2, "墙边净距", Vector3(x, 0.0, z))
			var sample_count := 0
			for point: Vector3 in ground_rows.get(key.y, []):
				if point.x >= x - 0.078 and point.x <= Park.shore_x(z) - 2.1 + 0.0001:
					check(absf(point.y - Park.LAWN_Y) < 0.0001, "墙外雪坡退让", point)
					sample_count += 1
			check(sample_count > 0, "墙脚采样", Vector3(x, 0.0, z))
			check(not Park.allows(Vector2(x, z)), "墙体避开可走区", Vector3(x, 0.0, z))


func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify").replace("\\", "/").simplify_path().to_lower().trim_suffix("/")
	var data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not data.begins_with(base + "/"):
		printerr("仅允许隔离的后台静音运行")
		quit(2)
		return
	print("ENV ", Engine.get_version_info().string, " ", DisplayServer.get_name(), " ", AudioServer.get_driver_name())
	var game := Street.new()
	game.surface.shader = Town
	game.surface.set_shader_parameter("night", 0.8)
	game.surface.set_shader_parameter("sun_ray", Vector4(0.5, 0.6, 0.3, 0.8))
	var args := OS.get_cmdline_user_args()
	var path := Terrain.CACHE if args.is_empty() else args[0]
	var resource := ResourceLoader.load(path)
	var begin := Time.get_ticks_usec()
	var root := Terrain.install(game) if args.is_empty() else Terrain._mount(game, resource)
	var load_us := Time.get_ticks_usec() - begin
	if root == null:
		game.district.free()
		printerr("地形加载失败")
		quit(1)
		return
	check(root == Terrain._mount(game, resource) and root.get_parent() == game.district, "重复挂载")
	check(root.get_child_count() == Terrain.PALETTE.size(), "色组数量")
	var cached: Dictionary = resource.get_meta("batches")
	for model: MultiMeshInstance3D in root.get_children():
		check(model.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "阴影")
		if model.name == Terrain.GROUND:
			var ground := model as Terrain.GroundModel
			check(ground.skin.shader == Terrain.TERRAIN_SHADER, "地面材质")
			check(ground.skin.get_shader_parameter("night") == 0.8, "夜色同步")
			game.surface.set_shader_parameter("night", 0.25)
			ground._process(0.0)
			check(ground.skin.get_shader_parameter("night") == 0.25, "昼夜切换")
			check(ground.skin.get_shader_parameter("sun_ray") == game.surface.get_shader_parameter("sun_ray"), "天光同步")
		else:
			check(model.material_override == game.surface, "支撑材质")
		check_batch(model, cached[String(model.name)])
	check_edges()
	check_supports()
	game.district.free()
	print("RIVER_TERRAIN checks=", checks, " failed=", errors, " triangles=", triangles,
			" walk_samples=", walk_samples, " seams=", seams, " max_delta=", worst_error,
			" at=", worst_point, " load_us=", load_us)
	quit(1 if errors else 0)
