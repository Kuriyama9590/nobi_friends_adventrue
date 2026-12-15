extends Control
const Trim = preload("res://old_boat/story_trim.gd")
const UI = Trim.UI
const Atlas = preload("res://mill_town/atlas.gd")
const Bearing = preload("res://old_boat/bearing.gd")
const Art = preload("res://mill_town/inlay.gd")
const INK := Color("173d48")
const PAPER := Color("fff6de")
const GOLD := Color("ffda8d")
signal command(id: String)
signal chosen(index: int)
signal marked(id: String)
var field := Control.new()
var panel:=Control.new()
var speech:=preload("res://mill_town/speech.gd").new()
var words:=""
var action: Button
var talk: Button
var chart := Atlas.new()
var mini := Atlas.new()
var arrow := Bearing.new()
var _place: Label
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
var _options: Array[Button] = []
var _map: Button
var _tip: Label
var _intro := 0.0
var _has_hint := false


func _button(parent: Control,r: Rect2,caption: String,callback: Callable,gold := false) -> Button:
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",20)
	for state in ["normal","hover","pressed"]:
		var fill := GOLD if gold else INK
		if state=="hover": fill = fill.lightened(0.14)
		if state=="pressed": fill = fill.darkened(0.1)
		var trim:=UI.style(fill,14,Color("aa743e") if gold else Color("5f8d83"))
		trim.shadow_color=Color("2c1e2240")
		trim.shadow_offset=Vector2(0,2)
		trim.shadow_size=3
		b.add_theme_stylebox_override(state,trim)
		b.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",INK if gold else PAPER)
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
	theme.set_font("bold","Label",font)
	_flags=flags
	add_child(field)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.size=size
	_map=_blank(field,Rect2(23,20,344,84),"磨坊镇全图 · Tab","map")
	_map.add_child(_dial)
	UI.label(_map,"磨坊镇",Rect2(99,12,108,30),20,GOLD,true,HORIZONTAL_ALIGNMENT_CENTER)
	_place=UI.label(_map,"",Rect2(90,40,116,31),17,PAPER,false,HORIZONTAL_ALIGNMENT_CENTER)
	_day=UI.label(_map,"",Rect2(211,13,118,25),16,GOLD,false,HORIZONTAL_ALIGNMENT_CENTER)
	_time=UI.label(_map,"",Rect2(211,35,118,37),25,PAPER,true,HORIZONTAL_ALIGNMENT_CENTER)
	field.add_child(arrow)
	arrow.unit="米"
	arrow.reserved=Rect2(988,12,292,253)
	_rim=Control.new()
	_rim.size=Vector2(238,226)
	_rim.position=Vector2(1019,20)
	_rim.mouse_filter=Control.MOUSE_FILTER_IGNORE
	field.add_child(_rim)
	_rim.add_child(Art.new("rim"))
	_blank(_rim,Rect2(13,177,143,40),"打开镇图 · Tab","map")
	UI.label(_rim,"镇图    Tab",Rect2(23,176,142,39),18,GOLD,true)
	_fold=_blank(_rim,Rect2(158,175,67,42),"收起或展开小地图","fold")
	_fold.text="收起"
	_fold.add_theme_font_size_override("font_size",16)
	_fold.add_theme_color_override("font_color",PAPER)
	var tools:=Control.new()
	field.add_child(tools)
	tools.position=Vector2(383,40)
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
	_tip=UI.label(field,"",Rect2(26,726,545,49),17,PAPER,false,HORIZONTAL_ALIGNMENT_CENTER)
	_tip.add_theme_stylebox_override("normal",UI.style(Color("13353ee4"),14,Color("fbd5917f")))
	action=_button(field,Rect2(948,718,307,55),"",chosen.emit.bind(0),true)
	talk=_button(field,Rect2(636,720,294,51),"",command.emit.bind("talk"))
	# 操作按钮独立于角色台词。其余区域透明，角色和地表能延伸到屏幕下沿。
	add_child(panel)
	panel.size=size
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.z_index=2900
	_headline=UI.label(panel,"",Rect2(32,9,724,46),21,PAPER,true)
	_hours=UI.label(panel,"",Rect2(806,9,257,46),18,GOLD,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_back=_blank(panel,Rect2(1093,10,158,44),"返回 · Esc","cancel")
	_back.text="返回   Esc"
	_back.add_theme_color_override("font_color",PAPER)
	_back.add_theme_color_override("font_hover_color",GOLD)
	_back.add_theme_font_size_override("font_size",18)
	for i in 4:
		_options.append(_button(panel,Rect2(0,723,150,46),"",chosen.emit.bind(i),i==0))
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
	_fold.text="收起" if mini.visible else "展开"
	_rim.position.y=20 if mini.visible else -151
	arrow.reserved=Rect2(988,12,292,253 if mini.visible else 64)


func clear_sight(feet: Array,dt: float) -> void:
	var gap:=120.0
	if mini.visible:
		for friend in feet:
			var p: Vector2=friend.global_position
			gap=minf(gap,maxf(985-p.x,p.y-330))
	var opacity:=.14+.86*smoothstep(0,100,gap)
	_rim.modulate.a=lerpf(_rim.modulate.a,opacity,1.-exp(-dt*16)) if dt>0 else opacity


func _process(delta: float) -> void:
	if not field.visible: return
	_intro+=delta
	_tip.modulate.a=1.0 if _has_hint else 1.0-smoothstep(10,12,_intro)


func refresh(minute: int,place: String,prompt: String,speaker: String,tip: String) -> void:
	_time.text="%02d:%02d"%[minute/60,minute%60]
	_day.text="第 %d 天"%int(_flags.get("day",1))
	if _dial.minute!=minute:
		_dial.minute=minute
		_dial.queue_redraw()
	_place.text=place
	_tip.text=tip
	_has_hint=not tip.contains("WASD")
	action.visible=not prompt.is_empty()
	action.text="E    "+prompt
	talk.visible=not speaker.is_empty()
	talk.position.x=636 if action.visible else 961
	talk.text="F    和"+speaker+"说话"


func audio(on: bool) -> void:
	_tools.music=on
	_tools.queue_redraw()


func room_time(day: int,minute: int) -> void:
	_hours.text="第 %d 天    %02d:%02d"%[day,minute/60,minute%60] if day>0 else ""
	_headline.visible=day>0
	_back.visible=day>0


func say(caption: String,line: String,choices: Array) -> void:
	words=line
	panel.show()
	_headline.text=caption
	field.hide()
	var x:=0.
	for i in _options.size():
		var b:=_options[i]
		b.visible=i<choices.size()
		if not b.visible: continue
		var key:="E" if i==0 else str(i+1)
		b.text=key+"   "+str(choices[i])
		b.accessibility_name=caption+"  "+line+"  "+str(choices[i])
		b.add_theme_font_size_override("font_size",19)
		var width:=theme.default_font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x
		b.size.x=clampf(ceilf(width)+50,123,298)
		b.position.x=x
		x+=b.size.x+13
	for b in _options:
		if b.visible: b.position.x+=roundf((1280.-x+13.)*.5)
