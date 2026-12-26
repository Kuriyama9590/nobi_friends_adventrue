extends "res://tests/snow_photo_reply.gd"
## 拍照和保存同帧时检查延后写入，并确认 Banban 的自然回应。
## 仅在专用 Linux 隔离显示环境运行。保留当前测试的独立数据目录和日志。

func evidence_dir()->String:
	var data:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")+"/"
	var base:=ProjectSettings.globalize_path("res://builds/verify/").simplify_path().trim_suffix("/")+"/"
	if not data.begins_with(base):return ""
	var path:=data.path_join("proof")
	if DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:return ""
	print("EVIDENCE ",path)
	return path+"/"

func _initialize():
	if DisplayServer.get_name()!="X11" or AudioServer.get_driver_name()!="Dummy" or not "--isolated" in OS.get_cmdline_user_args() or verify_dir()=="":
		quit(2)
		return
	probe.call_deferred()

func arrange_shop()->void:
	# 街口有路人经过，改在店内空地另拍一组，不改原场景的可见性。
	var spots:=[Vector2(6.45,4.91),Vector2(4.58,5.86),Vector2(7.06,6.15),Vector2(5.85,6.15),Vector2(8.21,6.43)]
	for offset in [Vector2(8.21,6.43),Vector2(8.11,6.15),Vector2(7.51,4.73),Vector2(5.32,4.96)]:
		if s.nav.allows(18,offset):
			spots[4]=offset
			break
	print("SHOP ",spots)
	for i in 5:
		if not s.nav.allows(18,spots[i]):
			bad+=1
			printerr("FAIL shop floor ",i," ",spots[i])
			return
		s.people[i].zone=18
		s.people[i].p=spots[i]
		s.people[i].face=0.
		s.people[i].stair=-1.
	app.last_zone=-1
	app.tracked=Vector3.INF
	app.yaw=0.
	app.height_m=1.97
	app.distance=4.45

func probe()->void:
	var output:=evidence_dir()
	if output=="":
		quit(2)
		return
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save=SLOT
	s=app.sim
	art=app.art
	m=art.moments
	app.ui.motion_off=true
	print("READY ",Time.get_ticks_msec())
	app.tick(0.)
	s.minutes=13.*60.
	s.time=11.
	place_all()
	# 斜看小队，避免直朝街口时领队正好挡住两位回应者。
	app.yaw=-.58
	if "--shop-closeup" in OS.get_cmdline_user_args():arrange_shop()
	app._update_view()
	s.bag._add(3,"胶卷",1)
	check(not FileAccess.file_exists(SLOT),"隔离手动档为空")
	check(s.days.photos.is_empty(),"初始相册为空")
	if bad>0:
		app.free()
		quit(2)
		return
	print("PLACED ",Time.get_ticks_msec())
	await RenderingServer.frame_post_draw
	print("FIRST_DRAW ",Time.get_ticks_msec())
	app.take_photo()
	check(app.snapping and not app.ui.visible,"拍照待绘制，隐藏界面")
	app.save_game()
	check(app.save_after_photo and not FileAccess.file_exists(SLOT),"留影期间延后保存")
	app.take_photo()
	app.save_game()
	check(not FileAccess.file_exists(SLOT),"重复拍照不能提前覆盖")
	await RenderingServer.frame_post_draw
	await process_frame
	print("PHOTO_POST ",Time.get_ticks_msec())
	check(not app.snapping and not app.save_after_photo and app.ui.visible,"留影完毕，界面已恢复")
	check(s.days.photos.size()==1,"只有一张记录")
	check(FileAccess.file_exists(SLOT),"留影后落档")
	if s.days.photos.size()==1:
		var key:String=s.days.photos[0].id
		var path:String=app.photo_path(key)
		var pic:=Image.load_from_file(path)
		check(pic!=null and pic.get_width()>0 and pic.get_height()>0,"PNG 可解码")
		if pic!=null:
			print("PRINT ",key," size=",pic.get_size())
			check(pic.save_png(output+"snapshot.png")==OK,"导出证据")
		var back=Sim.new([[-120,-120,120,120]])
		check(back.read_at(SLOT) and back.days.photos.size()==1 and back.days.photos[0].id==key,"读回手帐与照片对应")
		print("READBACK photo_count=",back.days.photos.size()," pending=",m.pending.get("kind",""))
	var delay:float=wait_portrait(LAT_MAX+1.)
	check(delay>=LAT_MIN and delay<=LAT_MAX,"留影后自然回应时机")
	check(m.current.get("kind","")=="portrait" and int(m.current.get("lead",-1))==3 and int(m.current.get("friend",-1))==2,"Banban 领拍，Bibi 接梗")
	print("ACTION delay=",delay," who=",m.current.get("lead",-1)," friend=",m.current.get("friend",-1))
	for i in 11:app._process(.05)
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output+"portrait.png")==OK,"回应实拍")
	check(s.days.photos.size()==1,"回应不会再写一张")
	for i in 180:app._process(.05)
	check(m.current.is_empty() and m.pending.is_empty(),"回应按时收场，没有重复排队")
	print("PHOTO_SAVE_REAL ",checks," checks ",bad," failures")
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if bad else 0)
