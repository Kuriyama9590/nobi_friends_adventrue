extends RefCounted
## 日期和天气由生活时钟提供。只保存跨年灯串和未完成的点灯进度。
const Diary := preload("res://snow_street/family_diary.gd")
const Choices := preload("res://snow_street/friend_habits_choices.gd")
const Market := preload("res://snow_street/weekend_market.gd")
const LIGHTS := ["莓红", "冰蓝", "蜂蜜", "紫藤", "松绿"]
const COLORS := ["cf5655", "689ccc", "e7a03f", "a675c1", "58a17a"]
const FIRST_YEAR := 2026
const LAST_YEAR := 9999
const PEOPLE := [0, 1, 2, 3, 4]
const EVENT := "新年星灯"
const APPOINTMENTS := ["生活邀约", "共同回忆", "冬日邀约"]

var records: Dictionary = {}
var pending: Dictionary = {}
var error := ""
var _day := 0
var _card := -1


static func month_length(year: int, month: int) -> int:
	if year < FIRST_YEAR or year > LAST_YEAR or month < 1 or month > 12:
		return 0
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	return [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]


static func shift_month(key: int, offset: int) -> int:
	if not Diary._date_ok(key):
		return 0
	var index := clampi((key / 10000 - FIRST_YEAR) * 12 + key / 100 % 100 - 1 + offset,
			0, (LAST_YEAR - FIRST_YEAR + 1) * 12 - 1)
	var year := FIRST_YEAR + index / 12
	var month := index % 12 + 1
	return year * 10000 + month * 100 + mini(key % 100, month_length(year, month))


static func weekday(key: int) -> int:
	# 与集市共用游戏日期换算。周一排在最左边，周日排在最右边。
	return posmod(floori(Market._stamp(key) / 86400.0) + 3, 7)


static func next_day(key: int) -> int:
	if key == 99991231:
		return 0
	if key % 100 < month_length(key / 10000, key / 100 % 100):
		return key + 1
	return shift_month(key, 1) / 100 * 100 + 1


static func festival(key: int) -> int:
	if not Diary._date_ok(key):
		return 0
	if key % 10000 == 1231:
		return key
	if key % 10000 == 101 and key / 10000 > FIRST_YEAR:
		return (key / 10000 - 1) * 10000 + 1231
	return 0


static func weather(sim) -> Dictionary:
	var card: int = sim.days.snow_card(sim.minutes)
	var remaining := 15.0 - fmod(sim.minutes, 15.0)
	var next: int = sim.days.snow_card(fmod(sim.minutes + remaining, 1440.0))
	return {"card": card, "night": card >= 2, "heavy": card % 2 == 1, "label": Choices.WEATHER[card],
			"next": Choices.WEATHER[next], "minutes": ceili(remaining)}


func update(sim, dt: float) -> void:
	if dt <= 0.0 or sim.pace <= 0.0:
		return
	var today := Diary.day(sim)
	var card: int = sim.days.snow_card(sim.minutes)
	if today != _day or card != _card:
		# 首次取样、开场演出和旧的独立试玩只看天气，不产生一天的生活变更。
		var changed := _day != 0
		_day = today
		_card = card
		if changed and sim.days.purse.unlocked:
			sim.days.wave += 1


func _appointments(sim, key: int, lines: Array) -> Array:
	var result := []
	var days = sim.days
	var hosted_tea := false
	for line: Dictionary in lines:
		if line.kind in APPOINTMENTS or (line.kind == "合奏" and line.detail.contains("约定")):
			result.append(line.detail)
		elif line.kind == "邻里" and line.detail.begins_with("在家招待青岚茶行的店员"):
			result.append(line.detail)
			hosted_tea = true
	# 茶行按从 Unix 纪元起算的整天存档，月历使用 YYYYMMDD。
	if "tea" in days and days.tea != null:
		var tea = days.tea
		var day_number := floori(Market._stamp(key) / 86400.0)
		if tea.appointment.get("day", -1) == day_number:
			result.append("%s 约好在家喝茶，青岚茶行的店员来访。%s" % [
				sim.HEROES[tea.appointment.host], tea.when()])
		elif tea.hosted == day_number and not hosted_tea:
			result.append("已在家招待青岚茶行的店员，一起喝了茶。")
	for reply: Dictionary in days.bonds.replies:
		if reply.date == key and reply.answer == "accept":
			var description := "%s 和 %s 约好重温共同回忆。" % [sim.HEROES[reply.lead], sim.HEROES[reply.mate]]
			if description not in result:
				result.append(description)
	if days.habits.invite.get("day", 0) == key:
		var invite: Dictionary = days.habits.invite
		var spec := Choices.activity(invite.lead, invite.index, true)
		result.append("%s 和 %s 约好去%s。" % [sim.HEROES[invite.lead], sim.HEROES[invite.mate], spec[0]])
	if days.bonds.invite.get("date", 0) == key:
		var pair: Dictionary = days.bonds.invite
		result.append("%s 和 %s 想重温共同回忆。" % [sim.HEROES[pair.lead], sim.HEROES[pair.mate]])
	if days.duet.state in ["invited", "later", "answered"] and days.duet.day == key:
		var duet := "Banban 和 Yesbi 的合奏约定。"
		if duet not in result:
			result.append(duet)
	if key == Diary.day(sim) and days.night.active >= 0:
		var card: Array = days.night.card()
		result.append("%s 和 %s 约好去%s。" % [sim.HEROES[card[0]], sim.HEROES[card[1]], card[2]])
	return result


## 现有信件的 date 是寄出日，次日到玄关。日记、约定和摊位始终读取当前账本。
func day_info(sim, key: int) -> Dictionary:
	if not Diary._date_ok(key):
		return {}
	var days = sim.days
	var page: Dictionary = days.diary.pages.get(key, {})
	var lines: Array = page.get("lines", [])
	var letters := []
	for letter: Dictionary in days.mail.letters:
		if next_day(letter.date) == key:
			letters.append(letter.id)
	var joined := []
	for line: Dictionary in lines:
		if line.kind not in joined:
			joined.append(line.kind)
	for event: int in records:
		if records[event].day == key and EVENT not in joined:
			joined.append(EVENT)
	return {"day": key, "diary": not page.is_empty(), "letters": letters,
			"appointments": _appointments(sim, key, lines), "joined": joined,
			"market": weekday(key) >= 5, "festival": festival(key)}


static func ready(sim) -> bool:
	if not sim.days.purse.unlocked or sim.days.tale.active() or sim.story > 0.0 or sim.meeting:
		return false
	if sim.days.night.active >= 0 or sim.days.night.ending or sim.days.duet.action != "" or not sim.days.bonds.action.is_empty():
		return false
	if sim.people.size() != PEOPLE.size():
		return false
	var room: Array = sim.Plan.PLACES["客厅"]
	for person: Dictionary in sim.people:
		if person.zone != room[0] or person.stair >= 0.0 or person.busy != "" or not person.tasks.is_empty():
			return false
		if person.p.distance_to(Vector2(room[1], room[2])) > 3.8:
			return false
	return true


func _fail(message: String) -> bool:
	error = message
	return false


func begin(sim, key: int) -> bool:
	var event := festival(key)
	if event == 0 or event > Diary.day(sim):
		return _fail("到了跨年这一天，就能一起点灯。")
	if not ready(sim):
		return _fail("等五只都在客厅、手头的事做完了再点灯吧。")
	if not pending.is_empty() and pending.event != event:
		return _fail("还有一串星灯没点完，先接着点或收起它吧。")
	if pending.is_empty():
		pending = {"event": event, "colors": []}
	error = ""
	return true


func cancel() -> void:
	pending.clear()
	error = ""


## 按五小只的顺序点灯。重温只播放本次选择，首次纪念和原日记保留。
func light(sim, color: int) -> bool:
	if pending.is_empty() or color not in range(COLORS.size()):
		return _fail("请先选一串星灯和颜色。")
	if not ready(sim) or pending.event > Diary.day(sim):
		return _fail("等大家回到客厅再继续吧。")
	pending.colors.append(color)
	error = ""
	if pending.colors.size() < PEOPLE.size():
		return true
	var event: int = pending.event
	var today := Diary.day(sim)
	if not records.has(event):
		records[event] = {"day": today, "time": int(sim.minutes), "colors": pending.colors.duplicate()}
		var line := "五只一起点亮了 %d 年的新年星灯。" % (event / 10000 + 1)
		sim.days.diary.record(sim, EVENT, PEOPLE, line)
		sim.note(line)
	else:
		sim.say("五颗星又亮起来了！")
	pending.clear()
	return true


func save() -> Dictionary:
	return {"version": 1, "records": records.duplicate(true), "pending": pending.duplicate(true)}


static func _colors_ok(colors: Variant, complete: bool) -> bool:
	if not colors is Array or (colors.size() != 5 if complete else colors.size() >= 5):
		return false
	for color in colors:
		if not color is int or color not in range(COLORS.size()):
			return false
	return true


func restore(data: Dictionary) -> bool:
	if data.is_empty():
		data = {"version": 1, "records": {}, "pending": {}}
	if data.size() != 3 or not is_same(data.get("version"), 1) or not data.get("records") is Dictionary or not data.get("pending") is Dictionary:
		return false
	for event in data.records:
		if not event is int or event == 0 or festival(event) != event:
			return false
		var record: Variant = data.records[event]
		if not record is Dictionary or record.size() != 3 or not Diary._date_ok(record.get("day")) or record.day < event:
			return false
		if not record.get("time") is int or record.time not in range(1440) or not _colors_ok(record.get("colors"), true):
			return false
	var draft: Dictionary = data.pending
	if not draft.is_empty():
		if draft.size() != 2 or not draft.get("event") is int or draft.event == 0 or festival(draft.event) != draft.event:
			return false
		if not _colors_ok(draft.get("colors"), false):
			return false
	records = data.records.duplicate(true)
	pending = draft.duplicate(true)
	_day = 0
	_card = -1
	error = ""
	return true
