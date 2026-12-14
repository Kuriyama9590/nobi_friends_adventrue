extends Control

## 独立的构图预演，不改变动作训练的时钟、站位和选中角色。
signal help_requested
signal clean_changed(value: bool)
const UI = preload("res://lab/ui.gd")
const Field = preload("res://world/battle_field.gd")
const Motion = preload("res://world/battle_motion.gd")
const Actor = preload("res://actor/actor.gd")
const Timeline = preload("res://lab/timeline.gd")
const BOUNDS := Rect2(30,82,1220,480)
const SPEEDS := [0.25,0.5,1.0,2.0]
const DOLLS := ["黄芽偶","红芽偶","紫芽偶"]
const HELP := [
	["点选 / 拖动","点左边选伙伴，点右边选练习偶。拖动调整站位"],
	["Tab / Shift + Tab","向后或向前选择战斗伙伴"],
	["1 / 2 / 3","待机、角色动作、Bobo 的近身盾击"],
	["4","轮流演示。近战会接近目标再回到原位"],
	["V","原地对比正面和向右，保持当前帧"],
	["T / G","切换对手数量，或显示站位线"],
	["空格 / ← →","暂停或继续，逐帧查看。也可拖动时间轴"],
	["L / R","切换循环，或还原两边站位"],
	["F2","隐藏界面和场地标记，再按一次恢复"],
	["F3 / Esc","返回动作训练，保留两边各自的进度"],
	["穿搭","在动作训练换好帽子或围巾，再来对比"],
	["场外","Yesbi 照管背包，不进入战斗演示"]]
var field := Field.new()
var hud := Control.new()
var heroes: Array[Button] = []
var quick := {}
var headings: Array[Button] = []
var amounts: Array[Button] = []
var speeds: Array[Button] = []
var guides: Button
var transport: Button
var repeat: Button
var counter: Label
var summary: Label
var timeline := Timeline.new()
var outfits: Array
var selected := 0
var action := "hold"
var frame := 0
var count := 0
var clock := 0.0
var playing := true
var looping := true
var speed := 2
var _segments: Array[Motion] = []
var _marks: Array[int] = []


func _ready() -> void:
	size = Vector2(1280,800)
	mouse_filter = MOUSE_FILTER_IGNORE
	field.position = BOUNDS.position
	field.size = BOUNDS.size
	add_child(field)
	field.picked.connect(select_hero)
	field.targeted.connect(func(_index): refresh())
	field.layout_changed.connect(refresh)
	field.repositioning.connect(choose.bind("hold"))
	hud.size = size
	hud.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(hud)
	_header()
	_console()
	_set_speed(2)
	choose("hold")


func _header() -> void:
	for i in 4:
		var hero: String = Actor.HEROES[i]
		var b := UI.button(hud,Rect2(388+i*119,19,112,48),hero,"",select_hero.bind(i),"friend")
		UI.portrait(b,hero)
		heroes.append(b)
	var support := UI.card(hud,Rect2(870,19,147,48),Color("f8f5e9"),14)
	UI.portrait(support,"Yesbi")
	UI.label(support,"Yesbi · 场外",Rect2(45,0,102,48),15,UI.MUTED,true)
	UI.button(hud,Rect2(1032,21,110,44),"快捷键","keyboard",help_requested.emit,"outlined","快捷键  F1")
	UI.button(hud,Rect2(1153,21,97,44),"净屏","",toggle_clean,"outlined","隐藏界面与标记  F2")


func _console() -> void:
	var bar := UI.card(hud,Rect2(30,578,1220,202))
	UI.label(bar,"动作",Rect2(22,14,52,40),17,UI.INK,true)
	quick.hold = UI.button(bar,Rect2(79,14,74,40),"待机","",choose.bind("hold"),"speed","待机  1")
	quick.gesture = UI.button(bar,Rect2(160,14,95,40),"专属动作","",choose.bind("gesture"),"speed","专属动作  2")
	quick.bump = UI.button(bar,Rect2(371,14,68,40),"盾击","",choose.bind("bump"),"speed","盾击  3")
	quick.relay = UI.button(bar,Rect2(262,14,102,40),"轮流演示","",choose.bind("relay"),"speed","全员依次播放  4")
	UI.label(bar,"朝向",Rect2(472,14,48,40),17,UI.INK,true)
	UI.label(bar,"对手",Rect2(723,14,48,40),17,UI.INK,true)
	for i in 2:
		headings.append(UI.button(bar,Rect2(528+i*78,14,71,40),["正面","向右"][i],"",
			_set_angle.bind(i==1),"speed","对比朝向  V"))
		amounts.append(UI.button(bar,Rect2(778+i*78,14,71,40),["单个","三个"][i],"",
			_set_single.bind(i==0),"speed","切换练习偶数量  T"))
	guides = UI.button(bar,Rect2(962,14,104,40),"站位线","",_toggle_guides,"outlined","显示辅助线  G")
	UI.button(bar,Rect2(1076,14,122,40),"还原站位","reset",field.reset_positions,"outlined","还原双方站位  R")
	UI.button(bar,Rect2(20,65,48,54),"","prev",step.bind(-1),"plain","上一帧  ←")
	transport = UI.button(bar,Rect2(75,65,54,54),"","pause",toggle_play,"transport","播放或暂停  空格")
	UI.button(bar,Rect2(138,65,48,54),"","next",step.bind(1),"plain","下一帧  →")
	repeat = UI.button(bar,Rect2(203,70,108,44),"循环","loop",_toggle_repeat,"outlined","循环  L")
	UI.select(repeat,true)
	counter = UI.label(bar,"",Rect2(336,68,150,48),19,UI.INK,true)
	summary = UI.label(bar,"",Rect2(475,68,380,48),16,UI.TEAL,true,HORIZONTAL_ALIGNMENT_CENTER)
	for i in SPEEDS.size():
		speeds.append(UI.button(bar,Rect2(865+i*85,71,75,42),str(SPEEDS[i]).trim_suffix(".0")+"×","",
			_set_speed.bind(i),"speed"))
	timeline.position = Vector2(30,131)
	timeline.size = Vector2(1160,58)
	timeline.scrubbed.connect(seek)
	bar.add_child(timeline)


func select_hero(index: int) -> void:
	if index < 0 or index >= heroes.size():
		return
	selected = index
	if action == "relay" or (action == "bump" and index != 1):
		choose("gesture")
	else:
		if _segments[0].hero != index:
			var previous: int = _segments[0].travel
			var old_frame := frame
			var resume := playing
			choose(action)
			if not resume:
				seek(old_frame - previous + _segments[0].travel)
		else:
			refresh()


func _segment(index: int, key: String) -> void:
	var part := Motion.new(index,key,count)
	_segments.append(part)
	if action == "relay":
		_marks.append(count)
		if part.travel > 0:
			_marks.append(count + part.travel + part.beat)
	else:
		_marks.append_array(part.marks())
	count += part.length


func choose(key: String) -> void:
	if not quick.has(key) or (key == "bump" and selected != 1):
		return
	action = key
	_segments.clear()
	_marks.clear()
	count = 0
	if key == "relay":
		for i in 4:
			_segment(i,"gesture")
			if i == 1:
				_segment(i,"bump")
	else:
		_segment(selected,key)
	frame = 0
	clock = 0
	_set_playing(true)
	refresh()


func refresh() -> void:
	var part := _segments[0]
	for s in _segments:
		if s.start > frame:
			break
		part = s
	if action == "relay":
		selected = part.hero
	var local: int = frame - part.start
	field.sample(part,local,float(frame)/count,outfits)
	counter.text = "%02d  /  %02d 帧" % [frame+1,count]
	timeline.refresh(frame,count,_marks)
	var title := part.label(local)
	summary.text = "%s  ·  %s    →    %s" % [Actor.HEROES[selected],title,DOLLS[field.target]]
	if action == "hold":
		summary.text = "%s  →  %s     ·     拖动调整站位" % [Actor.HEROES[selected],DOLLS[field.target]]
	if field.clean:
		return
	if not heroes[selected].get_meta("selected") or not quick[action].get_meta("selected"):
		for i in heroes.size():
			UI.select(heroes[i],selected == i)
		for key in quick:
			UI.select(quick[key],action == key)
		quick.gesture.get_node("Text").text = Motion.TITLES[selected]
		quick.gesture.accessibility_name = Motion.TITLES[selected]
		quick.bump.visible = selected == 1
	for i in 2:
		var angle := field.angled == (i == 1)
		var amount := field.single == (i == 0)
		if angle != headings[i].get_meta("selected"):
			UI.select(headings[i],angle)
		if amount != amounts[i].get_meta("selected"):
			UI.select(amounts[i],amount)


func _set_angle(value: bool) -> void:
	field.angled = value
	refresh()


func _set_single(value: bool) -> void:
	field.set_single(value)
	refresh()


func _toggle_guides() -> void:
	field.guides = not field.guides
	field.ink.queue_redraw()
	UI.select(guides,field.guides)


func toggle_clean() -> void:
	field.cancel_drag()
	field.clean = not field.clean
	hud.visible = not field.clean
	field.position = Vector2.ZERO if field.clean else BOUNDS.position
	field.size = size if field.clean else BOUNDS.size
	field.ink.queue_redraw()
	clean_changed.emit(field.clean)
	refresh()


func _set_speed(value: int) -> void:
	speed = value
	for i in speeds.size():
		UI.select(speeds[i],i == speed)


func _toggle_repeat() -> void:
	looping = not looping
	UI.select(repeat,looping)


func _set_playing(value: bool) -> void:
	playing = value
	var icon := transport.get_node("Icon")
	icon.symbol = "pause" if value else "play"
	icon.queue_redraw()


func toggle_play() -> void:
	if not playing and frame == count - 1 and not looping:
		seek(0)
	_set_playing(not playing)


func step(delta: int) -> void:
	seek(posmod(frame+delta,count) if looping else frame+delta)


func seek(value: int) -> void:
	_set_playing(false)
	frame = clampi(value,0,count-1)
	clock = frame
	refresh()


func advance(delta: float) -> void:
	if not playing:
		return
	clock += 24 * delta * SPEEDS[speed]
	if clock >= count:
		if not looping:
			seek(count-1)
			return
		clock = fmod(clock,count)
	if floori(clock) != frame:
		frame = floori(clock)
		refresh()


func handle_key(event: InputEventKey) -> void:
	match event.keycode:
		KEY_TAB: select_hero(posmod(selected+(-1 if event.shift_pressed else 1),4))
		KEY_1: choose("hold")
		KEY_2: choose("gesture")
		KEY_3: choose("bump")
		KEY_4: choose("relay")
		KEY_V: _set_angle(not field.angled)
		KEY_G: _toggle_guides()
		KEY_T: _set_single(not field.single)
		KEY_SPACE: toggle_play()
		KEY_LEFT: step(-1)
		KEY_RIGHT: step(1)
		KEY_L: _toggle_repeat()
		KEY_R: field.reset_positions()
		KEY_F2: toggle_clean()
