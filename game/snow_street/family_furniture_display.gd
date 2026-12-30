extends "res://snow_street/plush_home.gd"
## 沿用原来的快捷摆放与挂点。试摆只把临时布局交给 decorate，存档始终读取正式陈列。
const FIELDS := ["display", "ornaments", "turns", "room_colors"]
var _generation := 0
var _family := -1
var _who := -1
var _before := {}
var _stock := []
var _draft := {}
var _description := ""
var _undo := {}
var _trial := false
var _source := -1
var _work := -1
var _target := -1
var _shelf := false
var _craft_revision := -1
var _undo_work := {}


static func _layout(a: Dictionary) -> Dictionary:
	var result := {}
	for key in FIELDS:
		if a.has(key):
			result[key] = a[key].duplicate() if a[key] is Array else a[key]
	return result


static func _counts(a: Dictionary) -> Array:
	var counts := []
	for id in 13:
		counts.append(owned(a, id))
	return counts


static func _write(a: Dictionary, values: Dictionary) -> void:
	for key in FIELDS:
		if values.has(key):
			a[key] = values[key]
		else:
			a.erase(key)


func _paint(app, a: Dictionary) -> void:
	var view := {"sim": {"arcade": a}, "art": app.art, "district": app.district,
			"arcade": app.arcade, "interior": app.interior}
	for r in 7:
		decorate(view, r)


func _reset(app) -> void:
	if not _draft.is_empty():
		_draft = {}
		_paint(app, app.sim.arcade)
	_trial = false
	_source = -1
	_work = -1
	_shelf = false


func _current(sim) -> bool:
	return _family == sim.days.furniture.get_instance_id() and _who == sim.selected


func sync(app) -> void:
	super.sync(app)
	# RefCounted 的实例编号可以是负数，只有初始哨兵表示没有打开过陈列页。
	if _family != -1 and (app.ui.page != "房间布置" or not _current(app.sim)):
		_reset(app)
		_family = -1
		_generation += 1


func _press(ui, generation: int, action: Callable) -> void:
	if generation != _generation or ui.page != "房间布置":
		return
	if not _current(ui.sim) or _before != _layout(ui.sim.arcade) or _stock != _counts(ui.sim.arcade) \
			or _craft_revision != ui.sim.days.craft.revision:
		_reset(ui.game)
		ui.rebuild()
		return
	action.call()


func _preview(ui, next: Dictionary, description: String) -> void:
	_draft = next
	_description = description
	_paint(ui.game, next)
	ui.content.get_parent().scroll_vertical = 0
	ui.rebuild()


func _accept(ui) -> void:
	var a: Dictionary = ui.sim.arcade
	var after := _layout(_draft)
	if after != _before:
		_undo = {"before": _before, "after": after}
		_write(a, after)
	_draft = {}
	_reset(ui.game)
	ui.rebuild()


func _restore(ui) -> void:
	if _undo.get("after") == _before:
		_write(ui.sim.arcade, _undo.before)
		_undo = {}
		_paint(ui.game, ui.sim.arcade)
	_reset(ui.game)
	ui.rebuild()


func _mode(ui, mode: String) -> void:
	_reset(ui.game)
	_trial = mode == "试摆"
	_shelf = mode == "手工"
	if mode == "搬走":
		_source = slot
	ui.content.get_parent().scroll_vertical = 0
	ui.rebuild()


func _move(ui) -> void:
	var next: Dictionary = ui.sim.arcade.duplicate(true)
	var spots := layout(next)
	var ornaments := []
	var turns := []
	for i in 18:
		ornaments.append(item(next, i))
		turns.append(read(next, "turns", i, 8, 0))
	for values: Array in [spots, ornaments, turns]:
		var previous: int = values[slot]
		values[slot] = values[_source]
		values[_source] = previous
	next.display = spots
	next.ornaments = ornaments
	next.turns = turns
	_preview(ui, next, "移到这里" if spots[_source] < 0 and ornaments[_source] < 0 else "交换位置")


func act(ui, what: String, value: int) -> void:
	if what == "slot":
		super.act(ui, what, value)
		return
	var next: Dictionary = ui.sim.arcade.duplicate(true)
	var description := ""
	match what:
		"color":
			set_style(next, room, value)
			description = NAMES[value]
		"ornament":
			set_item(next, slot, value)
			description = LABELS[value]
		"put":
			if value >= 0 and owned(next, value) > 0 and free_count(next, value) == 0 and at(next, slot) != value:
				_source = layout(next).find(value)
				_move(ui)
				return
			if not put(next, slot, value):
				return
			description = "收回" if value < 0 else ui.game.arcade.TOYS[value]
		"turn", "clear":
			description = "清空这处陈列" if what == "clear" else "转向"
			var turns := []
			for i in 18:
				var angle := read(next, "turns", i, 8, 0)
				if what == "clear" and i >= FIRST[room] and i < FIRST[room + 1]:
					put(next, i, -1)
					set_item(next, i, -1)
					angle = 0
				elif what == "turn" and i == slot:
					angle = (angle + 1) % 8
				turns.append(angle)
			next.turns = turns
		_: return
	if _trial or what == "clear" or _source >= 0:
		_preview(ui, next, description)
	else:
		_draft = next
		_accept(ui)
		_paint(ui.game, ui.sim.arcade)


func _try_work(ui, id: int, target: int) -> void:
	_work = id
	_target = target
	ui.content.get_parent().scroll_vertical = 0
	ui.rebuild()


func _place_work(ui, id: int, target: int) -> void:
	var book = ui.sim.days.craft
	var entry: Dictionary = book.entry(id)
	if entry.is_empty() or entry.owner != _who or entry.state not in [book.HOME, book.SHELF]:
		return
	var previous: int = entry.slot
	if target == previous or target >= 0 and book.displayed(target) >= 0:
		return
	# 移位必须同时容纳收回、上架以及日后取回，不能只落下前半步。
	if target >= 0 and entry.history.size() + 2 + int(previous >= 0) > book.MAX_EVENTS:
		ui.sim.say("作品的记录快满了，先留在原处吧。")
		return
	if previous >= 0 and not book.take_back(ui.sim, id):
		return
	if target >= 0 and not book.display(ui.sim, id, target):
		return
	_undo_work = {"revision": book.revision, "id": id, "slot": previous}
	_craft_revision = book.revision
	_work = -1
	ui.rebuild()


func _works(ui) -> void:
	var book = ui.sim.days.craft
	ui.badge.text = "游戏室手工展架"
	if _work >= 0:
		ui.header(book.label(_work, true) + (" · 收回" if _target < 0 else " · 试摆到第%d格" % (_target + 1)))
		var picture := TextureRect.new()
		picture.texture = ui.game.craft_art.preview(ui.game, book.entry(_work).design)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size.y = 216
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.content.add_child(picture)
		ui.button(ui.content, "确认收回" if _target < 0 else "确认摆放", _place_work.bind(ui, _work, _target), true)
		ui.button(ui.content, "取消试摆", _try_work.bind(ui, -1, -1))
		return
	ui.button(ui.content, "回到陈列", _mode.bind(ui, ""))
	if _undo_work.get("revision") == book.revision:
		ui.button(ui.content, "撤销作品布置", _place_work.bind(ui, _undo_work.id, _undo_work.slot))
	for i in book.SLOTS:
		var id: int = book.displayed(i)
		ui.header("第%d格　%s" % [i + 1, "空着" if id < 0 else ui.sim.HEROES[book.entry(id).owner] + " · " + book.label(id, true)])
	for entry: Dictionary in book.entries:
		if entry.owner != _who or entry.state not in [book.HOME, book.SHELF]:
			continue
		ui.header(book.label(entry.id, true))
		var bar = ui.bar(ui.content)
		for i in book.SLOTS:
			if book.displayed(i) < 0:
				ui.button(bar, "试摆第%d格" % (i + 1), _try_work.bind(ui, entry.id, i))
		if entry.slot >= 0:
			ui.button(bar, "收回作品", _try_work.bind(ui, entry.id, -1))


func build(ui) -> void:
	_generation += 1
	if not _current(ui.sim):
		_reset(ui.game)
		_undo = {}
		_undo_work = {}
		_family = ui.sim.days.furniture.get_instance_id()
		_who = ui.sim.selected
	elif _before != _layout(ui.sim.arcade) or _stock != _counts(ui.sim.arcade) or _craft_revision != ui.sim.days.craft.revision:
		_reset(ui.game)
		if _stock != _counts(ui.sim.arcade):
			_undo = {}
	_before = _layout(ui.sim.arcade)
	_stock = _counts(ui.sim.arcade)
	_craft_revision = ui.sim.days.craft.revision
	if _shelf:
		ui.dress_page("24564c")
		_works(ui)
	elif not _draft.is_empty():
		ui.dress_page("24564c")
		ui.header("试摆中 · " + _description)
		for i in range(FIRST[room], FIRST[room + 1]):
			var toy := at(_draft, i)
			var decor := item(_draft, i)
			var name: String = ui.game.arcade.TOYS[toy] if toy >= 0 else LABELS[decor] if decor >= 0 else "空着"
			ui.header("第%d格　%s" % [i - FIRST[room] + 1, name])
		ui.button(ui.content, "确认摆放", _accept.bind(ui), true)
		ui.button(ui.content, "取消试摆", _mode.bind(ui, ""))
	else:
		super.build(ui)
		if _source >= 0:
			ui.badge.text += " · 选好新位置再搬"
			if _source != slot:
				ui.button(ui.content, "移到这里" if at(ui.sim.arcade, slot) < 0 and item(ui.sim.arcade, slot) < 0 else "交换位置", _move.bind(ui), true)
			ui.button(ui.content, "取消搬动", _mode.bind(ui, ""))
		elif _trial:
			ui.badge.text += " · 试摆中"
			ui.button(ui.content, "取消试摆", _mode.bind(ui, ""))
		else:
			ui.button(ui.content, "试摆", _mode.bind(ui, "试摆"))
			if at(ui.sim.arcade, slot) >= 0 or item(ui.sim.arcade, slot) >= 0:
				ui.button(ui.content, "从这里搬走", _mode.bind(ui, "搬走"))
			ui.button(ui.content, "清空这处陈列", act.bind(ui, "clear", 0))
			if _undo.get("after") == _before:
				ui.button(ui.content, "撤销陈列", _restore.bind(ui))
			ui.button(ui.content, "手工作品展架", _mode.bind(ui, "手工"))
	# 原页的回调读取实时 room、slot。包住同一页所有按钮，旧控件不得操作下一次的选择。
	for b: Button in ui.content.find_children("*", "Button", true, false):
		for connection in b.pressed.get_connections():
			var action: Callable = connection.callable
			b.pressed.disconnect(action)
			b.pressed.connect(_press.bind(ui, _generation, action))
