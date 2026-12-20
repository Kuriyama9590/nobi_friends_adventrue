extends Node3D
## 平面以米计，直接对应图纸的东、南轴。碰撞与几何都读取同一份烘焙数据。
const Kit = preload("res://mill_3d/kit.gd")
const Wildflowers = preload("res://mill_hills/wildflowers.gd")
const RADIUS := 0.4
const RiverArch=preload("res://mill_hills/river_arch.gd")
const Quay=preload("res://mill_hills/quay.gd")
const PIER:=Rect2(174,109,4,4)
const SLUICE:=Rect2(91,151,4,4)
const Fair=preload("res://mill_hills/ice_fair.gd")
var _no_plants:Dictionary={}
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
var landscape:=ShaderMaterial.new()
var plant_material:=ShaderMaterial.new()
var meadow := ShaderMaterial.new()
var _grass_roots:=PackedVector2Array()
var hoofprints:=PackedVector2Array()
var old_roots:Array[Vector3]=[]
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
	a = a.grow(maxf(RADIUS,PLANT_GAP)+.001)
	for x in range(floori(a.position.x/8),floori(a.end.x/8)+1):
		for z in range(floori(a.position.y/8),floori(a.end.y/8)+1):
			var key := Vector2i(x,z)
			if not _bins.has(key): _bins[key]=[]
			_bins[key].append(pts)

func load_ground() -> void:
	plant_material.shader=preload("res://mill_hills/plants.gdshader")
	layout = JSON.parse_string(FileAccess.get_file_as_string("res://mill_hills/layout.json"))
	width = int(layout.width)
	depth = int(layout.depth)
	res = int(layout.res)
	_surface = Marshalls.base64_to_raw(layout.mask).decompress(width*depth*res*res, FileAccess.COMPRESSION_DEFLATE)
	_heights = Marshalls.base64_to_raw(layout.heights).decompress((width+1)*(depth+1)*2, FileAccess.COMPRESSION_DEFLATE)
	# 与建筑轮廓一样，地图折线只需在读取图纸时转换一次。
	for road in layout.roads:road.xy=polygon(road.xy)
	for i in layout.water.size():layout.water[i]=polygon(layout.water[i])
	Quay.restore_bank(self)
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
		if k in Fair.IDS:
			for pad:Rect2 in Fair.pads(k,outlines[k]):
				_barrier(Fair.corners(pad))
		else:
			_barrier(outlines[k])
	for pad in [PIER.grow(.6),SLUICE.grow(.6),Quay.DECK.grow(.57),Quay.SHED.grow(.51),
			Rect2(168.6,125.5,4.,3.92),Rect2(168.6,135.,4.,4.),
			Rect2(211.,124.,17.4,8.35),Rect2(228.4,122.08,9.65,8.72)]:
		_reserve(pad)
	for span in layout.bridges:
		var a:=point(span[1])
		var b:=point(span[2])
		# 栈桥沿线按两米分段，斜桥两旁仍能长草。
		var n:=ceili(a.distance_to(b)/2.)
		for j in n:
			var start:=a.lerp(b,float(j)/n)
			var end:=a.lerp(b,float(j+1)/n)
			_reserve(Rect2(start,Vector2.ZERO).expand(end).grow(span[3]*.5+.46))
	for tree in layout.trees:
		var p := point(tree)
		_barrier(PackedVector2Array([p+Vector2(.16,.16),p+Vector2(-.16,.16),p-Vector2(.16,.16),p+Vector2(.16,-.16)]))
	_draw_ground()

# 等灯柱、长凳、栈板等实际障碍登记完再播种。
func sow_ground() -> void:
	_sow()
	preload("res://mill_hills/verge.gd").build(self)

# 三类散布共用固定物边界。只剔除落点，不改变通行掩码。
func _reserve(rect:Rect2) -> void:
	for x in range(floori(rect.position.x/8),floori(rect.end.x/8)+1):
		for z in range(floori(rect.position.y/8),floori(rect.end.y/8)+1):
			var key:=Vector2i(x,z)
			if not _no_plants.has(key):_no_plants[key]=[]
			_no_plants[key].append(rect)

# 草簇边缘和迎风摆动都需要余量，独立于人物碰撞半径。
const PLANT_GAP:=1.06

func plant_space(p:Vector2) -> bool:
	if p.x<.45 or p.y<.45 or p.x>=width-.45 or p.y>=depth-.45:return false
	var key:=Vector2i(floori(p.x/8),floori(p.y/8))
	if _no_plants.has(key):
		for rect:Rect2 in _no_plants[key]:
			if rect.has_point(p):return false
	return _clear_of_solids(p,PLANT_GAP*PLANT_GAP)

func _sow() -> void:
	# 用同一份草地区域掩码按块播种，只渲染镜头附近的草丛。
	meadow.shader=preload("res://mill_hills/meadow.gdshader")
	var patches:Array[Mesh]=[]
	for kind in 5:patches.append(Wildflowers.make(self,kind))
	# 花带跨越分块。小片起伏决定草高和开花密度，大片色区决定主花色。
	var cover:=FastNoiseLite.new()
	cover.seed=819
	cover.frequency=.21
	cover.fractal_octaves=2
	var palette:=FastNoiseLite.new()
	palette.seed=353
	palette.frequency=.094
	palette.fractal_octaves=2
	var rng:=RandomNumberGenerator.new()
	rng.seed=81218
	for z in range(0,depth,20):
		for x in range(0,width,20):
			var batch:=[[],[],[],[],[]]
			var center:=xyz(Vector2(x+10,z+10))
			for n in 760:
				var p:=Vector2(x+rng.randf()*20.,z+rng.randf()*20.)
				if p.x>=width or p.y>=depth:continue
				if _surface[_surface_index(p)]>=25:continue
				if Rect2(44.8,189.8,10.4,8.4).has_point(p):continue
				if ((p-Vector2(83.6,82.))/Vector2(7.8,2.4)).length_squared()<=1.:continue
				var patchiness:=cover.get_noise_2dv(p)
				var scale_m:=rng.randf_range(.67,1.13)*(1.+.33*patchiness)
				var roll:=rng.randf()
				var kind:=1 if roll>.74+.28*patchiness else 0
				if roll<.013+.46*smoothstep(.13,.62,patchiness):
					var tone:=palette.get_noise_2dv(p)
					kind=2 if tone<-.09 else (3 if tone<.23 else 4)
				var turn:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale_m)
				if not plant_space(p):continue
				_grass_roots.append(p)
				batch[kind].append(Transform3D(turn,xyz(p)-center))
			for kind in patches.size():
				if batch[kind].is_empty():continue
				var multi:=MultiMesh.new()
				multi.transform_format=MultiMesh.TRANSFORM_3D
				multi.mesh=patches[kind]
				multi.instance_count=batch[kind].size()
				for i in multi.instance_count:multi.set_instance_transform(i,batch[kind][i])
				var patch:=MultiMeshInstance3D.new()
				patch.name="Meadow_%d_%d_%d"%[x,z,kind]
				patch.multimesh=multi
				patch.position=center
				patch.material_override=meadow
				patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				patch.extra_cull_margin=.38
				patch.visibility_range_end=64.
				add_child(patch)
				# 穿模审计用（hills_clipping 置 meta 时才生效，常规运行无开销）：备份草丛真实矩阵。
				if has_meta("audit_grass"):patch.set_meta("roots",batch[kind])

func _surface_index(p: Vector2) -> int:
	return floori(p.y*res)*width*res+floori(p.x*res)

func walkable(p: Vector2) -> bool:
	if p.x<RADIUS or p.y<RADIUS or p.x>=width-RADIUS or p.y>=depth-RADIUS: return false
	if Quay.DECK.grow(-RADIUS).has_point(p):return _clear_of_solids(p)
	if PIER.grow(-RADIUS).has_point(p):return _clear_of_solids(p)
	var i := _surface_index(p)
	var dy := 2*width*res
	if _surface[i]==150 or _surface[i-2]==150 or _surface[i+2]==150: return false
	if _surface[i-dy]==150 or _surface[i+dy]==150: return false
	return _clear_of_solids(p)

func _clear_of_solids(p:Vector2,clearance_sq:=.15999) -> bool:
	var key := Vector2i(floori(p.x/8),floori(p.y/8))
	if _bins.has(key):
		for shape: PackedVector2Array in _bins[key]:
			if Geometry2D.is_point_in_polygon(p,shape): return false
			for j in shape.size():
				if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,shape[j-1],shape[j]))<clearance_sq:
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
	if (absf(p.y-100.)<2.7 or absf(p.y-173.)<2.1) and p.x>=166. and p.x<=205.:
		var arch:=RiverArch.height(self,p)
		if not is_nan(arch):return arch
	if p.x>=Quay.RAMP_X and p.x<=178. and p.y>=126. and p.y<=142.:
		return Quay.floor_at(p,_bed(p))
	if PIER.has_point(p):return _bed(PIER.get_center())+.145
	if SLUICE.has_point(p):return _bed(SLUICE.get_center())+.16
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

# 按真实墙线和根脚烘接触暗部。只供地表着色，和通行数据分开。
func shade_bases(lamps:Array[Vector2]) -> void:
	const SCALE:=8
	var mask:=Image.create(width*SCALE,depth*SCALE,false,Image.FORMAT_R8)
	# 先烘草根的浅影，墙脚和树根仍能在上面覆盖较深的接触阴影。
	for p in _grass_roots:
		var at:=Vector2i((p*SCALE).round())
		mask.fill_rect(Rect2i(at-Vector2i.ONE,Vector2i(2,2)),Color(.68,0.,0.))
	_grass_roots.clear()
	for h in houses:
		var loop:PackedVector2Array=h.outline
		for j in loop.size():
			var a:=loop[j-1]*SCALE
			var b:=loop[j]*SCALE
			var count:=maxi(1,ceili(a.distance_to(b)))
			for i in count:
				var offset:=Vector2i(a.lerp(b,float(i)/count).round())
				mask.fill_rect(Rect2i(offset-Vector2i(2,2),Vector2i(4,4)),Color.WHITE)
	for t in layout.trees:
		var center:=Vector2i((point(t)*SCALE).round())
		mask.fill_rect(Rect2i(center-Vector2i(3,3),Vector2i(6,6)),Color.WHITE)
	for root in old_roots:
		var origin:=Vector2(root.x,root.z)*SCALE
		var radius:=1.46*SCALE
		var center:=Vector2i(origin)
		for z in range(-12,13):
			for x in range(-12,13):
				var q:=center+Vector2i(x,z)
				var value:=1.-smoothstep(.36,1.,(Vector2(q)+Vector2(.5,.5)).distance_to(origin)/radius)
				if value>0.:mask.set_pixelv(q,Color(value,0.,0.))
	# 羊群只在原地活动，沿用地表接触阴影，蹄边无需单独的贴花或灯。
	for foot in hoofprints:
		var at:=Vector2i((foot*SCALE).round())
		mask.fill_rect(Rect2i(at-Vector2i(1,1),Vector2i(2,2)),Color.WHITE)
	for p in lamps:
		var center:=Vector2i((p*SCALE).round())
		mask.fill_rect(Rect2i(center-Vector2i(2,2),Vector2i(4,4)),Color.WHITE)
	mask.generate_mipmaps()
	landscape.set_shader_parameter("bases",ImageTexture.create_from_image(mask))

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
	var mat:=landscape
	mat.shader=preload("res://mill_hills/terrain.gdshader")
	# 平均水域覆盖率生成从岸边到深水的渐变。保留原始高精度碰撞掩码。
	var wet:=PackedByteArray()
	wet.resize(width*depth*16)
	var paving:=PackedByteArray()
	paving.resize(wet.size())
	var stride:=res >> 2
	# 主河拱桥下按两侧邻行还原岸带和水面。只改渲染副本，通行仍读原始掩码。
	var paint:=RiverArch.paint(self,_surface)
	for z in depth*4:
		var offset:=(z*stride+1)*width*res+1
		for x in width*4:
			var kind:=paint[offset+x*stride]
			if kind==150:wet[z*width*4+x]=255
			if kind==50:paving[z*width*4+x]=255
	# 石路单独下采样，水岸和木栈道不会被误判为铺装。
	var road_mask:=Image.create_from_data(width*4,depth*4,false,Image.FORMAT_R8,paving)
	road_mask.generate_mipmaps()
	mat.set_shader_parameter("road_mask",ImageTexture.create_from_image(road_mask))
	var water_mask:=Image.create_from_data(width*4,depth*4,false,Image.FORMAT_R8,wet)
	water_mask.generate_mipmaps()
	mat.set_shader_parameter("water_mask",ImageTexture.create_from_image(water_mask))
	var image := Image.create_from_data(width*res,depth*res,false,Image.FORMAT_R8,paint)
	mat.set_shader_parameter("zones",ImageTexture.create_from_image(image))
	mat.set_shader_parameter("extent",Vector2(width,depth))
	ground.material_override=mat
	add_child(ground)
