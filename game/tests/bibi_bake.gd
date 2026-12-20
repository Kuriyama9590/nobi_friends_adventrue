extends SceneTree
## 用法见 bibi_bake.py。原始曲面仅用于离线生成，游戏加载一张带权重的资源。
const OUT:="res://builds/verify/nobi/"
func _initialize() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))!=OK:
		push_error("无法创建烘焙目录")
		quit(1)
		return
	if "--pack" in OS.get_cmdline_user_args():
		var source:=FileAccess.open(OUT+"joined.bin",FileAccess.READ)
		if source==null:
			push_error("请先运行 bibi_bake.py")
			quit(1)
			return
		var count:=source.get_32()
		var arr:=[]
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=source.get_buffer(count*12).to_vector3_array()
		arr[Mesh.ARRAY_NORMAL]=source.get_buffer(count*12).to_vector3_array()
		arr[Mesh.ARRAY_TEX_UV]=source.get_buffer(count*8).to_vector2_array()
		arr[Mesh.ARRAY_INDEX]=source.get_buffer(source.get_length()-source.get_position()).to_int32_array()
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		quit(ResourceSaver.save(mesh,"res://nobi_study/bibi_head.res",ResourceSaver.FLAG_COMPRESS))
		return
	var actor=load("res://nobi_study/nobi.gd").new()
	actor.hero="Bibi"
	var parts:Dictionary={"head":actor._loft(actor.CHEEKS,true),"ear":actor.Shapes.flop()}
	for part:String in parts:
		var out:=FileAccess.open(OUT+part+".bin",FileAccess.WRITE)
		out.store_buffer(parts[part].get_faces().to_byte_array())
	actor.ink.free()
	actor.canvas.free()
	actor.free()
	quit()
