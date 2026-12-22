extends SceneTree
const Days=preload("res://snow_street/winter_days.gd")
const OUT="res://builds/verify/north-window/north-cards"
const SLOT="user://card-tests.cfg"
var bad:=false
var app
func _initialize()->void:run.call_deferred()
func test(ok:bool,msg:String)->void:
	if ok:return
	bad=true
	push_error(msg)

func run()->void:
	for pair in [[0.,2],[14.999,2],[15.,3],[359.99,3],[360.,0],[374.99,0],[375.,1],[390.,0],[1139.999,1],[1140.,2],[1155.,3],[1439.99,3]]:
		test(Days.snow_card(pair[0])==pair[1],"时段 "+str(pair))
	for mask in 32:
		var count:=0
		for i in 5:count+=(mask>>i)&1
		var expected:=[mask%4==3,count>=3,(mask&20)==20,count==5]
		for slot in 4:
			var t:float=[1080.,1095.,1140.,1155.][slot]
			test(Days.earned_card(t,mask)==(slot if expected[slot] else -1),"同框 "+str([slot,mask]))
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save=SLOT
	var sim=app.sim
	for i in 5:
		sim.clear(i)
		sim.people[i].zone=0
		sim.people[i].p=Vector2(-49.+(i-2)*1.31,-44.97)
		sim.people[i].face=0.
	for slot in 5:
		sim.minutes=[1087.,1102.,1147.,1162.,1177.][slot]
		# 在雪势稳定期取样，同时验证跨时段时每帧的变化上限。
		var previous:int=app.snow.multimesh.visible_instance_count
		var between:=false
		for frame in 32:
			app._update_view(.08)
			var current:int=app.snow.multimesh.visible_instance_count
			test(absi(current-previous)<=24,"雪量连续过渡")
			if current>795 and current<1430:between=true
			previous=current
		if slot>0:test(between,"换雪势应有过渡帧")
		app.camera.position=Vector3(-49,2.72,-38.24)
		app.camera.look_at(Vector3(-49,1.13,-45) if slot<4 else Vector3(-49,1.13,-28))
		for j in 3:await process_frame
		var mask:int=app.snow_subjects()
		test(mask==(31 if slot<4 else 0),"可见性 "+str(mask))
		test(app.snow.multimesh.visible_instance_count==(1430 if slot%2 else 795),"雪量")
		app.take_photo()
		for j in 12:
			await process_frame
			if not app.snapping:break
		test(sim.days.photos.size()==slot+1,"相片 "+str(slot))
		if sim.days.photos.is_empty():quit(1);return
		var pic:Dictionary=sim.days.photos[0]
		test(pic.get("snow",-1)==(slot if slot<4 else -1),"自由与加拍")
		test(FileAccess.file_exists(app.photo_path(pic.id)),"写入")
		print("Card ",slot," mask ",mask," ",pic)
	test(sim.days.stamps==0 and sim.days.snow_collection().size()==4,"不影响星标")
	test(sim.save_at(SLOT) and sim.read_at(SLOT) and sim.days.snow_collection().size()==4,"回读")
	var data:Dictionary=sim.days.save()
	data.photos[0].snow=4
	test(not Days.new().restore(data),"拒绝坏索引")
	app.ui.section_name="留影"
	app.ui.show_page("手帐")
	app.ui.render()
	for j in 3:await process_frame
	await RenderingServer.frame_post_draw
	test(root.get_texture().get_image().save_png(OUT+".png")==OK,"截图")
	if not bad:print("Snow cards saved 4 and free 1")
	quit(int(bad))
