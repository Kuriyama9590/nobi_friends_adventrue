extends RefCounted
## 院中仍用场景内的五只。站位和动作只作用于这一帧，退出后交还给生活层。
const Friend=preload("res://snow_street/snow_friend.gd")
const Wishes=preload("res://snow_street/snow_wishes.gd")
const Talk=preload("res://snow_street/conversation.gd")
const CENTER:=Vector3(8.58,.089,-6.08)
const SCALE:=.82
const MARKS:=[Vector2(-1.15,.13),Vector2(-2.37,.36),Vector2(1.18,.16),Vector2(2.27,.44),Vector2(.76,1.03)]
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

# 还没开工时能看见攒好的雪堆。每个小雪球都在有碰撞的雪堆内。
static func snowbank(j)->void:
	j.soft(Vector3(9.50,.069,-6.31),Vector3(8.77,.038,4.55),"sf2f7fc")
	for i in 12:
		var side:=-1. if i%2 else 1.
		var pos:=Vector3(5.36+1.48*(i/2),.058,-6.3+side*(2.08+.112*sin(i*2.21)))
		j.ball(pos,Vector3(1.71+.33*sin(i*1.63),.087+.023*cos(i*3.84),.63+.21*cos(i*1.71)),"sf3f9ff")
	for i in 11:
		var a:=i*TAU/11.
		var p:=CENTER+Vector3(.54*cos(a),-.02,.49*sin(a))
		j.ball(p,Vector3(.49,.122+.022*(i%3),.41),"seff7ff" if i%2 else "sf7fbff")
	j.ball(CENTER,Vector3(1.27,.18,1.02),"sf4faff")

func ensure(g)->void:
	if is_instance_valid(snowman):return
	snowman=Friend.new()
	snowman.name="YardFriend"
	snowman.position=CENTER
	snowman.scale=Vector3.ONE*SCALE
	g.district.get_node("Garden").add_child(snowman)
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
	var disk:=PlaneMesh.new()
	disk.size=Vector2(1.85,1.55)
	disk.material=shade
	base_shadow=MeshInstance3D.new()
	base_shadow.mesh=disk
	base_shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	snowman.add_child(base_shadow)
	head_shadow=base_shadow.duplicate()
	snowman.add_child(head_shadow)
	powder=_powder()
	snowman.add_child(powder)
	snowman.hide()

# 只在雪球落稳的半秒里显示一圈雪屑。它们共用一份小球网格，拍完照和离开后不留粒子。
func _powder()->MultiMeshInstance3D:
	var speck:=SphereMesh.new()
	speck.radius=.5
	speck.height=1.
	speck.radial_segments=6
	speck.rings=3
	var snow:=StandardMaterial3D.new()
	snow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	snow.albedo_color=Color("ecf6ff")
	speck.material=snow
	var cloud:=MultiMeshInstance3D.new()
	cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.multimesh=MultiMesh.new()
	cloud.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	cloud.multimesh.mesh=speck
	cloud.multimesh.instance_count=19
	cloud.hide()
	return cloud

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
	if g.sim.actor().zone!=3 and not force:return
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
	snowman.belly.transform=Transform3D(Basis.IDENTITY,Friend.BELLY_POS)
	snowman.head.transform=Transform3D(Basis.IDENTITY,Friend.HEAD_POS)
	snowman.head.show()
	base_shadow.position=Vector3(0.,.081,0.)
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
	powder.hide()
	focus=0.
	sidestep=0.
	low=g.ui.motion_off
	for group in [g.art.bags,g.art.icons,g.art.brooms,g.art.dots,g.art.drops]:
		for node in group:node.hide()
	g.art.ring.hide()

# 两个球有不同的旋转轴。叠球时举过底球再轻轻落下，围巾和帽子在落稳后出现。
func balls(body:float,head:float,stack:float,wear:Array)->void:
	var s:=.31+.69*body
	var p:=Friend.BELLY_POS
	p.x=-.81*(1.-body)
	p.y=p.y*s+.023*(1.-body)
	var roll:=0. if low else (1.-body)*2.4
	snowman.belly.transform=Transform3D(Basis(Vector3.BACK,roll).scaled(Vector3.ONE*s),p)
	base_shadow.position=Vector3(p.x,.081,0.)
	base_shadow.scale=Vector3(s,1.,s)
	head_shadow.visible=head>=0. and stack<.48
	snowman.head.visible=head>=0.
	if head>=0.:
		var u:=smoothstep(.0,.83,stack)
		var cut:=maxf(0.,1.-absf(stack-.91)/.09)
		s=.32+.68*head
		p=Vector3(1.84-.62*head,Friend.HEAD_R.y*s,.17).lerp(Friend.HEAD_POS,u)
		p.y+=.55*sin(u*PI)+.042*cut
		if head_shadow.visible:
			var k:=s*(1.-smoothstep(.0,.49,stack))
			head_shadow.position=Vector3(p.x,.049,p.z)
			head_shadow.scale=Vector3(k,1.,k)
		var side:=0. if low else -(1.-head)*2.16-.1*sin(PI*u)
		snowman.head.transform=Transform3D(Basis(Vector3.BACK,side).scaled(Vector3.ONE*s),p)
	if wear.is_empty():snowman.dress(-1,-1,-1)
	else:snowman.dress(wear[0],wear[1],wear[2])

func frame(g,dt:float,body:float,head:float,stack:float,wear:Array,portrait:bool)->void:
	elapsed+=dt
	balls(body,head,stack,wear)
	_settle(dt,stack)
	var t:=0. if low else elapsed
	var close:=1. if portrait else .0
	focus=close if low or dt==0. else lerpf(focus,close,1.-exp(-dt*4.8))
	# 小雪球靠右时给送雪球的两只让出位置，叠好再靠近拍合影。
	var space:=(1.-smoothstep(.0,.9,stack))*(1. if head>=0. else smoothstep(.42,.97,body))
	sidestep=space if low or dt==0. else move_toward(sidestep,space,dt*2.9)
	var side:=sidestep
	var eye:=Vector3(.14*sin(.49*t),2.13,5.19).lerp(Vector3(-.13,1.63,4.84),focus)
	var aim:=Vector3(0.,.45,.11).lerp(Vector3(0.,.54,.18),focus)
	if not low:
		eye.x+=.49*side-.2*(1.-body)
		aim.x+=.25*side-.16*(1.-body)
	else:eye.z+=.18
	var cam:Camera3D=g.camera
	cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	cam.fov=46.
	cam.position=CENTER+aim+(eye-aim)*maxf(1.,1.69/g.get_viewport().get_visible_rect().size.aspect())
	cam.look_at(CENTER+aim)
	cam.h_offset=0.
	cam.v_offset=0.
	var bend:=sin(PI*stack)
	var ready:=(1.-smoothstep(.61,.99,stack)) if wear.is_empty() else 0.
	var toss:=sin(PI*minf(1.,stack/.63)) if not low else 0.
	for i in 5:
		var mark:Vector2=MARKS[i]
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
					mark.x+=.65*side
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
	if g.snow.visible:g.snowfall(cam.position)
