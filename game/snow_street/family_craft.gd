extends RefCounted
## 一张作品只有一份。编号稳定，归属、陈列和寄售由同一条流水推导。
const Diary := preload("res://snow_street/family_diary.gd")
const Cast := preload("res://nobi_study/friend_models.gd")
const Wishes := preload("res://snow_street/snow_wishes.gd")
const TYPES := ["手绘明信片", "手工相框"]
const PAPERS := ["fff5dc", "deedf1", "f1d8d1", "dce9d2"]
const INKS := ["344c57", "b64d47", "357969", "da8c36", "7567a3", "f8f6ea"]
const FRAMES := ["8c573e", "36685e", "ad704d", "604575"]
const MOTIFS := ["雪花", "爱心", "星星", "松枝", "胡萝卜", "小屋"]
# 固定编号。前六枚一直可用，雪人章要从这一份进度的前院取样。
const SNOW := 6
const SIZE := Vector2i(480, 320)
const SLOTS := 3
const MAX_MARKS := 48
const MAX_POINTS := 160
const MAX_UNDO := 16
const MAX_WORKS := 96
const MAX_ARCHIVE := 4096
const VERSION := 2
const MAX_EVENTS := 128
const HOME := "收藏"
const SHELF := "展架"
const MARKET := "集市"
const SOLD := "售出"
const GIFT := "送给"
const MADE := "制作"

var draft := blank()
var entries: Array = []
var next_id := 0
var error := ""
var revision := 0
var _past: Array = []
var _future: Array = []


static func blank() -> Dictionary:
	return {"title": "", "kind": 0, "paper": 0, "frame": 0, "photo": "", "marks": []}


func _fail(text: String) -> bool:
	error = text
	return false


static func _person(id: Variant) -> bool:
	return id is int and id >= 0 and id < Cast.HEROES.size()


static func _choice(value: Variant, count: int) -> bool:
	return value is int and value >= 0 and value < count


static func _point(p: Variant) -> bool:
	return p is Vector2i and p.x >= 0 and p.y >= 0 and p.x < SIZE.x and p.y < SIZE.y


static func _valid_mark(mark: Variant) -> bool:
	if not mark is Dictionary or not mark.has_all(["motif", "ink", "size", "turn", "points"]):
		return false
	var snow := is_same(mark.motif, SNOW)
	if mark.size() != (6 if snow else 5):
		return false
	if not _choice(mark.ink, INKS.size()) or not _choice(mark.size, 3) or not _choice(mark.turn, 8):
		return false
	if not mark.points is Array or mark.points.is_empty() or mark.points.size() > MAX_POINTS:
		return false
	if mark.motif == -1:
		if not mark.motif is int or mark.turn != 0:
			return false
	elif snow:
		if mark.points.size() != 1 or not Wishes.valid_look(mark.get("snow")):
			return false
	elif not _choice(mark.motif, MOTIFS.size()) or mark.points.size() != 1:
		return false
	for p in mark.points:
		if not _point(p):
			return false
	return true


static func _valid_design(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 6 or not value.has_all(["title", "kind", "paper", "frame", "photo", "marks"]):
		return false
	if not value.title is String or value.title.length() > 14 or value.title.contains("\n") or value.title.contains("\r") or value.title.contains("\t"):
		return false
	if not _choice(value.kind, TYPES.size()) or not _choice(value.paper, PAPERS.size()) or not _choice(value.frame, FRAMES.size()):
		return false
	if not value.photo is String or (value.photo != "" and not Diary._photo_id(value.photo)):
		return false
	if not value.marks is Array or value.marks.size() > MAX_MARKS:
		return false
	for mark in value.marks:
		if not _valid_mark(mark):
			return false
	return true


func _change(value: Dictionary) -> bool:
	if not _valid_design(value):
		return _fail("请检查作品尺寸、配色和标题。")
	if value == draft:
		return false
	_past.append(draft)
	if _past.size() > MAX_UNDO:
		_past.pop_front()
	_future.clear()
	draft = value
	error = ""
	return true


func set_option(key: String, value: Variant) -> bool:
	if key not in ["title", "kind", "paper", "frame", "photo"]:
		return false
	var next := draft.duplicate(true)
	next[key] = value
	return _change(next)


func use_print(sim, id:String, kind:int) -> bool:
	if not sim.days.purse.unlocked or sim.days.tale.active():return _fail("圣诞午饭后再来做手工吧。")
	if not Diary._photo_id(id) or not sim.days.photos.any(func(p):return p.id==id):
		return _fail("没找到这张留影。")
	if kind not in range(TYPES.size()):return _fail("挑一种手作吧。")
	# 只换底图和载体，画好的笔迹、标题与边框都保留，一次撤销即可还原。
	var next:=draft.duplicate(true)
	next.photo=id
	next.kind=kind
	if next==draft:
		error=""
		return true
	return _change(next)


func _add(mark: Dictionary) -> bool:
	if draft.marks.size() >= MAX_MARKS:
		return _fail("这张纸已经画满了。撤回一笔或完成作品吧。")
	var next := draft.duplicate(true)
	next.marks.append(mark)
	return _change(next)


func stamp(motif: int, p: Vector2i, ink: int, size: int = 1, turn: int = 0) -> bool:
	if not _choice(motif, MOTIFS.size()):
		return false
	return _add({"motif": motif, "ink": ink, "size": size, "turn": turn, "points": [p]})


static func stamp_look(sim, source: Dictionary = {}) -> Array:
	if source.is_empty():
		return Wishes.current(sim)
	if not source.get("date") is int or not source.get("line") is Dictionary:
		return []
	return sim.days.diary.snowman(sim, source.date, source.line)


func stamp_snow(sim, p: Vector2i, ink: int, size: int = 1, turn: int = 0, source: Dictionary = {}) -> bool:
	# 松手时仍要能找回那一页。记录若已移出日记，不能悄悄换成今天的造型。
	var look := stamp_look(sim, source)
	if look.is_empty():
		if not source.is_empty():
			return _fail("找不到那天的雪人了。这一笔没有盖下。")
		return _fail("先去前院堆个雪人，选好样子再来吧。")
	return _add({"motif": SNOW, "ink": ink, "size": size, "turn": turn, "points": [p], "snow": look})


func stroke(points: Array, ink: int, size: int = 1) -> bool:
	return _add({"motif": -1, "ink": ink, "size": size, "turn": 0, "points": points.duplicate()})


func edit_mark(index: int, key: String, value: Variant) -> bool:
	if not _choice(index, draft.marks.size()) or key not in ["ink", "size", "turn", "position"]:
		return false
	var next := draft.duplicate(true)
	var mark: Dictionary = next.marks[index]
	if key == "position":
		if not _point(value) or mark.motif < 0:
			return false
		mark.points[0] = value
	else:
		mark[key] = value
	return _change(next)


func remove_mark(index: int) -> bool:
	if not _choice(index, draft.marks.size()):
		return false
	var next := draft.duplicate(true)
	next.marks.remove_at(index)
	return _change(next)


func undo() -> bool:
	if _past.is_empty():
		return false
	_future.append(draft)
	draft = _past.pop_back()
	return true


func redo() -> bool:
	if _future.is_empty():
		return false
	_past.append(draft)
	draft = _future.pop_back()
	return true


func can_undo() -> bool:
	return not _past.is_empty()


func can_redo() -> bool:
	return not _future.is_empty()


func _reset_draft() -> void:
	draft = blank()
	_past.clear()
	_future.clear()


func entry(id: int) -> Dictionary:
	if id >= 0 and id < entries.size() and entries[id].id == id:
		return entries[id]
	for work: Dictionary in entries:
		if work.id == id:
			return work
	return {}


func unsold_count() -> int:
	var total := 0
	for work: Dictionary in entries:
		if work.state != SOLD:
			total += 1
	return total


func can_make() -> bool:
	return unsold_count() < MAX_WORKS and next_id < MAX_ARCHIVE


func label(id: int, number_first := false) -> String:
	var work := entry(id)
	if work.is_empty():
		return ""
	var name: String = work.design.title.strip_edges()
	if name.is_empty():
		name = TYPES[work.design.kind]
	# 日记与信件沿用完整的旧题签。窄栏将编号放在前面，截尾仍能区分同名作品。
	return "%d号  %s" % [id + 1, name] if number_first else "%s %d号" % [name, id + 1]


func displayed(slot: int) -> int:
	for work: Dictionary in entries:
		if work.state == SHELF and work.slot == slot:
			return work.id
	return -1


func made_text(id: int) -> String:
	return "做了「%s」。" % label(id)


# 日记合并同日同人同一件的重复事件，因此转赠回原主时也从最先记下的那一笔找。
func diary_note(line: Dictionary, date: int, today: int) -> Vector2i:
	var none := Vector2i(-1, -1)
	if line.get("kind") != "手工" or not line.get("who") is Array or not line.get("detail") is String:
		return none
	var people: Array = line.who
	if people.size() not in [1, 2] or not _person(people[0]):
		return none
	if people.size() == 2:
		if not _person(people[1]):
			return none
		var index := _gift_event(people[0], people[1], date, line.detail)
		if date >= today:
			index.y = -1
		return index
	for work: Dictionary in entries:
		if work.history[0] == [MADE, people[0], -1, date] and line.detail == made_text(work.id):
			return Vector2i(work.id, -1)
	return none


func _gift_event(sender: int, recipient: int, date: int, detail: String) -> Vector2i:
	for work: Dictionary in entries:
		if detail != gift_text(work.id, recipient):
			continue
		var event: int = work.history.find([GIFT, sender, recipient, date])
		if event >= 0:
			return Vector2i(work.id, event)
	return Vector2i(-1, -1)


func gift_text(id: int, recipient: int) -> String:
	return "把「%s」送给了%s。" % [label(id), Cast.HEROES[recipient]]


# 只有已经发生过的赠送能收到背面的留言。换人、换日或转赠不复制作品。
static func notes(work: Dictionary, today: int) -> Array[int]:
	var result: Array[int] = []
	for i in range(work.history.size() - 1, -1, -1):
		var event: Array = work.history[i]
		if event[0] == GIFT and event[3] < today:
			result.append(i)
	return result


## 一件作品只列一行。留言先看最近一次收到礼物的人，再在同一张背面逐条翻。
enum ShelfView { ALL, LETTERS, SNOWMEN, OWNED }


func directory(view: int, who: int, today: int) -> Array[int]:
	var ids: Array[int] = []
	var dates := {}
	for index in range(entries.size() - 1, -1, -1):
		var work: Dictionary = entries[index]
		var id: int = work.id
		match view:
			ShelfView.LETTERS:
				var replies := notes(work, today)
				if replies.is_empty():
					continue
				dates[id] = work.history[replies[0]][3]
			ShelfView.SNOWMEN:
				if not work.design.marks.any(func(mark): return mark.motif == SNOW):
					continue
			ShelfView.OWNED:
				if work.owner != who:
					continue
		ids.append(id)
	if view == ShelfView.LETTERS:
		ids.sort_custom(func(a: int, b: int) -> bool:
			return dates[a] > dates[b] if dates[a] != dates[b] else a > b
		)
	return ids


func home_hint(sim) -> String:
	var today := Diary.day(sim)
	for work: Dictionary in entries:
		if not notes(work, today).is_empty():
			return "作品册里有留言"
	if not Wishes.current(sim).is_empty():
		return "盖一枚雪人章"
	return "明信片和相框"


func letter_note(row: Dictionary, today: int) -> Vector2i:
	# 早期伙伴信里没有额外的作品编号字段。用包含编号的完整原文和赠送双方、日期共同辨认。
	if row.get("type") == "buddy" and row.opened and row.date < today:
		if _person(row.owner) and _person(row.sender):
			return _gift_event(row.owner, row.sender, row.date, row.detail)
	return Vector2i(-1, -1)


func _record(sim, work: Dictionary, action: String, target: int = -1) -> void:
	var who: int = sim.selected
	work.history.append([action, who, target, Diary.day(sim)])
	_remember(sim, work, action, target)


func _remember(sim, work: Dictionary, action: String, target: int = -1) -> void:
	var who: int = sim.selected
	var people := [who]
	var text := ""
	match action:
		MADE:
			text = made_text(work.id)
		GIFT:
			people.append(target)
			text = gift_text(work.id, target)
		SHELF:
			text = "把「%s」放上了游戏室的手工展架。" % label(work.id)
		HOME:
			text = "收回了「%s」。" % label(work.id)
		MARKET:
			text = "把「%s」交给了周末集市。" % label(work.id)
	sim.days.diary.record(sim, "手工", people, text)
	sim.note(text)
	error = ""
	revision += 1


func finish(sim) -> int:
	if not can_make():
		_fail("手工册放满了。" if unsold_count() >= MAX_WORKS else "留给新作品的编号已经用完了。")
		return -1
	if not _person(sim.selected) or not _valid_design(draft) or (draft.marks.is_empty() and draft.photo == ""):
		_fail("先画一笔、贴上图案或选一张照片。")
		return -1
	if draft.photo != "" and not sim.days.photos.any(func(p): return p.id == draft.photo):
		_fail("这张照片已不在家庭相册里，请重新选一张。")
		return -1
	var id := next_id
	var work := {"id": id, "design": draft.duplicate(true), "owner": sim.selected,
			"state": HOME, "slot": -1, "history": []}
	entries.append(work)
	next_id += 1
	_reset_draft()
	_record(sim, work, MADE)
	return id


func _owned(sim, id: int, state: String, events := 1) -> Dictionary:
	var work := entry(id)
	if work.is_empty() or work.owner != sim.selected or work.state != state:
		_fail("这份作品已转交，或不在当前收藏中。")
		return {}
	if work.history.size() + events > MAX_EVENTS:
		_fail("这件作品的记录已满。")
		return {}
	return work


func display(sim, id: int, slot: int) -> bool:
	# 放上展架和交给摊位都要为收回或成交留一条。取回时可以使用最后一条。
	var work := _owned(sim, id, HOME, 2)
	if work.is_empty():
		return false
	if not _choice(slot, SLOTS) or displayed(slot) >= 0:
		return _fail("请选一格空展架。")
	work.state = SHELF
	work.slot = slot
	_record(sim, work, SHELF, slot)
	return true


func gift(sim, id: int, recipient: int) -> bool:
	var work := _owned(sim, id, HOME)
	if work.is_empty():
		return false
	if not _person(recipient) or recipient == sim.selected or not sim.nearby(sim.selected, recipient) or sim.people[recipient].busy == "睡觉":
		return _fail("请走到醒着的伙伴身边，再把作品送给他。")
	work.owner = recipient
	_record(sim, work, GIFT, recipient)
	return true


## 出门前翻到最近一件自己能交摊的作品。只翻页，寄售仍由玩家单独确认。
func for_market(who: int) -> int:
	for index in range(entries.size() - 1, -1, -1):
		var work: Dictionary = entries[index]
		if work.owner == who and work.state == HOME and work.history.size() + 2 <= MAX_EVENTS:
			return work.id
	return -1


func consign(sim, id: int) -> bool:
	var work := _owned(sim, id, HOME, 2)
	if work.is_empty():
		return false
	work.state = MARKET
	_record(sim, work, MARKET)
	return true


func take_back(sim, id: int) -> bool:
	var work := entry(id)
	if work.is_empty() or work.state not in [SHELF, MARKET]:
		return _fail("只能收回展架或集市上的作品。")
	# 早期进度允许第 128 条恰好是上架。只有原主主动撤回时才回退这一步。
	var undo: bool = work.history.size() == MAX_EVENTS
	if _owned(sim, id, work.state, 0 if undo else 1).is_empty():
		return false
	if work.state == MARKET and "market" in sim.days:
		for offer: Dictionary in sim.days.market.shelf:
			if offer.key == "c:%d:0" % id:
				return _fail("请先在周末集市撤下这件作品的价签。")
	if undo:
		var last: Array = work.history.back()
		if last[0] != work.state or last[1] != sim.selected or last[2] != work.slot:
			return _fail("最后一条足迹对不上，先把作品留在原处。")
		work.history.pop_back()
	work.state = HOME
	work.slot = -1
	if undo:
		_remember(sim, work, HOME)
	else:
		_record(sim, work, HOME)
	return true


func market_items() -> Array:
	var result := []
	for work: Dictionary in entries:
		if work.state == MARKET and work.history.size() < MAX_EVENTS:
			result.append({"id": work.id, "label": label(work.id), "remaining": 1, "whole": false})
	return result


func sell(id: int, count: int) -> bool:
	var work := entry(id)
	if work.is_empty() or count != 1 or work.state != MARKET:
		return _fail("集市上没有这件作品。")
	if work.history.size() >= MAX_EVENTS:
		return _fail("这件作品的记录已满。")
	# 周末摊位负责记账。此处只转移所有权，售出记录不伪造日期。
	work.history.append([SOLD, work.owner, -1, 0])
	work.owner = -1
	work.state = SOLD
	revision += 1
	error = ""
	return true


func save() -> Dictionary:
	return {"version": VERSION, "next_id": next_id, "draft": draft.duplicate(true), "entries": entries.duplicate(true)}


static func _valid_entry(work: Variant, id: int, slots: Array) -> bool:
	if not work is Dictionary or work.size() != 6 or not work.has_all(["id", "design", "owner", "state", "slot", "history"]):
		return false
	if not is_same(work.id, id) or not _valid_design(work.design) or (work.design.photo == "" and work.design.marks.is_empty()):
		return false
	if not work.history is Array or work.history.is_empty() or work.history.size() > MAX_EVENTS:
		return false
	var owner := -1
	var state := ""
	var slot := -1
	for event in work.history:
		if not event is Array or event.size() != 4 or not event[0] is String or not _person(event[1]) or not event[2] is int:
			return false
		var action: String = event[0]
		var actor: int = event[1]
		var target: int = event[2]
		if action == SOLD:
			if not is_same(event[3], 0):
				return false
		elif not Diary._date_ok(event[3]):
			return false
		if action == MADE:
			if state != "" or target != -1:
				return false
			owner = actor
			state = HOME
			continue
		if actor != owner or state == SOLD:
			return false
		match action:
			SHELF:
				if state != HOME or not _choice(target, SLOTS):
					return false
				slot = target
				state = SHELF
			GIFT:
				if state != HOME or not _person(target) or target == actor:
					return false
				owner = target
			MARKET:
				if state != HOME or target != -1:
					return false
				state = MARKET
			HOME:
				if state not in [SHELF, MARKET] or target != -1:
					return false
				state = HOME
				slot = -1
			SOLD:
				if state != MARKET or target != -1:
					return false
				owner = -1
				state = SOLD
			_:
				return false
	if slot != -1:
		if slot in slots:
			return false
		slots.append(slot)
	return is_same(work.owner, owner) and is_same(work.slot, slot) and is_same(work.state, state)


func restore(data: Dictionary) -> bool:
	if data.is_empty():
		entries = []
		next_id = 0
		_reset_draft()
		revision += 1
		error = ""
		return true
	var version: Variant = data.get("version")
	if not version is int or version not in [1, VERSION] or not _valid_design(data.get("draft")) \
			or not data.get("entries") is Array:
		return _fail("手工册格式有误。")
	var saved_entries: Array = data.entries
	var count: int = saved_entries.size()
	var counter := count
	if version == 1:
		if data.size() != 3 or count > MAX_WORKS:
			return _fail("手工册格式有误。")
	else:
		var saved_next: Variant = data.get("next_id")
		if data.size() != 4 or not saved_next is int or saved_next < 0 or saved_next > MAX_ARCHIVE \
				or not is_same(saved_next, count):
			return _fail("手工册格式有误。")
		counter = saved_next
	var slots := []
	for id in count:
		if not _valid_entry(saved_entries[id], id, slots):
			return _fail("作品或归属记录有误。")
	entries = saved_entries.duplicate(true)
	next_id = counter
	_reset_draft()
	draft = data.draft.duplicate(true)
	revision += 1
	error = ""
	return true
