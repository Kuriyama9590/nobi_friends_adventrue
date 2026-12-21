extends SceneTree
## 完整跟拍，使用实际「出发」、F、Esc 和模拟时钟。无渲染时只检查路线。
const OUT:="res://builds/verify/north-window/trip-"
var app
var sim
var errors:=0
var frames:=0
var snapshots:={}
var grid:=Image.create(1280,1000,false,Image.FORMAT_RGBA8)
func _initialize()->void:run.call_deferred()

func check(ok:bool,what:String)->void:
	if not ok:
		printerr("FAIL ",what)
		errors+=1

func snap(label:String)->void:
	if snapshots.has(label):return
	print(label,"   ",sim.at(0),"  t=",sim.time,"  step=",frames)
	var index:=snapshots.size()
	snapshots[label]=true
	if DisplayServer.get_name()=="headless":return
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image.save_png(OUT+label+".png")==OK,label)
	image.resize(320,200,Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGBA8)
	grid.blit_rect(image,Rect2i(0,0,320,200),Vector2i(index%4*320,floori(index/4.)*200))

func travel(spot:String,z:int)->void:
	if spot!="":
		app.ui.travel(spot)
	for i in 1300:
		app._process(.06)
		frames+=1
		var a:Dictionary=sim.actor()
		if spot=="双鼓舞台":
			if a.zone==0:
				for x in [13.,0.,-22.,-34.,-43.,-49.]:
					if absf(a.p.y-x)<.42 and absf(a.p.x+49)<3.:await snap("路上"+str(roundi(x)))
			elif a.zone==4:
				if a.stair<0. and a.p.x< -47.:await snap("入场")
				if a.stair>.1 and a.stair<.5:await snap("起步")
				if a.stair>1.17 and a.stair<1.6:await snap("折返")
				if a.stair>2.2:await snap("转上层")
			elif a.zone==5:await snap("到楼上")
		if sim.people.all(func(p):return p.tasks.is_empty()):break
	check(sim.people.all(func(p):return p.zone==z and p.tasks.is_empty() and p.stair<0),"全员 "+spot+" "+str(z))
	if spot not in ["","上楼","下楼"]:check(app.near_name==spot,"到位 "+spot+" 实际 "+app.near_name)

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	sim=app.sim
	sim.pace=2.
	await travel("" if "--arcade" in OS.get_cmdline_user_args() else "双鼓舞台",5)
	await snap("鼓前")
	app.interact()
	check(app.arcade.active,"舞台响应")
	if app.arcade.active:
		await snap("选人")
		app.arcade.leave()
	await travel("二楼电梯",5)
	await snap("二楼电梯")
	app.interact()
	await travel("",4)
	await snap("出电梯")
	await travel("上楼",5)
	await snap("楼梯口")
	app.interact()
	await travel("",4)
	await travel("电玩城",4)
	await snap("南门内")
	app.interact()
	await travel("",0)
	await snap("回广场")
	await travel("家门口",0)
	await snap("家门口")
	if DisplayServer.get_name()!="headless":check(grid.save_png(OUT+"sheet.png")==OK,"总图")
	print("Arcade trip ",frames," steps, ",errors," failures")
	app.queue_free()
	await process_frame
	await create_timer(.22).timeout
	quit(1 if errors else 0)
