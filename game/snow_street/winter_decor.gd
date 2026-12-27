extends Node3D
## 运行时家居单独挂在生活场景。已有桌几和坐垫继续由 Rooms 管理。
const Library=preload("res://snow_street/winter_library.gd")
const Pieces=preload("res://snow_street/library/room_details.res")
var globe:=Node3D.new()
var garland:=Node3D.new()
var tea:=Node3D.new()
var mugs:=Node3D.new()
var vapors:=Node3D.new()
var flakes:Array=[]
var stars:Array=[]
var steam:Array=[]
var outlets:Array[Vector3]=[]
var materials:={}
var cups:Array=[]
var keepsakes:Array=[]
const Visits=preload("res://snow_street/winter_visits.gd")

const Friend=preload("res://snow_street/snow_friend.gd")
const Wishes=preload("res://snow_street/snow_wishes.gd")
var snowman:Friend
var _shown:Dictionary={}

## 夜市、圣诞午饭和客厅用同一片有 UV 的薄雾。先做全屏景深，再叠半透明水汽。
static func warm_mist()->MeshInstance3D:
	var mist:=ShaderMaterial.new()
	mist.shader=preload("res://snow_street/tale_steam.gdshader")
	mist.render_priority=4
	return Library.single(Pieces,"茶桌热气",{},{"Warmth":mist})

func _ready()->void:
	add_child(globe)
	globe.position=Vector3(4.904,1.087,7.302)
	var glass:=ShaderMaterial.new()
	glass.shader=preload("res://snow_street/globe.gdshader")
	glass.render_priority=6
	Library.mount(globe,Pieces,"雪夜水晶球",materials,{"Glass":glass})
	for i in 44:flakes.append(globe.get_node("Flake%02d"%i))
	add_child(garland)
	Library.mount(garland,Pieces,"客厅星星灯串",materials)
	for i in 11:stars.append(garland.get_node("Star%02d"%i))
	for node in [tea,mugs,vapors]:
		add_child(node)
		node.position=Vector3(7.72,1.064,6.46)
	Library.mount(tea,Pieces,"冬青茶壶",materials)
	Library.mount(mugs,Pieces,"热可可与棉花糖",materials)
	for i in 5:
		var cup:Node3D=mugs.get_node("Mug%d"%i)
		cups.append(cup)
		outlets.append(cup.transform*cup.get_node("Lip").position)
	var spout:Node3D=tea.get_node("Spout")
	outlets.append(spout.transform*(Vector3.UP*.5))
	var veil:=warm_mist()
	for i in outlets.size():
		var strand:MeshInstance3D=veil if i==0 else veil.duplicate()
		strand.name="Steam%02d"%i
		vapors.add_child(strand)
		strand.scale=Vector3(.151,.234,1.) if i<cups.size() else Vector3(.087,.193,1.)
		steam.append(strand)
	for card in Visits.CARDS:
		var token:=Library.colored(Pieces,"纪念挂件·"+card[3],materials)
		add_child(token)
		keepsakes.append(token)

# 商店水晶球跟着前院的成品。壁炉礼物单独记住平安夜，两个摆件互不换衣。
func _show_friend(sim)->void:
	var raw:Variant=sim.done.get(Wishes.KEY)
	var record:Dictionary=raw if raw is Dictionary else {}
	if is_instance_valid(snowman) and _shown==record:return
	if not is_instance_valid(snowman):
		snowman=Friend.new()
		snowman.name="Snowman"
		globe.get_node("SnowSeat").add_child(snowman)
	_shown=record.duplicate(true)
	var look:=Wishes.current(sim)
	if look.is_empty():look=[0,1,-1]
	snowman.dress(look[0],look[1],look[2])

func paint(sim,zone:int,calm:=false)->void:
	visible=zone==1
	if not visible:return
	var d=sim.days
	var t:float=sim.time
	var n=d.night
	for j in keepsakes.size():
		var spot:int=n.slots.find(j)
		var token:Node3D=keepsakes[j]
		token.visible=spot>=0
		if spot>=0:
			token.position=Vector3(3.32+spot*1.24,2.24,1.52)
			token.rotation.z=.045*sin(t*1.83+spot*.8)
	tea.rotation.y=[0.,PI*.5,PI][n.settings.tea]
	var style:int=n.settings.lamps
	garland.position.y=[0.,-.22,.19][style]
	garland.rotation.z=-.038 if style==2 else 0.
	var active:String=d.using if t<d.until else ""
	globe.visible="globe" in d.placed
	garland.visible="lamps" in d.placed
	tea.visible="tea" in d.placed
	var serving:String=d.shared if sim.story>0. else d.warm(sim)
	mugs.visible=serving=="热可可" or active=="tea"
	var served:bool=serving=="胡萝卜浓汤"
	vapors.visible=served or mugs.visible or tea.visible
	if globe.visible:
		_show_friend(sim)
		globe.rotation.y=.6*sin(t*5.) if active=="globe" else 0.
		for j in flakes.size():
			var u:=fposmod(t*(.86 if active=="globe" else [.16,.39,.68][n.settings.globe])+j*.217,1.)
			var r:=sqrt(u*(1.-u))*(.45+.17*sin(j*13.))
			flakes[j].position=Vector3(sin(j*2.4+t)*r,.751-u*.504,cos(j*2.4+t)*r)
	if garland.visible:
		for j in stars.size():
			var twinkle:=sin(4.*t-j*.94)
			stars[j].rotation.z=.16*twinkle
			stars[j].scale=Vector3.ONE*(1.+(.46 if active=="lamps" else .088)*twinkle)
	if vapors.visible:_steam(.32 if calm else t,served or mugs.visible)

func _steam(t:float,filled:bool)->void:
	var lens:=get_viewport().get_camera_3d()
	for j in steam.size():
		var strand:MeshInstance3D=steam[j]
		var pot:=j==cups.size()
		strand.visible=tea.visible if pot else filled
		if not strand.visible:continue
		var source:=tea.basis*outlets[j] if pot else outlets[j]
		strand.position=source+Vector3.UP*strand.scale.y*.51
		if lens:
			var facing:=lens.global_position-strand.global_position
			strand.rotation.y=atan2(facing.x,facing.z)
		strand.set_instance_shader_parameter("moment",t+j*.41)
