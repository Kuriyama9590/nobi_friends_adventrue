extends Node3D
## 两次拥抱共用样角接触动作。第一次停在拍背，第二次才按玩家的选择变化。
const Cuddle=preload("res://nobi_study/rabbit_cuddle.gd")
const Scarf=preload("res://snow_street/eve_scarf.gd")
const UNIT:=preload("res://nobi_study/friend_models.gd").HOME_UNIT
var pull:=0.
var style:="cheek"
var joined:=false
var points:={}
var blanket:=Scarf.new()
var pillow:=Node3D.new()
var shoes:Array[Node3D]=[]
var book:=Node3D.new()

func anchors()->Dictionary:
	return points

func release(models:Array)->void:
	blanket.release(models)
	points.clear()
	hide()

func _puff(parent:Node3D,pos:Vector3,size:Vector3,tint:String,box:=false)->MeshInstance3D:
	var part:=MeshInstance3D.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(tint)
	part.material_override=mat
	if box:
		part.mesh=BoxMesh.new()
	else:
		var ball:=SphereMesh.new()
		ball.radial_segments=24
		ball.rings=12
		ball.height=1.
		part.mesh=ball
	parent.add_child(part)
	part.position=pos
	part.scale=size
	return part

func _ready()->void:
	add_child(blanket)
	add_child(pillow)
	add_child(book)
	_puff(pillow,Vector3.ZERO,Vector3(.78,.49,.233),"986039")
	_puff(pillow,Vector3(0,0,.011),Vector3(.76,.47,.25),"f6bf6f")
	_puff(pillow,Vector3(0,0,.028),Vector3(.702,.423,.239),"dd7863")
	for s in [-1.,1.]:
		for k in [-1.,1.]:
			_puff(pillow,Vector3(.305*s,.167*k,0),Vector3(.129,.119,.098),"f7c984")
			_puff(pillow,Vector3(.107*s,.071*k,.135),Vector3.ONE*.038,"ffd4a2")
		var shoe:=Node3D.new()
		add_child(shoe)
		shoes.append(shoe)
		_puff(shoe,Vector3(0,.025,0),Vector3(.141,.05,.222),"7f4741")
		_puff(shoe,Vector3(0,.049,.038),Vector3(.143,.096,.153),"9ab799")
		_puff(shoe,Vector3(0,.068,-.019),Vector3(.145,.074,.041),"fff1cf")
		var cover:=Node3D.new()
		book.add_child(cover)
		_puff(cover,Vector3(.08*s,0,0),Vector3(.16,.021,.19),"924040",true)
		_puff(cover,Vector3(.08*s,.017,0),Vector3(.15,.021,.179),"ffebbf",true)

func _bump(t:float,at:float,width:float)->float:
	return 1.-smoothstep(0.,width,absf(t-at))

func paint(models:Array,center:Vector3,phase:String,u:float,clock:float)->void:
	show()
	global_position=center
	blanket.show()
	var late:=phase in ["second","next","group","finish"]
	var run:=late and style=="run"
	var cheek:=late and style=="cheek"
	var drag:=clampf(pull,0.,1.)
	var gather:=smoothstep(.07,.77,u) if phase=="group" else float(phase=="finish")
	var open:=smoothstep(.14,.67,u) if phase=="invite" else 1.
	var tick:=0.
	var shift:=.0
	var brace:=.0
	var crouch:=.0
	var hop:=.0
	var bump:=.0
	var pat:=.0
	var sneeze:=.0
	var sniff:=.0
	var drag_back:=.0
	var recoil:=.0
	match phase:
		"first":
			tick=minf(u*4.85,1.65)+1.55*smoothstep(.35,1.,u)
			shift=-.115*smoothstep(.21,.32,u)
			pat=_bump(u,.52,.078)+_bump(u,.689,.079)
		"apart":
			tick=lerpf(3.2,4.85,smoothstep(0.,.92,u))
			shift=lerpf(-.115,.088,smoothstep(.26,.84,u))
			brace=smoothstep(.73,.99,u)
			crouch=smoothstep(.69,1.,u)
		"ready":
			shift=.088
			brace=1.+drag
			crouch=1.+drag*.55
			drag_back=drag
		"second":
			tick=minf(u*4.85,1.65)+1.55*smoothstep(.35,1.,u)
			shift=.088*(1.-smoothstep(.16,.31,u))
			brace=(1.+(drag if run else 0.))*(1.-smoothstep(.09,.28,u))
			crouch=(1.+(.55*drag if run else 0.))*(1.-smoothstep(.03,.18,u))
			if run:
				drag_back=drag*(1.-smoothstep(.03,.248,u))
				hop=_bump(u,.192,.106)*(.082+.099*drag)
				bump=_bump(u,.302,.072)-.29*_bump(u,.388,.082)
				recoil=(.126+.109*drag)*smoothstep(.21,.315,u)*(1.-smoothstep(.49,.85,u))
			elif not cheek:
				sniff=_bump(u,.59,.12)
				sneeze=_bump(u,.716,.047)-.37*_bump(u,.777,.051)
		"next","group","finish":
			tick=3.2+1.65*gather
	var frames:=Cuddle.sample(not cheek,tick)
	for i in 2:
		var m:Node3D=models[i]
		var frame:Dictionary=frames[1-i]
		var s:=1. if i==0 else -1.
		var pose:Dictionary=frame.pose
		var pos:Vector3=frame.pos*UNIT+Vector3(shift-recoil,0,0)
		var yaw:float=frame.yaw
		var cel:String=frame.cel
		if i==0:
			pos+=Vector3(.64*drag_back,hop,0)
			pose.head.origin.y-=10.*crouch
			pose.head.basis=Basis(Vector3.RIGHT,.109*crouch-.12*hop)*pose.head.basis
			pose.body.origin.y-=6.*crouch
			if phase=="apart":pose.head.basis*=Basis(Vector3.BACK,.088*_bump(u,.11,.10))
			if phase=="ready":cel="grin"
		else:
			pose.left_foot.origin+=Vector3(-6.,0.,-12.)*brace
			pose.right_foot.origin.x+=6.*brace
			pose.left_hand.origin+=Vector3(-8.,14.,-10.)*pat
			pose.head.basis*=Basis(Vector3.RIGHT,-.16*sniff+.27*sneeze)
			pose.head.origin.y+=6.*sniff-9.*sneeze
			if sniff>.48:cel="worry"
			if sneeze>.22:cel="flinch"
			if phase=="apart" and u>.56:cel="worry"
			if phase=="invite" or phase=="first":
				var spread:=open*(1.-smoothstep(.1,.96,tick))
				for sign_x in [-1.,1.]:
					var key:="left_hand" if sign_x<0. else "right_hand"
					pose[key].origin+=Vector3(-sign_x*(37.-34.*open),12.*spread,32.-25.*open)
		pose.head.origin.y-=11.*bump
		pose.body.origin.y-=7.*bump
		pose.head.basis*=Basis(Vector3.BACK,-.135*bump)
		# 头朝镜头回正后脸颊占宽增加。相拥时身体跟着给对方留出半只爪子的宽度。
		if not cheek:pos.x+=s*.074*(smoothstep(.33,1.23,tick)-smoothstep(3.55,4.65,tick))
		pos=pos.lerp(Vector3(.519*s-.221,0,0),gather)
		yaw=lerpf(yaw,-.06*s,gather)
		# 拥抱贴近时只绕颈关节把头部向观众侧回正到适度角度，保留贴颊且让两张嘴在屏幕上分开。
		var head_fwd:Vector3=(Basis(Vector3.UP,yaw)*pose.head.basis)*Vector3(0,0,1)
		var face_yaw:float=atan2(head_fwd.x,head_fwd.z)
		pose.head.basis=Basis(Vector3.UP,clampf(face_yaw,-.29,.29)-face_yaw)*pose.head.basis
		for key in ["left_foot","right_foot"]:
			pose[key].origin.z+=25.*gather
			pose[key].basis*=Basis(Vector3.RIGHT,-.56*gather)
		if gather>.64:cel="beam"
		if phase=="finish" and i==0:
			pose.right_hand.origin+=Vector3(-13.,3.,32.)*_bump(u,.39,.34)
		m.global_position=center+pos
		m.global_rotation=Vector3(0,yaw,0)
		m.animate(pose,cel,clock,false)
		Scarf.contact(m,-s,center.x+shift-recoil-.221*gather)
		points["nobi" if i==0 else "bobo"]=m.parts.head.global_position
	_friends(models,phase,u,clock,gather,drag_back)
	_props(models,phase,u,clock,run,recoil,open)

func _friends(models:Array,phase:String,u:float,clock:float,gather:float,drag_back:float)->void:
	var next:=smoothstep(.09,.67,u) if phase=="next" else float(phase in ["group","finish"])
	var clear:=smoothstep(.12,.83,u) if phase=="second" else float(phase in ["next","group","finish"])
	var rush:=smoothstep(.0,.43,u) if phase=="group" and joined else gather
	var ease:=smoothstep(.43,.89,u) if phase=="group" else float(phase=="finish")
	var kitty:=Vector3(1.5+.62*drag_back,0,.75).lerp(Vector3(.39,0,.78),rush).lerp(Vector3(0,0,.563),ease)
	var carrot:=Vector3(-1.21,0,.57).lerp(Vector3(-1.62,0,.58),clear).lerp(Vector3(-.584,0,.618),ease)
	var bunny:=Vector3(1.50+.08*next+.54*drag_back,0,-.74).lerp(Vector3(1.445,0,-.08),gather)
	for i in range(2,5):
		var m:Node3D=models[i]
		var pos:Vector3=[bunny,kitty,carrot][i-2]
		pos.x-=.221*gather
		var yaw:float=[-.38,-.98,.78][i-2]
		var step:=sin(rush*PI*4.) if i==3 else sin((clear+ease)*PI*4.) if i==4 else sin(next*PI*2.)
		var dip:=next*(1.-rush) if i==3 else 0.
		var pose:={}
		var cel:="beam" if ease>.43 else "smile"
		if i==3:
			pos.y+=.072*sin(PI*ease)+.026*absf(step)
			if dip>.5:cel="grin"
			pose.body=Transform3D(Basis.IDENTITY,Vector3(0,-7.*dip,0))
		pose.head=Transform3D(Basis(Vector3.RIGHT,.145*dip)*Basis(Vector3.BACK,.038*sin(clock*2.+i)),Vector3(0,-14.*dip,0))
		for side in [-1.,1.]:
			var key:="left" if side<0. else "right"
			pose[key+"_foot"]=Transform3D(Basis.IDENTITY,Vector3(0,12.*maxf(0.,step*side),step*side*13.+17.*ease))
			pose[key+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(-side*26.,8.+6.*sin(clock*3.+i),37.))
		m.global_position=global_position+pos
		m.global_rotation=Vector3(0,lerpf(yaw,0.,ease),0)
		m.animate(pose,cel,clock,false)
		if i==3:points.banban=m.parts.head.global_position
	for i in 2:
		shoes[i].position=Vector3(-1.13+.16*i,0,.83).lerp(Vector3(-1.78+.16*i,0,.83),clear)
		shoes[i].rotation.y=.18*sin(PI*clear)
		book.get_child(i).rotation.z=(1. if i else -1.)*(.098+1.41*next)
	book.position=bunny-Vector3(.221*gather,0,0)+Vector3(-.115,.196,.253).lerp(Vector3(.309,.002,.21),next)
	book.rotation.z=-PI*.5*next

func _props(models:Array,phase:String,u:float,clock:float,run:bool,recoil:float,open:float)->void:
	var launch:=smoothstep(.235,.46,u) if phase=="second" and run else 0.
	var fall:=smoothstep(.46,.634,u) if phase=="second" and run else 0.
	var slip:=smoothstep(.724,.956,u) if phase=="second" and run else 0.
	var home:=Vector3(-.62,.232,-.29)
	var top:=Vector3(-recoil,1.01,-.013)
	pillow.position=home.lerp(top,launch).lerp(home,slip)
	pillow.position.y+=.363*(launch-fall)+.043*_bump(u,.672,.039)*fall
	pillow.position.z-=.36*sin(PI*slip)
	pillow.rotation=Vector3(1.07*(launch-slip),0,-.25+.23*(launch-slip)+TAU*launch)
	var spread:=smoothstep(.34,.98,u) if phase=="group" else float(phase=="finish")
	var tug:=smoothstep(.1,.73,u) if phase=="finish" else 0.
	var start:Vector3=models[1].parts.right_hand.global_position-global_position
	var path:=PackedVector3Array()
	for i in 97:
		var f:=i/96.
		var held:=start+Vector3(-.41*f,-.063*sin(PI*f),.071)
		var folded:=Vector3(-.64+.317*cos(TAU*1.5*f),.095-.054*f,-.23+.395*f)
		var laid:=Vector3(1.42-(2.29+.34*tug)*f,.137+.024*cos(4.*PI*f),.299+.568*smoothstep(.064,.45,f))
		var pos:=held.lerp(folded,open).lerp(laid,spread)
		pos.y+=.343*sin(PI*spread)*sin(PI*f)
		path.append(pos)
	blanket.knit(path,lerpf(.114,.191,spread),clock)
