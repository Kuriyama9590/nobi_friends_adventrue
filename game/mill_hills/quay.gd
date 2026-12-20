extends RefCounted
## 柳堤西岸。x 向东，z 向南。北货南客，平台 6×16，旧路的路缘以西不增构件。
const Craft=preload("res://mill_hills/river_craft.gd")
const Kit=preload("res://mill_3d/kit.gd")
const DECK:=Rect2(172,126,6,16)
const SHED:=Rect2(169.6,130,3,4)
const LEVEL:=1.965
const RAMP_X:=168.87
const BERTH_X:=179.25
const LAMP:=Vector3(176.23,LEVEL,140.86)
const X:=Vector3.RIGHT
const U:=Vector3.UP
const Z:=Vector3.BACK
const OAK:=Color("784630")
const LIGHT:=Color("e6a358")
const FIR:=Color("bf8050")
const TRIM:=Color("63392b")
const BRASS:=Color("ffbe51")
const ROPE:=Color("f6d7a0")
const TEAL:=Color("256562")
const RED:=Color("b94532")
const IRON:=Color("324955")

const ENTRIES:=[126.,135.5]
const STEP:=Rect2(169.18,131.1,.42,1.8)

# 旧船板的起点曾盖在主路上。换回石路，甲板下游的旧栈板按水面绘制。
static func restore_bank(town) -> void:
	var res:int=town.res
	for j in range(135*res,139*res):
		var z:float=(j+.5)/res
		var curb:=168.+(z-126.)/21.
		for i in range(166*res,178*res):
			var at:int=j*town.width*res+i
			if town._surface[at]!=200:continue
			var x:float=(i+.5)/res
			town._surface[at]=50 if x<=curb else 0
			if x<DECK.position.x:continue
			for poly:PackedVector2Array in town.layout.water:
				if Geometry2D.is_point_in_polygon(Vector2(x,z),poly):
					town._surface[at]=150
					break

static func access(z:float) -> bool:
	return (z>=126. and z<=129.) or (z>=135.5 and z<=138.5)

static func floor_at(p:Vector2,bed:float) -> float:
	if DECK.has_point(p):return LEVEL
	if p.x>=RAMP_X and p.x<172. and access(p.y):
		return lerpf(bed+.034,LEVEL,inverse_lerp(RAMP_X,172.,p.x))
	if SHED.has_point(p):return LEVEL
	if STEP.has_point(p):return LEVEL-.113
	return bed

static func _block(town,p:Vector3,w:float,d:float) -> void:
	var a:=Vector2(p.x-w*.5,p.z-d*.5)
	town._barrier(PackedVector2Array([a,a+Vector2(w,0),a+Vector2(w,d),a+Vector2(0,d)]))

static func _batch(town,k,label:String,fade:=false) -> void:
	var mesh:MeshInstance3D=k.bake(town)
	mesh.name=label
	if fade:town._piece(mesh)

static func build(town) -> void:
	var k:=Kit.new()
	for j in 56:
		var z:=126.+(j+.5)*16./56.
		k.box(Vector3(175,LEVEL-.076,z),Vector3(6.,.152,.279),FIR.lightened(.027*((j*7)%5)))
		if j%2==0:
			for x:float in [172.16,177.84]:
				var nail:=Vector3(x,LEVEL,z)
				k.cylinder(nail,nail+U*.008,.022,IRON,6)
	for x:float in [172.15,175.,177.85]:
		k.box(Vector3(x,LEVEL-.224,134),Vector3(.24,.18,16.),TRIM)
	for side:float in [-1.,1.]:
		# 以深色包边和帽钉收住长边，用水线下的排桩支承外缘。
		k.box(Vector3(175,LEVEL-.064,134+7.963*side),Vector3(6.,.141,.084),TRIM)
	for i in 9:
		var pile:=Vector3(177.85,LEVEL-.157,126.24+i*1.94)
		k.cylinder(pile-U*.85,pile,.127,TRIM,10)
		k.box(pile+X*.121,Vector3(.079,.28,.196),OAK)
		k.cylinder(pile+X*.159,pile+X*.18,.047,BRASS,8)
	for z:float in [126.13,141.87]:
		k.box(Vector3(175,LEVEL-.224,z),Vector3(6.,.18,.21),OAK)
	for z:float in ENTRIES:
		for i in 12:
			var x:=lerpf(RAMP_X,172.,(i+.5)/12.)
			var p:=Vector2(x,z+1.5)
			k.box(Vector3(x,floor_at(p,town._bed(p))-.057,p.y),Vector3(.255,.114,3.),FIR.lightened(.034*(i%3)))
	# 四个缆桩，登船口与卸货口各留一段直边。
	for z:float in [126.42,132.65,135.4,141.56]:
		var p:=Vector3(177.81,LEVEL,z)
		k.cylinder(p-U*.81,p+U*.49,.137,OAK,12)
		k.cylinder(p+U*.468,p+U*.526,.162,TEAL,12)
		for j in 3:Craft.ring(k,p+U*(.256+j*.054),X,Z,.147,.045,ROPE)
		_block(town,p,.31,.31)
	_batch(town,k,"WillowQuay")
	_shed(town)
	_hoist(town)
	_bench(town)
	_boat(town,129.5,true)
	_boat(town,138.5,false)

static func _boat(town,z:float,freight:bool) -> void:
	var k:=Kit.new()
	var p:=Vector3(BERTH_X,town._bed(Vector2(BERTH_X,z)),z+Craft.LENGTH*.5)
	Craft.hull(k,Vector3.ZERO,freight)
	var obj:MeshInstance3D=k.bake(town)
	obj.name="CargoBoat" if freight else "OldBoat"
	obj.transform=Transform3D(Basis(U,PI*.5),p)
	town._piece(obj)
	k=Kit.new()
	# 靠岸缆绳连接船内侧，避让候船口。
	for s:float in [-1.,1.]:
		var end_z:float=(126.42 if freight else 135.4) if s<0. else (132.65 if freight else 141.56)
		var bollard:=Vector3(177.81,LEVEL+.32,end_z)
		var tip:Vector3=obj.transform*Craft._rim(.083 if s>0. else .84,-1.)
		var dip:=tip.lerp(bollard,.49)-U*.121
		k.beam(bollard,dip,.037,.037,ROPE)
		k.beam(dip,tip,.037,.037,ROPE)
	if freight:
		# 箱底支在前后两条横座上的承货板，不悬在座间。
		for i in 5:k.box(p-Z*1.954+X*(i-2)*.171+U*.487,Vector3(.165,.091,2.19),FIR)
		for j in 3:
			var q:=p-Z*(1.26+.721*j)+U*.533
			_crate(k,q,.61)
			if j==1:_crate(k,q+U*.61,.51)
	else:
		# 靠岸短踏步止于船舷，登船玩法另接。
		for i in 4:
			k.box(Vector3(177.76+i*.178,LEVEL+.026+i*.044,z+1.57),Vector3(.173,.089,.671),LIGHT)
	_batch(town,k,"FreightLines" if freight else "FerryLines")

static func _crate(k,p:Vector3,d:float) -> void:
	var at:=p+U*d*.5
	k.box(at,Vector3.ONE*d*.94,FIR)
	for s:float in [-1.,1.]:
		for t:float in [-1.,1.]:
			k.box(at+Vector3(s*.45,t*.45,0)*d,Vector3(.11,.1,1.)*d,LIGHT)
			k.box(at+Vector3(0,t*.45,s*.45)*d,Vector3(1.,.1,.11)*d,LIGHT)
			k.box(at+Vector3(s*.45,0,t*.45)*d,Vector3(.108,.94,.108)*d,OAK)
		for v:Vector3 in [X,Z]:
			var side:=at+s*v*d*.48
			var dir:=(U+v.cross(U))*d*.412
			k.beam(side-dir,side+dir,.062,.066,LIGHT)

static func _shed(town) -> void:
	var k:=Kit.new()
	var p:=Vector3(171.1,LEVEL,132)
	k.box(Vector3(STEP.get_center().x,LEVEL-.182,132),Vector3(STEP.size.x,.138,STEP.size.y),FIR)
	for i in 14:
		k.box(p-X*.30+Z*((i-6.5)*4./14.)-U*.135,Vector3(2.4,.27,.278),FIR)
	for s:float in [-1.,1.]:
		var apex:=p+Z*s*2.14+U*3.27
		for t:float in [-1.,1.]:
			var foot:=p+Vector3(t*1.365,0,1.845*s)
			_block(town,foot,.195,.195)
			k.box(foot+U*1.26,Vector3(.18,2.67,.18),OAK)
			k.box(foot+U*.21,Vector3(.226,.42,.226),TEAL)
			k.beam(foot+U*1.83,foot+U*2.44-X*t*.69,.122,.12,FIR)
			k.beam(foot+U*1.83,foot+U*2.44-Z*s*.69,.122,.12,FIR)
			k.beam(apex,apex+X*t*1.676-U*.797,.163,.16,TRIM)
		k.box(p+Z*s*1.85+U*2.41,Vector3(3.13,.151,.175),FIR)
		# 两端各一片短挡板，中央通透。
		for i in 5:k.box(p+Z*s*1.842+U*(.141+i*.223),Vector3(2.72,.202,.09),FIR.lightened(.046*(i%3)))
		for i in 16:
			var a:=p+U*3.27+Z*((i-8)*.266)
			var b:=a+X*s*1.671-U*.786
			k.quad(a,a+Z*.269,b+Z*.269,b,TEAL.lightened(.047*(i%3)))
			k.beam(a,b,.064,.062,TEAL.darkened(.12))
		k.box(p+X*s*1.635+U*2.457,Vector3(.132,.141,4.37),OAK)
		for j in 3:
			var q:=p+Vector3((j-1)*.77,0,s*1.338)
			_crate(k,q,.704)
			if j==0:_crate(k,q+U*.705,.56)
		_block(town,p+Z*s*1.343,2.29,.76)
		_block(town,p+Z*s*1.842,2.72,.107)
	k.box(p+U*3.288,Vector3(.166,.134,4.44),TRIM)
	_batch(town,k,"QuayShed",true)

static func _hoist(town) -> void:
	var k:=Kit.new()
	var p:=Vector3(177.17,LEVEL,126.65)
	var out:=Vector3(.88,0,.475)
	k.cylinder(p,p+U*.296,.333,IRON,12)
	k.cylinder(p+U*.284,p+U*3.36,.142,FIR,10,.108)
	_block(town,p,.673,.68)
	var boom:=p+out*2.16+U*2.86
	k.beam(p-out*.49+U*2.74,boom,.186,.199,OAK)
	k.beam(p+U*1.52,p+out*1.38+U*2.827,.132,.12,LIGHT)
	k.beam(p+U*3.255,boom,.045,.044,IRON)
	for i in 4:k.cylinder(p+U*(.85+i*.736),p+U*(.93+i*.736),.157,TEAL,10)
	k.cylinder(boom-Z*.109,boom+Z*.109,.158,BRASS,12)
	var hook:=boom-U*1.36
	k.beam(boom,hook,.036,.036,ROPE)
	Craft.ring(k,hook-U*.092,X,U,.111,.043,IRON)
	k.cylinder(p-X*.29+U*.99,p+X*.23+U*.99,.18,IRON,12)
	for j in 6:Craft.ring(k,p-X*(.245-.038*j)+U*.99,U,Z,.182,.044,ROPE)
	var scale:=Vector3(174.11,LEVEL,130.24)
	_block(town,scale,1.93,1.19)
	k.box(scale+U*.113,Vector3(1.92,.225,1.18),OAK)
	for i in 7:k.box(scale+Vector3((i-3)*.266,.264,0),Vector3(.258,.109,1.139),LIGHT)
	var pole:=scale-X*.798
	k.cylinder(pole,pole+U*1.43,.064,TEAL)
	var dial:=pole+U*1.42
	k.cylinder(dial-Z*.112,dial+Z*.112,.31,TEAL,20)
	k.cylinder(dial-Z*.117,dial+Z*.117,.258,ROPE,20)
	k.beam(dial+Z*.13,dial+Vector3(.098,.176,.13),.034,.03,RED)
	for j in 2:
		var sack:=scale+Vector3(-.24+.67*j,.703,0)
		k.ball(sack,Vector3(.326,.431,.389),ROPE,10)
		k.cylinder(sack+U*.367,sack+U*.541,.081,FIR,8,.159)
		k.cylinder(sack+U*.384,sack+U*.431,.103,RED)
	var bins:=Vector3(176.38,LEVEL,131.93)
	_block(town,bins,1.536,1.447)
	for x:float in [-.374,.374]:
		for z:float in [-.362,.362]:_crate(k,bins+X*x+Z*z,.699)
	_crate(k,bins+U*.699+X*.274,.647)
	_batch(town,k,"QuayHoist",true)

static func _bench(town) -> void:
	var k:=Kit.new()
	var p:=Vector3(174.13,LEVEL,140.48)
	for s:float in [-1.,1.]:
		k.box(p+X*s*1.14+U*.223,Vector3(.133,.494,.61),TEAL)
		k.box(p+X*s*1.14+U*.67+Z*.238,Vector3(.128,.703,.132),TEAL)
	for j in 4:
		k.box(p+U*.467+Z*(.136*j-.224),Vector3(2.69,.112,.129),LIGHT)
	for j in 2:k.box(p+U*(.751+.182*j)+Z*.222,Vector3(2.7,.163,.096),FIR)
	_block(town,p,2.72,.61)
	_batch(town,k,"QuaySeat")
	k=Kit.new()
	var lamp:=LAMP
	_block(town,lamp,.25,.25)
	k.cylinder(lamp,lamp+U*2.41,.102,TEAL,10)
	k.cylinder(lamp+U*2.32,lamp+U*2.87,.189,Color(BRASS,.04),8,.247)
	for j in 4:
		var dir:=X.rotated(U,j*PI*.5)
		k.beam(lamp+U*2.32+dir*.196,lamp+U*2.87+dir*.252,.025,.024,TEAL)
	k.cylinder(lamp+U*2.295,lamp+U*2.345,.222,IRON,10)
	k.cylinder(lamp+U*2.86,lamp+U*3.16,.364,RED,8,.044)
	Craft.ring(k,lamp+U*1.16-Z*.132,X,U,.372,.116,ROPE,true)
	_batch(town,k,"QuayLamp",true)
