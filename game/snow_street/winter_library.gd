extends RefCounted

## Instances own their node transforms. Meshes and MultiMeshes remain shared.
static func names(assets: Resource) -> Array:
	if assets == null or assets.get_meta("version", 0) != 1:
		return []
	var models: Dictionary = assets.get_meta("models", {})
	return models.keys()


static func make(assets: Resource, name: String, materials: Dictionary = {}) -> Node3D:
	if assets == null or assets.get_meta("version", 0) != 1:
		return null
	var models: Dictionary = assets.get_meta("models", {})
	var records: Array = models.get(name, [])
	if records.is_empty():
		return null
	for record: Dictionary in records:
		for part: Array in record["parts"]:
			var role: String = part[1]
			if role == "base" and not materials.has(role):
				continue
			if not materials.get(role) is Material:
				return null
	var nodes: Array[Node3D] = []
	for record: Dictionary in records:
		var parts: Array = record["parts"]
		var node: Node3D
		if parts.size() == 1:
			node = _geometry(record, parts[0], materials)
		else:
			node = Node3D.new()
			for index: int in parts.size():
				var child := _geometry(record, parts[index], materials)
				child.name = "Surface%d" % index
				node.add_child(child)
		node.name = record["name"]
		node.transform = record["transform"]
		node.visible = record["visible"]
		var parent: int = record["parent"]
		if parent >= 0:
			nodes[parent].add_child(node)
		nodes.append(node)
	return nodes[0]


## 旧场景通过道具根节点驱动姿态。保留它的变换，只装入 Blender 中的各个部件。
## 六位和八位色号共用场景色板，刺绣、糖衣等顶点色由各自的物件提供。
static func mount(root: Node3D, assets: Resource, label: String, colors: Dictionary, special: Dictionary = {}) -> void:
	var item := colored(assets, label, colors, special)
	for node in item.get_children():
		item.remove_child(node)
		root.add_child(node)
	item.free()


## 单个水滴、光点等会由场景持有并复用。返回原始几何节点，让动画继续使用它的局部变换。
static func single(assets: Resource, label: String, colors: Dictionary, special: Dictionary = {}) -> MeshInstance3D:
	var item := colored(assets, label, colors, special)
	var piece: MeshInstance3D = item.get_child(0)
	item.remove_child(piece)
	item.free()
	return piece


static func colored(assets: Resource, label: String, colors: Dictionary, special: Dictionary = {}) -> Node3D:
	var models: Dictionary = assets.get_meta("models")
	var palette: Dictionary = {}
	for record: Dictionary in models[label]:
		for surface: Array in record["parts"]:
			var ink: String = surface[1]
			if special.has(ink):
				palette[ink] = special[ink]
			elif ink != "base":
				palette[ink] = swatch(colors, ink)
	return make(assets, label, palette)


static func swatch(colors: Dictionary, hex: String) -> StandardMaterial3D:
	if not colors.has(hex):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(hex)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if hex.length() == 8:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		colors[hex] = mat
	return colors[hex]


static func _geometry(record: Dictionary, part: Array, materials: Dictionary) -> GeometryInstance3D:
	var geometry: GeometryInstance3D
	if part[0] is MultiMesh:
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = part[0]
		geometry = batch
	else:
		var instance := MeshInstance3D.new()
		instance.mesh = part[0]
		geometry = instance
	geometry.layers = record["layers"]
	geometry.cast_shadow = record["shadow"]
	geometry.material_override = materials.get(part[1])
	return geometry
