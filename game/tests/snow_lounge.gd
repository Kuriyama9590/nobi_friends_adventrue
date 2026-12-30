extends SceneTree
## 真实生活场景、触屏按钮和电视输入。只接受隔离存档与静音驱动。
var app
var sim
var ui
var count:=0
var errors:=0
var shots:=""

func _initialize()->void:
	if AudioServer.get_driver_name()!="Dummy" or "builds/verify/" not in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	if DisplayServer.get_name()!="headless":
		if "--isolated" not in OS.get_cmdline_user_args():
			quit(2)
			return
		shots=OS.get_environment("APPDATA")
	run.call_deferred()

func check(ok:bool,s:String)->void:
	count+=1
	print("PASS " if ok else "FAIL ",s)
	if not ok:errors+=1

func stand(x:float,z:float)->void:
	for i in 5:sim.clear(i)
	var a:Dictionary=sim.actor()
	a.zone=1
	a.p=Vector2(x,z)
	a.stair=-1.
	app._update_view(.1)
	ui.render()
	print("HERE ",a.p," ",app.near_name," ",ui.touch.first.text if ui.phone else ui.prompt.text)

func snap(id:String)->void:
	for i in 12:
		app._update_view(.05)
		ui.render()
		await process_frame
	if shots!="":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(shots.path_join(id+".png"))==OK,id)
		if id in ["snack","open","race"]:
			var rid:=root.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(rid,true)
			var samples:Array[float]=[]
			for i in 35:
				await RenderingServer.frame_post_draw
				var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if i>=10 and gpu>0.:samples.append(gpu)
			samples.sort()
			print("GPU ",id," scale=",root.scaling_3d_scale," n=",samples.size()," median_ms=",samples[samples.size()/2] if samples.size()>0 else -1.," calls=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			RenderingServer.viewport_set_measure_render_time(rid,false)

func tap(p:Vector2,down:bool)->void:
	var e:=InputEventScreenTouch.new()
	e.position=app.skiing.margin+p*app.skiing.scale_ui
	e.pressed=down
	app._input(e)

func select_item(title:String)->void:
	for b in ui.content.find_children("*","Button",true,false):
		if b.text==title and not b.disabled and b.is_visible_in_tree():
			b.pressed.emit()
			return
	check(false,"无可用按钮 "+title)

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	ui=app.ui
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=760.
	app.tale.complete()
	if app.mobile_budget.active:
		var samples:=Viewport.MSAA_DISABLED if app.mobile_budget.light else Viewport.MSAA_4X
		check(root.msaa_3d==samples and Engine.max_fps==30,"移动端抗锯齿和默认帧率")
		var start:float=root.scaling_3d_scale
		for i in 108:app.mobile_budget.frame(app,.05)
		check(root.scaling_3d_scale<start,"持续低帧降档")
		for i in 960:app.mobile_budget.frame(app,.032)
		check(is_equal_approx(root.scaling_3d_scale,start),"高帧恢复")
	stand(7.22,10.31)
	check(is_instance_valid(app.lounge.seat) and app.lounge.seat.is_visible_in_tree(),"软座")
	check(app.near_name=="零食台","点心台范围")
	if ui.phone:ui.touch.first.pressed.emit()
	else:app.interact()
	check(ui.page=="零食台","只开点心台")
	await snap("snack")
	var old:Dictionary=sim.bag.dump()
	select_item("爆米花")
	check(ui.page=="" and old==sim.bag.dump(),"吃零食不动食材")
	ui.show_page("")
	stand(14.55,2.1)
	app.interact()
	check(ui.page=="家庭厨房","原灶台")
	ui.show_page("")
	stand(5.29,11.47)
	await snap("closed")
	app.interact()
	await snap("open")
	if shots!="":
		print("Panel ",ui.panel.position," ",ui.panel.size," ",ui.panel.get_combined_minimum_size()," safe right ",ui.touch.right)
		check(ui.panel.position.x+ui.panel.size.x*ui.panel.scale.x<=ui.touch.right+2.,"冰箱面板不超过安全边界")
	check(ui.page=="饮料冰箱" and app.lounge.angle< -1.4,"开冰箱")
	select_item("橘子汽水")
	check(sim.bag.quantity(sim.selected,"橘子汽水")==1 and sim.bag.money==old.money,"免费拿汽水")
	var tmp=sim.bag.get_script().new()
	check(tmp.restore(sim.bag.dump()) and tmp.taken==sim.bag.taken,"新记录往返")
	var date:int=tmp.taken["橘子汽水"]
	check(not tmp.take_drink(1,"橘子汽水",date) and tmp.take_drink(1,"橘子汽水",date+1),"换人不重复取，次日补满")
	for item in tmp.DRINKS:
		check(tmp.Catalog.is_food(item) and tmp.Catalog.knows_item(item),item+" 能存、能喝")
	var save:="user://lounge-test.cfg"
	var fresh=sim.get_script().new(app.district.get_meta("paths"))
	check(sim.save_at(save) and fresh.read_at(save) and fresh.bag.dump()==sim.bag.dump(),"完整存读保留已取饮料")
	check(tmp.restore(old) and tmp.taken.is_empty(),"老记录兼容")
	ui.show_page("")
	stand(2.61,11.4)
	check(app.near_name=="电视机" and app.lounge.angle> -1.46,"电视角关门")
	app.interact()
	var ski=app.skiing
	check(ui.page=="电视机" and not ski.visible,"先选片或滑雪，不自动开赛")
	await snap("tv")
	select_item("滑雪 · 雪夜下山")
	check(ski.visible,"电视打开")
	await snap("select")
	tap(Vector2(400,368),true)
	tap(Vector2(400,368),false)
	tap(Vector2(600,650),true)
	tap(Vector2(600,650),false)
	check(ski.hero==0 and ski.stage=="running","触屏选角和开始")
	for j in 110:ski.advance(.033)
	tap(Vector2(1000,425),true)
	ski.advance(.08)
	check(ski.run.height>0.,"触屏跳跃")
	tap(Vector2(1000,425),false)
	await snap("race")
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var d:float=ski.run.distance
	ski.advance(.09)
	check(ski.stage=="pause" and ski.run.distance==d,"失焦暂停")
	tap(Vector2(600,650),true)
	check(ski.stage=="running","继续")
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not ski.visible and ui.visible and app.camera.cull_mask!=0 and sim.actor().p==Vector2(2.61,11.4),"返回原位")
	app.queue_free()
	await process_frame
	print("LOUNGE ",count," checks, ",errors," failures")
	quit(int(errors!=0))
