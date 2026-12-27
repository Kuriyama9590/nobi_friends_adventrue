extends RefCounted
## 阅读只记下答过的页。中途存档保留普通落座任务，读档后它会自然结束。
const Books = preload("res://snow_street/family_reading_books.gd")
enum Step { CLOSED, WALK, SHELF, PAGE, REPLY }
const SOFA_SLOTS := [0, 1]
const WALK_LIMIT := 30.

var bookmarks: Dictionary = {}
var step: Step = Step.CLOSED
var readers: Array[int] = []
var book: int = -1
var leaf: int = -1
var keepsake: Dictionary = {}
var has_more: bool = false
var reply: String = ""
var hint: String = ""
var turned_at: float = -1.
var refresh: bool = false

var _seats: Array[int] = []
var _jobs: Array[Dictionary] = []
var _borrowed: Array[bool] = []
var _names: Array = []
var _started: float = 0.
var _cushion := Vector2i(-1, -1)


func save() -> Dictionary:
	if bookmarks.is_empty():
		return {}
	return {"version": 2 if bookmarks.has(Books.SNOW) else 1, "books": bookmarks.duplicate(true)}


static func _valid_mark(index: Variant, mark: Variant) -> bool:
	if not index is int or index not in range(Books.TITLES.size()):
		return false
	if not mark is Dictionary or not mark.has_all(["choices", "last", "linked"]):
		return false
	if index == Books.SNOW:
		if mark.size() != 4 or not is_same(mark.linked, true) or not Books.Snow.Wishes.valid_look(mark.get("snow")):
			return false
	elif mark.size() != 3:
		return false
	var count: int = Books.PAGES[index].size()
	if not mark.choices is Array or mark.choices.is_empty() or mark.choices.size() > count:
		return false
	if not mark.linked is bool or not mark.last is int or mark.last not in range(mark.choices.size()):
		return false
	if mark.choices.size() < count and mark.last != mark.choices.size() - 1:
		return false
	for pick: Variant in mark.choices:
		if not pick is int or pick not in [0, 1]:
			return false
	return true


func restore(data: Variant) -> bool:
	if not data is Dictionary or active():
		return false
	if data.is_empty():
		bookmarks = {}
		return true
	if data.size() != 2 or not data.has_all(["version", "books"]) or not data.books is Dictionary:
		return false
	if not is_same(data.version, 2 if data.books.has(Books.SNOW) else 1):
		return false
	for index: Variant in data.books:
		if not _valid_mark(index, data.books[index]):
			return false
	bookmarks = data.books.duplicate(true)
	return true


func active() -> bool:
	return step != Step.CLOSED


func new_story(sim) -> bool:
	return sim.days.purse.unlocked and not bookmarks.has(Books.SNOW) and Books.Snow.available(sim)


func partner() -> int:
	return readers[1] if readers.size() == 2 else -1


func next_leaf(index: int) -> int:
	if not bookmarks.has(index):
		return 0
	return (bookmarks[index].last + 1) % Books.PAGES[index].size()


func previous_choice() -> int:
	if book < 0 or leaf < 0 or not bookmarks.has(book):
		return -1
	var choices: Array = bookmarks[book].choices
	return choices[leaf] if leaf < choices.size() else -1


func _open(sim) -> bool:
	var room = sim.days.furniture
	return room.reading == self and sim.days.purse.unlocked and room.quiet_room(sim) and not sim.days.games.active()


func _slots(sim, mate: int) -> Array[int]:
	var slots: Array[int] = []
	if active() or not _open(sim) or mate < -1 or mate >= sim.people.size() or mate == sim.selected:
		return slots
	if mate >= 0 and mate not in sim.team(sim.selected) and sim.team(mate).size() > 1:
		return slots
	var room = sim.days.furniture
	var free: Array[int] = room._free_slots(sim)
	var ids: Array = [sim.selected] if mate < 0 else [sim.selected, mate]
	for who: int in ids:
		var slot: int = room.seated(sim, who)
		if slot in SOFA_SLOTS:
			if sim.people[who].tasks.size() != 1 or not room.unclaimed(sim, who) or slot in slots:
				return []
		else:
			if not room._ready_to_sit(sim, who) or free.is_empty() or free[0] not in SOFA_SLOTS:
				return []
			slot = free.pop_front()
		slots.append(slot)
	return slots


func companions(sim) -> Array[int]:
	var result: Array[int] = []
	# 开口邀请不占用任何人。玩家可以点名换读伴，或自己翻书。
	for who: int in [2, 4, 3, 1, 0]:
		if not _slots(sim, who).is_empty():
			result.append(who)
	return result


func begin(sim, mate: int, toy_names: Array) -> bool:
	var slots := _slots(sim, mate)
	if slots.is_empty():
		return false
	var room = sim.days.furniture
	var ids: Array[int] = [sim.selected]
	if mate >= 0:
		ids.append(mate)
	# 两人都能到达才排队。已有座位可以共用，但不会在退出时替玩家取消。
	for i: int in ids.size():
		var who: int = ids[i]
		if room.seated(sim, who) < 0 and (sim.pace <= 0. or sim.nav.solve(1, sim.people[who].p, room.LANDINGS[slots[i]]).is_empty()):
			return false
	room.cancel_preview()
	room.message = ""
	_cushion = room.placed.get(room.SOFA, Vector2i(-1, -1))
	readers = ids
	_seats = slots
	_started = sim.time
	_names = toy_names
	for i: int in readers.size():
		var who: int = readers[i]
		var seated: bool = room.seated(sim, who) == slots[i]
		_borrowed.append(seated)
		if not seated:
			room._queue(sim, who, slots[i])
		_jobs.append(sim.people[who].tasks[0])
	step = Step.WALK
	update(sim)
	return active()


func close(sim, reason: String = "") -> void:
	if not active():
		return
	var room = sim.days.furniture
	for i: int in readers.size():
		var who: int = readers[i]
		var person: Dictionary = sim.people[who]
		if _borrowed[i] or person.tasks.is_empty() or not is_same(person.tasks[0], _jobs[i]):
			continue
		if room._reserved(person) != _seats[i] or person.zone != 1 or person.stair >= 0.:
			continue
		if sim.days.night.active >= 0 and who in sim.days.night.pair():
			continue
		var rest: Array = person.tasks.slice(1)
		sim.clear(who)
		person.tasks = rest
	readers.clear()
	_jobs.clear()
	_borrowed.clear()
	_seats.clear()
	_names = []
	_reset_page()
	step = Step.CLOSED
	room.message = reason
	refresh = true


func _together(sim) -> bool:
	var room = sim.days.furniture
	if not _open(sim) or sim.selected != readers[0] or room.preview.has(room.SOFA) \
			or _cushion != room.placed.get(room.SOFA, Vector2i(-1, -1)):
		return false
	for i: int in readers.size():
		var who: int = readers[i]
		var person: Dictionary = sim.people[who]
		if person.zone != 1 or person.stair >= 0. or person.bath_wait or person.tasks.size() != 1 \
				or not is_same(person.tasks[0], _jobs[i]) or room._reserved(person) != _seats[i] or not room.unclaimed(sim, who):
			return false
		if step != Step.WALK and room.seated(sim, who) != _seats[i]:
			return false
	return true


func update(sim) -> void:
	if not active():
		return
	if not _together(sim) or (step == Step.WALK and sim.time - _started > WALK_LIMIT):
		close(sim, "先把书合上吧，下次从书签接着读。")
		return
	var ready := true
	for i: int in readers.size():
		var who: int = readers[i]
		if sim.days.furniture.seated(sim, who) != _seats[i]:
			ready = false
			continue
		# 只在阅读页留住这一次落座。不会暂停生活时钟或改动其他待办的时长。
		var person: Dictionary = sim.people[who]
		if sim.pace > 0. and person.remaining > sim.days.furniture.REST - sim.days.furniture.SETTLE:
			ready = false
		person.remaining = maxf(person.remaining, 1.)
	if ready and step == Step.WALK:
		step = Step.SHELF
		refresh = true


func _reset_page() -> void:
	book = -1
	leaf = -1
	keepsake = {}
	has_more = false
	turned_at = -1.
	reply = ""
	hint = ""


func shelf(sim) -> bool:
	update(sim)
	if step not in [Step.PAGE, Step.REPLY]:
		return false
	_reset_page()
	step = Step.SHELF
	return true


func _collection(sim) -> Array[Dictionary]:
	if book == Books.TRAIN:
		return Books.toys(sim, _names)
	if book == Books.SNOW:
		return Books.Snow.listeners(sim, bookmarks.get(book, {}).get("snow", []))
	return Books.photos(sim)


func _select(items: Array[Dictionary], offset: int) -> void:
	has_more = items.size() > 1
	keepsake = {} if items.is_empty() else items[posmod(offset, items.size())]
	hint = ""


func open_book(sim, index: int) -> bool:
	update(sim)
	if step not in [Step.SHELF, Step.REPLY] or index not in range(Books.TITLES.size()):
		return false
	if index == Books.SNOW and not Books.Snow.available(sim):
		return false
	var old: Variant = keepsake.get("id") if book == index else null
	if old == null and index == Books.SNOW and bookmarks.has(index):
		old = Books.Snow.identity(bookmarks[index].snow)
	_reset_page()
	book = index
	leaf = next_leaf(index)
	var items := _collection(sim)
	var offset := 0
	for i: int in items.size():
		if is_same(items[i].id, old):
			offset = i
			break
	_select(items, offset)
	turned_at = sim.time
	step = Step.PAGE
	return true


func change_keepsake(sim) -> bool:
	update(sim)
	if step != Step.PAGE:
		return false
	var items := _collection(sim)
	for i: int in items.size():
		if is_same(items[i].id, keepsake.get("id")):
			_select(items, i + 1)
			return true
	_select(items, 0)
	return true


func answer(sim, choice: int) -> bool:
	update(sim)
	if step != Step.PAGE or choice not in [0, 1]:
		return false
	if book == Books.SNOW and (keepsake.is_empty() or not Books.Snow.available(sim)):
		shelf(sim)
		return false
	if not keepsake.is_empty():
		var items := _collection(sim)
		if keepsake not in items:
			_select(items, 0)
			hint = "收藏换了位置，再看看这一页吧。"
			return false
	var mark: Dictionary = bookmarks.get(book, {"choices": [], "last": -1, "linked": false})
	var fresh: bool = leaf == mark.choices.size()
	var link: bool = not keepsake.is_empty() and not mark.linked
	if fresh:
		mark.choices.append(choice)
	else:
		mark.choices[leaf] = choice
	mark.last = leaf
	mark.linked = mark.linked or link
	if book == Books.SNOW:
		mark.snow = keepsake.snow.duplicate()
	bookmarks[book] = mark
	step = Step.REPLY
	reply = Books.story(Books.PAGES[book][leaf][choice + 2][1], keepsake)
	hint = ""
	# 每本只记初读、读到末页和第一次带着真收藏读。重翻、换答案、跨日都不重复记。
	if link or (fresh and leaf in [0, Books.PAGES[book].size() - 1]):
		sim.days.diary.record(sim, "阅读", readers, Books.discovery(book, leaf, choice, keepsake))
	return true
