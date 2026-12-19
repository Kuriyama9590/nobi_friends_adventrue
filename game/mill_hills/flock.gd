extends RefCounted
## 坐标系沿羊背向前为 +X。腿脚在地面坐标取样，头、耳、尾各自绕关节活动。
const Kit = preload("res://mill_3d/kit.gd")
const UP := Vector3.UP
const HOOF := Color("39282c")
const PINK := Color("ec9985")
const WOOL := [Color("fff0d4"),Color("f5dfbd"),Color("fff6e4")]
const FACE := [Color("754c42"),Color("b27752"),Color("51393d")]
const BAND := [Color("39968b"),Color("bb4436"),Color("386493")]
var fleece:=ShaderMaterial.new()
var root:=Node3D.new()
var heads:Array[Node3D]=[]
var ears:Array[Node3D]=[]
var tails:Array[Node3D]=[]
var eyes:Array[Node3D]=[]
var wings:Array[Node3D]=[]
var butterflies:Array[Node3D]=[]
var perches:=PackedVector3Array()

func build(town) -> void:
	fleece.shader=preload("res://mill_hills/fleece.gdshader")
	root.name="Flock"
	town.add_child(root)
	# 粉蝶在花圃和田埂上方盘旋，沿原有地形取高度，不增加碰撞。
	var drift:=Node3D.new()
	drift.name="Butterflies"
	town.add_child(drift)
	for pt:Vector2 in [Vector2(107,43),Vector2(105,43.6),Vector2(116,106),Vector2(132,40),Vector2(121,78),Vector2(15,190),Vector2(18,192),Vector2(96,190)]:
		_butterfly(drift,town.xyz(pt,1.42 if pt.y>180. else .69))

func _part(parent:Node3D,k,tag:String,at:Vector3) -> MeshInstance3D:
	var obj:MeshInstance3D=k.bake(parent)
	obj.name=tag
	obj.material_override=fleece
	obj.position=at
	obj.visibility_range_end=96.
	return obj

# 每个绒团保留圆润明暗，接缝朝腹部略压暗。
func _puff(k,c:Vector3,r:Vector3,ink:Color,n:=12) -> void:
	var start:int=k._vertices.size()
	k.ball(c,r,ink,n)
	for i in range(start,k._vertices.size()):
		var normal:Vector3=((k._vertices[i]-c)/(r*r)).normalized()
		k._normals[i]=normal
		k._inks[i]=ink.darkened(.09*(1.-normal.y))

# 整张连续毛皮，弧度只改变轮廓。侧面和背部留出安静的大块亮面。
func _coat(k,ink:Color,id:int) -> void:
	var center:=UP*.883
	var radii:=Vector3(.824,.585,.555)
	var first:int=k._vertices.size()
	k.ball(center,radii,ink,40)
	for i in range(first,k._vertices.size()):
		var p:Vector3=(k._vertices[i]-center)/radii
		var along:=atan2(p.z,p.x)
		var sweep:=1.-p.y*p.y
		var wave:=.036*cos(7.*along+id*.75+1.27*p.y)*sweep
		wave+=.024*sin(10.*p.y+2.8*p.x+id)*sweep
		wave+=.029*cos(10.2*p.x+.94*p.z)*smoothstep(.23,.92,p.y)
		k._vertices[i]=center+radii*p*(1.+wave)
		var normal:Vector3=(p/radii).normalized()
		var tangent:=Vector3(-p.z,0.,p.x)
		normal+=tangent*.104*sin(7.*along+id*.75+1.27*p.y)*sweep
		normal.x+=.15*sin(10.2*p.x+.94*p.z)*smoothstep(.23,.92,p.y)
		k._normals[i]=normal.normalized()
		k._inks[i]=ink.darkened(.19*(1.-smoothstep(-1.,.76,p.y))-.012*wave)

func add_sheep(town,p:Vector3,rot:Basis) -> void:
	var id:=heads.size()
	var coat:=Color(WOOL[id%3],.25)
	var face:Color=FACE[(id*2)%3]
	var body:=Node3D.new()
	body.name="Sheep%d"%(id+1)
	root.add_child(body)
	body.transform=Transform3D(rot,p)
	var k=Kit.new()
	# 前腿较直，后腿略折；蹄底分别贴住山坡。
	for end:float in [-1.,1.]:
		for side:float in [-1.,1.]:
			var foot:=Vector3(end*.456+side*.046,0.,side*.291)
			var loc:=p+rot*foot
			town.hoofprints.append(Vector2(loc.x,loc.z))
			foot.y=town.ground_y(Vector2(loc.x,loc.z))-p.y
			var knee:=Vector3(end*.44+(-.069 if end<0. else .03),.345,side*.274)
			var hip:=Vector3(end*.41,.737,side*.27)
			k.cylinder(foot+UP*.083,knee,.058,face,9,.083)
			k.cylinder(knee,hip,.084,face,9,.124)
			_puff(k,hip.lerp(knee,.32),Vector3(.169,.255,.164),coat,9)
			_puff(k,foot+Vector3(.022,.058,0.),Vector3(.104,.089,.084),HOOF)
	_coat(k,coat,id)
	_part(body,k,"Fleece",Vector3.ZERO)
	k=Kit.new()
	_puff(k,Vector3(-.127,-.066,0),Vector3(.208,.139,.144),coat)
	tails.append(_part(body,k,"Tail",Vector3(-.705,.968,0)))
	k=Kit.new()
	_puff(k,Vector3(.273,.077,0),Vector3(.34,.292,.308),coat)
	_puff(k,Vector3(.53,.098,0),Vector3(.326,.36,.334),face,16)
	_puff(k,Vector3(.747,-.089,0),Vector3(.225,.184,.25),face.lightened(.215),14)
	_puff(k,Vector3(.954,-.051,0),Vector3(.048,.048,.084),HOOF)
	for s:float in [-1.,1.]:
		var lip:=Vector3(.959,-.127,0.)
		k.beam(lip,lip+Vector3(-.025,.016,s*.089),.014,.013,HOOF)
		_puff(k,Vector3(.738,-.022,s*.23),Vector3(.051,.024,.016),PINK,8)
	# 三片相连的大刘海，留出额头和眼睛。
	_puff(k,Vector3(.451,.357,-.166),Vector3(.207,.157,.171),coat,16)
	_puff(k,Vector3(.464,.358,.157),Vector3(.216,.158,.168),coat,16)
	_puff(k,Vector3(.55,.393,.01),Vector3(.202,.172,.191),coat,18)
	k.cylinder(Vector3(.236,.044,0),Vector3(.331,.044,0),.315,BAND[id%3],18)
	k.cylinder(Vector3(.32,.044,0),Vector3(.334,.044,0),.317,Color("ffbe53"),18)
	k.cylinder(Vector3(.307,-.286,0),Vector3(.307,-.405,0),.059,Color("ffce62"),10,.101)
	k.cylinder(Vector3(.307,-.392,0),Vector3(.307,-.41,0),.109,Color("e6a238"),12)
	_puff(k,Vector3(.307,-.413,0),Vector3(.049,.049,.049),HOOF,8)
	var head:=_part(body,k,"Head",Vector3(.441,.96,0))
	heads.append(head)
	k=Kit.new()
	for s:float in [-1.,1.]:
		var eye:=Vector3(.205,0.,s*.247)
		_puff(k,eye-Vector3(.008,.006,.009*s),Vector3(.075,.093,.069),Color("caa689"))
		_puff(k,eye+Vector3(.005,0,.004*s),Vector3(.07,.087,.064),Color("281d26"))
		_puff(k,eye+Vector3(.038,.036,s*.034),Vector3.ONE*.023,Color.WHITE,8)
	eyes.append(_part(head,k,"Eyes",Vector3(.52,.123,0)))
	for s:float in [-1.,1.]:
		k=Kit.new()
		_puff(k,Vector3(-.037,0,s*.137),Vector3(.112,.078,.221),face)
		_puff(k,Vector3(.029,.022,s*.17),Vector3(.059,.052,.145),PINK)
		ears.append(_part(head,k,"EarL" if s<0. else "EarR",Vector3(.417,.249,s*.253)))

func _butterfly(parent:Node3D,at:Vector3) -> void:
	var k=Kit.new()
	var ink:=Color("694635")
	_puff(k,Vector3.ZERO,Vector3(.054,.013,.013),ink,7)
	var body:=_part(parent,k,"Skipper%d"%wings.size(),at)
	body.visibility_range_end=38.
	butterflies.append(body)
	perches.append(at)
	for side:float in [-1.,1.]:
		k=Kit.new()
		for lobe in 2:
			var c:=Vector3(.048-.092*lobe,0,side*(.084-.026*lobe))
			for j in 9:
				var a:=j*TAU/9.
				var b:=(j+1)*TAU/9.
				var u:=c+Vector3(cos(a)*.057,0,side*sin(a)*.078)
				var v:=c+Vector3(cos(b)*.057,0,side*sin(b)*.078)
				k.tri(c,u,v,ink)
				for layer:float in [-.002,.002]:
					var lift:=UP*layer
					k.tri(c+lift,c.lerp(u,.81)+lift,c.lerp(v,.81)+lift,Color("fff3bc") if lobe==0 else Color("f9ae4e"))
		var wing:=_part(body,k,"Left" if side<0. else "Right",Vector3.ZERO)
		wing.visibility_range_end=38.
		wings.append(wing)

func pose(time:float) -> void:
	for i in heads.size():
		var t:=time*(.84+.052*i)+i*3.78
		var graze:=smoothstep(-.58,.68,sin(t*.69))
		heads[i].rotation=Vector3(.046*sin(t*1.6),.23*sin(t*.9)*(1.-graze),.089-1.17*graze+.039*sin(t*4.))
		eyes[i].scale.y=.078+.922*smoothstep(.0,.095,absf(fposmod(t,4.27)-1.33))
		tails[i].rotation.z=.32+.22*sin(t*6.)*pow(maxf(0.,sin(t*1.1)),4.)
		for j in 2:
			var flick:=pow(maxf(0.,sin(t*1.78+j)),16.)
			ears[2*i+j].rotation.x=(1.-2.*j)*(-.41+.11*cos(t*2.+j)+.44*flick)
	for i in butterflies.size():
		var t:=time*(1.+.06*i)+i*4.
		butterflies[i].position=perches[i]+Vector3(.78*sin(t),.24+.157*cos(2.2*t),.475*sin(1.58*t))
		butterflies[i].rotation.y=atan2(-.75*cos(t*1.58),.78*cos(t))
		var flap:=.48+.83*sin(28.*t)
		wings[2*i].rotation.x=flap
		wings[2*i+1].rotation.x=-flap
