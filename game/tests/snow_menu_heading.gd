extends SceneTree
## 时光页曾经把标题和收起挤到红带下方。检查切换纸页后布局和真实的按键命中。
## --headless --audio-driver Dummy --script res://tests/snow_menu_heading.gd -- --free-life --isolated [--touch-preview]
var errors:=0
var checks:=0
var target_ui

func _initialize():
	var args:=OS.get_cmdline_user_args()
	if AudioServer.get_driver_name()!="Dummy" or not "--isolated" in args or not "--free-life" in args or not "/builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool, what:String)->void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",what)

func has_button(text:String, exact:=false)->bool:
	for x in target_ui.content.find_children("*","BaseButton",true,false):
		var b:=x as Button
		if b!=null and b.is_visible_in_tree():
			if (exact and b.text==text) or (not exact and b.text.begins_with(text)):
				return true
	return false

func has_label(text:String, exact:=false)->bool:
	for x in target_ui.content.find_children("*","Label",true,false):
		var b:=x as Label
		if b!=null and b.is_visible_in_tree():
			if (exact and b.text==text) or (not exact and text in b.text):
				return true
	return false

func scroll_to_button(target:Button)->bool:
	var sc:=target_ui.content.get_parent() as ScrollContainer
	if sc==null:return true
	sc.ensure_control_visible(target)
	for i in 3:await process_frame
	for attempt in 10:
		if not is_instance_valid(target) or not target.is_inside_tree():return false
		var view:=sc.get_global_rect().intersection(root.get_visible_rect())
		var at:=target.get_global_rect().get_center()
		if view.has_point(at):return true
		var delta:=at.y-view.get_center().y
		var move:=clampf(absf(delta),72.,view.size.y*.42)
		var down_y:=clampf(view.get_center().y,view.position.y+52.,view.end.y-52.)
		var start:=Vector2(view.get_center().x,down_y)
		var finger:=6
		var touch:=InputEventScreenTouch.new()
		touch.index=finger
		touch.position=start
		touch.pressed=true
		root.push_input(touch,true)
		await process_frame
		var finger_delta:=-signf(delta)*move
		var last:=start
		for step in 4:
			last=start+Vector2(0.,finger_delta*(step+1.)/4.)
			var drag:=InputEventScreenDrag.new()
			drag.index=finger
			drag.position=last
			drag.relative=Vector2(0.,finger_delta/4.)
			drag.velocity=Vector2(0.,finger_delta*2.)
			root.push_input(drag,true)
			await process_frame
		var release:=InputEventScreenTouch.new()
		release.index=finger
		release.position=last
		release.pressed=false
		root.push_input(release,true)
		sc.ensure_control_visible(target)
		for i in 3:await process_frame
	return false

func press_tab(label:String)->bool:
	var target:Button=null
	for x in target_ui.content.find_children("*","BaseButton",true,false):
		var b:=x as Button
		if b!=null and not b.is_queued_for_deletion() and b.is_visible_in_tree() and not b.disabled and b.text==label:
			target=b
			break
	if target==null:
		return false
	await scroll_to_button(target)
	var at:Vector2=target.get_global_transform_with_canvas()*(target.size*.5)
	var sc:=target_ui.content.get_parent() as ScrollContainer
	if not root.get_visible_rect().has_point(at):
		return false
	for down in [true,false]:
		var ev=InputEventScreenTouch.new() if target_ui.phone else InputEventMouseButton.new()
		if target_ui.phone:ev.index=1
		else:
			ev.button_index=MOUSE_BUTTON_LEFT
			ev.global_position=at
		ev.pressed=down
		ev.position=at
		root.push_input(ev,true)
		await process_frame
	await process_frame
	return true

func run():
	if DisplayServer.get_name()=="headless":
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(1920,1080)
		await process_frame
	var g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	target_ui=g.ui
	target_ui.motion_off=true
	g.autosave.active=true
	g.tick(0.)
	g._update_view(0.)
	target_ui.render()
	await process_frame
	var tabs:=["时光","出发","编队","生活","待办","衣橱","背包","房间布置","手帐","时光","采买"]
	for i in tabs.size():
		var page:String=tabs[i]
		if page=="采买":
			g.sim.actor().zone=16
			g.sim.actor().p=Vector2(9.58,2.78)
			g._update_view(.01)
		target_ui.show_page(page)
		for j in 7:
			g._process(.02)
			await process_frame
		var close:Button=target_ui.book.title_row.get_node("Close")
		if page not in ["房间布置","手帐","采买"]:
			var expected:="letter"
			check(target_ui.book.kind==expected and target_ui.badge.is_visible_in_tree() and close.is_visible_in_tree(),page+" 页眉")
			var a:Rect2=target_ui.badge.get_global_rect()
			var b:=close.get_global_rect()
			var first:Rect2=target_ui.content.get_parent().get_global_rect()
			var band:Rect2=target_ui.book.get_global_transform()*target_ui.book.heading_rect()
			check(absf(band.get_center().y-a.get_center().y)<2. and band.encloses(a),page+" 标题垂直居中")
			check(absf(band.get_center().y-b.get_center().y)<2. and band.encloses(b),page+" 收起垂直居中")
			check(not a.intersects(b) and not band.intersects(first),page+" 两边和下方正文留白")
		if page=="时光":
			check(await press_tab("声音与操作"),"时光声音与操作页签")
			for word in ["背景音乐","互动音效","说话声","界面动效","记住跟随镜头"]:
				check(has_button(word),"声音与操作里有 "+word)
			check(await press_tab("小记"),"时光小记页签")
			check(has_label("今天的小事",true),"小记保留今天的小事")
			check(await press_tab("存档与时间"),"时光返回存档与时间")
			for word in ["玩家 ID","手动保存","读手动存档","23:59","平安夜  ·  一起回家"]:
				check(has_button(word),"存档与时间里有 "+word)
			var target:=close.get_global_transform_with_canvas()*(close.size*.5)
			for down in [true,false]:
				var ev=InputEventScreenTouch.new() if target_ui.phone else InputEventMouseButton.new()
				if target_ui.phone:ev.index=1
				else:
					ev.button_index=MOUSE_BUTTON_LEFT
					ev.global_position=target
				ev.pressed=down
				ev.position=target
				root.push_input(ev,true)
				await process_frame
			check(target_ui.page=="","点击收起")
		if page=="衣橱":
			for word in ["全队同款","记住全家"]:
				check(has_button(word),"我的衣橱里有 "+word)
			check(await press_tab("试衣间"),"衣橱进入试衣间")
			var offer:Button=null
			for x in target_ui.content.find_children("*","BaseButton",true,false):
				var b:=x as Button
				if b==null or not b.is_visible_in_tree() or b.disabled:
					continue
				var summary:=b.get_node_or_null("Summary") as Label
				if summary!=null and summary.text.begins_with("¥ "):
					offer=b
					break
			check(offer!=null,"试衣间有未拥有搭配")
			if offer!=null:
				check(await press_tab(offer.text),"试穿未拥有搭配")
				check(has_button("买下"),"试穿后显示买下")
				check(has_button("取消试穿",true),"试穿可取消")
			check(await press_tab("我的衣橱"),"衣橱返回我的衣橱")
			check(await press_tab("全队同款"),"触发全队同款")
			var group:Array=g.sim.team(g.sim.selected)
			var look:int=g.sim.actor().look
			check(g.sim.message=="已给本队换装","全队同款反馈")
			check(group.size()>0,"全队同款本队非空")
			check(group.all(func(x:int):return g.sim.people[x].look==look),"全队同款每位换装")
	g.music.finish()
	g.chatter.silence()
	g.eve.sound.stop_all()
	for i in 3:await process_frame
	g.queue_free()
	await process_frame
	await process_frame
	print("Heading ",checks," checks ",errors," errors")
	quit(1 if errors else 0)
