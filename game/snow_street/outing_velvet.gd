extends RefCounted
## 试衣帘从镜头近处滑开，丝绒褶子沿着帘杆收拢。末端留一条象牙白滚边。
const Library=preload("res://snow_street/winter_library.gd")
const Pieces=preload("res://snow_street/library/room_details.res")

static func build()->Node3D:
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	return Library.make(Pieces,"试衣间丝绒帘",{"Velvet":mat})
