extends SceneTree
## 后台触屏操作回归：摇杆、按住跑步、多指、取消、弹窗接管、松手与原点地/伙伴保留。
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

	var ground:Vector2=open_point+Vector2(.8,0)
	var ground_at:Vector2=app.camera.unproject_position(Vector3(ground.x,app.sim.nav.ground(0,ground),ground.y))
	if ground_at.distance_to(view.stick_center)>view.stick_radius+8. and ground_at.distance_to(view.run_center)>view.run_radius+8.:
		touch(ground_at,true,6)
		check(app.pointing and app.contact.touch_id==6,"摇杆外触摸仍进入点地手势")
		touch(ground_at,false,6)
		check(not app.pointing and app.sim.actor().tasks.size()>0,"点地松手仍提交目的地",app.sim.actor().tasks)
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
	var stick_edge:Vector2=view.stick_center+Vector2(view.stick_radius*.92,0.)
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
	touch(view.stick_center,true,5)
	touch(view.stick_center,false,5)
	check(walk.suppresses_mouse(emu),"触控模拟鼠标不会穿透成点地")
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
