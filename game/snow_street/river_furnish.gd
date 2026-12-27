extends RefCounted
## 河滨公园的可编辑原件在 artwork/winter/library/park.blend。
## 亭柱和坐凳留在主层，斜撑、檐下灯饰和屋面随 CedarRoof 一起隐藏。
const Library = preload("res://snow_street/winter_library.gd")
const Assets = preload("res://snow_street/library/park.res")
const CENTER := Vector2(58., -3.55)

var roof: Node3D
var bulbs := PackedVector4Array()
var colors := PackedColorArray()
var solids := PackedVector3Array()
var fixtures: Array = []


func install(game, _j) -> void:
	var district: Node3D = game.district
	var host := Library.make(Assets, "park", {"town": game.surface})
	if host == null:
		push_error("河滨公园模型或材质缺失")
		return
	roof = host.get_node("CedarRoof") as Node3D
	var data: Dictionary = Assets.get_meta("park")
	fixtures = data.fixtures.duplicate(true)
	bulbs = district.get_meta("bulbs").duplicate()
	colors = district.get_meta("bulb_colors").duplicate()
	var shapes: Dictionary = district.get_meta("occluders").duplicate()
	solids = shapes.street.duplicate()
	bulbs.append_array(data.bulbs)
	colors.append_array(data.colors)
	solids.append_array(data.solids)
	shapes.street = solids
	district.add_child(host)
	district.set_meta("bulbs", bulbs)
	district.set_meta("bulb_colors", colors)
	district.set_meta("occluders", shapes)


func update(game,zone:int)->void:
	if not is_instance_valid(roof) or zone!=0:return
	var p:Vector3=game.sim.at(game.sim.selected)
	var eye:Vector3=game.camera.position
	var a:=Vector2(p.x,p.z)
	var b:=Vector2(eye.x,eye.z)
	# 离开亭子后立即恢复屋顶。俯看时只揭开头顶这块屋面，保留四根柱和坐凳。
	var near:=absf(a.x-CENTER.x)<5.1 and absf(a.y-CENTER.y)<4.55
	var above:=eye.y>2.55 and near
	if not near and eye.y>2.55 and p.y<3.:
		var t:=clampf((3.12-p.y)/maxf(.01,eye.y-p.y),0.,1.)
		var r:=a.lerp(b,t)-CENTER
		above=absf(r.x)<4.74 and absf(r.y)<4.45
	roof.visible=not above
