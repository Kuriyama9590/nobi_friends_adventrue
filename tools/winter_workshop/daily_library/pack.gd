extends SceneTree

var bank: PackedByteArray
var meshes: Array[ArrayMesh] = []
var batch_index := 0
var sheet_index := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var error := "用法：pack.gd -- EXPORT OUTPUT.res"
	if args.size() == 2 and args[0].is_absolute_path() and args[1].is_absolute_path():
		error = pack(args[0], args[1])
	if not error.is_empty():
		printerr(error)
		quit(1)
		return
	quit(0)


func _bytes(span: Array, stride: int) -> PackedByteArray:
	if span.size() != 2:
		return PackedByteArray()
	var offset := int(span[0])
	var size := int(span[1])
	if offset < 0 or size <= 0 or size % stride != 0 or size > bank.size() - offset:
		return PackedByteArray()
	return bank.slice(offset, offset + size)


func _surface(record: Dictionary) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	var channels := {"v": Mesh.ARRAY_VERTEX, "n": Mesh.ARRAY_NORMAL, "c": Mesh.ARRAY_COLOR,
			"uv": Mesh.ARRAY_TEX_UV, "uv2": Mesh.ARRAY_TEX_UV2}
	var count := 0
	for key: String in channels:
		if not record.has(key):
			if key == "v" or key == "n":
				return null
			continue
		var width := 3 if key == "v" or key == "n" else (4 if key == "c" else 2)
		var data := _bytes(record[key], width * 4).to_float32_array()
		if key == "v":
			count = data.size() / 3
		if count == 0 or data.size() != count * width:
			return null
		for value: float in data:
			if not is_finite(value):
				return null
		var channel: int = channels[key]
		if width == 3:
			var vectors := PackedVector3Array()
			vectors.resize(count)
			for i: int in count:
				vectors[i] = Vector3(data[3*i], data[3*i+1], data[3*i+2])
				if key == "n":
					# Godot truncates octahedral normals to UNORM16. Aim inside the nearest cell.
					var encoded := vectors[i].octahedron_encode() * 65535.0
					var inside := (encoded.round() + Vector2(0.25, 0.25)).min(Vector2(65535, 65535))
					vectors[i] = Vector3.octahedron_decode(inside / 65535.0)
			arrays[channel] = vectors
		elif width == 2:
			var uv := PackedVector2Array()
			uv.resize(count)
			for i: int in count:
				uv[i] = Vector2(data[2*i], data[2*i+1])
			arrays[channel] = uv
		else:
			var colors := PackedColorArray()
			colors.resize(count)
			for i: int in count:
				colors[i] = Color(data[4*i], data[4*i+1], data[4*i+2], data[4*i+3])
			arrays[channel] = colors
	var indices := _bytes(record.get("f", []), 12).to_int32_array()
	if indices.is_empty():
		return null
	for index: int in indices:
		if index < 0 or index >= count:
			return null
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	# 库内子资源按 Blender 交付的顺序编号，避免每次回导重新随机命名。
	mesh.resource_scene_unique_id = "Mesh%d" % meshes.size()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh if mesh.get_surface_count() == 1 else null


func _batch(mesh: Mesh, record: Dictionary) -> MultiMesh:
	var colors: bool = record["colors"]
	var custom: bool = record["custom"]
	var stride := 12 + 4 * int(colors) + 4 * int(custom)
	var data := _bytes(record["buffer"], 4 * stride).to_float32_array()
	var count := data.size() / stride
	var visible := int(record["visible"])
	if count <= 0 or visible < -1 or visible > count:
		return null
	for value: float in data:
		if not is_finite(value):
			return null
	var batch := MultiMesh.new()
	batch.resource_scene_unique_id = "Batch%d" % batch_index
	batch_index += 1
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = colors
	batch.use_custom_data = custom
	batch.mesh = mesh
	batch.instance_count = count
	batch.buffer = data
	batch.visible_instance_count = visible
	return batch


func _node(record: Dictionary, index: int) -> Dictionary:
	var parent := int(record["parent"])
	var t: Array = record["transform"]
	if (index == 0 and parent != -1) or (index > 0 and (parent < 0 or parent >= index)) or t.size() != 12:
		return {}
	var tr := Transform3D(Basis(Vector3(t[0], t[4], t[8]), Vector3(t[1], t[5], t[9]),
			Vector3(t[2], t[6], t[10])), Vector3(t[3], t[7], t[11]))
	if not tr.is_finite() or tr.basis.determinant() <= 0.0:
		return {}
	var parts: Array = []
	for part: Array in record["parts"]:
		if part.size() not in [2, 3] or int(part[0]) < 0 or int(part[0]) >= meshes.size() or not part[1] is String:
			return {}
		var mesh := meshes[int(part[0])]
		var resource: Resource = _batch(mesh, part[2]) if part.size() == 3 else mesh
		if resource == null:
			return {}
		parts.append([resource, part[1]])
	if record.get("flex", false):
		# Keep all strips of a moving sheet in order and in a single draw node.
		# The game poses a local copy of this mesh, including its original UVs.
		if parts.is_empty():
			return {}
		var sheet := ArrayMesh.new()
		sheet.resource_scene_unique_id = "Sheet%d" % sheet_index
		sheet_index += 1
		var role: String = parts[0][1]
		for part: Array in parts:
			if part[1] != role or not part[0] is ArrayMesh:
				return {}
			var arrays: Array = part[0].surface_get_arrays(0)
			if arrays[Mesh.ARRAY_TEX_UV] == null or arrays[Mesh.ARRAY_COLOR] == null:
				return {}
			sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		if sheet.get_surface_count() != parts.size():
			return {}
		parts = [[sheet, role]]
	return {"parent": parent, "name": record["name"], "transform": tr, "visible": record["visible"],
			"layers": int(record["layers"]), "shadow": int(record["shadow"]), "parts": parts}


func pack(source: String, output: String) -> String:
	meshes.clear()
	batch_index = 0
	sheet_index = 0
	if output.get_extension() != "res" or FileAccess.file_exists(output):
		return "输出须为新 .res"
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(source.path_join("layout.json")))
	bank = FileAccess.get_file_as_bytes(source.path_join("layout.bin"))
	if not doc is Dictionary or doc.get("version") != 1 or bank.is_empty() \
			or doc.get("sha256") != FileAccess.get_sha256(source.path_join("layout.bin")):
		return "导出版本或校验不符"
	for record: Dictionary in doc["meshes"]:
		var mesh := _surface(record)
		if mesh == null:
			return "网格数据错误"
		meshes.append(mesh)
	var models: Dictionary = {}
	for key: String in doc["models"]:
		var nodes: Array = []
		for record: Dictionary in doc["models"][key]:
			var node := _node(record, nodes.size())
			if node.is_empty():
				return "节点或实例错误 " + key
			nodes.append(node)
		if nodes.is_empty():
			return "空模型 " + key
		models[key] = nodes
	if models.is_empty() or meshes.is_empty():
		return "空模型库"
	var library := Resource.new()
	# 二进制资源也给最外层条目存一个库内编号。留空会在相同原件的两次导出间变化。
	library.resource_scene_unique_id = "WinterLibrary"
	library.set_meta("version", 1)
	library.set_meta("models", models)
	if ResourceSaver.save(library, output, ResourceSaver.FLAG_COMPRESS) != OK:
		return "写入失败"
	var saved := ResourceLoader.load(output, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	if saved == null or not saved.has_meta("models"):
		return "重新加载失败"
	print("LIBRARY_PACK ", models.size(), " ", meshes.size())
	return ""
