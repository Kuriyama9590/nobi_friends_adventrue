extends SceneTree
## 在隔离的 headless 进程读取当前街区与已交接的装配包，核实路径和头部后生成原生差分。
const Patch = preload("river_patch.gd")
const DISTRICT = "res://snow_street/district.scn"
const LAYOUT = "res://snow_street/winter_layout.res"
const TARGET = "res://snow_street/river_cut.res"
var checks: int = 0
var errors: int = 0
var buffers: Dictionary = {}


func _check(label: String, ok: bool) -> bool:
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ", label)
	return ok


func _buffer(path: String) -> PackedByteArray:
	return buffers.get(path, PackedByteArray())


func _metadata(district: Node3D, removed: Array) -> Dictionary:
	var cut: Dictionary = {}
	var light: Dictionary = {}
	for row: Array in removed:
		var point := Vector3(row[2], row[3], row[4])
		cut[point] = row[1]
		if int(row[5]) == 1:
			light[point] = row[1]
	var street: PackedVector3Array = district.get_meta("occluders")["street"]
	var bulbs: PackedVector4Array = district.get_meta("bulbs")
	var colors: PackedColorArray = district.get_meta("bulb_colors")
	var shapes := PackedVector3Array()
	var points := PackedVector4Array()
	var tints := PackedColorArray()
	var counts: Dictionary = {}
	var lamp_counts: Dictionary = {}
	_check("遮挡和灯光字段", street.size() % 3 == 0 and bulbs.size() == colors.size())
	for i: int in range(0, street.size(), 3):
		var p: Vector3 = street[i]
		if cut.has(p):
			var reason: String = cut[p]
			counts[reason] = counts.get(reason, 0) + 1
		else:
			shapes.append(p)
			shapes.append(street[i + 1])
			shapes.append(street[i + 2])
	for i: int in bulbs.size():
		var p: Vector4 = bulbs[i]
		var center := Vector3(p.x, p.y, p.z)
		if light.has(center):
			var reason: String = light[center]
			lamp_counts[reason] = lamp_counts.get(reason, 0) + 1
		else:
			points.append(p)
			tints.append(colors[i])
	print("occluders ", counts, " bulbs ", lamp_counts)
	_check("旧雪人遮挡盒", counts.get("front_snowmen") == 6)
	_check("西岸灯点", lamp_counts.get("move_bank_lamp") == 2)
	return {"counts": Vector3i(street.size(), bulbs.size(), colors.size()), "street": shapes,
			"bulbs": points, "colors": tints}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1] not in ["pack", "verify"]:
		quit(2)
		return
	var directory: String = args[0].path_join("game/builds/verify/agent-mapdata")
	var patch: String = FileAccess.get_file_as_string(directory.path_join("patch.json"))
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("report.json")))
	var entries: Array = JSON.parse_string(patch)["batches"]
	if not _check("原始场景", FileAccess.get_sha256(DISTRICT) == report["sources"]["district.scn"]) \
			or not _check("原始装配", FileAccess.get_sha256(LAYOUT) == report["sources"]["winter_layout.res"]):
		quit(1)
		return
	var scene := load(DISTRICT) as PackedScene
	var district := scene.instantiate() as Node3D
	var layout := load(LAYOUT) as Resource
	var joinery: RefCounted = load("res://snow_street/winter_joinery.gd").new(district)
	joinery.begin(district, ShaderMaterial.new(), true)
	joinery.meshes.append(load("res://snow_street/listening_booth.gd")._cyl_mesh())
	# 仅使用区 0 的静态位置。实际街区由 winter_sun.gd 装配。
	var layers: Dictionary = layout.get_meta("layers")
	for row: Array in layers[0]:
		var key: Array = [district.get_node(row[0]), row[1], row[2]]
		var name: String = "%s/Joinery%d_%d_%d" % [row[0], row[1], row[2].x, row[2].y]
		var values: PackedFloat32Array = row[3]
		buffers[name] = values.to_byte_array()
		joinery.groups[key] = values
	joinery.finish()
	var snapshot := args[0].path_join("artwork/winter/exchange")
	var records: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(snapshot.path_join("layout.json")))
	var file := FileAccess.open(snapshot.path_join("layout.bin"), FileAccess.READ)
	var expected: Dictionary = {}
	for entry: Dictionary in entries:
		expected[entry["path"]] = true
	for row: Dictionary in records["rows"]:
		var path: String = row["path"]
		if not path.begins_with("District/") or not expected.has(path.trim_prefix("District/")):
			continue
		var name: String = path.trim_prefix("District/")
		var offsets: Array = row["buf"]
		file.seek(int(offsets[0]))
		var raw := file.get_buffer(int(offsets[1]))
		if row["phase"] == "decor":
			_check("装配缓冲 " + name, buffers.get(name) == raw)
		else:
			buffers[name] = raw
	var ready: Dictionary = Patch.prepare(patch, _buffer)
	if not _check("差分预检 " + str(ready.get("error", "")), ready.has("buffers")):
		district.free()
		quit(1)
		return
	var data: Array = []
	var zero := 0
	var empty := 0
	var readable := 0
	var bad := 0
	for entry: Dictionary in entries:
		var path: String = entry["path"]
		var batch := district.get_node_or_null(NodePath(path)) as MultiMeshInstance3D
		if not _check("路径 " + path, batch != null and batch.multimesh != null):
			continue
		var mm: MultiMesh = batch.multimesh
		var mesh: Mesh = mm.mesh
		var count: int = int(entry["count"])
		var vertices: int = (mesh as ArrayMesh).surface_get_array_len(0) if mesh is ArrayMesh else mesh.get_mesh_arrays()[Mesh.ARRAY_VERTEX].size()
		var header_ok: bool = mm.transform_format == MultiMesh.TRANSFORM_3D and mm.use_custom_data \
				and not mm.use_colors and mm.instance_count == count and mm.visible_instance_count == -1 \
				and mesh != null and mesh.get_class() == entry["mesh"] and mesh.get_surface_count() == 1 \
				and vertices == int(entry["vertices"])
		if not _check("头部 " + path, header_ok):
			printerr("实际 ", mm.instance_count, " ", mm.visible_instance_count, " ", mesh.get_class(),
					" ", mesh.get_surface_count(), " ", vertices)
			continue
		var bytes := mm.buffer.to_byte_array()
		if bytes.is_empty():
			empty += 1
		elif bytes == buffers[path]:
			readable += 1
		elif bytes.count(0) == bytes.size():
			zero += 1
		else:
			bad += 1
		var values: PackedFloat32Array = ready["buffers"][path]
		data.append([NodePath(path), count, StringName(entry["mesh"]), int(entry["vertices"]),
				String(entry["before"]).hex_decode(), values])
	print("source batches=", data.size(), " read=", readable, " empty=", empty, " zero=", zero, " other=", bad)
	var meta: Dictionary = _metadata(district, JSON.parse_string(patch)["removed"])
	_check("全部批次", data.size() == entries.size() and not data.is_empty())
	_check("无异常读回", bad == 0)
	if errors == 0 and args[1] == "pack":
		var asset := Resource.new()
		asset.set_meta("format", 1)
		asset.set_meta("batches", data)
		asset.set_meta("scene_data", meta)
		_check("保存", ResourceSaver.save(asset, TARGET, ResourceSaver.FLAG_COMPRESS) == OK)
	if errors == 0:
		var loaded := ResourceLoader.load(TARGET, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
		_check("资源复读", loaded != null and loaded.get_meta("batches") == data and
				loaded.get_meta("scene_data") == meta and loaded.get_meta("format") == 1)
	district.free()
	print("river_pack checks=", checks, " failures=", errors)
	quit(0 if errors == 0 else 1)
