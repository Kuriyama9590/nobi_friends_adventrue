extends RefCounted

## 静态零件共用一张三角网。长度以米计，颜色用 sRGB，梁木的 UV 沿着长边。
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _inks := PackedColorArray()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()
static var _finish: ShaderMaterial


func tri(a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	if n.length_squared() < .5: return
	var i := _vertices.size()
	_vertices.append_array([a,b,c])
	_normals.append_array([n,n,n])
	_inks.append_array([color,color,color])
	_uv.append_array([Vector2.ZERO,Vector2(a.distance_to(b),0),Vector2(0,a.distance_to(c))])
	_indices.append_array([i,i+1,i+2])


func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	var n := (d-a).cross(b-a).normalized()
	if n.length_squared() < .5: return
	var i := _vertices.size()
	_vertices.append_array([a,b,c,d])
	_normals.append_array([n,n,n,n])
	_inks.append_array([color,color,color,color])
	var u := a.distance_to(b)
	var v := a.distance_to(d)
	if u>v:
		_uv.append_array([Vector2.ZERO,Vector2(u,0),Vector2(u,v),Vector2(0,v)])
	else:
		_uv.append_array([Vector2.ZERO,Vector2(0,u),Vector2(v,u),Vector2(v,0)])
	_indices.append_array([i,i+1,i+2,i,i+2,i+3])


func box(center: Vector3,size: Vector3,color: Color,basis:=Basis.IDENTITY) -> void:
	var x := basis.x*size.x*.5
	var y := basis.y*size.y*.5
	var z := basis.z*size.z*.5
	for s: float in [-1.,1.]:
		var p := center+x*s
		quad(p-y-z*s,p-y+z*s,p+y+z*s,p+y-z*s,color)
		p = center+y*s
		quad(p-x-z*s,p+x-z*s,p+x+z*s,p-x+z*s,color)
		p = center+z*s
		quad(p-x*s-y,p-x*s+y,p+x*s+y,p+x*s-y,color)


func beam(a: Vector3,b: Vector3,width: float,depth: float,color: Color) -> void:
	var y := (b-a).normalized()
	if y==Vector3.ZERO: return
	var x := (Vector3.BACK if absf(y.z)<.97 else Vector3.UP).cross(y).normalized()
	box((a+b)*.5,Vector3(width,a.distance_to(b),depth),color,Basis(x,y,x.cross(y)))


func cylinder(a: Vector3,b: Vector3,radius: float,color: Color,segments:=12,top_radius:=-1.0) -> void:
	var y := (b-a).normalized()
	if y==Vector3.ZERO: return
	var x := y.cross(Vector3.UP if absf(y.y)<.98 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var r := radius if top_radius<0 else top_radius
	var u := x
	for i in segments:
		var angle := TAU*(i+1)/segments
		var v := x*cos(angle)+z*sin(angle)
		tri(a,a+v*radius,a+u*radius,color)
		tri(b,b+u*r,b+v*r,color)
		if r>0:
			quad(a+u*radius,a+v*radius,b+v*r,b+u*r,color)
		else:
			tri(a+u*radius,a+v*radius,b,color)
		u=v


func ball(center: Vector3,radii: Vector3,color: Color,segments:=8) -> void:
	var rings := maxi(3,segments/2)
	for i in segments:
		var a := TAU*i/segments
		var b := TAU*(i+1)/segments
		var p := center-Vector3.UP*radii.y
		var q := p
		for j in range(1,rings+1):
			var t := PI*(j*1.0/rings-.5)
			var u := center+radii*Vector3(cos(a)*cos(t),sin(t),sin(a)*cos(t))
			var v := center+radii*Vector3(cos(b)*cos(t),sin(t),sin(b)*cos(t))
			if j==1: tri(p,v,u,color)
			elif j==rings: tri(p,q,u,color)
			else: quad(p,q,v,u,color)
			p=u
			q=v


func bake(parent: Node3D) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	if not _vertices.is_empty():
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=_vertices
		data[Mesh.ARRAY_NORMAL]=_normals
		data[Mesh.ARRAY_COLOR]=_inks
		data[Mesh.ARRAY_TEX_UV]=_uv
		data[Mesh.ARRAY_INDEX]=_indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	if not _finish:
		_finish=ShaderMaterial.new()
		_finish.shader=preload("res://mill_3d/finish.gdshader")
	obj.mesh=mesh
	obj.material_override=_finish
	parent.add_child(obj)
	return obj
