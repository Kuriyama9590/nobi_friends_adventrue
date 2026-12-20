extends RefCounted

# 两种部件都沿中心线放样。每层用局部的宽轴和厚轴，末端逐渐收圆。
const STEPS:=64

const EAR_HINGE:=Vector3(42.,51.,38.)
const EAR_TIP:=Vector3(68.,1.,81.)

static func flop() -> ArrayMesh:
	# 耳冠向前卷过太阳穴，耳梢沿脸侧垂下。厚轴从前额转向脸颊外法线。
	var axis:=[EAR_TIP,Vector3(68,3,81),Vector3(67.5,8,81),
		Vector3(66,17,80),Vector3(64.5,29,75),Vector3(62.5,43,65),
		Vector3(58,56,52),Vector3(52,68,37),Vector3(48,78,25),
		Vector3(47,84,16),Vector3(47,86,11)]
	var radii:=[Vector2.ZERO,Vector2(12,9),Vector2(22,16),Vector2(30,22),
		Vector2(34,26),Vector2(37,32),Vector2(41,37),Vector2(40,38),
		Vector2(30,30),Vector2(16,19),Vector2.ZERO]
	return _sweep(axis,radii,false)

static func cat_tail() -> ArrayMesh:
	# 从臀后向右绕出，末梢略向头部回卷。
	var axis:=[Vector3(0,0,16),Vector3(5,0,12),Vector3(21,0,4),Vector3(51,-1,-2),
		Vector3(75,2,-2),Vector3(93,9,3),Vector3(104,21,12),
		Vector3(108,30,17),Vector3(108,35,20),Vector3(107,37,21)]
	var radii:=[]
	for r in [0.,5.,7.,8.,8.6,9.4,10.,9.6,6.,0.]: radii.append(Vector2.ONE*r)
	return _sweep(axis,radii,true)

static func _sample(arr:Array,i:int,t:float) -> Variant:
	return arr[i].cubic_interpolate(arr[i+1],arr[maxi(0,i-1)],arr[mini(i+2,arr.size()-1)],t)

static func _sweep(axis:Array,radii:Array,bend:bool) -> ArrayMesh:
	var verts:=PackedVector3Array()
	var norms:=PackedVector3Array()
	var faces:=PackedInt32Array()
	var rows:=(axis.size()-1)*5+1
	var directions:=PackedVector3Array()
	for i in rows:
		var k:=mini(i/5,axis.size()-2)
		var t:=float(i-k*5)/5.
		var p:Vector3=_sample(axis,k,t)
		var r:Vector2=_sample(radii,k,t)
		var dir:=Vector3.UP
		if bend:
			var a:Vector3=_sample(axis,k,t-.01)
			var b:Vector3=_sample(axis,k,t+.01)
			dir=(b-a).normalized()
		var x:=dir.cross(Vector3.BACK).normalized()
		if not bend:
			x=x.rotated(Vector3.UP,.56*(1.-smoothstep(28.,82.,p.y)))
		var z:=x.cross(dir)
		# 14 版原有的中线、厚度和扭转角决定侧面长弧。只修正正面两侧，
		# 让耳梢呈圆帽状，朝前的弧顶和贴近耳根的部分维持原形。
		var radius:=Vector2(x.x*r.x,z.x*r.y).length()
		var cap:=clampf((p.y-EAR_TIP.y)/24.5,0.,1.)
		var width:=31.6*sqrt(cap*(2.-cap))
		var amount:=1.-smoothstep(33.,63.,p.y)
		directions.append(dir)
		for j in STEPS:
			var angle:=TAU*j/STEPS
			var point:=p+x*r.x*sin(angle)+z*r.y*cos(angle)
			if not bend and amount>0.:
				var side:=(point.x-p.x)/maxf(radius,.001)
				var influence:=amount*(1.-smoothstep(70.,92.,point.z))
				point.x=lerpf(point.x,65.3+side*width,influence)
			verts.append(point)
			if i==0:continue
			var n:=i*STEPS+j
			var next:=i*STEPS+(j+1)%STEPS
			if i>1:faces.append_array([n-STEPS,n,next-STEPS])
			if i<rows-1:faces.append_array([next-STEPS,n,next])
	for i in rows:
		for j in STEPS:
			var a:=verts[i*STEPS+(j+1)%STEPS]-verts[i*STEPS+(j+STEPS-1)%STEPS]
			var b:=verts[mini(i+1,rows-1)*STEPS+j]-verts[maxi(0,i-1)*STEPS+j]
			var n:=a.cross(b).normalized()
			if i==0:n=-directions[i]
			if i==rows-1:n=directions[i]
			norms.append(n)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=norms
	arrays[Mesh.ARRAY_INDEX]=faces
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
