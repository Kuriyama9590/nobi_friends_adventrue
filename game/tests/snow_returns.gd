extends SceneTree
## 重访测试只写自己的测试存档，绝不读写正式玩家存档。
const Sim=preload("res://snow_street/life_state.gd")
const SLOT="user://winter_returns_test.cfg"
var sim:Sim
var count:=0
var errors:=0

func check(ok:bool,topic:String):
	count+=1
	if not ok:
		errors+=1
		print("FAIL ",topic,"  ",sim.message," ",sim.actor().p)

func run_tasks():
	for n in 2600:
		sim.update(.1,Vector2.ZERO,n%240<70)
		if sim.people.all(func(a):return a.tasks.is_empty()):return
	check(false,"行程超时")

func _initialize():
	var district=load("res://snow_street/district.scn").instantiate()
	var roads:Array=district.get_meta("paths")
	district.free()
	sim=Sim.new(roads)
	sim.choose_preset(0)
	sim.bag.money=0
	sim.minutes=1439.8
	var offers:=sim.days.ledger.offers()
	check(not sim.days.accept(sim,offers[1].token),"没钱不垫付")
	check(sim.days.accept(sim,offers[0].token),"没钱也能接免费委托")
	sim.select(2)
	check(not sim.days.accept(sim,offers[0].token),"不能抢同一委托")
	check(sim.days.accept(sim,offers[2].token),"两人同时帮忙")
	for j in 60:sim.update(.1,Vector2.ZERO,false)
	check(sim.date==25 and sim.month==12,"跨零点")
	check(sim.save_at(SLOT),"半路存档")
	sim=Sim.new(roads)
	check(sim.read_at(SLOT),"半路读档")
	run_tasks()
	check(sim.bag.money==offers[0].pay+offers[2].pay and sim.days.ledger.total==2,"并发两单到账")
	var expected:int=sim.bag.money
	check(not sim.days.finish(sim,0,offers[0].token) and sim.bag.money==expected,"不能重复领奖")
	for visit in 3:
		for row in [1,0,2]:
			sim.select((visit+row)%5)
			var job:Dictionary=sim.days.ledger.offers()[row]
			check(sim.days.accept(sim,job.token),"接单 "+job.label)
			var cost:int=sim.Pantry.PRICES.get(job.item,0)
			expected+=job.pay-cost
			run_tasks()
			check(sim.bag.money==expected,"实走收支 "+job.label)
			check(not sim.bag.items(sim.selected).has(job.item),"交付扣物 "+job.label)
			check(sim.days.ledger.offers()[row].token!=job.token,"按槽轮换 "+job.label)
		var key:String=["globe","mint","lamps"][visit]
		expected-=Sim.Days.Ledger.PRICES[key]
		if expected>=0:
			check(sim.days.buy(sim,key),"买 "+key)
			check(not sim.days.buy(sim,key) and sim.bag.money==expected,"不重复扣款")
		else:expected+=Sim.Days.Ledger.PRICES[key]
		check(sim.save_at(SLOT),"回访保存")
		sim=Sim.new(roads)
		check(sim.read_at(SLOT),"回访恢复")
		check(sim.bag.money==expected and sim.days.ledger.total==5+3*visit,"回访进度")
	check(sim.days.ledger.history.size()>=5,"街坊来往")
	for idx in 7:check(sim.days.has_look(idx),"旧款仍在")
	sim.bag.money=300
	for key in Sim.Days.LABELS:
		if key not in sim.days.ledger.owned:check(sim.days.buy(sim,key),"买齐 "+key)
		if key in Sim.Days.USE:
			sim.days.toggle(sim,key)
			check(key not in sim.days.placed,"收起")
			sim.days.toggle(sim,key)
			check(key in sim.days.placed,"再摆")
	sim.days.favorite=sim.people.map(func(a):return a.look)
	for j in 10:check(sim.days.has_look(j),"全部搭配")
	check(sim.save_at(SLOT) and sim.read_at(SLOT) and sim.days.favorite.size()==5,"新衣记录")
	sim.days.cocoa(sim)
	run_tasks()
	check(sim.days.warm(sim)=="热可可","可可上桌")
	sim.days.reunion(sim)
	check(sim.days.shared=="热可可" and sim.days.warm(sim)=="","可可只消耗一次")
	sim.visit("厨房",true,"烹饪","胡萝卜浓汤",.6,true)
	run_tasks()
	sim.days.reunion(sim)
	check(sim.days.shared=="胡萝卜浓汤","热汤团聚")
	sim.days.reunion(sim)
	check(sim.days.shared=="" and sim.days.visits==3,"空手团聚")
	var delivery:String=sim.days.ledger.offers()[1].token
	sim.select(0)
	sim.days.accept(sim,delivery)
	sim.relocate(0,1)
	check(sim.actor().tasks[0].kind=="购物","不能先送后买")
	sim.relocate(1,0)
	check(sim.actor().tasks.is_empty(),"取消送货联动取消未购买商品")
	sim.days.accept(sim,delivery)
	sim.relocate(0,0)
	check(sim.actor().tasks.is_empty(),"取消购买也取消送货")
	var themes:={}
	for j in 40:
		sim.select(j%5)
		var name:=sim.days.postcard(sim)
		themes[name]=true
		var point:Array=Sim.Plan.PLACES[Sim.Days.TRAIL[j%8]]
		sim.actor().zone=point[0]
		sim.actor().p=Vector2(point[1],point[2])
		check(sim.days.in_frame(sim),"留影主题 "+name)
		sim.days.add_print(str(1000+j),name,true)
	check(themes.size()==40,"五位伙伴与八个地点")
	check(sim.save_at(SLOT) and sim.read_at(SLOT) and sim.days.stamps==40,"相册回读")
	sim.date=31
	sim.minutes=1439.94
	sim.update(.1,Vector2.ZERO,true)
	check(sim.month==1 and sim.date==1 and sim.year==2027,"跨年")
	var cfg:=ConfigFile.new()
	cfg.load(SLOT)
	var record:Dictionary=cfg.get_value("life","days")
	record.placed=["missing"]
	cfg.set_value("life","days",record)
	cfg.save(SLOT)
	expected=sim.bag.money
	check(not sim.read_at(SLOT) and sim.bag.money==expected,"损坏进度原样保留")
	sim=Sim.new(roads)
	sim.actor().look=6
	sim.bag.money=92
	sim.save_at(SLOT)
	cfg.load(SLOT)
	for k in ["days","year","month"]:cfg.erase_section_key("life",k)
	cfg.set_value("life","version",1)
	var legacy_bag:Dictionary=cfg.get_value("life","bag")
	legacy_bag.version=1
	cfg.set_value("life","bag",legacy_bag)
	cfg.save(SLOT)
	sim=Sim.new(roads)
	check(sim.read_at(SLOT) and sim.bag.money==92 and sim.actor().look==6 and sim.days.ledger.total==0,"旧版进度")
	print("snow_returns ",count," checks, ",errors," failures")
	quit(1 if errors else 0)
