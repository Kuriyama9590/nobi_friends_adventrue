extends RefCounted
## 圣诞 Demo 0.5.0 标准 .glb/.tscn 资产加载与锚点热替换包装器。
## 原则：加载失败时安全回退到原有代码占位节点，绝不中断试玩或破坏旧存档与碰撞。

const MANIFEST_PATH := "res://art/manifest.json"
static var _manifest_cache: Dictionary = {}
static var _loaded := false

## 读取并缓存 game/art/manifest.json。
static func load_manifest(force := false) -> Dictionary:
	if _loaded and not force:
		return _manifest_cache
	_loaded = true
	_manifest_cache = {}
	if not FileAccess.file_exists(MANIFEST_PATH):
		return _manifest_cache
	var text := FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_manifest_cache = parsed
	return _manifest_cache

## 按资产 ID 查询清单条目。
static func find_entry(asset_id: String) -> Dictionary:
	var manifest := load_manifest()
	var items: Variant = manifest.get("items", [])
	if items is Array:
		for item in items:
			if item is Dictionary and str(item.get("id", "")) == asset_id:
				return item
	return {}

## 将资产 ID 或 res:// 路径解析为可用的 Godot 资源路径。
static func resolve_path(id_or_path: String) -> String:
	if id_or_path.begins_with("res://"):
		return id_or_path
	var entry := find_entry(id_or_path)
	if not entry.is_empty():
		var p := str(entry.get("glb_path", entry.get("scene_path", "")))
		if p.begins_with("game/"):
			p = "res://" + p.trim_prefix("game/")
		elif not p.begins_with("res://") and not p.is_empty():
			p = "res://" + p
		return p
	return ""

## 实例化一个标准 .glb / .tscn 资产；缺失或加载失败返回 null。
static func instantiate(id_or_path: String) -> Node3D:
	var res_path := resolve_path(id_or_path)
	if res_path.is_empty() or not ResourceLoader.exists(res_path):
		return null
	var loaded := ResourceLoader.load(res_path)
	if not (loaded is PackedScene):
		return null
	var packed := loaded as PackedScene
	var inst := packed.instantiate()
	if inst == null:
		return null
	if inst is Node3D:
		inst.set_meta(&"art_asset_source", res_path)
		return inst
	inst.free()
	return null

## 在目标锚点挂接新资产并可选隐藏旧代码占位节点；返回新实例（失败返回 null 且保持旧节点可见）。
static func swap_at(parent: Node3D, id_or_path: String, fallback_nodes: Array = [], local_xform := Transform3D.IDENTITY, node_name := "") -> Node3D:
	if parent == null:
		return null
	var inst := instantiate(id_or_path)
	if inst == null:
		return null
	if not node_name.is_empty():
		inst.name = node_name
	inst.transform = local_xform
	inst.set_meta(&"art_fallback_nodes", fallback_nodes)
	parent.add_child(inst)
	for fb in fallback_nodes:
		if is_instance_valid(fb) and fb is Node3D:
			fb.visible = false
	return inst

## 一键回退：卸载已替换的标准资产，恢复原有代码占位节点可见性。
static func revert(instance: Node3D) -> void:
	if not is_instance_valid(instance):
		return
	var fallbacks: Variant = instance.get_meta(&"art_fallback_nodes", [])
	if fallbacks is Array:
		for fb in fallbacks:
			if is_instance_valid(fb) and fb is Node3D:
				fb.visible = true
	var p := instance.get_parent()
	if p != null:
		p.remove_child(instance)
	instance.free()

## 递归计算节点树本地包围盒，供尺寸门禁与锚点校准使用。
static func compute_bounds(root_node: Node3D) -> AABB:
	var has_box := false
	var combined := AABB()
	var inv_root := root_node.global_transform.affine_inverse() if root_node.is_inside_tree() else Transform3D.IDENTITY
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for c in cur.get_children():
			stack.append(c)
		if cur is VisualInstance3D:
			var aabb: AABB = cur.get_aabb()
			if aabb.size.length_squared() <= 0.0:
				continue
			var rel: Transform3D = (inv_root * cur.global_transform) if root_node.is_inside_tree() else cur.transform
			var world_box := rel * aabb
			if not has_box:
				combined = world_box
				has_box = true
			else:
				combined = combined.merge(world_box)
	return combined
