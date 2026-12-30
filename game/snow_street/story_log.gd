extends CanvasLayer
## 主剧情、近景、前院和出游共用一页回顾。只从当前生活档读取，打开时停在最后一句。
const IDLE:=-2
const MOUSE:=-1
var game
var entry:Button
var close_button:Button
var shade:=ColorRect.new()
var card:=PanelContainer.new()
var words:=RichTextLabel.new()
var opened:=false
var pointer:=IDLE
var origin:=Vector2.ZERO
var scrolling:=false
var scroll_start:=0.
var guard_until:=0

func _ready()->void:
	game=get_parent()
	name="StoryLog"
	layer=21
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_process_input(false)
	var ui=game.ui
	entry=ui.button(self,"演出总览",open,true,24 if ui.phone else 18)
	entry.name="StoryLogButton"
	entry.custom_minimum_size=Vector2(148,64) if ui.phone else Vector2(116,46)
	entry.add_theme_color_override("font_color",Color("244941"))
	for mode in ["normal","hover","pressed"]:
		var paper_button:StyleBoxFlat=ui.style({"normal":"fff6e5f8","hover":"ffe8bc","pressed":"28534a"}[mode],15)
		paper_button.set_corner_radius_all(27 if ui.phone else 20)
		paper_button.set_border_width_all(2)
		paper_button.border_color=Color("dcb87d")
		paper_button.shadow_color=Color("4a262141")
		paper_button.shadow_size=4
		paper_button.shadow_offset=Vector2(0.,3.)
		entry.add_theme_stylebox_override(mode,paper_button)
	entry.hide()
	shade.color=Color("142522b8")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()
	shade.add_child(card)
	var paper:StyleBoxFlat=ui.style("fff6e6",32)
	paper.content_margin_top=20
	paper.content_margin_bottom=24
	paper.set_corner_radius_all(18)
	paper.set_border_width_all(3)
	paper.border_color=Color("dcb87d")
	card.add_theme_stylebox_override("panel",paper)
	var column:=VBoxContainer.new()
	card.add_child(column)
	column.add_theme_constant_override("separation",16)
	var header:=HBoxContainer.new()
	column.add_child(header)
	var title:Label=ui.label(header,"演出总览",32 if ui.phone else 26,"234d43")
	title.add_theme_font_override("font",ui.bold)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	close_button=ui.button(header,"关闭",close,true,24 if ui.phone else 18)
	close_button.custom_minimum_size=Vector2(124,68) if ui.phone else Vector2(92,46)
	close_button.size_flags_horizontal=Control.SIZE_SHRINK_END
	column.add_child(words)
	words.size_flags_vertical=Control.SIZE_EXPAND_FILL
	words.add_theme_font_override("normal_font",ui.regular)
	words.add_theme_font_override("bold_font",ui.bold)
	for key in ["normal_font_size","bold_font_size"]:
		words.add_theme_font_size_override(key,26 if ui.phone else 21)
	words.add_theme_color_override("default_color",Color("482e29"))
	words.add_theme_constant_override("line_separation",8)
	words.get_v_scroll_bar().add_theme_stylebox_override("grabber",ui.style("b1694c",6))
	words.get_v_scroll_bar().add_theme_stylebox_override("scroll",ui.style("efdfc6",6))
	get_viewport().size_changed.connect(layout)
	layout()

func layout()->void:
	if not is_inside_tree():return
	var viewport:=get_viewport()
	if not is_instance_valid(viewport):return
	var view:=viewport.get_visible_rect().size
	var pad:float=game.ui.touch.pad if game.ui.phone else 22.
	var top:float=maxf(40.,game.ui.touch.safe_top+12.) if game.ui.phone else 40.
	var bottom:float=maxf(40.,game.ui.touch.safe_bottom+12.) if game.ui.phone else 40.
	var room:=view-Vector2(2.*pad,top+bottom)
	card.size=room.min(Vector2(980,760))
	card.position=(Vector2(pad,top)+(room-card.size)*.5).round()

func available()->bool:
	if opened or game.closing or game.title.active or game.welcome.active or game.snapping or game.confirming_save():return false
	if game.eve.active:
		return not game.eve.capturing and not game.eve.hud_hidden and game.eve.hud.areas.has("return")
	if game.yard.active:
		return is_instance_valid(game.yard.paper) and game.yard.paper.is_visible_in_tree()
	if game.outing.active:
		return is_instance_valid(game.outing.words) and game.outing.words.is_visible_in_tree()
	# 保留前院、出游中的对白回顾。回到日常探索后，旧档有记录也不常驻。
	if game.sim.days.tale.key==game.sim.days.tale.DAILY:return false
	var ui=game.ui
	if not ui.visible or ui.page!="" or ui.expanded or game.album_viewing():return false
	if game.arcade.active or game.workshop.active or game.skiing.visible or game.tale.sleigh.active:return false
	if game.fitting.active or game.after.echo.active:return false
	return game.tale.st.active() or not game.sim.story_log.is_empty()

func _process(_dt:float)->void:
	refresh_entry()

func refresh_entry()->void:
	entry.visible=available()
	if not entry.visible:return
	var view:=get_viewport().get_visible_rect().size
	var right:float=view.x-(game.ui.touch.pad if game.ui.phone else 22.)
	var top:=maxf(16.,game.ui.touch.safe_top+8.) if game.ui.phone else 16.
	if game.eve.active:
		var exit_rect:Rect2=game.eve.hud.areas["return"]
		right=minf(right,exit_rect.position.x-14.)
		top=maxf(8.,exit_rect.get_center().y-entry.size.y*.5)
		if game.ui.phone:top=maxf(top,game.ui.touch.safe_top+4.)
	elif game.yard.active:
		var paper=game.yard.paper
		if paper.leave.visible:
			right=minf(right,paper.leave.get_global_transform_with_canvas().origin.x-14.)
		var wish:Rect2=paper.get_global_transform_with_canvas()*paper._wish_rect
		if wish.has_area() and wish.grow(10.).intersects(Rect2(Vector2(right-entry.size.x,top),entry.size)):
			top=wish.end.y+12.
	elif game.outing.active:
		var actions:Rect2=game.outing.actions.get_global_rect()
		var heading:Rect2=game.outing.heading.get_global_rect()
		if actions.position.x-heading.end.x>=entry.size.x+28.:
			right=minf(right,actions.position.x-14.)
		else:
			top=maxf(actions.end.y,heading.end.y)+12.
	elif game.ui.phone:
		var hours:Label=game.ui.touch.hours_label
		if is_instance_valid(hours) and hours.is_visible_in_tree():
			var box:Rect2=hours.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,hours.size)
			if box.grow(10.).intersects(Rect2(Vector2(right-entry.size.x,top),entry.size)):
				top=box.end.y+12.
	entry.position=Vector2(right-entry.size.x,top).round()

func _fill()->void:
	words.clear()
	var chapter:=""
	for row in game.sim.story_log:
		if chapter!=row[0]:
			if chapter!="":words.add_text("\n")
			chapter=row[0]
			words.push_color(Color("286454"))
			words.push_bold()
			words.add_text(chapter+"\n")
			words.pop()
			words.pop()
		words.push_bold()
		words.push_color(Color("963e40"))
		words.add_text(row[1]+"：")
		words.pop()
		words.pop()
		words.add_text(row[2]+"\n")
	if game.sim.story_log.is_empty():words.add_text("对白出现后，就能在这里回看了。")

func open()->void:
	if not available() or get_tree().paused or Time.get_ticks_msec()<guard_until:return
	layout()
	game.interrupt_moment()
	game.clear_gesture()
	game.held.clear()
	game.navigating=false
	game.tale.id=-10
	if game.eve.active:game.eve.controls.reset(game.eve)
	if game.yard.active:game.yard.cancel_input()
	if game.outing.active:game.outing.cancel_input()
	pointer=IDLE
	entry.hide()
	opened=true
	get_tree().paused=true
	set_process_input(true)
	shade.show()
	_fill()
	_latest.call_deferred()

func _latest()->void:
	if opened:words.scroll_to_line(maxi(0,words.get_line_count()-1))

func close()->void:
	if not opened:return
	opened=false
	pointer=IDLE
	guard_until=Time.get_ticks_msec()+220
	shade.hide()
	words.clear()
	set_process_input(false)
	get_tree().paused=false

func _exit_tree()->void:
	# 随后 touch_hud.restore 会恢复窗口比例，在节点释放前再触发一次 size_changed。
	var viewport:=get_viewport()
	if is_instance_valid(viewport) and viewport.size_changed.is_connected(layout):
		viewport.size_changed.disconnect(layout)
	if opened:get_tree().paused=false

func back()->bool:
	if not opened:return Time.get_ticks_msec()<guard_until
	close()
	return true

# 暂停后只有本层处理输入。关闭时先吃完本次释放及触屏合成的鼠标事件。
func _input(event:InputEvent)->void:
	if opened and intercept(event):get_viewport().set_input_as_handled()

func intercept(e:InputEvent)->bool:
	if not opened and Time.get_ticks_msec()<guard_until:return true
	if opened and e is InputEventKey:
		if e.pressed and not e.echo and e.keycode in [KEY_ESCAPE,KEY_BACK]:close()
		elif e.pressed:
			var bar:=words.get_v_scroll_bar()
			match e.keycode:
				KEY_UP:bar.value-=48.
				KEY_DOWN:bar.value+=48.
				KEY_PAGEUP:bar.value-=bar.page*.9
				KEY_PAGEDOWN:bar.value+=bar.page*.9
				KEY_HOME:bar.value=0.
				KEY_END:bar.value=bar.max_value
		return true
	var touch:=e is InputEventScreenTouch or e is InputEventScreenDrag
	if not touch and not e is InputEventMouse:return opened
	var id:int=e.index if touch else MOUSE
	var target:=close_button if opened else entry
	if not opened and pointer==IDLE:
		if not entry.visible or not e is InputEventScreenTouch and not e is InputEventMouseButton:return false
		if not e.pressed:return false
		# 刚切换到近景、出游或前院时，下一次绘制可能尚未来得及移动按钮。
		refresh_entry()
		if not entry.visible or not entry.get_global_rect().has_point(e.position):return false
	if not touch and e.device==InputEvent.DEVICE_ID_EMULATION:return true
	if e is InputEventScreenDrag or e is InputEventMouseMotion:
		if opened and id==pointer and scrolling:
			words.get_v_scroll_bar().value=scroll_start+origin.y-e.position.y
		return opened or id==pointer
	if not touch and e.button_index!=MOUSE_BUTTON_LEFT:
		if opened and e.pressed:
			if e.button_index==MOUSE_BUTTON_WHEEL_UP:words.get_v_scroll_bar().value-=96.
			if e.button_index==MOUSE_BUTTON_WHEEL_DOWN:words.get_v_scroll_bar().value+=96.
		return opened
	if e.pressed and pointer==IDLE:
		pointer=id
		origin=e.position
		scrolling=opened and words.get_global_rect().has_point(origin)
		scroll_start=words.get_v_scroll_bar().value
	elif not e.pressed and id==pointer:
		pointer=IDLE
		if not e.canceled and origin.distance_to(e.position)<18. and target.get_global_rect().has_point(origin) and target.get_global_rect().has_point(e.position):
			target.pressed.emit()
	return true
