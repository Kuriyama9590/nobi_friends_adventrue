@tool
extends Resource
## 后院道具的成品规格。尺寸与热点均以底面中心为原点，单位为米。

@export_file("*.glb") var source_glb: String
@export var generator: String
@export var size_m: Vector3:
	set(value):
		size_m = value
		emit_changed()

## 键为 GLB 材质槽名。白色沿用原始 PBR 贴图，其他颜色只给当前实例调色。
@export var material_tints: Dictionary[String, Color]:
	set(value):
		material_tints = value
		emit_changed()

## 键沿用上面的材质槽名，值为 art/materials/palette.json 中的编号（如 warm_wood）。
## 留空沿用 GLB，选择共享贴图时按米计算三平面投影，调色仍然有效。
@export var shared_materials: Dictionary[String, String]:
	set(value):
		shared_materials = value
		emit_changed()

## 仅供预览和动作定位，不注册交互或碰撞。坐标使用未缩放的模型空间。
@export var hotspot_label: String
@export var hotspot_m: Vector3:
	set(value):
		hotspot_m = value
		emit_changed()
