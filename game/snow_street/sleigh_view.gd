extends Node3D
## 一台独立摄影机只拍同一层上的雪镇和窗台，不占用行走相机或改写队伍的位置。
const Night=preload("res://snow_street/sleigh_window.gd")
const Ride=preload("res://snow_street/sleigh_cast.gd")
const Village=preload("res://snow_street/sleigh_village.gd")
const Shop=preload("res://snow_street/fitting_room.gd")
const Gift=preload("res://snow_street/sleigh_box.gd")
const SCOPE:=1<<17
const BELL:=Vector3(.545,.815,0)
var game
var again:=false
var cam:Camera3D
var sky:ShaderMaterial
var light:ShaderMaterial
var train:Node3D
var village:Node3D
var santa:Node3D
var reins:Array[MultiMesh]=[]
var deer:Array[Node3D]=[]
var sleeps:=Night.new()
var chimney:Node3D
var dust
var handbell:Node3D
var roof:Node3D
var age:=0.

func install(g)->void:
	game=g
	name="SleighAtTheWindow"
	hide()

static func materials(interior:bool)->Dictionary:
	var lib=Shop._make_mats(.95)
	var m:=ShaderMaterial.new()
	m.shader=preload("res://snow_street/sleigh_light.gdshader")
	m.set_shader_parameter("room",1. if interior else 0.)
	lib.solid=m
	return lib

func build()->void:
	cam=Camera3D.new()
	cam.near=.024
	cam.far=180.
	cam.cull_mask=SCOPE
	game.camera.cull_mask&=~SCOPE
	cam.name="ChristmasCamera"
	add_child(cam)
	var back:=MeshInstance3D.new()
	var plane:=QuadMesh.new()
	plane.size=Vector2(2.,2.)
	sky=ShaderMaterial.new()
	sky.shader=preload("res://snow_street/sleigh_sky.gdshader")
	sky.render_priority=-40
	plane.material=sky
	back.mesh=plane
	back.extra_cull_margin=64.
	back.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	back.layers=SCOPE
	back.ignore_occlusion_culling=true
	cam.add_child(back)
	back.position=Vector3.FORWARD*9.
	var mats:=materials(false)
	light=mats.solid
	village=Gift.at(self,"Town")
	Village.town(village,mats)
	train=Gift.at(self,"Team")
	santa=Gift.at(train,"Santa")
	Ride.driver(santa,mats)
	for i in 2:
		var animal:=Gift.at(train,"Deer%d"%i)
		Ride.deer(animal,mats)
		deer.append(animal)
		reins.append(make_reins(train))
	make_roof(mats)
	sleeps.build(self,game,materials(true))
	for node in find_children("*","VisualInstance3D",true,false):node.layers=SCOPE
	dust=preload("res://snow_street/sleigh_dust.gd").new()
	game.tale.sleigh.add_child(dust)
	game.tale.sleigh.move_child(dust,0)
	dust.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dust.mouse_filter=Control.MOUSE_FILTER_IGNORE

func make_roof(mats:Dictionary)->void:
	roof=Gift.at(self,"LastRoof")
	var b=Shop.Builder.new({})
	b.box(Vector3(.2,-1.89,-.315),Vector3(8.9,2.4,3.5),"754234")
	b.box(Vector3(.2,-.644,-.315),Vector3(9.1,.14,3.66),"462836")
	b.box(Vector3(.2,-.519,-.315),Vector3(9.,.239,3.64),"92b4dc")
	for i in 29:
		var x:=i*.31-4.11
		b.ball(Vector3(x,-.567,1.489),Vector3(.54,.279+.098*sin(i*3.),.37),"bbd7ea","solid",true)
		var wire:=Vector3(x,-.908-.076*sin(i*1.12),1.562)
		if i%2==0:
			b.ball(wire,Vector3(.091,.144,.091),"ffac5c" if i%4 else "ffefd4","glow",true)
			b.halo(wire,Vector3.BACK,.305,.305,"ffe492",.48)
		if i>0:b.rod(wire,Vector3(x-.31,-.908-.076*sin((i-1)*1.12),1.562),.018,"3d4145")
	for i in 4:
		var x:=i*2.004-2.73
		b.box(Vector3(x,-2.,1.495),Vector3(1.38,1.637,.183),"572131")
		b.box(Vector3(x,-2.,1.608),Vector3(1.222,1.446,.062),"ffc271",Basis.IDENTITY,"glow")
		b.box(Vector3(x,-2.,1.648),Vector3(.063,1.534,.046),"632736")
		b.box(Vector3(x,-1.807,1.648),Vector3(1.258,.063,.046),"632736")
	b.finish(roof,mats,[])
	chimney=Gift.at(roof,"Chimney",Vector3(-3.082,-.404,-1.08))
	b=Shop.Builder.new({})
	b.box(Vector3(0,.937,0),Vector3(.912,1.893,.857),"723b3b")
	for i in 9:
		for s in 2:
			var x:float=(s-.5)*.472
			b.box(Vector3(x,.099+i*.212,.436),Vector3(.451,.191,.044),"b86451" if (i+s)%2 else "ab5652")
	b.box(Vector3(0,1.946,0),Vector3(1.189,.191,1.068),"9c5248")
	for side:float in [-1.,1.]:
		b.ball(Vector3(0,2.053,.413*side),Vector3(1.266,.292,.343),"d4dff3")
		b.ball(Vector3(.439*side,2.067,.0),Vector3(.355,.292,.951),"c8dded")
	b.finish(chimney,mats,[])
	handbell=Gift.at(santa,"SleeveBell",Vector3(.68,.832,.443))
	b=Shop.Builder.new({})
	b.rod(Vector3(0,.022,0),Vector3(0,-.106,0),.022,"aa5a28")
	b.cyl(Vector3(0,-.15,0),Vector3(.167,.131,.167),"ed9429",.52)
	b.torus(Vector3(0,-.214,0),.183,.024,"ffcf55")
	b.ball(Vector3(0,-.224,0),Vector3.ONE*.046,"b05d2d")
	b.finish(handbell,mats,[])

func make_reins(root:Node3D)->MultiMesh:
	var m:=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	var path:=CylinderMesh.new()
	path.radial_segments=7
	path.rings=0
	path.top_radius=.011
	path.bottom_radius=.011
	path.height=1.
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("93523a")
	path.material=mat
	m.mesh=path
	m.instance_count=14
	var inst:=MultiMeshInstance3D.new()
	inst.multimesh=m
	root.add_child(inst)
	return m

func position_tack(i:int,relax:float)->void:
	var s:Vector3=santa.transform*santa.get_node("Reins").position
	var end:Vector3=deer[i].transform*Vector3(.179,.748,.27 if i==0 else -.27)
	var here:=s
	for j in 14:
		var f:float=(j+1)/14.
		var there:=s.lerp(end,f)-Vector3.UP*relax*sin(f*PI)
		var delta:=there-here
		var basis:=Basis(Quaternion(Vector3.UP,delta.normalized()))*Basis.from_scale(Vector3(1.,delta.length()*1.047,1.))
		reins[i].set_instance_transform(j,Transform3D(basis,(here+there)*.5))
		here=there

func begin(replay:bool)->void:
	again=replay
	if cam==null:build()
	show()
	cam.make_current()

func cut(eye:Vector3,look:Vector3,angle:float)->void:
	cam.global_position=eye
	cam.look_at(look)
	cam.fov=angle

func move_team(t:float,soft:bool)->void:
	var land:=smoothstep(17.13,19.48,t)
	var leave:=smoothstep(27.09,29.95,t)
	var fly:=1.-land+leave
	var wave:=0. if soft else sin(t*3.51)
	var pos_x:=minf(.0,(t-16.18)*1.47)
	var far_y:=1.33-.3*cos(t*.8)+.097*wave
	train.position=Vector3(pos_x-1.34+leave*6.51,-.366+far_y*(1.-land)+leave*4.39,0.)
	train.rotation=Vector3(0.,-.082*sin(t*1.27)*fly,.047*fly*wave-.14*sin(land*PI)+.181*sin(leave*PI))
	santa.position=Vector3(0.,.016+.08*fly,0.)
	var greet:=smoothstep(12.84,13.63,t)*(1.-smoothstep(15.74,16.59,t))
	var hush:=smoothstep(19.32,20.06,t)*(1.-smoothstep(21.47,22.19,t))
	var arm:Node3D=santa.get_node("Arm")
	arm.rotation.z=(.553+.101*sin(t*8.37))*greet-.269*hush
	var head:Node3D=santa.get_node("Head")
	head.rotation=Vector3(.096*greet,.22*(1.-greet)-.083*greet,-.21*hush-.11*land+.044*wave)
	handbell.rotation.z=.19*sin(t*6.17)*(1.-hush)
	var stride:float=(1. if soft else t*8.38)
	for i in 2:
		var a:=deer[i]
		var f:=stride+i*1.31
		var side:=1. if i==0 else -1.
		a.position=Vector3(3.23-.75*i,.013+(.416+.128*sin(f+.35))*fly,.661*side)
		a.rotation.z=(.091*cos(f)-.082)*fly+.086*leave
		a.get_node("Head").rotation=Vector3(.062*cos(f),-.38*smoothstep(9.68,11.437,t)*(1.-smoothstep(12.26,13.44,t)),.087*fly*sin(f)-.309*land*(1.-leave))
		a.get_node("Bell").rotation.z=sin(f-.45)*.452*fly
		for j in 4:
			var fore:=1. if j<2 else -1.
			var trot:float=sin(f+(.97 if j%2 else 0.)+(.0 if j<2 else 2.665))
			a.get_node("L%d"%j).rotation.z=(trot*.53+fore*.236)*fly
		position_tack(i,.109+.151*(1.-fly)-.064*smoothstep(15.82,16.79,t))

func pose(seconds:float,soft:bool)->void:
	var t:=seconds
	if soft:
		for span in [[0.,1.21],[3.2,5.2],[7.14,8.65],[10.48,11.62],[12.76,14.35],[16.25,18.39],[19.7,20.41],[20.852,21.66],[22.35,24.09],[24.62,25.11],[26.91,27.22],[28.32,28.846],[29.65,31.13]]:
			if t>=span[0]:seconds=span[1]
		t=seconds
	age=t
	var aspect:float=maxf(.7,cam.get_viewport().get_visible_rect().size.aspect())
	var narrow:=maxf(1.,1.57/aspect)
	var room:=t<3.2 or (t>=20.85 and t<28.33) or t>=29.65
	var moon:=Vector3(.299,.321,.169)
	var comet:=Vector4.ZERO
	var shift:=.0
	var eye:=Vector3.ZERO
	village.visible=not room
	village.position=Vector3(0.,.0,.0)
	train.visible=not room and t>=6.85
	roof.visible=not room and t>=15.66
	sleeps.stage.visible=room
	if train.visible:move_team(t,soft)
	if room:
		sleeps.pose(t,soft)
		moon=Vector3(-.396,.237,.117)
		if t<3.2:
			var u:=smoothstep(.12,3.58,t)
			eye=Vector3(5.574,8.65,6.571).lerp(Vector3(6.19,6.153,3.165),u)
			var target:=Vector3(6.,4.986,2.453).lerp(Vector3(6.11,6.227,.71),smoothstep(.36,3.21,t))
			cut(target+(eye-target)*narrow,target,lerpf(53.,42.,u))
		elif t<22.35:
			var aim:=Vector3(5.996,4.894,2.057)
			cut(aim+Vector3(.269,1.294,1.064)*narrow,aim,41.)
		elif t<28.33:
			var from:=Vector3(5.593,5.889,2.973)
			var away:=smoothstep(23.152,28.531,t)
			var target:=Night.SILL+Vector3(.046,.25+.27*(1.-smoothstep(23.12,25.51,t)),.0)
			eye=from.lerp(Vector3(6.779,5.678,2.356),away)
			cut(target+(eye-target)*narrow,target,lerpf(45.,41.,away))
		else:
			var u:=smoothstep(29.65,32.34,t)
			var aim:=Vector3(6.,4.959,2.283)
			cut(aim+Vector3(.571-u*.427,3.668+u*.641,3.094+u*.471)*narrow,aim,53.)
	elif t<7.14:
		var u:=smoothstep(3.34,7.52,t)
		var x:float=lerpf(-.427,.611,u)*minf(aspect,1.776)
		var path:=.292-.173*x+.217*x*x
		comet=Vector4(x,path,.434*x-.173,smoothstep(3.5,4.026,t))
		moon=Vector3(.347-.16*u,.432,.129+.069*u)
		cut(Vector3(-12.5+u*2.,1.963,8.72),Vector3(-11.362+u*3.92,2.59,0.),49.)
		village.position.y=-.73
		train.visible=false
	elif t<10.48:
		var u:=smoothstep(7.086,9.786,t)
		var aim:=train.to_global(Vector3(1.287,1.544,.01))
		var drift:=1.-smoothstep(7.166,9.117,t)
		var distance:float=lerpf(3.26,9.12,u)
		cut(aim+Vector3(-1.417,(-1.848+.731*u),distance)*narrow,aim+Vector3(-3.926*drift,.713*drift,0.),36.)
		moon=Vector3(.551-.718*u,.464,.251+.051*u)
		comet=Vector4(.558+u*1.208,.249+.138*u,.236,1.-smoothstep(7.818,9.298,t))
		shift=-.129
	elif t<12.76:
		var u:=smoothstep(10.48,12.82,t)
		var aim:=deer[0].to_global(Vector3(.423,1.045,0.))
		cut(aim+Vector3(1.743+.198*u,.139,1.883-.414*u)*narrow,aim,37.)
		moon=Vector3(-.652,.197,.154)
		shift=-.093
	elif t<16.25:
		var u:=smoothstep(12.82,16.22,t)
		var aim:=santa.to_global(Vector3(.131,1.356,.142))
		cut(aim+Vector3(1.478-.57*u,.315-.327*u,2.012+.282*u)*narrow,aim,44.-3.1*u)
		moon=Vector3(-.541,.251,.173)
		shift=-.118
	elif t<19.7:
		var u:=smoothstep(16.25,19.53,t)
		var aim:=train.to_global(Vector3(1.211,.808,.1))
		cut(aim+Vector3(3.593-3.109*u,3.802-2.364*u,10.04-2.93*u)*narrow,aim,43.)
		moon=Vector3(-.462,.157,.122)
		village.position.y=1.002
	elif t<20.85:
		var aim:=santa.to_global(Vector3(.36,1.133,.367))
		cut(aim+Vector3(1.277,.35,1.266)*narrow,aim,47.)
		moon=Vector3(-.479,.213,.106)
	else:
		cut(Vector3(1.31,1.76,11.187)*narrow,Vector3(1.506,1.209,.013),47.)
		moon=Vector3(.408,.239,.194)
		village.position.y=.375
	sky.set_shader_parameter("moon",moon)
	sky.set_shader_parameter("height_shift",shift)
	sky.set_shader_parameter("clock_s",t)
	sky.set_shader_parameter("drift",.013*t+.064*smoothstep(3.35,7.17,t))
	sky.set_shader_parameter("shooting",comet)
	light.set_shader_parameter("light",.677+.249*cos(t*1.72))
	light.set_shader_parameter("blink",1.-smoothstep(.14,.914,absf(t-14.249)))
	dust.pose(self,soft)

func stop()->void:
	hide()
	if is_instance_valid(game.camera):game.camera.make_current()
	if dust:dust.hide()
