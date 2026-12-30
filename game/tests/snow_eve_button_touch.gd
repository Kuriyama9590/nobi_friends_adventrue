extends SceneTree
## 用手机 HUD 和正式生活场景，经根视口分派触摸。只在隔离副本运行。
## --headless --audio-driver Dummy --script res://tests/snow_eve_button_touch.gd -- --isolated --touch-preview

const RESULTS:={"bobo":"hug","nobi":"run","cheek":"cheek"}
var app
var eve
var checks:=0
var failures:=0

func _initialize()->void:
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower().trim_suffix("/")
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not user.begins_with(base+"/") or "--isolated" not in args or "--touch-preview" not in args:
		printerr("需要无头静音、独立 builds/verify 存档、--isolated 和 --touch-preview")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if ok:return
	failures+=1
	printerr("FAIL ",label)

func touch(at:Vector2,down:bool,index:=0,canceled:=false)->void:
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.position=at
	e.pressed=down
	e.canceled=canceled
	root.push_input(e,true)

func drag(at:Vector2,delta:Vector2,index:=0)->void:
	var e:=InputEventScreenDrag.new()
	e.index=index
	e.position=at
	e.relative=delta
	root.push_input(e,true)

func mouse_copy(at:Vector2,down:bool)->void:
	var e:=InputEventMouseButton.new()
	e.device=InputEvent.DEVICE_ID_EMULATION
	e.position=at
	e.global_position=at
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	root.push_input(e,true)

func enter(scene:String,phase:String)->bool:
	if eve.active:eve.leave()
	if eve.start(scene):
		for i in 150:
			if not eve.active:break
			if eve.story.phase==phase:return true
			eve.step(.1)
	check(false,"无法进入 "+scene+"/"+phase)
	return false

func center(id:String)->Vector2:
	check(eve.hud.areas.has(id),"按钮可用 "+id)
	return eve.hud.areas.get(id,Rect2()).get_center()

func swipe(at:Vector2,delta:Vector2)->void:
	touch(at,true)
	drag(at+delta,delta)
	touch(at+delta,false)

func test_three_buttons()->void:
	check(is_equal_approx(root.get_visible_rect().size.y,800.),"逻辑高应为 800")
	for id:String in RESULTS:
		for dx in [0,12,18,22]:
			if not enter("midnight","ready"):return
			var label:="%s +%d"%[id,dx]
			var at:=center(id)
			var end:=at+Vector2(dx,0.)
			check(eve.hud.areas[id].has_point(end),label+" 松手在原键内")
			touch(at,true)
			drag(end,end-at)
			check(eve.story.holding and eve.story.result=="",label+" 按住只预选")
			check(is_zero_approx(eve.story.pull),label+" 键内移动不拉角色")
			touch(end,false)
			print("MATRIX ",label," result=",eve.story.result," pull=",eve.story.pull)
			check(eve.story.phase=="second" and eve.story.result==RESULTS[id],label+" 只提交原选项")
			if id=="nobi":check(is_equal_approx(eve.story.pull,.72),label+" 点击使用默认助跑")
			check(not eve.story.holding and eve.controls.pointer==eve.controls.IDLE,label+" 松手释放归属")
			# 同一触点多报松手、紧接着再点一次，不能跳过下一拍。
			eve.step(.1)
			touch(end,false)
			touch(at,true)
			touch(at,false)
			check(eve.story.result==RESULTS[id] and eve.story.phase=="second" and eve.story.elapsed>.09,label+" 连点不重播")

func test_cancel_and_drag()->void:
	if not enter("midnight","ready"):return
	var a:=center("nobi")
	var b:=center("bobo")
	swipe(a,b-a)
	check(eve.story.result=="" and is_zero_approx(eve.story.pull),"助跑键滑到邻键不触发")
	if eve.story.result!="" and not enter("midnight","ready"):return
	touch(a,true)
	drag(a+Vector2.UP*90.,Vector2.UP*90.)
	drag(a,Vector2.DOWN*90.)
	touch(a,false)
	check(eve.story.result=="" and not eve.story.holding,"明确滑出再回来不重选")
	if eve.story.result!="" and not enter("midnight","ready"):return
	touch(b,true)
	touch(a,true,2)
	touch(b,false)
	drag(a+Vector2.RIGHT*220.,Vector2.RIGHT*220.,2)
	touch(a,false,2)
	check(eve.story.result=="" and not eve.story.holding,"第二指不接管")
	touch(a,true)
	touch(a,false,0,true)
	check(eve.story.result=="" and not eve.story.holding,"系统取消不选")
	var actor:Vector2=eve.hot.nobi
	var delta:=Vector2.RIGHT*270.
	touch(actor,true)
	drag(actor+delta,delta)
	check(eve.story.pull>.95 and eve.story.result=="","角色热点仍可蓄力")
	touch(actor+delta,false)
	check(eve.story.result=="run" and eve.story.pull>.95,"拖角色松手助跑")

func test_scarf()->void:
	if not enter("scarf","wait"):return
	var hud=eve.hud
	check(hud._line_label.text=="嗯。" and hud._speaker_label.text=="Bobo","不覆盖原对白")
	for i in 60:eve.step(.1)
	var hint:String=hud._line_label.text
	print("SCARF wait=",eve.story.waiting_for_choice()," hint=",hint)
	check(eve.story.waiting_for_choice() and hud._line_label.is_visible_in_tree() and "按钮" in hint and "围巾" in hint,"等选择时给出指引")
	check("1" not in hint and "2" not in hint and "F" not in hint and "R" not in hint and "P" not in hint,"手机无键盘提示")
	var at:=center("tassel")
	var btn:Button=hud._choice_btns[0]
	touch(at,true)
	eve.step(.1)
	check(btn.button_pressed and eve.story.result=="","按住有反馈且未提交")
	drag(at-Vector2(0,95),Vector2(0,-95))
	touch(at,false)
	check(not btn.button_pressed and eve.story.result=="" and not eve.story.holding,"围巾滑出清除反馈")
	if eve.story.result!="":return
	var pause_at:=center("pause")
	swipe(pause_at,Vector2(-20,10))
	check(eve.paused and hud._pause_btn.text=="继续","斜移暂停")
	mouse_copy(pause_at,true)
	mouse_copy(pause_at,false)
	check(eve.paused,"模拟鼠标不能重复切换暂停")
	swipe(at,Vector2.ZERO)
	check(not eve.story.holding and eve.story.result=="" and not btn.button_pressed,"暂停不可选")
	swipe(pause_at,Vector2(18,0))
	check(not eve.paused and hud._line_label.text==hint,"继续后恢复引导")
	touch(at,true)
	for i in 12:eve.step(.1)
	check(eve.story.result=="" and btn.button_pressed,"长按不提前提交")
	touch(at+Vector2(22,14),false)
	check(eve.story.result=="shared" and not btn.button_pressed and hud._line_label.text!=hint,"长按斜移松手选择一次并撤下指引")
	swipe(center("return"),Vector2(20,-8))
	check(not eve.active and app.sim.days.eve.count()==0,"返回不记录未演完的收尾")

func test_performance()->void:
	if not enter("star","choose"):return
	var biscuit:Vector2=eve.hot.biscuit
	touch(biscuit,true)
	drag(biscuit+Vector2(125,0),Vector2(125,0))
	check(eve.story.slide>.7 and eve.story.result=="","饼干热点跟手")
	touch(biscuit+Vector2(125,0),false)
	check(eve.story.result=="push","推回饼干")
	for on_button in [true,false]:
		if not enter("book","read"):return
		var ear:Vector2=center("ear") if on_button else eve.hot.ear
		touch(ear,true)
		for i in 40:eve.step(.1)
		check(eve.story.phase=="hold" and eve.story.holding,"长按托耳 button=%s"%on_button)
		touch(ear,false)
		check(eve.story.phase=="cover" and eve.story.result=="","松手落耳，不替玩家选收尾")
	if not enter("photo","pick"):return
	var at:=center("banban")
	touch(at,true)
	eve.freeze(true)
	touch(at,false)
	check(eve.paused and not eve.story.holding and eve.story.result=="","暂停取消已按下的选择")
	swipe(center("pause"),Vector2.ZERO)
	swipe(at,Vector2(-22,-14))
	check(eve.story.result=="sit","继续后首次斜移点击第三键有效")

func test_safe_edges()->void:
	for size in [Vector2i(960,720),Vector2i(2000,800)]:
		if eve.active:eve.leave()
		root.size=size
		DisplayServer.window_set_size(size)
		await process_frame
		if not enter("midnight","ready"):return
		var view:=root.get_visible_rect().size
		var safe:=Rect2(Vector2(72,28),view-Vector2(144,60))
		# 模拟两侧各留 72、顶端 28、底端 32 的安全区。
		app.ui.touch.pad=72.
		app.ui.touch.safe_top=28.
		app.ui.touch.safe_bottom=32.
		eve.draw_hud()
		print("SAFE ",size," viewport=",view," safe=",safe)
		check(is_equal_approx(view.aspect(),Vector2(size).aspect()),"按屏宽展开 "+str(size))
		for id:String in ["return","pause","bobo","nobi","cheek"]:
			var rect:Rect2=eve.hud.areas[id]
			check(safe.encloses(rect),"安全区内 "+id+" "+str(size))
		var exit_rect:Rect2=eve.hud.areas["return"]
		var edge:=exit_rect.position+Vector2(2.,exit_rect.size.y*.5)
		swipe(edge,Vector2(-32.,0.))
		check(eve.active,"从返回键明确滑出仍留在演出")
		if eve.active:
			swipe(edge,Vector2(-4.,0.))
			check(not eve.active,"返回键边缘轻抖仍可离场")

func run()->void:
	# 无头默认窗口可能是正方形，EXPAND 会把 800 的逻辑高拉长。
	root.size=Vector2i(1280,800)
	DisplayServer.window_set_size(root.size)
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.motion_off=true
	app.user_save="user://eve_button_touch.cfg"
	eve=app.eve
	eve.audio=false
	await process_frame
	check(app.ui.phone,"启用手机 HUD")
	print("VIEW ",root.get_visible_rect()," phone=",app.ui.phone)
	test_three_buttons()
	test_cancel_and_drag()
	test_scarf()
	test_performance()
	await test_safe_edges()
	if eve.active:eve.leave()
	app.queue_free()
	await process_frame
	print("SNOW_EVE_BUTTON_TOUCH checks=",checks," failures=",failures)
	quit(1 if failures else 0)
