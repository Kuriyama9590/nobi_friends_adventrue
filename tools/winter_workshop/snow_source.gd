extends SceneTree
## 从实装雪人的独立枢轴和各档换装提取原样几何。输出限定到新目录。
const Friend = preload("res://snow_street/snow_friend.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var dest := OS.get_environment("SNOW_WORKSHOP")
	if not dest.is_absolute_path() or DirAccess.dir_exists_absolute(dest) or DirAccess.make_dir_recursive_absolute(dest) != OK:
		printerr("FAIL fresh absolute SNOW_WORKSHOP required")
		quit(1)
		return
	var actor := Friend.new()
	actor.set_meta("winter_source",true)
	root.add_child(actor)
	await process_frame
	var mats := actor._mats_for()
	var spec := {"schema":1, "source":FileAccess.get_sha256("res://snow_street/snow_friend.gd"),"pivots":{}, "pieces":[]}
	var buf := FileAccess.open(dest.path_join("snow.bin"),FileAccess.WRITE)
	for item in [actor.belly,actor.head]:
		var p: Vector3 = item.position
		spec.pivots[str(item.name)] = [p.x,p.y,p.z]
	var vc := 0
	for item in actor.find_children("*","MeshInstance3D",true,false):
		var ob := item as MeshInstance3D
		var role = mats.find_key(ob.material_override)
		var arr := ob.mesh.surface_get_arrays(0)
		var v: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		var c: PackedColorArray=arr[Mesh.ARRAY_COLOR]
		if role==null or ob.mesh.get_surface_count()!=1 or ob.transform!=Transform3D.IDENTITY or arr[Mesh.ARRAY_INDEX]!=null \
				or v.size()!=n.size() or n.size()!=c.size() or v.size()%3!=0:
			printerr("FAIL geometry ",ob.get_path())
			quit(1)
			return
		spec.pieces.append({"path":str(actor.get_path_to(ob)),"material":role,"offset":buf.get_position(),"vertices":v.size()})
		buf.store_buffer(v.to_byte_array())
		buf.store_buffer(n.to_byte_array())
		buf.store_buffer(c.to_byte_array())
		vc+=v.size()
	buf.close()
	spec["sha256"]=FileAccess.get_sha256(dest.path_join("snow.bin"))
	var meta := FileAccess.open(dest.path_join("snow.json"),FileAccess.WRITE)
	meta.store_string(JSON.stringify(spec,"\t",true,true)+"\n")
	meta.close()
	print("SNOW_CAPTURE ",spec.pieces.size()," ",vc/3," triangles ",spec.sha256)
	actor.queue_free()
	quit()
