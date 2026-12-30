extends SceneTree
## 真实 life 舞台上的平安夜选择回归（无头、隔离 user://）。
## 覆盖五处等待、十二收尾、按钮/热点/拖动/触屏松手、暂停/留影/返回与自动连播。
const Story=preload("res://snow_street/eve_story.gd")
const LifeState=preload("res://snow_street/life_state.gd")
const OPTIONS:={
	"scarf":{"shared":"tassel","wrist":"bobo"},
	"star":{"big":"nobi","push":"bobo"},
	"book":{"peek":"leaf","turn":"bibi"},
	"photo":{"center":"gap","catch":"yesbi","sit":"banban"},
	"midnight":{"cheek":"cheek","hug":"bobo","run":"nobi"}
}
const PHASES:={
	"scarf":{"shared":"wait","wrist":"wait"},
	"star":{"big":"choose","push":"choose"},
	"book":{"peek":"listen","turn":"listen"},
	"photo":{"center":"pick","catch":"pick","sit":"pick"},
	"midnight":{"cheek":"ready","hug":"ready","run":"ready"}
}
const DEFAULTS:={
	"scarf":"wrist","star":"big","book":"turn","photo":"sit","midnight":"cheek"
}

var app
var eve
var sim
var checks:=0
var failures:=0

func _initialize()->void:
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or "--isolated" not in OS.get_cmdline_user_args() or not user.begins_with(base):
		printerr("请使用 --headless --audio-driver Dummy 和 --isolated，并把 APPDATA 等隔离到独立验证目录")
		quit(2)
		return
	go.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if ok:return
	failures+=1
	printerr("FAIL ",label)

func drive(scene:String,phase:String)->bool:
	if not eve.active:
		check(eve.start(scene),"Start "+scene)
	for i in 1500:
		if not eve.active:return false
		if eve.story.scene==scene and eve.story.phase==phase:return true
		eve.step(.1)
	return false

func finish(limit:=1600)->bool:
	for i in limit:
		if not eve.active:return true
		eve.step(.1)
	return not eve.active

func key(code:Key,down:=true)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	app._input(e)

func mouse(pos:Vector2,down:bool)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=pos
	e.pressed=down
	app._input(e)

func motion(pos:Vector2)->void:
	var e:=InputEventMouseMotion.new()
	e.position=pos
	e.button_mask=MOUSE_BUTTON_MASK_LEFT
	app._input(e)

func touch(pos:Vector2,down:bool,index:=6)->void:
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.position=pos
	e.pressed=down
	app._input(e)

func touch_drag(pos:Vector2,index:=6)->void:
	var e:=InputEventScreenDrag.new()
	e.index=index
	e.position=pos
	app._input(e)

func click_button(id:String)->void:
	check(eve.hud.areas.has(id),"HUD button exists "+eve.story.scene+"/"+id)
	if not eve.hud.areas.has(id):return
	var at:Vector2=eve.hud.areas[id].get_center()
	mouse(at,true)
	check(eve.story.result=="","Press does not commit "+id)
	mouse(at,false)

func click_hot(id:String)->void:
	check(eve.hot.has(id),"Hotspot exists "+eve.story.scene+"/"+id)
	if not eve.hot.has(id):return
	var at:Vector2=eve.hot[id]
	mouse(at,true)
	check(eve.story.result=="","Hotspot press waits for release "+id)
	mouse(at,false)

func check_choice_surface()->void:
	var choices:Array=eve.story.choices()
	for i in choices.size():
		var id:String=choices[i][0]
		check(eve.hot.has(id),"Visible choice hotspot "+eve.story.scene+"/"+id)
		if eve.hot.has(id):
			check(eve.controls.pick(eve,eve.hot[id])==id,"Hotspot hit "+eve.story.scene+"/"+id)
		check(eve.hud.areas.has(id),"Choice button "+eve.story.scene+"/"+id)
		if eve.hud.areas.has(id):
			check(eve.controls.pick(eve,eve.hud.areas[id].get_center())==id,"Button hit "+eve.story.scene+"/"+id)

func perform(scene:String,outcome:String,target:String)->void:
	match scene:
		"scarf":
			click_button(target)
		"star":
			var dx:float=-.24 if outcome=="big" else .24
			check(eve.hot.has("biscuit"),"Biscuit hotspot at choose")
			if eve.hot.has("biscuit"):
				var start:Vector2=eve.hot.biscuit
				var end:=start+Vector2(root.get_visible_rect().size.y*dx,0.)
				mouse(start,true)
				motion(end)
				check(eve.story.result=="","Biscuit drag waits for release")
				mouse(end,false)
		"book":
			click_button(target)
		"photo":
			if target=="gap":click_button(target)
			elif target=="yesbi":click_hot(target)
			else:click_hot("banban")
		"midnight":
			if target=="bobo":click_button("bobo")
			elif target=="nobi":
				# 用真实触屏拖动和松手覆盖零点助跑。
				var start:Vector2=eve.hot.nobi
				var end:=start+Vector2(root.get_visible_rect().size.y*.38,0.)
				touch(start,true)
				touch_drag(end)
				check(eve.story.phase=="ready" and eve.story.pull>.95 and eve.story.result=="","Touch pull waits for release")
				touch(end,false)
			else:click_hot("cheek")
	# 松手后立即反映分支结果。
	check(eve.story.result==outcome,"Action commits %s/%s got %s" % [scene,outcome,eve.story.result])
	check(not eve.story.waiting_for_choice(),"Branch wait cleared "+scene+"/"+outcome)

func verify_wait(scene:String,phase:String)->void:
	check(drive(scene,phase),"Reach "+scene+"/"+phase)
	check(eve.story.waiting_for_choice(),"Manual waits "+scene+"/"+phase)
	check(eve.story.result=="","No result before active choice "+scene+"/"+phase)
	check_choice_surface()
	for i in 80:eve.step(.1)
	check(eve.active and eve.story.scene==scene and eve.story.phase==phase,"Timeout holds "+scene+"/"+phase)
	check(eve.story.result=="" and eve.story.u()>=.999,"Full pose and empty result "+scene+"/"+phase)
	if scene=="scarf":
		var hint:String=eve.hud._line_label.text
		check("按钮" in hint and ("1、2" in hint)==(not app.ui.phone),"围巾提示随输入平台切换")
		check(eve.spoken_line==["",""] and not eve.hud._speaker_label.visible,"操作提示不冒充角色对白")
		eve.note="演出提示测试"
		eve.note_until=eve.story.clock+.15
		eve.step(.1)
		check(eve.hud._line_label.text==eve.note,"临时通知优先于操作提示")
		eve.step(.1)
		check(eve.hud._line_label.text==hint,"通知结束恢复操作提示")

func go()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.eve.audio=false
	app.user_save="user://choice_stage_%d.cfg"%Time.get_ticks_usec()
	app.ui.motion_off=true
	sim=app.sim
	eve=app.eve
	app.ui.show_page("手帐")
	app.ui.section("平安夜")
	app.ui.render()
	for i in 2:await process_frame
	# 中途中止、暂停、留影与按键都不会写入收尾。
	check(drive("scarf","wait"),"Enter scarf wait")
	var clock0:float=eve.story.clock
	eve.freeze(true)
	for i in 12:eve.step(.1)
	check(eve.paused and is_equal_approx(eve.story.clock,clock0) and eve.story.phase=="wait","Pause freezes stage and wait")
	eve.freeze(false)
	key(KEY_P)
	check(eve.active and eve.story.phase=="wait" and eve.story.result=="","Capture key preserves branch")
	eve.leave()
	check(not eve.active and sim.days.eve.count()==0,"Leaving branch records no outcome")
	await process_frame
	# 触屏右上角「返回」在每一幕开场都直接离场。
	for scene:String in Story.ORDER:
		check(eve.start(scene),"Start for return "+scene)
		check(eve.hud.areas.has("return"),"Return button exists "+scene)
		if eve.hud.areas.has("return"):
			var at:Vector2=eve.hud.areas["return"].get_center()
			touch(at,true)
			touch(at,false)
		check(not eve.active,"Touch return leaves "+scene)
		await process_frame
	# 十二个收尾都需主动选择，选完后后续演出无人操作也会收束。
	for scene:String in Story.ORDER:
		for outcome:String in OPTIONS[scene]:
			var phase:String=PHASES[scene][outcome]
			verify_wait(scene,phase)
			perform(scene,outcome,OPTIONS[scene][outcome])
			check(finish(),"Auto-finish after choice "+scene+"/"+outcome)
			check(sim.days.eve.last(scene)==outcome,"Recorded %s/%s got %s"%[scene,outcome,sim.days.eve.last(scene)])
			await process_frame
	check(sim.days.eve.count()==5,"Five scenes recorded")
	for scene:String in OPTIONS:
		for outcome:String in OPTIONS[scene]:
			check(sim.days.eve.seen(scene,outcome),"History contains "+scene+"/"+outcome)
	# 旧进度保留；主动连播在无人操作时仍走原五个默认收尾。
	var legacy:Dictionary={"last":{"scarf":"shared"},"seen":{"scarf":["shared"]}}
	check(sim.days.eve.restore(legacy),"Legacy history for one scene restores")
	eve.again=false
	check(eve.start("all"),"Start automatic five-scene viewing")
	check(eve.play_all and eve.story.auto_play,"Whole sequence marks auto mode")
	var auto_ok:=true
	var guard:=0
	while eve.active and guard<1600:
		if not eve.story.auto_play:auto_ok=false
		if eve.story.scene=="scarf" and eve.story.phase=="wait" and eve.story.u()>.5:
			check(not eve.hud._line_label.visible,"连播不提示必须选择")
		eve.step(.1)
		guard+=1
	check(not eve.active and auto_ok,"Automatic sequence finishes unattended")
	for scene:String in Story.ORDER:
		check(sim.days.eve.last(scene)==DEFAULTS[scene],"Auto default %s => %s got %s"%[scene,DEFAULTS[scene],sim.days.eve.last(scene)])
		check(sim.days.eve.seen(scene,DEFAULTS[scene]),"Auto default recorded "+scene)
	check(sim.days.eve.seen("scarf","shared"),"Old history kept after automatic replay")
	# 从客厅现场互动进入，再用屏幕右上角触屏返回，仍回到生活场景。
	app.ui.show_page("")
	sim.pace=1.
	for i in 5:
		sim.people[i].zone=1
		sim.people[i].p=LifeState.PARTY[i]
	for place in eve.HERE:
		var spot:Array=LifeState.Plan.PLACES[place]
		sim.people[0].p=Vector2(spot[1],spot[2])
		app._update_view()
		app.ui.render()
		check(eve.nearby()==eve.HERE[place],"Nearby entry "+place)
		app.interact()
		check(eve.active and eve.story.scene==eve.HERE[place],"Enter "+place)
		# 与实机一致，让同一帧的回顾入口先避开新出现的返回按钮，再发送触点。
		await process_frame
		if eve.active:
			check(eve.hud.areas.has("return"),"Return available "+place)
			if eve.hud.areas.has("return"):
				var at:Vector2=eve.hud.areas["return"].get_center()
				touch(at,true)
				touch(at,false)
			check(not eve.active,"Return to life "+place)
		await process_frame
	print("SNOW_EVE_CHOICE_STAGE checks=",checks," failures=",failures)
	app.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)
