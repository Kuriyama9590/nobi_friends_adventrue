extends Node3D
## 平面以米计，直接对应图纸的东、南轴。碰撞与几何都读取同一份烘焙数据。
const Kit = preload("res://mill_3d/kit.gd")
const RADIUS := 0.4
var houses: Array[Dictionary] = []
var layout: Dictionary
var sites := {}
var outlines := {}
var _bins := {}
var _surface := PackedByteArray()
var _heights := PackedByteArray()
var width: int
var depth: int
var res: int
const STAIRS := [[48.6,86.95,91.7,2.52,10],[120.4,91.,93.8,2.35,7],[122.6,84.1,86.9,2.35,7]]

static func point(p: Array) -> Vector2:
	return Vector2(p[0],p[1])

static func polygon(arr: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for v in arr: p.append(point(v))
	return p

func _barrier(pts: PackedVector2Array) -> void:
	var a := Rect2(pts[0],Vector2.ZERO)
	for p in pts: a = a.expand(p)
	a = a.grow(RADIUS+.001)
	for x in range(floori(a.position.x/8),floori(a.end.x/8)+1):
		for z in range(floori(a.position.y/8),floori(a.end.y/8)+1):
			var key := Vector2i(x,z)
			if not _bins.has(key): _bins[key]=[]
			_bins[key].append(pts)

func load_ground() -> void:
	layout = JSON.parse_string(FileAccess.get_file_as_string("res://mill_hills/layout.json"))
	width = int(layout.width)
	depth = int(layout.depth)
	res = int(layout.res)
	_surface = Marshalls.base64_to_raw(layout.mask).decompress(width*depth*res*res, FileAccess.COMPRESSION_DEFLATE)
	_heights = Marshalls.base64_to_raw(layout.heights).decompress((width+1)*(depth+1)*2, FileAccess.COMPRESSION_DEFLATE)
	for h in layout.houses:
		h.outline = polygon(h.outline)
		h.stop = point(h.stop)
		h.door = point(h.door)
		h.size = point(h.size)
		sites[h.id] = h
		houses.append(h)
		_barrier(h.outline)
	for k in layout.fixed:
		outlines[k] = polygon(layout.fixed[k])
		_barrier(outlines[k])
	for tree in layout.trees:
		var p := Vector2(tree[0],tree[1])
		_barrier(PackedVector2Array([p+Vector2(.16,.16),p+Vector2(-.16,.16),p-Vector2(.16,.16),p+Vector2(.16,-.16)]))
	_draw_ground()

func walkable(p: Vector2) -> bool:
	if p.x<RADIUS or p.y<RADIUS or p.x>=width-RADIUS or p.y>=depth-RADIUS: return false
	var i := floori(p.y*res)*width*res+floori(p.x*res)
	if _surface[i] == 150: return false
	var stride := width*res
	for offset in [-2,2,-2*stride,2*stride]:
		if _surface[i+offset]==150: return false
	var key := Vector2i(floori(p.x/8),floori(p.y/8))
	if _bins.has(key):
		for shape: PackedVector2Array in _bins[key]:
			if Geometry2D.is_point_in_polygon(p,shape): return false
			for j in shape.size():
				if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,shape[j-1],shape[j]))<.15999:
					return false
	return true

func move_step(from: Vector2,delta: Vector2) -> Vector2:
	var n := maxi(1,ceili(delta.length()/.095))
	var d := delta/n
	var p := from
	for i in n:
		if walkable(p+d):
			p += d
		elif d.x!=0 and walkable(p+Vector2(d.x,0)):
			p.x += d.x
		elif d.y!=0 and walkable(p+Vector2(0,d.y)):
			p.y += d.y
	return p

func _height(x: int,z: int) -> float:
	return _heights.decode_s16((z*(width+1)+x)*2)*.001

func ground_y(p: Vector2) -> float:
	for run in STAIRS:
		if absf(p.x-run[0])<run[3]*.5 and p.y>=run[1] and p.y<run[2]:
			var step:float=(run[2]-run[1])/run[4]
			var start:float=run[1]+floorf((p.y-run[1])/step)*step
			return _bed(Vector2(run[0],start))+.018
	return _bed(p)

func _bed(p: Vector2) -> float:
	var x := clampi(floori(p.x),0,width-1)
	var z := clampi(floori(p.y),0,depth-1)
	var v := (p-Vector2(x,z)).clamp(Vector2.ZERO,Vector2.ONE)
	# 对角线与网格索引一致，避免双线性插值导致角色踩空。
	if v.x+v.y <= 1.:
		return _height(x,z)*(1.-v.x-v.y)+_height(x+1,z)*v.x+_height(x,z+1)*v.y
	return _height(x+1,z+1)*(v.x+v.y-1.)+_height(x+1,z)*(1.-v.y)+_height(x,z+1)*(1.-v.x)

func xyz(p: Vector2,lift:=0.) -> Vector3:
	return Vector3(p.x,ground_y(p)+lift,p.y)

func _draw_ground() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	for z in depth+1:
		for x in width+1:
			verts.append(Vector3(x,_height(x,z),z))
			var dx := _height(maxi(x-1,0),z)-_height(mini(x+1,width),z)
			var dz := _height(x,maxi(z-1,0))-_height(x,mini(z+1,depth))
			normals.append(Vector3(dx,2.,dz).normalized())
			if x<width and z<depth:
				var a := z*(width+1)+x
				var b := a+width+1
				idx.append_array([a,a+1,b,b,a+1,b+1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var ground := MeshInstance3D.new()
	ground.name="Valley"
	ground.mesh=mesh
	var mat := ShaderMaterial.new()
	mat.shader=preload("res://mill_hills/terrain.gdshader")
	var image := Image.create_from_data(width*res,depth*res,false,Image.FORMAT_R8,_surface)
	mat.set_shader_parameter("zones",ImageTexture.create_from_image(image))
	mat.set_shader_parameter("extent",Vector2(width,depth))
	ground.material_override=mat
	add_child(ground)
