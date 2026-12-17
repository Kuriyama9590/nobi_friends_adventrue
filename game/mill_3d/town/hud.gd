extends Control
const Trim = preload("res://old_boat/story_trim.gd")
const UI = Trim.UI
const Atlas = preload("res://mill_3d/town/atlas.gd")
const Bearing = preload("res://old_boat/bearing.gd")
const Art = preload("res://mill_3d/town/inlay.gd")
const INK := Color("152d36")
const PAPER := Art.Etch.IVORY
const GOLD := Art.Etch.GLEAM
signal command(id: String)
signal chosen(index: int)
signal marked(id: String)
var field := Control.new()
var panel:=Control.new()
var speech:=preload("res://mill_3d/town/speech.gd").new()
var words:=""
var action: Button
var talk: Button
var chart := Atlas.new()
var mini := Atlas.new()
var arrow := Bearing.new()
var _time: Label
var _dial := Art.new("watch")
var _tools := Art.new("tools")
var _day: Label
var _rim: Control
var _flags: Dictionary
var _fold: Button
var _headline: Label
var _hours: Label
var _back: Button
var _inspect: Button
var _options: Array[Button] = []
var _map: Button
var _tip: Label
var _tray := Control.new()
var _map_frame: Art
var _help: Button
var _line := ""
var camera_help := "滚轮缩放　 F2 收起界面　 F1 收起帮助"


func _trim(node: Control,motif: String) -> void:
	var frame := Art.new(motif)
	frame.show_behind_parent = true
	node.add_child(frame)


func _button(parent: Control,r: Rect2,caption: String,callback: Callable,gold := false,motif := "") -> Button:
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",20)
	for state in ["normal","hover","pressed"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",INK if gold else PAPER)
	_trim(b,motif if not motif.is_empty() else "action" if gold else "option")
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func setup(plan: RefCounted,flags: Dictionary,seen: Dictionary) -> void:
	size = Vector2(1280,800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","PingFang SC","Noto Sans CJK SC"])
	theme.default_font=font
	var title := SystemFont.new()
	title.font_names = PackedStringArray(["Microsoft YaHei","PingFang SC","Noto Sans CJK SC"])
	title.font_weight=600
	theme.set_font("bold","Label",title)
	_flags=flags
	add_child(field)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.size=size
	_map=_blank(field,Rect2(18,16,166,62),"磨坊镇全图 · Tab","map")
	_map.add_child(_dial)
	_day=UI.label(_map,"",Rect2(64,6,91,19),14,GOLD,false,HORIZONTAL_ALIGNMENT_CENTER)
	_time=UI.label(_map,"",Rect2(64,23,91,31),22,PAPER,true,HORIZONTAL_ALIGNMENT_CENTER)
	_help=_blank(field,Rect2(190,27,38,38),"操作与提示 · F1","help")
	_help.text="?"
	_help.add_theme_font_size_override("font_size",19)
	_help.add_theme_color_override("font_color",PAPER)
	_trim(_help,"disc")
	field.add_child(arrow)
	arrow.unit="米"
	arrow.reserved=Rect2(1030,10,250,174)
	_rim=Control.new()
	_rim.size=Vector2(238,197)
	_rim.scale=Vector2.ONE*.78
	_rim.position=Vector2(1076,18)
	_rim.mouse_filter=Control.MOUSE_FILTER_IGNORE
	field.add_child(_rim)
	_map_frame=Art.new("rim")
	_rim.add_child(_map_frame)
	_fold=_blank(field,Rect2(1059,15,38,38),"收起小地图","fold")
	_fold.text="−"
	_fold.add_theme_font_size_override("font_size",21)
	_fold.add_theme_color_override("font_color",PAPER)
	_fold.add_theme_color_override("font_hover_color",GOLD)
	_trim(_fold,"disc")
	# 按需查看说明和工具。折叠时不留下透明的鼠标热区。
	field.add_child(_tray)
	_tray.position=Vector2(21,88)
	_tray.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_tray.hide()
	_tip=UI.label(_tray,"",Rect2(0,0,436,126),17,PAPER,false,HORIZONTAL_ALIGNMENT_CENTER)
	_trim(_tip,"help")
	var tools:=Control.new()
	_tray.add_child(tools)
	tools.position=Vector2(0,137)
	tools.size=Vector2(150,46)
	tools.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tools.add_child(_tools)
	for i in 3:
		_blank(tools,Rect2(5+46*i,1,46,44),["拉远镜头","拉近镜头","音效开关 · M"][i],["minus","plus","sound"][i])
	for m in [mini,chart]:
		m.full = m==chart
		m.plan=plan
		m.flags=flags
		m.seen=seen
		m.dismissed.connect(command.emit.bind("map"))
		m.marked.connect(marked.emit)
	mini.position=Vector2(11,11)
	_rim.add_child(mini)
	action=_button(field,Rect2(1210,727,48,48),"E",chosen.emit.bind(0),false,"disc")
	talk=_button(field,Rect2(1210,727,48,48),"F",command.emit.bind("talk"),false,"chat")
	# 操作按钮独立于角色台词。其余区域透明，角色和地表能延伸到屏幕下沿。
	add_child(panel)
	panel.size=size
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.z_index=2900
	_headline=UI.label(panel,"",Rect2(32,9,724,46),21,PAPER,true)
	_hours=UI.label(panel,"",Rect2(919,9,257,46),18,GOLD,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_back=_blank(panel,Rect2(1202,10,54,44),"返回 · Esc","cancel")
	_back.text="↩"
	_back.add_theme_color_override("font_color",PAPER)
	_back.add_theme_color_override("font_hover_color",GOLD)
	_back.add_theme_font_size_override("font_size",18)
	_trim(_back,"disc")
	_inspect=_button(panel,Rect2(1210,727,48,48),"E",chosen.emit.bind(0),false,"disc")
	_inspect.hide()
	for i in 4:
		_options.append(_button(panel,Rect2(0,729,120,43),"",chosen.emit.bind(i),i==0))
	add_child(speech)
	speech.font=font
	room_time(0,0)
	panel.hide()
	add_child(chart)
	chart.hide()


func _blank(parent: Control,r: Rect2,tip: String,cmd: String) -> Button:
	var b:=Button.new()
	b.position=r.position
	b.size=r.size
	b.tooltip_text=tip
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.accessibility_name=tip
	for key in ["normal","hover","pressed","focus"]: b.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	parent.add_child(b)
	if cmd=="fold": b.pressed.connect(_fold_map)
	else: b.pressed.connect(command.emit.bind(cmd))
	return b


func _fold_map() -> void:
	mini.visible=not mini.visible
	_map_frame.visible=mini.visible
	_fold.text="−" if mini.visible else "+"
	_fold.tooltip_text="收起小地图" if mini.visible else "展开小地图"
	_fold.accessibility_name=_fold.tooltip_text
	_fold.position.x=1059 if mini.visible else 1220
	arrow.reserved=Rect2(1030,10,250,174) if mini.visible else Rect2(1200,10,80,55)


func show_help(on: bool) -> void:
	_tray.visible=on
	_help.text="×" if on else "?"


func clear_sight(feet: PackedVector2Array,dt: float) -> void:
	var gap:=120.0
	if mini.visible:
		for p in feet:
			gap=minf(gap,maxf(985-p.x,p.y-330))
	var opacity:=.14+.86*smoothstep(0,100,gap)
	_rim.modulate.a=lerpf(_rim.modulate.a,opacity,1.-exp(-dt*16)) if dt>0 else opacity
	_fold.modulate.a=_rim.modulate.a if mini.visible else 1.


func refresh(minute: int,place: String,prompt: String,speaker: String,tip: String,walking := false) -> void:
	_time.text="%02d:%02d"%[minute/60,minute%60]
	_day.text="第 %d 天"%int(_flags.get("day",1))
	if _dial.minute!=minute:
		_dial.minute=minute
		_dial.queue_redraw()
	var line := place if tip.is_empty() else place+"　"+tip
	if _line!=line:
		_line=line
		_tip.text="方向键 / WASD 移动　 Shift 跑　 Tab 镇图\nE 互动　 F 交谈　 Esc 返回　 M 音效\n"+camera_help+"\n"+line
		_tip.add_theme_font_size_override("font_size",15 if theme.default_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x>394 else 17)
		_map.tooltip_text=place+" · 打开镇图 Tab"
	# 走过一排摊子时不反复弹字，驻足只显示有效按键。鼠标悬停才展开对象名。
	action.visible=not walking and not prompt.is_empty()
	talk.visible=not walking and not speaker.is_empty()
	talk.position.x=1146 if action.visible else 1210
	if action.visible:
		action.tooltip_text=prompt
		action.accessibility_name=prompt
	if talk.visible:
		talk.tooltip_text="和"+speaker+"说话"
		talk.accessibility_name=talk.tooltip_text


func audio(on: bool) -> void:
	_tools.music=on
	_tools.queue_redraw()


func room_time(day: int,minute: int) -> void:
	_hours.text="第 %d 天    %02d:%02d"%[day,minute/60,minute%60] if day>0 else ""
	_headline.visible=day>0
	_back.visible=day>0


func say(caption: String,line: String,choices: Array,free_roam := false) -> void:
	show_help(false)
	words=line
	panel.show()
	_headline.text=caption
	field.hide()
	_inspect.visible=free_roam
	if free_roam:
		_inspect.tooltip_text=str(choices[0])
		_inspect.accessibility_name=caption+"  "+line
		for b in _options: b.hide()
		return
	var x:=0.
	for i in _options.size():
		var b:=_options[i]
		b.visible=i<choices.size()
		if not b.visible: continue
		var key:="E" if i==0 else str(i+1)
		var single := choices.size()==1
		var quiet: bool = single and choices[i] in ["回头见","继续走","起身","离开","收好","返回"]
		b.text=key if quiet else key+"  "+str(choices[i])
		b.tooltip_text=str(choices[i]) if quiet else ""
		b.accessibility_name=caption+"  "+line+"  "+str(choices[i])
		b.add_theme_font_size_override("font_size",17)
		var width:=theme.default_font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
		b.size.x=clampf(ceilf(width)+44,56,298)
		b.position.x=x
		x+=b.size.x+13
	for b in _options:
		if b.visible: b.position.x+=roundf((1280.-x+13.)*.5)
