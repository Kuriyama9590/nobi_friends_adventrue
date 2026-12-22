extends SceneTree
## 生活入口按回车进出各店。隔离桌面以 -- --photos 另存内外实机画面。
const Shops=preload("res://snow_street/shop_plan.gd")
const OUT="res://builds/verify/north-window/craft-"
var app
var failed:=0
var checks:=0
var photos:=false
var sheet:=Image.create(1440,2025,false,Image.FORMAT_RGB8)
func _initialize()->void:run.call_deferred()

func ok(value:bool,label:String)->void:
	checks+=1
	if not value:
		print("FAIL ",label)
		failed+=1

func arrive(zone:int,label:String)->void:
	for k in 1800:
		app.sim.update(.05,Vector2.ZERO,true)
		if app.sim.people.all(func(a):return a.tasks.is_empty()):break
	for a in app.sim.people:
		ok(a.zone==zone and a.tasks.is_empty() and app.sim.nav.allows(zone,a.p),label+" "+str(a.zone)+" "+str(a.p))
	app._update_view()
	ok(app.art.stores.visible==(zone>=6) and app.district.visible==(zone==0),label+" 隔离")
	if zone>=6:ok(app.art.current_room.name=="Room%d"%zone,label+" 楼层")

func enter()->void:
	var event:=InputEventKey.new()
	event.keycode=KEY_ENTER
	event.pressed=true
	app._unhandled_input(event)
	event.pressed=false
	app._unhandled_input(event)

func snap(i:int)->void:
	for f in 2:await process_frame
	await RenderingServer.frame_post_draw
	var pic:Image=root.get_texture().get_image()
	ok(pic.save_png(OUT+str(i)+".png")==OK,"截图")
	pic.resize(360,225,Image.INTERPOLATE_LANCZOS)
	pic.convert(Image.FORMAT_RGB8)
	sheet.blit_rect(pic,Rect2i(0,0,360,225),Vector2i(i%4*360,floori(i/4.)*225))

func run()->void:
	photos="--photos" in OS.get_cmdline_user_args()
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	app.sim.minutes=1187.
	app.clock=4.78
	app.tick(0.)
	var sim=app.sim
	for z in range(6,29):
		var p:=Shops.street(z)
		var label:String=sim.AREAS[z]
		for j in 5:
			sim.clear(j)
			sim.people[j].zone=0
			sim.people[j].p=sim.position_for(0,p,j)
		ok(sim.nav.allows(0,p) and Shops.nearby(p)==z,label+" 门位 "+str(p))
		app._update_view()
		enter()
		arrive(z,label+" 进门")
		if photos:await snap(z-6)
		ok(sim.save_at("user://shop-test.cfg") and sim.read_at("user://shop-test.cfg"),label+" 读档")
		if z==24:
			app.ui.shop="便利店"
			var money:int=sim.bag.money
			app.ui.purchase("牛奶")
			arrive(24,"店内结账")
			ok(sim.bag.money<money,"购物扣款")
		if z==19:
			sim.order(z,Shops.STAIRS,"去楼梯")
			arrive(z,label+" 楼梯口")
			enter()
			arrive(29,"二楼")
			if photos:await snap(23)
			ok(sim.save_at("user://shop-test.cfg") and sim.read_at("user://shop-test.cfg"),"二楼读档")
			enter()
			arrive(19,"下楼")
		else:
			sim.order(z,Vector2(5.84,1.92),"绕过柜台")
			arrive(z,label+" 里面")
			ok(sim.actor().p.distance_to(Vector2(5.84,1.92))<.02,label+" 后排")
		enter()
		arrive(0,label+" 出门")
		ok(sim.actor().p.distance_to(p)<.02,label+" 原门")
	for z in range(6,30):
		var start:=Vector2(10,22.75)
		ok(not sim.nav.solve(0,start,Shops.street(z)).is_empty(),sim.AREAS[z]+" 街路")
		if z in [6,19,20,24,26,29]:
			app.ui.visit_shop(z)
			arrive(z,"跨店 "+sim.AREAS[z])
	if photos:
		for a in sim.people:a.zone=0
		for a in sim.people:a.p=Vector2(10,22.75)
		app._update_view()
		var i:=24
		for shot in [
			[-29,7,25,-34,3,36],[-67,3,-22,-61,2,-30],[-31,5,3,-36,2,10],
			[-23,10,-8,-12,1,-12],[44,10,-38,46,1,-29],[56,6,33,51,1,41],
			[-44,7,50,-35,2,45],[-18,2.4,-42,-18,1.43,-47.6],[-1,2.7,-39,-1,1.5,-46.5],
			[20,6,-39,21,3.8,-47],[26,10,-44,20,5,-51],[-49,2.7,-22,-54,1.9,-23]]:
			app.camera.position=Vector3(shot[0],shot[1],shot[2])
			app.camera.look_at(Vector3(shot[3],shot[4],shot[5]))
			await snap(i)
			i+=1
		sheet.save_png(OUT+"sheet.png")
	print("Shop checks ",checks," failures ",failed)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
