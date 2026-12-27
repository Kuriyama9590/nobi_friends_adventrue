extends SceneTree
## 只读静态资源和河滨标高函数。无场景实例化，无几何构建。
const Park = preload("res://snow_street/river_park.gd")
const OUT := "res://builds/verify/agent-tree-inventory/"
const BASE := "res://snow_street/"
var checks: int = 0
var failures: int = 0
var raw: FileAccess


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func blob(bytes: PackedByteArray) -> Array:
	var start: int = raw.get_position()
	raw.store_buffer(bytes)
	return [start, bytes.size()]


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var folder := OUT if args.is_empty() else args[0]
	if args.size() > 1 or not folder.is_absolute_path() or not DirAccess.dir_exists_absolute(folder):
		printerr("需要已有的独立导出目录")
		quit(2)
		return
	raw = FileAccess.open(folder.path_join("static.bin"), FileAccess.WRITE)
	if raw == null:
		quit(2)
		return
	var cut := load(BASE + "river_cut.res") as Resource
	var scene := load(BASE + "district.scn") as PackedScene
	var layout := load(BASE + "winter_layout.res") as Resource
	var source := scene.get_state()
	var headers: Dictionary = {}
	for i: int in source.get_node_count():
		for j: int in source.get_node_property_count(i):
			if source.get_node_property_name(i, j) != &"multimesh":
				continue
			var mm: MultiMesh = source.get_node_property_value(i, j)
			var path: String = str(source.get_node_path(i))
			check(not headers.has(path), path)
			headers[path] = [mm.instance_count, mm.transform_format, mm.use_custom_data, mm.use_colors,
					mm.visible_instance_count, mm.mesh.get_class()]
	var batches: Dictionary = {}
	for row: Array in cut.get_meta("batches"):
		var path: String = str(row[0])
		var values: PackedFloat32Array = row[5]
		check(not batches.has(path) and values.size() % 16 == 0, path)
		batches[path] = [row[1], row[4].hex_encode(), blob(values.to_byte_array())]
	var data: Dictionary = cut.get_meta("scene_data")
	var street: PackedVector3Array = data["street"]
	var lights: PackedVector4Array = data["bulbs"]
	var colors: PackedColorArray = data["colors"]
	check(street.size() % 3 == 0 and colors.size() == lights.size(), "灯点与遮挡元数据")
	var decor: Dictionary = {}
	var layers: Dictionary = layout.get_meta("layers")
	for row: Array in layers[0]:
		var path: String = "%s/Joinery%d_%d_%d" % [row[0], row[1], row[2].x, row[2].y]
		var values: PackedFloat32Array = row[3]
		decor[path] = blob(values.to_byte_array())
	var sites: Array = []
	var script := get_script() as Script
	var archive := script.resource_path.get_base_dir().path_join("tree_inventory_park.json")
	var points: Variant = JSON.parse_string(FileAccess.get_file_as_string(archive))
	if not points is Array or points.size() != 20:
		printerr("河滨点位档案缺失或数量不符")
		quit(1)
		return
	for row: Array in points:
		var pos := Vector2(row[0], row[2])
		var height := Park.height_at(pos)
		check(absf(height - float(row[1])) <= 0.000001 and not Park.allows(pos), "河滨点位")
		sites.append([pos.x, height, pos.y, row[3], Park.allows(pos)])
	check(sites.size() == 20, "河滨点位")
	var output: Dictionary = {
		"headers": headers, "decor": decor, "cut": batches,
		"street": blob(street.to_byte_array()), "lights": blob(lights.to_byte_array()),
		"colors": blob(colors.to_byte_array()), "parks": sites,
		"hashes": {}
	}
	for name: String in ["district.scn", "winter_layout.res", "river_cut.res", "river_park.gd"]:
		output["hashes"][name] = FileAccess.get_sha256(BASE + name)
	raw.close()
	var index := FileAccess.open(folder.path_join("static.json"), FileAccess.WRITE)
	index.store_string(JSON.stringify(output))
	index.close()
	print("tree_inventory_extract headers=", headers.size(), " cut=", batches.size(), " parks=", sites.size(),
			" checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
