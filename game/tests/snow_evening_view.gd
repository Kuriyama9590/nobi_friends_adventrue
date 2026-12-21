extends SceneTree
## 隔离桌面复看同一机位的黄昏、夜间、近景与步行视高。
const OUT:="res://builds/verify/north-window/evening-"
func _initialize()->void:run.call_deferred()

func run()->void:
	var street=load("res://snow_street/street.tscn").instantiate()
	street.camera_file=OUT+"unused.cfg"
	root.add_child(street)
	street.paused=true
	street.hud.hide()
	var sheet=Image.create(1280,1600,false,Image.FORMAT_RGBA8)
	var cameras={
		"电玩城":street.CLOSE["街角小店"]["电玩城"],"街角":street.SHOTS["街角小店"],
		"门厅":[-49,2.23,-51,8.6,8,4,67],"树下":[-59.85,2.37,-49.8,7.7,20,6,58],
		"家门":street.SHOTS["家门口"],"小巷":street.SHOTS["北巷"],
		"斑马线":street.SHOTS["斑马线"],"夜路":street.CLOSE["家门口"]["看夜路"],
		"市场":street.SHOTS["商店街"],"摊前":street.CLOSE["商店街"]["走进拱廊"],
		"便利店":street.SHOTS["便利店"],"巷口":street.CLOSE["便利店"]["看后街"],
		"园路":street.CLOSE["小庭园"]["树荫步道"],"亭子":street.CLOSE["小庭园"]["听雪亭"],
		"暖饮":street.CLOSE["街角小店"]["歇脚处"],"花园":street.CLOSE["街角小店"]["静雪花园"]
	}
	for night in [false,true]:
		street.set_night(night)
		var index:=0
		for label in cameras:
			street.choose("街角小店")
			street.aim(cameras[label])
			for frame in 3:await process_frame
			await RenderingServer.frame_post_draw
			var image:Image=root.get_texture().get_image()
			var key:String=label+("夜" if night else "暮")
			if image.save_png(OUT+key+".png")!=OK:quit(1);return
			image.resize(320,200,Image.INTERPOLATE_LANCZOS)
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image,Rect2i(0,0,320,200),Vector2i(320*(index%2*2+int(night)),200*floori(index/2.)))
			index+=1
	if sheet.save_png(OUT+"sheet.png")!=OK:quit(1);return
	street.queue_free()
	await process_frame
	var app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.sim.minutes=1170.
	for i in 5:
		app.sim.clear(i)
		var actor:Dictionary=app.sim.people[i]
		actor.zone=0
		actor.p=Vector2(-60.55+i*1.521,-45.39+.228*sin(i*1.63))
		actor.face=0.
	app.ui.hide()
	app.snapping=true
	app._process(.016)
	app.camera.position=Vector3(-57.4,2.245,-39.11)
	app.camera.look_at(Vector3(-57.4,1.375,-45.39))
	app.camera.fov=54
	app.snowfall(app.camera.position)
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OUT+"琴键.png")!=OK:quit(1);return
	app.queue_free()
	await process_frame
	await create_timer(.22).timeout
	print("Evening views saved")
	quit()
