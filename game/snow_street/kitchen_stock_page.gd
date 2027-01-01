extends RefCounted
## 大冰箱和餐桌借用家庭厨房同一个草稿。这里仅保存页面选择，不另存库存和成品。
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Pantry=preload("res://snow_street/pantry.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const Paper=preload("res://snow_street/kitchen_ui_paper.gd")
const LastThree=preload("res://snow_street/kitchen_last_three.gd")
const MILK_ORDER:="托买 · 牛奶"
var resume:=""
var choose_from:=""
var _choice:Dictionary={}
var _offer:Dictionary={}
var _milk_order:Dictionary={}
var receipt:=""
var receipt_day:=-1
var last_three:=LastThree.new()

func open(k,where:String)->void:
	if k.screen in ["合做","裱花台","装饰","装盒"]:resume=k.screen
	choose_from=""
	_offer={}
	k.screen=where
	k.drawer=""
	k.ingredient=""
	k.message=receipt if where=="餐桌" and receipt_day==k.Diary.day(k._sim) else ""
	last_three.opened(k)
	if k._ui.page=="家庭厨房":k._refresh(true)
	else:k._ui.show_page("家庭厨房")

# 同一页重建也让旧按钮失效，防止双点或从另一份家庭存档带回回调。
func current(k,revision:int)->bool:
	return k.stock==self and revision==k._pantry_revision and k._ui.page=="家庭厨房" \
		and is_same(k._sim,k._ui.game.sim) and is_same(k._book,k._sim.days.kitchen)

func _snapshot(k)->Dictionary:
	return {"chef":k._sim.selected,"plan":k.draft.duplicate(true),"base":k.baked,
		"bag":k._sim.bag.get_instance_id(),"missing":k._short(Recipes.needs(k.draft,k.baked>=0))}

# travel 和 visit_shop 默认会替换同行人的待办。补料不应顺手取消另一件事。
func can_leave(k)->bool:
	var s=k._sim
	for i in s.team(s.selected):
		if not s.people[i].tasks.is_empty():
			k._go(k.screen,s.HEROES[i]+" 还有待办，等忙完再出发吧。")
			return false
	return true

# 料理台只会用本人、公共包和冰箱。其余背包逐个提示，只有全家都不够的部分才推荐买。
func uncovered(k,missing:Dictionary)->Dictionary:
	var rest:=missing.duplicate()
	for item in missing:
		for who in Pantry.CHARACTER_COUNT:
			if who==k._sim.selected:continue
			rest[item]-=k._sim.bag.quantity(who,item)
			if rest[item]<=0:
				rest.erase(item)
				break
	return rest

func order_allowed(k,slip:Dictionary,only:="")->bool:
	if slip.is_empty():return false
	var rest:=uncovered(k,k._short(Recipes.needs(k.draft,k.baked>=0)))
	if only!="":return rest.has(only)
	for item in slip.items:
		if rest.get(item,0)!=slip.items[item]:return false
	return true

func _can_pass(k,who:int)->bool:
	var s=k._sim
	return (k._book.at_counter(s) or k._ui.accessible(Pantry.FRIDGE_BOX)) \
		and s.nearby(s.selected,who) and s.people[who].busy!="睡觉" and s.actor().busy!="睡觉"

func _request(k,who:int,item:String)->Dictionary:
	var s=k._sim
	var shown:=_snapshot(k)
	var held:int=s.bag.quantity(who,item)
	if who==s.selected or held<1 or not shown.missing.has(item):return {}
	shown.merge({"holder":who,"item":item,"held":held,"amount":mini(held,shown.missing[item]),
		"home":s.bag.quantity(Pantry.PUBLIC_BOX,item),"local":s.bag.harvested(who,item)})
	return shown

func partners(k,missing:Dictionary)->void:
	var s=k._sim
	for item in missing:
		for who in Pantry.CHARACTER_COUNT:
			if who==s.selected or s.bag.quantity(who,item)==0:continue
			var shown:=_request(k,who,item)
			var text:String="请 %s 转交%s ×%d"%[s.HEROES[who],item,shown.amount]
			var ready:=_can_pass(k,who)
			if not ready:text+="    ·    等到身边再交接"
			k._button(k._ui.content,text,_pass_item.bind(k,k._pantry_revision,shown,false),ready).disabled=not ready

func _pass_item(k,revision:int,shown:Dictionary,confirm:bool)->void:
	if not current(k,revision) or k.screen not in ["冰箱","配料"]:return
	if confirm and (k.drawer!="交接" or not is_same(shown,_offer)):return
	var who:int=shown.holder
	var item:String=shown.item
	if shown!=_request(k,who,item) or not _can_pass(k,who) \
			or (k.baked>=0 and not k._book._plain_base(k.baked,k.draft)):
		k._go(k.screen,"伙伴或配方有变化，重新核对一下。没有转走食材。")
		return
	if not confirm:
		_offer=shown
		k.drawer="交接"
		k.message=""
		k._refresh(true)
		return
	# transfer 每次一份，同步转交前已核足来源数量和全部容量，沿用原有收成标记。
	if Pantry.MAX_AMOUNT-shown.home<shown.amount:
		k._go(k.screen,"公共包已经放不下了。")
		return
	for n in shown.amount:
		if not k._sim.bag.transfer(who,Pantry.PUBLIC_BOX,item):
			k._go(k.screen,k._sim.bag.error)
			return
	_offer={}
	k._go(k.screen,"已转入公共包    ·    %s ×%d"%[item,shown.amount])

func confirmation(k)->void:
	var o:=_offer
	var names:Array=k._sim.HEROES
	k._label("把食材交给大家？",Folio.PINE,true)
	k._label("%s 要做%s。%s 带着%s ×%d，这次只转 %d 份到公共包。"%[
		names[o.chef],_title(k,o.plan),names[o.holder],o.item,o.held,o.amount])
	k._button(k._ui.content,"确认转交    ·    %s ×%d"%[o.item,o.amount],_pass_item.bind(k,k._pantry_revision,o,true),true)
	k._link("取消交接",k._go.bind(k.screen))

func _shop(s,item:String)->String:
	var first:=""
	for shop in Catalog.SHOPS:
		if not Catalog.sells(shop,item) or shop not in s.AREAS:continue
		if s.open(shop):return shop
		if first=="":first=shop
	return first

func _visit(k,revision:int,shown:Dictionary,item:String,shop:String)->void:
	if not current(k,revision):return
	var s=k._sim
	if item=="牛奶" and _breakfast_milk(k) and milk_runner(s)>=0:
		k._go(k.screen,"已经有人去买牛奶了。")
		return
	if shown!=_snapshot(k) or not uncovered(k,shown.missing).has(item) or not s.open(shop) or s.bag.money<Catalog.price(shop,item):
		k._go(k.screen,"先看看现在还缺什么，食材和零钱都没动。")
		return
	if can_leave(k):k._ui.visit_shop(s.AREAS.find(shop))

static func milk_runner(s)->int:
	# 普通购物、别队的安排和未出发的普通待办无需接管。
	for who in s.team(s.selected):
		for job in s.people[who].tasks:
			if job.kind=="购物" and job.item=="牛奶" and job.label==MILK_ORDER:return who
	return -1

func _breakfast_milk(k)->bool:
	return k.Breakfast.status(k._sim) in ["active","folded"] and k.draft==Recipes.recipe(k.Breakfast.SOUP)

func milk_status(k)->Array:
	var s=k._sim
	var runner:=milk_runner(s)
	if not _breakfast_milk(k):return [runner] if runner>=0 else []
	var result:=[runner,s.selected,s.bag.money,s.open("麦穗巷"),s.bag.kitchen_stock(s.selected,"牛奶")]
	for who in Pantry.CHARACTER_COUNT:
		if who!=s.selected and s.bag.quantity(who,"牛奶")>0:result.append([who,_can_pass(k,who)])
	return result

func _can_order_milk(k,shown:Dictionary)->bool:
	var s=k._sim
	return k.screen=="冰箱" and _breakfast_milk(k) and k._book.at_counter(s) \
		and shown==_snapshot(k) and shown.missing=={"牛奶":1} and uncovered(k,shown.missing)==shown.missing \
		and milk_runner(s)<0 and s.open("麦穗巷") and s.bag.money>=Catalog.price("麦穗巷","牛奶") \
		and s.days.Furniture.available(s) and not s.days.games.active() and not s.has_route([s.selected])

func _available(k,who:int)->bool:
	var s=k._sim
	var a:Dictionary=s.people[who]
	return who!=s.selected and who in s.team(s.selected) and s.nearby(s.selected,who) \
		and not s.has_route([who]) and not a.moving and not a.bath_wait and a.remaining<=0. \
		and s.days.Furniture.unclaimed(s,who)

func _choose_runner(k,revision:int,shown:Dictionary)->void:
	if not current(k,revision):return
	if not _can_order_milk(k,shown):
		k._go("冰箱","情况有变化，先看看库存。")
		return
	_milk_order=shown
	k.drawer="托人买奶"
	k._refresh(true)

func milk_options(k)->void:
	var s=k._sim
	var cost:=Catalog.price("麦穗巷","牛奶")
	k._label("托伙伴去麦穗巷买牛奶",Folio.PINE,true)
	k._label("到店付 %d 枚买一份，回家后再请伙伴转交。"%cost)
	k._label("补齐仍会买。取消请在伙伴待办里删「托买 · 牛奶」。")
	if _can_order_milk(k,_milk_order):
		var available:=false
		for who in Pantry.CHARACTER_COUNT:
			if _available(k,who):
				available=true
				k._button(k._ui.content,"确认托 "+s.HEROES[who]+" 买奶    ·    %d 枚"%cost,
					_send_runner.bind(k,k._pantry_revision,who,_milk_order),true)
		if not available:k._label("身边的伙伴正在忙，稍后再试。")
	else:k._label("情况有变化，请重新核对库存和余额。")
	k._link("先不买",k._go.bind("冰箱"))

func _send_runner(k,revision:int,who:int,shown:Dictionary)->void:
	if not current(k,revision) or k.drawer!="托人买奶" or not is_same(shown,_milk_order):return
	var s=k._sim
	if not _can_order_milk(k,shown) or not _available(k,who):
		k._go("冰箱","伙伴或库存有变化，没安排出发。")
		return
	var shop:int=s.AREAS.find("麦穗巷")
	var register:Vector2=s.Plan.Shops.checkout(shop)
	var home:Vector2=s.people[who].p
	if not s.nav.allows(shop,register) or not s.nav.allows(1,home):
		k._go("冰箱","找不到合适的落脚点，没安排出发。")
		return
	if not s.room_for_tasks([who],2):
		k._go("冰箱","伙伴的待办放不下买奶和返程，没安排出发。")
		return
	# 沿用原购物结算与返程，既不换领队也不撤销任何人的待办。
	s.queue(who,shop,register,MILK_ORDER,"购物","牛奶",1.1)
	s.queue(who,1,home,"回厨房")
	_milk_order={}
	k._go("冰箱")

func shops(k,rest:Dictionary)->void:
	var s=k._sim
	for item in rest:
		if Catalog.KITCHEN_ORDER.has(item):continue
		if item=="牛奶" and _breakfast_milk(k):
			var runner:=milk_runner(s)
			if runner>=0:
				k._label(s.HEROES[runner]+" 正在买牛奶，等回家再交接。",Folio.PINE)
				continue
		var shop:=_shop(s,item)
		if shop=="":continue
		var price:=Catalog.price(shop,item)
		if not s.open(shop):
			k._label("%s 现在买不到%s，%02d:00 开门。可以先换一道菜。"%[shop,item,Catalog.hours(shop)[0]],Folio.RED)
		elif s.bag.money<price:
			k._label("买一份%s还差 %d 枚，可以先换一道菜。"%[item,price-s.bag.money],Folio.RED)
		else:
			# 这里仅带路。到店选购、确认付款后才会改变库存。
			var words:="%s ×%d   ·   先去%s   到店选购 %d 枚/份  ›"%[item,rest[item],shop,price]
			var route:Button=k._button(k._ui.content,words,_visit.bind(k,k._pantry_revision,_snapshot(k),item,shop))
			route.add_theme_stylebox_override("normal",Folio.box("e5f2e6","71a28b",11,12,5))
			route.add_theme_stylebox_override("hover",Folio.box("d6efde","407961",11,12,5))
			route.add_theme_color_override("font_color",Color(Folio.PINE))
			route.add_theme_color_override("font_hover_color",Color(Folio.PINE))
			if item=="牛奶" and shop=="麦穗巷":
				var shown:=_snapshot(k)
				if _can_order_milk(k,shown) and range(5).any(func(who):return _available(k,who)):
					k._button(k._ui.content,"托伙伴买奶    ·    到店付款",_choose_runner.bind(k,k._pantry_revision,shown))

func alternatives(k)->void:
	k._link("只看能做的    ·    换一道菜",_browse.bind(k))

func _browse(k)->void:
	choose_from=k.screen
	k._category(-1)

func pick(k,plan:Dictionary)->void:
	if k.pending and k.draft==plan:
		k._go(resume if resume!="" else "料理台")
	elif k.pending or k.baked>=0 or resume!="":
		_choice=plan
		k.drawer="换菜"
		k._refresh(true)
	else:k._open_plan(plan)

func replace_prompt(k)->void:
	k._label("改做"+_title(k,_choice)+"？",Folio.PINE,true)
	k._label("换菜会放下当前草稿，已经用掉的食材不会退回。")
	k._button(k._ui.content,"确定换菜",k._open_plan.bind(_choice),true)
	k._link("先不换",k._go.bind(k.screen))

func _title(k,plan:Dictionary)->String:
	if not k.hints:return "未揭晓的料理"
	return Recipes.resolve(plan).get("dish","自由搭配")

func _continue(k,where:String)->void:
	if not k.pending and where in ["配料","料理台"]:k._prepare(k.draft,-1)
	k._go(where)

func _cook(k,revision:int,shown:Dictionary,at_stove:bool)->void:
	if not current(k,revision) or k.screen!="冰箱":return
	if shown!=_snapshot(k) or not shown.missing.is_empty() or at_stove!=k._book.at_counter(k._sim):
		k._go("冰箱","位置或配料变了，先看一眼现在的配方。")
		return
	if not at_stove:
		if can_leave(k):k._ui.travel("厨房")
		return
	k.screen="料理台"
	k._make()

func fridge(k)->void:
	if last_three.render_active(k):
		return
	var s=k._sim
	var needs:=Recipes.needs(k.draft,k.baked>=0)
	var missing:Dictionary=k._short(needs)
	var counts:=PackedStringArray()
	for item in needs:
		counts.append("%s %d/%d"%[item,s.bag.kitchen_stock(s.selected,item),needs[item]])
	var title:=_title(k,k.draft)
	var meal:Dictionary={}
	if k.Breakfast.status(s) in ["active","folded"] and not k.pending and resume=="":
		meal=k.Breakfast.focus(s)
	var waiting:bool=meal.get("step","冰箱")!="冰箱"
	var runner:=milk_runner(s)
	if runner>=0 and (not missing.has("牛奶") or waiting):
		k._label("%s 牛奶在途，仍到店付%d枚，可删待办。"%[
			s.HEROES[runner],Catalog.price("麦穗巷","牛奶")],Folio.PINE)
	# 已完成早餐的晚归者也应先看到自己的饭，不必为手里这份汤再去买奶。
	var receiving:bool=resume=="" and not k.pending and k.leave.Late.near(s,"冰箱") and (k.leave.just_ate(k) or k._book.packs.any(
		func(p):return p.get("place","")=="冰箱" and p.who==s.selected and k._book.homecoming._match(p).has("unsealed")))
	if receiving and not waiting and not k._more("下一锅","再做一道菜"):
		_stock(k)
		return
	if waiting:
		# 收件者或送者在这台冰箱前，留饭格已经显示了可用操作。
		var local:bool=meal.get("reserved","")=="冰箱" and k.leave.Late.near(s,"冰箱") and k._book.packs.any(
			func(p):return p.get("place","")=="冰箱" and s.selected in [p.who,p.sender])
		if not local:
			k._label(meal.line,Folio.PINE,true)
			match meal.step:
				"餐桌":k._button(k._ui.content,meal.detail,k.open_table.bind(k._ui),true)
				"饭盒":k._button(k._ui.content,meal.detail,k.open_boxes.bind(k._ui),true)
				"出锅":_counter_food(k)
		if not k._more("下一锅","再做一道菜"):
			_stock(k)
			return
	Paper.new().note(k._ui,"汤锅","大冰箱    ·    "+s.HEROES[s.selected]+" 可用 / 需要",title,
		"    ".join(counts) if not needs.is_empty() else "还没挑食材",k.draft if k.hints and Recipes.valid(k.draft) else {})
	if not k.pending and resume=="" and not waiting:
		_counter_food(k)
	if resume!="":
		k._button(k._ui.content,"继续"+resume+"    ·    保留进度",k._go.bind(resume),true)
	if not missing.is_empty():
		k._label("还缺  "+k._amounts(missing),Folio.RED)
		partners(k,missing)
		var rest:=uncovered(k,missing)
		k._field(rest)
		shops(k,rest)
		for item in rest:
			if Catalog.KITCHEN_ORDER.has(item):
				k._button(k._ui.content,"配料与采买    ·    看订货单",_continue.bind(k,"配料"))
				break
	elif resume=="" and Recipes.valid(k.draft) and not needs.is_empty() and k.baked<0 and not Recipes.is_base(k.draft):
		var action:="煮浓汤" if title=="胡萝卜浓汤" else "直接做好"
		var at_stove:bool=k._book.at_counter(s)
		k._button(k._ui.content,action+("    ·    确认用料" if at_stove else "    ·    先去料理台"),_cook.bind(k,k._pantry_revision,_snapshot(k),at_stove),true)
	var row:Control=k._flow()
	k._button(row,"只看能做的",_browse.bind(k))
	k._button(row,"做法与配料",_continue.bind(k,"料理台"))
	_stock(k)

func _stock(k)->void:
	last_three.render_entry(k)
	var s=k._sim
	if not k._book.fridge.is_empty():
		var reply:Dictionary=k._book.fridge_reply(s)
		var pin:String="冰箱贴    ·    "+k._pinned_title(k._book.fridge)
		if not reply.is_empty():pin+="    ·    "+s.HEROES[reply.who]+" 的回信"
		k._link(pin,k._go.bind("首页"))
	if k._more("库存","全部食材    ·    随身包、公共包、冰箱"):
		for box in [s.selected,Pantry.PUBLIC_BOX,Pantry.FRIDGE_BOX]:
			var items:={}
			for item in Recipes.MATERIALS:
				var n:int=s.bag.quantity(box,item)
				if n>0:items[item]=n
			var name:String=s.HEROES[s.selected]+" 随身包" if box==s.selected else ("公共包" if box==Pantry.PUBLIC_BOX else "冰箱")
			k._label(name+"    "+("空" if items.is_empty() else k._amounts(items)))
	k._link("返回厨房首页",k._go.bind("首页"))

# 料理台上的菜仍由 KitchenBook 分餐。只用真实编号打开成品，不把它复制成桌上库存。
func _counter_food(k)->void:
	var order:=range(k._book.entries.size()-1,-1,-1)
	if k.Breakfast.status(k._sim) in ["active","folded"]:
		var soup:int=k.Breakfast.ready_id(k._sim)
		if soup>=0:
			order.erase(soup)
			order.push_front(soup)
	for id in order:
		if k._book.left(id)<=0:continue
		var entry:Dictionary=k._book.entries[id]
		var dish:String=Recipes.resolve(entry.plan).dish
		if dish in [Recipes.DARK,Recipes.SUNKEN]:continue
		var at_stove:bool=k._book.at_counter(k._sim)
		var diners:=_diners(k._sim)
		if at_stove and diners.size()>1 and not Recipes.cake_body(entry.plan):
			k._button(k._ui.content,"一起吃    ·    "+dish,_fetch.bind(k,k._pantry_revision,id,entry,diners),true)
		var caption:="看看成品" if at_stove else "去料理台取餐"
		k._button(k._ui.content,caption+"    ·    "+dish,_fetch.bind(k,k._pantry_revision,id,entry),true)
		return

func _fetch(k,revision:int,id:int,entry:Dictionary,diners:Array=[])->void:
	if not current(k,revision) or k._book.left(id)<=0 or not is_same(entry,k._book.entries[id]):return
	if k.baked>=0 or resume=="装盒":
		k._go(resume if resume!="" else "料理台","先处理手上的这一份吧。")
		return
	if not diners.is_empty() and (not k._book.at_counter(k._sim) or _diners(k._sim)!=diners):
		k._go(k.screen,"等大家到料理台旁，再一起吃吧。")
		return
	if not k._book.at_counter(k._sim) and not can_leave(k):return
	k.selected=id
	k.recipient=k._sim.selected
	k.just_packed=false
	if not diners.is_empty():
		k.screen="出锅"
		k._share(diners,revision,id,k._sim.selected)
	elif k._book.at_counter(k._sim):k._go("出锅")
	else:
		k.screen="出锅"
		k._ui.travel("厨房")

func _diners(s)->Array:
	var diners:=[]
	for i in Pantry.CHARACTER_COUNT:
		if s.nearby(s.selected,i) and s.people[i].busy!="睡觉":diners.append(i)
	return diners

func remember_meal(k)->void:
	receipt="刚才这顿    ·    "+k._sim.message
	receipt_day=k.Diary.day(k._sim)

func _eat(k,revision:int,chef:int,food:String,count:int,people:Array)->void:
	if not current(k,revision) or k.screen!="餐桌":return
	var s=k._sim
	var diners:=_diners(s)
	if chef!=s.selected or not k._ui.accessible(Pantry.TABLE_BOX) or s.bag.quantity(Pantry.TABLE_BOX,food)!=count \
			or chef not in diners or (people.size()>1 and people!=diners):
		k._go("餐桌","桌上的菜或身边的伙伴变了，请重新选一份。")
		return
	if not s.bag.share_meal(food,""):
		k._go("餐桌",s.bag.error)
		return
	s.dirty_dishes+=people.size()
	s.done["吃饭"]=true
	k.Breakfast.ate(s,food)
	var words:String=k._names(people)+(" 分着吃了" if people.size()>1 else " 吃了")+food+"。"
	var reward:int=s.days.savings.shared(s,food) if people.size()>1 else 0
	s.days.diary.record(s,"厨房",people,words)
	s.note(words)
	if reward>0:s.say(words+"  新菜上桌，萝卜币 +%d 枚"%reward)
	remember_meal(k)
	k._go("餐桌",s.message)

func table(k)->void:
	var s=k._sim
	var diners:=_diners(s)
	var at_table:bool=k._ui.accessible(Pantry.TABLE_BOX)
	k._label("本次用餐    ·    "+k._names(diners),Folio.PINE,true)
	if not at_table:k._button(k._ui.content,"去餐桌",k._ui.travel.bind("餐桌"),true)
	var served:Dictionary=s.bag.items(Pantry.TABLE_BOX)
	var any:=false
	for food in served:
		if not Catalog.is_food(food):continue
		any=true
		var count:int=served[food]
		k._label("%s ×%d"%[food,count])
		var row:Control=k._flow()
		# 只有整锅汤可以当作一锅分，一块已上桌的蛋糕始终只是一块。
		var together:bool=diners.size()>1 and Recipes.recipe(food).get("method","")=="煮汤"
		if together:
			k._button(row,"一起吃",_eat.bind(k,k._pantry_revision,s.selected,food,count,diners),true).disabled=not at_table or s.selected not in diners
		k._button(row,"我来吃",_eat.bind(k,k._pantry_revision,s.selected,food,count,[s.selected]),not together).disabled=not at_table or s.selected not in diners
	if not any:
		var reserved:bool=k._book.packs.any(func(p):return p.get("place","")=="餐桌")
		k._label("桌上的饭盒已经留给伙伴，暂时没有能分的菜。" if reserved else "桌上还没有饭菜。")
	_counter_food(k)
	if resume!="":k._button(k._ui.content,"继续"+resume,k._go.bind(resume))
	k._link("去厨房    ·    "+_title(k,k.draft),_kitchen.bind(k))
	var row:Control=k._flow()
	k._link("饭盒",k._go.bind("饭盒"),row)
	k._link("手记",k._go.bind("手记"),row)
	k._link("返回厨房首页",k._go.bind("首页"),row)

func _kitchen(k)->void:
	if not can_leave(k):return
	k.screen="冰箱"
	if k._book.at_counter(k._sim):k._go("冰箱")
	else:k._ui.travel("厨房")
