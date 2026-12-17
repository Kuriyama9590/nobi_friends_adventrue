extends Node3D

## 整镇地表。以米为单位，直接读原镇通行图，水线、铺路与种植都用同一张距离图。
const Plan = preload("res://mill_3d/town/plan.gd")
const Ground = preload("res://mill_3d/town/landscape_ground.gd")
const Kit = preload("res://mill_3d/kit.gd")
const Plants = preload("res://mill_3d/valley_plants.gd")
const SIZE := Plan.EXTENT/Plan.M
const WATER := -.18
const TILE := 20
const SAMPLES := 3
const SPAN := 8.
enum Layer { ROAD, RIVER, COURT }
var _map: Image
var _water := ShaderMaterial.new()
var _plants := Plants.new()


func build(plan: Plan) -> void:
	_layout(plan)
	_surface()
	for i in plan.bridges.size():
		var r := plan.bridges[i]
		_bridge(i,Rect2(r.position/Plan.M,r.size/Plan.M),r==Plan.PORCH)
	_plants.populate(self,plan,_map)
	_map = null


func stir(feet: PackedVector3Array) -> void:
	_plants.stir(feet)


func update_water(open: bool) -> void:
	_water.set_shader_parameter("canal_open",open)


func _layout(plan: Plan) -> void:
	_map = Image.create_empty(int(SIZE.x)*SAMPLES,int(SIZE.y)*SAMPLES,false,Image.FORMAT_RGBA8)
	_map.fill(Color.WHITE)
	for route in plan.roads: _route(route,Layer.ROAD)
	for stream in plan.waters: _route(stream,Layer.RIVER)
	for i in 6: _court(Ground.COURTS[i])
	for place: Dictionary in plan.places.values():
		if place.levels<1 or place.face!="南": continue
		var door: Vector2 = place.door/Plan.M
		var width: float = place.rect.size.x/Plan.M
		_court(Rect2(door-Vector2(width*.44,2.1),Vector2(width*.88,3.26)))
		# 和原镇一样，向正门前方九米内的小路补一段接门石径。
		var end := door+Vector2.DOWN*(450./Plan.M)
		for road in plan.roads:
			var v: PackedVector2Array = road.points
			for i in range(1,v.size()):
				var q := Geometry2D.get_closest_point_to_segment(place.door,v[i-1],v[i])/Plan.M
				if absf(q.x-door.x)<60./Plan.M and q.y>=door.y and q.distance_to(door)<end.distance_to(door):
					end = q
		if end.distance_to(door)<450./Plan.M: _segment(door,end,56./Plan.M,Layer.ROAD)


func _route(route: Dictionary,layer: Layer) -> void:
	var v: PackedVector2Array = route.points
	for i in range(1,v.size()): _segment(v[i-1]/Plan.M,v[i]/Plan.M,route.width*.5/Plan.M,layer)


# 对每段中心线只处理附近的像素。河口选择离岸最远的那段，不在干支流交界另画一圈水边。
func _segment(a: Vector2,b: Vector2,radius: float,layer: Layer) -> void:
	var box := Rect2(a,b-a).abs().grow(radius+1.6).intersection(Rect2(Vector2.ZERO,SIZE))
	var angle := (b-a).angle()/TAU+.5
	for y in range(floori(box.position.y*SAMPLES),ceili(box.end.y*SAMPLES)):
		for x in range(floori(box.position.x*SAMPLES),ceili(box.end.x*SAMPLES)):
			var p := Vector2(x+.5,y+.5)/SAMPLES
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))-radius
			if d>=1.6: continue
			var pixel := _map.get_pixel(x,y)
			var value := .5+d/SPAN
			if value>=pixel[layer]: continue
			pixel[layer] = maxf(0.,value)
			if layer==Layer.RIVER: pixel.a = angle
			_map.set_pixel(x,y,pixel)


func _court(rect: Rect2) -> void:
	var box := rect.grow(1.4).intersection(Rect2(Vector2.ZERO,SIZE))
	var radius := minf(2.,rect.size.y*.38)
	var half_size := rect.size*.5-Vector2.ONE*radius
	for y in range(floori(box.position.y*SAMPLES),ceili(box.end.y*SAMPLES)):
		for x in range(floori(box.position.x*SAMPLES),ceili(box.end.x*SAMPLES)):
			var delta := (Vector2(x+.5,y+.5)/SAMPLES-rect.get_center()).abs()-half_size
			var d := delta.max(Vector2.ZERO).length()+minf(0.,maxf(delta.x,delta.y))-radius
			var pixel := _map.get_pixel(x,y)
			pixel.b = clampf(.5+d/SPAN,0.,pixel.b)
			_map.set_pixel(x,y,pixel)


func _wet(origin: Vector2) -> bool:
	# 河道外保持两片三角形。只在河边细分，使岸坡确实低于水面。
	for j in range(-1,TILE+2,2):
		for i in range(-1,TILE+2,2):
			var p := (origin+Vector2(i,j))*SAMPLES
			var x := clampi(int(p.x),0,_map.get_width()-1)
			var y := clampi(int(p.y),0,_map.get_height()-1)
			if _map.get_pixel(x,y).g < .70: return true
	return false


func _surface() -> void:
	var field := ShaderMaterial.new()
	field.shader = preload("res://mill_3d/valley_ground.gdshader")
	_water.shader = preload("res://mill_3d/valley_water.gdshader")
	_water.render_priority = -3
	var chart := ImageTexture.create_from_image(_map)
	for mat: ShaderMaterial in [field,_water]:
		mat.set_shader_parameter("chart",chart)
		mat.set_shader_parameter("extent",SIZE)
		mat.set_shader_parameter("span",SPAN)
	var plain := PlaneMesh.new()
	plain.size = Vector2.ONE*TILE
	var slope := PlaneMesh.new()
	slope.size = plain.size
	slope.subdivide_width = TILE*4-1
	slope.subdivide_depth = TILE*4-1
	# 延续边缘的路与水，远景不会在可走边界露出空隙。
	for z in range(-2,ceili(SIZE.y/TILE)+2):
		for x in range(-2,ceili(SIZE.x/TILE)+2):
			var origin := Vector2(x,z)*TILE
			var wet := _wet(origin)
			var at := Vector3(origin.x+TILE*.5,0.,origin.y+TILE*.5)
			_tile(at,slope if wet else plain,field)
			if wet: _tile(at+Vector3.UP*WATER,plain,_water)


func _tile(at: Vector3,mesh: PlaneMesh,mat: ShaderMaterial) -> void:
	var part := MeshInstance3D.new()
	part.position = at
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.extra_cull_margin = 1.3
	add_child(part)


func _bridge(index: int,r: Rect2,porch: bool) -> void:
	var k := Kit.new()
	var length_m := maxf(r.size.x,r.size.y)
	var width := minf(r.size.x,r.size.y)
	var n := ceili(length_m/.42)
	var step := length_m/n
	var wood := Color("bf8655") if not porch else Color("a1714a")
	var dark := Color("704030")
	var iron := Color("394447")
	var brass := Color("deaa55")
	k.box(Vector3(0,-.137,0),Vector3(length_m,.205,width),dark)
	for i in n:
		var x := (i+.5)*step-length_m*.5
		var tone := wood.lightened(.08*sin(i*4.19)+.056*sin(i*.78))
		k.box(Vector3(x,-.028,0),Vector3(step-.012,.066,width),tone)
		for s: float in [-1.,1.]:
			var peg := Vector3(x,.005,(width*.5-.31)*s)
			k.cylinder(peg,peg+Vector3.UP*.004,.034,iron,6)
	# 桥板铺到两岸，栏杆只跨过水。桥头横向走动不会穿过栏杆，木廊靠屋侧始终敞开。
	var along := Vector2.RIGHT if r.size.x>=r.size.y else Vector2.UP
	var across := -along.orthogonal()
	for s: float in [-1.,1.]:
		if porch and s<0.: continue
		var z := (width*.5-.115)*s
		var first := length_m
		var last := -length_m
		for j in n:
			var x := (j+.5)*step-length_m*.5
			var p := (r.get_center()+along*x+across*z)*SAMPLES
			if _map.get_pixel(int(p.x),int(p.y)).g>=.5: continue
			first = minf(first,x)
			last = maxf(last,x)
		if last<=first: continue
		var middle := (first+last)*.5
		k.box(Vector3(middle,.04,z),Vector3(last-first,.11,.17),dark)
		k.box(Vector3(middle,.41,z),Vector3(last-first,.09,.085),wood.darkened(.15))
		k.box(Vector3(middle,.73,z),Vector3(last-first,.11,.135),wood)
		var posts := ceili((last-first)/2.6)
		for i in posts+1:
			var x := lerpf(first,last,float(i)/posts)
			k.box(Vector3(x,-.13,z),Vector3(.19,2.02,.19),dark.lightened(.08))
			k.box(Vector3(x,.67,z),Vector3(.21,.103,.207),iron)
			k.box(Vector3(x,.874,z),Vector3(.21,.055,.216),wood)
			if i==0 or i==posts:
				k.cylinder(Vector3(x,.89,z),Vector3(x,1.02,z),.111,brass,8,.044)
	var deck := k.bake(self)
	deck.name = "临渠木廊" if porch else "桥面_%02d"%index
	deck.position = Vector3(r.get_center().x,0.,r.get_center().y)
	if r.size.y>r.size.x: deck.rotation.y = PI*.5
