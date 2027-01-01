extends "res://tests/snow_kitchen_relay.gd"
## 四次独立进程。第二段用隔离桌面的真实快门，其余三段无头。
var day_slot:="user://nc044.daily.cfg"

func evidence()->Dictionary:
	var people:=[]
	for a in sim.people:
		people.append([a.zone,a.p,a.tasks.duplicate(true)])
	return {"people":people,"teams":sim.teams.duplicate(true),"selected":sim.selected,
		"money":sim.bag.money,"bag":sim.bag.dump(),"kitchen":sim.days.kitchen.save(),
		"photos":sim.days.photos.duplicate(true),"diary":sim.days.diary.save(),"stamps":sim.days.stamps,
		"exchange":sim.days.river.exchange.save()}

func audit(tag:String)->void:
	var info:=evidence()
	print("ROUTE ",tag," time=",sim.clock_text()," people=",info.people," teams=",info.teams,
		" selected=",sim.selected," money=",info.money," stock=",["胡萝卜","牛奶","鸡蛋"].map(func(s):return sim.bag.kitchen_stock(0,s)),
		" packs=",sim.days.kitchen.packs," photos=",info.photos," exchange=",info.exchange)

func save_phase(tag:String)->bool:
	var expected:=evidence()
	game._notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game._notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	if not check(game.autosave.error.is_empty() and game.autosave.auto_paths.any(func(p):return FileAccess.file_exists(p)),"挂起写盘",game.autosave.error):return false
	if not check(expected==evidence(),"挂起不吞任务或改变账目"):return false
	var f:=FileAccess.open("user://"+tag+".proof",FileAccess.WRITE)
	f.store_var(expected)
	f.close()
	audit(tag)
	return true

func load_phase(tag:String)->bool:
	game.load_game()
	if not check(game.autosave.loaded in game.autosave.auto_paths,"重进确实读自动档",game.autosave.loaded):return false
	var f:=FileAccess.open("user://"+tag+".proof",FileAccess.READ)
	if not check(f!=null,"有上一进程凭据"):return false
	var prior:Dictionary=f.get_var()
	f.close()
	var actual:=evidence()
	if not check(actual.teams==[[0,1,2,3,4]] and actual.selected==0,"原五人队与领队未变"):return false
	if tag!="packed":
		if not check(actual.photos.size()==1,"读回仍只有一张原片"):return false
		var pic:Dictionary=actual.photos[0]
		var path:String=game.photo_path(pic.id)
		if not check(FileAccess.file_exists(path) and FileAccess.get_sha256(path)==pic.get("image_sha256","") and not Image.load_from_file(path).is_empty(),"原片可读且逐字节符合档内摘要"):return false
	for k in prior:
		if k=="people":
			for i in 5:
				var a:Array=prior.people[i]
				var b:Array=actual.people[i]
				check(a[0]==b[0] and a[1].distance_to(b[1])<.0001 and a[2]==b[2],"重进位置和任务 "+str(i),[a,b])
		else:check(prior[k]==actual[k],"核账 "+k,[prior[k],actual[k]])
	audit("loaded-"+tag)
	return failed==0

func go(place:String,dispatch:=true)->bool:
	if dispatch:ui.travel(place)
	if not check(sim.people.all(func(a):return not a.tasks.is_empty()),"五人各有行程 "+place,tasks_snapshot()):return false
	var moved:={}
	for frame in 3900:
		game.tick(.06)
		sim.update(.06,Vector2.ZERO,true)
		for i in 5:
			if sim.people[i].moving:moved[i]=true
		if sim.people.all(func(a):return a.tasks.is_empty() and not a.moving):break
	for i in 6:game._play_frame(.04)
	await stage_view()
	print("HUD ",ui.phone," ",ui.touch.first.text," ",ui.touch.first.is_visible_in_tree()," ",point_of(ui.touch.first))
	audit(place)
	return check(moved.size()==5 and game.near_name==place and sim.people.all(func(a):return a.tasks.is_empty() and a.zone==sim.actor().zone),"步行到 "+place,[moved,game.near_name])

func prepare_food()->bool:
	game.tale.begin_daily()
	game.welcome.setup(game,true)
	game.stats.endpoint=""
	if not game.welcome.active:game.welcome.open(true)
	game.welcome.panel.opt.button_pressed=false
	game.welcome.panel.enter.pressed.emit()
	if not check(sim.days.daily_home() and not game.stats.allowed and not game.welcome.active,"离线登记"):return false
	for a in sim.people:a.auto=false
	game.autosave.bind(day_slot,true)
	game.autosave.begin(game,true)
	if not check(sim.bag.receive_parcel({"鸡蛋":1}),"开局补一枚鸡蛋"):return false
	var original:Dictionary=sim.bag.dump()
	if not await go("冰箱") or not await click_control(ui.touch.first,"看冰箱"):return false
	for action in ["邀 Bobo 一起挑","胡萝卜","牛奶","选这道    ·    胡萝卜浓汤"]:
		if not await tap_prefix(action):return false
	if not check(km.pending and km.draft==R.recipe("胡萝卜浓汤") and original==sim.bag.dump(),"备菜草稿未扣料"):return false
	if not await tap_prefix("去厨房") or not await go("厨房",false):return false
	if not await click_control(ui.touch.first,"灶台"):return false
	if km.screen=="首页" and not await tap_prefix("继续上次配方"):return false
	if not check(km.screen=="料理台" and km.draft==R.recipe("胡萝卜浓汤"),"原配方回灶台"):return false
	return await relay_meal(original)

func relay_meal(original:Dictionary)->bool:
	for action in ["一起动手","切好配菜","沿锅边搅拌","和伙伴接力","和 Bobo 接力"]:
		if not await tap_exact(action):return false
	if not await _paired() or not await tap_exact("换我接碗"):return false
	if not await scroll_to(board,"交接"):return false
	await _press(board.DEST)
	await _advance(.18)
	if not check(board.step==Relay.Step.PASSING and not board.scoop,"交换分工后起勺"):return false
	var at:float=board.elapsed
	sim.pace=0.
	await settle(9)
	if not check(at==board.elapsed and sim.bag.dump()==original,"暂停不推进、不扣料"):return false
	sim.pace=1.
	await _advance(.68)
	await _press(board.DEST)
	if not check(board.step==Relay.Step.HELD and sim.bag.dump()==original,"接稳仍未扣料"):return false
	if not await tap_prefix("确认出锅"):return false
	var k=sim.days.kitchen
	if not check(k.entries.size()==1 and k.entries[0].chef==0 and k.entries[0].helper==1 and k.entries[0].relay.ladle==1,"Bobo 舀，Nobi 接，出锅一次"):return false
	if not await tap_exact("便当与留饭"):return false
	if not await tap_prefix("装好"):return false
	if not check(k.packs.size()==1 and k.packs[0].who==0 and k.packs[0].id==0 and k.packs[0].slot==0,"接力成品入主格",k.packs):return false
	ui.show_page("")
	if not check(k.cook(sim,R.recipe("煎蛋"))==1 and k.pack(sim,1,1,"兔耳盒",0),"余下鸡蛋实做装进 Bobo 便当",k.error):return false
	if not check(["胡萝卜","牛奶","鸡蛋"].all(func(s):return sim.bag.kitchen_stock(0,s)==0) and sim.bag.money==150,"三样刚好用完"):return false
	audit("packed")
	ui.travel("观景窗")
	for i in 20:game._play_frame(.06)
	if not check(sim.people.all(func(a):return not a.tasks.is_empty()),"途中五条行程未结束"):return false
	return save_phase("packed")

func machine(key:int)->bool:
	var m=game.arcade
	for rect:Rect2 in m.buttons:
		if m.buttons[rect]!=key:continue
		var pos:Vector2=m.get_global_transform_with_canvas()*rect.get_center()
		send_pointer(pos,true,3)
		await settle(2)
		var pressed:bool=m.scenic_press_key==key and m.scenic_touch_id==3
		send_pointer(pos,false,3)
		await settle(8)
		return check(pressed,"场景按键 "+str(key))
	return check(false,"未找到机台按键 "+str(key))

func window_route()->bool:
	if not await load_phase("packed") or not await go("观景窗",false):return false
	if not check(not game.arcade.active and sim.days.photos.is_empty(),"路过不吸附"):return false
	if not await click_control(ui.touch.first,"进入观景窗"):return false
	if not check(game.arcade.active and game.arcade.station=="观景窗" and game.photo_subjects()==0,"风景机位"):return false
	await settle(12)
	if not await machine(KEY_SPACE):return false
	if not check(not game.snapping and sim.days.photos.size()==1,"快门只冲印一张",sim.days.photos):return false
	var id:String=sim.days.photos[0].id
	var png:String=game.photo_path(id)
	var page:Dictionary=sim.days.diary.pages[Diary.day(sim)]
	if not check(FileAccess.file_exists(png) and not Image.load_from_file(png).is_empty() and page.photos.count(id)==1 and page.framed.get(id,-1)==0,"原片可读且只记一次"):return false
	if not check(FileAccess.get_sha256(png)==sim.days.photos[0].get("image_sha256",""),"快门原片与档内摘要一致"):return false
	print("PRINT ",id," sha256=",FileAccess.get_sha256(png))
	if not await machine(KEY_ESCAPE):return false
	if not check(not game.arcade.active and ui.visible,"退镜恢复"):return false
	ui.travel("河畔野餐亭")
	for i in 24:game._play_frame(.06)
	if not check(sim.people.all(func(a):return not a.tasks.is_empty()),"出发后再挂起"):return false
	return save_phase("print")

func picnic_route()->bool:
	if not await load_phase("print"):return false
	var path:String=game.photo_path(sim.days.photos[0].id)
	if not check(FileAccess.file_exists(path) and not Image.load_from_file(path).is_empty(),"跨进程原片仍在"):return false
	print("REOPEN sha256=",FileAccess.get_sha256(path))
	if not await go("河畔野餐亭",false):return false
	if not await click_control(ui.touch.first,"野餐亭"):return false
	for action in ["铺开","打开交换盒","和 Bobo 换","用 主格","确认交换这两格"]:
		if not await tap_prefix(action):return false
	var ex=sim.days.river.exchange
	var packs:Array=sim.days.kitchen.packs
	if not check(packs.size()==2 and packs.any(func(p):return p.who==0 and p.id==1) and packs.any(func(p):return p.who==1 and p.id==0),"同一份菜各换一格",packs):return false
	if not check(ex.history["0:1"].swaps==1 and sim.bag.money==150 and sim.days.photos.size()==1,"账本只记一次"):return false
	return save_phase("picnic")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if not touch or not "--nc044" in args or rendered!=("--window" in args) or not "/builds/verify/" in ProjectSettings.globalize_path("res://").replace("\\","/").to_lower():
		quit(2)
		return
	if rendered and OS.get_environment("NOBI_ISOLATED_DESKTOP")!="1":
		quit(2)
		return
	game=Life.instantiate()
	game.user_save="user://nc044.cfg"
	if not check(change_scene_to_node(game)==OK,"进入生活场景"):return
	await scene_changed
	game.set_process(false)
	if not rendered:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(1280,800)
	game.music.enabled=false
	game.chatter.enabled=false
	game.eve.audio=false
	ui=game.ui
	km=ui.kitchen_menu
	sim=game.sim
	ui.motion_off=true
	await settle(3)
	game.title.daily_path=day_slot
	game.user_save=day_slot
	game.autosave.bind(day_slot,true)
	var ok:=false
	if "--kitchen" in args:ok=await prepare_food()
	elif "--window" in args:ok=await window_route()
	elif "--picnic" in args:ok=await picnic_route()
	elif "--reopen" in args:ok=await load_phase("picnic")
	if not ok:print("STOP ",ui.page," ",km.screen," ",buttons().map(func(b):return b.text))
	check(ok,"连续路线阶段完成")
	print("NC044 pid=",OS.get_process_id()," checks=",checks," failures=",failed," taps=",taps)
	await end_home()
	quit(int(failed>0))
