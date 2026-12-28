extends SceneTree
## 生活大卡与「今天」首行自测。隔离目录运行，桌面与 --touch-preview 各走一遍。
const Life=preload("res://snow_street/life.tscn")
const Focus=preload("res://snow_street/daily_focus.gd")
const Snow=preload("res://snow_street/snow_wishes.gd")
const Books=preload("res://snow_street/family_reading_books.gd")
const Diary=preload("res://snow_street/family_diary.gd")

var game
var sim
var ui
var checks:=0
var failed:=0
var touch:=false
var mode:="desktop"
var rendered:=false
var output:=""

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var paths:=[OS.get_environment("APPDATA"),OS.get_environment("LOCALAPPDATA"),
		OS.get_environment("TEMP"),OS.get_environment("TMP")]
	var own:="--isolated" in flags
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var app:String=String(paths[0]).replace("\\","/").simplify_path().to_lower()+"/"
	for path in paths:
		own=own and String(path).replace("\\","/").simplify_path().to_lower().begins_with(base)
	own=own and OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(app)
	touch="--touch-preview" in flags
	mode="touch-preview" if touch else "desktop"
	rendered=DisplayServer.get_name()!="headless"
	output=OS.get_environment("APPDATA")
	if "--free-life" not in flags or not own or AudioServer.get_driver_name()!="Dummy":
		printerr("DAILY_ACCESS_ABORT 需要 Dummy、--free-life、--isolated 和独立验证目录")
		quit(2)
		return
	if not rendered:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(1280,800)
	run.call_deferred()

func shot(name:String)->void:
	if not rendered:return
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(frame.save_png(output.path_join(name+".png"))==OK,"实拍 "+name)
	print("SHOT ",name," ",frame.get_size())

func check(ok:bool,item:String,detail="")->bool:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL [",mode,"] ",item," ",detail)
	return ok

func settle(count:=3)->void:
	for i in count:await process_frame

func point_of(control:Control)->Vector2:
	return control.get_global_transform_with_canvas()*(control.size*.5)

func send_pointer(point:Vector2,down:bool,touch_index:=1)->void:
	if touch:
		var tap:=InputEventScreenTouch.new()
		tap.index=touch_index
		tap.position=point
		tap.pressed=down
		root.push_input(tap,true)
	else:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=point
		click.global_position=point
		click.pressed=down
		click.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click,true)

func click_control(control:Control,item:String,touch_index:=1)->bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),item+" 可见"):
		return false
	var point:=point_of(control)
	if not check(root.get_visible_rect().has_point(point),item+" 在屏内",point):
		return false
	if not touch:
		var motion:=InputEventMouseMotion.new()
		motion.position=point
		motion.global_position=point
		root.push_input(motion,true)
		await settle(1)
	send_pointer(point,true,touch_index)
	await settle(2)
	send_pointer(point,false,touch_index)
	await settle(4)
	return true

func press_control(control:Control,item:String)->bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),item+" 可按"):
		return false
	var point:=point_of(control)
	if not check(root.get_visible_rect().has_point(point),item+" 按下点在屏内",point):
		return false
	send_pointer(point,true)
	await settle(3)
	return check(control.is_pressed(),item+" 保持按住")

func release_outside(control:Control,item:String)->void:
	send_pointer(Vector2(3,3),false)
	await settle(4)
	check(not is_instance_valid(control) or not control.is_pressed(),item+" 松开后撤销按住")

func reset_state(zone:=1,date_day:=28,minute:=13*60.,snow_done:=true,daily:=false,
		near_kitchen:=false)->void:
	if ui.page!="":ui.show_page("")
	ui.expanded=false
	ui.sync_tray()
	sim.select(0)
	sim.cancel(true)
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.auto=false
		a.next_idle=2000.
		if zone==1:
			a.zone=1
			a.p=sim.PARTY[i]
		elif zone==0:
			a.zone=0
			a.p=Vector2(-49,-37.5) if i==0 else sim.position_for(0,Vector2(-49,-37.5),i)
	if near_kitchen:
		sim.people[0].zone=1
		sim.people[0].p=Vector2(14.55,2.05)
	sim.year=2026
	sim.month=12
	sim.date=date_day
	sim.minutes=minute
	sim.time=2000.
	sim.pace=1.
	sim.story=0.
	sim.meeting=false
	sim.teams=[[0,1,2,3,4]]
	sim.saved_teams=[]
	sim.days.tale.restore({"key":"daily" if daily else "end","line":0,"away":false,
		"auto_read":true,"bear":-1,"puck":-1,"bowl":-1})
	sim.days.purse.unlocked=true
	sim.days.purse.coins=500
	if snow_done:sim.done[Snow.KEY]=true
	else:sim.done.erase(Snow.KEY)
	sim.days.habits.invite={}
	sim.days.habits.runs={}
	sim.days.habits.day=0
	sim.days.habits.count=0
	sim.days.habits.next_offer=1e9
	sim.days.mail.letters.clear()
	sim.days.mail.serial=0
	sim.days.kitchen.entries.clear()
	sim.days.kitchen.packs.clear()
	sim.days.kitchen.fridge.clear()
	sim.days.kitchen.homecoming.waiting.clear()
	sim.days.kitchen.homecoming.cards.clear()
	sim.days.kitchen.homecoming.seen_day=0
	sim.days.kitchen.homecoming.seen.clear()
	sim.days.garden.restore({})
	sim.days.puzzle.restore({})
	sim.days.games.session={}
	sim.days.furniture.reading.restore({})
	sim.days.furniture.reading.bookmarks={Books.SNOW:{}}
	sim.days.duet.action=""
	sim.days.bonds.action={}
	sim.days.night.active=-1
	sim.days.night.elapsed=-1.
	sim.days.night.ending=false
	sim.days.market.cart=-1
	sim.days.river.fisher=-1
	sim.days.river.caught={}
	sim.days.river.host=-1
	sim.days.wave+=1
	game.last_zone=-1
	game._update_view()
	ui.show_page("")
	ui.render()
	await settle(4)

func open_drawer_real(tag:String)->bool:
	await settle(2)
	if ui.page!="":ui.show_page("")
	ui.expanded=false
	ui.sync_tray()
	ui.render()
	await settle(2)
	if not await click_control(ui.compact,tag+" 菜单入口"):return false
	return check(ui.expanded and ui.drawer.drawer.visible,tag+" 抽屉打开")

func open_today_real(tag:String)->bool:
	if not await open_drawer_real(tag):return false
	if tag in ["做饭","前院雪人","收信","出游"]:await shot(tag+"-菜单")
	if not await click_control(ui.drawer.life_card,tag+" 生活大卡"):return false
	await settle(4)
	check(ui.page=="生活" and ui.daily.life_tab=="今天",tag+" 进入生活今天",ui.page)
	return ui.page=="生活"

func first_action()->Button:
	for child in ui.content.get_children():
		if child is Button and child.visible and not child.disabled:return child
	return null

func unread_mail() -> void:
	sim.days.mail._add(sim,"buddy",1,0,"测试来信")
	sim.days.mail.letters[0].date=20261227
	sim.days.mail.letters[0].owner=0
	sim.days.wave+=1

func team_snapshot()->Array:
	return sim.teams.duplicate(true)

func tasks_snapshot()->Array:
	return sim.people.map(func(a):return a.tasks.duplicate(true))

func locations_snapshot()->Array:
	return sim.people.map(func(a):return [a.zone,a.p])

func ensure_unchanged(tag:String,tasks:Array,teams:Array,locations:Array)->void:
	check(sim.teams==teams,tag+" 不改队形")
	check(sim.people.map(func(a):return a.tasks.duplicate(true))==tasks,tag+" 不派任务")
	check(sim.people.map(func(a):return [a.zone,a.p])==locations,tag+" 不移动人物")

func check_route(tag:String,expected_place:String,expected_button:String,expected_line:bool,check_line:="")->void:
	var view:Dictionary=Focus.read(ui)
	check(view.focus.place==expected_place,tag+" 推荐路线",view.focus)
	if check_line!="":check(check_line in view.focus.line,tag+" 提示文字",view.focus.line)
	if not await open_today_real(tag):return
	var top:=first_action()
	check(top!=null and top.text==expected_button,tag+" 首行按钮",top.text if top!=null else "")
	if tag in ["做饭","前院雪人","收信","出游"]:await shot(tag+"-今天")
	check(ui.drawer.today_line.text==view.focus.line or top==null,tag+" 大卡和今天同一件事",
		ui.drawer.today_line.text+" / "+view.focus.line)

# 卡片只负责指路。把入口后的第一件事也用屏幕按钮走通，避免仅凭页签宣布完成。
func tap_row(word:String)->bool:
	var labels:=[]
	for b:Button in ui.content.find_children("*","Button",true,false):
		if not b.is_visible_in_tree() or b.disabled:continue
		labels.append(b.text)
		if word in b.text:
			var pressed:=[false]
			b.pressed.connect(func():pressed[0]=true,CONNECT_ONE_SHOT)
			if not await click_control(b,word):return false
			return check(pressed[0],word+" 实际收到点按",b.text if is_instance_valid(b) else "")
	return check(false,"找到 "+word,str(labels))

func walk_to_goal(limit:int)->void:
	for i in limit:
		game._process(1./30.)
		if sim.actor().tasks.is_empty():break
	for i in 6:game._process(1./30.)
	await settle(4)
	check(sim.actor().tasks.is_empty(),"领队到达目的地",sim.actor().tasks)

func read_mail()->void:
	if not await tap_row("去玄关收件"):return
	if not check(ui.page=="" and not sim.actor().tasks.is_empty(),"点击后派出玄关任务"):return
	await walk_to_goal(600)
	if not check(sim.Days.Mail.near(sim) and sim.days.mail.unread(sim)==1,"走到玄关仍未拆信",sim.actor().p):return
	await shot("玄关信箱")
	if touch:
		if not await click_control(ui.touch.first,"玄关现场动作"):return
	else:
		game.interact()
		await settle(4)
	if not check(ui.page=="家门信箱","玄关打开信箱",ui.page):return
	if not await tap_row("待拆"):return
	check(sim.days.mail.unread(sim)==1,"看信封不代收")
	await shot("拆信前")
	if not await tap_row("拆信"):return
	check(sim.days.mail.unread(sim)==0 and sim.days.mail.letters[0].opened,"拆信后未读数清零")
	await shot("拆信后")

func riverside()->void:
	if not await tap_row("去岸边钓鱼"):return
	if not check(ui.page=="河畔时光" and ui.river_menu.tab==0,"出游选岸钓",ui.page):return
	await shot("钓鱼出发前")
	if not await tap_row("去河边钓鱼"):return
	if not check(ui.page=="" and not sim.actor().tasks.is_empty(),"确认后出发到河边"):return
	await walk_to_goal(4800)
	if not check(ui.river_menu.Records.on_bank(sim.actor()),"从家走到河岸",sim.actor().p):return
	await shot("走到河岸")
	if touch:
		if not await click_control(ui.touch.first,"抵达岸钓动作"):return
	else:
		game.interact()
		await settle(4)
	if not check(ui.page=="河畔时光","岸边打开钓鱼页",ui.page):return
	if not await tap_row("米香团"):return
	check(sim.days.river.fisher==sim.selected,"点击鱼饵后抛竿")
	game._process(1./30.)
	await shot("抛竿")
	sim.days.river.stop(sim)

func soup()->void:
	if not await tap_row("看看做法"):return
	var chef=ui.kitchen_menu
	if not check(chef.screen=="料理台","推荐进入料理台",chef.screen):return
	await shot("准备做汤")
	var count:int=sim.days.kitchen.entries.size()
	if not await tap_row("直接做好"):return
	check(sim.days.kitchen.entries.size()==count+1 and chef.screen=="出锅","按确认后收录一锅新菜",chef.screen)
	await shot("做好热汤")

func cooking_case()->void:
	await reset_state(1,28,10*60.,false,true,true)
	check(game.near_name=="厨房","做饭用例在灶台旁",game.near_name)
	await check_route("做饭","厨房","家庭厨房",true,"一起")
	var teams:=team_snapshot()
	var tasks:=tasks_snapshot()
	var locations:=locations_snapshot()
	var top:=first_action()
	if top!=null:
		await click_control(top,"做饭首行点击")
		await shot("厨房")
		check(ui.page=="家庭厨房","做饭首行进入厨房",ui.page)
		ensure_unchanged("打开厨房",tasks,teams,locations)
		await soup()

func snowman_case()->void:
	await reset_state(1,28,13*60.,false)
	await check_route("前院雪人","雪人","去前院堆个雪人",true,"前院")
	var before_tasks:=tasks_snapshot()
	check(before_tasks.all(func(t):return t.is_empty()),"打开雪人推荐不自动出发")
	var top:=first_action()
	if top!=null:
		await click_control(top,"前院雪人首行点击")
		await shot("去前院")
		check(sim.people.all(func(a):return a.tasks.size()==1 and a.tasks[0].label=="去前院堆雪人"),
			"雪人首行走既有前院路线")
		for i in 1200:
			game._process(1./30.)
			if game.yard.active:break
		if not check(game.yard.active,"从小家经家门走到前院"):return
		for i in 20:game._process(1./30.)
		await settle()
		if not await click_control(game.yard.paper.primary,"一起滚雪球"):return
		for i in 4:game._process(1./30.)
		if not await click_control(game.yard.paper.primary,"推动第一颗雪球"):return
		game._process(1./30.)
		check(game.yard.meter>0.,"前院雪球开始滚动")
		await shot("推雪球")
		game.yard.close()
		check(not game.yard.active and ui.visible,"从前院返回")

func mail_case()->void:
	await reset_state(1,28,13*60.)
	unread_mail()
	var unread_before:int=sim.days.mail.unread(sim)
	await check_route("收信","信箱","家门信箱",true,"信")
	var teams:=team_snapshot()
	var tasks:=tasks_snapshot()
	var locations:=locations_snapshot()
	var top:=first_action()
	if top!=null:
		await click_control(top,"收信首行点击")
		await shot("收信")
		check(ui.page=="家门信箱","收信首行进入信箱",ui.page)
		check(sim.days.mail.unread(sim)==unread_before,"打开信箱不代拆信")
		ensure_unchanged("打开信箱",tasks,teams,locations)
		await read_mail()

func outing_case()->void:
	await reset_state(1,28,13*60.)
	await check_route("出游","出游","去河畔出游",true,"河畔")
	var teams:=team_snapshot()
	var tasks:=tasks_snapshot()
	var locations:=locations_snapshot()
	var top:=first_action()
	if top!=null:
		await click_control(top,"出游首行点击")
		await shot("出游")
		check(ui.page=="小家的日常" and ui.daily.home_tab=="出游","出游首行直达出游页",
			"%s/%s"%[ui.page,ui.daily.home_tab])
		if ui.page=="小家的日常":
			var has_river:bool=ui.content.find_children("*","Button",true,false).any(
				func(b):return b.visible and ("去岸边钓鱼" in b.text or "看看鱼获" in b.text))
			check(has_river,"出游页有河畔入口")
		check(tasks_snapshot()==tasks,"打开出游页不自动出发")
		ensure_unchanged("打开出游页",tasks,teams,locations)
		await riverside()

func priority_and_hold()->void:
	await reset_state(1,28,13*60.)
	unread_mail()
	sim.days.habits.invite={"lead":2,"mate":0,"index":0,"id":1,
		"day":Diary.day(sim),"start":sim.time,"elapsed":0.,"viewer":-1}
	var invite:Dictionary=sim.days.habits.invite.duplicate(true)
	await check_route("约定优先","邀请","新邀请",true,"Bibi")
	check(sim.days.habits.invite==invite,"打开今天不代接约定")
	# 按住首行时，新邀请/跨日到来也不能换行或重排。先回到普通出游首行。
	await reset_state(1,28,13*60.)
	if not await open_today_real("按住换事"):return
	var held:=first_action()
	if not await press_control(held,"出游首行"):
		return
	var held_id:int=held.get_instance_id()
	sim.days.habits.invite={"lead":2,"mate":0,"index":0,"id":2,
		"day":Diary.day(sim),"start":sim.time,"elapsed":0.,"viewer":-1}
	ui.render()
	await settle(4)
	check(ui.page=="生活" and is_instance_valid(held) and held.get_instance_id()==held_id \
		and first_action()!=null and first_action().text=="去河畔出游",
		"按住时邀请到来不换事")
	sim.days.habits.invite={}
	unread_mail()
	sim.date=29
	sim.days.wave+=1
	game._update_view()
	ui.render()
	await settle(4)
	check(ui.page=="生活" and is_instance_valid(held) and held.get_instance_id()==held_id \
		and first_action()!=null and first_action().text=="去河畔出游",
		"按住时跨日新信不换事")
	# 用真实松开结束按住；临时屏蔽按钮信号，避免本次跨日测试顺带打开原出游页。
	held.set_block_signals(true)
	send_pointer(Vector2(3,3),false)
	await settle(3)
	held.set_block_signals(false)
	ui.render()
	await settle(8)
	check(ui.page=="生活" and ui.daily.life_tab=="今天","跨日仍在今天")
	var next:=first_action()
	check(next!=null and next.text=="家门信箱","松手后按新的一天刷新",next.text if next!=null else "")
	check(ui.daily._clock!=null and "29 日" in ui.daily._clock.text,"跨日后页眉日期刷新",
		ui.daily._clock.text if ui.daily._clock!=null else "")

func north_gate_case()->void:
	await reset_state(0,28,13*60.)
	# 北口也能从生活大卡发现今天的事；普通无待办时明确告诉玩家回家能做什么。
	check(Focus.read(ui).focus.place=="厨房","北口仍产生生活第一件事",Focus.read(ui).focus)
	if not await open_drawer_real("北口大卡"):return
	var line:String=ui.drawer.today_line.text
	check("回家" in line and "好吃" in line,"北口大卡说明回家可做什么",line)
	check(ui.drawer.today_line.visible and ui.drawer.today_line.text==line,"北口大卡显示回家提示",
		ui.drawer.today_line.text)
	var teams:=team_snapshot()
	var tasks:=tasks_snapshot()
	var locations:=locations_snapshot()
	if not await click_control(ui.drawer.life_card,"北口生活大卡"):return
	await settle(4)
	check(ui.page=="生活" and ui.daily.life_tab=="今天","北口大卡进入今天")
	var top:=first_action()
	check(top!=null and top.text=="家庭厨房","北口今天的首件事可回家做饭",top.text if top!=null else "")
	ensure_unchanged("北口打开今天",tasks,teams,locations)
	# 未堆雪人时，雪人事项也能用“回家去前院”的同一提示在北口发现。
	await reset_state(0,28,13*60.,false)
	if not await open_drawer_real("北口雪人大卡"):return
	line=ui.drawer.today_line.text
	check(Focus.read(ui).focus.place=="雪人" and "回家去前院" in line,
		"北口发现未完成的前院雪人",line)
	if await click_control(ui.drawer.life_card,"北口生活大卡"):
		await settle(4)
		top=first_action()
		check(top!=null and top.text=="去前院堆个雪人","北口雪人首行入口",top.text if top!=null else "")

func change_hero_case()->void:
	await reset_state(1,28,13*60.)
	sim.days.kitchen.homecoming.cards=[{"sender":0,"who":1,"day":20261227,"opened":false}]
	check(Focus.read(ui).focus.place=="留饭","换人前读到留饭",Focus.read(ui).focus)
	if not await open_drawer_real("换人前"):return
	var before:String=ui.drawer.today_line.text
	check("盒里有回礼" in before,"换人前大卡显示留饭",before)
	var teams:=team_snapshot()
	var tasks:=tasks_snapshot()
	var locations:=locations_snapshot()
	if not await click_control(ui.roster[1],"选 Bobo"):return
	check(sim.selected==1,"抽屉选人换主角",sim.selected)
	if not ui.expanded:
		if not await click_control(ui.compact,"手机上重新打开抽屉"):return
	check(ui.expanded,"换人后抽屉可继续查看")
	ui.render()
	await settle(4)
	var after:String=ui.drawer.today_line.text
	check(after!=before and Focus.read(ui).focus.place=="出游","换人后大卡刷新",after)
	ensure_unchanged("抽屉换人",tasks,teams,locations)

func story_and_drawer_hold_case()->void:
	# 原圣诞故事仍由原入口负责，生活大卡不抢着推荐日常或自动派事。
	await reset_state(1,28,13*60.)
	sim.days.tale.restore({"key":"menu","line":0,"away":false,"auto_read":true,
		"bear":-1,"puck":-1,"bowl":-1})
	var teams:=team_snapshot()
	var tasks:=tasks_snapshot()
	var locations:=locations_snapshot()
	check(Focus.read(ui).focus.line=="","原剧情中生活不推荐","%s"%Focus.read(ui).focus)
	if await open_today_real("原剧情"):
		ensure_unchanged("原剧情打开今天",tasks,teams,locations)
		check(first_action()!=null and first_action().text!="新邀请","原剧情不抢邀请","")

	# 手指压在生活大卡上时，即使新约定到来，大卡文字也等松手再换。
	await reset_state(1,28,13*60.)
	if not await open_drawer_real("大卡按住"):return
	var card:Button=ui.drawer.life_card
	var before:String=ui.drawer.today_line.text
	if not await press_control(card,"生活大卡"):return
	sim.days.habits.invite={"lead":3,"mate":0,"index":0,"id":3,
		"day":Diary.day(sim),"start":sim.time,"elapsed":0.,"viewer":-1}
	ui.render()
	await settle(4)
	check(ui.drawer.today_line.text==before,"按住大卡时新约定不改字",
		ui.drawer.today_line.text+" / "+before)
	card.set_block_signals(true)
	send_pointer(Vector2(3,3),false)
	await settle(3)
	card.set_block_signals(false)
	ui.render()
	await settle(4)
	check("想约你一起玩" in ui.drawer.today_line.text,"松开大卡后换到新约定",
		ui.drawer.today_line.text)

func run()->void:
	game=Life.instantiate()
	if not check(change_scene_to_node(game)==OK,"进入生活入口"):
		quit(3)
		return
	await settle(4)
	if not rendered:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(1280,800)
	game.set_process(false)
	game.tick(0.)
	sim=game.sim
	ui=game.ui
	ui.motion_off=true
	game.eve.audio=false
	game.music.enabled=false
	game.chatter.enabled=false
	check(ui.phone==touch,"入口触屏模式一致")
	# 打开生活只进入纸页，不派任务、不改队伍或人物位置。
	await reset_state(1,28,13*60.)
	var teams:=team_snapshot()
	var tasks:=tasks_snapshot()
	var locations:=locations_snapshot()
	if await open_drawer_real("首次打开"):
		ensure_unchanged("打开大卡抽屉",tasks,teams,locations)
	if await click_control(ui.drawer.life_card,"首次生活大卡"):
		await settle(4)
		ensure_unchanged("打开生活今天",tasks,teams,locations)
	await cooking_case()
	await snowman_case()
	await mail_case()
	await outing_case()
	await priority_and_hold()
	await north_gate_case()
	await change_hero_case()
	await story_and_drawer_hold_case()
	game.music.finish()
	game.chatter.silence()
	game.eve.sound.stop_all()
	game.free()
	await process_frame
	print("DAILY_ACCESS ",mode," ",checks," checks, ",failed," failures")
	quit(0 if failed==0 else 1)
