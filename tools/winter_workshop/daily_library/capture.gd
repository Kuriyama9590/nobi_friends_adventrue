extends RefCounted

## Read only existing triangle surfaces and transforms. All offsets are bytes in layout.bin.
static func write(models: Dictionary, destination: String, materials: Dictionary = {},
		buffers: Dictionary = {}) -> String:
	var capture := Reader.new()
	capture._buffers = buffers
	return capture._capture(models, destination, materials)


class Reader extends RefCounted:
	var _file: FileAccess
	var _meshes: Array = []
	var _seen: Dictionary = {}
	var _materials: Dictionary = {}
	var _buffers: Dictionary = {}
	var _error: String = ""

	func _capture(models: Dictionary, destination: String, materials: Dictionary) -> String:
		if models.is_empty() or not destination.is_absolute_path() or DirAccess.dir_exists_absolute(destination) \
				or DirAccess.make_dir_recursive_absolute(destination) != OK:
			return "请指定新目录和至少一件现成模型"
		_file = FileAccess.open(destination.path_join("layout.bin"), FileAccess.WRITE)
		if _file == null:
			return "无法打开快照"
		_materials = materials
		var catalog: Dictionary = {}
		for key: Variant in models:
			if not key is String or key.is_empty() or not models[key] is Node3D:
				_error = "需要模型名和 Node3D"
				break
			var nodes: Array = []
			_walk(models[key], nodes, -1)
			if not _error.is_empty():
				break
			catalog[key] = nodes
		_file.close()
		if not _error.is_empty() or _meshes.is_empty():
			return _error if not _error.is_empty() else "空网格"
		var data := {"version": 1, "models": catalog, "meshes": _meshes,
				"sha256": FileAccess.get_sha256(destination.path_join("layout.bin"))}
		var output := FileAccess.open(destination.path_join("layout.json"), FileAccess.WRITE)
		if output == null:
			return "无法写入目录"
		output.store_string(JSON.stringify(data, "\t", true, true))
		output.close()
		return ""


	func _blob(bytes: PackedByteArray) -> Array:
		var offset: int = _file.get_position()
		_file.store_buffer(bytes)
		return [offset, bytes.size()]


	func _matrix(tr: Transform3D) -> Array:
		var b := tr.basis
		return [b.x.x, b.y.x, b.z.x, tr.origin.x, b.x.y, b.y.y, b.z.y, tr.origin.y,
				b.x.z, b.y.z, b.z.z, tr.origin.z]


	func _mesh(mesh: Mesh, index: int) -> int:
		var key := [mesh, index]
		if _seen.has(key):
			return _seen[key]
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(index) != Mesh.PRIMITIVE_TRIANGLES:
			_error = "只支持三角面"
			return -1
		var arrays: Array = mesh.surface_get_arrays(index)
		if arrays.size() != Mesh.ARRAY_MAX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			_error = "网格顶点不可读"
			return -1
		var record: Dictionary = {}
		var fields := {"v": Mesh.ARRAY_VERTEX, "n": Mesh.ARRAY_NORMAL, "c": Mesh.ARRAY_COLOR,
				"uv": Mesh.ARRAY_TEX_UV, "uv2": Mesh.ARRAY_TEX_UV2, "f": Mesh.ARRAY_INDEX}
		for field: String in fields:
			var values: Variant = arrays[fields[field]]
			if values != null and not values.is_empty():
				record[field] = _blob(values.to_byte_array())
		for field: int in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3,
				Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			if arrays[field] != null and not arrays[field].is_empty():
				_error = "不支持骨骼或额外顶点通道"
				return -1
		if not record.has("n"):
			_error = "缺少原始法线"
			return -1
		if mesh is ArrayMesh and (mesh as ArrayMesh).get_blend_shape_count() > 0:
			_error = "不支持变形键"
			return -1
		var id: int = _meshes.size()
		_seen[key] = id
		_meshes.append(record)
		return id


	func _role(material: Material) -> String:
		if material == null:
			return "base"
		var role: Variant = _materials.get(material)
		if not role is String or role.is_empty():
			_error = "请给原材质指定名称 " + material.resource_name
			return ""
		return role


	func _walk(node: Node3D, nodes: Array, parent: int) -> void:
		if not _error.is_empty():
			return
		var id: int = nodes.size()
		var tr: Transform3D = Transform3D.IDENTITY if parent < 0 else node.transform
		if not tr.is_finite() or tr.basis.determinant() <= 0.:
			_error = "变换非法 " + str(node.name)
			return
		var record: Dictionary = {"parent": parent, "name": str(node.name), "visible": node.visible,
				"transform": _matrix(tr), "parts": []}
		nodes.append(record)
		if node is MultiMeshInstance3D or node is MeshInstance3D:
			var geometry := node as GeometryInstance3D
			record["layers"] = geometry.layers
			record["shadow"] = geometry.cast_shadow
			var mesh: Mesh
			var multi: MultiMesh
			if node is MultiMeshInstance3D:
				multi = (node as MultiMeshInstance3D).multimesh
				if multi == null or multi.transform_format != MultiMesh.TRANSFORM_3D or multi.instance_count <= 0:
					_error = "非法实例批次 " + str(node.name)
					return
				mesh = multi.mesh
				var buffer: PackedFloat32Array
				if _buffers.has(multi):
					if not _buffers[multi] is PackedFloat32Array:
						_error = "实例缓冲类型不符"
						return
					buffer = _buffers[multi]
				else:
					buffer = multi.buffer
				var stride: int = 12 + 4 * int(multi.use_custom_data) + 4 * int(multi.use_colors)
				if buffer.size() != stride * multi.instance_count or buffer.count(0.0) == buffer.size():
					_error = "实例缓冲不可读 " + str(node.name)
					return
				record["multi"] = {"colors": multi.use_colors, "custom": multi.use_custom_data,
						"visible": multi.visible_instance_count, "buffer": _blob(buffer.to_byte_array())}
			else:
				mesh = (node as MeshInstance3D).mesh
			if mesh == null or mesh.get_surface_count() == 0:
				_error = "空网格 " + str(node.name)
				return
			for i: int in mesh.get_surface_count():
				var material: Material = geometry.material_override
				if material == null and node is MeshInstance3D:
					material = (node as MeshInstance3D).get_surface_override_material(i)
				if material == null:
					material = mesh.surface_get_material(i)
				var shape := _mesh(mesh, i)
				if shape < 0:
					return
				record["parts"].append([shape, _role(material)])
		for child: Node in node.get_children():
			if child is Node3D:
				_walk(child, nodes, id)
