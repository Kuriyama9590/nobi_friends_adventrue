extends RefCounted
## 书里的蓝拖鞋从小屋一路跟到北口。桌面大特写使用同一本书，只有翻过的那张纸会弯。
const B=preload("res://snow_street/bear_book.gd")
const E=preload("res://snow_street/tale_errands.gd")
const Talk=preload("res://snow_street/conversation.gd")
const P=preload("res://snow_street/tale_presents.gd")
const M=preload("res://snow_street/tale_market.gd")
const F=preload("res://snow_street/tale_feast.gd")
const BENCH:=.417

static func _sit(s,i:int,x:float,z:float,yaw:float,face:String,nod:=.0,tilt:=.0,turn:=.0)->Node3D:
	var motion:Vector2=s.reply_motion(i)
	var origin:Vector3=s.base+Vector3(x,BENCH,z)
	return P._actor_at(s,i,origin.x,origin.z,origin.y,yaw,face,F._sit_pose(i,false),nod+motion.x,tilt+motion.y,turn)

static func _bench(s)->void:
	var seat:Node3D=s.props.item(s.art,"seat","drum_bench")
	if not seat.get_child_count():
		for sign_n in [-1,1]:
			var u:float=sign_n*1.32
			for f in [-1,1]:
				P._box(s.art,seat,Vector3(u,.177,.131*f),Vector3(.063,.368,.068),"3b524a",Vector3(.26*f,0,0))
				P._box(s.art,seat,Vector3(u,.025,.174*f),Vector3(.086,.048,.081),"b08a52")
			P._box(s.art,seat,Vector3(u,.342,0.),Vector3(.089,.052,.482),"35473e")
			P._box(s.art,seat,Vector3(u,.506,.179),Vector3(.054,.671,.053),"304a45",Vector3(.111,.0,.0))
		P._box(s.art,seat,Vector3(.0,.198,.0),Vector3(2.678,.055,.054),"36524a")
		for i in 4:
			var color:="a74e39" if i%2 else "b25737"
			P._box(s.art,seat,Vector3(0.,.395,(i-1.5)*.128),Vector3(3.371,.044,.118),color)
			P._box(s.art,seat,Vector3(.0,.409,(i-1.5)*.128-.059),Vector3(3.37,.013,.003),"e99156")
		for i in 3:
			var pos:=Vector3(.0,.532+.13*i,.234+.016*i)
			P._box(s.art,seat,pos,Vector3(3.37,.113,.057),"a54a36" if i%2 else "b35737",Vector3(.111,0.,0.))
			P._box(s.art,seat,pos+Vector3(.0,.043,-.031),Vector3(3.37,.007,.004),"e48345")
			for j in [-1,1]:
				P._cyl(s.art,seat,pos+Vector3(j*1.322,.0,-.031),.011,.012,.009,"dbb475",Vector3(PI*.5,.0,.0))
		P._box(s.art,seat,Vector3(.0,.854,.266),Vector3(3.385,.022,.075),"e3eaff")
		for j in [-1.,1.]:
			s.props.bead(seat,Vector3(1.487*j,.871,.255),Vector3(.39,.056,.093),"eef3ff")
	seat.global_position=s.base

# 按风掀纸角的镜头放在实际膝盖的高度。手心压在纸上，翻页时只让开右侧。
static func _over_page(s,at:Vector3,orientation:float,first:int,after:int,t:float,wind:=.0,lean:=.0)->void:
	var book:=E.volume(s,first,after,t,wind)
	P._put(book,at,Basis(Vector3.UP,orientation)*Basis(Vector3.RIGHT,.133)*Basis(Vector3.BACK,-.029),1.23)
	var pos:=Vector3(.012+.047*lean,.637-.042*lean,.161+.031*lean)
	s.aim_at(book.to_global(pos),book.to_global(Vector3(.048*lean,.056,.017-.026*lean)),34.)
	s.targets.append(book.to_global(Vector3(.122,.055,.008)))
	s.targets.append(book.global_position)
	for n in [-1,1]:
		var hand:=E.paw(s,"book"+str(n),"cda789" if n==-1 else "fffaf1")
		var lift:float=sin(PI*t)
		var move:float=0. if n<0 else lift
		var side:=Vector3(n*(.206+.015*move),.071+.027*move,.084+.026*move)
		P._put(hand,book.to_global(side),book.global_basis.orthonormalized()*Basis(Vector3.RIGHT,-1.393)*Basis(Vector3.BACK,.563*n),.702)
	if first==B.NIGHT:
		var paw:=E.paw(s,"carrot","86452d")
		var print_leaf:B=book.get_node("BearBook")
		var rest:=B.GRIP
		var release:=smoothstep(.483,.903,t)
		var tip:=print_leaf.thumb.lerp(rest,release)
		tip.z+=.032*sin(PI*release)
		P._put(paw,book.to_global(tip),book.global_basis.orthonormalized()*Basis(Vector3.RIGHT,-1.125),.413)

static func _evening(s)->void:
	s.place(4.39,4.4,2.69,1.13,.55,-.17)
	var n:int=s.line
	if s.current=="pages" and n==2:
		s.line_color="honey"
		_over_page(s,s.base+Vector3(.0,.693,.128),.194,B.HONEY,B.NIGHT,.0,.0,M._step(s,.209,1.541)*.41)
		return
	s.line_color="reading"
	s.aim_at(s.base+Vector3(.243,1.035,1.981),s.base+Vector3(-.034,.587,.064),39.)
	var right:=M._step(s,.096,.904) if n==1 else 1. if s.current=="book" else .0
	var listen:=M._beat(s,.29,.93,1.73,2.72)
	var ask:=M._beat(s,.08,.46,.89,1.68) if n==0 else M._beat(s,.59,1.13,1.58,2.46)
	var bi:=M._player(s,2,-.321,.032,.377,"smile" if n==0 or listen<.28 else "wink",.127-.087*listen,.028+.03*listen,.035+.228*listen)
	var yes:=M._player(s,4,.368-.105*right,.213,-.605,"grin" if right>.25 else "smile",-.044,-.039)
	var book:=E.volume(s,B.HONEY)
	var pos:Vector3=s.base+Vector3(-.142+.071*right,.214+.023*ask,.337+.009*right)
	P._put(book,pos,Basis(Vector3.UP,PI-.431-.113*right)*Basis(Vector3.RIGHT,.334+.11*ask),1.033)
	P._ik2(s,2,book.to_global(Vector3(.18,.026,.077)),book.to_global(Vector3(-.093,.021,.108)))
	P._ik1(s,4,-1,book.to_global(Vector3(-.187,.022,.139)))
	Talk.paw(yes,1,32.*ask,24.*ask,12.*ask)
	s.targets.append(pos)

static func _street(s)->void:
	s.place(-58.7,-39.511,3.445,1.972,.962,.172,true)
	var n:int=s.line
	var turn:=M._step(s,.118,1.262) if n==3 and s.hot=="" else 1. if n>3 else .0
	var wind:=.0 if s.low or n!=2 else .222+.119*sin(s.age*3.46)
	if n in [0,2,3,5,9]:
		s.line_color="slipper"
		var lean:=M._step(s,.031,1.365)*.67 if n==2 else M._step(s,.064,1.654) if n==9 else .0
		_over_page(s,s.base+Vector3(-.111,.694,-.198),-.149,B.NIGHT,B.MORNING,turn,wind,lean)
		return
	_bench(s)
	if n in [6,7,8]:
		s.line_color="toes"
		var warm:float=M._step(s,.121,1.098) if n==8 else .0
		s.aim_at(s.base+Vector3(-.64,1.247,-2.284),s.base+Vector3(-.764,.924,-.047),39.)
		var bi:=_sit(s,2,-.335-.016*warm,-.042+.046*warm,-2.494,"wink" if n==7 else "beam" if n==8 else "smile",.078,.081,-.13)
		var cat:=_sit(s,3,-1.191+.137*warm,-.097-.129*warm,2.499,"grin" if n==8 else "wow",-.083,-.055,.073)
		if n==8:
			var pose:Dictionary=bi.get_meta("mp_last_pose").duplicate()
			var slide:Vector3=bi.to_local(bi.parts.right_foot.global_position+Vector3(-.105,.026,-.145)*warm)
			var foot_pose:Transform3D=pose.right_foot
			foot_pose.origin=slide-Vector3(43.,10.,6.)
			pose.right_foot=foot_pose
			P._apply_pose(s,2,pose,"beam")
			var foot:Vector3=bi.parts.right_foot.global_position
			P._ik1(s,3,-1,P._paw(cat,-1).lerp(foot+Vector3(-.073,.057,-.028),warm))
		else:M._snap(s,cat,.089)
		return
	s.line_color="listening"
	s.aim_at(s.base+Vector3(.131,1.518,-2.917),s.base+Vector3(.029,.937,-.071),39.)
	var bi:=_sit(s,2,-.445,-.034,PI-.346,"smile",.134,.02,.065)
	var yes:=_sit(s,4,.277,-.038,PI+.512,"wow" if n==1 else "beam",-.094,-.039,.09)
	var no:=_sit(s,0,1.067,-.049,PI+.637,"wow" if n==4 else "smile",.066,-.066,.104)
	var book:=E.volume(s,B.NIGHT,B.MORNING,turn)
	P._put(book,s.base+Vector3(-.072,.596,-.266),Basis(Vector3.RIGHT,.224),1.163)
	P._ik1(s,2,-1,book.to_global(Vector3(-.177,.044,.087)))
	P._ik1(s,4,1,book.to_global(Vector3(.18,.047,.094)))
	if n==4:P._ik1(s,0,1,no.to_global(Vector3(55.,68.,39.)))
	s.targets.append(book.global_position)

static func paint(s)->void:
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	if s.current=="street":_street(s)
	else:_evening(s)
