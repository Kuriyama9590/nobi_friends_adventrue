extends RefCounted

## 近处才提交草丛和河石。每种植株共用一个网格，按小块合批，风向和脚步交给顶点处理。
const Plan = preload("res://mill_3d/town/plan.gd")
const Ground = preload("res://mill_3d/town/landscape_ground.gd")
const SIZE := Plan.EXTENT/Plan.M
const FLOWERS := [Color("fff7d3"),Color("ffbe38"),Color("ff845f"),Color("ffc3d7"),Color("adadff")]
enum Kind { GRASS, BLOOM, STONE, WHEAT }
var _rng := RandomNumberGenerator.new()
var _lots := {}
var _wind := ShaderMaterial.new()
var _surface := SurfaceTool.new()


func populate(parent: Node3D,plan: Plan,chart: Image) -> void:
	_rng.seed = 37151
	_wind.shader = preload("res://mill_3d/valley_wind.gdshader")
	stir(PackedVector3Array())
	var blocked: Array[Rect2] = []
	for r in plan.bridges:
		blocked.append(Rect2(r.position/Plan.M,r.size/Plan.M).grow(.16))
	for place: Dictionary in plan.places.values():
		var r: Rect2 = place.rect
		blocked.append(Rect2(r.position/Plan.M,r.size/Plan.M).grow(.15))
		blocked.append(Rect2(place.door/Plan.M-Vector2(.78,.53),Vector2(1.56,1.06)))
	for i in [6,7]:
		var r: Rect2 = Ground.COURTS[i]
		_harvest(r)
		blocked.append(r)
	_scatter(chart,blocked)
	_banks(plan,chart,blocked)
	var stone := SphereMesh.new()
	stone.radial_segments = 7
	stone.rings = 3
	var meshes := [_tuft(false),_flowers(),stone,_tuft(true)]
	for key: Vector3i in _lots:
		var items: Array = _lots[key]
		var patch := MultiMesh.new()
		patch.transform_format = MultiMesh.TRANSFORM_3D
		patch.use_custom_data = true
		patch.mesh = meshes[key.z]
		patch.instance_count = items.size()
		for i in items.size():
			patch.set_instance_transform(i,items[i][0])
			patch.set_instance_custom_data(i,items[i][1])
		var clump := MultiMeshInstance3D.new()
		clump.multimesh = patch
		clump.material_override = _wind
		clump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clump.extra_cull_margin = .3
		parent.add_child(clump)
	_lots.clear()


func stir(feet: PackedVector3Array) -> void:
	var points := PackedVector3Array()
	for i in 5: points.append(feet[i] if i<feet.size() else Vector3(-100,0,-100))
	_wind.set_shader_parameter("feet",points)


func _put(kind: Kind,p: Vector2,size: Vector3,color: Color,y := 0.) -> void:
	var key := Vector3i(floori(p.x/25.),floori(p.y/25.),kind)
	var transform := Transform3D(Basis(Vector3.UP,_rng.randf()*TAU)*Basis.from_scale(size),Vector3(p.x,y,p.y))
	_lots.get_or_add(key,[]).append([transform,Color(color,0. if kind==Kind.STONE else 1.)])


func _clear(p: Vector2,blocked: Array[Rect2]) -> bool:
	for r in blocked:
		if r.has_point(p): return false
	return true


func _sample(p: Vector2,chart: Image) -> Color:
	var x := clampi(floori(p.x*chart.get_width()/SIZE.x),0,chart.get_width()-1)
	var y := clampi(floori(p.y*chart.get_height()/SIZE.y),0,chart.get_height()-1)
	return chart.get_pixel(x,y)


func _scatter(chart: Image,blocked: Array[Rect2]) -> void:
	for i in 15900:
		var p := Vector2(_rng.randf(),_rng.randf())*(SIZE+Vector2.ONE*16.)-Vector2.ONE*8.
		var land := _sample(p,chart)
		if land.r<.54 or land.g<.55 or land.b<.55 or not _clear(p,blocked): continue
		var h := _rng.randf_range(.12,.31)
		var hue := Color("5c903b").lerp(Color("b2ca49"),_rng.randf())
		for j in _rng.randi_range(2,4):
			var at := p+Vector2.from_angle(j*2.4)*_rng.randf_range(.03,.26)
			_put(Kind.GRASS,at,Vector3.ONE*h*_rng.randf_range(.62,1.18),hue)
		var slope := p.distance_to(Vector2(142.,131.))<6.
		if _rng.randf() < (.76 if slope else .171):
			_put(Kind.BLOOM,p,Vector3.ONE*_rng.randf_range(.73,1.22),FLOWERS[_rng.randi()%FLOWERS.size()])


func _banks(plan: Plan,chart: Image,blocked: Array[Rect2]) -> void:
	for stream in plan.waters:
		var path: PackedVector2Array = stream.points
		for side: float in [-1.,1.]:
			var step := 0.
			for i in range(1,path.size()):
				var start := path[i-1]/Plan.M
				var axis := (path[i]-path[i-1])/Plan.M
				var outward := axis.normalized().orthogonal()*side
				while step<axis.length():
					var p: Vector2 = start+axis.normalized()*step+outward*(stream.width*.5/Plan.M)
					step += _rng.randf_range(.24,.51)
					if absf(p.x-41.)<1. and absf(p.y-36.)<2.7: continue
					if not _clear(p,blocked) or _sample(p,chart).g<.47: continue
					var radius := _rng.randf_range(.13,.32)
					var stone := Color("837963").lerp(Color("d3c89b"),_rng.randf())
					_put(Kind.STONE,p,Vector3(1.87,1.52,2.16)*radius,stone,-.133)
					_put(Kind.STONE,p-outward*.23,Vector3(1.26,.96,1.12)*radius,stone.darkened(.13),-.294)
					var lip := p+outward*.31
					if _sample(lip,chart).r<.53 or not _clear(lip,blocked): continue
					if _rng.randf()<.51:
						_put(Kind.GRASS,lip,Vector3(.39,_rng.randf_range(.25,.73),.39),Color("8db24f"))
					if _rng.randf()<.09:
						_put(Kind.BLOOM,lip,Vector3.ONE*.88,FLOWERS[_rng.randi()%FLOWERS.size()])
				step -= axis.length()


func _harvest(plot: Rect2) -> void:
	for row in 6:
		for i in floori(plot.size.y*3.):
			var x := (row+.5)*plot.size.x/6.
			var p := plot.position+Vector2(x+_rng.randf_range(-.15,.15),(i+.5)/3.)
			var hue := Color("c39231").lerp(Color("f5d662"),_rng.randf())
			_put(Kind.WHEAT,p,Vector3(.69,_rng.randf_range(.47,.73),.69),hue)


func _tri(a: Vector3,b: Vector3,c: Vector3,tone: Color) -> void:
	_surface.set_color(tone)
	_surface.set_normal(Vector3.UP)
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)


func _tuft(wheat: bool) -> ArrayMesh:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var v := Vector3(cos(i*2.4),0.,sin(i*2.4))
		var base := v*_rng.randf_range(.03,.29)
		var side := v.cross(Vector3.UP)*.09
		var tip := base+v*_rng.randf_range(.14,.52)+Vector3.UP*_rng.randf_range(.45,1.1)
		if wheat:
			tip = base+v*.16+Vector3.UP*_rng.randf_range(.74,1.12)
			side *= .36
			var ear := tip*.93
			_tri(ear-side*1.95,tip+Vector3.UP*.17,ear+side*1.95,Color.WHITE)
			_tri(ear-side*1.95,tip*.77,ear+side*1.95,Color("fdd792"))
		_tri(base-side,tip,base+side,Color.WHITE.darkened(_rng.randf_range(.02,.27)))
	return _surface.commit()


func _flowers() -> ArrayMesh:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var p := Vector3(cos(i*2.4),0.,sin(i*2.4))*.26
		var top := p+Vector3(_rng.randf_range(-.046,.046),_rng.randf_range(.19,.36),.051)
		_tri(p-Vector3.RIGHT*.011,top,p+Vector3.RIGHT*.011,Color("749332",0.))
		var tilt := Basis(Vector3.RIGHT,_rng.randf_range(.19,.89))
		var size := _rng.randf_range(.06,.095)
		for j in 5:
			var a := j*TAU/5.+i
			var v := tilt*Vector3(cos(a),0.,sin(a))*size
			var side := tilt*Vector3(-sin(a),0.,cos(a))*size*.42
			var tip := top+v+Vector3.UP*.012
			var mid := top.lerp(tip,.63)
			_tri(top,mid-side,mid+side,Color.WHITE)
			_tri(mid-side,tip,mid+side,Color.WHITE)
			_tri(top+Vector3.UP*.016,top+v*.36-side*.52,top+v*.36+side*.52,Color("f8b530",0.))
	return _surface.commit()
