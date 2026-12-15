extends ColorRect

## 两种模式共用目录。浏览期间不改变角色、动作或播放位置。
signal opened
signal chosen(entry: Dictionary)
const Catalog = preload("res://lab/action_catalog.gd")
const UI = preload("res://lab/ui.gd")
const ALL := "全部动作"
const FAVORITES := "我的收藏"
const RECENT := "最近使用"
const LIMIT := 10
const ROW := 42
const PANEL_SIZE := Vector2(534,464)

var catalog := Catalog.new()
var current := {}
var hero := 0
var settings_path := "user://training_actions.cfg"
var favorites: Array[String] = []
var recent: Array[String] = []
var search_box := LineEdit.new()
var filter_buttons := {}
var rows := {}
var _selector: Button
var _panel: Panel
var _filter := ALL
var _scroll: ScrollContainer
var _list := VBoxContainer.new()
var _empty: Label
var _count: Label
var _buttons := {}
var _available: Array[String] = []
var _cursor := -1
var _query := ""


func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color("19393320")
	z_index = 160
	_load_settings()
	_panel = UI.card(self,Rect2(Vector2.ZERO,PANEL_SIZE),UI.PAPER,16)
	_panel.mouse_filter = MOUSE_FILTER_STOP
	var box := UI.style(UI.PAPER,16,Color("b9d4c9"))
	box.shadow_color = Color("153a4030")
	box.shadow_size = 12
	box.shadow_offset = Vector2(0,4)
	_panel.add_theme_stylebox_override("panel",box)
	_build_search()
	_build_filters()
	_scroll = _make_scroll(150,370)
	_list.add_theme_constant_override("separation",0)
	_scroll.add_child(_list)
	_empty = UI.label(_panel,"",Rect2(152,186,364,90),16,UI.MUTED,false,HORIZONTAL_ALIGNMENT_CENTER)
	_count = UI.label(_panel,"",Rect2(22,417,212,34),15,UI.TEAL,true)
	UI.label(_panel,"↑ ↓  选择     Enter  播放     Esc  关闭",Rect2(230,417,282,34),14,
		UI.MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)


func _make_scroll(x: int, width: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(x,74)
	scroll.size = Vector2(width,ROW*8)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var bar := scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll",UI.style(Color("edf1eb"),5))
	for state in ["grabber","grabber_highlight","grabber_pressed"]:
		bar.add_theme_stylebox_override(state,UI.style(Color("9abeb3"),5))
	bar.custom_minimum_size.x = 9
	return scroll


func _build_search() -> void:
	search_box.position = Vector2(16,14)
	search_box.size = Vector2(440,46)
	search_box.placeholder_text = "搜索动作、关键词或拼音首字母"
	search_box.accessibility_name = "搜索动作"
	search_box.clear_button_enabled = true
	search_box.add_theme_font_size_override("font_size",17)
	search_box.add_theme_color_override("font_color",UI.INK)
	search_box.add_theme_color_override("font_placeholder_color",UI.MUTED)
	search_box.add_theme_color_override("caret_color",UI.TEAL)
	search_box.add_theme_color_override("selection_color",UI.TEAL)
	search_box.add_theme_color_override("clear_button_color",UI.MUTED)
	var style := UI.style(Color("f5faf7"),11,UI.TEAL)
	style.content_margin_left = 43
	style.content_margin_right = 12
	search_box.add_theme_stylebox_override("normal",style)
	search_box.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	_panel.add_child(search_box)
	UI.icon(search_box,"search",Vector2(23,23),21,UI.TEAL)
	search_box.text_changed.connect(func(_text): _sync_query())
	UI.button(_panel,Rect2(465,14,53,46),"关闭","",close,"plain","关闭  Esc")


func _build_filters() -> void:
	var filters := [ALL,FAVORITES,RECENT]
	for entry in catalog.entries.values():
		if entry.category not in filters:
			filters.append(entry.category)
	var column := Control.new()
	column.custom_minimum_size = Vector2(122,ROW*filters.size())
	_make_scroll(14,133).add_child(column)
	for i in filters.size():
		var title: String = filters[i]
		var b := UI.button(column,Rect2(0,ROW*i,122,39),title,"",_select_filter.bind(title),"plain")
		var text := b.get_node("Text")
		text.add_theme_font_size_override("font_size",16)
		if i < 3:
			UI.icon(b,["list","star","recent"][i],Vector2(20,19),19,UI.TEAL)
			text.position.x = 10
		filter_buttons[title] = b


func make_selector(parent: Control, rect: Rect2) -> Button:
	var side := rect.size.y
	var width := rect.size.x - side - 8
	var b := UI.button(parent,Rect2(rect.position,Vector2(width,side)),"动作","",open,"speed","搜索动作  Ctrl + K")
	UI.select(b,true)
	var text := b.get_node("Text")
	text.position.x = 16
	text.size.x = 100
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.add_theme_font_size_override("font_size",18)
	UI.label(b,"",Rect2(102,0,width-144,side),14,Color("d9f4ea"),false,HORIZONTAL_ALIGNMENT_RIGHT).name = "Category"
	UI.icon(b,"expand",Vector2(width-21,side/2),20,Color.WHITE)
	var star := UI.button(parent,Rect2(rect.position+Vector2(width+8,0),Vector2(side,side)),
		"","star",func(): _favorite(current.id),"outlined")
	b.set_meta("star",star)
	return b


func display(button: Button, key: String, index: int, battle: bool) -> void:
	if button == _selector and index == hero and current.key == key:
		return
	_selector = button
	hero = index
	current = catalog.lookup(key,hero,battle)
	button.get_node("Text").text = current.title
	button.get_node("Category").text = current.category
	button.accessibility_name = "选择动作 · " + current.title
	button.tooltip_text = "%s · %s    Ctrl + K 搜索" % [current.category,current.title]
	_set_star(button.get_meta("star"),current.id)


func open() -> void:
	opened.emit()
	var anchor := _selector.get_global_rect()
	var pos := anchor.position
	if current.battle:
		pos.y -= PANEL_SIZE.y + 8
	else:
		pos += Vector2(anchor.size.x+anchor.size.y+8-PANEL_SIZE.x,anchor.size.y+8)
	_panel.position = pos.clamp(Vector2(8,8),size-PANEL_SIZE-Vector2(8,8))
	search_box.text = ""
	show()
	_select_filter(ALL)


func close() -> void:
	search_box.release_focus()
	hide()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		close()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or search_box.has_ime_text():
		return
	# 同一帧内可能先收到回车，再收到 LineEdit 延迟的 text_changed。
	if event.keycode in [KEY_UP,KEY_DOWN,KEY_ENTER,KEY_KP_ENTER]:
		_sync_query()
	match event.keycode:
		KEY_ESCAPE:
			close()
		KEY_UP, KEY_DOWN:
			if not _available.is_empty():
				_highlight(posmod(_cursor + (1 if event.keycode == KEY_DOWN else -1),_available.size()))
		KEY_ENTER, KEY_KP_ENTER:
			if _cursor >= 0:
				_pick(_available[_cursor])
		_:
			return
	get_viewport().set_input_as_handled()


func _select_filter(title: String) -> void:
	_filter = title
	for key in filter_buttons:
		UI.select(filter_buttons[key],key == title)
	_refresh()
	search_box.grab_focus()


func _sync_query() -> void:
	if visible and _query != search_box.text:
		_refresh()


func _matches() -> Array:
	var found := catalog.search(_query)
	if _filter == RECENT or _filter == FAVORITES:
		var ordered := []
		for id in (recent if _filter == RECENT else favorites):
			if catalog.entries[id] in found:
				ordered.append(catalog.entries[id])
		return ordered
	var pinned := []
	var local := []
	var other := []
	for entry in found:
		if _filter != ALL and entry.category != _filter:
			continue
		if entry.id in favorites:
			pinned.append(entry)
		elif entry.battle == current.battle:
			local.append(entry)
		else:
			other.append(entry)
	return pinned + local + other


func _refresh() -> void:
	_query = search_box.text
	for id in rows:
		_buttons[id].hide()
	rows.clear()
	_available.clear()
	_cursor = -1
	for entry in _matches():
		var id: String = entry.id
		if not _buttons.has(id):
			_buttons[id] = _build_row(entry)
			_list.add_child(_buttons[id])
		var line: Control = _buttons[id]
		if line.get_index() != rows.size():
			_list.move_child(line,rows.size())
		line.show()
		var button: Button = line.get_node("Action")
		rows[id] = button
		button.disabled = hero not in entry.heroes
		button.mouse_default_cursor_shape = CURSOR_ARROW if button.disabled else CURSOR_POINTING_HAND
		var info := _info(entry)
		button.get_node("Info").text = info
		button.accessibility_name = "%s · %s  %s" % [entry.title,entry.category,info]
		UI.select(button,false)
		if button.disabled:
			button.get_node("Text").add_theme_color_override("font_color",UI.MUTED)
		_set_star(line.get_node("Star"),id)
		if not button.disabled:
			_available.append(id)
	_scroll.scroll_vertical = 0
	_empty.visible = rows.is_empty()
	_empty.text = "没有找到动作，试试其他关键词"
	if _query.strip_edges().is_empty():
		_empty.text = "点动作旁的星星，收藏到这里" if _filter == FAVORITES else "还没有使用记录"
	_count.text = "%s  ·  %d 项可用" % [Catalog.Actor.HEROES[hero],_available.size()]
	if not _available.is_empty():
		_highlight(0)


func _build_row(entry: Dictionary) -> Control:
	var line := Control.new()
	line.custom_minimum_size = Vector2(354,ROW)
	var button := UI.button(line,Rect2(0,0,312,40),entry.title,"",_pick.bind(entry.id))
	button.name = "Action"
	button.add_theme_stylebox_override("disabled",UI.style(Color("f2f3ef"),9))
	var symbol: String = entry.key
	if entry.battle:
		symbol = "play"
	elif entry.key in Catalog.Showcase.PAIRS:
		symbol = "sync"
	elif entry.key in Catalog.Showcase.CLIPS:
		symbol = "bag"
	UI.icon(button,symbol,Vector2(18,20),19,UI.MUTED)
	var text := button.get_node("Text")
	text.position.x = 35
	text.size.x = 78
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if entry.title.length() > 4:
		button.tooltip_text = entry.title
	UI.label(button,entry.category,Rect2(114,0,60,40),14,UI.MUTED).name = "Category"
	UI.label(button,"",Rect2(174,0,128,40),14,UI.MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT).name = "Info"
	UI.button(line,Rect2(313,0,40,40),"","star",_favorite.bind(entry.id)).name = "Star"
	return line


func _info(entry: Dictionary) -> String:
	if entry.id == current.id:
		return "当前  " + entry.shortcut if entry.shortcut else "当前"
	if hero in entry.heroes:
		if entry.battle != current.battle:
			return "转到战斗预演" if entry.battle else "转到动作训练"
		return entry.shortcut
	if entry.heroes == Catalog.FIGHTERS:
		return "Yesbi 不可用"
	var names := PackedStringArray()
	for index in entry.heroes:
		names.append(Catalog.Actor.HEROES[index])
	return "仅 " + " / ".join(names)


func _highlight(index: int) -> void:
	if _cursor >= 0:
		UI.select(rows[_available[_cursor]],false)
	_cursor = index
	var item: Button = rows[_available[_cursor]]
	UI.select(item,true)
	var top := item.get_parent().get_index() * ROW
	_scroll.scroll_vertical = clampi(_scroll.scroll_vertical,top+ROW-int(_scroll.size.y),top)


func _pick(id: String) -> void:
	if visible and id in _available:
		close()
		play(catalog.entries[id])


func play(entry: Dictionary) -> void:
	if entry.is_empty() or hero not in entry.heroes:
		return
	recent.erase(entry.id)
	recent.push_front(entry.id)
	if recent.size() > LIMIT:
		recent.pop_back()
	_save_settings()
	chosen.emit(entry)


func _set_star(button: Button, id: String) -> void:
	var on := id in favorites
	var glyph := button.get_node("Icon")
	glyph.symbol = "starred" if on else "star"
	glyph.ink = Color("b8740b") if on else UI.MUTED
	glyph.queue_redraw()
	button.tooltip_text = ("取消收藏 " if on else "收藏 ") + catalog.entries[id].title
	button.accessibility_name = button.tooltip_text


func _favorite(id: String) -> void:
	if id in favorites:
		favorites.erase(id)
	else:
		favorites.push_front(id)
	_save_settings()
	_set_star(_selector.get_meta("star"),current.id)
	if visible:
		_refresh()
		search_box.grab_focus()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if settings_path.is_empty() or cfg.load(settings_path) != OK:
		return
	for group in ["favorites","recent"]:
		var saved = cfg.get_value("actions",group,[])
		if saved is Array:
			var target := favorites if group == "favorites" else recent
			for id in saved:
				if id is String and catalog.entries.has(id) and id not in target:
					target.append(id)
	recent.resize(mini(recent.size(),LIMIT))


func _save_settings() -> void:
	if settings_path.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("actions","favorites",favorites)
	cfg.set_value("actions","recent",recent)
	if cfg.save(settings_path) != OK:
		push_warning("无法保存训练场动作收藏与最近使用")
