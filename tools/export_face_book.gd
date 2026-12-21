extends SceneTree
## 从五只立体样角离线导出单张图。编号是选图页与镜头记录的公共索引。
const Studio = preload("res://nobi_study/friends.gd")
const Gestures = preload("res://nobi_study/gestures.gd")
const Rabbit = preload("res://nobi_study/nobi.gd")
const Carrot = preload("res://nobi_study/yesbi.gd")
const OUT = "res://builds/五小只表情册/"
const SIZE = 640
func _initialize():
	run.call_deferred()

func run():
	root.content_scale_size = Vector2i(SIZE,SIZE)
	root.size = root.content_scale_size
	root.msaa_3d = Viewport.MSAA_4X
	var camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 252
	camera.position = Vector3(0,95,500)
	camera.far = 1200
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("f1efe8")
	root.add_child(camera)
	var source: String = get_script().resource_path.get_base_dir().path_join("face_book.json")
	var data = JSON.parse_string(FileAccess.get_file_as_string(source))
	if not data is Array or data.size()!=30:
		push_error("表情清单缺失或数量错误")
		quit(1)
		return
	for j in data.size():
		var row = data[j]
		var index = Gestures.FACES.find(row.id)
		if index<=0 or row.code!="%02d"%(j+1) or row.name!=Gestures.WORDS[index]:
			push_error("请核对表情编号与样角名称 "+str(row))
			quit(1)
			return
	var front_only := OS.get_cmdline_user_args().has("--front")
	for i in Studio.HEROES.size():
		var actor = Carrot.new() if i==4 else Rabbit.new()
		actor.hero = Studio.HEROES[i]
		root.add_child(actor)
		var folder = OUT+actor.hero+"/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
		camera.position.y = 102 if i==4 else 95
		for angle in ([0] if front_only else [0,-30,30]):
			actor.rotation_degrees.y = angle
			var view = "正面" if angle==0 else ("向左" if angle<0 else "向右")
			for row in data:
				actor.animate({},row.id,0,false)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var im = root.get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				if im.save_png(folder+"%s-%s-%s-%s.png"%[row.code,actor.hero,row.name,view])!=OK:
					quit(1)
					return
		actor.queue_free()
		await process_frame
	var manifest = FileAccess.open(OUT+"表情数据.js",FileAccess.WRITE)
	manifest.store_line("const faces = "+JSON.stringify(data))
	manifest.close()
	print("表情册导出完成 ",data.size()," × 5")
	quit()
