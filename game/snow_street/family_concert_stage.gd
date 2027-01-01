extends RefCounted
## 独立日常的演奏近景。借同一楼层、原班角色和餐具，只在主动开演后取景。
## Sheet 独占时生活场景停止步进，退出原样归还每个改动过的节点与镜头。
var _root:Node3D
var _camera:Camera3D
var _prior:Camera3D
var _saved:Dictionary={}
var _hidden:Array[CanvasItem]=[]
var _cast:Array=[]
var _floor:Vector3
var _panel:Control
var spoon:Node3D
var lid:Node3D
var pot:Node3D
var _radii:Array[float]=[]
var _heads:Array[Node3D]=[]

func _keep(node:Node3D)->void:
	_saved[node]=[node.transform,node.visible]

func begin(game,ids:Array)->void:
	if not game is Node or is_instance_valid(_root):return
	var art=game.art
	_panel=game.ui.panel
	_prior=game.camera
	_floor=Vector3(5.57,.52,4.65) if game.sim.actor().zone==1 else Vector3(7.24,4.10,5.28)
	_root=Node3D.new()
	_root.name="HomeConcert"
	game.add_child(_root)
	_root.position=_floor
	_camera=Camera3D.new()
	_root.add_child(_camera)
	_camera.fov=38.
	_camera.near=_prior.near
	_camera.make_current()
	# 演奏时生活 HUD 停止刷新，只归还本场亲自收起的提示。
	for badge in [game.ui.games_menu.shortcut,game.ui.tip,game.ui.prompt,game.ui.invite_button,
			game.ui.fold_goal,art.idle_caption,game.ui.notice_label]:
		if is_instance_valid(badge) and badge.visible:
			_hidden.append(badge)
			badge.hide()
	for node in [art.ring]+art.icons+art.bags+art.shadows+art.models:
		_keep(node)
		node.hide()
	for i in ids:
		var m:Node3D=art.models[i]
		_cast.append(m)
		_radii.append(art.RATIO[i])
		var head:Node3D=m.root_joint if i==4 else m.parts.head
		_heads.append(head)
		_keep(head)
		for key in ["left_hand","right_hand"]:_keep(m.parts[key])
		m.show()
		var shadow:Node3D=art.shadows[i]
		shadow.show()
		var slot:=_cast.size()-1
		var sign_x:float=-1. if slot%2==0 else 1.
		var front:=slot>=2
		var at:=Vector3(sign_x*(.59 if front else .494),0.,1.26 if front else .0)
		shadow.position=_floor+at+Vector3.UP*.016
		m.position=_floor+at
		m.rotation=Vector3(0,-sign_x*(.83 if front else .23),0)
	pot=art.supper.piece("松绿汤锅")
	lid=art.supper.piece("珐琅锅盖")
	spoon=art.supper.piece("长柄汤勺")
	for prop in [pot,lid,spoon]:_root.add_child(prop)
	pot.get_node("Steam").hide()
	pot.scale=Vector3.ONE*.81
	pot.position=Vector3(0,0,.55)
	lid.position=pot.position+Vector3.UP*.246
	lid.scale=pot.scale

func finish()->void:
	for badge in _hidden:
		if is_instance_valid(badge):badge.show()
	_hidden.clear()
	for n in _saved:
		if is_instance_valid(n):
			n.transform=_saved[n][0]
			n.visible=_saved[n][1]
	if is_instance_valid(_root):
		if _camera.current and is_instance_valid(_prior) and _prior.is_inside_tree():_prior.make_current()
		_root.hide()
		_root.queue_free()
	_root=null
	_saved.clear()
	_cast.clear()
	_radii.clear()
	_heads.clear()

func _frame()->void:
	var screen:=_camera.get_viewport().get_visible_rect().size
	var width:=clampf(_panel.get_global_transform_with_canvas().origin.x,1.,screen.x)
	var focus:=Vector3(0,.43,.67)
	var length:=maxf(3.84,3.98*screen.y/width)
	_camera.position=focus+Vector3(0,.57,1).normalized()*length
	_camera.look_at(_floor+focus)
	_camera.h_offset=(screen.x-width)*length*tan(deg_to_rad(_camera.fov)*.5)/screen.y

func paint(transfer:float,strike:float,age:float,low:bool,tutti:bool)->void:
	if not is_instance_valid(_root):return
	_frame()
	var arc:=sin(PI*transfer)
	var handover:=smoothstep(.08,.48,transfer)
	var take:=smoothstep(.52,.92,transfer)
	var lift:=(1.-strike)*(.086 if low else .203)
	# 勺柄绕盖钮从左爪交到右爪。勺背落在锅盖的前沿，正中留给盖钮。
	var tip:=lid.global_position+Vector3(lerpf(-.114,.114,transfer),.1191+lift+arc*.115,.113)
	# 提勺时以手腕为支点，让握柄留在下巴前下方。
	var direction:=Vector3(lerpf(-.55,.55,transfer),-.083+.04*arc-1.63*lift,-.87).normalized()
	var grip:=tip+direction*.51
	spoon.global_transform=Transform3D(Basis.looking_at(direction).scaled_local(Vector3.ONE*(.51/.54)),grip)
	for i in 2:
		var m:Node3D=_cast[i]
		var side:=1. if i==0 else -1.
		var weight:=1.-take if i==0 else handover
		var motion:=strike*weight
		_heads[i].basis=Basis(Vector3.RIGHT,.09+motion*(.045 if low else .16))*_saved[_heads[i]][0].basis
		var hand:Node3D=m.parts.right_hand if i==0 else m.parts.left_hand
		var other:Node3D=m.parts.left_hand if i==0 else m.parts.right_hand
		var rest:=m.global_position+Vector3(side*.15,.25,.22)*_radii[i]
		if tutti:
			rest=rest.lerp(pot.global_position+Vector3(-side*.29,.216,-.025),strike)
		var grasp:=grip-direction*.127*arc if i==1 else grip
		hand.global_position=rest.lerp(grasp,weight)
		other.global_position=m.global_position+Vector3(-side*.22,.21+.028*motion,.14)*_radii[i]
	# 只响应玩家的有效跟拍，前奏和漏拍都不代打。双爪拍合后张开，嘴型保持原样。
	var clap:=0.
	if age>=0. and age<.38:
		clap=smoothstep(0.,.084,age)*(1.-smoothstep(.135,.355,age))
	for i in [2,3]:
		var m:Node3D=_cast[i]
		var side:=1. if i==2 else -1.
		m.rotation.y=side*.68+(.0 if low else (.5-transfer)*.25)
		_heads[i].basis=Basis(Vector3.RIGHT,.11*clap)*_saved[_heads[i]][0].basis
		var fruit:bool=m.hero=="Yesbi"
		var gap:=lerpf(.143 if low else .206,.048 if fruit else .062,clap)
		var depth:=lerpf(.213,.275,clap) if fruit else lerpf(.204,.286,clap)
		for key in ["left_hand","right_hand"]:
			var point:=Vector3(-gap if key=="left_hand" else gap,.313+.027*clap if fruit else .225+.05*clap,depth)
			m.parts[key].global_position=m.global_position+m.global_basis.orthonormalized()*point*_radii[i]
