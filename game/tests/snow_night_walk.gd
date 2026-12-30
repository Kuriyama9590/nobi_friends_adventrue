extends SceneTree
## 生活入口街面回归。独立工程 builds/verify/ 下的隔离用户目录，--free-life --isolated，
## 加 --touch-preview 再跑触屏。只走游戏的输入和结账入口，拍照只查无头拒绝。
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Plan=preload("res://snow_street/home_plan.gd")
var game
var sim
var ui
var phone:=false
var checks:=0
var failures:=0
var receipts:=[]

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if "--free-life" not in args or "--isolated" not in args or not user.begins_with(base) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("需要隔离存档、无头静音及 --free-life --isolated")
		quit(2)
		return
	phone="--touch-preview" in args
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label," | ",sim.actor().p," ",game.near_name," ",game.north.active," ",ui.page," ",ui.current.text," ",sim.message)
	return ok

func key(code:int,down:bool)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=down
	if down:game._unhandled_input(event)
	else:game._input(event)

func press(code:int)->void:
	key(code,true)
	key(code,false)

func refresh()->void:
	game._update_view()
	ui.render()

func tap(button:Button)->void:
	for i in 3:await process_frame
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,"触控按钮可用"):return
	var pos:=button.get_global_transform_with_canvas()*(button.size*.5)
	check(root.get_visible_rect().has_point(pos),"触控按钮在视口内 "+button.text)
	for down in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=pos
		event.pressed=down
		root.push_input(event,true)
		await process_frame
	refresh()

func action(door:=false)->void:
	if phone:await tap(ui.touch.door if door else ui.touch.first)
	else:
		press(KEY_ENTER if door else KEY_F)
		refresh()

func place(p:Vector2)->void:
	check(game.north.active=="" and ui.page=="","上一入口已退出")
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=0
		sim.people[i].p=sim.position_for(0,p,i)
	sim.manual=false
	sim.history.clear()
	sim.flash_until=0.
	check(sim.actor().p==p and sim.nav.allows(0,p),"合法起点 "+str(p))
	refresh()

func walk(code:int,steps:int)->void:
	var start:Vector2=sim.actor().p
	key(code,true)
	var clear_path:=true
	for i in steps:
		var p:Vector2=sim.actor().p
		game._process(.05)
		var q:Vector2=sim.actor().p
		if not sim.nav.clear(0,p,q) or p.distance_to(q)>.14:clear_path=false
	if game.near_name=="鲷鱼烧":
		check(sim.actor().moving,"实走途中尝试近景")
		press(KEY_F)
		check(game.north.active=="" and "先停下脚步" in sim.message,"未站稳明确拒绝")
	key(code,false)
	game._process(.05)
	refresh()
	var stop:Vector2=sim.actor().p
	print("WALK ",OS.get_keycode_string(code)," 1x ",steps*.05,"s ",start," -> ",stop," ",game.near_name)
	check(clear_path and start.distance_to(stop)>1.6 and not sim.actor().moving,"实走无跨障并停稳")
	if game.near_name=="鲷鱼烧":
		press(KEY_F)
		refresh()
		check(game.north.active=="鲷鱼烧" and "返回" in ui.current.text,"停稳重入立即显示返回")
		press(KEY_F)
		refresh()

func hint()->String:
	if phone:
		return ui.touch.hours_label.text if ui.touch.hours_label.is_visible_in_tree() else ""
	return ui.current.text if ui.bottom.is_visible_in_tree() else ""

func snapshot()->Array:
	return [sim.bag.dump(),sim.days.photos.duplicate(true),receipts.duplicate(true),sim.teams.duplicate(true),
		sim.people.duplicate(true),sim.pace,sim.manual,sim.history.duplicate(true)]

func focus(place_name:String,verb:String,cart:=false)->void:
	var before:=snapshot()
	var line:=hint()
	print("FOCUS ",place_name," ",line)
	check(game.near_name==place_name and place_name in line,place_name+" 街面对象")
	if phone:
		check(ui.touch.first.text==verb and "F " not in line and "Enter" not in line,place_name+" 触控动词")
	else:check("F "+verb in line,place_name+" 桌面动词")
	if cart:
		check(ui.touch.door.visible and ui.touch.door.text=="小摊点单" if phone else "Enter 点单" in line,"摊车双入口")
	else:
		check(ui.local_counter()=="" and "外带" not in line and "点单" not in line,place_name+" 只看不买")
		if verb=="看橱窗":
			var room:=Shops.nearby(sim.actor().p)
			check(room>=0 and (ui.touch.door.visible and ui.touch.door.text=="进店" if phone else "Enter 进 "+Shops.cashier(room) in line),"橱窗与店门分开")
	for turn in 2:
		await action()
		check(game.north.active==place_name and ui.page=="" and ui.local_counter()=="",place_name+" 进近景")
		if verb=="摆姿势":check(game.art.plaza_pose==sim.selected,"广场摆姿势")
		if verb=="坐下烤火":check(game.art.hearth_seat==sim.selected,"围炉落座")
		var text:String=ui.current.text
		check(ui.bottom.visible and ("菜单 → 拍照" in text and ui.touch.first.text=="返回" and not ui.touch.door.visible if phone else "P 留影" in text and "F 返回" in text),place_name+" 拍照和返回")
		if turn==0 and place_name=="高架电车":
			if phone:
				await tap(ui.compact)
				await tap(ui.touch.shutter)
			else:press(KEY_P)
			check("图形试玩" in sim.message and game.north.active==place_name,"普通留影没有伪造成功")
			sim.flash_until=0.
		if turn==1 and not phone:
			press(KEY_ESCAPE)
			refresh()
		else:await action()
		check(game.north.active=="" and ui.page=="" and before==snapshot(),place_name+" 原位退出与重进不发货")
		check(game.art.plaza_pose==-1 and game.art.hearth_seat==-1,"退出无残留姿势")

func plus(item:String)->BaseButton:
	for b in ui.content.find_children("*","BaseButton",true,false):
		if b.get_meta("product","")==item:return b
	return null

func door_order(room:int)->void:
	var bag:Dictionary=sim.bag.dump()
	var sent:=receipts.size()
	await action(true)
	var jobs:Array=sim.actor().tasks
	check(ui.page=="" and game.north.active=="" and jobs.size()==1 and jobs.front().z==room and jobs.front().goal==Shops.landing(room),"街面进店指向正确门厅 "+Shops.cashier(room))
	check(sim.bag.dump()==bag and receipts.size()==sent,"进店不重复发货")

func purchase(shop:String,item:String,price:int,cart:=false)->void:
	var line:=hint()
	print("BUY ",shop," ",line)
	check(ui.local_counter()==shop and item in line,shop+" 街面选购提示")
	if shop=="拾光写真":
		check("菜单" in line and "拍照" in line if phone else "P 拍照" in line,"写真拍照另有入口")
	if shop=="灯下大排档":
		check(not ui.touch.door.visible and ui.touch.sit.visible if phone else "Enter" not in line and "G 露天入座" in line,"露天席不进店")
		press(KEY_ENTER)
		check(sim.actor().zone==0 and sim.actor().tasks.is_empty() and ui.page=="","大排档不能进入旧室内")
	elif not cart:
		check(ui.touch.door.visible and ui.touch.door.text=="进店" and ui.touch.first.text=="外带" if phone else "Enter 进 "+shop in line and "F 外带" in line,"进店、外带分开")
	var before:=snapshot()
	await action(cart)
	if not check(ui.page=="采买" and ui.shop==shop and ui.orders.cart.is_empty(),shop+" 打开空单"):return
	var add:=plus(item)
	if not check(add!=null and not add.disabled and add.get_meta("price")==price,shop+" 货架价格"):return
	add.pressed.emit()
	check(ui.orders.cart.get(item)==1 and before==snapshot(),"加号只入单")
	press(KEY_ESCAPE)
	refresh()
	check(ui.page=="" and ui.orders.cart.is_empty() and before==snapshot(),"取消不扣款")
	await action(cart)
	check(ui.orders.cart.is_empty() and ui.shop==shop and plus(item)!=null,"重开无旧单")
	add=plus(item)
	if add==null:return
	add.pressed.emit()
	var pay:BaseButton=ui.orders.checkout
	if not check(is_instance_valid(pay) and not pay.disabled,"确认下单可用"):return
	pay.pressed.emit()
	var expected:Dictionary=before[0].duplicate(true)
	expected.money-=price
	var box:Dictionary=expected.boxes[sim.selected]
	box[item]=int(box.get(item,0))+1
	check(ui.page=="" and sim.actor().tasks.is_empty() and sim.bag.dump()==expected,shop+" 仅扣一份并立即入包")
	check(receipts.size()==before[2].size()+1 and receipts.back()==[sim.selected,item] and sim.days.photos==before[1],shop+" 只发一次且不生成相片")
	check(item in sim.message and "背包" in sim.message,shop+" 入包回执")
	var paid:=snapshot()
	pay.pressed.emit()
	refresh()
	await action(cart)
	check(ui.page=="采买" and ui.shop==shop and ui.orders.cart.is_empty() and snapshot()==paid,shop+" 重复确认和重入未再发货")
	press(KEY_ESCAPE)
	sim.flash_until=0.
	refresh()

func busy(place_name:String)->void:
	sim.teams=[[0,1],[2,3],[4]]
	check(sim.days.accept(sim,sim.days.ledger.offers()[1].token),"排入真实送货")
	check(sim.queue(2,0,Shops.street(24),"采买","购物","牛奶",1.1),"另一队采买")
	for i in 5:
		var a:Dictionary=sim.people[i]
		while a.tasks.size()<24:
			if not sim.queue(i,0,a.p,"等候 %d"%a.tasks.size()):break
		check(a.tasks.size()==24,"满载 "+str(i))
	sim.flash_until=0.
	refresh()
	var before:=snapshot()
	await action()
	check(game.north.active=="" and "先停下脚步" in sim.message and ui.page=="" and before==snapshot(),place_name+" 双双单满载保留任务、进度、队形、背包")
	print("BUSY ",place_name," ",sim.message)

func run()->void:
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	ui=game.ui
	sim=game.sim
	ui.motion_off=true
	sim.bag.purchased.connect(func(who,item):receipts.append([who,item]))
	game.reset_camera()
	game.tick(0.)
	await process_frame
	check(ui.phone==phone,"触控模式与参数一致")
	place(Vector2(-8.6,-45.3))
	walk(KEY_D,15)
	await focus("鲷鱼烧","看小摊",true)
	await purchase("金鲷屋","鲷鱼烧",7,true)
	walk(KEY_D,20)
	await purchase("灯下大排档","烤年糕",8)
	# 另查开场指引结束后的一般提示。前两处保留开场八秒内的覆盖。
	sim.time=12.
	for index in Catalog.CART_ITEMS.size():
		if Catalog.CART_ITEMS[index]=="鲷鱼烧":continue
		place(Vector2(game.CART_X[index],-49.4 if index in [4,5,6] else -45.))
		check(ui.local_counter()==Catalog.CART_NAMES[index],"摊车对应货单 "+str(index))
		await focus(Catalog.CART_ITEMS[index],"看小摊",true)
	for row in [[25,"木质小火车",22],[26,"雪灯相框",16]]:
		place(Shops.street(row[0]))
		await purchase(Shops.cashier(row[0]),row[1],row[2])
		sim.minutes=22.*60.
		refresh()
		check("已打烊" in hint() and "外带" not in hint() and (ui.touch.first.text=="看货单" if phone else "F 看货单" in hint()),"打烊只看货单")
		sim.minutes=18.*60.
		refresh()
		await door_order(row[0])
	for name in ["栗子炉房","糖画铺","松风茶屋","花纸屋","玻璃花房","高架电车","桥北看台","雪灯夜市","抱鼓熊","大灯笼"]:
		var spot:Array=Plan.PLACES[name]
		place(Vector2(spot[1],spot[2]))
		var verb:="看风景"
		if name in game.north.SHOPS:verb="看橱窗"
		if name=="雪灯夜市":verb="坐下烤火"
		if name in ["抱鼓熊","大灯笼"]:verb="摆姿势"
		await focus(name,verb)
		if name in game.north.SHOPS:
			sim.minutes=22.*60.
			refresh()
			check("可选购" not in hint() and "外带" not in hint() and ("看橱窗" in ui.touch.first.text if phone else "F 看橱窗" in hint()),"打烊仍可单独看橱窗")
			sim.minutes=18.*60.
			refresh()
			await door_order(Shops.nearby(sim.actor().p))
		if name in ["抱鼓熊","大灯笼"]:
			await busy(name)
	check(receipts.size()==4,"整条街只结算四次")
	print("NIGHT WALK phone=",phone," checks=",checks," failures=",failures," purchases=",receipts)
	game.queue_free()
	await process_frame
	quit(int(failures>0))
