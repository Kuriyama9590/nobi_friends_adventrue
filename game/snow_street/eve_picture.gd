extends Node3D
## 合影毯。所有坐标相对客厅地面，+Z 朝向观众。相册由外层在 snap 后半拍抓取。
const Cast=preload("res://nobi_study/friend_models.gd")
const STAR:=Vector3(-.12,.039,.56)
const STAND:=Vector3(-2.005,.325,1.127)
const PANE:=Vector3(2.03,.74,-.37)
const STEPS:=["invite","frame","turn","pick","rush","snap","after","cover"]
var ending:="sit"
var points:={}
var before:=[]
var device:=Node3D.new()
var tripod:=Node3D.new()
var pane:=Node3D.new()
var mirror:=SubViewport.new()
var copies:=[]
var timer_key:MeshInstance3D
var lamp:MeshInstance3D
var indicator:MeshInstance3D
var shadows:Array[MeshInstance3D]=[]
var _yhand_local:=PackedVector3Array()

func anchors()->Dictionary:
	return points.duplicate()

func _piece(p:Node3D,pos:Vector3,size:Vector3,dye:String,style:="box")->MeshInstance3D:
	var item:=MeshInstance3D.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(dye)
	if mat.albedo_color.a<1.:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	item.material_override=mat
	match style:
		"ball":
			var ball:=SphereMesh.new()
			ball.radial_segments=24
			ball.rings=12
			ball.height=1.
			item.mesh=ball
		"disc":
			var disc:=CylinderMesh.new()
			disc.radial_segments=48
			disc.height=1.
			item.mesh=disc
		_:item.mesh=BoxMesh.new()
	p.add_child(item)
	item.position=pos
	item.scale=size
	return item

func _ready()->void:
	# 薄毯覆盖原有地毯。后排坐上绗缝长垫，矮个子在前排也能露脸。
	for row in [[.017,3.42,1.91,"84353a"],[.022,3.36,1.85,"eab575"],[.027,3.29,1.78,"b94440"]]:
		_piece(self,Vector3(0,row[0],.42),Vector3(row[1],.008,row[2]),row[3],"disc")
	for j in 48:
		var t:=j*TAU/48.
		_piece(self,Vector3(1.59*cos(t),.033,.42+.835*sin(t)),Vector3(.033,.006,.032),"f8ce8c","disc")
	var patch:=_piece(self,STAR,Vector3.ONE,"ffcf65")
	var star:=ImmediateMesh.new()
	star.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 10:
		star.surface_add_vertex(Vector3.ZERO)
		for k in [1,0]:
			var a:float=(j+k)*TAU/10.
			star.surface_add_vertex(Vector3(sin(a),0,-cos(a))*(.134 if (j+k)%2 else .284))
	star.surface_end()
	patch.mesh=star
	patch.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
	for r in [[.11,.19,"7e4133"],[.243,.09,"b46545"],[.31,.046,"f7c581"]]:
		_piece(self,Vector3(0,r[0],-.36),Vector3(2.78,r[1],.69),r[2])
	_piece(self,Vector3(0,.338,-.46),Vector3(.96,.219,.69),"f7c581","ball")
	for j in 14:
		_piece(self,Vector3(-1.30+j*.20,.119,-.009),Vector3(.05,.05,.029),"ebac5f","ball")
	for i in 5:
		var k:float=Cast.RATIO[i]
		shadows.append(_piece(self,Vector3.ZERO,Vector3(.68*k,.005,.31*k),"5d273c5c","disc"))
	_build_camera()
	_build_window()

func _build_camera()->void:
	add_child(device)
	add_child(tripod)
	tripod.position=Vector3(STAND.x,0,STAND.z)
	for j in 3:
		var a:=TAU*j/3.
		var leg:=_piece(tripod,Vector3(.094*cos(a),.142,.094*sin(a)),Vector3(.019,.34,.019),"64473b","disc")
		leg.rotation=Vector3(0,-a,.61)
		_piece(tripod,Vector3(.189*cos(a),.016,.189*sin(a)),Vector3(.042,.034,.042),"352839","ball")
	_piece(tripod,Vector3(0,.28,0),Vector3(.115,.058,.115),"bf7b47","disc")
	_piece(device,Vector3.ZERO,Vector3(.311,.163,.121),"392d39")
	_piece(device,Vector3(0,.003,0),Vector3(.313,.139,.123),"bb5142")
	_piece(device,Vector3(0,.069,0),Vector3(.314,.029,.124),"ffdb9e")
	_piece(device,Vector3(-.047,.092,0),Vector3(.095,.03,.081),"65444a")
	_piece(device,Vector3(.106,.091,0),Vector3(.052,.027,.05),"da4337","disc")
	for row in [[.077,.144,"482a36"],[.09,.117,"e6a357"],[.102,.096,"241e33"],[.109,.064,"43637c"]]:
		_piece(device,Vector3(-.012,0,row[0]),Vector3(row[1],.022,row[1]),row[2],"disc").rotation.x=PI*.5
	_piece(device,Vector3(.002,.016,.122),Vector3(.026,.021,.006),"fffbe2","ball")
	_piece(device,Vector3(0,0,-.067),Vector3(.151,.094,.015),"362b34")
	_piece(device,Vector3(0,0,-.076),Vector3(.133,.077,.006),"689098")
	for j in 3:
		_piece(device,Vector3((j-1)*.039,-.004,-.081),Vector3(.04,.042,.005),"ffe9ca","ball")
	timer_key=_piece(device,Vector3(.104,-.045,.074),Vector3(.051,.051,.031),"fbb253","ball")
	lamp=_piece(device,Vector3(.106,.042,.067),Vector3(.031,.031,.018),"ff4a38","ball")
	indicator=_piece(device,Vector3(-.113,.035,-.068),Vector3(.028,.028,.018),"ff5940","ball")

func _build_window()->void:
	add_child(pane)
	pane.position=PANE
	_piece(pane,Vector3.ZERO,Vector3(1.037,1.22,.049),"75483a")
	_piece(pane,Vector3(0,0,.029),Vector3(.973,1.153,.022),"f4c183")
	_piece(pane,Vector3(0,0,.045),Vector3(.917,1.09,.018),"345171")
	_piece(pane,Vector3(0,-.577,.068),Vector3(1.138,.071,.178),"e09a5d")
	for j in 14:
		var s:=.013+.014*(j%3)
		_piece(pane,Vector3(.402*sin(9.*j),.457*cos(5.*j),.067),Vector3(s,s,.008),"add9ed","ball")
	for q in [-1.,1.]:
		_piece(pane,Vector3(.34*q,.33*q,.099),Vector3(.022,.237,.006),"b5e9fa91").rotation.z=-.41
	mirror.msaa_2d=Viewport.MSAA_DISABLED
	mirror.size=Vector2i(384,448)
	mirror.own_world_3d=true
	mirror.transparent_bg=true
	mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(mirror)
	var lens:=Camera3D.new()
	mirror.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.size=1.15
	lens.position=Vector3(0,.442,2.)
	var glass:=Sprite3D.new()
	pane.add_child(glass)
	glass.texture=mirror.get_texture()
	glass.modulate=Color("c8e4f6d9")
	glass.pixel_size=.00235
	glass.flip_h=true
	glass.render_priority=8
	glass.position.z=.081

func _reflect(cat:Node3D)->void:
	# 单独视口只借当前服装、表情、摄影机的网格和材质，倒影不创建第二个角色。
	if copies.is_empty():
		for source in [cat,device]:
			for src in source.find_children("*","MeshInstance3D",true,false):
				var dst:=MeshInstance3D.new()
				dst.mesh=src.mesh
				dst.material_override=src.material_override
				mirror.add_child(dst)
				copies.append([src,dst])
	var inv:=Transform3D(cat.global_basis.orthonormalized(),cat.global_position).inverse()
	for entry in copies:
		var src=entry[0]
		var dst:MeshInstance3D=entry[1]
		dst.visible=is_instance_valid(src) and src.is_visible_in_tree()
		if dst.visible:dst.transform=inv*src.global_transform

func _keep(models:Array)->void:
	for m in models:
		var nodes:=[m]
		nodes.append_array(m.parts.values())
		if m.hero=="Yesbi":
			nodes.append(m.root_joint)
			nodes.append_array(m.blades)
		elif m.hero=="Banban":nodes.append(m.cat_tail)
		var state:={"visible":m.visible,"cel":m.ink.cel,"pose":{},"ear":m.ear_motion,"params":[]}
		for node in nodes:state.pose[node]=node.transform
		if m.hero!="Yesbi":
			for mat in [m.surface,m.outline]:
				for key in ["breath","flick","ear_motion"]:
					state.params.append([mat,key,mat.get_shader_parameter(key)])
		before.append(state)

func release(models:Array)->void:
	for i in before.size():
		var m=models[i]
		var old:Dictionary=before[i]
		m.visible=old.visible
		m.ear_motion=old.ear
		for node in old.pose:node.transform=old.pose[node]
		for row in old.params:row[0].set_shader_parameter(row[1],row[2])
		if m.ink.cel!=old.cel:
			m.ink.set_cel(old.cel)
			m.canvas.render_target_update_mode=SubViewport.UPDATE_ONCE
	for entry in copies:entry[1].queue_free()
	copies.clear()
	before.clear()
	points.clear()
	mirror.render_target_update_mode=SubViewport.UPDATE_DISABLED
	hide()

func _place(m:Node3D,i:int,pos:Vector3,yaw:float,pose:Dictionary,cel:String,t:float,walk:=false)->void:
	m.show()
	m.global_position=global_position+pos
	m.global_rotation=Vector3(0,yaw,0)
	m.animate(pose,cel,t,walk)
	shadows[i].position=Vector3(pos.x,.445 if i==0 else .331 if i<3 else .048,pos.z)

static func _bump(u:float,at:float,width:float)->float:
	return 1.-smoothstep(0.,width,absf(u-at))

func paint(models:Array,center:Vector3,phase:String,u:float,clock:float)->void:
	if before.is_empty():_keep(models)
	show()
	global_position=center
	u=clampf(u,0.,1.)
	var step:=STEPS.find(phase)
	var frame:=smoothstep(.05,.44,u) if step==1 else 1.-smoothstep(.08,.5,u) if step==2 else 0.
	var set_up:=smoothstep(.19,.78,u) if step==2 else float(step>2)
	var run:=smoothstep(.07,.79,u) if step==4 else float(step>4)
	var opening:=smoothstep(.02,.51,u) if step==4 else float(step>4)
	var land:=smoothstep(.56,.91,u) if step==4 else float(step>4)
	var slide:=_bump(u,.773,.186) if step==4 else 0.
	var laugh:=smoothstep(.04,.42,u) if step==5 else 1.-smoothstep(.14,.87,u) if step==6 else 0.
	var catch:=ending=="catch"
	var middle:=ending=="center"
	var sit:=not (catch or middle)
	var beat:=clock
	if step==5:beat=2.1+minf(u,.49)*1.55
	if step==6:beat=2.1+.49*1.55+u*2.5
	# 三只坐成弧形。快门前 Nobi 先笑，另外两只跟着朝下看。
	for i in 3:
		var q:float=[0.,-1.,1.][i]
		var glance:=frame if i==2 else 0.
		var response:=laugh if i==0 else smoothstep(.23,.9,laugh)
		var sway:=sin(2.*beat+i)*(.012 if phase=="cover" else .023)
		var x:=q*(.94+(.069 if middle else .025)*opening-.012*land)
		var h:=.326+.117*float(i==0)
		var yaw:=-q*(.1+.12*land)-.11*(1.-opening)+.63*glance
		var head:=Vector3(-.094-.11*glance+(.22 if catch else .116)*land+.003*response,-.12*q*land+.11*glance,.063*q+.079*response*(1. if i==0 else q)+sway)
		var pose:={"head":Transform3D(Basis.from_euler(head),Vector3.UP*(2.*sway-.85*response))}
		# 坐姿双脚按体型分参数：脚跟着裙摆放、不压裙布也不陷坐面，脚尖完整露出。
		var fp:Array=[[.36,15.7,-9.2,46.04,.03],[.961,15.5348,5.513,43.0891,.1957],[1.0987,12.5208,6.09,49.2396,.1718]][i]
		var fpitch:float=fp[0]
		var fox:float=fp[1]
		var foy:float=fp[2]
		var foz:float=fp[3]
		var fyaw:float=fp[4]
		for sign_x in [-1.,1.]:
			var side:="left" if sign_x<0 else "right"
			pose[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,fpitch)*Basis(Vector3.UP,sign_x*fyaw),Vector3(sign_x*fox,foy,foz))
			pose[side+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(-sign_x*(8.+10.*response),2.+8.*response,21.+18.*response))
		var cel:="laugh" if response>.34 else "wow" if glance>.52 else "smile"
		if phase=="cover":
			var t:=fposmod(beat+.51*i,5.6)
			cel="blink" if t>=4.6 and t<4.75 else "grin" if i==0 else "smile"
		_place(models[i],i,Vector3(x,h,-.365-.1*float(i==0)),yaw,pose,cel,beat+.32*i)
	# 先拍两下，再向右让座。接住时从侧边包住 Banban。
	var pat:=(_bump(u,.274,.126)+_bump(u,.51,.126)) if step==2 else 0.
	var lean:=(smoothstep(.04,.23,u)-smoothstep(.53,.82,u)) if step==2 else 0.
	var arms:=opening*(1.-land) if catch else 0.
	var hug:=land if catch else 0.
	var yp:={"head":Transform3D(Basis.from_euler(Vector3(.93*lean-.13-.18*arms-.22*hug,0,.035*pat+.48*hug+.072*laugh)),
		Vector3(0,-27.*lean-11.*pat-7.*hug,0))}
	for q in [-1.,1.]:
		var side:="left" if q<0 else "right"
		yp[side+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(-q*(46.*lean+(46. if q<0 else 4.)*hug),-6.*lean+18.*arms-10.*hug,106.*lean+(117. if q<0 else 42.)*hug+24.*arms))
		yp[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,-.57*hug),Vector3(0,0,28.*hug))
	var ypos:=Vector3(.56-.408*lean-.012*opening-.213*hug+.128*slide*float(catch),.036,.46+.131*hug+.075*slide)
	var yrot:=-.39-.59*lean-.25*arms-.38*hug
	var yturn_bl:=0.
	if step==2:
		# 前倾改由身体小幅压低加手掌落地完成，脸和邮差信封留在毯面上方。
		yturn_bl=smoothstep(0.,1.,lean)
		var hpitch:float=lerpf(.93*lean,(.13727+.0118*pat)*lean,yturn_bl)-.13
		var hhy:float=lerpf(-27.*lean-11.*pat,-3.28006*lean+.45109*pat*lean,yturn_bl)
		yp["head"]=Transform3D(Basis.from_euler(Vector3(hpitch,0.,.035*pat+.48*hug+.072*laugh)),Vector3(0.,hhy,0.))
		for q in [-1.,1.]:
			var side:="left" if q<0 else "right"
			yp[side+"_foot"]=Transform3D(Basis.IDENTITY,Vector3(q*13.01102*yturn_bl,0.,22.19187*yturn_bl))
		# 星形贴布面高出毯面 8 毫米。跨入贴布时略抬躯干，手掌仍独立贴毯。
		var rise:=.005*smoothstep(.06,.131,u)*(1.-smoothstep(.69,.78,u))
		ypos=Vector3(lerpf(.56-.408*lean,-.07728,yturn_bl),.036+rise,lerpf(.46,.54,yturn_bl))
		yrot=lerpf(-.39-.59*lean,-.74989,yturn_bl)
	_place(models[4],4,ypos,yrot,yp,"beam" if laugh>.2 or hug>.5 else "wow" if arms>.3 else "smile",beat)
	if step==2:
		# 双手落在星标两侧，拍到最低处留 1 毫米，第二拍前略抬。退出转身后恢复原手势。
		if _yhand_local.is_empty():
			for ch in models[4].parts.left_hand.get_children():
				if ch is MeshInstance3D and ch.mesh!=null:
					for s in ch.mesh.get_surface_count():
						_yhand_local.append_array(ch.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
					break
		var w_hand:float=smoothstep(.03,.14,u)*(1.-smoothstep(.64,.88,u))
		if w_hand>0. and not _yhand_local.is_empty():
			for q in [-1.,1.]:
				var hand:String="left_hand" if q<0 else "right_hand"
				var part:Node3D=models[4].parts[hand]
				var hb:Basis=part.global_basis
				var min_dy:=INF
				for v in _yhand_local:
					min_dy=minf(min_dy,(hb*v).y)
				var hc:Vector3=center+Vector3(ypos.x,0.,ypos.z)+Basis(Vector3.UP,yrot)*Vector3(-.012+q*.121,0.,.093+.009*pat)
				part.global_position=part.global_position.lerp(Vector3(hc.x,center.y+STAR.y+.001+.0045*(1.-pat)-min_dy,hc.z),w_hand)
	for j in 3:
		var blade:Node3D=models[4].blades[j]
		var flick:=pat*.113+slide*.18+.088*laugh*sin(beat*16.+j)
		blade.transform=Transform3D(Basis(Vector3.BACK,flick),Vector3.ZERO)*blade.transform
	# 从相机后退两步，到脚架旁按键，蹬地再小跑。抬脚和落地按同一相位。
	var retreat:=(smoothstep(.05,.37,u)+smoothstep(.46,.88,u))*.5 if step==0 else 1.
	var aim:=smoothstep(.0,.44,u) if step==0 else 1.-set_up
	var stride:=sin(u*TAU*2.) if step==0 else sin(run*TAU*3.) if step==4 else 0.
	var hop:=absf(stride)*(.029 if step==0 else .065)
	var start:=Vector3(-1.53,.034,.76).lerp(Vector3(-2.22,.034,1.31),retreat)
	start+=Vector3(-.085,0,.043)*frame
	var runner:=start.lerp(Vector3(-1.746,.034,1.038),set_up)
	var step_aside:=smoothstep(.865,1.,u) if step==2 else float(step>2)
	runner.x+=.082*step_aside
	var target:=Vector3(-.333 if sit else -.015 if middle else -.064,.036,.53 if not catch else .595)
	var pos:=runner.lerp(target,run)+Vector3(slide*(.115 if catch else .033),hop,.185*sin(PI*run))
	var yaw:=lerpf(1.13,1.95,frame)
	yaw=lerpf(yaw,-.57,set_up)
	yaw=lerpf(yaw,1.81,smoothstep(.0,.22,run))
	yaw=lerpf(yaw,-.07 if not catch else .23,smoothstep(.41,.9,run))
	var press:=_bump(u,.84,.123) if step==2 else 0.
	var pose:={}
	var wait:=_bump(u,.65,.27) if step==1 else 0.
	var roll:=-.17*wait+.095*stride+(.55 if catch else .092)*land+.21*slide
	var crouch:=land*(8. if catch else 5.)+4.*slide
	pose.head=Transform3D(Basis.from_euler(Vector3(-.12+.159*aim-.17*slide+.074*press,-.28*aim,roll)),Vector3(-12.*hug,-crouch,0))
	pose.body=Transform3D(Basis(Vector3.BACK,roll*.37),Vector3.DOWN*(.45*crouch))
	for q in [-1.,1.]:
		var side:="left" if q<0 else "right"
		var gesture:=Vector3(-q*5.,6.+6.*absf(stride),-23.*q*stride)
		gesture=gesture.lerp(Vector3(-q*39.,17.,44.),aim)
		if q<0:gesture+=Vector3(-7.,16.,17.)*press
		gesture+=Vector3(-q*(-2. if catch else 8.),2.,28.)*land
		pose[side+"_hand"]=Transform3D(Basis.IDENTITY,gesture)
		pose[side+"_foot"]=Transform3D(Basis(Vector3.RIGHT,.44*q*stride-.95*land),Vector3(3.*q,10.*maxf(0.,q*stride)+5.*land,21.*q*stride+32.*land))
	var cat=models[3]
	var cel:="huffy" if middle and laugh>.09 else "laugh" if catch and land>.52 else "grin" if laugh>.16 else "puzzled" if wait>.23 else "smile"
	_place(cat,3,pos,yaw,pose,cel,beat,absf(stride)>.02)
	var tuck:=smoothstep(.08,.43,u) if step==5 else float(step>5)
	cat.cat_tail.rotation.y+=.71*stride+(1.15-1.29*tuck if sit else -.08)*land
	cat.cat_tail.rotation.z+=-.12*land+.32*slide
	var holder:Vector3=(cat.parts.left_hand.global_position+cat.parts.right_hand.global_position)*.5
	device.global_position=(holder+Basis(Vector3.UP,yaw-.126*aim*(1.-frame))*Vector3(0,.034,.098)).lerp(center+STAND,set_up)
	device.rotation=Vector3(-.065*aim,lerpf(yaw-.126*aim*(1.-frame),2.196,set_up),-.092*wait)
	tripod.visible=set_up>.08
	tripod.scale.y=maxf(.01,set_up)
	device.visible=step<4 or (step==4 and run<.81)
	tripod.visible=tripod.visible and device.visible
	timer_key.position.z=.077-.008*press
	lamp.visible=step>=3 or press>.46
	indicator.visible=lamp.visible
	pane.visible=step==1 or (step==2 and u<.45)
	mirror.render_target_update_mode=SubViewport.UPDATE_ALWAYS if pane.visible else SubViewport.UPDATE_DISABLED
	if pane.visible:_reflect(cat)
	points={"camera":device.global_position,"reflection":center+PANE+Vector3(0,-.013,.085),
		"gap":center+STAR,"yesbi":models[4].root_joint.global_position}
