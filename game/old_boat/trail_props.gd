extends "res://old_boat/ink.gd"

## 河道小径的独立景物。原点在树根、物件底部或野餐布中央，方便与伙伴按脚底排序。
const Props = preload("res://old_boat/props.gd")
const BARK := Color("985939")
const OAK := Color("c77a46")
const GOLD := Color("e9a866")
const LIGHT := Color("ffdb94")
const ROPE := Color("f5c576")
const RED := Color("d45039")
const PAPER := Color("fff1cb")
const DEEP := Color("304745")
const MOSS := Color("658246")
const SAGE := Color("91ac51")
const BUD := Color("cbcf65")
const SNOW := Color("fff6e0")
var kind: String


func _init(item := "tree") -> void:
	kind = item


func _ready() -> void:
	# 近看时仍和船上的信、春饼、提手使用同一份原画。
	match kind:
		"tree": _place("letter",Vector2(74,-106),0.45,0.13)
		"picnic":
			_place("cake",Vector2(28,5),0.55,-0.11)
			_place("cake",Vector2(40,-3),0.54,0.05)
		"basket": _place("cord",Vector2(-17,-26),0.48,-0.09)


func _place(item: String, at: Vector2, factor: float, tilt: float) -> void:
	var prop := Props.new(item)
	prop.position = at
	prop.scale = Vector2.ONE * factor
	prop.rotation = tilt
	add_child(prop)


func _draw() -> void:
	match kind:
		"tree": _tree()
		"fir": _fir()
		"bush": _bush()
		"rock": _rock()
		"sign": _signpost()
		"picnic": _picnic()
		"rod": _fishing()
		"basket": _crate()


func _shadow(rx: float, ry: float) -> void:
	var key := Vector2(rx,ry)
	if not _shadows.has(key):
		_shadows[key] = Foliage.new(70).shade(key,kind == "fir" or kind == "tree")
	draw_mesh(_shadows[key],null)


func _leaf(at: Vector2, angle: float, size: float, fill: Color) -> void:
	draw_set_transform(at,angle,Vector2.ONE*size)
	curve([0,0,-8,-4,-7,-12,1,-18, 6,-11,8,-4,0,0],fill,1.5,DEEP)
	line(Vector2(0,-1),Vector2(0,-9),Color("f7eaa2"),1.3)
	draw_set_transform(Vector2.ZERO)


func _sprig(p: Vector2, size: float) -> void:
	_leaf(p,-0.97,size*0.82,SAGE)
	_leaf(p,0.89,size*0.92,BUD)
	_leaf(p,-0.12,size,Color("b1c75a"))


func _tree() -> void:
	_shadow(99,30)
	# 老干分成三股。深色背光面沿树根弯到右边。
	curve([-60,1,-44,-13,-21,-22,-30,-73, -40,-120,-89,-115,-98,-191,
		-77,-154,-67,-152,-44,-145, -62,-175,-27,-213,-47,-251,
		-6,-228,-36,-180,-9,-161, 8,-172,21,-197,20,-249,
		50,-216,24,-178,22,-159, 60,-161,80,-169,86,-213,
		108,-159,65,-142,39,-123, 15,-101,3,-46,47,-13,
		71,-2,64,8,22,-3, 16,7,13,14,4,9, -17,-9,-38,10,-60,1],Color("724432"),2.4,WOOD)
	curve([-54,0,-14,-26,-15,-78,-50,-120, -12,-92,-41,-147,-31,-174,
		-8,-114,31,-164,67,-156, 14,-123,2,-141,0,-81,
		4,-33,-9,-36,10,5, -21,-14,-33,4,-54,0],Color("a26a42"),0)
	for i in 10:
		var x := -26+i*3
		var a := -106+i%3*14
		arc_line([x-5,a,x+9,a+13,x-8,-43,x+4,-12],Color("f3ba632e") if i%2 else Color("5c332829"),1.2+i%3*0.76)
	for path in [[-43,-9,-19,-20,-26,-42,-24,-50],[-11,-27,-9,-15,-4,-7,3,3],
			[21,-88,11,-54,22,-25,41,-10],[-53,-137,-34,-127,-34,-119,-23,-114],
			[6,-108,9,-122,17,-127,37,-140],[-12,-146,-9,-131,-5,-128,-5,-120]]:
		arc_line(path,Color("754031"),2.6)
	arc_line([-42,-7,-8,-26,-34,-82,-30,-90],GOLD,3.5)
	arc_line([10,-101,10,-124,27,-128,49,-145],GOLD,3)
	arc_line([15,-59,20,-27,45,-22,46,-14],Color("5b38404f"),5)
	arc_line([-55,-149,-28,-125,-43,-126,-24,-118],Color("e9ab688e"),3)
	arc_line([14,-35,8,-44,8,-24,16,-17],Color("d896585e"),2)
	for p in [Vector2(-14,-115),Vector2(-10,-111),Vector2(-17,-33),Vector2(26,-18),Vector2(12,-81)]:
		line(p,p+Vector2(1,4),Color("fce0958e"),1.9)
	# 树洞下缘留一圈浅色年轮。
	curve([-24,-54,-29,-93,-4,-106,6,-88, 21,-65,-6,-32,-24,-54],GOLD,2.6,WOOD)
	curve([-19,-60,-23,-91,-4,-97,2,-84, 11,-67,-9,-47,-19,-60],Color("432b32"),2.2,WOOD)
	arc_line([-16,-59,-11,-62,-5,-62,-1,-64],BARK,3)
	_sprig(Vector2(-38,-3),1.16)
	_sprig(Vector2(35,1),0.88)
	# 萌芽的细枝沿树冠两侧垂下，给信留出空隙。
	for strand in [[-112,-182,76],[-91,-169,92],[-67,-179,59],[50,-184,50],[97,-190,70],[117,-197,93]]:
		var base := Vector2(strand[0],strand[1])
		var h: int = strand[2]
		var path := Art._curve([0,0,10,20,-13,h-18,-6,h],base)
		draw_polyline(path,Color("527438"),1.7,true)
		for k in range(2,13,2):
			var tip := path[k]+Vector2(8 if k%4 else -9,14)
			var side := (tip-path[k]).orthogonal().normalized()*3.8
			var p := path[k].lerp(tip,0.52)
			draw_polygon([path[k],p+side,tip,p-side],[MOSS,BUD,SAGE,Color("54723e")])
	arc_line([67,-158,66,-138,75,-130,75,-118],WOOD,4)
	arc_line([67,-158,66,-138,75,-130,75,-118],ROPE,2)
	poly([70,-135,60,-122,69,-125,77,-132,86,-122,85,-134,75,-139],RED,1.6)
	oval(73,-134,5,4,RED,1.5,WOOD)
	for crown in [[-72,-200,1.03,0.03],[62,-220,1.13,0.17],[-17,-245,1.16,-0.08],
			[-33,-202,0.76,-0.16],[38,-196,0.73,0.09]]:
		draw_set_transform(Vector2(crown[0],crown[1]),crown[3],Vector2.ONE*crown[2])
		_crown(crown[0])
	draw_set_transform(Vector2.ZERO)


# 共享同一组笔触网格。每棵松树的枝条与针叶合成一次绘制，风在顶点上吹动叶梢。
class Foliage:
	var rng := RandomNumberGenerator.new()
	var points := PackedVector2Array()
	var colors := PackedColorArray()

	func _init(seed_value: int) -> void:
		rng.seed = seed_value

	func _triangle(a: Vector2,b: Vector2,c: Vector2,ca: Color,cb: Color,cc: Color) -> void:
		points.append(a)
		points.append(b)
		points.append(c)
		colors.append(ca)
		colors.append(cb)
		colors.append(cc)

	# 尖头笔触，从背光处往外挑出受光的叶尖。
	func _stroke(base: Vector2,end: Vector2,width: float,root: Color,tip: Color) -> void:
		var axis := end-base
		var side := axis.orthogonal().normalized()*width
		var center := base+axis*0.46
		var left := root.lerp(tip,0.76)
		var right := root.lerp(tip,0.33)
		_triangle(base,center+side,center-side,root,left,right)
		_triangle(center+side,end,center-side,left,tip,right)

	func _tuft(p: Vector2,r: Vector2,inside: Color,edge: Color) -> void:
		var last := p+r*Vector2.RIGHT
		for i in range(1,13):
			var next := p+Vector2.from_angle(TAU*i/12)*r*(1.0 if i == 12 else rng.randf_range(0.79,1.19))
			_triangle(p,last,next,inside,edge,edge)
			last = next

	func _mesh(leaves := false,canopy := false) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_COLOR] = colors
		if leaves:
			# 标出笔触密集的区域供风着色器在玩家走到树后时修正透明度。
			var uv := PackedVector2Array()
			uv.resize(points.size())
			uv.fill(Vector2(2.0,float(canopy)))
			arrays[Mesh.ARRAY_TEX_UV] = uv
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return mesh

	func shade(size: Vector2,tall: bool) -> ArrayMesh:
		var ink := Color("1b3536")
		var clear := Color(ink,0)
		_tuft(Vector2(5,0),size*1.2,Color(ink,0.49),clear)
		_tuft(Vector2.ZERO,size*0.53,Color("1f2423a8"),clear)
		if tall:
			# 午后太阳偏西北，层层枝条向树的右下方投下破碎的影子。
			for i in 7:
				var center := Vector2(0.32+i*0.25,0.35+i*0.19)*size
				var span := size*(1.24-0.13*i)
				_tuft(center,span*1.33,Color(ink,0.17),clear)
				for j in 7:
					var p := center+Vector2.from_angle(j*2.4)*span*Vector2(0.39,1.0)
					_tuft(p,span*Vector2(0.5,0.72),Color(ink,0.095),clear)
		return _mesh()

	func crown() -> ArrayMesh:
		var deep := Color("294b3a")
		var middle := Color("6f933f").lerp(Color("8caa4b"),rng.randf())
		var sun := Color("d2d864")
		_tuft(Vector2(0,3),Vector2(52,34),middle,deep)
		for i in 13:
			var center := Vector2.from_angle(i*2.41)*Vector2(42,25)*sqrt((i+1)/13.0)
			var light := clampf(0.48-center.x*0.005-center.y*0.013,0.0,1.0)
			var base := deep.lerp(middle,light*0.78)
			var tip := middle.lerp(sun,light*0.94)
			_tuft(center,Vector2(21,15),tip,base)
			for j in 23:
				var q := center+Vector2.from_angle(j*2.4)*sqrt(rng.randf())*Vector2(21,14)
				var leaf := Vector2(rng.randf_range(-7,7)+q.x*0.08,rng.randf_range(-11,4)+q.y*0.12)
				var tone := base.lerp(tip,rng.randf_range(0.1,1.0))
				_stroke(q,q+leaf,rng.randf_range(1.3,3.3),tone,tone.lerp(Color("ffeb87"),0.24*light))
		return _mesh(true,true)

	func pine() -> ArrayMesh:
		var lean := rng.randf_range(-11,11)
		var shadow := Color("173f41")
		var pine_green := Color("356e58").lerp(Color("547948"),rng.randf())
		var sun := Color("b3c86a")
		var snow := rng.randf_range(0.07,0.48)
		_stroke(Vector2(1,-13),Vector2(lean,-237),13,Color("462f2c"),shadow)
		# 侧枝向外下垂，朝向镜头的枝条更短。上层与下层错开，避免等距的伞形。
		for tier in 10:
			var h := 66.0+tier*18.4
			var width := 78.0*(1.0-pow(tier/10.6,1.48))
			var root := Vector2(lean*pow(h/244,1.8),-h)
			var foliage := pine_green.lerp(Color("668b59"),tier*0.046)
			for side in [-1.0,1.0,-0.42,0.45,0.08]:
				var factor := rng.randf_range(0.77,1.11)
				var angle := float(side)+rng.randf_range(-0.13,0.13)
				var drop := rng.randf_range(21,36)+(1.0-absf(angle))*13
				var branch := Vector2(width*factor*angle,drop*(1.0-0.045*tier))
				var light := clampf(0.48-angle*0.28+tier*0.025+rng.randf_range(-0.15,0.15),0.0,1.0)
				var end := root+branch
				var tint := shadow.lerp(foliage,light)
				_stroke(root-Vector2(0,14),end,15-tier*0.82,shadow,tint)
				# 针叶在每个枝端成簇，末端抬起，靠近根部的枝条留在阴影里。
				for j in 7:
					var t := (j+1)/7.0
					var p := root+branch*t
					p.y += sin(t*PI)*6
					var half_span := (1.0-0.041*tier)*rng.randf_range(0.78,1.14)
					var tip := foliage.lerp(sun,light*(0.24+0.28*t))
					var base := tint.lerp(shadow,0.43)
					_tuft(p,Vector2(14,10)*half_span,tint,base)
					for n in 6:
						var offset := Vector2(rng.randf_range(-7,7),rng.randf_range(-8,7))*half_span
						var point := p+offset
						var dir := Vector2(angle*10+offset.x*0.87,offset.y*1.36+rng.randf_range(0,10))
						var color := tint.lerp(tip,clampf(0.41-offset.y*0.11+rng.randf_range(-0.21,0.22),0,1))
						_stroke(point-dir*0.55,point+dir,3.5*half_span,base,color)
					if j > 3 and rng.randf() < snow*0.25:
						_frost(p-Vector2(0,6),half_span)
		for i in 15:
			var p := Vector2(lean,-243+rng.randf_range(0,14))
			_stroke(p,p+Vector2(rng.randf_range(-13,13),rng.randf_range(-7,14)),3,pine_green,sun)
		_frost(Vector2(lean,-236),0.86)
		return _mesh(true)

	func _frost(at: Vector2,s: float) -> void:
		for i in 4:
			var offset := Vector2(i*4-6,rng.randf_range(-3,3))*s
			var p := at+offset
			var span := Vector2(8,4.7)*s
			_tuft(p,span,Color("b2c9c5"),Color("779d9f"))
			_tuft(p-Vector2(1,2.2)*s,span*0.94,Color("fdf7da"),Color("dbe9da"))

	func stones() -> ArrayMesh:
		for block: Vector3 in [Vector3(-10,-4,1.0),Vector3(28,0,0.6),Vector3(-39,2,0.38)]:
			var p := Vector2(block.x,block.y)
			var extent := Vector2(rng.randf_range(30,37),rng.randf_range(38,49))*block.z
			var slate := Color("70605b").lerp(Color("525e60"),rng.randf())
			var sun := Color("dfbf92")
			var shade := slate.darkened(0.36)
			_tuft(p+Vector2(9,0),extent*Vector2(1.41,0.43),Color("212a32ad"),Color("212a3200"))
			# 顶面、向阳面、侧面沿同一圈棱线衔接。
			var top := p-extent*Vector2(0.19,1.02)
			var left := p-extent*Vector2(0.98,0.59)
			var center := p+extent*Vector2(0.27,-0.45)
			var right := p+extent*Vector2(0.91,-0.72)
			var foot := p+extent*Vector2(0.32,0.078)
			var ll := p+extent*Vector2(-1.08,-0.08)
			var lr := p+extent*Vector2(1.04,-0.14)
			_triangle(top,p+extent*Vector2(0.51,-0.93),right,sun,sun.darkened(0.15),slate)
			_triangle(top,left,center,sun,sun.darkened(0.12),sun.darkened(0.21))
			_triangle(top,center,right,sun,sun.darkened(0.21),slate)
			_triangle(center,right,lr,slate,slate.darkened(0.1),shade)
			_triangle(center,lr,foot,slate,shade,shade)
			_triangle(left,center,foot,sun.darkened(0.12),slate.lightened(0.28),shade)
			_triangle(left,ll,foot,sun.darkened(0.12),slate,shade)
			for i in 17:
				var stem := left.lerp(center,rng.randf())
				var streak := stem+Vector2(-6,rng.randf_range(2,14))*block.z
				_stroke(stem,streak,1.2*block.z,Color(sun,0.42),Color(slate,0.2))
			for j in 26:
				var pos := top+Vector2(rng.randf_range(-0.46,0.65),rng.randf_range(0.12,0.31))*extent
				var r := Vector2(rng.randf_range(3,12),rng.randf_range(3,9))*block.z
				_tuft(pos,r,Color("719650"),Color("414e38"))
				_tuft(pos-0.27*r,r*0.82,Color("c3cf70"),Color("6e8c41"))
		for i in 16:
			var pos := Vector2(rng.randf_range(-13,12),rng.randf_range(2,6))
			_stroke(pos,pos+Vector2(rng.randf_range(-12,10),rng.randf_range(-19,-4)),2.5,Color("415537"),Color("b7c654"))
		return _mesh()


static var _canopies := {}
static var _pines := {}
static var _shadows := {}
static var _boulders := {}


func _crown(offset := 0) -> void:
	var index := posmod(hash(position)+offset,6)
	if not _canopies.has(index):
		_canopies[index] = Foliage.new(index+723).crown()
	draw_mesh(_canopies[index],null)


func _fir() -> void:
	_shadow(62,21)
	poly([-11,-89,10,-89,13,-8,24,0,9,-2,2,4,-22,0,-11,-16],Color("654537"),1.5,Color("44362f"))
	poly([-10,-55,3,-58,1,-19,-4,-5,-16,-1,-9,-12],Color("996743"),0)
	for i in 4:
		var x := -9+i*4
		arc_line([x,-36,x+1,-24,x+3,-14,x*1.42,-6],Color("d9955d") if i<2 else Color("533934"),1.6)
	var index := posmod(hash(position),7)
	if not _pines.has(index):
		_pines[index] = Foliage.new(index+4327).pine()
	draw_mesh(_pines[index],null)


func _bush() -> void:
	_shadow(49,14)
	draw_set_transform(Vector2(0,-28),0,Vector2(0.82,0.73))
	_crown()
	draw_set_transform(Vector2.ZERO)
	for p in [Vector2(-15,-24),Vector2(26,-13),Vector2(-7,-17)]:
		oval(p.x,p.y,3.8,4,Color("ef9755"),1.1,Color("984c37"))
		oval(p.x-1,p.y-1,1.6,1.6,Color("ffe699"))


func _rock() -> void:
	var index := posmod(hash(position),5)
	if not _boulders.has(index):
		_boulders[index] = Foliage.new(index+223).stones()
	draw_mesh(_boulders[index],null)


func _signpost() -> void:
	_shadow(41,12)
	poly([-11,-110,5,-115,9,-1,-7,3],OAK,2.6)
	line(Vector2(-5,-31),Vector2(-3,-6),GOLD,3)
	_sprig(Vector2(-15,1),0.93)
	# 孩子用两种颜色画了回磨坊和去旧船的方向。
	for side in [-1,1]:
		draw_set_transform(Vector2(0,-88 if side == -1 else -48),-0.072*side,Vector2(side,1))
		poly([-44,-17,35,-18,57,-1,34,18,-44,17,-42,8,-46,4],OAK,3)
		poly([-43,-16,34,-17,53,-1,33,12,-42,12,-40,7,-44,2],GOLD,0)
		line(Vector2(-38,-12),Vector2(31,-13),LIGHT,2)
		for x in [-36,34]:
			oval(x,0,2.6,2.6,WOOD)
			oval(x-1,-1,1,1,PAPER)
		if side < 0:
			poly([-21,10,-20,-2,-9,-12,4,-1,4,10],PAPER,1.8)
			arc_line([-24,-2,-19,-6,-13,-10,-9,-13, -7,-9,1,-6,5,-2],RED,4)
			box(Rect2(-16,2,7,8),BARK,1)
			oval(9,1,10,10,Color("56948b"),2,WOOD)
			for i in 3:
				var v := Vector2.from_angle(i*PI/3)*9
				line(Vector2(9,1)-v,Vector2(9,1)+v,PAPER,1.8)
			oval(9,1,3,3,BARK)
		else:
			poly([-23,0,21,-2,14,8,-15,9],Color("40777c"),2)
			poly([-16,0,-15,-7,2,-7,6,-1],PAPER,1.7)
			line(Vector2(-18,-8),Vector2(2,-8),DEEP,2.6)
			line(Vector2(8,-3),Vector2(8,-14),WOOD,1.8)
			poly([9,-14,22,-12,10,-7],RED,1.2)
			arc_line([-22,10,-16,16,-11,7,-2,11, 5,15,13,9,20,10],PAPER,2.3)


func _picnic() -> void:
	# 沿布边两根轴铺格纹，流苏跟着短边走。
	var across := Vector2(16,2.8)
	var down := Vector2(-6,11)
	var start := -(10*across+7*down)*0.5
	var corners := PackedVector2Array([start,start+10*across,-start,start+7*down])
	shape(corners,Color("f6b088"),6,Color("52373273"))
	for i in 10:
		for j in 7:
			var p := start+across*i+down*j
			var tint: Color = [PAPER,Color("efab84"),Color("cd5c43")][i%2+j%2]
			draw_colored_polygon([p,p+across,p+across+down,p+down],tint)
	for i in 19:
		for d in [-1,1]:
			var p: Vector2 = (start+across*(0.24+i*0.52))*d
			line(p,p-down*d*0.33,RED if i%2 else PAPER,2)
	# 柳条篮和篮里露出来的两只红果。
	oval(-29,-7,43,14,Color("62433958"))
	arc_line([-57,-30,-64,-79,-4,-74,-7,-26],WOOD,8)
	arc_line([-57,-30,-64,-79,-4,-74,-7,-26],GOLD,4)
	oval(-31,-34,34,14,BARK,3,WOOD)
	for p in [Vector2(-42,-38),Vector2(-22,-39)]:
		oval(p.x,p.y,11,11,RED,2,WOOD)
		oval(p.x-3,p.y-5,3,2,PAPER)
		_leaf(p-Vector2(0,9),0.8,0.65,MOSS)
	curve([-65,-33,-54,-19,-9,-17,3,-33, 0,-26,-2,-16,-6,-10,
		-16,0,-48,-2,-56,-11],OAK,2.6,WOOD)
	for i in 7:
		var x := -57+i*8
		var y := -22-absf(x+31)*0.21
		line(Vector2(x,y),Vector2(x*0.83-5,y+15),GOLD,2.8)
	for i in 3:
		var y := -32+i*6
		arc_line([-63+i*2,y,-49,y+13,-16,y+15,1-i*2,y+1],LIGHT if i==0 else BARK,2.5)
	oval(33,8,43,21,Color("673d385a"))
	oval(32,4,40,19,PAPER,2.4,DEEP)
	oval(32,4,34,15,Color("b5d5b3"),1.6,DEEP)
	oval(-1,29,6,5,RED,1.5,WOOD)
	_leaf(Vector2(-1,25),-1.3,0.55,MOSS)


func _fishing() -> void:
	_stool()
	_pole()
	arc_line([101,-87,100,-68,94,-34,99,-12],DEEP,1.4)
	_bobber()


func _stool() -> void:
	_shadow(49,13)
	# 木凳、搪瓷桶和伸出岸边的细竿。
	for x in [-32,0]:
		for y in [-8,4]:
			var top := Vector2(x,-37+y)
			var foot := Vector2(x*1.22+4,y-4)
			line(top,foot,WOOD,10)
			line(top,foot,GOLD,5)
	oval(-16,-35,29,13,BARK,2.5,WOOD)
	oval(-16,-40,29,12,GOLD,2.5,WOOD)
	arc_line([-36,-45,-24,-49,-7,-50,4,-44],LIGHT,2.5)
	oval(-15,-39,10,4,OAK,1.6,BARK)
	arc_line([2,-30,-1,-62,46,-62,43,-31],WOOD,3)
	curve([1,-30,7,-31,28,-31,43,-30, 42,-19,40,-11,38,-4,
		34,5,13,5,6,-4],Color("56898c"),2.6,DEEP)
	line(Vector2(10,-25),Vector2(13,-7),Color("9cc9b3"),4)
	oval(22,-31,22,9,PAPER,2.8,DEEP)
	oval(22,-31,18,6,Color("386370"))
	oval(22,-29,16,4,Color("8dd4ca"))
	line(Vector2(18,-29),Vector2(26,-30),SNOW,2.2)


func _pole() -> void:
	arc_line([-36,-41,-4,-57,68,-105,102,-87],WOOD,5)
	arc_line([-35,-42,-4,-58,68,-106,102,-88],GOLD,2.4)
	line(Vector2(-36,-41),Vector2(-12,-54),WOOD,8)
	line(Vector2(-36,-41),Vector2(-12,-54),RED,4)
	for i in 4:
		line(Vector2(-15+i*3,-55-i*1.55),Vector2(-12+i*3,-50-i*1.55),PAPER,1.7)


func _bobber() -> void:
	oval(99,-12,6,8,PAPER,2,DEEP)
	oval(99,-15,5.5,4.5,RED)
	line(Vector2(99,-18),Vector2(99,-24),RED,2)


func _crate() -> void:
	_shadow(51,15)
	poly([-52,-45,-28,-61,49,-54,46,-9,25,4,-47,-2],BARK,2.8)
	poly([-52,-45,-28,-61,49,-54,29,-37],GOLD,2.6)
	poly([-42,-46,-26,-56,39,-51,26,-42],WOOD,1.5)
	poly([-37,-47,-44,-75,-32,-80,-21,-45],OAK,2.5)
	poly([-23,-48,-21,-84,-2,-82,-5,-45],GOLD,2.3)
	line(Vector2(-16,-79),Vector2(-17,-55),LIGHT,3)
	line(Vector2(-37,-70),Vector2(-31,-50),LIGHT,2.4)
	# 孩子插在木料间的小风车。
	line(Vector2(14,-36),Vector2(23,-73),WOOD,4)
	for i in 4:
		draw_set_transform(Vector2(23,-69),i*PI*0.5+0.24)
		poly([0,0,-14,-15,2,-17,5,-10],PAPER if i%2 else RED,1.8)
		poly([0,0,2,-17,5,-10],Color("963c3550"),0)
	draw_set_transform(Vector2.ZERO)
	oval(23,-69,4,4,LIGHT,1.6,WOOD)
	poly([-52,-45,29,-37,25,4,-47,-2],OAK,2.6)
	line(Vector2(-45,-40),Vector2(23,-34),GOLD,3)
	line(Vector2(-48,-22),Vector2(26,-16),WOOD,2.4)
	line(Vector2(-45,-20),Vector2(24,-14),GOLD,2)
	line(Vector2(29,-17),Vector2(45,-27),WOOD,1.8)
	for p in [Vector2(-45,-36),Vector2(21,-29),Vector2(-41,-8),Vector2(19,-3)]:
		oval(p.x,p.y,2,2,WOOD)
	shape(Art.star(Vector2(9,-22),9,5,0.52),LIGHT,1.4,WOOD)
	_sprig(Vector2(42,0),0.8)
