extends SceneTree
## 通过生活入口，实际抛竿、两种去留、装盒和分食。所有磁盘操作仅用临时存档。
const Life=preload("res://snow_street/life.tscn")
const Rules=preload("res://snow_street/river_days.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const FILE:="user://river-outings.cfg"
var game
var sim
var ui
var count:=0
var errors:=0

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "/builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,item:String)->void:
	count+=1
	if not ok:
		errors+=1
		if errors<15:print("FAIL ",item,"  ",sim.message)

func push(word:String)->bool:
	for b in ui.content.find_children("*","Button",true,false):
		if b.visible and not b.disabled and word in b.text:
			b.pressed.emit()
			return true
	return false

func walk(place:String)->void:
	ui.travel(place)
	for i in 2100:
		sim.update(.075,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty()):break
	for i in 3:sim.update(.05,Vector2.ZERO,true)
	game._update_view()
	ui.render()
	var goal:Array=sim.Plan.PLACES[place]
	check(sim.actor().zone==goal[0] and sim.actor().p.distance_to(Vector2(goal[1],goal[2]))<.15,"实走 "+place)

func cast()->void:
	game.interact()
	check(ui.page=="河畔时光","在岸边互动")
	check(push("米香团") and ui.page=="" and sim.days.river.fisher==sim.selected,"选择鱼饵抛竿")
	if sim.days.river.fisher<0:return
	for i in 130:
		sim.update(.05,Vector2.ZERO,true)
		if sim.days.river.biting():break
	game._update_view()
	ui.render()
	check(game.art.outside_day.rod.visible and game.art.outside_day.float_root.position.y<Rules.Park.WATER_Y+.06,"咬钩与浮漂")
	check(sim.days.river.biting(),"进入提竿计时")
	game.interact()
	check(ui.page=="河畔时光" and not sim.days.river.caught.is_empty(),"从游戏互动提竿")

func recover()->void:
	var record:Dictionary=sim.days.river.save()
	if ui.page!="":ui.show_page("")
	check(sim.save_at(FILE) and sim.read_at(FILE),"进度复开")
	check(sim.days.river.save()==record,"恢复鱼册与去留")
	game.after.reset()
	game._update_view()
	ui.render()

func ledger()->void:
	var river:Rules=sim.days.river
	var before:=river.save()
	var row:=before.duplicate(true)
	row.casts=0
	check(not river.restore(row) and river.save()==before,"矛盾账目回滚")
	for invalid in [7,"0",null,1.]:
		row=before.duplicate(true)
		row.book[invalid]={"who":0,"first":20261225,"kept":1,"released":0,"max":7}
		check(not river.restore(row),"非法鱼种")
	row=before.duplicate(true)
	row["catch"]={"species":0,"cm":7,"who":4,"day":20260229}
	check(not river.restore(row),"拒绝假闰日")
	var copy:Dictionary=sim.days.save()
	copy.erase("river")
	var dst=sim.Days.new()
	check(dst.restore(copy) and dst.river.book.is_empty(),"无河岸字段旧存档")
	var all:={}
	for k in 100:
		sim.minutes=[795.,801.,1275.,864.][k%4]
		check(river.cast(sim,k%3),"抛竿 %d"%k)
		river.update(sim,river.delay)
		check(river.reel(sim),"提竿 %d"%k)
		if not river.caught.is_empty():all[river.caught.species]=true
		check(river.decide(sim,false),"放生 %d"%k)
	check(all.size()==Rules.FISH.size(),"六种都能遇见")
	check(Rules.new().restore(river.save()),"完整图鉴可以读回")
	sim.minutes=815.

func run()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim=game.sim
	ui=game.ui
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=770.
	game.tale.complete()
	for i in 5:
		sim.clear(i)
		sim.people[i].auto=false
	check(not sim.days.river.cast(sim,1),"不能隔空垂钓")
	walk("河边钓鱼")
	if not Rules.on_bank(sim.actor()):
		game.free()
		quit(1)
		return
	var river:Rules=sim.days.river
	check(river.cast(sim,0),"抛竿")
	sim.pace=0.
	for i in 12:sim.update(.1,Vector2.ZERO,true)
	check(river.waited==0. and not river.reel(sim),"暂停无误收和超时")
	sim.pace=2.
	for i in 10:sim.update(.05,Vector2.ZERO,true)
	check(is_equal_approx(river.waited,.5) and not river.reel(sim) and river.caught.is_empty(),"快进不缩短窗口，提前收竿无奖")
	sim.pace=1.
	check(river.cast(sim,2),"再次抛竿")
	for i in 113:sim.update(.1,Vector2.ZERO,true)
	check(river.fisher<0 and river.book.is_empty(),"错过窗口没有奖励")
	check(river.cast(sim,2),"换人前抛竿")
	sim.select(1)
	sim.update(.05,Vector2.ZERO,true)
	check(river.fisher<0,"换人收起竿线")
	sim.select(0)
	var stock:int=sim.bag.items(6).get("鲜鱼",0)
	cast()
	if sim.days.river.caught.is_empty():
		game.free()
		quit(1)
		return
	recover()
	game.interact()
	check(push("放回河里") and not sim.days.river.decide(sim,true),"放生后不能再带走")
	check(sim.bag.items(6).get("鲜鱼",0)==stock,"放生不增加食材")
	ui.show_page("")
	cast()
	check(push("带回厨房") and sim.bag.items(6).鲜鱼==stock+1,"带走只入库一份")
	recover()
	check(not sim.days.river.decide(sim,true) and sim.bag.items(6).鲜鱼==stock+1,"读档不重复")
	ledger()
	walk("厨房")
	var kitchen=sim.days.kitchen
	var id:int=kitchen.cook(sim,Recipes.recipe("胡萝卜浓汤"))
	check(id>=0 and kitchen.pack(sim,id,0,"兔耳盒",1),"在家做好便当")
	if kitchen.packs.is_empty():
		game.free()
		quit(1)
		return
	walk("河畔野餐亭")
	game.interact()
	check(push("铺开红莓格") and sim.days.river.party.size()==5,"五只一起铺布")
	check(push("晴天格") and push("木托盘"),"更换餐具和野餐布")
	for i in 11:sim.update(.05,Vector2.ZERO,true)
	game._update_view()
	if game.art.outside_day.mat:check(game.art.outside_day.mat.visible,"实景铺开野餐布")
	else:check(false,"未能铺开")
	var parcel:Dictionary=kitchen.packs.front()
	check(push("兔耳盒") and push("给 Bobo"),"把便当分给 Bobo")
	check(not sim.days.river.eat(sim,parcel,1) and kitchen.packs.is_empty(),"不能重复吃")
	check(kitchen.entries[id].tasted.has(1) and not kitchen.entries[id].tasted.has(0),"偏爱归吃便当的伙伴")
	check(sim.days.river.dates.size()==1,"留下野餐日期")
	recover()
	check(sim.days.river.mat==2 and sim.days.river.dishes==2 and sim.days.river.host==-1,"保留选择，离席收布")
	check(sim.days.kitchen.packs.is_empty() and sim.days.kitchen.left(id)==0,"消耗不会回滚")
	print("RIVER_OUTINGS ",count," checks ",errors," failures")
	game.free()
	quit(1 if errors else 0)
