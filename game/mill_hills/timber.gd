extends RefCounted
## 按局部墙面建模。左右山墙、后墙都跟着房屋转向，不改变地面轮廓。
const Frontage=preload("res://mill_hills/frontage.gd")
const TIMBER := Color("78462e")
const CAP := Color("ab6942")
const PALE := Color("e6c590")
const SLATE := Color("345956")
const BRICK := [Color("a5826a"),Color("b3a18c"),Color("c6a886"),Color("978071")]
const PANE := Color(.57,.72,.72,.28)
var k
var face: Vector3
var rot: Basis

func _p(x: float,y: float,z: float) -> Vector3:
	return face+rot*Vector3(x,y,z)

func _box(x: float,y: float,z: float,w: float,h: float,d: float,c: Color) -> void:
	k.box(_p(x,y,z),Vector3(w,h,d),c,rot)

func _frame(a: Vector2,b: Vector2,z: float,gauge: float,c: Color) -> void:
	var v:=b-a
	var m:=(a+b)*.5
	k.box(_p(m.x,m.y,z),Vector3(v.length(),gauge,.108),c,rot*Basis(Vector3.BACK,v.angle()))

func _window(x: float,y: float,paint: Color,shutters: bool) -> void:
	_box(x,y,.057,1.27,1.48,.132,TIMBER)
	_box(x,y,.13,1.07,1.27,.043,PANE)
	_box(x,y,.167,.069,1.32,.042,PALE)
	_box(x,y+.143,.167,1.14,.067,.042,PALE)
	_box(x,y-.739,.09,1.49,.104,.27,CAP)
	_box(x,y+.77,.082,1.4,.092,.21,TIMBER)
	_box(x,y-.694,.153,1.38,.034,.215,PALE)
	for s:float in [-1.,1.]:
		_frame(Vector2(x+s*.57,y+.72),Vector2(x+s*.61,y+.668),.153,.048,CAP)
	if shutters:
		for s:float in [-1.,1.]:
			_box(x+s*.837,y,.058,.35,1.39,.11,paint)
			for j in [-.45,.45]:_box(x+s*.837,y+j,.129,.35,.074,.047,paint.lightened(.28))

func _stonework(span: float,rows: int,skip_door: bool) -> void:
	var count:=ceili(span/.78)
	for row in rows:
		var half:=row%2
		for i in count+half:
			var x0:=maxf(0.,i-half*.5)*span/count-span*.5
			var x1:=minf(count,i+1.-half*.5)*span/count-span*.5
			if skip_door and x0<1. and x1> -1.:continue
			_box((x0+x1)*.5,row*.305+.116,.037,x1-x0-.018,.29,.13,BRICK[(i*7+row*3+i/3)%4])

func build(kit,h: Dictionary,front: Vector3,basis: Basis,height: float,rise: float,paint: Color,style) -> void:
	k=kit
	var w:float=h.size.x
	var d:float=h.size.y
	var mid:=front-basis.z*d*.5
	var mill:bool=h.id=="01"
	var tower:bool=h.id=="02"
	var shop:bool=h.id in ["L01","L02"]
	var cross_roof:bool=h.id=="L02"
	for side:int in [1,2,3]:
		rot=basis*Basis(Vector3.UP,PI*.5*side)
		var span:=d if side!=2 else w
		face=mid+rot.z*(w if side!=2 else d)*.5
		# 两店错开一米。只装饰各自外露的墙端，共墙不塞窗户。
		if shop and side==(1 if cross_roof else 3):
			var x:=span*.5-.5
			for j in 6:_box(x,.38+j*.5,.046,.71,.42,.105,paint.lightened(.08*(j%2)))
			_box(x,2.98,.09,.8,.21,.18,CAP)
			continue
		var gable:=side==2 if cross_roof else side!=2
		if style and style.form in ["纵","四坡","双","折","玻璃"]:gable=false
		var wheel_wall:=mill and side==1
		var bays:=3 if span>10.5 or (shop and side==2) else 2
		var pitch:=span/bays
		var stories:int=int(h.floors)
		_stonework(span,4 if mill or tower else (2 if shop or style.home else 1),false)
		_box(0,height-.073,.058,span,.193,.184,TIMBER)
		if stories>1:_box(0,3.18,.056,span,.185,.175,TIMBER)
		var feature:int=(style.variant+side)%bays if style else -1
		if style:
			# 货架与窗户分开占一跨，进深窄的住宅也不挤进墙角。
			if wheel_wall:feature=1
			var motif:int=(style.variant+side)%4
			if motif==0:
				_box(0,height-.314,.064,span,.19,.149,paint)
				for j in floori(span/.42):_box(-span*.5+.21+j*.42,height-.211,.126,.131,.301,.142,PALE)
			elif motif==1:
				for j in 3:_box(0,.27+j*.169,.077,span,.137,.151,paint.lightened(.051*j))
			else:
				var x:float=(span*.5-.271)*(1. if motif==2 else -1.)
				_box(x,height*.5,.123,.099,height,.136,SLATE)
				for y in [.63,height-.62]:_box(x,y,.127,.163,.108,.166,CAP)
		for j in bays:
			var x:float=(j-(bays-1)*.5)*pitch
			if j>0:_box(x-pitch*.5,height*.5,.04,.154,height,.172,TIMBER)
			if shop:
				_workbench(x,paint,cross_roof,side==2,j)
			elif not (wheel_wall and j==1):
				var y0:=1.81 if mill or tower else 1.61
				if j==feature:
					var tint:Color=paint.darkened(.27)
					if (style.variant+side)%3==0:
						_box(x,y0,.015,2.02,1.91,.054,tint)
						for sign_x:float in [-1.,1.]:_box(x+sign_x*.996,y0,.079,.085,1.98,.13,CAP)
					_box(x,y0+.993,.108,2.107,.12,.22,CAP)
					style.fittings.mount(k,_p(x,y0,0),rot,style.items[side],paint)
				else:
					var frame_type:int=(style.variant+side+j)%4
					if frame_type==0:
						var p:=_p(x,y0,.126)
						k.cylinder(p,p+rot.z*.076,.802,TIMBER,18)
						k.cylinder(p+rot.z*.077,p+rot.z*.104,.678,PANE,18)
						for n in 3:
							var v:=Vector2.RIGHT.rotated(n*PI/3.)*.674
							_frame(Vector2(x,y0)-v,Vector2(x,y0)+v,.246,.06,PALE)
					else:
						_window(x,y0,paint,pitch>2.51 and frame_type!=1)
					if frame_type==1:
						k.box(_p(x,y0+.862,.175),Vector3(1.871,.122,.398),paint,rot*Basis(Vector3.RIGHT,.28))
					if frame_type in [0,2] and not mill:
						_box(x,y0-.756,.146,1.762,.266,.291,CAP)
						for n in 6:
							var bud:=_p(x+(n-2.5)*.262,y0-.593,.188)
							Frontage.bloom(k,bud,rot,n+side,PALE if (n+side)%2 else paint.lightened(.23))
				if stories>1:
					_window(x,y0+2.72,paint,(style.variant+side+j)%2==0)
					if j==feature and not tower:_railing(x,y0+2.72,paint)
			for sign_x:float in [-1.,1.]:
				var outside:=x+sign_x*(pitch*.5-.066)
				_frame(Vector2(outside,height-.95),Vector2(outside-sign_x*.76,height-.12),.05,.125,CAP)
		if shop:_cornice(span,paint,cross_roof)
		if tower:
			_box(0,5.59,.06,span,.2,.21,TIMBER)
			for x in [-2.9,0.,2.9]:_window(x,7.36,SLATE,true)
		elif gable:
			# 封檐板稍突出本体，榫架随坡面收高。
			_box(0,height,.16,span+.29,.205,.174,TIMBER)
			_box(0,height+rise*.5,.165,.145,rise,.15,TIMBER)
			for s:float in [-1.,1.]:
				var end:=Vector2(s*(span*.5+.16),height)
				_frame(end,Vector2(0,height+rise),.198,.184,TIMBER)
				_frame(Vector2(s*span*.28,height),Vector2(0,height+rise*.78),.166,.113,CAP)
				_box(s*span*.21,height+rise*.29,.163,.119,rise*.58,.12,TIMBER)
			if rise>1.94 or shop:
				var p:=_p(0,height+rise*.41,.23)
				k.cylinder(p,p+rot.z*.087,.53,TIMBER,18)
				k.cylinder(p+rot.z*.09,p+rot.z*.12,.419,PANE,18)
				_box(0,height+rise*.41,.37,.06,.85,.082,PALE)
				_box(0,height+rise*.41,.37,.85,.06,.082,PALE)
		if wheel_wall:
			# 中跨不设开窗，轮轴上方用交叉木撑承接山墙。
			for s:float in [-1.,1.]:
				_frame(Vector2(s*1.98,3.24),Vector2(-s*1.98,height-.1),.105,.18,TIMBER)
	rot=basis
	face=front
	_stonework(w,2 if mill or tower or (style and style.home) else 1,true)
	if shop:_roof_details(paint,cross_roof)
	if mill:_mill_front()

func _railing(x:float,y:float,tint:Color) -> void:
	_box(x,y-.734,.198,1.976,.112,.449,TIMBER)
	_box(x,y-.272,.372,1.992,.085,.092,tint)
	for j in 8:_box(x+(j-3.5)*.256,y-.521,.371,.058,.462,.072,CAP)

# 玩具铺晒彩漆，甜品店晾香草。后墙中跨改成带插销的备货板窗。
func _workbench(x:float,paint:Color,toys:bool,rear:bool,index:int) -> void:
	if rear and index==1:
		_box(x,1.96,.08,2.05,1.76,.16,TIMBER)
		for i in 8:_box(x+(i-3.5)*.233,1.96,.175,.218,1.53,.08,paint.lightened(.076*(i%3)))
		for s:float in [-1.,1.]:
			_frame(Vector2(x+s*.89,1.34),Vector2(x+s*.08,2.55),.235,.105,PALE)
			_box(x,1.96+s*.66,.258,1.89,.116,.077,CAP)
		_box(x,1.94,.292,.56,.12,.09,SLATE)
		_box(x,1.06,.136,2.26,.15,.328,CAP)
		if toys:
			_box(x,3.07,.308,.15,.18,.797,TIMBER)
			k.cylinder(_p(x-.1,2.91,.538),_p(x+.1,2.91,.538),.17,PALE)
			for s:float in [-1.,1.]:k.beam(_p(x,2.93,.53+s*.12),_p(x,2.32,.53+s*.12),.034,.034,SLATE)
		else:
			for i in 9:
				k.box(_p(x+(i-4)*.251,2.97,.369),Vector3(.252,.105,.77),PALE if i%2 else paint,rot*Basis(Vector3.RIGHT,.25))
		return
	elif not rear and toys and index==0:
		# 木工坊西墙的传动轮组。
		_box(x,1.95,.09,2.43,1.84,.119,SLATE)
		_gear(x-.361,2.05,.694,Color("e9a849"))
		_gear(x+.62,1.62,.416,Color("bd5436"))
		return
	else:
		_window(x,2.03,paint,index!=0 or not rear)
	_box(x,1.14,.17,2.1,.138,.36,TIMBER)
	for s:float in [-1.,1.]:
		_box(x+s*.78,.975,.117,.119,.276,.203,CAP)
	for j in (3 if index==0 else 5):
		var p:=_p(x+(j-2)*.347,1.21,.2)
		if toys:
			var hue:Color=[Color("ba493a"),PALE,Color("45857e"),Color("dfa132"),paint][j]
			k.cylinder(p,p+Vector3.UP*(.24+.064*(j%3)),.126,hue,10)
			k.cylinder(p+Vector3.UP*.04,p+Vector3.UP*.075,.132,PALE,10)
		else:
			if rear and index==0:
				k.cylinder(p,p+Vector3.UP*.32,.133,Color("9e3940"),10)
				k.cylinder(p+Vector3.UP*.32,p+Vector3.UP*.39,.149,PALE,10)
				continue
			k.cylinder(p,p+Vector3.UP*.165,.088,Color("ae5938"),9,.141)
			Frontage.bloom(k,p+Vector3.UP*.195,rot,j,PALE if j%2 else paint.lightened(.14))

func _gear(x:float,y:float,r:float,paint:Color) -> void:
	var hub:=_p(x,y,.265)
	for i in 12:
		var a:=TAU*i/12.
		k.box(hub+rot*Vector3(cos(a),sin(a),0)*r*.9,Vector3(.28*r,.26*r,.14),CAP,rot*Basis(Vector3.BACK,a))
	for ring in [[.87,.09,CAP],[.73,.14,PALE],[.58,.19,paint],[.21,.24,PALE]]:
		k.cylinder(hub,hub+rot.z*ring[1],r*ring[0],ring[2],24)

func _skylight(center:Vector3,slope:Basis) -> void:
	k.box(center,Vector3(1.71,.106,1.53),TIMBER,slope)
	k.box(center+slope.y*.065,Vector3(1.56,.044,1.36),PANE,slope)
	for i in [-1.,1.]:
		k.box(center+slope.y*.107+slope.x*i*.265,Vector3(.051,.08,1.42),PALE,slope)
	k.box(center+slope.y*.106,Vector3(1.58,.072,.061),PALE,slope)

func _cornice(span:float,paint:Color,toys:bool) -> void:
	_box(0,3.14,.11,span,.16,.21,paint)
	var n:=ceili(span/.47)
	for i in n:
		var x:=(float(i)+.5)*span/n-span*.5
		if toys:
			_box(x,3.314,.147,.17,.22,.25,PALE)
		else:
			k.cylinder(_p(x,3.14,.145),_p(x,3.14,.22),span/n*.49,PALE,12)

func _roof_details(paint:Color,toys:bool) -> void:
	var x:float=-2.9 if toys else 2.78
	_box(x,.73,.892,2.61,.147,.27,CAP)
	for j in 9:_box(x+(j-4)*.273,.465,.855,.247,.38,.091,paint.lightened(.11*(j%2)))
	_box(x,2.52,.885,2.69,.175,.235,paint)
	if toys:
		# 朝街的山墙。彩旗、圆形齿轮和屋脊的风向标从不同方向可见。
		for s:float in [-1.,1.]:
			_frame(Vector2(4.44*s,3.53),Vector2(0,6.74),.234,.176,TIMBER)
			_frame(Vector2(3.71*s,3.63),Vector2(0,6.32),.252,.085,PALE)
			_box(s*1.59,4.146,.207,.124,1.21,.102,CAP)
		for i in 17:
			var u:=(i-8)*.47
			var y:=3.75+.019*u*u
			k.tri(_p(u-.22,y,.34),_p(u,y-.37,.355),_p(u+.22,y,.34),[paint,PALE,Color("c94735"),Color("e8ad38")][i%4])
		_gear(0,4.81,.84,paint)
		for s:float in [-1.,1.]:
			_skylight(_p(2.16*s,5.243,-3.5+s),rot*Basis(Vector3.BACK,-s*atan2(3.23,4.52)))
		var pole:=_p(0,6.67,-2.28)
		k.cylinder(pole,pole+Vector3.UP*1.31,.055,TIMBER)
		k.ball(pole+Vector3.UP*1.31,Vector3.ONE*.124,PALE,10)
		k.tri(pole+Vector3.UP*1.21,pole+rot.x*1.13+Vector3.UP*.98,pole+Vector3.UP*.69,Color("d74632"))
	else:
		_cornice(8.97,paint,false)
		for s:float in [-1.,1.]:
			_skylight(_p(1.52*s,4.54,-3.5+1.77*s),rot*Basis(Vector3.RIGHT,s*atan2(1.89,3.68)))
		# 甜品柜上方的樱桃和两片叶子。
		for s:float in [-1.,1.]:
			_frame(Vector2(x,3.43),Vector2(x+.21*s,2.87),.933,.045,SLATE)
			k.ball(_p(x+.222*s,2.911,.952),Vector3.ONE*.193,paint,12)
			k.ball(_p(x+.222*s-.059,2.986,1.11),Vector3(.036,.044,.022),PALE,6)
			_frame(Vector2(x,3.39),Vector2(x+.34*s,3.28),.949,.124,Color("57915c"))
		# 烤炉双烟道和砖砌收边。
		for j in 2:
			var vent:=_p(-2.72+.67*j,4.85,-3.94)
			var cap:=vent+Vector3.UP*(1.57-.45*j)
			k.box((vent+cap)*.5,Vector3(.56,vent.distance_to(cap),.56),Color("ba7051"),rot)
			k.box(cap,Vector3(.72,.172,.72),PALE,rot)
			k.cylinder(cap,cap+Vector3.UP*.39,.217,TIMBER,12,.278)
			k.cylinder(cap+Vector3.UP*.39,cap+Vector3.UP*.41,.203,Color("48352b"),12)

# 染坊和麦粉铺按图纸的每条边建模。外轮廓沿顺时针排列，共墙上方还露出一层。
func workshop(kit,h:Dictionary,level:float,height:float,rise:float,roof:Color) -> void:
	k=kit
	var dye:bool=h.id=="N02"
	var apex:=Vector3(47.8 if dye else 36.,level+height+rise,71.8 if dye else 72.7)
	var fabric:=[Color("2f6775"),Color("c05643"),Color("e6a735")]
	for j in h.outline.size():
		var a:Vector2=h.outline[j-1]
		var b:Vector2=h.outline[j]
		var length_m:=a.distance_to(b)
		var mid:=(a+b)*.5
		face=Vector3(mid.x,level,mid.y)
		var axis:=Vector3(a.x-b.x,0,a.y-b.y).normalized()
		rot=Basis(axis,Vector3.UP,axis.cross(Vector3.UP))
		var u:=_p(-length_m*.5,height,0)
		var v:=_p(length_m*.5,height,0)
		k.tri(v,u,apex,roof)
		k.beam(u,apex,.114,.125,TIMBER)
		for n in 6:
			var t:=(n+1)*.143
			k.beam(u.lerp(apex,t),v.lerp(apex,t),.052,.063,roof.darkened(.21))
		if length_m<1.9:continue
		var shared:=is_equal_approx(a.x,41.6) and is_equal_approx(b.x,41.6)
		if shared and dye:continue
		var entry:=Geometry2D.get_closest_point_to_segment(h.door,a,b).distance_to(h.door)<.01
		if not shared:_stonework(length_m,2,entry)
		_box(0,height-.26,.077,length_m,.143,.198,SLATE if dye else CAP)
		if not dye:_box(0,3.47,.081,length_m,.19,.196,TIMBER)
		var count:=maxi(1,roundi(length_m/3.))
		var pitch:=length_m/count
		for i in count:
			var x:=(i+.5)*pitch-length_m*.5
			if i>0 and not entry and not shared:_box(x-pitch*.5,height*.5,.061,.14,height,.16,TIMBER)
			if not dye:_window(x,4.82,SLATE,(j+i)%3!=1)
			if shared or entry:continue
			if i==1 and count>2:
				_workbench(x,SLATE if dye else CAP,false,true,1)
				continue
			_window(x,1.83,SLATE if dye else CAP,not dye)
			if dye:
				_box(x,2.87,.206,pitch-.28,.099,.169,TIMBER)
				for s:float in [-1.,1.]:
					var p:=x+s*(pitch*.5-.48)
					var tint:Color=fabric[(j+i+int(s)+3)%3]
					var drop:float=1.42+.23*((i+j+int(s)+3)%4)
					for n in 8:
						var cloth_left:=_p(p-.264+n*.066,2.881,.305+.036*cos(n*1.64))
						var cloth_right:=_p(p-.264+(n+1)*.066,2.881,.305+.036*cos((n+1)*1.64))
						var tail:=Vector3.UP*drop-rot.z*.026
						k.quad(cloth_left,cloth_right,cloth_right-tail,cloth_left-tail,Color(tint,.85))
						for stripe:float in [.072,.159,drop-.12]:
							k.quad(cloth_left-tail+Vector3.UP*stripe+rot.z*.01,cloth_right-tail+Vector3.UP*stripe+rot.z*.01,cloth_right-tail+Vector3.UP*(stripe+.029)+rot.z*.01,cloth_left-tail+Vector3.UP*(stripe+.029)+rot.z*.01,PALE)
			else:
				_box(x,.853,.17,1.83,.128,.346,CAP)
				for n in 1+(i+j)%3:
					var p:=_p(x+(n-1)*.515,.912,.194)
					k.cylinder(p,p+Vector3.UP*.46,.19,PALE,9,.219)
					k.cylinder(p+Vector3.UP*.46,p+Vector3.UP*.575,.22,PALE,9,.06)
					k.cylinder(p+Vector3.UP*.565,p+Vector3.UP*.646,.066,SLATE,9,.114)
					k.cylinder(p+Vector3.UP*.492,p+Vector3.UP*.525,.172,CAP,9,.129)
					var badge:=p+Vector3.UP*.266+rot.z*.201
					k.cylinder(badge,badge+rot.z*.021,.104,SLATE,10)
					k.beam(badge+rot.z*.028-Vector3.UP*.074,badge+rot.z*.028+Vector3.UP*.066,.019,.021,PALE)
	if not dye:
		k.box(apex,Vector3(1.85,.73,1.44),TIMBER)
		for i in 3:k.box(apex+Vector3.UP*(i*.174-.103),Vector3(1.95,.075,1.54),PALE)
		k.box(apex+Vector3.UP*.457,Vector3(2.17,.18,1.84),roof)

func _mill_front() -> void:
	for s:float in [-1.,1.]:
		_box(s*6.68,3.15,.068,.19,6.3,.19,TIMBER)
		for j in 3:
			var x:float=s*(3.18+1.38*j)
			_frame(Vector2(x-.69,5.03),Vector2(x+.69,6.04),.087,.128,TIMBER)
			_frame(Vector2(x+.69,5.03),Vector2(x-.69,6.04),.087,.115,CAP)
		_box(s*4.55,5.015,.082,4.25,.14,.196,TIMBER)
		_box(s*4.55,3.427,.133,4.27,.11,.25,CAP)
		# 架在两根挑梁上的晾台与压顶扶手。
		_box(s*4.55,3.32,.401,3.82,.135,.844,TIMBER)
		_box(s*4.55,3.99,.761,3.87,.082,.106,SLATE)
		for j in 9:
			_box(s*4.55+(j-4)*.455,3.655,.76,.077,.635,.082,CAP)
		for edge in [-1.,1.]:
			var x:float=s*4.55+edge*1.83
			_box(x,3.99,.42,.08,.09,.75,SLATE)
			k.beam(_p(x,2.72,.05),_p(x,3.3,.71),.142,.16,TIMBER)
	# 山墙下的百叶粮仓口与卷扬滑轮。
	_box(0,7.01,.591,1.62,1.43,.16,TIMBER)
	for i in 8:_box((i-3.5)*.176,7.01,.697,.162,1.29,.087,SLATE.lightened(.044*(i%3)))
	for j in [6.52,7.49]:_box(0,j,.765,1.46,.091,.066,PALE)
	_frame(Vector2(-.65,6.52),Vector2(.65,7.49),.769,.095,PALE)
	_box(0,7.91,.736,.21,.198,.91,TIMBER)
	k.cylinder(_p(-.113,7.73,1.),_p(.113,7.73,1.),.163,Color("c58e45"),14)
	for x in [-.055,.055]:
		k.beam(_p(x,7.7,1.08),_p(x,6.31,1.08),.032,.03,PALE)
	k.ball(_p(0,6.29,1.08),Vector3(.093,.13,.086),TIMBER)
