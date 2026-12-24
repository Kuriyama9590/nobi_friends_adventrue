extends RefCounted
## 从真实温泉动作接进来。大家都下水才切近景，退出后继续原本的上岸路线。
const P=preload("res://snow_street/tale_presents.gd")
const M=preload("res://snow_street/tale_market.gd")
const R=preload("res://snow_street/eve_reading.gd")
const Mist=preload("res://snow_street/onsen_mist.gd")
const WATER:=.506

static func sitting(s)->bool:
	return s.sim.actor().zone==3 and s.sim.people.all(func(a):
		return a.busy.begins_with("泡澡") and not a.tasks.is_empty() and a.tasks[0].get("tale_pose","")=="spring")

static func _wake(s,i:int,pace:float)->void:
	var pos:Vector3=s.art.models[i].position
	s.art.wake[i]=Vector4(pos.x,pos.z,.218+pace,s.t+i*.615)
	s.art.shadows[i].hide()

# 按 Bibi 当帧耳根转动，保留耳长和头部的呼吸。耳尖只在贴近时靠上 Banban 的肩。
static func _rest_ear(bi:Node3D,target:Vector3,progress:float)->Vector3:
	var head:Node3D=bi.parts.head
	var rest:Vector3=R.TIP-R.HINGE
	var target_local:Vector3=head.to_local(target)-R.HINGE
	var q:=Quaternion(rest.normalized(),target_local.normalized())
	var bend:Quaternion=bi.ear_motion.basis.get_rotation_quaternion().slerp(q,progress)
	var r:=Basis(bend)
	bi.ear_motion=Transform3D(r,R.HINGE-r*R.HINGE)
	for mat in [bi.surface,bi.outline]:
		mat.set_shader_parameter("ear_motion",bi.ear_motion)
	return head.to_global(bi.ear_motion*R.TIP)

static func _drip(s,tip:Vector3,cat:Node3D)->void:
	if s.low or s.age>1.43:return
	var u:=smoothstep(.082,.515,s.age)
	var impact:Vector3=P._paw(cat,-1)+Vector3(.012,.059,.011)
	var p:Vector3=tip.lerp(impact,u)+Vector3(.0,.036*sin(u*PI),.0)
	var drop:Node3D=s.props.item(s.art,"drip","ear_water")
	if not drop.get_child_count():
		s.props.bead(drop,Vector3.ZERO,Vector3(.035,.044,.034),"94d8f6d8")
		s.props.bead(drop,Vector3(.011,.007,-.004),Vector3(.014,.016,.012),"f1fdff")
	var height:=1.+.59*sin(PI*u)
	var fade:=smoothstep(.45,.586,s.age)
	drop.position=p
	drop.scale=Vector3(1.,height,1.)*maxf(.002,1.-fade)
	if u<.65:return
	var skim:=smoothstep(.461,1.011,s.age)
	for j in 3:
		var splash:Node3D=s.props.item(s.art,"drip","ear_drop%d"%j)
		if not splash.get_child_count():
			s.props.bead(splash,Vector3.ZERO,Vector3(.018,.023,.018),"dbf4ffdb")
		var final:Vector3=impact+Vector3(.096+.051*j,WATER-impact.y,.122*(j-1))
		splash.global_position=impact.lerp(final,skim)+Vector3(.0,(.067+.036*j)*sin(PI*skim),.0)
		splash.visible=skim>.0 and skim<.995

static func paint(s)->void:
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	s.place(16.39,-5.52,2.01,1.273,.861)
	var fog:Node3D=s.props.item(s.art,"mist","pool_mist")
	P._put(fog,Vector3(16.87,.509,-5.561),Basis(Vector3.UP,PI*.5))
	Mist.paint(fog,s.t,s.low)
	var n:int=s.line
	var flinch:float=M._beat(s,.373,.635,.814,1.53) if n==0 else .0
	var sidle:float=M._step(s,.092,1.03) if n==2 else 1. if n>2 else .0
	var offer:float=M._step(s,.12,1.18) if n==4 else 1. if n>4 else .0
	var lean:float=M._step(s,.089,1.126) if n==5 else .0
	var ear:float=.21 if n==0 else .0 if n<4 else .34*offer+.66*lean
	var lift:float=.164*sidle-.05*flinch
	var time:float=s.t if not s.low else .0
	var wave:=sin(2.81*time+.63)
	s.line_color="shoulder"
	s.aim_at(Vector3(18.622,1.252,-5.484),Vector3(16.331,.853,-5.529),36.5)
	var bi:=M._player(s,2,-.074+.26*lean,.508-.047*sidle-.084*lean,1.86+.134*offer,
		"beam" if n==5 else "wow" if n==1 else "smile",.026+.083*lean,-.036+.104*lean,.136+.143*offer)
	bi.position.y=.256+.012*wave-.084*lean
	var cat:=M._player(s,3,.153-.032*lift-.063*offer,-.495+lift-.063*offer,1.088+.287*offer,
		"wow" if n==0 or n==5 and s.age>1.16 else "beam" if n in [2,4] else "grin",-.037-.065*flinch,.014+.096*flinch-.072*offer,-.183+.333*offer)
	cat.position.y=.375+.012*cos(time*2.887)+.057*flinch+.047*offer
	var shoulder:=cat.to_global(Vector3(-57.,48.+21.*offer+13.*flinch,29.))
	P._ik1(s,3,-1,shoulder+Vector3(.079,.002,.055)*offer)
	var hand:=P._paw(cat,-1)
	var tip:=_rest_ear(bi,hand+Vector3(.008,.062,.025),ear)
	if n==0:_drip(s,tip,cat)
	s.targets.append(tip)
	_wake(s,2,.034+.042*lean)
	_wake(s,3,.057+.198*flinch)
	for i in [0,1,4]:s.art.wake[i]=Vector4.ZERO
