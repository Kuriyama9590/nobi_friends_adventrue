extends "res://mill_town/landscape_paint.gd"

const Terrain = preload("res://mill_town/landscape_terrain.gdshader")
const Paper = preload("res://mill_town/landscape_paint.gd")
const Plan = preload("res://mill_town/plan.gd")
const SIZE := Vector2(8640,6528)
const COURTS := [Rect2(16,59,45,23),Rect2(127,80,33,29),Rect2(5,28,35,20),Rect2(66.5,59,22,22),
	Rect2(127,5,42,14),Rect2(127,38,31,10),Rect2(2,86,10,22),Rect2(2,117,15,17),Rect2(127,117,27,17)]
var roads: Array
var streams: Array
var bridges: Array
var texture_material: ShaderMaterial
var creek: ShaderMaterial
var _open := false
var _noise: Texture2D
var _occupied := {}
var _feet:=PackedVector4Array()


func stir(actors: Array,dt: float) -> void:
	if _feet.is_empty(): _feet.resize(actors.size())
	for i in actors.size():
		var p: Vector2=actors[i].position
		var previous:=_feet[i]
		var speed:=0.0
		if dt>0:
			speed=lerpf(previous.z,clampf((p.x-previous.x)/dt,-280,280),1-exp(-dt*12))
		_feet[i]=Vector4(p.x,p.y,speed,0)
	material.set_shader_parameter("footsteps",_feet)


func _shader(style: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Terrain
	m.set_shader_parameter("style",style)
	m.set_shader_parameter("paper",_noise)
	return m


func setup(plan: RefCounted) -> void:
	roads = plan.get("roads").duplicate()
	for place in plan.get("places").values():
		if place.levels<1 or place.face=="西": continue
		var door: Vector2 = place.door
		var side := -1.0 if place.face=="北" else 1.0
		var end := door+Vector2(0,450*side)
		for road in plan.get("roads"):
			var v: PackedVector2Array = road.points
			for i in range(1,v.size()):
				var p := Geometry2D.get_closest_point_to_segment(door,v[i-1],v[i])
				if absf(p.x-door.x)<60 and (p.y-door.y)*side>=0 and p.distance_to(door)<end.distance_to(door):
					end = p
		if end.distance_to(door)<450:
			roads.append({"points":PackedVector2Array([door-Vector2(0,88*side),end]),"width":112.0})
	streams = plan.get("waters")
	bridges = plan.get("bridges")
	var noise := FastNoiseLite.new()
	noise.seed = 6156
	noise.frequency = 0.087
	noise.fractal_octaves = 3
	_noise = ImageTexture.create_from_image(noise.get_seamless_image(384,384))
	material = _shader(0)
	texture_material = _shader(3)
	creek = _shader(2)
	creek.set_shader_parameter("current",0.45)
	var paths := _shader(1)
	var water := _shader(2)
	_layer(_plazas)
	for path in roads: _strip(path,paths,false)
	_layer(_shore)
	for i in streams.size(): _strip(streams[i],creek if i==2 else water,true,i)
	_layer(_bridges)


func _layer(paint: Callable) -> void:
	var pen := Paper.new()
	pen.material = texture_material
	pen.draw.connect(paint.bind(pen))
	add_child(pen)


func update_water(open: bool) -> void:
	if open == _open: return
	_open = open
	creek.set_shader_parameter("current",1.72 if open else 0.45)


func _draw() -> void:
	draw_rect(Rect2(-520,-520,SIZE.x+1040,SIZE.y+1040),Color("a7c766"))


func cultivated(p: Vector2,pad: float) -> bool:
	for court in COURTS:
		if court.grow(pad/48.0).has_point(p/48.0): return true
	var cell := Vector2i(p/48.0)
	for i in range(-1,2):
		for j in range(-1,2):
			if _occupied.has(cell+Vector2i(i,j)): return true
	return false


# 横穿带状网格的 UV 记录离岸距离，纵向 UV 记录弧长，流水跟着水渠转弯。
func _strip(route: Dictionary,paint: ShaderMaterial,wet: bool,channel := 0) -> void:
	var path: PackedVector2Array = route.points
	if path.size()<2: return
	var r: float = route.width* (0.5 if wet else 0.555)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var tint := Color.WHITE if wet else Color("e9c38d") if r>90 else Color("e0be85")
	var length := 0.0
	var reach := ceili(r/48.0)
	var total := 0.0
	if not wet:
		for i in range(1,path.size()): total += path[i-1].distance_to(path[i])
	for i in path.size():
		var p := path[i]
		var a := path[maxi(0,i-1)]
		var b := path[mini(path.size()-1,i+1)]
		var side := (b-a).normalized().orthogonal()*r
		if i>0 and i+1<path.size():
			var n := (p-a).normalized().orthogonal()
			var m := (n+(b-p).normalized().orthogonal()).normalized()
			side = m*r/maxf(m.dot(n),0.58)
		if i>0:
			var steps := maxi(1,ceili(a.distance_to(p)/46.0))
			for j in steps+1:
				var center := Vector2i(a.lerp(p,float(j)/steps)/48.0)
				for x in range(-reach,reach+1):
					for y in range(-reach,reach+1): _occupied[center+Vector2i(x,y)] = true
			length += p.distance_to(a)
			var h := (i-1)*2
			indices.append_array([h,h+1,h+2,h+1,h+3,h+2])
		points.append_array([p-side,p+side])
		if wet and channel:
			# 入河的末端留给主水面，避免出现一段悬在河心的笔直岸线。
			for edge in [p-side,p+side]:
				var opacity := 1.0
				if i<8 or i>=path.size()-8:
					opacity = smoothstep(-175,5,_nearest_shore(edge,channel,true))
				colors.append(Color(tint,opacity))
		elif not wet:
			# 街口向相交的路面自然过渡。颜色的红通道传递距终点的米数。
			var edge := Color(tint)
			edge.r = clampf((total-length)/12000.0,0.0,1.0)
			colors.append_array([edge,edge])
		else: colors.append_array([tint,tint])
		uvs.append_array([Vector2(0,length/125),Vector2(1,length/125)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var bank := MeshInstance2D.new()
	bank.mesh = mesh
	bank.material = paint
	add_child(bank)


func _nearest_shore(p: Vector2,skip: int,earlier := false) -> float:
	var distance := 9999.0
	for i in (skip if earlier else streams.size()):
		if i==skip: continue
		var v: PackedVector2Array = streams[i].points
		var r: float = streams[i].width*0.5
		for j in range(1,v.size()):
			if p.distance_squared_to(v[j])>1200000: continue
			var foot := Geometry2D.get_closest_point_to_segment(p,v[j-1],v[j])
			distance = minf(distance,foot.distance_to(p)-r)
	return distance


func _plazas(p: Paper) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7812
	for idx in 6:
		var r: Rect2 = COURTS[idx]
		r = Rect2(r.position*48,r.size*48)
		# 分色砂岩铺院子，石缝留草。宽度随砌法变化，避免纵横贯穿。
		p.box(r.grow(6),Color("b79a69a7"),60)
		p.box(r,Color("dec090"),55)
		for i in range(int(r.position.y)+30,int(r.end.y)-28,48):
			var x := r.position.x+24
			while x<r.end.x-54:
				var w := minf(rng.randf_range(75,146),r.end.x-x-17)
				var c := Color("ddb789").lerp(Color("f0d7ab"),rng.randf())
				p.slab(x,i,w-3,44,c,Color("b69a7436"),1.2)
				p.draw_line(Vector2(x+4,i),Vector2(x+w-6,i),Color("ffe6bf90"),2)
				x += w
	for idx in [6,7]:
		var court: Rect2 = COURTS[idx]
		for i in 6:
			var x := (court.position.x+i*court.size.x/6)*48
			var y := court.position.y*48
			var h := court.size.y*48
			p.box(Rect2(x,y,53,h),Color("aa784b"),24)
			p.box(Rect2(x+3,y+2,46,h-9),Color("cf954e"),20)
			for j in range(24,int(h),26):
				var at := Vector2(x+24+rng.randf_range(-7,7),y+j)
				for d in [-1,0,1]:
					var q := at+Vector2(11*d,-20-14*(1-abs(d)))
					p.draw_line(at,q,GRASS,3,true)
					p.draw_line(q,q+Vector2(4*d,-13),GOLD,8,true)
					p.draw_line(q,q+Vector2(4*d,-16),SUN,2,true)


func _shore(p: Paper) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for path in roads:
		var pts: PackedVector2Array = path.points
		for i in range(1,pts.size()):
			var n := (pts[i]-pts[i-1]).normalized().orthogonal()
			for j in int(pts[i].distance_to(pts[i-1])/48.0):
				var at := pts[i].lerp(pts[i-1],rng.randf())+n*rng.randf_range(-0.49,0.49)*float(path.width)
				p.draw_line(at,at+Vector2(rng.randf_range(3,15),-1),Color("b1845563"),3,true)
				p.draw_line(at+Vector2(2,-2),at+Vector2(7,-2),Color("ffebc7be"),2,true)
	for route in streams:
		var path: PackedVector2Array = route.points
		p.draw_polyline(path,Color("7f9656"),route.width+46,true)
		p.draw_polyline(path,Color("94684d"),route.width+27,true)
		p.draw_polyline(path,Color("e2bc7c"),route.width+11,true)
		p.draw_polyline(path,Color("91c9ae"),route.width,true)


func _bridges(p: Paper) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 746
	for channel in streams.size():
		var route: Dictionary = streams[channel]
		var path: PackedVector2Array = route.points
		var offset := 0.0
		for i in range(1,path.size()):
			var axis := path[i]-path[i-1]
			while offset<axis.length():
				var side := axis.normalized().orthogonal()*(1 if rng.randf()<0.5 else -1)
				var at: Vector2 = path[i-1]+axis.normalized()*offset+side*(route.width*0.5+rng.randf_range(-3,23))
				offset += rng.randf_range(17,53)
				if _nearest_shore(at,channel)<22: continue
				var c := Color("a48161").lerp(Color("edd8a9"),rng.randf())
				if rng.randf()<0.46:
					var r := rng.randf_range(5,23)
					p.oval(at.x,at.y+4,r,r*0.65,c.darkened(0.34))
					p.oval(at.x-2,at.y,r*0.92,r*0.49,c)
				else:
					for k in 7:
						var root := at+Vector2(k*3,0)
						var tip := root+Vector2(rng.randf_range(-19,21),rng.randf_range(-45,-8))
						p.draw_polygon([root-Vector2(4,0),tip,root+Vector2(3,2)],[Color("43714d"),Color("d6d761"),GRASS])
			offset -= axis.length()
	for rect in bridges:
		var vertical: bool = rect.size.x<rect.size.y
		var w: float = maxf(rect.size.x,rect.size.y)
		var h: float = minf(rect.size.x,rect.size.y)
		p.draw_set_transform(rect.get_center(),PI*0.5 if vertical else 0.0)
		p.slab(-w/2+16,-h/2+16,w,h,SHADE,WOOD,0)
		p.slab(-w/2,-h/2,w,h,OAK)
		var count := ceili(w/34)
		var step := w/count
		for i in count:
			var x := -w/2+step*i
			p.slab(x,-h/2,step,h,HONEY.lerp(Color("b87545"),rng.randf()),Color("744331"),1.5)
			p.draw_line(Vector2(x+2,-h/2),Vector2(x+2,h/2),SUN,2)
			for k in 4:
				var a := Vector2(x+rng.randf_range(5,step-4),rng.randf_range(-h/2,h/4))
				p.draw_line(a,a+Vector2(1,rng.randf_range(16,58)),Color("7742326d"),1.4,true)
			for d in [-1,1]: p.tack(x+step*0.5,d*(h/2-25))
		for d in [-1,1]:
			if rect==Plan.PORCH and d<0: continue
			var y: float = d*(h/2-7)
			p.timber(Vector2(-w/2,y),Vector2(w/2,y),16,OAK)
			var posts := ceili(w/130)
			for k in posts+1:
				var x := w*(float(k)/posts-0.5)
				p.slab(x-10,y-14,20,27,OAK)
				p.oval(x,y-16,12,8,SUN,2,WOOD)
				p.oval(x,y-16,7,4,HONEY)
		p.draw_set_transform(Vector2.ZERO)
