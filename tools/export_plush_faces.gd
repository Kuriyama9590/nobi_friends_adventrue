extends SceneTree
## 用现有样角导出无字的表情参考。单张图可直接用于分镜，横排图用于对照。
const Rabbit = preload("res://nobi_study/nobi.gd")
const Carrot = preload("res://nobi_study/yesbi.gd")
const Studio = preload("res://nobi_study/friends.gd")
const Gestures = preload("res://nobi_study/gestures.gd")
const OUT = "res://builds/诺比表情参考/"
const FACES = ["huffy","grin","taunt"]
const SIZE = 768

func _initialize():
	export_faces.call_deferred()

func export_faces():
	root.content_scale_size = Vector2i(SIZE,SIZE)
	root.size = root.content_scale_size
	root.msaa_3d = Viewport.MSAA_4X
	var camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 235
	camera.position = Vector3(0,95,500)
	camera.far = 1200
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("f1efe8")
	root.add_child(camera)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var board = Image.create(SIZE*3,SIZE*5,false,Image.FORMAT_RGB8)
	for i in Studio.HEROES.size():
		var actor = Carrot.new() if i==4 else Rabbit.new()
		actor.hero = Studio.HEROES[i]
		root.add_child(actor)
		camera.position.y = 102 if i==4 else 95
		for yaw in [0,-30,30]:
			actor.rotation_degrees.y = yaw
			var row = Image.create(SIZE*3,SIZE,false,Image.FORMAT_RGB8)
			for j in FACES.size():
				var face = FACES[j]
				actor.animate({},face,0,false)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var im = root.get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				var label = Gestures.WORDS[Gestures.FACES.find(face)]
				if yaw==0:
					save(im,actor.hero+"-"+label)
				row.blit_rect(im,Rect2i(0,0,SIZE,SIZE),Vector2i(j*SIZE,0))
			if yaw==0:
				board.blit_rect(row,Rect2i(0,0,SIZE*3,SIZE),Vector2i(0,i*SIZE))
			if i==0:
				row.resize(1440,480,Image.INTERPOLATE_LANCZOS)
				save(row,"诺比三种表情-%d"%yaw)
		actor.queue_free()
		await process_frame
	board.resize(1080,1800,Image.INTERPOLATE_LANCZOS)
	save(board,"五只对照")
	print("表情参考已导出")
	quit()

func save(im:Image,title:String):
	if im.save_png(OUT+title+".png")!=OK:
		push_error(title)
		quit(1)
