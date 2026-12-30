extends RefCounted
## 冬日日历只翻阅游戏日期，点灯、补过和重温都在同一张纸上完成。
const Calendar := preload("res://snow_street/family_calendar.gd")
const Travel := preload("res://snow_street/travel_post.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const PAGE := "冬日日历"
const WEEK := ["一", "二", "三", "四", "五", "六", "日"]
const DOTS := ["398576", "c67b41", "9671a5", "487cae", "c14a48", "4778b3"]
var _ui
var _sim
var _book: Calendar
var _owner := -1
var _today := 0
var _chosen := 0
var _show_lights := false
var _show_day := false
var _more := false
var _message := ""
var _played: Array = []
var _clock: Label
var _minute := -1
var _revision := 0
var _reader := -1


class MonthGrid extends Control:
	var start := 0
	var first := 0
	var chosen := 0
	var today := 0
	var days: Array = []
	var select_day: Callable
	var cell_height := 50.0
	var header := 30.0
	var font_size := 18
	var cursor := -1
	var pressed := -1
	var touch := -1
	var origin := Vector2.ZERO

	func _rect(index: int) -> Rect2:
		var step := size.x / 7.0
		var cell := index + start
		return Rect2(cell % 7 * step, header + cell / 7 * cell_height, step, cell_height)

	func _index(pos: Vector2) -> int:
		if pos.x < 0.0 or pos.x >= size.x or pos.y < header or pos.y >= size.y:
			return -1
		var index := floori((pos.y - header) / cell_height) * 7 + floori(pos.x / size.x * 7.0) - start
		return index if index in range(days.size()) else -1

	func _draw() -> void:
		var font := get_theme_font("font")
		var step := size.x / 7.0
		for i in WEEK.size():
			var tint := Color("a85e47" if i >= 5 else "4b7164")
			draw_string(font, Vector2(i * step, header * 0.73), WEEK[i], HORIZONTAL_ALIGNMENT_CENTER, step, font_size - 2, tint)
		for i in days.size():
			var rect := _rect(i)
			var key := first + i
			var selected := key == chosen
			var ink := Color("fff8e7" if selected else ("b64c42" if key == today else "3c514a"))
			if selected:
				draw_circle(rect.get_center(), minf(step, cell_height) * 0.45, Color("356e61"), true, -1.0, true)
			elif key == today or (has_focus() and cursor == i):
				draw_arc(rect.get_center(), minf(step, cell_height) * 0.44, 0.0, TAU, 36, Color("bb8552"), 1.5, true)
			var baseline := rect.position.y + cell_height * 0.48 + font.get_ascent(font_size) * 0.35
			draw_string(font, Vector2(rect.position.x, baseline), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, step, font_size, ink)
			var flags: Array = days[i]
			var left := rect.get_center().x - (flags.count(true) - 1) * 4.5
			for n in flags.size():
				if flags[n]:
					var color := Color(DOTS[n]).lightened(0.45 if selected else 0.0)
					draw_circle(Vector2(left, rect.end.y - 8.0), 3.0, color, true, -1.0, true)
					left += 9.0

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed and touch < 0:
				touch = event.index
				origin = event.position
				pressed = _index(origin)
			elif not event.pressed and event.index == touch:
				touch = -1
				var index := _index(event.position)
				var tapped: bool = not event.canceled and index >= 0 and index == pressed and origin.distance_to(event.position) < 12.0
				pressed = -1
				if tapped:
					accept_event()
					select_day.call(first + index)
		elif event is InputEventScreenDrag and event.index == touch:
			if origin.distance_to(event.position) >= 12.0:
				pressed = -1
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and touch < 0:
			var index := _index(event.position)
			if event.pressed:
				pressed = index
			elif index >= 0 and index == pressed:
				pressed = -1
				accept_event()
				select_day.call(first + index)
			else:
				pressed = -1
		elif event is InputEventKey and event.pressed:
			var offset := 0
			match event.keycode:
				KEY_LEFT: offset = -1
				KEY_RIGHT: offset = 1
				KEY_UP: offset = -7
				KEY_DOWN: offset = 7
				KEY_ENTER, KEY_SPACE:
					accept_event()
					select_day.call(first + cursor)
					return
				_: return
			cursor = clampi(cursor + offset, 0, days.size() - 1)
			accept_event()
			queue_redraw()


class Garland extends Control:
	var colors: Array = []

	func _draw() -> void:
		var radius := minf(size.x / 13.0, size.y * 0.29)
		var previous := Vector2.ZERO
		for i in range(5):
			var center := Vector2(size.x * (i + 1) / 6.0, size.y * 0.42 + radius * sin(i * PI / 4.0) * 0.58)
			if i > 0:
				draw_line(previous, center, Color("8c734b"), 2.0, true)
			previous = center
			var points := PackedVector2Array()
			for n in range(10):
				var r := radius if n % 2 == 0 else radius * 0.49
				points.append(center + Vector2.UP.rotated(n * PI / 5.0) * r)
			var color := Color(Calendar.COLORS[colors[i]]) if i < colors.size() else Color("e6dac7")
			draw_colored_polygon(points, color)
			points.append(points[0])
			draw_polyline(points, Color("b69362"), 1.5, true)
			if i < colors.size():
				draw_circle(center, radius * 0.18, Color("fff2bf"), true, -1.0, true)


func _text(words: String, color := "345c51", size := 16) -> Label:
	var label: Label = _ui.label(_ui.content, words, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func refresh_clock() -> void:
	if not is_instance_valid(_clock):
		return
	var closing := Calendar.Market.HOURS[1] * 60
	var crossed: bool = _minute >= 0 and (_minute < closing) != (_sim.minutes < closing)
	if not _current(_revision) or (_show_day and crossed):
		# 跟随今天翻页，已翻到别的日子则保留所选日期。
		_clock = null
		_ui.rebuild.call_deferred()
		return
	if _minute == int(_sim.minutes):
		return
	_minute = int(_sim.minutes)
	var sky := Calendar.weather(_sim)
	_clock.text = "今天 %s  ·  %s  ·  %d 分钟后%s" % [_sim.clock_text(), sky.label, sky.minutes, sky.next]


func _row() -> HBoxContainer:
	return _ui.bar(_ui.content)


func _current(version: int) -> bool:
	return version == _revision and _ui.page == PAGE and _book == _ui.game.sim.days.calendar \
			and _today == Diary.day(_sim) and _reader == _sim.selected


func _dispatch(version: int, action: Callable) -> void:
	if _current(version):
		action.call()


func _button(parent: Node, words: String, action: Callable, active := false) -> Button:
	return _ui.button(parent, words, _dispatch.bind(_revision, action), active, 16)


func _select_day(key: int, version: int) -> void:
	if _current(version):
		_pick(key)


func _pick(key: int, show_day := true) -> void:
	_chosen = key
	_show_day = show_day
	_more = false
	_show_lights = false
	_played.clear()
	_message = ""
	_ui.rebuild()


func _open_diary() -> void:
	_ui.show_page("家庭日记")
	_ui.family_pages.key = _chosen
	_ui.rebuild()


func _month() -> void:
	var row := _row()
	var before := Calendar.shift_month(_chosen, -1)
	var after := Calendar.shift_month(_chosen, 1)
	_button(row, "‹ 上月", _pick.bind(before, false)).disabled = before == _chosen
	_button(row, "今天", _pick.bind(_today), _chosen == _today)
	_button(row, "下月 ›", _pick.bind(after, false)).disabled = after == _chosen
	var grid := MonthGrid.new()
	grid.name = "Month"
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.focus_mode = Control.FOCUS_ALL
	grid.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	grid.cell_height = 64.0 if _ui.phone else 49.0
	grid.font_size = 24 if _ui.phone else 18
	grid.add_theme_font_override("font", _ui.regular)
	var first := _chosen / 100 * 100 + 1
	var start := Calendar.weekday(first)
	var total := Calendar.month_length(_chosen / 10000, _chosen / 100 % 100)
	grid.first = first
	grid.start = start
	grid.chosen = _chosen
	grid.today = _today
	grid.cursor = _chosen - first
	grid.select_day = _select_day.bind(_revision)
	grid.custom_minimum_size.y = grid.header + ceili((start + total) / 7.0) * grid.cell_height
	for number in range(1, total + 1):
		var key := first + number - 1
		var info := _book.day_info(_sim, key)
		grid.days.append([info.diary, not info.letters.is_empty(), not info.appointments.is_empty(),
				info.market, info.festival != 0 or Calendar.EVENT in info.joined, Travel.wednesday(key)])
	_ui.content.add_child(grid)
	var legend := _row()
	for i in DOTS.size():
		var title: Label = _ui.label(legend, "●" + ["日记", "信件", "约定", "集市", "节日", "旅商"][i], 14, DOTS[i])
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text("点日期查看当天的安排和回忆。")


func _begin() -> void:
	if _book.begin(_sim, _chosen):
		_show_lights = true
		_played.clear()
		_message = ""
	else:
		_message = _book.error
	_ui.rebuild()


func _light(index: int) -> void:
	var colors: Array = _book.pending.get("colors", []).duplicate()
	if not _book.light(_sim, index):
		_message = _book.error
	else:
		_message = ""
		if _book.pending.is_empty():
			colors.append(index)
			_played = colors
			_show_lights = false
	_ui.rebuild()


func _leave() -> void:
	_book.cancel()
	_show_lights = false
	_message = ""
	_ui.rebuild()


func _to_room() -> void:
	if _sim.meeting or _sim.story > 0.0:
		_message = "等大家忙完，再去客厅吧。"
		_ui.rebuild()
	elif not _sim.has_route(_sim.team(_sim.selected)):
		_ui.travel("客厅")
	elif _sim.visit("客厅", true):
		_ui.show_page("")
		_sim.say("去客厅已排在本队待办末尾。")
	else:
		_message = _sim.message
		_ui.rebuild()


func _stars(colors: Array) -> void:
	var stars := Garland.new()
	stars.colors = colors
	stars.custom_minimum_size.y = 112.0 if _ui.phone else 84.0
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.content.add_child(stars)


func _celebrate(event: int) -> void:
	var year := event / 10000 + 1
	_text("%d 年 · 新年星灯" % year, "a14d40", 19)
	if event > _today:
		_text("跨年夜和元旦，五只在客厅一起点亮星灯。错过了也可以补过。")
		return
	if _show_lights and _book.pending.get("event", 0) == event:
		var colors: Array = _book.pending.colors
		_stars(colors)
		_text("轮到 %s 了。选一颗星的颜色。" % _sim.HEROES[colors.size()])
		var row := _row()
		for i in Calendar.LIGHTS.size():
			if i == 3:
				row = _row()
			var b := _button(row, Calendar.LIGHTS[i], _light.bind(i))
			var swatch := StyleBoxFlat.new()
			swatch.bg_color = Color(Calendar.COLORS[i])
			swatch.set_corner_radius_all(8)
			b.add_theme_stylebox_override("normal", swatch)
			b.add_theme_color_override("font_color", Color("fff9ee" if i != 2 else "593724"))
		_button(_ui.content, "取消这次点灯", _leave)
		return
	var record: Dictionary = _book.records.get(event, {})
	if not _played.is_empty():
		_stars(_played)
		_text("五颗星都亮了。新年快乐！")
	elif not record.is_empty():
		_stars(record.colors)
	if not record.is_empty():
		_text("第一次点亮 · " + Diary.calendar(record.day) + "  %02d:%02d" % [record.time / 60, record.time % 60])
	if _book.pending.get("event", 0) == event:
		_button(_ui.content, "接着点灯", _begin, true)
	elif not _book.pending.is_empty():
		_button(_ui.content, "回到没点完的星灯", _pick.bind(_book.pending.event), true)
	else:
		var action := "重温点灯" if not record.is_empty() else ("一起点灯" if _today <= Calendar.next_day(event) else "补过跨年")
		_button(_ui.content, action, _begin, true)
	if not Calendar.ready(_sim):
		_text("等五只都在客厅、手头的事做完了再点灯。")
		if _sim.actor().zone != 1 or _sim.actor().p.distance_to(Vector2(5.6, 5.2)) > 3.8:
			_button(_ui.content, "去客厅", _to_room)


func _details() -> void:
	var info := _book.day_info(_sim, _chosen)
	_button(_ui.content, "‹ 返回月历", _pick.bind(_chosen, false))
	_text(Diary.calendar(_chosen) + "  ·  周" + WEEK[Calendar.weekday(_chosen)], "285c52", 19)
	if info.festival != 0:
		_celebrate(info.festival)
	elif info.diary:
		_button(_ui.content, "翻这一天的家庭日记", _open_diary, true)
	if not info.joined.is_empty():
		_text("参加过  " + "、".join(info.joined))
	if not info.letters.is_empty():
		_text("%d 封信件或包裹%s" % [info.letters.size(), "在路上" if _chosen > _today else "送到玄关"])
	for item: String in info.appointments:
		_text(item, "765682")
	if info.market:
		_text("周末集市  ·  09:00～17:00", "487cae")
		if _chosen <= _today:
			var next: int = _sim.days.market.next_session(_sim)
			if next > _chosen:
				_button(_ui.content, "下次集市  ·  " + Diary.calendar(next), _pick.bind(next))
	var visit := Travel.wednesday(_chosen)
	if visit:
		_text("旅行商人  ·  玄关信袋，带上一格便当", "476e99")
		if _chosen == _today and _sim.days.purse.unlocked:
			_button(_ui.content, "看旅行邮戳册", _ui.mail_menu.open_route.bind(_ui))
		elif _chosen < _today:
			var next := Travel.next_visit(_today)
			if next > 0:
				_button(_ui.content, "下次来访  ·  " + Diary.calendar(next), _pick.bind(next))
	var mail: bool = not info.letters.is_empty() and _chosen <= _today
	var market: bool = info.market and _chosen == _today
	var past_event: bool = info.festival == 0 and _chosen == _today and _today >= 20261231
	var diary: bool = info.diary and info.festival != 0
	if not info.diary and info.letters.is_empty() and info.appointments.is_empty() and not info.market and not visit and info.festival == 0:
		_text("这一天还没有安排。" if _chosen >= _today else "这一天没有留下记录。")
	if not (mail or market or past_event or diary):
		return
	_button(_ui.content, "收起更多" if _more else "更多", func(): _more = not _more; _ui.rebuild())
	if not _more:
		return
	if diary:
		_button(_ui.content, "翻这一天的家庭日记", _open_diary)
	if mail:
		_button(_ui.content, "看家门信箱", _ui.show_page.bind("家门信箱"))
	if market:
		_button(_ui.content, "看周末集市", _ui.show_page.bind("周末集市"))
	if past_event:
		var past := _today / 10000 * 10000 + 1231
		if past > _today:
			past -= 10000
		_button(_ui.content, "上一次跨年", _pick.bind(past))


func page(ui) -> void:
	_revision += 1
	_ui = ui
	_sim = ui.game.sim
	_reader = _sim.selected
	_book = _sim.days.calendar
	var now := Diary.day(_sim)
	if _book.get_instance_id() != _owner or _chosen == 0 or (_chosen == _today and now != _today):
		_owner = _book.get_instance_id()
		_chosen = now
		_show_lights = false
		_show_day = false
		_more = false
		_played.clear()
		_message = ""
	_today = now
	ui.dress_page("346352")
	ui.badge.text = "%d 年 %d 月  ·  冬日日历" % [_chosen / 10000, _chosen / 100 % 100]
	_clock = _text("")
	_minute = -1
	refresh_clock()
	if _message != "":
		_text(_message, "a64a3b")
	if _show_lights and not _book.pending.is_empty():
		_celebrate(_book.pending.event)
		_button(_ui.content, "回到日历", _pick.bind(_chosen))
		return
	if _show_day:
		_details()
	else:
		_month()
