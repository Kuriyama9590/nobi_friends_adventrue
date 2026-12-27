extends SceneTree
## 傍晚延续邀约专项：只验证同一日真实同行后的第4号邀请、后果与跨日隔离。
const Sim=preload("res://snow_street/life_state.gd")
const Habits=preload("res://snow_street/friend_habits.gd")
const Choices=preload("res://snow_street/friend_habits_choices.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const Save:="user://evening_invite_mid.cfg"
var paths:Array
var checks:=0
var failed:=0
var sim:Sim
var habits:Habits

func _initialize()->void:
	var ud:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not ud.contains("builds/verify/agent-evening-invite/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",what)

func fresh(lead:int)->void:
	var district:Node=load("res://snow_street/district.scn").instantiate()
	paths=district.get_meta("paths")
	district.free()
	sim=Sim.new(paths)
	habits=sim.days.habits
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.date=25
	sim.minutes=391.
	sim.teams=[[0],[1],[2],[3],[4]]
	var mate:int=Choices.FAVORITE[lead]
	sim.selected=(lead+2)%5
	if sim.selected==lead or sim.selected==mate:sim.selected=(lead+3)%5
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=1
		a.p=Vector2(5.2+i*.98,4.45)
		a.auto=i==lead or i==mate
		a.next_idle=0.
		a.look=12

func step(n:int)->void:
	for frame in n:sim.update(.12,Vector2.ZERO,true)

func companion(lead:int)->int:
	return Choices.FAVORITE[lead]

func issue(lead:int,minute:float)->Dictionary:
	sim.minutes=minute
	sim.time=maxf(sim.time,float(habits.next_offer))
	habits.schedule(sim,lead)
	return habits.invite.duplicate(true)

func run_key(row:Dictionary)->String:
	return "%d/%d/%d"%[int(row.lead),int(row.mate),int(row.index)]

func action_running(lead:int)->Dictionary:
	return habits.runs.get(lead,{}).duplicate(true)

func discard(row:Dictionary,what:String)->void:
	if row.is_empty():return
	check(habits.cancel(sim,int(row.id)),what+" 测试清理独处行动")

func inspect_pair(row:Dictionary,label:String)->void:
	var lead:int=int(row.lead)
	var mate:int=int(row.mate)
	var spec:Array=Choices.activity(lead,int(row.index),true)
	var points:=Choices.points(sim,lead,int(row.index),mate)
	check(row.mate>=0,label+" 是双人行动")
	check(points.size()==2 and points[0].distance_to(points[1])>=.94,label+" 双人站位有效")
	check(sim.people[lead].zone==sim.Plan.PLACES[spec[0]][0] and sim.people[mate].zone==sim.Plan.PLACES[spec[0]][0],label+" 到达场景")
	check(sim.people[lead].p.distance_to(points[0])<.16 and sim.people[mate].p.distance_to(points[1])<.16,label+" 使用预留站位")
	check(sim.people[lead].tasks.size()==1 and int(sim.people[lead].tasks[0].get("habit_id",-1))==int(row.id),label+" 行动由邀约持有")

func wait_start(row:Dictionary,label:String)->bool:
	var lead:int=int(row.lead)
	for frame in 2200:
		step(1)
		var live:=action_running(lead)
		if not live.is_empty() and int(live.id)==int(row.id) and float(live.elapsed)>.5:
			inspect_pair(live,label)
			return true
	check(false,label+" 未开始")
	return false

func finish(row:Dictionary,label:String)->void:
	var lead:int=int(row.lead)
	for frame in 2400:
		step(1)
		if not habits.runs.has(lead):break
	check(not habits.runs.has(lead),label+" 实际结束")
	if habits.runs.has(lead):return
	var page:Dictionary=sim.days.diary.pages.get(int(row.day),{})
	var spec:Array=Choices.activity(int(row.lead),int(row.index),true)
	check(page.get("lines",[]).any(func(line):return line.kind=="生活邀约" and line.who==[int(row.lead),int(row.mate)] and line.detail==String(spec[5])),label+" 真实完成并记录一次")

func accept_and_complete(row:Dictionary,label:String)->void:
	check(habits.can_accept(sim) and habits.respond(sim,"accept",int(row.id)),label+" 可真实接受")
	if wait_start(row,label):finish(row,label)

func pair_invite(row:Dictionary,label:String)->bool:
	check(not row.is_empty() and int(row.mate)>=0,label+" 发出双人邀请")
	if row.is_empty() or int(row.mate)<0:return false
	check(int(habits.count)<=int(Habits.MAX_OFFERS),label+" 不超每日上限")
	return true

func qualify(lead:int)->Dictionary:
	var first:=issue(lead,391.)
	if not pair_invite(first,"第一窗口 "+str(lead)):return {}
	check(int(first.index) in [0,1] and int(habits.count)==1,"第一窗口仍是常规邀请 "+str(lead))
	accept_and_complete(first,"第一同行 "+str(lead))
	var second:=issue(lead,691.)
	if not pair_invite(second,"第二窗口 "+str(lead)):return {}
	check(run_key(second)!=run_key(first),"第二窗口不重复已提议 "+str(lead))
	check(habits.respond(sim,"decline",int(second.id)),"第二窗口可婉拒 "+str(lead))
	check(int(habits.count)==2,"婉拒不占名额 "+str(lead))
	# 989仍在傍晚窗口前，4号延续不得提前。
	sim.minutes=989.
	sim.time=maxf(sim.time,float(habits.next_offer))
	habits.schedule(sim,lead)
	check(habits.invite.is_empty() or int(habits.invite.index)!=Choices.EVENING_INDEX,"16:30 前不发延续邀请 "+str(lead))
	var solo:=action_running(lead)
	discard(solo,"16:30前检查 "+str(lead))
	sim.minutes=991.
	sim.time=maxf(sim.time,float(habits.next_offer))
	habits.schedule(sim,lead)
	var evening:=habits.invite.duplicate(true)
	if not pair_invite(evening,"延续窗口 "+str(lead)):return {}
	check(int(evening.index)==Choices.EVENING_INDEX and int(evening.lead)==lead and int(evening.mate)==companion(lead),"傍晚延续由原发起者提出 "+str(lead))
	check(int(habits.count)==3,"延续占用第三次 "+str(lead))
	check(sim.minutes>=float(Habits.OFFER_FROM[2]),"延续不早于16:30 "+str(lead))
	return evening

func economy()->Dictionary:
	return {"bag":sim.bag.dump(),"purse":sim.days.purse.save(),"placed":sim.days.placed.duplicate(true),"teams":sim.teams.duplicate(true)}

func five_leaders()->void:
	for lead in 5:
		fresh(lead)
		var before:=economy()
		var evening:=qualify(lead)
		if evening.is_empty():continue
		var spec:Array=Choices.activity(lead,Choices.EVENING_INDEX,true)
		check(spec==Choices.EVENING[lead],"延续表使用对应发起者 "+str(lead))
		check(habits.respond(sim,"later",int(evening.id)),"延续可稍后 "+str(lead))
		var deferred:float=float(habits.invite.start)
		check(deferred>float(evening.start),"稍后确实推迟 "+str(lead))
		sim.time=deferred-1.
		check(not habits.can_accept(sim),"稍后未到不误接 "+str(lead))
		sim.time=deferred
		accept_and_complete(evening,"延续完成 "+str(lead))
		var page:Dictionary=sim.days.diary.pages.get(20261225,{})
		check(page.get("lines",[]).size()==2,"一天最多记录第一同行与延续 "+str(lead))
		check(page.get("lines",[]).back().detail==String(spec[5]),"延续记录使用实际内容 "+str(lead))
		sim.time=maxf(sim.time,float(habits.next_offer)+1.)
		sim.minutes=1200.
		for i in 5:sim.clear(i)
		habits.schedule(sim,lead)
		var extra:=action_running(lead)
		check(habits.invite.is_empty() and int(extra.get("mate",-1))<0,"三次用尽后只可能独处 "+str(lead))
		discard(extra,"三次用尽清理 "+str(lead))
		check(economy()==before,"延续不消费、不改家具或编队 "+str(lead))
		print("LEAD ",lead," evening=",run_key(evening)," diary=",page.get("lines",[]).size())

func unqualified()->void:
	fresh(0)
	var first:=issue(0,391.)
	if not pair_invite(first,"未成行第一窗"):return
	check(habits.respond(sim,"later",int(first.id)),"未成行可用稍后")
	var start:float=float(habits.invite.start)
	sim.time=start+float(Habits.OFFER_TIME)
	step(1)
	check(habits.invite.is_empty() and sim.days.diary.pages.is_empty(),"稍后过期不虚构共同经历")
	var second:=issue(0,691.)
	if not pair_invite(second,"未成行第二窗"):return
	check(habits.respond(sim,"decline",int(second.id)),"未成行第二窗婉拒")
	var third:=issue(0,991.)
	check(habits.invite.is_empty() or int(habits.invite.index)!=Choices.EVENING_INDEX,"只有拒绝或稍后时不延续")
	var solo:=action_running(0)
	check(solo.is_empty() or int(solo.mate)<0,"无共同经历时回落独处")
	discard(solo,"未成行清理独处")
	check(sim.days.diary.pages.is_empty(),"拒绝、稍后或过期都不入册")

func interrupted()->void:
	fresh(2)
	var evening:=qualify(2)
	if evening.is_empty():return
	var mate:int=companion(2)
	check(habits.respond(sim,"accept",int(evening.id)),"中断用例可接邀")
	step(2)
	sim.queue(mate,1,Vector2(5.3,5.5),"接手去客厅")
	step(1)
	check(not habits.runs.has(2),"伙伴接手后取消同行")
	var page:Dictionary=sim.days.diary.pages.get(20261225,{})
	check(page.get("lines",[]).size()==1 and page.get("lines",[]).front().detail!=String(Choices.EVENING[2][5]),"中断只保留先前真实经历")
	check(sim.people[mate].tasks.size()==1 and sim.people[mate].tasks.front().label=="接手去客厅","接手指令保留")
	# 用这个已耗尽三次的状态继续跨日重置。
	for i in 5:sim.clear(i)
	sim.minutes=1439.99
	step(1)
	check(int(habits.day)==20261226 and int(habits.count)==0 and habits.invite.is_empty(),"跨日清空上限")
	sim.minutes=380.
	sim.time=maxf(sim.time,float(habits.next_offer))
	for i in 5:sim.people[i].next_idle=0.
	habits.schedule(sim,2)
	var early:=action_running(2)
	check(habits.invite.is_empty() and int(early.get("mate",-1))<0,"次日06:30前不发邀约")
	discard(early,"次日提前检查清理")
	sim.minutes=391.
	sim.time=maxf(sim.time,float(habits.next_offer))
	habits.schedule(sim,2)
	check(not habits.invite.is_empty() and int(habits.count)==1,"次日06:30后重开新邀约")
	if habits.invite.is_empty():return
	check(int(habits.invite.index)!=Choices.EVENING_INDEX,"跨日不直接延续旧日")

func takeover()->void:
	fresh(3)
	var evening:=qualify(3)
	if evening.is_empty():return
	check(habits.respond(sim,"accept",int(evening.id)),"接手用例可接邀")
	step(2)
	var viewer:int=int(sim.selected)
	sim.select(3)
	check(int(evening.viewer)==viewer,"记录原接令人")
	step(1)
	check(not habits.runs.has(3),"切回发起者接手中断行动")
	check(sim.people[3].tasks.is_empty() and sim.people[companion(3)].tasks.is_empty(),"接手后无残余同行待办")
	check(sim.days.diary.pages.get(20261225,{}).get("lines",[]).size()==1,"接手不补记傍晚经历")

func resume_run()->void:
	fresh(1)
	var evening:=qualify(1)
	if evening.is_empty():return
	check(habits.respond(sim,"accept",int(evening.id)),"读档用例可接邀")
	if not wait_start(evening,"读档前开始"):return
	check(sim.save_at(Save) and sim.read_at(Save),"延续途中可保存重读")
	habits=sim.days.habits
	var live:=action_running(1)
	check(int(live.get("id",-1))==int(evening.id) and int(live.get("index",-1))==Choices.EVENING_INDEX,"重读恢复同一延续行动")
	if live.is_empty():return
	inspect_pair(live,"读档后站位")
	finish(live,"读档后完成")
	check(sim.days.diary.pages.get(20261225,{}).get("lines",[]).size()==2,"重读后仍只记一次")

func legacy()->void:
	fresh(4)
	var first:=issue(4,391.)
	if not pair_invite(first,"旧档用例第一窗"):return
	var full_state:Dictionary=sim.days.save()
	var legacy:Dictionary=full_state.duplicate(true)
	legacy.erase("habits")
	var old:=sim.Days.new()
	check(old.restore(legacy) and old.habits.save().is_empty(),"旧档无 habits 也不虚构")
	check(old.diary.save()==sim.days.diary.save(),"旧档保留日记")
	var current:=habits.save()
	var bad:Dictionary=current.duplicate(true)
	bad.invite.index=Choices.EVENING_INDEX+1
	check(not habits.restore(bad) and habits.save()==current,"超过4号索引回滚")
	bad=current.duplicate(true)
	bad.recent[4].append({"day":20261225,"mate":companion(4),"index":-1})
	check(not habits.restore(bad) and habits.save()==current,"负编号记录回滚")

func run()->void:
	five_leaders()
	unqualified()
	interrupted()
	takeover()
	resume_run()
	legacy()
	print("SNOW_EVENING_INVITE checks=",checks," failures=",failed)
	quit(1 if failed else 0)
