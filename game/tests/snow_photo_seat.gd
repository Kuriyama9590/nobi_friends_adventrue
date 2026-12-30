extends SceneTree
## 用正式近景、服装和机位回归「那谁按快门啊？」。截图仅由 verify_render.ps1 隔离运行。
var app
var failures:=0
var rendered:=false
var failed:={}
var seen:={}
var samples:=0

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var folder:=OS.get_environment("APPDATA").replace("\\","/").simplify_path().to_lower()+"/"
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	if "--isolated" not in OS.get_cmdline_user_args() or AudioServer.get_driver_name()!="Dummy" or not folder.begins_with(base) or not user.begins_with(folder):
		quit(2)
		return
	rendered=DisplayServer.get_name()!="headless"
	run.call_deferred()

func check(ok:bool,what:String)->void:
	if ok or failed.has(what):return
	failed[what]=true
	failures+=1
	printerr("FAIL ",what)

func shot(name:String)->void:
	if not rendered:return
	app.eve.hud.tick_subtitle(2.)
	for f in 3:await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image.save_png(OS.get_environment("APPDATA").path_join(name+".png"))==OK,name+" 截图")
	print("SHOT ",name," ",image.get_size())

func feet()->void:
	# 把腹部网格顶点变换到脚掌椭球的局部空间，不能靠相机角度或衣服挡住空隙。
	for i in 3:
		var actor=app.art.models[i]
		var belly:MeshInstance3D=actor.parts.body.get_child(0)
		for side in ["left_foot","right_foot"]:
			samples+=1
			var foot:MeshInstance3D=actor.parts[side].get_child(0)
			var rel:=foot.global_transform.affine_inverse()*belly.global_transform
			var key:String=actor.hero+side
			# 同一对网格姿态只算一次接触。即使全身一同升降，仍须逐帧复核最低点。
			var axis:=foot.global_basis.transposed().y
			if not seen.has(key) or not seen[key].relative.is_equal_approx(rel) or not seen[key].axis.is_equal_approx(axis):
				var radii:=foot.mesh.get_aabb().size*.5
				var best:=INF
				for v in belly.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					best=minf(best,((rel*v)/radii).length())
				var offset:=INF
				for v in foot.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					offset=minf(offset,axis.dot(v))
				if not seen.has(key):print("SEAT ",key," closest=",snappedf(best,.001))
				check(best<=.9,key+" 脚跟接住腹部")
				seen[key]={"relative":rel,"axis":axis,"offset":offset}
			var lowest:float=foot.global_position.y+seen[key].offset
			var clearance:float=lowest-app.eve.scene.global_position.y-(.4475 if i==0 else .333)
			check(clearance>=-.002 and clearance<=.008,key+" 脚底贴住坐垫")

func play_photo(who:String,ending:String)->void:
	var eve=app.eve
	check(eve.start("photo"),"重看合影")
	if not eve.active:return
	for i in 150:
		if eve.story.phase=="pick":break
		eve.step(.1)
		feet()
	eve.freeze(true)
	var at:float=eve.story.clock
	for i in 20:eve.step(.1)
	check(eve.paused and eve.story.clock==at and eve.story.phase=="pick","暂停停在合影提问")
	feet()
	eve.freeze(false)
	for i in 90:eve.step(.1)
	check(eve.story.result=="" and eve.hud.areas.has(who),"等待读完，不自动替玩家决定")
	if not eve.hud.areas.has(who):
		eve.leave()
		return
	var pos:Vector2=eve.hud.areas[who].get_center()
	for down in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=1
		e.pressed=down
		e.position=pos
		app._input(e)
	check(eve.story.result==ending,"触摸选择 "+ending)
	var old:int=app.sim.days.photos.size()
	for i in 96:
		eve.step(.1)
		if not eve.active:break
		feet()
		if eve.capturing:
			check(not app.story_log.entry.visible and eve.hud.areas.is_empty(),"相册不带回顾入口和触控按钮")
			await RenderingServer.frame_post_draw
			await process_frame
	check(not eve.active and eve.scene==null and app.art.sim==app.sim,"退出后归还演员和日常场景")
	if eve.active:eve.leave()
	if rendered:
		check(app.sim.days.photos.size()==old+1,"合影只入册一次 "+ending)
		if app.sim.days.photos.size()==old+1:
			var source:String=ProjectSettings.globalize_path(app.photo_path(app.sim.days.photos[0].id))
			var pic:=Image.load_from_file(source)
			check(pic!=null and pic.get_size()==root.size,"合影保留完整视口 "+ending)
			check(DirAccess.copy_absolute(source,OS.get_environment("APPDATA").path_join("album_"+ending+".png"))==OK,"保留相册复核图")
	await process_frame

func other_poses()->void:
	# 同批巡查容易误判为悬空的拍毯、读书和抱团动作，保留对应正式镜头。
	var eve=app.eve
	for pose in [["book","listen","",.55],["midnight","group","hug",.5],["midnight","finish","hug",.3]]:
		check(eve.start(pose[0]),"进入 "+pose[0])
		if not eve.active:return
		eve.story.change(pose[1])
		eve.story.result=pose[2]
		eve.story.elapsed=eve.story.TIMES[pose[0]][pose[1]]*pose[3]
		eve.story.clock=eve.story.elapsed+12.
		eve.redraw()
		await shot(pose[1])
		eve.leave()
		await process_frame

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	app.tale.begin_daily()
	check(not app.eve.start("photo"),"独立日常档不进平安夜合影")
	app.sim.days.tale.key="end"
	app._update_view()
	app.ui.render()
	var eve=app.eve
	for look in [12,0]:
		for a in app.sim.people:a.look=look
		check(eve.start("photo"),"从手帐进入合影")
		if not eve.active:break
		eve.photo_done=true
		var story=eve.story
		var prefix:="" if look==12 else "plain_"
		seen.clear()
		for ending in ["center","catch","sit"]:
			var time:=0.
			for phase in story.TIMES.photo:
				story.change(phase)
				story.result=ending if phase in ["rush","snap","after"] else ""
				var seconds:float=story.TIMES.photo[phase]
				for u in [0.,.15,.274,.32,.5,.68,.773,.9,1.]:
					story.elapsed=seconds*u
					story.clock=time+story.elapsed
					eve.redraw()
					feet()
					if ending=="center" and phase=="pick" and u==.5:
						check(story.line()==["Banban","那谁按快门啊？"],"同一台词")
						await shot(prefix+"pick")
					if phase=="snap" and u==.68 and (look==12 or ending=="center"):
						await shot(prefix+ending)
					if look==12 and ending=="center" and phase in ["frame","rush"] and u==.5:
						await shot(phase)
					if ending=="center" and phase=="turn" and u==.274:
						await shot(prefix+"pat")
				time+=seconds
		for i in 5:app.art.wear(i,11)
		eve.scene.paint(app.art.models,eve.scene.global_position,"cover",1.,5.1)
		feet()
		eve.leave()
		await process_frame
	check(samples>2000 and seen.size()==6,"同时复查两套服装、三个结局与封面")
	for a in app.sim.people:a.look=12
	for choice in [["gap","center"],["yesbi","catch"],["banban","sit"]]:
		app.ui.motion_off=choice[1]!="center"
		await play_photo(choice[0],choice[1])
	app.ui.motion_off=false
	await other_poses()
	print("PHOTO_SEAT ",samples," samples")
	app.queue_free()
	await process_frame
	await process_frame
	print("PHOTO_SEAT ",failures," failures")
	quit(int(failures>0))
