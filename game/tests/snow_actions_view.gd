extends SceneTree
## 隔离桌面才可运行。使用生活场景实例，近景的相机只在这里覆盖。
const OUT="res://builds/verify/north-window/act-"
var app
var s
func _initialize():run.call_deferred()

func snap(key:String,eye:Vector3,aim:Vector3,fov:=46.):
	app._update_view()
	app.camera.position=eye
	app.camera.fov=fov
	app.camera.look_at(aim)
	for j in 3:await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OUT+key+".png")!=OK:quit(2)

func player_view(key:String):
	app.camera.fov=48.
	app._update_view()
	for j in 3:await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(OUT+"play-"+key+".png")!=OK:quit(2)

func place(key:String,n:int):
	var a:Array=s.Plan.PLACES[key]
	for i in 5:
		s.clear(i)
		s.people[i].zone=a[0] if i<n else (1 if a[0]!=1 else 0)
		s.people[i].p=s.position_for(a[0],Vector2(a[1],a[2]),i)
		s.people[i].face=0.
		if i<n:print(key," ",i," ",s.at(i))

func frame(t:float):
	s.time=t
	for a in s.people:
		if a.tasks.is_empty():continue
		var job:Dictionary=a.tasks.front()
		a.p=job.goal
		a.busy=job.label
		a.remaining=job.duration-t

func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	s=app.sim
	place("厨房",1)
	await snap("kitchen",Vector3(14.55,5.35,4.18),Vector3(14.55,1.,1.54))
	s.visit("厨房",true,"烹饪","胡萝卜浓汤",5.,true)
	for tick in [19,34,48,75]:
		frame(tick*.05)
		if tick==48:await player_view("chef")
		await snap("chef"+str(tick),Vector3(15.29,3.49,6.06),Vector3(14.16,2.216,4.55),43.)
	place("厨房",5)
	s.select(4)
	s.visit("厨房",true,"烹饪","胡萝卜浓汤",5.,true)
	frame(2.4)
	await snap("smallchef",Vector3(15.29,3.49,6.06),Vector3(14.16,2.216,4.55),43.)
	s.select(0)
	place("餐桌",5)
	for i in 5:
		s.people[i].zone=1
		s.people[i].p=s.PARTY[i]
	s.story=7.
	s.days.shared="热可可"
	await player_view("meal")
	await snap("drink",Vector3(5.72,1.88,8.83),Vector3(5.68,1.,5.39),46.)
	s.days.shared="胡萝卜浓汤"
	await snap("bowls",Vector3(6.6,1.85,8.34),Vector3(6.03,1.,5.42),41.)
	s.story=0.
	s.days.shared=""
	place("温泉",5)
	await snap("spring",Vector3(16,9.,-1.46),Vector3(16,.4,-5.))
	app.ui.bath(true)
	for tick in [17,29,55,71,98,119,133]:
		frame(tick*.1)
		if tick in [17,29,71,119,133]:await player_view("pool"+str(tick))
		await snap("pool"+str(tick),Vector3(15.5,6.62,-.73),Vector3(16.65,.4,-5.08),53.)
	place("浴室",2)
	await snap("bath",Vector3(18,8.72,6.6),Vector3(18,4.68,3.4))
	app.ui.bath(false)
	for tick in [12,22,31,61,119,133]:
		frame(tick*.1)
		if tick in [22,61]:await player_view("tub"+str(tick))
		await snap("tub"+str(tick),Vector3(17.35,7.6,6.62),Vector3(18,5.,3.19),53.)
	place("雪灯桥",1)
	await snap("bridge",Vector3(82,2.25,27),Vector3(82,.92,22.7))
	s.done.bridge_lights=true
	s.minutes=1200.
	await snap("light",Vector3(81.8,1.62,24.68),Vector3(82.28,.974,21.1),43.)
	await snap("lightwide",Vector3(79,2.22,26.),Vector3(83,.87,21.),47.)
	print("Actions captured")
	quit()
