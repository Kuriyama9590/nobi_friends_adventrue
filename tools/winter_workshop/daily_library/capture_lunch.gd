extends SceneTree
## 只读现成的露台午餐，把四盘成品连同原来的动作节点和顶点色交给 Blender。
const LABELS := {
	"noodles": "大碗汤面", "noodle_cup": "小碗面", "fried_rice": "虾仁蛋炒饭", "hotpot": "陶锅浓汤"
}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or args.size() != 3:
		quit(2)
		return
	var lunch: Node3D = load(args[0]).instantiate()
	var models := {}
	var colors := {}
	for id: String in LABELS:
		var dish := lunch.get_node(NodePath(id)) as Node3D
		if not dish or (id == "noodle_cup" and not dish.has_node("Content")):
			printerr("没有找到原件 " + id)
			lunch.free()
			quit(1)
			return
		for piece: MeshInstance3D in dish.find_children("*", "MeshInstance3D", true, false):
			var shade := piece.material_override as StandardMaterial3D
			if not shade or shade.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
					or not shade.vertex_color_use_as_albedo or shade.cull_mode != BaseMaterial3D.CULL_BACK:
				printerr("午餐使用了不同的材质 " + str(piece.name))
				lunch.free()
				quit(1)
				return
			colors[shade] = "lunch_glaze" if id == "hotpot" else "lunch_dish"
		models[LABELS[id]] = dish
	var reason: String = load(args[1]).write(models, args[2], colors)
	lunch.free()
	if not reason.is_empty():
		printerr(reason)
		quit(1)
		return
	print("TERRACE_SOURCE ", models.size())
	quit(0)
