extends "res://tests/tent_flow.gd"

func check_frame(label:String)->void:
	var ui:Control=g.ui.panel
	var panel:Rect2=ui.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,ui.size)
	var screen:=root.get_visible_rect()
	var free:=Rect2(0.,0.,panel.position.x,screen.size.y)
	print("FRAME ",label," panel=",panel," viewport=",screen," pixels=",root.get_final_transform()*panel)
	check(screen.encloses(panel),"面板不溢出 "+label)
	for cloth in g.tent_view.curtains:
		var rect:=Rect2(g.camera.unproject_position(cloth.global_position),Vector2.ZERO)
		for m:MeshInstance3D in cloth.find_children("*","MeshInstance3D",true,false):
			for j in m.mesh.get_surface_count():
				for p in m.mesh.surface_get_arrays(j)[Mesh.ARRAY_VERTEX]:
					rect=rect.expand(g.camera.unproject_position(m.to_global(p)))
		print("HEM ",cloth.name," projected=",rect)
		check(free.encloses(rect),label+" 双帘完整入镜 "+str(cloth.name))

func run()->void:
	setup()
	g.autosave.begin(g,false)
	if not walk():
		finish()
		return
	if "--dark" in OS.get_cmdline_user_args():
		s.minutes=21.*60.
		g.dusk=-1.
	for a in s.people:a.look=2
	g.ui.games_menu.shortcut.pressed.emit()
	g._process(.06)
	for key in ["preview-1","build-1","group-1"]:
		if not tap(key):
			finish()
			return
	check(t.guests.size()==5,"邀齐五人")
	for i in 250:
		g._process(.06)
		if t.phase=="rest" or not t.active():break
	check(t.phase=="rest" and t.seated==5,"五人实坐")
	for i in 8:g._process(.06)
	print("STILL ",g.camera.position," edge ",g.ui.panel.get_global_transform_with_canvas().origin.x," people ",s.people.map(func(a):return a.p))
	await proof("five")
	check_frame("five")
	var money:int=s.bag.money
	var bag:Dictionary=s.bag.dump(true).duplicate(true)
	var team:Array=s.teams.duplicate(true)
	tap("turn-1")
	for i in 4:g._process(.08)
	checkpoint("turn",true)
	wait_phase("rest")
	check(t.page==1 and t.guests.size()==5,"续翻同一本书")
	tap("sleep-1")
	checkpoint("rest",false)
	check(t.sleeping and t.seated==5,"读档后五人都在")
	check(g.tent_view._zoom==1.,"续读首帧恢复围读镜头")
	await proof("nap-first")
	check_frame("nap-first")
	for i in 50:
		g._process(.06)
		if "--proof" in OS.get_cmdline_user_args():await process_frame
	await proof("nap")
	check_frame("nap")
	tap("read-1")
	for id in [1,2,3,4]:
		check(t.send_out(id),"单独离开")
		g._process(.08)
		if id==1:checkpoint("out",true)
		wait_phase("rest")
		check(not t.holds(id) and t.holds(0) and t.seated==5-id,"不带走别人")
	check(t.guests==[0] and t.seated==1,"独处")
	var queued:bool=s.queue(1,1,Vector2(14.55,2.05),"厨房")
	var tasks:Array=s.people[1].tasks.duplicate(true)
	check(queued and not t.can_invite(s,1),"有安排的伙伴不参加")
	var old:Vector2=s.people[2].p
	s.people[2].p=Vector2(14.55,2.05)
	check(not t.can_invite(s,2) and t.gather(s,false) and t.guests==[0,3,4],"不强拉远处或有任务的伙伴")
	s.people[2].p=old
	check(s.people[1].tasks==tasks,"不改其他行程")
	wait_phase("in")
	g._process(.14)
	checkpoint("in",false)
	s.pace=0.
	var paused:Dictionary=t.save()
	for i in 5:g._process(.08)
	check(t.save()==paused,"暂停保持动作")
	s.pace=1.
	var amt:float=t.seat_blend(3)
	t.leave()
	check(is_equal_approx(t.seat_blend(3),amt),"加入半途原路退出")
	wait_phase("")
	check(not t.active() and t.built() and s.teams==team and s.bag.dump(true)==bag and s.bag.money==money,"退出不丢人、任务与物品")
	# 旧九字段帐篷与新进度分别读回，不能接收重复人、篡改落脚或越界的序号。
	var data:Dictionary=t.save()
	data.erase("den")
	check(Tent.new().restore(data),"旧九字段")
	for bad in [[[0,0],2,-1,false],[[0,9],2,-1,false],[[],0,1,false],[[2],1,-1,true]]:
		data.den=bad
		check(not Tent.new().restore(data),"拒绝错人数或错阶段")
	check(t.gather(s,false),"离开后重新邀请")
	wait_phase("rest")
	var tomorrow:int=s.Overnight.tomorrow(s)
	check(s.sleep_together(tomorrow) and not t.active(),"过夜退出围读")
	for i in 1300:
		s.update(.06,Vector2.ZERO,true)
		if not s.is_bedtime():break
	print("OVERNIGHT ",t.built_on," -> ",t.today(s)," team=",s.teams," tasks=",s.people.map(func(a):return a.tasks))
	check(t.today(s)==tomorrow and t.built_on<tomorrow and t.built() and s.people.all(func(a):return a.zone==2 and a.tasks.is_empty()),"隔天五人齐，帐篷保留")
	finish()

func checkpoint(expect:String,manual:bool)->void:
	var before:Dictionary=t.save()
	check(t.phase==expect,"记录阶段 "+expect)
	if manual:
		g.save_game()
		check(FileAccess.file_exists(SLOT) and not g.confirming_save(),"手动槽落盘")
	else:check(g.autosave.flush(g) and g.autosave.has_auto(),"自动槽落盘")
	g.load_game(manual)
	t=s.days.games.tent
	check((g.autosave.loaded==SLOT if manual else g.autosave.loaded in g.autosave.auto_paths) and t.save()==before,"原槽与动作 "+expect)
	g._process(.06)
	g.ui.games_menu.shortcut.pressed.emit()
	g._process(.06)
	print("RELOAD ",expect," ",g.autosave.loaded," ",t.save())
