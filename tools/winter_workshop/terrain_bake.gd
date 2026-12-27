extends SceneTree
## 只打包 Blender 导出的三角面和属性。输入输出必须是隔离目录中的新文件。
const PARTS := ["Ground", "Coping", "Stone", "Foundation"]


func _bytes(text: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(text) if not text.is_empty() else PackedByteArray()


func _vectors(bytes: PackedByteArray) -> PackedVector3Array:
	var data := bytes.to_float32_array()
	var result := PackedVector3Array()
	result.resize(data.size() / 3)
	for i in result.size():
		result[i] = Vector3(data[i * 3], data[i * 3 + 1], data[i * 3 + 2])
	return result


func _read(name: String, data: Dictionary) -> Array:
	if not data.has_all(["position", "normal", "indices", "uv", "color", "instance", "packed"]) or data.color != "":
		return []
	var points := _bytes(data.position)
	var normals := _bytes(data.normal)
	var faces := _bytes(data.indices)
	var uv := _bytes(data.uv)
	var buffer := _bytes(data.instance).to_float32_array()
	if points.is_empty() or points.size() % 12 != 0 or normals.size() != points.size() \
			or faces.is_empty() or faces.size() % 12 != 0 or buffer.size() != 16:
		return []
	var count := points.size() / 12
	var packed := _bytes(data.packed)
	if packed.size() != count * 8 or uv.size() != (count * 8 if name == "Ground" else 0):
		return []
	var indices := faces.to_int32_array()
	for index in indices:
		if index < 0 or index >= count:
			return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vectors(points)
	arrays[Mesh.ARRAY_NORMAL] = _vectors(normals)
	arrays[Mesh.ARRAY_INDEX] = indices
	if not uv.is_empty():
		var coords := PackedVector2Array()
		coords.resize(count)
		for i in count:
			coords[i] = Vector2(uv.decode_float(i * 8), uv.decode_float(i * 8 + 4))
		arrays[Mesh.ARRAY_TEX_UV] = coords
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if mesh.get_surface_count() != 1:
		return []
	# Godot 对重读的法线再次压缩会改变末位。用母版的原始法线和切线字节回填。
	var surfaces: Array = mesh.get("_surfaces")
	var vertex_data: PackedByteArray = surfaces[0].vertex_data
	if vertex_data.size() != count * 20 or vertex_data.slice(0, count * 12) != points:
		return []
	points.append_array(packed)
	surfaces[0].vertex_data = points
	var result := ArrayMesh.new()
	result.set("_surfaces", surfaces)
	if result.get_surface_count() != 1 or result.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] != arrays[Mesh.ARRAY_NORMAL]:
		return []
	return [result, buffer]


func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify").replace("\\", "/").simplify_path().to_lower().trim_suffix("/")
	var user := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().to_lower()
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not user.begins_with(base + "/") or args.size() != 2:
		printerr("需要隔离目录、输入 JSON 和候选资源路径")
		quit(2)
		return
	var input := args[0].simplify_path()
	var output := args[1].simplify_path()
	if not input.to_lower().begins_with(base + "/") or not output.to_lower().begins_with(base + "/") \
			or not output.ends_with(".res") or FileAccess.file_exists(output):
		printerr("只允许在验证目录内新建候选资源")
		quit(2)
		return
	var document: Variant = JSON.parse_string(FileAccess.get_file_as_string(input))
	if not document is Dictionary or document.size() != PARTS.size() or not document.has_all(PARTS):
		printerr("物件清单不符")
		quit(1)
		return
	var batches := {}
	for name: String in PARTS:
		var item := _read(name, document[name])
		if item.is_empty():
			printerr("网格数据不符 ", name)
			quit(1)
			return
		batches[name] = item
	var bundle := Resource.new()
	bundle.set_meta("format", 3)
	bundle.set_meta("batches", batches)
	var result := ResourceSaver.save(bundle, output, ResourceSaver.FLAG_COMPRESS)
	print("RIVER_TERRAIN_PACK ", Engine.get_version_info().string, " objects=", batches.size(), " result=", result)
	quit(0 if result == OK else 1)
