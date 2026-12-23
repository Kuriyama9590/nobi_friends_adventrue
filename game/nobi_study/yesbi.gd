extends "res://nobi_study/nobi.gd"

# 叶丛和手随胡萝卜本体一起运动，脚保留独立的落地点。
const ROOT_SHAPE=[
	Vector3(0,-94,0),Vector3(14,-91,11),Vector3(30,-82,26),
	Vector3(45,-66,37),Vector3(54,-48,45),Vector3(61,-23,51),
	Vector3(63,0,54),Vector3(58,20,50),Vector3(46,37,42),
	Vector3(26,50,27),Vector3(0,55,0)]
var root_joint:=Node3D.new()
var greens:=Node3D.new()
var blades:Array[MeshInstance3D]=[]
var angles:=[1.08,.27,-.76]

func _ready() -> void:
	hero="Yesbi"
	_init_face()
	# 网页导出与动作工具按关节名找部件，避免节点创建顺序改变自动编号。
	root_joint.name="fruit"
	greens.name="greens"
	add_child(root_joint)
	var fruit:=_piece(root_joint,_loft(ROOT_SHAPE,false,true),Color("ffaf08"),5,3.4)
	fruit.material_override.set_shader_parameter("lines",canvas.get_texture())
	root_joint.add_child(greens)
	greens.position=Vector3(-7.,43.,-6.)
	for i in 3:
		var blade:=_piece(greens,_ball(Vector3([22.,24.,23.][i],[32.,34.,29.][i],19.)),[Color("6db536"),Color("80c544"),Color("73b83c")][i],6,3.1)
		blades.append(blade)
	for side in ["left","right"]:
		for kind in ["hand","foot"]:
			var joint:=Node3D.new()
			var key:String=side+"_"+kind
			joint.name=key
			parts[key]=joint
			if kind=="hand":root_joint.add_child(joint)
			else:add_child(joint)
			var size:=Vector3(11.,8.4,8.4) if kind=="hand" else Vector3(8.6,12.,9.)
			_piece(joint,_ball(size),Color("613a2b"),0,2.4)
	animate({},"smile",0.,false)

func animate(pose:Dictionary,cel:String,t:float,walking:bool) -> void:
	if ink.cel!=cel:
		ink.set_cel(cel)
		canvas.render_target_update_mode=SubViewport.UPDATE_ONCE
	var beat:=TAU*t/(.4 if walking else 3.2)
	var head:Transform3D=pose.get("head",Transform3D.IDENTITY)
	root_joint.transform=head
	root_joint.position.y+=102.
	root_joint.scale=Vector3(1.-.005*sin(beat),1.+.008*sin(beat),1.)
	for i in blades.size():
		var rot:=Basis(Vector3.BACK,angles[i]+(.105 if walking else .034)*sin(beat-.34*i))
		blades[i].transform=Transform3D(rot,rot*Vector3.UP*[31.,29.,31.][i]+Vector3.BACK*(7. if i==1 else 0.))
	for side in ["left","right"]:
		var sign_x:float=-1. if side=="left" else 1.
		var foot:String=side+"_foot"
		var step:Transform3D=pose.get(foot,Transform3D.IDENTITY)
		parts[foot].position=Vector3(31.*sign_x,10.8,0)+step.origin*.7
		parts[foot].rotation=Vector3(step.basis.get_euler().x,0.,sign_x*.68)
		var hand:String=side+"_hand"
		var gesture:Transform3D=pose.get(hand,Transform3D.IDENTITY)
		var lift:=clampf(gesture.origin.y/33.,0.,1.)
		parts[hand].position=Vector3(sign_x*(60.+3.*lift)+.6*gesture.origin.x,-24.+gesture.origin.y,9.+.37*gesture.origin.z)
		parts[hand].rotation.z=sign_x*(-.24+lift*.96)
	PawReach.follow(parts,true)
