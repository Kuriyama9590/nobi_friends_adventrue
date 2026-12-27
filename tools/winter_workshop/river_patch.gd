extends RefCounted
## 仅用于新实例化的 District。joinery.finish() 后、casters 和 merge_static_batches 前调用。
## 传入已审核的 patch.json 文本。空字符串表示成功，失败时返回原因并保留所有原节点。

static func _digest(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if not bytes.is_empty() and context.update(bytes) != OK:
		return ""
	return context.finish().hex_encode()


static func prepare(text: String, read_buffer: Callable) -> Dictionary:
	var document: Variant = JSON.parse_string(text)
	if not document is Dictionary or document.get("version") != 1:
		return {"error": "差分格式错误"}
	var batches: Variant = document.get("batches")
	if not batches is Array or batches.is_empty():
		return {"error": "空差分"}
	var prepared: Dictionary = {}
	for entry: Variant in batches:
		if not entry is Dictionary or not entry.get("path") is String or not entry.get("data") is String:
			return {"error": "批次格式错误"}
		var path: String = entry["path"]
		if path.is_empty() or path.begins_with("/") or path.contains("..") or prepared.has(path):
			return {"error": "批次路径无效 " + path}
		var original: Variant = read_buffer.call(path)
		if not original is PackedByteArray or original.is_empty() or original.size() != entry.get("count", 0) * 64:
			return {"error": "批次缺失或长度不符 " + path}
		if _digest(original) != entry.get("before"):
			return {"error": "原始缓冲不符 " + path}
		var encoded: String = entry["data"]
		var bytes := PackedByteArray() if encoded.is_empty() else Marshalls.base64_to_raw(encoded)
		if bytes.size() % 64 != 0 or _digest(bytes) != entry.get("after"):
			return {"error": "替换缓冲不符 " + path}
		prepared[path] = bytes.to_float32_array()
	return {"buffers": prepared}


static func _read(district: Node3D, path: String) -> PackedByteArray:
	var node := district.get_node_or_null(NodePath(path)) as MultiMeshInstance3D
	if node == null or node.multimesh == null:
		return PackedByteArray()
	var mesh: MultiMesh = node.multimesh
	if mesh.mesh == null or mesh.transform_format != MultiMesh.TRANSFORM_3D or not mesh.use_custom_data \
			or mesh.use_colors or mesh.visible_instance_count != -1:
		return PackedByteArray()
	return mesh.buffer.to_byte_array()


static func apply(district: Node3D, text: String) -> String:
	var result: Dictionary = prepare(
		text, func(path: String) -> PackedByteArray: return _read(district, path))
	if result.has("error"):
		return result["error"]
	var buffers: Dictionary = result["buffers"]
	var replacements: Dictionary = {}
	for path: String in buffers:
		var node := district.get_node(NodePath(path)) as MultiMeshInstance3D
		var values: PackedFloat32Array = buffers[path]
		if values.is_empty():
			replacements[node] = null
			continue
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_custom_data = true
		mesh.mesh = node.multimesh.mesh
		mesh.instance_count = values.size() / 16
		mesh.buffer = values
		replacements[node] = mesh
	for node: MultiMeshInstance3D in replacements:
		if replacements[node] == null:
			node.get_parent().remove_child(node)
			node.free()
		else:
			node.multimesh = replacements[node]
	return ""
