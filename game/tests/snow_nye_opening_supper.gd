extends "res://tests/snow_tale_supper.gd"
## 隔离档按正式备餐流程备一锅汤，桌边控制仅通过根视口。
## --isolated --touch-preview --free-life，新的 builds/verify 子目录。

func touch(at:Vector2,down:bool)->void:
	var event:=InputEventScreenTouch.new()
	event.index=0
	event.position=at
	event.pressed=down
	root.push_input(event,true)

func center(button:Button)->Vector2:
	var box:=button.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,button.size)
	check(button.is_visible_in_tree() and not button.disabled and root.get_visible_rect().encloses(box),"按钮可点 "+button.text)
	return box.get_center()

func tap(button:Button)->void:
	var point:=center(button)
	touch(point,true)
	touch(point,false)
	game._process(.06)

func push(from:Vector2,to:Vector2,count:int)->void:
	touch(from,true)
	var event:=InputEventScreenDrag.new()
	event.index=0
	event.position=to
	event.relative=to-from
	root.push_input(event,true)
	for i in count:game._process(.06)
	touch(to,false)

func tasks()->Array:
	return sim.people.map(func(a):return a.tasks.map(func(t):return t.kind))

func gather_test()->void:
	reset_table()
	game._process(.06)
	var before:int=sim.dirty_dishes
	var stick=game.touch_walk.view
	var start:Vector2=stick.stick_center
	var step:Vector2=Vector2.UP*stick.stick_radius*.22
	var order:Array=tasks()
	var teams:Array=sim.teams.duplicate(true)
	check(not game.touch_walk.enabled and not stick.visible,"集合时隐藏摇杆")
	print("GATHER ",root.get_visible_rect().size," stick=",start," tasks=",order," waiting=",sim.waiting_for_supper())
	push(start,start+step,1)
	push(start,start+step,4)
	check(sim.meeting and not sim.manual and not tale.st.away and sim.teams==teams,"轻推没有退出或换队")
	check(tasks()==order and dishes()==1 and sim.dirty_dishes==before,"五人任务和汤保留")
	push(start,center(tale.paper.secondary),1)
	check(sim.meeting and not tale.st.away and dishes()==1,"从摇杆区滑过暂离键松手不触发")
	roundtrip()
	game._process(.06)
	check(sim.meeting and tale.wait_for=="dinner" and dishes()==1,"集合中读回")
	tap(tale.paper.secondary)
	check(tale.st.away and not sim.meeting and not tale.busy() and dishes()==1,"主动暂离保留汤")
	roundtrip()
	game._process(.06)
	check(tale.st.away and not sim.meeting and game.touch_walk.enabled,"暂离恢复自由移动")
	var at:Vector2=sim.actor().p
	start=stick.stick_center
	push(start,start+Vector2.RIGHT*stick.stick_radius*.72,6)
	check(sim.actor().p.distance_to(at)>.05 and tale.st.away and dishes()==1,"暂离后实际走动")
	print("AWAY moved=",sim.actor().p.distance_to(at)," dishes=",dishes())
	game._process(.06)
	for i in 180:
		if not tale.busy():break
		game._process(.06)
	print("RESUME before=",tale.st.away," busy=",tale.busy()," tasks=",tasks()," button=",center(tale.paper.primary)," ui=",game.ui.page," manual=",sim.manual," touch=",game.touch_walk.enabled)
	tap(tale.paper.primary)
	print("RESUME after=",tale.st.away," busy=",tale.busy()," tasks=",tasks()," wait=",tale.wait_for," manual=",sim.manual)
	check(sim.meeting and not tale.st.away and dishes()==1,"重新集合")
	if not sim.meeting:return
	sim.clear(4)
	for i in 400:
		if tale.wait_for=="blocked":break
		game._process(.06)
	var waiting:Array[String]=sim.waiting_for_supper()
	print("BLOCKED missing=",waiting," prompt=",tale.options().text)
	check(tale.wait_for=="blocked" and waiting==[sim.HEROES[4]] and tale.options().text.contains(sim.HEROES[4]),"仅显示缺席者")
	check(dishes()==1 and sim.dirty_dishes==before and not tale.talking,"未到齐不分汤")
	tap(tale.paper.primary)
	check(sim.meeting and tale.wait_for=="dinner","继续集合")
	for i in 400:
		if sim.story>0.:break
		game._process(.06)
	check(sim.story>0. and not sim.meeting and dishes()==0 and sim.dirty_dishes==before+1,"到齐后分汤一次")
	push(start,start+step,2)
	check(not tale.st.away and sim.story>0. and not sim.manual,"分汤时轻推不打断")
	roundtrip()
	finish_reunion(before)
	roundtrip()
	finish_reunion(before)

func go()->void:
	if "--touch-preview" not in OS.get_cmdline_user_args():
		quit(2)
		return
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	game.user_save="user://opening_supper.cfg"
	tale=game.tale
	sim=game.sim
	tale.begin()
	await process_frame
	for width in [1152,1280,1920]:
		root.size=Vector2i(width,800)
		DisplayServer.window_set_size(root.size)
		await process_frame
		gather_test()
		if faults:break
	game.free()
	await process_frame
	print("NYE_SUPPER checks=",checks," failures=",faults)
	quit(int(faults>0))
