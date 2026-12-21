extends SceneTree
## 隔离桌面、固定步长，使用游戏实际的跟随机位和分层。
const OUT="res://builds/verify/north-window/tour09/"
const FPS=24
var app
var frame:=0

func _initialize()->void:run.call_deferred()

func place(zone:int,x:float,z:float,angle:float)->void:
	app.reset_camera()
	app.yaw=angle
	app.sim.cancel()
	app.sim.minutes=20.*60.
	for i in 5:
		var a:Dictionary=app.sim.people[i]
		a.zone=zone
		a.p=app.sim.position_for(zone,Vector2(x,z),i)
		a.face=angle
		a.busy=""
	app.sim.actor().p=Vector2(x,z)
	app._update_view()
	app.yaw=angle
	app._update_view()

func shot(tag:String,length:int,from:float,to:float):
	var last:Vector3=app.camera.position
	var largest:=0.
	var timing:=0
	for i in length:
		var f:=float(i)/(length-1.)
		app.yaw=lerpf(from,to,smoothstep(0.,1.,f))
		var start:=Time.get_ticks_usec()
		app._process(1./FPS)
		timing+=Time.get_ticks_usec()-start
		var move:float=app.camera.position.distance_to(last)
		largest=maxf(move,largest)
		if move>.75:print("camera step ",tag," ",i," ",move," ",last," -> ",app.camera.position)
		last=app.camera.position
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if img.save_jpg(OUT+"%04d.jpg"%frame,.968)!=OK:quit(1);return
		if i==length>>1:img.save_png(OUT+tag+".png")
		frame+=1
	print(tag," max step ",largest," mean script us ",timing/length)
	if largest>.65:
		push_error("跟随镜头跳变 "+tag)

func run()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	app.ui.toggle_menu()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT+"菜单.png")
	app.ui.toggle_menu()
	place(0,-54.,-48.8,1.35)
	for i in 5:app.sim.people[i].face=PI
	await shot("楼前",144,1.35,4.8)
	place(1,5.6,5.2,-.32)
	await shot("客厅",72,-.32,.24)
	place(2,6.,5.,-.26)
	await shot("卧室",72,-.26,.24)
	place(5,-48.,-53.4,PI-.27)
	await shot("观景窗",72,PI-.27,PI+.16)
	place(0,-49.,11.,-.26)
	await shot("市集",72,-.26,.26)
	place(0,6.,40.,PI-.21)
	await shot("公园",72,PI-.21,PI+.21)
	# 补测全图光照。室外使用巡览入口，避免让室内承担街景渲染。
	app.queue_free()
	await process_frame
	app=load("res://snow_street/street.tscn").instantiate()
	app.camera_file=OUT+"unused.cfg"
	root.add_child(app)
	app.set_process(false)
	app.hud.hide()
	app.set_night(true)
	for args in [
		["夜路",Vector3(9.6,1.54,22.79),Vector3(13.05,1.54,22.98),Vector3(36.,1.63,25.3),60.],
		["温泉",Vector3(14.92,2.31,-1.82),Vector3(16.79,2.13,-.95),Vector3(17.51,.46,-5.05),55.],
		["雪灯桥",Vector3(76.14,3.51,14.3),Vector3(79.17,3.51,13.6),Vector3(84.,-.52,26.7),58.],
		["电玩城",Vector3(-52.2,3.85,-38.52),Vector3(-49.3,3.37,-38.78),Vector3(-49.,4.2,-51.),80.]
	]:
		app.camera.fov=args[4]
		for i in 72:
			var t:=float(i)/71.
			app.tick(1./FPS)
			app.camera.position=args[1].lerp(args[2],t)
			app.camera.look_at(args[3])
			app.snowfall(app.camera.position)
			await RenderingServer.frame_post_draw
			var img:=root.get_texture().get_image()
			if img.save_jpg(OUT+"%04d.jpg"%frame,.968)!=OK:quit(1);return
			if i==36:img.save_png(OUT+args[0]+".png")
			frame+=1
	print("Follow views saved ",frame)
	quit()
