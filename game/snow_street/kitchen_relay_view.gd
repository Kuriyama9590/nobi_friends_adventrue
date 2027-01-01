extends RefCounted
## 只在玩家打开这锅的接力板后借用岛台。全部位置是演出坐标，不写队伍、待办或厨房账本。
const Relay=preload("res://snow_street/kitchen_relay.gd")
const WORK:=Vector3(14.59,1.692,4.97)
const UP:=Vector3.UP
const AIM:=WORK+Vector3(0,.235,-.18)
var board:Relay
var props:Node3D
var spoon:Node3D
var cloth:Node3D
var bowl:Node3D
var pot:Node3D
var drops:Array[MeshInstance3D]=[]
var _taker:=-1
var _chef_left:=true

func reset()->void:
	if is_instance_valid(props):props.hide()

func _props(art,taker:int)->void:
	if not is_instance_valid(props):
		props=Node3D.new()
		art.left_meals.add_child(props)
		spoon=art.supper.piece("长柄汤勺")
		cloth=art.supper.piece("餐桌茶巾")
		pot=art.supper.piece("松绿汤锅")
		for item in [spoon,cloth,pot]:props.add_child(item)
		pot.get_node("Steam").hide()
		var ink:=StandardMaterial3D.new()
		ink.albedo_color=Color("f99032")
		ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		drops.clear()
		for i in 3:
			var bead:MeshInstance3D=art.drops[0].get_child(0).duplicate()
			bead.material_override=ink
			bead.scale=Vector3(.035,.014,.035)
			props.add_child(bead)
			drops.append(bead)
		_taker=-1
	if _taker!=taker:
		if is_instance_valid(bowl):bowl.free()
		bowl=art.supper.piece(board._k._sim.HEROES[taker]+" 的汤碗")
		props.add_child(bowl)
		bowl.get_node("Steam").hide()
		_taker=taker
	art.left_meals.show()
	props.show()

func focus(sim,k)->Vector3:
	board=k._ui.content.find_child("KitchenRelay",true,false) as Relay
	if not is_instance_valid(board) or not board._current() or not Relay.available(sim,sim.selected,k.helper):
		return Vector3.INF
	if not k._book.at_counter(sim) or sim.people.any(func(a):return a.busy.begins_with("烹饪")):
		return Vector3.INF
	_chef_left=sim.at(board._chef).x<=sim.at(board._mate).x
	return AIM

func shot(game,point:Vector3)->Array[Vector3]:
	var screen:Vector2=game.get_viewport().get_visible_rect().size
	var edge:float=game.ui.panel.get_global_transform_with_canvas().origin.x
	var distance:=maxf(3.08,3.39*screen.y/maxf(1.,edge))
	return [point,point+Vector3(0,.49,1.).normalized()*distance]

func pose(game)->void:
	if not is_instance_valid(board) or not board._current():return
	# 主镜头切页会缓动侧移，首帧已换机位，须同时让出真实面板宽度。
	game.camera.h_offset=game._sidebar_shift(AIM,0.)
	var art=game.art
	var giver:int=board._chef if board.scoop else board._mate
	var taker:int=board._mate if board.scoop else board._chef
	var side:=1. if board.scoop==_chef_left else -1.
	var across:=Vector3.RIGHT*side
	var held:=board.step==Relay.Step.HELD
	var spill:=board.step==Relay.Step.SPILLED
	var wipe:=board.wipe>0.
	var reach:=smoothstep(0.,Relay.ARRIVE,board.elapsed) if board.step==Relay.Step.PASSING else 1. if held or spill else 0.
	var low:bool=game.ui.motion_off
	var arc:=sin(PI*reach)
	var stroke:=1.-board.wipe/.55
	var sweep:=-cos(TAU*stroke)*(.076 if low else .13) if wipe else 0.
	_props(art,taker)
	art.ring.hide()
	for i in 5:
		if game.sim.people[i].zone!=1:continue
		for n in [art.shadows[i],art.bags[i],art.icons[i]]:n.hide()
		if i not in [giver,taker]:art.models[i].hide()
	for i in [giver,taker]:
		var actor:Node3D=art.models[i]
		var toward:float=side if i==giver else -side
		var ratio:float=art.RATIO[i]
		var body:Dictionary={}
		art.supper.pour_pose(body,.19,i==4)
		var lean:=.027 if wipe else .018*reach
		actor.show()
		actor.position=WORK+Vector3(-toward*(.491-lean)+sweep*.32,-.075+.24*(1.-ratio),-.46)
		actor.rotation=Vector3(.09 if wipe else 0.,toward*(.29+.18*reach),0.)
		body.head.basis=Basis(UP,toward*(.13+.11*reach))*Basis(Vector3.RIGHT,.29 if spill or wipe else .17)
		actor.animate(body,"beam" if held else "smile",game.sim.time,false)
	var a:Node3D=art.models[giver]
	var b:Node3D=art.models[taker]
	var giving:Node3D=a.parts.right_hand if side>0. else a.parts.left_hand
	var free:Node3D=a.parts.left_hand if side>0. else a.parts.right_hand
	var receiving:Node3D=b.parts.left_hand if side>0. else b.parts.right_hand
	var support:Node3D=b.parts.right_hand if side>0. else b.parts.left_hand
	pot.global_transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.69),WORK-across*.51+Vector3.BACK*.14)
	var follow:=0. if spill or wipe else reach
	bowl.global_transform=Transform3D(Basis.IDENTITY,WORK+across*(.525-.254*follow)+Vector3(0,.073+.069*follow,.052))
	for detail in ["Liquid","Part05","Part06","Part07"]:bowl.get_node(detail).visible=held
	# 两只爪分别包住碗的两侧。茶巾的原点在左边，不能把它的边缘当中心。
	var rim:=bowl.global_position+Vector3(0,.018,-.065)
	receiving.global_position=rim-across*.188
	support.global_position=rim+across*.188
	free.global_position=pot.global_position-across*.27+Vector3(0,.17,-.05)
	spoon.visible=not wipe
	cloth.visible=wipe
	for i in 3:
		drops[i].visible=spill or (wipe and stroke<.12+.13*i)
		drops[i].global_position=WORK+Vector3((i-1)*.109,.051,.098 if i!=1 else .168)
	if wipe:
		var center:=WORK+Vector3(sweep,.044,.089+.06*sin(PI*stroke))
		cloth.global_transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.46),center-Vector3(.51,0,.036)*.46)
		giving.global_position=center-across*.098+UP*.062
		receiving.global_position=center+across*.098+UP*.062
		return
	# 勺尖沿弧线从汤面到碗心。固定勺长，由勺尖和倾角反求握柄，收勺时让开成品。
	var start:=pot.global_position+Vector3(0,.213,0)
	var finish:=bowl.global_position+UP*.14
	if spill:finish=WORK+Vector3(0,.09,.04)
	if held:finish+=UP*.113-across*.138
	var tip:=start.lerp(finish,reach)+Vector3(0,.063 if low else .12,.13)*arc
	# 沿柄滑握，避免横越时爪被塞进脸里；勺身与勺头始终保持同一尺寸。
	var grip:=WORK-across*(.327-.124*reach)+Vector3(0,.239+.046*arc,-.071)
	if spill:grip-=across*.092
	grip=tip+tip.direction_to(grip)*minf(.455,tip.distance_to(grip))
	var axis:=Basis.looking_at(grip-tip,UP)
	giving.global_position=grip
	spoon.global_transform=Transform3D(axis.scaled_local(Vector3.ONE*.86),tip-axis.z*(.54*.86))
