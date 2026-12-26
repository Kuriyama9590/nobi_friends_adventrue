extends SceneTree
## 双鼓舞台安卓触控回归：只经真实 InputEventScreenTouch 点击 arcade.buttons。
## 需在隔离桌面以 --touch-preview --free-life --isolated 运行，且 APPDATA 指向 builds/verify。
## 只在音符命中测试定位节拍。流程由触屏推进，各处等待均有限帧。

var app
var sim
var arcade
var checks:=0
var errors:=0
var song_ready:=false

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func frames(n:int)->void:
	for k in n:
		await process_frame

func present(key:int)->bool:
	for rect in arcade.buttons:
		if arcade.buttons[rect]==key:
			return rect.size.x>=68. and rect.size.y>=68.
	return false

func tap_point(at:Vector2)->void:
	for down in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=at
		event.pressed=down
		root.push_input(event,true)
		await process_frame
	await frames(3)

## 每次点击前重绘按钮表，按画布变换把物理触点落在 rect 中心。
func tap(key:int,label:String)->Vector2:
	arcade.queue_redraw()
	await frames(2)
	var at:Vector2=Vector2.INF
	for rect in arcade.buttons:
		if arcade.buttons[rect]==key:
			at=arcade.get_global_transform_with_canvas()*rect.get_center()
			break
	if not is_finite(at.x) or not is_finite(at.y):
		check(false,label+" 找不到按键 "+str(key))
		return at
	check(at.x>=0. and at.y>=0. and at.x<=root.size.x and at.y<=root.size.y,label+" 触点在画布内")
	await tap_point(at)
	return at

func seat_pair()->void:
	var spot:Array=sim.Plan.PLACES["双鼓舞台"]
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=spot[0] if i<3 else 0
		a.p=sim.position_for(a.zone,Vector2(spot[1],spot[2]),i) if i<3 else Vector2(10.+i,23.)
	app._update_view()
	app.ui.render()
	await frames(3)

func wait_song()->void:
	for k in 240:
		await process_frame
		arcade.prepare_music()
		if arcade.phase=="play" and arcade.song!=null:
			await frames(3)
			song_ready=true
			return
	check(false,"演奏曲目未在限帧内就绪（phase="+arcade.phase+"）")

func find_note(rim:bool)->Dictionary:
	for n in arcade.song.notes:
		if n.lane==0 and n.rim==rim and n.state==0 and not n.cpu:
			return n
	return {}

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var user_dir:=OS.get_user_data_dir().replace("\\","/")
	if DisplayServer.get_name()=="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	if not "--touch-preview" in args or not "--free-life" in args or not "--isolated" in args or not "builds/verify" in user_dir:
		quit(2)
		return
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	arcade=app.arcade
	app.ui.motion_off=true
	app.tick(0.)
	await frames(3)
	check(app.ui.phone,"触屏界面生效")
	await seat_pair()
	check(app.near_name=="双鼓舞台" and app.ui.touch.first.is_visible_in_tree(),"双鼓舞台触屏互动键")
	await tap_touch_button(app.ui.touch.first)
	check(arcade.active and arcade.station=="双鼓舞台" and arcade.phase=="choose","触屏进入双鼓舞台")
	if not arcade.active:
		print("Drum touch ",checks," checks, ",errors," errors")
		app.queue_free()
		await process_frame
		quit(1)
		return

	var initial_partner:int=arcade.cast[arcade.partner]
	await tap(KEY_TAB,"选搭档")
	check(arcade.cast[arcade.partner]!=initial_partner,"换搭档生效")
	await tap(KEY_3,"同屏双人")
	check(arcade.mode==2,"切双人模式")
	await tap(KEY_TAB,"换回搭档")
	check(arcade.cast[arcade.partner]==initial_partner,"搭档可切回")
	await tap(KEY_2,"同伴轮奏")
	check(arcade.mode==1,"切合作模式")
	check(present(KEY_LEFT) and present(KEY_RIGHT),"校准按钮存在且不小于 68")
	var before:int=arcade.offset
	await tap(KEY_LEFT,"减校准")
	check(arcade.offset<before,"校准 − 生效")
	await tap(KEY_RIGHT,"加校准")
	check(arcade.offset==before,"校准 + 还原")
	check(present(KEY_SPACE),"开始演奏按钮存在且不小于 68")
	await tap(KEY_SPACE,"开始独奏或同伴轮奏")
	check(arcade.phase=="loading" or arcade.phase=="play","触屏开始演奏")
	await wait_song()
	if song_ready:
		check(present(KEY_D) and present(KEY_F),"鼓心/鼓边按钮存在且不小于 68")
		var center:Dictionary=find_note(false)
		var rim:Dictionary=find_note(true)
		check(not center.is_empty(),"存在鼓心音符")
		check(not rim.is_empty(),"存在鼓边音符")
		var at_center:=Vector2.INF
		var at_rim:=Vector2.INF
		if not center.is_empty() and not rim.is_empty():
			var taps:=[center,rim] if center.t<rim.t else [rim,center]
			for note in taps:
				arcade.t=note.t
				var points:int=arcade.song.score
				if note.rim:
					at_rim=await tap(KEY_F,"敲鼓边")
				else:
					at_center=await tap(KEY_D,"敲鼓心")
				check(note.state==1 and arcade.song.score>points,"触屏打中鼓边" if note.rim else "触屏打中鼓心")
		check(present(KEY_SPACE),"暂停按钮存在且不小于 68")
		await tap(KEY_SPACE,"暂停")
		check(arcade.paused and arcade.track.stream_paused,"触屏暂停")
		var frozen:float=arcade.t
		var score:int=arcade.song.score
		check(not present(KEY_D) and not present(KEY_F),"暂停时撤下鼓面触区")
		if at_center.is_finite() and at_rim.is_finite():
			await tap_point(at_center)
			await tap_point(at_rim)
			check(arcade.paused and arcade.song.score==score,"暂停时敲鼓不误触")
		app._process(.3)
		check(arcade.t==frozen,"暂停时演奏时钟不前进")
		check(present(KEY_SPACE),"继续按钮存在且不小于 68")
		await tap(KEY_SPACE,"继续")
		check(not arcade.paused and not arcade.track.stream_paused,"触屏继续")
		check(present(KEY_ESCAPE),"离开按钮存在且不小于 68")
		await tap(KEY_ESCAPE,"离开")
		check(not arcade.active and not arcade.track.playing and app.ui.visible,"触屏离开恢复 HUD")
	else:
		await tap(KEY_ESCAPE,"离开")
		check(not arcade.active and app.ui.visible,"触屏离开恢复 HUD")
	print("Drum touch ",checks," checks, ",errors," errors")
	app.queue_free()
	await process_frame
	quit(1 if errors else 0)

func tap_touch_button(btn:Button)->void:
	var at:Vector2=btn.get_global_transform_with_canvas()*(btn.size*.5)
	await tap_point(at)
