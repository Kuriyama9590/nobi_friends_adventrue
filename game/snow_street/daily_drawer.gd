extends RefCounted
## 桌面和触屏共用一张入口页。左边选主角和眼下的活动，右边按用途翻页。
const Paper=preload("res://snow_street/winter_paper.gd")
const Icon=preload("res://snow_street/daily_icons.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const Warm=preload("res://snow_street/ui/warm_ui.gd")
const PINE:="28594c"
const Focus=preload("res://snow_street/daily_focus.gd")
const INK:="443b34"
const ACCENT:="a44b3b"
const LIGHT:="fffaf0"
var drawer:=PanelContainer.new()
var shade:=ColorRect.new()
var main:=Control.new()
var options:=Control.new()
var change:Button
var status:Label
var person:Label
var heading:Label
var life_card:Button
var choose_title:Label
var graphics:VBoxContainer
var today_line:Label
var _stamp:Array=[]
var _clock_text:=""
var active:StyleBoxFlat
var resting:StyleBoxFlat
var selected:=-1
var shop_button:Button
var photo_button:Button
var unit:=1.
var menu
const TouchGuard=preload("res://snow_street/menu_touch_guard.gd")
var guard:TouchGuard

func _at(host:Control,x:float,y:float,w:float,h:float)->void:
	host.position=Vector2(x,y)*unit
	host.size=Vector2(w,h)*unit

func _style(color:String,r:int,pad:=0)->StyleBoxFlat:
	var panel:=StyleBoxFlat.new()
	panel.bg_color=Color(color)
	panel.set_corner_radius_all(r)
	panel.set_content_margin_all(pad)
	panel.corner_detail=14
	panel.anti_aliasing=true
	return panel

func _label(parent:Control,text:String,x:float,y:float,w:float,h:float,points:int,color:String,em:=false)->Label:
	var field:Label=menu.label(parent,text,points,color)
	field.mouse_filter=Control.MOUSE_FILTER_IGNORE
	field.add_theme_font_size_override("font_size",roundi(points*unit))
	if em:field.add_theme_font_override("font",Folio.Marker)
	field.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	field.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	_at(field,x,y,w,h)
	return field

func _link(parent:Control,text:String,x:float,y:float,w:float,h:float,fn:Callable,first:=false,points:=21)->Button:
	var b:Button=menu.button(parent,text,fn,false,points)
	b.custom_minimum_size=Vector2.ZERO
	b.add_theme_font_size_override("font_size",roundi(points*unit))
	b.add_theme_font_override("font",Folio.Marker if first else menu.bold)
	b.add_theme_color_override("font_color",Color(LIGHT if first else INK))
	b.add_theme_color_override("font_hover_color",Color(LIGHT if first else PINE))
	b.add_theme_color_override("font_pressed_color",Color(LIGHT))
	b.add_theme_stylebox_override("normal",_style(PINE,13,5) if first else resting)
	b.add_theme_stylebox_override("hover",_style("F39B57" if first else "FFF2DF",20,5))
	b.add_theme_stylebox_override("pressed",_style("D57633" if first else "F1DFC5",20,5))
	b.add_theme_stylebox_override("focus",Warm.button_style("primary" if first else "secondary","focus",20))
	b.add_theme_color_override("font_focus_color",Color("3A2415") if first else INK)
	b.add_theme_constant_override("h_separation",roundi(14.*unit))
	_at(b,x,y,w,h)
	return b

func _icon(b:Button,word:String,width:float)->void:
	Icon.new().attach(b,word,width*unit,9.*unit)
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal","hover","pressed","disabled"]:
		var card:=_style({"normal":"00000000","hover":"f7edda","pressed":PINE,"disabled":"eee6d7"}[state],12,4)
		card.content_margin_left=(width+26.)*unit
		b.add_theme_stylebox_override(state,card)

func _rule(parent:Control,y:float,x:=0.,w:=472.)->void:
	var stroke:=ColorRect.new()
	stroke.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stroke.color=Color("dfd3bd")
	parent.add_child(stroke)
	_at(stroke,x,y,w,1.)

func _select(i:int)->void:
	menu.game.set_hero(i)
	if menu.phone:menu.toggle_menu()
	else:refresh()

func _settings()->void:
	_show_settings(not options.visible)

func _show_settings(enabled:bool)->void:
	options.visible=enabled
	main.visible=not enabled
	change.text="返回菜单" if enabled else "存档与设置"
	if graphics:
		for item in [life_card,choose_title,person]+menu.roster:item.visible=not enabled
		graphics.visible=enabled

func open()->void:
	_stamp=[]
	_show_settings(false)
	refresh()

func _hide_ui()->void:
	menu.toggle_menu()
	menu.hide()

func _photo()->void:
	if not menu.expanded or menu.page!="" or menu.game.snapping:return
	menu.toggle_menu()
	menu.render()
	menu.game.take_photo()

func _outside(event:InputEvent)->void:
	guard.track(event,shade)
	var tap:bool=event is InputEventScreenTouch and not event.pressed and not event.canceled
	var click:bool=event is InputEventMouseButton and event.device!=InputEvent.DEVICE_ID_EMULATION and event.pressed and event.button_index==MOUSE_BUTTON_LEFT
	if (tap or click) and menu.expanded and not guard.closing:
		shade.accept_event()
		menu.toggle_menu()

func install(ui)->void:
	menu=ui
	unit=1.155 if ui.phone else 1.
	active=_style("e7d5ad",32)
	resting=_style("F3E7D4",20,6)
	resting.border_color=Color("E5D2B8")
	resting.border_width_bottom=2
	shade.color=Color("18272391")
	shade.gui_input.connect(_outside)
	ui.tray.add_child(shade)
	ui.tray.add_child(drawer)
	drawer.name="EverydayMenu"
	var frame:=_style(LIGHT,22)
	frame.bg_color=Color("FFF8EEF5")
	frame.set_corner_radius_all(28)
	frame.border_color=Color("E2CEB2")
	frame.set_border_width_all(2)
	frame.shadow_color=Color("3A241A40")
	frame.shadow_size=22
	frame.shadow_offset=Vector2(0,9)
	drawer.add_theme_stylebox_override("panel",frame)
	_at(drawer,0,0,984,588)
	drawer.position=(Vector2(1280,800)-drawer.size)*.5
	var body:=Control.new()
	body.mouse_filter=Control.MOUSE_FILTER_IGNORE
	drawer.add_child(body)
	heading=_label(body,"雪灯街坊",36,16,168,65,32,PINE,true)
	ui.clock_label=_label(body,"",212,19,322,62,19,INK)
	photo_button=_link(body,"拍照",542,16,102,59,_photo,false,21)
	photo_button.name="MenuPhoto"
	photo_button.add_theme_stylebox_override("normal",_style("f3e4c8",13,5))
	photo_button.tooltip_text="收起菜单，拍下眼前的画面" if ui.phone else "收起菜单并拍照    ·    P"
	change=_link(body,"存档与设置",654,12,160,70,_settings,false,19)
	_link(body,"收起",839,16,110,59,ui.toggle_menu,true)
	_rule(body,90,36,912)
	var card:=_link(body,"生活",36,117,367,301,ui.show_page.bind("生活"),true,34)
	life_card=card
	for state in ["normal","hover","pressed"]:
		var tile:=_style({"normal":"E88846","hover":"F39B57","pressed":"D57633"}[state],26,5)
		tile.content_margin_top=193.*unit
		tile.content_margin_bottom=22.*unit
		tile.border_color=Color("C96F2E")
		tile.border_width_bottom=5
		card.add_theme_stylebox_override(state,tile)
	card.add_theme_color_override("font_color",Color("3A2415"))
	card.add_theme_color_override("font_hover_color",Color("3A2415"))
	Icon.new().attach(card,"生活",165.*unit,101.*unit,.368,true)
	today_line=_label(card,"",10,240,347,44,18,"5A2E12")
	today_line.name="TodayHint"
	today_line.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	today_line.visible=false
	choose_title=_label(body,"今天想跟谁玩？",38,431,362,39,18,ACCENT,true)
	choose_title.name="ChooseSomeone"
	for i in 5:
		var face:=AtlasTexture.new()
		face.atlas=Paper.FACE
		face.region=Rect2(192*i,0,192,192)
		var b:=_link(body,"",35+75*i,478,67,67,_select.bind(i))
		b.icon=face
		b.expand_icon=true
		b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width",roundi(63.*unit))
		ui.roster.append(b)
	person=_label(body,"",37,546,366,32,15,PINE)
	person.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for pane in [main,options]:
		body.add_child(pane)
		_at(pane,448,117,501,442)
	_label(main,"去哪里",0,0,219,41,21,ACCENT,true)
	_label(main,"和谁一起",254,0,213,41,21,ACCENT,true)
	var anchors:=[Vector2(0,53),Vector2(254,53),Vector2(254,142),Vector2(254,231),Vector2(0,231),Vector2(0,142),Vector2.ZERO,Vector2(0,320)]
	for i in ui.PAGES.size():
		if ui.PAGES[i]=="生活":
			ui.tools.append(card)
			continue
		var entry:=_link(main,ui.PAGES[i],anchors[i].x,anchors[i].y,233,77,ui.show_page.bind(ui.PAGES[i]),false,22)
		_icon(entry,ui.PAGES[i],43)
		ui.tools.append(entry)
		if ui.PAGES[i]=="采买":shop_button=entry
	for y in [136.,225.,314.]:_rule(main,y,0.,475.)
	ui.post=_link(main,"冬日手帐",254,320,238,77,ui.open_mail.bind("心愿"),false,21)
	_icon(ui.post,"冬日手帐",43)
	status=_label(main,"",0,402,480,44,16,PINE)
	_settings_page(ui)
	if graphics_enabled():
		graphics=add_graphics(body,true)
		_at(graphics,36,117,367,442)
	open()

func graphics_enabled()->bool:
	return menu.game.mobile_budget.active and not OS.has_feature("web")

# 两处共用同一组控件。内存警报可能在页面打开时降档，只同步可见行，不重建菜单。
class GraphicsRow extends VBoxContainer:
	var budget
	var field:StringName
	var buttons:Dictionary[int,Button]={}
	var current:Label
	var shown:=-1

	func _visibility()->void:
		set_process(is_visible_in_tree())
		if is_visible_in_tree():sync()

	func _process(_delta:float)->void:
		if shown!=budget.get(field):sync()

	func sync()->void:
		shown=budget.get(field)
		for value in buttons:
			buttons[value].set_pressed_no_signal(value==shown)
		current.text="当前  "+buttons[shown].text

func add_graphics(parent:Control,in_drawer:=false)->VBoxContainer:
	var box:=VBoxContainer.new()
	box.name="MobileGraphics"
	box.add_theme_constant_override("separation",roundi(32*unit) if in_drawer else 14)
	parent.add_child(box)
	var game=menu.game
	_graphics_row(box,"帧率上限",&"fps_limit",{30:"30 帧",45:"45 帧",60:"60 帧"},
			game.mobile_budget.set_fps,"想省电，可以选 30 帧。" if in_drawer else "")
	_graphics_row(box,"画面质量",&"quality",{0:"轻量",1:"标准",2:"高清"},
			game.mobile_budget.set_quality,"画面卡顿时，试试轻量档。" if in_drawer else "")
	return box

func _graphics_row(box:VBoxContainer,title:String,field:StringName,choices:Dictionary,apply:Callable,hint:String)->void:
	var row:=GraphicsRow.new()
	row.budget=menu.game.mobile_budget
	row.field=field
	row.add_theme_constant_override("separation",roundi(12*unit))
	box.add_child(row)
	var head:HBoxContainer=menu.bar(row)
	head.custom_minimum_size.y=44*unit
	var caption:Label=menu.label(head,title,roundi(22*unit),ACCENT)
	caption.add_theme_font_override("font",Folio.Marker)
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.current=menu.label(head,"",roundi(18*unit),PINE)
	row.current.add_theme_font_override("font",menu.bold)
	var bar:HBoxContainer=menu.bar(row)
	bar.add_theme_constant_override("separation",roundi(9*unit))
	var group:=ButtonGroup.new()
	for value in choices:
		var b:Button=menu.button(bar,choices[value],apply.bind(menu.game,value),false,roundi(21*unit))
		b.pressed.connect(row.sync)
		b.custom_minimum_size.y=72*unit
		b.toggle_mode=true
		b.button_group=group
		b.add_theme_font_override("font",menu.bold)
		b.add_theme_color_override("font_color",Color(INK))
		b.add_theme_color_override("font_hover_color",Color(PINE))
		b.add_theme_color_override("font_pressed_color",Color(LIGHT))
		b.add_theme_color_override("font_hover_pressed_color",Color(LIGHT))
		b.add_theme_stylebox_override("normal",_style("f3e4c8",13,5))
		b.add_theme_stylebox_override("hover",_style("ead6ae",13,5))
		b.add_theme_stylebox_override("pressed",_style(PINE,13,5))
		b.add_theme_stylebox_override("hover_pressed",_style(PINE,13,5))
		row.buttons[value]=b
	if hint!="":menu.label(row,hint,roundi(17*unit),INK)
	row.visibility_changed.connect(row._visibility)
	row._visibility()

func _settings_page(ui)->void:
	var game=ui.game
	_label(options,"我的进度",0,0,199,44,22,ACCENT,true)
	_link(options,"备份与同步",255,-7,224,54,game.open_save_desk,false,19)
	_link(options,"保存",0,57,148,66,game.save_game,true,20)
	_link(options,"继续上次",161,57,168,66,game.load_game,false,19)
	ui.pause_button=_link(options,"暂停",340,57,139,66,game.pause_game,false,20)
	_rule(options,145)
	_label(options,"镜头",0,158,129,54,22,ACCENT,true)
	ui.height=_label(options,"",174,159,201,52,20,INK)
	_link(options,"复位",356,152,120,68,game.reset_camera,false,19)
	var slider:HSlider=ui.slider
	slider.min_value=.48
	slider.max_value=10.
	slider.step=.01
	slider.focus_mode=Control.FOCUS_NONE
	slider.scrollable=false
	slider.add_theme_stylebox_override("slider",_style("e6d9c3",5,5))
	slider.add_theme_stylebox_override("grabber_area",_style(PINE,5,5))
	slider.add_theme_stylebox_override("grabber_area_highlight",_style("cc8555",5,5))
	slider.value_changed.connect(game.slide_height)
	options.add_child(slider)
	_at(slider,70,235,330,56)
	_link(options,"－",0,227,60,67,game.lift.bind(-.25))
	_link(options,"＋",415,227,60,67,game.lift.bind(.25))
	_link(options,"切换俯视",0,301,211,66,func():game.bird=not game.bird)
	_link(options,"隐藏界面",235,301,216,66,_hide_ui)
	_rule(options,371)
	_link(options,"全员集合",0,380,213,64,func():ui.sim.gather();ui.rebuild())
	_link(options,"停止本队",233,380,219,64,func():ui.sim.cancel();ui.rebuild())

func _refresh_invitation()->void:
	if life_card.is_pressed():return
	var now:=Focus.stamp(menu)
	if _stamp==now:return
	# 分档按钮的选中态会一直保留，不应挡住生活卡更新。
	for button:Button in drawer.find_children("*","Button",true,false):
		if not button.toggle_mode and button.is_pressed():return
	for button:Button in menu.content.find_children("*","Button",true,false):
		if not button.toggle_mode and button.is_pressed():return
	_stamp=now
	var words:String=Focus.read(menu).focus.line
	if today_line.text==words:return
	today_line.text=words
	today_line.visible=words!=""
	life_card.accessibility_description=words
	var mark:=life_card.get_node("DailyIcon") as Control
	var middle:=.34 if words!="" else .368
	mark.anchor_top=middle
	mark.anchor_bottom=middle
	mark.position.y=life_card.size.y*middle-mark.size.y*.5
	for key in ["normal","hover","pressed"]:
		var tile:=life_card.get_theme_stylebox(key)
		tile.content_margin_top=(178. if words!="" else 193.)*unit
		tile.content_margin_bottom=(52. if words!="" else 22.)*unit

func show_clock(time_text:String)->void:
	var label:Label=menu.clock_label
	var balance:="萝卜币 %d"%menu.sim.bag.money
	var single:=time_text+"   ·   "+balance
	if single==_clock_text:return
	_clock_text=single
	var font:=label.get_theme_font("font")
	var points:=roundi(19.*unit)
	var wide:=font.get_string_size(single,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x>label.size.x
	if wide:
		while points>12 and font.get_string_size(balance,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x>label.size.x:
			points-=1
	if label.get_theme_font_size("font_size")!=points:label.add_theme_font_size_override("font_size",points)
	label.text=time_text+"\n"+balance if wide else single

func refresh()->void:
	_refresh_invitation()
	var ui=menu
	var sim=ui.sim
	shade.position=-ui.offset
	shade.size=ui.get_viewport().get_visible_rect().size
	var season:bool=not sim.days.daily_home() and sim.month==12 and sim.date in [24,25]
	heading.text=("平安夜" if sim.date==24 else "圣诞节") if season else "雪灯街坊"
	show_clock("%d月%d日   %s"%[sim.month,sim.date,ui.scene_clock() if sim.pace>0. else "暂停中"])
	var i:int=sim.selected
	if selected!=i:
		selected=i
		for j in ui.roster.size():
			ui.roster[j].add_theme_stylebox_override("normal",active if j==i else resting)
			ui.roster[j].add_theme_stylebox_override("hover",active if j==i else _style("efe5cc",32))
		for j in ui.roster.size():ui.roster[j].tooltip_text=ui.Sim.HEROES[j]
	person.text=sim.HEROES[i]+"     ·     "+ui.Sim.area_name(sim.actor().zone)+"     ·     "+sim.current(i)
	shop_button.text="去店铺" if ui.local_counter()=="" else "采买"
	if sim.days.purse.unlocked:
		var n:int=sim.days.mail.unread(sim)
		status.text="玄关有 %d 件新信和包裹"%n if n>0 else ("有新邀请，去手帐看看吧" if not sim.days.habits.invite.is_empty() else "去手帐看看约定吧")
	else:status.text=sim.days.promise(sim,ui.phone) if sim.days.wishes else "接着过圣诞"
	ui.pause_button.text="继续" if sim.pace==0 else "暂停"
	ui.height.text="鸟瞰" if ui.game.bird else "俯角 %.0f°"%rad_to_deg(ui.game.map_pitch) if ui.game.oblique else "%.2f 米"%ui.game.height_m
	ui.slider.set_value_no_signal(remap(ui.game.map_pitch,.36,1.33,.48,10.) if ui.game.oblique else ui.game.height_m)
