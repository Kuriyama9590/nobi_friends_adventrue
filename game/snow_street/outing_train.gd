extends RefCounted
## 南街「咔嗒玩具屋」木制小火车（五节：Engine、Car1～Car4）。
## 五节车厢引用 room_details.blend 中的独立原件，只给轮轴和连杆绑定动画。
##
## 契约：
## - Train.build(parent) 在空 parent 下依次创建五个直接子节点 Engine, Car1, Car2, Car3, Car4，
##   五个车根节点局部变换均为单位变换（position=Vector3.ZERO），由调用方摆放（如 x=-1.16..1.16）。
## - 局部坐标：车头朝 -X，轨距方向 / 轮轴沿 Z（近侧朝镜头为 +Z），地面为局部 y=0。
## - 车体沿 X 长 .51（x∈[-.255,.255]），前后各伸出 .035 磁吸扣，扣端在局部 x=±.290；
##   相邻车距 .58 时两端磁吸面恰好相接、互不穿插。车宽 .35～.39，机车最高点 y=.470。
## - 所有车厢底板坐面上沿 y=.13。Car4 保持空座：前后栏顶 ≤.197，近侧(+Z)栏顶 .142 极低不挡人。
## - Car1 木积木小房子，Car2 迷你礼物，Car3 原创木雕小兔与小熊玩偶，Car4 空座。
## - Train.travel(parent, distance)：按带符号局部 X 位移 distance（单位米，正号表示向 +X 移动）
##   设置轮子绝对滚动角 rotation.z = -distance / R，并联动机车两侧连杆；绝不动各节车根变换。
## - Train.paint_last(parent, blue=false)：只切换 Car4/BodyPaint 的材质为浆果红(false，默认)
##   或湖蓝(true)。使用两份独立共享成品材质互换引用，不改材质参数，幂等且多实例互不污染。

const WHEEL_R := 0.058
const WHEEL_Z := 0.126
const CRANK_R := 0.026
const SEAT_Y := 0.13
const BERRY_HEX := "c92c3b"
const LAKE_HEX := "1e88ba"

const Library=preload("res://snow_street/winter_library.gd")
const Pieces=preload("res://snow_street/library/room_details.res")
const CARS := ["木火车头", "积木小屋车厢", "迷你礼物车厢", "木雕玩偶车厢", "留座车厢"]
static var _mat_baked: StandardMaterial3D
static var _mat_red: StandardMaterial3D
static var _mat_blue: StandardMaterial3D


static func build(parent: Node3D) -> void:
	if not is_instance_valid(parent):
		return
	_ensure_materials()
	for label: String in CARS:
		var car := Library.make(Pieces, label, {"Train":_mat_baked, "Paint":_mat_red})
		parent.add_child(car)
		for part: Node3D in car.get_children():
			if part.name.begins_with("Wheel"):
				part.set_meta(&"ot_wheel_r", WHEEL_R)
			elif part.name.begins_with("SideRod"):
				part.set_meta(&"ot_rod_base", part.position)
				part.set_meta(&"ot_rod_crank", CRANK_R)


static func paint_last(parent: Node3D, blue: bool = false) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_ensure_materials()
	var car4 := parent.get_node_or_null("Car4")
	if car4 == null:
		return
	var body := car4.get_node_or_null("BodyPaint") as MeshInstance3D
	if body != null:
		body.material_override = _mat_blue if blue else _mat_red


static func travel(parent: Node3D, distance: float) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	for child in parent.get_children():
		if child is Node3D:
			_travel_node(child as Node3D, distance)


static func _travel_node(node: Node3D, distance: float) -> void:
	if node.has_meta(&"ot_wheel_r"):
		var r: float = float(node.get_meta(&"ot_wheel_r"))
		if r > 0.0001:
			node.rotation = Vector3(0.0, 0.0, -distance / r)
	elif node.has_meta(&"ot_rod_base"):
		var base: Vector3 = node.get_meta(&"ot_rod_base")
		var crank: float = float(node.get_meta(&"ot_rod_crank"))
		# 曲柄销在轮局部初值为 (0, -crank)，随轮转过 theta=-distance/R 后偏移 (crank*sin(theta), -crank*cos(theta))。
		var theta: float = -distance / WHEEL_R
		node.position = Vector3(base.x + crank * sin(theta), WHEEL_R - crank * cos(theta), base.z)
	for child in node.get_children():
		if child is Node3D:
			_travel_node(child as Node3D, distance)


static func _ensure_materials() -> void:
	if _mat_baked == null:
		_mat_baked = StandardMaterial3D.new()
		_mat_baked.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_baked.vertex_color_use_as_albedo = true
		_mat_baked.vertex_color_is_srgb = false
		_mat_baked.cull_mode = BaseMaterial3D.CULL_BACK
	if _mat_red == null:
		_mat_red = _make_paint_mat(BERRY_HEX)
	if _mat_blue == null:
		_mat_blue = _make_paint_mat(LAKE_HEX)


static func _make_paint_mat(hex: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(hex)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = false
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat
