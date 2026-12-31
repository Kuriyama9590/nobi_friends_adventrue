extends RefCounted
## 接力板的只读投影。仅在同一锅的两位搭档都在场时借用现有汤勺、碗和茶巾。
const Relay=preload("res://snow_street/kitchen_relay.gd")
var board:Relay
var props:Node3D
var spoon:Node3D
var cloth:Node3D
var bowl:Node3D
var _taker:=-1
var _side:=Vector3.RIGHT
var _front:=Vector3.BACK

func reset()->void:
	if is_instance_valid(props):props.hide()

func _props(art,taker:int)->void:
	if not is_instance_valid(props):
		props=Node3D.new()
		art.left_meals.add_child(props)
		spoon=art.supper.piece("长柄汤勺")
		cloth=art.supper.piece("餐桌茶巾")
		props.add_child(spoon)
		props.add_child(cloth)
		_taker=-1
	if _taker!=taker:
		if is_instance_valid(bowl):bowl.free()
		bowl=art.supper.piece(board._k._sim.HEROES[taker]+" 的汤碗")
		props.add_child(bowl)
		bowl.get_node("Steam").hide()
		_taker=taker
	art.left_meals.show()
	props.show()
	cloth.hide()
	spoon.visible=true

func focus(sim,k)->Vector3:
	board=k._ui.content.find_child("KitchenRelay",true,false) as Relay
	if not is_instance_valid(board) or not board._current() or not Relay.available(sim,sim.selected,k.helper):
		return Vector3.INF
	if not k._book.at_counter(sim) or sim.people.any(func(a):return a.busy.begins_with("烹饪")):
		return Vector3.INF
	var left:Vector3=sim.at(board._chef)
	var right:Vector3=sim.at(board._mate)
	_side=(right-left).normalized()
	if _side.is_zero_approx():return Vector3.INF
	_front=_side.cross(Vector3.UP)
	if _front.z<0.:
		_front=-_front
		_side=-_side
	return left.lerp(right,.5)+Vector3.UP*.69

func shot(game,point:Vector3)->Array[Vector3]:
	var screen:Vector2=game.get_viewport().get_visible_rect().size
	var edge:float=game.ui.panel.get_global_transform_with_canvas().origin.x
	var distance:float=game.sim.at(board._chef).distance_to(game.sim.at(board._mate))
	var space:=maxf(2.36,(distance+1.15)*screen.y/maxf(1.,edge)*1.53)
	var aim:=point-_side*.035
	return [aim,aim+(_front+Vector3.UP*.45).normalized()*space]

func pose(game)->void:
	if not is_instance_valid(board) or not board._current():return
	var art=game.art
	var giver:int=board._chef if board.scoop else board._mate
	var taker:int=board._mate if board.scoop else board._chef
	var a:Node3D=art.models[giver]
	var b:Node3D=art.models[taker]
	var sign_x:=1. if (b.global_position-a.global_position).dot(_side)>0. else -1.
	var pouring:=board.step==Relay.Step.PASSING
	var held:=board.step==Relay.Step.HELD
	var spill:=board.step==Relay.Step.SPILLED
	var wipe:=board.wipe>0.
	var reach:=smoothstep(0.,Relay.ARRIVE,board.elapsed) if pouring else 1. if held or spill else 0.
	art.ring.hide()
	# 只在这个取景里让开挡住双爪的近处旁观者。生活场景下一帧按原站位重绘。
	for i in 5:
		if i in [giver,taker] or game.sim.people[i].zone!=1:continue
		var delta:Vector3=game.sim.at(i)-game.sim.at(giver).lerp(game.sim.at(taker),.5)
		if delta.dot(_front)<-.18 or absf(delta.dot(_side))>1.1 or delta.length()>1.5:continue
		for n in [art.models[i],art.shadows[i],art.bags[i],art.icons[i]]:n.hide()
	for i in [giver,taker]:
		var actor:Node3D=art.models[i]
		var toward:float=sign_x if i==giver else -sign_x
		var pose:Dictionary={}
		art.supper.pour_pose(pose,.19,i==4)
		actor.rotation.y=atan2(_front.x,_front.z)+toward*.15
		var inward:Transform3D=pose.right_hand if toward>0. else pose.left_hand
		inward.origin+=Vector3(toward*(12.+reach*17.),6.+reach*13.,38.)
		if toward>0.:pose.right_hand=inward
		else:pose.left_hand=inward
		pose.head.basis=Basis(Vector3.UP,toward*(.14+.13*reach))*Basis(Vector3.RIGHT,.19 if not spill else .31)
		actor.animate(pose,"beam" if held else "smile",game.sim.time,false)
	var giving:Node3D=a.parts.right_hand if sign_x>0. else a.parts.left_hand
	var receiving:Node3D=b.parts.left_hand if sign_x>0. else b.parts.right_hand
	var grip:=giving.global_position
	var rim:=receiving.global_position
	_props(art,taker)
	bowl.get_node("Liquid").visible=held
	bowl.global_position=rim+_front*.18+Vector3.DOWN*.065
	bowl.global_basis=Basis(Vector3.UP,atan2(_front.x,_front.z)).scaled_local(Vector3.ONE*.85)
	var aim:=bowl.global_position+Vector3.UP*.12
	if spill:aim=grip.lerp(rim,.5)+_front*.18+Vector3.DOWN*.12
	var direction:=(_front.lerp((aim-grip).normalized(),reach)+Vector3.UP*.12).normalized()
	var size:=lerpf(.81,clampf(grip.distance_to(aim)/.54,.72,1.18),reach)
	spoon.global_transform=Transform3D(Basis(Quaternion(Vector3.BACK,direction)).scaled_local(Vector3.ONE*size),grip)
	if wipe:
		spoon.hide()
		cloth.show()
		cloth.global_position=grip.lerp(rim,1.-board.wipe/.55)+_front*.12
		cloth.global_basis=Basis(Vector3.UP,atan2(_front.x,_front.z)).scaled_local(Vector3.ONE*.48)
