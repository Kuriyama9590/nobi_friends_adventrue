extends SceneTree
## 走生活页真按钮、真实待办、跨年与读档。只在隔离的无头工程运行。
const Life=preload("res://snow_street/life.tscn")
const Sim=preload("res://snow_street/life_state.gd")
const Menu=preload("res://snow_street/family_bonds_menu.gd")
const Choices=preload("res://snow_street/friend_habits_choices.gd")
const Slot:="user://moments_flow.cfg"
var game
var ui
var sim:Sim
var paths:Array
var checks:=0
var failed:=0

func _initialize()->void:
	var path:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or "/builds/verify/" not in path:
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
	return ok

func fresh()->void:
	sim=Sim.new(paths)
	sim.days.tale.key="daily"
	sim.days.purse.unlock()
	sim.teams=[[0],[1],[2],[3],[4]]
	sim.minutes=727.5
	sim.year=2026
	sim.month=12
	sim.date=31
	sim.select(0)
	for i in 5:
		var actor:Dictionary=sim.people[i]
		actor.zone=1
		actor.p=Vector2(5.25+.82*i,4.62)
		actor.auto=i in [2,4]
		actor.look=12
		actor.next_idle=sim.time+400.

func step(n:int)->void:
	for frame in n:sim.update(.12,Vector2.ZERO,true)

func midnight()->void:
	sim.minutes=1439.99
	step(1)

func reload_slot()->bool:
	return check(sim.save_at(Slot) and sim.read_at(Slot),"隔离档写入、重读")

func find_button(words:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b.text==words and not b.disabled:return b
	return null

func press(words:String)->bool:
	var b:=find_button(words)
	if not check(b!=null,"点按 "+words):return false
	b.pressed.emit()
	return true

func flow()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	ui=game.ui
	fresh()
	var initial:=sim.snapshot()
	sim=game.sim
	if not check(sim.read_config(initial) and sim.days.daily_home(),"日常小家开档"):return
	var purse:=sim.days.purse.save()
	var team:=sim.teams.duplicate(true)
	var bag:=sim.bag.dump()
	sim.days.habits.schedule(sim,2)
	var offer:Dictionary=sim.days.habits.invite.duplicate()
	if not check(offer.get("lead",-1)==2 and offer.mate==4 and offer.index==0,"旁观视角收到 Bibi 邀 Yesbi 读绘本"):return
	ui.show_page("伙伴心情")
	if not press("其他选择") or not press("稍后"):return
	ui.show_page("")
	sim.queue(4,1,sim.people[4].p,"先歇一下","","",1.)
	step(20)
	check(sim.days.habits.invite.get("id",-1)==offer.id and not sim.days.habits.can_accept(sim),"稍后期间做完短任务，原邀请仍在")
	if not reload_slot():return
	step(232)
	ui.show_page("伙伴心情")
	if not press("一起去"):return
	for frame in 600:
		step(1)
		if sim.days.habits.runs.is_empty():break
	var lines:Array=sim.days.diary.pages.get(20261231,{}).get("lines",[])
	if not check(lines.size()==1 and lines[0].kind=="生活邀约" and lines[0].who==[2,4] and lines[0].detail==Choices.PAIR[2][0][5],"到齐并完成后仅两人入册一次"):return
	for i in 5:
		check(sim.days.habits.memory[i].size()==int(i in [2,4]),"亲历者兴趣 "+str(i))
	check(sim.days.bonds.events.size()==1 and sim.days.bonds.history(0,2).is_empty(),"旁观领队不入共同经历")
	midnight()
	step(12)
	var bonds=sim.days.bonds
	if not check(bonds.invite.get("event",-1)==bonds.events[0].id,"自然跨年后从真实绘本日记发起"):return
	ui.show_page("伙伴心情")
	if not press("Bibi") or not press("翻翻家庭日记"):return
	check(ui.family_pages.key==20261231,"心情页回到本人经历当天")
	ui.show_page("共同回忆")
	if not press("其他选择") or not press("换人先来"):return
	check(bonds.invite.lead==4 and "绘本" in Menu.opening(bonds.events[0],4,2),"换人开口仍接着原来的绘本聊")
	if not press("稍后"):return
	check(ui.bonds_menu.wait_hint!=null and "30 分钟" in ui.bonds_menu.wait_hint.text,"回忆稍后有倒计时")
	var stale:=find_button("这次不了")
	if not reload_slot():return
	bonds=sim.days.bonds
	if stale:stale.pressed.emit()
	check(stale!=null and not bonds.invite.is_empty() and bonds.replies.is_empty(),"换档旧按钮不可代答同编号回忆")
	ui.show_page("")
	sim.minutes=700.
	for i in [2,4]:sim.people[i].next_idle=sim.time
	step(252)
	if not check(bonds.can_accept(sim) and sim.days.habits.invite.is_empty(),"稍后跨过自动调度，仍可回应原来的两只"):return
	ui.show_page("共同回忆")
	if not press("一起回想"):return
	step(4)
	if not reload_slot():return
	bonds=sim.days.bonds
	for i in 5:
		sim.people[i].auto=true
		sim.people[i].next_idle=sim.time
	step(65)
	if not check(bonds.replies.size()==1 and bonds.replies[0].answer=="accept","另两只也空闲，不抢已接受的回忆"):return
	lines=sim.days.diary.pages.get(20270101,{}).get("lines",[])
	check(lines.size()==1 and lines[0].who==[4,2] and lines[0].kind=="共同回忆" and "2026 年 12 月 31 日" in lines[0].detail,"次日日记按实际开口顺序写入原日期")
	check(sim.days.habits.memory[0].is_empty() and bonds.events.size()==2 and bonds.source_for(bonds.events.back())==bonds.events.front(),"回忆可反查原件且不借给旁观者")
	if not reload_slot():return
	ui.show_page("共同回忆")
	if not press("翻到最初那天"):return
	check(ui.family_pages.key==20261231 and ui.family_pages.photo=="","重读后从回忆直接追溯原日记")
	check(sim.teams==team and sim.bag.dump()==bag and sim.days.purse.save()==purse,"全程不拆队、不动背包和钱包")

func interruptions()->void:
	for reason in ["decline","cancel","takeover"]:
		fresh()
		var h=sim.days.habits
		h.schedule(sim,2)
		var row:Dictionary=h.invite.duplicate()
		if not check(not row.is_empty(),"真实邀约 "+reason):continue
		if reason=="decline":
			check(h.respond(sim,"decline",row.id),"生活婉拒")
		else:
			if not check(h.respond(sim,"accept",row.id),"接下生活邀约"):continue
			for frame in 400:
				step(1)
				if h.runs.get(2,{}).get("elapsed",0.)>.3:break
			check(h.runs.get(2,{}).get("elapsed",0.)>.3,"同行到达后再中止")
			if reason=="cancel":check(h.cancel(sim,row.id),"主动停下")
			else:
				sim.queue(4,1,Vector2(6.2,4.56),"手动安排")
				step(1)
				check(sim.people[4].tasks.size()==1 and sim.people[4].tasks[0].label=="手动安排","追加指令保留")
		if not reload_slot():continue
		midnight()
		step(12)
		h=sim.days.habits
		check(h._already_asked(row.lead,row.mate,row.index),"次日不追问 "+reason)
		check(sim.days.diary.pages.is_empty() and sim.days.bonds.events.is_empty() and sim.days.bonds.invite.is_empty() and h.memory.all(func(items):return items.is_empty()),"没有虚假经历 "+reason)
	for answer in ["decline","cancel","leave"]:
		fresh()
		sim.date=30
		for date in [30,31]:
			sim.date=date
			sim.days.diary.record(sim,"生活邀约",[2,4],Choices.PAIR[2][0][5])
		midnight()
		step(12)
		var b=sim.days.bonds
		if not check(b.invite.get("event",-1)==2,"两次同内容取最近一次 "+answer):continue
		if answer=="decline":check(b.respond(sim,"decline"),"回忆婉拒")
		else:
			check(b.respond(sim,"accept"),"接下回忆")
			step(3)
			if answer=="cancel":b.cancel(sim)
			else:
				sim.people[4].zone=2
				step(1)
				sim.people[4].zone=1
		if not reload_slot():continue
		midnight()
		step(12)
		b=sim.days.bonds
		check(b.invite.is_empty() and b.replies.size()==1 and b.replies[0].answer==("decline" if answer=="decline" else "cancel"),"不拿更早的同一话题继续追问 "+answer)
		check(b.events.size()==2 and not sim.days.diary.pages.has(20270101) and sim.days.habits.memory[2].size()==2,"只留此前真实经历 "+answer)

func links()->void:
	fresh()
	var b=sim.days.bonds
	sim.days.diary.record(sim,"阅读",[0],"独自读书")
	check(b.events.is_empty(),"单人不成对")
	sim.days.add_print("907","合影",false)
	sim.days.diary.add_photo(sim,"907")
	check(not b.photo(sim,"907",1) and not b.photo(sim,"908",31),"单人或未保存相片不构成合影")
	if not check(b.photo(sim,"907",28) and b.events[0].who==[2,3,4],"只记掩码中的三人"):return
	midnight()
	step(12)
	if not check(b.respond(sim,"accept"),"三人合影中仅两位空闲"):return
	step(65)
	check(b.events.back().who.size()==2 and 3 not in b.events.back().who and b.source_for(b.events.back()).get("photo","")=="907","第三人属于原照，不属于次日回想")
	var before:=b.save()
	var bad:=before.duplicate(true)
	bad.replies[0].mate=0
	check(not b.restore(bad) and b.save()==before,"拒绝把回复改给未入镜者")
	var old:=before.duplicate(true)
	old.events.back().detail="又想起了那次合影。"+old.events[0].detail
	check(b.restore(old) and b.source_for(b.events.back()).get("photo","")=="907","旧版回忆正文仍可追溯")
	var topics:={}
	for lead in 5:
		for index in 5:
			var detail:String=Choices.activity(lead,index,true)[5]
			var opening:=Choices.recall(lead,detail)
			topics[opening]=true
	check(topics.size()==17 and Choices.recall(2,"未知旧文") not in topics,"十七种邀约各自接话，未知旧文不猜内容")

func shared_topic()->void:
	fresh()
	var h=sim.days.habits
	for n in 3:
		sim.days.diary.record(sim,"厨房",[2,4],"做了第%d道菜。"%n)
	h.schedule(sim,2)
	if not check(h.invite.get("index",-1)==2,"厨房兴趣触发共用提议"):return
	check(h.respond(sim,"decline"),"拒绝商量菜单")
	midnight()
	check(h._already_asked(4,2,2) and not h._already_asked(4,2,0),"换人也不重复共用提议，其他活动仍可选")

func run()->void:
	var district:Node=load("res://snow_street/district.scn").instantiate()
	paths=district.get_meta("paths")
	district.free()
	interruptions()
	links()
	shared_topic()
	flow()
	if is_instance_valid(game):game.queue_free()
	await process_frame
	await process_frame
	print("SNOW_MOMENTS_FLOW checks=",checks," failures=",failed)
	quit(1 if failed else 0)
