extends SceneTree
## 外置检查，分别在暂存工程和导出的 Windows 内嵌包上执行，不写存档。

const INDEX := "res://art/manifest.json"
const JSON_FILES := [INDEX, "res://art/outfits/catalog.json",
	"res://art/materials/palette.json", "res://art/props/plush/index.json"]

func _initialize() -> void:
	run.call_deferred()

func texture_paths(folder:String, out:Array[String]) -> void:
	for leaf in ResourceLoader.list_directory(folder):
		var path:=folder.path_join(leaf)
		if leaf.ends_with("/"):
			texture_paths(path,out)
		elif leaf.ends_with(".png"):
			out.append(path)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or args.size() != 2:
		quit(2)
		return
	var stage := args[0] == "--stage"
	if not stage and args[0] != "--embedded":
		quit(2)
		return
	if ProjectSettings.get_setting("application/config/version") != args[1]:
		return fail("版本不符")
	var sums:=PackedStringArray()
	for path in JSON_FILES:
		if not FileAccess.file_exists(path) or JSON.parse_string(FileAccess.get_file_as_string(path)) == null:
			return fail(path)
		sums.append(path+" "+FileAccess.get_sha256(path))
	# GLB 内嵌图片会被编辑器拆成外部纹理。仅校验场景不能发现丢脸、衣服退回纯色。
	var textures:Array[String]=[]
	texture_paths("res://art/",textures)
	textures.sort()
	for path in textures:
		var map:=ConfigFile.new()
		if map.load(path+".import")!=OK:return fail("缺少贴图映射 "+path)
		var compressed:=str(map.get_value("remap","path",""))
		if not compressed.begins_with("res://.godot/imported/") or not compressed.ends_with(".ctex"):
			return fail("错误贴图映射 "+path)
		var digest:=FileAccess.get_sha256(compressed)
		if digest.is_empty():return fail("贴图不可读 "+path)
		sums.append(path+" "+digest)
	var palette=load("res://art/shared_materials.gd")
	var ids_in_palette:PackedStringArray=palette.material_ids()
	if ids_in_palette.size()!=7:return fail("共享材质数量不符")
	for id in ids_in_palette:
		var mat:StandardMaterial3D=palette.for_slot(id,Color.WHITE)
		if not mat:return fail("共享材质缺贴图 "+id)
		for tex:Texture2D in [mat.albedo_texture,mat.normal_texture,mat.roughness_texture]:
			if tex.get_size()!=Vector2(512,512):return fail("共享材质尺寸不符 "+id)
	print("PACK_TEXTURES png=",textures.size()," materials=7")
	var items: Array = JSON.parse_string(FileAccess.get_file_as_string(INDEX))["items"]
	var ids := {}
	var paths := {}
	for entry in items:
		var id := str(entry.id)
		var source := str(entry.glb_path)
		var path := "res://" + source.trim_prefix("game/")
		if id.is_empty() or ids.has(id) or paths.has(path) or not source.begins_with("game/art/") \
				or path.simplify_path() != path or not path.ends_with(".glb"):
			return fail("重复或非法条目 " + source)
		ids[id] = true
		paths[path] = true
		if stage and FileAccess.get_sha256(path) != entry.sha256:
			return fail("哈希不符 " + path)
		var mapping:=ConfigFile.new()
		if mapping.load(path+".import")!=OK:return fail("导入映射缺失 "+path)
		var scene_path:=str(mapping.get_value("remap","path",""))
		if not scene_path.begins_with("res://.godot/imported/") or not scene_path.ends_with(".scn"):
			return fail("无效的场景映射 "+path)
		var digest:=FileAccess.get_sha256(scene_path)
		if digest.is_empty():return fail("导入结果不可读 "+path)
		sums.append(path+" "+digest)
		var scene := ResourceLoader.load(path) as PackedScene
		if scene == null:
			return fail("无法载入 " + path)
		var model := scene.instantiate()
		if not model is Node3D or model.find_children("*", "MeshInstance3D", true, false).is_empty():
			if model != null: model.free()
			return fail("空模型 " + path)
		model.free()
	if paths.size() != 226:
		return fail("模型清单数量不符 %d" % paths.size())
	# 逐个走角色的正式加载函数，避免编辑器能读原文件、导出包却静默退回旧后端。
	var adapter=load("res://nobi_study/rig_adapter.gd")
	for hero in adapter.HEROES:
		var rig=adapter.spawn_default_glb(hero)
		var valid:bool=rig!=null and rig.backend()==adapter.Backend.SKELETON_GLB and rig.hero_id()==hero
		if rig!=null:rig.free()
		if not valid:return fail("骨架加载回退 "+hero)
	var library_path:="res://art/creatures/winter_looks.res"
	var library:=ResourceLoader.load(library_path)
	if not library or library.get_meta("format",0)!=2 or library.get_meta("looks",{}).size()!=62:
		return fail("街坊衣帽库缺失")
	sums.append(library_path+" "+FileAccess.get_sha256(library_path))
	var looks:Dictionary=library.get_meta("looks")
	for uid in looks:
		var look:Dictionary=looks[uid]
		if look.get("pattern",{}).get("uid",-1)!=uid or look.get("parts",[]).is_empty() or look.get("count")!=look.parts.size():
			return fail("街坊身份或批次缺失 "+str(uid))
		for part in look.parts:
			if not part is Array or part.size()!=3 or not part[2] is MultiMesh or not part[2].mesh \
					or part[2].instance_count<=0 or part[2].get_buffer().size()!=part[2].instance_count*16:
				return fail("街坊衣帽批次为空")
	var yard:=ResourceLoader.load("res://art/props/yard/woodpile.tscn") as PackedScene
	if not yard:
		return fail("后院道具场景缺失")
	var props:=yard.instantiate()
	for key in ["YardWoodrackGLB","YardShovelGLB"]:
		var prop:=props.get_node_or_null(key)
		if not prop or prop.find_children("*","MeshInstance3D",true,false).is_empty():
			props.free()
			return fail("缺少后院道具 "+key)
	props.free()
	# 运行发布副本，验证实际挂载。模拟启动保持在打包器的独立 APPDATA。
	var game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var actors:Array=game.folk.values()+game.strollers+game.keepers.slice(12)
	for zone in range(6,29):
		if zone!=19:actors.append(game.art.stores.get_node("Room%d/Clerk"%zone))
	for zone in range(6,18):actors.append(game.art.shift.on_street[zone])
	var bound:={}
	for actor in actors:
		var uid:int=actor.get_meta(&"winter_look",-1)
		if not looks.has(uid) or actor.has_meta(&"winter_glb"):
			game.free()
			return fail("街坊未加载预制外观 "+str(uid))
		bound[uid]=true
		for part in looks[uid].parts:
			var parent:Node=actor.get_node_or_null(part[0])
			var batch:MultiMeshInstance3D=parent.get_node_or_null(NodePath(part[1])) if parent else null
			if not batch or not batch.visible or batch.multimesh!=part[2]:
				game.free()
				return fail("街坊挂点或衣帽不符 "+str(uid))
	game.free()
	if actors.size()!=74 or bound.size()!=62:return fail("街坊实挂数量不符")
	print("PACK_CONTENT sha256=","\n".join(sums).sha256_text()," rigs=5 identities=62 actors=74")
	print("PACK_ART mode=%s glb=%d json=%d errors=0" % [args[0].trim_prefix("--"), paths.size(), JSON_FILES.size()])
	quit(0)

func fail(reason: String) -> void:
	printerr("PACK_ART FAIL ", reason)
	quit(1)
