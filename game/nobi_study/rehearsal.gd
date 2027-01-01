extends "res://nobi_study/friends.gd"
## 单独的动作排练入口。与样角共用 Bibi 精修定稿和展台，不写入试衣或小屋存档。
const Moves = preload("res://nobi_study/winter_moves.gd")
const Relay = preload("res://nobi_study/relay.gd")
const Play = preload("res://nobi_study/play_moves.gd")
const Ensemble = preload("res://nobi_study/ensemble.gd")
const Star = preload("res://nobi_study/star_toss.gd")
const LABELS := ["1   单人","2   双人","3   五人"]
const TITLES := [
	["伸懒腰","搓手取暖","打喷嚏","原地转圈"],
	["击掌","学我做","传颗星","双人舞"],
	["欢呼接力",Ensemble.NAMES[0],Ensemble.NAMES[1],Ensemble.NAMES[2]],
]
const TIMES := [
	[Moves.STRETCH,Play.WARM,Play.SNEEZE,Play.SPIN],
	[Moves.HIGH_FIVE,Play.MIRROR,Play.PASS,Play.WALTZ],
	[Relay.DURATION,Ensemble.DURATIONS[0],Ensemble.DURATIONS[1],Ensemble.DURATIONS[2]],
]
var star := Star.new()
var breath := preload("res://nobi_study/breath.gd").new()
var swap_slots:Array[Button] = []
var finder := Node2D.new()
var pieces:Array[Button] = []
var playlist:Button
var continuous := false
var countdown:Label
var all_pairs := PAIRS.duplicate()
var piece := 0
var duration := Moves.STRETCH
var clip := 0
var solo := 0
var duo := 0
var actions:Array[Button] = []
var swap_cast:Button
var playback:Button
var readout:Label
var cast_name:Label

func _ui() -> void:
	super._ui()
	for i in 5:
		for j in 5:
			if i!=j and not all_pairs.has(Vector2i(i,j)): all_pairs.append(Vector2i(i,j))
	add_child(star)
	add_child(breath)
	for item in hud.get_children(): item.hide()
	paper.hide()
	room.hide()
	room.night.environment.background_mode = Environment.BG_CANVAS
	room.night.environment.background_canvas_max_layer = -1
	title.text = "动作排练"
	title.size.x = 184
	title.show()
	for j in 3:
		actions.append(_control(LABELS[j],338+204*j,26,194,choose.bind(j)))
	playlist = _control("全部连播",1064,26,184,_playlist)
	swap_cast = _control("",1064,88,184,cycle_cast)
	cast_name = _text("",34,94,265,20)
	cast_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for j in 3:
		var b := _control("",[24,125,194][j],88,61 if j==1 else 93,_swap_slot.bind(j))
		b.tooltip_text = ["更换左边的伙伴","交换左右位置","更换右边的伙伴"][j]
		b.add_theme_font_size_override("font_size",17)
		swap_slots.append(b)
	for j in 4:
		pieces.append(_control("",314+164*j,88,154,select_piece.bind(j)))
	countdown = _text("",515,158,250,46)
	countdown.size.y = 74
	countdown.pivot_offset = Vector2(125,37)
	hud.add_child(finder)
	finder.draw.connect(_draw_finder)
	_control("重播",32,708,104,_replay)
	_control("上一帧",148,708,110,step.bind(-1))
	playback = _control("暂停",270,708,108,_pause)
	UI.face(playback,"primary",21)
	_control("下一帧",390,708,110,step.bind(1))
	timeline.value_changed.disconnect(_seek_pair)
	timeline.position = Vector2(530,714)
	timeline.size = Vector2(520,40)
	timeline.value_changed.connect(seek)
	timeline.show()
	readout = _text("",1050,718,207,19)
	_text("←  → 换动作      Tab 换人      拖动旋转      滚轮缩放      R 复位      空格暂停      ,  /  . 逐帧",96,765,1088,16)
	choose(0)

func _control(caption:String,x:int,y:int,w:int,callback:Callable) -> Button:
	var b := _chip(caption,x,y,w,50)
	b.pressed.connect(callback)
	_paint_chip(b,false,true)
	if y==88:UI.face(b,"sky",19)
	return b

func choose(index:int) -> void:
	clip = index
	select_piece(0)

func select_piece(index:int) -> void:
	piece = posmod(index,4)
	duration = TIMES[clip][piece]
	if clip==1 and piece==0 and duo>=PAIRS.size(): duo = 0
	clock = 0.0
	timeline.set_value_no_signal(0)
	timeline.max_value = duration
	paused = false
	_reset_view()
	for j in actions.size(): _paint_chip(actions[j],j==clip,true)
	for j in pieces.size():
		pieces[j].text = TITLES[clip][j]
		_paint_chip(pieces[j],j==piece,false)
	swap_cast.visible = clip != 2
	swap_cast.text = "换角色   Tab" if clip==0 else "换搭档   Tab"
	_update_cast()
	present()

func _playlist() -> void:
	continuous = not continuous
	playlist.text = "正在连播" if continuous else "全部连播"
	_paint_chip(playlist,continuous,true)
	if continuous: paused = false

func _update_cast() -> void:
	var pair:Vector2i = all_pairs[duo]
	cast_name.visible = clip!=1
	for j in 3:
		swap_slots[j].visible = clip==1
		swap_slots[j].text = [HEROES[pair.x],"换位",HEROES[pair.y]][j]
	match clip:
		0: cast_name.text = HEROES[solo]
		2: cast_name.text = "五小只"

func _swap_slot(slot:int) -> void:
	var pair:Vector2i = all_pairs[duo]
	var total := 3 if piece==0 else 5
	if slot==1:
		pair = Vector2i(pair.y,pair.x)
	else:
		var side := 0 if slot==0 else 1
		pair[side] = (pair[side]+1)%total
		if pair.x==pair.y: pair[side] = (pair[side]+1)%total
	duo = all_pairs.find(pair)
	_update_cast()
	present()

func _draw_finder() -> void:
	var power := Play.band(clock,0.42,0.86,5.12,5.76)
	var snap := Play.pulse(clock,3.12,0.15)+Play.pulse(clock,4.58,0.16)
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
		var p:Vector2 = Vector2(640,400)+corner*Vector2(603,176)*(1.0-0.025*snap)
		var color := Color("fff4ce",power*(0.6+0.4*snap))
		finder.draw_polyline(PackedVector2Array([p-Vector2(40*corner.x,0),p,p-Vector2(0,40*corner.y)]),color,4.0,true)

func cycle_cast() -> void:
	if clip==0: solo = (solo+1)%5
	elif clip==1: duo = (duo+1)%(PAIRS.size() if piece==0 else all_pairs.size())
	_update_cast()
	present()

func _pause() -> void:
	paused = not paused
	present()

func _replay() -> void:
	clock = 0.0
	paused = false
	present()

func seek(seconds:float) -> void:
	paused = true
	clock = clampf(seconds,0.0,duration)
	present()

func step(direction:int) -> void:
	seek(fposmod(clock+direction/24.0,duration))

func _reset_view() -> void:
	yaw = 0.0
	elevation = 0.094
	zoom = 1.0

func _unhandled_input(event:InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.echo and event.keycode not in [KEY_COMMA,KEY_PERIOD]: return
		match event.keycode:
			KEY_1,KEY_2,KEY_3: choose(event.keycode-KEY_1)
			KEY_TAB: cycle_cast()
			KEY_LEFT: select_piece(piece-1)
			KEY_RIGHT: select_piece(piece+1)
			KEY_SPACE: _pause()
			KEY_COMMA: step(-1)
			KEY_PERIOD: step(1)
			KEY_R: _reset_view()
			KEY_ESCAPE: get_tree().quit()
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT: dragging = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom*(0.9 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/0.9),0.42,1.45)
	elif event is InputEventMouseMotion and dragging:
		dragging = bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT)
		if dragging:
			yaw += event.relative.x*0.009
			elevation = clampf(elevation+event.relative.y*0.004,0.02,1.15)

func _process(delta:float) -> void:
	if not paused:
		clock += delta
		if clock>=duration:
			var rest := fposmod(clock,duration)
			if continuous:
				if piece==3: clip = (clip+1)%3
				select_piece(piece+1)
			clock = rest
	present()

func present() -> void:
	if not readout: return
	playback.text = "继续" if paused else "暂停"
	timeline.set_value_no_signal(clock)
	readout.text = "%.2f   /   %.2f 秒" % [clock,duration]
	var pair:Vector2i = all_pairs[duo]
	finder.visible = clip==2 and piece==3
	if finder.visible: finder.queue_redraw()
	countdown.visible = finder.visible and clock>=0.72 and clock<3.12
	if countdown.visible:
		var beat := (clock-0.72)/0.8
		countdown.text = str(maxi(1,3-floori(beat)))
		countdown.scale = Vector2.ONE*(1.0+0.14*exp(-6.0*fposmod(beat,1.0)))
	star.visible = clip==1 and piece==2
	breath.visible = clip==0 and piece in [1,2]
	var orbit := Basis(Vector3.UP,yaw)
	var span:float = [1.0,1.55,2.86][clip]
	set_piece.scale = Vector3(span,1,span)
	camera.size = [1.40,1.55,2.53][clip]*zoom
	camera.rotation.x = -elevation
	camera.position = Vector3.UP*0.40+camera.basis.z*5.0
	for i in models.size():
		var actor := models[i]
		var base := pads[i]
		actor.visible = clip==2 or (clip==1 and i in [pair.x,pair.y]) or (clip==0 and i==solo)
		base.visible = actor.visible
		if not actor.visible: continue
		var sample:Dictionary
		var x := 0.0
		var ratio:float = RATIO[i] if clip!=0 else 1.0
		match clip:
			0: sample = Moves.stretch(i,clock) if piece==0 else Play.solo(piece,i,clock)
			1:
				if piece==0:
					sample = Moves.high_five(i==pair.x,clock,pair.x==2)
					x = sample.x*SCALE
				else:
					sample = Play.duo(piece,i,i==pair.x,clock)
					var width:float = 102.0*(RATIO[pair.x]+RATIO[pair.y])+24.0
					x = (-1.0 if i==pair.x else 1.0)*width*0.5*SCALE
			2:
				sample = Relay.sample(i,clock) if piece==0 else Ensemble.sample(piece-1,i,clock)
				x = PLACES[i]*1.075
		actor.position = orbit*Vector3.RIGHT*x
		actor.rotation.y = yaw+sample.yaw
		actor.scale = Vector3.ONE*SCALE*ratio
		# 同步呼吸、耳朵和尾巴的循环相位。
		actor.animate(sample.pose,sample.face,clock*6.4/duration,false)
		base.position = actor.position
		base.rotation.y = actor.rotation.y
		base.scale = Vector3.ONE*ratio
		var jump := minf(actor.parts.left_foot.position.y,actor.parts.right_foot.position.y)-10.0
		base.get_child(0).scale = Vector3.ONE*0.71*lerpf(1.0,0.64,smoothstep(0.0,34.0,jump))
		base.get_child(0).position.y = 0.001
		base.get_child(3).hide()
		for j in 2:
			var foot:Vector3 = actor.parts[["left_foot","right_foot"][j]].position*SCALE
			var shade := base.get_child(j+1) as Node3D
			shade.position = Vector3(foot.x,0.002,foot.z)
			shade.visible = foot.y<13.0*SCALE
	if star.visible: star.place(models[pair.x],models[pair.y],clock,orbit,SCALE)
	if breath.visible: breath.breathe(models[solo],clock,piece==2)
