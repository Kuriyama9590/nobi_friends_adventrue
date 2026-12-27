extends SceneTree
## 0.5 历史对照用。当前衣帽只从 Blender 原件经 build_daily.py wardrobe 回导。
## Godot --headless --audio-driver Dummy --path game --script <本脚本绝对路径> -- --free-life --isolated

const Winter = preload("res://snow_street/winter_neighbors.gd")
const FOLDER := "res://builds/verify/winter_looks/"
var errors := 0

func _initialize() -> void:
	var flags := OS.get_cmdline_user_args()
	var root_path := ProjectSettings.globalize_path(FOLDER).replace("\\","/").to_lower()
	if AudioServer.get_driver_name() != "Dummy" or "--free-life" not in flags or "--isolated" not in flags \
			or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(root_path):
		quit(2)
		return
	run.call_deferred()

func check(condition:bool, detail:String) -> void:
	if not condition:
		errors += 1
		printerr("FAIL ",detail)

func run() -> void:
	var game := (load("res://snow_street/life.tscn") as PackedScene).instantiate()
	game.neighbor_wardrobe = preload("res://snow_street/wardrobe_reference.gd").new()
	root.add_child(game)
	game.set_process(false)
	var looks := {}
	var total := 0
	# 只从原型烘焙。橱窗、串门或打烊途中复制的实例共用同一份外观。
	var actors:Array = game.folk.values() + game.strollers + game.keepers.slice(12)
	for zone in range(6,29):
		if zone!=19:actors.append(game.art.stores.get_node("Room%d/Clerk" % zone))
	for actor:Node3D in actors:
		if not actor.has_meta(&"winter_pattern"):
			check(false,"未采集 %s" % actor.get_path())
			continue
		var data:Dictionary = actor.get_meta(&"winter_pattern")
		var uid:int = data.uid
		var parts := []
		for node:MultiMeshInstance3D in actor.find_children("Joinery*","MultiMeshInstance3D",true,false):
			var mesh := node.multimesh
			check(mesh.instance_count>0 and mesh.buffer.size()==mesh.instance_count*16,"空批次 %s" % node.get_path())
			parts.append([actor.get_path_to(node.get_parent()), node.name, mesh])
		check(not parts.is_empty(),"缺少外观 %d" % uid)
		check(not looks.has(uid),"重复编号 %d" % uid)
		looks[uid]={"pattern":data,"parts":parts,"count":parts.size()}
		total += parts.size()
	check(actors.size()==62 and looks.size()==62,"人数 %d / 款数 %d" % [actors.size(),looks.size()])
	var output := FOLDER + "%d-%d/" % [Time.get_unix_time_from_system(),OS.get_process_id()]
	var file := output + "winter_looks.res"
	if errors==0:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
		var library := Resource.new()
		library.set_meta("format",Winter.LOOK_VERSION)
		library.set_meta("looks",looks)
		check(ResourceSaver.save(library,file,ResourceSaver.FLAG_COMPRESS)==OK,"写入候选资源")
	if errors==0:
		var saved := ResourceLoader.load(file,"",ResourceLoader.CACHE_MODE_IGNORE)
		var records:Dictionary = saved.get_meta("looks",{}) if saved else {}
		for uid in looks:
			var source:Dictionary = looks[uid]
			var candidate:Dictionary = records.get(uid,{})
			if candidate.get("pattern")!=source.pattern or candidate.get("count")!=source.parts.size() or candidate.get("parts",[]).size()!=source.parts.size():
				check(false,"回读失败 %d" % uid)
				continue
			for i in source.parts.size():
				var a:Array=source.parts[i]
				var b:Array=candidate.parts[i]
				check(a[0]==b[0] and a[1]==b[1] and a[2].buffer==b[2].buffer and b[2].mesh!=null,
					"关节、颜色或实例变换发生变化 %d/%d" % [uid,i])
	print("WINTER_LOOKS actors=%d looks=%d batches=%d errors=%d file=%s" % [actors.size(),looks.size(),total,errors,file])
	game.queue_free()
	await process_frame
	quit(1 if errors else 0)
