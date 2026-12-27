extends SceneTree
## 共用入口尚未接入时仅在自测中转发路由。接入后直接走正式页和真实购买回调。
const Life=preload("res://snow_street/life.tscn")
const Tea=preload("res://snow_street/tea_neighbours.gd")
const Art=preload("res://snow_street/tea_neighbours_art.gd")
const Menu=preload("res://snow_street/tea_neighbours_menu.gd")
const SAVE:="user://tea_neighbours.cfg"
var app
var ui
var sim
var tea:Tea
var art:Art
var checks:=0
var failed:=0
var native_days:=false
var native_menu:=false

class TestDays extends "res://snow_street/winter_days.gd":
	var tea_state:=Tea.new()
	func _get(key:StringName)->Variant:
		return tea_state if key==&"tea" else null

class Route extends Node:
	var game
	var phone:bool
	var content:VBoxContainer
	var page:=""
	var menu:=Menu.new()
	func label(parent:Node,words:String,pt:int,color:String)->Label:return game.ui.label(parent,words,pt,color)
	func button(parent:Node,words:String,fn:Callable,on:bool)->Button:return game.ui.button(parent,words,fn,on)
	func bar(parent:Node)->HBoxContainer:return game.ui.bar(parent)
	func show_page(next:String)->void:
		page=next
		game.ui.show_page("家庭厨房" if next!="" else "")
		if next!="":rebuild()
	func rebuild()->void:
		for child in content.get_children():
			content.remove_child(child)
			child.queue_free()
		menu.page(self)

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func find_button(words:String)->Button:
	for b in ui.content.find_children("*","Button",true,false):
		if words in b.text and b.visible:return b
	return null

func click(words:String)->bool:
	var b:=find_button(words)
	if not b or b.disabled:return false
	b.pressed.emit()
	return true

func layout(title:String)->void:
	await process_frame
	await process_frame
	check(ui.content.get_combined_minimum_size().x<=ui.content.get_parent().size.x,title+" 不横溢")
	check(ui.content.find_children("*","Button",true,false).size()<=5,title+" 二级按钮折叠")
	for b in ui.content.find_children("*","Button",true,false):
		check(b.size.y>=(62 if ui.phone else 38),title+" 操作高度 "+b.text)

func move(zone:int)->void:
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=zone
		a.p=sim.PARTY[i] if zone==1 else Tea.Shops.street(7) if zone==0 else Tea.Shops.checkout(7)
		a.moving=false

func paint()->void:
	app._update_view()
	art.update(app)

func bounds(model:Node3D)->AABB:
	var box:=AABB()
	for batch:MultiMeshInstance3D in model.find_children("*","MultiMeshInstance3D",true,false):
		var mm:=batch.multimesh
		var raw:=mm.buffer
		var stride:=12+(4 if mm.use_colors else 0)+(4 if mm.use_custom_data else 0)
		var shape:=mm.mesh.get_aabb()
		if shape.size.is_equal_approx(Vector3.ONE*4.):shape=AABB(-Vector3.ONE*.5,Vector3.ONE)
		for i in range(0,raw.size(),stride):
			var origin:=Vector3(raw[i+3],raw[i+7],raw[i+11])
			var basis:=Basis(Vector3(raw[i],raw[i+4],raw[i+8]),Vector3(raw[i+1],raw[i+5],raw[i+9]),Vector3(raw[i+2],raw[i+6],raw[i+10]))
			var piece:=batch.global_transform*Transform3D(basis,origin)*shape
			box=piece if not box.has_volume() else box.merge(piece)
	return box

func buy()->void:
	move(0)
	paint()
	check(app.ui.local_counter()==Tea.SHOP,"真实街面柜台")
	var initial:int=sim.bag.quantity(0,"陈皮白茶")
	app.ui.purchase("陈皮白茶",Tea.SHOP,true)
	check(sim.bag.quantity(0,"陈皮白茶")==initial+1,"街边实购")
	if not native_days:tea.bought(sim,0,Tea.SHOP,"陈皮白茶")
	check(tea.card(0).orders==[0,0,1],"街边回调只一次")
	move(7)
	paint()
	check(app.ui.local_counter()==Tea.SHOP,"茶行内柜台")
	app.ui.purchase("青岚龙井",Tea.SHOP,true)
	for i in 500:
		if sim.actor().tasks.is_empty():break
		sim.update(.08,Vector2.ZERO,true)
	check(sim.actor().tasks.is_empty() and sim.bag.quantity(0,"青岚龙井")==1,"排队实购")
	if not native_days:tea.bought(sim,0,Tea.SHOP,"青岚龙井")
	check(tea.card(0).orders==[1,0,1] and tea.favorite(0)=="青岚龙井","同频优先最近的茶")
	sim.bag.money=0
	app.ui.purchase("桂花乌龙",Tea.SHOP,true)
	check(tea.card(0).orders==[1,0,1],"付款失败无记忆")

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	native_days="tea" in sim.days
	if not native_days:sim.days=TestDays.new()
	tea=sim.days.tea
	sim.days.tale.key="end"
	sim.date=26
	sim.minutes=650.
	app.tale.complete()
	app.ui.motion_off=true
	ui=app.ui
	native_menu=Tea.PAGE in app.ui.WIDE_PAGES
	if not native_menu:
		ui=Route.new()
		app.add_child(ui)
		ui.game=app
		ui.phone=app.ui.phone
		ui.content=app.ui.content
	if "tea_art" in app:art=app.tea_art
	else:
		art=Art.new()
		art.install(app)
	print("native days=",native_days," menu=",native_menu," art=","tea_art" in app," touch=",ui.phone)
	tea.update(sim,.1)
	buy()
	check(app.art.shift.sample(sim,7).phase=="serve" and not art.cup.visible,"营业中")
	ui.show_page(Tea.PAGE)
	await layout("茶笺")
	check(find_button("明早")==null and find_button("桂花乌龙")==null,"不堆口味与茶约")
	var stale:=find_button("聊聊天")
	check(click("告诉店员口味") and click("桂花乌龙") and tea.favorite(0)=="桂花乌龙","口味二级页")
	if is_instance_valid(stale):stale.pressed.emit()
	check(tea.card(0).friendship==1 and tea.card(0).chat==0,"两次购买只熟悉一次，旧回调不穿透")
	check(click("聊聊天") and click("尝尝新茶") and not click("聊聊天"),"免费聊和试")
	check(click("帮忙沏茶") and not click("递给店员"),"沏茶初次未到金线")
	await layout("沏茶")
	check(click("添半盏") and click("添一勺") and click("舀出一勺"),"实际调节杯量")
	for i in 7:
		if click("递给店员"):break
		click("添一勺")
	check(tea.souvenir==0 and sim.bag.money==0,"交茶带走纪念杯")
	check(click("约来家喝茶") and click("今晚"),"约到晚上")
	await layout("有约定")
	ui.show_page("")
	move(1)
	sim.minutes=1260.
	paint()
	check(app.art.shift.sample(sim,7).phase=="pack" and not tea.host(sim),"收摊无分身")
	ui.show_page(Tea.PAGE)
	check(click("纪念杯") and click("摆在沙发圆几"),"纪念品摆放")
	paint()
	check(art.cup.is_visible_in_tree() and art.cup.global_position.is_equal_approx(Art.PLACES[1]),"已有杯子在圆几")
	var lounge:=bounds(art.cup)
	check(lounge.has_volume() and absf(lounge.position.y-1.2925)<.002,"杯底贴合圆几")
	check(Vector2(lounge.end.x,lounge.end.z).distance_to(Vector2(2.535,3.773))<.386,"整杯留在圆几内")
	check(click("纪念杯") and click("摆在餐桌"),"移到餐桌")
	paint()
	check(art.cup.global_position.is_equal_approx(Art.PLACES[2]),"餐桌杯子只一件")
	var table:=bounds(art.cup)
	check(table.has_volume() and absf(table.position.y-.9165)<.002,"杯底贴合餐桌")
	check(Vector2(table.position.x,table.end.z).distance_to(Vector2(7.72,6.46))<.44,"避开餐桌外圈")
	if native_days:
		var saved:=tea.save()
		check(sim.save_at(SAVE) and sim.read_at(SAVE) and sim.days.tea.save()==saved,"存读完整生活档")
		tea=sim.days.tea
	sim.minutes=1350.
	tea.update(sim,.1)
	paint()
	ui.rebuild()
	await layout("到期")
	check(app.art.shift.sample(sim,7).phase=="home" and click("迎客喝茶") and ui.page=="","当班者下班才来")
	paint()
	check(art.visitor!=null and art.visitor.is_visible_in_tree() and not app.art.stores.get_node("Room7/Clerk").is_visible_in_tree(),"来客只一位")
	check(tea.visiting(sim) and sim.days.guest=="" and sim.story<=0.,"不改原聚会")
	sim.time+=25.
	tea.update(sim,.1)
	paint()
	check(art.visitor!=null and not art.visitor.visible,"停留结束撤场")
	for minute in [360,449,540,1260,1350]:
		sim.minutes=minute
		var phase:String=app.art.shift.sample(sim,7).phase
		check(phase==("serve" if minute==540 else "pack" if minute==1260 else "home"),"换班 "+str(minute))
	app.music.finish()
	await create_timer(.16).timeout
	app.free()
	print("TEA SCENE checks=",checks," failed=",failed)
	quit(1 if failed else 0)
