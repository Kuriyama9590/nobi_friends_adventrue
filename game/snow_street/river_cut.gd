extends RefCounted
## 新实例化的 District，后装分件已挂载、尚未合批和生成镜头网格、灯点时调用。
## 每批预存原始头部、摘要和完整替换缓冲。先校验全部批次，再改场景。
const CUT: Resource = preload("res://snow_street/river_cut.res")
const GLES3 = preload("res://snow_street/river_cut_gles3.gd")
const Joinery = preload("res://snow_street/winter_joinery.gd")


static func apply(district: Node3D) -> String:
	return _apply(district, DisplayServer.get_name() != "headless")


static func _apply(district: Node3D, read_buffers: bool) -> String:
	if not is_instance_valid(district) or CUT.get_meta("format", 0) != 1:
		return "街区或河岸差分格式错误"
	var batches: Array = CUT.get_meta("batches")
	var meta: Dictionary = CUT.get_meta("scene_data")
	var occluders: Dictionary = district.get_meta("occluders", {})
	var street: PackedVector3Array = occluders.get("street", PackedVector3Array())
	var bulbs: PackedVector4Array = district.get_meta("bulbs", PackedVector4Array())
	var colors: PackedColorArray = district.get_meta("bulb_colors", PackedColorArray())
	if batches.is_empty() or Vector3i(street.size(), bulbs.size(), colors.size()) != meta["counts"]:
		return "街区遮挡或灯点数不符"
	var nodes: Array[MultiMeshInstance3D] = []
	var mesh_sizes: Dictionary = {}
	var compatibility := read_buffers and RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for row: Array in batches:
		var path: NodePath = row[0]
		var node := district.get_node_or_null(path) as MultiMeshInstance3D
		if node == null or node.multimesh == null or node.multimesh.mesh == null:
			return "缺少河岸批次 " + str(path)
		var mm: MultiMesh = node.multimesh
		var mesh: Mesh = mm.mesh
		if mm.transform_format != MultiMesh.TRANSFORM_3D or mm.use_colors or not mm.use_custom_data \
				or mm.instance_count != row[1] or mm.visible_instance_count != -1 \
				or Joinery.source_type(mesh) != row[2] or mesh.get_surface_count() != 1:
			return "批次头部不符 " + str(path)
		if not mesh_sizes.has(mesh):
			if mesh is ArrayMesh:
				var shape := mesh as ArrayMesh
				var count := shape.surface_get_array_len(0)
				if shape.has_meta("winter_indexing"):
					var original_size := shape.surface_get_array_index_len(0)
					if original_size <= 0 or shape.get_meta("winter_indexing") != Vector2i(original_size, count):
						return "打包网格索引与原始记录不符 " + str(path)
					count = original_size
				mesh_sizes[mesh] = count
			elif mesh is PrimitiveMesh:
				var vertices: PackedVector3Array = (mesh as PrimitiveMesh).get_mesh_arrays()[Mesh.ARRAY_VERTEX]
				mesh_sizes[mesh] = vertices.size()
			else:
				return "未知网格 " + str(path)
		if mesh_sizes[mesh] != row[3]:
			return "网格顶点数不符 " + str(path)
		# Dummy 不依赖渲染后端回传实例。其余后端必须读回完整缓冲。
		if read_buffers:
			var original: PackedFloat32Array = mm.buffer
			if not original.is_empty() or DisplayServer.get_name() != "headless":
				if original.size() != mm.instance_count * 16:
					return "缓冲长度不符 " + str(path)
				if not _matches_buffer(original, row[4], compatibility):
					return "原缓冲内容不符 " + str(path)
		nodes.append(node)

	for i: int in nodes.size():
		var node: MultiMeshInstance3D = nodes[i]
		var values: PackedFloat32Array = batches[i][5]
		if values.is_empty():
			node.get_parent().remove_child(node)
			node.free()
			continue
		var replacement := MultiMesh.new()
		replacement.transform_format = MultiMesh.TRANSFORM_3D
		replacement.use_custom_data = true
		replacement.mesh = node.multimesh.mesh
		replacement.instance_count = values.size() / 16
		replacement.buffer = values
		node.multimesh = replacement

	# 元数据来自共享 PackedScene，只改本次实例的副本。
	var own_shapes: Dictionary = occluders.duplicate()
	own_shapes["street"] = meta["street"]
	district.set_meta("occluders", own_shapes)
	district.set_meta("bulbs", meta["bulbs"])
	district.set_meta("bulb_colors", meta["colors"])
	return ""


static func _matches_buffer(original: PackedFloat32Array, expected: PackedByteArray, compatibility: bool) -> bool:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK or context.update(original.to_byte_array()) != OK:
		return false
	var actual := context.finish()
	if actual.size() != 32 or expected.size() != 32:
		return false
	if actual == expected:
		return true
	return compatibility and GLES3.GLES3_DIGESTS.get(expected.hex_encode(), "") == actual.hex_encode()
