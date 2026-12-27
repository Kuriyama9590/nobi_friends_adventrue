extends SceneTree
## 真实生活时钟、日记和磁盘读档。测试只在隔离 APPDATA 中运行。
const Sim=preload("res://snow_street/life_state.gd")
const Bonds=preload("res://snow_street/family_bonds.gd")
const Menu=preload("res://snow_street/family_bonds_menu.gd")
const Diary=preload("res://snow_street/family_diary.gd")
const FILE:="user://family_bonds_test.cfg"
const Gestures=preload("res://snow_street/family_bonds_gestures.gd")
const Yard=preload("res://snow_street/snow_yard.gd")
const Life=preload("res://snow_street/life.tscn")
var checks:=0
var failed:=0
var paths:Array
var sim
var bonds:Bonds
var game:Node

func _initialize()->void:
	var ud:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not ud.contains("builds/verify/glm-days/bonds/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",what)

func fresh()->void:
	sim=Sim.new(paths)
	bonds=sim.days.bonds
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.date=31
	sim.minutes=740.
	sim.select(0)
	for i in 5:
		var actor:Dictionary=sim.people[i]
		actor.zone=1
		actor.p=Vector2(5.52+.81*i,4.62)
		actor.auto=true
		actor.next_idle=sim.time+300.
		actor.look=12

func step(frames:int)->void:
	for n in frames:sim.update(.12,Vector2.ZERO,true)

func tomorrow()->void:
	sim.minutes=1439.99
	step(1)

func save_load()->void:
	check(sim.save_at(FILE) and sim.read_at(FILE),"隔离档往返")
	bonds=sim.days.bonds

func pair_tests()->void:
	var names:=["厨房","生活邀约","击掌","送礼","玩雪","气垫球","野餐","玩水","找小熊","合奏"]
	for pair in Menu.PAIRS:
		var a:int=pair[0]
		var b:int=pair[1]
		for viewer in pair:
			fresh()
			sim.select(viewer)
			sim.people[a].p=Vector2(5.64,4.56)
			sim.people[b].p=Vector2(6.93,4.65)
			var kind:String=names[Menu.PAIRS.find(pair)]
			var detail:String="这对伙伴的共同经历 "+str(pair)
			sim.days.diary.record(sim,kind,[b,a],detail)
			sim.days.diary.record(sim,kind,[b,a],detail)
			check(bonds.events.size()==1 and bonds.history(a,b)==bonds.history(b,a),"同一对、原顺序与去重 "+str(pair))
			for other in Menu.PAIRS:
				if other!=pair:check(bonds.history(other[0],other[1]).is_empty(),"非参与者无记录 "+str(other))
			if bonds.events.is_empty():continue
			var entry:Dictionary=bonds.events[0]
			check(entry.who==[b,a] and entry.date==20261231 and entry.detail==detail,"参与名单与原文 "+str(pair))
			step(16)
			check(bonds.invite.is_empty(),"当天不重播 "+str(pair))
			tomorrow()
			step(12)
			if kind=="合奏":
				check(bonds.invite.is_empty(),"双鼓搭档由原合奏系统邀请")
				continue
			check(not bonds.invite.is_empty() and bonds.invite.mate==viewer and bonds.invite.lead!=viewer,"互换发起者 "+str([pair,viewer]))
			if bonds.invite.is_empty():continue
			var id:int=bonds.invite.event
			check(bonds.swap(sim,id) and bonds.invite.lead==viewer,"玩家可反过来先开口")
			check(bonds.respond(sim,"accept",id) and not bonds.respond(sim,"accept",id),"一次接拍")
			step(65)
			check(bonds.action.is_empty() and bonds.invite.is_empty() and bonds.replies.size()==1,"回忆动作结束")
			check(bonds.replies[0].date==20270101 and bonds.replies[0].lead==viewer,"记下发起者与回看日期")
			check(sim.days.diary.pages[20270101].lines.size()==1,"只写一条回忆日记")
			check(sim.days.diary.pages[20270101].lines[0].who==[viewer,bonds.replies[0].mate],"只记录这次两只")
			step(30)
			check(bonds.invite.is_empty(),"不递归邀约")

func source_tests()->void:
	fresh()
	sim.days.diary.record(sim,"送礼",[0],"单人没有共同记忆")
	sim.days.diary.record(sim,"厨房",[1,1],"重复角色")
	check(bonds.events.is_empty(),"忽略单人和错误名单")
	sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],"五只在前院堆雪人。")
	check(bonds.events.size()==1,"多人事件只存一份")
	for pair in Menu.PAIRS:
		check(bonds.history(pair[0],pair[1]).size()==1,"五只共享的十对 "+str(pair))
	sim.days.diary.record(sim,"菜园",[0,2,4],"一起收胡萝卜。")
	check(bonds.history(0,2).size()==2 and bonds.history(2,4).size()==2 and bonds.history(0,4).size()==2,"三只只形成三对")
	check(bonds.history(0,1).size()==1 and bonds.history(1,3).size()==1,"旁观没有菜园细节")
	check(not bonds.photo(sim,"12",31),"照片未保存不记")
	sim.days.add_print("12","河边",false)
	sim.days.diary.add_photo(sim,"12")
	check(not bonds.photo(sim,"12",1),"单人照不记共同经历")
	check(bonds.photo(sim,"12",5) and not bonds.photo(sim,"12",5),"合影按实际入镜名单且只记一次")
	check(bonds.events.back().photo=="12" and bonds.events.back().who==[0,2],"照片绑定实际编号")
	bonds.meal(sim,[2,4],"胡萝卜浓汤")
	check(bonds.events.back().who==[2,4] and bonds.events.back().kind=="围桌","桌边只有真实食客")
	var before:=bonds.save()
	save_load()
	check(bonds.save()==before,"保留照片、多人名单与事件日期")
	var bad:Dictionary=before.duplicate(true)
	bad.events[0].who=[0,0]
	check(not bonds.restore(bad) and bonds.save()==before,"损坏参与名单不覆盖")
	for field in ["id","date","time","who","kind","detail","photo"]:
		bad=before.duplicate(true)
		bad.events[0][field]=null
		check(not bonds.restore(bad) and bonds.save()==before,"拒绝坏事件 "+field)
	var old:Dictionary=sim.days.save()
	old.erase("bonds")
	var clean=sim.Days.new()
	check(clean.restore(old) and clean.bonds.events.is_empty() and clean.diary.save()==sim.days.diary.save(),"旧档不补造共同经历")
	fresh()
	sim.sleep_together()
	for frame in 800:
		step(1)
		if sim.people.all(func(a):return a.busy=="睡觉"):break
	check(bonds.events.size()==1 and bonds.events[0].kind=="睡前" and bonds.events[0].who==[0,1,2,3,4],"五只到齐才记睡前")
	step(15)
	save_load()
	step(4)
	check(bonds.events.size()==1,"重进睡前不重复记录")
	fresh()
	sim.sleep_together()
	sim.clear(4)
	step(150)
	check(bonds.events.is_empty(),"中止上床不写共同经历")
	fresh()
	sim.select(4)
	for who in [2,4]:
		sim.people[who].zone=4
		sim.people[who].p=Vector2(-60.5, -64.1+float(who-2)*.5)
	check(not bonds.bear_won(sim,1),"同处机台不能推断共同找熊")
	bonds.bear_party(sim,[4,2])
	check(not bonds.bear_won(sim,0) and bonds.events.is_empty(),"抓到其他玩偶不写找熊")
	check(bonds.bear_won(sim,1) and not bonds.bear_won(sim,1),"同行抓到蜂蜜熊仅记录一次")
	check(bonds.history(4,2).size()==1 and bonds.history(4,2)[0].who==[4,2],"找熊发起者在前")
	bonds.bear_party(sim,[4,2])
	bonds.bear_party(sim,[])
	check(not bonds.bear_won(sim,1),"普通进店清除旧同行关系")

func state_checks()->void:
	fresh()
	sim.days.diary.record(sim,"厨房",[0,1],"一人拿碗，一人盛汤。")
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty(),"次日闲下来才邀请")
	if bonds.invite.is_empty():return
	var id:int=bonds.invite.event
	check(bonds.respond(sim,"later",id) and not bonds.can_accept(sim),"暂缓")
	save_load()
	check(bonds.invite.event==id and bonds.action.is_empty(),"重进保留纸条，不重播开场")
	step(252)
	check(bonds.can_accept(sim) and not bonds.respond(sim,"accept",id+1),"到时可接受，旧按钮失效")
	check(bonds.respond(sim,"accept",id),"接下邀请")
	step(5)
	var elapsed:float=bonds.elapsed
	save_load()
	check(bonds.action.get("accepted",false) and bonds.elapsed==elapsed and not bonds.respond(sim,"accept",id),"重读接着上次动作，不重复接受")
	var playing:=bonds.save()
	var corrupted:=playing.duplicate(true)
	corrupted.playing.elapsed=88.
	check(not bonds.restore(corrupted) and bonds.save()==playing,"非法回放进度不覆盖当前档")
	sim.queue(0,1,Vector2(6.,4.5),"玩家指令")
	step(1)
	check(bonds.replies.back().answer=="cancel" and bonds.action.is_empty(),"玩家指令打断动作")
	check(sim.people[0].tasks[0].label=="玩家指令" and not sim.days.diary.pages.has(20270101),"不清行程、不补完成")
	fresh()
	sim.days.diary.record(sim,"找小熊",[4,2],"找到了蜂蜜熊。")
	sim.people[4].p=Vector2(5.3,4.6)
	sim.people[2].p=Vector2(6.5,4.6)
	sim.days.habits.invite={"lead":2,"mate":4,"start":sim.time}
	bonds.update(sim,2.)
	check(bonds.invite.is_empty(),"生活邀约在前")
	sim.days.habits.invite.clear()
	sim.days.duet.state="invited"
	bonds.update(sim,2.)
	check(bonds.invite.is_empty(),"合奏在前")
	sim.days.duet.state=""
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty() and bonds.respond(sim,"decline"),"婉拒后收起")
	step(50)
	check(bonds.invite.is_empty() and bonds.replies.size()==1,"当日不再问")
	save_load()
	check(bonds.replies.size()==1 and bonds.replies[0].answer=="decline","保存婉拒")
	fresh()
	sim.days.diary.record(sim,"做饭",[0,1],"在厨房做了晚饭。")
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty(),"普通回忆先发出")
	sim.days.habits.invite={"lead":2,"mate":4,"start":sim.time,"index":0,"id":1}
	bonds.update(sim,.1)
	check(bonds.invite.is_empty() and bonds.action.is_empty() and not sim.days.habits.invite.is_empty(),"生活邀约出现后收起回忆纸条")
	check(bonds.replies.is_empty(),"让出优先级不算婉拒")


func snow_detail(day:int)->String:
	# 与 snow_yard.gd _diary_line 同一格式：真实围巾/帽子/表情词，举着树枝。
	var scarf:String=Yard.SCARVES[day%4]
	var hat:String=["没戴帽子，头顶落了点雪","戴着一顶绒线帽","顶着一对小鹿角","头顶放了个小橘子","扣着一只小黄桶"][day%5]
	var face:String=["眯着眼睛笑","睁着圆圆的眼睛","朝我们眨了一下眼"][day%3]
	return "五只一起在前院堆了个雪人。它围着%s围巾，%s。它%s，举着树枝跟我们打招呼。"%[scarf,hat,face]

func real_dialogue_checks()->void:
	var snow0:=snow_detail(0)
	var snow1:=snow_detail(1)
	var snow2:=snow_detail(2)
	var snow3:=snow_detail(3)
	var snow4:=snow_detail(4)
	check(Gestures.line({"kind":"玩雪","detail":snow0,"who":[0,1,2,3,4]},0,1)=="它在门口等我们呢。你猜它先跟谁打招呼？","Nobi 素雪人")
	check(Gestures.line({"kind":"玩雪","detail":snow3,"who":[0,1,2,3,4]},0,1)=="我可没馋。我就是想知道，它头顶的橘子甜不甜。","Nobi 小橘子对话")
	check(Gestures.line({"kind":"玩雪","detail":snow4,"who":[0,1,2,3,4]},0,1)=="小黄桶戴得那么神气，我也想试一下。","Nobi 小黄桶对话")
	check(Gestures.line({"kind":"玩雪","detail":snow0,"who":[0,1,2,3,4]},1,0)=="我还记得那条莓果红围巾。闭上眼，我也能认出它。","Bobo 围巾对话")
	check(Gestures.line({"kind":"玩雪","detail":snow1,"who":[0,1,2,3,4]},1,0)=="我还记得那条松针绿围巾。闭上眼，我也能认出它。","Bobo 换色围巾")
	check(Gestures.line({"kind":"玩雪","detail":snow0,"who":[0,1,2,3,4]},2,0)=="没给它戴帽子，雪就自己落上去了。真像故事的开头。","Bibi 裸头对话")
	check(Gestures.line({"kind":"玩雪","detail":snow2,"who":[0,1,2,3,4]},2,0)=="我想到一个故事。小雪人长了鹿角，想去森林里找谁呢？","Bibi 鹿角对话")
	check(Gestures.line({"kind":"玩雪","detail":snow2,"who":[0,1,2,3,4]},3,2)=="它先眨眼啦！这次算我赢了吧？","Banban 眨眼对话")
	check(Gestures.line({"kind":"玩雪","detail":snow0,"who":[0,1,2,3,4]},3,2)=="我都还没讲笑话，它就笑了！","Banban 笑脸对话")
	check(Gestures.line({"kind":"玩雪","detail":snow1,"who":[0,1,2,3,4]},4,0)=="它的鼻子和我，谁更像胡萝卜？只许想一秒！","Yesbi 胡萝卜对话")
	check(Gestures.line({"kind":"玩雪","detail":"在雪地里打了一场雪仗。","who":[0,1]},1,0)=="你头上是不是又落了雪？让我看看。","非雪人日记降级")
	check(Gestures.line({"kind":"玩雪","detail":"五只一起在前院堆了个雪人。","who":[0,1]},1,0)=="堆好以后，我也想站在它旁边等大家回家。","无围巾旧档降级")
	var dish:={"kind":"厨房","detail":"做了草莓奶油蛋糕，先放在料理台上。","who":[0,1]}
	check(Gestures.line(dish,0,1)=="一想到咱们做的草莓奶油蛋糕，我又饿啦。你呢？","Nobi Bobo 合做菜名 0→1")
	check(Gestures.line(dish,1,0)=="下次再做草莓奶油蛋糕，第一口留给你。","Nobi Bobo 合做菜名 1→0")
	var dark:={"kind":"厨房","detail":"做了黑暗料理，锅里咕嘟咕嘟冒起怪泡。","who":[0,4]}
	check(Gestures.line(dark,4,0)=="我想到一个小窍门。下回先闻闻，再决定要不要尝。","Yesbi 黑暗料理")
	check(Gestures.line(dark,0,4)=="那锅咕嘟咕嘟的声音，你还学得来吗？","Nobi 黑暗料理")
	var gift:={"kind":"手工","detail":"把「手工相框 1号」送给了Bobo。","who":[0,1]}
	check(Gestures.line(gift,0,1)=="你还记得我送你的那一件吗？","赠送方向 送出方先开口")
	check(Gestures.line(gift,1,0)=="你送我的那一件，我一眼就认得出来。","赠送方向 收礼方先开口")
	var gift2:={"kind":"手工","detail":"把「手工相框 2号」送给了Nobi。","who":[1,0]}
	check(Gestures.line(gift2,1,0)=="你还记得我送你的那一件吗？","反向赠送 送出方")
	check(Gestures.line(gift2,0,1)=="你送我的那一件，我一眼就认得出来。","反向赠送 收礼方")
	check(Gestures.line({"kind":"手工","detail":"做了「手工相框 1号」。","who":[0,1]},0,1)=="往这边靠一靠，像那天一样。","非赠送手工回通用语")

func daily10_checks()->void:
	fresh()
	for i in 5:
		sim.people[i].p=Vector2(5.3+.6*float(i),4.62)
	var leads:={}
	var last_pair:=""
	var ids:={}
	var pairs:={}
	var day_log:Array=[]
	for day in range(1,11):
		sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],snow_detail(day))
		var newest:int=int(bonds.serial)
		tomorrow()
		step(12)
		check(not bonds.invite.is_empty(),"第 %d 天发出五人回忆邀约"%day)
		if bonds.invite.is_empty():return
		check(int(bonds.invite.event)==newest,"第 %d 天回顾前一天的雪人"%day)
		check(not ids.has(int(bonds.invite.event)),"十次对应不重 %d"%day)
		ids[int(bonds.invite.event)]=true
		check(bonds.replies.size()==day-1,"第 %d 天此前恰 %d 条回应"%[day,day-1])
		var source:Dictionary=bonds.event(int(bonds.invite.event))
		check(source.who==[0,1,2,3,4] and source.kind=="玩雪","第 %d 天五人雪人名单"%day)
		check(sim.people.all(func(a):return a.zone==1 and String(a.busy)==""),"第 %d 天五只都在场"%day)
		check(bonds.can_accept(sim),"第 %d 天都能接受"%day)
		var lead:int=int(bonds.invite.lead)
		var mate:int=int(bonds.invite.mate)
		check(lead!=sim.selected and lead!=mate,"第 %d 天由伙伴先开口"%day)
		leads[lead]=true
		var pair:=bonds.key(lead,mate)
		pairs[pair]=true
		day_log.append("day=%d lead=%d mate=%d pair=%s"%[day,lead,mate,pair])
		if last_pair!="":
			check(pair!=last_pair,"相邻两天不重复同一对 %d"%day)
		last_pair=pair
		check(bonds.respond(sim,"accept",int(bonds.invite.event)),"第 %d 天接下"%day)
		step(65)
		check(bonds.replies.size()==day and String(bonds.replies.back().answer)=="accept","第 %d 天回应接受"%day)
		check(bonds.invite.is_empty() and bonds.action.is_empty(),"第 %d 天完成即收"%day)
		var lines:Array=sim.days.diary.pages.get(int(bonds.replies.back().date),{}).get("lines",[])
		var memo:=lines.filter(func(l):return String(l["kind"])=="共同回忆")
		check(memo.size()==1 and memo[0]["who"]==[lead,mate],"第 %d 天回忆日记只记两只"%day)
	check(bonds.replies.size()==10,"连续十天各一件")
	check(ids.size()==10,"十件事件互不重复")
	check(leads.size()>=3,"换人发起 实际发起者="+str(leads.keys()))
	check(pairs.size()==10,"整段正好 10 个不同配对 keys 实际="+str(pairs.keys()))
	for row in day_log:
		print("DAILY10_LOG ",row)

func fairness_checks()->void:
	# A. 婉拒：当天不捏造共同回忆，次日换一对公平继续。
	fresh()
	sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],snow_detail(0))
	var newest:int=int(bonds.serial)
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty() and int(bonds.invite.event)==newest,"婉拒场景邀约对应刚写的雪人日记")
	if bonds.invite.is_empty():return
	var id0:int=int(bonds.invite.event)
	var pair0:=bonds.key(int(bonds.invite.lead),int(bonds.invite.mate))
	check(bonds.respond(sim,"decline",id0),"婉拒操作成功")
	check(not bonds.replies.is_empty() and String(bonds.replies.back().answer)=="decline","婉拒入账")
	check(bonds.invite.is_empty() and bonds.action.is_empty(),"婉拒后无残留动作")
	var lines:Array=sim.days.diary.pages.get(Diary.day(sim),{}).get("lines",[])
	var memo:=lines.filter(func(l):return String(l["kind"])=="共同回忆")
	check(memo.is_empty(),"婉拒当天不记共同回忆")
	sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],snow_detail(1))
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty(),"婉拒次日仍发邀约")
	if bonds.invite.is_empty():return
	var pair1:=bonds.key(int(bonds.invite.lead),int(bonds.invite.mate))
	check(pair1!=pair0,"婉拒后换一对开口 %s→%s"%[pair0,pair1])
	# B. 稍后：同一邀约保留，到点仍能接受，见闻仍来自原事件。
	fresh()
	sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],snow_detail(0))
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty(),"稍后场景发出邀约")
	if bonds.invite.is_empty():return
	var idl:int=int(bonds.invite.event)
	check(bonds.respond(sim,"later",idl),"稍后操作成功")
	check(not bonds.invite.is_empty() and int(bonds.invite.event)==idl,"稍后保留同一邀约")
	check(absf(float(bonds.invite.ready)-(sim.time+30.))<.001,"稍后从当前时刻推 30 分钟")
	var guard:int=0
	while not bonds.invite.is_empty() and sim.time<float(bonds.invite.ready) and guard<420:
		sim.update(.12,Vector2.ZERO,true)
		guard+=1
	check(bonds.can_accept(sim),"稍后到点能接受")
	check(bonds.respond(sim,"accept",idl),"稍后接受成功")
	step(65)
	check(not bonds.replies.is_empty() and String(bonds.replies.back().answer)=="accept","稍后最终接受入账")
	# C. 交换：互换发起人后按互换两人记账。
	fresh()
	sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],snow_detail(0))
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty(),"交换场景发出邀约")
	if bonds.invite.is_empty():return
	var ids:int=int(bonds.invite.event)
	var lead0:int=int(bonds.invite.lead)
	var mate0:int=int(bonds.invite.mate)
	check(bonds.swap(sim,ids),"交换发起人成功")
	check(int(bonds.invite.lead)==mate0 and int(bonds.invite.mate)==lead0,"交换后主客互换 %d/%d→%d/%d"%[lead0,mate0,int(bonds.invite.lead),int(bonds.invite.mate)])
	check(bonds.respond(sim,"accept",ids),"交换后接受成功")
	step(65)
	var reply:Dictionary=bonds.replies.back()
	check(String(reply.answer)=="accept" and int(reply.lead)==mate0 and int(reply.mate)==lead0,"回应记录交换后顺序")
	var lines2:Array=sim.days.diary.pages.get(int(reply.date),{}).get("lines",[])
	var memo2:=lines2.filter(func(l):return String(l["kind"])=="共同回忆")
	check(memo2.size()==1 and memo2[0]["who"]==[mate0,lead0],"交换后回忆日记记互换两人")

func extra_state_checks()->void:
	fresh()
	sim.days.diary.record(sim,"围桌",[0,1],"围坐在一起，分着吃了胡萝卜浓汤。")
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty(),"错日组发出纸条")
	var stale:int=int(bonds.invite.event)
	tomorrow()
	step(2)
	check(bonds.invite.is_empty(),"错日跨天作废纸条")
	check(not bonds.respond(sim,"accept",stale),"旧纸条不能再接")
	fresh()
	sim.days.diary.record(sim,"围桌",[0,1],"围坐在一起，分着吃了奶油炖菜。")
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty(),"旧档组发出纸条")
	save_load()
	tomorrow()
	step(2)
	check(bonds.invite.is_empty() and bonds.replies.is_empty(),"读回旧档跨日不补回应")
	fresh()
	sim.days.diary.record(sim,"击掌",[0,1],"早上击了个掌。")
	sim.days.diary.record(sim,"玩水",[0,2],"夏天泼了一场水。")
	tomorrow()
	step(12)
	var first:int=int(bonds.invite.event)
	check(bonds.respond(sim,"accept",first),"接受第一件")
	bonds.cancel(sim)
	check(String(bonds.replies.back().answer)=="cancel" and bonds.action.is_empty(),"主动取消")
	step(30)
	check(bonds.invite.is_empty(),"取消当日不再邀")
	tomorrow()
	step(12)
	check(not bonds.invite.is_empty() and int(bonds.invite.event)!=first,"取消后次日改提另一件")
	var second:int=int(bonds.invite.event)
	check(bonds.respond(sim,"decline",second),"婉拒第二件")
	tomorrow()
	step(12)
	check(bonds.invite.is_empty(),"全部回应过后无新邀")
	check(bonds.replies.size()==2 and String(bonds.replies[0].answer)=="cancel" and String(bonds.replies[1].answer)=="decline","回应各归各档")
	check(int(bonds.replies[0].event)==first and int(bonds.replies[1].event)==second,"回应不串事件")
	var any_memo:=false
	for key in sim.days.diary.pages:
		for line in sim.days.diary.pages[key]["lines"]:
			if String(line["kind"])=="共同回忆":any_memo=true
	check(not any_memo,"取消与婉拒不写回忆日记")
	fresh()
	sim.days.diary.record(sim,"合奏",[0,1,2,3,4],"一起敲完了《雪夜合奏》（简单）")
	tomorrow()
	step(12)
	if not bonds.invite.is_empty():
		check(bonds.key(int(bonds.invite.lead),int(bonds.invite.mate))!="3:4","五人合奏不抢 Banban Yesbi 原对")
		check(bonds.respond(sim,"decline",int(bonds.invite.event)),"合奏回合婉拒收尾")
	else:
		check(true,"五人合奏本日无可递对")
	tomorrow()
	step(12)
	check(bonds.invite.is_empty() or bonds.key(int(bonds.invite.lead),int(bonds.invite.mate))!="3:4","次日仍不抢原对")

func gesture_checks()->void:
	game=Life.instantiate()
	root.add_child(game)
	for f in 4:
		await process_frame
	if game==null or not is_instance_valid(game) or game.sim==null:
		check(false,"生活场景可启动（手势复核）")
		return
	game.set_process(false)
	game.eve.audio=false
	game.music.enabled=false
	game.chatter.enabled=false
	sim=game.sim
	bonds=sim.days.bonds
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.date=31
	sim.minutes=740.
	sim.select(0)
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=1
		a.p=Vector2(5.3+.6*float(i),4.62)
		a.auto=true
		a.next_idle=sim.time+300.
		a.look=12
	var cases:={"眨了一下眼":"wink","眯着眼睛笑":"beam","睁着圆圆的眼睛":"smile","无树枝旧日记":""}
	var idx:=0
	for face in cases:
		idx+=1
		var want:String=cases[face]
		var detail:String
		if face=="无树枝旧日记":
			detail="五只一起在前院堆了个雪人。它围着莓果红围巾，戴着一顶绒线帽。它朝我们眨了一下眼。"
		else:
			detail="五只一起在前院堆了个雪人。它围着莓果红围巾，没戴帽子，头顶落了点雪。它%s，举着树枝跟我们打招呼。"%face
		sim.days.diary.record(sim,"玩雪",[0,1,2,3,4],detail)
		var newest:int=int(bonds.serial)
		tomorrow()
		step(12)
		check(not bonds.invite.is_empty(),"手势 %d 回合发出邀约"%idx)
		if bonds.invite.is_empty():continue
		check(int(bonds.invite.event)==newest,"手势 %d 回合对应刚写的雪人日记"%idx)
		var id:int=int(bonds.invite.event)
		var source:Dictionary=bonds.event(id)
		check(bonds.respond(sim,"accept",id),"手势 %d 回合接受"%idx)
		var action:Dictionary=bonds.action
		check(action.get("accepted",false),"手势 %d 回合动作进行"%idx)
		var lead:int=int(action.lead)
		var mate:int=int(action.mate)
		var span:float=Gestures.length(source,action)
		check(absf(span-5.22)<.001,"雪人回忆时长兼容 snow 5.22 "+str(span))
		if want!="":
			var lead_frame:Dictionary=Gestures.pair(game,lead,action,source,1.2)
			check(not lead_frame.is_empty() and String(lead_frame.cel)==want,"第 %d 回合领队按 %s 接表情"%[idx,face])
			var mate_frame:Dictionary=Gestures.pair(game,mate,action,source,1.2)
			check(not mate_frame.is_empty() and String(mate_frame.cel)==want,"第 %d 回合搭档晚 0.65 秒接上表情"%[idx])
			check(bool(mate_frame.get("powder",false))==false,"屋里回想雪人不扬雪")
			var early:Dictionary=Gestures.pair(game,lead,action,source,4.5)
			check(not early.is_empty() and String(early.cel)!=want,"第 %d 回合回声窗口外不抢变脸"%(idx))
		else:
			var plain:Dictionary=Gestures.pair(game,mate,action,source,1.9)
			check(not plain.is_empty() and String(plain.cel)=="sleep","无树枝旧日记保持玩雪动作不接表情")
			check(bool(plain.get("powder",false)),"其他玩雪记录照旧扬雪")
		for f in 6:
			sim.update(.12,Vector2.ZERO,true)
		var saved:float=bonds.elapsed
		check(bonds.action.get("accepted",false),"第 %d 回合存档时仍在进行"%idx)
		save_load()
		check(bonds.action.get("accepted",false) and absf(bonds.elapsed-saved)<.001,"读回接着原进度")
		var resume_at:float=1.2 if want!="" else 1.9
		var resumed:Dictionary=Gestures.pair(game,lead,bonds.action,bonds.event(id),resume_at) if want!="" else Gestures.pair(game,mate,bonds.action,bonds.event(id),resume_at)
		if want!="":
			check(not resumed.is_empty() and String(resumed.cel)==want,"旧档读回表情仍按那一次")
		else:
			check(not resumed.is_empty() and String(resumed.cel)=="sleep","旧档读回无树枝仍走原动作")
		step(70)
		check(String(bonds.replies.back().answer)=="accept" and bonds.action.is_empty(),"手势 %d 回合收尾"%idx)
	game.queue_free()
	await process_frame

func run()->void:
	var district:Node=load("res://snow_street/district.scn").instantiate()
	paths=district.get_meta("paths")
	district.free()
	var demo:=Bonds.new()
	check(demo.restore({}) and demo.save().is_empty(),"空档")
	check(Menu.PAIRS.size()==10,"十对组合")
	if not Sim.new(paths).days.save().has("bonds"):
		print("WAIT days.bonds 接线")
		quit(2)
		return
	pair_tests()
	source_tests()
	state_checks()
	real_dialogue_checks()
	daily10_checks()
	fairness_checks()
	extra_state_checks()
	await gesture_checks()
	print("FAMILY_BONDS checks=",checks," failures=",failed)
	quit(1 if failed else 0)
