extends SceneTree
## 仅在发行暂存工程中给五人的常驻网格附加远景索引。所有层共用定稿顶点。
const Cast=preload("res://nobi_study/friend_models.gd")
const CACHE:="res://snow_street/winter_cast.res"
var levels:=0
var cache:={}
var pieces:={}
var reference:={}

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or OS.get_cmdline_user_args()!=PackedStringArray(["--winter-stage"]) or ProjectSettings.get_setting("application/config/name")!="五小只过圣诞":
		quit(2)
		return
	run.call_deferred()

func indexed(src:ArrayMesh,face:bool)->ArrayMesh:
	var original:=src.surface_get_arrays(0)
	var old:int=original[Mesh.ARRAY_INDEX].size()
	var imported:=ImporterMesh.new()
	imported.add_surface(Mesh.PRIMITIVE_TRIANGLES,original)
	imported.generate_lods(35.,120.,[])
	if hash(original)!=hash(imported.get_surface_arrays(0)):return null
	var lods:={}
	for k in imported.get_surface_lod_count(0):
		var ids:=imported.get_surface_lod_indices(0,k)
		var err:=imported.get_surface_lod_size(0,k)
		# 面部保留约四分之一以上的三角形，屏幕误差比四肢更小。
		if ids.size()<old*(.239 if face else .118):continue
		lods[err*(2.65 if face else 1.6)]=ids
	if lods.is_empty():return null
	var packed:=ArrayMesh.new()
	packed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,original,[],lods)
	# Godot 4.8 二次压缩法线会有舍入误差。只把引擎生成的 LOD 索引表附加到原始压缩缓冲。
	var source:Array=src.get("_surfaces")
	var added:Array=packed.get("_surfaces")
	if source.size()!=1 or added.size()!=1 or not added[0].has("lods"):return null
	source[0].lods=added[0].lods
	var result:=ArrayMesh.new()
	result.set("_surfaces",source)
	levels+=lods.size()
	return result

func collect(actor:Node3D)->bool:
	for item:MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
		var source:=item.mesh as ArrayMesh
		if not source or source.get_surface_count()!=1 or source.surface_get_array_index_len(0)<1200:continue
		var joint:String=item.get_parent().name
		var name_key:="%s/%s/%d"%[actor.name,joint,item.get_index()]
		var fingerprint:=hash(source.surface_get_arrays(0))
		if not cache.has(fingerprint):
			var mesh:=indexed(source,joint in ["head","fruit"])
			if mesh==null:return false
			cache[fingerprint]=mesh
		reference[name_key]=fingerprint
		pieces[name_key]=cache[fingerprint]
	return true

func run()->void:
	for i in 5:
		var actor=Cast.make(i)
		root.add_child(actor)
		var valid:=collect(actor)
		actor.free()
		if not valid:
			printerr("角色远景索引与当前版本不相容")
			quit(3)
			return
	var group:=Resource.new()
	group.set_meta("meshes",pieces)
	if pieces.size()!=36 or ResourceSaver.save(group,CACHE,ResourceSaver.FLAG_COMPRESS)!=OK:
		quit(4)
		return
	var load_back:=ResourceLoader.load(CACHE,"Resource",ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	var shapes:Dictionary=load_back.get_meta("meshes")
	for path in reference:
		var mesh:=shapes.get(path) as ArrayMesh
		if not mesh or hash(mesh.surface_get_arrays(0))!=reference[path] or not mesh.get("_surfaces")[0].has("lods"):
			printerr("定稿网格校验失败 ",path)
			quit(5)
			return
	print("WINTER_CAST parts=",shapes.size()," meshes=",cache.size()," lods=",levels," errors=0")
	quit()
