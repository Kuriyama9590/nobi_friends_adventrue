extends SceneTree
## 经 Viewport 投递键鼠事件，检查 GUI 拦截和地面射线。仅用隔离的测试 APPDATA。
var app
var bad:=0
var count:=0
func _initialize():run.call_deferred()

func ok(test:bool,label:String):
	count+=1
	if not test:
		printerr("FAIL ",label)
		bad+=1

func click(pos:Vector2,pressed:bool,index:=MOUSE_BUTTON_LEFT,shift:=false):
	var e:=InputEventMouseButton.new()
	e.button_index=index
	e.pressed=pressed
	e.position=pos
	e.global_position=pos
	e.shift_pressed=shift
	root.push_input(e,true)

func move_mouse(p:Vector2,d:Vector2,mask:=MOUSE_BUTTON_MASK_LEFT):
	var e:=InputEventMouseMotion.new()
	e.position=p+d
	e.global_position=e.position
	e.relative=d
	e.button_mask=mask
	root.push_input(e,true)

func key(k:Key):
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k
		e.pressed=down
		root.push_input(e,true)

func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	app.checkpoint=[]
	app.reset_camera()
	app.allow_ground=true
	var a=app.sim.actor()
	app.sim.cancel()
	a.p=Vector2(-49,-45)
	app._update_view()
	var p:Vector2=app.camera.unproject_position(Vector3(-47.3,0,-46))
	var q:Vector2=app.camera.unproject_position(Vector3(-50.7,0,-46))
	var d:=Vector2(90,-130)
	move_mouse(p,Vector2.ZERO,0)
	click(p,true)
	move_mouse(p,d)
	click(p+d,false)
	ok(a.tasks.is_empty() and app.height_m>3. and app.yaw<-.1,"左拖转镜升高，不走路")
	click(p,true)
	click(p,true,MOUSE_BUTTON_RIGHT)
	move_mouse(p,d,MOUSE_BUTTON_MASK_RIGHT)
	click(p+d,false,MOUSE_BUTTON_RIGHT)
	click(p+d,false)
	ok(a.tasks.is_empty() and not app.navigating,"左右交错")
	app.reset_camera()
	click(p,true,MOUSE_BUTTON_RIGHT)
	click(p,true,MOUSE_BUTTON_WHEEL_UP)
	click(p,false,MOUSE_BUTTON_RIGHT)
	ok(app.distance==6.2*cos(.20) and app.height_m>2.9,"右键滚轮升降")
	click(p,true,MOUSE_BUTTON_WHEEL_UP)
	ok(app.distance<6.2*cos(.20),"单滚轮缩放")
	app.reset_camera()
	app._update_view()
	click(p,true)
	click(p,false)
	ok(a.tasks.size()==1,"点地走")
	click(p,true,MOUSE_BUTTON_LEFT,true)
	move_mouse(p,q-p)
	move_mouse(q,p-q)
	click(p,false)
	ok(a.tasks.size()==3,"Shift 拖画追加两点")
	app.sim.cancel()
	click(p,true)
	click(q,false)
	ok(a.tasks.is_empty(),"丢失拖动事件")
	key(KEY_G)
	click(p,true)
	click(p,false)
	ok(a.tasks.is_empty() and not app.allow_ground,"G 关掉点地")
	key(KEY_G)
	key(KEY_B)
	click(p,true)
	click(p,false)
	ok(a.tasks.is_empty() and app.ui.page=="背包","面板打开")
	key(KEY_ESCAPE)
	click(p,true,MOUSE_BUTTON_RIGHT)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(not app.navigating and not app.pointing and app.held.is_empty(),"失焦")
	for z in [0,1,2,3]:
		a.zone=z
		app.lift(100.)
		ok(is_equal_approx(app.height_m,10.),"上限")
		app.lift(-100.)
		ok(is_equal_approx(app.height_m,.48),"下限")
		key(KEY_R)
		ok(app.height_m==1.35+6.2*sin(.20) and app.distance==6.2*cos(.20),"复位")
	for shared in [false,true]:
		for folded in [false,true]:
			app.sim.done.shared_bed=shared
			app.sim.done.folded=folded
			a.zone=2
			app._update_view()
			var visible:=[]
			for k in ["Quilts","Together","Bundle","Folded","Sleeping"]:
				if app.get_node("Rooms/"+k).visible:visible.append(k)
			ok(visible==[["Quilts","Folded","Together","Bundle"][int(shared)*2+int(folded)]],"床品互斥")
	app.sim.cancel()
	a.p=Vector2(6.,4.98)
	for action in ["叠被子","铺被子"]:
		app.sim.visit("卧室",true,action,"",3.,true)
		for frame in 500:
			app.sim.update(.06,Vector2.ZERO,true)
			if a.tasks.is_empty():break
		ok(a.tasks.is_empty() and app.sim.done.folded==(action=="叠被子"),action)
	app.ui.show_page("生活")
	app.ui.bed_action()
	for frame in 2200:
		app.sim.update(.06,Vector2.ZERO,true)
		if a.busy=="睡觉":break
	app._update_view()
	ok(app.get_node("Rooms/Sleeping").visible and a.busy=="睡觉","生活页一起睡")
	app.ui.show_page("生活")
	app.ui.bed_action()
	app._update_view()
	ok(app.get_node("Rooms/Together").visible and not app.sim.is_bedtime(),"手动一起起床")
	print("Mouse and linen ",count," checks, ",bad," failures")
	quit(bad)
