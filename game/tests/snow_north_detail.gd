extends SceneTree
## 近景互动与逐面复看。直接摆机位只作为画面证据，实走另测。
const OUT:="res://builds/verify/north-window/north-"
const Focus=preload("res://snow_street/north_focus.gd")
var app
var failed:=false

func _initialize()->void:run.call_deferred()

func check(ok:bool,note:String)->void:
	if not ok:
		failed=true
		push_error(note)

func capture(sheet:Image,i:int,label:String)->void:
	for frame in 2:await process_frame
	await RenderingServer.frame_post_draw
	var pic:Image=root.get_texture().get_image()
	check(pic.save_png(OUT+label+".png")==OK,label)
	pic.resize(320,200,Image.INTERPOLATE_LANCZOS)
	pic.convert(Image.FORMAT_RGB8)
	sheet.blit_rect(pic,Rect2i(0,0,320,200),Vector2i(i%4*320,floori(i/4.)*200))

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	app.sim.minutes=1188.
	app.clock=6.06
	app.tick(0.)
	var sheet:=Image.create(1280,1200,false,Image.FORMAT_RGB8)
	var i:=0
	for label in Focus.STALLS+Focus.SHOPS+Focus.SPOTS:
		var p:Vector2
		if i<11:p=Vector2(app.CART_X[i],-49.4 if i in [4,5,6] else -45.)
		else:
			var spot:Array=Focus.Plan.PLACES[label]
			p=Vector2(spot[1],spot[2])
		var a:Dictionary=app.sim.actor()
		app.sim.clear(app.sim.selected)
		a.zone=0
		a.p=p
		a.face=0.
		app._update_view()
		check(app.sim.nav.allows(0,p) and app.near_name==label,"到达 "+label)
		var original:Transform3D=app.camera.transform
		app.interact()
		check(app.north.active==label,"互动 "+label)
		await capture(sheet,i,"focus-"+str(i))
		app.interact()
		check(app.north.active=="" and a.p==p and app.camera.position.distance_to(original.origin)<.06,"返回 "+label)
		print("North F ",label," ",p," returned ",app.north.active=="")
		i+=1
	check(sheet.save_png(OUT+"focus.png")==OK,"focus")
	var a:Dictionary=app.sim.actor()
	a.p=Vector2(-58.7,-37)
	app.sim.order(0,Vector2(-39.4,-40.5),"路标",false)
	a.tasks[0].goal=Vector2(-39.4,-37)
	check(app.sim.save_at("user://old_plaza.cfg") and app.sim.read_at("user://old_plaza.cfg"),"载入旧落点")
	check(app.sim.actor().p==Vector2(-58.7,-39.38) and app.sim.actor().tasks[0].goal==Vector2(-39.4,-39.38),"双景迁移")
	app.queue_free()
	await process_frame
	app=load("res://snow_street/street.tscn").instantiate()
	app.camera_file=OUT+"unused.cfg"
	root.add_child(app)
	app.choose("北巷")
	app.paused=true
	app.set_process(false)
	app.hud.hide()
	app.set_night(false)
	# 隐藏其他层。正背和四角使用同一组角度。
	for child in app.district.get_children():
		if child.name!="Ground":child.hide()
	app.outdoors.hide()
	var index:=0
	for shop in [[-25,-50,7.1],[-1,-50.5,10.1],[21.5,-49.5,4.2],[47,-50,7.1],[-24.75,-19,7.1],[45,-17.5,4.2]]:
		if index%18==0:sheet=Image.create(1280,1000,false,Image.FORMAT_RGB8)
		for id in 6:app.district.get_node("StoreNorth%d"%id).visible=id==floori(index/9.)
		for dir in 9:
			var aim:=Vector3(shop[0],shop[2]*.5,shop[1])
			var delta:=Vector3(.03,19.,0.) if dir==8 else Vector3(sin(dir*PI/4.)*13.5,5.,cos(dir*PI/4.)*13.5)
			app.camera.position=aim+delta
			app.camera.look_at(aim)
			app.camera.fov=55.
			await capture(sheet,index%18,"facet-"+str(index))
			index+=1
		if index%18==0:check(sheet.save_png(OUT+"sheet-"+str(index)+".png")==OK,"facet")
	if not failed:print("North detail saved ",i," / ",index)
	quit(int(failed))
