extends RefCounted
const Breakfast=preload("res://snow_street/breakfast.gd")
var portion_revision:=0
## 料理台只保留尚未分出的份数。装盒是预留一份，上桌则彻底转给旧账本。
## entries 的下标是稳定的制作编号。菜名与口味永远由计划重算，自取名只用于展示。
const Recipes = preload("res://snow_street/kitchen_recipes.gd")
const Pantry = preload("res://snow_street/pantry.gd")
const Homecoming = preload("res://snow_street/kitchen_homecoming.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const Practice = preload("res://snow_street/kitchen_practice.gd")
const Finds = preload("res://snow_street/kitchen_finds.gd")
const BOXES := ["竹编盒","兔耳盒","留饭"]
const SLOT_NAMES := ["主格","左格","右格"]
var entries:Array = []
var packs:Array = []
var favorites:Dictionary = {}
var fridge:Dictionary = {}
var homecoming:=Homecoming.new()
var error := ""

func update(sim,dt:float) -> void:
	homecoming.update(sim,self,dt)

func home_hint(sim) -> String:
	return homecoming.hint(sim)

func _fail(reason:String) -> bool:
	error = reason
	return false

func _entry(id:int) -> Dictionary:
	return entries[id] if id>=0 and id<entries.size() else {}

# 日记只索引真实的开锅日期。同名菜可做出不同味道，不能靠菜名或日记文字猜是哪一份。
func cooked_on(day:int) -> Array[int]:
	var ids:Array[int]=[]
	if not Diary._date_ok(day):return ids
	for i in range(entries.size()-1,-1,-1):
		if entries[i].get("prepared",0)==day:ids.append(i)
	return ids

func at_counter(sim) -> bool:
	var place:Array = sim.Plan.PLACES["厨房"]
	var actor:Dictionary = sim.actor()
	return actor.zone==place[0] and actor.p.distance_to(Vector2(place[1],place[2]))<2.5

func _note(sim,people:Array,words:String) -> void:
	sim.days.diary.record(sim,"厨房",people,words)
	sim.note(words)

func _present(sim,who:int) -> bool:
	return who in range(5) and sim.nearby(sim.selected,who) and sim.people[who].busy!="睡觉"

func _local(entry:Dictionary,ingredients:Dictionary)->String:
	if ingredients.is_empty():return ""
	if not entry.has("harvest"):entry.harvest={}
	for item in ingredients:entry.harvest[item]=int(entry.harvest.get(item,0))+ingredients[item]
	return "用上了"+Pantry.harvest_note(ingredients)+"。"

static func _valid_relay(record:Variant,chef:int,helper:int,dish:String)->bool:
	return record is Dictionary and record.size()==2 and record.has_all(["ladle","helped"]) \
		and record.ladle is int and record.ladle in [chef,helper] and record.helped is bool \
		and helper in range(5) and chef!=helper and dish=="胡萝卜浓汤"

func cook(sim, plan:Dictionary, helper:=-1, relay:Dictionary={}) -> int:
	error=""
	var receipt:={}
	if not at_counter(sim):
		error="先回到厨房吧。"
	elif not Recipes.valid(plan):
		error="选好做法和原料，每种最多六份，共八种。"
	elif helper!=-1 and (helper==sim.selected or not _present(sim,helper)):
		error="搭档不在身边，换一位或自己做吧。"
	elif not relay.is_empty() and not _valid_relay(relay,sim.selected,helper,Recipes.resolve(plan).get("dish","")):
		error="分工变了，先和伙伴重新接一勺吧。"
	elif not sim.bag.take_ingredients(sim.selected,Recipes.needs(plan),receipt):
		error=sim.bag.error
	if error!="":
		return -1
	var result := Recipes.resolve(plan)
	var id := entries.size()
	var made:=plan.duplicate(true)
	if result.dish==Recipes.SUNKEN:
		made.filling=""
		made.decor=[]
		made.erase("art")
	entries.append({"plan":made,"chef":sim.selected,"helper":helper,"title":"","prepared":Diary.day(sim),
		"cut":false,"used":0,"tasted":[],"prints":[]})
	var cooks:Array = [sim.selected]
	if helper>=0:
		cooks.append(helper)
	if not relay.is_empty():entries[id].relay=relay.duplicate()
	sim.done["烹饪"]=true
	var source:=_local(entries[id],receipt)
	var action:="做了" if relay.is_empty() else "一起接力做了"
	_note(sim,cooks,action+result.dish+("，先放在料理台上。" if result.dish!=Recipes.DARK else "，锅里咕嘟咕嘟冒起怪泡。")+source)
	return id

func rescue(sim,id:int) -> bool:
	var entry:=_entry(id)
	if entry.is_empty() or not at_counter(sim) or left(id)!=1 or Recipes.resolve(entry.plan).dish!=Recipes.SUNKEN:
		return _fail("要用还没处理过的塌陷蛋糕胚。")
	var receipt:={}
	if not sim.bag.take_ingredients(sim.selected,{"苹果":1},receipt):return _fail(sim.bag.error)
	entry.plan.bake.rescued=true
	error=""
	_note(sim,[sim.selected],"把塌下来的蛋糕掰碎，和苹果丁叠成了一杯甜点。"+_local(entry,receipt))
	return true

func order(sim,item:String) -> bool:
	if not at_counter(sim):return _fail("先回厨房看订货单。")
	if not sim.bag.kitchen_order(sim.selected,item):return _fail(sim.bag.error)
	sim.note(item+"送到了，已放进冰箱。")
	error=""
	return true

# 已出炉的胚只补夹心和装饰。取料前与订货前都要确认胚仍可用。
func _plain_base(id:int,plan:Dictionary)->bool:
	var entry:=_entry(id)
	if entry.is_empty() or left(id)<=0 or entry.cut or not Recipes.is_base(plan):return false
	var old:Dictionary=entry.plan
	return Recipes.cake_body(old) and old.filling=="" and old.mold==plan.mold \
		and old.finish==plan.finish and old.get("bake",{})==plan.get("bake",{})

# 这是当前配方的一张预览单，不进存档。同行人的背包、在路上的包裹与地里的菜都不算到货。
func ticket(sim,plan:Dictionary,base_id:=-1)->Dictionary:
	if not Recipes.valid(plan) or base_id< -1 or (base_id>=0 and not _plain_base(base_id,plan)):return {}
	var needs:=Recipes.needs(plan,base_id>=0)
	var missing:Dictionary=sim.bag.kitchen_shortfall(sim.selected,needs)
	var pack:={}
	var count:=0
	for item in missing.keys():
		if not Pantry.Catalog.KITCHEN_ORDER.has(item):continue
		pack[item]=missing[item]
		count+=int(missing[item])
		missing.erase(item)
	if pack.is_empty():return {}
	return {"who":sim.selected,"base":base_id,"plan":plan.duplicate(true),"needs":needs,"items":pack,"count":count,
		"cost":Pantry.kitchen_price(pack),"elsewhere":missing}

func fill_ticket(sim,plan:Dictionary,base_id:int,shown:Dictionary,only:="")->bool:
	if not is_same(self,sim.days.kitchen) or not at_counter(sim):return _fail("先回厨房看订货单。")
	var current:=ticket(sim,plan,base_id)
	if current.is_empty() or shown!=current:
		return _fail("缺料清单变了，先看看这一份。没扣萝卜币。")
	if only!="":
		if not current.items.has(only):return _fail("这份订货单上没有这种原料。")
		return order(sim,only)
	if not sim.bag.deliver_kitchen_order(sim.selected,current.items):return _fail(sim.bag.error)
	sim.note("食材送到了，%d 份都放进冰箱啦。"%current.count)
	error=""
	return true

func decorate(sim,id:int,plan:Dictionary) -> bool:
	var entry := _entry(id)
	if entry.is_empty() or left(id)<=0 or not at_counter(sim) or not Recipes.valid(plan) or not Recipes.is_base(plan) or plan.filling=="":
		return _fail("选好蛋糕胚和夹心，回厨房完成装饰。")
	if not _plain_base(id,plan):
		return _fail("只能装饰还没切开的原味胚。")
	var receipt:={}
	if not sim.bag.take_ingredients(sim.selected,Recipes.needs(plan,true),receipt):
		return _fail(sim.bag.error)
	entry.plan=plan.duplicate(true)
	if false in entry.prints:entry.prints=["base"]
	error=""
	_note(sim,[sim.selected],"给蛋糕藏了一层"+plan.filling+"，抹好了奶油。"+_local(entry,receipt))
	return true

func rename(id:int,title:String) -> bool:
	var entry := _entry(id)
	if entry.is_empty() or not _valid_title(title):return _fail("菜名限一行十六字。")
	entry.title=title.strip_edges()
	error=""
	return true

func _valid_title(title:String) -> bool:
	return title.length()<=16 and "\n" not in title and "\r" not in title and "\t" not in title

func photograph(id:int) -> bool:
	var entry := _entry(id)
	if entry.is_empty() or left(id)==0 or entry.cut in entry.prints or Recipes.resolve(entry.plan).dish==Recipes.SUNKEN:return _fail("这一面已经收进手帐，或已经分完了。")
	entry.prints.append(entry.cut)
	error=""
	return true

func cut(id:int) -> bool:
	var entry := _entry(id)
	if entry.is_empty() or left(id)<=0 or entry.cut or not Recipes.cake_body(entry.plan):
		return _fail("先选一只完整的蛋糕。")
	entry.cut=true
	error=""
	return true

func left(id:int) -> int:
	var entry := _entry(id)
	if entry.is_empty():return 0
	var amount:int = Recipes.resolve(entry.plan).portions-entry.used
	for parcel in packs:
		if parcel.id==id:amount-=1
	return amount

# 同一只蛋糕只保存一份切块次序。左边是已用的，接着按 packs 顺序放预留的，
# 右边是仍在盘里的。老手帐没有这个字段，按原先的顺序从第 0 块分起。
const CUT_ORDER:=[0,1,2,3,4]

static func _pieces(entry:Dictionary)->Array:
	return entry.get("slice_order",CUT_ORDER).duplicate()

static func _keep_order(entry:Dictionary,order:Array)->void:
	if entry.used==CUT_ORDER.size() or order==CUT_ORDER:
		entry.erase("slice_order")
	else:entry.slice_order=order

func plate_pieces(id:int)->Array:
	var entry:=_entry(id)
	if entry.is_empty() or not entry.cut:return []
	return _pieces(entry).slice(CUT_ORDER.size()-left(id))

func _in_box(index:int)->int:
	var id:int=packs[index].id
	var place:int=entries[id].used
	for earlier in index:
		if packs[earlier].id==id:place+=1
	return place

func box_pieces(who:int,box:String)->Dictionary:
	var result:={}
	for i in packs.size():
		var parcel:Dictionary=packs[i]
		if parcel.who!=who or parcel.box!=box:continue
		var entry:Dictionary=entries[parcel.id]
		if entry.cut:result[parcel.slot]=_pieces(entry)[_in_box(i)]
	return result

# 先把要分的实物挪过预留的饭盒，分完后仍是同一格对应同一块。
func _use_plate(id:int,count:int,pick:=-1)->void:
	portion_revision+=1
	var entry:Dictionary=entries[id]
	if not entry.cut:
		entry.used+=count
		return
	var order:=_pieces(entry)
	var first:=CUT_ORDER.size()-left(id)
	for i in count:
		var at:=order.find(pick) if i==0 and pick>=0 else first+i
		var value:int=order.pop_at(at)
		order.insert(entry.used,value)
		entry.used+=1
	_keep_order(entry,order)

# 调用处先完成食用、取回或寄出的资格检查。取回时不计消耗，原块放回盘子前面。
func take_parcel(index:int,eaten:bool)->void:
	# 旅行商人等外部调用只能动普通盒。指定地点的留饭须经下方的本人校验。
	if index<0 or index>=packs.size() or packs[index].has("place"):return
	_take_parcel(index,eaten)

func _take_parcel(index:int,eaten:bool)->void:
	var parcel:Dictionary=packs[index]
	var entry:Dictionary=entries[parcel.id]
	if entry.cut:
		var order:=_pieces(entry)
		var value:int=order.pop_at(_in_box(index))
		order.insert(entry.used if eaten else CUT_ORDER.size()-left(parcel.id)-1,value)
		if eaten:entry.used+=1
		_keep_order(entry,order)
	elif eaten:entry.used+=1
	packs.remove_at(index)

## 集市只看料理台。餐桌归 pantry，已留饭和装盒的份数由 left 排除。
## 计价单位与扣减单位一致，未切的蛋糕算一只，切开后算单片。
func _offer(id:int) -> Dictionary:
	var entry := _entry(id)
	if entry.is_empty():return {}
	var result := Recipes.resolve(entry.plan)
	if result.dish in [Recipes.DARK,Recipes.SUNKEN]:return {}
	var amount := left(id)
	if amount<=0:return {}
	var whole:bool=result.portions>1 and not entry.cut
	var label:String=result.dish if entry.title=="" else entry.title+" · "+result.dish
	return {"id":id,"label":label,"remaining":1 if whole else amount,"whole":whole}

func market_items() -> Array:
	var offers := []
	for id in entries.size():
		var offer := _offer(id)
		if not offer.is_empty():offers.append(offer)
	return offers

func sell(id:int,count:int) -> bool:
	var offer := _offer(id)
	if offer.is_empty() or count<=0 or count>offer.remaining:
		return _fail("料理台上没有这么多可出售的份数。")
	_use_plate(id,left(id) if offer.whole else count)
	error=""
	return true

func _ready(sim,id:int) -> bool:
	if not at_counter(sim):return _fail("回到料理台才能取餐。")
	if left(id)<=0:return _fail("已经分完了。")
	var entry:Dictionary = entries[id]
	if Recipes.resolve(entry.plan).dish==Recipes.SUNKEN:return _fail("先把蛋糕胚救成杯装甜点。")
	if Recipes.cake_body(entry.plan) and not entry.cut:return _fail("先把蛋糕切成五块。")
	error=""
	return true

func serve(sim,id:int) -> bool:
	if not _ready(sim,id):return false
	var entry:Dictionary = entries[id]
	var dish:String = Recipes.resolve(entry.plan).dish
	if not sim.bag.plate_kitchen_dish(dish):return _fail(sim.bag.error)
	_use_plate(id,1)
	sim.note(dish+"上桌了，可以在「生活」里安排吃饭。")
	return true

func fridge_reply(sim)->Dictionary:
	if fridge.is_empty():return {}
	return Practice.fridge_reply(fridge,entries,Diary.day(sim))

func _remember(sim,entry:Dictionary,person:int) -> String:
	if person in entry.tasted:return ""
	# 只认贴好以后真的做出并尝到的这一份。装进饭盒还不算尝过。
	var answer:=""
	if not fridge.is_empty() and entry.get("prepared",0)>fridge.date:
		var reply:=fridge_reply(sim)
		if not reply.is_empty() and reply.who==person and not reply.tasted and entry.plan==reply.plan \
				and entry.prepared<=Diary.day(sim):
			answer=reply.answer
	entry.tasted.append(person)
	if answer!="":
		var dish:String=Recipes.resolve(entry.plan).dish
		var line:String="%s 尝到了冰箱贴上说的%s。「%s」"%[sim.HEROES[person],dish,answer]
		sim.days.diary.record(sim,"厨房",[person],line)
	return answer

# 熟练次数从实做记录推导，翻页和装饰同一只胚都不重复增加。
func practice(who:int) -> int:
	var times := 0
	for entry in entries:
		if entry.chef==who or entry.helper==who:times+=1
	return times

func prefer(id:int,who:int) -> bool:
	var entry:=_entry(id)
	if entry.is_empty() or who not in entry.tasted or Recipes.resolve(entry.plan).dish==Recipes.DARK:
		return _fail("让伙伴尝过再记下偏爱吧。")
	if favorites.get(who,-1)==id:favorites.erase(who)
	else:favorites[who]=id
	error=""
	return true

func taste(sim,id:int,who:int) -> String:
	if not _ready(sim,id):return ""
	if not _present(sim,who):
		error="等伙伴走近再邀请吧。"
		return ""
	var entry:Dictionary = entries[id]
	if who in entry.tasted:
		error="已经尝过这份了。"
		return ""
	var result := Recipes.resolve(entry.plan)
	var name:String = sim.HEROES[who]
	if result.dish==Recipes.DARK and who in [1,3]:
		return Finds.reaction(name,who,result.mishap)
	var answer:=_remember(sim,entry,who)
	if answer!="":return name+"　"+answer
	if result.dish==Recipes.DARK:
		return Finds.reaction(name,who,result.mishap)
	if favorites.has(who) and entries[favorites[who]].plan==entry.plan:
		return name+" 一尝就认出来了，还是上次最喜欢的做法！"
	var memory:=Practice.recognize(self,id,who)
	return name+memory if memory!="" else name+" 尝了一小口。"

func share(sim,id:int,people:Array,piece:=-1) -> bool:
	if not _ready(sim,id):return false
	var entry:Dictionary = entries[id]
	var result := Recipes.resolve(entry.plan)
	if result.dish==Recipes.DARK:return _fail("先闻闻味道，愿意的伙伴可以尝一口。")
	if people.is_empty() or people.size()>5 or (entry.cut and people.size()>left(id)):
		return _fail("看看还剩几块，再选分给谁。")
	if piece< -1 or (piece>=0 and (people.size()!=1 or piece not in plate_pieces(id))):
		return _fail("这块已经不在盘里了，再选一块吧。")
	var names := PackedStringArray()
	for who in people:
		if not who is int or people.count(who)!=1 or not _present(sim,who):
			return _fail("只能分给身边还醒着的伙伴。")
		names.append(sim.HEROES[who])
	for who in people:_remember(sim,entry,who)
	_use_plate(id,people.size() if entry.cut else 1,piece)
	Breakfast.ate(sim,result.dish)
	sim.dirty_dishes+=people.size()
	sim.done["吃饭"]=true
	var words:String="、".join(names)+(" 分着吃了" if people.size()>1 else " 吃了")+result.dish+"。"
	var reward:int=sim.days.savings.shared(sim,result.dish) if people.size()>1 else 0
	_note(sim,people,words)
	if reward>0:sim.say(words+"  新菜上桌，萝卜币 +%d 枚"%reward)
	return true

func discard(sim,id:int) -> bool:
	if not _ready(sim,id) or Recipes.resolve(entries[id].plan).dish!=Recipes.DARK:
		return _fail("只能收起没法分食的黑暗料理。")
	entries[id].used=1
	error=""
	return true

func _slot_free(list:Array,who:int,box:String,slot:int) -> bool:
	if who not in range(5) or box not in BOXES or slot not in range(3):return false
	for other in list:
		if other.who!=who or (other.box=="留饭")!=(box=="留饭"):continue
		if other.slot==slot or other.box!=box:return false
	return true

func pack(sim,id:int,who:int,box:String,slot:int) -> bool:
	return pack_meal(sim,[{"id":id,"slot":slot}],who,box)

# 先按整盒清点可用份数。预览时的菜可能已经上桌、卖出、被其他人装走。
func pack_meal(sim,choices:Array,who:int,box:String,place:="",paper:=-1)->bool:
	if place!="" or paper!=-1:
		if box!="留饭" or place not in Homecoming.PLACES or paper not in range(Homecoming.PAPERS.size()):
			return _fail("给留饭选好位置和纸条吧。")
		if who not in range(5) or who==sim.selected or Homecoming.home(sim.people[who]):
			return _fail("只给还没回家的伙伴留这一份。")
		if not Homecoming._ready(sim.actor()) or Homecoming._quiet(sim):
			return _fail("等手头的事忙完再留饭吧。")
	if choices.is_empty() or choices.size()>SLOT_NAMES.size():
		return _fail("一只饭盒能装一到三格。")
	var pending:Array=[]
	var counted:={}
	var slices:={}
	for choice in choices:
		if not choice is Dictionary or not choice.get("id") is int or not choice.get("slot") is int:
			return _fail("请重新挑选要装的菜。")
		var id:int=choice.id
		if not _ready(sim,id):return false
		if Recipes.resolve(entries[id].plan).dish==Recipes.DARK:return _fail("黑暗料理留在厨房研究吧。")
		if not _slot_free(packs,who,box,choice.slot) or not _slot_free(pending,who,box,choice.slot):
			return _fail("这格已有菜，或伙伴带了另一种盒子。")
		counted[id]=int(counted.get(id,0))+1
		if counted[id]>left(id):return _fail("剩下的份数不够装进这些格子。")
		if choice.has("piece"):
			if not choice.piece is int or not entries[id].cut:return _fail("选一块切好的蛋糕吧。")
			if not slices.has(id):slices[id]=_pieces(entries[id])
			var order:Array=slices[id]
			var start:int=CUT_ORDER.size()-left(id)+counted[id]-1
			var at:=order.find(choice.piece)
			if at<start:return _fail("这块不在盘里了，饭盒还没扣上。")
			var value:int=order.pop_at(at)
			order.insert(start,value)
		pending.append({"id":id,"who":who,"box":box,"slot":choice.slot,"sender":sim.selected})
	if box!="留饭" and not _present(sim,who):return _fail("伙伴不在身边，改成留饭吧。")
	for id:int in slices:_keep_order(entries[id],slices[id])
	for parcel:Dictionary in pending:
		if place!="":parcel.place=place
		packs.append(parcel)
		homecoming.leave(sim,parcel,paper)
	var note:=" 留了一份饭。" if box=="留饭" else " 装好了便当。"
	if pending.size()>1:note=" 装好了 %d 格%s。"%[pending.size(),"留饭" if box=="留饭" else "便当"]
	if place!="":note=" 的饭放在"+place+"了，纸条也夹好了。"
	sim.note("给 "+sim.HEROES[who]+note)
	error=""
	return true

func reclaim(sim,index:int) -> bool:
	if index<0 or index>=packs.size():return _fail("这份已经收走了。")
	var parcel:Dictionary = packs[index]
	if not at_counter(sim) and not (parcel.has("place") and Homecoming.near(sim,parcel.place)):
		return _fail("先回厨房。")
	if parcel.has("place"):
		var reason:=homecoming.late_error(sim,parcel,"取回")
		if reason!="":return _fail(reason)
	if parcel.who!=sim.selected and (parcel.box!="留饭" or parcel.sender!=sim.selected):
		return _fail("只能取回自己的便当或自己留的饭。")
	homecoming.forget(parcel)
	_take_parcel(index,false)
	error=""
	return true

func open_leave(sim,parcel:Dictionary)->bool:
	if not parcel.has("place") or not packs.any(func(p):return is_same(p,parcel)):
		return _fail("这份留饭已经收走了。")
	var reason:=homecoming.late_error(sim,parcel,"开盒")
	if reason!="":return _fail(reason)
	homecoming._unseal(sim,parcel)
	error=""
	return true

func eat_pack(sim,index:int) -> bool:
	if index<0 or index>=packs.size():return _fail("这份已经吃完了。")
	var parcel:Dictionary = packs[index]
	if parcel.who!=sim.selected:return _fail("这是留给别人的。")
	if parcel.box=="留饭" and sim.actor().zone!=1:return _fail("到家才能吃留饭。")
	if parcel.has("place"):
		var reason:=homecoming.late_error(sim,parcel,"吃饭")
		if reason!="":return _fail(reason)
	var entry:Dictionary = entries[parcel.id]
	_remember(sim,entry,sim.selected)
	_take_parcel(index,true)
	homecoming.eaten(sim,self,parcel)
	Breakfast.ate(sim,Recipes.resolve(entry.plan).dish)
	sim.done["吃饭"]=true
	if parcel.box=="留饭":sim.dirty_dishes+=1
	error=""
	_note(sim,[sim.selected],sim.HEROES[sim.selected]+" 吃了"+parcel.box+"里的"+Recipes.resolve(entry.plan).dish+"。")
	return true

## 野餐按当前 packs 下标取一格。便当归携带者，试吃和偏爱归实际吃到的人。
func share_pack(sim,index:int,target:int) -> bool:
	if index<0 or index>=packs.size():return _fail("这份便当已经不在了。")
	var parcel:Dictionary=packs[index]
	if parcel.who!=sim.selected or parcel.box=="留饭":return _fail("只能分享自己随身带的便当。")
	if not _present(sim,target):return _fail("等伙伴醒来、走近再分享吧。")
	var entry:=_entry(parcel.id)
	if entry.is_empty():return _fail("找不到这份便当的做法。")
	var result:=Recipes.resolve(entry.plan)
	if result.is_empty() or not Recipes.table_food(result.dish) or entry.used>=result.portions or (result.portions>1 and not entry.cut):
		return _fail("这份便当不能分食。")
	var people:Array=[sim.selected]
	if target!=sim.selected:people.append(target)
	var owner:String="自己" if target==sim.selected else sim.HEROES[sim.selected]
	var words:String="%s 吃了%s带来的便当，%s里是%s。"%[sim.HEROES[target],owner,SLOT_NAMES[parcel.slot],result.dish]
	_remember(sim,entry,target)
	favorites[target]=parcel.id
	take_parcel(index,true)
	Breakfast.ate(sim,result.dish)
	sim.done["吃饭"]=true
	error=""
	_note(sim,people,words)
	return true

# 家里共用一枚磁贴。只抄配方，萝卜币、食材、手势进度和正在送的货都不随纸条保存。
static func _valid_clip(value:Variant,ledger:Array)->bool:
	if not value is Dictionary or value.size()!=5 or not value.has_all(["who","date","plan","base","secret"]):return false
	if not value.who is int or value.who not in range(5) or not Diary._date_ok(value.date):return false
	if not value.plan is Dictionary or not Recipes.valid(value.plan) or not value.secret is bool:return false
	if not value.base is int or value.base< -1 or value.base>=ledger.size():return false
	if value.base<0:return true
	# 后来切了、送了或另加夹心，都可以留下原来打算做的味道。取出时重新核算整份原料。
	var old:Dictionary=ledger[value.base].plan
	return Recipes.cake_body(value.plan) and Recipes.cake_body(old) and old.mold==value.plan.mold \
		and old.finish==value.plan.finish and old.get("bake",{})==value.plan.get("bake",{})

func pin_plan(sim,plan:Dictionary,base:int,secret:bool,previous:Dictionary)->bool:
	if not is_same(self,sim.days.kitchen) or not is_same(fridge,previous):return _fail("冰箱上的配方变了，再看一眼吧。")
	var clip:={"who":sim.selected,"date":Diary.day(sim),"plan":plan.duplicate(true),"base":base,"secret":secret}
	if not _valid_clip(clip,entries):return _fail("选好原料和做法，再贴到冰箱上。")
	if base>=0 and not _plain_base(base,plan):return _fail("原来的蛋糕胚已经用过啦。")
	fridge=clip
	error=""
	return true

func unpin(sim,previous:Dictionary)->bool:
	if not is_same(self,sim.days.kitchen) or fridge.is_empty() or not is_same(fridge,previous):
		return _fail("冰箱上的配方变了，再看一眼吧。")
	fridge={}
	error=""
	return true

func fridge_base()->int:
	if fridge.is_empty() or fridge.base<0:return -1
	return fridge.base if _plain_base(fridge.base,fridge.plan) else -1

func fridge_status(sim)->Dictionary:
	if fridge.is_empty():return {}
	var base:=fridge_base()
	var needs:=Recipes.needs(fridge.plan,base>=0)
	var missing:Dictionary=sim.bag.kitchen_shortfall(sim.selected,needs)
	var ready:Array=sim.days.garden.ready_for(sim,missing)
	var crop:String=sim.days.garden.plot(ready.front()).crop if not ready.is_empty() else ""
	return {"base":base,"missing":missing,"crop":crop}

func kitchen_hint(sim)->String:
	var status:=fridge_status(sim)
	if status.is_empty():return "做菜、烘焙、装便当"
	if status.crop!="":return "冰箱贴  ·  "+status.crop+"熟啦"
	if status.missing.is_empty():return "冰箱贴  ·  备齐啦"
	return "冰箱贴  ·  还缺 %d 样"%status.missing.size()

func save() -> Dictionary:
	var data:={"version":1,"entries":entries.duplicate(true),"packs":packs.duplicate(true),"favorites":favorites.duplicate()}
	var late:=homecoming.save()
	if not late.is_empty():data.homecoming=late
	if not fridge.is_empty():data.fridge=fridge.duplicate(true)
	return data

func _valid_entry(e:Dictionary) -> bool:
	if e.size()!=8+int(e.has("harvest"))+int(e.has("prepared"))+int(e.has("slice_order"))+int(e.has("relay")) or not e.has_all(["plan","chef","helper","title","cut","used","tasted","prints"]):return false
	if e.has("prepared") and not Diary._date_ok(e.prepared):return false
	if not e.plan is Dictionary or not Recipes.valid(e.plan):return false
	if e.has("harvest") and not Pantry.valid_harvest(e.harvest,Recipes.needs(e.plan)):return false
	if not e.chef is int or e.chef not in range(5) or not e.helper is int or e.helper not in range(-1,5) or e.chef==e.helper:return false
	if not e.title is String or not _valid_title(e.title) or not e.cut is bool or not e.used is int:return false
	var result := Recipes.resolve(e.plan)
	if e.has("relay") and (not e.has("prepared") or not _valid_relay(e.relay,e.chef,e.helper,result.dish)):return false
	if e.used<0 or e.used>result.portions or (e.cut and result.portions==1):return false
	if e.has("slice_order"):
		if not e.cut or result.portions!=CUT_ORDER.size() or not e.slice_order is Array or e.slice_order.size()!=CUT_ORDER.size():return false
		for piece in e.slice_order:
			if not piece is int or piece not in CUT_ORDER or e.slice_order.count(piece)!=1:return false
	if not e.tasted is Array or e.tasted.size()>5 or not e.prints is Array or e.prints.size()>3:return false
	if result.portions>1 and not e.cut and (e.used not in [0,result.portions] or not e.tasted.is_empty()):return false
	if result.dish==Recipes.SUNKEN and (e.used!=0 or e.plan.filling!="" or not e.tasted.is_empty() or not e.prints.is_empty()):return false
	for who in e.tasted:
		if not who is int or who not in range(5) or e.tasted.count(who)>1:return false
	for photo in e.prints:
		if photo is String and photo=="base" and e.plan.filling!="" and e.prints.count("base")==1:continue
		if not photo is bool or (photo and not e.cut) or e.prints.count(photo)>1:return false
	return true

func restore(data:Dictionary) -> bool:
	if data.is_empty():
		entries=[]
		packs=[]
		favorites={}
		fridge={}
		homecoming=Homecoming.new()
		error=""
		return true
	if data.size()!=4+int(data.has("homecoming"))+int(data.has("fridge")) or not data.get("version") is int or data.version!=1 or not data.get("entries") is Array or not data.get("packs") is Array or not data.get("favorites") is Dictionary:
		return _fail("厨房手帐格式有误。")
	var remaining:Array = []
	for e in data.entries:
		if not e is Dictionary or not _valid_entry(e):return _fail("厨房配方有误。")
		var result := Recipes.resolve(e.plan)
		remaining.append(0 if result.dish in [Recipes.DARK,Recipes.SUNKEN] or (result.portions>1 and not e.cut) else result.portions-e.used)
	for who in data.favorites:
		var id:Variant=data.favorites[who]
		if not who is int or not id is int or id<0 or id>=data.entries.size() or who not in data.entries[id].tasted or Recipes.resolve(data.entries[id].plan).dish==Recipes.DARK:
			return _fail("偏爱记录找不到对应的试吃。")
	var checked:Array = []
	for parcel in data.packs:
		if not parcel is Dictionary or parcel.size()!=5+int(parcel.has("place")) or not parcel.has_all(["id","who","sender","box","slot"]):
			return _fail("饭盒记录不完整。")
		if parcel.has("place") and (parcel.box!="留饭" or parcel.place not in Homecoming.PLACES or not data.has("homecoming")):
			return _fail("留饭的位置或纸条不完整。")
		if not parcel.id is int or parcel.id<0 or parcel.id>=remaining.size() or remaining[parcel.id]<=0:
			return _fail("饭盒份数有误。")
		if not parcel.sender is int or parcel.sender not in range(5) or not parcel.who is int or not parcel.box is String or not parcel.slot is int or not _slot_free(checked,parcel.who,parcel.box,parcel.slot):
			return _fail("饭盒归属或位置有误。")
		remaining[parcel.id]-=1
		checked.append(parcel)
	var late:=Homecoming.new()
	if data.has("homecoming") and (not data.homecoming is Dictionary or not late.restore(data.homecoming,data.entries,checked)):
		return _fail("留饭或回礼找不到对应的一餐。")
	if data.has("fridge") and not _valid_clip(data.fridge,data.entries):
		return _fail("冰箱上的配方不完整。")
	fridge=data.get("fridge",{}).duplicate(true)
	entries=data.entries.duplicate(true)
	packs=checked.duplicate(true)
	favorites=data.favorites.duplicate()
	homecoming=late
	error=""
	return true
