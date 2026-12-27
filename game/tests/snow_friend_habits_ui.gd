extends SceneTree
## 真实生活场景与宽面板。用触控预览和桌面各跑一次，检查可点入口与关页恢复。
const Life=preload("res://snow_street/life.tscn")
var game
var sim
var ui
var checks:=0
var failed:=0

func _initialize()->void:
	var ud:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not ud.contains("builds/verify/agent-friend-habits/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",what)

func press(text:String)->bool:
	for node in ui.content.find_children("*","Button",true,false):
		var b:Button=node
		if b.visible and not b.disabled and text in b.text:
			b.pressed.emit()
			return true
	return false

func pause_key()->void:
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=KEY_SPACE
		event.pressed=down
		root.push_input(event,true)
	for frame in 3:game._process(.06)

func tap_accept(button:Button)->void:
	var point:Vector2=button.get_global_transform_with_canvas()*(button.size*.5)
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

func setup()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	ui=game.ui
	sim=game.sim
	ui.motion_off=true
	sim.days.tale.key="end"
	sim.days.purse.unlock()
	sim.teams=[[0],[1],[2],[3],[4]]
	sim.select(4)
	sim.minutes=730.
	sim.date=25
	for i in 5:
		var a:Dictionary=sim.people[i]
		sim.clear(i)
		a.zone=1
		a.p=Vector2(5.28+.94*i,4.53)
		a.auto=i in [2,4]
		a.next_idle=0.
	game._update_view()
	ui.render()

func run()->void:
	setup()
	var habits=sim.days.habits
	var menu=ui.habits_menu
	var camera_before:Transform3D=game.camera.global_transform
	var pace:float=sim.pace
	sim.schedule(2)
	ui.render()
	check(ui.page=="" and sim.pace==pace and game.camera.global_transform==camera_before,"自主邀请不弹窗、不暂停、不接管镜头")
	check(not habits.invite.is_empty(),"收到阅读邀请")
	check(is_instance_valid(menu.shortcut) and menu.shortcut.visible,"生活渲染接入独立邀约按钮")
	# 即使主入口尚未接线，也独立核对按钮的显示、收起与回调。
	menu.hud(ui)
	check(is_instance_valid(menu.shortcut) and menu.shortcut.visible,"独立邀约按钮显示")
	var shortcut:Button=menu.shortcut
	menu.hud(ui)
	check(menu.shortcut==shortcut and shortcut.focus_mode==Control.FOCUS_NONE,"重复刷新不叠加、不抢焦点")
	ui.show_page("生活")
	menu.hud(ui)
	check(not shortcut.visible,"打开菜单时收起邀请入口")
	check(press("新邀请") and ui.page=="伙伴心情","生活页打开伙伴心情")
	check(habits.invite.lead==2 and habits.invite.mate==4 and habits.invite.index==0,"Bibi 邀 Yesbi 读绘本")
	await process_frame
	await process_frame
	var accept:Button=menu.accept_button
	check(not accept.disabled,"暂停前可接受")
	var pending:int=habits.invite.id
	pause_key()
	check(sim.pace==0. and accept.disabled and not press("一起去"),"空格暂停后禁用一起去")
	await tap_accept(accept)
	check(habits.invite.get("id",-1)==pending and habits.runs.is_empty() and ui.page=="伙伴心情","暂停时点按不派发任务")
	pause_key()
	check(sim.pace==pace and not accept.disabled and habits.can_accept(sim),"恢复后同一按钮可接受")
	check(press("其他选择"),"展开邀请的次级操作")
	check(press("稍后") and not habits.can_accept(sim),"稍后保留邀请")
	ui.show_page("")
	sim.time+=30.
	ui.render()
	menu.hud(ui)
	check(habits.can_accept(sim),"稍后可以接回")
	ui.show_page("伙伴心情")
	if not menu.more:check(press("其他选择"),"再次展开邀请")
	check(press("这次不了") and habits.invite.is_empty(),"婉拒清除邀请")
	ui.show_page("")
	sim.time+=130.
	sim.schedule(2)
	ui.render()
	menu.hud(ui)
	check(not habits.invite.is_empty(),"再次有空时可重新邀请")
	if is_instance_valid(menu.shortcut):menu.shortcut.pressed.emit()
	else:ui.show_page("伙伴心情")
	check(ui.page=="伙伴心情","邀请按钮打开宽面板")
	await process_frame
	await process_frame
	await tap_accept(menu.accept_button)
	check(ui.page=="" and habits.runs.has(2),"接受后收起面板，安排同行")
	for frame in 300:
		sim.update(.1,Vector2.ZERO,true)
		if habits.runs.has(2) and habits.runs[2].elapsed>=1.2:break
	game._update_view()
	var pose:Dictionary=habits.pose(game,2)
	check(not pose.is_empty() and pose.get("prop","")=="Storybook","复用绘本动作")
	check(not habits.pose(game,4).is_empty(),"受邀者一起翻看")
	check(game.art.moments.props.pieces.has("Storybook2"),"实际场景显示绘本")
	check(pose.get("habit_elapsed",0.)>0.,"道具动作使用独立进度")
	ui.show_page("伙伴心情")
	check(press("停下这次邀约") and not habits.runs.has(2),"面板可主动中止")
	ui.show_page("")
	game._update_view()
	menu.hud(ui)
	check(not shortcut.visible,"结束后不再显示邀请入口")
	check(game.art.moments.props.used.is_empty(),"中止后清理展示道具")
	check(sim.days.diary.pages.is_empty(),"未完成不写日记")
	sim.days.diary.record(sim,"厨房",[2,4],"一起想了想菜单。")
	ui.show_page("伙伴心情")
	check(press("Bibi") and menu.actor==2 and sim.selected==4,"查看伙伴不切换控制角色")
	sim.minutes=742.5
	ui.render()
	check("日间纷雪" in menu.weather_label.text and sim.clock_text() in menu.weather_label.text,"面板打开时跟随雪势与时钟")
	await process_frame
	await process_frame
	var portraits:=0
	for button in ui.content.find_children("*","Button",true,false):
		if button.icon is AtlasTexture:
			check(button.icon.atlas==menu.Faces and button.icon.region.position.x==portraits*192,"角色头像与姓名对应")
			check(button.size.x>=button.get_combined_minimum_size().x and button.size.y>=74.,"头像有独立触控区")
			portraits+=1
	check(portraits==5,"显示五只伙伴的肖像")
	check(ui.content.get_combined_minimum_size().x<=ui.content.get_parent().size.x,"心情页可在宽面板内完整显示")
	check(press("自由活动已开") and not sim.people[2].auto,"关闭自主活动")
	check(press("开启自由活动") and sim.people[2].auto,"重新开启自主活动")
	check(press("翻翻家庭日记") and ui.page=="家庭日记","打开日记回看缘由")
	ui.show_page("")
	check(sim.pace==pace and sim.selected==4,"关页后保留玩家控制")
	# 增补：稍后倒计时跟随时钟、暂停冻结、到时恢复、安静时段提示。
	ui.show_page("伙伴心情")
	menu.hud(ui)
	var tip0:Label=menu.invitation_hint
	var expect:String=["等天亮了，看看谁想一起玩。","午饭前后，再看看谁有空。","傍晚有空，留意伙伴的邀请吧。"][int(habits.count)] if int(habits.count)<int(menu.Habits.MAX_OFFERS) else ""
	check(tip0!=null and tip0.text==expect and tip0.visible,"安静时段提示 count="+str(habits.count))
	sim.minutes=1000.
	sim.time=maxf(sim.time,float(habits.next_offer))
	sim.people[2].next_idle=sim.time-1.
	sim.schedule(2)
	ui.render()
	menu.hud(ui)
	check(not habits.invite.is_empty(),"倒计时场景有真实邀请")
	if not habits.invite.is_empty():
		if not menu.more:check(press("其他选择"),"展开倒计时选项")
		check(press("稍后"),"点稍后进入等待")
		menu.hud(ui)
		var tip:Label=menu.invitation_hint
		check(tip!=null and "分钟" in tip.text,"稍后提示剩余分钟")
		var t1:String=tip.text if tip!=null else ""
		for frame in 40:sim.update(.12,Vector2.ZERO,true)
		menu.hud(ui)
		var tip2:Label=menu.invitation_hint
		check(tip2!=null and tip2.text!=t1 and "分钟" in tip2.text,"倒计时随真实时钟减少 "+t1+"→"+(tip2.text if tip2!=null else ""))
		var frozen:String=tip2.text if tip2!=null else ""
		var frozen_time:float=sim.time
		sim.pace=0.
		for frame in 10:sim.update(.12,Vector2.ZERO,true)
		menu.hud(ui)
		var tip3:Label=menu.invitation_hint
		check(sim.time==frozen_time and (tip3==null or tip3.text==frozen),"暂停冻结时钟与倒计时")
		sim.pace=1.
		sim.time+=30.
		menu.hud(ui)
		var tip4:Label=menu.invitation_hint
		check(habits.can_accept(sim),"到时可接受")
		check(menu.accept_button!=null and not menu.accept_button.disabled,"一起去按钮恢复可用")
		check(tip4==null or tip4.text=="" or not tip4.visible,"到时等待提示收起")
		check(press("一起去") and habits.runs.has(2),"倒计时后照常出发")
		ui.show_page("伙伴心情")
		check(press("停下这次邀约") and not habits.runs.has(2),"倒计时验收后中止")
	ui.show_page("伙伴心情")
	menu.hud(ui)
	var last_tip:Label=menu.invitation_hint
	check(last_tip!=null and "明天再相约" in last_tip.text,"三次用尽后的晚间提示不报错")
	ui.show_page("")
	print("SNOW_FRIEND_HABITS_UI phone=",ui.phone," checks=",checks," failures=",failed)
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
