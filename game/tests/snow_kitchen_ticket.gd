extends SceneTree
## 厨房订货单后台回归。真实 life 场景、真实菜单按钮与真实菜园页面，
## 只驱动公开按钮回调，不读渲染帧。覆盖 pantry/kitchen_book/kitchen_menu
## 与 patch_garden/patch_garden_menu 的订货、缺口合计、菜园补货和失败防护。
const Life=preload("res://snow_street/life.tscn")
const Garden=preload("res://snow_street/patch_garden.gd")
const Book=preload("res://snow_street/kitchen_book.gd")
const R=preload("res://snow_street/kitchen_recipes.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const MAX:int=9223372036854775807
var app
var sim
var ui
var km
var checks:=0
var failed:=0

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failed+=1

func find(exact:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b is Button and is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and b.text==exact:
			return b
	return null

func find_prefix(prefix:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b is Button and is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and b.text.begins_with(prefix):
			return b
	return null

func find_part(part:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if b is Button and is_instance_valid(b) and not b.is_queued_for_deletion() and b.visible and part in b.text:
			return b
	return null

func press(prefix:String)->bool:
	var b:Button=find_prefix(prefix)
	check(b!=null and not b.disabled,"可以点击 "+prefix+" @"+str(ui.page)+"/"+km.screen)
	if b==null or b.disabled:return false
	b.pressed.emit()
	return true

func press_exact(words:String)->bool:
	var b:Button=find(words)
	check(b!=null and not b.disabled,"可以点击 "+words+" @"+str(ui.page)+"/"+km.screen)
	if b==null or b.disabled:return false
	b.pressed.emit()
	return true

func has_label(part:String)->bool:
	for l in ui.content.find_children("*","Label",true,false):
		if l is Label and is_instance_valid(l) and part in l.text:return true
	return false

func step(n:int)->void:
	for i in n:app._process(.05)

func walk()->bool:
	for j in 3000:
		sim.update(.07,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty() and not a.moving):return true
	return false

func sunrise()->void:
	sim.minutes=1439.97
	step(5)

func kitchen_place()->void:
	for i in 5:sim.clear(i)
	var place:Array=sim.Plan.PLACES["厨房"]
	for i in 5:
		sim.people[i].zone=place[0]
		sim.people[i].p=Vector2(place[1],place[2])

func garden_place()->void:
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=3
		sim.people[i].stair=-1.
		sim.people[i].p=Garden.LANDING+Vector2(.22*i,0)

func reset_pantry(money:int,boxes:Array)->void:
	var data:Dictionary=sim.bag.dump()
	data.money=money
	var fresh:Array=[]
	for i in 8:
		fresh.append({} if i>=boxes.size() else boxes[i].duplicate(true))
	data.erase("harvest")
	data.boxes=fresh
	check(sim.bag.restore(data),"账本重置 money=%d"%money)

func fridge(item:String)->int:
	return sim.bag.quantity(sim.bag.FRIDGE_BOX,item)

func kitchen_page()->void:
	if ui.page!="家庭厨房":ui.show_page("家庭厨房")
	else:ui.rebuild()
	ui.render()
	await process_frame
	await process_frame

func garden_page()->void:
	if ui.page!=Garden.PLACE:ui.show_page(Garden.PLACE)
	else:ui.rebuild()
	ui.render()
	await process_frame
	await process_frame

func slip()->Dictionary:
	return km._book.ticket(sim,km.draft,km.baked)

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	ui=app.ui
	km=ui.kitchen_menu
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=760.
	app.tale.complete()
	kitchen_place()
	check(sim.bag.money==150 and fridge("胡萝卜")==2 and fridge("牛奶")==1,"初始零钱与冰箱材料")
	check(sim.days.kitchen.at_counter(sim),"五只在厨房料理台")

	# S1 单份订货：整单预览、取消、连点只扣一次、草稿保留。
	await kitchen_page()
	check(km.screen=="首页" and find_prefix("看看做法")!=null,"厨房首页打开")
	await press("食谱    ·")
	check(km.screen=="食谱","进入菜谱绘本")
	await press("汤与炖菜")
	check(find("蘑菇浓汤")!=null,"分类列出蘑菇浓汤")
	await press_exact("蘑菇浓汤")
	check(km.screen=="料理台" and km.pending,"点开配方进入料理台")
	await press("配料与采买")
	check(km.screen=="配料","配料页")
	var one:Dictionary=slip()
	check(not one.is_empty(),"有可订清单")
	check(one.items=={"蘑菇":1,"黄油":1} and one.count==2 and one.cost==9,"订货单只含散装原料")
	check(one.elsewhere.is_empty(),"初始牛奶已够浓汤，无店货缺口")
	await press("看订货单")
	check(km.drawer=="订货单" and has_label("送到冰箱    ·    2 份    9 枚"),"订货单整单报价")
	await press("先不订，回到配料")
	check(sim.bag.money==150 and fridge("蘑菇")==0 and km.drawer=="","取消订货不扣款")
	await press("看订货单")
	var confirm:Button=find_prefix("确认订货")
	check(confirm!=null and not confirm.disabled,"确认订货可用")
	confirm.pressed.emit()
	confirm.pressed.emit()
	await process_frame
	check(sim.bag.money==141,"连点两次只扣一次 ¥9")
	check(km.screen=="料理台" and km.message.begins_with("已送到冰箱"),"齐料后回料理台")
	check(fridge("蘑菇")==1 and fridge("黄油")==1,"整单两样入冰箱")
	check(km.pending,"回单后保留配方草稿")
	check(km.draft.items=={"蘑菇":1,"牛奶":1,"黄油":1},"草稿配比不变(浓汤含奶) "+str(km.draft.get("items",{})))
	check(has_label("已送到冰箱"),"送货提示保留")

	# S2 多份组合、单订一份、零钱不足与溢出。
	await press_exact("返回厨房首页")
	reset_pantry(20,[])
	sim.days.kitchen.restore({})
	km.pending=false
	await kitchen_page()
	km._open_plan(R.recipe("南瓜汤"))
	await press("配料与采买")
	var milk_gap:Dictionary=slip()
	check(not milk_gap.is_empty(),"南瓜可订")
	check(milk_gap.items=={"南瓜":1} and milk_gap.elsewhere=={"牛奶":1},"南瓜订货、牛奶为明确店货缺口")
	await press("回料理台")
	await press_exact("返回厨房首页")
	await press_exact("自由搭配")
	check(km.screen=="料理台" and km.draft.method=="煮汤","自由搭配开新汤锅")
	await press("配料与采买")
	for want in [["蘑菇",2],["玉米",1],["番茄",1]]:
		await press(want[0]+"  ×0 / 0")
		for j in range(want[1]):await press_exact("加一份")
		await press_exact("继续挑食材")
	var combo:Dictionary=slip()
	check(not combo.is_empty(),"组合订货单生成")
	check(combo.get("items",{})=={"蘑菇":2,"玉米":1,"番茄":1} and combo.get("cost",-1)==16,"多份组合按份合计 ¥16")
	await press("看订货单")
	await press("确认订货")
	check(sim.bag.money==4 and fridge("蘑菇")==2 and fridge("玉米")==1 and fridge("番茄")==1,"整单 ¥16 一次入冰箱")
	km._open_plan(R.recipe("咖喱饭"))
	await press("配料与采买")
	var curry:Dictionary=slip()
	check(not curry.is_empty(),"咖喱缺口清单生成")
	check(curry.get("items",{})=={"米饭":1,"咖喱块":1} and curry.get("elsewhere",{})=={"土豆":1},"咖喱饭缺口：散装可订，土豆另备")
	await press("看订货单")
	var short_btn:Button=find_prefix("确认订货")
	check(short_btn!=null and short_btn.disabled,"¥7 超过余额 ¥4 时整单按钮禁用")
	check(has_label("整单还差 3 枚。"),"余额提示写明还差的钱")
	var rice:Button=find_part("单订一份 3 枚")
	check(rice!=null and not rice.disabled,"单订一份米饭可用")
	rice.pressed.emit()
	await process_frame
	check(sim.bag.money==1 and fridge("米饭")==1,"单订一份 ¥3 扣款入库")
	var rest_btn:Button=find_part("订一份 4 枚")
	check(rest_btn!=null and rest_btn.disabled,"剩余单订超过余额禁用 "+(rest_btn.text if rest_btn!=null else "null"))
	check(not sim.bag.deliver_kitchen_order(sim.selected,{"咖喱块":1}) and sim.bag.money==1,"余额不足整单原样退回")
	check(sim.bag.error.begins_with("萝卜币不够"),"余额不足提示")
	reset_pantry(50,[{}, {}, {}, {}, {}, {}, {"玉米":MAX}])
	check(not sim.bag.kitchen_order(sim.selected,"玉米") and sim.bag.money==50,"冰箱满仓拒收散装订货")
	check(sim.bag.error.contains("放不下"),"满仓提示")
	reset_pantry(50,[{}, {}, {}, {}, {}, {}, {"玉米":MAX-1}])
	check(not sim.bag.deliver_kitchen_order(sim.selected,{"玉米":2}) and sim.bag.money==50,"超容整单退回")
	check(fridge("玉米")==MAX-1,"超容不留半件货")

	# S3 缺口合计：本人+公共包+冰箱，排除队友背包。
	reset_pantry(100,[{}, {"蘑菇":3}, {}, {}, {}, {"蘑菇":2}, {"蘑菇":1,"牛奶":1}])
	km._open_plan(R.recipe("蘑菇浓汤"))
	await press("配料与采买")
	var mix:Dictionary=slip()
	check(not mix.is_empty(),"缺口清单生成")
	check(mix.items=={"黄油":1} and mix.cost==4,"三处库存合计后缺口只剩黄油")
	check(sim.bag.kitchen_stock(0,"蘑菇")==3 and sim.bag.kitchen_stock(1,"蘑菇")==6,"队员背包不并入他人缺口")
	check(sim.bag.transfer(5,1,"蘑菇"),"公共包蘑菇转给队友")
	check(sim.bag.transfer(6,1,"蘑菇"),"冰箱蘑菇转给队友")
	check(sim.bag.transfer(5,1,"蘑菇"),"公共包蘑菇清空")
	mix=slip()
	check(mix.items=={"蘑菇":1,"黄油":1} and mix.cost==9,"库存挪走后缺口复原")

	# S4 已烤蛋糕只补夹心、抹面与摆饰。
	await press("回料理台")
	await press_exact("返回厨房首页")
	reset_pantry(150,[{}, {}, {}, {}, {}, {}, {"牛奶":2,"面粉":2,"鸡蛋":2}])
	sim.days.kitchen.restore({})
	km.pending=false
	await kitchen_page()
	await press_exact("手作蛋糕")
	await press("亲手烤胚")
	await press_exact("倒入圆形模具")
	await press_exact("放进烤箱")
	await press_exact("戴手套出炉  ·  确认用料")
	var kbook:Book=sim.days.kitchen
	var bake_err:String=kbook.error if kbook.entries.is_empty() else ""
	check(kbook.entries.size()==1 and R.cake_body(kbook.entries[0].plan),"蛋糕胚出炉 "+bake_err)
	check(fridge("牛奶")==1 and fridge("面粉")==1 and fridge("鸡蛋")==1,"胚料按配方扣除")
	await press_exact("加夹心，摆装饰")
	check(km.screen=="装饰" and km.baked==0 and km.draft.filling=="草莓","装饰页夹心草莓")
	await press_exact("就这样，回料理台")
	check(R.needs(km.draft,true)=={"奶油":1,"草莓":1},"已烤胚只计夹心与抹面摆饰")
	var bake_slip:Dictionary=slip()
	check(not bake_slip.is_empty(),"胚订货单生成")
	check(bake_slip.get("base",-1)==0 and bake_slip.get("items",{})=={"奶油":1} and bake_slip.get("elsewhere",{})=={"草莓":1},"胚只订散装奶油")
	await press("配料与采买")
	await press("缺 奶油")
	check(sim.bag.money==145 and fridge("奶油")==1,"单订奶油入库")
	reset_pantry(145,[{}, {}, {}, {}, {}, {}, {"奶油":1,"草莓":1}])
	await press("回料理台")
	await press_exact("抹好奶油，完成装饰")
	check(kbook.entries[0].plan.filling=="草莓" and R.resolve(kbook.entries[0].plan).dish=="草莓奶油蛋糕","夹心抹面完成装饰")

	# S5 菜园联动：明天才熟、去菜园看看、农产品标记、只手动收获、苹果树与茶花圃。
	await press_exact("返回厨房首页")
	check(km.screen=="首页","出锅直接返回厨房首页")
	reset_pantry(100,[])
	sim.days.kitchen.restore({})
	sim.days.garden.restore({})
	km.pending=false
	garden_place()
	await garden_page()
	await press_exact("种胡萝卜")
	check(sim.days.garden.beds[0].get("crop","")=="胡萝卜","播种胡萝卜")
	await press_exact("自己浇水")
	check(sim.days.garden.watered(sim,0),"播种当天浇水")
	sunrise()
	var g:Garden=sim.days.garden
	check(sim.date==26 and g.stage(sim,0)==Garden.SPROUT,"一夜后冒芽")
	await kitchen_page()
	km._open_plan(R.recipe("胡萝卜浓汤"))
	await press("配料与采买")
	check(slip().is_empty(),"生长期无可订清单")
	var miss_now:Dictionary=sim.bag.kitchen_shortfall(sim.selected,R.needs(km.draft))
	check(miss_now=={"胡萝卜":2,"牛奶":1},"缺口含自种胡萝卜与店货牛奶")
	check(not Catalog.KITCHEN_ORDER.has("胡萝卜") and not Catalog.KITCHEN_ORDER.has("牛奶"),"菜园与店货货源不进订货单")
	check(find_prefix("去菜园看看")==null and find_prefix("看订货单")==null,"未熟没有去菜园与订货单入口")
	await garden_page()
	await press_exact("自己浇水")
	sunrise()
	check(g.stage(sim,0)==Garden.READY,"两水两夜后成熟")
	await kitchen_page()
	if km.screen!="配料":await press("配料与采买")
	check(find_prefix("去菜园看看")!=null,"成熟后出现去菜园看看")
	await press("去菜园看看")
	check(ui.garden_menu.selected==0 and ui.page=="" and km.pending,"直达目标地块且保留配方")
	check(walk() and Garden.near(sim.actor()),"走到田埂")
	await garden_page()
	await press_exact("自己拔萝卜")
	check(fridge("胡萝卜")==2 and sim.bag.harvested(6,"胡萝卜")==2 and g.beds[0].is_empty(),"手动收获两份带收成标记")
	await garden_page()
	await press_exact("去厨房看看食谱")
	check(walk() and sim.people.all(func(a):return a.zone==1),"菜园回厨房")
	var back:Dictionary=sim.actor()
	var cplace:Array=sim.Plan.PLACES["厨房"]
	var cdist:float=back.p.distance_to(Vector2(cplace[1],cplace[2]))
	check(sim.days.kitchen.at_counter(sim),"实走返回已到料理台旁 p=%s 距料理台 %.2f"%[str(back.p),cdist])
	await kitchen_page()
	check(km.pending and km.draft.method=="煮汤","回厨房保留浓汤草稿 "+str(km.screen)+"/"+str(km.draft.get("method","")))
	if km.screen!="料理台":await press("回料理台")
	sim.bag.buy(0,"牛奶")
	check(sim.bag.transfer(0,6,"牛奶"),"牛奶转入冰箱备汤")
	sim.bag.buy(0,"胡萝卜")
	check(sim.bag.transfer(0,6,"胡萝卜"),"店货胡萝卜转入冰箱")
	check(sim.bag.harvested(6,"胡萝卜")==2 and fridge("胡萝卜")==3,"店货不计收成标记")
	await kitchen_page()
	var soup_btn:Button=find_prefix("直接做好    ·    确认用料")
	check(soup_btn!=null and not soup_btn.disabled,"自产加店货备齐浓汤")
	if soup_btn!=null and not soup_btn.disabled:soup_btn.pressed.emit()
	await process_frame
	var kbook2:Book=sim.days.kitchen
	var made:Dictionary={} if kbook2.entries.is_empty() else kbook2.entries[kbook2.entries.size()-1]
	check(made.get("harvest",{})=={"胡萝卜":2},"浓汤优先用自家收成两份")
	check(fridge("胡萝卜")==1 and sim.bag.harvested(6,"胡萝卜")==0,"剩下一份是店货")
	check(has_label("后院的"),"成品页写明后院收成")
	# 只手动收获：熟了不摘不会自己进冰箱。
	garden_place()
	await garden_page()
	await press_exact("种草莓")
	await press_exact("自己浇水")
	sunrise()
	await garden_page()
	await press_exact("自己浇水")
	sunrise()
	check(g.stage(sim,0)==Garden.READY and fridge("草莓")==0,"成熟当天不自动入冰箱")
	sunrise()
	sunrise()
	check(fridge("草莓")==0 and g.stage(sim,0)==Garden.READY,"熟过两夜仍不入库，也不坏")
	await garden_page()
	await press_exact("自己摘草莓")
	check(fridge("草莓")==3 and sim.bag.harvested(6,"草莓")==3,"晚收不坏，摘了才入库")
	# 苹果树与茶花圃。
	await garden_page()
	await press("苹果树")
	await press_exact("自己浇水")
	sunrise()
	await garden_page()
	await press("苹果树")
	await press_exact("自己浇水")
	sunrise()
	check(g.stage(sim,4)==Garden.READY,"两天两水苹果成熟")
	await garden_page()
	await press_exact("自己摘苹果")
	check(fridge("苹果")==2 and g.stage(sim,4)==Garden.SEED,"摘果后果树留在地里进入下一茬")
	await garden_page()
	await press("茶花圃")
	await press_exact("自己浇水")
	sunrise()
	await garden_page()
	await press("茶花圃")
	await press_exact("自己浇水")
	sunrise()
	await garden_page()
	await press_exact("自己采茶叶")
	check(fridge("茶叶")==2,"采茶两份入库")
	km._open_plan(R.recipe("奶茶"))
	var tea_slip:Dictionary=slip()
	check(tea_slip.is_empty() and sim.bag.kitchen_shortfall(sim.selected,R.needs(km.draft))=={"牛奶":1},"自产茶叶已在冰箱，订货单外缺口只剩店货牛奶")
	kitchen_place()
	sim.bag.buy(0,"牛奶")
	sim.bag.transfer(0,6,"牛奶")
	check(sim.days.kitchen.cook(sim,R.recipe("奶茶"))>=0,"自产茶叶泡奶茶")
	check(fridge("茶叶")==1 and sim.bag.harvested(6,"茶叶")==1,"茶叶扣自己收成")

	# S6 旧单失效：改配方、改库存、离灶、换人、换档都不扣款。
	reset_pantry(60,[])
	sim.days.kitchen.restore({})
	kitchen_place()
	await kitchen_page()
	km._open_plan(R.recipe("南瓜汤"))
	await press("配料与采买")
	var shown:Dictionary=slip()
	check(not shown.is_empty(),"南瓜汤订货单生成")
	check(shown.items=={"南瓜":1} and shown.cost==5 and shown.elsewhere=={"牛奶":1},"南瓜汤订货单")
	sim.bag.buy(0,"牛奶")
	sim.bag.transfer(0,6,"牛奶")
	check(not sim.days.kitchen.fill_ticket(sim,km.draft,km.baked,shown),"库存变化后旧单失效")
	check(fridge("南瓜")==0,"旧单不入库")
	check(sim.bag.money==56,"只有主动采买花了钱，订货未扣")
	check(sim.days.kitchen.error=="缺料清单变了，先看看这一份。没扣萝卜币。","旧单提示原文")
	check(km.screen=="配料","改配方仍在配料页")
	await press("番茄  ×0 / 0")
	await press_exact("加一份")
	await press_exact("继续挑食材")
	check(not sim.days.kitchen.fill_ticket(sim,km.draft,km.baked,shown),"改配方后旧单失效")
	check(sim.bag.money==56,"改配方不扣款")
	sim.actor().p=sim.actor().p+Vector2(30,0)
	var away:Dictionary=slip()
	check(not sim.days.kitchen.fill_ticket(sim,km.draft,-1,away),"离灶不能订货")
	check(sim.days.kitchen.error=="先回厨房看订货单。","离灶提示原文")
	await kitchen_page()
	await press("看订货单")
	var away_btn:Button=find_prefix("确认订货")
	check(away_btn!=null and away_btn.disabled,"离灶时确认按钮禁用")
	kitchen_place()
	await kitchen_page()
	sim.select(1)
	var moved:Dictionary=sim.days.kitchen.ticket(sim,km.draft,km.baked)
	check(moved.who==1 and moved!=shown,"换人后按新厨师重算")
	check(not sim.days.kitchen.fill_ticket(sim,km.draft,-1,shown),"旧厨师的单不能代扣")
	check(sim.bag.money==56,"换人不扣款")
	sim.select(0)
	var saved_book:Book=sim.days.kitchen
	sim.days.kitchen=Book.new()
	check(not saved_book.fill_ticket(sim,km.draft,-1,shown),"换档后旧手帐不能扣款")
	check(saved_book.error=="先回厨房看订货单。","换档提示原文")
	sim.days.kitchen=saved_book
	await kitchen_page()
	check(sim.days.kitchen==saved_book and sim.bag.money==56,"换档复原后账实未动")

	# S7 单件订购按钮回归：普通单件、同钮双点、换人旧按钮与离灶越权都不多扣。
	km._open_plan(R.recipe("蘑菇浓汤"))
	await press("配料与采买")
	await press("看订货单")
	var shroom_btn:Button=find_part("单订一份 5 枚")
	check(shroom_btn!=null and not shroom_btn.disabled,"单订蘑菇可用")
	shroom_btn.pressed.emit()
	shroom_btn.pressed.emit()
	await process_frame
	check(sim.bag.money==51 and fridge("蘑菇")==1,"普通单件 ¥5 同钮双点只扣一次")
	var butter_btn:Button=find_part("订一份 4 枚")
	check(butter_btn!=null and not butter_btn.disabled,"单订黄油可用 @"+str(ui.page)+"/"+km.screen+" drawer="+km.drawer+" 缺 "+str(sim.bag.kitchen_shortfall(sim.selected,R.needs(km.draft))))
	check(sim.bag.transfer(6,1,"牛奶"),"牛奶挪给队友改变缺口")
	sim.select(1)
	butter_btn.pressed.emit()
	await process_frame
	check(sim.bag.money==51 and fridge("黄油")==0 and fridge("牛奶")==0,"换人后旧按钮按新厨师缺口失效不代扣")
	check(sim.days.kitchen.error=="","换人后旧按钮按厨师与纸版静默忽略")
	sim.select(0)
	check(sim.bag.transfer(1,6,"牛奶"),"牛奶收回冰箱")
	var stove_btn:Button=find_part("订一份 4 枚")
	check(stove_btn!=null and not stove_btn.disabled,"离灶前单订可用")
	sim.actor().p=sim.actor().p+Vector2(30,0)
	stove_btn.pressed.emit()
	await process_frame
	check(sim.bag.money==51 and fridge("黄油")==0,"离灶越权触发不扣款")
	check(sim.days.kitchen.error=="先回厨房看订货单。","离灶单件提示原文")
	kitchen_place()
	await kitchen_page()
	var back_btn:Button=find_part("订一份 4 枚")
	check(back_btn!=null and not back_btn.disabled,"回到料理台后单订恢复可用")
	back_btn.pressed.emit()
	await process_frame
	check(sim.bag.money==47 and fridge("黄油")==1,"正常单件黄油 ¥4 入库")

	print("snow_kitchen_ticket checks=",checks," failures=",failed)
	app.queue_free()
	await process_frame
	await create_timer(.23).timeout
	quit(1 if failed else 0)
