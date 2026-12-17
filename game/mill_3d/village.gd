extends Node3D

## 各门牌是独立的遮挡单位。门位、开间、进深和楼层直接取自平面图。
const Front = preload("res://mill_3d/village_front.gd")
const Wheel = preload("res://mill_3d/wheel.gd")
var wheel := Wheel.new()
var _finish: ShaderMaterial
var _lit: ShaderMaterial
var _smoke := ShaderMaterial.new()
var _cloth := ShaderMaterial.new()
var _homes: Array[Front] = []
var _ovens: Array[Front] = []
var _scarf: MeshInstance3D
var _chalk: Label3D
var _time := 0.
var _open := ""
var _moving := {}
var _counters := {}
var _flags: Dictionary


func build(plan) -> void:
	_smoke.shader = preload("res://mill_3d/village_hearth.gdshader")
	_cloth.shader = preload("res://mill_3d/village_linen.gdshader")
	var puff := QuadMesh.new()
	puff.material = _smoke
	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.mesh = puff
	cloud.instance_count = 9
	for i in 9: cloud.set_instance_transform(i, Transform3D.IDENTITY)
	var font := SystemFont.new()
	font.font_names = ["Microsoft YaHei","PingFang SC","Noto Sans CJK SC"]
	font.font_weight = 700
	for id: String in plan.places:
		var site: Dictionary = plan.places[id]
		if site.levels == 0 or id == "08": continue
		var footprint: Rect2 = site.rect
		var middle := footprint.get_center() / float(plan.M)
		var house := Front.new()
		house.name = id
		house.position = Vector3(middle.x, 0., middle.y)
		add_child(house)
		var mesh := house.construct(site, footprint.size / float(plan.M), font)
		if house.counter: _counters[id] = house.counter
		if not _finish:
			_finish = mesh.material_override.duplicate()
			_lit = mesh.material_override.duplicate()
			_lit.set_shader_parameter("window_light",1.)
		if house.life.fabric:
			house.life.fabric.material_override = _cloth
			if id=="04": _scarf = house.life.fabric
		if id=="05": _chalk = house.chalk
		if house.chimney!=Vector3.ZERO:
			house.life.hearth(house,house.chimney,cloud)
		if id.begins_with("H"):
			_homes.append(house)
			house.life.smoke.hide()
		else:
			mesh.material_override = _finish
			if house.life.smoke: _ovens.append(house)
		if id == "01":
			house.add_child(wheel)
			# 轮轴随整镇水位抬高，最下方斗板保留试样的吃水深度。
			wheel.position.y = -.18 - Wheel.SURFACE
			wheel.build()


func advance(dt: float, drive_on: bool) -> void:
	wheel.advance(dt, drive_on)


func set_night(amount: float) -> void:
	_finish.set_shader_parameter("window_light", clampf(amount, 0., 1.))
	_smoke.set_shader_parameter("night",clampf(amount,0.,1.))


func door(id: String) -> void:
	if id==_open: return
	if _open!="": _moving[_open] = get_node(_open)
	_open = id if not id.is_empty() and has_node(id) else ""
	if _open!="": _moving[_open] = get_node(_open)


func sync(flags: Dictionary,minute: int,t: float) -> void:
	_flags = flags
	var dt := clampf(t-_time,0.,.1)
	_time = t
	_smoke.set_shader_parameter("breeze",t)
	_cloth.set_shader_parameter("breeze",t)
	for house in _ovens:
		house.life.smoke.visible = minute>=260 and minute<=1270
	for house in _homes:
		house.life.delivery(flags.get(house.name,false),_lit,house.kit_finish)
	if _scarf: _scarf.visible = not flags.get("scarf",false)
	if _chalk:
		var bread := str(flags.get("bread_name",""))
		if bread.is_empty(): bread = "今日试吃" if flags.get("apron",true) else "请勿叫醒"
		if _chalk.text!=bread:
			_chalk.text = bread
			_chalk.pixel_size = minf(.0037,2.82/(bread.length()*80.))
	if _moving.is_empty(): return
	for id in _moving.keys():
		if not _moving[id].life.move_door(id==_open,dt): _moving.erase(id)


func interact(id: String,action,phase: float) -> void:
	for key in _counters:
		if key==id and action!=null and phase>.001: _counters[key].play(action)
		else: _counters[key].idle(_flags)
