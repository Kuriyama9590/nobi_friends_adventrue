extends "res://tests/snow_actions_view.gd"
## -Lens，隔离桌面。行走用实际按键，泡澡与动作回归共用布景。
const FOLDER="res://builds/verify/north-window/lens/"
var index:=0
var clearance:=INF

func take():
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_jpg(FOLDER+"%04d.jpg"%index,.96)!=OK:quit(2)
	index+=1

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	s=app.sim
	app.checkpoint=[]
	app.reset_camera()
	await player_view("home")
	app.toggle_view()
	await player_view("home-high")
	app.toggle_view()
	place("商店街",5)
	app.held[KEY_W]=true
	app._update_view()
	for j in 192:
		if j==96:app.toggle_view()
		if j>=128 and j<172:app.yaw+=.015
		app._process(1./24.)
		if j in [0,86,124,178]:await player_view("walk"+str(j))
		await take()
	app.held.clear()
	place("厨房",5)
	await player_view("room")
	app.reset_camera()
	await player_view("room2")
	place("浴室",2)
	app.ui.bath(false)
	for j in 96:
		frame(2.1+j/24.)
		app.tick(1./24.)
		app._update_view()
		if j==78:
			await player_view("bath")
			app.toggle_view()
			await player_view("bath-high")
			app.toggle_view()
			await snap("corners",Vector3(18.,8.55,2.49),Vector3(18.,4.78,2.44),39.)
			app._update_view()
		await take()
	place("温泉",5)
	app.ui.bath(true)
	for j in 336:
		frame(j/24.)
		app.tick(1./24.)
		app._update_view()
		for k in 6:
			var fruit:Vector3=app.spray.get_instance_transform(31+k*2).origin
			for i in 5:
				var root_pos:Vector3=app.art.models[i].position
				if root_pos.y>.49:continue
				var separation:float=Vector2(root_pos.x-fruit.x,root_pos.z-fruit.z).length()-.105-(.65 if i==2 else .58)*app.art.RATIO[i]
				clearance=minf(clearance,separation)
		if j==156:
			app.toggle_view()
			await player_view("swim-high")
			app.toggle_view()
			app._update_view()
		if j in [78,130,163,212]:await player_view("swim"+str(j))
		await take()
	print("Lens frames ",index,", minimum citrus clearance ",clearance)
	quit(int(clearance<.034 or clearance>.5))
