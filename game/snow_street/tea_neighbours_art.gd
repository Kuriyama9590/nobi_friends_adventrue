extends RefCounted
## 只摆放室内现成杯子和当班店员。与原店铺共用模型、换班和动作，不占用街坊委托的演员。
const Tea=preload("res://snow_street/tea_neighbours.gd")
const Shift=preload("res://snow_street/shop_shift.gd")
const PLACES:=[Vector3.ZERO,Vector3(2.81,1.293,3.773),Vector3(7.646,.917,6.813)]
var cup:Node3D
var visitor:Node3D
var _page_state:=[]

func install(game)->void:
	if is_instance_valid(cup):return
	cup=game.art.rooms.get_node("Tableware/Tea").duplicate(0)
	cup.name="QinglanCup"
	game.art.rooms.get_node("Lounge").add_child(cup)
	cup.scale=Vector3.ONE*.32
	cup.hide()

func _welcome(game)->void:
	visitor=game.art.stores.get_node("Room7/Clerk").duplicate(0)
	visitor.name="QinglanGuest"
	game.art.rooms.get_node("Lounge").add_child(visitor)
	for batch in visitor.find_children("*","MultiMeshInstance3D",true,false):
		batch.material_override=game.interior
	var mug:Node3D=game.art.rooms.get_node("Tableware/Cocoa").duplicate(0)
	visitor.get_node("Sleeves").add_child(mug)
	mug.scale=Vector3.ONE*.48
	mug.position=Vector3(0,.216,.61)

func update(game)->void:
	var sim=game.sim
	var tea:Tea=sim.days.tea
	# 宽页打开时生活时钟仍在走，只在换人、打烊、到约等状态改变时重排。
	if game.ui.page==Tea.PAGE:
		var current:=[tea.get_instance_id(),sim.selected,sim.actor().zone,Tea.today(sim),Tea.counter(sim),sim.open(Tea.SHOP),tea.due(sim),tea.revision]
		if not _page_state.is_empty() and current!=_page_state:game.ui.rebuild()
		_page_state=current
	else:_page_state.clear()
	cup.visible=tea.souvenir>0 and sim.actor().zone==1
	if cup.visible:cup.position=PLACES[tea.souvenir]
	if not tea.visiting(sim) or game.art.shift.sample(sim,Tea.ROOM).phase!="home" or game.ui.page=="衣橱":
		if visitor:visitor.hide()
		return
	if not visitor:_welcome(game)
	var p:=tea.guest_spot
	var delta:Vector2=sim.actor().p-p
	visitor.visible=not sim.people.any(func(a):return a.zone==1 and a.p.distance_to(p)<1.05)
	visitor.position=Vector3(p.x,sim.nav.ground(1,p),p.y)
	visitor.rotation=Vector3(0,atan2(delta.x,delta.y),0)
	Shift.limbs(visitor,0.,0.,.5 if game.ui.motion_off else .5+.5*sin(sim.time*2.))
