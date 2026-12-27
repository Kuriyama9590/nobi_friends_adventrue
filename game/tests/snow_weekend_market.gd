extends SceneTree
## 游戏日期、南侧触发带、实物交易、跨周、保存中断。只在内存测试。
const Market=preload("res://snow_street/weekend_market.gd")
const Sim=preload("res://snow_street/life_state.gd")
const Craft=preload("res://snow_street/family_craft.gd")
const North=preload("res://snow_street/north_focus.gd")
const Stage=preload("res://snow_street/stage.gd")
const Recipes=Market.Recipes
var checks:=0
var failed:=0

# 独立挂接可选的手工册，可同时检验未加载手工模块的情形。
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

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_clock()
	_visit()
	_orders()
	_cake()
	_craft()
	_guards()
	check(checks>=162,"规则全部执行")
	print("snow_weekend_market ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _clock()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	for pair in [[25,false],[26,true],[27,true],[28,false]]:
		s.date=pair[0]
		check(Market.daytime(s)==pair[1],"真实星期 "+str(pair))
	s.date=26
	for minute in [539.99,540.,1019.99,1020.,1439.]:
		s.minutes=minute
		check((Market.spot(s)==0)==(minute>=540. and minute<1020.),"开闭市端点 "+str(minute))
	s.minutes=600.
	s.days.tale.key="pot"
	check(Market.spot(s)==-1 and not m.open_stall(s,0),"剧情优先")
	s.days.tale.key=""
	var rotation:=[]
	for pair in [[2026,12,26],[2026,12,27],[2027,1,2],[2027,1,3]]:
		s.year=pair[0]
		s.month=pair[1]
		s.date=pair[2]
		var i:=Market.suggested(s)
		check(i not in rotation,"跨年四摊轮用")
		rotation.append(i)
	for i in Stage.CART_X.size():
		var z:float=-49.4 if i in [4,5,6] else -45.
		s.actor().p=Vector2(Stage.CART_X[i],z)
		check(North.stall(s.actor().p,Stage.CART_X)==North.STALLS[i],"原近景 "+str(i))
		check(Market.spot(s)==(i if i<4 else -1),"仅西端四车 "+str(i))
		if i<4:
			check(not Market.shortcut(s),"路过保留 F 近景")
			check(m.open_stall(s,i) and m.close(s),"逐摊开收 "+str(i))
			for offset in [Vector2(1.27,0),Vector2(0,-1.18),Vector2(0,1.18)]:
				s.actor().p=Market.landing(i)+offset
				check(Market.spot(s)==-1,"摊前边界 "+str(i)+str(offset))
	s.move_to(0)
	s.actor().zone=1
	check(not m.open_stall(s,0),"室内同坐标无效")

func _visit()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	var bag:=s.bag
	var kitchen:=s.source.days.kitchen
	check(s.cook(Recipes.recipe("胡萝卜浓汤"))==0,"第一锅")
	check(bag.buy(0,"鸡蛋") and s.cook(Recipes.recipe("煎蛋"))==1,"第二道菜")
	var money:=bag.money
	check(m.open_stall(s,0,2,1,1,1) and m.assisting(s),"分工和招牌")
	check(Market.shortcut(s),"自己开过摊可直接回来")
	check(not m.greet(s) and not m.checkout(s,0),"空摊不能收款")
	check(m.list_good(s,"k:0:0",9) and m.list_good(s,"k:1:0",5),"两种货品")
	check(m.greet(s) and m.pack(s,"k:0:0"),"招呼打包")
	check(bag.money==money and kitchen.left(0)==1 and kitchen.left(1)==1,"未交款未扣货")
	var saved:=m.save()
	check(not m.checkout(s,0) and m.save()==saved and bag.money==money and kitchen.left(0)==1,"错误找零不扣货")
	check(not m.list_good(s,"k:0:0",1) and not m.unlist(s,"k:0:0"),"打包锁定报价")
	s.move_to(1)
	check(not m.checkout(s,1) and bag.money==money and kitchen.left(0)==1,"离摊不交易")
	s.move_to(0)
	s.selected=1
	check(not m.checkout(s,1) and bag.money==money,"换人不能代收")
	s.selected=0
	var resumed:=Market.new()
	check(resumed.restore(str_to_var(var_to_str(saved))) and resumed.save()==saved,"打包中保存与继续")
	check(resumed.checkout(s,1) and bag.money==money+9 and kitchen.left(0)==0,"正确找零一次入账")
	check(not resumed.checkout(s,1) and resumed.sold==1 and resumed.revenue==9,"不可重放")
	check(not m.checkout(s,1) and bag.money==money+9,"旧报价不能重复出售")
	check(resumed.greet(s) and resumed.pack(s,"k:1:0") and resumed.close(s),"提前收摊")
	check(kitchen.left(1)==1 and resumed.ticket=="" and resumed.shelf.is_empty(),"余货原处")
	check(resumed.open_stall(s,0) and resumed.turn==1 and resumed.sold==1,"重开不刷客")
	var lines:Array=s.days.diary.pages[Market.date(s)].lines
	check(lines.any(func(l):return l.kind=="集市" and "收到" in l.detail and l.who==[0,1]),"日记含双方和收款")
	check(resumed.list_good(s,"k:1:0",1) and resumed.greet(s) and resumed.pack(s,"k:1:0"),"再备一单")
	s.minutes=1020.
	resumed.update(s,.01)
	check(resumed.cart==-1 and kitchen.left(1)==1 and bag.money==money+9,"闭市不成交")
	check(North.stall(s.actor().p,Stage.CART_X)==North.STALLS[0],"夜市还在")
	s.minutes=620.
	s.date=27
	check(resumed.open_stall(s,0) and resumed.turn==0 and resumed.sold==0 and resumed.regulars.size()==1,"周日新客流，保留熟客")
	check(resumed.list_good(s,"k:1:0",3) and resumed.greet(s) and resumed.pack(s,"k:1:0"),"跨日待交货")
	s.date=28
	check(not resumed.checkout(s,7) and resumed.cart==-1 and kitchen.left(1)==1,"跨日自动关摊")
	s.year=2027
	s.month=1
	s.date=9
	check(resumed.open_stall(s,0) and resumed.regulars.values()==["胡萝卜浓汤"],"跳过一周仍保留记忆")
	check(resumed.close(s) and resumed.open_stall(s,0,0,0,1,0),"换搭档打包")
	var egg:=Market.find_row(resumed.goods(s),"k:1:0")
	check(resumed.budget(egg,s)==resumed.budget(egg)+1,"漂亮包装提高出价")
	s.people[1].zone=1
	check(resumed.budget(egg,s)==resumed.budget(egg),"离开后取消包装加价")

func _orders()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	var bag:=s.bag
	check(bag.store_harvest("草莓",8) and m.open_stall(s,0),"收成可售")
	check(not m.list_good(s,"g:1:0",0) and not m.list_good(s,"g:1:0",6),"拒绝负价和倒卖")
	check(m.list_good(s,"g:1:0",1),"挂一份草莓")
	var money:=bag.money
	for i in Market.CAP:
		check(m.greet(s) and not m.greet(s),"每人只招呼一次")
		check(m.pack(s,"g:1:0") and m.checkout(s,9),"第 %d 位客人"%i)
		check(m.turn==i+1 and bag.quantity(6,"草莓")==7-i and bag.money==money+i+1,"逐笔守恒")
		check(m.restore(m.save()) and m.turn==i+1,"重载不补充客流")
	check(not m.greet(s) and m.close(s) and not m.open_stall(s,0),"六组后不能刷")
	s.date=27
	check(m.open_stall(s,0) and m.customer().favorite=="草莓","熟客会找上次的菜")
	check(m.list_good(s,"g:1:0",5) and m.greet(s) and m.pack(s,"g:1:0") and m.unpack(s) and m.pass_guest(s),"退包和送客")
	check(bag.money==money+6 and bag.quantity(6,"草莓")==2,"放弃订单不扣货")
	var empty:=Session.new()
	check(empty.source.bag.cook(0,"胡萝卜浓汤") and not empty.days.market.open_stall(empty,0),"餐桌的食物不属于可售货")
	check(empty.source.bag.quantity(7,"胡萝卜浓汤")==1,"保护原餐桌")

func _cake()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	var bag:=s.bag
	var k:=s.source.days.kitchen
	for item in ["面粉","鸡蛋","草莓","鲜鱼","草莓"]:check(bag.buy(0,item),"备料")
	check(bag.kitchen_order(0,"奶油") and s.cook(Recipes.recipe("草莓奶油蛋糕"))==0,"甜点")
	check(s.cook(Recipes.plan("搅打",{"鲜鱼":1,"草莓":1}))==1,"黑暗料理")
	check(m.open_stall(s,0) and not m.list_good(s,"k:1:0",1),"不能冒充菜名")
	check(m.list_good(s,"k:0:1",10) and m.greet(s) and m.pack(s,"k:0:1"),"整只上架")
	var money:=bag.money
	check(k.cut(0) and not m.checkout(s,0) and bag.money==money and k.left(0)==5,"切开后拒绝整只旧价")
	check(m.unpack(s) and m.unlist(s,"k:0:1") and m.list_good(s,"k:0:0",3),"改成切片")
	check(m.pack(s,"k:0:0") and m.checkout(s,7) and k.left(0)==4,"成交一块")
	check(m.greet(s) and m.pack(s,"k:0:0"),"另一位等待")
	s.actor().zone=1
	s.actor().p=Vector2(14.55,2.05)
	check(k.pack(s.source,0,1,"留饭",0) and k.pack(s.source,0,0,"兔耳盒",0),"保留两块")
	check(k.share(s.source,0,[0]) and k.serve(s.source,0) and k.left(0)==0,"分食与上桌")
	s.move_to(0)
	check(not m.checkout(s,7) and bag.money==money+3 and k.packs.size()==2,"留饭不能再次出售")
	check(k.eat_pack(s.source,1) and k.left(0)==0 and k.packs.size()==1,"便当未受影响")
	var whole:=Session.new()
	for item in ["面粉","鸡蛋","草莓"]:check(whole.bag.buy(0,item),"整只备料")
	check(whole.bag.kitchen_order(0,"奶油") and whole.cook(Recipes.recipe("草莓奶油蛋糕"))==0,"整只备好")
	var stall:Market=whole.days.market
	check(stall.open_stall(whole,0) and stall.list_good(whole,"k:0:1",10) and stall.greet(whole) and stall.pack(whole,"k:0:1") and stall.checkout(whole,0),"整只交货")
	check(not whole.days.kitchen.cut(0) and whole.days.kitchen.left(0)==0,"整只售出不能切片")

func _craft()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	var craft:=Craft.new()
	check(Market._craft(s)==null,"未接手工动态跳过")
	s.days.craft=craft
	check(craft.stamp(0,Vector2i(120,100),1) and craft.finish(s.source)==0,"真实手工作品")
	check(m.open_stall(s,0) and not m.list_good(s,"c:0:0",8),"未寄售不展示")
	check(craft.consign(s.source,0) and m.list_good(s,"c:0:0",8) and m.greet(s) and m.pack(s,"c:0:0"),"寄售后打包")
	var before:=s.bag.money
	check(craft.take_back(s.source,0) and not m.checkout(s,2) and s.bag.money==before,"取回手作不收钱")
	check(craft.consign(s.source,0) and m.checkout(s,2) and s.bag.money==before+8,"重新寄售后交货一次")
	check(craft.market_items().is_empty() and not craft.sell(0,1) and craft.restore(craft.save()),"手作售罄可存")

func _guards()->void:
	var s:=Session.new()
	var m:Market=s.days.market
	check(m.open_stall(s,0) and m.list_good(s,"g:0:0",1) and m.greet(s) and m.pack(s,"g:0:0"),"基准存档")
	var before:=m.save()
	for invalid in [20260229,20270431,21000229]:
		check(not Market._valid_day(invalid),"拒绝不存在的日期")
	for pair in [["day",20261225],["day",20261338],["cart",4],["owner",-1],["helper",0],["cloth",3],["sign_id",-1],["turn",7],["sold",1],["revenue",1],["shelf",[null]],["ticket","g:1:0"],["regulars",{"客人":1}],["greeted",false]]:
		var d:=before.duplicate(true)
		d[pair[0]]=pair[1]
		check(not m.restore(d) and m.save()==before,"坏档原子拒绝 "+str(pair))
	for pair in [["key","k:0:7"],["price",0],["price","1"],["label",null]]:
		var d:=before.duplicate(true)
		d.shelf[0][pair[0]]=pair[1]
		check(not m.restore(d) and m.save()==before,"坏价签拒绝 "+str(pair))
	check(m.restore({}) and m.save()==Market.new().save(),"老档空字段")
