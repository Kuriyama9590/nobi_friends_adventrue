extends SceneTree
## 正式生活场景。手势只经根视口，直接切页用于布置起点和模拟异步换页。
const Life=preload("res://snow_street/life.tscn")
var game
var ui
var checks:=0
var failures:=0

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var flags:=OS.get_cmdline_user_args()
	var safe:=DisplayServer.get_name()=="headless" and AudioServer.get_driver_name()=="Dummy"
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		safe=safe and OS.get_environment(key).replace("\\","/").to_lower().begins_with(base)
	if not safe or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(base) \
			or "--isolated" not in flags or "--touch-preview" not in flags or "--free-life" not in flags:
		printerr("需要无头静音、独立 builds/verify 目录及 --isolated --touch-preview --free-life")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok

func settle()->void:
	for i in 3:await process_frame

func center(b:Control)->Vector2:
	return b.get_global_transform_with_canvas()*(b.size*.5)

func touch(p:Vector2,down:bool,id:=3,cancel:=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=id
	e.position=p
	e.pressed=down
	e.canceled=cancel
	root.push_input(e,true)

func drag(p:Vector2,delta:Vector2,id:=3)->void:
	var e:=InputEventScreenDrag.new()
	e.index=id
	e.position=p+delta
	e.relative=delta
	root.push_input(e,true)

func mouse(p:Vector2,down:bool,mirror:=false)->void:
	var e:=InputEventMouseButton.new()
	e.position=p
	e.global_position=p
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.device=InputEvent.DEVICE_ID_EMULATION if mirror else 0
	e.pressed=down
	root.push_input(e,true)

func tap(p:Vector2,delta:=Vector2(3,4))->void:
	touch(p,true)
	drag(p,delta)
	touch(p+delta,false)

func find_button(prefix:String)->Button:
	for b:Button in ui.content.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.text.begins_with(prefix) and not b.disabled:return b
	return null

func choose(prefix:String,jitter:=true)->bool:
	await settle()
	var b:=find_button(prefix)
	if not check(b!=null,"找到 "+prefix):return false
	var sc:=ui.content.get_parent() as ScrollContainer
	sc.ensure_control_visible(b)
	await settle()
	var at:=center(b)
	if not check(root.get_visible_rect().has_point(at) and sc.get_global_rect().has_point(at-ui.offset),"在可点区域 "+prefix):return false
	if jitter:tap(at)
	else:
		touch(at,true)
		touch(at,false)
	await settle()
	return true

func drawer()->void:
	tap(center(ui.compact))
	if not check(ui.expanded,"首次抖动展开菜单"):return
	var change:=center(ui.drawer.change)
	var other:=center(ui.drawer.life_card)
	touch(change,true)
	touch(other,true,7)
	drag(other,Vector2(3,3),7)
	touch(other,false,7)
	check(ui.expanded and ui.page=="","第二指不能先进生活")
	touch(change,false)
	check(ui.drawer.options.visible and ui.expanded,"首指仍可进设置")
	if not ui.expanded:
		# 第二指抢页的旧版本也继续独立测暂停和恢复，前面的失败照记。
		if ui.page!="":ui.show_page("")
		ui.toggle_menu()
		tap(change)
	var pause:=center(ui.pause_button)
	var speed:float=game.sim.pace
	touch(pause,true)
	drag(pause,Vector2(-160,0))
	drag(pause-Vector2(160,0),Vector2(160,0))
	touch(pause,false)
	check(game.sim.pace==speed,"明确滑出后回键内松手仍取消")
	game.sim.pace=speed
	touch(pause,true)
	touch(pause,false,3,true)
	check(game.sim.pace==speed,"系统取消不暂停")
	touch(pause,true)
	ui.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ui.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	touch(pause,false)
	check(game.sim.pace==speed,"失焦前按下，恢复后松手无效")
	tap(pause)
	check(game.sim.pace==0.,"恢复第一按暂停")
	tap(pause)
	check(game.sim.pace==speed,"再按继续")
	touch(pause,true)
	ui.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ui.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	tap(pause)
	check(game.sim.pace==0.,"后台丢失抬起，复用编号第一按仍暂停")
	game.sim.pace=speed
	var edge:Vector2=ui.pause_button.get_global_transform_with_canvas()*Vector2(2,30)
	touch(edge,true)
	drag(edge,Vector2(-4,0))
	touch(edge-Vector2(4,0),false)
	check(game.sim.pace==0.,"边缘按下后轻微越界仍算原按钮")
	game.sim.pace=speed
	tap(pause)
	mouse(pause,true,true)
	mouse(pause,false,true)
	check(game.sim.pace==0.,"模拟鼠标镜像不重复切换")
	game.sim.pace=speed
	tap(change)
	check(ui.drawer.main.visible,"设置回菜单")
	var shade:=Vector2(20,400)
	touch(shade,true)
	ui.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ui.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	touch(shade,false)
	check(ui.expanded,"恢复时遮罩不接旧松手")
	touch(shade,true)
	drag(shade,Vector2(0,90))
	touch(shade+Vector2(0,90),false)
	check(ui.expanded,"遮罩滑动不关闭")
	tap(shade)
	check(not ui.expanded,"纯触屏轻点遮罩关闭")

func kitchen()->void:
	if ui.expanded:ui.toggle_menu()
	if ui.page!="":ui.show_page("")
	ui.show_page("生活")
	if not await choose("餐桌"):return
	if not check(ui.daily.life_tab=="餐桌","轻微移动选餐桌"):
		if not await choose("餐桌",false):return
	if not await choose("家庭厨房",false):return
	if not check(ui.page=="家庭厨房","餐桌进入家庭厨房"):return
	if not await choose("看看做法",false):return
	if not await choose("配料与采买",false):return
	if not check(ui.kitchen_menu.screen=="配料","进入配料与采买"):return
	var sc:=ui.content.get_parent() as ScrollContainer
	var back:=find_button("回料理台")
	if not check(back!=null,"采买有回料理台"):return
	# 新档推荐菜可能恰好一屏放完。只加长内容区，保留真实按钮、容器与滚动分派。
	var extent:Vector2=ui.content.custom_minimum_size
	ui.content.custom_minimum_size.y=sc.size.y+250.
	await settle()
	check(sc.get_v_scroll_bar().max_value>sc.get_v_scroll_bar().page,"采买具备滚动空间")
	var p:=center(back)
	var before:int=sc.scroll_vertical
	print("PANTRY_VIEW ",p," scroll=",before," end=",sc.get_v_scroll_bar().max_value," page=",sc.get_v_scroll_bar().page)
	touch(p,true)
	for i in 5:
		drag(p-Vector2(0,20*i),Vector2(0,-20))
		await process_frame
	touch(p-Vector2(0,100),false)
	print("PANTRY_AFTER scroll=",sc.scroll_vertical," screen=",ui.kitchen_menu.screen)
	check(sc.scroll_vertical>before and ui.kitchen_menu.screen=="配料","从回料理台开始滑动能滚，不误返回")
	ui.content.custom_minimum_size=extent
	sc.scroll_vertical=0
	await settle()
	var money:int=game.sim.bag.money
	var draft:Dictionary=ui.kitchen_menu.draft.duplicate(true)
	if not await choose("回料理台"):return
	check(ui.kitchen_menu.screen=="料理台" and game.sim.bag.money==money and ui.kitchen_menu.draft==draft,"抖动返回料理台，草稿和钱不变")
	tap(center(ui.daily.back))
	check(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="首页","页眉先回厨房首页")
	await settle()
	tap(center(ui.daily.back))
	check(ui.page=="生活" and ui.daily.life_tab=="餐桌","页眉返回餐桌")
	check(game.sim.bag.money==money and ui.kitchen_menu.draft==draft,"两次返回都不买料、不丢草稿")

func puzzle()->void:
	if ui.page!="":ui.show_page("")
	ui.show_page("小家的日常")
	if not await choose("家庭游戏",false):return
	if not await choose("家庭拼图",false):return
	if not check(ui.daily.game_tab=="家庭拼图","切到拼图"):return
	var next:=find_button("下一张")
	if not check(next!=null,"有下一张"):return
	var p:=center(next)
	var back:=center(ui.daily.back)
	touch(back,true)
	touch(p,true,9)
	drag(back,Vector2(2,2))
	touch(back+Vector2(2,2),false)
	drag(p,Vector2(3,3),9)
	touch(p+Vector2(3,3),false,9)
	check(ui.page=="小家的日常" and ui.daily.home_tab=="在家" and ui.games_menu.puzzles.scene==0,"拼图返回后第二指不接管")
	check(game.contact.fingers.is_empty() and not game.pointing,"两指松开后场景不留按压")

func interrupted()->void:
	ui.motion_off=true
	if ui.page!="":ui.show_page("")
	ui.show_page("生活")
	await settle()
	var close:Button=ui.book.title_row.get_node("Close")
	var p:=center(close)
	touch(p,true)
	ui.show_page("出发")
	await settle()
	touch(p,false)
	check(ui.page=="出发","同一页眉换页后旧松手不能收起新页")
	ui.motion_off=false
	ui.show_page("")
	ui.show_page("背包")
	if ui.page_motion and ui.page_motion.is_valid():await ui.page_motion.finished
	check(ui.page=="背包" and ui.panel.visible,"退场被新页打断，旧回调不藏新页")
	tap(center(close))
	check(ui.page=="","打断后新页首次收起生效")
	if ui.page_motion and ui.page_motion.is_valid():await ui.page_motion.finished

func widths()->void:
	ui.motion_off=true
	for width in [1152,1920]:
		root.size=Vector2i(width,800)
		await settle()
		ui.show_page("生活")
		ui.show_page("家庭厨房")
		await settle()
		var back:=center(ui.daily.back)
		check(root.get_visible_rect().has_point(back),"%d 返回落在可视区"%width)
		tap(back)
		check(ui.page=="生活","%d 首按返回"%width)
		await settle()
		tap(center(ui.book.title_row.get_node("Close")))
		check(ui.page=="" and not ui.panel.visible,"%d 一次收起"%width)
		tap(center(ui.compact))
		check(ui.expanded,"%d 首按再开"%width)
		if ui.expanded:ui.toggle_menu()

func closing(off:bool)->void:
	var label:="关动效" if off else "正常动效"
	if ui.page!="":ui.show_page("")
	if ui.expanded:ui.toggle_menu()
	ui.motion_off=off
	ui.show_page("生活")
	if ui.page_motion and ui.page_motion.is_valid():await ui.page_motion.finished
	await settle()
	var old:=find_button("家务")
	if not check(old!=null,label+" 退场前有家务"):return
	var close:Button=ui.book.title_row.get_node("Close")
	var pos:=center(old)
	var compact:=center(ui.compact)
	tap(center(close))
	check(ui.page=="" and ui.panel.visible!=off,label+" 收起时机")
	if not off:
		touch(pos,true)
		touch(pos,false)
		check(ui.daily.life_tab=="今天",label+" 退场旧按钮不能换页签")
		mouse(pos,true)
		mouse(pos,false)
		check(ui.daily.life_tab=="今天",label+" 退场鼠标不能点旧页")
		touch(compact,true,8)
		drag(compact,Vector2(2,1),8)
		touch(Vector2(354,408),true,10)
		drag(Vector2(354,408),Vector2(40,0),10)
		check(not game.pointing and game.contact.fingers.is_empty(),"退场不穿透场景")
		if ui.page_motion and ui.page_motion.is_valid():await ui.page_motion.finished
		touch(compact+Vector2(2,1),false,8)
		touch(Vector2(394,408),false,10)
		check(not ui.expanded and not game.pointing,"按下跨过退场，松手不补点")
	old.pressed.emit()
	check(ui.daily.life_tab=="今天",label+" 直接重放旧 pressed 无效")
	check(not ui.panel.visible,label+" 动画结束隐藏")
	if ui.expanded:ui.toggle_menu()
	tap(center(ui.compact))
	check(ui.expanded,label+" 收起后首按可用")
	if ui.expanded:ui.toggle_menu()
	mouse(center(ui.compact),true)
	mouse(center(ui.compact),false)
	check(ui.expanded,label+" 实体鼠标可用")
	if ui.expanded:ui.toggle_menu()

func run()->void:
	game=Life.instantiate()
	if change_scene_to_node(game)!=OK:
		quit(3)
		return
	await settle()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	game.set_process(false)
	game.tick(0.)
	ui=game.ui
	game.sim.days.tale.key="end"
	game.sim.date=26
	game.sim.time=750.
	game.tale.complete()
	game.sim.days.purse.unlock()
	ui.motion_off=true
	ui.render()
	await settle()
	print("MENU_VIEW ",root.get_visible_rect()," offset=",ui.offset," compact=",center(ui.compact))
	drawer()
	await kitchen()
	await puzzle()
	await closing(true)
	await closing(false)
	await interrupted()
	await widths()
	game.music.finish()
	game.chatter.silence()
	game.eve.sound.stop_all()
	game.free()
	await process_frame
	print("MENU_GUARD ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
