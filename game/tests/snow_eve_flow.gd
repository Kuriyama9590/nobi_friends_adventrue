extends SceneTree
## 从手帐与客厅进入，再用真实键鼠与触摸事件操作，核对离场、拍摄、替身与存档边界。
## 用隔离 APPDATA 和 Dummy。图形录入只允许不可见桌面加 --isolated。
const Sim=preload("res://snow_street/life_state.gd")
const Story=preload("res://snow_street/eve_story.gd")
const OPTIONS=preload("res://snow_street/eve_memory.gd").OPTIONS
var app
var eve
var sim
var film:=false
var bad:=0
var checks:=0
var screenshot:=""
var slot:=""
var saved_photos:=0

func _initialize()->void:
	film=DisplayServer.get_name()!="headless"
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var folder:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if not user.begins_with(folder) or AudioServer.get_driver_name()!="Dummy" or (film and not "--isolated" in OS.get_cmdline_user_args()):
		printerr("请使用隔离的 game/builds/verify 子目录和无声后台")
		quit(2)
		return
	slot="user://eve_flow_%d.cfg"%Time.get_ticks_usec()
	go.call_deferred()

func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		bad+=1
		push_error(why)

func key(code:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.pressed=down
		app._input(e)

func press(where:Vector2,touch:=false,down:=true,finger:=3)->void:
	if touch:
		var e:=InputEventScreenTouch.new()
		e.index=finger
		e.position=where
		e.pressed=down
		app._input(e)
	else:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=where
		e.pressed=down
		app._input(e)

func drag(where:Vector2,touch:bool)->void:
	if touch:
		var e:=InputEventScreenDrag.new()
		e.index=3
		e.position=where
		app._input(e)
	else:
		var e:=InputEventMouseMotion.new()
		e.position=where
		e.button_mask=MOUSE_BUTTON_MASK_LEFT
		app._input(e)

func act(item:String,touch:=false,dx:=0.,hold:=0.,button:=false)->void:
	var table:Dictionary=eve.hud.areas if button else eve.hot
	check(table.has(item),"%s/%s 缺少 %s"%[eve.story.scene,eve.story.phase,item])
	if not table.has(item):return
	var point:Vector2=table[item].get_center() if button else table[item]
	check(Rect2(Vector2.ZERO,root.get_visible_rect().size).has_point(point),"目标在屏外 "+item+" "+str(point))
	check(eve.controls.pick(eve,point)==item,"命中其他对象 "+item)
	press(point,touch)
	if dx!=0.:
		point.x+=dx*root.get_visible_rect().size.y
		drag(point,touch)
	if hold>0.:
		for n in ceili(hold/.08):app._process(.08)
		if item=="ear":check(eve.story.phase=="hold" and eve.story.holding,"按住时应一直托耳")
		if item=="biscuit":check(eve.story.phase=="follow" and absf(eve.story.slide)>.3,"饼干拖动跟随")
	press(point,touch,false)

func seek(phase:String)->void:
	for n in 280:
		if not eve.active or eve.story.phase==phase:break
		app._process(.1)
	check(eve.active and eve.story.phase==phase,"未到 "+phase+"，停在 "+eve.story.phase)

func finish()->void:
	for n in 1300:
		if not eve.active:break
		app._process(.1)
		if eve.capturing:await RenderingServer.frame_post_draw
	check(not eve.active,"片段没有正常归还控制")
	if eve.active:eve.leave()
	await process_frame

func wait_open()->void:
	var phase:String=eve.story.phase
	for n in 120:
		if eve.story.u()>=1.:break
		eve.step(.05)
	var ids:Array=eve.story.choices().map(func(item):return item[0])
	var missing:Array=ids.filter(func(id):return not eve.hot.has(id))
	var outside:Array=ids.filter(func(id):return not Rect2(Vector2.ZERO,root.get_visible_rect().size).has_point(eve.hot[id]))
	var wrong:Array=ids.filter(func(id):return eve.controls.pick(eve,eve.hot[id])!=id)
	check(eve.story.waiting_for_choice() and eve.story.phase==phase and eve.story.result=="" and eve.story.u()>=.995,
		"满窗仍等待手动选择 "+phase)
	check(missing.is_empty() and outside.is_empty() and wrong.is_empty(),
		"手动选择可达 "+phase+" missing="+str(missing)+" outside="+str(outside)+" wrong="+str(wrong))
	print("MANUAL HOLD ",phase," choices=",ids," u=",eve.story.u())

func outside()->Array:
	return [sim.selected,sim.people.duplicate(true),sim.teams.duplicate(true),sim.bag.dump().duplicate(true),sim.time,
		sim.minutes,sim.pace,sim.year,sim.month,sim.date,sim.meeting,sim.days.shared,sim.days.visits,sim.tree_on,sim.dirt,
		sim.story,app.yaw,app.height_m,app.distance,app.bird,app.camera.transform,app.camera.projection,app.ui.page,app.ui.section_name]

func launch(which:String)->void:
	check(eve.start(which),"无法进入 "+which)
	check(eve.active and app.sim==sim and app.art.sim!=sim and not app.ui.visible,"近景与生活没有隔离")
	check(eve.story.auto_play==(which=="all"),"单段手动、连播自动 "+which)
	check(not eve.start(which),"重复进场")
	var t:float=sim.time
	key(KEY_J)
	key(KEY_B)
	key(KEY_5)
	key(KEY_SPACE)
	var at:float=eve.story.clock
	app._process(.08)
	check(eve.paused and is_equal_approx(at,eve.story.clock),"暂停时演出仍在前进")
	key(KEY_SPACE)
	check(not eve.paused and sim.time==t,"暂停改变生活进度")

func verify_restore(before:Array)->void:
	var after:=outside()
	for i in before.size():
		if before[i] is Transform3D:check(before[i].is_equal_approx(after[i]),"机位未复原")
		else:check(before[i]==after[i],"离场后状态 %d 被修改"%i)
	check(app.ui.visible and app.art.sim==sim and not app.held and not app.pointing,"离场后输入残留")
	for i in 5:check(app.art.models[i].scale.is_equal_approx(Vector3.ONE*app.Art.Cast.HOME_UNIT*app.Art.Cast.RATIO[i]),"演出改变模型大小")
	for i in 2:
		for mat in [app.art.models[i].surface,app.art.models[i].outline]:
			check(mat.get_shader_parameter("cheek_plane")==Vector4.ZERO,"离场还在挤脸")

func go()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	eve=app.eve
	app.user_save=slot
	app.ui.motion_off=true
	app.ui.show_page("手帐")
	app.ui.section("平安夜")
	app.yaw=.69
	sim.pace=0.
	sim.people[2].look=0
	sim.people[3].look=3
	app._update_view()
	app.ui.render()
	for f in 3:await process_frame
	var before:=outside()
	launch("book")
	var ear:Vector2=eve.hot.ear
	press(ear,true)
	press(ear+Vector2(16.,0),true,true,7)
	press(ear+Vector2(16.,0),true,false,7)
	press(ear,true,false)
	check(eve.controls.pointer==eve.controls.IDLE and not eve.story.holding,"多指留下长按")
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(eve.paused,"失焦应暂停")
	key(KEY_ESCAPE)
	check(sim.days.eve.count()==0,"中途中止写入结尾")
	verify_restore(before)
	await process_frame
	launch("all")
	seek("wait")
	key(KEY_H)
	check(eve.hud.areas.is_empty(),"隐藏界面后不应命中按钮")
	key(KEY_H)
	check(eve.hud.areas.has("return"),"重新显示后没有返回按钮")
	key(KEY_ESCAPE)
	check(not eve.play_all and sim.days.eve.count()==0,"中断连播留下状态")
	verify_restore(before)
	await process_frame
	for which in Story.ORDER:
		for result in OPTIONS[which]:
			var photo_before:int=sim.days.photos.size()
			launch(which)
			var touch:bool=checks%2==0
			match which:
				"scarf":
					seek("wait")
					wait_open()
					if result=="shared":
						act("tassel",true,0.,.35)
						check(eve.story.phase=="unwrap","最后一刻扯围巾，松手前被默认选择覆盖")
					else:
						act("bobo",touch)
				"book":
					if result=="peek":
						act("ear",true,0.,5.1)
						check(eve.story.phase=="cover","松手应落回耳朵")
						seek("listen")
						wait_open()
						act("leaf")
					else:
						act("ear")
						seek("hold")
						act("ear",false,0.,0.,true)
						seek("listen")
						wait_open()
						act("bibi")
				"star":
					seek("follow")
					act("biscuit",touch,-.17,4.7)
					check(eve.story.phase=="nibble","松手应咬饼干")
					seek("choose")
					wait_open()
					if result=="big":key(KEY_F)
					else:act("biscuit",true,.26)
				"photo":
					act("camera",true)
					act("reflection")
					seek("pick")
					wait_open()
					if result=="center":act("gap",true)
					if result=="catch":act("yesbi",false,0.,0.,true)
					if result=="sit":act("banban",touch)
					seek("snap")
					while eve.story.u()<.55:app._process(.05)
					check(eve.hud.areas.is_empty(),"快门前不可见的按钮仍能触发")
					if film and result=="center":
						var save:=InputEventKey.new()
						save.keycode=KEY_S
						save.ctrl_pressed=true
						save.pressed=true
						app._input(save)
						check(eve.pending_save and not FileAccess.file_exists(slot),"快门尚未落下就提前存档")
				"midnight":
					act("bobo",false)
					seek("ready")
					check(eve.clock_start>0.,"错过零点")
					wait_open()
					if result=="run":
						act("nobi",true,.31,.48)
						check(eve.story.pull>.85,"拖动蓄力丢失")
					elif result=="hug":act("bobo",false,0.,0.,true)
					else:act("cheek",touch)
					seek("next")
					if result=="run":act("banban")
			await finish()
			print("ENDING ",which,"/",result," = ",sim.days.eve.last(which))
			check(sim.days.eve.last(which)==result,"结尾不符 "+result)
			var diff:int=sim.days.photos.size()-photo_before
			check(diff==(1 if which=="photo" and film else 0),"单幕照片数量不符")
			if diff>0:
				var id:String=sim.days.photos[0].id
				var pic:=Image.load_from_file(app.photo_path(id))
				check(pic!=null and not pic.is_empty() and pic.get_width()==root.size.x,"照片不可用")
				if result=="center":
					var saved_now:=Sim.new(app.district.get_meta("paths"))
					check(saved_now.read_at(slot) and saved_now.days.photos==sim.days.photos,"按下保存时快门拍到的合影未入档")
					check(saved_now.days.eve.last("photo")=="","片段播完前提前记录了结尾")
			verify_restore(before)
	check(sim.days.eve.count()==5 and sim.days.stamps==0,"场次或雪景印记不符")
	launch("all")
	await finish()
	verify_restore(before)
	for which in OPTIONS:
		for ending in OPTIONS[which]:check(sim.days.eve.seen(which,ending),"历史结尾丢失 "+ending)
	check(sim.days.photos.size()==(4 if film else 0),"连续播放照片数量不符")
	check(sim.save_at(slot),"无法保存手帐")
	var fresh:=Sim.new(app.district.get_meta("paths"))
	check(fresh.read_at(slot),"无法读回手帐")
	check(fresh.days.eve.save()==sim.days.eve.save() and fresh.days.photos==sim.days.photos,"结尾或相册读回不符")
	app.ui.show_page("")
	sim.pace=1.
	for i in 5:
		sim.people[i].zone=1
		sim.people[i].p=Sim.PARTY[i]
	for place in eve.HERE:
		var spot:Array=Sim.Plan.PLACES[place]
		sim.people[0].p=Vector2(spot[1],spot[2])
		app._update_view()
		app.ui.render()
		check(eve.nearby()==eve.HERE[place],"家中入口 "+place)
		app.interact()
		check(eve.active and eve.story.scene==eve.HERE[place],"没有从"+place+"进入")
		if eve.active:
			var entry:Button=app.story_log.entry
			check(entry.visible and not entry.get_global_rect().intersects(eve.hud.areas["return"]),"进场首帧总览挡住返回 "+place)
			act("return",true,0.,0.,true)
		check(not eve.active,"返回按钮失效")
		await process_frame
	sim.story=8.
	sim.days.night.ending=true
	sim.days.night.closer=false
	app._update_view()
	var point:Vector2=app.camera.unproject_position(app.art.models[1].parts.head.global_position)
	app.point_begin(point,true,false)
	app.point_end(point)
	check(sim.days.night.closer,"首晚点 Bobo 未响应")
	print("EVE FLOW ",checks," checks, ",bad," errors, photos ",sim.days.photos.size())
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if bad else 0)
