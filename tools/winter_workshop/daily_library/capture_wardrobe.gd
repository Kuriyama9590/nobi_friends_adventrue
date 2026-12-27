extends SceneTree
## 将衣帽库里已经穿戴的零件按原关节转存，后续只改 Blender 原件。
const LIBRARY := "res://art/creatures/winter_looks.res"


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_write.call_deferred()


func _write() -> void:
	var argv := OS.get_cmdline_user_args()
	if argv.size() != 2 or not argv[1].is_absolute_path() or DirAccess.dir_exists_absolute(argv[1]):
		printerr("需要 capture.gd 绝对路径和一个新的快照目录")
		quit(2)
		return
	var source: Resource = load(LIBRARY)
	var looks: Dictionary = source.get_meta("looks")
	var game = load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var actors: Array = game.folk.values() + game.strollers + game.keepers.slice(12)
	for zone in range(6, 29):
		if zone != 19:
			actors.append(game.art.stores.get_node("Room%d/Clerk" % zone))
	var models := {}
	var keys := {}
	var failure := ""
	for actor: Node3D in actors:
		var uid: int = actor.get_meta(&"winter_look", -1)
		var key := "Look%02d" % uid
		if not looks.has(uid) or models.has(key):
			failure = "缺少或重复身份 " + key
			break
		var stand := Node3D.new()
		stand.name = key
		models[key] = stand
		var joints := {}
		var entries := []
		for part: Array in looks[uid].parts:
			var joint := actor.get_node(part[0]) as Node3D
			var current := joint.get_node(NodePath(part[1])) as MultiMeshInstance3D
			var mm: MultiMesh = part[2]
			if not current or current.multimesh != mm or not mm.use_custom_data or mm.use_colors \
					or mm.mesh.get_surface_count() != 1 or current.material_override != game.surface:
				failure = "衣帽中有不兼容的批次 " + key + " " + str(part[1])
				break
			var path := str(part[0])
			if not joints.has(path):
				var pivot := Node3D.new()
				pivot.name = "Anchor%02d" % joints.size()
				stand.add_child(pivot)
				pivot.transform = _relative(actor, joint)
				joints[path] = pivot
			var model := MultiMeshInstance3D.new()
			model.name = "Piece%03d" % entries.size()
			model.multimesh = mm
			model.material_override = current.material_override
			joints[path].add_child(model)
			entries.append([path, String(part[1]), mm.instance_count,
					String(joints[path].name), String(model.name)])
		if not failure.is_empty():
			break
		# 衬底是画面里实际穿衣的身体批次，仅在 Blender 里辅助对位。
		var guide := Node3D.new()
		guide.name = "Reference"
		stand.add_child(guide)
		for part: MultiMeshInstance3D in actor.find_children("Batch*", "MultiMeshInstance3D", true, false):
			if not part.visible or not part.multimesh or part.multimesh.instance_count <= 0:
				continue
			var item := MultiMeshInstance3D.new()
			item.name = "Body%02d" % guide.get_child_count()
			item.multimesh = part.multimesh
			item.material_override = game.surface
			item.transform = _relative(actor, part)
			guide.add_child(item)
		keys[key] = {"uid": uid, "kind": looks[uid].pattern.kind, "parts": entries}
	if failure.is_empty() and keys.size() == looks.size():
		failure = load(argv[0]).write(models, argv[1], {game.surface: "town"})
		if failure.is_empty():
			var index := FileAccess.open(argv[1].path_join("wardrobe.json"), FileAccess.WRITE)
			if index:
				index.store_string(JSON.stringify(keys, "\t", true))
				index.close()
			else:
				failure = "不能写出衣帽名册"
	elif failure.is_empty():
		failure = "转存结果不完整"
	for node: Node in models.values():
		node.free()
	game.free()
	if not failure.is_empty():
		printerr(failure)
		quit(1)
		return
	print("WARDROBE_SOURCE ", keys.size())
	quit(0)


func _relative(ancestor: Node3D, joint: Node3D) -> Transform3D:
	var local := Transform3D.IDENTITY
	while joint != ancestor:
		local = joint.transform * local
		joint = joint.get_parent() as Node3D
	return local
