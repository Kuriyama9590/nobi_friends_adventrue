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

func check_shutter(name:String)->void:
	var ui=g.ui
	var shutter:Button=ui.touch.shutter
	await frames()
	check(shutter.is_visible_in_tree() and area.encloses(rect(shutter)),name+" 可直接拍照")
	for b in [ui.touch.first,ui.touch.sit,ui.touch.door]:
		if b.is_visible_in_tree():check(not rect(shutter).intersects(rect(b)) and area.encloses(rect(b)),name+" 不挤压 "+b.text)
	await shot(name)
	var before:int=g.sim.days.photos.size()
	var digest:=""
	if shots and name in ["kitchen","street"]:
		g.user_save="user://photo-"+name+".cfg"
		if name=="kitchen":
			check(g.sim.save_at(g.user_save),"为拍照准备另一份存档")
			digest=FileAccess.get_sha256(g.user_save)
	tap(shutter)
	if shots:
		check(g.snapping and not ui.visible and not g.story_log.entry.visible,"拍照瞬间不带菜单、回顾")
		if name in ["kitchen","street"]:
			g.save_game()
			check(g.save_after_photo and not g.confirming_save(),"同帧手动保存等待冲印 "+name)
		await frames()
		check(g.sim.days.photos.size()==before+1 and not g.snapping and ui.visible,name+" 拍摄后回到原画面")
		if g.sim.days.photos.size()>before:
			var path:String=g.photo_path(g.sim.days.photos[0].id)
			var img:=Image.load_from_file(ProjectSettings.globalize_path(path))
			check(img!=null and img.get_size()==root.size,"照片按屏幕尺寸保存")
			if name=="kitchen":
				check(g.confirming_save() and not g.save_after_photo and FileAccess.get_sha256(g.user_save)==digest,"冲印后先询问，不写旧档")
				g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
				check(not g.confirming_save() and FileAccess.get_sha256(g.user_save)==digest,"取消覆盖保留原档")
			elif name=="street":
				var loaded=g.Sim.new(g.district.get_meta("paths"))
				check(not g.save_after_photo and loaded.read_at(g.user_save) and loaded.days.photos==g.sim.days.photos,"冲印后写入新档，重读含最新照片")
	else:
		check(g.sim.message.contains("图形试玩"),"无头模式确认点中快门，不伪造照片")
		await frames()

func shutter_checks()->void:
	g.sim.remember_line("圣诞","Nobi","回看这句。")
	g.ui.render()
	await check_shutter("kitchen")
	var ui=g.ui
	tap(ui.compact)
	await frames()
	check(ui.expanded and not ui.touch.shutter.is_visible_in_tree(),"打开菜单收起快门")
	ui.toggle_menu()
	ui.render()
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
		await check_shutter("street" if actor.zone==0 else "garden")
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
	check(is_instance_valid(badge) and badge.is_visible_in_tree() and "已打烊" in badge.text and log.is_visible_in_tree(),"店内同时显示打烊提示和回顾")
	check(not rect(badge).intersects(rect(log)) and not rect(badge).intersects(rect(ui.compact)),"打烊提示不碰菜单和演出总览")
	check(area.encloses(rect(badge)) and area.encloses(rect(log)),"营业提示、总览在屏内")
	await shot("hours")
	await check_shutter("shop")
	ui.touch.pad=88.
	ui.touch.safe_top=28.
	await frames()
	check(rect(log).position.y>=28. and rect(log).end.x<=area.end.x-88.,"演出总览避让模拟安全区")
	ui.touch.layout(ui)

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
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	await process_frame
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
