extends SceneTree
## 在隔离桌面以 --touch-preview 运行，覆盖触屏入口、两次定位、奖品、返回。
var app
var sim
var arcade
var errors:=0
var checks:=0

func _initialize():
	run.call_deferred()

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		print("FAIL ",label)

func tap(xy:Vector2):
	for down in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=xy
		event.pressed=down
		root.push_input(event,true)
		await process_frame
	for k in 3:await process_frame

func button(key:int):
	for rect in arcade.buttons:
		if arcade.buttons[rect]==key:
			await tap(arcade.get_global_transform_with_canvas()*rect.get_center())
			return
	check(false,"找不到按键 "+str(key))

func run():
	if not "--touch-preview" in OS.get_cmdline_user_args() or not "builds/verify" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	arcade=app.arcade
	app.ui.motion_off=true
	app.tick(0.)
	for i in 13:
		var label:="机台 "+str(i+1)
		var spot:Vector3=arcade.cabinet(i)+arcade.facing(i)*1.76
		var at:=Vector2(spot.x,spot.z)
		for j in 5:
			sim.clear(j)
			sim.people[j].zone=4
			sim.people[j].p=sim.position_for(4,at,j)
		app._update_view()
		app.ui.render()
		for frame in 4:await process_frame
		var btn:Button=app.ui.touch.first
		check(btn.is_visible_in_tree(),label+" 互动")
		await tap(btn.get_global_transform_with_canvas()*(btn.size*.5))
		check(arcade.active and arcade.machine_id==i and arcade.station=="抓娃娃",label+" 选中")
		if not arcade.active:break
		if i in [0,6,12]:
			root.get_texture().get_image().save_png("res://builds/verify/opening-control/cabinet-%d.png"%i)
		await button(KEY_SPACE)
		check(arcade.phase=="play",label+" 开始")
		arcade.t=0.
		await button(KEY_SPACE)
		check(arcade.axis==1,label+" 左右")
		arcade.t=0.
		await button(KEY_SPACE)
		check(arcade.axis==2,label+" 前后")
		arcade.update_game(.39)
		check(arcade.mechanism.Grab.position.y<-.19,label+" 下落")
		arcade.update_game(.42)
		check(arcade.mechanism.Prize.position.y>.22 and is_zero_approx(arcade.mechanism.Slide.position.y),label+" 抓起")
		arcade.update_game(.2)
		check(arcade.phase=="end" and arcade.reward==3,label+" 结算")
		for step in 4:await process_frame
		await button(KEY_ESCAPE)
		check(not arcade.active and arcade.mechanism.Grab.position==Vector3.ZERO and arcade.mechanism.Prize.position==Vector3.ZERO,label+" 复位")
		if arcade.active:break
	check(arcade.plush_total()==13,"十三款收齐")
	for i in 13:check(arcade.balance("plush_%d"%i)==1,"经典三星奖券对应一只玩偶")
	print("Cabinet touch ",root.size," checks=",checks," errors=",errors)
	app.queue_free()
	await process_frame
	quit(1 if errors else 0)
