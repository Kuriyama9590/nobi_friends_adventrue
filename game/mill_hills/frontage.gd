extends RefCounted
## 沿每栋原有正立面的局部轴搭建。烘入同一栋网格，沿用原来的遮挡窗口。
const WindowGoods=preload("res://mill_hills/window_goods.gd")
const OAK := Color("703f2e")
const BEAM := Color("985c3b")
const GOLD := Color("edad51")
const CREAM := Color("ffedbd")
const LEAF := Color("346856")
const LIGHT := Color(1.,.82,.45,.08)
const WOOD := Color("76482e")
const TRIM := Color("fce6ad")
var origin: Vector3
var axes: Basis
var kit

func _at(x: float, y: float, z: float) -> Vector3:
	return origin + axes * Vector3(x,y,z)

func _block(x: float, y: float, z: float, w: float, h: float, d: float, color: Color) -> void:
	kit.box(_at(x,y,z),Vector3(w,h,d),color,axes)

func _brace(a: Vector2,b: Vector2,z: float,width: float,color: Color) -> void:
	var v := b-a
	kit.box(_at((a.x+b.x)*.5,(a.y+b.y)*.5,z),Vector3(v.length(),width,.085),color,axes*Basis(Vector3.BACK,v.angle()))

func _lamp(x: float) -> void:
	_block(x,2.22,.29,.085,.09,.56,OAK)
	_block(x,2.12,.51,.046,.2,.045,OAK)
	var foot := _at(x,1.64,.51)
	kit.cylinder(foot,foot+Vector3.UP*.36,.116,Color(LIGHT,.06),8,.17)
	kit.cylinder(foot+Vector3.UP*.36,foot+Vector3.UP*.46,.225,LEAF,8,.066)
	kit.cylinder(foot-Vector3.UP*.06,foot,.098,OAK,8,.155)
	for s in [-1.,1.]:
		kit.beam(foot+axes.x*s*.112,foot+axes.x*s*.17+Vector3.UP*.36,.02,.02,OAK)

func _entry(tint: Color, width: float,model:int) -> void:
	if model!=0:
		_block(0,1.121,.199,1.57,2.184,.107,tint)
		for i in 6:_block((i-2.5)*.252,1.114,.255,.232,2.093,.036,tint.darkened(.071*(i%3)))
		if model==1:
			var p:=_at(0,1.544,.278)
			kit.cylinder(p,p+axes.z*.048,.462,CREAM,18)
			kit.cylinder(p+axes.z*.052,p+axes.z*.072,.377,LIGHT,18)
			_block(0,1.54,.351,.064,.766,.061,BEAM)
			_block(0,1.54,.351,.766,.064,.061,BEAM)
		elif model==2:
			for j in 3:_block((j-1)*.375,1.544,.291,.272,.869,.052,LIGHT)
			_block(0,.714,.296,.55,.094,.072,GOLD)
		else:
			for s:float in [-1.,1.]:
				_brace(Vector2(s*.726,.216),Vector2(0,1.28),.313,.113,CREAM)
				_block(s*.336,1.735,.284,.551,.564,.061,LIGHT)
			_block(0,1.321,.311,1.587,.128,.083,CREAM)
		kit.ball(_at(.551,.926,.341),Vector3.ONE*.092,GOLD,8)
	for s: float in [-1.,1.]:
		if model==0:
			var x := .4*s
			_block(x,1.56,.208,.58,.69,.04,OAK)
			_block(x,1.56,.235,.49,.6,.02,LIGHT)
			_block(x,1.56,.254,.04,.62,.028,tint)
			_block(x,1.56,.254,.5,.04,.028,tint)
			_block(x,.56,.21,.54,.72,.048,tint.darkened(.32))
			_block(x,.56,.24,.43,.61,.02,tint)
			kit.ball(_at(.17*s,1.05,.25),Vector3.ONE*.082,TRIM)
		_block(.88*s,1.15,.14,.17,2.3,.25,BEAM)
		_block(.88*s,.19,.15,.22,.38,.3,OAK)
		_block(.88*s,2.24,.15,.27,.17,.34,OAK)
		for y in [.34,1.96]:_block(.697*s,y,.326,.18,.048,.032,GOLD)
		if width>=9.:_lamp(1.26*s)
	_block(0,2.38,.27,2.13,.105,.62,OAK)
	_block(0,2.422,.28,2.22,.052,.68,LEAF)
	_block(0,.045,.24,2.02,.09,.48,Color("b99d81"))

# 用折面沿中脉分出叶子的明暗。所有叶片都并进当前建筑，不增加节点。
static func leaf(k,stem:Vector3,tip:Vector3,front:Vector3,tone:Color) -> void:
	var first:int=k._vertices.size()
	var mid:=stem.lerp(tip,.41)
	var span:=(tip-stem).cross(front)*.355
	var ridge:=mid+front*span.length()*.48
	for s:float in [-1.,1.]:
		var edge:=mid+span*s
		var ink:=tone if s<0. else tone.lightened(.17)
		k.tri(stem,ridge,edge,ink)
		k.tri(edge,ridge,tip,ink)
	preload("res://mill_hills/plant_weights.gd").leaf(k,first,stem,tip,stem.distance_to(tip)*.15)

static func flower(k,p:Vector3,basis:Basis,tone:Color) -> void:
	for j in 5:
		var out:=basis.x.rotated(basis.z,j*TAU/5.+p.x)
		var span:=basis.z.cross(out)*.044
		var tip:=p+out*.104+basis.z*.035
		k.quad(p,tip-span-out*.038,tip,tip+span-out*.038,tone.lightened(.065*(j%3)))
	k.cylinder(p,p+basis.z*.036,.036,Color("e7a635"),6)

static func bloom(k,p:Vector3,basis:Basis,index:int,petals:Color) -> void:
	for j in 6:
		var side:=basis.x.rotated(basis.z,(j+index*.25)*1.14)
		var end:=p+side*(.178+.042*cos(index*2.+j))+basis.z*(.107+.053*sin(j))
		leaf(k,p,end,basis.z,[Color("315d45"),Color("7b9c38"),Color("508638")][(index+j)%3])
	var bud:=p+Vector3.UP*(.12+.091*sin(index*1.74))+basis.z*.16
	flower(k,bud,basis,petals)

func _awning(x:float,span:float,tint:Color) -> void:
	# 帆布跨过支架后绕前杆下垂。各幅之间有压缝，裙边单独沿弧线包边。
	var pitch:=span/6.48
	for side:float in [-1.,1.]:
		var end:=x+side*3.28*pitch
		kit.beam(_at(end,1.63,.1),_at(end,2.09,.892),.042,.046,OAK)
	kit.cylinder(_at(x-3.57*pitch,2.1,.89),_at(x+3.57*pitch,2.1,.89),.042,GOLD,8)
	for j in 7:
		var dye:=CREAM if j%2 else tint
		var start:=x+(j-3.5)*pitch
		var sag:=.032*cos((j-3)*.78)
		var prev:PackedVector3Array
		for m in 7:
			var t:=m/6.
			var u:=start+pitch*t
			var roll:=sin(PI*t)
			var hem:=1.978-sag-.149*roll
			var line:=PackedVector3Array([
				_at(u,2.489,.042),_at(u,2.324+.027*roll,.344),_at(u,2.242+.025*roll,.69),
				_at(u,2.184+.014*roll-sag,.893),_at(u,2.112-sag,.949),
				_at(u,hem+.028,.927+.031*roll),_at(u,hem,.93+.033*roll)])
			if m>0:
				for i in 6:
					var pigment:=dye.darkened([.087,.031,0.,.061,.115,.0][i]+(.085 if m==1 else 0.))
					if i==5:pigment=dye.lerp(CREAM,.65)
					kit.quad(prev[i],prev[i+1],line[i+1],line[i],Color(pigment,.85))
			prev=line

func _bakery() -> void:
	# 铜麦穗招牌和两侧彩釉砖。
	for s: float in [-1.,1.]:
		_brace(Vector2(1.2*s,2.63),Vector2(1.07*s,3.04),.292,.035,GOLD)
		for j in 4:
			var p := Vector2((1.18-.026*j)*s,2.69+j*.083)
			_brace(p,p+Vector2(.108*s,.074),.294,.05,CREAM)
			_brace(p,p+Vector2(-.058*s,.104),.294,.046,GOLD)
		for i in 6:
			var x := (3.75+i*.445)*s
			_block(x,.32,.06,.407,.38,.11,LEAF.lightened(.042*((i*7)%4)))
			kit.box(_at(x,.32,.13),Vector3(.17,.17,.04),CREAM,axes*Basis(Vector3.BACK,PI*.25))
		# 二层窗板与百叶。
		for end: float in [-1.,1.]:
			var x := s*4.88+end*1.65
			_block(x,4.15,.095,.43,1.46,.16,LEAF)
			for j in 7:_block(x,3.62+.175*j,.195,.34,.112,.038,Color("61927c"))
		for j in 3:
			var x := (3.9+.9*j)*s
			_block(x,5.56,.12,.11,1.23,.22,BEAM)
		_brace(Vector2(2.21*s,3.29),Vector2(3.18*s,4.43),.072,.14,BEAM)
		_brace(Vector2(2.21*s,5.89),Vector2(3.14*s,4.92),.072,.14,BEAM)
		# 从楣梁垂下的藤叶与小花，留出招牌和窗面。
		for j in 14:
			var x:=(1.789+.155*j)*s
			var length:=1+int(5.*pow(absf(sin(j*.646)),4.))
			var last:=_at(x,3.52,.28)
			for i in length:
				var p:=_at(x+.063*sin(i*1.26+j),3.358-i*.149,.325+.061*cos(j))
				kit.beam(last,p,.019,.017,LEAF)
				for side:float in [-1.,1.]:
					var tip:=p+axes.x*side*(.113+.061*sin(j+i))+Vector3.DOWN*(.116+.082*cos(j*2.+side+i))+axes.z*.079
					leaf(kit,last.lerp(p,.64),tip,axes.z,[Color("306344"),Color("59843c"),Color("91ac40")][(j+i)%3])
				if (j*2+i)%5==0:flower(kit,p+axes.z*.123,axes,Color("ff916d") if j%2 else CREAM)
				last=p
	# 新出炉的香草圆包和果酱罐。
	for j in 4:
		WindowGoods.preserve(kit,_at(4.03+j*.566,.796,.332),j)
		WindowGoods.loaf(kit,_at(-5.86+j*.65,1.428,.316),j+1)
	_block(-4.88,1.36,.19,2.75,.1,.41,BEAM)
	_block(0,4.29,.05,2.82,1.42,.16,OAK)
	_block(0,4.29,.15,2.61,1.24,.068,LIGHT)
	for j in range(-2,3):_block(j*.44,4.29,.2,.078,1.27,.097,BEAM)
	_block(0,4.3,.2,2.64,.083,.11,BEAM)
	_block(0,3.57,.19,3.08,.14,.52,BEAM)

func _mill() -> void:
	# 沿用河边水轮的辐条和轮板，在门上方做一枚木制店徽。
	var hub:=_at(0,4.58,.2)
	kit.cylinder(hub-axes.z*.14,hub,.99,LEAF,32)
	for n in 16:
		var a:=Vector2.RIGHT.rotated(n*TAU/16.)
		var b:=Vector2.RIGHT.rotated((n+1)*TAU/16.)
		var center:=Vector2(0,4.58)
		_brace(center+a*.78,center+b*.78,.29,.092,GOLD)
		if n%2==0:
			_brace(center,center+a*.92,.27,.083,CREAM)
	kit.cylinder(hub,hub+axes.z*.18,.155,GOLD,12)
	for s:float in [-1.,1.]:
		for j in 3:
			var x:float=s*(3.8+j*.77)
			var base:=_at(x,.81,.32)
			kit.cylinder(base,base+Vector3.UP*.47,.23,Color("d8ac72"),10,.29)
			kit.cylinder(base+Vector3.UP*.47,base+Vector3.UP*.62,.29,CREAM,10,.105)
			kit.cylinder(base+Vector3.UP*.62,base+Vector3.UP*.7,.086,BEAM,10,.13)
			kit.cylinder(base+Vector3.UP*.25+axes.z*.24,base+Vector3.UP*.25+axes.z*.28,.105,LEAF,10)
		_block(4.57*s,.76,.32,2.61,.09,.59,BEAM)

func _cottage_window(x:float,model:int,tint:Color) -> void:
	if model==0:
		var p:=_at(x,1.53,.055)
		kit.cylinder(p,p+axes.z*.103,.817,OAK,24)
		kit.cylinder(p+axes.z*.116,p+axes.z*.141,.671,LIGHT,24)
		for a in 4:
			var v:=Vector2.RIGHT.rotated(PI*a/4.)*.658
			_brace(Vector2(x,1.53)-v,Vector2(x,1.53)+v,.222,.065,tint)
	else:
		var width:=1.53 if model==1 else 1.878
		_block(x,1.512,.079,width,1.467,.162,OAK)
		_block(x,1.512,.173,width-.156,1.27,.078,LIGHT)
		_block(x,1.731,.233,width-.138,.065,.041,CREAM)
		for j in range(1,model+1):
			_block(x+width*(float(j)/(model+1)-.5),1.514,.221,.076,1.363,.084,tint)
		if model==1:
			for s:float in [-1.,1.]:
				_block(x+.916*s,1.552,.116,.274,1.495,.196,tint)
				for i in 6:_block(x+.916*s,1.035+i*.196,.218,.221,.069,.07,CREAM)
		if model==3:
			kit.box(_at(x,2.367,.343),Vector3(2.136,.146,.773),tint,axes*Basis(Vector3.RIGHT,.272))
	_block(x,.785,.141,1.97,.143,.31,BEAM)
	for j in 6:
		var p:=_at(x+(j-2.5)*.27,.929,.202)
		bloom(kit,p,axes,j,GOLD if j%2 else CREAM)

func _home(style,w:float,height:float,tint:Color) -> void:
	var n:int=style.variant
	var side:float=1. if n%2==0 else -1.
	_cottage_window(-side*w*.304,n%4,tint)
	# 窗与职业陈设不重叠，低处都收在墙边。门头在近看镜头之上。
	var x:=side*w*.304
	for s:float in [-1.,1.]:
		_block(x+s*1.037,1.556,.071,.102,2.047,.142,BEAM)
		_block(0,1.543+s*.996,.047,w-.15,.105,.089,BEAM)
		_block(s*(w*.5-.163),height*.5,.07,.231,height,.144,tint)
	style.fittings.mount(kit,_at(x,1.564,.028),axes,style.items[0],tint)
	if n%3==0:
		kit.box(_at(0,3.37,.318),Vector3(3.58,.144,.851),tint,axes*Basis(Vector3.RIGHT,.162))
	elif n%3==1:
		for s:float in [-1.,1.]:
			_brace(Vector2(x+s*1.151,2.539),Vector2(x,3.04),.128,.142,tint)
			_block(x+s*.652,2.76,.073,.085,.394,.137,BEAM)
	else:
		for i in 8:
			_block(x+(i-3.5)*.269,2.67,.187,.265,.198,.34,tint if i%2 else CREAM)
	if height>5.:
		var span:=3.11 if n%2 else 4.31
		var bx:=0. if n%3==0 else -side*w*.185
		_block(bx,3.441,.249,span,.148,.578,BEAM)
		_block(bx,4.043,.491,span,.091,.097,tint)
		for i in 11:_block(bx+(i-5)*span*.097,3.749,.49,.076,.548,.072,OAK)
		if n%3==0:
			_block(0,4.293,.091,1.55,1.633,.156,OAK)
			for s:float in [-1.,1.]:_block(s*.354,4.29,.189,.589,1.462,.07,LIGHT)

func decorate(k,house: Dictionary,front: Vector3,rot: Basis,tall: float,tint: Color,style) -> void:
	origin=front
	axes=rot
	kit=k
	var w: float=house.size.x
	_entry(LEAF if house.id=="05" else tint,w,style.variant%4 if style and style.home else 0)
	# 民宅用门楣和小窗收口，住户的物件仍在窗边，不挂姓名。
	if style and (style.home or house.id=="07"):
		_block(0,2.818,.094,1.38,.453,.148,OAK)
		for j in 3:_block((j-1)*.406,2.818,.177,.348,.303,.067,LIGHT)
	elif house.id=="05":
		_block(0,2.84,.154,2.76,.698,.208,LEAF)
		preload("res://mill_hills/trade_marks.gd").carve(kit,_at(0,2.84,.294),axes,"面包")
	if house.id in ["N02","N03"]:return
	if style and style.home:_home(style,w,tall,tint)
	if style and style.items[0]!="原" and not style.home:
		if w>=11.:
			# 大开间用旗帜和垂直梁柱分开入口与两翼。
			for s:float in [-1.,1.]:
				var pole:=s*w*.162
				var drop:=minf(tall-1.27,3.14)
				_block(pole,tall-.552,.165,.962,.089,.238,WOOD)
				_block(pole,tall-.56-drop*.5,.183,.726,drop,.06,tint)
				for dy in [.34,.51]:_block(pole,tall-.56-drop+dy,.23,.728,.062,.03,CREAM)
				kit.box(_at(pole,tall-1.181,.235),Vector3(.308,.308,.046),GOLD,axes*Basis(Vector3.BACK,.785))
		if house.floors>1:
			_block(0,4.42,.108,1.62,1.58,.187,OAK)
			for j in [-1.,0.,1.]:_block(j*.47,4.42,.222,.367,1.36,.069,LIGHT)
			_block(0,3.645,.196,1.936,.156,.36,tint)
	_block(0,tall-.17,.066,w,.19,.17,BEAM)
	if house.floors>1:_block(0,3.28,.068,w,.19,.17,BEAM)
	for s: float in [-1.,1.]:
		var post := w*.138*s
		if absf(post)>1.65:_block(post,tall*.5,.056,.158,tall,.19,BEAM)
		var edge := (w*.5-.12)*s
		_brace(Vector2(edge,tall-1.13),Vector2(edge-.91*s,tall-.19),.068,.145,BEAM)
		if (house.id=="L01" and s>0) or (house.id=="L02" and s<0):continue
		var span := minf(2.75,w*.205)
		var x := s*w*.305
		var display:bool=style!=null and not style.home and style.items[0]!="原" and s==(1. if style.variant%2 else -1.)
		if display:
			_block(x,1.533,.012,span+.321,1.986,.072,CREAM)
			for end in [-1.,1.]:_block(x+(span+.268)*.5*end,1.552,.078,.09,2.,.114,BEAM)
			_block(x,2.603,.101,span+.472,.165,.208,tint)
			style.fittings.mount(kit,_at(x,1.547,.047),axes,style.items[0],tint,1.12 if span>=1.82 and style.items[0] in ["工具","木锯","琴键","相机","药徽","盾徽","钟盘","铜秤","信箱","提灯"] else 1.)
		for floor_idx in range(1 if display or house.kind=="门" else 0,int(house.floors)):
			var y:=1.43+floor_idx*2.72
			_block(x,y,.09,span,1.37,.15,WOOD)
			_block(x,y,.18,span-.17,1.17,.06,LIGHT)
			_block(x,y,.22,.076,1.24,.065,WOOD)
			_block(x,y,.22,span,.072,.065,WOOD)
			_block(x,y-.69,.09,span+.18,.16,.38,WOOD)
		if not display and house.kind!="门" and style and style.items[0]!="原" and style.variant%3!=0:
			if style.variant%3==1:
				kit.box(_at(x,2.336,.328),Vector3(span+.416,.118,.768),tint,axes*Basis(Vector3.RIGHT,.22))
				for j in 4:_block(x+(j-1.5)*span*.294,2.184,.584,.087,.138,.32,BEAM)
			else:
				for end:float in [-1.,1.]:
					_block(x+end*(span*.5+.151),1.43,.093,.264,1.456,.143,tint)
				_brace(Vector2(x-span*.58,2.27),Vector2(x,2.717),.133,.141,BEAM)
				_brace(Vector2(x+span*.58,2.27),Vector2(x,2.717),.133,.141,BEAM)
		elif not display and house.kind!="门":
			_awning(x,span,tint)
		if house.floors>1 and house.id!="05":
			_block(x,4.87,.135,span+.31,.125,.3,BEAM)
			for end in [-1.,1.]:
				_block(x+end*(span*.5+.112),4.15,.099,.185,1.35,.18,tint)
	if house.id=="05":_bakery()
	if house.id=="01":_mill()
