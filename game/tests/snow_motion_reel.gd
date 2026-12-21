extends "res://tests/snow_actions_view.gd"
## 隔离桌面 -MotionReel。复用测试布景，按 24 帧导出游戏动作，镜头为检查用近景。
const FPS=24
const FOLDER="res://builds/verify/north-window/motion/"
var index:=0

func record(duration:float,start:float,eye:Vector3,aim:Vector3,fov:float,meal:=false):
	for j in range(-2,roundi(duration*FPS)):
		var t:=start+maxi(0,j)/float(FPS)
		frame(t)
		if meal:s.story=11.-t
		app.tick(1./FPS)
		app._update_view()
		app.camera.position=eye
		app.camera.fov=fov
		app.camera.look_at(aim)
		await RenderingServer.frame_post_draw
		if j<0:continue
		var shot:=root.get_texture().get_image()
		if shot.save_jpg(FOLDER+"%04d.jpg"%index,.952)!=OK:
			quit(2)
			return
		index+=1

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	s=app.sim
	s.select(2)
	place("厨房",3)
	for j in 2:s.people[j].zone=0
	s.visit("厨房",true,"烹饪","胡萝卜浓汤",5.,true)
	await record(3.35,.91,Vector3(15.32,3.58,6.34),Vector3(14.16,2.21,4.55),45.)
	s.select(0)
	place("餐桌",5)
	for i in 5:s.people[i].p=s.PARTY[i]
	s.days.shared="热可可"
	await record(5.,.49,Vector3(5.72,1.93,8.95),Vector3(5.68,1.,5.39),45.,true)
	s.days.shared="胡萝卜浓汤"
	await record(3.82,5.85,Vector3(6.41,1.85,8.56),Vector3(6.,1.,5.42),42.,true)
	s.story=0.
	s.days.shared=""
	place("浴室",2)
	app.ui.bath(false)
	await record(5.,.53,Vector3(17.35,7.6,6.62),Vector3(18,5.,3.19),53.)
	place("温泉",5)
	app.ui.bath(true)
	await record(4.08,0.,Vector3(15.46,6.42,-.12),Vector3(16.43,.51,-5.16),54.)
	await record(6.5,4.08,Vector3(16.5,4.37,-1.61),Vector3(17.51,.56,-5.05),48.)
	await record(3.4,10.58,Vector3(15.46,6.42,-.12),Vector3(16.43,.51,-5.16),54.)
	place("雪灯桥",1)
	s.minutes=1200.
	s.queue(0,0,Vector2(81,23),"帮花栗鼠在桥头挂雪灯","街坊委托","slot2:1",2.4)
	await record(2.4,0.,Vector3(79.7,1.77,24.53),Vector3(81.98,.96,21.31),46.)
	s.clear(0)
	s.done.bridge_lights=true
	await record(2.,2.4,Vector3(79,2.22,26.),Vector3(83,.87,21.),47.)
	print("Motion frames ",index)
	quit()
