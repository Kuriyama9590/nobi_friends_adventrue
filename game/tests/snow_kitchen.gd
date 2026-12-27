extends SceneTree
## 只在隔离的无头环境运行。生活对象在内存建档，走真实账本和家庭存档协议。
const Sim = preload("res://snow_street/life_state.gd")
const Book = preload("res://snow_street/kitchen_book.gd")
const R = Book.Recipes
const Catalog = Sim.Pantry.Catalog
var checks := 0
var failed := 0

func check(ok:bool, title:String) -> void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",title)

func _initialize() -> void:
	_menu()
	_free()
	_meal()
	_dark()
	_cake()
	_restore()
	_garden()
	_market()
	_picnic()
	_personal()
	_rescue()
	print("snow_kitchen ",checks," checks, ",failed," failures")
	quit(int(failed>0))

func _home() -> Sim:
	var sim := Sim.new([])
	for i in 5:
		sim.people[i].zone=1
		sim.people[i].p=Vector2(14.55,2.05)+Vector2(i*.31,0)
	return sim

func _buy(sim:Sim,item:String) -> bool:
	if Catalog.KITCHEN_ORDER.has(item):return sim.days.kitchen.order(sim,item)
	for shop in Catalog.SHOPS:
		if Catalog.sells(shop,item):return sim.bag.buy(sim.selected,item,shop)
	return false

func _stock(sim:Sim,needs:Dictionary) -> void:
	for item in needs:
		for n in needs[item]:
			check(_buy(sim,item),"购买 "+item)

func _menu() -> void:
	check(R.MENU.size()==48,"八类四十八道")
	check(Catalog.SHOPS.size()==23 and Catalog.SERVED.size()==9,"保留街坊和堂食")
	for item in R.MATERIALS:
		var source := false
		for shop in Catalog.SHOPS:
			if Catalog.price(shop,item)>0:source=true
		check(source!=Catalog.KITCHEN_ORDER.has(item),"新旧来源不重复 "+item)
		check(Catalog.knows_item(item),"可存取 "+item)
	for dish in R.MENU:
		var sim := _home()
		var k := sim.days.kitchen
		var plan := R.recipe(dish)
		var needs := R.needs(plan)
		var result := R.resolve(plan)
		check(result.get("dish","")==dish,"命名配方 "+dish)
		_stock(sim,needs)
		var prior := {}
		for item in needs:prior[item]=sim.bag.kitchen_stock(0,item)
		check(k.cook(sim,plan)==0,"制作 "+dish)
		for item in needs:check(sim.bag.kitchen_stock(0,item)==prior[item]-needs[item],"准确扣料 "+dish+item)
		if result.portions>1:check(k.cut(0),"切开 "+dish)
		check(k.serve(sim,0) and sim.bag.quantity(7,dish)==1,"上桌 "+dish)
		var bag := Sim.Pantry.new()
		check(bag.restore(str_to_var(var_to_str(sim.bag.dump()))) and bag.eat(7,dish),"可保存可吃 "+dish)
		check(k.left(0)==result.portions-1 and sim.bag.eat(7,dish),"只分一份 "+dish)
		check(Book.new().restore(k.save()),"厨房存档 "+dish)
	for dish in Sim.Pantry.RECIPES:
		check(R.needs(R.recipe(dish))==Sim.Pantry.RECIPES[dish],"旧配方 "+dish)
	var empty := _home()
	empty.bag.money=0
	var before := empty.bag.dump()
	check(not empty.days.kitchen.order(empty,"浓可可") and empty.bag.dump()==before,"订货余额不足")
	check(not empty.bag.kitchen_order(0,"鸡蛋") and not empty.bag.kitchen_order(0,"花束"),"原店商品不走订货")

func _free() -> void:
	for method in R.METHODS:
		check(R.resolve(R.plan(method,{"花束":1})).is_empty(),"礼物不能下锅 "+method)
		check(R.resolve(R.plan(method,{"木质小火车":1})).is_empty(),"玩具不能下锅 "+method)
	for pair in [["煎炒","厚松饼"],["烘烤",R.BASE_NAME],["压模","手工小饼干"]]:
		check(R.resolve(R.plan(pair[0],R.BASE)).dish==pair[1],"换工具 "+pair[0])
	check(R.resolve(R.plan("压模",R.GINGER)).dish=="姜饼","旧压模")
	for topping in ["蘑菇","香菇","玉米"]:
		var custom := R.plan("煮汤",R.SOUP)
		custom.items[topping]=1
		var result := R.resolve(custom)
		check(result.dish=="胡萝卜浓汤" and result.flavor!=R.resolve(R.recipe("胡萝卜浓汤")).flavor,"改味 "+topping)
	var shake := R.recipe("草莓牛奶")
	shake.finish="半留果粒"
	check(R.resolve(shake).dish=="草莓牛奶" and "果粒" in R.resolve(shake).flavor,"果粒")
	check(R.resolve(R.plan("煮汤",{"牛奶":1,"鲜鱼":1,"胡萝卜":2})).dish=="奶香鱼汤","鱼奶蔬菜意外成功")
	check(R.resolve(R.plan("拌装",{"苹果":1,"草莓":1})).dish=="缤纷沙拉","无命名配方")
	check(R.resolve(R.plan("搅打",{"苹果":1,"草莓":1})).dish=="鲜榨果蔬汁","同料改做法")
	check(R.resolve(R.plan("煎炒",{"草莓":1})).dish!="煎蛋","没有鸡蛋不做煎蛋")
	check(R.resolve(R.plan("煎炒",{"嫩豆腐":1})).dish=="香煎豆腐","豆腐独立判定")
	check(R.resolve(R.plan("拌装",{"麦穗吐司":1})).dish!="口袋三明治","三明治需要馅")
	for method in R.METHODS:
		for item in R.MATERIALS:
			var result := R.resolve(R.plan(method,{item:1}))
			check(result.dish==R.DARK or (Catalog.is_food(result.dish) and Catalog.knows_item(result.dish)),"单料去向 "+method+item)
	for items in [{},{"草莓":0},{"草莓":-1},{"草莓":1.0},{"草莓":"1"},{"草莓":true},{"草莓":7}]:
		check(R.resolve(R.plan("拌装",items)).is_empty(),"异常份数 "+str(items))
	var invalid := R.recipe("草莓牛奶")
	invalid.filling="浓可可"
	check(not R.valid(invalid),"饮品不能藏蛋糕夹心")

func _meal() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var bag := sim.bag
	var initial := bag.dump()
	check(k.cook(sim,R.recipe("姜饼"))==-1 and bag.dump()==initial and k.entries.is_empty(),"缺原料原子回退")
	check(not bag.take_ingredients(0,{"胡萝卜":1,"牛奶":-1}) and bag.dump()==initial,"不能用负数补库存")
	check(bag.transfer(6,0,"胡萝卜") and bag.transfer(6,5,"牛奶"),"分三处备料")
	var plan := R.plan("煮汤",{"牛奶":1,"胡萝卜":2})
	sim.people[1].zone=0
	check(k.cook(sim,plan,1)==-1 and bag.kitchen_stock(0,"胡萝卜")==2,"同伴不在")
	sim.people[1].zone=1
	check(k.cook(sim,plan,1)==0 and k.entries[0].helper==1 and k.entries[0].chef==0,"搭档合做")
	plan.items.clear()
	check(k.entries[0].plan.items==R.SOUP and bag.kitchen_stock(0,"胡萝卜")==0 and bag.kitchen_stock(0,"牛奶")==0,"三处扣料且计划独立")
	sim.selected=1
	check(k.cook(sim,R.recipe("胡萝卜浓汤"))==-1 and k.entries.size()==1 and not bag.cook(1,"胡萝卜浓汤"),"最后一份不重扣")
	check(not k.share(sim,0,[0,0]) and k.left(0)==1,"重复人选")
	check(k.taste(sim,0,0)!="" and k.taste(sim,0,0)=="" and k.left(0)==1,"试吃一次")
	check(k.practice(0)==1 and k.practice(1)==1 and k.practice(2)==0,"主厨搭档各练一次")
	check(k.prefer(0,0) and not k.prefer(0,3),"只有尝过才可标记偏爱")
	check(k.share(sim,0,[0,1,2,3,4]) and k.entries[0].tasted.size()==5 and sim.dirty_dishes==5,"五人合餐")
	check(k.left(0)==0 and not k.serve(sim,0) and not k.share(sim,0,[0]),"已吃的不能再次上桌")
	check(sim.days.diary.pages.values()[0].lines.size()==2,"成功制作和合餐进日记")
	check(k.restore(str_to_var(var_to_str(k.save()))) and k.favorites=={0:0},"偏爱记入存档")
	_stock(sim,R.SOUP)
	check(k.cook(sim,k.entries[0].plan)==1 and "认出来" in k.taste(sim,1,0),"再做同一版本")
	var party := _home()
	var party_k := party.days.kitchen
	check(party_k.cook(party,R.recipe("胡萝卜浓汤"))==0 and party_k.serve(party,0),"手做汤交旧餐桌")
	party.days.reunion(party)
	check(party.days.shared=="胡萝卜浓汤" and party.bag.quantity(7,"胡萝卜浓汤")==0 and party_k.left(0)==0,"团聚接上原来的汤")
	var remote := _home()
	remote.people[0].zone=0
	check(remote.days.kitchen.cook(remote,R.recipe("胡萝卜浓汤"))==-1 and not remote.days.kitchen.order(remote,"奶油"),"远程不下厨")
	var public_sim := _home()
	check(public_sim.bag.buy(0,"胡萝卜") and public_sim.bag.buy(0,"胡萝卜") and public_sim.bag.transfer(0,5,"胡萝卜"),"准备优先级")
	check(public_sim.days.kitchen.cook(public_sim,R.recipe("胡萝卜浓汤"))==0 and public_sim.bag.quantity(6,"胡萝卜")==2,"先本人再公共包")
	check(public_sim.days.kitchen.cook(public_sim,R.recipe("苹果汁"))==-1 and public_sim.bag.buy(2,"苹果") and public_sim.days.kitchen.cook(public_sim,R.recipe("苹果汁"))==-1,"不拿旁人背包")

func _dark() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var odd := R.plan("搅打",{"鲜鱼":1,"草莓":1,"浓可可":1})
	_stock(sim,odd.items)
	check(R.resolve(odd).dish==R.DARK and k.cook(sim,odd)==0,"黑暗料理")
	check(k.rename(0,"胡萝卜浓汤") and k.photograph(0) and not k.photograph(0),"纪念名和画片")
	check(not k.serve(sim,0) and sim.bag.items(7).is_empty() and not k.pack(sim,0,1,"留饭",0),"不能冒充委托菜也不能装盒")
	check(not k.share(sim,0,[0,1]) and "摇摇头" in k.taste(sim,0,1) and k.entries[0].tasted.is_empty(),"拒绝试吃")
	check(k.taste(sim,0,2)!="" and k.entries[0].tasted==[2],"自愿尝试")
	check(k.discard(sim,0) and k.entries[0].prints==[false] and k.cook(sim,k.entries[0].plan)==-1,"收起再做需另备料")
	_stock(sim,odd.items)
	check(k.cook(sim,k.entries[0].plan)==1 and k.entries[1].plan==odd,"可复现")

func _cake() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	var base := R.recipe(R.BASE_NAME)
	base.mold="方形"
	_stock(sim,R.BASE)
	check(k.cook(sim,base)==0 and not k.serve(sim,0) and not k.pack(sim,0,0,"竹编盒",0),"完整胚不能直接出片")
	check(k.photograph(0),"收藏蛋糕胚")
	var strawberry := R.recipe("草莓奶油蛋糕")
	strawberry.mold="方形"
	strawberry.decor=["草莓","奶油","核桃仁","浓可可","奶油","草莓"]
	var extra := R.needs(strawberry,true)
	check(extra=={"奶油":1,"草莓":2,"核桃仁":1,"浓可可":1},"同类装饰共享一份")
	var old := k.save()
	check(not k.decorate(sim,0,strawberry) and k.save()==old,"装饰缺料保留蛋糕胚")
	_stock(sim,extra)
	check(k.decorate(sim,0,strawberry) and not k.decorate(sim,0,strawberry),"完整胚只装饰一次")
	var cocoa := strawberry.duplicate(true)
	cocoa.filling="浓可可"
	_stock(sim,R.needs(cocoa))
	check(k.cook(sim,cocoa)==1 and k.entries[0].plan.decor==k.entries[1].plan.decor,"相同外观")
	check(k.photograph(0) and k.photograph(1),"整只收藏")
	var days := sim.days.save()
	check(sim.days.restore(str_to_var(var_to_str(days))),"家庭存档往返")
	k=sim.days.kitchen
	check(k.entries[0].plan.filling=="草莓" and k.entries[1].plan.filling=="浓可可","读档后不同夹心")
	check(k.cut(0) and k.cut(1) and not k.cut(0) and k.photograph(0) and k.entries[0].prints==["base",false,true],"胚、整只与切面")
	check(k.share(sim,0,[1,3]) and k.left(0)==3 and k.left(1)==5,"分切独立")
	check(k.serve(sim,0) and k.left(0)==2 and sim.bag.quantity(7,"草莓奶油蛋糕")==1,"上桌一份")
	sim.people[2].zone=0
	check(not k.pack(sim,0,2,"兔耳盒",0) and k.pack(sim,0,2,"留饭",0),"远处只能留饭")
	check(k.pack(sim,0,0,"兔耳盒",1) and k.left(0)==0 and not k.serve(sim,0),"份数守恒")
	check(not k.pack(sim,1,0,"竹编盒",0) and not k.pack(sim,1,0,"兔耳盒",1),"防混盒占格")
	check(k.pack(sim,1,0,"兔耳盒",0) and k.reclaim(sim,2) and k.left(1)==5,"跨菜分格和取回")
	check(not k.eat_pack(sim,0) and not k.share(sim,0,[1]),"不误吃留饭")
	var snapshot := k.save()
	check(k.restore(str_to_var(var_to_str(snapshot))) and k.left(0)==0 and k.packs.size()==2,"带饭重启")
	sim.people[0].zone=0
	check(k.eat_pack(sim,1) and not k.eat_pack(sim,1) and k.left(0)==0,"户外便当")
	sim.selected=2
	check(not k.eat_pack(sim,0),"离家不能吃留饭")
	sim.people[2].zone=1
	check(k.eat_pack(sim,0) and k.packs.is_empty() and k.left(0)==0,"回家吃到留饭")
	check(k.entries[0].used==5 and k.entries[0].tasted==[1,3,0,2],"最终分食记录")
	check(k.share(sim,1,[0])==false and k.left(1)==5,"不同楼层不分食")

func _restore() -> void:
	var sim := _home()
	var k := sim.days.kitchen
	check(k.cook(sim,R.recipe("胡萝卜浓汤"))==0 and k.pack(sim,0,0,"竹编盒",1),"读档基准")
	var snap := k.save()
	var cases := []
	for pair in [["chef",5],["helper",0],["cut",true],["used",1],["used",-1],["title",1],["prints",[true]],["tasted",[0,0]],["plan",{}]]:
		var d := snap.duplicate(true)
		d.entries[0][pair[0]]=pair[1]
		cases.append(d)
	for pair in [["id",1],["slot",3],["sender",""],["who",-1],["box","其他"]]:
		var d := snap.duplicate(true)
		d.packs[0][pair[0]]=pair[1]
		cases.append(d)
	for pair in [["decor",[1]],["items",{"鸡蛋":false}],["method",42],["finish",null],["mold",false],["filling","苹果"]]:
		var d := snap.duplicate(true)
		d.entries[0].plan[pair[0]]=pair[1]
		cases.append(d)
	var doubled := snap.duplicate(true)
	doubled.packs.append(doubled.packs[0].duplicate())
	cases.append(doubled)
	var favorite := snap.duplicate(true)
	favorite.favorites={0:0}
	cases.append(favorite)
	cases.append({"version":1})
	for d in cases:check(not k.restore(d) and k.save()==snap,"坏档拒绝且原状态保留 "+str(d))
	check(k.restore(snap),"读档")
	snap.entries[0].plan.items.clear()
	check(k.entries[0].plan.items==R.SOUP,"深拷贝")
	var family := sim.days.save()
	family.erase("kitchen")
	check(sim.days.restore(family) and sim.days.kitchen.entries.is_empty(),"旧家庭档")
	check(k.restore({}) and k.entries.is_empty() and k.packs.is_empty(),"空白恢复")

func _garden() -> void:
	var sim:=_home()
	var garden:=sim.days.garden
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	check(sim.bag.cook(0,"胡萝卜浓汤") and sim.bag.eat(7,"胡萝卜浓汤") and sim.bag.items(6).is_empty(),"清点原冰箱")
	var prior:=sim.bag.dump()
	for crop in ["花束","鸡蛋","木质小火车"]:
		check(not sim.bag.store_harvest(crop,1) and prior==sim.bag.dump(),"禁止非法收成 "+crop)
	for amount in [-1,0]:
		check(not sim.bag.store_harvest("草莓",amount) and prior==sim.bag.dump(),"非正数无效")
	sim.actor().zone=3
	sim.actor().p=garden.LANDING
	for i in 2:check(garden.plant(sim,i,garden.CROPS[i]) and garden.water(sim,i),"播种灌溉")
	sim.date+=1
	for i in 2:check(garden.water(sim,i),"次日灌溉")
	sim.date+=1
	for i in 2:check(garden.harvest(sim,i) and not garden.harvest(sim,i),"同一次收获只入库一次")
	check(sim.bag.items(6)=={"胡萝卜":2,"草莓":3} and prior.money==sim.bag.money,"收成进冰箱无扣款")
	check(sim.bag.store_harvest("鲜鱼",1) and sim.bag.quantity(6,"鲜鱼")==1,"兼容鲜鱼")
	check(sim.bag.restore(str_to_var(var_to_str(sim.bag.dump()))),"收成存读")
	sim.actor().zone=1
	sim.actor().p=Vector2(14.55,2.05)
	_stock(sim,{"牛奶":3,"白菜":1})
	var k:=sim.days.kitchen
	for dish in ["胡萝卜浓汤","草莓牛奶","奶香鱼汤"]:
		var id:=k.cook(sim,R.recipe(dish))
		check(id>=0 and k.share(sim,id,[0,1]),"收成入菜 "+dish)
	check(sim.bag.items(6)=={"草莓":2},"实际收成逐笔扣料")

func _market() -> void:
	var sim:=_home()
	var k:=sim.days.kitchen
	var cake:=R.recipe("草莓奶油蛋糕")
	check(k.cook(sim,R.recipe("胡萝卜浓汤"))==0,"汤单独放一份")
	_stock(sim,{"胡萝卜":2,"牛奶":1})
	check(sim.bag.cook(0,"胡萝卜浓汤"),"旧餐桌另有一锅")
	for i in 2:
		_stock(sim,R.needs(cake))
		check(k.cook(sim,cake)==i+1,"待售整只")
	_stock(sim,{"鲜鱼":1,"草莓":1})
	check(k.cook(sim,R.plan("搅打",{"鲜鱼":1,"草莓":1}))==3,"黑暗料理")
	check(k.rename(1,"小小花园") and k.cut(2) and k.pack(sim,2,1,"留饭",0) and k.pack(sim,2,0,"竹编盒",0),"名字、分片和预留")
	var items:=k.market_items()
	check(items.size()==3 and items[0]=={"id":0,"label":"胡萝卜浓汤","remaining":1,"whole":false},"普通菜逐份，黑暗料理不展示")
	check(items[1].whole and items[1].remaining==1 and "小小花园" in items[1].label,"整只一个售卖单位")
	check(not items[2].whole and items[2].remaining==3,"片数排除装盒和预留")
	var prior:=k.save()
	var bag:=sim.bag.dump()
	items[1].remaining=100
	for pair in [[-1,1],[4,1],[1,0],[1,-1],[1,2],[2,4],[3,1],[2,9223372036854775807]]:
		check(not k.sell(pair[0],pair[1]) and prior==k.save(),"无效交易原子失败 "+str(pair))
	check(k.sell(1,1) and not k.sell(1,1) and k.left(1)==0 and not k.cut(1),"整只售出不能再切")
	check(k.sell(2,2) and k.left(2)==1 and not k.sell(2,2) and k.sell(2,1),"过期库存重检")
	check(k.market_items().size()==1 and k.left(0)==1 and k.left(3)==1 and sim.bag.dump()==bag,"只扣目标，旧汤与金额不变")
	check(k.restore(str_to_var(var_to_str(k.save()))) and k.left(1)==0 and k.left(2)==0,"整只售罄存档")
	check(k.eat_pack(sim,1) and k.reclaim(sim,0) and k.left(2)==1 and k.sell(2,1),"已装的能吃，取回后才能卖")
	check(k.sell(0,1) and sim.bag.quantity(7,"胡萝卜浓汤")==1 and k.market_items().is_empty(),"旧餐桌始终独立")
	var broken:=k.save()
	broken.entries[1].used=2
	check(not k.restore(broken),"整只不可伪造半卖")

func _picnic() -> void:
	var sim:=_home()
	var k:=sim.days.kitchen
	var cake:=R.recipe("草莓奶油蛋糕")
	_stock(sim,R.needs(cake))
	check(k.cook(sim,cake)==0 and k.cut(0),"野餐备好五块蛋糕")
	check(k.pack(sim,0,0,"留饭",0) and k.pack(sim,0,2,"兔耳盒",0),"留饭与别人的便当")
	sim.select(1)
	check(k.pack(sim,0,0,"竹编盒",0) and k.pack(sim,0,0,"竹编盒",1),"按归属分享，制作者可不同")
	sim.select(0)
	sim.detach(1)
	for i in [0,1]:
		sim.people[i].zone=0
		sim.people[i].p=Vector2(58.+i,-4.)
	sim.people[3].zone=0
	sim.people[3].p=Vector2(70.,-4.)
	sim.people[4].zone=0
	sim.people[4].p=sim.actor().p
	sim.people[4].busy="睡觉"
	var kitchen:=k.save()
	var diary:=sim.days.diary.save()
	var bag:=sim.bag.dump()
	var done:=sim.done.duplicate()
	for pair in [[-1,1],[4,1],[0,1],[1,1],[2,-1],[2,5],[2,2],[2,3],[2,4]]:
		check(not k.share_pack(sim,pair[0],pair[1]) and k.save()==kitchen and sim.days.diary.save()==diary and sim.done==done and sim.bag.dump()==bag,"越界、错领、留饭、远处或睡着原子拒绝 "+str(pair))
	var lines:Array=sim.days.diary.pages.values()[0].lines
	var count:=lines.size()
	check(k.share_pack(sim,3,1) and k.entries[0].tasted==[1] and k.favorites=={1:0},"分队同行，口味记给实际吃的人")
	check(lines.size()==count+1 and lines.back().kind=="厨房" and lines.back().who==[0,1] and "草莓奶油蛋糕" in lines.back().detail,"分享写一条厨房日志")
	check(k.left(0)==1 and k.entries[0].used==1 and k.packs.size()==3 and sim.bag.dump()==bag and sim.dirty_dishes==0,"只用一格便当且不重复扣料理台")
	check(not k.share_pack(sim,3,1) and lines.size()==count+1,"失效下标不会重复吃")
	check(k.share_pack(sim,2,1) and k.favorites=={1:0} and k.entries[0].tasted==[1] and lines.size()==count+2,"再吃一格不取消偏爱")
	check(k.restore(str_to_var(var_to_str(k.save()))) and k.entries[0].used==2 and k.packs.size()==2 and k.favorites=={1:0},"打包与试吃存读一致")
	check(k.reclaim(sim,0)==false and k.left(0)==1,"野餐不影响家中留饭")
	check(k.pack(sim,0,0,"兔耳盒",0)==false,"野外不能从料理台远程取餐")

func _personal() -> void:
	var sim:=_home()
	var k:=sim.days.kitchen
	var plan:=R.recipe("可可夹心蛋糕")
	plan.bake={"mix":"蛋白打发","heat":"中温烤透","job":"打发","rescued":false}
	plan.art={"turn":7,"marks":[{"kind":"小牌","x":-91,"y":270,"text":"生日快乐"},{"kind":"草莓","x":93,"y":52,"text":""}]}
	for i in 7:plan.art.marks.append({"kind":"可可花","x":i*80,"y":-288,"text":""})
	check(R.needs(plan)["浓可可"]==3 and R.needs(plan)["草莓"]==1,"夹心、果粒、每六花合并一份")
	_stock(sim,R.needs(plan))
	check(k.cook(sim,plan,1)==0 and k.rename(0,"兔耳花房") and k.photograph(0) and k.cut(0) and k.photograph(0),"保存两幅个性画片")
	var old:=k.save()
	check(k.restore(str_to_var(var_to_str(old))) and k.save()==old,"题字、落点和角度读回")
	check(k.cook(sim,k.entries[0].plan)==-1 and k.save()==old,"复做不能免费")
	_stock(sim,R.needs(plan))
	check(k.cook(sim,k.entries[0].plan)==1 and k.entries[1].plan==plan and k.entries[1].prints.is_empty(),"按原样复做且未切")
	for pair in [["text","超过六个字的小牌"],["kind","花束"],["x",1000],["y",-1000],["x",1.2]]:
		var bad:=k.save()
		bad.entries[0].plan.art.marks[0][pair[0]]=pair[1]
		check(not k.restore(bad),"损坏装饰拒绝 "+str(pair))
	var corrupt:=k.save()
	corrupt.entries[0].plan.art.turn=24
	check(not k.restore(corrupt),"非法转角拒绝")
	var legacy:=R.recipe("草莓奶油蛋糕")
	check(legacy.size()==6 and R.valid(legacy) and not legacy.has("art"),"六点装饰旧计划")

func _rescue() -> void:
	var sim:=_home()
	var k:=sim.days.kitchen
	var plan:=R.recipe("草莓奶油蛋糕")
	plan.bake={"mix":"快速搅打","heat":"高温快烤","job":"看烤箱","rescued":false}
	_stock(sim,R.needs(R.recipe("草莓奶油蛋糕")))
	check(k.cook(sim,plan,2)==0 and R.resolve(k.entries[0].plan).dish==R.SUNKEN,"实际烤塌，保留分工")
	check(sim.bag.kitchen_stock(0,"草莓")==1 and sim.bag.kitchen_stock(0,"奶油")==1,"不浪费未使用的夹心和装饰")
	check(not k.cut(0) and not k.share(sim,0,[1]) and not k.sell(0,1) and not k.serve(sim,0) and not k.pack(sim,0,0,"留饭",1),"未补救不可分食出售")
	check(not k.rescue(sim,0) and k.restore(k.save()),"缺苹果失败后存读")
	check(sim.bag.buy(0,"苹果") and k.rescue(sim,0) and not k.rescue(sim,0),"只救一次")
	check(k.left(0)==1 and R.resolve(k.entries[0].plan).dish==R.CUP and not k.cut(0),"杯装甜点一杯")
	check(k.restore(k.save()) and k.serve(sim,0) and sim.bag.eat(7,R.CUP),"补救完成后能吃")
