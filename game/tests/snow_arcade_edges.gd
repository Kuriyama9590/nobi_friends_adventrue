extends SceneTree
## 无头、Dummy、独立 builds/verify 用户目录，-- --free-life --isolated --touch-preview。
## 只布置站位、球路和鼓谱时钟。触点从视口进入，经过 life、真实按钮和机台结算。
var app
var sim
var m
var purse
var rounds:=[]
var checks:=0
var failures:=0

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not user.begins_with(base):
		quit(2)
		return
	for flag in ["--free-life","--isolated","--touch-preview"]:
		if flag not in OS.get_cmdline_user_args():
			quit(2)
			return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok

func redraw()->void:
	await process_frame
	await process_frame

func finger(id:int,down:bool,pos:Vector2,cancel:=false,device:=0)->void:
	var e:=InputEventScreenTouch.new()
	e.index=id
	e.device=device
	e.position=pos
	e.pressed=down
	e.canceled=cancel
	root.push_input(e,true)

func tap(pos:Vector2,id:=0)->void:
	finger(id,true,pos)
	finger(id,false,pos)

func button(key:int)->Vector2:
	for rect in m.buttons:
		if m.buttons[rect]==key:
			var p:Vector2=m.get_global_transform_with_canvas()*rect.get_center()
			check(rect.size.x>=68 and rect.size.y>=68 and root.get_visible_rect().has_point(p),"触区尺寸及位置 "+str(key))
			return p
	check(false,"%s %s 缺按钮 %s"%[m.station,m.phase,OS.get_keycode_string(key)])
	return Vector2(-100,-100)

func enter(place:String,party:Array)->bool:
	sim.select(party[0])
	var spot:Array=sim.Plan.PLACES[place]
	var center:=Vector2(spot[1],spot[2])
	if place=="抓娃娃":
		var bear:Vector3=m.cabinet(1)+m.facing(1)*1.76
		center=Vector2(bear.x,bear.z)
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.auto=false
		a.zone=spot[0] if i in party else 1
		a.p=center+Vector2.RIGHT*party.find(i)*1.1 if i in party else Vector2(5,5)
	app._update_view()
	app.ui.render()
	await redraw()
	var action:Button=app.ui.touch.first
	if not check(app.near_name==place and action.is_visible_in_tree(),place+" 互动入口"):return false
	tap(action.get_global_transform_with_canvas()*(action.size*.5))
	await redraw()
	return check(m.active and m.station==place and m.phase=="choose" and m.cast==party,place+" 触屏入场 "+str(party))

func balance()->Array:
	return [m.balance("tickets"),purse.coins,purse.ready,rounds.size()]

func once(id:int)->void:
	var prior:=[balance(),sim.arcade.duplicate(true),sim.days.diary.save().duplicate(true),sim.days.duet.save().duplicate(true)]
	m.finish(8,"重复回调")
	m.update_game(.03)
	check(prior==[balance(),sim.arcade,sim.days.diary.save(),sim.days.duet.save()],"重复回调不重复发放或写记录 "+str(id))
	var old:int=purse.coins
	check(purse.claim()==8 and purse.claim()==0 and purse.coins==old+8 and not purse.accept(id),"约定只领取一次 "+str(id))

func claw()->void:
	check(purse.accept(0),"接蜂蜜熊约定")
	if not await enter("抓娃娃",[0,1]):return
	check(m.machine_id==1 and app.photo_subjects()==0,"蜂蜜熊机位不把同行者算进空镜")
	var before:=balance()
	tap(button(KEY_2))
	var start:=button(KEY_SPACE)
	tap(start)
	tap(start,1)
	check(m.phase=="play" and m.challenge and m.axis==0,"同帧第二指不能拿准备页按钮锁轴")
	await redraw()
	var lock:=button(KEY_SPACE)
	finger(4,true,lock)
	tap(lock,5)
	check(m.axis==1,"双指重叠只锁一个方向")
	finger(4,false,lock,true)
	tap(lock)
	m.update_game(.39)
	check(m.axis==2 and m.caught and m.mechanism.Grab.position.y<-.19,"取消首指后下一指能落爪")
	tap(button(KEY_P))
	tap(lock,6)
	var frozen:float=m.grab
	m.update_game(1.)
	check(m.paused and m.grab==frozen and balance()==before,"旧锁定区不能穿透暂停，落爪冻结")
	await redraw()
	tap(button(KEY_R))
	check(not m.paused and m.axis==0 and m.grab==0. and m.mechanism.Grab.position==Vector3.ZERO and balance()==before,"落爪中重来不补发")
	await redraw()
	for i in 3:
		m.t=PI/4.4 if i==1 else 0.
		tap(lock)
		tap(lock)
		m.update_game(.81)
		check((m.mechanism.Prize.position.y>.22)==(i!=1),"抓起与落空反馈 "+str(i))
		m.update_game(.2)
		if i<2:
			check(m.phase=="play" and m.claw_status().contains("连中 %d 次"%(1-i)) and balance()==before,"连中数与断连，三爪前不结算")
	tap(lock)
	check(m.phase=="end" and m.claw_results==[true,false,true] and m.claw_score==2,"落爪旧触区不把结算变成重开")
	check(balance()==[before[0]+2,before[1]+2,true,before[3]+1] and m.balance("plush_1")==2 and rounds.back()==["抓娃娃",2,1],"两只熊、两券、两币、一次约定")
	once(0)
	await redraw()
	tap(button(KEY_SPACE))
	check(m.reward==0 and m.coin_text()=="" and m.claw_results.is_empty(),"再来一次清本局提示")
	await redraw()
	before=balance()
	tap(lock)
	tap(lock)
	tap(button(KEY_ESCAPE))
	m.update_game(1.)
	m.finish(3,"退场后的旧回调")
	check(not m.active and app.ui.visible and balance()==before and m.balance("plush_1")==2,"离场后不结算")

func goal(left:bool)->void:
	var side:=-1. if left else 1.
	m.puck=Vector2(side*364.,124.)
	m.speed=Vector2(side*300.,0.)
	m.update_game(.02)

func hockey()->void:
	check(purse.accept(1),"接气垫球约定")
	if not await enter("气垫球",[0]):return
	check(app.photo_subjects()==1 and not m.hockey_opp_present(),"临时对手不入镜")
	tap(button(KEY_SPACE))
	for i in 3:goal(true)
	check(m.phase=="end" and not purse.ready and m.reward==0,"分身陪练不履约")
	await redraw()
	tap(button(KEY_ESCAPE))
	if not await enter("气垫球",[0,1]):return
	check(app.photo_subjects()==3,"同层到场的对手入镜")
	var before:=balance()
	tap(button(KEY_SPACE))
	await redraw()
	var up:=button(KEY_W)
	var down:=button(KEY_S)
	finger(5,true,up)
	finger(6,true,down)
	m.update_game(.06)
	check(is_zero_approx(m.pad),"双指反向抵消")
	finger(6,false,down,true)
	finger(5,false,up,false,InputEvent.DEVICE_ID_EMULATION)
	m.update_game(.06)
	check(m.pad< -15. and m.hockey_touch_hold.size()==1,"取消只清对应手指，模拟释放不抢真触点")
	var drag:=InputEventScreenDrag.new()
	drag.index=5
	drag.position=down
	drag.relative=down-up
	root.push_input(drag,true)
	m.update_game(.1)
	check(m.pad>0.,"同指拖动换向")
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var frozen:Vector2=m.puck
	m.update_game(.12)
	check(m.paused and m.puck==frozen and m.hockey_touch_hold.is_empty(),"失焦清触点并停球")
	await redraw()
	tap(button(KEY_SPACE))
	root.push_input(drag,true)
	finger(5,false,down)
	check(not m.paused and m.hockey_touch_hold.is_empty(),"继续后旧拖动不复活")
	for event in [Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		finger(5,true,up)
		check(m.hockey_touch_hold.has(5),"失焦前持拍")
		app.notification(event)
		app.notification(event)
		m.update_game(.12)
		check(m.paused and m.puck==frozen and m.hockey_touch_hold.is_empty(),"重复中断不反向恢复 "+str(event))
		await redraw()
		tap(button(KEY_SPACE))
		finger(5,false,up)
		check(not m.paused and balance()==before,"首触继续，不结算")
	goal(true)
	check(m.hockey_concede[0]>0 and m.hockey_cheer[1]>0 and m.points==Vector2i(0,1),"失球反馈")
	tap(button(KEY_SPACE))
	await redraw()
	tap(button(KEY_R))
	check(m.points==Vector2i.ZERO and m.pad==0. and balance()==before,"比分清零，重赛不提前履约")
	m.puck=Vector2(-318,2)
	m.speed=Vector2(-240,0)
	m.update_game(.006)
	check(m.speed.x>0. and m.hockey_hit[0]>0.,"蓝拍击球反馈")
	for i in 3:goal(false)
	check(m.phase=="end" and balance()==[before[0]+3,before[1]+4,true,before[3]+1] and rounds.back()==["气垫球",3,-1],"实到对手胜局三券四币，履约一次")
	once(1)
	await redraw()
	tap(button(KEY_ESCAPE))

func ready_song()->bool:
	var limit:=Time.get_ticks_msec()+20000
	while m.phase=="loading" and Time.get_ticks_msec()<limit:
		await process_frame
		m.prepare_music()
	await redraw()
	return check(m.phase=="play" and m.track.playing and m.mode==2,"同屏双鼓就绪")

func drums()->void:
	check(purse.accept(2),"接双鼓约定")
	if not await enter("双鼓舞台",[3,4]):return
	var before:=balance()
	tap(button(KEY_3))
	tap(button(KEY_SPACE))
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await redraw()
	m.update_game(.2)
	check(m.phase=="loading" and m.paused and not m.track.playing,"调鼓中失焦不播放")
	tap(button(KEY_SPACE))
	if not await ready_song():return
	var old=m.song
	var first:Dictionary=old.notes[0]
	m.t=first.t
	var hit:=button(KEY_F if first.rim else KEY_D)
	tap(button(KEY_D if first.rim else KEY_F))
	check(m.reports[0]=="鼓面不对" and old.score==0,"错误鼓面不加分")
	tap(hit)
	check(old.score==1000 and m.reports[0]=="完美","鼓面反馈")
	tap(button(KEY_SPACE))
	await redraw()
	tap(hit)
	m.update_game(1.)
	check(m.paused and m.track.stream_paused and m.t==first.t and old.score==1000 and not m.buttons.values().has(KEY_D),"暂停撤下鼓面，时钟分数冻结")
	tap(button(KEY_R))
	if not await ready_song():return
	check(m.song!=old and not old.ended and m.song.score==0 and m.reports==["",""] and balance()==before,"重来换新局，不结算旧曲")
	m.track.stop()
	var pads:=[button(KEY_D),button(KEY_F),button(KEY_J),button(KEY_K)]
	var pairs:=0
	var held:={}
	for n in m.song.notes:
		if m.t!=n.t:
			for id in held:finger(id,false,held[id])
			held.clear()
		m.t=n.t
		var lane:int=n.lane
		var pos:Vector2=pads[2*lane+int(n.rim)]
		finger(lane,true,pos)
		held[lane]=pos
		if held.size()==2:
			pairs+=1
			check(m.reports==["完美","完美"] and m.lifted==[1.,1.],"同拍双指分别命中 "+str(n.t))
	for id in held:finger(id,false,held[id])
	check(pairs>0 and m.song.score==m.song.notes.size()*1000 and m.song.best==m.song.notes.size(),"整首同屏双人全连击")
	m.t=m.song.duration
	m.update_game(.01)
	check(m.phase=="end" and balance()==[before[0]+8,before[1]+4,true,before[3]+1] and rounds.back()==["双鼓舞台",8,-1],"合奏完曲八券四币，履约一次")
	check(sim.arcade.has("stub") and sim.days.duet.pairs.get("3:4",{}).get("count",0)==1,"只写一份票根与合奏回忆")
	once(2)
	await redraw()
	before=balance()
	tap(button(KEY_SPACE))
	await redraw()
	tap(button(KEY_ESCAPE))
	check(not m.active and not m.track.playing and app.ui.visible and balance()==before,"重开后中退不补发")

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.motion_off=true
	sim=app.sim
	m=app.arcade
	purse=sim.days.purse
	sim.days.tale.key="end"
	purse.unlock()
	m.round_finished.connect(func(place,won,prize):rounds.append([place,won,prize]))
	app.tick(0.)
	await claw()
	if not m.active:await hockey()
	if not m.active:await drums()
	check(rounds==[["抓娃娃",2,1],["气垫球",0,-1],["气垫球",3,-1],["双鼓舞台",8,-1]] and purse.cleared==7,"仅四次真实终局，三条约定各领一次")
	print("snow_arcade_edges checks=",checks," failures=",failures," rounds=",rounds)
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
