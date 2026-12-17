extends Node3D

## 原镇通过空地复核后的树根与院落底脚是唯一位置来源。松树独立投影和淡出，共用同款网格。
const Kit = preload("res://mill_3d/kit.gd")
const Land = preload("res://mill_3d/town/landscape.gd")
const Plan = preload("res://mill_3d/town/plan.gd")
const OAK := Color("a8643a")
const END := Color("68402d")
const BOARD := Color("d19555")
const BRONZE := Color("c88644")
const IRON := Color("303b3a")
const COPPER := Color("38766e")
const STONE := Color("a69371")
const FLOWERS := [Color("ef5237"),Color("fff3c2"),Color("ffb62e"),Color("b4a1ff"),Color("fa8087")]
const BULB := 92./Plan.M
var bulbs := PackedVector3Array()
var _wind := ShaderMaterial.new()
var _glass := StandardMaterial3D.new()
var _templates := {}
var _k := Kit.new()


func build(land: Land) -> void:
	_wind.shader = preload("res://mill_3d/groves.gdshader")
	_glass.albedo_color = Color("ffbb5a")
	_glass.emission_enabled = true
	_glass.emission = Color("ffaf39")
	set_night(0.)
	for item in land.forest:
		var kind: String = item.get("kind")
		_place(kind,item.position,hash(item.position)%7,item.scale.x)
	for prop in land.yard.placed:
		var scale_m := 1.
		if prop.kind=="pine": scale_m = .71+.1*sin(prop.index*1.72)
		_place(prop.kind,prop.point,prop.index,scale_m)
	_outskirts(land)
	_templates.clear()


# 镇界外的布景沿用地表的边缘取样，水道和路口按实际宽度留出连续缺口。
# 山坡分块烘焙，转到镇边时和近处松树共用遮挡处理，不加入城内的碰撞或导航。
const BOUNDS := Plan.EXTENT/Plan.M
var _outlets: Array[Dictionary] = []


func _outskirts(land: Land) -> void:
	for route: Dictionary in land.land.roads+land.land.streams:
		var path: PackedVector2Array = route.points
		var r: float = route.width*.5/Plan.M
		var inside := Rect2(Vector2.ZERO,BOUNDS).grow(-r-6.)
		for i in range(1,path.size()):
			var a := path[i-1]/Plan.M
			var b := path[i]/Plan.M
			if inside.has_point(a) and inside.has_point(b): continue
			_outlets.append({"a":a,"b":b,"r":r})
	var rng := RandomNumberGenerator.new()
	rng.seed = 230618
	for iz in range(-1,8):
		for ix in range(-1,10):
			if ix>=0 and ix<9 and iz>=0 and iz<7: continue
			# 东西各 20 米一片，南北按原图 136 米分为七片。
			var step := Vector2(2.,BOUNDS.y/70.)
			var from := Vector2(ix,iz)*10.*step
			_hillside(from,step,rng)
			var rim := _k.bake(self)
			rim.name = "Pine_Ridge_%d_%d"%[ix,iz]
			_k = Kit.new()
	_outlets.clear()


func _clearance(p: Vector2) -> float:
	var edge := p.clamp(Vector2.ZERO,BOUNDS)
	var d := 12.
	for lane in _outlets:
		var nearest := Geometry2D.get_closest_point_to_segment(edge,lane.a,lane.b)
		d = minf(d,nearest.distance_to(edge)-lane.r)
	return d


func _slope(p: Vector2,gap: float) -> Vector3:
	var d := p.distance_to(p.clamp(Vector2.ZERO,BOUNDS))
	# 钟楼西北的山脊最陡，南面野花坡向下游舒展，留出河口的大视野。
	var ridge := 1.-smoothstep(8.,53.,p.distance_to(Vector2(21.,-5.)))
	var low := smoothstep(90.,136.,p.y)
	var roll := sin(p.x*.31+p.y*.17)+.58*cos(p.y*.52-p.x*.125)+.15*sin(p.x*1.47+p.y*.69)
	var height := (3.9+4.5*ridge-2.6*low)*(1.+.42*roll)
	height *= smoothstep(.04,7.+3.*low,d)*smoothstep(1.1,6.,gap)
	if d<.05 or gap<1.1: height = -1.15
	return Vector3(p.x,height,p.y)


func _hillside(origin: Vector2,step: Vector2,rng: RandomNumberGenerator) -> void:
	var points := PackedVector3Array()
	for j in 11:
		for i in 11:
			var p := origin+Vector2(i,j)*step
			var pt := _slope(p,_clearance(p))
			points.append(pt)
			if i==0 or j==0: continue
			var k := points.size()-1
			var a := points[k-12]
			var b := points[k-11]
			var c := points[k]
			var d := points[k-1]
			if maxf(maxf(a.y,b.y),maxf(c.y,d.y))<0.: continue
			var mid := (a+b+c+d)*.25
			var crest := smoothstep(.4,8.,mid.y)
			var grass := Color("77a54b").lerp(Color("b2bd51"),.42+.32*sin(mid.x*.27-mid.z*.35))
			var ink := grass.lerp(Color("558469"),crest*.84)
			if absf(a.y-c.y)>2.7 and mid.y>1.: ink = ink.lerp(Color("898873"),.65)
			_k.tri(a,b,c,ink)
			_k.tri(a,c,d,ink.lightened(.032))
			# 以三角形上的重心坐标确定树根，避免草木悬空。
			if rng.randf()>.67: continue
			var u := rng.randf_range(.16,.84)
			var v := rng.randf_range(.16,.84)
			var root := a*(1.-maxf(u,v))+c*minf(u,v)+(b if u>v else d)*absf(u-v)
			var q := Vector2(root.x,root.z)
			var border := q.distance_to(q.clamp(Vector2.ZERO,BOUNDS))
			if root.y<-.06 or border<1.05 or _clearance(q)<2.45: continue
			var size := rng.randf_range(.55,1.27)
			var clump := sin(q.x*.28+q.y*.4)+cos(q.y*.11-q.x*.21)
			if border>2.45 and rng.randf()<.51+.22*clump:
				if q.y>BOUNDS.y: size *= smoothstep(.8,8.,border)*.81
				_far_fir(root,size,rng)
			else:
				var leaf := Color("468143").lerp(Color("96b544"),rng.randf())
				var w := minf(size,border*.69)
				_k.ball(root,Vector3(1.29,1.17,1.16)*w,leaf,7)
				_k.ball(root+Vector3(.24,.44,.18)*w,Vector3(.84,.86,.93)*w,leaf.lightened(.11),6)


func _far_fir(p: Vector3,s: float,rng: RandomNumberGenerator) -> void:
	var tint := Color("245c51").lerp(Color("608e3c"),rng.randf())
	_k.cylinder(p-Vector3.UP*.13,p+Vector3.UP*(2.1*s),.19*s,END,5)
	for i in 4:
		var base := p+Vector3.UP*(.94+.878*i)*s
		var tip := base+Vector3.UP*(2.02*s)
		var r := (1.44-.247*i)*s
		var tone := tint.lerp(Color("adce55"),.094*i)
		var last := base
		for j in 17:
			var a := j*TAU/16.+i*.58
			var point := base+_radial(a)*r*(1.-.14*(j%2))+Vector3.UP*r*(.24*(j%2)+.08*sin(3.*a))
			if j>0:
				_k.tri(tip,last,point,tone.lightened(.037*(j%2)))
				_k.tri(base,point,last,tone.darkened(.28))
			last = point


func set_night(amount: float) -> void:
	_glass.emission_energy_multiplier = .08+2.65*smoothstep(.13,.55,amount)


func _place(kind: String,point: Vector2,index: int,scale_m: float) -> void:
	var at := Vector3(point.x,0.,point.y)/Plan.M
	if kind=="pine": kind = "fir"
	var variant := posmod(index,7)
	match kind:
		"lamp","cafe": variant = 0
		"flowers","fence": variant = index%10
		"cask": variant = index%4
	var tag := kind+str(variant)
	var obj: MeshInstance3D
	if _templates.has(tag):
		var template: MeshInstance3D = _templates[tag]
		obj = MeshInstance3D.new()
		obj.mesh = template.mesh
		obj.material_override = template.material_override
		add_child(obj)
	else:
		match kind:
			"fir": _pine(variant)
			"bush": _bush(variant)
			"rock": _rock(variant)
			"lamp": _lamp()
			"fence": _fence(variant)
			"flowers": _planter(variant)
			"cask": _barrel(variant)
			"cafe": _cafe()
			_: return
		obj = _k.bake(self)
		_k = Kit.new()
		if kind in ["fir","bush"]: obj.material_override = _wind
		_templates[tag] = obj
	obj.position = at
	obj.scale = Vector3.ONE*scale_m
	obj.name = ("Pine" if kind=="fir" else kind)+"_"+str(get_child_count())
	if kind=="fir": obj.rotation.y = fposmod(point.x*.011+point.y*.017,TAU)
	if kind=="lamp":
		bulbs.append(at+Vector3.UP*BULB)
		var bulb := MeshInstance3D.new()
		if not _templates.has("glass"):
			var lens := CylinderMesh.new()
			lens.height = .549
			lens.bottom_radius = .22
			lens.top_radius = .279
			lens.radial_segments = 6
			lens.material = _glass
			_templates["glass"] = lens
		bulb.mesh = _templates["glass"]
		bulb.position.y = BULB
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		obj.add_child(bulb)


func _radial(a: float) -> Vector3:
	return Vector3(cos(a),0.,sin(a))


func _pine(v: int) -> void:
	_k.cylinder(Vector3.DOWN*.06,Vector3.UP*4.8,.239,END.lightened(.08),9,.064)
	for j in 6:
		var foot := _radial(j*TAU/6.+v)*.42
		foot.z *= .73
		_k.cylinder(Vector3.UP*.63,foot,.159,OAK.darkened(.16+.051*(j%3)),6,.038)
	var green := Color("216953").lerp(Color("618b43"),v/8.)
	var lean := _radial(v*2.4)*(.08+.031*v)
	for tier in 6:
		var y := 1.38+tier*.69
		var radius := 1.59-tier*.213+.052*sin(tier+v)
		var origin := Vector3.UP*y+lean*(tier/5.)
		var tint := green.lerp(Color("aed458"),.062+tier*.071)
		var slices := (10-tier)*4
		var tip := origin+Vector3.UP*(1.58-.095*tier)
		var prev: Array[Vector3] = []
		for i in slices+1:
			# 每一轮枝条略偏开，枝尖下垂，树腰收窄。两层相邻的叶簇之间留暗面。
			var a := TAU*i/slices+v+.45*tier
			var phase := cos(i*PI*.5)
			var reach := radius*(1.+.107*phase+.076*sin(a*3.+tier))
			var ray := _radial(a)*reach
			var edge := origin+ray+Vector3.UP*(.088*sin(a*4.)-.12*phase)
			var row: Array[Vector3] = [
				origin+ray*.61+Vector3.UP*(.49-.065*phase),
				edge,
				edge-ray*.19-Vector3.UP*.117
			]
			if i>0:
				var hue := tint.lightened(.047*sin(i*1.7+v))
				_k.tri(tip,prev[0],row[0],hue.lightened(.038))
				_k.quad(prev[0],prev[1],row[1],row[0],hue)
				_k.quad(prev[1],prev[2],row[2],row[1],hue.darkened(.16))
				_k.tri(origin, row[2],prev[2],hue.darkened(.28))
			prev = row


func _bush(v: int) -> void:
	var green := Color("408343").lerp(Color("95b936"),v/8.)
	for j in 9:
		var dir := _radial(j*2.4+v)
		var radius := .309+.084*sin(j*1.78+v)
		var base := Vector3(.54,.0,.277)*dir+Vector3.UP*(.287+.114*sin(1.6*j))
		_k.ball(base,Vector3(1.,.98,.81)*radius,green.darkened(.047*(j%4)),7)
		_k.ball(base+Vector3.UP*radius*.67,Vector3(.74,.69,.62)*radius,green.lightened(.082),6)
		if j%2==0: _k.ball(base+dir*radius*.77+Vector3.UP*.14,Vector3.ONE*.077,Color("fa9241"),6)
	_k.ball(Vector3.UP*.52,Vector3(.55,.46,.43),green.lightened(.11),8)


func _rock(v: int) -> void:
	for j in 4:
		var p := _radial(j*2.4+v)*Vector3(.37,0.,.16)
		var size := .48-.074*j+.045*sin(v*1.73+j)
		var ink := Color("77776d").lerp(Color("c1b58b"),.21+.12*j+.115*sin(v*3.))
		_k.ball(p,Vector3(1.,.82,.73)*size,ink,7)
		_k.ball(p+Vector3.UP*size*.72,Vector3(.49,.11,.36)*size,Color("799045"),6)


func _lamp() -> void:
	_k.box(Vector3.UP*.08,Vector3(.76,.16,.76),STONE.darkened(.23))
	_k.cylinder(Vector3.UP*.15,Vector3.UP*.42,.376,STONE,8,.208)
	_k.cylinder(Vector3.UP*.4,Vector3.UP*1.57,.129,END,8,.103)
	for h: float in [.436,.608,1.331,1.548]:
		_k.cylinder(Vector3.UP*h,Vector3.UP*(h+.052),.157,BRONZE,8)
	_k.cylinder(Vector3.UP*1.52,Vector3.UP*1.656,.173,IRON,6,.301)
	for j in 6:
		var dir := _radial(j*TAU/6.+PI*.5)
		_k.beam(Vector3.UP*1.63+dir*.225,Vector3.UP*2.24+dir*.293,.036,.036,IRON)
	_k.cylinder(Vector3.UP*2.18,Vector3.UP*2.246,.378,IRON,6)
	_k.cylinder(Vector3.UP*2.23,Vector3.UP*2.477,.371,COPPER,6,.053)
	_k.cylinder(Vector3.UP*2.46,Vector3.UP*2.513,.112,BRONZE,8)
	_k.ball(Vector3.UP*2.578,Vector3(.08,.12,.08),Color("57b99c"),6)


func _fence(v: int) -> void:
	for x: float in [-1.8,0.,1.8]:
		_k.box(Vector3(x,.459,0.),Vector3(.227,.918,.232),OAK)
		_k.cylinder(Vector3(x,.918,0.),Vector3(x,1.107,0.),.164,BOARD,4,.014)
		for y: float in [.29,.734]:
			_k.box(Vector3(x,y,0.),Vector3(.246,.076,.252),IRON)
	for y: float in [.29,.734]:
		_k.box(Vector3(0.,y,.147),Vector3(3.92,.163,.096),BOARD.darkened(.14))
		for x: float in [-1.8,0.,1.8]:
			_k.cylinder(Vector3(x,y,.192),Vector3(x,y,.214),.037,IRON,7)
	_spray(Vector3(-1.54 if v%4==0 else 1.54,0.,.161),v,.82)


func _planter(v: int) -> void:
	for i in 2:
		_k.box(Vector3(0.,.164+i*.24,0.),Vector3(3.18,.223,.713),OAK.lightened(.073*i))
	_k.box(Vector3(0.,.524,0.),Vector3(3.26,.081,.786),END)
	for x: float in [-1.36,-.481,.481,1.36]:
		_k.box(Vector3(x,.277,0.),Vector3(.096,.554,.763),IRON)
		for y: float in [.127,.437]:
			_k.cylinder(Vector3(x,y,.379),Vector3(x,y,.398),.032,BRONZE,7)
	for i in 8: _spray(Vector3(-1.4+i*.4,.549,.068*sin(i*4.)),v+i,.85+.095*cos(i*3.+v))


func _spray(root: Vector3,v: int,s: float) -> void:
	for j in 11:
		var ray := _radial(j*2.4+v)
		var end := root+(ray*.283+Vector3.UP*(.28+.12*sin(1.69*j+v)))*s
		var side := ray.cross(Vector3.UP)*.089*s
		var mid := root.lerp(end,.54)+Vector3.UP*.083*s
		var leaf := Color("49803d").lerp(Color("9cbe41"),(j%5)*.21)
		_k.tri(root,mid-side,end,leaf)
		_k.tri(root,mid+side,end,leaf.darkened(.15))
	for i in 3:
		var top := root+(_radial(i*2.4+v)*.145+Vector3.UP*(.42+.113*cos(i+v)))*s
		_k.beam(root,top,.018,.018,Color("63772e"))
		var tone: Color = FLOWERS[(v+i/2)%FLOWERS.size()]
		for j in 5:
			var dir := _radial(j*TAU/5.+i)
			var front := Basis(Vector3.RIGHT,.57)*dir*.096*s
			var rim := Basis(Vector3.RIGHT,.57)*dir.cross(Vector3.UP)*.045*s
			var edge := top+front+Vector3.UP*.021
			_k.quad(top,edge-front*.38-rim,edge,edge-front*.38+rim,tone)
		_k.ball(top+Vector3.UP*.018,Vector3.ONE*.029,Color("ffd42f"),5)


func _barrel(v: int) -> void:
	for j in 14:
		var a := _radial(j*TAU/14.)
		var b := _radial((j+1)*TAU/14.)
		var tint := OAK.lightened(.092*sin(j*1.8))
		var mid := Vector3.UP*.49
		_k.quad(a*.449,mid+a*.509,mid+b*.509,b*.449,tint)
		_k.quad(mid+a*.509,Vector3.UP+a*.449,Vector3.UP+b*.449,mid+b*.509,tint)
	for y: float in [.097,.457,.842]:
		_k.cylinder(Vector3.UP*y,Vector3.UP*(y+.077),.519 if y>.4 and y<.8 else .483,IRON,14)
	_k.cylinder(Vector3.UP*.972,Vector3.UP*1.012,.457,BOARD,14)
	if v==0:
		_spray(Vector3.UP*1.01,3,1.27)
	else:
		_k.cylinder(Vector3.UP*1.01,Vector3.UP*1.018,.413,Color("4896a0"),14)


func _cafe() -> void:
	for i in 3:
		var x := (i-1)*1.38
		var h := .81 if i==1 else .446
		var r := .791 if i==1 else .384
		for j in 4:
			var d := _radial(j*TAU/4.+PI*.25)
			_k.beam(Vector3(x,0.,0.)+d*r*.85,Vector3(x,h,0.)+d*r*.48,.091,.091,END)
		_k.cylinder(Vector3(x,h-.12,0.),Vector3(x,h,0.),r,OAK,16)
		_k.cylinder(Vector3(x,h,0.),Vector3(x,h+.044,0.),r*.991,BOARD,16)
	_k.box(Vector3(0.,.86,0.),Vector3(.424,.018,1.41),COPPER)
	_k.cylinder(Vector3(0.,.867,0.),Vector3(0.,.915,0.),.322,Color("fef2ce"),14)
	for i in 3:
		_k.ball(Vector3(.12*cos(i*2.1),.958,.117*sin(i*2.1)),Vector3(.117,.075,.109),Color("dd8f36"),7)
	for sign_x: float in [-1.,1.]:
		var base := Vector3(.487*sign_x,.855,.118*sign_x)
		_k.cylinder(base,base+Vector3.UP*.208,.083,COPPER,9,.118)
		_k.cylinder(base+Vector3.UP*.208,base+Vector3.UP*.218,.094,END,9)
