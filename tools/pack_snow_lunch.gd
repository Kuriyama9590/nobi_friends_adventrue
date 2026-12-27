extends SceneTree
## 从 Blender 导出的四盘现成午餐装配剧情场景。只写工作副本，不覆盖游戏中的成品。
## 在仓库根目录运行 python -X utf8 tools/winter_workshop/build_daily.py terrace_lunch。
const LABELS := {
	"noodles": "大碗汤面", "fried_rice": "虾仁蛋炒饭", "noodle_cup": "小碗面", "hotpot": "陶锅浓汤"
}

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or not args[0].is_absolute_path() or not args[1].is_absolute_path() \
			or not args[2].is_absolute_path() or args[2].get_extension() != "scn" or FileAccess.file_exists(args[2]):
		printerr("需要原件加载器、现成午餐库和新场景的完整路径")
		quit(2)
		return
	var table := Node3D.new()
	table.name = "Lunch"
	var message := _assemble(table, args[0], args[1], args[2])
	table.free()
	if not message.is_empty():
		printerr(message)
		quit(1)
		return
	print("LUNCH_PLATES ", LABELS.size())
	quit(0)


func _assemble(table: Node3D, loader_path: String, source: String, output: String) -> String:
	var library = load(loader_path)
	var assets: Resource = load(source)
	if not assets or library.names(assets).size() != LABELS.size():
		return "午餐原件缺失"
	var palette := {}
	for role: String in ["lunch_glaze", "lunch_dish"]:
		var paint := StandardMaterial3D.new()
		paint.resource_scene_unique_id = "LunchGlaze" if role == "lunch_glaze" else "LunchDish"
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.vertex_color_use_as_albedo = true
		paint.cull_mode = BaseMaterial3D.CULL_BACK
		palette[role] = paint
	for id: String in LABELS:
		var dish: Node3D = library.make(assets, LABELS[id], palette)
		if not dish:
			return "不能装配 " + id
		table.add_child(dish)
		if String(dish.name) != id or not dish.transform.is_equal_approx(Transform3D.IDENTITY):
			return "请保留碗底原点和原来的名字 " + id
		var parts := dish.find_children("*", "MeshInstance3D", true, false)
		if parts.is_empty():
			return "午餐缺件 " + id
		for part: MeshInstance3D in parts:
			if part.material_override != palette["lunch_glaze" if id == "hotpot" else "lunch_dish"]:
				return "材质不符 " + id
			for index in part.mesh.get_surface_count():
				if (part.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_COLOR) == 0:
					return "请保留原着色层 " + id
		if id == "noodle_cup":
			var filling := dish.get_node_or_null("Content")
			if filling == null or filling.find_children("*", "MeshInstance3D", true, false).is_empty():
				return "小碗面缺少满碗开关"
			if filling.find_children("*", "MeshInstance3D", true, false).size() == parts.size():
				return "空碗不能随碗里的汤面一起收起"
	for node: Node in table.find_children("*", "", true, false):
		node.owner = table
	var scene := PackedScene.new()
	scene.resource_scene_unique_id = "TerraceLunch"
	if scene.pack(table) != OK:
		return "装配午餐场景失败"
	if ResourceSaver.save(scene, output, ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES) != OK:
		return "保存午餐场景失败"
	return ""
