extends SceneTree
## 两份隔离的圣诞午饭后进度。只有起点是夹具，其余日期、收支及回忆均由生活逻辑产生。
const Sim := preload("res://snow_street/life_state.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Calendar := preload("res://snow_street/family_calendar.gd")
const Recipes := preload("res://snow_street/kitchen_recipes.gd")
const Market := preload("res://snow_street/weekend_market.gd")
const Shops := preload("res://snow_street/shop_plan.gd")
const Garden := preload("res://snow_street/patch_garden.gd")
const FIRST := 20261225
const FESTIVAL := 20261231
const LAST := 20270123
const TICK := .12
const SHORT := 300.
const LONG := 900.
const PREFIX := "user://daily_month_"
var paths: Array
var sim: Sim
var route := ""
var checks := 0
var failures := 0
var restores := 0
var ticks := 0
var opening: Dictionary
var expected_money := 0
var first_page: Dictionary
var calendar_gap := false

func _initialize() -> void:
	var path := OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not path.contains("/builds/verify/agent-daily-month/"):
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",route," ",Diary.day(sim)," ",sim.clock_text()," ",label," ",sim.message)
	return ok

func day() -> int:
	return Diary.day(sim)

func step() -> void:
	sim.update(TICK,Vector2.ZERO,true)
	ticks+=1

func idle() -> bool:
	return sim.people.all(func(a): return a.tasks.is_empty() and a.stair<0. and a.busy=="")

func arrive(label: String) -> bool:
	for frame in 2400:
		step()
		if idle():
			step()
			return true
	return check(false,"行程超时 "+label+" "+str(sim.people.map(func(a): return [a.zone,a.p,a.tasks.size()])))

func visit(place: String, solo:=false) -> bool:
	sim.visit(place,false,"","",0.,solo)
	if not arrive(place):return false
	var loc: Array=sim.Plan.PLACES[place]
	return check(sim.actor().zone==loc[0] and sim.actor().p.distance_to(Vector2(loc[1],loc[2]))<.16,"实走 "+place)

func buy(shop: String, item: String) -> bool:
	var zone:=Shops.FIRST+Shops.NAMES.find(shop)
	var old: int=sim.bag.quantity(sim.selected,item)
	var price: int=sim.Pantry.Catalog.price(shop,item)
	sim.order(zone,Shops.checkout(zone),shop,false,"购物",item,1.1,true)
	if not arrive(shop):return false
	expected_money-=price
	return check(sim.actor().zone==zone and sim.bag.money==expected_money and sim.bag.quantity(sim.selected,item)==old+1,"购入 "+shop+" "+item+" "+str(price)+" 枚萝卜币")

func tick_until(key: int, minute: float) -> bool:
	var start:=day()
	var count:=0
	while day()<key or (day()==key and sim.minutes<minute):
		if count>=370000:return check(false,"时钟停滞")
		step()
		count+=1
	return check(day()==key and sim.minutes<minute+TICK+.001,"自然推进 "+str(start)+" → "+str(key)+" "+str(minute))

func durable() -> Dictionary:
	var cfg:=sim.snapshot()
	var data:={}
	for key in cfg.get_section_keys("life"):
		data[key]=cfg.get_value("life",key)
	# 导航缓存按设计在读档后重新规划。目标、待办、动作计时和位置仍逐项核对。
	data.people=data.people.duplicate(true)
	for person in data.people:person.erase("path")
	return data

# ConfigFile 十进制往返只容许远小于单帧的浮点尾差，其他字段逐值比较。
func same(a: Variant, b: Variant) -> bool:
	if typeof(a)!=typeof(b):return false
	if a is float:return absf(a-b)<.00000001
	if a is Dictionary:
		if a.size()!=b.size():return false
		for key in a:
			if not b.has(key) or not same(a[key],b[key]):return false
		return true
	if a is Array:
		if a.size()!=b.size():return false
		for i in a.size():
			if not same(a[i],b[i]):return false
		return true
	return a==b

func reload_at(tag: String) -> bool:
	var path:=PREFIX+route+"_"+tag+".cfg"
	var before:=durable()
	if not check(sim.save_at(path),"保存 "+tag):return false
	var next:=Sim.new(paths)
	if not check(next.read_at(path),"新实例读档 "+tag):return false
	sim=next
	restores+=1
	var after:=durable()
	var changes:=[]
	for key in before:
		if not same(before[key],after[key]):changes.append(key)
	if "days" in changes:
		for key in before.days:
			if not same(before.days[key],after.days.get(key)):changes.append("days."+key)
	return check(changes.is_empty(),"读档完整 "+tag+" "+str(changes))

func start(name: String) -> bool:
	route=name
	sim=Sim.new(paths)
	sim.date=25
	sim.minutes=720.
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.days.eve.remember("scarf","shared")
	opening=sim.days.eve.save()
	expected_money=sim.bag.money
	if route=="A":
		# 构造早期 v2 生活存档，保留已发生的平安夜选择和午饭后解锁。
		var cfg:=sim.snapshot()
		var days: Dictionary=cfg.get_value("life","days")
		for key in sim.days.FAMILY:days.erase(key)
		# 模拟当时单独的衣橱和购物钱包，避免给旧记录带上新版的合账标记。
		days.purse.version=1
		days.purse.coins=0
		cfg.set_value("life","bag",sim.bag.dump())
		cfg.set_value("life","days",days)
		var path:=PREFIX+"legacy.cfg"
		if not check(cfg.save(path)==OK,"生成旧档副本"):return false
		sim=Sim.new(paths)
		if not check(sim.read_at(path) and sim.days.purse.unlocked and sim.days.eve.save()==opening and sim.days.diary.pages.is_empty(),"旧档继续，无虚构经历"):return false
		restores+=1
	return check(day()==FIRST and sim.days.calendar.day_info(sim,FIRST).festival==0,"圣诞午饭后起点")

func summary(tag: String) -> void:
	var info: Dictionary=sim.days.calendar.day_info(sim,day())
	var items: Array=[]
	for box in 8:
		var contents:=sim.bag.items(box)
		if not contents.is_empty():items.append([box,contents])
	print("TRACE ",route," ",tag," ",day()," ",sim.clock_text()," 萝卜币余额 ",sim.bag.money,
		" 食物",items," 收成",sim.days.garden.caption(sim,0),"/",sim.days.garden.caption(sim,1),
		" 菜谱",sim.days.kitchen.entries.size()," 共同经历",sim.days.bonds.events.size()," 日记",sim.days.diary.dates().size(),
		" 新信",sim.days.mail.unread(sim)," 茶约",sim.days.tea.when()," 家居",sim.days.placed," 展架",sim.days.craft.displayed(0),
		" 节日",info.festival," 集市",info.market," 当日",info.joined)

func checkpoint(n: int, duration: float, start_time: float) -> bool:
	var remaining:=duration-(sim.time-start_time)
	if not check(remaining>=0.,"活动在本次时长内完成"):return false
	for frame in ceili(remaining/TICK):step()
	var tag:="D%02d"%n
	var expected_day:=20261224+n if n<=7 else 20270100+n-7
	if not check(day()==expected_day,"观察日期 "+tag):return false
	if not check(absf(sim.time-start_time-duration)<TICK+.001 and idle(),"本次生活 %.0f 秒，待办清空"%duration):return false
	if not check(sim.bag.money==expected_money and sim.days.eve.save()==opening and sim.days.purse.unlocked and sim.days.tale.key=="end","钱款、平安夜选择和主线稳定"):return false
	if n==1:
		if not check(sim.days.diary.pages.has(FIRST),"首次活动已记录"):return false
		first_page=sim.days.diary.pages[FIRST].duplicate(true)
	if not check(sim.days.diary.pages.get(FIRST)==first_page,"第一天日记没有被覆盖"):return false
	summary(tag)
	return reload_at(tag)

func rest_to(key: int, minute: float) -> bool:
	var before:=durable()
	if not tick_until(key,minute):return false
	var after:=durable()
	for field in ["bag","teams","selected","done","book","tree_on","dirty_dishes","story_seen"]:
		check(before[field]==after[field],"离开期间保留 "+field)
	for field in ["purse","ledger","kitchen","garden","mail","craft","furniture","diary","eve","placed","calendar","tea","market","night"]:
		check(before.days[field]==after.days[field],"离开期间保留 "+field)
	check(before.days.bonds.events==after.days.bonds.events and idle(),"无积压待办、无扣减共同经历")
	return true

func cook(dish: String, helper: int) -> bool:
	var kitchen=sim.days.kitchen
	var id: int=kitchen.cook(sim,Recipes.recipe(dish),helper)
	if not check(id>=0 and kitchen.left(id)==1,"实际备料 "+dish+" "+kitchen.error):return false
	var before:=sim.dirty_dishes
	var first:bool=dish not in sim.days.savings.plates
	if not check(kitchen.share(sim,id,[sim.selected,helper]) and kitchen.left(id)==0 and sim.dirty_dishes==before+2 and kitchen.entries[id].tasted==[sim.selected,helper],"两只分食 "+dish):return false
	if first:expected_money+=2
	return check(dish in sim.days.savings.plates and sim.bag.money==expected_money and sim.days.purse.coins==expected_money,"尝鲜只奖励一次 "+dish)

func receive(kind: String) -> bool:
	var mail=sim.days.mail
	for row in mail.letters:
		if row.type!=kind or row.opened or row.date>=day():continue
		var goods: Dictionary=mail.goods(sim,row)
		var before:=sim.bag.items(6)
		if not check(mail.open(sim,row.id),"拆信 "+kind):return false
		for item in goods:
			check(sim.bag.quantity(6,item)==int(before.get(item,0))+goods[item],"收件入冰箱 "+item)
		var after:=sim.bag.dump()
		return check(not mail.open(sim,row.id) and sim.bag.dump()==after,"同一封信不能重复领取")
	return check(false,"找不到到期信件 "+kind)

func plant_day() -> bool:
	if not buy("田野集","胡萝卜") or not visit("厨房"):return false
	if not cook("胡萝卜浓汤",1):return false
	check(sim.bag.kitchen_stock(0,"胡萝卜")==1 and sim.bag.kitchen_stock(0,"牛奶")==0,"买入一根，汤消耗两根和一份牛奶")
	if not visit("后院菜园"):return false
	var garden=sim.days.garden
	if not check(garden.plant(sim,0,"胡萝卜") and garden.water(sim,0,4),"Yesbi 一起浇水 "+garden.error):return false
	check(not garden.water(sim,0,4) and garden.stage(sim,0)==Garden.SEED,"首日只浇一次")
	return check(sim.days.mail.unread(sim)==0 and sim.days.mail.letters.size()>=2,"次日才收到伙伴信")

func plant_next() -> bool:
	var garden=sim.days.garden
	if not check(garden.stage(sim,0)==Garden.SPROUT and sim.days.mail.unread(sim)>0,"次日发芽且有新信"):return false
	if not check(garden.water(sim,0,4) and garden.stage(sim,0)==Garden.FLOWER,"第二次浇水长叶"):return false
	if not visit("家门信箱") or not receive("buddy"):return false
	if not buy("雪灯便利店","牛奶"):return false
	return visit("后院菜园")

func market_day() -> bool:
	var garden=sim.days.garden
	var before:=sim.bag.quantity(6,"胡萝卜")
	if not check(garden.stage(sim,0)==Garden.READY and garden.harvest(sim,0,[4]),"第二夜后与 Yesbi 收成"):return false
	check(garden.measured and sim.bag.quantity(6,"胡萝卜")==before+2 and not garden.harvest(sim,0),"收成只入库一次")
	if not check(garden.plant(sim,1,"草莓"),"留下一箱草莓，月末回来摘"):return false
	var market=sim.days.market
	var cart:=Market.suggested(sim)
	if not check(market.travel(sim,cart) and arrive("集市") and Market.spot(sim)==cart,"周日出摊"):return false
	if not check(market.open_stall(sim,cart,1,1,1),"和 Bobo 开摊 "+market.error):return false
	var row:=Market.find_row(market.goods(sim),"g:0:0")
	if not check(not row.is_empty() and market.list_good(sim,row.key,2) and market.greet(sim) and market.pack(sim,row.key),"按试吃价打包胡萝卜"):return false
	if not reload_at("packed"):return false
	market=sim.days.market
	var count:=sim.bag.kitchen_stock(0,"胡萝卜")
	if not check(market.checkout(sim,market.change_due()) and not market.checkout(sim,0) and market.close(sim),"收款一次再收摊"):return false
	expected_money+=2
	check(sim.bag.kitchen_stock(0,"胡萝卜")==count-1 and sim.bag.money==expected_money and market.sold==1,"收支和库存逐份核对")
	if not visit("厨房") or not cook("胡萝卜浓汤",1):return false
	return visit("客厅")

func read_together() -> bool:
	if not visit("客厅"):return false
	sim.detach(2)
	sim.detach(4)
	sim.select(4)
	if not tick_until(FIRST,750.):return false
	sim.people[2].auto=true
	sim.people[4].auto=true
	for frame in 160:
		step()
		if not sim.days.habits.invite.is_empty():break
	var invite: Dictionary=sim.days.habits.invite
	if not check(invite.get("lead",-1)==2 and invite.get("mate",-1)==4 and invite.get("index",-1)==0,"Bibi 请 Yesbi 一起读绘本 "+str(invite)):return false
	if not check(sim.days.habits.respond(sim,"accept",invite.id),"接下生活邀约"):return false
	for frame in 420:
		step()
		if sim.days.habits.runs.is_empty():break
	check(sim.days.habits.runs.is_empty() and sim.days.bonds.history(2,4).size()==1 and sim.days.habits.profile(sim,2).favorite=="阅读","共同阅读完成，留下兴趣")
	sim.people[2].auto=false
	sim.people[4].auto=false
	sim.select(0)
	sim.join(2)
	sim.join(4)
	return arrive("重新集合")

func observe_tea_calendar(state: Sim) -> void:
	var next: Dictionary=state.days.calendar.day_info(state,20261226)
	calendar_gap=not next.appointments.any(func(line: String):return "茶" in line)
	print("OBSERVE B 20261226 茶行预约=",state.days.tea.when()," 日历约定=",next.appointments," 日历缺口=",calendar_gap)

func tea_day() -> bool:
	if not read_together():return false
	var home=sim.days.furniture
	if not check(home.try_place(home.SOFA,1,1) and home.commit() and home.sit(sim,true) and arrive("家居落座"),"布置沙发并坐下"):return false
	if not check(sim.days.buy(sim,"globe"),"购入雪夜水晶球"):return false
	expected_money-=sim.days.Ledger.PRICES.globe
	if not check(sim.days.mail.order(sim,5),"订早餐包裹"):return false
	expected_money-=sim.days.mail.price(5)
	if not buy("青岚茶行","桂花乌龙"):return false
	var tea=sim.days.tea
	if not check(tea.chat(sim) and tea.invite(sim,true) and tea.favorite(0)=="桂花乌龙","熟客约次晨到家喝茶 "+tea.error):return false
	observe_tea_calendar(sim)
	check(tea.appointment.day==tea.today(sim)+1 and tea.appointment.host==sim.selected,"约定对象和次日日期")
	if not visit("客厅",true):return false
	return check(not tea.due(sim) and not tea.host(sim),"提前迎客不结算")

func tea_next() -> bool:
	var tea=sim.days.tea
	check(sim.days.calendar.day_info(sim,day()).letters.has(sim.days.mail.letters[0].id),"日历列出当日到件")
	if not check(tea.due(sim) and tea.host(sim) and tea.visiting(sim) and not tea.host(sim),"次晨客厅迎客一次 "+tea.error):return false
	if not visit("家门信箱",true) or not receive("parcel"):return false
	if not visit("厨房") or not cook("草莓牛奶",2):return false
	var craft=sim.days.craft
	if not check(craft.set_option("title","第一次一起读书") and craft.stamp(2,Vector2i(200,150),1),"手帐小卡"):return false
	var id: int=craft.finish(sim)
	if not check(id>=0 and craft.display(sim,id,0),"展架留住第一件作品"):return false
	if not visit("客厅"):return false
	if not check(sim.days.night.join(sim),"接下冬日邀约"):return false
	if not arrive("冬日邀约"):return false
	return check(sim.days.night.collected()==1,"完成冬日邀约，手帐新增纪念")

func festival(key: int, colors: Array) -> bool:
	if not visit("客厅"):return false
	var calendar=sim.days.calendar
	if not check(calendar.begin(sim,key),"开始点灯 "+calendar.error):return false
	for i in colors.size():
		if not check(calendar.light(sim,colors[i]),"第 %d 颗星"%(i+1)):return false
		if i==1:
			if not reload_at("lights"):return false
			calendar=sim.days.calendar
			check(calendar.pending.colors==colors.slice(0,2),"点灯中断后继续")
	var info: Dictionary=calendar.day_info(sim,day())
	return check(calendar.records[FESTIVAL].colors==colors and Calendar.EVENT in info.joined and sim.days.eve.save()==opening,"跨年记录与平安夜记忆各自保留")

func week() -> bool:
	if not rest_to(FESTIVAL,450.):return false
	var started:=sim.time
	if not check(sim.days.calendar.day_info(sim,FESTIVAL).festival==FESTIVAL and sim.days.calendar.day_info(sim,20270101).festival==FESTIVAL,"跨年两天共用一个节庆"):return false
	if route=="A":
		if not festival(FESTIVAL,[0,1,2,3,4]):return false
	else:
		if not visit("客厅"):return false
		if not check(sim.days.calendar.records.is_empty() and sim.days.craft.displayed(0)==0,"保留展架，暂不参加跨年"):return false
	sim.sleep_together()
	if not arrive("一起睡觉"):return false
	check(sim.done.get("shared_bed",false) and sim.days.bonds.events.back().kind=="睡前","入睡留下共同晚安")
	return checkpoint(7,LONG if route=="A" else SHORT,started)

func last_day() -> bool:
	if not rest_to(20270101,720.):return false
	if not check(sim.days.calendar.day_info(sim,day()).festival==FESTIVAL,"元旦可重温跨年"):return false
	check(sim.days.calendar.day_info(sim,day()).joined.is_empty(),"自然过年不自动发放节日记录")
	if not rest_to(20270108,720.):return false
	if not reload_at("week_off"):return false
	if not rest_to(LAST,535. if route=="A" else 600.):return false
	var started:=sim.time
	if route=="A":
		if not visit("后院菜园"):return false
		var garden=sim.days.garden
		if not check(garden.stage(sim,1)==Garden.READY and garden.harvest(sim,1,[4]),"久别草莓仍能收获"):return false
		check(sim.bag.quantity(6,"草莓")==3 and not garden.harvest(sim,1),"只收一茬三份草莓")
		if not buy("雪灯便利店","牛奶") or not visit("厨房"):return false
		if not cook("草莓牛奶",4):return false
		check(sim.bag.quantity(6,"草莓")==2,"消费一份，剩余两份")
		var record: Dictionary=sim.days.calendar.records.duplicate(true)
		if not visit("客厅") or not check(sim.days.calendar.begin(sim,FESTIVAL),"重温跨年"):return false
		for i in 5:check(sim.days.calendar.light(sim,4-i),"重温点灯")
		check(sim.days.calendar.records==record and Calendar.EVENT not in sim.days.calendar.day_info(sim,day()).joined,"重温不覆盖首次纪念、不补发日记")
	else:
		if not festival(FESTIVAL,[4,3,2,1,0]):return false
		check(sim.days.calendar.records[FESTIVAL].day==LAST and not sim.days.calendar.day_info(sim,FESTIVAL).joined.has(Calendar.EVENT),"补玩记实际日期")
		if not buy("青岚茶行","桂花乌龙"):return false
		check(sim.days.tea.card(0).days==2 and sim.days.tea.favorite(0)=="桂花乌龙" and sim.days.tea.greeting(sim).contains("桂花乌龙"),"再访认出常客口味")
		if not visit("客厅",true):return false
	return checkpoint(30,LONG if route=="A" else SHORT,started)

func observe(name: String) -> bool:
	if not start(name):return false
	var started:=sim.time
	if not (plant_day() if name=="A" else tea_day()):return false
	if not checkpoint(1,SHORT,started):return false
	if not rest_to(20261226,720. if name=="A" else 370.):return false
	started=sim.time
	if not (plant_next() if name=="A" else tea_next()):return false
	if not checkpoint(2,SHORT if name=="A" else LONG,started):return false
	if name=="A":
		if not rest_to(20261227,600.) or not market_day():return false
		summary("D03")
	return week() and last_day()

func compare() -> bool:
	var a:=Sim.new(paths)
	var b:=Sim.new(paths)
	for n in [1,2,7,30]:
		var tag:="D%02d"%n
		if not check(a.read_at(PREFIX+"A_"+tag+".cfg") and b.read_at(PREFIX+"B_"+tag+".cfg"),"独立重开两份 "+tag):return false
		if n==1:
			check(b.days.tea.appointment.get("day",-1)==b.days.tea.today(b)+1,"复开首日档，次晨茶约仍在")
			observe_tea_calendar(b)
		check(Diary.day(a)==Diary.day(b) and a.bag.money!=b.bag.money and a.days.diary.pages[FIRST]!=b.days.diary.pages[FIRST],"同日两份进度可区分 "+tag)
		check(a.bag.dump().boxes!=b.bag.dump().boxes and a.days.kitchen.save()!=b.days.kitchen.save(),"食物和菜谱分叉 "+tag)
		check(a.days.garden.save()!=b.days.garden.save() and a.days.bonds.events!=b.days.bonds.events,"菜园和共同经历分叉 "+tag)
		check(a.days.placed.is_empty() and b.days.placed==["globe"] and a.days.tea.customers.is_empty() and not b.days.tea.customers.is_empty(),"茶行和家具各自独立 "+tag)
	check(Diary.day(a)==LAST and a.days.garden.measured and a.days.market.sold==1 and b.days.market.sold==0 and b.days.craft.displayed(0)==0,"月末两家各有长期进度")
	check(a.days.calendar.records[FESTIVAL].day==FESTIVAL and b.days.calendar.records[FESTIVAL].day==LAST,"当日参加与后来补玩分开")
	check(a.days.eve.save()==b.days.eve.save() and a.days.eve.seen("scarf","shared"),"保留相同的平安夜回忆")
	check(a.bag.money==141+2*2 and b.bag.money==76+2 and a.days.diary.dates().size()==5 and b.days.diary.dates().size()==4,"独立终档收支、两家分别首尝两道和一道、日记天数")
	return true

func run() -> void:
	var district: Node=load("res://snow_street/district.scn").instantiate()
	paths=district.get_meta("paths")
	district.free()
	var args:=OS.get_cmdline_user_args()
	var ok:=true
	if "--reopen" in args:
		sim=Sim.new(paths)
		ok=compare()
	else:
		for name in ["A","B"]:
			if "--"+name in args or ("--A" not in args and "--B" not in args):
				if not observe(name):ok=false
		if ok and "--A" not in args and "--B" not in args:ok=compare()
	print("SNOW_DAILY_MONTH checks=",checks," failures=",failures," restores=",restores," ticks=",ticks," complete=",ok," tea_calendar_gap=",calendar_gap if route!="A" else "unobserved")
	quit(0 if ok and failures==0 else 1)
