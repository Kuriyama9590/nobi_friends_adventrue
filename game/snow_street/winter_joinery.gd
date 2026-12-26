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

func _init(district:Node3D)->void:
	var cube:=BoxMesh.new()
	cube.size=Vector3.ONE
	# 原有圆角方块在顶点着色器按实际尺寸倒角，共用烘焙过的单位网格。
	var rounded:=district.find_child("Batch4",true,false) as MultiMeshInstance3D
	var bead:=SphereMesh.new()
	bead.radial_segments=10
	bead.rings=4
	bead.height=1.
	bead.radius=.5
	var peg:=CylinderMesh.new()
	peg.radial_segments=10
	peg.rings=0
	peg.height=1.
	peg.top_radius=.5
	peg.bottom_radius=.5
	var peak:=peg.duplicate() as CylinderMesh
	peak.top_radius=0.
	meshes=[cube,rounded.multimesh.mesh,bead,peg,peak]
	for i in 3:meshes.append(_cornice(i))
	meshes.append(_pantile())
	var oval_mesh:=bead.duplicate() as SphereMesh
	oval_mesh.radial_segments=20
	oval_mesh.rings=10
	meshes.append(oval_mesh)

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

func _cornice(variant:int)->ArrayMesh:
	var points:=PackedVector3Array()
	const N:=24
	for i in N+1:
		var t:=float(i)/N
		var f:=t*TAU
		var heft:=sin(f*3.+variant)*.077+sin(f*6.-variant*.5)*.036
		var drip:=pow(.5+.5*cos(f*(4+variant)+1.8+cos(3.*f)),5.)*.25
		var weight:=0. if i in [0,N] else 1.
		var h:float=heft*weight
		var low:float=drip*weight
		var z:float=(cos(f*2.+variant)*.038+heft*.31)*weight
		for yz:Vector2 in [Vector2(.02,-.5),Vector2(.264+h,-.31),Vector2(.371+h,.01),
				Vector2(.326+h,.29+z),Vector2(.152+h,.437+z),Vector2(-.045-low*.56,.46+z),
				Vector2(-.182-low,.38+z),Vector2(-.234-low,.21),Vector2(-.157,-.03),Vector2(-.112,-.5)]:
			points.append(Vector3(t-.5,yz.x,yz.y))
	return _skin(points,N,10)

func _pantile()->ArrayMesh:
	# 只露在雪线外的半圆筒瓦，瓦头翻边比身子厚，后段收窄。
	var points:=PackedVector3Array()
	for row:Vector3 in [Vector3(-.5,.371,.242),Vector3(.313,.417,.296),
			Vector3(.331,.456,.291),Vector3(.417,.49,.267),Vector3(.5,.451,.259)]:
		for i in 9:
			var a:=PI*i/8.
			points.append(Vector3(cos(a)*row.y,sin(a)*row.y*1.57-.285,row.x))
		for i in 9:
			var a:=PI*(8-i)/8.
			points.append(Vector3(cos(a)*row.z,sin(a)*row.z*1.57-.285,row.x))
	return _skin(points,4,18)
