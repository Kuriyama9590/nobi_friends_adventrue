extends SceneTree
## 先运行 bibi_turn.py，只打包四视图定稿。
const OUT:="res://builds/verify/nobi/"
func _initialize() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))!=OK:
		push_error("无法创建烘焙目录")
		quit(1)
		return
	var source:=FileAccess.open(OUT+"turn.bin",FileAccess.READ)
	if source==null:
		push_error("请先运行 bibi_turn.py")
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
	var target:="bibi_turn.res"
	quit(ResourceSaver.save(mesh,"res://nobi_study/"+target,ResourceSaver.FLAG_COMPRESS))
