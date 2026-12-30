extends RefCounted
## 宽页手工台。笔迹在松手时作为一笔提交，预览和展架共用绘制结果。
const Craft := preload("res://snow_street/family_craft.gd")
const Art := preload("res://snow_street/family_craft_art.gd")
const Notes := preload("res://snow_street/family_craft_notes.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Folio := preload("res://snow_street/journal_folio.gd")
const PAGE := "手工台"
const PER_PAGE := 6
const COLORS := ["墨蓝", "红莓", "松绿", "金橙", "紫藤", "雪白"]
const PAPER_NAMES := ["奶油", "冰蓝", "浅粉", "嫩绿"]
const FRAME_NAMES := ["胡桃", "松绿", "蜂蜜", "紫棕"]
var _ui
var _sim
var _book: Craft
var _owner := -1
var _tab := 0
var _tool := -1
var _snow_from := {}
var _ink := 0
var _size := 1
var _turn := 0
var _mark := -1
var _selected := -1
var _note := -1
var _album_day := -1
var _browsing := false
var _group := Craft.ShelfView.ALL
var _offset := 0
var _trail_page := 0
var _trail_work := -1
var _moving := false
var _title := ""
var _message := ""
var _palette := false
var _sheet: Image
var _texture: ImageTexture
var _printed: Dictionary = {}
var _photo_bytes := PackedByteArray()
var _missing_photo := false


class Symbol extends Control:
	var tool := -1
	var swatch := ""
	var chosen := false
	var snow: Array = []

	func _draw() -> void:
		var at := size * .5
		var scale_factor := minf(size.x / 40., size.y / 36.)
		draw_set_transform(at, 0., Vector2.ONE * scale_factor)
		if swatch != "":
			var color := Color(swatch)
			if chosen:
				draw_circle(Vector2.ZERO, 16., Color("ce9045"), false, 2.4, true)
			draw_circle(Vector2(0., 1.), 12.5, Color("583a2c38"), true, -1., true)
			draw_circle(Vector2.ZERO, 12., color.darkened(.24), true, -1., true)
			draw_circle(Vector2(0., -.7), 11., color, true, -1., true)
			draw_arc(Vector2.ZERO, 8., 3.7, 4.9, 12, Color("ffffff88"), 2., true)
			if chosen:
				var ink := Color("3e3b31" if color.get_luminance() > .5 else "fff9dc")
				draw_polyline(PackedVector2Array([Vector2(-5., 0.), Vector2(-1., 4.), Vector2(5., -3.)]), ink, 2.5, true)
		elif tool == Craft.SNOW:
			Art._motif(self, {"points":[Vector2.ZERO],"size":0,"turn":0,"motif":tool,"snow":snow}, Color("344c57"), true)
		elif tool < 0:
			draw_set_transform(at, .67, Vector2.ONE * scale_factor)
			var rim := Color("724738")
			draw_rect(Rect2(-5, -14, 10, 22), rim)
			draw_rect(Rect2(-3.5, -12.5, 7, 19), Color("e69949"))
			draw_rect(Rect2(-3.5, -12.5, 7, 5), Color("ee9386"))
			draw_rect(Rect2(-4.5, -8, 9, 3), Color("ffe2a8"))
			draw_rect(Rect2(-2.5, -4, 2, 10), Color("ffcf6a"))
			draw_colored_polygon(PackedVector2Array([Vector2(-5, 8), Vector2(5, 8), Vector2(0, 16)]), rim)
			draw_colored_polygon(PackedVector2Array([Vector2(-3.5, 7), Vector2(3.5, 7), Vector2(0, 12)]), Color("ffdfa2"))
		else:
			var tint := Color(["558ca2", "ce5760", "d2902b", "398061", "d27133", "985347"][tool])
			Art._motif(self, {"points":[Vector2.ZERO],"size":0,"turn":0,"motif":tool}, tint)


class WorkMat extends MarginContainer:
	# 瓷绿色方格纸只铺在画纸下，寄出或挂起来时不会印到玩家的作品上。
	func _draw() -> void:
		var mat := Folio.box("dce8d7","c0d3bf",12,0,0)
		draw_style_box(mat, Rect2(Vector2.ZERO, size))
		for i in range(14, int(size.x) - 5, 17):
			draw_line(Vector2(i, 4.), Vector2(i, size.y - 4.), Color("ffffff66"))
		for i in range(14, int(size.y) - 5, 17):
			draw_line(Vector2(4., i), Vector2(size.x - 4., i), Color("ffffff66"))
		var inner := size - Vector2(24.,20.)
		var paper := Vector2(Craft.SIZE) * minf(inner.x / Craft.SIZE.x, inner.y / Craft.SIZE.y)
		draw_rect(Rect2((size - paper) * .5 + Vector2(2., 4.), paper), Color("503e2730"))


class Pad extends TextureRect:
	var submit: Callable
	var pen := false
	var width := 1
	var ink := Color.BLACK
	var points: Array = []
	var finger := -1
	var motif := -1
	var snow: Array = []
	var turn := 0
	var hover := Vector2(-1., -1.)
	var editing: Dictionary = {}

	func _leave() -> void:
		hover = Vector2(-1., -1.)
		queue_redraw()

	func _area() -> Rect2:
		var ratio := minf(size.x / Craft.SIZE.x, size.y / Craft.SIZE.y)
		var span := Vector2(Craft.SIZE) * ratio
		return Rect2((size - span) * 0.5, span)

	func _point(pos: Vector2) -> Vector2i:
		var area := _area()
		var p := Vector2i((pos - area.position) / area.size * Vector2(Craft.SIZE))
		return p.clamp(Vector2i.ZERO, Craft.SIZE - Vector2i.ONE)

	func _draw() -> void:
		var area := _area()
		var scale_factor := area.size.x / Craft.SIZE.x
		if not editing.is_empty():
			var bounds := Rect2(Vector2(editing.points[0]), Vector2.ZERO)
			for p: Vector2i in editing.points:
				bounds = bounds.expand(Vector2(p))
			var margin: float = [20., 28., 39.][editing.size] if editing.motif >= 0 else 8.
			if editing.motif == Craft.SNOW:
				margin = Art.STAMP_RADIUS[editing.size] * 1.12 + 3.
			bounds = bounds.grow(margin)
			bounds = Rect2(area.position + bounds.position * scale_factor, bounds.size * scale_factor).intersection(area)
			draw_rect(bounds, Color("fffcdfba"), false, 3.)
			draw_rect(bounds, Color("397362"), false, 1.5)
		if not pen and motif >= 0 and area.has_point(hover):
			draw_set_transform(hover, 0., Vector2.ONE * scale_factor)
			Art._motif(self, {"points":[Vector2.ZERO],"motif":motif,"turn":turn,"size":width,"snow":snow}, Color(ink, .67))
		if points.is_empty() or not pen:
			return
		var radius: float = [1.6, 3.1, 5.2][width] * scale_factor
		var previous := area.position + Vector2(points.front()) * scale_factor
		for p: Vector2i in points:
			var current := area.position + Vector2(p) * scale_factor
			draw_line(previous, current, ink, radius * 2.0, true)
			draw_circle(current, radius, ink)
			previous = current

	func _down(pos: Vector2) -> void:
		if not _area().has_point(pos):
			return
		hover = pos
		points = [_point(pos)]
		queue_redraw()
		accept_event()

	func _drag(pos: Vector2) -> void:
		if not pen:
			hover = pos
			queue_redraw()
			if not points.is_empty():
				points[0] = _point(pos)
				accept_event()
			return
		if points.is_empty():
			return
		var p := _point(pos)
		if points.size() < Craft.MAX_POINTS and p.distance_squared_to(points.back()) >= 4:
			points.append(p)
			queue_redraw()
		accept_event()

	func _up(pos: Vector2) -> void:
		if points.is_empty():
			return
		_drag(pos)
		var path := points
		points = []
		_leave()
		queue_redraw()
		accept_event()
		if pen or _area().has_point(pos):
			submit.call(path)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed and finger == -1:
				finger = event.index
				_down(event.position)
			elif not event.pressed and finger == event.index:
				finger = -1
				if event.canceled:
					points.clear()
					_leave()
				else:
					_up(event.position)
		elif event is InputEventScreenDrag and event.index == finger:
			_drag(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and finger == -1:
			if event.pressed:
				_down(event.position)
			else:
				_up(event.position)
		elif event is InputEventMouseMotion and finger == -1:
			_drag(event.position)


func _bar() -> HBoxContainer:
	return _ui.bar(_ui.content)


func _button(row: Node, title: String, callback: Callable, active := false) -> Button:
	var b: Button = _ui.button(row, title, callback, active, 16)
	Folio.dress(b, active, _ui.phone, 16)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	return b


func _tab_button(row: Node, title: String, callback: Callable, active: bool) -> Button:
	var b := _button(row, title, callback, active)
	b.add_theme_stylebox_override("normal", Folio.box("dcebd7" if active else "00000000","00000000",12,3,4))
	b.add_theme_color_override("font_color", Color("245344" if active else "755642"))
	return b


func _symbol(row: Node, title: String, fn: Callable, active: bool, tool: int, swatch := "") -> void:
	var b := _button(row, title, fn, active)
	var phone: bool = _ui.phone
	var slot := 41 if phone else 31
	var color := "e7f0dc" if active else "00000000"
	b.add_theme_font_size_override("font_size", 18 if phone else 14)
	b.add_theme_color_override("font_color", Color("275b4e" if active else "694c36"))
	b.add_theme_color_override("font_hover_color", Color("275b4e"))
	b.add_theme_color_override("font_pressed_color", Color("275b4e"))
	for state in ["normal","hover","pressed"]:
		var tile := Folio.box(color if state == "normal" else "f5e6c6","6b917b" if active else "00000000",12,1,2)
		tile.content_margin_top = slot
		b.add_theme_stylebox_override(state,tile)
	b.custom_minimum_size.y = slot + (28 if phone else 22)
	var stamp := Symbol.new()
	stamp.chosen = active
	stamp.tool = tool
	if tool == Craft.SNOW:
		stamp.snow = Craft.stamp_look(_sim, _snow_from)
	stamp.swatch = swatch
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(stamp)
	stamp.anchor_right = 1.
	stamp.offset_top = 2.
	stamp.offset_bottom = slot + 2.


func _text(text: String, color := "40554b") -> void:
	var line: Label = _ui.label(_ui.content, text, 16, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _refresh(ok := true) -> void:
	_message = "" if ok else _book.error
	_ui.rebuild()


func _go(tab: int) -> void:
	_browsing = false
	_tab = tab
	_note = -1
	_moving = false
	_palette = false
	_message = ""
	_ui.content.get_parent().scroll_vertical = 0
	_ui.rebuild()


func _choose(tool: int) -> void:
	if _mark < 0 or tool != Craft.SNOW:
		_snow_from = {}
	_tool = tool
	_moving = false
	_mark = -1
	_refresh()


func _paint(points: Array) -> void:
	var ok := false
	if _moving:
		ok = _book.edit_mark(_mark, "position", points.front())
		_moving = false
		_refresh(ok)
		return
	elif _tool < 0:
		ok = _book.stroke(points, _ink, _size)
	elif _tool == Craft.SNOW:
		ok = _book.stamp_snow(_sim, points.front(), _ink, _size, _turn, _snow_from)
	else:
		ok = _book.stamp(_tool, points.front(), _ink, _size, _turn)
	# 下次换颜色、换粗细只管下一笔。需要改旧笔迹时从「调笔迹」挑选。
	if ok:
		_mark = -1
	_refresh(ok)


func _pick_mark(delta: int) -> void:
	var count: int = _book.draft.marks.size()
	if count == 0:
		return
	_mark = posmod(_mark + delta, count)
	_palette = false
	_moving = false
	var mark: Dictionary = _book.draft.marks[_mark]
	_ink = mark.ink
	_size = mark.size
	_turn = mark.turn
	_refresh()


func _edit(key: String, value: int) -> void:
	if key == "turn":
		_turn = value
	elif key == "ink":
		_ink = value
	else:
		_size = value
	if _mark >= 0:
		_book.edit_mark(_mark, key, value)
	_refresh()


func _undo(forward: bool) -> void:
	if forward:
		_book.redo()
	else:
		_book.undo()
	_mark = -1
	_moving = false
	_title = _book.draft.title
	_refresh()


func _remove() -> void:
	_book.remove_mark(_mark)
	_mark = -1
	_moving = false
	_refresh()


func _option(key: String, value: Variant) -> void:
	_book.set_option(key, value)
	_refresh()


func _cycle_photo(dir: int) -> void:
	var photos: Array = _sim.days.photos
	var index := photos.find_custom(func(p): return p.id == _book.draft.photo)
	if index < 0:
		index = -1 if dir > 0 else 0
	_option("photo", photos[posmod(index + dir, photos.size())].id)


func from_diary(menu,id:String,kind:int)->void:
	var sim=menu.game.sim
	var book:Craft=sim.days.craft
	if not book.use_print(sim,id,kind):
		menu.notice(book.error)
		return
	menu.show_page(PAGE)
	_snow_from={}
	_mark=-1
	_tool=-1
	_title=book.draft.title
	_go(0)


# 在末尾落笔时仅补上新的一笔。撤回、换纸、换底图和调整旧笔迹都从原图重印。
func _paper_texture(design: Dictionary) -> ImageTexture:
	var raw := Art._photo_data(_ui.game,design.photo)
	var same := not _printed.is_empty() and raw == _photo_bytes
	if same:
		for key in ["kind","paper","frame","photo"]:
			if design[key] != _printed[key]:
				same = false
				break
	if same and design.marks == _printed.marks:
		return _texture
	var first: int = _printed.get("marks",[]).size()
	if same and first < design.marks.size() and design.marks.slice(0,first) == _printed.marks:
		Art.apply_marks(_sheet,design,first)
	else:
		var photo := Art._fit_photo(raw)
		_missing_photo = design.photo != "" and photo == null
		_sheet = Art.render(design,photo)
	_texture = ImageTexture.create_from_image(_sheet)
	_printed = design.duplicate(true)
	_photo_bytes = raw
	return _texture


# 拼图与作品册共用同一张正面。换机缺照片时，空白相纸只在作品册占位。
func puzzle_copy(ui, id: int) -> Texture2D:
	_bind(ui)
	var work := _book.entry(id)
	if work.is_empty():
		return null
	var front := _paper_texture(work.design)
	return null if _missing_photo else front


func _canvas(design: Dictionary, draw: bool) -> void:
	var surface := WorkMat.new()
	for side in ["left","right","top","bottom"]:
		surface.add_theme_constant_override("margin_"+side, 12 if side in ["left","right"] else 10)
	_ui.content.add_child(surface)
	var preview := Pad.new()
	preview.name = "CraftPaper"
	preview.texture = _paper_texture(design)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size.y = (284. if _ui.phone else 248.) if draw else (328. if _ui.phone else 260.)
	preview.mouse_filter = Control.MOUSE_FILTER_STOP if draw and not _palette else Control.MOUSE_FILTER_IGNORE
	preview.submit = _paint
	preview.pen = _tool < 0 and not _moving
	preview.width = _size
	preview.turn = _turn
	preview.motif = design.marks[_mark].motif if draw and _moving else _tool
	if preview.motif == Craft.SNOW:
		preview.snow = design.marks[_mark].snow if draw and _moving else Craft.stamp_look(_sim, _snow_from)
	if draw and _mark >= 0:
		preview.editing = design.marks[_mark]
		if not _moving:
			preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.ink = Color(Craft.INKS[_ink])
	preview.mouse_exited.connect(preview._leave)
	preview.clip_contents = true
	surface.add_child(preview)


func _paper_options() -> void:
	_palette = not _palette
	_mark = -1
	_moving = false
	_refresh()


func _editing() -> void:
	var design := _book.draft
	var row := _bar()
	for i in Craft.TYPES.size():
		_tab_button(row, Craft.TYPES[i], _option.bind("kind", i), design.kind == i)
	_tab_button(row, "回到画笔" if _palette else "纸色与边框", _paper_options, _palette)
	_canvas(design, true)
	if _palette:
		for key: String in ["paper", "frame"]:
			_text("画纸" if key == "paper" else ("木框" if design.kind == 1 else "边线"))
			row = _bar()
			var options := PAPER_NAMES if key == "paper" else FRAME_NAMES
			var swatches := Craft.PAPERS if key == "paper" else Craft.FRAMES
			for i in options.size():
				_symbol(row, options[i], _option.bind(key,i), design[key]==i, -1, swatches[i])
	else:
		var hint := "拖动画线，松手落笔。" if _tool < 0 else "按住试放，拖出纸面取消。"
		if _moving:
			hint = "在纸上拖到新位置，松手放好。"
		elif _mark >= 0:
			var stamp_id: int = design.marks[_mark].motif
			var caption: String = "手绘" if stamp_id < 0 else ("雪人" if stamp_id == Craft.SNOW else Craft.MOTIFS[stamp_id])
			hint = "正在调第 %d 笔 · %s" % [_mark + 1, caption]
		elif _tool == Craft.SNOW:
			hint = "盖下院子里的雪人。换墨色可以描边。"
			if not _snow_from.is_empty():
				hint = Diary.calendar(_snow_from.date) + "的雪人。再点「雪人」换回前院。"
		_text(hint + "    %d / %d" % [design.marks.size(), Craft.MAX_MARKS])
		if _mark >= 0:
			row = _bar()
			_button(row, "上一笔", _pick_mark.bind(-1))
			_button(row, "下一笔", _pick_mark.bind(1))
			_button(row, "删除", _remove)
			if design.marks[_mark].motif >= 0:
				_button(row, "移动", func(): _moving = not _moving; _refresh(), _moving)
			_button(row, "调好了", _choose.bind(_tool), true)
		else:
			row = _bar()
			row.add_theme_constant_override("separation", 3)
			_symbol(row, "画笔", _choose.bind(-1), _tool < 0, -1)
			for i in Craft.MOTIFS.size():
				_symbol(row, Craft.MOTIFS[i], _choose.bind(i), i == _tool, i)
			if not Craft.Wishes.current(_sim).is_empty():
				_symbol(row, "雪人", _choose.bind(Craft.SNOW), _tool == Craft.SNOW, Craft.SNOW)
		row = _bar()
		row.add_theme_constant_override("separation", 3)
		for i in COLORS.size():
			_symbol(row, COLORS[i], _edit.bind("ink",i), i == _ink, -1, Craft.INKS[i])
		row = _bar()
		for i in 3:
			_tab_button(row, ["细","中","粗"][i], _edit.bind("size",i), _size == i)
		if (_mark < 0 and _tool >= 0) or (_mark >= 0 and design.marks[_mark].motif >= 0):
			_button(row, "转 45°", _edit.bind("turn", (_turn + 1) % 8))
		if _mark < 0:
			_button(row, "调笔迹", _pick_mark.bind(0)).disabled = design.marks.is_empty()
			_button(row, "撤回", _undo.bind(false)).disabled = not _book.can_undo()
			_button(row, "重做", _undo.bind(true)).disabled = not _book.can_redo()
	if not _sim.days.photos.is_empty() and _mark < 0:
		row = _bar()
		_button(row, "上一张", _cycle_photo.bind(-1))
		_button(row, "取下照片", _option.bind("photo", "")).disabled = design.photo == ""
		_button(row, "下一张", _cycle_photo.bind(1))
		for pic: Dictionary in _sim.days.photos:
			if pic.id == design.photo:
				_text(pic.label)
				break


func _finish() -> void:
	_book.set_option("title", _title.strip_edges())
	var id := _book.finish(_sim)
	if id < 0:
		_refresh(false)
		return
	_selected = id
	_mark = -1
	_snow_from = {}
	_title = ""
	_go(2)


func _preview() -> void:
	_canvas(_book.draft, false)
	var title := LineEdit.new()
	title.placeholder_text = "作品名称（可留空）"
	title.text = _title
	title.max_length = 14
	title.add_theme_font_size_override("font_size", 23 if _ui.phone else 17)
	title.add_theme_font_override("font", _ui.regular)
	title.custom_minimum_size.y = 62.0 if _ui.phone else 38.0
	title.text_changed.connect(func(text: String):
		_title = text
		_book.set_option("title", text)
	)
	_ui.content.add_child(title)
	var row := _bar()
	_button(row, "继续画", _go.bind(0))
	_button(row, "完成作品", _finish, true).disabled = _book.draft.marks.is_empty() and _book.draft.photo == ""


func _turn_page(delta: int) -> void:
	if _book.entries.is_empty():
		return
	var at := _book.entries.find_custom(func(work: Dictionary): return work.id == _selected)
	if at < 0:
		at = _book.entries.size() - 1 if delta < 0 else 0
	at = posmod(at + delta, _book.entries.size())
	_note = -1
	_selected = int(_book.entries[at].id)
	_refresh()


func from_letter(ui, letter_id: int) -> void:
	_bind(ui)
	var mail = _sim.days.mail
	var key := _book.letter_note(mail.find(letter_id), Diary.day(_sim))
	if key.x >= 0 and ui.page == "家门信箱":
		_open_work(ui, key)


func from_entry(ui, date: int, line: Dictionary) -> void:
	if ui.page != "家庭日记" or ui.family_pages.key != date:
		return
	_bind(ui)
	if not _sim.days.purse.unlocked or _sim.days.tale.active():
		return
	var leaf: Dictionary = _sim.days.diary.pages.get(date, {})
	if line not in leaf.get("lines", []):
		return
	if line.kind == "玩雪":
		var source := {"date":date, "line":line.duplicate(true)}
		if Craft.stamp_look(_sim, source).is_empty():
			return
		# 只选中图章，保留原稿、纸张、未提交的标题和撤销记录。
		_snow_from = source
		_tool = Craft.SNOW
		_tab = 0
		_mark = -1
		_note = -1
		_browsing = false
		_palette = false
		_moving = false
		_message = ""
		ui.show_page(PAGE)
		return
	var key := _book.diary_note(line, date, Diary.day(_sim))
	if key.x >= 0:
		_open_work(ui, key)


func _open_work(ui, key: Vector2i) -> void:
	_browsing = false
	_group = Craft.ShelfView.ALL
	_offset = 0
	_selected = key.x
	_note = key.y
	_tab = 2
	_moving = false
	_message = ""
	ui.show_page(PAGE)


func _flip(index: int) -> void:
	_note = index
	_ui.content.get_parent().scroll_vertical = 0
	_refresh()


func _puzzle(id: int) -> void:
	if _ui.page == PAGE and _tab == 2 and not _browsing and _note < 0 and id == _selected and is_same(_book, _ui.game.sim.days.craft):
		_ui.games_menu.puzzles.from_work(_ui, id)


func _transfer_press(action: String, target: int = -1) -> Callable:
	return _transfer.bind(_book, _book.revision, _selected, action, target)


func _transfer(source: Craft, revision: int, id: int, action: String, target: int) -> void:
	if _ui.page != PAGE or _tab != 2 or _browsing or _note >= 0 or id != _selected:
		return
	if not is_same(source, _book) or not is_same(source, _ui.game.sim.days.craft) or revision != source.revision:
		return
	var ok := false
	match action:
		Craft.GIFT:
			ok = _book.gift(_sim, _selected, target)
		Craft.SHELF:
			ok = _book.display(_sim, _selected, target)
		Craft.MARKET:
			ok = _book.consign(_sim, _selected)
		Craft.HOME:
			ok = _book.take_back(_sim, _selected)
	if ok:
		_trail_page = 0
	_refresh(ok)


func _trail(index: int) -> void:
	_trail_page = index
	_refresh()


func _history(work: Dictionary) -> void:
	if _trail_work != work.id:
		_trail_work = work.id
		_trail_page = 0
	var total: int = work.history.size()
	_trail_page = clampi(_trail_page, 0, (total - 1) / PER_PAGE)
	var end := total - _trail_page * PER_PAGE
	var start := maxi(0, end - PER_PAGE)
	if total > PER_PAGE:
		var row := _bar()
		_button(row, "更早的足迹", _trail.bind(_trail_page + 1)).disabled = start == 0
		var count: Label = _ui.label(row, "%d–%d / %d" % [start + 1, end, total], 16, Folio.PINE)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_button(row, "新近的足迹", _trail.bind(_trail_page - 1)).disabled = end == total
	for i in range(start, end):
		var event: Array = work.history[i]
		var actor: String = _sim.HEROES[event[1]]
		var text := ""
		match event[0]:
			Craft.MADE: text = actor + " 制作"
			Craft.SHELF: text = actor + " 放在第 %d 格" % [event[2] + 1]
			Craft.GIFT: text = actor + " 送给 " + _sim.HEROES[event[2]]
			Craft.MARKET: text = actor + " 交给集市"
			Craft.HOME: text = actor + " 收回"
			Craft.SOLD: text = "已售出"
		_text((Diary.calendar(event[3]) + "  " if event[3] != 0 else "") + text, "796450")


func album_day_changed() -> bool:
	# 只有作品册需要跨日翻出新留言。落笔、拖章和正在输入的标题都不能被时钟打断。
	return _tab == 2 and _album_day >= 0 and Diary.day(_sim) != _album_day


func _browse(group: int, offset := 0) -> void:
	_browsing = true
	_group = group
	_offset = offset
	_ui.content.get_parent().scroll_vertical = 0
	_refresh()


func _close_directory() -> void:
	_browsing = false
	_flip(_note)


func _pick_work(id: int, flip: bool) -> void:
	var work := _book.entry(id)
	if work.is_empty():
		return
	_browsing = false
	_selected = id
	var notes := Craft.notes(work, Diary.day(_sim))
	_flip(notes.front() if flip and not notes.is_empty() else -1)


func _directory_row(id: int) -> void:
	var work := _book.entry(id)
	var notes := Craft.notes(work, _album_day)
	var letter := _group == Craft.ShelfView.LETTERS
	var mark := Notes.imprint(work.design)
	var seal: Control
	if not mark.is_empty():
		var picture := Notes.Seal.new()
		picture.mark = mark
		seal = picture
	var state: String = work.state if work.owner < 0 else _sim.HEROES[work.owner] + " · " + work.state
	if letter:
		state = _sim.HEROES[work.history[notes.front()][2]] + " 留言"
	elif not notes.is_empty() and _group == Craft.ShelfView.ALL:
		state += " · 有留言"
	# 长标题只截尾，编号一直在左边。目录画原章，不为浏览一次解码几十张合影。
	var row: Button = _ui.daily._line(_book.label(id, true), "手作", _pick_work.bind(id, letter),
		state, false, null, seal, 74. if _ui.phone else 60.)
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.tooltip_text = _book.label(id) + "  ·  " + Diary.calendar(work.history[0][3])


func _directory() -> void:
	var row := _bar()
	var titles := ["全部", "留言", "雪人", "我持有"]
	for i in titles.size():
		_tab_button(row, titles[i], _browse.bind(i), _group == i)
	var ids := _book.directory(_group, _sim.selected, _album_day)
	if ids.is_empty():
		_text(["还没有作品。", "把作品送给朋友，明天再来看看。", "先在前院堆雪人，再把它盖到作品上。", "这里会收好你持有的作品，送给别人的还在「全部」。"][_group])
	else:
		_offset = clampi(_offset, 0, ids.size() - 1 - (ids.size() - 1) % PER_PAGE)
		var stop := mini(_offset + PER_PAGE, ids.size())
		if _group == Craft.ShelfView.LETTERS:
			_text("新近收到的留言在前面。选一件，读读背面。", Folio.PINE)
		for i in range(_offset, stop):
			_directory_row(ids[i])
		if ids.size() > PER_PAGE:
			row = _bar()
			_button(row, "上一页", _browse.bind(_group, _offset - PER_PAGE)).disabled = _offset <= 0
			var count: Label = _ui.label(row, "%d–%d / %d" % [_offset + 1, stop, ids.size()], 16, Folio.PINE)
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_button(row, "下一页", _browse.bind(_group, stop)).disabled = stop >= ids.size()
	_button(_ui.content, "回到这件作品", _close_directory)


func _collection(back_to_market: Callable) -> void:
	_album_day = Diary.day(_sim)
	if _book.entries.is_empty():
		_text("还没有作品。画张明信片，或给照片做个相框吧。")
		_button(_ui.content, "开始制作", _go.bind(0), true)
		return
	if _book.entry(_selected).is_empty():
		_selected = int(_book.entries.back().id)
	if _browsing:
		_directory()
		return
	var work := _book.entry(_selected)
	var today := _album_day
	var replies := Craft.notes(work, today)
	if _note not in replies:
		_note = -1
	var row: HBoxContainer
	if _book.entries.size() > 1:
		row = _bar()
		_button(row, "上一件", _turn_page.bind(-1))
		_button(row, "目录", _browse.bind(_group, _offset))
		_button(row, "下一件", _turn_page.bind(1))
	if _note >= 0:
		_button(_ui.content, "翻回正面", _flip.bind(-1))
	_text(_book.label(_selected) + "  ·  " + (work.state if work.owner < 0 else _sim.HEROES[work.owner] + "  ·  " + work.state))
	if _note >= 0:
		Notes.page(_ui, work, _note)
		if replies.size() > 1:
			var i := replies.find(_note)
			_button(_ui.content, "下一条留言    %d / %d" % [i + 1, replies.size()], _flip.bind(replies[(i + 1) % replies.size()]))
		return
	_canvas(work.design, false)
	row = _bar()
	if not replies.is_empty():
		_button(row, "翻面看留言", _flip.bind(replies.front()), true)
	_button(row, "做成拼图", _puzzle.bind(_selected))
	if work.history.any(func(e): return e[0] == Craft.GIFT and e[3] == today):
		_text("明天再翻到背面，看看朋友写了什么。", Folio.PINE)
	if work.owner == _sim.selected:
		if work.state == Craft.HOME:
			var room: int = Craft.MAX_EVENTS - work.history.size()
			if room >= 2:
				row = _bar()
				for i in Craft.SLOTS:
					var at := _book.displayed(i)
					_button(row, "第 %d 格" % [i + 1] if at < 0 else "已有作品", _transfer_press(Craft.SHELF, i)).disabled = at >= 0
				_button(_ui.content, "交给周末集市", _transfer_press(Craft.MARKET))
			elif room == 1:
				_text("足迹只剩一格。还可以送给一位朋友。")
			else:
				_text("足迹写满啦。这件作品留在收藏里，随时可以回来拼。")
			var recipients := 0
			for i in range(5 if room > 0 else 0):
				if i != _sim.selected and _sim.nearby(_sim.selected, i) and _sim.people[i].busy != "睡觉":
					if recipients % 2 == 0:
						row = _bar()
					_button(row, "送给 " + _sim.HEROES[i], _transfer_press(Craft.GIFT, i))
					recipients += 1
		elif work.state in [Craft.MARKET, Craft.SHELF]:
			if work.state == Craft.MARKET and back_to_market.is_valid():
				_button(_ui.content, "回到周末集市", back_to_market, true)
			if work.history.size() == Craft.MAX_EVENTS:
				_text("这件旧作的足迹写满啦。撤回最后一次摆放，就能收回收藏。日记和留言都会留下。")
				_button(_ui.content, "撤回最后一次" + ("寄卖" if work.state == Craft.MARKET else "摆放"), _transfer_press(Craft.HOME))
			else:
				_button(_ui.content, "从" + work.state + "收回", _transfer_press(Craft.HOME))
	_history(work)


func _bind(ui) -> void:
	_ui = ui
	_sim = ui.game.sim
	_book = _sim.days.craft
	if _book.get_instance_id() != _owner:
		_owner = _book.get_instance_id()
		_browsing = false
		_group = Craft.ShelfView.ALL
		_offset = 0
		_trail_work = -1
		_trail_page = 0
		_note = -1
		_tool = -1
		_snow_from = {}
		_mark = -1
		_selected = -1
		_tab = 0
		_moving = false
		_palette = false
		_printed.clear()
		_photo_bytes = PackedByteArray()
		_message = ""
		_title = _book.draft.title


func prepare_for_market(ui) -> void:
	_bind(ui)
	_note = -1
	_browsing = false
	_group = Craft.ShelfView.OWNED
	_offset = 0
	_selected = _book.for_market(_sim.selected)
	_tab = 2 if _selected >= 0 else 0
	_moving = false
	_palette = false
	_message = ""
	ui.show_page(PAGE)


func page(ui, back_to_market: Callable = Callable()) -> void:
	_bind(ui)
	_album_day = -1
	if _tool == Craft.SNOW and Craft.stamp_look(_sim, _snow_from).is_empty():
		_snow_from = {}
		_tool = -1
	ui.dress_page("346352")
	ui.badge.text = PAGE + "  ·  " + _sim.HEROES[_sim.selected]
	if not _sim.days.purse.unlocked or _sim.days.tale.active():
		_text("圣诞午饭后就能打开手工台。")
		return
	if _mark >= _book.draft.marks.size():
		_mark = -1
		_moving = false
	var row := _bar()
	for i in range(3):
		_tab_button(row, ["创作", "预览", "作品册"][i], _go.bind(i), _tab == i)
	if _message != "":
		_text(_message, "ab493f")
	match _tab:
		0: _editing()
		1: _preview()
		2: _collection(back_to_market)
