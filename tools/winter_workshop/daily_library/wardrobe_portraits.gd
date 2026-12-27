extends SceneTree
## 为 Blender 资产浏览器拍摄实际穿戴。只链接游戏里已经穿好的批次。
## 仅由 build_shelf.ps1 在新建的不可见桌面中运行。
const LIBRARY := "res://art/creatures/winter_looks.res"
const LENS := Vector3(0.255, 0.145, 1.0)
const EDGE := 384


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() \
			or OS.get_environment("WINTER_SHELF_PORTRAITS") != args[0] \
			or AudioServer.get_driver_name() != "Dummy" or DisplayServer.get_name() == "headless":
		quit(2)
		return
	_draw.call_deferred(args[0])


func _draw(folder: String) -> void:
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		printerr("需要新的缩略图目录")
		quit(2)
		return
	var game = load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.visible = false
	var actors: Array = game.folk.values() + game.strollers + game.keepers.slice(12)
	for zone in range(6, 29):
		if zone != 19:
			actors.append(game.art.stores.get_node("Room%d/Clerk" % zone))

	var paper := SubViewport.new()
	paper.size = Vector2i(EDGE, EDGE)
	paper.own_world_3d = true
	paper.transparent_bg = true
	paper.msaa_3d = Viewport.MSAA_4X
	paper.disable_3d = false
	paper.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(paper)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.03
	camera.far = 20.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.TRANSPARENT
	paper.add_child(camera)
	camera.current = true
	# 与衣帽和脸谱共用同一份图集，冻结室外光线和表情，不改动原材质。
	var fabric: ShaderMaterial = game.surface.duplicate()
	fabric.set_shader_parameter("sun_ray", Vector4.ZERO)
	fabric.set_shader_parameter("night", 0.0)
	fabric.set_shader_parameter("seconds", 1.15)
	fabric.set_shader_parameter("shop_room", false)
	fabric.set_shader_parameter("visitor_zone", 0)

	var looks: Dictionary = load(LIBRARY).get_meta("looks")
	var taken := {}
	var failure := ""
	for actor: Node3D in actors:
		var uid: int = actor.get_meta(&"winter_look", -1)
		if not looks.has(uid) or taken.has(uid):
			failure = "街坊编号缺失或重复 %d" % uid
			break
		var portrait := Node3D.new()
		paper.add_child(portrait)
		var batches: Array = actor.find_children("Batch*", "MultiMeshInstance3D", true, false)
		for part: Array in looks[uid].parts:
			var garment := actor.get_node(part[0]).get_node(NodePath(part[1])) as MultiMeshInstance3D
			if not garment or garment.multimesh != part[2]:
				failure = "穿戴与原件不匹配 %d" % uid
				break
			if garment not in batches:
				batches.append(garment)
		if not failure.is_empty():
			portrait.free()
			break
		var path := folder.path_join("Look%02d.png" % uid)
		if not _frame(camera, actor, batches, portrait, fabric):
			failure = "没有能取景的部件 %d" % uid
			portrait.free()
			break
		paper.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var photo := paper.get_texture().get_image()
		portrait.free()
		if not photo or photo.save_png(path) != OK:
			failure = "无法保存缩略图 " + path
			break
		taken[uid] = true
	if failure.is_empty() and taken.size() != looks.size():
		failure = "缩略图与街坊名册数量不同"
	paper.free()
	game.free()
	if not failure.is_empty():
		printerr(failure)
		quit(1)
		return
	print("WARDROBE_PORTRAITS ", taken.size())
	quit(0)


func _frame(camera: Camera3D, actor: Node3D, batches: Array, portrait: Node3D,
		fabric: ShaderMaterial) -> bool:
	var aim := Basis.looking_at(-LENS.normalized(), Vector3.UP)
	var bounds := AABB()
	var started := false
	for batch: MultiMeshInstance3D in batches:
		var mm := batch.multimesh
		if not batch.visible or not mm or not mm.mesh or mm.instance_count <= 0:
			continue
		var linked := MultiMeshInstance3D.new()
		linked.multimesh = mm
		linked.material_override = fabric
		linked.transform = actor.global_transform.affine_inverse() * batch.global_transform
		portrait.add_child(linked)
		var box := mm.mesh.get_aabb()
		# town 着色器把 x 轴上的圆角编码解读为单位盒。取景时只换边界。
		if box.size.x > 3.0:
			box = AABB(-Vector3.ONE * 0.5, Vector3.ONE)
		var into_frame := Transform3D(aim.transposed(), Vector3.ZERO) * linked.transform
		var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		for i in count:
			var part := into_frame * mm.get_instance_transform(i) * box
			bounds = bounds.merge(part) if started else part
			started = true
	if not started:
		return false
	camera.size = maxf(bounds.size.x, bounds.size.y) * 1.06
	camera.transform = Transform3D(aim, aim * (bounds.get_center() + Vector3(0, 0, 4)))
	return true
