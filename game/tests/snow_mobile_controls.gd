extends SceneTree
## 正式生活场景内直接发触屏、键盘和鼠标事件。画面只能由 verify_render.ps1 在隔离桌面生成。
var g
var fail:=0
var total:=0
var shots:=false
var output:=""
var area:Rect2

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	output=OS.get_environment("APPDATA").replace("\\","/").simplify_path()+"/"
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	if "--isolated" not in flags or "--touch-preview" not in flags or not output.to_lower().begins_with(base) or not user.begins_with(output.to_lower()) or AudioServer.get_driver_name()!="Dummy":
		printerr("只允许独立目录、Dummy 和触屏验收")
		quit(2)
		return
	shots=DisplayServer.get_name()!="headless"
	run.call_deferred()

func check(ok:bool,label:String)->void:
	total+=1
	if not ok:fail+=1
	print("PASS " if ok else "FAIL ",label)

func shot(name:String)->void:
	if not shots:return
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(not frame.is_empty() and frame.save_png(output+name+".png")==OK,"实拍 "+name+" "+str(frame.get_size()))

func rect(c:Control)->Rect2:
	return c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)

func touch(at:Vector2,down:bool,index:=1,cancel:=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.position=at
	e.pressed=down
	e.canceled=cancel
	root.push_input(e,true)

func tap(b:Control)->void:
	var at:=rect(b).get_center()
	touch(at,true)
	touch(at,false)

func mouse(at:Vector2,down:bool)->void:
	var e:=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	root.push_input(e,true)

func key(k:Key,down:bool,ctrl:=false)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.ctrl_pressed=ctrl
	e.pressed=down
	root.push_input(e,true)

func frames(n:=3)->void:
	for i in n:await process_frame

func check_sizes()->void:
	if not shots:return
	var physical:=DisplayServer.window_get_size()
	var logical:=root.get_visible_rect().size
	var expected_physical_x:=logical.x*float(physical.y)/logical.y
	print("WINDOW physical=%d x %d logical=%d x %d scale=%.3f" % [physical.x,physical.y,logical.x,logical.y,float(physical.x)/logical.x])
	check(physical.x>0 and physical.y>0 and logical.x>0 and logical.y>0,"窗口和逻辑尺寸有效")
	check(absf(float(physical.x)-expected_physical_x)<=2.,"窗口尺寸保持逻辑宽高比")

func safe_box()->Rect2:
	var touch=g.ui.touch
	return Rect2(Vector2(touch.pad,touch.safe_top),area.size-Vector2(touch.pad*2.,touch.safe_top+touch.safe_bottom))

func disk_box(center:Vector2,radius:float)->Rect2:
	return Rect2(center-Vector2(radius,radius),Vector2(radius*2.,radius*2.))

func check_walk_layout(name:String)->void:
	g.touch_walk.frame(g,0.)
	await frames()
	g.touch_walk.frame(g,0.)
	var walk=g.touch_walk
	var view=walk.view
	check(walk.enabled and is_instance_valid(view) and view.is_visible_in_tree(),name+" 摇杆可见")
	check(view.stick_radius>=96.,name+" 摇杆达到触控尺寸")
	check(area.size.x>area.size.y and view.stick_radius*2.>=area.size.y*.27,name+" 横屏摇杆直径达到短边27%")
	var stick:=disk_box(view.stick_center,view.stick_radius)
	var run:=disk_box(view.run_center,view.run_radius)
	var first_box:=rect(g.ui.touch.first)
	var stable_stick:Vector2=view.stick_center
	var stable_run:Vector2=view.run_center
	var stable_first:=first_box
	var stable_actions:=rect(g.ui.touch.actions)
	var safe:=safe_box()
	check(safe.encloses(stick) and safe.encloses(run) and safe.encloses(first_box) and safe.encloses(stable_actions),name+" 操作控件在安全区内")
	var actions:=rect(g.ui.touch.actions)
	check(actions.end.x<=area.end.x-area.size.x*.05,name+" 常用按键右侧留白5%")
	check(g.ui.touch.actions.is_visible_in_tree() and not stick.intersects(actions),name+" 摇杆避开操作按钮")
	var hit_button:=false
	for item in g.ui.find_children("*","BaseButton",true,false):
		var button:=item as Button
		if button and button.is_visible_in_tree() and (stick.intersects(rect(button)) or run.intersects(rect(button)) or rect(button).intersects(stick)):
			hit_button=true
			break
	check(not hit_button,name+" 摇杆避开可见按钮")
	check(not stick.intersects(run) and not stick.intersects(first_box),name+" 摇杆避开右下圆键")
	var action_diameter:=minf(first_box.size.x,first_box.size.y)
	check(absf(first_box.size.x-first_box.size.y)<=1.,"互动键为方形画布")
	check(first_box.size.x>=112. and first_box.size.x<=120.,name+" 互动圆键直径112~120")
	check(absf(view.run_radius*2.-first_box.size.x)<=1.,"互动和跑步等大")
	check(absf(first_box.get_center().y-view.run_center.y)<=1.,"互动和跑步同轴")
	check(first_box.get_center().x<view.run_center.x,"互动在跑步左侧")
	check(absf(view.run_center.x-view.run_radius-first_box.end.x-float(g.ui.touch.GAP))<=1.5,name+" 互动跑步间隔约18")
	check(not first_box.intersects(run),"互动和跑步互不遮挡")
	var first_probe:Variant=g.ui.touch.first
	check(first_probe._has_point(first_box.size*.5) and not first_probe._has_point(Vector2(1,1)),"互动键使用圆形触区")
	var walk_probe:Variant=walk
	check(walk_probe._disk_at(g.ui,view.run_center)=="run","跑步圆心是真实触区")
	check(walk_probe._disk_at(g.ui,run.position)=="","跑步方形角不触发")
	if name=="店内安全区":
		print("SAFE_LAYOUT safe=%s stick=%s r=%.1f run=%s r=%.1f actions=%s visible=%s" % [str(safe),str(view.stick_center),view.stick_radius,str(view.run_center),view.run_radius,str(actions),g.ui.touch.actions.is_visible_in_tree()])
		await shot("shop-safe")
	# 长文案由圆键内部分行；布局和触区不能因此变宽或换位。
	var natural:String=g.ui.touch.first.text
	g.ui.touch.first.text="点单 / 分享"
	g.ui.touch.first.queue_redraw()
	await frames()
	g.touch_walk.frame(g,0.)
	first_box=rect(g.ui.touch.first)
	check(first_box==stable_first and view.stick_center==stable_stick and view.run_center==stable_run and rect(g.ui.touch.actions)==stable_actions,name+" 长文案不改变布局")
	g.ui.touch.first.text=natural
	g.ui.touch.first.queue_redraw()
	await frames()
	g.touch_walk.frame(g,0.)
	if name in ["厨房","街上","店内"]:
		print("TOUCH_LAYOUT %s viewport=%s stick=%s r=%.1f run=%s r=%.1f actions=%s" % [name,str(area),str(view.stick_center),view.stick_radius,str(view.run_center),view.run_radius,str(actions)])
		print("ACTION_PAIR %s viewport=%s first=%s d=%.1f run=%s r=%.1f gap=%.1f" % [name,str(area),str(first_box.get_center()),first_box.size.x,str(view.run_center),view.run_radius,view.run_center.x-view.run_radius-first_box.end.x])

func check_pair_stability(name:String)->void:
	# 三个情境后再强制重排一次，确认常用圆键没有随文案或场景漂移。
	var view=g.touch_walk.view
	var before_first:=rect(g.ui.touch.first)
	var before_run:Vector2=view.run_center
	g.ui.touch.place_actions(g.ui)
	g.touch_walk.frame(g,0.)
	await frames()
	g.touch_walk.frame(g,0.)
	check(rect(g.ui.touch.first)==before_first and view.run_center==before_run,name+" 圆键跨帧固定")

func check_walk_drive(name:String)->void:
	var walk=g.touch_walk
	var view=walk.view
	var stick_at:Vector2=view.stick_center+view.stick_radius*Vector2(.55,.0)
	var run_at:Vector2=view.run_center
	touch(stick_at,true,7)
	touch(run_at,true,8)
	g.touch_walk.frame(g,0.)
	check(walk.stick_finger==7 and walk.axis.length()>walk.DEADZONE,name+" 摇杆实际按下")
	check(walk.run_finger==8 and walk.running,name+" 跑步实际按下")
	var actor:Dictionary=g.sim.actor()
	var before:Vector2=actor.p
	g._process(.08)
	check(actor.p.distance_to(before)>0.,name+" 摇杆跑步驱动移动")
	await shot(name)
	check(walk.running and walk.move_axis()!=Vector2.ZERO and view.is_visible_in_tree(),name+" 实拍时双指仍生效")
	touch(stick_at,false,7)
	touch(run_at,false,8)
	g.touch_walk.frame(g,0.)
	check(walk.stick_finger<0 and walk.axis==Vector2.ZERO and walk.run_finger<0 and not walk.running,name+" 双指松手后复位")

func check_shutter(id:String,label:String)->void:
	var ui=g.ui
	var shutter:Button=ui.touch.shutter
	await frames()
	check(is_instance_valid(shutter) and shutter.text=="拍照",label+" 接口指向菜单拍照键")
	check(not ui.expanded and not shutter.is_visible_in_tree(),label+" HUD 不显示拍照")
	await shot(id)
	var before:int=g.sim.days.photos.size()
	var digest:=""
	if shots and id in ["kitchen","street"]:
		g.user_save="user://photo-"+id+".cfg"
		if id=="kitchen":
			check(g.sim.save_at(g.user_save),"为拍照准备另一份存档")
			digest=FileAccess.get_sha256(g.user_save)
	if shots:check(g.photo_subjects()>0,label+" 拍照画面有主体")
	tap(ui.compact)
	await frames()
	check(ui.expanded and ui.page=="" and ui.compact.visible==false,label+" 真实点击进入菜单首页")
	var walk=g.touch_walk
	var view=walk.view
	check(not walk.enabled and is_instance_valid(view) and not view.is_visible_in_tree(),label+" 菜单页摇杆跑步隐藏")
	check(not ui.touch.actions.is_visible_in_tree(),label+" 菜单页操作排隐藏")
	check(shutter.is_visible_in_tree() and area.encloses(rect(shutter)),label+" 菜单首页有拍照键")
	var amount:int=g.sim.bag.money
	check(g.sim.days.purse.coins==amount and ui.clock_label.text.count("萝卜币")==1 and
			ui.clock_label.text.ends_with("萝卜币 %d"%amount) and not ui.clock_label.text.contains("¥")
			and not ui.drawer.status.text.contains("萝卜币"),label+" 菜单只显示一个萝卜币余额")
	check(not rect(ui.clock_label).intersects(rect(shutter)),label+" 余额不遮挡拍照")
	if id=="street":
		g.sim.bag.money=g.sim.days.Purse.MAX_COINS
		ui.render()
		await frames()
		var clock:Label=ui.clock_label
		var measured:=clock.get_theme_font("font").get_multiline_string_size(clock.text,
				HORIZONTAL_ALIGNMENT_LEFT,-1,clock.get_theme_font_size("font_size"))
		check(clock.text.ends_with("萝卜币 9223372036854775807") and measured.x<=clock.size.x
				and measured.y<=clock.size.y and not rect(clock).intersects(rect(shutter)),label+" 大额旧档完整显示余额")
		g.sim.bag.money=amount
		ui.render()
		await frames()
		check(clock.text.ends_with("萝卜币 %d"%amount) and not clock.text.contains("\n"),label+" 余额恢复后重排为一行")
	var menu:=rect(ui.drawer.drawer)
	check(area.encloses(menu) and not rect(shutter).intersects(rect(ui.drawer.change)) and not rect(shutter).intersects(rect(ui.drawer.life_card)),label+" 拍照键不遮挡菜单")
	await shot(id+"-menu-home")
	tap(shutter)
	if shots:
		check(g.snapping and not ui.visible and not g.story_log.entry.visible,"拍照瞬间不带菜单、回顾")
		if id in ["kitchen","street"]:
			g.save_game()
			check(g.save_after_photo and not g.confirming_save(),"同帧手动保存等待冲印 "+label)
		await frames()
		check(g.sim.days.photos.size()==before+1 and not g.snapping and ui.visible,label+" 菜单拍照后回到原画面")
		ui.render()
		g.touch_walk.frame(g,0.)
		await frames()
		check(ui.touch.actions.is_visible_in_tree(),label+" 拍照后操作排恢复")
		check(not ui.expanded and not shutter.is_visible_in_tree(),label+" 拍照后回日常HUD")
		if g.sim.days.photos.size()>before:
			var path:String=g.photo_path(g.sim.days.photos[0].id)
			var img:=Image.load_from_file(ProjectSettings.globalize_path(path))
			check(img!=null and not img.is_empty() and img.get_size()==root.size,"照片按屏幕尺寸保存")
			if id=="kitchen":
				check(g.confirming_save() and not g.save_after_photo and FileAccess.get_sha256(g.user_save)==digest,"冲印后先询问，不写旧档")
				check(not g.touch_walk.enabled and is_instance_valid(g.touch_walk.view) and not g.touch_walk.view.is_visible_in_tree(),label+" 覆盖询问期间摇杆跑步隐藏")
				g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
				check(not g.confirming_save() and FileAccess.get_sha256(g.user_save)==digest,"取消覆盖保留原档")
			elif id=="street":
				var loaded=g.Sim.new(g.district.get_meta("paths"))
				check(not g.save_after_photo and loaded.read_at(g.user_save) and loaded.days.photos==g.sim.days.photos,"冲印后写入新档，重读含最新照片")
		ui.render()
		g.touch_walk.frame(g,0.)
		await frames()
		check(g.touch_walk.enabled and is_instance_valid(g.touch_walk.view) and g.touch_walk.view.is_visible_in_tree(),label+" 存档处理完成后摇杆跑步恢复")
	else:
		check(g.sim.message.contains("图形试玩"),"无头模式确认点中快门，不伪造照片")
		await frames()

func shutter_checks()->void:
	var ui=g.ui
	g.sim.remember_line("圣诞","Nobi","回看这句。")
	g.ui.render()
	await check_walk_layout("厨房")
	await check_shutter("kitchen","厨房")
	var actor:Dictionary=g.sim.actor()
	for place in ["家门口","后院菜园"]:
		var target:Array=g.sim.Plan.PLACES[place]
		for i in 5:
			g.sim.clear(i)
			var a:Dictionary=g.sim.people[i]
			a.zone=target[0]
			a.p=g.sim.position_for(a.zone,Vector2(target[1],target[2]),i)
		g._update_view()
		ui.render()
		await check_walk_layout("街上" if actor.zone==0 else "菜园")
		await check_shutter("street" if actor.zone==0 else "garden","街上" if actor.zone==0 else "菜园")
		if actor.zone==0:
			await check_walk_drive("街上摇杆跑步")
			await check_pair_stability("街上")
	# 使用最长一类打烊提示，外加模拟刘海留白。
	var shop:int=g.Shops.LAUNDRY
	actor.zone=shop
	actor.p=g.Shops.landing(shop)
	g.sim.minutes=1262.
	g.sim.flash_until=0.
	g._update_view()
	ui.render()
	await frames()
	var badge:Label=ui.touch.hours_label
	var log:Button=g.story_log.entry
	check(g.sim.days.daily_home() and not g.sim.story_log.is_empty() and not log.is_visible_in_tree(),"日常旧档有回忆也不常驻演出总览")
	check(badge.is_visible_in_tree() and "已打烊" in badge.text and not g.eve.start("photo"),"日常只看店内打烊，不进圣诞近景")
	await shot("hours-daily")
	# 保持同一间店、同一时刻和同一条记录，仅切到通关后自由活动的测试条件。
	g.tale.st.key="end"
	g._update_view()
	ui.render()
	g.story_log.refresh_entry()
	await frames()
	check(not g.sim.days.daily_home() and not g.tale.guiding(),"故事通关后可自由回看")
	check(is_instance_valid(badge) and badge.is_visible_in_tree() and "已打烊" in badge.text and log.is_visible_in_tree(),"店内同时显示打烊提示和回顾")
	check(not rect(badge).intersects(rect(log)) and not rect(badge).intersects(rect(ui.compact)),"打烊提示不碰菜单和演出总览")
	check(area.encloses(rect(badge)) and area.encloses(rect(log)),"营业提示、总览在屏内")
	await shot("hours")
	await check_walk_layout("店内")
	await check_shutter("shop","店内")
	await check_pair_stability("店内")
	ui.touch.pad=88.
	ui.touch.safe_top=28.
	ui.touch.place_hours(ui,area.size)
	g.story_log.refresh_entry()
	await frames()
	await check_walk_layout("店内安全区")
	check(rect(log).position.y>=28. and rect(log).end.x<=area.end.x-88.,"演出总览避让模拟安全区")
	ui.touch.layout(ui)
	await frames()

func wait_hold()->void:
	var until:int=Time.get_ticks_msec()+g.tale.sleigh.HOLD_MS+20
	while Time.get_ticks_msec()<until:
		g._process(.02)
		await process_frame
	# 过线的这一帧才刷新进度条，等待期间主场景已关闭自动处理。
	g._process(.02)

func flight_checks()->void:
	var flight=g.tale.sleigh
	flight.play(true)
	for i in 91:g._process(.05)
	await frames()
	var center:=rect(flight.skip).get_center()
	for b in [flight.leave,flight.hold,flight.skip]:
		var box:=rect(b)
		check(box.size.y>=68. and area.encloses(box) and box.position.x>=g.ui.touch.pad and box.end.x<=area.end.x-g.ui.touch.pad+1.,"雪橇按钮安全区和高度 "+b.text)
	check(not rect(flight.skip).intersects(rect(flight.hold)) and flight.ribbon.modulate.a>.9,"短片按钮分开且清晰")
	await shot("sleigh")
	tap(flight.skip)
	key(KEY_F,true)
	key(KEY_F,false)
	mouse(center,true)
	mouse(center,false)
	check(flight.active and flight._pointer==flight.IDLE,"短点、轻按 F 和单击都不跳过")
	touch(center,true)
	var drag:=InputEventScreenDrag.new()
	drag.index=1
	drag.position=center-Vector2(0.,130.)
	root.push_input(drag,true)
	touch(center,false)
	check(flight.active and not flight.progress.visible,"移出后返回释放不误跳")
	touch(center,true)
	touch(center,false,1,true)
	check(flight.active and flight._pointer==flight.IDLE,"系统取消触点后不误跳")
	touch(center,true)
	touch(center,true,2)
	touch(center,false,2)
	touch(center,false)
	check(flight.active and flight._pointer==flight.IDLE,"双指取消长按")
	touch(center,true)
	g._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	touch(center,false)
	check(flight.active and flight.paused and not flight.progress.visible,"切到后台暂停并取消长按")
	tap(flight.hold)
	check(flight.active and not flight.paused,"触摸继续")
	touch(center,true)
	await wait_hold()
	check(flight.active and flight.progress.visible and "松开" in flight.skip.text,"到时松开前仍未跳过")
	await shot("hold")
	touch(center,false)
	check(not flight.active and g.ui.visible and not g.closing,"触摸长按松开后退出重看")
	flight.play(true)
	g._process(.1)
	key(KEY_ENTER,true)
	await wait_hold()
	key(KEY_ENTER,false)
	check(not flight.active,"键盘长按松开后退出重看")
	flight.play(true)
	await frames()
	mouse(rect(flight.skip).get_center(),true)
	await wait_hold()
	mouse(rect(flight.skip).get_center(),false)
	check(not flight.active,"鼠标长按后松开同样可用")
	flight.play(true)
	g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not flight.active and not g.closing,"安卓返回只退短片")
	check(g.eve.start("photo"),"回到近景")
	g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not g.eve.active and not g.closing,"安卓返回只退近景")
	await prompt_checks()

func prompt_checks()->void:
	var flight=g.tale.sleigh
	g.user_save="user://sleigh-existing.cfg"
	check(g.sim.save_at(g.user_save),"先留下另一份手动档")
	var digest:=FileAccess.get_sha256(g.user_save)
	flight.play(false)
	g._process(.1)
	await frames()
	var spot:=rect(flight.skip).get_center()
	var stamp:float=flight.elapsed
	touch(spot,true)
	key(KEY_S,true,true)
	key(KEY_S,false,true)
	await frames()
	check(g.confirming_save() and not flight.progress.visible,"覆盖询问取消之前的长按")
	for i in 30:g._process(.08)
	touch(spot,false)
	touch(spot,true)
	check(g.confirming_save() and flight.active and flight.elapsed==stamp and not flight.progress.visible,"等待覆盖时不播放、不穿透")
	touch(spot,false)
	g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not g.confirming_save() and flight.active and not g.closing and g._manual_expected==null,"安卓返回先取消覆盖，留在短片")
	g._process(.08)
	check(flight.elapsed>stamp and FileAccess.get_sha256(g.user_save)==digest,"可以接着看且未改原档")
	key(KEY_S,true,true)
	key(KEY_S,false,true)
	check(g.confirming_save(),"再保存仍需确认")
	key(KEY_ESCAPE,true)
	key(KEY_ESCAPE,false)
	check(not g.confirming_save() and flight.active and FileAccess.get_sha256(g.user_save)==digest,"Esc 同样只取消覆盖")
	g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not flight.active and not g.closing,"再次返回才退短片")

func run()->void:
	if DisplayServer.get_name()=="headless":root.size=Vector2i(1440,648)
	if DisplayServer.get_name()=="headless":await frames()
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	await frames()
	check_sizes()
	g.tale.begin_daily()
	g._update_view()
	g.ui.render()
	area=root.get_visible_rect()
	await shutter_checks()
	await flight_checks()
	g.queue_free()
	await frames()
	print("MOBILE_CONTROLS ",total," checks, ",fail," failures")
	quit(int(fail>0))
