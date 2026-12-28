extends RefCounted
## 院中仍用场景内的五只。站位和动作只作用于这一帧，退出后交还给生活层。
const Friend=preload("res://snow_street/snow_friend.gd")
const Wishes=preload("res://snow_street/snow_wishes.gd")
const Talk=preload("res://snow_street/conversation.gd")
const Front=preload("res://snow_street/front_yard.gd")
const CENTER:=Vector3(Front.CENTER.x,.05,Front.CENTER.y)
const SCALE:=.82
const MARKS:=[Vector2(-1.18,.72),Vector2(-2.42,.94),Vector2(1.18,.72),Vector2(2.42,.94),Vector2(.12,1.81)]
var snowman:Friend
var base_shadow:MeshInstance3D
var head_shadow:MeshInstance3D
var saved:=[]
var elapsed:=0.
var focus:=0.
var sidestep:=0.
var low:=false
var powder:MultiMeshInstance3D
var burst:=-1.
var last_stack:=-1.
var last_roll:=Vector2(-1.,-1.)
var scrape_age:=1.
var scrape_pos:=Vector3.ZERO
var scrape_side:=1.

# 整组雪堆和雪人共用脚下的原点。可按原样复用到其他场景。
static func snowbank(j)->void:
	var bank:=Friend.Library.make(Friend.Assets,"前院积雪",{"town":j.surface})
	bank.position=CENTER
	j.parent.add_child(bank)

func ensure(g)->void:
	if is_instance_valid(snowman):return
	g.mobile_budget.note("yard.model.begin")
	snowman=Friend.new()
	snowman.name="YardFriend"
	snowman.position=CENTER
	snowman.scale=Vector3.ONE*SCALE
	g.district.get_node("House").add_child(snowman)
	# 接触阴影跟着两颗雪球滚动，不再增加有投影的灯。
	var tint:=Gradient.new()
	tint.colors=PackedColorArray([Color("172043aa"),Color("17204300")])
	var falloff:=GradientTexture2D.new()
	falloff.gradient=tint
	falloff.fill=GradientTexture2D.FILL_RADIAL
	falloff.fill_from=Vector2(.5,.5)
	falloff.fill_to=Vector2(.5,1.)
	var shade:=StandardMaterial3D.new()
	shade.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_texture=falloff
	base_shadow=Friend.Library.make(Friend.Assets,"雪球落影",{"shadow":shade}) as MeshInstance3D
	snowman.add_child(base_shadow)
	head_shadow=base_shadow.duplicate()
	snowman.add_child(head_shadow)
	powder=_powder()
	snowman.add_child(powder)
	snowman.hide()
	g.mobile_budget.note("yard.model.ready")

# 滚动和落稳共用 Blender 的一份飞雪。拍照和离开后不留粒子。
func _powder()->MultiMeshInstance3D:
	var snow:=StandardMaterial3D.new()
	snow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	snow.albedo_color=Color("ecf6ff")
	var speck:=Friend.Library.make(Friend.Assets,"飞雪",{"powder":snow}) as MeshInstance3D
	var cloud:=MultiMeshInstance3D.new()
	cloud.cast_shadow=speck.cast_shadow
	cloud.material_override=snow
	cloud.multimesh=MultiMesh.new()
	cloud.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	cloud.multimesh.mesh=speck.mesh
	speck.free()
	cloud.multimesh.instance_count=19
	cloud.hide()
	return cloud

# 推动时，雪球接触地面的地方向身后刮起一小撮雪。停手后只让已经掀起的雪屑落地。
func _scrape(dt:float,body:float,head:float,stack:float)->void:
	var previous:=last_roll
	last_roll=Vector2(body,head)
	if low or burst>=0. or stack>0.:
		if scrape_age<.29:
			scrape_age=1.
			if burst<0.:powder.hide()
		return
	var pushing_head:=head>=0. and previous.y>=0. and head>previous.y
	var pushing_body:=head<0. and previous.x>=0. and body>previous.x
	if (pushing_body or pushing_head) and scrape_age>=.16:
		var ball:=snowman.head if pushing_head else snowman.belly
		scrape_side=-1. if pushing_head else 1.
		scrape_pos=ball.position
		scrape_pos.z+=scrape_pos.y*.49
		scrape_pos.x-=scrape_side*scrape_pos.y*.30
		scrape_pos.y=.061
		scrape_age=0.
	if scrape_age>=.29:return
	scrape_age+=dt
	if scrape_age>=.29:
		powder.hide()
		return
	powder.show()
	for i in powder.multimesh.instance_count:
		var a:=2.4*i
		var t:=minf(1.,scrape_age*(3.45+.88*sin(a)*sin(a)))
		var p:=scrape_pos
		p.z+=(.056+.12*t)*cos(a)
		p.x-=scrape_side*(.035+t*(.1+.085*sin(a)))
		p.y+=(.17+.22*cos(3.*a)*cos(3.*a))*t*(1.-t)
		var size:=(.024+.013*sin(a*5.))*(1.-t*t)
		powder.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*maxf(.001,size)),p))

func _settle(dt:float,stack:float)->void:
	if last_stack>0. and last_stack<.79 and stack>=.79 and not low:burst=0.
	last_stack=stack
	if burst<0.:return
	burst+=dt
	if burst>.49:
		burst=-1.
		powder.hide()
		return
	powder.show()
	for i in powder.multimesh.instance_count:
		var a:=i*2.4
		var t:=minf(1.,burst*(2.08+.61*sin(a*4.)**2))
		var p:=Vector3(cos(a),0.,sin(a))*(.31+t*(.29+.28*cos(a*3.1)**2))
		p.y=.96+(.92+.67*sin(2.2*a)**2)*t-1.79*t*t
		var diameter:=(.037+.036*cos(a*7.)**2)*(1.-t*t)
		powder.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*maxf(.001,diameter)),p))

func display(g,force:=false)->void:
	if g.yard.active and not force:return
	if g.sim.actor().zone!=0 and not force:return
	if not force and not g.sim.done.has(Wishes.KEY) and saved.is_empty():return
	var current:=Wishes.current(g.sim)
	if not force and saved==current:
		if snowman and snowman.visible:snowman.tint(g.dusk)
		return
	saved=current
	if powder:powder.hide()
	if current.is_empty():
		if snowman:snowman.hide()
		return
	ensure(g)
	snowman.belly.transform=snowman.belly_rest
	snowman.head.transform=snowman.head_rest
	snowman.head.show()
	base_shadow.position=Vector3(0.,.049,0.)
	base_shadow.scale=Vector3.ONE
	head_shadow.hide()
	snowman.dress(current[0],current[1],current[2])
	snowman.tint(g.dusk)
	snowman.show()

func start(g)->void:
	ensure(g)
	snowman.show()
	snowman.tint(g.dusk)
	elapsed=0.
	burst=-1.
	last_stack=-1.
	last_roll=Vector2(-1.,-1.)
	scrape_age=1.
	powder.hide()
	focus=0.
	sidestep=0.
	low=g.ui.motion_off
	for group in [g.art.bags,g.art.icons,g.art.brooms,g.art.dots,g.art.drops]:
		for node in group:node.hide()
	g.art.ring.hide()

# 球心和转角只跟推过的距离走。头更小，落地高度和影子都沿用 Blender 中的比例。
func balls(body:float,head:float,stack:float,wear:Array)->void:
	var s:=.31+.69*body
	var p:=snowman.belly_rest.origin
	p.x-=.81*(1.-body)
	p.y=p.y*s+.023*(1.-body)
	var roll:=0. if low else (1.-body)*2.4
	snowman.belly.transform=Transform3D(Basis(Vector3.BACK,roll).scaled(Vector3.ONE*s)*snowman.belly_rest.basis,p)
	base_shadow.position=Vector3(p.x,.049,0.)
	base_shadow.scale=Vector3(s,1.,s)
	head_shadow.visible=head>=0. and stack<.48
	snowman.head.visible=head>=0.
	if head>=0.:
		var u:=smoothstep(.0,.83,stack)
		var cut:=maxf(0.,1.-absf(stack-.91)/.09)
		s=.32+.68*head
		var size:=snowman.head_rest.basis.get_scale()
		p=Vector3(1.84-.62*head,Friend.HEAD_R.y*size.y*s,.17).lerp(snowman.head_rest.origin,u)
		p.y+=.55*sin(u*PI)+.042*cut
		if head_shadow.visible:
			var k:=s*(1.-smoothstep(.0,.49,stack))
			head_shadow.position=Vector3(p.x,.049,p.z)
			head_shadow.scale=Vector3(k*size.x,1.,k*size.z)
		var side:=0. if low else -(1.-head)*2.16-.1*sin(PI*u)
		snowman.head.transform=Transform3D(Basis(Vector3.BACK,side).scaled(Vector3.ONE*s)*snowman.head_rest.basis,p)
	if wear.is_empty():snowman.dress(-1,-1,-1)
	elif wear.size()==6:
		snowman.assemble(wear[0],wear[1],wear[2],wear[3],wear[4],wear[5],not low)
	else:snowman.dress(wear[0],wear[1],wear[2])

# 邀请和合影同向取景。机位在栅栏南边，抬高视线越过雪帽和前排花丛。
func _camera(g,eye:Vector3,aim:Vector3)->void:
	var cam:Camera3D=g.camera
	cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	cam.fov=46.
	cam.position=CENTER+aim+(eye-aim)*maxf(1.,1.69/g.get_viewport().get_visible_rect().size.aspect())
	cam.look_at(CENTER+aim)
	cam.h_offset=0.
	cam.v_offset=0.
	g.tale.stage.cam_pos=cam.position
	g.tale.stage.cam_aim=CENTER+aim
	g.tale.stage.clear_sightline()

func invitation(g)->void:
	display(g)
	_camera(g,Vector3(.12,2.8,6.23),Vector3(0.,.78,.85))
	for i in 5:
		var model:Node3D=g.art.models[i]
		model.rotation.y=atan2(g.camera.position.x-model.position.x,g.camera.position.z-model.position.z)
		g.tale.stage.targets.append(model.position+Vector3.UP*.55)
	g.art.ring.hide()
	for group in [g.art.bags,g.art.icons,g.art.dots]:
		for node in group:node.hide()

func frame(g,dt:float,body:float,head:float,stack:float,wear:Array,portrait:bool)->void:
	elapsed+=dt
	snowman.seat_piece(1. if low else dt)
	balls(body,head,stack,wear)
	_scrape(dt,body,head,stack)
	_settle(dt,stack)
	var t:=0. if low else elapsed
	var close:=1. if portrait else .0
	focus=close if low or dt==0. else lerpf(focus,close,1.-exp(-dt*4.8))
	# 小雪球靠右时给送雪球的两只让出位置，叠好再靠近拍合影。
	var space:=(1.-smoothstep(.0,.9,stack))*(1. if head>=0. else smoothstep(.42,.97,body))
	sidestep=space if low or dt==0. else move_toward(sidestep,space,dt*2.9)
	var side:=sidestep
	var eye:=Vector3(.14*sin(.49*t),2.84,6.18).lerp(Vector3(-.13,2.73,5.94),focus)
	var aim:=Vector3(0.,.67,.62).lerp(Vector3(0.,.77,.83),focus)
	if not low:
		eye.x+=.49*side-.2*(1.-body)
		aim.x+=.25*side-.16*(1.-body)
	else:eye.z+=.18
	_camera(g,eye,aim)
	var bend:=sin(PI*stack)
	var ready:=(1.-smoothstep(.61,.99,stack)) if wear.is_empty() else 0.
	var toss:=sin(PI*minf(1.,stack/.63)) if not low else 0.
	for i in 5:
		var mark:Vector2=MARKS[i]
		# 叠好后给两根树枝让出空隙，避免右手与 Bibi 帽尖的绒球相接。
		if i==0 or i==2:mark.x+=signf(mark.x)*.092*smoothstep(.73,1.,stack)
		var reaching:=0.
		if wear.is_empty():
			# 滚大球时 Nobi 跟着球走，再稳住底部，右侧留给 Bibi 推第二颗球。
			if i==0:
				mark.x=lerpf(mark.x,-1.214+.39*body,ready)
				mark.y+=.042*ready
				reaching=ready
			if i==1:mark.x+=.16*body*ready
			if i in [2,3] and side>0.:
				if i==2:
					mark.x+=(.83-.184*maxf(head,0.))*side
					mark.y+=.14*side
					reaching=side
				else:
					mark.x+=.36*side
					mark.y-=.27*side
			if i==4:mark.x-=.56*(1.-stack)
		var direction:=signf(-mark.x)
		var angle:=direction*(.65 if i!=4 else .45)*(1.-.76*focus)
		if i==0 or i==2:angle-=direction*.073*reaching
		var m=g.art.models[i]
		var wave:=sin(t*3.2+i*1.7) if not low else .0
		var greet:=maxf(0.,wave)*focus
		var pos:=CENTER+Vector3(mark.x,0.,mark.y)
		var up:=.0
		if i==3 and not low:up=.085*maxf(.0,sin(elapsed*5.4))**2*(bend+greet)
		if i==2:up=.14*toss
		m.show()
		m.position=pos+Vector3.UP*up
		m.rotation=Vector3(0.,angle,direction*.057*reaching)
		var tilt:=.065*reaching-.023*wave-.074*bend
		var pose:={"head":Transform3D(Basis(Vector3.RIGHT,tilt)*Basis(Vector3.BACK,direction*(.02+.026*greet)),Vector3.ZERO)}
		if reaching>0.:
			var push:=Vector3(-direction*5.,16.+wave*1.6+7.*toss,7.+toss*4.)*reaching
			pose["right_hand" if i==0 else "left_hand"]=Transform3D(Basis.IDENTITY,push)
		var face:="beam" if (i==3 and greet>.18) or (i==0 and stack>=1.) else "smile"
		m.animate(pose,face,0. if low else t+i*.431,false)
		if i==3 and bend>0. and not low:
			for paw_side in [-1,1]:Talk.paw(m,paw_side,19.*bend,4.*bend,0.)
		if reaching==0. and i!=4 and greet>.0:Talk.paw(m,1 if i<2 else -1,8.*greet,3.*greet,3.*greet)
		g.art.shadows[i].position=pos+Vector3.UP*.008
		g.art.shadows[i].show()
		g.contact_points[i]=Vector4(pos.x,pos.y,pos.z,g.art.RATIO[i])
	g.surface.set_shader_parameter("contact_points",g.contact_points)
	Talk.paint(g)
	if g.snow.visible:g.snowfall(g.camera.position)
