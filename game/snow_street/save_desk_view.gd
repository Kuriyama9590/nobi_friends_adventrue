extends RefCounted
## 「存档与设置」里的两张进度卡。所有按钮只发出明确的玩家选择。
const Fonts=preload("res://snow_street/winter_fonts.gd")
const PINE:="245c4f"
const INK:="3e3933"
const RUST:="a34435"
const MUTED:="5b685f"
const PAPER:="fffaf0"
const HONEY:="f4e6c8"
var regular:Font=Fonts.face()
var bold:Font=Fonts.face(true)
var card:Control
var body:Control
var heading:Label
var foot:Label
var close_button:Button
var code:LineEdit
var _shade:ColorRect
var caution:=""

func _box(color:String,radius:=16)->StyleBoxFlat:
	var skin:=StyleBoxFlat.new()
	skin.bg_color=Color(color)
	skin.set_corner_radius_all(radius)
	skin.set_content_margin_all(0.)
	return skin

func _panel(parent:Node,x:int,y:int,w:int,h:int,color:String)->Panel:
	var panel:=Panel.new()
	parent.add_child(panel)
	panel.position=Vector2(x,y)
	panel.size=Vector2(w,h)
	panel.add_theme_stylebox_override("panel",_box(color,22))
	return panel

func label(parent:Node,text:String,x:int,y:int,w:int,h:int,points:=21,color:=INK,strong:=false)->Label:
	var line:=Label.new()
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	line.add_theme_font_override("font",bold if strong else regular)
	line.add_theme_font_size_override("font_size",points)
	line.add_theme_color_override("font_color",Color(color))
	line.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	line.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	line.clip_text=true
	line.position=Vector2(x,y)
	line.size=Vector2(w,h)
	line.text=text
	return line

func button(parent:Node,title:String,at:Vector2,width:int,action:Callable,main:=false)->Button:
	var b:=Button.new()
	b.text=title
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.focus_mode=Control.FOCUS_CLICK
	b.add_theme_font_override("font",bold)
	b.add_theme_font_size_override("font_size",22)
	b.add_theme_stylebox_override("normal",_box(PINE if main else HONEY))
	b.add_theme_stylebox_override("hover",_box("367061" if main else "edd7af"))
	b.add_theme_stylebox_override("pressed",_box("193f36"))
	b.add_theme_stylebox_override("disabled",_box("e5e1d7"))
	for key in ["font_color","font_hover_color"]:
		b.add_theme_color_override(key,Color(PAPER if main else INK))
	b.add_theme_color_override("font_pressed_color",Color(PAPER))
	b.add_theme_color_override("font_disabled_color",Color("8a8983"))
	parent.add_child(b)
	b.position=at
	b.size=Vector2(width,64)
	b.pressed.connect(action)
	return b

func build(host,close_action:Callable)->void:
	_shade=ColorRect.new()
	_shade.color=Color("122f34a1")
	_shade.mouse_filter=Control.MOUSE_FILTER_STOP
	host.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card=_panel(_shade,0,0,1040,624,PAPER)
	card.name="SaveDeskCard"
	card.pivot_offset=card.size*.5
	heading=label(card,"备份与同步",40,18,785,80,32,PINE,true)
	close_button=button(card,"返回",Vector2(847,26),152,close_action)
	body=Control.new()
	card.add_child(body)
	body.position=Vector2(37,109)
	body.size=Vector2(966,410)
	foot=label(card,"",40,526,960,78,20,MUTED)
	_shade.resized.connect(layout)
	layout()

func layout()->void:
	var space:=_shade.size
	var ratio:=clampf(minf((space.x-64.)/card.size.x,(space.y-46.)/card.size.y),.2,1.1)
	card.scale=Vector2.ONE*ratio
	card.position=((space-card.size)*.5).round()

func reset(title:String,info:String="",warning:=false)->void:
	code=null
	for item in body.get_children():
		body.remove_child(item)
		item.queue_free()
	heading.text=title
	close_button.disabled=false
	close_button.text="返回"
	note(info,warning)

func note(info:String,warning:=false)->void:
	foot.add_theme_color_override("font_color",Color(RUST if warning or not caution.is_empty() else MUTED))
	foot.text=info if caution.is_empty() else caution+"\n"+info

func confirm(parent:Node,title:String,at:Vector2,width:int,action:Callable)->Button:
	# 新页的确认键与上一步错位，短时间的连点也不能跳过核对。
	var b:=button(parent,title,at,width,action,true)
	b.disabled=true
	b.get_tree().create_timer(.45).timeout.connect(b.set_disabled.bind(false),CONNECT_ONE_SHOT)
	return b

func pair(left:String,right:String)->Array:
	var panes:=[]
	for side in 2:
		var pane:=_panel(body,side*494,0,472,410,"edf3ea" if side==0 else "f8efd9")
		label(pane,left if side==0 else right,28,13,418,60,26,PINE if side==0 else RUST,true)
		panes.append(pane)
	return panes

func input(parent:Node)->LineEdit:
	code=LineEdit.new()
	code.name="SyncCode"
	code.secret=true
	code.max_length=128
	code.placeholder_text="输入个人同步码"
	code.clear_button_enabled=true
	code.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_PASSWORD
	code.add_theme_font_override("font",regular)
	code.add_theme_font_size_override("font_size",22)
	code.add_theme_color_override("font_color",Color(INK))
	code.add_theme_color_override("font_placeholder_color",Color(MUTED))
	code.add_theme_color_override("caret_color",Color(INK))
	var box:=_box(PAPER)
	box.content_margin_left=16
	box.content_margin_right=16
	code.add_theme_stylebox_override("normal",box)
	parent.add_child(code)
	code.position=Vector2(26,211)
	code.size=Vector2(420,68)
	return code

func page_buttons(offset:int,total:int,select:Callable)->void:
	button(body,"上一页",Vector2(0,344),180,select.bind(offset-4)).disabled=offset<=0
	var line:=label(body,"%d  /  %d"%[1+floori(offset/4.),maxi(1,ceili(total/4.))],370,344,226,64,22,PINE,true)
	line.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	button(body,"下一页",Vector2(786,344),180,select.bind(offset+4)).disabled=offset+4>=total
