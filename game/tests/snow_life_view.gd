extends SceneTree
## 由 tools/build_snow_street.ps1 -Life 在隔离桌面运行。
var app
var output:="res://builds/verify/north-window/life-"
var sheet:=Image.create(1280,2000,false,Image.FORMAT_RGBA8)
var ix:=0

func _initialize()->void:run.call_deferred()
func photo(s:String):
	await create_timer(.32).timeout
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.save_png(output+s+".png")!=OK:
		quit(2)
		return
	img.resize(320,200,Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	sheet.blit_rect(img,Rect2i(0,0,320,200),Vector2i(ix%4*320,floori(ix/4.)*200))
	ix+=1
	print(s," ",app.sim.at(app.sim.selected))

func backdrop(place:String):
	app.ui.show_page("")
	app.reset_camera()
	app.sim.cancel()
	var data:Array=app.sim.Plan.PLACES[place]
	for i in 5:
		var a:Dictionary=app.sim.people[i]
		a.zone=data[0]
		a.p=app.sim.position_for(a.zone,Vector2(data[1],data[2]),i)
		a.face=0.
		a.busy=""

func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	await photo("start")
	for tab in app.ui.PAGES:
		app.ui.show_page(tab)
		await photo(tab)
	app.ui.show_page("衣橱")
	app.set_hero(2)
	await photo("Bibi")
	app.ui.show_page("")
	app.set_hero(0)
	for place in ["便利店","商店街","客厅","厨房","玄关","卧室","浴室","游戏室","后院"]:
		backdrop(place)
		await photo(place)
	backdrop("温泉")
	app.ui.bath(true)
	await photo("泡汤")
	backdrop("浴室")
	app.ui.bath(false)
	await photo("双人")
	backdrop("客厅")
	app.ui.hide()
	app.sim.story=6.
	await photo("圣诞")
	app.sim.story=0.
	backdrop("厨房")
	app.bird=true
	await photo("一楼")
	backdrop("卧室")
	app.bird=true
	await photo("二楼")
	backdrop("客厅")
	app.ui.show()
	app.ui.open_mail("心愿")
	await photo("约定")
	app.ui.section("委托")
	await photo("街坊来信")
	app.ui.section("家居")
	await photo("冬日小铺")
	app.sim.bag.money=300
	app.sim.days.buy(app.sim,"globe")
	app.sim.days.buy(app.sim,"lamps")
	app.sim.days.buy(app.sim,"tea")
	app.ui.rebuild()
	await photo("布置")
	app.ui.show_page("衣橱")
	app.set_hero(2)
	app.ui.try_on(8)
	await photo("试穿")
	app.ui.confirm_look("mint")
	await photo("薄荷")
	app.ui.show_page("")
	app.set_hero(0)
	app.ui.hide()
	for key in ["globe","lamps","tea"]:
		app.sim.days.use(app.sim,key)
		await photo(key)
	app.sim.days.using=""
	app.sim.bag.buy(0,"热可可")
	app.sim.days.serve(app.sim,0)
	app.sim.days.reunion(app.sim)
	app.sim.story=10.
	await photo("团聚")
	app.ui.show()
	app.take_photo()
	await create_timer(.35).timeout
	if app.sim.days.photos.size()!=1:
		quit(4)
		return
	app.sim.story=0.
	app.ui.open_mail("留影")
	await photo("留影")
	app.ui.show_page("")
	app.ui.hide()
	app.sim.bag.cook(0,"胡萝卜浓汤")
	app.sim.days.reunion(app.sim)
	app.sim.story=9.
	await photo("分汤")
	app.sim.story=0.
	app.ui.show()
	backdrop("听雪亭")
	for i in range(1,5):
		app.sim.people[i].zone=1
		app.sim.people[i].p=app.sim.PARTY[i]
	var job=app.sim.days.ledger.offers()[0]
	app.sim.days.accept(app.sim,job.token)
	await photo("扫雪")
	app.sim.actor().remaining=.03
	await photo("回信")
	app.ui.open_mail("朋友")
	app.ui.invite_guest(job.who)
	await photo("朋友")
	app.ui.show_page("")
	app.ui.hide()
	backdrop("客厅")
	for j in 5:app.sim.people[j].p=app.sim.PARTY[j]
	if not app.sim.bag.cook(0,"胡萝卜浓汤"):
		for ingredient in ["胡萝卜","胡萝卜","牛奶"]:app.sim.bag.buy(0,ingredient)
		app.sim.bag.cook(0,"胡萝卜浓汤")
	app.sim.days.reunion(app.sim)
	if not app.sim.days.treats.has(job.who):quit(5);return
	app.sim.story=8.
	app.ui.show()
	await photo("做客")
	app.ui.hide()
	if sheet.save_png(output+"views.png")!=OK:
		quit(3)
		return
	# 最远俯视复查楼层边缘，确保相机超出墙界时看不到邻屋或街道。
	app.sim.story=0.
	for key in ["客厅","游戏室"]:
		backdrop(key)
		app.sim.actor().p=Vector2(9.5,7.) if key=="客厅" else Vector2(11.,7.)
		app.bird=true
		app.distance=13.4
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(output+"整层"+key+".png")!=OK:
			quit(4)
			return
	print("Life views saved")
	quit()
