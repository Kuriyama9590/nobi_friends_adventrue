extends SceneTree
## N03 早餐铺专项：真实料理台账、市场互斥、菜单轮换、找零、存读防重放、旧档与跨进程重启。
const Market=preload("res://snow_street/weekend_market.gd")
const Breakfast=preload("res://snow_street/weekend_breakfast_stall.gd")
const Sim=preload("res://snow_street/life_state.gd")
const Recipes=Market.Recipes

const PARTNER_EXPECTED := [
	["咳，明明是我先伸的爪！", "盘子转顺了，回头分我吃！"],
	["慢些，咱俩倒像在抢糖。", "替你转过来了，怕你抢输。"],
	["差点撞上，还说我总走神？", "记着你顺手，我不止会看书。"],
	["别动呀，刚那表情真想拍！", "早转好啦，今天饶你不拍！"],
	["别小看我，这盘我够得着！", "稳稳转正，这回一步到位！"],
]
const REGULAR_EXPECTED := [
	"今早一看是你俩，准还是这道！",
	"还是你俩，还是这口热乎的呀！",
]

var checks:=0
var failed:=0
var game

class Session extends RefCounted:
	var source:=Sim.new([])
	var ordered:Array=[]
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
	var meeting:=false
	var story:=0.
	const HEROES=Sim.HEROES

	func _init()->void:
		reset_positions()

	func actor()->Dictionary:
		return people[selected]

	func nearby(first:int,second:int)->bool:
		return source.nearby(first,second)

	func order(zone:int,goal:Vector2,label:String,append:=false,kind:="",item:="",duration:=0.,solo:=false)->bool:
		ordered.append({"zone":zone,"goal":goal,"label":label,"append":append,"kind":kind,"item":item,"duration":duration,"solo":solo})
		return true

	func say(words:String)->void:
		source.say(words)

	func reset_positions(cart:=0)->void:
		for who in people.size():
			people[who].zone=0
			people[who].p=Market.landing(cart)+Vector2((who-2)*.34,0.)
			people[who].busy=""
			people[who].tasks=[]

	func move_to(cart:int)->void:
		actor().zone=0
		actor().p=Market.landing(cart)

	func cook(plan:Dictionary)->int:
		actor().zone=1
		actor().p=Vector2(14.55,2.05)
		var made:=source.days.kitchen.cook(source,plan)
		move_to(0)
		return made

	func restock_soup(count:int)->bool:
		for step in count*2:
			if bag.kitchen_stock(0,"胡萝卜")<count*2 and not bag.buy(0,"胡萝卜"):return false
		for step in count:
			if bag.kitchen_stock(0,"牛奶")<count and not bag.buy(0,"牛奶"):return false
		return true

func check(value:bool,words:String)->void:
	checks+=1
	if not value:
		failed+=1
		printerr("FAIL ",words)

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	var args:=OS.get_cmdline_user_args()
	var normalized:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if "--isolated" not in args or "13-breakfast/repair/appdata" not in normalized:
		quit(2)
		return
	if "--phase=restart-seed" in args:
		_restart_seed.call_deferred()
	elif "--phase=restart-check" in args:
		_restart_check.call_deferred()
	elif "--phase=timer-lifecycle" in args:
		_timer_lifecycle.call_deferred()
	else:
		_main.call_deferred()

func _main()->void:
	_dialogue_constants()
	_clock_and_guards()
	_partners_and_stock()
	_roles_and_accounting()
	_reject_close_switch()
	_regulars()
	_save_restore_guards()
	_expiry()
	await _life_menu_and_save()
	print("snow_breakfast_stall ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _dialogue_constants()->void:
	check(Breakfast.PARTNER_LINES==PARTNER_EXPECTED,"搭档台词仅为 NC043 原句")
	check(Breakfast.REGULAR_LINES==REGULAR_EXPECTED,"熟客台词仅为 NC043 原句")
	check(Breakfast.MAX_ORDERS==2 and Breakfast.MAX_PRICE==120,"两单与价格边界")

func _clock_and_guards()->void:
	var session:=Session.new()
	var market:Market=session.days.market
	var book:Breakfast=market.breakfast
	for row in [[25,false],[26,true],[27,true],[28,false]]:
		session.date=row[0]
		session.minutes=600.
		check(Breakfast.window(market,session)==row[1],"周末日期 "+str(row))
	session.date=26
	for moment in [539.99,540.,719.99,720.,1019.]:
		session.minutes=moment
		check(Breakfast.window(market,session)==(moment>=540. and moment<720.),"九至十二点端点 "+str(moment))
	session.minutes=600.
	session.days.tale.key="pot"
	check(not Breakfast.window(market,session),"剧情占用时不营业")
	session.days.tale.key=""
	check(session.restock_soup(2),"备好真实汤料")
	var soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	var egg_plan:=Recipes.recipe("煎蛋")
	session.bag.buy(0,"鸡蛋")
	var egg:=session.cook(egg_plan)
	session.bag.buy(0,"鲜鱼")
	session.bag.buy(0,"草莓")
	var dark:=session.cook(Recipes.plan("搅打",{"鲜鱼":1,"草莓":1}))
	check(soup==0 and egg==1 and dark==2,"真实料理与异常料理编号")
	check(book.dishes(market,session).all(func(row):return row.source=="k" and row.remaining>0),"仅现成厨房成品")
	check(not book.dishes(market,session).any(func(row):return row.id==dark),"黑暗料理不可摆早餐铺")
	session.reset_positions()
	var baseline:=market.save()
	session.date=28
	check(not book.open(market,session,0,1,"k:0:0") and market.save()==baseline,"工作日拒绝开张且状态不变")
	session.date=26
	for moment in [539.99,720.,1019.]:
		session.minutes=moment
		check(not book.open(market,session,0,1,"k:0:0") and market.save()==baseline,"时段外拒绝开张 "+str(moment))
	session.minutes=600.
	session.actor().p=Vector2(-18.,-42.)
	check(not book.open(market,session,0,1,"k:0:0") and market.save()==baseline,"不在摊前不能开张")
	session.reset_positions()
	check(not book.open(market,session,1,1,"k:0:0"),"邻车位置不能开本车")
	check(not book.open(market,session,0,0,"k:0:0"),"不能选自己当搭档")
	session.people[1].busy="睡觉"
	check(not book.open(market,session,0,1,"k:0:0"),"忙碌伙伴不能开张")
	session.people[1].busy=""
	session.people[1].zone=1
	check(not book.open(market,session,0,1,"k:0:0"),"不在身边伙伴不能开张")
	check(not book.open(market,session,0,1,"k:99:0"),"不存在料理不能开张")
	check(not book.open(market,session,0,1,"g:0:0"),"生鲜不能冒充成品早餐")
	check(not book.open(market,session,0,1,"k:2:0"),"异常料理不能开张")
	check(market.save()==baseline,"全部失败开张无副作用")
	session.people[1].zone=0
	session.people[1].p=Market.landing(0)+Vector2(-.34,0.)
	session.minutes=540.
	check(book.open(market,session,0,1,"k:0:0"),"九点整可开张")
	check(book.active and book.day==20261226 and book.owner==0 and book.helper==1,"开张对象与日期")
	check(book.turn==0 and book.sold==0 and book.revenue==0 and not book.practice and not book.credited,"开张计数清零")
	check(market.cart==0 and market.owner==0 and market.helper==1 and market.shelf.size()==1,"共享摊位字段一致")
	check(book.close(market,session) and not book.active and market.cart==-1,"完整收摊恢复空桩")

func _partners_and_stock()->void:
	var session:=Session.new()
	var market:Market=session.days.market
	var book:Breakfast=market.breakfast
	check(session.restock_soup(2),"备料")
	var soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	session.bag.buy(0,"鸡蛋")
	var egg:=session.cook(Recipes.recipe("煎蛋"))
	session.reset_positions()
	var available:=book.partners(market,session)
	check(available.size()==4 and 0 not in available and available.has(1),"只列出身边空闲伙伴")
	session.people[1].busy="排队"
	check(not book.partners(market,session).has(1),"忙碌伙伴不可选")
	session.people[1].busy=""
	session.people[1].p=Vector2(-18.,-42.)
	check(not book.partners(market,session).has(1),"走远伙伴不可选")
	session.reset_positions()
	var rows:=book.dishes(market,session)
	check(Market.find_row(rows,"k:%d:0"%soup).remaining==1 and Market.find_row(rows,"k:%d:0"%egg).remaining==1,"两道真实现成菜")
	var separate:=Session.new()
	check(separate.restock_soup(1),"饭盒备料")
	var packed_soup:=separate.cook(Recipes.recipe("胡萝卜浓汤"))
	separate.bag.buy(0,"鸡蛋")
	var spare_egg:=separate.cook(Recipes.recipe("煎蛋"))
	separate.actor().zone=1
	separate.actor().p=Vector2(14.55,2.05)
	separate.people[1].zone=1
	separate.people[1].p=separate.actor().p+Vector2(.3,0.)
	check(separate.days.kitchen.pack(separate.source,packed_soup,1,"竹编盒",0),"一份汤装入伙伴饭盒")
	check(separate.days.kitchen.left(packed_soup)==0 and separate.days.kitchen.left(spare_egg)==1 and separate.days.kitchen.packs.size()==1,"装盒占一份并保留饭盒记录")
	separate.reset_positions()
	var separate_market:Market=separate.days.market
	var separate_book:Breakfast=separate_market.breakfast
	var after_pack:=separate_book.dishes(separate_market,separate)
	check(Market.find_row(after_pack,"k:%d:0"%packed_soup).is_empty(),"已装盒份数不显示为可卖")
	check(not Market.find_row(after_pack,"k:%d:0"%spare_egg).is_empty(),"其他厨房成品不受影响")
	check(not separate_book.open(separate_market,separate,0,1,"k:%d:0"%packed_soup),"已被占用的料理不能开早餐铺")
	check(separate.days.kitchen.left(packed_soup)==0 and separate.days.kitchen.packs.size()==1,"开张失败不碰预留饭盒")

func _roles_and_accounting()->void:
	var session:=Session.new()
	var market:Market=session.days.market
	var book:Breakfast=market.breakfast
	var kitchen=session.days.kitchen
	check(session.restock_soup(4),"备好真实汤料")
	var untouched_soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	session.bag.buy(0,"鸡蛋")
	var untouched_egg:=session.cook(Recipes.recipe("煎蛋"))
	check(session.bag.buy(0,"牛奶") and session.bag.buy(0,"面粉") and session.bag.buy(0,"鸡蛋"),"备齐蛋糕胚原料")
	var cake:=session.cook(Recipes.recipe(Recipes.BASE_NAME))
	check(kitchen.cut(cake),"整只蛋糕切成可逐份出售的早餐")
	session.reset_positions()
	check(untouched_soup==0 and untouched_egg==1 and cake==2,"三份真实成品")
	var money_before:int=session.bag.money
	var carrots_before:int=session.bag.kitchen_stock(0,"胡萝卜")
	var milk_before:int=session.bag.kitchen_stock(0,"牛奶")
	check(book.open(market,session,0,1,"k:%d:0"%cake),"开卖可分份的真实早餐")
	var row:Dictionary=book.dish_row(market,session)
	var price:int=int(row.suggested)
	check(price>0 and price==book.dish_price and book.dish_label==row.label,"售价与真实货签一致")
	check(int(row.remaining)==5,"切块后料理台五份可逐份点单")
	check(book.partner_line()=="" and book.regular_line(book.customer(market).guest)=="","开张未递盘无台词")
	check(book.greeter()==0 and book.plater()==1,"首单摊主招呼搭档摆盘")
	var before:=market.save()
	check(not market.open_stall(session,0) and market.save()==before,"互斥：早餐中不能普通开摊")
	check(not market.list_good(session,"k:1:0",1) and market.save()==before,"互斥：不能普通上架")
	check(not market.greet(session) and market.save()==before,"互斥：不能普通招呼")
	check(not market.travel(session,1) and market.save()==before,"早餐中不能改去别车")
	check(book.greet(market,session) and book.stage==1 and market.greeted,"招呼进入摆盘前")
	check(not book.greet(market,session) and book.stage==1,"重复招呼无效")
	check(book.partner_line()=="","仅摆盘阶段递盘台词")
	check(book.plate(market,session) and book.stage==2 and book.line_turn==0,"搭档摆盘进入找零")
	check(book.partner_line()==PARTNER_EXPECTED[1][0],"首次与 Bobo 递盘原句")
	var due:=book.change_due()
	check(due==(10-price%10)%10 and due in range(10),"找零计算")
	var pending:=market.save()
	var wrong:=(due+3)%10
	check(not book.checkout(market,session,wrong),"错误找零拒绝")
	check(market.error.contains("数目不对") and market.save()==pending,"错误找零不扣货不加钱")
	check(session.bag.money==money_before and kitchen.left(cake)==5 and book.turn==0 and book.sold==0,"错数后台账原样")
	check(book.pairs.is_empty() and book.visits.is_empty(),"错数不计搭档与熟客")
	session.move_to(1)
	check(not book.checkout(market,session,due) and market.save()==pending,"摊主离开不成交")
	session.move_to(0)
	session.selected=2
	check(not book.checkout(market,session,due) and market.save()==pending,"换人不能代收")
	session.selected=0
	session.people[1].busy="拍照"
	check(not book.checkout(market,session,due) and market.save()==pending,"搭档忙碌暂停成交")
	session.people[1].busy=""
	session.people[1].p=Vector2(-18.,-42.)
	check(not book.checkout(market,session,due) and market.save()==pending,"搭档离开暂停成交")
	session.reset_positions()
	session.move_to(1)
	check(market.travel(session,book.cart),"早餐营业中可从别处排回原摊车")
	check(market.destination==-1 and market.traveler==-1 and market.save()==pending,"回早餐摊不写普通摊快捷目的地")
	session.reset_positions()
	var first_guest:String=book.customer(market).guest
	check(book.checkout(market,session,due),"正确找零成交")
	check(session.bag.money==money_before+price and book.revenue==price and book.sold==1,"钱款一次入账")
	check(kitchen.left(cake)==4 and kitchen.left(untouched_soup)==1 and kitchen.left(untouched_egg)==1,"只扣所选料理一份")
	check(session.bag.kitchen_stock(0,"胡萝卜")==carrots_before and session.bag.kitchen_stock(0,"牛奶")==milk_before,"备菜原料不被额外扣减")
	check(book.turn==1 and book.stage==0 and book.pairs.get("0:1",0)==1 and book.credited,"首笔成交记一次搭档经历")
	check(book.visits.get(first_guest,{}).get("pair","")=="0:1" and book.visits.get(first_guest,{}).get("dish","")==book.dish_flavor,"熟客记录真实搭档与菜")
	check(book.visits.get(first_guest,{}).get("count",0)==1,"首次熟客计数")
	var words:String=market.message
	check(words.contains(PARTNER_EXPECTED[1][0]) and words.contains("收到 %d 枚"%price),"成交回执含原句与金额")
	check(book.partner_line()=="" and book.regular_line(first_guest)=="","成交后不重复出递盘台词")
	var diary:Array=session.days.diary.pages[Market.date(session)].lines
	check(diary.any(func(line):return line.kind=="集市" and line.who==[0,1] and line.detail.contains(PARTNER_EXPECTED[1][0])),"日记落账含搭档原句")
	var after_first:=market.save()
	check(not book.checkout(market,session,due) and market.save()==after_first,"同实例不可重放首单")
	check(book.greeter()==1 and book.plater()==0,"第二单轮换搭档招呼摊主摆盘")
	var second_guest:String=book.customer(market).guest
	check(second_guest!=first_guest,"第二单轮到下一位客人")
	check(book.greet(market,session) and book.plate(market,session),"第二单招呼摆盘")
	check(book.partner_line()==PARTNER_EXPECTED[1][0],"同一上午仍沿用本次首次默契")
	check(book.checkout(market,session,book.change_due()),"第二单成交")
	check(session.bag.money==money_before+price*2 and book.revenue==price*2 and book.sold==2,"两单逐笔入账")
	check(kitchen.left(cake)==3 and kitchen.left(untouched_soup)==1 and kitchen.left(untouched_egg)==1,"第二单也只扣一份")
	check(book.turn==2 and book.sold==2 and book.stage==3,"两单上限到达")
	check(book.pairs.get("0:1",0)==1,"同一场两单只记一次搭档经历")
	check(book.visits.get(second_guest,{}).get("count",0)==1,"第二位客人独立计数")
	var finished:=market.save()
	check(not book.greet(market,session) and not book.plate(market,session),"两单后不能再接")
	check(not book.reject(market,session) and not book.checkout(market,session,due),"两单后不能拒单或再收款")
	check(not book.open(market,session,0,1,"k:%d:0"%untouched_egg),"两单后即使有余菜同日也不能重开")
	check(market.save()==finished,"完成态重复操作无副作用")
	var stock_after:int=kitchen.left(untouched_egg)
	check(book.close(market,session) and not book.active and market.cart==-1,"两单后收摊")
	check(kitchen.left(untouched_egg)==stock_after and kitchen.left(cake)==3 and session.bag.money==money_before+price*2,"收摊不碰余货")
	session.date=27
	session.minutes=600.
	check(book.open(market,session,0,1,"k:%d:0"%untouched_egg),"次日可重新开张")
	check(book.day==20261227 and book.turn==0 and book.sold==0 and book.revenue==0,"次日当日计数重置")
	check(book.practice and book.pairs.get("0:1",0)==1 and not book.credited,"次日沿用搭档经历")
	check(book.greet(market,session) and book.plate(market,session),"次日再次递盘")
	check(book.partner_line()==PARTNER_EXPECTED[1][1],"再次与 Bobo 递盘原句")
	check(book.close(market,session) and session.bag.money==money_before+price*2 and kitchen.left(untouched_egg)==1,"次日未成交收摊不扣钱货")

func _reject_close_switch()->void:
	var session:=Session.new()
	var market:Market=session.days.market
	var book:Breakfast=market.breakfast
	check(session.restock_soup(2),"拒单测试备料")
	var soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	check(soup==0,"真实菜品")
	session.reset_positions()
	var money_before:int=session.bag.money
	var stock_before:int=session.days.kitchen.left(soup)
	check(book.open(market,session,0,1,"k:0:0"),"开张为拒单路径")
	check(book.greet(market,session) and book.reject(market,session),"招呼后拒单")
	check(book.turn==1 and book.sold==0 and book.revenue==0 and book.stage==0,"拒单占一单且不成交")
	check(session.bag.money==money_before and session.days.kitchen.left(soup)==stock_before,"拒单不扣钱货")
	check(book.pairs.is_empty() and book.visits.is_empty(),"拒单不记搭档与熟客")
	check(book.reject(market,session) and book.turn==2 and book.stage==3,"第二单拒单也到上限")
	check(not book.reject(market,session) and book.turn==2,"超过两单不能继续拒单")
	check(book.close(market,session),"拒单后收摊")
	check(session.restock_soup(2),"续备两锅")
	var first_soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	var second_soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	check(first_soup>=1 and second_soup>=2,"重新备好两份")
	session.reset_positions()
	check(market.open_stall(session,0,1,0,2,1),"早餐后可正常开普通摊")
	check(not book.active and market.cart==0 and market.owner==0 and market.helper==2,"普通摊字段独立")
	check(not book.open(market,session,0,1,"k:%d:0"%first_soup),"普通摊营业时早餐互斥")
	check(market.close(session),"普通摊可正常收摊")

	var mid:=Session.new()
	var mid_market:Market=mid.days.market
	var mid_book:Breakfast=mid_market.breakfast
	check(mid.restock_soup(2),"中途收摊备料")
	var mid_soup:=mid.cook(Recipes.recipe("胡萝卜浓汤"))
	mid.reset_positions()
	check(mid_book.open(mid_market,mid,0,1,"k:%d:0"%mid_soup),"中途收摊开张")
	check(mid_book.greet(mid_market,mid) and mid_book.plate(mid_market,mid),"待找零断点")
	var mid_money:int=mid.bag.money
	var mid_stock:int=mid.days.kitchen.left(mid_soup)
	check(mid_book.close(mid_market,mid) and not mid_book.active,"顾客待收款时提前收摊")
	check(mid.bag.money==mid_money and mid.days.kitchen.left(mid_soup)==mid_stock,"提前收摊不误扣不错加")
	check(mid_book.turn==0 and mid_book.sold==0 and mid_book.pairs.is_empty() and mid_book.visits.is_empty(),"取消的半单不计成交")
	check(mid_market.destination==-1 and mid_market.traveler==-1 and mid_market.shelf.is_empty(),"撤摊清空行程与货架")
	check(mid_book.open(mid_market,mid,0,1,"k:%d:0"%mid_soup),"同日可正常重开")
	check(not mid_book.practice and mid_book.turn==0,"未成交不提前获得二次默契")
	check(mid_book.close(mid_market,mid),"重开后收摊")

	var switch_session:=Session.new()
	var switch_market:Market=switch_session.days.market
	var switch_book:Breakfast=switch_market.breakfast
	check(switch_session.restock_soup(2),"切换测试备料")
	var switch_first:=switch_session.cook(Recipes.recipe("胡萝卜浓汤"))
	var switch_second:=switch_session.cook(Recipes.recipe("胡萝卜浓汤"))
	switch_session.reset_positions()
	check(switch_market.open_stall(switch_session,0,0,0,1,0),"先开普通摊")
	check(not switch_book.open(switch_market,switch_session,0,1,"k:%d:0"%switch_first),"普通摊中不能并开早餐")
	check(switch_market.list_good(switch_session,"k:%d:0"%switch_first,switch_session.days.market.goods(switch_session)[0].suggested),"普通摊照常挂货")
	check(switch_market.close(switch_session),"先收普通摊")
	check(switch_book.open(switch_market,switch_session,0,1,"k:%d:0"%switch_first),"收普通摊后早餐可开")
	check(switch_book.greet(switch_market,switch_session) and switch_book.plate(switch_market,switch_session),"早餐待找零")
	var switch_before:=switch_market.save()
	check(not switch_market.greet(switch_session) and not switch_market.pack(switch_session,"k:%d:0"%switch_first),"早餐中普通收银接口全拒绝")
	check(not switch_market.checkout(switch_session,0) and switch_market.save()==switch_before,"早餐中普通结账拒绝且无副作用")
	check(switch_book.checkout(switch_market,switch_session,switch_book.change_due()),"早餐成交")
	check(switch_book.turn==1 and switch_book.sold==1 and switch_book.pairs.get("0:1",0)==1,"成交记一次经历")
	check(switch_book.close(switch_market,switch_session),"早餐营业中通过集市收摊代理关闭")
	check(not switch_book.active and switch_market.cart==-1,"代理关闭正确复位")
	check(switch_book.open(switch_market,switch_session,0,1,"k:%d:0"%switch_second),"同日换一道现成菜重开")
	check(switch_book.practice and switch_book.turn==1 and switch_book.sold==1,"同日重开保留已成交统计与默契")
	check(switch_book.greet(switch_market,switch_session) and switch_book.plate(switch_market,switch_session),"第二场摆盘")
	check(switch_book.partner_line()==PARTNER_EXPECTED[1][1],"同日第二场使用再次递盘原句")
	check(switch_book.checkout(switch_market,switch_session,switch_book.change_due()),"第二场成交")
	check(switch_book.pairs.get("0:1",0)==2 and switch_book.turn==2 and switch_book.sold==2,"第二场再记一次搭档经历")
	check(switch_book.close(switch_market,switch_session),"第二场收摊")

func _regulars()->void:
	var session:=Session.new()
	var market:Market=session.days.market
	var book:Breakfast=market.breakfast
	check(session.restock_soup(6),"熟客测试备料")
	var first_soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	session.reset_positions()
	check(book.open(market,session,0,1,"k:%d:0"%first_soup),"首次同搭档开张")
	check(book.greet(market,session) and book.plate(market,session),"首次递盘")
	var guest_first:String=book.customer(market).guest
	check(book.regular_line(guest_first)=="" and book.regular_line("陌生人")=="","首次与陌生客人无熟客句")
	check(book.checkout(market,session,book.change_due()),"首次成交")
	check(book.visits.get(guest_first,{}).get("count",0)==1,"首次熟客计数为一")
	check(book.close(market,session),"首次收摊")

	session.year=2027
	session.month=1
	session.date=24
	session.minutes=600.
	var second_soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	session.reset_positions()
	check(book.open(market,session,0,1,"k:%d:0"%second_soup),"四十二天后同对搭档开张")
	check(book.greet(market,session) and book.plate(market,session),"第二次递盘")
	check(book.customer(market).guest==guest_first,"同一熟客再次来到摊前")
	check(book.regular_line(guest_first)==REGULAR_EXPECTED[0],"同搭档同菜第一次认出原句")
	check(book.checkout(market,session,book.change_due()),"熟客第二次成交")
	var message:String=market.message
	check(message.contains(REGULAR_EXPECTED[0]) and message.contains(PARTNER_EXPECTED[1][1]),"熟客句与二次搭档句按条件同现")
	check(book.visits.get(guest_first,{}).get("count",0)==2,"熟客计数递增为二")
	check(book.close(market,session),"第二次收摊")

	session.year=2027
	session.month=2
	session.date=14
	session.minutes=600.
	var third_soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	session.reset_positions()
	check(book.open(market,session,0,1,"k:%d:0"%third_soup),"再六周同对搭档开张")
	check(book.greet(market,session) and book.plate(market,session),"第三次递盘")
	check(book.customer(market).guest==guest_first and book.regular_line(guest_first)==REGULAR_EXPECTED[1],"同搭档同菜第二次认出原句")
	check(book.checkout(market,session,book.change_due()),"熟客第三次成交")
	check(book.visits.get(guest_first,{}).get("count",0)==3,"熟客计数递增为三")
	check(book.close(market,session),"第三次收摊")

	session.year=2027
	session.month=4
	session.date=18
	session.minutes=600.
	var other_partner_soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	session.reset_positions()
	check(book.open(market,session,0,2,"k:%d:0"%other_partner_soup),"改换搭档开张")
	check(book.greet(market,session) and book.plate(market,session),"换搭档递盘")
	check(book.customer(market).guest==guest_first,"同一熟客再次到店")
	check(book.regular_line(guest_first)=="","同菜不同搭档不出熟客句")
	check(book.partner_line()==PARTNER_EXPECTED[2][0],"Bibi 首次递盘原句")
	check(book.checkout(market,session,book.change_due()),"换搭档成交")
	check(book.visits.get(guest_first,{}).get("pair","")=="0:2" and book.visits.get(guest_first,{}).get("count",0)==1,"换搭档重置该熟客搭配")
	check(book.close(market,session),"换搭档收摊")

	var alt:=Session.new()
	var alt_market:Market=alt.days.market
	var alt_book:Breakfast=alt_market.breakfast
	check(alt.restock_soup(4),"换菜测试备料")
	var soup_before:=alt.cook(Recipes.recipe("胡萝卜浓汤"))
	alt.reset_positions()
	check(alt_book.open(alt_market,alt,0,1,"k:%d:0"%soup_before),"换菜前先建立熟客记录")
	check(alt_book.greet(alt_market,alt) and alt_book.plate(alt_market,alt),"首菜递盘")
	var alt_guest:String=alt_book.customer(alt_market).guest
	check(alt_book.checkout(alt_market,alt,alt_book.change_due()),"首菜成交")
	check(alt_book.close(alt_market,alt),"首菜收摊")
	alt.year=2027
	alt.month=2
	alt.date=14
	alt.bag.buy(0,"鸡蛋")
	var egg_before:=alt.cook(Recipes.recipe("煎蛋"))
	alt.reset_positions()
	check(alt_book.open(alt_market,alt,0,1,"k:%d:0"%egg_before),"同搭档换菜开张")
	check(alt_book.greet(alt_market,alt) and alt_book.plate(alt_market,alt),"换菜递盘")
	check(alt_book.customer(alt_market).guest==alt_guest,"同一熟客换菜到店")
	check(alt_book.regular_line(alt_guest)=="","同搭档不同菜不出熟客句")
	check(alt_book.checkout(alt_market,alt,alt_book.change_due()),"换菜成交")
	check(alt_book.visits.get(alt_guest,{}).get("dish","")==alt_book.dish_flavor and alt_book.visits.get(alt_guest,{}).get("count",0)==1,"换菜覆盖上次菜名并重置计数")
	check(alt_book.close(alt_market,alt),"换菜收摊")

func _save_restore_guards()->void:
	var session:=Session.new()
	var market:Market=session.days.market
	var book:Breakfast=market.breakfast
	check(session.restock_soup(1),"断点存档备料")
	var soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	session.bag.buy(0,"鸡蛋")
	var other:=session.cook(Recipes.recipe("煎蛋"))
	session.reset_positions()
	check(book.open(market,session,0,1,"k:%d:0"%soup),"断点开张")
	var stage_zero:=market.save()
	var copied_market:=Market.new()
	check(copied_market.restore(str_to_var(var_to_str(stage_zero))) and copied_market.save()==stage_zero,"开张态序列化往返")
	check(copied_market.breakfast.active and copied_market.breakfast.stage==0,"恢复开张态")
	check(book.greet(market,session),"进入招呼态")
	var stage_one:=market.save()
	var resumed_one:=Market.new()
	check(resumed_one.restore(stage_one) and resumed_one.breakfast.stage==1 and resumed_one.breakfast.save()==book.save(),"招呼态可继续")
	check(resumed_one.breakfast.plate(resumed_one,session),"恢复后继续摆盘")
	check(book.plate(market,session),"原流程摆盘")
	var stage_two:=market.save()
	var resumed_two:=Market.new()
	check(resumed_two.restore(str_to_var(var_to_str(stage_two))) and resumed_two.save()==stage_two,"找零断点往返一致")
	var money_before:int=session.bag.money
	var price:int=resumed_two.breakfast.dish_price
	check(resumed_two.breakfast.checkout(resumed_two,session,resumed_two.breakfast.change_due()),"恢复后正确成交一次")
	check(session.bag.money==money_before+price and session.days.kitchen.left(soup)==0 and session.days.kitchen.left(other)==1,"恢复成交只扣一份只入一次")
	check(not resumed_two.breakfast.checkout(resumed_two,session,resumed_two.breakfast.change_due()),"恢复实例不可重放")
	check(not book.checkout(market,session,book.change_due()) and session.bag.money==money_before+price,"读档后的旧实例不能再扣")

	var legacy_source:=Session.new()
	var legacy_market:Market=legacy_source.days.market
	check(legacy_source.restock_soup(1),"旧档普通集市备料")
	var legacy_soup:=legacy_source.cook(Recipes.recipe("胡萝卜浓汤"))
	legacy_source.reset_positions()
	check(legacy_market.open_stall(legacy_source,0,1,0,1,0),"旧档样本普通开摊")
	var legacy_row:Dictionary=Market.find_row(legacy_market.goods(legacy_source),"k:%d:0"%legacy_soup)
	check(legacy_market.list_good(legacy_source,legacy_row.key,legacy_row.suggested),"旧档样本上架")
	check(legacy_market.greet(legacy_source),"旧档样本招呼")
	var legacy_save:=legacy_market.save()
	legacy_save.erase("breakfast")
	var migrated:=Market.new()
	check(migrated.restore(legacy_save),"无早餐字段旧档可恢复")
	check(not migrated.breakfast.active and migrated.breakfast.save()==Breakfast.new().save(),"旧档早餐从空白开始")
	check(migrated.cart==0 and migrated.owner==0 and migrated.greeted and migrated.shelf==legacy_market.shelf,"旧档普通摊字段保留")
	check(migrated.restore({}) and migrated.save()==Market.new().save(),"空字段旧档等价新档")

	var valid:=stage_two
	var invalid_cases:Array=[]
	var case_data:Dictionary=valid.duplicate(true)
	case_data.breakfast="坏档"
	invalid_cases.append(["早餐字段类型",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.extra=1
	invalid_cases.append(["早餐多余字段",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.version=2
	invalid_cases.append(["早餐版本",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.day=-1
	invalid_cases.append(["早餐负日期",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.stage=3
	invalid_cases.append(["未满两单完成态",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.credited=true
	case_data.breakfast.sold=0
	invalid_cases.append(["无成交却记经历",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.dish_price=121
	invalid_cases.append(["早餐价格越界",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.visits={"坏": {"pair":"9:9","dish":"x","count":1}}
	invalid_cases.append(["熟客坏搭档",case_data])
	case_data=valid.duplicate(true)
	case_data.cart=1
	invalid_cases.append(["早餐跨车不一致",case_data])
	case_data=valid.duplicate(true)
	case_data.owner=2
	invalid_cases.append(["早餐摊主不一致",case_data])
	case_data=valid.duplicate(true)
	case_data.shelf[0].price+=1
	invalid_cases.append(["早餐货签不一致",case_data])
	case_data=valid.duplicate(true)
	case_data.greeted=false
	invalid_cases.append(["早餐招呼态不一致",case_data])
	case_data=valid.duplicate(true)
	case_data.ticket="k:0:0"
	invalid_cases.append(["早餐在途普通票",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.day=20261227
	invalid_cases.append(["早餐与市场日期不一致",case_data])
	case_data=valid.duplicate(true)
	case_data.destination=1
	case_data.traveler=0
	invalid_cases.append(["早餐营业时残留普通行程",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.practice=true
	invalid_cases.append(["无经历却标再次默契",case_data])
	case_data=valid.duplicate(true)
	case_data.breakfast.line_turn=-1
	invalid_cases.append(["递盘态缺少本单递盘记录",case_data])
	case_data=valid.duplicate(true)
	case_data.shelf=[]
	invalid_cases.append(["摆盘待找零却无货签",case_data])
	case_data=stage_zero.duplicate(true)
	case_data.shelf=[]
	invalid_cases.append(["零单营业却无货签",case_data])
	for item in invalid_cases:
		var target:=Market.new()
		check(target.restore(valid),"坏档测试基准恢复")
		var before:=target.save()
		check(not target.restore(item[1]) and target.save()==before,"坏档原子拒绝："+str(item[0]))

func _expiry()->void:
	var session:=Session.new()
	var market:Market=session.days.market
	var book:Breakfast=market.breakfast
	check(session.restock_soup(1),"过期测试备料")
	var soup:=session.cook(Recipes.recipe("胡萝卜浓汤"))
	session.reset_positions()
	session.minutes=719.99
	check(book.open(market,session,0,1,"k:%d:0"%soup),"十一点五十九分开张")
	check(book.greet(market,session) and book.plate(market,session),"到十二点前待找零")
	var money_before:int=session.bag.money
	var stock_before:int=session.days.kitchen.left(soup)
	session.minutes=720.
	market.update(session,0.)
	check(not book.active and market.cart==-1 and market.shelf.is_empty(),"十二点自动收摊")
	check(session.bag.money==money_before and session.days.kitchen.left(soup)==stock_before and book.pairs.is_empty(),"到点不误扣不错加")
	check(book.turn==0 and book.sold==0 and book.visits.is_empty(),"过期未成交无记录")
	check(market.open_stall(session,0,0,0,1,0),"十二点后普通集市照常可开")
	check(market.close(session),"普通集市收摊")

	var rollover:=Session.new()
	var roll_market:Market=rollover.days.market
	var roll_book:Breakfast=roll_market.breakfast
	check(rollover.restock_soup(1),"跨日测试备料")
	var roll_soup:=rollover.cook(Recipes.recipe("胡萝卜浓汤"))
	rollover.reset_positions()
	check(roll_book.open(roll_market,rollover,0,1,"k:%d:0"%roll_soup),"跨日前开张")
	check(roll_book.greet(roll_market,rollover) and roll_book.plate(roll_market,rollover),"跨日前待找零")
	var roll_money:int=rollover.bag.money
	var roll_stock:int=rollover.days.kitchen.left(roll_soup)
	rollover.date=27
	rollover.minutes=600.
	roll_market.update(rollover,0.)
	check(not roll_book.active and roll_market.cart==-1,"跨日自动收摊")
	check(rollover.bag.money==roll_money and rollover.days.kitchen.left(roll_soup)==roll_stock,"跨日不误扣")
	check(roll_book.day==20261227 and roll_book.turn==0 and roll_book.sold==0,"跨日重置当天统计")
	rollover.days.tale.key="pot"
	var before_tale:=roll_market.save()
	check(not roll_book.open(roll_market,rollover,0,1,"k:%d:0"%roll_soup) and roll_market.save()==before_tale,"剧情占用拒绝开张且无副作用")
	rollover.days.tale.key=""

func _button_texts()->Array:
	var out:Array=[]
	for candidate in game.ui.content.find_children("*","Button",true,false):
		if is_instance_valid(candidate):out.append(str(candidate.text))
	return out

func _find_button(prefix:String,exact:=false)->Button:
	for candidate in game.ui.content.find_children("*","Button",true,false):
		if not is_instance_valid(candidate) or candidate.disabled:continue
		var matched:bool = (candidate.text == prefix) if exact else candidate.text.begins_with(prefix)
		if matched:
			return candidate
	return null

func _click(prefix:String,exact:=false)->bool:
	var target:=_find_button(prefix,exact)
	if target==null:
		printerr("MISSING BUTTON ",prefix," exact=",exact," available=",_button_texts())
		return false
	target.pressed.emit()
	return true

func _has_payment_buttons()->bool:
	return game.ui.content.find_children("*","Button",true,false).any(
		func(candidate):return candidate.text.begins_with("找 ") and candidate.text.ends_with(" 枚"))

func _has_text(needle:String)->bool:
	for label in game.ui.content.find_children("*","Label",true,false):
		if is_instance_valid(label) and needle in label.text:return true
	return false

func _settle_ui()->void:
	if game.ui.page_motion and game.ui.page_motion.is_running():
		await game.ui.page_motion.finished
	for frame in 3:
		await process_frame
	check(game.ui.content.get_combined_minimum_size().x<=game.ui.content.size.x+.5,"手帐内容不横向溢出")

func _boot()->void:
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	await process_frame
	await process_frame

func _place_stall(cart:=0)->void:
	var sim=game.sim
	for who in 5:
		sim.clear(who)
		sim.people[who].zone=0
		sim.people[who].p=sim.position_for(0,Market.landing(cart),who)
		sim.people[who].busy=""

func _set_stall(year:int,month:int,date:int,minutes:float,cart:=0)->void:
	var sim=game.sim
	sim.select(0)
	sim.detach(0)
	sim.year=year
	sim.month=month
	sim.date=date
	sim.minutes=minutes
	_place_stall(cart)
	game._update_view()

func _buy_many(item:String,count:int)->bool:
	var ok:=true
	for step in count:
		if not game.sim.bag.buy(0,item):ok=false
	return ok

func _cook_life(plan:Dictionary)->int:
	var sim=game.sim
	sim.select(0)
	sim.actor().zone=1
	sim.actor().p=Vector2(14.55,2.05)
	var made:int=sim.days.kitchen.cook(sim,plan)
	_place_stall()
	game._update_view()
	return made

func _open_breakfast_menu(dish_prefix:String,partner_name:String)->bool:
	if not _click("选择搭档"):return false
	if not _click("两只一起开早餐铺"):return false
	if not _click(dish_prefix):return false
	if not _click(partner_name,true):return false
	if not _click("开张 · 两人一起卖这道"):return false
	return true

func _art_has_label(words:String)->bool:
	for label in game.market_art.display.find_children("*","Label3D",true,false):
		if label.text==words:return true
	return false

func _life_menu_and_save()->void:
	await _boot()
	var sim=game.sim
	var ui=game.ui
	_set_stall(2026,12,26,600.)
	check(sim.bag.store_harvest("草莓",32),"实际生活备有普通摊货")
	check(_buy_many("胡萝卜",8) and _buy_many("牛奶",4),"实际生活备足早餐原料")
	var first_soup:=_cook_life(Recipes.recipe("胡萝卜浓汤"))
	var second_soup:=_cook_life(Recipes.recipe("胡萝卜浓汤"))
	check(first_soup>=0 and second_soup>=0 and first_soup!=second_soup,"实际厨房做出两份早餐")
	_place_stall()
	ui.show_page("周末集市")
	await _settle_ui()
	var market:Market=sim.days.market
	var book:Breakfast=market.breakfast
	check(ui.page=="周末集市" and Market.spot(sim)==0,"实景手帐到摊")
	check(_has_button("选择搭档、分工或早餐铺"),"摊前可展开早餐入口")
	check(_click("选择搭档") and _has_button("两只一起开早餐铺",true),"搭档折叠区显示早餐入口")
	check(_click("两只一起开早餐铺"),"主动进入早餐布置")
	check(_has_text("今天只卖哪道早餐") and _has_text("今天和谁一起守摊"),"布置页同时选真实成菜与伙伴")
	check(_find_button("#%d   "%(first_soup+1))!=null and _find_button("#%d   "%(second_soup+1))!=null,"布置页列出两道真实料理")
	check(_click("#%d   "%(first_soup+1)) and _click("Bobo",true) and _click("开张 · 两人一起卖这道"),"真实按钮选菜选伴并开张")
	await process_frame
	check(book.active and book.owner==0 and book.helper==1 and book.dish_key=="k:%d:0"%first_soup,"菜单开张绑定真实菜品与搭档")
	check(book.turn==0 and book.stage==0 and book.greeter()==0 and book.plater()==1,"首单可见分工")
	check(_has_text("Nobi 先招呼，Bobo 接着摆盘；下一单两人轮换。"),"界面标明首单轮换")
	check(not _has_payment_buttons(),"未摆盘不显示找零按钮")
	game._update_view()
	check(game.market_art.root.visible and is_instance_valid(game.market_art.display),"早餐复用现有摊车展陈")
	check(_art_has_label("摊主  Nobi") and game.market_art.display.find_children("*","CollisionObject3D",true,false).is_empty(),"摊车不增碰撞且标明摊主")
	check(is_instance_valid(game.market_art.customer) and game.market_art.customer.visible,"顾客在原摊前可见")
	check(_click("招呼 "+book.customer(market).guest),"真实按钮招呼")
	check(book.stage==1 and _has_text("已经招呼") and _has_button("Bobo摆盘 · 装好这一份"),"招呼后可见 Bobo 摆盘")
	check(_click("Bobo摆盘"),"真实按钮摆盘")
	check(book.stage==2 and book.partner_line()==PARTNER_EXPECTED[1][0],"摆盘后触发首次递盘原句")
	check(_has_payment_buttons(),"摆盘后显示玩家亲自找零")
	var due:=book.change_due()
	check(_has_button("找 %d 枚"%((due+3)%10),true) and _has_button("找 %d 枚"%((due+7)%10),true),"错误金额也可点用于反例")
	var state_before:=market.save()
	var money_before:int=sim.bag.money
	var first_left:int=sim.days.kitchen.left(first_soup)
	var second_left:int=sim.days.kitchen.left(second_soup)
	sim.people[1].busy="帮厨测试"
	ui.rebuild()
	check(not _has_payment_buttons() and _has_text("搭档暂时不在摊前"),"伙伴忙碌时隐藏收款")
	check(not book.checkout(market,sim,due) and market.save()==state_before and sim.bag.money==money_before,"伙伴忙碌不误扣")
	sim.people[1].busy=""
	ui.rebuild()
	sim.select(1)
	ui.rebuild()
	check(not _has_payment_buttons() and _has_text("换回 Nobi 再继续"),"切换角色时隐藏收款")
	check(not book.checkout(market,sim,due) and market.save()==state_before and sim.bag.money==money_before,"切换角色不误扣")
	sim.select(0)
	ui.rebuild()
	var stall_point:Vector2=sim.actor().p
	sim.actor().p=Vector2(-18.,-42.)
	ui.rebuild()
	check(not _has_payment_buttons() and _has_text("离开时早餐铺暂停"),"离开摊前暂停收款")
	check(not book.checkout(market,sim,due) and market.save()==state_before and sim.bag.money==money_before,"离开摊前不误扣")
	check(_has_button("回到 1 号摊") and _click("回到 1 号摊"),"真实按钮可排回正在营业的早餐摊")
	check(market.destination==-1 and market.traveler==-1 and not sim.actor().tasks.is_empty(),"回摊只追加行程不写普通快捷目的地")
	check(ui.page=="","回摊按钮关闭手帐并开始带路")
	sim.actor().p=stall_point
	_place_stall()
	ui.show_page("周末集市")
	await _settle_ui()
	check(_has_payment_buttons() and book.ready(market,sim),"回到摊前恢复找零")
	var break_path:="user://breakfast-ui-breakpoint-%d.cfg"%Time.get_ticks_usec()
	check(sim.save_at(break_path),"找零前保存整档")
	var wrong:=(due+3)%10
	check(_click("找 %d 枚"%wrong,true),"点击错误找零")
	check(_has_text("数目不对") and book.stage==2 and market.save()==state_before,"错误找零界面留单且账本不变")
	check(sim.bag.money==money_before and sim.days.kitchen.left(first_soup)==first_left and sim.days.kitchen.left(second_soup)==second_left,"错误找零库存钱款不动")
	var price:int=book.dish_price
	check(_click("找 %d 枚"%due,true),"点击正确找零")
	check(sim.bag.money==money_before+price and book.revenue==price and book.sold==1 and book.turn==1,"界面成交一次入账一份")
	check(sim.days.kitchen.left(first_soup)==0 and sim.days.kitchen.left(second_soup)==1,"界面成交只扣指定料理一份")
	check(book.pairs.get("0:1",0)==1 and book.visits.size()==1,"界面成交记搭档与熟客")
	check(_has_text("Bobo 先招呼，Nobi 接着摆盘；下一单两人轮换。"),"第二单界面轮换分工")
	var after_sale:=market.save()
	check(not book.checkout(market,sim,due) and market.save()==after_sale and sim.bag.money==money_before+price,"成交后连点或回放不再扣")
	check(sim.read_at(break_path),"整档回到找零前断点")
	var loaded_market:Market=sim.days.market
	var loaded_book:Breakfast=loaded_market.breakfast
	check(loaded_book.active and loaded_book.stage==2 and loaded_book.turn==0 and loaded_book.sold==0,"读档恢复早餐待找零")
	check(sim.bag.money==money_before and sim.days.kitchen.left(first_soup)==1 and sim.days.kitchen.left(second_soup)==1 and loaded_book.pairs.is_empty(),"读档恢复库存钱包与关系")
	ui.rebuild()
	game._update_view()
	check(_has_payment_buttons() and is_instance_valid(game.market_art.customer),"读档后可继续并恢复实景")
	check(_click("找 %d 枚"%due,true),"读档后再次正确找零")
	check(sim.bag.money==money_before+price and sim.days.kitchen.left(first_soup)==0 and loaded_book.pairs.get("0:1",0)==1,"读档续成交仅一次")
	var after_resume:=loaded_market.save()
	check(not loaded_book.checkout(loaded_market,sim,due) and loaded_market.save()==after_resume and sim.bag.money==money_before+price,"读档续成交不可重放")
	check(not market.breakfast.checkout(market,sim,due) and sim.bag.money==money_before+price,"旧界面市场实例不能再扣")
	check(loaded_book.turn==1 and loaded_book.stage==0 and not _has_button("招呼 "+loaded_book.customer(loaded_market).guest),"单份料理售罄后不能误开下一单")
	check(_has_text("这道早餐已经售罄"),"售罄提示可见")
	var before_close_money:int=sim.bag.money
	var before_close_first:int=sim.days.kitchen.left(first_soup)
	var before_close_second:int=sim.days.kitchen.left(second_soup)
	var before_close_pairs:=loaded_book.pairs.duplicate(true)
	check(_click("提前收摊"),"未售罄前可随时提前收摊")
	check(not loaded_book.active and loaded_market.cart==-1 and loaded_market.shelf.is_empty(),"中途收摊复位摊位")
	check(sim.bag.money==before_close_money and sim.days.kitchen.left(first_soup)==before_close_first and sim.days.kitchen.left(second_soup)==before_close_second,"中途收摊不误扣余货")
	check(loaded_book.pairs==before_close_pairs and loaded_book.turn==1 and loaded_book.sold==1,"中途收摊不新增成交或经历")
	game._update_view()
	check(not game.market_art.root.visible,"收摊后隐藏早餐展陈")
	check(ui.page=="周末集市" and _has_button("选择搭档"),"收摊回到普通集市页面")
	check(_open_breakfast_menu("#%d   "%(second_soup+1),"Bobo"),"同日中途收摊后可重开")
	await process_frame
	loaded_market=sim.days.market
	loaded_book=loaded_market.breakfast
	check(loaded_book.active and loaded_book.practice and loaded_book.turn==1 and loaded_book.sold==1,"重开沿用当日统计与二次默契")
	check(_has_text("Bobo 先招呼，Nobi 接着摆盘；下一单两人轮换。"),"重开后角色轮换成搭档先招呼")
	check(_click("招呼 "+loaded_book.customer(loaded_market).guest),"重开后真实招呼")
	check(loaded_book.stage==1 and _has_button("Nobi摆盘 · 装好这一份"),"重开后可见 Nobi 摆盘")
	check(_click("Nobi摆盘"),"重开后真实摆盘")
	check(loaded_book.stage==2 and loaded_book.partner_line()==PARTNER_EXPECTED[1][1],"再次搭档递盘使用第二句")
	var due_two:=loaded_book.change_due()
	check(_click("找 %d 枚"%due_two,true),"重开后正确找零")
	check(loaded_book.turn==2 and loaded_book.stage==3 and loaded_book.sold==2,"两单完成态上屏")
	check(sim.bag.money==money_before+price*2 and loaded_book.pairs.get("0:1",0)==2,"重开成交只入账一次并记第二场经历")
	check(sim.days.kitchen.left(second_soup)==0 and sim.days.kitchen.left(first_soup)==0,"两份均按实际份数扣完")
	check(_has_text("今天的两位客人都接待完啦。") and _has_button("收摊 · 余货原地保留",true),"两单后可见收摊摘要")
	check(_click("收摊 · 余货原地保留",true),"两单后真实收摊")
	check(not loaded_book.active and ui.page=="周末集市","早餐结束后回到集市")
	ui.rebuild()
	check(_click("开摊"),"早餐结束后普通集市可正常重开")
	var ordinary_market:Market=sim.days.market
	check(ordinary_market.cart==0 and not ordinary_market.breakfast.active and ordinary_market.owner==0,"普通集市恢复独立营业")
	check(not ordinary_market.breakfast.open(ordinary_market,sim,0,1,"k:%d:0"%second_soup),"普通集市营业中早餐不能并行")
	check(_click("账本与收摊") and _click("收摊"),"普通集市照常收摊")
	check(ordinary_market.cart==-1 and not ordinary_market.breakfast.active,"普通集市收摊干净")

	_set_stall(2027,1,2,719.5)
	check(_buy_many("胡萝卜",2) and _buy_many("牛奶",1),"次日实景备料")
	var third_soup:=_cook_life(Recipes.recipe("胡萝卜浓汤"))
	check(third_soup>=0,"次日实际厨房成菜")
	_place_stall()
	ui.rebuild()
	await _settle_ui()
	check(_open_breakfast_menu("#%d   "%(third_soup+1),"Bobo"),"次日通过菜单开张")
	await process_frame
	var expiry_market:Market=sim.days.market
	var expiry_book:Breakfast=expiry_market.breakfast
	check(_click("招呼 "+expiry_book.customer(expiry_market).guest) and _click("Bobo摆盘"),"到十二点前进入待找零")
	var expiry_money:int=sim.bag.money
	var expiry_stock:int=sim.days.kitchen.left(third_soup)
	sim.minutes=720.
	expiry_market.update(sim,0.)
	ui.rebuild()
	game._update_view()
	check(not expiry_book.active and expiry_market.cart==-1 and not _has_payment_buttons(),"十二点整界面与规则同步收摊")
	check(sim.bag.money==expiry_money and sim.days.kitchen.left(third_soup)==expiry_stock and expiry_book.pairs.get("0:1",0)==2,"到点自动收摊不误扣")
	check(not game.market_art.root.visible,"到点后摊车早餐层撤下")
	game.queue_free()
	await process_frame
	await process_frame

func _has_button(prefix:String,exact:=false)->bool:
	return _find_button(prefix,exact)!=null

func _market_timer(ui):
	var clock:Variant=ui.market_menu._clock
	if clock==null or not is_instance_valid(clock):return null
	return clock

func _active_content_timers(ui)->int:
	var count:=0
	for node in ui.content.find_children("*","Timer",true,false):
		if is_instance_valid(node) and node.is_inside_tree() and not node.is_stopped():count+=1
	return count

func _clock_live_once(ui)->bool:
	var clock=_market_timer(ui)
	if clock==null:return false
	return clock.get_parent()==ui.content and clock.is_inside_tree() and not clock.is_stopped() \
		and is_equal_approx(clock.wait_time,.4) and clock.get_signal_connection_list("timeout").size()==1 \
		and _active_content_timers(ui)==1

func _no_live_market_clock(ui)->bool:
	return _market_timer(ui)==null and _active_content_timers(ui)==0

func _wait_msec(ms:int)->void:
	var until:=Time.get_ticks_msec()+ms
	while Time.get_ticks_msec()<until:
		await process_frame

func _wait_revision(ui,previous:int,timeout_ms:=1500)->bool:
	var until:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<until:
		await process_frame
		if ui.market_menu._revision!=previous:return true
	return ui.market_menu._revision!=previous

func _wait_market_swap(ui,market:Market,timeout_ms:=1500)->bool:
	var until:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<until:
		await process_frame
		if is_same(ui.market_menu._m,market):return true
	return is_same(ui.market_menu._m,market)

func _wait_market_closed(ui,market:Market,book:Breakfast,timeout_ms:=1500)->bool:
	var until:=Time.get_ticks_msec()+timeout_ms
	while Time.get_ticks_msec()<until:
		await process_frame
		if not book.active and market.cart==-1:return true
	return not book.active and market.cart==-1

func _timer_lifecycle()->void:
	await _boot()
	var sim=game.sim
	var ui=game.ui
	_set_stall(2026,12,26,600.)
	check(_buy_many("胡萝卜",2) and _buy_many("牛奶",1),"时钟专测备料")
	var soup:=_cook_life(Recipes.recipe("胡萝卜浓汤"))
	check(soup>=0,"时钟专测真实成菜")
	_place_stall()
	ui.show_page("周末集市")
	await _settle_ui()
	var menu=ui.market_menu
	var clock=_market_timer(ui)
	check(_clock_live_once(ui),"进页仅挂一个运行中的集市时钟与单连接")
	var stable_rev:int=menu._revision
	await _wait_msec(520)
	check(menu._revision==stable_rev and _clock_live_once(ui),"状态未变时周期计时不重复重建")
	var old_id:int=clock.get_instance_id()
	sim.select(1)
	var ticked:bool=await _wait_revision(ui,stable_rev)
	await process_frame
	var replaced=_market_timer(ui)
	check(ticked and _clock_live_once(ui) and not is_instance_valid(clock) \
		and replaced!=null and replaced.get_instance_id()!=old_id,"状态变化由时钟刷新并释放旧钟")
	var second_rev:int=menu._revision
	sim.select(0)
	var ticked_again:bool=await _wait_revision(ui,second_rev)
	check(ticked_again and _clock_live_once(ui),"再次状态变化仍定期刷新")
	var rebuild_rev:int=menu._revision
	ui.rebuild()
	await process_frame
	check(menu._revision==rebuild_rev+1 and _clock_live_once(ui),"显式重建后仍只有一个时钟连接")
	var away_rev:int=menu._revision
	ui.show_page("生活")
	await _settle_ui()
	await _wait_msec(520)
	check(ui.page=="生活" and _no_live_market_clock(ui) and menu._revision==away_rev,"离开集市后无时钟且不错误刷新")
	ui.show_page("周末集市")
	await _settle_ui()
	check(ui.page=="周末集市" and _clock_live_once(ui),"返回集市重新挂载单时钟")
	var save_path:="user://breakfast-timer-read-%d.cfg"%Time.get_ticks_usec()
	check(sim.save_at(save_path),"时钟专测保存整档")
	var old_market_id:int=menu._m.get_instance_id()
	check(sim.read_at(save_path) and sim.days.market.get_instance_id()!=old_market_id,"时钟专测读档替换市场实例")
	var swapped:bool=await _wait_market_swap(ui,sim.days.market)
	check(swapped and _clock_live_once(ui),"读档后新时钟接棒且旧实例不再刷新")
	var market:Market=sim.days.market
	check(_open_breakfast_menu("#%d   "%(soup+1),"Bobo"),"时钟专测用真实菜单开张")
	await process_frame
	market=sim.days.market
	var book:Breakfast=market.breakfast
	check(book.active and _click("招呼 "+book.customer(market).guest) and _click("Bobo摆盘") and book.stage==2,"时钟专测进入待找零")
	var money_before:int=sim.bag.money
	var stock_before:int=sim.days.kitchen.left(soup)
	sim.minutes=720.
	var closed:bool=await _wait_market_closed(ui,market,book)
	check(closed and not book.active and market.cart==-1 and not _has_payment_buttons(),"到十二点由时钟自动收摊并撤去找零")
	check(sim.bag.money==money_before and sim.days.kitchen.left(soup)==stock_before and book.sold==0,"到点自动收摊不误扣")
	game.remove_child(ui)
	await process_frame
	ui.rebuild()
	await process_frame
	check(not ui.is_inside_tree() and menu._clock==null and _no_live_market_clock(ui),"离树重建不挂载也不启动计时器")
	game.add_child(ui)
	await process_frame
	ui.rebuild()
	await _settle_ui()
	check(ui.is_inside_tree() and _clock_live_once(ui),"重新入树返回集市恢复单时钟")
	var back_rev:int=menu._revision
	sim.select(1)
	var returned:bool=await _wait_revision(ui,back_rev)
	check(returned and _clock_live_once(ui),"重新入树后时钟仍响应状态变化")
	print("breakfast_timer_lifecycle ",checks," checks, ",failed," failures")
	game.queue_free()
	await process_frame
	await process_frame
	quit(int(failed>0))

func _restart_seed()->void:
	await _boot()
	var sim=game.sim
	var ui=game.ui
	_set_stall(2026,12,26,600.)
	check(sim.bag.store_harvest("草莓",8),"重启种子普通货")
	check(_buy_many("胡萝卜",4) and _buy_many("牛奶",2),"重启种子备料")
	var soup:=_cook_life(Recipes.recipe("胡萝卜浓汤"))
	check(sim.bag.buy(0,"鸡蛋") and _cook_life(Recipes.recipe("煎蛋"))>=0,"重启种子另备一菜")
	check(_buy_many("面粉",1) and _buy_many("鸡蛋",1),"重启种子备可分早餐原料")
	var cake:=_cook_life(Recipes.recipe(Recipes.BASE_NAME))
	check(cake>=0 and sim.days.kitchen.cut(cake),"重启种子备好积存多份的真实早餐")
	_place_stall()
	ui.show_page("周末集市")
	await _settle_ui()
	var market:Market=sim.days.market
	var book:Breakfast=market.breakfast
	check(soup==0 and cake==2 and _open_breakfast_menu("#%d   "%(cake+1),"Bobo"),"重启种子真实菜单开张")
	await process_frame
	check(_click("招呼 "+book.customer(market).guest) and _click("Bobo摆盘"),"重启种子进入待找零")
	check(book.active and book.stage==2 and sim.days.kitchen.left(cake)==5,"重启种子状态完整且五份积存未扣")
	check(sim.save_at("user://breakfast-restart.cfg"),"重启种子保存整档")
	print("breakfast_restart_seed ",checks," checks, ",failed," failures")
	game.queue_free()
	await process_frame
	await process_frame
	quit(int(failed>0))

func _restart_check()->void:
	await _boot()
	var sim=game.sim
	var ui=game.ui
	check(sim.read_at("user://breakfast-restart.cfg"),"新进程读取重启前整档")
	ui.show_page("周末集市")
	await _settle_ui()
	game._update_view()
	var market:Market=sim.days.market
	var book:Breakfast=market.breakfast
	check(book.active and book.stage==2 and book.day==20261226 and book.owner==0 and book.helper==1,"新进程恢复早餐待找零")
	var dish:Dictionary=book.dish_row(market,sim)
	check(not dish.is_empty() and int(dish.remaining)==5 and sim.days.kitchen.left(dish.id)==5,"新进程恢复同一角色订单与五份积存")
	check(_has_payment_buttons() and is_instance_valid(game.market_art.customer),"新进程界面可继续")
	var money_before:int=sim.bag.money
	var price:int=book.dish_price
	var due:=book.change_due()
	var before:=market.save()
	check(_click("找 %d 枚"%((due+3)%10),true),"新进程错误找零")
	check(book.stage==2 and market.save()==before and sim.bag.money==money_before,"新进程错误找零不扣货")
	check(_click("找 %d 枚"%due,true),"新进程正确找零")
	check(sim.bag.money==money_before+price and sim.days.kitchen.left(dish.id)==4,"新进程只扣一份余四份")
	check(book.sold==1 and book.turn==1 and book.pairs.get("0:1",0)==1,"新进程落账与经历一致")
	var after:=market.save()
	check(not book.checkout(market,sim,due) and market.save()==after and sim.bag.money==money_before+price,"重启后不可重放")
	check(_has_text("Bobo 先招呼，Nobi 接着摆盘；下一单两人轮换。"),"新进程下一单同一对角色轮换可见")
	var next_guest:String=book.customer(market).guest
	check(_click("招呼 "+next_guest) and _click("Nobi摆盘"),"新进程真实按钮完成下一单招呼摆盘")
	check(book.stage==2 and book.partner_line()==PARTNER_EXPECTED[1][0],"新进程同一对角色下一单仍用首次默契原句")
	var due_next:int=book.change_due()
	check(_click("找 %d 枚"%due_next,true),"新进程下一单正确找零")
	check(book.sold==2 and book.turn==2 and book.stage==3 and book.owner==0 and book.helper==1,"新进程同一对角色完成两单上限")
	check(sim.bag.money==money_before+price*2 and sim.days.kitchen.left(dish.id)==3,"新进程两单逐笔入账并保留三份余货")
	check(book.pairs.get("0:1",0)==1 and book.visits.size()==2 and sim.days.kitchen.left(0)==1,"同一场两单只记一次搭档经历且不占其他厨存")
	check(_has_text("今天的两位客人都接待完啦。") and _click("收摊 · 余货原地保留",true),"新进程两单后真实收摊")
	check(not book.active and market.cart==-1 and sim.days.kitchen.left(dish.id)==3,"新进程收摊保住积存余货")
	print("breakfast_restart_check ",checks," checks, ",failed," failures")
	game.queue_free()
	await process_frame
	await process_frame
	quit(int(failed>0))
