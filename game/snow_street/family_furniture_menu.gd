extends RefCounted
## 预览只影响画面，购买和摆放分别确认。换档时清空上一个家庭的选择。
const Furniture = preload("res://snow_street/family_furniture.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const Reading = preload("res://snow_street/family_reading.gd")
const Books = preload("res://snow_street/family_reading_books.gd")
const Album = preload("res://snow_street/album_view.gd")
var selected: int = 0
var _photo_side := 0
var _photo_index := 0
var _owner: int = -1
var _generation: int = 0
var _actor: int = -1
var _revision: int = -1
var _ui
var _sim
var _state: Furniture


class Swatch extends Control:
	var item: int
	var choice: Vector2i
	var photos: Array[Texture2D] = [null, null]

	func _draw() -> void:
		var unit: float = minf(size.x / 250., size.y / 90.)
		draw_set_transform(size * .5, 0., Vector2.ONE * unit)
		var cream := Color("fff1c7")
		var red := Color("bb374c")
		var green := Color("246f68")
		var gold := Color("dfaa52")
		match item:
			0:
				draw_rect(Rect2(-92, -30, 184, 64), Color("7b2c38"))
				for side: int in [-1, 1]:
					var color := red if (side < 0) == (choice.x == choice.y) else green
					var x: float = side * 39.
					draw_rect(Rect2(x - 35, -23, 70, 50), cream)
					draw_rect(Rect2(x - 32, -20, 64, 44), color)
					for k: int in 3:
						var ray := Vector2.RIGHT.rotated(k * PI / 3.) * 13.
						draw_line(Vector2(x, 2) - ray, Vector2(x, 2) + ray, cream, 2., true)
			1:
				draw_rect(Rect2(-93, -37, 186, 74), green)
				draw_rect(Rect2(-88, -32, 176, 64), cream)
				draw_rect(Rect2(-84, -28, 168, 56), Color("358380"))
				for k: int in 3:
					var ray := Vector2.RIGHT.rotated(k * PI / 3. + choice.y * PI / 2.) * 23.
					draw_line(-ray, ray, cream, 3., true)
				draw_circle(Vector2.ZERO, 5., gold)
			2:
				draw_circle(Vector2.ZERO, 38., gold)
				draw_circle(Vector2.ZERO, 34., red)
				draw_circle(Vector2.ZERO, 29., Color("814931"))
				draw_circle(Vector2.DOWN.rotated(choice.y * PI / 2.) * 37., 6., cream)
			3:
				draw_set_transform(size * .5, -.12 if choice.y == 0 else .12, Vector2.ONE * unit)
				draw_rect(Rect2(-50, -35, 100, 70), Color("9d5536"))
				draw_rect(Rect2(-44, -29, 88, 58), cream)
				for k: int in 2:
					if photos[k]:
						var pixels := photos[k].get_size()
						var extent := pixels * (40. / maxf(pixels.x, pixels.y))
						draw_texture_rect(photos[k], Rect2(Vector2(-21 + 42 * k, 0) - .5 * extent, extent), false)
					else:
						draw_texture_rect_region(Folio.Faces, Rect2(-42 + 42 * k, -21, 42, 42), Rect2(192 * k, 0, 192, 192))


func _label(words: String, large: bool = false) -> void:
	var line: Label = _ui.label(_ui.content, words, 20 if large else 16, "285844" if large else "634934")
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_override("font", Folio.Marker if large else Folio.RoundFace)


func _press(generation: int, action: Callable) -> void:
	if generation != _generation or _ui.page != Furniture.PAGE:
		return
	if _ui.game.sim != _sim or _sim.days.furniture != _state or _actor != _sim.selected \
			or _state.revision != _revision:
		_ui.rebuild()
		return
	action.call()


func _button(parent: Control, words: String, action: Callable, active: bool = false) -> Button:
	var button: Button = _ui.button(parent, words, _press.bind(_generation, action), active)
	Folio.dress(button, active, _ui.phone, 17)
	return button


func _line(text: String, icon: String, action: Callable, detail: String = "", primary: bool = false) -> void:
	_ui.daily._line(text, icon, _press.bind(_generation, action), detail, primary)


func _section(key: String) -> void:
	_state.cancel_preview()
	_state.message = ""
	_state.section = key
	_ui.content.get_parent().scroll_vertical = 0
	_ui.rebuild()


func _select(item: int) -> void:
	selected = item
	_section("摆放")


func _change(position: int, direction: int) -> void:
	if Furniture.available(_sim):
		_state.try_place(selected, position, direction)
	_ui.rebuild()


func _apply(action: String) -> void:
	if not Furniture.available(_sim):
		_ui.rebuild()
		return
	match action:
		"buy": _state.buy(_sim, selected)
		"place": _state.commit()
		"collect": _state.collect(selected)
		"clear": _state.collect_all()
		"undo": _state.undo()
		"cancel": _state.cancel_preview()
		"sit", "team":
			if _state.sit(_sim, action == "team"):
				_state.cancel_preview()
				_ui.show_page(Furniture.PAGE)
				return
	_ui.rebuild()


func _furnishings() -> void:
	_label("客厅布置　·　%d 枚萝卜币" % _sim.days.purse.coins, true)
	for item: int in Furniture.ITEMS.size():
		var info: Array = Furniture.ITEMS[item]
		var status: String = "已摆放" if _state.placed.has(item) else "已拥有" if _state.has(item) else "%d 枚" % info[1]
		_line(info[0], ["木屋", "雪人", "树灯", "照片"][item], _select.bind(item), status)
	_line("摆绘本和玩偶", "礼物", _cabinet, "客厅矮柜")
	if Furniture.can_style(_sim):
		_line("窗帘与大被子", "被子", _section.bind("布艺"), "试试配色")
	if not _state.undo_stack.is_empty():
		_button(_ui.content, "撤销上次布置", _apply.bind("undo"))
	if not _state.placed.is_empty():
		_button(_ui.content, "清空客厅软装", _apply.bind("clear"))
	_line("回到客厅", "返回", _section.bind(""))


func _cabinet() -> void:
	# 交给原来的陈列页选位置，不搬走或替换任何摆件。
	_state.cancel_preview()
	_ui.show_page("房间布置")
	_ui.game.display_home.choose(_ui, 5)


func _placement(ui) -> void:
	var entry: Array = Furniture.ITEMS[selected]
	_label("%s　·　%d 枚萝卜币" % [entry[0], _sim.days.purse.coins], true)
	var draft: bool = _state.preview.has(selected)
	var choice: Vector2i = _state.visible_layout().get(selected, Vector2i.ZERO)
	var swatch := Swatch.new()
	swatch.item = selected
	swatch.choice = choice
	if selected == Furniture.FRAME:
		_show_frame(swatch)
	swatch.custom_minimum_size.y = 116 if ui.phone else 88
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.content.add_child(swatch)
	_label(("预览中　" if draft else "") + entry[2][choice.x])
	var positions: HBoxContainer = ui.bar(ui.content)
	for n: int in entry[2].size():
		_button(positions, entry[2][n], _change.bind(n, choice.y), choice.x == n)
	var line: HBoxContainer = ui.bar(ui.content)
	if not _state.has(selected):
		_button(line, "买下 · %d 枚" % entry[1], _apply.bind("buy"), true)
	_button(line, "转向", _change.bind(choice.x, (choice.y + 1) % entry[3]))
	if draft:
		_button(line, "取消预览", _apply.bind("cancel"))
		if _state.has(selected):
			_button(line, "摆放", _apply.bind("place"), true)
	elif _state.placed.has(selected):
		_button(line, "收回", _apply.bind("collect"))
		if selected == Furniture.FRAME and Furniture.can_style(_sim):
			_line("换框里的照片", "照片", _photos.bind(0), "左右各一张")
	_line("换件家具", "返回", _section.bind("布置"))


func _show_frame(swatch: Swatch) -> void:
	var details := _state.visible_details()
	for i in Furniture.PRINTS.size():
		var id: String = details.get(Furniture.PRINTS[i], "")
		if id != "" and _ui.game.has_method("photo_path"):
			swatch.photos[i] = Album.cached_photo_texture(_ui.game.photo_path(id))


func _sample(key: String, value: Variant) -> void:
	_state.try_detail(_sim, key, value)
	_ui.rebuild()


func _save_details(action: String) -> void:
	if not Furniture.can_style(_sim):
		_state.cancel_preview()
	else:
		match action:
			"save": _state.commit()
			"undo": _state.undo()
			"cancel": _state.cancel_preview()
	_ui.rebuild()


func _changes() -> void:
	if not _state.samples.is_empty():
		var actions: HBoxContainer = _ui.bar(_ui.content)
		_button(actions, "取消预览", _save_details.bind("cancel"))
		_button(actions, "就这样摆", _save_details.bind("save"), true)
	elif not _state.undo_stack.is_empty():
		_line("撤销上次布置", "返回", _save_details.bind("undo"))


func _fabrics() -> void:
	var details := _state.visible_details()
	_label("给家里换个颜色", true)
	for key: String in Furniture.FABRICS:
		var shade: int = details.get(key, -1)
		var name: String = "窗帘" if key == "curtain" else "合铺的大被子"
		var swatch: String = "原色" if shade < 0 else Furniture.SHADE_NAMES[shade]
		_label(name + "　·　" + swatch + ("　预览中" if _state.samples.has(key) else ""))
		var row: HBoxContainer = _ui.bar(_ui.content)
		for i in range(-1, Furniture.DYES.size()):
			var pick := _button(row, "原色" if i < 0 else Furniture.SHADE_NAMES[i], _sample.bind(key, null if i < 0 else i), i == shade)
			if i < 0:
				continue
			var tone: String = Furniture.DYES[i]
			var skin := Folio.box(tone, "472e21" if i == shade else tone, 10, 5, 5)
			skin.set_border_width_all(3 if i == shade else 1)
			pick.add_theme_stylebox_override("normal", skin)
			pick.add_theme_color_override("font_color", Color("412813") if i == 3 else Color("fff9e9"))
	_label("窗帘上下楼一起换。大被子合铺时能看到，各自的被套仍按床头配色。")
	_changes()
	if _sim.actor().zone == 2:
		_line("各自的床头", "被子", _ui.show_page.bind("房间布置"), "被套与陈列")
		_line("去布置客厅", "木屋", _ui.travel.bind("客厅"))
		_line("回到小家的日常", "返回", _ui.show_page.bind("小家的日常"))
	else:
		_line("回到客厅布置", "返回", _section.bind("布置"))


func _photos(side: int) -> void:
	_photo_side = side
	_photo_index = 0
	var current: String = _state.visible_details().get(Furniture.PRINTS[side], "")
	for i in _sim.days.photos.size():
		if _sim.days.photos[i].id == current:
			_photo_index = i
			break
	_state.section = "换照片"
	_state.message = ""
	_ui.content.get_parent().scroll_vertical = 0
	_ui.rebuild()


func _browse(by: int) -> void:
	if not _sim.days.photos.is_empty():
		_photo_index = posmod(_photo_index + by, _sim.days.photos.size())
	_ui.rebuild()


func _prints() -> void:
	var details := _state.visible_details()
	var key: String = Furniture.PRINTS[_photo_side]
	var caption := "换框里的照片"
	if not _state.samples.is_empty():
		caption += "　·　预览中"
	_label(caption, true)
	var sides: HBoxContainer = _ui.bar(_ui.content)
	for i in 2:
		var status: String = "相册" if details.has(Furniture.PRINTS[i]) else "原头像"
		_button(sides, ("左边" if i == 0 else "右边") + "　·　" + status, _photos.bind(i), i == _photo_side)
	var swatch := Swatch.new()
	swatch.item = Furniture.FRAME
	swatch.choice = _state.placed.get(Furniture.FRAME, Vector2i.ZERO)
	swatch.custom_minimum_size.y = 100 if _ui.phone else 90
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_show_frame(swatch)
	_ui.content.add_child(swatch)
	if _sim.days.photos.is_empty():
		_label("去拍一张喜欢的照片吧，可以让它留在这个家里。")
	else:
		_photo_index = clampi(_photo_index, 0, _sim.days.photos.size() - 1)
		var pic: Dictionary = _sim.days.photos[_photo_index]
		var image: Texture2D = null
		if Furniture.Diary._photo_id(pic.id):
			image = Album.cached_photo_texture(_ui.game.photo_path(pic.id))
		if image:
			var preview := TextureRect.new()
			preview.texture = image
			preview.custom_minimum_size.y = 182 if _ui.phone else 155
			preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_ui.content.add_child(preview)
		else:
			_label("这台设备上缺少原图。相框暂时用原头像。")
		_label("%d / %d　%s" % [_photo_index + 1, _sim.days.photos.size(), pic.label])
		var turn: HBoxContainer = _ui.bar(_ui.content)
		if _sim.days.photos.size() > 1:
			_button(turn, "上一张", _browse.bind(-1))
		var viewing: bool = details.get(key) == pic.id
		_button(turn, "已选中" if viewing else "放进相框", _sample.bind(key, pic.id), true).disabled = viewing or image == null
		if _sim.days.photos.size() > 1:
			_button(turn, "下一张", _browse.bind(1))
	if details.has(key):
		_line("换回原头像", "伙伴", _sample.bind(key, null))
	_changes()
	_line("回到客厅布置", "返回", _section.bind("布置"))


func _read(action: String, value: int = -1) -> void:
	var reading := _state.reading
	match action:
		"begin":
			_state.section = ""
			if not reading.begin(_sim, value, _ui.game.arcade.TOYS):
				_state.message = "时间停着呢，继续走动后再来坐吧。" if _sim.pace <= 0. else "等座位和伙伴都空下来，再坐到一起吧。"
		"book": reading.open_book(_sim, value)
		"change": reading.change_keepsake(_sim)
		"answer": reading.answer(_sim, value)
		"shelf": reading.shelf(_sim)
		"close": reading.close(_sim)
	_ui.content.get_parent().scroll_vertical = 0
	_ui.rebuild()


func _lounge() -> void:
	if _sim.days.purse.unlocked:
		var friends := _state.reading.companions(_sim)
		var seat := "双人沙发"
		if _state.reading.new_story(_sim):
			seat = "新书 · 第六个听众"
		if not friends.is_empty():
			var who: int = friends[0]
			var hero: String = _sim.HEROES[who]
			_label("%s　「%s」" % [hero, Books.ASK[who]])
			_line("和 %s 读绘本" % hero, "绘本", _read.bind("begin", who), seat, true)
			_line("换个读伴", "伙伴", _section.bind("读伴"), "也可以自己读")
		else:
			_line("自己读绘本", "绘本", _read.bind("begin"), seat, true)
			_line("看看谁有空", "伙伴", _section.bind("读伴"))
	if Furniture.available(_sim):
		if _sim.team(_sim.selected).size() > 1:
			_line("坐下歇歇", "喝茶", _section.bind("落座"))
		else:
			_line("坐下歇歇", "喝茶", _apply.bind("sit"))
		_line("布置客厅", "木屋", _section.bind("布置"), "软装与相框")
	else:
		_label("等伙伴忙完就能布置客厅。")
		_button(_ui.content, "再看看", _section.bind(""))


func _choose_friend() -> void:
	_label("想和谁挨着坐？", true)
	var friends := _state.reading.companions(_sim)
	if friends.is_empty():
		_label("等伙伴和沙发都空下来，就能一起读了。")
		_button(_ui.content, "再看看", _section.bind("读伴"))
	for who: int in friends:
		_line("和 %s 一起读" % _sim.HEROES[who], "伙伴", _read.bind("begin", who))
	_line("自己读绘本", "绘本", _read.bind("begin"))
	_line("回到客厅", "返回", _section.bind(""))


func _shelf(reading: Reading) -> void:
	var from_cabinet := Books.cabinet_book(_sim)
	_label("从矮柜挑一本绘本" if from_cabinet else "在沙发上挑一本绘本", true)
	var mate := reading.partner()
	if mate >= 0:
		_label("%s　「%s」" % [_sim.HEROES[mate], Books.PICK[mate]])
	for index: int in Books.TITLES.size():
		if index == Books.SNOW and not Books.Snow.available(_sim):
			continue
		var place := reading.next_leaf(index)
		var note: String = "接读第 %d 页" % (place + 1) if place > 0 else ("再读一次" if reading.bookmarks.has(index) else "翻开")
		_line("《%s》" % Books.TITLES[index], Books.ICONS[index], _read.bind("book", index), note)
	_line("合上绘本", "返回", _read.bind("close"))


func _leaf(reading: Reading) -> void:
	var pages: Array = Books.PAGES[reading.book]
	var page_data: Array = pages[reading.leaf]
	_label("《%s》　·　第 %d 页" % [Books.TITLES[reading.book], reading.leaf + 1])
	_label(page_data[0], true)
	var snowy := reading.book == Books.SNOW
	var choices: Array = reading.bookmarks.get(reading.book, {}).get("choices", [])
	if snowy:
		var picture := Books.Snow.new()
		picture.show_page(_ui.content, _ui.phone, reading.keepsake, reading.leaf, choices, reading.step == Reading.Step.REPLY)
	var pick := reading.previous_choice()
	var mate := reading.partner()
	if reading.step == Reading.Step.PAGE:
		_label(Books.subject(reading.book, reading.keepsake, mate, _sim.HEROES[mate] if mate >= 0 else ""))
		if snowy:
			_label(Books.Snow.passage(reading.leaf, choices), true)
		else:
			_label(Books.story(page_data[1], reading.keepsake), true)
		if not reading.hint.is_empty():
			_label(reading.hint)
		if pick >= 0:
			_label("上一次，书签停在「%s」。" % page_data[pick + 2][0])
		if snowy:
			var answers := HBoxContainer.new()
			answers.add_theme_constant_override("separation", 10)
			_ui.content.add_child(answers)
			for choice: int in 2:
				var button := _button(answers, page_data[choice + 2][0], _read.bind("answer", choice))
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			for choice: int in 2:
				_button(_ui.content, page_data[choice + 2][0], _read.bind("answer", choice))
		if reading.has_more and snowy:
			_line("换一只雪人", "雪人", _read.bind("change"), reading.keepsake.place)
		elif reading.has_more:
			var train: bool = reading.book == Books.TRAIN
			_line("换个乘客" if train else "换张留影", "礼物" if train else "照片", _read.bind("change"))
		_line("换一本读", "返回", _read.bind("shelf"))
	else:
		_label("「%s」" % page_data[pick + 2][0])
		_label(reading.reply, true)
		if mate >= 0:
			_label("%s　「%s」" % [_sim.HEROES[mate], Books.REPLY[mate][pick]])
		_line("翻到下一页" if reading.leaf + 1 < pages.size() else "再从头读", "绘本", _read.bind("book", reading.book), "", true)
		_line("换一本读", "木屋", _read.bind("shelf"))
		_line("合上绘本", "返回", _read.bind("close"))


func page(ui) -> void:
	_ui = ui
	_sim = ui.game.sim
	_state = _sim.days.furniture
	_actor = _sim.selected
	_revision = _state.revision
	_generation += 1
	if _owner != _state.get_instance_id():
		_owner = _state.get_instance_id()
		selected = 0
		_photo_index = 0
		_photo_side = 0
	var reading := _state.reading
	reading.update(_sim)
	reading.refresh = false
	if reading.active():
		ui.badge.text = "沙发阅读角　·　" + _sim.HEROES[_actor]
		match reading.step:
			Reading.Step.WALK:
				_label("到双人沙发坐好，就可以挑书了。", true)
				if _sim.pace <= 0.:
					_label("时间暂停了，继续走动后就能入座。")
				_line("先不读了", "返回", _read.bind("close"))
			Reading.Step.SHELF: _shelf(reading)
			_: _leaf(reading)
		return
	if _sim.actor().zone == 2 and Furniture.can_style(_sim):
		_fabrics()
		if not _state.message.is_empty():
			_label(_state.message)
		return
	if not Furniture.quiet_room(_sim) or _sim.days.games.active():
		_state.cancel_preview()
		_label("回到一楼客厅，等大家空下来再坐吧。")
		_button(ui.content, "再看看", _section.bind(""))
		return
	if not Furniture.available(_sim) and _state.section not in ["", "读伴"]:
		_state.cancel_preview()
		_state.section = ""
	match _state.section:
		"读伴": _choose_friend()
		"落座":
			_line("自己坐下", "喝茶", _apply.bind("sit"))
			_line("一起坐下", "伙伴", _apply.bind("team"))
			_line("回到客厅", "返回", _section.bind(""))
		"布置": _furnishings()
		"摆放": _placement(ui)
		"布艺": _fabrics()
		"换照片": _prints()
		_: _lounge()
	if not _state.message.is_empty():
		_label(_state.message)
