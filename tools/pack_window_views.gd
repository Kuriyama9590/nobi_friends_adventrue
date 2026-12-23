extends SceneTree
## 仅在隔离桌面离线取景。运行时室内只需这张小图集。
const Views=preload("res://snow_street/window_views.gd")
func _initialize():
	if DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy" or not "--isolated" in OS.get_cmdline_user_args():
		quit(2)
		return
	bake.call_deferred()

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
	if "--tailor" in OS.get_cmdline_user_args():
		# 门口朝东。室内正面为 +Z，外景在街上转过了九十度。
		var pair:=Image.create(1024,1280,false,Image.FORMAT_RGB8)
		cam.position=Vector3(-61.68,1.54,42.92)
		cam.look_at(cam.position+Vector3.RIGHT)
		for j in 2:
			app.set_night(j==1)
			for step in 3:await RenderingServer.frame_post_draw
			var shot:=root.get_texture().get_image()
			if not is_equal_approx(float(shot.get_width())/shot.get_height(),1.6):
				quit(3)
				return
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(1024,640,Image.INTERPOLATE_LANCZOS)
			pair.blit_rect(shot,Rect2i(0,0,1024,640),Vector2i(0,j*640))
		var glass:=PortableCompressedTexture2D.new()
		glass.keep_compressed_buffer=true
		glass.create_from_image(pair,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,.94)
		var rc:=ResourceSaver.save(glass,"res://snow_street/tailor_view.res")
		print("Tailor window pair ",rc)
		quit(rc)
		return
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
