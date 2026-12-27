extends SceneTree
## 用生活场景的真实控件、角色和姿势回放。相片编号用隔离样本，不要求图形驱动。
const Life=preload("res://snow_street/life.tscn")
const Menu=preload("res://snow_street/family_bonds_menu.gd")
var game
var sim
var ui
var bonds
var checks:=0
var failed:=0

func _initialize()->void:
	var ud:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not ud.contains("/builds/verify/agent-family-bonds/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",what)

func press(title:String)->bool:
	for node in ui.content.find_children("*","Button",true,false):
		var b:Button=node
		if b.visible and not b.disabled and b.text==title:
			b.pressed.emit()
			return true
	return false

func setup()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	ui=game.ui
	sim=game.sim
	bonds=sim.days.bonds
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.date=25
	sim.minutes=760.
	ui.motion_off=true
	for i in 5:
		var actor:Dictionary=sim.people[i]
		actor.zone=1
		actor.p=Vector2(5.4+i*.91,4.64)
		actor.auto=true
		actor.next_idle=500.
	sim.select(0)
	game._update_view()
	ui.render()

func advance(frames:int)->void:
	for n in frames:sim.update(.12,Vector2.ZERO,true)

func history_page()->void:
	ui.show_page("生活")
	check(press("小家的日常") and ui.page=="小家的日常","生活页打开小家的日常")
	check(press("共同回忆") and ui.page=="共同回忆","日常页打开共同回忆")
	var menu=ui.bonds_menu
	await process_frame
	await process_frame
	check(ui.content.get_combined_minimum_size().x<=ui.content.get_parent().size.x,"故事页适配宽面板")
	var target:Button
	for child in ui.content.find_children("*","Button",true,false):
		if child.text=="Bibi":target=child
	if target!=null:
		var point:Vector2=target.get_global_transform_with_canvas()*(target.size*.5)
		for down in [true,false]:
			if ui.phone:
				var tap:=InputEventScreenTouch.new()
				tap.position=point
				tap.pressed=down
				root.push_input(tap,true)
			else:
				var click:=InputEventMouseButton.new()
				click.button_index=MOUSE_BUTTON_LEFT
				click.position=point
				click.global_position=point
				click.pressed=down
				root.push_input(click,true)
			await process_frame
	check(menu.actor==2 and sim.selected==0,"实际点按肖像选择 Bibi，不切换玩家")
	for pair in Menu.PAIRS:
		var title:String=sim.HEROES[pair[0]]+" 和 "+sim.HEROES[pair[1]]
		check(press(sim.HEROES[pair[0]]) and press("和 "+sim.HEROES[pair[1]]) and Menu.PAIRS[menu.selected]==pair,"十对可切换 "+title)
		check(press(sim.HEROES[pair[1]]) and press("和 "+sim.HEROES[pair[0]]) and Menu.PAIRS[menu.selected]==pair,"反向浏览同一对 "+title)
	var portraits:=0
	for button in ui.content.find_children("*","Button",true,false):
		if button.icon is AtlasTexture:
			portraits+=1
			check(button.icon.atlas==Menu.Portraits.Faces and button.custom_minimum_size.y>=74,"伙伴肖像和触控尺寸")
	check(portraits==9,"五只中选一只，再选四位伙伴")
	check(bonds.events.is_empty(),"浏览不造记忆")
	ui.show_page("")
	sim.days.diary.record(sim,"厨房",[0,1],"一人拿碗，一人盛汤。")
	sim.days.add_print("803","试拍",false)
	sim.days.diary.add_photo(sim,"803")
	check(bonds.photo(sim,"803",3),"保留合影编号和两只的名单")
	sim.date=26
	advance(13)
	ui.render()
	check(not bonds.invite.is_empty() and menu.shortcut.visible and ui.page=="","独立入口在次日显示")
	check(menu.shortcut.focus_mode==Control.FOCUS_NONE,"不抢输入焦点")
	menu.shortcut.pressed.emit()
	check(ui.page=="共同回忆","点开邀请")
	check(press("看看那天的合影") and ui.page=="家庭日记","从共同回忆找到照片")
	check(ui.family_pages.key==20261225 and ui.family_pages.photo=="803","翻到原日期与原照片")
	ui.show_page("共同回忆")
	check(press("上一件") and press("翻到这天的日记"),"回看一同做饭")
	check(ui.family_pages.key==20261225,"日记保留原日期")
	ui.show_page("共同回忆")
	var first:int=bonds.invite.lead
	check(press("其他选择"),"展开回忆邀请的次级操作")
	check(press("换人先来") and first!=bonds.invite.lead,"交换先开口的伙伴")
	check(press("稍后") and not bonds.can_accept(sim),"暂缓时不误接")
	ui.show_page("")
	advance(254)
	ui.render()
	check(menu.shortcut.visible and bonds.can_accept(sim),"稍后可从入口接回")
	menu.shortcut.pressed.emit()
	var teams:Array=sim.teams.duplicate(true)
	var camera_before:Transform3D=game.camera.global_transform
	check(press("一起回想") and ui.page=="","接下邀约后面板收起")
	advance(10)
	var first_pose:Dictionary=bonds.pose(game,0)
	var other_pose:Dictionary=bonds.pose(game,1)
	check(not first_pose.is_empty() and not other_pose.is_empty(),"两只分别有动作")
	check(bonds.pose(game,2).is_empty(),"旁观者没有借用他人回忆")
	check(sim.teams==teams and game.camera.global_transform==camera_before,"回忆不拆队、不拉镜头")
	ui.show_page("共同回忆")
	check(press("停下这次回忆") and bonds.action.is_empty(),"主动中止回忆")
	check(not sim.days.diary.pages.has(20261226),"中止不写完成")
	ui.show_page("")
	ui.render()
	check(not menu.shortcut.visible,"中止后入口收起")

func family_checks()->void:
	var art=game.art
	var diner:int=sim.Plan.Shops.DINER
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=diner
		a.p=sim.Plan.Shops.aisle(diner,i)
	art.table_zone=diner
	art.diners={0:sim.time,1:sim.time,2:sim.time}
	art.serve("热汤面")
	advance(9)
	var meal:Dictionary=bonds.pose(game,0)
	check(meal.get("kind","")=="围桌" and not bonds.pose(game,1).is_empty(),"围桌时有共同回忆的两只互动")
	check(bonds.pose(game,2).is_empty() and bonds.pose(game,4).is_empty(),"其他食客和旁观者没有这段动作")
	check(bonds.events.back().kind=="围桌" and bonds.events.back().who==[0,1,2],"入座并分食才写围桌日记")
	game._update_view()
	art.leave_table()
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=2
		a.p=Vector2(3.+1.5*i,4.98)
	sim.sleep_together()
	advance(12)
	check(bonds.pose(game,0).get("kind","")=="睡前","睡前按共同经历出现动作")
	check(bonds.pose(game,4).is_empty(),"首次共同上床时仅使用已有经历")
	game._update_view()
	for i in 5:sim.clear(i)
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=0
		a.p=Vector2(8.+i*1.3,22.75)
	game._update_view()
	var captured:int=game.photo_subjects()
	game.snapping=true
	bonds.prepare_photo(game,captured)
	var count:=0
	for i in 5:
		var frame:Dictionary=bonds.pose(game,i)
		if not frame.is_empty():
			check((captured&(1<<i))!=0 and frame.kind=="合影","合影动作只给入镜角色")
			count+=1
	game.snapping=false
	check(count>=2,"户外合照的小动作")

func shared_events(kind:String)->Array:
	return bonds.events.filter(func(row):return row.kind==kind)

func arrive()->bool:
	for frame in 3000:
		advance(1)
		game.after.step()
		if game.arcade.active:return true
		if game.after.walking<0:return false
	return false

func grab_bear()->void:
	var machine=game.arcade
	machine.start()
	# 从夹爪合拢的最后一帧进入原机台结算，保留设备自身的奖励和回调。
	machine.axis=2
	machine.locked=.1
	machine.end_claw=.1
	machine.caught=true
	machine.grab=.95
	machine.update_game(.04)

func arcade_checks()->void:
	var machine=game.arcade
	for i in 5:
		sim.clear(i)
		sim.people[i].auto=false
		sim.people[i].zone=1
		sim.people[i].p=Vector2(5.4+i*.91,4.64)
	sim.select(4)
	game.after.take(0)
	check(arrive() and machine.station=="抓娃娃" and machine.machine_id==1,"实际赴约走到蜂蜜熊机台")
	if not machine.active:return
	check(bonds._bear_party==[4,2],"只记录同行的 Yesbi 和 Bibi")
	machine.leave()
	check(bonds._bear_party.is_empty() and shared_events("找小熊").is_empty(),"提前离开清掉同行名单")
	game.after.go(0)
	check(arrive(),"再次赴约到场")
	if not machine.active:return
	grab_bear()
	check(machine.phase=="end" and sim.days.purse.ready,"抓到蜂蜜熊后原回信可领")
	var bears:=shared_events("找小熊")
	check(bears.size()==1 and bears[0].who==[4,2],"首次抓中记下实际同行者")
	machine.finish(1,"重复回调")
	check(shared_events("找小熊").size()==1,"重复结算不记第二次")
	machine.leave()
	sim.date+=1
	machine.enter("抓娃娃")
	grab_bear()
	check(shared_events("找小熊").size()==1,"隔天普通进店抓中也不补写旧同行")
	machine.leave()
	sim.select(0)
	for i in [0,1]:
		sim.people[i].zone=4
		sim.people[i].p=Vector2(-52.+i, -67.05)
	machine.enter("气垫球")
	machine.start()
	machine.points=Vector2i(0,2)
	machine.puck=Vector2(-366.,95.)
	machine.speed=Vector2(-230.,0.)
	machine.hockey(.006)
	var hockey:=shared_events("气垫球")
	check(machine.phase=="end" and machine.reward==0,"正常打完零券败局")
	check(hockey.size()==1 and hockey[0].who==[0,1],"只记录实际对手，输球仍保留经历")
	machine.leave()
	for i in range(1,5):sim.people[i].zone=1
	machine.enter("气垫球")
	machine.start()
	machine.points=Vector2i(3,0)
	machine.finish(3,"单人练习")
	check(shared_events("气垫球").size()==1,"单人分身不算共同经历")
	machine.leave()

func winter_checks()->void:
	var night=sim.days.night
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=1
		sim.people[i].p=Vector2(5.4+i*.91,4.64)
	night.cursor=5
	check(night.join(sim),"沙发邀约出发")
	advance(120)
	var visits:=shared_events("冬日邀约")
	check(visits.size()==1 and visits[0].who==[0,2] and "半块饼干" in visits[0].detail,"冬日邀约完成才记回忆")
	night.cursor=5
	check(night.join(sim),"再次邀约")
	sim.clear(2)
	advance(120)
	check(shared_events("冬日邀约").size()==1,"半途离开不留记录")

func run()->void:
	setup()
	await history_page()
	family_checks()
	arcade_checks()
	winter_checks()
	print("FAMILY_BONDS_UI phone=",ui.phone," checks=",checks," failures=",failed)
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
