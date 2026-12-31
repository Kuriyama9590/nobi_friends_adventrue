extends RefCounted
## 只存玩家是否还想做这一顿。原料、餐桌、饭盒都从各自账本查询。
const KEY:="breakfast_goal"
const SOUP:="胡萝卜浓汤"
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Stock=preload("res://snow_street/kitchen_stock_page.gd")

static func status(sim)->String:
	var state=sim.done.get(KEY,"")
	return state if state in ["active","folded","later"] and sim.days.daily_home() else ""

static func set_goal(sim,state:String)->void:
	if not sim.days.daily_home():return
	sim.done[KEY]=state
	sim.days.wave+=1

static func select(sim,plan:Dictionary)->void:
	if not sim.days.daily_home() or not Recipes.valid(plan):return
	if Recipes.resolve(plan).dish==SOUP:
		if status(sim) in ["","later"]:set_goal(sim,"active")
	elif status(sim) in ["active","folded"]:
		set_goal(sim,"later")

static func ate(sim,food:String)->void:
	if food==SOUP and status(sim)!="":set_goal(sim,"done")

static func ready_id(sim)->int:
	var book=sim.days.kitchen
	for id in range(book.entries.size()-1,-1,-1):
		if book.left(id)>0 and Recipes.resolve(book.entries[id].plan).dish==SOUP:return id
	return -1

static func stamp(sim)->Array:
	var state:=status(sim)
	if state not in ["active","folded"]:return [state]
	var book=sim.days.kitchen
	var counts:=[state,sim.bag.quantity(7,SOUP),book.entries.size(),book.packs.size(),book.portion_revision,Stock.milk_runner(sim)]
	for row:Dictionary in book.homecoming.waiting:
		if row.has("unsealed"):counts.append([row.who,sim.people[row.who].zone in [1,2],row.unsealed])
	for item in ["胡萝卜","牛奶"]:
		for box in 7:counts.append(sim.bag.quantity(box,item))
	return counts

static func focus(sim)->Dictionary:
	var table:bool=sim.bag.quantity(7,SOUP)>0
	if table:return _goal("浓汤已上桌，一起吃吧","去餐桌分汤","餐桌")
	if ready_id(sim)>=0:return _goal("浓汤出锅了，一起吃吧","回料理台分汤","出锅")
	var book=sim.days.kitchen
	var other:Dictionary={}
	for parcel:Dictionary in book.packs:
		if Recipes.resolve(book.entries[parcel.id].plan).dish!=SOUP:continue
		if parcel.who==sim.selected:return _packed(sim,parcel)
		if other.is_empty():other=parcel
	if not other.is_empty():return _packed(sim,other)
	var missing:Dictionary=sim.bag.kitchen_shortfall(sim.selected,{"胡萝卜":2,"牛奶":1})
	if missing.is_empty():return _goal("一起煮锅胡萝卜浓汤吧","胡萝卜和牛奶都齐了","冰箱")
	var names:=PackedStringArray()
	for item in missing:
		var left:int=missing[item]
		for who in 5:
			if who==sim.selected:continue
			var stock:int=sim.bag.quantity(who,item)
			if stock<=0:continue
			return _goal("浓汤还差"+item,sim.HEROES[who]+" 带着"+item,"冰箱")
		if item=="牛奶":
			var runner:=Stock.milk_runner(sim)
			if runner>=0:return _goal("浓汤还差牛奶",sim.HEROES[runner]+" 正在买牛奶","冰箱")
		names.append(item+" ×"+str(left))
	return _goal("一起煮锅胡萝卜浓汤吧","还差"+"、".join(names),"冰箱")

static func _packed(sim,parcel:Dictionary)->Dictionary:
	var who:String=sim.HEROES[parcel.who]
	if not parcel.has("place"):return _goal("浓汤装好了","在 "+who+" 的饭盒里","饭盒")
	var place:String=parcel.place
	var opened:bool=sim.days.kitchen.homecoming._match(parcel).get("unsealed",0)>0
	var goal:Dictionary
	if sim.selected==parcel.who:
		goal=_goal("有人给你留了浓汤","去"+place+"旁"+("吃这份汤" if opened else "打开饭盒"),"饭盒")
	elif opened:
		goal=_goal(who+" 已经打开了饭盒","留在"+place+"的浓汤还没吃完","饭盒")
	elif sim.people[parcel.who].zone in [1,2]:
		goal=_goal(who+" 回来啦","等 "+who+" 到"+place+"旁打开饭盒","饭盒")
	else:
		goal=_goal("浓汤装好了","留在"+place+"，等 "+who+" 回来","饭盒")
	goal["reserved"]=place
	return goal

static func _goal(line:String,detail:String,step:String)->Dictionary:
	return {"place":"厨房","line":line,"detail":detail,"step":step}
