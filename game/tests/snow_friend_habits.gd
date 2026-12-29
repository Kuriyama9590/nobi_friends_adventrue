extends SceneTree
## 真实生活时钟、寻路、日记与隔离存档。仅在独立 APPDATA 下无头静音运行。
const Sim=preload("res://snow_street/life_state.gd")
const Habits=preload("res://snow_street/friend_habits.gd")
const Choices=preload("res://snow_street/friend_habits_choices.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const Calendar=preload("res://snow_street/family_calendar.gd")
const Save:="user://habits_test.cfg"
var paths:Array
var checks:=0
var failed:=0
var sim:Sim
var habits:Habits

func _initialize()->void:
	var ud:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not ud.contains("builds/verify/agent-friend-habits/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",what)

func fresh(unlocked:=true)->void:
	sim=Sim.new(paths)
	habits=sim.days.habits
	sim.days.tale.key="end" if unlocked else "lunch"
	if unlocked:sim.days.purse.unlock()
	sim.minutes=750.
	sim.date=25
	sim.teams=[[0],[1],[2],[3],[4]]
	sim.selected=4
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=1
		a.p=Vector2(5.2+i*.98,4.45)
		a.auto=true
		a.next_idle=0.
		a.look=12

func step(n:int)->void:
	for frame in n:sim.update(.12,Vector2.ZERO,true)

func wait_for_action(id:int)->bool:
	for frame in 1200:
		step(1)
		for row in habits.runs.values():
			if row.id==id and row.elapsed>.5:return true
	return false

func finish_action(id:int)->void:
	for frame in 1300:
		step(1)
		if not habits.runs.values().any(func(row):return row.id==id):return
	check(false,"行动超时 "+str(id))

func guard_checks()->void:
	fresh(false)
	check(not sim.days.purse.unlocked and sim.days.purse.coins==150 and sim.bag.money==150,"午饭前奖励未解锁，购物本金仍在")
	sim.days.diary.record(sim,"厨房",[0],"一起做饭")
	check(not habits.schedule(sim,0) and habits.save().is_empty(),"午饭前沿用原日程，日记不触发新偏好")
	sim.schedule(0)
	check(sim.people[0].tasks[0].kind=="日常","原日程仍生效")
	fresh()
	sim.teams=[[0,1],[2],[3],[4]]
	sim.people[2].auto=false
	sim.queue(3,1,Vector2(5.5,5.1),"玩家安排")
	var before:Array=sim.people[3].tasks.duplicate(true)
	sim.schedule(0)
	sim.schedule(1)
	sim.schedule(2)
	sim.schedule(4)
	check(habits.invite.is_empty() and habits.runs.is_empty(),"同队、关自主和领队免打扰")
	check(sim.people[3].tasks==before,"保留原指令")
	fresh()
	sim.days.duet.remember(sim,3,4,"双鼓舞台",1,0,false)
	sim.date=26
	sim.people[3].next_idle=0.
	sim.people[4].next_idle=0.
	sim.people[0].auto=false
	sim.people[1].auto=false
	sim.people[2].auto=false
	step(6)
	check(sim.days.duet.state=="invited" and sim.days.duet.action=="invite","次日合奏先发邀请")
	check(habits.invite.is_empty() and habits.runs.is_empty(),"合奏期间留出搭档")
	check(sim.days.duet.respond(sim,"answered"),"合奏可以正常接拍")
	check(habits.memory[3].size()==1 and habits.memory[4].size()==1 and habits.memory[0].is_empty(),"合奏仅记给参与者")
	fresh()
	sim.bag.money=0
	sim.days.placed=["globe","lamps","tea"]
	sim.days.using=""
	check(sim.days.purse.coins==0,"零预算同步到共用钱包")
	sim.minutes=40.
	sim.people[1].auto=false
	sim.people[2].auto=false
	sim.people[3].auto=false
	sim.people[4].auto=false
	sim.schedule(0)
	check(habits.invite.is_empty() and habits.runs.has(0),"没有空闲搭档时独处")
	check(sim.people[0].tasks[0].kind=="" and sim.people[0].tasks[0].z==1,"夜间商店关门仍有免费室内活动")
	var original:Dictionary=sim.bag.dump()
	finish_action(habits.runs[0].id)
	check(sim.days.using=="" and sim.days.placed==["globe","lamps","tea"] and sim.bag.dump()==original,"自主活动不动家具和物资")
	fresh()
	sim.schedule(0)
	var original_id:int=habits.invite.id
	sim.pace=0.
	step(50)
	check(not habits.can_accept(sim) and habits.invite.id==original_id,"暂停不推进也不误接邀请")
	sim.pace=1.
	sim.queue(habits.invite.mate,1,Vector2(5.4,4.5),"接手去客厅")
	check(not habits.respond(sim,"accept",original_id),"伙伴已忙时拒绝过期按钮")
	step(1)
	check(habits.invite.is_empty() and sim.days.diary.pages.is_empty(),"邀请自动收起，保留玩家任务")

func selection_checks()->void:
	for lead in 5:
		fresh()
		var purse:=sim.days.purse.save()
		var bag:=sim.bag.dump()
		var furniture:=sim.days.furniture.save()
		check(purse.coins==150 and bag.money==150 and sim.days.ledger.owned.is_empty()
				and sim.days.placed.is_empty(),"邀约前有完整本金且未购置纪念品 %d"%lead)
		var mate:int=Choices.FAVORITE[lead]
		sim.selected=(lead+2)%5
		if sim.selected==mate:sim.selected=(lead+3)%5
		for i in 5:sim.people[i].auto=i in [lead,mate]
		for index in 3:
			check(Choices.available(sim,lead,index,false),"独处站位 %d/%d"%[lead,index])
		for index in 2:
			var points:=Choices.points(sim,lead,index,mate)
			check(points.size()==2 and points[0].distance_to(points[1])>.94,"邀约双人落点 %d/%d"%[lead,index])
		sim.minutes=1200.
		sim.schedule(lead)
		check(habits.invite.get("index",-1)==0 and habits.invite.get("mate",-1)==mate,"夜间居家邀约 %d"%lead)
		check(habits.respond(sim,"decline"),"可以婉拒 %d"%lead)
		check(sim.people[lead].tasks.is_empty() and sim.people[mate].tasks.is_empty(),"拒绝不派任务")
		sim.time=130.
		sim.minutes=765.
		sim.people[lead].next_idle=0.
		sim.people[lead].zone=3
		sim.people[lead].p=Vector2(6.3,-4.2)
		sim.schedule(lead)
		check(habits.invite.get("index",-1)==1,"纷雪时愿意出门 %d"%lead)
		if habits.invite.is_empty():continue
		var id:int=habits.invite.id
		check(habits.respond(sim,"accept",id),"接受户外邀约 %d"%lead)
		check(wait_for_action(id),"双人同行至户外 %d"%lead)
		finish_action(id)
		var book:Dictionary=sim.days.diary.pages.get(Diary.day(sim),{})
		check(not book.is_empty() and book.lines.size()==1 and book.lines[0].who==[lead,mate],"共同活动写一次日记 %d"%lead)
		check(sim.days.purse.save()==purse and sim.bag.dump()==bag
				and sim.days.ledger.owned.is_empty() and sim.days.placed.is_empty()
				and sim.days.furniture.save()==furniture and sim.people.all(func(a):return a.look==12),
				"不购置或改装 %d"%lead)

func weather_checks()->void:
	fresh()
	for minute in [0.,347.5,359.99,360.,367.5,374.99,375.,382.5,727.5,742.5,1139.99,1140.,1155.,1162.5,1439.99]:
		sim.minutes=minute
		var sky:=Calendar.weather(sim)
		check(habits.profile(sim,0).weather==sky.label,"心情与日历同步 "+str(minute))
		check(sim.minutes==minute and sim.time==0.,"读天气不推时钟 "+str(minute))
	for lead in 5:
		fresh()
		var mate:int=Choices.FAVORITE[lead]
		sim.minutes=727.5
		var light:=habits.profile(sim,lead)
		check(habits._choose(sim,lead,mate)==0 and habits._choose(sim,lead,-1)!=2,"小雪时留在屋内 "+str(lead))
		sim.minutes=742.5
		var heavy:=habits.profile(sim,lead)
		check(habits._choose(sim,lead,mate)==1 and habits._choose(sim,lead,-1)==2,"纷雪时愿意出门 "+str(lead))
		check(light.mood!=heavy.mood,"心情随雪势变化 "+str(lead))
		sim.minutes=1162.5
		check(habits._choose(sim,lead,mate)==0 and habits._choose(sim,lead,-1)!=2,"同样的纷雪入夜后更想待在家 "+str(lead))
		check(Choices.available(sim,lead,1,true) and Choices.available(sim,lead,2,false),"夜里也能出门 "+str(lead))
	fresh()
	sim.minutes=1139.9
	sim.people[0].zone=0
	sim.people[0].p=Choices.PAIR[0][1][1]
	sim.schedule(0)
	check(habits.invite.get("index",-1)==1,"傍晚在雪人身边发出邀约")
	if not habits.invite.is_empty():
		var id:int=habits.invite.id
		sim.minutes=1140.1
		step(1)
		check(habits.can_accept(sim) and habits.respond(sim,"accept",id),"跨入夜间仍能接受原邀约")
		check(wait_for_action(id),"夜间到达前院")
		finish_action(id)
		check(habits.memory[0].size()==1 and habits.interests(sim,0).has("玩雪"),"共同玩雪留下真实兴趣")
	fresh()
	sim.minutes=1162.5
	for n in 3:sim.days.diary.record(sim,"玩雪",[0,1],"第%d次一起玩雪。"%n)
	check(habits._choose(sim,0,1)==1 and habits._choose(sim,0,-1)==2,"近期偏爱玩雪时夜间仍会提议出门")
	check(habits.profile(sim,0).favorite=="玩雪","天气没有改写历史兴趣")
	fresh()
	sim.minutes=727.5
	sim.tree_on=false
	var before:=habits._choose(sim,0,-1)
	sim.days.placed=["lamps"]
	check(habits._choose(sim,0,-1)==0 and before!=0,"星星灯串让 Nobi 想去树边")
	check(sim.days.placed==["lamps"],"兴趣不改变摆设")

func preference_checks()->void:
	for kind in ["厨房","合奏"]:
		fresh()
		for date in [25,26,27]:
			sim.date=date
			sim.days.diary.record(sim,kind,[2,1],"一起完成了第%d次活动。"%date)
			sim.days.diary.record(sim,kind,[2,1],"一起完成了第%d次活动。"%date)
		check(habits.memory[2].size()==3 and habits.memory[0].is_empty(),"按参与者去重 "+kind)
		check(habits.profile(sim,2).favorite==kind,"心情显示近期偏好 "+kind)
		sim.schedule(2)
		check(habits.invite.get("index",-1)==(2 if kind=="厨房" else 3),"同一个伙伴提议不同活动 "+kind)
		var other:="合奏" if kind=="厨房" else "厨房"
		for date in [28,29,30,31]:
			sim.date=date
			sim.days.diary.record(sim,other,[2],"最近又喜欢上了"+other)
		check(habits.profile(sim,2).favorite==other,"兴趣可转变 "+other)
		sim.month=2
		sim.year=2027
		sim.date=1
		step(1)
		check(habits.memory[2].is_empty(),"久别后旧兴趣淡出")
		check(habits.count<=1,"久别不积压邀约")

func save_checks()->void:
	fresh()
	sim.schedule(2)
	check(not habits.invite.is_empty(),"收到邀请")
	if habits.invite.is_empty():return
	var id:int=habits.invite.id
	var lead:int=habits.invite.lead
	var mate:int=habits.invite.mate
	check(habits.respond(sim,"later",id) and not habits.can_accept(sim),"稍后保留原邀请")
	check(sim.save_at(Save) and sim.read_at(Save),"稍后存档可读")
	habits=sim.days.habits
	check(habits.invite.get("id",-1)==id and not habits.can_accept(sim),"重读不重复推送")
	step(252)
	check(habits.can_accept(sim) and not habits.respond(sim,"accept",id+1),"稍后同一邀请可接，旧按钮失效")
	check(habits.respond(sim,"accept",id) and not habits.respond(sim,"accept",id),"只接受一次")
	step(2)
	check(sim.save_at(Save) and sim.read_at(Save),"在途存档可读")
	habits=sim.days.habits
	check(wait_for_action(id),"继续同行并开始活动")
	check(sim.save_at(Save) and sim.read_at(Save),"演出中保存重读")
	habits=sim.days.habits
	finish_action(id)
	var page:Dictionary=sim.days.diary.pages.get(Diary.day(sim),{})
	check(not page.is_empty() and page.lines.size()==1 and page.lines[0].who==[lead,mate],"两人共同完成后入册一次")
	check(sim.save_at(Save) and sim.read_at(Save),"完成后重读")
	habits=sim.days.habits
	step(10)
	check(sim.days.diary.pages[Diary.day(sim)].lines.size()==1,"读档不重发")
	var current:=habits.save()
	for field in ["memory","recent","count","serial","day","next_offer","invite","runs"]:
		var bad:=current.duplicate(true)
		bad[field]=null
		check(not habits.restore(bad) and habits.save()==current,"损坏字段回滚 "+field)
	var legacy:Dictionary=sim.days.save()
	legacy.erase("habits")
	var old:=sim.Days.new()
	check(old.restore(legacy) and old.habits.save().is_empty() and old.diary.save()==sim.days.diary.save(),"老档保留日记，不捏造偏好")
	fresh()
	sim.schedule(1)
	var pending:int=habits.invite.id
	var partner:int=habits.invite.mate
	check(habits.respond(sim,"accept",pending),"测试主动中断")
	sim.clear(partner)
	sim.queue(partner,1,Vector2(5.3,5.5),"自己去客厅")
	step(1)
	check(not habits.runs.has(1) and sim.people[1].tasks.is_empty(),"伙伴接手后收起同行任务")
	check(sim.people[partner].tasks[0].label=="自己去客厅" and sim.days.diary.pages.is_empty(),"保留玩家任务，中断不入册")
	fresh()
	sim.schedule(1)
	var held:int=habits.invite.id
	check(habits.respond(sim,"accept",held),"待办追加中断")
	sim.queue(1,1,Vector2(5.3,5.5),"下一件事")
	step(1)
	check(sim.people[1].tasks.size()==1 and sim.people[1].tasks[0].label=="下一件事","保留后续指令")
	check(sim.days.diary.pages.is_empty(),"追加任务中止不记账")
	fresh()
	sim.schedule(1)
	var selected_id:int=habits.invite.id
	check(habits.respond(sim,"accept",selected_id),"换领队中止")
	sim.select(1)
	step(1)
	check(not habits.runs.has(1) and sim.people[1].tasks.is_empty(),"切回发起人接手控制")
	check(sim.days.diary.pages.is_empty(),"接手不记共同完成")
	fresh()
	sim.schedule(1)
	var expired:int=habits.invite.id
	sim.time+=Habits.OFFER_TIME
	step(1)
	check(not habits.respond(sim,"accept",expired) and habits.invite.is_empty(),"超时不补发或执行")
	fresh()
	sim.schedule(1)
	var pending_id:int=habits.invite.id
	check(habits.respond(sim,"accept",pending_id),"跨日中止")
	sim.minutes=1439.99
	step(1)
	check(not habits.runs.has(1) and sim.days.diary.pages.is_empty(),"跨日不补发上日邀约")

func timing_checks()->void:
	# 新节奏验收：06:30/11:30/16:30 三窗、稍后与婉拒节奏、三次用尽、跨日重置、合奏保留、四格旧档。
	fresh()
	sim.minutes=380.
	sim.schedule(0)
	check(habits.invite.is_empty(),"06:30 之前不发生邀约")
	if not habits.runs.is_empty():
		for row:Dictionary in habits.runs.values():
			finish_action(int(row.id))
	fresh()
	sim.minutes=391.
	sim.schedule(0)
	check(not habits.invite.is_empty(),"06:30 后第一窗口发出邀约")
	if habits.invite.is_empty():
		return
	var first:Dictionary=habits.invite
	var first_combo:String="%d/%d/%d"%[int(first.lead),int(first.mate),int(first.index)]
	var issued_start:float=float(first.start)
	check(int(habits.count)==1,"第一窗口计入一次")
	check(habits.respond(sim,"later",int(first.id)),"可以稍后")
	check(habits.invite.get("id",-1)==int(first.id) and int(habits.count)==1,"稍后保留同一邀请不占名额")
	var deferred:float=float(habits.invite.start)
	check(deferred>issued_start,"稍后确实推迟")
	sim.time=deferred-1.
	check(not habits.can_accept(sim),"推迟期间不可接受")
	sim.time=deferred
	check(habits.can_accept(sim),"推迟到点可接受")
	check(habits.respond(sim,"accept",int(first.id)),"稍后邀请可接受")
	check(wait_for_action(int(first.id)),"稍后接受照常同行")
	finish_action(int(first.id))
	sim.minutes=691.
	sim.time=maxf(sim.time,float(habits.next_offer))
	for i in 5:sim.people[i].next_idle=sim.time-1.
	sim.schedule(0)
	check(not habits.invite.is_empty() and int(habits.count)==2,"11:30 冷却后第二窗口发出邀约")
	if not habits.invite.is_empty():
		var second:Dictionary=habits.invite
		var second_combo:String="%d/%d/%d"%[int(second.lead),int(second.mate),int(second.index)]
		check(second_combo!=first_combo,"同一天两个窗口组合不重复")
		var before_count:int=int(habits.count)
		check(habits.respond(sim,"decline",int(second.id)),"第二窗口可以婉拒")
		check(int(habits.count)==before_count,"婉拒不占名额")
		var quiet_until:float=float(habits.next_offer)
		var spam:=false
		for frame in 900:
			for i in 5:sim.people[i].next_idle=sim.time-1.
			step(1)
			if not habits.invite.is_empty() and sim.time<quiet_until:
				spam=true
				break
		check(not spam,"婉拒冷却期内不刷出新邀请")
		sim.minutes=991.
		sim.time=maxf(sim.time,quiet_until)
		for i in 5:sim.clear(i)
		step(2)
		for i in 5:sim.people[i].next_idle=sim.time-1.
		sim.schedule(0)
		if habits.invite.is_empty():
			step(120)
		check(not habits.invite.is_empty() and int(habits.count)==3,"16:30 后第三窗口发出邀约")
		if not habits.invite.is_empty():
			check(habits.respond(sim,"decline",int(habits.invite.id)),"第三窗口可以婉拒")
		sim.time+=float(Habits.OFFER_TIME)+130.
		for i in 5:sim.people[i].next_idle=sim.time-1.
		step(240)
		check(habits.invite.is_empty() and int(habits.count)==3,"三次用尽当天不再发邀约")
	fresh()
	sim.minutes=1430.
	sim.schedule(0)
	check(not habits.invite.is_empty(),"傍晚窗口发出邀约")
	if not habits.invite.is_empty():
		var issued_day:int=int(habits.day)
		var old_ids:={}
		old_ids[int(habits.invite.id)]=true
		for row:Dictionary in habits.runs.values():
			old_ids[int(row.id)]=true
		sim.minutes=1439.99
		step(30)
		check(int(habits.day)!=issued_day,"深夜自然跨日")
		check(habits.invite.is_empty() and int(habits.count)==0,"跨日清空邀请并重置三次名额")
		var stale:=0
		for row:Dictionary in habits.runs.values():
			if int(row.day)!=int(habits.day) or old_ids.has(int(row.id)):
				stale+=1
		check(stale==0,"跨日不残留旧日行动，新日独处可照常开始")
		for row:Dictionary in habits.runs.values():
			finish_action(int(row.id))
	fresh()
	sim.minutes=700.
	var party:Array=sim.days.duet.PARTY
	sim.days.duet.remember(sim,int(party[0]),int(party[1]),"双鼓舞台",1,0,false)
	for i in 5:
		if i not in party:
			sim.people[i].next_idle=sim.time-1.
	var blocked:=false
	for frame in 700:
		step(1)
		if not habits.invite.is_empty():
			if int(habits.invite.lead) in party or int(habits.invite.mate) in party:
				blocked=true
			break
	check(not blocked,"合奏候场的家庭同伴不被日常邀约占用")
	if not habits.invite.is_empty():
		check(int(habits.invite.lead) not in party and int(habits.invite.mate) not in party,"邀约双方都在合奏之外")
		if habits.can_accept(sim):
			habits.respond(sim,"decline",int(habits.invite.id))
	fresh()
	for n in 5:
		habits._note_choice(1,int(Choices.FAVORITE[1]),0)
	for n in 3:
		habits._note_choice(1,-1,2)
	var pairs:=0
	var solos:=0
	for row:Dictionary in habits.recent[1]:
		if int(row.mate)>=0:
			pairs+=1
		else:
			solos+=1
	check(pairs==2 and solos==2,"四格旧记录保留两次结伴与两次独处")


func week()->void:
	fresh()
	sim.date=29
	sim.minutes=720.
	var solo:=[{}, {}, {}, {}, {}]
	var invited:=[0,0,0,0,0]
	var total:=0
	var repeats:=0
	var repeated_proposals:=0
	var proposal_keys:={}
	var daily_repeats:=0
	var stopped:=0
	var declined:=0
	var total_completed:=0
	var last:=""
	var seen:={}
	var purse:Dictionary=sim.days.purse.save()
	var bag:Dictionary=sim.bag.dump()
	var day_start:=-1
	for day_index in 7:
		var today:=Diary.day(sim)
		var offers:=0
		var completed:=0
		var before:=stopped
		var today_keys:={}
		var today_repeats:=0
		sim.select((day_index+1)%5)
		for frame in 12500:
			step(1)
			if Diary.day(sim)!=today:break
			if not habits.invite.is_empty() and not seen.has(habits.invite.id):
				var invite:Dictionary=habits.invite
				seen[invite.id]=true
				var key:String="%d/%d/%d"%[invite.lead,invite.mate,invite.index]
				if last==key:repeats+=1
				if proposal_keys.has(key):repeated_proposals+=1
				if today_keys.has(key):today_repeats+=1
				proposal_keys[key]=true
				today_keys[key]=true
				last=key
				offers+=1
				total+=1
				invited[invite.lead]+=1
				if total%5==0:
					habits.respond(sim,"decline")
					declined+=1
				else:
					check(habits.respond(sim,"accept"),"七天接受邀请 "+key)
					if total%4==0:
						habits.cancel(sim,invite.id)
						stopped+=1
			for row in habits.runs.values():
				if row.mate<0 and row.elapsed>.5:solo[row.lead][row.index]=true
		var page:Dictionary=sim.days.diary.pages.get(today,{})
		if not page.is_empty():completed=page.lines.size()
		total_completed+=completed
		daily_repeats+=today_repeats
		print("DAY ",today," offers=",offers," complete=",completed," repeated=",today_repeats," interrupted=",stopped-before)
		check(offers<=Habits.MAX_OFFERS and offers>0,"每日邀请数量 "+str(today))
		check(completed<=offers and completed>0,"完成共同活动 "+str(today))
		check(day_start!=today,"自然跨日")
		day_start=today
		check(sim.days.purse.save()==purse and sim.bag.dump()==bag and sim.days.placed.is_empty(),"无消费与家具变化")
		check(sim.teams==[[0],[1],[2],[3],[4]],"保留编队")
		check(sim.save_at(Save) and sim.read_at(Save),"每日重启 "+str(today))
		habits=sim.days.habits
	var missing:=total-total_completed-stopped-declined
	print("WEEK offers=",total," complete=",total_completed," declined=",declined," consecutive=",repeats," same_day=",daily_repeats," repeated_in_week=",repeated_proposals," interrupted=",stopped," missing=",missing," lead=",invited," solo=",solo)
	check(missing==0,"已接受的邀约都能完成或明确中止")
	for i in 5:check(solo[i].size()>=2,"每只至少两种自主活动 "+str(i))
	check(repeats==0,"连续两次没有重复的邀请")
	check(daily_repeats==0,"同一天没有相同发起者、搭档和活动的重复邀请")

func run()->void:
	var district:Node=load("res://snow_street/district.scn").instantiate()
	paths=district.get_meta("paths")
	district.free()
	guard_checks()
	selection_checks()
	weather_checks()
	preference_checks()
	save_checks()
	timing_checks()
	week()
	print("SNOW_FRIEND_HABITS checks=",checks," failures=",failed)
	quit(1 if failed else 0)
