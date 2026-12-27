extends RefCounted
## 街区、主宅与店内的摆位只取自 Blender 母版。这里只解析当前层，不创建模型。
const Layout := preload("res://snow_street/winter_layout.res")
const Shops := preload("res://snow_street/shop_plan.gd")
const RACK_ORIGIN := Vector3(2.06, 0.03, -8.60)
const Loader := preload("res://art/asset_loader.gd")
const WOODPILE_SCENE := "res://art/props/yard/woodpile.tscn"
const PROP_NAMES := [&"YardWoodrackGLB", &"YardShovelGLB"]


static func layers(bundle: Resource = Layout) -> Dictionary:
	if bundle == null or bundle.get_meta("format", 0) != 1:
		return {}
	var table: Variant = bundle.get_meta("layers", {})
	if not table is Dictionary or not table.has_all([0, 1]):
		return {}
	var expected := 2
	for zone in range(Shops.FIRST, Shops.UPSTAIRS):
		if Shops.interior(zone):
			expected += 1
			if not table.has(zone):
				return {}
	if table.size() != expected:
		return {}
	return table


## 成组返回，避免读到半截就把残缺的陈列交给场景。
static func read_layer(table: Dictionary, zone: int, root: Node3D) -> Dictionary:
	if root == null or not table.has(zone) or not table[zone] is Array or table[zone].is_empty():
		return {}
	var groups := {}
	var pieces := 0
	for row in table[zone]:
		if not row is Array or row.size() != 4 or not row[0] is NodePath or not row[1] is int \
				or not row[2] is Vector2i or not row[3] is PackedFloat32Array:
			return {}
		var path: NodePath = row[0]
		var kind: int = row[1]
		var positions: PackedFloat32Array = row[3]
		if path.is_absolute() or path.get_subname_count() != 0 or kind < 0 or kind > 10 or (kind == 10 and zone != 0):
			return {}
		var layer := root.get_node_or_null(path) as Node3D
		if not layer or (layer != root and not root.is_ancestor_of(layer)):
			return {}
		var key := [layer, kind, row[2]]
		if groups.has(key) or positions.is_empty() or positions.size() % 16 != 0:
			return {}
		groups[key] = positions
		pieces += positions.size() / 16
	return {"groups": groups, "pieces": pieces}


## 可选场景不能 preload。先检查场景、规格和导入的贴图，避免缺件时 Godot 加载半组资源。
static func resources_present(path: String, seen: Dictionary) -> bool:
	if seen.has(path):
		return true
	if not ResourceLoader.exists(path):
		return false
	seen[path] = true
	if path.get_extension() in ["tscn", "tres", "glb", "scn", "res"]:
		for dep in ResourceLoader.get_dependencies(path):
			# 带 UID 的依赖末段是可用于发布副本的 res:// 路径。
			if not resources_present(dep.rsplit("::", true, 1)[-1], seen):
				return false
	return true


## 整组在树外检查。把编辑器里的相对摆放移到原锚点，保留 Garden 下的直系节点路径。
static func mount_woodpile(garden: Node3D, o: Vector3 = RACK_ORIGIN) -> bool:
	if garden == null or not resources_present(WOODPILE_SCENE, {}):
		return false
	var group := Loader.instantiate(WOODPILE_SCENE)
	if not group:
		return false
	for prop_name in PROP_NAMES:
		var prop := group.get_node_or_null(NodePath(prop_name)) as Node3D
		if not prop or not prop.has_method("is_complete") or not prop.is_complete():
			group.free()
			return false
	for prop_name in PROP_NAMES:
		var prop := group.get_node(NodePath(prop_name)) as Node3D
		prop.owner = null
		group.remove_child(prop)
		prop.position += o
		prop.set_meta(&"art_asset_source", prop.get_node("Model").scene_file_path)
		prop.set_meta(&"art_fallback_nodes", [])
		garden.add_child(prop)
	group.free()
	return true
