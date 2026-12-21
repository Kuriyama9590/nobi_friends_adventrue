extends SceneTree
## 仅在隔离桌面离线取景。运行时室内只需这张小图集。
const Views=preload("res://snow_street/window_views.gd")
func _initialize():bake.call_deferred()

func bake():
	var app=preload("res://snow_street/stage.gd").new()
	app.add_child(preload("res://snow_street/district.scn").instantiate())
	root.add_child(app)
	var cam:=Camera3D.new()
	cam.fov=Views.FOV
	cam.far=320.
	app.add_child(cam)
	app.snow.hide()
	for child in app.district.get_children():
		if child.name.begins_with("Friend") or child.name.begins_with("Car"):child.hide()
	var atlas:=Image.create(3840,1920,false,Image.FORMAT_RGB8)
	for i in 20:
		var pose:Array=Views.VIEWS[i%10]
		app.set_night(i>=10)
		cam.position=pose[0]
		cam.look_at(cam.position+pose[1])
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame:=root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGB8)
		frame.resize(768,480,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(frame,Rect2i(0,0,768,480),Vector2i(768*(i%5),480*floori(i/5.)))
	atlas.save_jpg("res://builds/verify/north-window/window-views.jpg",.9)
	var tex:=PortableCompressedTexture2D.new()
	tex.keep_compressed_buffer=true
	tex.create_from_image(atlas,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,.92)
	var status:=ResourceSaver.save(tex,Views.ATLAS)
	print("Window views saved ",status)
	quit(status)
