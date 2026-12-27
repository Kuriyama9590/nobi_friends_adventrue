extends SceneTree
const Sim=preload("res://snow_street/life_state.gd")
const Tea=preload("res://snow_street/tea_neighbours.gd")
const Menu=preload("res://snow_street/tea_neighbours_menu.gd")
const Art=preload("res://snow_street/tea_neighbours_art.gd")
var sim:=Sim.new([])
var tea:=Tea.new()
var checks:=0
var failed:=0

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func reload_tea()->void:
	var next:=Tea.new()
	check(next.restore(str_to_var(var_to_str(tea.save()))) and next.save()==tea.save(),"独立存读")
	tea=next

func move(zone:int)->void:
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=zone
		a.p=sim.PARTY[i] if zone==1 else Tea.Shops.street(7) if zone==0 else Tea.Shops.checkout(7)
		a.moving=false

func legacy()->void:
	sim.note("Nobi · 青岚茶行 · 桂花乌龙 已装进背包")
	sim.note("Bobo · 青岚茶行 · 陈皮白茶 已装进背包")
	sim.note("Nobi · 青岚茶行 · 桂花乌龙 已装进背包")
	sim.note("Nobi · 青岚茶行 · 青岚龙井 已装进背包")
	sim.note("Nobi · 松风茶屋 · 青岚龙井 已装进背包")
	sim.note("青岚茶行 · 青岚龙井 已放进背包    ¥ 42")
	sim.note("Bibi · 青岚茶行 · 桂花乌龙 没扣钱")
	sim.note("陌生人 · 青岚茶行 · 桂花乌龙 已装进背包")
	check(tea.restore({}),"兼容无茶行旧档")
	tea.update(sim,.1)
	check(tea.favorite(0)=="桂花乌龙" and tea.card(0).orders==[1,2,0],"真名整行按常点频率")
	check(tea.favorite(1)=="陈皮白茶" and tea.customers.size()==2,"不推测匿名街边、其他店和失败记录")
	check(tea.card(0).days==0 and tea.card(0).friendship==0 and tea.souvenir<0,"不补天数、不补奖")
	reload_tea()
	tea.update(sim,.1)
	check(tea.card(0).orders==[1,2,0],"重读无重复")
	sim.book.clear()
	tea.restore({})

func orders()->void:
	move(7)
	check("头一回" in tea.greeting(sim),"初见")
	tea.arrive(sim)
	tea.arrive(sim)
	check(tea.card(0).days==1,"重绘不刷天数")
	for item:String in ["青岚龙井","桂花乌龙","桂花乌龙","竹制茶则"]:
		check(sim.bag.buy(1,item,Tea.SHOP),"真实入包 "+item)
		tea.bought(sim,1,Tea.SHOP,item)
	check(tea.card(1).orders==[1,2,0] and tea.card(1).days==1 and tea.favorite(1)=="桂花乌龙","按真实买家记账")
	check(tea.card(1).friendship==1,"同日四次购买只熟悉一次")
	move(0)
	check(sim.bag.buy(0,"陈皮白茶",Tea.SHOP),"街边真实入包")
	tea.bought(sim,0,Tea.SHOP,"陈皮白茶")
	tea.bought(sim,0,"松风茶屋","松风热茶")
	tea.bought(sim,0,Tea.SHOP,"不存在")
	tea.bought(sim,8,Tea.SHOP,"茶叶")
	check(tea.card(0).orders==[0,0,1] and tea.favorite(0)=="陈皮白茶","街面柜台和非法参数")
	check(tea.choose(sim,1) and tea.favorite(0)=="桂花乌龙","明确口味优先")
	check(not tea.choose(sim,1) and not tea.choose(sim,3),"重复或非法偏好")
	sim.date+=1
	check("桂花乌龙" in tea.greeting(sim),"次日回访")
	sim.minutes=539.
	check(not tea.chat(sim) and not tea.taste(sim) and not tea.begin_help(sim),"开门前")
	sim.minutes=540.
	check(Tea.counter(sim),"开门")
	sim.minutes=1259.
	var round_state:=tea.begin_help(sim)
	round_state.pour(round_state.s.target)
	sim.minutes=1260.
	check(not tea.help(sim,round_state) and not tea.invite(sim,false) and not tea.choose(sim,0),"打烊拒绝")
	sim.minutes=610.
	move(7)

func first_time()->void:
	var fresh:=Sim.new([])
	fresh.minutes=620.
	fresh.date=27
	fresh.days.tale.key="end"
	fresh.days.purse.unlock()
	fresh.bag.money=0
	var daily:=Tea.new()
	for who in 5:
		fresh.selected=who
		fresh.actor().zone=7
		fresh.actor().p=Tea.Shops.checkout(7)
		check(daily.chat(fresh) and daily.message==Tea.TALK[who],"独立初见对话 "+fresh.HEROES[who])
	fresh.selected=0
	check(daily.taste(fresh) and daily.card(0).friendship==2 and daily.invite(fresh,false),"从未付款也能单靠聊天、品茶邀请")
	check(daily.message!=daily.greeting(fresh),"聊天和邀约有独立回应")

func free_visit()->void:
	sim.bag.money=0
	var bag:=sim.bag.dump().duplicate(true)
	var ledger:=sim.days.ledger.dump().duplicate(true)
	var teams:=sim.teams.duplicate(true)
	sim.actor().busy="吃饭"
	check(not tea.chat(sim),"不抢行程")
	sim.actor().busy=""
	check(not tea.invite(sim,false),"熟悉前")
	check(tea.chat(sim) and not tea.chat(sim) and tea.card(0).days==2,"免费聊天同日一次")
	check(Tea.TEAS[tea.sample_index(sim)]!=tea.favorite(0) and tea.taste(sim) and not tea.taste(sim),"新品避开偏好")
	check(tea.card(0).friendship==3,"首次消费、聊天和品尝分别变熟")
	var r:=tea.begin_help(sim)
	check(r.shop==Tea.SHOP and r.kind=="tea" and r.s.items==Tea.TEAS,"复用真实试茶")
	check(not tea.help(sim,r) and tea.souvenir<0,"没添水不奖励")
	r.pour(1.)
	check(not tea.help(sim,r),"过量不奖励")
	r.pour(r.s.target-1.)
	sim.selected=1
	check(not tea.help(sim,r),"不能换人领取")
	sim.selected=0
	var next:=tea.begin_help(sim)
	check(not tea.help(sim,r),"旧茶壶作废")
	next.pour(next.s.target)
	check(tea.help(sim,next) and tea.souvenir==0 and tea.card(0).friendship==4,"帮忙赠杯")
	check(not tea.help(sim,next) and not tea.begin_help(sim),"重复无奖")
	check(not tea.place(sim,1),"店外带回家才能摆放")
	check(sim.days.diary.pages[20261227].lines.size()==3,"日记三项")
	check(sim.bag.dump()==bag and sim.days.ledger.dump()==ledger and sim.teams==teams,"钱、包、委托、编队不变")
	check(tea.invite(sim,false) and not tea.invite(sim,true),"家庭只约一次")
	reload_tea()

func hosting()->void:
	move(1)
	check(tea.place(sim,1) and not tea.place(sim,1) and not tea.place(sim,3),"摆放位置")
	sim.minutes=1349.9
	check(not tea.host(sim),"下班路上")
	sim.minutes=1350.
	sim.selected=1
	check(not tea.host(sim),"只有相约的人能迎客")
	sim.selected=0
	sim.days.guest="邻居"
	check(not tea.host(sim) and sim.days.guest=="邻居","不覆盖原客人")
	sim.days.guest=""
	sim.story=1.
	check(not tea.host(sim),"剧情优先")
	sim.story=0.
	tea.update(sim,.1)
	check("迎客" in sim.message,"空闲提醒")
	sim.actor().busy="扫地"
	tea.update(sim,.1)
	sim.actor().busy=""
	sim.say("别的消息")
	tea.update(sim,.1)
	check(sim.message=="别的消息","不重复提醒")
	check(tea.host(sim) and "沙发圆几" in tea.message and "桂花乌龙" in tea.message,"带常喝的茶来做客")
	check(tea.visiting(sim) and not tea.host(sim) and tea.appointment.is_empty(),"实际做客仅一次")
	check(sim.nav.allows(1,tea.guest_spot) and sim.people.all(func(a):return a.p.distance_to(tea.guest_spot)>=1.18),"店员独立站位")
	reload_tea()
	check(not tea.visiting(sim) and not tea.host(sim),"读档不重播")
	check(tea.place(sim,2),"搬到餐桌")
	sim.date=31
	sim.minutes=610.
	move(7)
	check(tea.chat(sim) and "沙发圆几" in tea.message,"店里只记上次亲眼所见")
	check(tea.invite(sim,true) and "1 月 1 日" in tea.when(),"跨年约定")
	reload_tea()
	move(1)
	sim.year=2027
	sim.month=1
	sim.date=1
	sim.minutes=450.
	check(not tea.host(sim) and tea.change(sim,true),"错过可延后")
	sim.date=2
	sim.minutes=360.
	check(tea.host(sim) and "从沙发圆几搬到餐桌" in tea.message,"搬动后新反应")
	sim.minutes=450.
	check(not tea.visiting(sim),"上班前离开")
	sim.date=3
	sim.minutes=660.
	move(7)
	check(tea.invite(sim,true) and tea.change(sim,false) and not tea.change(sim,true),"主动取消")
	check(tea.invite(sim,false),"再约")

func damage()->void:
	var good:=tea.save()
	for key in ["customers","legacy","hosted","last_cup","version","souvenir","appointment"]:
		var d:=good.duplicate(true)
		d[key]=null
		check(not tea.restore(d) and tea.save()==good,"原子验档 "+key)
	for key in Tea.EMPTY:
		var d:=good.duplicate(true)
		d.customers[0][key]=-9
		check(not tea.restore(d) and tea.save()==good,"拒绝来客簿坏值 "+key)
	for key in ["start","day","host"]:
		var d:=good.duplicate(true)
		d.appointment[key]=5
		check(not tea.restore(d) and tea.save()==good,"拒绝坏预约 "+key)

func run()->void:
	sim.minutes=600.
	sim.date=26
	move(7)
	check(not tea.chat(sim),"两日故事先行")
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	legacy()
	orders()
	first_time()
	free_visit()
	hosting()
	damage()
	print("TEA checks=",checks," failed=",failed)
	quit(1 if failed else 0)
