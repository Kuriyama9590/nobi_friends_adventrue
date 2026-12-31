extends "res://tests/snow_story_touch_walk.gd"
## 手机故事新档，沿用旧实走的隔离校验和封面操作。仅在根视口发触屏事件。
## --isolated --touch-preview，新的 builds/verify/snow_story_touch_walk/ 子目录。
var exits:=0
var completions:=0

func record_close(scene:String,done:bool)->void:
	check(scene=="scarf","只进入第一幕")
	if done:completions+=1
	else:exits+=1

func touch(at:Vector2,down:bool,index:=0)->void:
	var event:=InputEventScreenTouch.new()
	event.index=index
	event.position=at
	event.pressed=down
	root.push_input(event,true)
	if down:taps+=1

func drag(at:Vector2,index:=0)->void:
	var event:=InputEventScreenDrag.new()
	event.index=index
	event.position=at
	root.push_input(event,true)

func frames(count:int)->void:
	for i in count:game._process(DT)

func enter_scarf()->bool:
	for i in 900:
		if failures:return false
		if game.eve.active:return check(tale.episode=="scarf" and game.eve.story.phase=="give","邀请首次点按进入")
		var k:String=tale.st.key
		if k not in ["paper","menu","scarf"]:return check(false,"越过第一幕 "+k)
		if k not in nodes:enter_node(k)
		if tale.moving:walk_frame(k)
		else:await read_paper()
		if not game.eve.active:game._process(DT)
		if i%30==0:await process_frame
	return check(false,"开场停滞 "+Book.stamp(tale.st))

func wait_choice()->bool:
	var eve=game.eve
	for i in 40:
		if eve.story.phase=="wait":break
		game._process(DT)
	return check(eve.story.phase=="wait" and eve.story.result=="" and not eve.story.auto_play,"单幕进入等待")

func choice_area(key:String)->Rect2:
	var eve=game.eve
	var box:Rect2=eve.hud.areas.get(key,Rect2())
	check(box.has_area() and eve.controls.pick(eve,box.get_center())==key,"按钮可命中 "+key)
	return box

func check_layout()->void:
	var eve=game.eve
	var size:=root.get_visible_rect().size
	var safe:=Rect2(Vector2(ui.touch.pad,ui.touch.safe_top),size-Vector2(ui.touch.pad*2.,ui.touch.safe_top+ui.touch.safe_bottom))
	for key in eve.hud.areas:
		var box:Rect2=eve.hud.areas[key]
		check(safe.encloses(box),"按钮避开边缘 "+key)
		for other in eve.hud.areas:
			if key!=other:check(not box.intersects(eve.hud.areas[other]),"按钮相互避让 "+key+" "+other)
	for key in ["tassel","bobo"]:
		var hotspot:Vector2=eve.hot[key]
		var star:Vector2=eve.hud.star_at(key)
		check(safe.has_point(hotspot) and eve.controls.pick(eve,hotspot)==key,"实物投影 "+key)
		check(safe.has_point(star) and eve.controls.pick(eve,star)==key,"金星 "+key)
	print("LAYOUT ",size," safe=",safe," areas=",eve.hud.areas," hot=",eve.hot)

func check_widths()->void:
	var eve=game.eve
	for width in [1152,1920,1280]:
		root.size=Vector2i(width,800)
		DisplayServer.window_set_size(root.size)
		await process_frame
		frames(2)
		check(absf(root.get_visible_rect().size.aspect()-width/800.)<.002,"横屏比例 "+str(width))
		check_layout()
		var saved:=Vector3(ui.touch.pad,ui.touch.safe_top,ui.touch.safe_bottom)
		ui.touch.pad=76.
		ui.touch.safe_top=24.
		ui.touch.safe_bottom=38.
		eve.draw_hud()
		check_layout()
		var lowest:=INF
		var at:=Vector2.ZERO
		for i in 34:
			frames(1)
			var point:Vector2=eve.hot.tassel
			var gap:float=eve.hud.areas.bobo.position.y-point.y
			if gap<lowest:
				lowest=gap
				at=point
			if eve.controls.pick(eve,point)!="tassel":
				touch(point,true)
				touch(point,false)
				check(false,"流苏被另一选项覆盖 "+str(point)+" 结果 "+eve.story.result)
				return
		print("TASSEL width=",width," closest=",at," margin=",lowest)
		check(lowest>=16.,"穗和另一选项至少留出16像素")
		touch(at,true)
		check(eve.controls.target=="tassel","实际触点归属流苏")
		finger(at,false,true)
		ui.touch.pad=saved.x
		ui.touch.safe_top=saved.y
		ui.touch.safe_bottom=saved.z
		eve.draw_hud()

func cancellation()->void:
	var eve=game.eve
	var box:=choice_area("tassel")
	var at:=box.get_center()
	touch(at,true)
	check(eve.story.holding and eve.hud._choice_btns[0].button_pressed,"首次按下反馈")
	drag(at+Vector2(22,10))
	frames(65)
	check(eve.story.holding and eve.story.result=="" and eve.story.u()==1.,"跨过等待时长仍保留按压")
	drag(box.position-Vector2(0,20))
	drag(at)
	touch(at,false)
	check(not eve.story.holding and eve.story.result=="" and not eve.hud._choice_btns[0].button_pressed,"滑出再拖回作废")
	touch(at,true)
	touch(choice_area("bobo").get_center(),true,1)
	touch(at,false)
	touch(at,false,1)
	check(eve.story.result=="" and not eve.story.holding and eve.controls.fingers.is_empty(),"第二指取消")
	touch(at,true)
	game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	touch(at,false)
	check(eve.paused and eve.story.result=="" and not eve.story.holding,"后台旧触点失效")
	if not scene_tap("pause"):return
	check(not eve.paused,"恢复首按")
	frames(85)
	check(eve.story.result=="" and eve.story.phase=="wait" and sim.days.eve.last("scarf")=="","无输入不代选也不入册")
	print("WAIT ",eve.story.clock," hint=",eve.hud._line_label.text)

func finish_scarf(key:String,result:String)->void:
	var eve=game.eve
	var at:=choice_area(key).get_center()
	touch(at,true)
	drag(at+Vector2(22,10))
	touch(at+Vector2(22,10),false)
	check(eve.story.result==result and sim.days.eve.last("scarf")=="","松手只选一次 "+key)
	var phase:String=eve.story.phase
	touch(at,true)
	touch(at,false)
	check(eve.story.phase==phase and eve.story.result==result,"重复点按不跳过动作")
	for i in 100:
		if not eve.active:break
		game._process(DT)
	check(not eve.active and sim.days.eve.last("scarf")==result and tale.episode=="","完成才记结果 "+result)
	print("COMPLETE ",result," closes=",completions," next=",Book.stamp(tale.st))

func opening()->void:
	if not await enter_scarf():return
	var eve=game.eve
	touch(Vector2(714,625),true)
	touch(Vector2(714,625),false)
	check(eve.story.phase=="give" and not eve.story.holding,"递出前点按无提前选中")
	if not wait_choice():return
	check_layout()
	cancellation()
	await check_widths()
	if failures:return
	var at:Vector2=eve.hot.tassel
	touch(at,true)
	frames(6)
	touch(at,false)
	check(eve.story.result=="shared","流苏首次触屏")
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(exits==1 and tale.st.away and not eve.active and sim.days.eve.last("scarf")=="","返回中止，不记未完成结局")
	frames(1)
	if not tap(tale.paper.primary,"重入原邀请"):return
	frames(8)
	check(tale.action=="scene" and not tale.st.away and tale.st.key=="scarf","重入仍在原邀请")
	if not await storage("保存"):return
	if not tap(tale.paper.primary,"再次进场") or not wait_choice():return
	finish_scarf("tassel","shared")
	if not await storage("读手动存档"):return
	frames(8)
	check(tale.action=="scene" and sim.days.eve.last("scarf")=="","读回完成前邀请")
	if not tap(tale.paper.primary,"读档第一按") or not wait_choice():return
	finish_scarf("bobo","wrist")
	check(completions==2 and exits==1,"两条分支独立完成")

func run()->void:
	await start_story()
	if not failures:await opening()
	if is_instance_valid(game):
		if failures:print("STATE ",Book.stamp(tale.st)," action=",tale.action," wait=",tale.wait_for," episode=",tale.episode)
		game.free()
		await process_frame
	print("NYE_OPENING checks=",checks," failures=",failures," taps=",taps," exits=",exits," completed=",completions)
	quit(int(failures>0))
