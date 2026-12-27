extends SceneTree
## 只使用独立生活对象和内存中的日记。游戏日期由测试逐次设定，不读取系统日期。
const Calendar := preload("res://snow_street/family_calendar.gd")
const Menu := preload("res://snow_street/family_calendar_menu.gd")
const Life := preload("res://snow_street/life_state.gd")
const Pages := preload("res://snow_street/family_pages.gd")
const Diary := preload("res://snow_street/family_diary.gd")


class CalendarDays:
	var calendar := Calendar.new()
	var diary := Diary.new()
	var mail := Life.Days.Mail.new()
	var habits := Life.Days.Habits.new()
	var bonds := Life.Days.Bonds.new()
	var night := Life.Days.Visits.new()
	var duet := Life.Days.Duet.new()
	var tale := Life.Days.Tale.new()
	var purse := Life.Days.Purse.new()
	var wave := 0

	static func snow_card(minutes: float) -> int:
		return Life.Days.snow_card(minutes)


class Session:
	const HEROES := Life.HEROES
	const Plan := Life.Plan
	var live := Life.new([])
	var days := CalendarDays.new()
	var dirt := false
	var year := 2026
	var month := 12
	var date := 31
	var minutes := 1439.5
	var pace := 1.0
	var story := 0.0
	var meeting := false
	var selected := 0
	var people: Array
	var time := 0.0
	var notes: Array = []

	func _init() -> void:
		days.tale.key = "end"
		days.purse.unlock()
		people = live.people
		for i in range(5):
			people[i].zone = 1
			people[i].p = Life.PARTY[i]

	func note(text: String) -> void:
		notes.append(text)

	func say(text: String) -> void:
		notes.append(text)

	func clock_text() -> String:
		return "%02d:%02d" % [int(minutes) / 60, int(minutes) % 60]

	func actor() -> Dictionary:
		return people[selected]


class TestPage:
	var game: Dictionary
	var phone := false
	var regular := preload("res://snow_street/diary/ChillRoundF.res")
	var badge := Label.new()
	var scroll := ScrollContainer.new()
	var content := VBoxContainer.new()
	var menu := Menu.new()
	var family_pages := Pages.new()
	var page := Menu.PAGE

	func _init(sim: Session) -> void:
		game = {"sim": sim}
		scroll.add_child(content)

	func dress_page(_color: String) -> void:
		pass

	func bar(parent: Node) -> HBoxContainer:
		var line := HBoxContainer.new()
		parent.add_child(line)
		return line

	func label(parent: Node, text: String, _size: int, _color: String) -> Label:
		var l := Label.new()
		l.text = text
		parent.add_child(l)
		return l

	func button(parent: Node, text: String, action: Callable, _active: bool, _size: int) -> Button:
		var b := Button.new()
		b.text = text
		b.pressed.connect(action)
		parent.add_child(b)
		return b

	func show_page(name: String) -> void:
		page = name
		if name == "家庭日记":
			family_pages.reset()
		rebuild()

	func rebuild() -> void:
		for child: Node in content.get_children():
			content.remove_child(child)
			child.queue_free()
		if page == Menu.PAGE:
			menu.page(self)

	func press(name: String) -> bool:
		for b: Button in content.find_children("*", "Button", true, false):
			if not b.disabled and (b.name == name or b.text == name):
				b.pressed.emit()
				return true
		return false


var checks := 0
var errors := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func check_months() -> void:
	check(Calendar.month_length(2028, 2) == 29 and Calendar.month_length(2100, 2) == 28, "闰年与世纪年")
	check(Calendar.shift_month(20260131, -1) == 20260131 and Calendar.shift_month(99991231, 1) == 99991231, "年份上下界")
	check(Calendar.shift_month(20271231, 1) == 20280131 and Calendar.shift_month(20280131, 1) == 20280229, "跨年和月底")
	check(Calendar.next_day(20261231) == 20270101 and Calendar.next_day(20280229) == 20280301, "次日")
	check(Calendar.festival(20270101) == 20261231 and Calendar.festival(20261225) == 0, "跨年共用一串灯")
	for year in range(2026, 2032):
		for month in range(1, 13):
			for n in range(1, Calendar.month_length(year, month) + 1):
				var key := year * 10000 + month * 100 + n
				var stamp := Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": n})
				var date := Time.get_date_dict_from_unix_time(stamp)
				check(Calendar.weekday(key) == posmod(date.weekday - 1, 7), "星期 %d" % key)
				var tomorrow := Time.get_date_dict_from_unix_time(stamp + 86400)
				var expected: int = tomorrow.year * 10000 + tomorrow.month * 100 + tomorrow.day
				check(Calendar.next_day(key) == expected, "次日 %d" % key)


func check_clock(sim: Session) -> void:
	var calendar: Calendar = sim.days.calendar
	for minute in [0.0, 14.9, 15.0, 359.5, 360.0, 374.9, 375.0, 1139.0, 1140.0, 1439.5]:
		sim.minutes = minute
		var sky := Calendar.weather(sim)
		check(sky.card == sim.live.days.snow_card(minute) and sky.heavy == (sky.card % 2 == 1)
				and sky.night == (sky.card >= 2), "天气 %s" % minute)
		check(sky.minutes in range(1, 16), "雪势预告")
	check(Calendar.weather(sim).next == "夜间小雪", "午夜切换")
	calendar.update(sim, 0.1)
	var wave: int = sim.days.wave
	sim.pace = 0.0
	calendar.update(sim, 1.0)
	check(sim.days.wave == wave and sim.minutes == 1439.5, "暂停")
	sim.pace = 4.0
	sim.minutes = 600.0
	calendar.update(sim, 0.1)
	check(sim.days.wave == wave + 1 and sim.date == 31 and sim.minutes == 600.0, "调时与调速")
	sim.year = 2027
	sim.month = 1
	sim.date = 1
	sim.minutes = 0.0
	calendar.update(sim, 0.1)
	check(sim.days.wave == wave + 2 and calendar.records.is_empty(), "跨日不自动庆祝")


func check_calendar(sim: Session) -> void:
	var book: Calendar = sim.days.calendar
	var eve := sim.live.days.eve.save()
	sim.days.diary.record(sim, "合奏", [3, 4], "完成了合奏约定。")
	sim.days.mail.letters.append({"id": 55, "date": 20261231})
	var day := book.day_info(sim, 20261231)
	check(day.diary and day.joined == ["合奏"] and day.appointments.size() == 1, "日记、活动和约定")
	check(book.day_info(sim, 20270101).letters.has(55), "信件在次日送达")
	check(book.day_info(sim, 20270102).market and book.day_info(sim, 20270103).market, "周末集市")
	check(not book.day_info(sim, 20270104).market, "工作日")
	check(not book.begin(sim, 20271231), "未来节日")
	sim.people[2].busy = "睡觉"
	check(not book.begin(sim, 20261231), "睡觉不打断")
	sim.people[2].busy = ""
	sim.people[4].zone = 0
	check(not book.begin(sim, 20261231), "分队未到齐")
	sim.people[4].zone = 1
	check(book.begin(sim, 20261231) and book.light(sim, 0) and book.light(sim, 3), "前两颗星")
	check(not book.light(sim, 5) and book.pending.colors == [0, 3], "非法颜色")
	var cfg := ConfigFile.new()
	cfg.set_value("life", "calendar", book.save())
	var restored := ConfigFile.new()
	check(restored.parse(cfg.encode_to_text()) == OK, "文本存档")
	var copy := Calendar.new()
	check(copy.restore(restored.get_value("life", "calendar")) and copy.pending.colors == [0, 3], "点灯中途读档")
	sim.year = 2027
	sim.month = 1
	sim.date = 1
	sim.minutes = 2.0
	check(copy.light(sim, 1) and copy.light(sim, 4) and copy.light(sim, 2), "跨日接着点灯")
	check(copy.records[20261231].day == 20270101 and copy.records[20261231].colors == [0, 3, 1, 4, 2], "纪念灯串")
	check(sim.days.diary.pages[20270101].lines[0].who == Calendar.PEOPLE, "五只入日记")
	var before := copy.save()
	var diary: Dictionary = sim.days.diary.save()
	check(copy.begin(sim, 20270101), "重温")
	for i in range(5):
		check(copy.light(sim, 4), "重温点灯")
	check(before == copy.save() and diary == sim.days.diary.save() and eve == sim.live.days.eve.save(), "重温保留原纪念与圣诞历史")
	var broken := before.duplicate(true)
	broken.records[20261231].colors[2] = -1
	check(not copy.restore(broken) and copy.save() == before, "错误颜色原子拒绝")
	broken = before.duplicate(true)
	broken.records[20261231].day = 20261225
	check(not copy.restore(broken) and copy.save() == before, "拒绝提前庆祝")
	check(copy.restore({}) and copy.records.is_empty(), "旧档")
	sim.date = 7
	check(copy.begin(sim, 20261231), "错过后补过")
	for i in range(5):
		check(copy.light(sim, i), "补过点灯")
	check(copy.records[20261231].day == 20270107 and copy.day_info(sim, 20270107).joined.has(Calendar.EVENT), "补过记在实际日期")


func check_life_clock() -> void:
	var sim := Life.new([])
	var book := Calendar.new()
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.date = 31
	sim.minutes = 1439.95
	sim.pace = 0.0
	sim.update(1.0, Vector2.ZERO, true)
	check(Diary.day(sim) == 20261231 and sim.minutes == 1439.95, "生活时钟暂停")
	sim.pace = 2.0
	sim.update(0.04, Vector2.ZERO, true)
	book.update(sim, 0.08)
	check(Diary.day(sim) == 20270101 and absf(sim.minutes - 0.03) < 0.00001, "加速自然跨年")
	check(book.records.is_empty() and Calendar.weather(sim).label == "夜间小雪", "跨年无自动纪念")
	sim.minutes = 1439.95
	for i in range(5):
		sim.people[i].zone = 2
		sim.people[i].p = Vector2(3.0 + 1.5 * i, 4.98)
	sim.sleep_together()
	for i in range(5):
		sim.people[i].busy = "等伙伴上床"
	sim.settle_beds()
	check(sim.people.all(func(person): return person.busy == "睡觉"), "五只都已入睡")
	sim.update(0.04, Vector2.ZERO, true)
	book.update(sim, 0.08)
	check(Diary.day(sim) == 20270102 and sim.people.all(func(person): return person.busy == "睡觉"), "睡眠跨日")
	check(not book.begin(sim, 20261231) and book.records.is_empty(), "睡眠不触发庆祝")
	sim.minutes = 8.0 * 60.0
	book.update(sim, 0.1)
	check(Diary.day(sim) == 20270102 and Calendar.weather(sim).label == "日间小雪", "调时只更新当日天气")


func check_page(phone: bool) -> void:
	var sim := Session.new()
	var ui := TestPage.new(sim)
	ui.phone = phone
	ui.rebuild()
	var grid := ui.content.get_node("Month") as Menu.MonthGrid
	grid.size = Vector2(630 if phone else 455, grid.custom_minimum_size.y)
	check(grid.days.size() == 31 and grid.start == 1, "十二月格数")
	for i in grid.days.size():
		check(grid._index(grid._rect(i).get_center()) == i, "日期点击区 %d" % i)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_LEFT
	grid._gui_input(key)
	check(grid.cursor == 29, "键盘移动日期")
	key.keycode = KEY_ENTER
	grid._gui_input(key)
	check(ui.press("‹ 返回月历"), "键盘选日后返回")
	check(ui.press("下月 ›") and ui.badge.text.contains("2027 年 1 月"), "翻到下一年")
	check(ui.press("‹ 上月"), "翻回十二月")
	grid = ui.content.get_node("Month") as Menu.MonthGrid
	grid.size = Vector2(630 if phone else 455, grid.custom_minimum_size.y)
	if phone:
		var touch := InputEventScreenTouch.new()
		touch.position = grid._rect(30).get_center()
		touch.pressed = true
		grid._gui_input(touch)
		var drag := InputEventScreenDrag.new()
		drag.position = touch.position + Vector2(0, 20)
		grid._gui_input(drag)
		touch.pressed = false
		grid._gui_input(touch)
		check(ui.content.has_node("Month"), "滑动不误选")
		touch.pressed = true
		grid._gui_input(touch)
		touch.pressed = false
		grid._gui_input(touch)
	else:
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.position = grid._rect(30).get_center()
		tap.pressed = true
		grid._gui_input(tap)
		tap.pressed = false
		grid._gui_input(tap)
	check(ui.press("一起点灯"), "从日历进入跨年")
	for color: String in Calendar.LIGHTS:
		check(ui.press(color), "星灯颜色 " + color)
	check(ui.press("重温点灯") and ui.press("回到日历"), "重温和返回")
	check(not ui.press("翻这一天的家庭日记") and ui.press("更多"), "次级入口折叠")
	check(ui.press("翻这一天的家庭日记") and ui.family_pages.key == 20261231, "打开对应日期日记")
	ui.scroll.free()
	ui.badge.free()


func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify").replace("\\", "/").simplify_path().to_lower().trim_suffix("/")
	var data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not data.begins_with(base + "/"):
		printerr("仅允许隔离的后台静音运行")
		quit(2)
		return
	print("ENV ", Engine.get_version_info().string, " ", DisplayServer.get_name(), " ", AudioServer.get_driver_name())
	check_months()
	check_clock(Session.new())
	check_calendar(Session.new())
	check_life_clock()
	check_page(false)
	check_page(true)
	print("FAMILY_CALENDAR checks=", checks, " failed=", errors)
	quit(1 if errors else 0)
