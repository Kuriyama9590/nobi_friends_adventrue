extends SceneTree
## 后台触屏操作回归：摇杆、跑步、环视、捏合、取消、弹窗接管和伙伴互动。
var app
var fail:=0
var total:=0
var open_point:=Vector2.ZERO
var display_size:=Vector2.ZERO

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var expected:=OS.get_environment("NOBI_TOUCH_WALK_USER").replace("\\","/").to_lower()
	var actual:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if "--touch-walk-test" not in flags or "--touch-preview" not in flags or AudioServer.get_driver_name()!="Dummy" or DisplayServer.get_name()!="headless" or expected=="" or not actual.begins_with(expected):
		printerr("只允许独立 user://、后台 headless、Dummy 与 --touch-preview 运行")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String,detail:Variant=null)->void:
	total+=1
	if not ok:
		fail+=1
		print("FAIL ",label," ",detail if detail!=null else "")
	else:
		print("PASS ",label)

func frames(count:=2)->void:
	for i in count:await process_frame

func touch(at:Vector2,down:bool,index:=1,canceled:=false)->void:
	var event:=InputEventScreenTouch.new()
	event.index=index
	event.position=at
	event.pressed=down
	event.canceled=canceled
	root.push_input(event,true)

func drag(at:Vector2,relative:Vector2,index:=1)->void:
	var event:=InputEventScreenDrag.new()
	event.index=index
	event.position=at
	event.relative=relative
	root.push_input(event,true)

func rect(control:Control)->Rect2:
	return control.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,control.size)

func mouse_press(at:Vector2,pressed:bool)->void:
	var event:=InputEventMouseButton.new()
	event.device=InputEvent.DEVICE_ID_EMULATION
	event.position=at
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=pressed
	root.push_input(event,true)

func mouse_move(at:Vector2,relative:Vector2)->void:
	var event:=InputEventMouseMotion.new()
	event.device=InputEvent.DEVICE_ID_EMULATION
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	event.position=at
	event.relative=relative
	root.push_input(event,true)

func contact_is_clear(game)->bool:
	return not game.pointing and game.contact.touch_id==-1 and game.contact.fingers.is_empty() and not game.contact.multiple

func release_free_contact(game,index:int)->void:
	touch(Vector2.ZERO,false,index)
	game.contact.cancel(game)
	game.contact.touch_id=-1
	game.pointing=false
	game.dragged=false
	app.clear_gesture()

func isolate_ground(game)->void:
	await frames(2)
	place(open_point)
	game.contact.fingers.clear()
	game.contact.multiple=false
	game.dragged=false
	game.touch_drag=false
	game.queued=false
	game.orbit_left=false
	game.clear_gesture()
	game._process(.01)

func find_ground_screen(game,view:Control)->Vector2:
	for radius in [1.3,1.9,2.5,3.2,4.0]:
		for step in 16:
			var angle:=TAU*float(step)/16.0
			var world:Vector2=open_point+Vector2(cos(angle),sin(angle))*float(radius)
			if not game.sim.nav.allows(0,world) or not game.sim.nav.clear(0,world-Vector2(.9,0),world+Vector2(.9,0)):continue
			var screen:Vector2=game.camera.unproject_position(Vector3(world.x,game.sim.nav.ground(0,world),world.y))
			if screen.distance_to(view.stick_center)<=view.stick_radius+8. or screen.distance_to(view.run_center)<=view.run_radius+8.:continue
			if not game.contact.pick(game,screen).is_empty():continue
			return screen
	return Vector2.INF

func wait_until_guard_ends(target:int)->void:
	while Time.get_ticks_msec()<target:
		await create_timer(.01,true,false,true).timeout
	await frames(2)
	app._process(.01)

func clear_touch()->void:
	for index in [1,2,3,4]:
		touch(Vector2(640,400),false,index)

func find_open_point()->Vector2:
	for z in range(-48,26,2):
		for x in range(-72,48,2):
			var at:=Vector2(x,z)
			if app.sim.nav.allows(0,at) and app.sim.nav.clear(0,at-Vector2(.9,0),at+Vector2(.9,0)):
				return at
	return Vector2(-49,-20)

func place(at:Vector2)->void:
	clear_touch()
	app.held.clear()
	app.clear_gesture()
	app.contact.cancel(app)
	app.contact.touch_id=-1
	app.pointing=false
	app.ui.expanded=false
	app.ui.page=""
	app.ui.panel.hide()
	app.ui.tray.hide()
	app.ui.journal_shade.hide()
	app.sim.pace=1.
	app.sim.story=0.
	app.sim.meeting=false
	app.sim.manual=false
	app.sim.history.clear()
	for i in 5:
		app.sim.clear(i)
		app.sim.people[i].zone=0
		app.sim.people[i].p=app.sim.position_for(0,at,i)
		app.sim.people[i].face=0.
	app.sim.selected=0
	app.sim.actor().p=at
	app.yaw=0.
	app.north.active=""
	app.stop_motion=false
	app.snapping=false
	app._update_view(0.)
	app.ui.render()
	app.touch_walk.frame(app,0.)

func animate_stick(stick_pos:Vector2,index:=1)->Vector2:
	touch(app.touch_walk.view.stick_center,true,index)
	var at:=stick_pos
	drag(at,at-app.touch_walk.view.stick_center,index)
	return at

func circle_hits_rect(center:Vector2,radius:float,box:Rect2)->bool:
	var near:=Vector2(clampf(center.x,box.position.x,box.end.x),clampf(center.y,box.position.y,box.end.y))
	return center.distance_to(near)<radius

func no_orders()->bool:
	for person in app.sim.people:
		if not person.tasks.is_empty() or not person.path.is_empty():return false
	return true

func camera_checks(ground:Vector2,view:Control)->void:
	var walk=app.touch_walk
	var swipe:=Vector2(78,-44)
	var start:Vector2=app.sim.actor().p
	var height:float=app.height_m
	check(not app.can_toggle_ground() and not app.allow_ground,"手机不提供点地开关")
	app.toggle_ground()
	check(not app.allow_ground,"手机调用开关也不启用点地")
	app.allow_ground=true
	check(not app.direct(ground,false,true) and no_orders(),"旧设置打开时直接调用寻路也不下单")
	touch(ground,true,6)
	check(app.pointing and app.contact.touch_id==6,"地面按下保留短点交互判定")
	touch(ground,false,6)
	check(contact_is_clear(app) and no_orders(),"点地不创建领队及同行路线")
	touch(ground,true,6)
	drag(ground+Vector2(6,0),Vector2(6,0),6)
	check(is_zero_approx(app.yaw) and no_orders(),"手指轻颤不转镜")
	drag(ground+swipe,swipe-Vector2(6,0),6)
	check(app.yaw<-.4 and app.height_m>height and app.orbit_left and no_orders(),"单指横纵拖动环视且不下单")
	touch(ground+swipe,false,6)
	app._process(.05)
	check(contact_is_clear(app) and no_orders() and app.sim.actor().p==start,"松手后没有自动寻路或位移")
	app.allow_ground=false

	place(open_point)
	app.contact.last_screen=-1
	mouse_press(ground,true)
	mouse_press(ground,false)
	check(no_orders() and not app.pointing,"单独到达的模拟鼠标点地无效")
	mouse_press(ground,true)
	mouse_move(ground+swipe,swipe)
	mouse_press(ground+swipe,false)
	check(is_equal_approx(app.yaw,-swipe.x*.007) and no_orders(),"单独到达的模拟鼠标拖动只环视")
	app.yaw=0.
	mouse_press(ground,true)
	touch(ground,true,0)
	mouse_move(ground+swipe,swipe)
	drag(ground+swipe,swipe,0)
	mouse_press(ground+swipe,false)
	touch(ground+swipe,false,0)
	check(is_equal_approx(app.yaw,-swipe.x*.007) and no_orders() and contact_is_clear(app),"模拟鼠标先到也只环视一次")

	var a:=display_size*.5-Vector2(110,0)
	var b:=a+Vector2(220,0)
	var out:=b+Vector2(90,0)
	place(open_point)
	app.reset_camera()
	var shifted:=a+Vector2(70,0)
	touch(a,true,1)
	drag(shifted,shifted-a,1)
	touch(b,true,2)
	var turn:float=app.yaw
	var reach:float=app.distance
	drag(shifted,Vector2.ZERO,1)
	check(is_equal_approx(app.distance,reach) and is_equal_approx(app.yaw,turn),"单指转镜接双指时不跳变")
	drag(out,out-b,2)
	check(app.distance<reach and is_equal_approx(app.yaw,turn),"缩放从当前两指间距开始")
	touch(out,false,2)
	touch(shifted,false,1)
	place(open_point)
	app.reset_camera()
	touch(a,true,5)
	touch(view.stick_center,true,5)
	check(walk.stick_finger==5 and contact_is_clear(app),"摇杆复用漏抬的镜头触点时清除旧指向")
	touch(b,true,6)
	drag(out,out-b,6)
	touch(out,false,6)
	touch(view.stick_center,false,5)
	check(app.yaw<-.4 and contact_is_clear(app) and no_orders(),"复用后另一指可正常环视")
	place(open_point)
	touch(a,true,1)
	touch(b,true,2)
	var before_pause:float=app.distance
	app.pause_game()
	walk.frame(app)
	app.pause_game()
	drag(out,out-b,2)
	touch(out,false,2)
	touch(a,false,1)
	check(is_equal_approx(app.distance,before_pause) and contact_is_clear(app),"暂停后恢复不沿用暂停前的双指间距")
	touch(a,true,1)
	app.pause_game()
	walk.frame(app)
	drag(a+swipe,swipe,1)
	app.pause_game()
	walk.frame(app)
	drag(a+swipe+Vector2.RIGHT,Vector2.RIGHT,1)
	touch(a+swipe+Vector2.RIGHT,false,1)
	check(is_zero_approx(app.yaw) and contact_is_clear(app),"暂停期间的单指位移不会带到恢复后的转镜")
	app.reset_camera()
	app.slide_height(.48)
	var low_distance:float=app.distance
	touch(a,true,1)
	touch(b,true,2)
	drag(b-Vector2.RIGHT,-Vector2.RIGHT,2)
	check(app.distance>low_distance and absf(app.height_m-.48)<.01,"低机位双指微调不弹高")
	touch(a,false,1)
	touch(b-Vector2.RIGHT,false,2)
	app.reset_camera()
	touch(a,true,1)
	touch(b,true,2)
	touch(b,false,2)
	drag(a+swipe,swipe,1)
	touch(a+swipe,false,1)
	check(is_zero_approx(app.yaw) and contact_is_clear(app) and no_orders(),"先抬第二指也不让第一指误操作")
	touch(a,true,1)
	touch(a,true,1,true)
	check(contact_is_clear(app) and no_orders(),"取消标记优先于按下标记")
	for mode in ["街头","斜俯","俯看","室内"]:
		place(open_point)
		app.reset_camera()
		app.oblique=mode=="斜俯"
		app.bird=mode=="俯看"
		if mode=="室内":app.sim.actor().zone=1
		var field:="bird_distance" if app.bird else ("map_span" if app.oblique else "distance")
		var initial:float=app.get(field)
		touch(a,true,0)
		touch(b,true,9)
		drag(out,out-b,9)
		check(app.get(field)<initial and not app.pointing and is_zero_approx(app.yaw),mode+" 双指张开拉近且不旋转")
		drag(b,b-out,9)
		check(is_equal_approx(app.get(field),initial),mode+" 捏合拉远")
		touch(a,false,0,mode=="俯看")
		drag(b+swipe,swipe,9)
		touch(b+swipe,false,9)
		check(contact_is_clear(app) and no_orders() and is_zero_approx(app.yaw) and is_equal_approx(app.get(field),initial),mode+" 剩余手指不会误触、转镜或走动")
	app.reset_camera()
	place(open_point)
	animate_stick(view.stick_center+Vector2(view.stick_radius,0),1)
	touch(view.run_center,true,2)
	touch(a,true,3)
	drag(a+swipe,swipe,3)
	app._process(.05)
	check(walk.running and walk.move_axis().x>.9 and app.sim.actor().p.distance_to(start)>.15 and app.yaw<-.4,"边推摇杆边跑步时第三指环视")
	var d:float=app.distance
	touch(b,true,4)
	drag(out,out-b,4)
	check(app.distance<d and walk.running and walk.stick_finger==1,"跑步和摇杆不计入镜头双指")
	touch(out,false,4,true)
	touch(a+swipe,false,3)
	check(contact_is_clear(app) and walk.running and walk.stick_finger==1,"取消镜头触点不松开摇杆与跑步")
	touch(view.run_center,false,2)
	touch(view.stick_center,false,1)

	place(open_point)
	d=app.distance
	touch(a,true,3)
	touch(b,true,4)
	app.ui.show_page("生活")
	drag(out,out-b,4)
	app.ui.show_page("")
	drag(b,b-out,4)
	touch(b,false,4)
	touch(a,false,3)
	check(is_equal_approx(app.distance,d) and contact_is_clear(app),"面板打断捏合后旧手指不能继续缩放")
	touch(a,true,3)
	touch(b,true,4)
	app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	drag(out,out-b,4)
	check(is_equal_approx(app.distance,d) and contact_is_clear(app),"失焦打断捏合和后续拖动")
	app.reset_camera()

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	app.ui.motion_off=true
	display_size=root.get_visible_rect().size
	open_point=find_open_point()
	place(open_point)
	var ui=app.ui
	var walk=app.touch_walk
	var view:Control=walk.view
	var stick_edge:Vector2=view.stick_center+Vector2(view.stick_radius*.92,0.)
	var initial_offset:Vector2=ui.offset
	check(ui.phone and view is Control and view.get_parent()==ui,"触屏视图由 life 逻辑装配到 UI",str(view))
	if not view is Control:
		finish()
		return
	check(view.mouse_filter==Control.MOUSE_FILTER_IGNORE,"视图不改写事件命中")
	check(view.stick_radius>0. and view.run_radius>0.,"摇杆与跑步半径有效",[view.stick_radius,view.run_radius])
	check(view.stick_center.is_finite() and view.run_center.is_finite(),"视图中心是有限视口坐标",[view.stick_center,view.run_center])
	check(view.stick_center.x<display_size.x*.5 and view.run_center.x>display_size.x*.5,"摇杆在左、跑步在右",[display_size,view.stick_center,view.run_center])
	check(view.stick_center.distance_to(view.run_center)>view.stick_radius+view.run_radius,"两个圆盘互不相交",view.stick_center.distance_to(view.run_center))
	var action_box:=rect(ui.touch.actions)
	check(action_box.size.x>0. and action_box.size.y>0.,"既有右下操作排已布局",action_box)
	check(not circle_hits_rect(view.run_center,view.run_radius,action_box),"右下跑步与既有操作排分开",[view.run_center,view.run_radius,action_box])
	if ui.touch.first.is_visible_in_tree():
		check(not circle_hits_rect(view.run_center,view.run_radius,rect(ui.touch.first)),"跑步不压情境互动键")
	check(walk.enabled and ui.touch.actions.visible,"自由行走时操作层可用")

	app.sim.order(0,open_point+Vector2(.8,0),"旧路径")
	check(app.sim.actor().tasks.size()==1 and app.sim.actor().tasks[0].goal.distance_to(app.sim.actor().p)>.2,"放入一条可打断路径")
	var p0:Vector2=app.sim.actor().p
	touch(view.stick_center,true,1)
	check(walk.stick_finger==1 and walk.axis==Vector2.ZERO,"摇杆按下捕获手指")
	var edge:Vector2=view.stick_center+Vector2(view.stick_radius*1.35,0.)
	drag(edge,edge-view.stick_center,1)
	check(walk.axis.x>.99 and absf(walk.axis.y)<.001 and walk.axis.length()<=1.001,"拖出圆外按圆夹紧",walk.axis)
	var walk_p0:Vector2=app.sim.actor().p
	app._process(.05)
	var walk_step:float=app.sim.actor().p.distance_to(walk_p0)
	check(walk_step>.05,"摇杆产生真实位移",walk_step)
	check(app.sim.actor().tasks.is_empty() and app.sim.manual,"摇杆走动打断旧路径")

	touch(view.run_center,true,2)
	check(walk.stick_finger==1 and walk.run_finger==2 and walk.running,"左摇杆与右跑步多指同时按住")
	check(app.contact.touch_id==-1,"摇杆与跑步手指不污染点地触点")
	var run_p0:Vector2=app.sim.actor().p
	app._process(.05)
	var run_step:float=app.sim.actor().p.distance_to(run_p0)
	check(run_step>walk_step*1.65,"按住跑步键实际加速",[walk_step,run_step])
	check(app.sim.actor().p.x>p0.x+.15,"屏幕右推对应角色向右移动",app.sim.actor().p)

	touch(view.stick_center+Vector2(0,0),false,1)
	check(walk.stick_finger==-1 and walk.axis==Vector2.ZERO and walk.running,"先松摇杆立即停走")
	var stopped:Vector2=app.sim.actor().p
	app._process(.05)
	check(app.sim.actor().p.distance_to(stopped)<.001,"松摇杆后不残留位移")
	touch(view.run_center,false,2)
	check(walk.run_finger==-1 and not walk.running,"再松跑步键清除按住状态")

	touch(view.stick_center,true,3)
	touch(view.run_center,true,4)
	touch(view.run_center,false,4,true)
	check(walk.run_finger==-1 and not walk.running and walk.stick_finger==3,"系统取消单个触点只清对应按键")
	touch(view.stick_center,false,3,true)
	check(walk.stick_finger==-1 and walk.axis==Vector2.ZERO,"系统取消摇杆清轴")

	var outside_stick:Vector2=view.stick_center+Vector2(view.stick_radius+8.,0.)
	touch(outside_stick,true,5)
	check(walk.stick_finger==-1,"圆外触摸不捕获")
	touch(outside_stick,false,5)

	place(open_point)
	touch(view.stick_center,true,0)
	var zero_edge:Vector2=view.stick_center+Vector2(view.stick_radius*.9,0.)
	drag(zero_edge,zero_edge-view.stick_center,0)
	check(walk.stick_finger==0 and walk.axis.x>.85,"摇杆接受 index=0")
	touch(view.stick_center,false,0)
	touch(view.run_center,true,0)
	check(walk.run_finger==0 and walk.running,"跑步接受 index=0")
	touch(view.run_center,false,0)

	place(open_point)
	animate_stick(stick_edge,1)
	var duplicate_stick:Vector2=view.stick_center+Vector2(view.stick_radius*.5,-view.stick_radius*.35)
	touch(duplicate_stick,true,2)
	check(walk.stick_finger==1 and not app.pointing and app.contact.touch_id==-1 and app.contact.target.is_empty(),"同摇杆第二指不穿透",[walk.stick_finger,app.pointing,app.contact.touch_id,app.contact.target])
	touch(duplicate_stick,false,2)
	app._process(.02)
	check(app.sim.actor().tasks.is_empty(),"同摇杆第二指不提交点地",app.sim.actor().tasks)
	touch(view.stick_center,false,1)

	place(open_point)
	touch(view.run_center,true,1)
	var duplicate_run:Vector2=view.run_center+Vector2(view.run_radius*.45,-view.run_radius*.35)
	touch(duplicate_run,true,2)
	check(walk.run_finger==1 and not app.pointing and app.contact.touch_id==-1 and app.contact.target.is_empty(),"同跑步第二指不穿透",[walk.run_finger,app.pointing,app.contact.touch_id,app.contact.target])
	touch(duplicate_run,false,2)
	touch(view.run_center,false,1)

	place(open_point)
	app.near_name="互动测试"
	ui.render()
	if ui.touch.first.is_visible_in_tree():
		animate_stick(stick_edge,1)
		var interact_at:=rect(ui.touch.first).get_center()
		touch(interact_at,true,2)
		touch(interact_at,false,2)
		app._process(.02)
		check(ui.page=="生活" and walk.stick_finger==-1 and walk.axis==Vector2.ZERO,"摇杆在途时另一指松手触发互动并收杆",[ui.page,walk.stick_finger,walk.axis])
		check(app.contact.touch_id==-1 and not app.contact.fingers.has(2),"互动释放不残留普通触点",[app.contact.touch_id,app.contact.fingers])
		ui.show_page("")
		app._process(.02)

	await isolate_ground(app)
	var ground_at:=find_ground_screen(app,view)
	if ground_at.is_finite():
		camera_checks(ground_at,view)
	else:
		check(false,"点地测试点不应落在操作圆盘内",ground_at)

	place(open_point)
	var pet_screen:=Vector2.INF
	var pet_id:=-1
	for id in range(1,5):
		var model:Node3D=app.art.models[id]
		var head:Node3D=model.parts["head"]
		if not model.is_visible_in_tree() or app.camera.is_position_behind(head.global_position):continue
		var at:Vector2=app.camera.unproject_position(head.global_position)
		if at.distance_to(view.stick_center)<=view.stick_radius+12. or at.distance_to(view.run_center)<=view.run_radius+12.:continue
		if app.contact.pick(app,at).get("id",-1)==id:
			pet_screen=at
			pet_id=id
			break
	check(pet_id>=0,"找到可揉的可见伙伴",pet_id)
	if pet_id>=0:
		touch(pet_screen,true,7)
		check(app.pointing and app.contact.touch_id==7 and not app.contact.target.is_empty(),"伙伴触摸仍进入揉搓判定",app.contact.target)
		for i in 10:app._process(.05)
		check(app.art.moments.petting or app.contact.captured,"长按后仍触发揉伙伴",[app.art.moments.petting,app.contact.captured])
		touch(pet_screen,false,7)
		check(app.contact.target.is_empty(),"松手释放伙伴触摸")

	place(open_point)
	stick_edge=view.stick_center+Vector2(view.stick_radius*.92,0.)
	animate_stick(stick_edge,1)
	touch(view.run_center,true,2)
	check(walk.stick_finger==1 and walk.run_finger==2 and walk.running,"弹窗接管前双指在途")
	ui.show_page("生活")
	app._process(.05)
	check(ui.page=="生活" and walk.stick_finger==-1 and walk.run_finger==-1 and walk.axis==Vector2.ZERO and not walk.running,"页面弹窗接管并清空双指")
	var before_blocked:Vector2=app.sim.actor().p
	app._process(.05)
	check(app.sim.actor().p.distance_to(before_blocked)<.001,"弹窗内摇杆不驱动角色")
	touch(view.stick_center,true,3)
	check(walk.stick_finger==-1,"弹窗打开时摇杆区触摸不被逻辑抢占")
	touch(view.stick_center,false,3)
	clear_touch()
	ui.show_page("")
	app._process(.05)
	check(walk.enabled,"关闭页面后恢复操作")

	place(open_point)
	animate_stick(stick_edge,1)
	touch(view.run_center,true,2)
	var compact_at:=rect(ui.compact).get_center()
	touch(compact_at,true,9)
	touch(compact_at,false,9)
	app._process(.05)
	check(ui.expanded,"点击菜单键不被摇杆/跑步逻辑抢走")
	check(walk.stick_finger==-1 and walk.run_finger==-1 and walk.axis==Vector2.ZERO,"菜单展开即取消在途行走")
	touch(view.stick_center,true,3)
	check(walk.stick_finger==-1,"菜单展开时摇杆区不抢占菜单")
	touch(view.stick_center,false,3)
	clear_touch()
	ui.toggle_menu()
	app._process(.05)
	check(not ui.expanded and walk.enabled,"收起菜单恢复行走")

	place(open_point)
	animate_stick(stick_edge,1)
	touch(view.run_center,true,2)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(walk.stick_finger==-1 and walk.run_finger==-1 and walk.axis==Vector2.ZERO and not walk.running,"应用失焦取消双指与跑步")
	clear_touch()
	app._process(.05)
	animate_stick(stick_edge,3)
	touch(view.run_center,true,4)
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(walk.stick_finger==-1 and walk.run_finger==-1 and walk.axis==Vector2.ZERO and not walk.running,"应用暂停取消双指与跑步")
	clear_touch()
	app._process(.05)

	place(open_point)
	var focus_ground:Vector2=app.camera.unproject_position(Vector3(open_point.x+.8,app.sim.nav.ground(0,open_point+Vector2(.8,0)),open_point.y+0.))
	if focus_ground.distance_to(view.stick_center)>view.stick_radius+8. and focus_ground.distance_to(view.run_center)>view.run_radius+8.:
		touch(focus_ground,true,7)
		check(app.pointing and app.contact.touch_id==7,"窗口失焦前普通触点在途")
		app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		check(contact_is_clear(app) and walk.stick_finger==-1,"窗口失焦清除普通触点",[app.pointing,app.contact.touch_id,app.contact.fingers,walk.stick_finger])
		if app.contact.touch_id==7:release_free_contact(app,7)
		clear_touch()
		app._process(.02)

		touch(focus_ground,true,8)
		check(app.pointing and app.contact.touch_id==8,"暂停前普通触点在途")
		app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check(contact_is_clear(app) and walk.stick_finger==-1,"暂停清除普通触点",[app.pointing,app.contact.touch_id,app.contact.fingers,walk.stick_finger])
		if app.contact.touch_id==8:release_free_contact(app,8)
		clear_touch()
		app._process(.02)
	else:
		check(false,"失焦触点测试点不应落在操作圆盘内",focus_ground)

	place(open_point)
	app.sim.story_log.append(["触控回归","Nobi","剧情回顾关闭后仍守住 220ms。"])
	app.story_log.open()
	check(app.story_log.opened,"剧情回顾可打开",app.sim.story_log)
	app.story_log.close()
	touch(view.stick_center,true,5)
	check(walk.stick_finger==-1 and not walk.enabled,"剧情回顾关闭 220ms 内不接管",[app.story_log.guard_until,walk.stick_finger,walk.enabled])
	touch(view.stick_center,false,5)
	app._process(.02)
	await wait_until_guard_ends(app.story_log.guard_until)
	var guard_now:=Time.get_ticks_msec()
	touch(view.stick_center,true,5)
	check(walk.stick_finger==5 and walk.enabled,"剧情回顾守护结束后恢复摇杆",[walk.stick_finger,walk.enabled,app.story_log.guard_until,guard_now,guard_now-app.story_log.guard_until])
	touch(view.stick_center,false,5)
	app._process(.02)

	place(open_point)
	ui.motion_off=false
	ui.show_page("手帐")
	await frames(3)
	check(ui.page=="手帐","手帐可打开",ui.page)
	ui.show_page("")
	touch(view.stick_center,true,5)
	check(walk.stick_finger==-1 and not walk.enabled,"手帐退场期不提前接管",[ui.visible_page,ui.panel.visible,walk.stick_finger,walk.enabled])
	touch(view.stick_center,false,5)
	app._process(.02)
	await create_timer(.25,true,false,true).timeout
	app._process(.02)
	touch(view.stick_center,true,5)
	check(walk.stick_finger==5 and walk.enabled,"手帐退场结束后恢复摇杆",[ui.visible_page,walk.stick_finger,walk.enabled])
	touch(view.stick_center,false,5)
	app._process(.02)
	ui.motion_off=true

	place(open_point)
	app.near_name="互动测试"
	ui.render()
	check(ui.touch.first is Button and ui.touch.first.is_visible_in_tree(),"沿用既有情境互动按钮")
	if ui.touch.first.is_visible_in_tree():
		var interact_at:=rect(ui.touch.first).get_center()
		touch(interact_at,true,8)
		check(walk.stick_finger==-1 and walk.run_finger==-1,"点互动键不被盘面捕获")
		touch(interact_at,false,8)
		check(ui.page=="生活","既有情境互动按钮仍执行原回调",ui.page)
		ui.show_page("")
		app._process(.05)

	var emu:=InputEventMouseButton.new()
	emu.device=InputEvent.DEVICE_ID_EMULATION
	emu.position=view.stick_center
	emu.button_index=MOUSE_BUTTON_LEFT
	emu.pressed=false
	touch(view.stick_center,true,5)
	touch(view.stick_center,false,5)
	check(walk.suppresses_mouse(emu),"触控模拟鼠标不会穿透成点地")
	clear_touch()

	place(open_point)
	var first_touch_edge:Vector2=view.stick_center+Vector2(view.stick_radius*.88,0.)
	mouse_press(view.stick_center,true)
	touch(view.stick_center,true,5)
	mouse_move(first_touch_edge,first_touch_edge-view.stick_center)
	drag(first_touch_edge,first_touch_edge-view.stick_center,5)
	check(walk.stick_finger==5 and walk.axis.x>.85,"index=5 捕获圆盘触点",[walk.stick_finger,walk.axis])
	mouse_press(view.stick_center,false)
	touch(view.stick_center,false,5)
	app._process(.02)
	check(not app.pointing and app.contact.touch_id==-1 and app.contact.target.is_empty() and app.contact.fingers.is_empty() and app.sim.actor().tasks.is_empty(),"圆盘模拟鼠标加 index=5 全程不点地",[app.pointing,app.contact.touch_id,app.contact.target,app.contact.fingers,app.sim.actor().tasks])
	clear_touch()

	var old_window:=root.size
	root.size=Vector2i(1440,648)
	await frames(2)
	ui.render()
	walk.frame(app,0.)
	var wide:=root.get_visible_rect().size
	var wide_offset:Vector2=ui.offset
	check(root.size==Vector2i(1440,648) and wide.x>wide.y,"横屏尺寸可切换",[root.size,wide])
	check(wide_offset.distance_to(Vector2.ZERO)>80.,"横屏保留 ui.offset 坐标基准",wide_offset)
	check(view.stick_center.x<wide.x*.5 and view.run_center.x>wide.x*.5,"横屏仍左摇杆右跑步",[view.stick_center,view.run_center])
	check(not circle_hits_rect(view.run_center,view.run_radius,rect(ui.touch.actions)),"横屏跑步仍避开互动排",[view.run_center,view.run_radius,rect(ui.touch.actions)])
	touch(view.stick_center,true,3)
	var wide_edge:Vector2=view.stick_center+Vector2(view.stick_radius,0.)
	drag(wide_edge,wide_edge-view.stick_center,3)
	touch(view.run_center,true,4)
	check(walk.stick_finger==3 and walk.run_finger==4 and walk.axis.x>.99 and walk.running,"横屏多指命中同一视口坐标")
	touch(view.run_center,false,4)
	touch(view.stick_center,false,3)
	root.size=old_window
	await frames(2)
	ui.render()
	walk.frame(app,0.)
	print("TOUCH_WALK ",total," checks, ",fail," failures initial_viewport=",display_size," initial_offset=",initial_offset," landscape=",wide," landscape_offset=",wide_offset)
	finish()

func finish()->void:
	app.queue_free()
	await process_frame
	quit(1 if fail else 0)
