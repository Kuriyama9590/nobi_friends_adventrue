extends SceneTree
## 生活入口按回车进出各店。隔离桌面以 -- --photos 另存内外实机画面。
## 12 月 23 日新版布局：6..28 共 23 个门面，仅 22 间有室内；19 灯下大排档取消室内与二楼
## （房号 29 只在识别旧档时出现），街面保留开敞灶台与原外景，另设室外五席：原地 F 点单、G 露天入座。
## 商品按店、座位和能否享用三重判定：柜台随 shop_plan.LAYOUT 逐店变化，堂食分享只认 SERVED 清单。
## 场景烘焙未完成时（缺 Room6/Clerk/Sleeves 即旧场景）画面依赖项记 PEND，不计失败；实拍由主会话执行。
## 12 月 23 日实拍修正：--photos 启动即建 shops/ 目录，原图与拼图落盘都检查返回值（拼图裁去空白整行）；
## 机位时间经 set_time 走 life.gd 快进追时路径（dusk/flurries 重置吸附），打烊/营业各机位昼夜与实拍一致。
## 语法自测：--headless --audio-driver Dummy --check-only --script res://tests/snow_shops.gd
const Shops=preload("res://snow_street/shop_plan.gd")
const Catalog=preload("res://snow_street/shop_catalog.gd")
const Sim=preload("res://snow_street/life_state.gd")
const DIR="res://builds/verify/shop-frame23/"
const OUT=DIR+"shops/"
var app
var failed:=0
var checks:=0
var pends:=0
var photos:=false
var sheet:Image
var sheet_cells:={}
var shot:=0
func _initialize()->void:run.call_deferred()

func ok(value:bool,label:String)->void:
	checks+=1
	if not value:
		print("FAIL ",label)
		failed+=1

func pend(label:String)->void:
	pends+=1
	print("PEND ",label)

func arrive(zone:int,label:String)->void:
	for k in 1800:
		app.sim.update(.05,Vector2.ZERO,true)
		if app.sim.people.all(func(a):return a.tasks.is_empty()):break
	for a in app.sim.people:
		ok(a.zone==zone and a.tasks.is_empty() and app.sim.nav.allows(zone,a.p),label+" "+str(a.zone)+" "+str(a.p))
	app._update_view()
	ok(app.art.stores.visible==(zone>=Shops.FIRST) and app.district.visible==(zone==0),label+" 隔离")
	if zone>=Shops.FIRST and Shops.interior(zone):
		ok(app.art.current_room!=null and app.art.current_room.name=="Room%d"%zone,label+" 楼层")

func press(keycode:int)->void:
	var event:=InputEventKey.new()
	event.keycode=keycode
	event.pressed=true
	app._unhandled_input(event)
	event.pressed=false
	app._unhandled_input(event)

func enter()->void:press(KEY_ENTER)

## G 入座或起身：真实按键 → 循环模拟到队伍无任务 → 复位镜头与界面。
func sit()->void:
	press(KEY_G)
	for k in 1800:
		app.sim.update(.05,Vector2.ZERO,true)
		if app.sim.people.all(func(a):return a.tasks.is_empty()):break
	app._update_view()
	app.ui.render()

func seat_ok(zone:int,label:String)->void:
	var sim=app.sim
	ok(app.art.table_zone==zone and app.art.diners.has(sim.selected),label+" 入座")
	for i in 5:
		var a:Dictionary=sim.people[i]
		ok(a.zone==zone and a.tasks.is_empty() and a.p.distance_to(Shops.aisle(zone,i))<.02 and sim.nav.allows(zone,a.p),label+" 席位"+str(i))

func chips()->Array:
	var names:=[]
	for c in app.ui.orders.filters.get_children():
		if c is Button:names.append(c.text)
	return names

func snap(i:int)->void:
	if not photos:return
	for f in 2:await process_frame
	await RenderingServer.frame_post_draw
	var pic:Image=root.get_texture().get_image()
	ok(pic.save_png(OUT+str(i)+".png")==OK,"截图 "+str(i))
	pic.resize(360,225,Image.INTERPOLATE_LANCZOS)
	pic.convert(Image.FORMAT_RGB8)
	sheet.blit_rect(pic,Rect2i(0,0,360,225),Vector2i(i%4*360,floori(i/4.)*225))
	sheet_cells[i]=true

## 机位时间准备：硬设 minutes 后按 life.gd 快进追时路径重置 dusk/flurries（<0 时直接吸附目标），
## 避免 _update_view(dt=0) 沿用上一机位的黄昏；只动测试侧状态，不改生产代码。
func set_time(minutes:float)->void:
	app.sim.minutes=minutes
	app.dusk=-1.
	app.flurries=-1.
	app._update_view()
	var target:float=1.-smoothstep(308.,402.,minutes)+smoothstep(1070.,1170.,minutes)
	ok(absf(app.dusk-target)<.001,"机位时间 %.0f → dusk %.3f 吸附 %.3f"%[minutes,app.dusk,target])

## 拼图落盘：只保留拍到的整行（无空白整行，行内列位不变），并检查保存返回值。
func save_sheet(path:String)->void:
	if not photos or sheet==null:return
	var rows:=[]
	for idx in sheet_cells:
		var r:int=floori(idx/4.)
		if not rows.has(r):rows.append(r)
	rows.sort()
	if rows.is_empty():
		pend("拼图无已拍格，未保存 "+path)
		return
	var keep:=Image.create(sheet.get_width(),rows.size()*225,false,Image.FORMAT_RGB8)
	for j in rows.size():
		keep.blit_rect(sheet,Rect2i(0,rows[j]*225,sheet.get_width(),225),Vector2i(0,j*225))
	ok(keep.save_png(path)==OK,"拼图保存 "+path)

## 新版规则账目：房号、餐桌、货单与SERVED、门位与提示的静态约束。
func plan_probes(sim)->void:
	print("== 新布局账目 ==")
	ok(Sim.AREAS.size()==29,"区域表 29 项")
	ok(Shops.LAYOUT.size()==23 and Shops.LAYOUT[13][0]==19 and Shops.LAYOUT[13][1]==0 and Shops.LAYOUT[13][2]==0,"19 无柜台无桌")
	var table_shops:={}
	for z in range(6,29):
		ok(Shops.LAYOUT[z-6][0]==z,"LAYOUT 序号 "+str(z))
		ok(Shops.interior(z)==(z!=Shops.DINER),"interior "+str(z))
		ok(Shops.has_table(z)==(z==Shops.DINER or Shops.LAYOUT[z-6][2]>0),"has_table "+str(z))
		ok(Catalog.SERVED.has(Shops.cashier(z))==Shops.has_table(z),"SERVED 与餐桌一致 "+str(z))
		if Shops.interior(z) and Shops.LAYOUT[z-6][2]>0:table_shops[z]=true
	ok(table_shops.size()==8,"八间店内餐桌店（实%d）"%table_shops.size())
	ok(Catalog.SERVED.size()==9,"堂食九处（八店加大排档）")
	for z in table_shops:
		for item in Catalog.SERVED[Shops.cashier(z)]:
			ok(Catalog.sells(Shops.cashier(z),item),"SERVED 商品应有售 "+str(z)+" "+item)
			ok(Catalog.is_food(item),"SERVED 应为可食物 "+item)
	ok(not Shops.interior(19) and not Shops.interior(29),"19/29 无室内")
	ok(Shops.cashier(19)=="灯下大排档" and Shops.cashier(29)=="","19 有摊主 29 无收银")
	ok(Shops.street(29)==Shops.street(19),"29 门位随 19")
	ok(not sim.nav.allows(19,Shops.DOOR) and not sim.nav.allows(29,Vector2(5.77,5.86)),"19/29 不可站立")
	ok(Shops.next_zone(0,19)==0 and Shops.next_zone(0,29)==0 and Shops.next_zone(19,0)==0,"跨区首跳不进 19/29")
	ok(Shops.nearby(Shops.TERRACE)==Shops.DINER and Shops.nearby(Shops.TERRACE+Vector2(3.5,0))==-1,"大排档触发盒")
	ok(Shops.action(0,Shops.street(19))=="灯下大排档    ·    F 点单","19 门面提示")
	ok(Shops.action(19,Shops.DOOR)=="" and Shops.action(29,Shops.DOOR)=="","19/29 无出入店提示")
	for z in range(6,29):
		if z==Shops.DINER:continue
		ok(Shops.action(0,Shops.street(z))=="Enter 进 "+Shops.NAMES[z-6],"门面提示 "+str(z))
	ok(Catalog.hours("灯下大排档")[0]==10 and Catalog.hours("灯下大排档")[1]==23,"大排档 10-23 营业")
	ok(not Catalog.is_food("花束"),"花束不可食用")
	ok(not Catalog.can_serve("田野集","鹿角奶茶") and not Catalog.SERVED.has("田野集"),"菜店不解锁堂食")
	ok(Catalog.can_serve("灯下大排档","热可可") and not Catalog.can_serve("灯下大排档","牛奶"),"按店判定能否享用")

## 场景就绪探针：缺 Room6/Clerk/Sleeves 即旧烘焙，画面依赖项转 PEND。
func scene_probes()->void:
	var rooms_present:=0
	var has_old:=false
	for r in app.art.stores.get_children():
		rooms_present+=1
		if r.name in ["Room19","Room29"]:has_old=true
	var scene_new:bool=app.art.shift.prepared
	print("SCENE clerk-sleeves=%s rooms=%d"%["是" if scene_new else "否",rooms_present])
	if scene_new:
		ok(not has_old,"新烘焙移除 Room19/Room29")
	else:
		pend("旧场景（无 Room6/Clerk/Sleeves）：Room19/Room29 移除与店员画面待新烘焙复测")

func place(sim,p:Vector2)->void:
	for j in 5:
		sim.clear(j)
		sim.people[j].zone=0
		sim.people[j].p=sim.position_for(0,p,j)

## 灯下大排档 19：Enter 不进屋、F 街面点单、G 露天五席、打烊收座、存读档。
func diner(sim,p:Vector2,label:String)->void:
	ok(sim.open("灯下大排档"),label+" 营业时段")
	enter()
	arrive(0,label+" 不进屋")
	ok(not app.art.stores.visible and app.district.visible,label+" 街面保留")
	app.interact()
	ok(app.ui.page=="采买" and app.ui.shop=="灯下大排档",label+" 街面点单")
	ok(chips().has("露天五席"),label+" 露天五席入口")
	var m0:int=sim.bag.money
	app.ui.purchase("热可可")
	ok(sim.bag.money==m0-5 and sim.bag.items(0).has("热可可"),label+" 摊位即买即得")
	app.ui.purchase("花束")
	ok(sim.bag.money==m0-5,label+" 摊位不卖花束")
	app.ui.show_page("")
	app.ui.render()
	sit()
	seat_ok(0,label+" 露天")
	ok(sim.save_at(DIR+"diner-terrace.cfg") and sim.read_at(DIR+"diner-terrace.cfg"),label+" 露天席读档")
	sit()
	ok(app.art.table_zone==-1 and app.art.diners.is_empty(),label+" 起身")
	set_time(1385.)
	app.interact()
	ok(app.ui.page=="采买" and app.ui.shop=="灯下大排档",label+" 打烊仍可看单")
	app.ui.purchase("热可可")
	ok(sim.bag.money==m0-5 and sim.actor().tasks.is_empty(),label+" 打烊不扣款")
	app.ui.show_page("")
	press(KEY_G)
	for k in 60:sim.update(.05,Vector2.ZERO,true)
	ok(app.art.table_zone==-1 and sim.message=="打烊啦，明天再来吧。",label+" 打烊不留座")
	set_time(1187.)
	if photos:
		sit()
		app._update_view()
		await snap(22)
		sit()
		app.camera.position=Vector3(p.x+1.6,2.9,p.y+3.4)
		app.camera.look_at(Vector3(p.x,1.3,p.y))
		await snap(23)

## 雪灯便利店 24：柜台逐笔扣款、旧店名/别店货/余额不足反例、入座分享正反例。
func store24(sim,p:Vector2,label:String)->void:
	app.interact()
	ok(app.ui.page=="采买" and app.ui.shop=="雪灯便利店",label+" 店内货单")
	var m0:int=sim.bag.money
	app.ui.purchase("牛奶")
	arrive(24,label+" 结账牛奶")
	ok(sim.bag.money==m0-4 and sim.bag.items(0).has("牛奶"),label+" 柜台扣款")
	app.ui.purchase("牛奶","便利店")
	ok(sim.bag.money==m0-4,label+" 旧店名不通用")
	app.ui.purchase("木柄雨伞")
	ok(sim.bag.money==m0-4,label+" 本店不卖")
	var had:int=sim.bag.money
	sim.bag.money=2
	app.ui.purchase("牛奶")
	ok(sim.bag.money==2 and int(sim.bag.items(0).get("牛奶",0))==1,label+" 余额不足不扣")
	sim.bag.money=had
	app.ui.purchase("热可可")
	arrive(24,label+" 结账热可可")
	ok(sim.bag.money==m0-9 and sim.bag.items(0).has("热可可"),label+" 第二笔扣款")
	var paid:int=sim.bag.money
	app.ui.show_page("")
	app.ui.render()
	sit()
	seat_ok(24,label)
	app.interact()
	ok(app.ui.page=="采买" and app.ui.shop=="雪灯便利店",label+" 席间点单")
	var before:int=int(sim.bag.items(0).get("热可可",0))
	app.ui.share("热可可")
	ok(int(sim.bag.items(0).get("热可可",0))==before-1 and app.art.meal.since>=0. and sim.bag.money==paid,label+" 一起享用")
	app.interact()
	ok(app.ui.page=="采买",label+" 席间再次看单")
	app.ui.share("牛奶")
	ok(int(sim.bag.items(0).get("牛奶",0))==1,label+" 非本店单不分享")
	sit()
	ok(app.art.table_zone==-1 and app.art.diners.is_empty(),label+" 起身")
	app.ui.show_page("")
	app.ui.render()
	enter()
	arrive(0,label+" 出门")
	ok(sim.actor().p.distance_to(p)<.02,label+" 原门")

func door_loop(sim)->void:
	print("== 门面巡查与进出 ==")
	for z in range(6,29):
		var p:=Shops.street(z)
		var label:String=sim.AREAS[z]
		place(sim,p)
		ok(sim.nav.allows(0,p) and Shops.nearby(p)==z,label+" 门位 "+str(p))
		app._update_view()
		if z==Shops.DINER:
			await diner(sim,p,label)
			continue
		if not app.art.stores.has_node("Room%d"%z):
			pend(label+" Room%d 未烘焙，进出暂缓"%z)
			continue
		enter()
		arrive(z,label+" 进门")
		if photos:
			await snap(shot)
			shot+=1
		ok(sim.save_at(DIR+"shop-frame.cfg") and sim.read_at(DIR+"shop-frame.cfg"),label+" 读档")
		if z==6:
			press(KEY_G)
			for k in 60:sim.update(.05,Vector2.ZERO,true)
			ok(app.art.table_zone==-1 and app.art.diners.is_empty() and sim.message=="这里可以挑好带走。",label+" 无桌不设座")
		if z==24:
			await store24(sim,p,label)
			continue
		var x:float=Shops.counter_x(z)
		var hall:Vector2=Vector2(x+(-2.7 if x>6. else 2.7),2.65)
		var goal:Vector2=sim.nav.point(z,hall,3.3)
		if goal==Vector2.INF:goal=Shops.checkout(z)
		sim.order(z,goal,"绕过柜台")
		arrive(z,label+" 里面")
		ok(sim.actor().p.distance_to(goal)<.02,label+" 后排")
		enter()
		arrive(0,label+" 出门")
		ok(sim.actor().p.distance_to(p)<.02,label+" 原门")

func cross_store(sim)->void:
	print("== 跨店与街路 ==")
	var start:=Vector2(10,22.75)
	for z in range(6,30):
		var name:String=sim.AREAS[z] if z<sim.AREAS.size() else "灯下大排档二楼"
		ok(not sim.nav.solve(0,start,Shops.street(z)).is_empty(),name+" 街路")
	for z in [6,19,20,24,26,29]:
		var zone_before:int=sim.actor().zone
		app.ui.visit_shop(z)
		if z==Shops.UPSTAIRS:
			ok(sim.actor().tasks.is_empty() and sim.actor().zone==zone_before,"跨店 29 无入口")
		elif z==Shops.DINER:
			arrive(0,"跨店 "+sim.AREAS[z])
			ok(sim.actor().p.distance_to(Shops.street(z))<.02,"跨店 19 落在街面摊位")
		else:
			arrive(z,"跨店 "+sim.AREAS[z])

func closing(sim)->void:
	print("== 打烊反例 ==")
	var p:=Shops.street(6)
	place(sim,p)
	set_time(1245.)
	ok(not sim.open("小椿花舍"),"花舍已打烊")
	var m0:int=sim.bag.money
	app.interact()
	ok(app.ui.page=="采买" and app.ui.shop=="小椿花舍","打烊仍开本店货单")
	app.ui.purchase("花束")
	ok(sim.bag.money==m0 and sim.actor().tasks.is_empty(),"打烊不扣款不排队")
	app.ui.show_page("")
	app.ui.render()
	set_time(1187.)

func task(z:int,goal:Vector2,label:String,kind:="",item:String="",duration:float=0.)->Dictionary:
	return {"z":z,"goal":goal,"label":label,"kind":kind,"item":item,"duration":duration}

func person(sim,over:Dictionary)->Dictionary:
	var a:Dictionary=sim.people[0].duplicate(true)
	for k in over:a[k]=over[k]
	return a

## 手写存档样本（version=1 无 days；version=2 带全新 days；extra 可放 shop_plan）。
func write_save(sim,path:String,version:int,people:Array,extra:Dictionary={}) ->String:
	var cfg:=ConfigFile.new()
	cfg.set_value("life","version",version)
	if version!=1:cfg.set_value("life","days",Sim.Days.new().save())
	cfg.set_value("life","month",12)
	cfg.set_value("life","year",2026)
	cfg.set_value("life","teams",[[0,1,2,3,4]])
	cfg.set_value("life","saved_teams",[])
	cfg.set_value("life","selected",0)
	cfg.set_value("life","people",people)
	cfg.set_value("life","minutes",1187.)
	cfg.set_value("life","date",24)
	cfg.set_value("life","time",0.)
	cfg.set_value("life","done",{})
	cfg.set_value("life","book",[])
	cfg.set_value("life","tree_on",true)
	cfg.set_value("life","dirt",true)
	cfg.set_value("life","dirty_dishes",0)
	cfg.set_value("life","story_seen",false)
	cfg.set_value("life","greetings",0)
	cfg.set_value("life","meeting",false)
	cfg.set_value("life","story",0.)
	cfg.set_value("life","bag",sim.bag.dump())
	for k in extra:cfg.set_value("life",k,extra[k])
	var full:=DIR+path
	ok(cfg.save(full)==OK,"样本写入 "+path)
	return full

## 29 只识别旧档：v1 迁到街面摊位，新版含 29 拒收。逐字段深覆盖见 snow_shop_legacy.gd。
func legacy(sim)->void:
	print("== 29 只识别旧档 ==")
	var v1:=write_save(sim,"legacy-29.cfg",1,[
		person(sim,{"p":Vector2(5.77,5.86),"zone":29,"tasks":[]}),
		person(sim,{"p":Vector2(1.32,5.63),"zone":19,"tasks":[task(29,Vector2(5.77,5.86),"歇一会儿","日常","",3.)]}),
		person(sim,{}),person(sim,{}),person(sim,{})])
	var probe:Sim=Sim.new(app.district.get_meta("paths"))
	var loaded:bool=probe.read_at(v1)
	ok(loaded,"v1 旧档 19/29 可识别")
	if loaded:
		ok(probe.people[0].zone==0 and probe.people[0].p.distance_to(Shops.street(19))<.02,"29 住客迁到摊前")
		var t:Dictionary=probe.people[1].tasks[0]
		ok(probe.people[1].zone==0 and t.z==0 and probe.nav.street.allows(t.goal),"19 任务迁到街面")
		ok(t.label=="歇一会儿" and t.kind=="日常","无关任务保留")
	var v2:=write_save(sim,"new-29.cfg",2,[
		person(sim,{"p":Vector2(5.77,5.86),"zone":29,"tasks":[]}),
		person(sim,{}),person(sim,{}),person(sim,{}),person(sim,{})],{"shop_plan":1})
	var money0:int=probe.bag.money
	ok(not probe.read_at(v2),"新档含 29 应拒收")
	ok(probe.bag.money==money0,"拒收不改余额")

func run()->void:
	photos="--photos" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if photos:
		# 先建 shops/ 子目录再拍照：新机缺目录曾让 24 张截图与拼图全部落盘失败。
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
		sheet=Image.create(1440,2025,false,Image.FORMAT_RGB8)
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	app.sim.minutes=1187.
	app.clock=4.78
	app.tick(0.)
	var sim=app.sim
	scene_probes()
	plan_probes(sim)
	await door_loop(sim)
	cross_store(sim)
	closing(sim)
	legacy(sim)
	save_sheet(OUT+"sheet.png")
	print("Shop checks ",checks," failures ",failed," pend ",pends)
	app.queue_free()
	await process_frame
	quit(1 if failed else 0)
