extends SceneTree
## 真实生活场景。门牌检查使用独立站位，麦穗巷一程只在起步前放置队伍。
const Shops=preload("res://snow_street/shop_plan.gd")
const BAKERY:=10
const BUYER:=1
const CAKE:="草莓夹心蛋糕"
const HANDS_ON:=[7,10,16,17,21]
var app
var sim
var ui
var sheet
var ws
var checks:=0
var failures:=0
var receipts:=[]

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",label," zone=",sim.actor().zone," page=",ui.page," shop=",ui.shop," cart=",sheet.cart)
	return ok

func key(code:int,steps:=0)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=down
		root.push_input(e,true)
		if down:
			for i in steps:app._process(.05)

func tap(pos:Vector2)->void:
	for down in [true,false]:
		if ui.phone:
			var t:=InputEventScreenTouch.new()
			t.position=pos
			t.pressed=down
			root.push_input(t,true)
		else:
			var e:=InputEventMouseButton.new()
			e.button_index=MOUSE_BUTTON_LEFT
			e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
			e.position=pos
			e.global_position=pos
			e.pressed=down
			root.push_input(e,true)

func find_button(title:String)->Button:
	for b in ui.panel.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and (b.text==title or b.get_meta("product","")==title):return b
	return null

func click(title:String)->bool:
	await process_frame
	await process_frame
	var b:Button=sheet.total if title=="合计" else find_button(title)
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"入口 "+title):return false
	var pos:Vector2=b.get_global_transform_with_canvas()*(b.size*.5)
	if not check(root.get_visible_rect().has_point(pos),"按钮可达 "+title):return false
	tap(pos)
	await process_frame
	return true

func page_text()->String:
	var words:=""
	for label in ui.content.find_children("*","Label",true,false):words+=label.text
	return words

func idle()->bool:
	return sim.people.all(func(a):return a.tasks.is_empty() and a.busy=="")

func walk_to(zone:int)->bool:
	for i in 600:
		app._process(.05)
		if idle():
			print("ARRIVAL zone=",zone," p=",sim.actor().p," steps=",i+1," money=",sim.bag.money)
			return check(sim.people.all(func(a):return a.zone==zone),"全员到达 %d"%zone)
	return check(false,"走路或取货超时")

func bags()->Array:
	var boxes:=[]
	for i in 8:boxes.append(sim.bag.items(i))
	return boxes

func doors()->void:
	for zone in range(6,29):
		sim.actor().p=Shops.street(zone)
		app._update_view(0.)
		key(KEY_F)
		var name:=Shops.cashier(zone)
		var words:=page_text()
		check(sheet.current(ui) and ui.shop==name and "外带" in words,name+" 门外 F")
		check(("进店" in words)==(zone!=19),name+" 进店提示")
		check(("亲手试试" in words)==(zone in HANDS_ON),name+" 试做指引")
		check(find_button("亲手试试")==null and not sheet.workshop_ready(ui),name+" 门外不可开台")
		key(KEY_ESCAPE)
		if zone==19:
			key(KEY_ENTER)
			check(sim.actor().zone==0 and idle(),"露天大排档无室内")
	print("DOORS 23 counters / 22 interiors / 5 workshops, failures=",failures)

func journey()->void:
	var door:=Shops.street(BAKERY)
	var start:=door+Vector2(2.2,0)
	for i in 5:
		sim.people[i].p=sim.position_for(0,start,i)
	app.yaw=0.
	app._update_view(0.)
	check(Shops.nearby(start)!=BAKERY and sim.nav.allows(0,start),"起点在门区外")
	key(KEY_A,16)
	print("WALK ",start," -> ",sim.actor().p)
	if not check(sim.actor().p.distance_to(door)<.25 and Shops.nearby(sim.actor().p)==BAKERY,"向左走到麦穗巷"):return
	var before:=bags()
	var cash:int=sim.bag.money
	key(KEY_F)
	check(ui.shop=="麦穗巷" and "装饰"+CAKE in page_text(),"门口提示具体试做")
	check(not sheet.add_bundle(ui,{CAKE:1}) and sheet.cart.is_empty(),"门外拒收同款试做结果")
	key(KEY_ESCAPE)
	key(KEY_ENTER)
	if not check(sim.actor().zone==0 and not sim.actor().tasks.is_empty(),"进店先排步行"):return
	if not walk_to(BAKERY):return
	check(sim.actor().p.distance_to(Shops.landing(BAKERY))<.4,"到达门内落脚点")
	key(KEY_2)
	key(KEY_F)
	if not check(sim.selected==BUYER and sheet.current(ui) and ui.shop=="麦穗巷","Bobo 店内点单"):return
	ws.open(app,"松风茶屋")
	check(not ws.active,"错店拒开")
	if not await click("食材饮品") or not await click("牛奶"):return
	if not await click("亲手试试") or not check(ws.valid(),"取消前开台"):return
	key(KEY_SPACE)
	check(ws.round_data.filled()==1,"先装饰一角")
	key(KEY_ENTER)
	check(ws.active and sheet.cart=={"牛奶":1},"未完成不入单")
	key(KEY_ESCAPE)
	check(not ws.active and sheet.current(ui) and sheet.group=="食材饮品" and sheet.cart=={"牛奶":1},"取消保留原分类和原单")
	if not await click("合计") or not await click("−"):return
	check(sheet.cart.is_empty() and sheet.group=="食材饮品","移除末件回原分类")
	check(idle() and bags()==before and sim.bag.money==cash,"取消无损")
	if not await click("亲手试试") or not check(ws.valid() and ws.round_data.kind=="cake","重开蛋糕台"):return
	var r=ws.round_data
	for i in 5:
		var pick:int=r.wants[i] if r.wants[i]>=0 else i%3
		for target in ["item%d"%pick,"spot%d"%i]:
			tap(ws.page.get_global_transform()*ws.buttons[target].get_center())
		check(r.s.toppings[i]==pick,"配料放到第 %d 角"%(i+1))
	print("CAKE wants=",r.wants," toppings=",r.s.toppings," bundle=",r.bundle())
	if not check(r.ready() and r.bundle()=={CAKE:1},"五角完成只得一份"):return
	check(not sheet.add_bundle(ui,{"牛奶":1}) and sheet.cart.is_empty(),"不能冒领同店另一商品")
	key(KEY_ENTER)
	check(not ws.active and sheet.group=="已选" and sheet.cart=={CAKE:1} and sheet.money()==16,"仅并单一次")
	check("Bobo" in sim.message and "Bobo 的背包" in page_text(),"显示结果归属")
	check(not sheet.add_bundle(ui,{CAKE:1}) and sheet.count()==1,"关台拒绝重放")
	check(idle() and bags()==before and sim.bag.money==cash,"并单未结算")
	if not await click("合计"):return
	check(sheet.group=="食材饮品" and find_button("牛奶")!=null and find_button(CAKE)==null,"试做好后返回原分类")
	if not await click("合计") or not await click("确认下单"):return
	var jobs:Array=sim.actor().tasks
	if not check(jobs.size()==1 and jobs[0].kind=="购物" and jobs[0].item==CAKE and jobs[0].z==BAKERY,"原店单笔排队"):return
	check(ui.page=="" and sim.bag.money==cash and bags()==before,"到柜台前不结算")
	key(KEY_1)
	check(sim.selected==0,"取货途中切换主控")
	if not walk_to(BAKERY):return
	var expected:=before.duplicate(true)
	expected[BUYER][CAKE]=1
	check(receipts==[[BUYER,CAKE]] and bags()==expected and sim.bag.money==cash-16,"仅 Bobo 入包且扣款一次")
	key(KEY_ENTER)
	if not walk_to(0):return
	check(Shops.nearby(sim.actor().p)==BAKERY and bags()==expected,"带回原店门口")
	app.save_game()
	if not check(FileAccess.file_exists(app.user_save),"写独立档"):return
	sim.bag.money=20
	check(sim.bag.transfer(BUYER,0,CAKE),"读档前转移样本")
	key(KEY_F)
	if not await click("食材饮品") or not await click("牛奶"):return
	check(sheet.cart=={"牛奶":1},"读档前留一笔未付外带")
	app.load_game(true)
	app._process(.05)
	check(ui.page=="" and sheet.cart.is_empty() and idle() and not ws.active,"重读清未付单")
	check(sim.actor().zone==0 and Shops.nearby(sim.actor().p)==BAKERY and bags()==expected and sim.bag.money==cash-16,"重读归还原持有人，余额不变")
	print("RELOAD money=",sim.bag.money," Bobo=",sim.bag.items(BUYER)," purchased=",receipts)
	key(KEY_F)
	check(sheet.current(ui) and ui.shop=="麦穗巷" and sim.selected==0 and sheet.cart.is_empty(),"原门口重开空单")
	ui.purchase("牛奶","半刻咖啡")
	check(bags()==expected and sim.bag.money==cash-16 and idle(),"另一家同价牛奶也不能跨店下单")
	if not await click("食材饮品") or not await click("牛奶") or not await click("确认下单"):return
	expected[0]["牛奶"]=1
	check(bags()==expected and sim.bag.money==cash-20,"外带直接交给 Nobi，蛋糕仍归 Bobo")
	check(idle() and sim.actor().zone==0 and ui.page=="","外带不进屋、不排队")
	print("TAKEOUT money=",sim.bag.money," Nobi=",sim.bag.items(0)," Bobo=",sim.bag.items(BUYER))

func run()->void:
	var isolated:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").trim_suffix("/")+"/"
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not ProjectSettings.globalize_path("user://").replace("\\","/").begins_with(isolated):
		print("FATAL 需要无头静音和 builds/verify 下的隔离用户目录")
		quit(2)
		return
	create_timer(100.).timeout.connect(func():quit(3))
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	current_scene=app
	app.set_process(false)
	app.user_save="user://store_journey_%d_%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	sim=app.sim
	ui=app.ui
	sheet=ui.orders
	ws=app.workshop
	ui.motion_off=true
	sim.minutes=660.
	sim.bag.purchased.connect(func(who,item):receipts.append([who,item]))
	print("STORE phone=",ui.phone," display=",DisplayServer.get_name()," audio=",AudioServer.get_driver_name())
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=0
	doors()
	await process_frame
	await journey()
	print("STORE_JOURNEY checks=",checks," failures=",failures)
	quit(1 if failures else 0)
