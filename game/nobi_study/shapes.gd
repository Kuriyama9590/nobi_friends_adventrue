extends RefCounted

# 猫尾沿中心线放样。每层用局部的宽轴和厚轴，末端逐渐收圆。
const STEPS:=64

const EAR_HINGE:=Vector3(42.,51.,38.)

static func cat_tail() -> ArrayMesh:
	# 从臀后向右绕出，末梢略向头部回卷。
	var axis:=[Vector3(0,0,16),Vector3(5,0,12),Vector3(21,0,4),Vector3(51,-1,-2),
		Vector3(75,2,-2),Vector3(93,9,3),Vector3(104,21,12),
		Vector3(108,30,17),Vector3(108,35,20),Vector3(107,37,21)]
	var radii:=[]
	for r in [0.,5.,7.,8.,8.6,9.4,10.,9.6,6.,0.]: radii.append(Vector2.ONE*r)
	return _sweep(axis,radii)

static func _sample(arr:Array,i:int,t:float) -> Variant:
	return arr[i].cubic_interpolate(arr[i+1],arr[maxi(0,i-1)],arr[mini(i+2,arr.size()-1)],t)

static func _sweep(axis:Array,radii:Array) -> ArrayMesh:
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
		var a:Vector3=_sample(axis,k,t-.01)
		var b:Vector3=_sample(axis,k,t+.01)
		var dir:=(b-a).normalized()
		var x:=dir.cross(Vector3.BACK).normalized()
		var z:=x.cross(dir)
		directions.append(dir)
		for j in STEPS:
			var angle:=TAU*j/STEPS
			var point:=p+x*r.x*sin(angle)+z*r.y*cos(angle)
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
