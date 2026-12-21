extends SceneTree
## 一首歌按实时时钟完整播放，必须在后台配 --audio-driver Dummy 运行。
var app
var machine
var cursor:=0
var taps:=0
var worst:=0.
var errors:=0
var start_ms:=0
var paused_at:=-1
var frozen:=""
func _initialize()->void:run.call_deferred()

func press(code:int)->void:
	var key:=InputEventKey.new()
	key.keycode=code
	key.pressed=true
	root.push_input(key,true)
	key.pressed=false
	root.push_input(key,true)

func run()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	for i in 5:
		var a:Dictionary=app.sim.people[i]
		a.zone=5
		a.p=app.sim.position_for(5,Vector2(-49,-64.6),i)
	app._update_view()
	await process_frame
	machine=app.arcade
	press(KEY_F)
	frozen=str(app.sim.people)
	press(KEY_2)
	press(KEY_SPACE)
	start_ms=Time.get_ticks_msec()
	while Time.get_ticks_msec()-start_ms<58000 and machine.active and machine.phase!="end":
		await process_frame
		if machine.phase!="play":continue
		var t:float=machine.t
		if t>8.21 and paused_at<0:
			press(KEY_SPACE)
			paused_at=Time.get_ticks_msec()
			continue
		if machine.paused:
			if Time.get_ticks_msec()-paused_at>350:press(KEY_SPACE)
			continue
		while cursor<machine.song.notes.size() and machine.song.notes[cursor].t<=t:
			var note:Dictionary=machine.song.notes[cursor]
			cursor+=1
			if note.cpu:continue
			worst=maxf(worst,t-note.t)
			press(KEY_F if note.rim else KEY_D)
			taps+=1
			if note.state!=1:errors+=1
	if not machine.active or machine.phase!="end":
		printerr("Did not complete. phase=",machine.phase," time=",machine.t)
		quit(1)
		return
	if not app.sim.arcade.has("stub") or machine.reward!=8 or paused_at<0 or frozen!=str(app.sim.people):errors+=1
	print("Rehearsal ",machine.t," s, ",cursor," notes, ",taps," taps, worst lag ",worst," s, ",machine.song.score," pts, ",machine.reward," tickets, ",errors," failures")
	press(KEY_ESCAPE)
	if machine.active:errors+=1
	app.queue_free()
	await process_frame
	await create_timer(.27).timeout
	quit(1 if errors else 0)
