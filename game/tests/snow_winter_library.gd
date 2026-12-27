extends SceneTree

const Library = preload("res://snow_street/winter_library.gd")
var checks := 0
var failed := 0


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr(message)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		printerr("需要工具目录、capture/verify 和输出路径")
		quit(1)
		return
	var rooms: Node3D = (load("res://snow_street/rooms.scn") as PackedScene).instantiate()
	var district: Node3D = (load("res://snow_street/district.scn") as PackedScene).instantiate()
	var models := {"lounge": rooms.get_node("Lounge/Batch4"), "quilt": rooms.get_node("Quilts"),
			"stone": district.get_node("House/Stones"), "train": rooms.get_node("Train")}
	# Exercise both color channels using the original instance transforms and RGBA data.
	var original := (models["lounge"] as MultiMeshInstance3D).multimesh
	var sample := MultiMeshInstance3D.new()
	sample.name = "ColorSample"
	sample.material_override = (models["lounge"] as MultiMeshInstance3D).material_override
	sample.multimesh = original.duplicate() as MultiMesh
	var buffer := original.buffer
	var copied := PackedFloat32Array()
	for offset: int in range(0, buffer.size(), 16):
		copied.append_array(buffer.slice(offset, offset + 16))
		copied.append_array(buffer.slice(offset + 12, offset + 16))
	sample.multimesh.instance_count = 0
	sample.multimesh.use_colors = true
	sample.multimesh.instance_count = original.instance_count
	sample.multimesh.buffer = copied
	sample.multimesh.visible_instance_count = 2
	models["color_sample"] = sample
	var roles: Dictionary = {}
	for model: Node3D in models.values():
		_collect(model, roles)
	if args[1] == "capture":
		var capture: GDScript = load(args[0].path_join("capture.gd"))
		var error: String = capture.write(models, args[2], roles)
		_check(error.is_empty(), error)
	elif args[1] in ["verify", "verify_edited"]:
		_verify(models, roles, args[2], args[1] == "verify_edited")
	else:
		_check(false, "未知模式")
	rooms.free()
	district.free()
	sample.free()
	print("LIBRARY_TEST ", checks, " failed ", failed)
	quit(int(failed > 0))


func _collect(node: Node3D, roles: Dictionary) -> void:
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		var material := geometry.material_override
		if material != null and not roles.has(material):
			var role := "town" if geometry is MultiMeshInstance3D else "surface%d" % roles.size()
			roles[material] = role
		print(node.name, " ", node.get_class(), " ", roles.get(material, "base"))
	for child: Node in node.get_children():
		if child is Node3D:
			_collect(child, roles)


func _verify(models: Dictionary, roles: Dictionary, path: String, edited: bool) -> void:
	var assets := ResourceLoader.load(path, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	_check(assets != null, "库不可读")
	_check(Library.names(assets).size() == models.size(), "模型数")
	_check(Library.make(assets, "missing") == null, "未知模型")
	_check(Library.make(assets, "lounge") == null, "缺失材质")
	_check(Library.make(assets, "lounge", {"town": 2}) == null, "非法材质")
	var materials: Dictionary = {}
	for material: Material in roles:
		materials[roles[material]] = material
	var first := Library.make(assets, "lounge", materials) as MultiMeshInstance3D
	var second := Library.make(assets, "lounge", materials) as MultiMeshInstance3D
	var other := Library.make(assets, "color_sample", materials) as MultiMeshInstance3D
	_check(first != null and second != null and other != null, "实例化")
	if first != null and second != null and other != null:
		_check(first != second and first.multimesh == second.multimesh, "节点独立、缓冲共享")
		_check(first.multimesh.mesh == other.multimesh.mesh, "跨模型共用基础网格")
	for item: Node3D in [first, second, other]:
		if item != null:
			item.free()
	for key: String in models:
		var model := Library.make(assets, key, materials)
		_check(model != null, key)
		if model == null:
			continue
		_check(model.transform == Transform3D.IDENTITY, key + " 根坐标")
		_compare(models[key], model, edited and key == "lounge")
		model.free()


func _compare(old: Node3D, current: Node3D, edited: bool = false) -> void:
	_check(current.name == old.name and current.visible == old.visible, "节点名称或显隐")
	if old is GeometryInstance3D:
		var geometry := old as GeometryInstance3D
		var restored := current as GeometryInstance3D
		_check(restored != null, "节点类型")
		if restored == null:
			return
		_check(geometry.material_override == restored.material_override, "材质")
		_check(geometry.layers == restored.layers and geometry.cast_shadow == restored.cast_shadow, "渲染属性")
		if old is MultiMeshInstance3D:
			var before := (old as MultiMeshInstance3D).multimesh
			var after := (current as MultiMeshInstance3D).multimesh
			_check(before.use_colors == after.use_colors and before.use_custom_data == after.use_custom_data, "颜色通道")
			_check(before.instance_count == after.instance_count and before.visible_instance_count == after.visible_instance_count, "实例数")
			var a := before.buffer
			var b := after.buffer
			if edited:
				# The separate Blender test swaps the first two existing placements and colors.
				for i: int in 16:
					var value := a[i]
					a[i] = a[16 + i]
					a[16 + i] = value
			var match_buffer := a.size() == b.size()
			for i: int in a.size():
				if not match_buffer or absf(a[i] - b[i]) > 0.00001:
					match_buffer = false
					break
			_check(match_buffer, "实例矩阵、颜色或自定义数据")
			_compare_mesh(before.mesh, after.mesh)
		elif old is MeshInstance3D:
			_compare_mesh((old as MeshInstance3D).mesh, (current as MeshInstance3D).mesh)
	for child: Node in old.get_children():
		if child is Node3D:
			var target := current.get_node_or_null(NodePath(child.name)) as Node3D
			_check(target != null, str(child.name))
			if target != null:
				_check(target.transform.is_equal_approx((child as Node3D).transform), "挂点变换")
				_compare(child, target)


func _compare_mesh(before: Mesh, after: Mesh) -> void:
	_check(before.get_surface_count() == 1 and after.get_surface_count() == 1, "表面数")
	var a := before.surface_get_arrays(0)
	var b := after.surface_get_arrays(0)
	var faces_a: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var faces_b: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	var count: int = faces_a.size() if not faces_a.is_empty() else a[Mesh.ARRAY_VERTEX].size()
	_check(count == faces_b.size(), "三角面数")
	if count != faces_b.size():
		return
	for channel: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if a[channel] == null or a[channel].is_empty():
			_check(b[channel] == null or b[channel].is_empty(), "多余通道")
			continue
		var same: bool = b[channel] != null
		for i: int in count:
			var index: int = i if faces_a.is_empty() else faces_a[i]
			if not same or not a[channel][index].is_equal_approx(b[channel][faces_b[i]]):
				if same:
					print("差异 ", channel, " ", a[channel][index], " ", b[channel][faces_b[i]])
				same = false
				break
		_check(same, "面角数据通道 %d" % channel)
