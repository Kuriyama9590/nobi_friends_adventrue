extends RefCounted
## 对一体头网格按 UV 读出耳区，按与 ear_motion.gdshaderinc 相同的权重重建姿势。
static func ear_vertices(model:Node3D,posed:=true) -> PackedVector3Array:
	var head:Node3D=model.get("parts").head
	var part:=head.get_child(0) as MeshInstance3D
	var data:=part.mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var weights:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var result:=PackedVector3Array()
	var motion:Transform3D=model.get("ear_motion")
	var mat:=part.material_override as ShaderMaterial
	var flick:float=mat.get_shader_parameter("flick")
	var breath:float=mat.get_shader_parameter("breath")
	for i in vertices.size():
		if weights[i].x<.5:continue
		var p:=vertices[i]
		if posed:
			var root:=p+smoothstep(41.,96.,p.y)*Vector3(1.8*breath,0.,flick+.038*p.x*breath)
			p=head.transform*root.lerp(motion*p,weights[i].y)
		result.append(p)
	return result
