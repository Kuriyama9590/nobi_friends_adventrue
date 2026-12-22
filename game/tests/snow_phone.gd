extends SceneTree
# 隔离桌面启动，参数 -- --touch-preview。用触屏事件穿过 Viewport 的控件命中逻辑。
var app
var ui
var sim
var checks:=0
var failed:=0

func _initialize():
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
	await tap(ui.touch.sit)
	await settle()
	await tap(ui.touch.first)
	await tap(find("鹿角奶茶"))
	await tap(find("堂食"))
	check(ui.orders.dine_after_order and ui.orders.count()==1 and sim.bag.money==before-9,"选堂食保留购物车")
	await tap(ui.orders.checkout)
	await settle()
	check(sim.bag.money==before-18 and app.art.diners.size()==5,"结账后五只自动入座")
	print("Phone ",root.size," checks=",checks," errors=",failed)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
