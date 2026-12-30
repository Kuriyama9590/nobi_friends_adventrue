extends SceneTree
## 集市熟客食谱专项：发卡、手抄方照做、识别边界、苹果茶叶键、存读旧档跨年，
## 以及真实集市页与厨房页的鼠标/触屏/键盘。只在内存测试，不碰真实存档。
const Market=preload("res://snow_street/weekend_market.gd")
const MarketMenu=preload("res://snow_street/weekend_market_menu.gd")
const Sim=preload("res://snow_street/life_state.gd")
const Menu=preload("res://snow_street/kitchen_menu.gd")
const Daily=preload("res://snow_street/daily_pages.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const Recipes=Market.Recipes
const Catalog=Market.Catalog
var checks:=0
var failed:=0

class Session extends RefCounted:
	var source:=Sim.new([])
	var people:Array=source.people
	var bag:=source.bag
	var days:Dictionary={"market":Market.new(),"kitchen":source.days.kitchen,"diary":source.days.diary,
		"habits":source.days.habits,"tale":source.days.tale,"purse":source.days.purse,"wave":0,
		"bonds":source.days.bonds,"mail":source.days.mail}
	var year:=2026
	var month:=12
	var date:=26
	var minutes:=600.
	var selected:=0
	const HEROES=Sim.HEROES
	func _init()->void:
		for i in 5:
			people[i].zone=0
			people[i].p=Market.landing(0)+Vector2(i*.23,0.)
	func actor()->Dictionary:return people[selected]
	func nearby(a:int,b:int)->bool:return source.nearby(a,b)
	func say(words:String)->void:source.say(words)
	func move_to(index:int)->void:
		actor().zone=0
		actor().p=Market.landing(index)
	func cook(plan:Dictionary)->int:
		actor().zone=1
		actor().p=Vector2(14.55,2.05)
		var id:=source.days.kitchen.cook(source,plan)
		move_to(0)
		return id

func check(value:bool,words:String)->void:
	checks+=1
	if not value:
		failed+=1
		printerr("FAIL ",words)

func _scroll_to(b:Control)->void:
	var node:Node=b
	var scroll:ScrollContainer=null
	while node!=null and scroll==null:
		scroll=node as ScrollContainer
		node=node.get_parent()
	if scroll!=null:
		var target:=int(b.global_position.y-scroll.global_position.y)
		scroll.scroll_vertical=clampi(target,0,maxi(0,int(scroll.get_v_scroll_bar().max_value)))
		await process_frame
		await process_frame

func labels_of(ui)->Array:
	var out:Array=[]
	for l in ui.content.find_children("*","Label",true,false):
		if is_instance_valid(l):out.append(str(l.text))
	return out

func has_text(ui,needle:String)->bool:
	return labels_of(ui).any(func(t):return needle in t)

func find_btn(ui,prefix:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if is_instance_valid(b) and b.text.begins_with(prefix):return b
	return null

func find_link(ui,words:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if is_instance_valid(b) and words in b.text:return b
	return null

func press(b:Button,item:String)->void:
	if b==null or not is_instance_valid(b):
		check(false,"找不到 "+item)
		return
	await _scroll_to(b)
	if not is_instance_valid(b):
		check(false,"页面刷新后失去 "+item)
		return
	var center:Vector2=b.get_global_rect().get_center()
	check(Rect2(Vector2.ZERO,Vector2(root.size)).has_point(center),item+" 屏内位置")
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=center
		click.global_position=center
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click,true)
		await process_frame
	await process_frame

func tap(b:Button,item:String)->void:
	if b==null or not is_instance_valid(b):
		check(false,"找不到 "+item)
		return
	await _scroll_to(b)
	if not is_instance_valid(b):
		check(false,"页面刷新后失去 "+item)
		return
	var center:Vector2=b.get_global_rect().get_center()
	var hit:=[false]
	b.pressed.connect(func():hit[0]=true)
	for down in [true,false]:
		var ev:=InputEventScreenTouch.new()
		ev.index=3
		ev.position=center
		ev.pressed=down
		root.push_input(ev,true)
		await process_frame
	await process_frame
	check(hit[0],item+" 触屏可触发")

class MHost extends ScrollContainer:
	## 集市页宿主：真实 WeekendMarketMenu 渲染与按钮。
	var phone:=false
	var content:=VBoxContainer.new()
	var menu
	var page:=""
	var game:={}
	func build(sim)->void:
		menu=MarketMenu.new()
		game={"sim":sim,"north":{"active":"","toggle":func(_s,_k)->void:pass}}
		size=Vector2(900,760)
		horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		add_child(content)
	func button(parent:Node,words:String,action:Callable,_active:bool,pt:int=0)->Button:
		var b:=Button.new()
		b.text=words
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		parent.add_child(b)
		b.pressed.connect(action)
		return b
	func label(parent:Node,words:String,pt:int,color:String)->Label:
		var l:=Label.new()
		l.text=words
		l.add_theme_font_size_override("font_size",pt)
		l.add_theme_color_override("font_color",Color(color))
		parent.add_child(l)
		return l
	func show_page(where:String)->void:
		page=where
		rebuild()
	func rebuild()->void:
		for c in content.get_children():
			content.remove_child(c)
			c.queue_free()
		menu.page(self)

class KHost extends ScrollContainer:
	## 厨房页宿主：真实 kitchen_menu 渲染与按钮。
	var phone:=false
	var content:=VBoxContainer.new()
	var menu
	var daily
	var game:={}
	var page:=""
	var destination:=""
	var portable:=false
	var bold:Font=Folio.RoundFace
	var regular:Font=Folio.RoundFace
	func build(sim)->void:
		menu=Menu.new()
		daily=Daily.new()
		daily.ui=self
		daily.sim=sim
		game={"sim":sim,"near_name":"客厅","celebrate":Callable(self,"_noop"),
			"after":{"go":Callable(self,"_noop")}}
		size=Vector2(560,880)
		horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		add_child(content)
	func _noop(_x=0)->void:pass
	func button(parent:Node,words:String,action:Callable,_active:bool,pt:int=0)->Button:
		var b:=Button.new()
		b.text=words
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		parent.add_child(b)
		b.pressed.connect(action)
		return b
	func label(parent:Node,words:String,pt:int,color:String)->Label:
		var l:=Label.new()
		l.text=words
		l.add_theme_font_size_override("font_size",pt)
		l.add_theme_color_override("font_color",Color(color))
		parent.add_child(l)
		return l
	func style(color:String,radius:int)->StyleBoxFlat:
		var s:=StyleBoxFlat.new()
		s.bg_color=Color(color)
		s.set_corner_radius_all(radius)
		s.set_border_width_all(0)
		return s
	func show_page(where:String)->void:
		page=where
		destination=where
		rebuild()
	func travel(place:String)->void:
		destination=place
	func rebuild()->void:
		for c in content.get_children():
			content.remove_child(c)
			c.queue_free()
		menu.page(self)

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run()->void:
	_grant()
	_recognize()
	_cook_all()
	_saves()
	_produce()
	await _stall_ui()
	await _kitchen_ui()
	check(checks>=240,"专项全部执行")
	print("snow_market_recipes ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _deal(m:Market,s,key:String)->int:
	## 招呼当前客人，按 key 打包并以正确找零成交，返回收价。
	check(m.greet(s),"招呼")
	var guest:String=m.customer().guest
	check(m.pack(s,key),"打包给 "+guest)
	var due:int=m.change_due()
	var price:int=Market.find_row(m.shelf,key).price
	check(m.checkout(s,due) and due==(10-price%10)%10,"正确找零成交 "+guest)
	return price

func _stock(sim:Session,item:String,n:int)->void:
	## 测试备货：散装原料走厨房订货单（bag.kitchen_order 直接入冰箱），其余按店铺货架代买。
	sim.bag.money=99999
	for i in n:
		var done:=false
		if Catalog.KITCHEN_ORDER.has(item):
			done=sim.bag.kitchen_order(0,item)
		else:
			for shop in Catalog.SHOPS:
				if Catalog.sells(shop,item):
					done=sim.bag.buy(0,item,shop)
					if done:break
		check(done,"备料 "+item)

func _k_row(m:Market,s:Session,id:int)->Dictionary:
	## 按制作号找料理台货行。整只蛋糕的键是 k:编号:1，不能假设 :0。
	for r in m.goods(s):
		if r.source=="k" and r.id==id:return r
	return {}

func _grant()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	var bag:=s.bag
	for item in ["胡萝卜","胡萝卜","胡萝卜","胡萝卜","胡萝卜","胡萝卜","牛奶","牛奶","牛奶","苹果","苹果","苹果"]:
		check(bag.buy(0,item),"备料 "+item)
	check(bag.store_harvest("草莓",6),"备草莓")
	var soup0:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	var soup1:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	check(m.open_stall(s,0),"开摊")
	# 第一天：三位熟客首次各买一样，只记口味不发卡。
	check(m.list_good(s,"k:%d:0"%soup0,14),"挂浓汤")
	check(_deal(m,s,"k:%d:0"%soup0)==14,"阿栗买汤")
	check(m.regulars["阿栗"]=="胡萝卜浓汤" and m.recipe_cards.is_empty(),"首买只记口味不发卡")
	check(m.list_good(s,"g:2:0",3),"挂苹果")
	check(_deal(m,s,"g:2:0")==3,"小枫买苹果")
	check(m.regulars["小枫"]=="苹果","苹果口味入簿")
	check(m.list_good(s,"g:1:0",4),"挂草莓")
	check(_deal(m,s,"g:1:0")==4,"花卷买草莓")
	check(m.regulars["花卷"]=="草莓","草莓口味入簿")
	check(m.sold==3 and m.revenue==21 and m.turn==3,"首日账款守恒")
	check(m.close(s),"收摊")
	check(m.recipe_cards.is_empty(),"第一天仍无食谱卡")
	# 第二天：复购同款的三位熟客各送来一张自家食谱。
	s.date=27
	check(m.open_stall(s,0) and m.turn==0,"次日重开客流轮换")
	check(m.customer().guest=="小枫","第二天首组是小枫")
	check(m.list_good(s,"g:2:0",3),"再挂苹果")
	check(_deal(m,s,"g:2:0")==3,"小枫复购苹果")
	check(m.recipe_cards.has("小枫") and m.recipe_cards["小枫"]==20261227,"小枫送来橘子苹果茶")
	check(m.message.contains("送你的「橘子苹果茶」收进了厨房的集市食谱"),"发卡文案")
	check(bag.quantity(0,"苹果")==1,"苹果逐笔扣减")
	check(m.list_good(s,"g:1:0",4),"再挂草莓")
	check(_deal(m,s,"g:1:0")==4,"花卷复购草莓")
	check(m.recipe_cards["花卷"]==20261227,"蔬果复购同样送卡")
	check(m.list_good(s,"k:%d:0"%soup1,14),"挂第二天浓汤")
	for i in 3:
		check(m.greet(s) and m.pass_guest(s),"送客 %d"%i)
	check(m.customer().guest=="阿栗","第五组轮到阿栗")
	check(_deal(m,s,"k:%d:0"%soup1)==14,"阿栗复购浓汤")
	check(m.message.contains("送你的「松子南瓜粥」收进了厨房的集市食谱"),"阿栗发卡文案")
	check(m.recipe_cards.size()==3 and m.recipe_cards["阿栗"]==20261227,"恰好三张卡同日")
	check(m.sold==3 and m.revenue==21,"次日账款守恒")
	check(s.source.days.kitchen.left(soup1)==0,"成交浓汤已扣")
	check(s.days.diary.pages[20261227].lines.any(func(l):return l.kind=="集市" and "送你的" in l.detail),"日记记下赠卡")

func _recognize()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	var shopping:={"胡萝卜":4,"牛奶":7,"鸡蛋":5,"面粉":5,"奶油":5,"苹果":9,"浓可可":1,"米饭":4,"南瓜":7,"松子":4}
	for item in shopping:
		_stock(s,item,shopping[item])
	# 12-26 首组阿栗：首买只记口味。
	var soup:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	check(m.open_stall(s,0) and m.list_good(s,"k:%d:0"%soup,14),"挂牌")
	check(_deal(m,s,"k:%d:0"%soup)==14,"首买成交")
	check(m.regulars["阿栗"]=="胡萝卜浓汤" and m.recipe_cards.is_empty(),"首买不发卡")
	# 12-27 第五组阿栗复购，发卡。
	s.date=27
	check(m.open_stall(s,0),"次日开摊")
	var soup2:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	check(m.list_good(s,"k:%d:0"%soup2,14),"挂复购浓汤")
	for i in 5:
		check(m.greet(s) and m.pass_guest(s),"让过 %d 组"%i)
	check(m.customer().guest=="阿栗","轮到阿栗复购")
	check(_deal(m,s,"k:%d:0"%soup2)==14,"复购成交")
	check(m.recipe_cards.has("阿栗") and m.recipe_cards["阿栗"]==20261227,"复购发卡")
	# 2027-01-03 阿栗在第四组：手抄方照做，摊前认出。
	s.year=2027
	s.month=1
	s.date=3
	var plan:Dictionary=m.card_plan("阿栗")
	if plan.is_empty():
		check(false,"阿栗手抄方可读")
		return
	check(Recipes.valid(plan),"阿栗手抄方合法")
	check(plan.finish=="慢炖" and plan.items=={"米饭":1,"南瓜":2,"松子":1},"手抄方配料一致")
	var made:int=s.cook(plan)
	check(made>=0,"照手抄方煮得出来")
	check(m.open_stall(s,0),"跨年开摊")
	check(m.list_good(s,"k:%d:0"%made,14),"先挂手抄方成菜")
	var row:Dictionary=Market.find_row(m.goods(s),"k:%d:0"%made)
	for i in 3:
		check(m.greet(s) and m.pass_guest(s),"跨年让过 %d 组"%i)
	check(m.customer().guest=="阿栗","第四组是阿栗")
	check(row.flavor=="暖锅杂烩粥" and Recipes.table_food(row.flavor),"成菜按厨房原菜名")
	check(m.familiar(s,"阿栗",row),"熟客认出自己的食谱")
	check(m.budget(row,s)==row.suggested+4,"认出后愿多付 4 元")
	check(_deal(m,s,"k:%d:0"%made)==14,"手抄方成交")
	check(m.message.ends_with("「咦，你也把松子留到最后才放！」"),"熟客认出的台词")
	check(not m.message.contains("送你的"),"已有卡不重复赠送")
	check(m.regulars["阿栗"]=="暖锅杂烩粥","口味更新为新菜")
	check(int(m.recipe_cards.get("阿栗",-1))==20261227,"卡日期不变")
	m.close(s)
	# 识别边界：画与裱花不碍事，五要素任一不同就是另一道。布丁的卡在此注入，发卡链路已另行覆盖。
	m.recipe_cards["布丁"]=20270103
	var v_finish:Dictionary=m.card_plan("阿栗")
	v_finish.finish="留块"
	var made_v1:int=s.cook(v_finish)
	check(made_v1>=0 and not m.familiar(s,"阿栗",Market.find_row(m.goods(s),"k:%d:0"%made_v1)),"改收尾不认")
	var v_items:Dictionary=m.card_plan("阿栗")
	v_items.items={"米饭":1,"南瓜":1,"松子":1}
	var made_v2:int=s.cook(v_items)
	check(made_v2>=0 and not m.familiar(s,"阿栗",Market.find_row(m.goods(s),"k:%d:0"%made_v2)),"换用量不认")
	var v_method:Dictionary=m.card_plan("阿栗")
	v_method.method="蒸煮"
	v_method.finish="软糯"
	var made_v3:int=s.cook(v_method)
	check(made_v3>=0 and not m.familiar(s,"阿栗",Market.find_row(m.goods(s),"k:%d:0"%made_v3)),"换做法不认")
	check(not m.familiar(s,"阿栗",{"key":"g:2:0","source":"g","id":2}),"蔬果行不参与识别")
	check(not m.familiar(s,"松果",row),"没收到卡不认")
	var far:Dictionary=row.duplicate()
	far.id=999
	check(not m.familiar(s,"阿栗",far),"越界成品不认")
	# 布丁：模具夹心算本体，画与位置随便改。
	var pud:Dictionary=m.card_plan("布丁")
	check(Recipes.valid(pud) and pud.mold=="方形" and pud.filling=="苹果","布丁卡含方形苹果夹心")
	var pud_made:int=s.cook(pud)
	check(pud_made>=0 and m.familiar(s,"布丁",_k_row(m,s,pud_made)),"布丁认出自己的蛋糕")
	var no_art:Dictionary=m.card_plan("布丁")
	no_art.erase("art")
	var plain:int=s.cook(no_art)
	check(plain>=0 and m.familiar(s,"布丁",_k_row(m,s,plain)),"不画也认")
	var other_art:Dictionary=m.card_plan("布丁")
	other_art.art.marks[0].x=-550
	other_art.art.marks[0].y=550
	var moved:int=s.cook(other_art)
	check(moved>=0 and m.familiar(s,"布丁",_k_row(m,s,moved)),"换位置画也认")
	var cocoa:Dictionary=m.card_plan("布丁")
	cocoa.filling="浓可可"
	cocoa.art={"turn":0,"marks":[]}
	var wrong:int=s.cook(cocoa)
	check(wrong>=0 and not m.familiar(s,"布丁",_k_row(m,s,wrong)),"换夹心不认")
	var round_mold:Dictionary=m.card_plan("布丁")
	round_mold.mold="圆形"
	var wrong2:int=s.cook(round_mold)
	check(wrong2>=0 and not m.familiar(s,"布丁",_k_row(m,s,wrong2)),"换模具不认")

func _cook_all()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	for guest in Market.GUESTS:
		m.regulars[guest]="x"
		m.recipe_cards[guest]=20270103
	for guest in Market.GUESTS:
		var plan:Dictionary=m.card_plan(guest)
		check(Recipes.valid(plan),guest+" 的配方合法")
		var need:Dictionary=Recipes.needs(plan)
		for item in need:
			_stock(s,item,int(need[item]))
		var id:int=s.cook(plan)
		check(id>=0,guest+" 的配方照做能出锅")
		if id>=0:
			var made:Dictionary=s.source.days.kitchen.entries[id].plan
			check(made.items==plan.items and made.method==plan.method and made.finish==plan.finish,guest+" 配比照抄")
			check(m.familiar(s,guest,Market._row("k",id,"试","料理",1,false,14,19,Recipes.resolve(plan).flavor)),guest+" 认得自己教的菜")
	check(Recipes.resolve(m.card_plan("小枫")).dish=="暖果饮","小枫方子成暖果饮")
	check(Recipes.resolve(m.card_plan("花卷")).dish=="口袋三明治","花卷方子成口袋三明治")
	check(Recipes.resolve(m.card_plan("布丁")).dish=="苹果夹心蛋糕","布丁方子成苹果夹心蛋糕")
	check(Recipes.resolve(m.card_plan("松果")).dish=="手工小饼干","松果方子成手工小饼干")
	check(Recipes.resolve(m.card_plan("阿竹")).dish=="家常汤面","阿竹方子成家常汤面")

func _saves()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	for item in ["胡萝卜","胡萝卜","胡萝卜","胡萝卜","胡萝卜","胡萝卜","胡萝卜","胡萝卜","牛奶","牛奶","牛奶","牛奶"]:
		check(s.bag.buy(0,item),"存读备料")
	var soup:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	check(m.open_stall(s,0) and m.list_good(s,"k:%d:0"%soup,14),"挂牌")
	check(_deal(m,s,"k:%d:0"%soup)==14,"存档基线成交")
	check(m.regulars["阿栗"]=="胡萝卜浓汤" and m.recipe_cards.is_empty(),"基线只记口味")
	var saved:Dictionary=m.save()
	var m2:Market=Market.new()
	check(m2.restore(str_to_var(var_to_str(saved))) and m2.save()==saved,"整档往返一致")
	# 复购发卡后收摊存档。
	var soup2:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	s.date=27
	check(m.open_stall(s,0),"周日开摊")
	check(m.list_good(s,"k:%d:0"%soup2,14),"先挂复购浓汤")
	for i in 5:
		check(m.greet(s) and m.pass_guest(s),"让过 %d 组"%i)
	check(m.customer().guest=="阿栗","轮到阿栗")
	check(_deal(m,s,"k:%d:0"%soup2)==14,"复购发卡成交")
	check(m.recipe_cards.size()==1,"已有一张卡")
	m.close(s)
	var with_cards:Dictionary=m.save()
	var m3:Market=Market.new()
	check(m3.restore(str_to_var(var_to_str(with_cards))),"带卡档读回")
	check(int(m3.recipe_cards.get("阿栗",-1))==20261227,"卡随档保留")
	# 跨年：卡与口味原样带进下一年，不再重发。
	s.year=2027
	s.month=1
	s.date=3
	check(Market._valid_day(20270103) and Market._valid_day(20270102) and not Market._valid_day(20261225),"跨年周六合法 周五非法")
	var soup3:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	var money0:int=s.bag.money
	check(m.open_stall(s,0),"跨年开摊")
	check(int(m.recipe_cards.get("阿栗",-1))==20261227 and str(m.regulars.get("阿栗",""))=="胡萝卜浓汤","跨年保留记忆")
	check(m.list_good(s,"k:%d:0"%soup3,14),"先挂跨年浓汤")
	var row_plain:Dictionary=Market.find_row(m.goods(s),"k:%d:0"%soup3)
	for i in 3:
		check(m.greet(s) and m.pass_guest(s),"跨年让过 %d 组"%i)
	check(m.customer().guest=="阿栗","跨年轮到阿栗")
	check(_deal(m,s,"k:%d:0"%soup3)==14,"跨年复购成交")
	check(s.bag.money==money0+14,"账款只入一笔")
	check(m.recipe_cards.size()==1 and not m.message.contains("送你的"),"跨年后不再发卡")
	check(not m.familiar(s,"阿栗",row_plain),"普通浓汤不算熟客方")
	m.close(s)
	# 旧档缺 recipe_cards：不能推断发过卡，复购补发一次。
	var legacy:Dictionary=with_cards.duplicate(true)
	legacy.erase("recipe_cards")
	var m4:Market=Market.new()
	check(m4.restore(str_to_var(var_to_str(legacy))),"旧档可读")
	check(m4.recipe_cards.is_empty(),"旧档不发未发过的卡")
	var soup4:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	check(m4.open_stall(s,0),"旧档开摊")
	check(m4.list_good(s,"k:%d:0"%soup4,14),"旧档挂货")
	for i in 3:
		check(m4.greet(s) and m4.pass_guest(s),"旧档让过 %d 组"%i)
	check(m4.customer().guest=="阿栗","旧档轮到阿栗")
	check(m4.greet(s) and m4.pack(s,"k:%d:0"%soup4) and m4.checkout(s,6),"旧档复购成交")
	check(m4.message.contains("送你的「松子南瓜粥」"),"旧档复购补发一次")
	check(m4.recipe_cards.size()==1,"只补发一张")
	# 双缺字段的最老档也能读，主动前往记录清零。
	var oldest:Dictionary=legacy.duplicate(true)
	oldest.erase("destination")
	oldest.erase("traveler")
	var m5:Market=Market.new()
	check(m5.restore(str_to_var(var_to_str(oldest))),"最老档可读")
	check(m5.destination==-1 and m5.traveler==-1,"旧档不接管近景行程")
	# 坏卡档原子拒绝。
	var before:Dictionary=m.save()
	var bads:Array=[
		{"recipe_cards":{"阿栗":"20261227"}},
		{"recipe_cards":{"阿栗":20261225}},
		{"recipe_cards":{"阿栗":20270110}},
		{"recipe_cards":{"松果":20261226}},
		{"recipe_cards":{"陌生客":20261226}},
		{"recipe_cards":["阿栗"]},
	]
	for bad in bads:
		var d:Dictionary=before.duplicate(true)
		for k in bad:d[k]=bad[k]
		check(not m.restore(str_to_var(var_to_str(d))) and m.save()==before,"坏卡档拒绝")
	var good:Dictionary=before.duplicate(true)
	good.recipe_cards["花卷"]=20261226
	good.regulars["花卷"]="草莓"
	check(m.restore(str_to_var(var_to_str(good))) and int(m.recipe_cards.get("花卷",-1))==20261226,"合法补卡可读")

func _produce()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	for item in ["胡萝卜","草莓","苹果","苹果","茶叶","茶叶"]:
		check(s.bag.buy(0,item),"蔬果备料 "+item)
	check(m.open_stall(s,0),"开摊")
	var rows:Dictionary={}
	for row in m.goods(s):
		if row.source=="g":rows[row.key]=row
	var absent:=false
	for key in ["g:0:0","g:1:0","g:2:0","g:3:0"]:
		if not rows.has(key):
			check(false,"蔬果键在 "+key)
			absent=true
	if absent:return
	check(rows["g:0:0"].label=="胡萝卜" and rows["g:0:0"].suggested==Catalog.BASICS["胡萝卜"],"胡萝卜键与价不变")
	check(rows["g:1:0"].label=="草莓" and rows["g:1:0"].suggested==Catalog.BASICS["草莓"],"草莓键与价不变")
	check(rows["g:2:0"].label=="苹果" and rows["g:2:0"].suggested==Catalog.BASICS["苹果"],"苹果新键")
	check(rows["g:3:0"].label=="茶叶" and rows["g:3:0"].suggested==Catalog.BASICS["茶叶"],"茶叶新键")
	for key in rows:
		check(rows[key].kind=="蔬果" and not rows[key].whole and rows[key].cap==rows[key].suggested,key+" 只能原价卖")
	check(Market._valid_key("g:2:0") and Market._valid_key("g:3:0"),"新键合法")
	check(not Market._valid_key("g:4:0") and not Market._valid_key("g:3:1") and not Market._valid_key("k:0:2"),"越界键拒绝")
	# 苹果卖给对口味的客人，成交扣一份。
	check(m.list_good(s,"g:2:0",3),"挂苹果")
	check(m.greet(s) and m.pass_guest(s),"阿栗不爱蔬果先送客")
	check(m.customer().guest=="小枫","第二组是小枫")
	check(_deal(m,s,"g:2:0")==3,"苹果成交")
	check(s.bag.quantity(0,"苹果")==1,"苹果库存减一")
	check(Market.find_row(m.shelf,"g:3:0").is_empty(),"茶叶未挂牌不动")
	check(m.close(s) and s.bag.quantity(0,"茶叶")==2,"收摊不动茶叶")
	# 售罄后货键消失，不能再挂。
	s.date=27
	check(m.open_stall(s,0),"再开摊")
	check(m.list_good(s,"g:2:0",3) and m.greet(s) and m.pass_guest(s),"让过第一组")
	check(m.customer().guest=="花卷","第二组花卷")
	check(m.list_good(s,"g:2:0",3) and m.greet(s) and m.pass_guest(s),"花卷送客")
	check(m.customer().guest=="布丁","第三组布丁")
	check(m.list_good(s,"g:2:0",3) and m.greet(s) and m.pass_guest(s),"布丁送客")
	check(m.customer().guest=="松果","第四组松果")
	check(m.list_good(s,"g:2:0",3) and m.greet(s) and m.pass_guest(s),"松果送客")
	check(m.customer().guest=="阿竹","第五组阿竹")
	check(m.list_good(s,"g:2:0",3),"挂最后一份苹果")
	check(_deal(m,s,"g:2:0")==3,"最后一份苹果售出")
	check(not m.list_good(s,"g:2:0",3) and m.error.contains("这件货已不在了"),"售罄不能再挂")
	# 旧货架键 g:1:0 在新名单下依然合法。
	var saved:Dictionary=m.save()
	var m2:Market=Market.new()
	check(m2.restore(str_to_var(var_to_str(saved))),"带草莓货架的旧键存读")

func _stall_ui()->void:
	root.size=Vector2i(1280,800)
	var s:=Session.new()
	var m:Market=s.days.market
	var shopping:={"胡萝卜":4,"牛奶":2,"苹果":2,"米饭":1,"南瓜":2,"松子":1}
	for item in shopping:
		_stock(s,item,shopping[item])
	var soup0:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	var ui:MHost=MHost.new()
	root.add_child(ui)
	ui.build(s)
	ui.page="周末集市"
	await process_frame
	await process_frame
	ui.rebuild()
	await process_frame
	check(find_link(ui,"熟客上次买了什么")==null,"没有熟客记录时无熟客簿入口")
	# 真实点按开摊到成交：首买只记口味。
	var open_btn:Button=find_link(ui,"开摊")
	check(open_btn!=null and not open_btn.disabled,"有货可开摊")
	await press(open_btn,"真实点击开摊")
	var goods_btn:Button=find_btn(ui,"胡萝卜浓汤")
	check(goods_btn!=null,"摆货列表有浓汤")
	await press(goods_btn,"真实点选浓汤")
	check(has_text(ui,"建议 14 枚") and has_text(ui,"最高 19 枚"),"价签页给出建议与上限")
	await press(find_link(ui,"建议价"),"真实点建议价")
	await press(find_link(ui,"挂价签"),"真实点挂价签")
	check(find_link(ui,"挑货与改价")!=null,"挂价签后自动回到接客页")
	await press(find_link(ui,"招呼 阿栗"),"真实招呼阿栗")
	check(not has_text(ui,"熟客还惦记着"),"首次见面没有旧口味提示")
	await press(find_btn(ui,"打包一份"),"真实打包")
	check(has_text(ui,"找给客人几枚萝卜币"),"进入找零页")
	await press(find_btn(ui,"找 %d 枚"%m.change_due()),"真实点正确找零")
	check(m.sold==1 and m.regulars["阿栗"]=="胡萝卜浓汤" and m.recipe_cards.is_empty(),"UI 成交只记口味")
	check(has_text(ui,"买了胡萝卜浓汤"),"成交回执上屏")
	# 熟客簿：收摊后鼠标展开，触屏收起。
	await press(find_link(ui,"账本与收摊"),"真实开账本")
	await press(find_link(ui,"收摊"),"真实收摊")
	await process_frame
	m.regulars["小枫"]="苹果"
	ui.rebuild()
	await process_frame
	check(find_link(ui,"熟客上次买了什么")!=null,"有记录后出现熟客簿入口")
	await press(find_link(ui,"熟客上次买了什么"),"鼠标展开熟客簿")
	check(has_text(ui,"阿栗   胡萝卜浓汤"),"熟客簿列出阿栗口味")
	check(has_text(ui,"小枫   苹果"),"熟客簿列出小枫口味")
	check(not has_text(ui,"送过「"),"未发卡时没有送过标记")
	await tap(find_link(ui,"收起熟客簿"),"触屏收起熟客簿")
	await process_frame
	check(find_link(ui,"熟客上次买了什么")!=null,"收起后入口回来了")
	# 次日复购发卡走真实按钮。
	s.date=27
	s.minutes=600.
	ui.rebuild()
	await process_frame
	await press(find_link(ui,"开摊"),"次日开摊")
	var apple_btn:Button=find_btn(ui,"苹果")
	check(apple_btn!=null,"摆货列表有苹果")
	await press(apple_btn,"真实点选苹果")
	await press(find_link(ui,"建议价"),"建议价苹果")
	await press(find_link(ui,"挂价签"),"挂苹果价签")
	await press(find_link(ui,"招呼 小枫"),"招呼小枫")
	check(has_text(ui,"熟客还惦记着苹果"),"复购前提示旧口味")
	check(has_text(ui,"这次带来了自家的食谱"),"未发卡时预告送食谱")
	await press(find_btn(ui,"打包一份"),"打包苹果")
	await press(find_btn(ui,"找 %d 枚"%m.change_due()),"正确找零")
	check(m.recipe_cards.has("小枫") and m.message.contains("送你的「橘子苹果茶」"),"UI 成交发出食谱卡")
	# 阿栗在第六组：把浓汤也挂上，让过中间四组后她复购发卡。
	var soup1:int=s.cook(Recipes.recipe("胡萝卜浓汤"))
	await press(find_link(ui,"挑货与改价"),"真实回摆货页")
	await press(find_btn(ui,"胡萝卜浓汤"),"真实点选第二天浓汤")
	await press(find_link(ui,"建议价"),"建议价浓汤")
	await press(find_link(ui,"挂价签"),"挂浓汤价签")
	for i in 4:
		await press(find_link(ui,"招呼"),"让客 %d"%i)
		await press(find_link(ui,"这次不买，送客"),"送客 %d"%i)
	check(m.customer().guest=="阿栗","UI 第六组是阿栗")
	await press(find_link(ui,"招呼 阿栗"),"UI 招呼阿栗")
	await press(find_btn(ui,"打包一份"),"UI 打包浓汤")
	await press(find_btn(ui,"找 %d 枚"%m.change_due()),"UI 找零")
	check(m.message.contains("送你的「松子南瓜粥」"),"UI 复购给阿栗发卡")
	# 跨年周日阿栗在第四组，手抄方成菜上摊，摊前认出。
	s.year=2027
	s.month=1
	s.date=3
	s.minutes=600.
	var plan:Dictionary=m.card_plan("阿栗")
	if plan.is_empty():
		check(false,"UI 可读阿栗手抄方")
		ui.queue_free()
		await process_frame
		return
	var made:int=s.cook(plan)
	check(made>=0,"识别 UI 照方出锅")
	ui.rebuild()
	await process_frame
	await press(find_link(ui,"开摊"),"跨年开摊")
	var dish_btn:Button=find_btn(ui,"暖锅杂烩粥")
	check(dish_btn!=null,"手抄方成菜可上架")
	await press(dish_btn,"真实选手抄方成菜")
	await press(find_link(ui,"返回挑货"),"真实返回挑货")
	check(find_link(ui,"回摊前接客")!=null,"摆货页有回摊前入口")
	await press(find_link(ui,"回摊前接客"),"真实回摊前")
	check(find_link(ui,"挑货与改价")!=null,"空货架接客页提示补货")
	await press(find_link(ui,"挑货与改价"),"真实再进摆货页")
	await press(find_btn(ui,"暖锅杂烩粥"),"真实再选手抄方成菜")
	await press(find_link(ui,"建议价"),"建议价手抄方")
	await press(find_link(ui,"挂价签"),"挂价签")
	for i in 3:
		await press(find_link(ui,"招呼"),"招呼第 %d 组"%i)
		await press(find_link(ui,"这次不买，送客"),"送客 %d"%i)
	check(m.customer().guest=="阿栗","UI 轮到阿栗")
	await press(find_link(ui,"招呼 阿栗"),"招呼阿栗")
	check(has_text(ui,"这是阿栗教的「松子南瓜粥」"),"摊前认出熟客教的菜")
	await press(find_btn(ui,"打包一份"),"打包手抄方")
	await press(find_btn(ui,"找 %d 枚"%m.change_due()),"找零成交")
	check(m.message.ends_with("「咦，你也把松子留到最后才放！」"),"摊前熟客台词")
	check(not has_text(ui,"送你的"),"不重复赠卡")
	# 平日也能翻熟客簿。
	s.date=4
	s.minutes=600.
	m.close(s)
	ui.rebuild()
	await process_frame
	check(has_text(ui,"下次摆摊") and has_text(ui,"1 月 9 日 09:00") and has_text(ui,"原摊车照常点单"),
			"周一提示下个周六开市时间，原摊车仍营业")
	check(find_btn(ui,"开摊")==null and find_btn(ui,"去 ")==null and m.cart<0 and m.destination<0,
			"平日不能开摊或派出摆摊行程")
	check(find_link(ui,"去家庭厨房备货")!=null,"平日仍可去家庭厨房备货")
	await press(find_link(ui,"熟客上次买了什么"),"平日展开熟客簿")
	check(has_text(ui,"送过「松子南瓜粥」"),"熟客簿显示送过卡")
	ui.queue_free()
	await process_frame

func _kitchen_ui()->void:
	root.size=Vector2i(560,880)
	var s:=Session.new()
	var m:Market=s.source.days.market
	var day:=20261226
	for guest in Market.GUESTS:
		m.regulars[guest]="x"
		m.recipe_cards[guest]=day
		day+=1
	var ui:KHost=KHost.new()
	root.add_child(ui)
	ui.build(s.source)
	await process_frame
	await process_frame
	ui.rebuild()
	await process_frame
	ui.menu._go("食谱")
	await process_frame
	var cards_line:Button=find_link(ui,"集市食谱")
	check(cards_line!=null,"食谱分类出现集市食谱入口")
	check(has_text(ui,"熟客送的 6 张"),"集市食谱入口标注张数")
	await press(cards_line,"真实点开集市食谱")
	check(ui.menu.screen=="集市食谱","进入集市食谱页")
	for guest in Market.GUESTS:
		check(find_btn(ui,Market.CARDS[guest][0])!=null,"食谱列表有 "+Market.CARDS[guest][0])
	await press(find_btn(ui,"松子南瓜粥"),"真实点开阿栗的方子")
	check(has_text(ui,"南瓜煮到快认不出样子"),"纸条原文上屏")
	check(has_text(ui,"煮汤   ·   慢炖   ·   暖锅杂烩粥"),"同时显示实际成菜名")
	check(has_text(ui,"还缺"),"缺料提示在")
	_stock(s,"米饭",1)
	_stock(s,"南瓜",2)
	_stock(s,"松子",1)
	ui.rebuild()
	await process_frame
	check(find_btn(ui,"照这张食谱做")!=null,"备齐后可直接照做")
	await press(find_btn(ui,"照这张食谱做"),"真实照方开做")
	check(ui.menu.screen=="料理台" and ui.menu.pending,"进入料理台且草稿就绪")
	check(ui.menu.draft.items=={"米饭":1,"南瓜":2,"松子":1} and ui.menu.draft.finish=="慢炖","草稿等于手抄方")
	var back:Button=find_link(ui,"回到集市食谱")
	check(back!=null,"料理台可回集市食谱")
	await press(back,"真实回集市食谱")
	check(ui.menu.screen=="集市食谱","回到集市食谱页")
	await press(find_link(ui,"翻翻其他集市食谱"),"真实翻回集市食谱列表")
	await press(find_btn(ui,"双菇汤面"),"点开阿竹的方子")
	await press(find_link(ui,"展开  换掉厨房里的草稿"),"真实展开换草稿抽屉")
	var replace:Button=find_btn(ui,"收起原草稿，按这张做")
	check(replace!=null,"有草稿时出现收起提示")
	await press(replace,"真实收起草稿换方子")
	check(ui.menu.draft.items=={"意面":1,"香菇":1,"蘑菇":1,"白菜":1},"草稿换成阿竹的方子")
	await press(find_link(ui,"回到集市食谱"),"再回集市食谱")
	check(ui.menu.screen=="集市食谱","回到集市食谱页")
	await press(find_link(ui,"翻翻其他集市食谱"),"再翻回食谱列表")
	await press(find_btn(ui,"双菇汤面"),"再点阿竹的方子")
	check(find_btn(ui,"照这张食谱做")!=null,"草稿与方子一致时直接照做")
	await press(find_link(ui,"翻翻其他集市食谱"),"真实翻回食谱列表")
	check(find_btn(ui,"松子南瓜粥")!=null,"列表翻回在册")
	await press(find_link(ui,"返回分类"),"真实返回分类")
	check(ui.menu.screen=="食谱","返回分类页")
	ui.queue_free()
	await process_frame
