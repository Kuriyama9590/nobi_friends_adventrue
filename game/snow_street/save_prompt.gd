extends CanvasLayer

signal confirmed
signal cancelled

const Paper=preload("res://snow_street/winter_paper.gd")

var root_box:Control
var _phone:=false
var _font:Font
var _bold:Font
var _card:PanelContainer
var _title:Label
var _body:Label
var _row:HBoxContainer

func _init()->void:
	layer=20;visible=false

func _ready()->void:
	if root_box==null:_build()

func _exit_tree()->void:
	visible=false

func show_prompt(ui)->void:
	var want_phone:bool=is_instance_valid(ui) and bool(ui.get("phone"))
	if root_box==null:
		_phone=want_phone
		_build()
	elif _phone!=want_phone:
		_phone=want_phone
		_metrics()
	visible=true

func dismiss()->void:
	visible=false

func _cancel()->void:
	if not visible:return
	dismiss();cancelled.emit()

func _confirm()->void:
	if not visible:return
	dismiss();confirmed.emit()

func _input(event:InputEvent)->void:
	if not visible or not (event is InputEventKey):return
	get_viewport().set_input_as_handled()
	if event.pressed and not event.echo and (event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_ESCAPE or event.keycode==KEY_BACK):
		_cancel()

func _style(bg:String,border:String)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(bg);s.border_color=Color(border)
	s.set_border_width_all(1);s.set_corner_radius_all(4)
	s.content_margin_left=16;s.content_margin_right=16;s.content_margin_top=8;s.content_margin_bottom=8
	return s

func _btn_style(bg:String,border:String)->StyleBoxFlat:
	var s:=_style(bg,border)
	s.content_margin_left=18;s.content_margin_right=18
	s.content_margin_top=12;s.content_margin_bottom=12
	return s

func _label(parent:Node,text:String,strong:bool)->Label:
	var l:=Label.new()
	l.text=text;l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font",_bold if strong else _font)
	l.add_theme_color_override("font_color",Color(Paper.INK));l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _button(parent:Node,text:String,fn:Callable,bg:String,fg:String,hbg:String,hfg:String)->Button:
	var b:=Button.new()
	b.text=text;b.focus_mode=Control.FOCUS_NONE
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font",_bold)
	b.add_theme_color_override("font_color",Color(fg));b.add_theme_color_override("font_hover_color",Color(hfg))
	b.add_theme_color_override("font_pressed_color",Color(Paper.PAPER))
	b.add_theme_stylebox_override("normal",_btn_style(bg,"946d4966"))
	b.add_theme_stylebox_override("hover",_btn_style(hbg,Paper.HONEY))
	b.add_theme_stylebox_override("pressed",_btn_style(Paper.PLUM,Paper.PLUM))
	b.pressed.connect(fn);parent.add_child(b)
	return b

func _metrics()->void:
	var w:=700.0 if _phone else 460.0
	_card.custom_minimum_size=Vector2(w,0)
	_title.add_theme_font_size_override("font_size",36 if _phone else 24)
	_body.add_theme_font_size_override("font_size",28 if _phone else 19)
	_body.custom_minimum_size.x=w-64.0
	for b in _row.get_children():
		if b is Button:
			b.custom_minimum_size=Vector2(160 if _phone else 120,106 if _phone else 48)
			b.add_theme_font_size_override("font_size",30 if _phone else 20)

func _build()->void:
	_font=SystemFont.new();_font.font_names=PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"])
	_font.fallbacks=[preload("res://snow_street/diary/ChillRoundF.res"),preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")]
	var fb:=SystemFont.new();fb.font_names=_font.font_names;fb.fallbacks=_font.fallbacks.duplicate();fb.font_weight=700;_bold=fb
	root_box=Control.new();root_box.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(root_box);root_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim:=ColorRect.new();dim.color=Color("172522b0");dim.mouse_filter=Control.MOUSE_FILTER_STOP
	root_box.add_child(dim);dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new();center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	root_box.add_child(center);center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card=PanelContainer.new();_card.mouse_filter=Control.MOUSE_FILTER_STOP
	var box_style:=_style(Paper.PAPER,"946d49")
	box_style.set_border_width_all(2);box_style.set_corner_radius_all(8)
	box_style.content_margin_left=32;box_style.content_margin_right=32
	box_style.content_margin_top=22;box_style.content_margin_bottom=22
	box_style.shadow_size=14;box_style.shadow_color=Color("20110d44")
	_card.add_theme_stylebox_override("panel",box_style);center.add_child(_card)
	var col:=VBoxContainer.new();col.add_theme_constant_override("separation",18);_card.add_child(col)
	_title=_label(col,"要覆盖上次的进度吗？",true)
	_body=_label(col,"保存后，上次的进度会被替换。\n想接着玩，请先取消，再选「继续上次」。",false)
	_body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_row=HBoxContainer.new();_row.add_theme_constant_override("separation",24);col.add_child(_row)
	_button(_row,"取消",_cancel,"efe3ca",Paper.INK,Paper.HONEY,Paper.INK)
	_button(_row,"覆盖保存",_confirm,Paper.PINE,Paper.PAPER,"1b4a40",Paper.PAPER)
	_metrics()
