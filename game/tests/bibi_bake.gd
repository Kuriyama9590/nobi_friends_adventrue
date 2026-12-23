extends SceneTree
## 先运行 bibi_turn.py，只打包四视图定稿。
const Version=preload("res://tests/friend_version.gd")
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
	if count!=14338 or source.get_length()!=4+count*32+28672*3*4:
		push_error("Bibi 网格数量或数据长度不符，已保留原定稿")
		quit(1)
		return
	var arr:=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=source.get_buffer(count*12).to_vector3_array()
	arr[Mesh.ARRAY_NORMAL]=source.get_buffer(count*12).to_vector3_array()
	arr[Mesh.ARRAY_TEX_UV]=source.get_buffer(count*8).to_vector2_array()
	arr[Mesh.ARRAY_INDEX]=source.get_buffer(source.get_length()-source.get_position()).to_int32_array()
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	if Version.geometry(mesh)!=Version.BIBI_HEAD:
		push_error("输入与 Bibi 双侧精修头模不一致，已保留原定稿。请先复核四视图和版本记录")
		quit(1)
		return
	if "--check" in OS.get_cmdline_user_args():
		print("Bibi bake checked, unchanged")
		quit(0)
		return
	var target:="bibi_turn.res"
	quit(ResourceSaver.save(mesh,"res://nobi_study/"+target,ResourceSaver.FLAG_COMPRESS))
