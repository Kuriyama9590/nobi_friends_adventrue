extends SceneTree
## 在隔离工程中，把从 Blender 复开的模型装回原本的两个枢轴。未核对不覆盖任何游戏文件。
const Friend=preload("res://snow_street/snow_friend.gd")

func _initialize()->void:
	call_deferred("_run")

func _fail(what:String)->void:
	printerr("FAIL ",what)
	quit(1)

func _points(f:FileAccess,count:int)->PackedVector3Array:
	var v:=f.get_buffer(count*12).to_float32_array()
	var points:=PackedVector3Array()
	points.resize(count)
	for i in count:points[i]=Vector3(v[3*i],v[3*i+1],v[3*i+2])
	return points

func _run()->void:
	var dir:=OS.get_environment("SNOW_WORKSHOP")
	var src:=OS.get_environment("SNOW_CAPTURE")
	var out:=dir.path_join("yard_friend.scn")
	if not dir.is_absolute_path() or not src.is_absolute_path() or FileAccess.file_exists(out):
		_fail("absolute sources and fresh output required")
		return
	var spec:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(src.path_join("snow.json")))
	var model:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("outfit.json")))
	var path:=dir.path_join("outfit.bin")
	if model.get("schema")!=1 or model.capture!=spec.sha256 or model.sha256!=FileAccess.get_sha256(path):
		_fail("source changed")
		return
	var keys:={}
	for entry in spec.pieces:keys[entry.path]=entry.material
	var f:=FileAccess.open(path,FileAccess.READ)
	var parent:=Node3D.new()
	parent.name="YardFriend"
	parent.set_meta("model_version",1)
	parent.set_meta("source_hash",model.sha256)
	for name in ["Belly","Head"]:
		var pivot:=Node3D.new()
		pivot.name=name
		pivot.position=Friend.BELLY_POS if name=="Belly" else Friend.HEAD_POS
		parent.add_child(pivot)
		pivot.owner=parent
	var total:=0
	for entry in model.pieces:
		var k:=String(entry.path)
		if keys.get(k)!=entry.material or f.get_position()!=int(entry.offset):
			_fail(k+" unexpected layer")
			return
		keys.erase(k)
		var count:=int(entry.vertices)
		var ni:=int(entry.indices)
		if count<3 or count>250000 or ni<3 or ni%3!=0 or ni>900000 or f.get_length()-f.get_position()<count*28+ni*4:
			_fail(k+" triangle count")
			return
		var vs:=_points(f,count)
		var ns:=_points(f,count)
		var colors:=f.get_buffer(count*4)
		var indices:=f.get_buffer(ni*4).to_int32_array()
		var cs:=PackedColorArray()
		cs.resize(count)
		for j in count:
			if not vs[j].is_finite() or vs[j].length()>1.35 or not ns[j].is_normalized():
				_fail(k+" vertex or normal")
				return
			cs[j]=Color8(colors[j*4],colors[j*4+1],colors[j*4+2],colors[j*4+3])
		for i in indices:
			if i<0 or i>=count:
				_fail(k+" vertex index")
				return
		var arr:=[]
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=vs
		arr[Mesh.ARRAY_NORMAL]=ns
		arr[Mesh.ARRAY_COLOR]=cs
		arr[Mesh.ARRAY_INDEX]=indices
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
		var target:=parent.get_node(k.get_slice("/",0)) as Node3D
		if k.get_slice_count("/")==3:
			var section:=k.get_slice("/",1)
			if not target.has_node(section):
				var slot:=Node3D.new()
				slot.name=section
				target.add_child(slot)
				slot.owner=parent
				slot.visible=section=="BodyTrim" or section.ends_with("0")
			target=target.get_node(section) as Node3D
		var part:=MeshInstance3D.new()
		part.name=k.get_file()
		part.mesh=mesh
		part.set_meta("finish",String(entry.material))
		target.add_child(part)
		part.owner=parent
		total+=ni/3
	var complete:=f.get_position()==f.get_length() and keys.is_empty()
	f.close()
	var packed:=PackedScene.new()
	if not complete or packed.pack(parent)!=OK or ResourceSaver.save(packed,out,ResourceSaver.FLAG_COMPRESS)!=OK:
		_fail("pack")
		return
	parent.free()
	var again:=ResourceLoader.load(out,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var probe:=again.instantiate()
	for info in spec.pieces:
		var mi:=probe.get_node_or_null(info.path) as MeshInstance3D
		if not mi or mi.get_meta("finish")!=info.material or mi.mesh.get_surface_count()!=1:
			_fail(str(info.path))
			return
	print("YARD_PACK_OK ",spec.pieces.size()," groups ",total," triangles ",FileAccess.get_sha256(out))
	probe.free()
	quit()
