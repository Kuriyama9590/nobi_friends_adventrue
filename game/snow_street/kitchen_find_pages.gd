extends RefCounted
const Finds=preload("res://snow_street/kitchen_finds.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const INK:="285c4a"
const EMPTY:={
	"灵感":"小纸条上的菜都做过啦。给其中一道换个做法吧。",
	"能试的":"手头的食材还配不齐新菜。可以先翻翻灵感。",
	"做过的":"试出一道家常菜，这里就会记下你的做法。"
}

static func _detail(k,seen:Dictionary)->void:
	var ui=k._ui
	var name:String=k.clue
	var hint:Array=Finds.CLUES[name]
	if seen.has(name):
		var id:int=seen[name]
		var record:Dictionary=k._book.entries[id]
		k._label(k._caption(record),INK,true)
		k._picture(record.plan,record.cut)
		k._label(k._sim.HEROES[record.chef]+" 上次用的是　"+k._amounts(Recipes.needs(record.plan)))
		k._button(ui.content,"照我的配比改良",k._open_plan.bind(record.plan),true)
		k._link("看看上次的成品",k._open_entry.bind(id))
	else:
		k._label(hint[2],INK,true)
		k._label(hint[3])
		if name in ["苹果夹心蛋糕","双层奶油蛋糕"]:
			ui.daily._line("从蛋糕胚开始","蛋糕",k._open_plan.bind(Recipes.recipe(Recipes.BASE_NAME)),"自己选夹心",true)
		else:
			ui.daily._line("我来配","家庭厨房",k._open_plan.bind(Recipes.plan(hint[0],{})),hint[0],true)
		k._link("想看看一种配法",k._open_plan.bind(Finds.example(name)))
	k._link("再翻一翻",k._clue.bind(""))

static func page(k)->void:
	var ui=k._ui
	var sim=k._sim
	var seen:=Finds.discoveries(k._book)
	if Finds.CLUES.has(k.clue):
		_detail(k,seen)
		return
	var tabs:HBoxContainer=ui.bar(ui.content)
	for tab:String in ["灵感","能试的","做过的"]:
		ui.button(tabs,tab,k._finds.bind(tab,0),k.finds_mode==tab)
	var names:=[]
	var ready:={}
	var fresh:=[]
	var stocked:=[]
	for name:String in Finds.CLUES:
		if seen.has(name):
			if k.finds_mode=="做过的":names.append(name)
			continue
		if k.finds_mode=="做过的":continue
		var costs:=Recipes.needs(Finds.example(name))
		if not k._short(costs).is_empty():
			if k.finds_mode!="能试的":names.append(name)
		elif not sim.bag.preview_harvest(sim.selected,costs).is_empty():
			ready[name]="有自家收成"
			fresh.append(name)
		else:
			ready[name]="备齐了"
			stocked.append(name)
	if k.finds_mode=="做过的":
		names.sort_custom(func(a,b):return seen[a]>seen[b])
	else:
		names=fresh+stocked+names
	if names.is_empty():k._label(EMPTY[k.finds_mode])
	var last:=maxi(0,(names.size()-1)/5)
	k.finds_page=mini(last,k.finds_page)
	for i in range(k.finds_page*5,mini(names.size(),k.finds_page*5+5)):
		var name:String=names[i]
		var hint:Array=Finds.CLUES[name]
		var detail:String=ready.get(name,hint[0])
		var icon:="喝茶" if hint[0] in ["热饮","搅打"] else ("蛋糕" if hint[0] in ["压模","烘烤"] else "餐点")
		if seen.has(name):detail=sim.HEROES[k._book.entries[seen[name]].chef]
		elif detail=="有自家收成":icon="菜园" if not hint[1].has("鲜鱼") else "钓鱼"
		var plan:Dictionary=k._book.entries[seen[name]].plan if seen.has(name) else {}
		k._recipe_line(name if seen.has(name) else hint[2],icon,k._clue.bind(name),detail,plan)
	var nav:HFlowContainer=k._flow()
	if k.finds_page>0:k._link("上一页",k._finds.bind(k.finds_mode,k.finds_page-1),nav)
	k._link("回到食谱",k._go.bind("食谱"),nav)
	if k.finds_page<last:k._link("下一页",k._finds.bind(k.finds_mode,k.finds_page+1),nav)
