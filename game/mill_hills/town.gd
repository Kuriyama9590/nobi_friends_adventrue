extends "res://mill_hills/terrain.gd"
## 体量、立面和街道物件。以整栋为单位处理镜头遮挡。
const WOOD := Color("76482e")
const TRIM := Color("fce6ad")
const STONE := Color("a2947b")
const GLASS := Color("709da4")
var occluders: Array[Dictionary]=[]
var construction: Node3D
var sign_choice := 0
var phase := 1
var wheel: MeshInstance3D
var labels: Array[Label3D]=[]

func _piece(mesh: MeshInstance3D,caption: Label3D=null) -> void:
	occluders.append({"mesh":mesh,"box":mesh.global_transform*mesh.get_aabb(),"label":caption})

func _sign(parent: Node3D,text: String,at: Vector3,angle: float,size: float) -> Label3D:
	var label := Label3D.new()
	label.text=text
	label.font_size=58
	label.pixel_size=size/58.
	label.modulate=Color("ffedbb")
	label.outline_modulate=Color("413128")
	label.outline_size=7
	label.position=at
	label.rotation.y=angle
	parent.add_child(label)
	labels.append(label)
	return label

func _wall(k,poly: PackedVector2Array,floor_y: float,h: float,tone: Color) -> void:
	var high := floor_y+h
	for j in poly.size():
		var a := poly[j-1]
		var b := poly[j]
		var u := Vector3(a.x,high,a.y)
		var v := Vector3(b.x,high,b.y)
		var base := minf(floor_y,minf(ground_y(a),ground_y(b)))-1.5
		k.quad(Vector3(a.x,base,a.y),u,v,Vector3(b.x,base,b.y),tone)
		k.beam(u,v,.17,.19,WOOD)
		k.beam(u-Vector3.UP*h,v-Vector3.UP*h,.27,.29,STONE)
		k.beam(Vector3(a.x,base,a.y),u,.16,.16,WOOD)

func _roof(k,at: Vector3,w: float,d: float,rise: float,color: Color,rot: Basis) -> void:
	var left := at-rot.x*w*.5
	var right := at+rot.x*w*.5
	var a := left+Vector3.UP*rise
	var b := right+Vector3.UP*rise
	for s in [-1.,1.]:
		var e: Vector3 = rot.z*d*.5*s
		k.quad(left+e,a,b,right+e,color)
		k.beam(left+e,right+e,.15,.17,WOOD)
		k.beam(left+e,a,.14,.14,WOOD)
		k.beam(right+e,b,.14,.14,WOOD)
		for i in range(1,6):
			k.beam(a.lerp(left+e,i/6.),b.lerp(right+e,i/6.),.036,.047,color.darkened(.12))
	k.tri(left-rot.z*d*.5,a,left+rot.z*d*.5,TRIM)
	k.tri(right-rot.z*d*.5,b,right+rot.z*d*.5,TRIM)
	k.beam(a,b,.2,.2,WOOD)

func _house(h: Dictionary) -> void:
	var k=Kit.new()
	var id: String=h.id
	var d: Vector2=h.door
	var angle: float=-deg_to_rad(h.angle)
	var rot := Basis(Vector3.UP,angle)
	var w: float=h.size.x
	var depth_m: float=h.size.y
	var level := ground_y(d)
	var front := Vector3(d.x,level,d.y)
	var mid := front-rot.z*depth_m*.5
	var tall: float=3.52 if h.floors==1 else 6.24
	var tone: Color = [Color("efd8a3"),Color("f2c184"),Color("ece2c4"),Color("e8b789")][abs(id.hash())%4]
	var roof: Color = [Color("aa5234"),Color("bd603e"),Color("c88b50"),Color("627b78")][(id.hash() >> 4)%4]
	if h.kind=="入":roof=Color("397d7d")
	if id.begins_with("L"):roof=Color("8e5160")
	if id in ["05","04","L01"]:roof=Color("bf5037")
	if id=="L02":roof=Color("416787")
	if id=="L09":roof=Color("80c4b2")
	if id=="03":tall=4.65
	if id=="02":tall=11.3
	_wall(k,h.outline,level,tall,tone)
	var peak := clampf(depth_m*.27,1.25,3.6)
	if id=="02":peak=5.2
	if id in ["N02","N03"]:
		# 共墙的两个异形屋顶从各自的轮廓向内收。
		var apex := Vector3(47.8 if id=="N02" else 36.,level+tall+peak,71.8 if id=="N02" else 72.7)
		for j in h.outline.size():
			var a: Vector2=h.outline[j-1]
			var b: Vector2=h.outline[j]
			k.tri(Vector3(a.x,level+tall,a.y),Vector3(b.x,level+tall,b.y),apex,roof)
	else:
		var width_pad := .04 if id in ["L01","L02","03","04"] else .28
		_roof(k,mid+Vector3.UP*tall,w+width_pad,depth_m+.36,peak,roof,rot)
		if id in ["L01","L02"]:
			var bay := Vector3(117.28 if id=="L01" else 102.6,level+1.6,d.y+.82)
			k.box(bay,Vector3(1.72 if id=="L01" else 2.5,1.6,.14),GLASS)
			k.box(bay+Vector3.UP*.86,Vector3(2.65,.14,1.4),roof)
			k.box(Vector3(bay.x,level+tall,bay.z-.43),Vector3(2.65,.16,1.03),roof)
		if id in ["03","05","C04","L05"]:
			var ridge := front+Vector3.UP*(tall+.05)
			_roof(k,ridge-rot.z*1.1,3.2,4.6,2.3,roof,rot*Basis(Vector3.UP,PI*.5))
			k.cylinder(ridge+Vector3.UP*.89+rot.z*.44,ridge+Vector3.UP*.89+rot.z*.57,.48,WOOD)
		if id in ["05","N07","N12","C02","N13"]:
			k.box(mid+rot.x*(w*.31)+Vector3.UP*(tall+peak*.67),Vector3(.85,peak+1.45,.85),STONE,rot)
			k.box(mid+rot.x*(w*.31)+Vector3.UP*(tall+peak*1.17+.68),Vector3(1.02,.21,1.02),WOOD,rot)
	if id=="02":
		for side in [-1.,1.]:
			k.cylinder(front+Vector3.UP*9.2+rot.x*side*1.4,front+Vector3.UP*7.7+rot.x*side*1.4,.4,Color("e2a146"),14,.97)
	# 门槛、招牌和窗户固定在真实的正立面。
	k.box(front+Vector3.UP*1.16+rot.z*.04,Vector3(1.8,2.35,.12),WOOD,rot)
	for s in [-1.,1.]:
		k.box(front+Vector3.UP*1.05+rot.z*.135+rot.x*.4*s,Vector3(.75,2.,.12),roof,rot)
		k.ball(front+Vector3.UP*1.05+rot.z*.25+rot.x*.17*s,Vector3.ONE*.082,TRIM)
	for j in int(h.floors):
		var y := 1.43+j*2.72
		for side in [-1.,1.]:
			if id in ["N02","N03"] or (id=="L01" and side>0) or (id=="L02" and side<0):continue
			var center: Vector3=front+rot.x*(side*w*.305)+rot.z*.09+Vector3.UP*y
			var span := minf(2.75,w*.205)
			k.box(center,Vector3(span,1.37,.15),WOOD,rot)
			k.box(center+rot.z*.09,Vector3(span-.17,1.17,.06),Color("ffcf79"),rot)
			k.box(center+rot.z*.13,Vector3(.076,1.24,.065),WOOD,rot)
			k.box(center+rot.z*.13,Vector3(span,.072,.065),WOOD,rot)
			k.box(center-Vector3.UP*.69,Vector3(span+.18,.16,.38),WOOD,rot)
			if j==0 and h.kind!="门":
				for q in 7:
					k.box(center+rot.z*.42+Vector3.UP*.77+rot.x*((q-3)*span/6.5),Vector3(span/6.3,.11,.96),TRIM if q%2 else roof,rot*Basis(Vector3.RIGHT,.23))
	_shop(k,id,front,rot)
	var board := front+Vector3.UP*2.84+rot.z*.14
	k.box(board,Vector3(maxf(3.,h.name.length()*.49+.58),.8,.22),Color("573d30"),rot)
	var mesh: MeshInstance3D=k.bake(self)
	mesh.name="Lot_"+id
	_piece(mesh,_sign(self,h.name,board+rot.z*.14,angle,.435))

func _garden() -> void:
	var k=Kit.new()
	for t in layout.trees:
		var p := xyz(Vector2(t[0],t[1]))
		var h: float=t[2]
		k.cylinder(p-Vector3.UP*.38,p+Vector3.UP*h*.74,.17,WOOD,7)
		k.ball(p+Vector3.UP*h*.81,Vector3(.35,.45,.35)*h,Color("538559"),7)
		k.ball(p+Vector3.UP*h*1.04,Vector3(.28,.31,.27)*h,Color("85ac51"),7)
	_piece(k.bake(self))
	k=Kit.new()
	var ring := Vector3(142,ground_y(Vector2(142,76)),76)
	k.cylinder(ring-Vector3.UP*.55,ring+Vector3.UP*.5,3.88,STONE,32)
	k.cylinder(ring+Vector3.UP*.51,ring+Vector3.UP*.57,3.53,Color("5bbfc3"),32)
	for j in 5:
		var v := Vector3.FORWARD.rotated(Vector3.UP,TAU*j/5)
		k.cylinder(ring+v*3.48+Vector3.UP*.55,ring+v*3.48+Vector3.UP*.76,.42,Color("de9142"))
		for i in 10:
			var t:=i*.1
			k.ball(ring+v*(2.74*(1.-t))+Vector3.UP*(.61+7.4*t*(1.-t)),Vector3(.092,.16,.092),Color("a4eddb"),6)
	k.cylinder(ring,ring+Vector3.UP*2.18,.36,TRIM)
	var pole := xyz(Vector2(128,113))
	k.cylinder(pole,pole+Vector3.UP*5,.76,WOOD,9,.42)
	for i in 5:
		var branch := pole+Vector3.UP*5+Vector3.FORWARD.rotated(Vector3.UP,TAU*i/5)*1.86
		k.beam(pole+Vector3.UP*2.4,branch,.4,.4,WOOD)
		k.ball(branch+Vector3.UP*.6,Vector3(3,2.45,3),Color("79a757"),10)
	for x in [108.,126.,132.,144.,118.,101.]:
		var p:=Vector2(x,41. if x>120. else 84.)
		if x==118.:p=Vector2(119,78)
		if x==101.:p=Vector2(101,53)
		for i in 42:
			var q:=xyz(p+Vector2(sin(i*3.14*.7)*i*.069,cos(i*.83)),.16)
			k.ball(q,Vector3(.3,.23,.24),Color("70984c"),6)
			k.ball(q+Vector3.UP*.21,Vector3(.15,.16,.14),[Color("fb897a"),Color("ffdb69"),TRIM][i%3],6)
	_piece(k.bake(self))
	_colonnade()

func _colonnade() -> void:
	var k=Kit.new()
	var pts := [Vector2(113,49),Vector2(127,46),Vector2(141,47),Vector2(150,52)]
	for j in 3:
		var a: Vector2=pts[j]
		var b: Vector2=pts[j+1]
		var d := a.direction_to(b)
		var ortho := Vector2(-d.y,d.x)
		var rot := Basis(Vector3.UP,-d.angle())
		_roof(k,xyz((a+b)/2.,3.3),a.distance_to(b)+.45,3.94,.85,Color("a74b39"),rot)
		for i in range(1,5):
			for sign_z in [-1.,1.]:
				var foot := xyz(a.lerp(b,i*.2)+ortho*1.76*sign_z)
				k.beam(foot-Vector3.UP*.34,foot+Vector3.UP*3.38,.17,.17,WOOD)
	var hut := xyz(Vector2(127,52))
	k.cylinder(hut+Vector3.UP*3.24,hut+Vector3.UP*5.,3.55,Color("a74b39"),8,0.)
	for i in 8:
		var p:=hut+Vector3.FORWARD.rotated(Vector3.UP,(i+.5)*TAU/8)*3.
		k.beam(p-Vector3.UP*.28,p+Vector3.UP*3.37,.18,.18,WOOD)
	_piece(k.bake(self))

func _street_props() -> void:
	# 拱门下不放任何落地支柱，墙距保持图纸的 2.6 米。
	var k=Kit.new()
	var base := ground_y(Vector2(48.6,95.2))
	for i in 18:
		var a := PI*i/18.
		var b := PI*(i+1)/18.
		var u := Vector3(48.6+1.3*cos(a),base+2.65+.75*sin(a),95.2)
		var v := Vector3(48.6+1.3*cos(b),base+2.65+.75*sin(b),95.2)
		k.beam(u,v,.19,.65,TRIM if i%2==0 else STONE)
		for z in [-.28,.28]:
			var c:Vector3=u+Vector3.BACK*z
			var d:Vector3=v+Vector3.BACK*z
			k.quad(c,d,Vector3(d.x,base+3.7,d.z),Vector3(c.x,base+3.7,c.z),STONE)
	k.box(Vector3(48.6,base+3.75,95.2),Vector3(2.68,.19,.87),WOOD)
	_piece(k.bake(self))
	k=Kit.new()
	for key in outlines:
		if key in ["接待处工地","喷泉","树"]:continue
		k=Kit.new()
		var poly: PackedVector2Array=outlines[key]
		var p:=Rect2(poly[0],Vector2.ZERO)
		for v in poly:p=p.expand(v)
		var foot:=xyz(p.get_center())
		if key in ["14","15","16"]:
			k.box(foot+Vector3.UP*1.92,Vector3(p.size.x,.2,p.size.y),[Color("c47641"),Color("cb4547"),Color("679585")][int(key)-14])
			k.box(foot+Vector3.UP*.38,Vector3(p.size.x,.88,p.size.y),WOOD)
			for v in poly:k.beam(xyz(v,-.12),xyz(v,2.04),.12,.12,WOOD)
		elif key.ends_with("墙"):
			_wall(k,poly,foot.y-.35,1.8,STONE)
			k.beam(xyz((poly[0]+poly[1])*.5,1.52),xyz((poly[2]+poly[3])*.5,1.52),.41,.38,Color("71954d"))
		elif key=="秋千":
			for side in [-1.,1.]:
				var top:=foot+Vector3(side*1.85,2.76,0)
				for end in [-1.,1.]:k.beam(foot+Vector3(side*2.06,-.15,end*1.1),top,.155,.155,WOOD)
				k.beam(foot+Vector3(side*1.32,.63,0),foot+Vector3(side*1.32,2.72,0),.05,.05,STONE)
			k.box(foot+Vector3.UP*2.73,Vector3(4.35,.22,.23),WOOD)
			k.box(foot+Vector3.UP*.62,Vector3(2.89,.16,.68),WOOD)
			k.box(foot+Vector3(0,1.,-.29),Vector3(2.89,.55,.13),Color("af713c"))
		elif key.ends_with("凳"):
			for side in [-1.,1.]:
				k.box(foot+Vector3(side*1.12,.19,0),Vector3(.14,.51,.53),WOOD)
			for j in 4:
				k.box(foot+Vector3(0,.49,-.31+.2*j),Vector3(2.82,.1,.17),Color("ab7147"))
			k.box(foot+Vector3(0,.82,-.33),Vector3(2.82,.54,.12),WOOD)
		else:
			k.box(foot+Vector3.UP*.34,Vector3(p.size.x,.63,p.size.y),WOOD)
			for i in 3:
				for j in 2:k.cylinder(foot+Vector3(i*.43-.43,.65,j*.43-.2),foot+Vector3(i*.43-.43,1.,j*.43-.2),.155,Color("ce5d38"))
		_piece(k.bake(self))
	k=Kit.new()
	for span in layout.bridges:
		var a:=point(span[1])
		var b:=point(span[2])
		var side: Vector2=a.direction_to(b).orthogonal()*(span[3]*.5+.07)
		for s in [-1.,1.]:
			var prev:=xyz(a+side*s,.74)
			var count:=ceili(a.distance_to(b)/2.2)
			for j in count+1:
				var foot:=xyz(a.lerp(b,float(j)/count)+side*s)
				k.beam(foot,foot+Vector3.UP*.86,.14,.14,WOOD)
				if j>0:k.beam(prev,foot+Vector3.UP*.74,.11,.11,WOOD)
				prev=foot+Vector3.UP*.74
	_piece(k.bake(self))
	var rotor=Kit.new()
	for i in 16:
		var a:=Vector3.UP.rotated(Vector3.RIGHT,i*TAU/16.)
		var b:=Vector3.UP.rotated(Vector3.RIGHT,(i+1)*TAU/16.)
		rotor.beam(Vector3.ZERO,a*2.15,.12,.15,WOOD)
		rotor.beam(a*2.15,b*2.15,.17,.17,WOOD)
		rotor.box(a*2.16,Vector3(1.4,.2,.46),Color("a16a43"),Basis(Vector3.RIGHT,i*TAU/16.))
	wheel=rotor.bake(self)
	wheel.position=xyz(Vector2(60,55),1.87)

func build_site(stage: int,choice: int) -> void:
	phase=clampi(stage,0,3)
	sign_choice=clampi(choice,0,2)
	if construction:
		construction.free()
	construction=Node3D.new()
	construction.name="StoreRoom"
	add_child(construction)
	var k=Kit.new()
	var y:=ground_y(Vector2(53.9,86.4))
	k.box(Vector3(54,y-.16,86.45),Vector3(7.18,.37,4.28),STONE)
	if phase<=1:
		for i in 5:k.box(Vector3(52.45,y+.18+.17*i,86),Vector3(2.92,.155,.32),WOOD)
		for x in [50.6,57.4]:
			k.beam(Vector3(x,y+.65,84.44),Vector3(x,y+.65,88.47),.13,.15,WOOD)
		for x in [50.6,52.3,54.,55.7,57.4]:
			var top:=Vector3(x,y+3.22,84.5)
			k.beam(Vector3(x,y-.45,84.5),Vector3(x,y+(.96 if phase==0 else 3.22),84.5),.16,.16,WOOD)
			if phase==1:k.beam(top,Vector3(x,y+4.2,88.37),.17,.16,WOOD)
		k.beam(Vector3(50.5,y+.72,84.5),Vector3(57.5,y+.72,84.5),.11,.1,WOOD)
		if phase==1:
			k.beam(Vector3(50.6,y+3.2,84.5),Vector3(57.4,y+3.2,84.5),.16,.16,WOOD)
			k.beam(Vector3(50.6,y+.23,84.5),Vector3(52.3,y+3.2,84.5),.17,.16,WOOD)
			k.box(Vector3(55.93,y+3.82,86.47),Vector3(3.22,.15,4.18),Color("b16642"),Basis(Vector3.RIGHT,-.243))
	else:
		_wall(k,outlines["接待处工地"],y,3.16,Color("efd491"))
		_roof(k,Vector3(54,y+3.16,86.46),7.24,4.5,1.1,Color("b25c3b"),Basis.IDENTITY)
		k.box(Vector3(50.35,y+1.32,86.16),Vector3(.1,1.38,1.68),GLASS)
	if phase==3:
		k.box(Vector3(50.34,y+2.52,86.16),Vector3(.16,.72,2.58),WOOD)
		_sign(construction,["失物库","麦穗 · 认领","小花 · 认领"][sign_choice],Vector3(50.21,y+2.53,86.16),-PI/2,.37)
	k.bake(construction)

func build_town() -> void:
	load_ground()
	for h in houses:_house(h)
	_street_props()
	_garden()
	_steps()
	build_site(1,0)

func _flower_box(k,at:Vector3,rot:Basis,span:float) -> void:
	k.box(at,Vector3(span,.26,.34),WOOD,rot)
	for q in 8:
		var bud:=at+rot.x*(span*(q-3.5)/8.)+Vector3.UP*.22
		k.ball(bud,Vector3(.2,.15,.17),Color("557d3e"),6)
		k.ball(bud+Vector3.UP*(.11+.08*sin(q)),Vector3.ONE*.099,[TRIM,Color("f28a75"),Color("ffbc48")][q%3],6)

func _shop(k,id:String,front:Vector3,rot:Basis) -> void:
	# 重点建筑的试样识别物，固定在相应窗框和立面内。
	if id=="05":
		for s in [-1.,1.]:
			_flower_box(k,front+rot.x*s*4.88+rot.z*.3+Vector3.UP*3.47,rot,2.82)
			var base:Vector3=front+rot.x*s*1.55+rot.z*.51
			k.cylinder(base,base+Vector3.UP*.56,.3,Color("af6242"),10,.39)
			for i in range(4):
				var p:=base+Vector3(.17*cos(i*1.57),.78,.17*sin(i*1.57))
				k.ball(p,Vector3(.23,.26,.24),Color("7b9b40"),7)
				k.ball(p+Vector3.UP*.27,Vector3.ONE*.13,Color("ffd584"),6)
		for i in 4:
			var p:=front+Vector3(-5.88+i*.67,.86,.22)
			k.ball(p,Vector3(.28,.18,.2),Color("dfa14f"),9)
			for j in [-1.,0.,1.]:
				k.beam(p+Vector3(j*.115-.04,.055,.179),p+Vector3(j*.115+.04,.156,.086),.035,.034,TRIM)
		k.box(front+Vector3(-2.52,.65,.39),Vector3(.88,1.19,.15),WOOD)
		k.box(front+Vector3(-2.52,.65,.49),Vector3(.73,1.01,.07),Color("315450"))
		for i in 4:k.box(front+Vector3(-2.55,.9-.15*i,.54),Vector3(.48-i*.05,.035,.02),TRIM)
		# 三角楣下的麦穗
		var stem:=front+Vector3(0,6.85,.63)
		k.beam(stem,stem+Vector3.UP*.58,.045,.04,TRIM)
		for j in 3:
			for s in [-1.,1.]:
				var p:=stem+Vector3(0,j*.12+.085,0)
				k.beam(p,p+Vector3(s*.15,.15,0),.085,.09,Color("ffdf83"))
	if id=="03":
		var p:=front+Vector3(0,5.51,.64)
		for i in 4:
			k.beam(p,p+Vector3.UP.rotated(Vector3.BACK,PI*.5*i)*.39,.075,.07,TRIM)
	if id=="L02":
		for i in 4:
			var p:=Vector3(101.74+i*.57,front.y+1.17,93.98)
			k.box(p,Vector3(.51,.33,.24),[Color("cc4543"),Color("dba035"),Color("467576"),Color("bb5f33")][i])
			for s in [-.16,.16]:
				k.cylinder(p+Vector3(s,-.16,.11),p+Vector3(s,-.16,.17),.098,WOOD)
			if i==3:k.cylinder(p+Vector3(.1,.16,0),p+Vector3(.1,.44,0),.105,WOOD)
	if id=="L01":
		for j in 2:
			k.box(Vector3(117.27,front.y+1.02+j*.61,94.99),Vector3(1.76,.07,.25),TRIM)
			for i in 3:
				var p:=Vector3(116.74+i*.52,front.y+1.08+j*.61,95.)
				k.cylinder(p,p+Vector3.UP*.23,.19,Color("fff0c6"))
				k.ball(p+Vector3.UP*.27,Vector3.ONE*.082,Color("e34c4a"))

func _steps() -> void:
	# 石阶按坡面共同的地形网格切出踏面。窄巷不设横向扶手。
	var k=Kit.new()
	for strip in STAIRS:
		var x:float=strip[0]
		var d:float=(strip[2]-strip[1])/strip[4]
		for j in strip[4]:
			var z:float=strip[1]+d*j
			var top:=_bed(Vector2(x,z))+.018
			k.box(Vector3(x,top-.105,z+d*.5),Vector3(strip[3],.21,d-.009),Color("d1be99") if j%3 else Color("c2ae8d"))
	_piece(k.bake(self))
