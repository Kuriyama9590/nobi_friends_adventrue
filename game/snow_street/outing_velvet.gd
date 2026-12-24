extends RefCounted
## 试衣帘从镜头近处滑开，丝绒褶子沿着帘杆收拢。末端留一条象牙白滚边。
static func build()->Node3D:
	var room:=Node3D.new()
	room.name="DressingCurtain"
	var verts:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	var rows:=[.0,.031,.042,.058,.065,.138,1.33,1.359,1.37,1.411]
	for r in rows.size():
		for i in 97:
			var u:=i/96.
			var rhythm:=u*8.*TAU
			var depth:=.038*cos(rhythm)+.006*cos(2.*rhythm)
			var wave:=.91+.127*sin(rhythm+.56)
			var base:=Color("22625b")
			if r in [1,2,7] or i<2:base=Color("e6bb68")
			elif r==3 or i==2:base=Color("f4dcaa")
			elif r==6:base=Color("2a7267")
			verts.append(Vector3((u-.5)*1.212,rows[r]+.005*cos(rhythm),depth))
			colors.append(Color(base.r*wave,base.g*wave,base.b*wave))
			if r==0 or i==0:continue
			var p:=verts.size()-1
			indices.append_array(PackedInt32Array([p-98,p-1,p,p,p-97,p-98]))
	var mesh:=ArrayMesh.new()
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_COLOR]=colors
	data[Mesh.ARRAY_INDEX]=indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	var cloth:=MeshInstance3D.new()
	cloth.mesh=mesh
	cloth.material_override=mat
	cloth.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(cloth)
	return room
