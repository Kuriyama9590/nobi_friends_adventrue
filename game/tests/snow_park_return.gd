extends SceneTree
## 生活入口实走。整档只落在隔离工程内，触摸仅送给无头根视口。
const Life=preload("res://snow_street/life.tscn")
const River=preload("res://snow_street/river_days.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const SLOT:="user://park_return.cfg"
const PAIRS:=[[0,1],[2,3],[4]]
var game
var sim
var ui
var count:=0
var errors:=0
var walks:=0
var meals:={}

func _initialize()->void:
	var prefix:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var flags:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(prefix) \
			or "--free-life" not in flags or "--isolated" not in flags or "--touch-preview" not in flags:
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,what:String)->bool:
	count+=1
	if not ok:errors+=1
	print("OK " if ok else "FAIL ",what,"" if ok else " / "+sim.message)
	return ok

func button(parent:Node,title:String)->Button:
	for b:Button in parent.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and not b.disabled and title in b.text:return b
	return null

func press(title:String)->bool:
	var b:=button(ui.content,title)
	if not check(b!=null,"按钮 "+title):return false
	b.pressed.emit()
	return true

func touch_route(title:String,cancelled:=false)->void:
	for i in 3:await process_frame
	var b:=button(game.routes,title)
	if not check(b!=null,"触屏确认框 "+title):return
	var at:=b.get_global_transform_with_canvas()*(b.size*.5)
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=1
		e.position=at
		e.pressed=down
		e.canceled=cancelled and not down
		root.push_input(e,true)
	await process_frame

func escape()->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=KEY_ESCAPE
		e.pressed=down
		root.push_input(e,true)

func snapshot()->Array:
	return [sim.people.duplicate(true),sim.teams.duplicate(true),sim.selected,sim.pace,sim.bag.dump(),
		sim.days.kitchen.save(),sim.days.river.save(),sim.days.river.party.duplicate(),sim.days.river.host,
		sim.days.diary.save(),sim.manual,sim.history.duplicate(),sim.dirty_dishes,sim.done.duplicate(true)]

func arrive(place:String)->bool:
	var group:Array=sim.team(sim.selected)
	var goal:Array=sim.Plan.PLACES[place]
	for n in 2400:
		sim.update(.075,Vector2.ZERO,true)
		if not sim.has_route(group):break
	for i in 3:sim.update(.05,Vector2.ZERO,true)
	game._update_view()
	ui.render()
	var ok:bool=not sim.has_route(group) and sim.actor().zone==goal[0] and sim.actor().p.distance_to(Vector2(goal[1],goal[2]))<.15
	if ok:walks+=1
	return check(ok,"按任务实走 "+place+" "+str(group)+" "+str(sim.actor().p))

func reload_at(stage:String)->bool:
	var teams:Array=sim.teams.duplicate(true)
	var tasks:Array=sim.people.map(func(a):return a.tasks.map(func(t):return t.label))
	var pos:Vector2=sim.actor().p
	var before:=[sim.bag.dump(),sim.days.kitchen.save(),sim.days.river.save(),sim.selected,sim.dirty_dishes]
	if ui.page!="":ui.show_page("")
	if not check(sim.save_at(SLOT) and sim.read_at(SLOT),"整档存读 "+stage):return false
	game.after.reset()
	game._update_view()
	ui.render()
	check(before==[sim.bag.dump(),sim.days.kitchen.save(),sim.days.river.save(),sim.selected,sim.dirty_dishes],"归属和计数不变 "+stage)
	return check(sim.teams==teams and sim.actor().p.distance_to(pos)<.002 and tasks==sim.people.map(func(a):return a.tasks.map(func(t):return t.label)),"队形与待办保留 "+stage)

func prepare()->bool:
	sim.choose_preset(1)
	sim.select(2)
	sim.visit("河畔草地")
	sim.select(0)
	ui.travel("厨房")
	if not arrive("厨房"):return false
	sim.select(2)
	if not arrive("河畔草地"):return false
	sim.select(0)
	var k=sim.days.kitchen
	var recipe:=Recipes.recipe("草莓奶油蛋糕")
	var need:Dictionary=sim.bag.kitchen_shortfall(0,Recipes.needs(recipe))
	for item in need:
		for n in need[item]:
			var ok:=false
			if Catalog.KITCHEN_ORDER.has(item):ok=k.order(sim,item)
			else:
				for shop in Catalog.SHOPS:
					if Catalog.sells(shop,item):
						ok=sim.bag.buy(0,item,shop)
						break
			if not check(ok,"备料 "+item):return false
	var id:int=k.cook(sim,recipe)
	if not check(id==0 and k.cut(id),"五块来自同一只蛋糕"):return false
	if not check(k.pack_meal(sim,[{"id":id,"slot":0},{"id":id,"slot":1}],0,"兔耳盒")
			and k.pack(sim,id,1,"竹编盒",0) and k.pack_meal(sim,[{"id":id,"slot":0}],2,"留饭","冰箱",1),"两只随身盒和外出伙伴的纸条留饭"):return false
	meals=k.save()
	return check(k.left(id)==1 and k.packs.size()==4 and k.entries[id].used==0,"厨房一块、随身三块、留饭一块")

func fishing()->bool:
	sim.select(2)
	sim.visit("雪灯桥")
	sim.select(0)
	ui.river_menu.open(ui,0)
	if not press("去河边钓鱼"):return false
	for i in 24:sim.update(.075,Vector2.ZERO,true)
	check(not sim.actor().tasks.is_empty(),"出发途中仍在走")
	var others:Array=sim.people.slice(2).duplicate(true)
	escape()
	check(not sim.has_route([0,1]) and sim.teams==PAIRS and sim.days.kitchen.save()==meals,"途中退出只停本队，饭盒随身")
	check(not sim.people[2].tasks.is_empty() and sim.people.slice(2)==others,"途中退出不影响另一队去雪灯桥")
	ui.river_menu.open(ui,0)
	if not press("去河边钓鱼"):return false
	for i in 60:sim.update(.075,Vector2.ZERO,true)
	if not reload_at("在途") or not arrive("河边钓鱼"):return false
	game.interact()
	if not press("小麦粒"):return false
	escape()
	check(sim.days.river.fisher<0 and sim.days.river.caught.is_empty(),"Esc 收线不记鱼获")
	game.interact()
	if not press("米香团"):return false
	if not reload_at("未提竿"):return false
	check(sim.days.river.fisher<0 and sim.days.river.book.is_empty(),"未提竿重进不发鱼")
	game.interact()
	if not press("叶片钩"):return false
	var river:River=sim.days.river
	for i in 130:
		sim.update(.05,Vector2.ZERO,true)
		if river.biting():break
	game.interact()
	if not check(not river.caught.is_empty() and ui.page=="河畔时光","实际等咬钩再提竿"):return false
	var fish:Dictionary=river.caught
	var stock:int=sim.bag.quantity(6,"鲜鱼")
	if not press("稍后再决定") or not reload_at("鱼获待定"):return false
	check(not river.decide(sim,true) and sim.bag.quantity(6,"鲜鱼")==stock,"旧账本不能给新档入鱼")
	game.interact()
	ui.river_menu._keep(true,fish)
	check(sim.days.river.caught==fish and sim.bag.quantity(6,"鲜鱼")==stock,"读档前的鱼获按钮失效")
	var pantry:Dictionary=sim.bag.dump()
	if not check(sim.bag.store_harvest("鲜鱼",sim.bag.MAX_AMOUNT-stock),"模拟冰箱已满"):return false
	if not press("带回厨房"):return false
	check("放不下" in sim.message and sim.days.river.caught==fish and sim.days.river.book.is_empty(),"入库失败保留原鱼，不先写鱼册")
	if not check(sim.bag.restore(pantry,sim.days.purse),"恢复原库存"):return false
	if not press("带回厨房"):return false
	check(not sim.days.river.decide(sim,false) and sim.bag.quantity(6,"鲜鱼")==stock+1 and sim.days.river.book[fish.species].kept==1,"只入冰箱和鱼册各一次")
	return check(sim.teams==PAIRS and sim.days.kitchen.save()==meals,"钓鱼后饭盒队伍不变")

func swim()->bool:
	if not press("去浅水湾") or not arrive("浅水湾"):return false
	if not check(sim.Swim.wet(sim.actor()),"入水"):return false
	sim.pace=0.
	var paused:=snapshot()
	game.interact()
	check(snapshot()==paused and sim.swim.splashed[0]==sim.Swim.NEVER and "让时间继续" in sim.message,"暂停不能泼水或打断任务")
	sim.pace=1.
	game.interact()
	check(sim.swim.splashed[0]==sim.time,"泼水")
	game.interact()
	check("水花落下" in sim.message,"连点有冷却提示")
	if not reload_at("浅水中"):return false
	ui.river_menu.open(ui,0)
	if not press("游回岸上") or not arrive("河畔草地"):return false
	check([0,1].all(func(i):return not sim.Swim.wet(sim.people[i]) and sim.swim.progress[i]==0. and sim.swim.splashed[i]==sim.Swim.NEVER),"两只上岸后不残留游泳与泼水")
	for n in 45:
		sim.update(.05,Vector2.RIGHT*3.,true)
		if sim.Swim.near_bay(sim.actor()) and not sim.Swim.wet(sim.actor()):break
	sim.update(.05,Vector2.ZERO,true)
	if not check(sim.Swim.near_bay(sim.actor()) and not sim.Swim.wet(sim.actor()),"从草地走到入水线前"):return false
	var mate:Dictionary=sim.people[1]
	for i in sim.TASK_LIMIT:sim.queue(1,mate.zone,mate.p,"同行采买 "+str(i))
	var full:=snapshot()
	game.interact()
	check("还有行程" in sim.message and snapshot()==full,"干岸互动不能清掉队友采买")
	ui.river_menu.open(ui,0)
	if not press("去浅水湾"):return false
	check("待办已满" in sim.message and snapshot()==full,"一人满载，全队不改")
	sim.people[1].tasks.pop_back()
	var kept:Array=mate.tasks.duplicate(true)
	if not press("去浅水湾"):return false
	check(mate.tasks.size()==24 and mate.tasks.slice(0,23)==kept and "待办末尾" in sim.message,"删一件后追加，原 23 件不变")
	if not arrive("浅水湾"):return false
	ui.river_menu.open(ui,0)
	if not press("本队回家") or not arrive("客厅"):return false
	return check(sim.teams==PAIRS and [0,1].all(func(i):return sim.people[i].zone==1) and [2,3].all(func(i):return sim.people[i].zone==0) and sim.days.kitchen.save()==meals,"游泳返程只带本队，外出者的饭仍留在家")

func gather()->bool:
	ui.river_menu.open(ui,2)
	if not press("去河畔野餐亭") or not arrive("河畔野餐亭"):return false
	sim.select(2)
	sim.visit("雪灯夜市")
	sim.select(0)
	game.interact()
	if not press("铺开红莓格") or not press("左格"):return false
	var original:=snapshot()
	if not press("等大家一起"):return false
	if not check(game.routes.visible,"跨队前弹确认"):return false
	var labels:String=str(game.routes.find_children("*","Label",true,false).map(func(l):return l.text))
	check("Bibi" in labels and "雪灯夜市" in labels and "随身便当" in labels,"确认列出伙伴与行程、便当去留")
	await touch_route("更改行程",true)
	check(game.routes.visible and snapshot()==original,"触摸中断不合队")
	await touch_route("保留原行程")
	check(not game.routes.visible and snapshot()==original and is_same(ui.river_menu.chosen,sim.days.kitchen.packs[1]),"取消后五人任务、余额、倍速、队形、选格、野餐布均不动")
	var pos:Vector2=sim.people[2].p
	for n in 20:sim.update(.05,Vector2.ZERO,true)
	check(sim.people[2].p.distance_to(pos)>.1 and not sim.people[2].tasks.is_empty(),"取消后别队继续去夜市")
	if not press("等大家一起"):return false
	await touch_route("更改行程")
	if not check(not game.routes.visible and sim.teams==[[0,1,2,3,4]] and sim.days.river.host==-1 and sim.days.kitchen.save()==meals,"确认后才重组，收布不扣餐"):return false
	return arrive("河畔野餐亭") and check(sim.people.all(func(a):return River.at_shelter(a)),"实走到亭，五只都到")

func picnic()->bool:
	game.interact()
	if not press("铺开薄荷格") or not press("左格") or not press("先不分"):return false
	check(ui.river_menu.chosen.is_empty() and sim.days.kitchen.save()==meals,"取消选格没有消耗")
	var old:Dictionary=sim.days.kitchen.packs[1]
	if not press("左格") or not reload_at("分食前"):return false
	game.interact()
	if not press("铺开薄荷格"):return false
	var k=sim.days.kitchen
	var river:River=sim.days.river
	check(river.party.size()==5 and ui.river_menu.chosen.is_empty() and not river.eat(sim,old,1),"重开后不认旧格")
	var packet:Dictionary=k.packs[1]
	check(not river.eat(sim,k.packs[2],1) and not river.eat(sim,packet.duplicate(),1),"不能拿同伴的盒或仿制格")
	sim.select(2)
	ui.rebuild()
	check(button(ui.content,"左格")==null and button(ui.content,"主格")==null and not river.eat(sim,k.packs[3],2) and not k.open_leave(sim,k.packs[3]),"野餐页不列家中留饭，收件人也不能远程吃")
	sim.select(0)
	ui.rebuild()
	if not press("左格"):return false
	sim.queue(1,0,sim.people[1].p,"准备离席")
	if not press("给 Bobo"):return false
	check("再分" in sim.message and k.save()==meals,"松手前对方已接任务，不扣格")
	sim.clear(1)
	sim.select(1)
	sim.queue(1,0,sim.people[1].p,"拿盒者离席")
	check(not river.eat(sim,k.packs[2],0) and k.save()==meals,"发起人已接任务也不能分食")
	sim.clear(1)
	sim.select(0)
	ui.rebuild()
	if not press("左格") or not press("给 Bobo"):return false
	check(k.entries[0].used==1 and k.entries[0].tasted==[1] and k.favorites.get(1)==0 and k.packs==[meals.packs[0],meals.packs[2],meals.packs[3]] and not river.eat(sim,packet,1),"同菜不同格，只扣左格，口味归 Bobo，连点无效")
	game.interact()
	if not press("主格") or not press("自己吃"):return false
	check(k.entries[0].used==2 and k.packs==[meals.packs[2],meals.packs[3]] and k.homecoming.waiting==meals.homecoming.waiting and k.homecoming.cards.is_empty(),"自己吃一格，别人的盒与纸条不动")
	game.interact()
	if not press("收起野餐布"):return false
	check(river.party.is_empty() and river.host<0 and river.serving<0,"收布清临时动作")
	game.interact()
	if not press("本队回家"):return false
	sim.minutes=1439.99
	for n in 50:sim.update(.075,Vector2.ZERO,true)
	check(sim.date==26 and sim.people[2].zone==0 and k.homecoming.waiting==meals.homecoming.waiting and k.homecoming.cards.is_empty(),"返程路上跨日，没归家也没开盒")
	if not reload_at("返程中") or not arrive("客厅"):return false
	return check(sim.people.all(func(a):return a.zone==1) and sim.days.kitchen.packs==[meals.packs[2],meals.packs[3]],"五人实走返家，余餐归属不变")

func late_box()->void:
	sim.select(2)
	ui.travel("冰箱")
	if not arrive("冰箱"):return
	var k=sim.days.kitchen
	var parcel:Dictionary=k.packs[1]
	check(not k.eat_pack(sim,1) and k.open_leave(sim,parcel) and not k.open_leave(sim,parcel),"收件人到冰箱亲手开盒一次")
	if not reload_at("已开未吃"):return
	k=sim.days.kitchen
	check(k.eat_pack(sim,1) and not k.eat_pack(sim,1) and k.homecoming.cards.size()==1,"只吃一份，只记一次谢意")
	if not reload_at("吃完"):return
	k=sim.days.kitchen
	check(k.entries[0].used==3 and k.left(0)==1 and k.packs==[meals.packs[2]] and k.homecoming.waiting.is_empty() and k.homecoming.cards.size()==1 and k.homecoming.cards[0].who==2 and k.homecoming.cards[0].sender==0,"五份守恒，三块已吃、厨房一块、Bobo 随身一块，回信归属不变")

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim=game.sim
	ui=game.ui
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=790.
	game.tale.complete()
	for person in sim.people:person.auto=false
	await process_frame
	if prepare() and fishing() and swim() and await gather() and picnic():late_box()
	check(walks==11 and count>=120,"完整行程覆盖")
	print("PARK_RETURN checks=",count," failures=",errors," walks=",walks)
	game.free()
	quit(1 if errors else 0)
