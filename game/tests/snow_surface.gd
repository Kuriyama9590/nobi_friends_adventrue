extends RefCounted
## 烘焙时合并同一层的面片。保留缝线和石纹使用的局部坐标。
var pts:=PackedVector3Array()
var normals:=PackedVector3Array()
var tint:=PackedColorArray()
var tex:=PackedVector2Array()
var flags:=PackedVector2Array()
var faces:=PackedInt32Array()

func point(p:Vector3,c:Color,uv:Vector2,tag:Vector2)->void:
	pts.push_back(p)
	normals.push_back(Vector3.ZERO)
	tint.push_back(c)
	tex.push_back(uv)
	flags.push_back(tag)

func tri(a:int,b:int,c:int)->void:
	var n:=(pts[b]-pts[a]).cross(pts[c]-pts[a])
	normals[a]+=n
	normals[b]+=n
	normals[c]+=n
	faces.push_back(a)
	faces.push_back(c)
	faces.push_back(b)

func patch(a:int,b:int,c:int,d:int)->void:
	tri(a,b,c)
	tri(c,b,d)

func finish(scene:Node3D,parent:Node3D,title:String,shader:Shader)->void:
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	for i in normals.size():normals[i]=normals[i].normalized() if normals[i].length_squared()>1e-16 else Vector3.UP
	data[Mesh.ARRAY_VERTEX]=pts
	data[Mesh.ARRAY_NORMAL]=normals
	data[Mesh.ARRAY_COLOR]=tint
	data[Mesh.ARRAY_TEX_UV]=tex
	data[Mesh.ARRAY_TEX_UV2]=flags
	data[Mesh.ARRAY_INDEX]=faces
	var obj:=MeshInstance3D.new()
	obj.name=title
	obj.mesh=ArrayMesh.new()
	obj.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	obj.material_override=mat
	parent.add_child(obj)
	obj.owner=scene
