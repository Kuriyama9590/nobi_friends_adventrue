extends Node2D

## 风掠过河岸和松林，只有脚下的草会被压弯。
const Bank = preload("res://old_boat/riverbank.gd")
const Paths = preload("res://old_boat/footpaths.gd")
const Wind = preload("res://old_boat/meadow.gdshader")
const CELL := 24
const GRID := Vector2i((Bank.SIZE+Vector2.ONE*(CELL-1))/CELL)
const TILE := 576
const REST := 128.0/255.0
const TRIANGLES := [0,1,2, 2,1,3, 2,3,4]
var _field := Image.create(GRID.x,GRID.y,false,Image.FORMAT_RG8)
var _texture: ImageTexture
var _wind := ShaderMaterial.new()
var _last := PackedVector2Array()
var _springs: Dictionary[Vector2i,Vector4] = {}
var _load: Dictionary[Vector2i,Vector2] = {}
var _accum := 0.0
var _asleep := false
var _roads: Image


func _ready() -> void:
	_field.fill(Color(REST,REST,0))
	_texture = ImageTexture.create_from_image(_field)
	_wind.shader = Wind
	_wind.set_shader_parameter("pressure",_texture)
	_wind.set_shader_parameter("origin",Bank.ORIGIN)
	_wind.set_shader_parameter("span",Vector2(GRID)*CELL)
	_roads = _road_mask()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3728
	var noise := FastNoiseLite.new()
	noise.seed = 37
	noise.frequency = 0.0095
	for y in range(0,int(Bank.SIZE.y),TILE):
		for x in range(0,int(Bank.SIZE.x),TILE):
			_patch(Vector2(x,y),_roads,rng,noise)


func meadow_at(p: Vector2) -> bool:
	var local := p-Bank.ORIGIN
	return Rect2(Vector2.ZERO,Bank.SIZE).has_point(local) and _roads.get_pixelv(Vector2i(local/CELL)).r == 0 and _clear(p)


func wind_material() -> ShaderMaterial:
	return _wind


# 从同一批贝塞尔曲线留出道路和边缘，横向与纵向沿用俯视透视比例。
func _road_mask() -> Image:
	var mask := Image.create(GRID.x,GRID.y,false,Image.FORMAT_L8)
	for route in Bank.ROUTES:
		var path := Bank.Art._curve(route[1])
		var width := float(route[0])*1.14+30.0
		for i in path.size()-1:
			var steps := ceili(path[i].distance_to(path[i+1])/CELL)
			for j in steps:
				var center := (path[i].lerp(path[i+1],float(j)/steps)-Bank.ORIGIN)/CELL
				var extent := Vector2(width,width*0.76+6)/CELL
				var a := Vector2i((center-extent).floor())
				var b := Vector2i((center+extent).ceil())
				mask.fill_rect(Rect2i(a,b-a),Color.WHITE)
	return mask


func _clear(p: Vector2) -> bool:
	if Paths.NORTH.grow(35).has_point(p) or Paths.SOUTH.grow(35).has_point(p) or p.distance_to(Paths.LANDING) < 66:
		return false
	if p.x < 0:
		return ((p-Bank.LAKE)/Bank.RADII).length_squared() > 1.28
	var beach := 120+43*sin(p.y*0.026)+24*cos(p.y*0.007)+7*sin(p.y*0.091)
	return p.x < Bank.bank_x(p.y)-beach-32 or p.x > Bank.east_x(p.y)+100


# 草叶只生成一次。每块一个网格，镜头外整块剔除。每片叶子的五个顶点共用根部坐标。
func _patch(at: Vector2,roads: Image,rng: RandomNumberGenerator,noise: FastNoiseLite) -> void:
	var vertices := PackedVector2Array()
	var roots := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for y in range(0,TILE,CELL):
		for x in range(0,TILE,CELL):
			var local := at+Vector2(x,y)+Vector2(rng.randf(),rng.randf())*CELL
			if local.x >= Bank.SIZE.x-26 or local.y >= Bank.SIZE.y-10 or local.x < 26 or local.y < 32:
				continue
			if roads.get_pixelv(Vector2i(local/CELL)).r > 0: continue
			var p := Bank.ORIGIN+local
			if not _clear(p): continue
			var lush := smoothstep(-0.45,0.44,noise.get_noise_2d(p.x,p.y*1.6))
			if rng.randf() > 0.24+0.73*lush: continue
			var length := rng.randf_range(9,16)+lush*11
			var shade := Color("336444ab").lerp(Color("748537ad"),smoothstep(-700,3900,p.x))
			var gleam := Color("a6d57be8").lerp(Color("e7e888ee"),smoothstep(-1000,3100,p.x))
			var count := rng.randi_range(3,5)
			for blade in count:
				var side := float(blade)/(count-1)-0.5
				var foot := p+Vector2(side*length*0.63,rng.randf_range(-3,3))
				var h := length*rng.randf_range(0.63,1.09)*(1.0-0.64*absf(side))
				var lean := (side*1.26+rng.randf_range(-0.21,0.21))*length
				var mid := foot+Vector2(lean*0.28,-h*0.52)
				var edge := Vector2(rng.randf_range(1.25,2.2),0)
				var tip := shade.lerp(gleam,rng.randf_range(0.35,1.0))
				var first := vertices.size()
				vertices.append_array([foot-edge*0.63,foot+edge*0.63,mid-edge,mid+edge,foot+Vector2(lean,-h)])
				colors.append_array([shade,shade,shade.lerp(tip,0.68),shade.lerp(tip,0.29),tip])
				for k in 5: roots.append(foot)
				for k in TRIANGLES: indices.append(first+k)
	if vertices.is_empty(): return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = roots
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var patch := MeshInstance2D.new()
	patch.mesh = mesh
	patch.material = _wind
	add_child(patch)


# 脚底在椭圆内把草往两侧拨开。两人踩到同一处时取较大的压力。
func _step(foot: Vector2,motion: Vector2) -> void:
	var center := (foot-Bank.ORIGIN)/CELL
	var cell := Vector2i(center)
	var speed := minf(1.0,motion.length())
	for y in range(maxi(0,cell.y-2),mini(GRID.y,cell.y+3)):
		for x in range(maxi(0,cell.x-3),mini(GRID.x,cell.x+4)):
			var key := Vector2i(x,y)
			var d := (Vector2(key)+Vector2(0.5,0.5)-center)*CELL/Vector2(73,48)
			var force := (1.0-smoothstep(0.12,1.0,d.length()))*(0.65+0.35*speed)
			if force <= 0 or (_load.has(key) and _load[key].y >= force): continue
			var lean := clampf(d.x*2.4+motion.x*0.61,-1,1)
			_load[key] = Vector2(lean,1)*force
			if not _springs.has(key): _springs[key] = Vector4.ZERO


# 只更新脚印附近的弹簧。xy 为侧弯和下压，zw 为速度。队伍停稳后停止上传贴图。
func advance(delta: float,actors: Array,indoor: bool) -> void:
	visible = not indoor
	if indoor:
		if not _last.is_empty():
			_last.clear()
			_load.clear()
			_springs.clear()
			_accum = 0
			_field.fill(Color(REST,REST,0))
			_texture.update(_field)
		return
	_accum += delta
	if _accum < 1.0/40.0: return
	var dt := minf(_accum,0.04)
	_accum = 0
	if _asleep and _last.size() == actors.size():
		var moved := false
		for i in actors.size():
			if actors[i].position != _last[i]:
				moved = true
				break
		if not moved: return
	_load.clear()
	for i in actors.size():
		var p: Vector2 = actors[i].position
		if i >= _last.size():
			_last.append(p)
		var motion := (p-_last[i])/(dt*322.0)
		_last[i] = p
		_step(p,motion.limit_length())
	_asleep = true
	for key in _springs.keys():
		var s := _springs[key]
		var target: Vector2 = _load.get(key,Vector2.ZERO)
		var bend := Vector2(s.x,s.y)
		var velocity := Vector2(s.z,s.w)
		velocity += ((target-bend)*215.0-velocity*14.0)*dt
		bend += velocity*dt
		if bend.distance_squared_to(target) < 0.000025 and velocity.length_squared() < 0.0025:
			bend = target
			velocity = Vector2.ZERO
		else:
			_asleep = false
		if bend == Vector2.ZERO and velocity == Vector2.ZERO:
			_springs.erase(key)
		else:
			_springs[key] = Vector4(bend.x,bend.y,velocity.x,velocity.y)
		_field.set_pixelv(key,Color(REST+bend.x*0.4,REST+bend.y*0.4,0))
	_texture.update(_field)
