extends RefCounted
## 午餐共用街上的餐桌、凳子和就座逻辑。纸、空碗和筷子只在说话的镜头里出现。
const Plates=preload("res://snow_street/terrace_lunch.scn")
const Shops=preload("res://snow_street/shop_plan.gd")
const P=preload("res://snow_street/tale_presents.gd")
const M=preload("res://snow_street/tale_market.gd")
const E=preload("res://snow_street/tale_errands.gd")
const F=preload("res://snow_street/tale_feast.gd")
const TOP:=.801
const CHAIR:=.45
const SMALL:=Vector3(.792,.811,.33)
const REST:=Vector3(1.214,.803,.015)

var plates:Node3D
var default_pot:Node3D

static func _p(x:float,y:float,z:float)->Vector3:
	return Vector3(Shops.TERRACE.x+x,y,Shops.TERRACE.y+z)

# 只给刚过完故事、仍然围坐的五只留菜。显示层的凳子偏移本身不写进存档；
# 读档先核实五个人都在这张桌旁，不能拿旧标记把人从街上拉回来。
func loaded(g)->void:
	var sim=g.sim
	if not sim.done.get("tale_terrace",false):return
	var valid:bool=sim.days.tale.key=="end" and not sim.manual and not sim.meeting and sim.open(Shops.cashier(Shops.DINER))
	for i in 5:
		var friend:Dictionary=sim.people[i]
		valid=valid and friend.zone==0 and friend.tasks.is_empty() and friend.p.distance_to(Shops.aisle(0,i))<=.04
	if not valid:
		sim.done.erase("tale_terrace")
		return
	g.art.table_zone=0
	for i in 5:g.art.diners[i]=sim.time-.42

# 中途起身、读档和自由逛街共用。离席以后还原原来的锅和餐具。
func sync(g)->void:
	var sim=g.sim
	var zone:int=sim.actor().zone
	var story=sim.days.tale
	var arrived:bool=zone==0 and g.art.table_zone==0 and not g.art.diners.is_empty()
	var ordering:bool=zone==0 and g.tale.guiding() and story.key in ["walk","lunch"] and not g.tale.moving
	var dining:bool=arrived and ordering and story.key=="lunch" and g.tale.wait_for==""
	var keep:bool=arrived and story.key=="end" and sim.done.get("tale_terrace",false)
	if not default_pot:default_pot=g.district.get_node("StreetSupper/Hotpot")
	default_pot.visible=not ordering and not keep
	g.art.meal.visible=not (dining or keep)
	if not (dining or keep):
		if plates:plates.hide()
		return
	if not plates:
		plates=Plates.instantiate()
		g.district.get_node("StreetSupper").add_child(plates)
		plates.position=_p(0.,0.,0.)
		plates.get_node("fried_rice").position=Vector3(-.635,TOP,-.016)
		plates.get_node("noodles").position=Vector3(.553,TOP,.003)
		plates.get_node("hotpot").position=Vector3(0.,TOP,0.)
	plates.show()
	if keep:
		for key in ["noodles","hotpot"]:
			plates.get_node(key).show()
			plates.get_node(key).position.y=TOP
	var small:Node3D=plates.get_node("noodle_cup")
	small.transform=Transform3D(Basis.IDENTITY,SMALL if dining else REST)
	small.get_node("Content").visible=dining


static func _pad(s,i:int,height:float)->void:
	if height<.017:return
	var pad:Node3D=s.props.item(s.art,"pad","seat_pad%d"%i)
	var p:Vector2=Shops.STOOLS[i]
	if not pad.get_child_count():
		var main:="29665d" if i==4 else "a45137"
		var edge:="357b68" if i==4 else "be6d48"
		P._cyl(s.art,pad,Vector3.UP*height*.5,.221,.236,height-.007,main)
		P._cyl(s.art,pad,Vector3.UP*(height-.033),.232,.234,.018,"ecc572")
		P._cyl(s.art,pad,Vector3.UP*(height-.015),.214,.231,.028,edge)
		if height>.185:P._cyl(s.art,pad,Vector3.UP*.053,.239,.24,.011,"f6d8a7")
	pad.global_position=_p(p.x,CHAIR,p.y)

static func _seat(s,i:int,yaw:float,face:String,nod:=.0,tilt:=.0,turn:=.0,side:=.0)->Node3D:
	var seat:Vector2=Shops.STOOLS[i]
	var lift:float=[.171,.171,.191,.212,.286][i]
	_pad(s,i,lift)
	var pos:=_p(seat.x+side,CHAIR+lift-.008,seat.y*.884)
	var hint:Vector2=s.reply_motion(i)
	return P._actor_at(s,i,pos.x,pos.z,pos.y,yaw,face,F._sit_pose(i,false),nod+hint.x,tilt+hint.y,turn)

static func _wide(s)->void:
	s.line_color="five"
	s.aim_at(_p(3.67,2.652,1.714),_p(.136,1.111,.076),46.)
	_seat(s,0,-.631,"grin",.081)
	_seat(s,1,.473,"beam",.032)
	_seat(s,2,2.32,"smile",.041)
	_seat(s,4,2.21,"grin",-.08)
	var cat:=_seat(s,3,-2.44,"smile",.117)
	M._snap(s,cat,.764)

static func _pair(s)->void:
	var n:int=s.line
	s.line_color="noodles"
	s.aim_at(_p(.587,1.188,-.743),_p(.616,1.063,.815),38.)
	var taste:bool=n in [1,2]
	var raise:float=M._step(s,.09,.852) if n==1 else 1. if n==2 else 0.
	var slurp:float=M._step(s,.188,.931) if n==2 else 0.
	var tilt:float=M._beat(s,.013,.38,.646,1.238) if n in [2,6,11] else 0.
	var yes:=_seat(s,4,3.019,"wow" if n in [1,5] else "beam" if n>5 else "smile",-.057+.062*raise,-.045,-.21,.211)
	var cat:=_seat(s,3,-2.712,
		"wow" if n in [1,6,11] else "grin" if n==2 else "huffy" if n==9 else "smile",.075+.091*tilt,-.046,.122,-.162)
	if n==0:M._snap(s,cat,1.-M._step(s,1.174,2.158))
	if taste:_offer(s,yes,cat,raise,slurp)
	if n in [10,11,12]:
		var mouth:=M._lips(s,cat,.0,-25.5)+Vector3(.0,.0,-.016)
		_whiskers(s,mouth,tilt)
	if n==5:P._ik1(s,4,-1,yes.to_global(Vector3(-64.,104.,24.)))
	if n==9:P._ik1(s,3,-1,cat.to_global(Vector3(-51.,59.,17.)))

# 细面不是一根固定长条。筷子升起时面条垂下，吃进嘴里时，两头先荡一下再缩短。
static func _thread(s,key:String,start:Vector3,end:Vector3,sag:Vector3,wide:float)->void:
	var root:Node3D=s.props.item(s.art,"thread",key)
	if not root.get_child_count():
		for i in 12:P._cyl(s.art,root,Vector3.ZERO,wide,wide,1.,"ffda7b" if i%3 else "ffe698")
	var prev:=start
	for k in 12:
		var t:=(k+1.)/12.
		var point:=start.lerp(end,t)+sag*(4.*t*(1.-t))
		var piece:Node3D=root.get_child(k)
		var v:=point-prev
		piece.visible=v.length_squared()>.0000001
		if piece.visible:
			P._put(piece,(prev+point)*.5,Basis(Quaternion(Vector3.UP,v.normalized())))
			piece.scale.y=v.length()+.0036
		prev=point

static func _whiskers(s,mouth:Vector3,lean:float)->void:
	for sign_n in [-1,1]:
		var side:=float(sign_n)
		var edge:=mouth+Vector3(side*(.102+.012*lean),-.041-.009*side,-.068)
		_thread(s,"whisker"+str(sign_n),mouth,edge,Vector3(.018*side,.021,-.045),.006)

static func _sticks(s,at:Vector3,tip:Vector3)->void:
	for i in [-1,1]:
		var n:Node3D=s.props.item(s.art,"chop","sticks"+str(i))
		if not n.get_child_count():
			P._cyl(s.art,n,Vector3.UP*.5,.009,.005,1.,"874836")
			P._cyl(s.art,n,Vector3.UP*.93,.0129,.0128,.021,"efb754")
			P._cyl(s.art,n,Vector3.UP*.837,.0129,.0127,.021,"f2c767")
		var v:=at-tip
		var axis:=Vector3.UP.slide(v.normalized()).normalized()*float(i)
		P._put(n,tip+.007*axis,Basis(Quaternion(Vector3.UP,(v+.016*axis).normalized())))
		n.scale.y=v.length()+.066

static func _offer(s,yes:Node3D,cat:Node3D,up:float,eaten:float)->void:
	var f:=up*(1.-smoothstep(.426,1.,eaten))
	P._ik1(s,4,-1,yes.to_global(Vector3(-42.-14.*f,59.+9.*f,46.)))
	var paw:=P._paw(yes,-1)
	var mouth:=M._lips(s,cat,.0,-24.)+Vector3(-.014,-.012,-.022)
	var tip:=_p(.547,.941,.124).lerp(mouth,f)+Vector3(.0,.073*sin(PI*f),.0)
	_sticks(s,paw,tip)
	if eaten<.529:
		for i in [-1,1]:
			var dir:=float(i)
			var edge:=tip+Vector3(.037*dir*f,-.141*f,-.038)*maxf(.0,1.-eaten*1.72)
			_thread(s,"hanging"+str(i),tip,edge,Vector3(.018*dir,-.025,.017*f),.0061)

func _little_bowl(s)->void:
	var n:int=s.line
	var cup:Node3D=plates.get_node("noodle_cup")
	if n==3 or s.hot=="note":
		var pull:float=M._step(s,.151,1.015) if n==3 else 1.
		var rest:=E.sheet(s,true,true)
		P._put(rest,_p(.79,.806,.326),Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,-PI*.5),.491)
		cup.position=SMALL+Vector3(.172*pull,.098*pull,.097*pull)
		s.line_color="under"
		s.aim_at(_p(.854,1.622,.963),_p(.864,.889,.369),40.)
		for sign_n in [-1,1]:
			var paw:=E.paw(s,"bowl"+str(sign_n),"ded7d2")
			P._put(paw,cup.global_position+Vector3(.123*sign_n,.043,.01),Basis(Vector3.RIGHT,-.722)*Basis(Vector3.BACK,-.52*sign_n),.86)
		s.targets.append(cup.global_position)
		return
	if n==4:
		s.line_color="checks"
		E.close_note(s,_p(.634,1.307,.038),PI,true,true,false,-1.,false,"",1.,"ded7d2")
		return
	if n in [5,6,7,9,11,12]:
		var cat:Node3D=s.art.models[3]
		var reach:=54.+5.*M._beat(s,.0,.348,.601,.987)
		P._ik2(s,3,cat.to_global(Vector3(-36.,47.,reach)),cat.to_global(Vector3(36.,47.,reach)))
		var middle:Vector3=(P._paw(cat,-1)+P._paw(cat,1))*.5
		var pos:=middle+cat.global_basis.orthonormalized()*Vector3(.0,-.046,.052)
		P._put(cup,pos,cat.global_basis.orthonormalized(),.939)
		s.targets.append(pos)
	else:cup.position=REST

static func _sketch(s)->void:
	var n:int=s.line
	if n==10:
		s.line_color="sketch"
		var stroke:=M._step(s,.2,1.887)
		E.close_note(s,_p(-.967,1.163,.351),.28,true,true,true,-1.,false,"Kitty",stroke,"c29c7c")
		return
	s.line_color="drawing"
	s.aim_at(_p(-1.46,1.329,-.983),_p(-1.113,1.153,.802),41.)
	var bi:=_seat(s,2,2.789,"smile",.136,.032,.141,.012)
	var cam:Node3D=s.props.item(s.art,"camera","lunch_camera")
	var lower:=M._step(s,.321,1.54)
	var y:=54.-16.*lower
	P._ik2(s,2,bi.to_global(Vector3(-29.,y,54.)),bi.to_global(Vector3(29.,y,54.)))
	var pos:Vector3=(P._paw(bi,-1)+P._paw(bi,1))*.5+bi.global_basis.orthonormalized()*Vector3(.0,.034,.003)
	P._put(cam,pos,bi.global_basis.orthonormalized()*Basis(Vector3.RIGHT,.197*lower),.829)

static func _share(s)->void:
	var n:int=s.line
	var close:float=M._step(s,.13,1.364) if n==16 else 1. if n==17 else 0.
	s.line_color="share"
	s.aim_at(_p(-.083,1.382,1.106),_p(.0,1.111,-.797),41.)
	var no:=_seat(s,0,-.445-.17*close,"grin" if n in [15,16] else "shy",.057-.061*close,-.044,.034,-.13-.104*close)
	var bo:=_seat(s,1,.493+.113*close,"beam" if n in [14,17] else "smile",.033,.029,-.018,.124+.11*close)
	var cup:Node3D=s.props.item(s.art,"soup","supper_refill")
	var show:float=M._step(s,.0,.61) if n==15 else 1. if n>15 else .0
	P._ik1(s,0,-1,no.to_global(Vector3(-24.-10.*close,36.+9.*show,53.-13.*close)))
	var hand:=P._paw(no,-1)
	var p:=hand+Vector3(-.105,.022,.06)
	P._put(cup,p,Basis.IDENTITY,.633)
	if n>=16:
		var red:bool=s.sim.done.get("tale_red_thread",false)
		var pad:Node3D=s.props.item(s.art,"handle_red" if red else "handle_blue","lunch_pad"+str(red))
		P._ik1(s,1,1,bo.to_global(Vector3(36.,37.,48.)))
		var corner:=P._paw(bo,1)
		var target:=p-Vector3(.043,.058,.002)
		var from:=corner+Vector3(.083,.011,.015)
		P._put(pad,from.lerp(target,close),Basis(Vector3.RIGHT,-PI*.5)*Basis(Vector3.BACK,-.229),.764)
	s.targets.append(p)

func paint(s)->void:
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	s.place(Shops.TERRACE.x,Shops.TERRACE.y,3.612,2.346,.823,.211)
	if not plates or not plates.visible:
		_wide(s)
		return
	var n:int=s.line
	var opening:bool=n==0 and not s.low
	for i in 2:
		var dish:Node3D=plates.get_node("noodles" if i==0 else "hotpot")
		var start:=.086+.34*i
		var land:=M._step(s,start,start+.41) if opening else 1.
		dish.visible=land>0.
		dish.position.y=TOP+.142*(1.-land)
	if opening and s.age<1.183:_wide(s)
	elif n in [3,4]:pass
	elif n in [8,10]:_sketch(s)
	elif n in [13,14] and (n==13 or s.hot=="draw"):
		s.line_color="cat"
		E.close_note(s,_p(.0,1.349,.187),.0,true,true,true,-1.)
	elif n==14 and s.hot=="" and s.age<1.51:
		s.line_color="cat"
		E.close_note(s,_p(.0,1.349,.187),.0,true,true,true,-1.,false,"Bowl",M._step(s,.024,.975),"fff9ec")
	elif n>=14:_share(s)
	else:_pair(s)
	_little_bowl(s)
	if s.line_color not in ["cat","checks","under"]:
		M._steam(s,_p(0.,.99,.0),.34,.82)

static func _write_order(s,cat:Node3D,yes:Node3D)->void:
	# Yesbi 扶住左边，纸背「25 日」朝镜头。两爪之间留出空白，避开胸前的铃铛。
	P._ik1(s,4,1,yes.to_global(Vector3(40.,77.,48.)))
	var paper:=E.sheet(s,true,false,false,true)
	var face:=Basis(Vector3.UP,.34)*Basis(Vector3.RIGHT,-.24)
	var center:=P._paw(yes,1)+face*Vector3(.135,.009,.0)
	P._put(paper,center,face*Basis(Vector3.UP,PI),.465)
	s.targets.append(center)

	# 每句从抬笔位出发，笔尖在纸背下半部运笔，笔杆经过当帧爪心前缘。
	var writing:bool=s.line in [7,8,10]
	var down:=M._beat(s,.06,.33,1.29,1.63) if writing and not s.low else float(writing)
	var stroke:=M._step(s,.33,1.29) if writing else 0.
	var row:float=.0 if s.line<8 else .042 if s.line<10 else .084
	var tip:=center+face*Vector3(.063+down*(-.027+.053*stroke),
		-.023-row+down*(.009*sin(stroke*TAU*3.)-.008),.001+.029*(1.-down))
	P._ik1(s,3,-1,cat.to_global(Vector3(-48.,41.-row*102.+2.*(1.-down),36.)))
	var grip:=P._paw(cat,-1)+Vector3(.0,.0,.045)
	var axis:=(grip-tip).normalized()
	P._put(E.pencil(s),tip,Basis(Quaternion(Vector3.UP,axis)),.94)

static func order(s)->void:
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	s.place(-.96,-45.506,4.936,2.276,.854,.278)
	var n:int=s.line
	var dash:=M._step(s,.096,1.263) if n==1 else (1. if n>1 else .0)
	var turn:=M._step(s,.088,.637) if n==3 else (1. if n>3 else .0)
	if n in [0,1,3,4]:
		if n==0:
			s.line_color="smell"
			s.aim_at(_p(1.068,2.294,2.624),_p(.0,.881,-1.852),42.)
			var bi:=M._player(s,2,.448,.025,-.39,"smile",-.021)
			P._ik1(s,2,1,bi.to_global(Vector3(71.,57.,27.)))
			M._player(s,3,1.351,.12,-.642,"grin",.006)
			M._player(s,4,-.043,.472,.312,"smile",-.053)
		else:
			s.line_color="cooking"
			s.aim_at(_p(-.897,1.116,.072),_p(-1.286,.657,-2.16),39.)
		var hurry:=sin(dash*PI*2.)*.022 if not s.low else 0.
		var bo:=M._step(s,.241,1.301) if n==4 else 0.
		var no:=M._player(s,0,-.57-.382*dash+.122*bo,.0+.14*dash,-.455+.829*turn,
			"smile" if n==0 else "wow" if n==1 else "grin",-.084,-.032+hurry,-.019+.039*turn,"",absf(hurry))
		var companion:=M._player(s,1,-1.833-.218*bo,-.134+.166*bo,.734-.842*bo,"beam" if n!=4 else "smile",.041,.028,.18)
		if n==1:
			var grab:=M._beat(s,.021,.354,1.376,2.364)
			P._ik1(s,0,1,no.to_global(Vector3(56.,43.+51.*grab,24.)))
		if n==4:
			P._ik1(s,1,1,companion.to_global(Vector3(37.,38.+17.*bo,47.)))
			var pay:Node3D=s.props.item(s.art,"coin","paying")
			if not pay.get_child_count():
				P._cyl(s.art,pay,Vector3.ZERO,.041,.041,.015,"bd681e")
				P._cyl(s.art,pay,Vector3.UP*.008,.035,.035,.006,"ffd96a")
				P._cyl(s.art,pay,Vector3.UP*.012,.014,.014,.006,"ec9429")
			P._put(pay,P._paw(companion,1)+Vector3(.043,.044,.031),Basis(Vector3.RIGHT,1.31))
	else:
		s.line_color="order"
		s.aim_at(_p(.845,1.073,-.486),_p(.718,.556,-2.185),42.)
		var protest:=M._beat(s,.066,.531,1.092,1.657) if n==5 else .0
		var draw:=M._step(s,.029,.798) if n==6 else (1. if n>6 else .0)
		var ready:=M._step(s,1.09,1.72) if n==5 else (1. if n>=6 else .0)
		var cat:=M._player(s,3,1.107,.0,lerpf(-1.031,-.16,ready),
			"wow" if n in [2,9] else "huffy" if n==5 else "grin",.083*draw-.093*protest,-.024+.062*protest,
			lerpf(-.031,-.42,ready)+.25*draw)
		var yes:=M._player(s,4,.418-.045*ready,.041,.514,"beam" if n not in [5,10] else "wow",-.084,.043)
		if n<6:
			for side in [-1,1]:P._ik1(s,3,side,cat.to_global(Vector3(side*73.,53.+24.*protest,19.)))
			return
		_write_order(s,cat,yes)
