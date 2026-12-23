extends RefCounted
## 平安夜五人装。局部坐标沿用 17 版，+X 为正面画面右侧。
const W = preload("res://nobi_study/winter_clothes.gd")
const RED = "d52c43"
const WINE = "9a1d38"
const PINE = "176c53"
const CREAM = "fff3d9"
const NAVY = "203559"
const GOLD = "ffc353"
const INK = "502835"
const SLOTS = {
	"Nobi":[1,2,4,5], "Bobo":[1,4,5], "Bibi":[1,2,4,5],
	"Banban":[1,2,4,5], "Yesbi":[1,3,4]
}

# 杏色耳尖由原身着色器摆动，将同一变换应用在夹子根节点。
class EarClip extends Node3D:
	var wearer: Node3D
	func _process(_delta: float) -> void:
		transform = wearer.ear_motion

# 裙摆从腰侧垂下，不贴着臀底回卷。
class Skirt extends W.ShellSurf:
	func base_r(y: float, a: float) -> float:
		var t = clampf((-y-9.)/21.,0.,1.)
		return field.radius_at(maxf(y,-12.),a) + 4. + t * (9. + 2.45*cos(24.*a))

static func dress(w, actor: Node3D, slot: int, joint: Node3D, id: int) -> void:
	w.cloth = null
	if id != 21 or slot not in SLOTS.get(actor.hero, []):
		return
	var part = EarClip.new() if actor.hero == "Bibi" and slot == 5 else Node3D.new()
	if part is EarClip:
		part.wearer = actor
		part.transform = actor.ear_motion
	part.name = w.PLACE[slot]
	joint.add_child(part)
	w.cloth = part
	var d = W.Dresser.new(w, actor, part)
	if slot in [2,5]:
		_head(d, joint, -1 if slot == 2 else 1)
	else:
		var s = W.ShellSurf.new()
		s.field = d.field_of(joint,"root" if actor.hero == "Yesbi" else "body")
		if actor.hero == "Yesbi":
			_post(d,s,slot)
		elif slot == 4:
			_bottom(d,s)
		elif actor.hero == "Bobo":
			_soldier(d,s)
		else:
			_cape(d,s)
	d.finish()

static func _oval(d, xf, pos, size, color, angle = 0., edge = .45) -> void:
	d.emit(W._ellipsoid(size,0.,9,16,10),color,edge,6 if color == GOLD else 0,CREAM,null,
		xf * W._place(Vector3(0,0,angle),pos))

static func _cord(d, xf, points, r, color, edge = 0.) -> void:
	var normals = PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.BACK)
	d.emit(W._sweep(PackedVector3Array(points),normals,r,r,2.,false,3,8),color,edge,0,CREAM,null,xf)

static func _bell(d, xf, pos, r) -> void:
	var local = xf * W._place(Vector3.ZERO,pos)
	_oval(d,local,Vector3.ZERO,Vector3.ONE*r,GOLD,0.,.7)
	_oval(d,local,Vector3(0,0,r),Vector3(.2,.2,.09)*r,INK,0.,0.)
	_cord(d,local,[Vector3(0,0,r),Vector3(0,-.5*r,.88*r),Vector3(0,-.96*r,.3*r)],r*.088,INK)

static func _holly(d, xf) -> void:
	for sign_x in [-1,1]:
		var leaf = xf * W._place(Vector3(0,0,-sign_x*.82),Vector3(sign_x*8,8,0))
		_oval(d,leaf,Vector3.ZERO,Vector3(5,11,3.2),PINE,0.,.6)
		_cord(d,leaf,[Vector3(0,-7,2),Vector3(0,0,3),Vector3(0,8,2)],.65,"82af63")
		_oval(d,xf,Vector3(5*sign_x,1,3),Vector3.ONE*5,RED)
	_oval(d,xf,Vector3(0,-3,6),Vector3.ONE*5,"e93747")

# 环截面允许帽尖向一侧弯。展开的卷边下缘折回耳冠内。
static func _cap(d, xf, profile, dye, rib = false) -> void:
	var rows = []
	for row in profile:
		rows.append({"y":row[0],"rx":row[1],"rz":row[2],"cx":row[3] if row.size()>3 else 0.,
			"rib":.45 if rib else 0.,"rib_n":28})
	d.emit(W._loft(rows,112 if rib else 56),dye,.72,5 if rib else 0,CREAM,null,xf)

static func _head(d, joint, side) -> void:
	var hf = d.field_of(joint,"head")
	if d.hero == "Bibi" and side > 0:
		var hit = hf.cast_from(Vector3(59,53,80),Vector3.FORWARD)
		_holly(d,Transform3D(W._frame_basis(hit.n),hit.pos + hit.n*1.5))
		return
	if d.hero == "Banban":
		var crown = hf.cast_from(Vector3(40*side,85,14),Vector3.DOWN).pos
		var root = W._place(Vector3.ZERO,crown-Vector3(0,4,0))
		_cord(d,root,[Vector3.ZERO,Vector3(7*side,18,0),Vector3(10*side,31,0),Vector3(10*side,42,0)],4.4,"864734",.78)
		for branch in [-1,1]:
			var h = 19+branch*5
			_cord(d,root,[Vector3(side*(6+branch*2),h,0),Vector3(side*(7+branch*17),h+13,0)],4.1,"864734",.78)
		_holly(d,root*W._place(Vector3.ZERO,Vector3(0,3,10)))
		return
	var xf = W._place(Vector3(-.065,0,-side*.18),Vector3(side*43,85,-2))
	if d.hero == "Bobo":
		xf.origin.y += 2.
		_cap(d,xf,[[-12,21,32],[-9,36,49],[-4,37,50],[-2,32,46]],NAVY)
		_cap(d,xf,[[-5,30,43],[19,32,43],[23,32,43],[24,30,42],[24,.1,.1]],RED)
		_cap(d,xf,[[21,32.3,43.3],[24,32.3,43.3],[24.4,.1,.1]],WINE)
		var braid = []
		for k in 49:
			var a = TAU*k/48.
			braid.append(Vector3(32.5*sin(a),3+13*absf(sin(a)),43.6*cos(a)))
		_cord(d,xf,braid,1.6,GOLD)
		_oval(d,xf,Vector3(20,26,33),Vector3(6,20,4),CREAM,-.45,.75)
		_bell(d,xf,Vector3(14,14,40),6.3)
		return
	_cap(d,xf,[[-11,22,35],[-10,34,46],[-7,37,49],[-1,37,49],[3,35,47],[4,30,40]],CREAM,true)
	if d.hero == "Nobi":
		_cap(d,xf,[[2,32,45],[9,31,43],[16,29,36,side*4],[22,25,29,side*11],
			[25,17,19,side*15],[26,.2,.2,side*18]],RED)
		_oval(d,xf,Vector3(side*41,12,6),Vector3.ONE*12,CREAM,0.,.86)
	else:
		_cap(d,xf,[[2,33,44],[11,30,39,1],[19,25,32,5],[25,22,26,10],
			[30,19,19,17],[35,14,12,24],[37,.2,.2,34]],PINE)
		var vine = []
		for k in 33:
			var a = TAU*k/32.
			var high = k%4==2
			vine.append(Vector3((30 if high else 33)*sin(a)+1,14 if high else 5,(38 if high else 44)*cos(a)))
		_cord(d,xf,vine,1.15,GOLD)
		_bell(d,xf,Vector3(43,29,0),8.6)

static func _holes(d) -> Array:
	return [{"x":28. if d.hero=="Banban" else 0., "y":-10., "rx":12. if d.hero=="Banban" else 14., "ry":8.4 if d.hero=="Banban" else 12.}]

static func _layer(d,s,ys,color,pattern=0,mod=Callable(),edge=.65) -> void:
	var rows = []
	for y in ys:
		rows.append({"y":y[0],"add":y[1]} if y is Array else {"y":y})
	d.emit(W._loft_shell(s,rows,144 if s is Skirt else 96,[] if d.hero=="Yesbi" else _holes(d),mod),
		color,edge,pattern,"4e1826")

static func _around(d,s,y,offset,color,r,curve=Callable()) -> void:
	var pts = PackedVector3Array()
	var normals = PackedVector3Array()
	var hole = _holes(d)[0]
	var strip = W.Geo.new()
	for i in 145:
		var a = (i/144.-.5)*TAU
		var h = curve.call(y,a) if curve.is_valid() else y
		var p = s.pt(h,a,offset)
		if d.hero!="Yesbi" and p.z < 0 and Vector2((p.x-hole.x)/hole.rx,(h+10.)/hole.ry).length() < 1.:
			if pts.size()>1:
				strip.append_geo(W._sweep(pts,normals,r,r,2.,false,1,6))
			pts.clear()
			normals.clear()
		else:
			pts.append(p)
			normals.append(Vector3(sin(a),0,cos(a)))
	if pts.size()>1:
		strip.append_geo(W._sweep(pts,normals,r,r,2.,false,1,6))
	d.emit(strip,color)

static func _bottom(d,body) -> void:
	if d.hero == "Bobo":
		body.table = [[-31,5.2],[-22,6.8],[-12,4.]]
		# 裆片从前腹绕过臀底，在后腰尾孔以下收进外裤。左右端藏在裤脚内侧。
		var gusset = [
			{"y":-31.8,"rx":.1,"rz":.1,"cz":2.},
			{"y":-31.8,"rx":14.,"rz":17.,"cz":2.},
			{"y":-31.1,"rx":19.,"rz":23.,"cz":3.},
			{"y":-29.6,"rx":20.,"rz":27.,"cz":4.},
			{"y":-27.,"rx":21.,"rz":30.,"cz":4.},
			{"y":-24.,"rx":22.,"rz":32.,"cz":4.},
			{"y":-22.,"rx":22.,"rz":31.,"cz":4.}]
		d.emit(W._loft(gusset,48),"182846",.32)
		var rows = [{"y":-30.9,"arch":5.1,"add":-1.},{"y":-30.1,"arch":5.3},
			{"y":-27.,"arch":3.4},{"y":-24.,"arch":2.},{"y":-21.},{"y":-18.},{"y":-14.},{"y":-12.}]
		# 先取臀底以上的截面，再将两条裤腿的翻边向下放出。
		var cuff = func(p):
			p.y -= 2.1 * (1. - smoothstep(-30.9,-27.,p.y))
			return p
		d.emit(W._loft_shell(body,rows,96,_holes(d)),NAVY,.72,0,CREAM,null,Transform3D.IDENTITY,cuff)
		for side in [-1,1]:
			d.emit(W._patch(body,side*1.12,-23.,3.1,12.,1.,.45,1.1),GOLD)
		for k in 48:
			var a = TAU*k/48.
			if absf(sin(a))>.24:
				d.emit(W._box_patch(W.PatchMap.new(body,a,-27.,.4),Vector2.ZERO,Vector2.RIGHT,1.7,.4,.6),"b6a995")
		return
	var s = Skirt.new()
	s.field = body.field
	var plaid = d.hero=="Bibi"
	_layer(d,s,[[-30,-3],-30,-28,-25,-22,-20,-18,-16,-14,-11,[-9,-3]],"bc2438" if plaid else "c4213d",2 if plaid else 3)
	if d.hero=="Nobi":
		_layer(d,s,[[-31,-2],[-31,1.],[-30,2.5],[-27,2.5],[-25,1.],[-25,-1]],CREAM)
	else:
		_around(d,s,-28.8,.25,WINE,1.)
		_around(d,s,-25.,.4,GOLD if plaid else "ffbcaf",.57)
		if plaid:
			_around(d,s,-20.,.3,"28563c",1.25)

static func _cape(d,s) -> void:
	var elf = d.hero=="Bibi"
	var ginger = d.hero=="Banban"
	var color = PINE if elf else ("c57c47" if ginger else RED)
	s.table = [[-20,13.],[-15,11.],[-9,8.],[2,5.],[11,4.],[17,1.]]
	var hem = func(y,a):
		var rise = 9.*exp(-pow(absf(a)*4.6,2.))
		if elf:
			rise = 7.*absf(sin(8.*a))
		return y+rise*clampf((2.-y)/19.,0.,1.)
	_layer(d,s,[[-17,-4],-17,-15,-13,-11,-8,-5,-2,1,4,8,12,16,[19,-3]],color,0,hem)
	var h = _holes(d)[0]
	d.emit(W._tail_rim(s,h.x,h.y,h.rx,h.ry,2.1 if ginger else 1.75),color)
	if ginger:
		_around(d,s,-11.,.55,CREAM,1.65,func(y,a):return hem.call(y,a)+2.4*sin(14.*a))
		for k in 36:
			var a = TAU*k/36.
			_oval(d,Transform3D.IDENTITY,s.pt(.8,a,.7),Vector3.ONE*1.5,CREAM,0.,0.)
	elif elf:
		_around(d,s,-16.4,.45,GOLD,.92,hem)
		_around(d,s,4.,.45,GOLD,1.25,func(y,a):return y-5.*absf(sin(a*4.)))
	else:
		_layer(d,s,[[6,-1],[6,1],[8,3.5],[12,4],[15,2],[17,-2]],CREAM)
		_layer(d,s,[[-18,-2],[-18,1],[-16,2],[-14,1],[-13,-1]],CREAM,0,hem)
		for k in 62:
			var a = TAU*k/62.
			if absf(sin(a))<.32:continue
			var patch = W.PatchMap.new(s,a,hem.call(-9.,a),.75)
			d.emit(W._box_patch(patch,Vector2.ZERO,Vector2.RIGHT,1.7,.4,.6),CREAM)
	var xf = W._place(Vector3.ZERO,s.pt(-1,0,2))
	for side in [-1,1]:
		_oval(d,xf,Vector3(9.5*side,1,0),Vector3(10,6.6,5),RED if ginger or elf else WINE,side*.36,.72)
		_cord(d,xf,[Vector3(side*3,0,4),Vector3(side*11,1,5)],.65,"f76c5e")
	_bell(d,xf,Vector3(0,-4,6),6.)
	if elf:
		_bell(d,xf,Vector3(0,-12,9),8.)

static func _soldier(d,s) -> void:
	s.table = [[-19,10],[-15,9.],[0,6.],[12,4.],[17,1.]]
	_layer(d,s,[[-18,-4],-18,-16,-14,-11,-8,-5,-2,1,5,10,14,[17,-2]],NAVY)
	d.emit(W._tail_rim(s,0,-10,14,12,1.6),NAVY)
	_around(d,s,-16.5,.45,GOLD,.98)
	_layer(d,s,[[4,-1],[5,2.],[10,3.],[16,2.],[19,-3]],RED)
	for side in [-1,1]:
		var placket = side*.62
		d.emit(W._patch(s,placket,-5.,2.2,23.,1.,.6,.9),GOLD)
		# 袖口短环贴肩，不跟着抬起的手掌跑。
		var sleeve = W._place(Vector3(0,0,-side*PI/2.),Vector3(side*54,3,10))
		d.emit(W._loft([{"y":-5,"rx":16,"rz":19},{"y":4,"rx":16,"rz":17},
			{"y":10,"rx":14,"rz":14},{"y":10,"rx":12,"rz":12}],32),NAVY,.5,0,CREAM,null,sleeve)
		d.emit(W._loft([{"y":7,"rx":15.5,"rz":16},{"y":9,"rx":14.9,"rz":15}],32),GOLD,0.,0,CREAM,null,sleeve)
		var xf = W._place(Vector3(0,0,-side*.1),Vector3(side*49,11,28))
		_oval(d,xf,Vector3.ZERO,Vector3(16,4.5,14),GOLD,0.,.65)
		for i in 16:
			var a = TAU*i/16.
			_oval(d,xf,Vector3(13.5*sin(a),-5,12*cos(a)),Vector3(1.9,5,1.9),"e39b35",0.,.26)
	for y in [-2,-11]:
		d.emit(W._patch(s,0,y,25.,2.2,1.,.8,1.),GOLD)
		for side in [-1,1]:
			var p = s.pt(y,.29*side,2.)
			_oval(d,Transform3D.IDENTITY,p,Vector3.ONE*3.5,GOLD,0.,.6)

static func _post(d,s,slot) -> void:
	if slot == 4:
		s.table = [[-94,4.],[-88,6.],[-80,5.]]
		_layer(d,s,[[-94,-1],-93,-91,-89,-86,-83,-80,[-78,-2]],NAVY)
		return
	if slot == 3:
		s.table = [[-50,5.],[-45,8.],[-36,7.8],[-32,4.]]
		_layer(d,s,[[-51,-1],-50,-48,-44,-37,-34,-32,[-32,-4]],PINE,5)
		_around(d,s,-43,.45,"96ac52",.72)
		return
	s.table = [[-84,6.],[-76,7.],[-60,5.],[-43,4.]]
	_layer(d,s,[[-85,-4],-84,-82,-79,-76,-72,-66,-60,-54,-48,[-43,-1]],RED,5)
	_around(d,s,-82,.4,WINE,1.25)
	# 一根连续的皮带从左肩绕过后背，在右前胯处被包身盖住。
	var strap = func(y,a):return y-14.*sin(a+.38)
	_layer(d,s,[[-66,.55],[-66,2.],[-60,2.],[-60,.55]],"854833",0,strap,.44)
	for y in [-65.,-61.]:
		_around(d,s,y,2.25,"bb754c",.42,strap)
	var xf = Transform3D(Basis.from_euler(Vector3(-.28,.51,.08)),s.pt(-71,.58,6.5))
	d.emit(W._extrude(W._rr_poly(34,21,2.8),8.),"dda665",.85,0,CREAM,null,xf*W._place(Vector3.ZERO,Vector3(0,0,4)))
	var flap = PackedVector2Array([Vector2(-16,10),Vector2(-16,7),Vector2(0,-2),Vector2(16,7),Vector2(16,10)])
	d.emit(W._extrude(flap,1.5),CREAM,.53,0,CREAM,null,xf*W._place(Vector3.ZERO,Vector3(0,0,4.6)))
	_oval(d,xf,Vector3(0,-1,6),Vector3(3.6,3.6,1.7),RED,0.,.55)
