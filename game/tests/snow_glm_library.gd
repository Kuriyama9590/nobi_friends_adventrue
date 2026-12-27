extends SceneTree
## GLM 独立验收：只比较隔离回导包与生产包，并检查生活场景真实接线。
const Library := preload("res://snow_street/winter_library.gd")
const Life := preload("res://snow_street/life.tscn")

var checks := 0
var failures := 0
var uv_surfaces := 0
var mesh_count := 0
var batch_count := 0
var instance_count := 0


func _check(ok: bool, label: String, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL\t%s%s" % [label, "" if detail.is_empty() else "\t" + detail])


func _initialize() -> void:
	var user_data := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	var safe_user := user_data.contains("builds/verify/glm-library/")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not safe_user:
		printerr("拒绝非隔离后台运行")
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_check(args.size() == 1, "清单参数", str(args.size()))
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0])) if args.size() == 1 else null
	if not manifest is Dictionary:
		printerr("无法读取清单")
		quit(1)
		return
	for item: Dictionary in manifest["pairs"]:
		_compare_library(item)
	_check_production(manifest)
	print("GLM_LIBRARY checks=%d failed=%d meshes=%d batches=%d instances=%d uv_surfaces=%d" % [
		checks, failures, mesh_count, batch_count, instance_count, uv_surfaces])
	quit(0 if failures == 0 else 1)


func _compare_library(item: Dictionary) -> void:
	var key: String = item["key"]
	var original := ResourceLoader.load(item["production"], "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	var rebuilt := ResourceLoader.load(item["rebuilt"], "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	_check(original != null, key + " 生产库可读")
	_check(rebuilt != null, key + " 回导库可读")
	if original == null or rebuilt == null:
		return
	if key == "river_terrain":
		_compare_terrain(key, original, rebuilt)
		return
	var production: Dictionary = original.get_meta("models", {})
	var current: Dictionary = rebuilt.get_meta("models", {})
	_check(original.get_meta("version", 0) == 1 and rebuilt.get_meta("version", 0) == 1, key + " 版本")
	var left_names := Library.names(original)
	var right_names := Library.names(rebuilt)
	left_names.sort()
	right_names.sort()
	_check(left_names == right_names, key + " 模型注册", str(right_names))
	_check(left_names.size() == int(item["expected_models"]), key + " 模型数量", str(left_names.size()))
	var required: Array = item["required_models"]
	_check(required.all(func(model: Variant) -> bool: return left_names.has(model)),
			key + " 必需挂点模型")

	var identities := {}
	for model_name: String in production:
		_check(current.has(model_name), key + " 缺少 " + model_name)
		if current.has(model_name):
			_compare_records(key, model_name, production[model_name], current[model_name], identities)

	var roles := {}
	_collect_roles(production, roles)
	var materials := {}
	for role: String in roles:
		var material := StandardMaterial3D.new()
		material.resource_name = role
		materials[role] = material
	for model_name: String in Library.names(rebuilt):
		var node := Library.make(rebuilt, model_name, materials)
		_check(node != null, key + " 可实例化 " + model_name)
		if node == null:
			continue
		var expected_root: Dictionary = current[model_name][0]
		_check(node.name == expected_root["name"] and node.transform == Transform3D.IDENTITY,
				key + " 根节点 " + model_name)
		_check_node(key, model_name, node, current[model_name], materials)
		_check_mounts(key, model_name, node)
		var duplicate := Library.make(rebuilt, model_name, materials)
		var first := _geometry(node)
		var second := _geometry(duplicate)
		_check(first != null and second != null and _geometry_resource(first) == _geometry_resource(second),
				key + " 网格共享 " + model_name)
		node.free()
		duplicate.free()
	_check(Library.make(rebuilt, "missing", materials) == null, key + " 拒绝未知模型")
	var rebuilt_roles := {}
	_collect_roles(current, rebuilt_roles)
	for role: String in rebuilt_roles:
		if role == "base":
			continue
		var incomplete := materials.duplicate()
		incomplete.erase(role)
		var rejected: Variant = null
		for model_name: String in Library.names(rebuilt):
			rejected = Library.make(rebuilt, model_name, incomplete)
			if rejected == null:
				break
		_check(rejected == null, key + " 拒绝缺失材质 " + role)


func _compare_terrain(key: String, original: Resource, rebuilt: Resource) -> void:
	_check(original.get_meta("format", 0) == 3 and rebuilt.get_meta("format", 0) == 3, key + " 格式")
	var left: Dictionary = original.get_meta("batches", {})
	var right: Dictionary = rebuilt.get_meta("batches", {})
	var names := ["Ground", "Coping", "Stone", "Foundation"]
	_check(left.keys().size() == 4 and right.keys().size() == 4 and left.has_all(names) and right.has_all(names),
			key + " 批次注册")
	for name: String in names:
		_check(left.has(name) and right.has(name), key + " 缺少 " + name)
		if not left.has(name) or not right.has(name):
			continue
		var a: Array = left[name]
		var b: Array = right[name]
		_check(a.size() == 2 and b.size() == 2, key + "/" + name + " 记录结构")
		if a.size() != 2 or b.size() != 2:
			continue
		_check(a[0] is ArrayMesh and b[0] is ArrayMesh, key + "/" + name + " 网格类型")
		_check(a[1] is PackedFloat32Array and b[1] is PackedFloat32Array, key + "/" + name + " 实例类型")
		if a[0] is ArrayMesh and b[0] is ArrayMesh:
			_compare_mesh(key + "/" + name, a[0], b[0], name == "Ground")
		if a[1] is PackedFloat32Array and b[1] is PackedFloat32Array:
			batch_count += 1
			instance_count += 1
			_check(a[1].size() == 16 and b[1].size() == 16 and a[1] == b[1],
					key + "/" + name + " 实例缓冲逐字节")


func _compare_records(key: String, model_name: String, left: Array, right: Array, identities: Dictionary) -> void:
	_check(left.size() == right.size(), key + "/" + model_name + " 节点数", "%d/%d" % [left.size(), right.size()])
	for i in mini(left.size(), right.size()):
		var a: Dictionary = left[i]
		var b: Dictionary = right[i]
		_check(a.has_all(b.keys()) and b.has_all(a.keys()), key + "/" + model_name + " 记录字段 " + str(i))
		_check(a["name"] == b["name"], key + "/" + model_name + " 节点名 " + str(i))
		_check(a["parent"] == b["parent"], key + "/" + model_name + " 父级 " + str(i))
		_check(a["transform"] == b["transform"], key + "/" + model_name + " 变换 " + str(i))
		_check(a["visible"] == b["visible"], key + "/" + model_name + " 显隐 " + str(i))
		_check(a["layers"] == b["layers"] and a["shadow"] == b["shadow"],
				key + "/" + model_name + " 渲染属性 " + str(i))
		_check(a["parts"].size() == b["parts"].size(), key + "/" + model_name + " 部件数 " + str(i))
		for j in mini(a["parts"].size(), b["parts"].size()):
			_check(a["parts"][j][1] == b["parts"][j][1], key + "/" + model_name + " 材质角色 " + str(i) + "/" + str(j))
			_compare_geometry(key, model_name, i, j, a["parts"][j][0], b["parts"][j][0], identities)


func _compare_geometry(key: String, model_name: String, node_index: int, part_index: int,
		left: Variant, right: Variant, identities: Dictionary) -> void:
	var label := "%s/%s node=%d part=%d" % [key, model_name, node_index, part_index]
	var left_id := -1
	if left is Object:
		left_id = (left as Object).get_instance_id()
	if identities.has(left_id):
		_check(identities[left_id] == right, label + " 共享映射")
		return
	identities[left_id] = right
	if left is MultiMesh or right is MultiMesh:
		_check(left is MultiMesh and right is MultiMesh, label + " 批次类型")
		if left is MultiMesh and right is MultiMesh:
			_compare_batch(label, left, right)
	else:
		_check(left is Mesh and right is Mesh, label + " 网格类型")
		if left is Mesh and right is Mesh:
			_compare_mesh(label, left, right)


func _compare_batch(label: String, left: MultiMesh, right: MultiMesh) -> void:
	batch_count += 1
	instance_count += left.instance_count
	_check(left.transform_format == right.transform_format, label + " 批次变换格式")
	_check(left.use_colors == right.use_colors and left.use_custom_data == right.use_custom_data,
			label + " 批次通道")
	_check(left.instance_count == right.instance_count and left.visible_instance_count == right.visible_instance_count,
			label + " 批次实例数")
	_check(left.mesh != null and right.mesh != null and left.mesh.get_class() == right.mesh.get_class(),
			label + " 批次网格")
	if left.mesh != null and right.mesh != null:
		_compare_mesh(label + " mesh", left.mesh, right.mesh)
	_check(left.buffer.size() == right.buffer.size(), label + " 实例缓冲大小")
	var same := left.buffer.size() == right.buffer.size()
	for i in left.buffer.size():
		if not same or left.buffer[i] != right.buffer[i]:
			same = false
			break
	_check(same, label + " 实例缓冲逐字节")


func _compare_mesh(label: String, left: Mesh, right: Mesh, require_uv := false) -> void:
	mesh_count += 1
	_check(left.get_surface_count() == 1 and right.get_surface_count() == 1, label + " 表面数")
	if left.get_surface_count() != 1 or right.get_surface_count() != 1:
		return
	var a := left.surface_get_arrays(0)
	var b := right.surface_get_arrays(0)
	for channel: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR,
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
		_check(_same_channel(a[channel], b[channel]), label + " 通道 " + str(channel))
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: Variant = a[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	_check(not points.is_empty() and points.size() == normals.size(), label + " 顶点法线数量")
	var has_uv := uv != null and not (uv as PackedVector2Array).is_empty()
	_check((has_uv or not require_uv) and (not has_uv or (uv as PackedVector2Array).size() == points.size()),
			label + " UV 通道")
	if has_uv:
		uv = uv as PackedVector2Array
		uv_surfaces += 1
		var finite := true
		for value: Vector2 in uv:
			finite = finite and value.is_finite()
		_check(finite, label + " UV 有限值")
	_check(indices.size() % 3 == 0 and indices.size() > 0, label + " 三角索引")
	var left_box := left.get_aabb()
	var right_box := right.get_aabb()
	_check(not left_box.size.is_zero_approx() and not right_box.size.is_zero_approx(),
			label + " 非退化包围盒")
	var valid := points.size() == normals.size() and (not has_uv or (uv as PackedVector2Array).size() == points.size())
	for i in points.size():
		if not valid or not points[i].is_finite() or not normals[i].is_finite() \
				or normals[i].length_squared() < 0.999 or normals[i].length_squared() > 1.001:
			valid = false
			break
	_check(valid, label + " 顶点与法线")
	var in_range := true
	for index: int in indices:
		if index < 0 or index >= points.size():
			in_range = false
			break
	_check(in_range, label + " 索引范围")


func _same_channel(left: Variant, right: Variant) -> bool:
	if left == null or right == null:
		return left == null and right == null
	if left.size() != right.size():
		return false
	for i in left.size():
		if left[i] != right[i]:
			return false
	return true


func _collect_roles(models: Dictionary, roles: Dictionary) -> void:
	for records: Array in models.values():
		for record: Dictionary in records:
			for part: Array in record["parts"]:
				roles[part[1]] = true


func _geometry(node: Node3D) -> GeometryInstance3D:
	if node is GeometryInstance3D:
		return node
	for child: Node in node.get_children():
		var found := _geometry(child as Node3D)
		if found != null:
			return found
	return null


func _geometry_resource(instance: GeometryInstance3D) -> Variant:
	return instance.multimesh if instance is MultiMeshInstance3D else (instance as MeshInstance3D).mesh


func _check_node(key: String, model_name: String, node: Node3D, records: Array, materials: Dictionary) -> void:
	var nodes := _map_nodes(key, model_name, node, records)
	if nodes.size() != records.size():
		return
	for i in records.size():
		var record: Dictionary = records[i]
		var target: Node3D = nodes[i]
		if target == null:
			continue
		_check(target.name == record["name"] and target.transform == record["transform"]
				and target.visible == record["visible"], key + "/" + model_name + " 节点变换/显隐 " + String(record["name"]))
		if target is GeometryInstance3D:
			var geometry := target as GeometryInstance3D
			var expected_part: Array = record["parts"][0] if record["parts"].size() == 1 else [null, ""]
			_check(expected_part[1] == "" or geometry.material_override == materials.get(expected_part[1]),
					key + "/" + model_name + " 实例材质 " + String(record["name"]))


func _map_nodes(key: String, model_name: String, root: Node3D, records: Array) -> Dictionary:
	var nodes := {0: root}
	var used := {0: true}
	for i in range(1, records.size()):
		var record: Dictionary = records[i]
		var parent_index := int(record["parent"])
		_check(nodes.has(parent_index), key + "/" + model_name + " 父级映射 " + String(record["name"]))
		if not nodes.has(parent_index):
			return {}
		var parent: Node3D = nodes[parent_index]
		var target: Node3D = null
		for child: Node in parent.get_children():
			var candidate := child as Node3D
			if candidate != null and child.name == record["name"] and not used.get(i, false):
				target = candidate
				break
		_check(target != null, key + "/" + model_name + " 节点 " + String(record["name"]))
		if target == null:
			return {}
		nodes[i] = target
		used[i] = true
	return nodes


func _check_mounts(key: String, model_name: String, node: Node3D) -> void:
	match [key, model_name]:
		["market", "Stall"]:
			_required(node, ["SignText", "OwnerText"], "集市摊车")
		["market", _]:
			_required(node, ["PriceText"], "集市商品 " + model_name)
		["craft", "FamilyCraftShelf"]:
			_required(node, ["Card0", "Card1", "Card2"], "手工展架", "MeshInstance3D")
		["furniture", "伙伴相框"]:
			_required(node, ["Photo0", "Photo1"], "家居相框")
		["outing", "RodAndFloat"]:
			_required(node, ["Reel", "Float", "Pole01", "Pole02", "Pole03", "Pole04", "Pole05",
					"Line01", "Line02", "Line03", "Line04", "Line05", "Line06", "Line07", "Line08"], "钓竿")
		["park", "park"]:
			_required(node, ["CedarRoof"], "河亭屋面")


func _required(node: Node3D, names: Array, label: String, expected_class := "Node3D") -> void:
	for wanted: String in names:
		var target := node.find_child(wanted, true, false)
		_check(target != null and target is Node3D
				and (expected_class == "Node3D" or target.get_class() == expected_class),
				label + " 挂点 " + wanted, "" if target == null else target.get_class())


func _check_production(manifest: Dictionary) -> void:
	var game := Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	_check(is_instance_valid(game.garden_art.root) and game.garden_art.root.name == "PatchGarden", "生产菜园挂载")
	_check(game.garden_art.root.get_parent() == game.district.get_node("Garden"), "生产菜园父级")
	_check(game.garden_art.lids.size() == 4, "菜园盖框数量", str(game.garden_art.lids.size()))
	for lid: MeshInstance3D in game.garden_art.lids:
		var glass := lid.get_node_or_null("Glass") as MeshInstance3D
		_check(glass != null and glass.visible, "菜园盖框玻璃")
	for prop_name: String in ["水壶", "种子", "尺子", "书"]:
		var prop_mesh: Mesh = game.garden_art.parts.prop(prop_name)
		_check(prop_mesh != null and prop_mesh.get_aabb().size != Vector3.ZERO,
				"菜园交互道具 " + prop_name)

	_check(is_instance_valid(game.craft_art.root) and game.craft_art.root.name == "FamilyCraftShelf", "生产手工挂载")
	_required(game.craft_art.root, ["Card0", "Card1", "Card2"], "手工", "MeshInstance3D")
	for card_name: String in ["Card0", "Card1", "Card2"]:
		var card := game.craft_art.root.get_node_or_null(NodePath(card_name)) as MeshInstance3D
		_check(card != null and card.material_override is StandardMaterial3D, "手工卡片材质 " + card_name)

	_check(is_instance_valid(game.market_art.root) and game.market_art.root.name == "WeekendMarket", "生产集市挂载")
	_check(game.market_art.root.get_parent() == game.outdoors, "生产集市父级")

	_check(is_instance_valid(game.furniture_art.root) and game.furniture_art.root.name == "FamilyFurniture", "生产家居挂载")
	_check(game.furniture_art.pieces.size() == 4, "生产家居件数", str(game.furniture_art.pieces.size()))
	_required(game.furniture_art.pieces[3], ["Photo0", "Photo1"], "家居相框")

	var river: Variant = game.winter_sun.river
	_check(is_instance_valid(river.roof) and river.roof.name == "CedarRoof", "生产河亭挂载")
	_check(river.fixtures.size() > 0, "生产河亭灯饰", str(river.fixtures.size()))
	var park: Variant = river.roof.get_parent()
	_required(park, ["CedarRoof"], "河亭")

	var terrain: Variant = game.district.get_node_or_null("RiverTerrain")
	_check(terrain != null and terrain.get_child_count() == 4, "生产河岸地形挂载")
	if terrain != null:
		for model: Node3D in terrain.get_children():
			_check(model is MultiMeshInstance3D and model.multimesh.instance_count == 1,
					"河岸批次 " + String(model.name))
	_required(terrain, ["Ground", "Coping", "Stone", "Foundation"], "河岸", "MultiMeshInstance3D")
	game.free()
