extends Node3D
## 两次拥抱共用样角接触动作。第一次停在拍背，第二次才按玩家的选择变化。
const Eve=preload("res://snow_street/eve_dressing.gd")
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

func _ready()->void:
	blanket.opened=true
	add_child(blanket)
	add_child(pillow)
	add_child(book)
	var colors:={}
	Eve.place(pillow,"零点软枕",colors)
	Eve.place(book,"睡前小红书",colors)
	for i in 2:
		var shoe:=Eve.Library.colored(Eve.Props,"床前绿拖鞋",colors)
		add_child(shoe)
		shoes.append(shoe)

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
	var squeeze:=.0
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
				# 先收紧，再仰头吸气。「阿嚏」落在 .77 换句时，低头快、回弹轻。
				squeeze=smoothstep(.28,.46,u)*(1.-smoothstep(.83,.99,u))
				sniff=smoothstep(.52,.69,u)*(1.-smoothstep(.71,.769,u))
				sneeze=_bump(u,.773,.052)-.28*_bump(u,.843,.061)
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
			pose.head.origin.y-=6.*squeeze+2.*pat
			pose.body.origin.y-=3.*squeeze+pat
			if phase=="apart":pose.head.basis*=Basis(Vector3.BACK,.088*_bump(u,.11,.10))
			if phase=="ready":cel="grin"
		else:
			pose.left_foot.origin+=Vector3(-6.,0.,-12.)*brace
			pose.right_foot.origin.x+=6.*brace
			pose.head.basis*=Basis(Vector3.RIGHT,-.19*sniff+.23*sneeze)
			pose.head.origin.y+=10.*sniff-11.*sneeze
			pose.body.origin.y+=3.*sniff-5.*sneeze
			if sniff>.48:cel="blink"
			if sneeze>.22:cel="flinch"
			if phase=="second" and not run and not cheek and u>.81:cel="beam"
			if phase=="apart" and u>.56:cel="worry"
			if phase=="invite" or phase=="first":
				var spread:=open*(1.-smoothstep(.1,.96,tick))
				for sign_x in [-1.,1.]:
					var key:="left_hand" if sign_x<0. else "right_hand"
					pose[key].origin+=Vector3(-sign_x*(37.-34.*open),12.*spread,32.-25.*open)
		pose.head.origin.y-=11.*bump
		pose.body.origin.y-=7.*bump
		pose.head.basis*=Basis(Vector3.BACK,-.135*bump)
		# 贴合包络在原动作内外平滑起落，分开、ready 与群像段保持 Cuddle 原姿势。
		var close_w:=smoothstep(.33,1.23,tick)-smoothstep(3.55,4.65,tick)
		# 蓝毛衣一侧往镜头前半步，红裙一侧侧身迎上。身体贴近时两颗头仍有回转空间。
		if not cheek:
			pos+=Vector3(-.059,0.,-.144)*s*close_w
		pos=pos.lerp(Vector3(.519*s-.221,0,0),gather)
		yaw=lerpf(yaw,-.06*s,gather)
		if close_w>.0001:
			# 午夜机臂水平方位固定，换算到观众朝向系做对称回正，避免左右偏航一大一小。
			var to_view:=Basis(Vector3.UP,atan2(.12,2.85))
			if cheek:
				# 两手各自垂到身前，腰间留空。Nobi 先沿脸颊往下蹭，Bobo 晚半拍回应。
				var rub:=_bump(tick,2.15 if i==0 else 2.76,.43)
				var lift:=_bump(tick,2.76 if i==0 else 2.15,.43)
				var rest:=(smoothstep(.58,1.35,tick)-smoothstep(3.32,4.1,tick))*(1.-gather)
				pose.head.origin+=Vector3(-s*3.*rest,3.*lift-11.*rub,0.)
				pose.body.origin.y-=4.*rub
				if rest>.99:cel="shy" if rub>.45 else "beam"
				for h in [-1.,1.]:
					var key:="left_hand" if h<0. else "right_hand"
					pose[key].origin=pose[key].origin.lerp(Vector3(-h*24.,-13.,40.),rest)
			else:
				# 身体略向观众打开，减小抱姿里头部相对肩膀的扭角。
				var body_fwd:Vector3=to_view*(Basis(Vector3.UP,yaw)*Vector3(0,0,1))
				yaw-=atan2(body_fwd.x,body_fwd.z)*.235*close_w
				var lean:=Vector3(s*.164,-s*.021,-s*.008)*close_w*(1.-gather)
				pose.head.origin+=Basis(Vector3.UP,-yaw)*lean/UNIT
				# 一只手绕过腰侧，另一只从背面接住。保留 PawReach 的豆豆手活动范围。
				var wrap:=(smoothstep(.68,1.40,tick)-smoothstep(3.32,4.13,tick))*(1.-gather)
				for hand_side in [-1.,1.]:
					var h:float=hand_side
					var key:="left_hand" if h<0. else "right_hand"
					var inside:=h==s
					var touch:=Vector3(-h*38.,7.,39.)
					if inside:
						touch=Vector3(-h*67.,-9.,55.)
						# 首抱蓝袖跟着拍背抬落，再抱两手一高一低，不跟着喷嚏松开。
						if i==1:touch+=Vector3(-7.,17.,-5.)*pat
						touch.y+=(-4. if i==0 else 12.)*squeeze
					elif i==1:
						touch+=Vector3(1.,-8.,1.5)*pat
					pose[key].origin=pose[key].origin.lerp(touch,wrap)
			var head_fwd:Vector3=to_view*((Basis(Vector3.UP,yaw)*pose.head.basis)*Vector3(0,0,1))
			var face_yaw:float=atan2(head_fwd.x,head_fwd.z)
			var target_yaw:float=-s*deg_to_rad(34. if not cheek else 12.)
			pose.head.basis=Basis(Vector3.UP,(target_yaw-face_yaw)*close_w)*pose.head.basis
			# 限制屏幕侧滚（贴脸 3.5°、拥抱 4°），保留自然倾头而不过斜。
			# 水平机臂近似省略了俯角，给蹭脸和喷嚏低头时的投影留余量。
			var max_roll:=deg_to_rad(3.28 if cheek else 4.-.35*squeeze)
			var head_up:Vector3=(Basis(Vector3.UP,yaw)*pose.head.basis)*Vector3(0,1,0)
			var up_view:Vector3=to_view*head_up
			var screen_roll:float=atan2(up_view.x,up_view.y)
			if absf(screen_roll)>max_roll:
				var excess:float=(screen_roll-signf(screen_roll)*max_roll)*close_w
				var view_axis:Vector3=Vector3(-.12,0.,2.85).normalized()
				var axis_local:Vector3=(Basis(Vector3.UP,-yaw)*view_axis).normalized()
				pose.head.basis=Basis(axis_local,excess)*pose.head.basis
		for key in ["left_foot","right_foot"]:
			# 从拥抱的退步过渡到坐姿。两种位移不能相加，否则脚已经迈出，身体又在转身。
			var seated:=Transform3D(Basis(Vector3.RIGHT,.96),Vector3(0.,5.1,26.))
			pose[key]=pose[key].interpolate_with(seated,gather)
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
