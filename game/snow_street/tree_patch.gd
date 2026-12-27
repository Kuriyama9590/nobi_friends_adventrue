extends RefCounted
const Joinery = preload("res://snow_street/winter_joinery.gd")
## 原点位共 393 株。此处清理静态街区的 373 株，另 20 株河滨树由公园层移除。
## 在 river_cut.apply 成功后、river.install 和静态合批前调用。只换原实例缓冲，
## 保留灯球的基础网格、尺寸和材质，已关联的灯点跟随，灯色和强度沿用原数据。
const PATCH: Resource = preload("res://snow_street/library/tree_patch.res")


static func apply(district: Node3D) -> String:
	if not is_instance_valid(district) or PATCH.get_meta("format", 0) != 1:
		return "街区或旧树差分格式错误"
	var batches: Array = PATCH.get_meta("batches")
	var meta: Dictionary = PATCH.get_meta("scene_data")
	var occluders: Dictionary = district.get_meta("occluders", {})
	var street: PackedVector3Array = occluders.get("street", PackedVector3Array())
	var lights: PackedVector4Array = district.get_meta("bulbs", PackedVector4Array())
	var colors: PackedColorArray = district.get_meta("bulb_colors", PackedColorArray())
	var counts := Vector3i(street.size(), lights.size(), colors.size())
	if counts != meta["counts"] or batches.size() != 878:
		return "旧树批次、遮挡或灯点数不符"
	var before: Array = meta["before"]
	if _digest(street.to_byte_array()) != before[0] or _digest(lights.to_byte_array()) != before[1] \
			or _digest(colors.to_byte_array()) != before[2]:
		return "河岸裁切后的遮挡或灯点数据不符"
	var next_street: PackedVector3Array = meta["street"]
	var next_lights: PackedVector4Array = meta["bulbs"]
	if next_street.size() != counts.x - 6627 * 3 or next_lights.size() != counts.y:
		return "旧树差分元数据不完整"

	# 全部路径、批次头和网格通过后才改场景。无需从渲染后端读回缓冲。
	var nodes: Array[MultiMeshInstance3D] = []
	var mesh_sizes: Dictionary = {}
	var removed := 0
	for row: Array in batches:
		var path: NodePath = row[0]
		var node := district.get_node_or_null(path) as MultiMeshInstance3D
		if node == null or node.multimesh == null or node.multimesh.mesh == null:
			return "缺少旧树批次 " + str(path)
		var mm := node.multimesh
		var mesh := mm.mesh
		var values: PackedFloat32Array = row[5]
		if mm.transform_format != MultiMesh.TRANSFORM_3D or mm.use_colors or not mm.use_custom_data \
				or mm.instance_count != row[1] or mm.visible_instance_count != -1 \
				or mesh.get_surface_count() != 1 or (row[2] != &"" and Joinery.source_type(mesh) != row[2]) \
				or values.size() % 16 != 0 or values.size() > mm.instance_count * 16:
			return "旧树批次头部不符 " + str(path)
		if not mesh_sizes.has(mesh):
			mesh_sizes[mesh] = _source_size(mesh)
		if mesh_sizes[mesh] != row[3]:
			return "旧树网格索引或顶点数不符 " + str(path)
		removed += mm.instance_count - values.size() / 16
		nodes.append(node)
	if removed != 28845:
		return "旧树剔除件数不符"

	for i: int in nodes.size():
		var node := nodes[i]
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
	var own_shapes := occluders.duplicate()
	own_shapes["street"] = next_street
	district.set_meta("occluders", own_shapes)
	district.set_meta("bulbs", next_lights)
	return ""


static func _source_size(mesh: Mesh) -> int:
	if mesh is ArrayMesh:
		var shape := mesh as ArrayMesh
		var vertices := shape.surface_get_array_len(0)
		if not shape.has_meta("winter_indexing"):
			return vertices
		var indices := shape.surface_get_array_index_len(0)
		if indices <= 0 or shape.get_meta("winter_indexing") != Vector2i(indices, vertices):
			return -1
		return indices
	if mesh is PrimitiveMesh:
		var vertices: PackedVector3Array = (mesh as PrimitiveMesh).get_mesh_arrays()[Mesh.ARRAY_VERTEX]
		return vertices.size()
	return -1


static func _digest(data: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK or context.update(data) != OK:
		return ""
	return context.finish().hex_encode()
