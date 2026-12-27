extends RefCounted
## 只追加表现层。每个可独立隐藏的墙面、楼层或街区按网格合批，与所在场景共用天光和材质。
## 长宽高使用真实的米，构件的长轴同时也是木纹方向。零件不注册可交互区或碰撞。
const TAG:={"w":2,"p":10,"f":3,"g":4,"m":5,"+":1,"s":27,"j":21,"r":22,"q":30,"v":31}
const GRAIN:={"w":2,"p":2,"f":9,"m":14,"s":8}
var root:Node3D
var parent:Node3D
var surface:ShaderMaterial
var meshes:Array[Mesh]=[]
var profiles:={}
var frame:=Transform3D.IDENTITY
var palette:={}
var groups:={}
var street:=false
var family:=0
var pieces:=0

# 摆位表里的编号不能重排。编号 1 始终直接复用街区的圆角件。
const Library=preload("res://snow_street/winter_library.gd")
const Parts=preload("res://snow_street/library/street_parts.res")
const MODULES:=["街坊方木","","街坊圆珠","街坊圆柱","街坊锥头","屋檐积雪甲","屋檐积雪乙","屋檐积雪丙","半圆筒瓦","街坊细圆珠"]
const SOURCE_TYPES:={"街坊方木":&"BoxMesh","街坊圆珠":&"SphereMesh","街坊细圆珠":&"SphereMesh",
	"街坊圆柱":&"CylinderMesh","街坊锥头":&"CylinderMesh","黑胶圆盘":&"CylinderMesh"}

# 河岸和植被的剪裁表来自原街区。只为这六件同一份资源还原原来的类型名。
# 任意同尺寸的其他 ArrayMesh 都不能冒充它们。顶点与实例数量仍按原始记录核对。
static func source_type(mesh:Mesh)->StringName:
	if mesh is ArrayMesh:
		var stock:Dictionary=Parts.get_meta("models")
		for label:String in SOURCE_TYPES:
			var records:Array=stock[label]
			if records.size()==2 and records[1].parts.size()==1 and is_same(mesh,records[1].parts[0][0]):
				return SOURCE_TYPES[label]
	return mesh.get_class()

static func unit(label:String)->ArrayMesh:
	var original:=Library.single(Parts,label,{})
	var mesh:ArrayMesh=original.mesh
	original.free()
	return mesh

func _init(district:Node3D)->void:
	var rounded:=district.find_child("Batch4",true,false) as MultiMeshInstance3D
	for i in MODULES.size():
		meshes.append(rounded.multimesh.mesh if i==1 else unit(MODULES[i]))

func begin(branch:Node3D,material:ShaderMaterial,outside:=false)->void:
	root=branch
	surface=material
	street=outside
	family=0
	pieces=0
	use("")

func use(path:String)->void:
	parent=root if path.is_empty() else root.get_node(path)
	frame=Transform3D.IDENTITY

func place(x:float,z:float,yaw:=0.)->void:
	frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(x,0.,z))

# 自定义回转截面等只登记一次。与标准构件共用颜色和阴影入口。
func loft(name:String,points:PackedVector3Array,count:int)->Mesh:
	if not profiles.has(name):
		# 由截面方向判定绕序。Godot 顺时针为正面，行进方向相反的尾尖和蹄底也要有朝外的法线。
		var rings:=points.size()/count-1
		var row:=(rings/2)*count
		var center:=Vector3.ZERO
		for i in count:center+=points[row+i]/count
		if (points[row+1]-points[row]).cross(points[row+count]-points[row]).dot(points[row]-center)>0.:
			points=points.duplicate()
			for j in rings+1:
				for i in count/2:
					var a:=j*count+i
					var tip:=j*count+count-1-i
					var p:=points[a]
					points[a]=points[tip]
					points[tip]=p
		profiles[name]=_skin(points,rings,count)
	return profiles[name]

func part(shape:Mesh,p:Vector3,paint:String,rot:=Basis.IDENTITY)->void:
	var kind:=meshes.find(shape)
	if kind<0:
		kind=meshes.size()
		meshes.append(shape)
	_add(kind,p,Vector3.ONE,paint,rot)

func box(p:Vector3,size:Vector3,paint:String,rot:=Basis.IDENTITY)->void:
	_add(0,p,size,paint,rot)

func soft(p:Vector3,size:Vector3,paint:String,rot:=Basis.IDENTITY)->void:
	_add(1,p,size,paint,rot)

func ball(p:Vector3,size:Vector3,paint:String,rot:=Basis.IDENTITY)->void:
	_add(2,p,size,paint,rot)

func oval(p:Vector3,size:Vector3,paint:String,rot:=Basis.IDENTITY)->void:
	_add(9,p,size,paint,rot)

func cyl(p:Vector3,size:Vector3,paint:String,rot:=Basis.IDENTITY)->void:
	_add(3,p,size,paint,rot)

func cone(p:Vector3,size:Vector3,paint:String,rot:=Basis.IDENTITY)->void:
	_add(4,p,size,paint,rot)

func rod(a:Vector3,b:Vector3,radius:float,paint:String)->void:
	var axis:=b-a
	if axis.length_squared()<.0000001:return
	cyl((a+b)*.5,Vector3(radius*2.,axis.length(),radius*2.),paint,Basis(Quaternion(Vector3.UP,axis.normalized())))

func paint_of(paint:String)->Color:
	if palette.has(paint):return palette[paint]
	var hex:=paint.right(6)
	assert(Color.html_is_valid(hex) and (paint.length()==6 or (paint.length()==7 and TAG.has(paint[0]))),paint)
	var c:=Color(hex)
	c.a=float(TAG[paint[0]])+float(GRAIN.get(paint[0],0))/64. if paint.length()==7 else 0.
	palette[paint]=c
	return c

func _add(kind:int,p:Vector3,size:Vector3,paint:String,rot:Basis)->void:
	assert(size[size.min_axis_index()]>0. and (p+size).is_finite())
	var pos:=frame*p
	var axes:=frame.basis*rot.scaled_local(size)
	var cell:=Vector2i(floori(pos.x/32.),floori(pos.z/32.)) if street else Vector2i.ZERO
	var k:=[parent,kind,cell]
	if not groups.has(k):groups[k]=PackedFloat32Array()
	var c:=paint_of(paint)
	if family>=6:
		if c.a==21.:c.a=28.+family/64.
		elif roundi(c.a)==3:c.a=29.+family/64.
	# MultiMesh CPU 缓冲为三行仿射变换和一组自定义颜色/材质号。
	groups[k].append_array(PackedFloat32Array([
		axes.x.x,axes.y.x,axes.z.x,pos.x,axes.x.y,axes.y.y,axes.z.y,pos.y,
		axes.x.z,axes.y.z,axes.z.z,pos.z,c.r,c.g,c.b,c.a]))
	pieces+=1

func finish()->void:
	for k in groups:
		var data:PackedFloat32Array=groups[k]
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_custom_data=true
		batch.mesh=meshes[k[1]]
		batch.instance_count=data.size()/16
		batch.buffer=data
		var model:=MultiMeshInstance3D.new()
		model.name="Joinery%d_%d_%d"%[k[1],k[2].x,k[2].y]
		model.multimesh=batch
		model.material_override=surface
		model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		k[0].add_child(model)
	groups.clear()
	parent=null
	root=null

# 沿檐口先化开的薄雪和下垂的雪舌。前三种轮换，接缝收在剖面相同的地方。
# 使用归一化截面，法线由 town 着色器按实例尺寸校正。
func snow(p:Vector3,size:Vector3,index:=0,rot:=Basis.IDENTITY)->void:
	_add(5+posmod(index,3),p,size,"sf6faff",rot)

func tile(p:Vector3,size:Vector3,paint:String,rot:=Basis.IDENTITY)->void:
	_add(8,p,size,paint,rot)

func _skin(points:PackedVector3Array,rings:int,count:int)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for p in points:st.add_vertex(p)
	for i in rings:
		for j in count:
			var a:=i*count+j
			var c:=i*count+(j+1)%count
			st.add_index(a)
			st.add_index(c)
			st.add_index(a+count)
			st.add_index(c)
			st.add_index(c+count)
			st.add_index(a+count)
	# 封住两端，不让檐角露出空腔。
	for sign_i in 2:
		var edge:=sign_i*rings*count
		if count==18:
			# 瓦口是凹形环，不能用三角扇把中间的空隙也封住。
			for j in 8:
				var outer:=edge+j
				var inner:=edge+17-j
				for idx:int in ([outer,inner,outer+1,outer+1,inner,inner-1] if sign_i==0 else [outer,outer+1,inner,outer+1,inner-1,inner]):
					st.add_index(idx)
		else:
			for j in range(1,count-1):
				st.add_index(edge)
				st.add_index(edge+j+1-sign_i)
				st.add_index(edge+j+sign_i)
	st.generate_normals()
	return st.commit()
