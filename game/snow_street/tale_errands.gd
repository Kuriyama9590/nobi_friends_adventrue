extends RefCounted
## 从餐桌到采购。角色使用小屋里的原模型，提笔、拿菜和抱起 Yesbi 都按当帧的爪子定位。
const Talk=preload("res://snow_street/conversation.gd")
const P=preload("res://snow_street/tale_presents.gd")
const M=preload("res://snow_street/tale_market.gd")
const Book=preload("res://snow_street/bear_book.gd")
const F=preload("res://snow_street/tale_feast.gd")

# 纸张的正反面共用一件道具。开场、抽出碗底的纸、翻到猫咪那面分别逐笔多一些。
static func sheet(s,extra:bool,checks:=false,cat:=false,back:=false)->Node3D:
	var n:Node3D=s.props.item(s.art,"list","shopping_list")
	for key in ["Extra","Bowl","Kitty"]:
		var ink:MeshInstance3D=n.get_node(key)
		if ink.material_override is StandardMaterial3D:
			var mat:=ShaderMaterial.new()
			mat.shader=preload("res://snow_street/pencil_ink.gdshader")
			mat.set_shader_parameter("paper_ink",ink.material_override.albedo_texture)
			if key=="Kitty":mat.set_shader_parameter("drawing_range",Vector2(.503,.977))
			if key=="Bowl":mat.set_shader_parameter("drawing_range",Vector2(.047,.279))
			mat.render_priority=4
			ink.material_override=mat
		ink.set_instance_shader_parameter("written",1.)
	n.get_node("Extra").visible=extra
	n.get_node("Checks").visible=checks
	n.get_node("Kitty").visible=cat
	n.get_node("Back").visible=back
	n.get_node("Bowl").visible=cat and (s.line>14 or (s.line==14 and s.hot!="draw"))
	return n

# 原点为铅芯。拿在手上与真的落到纸上时共用同一支。
static func pencil(s)->Node3D:
	var pen:Node3D=s.props.item(s.art,"pencil","brass_pencil")
	if pen.get_child_count()==0:
		P._cyl(s.art,pen,Vector3(0.,.008,0.),.005,.001,.016,"49394b")
		P._cyl(s.art,pen,Vector3(0.,.03,0.),.015,.005,.028,"ffcb83")
		var rod:=P._cyl(s.art,pen,Vector3(0.,.151,0.),.015,.015,.214,"e9a027")
		rod.mesh.radial_segments=6
		for i in 3:
			var a:=TAU*i/3.
			P._cyl(s.art,pen,Vector3(.014*sin(a),.15,.014*cos(a)),.0019,.0019,.208,"ffd66e")
		P._cyl(s.art,pen,Vector3(0.,.279,0.),.014,.015,.04,"df7564")
		for i in 4:P._cyl(s.art,pen,Vector3(0.,.249+.006*i,0.),.016,.016,.006,"b18b5f" if i%2 else "fcd692")
	return pen

static func hold_pen(s,m:Node3D,h:int,ang:float)->void:
	var b:=m.global_basis.orthonormalized()*Basis(Vector3.BACK,ang)*Basis(Vector3.RIGHT,.16)
	P._put(pencil(s),P._paw(m,h)-b.y*.113+m.global_basis.orthonormalized().z*.04,b,1.18)

static func volume(s,from:int,to:=-1,t:=.0,wind:=.0)->Node3D:
	var root:Node3D=s.props.item(s.art,"volume","bear_in_blue")
	if not root.has_node("BearBook"):Book.new().bind(root,from)
	root.get_node("BearBook").display(from,to,t,wind)
	return root

static func _read(s,m:Node3D,close:float)->void:
	var root:=volume(s,Book.NIGHT)
	var b:=m.global_basis.orthonormalized()
	var settle:=M._step(s,.16,.98) if s.line==5 else 0.
	var startle:=M._beat(s,.05,.3,.46,.96) if s.line==1 else 0.
	var p:=m.position+b*Vector3(.014*startle,.175+.011*close+.048*startle-.053*settle,.322-.034*close+.037*settle)
	var frame:=b*Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,.243+.075*close+.127*startle-.211*settle)*Basis(Vector3.BACK,-.074*startle)
	P._put(root,p,frame,1.111)
	P._ik2(s,0,root.to_global(Vector3(.168,.031,.093)),root.to_global(Vector3(-.168,.031,.093)))
	s.targets.append(p)

static func _seat(s,i:int,yaw:float,face:String,nod:=.0,tilt:=.0,turn:=.0)->Node3D:
	# 围着同一张纸说话时，Bibi 坐右侧，Banban 在前排捧着纸，两次反打不换座。
	var p:Vector3=F._seat_pos(3 if i==2 else 2 if i==3 else i)
	return P._actor_at(s,i,p.x,p.z,p.y,yaw,face,F._sit_pose(i,false),nod+s.reply_motion(i).x,tilt,turn)

static func _paper(s)->void:
	var n:int=s.line
	s.place(7.72,6.46,3.5,2.31,1.)
	var look:=M._step(s,.08,.68) if n==1 else 0.
	var set_down:=M._step(s,.1,1.03) if n==5 else 0.
	var call:bool=n in [2,4,6] or (n==0 and s.hot=="")
	if n==0 and not call:
		s.line_color="hello"
		s.aim_at(Vector3(6.53,3.68,10.21),Vector3(7.72,1.362,6.47),34.)
	elif call:
		s.line_color="calling"
		s.aim_at(Vector3(7.028,1.949,8.363),Vector3(8.518,1.393,6.41),39.)
	elif n==3:
		s.line_color="where"
	else:
		s.line_color="reading"
		s.aim_at(Vector3(7.618,1.948,7.962),Vector3(7.118,1.506,6.081),43.)
	if n==3:
		# 视线落到书上，避免从 Nobi 的脑袋后穿过去。
		var book:=volume(s,Book.NIGHT)
		P._put(book,Vector3(7.281,1.181,6.361),Basis(Vector3.UP,-1.898)*Basis(Vector3.RIGHT,.131),1.112)
		s.aim_at(book.to_global(Vector3(.0,.646,.154)),book.to_global(Vector3(.0,.057,.018)),34.)
		for sign_n in [-1,1]:
			var palm:=paw(s,"sofa"+str(sign_n),"fcf5f1")
			var search:=M._beat(s,.25,1.,1.47,2.6) if sign_n>0 else 0.
			var trace:=M._beat(s,.83,1.44,1.7,2.4) if sign_n>0 else 0.
			P._put(palm,book.to_global(Vector3(sign_n*.196-.085*search-.037*trace,.082+.012*search,.089-.05*search-.052*trace)),book.global_basis.orthonormalized()*Basis(Vector3.RIGHT,-1.192)*Basis(Vector3.BACK,-sign_n*.76),.81)
		s.targets.append(book.global_position)
	elif not call:
		var m:=_seat(s,0,.387+.538*look,"wow" if n==1 else "shy" if n==5 else "smile",.16-.213*look-.128*set_down,.075*look-.04*set_down,-.158*look)
		_read(s,m,.015+.91*look+.381*set_down)
	if call or n==0:
		var show:=M._step(s,.06,.71) if n==2 else 1.
		# Bibi 举起铅笔，停在半空，等埋在书里的 Nobi 抬头。
		var point:=M._beat(s,.06,.5,.76 if n==0 else 1.36,1.64 if n==0 else 2.05)
		var beckon:=M._beat(s,.64,1.06,1.27,1.85) if n!=4 else .0
		var bi:=_seat(s,2,-.794 if n==0 and not call else -.81,"wink" if n==4 and point>.45 else "smile",.034-.076*point,.014+.027*point,.155-.148*point)
		P._ik1(s,2,1,bi.to_global(Vector3(53.,42.+5.*show+13.*point,47.+12.*point)))
		hold_pen(s,bi,1,-.8-.533*show+.77*point-.184*beckon)
		Talk.paw(bi,-1,15.*beckon,26.*beckon,17.*beckon)
		if n==0 and not call:
			var cat:=_seat(s,3,-.756,"smile",.047,.034)
			_hold_note(s,3,cat,false,-.054)
			_seat(s,1,-.4,"smile",.035,-.053)
			var yes:=_seat(s,4,.42,"smile",-.097,.066)
			var want:=M._beat(s,.23,.79,1.3,2.09)
			Talk.paw(yes,1,11.*want,16.*want,7.*want)

static func _hold_note(s,i:int,m:Node3D,extra:bool,angle:=.0)->Node3D:
	var scale_n:=.505 if i==3 else .62
	var b:=m.global_basis.orthonormalized()*Basis(Vector3.RIGHT,-.45)*Basis(Vector3.BACK,angle)
	var lift:=M._beat(s,.08,.58,1.1,1.9) if s.current=="menu" and i==s.speaker else 0.
	b=b*Basis(Vector3.RIGHT,.23*lift)*Basis(Vector3.BACK,-.117*lift)
	var p:=m.to_global(Vector3(-4.*lift,39.+10.*lift,55.+2.*lift))
	var note:=sheet(s,extra)
	P._put(note,p,b,scale_n)
	P._ik2(s,i,note.to_global(Vector3(-.249,-.092,.014)),note.to_global(Vector3(.249,-.092,.014)))
	s.targets.append(p)
	return note

# 保持画面朝向不变，小朋友点完铅笔就能看见空白处多出一行。
static func paw(s,key:String,fur:String)->Node3D:
	var hand:Node3D=s.props.item(s.art,"paper_paw","note_paw_"+fur+key)
	if not hand.get_child_count():
		var round_paw:=SphereMesh.new()
		round_paw.radial_segments=36
		round_paw.rings=22
		var body:MeshInstance3D=s.art.mesh_at(hand,round_paw,Vector3.ZERO,Vector3(.122,.138,.114),fur)
		var cloth:=ShaderMaterial.new()
		cloth.shader=preload("res://snow_street/reading_paw.gdshader")
		body.material_override=cloth
		body.set_instance_shader_parameter("tint",Color(fur))
	return hand

static func close_note(s,at:Vector3,angle:float,extra:bool,checks:bool,cat:bool,writing:float,back:=false,sketch:="",draw:=1.,fur:="e6dedc")->Node3D:
	var front:=Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,-1.089)*Basis(Vector3.BACK,-.074)
	var note:=sheet(s,extra,checks,cat,back)
	P._put(note,at,front*Basis(Vector3.UP,PI if back else 0.),.92)
	s.aim_at(at+front*Vector3(.021,.069,1.196),at+front.y*(-.031 if extra else -.014),39.)
	s.targets.append(at)
	var nib:=Vector3(.197,-.188,.018)
	if s.current=="menu" and s.line in [1,4,7] and writing<0.:
		var hover:=M._beat(s,.07,.57,1.16 if s.line==1 else 1.69,1.84 if s.line==1 else 2.5)
		var trace:=M._beat(s,.5,.93,1.07,1.54)
		var focus:=Vector3(-.117,.135,.035) if s.line==1 else Vector3(-.155,-.008,.033) if s.line==4 else Vector3(.092,-.185,.034)
		nib=nib.lerp(focus,hover)+Vector3(.075*trace,.014*trace,.048*sin(PI*hover))
	if writing>=0.:
		var u:=clampf(writing/.806,0.,1.)
		nib=Vector3(lerpf(-.18,.182,u),-.17+.014*sin(u*TAU*6.),.015)
		if writing>=.81:
			var rule:float=clampf((writing-(.91 if writing>=.91 else .81))*11.,0.,1.)
			nib=Vector3(lerpf(.089,.179,rule),-.221 if writing>.91 else -.213,.016)
		note.get_node("Extra").set_instance_shader_parameter("written",writing)
	if sketch!="":
		note.get_node(sketch).set_instance_shader_parameter("written",draw)
		var t:=clampf(draw,.0,1.)
		nib=Vector3(lerpf(.002,.243,t),.196+.046*sin(t*29.),.017) if sketch=="Kitty" else Vector3(lerpf(-.231,-.113,t),-.078+.016*sin(t*14.),.017)
		nib+=Vector3(.021,.0,.026)*smoothstep(.96,1.,t)
	var tip:=at+front*nib
	var axis:=front*Basis(Vector3.BACK,-1.079)*Basis(Vector3.RIGHT,.477 if writing<0. else .688)
	P._put(pencil(s),tip,axis,.958)
	if s.hot=="write":
		for offset in [.0,.11,.22]:s.targets.append(tip+axis.y*offset)
	# 和透过星星看朋友同一视角，近镜只看见自己扶纸和握铅笔的爪子。
	for i in [-1,1]:
		var hand:=paw(s,"paper"+str(i),fur)
		var p:=at+front*Vector3(-.258,-.13,.026) if i<0 else tip+axis.y*.163-front.y*.048
		P._put(hand,p,front*Basis(Vector3.BACK,-.79 if i<0 else .623))
	return note

static func _menu(s)->void:
	var n:int=s.line
	var write:bool=s.hot=="write"
	var done:bool=n>6 or (n==6 and not write)
	s.place(7.72,6.46,3.19,2.,1.04)
	if n in [1,4,6,7]:
		s.line_color="pictures"
		var x:=M._step(s,.1,1.32) if done and n==6 else -1.
		close_note(s,Vector3(7.76,1.287,6.532),.0,done,false,false,x)
		return
	var all_five:bool=n>=8
	if all_five:
		s.line_color="family"
		if n in [8,10]:
			s.line_color="yesbi_bowl"
			s.aim_at(Vector3(6.574,3.311,9.885),Vector3(7.438,1.361,6.49),36.)
		elif n>=11:
			s.line_color="hat"
			s.aim_at(Vector3(6.873,2.635,9.519),Vector3(7.964,1.398,6.731),40.)
		else:s.aim_at(Vector3(6.58,3.573,10.018),Vector3(7.762,1.391,6.461),35.)
	elif n in [3,5]:
		s.line_color="pass"
		s.aim_at(Vector3(6.573,2.069,7.773),Vector3(8.327,1.438,6.047),42.)
	else:
		s.line_color="guess"
		s.aim_at(Vector3(6.683,3.345,9.948),Vector3(7.721,1.341,6.462),36.)
	var no:Node3D
	if n not in [3,5] and n<11:no=_seat(s,0,.932 if n<6 else .78,"grin" if n==2 else "smile",.044,.034)
	var cat:Node3D
	if n not in [3,5]:cat=_seat(s,3,-.765 if n<6 else -.628,"huffy" if n==2 else "grin" if n>9 else "beam",.044,.051)
	if n<3:
		_seat(s,1,-.402,"smile",.037,-.046)
		_seat(s,2,-.87,"smile",.071,-.033)
		_seat(s,4,.546,"smile",-.086,.03)
		_hold_note(s,3,cat,false,-.073)
		var guess:=M._beat(s,.37,.89,1.29,2.12)
		Talk.paw(no,1,15.*guess,32.*guess,22.*guess)
	else:
		var bo:=_seat(s,1,-.362,"beam" if n==3 else "smile",.023)
		var bi:Node3D
		if n<11:bi=_seat(s,2,-1.13 if n==5 else -.955 if n==9 else -.766,"wink" if n==5 else "smile",.055,-.022)
		if n<5:_hold_note(s,1,bo,false,.061)
		elif n==5:_hold_note(s,1,bo,false,-.092)
		elif n<11:_hold_note(s,0,no,done,-.056)
		if n==5:
			var pass_pen:=M._step(s,.97,1.72)
			P._ik1(s,2,1,bi.to_global(Vector3(45.-24.*pass_pen,41.+16.*pass_pen,43.+21.*pass_pen)))
			hold_pen(s,bi,1,-.65-.61*pass_pen)
		if all_five:
			if n<11:
				var fruit:=_seat(s,4,.18 if n in [8,10] else .78,"wow" if n==8 else "beam",-.073,.061)
				var count:=M._beat(s,.17,.57,1.35,2.13) if n!=9 else .0
				Talk.paw(fruit,1,25.*count,27.*count,16.*count)
			if n>9:P._ik1(s,3,1,cat.to_global(Vector3(59.,60.,13.)))


# 胡萝卜原稿的尖在原点，叶柄在 .5。桌上按根的重心滚，袋中让根尖落到袋底。
static func _carrot(s,handle:String,at:Vector3,b:Basis,size:float)->Node3D:
	var root:Node3D=s.props.item(s.art,"carrot",handle)
	root.get_child(0).transform=Transform3D.IDENTITY
	P._put(root,at-b.y*(.294*size),b,size)
	return root

static func tote(s,at:Vector3,yaw:float,size:float,full:int,roll:=.0)->Node3D:
	var bag:Node3D=s.props.item(s.art,"bag","produce_tote")
	var b:=Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,roll)
	P._put(bag,at,b,size)
	for i in full:
		var edge:=1. if i==0 else -1.
		# 叶梢可以向两侧散开，最粗一圈仍需收在提袋内沿。
		var q:=b*Basis(Vector3.BACK,-edge*.064)
		var h:=.644 if i==0 else .534
		var root:=_carrot(s,"root%d"%i,bag.to_global(Vector3(edge*.073,-.179,.0))+q.y*(h*.294),q,h)
		root.scale*=Vector3(.91,1.,.84)
	s.targets.append(at)
	return bag

static func _market(s)->void:
	var n:int=s.line
	var pick:bool=s.hot=="pick"
	var catch_it:bool=s.hot=="catch"
	var shelf:=Vector3(4.887,1.318,3.91)
	var roll_start:=Vector3(5.019,1.066,4.045)
	var roll_end:=Vector3(5.174,1.062,4.022)
	s.place(6.075,4.163,2.627,1.31,.582,-.071)
	if n==8:
		s.line_color="weigh"
		var pan:=Vector3(8.0415,1.548,4.55)
		s.aim_at(pan+Vector3(-.672,.535,1.302),pan+Vector3.UP*.124,45.)
		tote(s,pan+Vector3.UP*.179,.23,.87,2)
		return
	if n==0 or pick:
		s.line_color="choose"
		s.aim_at(Vector3(5.641,1.565,6.375),Vector3(5.408,.887,4.095),47.)
		M._player(s,0,-.33,-.232,-.747,"smile",-.135,-.033)
		var yes:=M._player(s,4,.179,.05,-.601,"grin",-.143,.065)
		var paper:=sheet(s,true)
		P._put(paper,yes.to_global(Vector3(0.,58.,49.)),Basis(Vector3.UP,-.741)*Basis(Vector3.RIGHT,-.48),.239)
		_carrot(s,"root0",shelf,Basis(Vector3.UP,.06)*Basis(Vector3.BACK,1.387),.644)
		s.targets.append(shelf)
		return
	if n<=4:
		s.line_color="show"
		var lift:float=M._step(s,.02,.774) if n==1 else 1.
		var flower:float=M._beat(s,.16,.74,1.32,2.071) if n==3 else 0.
		s.aim_at(Vector3(6.19,1.065,6.432),Vector3(6.132,.646,4.135),40.)
		# 先横着托起，再把粗的一头转向 Bobo。叶子从下巴底下过去。
		var show:=M._beat(s,.64,1.15,1.58,2.35) if n==1 else .0
		var explain:=M._beat(s,.24,.79,1.25,2.08) if n in [2,4] else .0
		var glance:=M._beat(s,.31,.89,1.43,2.06)
		var m:=M._player(s,0,-.386+.023*flower,-.035,.586,"grin" if n==1 else "wow" if n==3 else "smile",.085-.129*glance,.017-.058*flower,.165*glance)
		var mate:=M._player(s,1,.594,.0,-.682,"beam" if n in [2,4] else "smile",.096-.093*explain,-.042+.035*explain,-.14*glance)
		var p:=m.to_global(Vector3(4.+5.*show,29.+10.*lift+4.*flower,54.+3.*show))
		var b:=Basis(Vector3.UP,.34+.395*show+.209*flower)*Basis(Vector3.BACK,1.61-.174*lift+.159*show-.064*flower)*Basis(Vector3.UP,.673*show-.536*flower)
		var carrot:=_carrot(s,"root0",p+Vector3(.01,.018,.043),b,.644)
		P._ik2(s,0,carrot.to_global(Vector3(-.074,.442,-.059)),carrot.to_global(Vector3(-.062,.148,-.059)))
		s.targets.append(carrot.to_global(Vector3(0.,.36,.0)))
		var ang:=-.146-.24*explain
		var bag:=tote(s,mate.to_global(Vector3(-19.-6.*explain,30.+8.*explain,56.)),ang,.787,0,-.14*explain)
		P._ik2(s,1,bag.to_global(Vector3(-.08,.14,.067)),bag.to_global(Vector3(.08,.14,.067)))
		return
	# Bibi 喊了一声，镜头转向菜筐边缘。玩家不接就停在边上，不会倒计时或损失这根菜。
	if n==5 or catch_it or n==6 and s.age<1.45 and not s.low:
		s.line_color="tumbling"
		s.aim_at(Vector3(5.701,1.185,6.031),Vector3(5.69,.672,4.032),47.)
		var roll:=M._step(s,.089,1.256) if n==5 else 1.
		var u:float=M._step(s,.0,.588) if n==6 and not catch_it else .0
		var bo:=M._player(s,1,-.32,-.078,-1.037,"wow" if u<.87 else "beam",-.11+.208*u,-.04+.068*u)
		var warn:=M._beat(s,.06,.43,.93,1.69)
		var bi:=M._player(s,2,.559,-.253,-.918,"wow" if n==5 else "smile",-.076+.163*warn,-.067*warn,-.211*warn)
		Talk.paw(bi,-1,17.*warn,34.*warn,18.*warn)
		var bag:=tote(s,Vector3(5.414+.051*(1.-u),.226-.006*sin(u*PI),4.141),-.76,.803,1,-.049*sin(PI*u))
		P._ik2(s,1,bag.to_global(Vector3(-.07,.144,.065)),bag.to_global(Vector3(.067,.147,.072)))
		var q:=roll_start.lerp(roll_end,roll)
		var into:=bag.to_global(Vector3(-.078,.015,.0))
		var v:=q.lerp(into,u)
		v.y=lerpf(q.y,into.y,u*u)
		var b:=Basis(Vector3.UP,-1.433+.683*u)*Basis(Vector3.BACK,1.48-1.289*u)*Basis(Vector3.UP,1.34*roll+1.836*u)
		_carrot(s,"root1",v,b,.534)
		s.targets.append(v)
		return
	s.line_color="handle"
	s.aim_at(Vector3(6.116,.741,6.116),Vector3(6.107,.548,4.177),41.)
	var draw:=M._step(s,.077,.716) if n==7 else M._step(s,1.459,2.044)*.48
	var no:=M._player(s,0,-.423+.077*draw,.026,.207,"smile" if n==6 else "shy",.107-.05*draw,-.039,.653+.204*draw)
	var bo:=M._player(s,1,.36,0.,-.24,"grin" if n==7 else "smile",.078,.012,-.82)
	var bag:=tote(s,bo.to_global(Vector3(56.,35.,31.)),.047,.79,2)
	P._ik1(s,1,1,bag.to_global(Vector3(0.,.148,.07)))
	P._ik1(s,1,-1,s.base+Vector3(.069,.225+.031*draw,.136))
	var paw:=P._paw(bo,-1)
	P._ik1(s,0,1,paw+Vector3(-.099-.071*(1.-draw),.012-.017*draw,.011))
	var strip:Node3D=s.props.item(s.art,"cord","red_line")
	if not strip.get_child_count():
		for k in range(-3,4):
			var a:=.167*k
			s.props.bead(strip,Vector3(.059*sin(a),0.,.063*cos(a)),Vector3(.013,.007,.003),"cb8566")
	P._put(strip,paw,Basis(Vector3.BACK,.32))
	s.targets.append(paw)


static func _milk_in_paws(s,i:int,m:Node3D)->Node3D:
	var bottle:Node3D=s.props.item(s.art,"bottle","groceries_milk")
	var pos:=m.to_global(Vector3(.0,11.,54.))
	var b:=m.global_basis.orthonormalized()
	P._put(bottle,pos,b)
	P._ik2(s,i,bottle.to_global(Vector3(-.108,.123,-.031)),bottle.to_global(Vector3(.108,.172,-.031)))
	s.targets.append(pos+b.y*.151)
	return bottle

static func _flyer(s)->Node3D:
	var flyer:Node3D=s.props.item(s.art,"flyer","paper_flyer")
	P._put(flyer,Vector3(4.158,1.697,7.077),Basis(Vector3.UP,PI)*Basis(Vector3.BACK,-.033),1.067)
	s.targets.append(flyer.global_position)
	return flyer

static func _milk(s)->void:
	var n:int=s.line
	s.place(1.499,6.058,2.595,1.201,.675,.033,true)
	_flyer(s)
	if n==7:
		s.line_color="bottle"
		s.place(4.282,5.804,2.037,1.193,.613,.005)
		var cat:=M._player(s,3,-.353,.021,.558,"beam",.044)
		_milk_in_paws(s,3,cat)
		M._player(s,1,.478,-.036,-.678,"grin",.041,.045)
		return
	if n==0:
		s.line_color="doors"
		s.aim_at(Vector3(1.647,1.267,3.404),Vector3(1.706,.683,6.035),46.)
		var yes:=M._player(s,4,.758,-.285,-2.579,"wow",-.04,.086)
		var paper:=sheet(s,true)
		P._put(paper,yes.to_global(Vector3(0.,61.,57.)),Basis(Vector3.UP,-1.812)*Basis(Vector3.RIGHT,-.259),.296)
	else:
		s.line_color="catch"
		s.aim_at(Vector3(1.561,1.023,4.182),Vector3(1.516,.629,6.048),41.)
	var move:float=M._step(s,.08,1.096) if n==1 else 1. if n>1 else 0.
	var back:float=M._step(s,.03,.821) if n==3 else 1. if n>3 else 0.
	var tug:float=M._step(s,.031,.383) if n==5 else 1. if n>5 else 0.
	var catch_it:float=M._step(s,.193,.615) if n==4 else 1. if n>4 else .0
	var bounce:float=0. if s.low or n!=5 else M._beat(s,.03,.212,.22,.523)
	var bibi:=M._player(s,2,-.391+.197*catch_it-.154*tug,-.229+.221*back+.28*catch_it-.427*tug,
		2.307+.482*catch_it,"wink" if n==6 else "wow" if n==4 else "smile",.089,.049,-.88*catch_it)
	var ban:=M._player(s,3,.38+.062*back-.154*tug,-.155+.286*move+.213*back-.427*tug,
		-2.649-.317*back+.162*tug,"grin" if n<4 else "wow" if n==5 else "shy",-.094+.192*tug,.008+.109*bounce,.902*catch_it,"",.031*bounce)
	M._snap(s,ban,1.-.83*tug)
	if n>=4:
		# 伸到猫爪边再一起退开，另一只爪仍勾住相机。
		var l:=bibi.to_global(Vector3(-63.,43.+4.*bounce,23.))
		P._ik1(s,2,-1,P._paw(bibi,-1).lerp(l,catch_it))
		var sleeve:=P._paw(bibi,-1)+Vector3(.085,-.007,.007)
		P._ik1(s,3,1,P._paw(ban,1).lerp(sleeve,catch_it))
		var camera:Node3D=s.props.cached.fair_camera
		var free:=P._paw(ban,-1)
		var held:=free+ban.global_basis.orthonormalized()*Vector3(.078,.008,.014)
		camera.global_position=camera.global_position.lerp(held,catch_it)
	if n==5 and not s.low:
		var flash:=M._beat(s,.093,.173,.181,.322)
		if flash>.003:
			var camera:Node3D=s.props.cached.fair_camera
			var star:Node3D=s.props.item(s.art,"glint","flash_glint")
			if not star.get_child_count():
				for k in 4:s.props.bead(star,Vector3.ZERO,Vector3(.015,.22 if k%2==0 else .126,.008),"fff4cd",PI*.25*k)
				s.props.bead(star,Vector3.ZERO,Vector3(.066,.066,.061),"ffffff")
			P._put(star,camera.global_position+Vector3(.081,.072,-.127),Basis.IDENTITY,flash)

static func _poster(s)->void:
	var n:int=s.line
	s.place(4.181,6.333,2.077,1.352,.809,.0,true)
	_flyer(s)
	if n<=6:
		var small:bool=n<2
		s.line_color="date" if small else "drums"
		if n==0:
			s.line_color="peek"
			s.aim_at(Vector3(4.874,1.437,4.819),Vector3(4.389,1.406,6.832),43.)
		elif small:s.aim_at(Vector3(4.243,1.118,4.157),Vector3(4.515,.933,6.517),51.)
		else:s.aim_at(Vector3(4.188,1.165,3.971),Vector3(4.168,.934,6.437),52.)
		var peek:=M._step(s,.044,.896) if n==0 else 1.
		var slip:=M._beat(s,.13,.534,.818,1.33) if n==1 else 0.
		var bo:=M._player(s,1,.612,.107,-1.946-.094*peek,"wow" if n==1 else "beam",.038-.125*peek+.107*slip,.032-.025*slip,.146)
		# Yesbi 两脚踩在 Bobo 的耳冠上。跟着真正的头部转动，低头和回望时也有支撑。
		var cap:Vector3=bo.parts.head.to_global(Vector3(.0,83.1,2.+18.*slip))
		P._actor_at(s,4,cap.x,cap.z,cap.y,-1.685-.355*slip,"wow" if small else "grin" if n in [2,6] else "smile",{},-.051-.072*peek,.019+.054*slip)
		if n in [0,2,4,6]:P._ik1(s,4,1,s.art.models[4].to_global(Vector3(55.,112.,18.)))
		if not small:
			var cat:=M._player(s,3,-.643,.069,1.99,"beam" if n in [3,5] else "grin",-.174,.039)
			if n in [3,5]:P._ik1(s,3,-1,cat.to_global(Vector3(-57.,59.,25.)))
		return
	if n==7:
		s.line_color="tickle"
		s.aim_at(Vector3(4.743,.877,4.326),Vector3(4.235,.554,6.274),39.)
		var tick:=M._beat(s,.135,.571,.97,1.613)
		var no:=M._player(s,0,-.402,-.011,-1.276,"grin",.061,-.046+.081*tick,-.141)
		var bi:=M._player(s,2,.352,-.071,-2.175,"smile",.113,-.04)
		var note:=sheet(s,true,false,false,true)
		P._put(note,no.to_global(Vector3(-11.,42.,-56.)),Basis(Vector3.UP,-.914)*Basis(Vector3.RIGHT,.364)*Basis(Vector3.BACK,-.113),.504)
		var at:=note.to_global(Vector3(.084-.136*tick,.184,-.012))
		var p:=pencil(s)
		P._ik1(s,2,-1,at+Vector3(.243,-.021,-.074))
		var stroke:=P._paw(bi,-1)-at
		P._put(p,at,Basis(Quaternion(Vector3.UP,stroke.normalized())),clampf(stroke.length()/.207,.91,1.34))
		s.targets.append(at)
		return
	s.line_color="waiting"
	s.aim_at(Vector3(4.224,1.194,4.148),Vector3(4.186,.617,6.307),41.)
	var bo:=M._player(s,1,.482,.0,-2.532,"beam" if n==9 else "smile",.059,-.042)
	var no:=M._player(s,0,-.466,.015,2.218,"grin" if n==9 else "smile",.113,.036)
	var bag:=tote(s,no.to_global(Vector3(-29.,35.,51.)),2.95,.805,2)
	P._ik2(s,0,bag.to_global(Vector3(-.068,.137,.063)),bag.to_global(Vector3(.068,.137,.073)))
	_milk_in_paws(s,1,bo)

static func paint(s)->void:
	s.set_meta("mp_frame_id",Engine.get_process_frames())
	match s.current:
		"paper":_paper(s)
		"menu":_menu(s)
		"market":_market(s)
		"milk":_milk(s)
		"poster":_poster(s)
