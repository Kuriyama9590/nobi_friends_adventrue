@abstract
extends Node2D

## 户外互动只推近原来的街景。进屋和登船才交给独立场景。
const Plan = preload("res://mill_3d/town/plan.gd")
const Land = preload("res://mill_3d/town/landscape.gd")
const Bank = preload("res://mill_3d/town/bank.gd")
const Hud = preload("res://mill_3d/town/hud.gd")
const Rooms = preload("res://mill_3d/town/rooms.gd")
const Moments = preload("res://mill_3d/town/moments.gd")
const Keepsakes = preload("res://mill_3d/town/keepsakes.gd")
const Story = preload("res://old_boat/story.tscn")
const BoatLamp = preload("res://mill_3d/town/boat_lamp.gd")
const Party = preload("res://old_boat/party.gd")
const Outfit = preload("res://old_boat/trail_outfit.gd")
const Clock = preload("res://old_boat/town_clock.gd")
const Sounds = preload("res://old_boat/sounds.gd")
const VIEW := Vector2(1280,800)
const MOMENTS := ["19","20","21","13","11","F1","boat","yellow","blue","red"]
const VOICES:={"11":1,"13":2,"20":2,"F1":4,"F3":4,"18":4,"boat":2,"yellow":1,"blue":4,"red":3}
var plan := Plan.new()
var land := Land.new()
var bank := Bank.new()
var field := Node2D.new()
var party := Party.new(plan)
var outfit := Outfit.new()
var clock := Clock.new()
var ui := Hud.new()
var flags := {}
var seen := {}
var overlay := CanvasLayer.new()
var active: Node2D
var location := ""
var nearby := ""
var speaker := ""
var marker := ""
var zoom := 0.87
var goal := 0.87
var elapsed := 0.0
var _keys := {}
var _talking := false
var _map_time := 0.0
var _room := false
var crowd := preload("res://mill_3d/town/crowd.gd").new()
var focus_move := preload("res://mill_3d/town/focus_move.gd").new()
var meter := preload("res://mill_3d/town/reel_meter.gd").new()
var fishing := preload("res://mill_3d/town/fishing_seat.gd").new()
var _pulling: Dictionary={}
var _audio := AudioStreamPlayer.new()
var _clips := {}
var _sound_on := false
var river: Node2D
var _on_river := false


func _ready() -> void:
	# 这里只存碰撞、骨架和动作坐标。可见街景统一由 street.gd 投影。
	field.hide()
	add_child(field)
	field.add_child(land)
	land.setup(plan)
	field.add_child(bank)
	field.add_child(party)
	party.z_index=80
	party.y_sort_enabled=true
	party._factor=0.68
	party._arrive(plan.stop("05")+Vector2.DOWN*3.1*Plan.M,[Vector2.ZERO,Vector2(-70,4),Vector2(70,4),Vector2(-42,60),Vector2(46,60)])
	outfit.attach(party)
	bank.setup(plan,party)
	add_child(overlay)
	overlay.layer=5
	overlay.add_child(ui)
	ui.setup(plan,flags,seen)
	ui.add_child(meter)
	meter.font=ui.theme.default_font
	meter.hide()
	focus_move.setup(overlay,self)
	for tree in land.forest:
		if tree.kind == "fir":
			ui.chart.woods.append(tree.position)
	ui.mini.woods=ui.chart.woods
	ui.command.connect(_command)
	ui.marked.connect(_mark)
	ui.chosen.connect(_choose)
	add_child(_audio)
	_audio.max_polyphony=4
	_audio.volume_db=-5
	get_window().focus_exited.connect(_release_controls)
	_update_field(0.0)


func _motion() -> Vector2:
	return Vector2(int(_keys.has(KEY_D) or _keys.has(KEY_RIGHT))-int(_keys.has(KEY_A) or _keys.has(KEY_LEFT)),
		int(_keys.has(KEY_S) or _keys.has(KEY_DOWN))-int(_keys.has(KEY_W) or _keys.has(KEY_UP)))


func _release_controls() -> void:
	_keys.clear()
	_pulling.clear()
	if location=="21" and active: active.scene.holding=false


func _reel_input(event: InputEvent) -> bool:
	var button:=0
	if event is InputEventKey and event.keycode in [KEY_E,KEY_SPACE,KEY_ENTER,KEY_1]:
		if event.echo: return true
		button=event.keycode
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		button=-1
	else: return false
	if not event.is_pressed():
		_pulling.erase(button)
		active.scene.holding=not _pulling.is_empty() and active.scene.mode=="reel"
		return false
	if active.scene.mode not in ["cast","bite","reel"]: return false
	_choose(0)
	if active.scene.mode=="reel": _pulling[button]=true
	_local_frame()
	return true


func _input(event: InputEvent) -> void:
	if focus_move.running():
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_ESCAPE,KEY_BACKSPACE]: _close()
			elif event.keycode in [KEY_E,KEY_SPACE,KEY_ENTER]: _pan(2.0)
			elif location=="21" and event.keycode in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_LEFT,KEY_DOWN,KEY_RIGHT]:
				_close()
		elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			_close()
		get_viewport().set_input_as_handled()
		return
	if _on_river and not ui.chart.visible: return
	if location=="21" and _reel_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and not event.pressed:
		_keys.erase(event.keycode)
		return
	if get_viewport().gui_get_focus_owner() is LineEdit: return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: Key=event.keycode
		if ui.chart.visible: ui.chart.key(k)
		elif k==KEY_TAB: _command("map")
		elif k==KEY_M: _command("sound")
		elif k in [KEY_ESCAPE,KEY_BACKSPACE]: _command("cancel")
		elif k==KEY_F: _command("talk")
		elif k==KEY_F1: _command("help")
		elif k in [KEY_E,KEY_ENTER,KEY_SPACE]: _choose(0)
		elif k in [KEY_1,KEY_2,KEY_3,KEY_4]: _choose(k-KEY_1)
		elif k in [KEY_EQUAL,KEY_PLUS,KEY_KP_ADD]: _command("plus")
		elif k in [KEY_MINUS,KEY_KP_SUBTRACT]: _command("minus")
		elif k==KEY_F2 and not active and not _talking:
			ui.show_help(false)
			ui.visible=not ui.visible
			party.focus=ui.visible
		elif k in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_LEFT,KEY_DOWN,KEY_RIGHT,KEY_SHIFT]:
			_keys[k]=true
			if k!=KEY_SHIFT and (_talking or location=="21"): _close()
		else: return
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _on_river or ui.chart.visible: return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT: _command("cancel")
		elif not active and not _talking:
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP: _command("plus")
				MOUSE_BUTTON_WHEEL_DOWN: _command("minus")


func _mark(id: String) -> void:
	marker=id
	if ui.chart.visible: _command("map")
	_map_time=0


func _command(id: String) -> void:
	if focus_move.running(): return
	match id:
		"help":
			if not active and not _talking and ui.field.visible:
				ui.show()
				party.focus=true
				ui.show_help(not ui._tray.visible)
		"sound":
			_sound_on=not _sound_on
			ui.audio(_sound_on)
			if _sound_on: _play("glass")
			else: _audio.stop()
		"cancel":
			if ui.chart.visible: _command("map")
			elif ui._tray.visible: ui.show_help(false)
			elif _room: active.cancel()
			elif active or _talking: _close()
			else: _mark("")
		"map":
			if active or _talking: return
			_keys.clear()
			ui.show()
			party.focus=true
			ui.show_help(false)
			ui.chart.visible=not ui.chart.visible
			ui.field.visible=not ui.chart.visible
			if _on_river:
				overlay.visible=ui.chart.visible
				river.process_mode=Node.PROCESS_MODE_DISABLED if ui.chart.visible else Node.PROCESS_MODE_INHERIT
				river.ui.visible=not ui.chart.visible and not river._clean
			if ui.chart.visible: ui.chart.refresh(party.leader.position,marker)
		"plus","minus":
			if not active: goal=clampf(goal*(1.18 if id=="plus" else 1/1.18),.62,1.6)
		"talk":
			if active or _talking or speaker.is_empty(): return
			var person: Dictionary=land.neighbors().get(speaker,{})
			if person.is_empty(): return
			_talking=true
			ui.show()
			party.focus=true
			_keys.clear()
			ui.say(person.title,person.line,["回头见"])
			_outside_speech()


func _play(key: String) -> void:
	if not _sound_on or key not in Sounds.KEYS: return
	if not _clips.has(key): _clips[key]=Sounds.make(key)
	_audio.stream=_clips[key]
	_audio.play()


func _choose(index: int) -> void:
	if ui.chart.visible or focus_move.running(): return
	if _talking: _close()
	elif active: active.choose(index)
	elif index==0:
		if not nearby.is_empty(): open_place(nearby)
		elif not speaker.is_empty(): _command("talk")


func open_place(id: String,board_now := false) -> void:
	if active or _talking or _on_river or id not in plan.available(flags) or id=="flowers": return
	_keys.clear()
	seen[id]=true
	ui.show()
	party.focus=true
	location=id
	focus_move.begin(id,plan,land)
	if id=="21": fishing.prepare(party,focus_move.site)
	if id=="08":
		if board_now or not _lamp_work(): return
		active=BoatLamp.new()
		field.add_child(active)
		active.changed.connect(_changed)
		active.finished.connect(_close)
		active.sound.connect(_play)
		active.begin(river,party,focus_move,plan.stop("08"),outfit)
		_pan(0)
		return
	if river and river.world.lantern.get_parent()==party:
		river.world.lantern.hide()
		party.light_at=Vector2.INF
	if id.begins_with("H"):
		var h: Dictionary=land.people.homes[id.substr(1).to_int()-1]
		var shift: Array=land.people.SHIFTS[id.substr(1).to_int()-1]
		flags.away=clock.minute>=shift[2] and clock.minute<shift[3]+h.distance/h.speed
	_room=plan.places.has(id) and plan.places[id].kind=="入"
	active=Rooms.new() if _room else Moments.new() if id in MOMENTS else Keepsakes.new()
	overlay.add_child(active)
	overlay.move_child(active,0)
	active.changed.connect(_changed)
	active.finished.connect(_close)
	active.sound.connect(_play)
	if _room:
		active.position.y=66
		active.set_hour.connect(_morning)
	active.begin(id,flags)
	if not _room:
		active.hide()
		active.set_process(false)
	if _room: ui.room_time(clock.day,clock.minute)
	active.process_mode=Node.PROCESS_MODE_DISABLED
	_pan(0)


func _changed(title: String,line: String,choices: Array) -> void:
	ui.say(title,line,choices,_room and not active.paused)
	if _room: _room_speech()
	elif focus_move.phase>=1: _outside_speech()


func _room_speech() -> void:
	if active.crossing_stairs():
		ui.panel.hide()
		ui.speech.clear()
		return
	if not active.paused or focus_move.phase<.85:
		ui.speech.clear()
		return
	var who: Node2D=active.talker()
	var editor: Rect2=active.editor.get_global_rect() if active.editor.visible else Rect2()
	ui.speech.follow(who,ui.words,active._cast,editor)


@abstract func _outside_speech() -> void


func _pan(dt: float) -> void:
	var entering:=focus_move.direction>0
	if location=="21" and focus_move.phase>=1. and (entering or fishing.time>0):
		fishing.advance(fishing.duration if dt>=2. else dt,entering)
		if not entering and fishing.time<=0: focus_move.advance(dt)
	else:
		focus_move.advance(dt)
		if location=="21" and entering and dt>=2.: fishing.advance(fishing.duration,true)
	var t:=focus_move.phase
	if focus_move.boat:
		if t>=.79 and not _on_river:
			_board()
			river.process_mode=Node.PROCESS_MODE_DISABLED
		elif t<.79 and _on_river:
			_leave_river()
	elif _room:
		active.visible=t>.61
		ui.panel.visible=t>.8
		_room_speech()
	focus_move.show_frame(ui,land.people,party)
	if focus_move.local:
		elapsed+=minf(dt,.08)
		_local_frame(minf(dt,.08))
	if (entering and t<1) or (not entering and t>0): return
	if entering and location=="21" and not fishing.ready(): return
	focus_move.end(ui,land.people,party)
	if entering:
		if focus_move.local: return
		if _on_river: river.process_mode=Node.PROCESS_MODE_INHERIT
		elif active: active.process_mode=Node.PROCESS_MODE_INHERIT
	else:
		_finish_close()


func _local_frame(dt:=0.) -> void:
	land.people.pause_walkers(dt)
	var site:=focus_move.site
	var state: Node=active.scene if active is Moments else active
	var p:=focus_move.phase
	var detail:=smoothstep(.14,.91,p)
	party.elapsed+=dt
	for i in party.actors.size():
		if i==0 and location=="21": continue
		var friend:=party.actors[i]
		friend.sample("idle",fposmod(party.elapsed*.49+i*.13,1.),false,false,false,friend.facing)
	match location:
		"08":
			active.modulate.a=detail
			_carry_lamp()
		"19": site.picnic.interact_local(state,p,elapsed)
		"21":
			site.fishing.interact_local(state,detail,elapsed)
			fishing.pose(party,site.fishing.tackle,state)
			meter.sync(state,1. if fishing.ready() else 0.)
			if state.mode!="reel": _pulling.clear()
	ui.panel.visible=p>.8 and not meter.visible
	if location=="21": ui.panel.visible=fishing.ready() and not meter.visible
	outfit.advance(dt,clock.darkness)
	_outside_speech()


func _morning(hour: int,minute: int) -> void:
	clock.day+=1
	clock.set_time(hour,minute)
	flags.day=clock.day
	flags.minute=clock.minute


func _close() -> void:
	if active is BoatLamp and focus_move.direction>=0: active.finish(outfit)
	if location!="" and focus_move.phase>0:
		if focus_move.direction<0: return
		focus_move.direction=-1
		_release_controls()
		if active: active.process_mode=Node.PROCESS_MODE_DISABLED
		if _on_river: river.process_mode=Node.PROCESS_MODE_DISABLED
		elif not focus_move.local:
			land.sync(party.leader.position,clock.minute,elapsed)
			crowd.arrange(plan,party,land.neighbors(),0)
		_pan(0)
		return
	if focus_move.running(): focus_move.end(ui,land.people,party)
	_finish_close()


func _finish_close() -> void:
	ui.speech.clear()
	meter.hide()
	_pulling.clear()
	var depart: bool=active is BoatLamp and active.board
	if active:
		active.hide()
		active.set_process(false)
		active.queue_free()
		active=null
	if flags.get("scarf",false) and not flags.get("wore_scarf",false):
		flags.wore_scarf=true
		if not outfit.worn: outfit.toggle()
	if location=="F1" and flags.get("apple",false): outfit.celebrate("orchard")
	_room=false
	_talking=false
	location=""
	ui.panel.hide()
	ui.room_time(0,0)
	ui.field.show()
	_map_time=0
	_update_field(0)
	if depart: open_place("08",true)


func _lamp_work() -> bool:
	return river!=null and river.step in [river.Step.GATHER,river.Step.TIE,river.Step.MAGIC]


func _carry_lamp() -> void:
	if not river or river.step<river.Step.READ or river.step>=river.Step.PHOTO: return
	var jar: Node2D=river.world.lantern
	if jar.get_parent()!=party:
		# 登船推镜时随队伍淡出。绝对层级与镇上排序一致，罐灯处在手掌后面。
		jar.reparent(party,false)
		jar.z_as_relative=false
	jar.show()
	jar.scale=party.leader.scale*river.River.Lamp.JAR_SCALE
	jar.rotation=.18*sin(party.steps[0]*TAU) if party.walking else 0.
	jar.position=party.hold_lamp()-jar.transform.basis_xform(river.River.Props.GRIP)
	jar.z_index=party.leader.z_index+6
	party.light_at=jar.position


func _board() -> void:
	if not river:
		river=Story.instantiate()
		river.town_clock=clock
		add_child(river)
		river.back_to_town.connect(_return_to_town)
		river.town_map_requested.connect(_command.bind("map"))
		river.ui.compass.tooltip_text="打开磨坊镇全图（Tab）"
		river.ui.compass.accessibility_name=river.ui.compass.tooltip_text
	if river.world.lantern.get_parent()==party:
		river.world.lantern.reparent(river.world,false)
		river.world.lantern.z_as_relative=true
		party.light_at=Vector2.INF
	_on_river=true
	overlay.hide()
	river.process_mode=Node.PROCESS_MODE_INHERIT
	river.show()
	river.ui.show()
	river._keys.clear()
	river._sync_clock()
	river.world.board(true)
	river._events(0)
	river.world.advance(0)
	river._refresh()
	river._navigation()
	if river.world.outfit.worn!=outfit.worn: river.world.outfit.toggle()
	if bool(river._river.playing)!=_sound_on: river._audio()


func _return_to_town() -> void:
	_close()


func _leave_river() -> void:
	_on_river=false
	river._keys.clear()
	river.process_mode=Node.PROCESS_MODE_DISABLED
	river.hide()
	river.ui.hide()
	river._clean=false
	river.party.focus=true
	river.world.board(false)
	if river.world.outfit.worn!=outfit.worn: outfit.toggle()
	flags.scarf=outfit.worn
	flags.wore_scarf=outfit.worn
	flags.lamp=river.step>=river.Step.PHOTO
	_sound_on=river._river.playing
	ui.audio(_sound_on)
	if _sound_on: river._audio()
	overlay.show()
	land.sync(party.leader.position,clock.minute,elapsed)
	crowd.arrange(plan,party,land.neighbors(),0)
	_carry_lamp()


func _process(delta: float) -> void:
	if focus_move.running():
		_pan(minf(delta,.08))
		return
	if _on_river or ui.chart.visible or _talking: return
	var dt:=minf(.08,delta)
	if active:
		if _room:
			if not active.paused: clock.advance(delta)
			flags.minute=clock.minute
			flags.day=clock.day
			active.walk(_motion(),_keys.has(KEY_SHIFT),dt)
			if _room and active:
				ui.room_time(clock.day,clock.minute)
				ui._inspect.visible=not active.paused and _motion()==Vector2.ZERO
				_room_speech()
		else:
			elapsed+=dt
			active._process(dt)
			if active and not focus_move.running(): _local_frame(dt)
		return
	clock.advance(delta)
	elapsed+=dt
	party.advance(_motion(),dt,_keys.has(KEY_SHIFT))
	_update_field(dt)


func _update_field(dt: float) -> void:
	var p:=party.leader.position
	flags.minute=clock.minute
	flags.day=clock.day
	zoom=lerpf(zoom,goal,1-exp(-dt*9.5))
	land.sync(p,clock.minute,elapsed)
	crowd.arrange(plan,party,land.neighbors(),dt)
	p=party.leader.position
	bank.advance(dt,elapsed)
	_carry_lamp()
	outfit.advance(dt,clock.darkness)
	nearby=""
	var best:=110.0
	var ids:=plan.available(flags)
	for id in ids:
		if id=="flowers": continue
		var d:=p.distance_to(plan.stop(id))
		if id in ["19","21"] and plan.places[id].rect.has_point(p): d=0
		if d<best:
			best=d
			nearby=id
	speaker=""
	var people:=land.neighbors()
	best=155
	for who in people:
		var d:=p.distance_to(people[who].point)
		if d<best:
			best=d
			speaker=who
	if not nearby.is_empty(): seen[nearby]=true
	if speaker!="" and flags.get("bread_name","")!="" and p.distance_to(plan.stop("05"))<6*Plan.M:
		var person: Dictionary=people[speaker]
		if person.title.contains("客"): person.line="请拿两个「%s」，还热着的那个留给我！"%flags.bread_name
	var meadow:=p.distance_to(plan.stop("flowers"))<255
	if meadow: seen.flowers=true
	if marker not in ids or marker==nearby or (marker=="flowers" and meadow): marker=""
	ui.arrow.visible=not marker.is_empty()
	var place: String=plan.title(nearby) if nearby!="" else "野花坡" if meadow else "冰市" if p.x>120*Plan.M and p.y>79*Plan.M else "东岸" if p.x>115*Plan.M else "北巷" if p.y<38*Plan.M else "南巷" if p.y>104*Plan.M else "主街"
	var prompt: String=""
	if nearby!="":
		prompt="登上旧船" if nearby=="08" else ("进入" if plan.places.has(nearby) and plan.places[nearby].kind=="入" else "看看") +place
		match nearby:
			"08":
				if _lamp_work(): prompt="在跳板边做灯或登船"
			"19": prompt="坐下吃春饼"
			"21": prompt="坐下钓鱼"
			"20": prompt="听一听泉水"
			"13": prompt="敲风铃"
			"F1": prompt="和 Yesbi 摘苹果"
			"11": prompt="一起摊春饼"
			"boat": prompt="看看纸船"
			_:
				if nearby.begins_with("H"): prompt="敲门 · "+place
	var help:=""
	if meadow: help="嘘，粉蝶停在 Yesbi 头顶了。" if bank.on_leaf else "在花丛里停一停，蝴蝶会回来。"
	elif nearby=="21": help="咬钩后按住提竿，松开卸力，留在绿区。"
	elif flags.get("searching",false):
		help="玻璃珠 %d / 3　集齐后送回芦苇湾"%[int(flags.get("red",false))+int(flags.get("yellow",false))+int(flags.get("blue",false))]
	ui.refresh(clock.minute,place,prompt,people[speaker].title if speaker!="" else "",help,_motion()!=Vector2.ZERO)
	_map_time-=dt
	if _map_time<=0:
		ui.mini.refresh(p,marker)
		_map_time=.10
