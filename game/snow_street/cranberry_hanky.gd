extends RefCounted
## 手帕的折痕、绣线和莓果保存在 handgifts.blend 的顶点色里。
const Library = preload("res://snow_street/winter_library.gd")
const Props = preload("res://snow_street/library/handgifts.res")
static var _mat: StandardMaterial3D


static func build(root: Node3D) -> void:
	if root == null or root.get_node_or_null("CranberryHanky") != null:
		return
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.cull_mode = BaseMaterial3D.CULL_BACK
	Library.mount(root, Props, "红莓绣花手帕", {}, {"Berry": _mat})
