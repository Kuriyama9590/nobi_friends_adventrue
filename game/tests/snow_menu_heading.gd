extends SceneTree
## 时光页曾经把标题和收起挤到红带下方。检查切换纸页后布局和真实的按键命中。
## --headless --audio-driver Dummy --script res://tests/snow_menu_heading.gd -- --free-life --isolated [--touch-preview]
var errors:=0
var checks:=0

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

func run():
	if DisplayServer.get_name()=="headless":
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=Vector2i(1920,1080)
		await process_frame
	var g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	var ui=g.ui
	ui.motion_off=true
	g.tick(0.)
	g._update_view(0.)
	ui.render()
	await process_frame
	var tabs:=["时光","出发","编队","生活","待办","衣橱","背包","房间布置","手帐","时光","采买"]
	for i in tabs.size():
		var page:String=tabs[i]
		if page=="采买":
			g.sim.actor().zone=16
			g.sim.actor().p=Vector2(9.58,2.78)
			g._update_view(.01)
		ui.show_page(page)
		for j in 7:
			g._process(.02)
			await process_frame
		var close:Button=ui.book.title_row.get_node("Close")
		if page not in ["房间布置","手帐","采买"]:
			check(ui.book.kind=="book" and ui.badge.is_visible_in_tree() and close.is_visible_in_tree(),page+" 页眉")
			var a:Rect2=ui.badge.get_global_rect()
			var b:=close.get_global_rect()
			var first:Rect2=ui.content.get_parent().get_global_rect()
			var band:Rect2=ui.book.get_global_transform()*ui.book.heading_rect()
			check(absf(band.get_center().y-a.get_center().y)<2. and band.encloses(a),page+" 标题垂直居中")
			check(absf(band.get_center().y-b.get_center().y)<2. and band.encloses(b),page+" 收起垂直居中")
			check(not a.intersects(b) and not band.intersects(first),page+" 两边和下方正文留白")
		if page=="时光":
			var target:=close.get_global_transform_with_canvas()*(close.size*.5)
			for down in [true,false]:
				var ev=InputEventScreenTouch.new() if ui.phone else InputEventMouseButton.new()
				if ui.phone:ev.index=1
				else:
					ev.button_index=MOUSE_BUTTON_LEFT
					ev.global_position=target
				ev.pressed=down
				ev.position=target
				root.push_input(ev,true)
				await process_frame
			check(ui.page=="","点击收起")
	g.queue_free()
	await process_frame
	print("Heading ",checks," checks ",errors," errors")
	quit(1 if errors else 0)
