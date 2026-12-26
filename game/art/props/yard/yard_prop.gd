@tool
extends Node3D
## 在编辑器和游戏里使用同一份 GLB。相对摆放由 woodpile.tscn 中的实例变换控制。

const PropSpec := preload("res://art/props/yard/prop_spec.gd")
const Palette := preload("res://art/shared_materials.gd")

@export var spec: PropSpec:
	set(value):
		if spec and spec.changed.is_connected(_apply_spec):
			spec.changed.disconnect(_apply_spec)
		spec = value
		if spec:
			spec.changed.connect(_apply_spec)
		if is_node_ready():
			_apply_spec()


func _ready() -> void:
	_apply_spec()


func is_complete() -> bool:
	if not spec or not has_node("Model") or not has_node("Hotspot"):
		return false
	if $Model.scene_file_path != spec.source_glb:
		return false
	var mesh_node := $Model.get_child(0) as MeshInstance3D if $Model.get_child_count() else null
	return mesh_node != null and mesh_node.mesh != null and mesh_node.mesh.get_surface_count() > 0


func _apply_spec() -> void:
	if not is_complete():
		return
	# 两个源文件均为单网格、底面中心归零。消除文本尺寸末位取整造成的缩放。
	var mesh_node := $Model.get_child(0) as MeshInstance3D
	var native_size := mesh_node.get_aabb().size
	if not native_size.is_finite() or native_size[native_size.min_axis_index()] <= 0.0:
		return
	var ratio := spec.size_m / native_size
	if not ratio.is_finite() or ratio[ratio.min_axis_index()] <= 0.0:
		return
	$Model.scale = Vector3.ONE if ratio.is_equal_approx(Vector3.ONE) else ratio
	$Hotspot.position = spec.hotspot_m * $Model.scale
	for i in mesh_node.mesh.get_surface_count():
		var base := mesh_node.mesh.surface_get_material(i) as BaseMaterial3D
		if not base:
			continue
		var tint: Color = spec.material_tints.get(base.resource_name, Color.WHITE)
		var key: String = spec.shared_materials.get(base.resource_name, "")
		var override: BaseMaterial3D = Palette.for_slot(key, tint)
		if override == null and tint != Color.WHITE:
			override = base.duplicate()
			override.albedo_color = base.albedo_color * tint
		mesh_node.set_surface_override_material(i, override)
