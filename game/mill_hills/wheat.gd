extends RefCounted
## 一支麦株有两片折叶、弯秆、两列小穗和麦芒。每个实例只存根点和姿态。
const Kit=preload("res://mill_3d/kit.gd")
const UP:=Vector3.UP
const GOLD:=Color("f7c35e")
const STRAW:=Color("c9903e")
const EAR:=Color("ffe298")

static func _leaf(k,base:Vector3,dir:Vector3,green:Color) -> void:
	var w:=dir.cross(UP)*.038
	var mid:=base+dir*.109+UP*.181
	var tip:=base+dir*.287+UP*.143
	var ridge:=mid+UP*.024
	for s:float in [-1.,1.]:
		var edge:=mid+s*w
		var ink:=Color(green.lightened(.155 if s>0. else .0),0.)
		k.tri(base,ridge,edge,ink)
		k.tri(edge,ridge,tip,ink)

static func _spikelet(k,base:Vector3,axis:Vector3,side:float,i:int) -> void:
	var lean:=Vector3.RIGHT*side
	var tip:=base+axis*.085+lean*.034
	var belly:=base.lerp(tip,.51)+lean*.007
	var across:=Vector3.BACK
	var spine:=(tip-base).normalized()
	var hue:=STRAW.lerp(EAR,.44+.045*i)
	for j in 5:
		var v:=across.rotated(spine,j*TAU/5.)
		var w:=across.rotated(spine,(j+1)*TAU/5.)
		var p:=belly+v*.023
		var q:=belly+w*.023
		var start:int=k._vertices.size()
		k.tri(base,p,q,hue)
		k.tri(tip,q,p,hue.lightened(.1))
		for n in range(start,start+6):
			var local:Vector3=k._vertices[n]-belly
			k._normals[n]=(local-.81*local.project(tip-base)).normalized()
	k.tri(tip-across*.004,tip+across*.004,tip+axis*.102+lean*.038,EAR)

static func _stalk() -> ArrayMesh:
	var k=Kit.new()
	var base:=-UP*.039
	var elbow:=Vector3(.013,.432,0.)
	var ear:=Vector3(.082,.782,0.)
	var axis:=Vector3(.27,.963,0.)
	# 远处留下交叉的麦秆和穗心，近处增加分粒、折痕与芒。
	for across:Vector3 in [Vector3.RIGHT,Vector3.BACK]:
		var w:=across*.012
		k.quad(base-w,base+w,elbow+w,elbow-w,Color(Color("9e8536"),0.))
		k.quad(elbow-w,elbow+w,ear+w*.66,ear-w*.66,Color(Color("dfac51"),0.))
		var mid:=ear+axis*.118
		var tip:=ear+axis*.26
		k.quad(ear-w,ear+w,mid+w*3.3,mid-w*3.3,STRAW)
		k.tri(mid-w*3.3,mid+w*3.3,tip,GOLD)
	_leaf(k,UP*.24,Vector3(-.72,0,.694),Color("90973a"))
	var far_indices:PackedInt32Array=k._indices.duplicate()
	_leaf(k,elbow,Vector3(.58,0,-.815),Color("b7aa40"))
	for i in 5:
		for side:float in [-1.,1.]:
			_spikelet(k,ear+axis*(.042*i+.011*side),axis,side,i)
	var mesh:=ArrayMesh.new()
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=k._vertices
	data[Mesh.ARRAY_NORMAL]=k._normals
	data[Mesh.ARRAY_COLOR]=k._inks
	data[Mesh.ARRAY_TEX_UV]=k._uv
	data[Mesh.ARRAY_INDEX]=k._indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{.016:far_indices})
	return mesh

static func _patch(parent:Node3D,key:Vector2i,id:int,plants:Array,mesh:ArrayMesh,material:ShaderMaterial) -> void:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=plants.size()
	var bounds:=AABB(plants[0].origin,Vector3.ZERO)
	for i in plants.size():
		mm.set_instance_transform(i,plants[i])
		bounds=bounds.expand(plants[i].origin)
	# 无头后端不回读实例矩阵，主动保留叶宽、麦高和风摆余量。
	mm.custom_aabb=AABB(bounds.position-Vector3(.72,.12,.72),bounds.size+Vector3(1.44,1.65,1.44))
	var batch:=MultiMeshInstance3D.new()
	batch.name="Field%d_%d_%d"%[id,key.x,key.y]
	batch.multimesh=mm
	batch.material_override=material
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)

# 半米栅格和斜向路缘并不完全重合。按道路折线半宽再让出叶尖长度。
static func _lanes(town,bounds:Rect2) -> Array:
	var lanes:=[]
	for road in town.layout.roads:
		var line:PackedVector2Array=road.xy
		var margin:float=road.width*.5+.33
		for i in range(1,line.size()):
			if bounds.grow(margin).intersects(Rect2(line[i-1],Vector2.ZERO).expand(line[i]).grow(.01)):
				lanes.append([line[i-1],line[i],margin*margin])
	for house in town.houses:
		if bounds.grow(3.).has_point(house.stop):
			lanes.append([house.door,house.stop,1.45*1.45])
	return lanes

static func _clear(p:Vector2,lanes:Array) -> bool:
	for lane in lanes:
		var edge:=Geometry2D.get_closest_point_to_segment(p,lane[0],lane[1])
		if p.distance_squared_to(edge)<lane[2]:return false
	return true

static func build(town,fields:Array,material:ShaderMaterial) -> Array:
	var bed:=Node3D.new()
	bed.name="Wheat"
	town.add_child(bed)
	var mesh:=_stalk()
	var roots:=[]
	for id in fields.size():
		var rng:=RandomNumberGenerator.new()
		rng.seed=14711+id
		var poly:PackedVector2Array=town.polygon(fields[id])
		var bounds:=Rect2(poly[0],Vector2.ZERO)
		for v in poly:bounds=bounds.expand(v)
		var lanes:=_lanes(town,bounds)
		var patches:={}
		var points:=PackedVector2Array()
		for i in ceili(bounds.size.x/.225):
			for j in ceili(bounds.size.y/.196):
				var p:=bounds.position+Vector2(.225*i+.112,.196*j+.098)
				p+=Vector2(rng.randf_range(-.078,.078),rng.randf_range(-.082,.082))
				if p.x>=9. and p.y>=195.:continue
				if not Geometry2D.is_point_in_polygon(p,poly):continue
				if town._surface[town._surface_index(p)]!=0 or not town.walkable(p) or not _clear(p,lanes):continue
				var key:=Vector2i(floori(p.x/10.),floori(p.y/10.))
				if not patches.has(key):patches[key]=[]
				var h:=.964+.065*sin(p.x*1.09+p.y*.41)+rng.randf_range(-.105,.109)
				var basis:=Basis(UP,rng.randf()*TAU).scaled(Vector3(1.,h,1.))
				patches[key].append(Transform3D(basis,town.xyz(p)))
				points.append(p)
		roots.append(points)
		for key:Vector2i in patches:_patch(bed,key,id,patches[key],mesh,material)
	return roots
