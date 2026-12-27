extends RefCounted
## 厨艺从本人实际动过手的成品推导。一起做菜两只都能学，试吃、点开菜单、给成品改名字不会加次数。
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Choices=preload("res://snow_street/friend_habits_choices.gd")
const MIX_AFTER:=3

# 同一份菜，五只会想到不同的小变化。顺序与 HEROES 一致。
const TOP_UP:=["土豆","玉米","蘑菇","番茄","胡萝卜"]
const MORE_FRUIT:=["苹果","草莓","蜜橘","红提","柚子"]
const MIDDLE:=["奶油","草莓","苹果","浓可可","胡萝卜"]
const CHANGE:={
	"煮汤":["留块","慢炖","打细","留块","打细"],
	"煎炒":["焦边","嫩煎","嫩煎","卷起","焦边"],
	"烘烤":["金黄","浅烤","浅烤","酥脆","金黄"],
	"压模":["小兔","星星","雪花","小兔","星星"],
	"搅打":["多留果粒","半留果粒","细滑","多留果粒","半留果粒"],
	"热饮":["慢煮","温热","温热","慢煮","慢煮"],
	"蒸煮":["弹牙","软糯","软糯","弹牙","软糯"],
	"拌装":["切片","捏圆","切丁","捏圆","切丁"]}
const FINISH_NOTES:={
	"留块":"留几块，咬开还有汤。","慢炖":"再慢一点，让味道炖进去。","打细":"把汤打得滑滑的。",
	"嫩煎":"想留一点软嫩的口感。","焦边":"边边煎脆一点吧。","卷起":"卷好再切，一圈一圈的。",
	"金黄":"烤到刚好金黄。","浅烤":"浅浅烤一下，留住奶香。","酥脆":"我想听咔嚓一声！",
	"星星":"给我一颗能吃的星星。","小兔":"小兔形的，先咬哪只耳朵？","雪花":"这片雪花可不会化。",
	"细滑":"打匀一点，用细吸管喝。","半留果粒":"有一半果肉就好。","多留果粒":"最后一口也想咬到果粒。",
	"温热":"温温的，刚好捧在手里。","慢煮":"小火慢慢煮，香味会浓一点。",
	"软糯":"再软糯一点就好了。","弹牙":"我喜欢有嚼劲的。",
	"切片":"切成薄片，我来摆。","切丁":"切小块吧，一勺刚好。","捏圆":"试试圆滚滚的。"}

static func _ingredient(p:Dictionary,who:int)->String:
	if p.items.size()>=8:return ""
	if p.method=="煮汤" and Recipes.any_of(p.items,Recipes.VEGETABLES) and not Recipes.any_of(p.items,Recipes.FRUIT):
		# 浓汤多放第三种配菜就会改变菜名。保留胡萝卜和牛奶的主味。
		if p.items.has_all(["胡萝卜","牛奶"]) and p.items.size()>=4:return ""
		return TOP_UP[who]
	if p.method=="煎炒" and p.items.has("米饭") and not Recipes.any_of(p.items,Recipes.FRUIT):
		return TOP_UP[who]
	if p.method in ["搅打","拌装"] and Recipes.any_of(p.items,Recipes.FRUIT):
		# 柑橘放进沙拉。奶饮优先多放一点原本的水果。
		if p.method=="搅打" and p.items.has("牛奶"):
			for item in Recipes.FRUIT:
				if p.items.has(item):return item
		if not Recipes.any_of(p.items,Recipes.VEGETABLES):return MORE_FRUIT[who]
	return ""

static func _finish(p:Dictionary,who:int)->Dictionary:
	var opts:Array=Recipes.METHODS[p.method].duplicate()
	opts.erase(p.finish)
	if not p.items.has("鸡蛋"):opts.erase("卷起")
	if not p.items.has("米饭"):opts.erase("捏圆")
	if p.method=="搅打" and not Recipes.any_of(p.items,Recipes.FRUIT+Recipes.VEGETABLES):return {}
	if opts.is_empty():return {}
	var wanted:String=CHANGE[p.method][who]
	var plan:Dictionary=p.duplicate(true)
	plan.finish=wanted if wanted in opts else opts[who%opts.size()]
	return {"plan":plan,"change":"试试"+plan.finish,"words":FINISH_NOTES[plan.finish]}

static func variation(p:Dictionary,who:int)->Dictionary:
	if who not in range(5) or not Recipes.valid(p):return {}
	var dish:String=Recipes.resolve(p).dish
	if not Recipes.table_food(dish) or dish==Recipes.CUP:return {}
	var plan:Dictionary=p.duplicate(true)
	if Recipes.is_base(p):
		var middle:String=MIDDLE[who]
		if middle==p.filling:middle=MIDDLE[(who+1)%MIDDLE.size()]
		plan.filling=middle
		return {"plan":plan,"change":middle+"夹心","words":"把"+middle+"藏在里面，切开再告诉大家。"}
	var key:=_ingredient(p,who)
	if key=="" or (p.items.has(key) and key not in Recipes.FRUIT) or p.items.get(key,0)>=6:
		return _finish(p,who)
	plan.items[key]=int(p.items.get(key,0))+1
	var result:=Recipes.resolve(plan)
	if result.is_empty() or not Recipes.table_food(result.dish):return _finish(p,who)
	var words:String={"玉米":"咬到玉米粒的时候，会不会更甜？","蘑菇":"放两片蘑菇试试，闻起来会很香。",
		"番茄":"加点红色，拍起来一定好看！","胡萝卜":"胡萝卜切小丁，我来！",
		"土豆":"加点土豆，给我留一大勺。"}.get(key,"想多吃一口"+key+"。")
	return {"plan":plan,"change":("多放" if p.items.has(key) else "加")+key+" ×1","words":words}

# 回信从纸条和真实做过的菜推导。同一天不催，换人和反复翻页也不会换一个回答。
# 先找当时跟留方人配合过的搭档。没一起做过这道菜时，按平常的结伴关系来。
static func fridge_reply(clip:Dictionary,entries:Array,today:int)->Dictionary:
	if clip.is_empty() or clip.secret or clip.base>=0 or clip.date>=today:return {}
	var writer:int=Choices.FAVORITE[clip.who]
	for i in range(entries.size()-1,-1,-1):
		var cooked:Dictionary=entries[i]
		var prepared:int=cooked.get("prepared",0)
		if prepared<=0 or prepared>clip.date or cooked.helper<0:continue
		if clip.who not in [cooked.chef,cooked.helper] or cooked.plan!=clip.plan:continue
		writer=cooked.helper if cooked.chef==clip.who else cooked.chef
		break
	var idea:=variation(clip.plan,writer)
	if idea.is_empty() or idea.plan==clip.plan or not Recipes.valid(idea.plan):return {}
	if not Recipes.table_food(Recipes.resolve(idea.plan).dish):return {}
	idea.who=writer
	idea.made=-1
	idea.tasted=false
	idea.answer=_reply_words(clip.plan,idea.plan)
	# 做到一半或只是同名不算。就算后来又开过一锅，也记住已经尝到的那一次。
	for i in range(entries.size()-1,-1,-1):
		var entry:Dictionary=entries[i]
		var date:int=entry.get("prepared",0)
		if date<=clip.date or date>today or entry.plan!=idea.plan:continue
		if idea.made<0:idea.made=i
		if writer in entry.tasted:
			idea.tasted=true
			idea.made=i
			break
	return idea

static func _reply_words(original:Dictionary,changed:Dictionary)->String:
	if changed.filling!=original.filling:return "切到这一块啦，里面藏着"+changed.filling+"！"
	if changed.finish!=original.finish:
		if changed.method=="压模":return "是我想要的"+changed.finish+"！有点舍不得咬啦。"
		return "就是我想的那种口感。下次还这样做好不好？"
	for item in changed.items:
		if changed.items[item]>original.items.get(item,0):
			return "尝到"+item+"啦！我就等着这一口。"
	return "冰箱上那张小纸条，真的变成一盘菜啦！"

# 只认同一只确实尝过的两份配方。翻页或打开建议不产生记录。
static func recognize(book,id:int,who:int)->String:
	if id<1 or id>=book.entries.size() or who not in book.entries[id].tasted:return ""
	var current:Dictionary=book.entries[id].plan
	for previous in range(id-1,maxi(-1,id-25),-1):
		var other:Dictionary=book.entries[previous]
		if who not in other.tasted or other.plan.method!=current.method:continue
		var idea:=variation(other.plan,who)
		if idea.is_empty() or idea.plan!=current:continue
		if current.filling!=other.plan.filling:return " 一切开就笑了。这一层果然藏了"+current.filling+"！"
		if current.finish!=other.plan.finish:
			if current.method=="压模":return " 认出来了。上次是"+other.plan.finish+"，今天是"+current.finish+"！"
			return " 还记得上次的做法。换成"+current.finish+"，一口就能尝出来。"
		for item in current.items:
			if current.items[item]>other.plan.items.get(item,0):
				return " 尝出来了！和上次比，这回多放了"+item+"。"
	return ""

# 厨房首页只换一张纸签。复做用手记里的实际配比，手写的夹心和裱花也随配方带回。
static func _ready(sim,plan:Dictionary)->bool:
	var needs:=Recipes.needs(plan)
	for item:String in needs:
		if sim.bag.kitchen_stock(sim.selected,item)<needs[item]:return false
	return true

static func favorite(sim,book,seed:int)->Dictionary:
	var ready:=[]
	for who in 5:
		if not book.favorites.has(who):continue
		var entry:Dictionary=book.entries[book.favorites[who]]
		if who not in entry.tasted or Recipes.failed_bake(entry.plan) or not _ready(sim,entry.plan):continue
		ready.append({"tag":sim.HEROES[who]+" 喜欢的做法","plan":entry.plan})
	return ready[seed%ready.size()] if not ready.is_empty() else {}

static func next_try(sim,book,seed:int)->Dictionary:
	# 已照着做过的建议不重复提。只回顾最近的几锅，不扫描整本手记。
	var recent:=[]
	for i in range(book.entries.size()-1,maxi(-1,book.entries.size()-7),-1):
		var e:Dictionary=book.entries[i]
		recent.append(e.plan)
		if e.tasted.is_empty():continue
		for j in e.tasted.size():
			var who:int=e.tasted[(seed+j)%e.tasted.size()]
			if who==sim.selected:continue
			var idea:=variation(e.plan,who)
			if idea.is_empty() or idea.plan in recent or not _ready(sim,idea.plan):continue
			return {"tag":sim.HEROES[who]+" 的主意　·　"+idea.change,"plan":idea.plan}
	return {}

static func learned(book,who:int)->Dictionary:
	var results:={}
	if who not in range(5):return results
	for id in book.entries.size():
		var entry:Dictionary=book.entries[id]
		if who!=entry.chef and who!=entry.helper:continue
		var dish:String=Recipes.resolve(entry.plan).dish
		if not Recipes.table_food(dish):continue
		var n:int=results.get(dish,{}).get("count",0)
		results[dish]={"count":n+1,"id":id}
	return results

static func best(list:Dictionary)->Array:
	var names:=list.keys()
	names.sort_custom(func(a,b):
		var x:Dictionary=list[a]
		var y:Dictionary=list[b]
		if x.count!=y.count:return x.count>y.count
		return x.id>y.id)
	return names.slice(0,3)

static func _kind(plan:Dictionary,dish:String)->String:
	if plan.method in ["热饮","搅打","煮汤"]:return "喝的"
	if plan.method=="压模" or Recipes.is_base(plan) or dish in [
		"巧克力曲奇","奶香布丁","苹果派","奶油泡芙","肉桂卷","水果杯","草莓大福","暖水果拼盘","苹果兔子"]:return "甜的"
	if Recipes.any_of(plan.items,["米饭","意面","面粉","燕麦","麦穗吐司"]):return "主食"
	return "小菜"

static func _food(book,id:int)->Dictionary:
	var e:Dictionary=book.entries[id]
	var dish:String=Recipes.resolve(e.plan).dish
	return {"id":id,"dish":dish,"kind":_kind(e.plan,dish)}

static func _stock(book,reserved:Array)->Array:
	var choices:=[]
	for i in range(book.entries.size()-1,-1,-1):
		var e:Dictionary=book.entries[i]
		var info:=Recipes.resolve(e.plan)
		if not Recipes.table_food(info.dish) or (info.portions>1 and not e.cut):continue
		if book.left(i)<=reserved.count(i):continue
		choices.append(i)
	return choices

# 只读料理台未预留的份量。先看收饭人的口味，再尽量挑主食、蔬菜、甜点等不同种类。
# 只把建议交给装盒画面，玩家确认以后才由 KitchenBook 核对并登记。
static func propose(book,who:int,recipient:int,filled:Array)->Array:
	var result:=[]
	if filled.size()>=3 or recipient not in range(5) or learned(book,who).size()<MIX_AFTER:return result
	if filled.is_empty():return result
	var kinds:={}
	var names:={}
	for id in filled:
		if not id is int or id<0 or id>=book.entries.size():return []
		var food:=_food(book,id)
		kinds[food.kind]=true
		names[food.dish]=true
	var favorite:int=book.favorites.get(recipient,-1)
	var liked:Dictionary=book.entries[favorite].plan if favorite>=0 and favorite<book.entries.size() else {}
	var pool:=[]
	for id:int in _stock(book,filled):
		var food:=_food(book,id)
		if names.has(food.dish):continue
		var entry:Dictionary=book.entries[id]
		food.loved=entry.plan==liked
		food.harvest=entry.has("harvest")
		pool.append(food)
	while filled.size()+result.size()<3:
		var winner:={}
		var top:=-1
		for candidate:Dictionary in pool:
			if names.has(candidate.dish):continue
			var points:=12*int(candidate.loved)+7*int(not kinds.has(candidate.kind))
			points+=3*int(not kinds.has("主食") and candidate.kind=="主食")+int(candidate.harvest)
			if points>top:
				top=points
				winner=candidate
		if winner.is_empty():break
		kinds[winner.kind]=true
		names[winner.dish]=true
		result.append(winner.id)
	return result
