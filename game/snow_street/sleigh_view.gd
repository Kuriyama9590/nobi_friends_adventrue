extends Node3D
## 一台独立摄影机只拍同一层上的雪镇和窗台，不占用行走相机或改写队伍的位置。
const Night=preload("res://snow_street/sleigh_window.gd")
const Globe=preload("res://snow_street/sleigh_globe.gd")
const Ride=preload("res://snow_street/sleigh_cast.gd")
const Village=preload("res://snow_street/sleigh_village.gd")
const Shop=preload("res://snow_street/fitting_room.gd")
const Gift=preload("res://snow_street/sleigh_box.gd")
const SCOPE:=1<<17
const Flight=preload("res://snow_street/sleigh_flight.gd")
const SNOW_Y:=Flight.SNOW_Y
var game
var again:=false
var cam:Camera3D
var sky:ShaderMaterial
var light:ShaderMaterial
var coat:ShaderMaterial
var train:Node3D
var village:Node3D
var santa:Node3D
var reins:Array[MultiMesh]=[]
var deer:Array[Node3D]=[]
var shadows:Array[MeshInstance3D]=[]
var prints:Array[Node3D]=[]
var ruts:Node3D
var sleeps:=Night.new()
var chimney:Node3D
var parcel:Globe
var glove:Node3D
var dust
var wake:=preload("res://snow_street/sleigh_wake.gd").new()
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
	cam.name="ChristmasCamera"
	add_child(cam)
	var back:=MeshInstance3D.new()
	var plane:=QuadMesh.new()
	plane.size=Vector2(2.,2.)
	sky=ShaderMaterial.new()
	sky.shader=preload("res://snow_street/sleigh_sky.gdshader")
	sky.render_priority=-40
	sky.set_shader_parameter("curve",Flight.ARC)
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
	coat=ShaderMaterial.new()
	coat.shader=preload("res://snow_street/sleigh_coat.gdshader")
	var pelts:=mats.duplicate()
	pelts.solid=coat
	for i in 2:
		var animal:=Gift.at(train,"Deer%d"%i)
		Ride.deer(animal,pelts)
		deer.append(animal)
		reins.append(make_reins(train))
	make_roof(mats)
	add_child(wake)
	make_shadows()
	make_tracks(mats)
	sleeps.build(self,game,materials(true))
	prepare_drop(mats)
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
	# 烟道一直空到炉膛的暗处，绿盒从两道覆雪砖沿中间落下。
	b.box(Vector3(0,.472,0),Vector3(.912,.96,.857),"723b3b")
	b.box(Vector3(0,.953,0),Vector3(.79,.014,.709),"261a28")
	for s:float in [-1.,1.]:
		b.box(Vector3(.399*s,1.43,0),Vector3(.114,.967,.857),"583238")
		b.box(Vector3(0,1.43,.378*s),Vector3(.684,.967,.101),"442535")
	for i in 9:
		for s in 2:
			var x:float=(s-.5)*.472
			b.box(Vector3(x,.099+i*.212,.436),Vector3(.451,.191,.044),"b86451" if (i+s)%2 else "ab5652")
	for side:float in [-1.,1.]:
		b.box(Vector3(.469*side,1.946,0),Vector3(.251,.191,1.068),"9c5248")
		b.box(Vector3(0,1.946,.432*side),Vector3(.688,.191,.204),"ac5b47")
		b.box(Vector3(0,2.031,.449*side),Vector3(1.189,.035,.218),"c57757")
		b.ball(Vector3(0,2.056,.485*side),Vector3(1.266,.213,.281),"d4dff3")
		b.ball(Vector3(.489*side,2.057,.0),Vector3(.311,.214,.99),"c8dded")
		for j in 6:
			var x:=.211*j-.53
			b.ball(Vector3(x,2.064,.55*side),Vector3(.277,.125+.08*cos(j*2.9),.114),"e7efff","solid",true)
			if j%2==0:b.cyl(Vector3(x,1.954,.564*side),Vector3(.057,.16+.039*j,.053),"c1e0f6",.09,Basis(Vector3.BACK,PI))
	b.finish(chimney,mats,[])
	handbell=Gift.at(santa,"SleeveBell",Vector3(.68,.832,.443))
	b=Shop.Builder.new({})
	b.rod(Vector3(0,.022,0),Vector3(0,-.106,0),.022,"aa5a28")
	b.cyl(Vector3(0,-.15,0),Vector3(.167,.131,.167),"ed9429",.52)
	b.torus(Vector3(0,-.214,0),.183,.024,"ffcf55")
	b.ball(Vector3(0,-.224,0),Vector3.ONE*.046,"b05d2d")
	b.finish(handbell,mats,[])

# 窗台的红盒留在睡房，绿盒由同一只手套捏着蝴蝶结从烟囱口放下。
func prepare_drop(mats:Dictionary)->void:
	parcel=Globe.new()
	parcel.name="GreenParcel"
	chimney.add_child(parcel)
	parcel.build(mats,true)
	parcel.show_gift(0.,-1.,true)
	parcel.scale=Vector3.ONE*.82
	glove=Gift.at(chimney,"ChimneyMitten")
	sleeps.create_mitten(glove,{},mats)
	glove.rotation.y=-1.07
	parcel.hide()
	glove.hide()

func place_parcel(t:float,narrow:float)->void:
	var over:=smoothstep(Flight.PARCEL,29.58,t)
	var lower:=smoothstep(28.92,29.89,t)
	var released:=clampf((t-29.89)/.79,0.,1.)
	var withdraw:=smoothstep(29.89,30.69,t)
	parcel.visible=released<1.
	parcel.position=Vector3(.84*(1.-over),2.364+.138*sin(over*PI)-.255*lower-1.143*released*released,.053*(1.-over))
	parcel.rotation=Vector3(.06*sin(PI*over),-.136+.149*over,-.141*(1.-over))
	# 松手后不能再跟着下坠的礼物走，镜头顺着盒盖向下找烟囱口。
	glove.visible=withdraw<1.
	var knot:=chimney.to_local(parcel.bow.global_position)
	glove.position=knot+Vector3(1.34*withdraw,1.143*released*released+.56*withdraw+.113*sin(PI*withdraw),-.08*withdraw)
	glove.rotation.z=-.137*(1.-over)+.255*withdraw
	var dip:=smoothstep(29.36,30.89,t)
	var target:=chimney.to_global(Vector3(.28*(1.-over),2.35-.392*dip,0.))
	cut(target+Vector3(-.37+.42*dip,.83+.99*dip,2.18-.75*dip)*narrow,target,39.)

# 压过的雪留在屋面。静止脚印按骨骼原点计算，不从上一帧复制，跳播到起飞也能看到。
func make_tracks(mats:Dictionary)->void:
	for i in 2:
		for j in 4:
			var leg:Node3D=deer[i].get_node("L%d"%j)
			var bottom:Vector3=leg.position+leg.get_node("Shin").position+leg.get_node("Shin/Sole").position
			var offset:=Vector3(Flight.PARK_X+3.61-1.38*i,SNOW_Y+.003,.771*(1.-2.*i))
			var print_node:=Gift.at(roof,"Print%d_%d"%[i,j],offset+bottom)
			var b=Shop.Builder.new({})
			for s:float in [-1.,1.]:
				var toe:=Vector3(.009,0.,.022*s)
				b.ball(toe-Vector3.RIGHT*.008,Vector3(.122,.009,.054),"d3e4fe","solid",true)
				b.ball(toe+Vector3.UP*.003,Vector3(.105,.008,.039),"7894bd","solid",true,Basis(Vector3.UP,.106*s))
			b.finish(print_node,mats,[])
			prints.append(print_node)
	ruts=Gift.at(roof,"RunnerMarks",Vector3(Flight.PARK_X-.72-Flight.distance_left(Flight.RUNNERS),SNOW_Y+.003,0.))
	var b=Shop.Builder.new({})
	for side:float in [-1.,1.]:
		b.box(Vector3(.5,0.,side*.42),Vector3(1.,.003,.074),"789ac6")
		for ridge:float in [-1.,1.]:
			b.ball(Vector3(.5,.002,side*.42+.047*ridge),Vector3(1.015,.023,.034),"c7dffc","solid",true)
	b.finish(ruts,mats,[])

func track_time(t:float)->void:
	for i in 2:
		for j in 4:
			var stamp:=prints[4*i+j]
			stamp.visible=t>=Flight.contact(i,j)
	ruts.visible=t>=Flight.RUNNERS
	if ruts.visible:ruts.scale.x=1.39+Flight.distance_left(Flight.RUNNERS)-Flight.distance_left(t)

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

# 雪面上的软影随高度收放。只给屋顶这一个镜头用，不影响街坊的光照。
func make_shadows()->void:
	var tex:=GradientTexture2D.new()
	tex.fill=GradientTexture2D.FILL_RADIAL
	tex.fill_from=Vector2(.5,.5)
	tex.fill_to=Vector2(1.,.5)
	tex.gradient=Gradient.new()
	tex.gradient.colors=PackedColorArray([Color("253368"),Color("25336800")])
	for i in 3:
		var sm:=MeshInstance3D.new()
		var plane:=PlaneMesh.new()
		plane.size=Vector2(1.89,.84) if i<2 else Vector2(2.9,1.72)
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture=tex
		plane.material=mat
		sm.mesh=plane
		sm.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		roof.add_child(sm)
		shadows.append(sm)

func shadow_at(i:int,where:Vector3)->void:
	var sm:=shadows[i]
	var height:=maxf(0.,where.y-SNOW_Y)
	sm.visible=height<1. and absf(where.x)<3.
	if not sm.visible:return
	sm.global_position=Vector3(where.x,SNOW_Y+.003,where.z)
	sm.scale=Vector3.ONE*(1.+.24*height)
	sm.transparency=.54+.46*smoothstep(0.,1.,height)

func position_tack(i:int,relax:float)->void:
	var s:Vector3=santa.transform*santa.get_node("Reins" if i==0 else "FarReins").position
	var ring:Node3D=deer[i].get_node("TackL" if i==0 else "TackR")
	var end:=deer[i].transform*ring.position
	var here:=s
	for j in 14:
		var f:float=(j+1)/14.
		var there:=s.lerp(end,f)-Vector3.UP*relax*sin(f*PI)
		# 先从腰侧绕过后腿，再收向肩扣，不能从身体里面拉过去。
		there.z=lerpf(s.z,end.z,smoothstep(0.,.66,f))+signf(end.z)*.165*sin(f*f*PI)
		var delta:=there-here
		var overlap:=delta*.022
		var start:=here-overlap if j>0 else here
		var finish:=there+overlap if j<13 else there
		var basis:=Basis(Quaternion(Vector3.UP,delta.normalized()))*Basis.from_scale(Vector3(1.,start.distance_to(finish),1.))
		reins[i].set_instance_transform(j,Transform3D(basis,(start+finish)*.5))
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

# 着地中的目标用雪面坐标给出，躯干先探出去再回正，脚底保持在最初的蹄印上。
func plant(leg:Node3D,shin:Node3D,sink:float,shift:float,pitch:float,fore:float)->Vector2:
	var sole:Node3D=shin.get_node("Sole")
	var a:=Vector2(shin.position.x,shin.position.y)
	var b:=Vector2(sole.position.x,sole.position.y)
	var hip:=Vector2(leg.position.x,leg.position.y)
	var target:=(hip+a+b+Vector2(-shift,sink)).rotated(-pitch)-hip
	var cosine:=(target.length_squared()-a.length_squared()-b.length_squared())/(2.*a.length()*b.length())
	var rest:=a.angle_to(b)
	var bend:=(signf(rest) if absf(rest)>.001 else -fore)*acos(clampf(cosine,-1.,1.))-rest
	return Vector2((a+b.rotated(bend)).angle_to(target),bend)

func stride_pose(i:int,t:float,phase:float,run:float,load_amount:float)->void:
	var a:=deer[i]
	var first:=Flight.contact(i)
	var reach:=smoothstep(first-.51,first-.1,t)*(1.-Flight.departure(t))
	for j in 4:
		var leg:Node3D=a.get_node("L%d"%j)
		var shin:Node3D=leg.get_node("Shin")
		var hoof:Node3D=shin.get_node("Hoof")
		var fore:=1. if j<2 else -1.
		var beat:=phase+(1.24 if j%2 else 0.)+(.0 if j<2 else .85)
		var fold:=.5-.5*sin(beat+.43*fore)
		var swing:=Vector2(fore*(.415+.49*cos(beat)),-fore*(.08+.85*fold*fold))*run
		if reach>0.:
			# 前蹄探雪，后蹄再收到身下。只有还在空中的腿可继续向前摆。
			var touch:=Flight.contact(i,j)
			var tuck:=1.-smoothstep(touch-.26,touch,t)
			var planted:=plant(leg,shin,.072*load_amount+.128*tuck,.054*load_amount-.082*fore*tuck,-.055*load_amount,fore)
			swing=swing.lerp(planted,reach)
		leg.rotation.z=swing.x
		shin.rotation.z=swing.y
		hoof.rotation.z=-(swing.x+swing.y-.055*load_amount)*reach

# 眨眼比睁眼快。每个停顿、听铃声和回头都锚在放映时间上，跳到任一帧的表情一致。
static func gesture(t:float,start:float,peak:float,end:float)->float:
	return smoothstep(start,peak,t)*(1.-smoothstep(peak,end,t))

static func blink_at(t:float,at:float)->float:
	return gesture(t,at-.076,at,at+.135)

func ears_and_eyes(t:float,soft:bool)->void:
	var lids:=Vector2.ZERO
	var glance:=Vector2.ZERO
	if not soft:
		lids.x=blink_at(t,8.73)+blink_at(t,11.046)+blink_at(t,14.51)+blink_at(t,18.55)+blink_at(t,20.16)+blink_at(t,32.08)
		lids.y=blink_at(t,7.93)+blink_at(t,9.51)+blink_at(t,11.917)+blink_at(t,15.21)+blink_at(t,18.64)+blink_at(t,19.92)+blink_at(t,32.22)
		glance.x=-.28*gesture(t,10.92,11.36,12.57)+.13*gesture(t,12.28,12.66,13.2)
		glance.y=-.22*gesture(t,10.23,10.86,11.8)
	coat.set_shader_parameter("lids",lids)
	coat.set_shader_parameter("glance",glance)

func deer_attention(i:int,t:float,f:float,run:float,perch:float,press:float,soft:bool)->void:
	var head:Node3D=deer[i].get_node("Head")
	var phase:=t-.17*i
	# 领头的听见身后铃响，耳朵先转，随后扬鼻。旁边那只晚一点应和。
	var listen:=gesture(phase,10.42,11.43,12.65)
	var look:=gesture(phase,10.76,11.59,12.92)
	var sniff:=gesture(phase,11.19,11.77,12.56)
	var rest:=gesture(phase,18.91,19.54,20.08)
	var flutter:=0. if soft else gesture(phase,10.94,11.084,11.45)+gesture(phase,12.16,12.28,12.49)
	var nod:=.027*run*sin(f-.54)-.143*perch-.113*press+.094*sniff-.052*rest
	head.rotation=Vector3(.014*cos(f)*run+.046*listen,
		.099*look if i==0 else -.083*look,nod)
	for side:float in [-1.,1.]:
		var ear:Node3D=head.get_node("EarL" if side>0. else "EarR")
		var flick:=flutter if side>0. else -.36*flutter
		ear.rotation=Vector3(-side*(.058+.147*listen+.192*flick),side*(.24*listen-.079*flick-.12*run),.047*run*sin(f-.4*side)-.086*flick)

# 用肩、肘两段原长求手的位置，握住的铜扣和铃铛随后去取真实腕点。
func pull(rider:Node3D,side:float,reach:Vector3,turn:float)->Vector3:
	var near:=side>0.
	var arm:Node3D=santa.get_node("Arm" if near else "Guide")
	var lower:Node3D=arm.get_node("Elbow")
	var palm:Node3D=lower.get_node("Palm")
	arm.position=rider.transform*(Ride.shoulder(side)-Ride.SEAT)
	var aim:=reach-arm.position
	var a:=lower.position.length()
	var b:=palm.position.length()
	var dist:=clampf(aim.length(),absf(b-a)+.003,a+b-.005)
	var axis:=aim.normalized()
	var plane:=Vector3(0.,-1.,side*.59).slide(axis).normalized()
	var along:=(dist*dist+a*a-b*b)/(2.*dist)
	var hinge:=axis*along+plane*sqrt(maxf(0.,a*a-along*along))
	arm.basis=Basis(Quaternion(lower.position.normalized(),hinge.normalized()))
	lower.basis=arm.basis.inverse()*Basis(Quaternion(palm.position.normalized(),(axis*dist-hinge).normalized()))
	palm.rotation=Vector3(turn*side,.063*side,turn*.61)
	var hand:=arm.transform*lower.transform*palm.transform
	santa.get_node("Reins" if near else "FarReins").position=hand*palm.get_node("Grip").position
	return hand.origin

func drive(t:float,soft:bool,land:float,leave:float)->Vector2:
	var rider:Node3D=santa.get_node("Rider")
	var head:Node3D=santa.get_node("Head")
	var still:=land*(1.-leave)
	var sway:=0. if soft else sin(t*3.51-.61)*(1.-still)
	var call:=gesture(t,9.54,11.17,12.72)
	var turn:=gesture(t,12.65,13.58,14.83)
	var peek:=smoothstep(12.92,13.87,t)*(1.-smoothstep(14.92,15.98,t))
	var tip:=gesture(t,13.83,14.22,14.79)
	var release:=gesture(t,14.24,15.06,15.93)
	var rein:=gesture(t,15.02,16.02,17.58)
	var slope:=gesture(t,16.03,17.32,18.24)
	var stop:=gesture(t,17.38,18.43,19.21)
	# 橇板触雪时先坐下，手随惯性往前送。绒球和悬铃各晚一点才停。
	var bump:=0. if soft else gesture(t,Flight.RUNNERS-.053,18.819,19.144)
	var settle:=0. if soft else gesture(t,18.91,19.196,19.57)
	var roof:=smoothstep(19.29,20.29,t)*(1.-smoothstep(21.31,22.15,t))
	var start:=gesture(t,31.24,31.82,32.67)
	var bank:=.054*call+.119*turn-.042*release+.054*rein-.095*stop+.066*roof
	var pitch:=-.026*sway+.074*turn-.069*release+.113*rein-.132*slope+.179*stop-.161*bump+.036*settle-.12*roof-.14*start
	rider.rotation=Vector3(bank,-.113*turn+.062*release-.087*roof,pitch)
	rider.position=Ride.SEAT+Vector3(.032*bump-.018*stop,-.04*bump+.009*settle+.007*sway,.014*turn)
	head.position=rider.transform*(Ride.NECK-Ride.SEAT)
	head.rotation=Vector3(.033*turn+.132*roof+.09*slope-.029*tip+.046*bump,
		.568-.211*call-.729*peek+.082*rein-.408*roof,
		pitch*.56+.031*sway-.07*tip+.034*release-.079*still-.118*roof-.057*bump)
	var cap:Node3D=head.get_node("CapTip")
	cap.rotation.z=.133*sway-.125*turn+.152*release+.113*rein+.18*stop-.253*gesture(t,18.77,18.95,19.37)+.077*settle
	var close:=0. if soft else blink_at(t,8.98)+blink_at(t,13.174)+blink_at(t,15.23)+blink_at(t,18.82)+blink_at(t,20.45)
	var wink:=0. if soft else gesture(t,14.03,14.2,14.53)
	for side in ["L","R"]:
		var eye:Node3D=head.get_node("Eye"+side)
		var lid:Node3D=head.get_node("Lid"+side)
		var amount:=maxf(close,wink if side=="R" else 0.)
		eye.scale.y=1.-.915*amount
		eye.visible=amount<.784
		lid.visible=not eye.visible
	var slack:=Vector2.ZERO
	for i in 2:
		var s:=1. if i==0 else -1.
		var lag:=t-.12*i
		var take:=gesture(lag,12.62,13.4,14.74)
		var flick:=gesture(lag,13.83,14.15,14.64)
		var lift:=gesture(lag,15.01,15.78,16.82)
		var draw:=(.142 if i==0 else -.027)*take+(.049 if i==0 else .148)*lift+.162*stop
		var reach:=Ride.mitten(s)
		reach.x+=.012*sway-draw+.048*release+.047*slope+.047*bump-.074*roof+.079*start
		reach.y+=.021*sway-.042*still-.044*bump+.127*stop-.072*roof+.067*start
		reach.y+=.116*take+.079*flick-.047*release+.058*lift if i==0 else .024*take+.024*release+.121*lift
		reach.z+=s*(.057*take+.035*flick-.043*release+.036*lift-.04*stop)
		var hand:=pull(rider,s,reach,.23*take+.156*flick-.102*release+.141*lift+.107*stop)
		if i==0:
			handbell.position=hand+Vector3(-.012,-.091,.055)
			handbell.rotation.x=-.29-.071*stop
			handbell.rotation.z=-.146*sway+.226*take-.28*flick+.274*release-.193*stop+.317*gesture(t,18.72,18.94,19.37)
		slack[i]=maxf(.029,.083+.152*still-.34*draw+.017*s*sway+.039*release+.021*bump-.082*stop)
	return slack

func move_team(t:float,soft:bool)->void:
	var leave:=Flight.departure(t)
	var land:=smoothstep(Flight.DROP,Flight.RUNNERS,t)
	train.transform=Flight.frame(t,soft)
	santa.position=Vector3.UP*Flight.rider_lift(t)
	shadow_at(2,santa.global_position)
	var slack:=drive(t,soft,land,leave)
	var stride:float=(.18 if soft else t*7.56-4.02)
	ears_and_eyes(t,soft)
	# 飞越街头时前后错开，临近特写再逐渐并肩。
	var abreast:=smoothstep(10.07,11.12,t)*(1.-smoothstep(12.74,15.48,t))
	for i in 2:
		var a:=deer[i]
		var f:=stride+i*1.52
		var first:=Flight.contact(i)
		var run:=1.-smoothstep(first-.61,first-.08,t)+leave
		# 近景让远鹿多跟上半步，给前景鼻尖和呼气留出天空。
		var x:=3.61-(1.38-1.15*abreast)*i
		var y:=(.31+.22*i+.086*cos(f+.73))*run
		var z:=.771*(1.-2.*i)-.265*abreast*i
		a.position=Vector3(x,y,z)
		a.rotation.z=(.044*sin(f)-.024)*run+.079*leave
		var press:=0.
		if t>=Flight.DROP and t<Flight.LIFT:
			var dt:=maxf(0.,t-first)
			var weight:=dt/.145
			if not soft:press=weight*exp(1.-weight)*(1.-smoothstep(.35,.73,dt))
			# 鹿比雪橇先到。用屋顶作参考，避免雪橇还在滑行时拖着站稳的鹿一起滑。
			var settle:=smoothstep(Flight.DROP+.43,first,t)
			var down:=(2.99+.22*i)*Flight.descending(t,first,.94)
			var rest:=Vector3(Flight.PARK_X+x+.054*press,SNOW_Y+down-.072*press,z)
			a.position=a.position.lerp(train.to_local(rest),settle)
			a.rotation.z=lerpf(a.rotation.z,-train.rotation.z-.055*press,settle)
		deer_attention(i,t,f,run,land*(1.-leave),press,soft)
		a.get_node("Bell").rotation.z=sin(f-.45)*.36*run+.30*press
		stride_pose(i,t,f,run,press)
		position_tack(i,slack[i])
		shadow_at(i,a.global_position)

func pose(seconds:float,soft:bool)->void:
	var t:=seconds
	if soft:
		for span in [[0.,1.21],[3.2,5.2],[7.14,8.65],[10.48,11.62],[12.76,14.35],[16.25,19.47],[19.7,20.41],[20.852,21.66],[22.35,24.09],[24.62,25.11],[26.91,27.22],[Flight.PARCEL,29.38],[29.91,30.414],[30.69,30.79],[Flight.ROOFTOP,32.64],[Flight.HOME,34.71]]:
			if t>=span[0]:seconds=span[1]
		t=seconds
	age=t
	var aspect:float=maxf(.7,cam.get_viewport().get_visible_rect().size.aspect())
	var narrow:=maxf(1.,1.57/aspect)
	var room:=t<3.2 or (t>=20.85 and t<Flight.PARCEL) or t>=Flight.HOME
	var moon:=Vector3(.299,.321,.061)
	var comet:=Vector4.ZERO
	var shift:=.0
	var eye:=Vector3.ZERO
	village.visible=not room
	village.position=Vector3(0.,.0,.0)
	var delivering:=t>=Flight.PARCEL and t<Flight.ROOFTOP
	train.visible=not room and t>=6.85 and not delivering
	parcel.hide()
	glove.hide()
	roof.visible=not room and t>=15.66
	sleeps.stage.visible=room
	if train.visible:move_team(t,soft)
	if roof.visible:track_time(t)
	if room:
		sleeps.pose(t,soft)
		moon=Vector3(-.396,.237,.057)
		if t<3.2:
			var u:=smoothstep(.12,3.58,t)
			eye=Vector3(5.574,8.65,6.571).lerp(Vector3(6.19,6.153,3.165),u)
			var target:=Vector3(6.,4.986,2.453).lerp(Vector3(6.11,6.227,.71),smoothstep(.36,3.21,t))
			cut(target+(eye-target)*narrow,target,lerpf(53.,42.,u))
		elif t<22.35:
			var aim:=Vector3(5.996,4.894,2.057)
			cut(aim+Vector3(.269,1.294,1.064)*narrow,aim,41.)
		elif t<Flight.PARCEL:
			var from:=Vector3(5.593,5.889,2.973)
			var away:=smoothstep(23.152,28.531,t)
			var target:=Night.SILL+Vector3(.046,.25+.27*(1.-smoothstep(23.12,25.51,t)),.0)
			eye=from.lerp(Vector3(6.779,5.678,2.356),away)
			cut(target+(eye-target)*narrow,target,lerpf(45.,41.,away))
		else:
			var u:=smoothstep(Flight.HOME,Flight.END-.16,t)
			var aim:=Vector3(6.,4.959,2.283)
			cut(aim+Vector3(.571-u*.427,3.668+u*.641,3.094+u*.471)*narrow,aim,53.)
	elif t<7.14:
		var u:=smoothstep(3.34,7.52,t)
		comet=Flight.meteor(t,aspect)
		moon=Vector3(.406-.132*u,.401,.064+.013*u)
		cut(Vector3(-12.5+u*2.,1.963,8.72),Vector3(-11.362+u*3.92,2.59,0.),49.)
		village.position.y=-.73
		train.visible=false
	elif t<10.48:
		var u:=smoothstep(6.88,10.67,t)
		var aim:=train.to_global(Vector3(4.81-4.17*u,1.28+.18*u,.01))
		# 让车队追着流星从左侧入画，推近时仍留出滑轨后的航迹。
		var distance:float=lerpf(14.17,10.66,u)
		cut(aim+Vector3(.69-1.41*u,.544-1.62*u,distance)*narrow,aim,36.)
		moon=Vector3(-.147-.327*u,.174,.071+.009*u)
		comet=Flight.meteor(t,aspect)
		shift=-.129
	elif t<12.76:
		var u:=smoothstep(10.48,12.82,t)
		var aim:=deer[0].to_global(Vector3(.577,1.406,-.112))
		cut(aim+Vector3(2.31+.141*u,.108,1.751-.159*u)*narrow,aim,36.)
		moon=Vector3(-.565,.178,.071)
		shift=-.093
	elif t<16.25:
		var u:=smoothstep(12.82,16.22,t)
		var aim:=santa.to_global(Vector3(.131,1.385,.142))
		cut(aim+Vector3(1.478-.57*u,.315-.327*u,2.012+.282*u)*narrow,aim,44.-3.1*u)
		moon=Vector3(-.541,.242,.068)
		shift=-.118
	elif t<19.7:
		var u:=smoothstep(16.25,19.53,t)
		var aim:=train.to_global(Vector3(2.48-1.12*u,.624+.39*u,.1))
		cut(aim+Vector3(2.53-2.07*u,3.64-2.33*u,11.51-4.12*u)*narrow,aim,43.)
		moon=Vector3(-.193-.068*u,.163,.051)
		village.position.y=1.002
	elif t<20.85:
		var aim:=santa.to_global(Vector3(.36,1.213,.367))
		cut(aim+Vector3(1.341,.371,1.398)*narrow,aim,47.)
		moon=Vector3(-.479,.213,.057)
	elif delivering:
		place_parcel(t,narrow)
		moon=Vector3(-.55,.216,.054)
		village.position.y=.375
	else:
		# 随雪橇抬头，让鹿角和月亮保持一小段距离，再切回窗台。
		var follow:=smoothstep(Flight.ROOFTOP,Flight.HOME,t)
		var aim:=Vector3(.45+3.41*follow,.894+2.43*follow,.013)
		cut(aim+Vector3(-.196,.551,11.187)*narrow,aim,47.)
		moon=Vector3(-.246,.174,.061)
		village.position.y=.375
	sky.set_shader_parameter("moon",moon)
	sky.set_shader_parameter("height_shift",shift)
	sky.set_shader_parameter("clock_s",t)
	sky.set_shader_parameter("drift",.013*t+.064*smoothstep(3.35,7.17,t))
	sky.set_shader_parameter("shooting",comet)
	light.set_shader_parameter("light",.677+.249*cos(t*1.72))
	light.set_shader_parameter("blink",1.-smoothstep(.14,.914,absf(t-14.249)))
	coat.set_shader_parameter("light",light.get_shader_parameter("light"))
	coat.set_shader_parameter("blink",light.get_shader_parameter("blink"))
	wake.pose(t,cam,soft)
	dust.pose(self,soft)

func stop()->void:
	hide()
	if is_instance_valid(game.camera):game.camera.make_current()
	if dust:dust.hide()
