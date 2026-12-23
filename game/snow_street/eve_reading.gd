extends Node3D
## 沙发双人组。+Z 为正面，pos 和 book 为相对舞台中心的米，pose 使用角色原单位。
const Cast=preload("res://nobi_study/friend_models.gd")
const S:=Cast.HOME_UNIT
const Y:=S*Cast.RATIO[4]
const HINGE=preload("res://nobi_study/shapes.gd").EAR_HINGE
const TIP:=Vector3(60.85,-8.94633,80.3) # bibi_turn.res 中 UV.y=1 的最低点
const Reach=preload("res://nobi_study/paw_reach.gd")
var book:Node3D
var page:MeshInstance3D
var points:={}
var old_press:=[]
var old_ear:=Transform3D.IDENTITY
var old_blades:=[]

static func _pulse(u:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,u)*(1.-smoothstep(c,d,u))

static func _paws(pose:Dictionary,q:float,target:Vector3)->void:
	# 反解 yesbi.gd 的局部手势，最终仍由 PawReach 限制在果身轮廓内。
	var lift:=clampf((target.y+24.)/33.,0.,1.)
	var delta:=Vector3((target.x-q*(60.+3.*lift))/.6,target.y+24.,(target.z-9.)/.37)
	pose["left_hand" if q<0 else "right_hand"]=Transform3D(Basis.IDENTITY,delta)

static func sample(phase:String,u:float)->Array:
	u=clampf(u,0.,1.)
	var read:=phase=="read"
	var lift:=phase=="lift"
	var hold:=phase=="hold"
	var cover:=phase=="cover"
	var turn:=phase=="turn"
	var peek:=phase=="peek"
	var settle:=phase=="settle"
	var follow:=smoothstep(.41,.87,u) if read else 1.
	var look:=_pulse(u,0.,.22,.4,.83) if lift else 0.
	var under:=smoothstep(.14,.8,u) if lift else 1. if hold else 1.-smoothstep(.04,.66,u) if cover else 0.
	var support:=smoothstep(.35,.93,u) if lift else 1. if hold else 1.-smoothstep(.0,.48,u) if cover else 0.
	var tucked:=smoothstep(.13,.91,u) if cover else 1.-smoothstep(.36,.93,u) if turn else 1.-smoothstep(.09,.47,u) if peek else 0.
	var finish:=smoothstep(.36,.93,u) if turn else smoothstep(.09,.47,u) if peek else 1. if settle else 0.
	var relax:=smoothstep(.0,1.,u) if settle else 0.
	var shh:=_pulse(u,.23,.44,.68,.90) if peek else 0.
	var reach:=_pulse(u,.05,.29,.41,.72) if turn else 0.
	var breath:=sin(TAU*u) if hold else 0.
	var lean:=(smoothstep(.17,.62,u)+.33*smoothstep(.65,.88,u)) if read else 1.33*(1.-under-tucked-finish)
	var bob:=.0025*breath
	var origin:=Vector3(-.246,0,-.123)
	var bp:={"head":Transform3D(Basis.from_euler(Vector3(.15+.04*lean-.01*under+.04*tucked-.032*relax,
		.13+.087*tucked+.1*finish,-.11-.082*lean-.001*under-.15*tucked+.071*finish)),Vector3.UP*(bob/S))}
	# 原铰点刚体旋转。只给耳尖少量摆角，耳朵和头的基础比例不变。
	var angle:=-.075*lean-.106*tucked+.04*finish
	var r:=Basis(Vector3.RIGHT,angle)*Basis(Vector3.BACK,.11*tucked)
	var ear:=Transform3D(r,HINGE-r*HINGE)
	var bank:=.023*lean+.04*reach
	var hands:=Vector3.ZERO
	for q in [-1.,1.]:
		var side:="left" if q<0 else "right"
		var delta:=Vector3(-q*42.+7.+21.*reach+12.*lean,-10.+q*bank*23.-2.*relax-2.95*lean-6.*reach,44.)
		bp[side+"_hand"]=Transform3D(Basis.IDENTITY,delta)
		hands+=Reach.fit(Vector3(q*66,3,10)+delta,false)*S*.5
		bp[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.54),Vector3(q*3,4,25))
	var spine:=origin+hands+Vector3(.014+.038*reach+.032*lean,.297+.021*lean+.006*reach-.014*relax,.073+.016*lean+.023*reach)
	var book_frame:=Transform3D(Basis.from_euler(Vector3(-.56-.105*lean+.18*relax+.14*reach,.08,bank)),spine)
	var bcel:="smile"
	if read and u>.32:bcel="puzzled"
	if (lift and u<.35):bcel="puzzled"
	if (lift and u>.67 and u<.81) or (hold and u>.64 and u<.69):bcel="blink"
	if (cover and u>.61) or ((peek or turn) and u<.78):bcel="beam"
	var ycel:="wow" if look>.27 or (cover and u>.3 and u<.65) else "puzzled" if shh>.2 else "smile"
	if (read and u>.51 and u<.56) or (cover and u>.65) or ((peek or turn) and u<.12):ycel="blink"
	var yp:={}
	var offset:=Vector3(.64,0,.291).lerp(Vector3(.497,0,.245),under)
	offset+=Vector3(-.07,0,-.081)*tucked+Vector3(-.006,0,.145)*reach+Vector3(.061,0,.028)*shh
	offset+=Vector3(-.013,0,.037)*finish
	var yaw:=-.43-.74*under+.14*tucked-.19*reach+.23*shh
	var pitch:=-.04-.38*under-.18*look+.166*tucked+.094*finish
	var tilt:=-.18*follow*(1.-under-tucked-finish)-.27*tucked-.1*shh
	yp.head=Transform3D(Basis.from_euler(Vector3(pitch,0,tilt)),Vector3.UP*(bob/Y-10.*tucked+4.*shh))
	for q in [-1.,1.]:
		var paw:=Vector3(q*61.,-17.,21.).lerp(Vector3(-19. if q<0 else 5.,15. if q<0 else 16.,56.),support)
		if q<0:
			paw=paw.lerp(Vector3(-63.,11.,26.),reach).lerp(Vector3(-4.,-24.,55.),shh)
		_paws(yp,q,paw)
		yp["left_foot" if q<0 else "right_foot"]=Transform3D(Basis(Vector3.RIGHT,-.39),Vector3(0,3.,24.+19.*tucked))
	var page_angle:=PI*smoothstep(.30,.68,u) if turn else 0.
	var sway:=.14*sin(u*TAU*2.)*_pulse(u,.06,.2,.68,.96) if turn or peek else .044*breath
	return [{"pos":origin,"yaw":0.,"pose":bp,"cel":bcel,"ear_motion":ear,"book":book_frame,"page":page_angle},
		{"pos":origin+offset,"yaw":yaw,"pose":yp,"cel":ycel,"sway":sway,"bend":.37*(1.-under)+.69*tucked}]

func anchors()->Dictionary:
	return points.duplicate()

func paint(models:Array,center:Vector3,phase:String,u:float,clock:float)->void:
	if not book:_make_book()
	var b=models[2]
	var y=models[4]
	if old_press.is_empty():
		for mat in [b.surface,b.outline]:old_press.append(mat.get_shader_parameter("ear_touch"))
		old_ear=b.ear_motion
		for blade in y.blades:old_blades.append(blade.transform)
	var data:=sample(phase,u)
	for i in 2:
		var m=models[2+i*2]
		var f:Dictionary=data[i]
		m.global_position=center+f.pos
		m.global_rotation=Vector3(0,f.yaw,0)
		m.animate(f.pose,f.cel,clock,false)
	b.ear_motion=data[0].ear_motion
	for mat in [b.surface,b.outline]:
		mat.set_shader_parameter("ear_touch",0.)
		mat.set_shader_parameter("ear_motion",b.ear_motion)
	for i in 3:
		var blade:Node3D=y.blades[i]
		blade.transform=Transform3D(Basis(Vector3.BACK,data[1].sway*(.65+i*.27)-data[1].bend*(1.-.35*i)),Vector3.ZERO)*blade.transform
	book.show()
	book.global_transform=Transform3D(Basis.IDENTITY,center)*data[0].book
	page.visible=phase=="turn" and data[0].page>.001 and data[0].page<PI-.001
	if page.visible:_curl(data[0].page/PI)
	points={"ear":b.parts.head.to_global(b.ear_motion*TIP),"leaf":y.blades[1].to_global(Vector3.UP*27.)}

func release(models:Array)->void:
	if old_press.is_empty():return
	var b=models[2]
	b.ear_motion=old_ear
	for i in 2:
		var mat:ShaderMaterial=[b.surface,b.outline][i]
		mat.set_shader_parameter("ear_touch",old_press[i])
		mat.set_shader_parameter("ear_motion",old_ear)
	for i in 3:models[4].blades[i].transform=old_blades[i]
	old_press.clear()
	old_blades.clear()
	points.clear()
	book.hide()

func _shape(parent:Node3D,pos:Vector3,size:Vector3,color:String,round_shape:=false)->MeshInstance3D:
	var obj:=MeshInstance3D.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(color)
	obj.mesh=SphereMesh.new() if round_shape else BoxMesh.new()
	obj.material_override=mat
	parent.add_child(obj)
	obj.position=pos
	obj.scale=size
	if round_shape:obj.scale.y*=.5
	return obj

func _make_book()->void:
	book=Node3D.new()
	add_child(book)
	for q in [-1.,1.]:
		var half:=Node3D.new()
		book.add_child(half)
		half.rotation.z=.11*q
		_shape(half,Vector3(.105*q,0,0),Vector3(.212,.022,.246),"693330")
		_shape(half,Vector3(.105*q,-.008,0),Vector3(.202,.011,.236),"ab4641")
		_shape(half,Vector3(.105*q,.022,0),Vector3(.202,.026,.233),"efc88c")
		_shape(half,Vector3(.105*q,.036,0),Vector3(.201,.008,.231),"fff2ca")
		_shape(half,Vector3(.099*q,.041,-.032),Vector3(.115,.003,.078),"93b4bb")
		for j in 3:
			_shape(half,Vector3(.106*q,.041,.049+.018*j),Vector3(.133-j*.016,.003,.005),"a25b43")
		for j in [-1.,1.]:
			_shape(half,Vector3(.105*q,-.015,.097*j),Vector3(.17,.003,.004),"efb757")
			_shape(half,Vector3(.105*q+.029*j,-.017,-.031),Vector3(.04,.006,.04),"f2b569",true)
		_shape(half,Vector3(.105*q,-.018,0),Vector3(.09,.008,.083),"f2b569",true)
		for j in [-1.,1.]:
			_shape(half,Vector3(.105*q+.018*j,-.022,-.006),Vector3(.008,.003,.009),"683736",true)
		_shape(half,Vector3(.105*q,-.023,.012),Vector3(.014,.004,.01),"683736",true)
	_shape(book,Vector3.ZERO,Vector3(.024,.032,.251),"763638")
	_shape(book,Vector3(-.019,.022,.103),Vector3(.021,.006,.105),"b9363d")
	page=MeshInstance3D.new()
	page.mesh=ImmediateMesh.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	page.material_override=mat
	book.add_child(page)

# Yesbi 先挑起外侧书角，近脸的一边沿着书槽缓慢翻过，避免整张硬纸板穿过鼻尖。
func _curl(t:float)->void:
	var mesh:=page.mesh as ImmediateMesh
	mesh.clear_surfaces()
	for i in 12:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in 13:
			var f:=j/12.
			var z:=.228*f-.114
			for k in 2:
				var span:=(i+k)/12.
				var delay:=(1.-f)*.25+(1.-span)*.18
				var angle:=PI*smoothstep(delay,delay+.57,t)
				var x:=.198*span*cos(angle)
				var rise:=sin(angle)*span*(.012+.124*pow(f,4.))
				var y:=.044+.11*absf(x)+rise
				var tint:=Color("bb7848") if span==1. else Color("fff1c8").darkened(.13*sin(angle))
				mesh.surface_set_color(tint)
				mesh.surface_add_vertex(Vector3(x,y,z))
		mesh.surface_end()
