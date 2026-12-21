extends SceneTree
## 仅在隔离桌面用 Godot 4.8 --path game --audio-driver Dummy --script <本文件绝对路径>。
## 取正式样角运行时生成的网格和表情，写出一个无需本地服务器的 WebGL 数据文件。
const Studio = preload("res://nobi_study/friends.gd")
const Rabbit = preload("res://nobi_study/nobi.gd")
const Carrot = preload("res://nobi_study/yesbi.gd")
var meshes := []
var keys := {}
var raw := PackedByteArray()

func _initialize() -> void:
	_export.call_deferred()

func _geometry(mesh: Mesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normal: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert(pos.size() < 65536)
	# 保留每个顶点和三角形。坐标以原画像素的 1/128 打包，法线与耳瓣权重用有符号归一化数。
	var bytes := PackedByteArray()
	bytes.resize(pos.size()*16 + indices.size()*2)
	for j in pos.size():
		for k in 3:
			bytes.encode_s16(j*16+k*2,roundi(pos[j][k]*128.0))
			bytes.encode_s16(j*16+6+k*2,roundi(normal[j][k]*32767.0))
		if uv != null:
			for k in 2:
				bytes.encode_s16(j*16+12+k*2,roundi(uv[j][k]*32767.0))
	for j in indices.size():
		bytes.encode_u16(pos.size()*16+j*2,indices[j])
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	var key := digest.finish().hex_encode()
	if not keys.has(key):
		keys[key]=meshes.size()
		meshes.append([raw.size(),pos.size(),indices.size()])
		raw.append_array(bytes)
	return keys[key]

func _parts(parent: Node, xf: Transform3D, pieces: Array, joint: String) -> void:
	for child in parent.get_children():
		if not child is Node3D: continue
		var t: Transform3D = xf*child.transform
		var label: String = joint if child is MeshInstance3D else str(child.name)
		if child is MeshInstance3D:
			var mat: ShaderMaterial = child.material_override
			var coat: Color = mat.get_shader_parameter("coat")
			var v := PackedFloat32Array()
			for p in [t.basis.x,t.basis.y,t.basis.z,t.origin]:
				v.append_array([p.x,p.y,p.z])
			pieces.append([_geometry(child.mesh),mat.get_shader_parameter("feature"),[coat.r,coat.g,coat.b],Array(v),joint])
		_parts(child,t,pieces,label)

func _export() -> void:
	var actors := []
	for hero in Studio.HEROES:
		var actor = Carrot.new() if hero=="Yesbi" else Rabbit.new()
		actor.hero = hero
		root.add_child(actor)
		if hero=="Bibi" and actor.parts.head.get_child(0).mesh!=Studio.TurnHead:
			printerr("Bibi 未使用四视图定稿，取消导出")
			quit(1)
			return
		actor.animate({},"smile",0.0,false)
		actor.canvas.render_target_update_mode=SubViewport.UPDATE_ONCE
		actors.append(actor)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var friends := []
	for i in actors.size():
		var actor = actors[i]
		var image: Image = actor.canvas.get_texture().get_image()
		if not image or not image.get_used_rect().has_area():
			printerr("没有取得角色表情 ",actor.hero)
			quit(1)
			return
		var pieces := []
		_parts(actor, Transform3D.IDENTITY,pieces,"")
		var face := Marshalls.raw_to_base64(image.save_png_to_buffer())
		print(actor.hero," parts ",pieces.size()," face ",image.get_used_rect())
		friends.append({"name":actor.hero,"scale":Studio.SCALE*Studio.RATIO[i],"pieces":pieces,"face":face})
	var out := FileAccess.open("res://../docs/圣诞小屋/五小只数据.js",FileAccess.WRITE)
	if not out:
		printerr("无法写出文件 ",FileAccess.get_open_error())
		quit(1)
		return
	out.store_line("// 由 tools/export_christmas_friends.gd 从 game/nobi_study 生成。不要手改。")
	out.store_line("const friendsData="+JSON.stringify(friends))
	out.store_line("const friendsMeshes="+JSON.stringify(meshes))
	out.store_line("const friendsBytes='"+Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))+"'")
	var fur := FileAccess.get_file_as_string("res://nobi_study/fur.gdshader")
	out.store_line("const friendsFur="+JSON.stringify(fur.substr(fur.find("void fragment()")).strip_edges()))
	print("mesh count ",meshes.size()," size ",out.get_position())
	out.close()
	quit(0)
