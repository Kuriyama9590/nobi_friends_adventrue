extends RefCounted
## 坐标系沿羊背向前为 +X。腿脚在地面坐标取样，头、耳、尾各自绕关节活动。
const Kit = preload("res://mill_3d/kit.gd")
const Felt=preload("res://mill_hills/felt.gd")
const UP := Vector3.UP
const HOOF := Color("39282c")
const PINK := Color("fb9285")
const WOOL := [Color("fff0d4"),Color("f5dfbd"),Color("fff6e4")]
const FACE := [Color("f3cf9d"),Color("f5c591"),Color("d69773")]
const BAND := [Color("39968b"),Color("bb4436"),Color("386493")]
var fleece:=ShaderMaterial.new()
var root:=Node3D.new()
var heads:Array[Node3D]=[]
var ears:Array[Node3D]=[]
var tails:Array[Node3D]=[]
var eyes:Array[Node3D]=[]
var lids:Array[Node3D]=[]
var coats:Array[Node3D]=[]
var legs:Array[Node3D]=[]
var bands:Array[Node3D]=[]
var alert:=PackedFloat32Array()
var gaze:=PackedFloat32Array()
var wings:Array[Node3D]=[]
var butterflies:Array[Node3D]=[]
var perches:=PackedVector3Array()
var flower_heads:=PackedVector3Array()

func build(town) -> void:
	fleece.shader=preload("res://mill_hills/fleece.gdshader")
	root.name="Flock"
	town.add_child(root)
	# 粉蝶在花圃和田埂上方盘旋，沿原有地形取高度，不增加碰撞。
	var drift:=Node3D.new()
	drift.name="Butterflies"
	town.add_child(drift)
	for pt:Vector2 in [Vector2(107,43),Vector2(105,43.6),Vector2(116,106),Vector2(132,40),Vector2(121,78),Vector2(15,190),Vector2(18,192),Vector2(96,190)]:
		var perch:Vector3=town.xyz(pt,.19)
		var closest:=1.12
		for stem in flower_heads:
			var distance:=pt.distance_to(Vector2(stem.x,stem.z))
			if distance<closest:
				closest=distance
				perch=stem+UP*.052
		_butterfly(drift,perch)
	flower_heads.clear()

func _part(parent:Node3D,k,tag:String,at:Vector3) -> MeshInstance3D:
	var obj:MeshInstance3D=k.bake(parent)
	obj.name=tag
	obj.material_override=fleece
	obj.position=at
	obj.visibility_range_end=96.
	return obj

# 每个绒团保留圆润明暗，接缝朝腹部略压暗。
func _puff(k,c:Vector3,r:Vector3,ink:Color,n:=12) -> void:
	Felt.puff(k,c,r,ink,n)

# 整张连续毛皮，弧度只改变轮廓。侧面和背部留出安静的大块亮面。
func _coat(k,ink:Color,id:int) -> void:
	var center:=UP*.75
	var radii:=Vector3(.788,.591,.645)
	var first:int=k._vertices.size()
	k.ball(center,radii,ink,40)
	for i in range(first,k._vertices.size()):
		var p:Vector3=(k._vertices[i]-center)/radii
		var along:=atan2(p.z,p.x)
		var sweep:=1.-p.y*p.y
		var wave:=.071*cos(6.*along+id*.75+1.27*p.y)*sweep
		wave+=.048*sin(8.*p.y+2.8*p.x+id)*sweep
		wave+=.048*cos(10.2*p.x+.94*p.z)*smoothstep(.23,.92,p.y)
		k._vertices[i]=center+radii*p*(1.+wave)
		var normal:Vector3=(p/radii).normalized()
		var tangent:=Vector3(-p.z,0.,p.x)
		normal+=tangent*.14*sin(6.*along+id*.75+1.27*p.y)*sweep
		normal.x+=.15*sin(10.2*p.x+.94*p.z)*smoothstep(.23,.92,p.y)
		k._normals[i]=normal.normalized()
		k._inks[i]=ink.darkened(.19*(1.-smoothstep(-1.,.76,p.y))-.012*wave)

# 羊羔的奶油色绒帽留出整块脸。耳朵、前发和眼神分开活动。
func _lamb_face(id:int,body:Node3D,coat:Color,face:Color) -> void:
	var k=Kit.new()
	_puff(k,Vector3(.015,.034,0.),Vector3(.522,.532,.604),coat,28)
	_puff(k,Vector3(.222,-.014,0.),Vector3(.377,.415,.51),face,28)
	# 鼻下是浅色的扁圆口周，笑纹顺着球面收回去。
	_puff(k,Vector3(.563,-.102,0.),Vector3(.064,.115,.18),face.lightened(.53),16)
	_puff(k,Vector3(.629,-.059,0.),Vector3(.026,.028,.043),HOOF,12)
	for side:float in [-1.,1.]:
		Felt.seam(k,PackedVector3Array([Vector3(.63,-.08,0),Vector3(.629,-.113,0),Vector3(.627,-.135,.03*side),Vector3(.622,-.135,.057*side),Vector3(.618,-.115,.083*side)]),.009,HOOF)
		Felt.puff(k,Vector3(.482,-.086,side*.343),Vector3(.021,.045,.085),PINK,14,Basis(UP,-side*.63))
		_puff(k,Vector3(.237,.318,side*.248),Vector3(.208,.175,.2),coat,18)
	_puff(k,Vector3(.302,.369,.012),Vector3(.224,.195,.222),coat,20)
	var head:=_part(body,k,"Head",Vector3(.59,.94,0))
	heads.append(head)
	k=Kit.new()
	for s:float in [-1.,1.]:
		var p:=Vector3(.561,0.,s*.203)
		var turn:=Basis(UP,-.32*s)
		Felt.puff(k,p,Vector3(.037,.092,.079),Color("402632"),18,turn)
		Felt.puff(k,p+turn*Vector3(.032,.034,-.021),Vector3(.014,.029,.026),Color("fffef2"),10,turn)
		Felt.puff(k,p+turn*Vector3(.031,-.041,.023),Vector3(.009,.012,.012),Color("f8be87"),8,turn)
	eyes.append(_part(head,k,"Eyes",Vector3(.0,.017,0.)))
	k=Kit.new()
	for s:float in [-1.,1.]:
		var line:=PackedVector3Array()
		for j in 7:
			var t:=j/3.-1.
			line.append(Vector3(.574-.024*t*s,.009+.036*t*t,.203*s+.073*t))
		Felt.seam(k,line,.013,HOOF)
	lids.append(_part(head,k,"Dozing",Vector3.ZERO))
	for s:float in [-1.,1.]:
		k=Kit.new()
		_puff(k,Vector3(.021,.0,s*.146),Vector3(.117,.124,.235),face,16)
		_puff(k,Vector3(.112,0.,s*.16),Vector3(.031,.072,.159),PINK,14)
		ears.append(_part(head,k,"EarL" if s<0. else "EarR",Vector3(.13,.118,s*.44)))

func add_sheep(town,p:Vector3,rot:Basis) -> void:
	var id:=heads.size()
	var coat:=Color(WOOL[id%3],.25)
	var face:Color=FACE[id%3]
	var body:=Node3D.new()
	body.name="Sheep%d"%(id+1)
	root.add_child(body)
	body.transform=Transform3D(rot,p)
	var k=Kit.new()
	for end:float in [-1.,1.]:
		for side:float in [-1.,1.]:
			var foot:=Vector3(end*.418+side*.036,0.,side*.298)
			var loc:=p+rot*foot
			town.hoofprints.append(Vector2(loc.x,loc.z))
			foot.y=town.ground_y(Vector2(loc.x,loc.z))-p.y
			_puff(k,foot+UP*.24,Vector3(.123,.207,.118),face,12)
			_puff(k,foot+Vector3(.032,.078,0.),Vector3(.138,.087,.132),Color("795045"),12)
	legs.append(_part(body,k,"Socks",Vector3.ZERO))
	k=Kit.new()
	_coat(k,coat,id)
	coats.append(_part(body,k,"Fleece",Vector3.ZERO))
	k=Kit.new()
	_puff(k,Vector3(-.116,.02,0),Vector3(.181,.165,.174),coat,16)
	tails.append(_part(body,k,"Tail",Vector3(-.693,.831,0)))
	k=Kit.new()
	# 围巾沿胸前下垂。黄铜小铃和缎带从前脸下方露出来。
	_puff(k,Vector3(.506,.63,0.),Vector3(.338,.393,.531),BAND[id%3],24)
	_puff(k,Vector3(.799,.419,0.),Vector3(.087,.093,.094),Color("ffbb39"),14)
	_puff(k,Vector3(.877,.411,0.),Vector3(.015,.022,.018),Color("a35939"),8)
	_puff(k,Vector3(.859,.458,.038),Vector3.ONE*.019,Color("fff6bd"),8)
	bands.append(_part(body,k,"Scarf",Vector3.ZERO))
	_lamb_face(id,body,coat,face)
	alert.append(0.)
	gaze.append(0.)

func _butterfly(parent:Node3D,at:Vector3) -> void:
	var k=Kit.new()
	var ink:=Color("713b54")
	_puff(k,Vector3.ZERO,Vector3(.084,.019,.02),ink,10)
	_puff(k,Vector3(.064,.01,0),Vector3.ONE*.03,ink,10)
	for s:float in [-1.,1.]:
		var tip:=Vector3(.124,.061,s*.041)
		k.beam(Vector3(.069,.021,0),tip,.005,.005,ink)
		_puff(k,tip,Vector3.ONE*.009,Color("f4a65c"),8)
	var body:=_part(parent,k,"Skipper%d"%wings.size(),at)
	body.visibility_range_end=38.
	butterflies.append(body)
	perches.append(at)
	for side:float in [-1.,1.]:
		k=Kit.new()
		for lobe in 2:
			var c:=Vector3(.055-.111*lobe,.004*lobe,side*(.105-.035*lobe))
			var hue:=Color("ffbd62") if lobe==0 else Color("ff937e")
			var long:=Vector3(.026,0,side*.103) if lobe==0 else Vector3(-.027,0,side*.078)
			for j in 14:
				var a:=j*TAU/14.
				var b:=(j+1)*TAU/14.
				var u:=long*sin(a)+Vector3.RIGHT*(cos(a)*.078)
				var v:=long*sin(b)+Vector3.RIGHT*(cos(b)*.078)
				k.tri(c,c+u*.87,c+v*.87,hue.lightened(.22*(1.-sin(a))))
				k.quad(c+u*.87,c+u,c+v,c+v*.87,ink)
			_puff(k,c+long*.53,Vector3(.021,.006,.021),Color("fff1be"),8)
		var wing:=_part(body,k,"Left" if side<0. else "Right",Vector3.ZERO)
		wing.visibility_range_end=38.
		wings.append(wing)

# 与 wind.gdshaderinc 同相位。只采样五处花心，不回读或重建整批网格。
func _stem_wind(p:Vector3,t:float) -> Vector3:
	var gust:=sin(.62*p.x+.39*p.z-t*1.72+.48*sin(.26*p.x-.51*p.z-t*.83))
	var ripple:=sin(1.73*p.x+.57*p.y+1.32*p.z-t*3.9)
	var across:=sin(.48*p.x-.69*p.z-t*1.23)
	return (Vector3(.846,0,.533)*(.31+.51*gust+.12*ripple)+Vector3(-.533,0,.846)*(.16*across+.075*ripple))*.066

# 同一处花坛的粉蝶有不同落脚时段。脚步接近时不在花瓣上停留。
func flutter(time:float,night:float,feet:PackedVector3Array) -> void:
	for i in butterflies.size():
		var t:=time*(1.+.06*i)+i*4.
		var near:=0.
		for p in feet:
			near=maxf(near,1.-smoothstep(.8,2.7,p.distance_to(perches[i])))
		var rest:=maxf(night,smoothstep(.37,.82,sin(.83*t))*(1.-near))
		var fly:=1.-rest
		var lift:=.4+.125*cos(2.2*t)+near*.47
		var sway:=_stem_wind(perches[i]-UP*.052,time)*rest if i<5 else Vector3.ZERO
		butterflies[i].position=perches[i]+sway+Vector3(.78*sin(t),lift,.475*sin(1.58*t))*fly
		butterflies[i].rotation.y=lerp_angle(.65*i,atan2(-.75*cos(t*1.58),.78*cos(t)),fly)
		var flap:=lerpf(.94+.19*sin(t*3.),.4+.94*sin(26.*t),fly)
		wings[2*i].rotation.x=flap
		wings[2*i+1].rotation.x=-flap

func lambs(time:float,night:float,feet:PackedVector3Array,dt:float) -> void:
	for i in heads.size():
		var t:=time*(.84+.052*i)+i*3.78
		var body:=root.get_child(i) as Node3D
		var closest:=5.
		var toward:=0.
		for p in feet:
			var v:=body.transform.affine_inverse()*p
			var d:=Vector2(v.x,v.z).length()
			if d<closest:
				closest=d
				toward=clampf(atan2(-v.z,v.x),-.84,.84)
		var a:=1.-smoothstep(2.4,4.95,closest)
		var ease:=1.-exp(-dt*5.) if dt>0. else 1.
		alert[i]=lerpf(alert[i],a,ease)
		gaze[i]=lerpf(gaze[i],toward,ease)
		var awake:=alert[i]
		var rest:=smoothstep(.14,.93,night+.055*sin(t*.53))
		var graze:=smoothstep(.12,.95,sin(t*.69))*(1.-awake)*(1.-rest)
		var nod:=sin(t*1.37)
		var breath:=(.016+.012*rest)*sin(t*2.25)
		var squat:=1.-rest*.31
		coats[i].scale=Vector3(1.-breath*.29,squat+breath,1.-breath*.25)
		legs[i].scale.y=1.-rest*.64
		bands[i].position.y=breath-.21*rest
		heads[i].position=Vector3(.616+.19*graze,.944+breath-.33*graze-.315*rest+.052*awake,.0)
		heads[i].rotation=Vector3(.053*nod+.115*awake,.19*sin(.93*t)*(1.-awake)+gaze[i]*awake,.03-.84*graze+.057*nod-.235*rest+.09*awake)
		lids[i].visible=rest>.68
		eyes[i].visible=not lids[i].visible
		eyes[i].scale.y=.07+.93*smoothstep(.0,.105,absf(fposmod(t,4.27)-1.33))
		tails[i].position.y=.831+breath-.247*rest
		tails[i].rotation.z=-.27+.21*sin(t*6.)*(1.-rest)*maxf(awake,pow(maxf(0.,sin(t*1.1)),4.))
		for j in 2:
			var flick:=pow(maxf(0.,sin(t*1.78+j)),16.)
			ears[2*i+j].rotation.x=(2.*j-1.)*(.26+.45*rest-.43*awake+.08*cos(t*2.+j)-.4*flick)

func pose(time:float) -> void:
	lambs(time,0.,PackedVector3Array(),0.)
	flutter(time,0.,PackedVector3Array())
