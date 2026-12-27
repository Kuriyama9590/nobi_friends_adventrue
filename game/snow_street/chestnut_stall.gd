extends RefCounted
## 栗香记的炉口。铜箍、铆钉、扬料板在桶上，架子和小熊不跟着转。
const Tumble=preload("res://snow_street/chestnut_tumble.gd")
const Shift=preload("res://snow_street/shop_shift.gd")
const Joinery=preload("res://snow_street/winter_joinery.gd")
const Assets=preload("res://art/asset_loader.gd")
const ROASTER_GLB:="res://art/props/chestnut_roaster.glb"
const AXIS:=Vector3(-.154,.752,-.248)
const TILT:=-.224
const ORIGIN:=Vector3(-25.,1.0465,-46.5)
const HOME:=Vector3(1.16,-.215,-.52)
const CALLS:=["糖炒栗子嘞！刚出锅，烫手哦。","来尝一颗？我给你挑个开口的。","这锅可香啦，隔老远就闻见了吧？"]
var root:Node3D
var drum:Node3D
var rattle:AudioStreamPlayer
var gain:=0.
var grate:Node3D
var bear:Node3D
var bag:Node3D
var box:PanelContainer
var tail:Polygon2D
var words:Label
var tumble:=Tumble.new()
var t:=0.
var near:=false
var age:=30.
var call_no:=-1
var last_open:=true
var close_up:=false

func setup(g,_b)->void:
	var shop:Node3D=g.district.get_node("StoreNorth0")
	shop.get_node("ChestnutPan").hide()
	root=_branch(shop,"ChestnutStall",ORIGIN)
	rattle=AudioStreamPlayer.new()
	rattle.name="Rattle"
	rattle.stream=preload("res://snow_street/chestnut_rattle.res")
	rattle.volume_db=-72.
	root.add_child(rattle)
	var roaster_inst:Node3D=Assets.instantiate(ROASTER_GLB)
	var axle:Node3D=null
	if roaster_inst!=null:
		roaster_inst.name="RoasterGLB"
		root.add_child(roaster_inst)
		var g_axle:=roaster_inst.find_child("Axle",true,false) as Node3D
		var g_drum:=roaster_inst.find_child("IronDrum",true,false) as Node3D
		var g_embers:=roaster_inst.find_child("EmberCoalBed",true,false) as Node3D
		if g_axle!=null and g_drum!=null:
			axle=g_axle
			axle.rotation.x=TILT
			drum=g_drum
			grate=g_embers if g_embers!=null else _branch(root,"Embers")
		else:
			roaster_inst.queue_free()
			roaster_inst=null
	if roaster_inst==null:
		# 正常使用原有店铺 GLB，缺少炉体时仍用同一套备用炉和转轴。
		var frame:=_branch(root,"Frame")
		_mount(frame,"栗子铺备用炉座",g.surface)
		grate=_branch(root,"Embers")
		_mount(grate,"栗子铺备用火床",g.surface)
		axle=_branch(root,"Axle",AXIS)
		axle.rotation.x=TILT
		drum=_branch(axle,"IronDrum")
		_mount(drum,"栗子铺备用烤筒",g.surface)
	tumble.setup(axle,drum)
	# 橱窗与门内共享同一位当班店员的外观，打烊回家另由 ShopShift 负责。
	bear=g.art.stores.get_node("Room18/Clerk").duplicate()
	bear.name="Roaster"
	# 店内脚下有独立踏台，临街模型的两脚始终在柜体后。
	bear.get_node("Left").hide()
	bear.get_node("Right").hide()
	root.add_child(bear)
	bear.position=HOME
	bear.scale=Vector3(.955,1.06,.955)
	bear.show()
	bag=_branch(bear.get_node("Sleeves"),"BrownBag",Vector3(0.,.315,.61))
	bag.scale=Vector3(1.,.785,1.)
	_mount(bag,"炒栗子纸袋",g.surface)
	_overlay(g.ui)

func _branch(parent:Node,label:String,pos:=Vector3.ZERO)->Node3D:
	var part:=Node3D.new()
	part.name=label
	parent.add_child(part)
	part.position=pos
	return part

func _mount(node:Node3D,label:String,surface:ShaderMaterial)->void:
	Joinery.Library.mount(node,Joinery.Parts,label,{},{"town":surface})

func _overlay(ui)->void:
	box=PanelContainer.new()
	box.name="ChestnutCall"
	box.hide()
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var card:=StyleBoxFlat.new()
	card.bg_color=Color("fff4da")
	card.set_corner_radius_all(19)
	card.border_color=Color("8b4827")
	card.set_border_width_all(2)
	card.content_margin_left=18.
	card.content_margin_right=18.
	card.content_margin_top=8.
	card.content_margin_bottom=8.
	card.shadow_size=4
	card.shadow_color=Color("381a174e")
	box.add_theme_stylebox_override("panel",card)
	ui.add_child(box)
	words=ui.label(box,"",22 if ui.phone else 19,"74381f")
	words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	words.add_theme_font_override("font",ui.bold)
	tail=Polygon2D.new()
	tail.polygon=PackedVector2Array([Vector2(-10.,-2.),Vector2(10.,-2.),Vector2(-4.,10.)])
	tail.color=card.bg_color
	box.add_child(tail)

func _bark(g,dt:float,inspecting:bool)->void:
	var cam:Camera3D=g.camera
	var head:=ORIGIN+HOME+Vector3.UP*1.31
	var a:Dictionary=g.sim.actor()
	var gap:float=a.p.distance_to(Vector2(-24.74,-46.29))
	var in_front:bool=cam.position.z>ORIGIN.z+.1 and not cam.is_position_behind(head)
	var seeing:bool=inspecting or (in_front and gap<(6.2 if near else 4.39))
	var hud:bool=g.ui.visible and g.ui.page=="" and not g.snapping and not g.sim.meeting and not g.sim.days.tale.away and g.sim.story<=0.
	if hud and seeing and ((not near and age>8.) or (inspecting and not close_up and age>3.75)):
		call_no=(call_no+1)%CALLS.size()
		age=0.
		words.text=CALLS[call_no]
		box.reset_size()
	close_up=inspecting
	near=seeing and hud
	age+=dt
	box.visible=near and age<3.55
	if not box.visible:return
	var at:=cam.unproject_position(head)
	var view:Vector2=g.get_viewport().get_visible_rect().size
	if at.y<box.size.y+17. or at.x<.0 or at.x>view.x or at.y>view.y-24.:
		box.hide()
		return
	var float_y:=0. if g.ui.motion_off else (1.-smoothstep(.0,.32,age))*6.
	box.position=Vector2(clampf(at.x-.48*box.size.x,12.,maxf(12.,view.x-box.size.x-12.)),at.y-box.size.y-12.+float_y).round()
	tail.position=Vector2(clampf(at.x-box.position.x,26.,box.size.x-26.),box.size.y-1.)
	box.modulate.a=1. if g.ui.motion_off else smoothstep(.0,.17,age)*(1.-smoothstep(3.13,3.55,age))

# 以玩家到柜台的距离衰减。进店、暂停或关音效即停，炉房特写保留近处的声音。
func _listen(g,dt:float,selling:bool)->void:
	if not selling or not g.eve.audio or g.paused or g.ui.page!="":
		if rattle.playing:rattle.stop()
		gain=0.
		return
	var distance:float=g.sim.actor().p.distance_to(Vector2(ORIGIN.x+AXIS.x,ORIGIN.z))
	var here:bool=g.north.active=="栗子炉房"
	var target:=.8 if here else .54*(1.-smoothstep(1.7,7.4,distance))
	if target<=0. and gain<=.001:
		if rattle.playing:rattle.stop()
		return
	gain=lerpf(gain,target,1.-exp(-9.*dt))
	rattle.volume_db=linear_to_db(maxf(gain,.0001))
	if not rattle.playing and gain>.001:rattle.play(fmod(t,rattle.stream.get_length()))

func update(g,dt:float,zone:int)->void:
	var open:bool=zone==0 and g.sim.open("栗香记")
	_listen(g,dt,open)
	if zone!=0:
		if near:g.surface.set_shader_parameter("rattle_talk",0.)
		near=false
		close_up=false
		box.hide()
		return
	grate.visible=open
	bear.visible=open
	if open!=last_open:
		g.exhaust.set_shader_parameter("roasting",open)
		last_open=open
	if not open:
		near=false
		close_up=false
		age=30.
		box.hide()
		return
	var inspecting:bool=g.north.active=="栗子炉房"
	if not inspecting and g.camera.position.distance_squared_to(ORIGIN)>24.*24.:
		near=false
		close_up=false
		age=minf(30.,age+dt)
		box.hide()
		return
	var step:=0. if g.paused else dt
	_bark(g,step,inspecting)
	var speak:=0. if not box.visible or g.ui.motion_off else smoothstep(.02,.19,age)*(1.-smoothstep(2.35,2.82,age))*(.48+.39*sin(age*16.)+.13*cos(age*22.3))
	g.surface.set_shader_parameter("rattle_talk",speak)
	if g.ui.motion_off:
		bear.position=HOME
		bear.rotation=Vector3(0.,-.16,0.)
		Shift.limbs(bear,0.,0.,1.57)
		return
	t+=step
	tumble.spin(step)
	# 把纸袋先托起来给客人看，接着左右一抖把栗子墩实，低头看一眼炉口。
	var hail:=smoothstep(.04,.49,age)*(1.-smoothstep(1.74,2.57,age))
	var glance:float=sin(t*.84)*.5+.5
	var bob:=cos(t*3.2)*.005+hail*.009
	var shake:=sin(t*11.4)*.021*smoothstep(.18,.61,glance)*(1.-hail)
	var target:=clampf((g.camera.position.x-ORIGIN.x-HOME.x)*.123,-.28,.22)
	bear.position=HOME+Vector3.UP*bob
	bear.rotation=Vector3(lerpf(.043*glance,-.021,hail),lerpf(-.083-.217*glance,target,hail),shake-.029*hail)
	Shift.limbs(bear,.958*hail+shake*4.,0.,1.587+1.19*hail+13.*shake)
