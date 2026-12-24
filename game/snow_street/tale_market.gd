extends RefCounted
## 每一摊都由一件能在手里变样的食物串起来。互动前保持原样，读档或减少动态时
## 直接复现本句的状态，不依赖前一帧有没有拍到、吃掉或把食物递出去。
const P=preload("res://snow_street/tale_presents.gd")
const Props=preload("res://snow_street/tale_snacks.gd")
const Steam=preload("res://snow_street/tale_steam.gdshader")

static func _step(s,a:float,b:float)->float:
	return 1. if s.low else smoothstep(a,b,s.age)

static func _beat(s,a:float,b:float,c:float,d:float)->float:
	return _step(s,a,b)*(1.-_step(s,c,d))

static func _player(s,i:int,x:float,z:float,yaw:float,face:String,nod:=.0,tilt:=.0,turn:=.0,hold:="",rise:=.0)->Node3D:
	var hint:Vector2=s.reply_motion(i)
	var pose:Dictionary=Props.grasp(i,hold) if hold!="" else {}
	return P._actor_at(s,i,s.base.x+x,s.base.z+z,s.base.y+rise,yaw,face,pose,nod+hint.x,tilt+hint.y,turn)

# 诺比的嘴和灰白毛交界固定在头模中线。Bobo 的嘴角仍按带眼斑的侧脸投影。
static func _lips(s,m:Node3D,corner:=.0,y:=-24.)->Vector3:
	var head:Node3D=m.parts.head
	var view:=Basis.looking_at(s.center-s.eye)
	var forward:=view.transposed()*head.global_basis.z.normalized()
	var turn:=0. if m.hero=="Nobi" else forward.x*(.38-.63*(1.-smoothstep(.0,.76,forward.z)))
	var a:=(corner/94.)-turn
	return head.to_global(Vector3(94.*sin(a),y,73.*cos(a)+(4.53 if m.hero=="Bobo" else .0)))

static func _steam(s,p:Vector3,width:float,amount:=1.)->void:
	var id:="steam"
	if not s.props.cached.has(id):
		var smoke:=MeshInstance3D.new()
		smoke.mesh=QuadMesh.new()
		var mat:=ShaderMaterial.new()
		mat.shader=Steam
		smoke.material_override=mat
		smoke.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.props.add_child(smoke)
		s.props.cached[id]=smoke
	var veil:MeshInstance3D=s.props.cached[id]
	veil.position=p+Vector3.UP*.14
	veil.rotation.y=0.
	veil.scale=Vector3(width,.31,1.)
	veil.set_instance_shader_parameter("moment",.32 if s.low else s.t)
	veil.set_instance_shader_parameter("warmth",amount)
	veil.show()

static func _snap(s,m:Node3D,raised:float)->void:
	var cam:Node3D=s.props.item(s.art,"camera","fair_camera")
	var y:=41.+19.*raised
	P._ik2(s,3,m.to_global(Vector3(-31.,y,42.)),m.to_global(Vector3(31.,y,42.)))
	var b:=m.global_basis.orthonormalized()
	var pos:Vector3=(P._paw(m,-1)+P._paw(m,1))*.5+b*Vector3(0.,.036+.019*raised,.003)
	P._put(cam,pos,b*Basis(Vector3.RIGHT,-.24*raised+.18),.766)

static func _hot(s)->void:
	var n:int=s.line
	var ready:bool=s.hot!="snack"
	s.place(-16.65,-44.97,2.28,1.094,.578,-.04)
	var fan:float=0. if s.low else sin(minf(1.,s.age/1.5)*TAU*2.)*exp(-s.age*.55)
	if n<2:
		var take:float=_step(s,.18,.83) if n==1 else 0.
		var bite:float=_step(s,.84,1.08) if n==1 else 0.
		var m:=_player(s,0,-.407,.082,.887,"grin" if n==0 else "laugh" if bite<.7 else "wow",.078-.125*bite,.033*take,-.049)
		_player(s,1,.45,.028,-.853,"smile" if not n else "wow",.062*take,-.024,.02)
		var tray:Node3D=s.props.item(s.art,"octopus","fair_tray")
		var center:Vector3=s.base+Vector3(.066,.248,.239)
		P._put(tray,center,Basis(Vector3.RIGHT,.162),1.0)
		var ball:Node3D=tray.get_node("Ball3")
		ball.visible=bite<.51
		var start:Vector3=tray.to_global(Vector3(-.11,.072,.055))
		var end:Vector3=_lips(s,m)+Vector3(.016,-.009,.036)
		var p:Vector3=start.lerp(end,take)+Vector3.UP*(sin(take*PI)*.041)
		ball.position=tray.to_local(p)-Vector3(-.11,.072,.055)
		P._ik1(s,1,1,center+Vector3(.19,-.023,-.046))
		P._ik1(s,0,1,p+Vector3(-.055,-.115,.004)-Vector3(0.,.059,.0)*bite)
		var skewer:Node3D=s.props.item(s.art,"pick","fair_pick")
		if not skewer.get_child_count():
			s.props.block(skewer,Vector3.ZERO,Vector3(.011,.162,.011),"bf814b")
		var from:Vector3=P._paw(m,1)
		var axis:Vector3=p-from
		var span:float=axis.length()
		P._put(skewer,from+axis*.5,Basis(Quaternion(Vector3.UP,axis.normalized())))
		skewer.scale.y=span/.162
		skewer.visible=ready and n==1 and bite<.5
		_steam(s,center+Vector3(.057,.127,0.),.256)
		if not ready:ball.position=Vector3.ZERO
		s.targets.append(center)
		return
	s.line_color="hot"
	s.place(-16.22,-44.79,2.34,.946,.584,-.105)
	var nb:=_player(s,0,-.465,.024,.356,"wow" if n<4 else "shy",-.065-.036*fan,.024)
	var bi:=_player(s,2,.497,-.069,-.75,"beam" if n==2 else "wink",.028,-.022,.0)
	for h in [-1,1]:
		P._ik1(s,0,h,nb.to_global(Vector3(h*(39.+13.*fan),45.+14.*h*fan,47.)))
	P._ik1(s,2,1,bi.to_global(Vector3(31.-9.*fan,46.+14.*fan,47.)))
	if n==4:
		s.actor(4,.127,.4,-.21,"","beam",1)
		s.center+=Vector3(0.,-.046,0.)

static func _sweet(s)->void:
	var n:int=s.line
	var gone:bool=n>=3
	s.place(-9.2,-44.93,2.31,1.08,.591,-.068)
	var roll:float=0. if s.low else _beat(s,.03,.38,.56,.89) if n==0 and s.hot=="" else 0.
	var lift:float=_beat(s,.1,.73,1.26,1.83) if n==2 else 0.
	var give:float=(_step(s,.07,.67) if n==3 else 1.) if gone and s.hot!="paper" else 0.
	var m:=_player(s,0,.39 if gone else .333,.0 if gone else .074,-.78 if gone else -1.073,"shy" if gone else "wink" if lift>.58 else "smile",.074+.036*roll,.049*roll)
	if n<=2:
		if n==0 and s.hot=="snack":
			s.line_color="sweetpick"
			_player(s,4,-.193,.258,.55,"beam",-.032,.03)
		elif n==1:
			s.line_color="sweetcamera"
			var photo:=_player(s,3,-.399,-.015,.461,"smile",-.12,.049,.082)
			_snap(s,photo,_step(s,.51,1.32))
		else:
			s.line_color="sweetmitten"
			_player(s,1,-.416,.059,1.102,"beam" if n==2 else "smile",.072,-.021)
	else:
		s.line_color="empty"
		_player(s,3,-.361,.033,.918,"wow" if n==4 else "smile" if s.hot=="paper" else "huffy",.059,-.021)
	var bag:Node3D=s.props.item(s.art,"sweet","fair_yam")
	bag.get_node("Full").visible=not gone
	bag.get_node("Empty").visible=gone
	var pos:Vector3=s.base+Vector3(.092,.254,.235)
	var b:=Basis(Vector3.BACK,.022)
	if gone:
		pos+=Vector3(-.263*give,-.038*give,-.006*give)
		b=Basis(Vector3.UP,.306)*Basis(Vector3.RIGHT,.138+.361*give)*Basis(Vector3.BACK,.127-.34*give)
		P._ik1(s,0,-1,pos+Vector3(.106+.231*give,-.008,.009))
		P._ik1(s,3,1,pos+Vector3(-.075-.107*(1.-give),-.025,-.021))
		if give>.65:P._ik1(s,3,-1,pos+Vector3(.004,-.051,-.079))
	else:
		var base:Vector3=m.to_global(Vector3(-18.,46.,64.))
		base+=Vector3(.164*roll,-.027*roll,.118*roll)
		b=Basis(Vector3.UP,-.75)*Basis(Vector3.RIGHT,.42)*Basis(Vector3.BACK,-.249+.48*roll)
		pos=base.lerp(_lips(s,m)+Vector3(-.017,-.019,.063)-b*Vector3(.0,.19,.012),lift)
		var left:=pos+b*Vector3(-.116,-.011,-.052)
		var right:=pos+b*Vector3(.116,-.011,-.052)
		var free:=_beat(s,.02,.175,.58,.875) if n==0 and s.hot=="" else 0.
		left=left.lerp(m.to_global(Vector3(-59.,57.,15.)),free)
		P._ik2(s,0,left,right)
		if s.line_color=="sweetmitten":
			var offer:=_step(s,.735,1.3) if n==0 else 1.-lift
			var bo:Node3D=s.art.models[1]
			var goal:Vector3=bo.to_global(Vector3(-52.,41.,24.)).lerp(pos+Vector3(-.106,-.095,-.034),offer)
			P._ik1(s,1,1,goal)
			var mitten:Node3D=s.props.item(s.art,"sleeve","fair_sleeve"+str(s.sim.people[1].look))
			if not mitten.get_child_count():
				for i in 14:
					var color: String=("263e63" if i<10 else "e1a13c" if i==10 else "f9e2b8") if s.sim.people[1].look==11 else ("7d96b6" if i<11 else "b3ccdf")
					s.props.bead(mitten,Vector3(-.11+i*.011,.0,.0),Vector3(.027,.098,.128),color)
			P._put(mitten,P._paw(bo,1)+Vector3(.066,-.003,.003),Basis(Vector3.UP,-.38)*Basis(Vector3.BACK,.11))
		_steam(s,pos+b*Vector3(0.,.185,0.),.169,1.-lift)
	P._put(bag,pos,b)
	s.targets.append(pos)

static func _fish(s)->void:
	var n:int=s.line
	s.place(-6.55,-44.95,2.242,.953,.58,.055)
	var pinch:bool=n==2 and s.hot=="snack"
	var split:float=0. if n<2 or pinch else _step(s,.12,.81) if n==2 else 1.
	if n==4:split-=.96*_beat(s,.09,.61,1.79,2.58)
	var sniff:float=_beat(s,.12,.84,1.66,2.45) if n==4 else 0.
	var m:=_player(s,0,-.414,.064,.924,"wink" if n==3 else "grin",.053+.055*sniff,.026,-.079)
	var close:Vector3=s.base+Vector3(-.013,.297,.259)
	if n<5:
		var nibble:float=_step(s,.3,1.24) if n==3 else 0.
		_player(s,3,.322+.049*split,.137-.039*split,-.953,"wow" if n==2 else "beam" if n==1 else "smile",.04-.106*nibble,-.038,.026)
	else:
		s.line_color="caught"
		_player(s,1,.526,.041,-.93,"wink" if n==5 else "beam",.031,-.021,.0)
	var fish:Node3D=s.props.item(s.art,"fish","fair_taiyaki")
	var tail:Node3D=fish.get_node("Tail")
	var head:Node3D=fish.get_node("Head")
	var apart:=.095*split
	var wrinkle:float=.016*sin(PI*split)
	var tail_p:=close+Vector3(-apart,apart*.54+wrinkle,.046*split)
	tail.rotation=Vector3(-.084,-.49*split,.23*split)
	tail.global_position=tail_p
	head.rotation=Vector3(.04,.48*split,-.22*split)
	head.global_position=close+Vector3(apart,-.044*split-wrinkle,-.009*split)
	head.visible=n<5
	P._ik1(s,0,-1,tail.to_global(Vector3(-.147+.029*split,-.04,-.031)))
	if n<5:P._ik1(s,3,1,head.to_global(Vector3(.153-.023*split,-.056,-.037)))
	_steam(s,tail_p+Vector3(-.029,.049,.017),.154,.46*split)
	s.targets.append(tail_p)

static func sugar(s,m:Node3D,at:Vector3)->void:
	var spot:Node3D=s.props.item(s.art,"syrup","fair_sugar")
	if not spot.get_child_count():
		s.props.bead(spot,Vector3.ZERO,Vector3(.046,.028,.009),"d74832",-.31)
		s.props.bead(spot,Vector3(.021,.015,.0),Vector3(.014,.013,.009),"f58253")
		s.props.bead(spot,Vector3(.006,.003,.004),Vector3(.009,.005,.003),"ffe6aa")
	P._put(spot,at,m.parts.head.global_basis)

static func _candy(s)->void:
	var n:int=s.line
	var paid:bool=s.hot!="snack"
	var t:float=_beat(s,.06,.59,.78,1.4) if paid and n==0 else 0.
	var bitten:bool=paid and (s.low or n>0 or s.age>=.602)
	var caught:bool=paid and n==0 and bitten
	var focus:bool=n<=1
	var who:int=3 if focus else 2 if n==2 else 1
	s.place(31.9,-44.98,2.33,.98,.583,-.084)
	# Bobo 只指自己的脸。Nobi 看反了，连擦两下，歪头看看干净的爪子。
	var hint:float=_beat(s,.35,.83,1.52,2.41) if n==3 else _beat(s,.08,.52,1.27,2.04) if n==5 else 0.
	var swipe:float=_beat(s,.06,.48,1.15,1.54) if n==4 else 0.
	var check:float=_beat(s,1.06,1.56,2.26,3.08) if n==4 else 0.
	var rub:float=sin((s.age-.34)*TAU*2.12)*_beat(s,.26,.47,1.,1.26) if n==4 else 0.
	var sheepish:float=_step(s,.56,1.19) if n==5 else 0.
	if n==3:
		s.center.y-=.044
		s.eye.z+=.45
		_player(s,4,-.88,.345,.31,"beam",-.038,.062)
	s.line_color="candy"+str(who)+("_lamp" if n==3 else "")
	var drop:float=_step(s,.655,1.19) if paid and n==0 else 1. if paid else 0.
	var face:="shy" if n==1 or sheepish>.48 else "laugh" if t>.2 else "wow" if caught or check>.61 else "grin" if n<3 else "beam" if swipe>.49 else "smile"
	var m:=_player(s,0,.447+.019*swipe,.042,-.753 if n<3 else -.615+.32*swipe+.187*check,
		face,.096*t+.011+.165*swipe+.122*check,-.043*t-.074*swipe+.059*check-.057*sheepish,.031-.084*drop+.105*check)
	var other:=_player(s,who,-.56 if who==2 else -.436 if who!=1 else -.521,-.008,.824 if focus else .785-.24*hint,
		"wow" if caught else "wink" if who==2 else "smile" if who==1 and n==3 else "beam",-.031+.179*hint,.024+.049*hint,-.065)
	if focus:_snap(s,other,1.-drop)
	if who==2:P._ik1(s,2,1,other.to_global(Vector3(39.,65.,59.)))
	var stick:Node3D=s.props.item(s.art,"candy","fair_toffee")
	stick.get_node("Whole").visible=not bitten
	stick.get_node("Bitten").visible=bitten
	# 木签跟爪子走。把糖举到嘴前时，整个咬口转向门牙，退开再让镜头看到。
	var h:=-1
	var start:=Vector3(-45.,52.-11.*drop,40.) if n<3 else Vector3(-58.,39.,15.)
	var forward:=Vector3(-.108,.119-.055*drop,.148) if n<3 else Vector3(-.137,.11,.032)
	P._ik1(s,0,h,m.to_global(start.lerp(Vector3(19.,60.,48.),t)))
	var hand:Vector3=P._paw(m,h)
	var mouth:Vector3=_lips(s,m)
	var goal:=mouth+Vector3(-.057,-.039,.059)
	var axis:Vector3=(m.global_basis.orthonormalized()*forward).lerp(goal-hand,t).normalized()
	var fruit:=hand+axis*(.214-.023*t)
	var lean:=Basis(Quaternion(Vector3.UP,axis))
	var bite_dir:=lean.transposed()*(mouth-fruit)
	var bite_yaw:=atan2(bite_dir.x,bite_dir.z)-atan2(.76,.64)
	var b:=lean*Basis(Vector3.UP,lerp_angle(-.381,bite_yaw,t))
	P._put(stick,fruit-axis*.192,b)
	s.targets.append(fruit)
	if bitten and (s.low or n>0 or s.age>.84):
		sugar(s,m,m.parts.head.to_global(Vector3(-21.,-24.,73.65)))
	if who==1:
		# 豆豆手从毛衣边滑到面颊，沿下巴外绕过，不从脸上穿出来。
		_touch_cheek(other,_lips(s,other,26.,-27.),hint)
		_touch_cheek(m,_lips(s,m,28.+rub*7.,-27.-rub*2.),swipe,check)

static func _touch_cheek(m:Node3D,tip:Vector3,lift:float,check:=0.)->void:
	var paw:Node3D=m.parts.right_hand
	var head:Node3D=m.parts.head
	var axis:=head.global_basis.z.normalized()
	var out:=head.global_basis.x.normalized()
	var up:=head.global_basis.y.normalized()
	var near:=tip+axis*.041-up*.021+out*.012
	var across:Vector3=m.to_global(Vector3(42.,44.,42.))
	var side:=m.to_global(Vector3(60.,39.,16.))
	var rest:Vector3=side.lerp(across,check)
	var middle:Vector3=m.to_global(Vector3(42.,48.,64.))
	paw.global_position=rest.bezier_interpolate(across,middle,near,lift)
	paw.rotation.z+=lift*.56+check*.33

static func paint(s)->void:
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	match s.current:
		"night":
			s.place(-39.4,-40.75,5.68,1.72,.82,.28,true)
			s.circle(PI)
		"octopus":_hot(s)
		"sweet":_sweet(s)
		"fish":_fish(s)
		"candy":_candy(s)
