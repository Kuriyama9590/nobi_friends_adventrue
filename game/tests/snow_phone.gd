extends SceneTree
# 隔离桌面启动，参数 -- --touch-preview。用触屏事件穿过 Viewport 的控件命中逻辑。
# 2026-12-23 新契约回归（独立QA GLM）：
# - 鹿角奶茶（28，有桌店）：触控进店 → 点单加减 → 确认下单扣款 → 触控入座 →
#   「一起享用」五只举杯分享一杯 → 起身 → 「堂食」保留购物车，结账后自动入座；
# - 无座店（田野集 16，仅原料）：触控进店后不得出现入座入口，强按也不落座（键鼠触控一致）；
# - 灯下大排档（19）：街上触控「外带」开本店点单；触控「进店」不得进店（露天席严格反例）。
# 只允许无头静音后台运行；APPDATA 必须指向隔离目录（禁真实存档，本工具不写存档）。
var app
var ui
var sim
var checks:=0
var failed:=0

func _initialize():
	var appdata:=OS.get_environment("APPDATA")
	if not appdata.to_lower().contains("verify"):
		printerr("ABORT: APPDATA 未指向隔离目录，拒绝运行以保护真实存档: ",appdata)
		quit(1)
		return
	run.call_deferred()

func check(value:bool,msg:String):
	checks+=1
	if not value:
		failed+=1
		push_error(msg)

func wait_ui():
	app._update_view(.05)
	ui.render()
	for k in 4:await process_frame

func tap(b:Button):
	if not is_instance_valid(b) or not b.is_visible_in_tree():
		check(false,"触控目标未显示")
		return
	var xy:=b.get_global_transform_with_canvas()*(b.size/2.)
	check(root.get_visible_rect().has_point(xy),"超出画面 "+b.text)
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.position=xy
		e.pressed=down
		root.push_input(e,true)
		await process_frame
	await wait_ui()

func find(title:String)->Button:
	for b in ui.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and (b.text.begins_with(title) or b.get_meta("product","")==title):return b
	return null

func settle():
	for step in 500:
		sim.update(.05,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty()):break
	app._update_view(.05)
	for step in 12:sim.update(.05,Vector2.ZERO,true)
	await wait_ui()

func run():
	if not "--touch-preview" in OS.get_cmdline_user_args() or not "builds/verify" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 触控回归只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	ui=app.ui
	sim=app.sim
	ui.motion_off=true
	app.tick(0.)
	await wait_ui()
	await tap(ui.compact)
	check(ui.touch.drawer.visible,"菜单")
	if not ui.touch.drawer.visible:
		quit(1)
		return
	await tap(find("冬日手帐"))
	check(ui.page=="手帐","手帐")
	check(ui.content.get_parent().get_v_scroll_bar().visible==false,"首屏应完整显示晚饭计划")
	await tap(find("收起"))
	var shop:=28
	for j in 5:
		sim.clear(j)
		sim.people[j].zone=0
		sim.people[j].p=sim.position_for(0,sim.Plan.Shops.street(shop),j)
	sim.minutes=840.
	await wait_ui()
	await tap(ui.touch.door)
	await settle()
	check(sim.people.all(func(a):return a.zone==shop),"进店")
	await tap(ui.touch.first)
	check(ui.page=="采买","点单")
	var before:int=sim.bag.money
	await tap(find("鹿角奶茶"))
	await tap(find("鹿角奶茶"))
	check(ui.orders.count()==2 and before==sim.bag.money,"加两份")
	await tap(find("−"))
	check(ui.orders.count()==1,"减一份")
	await tap(ui.orders.checkout)
	await settle()
	check(sim.bag.money==before-9,"扣款一次")
	await tap(ui.touch.sit)
	await settle()
	check(app.art.diners.size()==5,"五人落座")
	await tap(ui.touch.first)
	await tap(find("一起享用"))
	check(ui.page=="" and app.art.meal.cups.size()==5,"五只举杯")
	check(sim.bag.money==before-9 and not sim.bag.items(sim.selected).has("鹿角奶茶"),"分享一杯")
	if ui.page!="":  # 分享失败时页面仍开着，先收起再起身
		await tap(find("收起"))
	await tap(ui.touch.sit)
	await settle()
	await tap(ui.touch.first)
	await tap(find("鹿角奶茶"))
	await tap(find("堂食"))
	check(ui.orders.dine_after_order and ui.orders.count()==1 and sim.bag.money==before-9,"选堂食保留购物车")
	await tap(ui.orders.checkout)
	await settle()
	check(sim.bag.money==before-18 and app.art.diners.size()==5,"结账后五只自动入座")
	# ---- 无座店（田野集 16，只卖原料）：触控进店后不得入座 ----
	shop=16
	for j in 5:
		sim.clear(j)
		app.art.leave_table()
		sim.people[j].zone=0
		sim.people[j].p=sim.position_for(0,sim.Plan.Shops.street(shop),j)
	sim.selected=0
	await wait_ui()
	await tap(ui.touch.door)
	await settle()
	check(sim.people.all(func(a):return a.zone==shop),"进无座店")
	var sit_shown:bool=is_instance_valid(ui.touch.sit) and ui.touch.sit.is_visible_in_tree()
	check(not sit_shown,"无座店不应显示入座按钮")
	if sit_shown:
		await tap(ui.touch.sit)
		await settle()
	check(app.art.table_zone==-1 and app.art.diners.is_empty(),"无座店触控不得落座")
	# ---- 大排档（19）：街上触控外带可点单；触控进店不得进店 ----
	shop=19
	for j in 5:
		sim.clear(j)
		sim.people[j].zone=0
		sim.people[j].p=sim.position_for(0,sim.Plan.Shops.street(shop),j)
	await wait_ui()
	var first_btn:Button=ui.touch.first
	check(is_instance_valid(first_btn) and first_btn.is_visible_in_tree() and first_btn.text in ["外带","点单"],"街上触控应显示外带/点单")
	await tap(first_btn)
	check(ui.page=="采买" and ui.shop=="灯下大排档","大排档街上点单")
	await tap(find("收起"))
	var door_btn:Button=ui.touch.door
	if is_instance_valid(door_btn) and door_btn.is_visible_in_tree():
		await tap(door_btn)
		await settle()
	check(sim.people.all(func(a):return a.zone==0),"大排档触控不得进店")
	check(sim.actor().tasks.is_empty(),"大排档触控进店不得排队")
	print("Phone ",root.size," checks=",checks," errors=",failed)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
