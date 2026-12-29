extends SceneTree
## 独立于场景和存档路径验证日历、旧票根、避让与回应状态。场景与真实完曲见 snow_duet_round。
const Sim=preload("res://snow_street/life_state.gd")
const Memory=preload("res://snow_street/duet_memory.gd")
const Home=preload("res://snow_street/duet_home.gd")
var checks:=0
var failed:=0
var sim:=Sim.new([])
var memory:=Memory.new()

func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1

func wait_idle()->void:
	for n in 60:memory.update(sim,.1)

func restart()->void:
	var data:=memory.save()
	var copy:=Memory.new()
	check(copy.restore(data) and copy.save()==data,"重载 "+memory.state)
	memory=copy

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	sim.date=31
	var entry_balance:int=sim.bag.money
	sim.select(3)
	for i in [3,4]:
		sim.people[i].zone=1
		sim.people[i].auto=true
	check(not memory.remember(sim,3,4,"双鼓舞台",1,0,false),"午饭前不写")
	sim.days.purse.unlock()
	sim.days.tale.key="end"
	check(memory.restore({}),"无字段旧档")
	sim.arcade={"record":42000,"tickets":8}
	sim.days.purse.cleared=4
	wait_idle()
	check(memory.pairs.is_empty(),"无依据不补")
	for text in [8,"12/31  Banban × Banban","12/31  假名 × Banban","02/30  Banban × Yesbi","12/31  Banban × Yesbi！","12/31 Banban × Yesbi","12/31  Banban × Yesbi × Nobi"]:
		memory.restore({})
		sim.arcade.stub=text
		wait_idle()
		check(memory.pairs.is_empty(),"拒绝错误票根 "+str(text))
	memory.restore({})
	sim.arcade.stub="12/31  Yesbi × Banban"
	wait_idle()
	check(memory.state=="waiting" and memory.pairs["3:4"].first.date==1231 and memory.pairs["3:4"].first.variant==-1,"同月日旧票根不猜年份与谱面")
	restart()
	wait_idle()
	check(memory.pairs["3:4"].count==1 and memory.action=="","同日不补第二次")
	sim.year=2027
	sim.month=1
	sim.date=1
	wait_idle()
	check(memory.state=="invited" and memory.lead==4,"旧票根跨年可接拍")
	memory.restore({})
	sim.arcade.stub="12/31  Bibi × Yesbi"
	wait_idle()
	check(memory.pairs.has("2:4") and memory.state=="","换搭档不套用特定邀约")
	sim.arcade.clear()
	memory.restore({})
	check(not memory.remember(sim,3,3,"双鼓舞台",2,1,false) and not memory.remember(sim,3,4,"双鼓舞台",0,1,true),"自配与独奏无记忆")
	check(memory.remember(sim,4,3,"选曲台",1,2,true) and memory.remember(sim,3,4,"练习鼓",2,0,false),"两类合奏")
	check(memory.pairs.size()==1 and memory.pairs["3:4"].count==2 and memory.pairs["3:4"].first.who==4 and memory.pairs["3:4"].last.who==3,"互换左右同对保留首曲")
	check(memory.remember(sim,0,3,"双鼓舞台",1,1,false) and memory.pairs.size()==2,"不同搭档不串")
	restart()
	sim.minutes=1439.
	wait_idle()
	check(memory.state=="waiting","只改时刻不触发")
	sim.date=4
	var saved:=memory.save()
	for gate in ["zone","stair","tasks","path","busy","moving","waiting","remaining","auto","bath_wait"]:
		var a:Dictionary=sim.people[4]
		var original:Variant=a[gate]
		a[gate]={"zone":3,"stair":1.2,"tasks":[{"label":"我的安排"}],"path":PackedVector2Array([Vector2.ONE]),"busy":"排练","moving":true,"waiting":true,"remaining":.1,"auto":false,"bath_wait":true}[gate]
		wait_idle()
		check(memory.save()==saved and memory.action=="","有空才邀约 "+gate)
		a[gate]=original
	sim.people[3].auto=false
	wait_idle()
	sim.people[3].auto=true
	sim.meeting=true
	wait_idle()
	sim.meeting=false
	sim.story=1.
	wait_idle()
	sim.story=0.
	sim.days.night.active=0
	wait_idle()
	sim.days.night.active=-1
	sim.days.tale.key="meal"
	wait_idle()
	sim.days.tale.key="end"
	sim.pace=0.
	wait_idle()
	sim.pace=1.
	memory.available=func():return false
	wait_idle()
	check(memory.save()==saved,"任一关闭、集合、剧情、演出、暂停、场景占用都顺延")
	memory.available=Callable()
	var people:=sim.people.duplicate(true)
	var teams:=sim.teams.duplicate(true)
	memory.update(sim,.5)
	check(memory.state=="invited" and memory.lead==4 and memory.action=="invite" and memory.day==20270104,"连睡后搭档先敲")
	check(sim.people==people and sim.teams==teams and sim.selected==3,"不碰队伍行程领队")
	sim.select(4)
	memory.update(sim,.1)
	check(memory.action=="" and memory.lead==4,"切人停动作，不换发起者")
	sim.people[3].zone=0
	check(not memory.respond(sim,"answered") and memory.state=="invited","外出无法误接")
	sim.people[3].zone=1
	restart()
	wait_idle()
	check(memory.state=="invited" and memory.action=="","重进不催")
	check(memory.respond(sim,"later") and not memory.respond(sim,"answered"),"延期后旧按钮失效")
	restart()
	wait_idle()
	check(memory.state=="later","当天不再邀请")
	sim.date=5
	memory.update(sim,.6)
	check(memory.lead==3 and memory.state=="invited","次日互换发起者")
	check(memory.respond(sim,"declined"),"婉拒")
	restart()
	sim.date=7
	wait_idle()
	check(memory.state=="declined","婉拒后不再催")
	memory.remember(sim,3,4,"双鼓舞台",1,2,false)
	wait_idle()
	check(memory.state=="waiting","新完曲可再约")
	sim.date=8
	memory.remember(sim,4,3,"双鼓舞台",2,3,false)
	restart()
	memory.update(sim,.5)
	check(memory.respond(sim,"answered") and memory.action=="answer" and not memory.respond(sim,"answered"),"接拍只记一次")
	restart()
	wait_idle()
	check(memory.day==20270108 and memory.state=="answered" and memory.action=="","同日读档不重演")
	sim.people[4].busy="做汤"
	wait_idle()
	sim.people[4].busy=""
	memory.update(sim,.55)
	check(memory.action=="greet" and memory.greeted==20270108,"当天忙完后有一次无提示招呼")
	restart()
	sim.people[3].moving=true
	wait_idle()
	sim.people[3].moving=false
	memory.update(sim,.55)
	check(memory.action=="","当天不重复招呼")
	sim.date=9
	memory.update(sim,.6)
	check(memory.action=="greet" and memory.greeted==20270109,"另一天空闲自发招呼")
	restart()
	wait_idle()
	check(memory.action=="" and memory.day==20270108 and sim.days.purse.coins==entry_balance and sim.bag.money==entry_balance,"不重复招呼，不改日期与奖励")
	var good:=memory.save()
	for field in ["version","pairs","state","day","lead","greeted"]:
		var bad:=good.duplicate(true)
		bad[field]=null
		check(not memory.restore(bad) and memory.save()==good,"拒绝损坏字段 "+field)
	for field in Memory.SONG_FIELDS:
		var bad:=good.duplicate(true)
		bad.pairs["3:4"].first[field]=99
		check(not memory.restore(bad) and memory.save()==good,"拒绝损坏曲目 "+field)
	print("snow_duet_memory checks=",checks," failures=",failed)
	quit(1 if failed else 0)
