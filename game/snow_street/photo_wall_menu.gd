extends RefCounted
## 浏览只保留本次面板选择。每次重建都使旧按钮失效，读档后不把旧回调交给新住户。
const Wall = preload("res://snow_street/photo_wall.gd")
const View = preload("res://snow_street/photo_wall_view.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const NAMES := ["左上", "右上", "左下", "右下"]
var slot := 0
var shelf := 0
var mode := "照片"
var index := 0
var _epoch := 0
var _owner := 0
var _selection_owner := 0
var _revision := -1
var _actor := -1
var message := ""

func reset() -> void:
	_epoch += 1
	_owner = 0
	mode = "照片"
	index = 0
	shelf = 0
	message = ""

func back(ui) -> void:
	mode = "照片"
	message = ""
	ui.content.get_parent().scroll_vertical = 0
	ui.rebuild()

func _button(ui, parent: Control, caption: String, action: String, value: Variant = null, active := false) -> Button:
	var b: Button = ui.button(parent, caption, _act.bind(ui, _epoch, action, value), active)
	Folio.dress(b, active, ui.phone, 18)
	return b

func _act(ui, epoch: int, action: String, value: Variant) -> void:
	var s = ui.sim
	var state: Wall = s.days.wall
	if epoch != _epoch or ui.page != Wall.PAGE or _owner != state.get_instance_id() or not Wall.available(s): return
	if ui.game.photo_wall.interrupted or ui.game.snapping or ui.game.managing_saves() or ui.game.confirming_save(): return
	if s.selected != _actor or state.revision != _revision:
		ui.rebuild()
		return
	message = ""
	match action:
		"tab": mode = value
		"slot": slot = value
		"diary":
			# 按下到松手之间可能换了日期索引，不能落到日记默认的“今天”。
			if mode != "照片" or state.frames[slot].get("id") != value.id or _day(s.days, value.id) != value.day:
				ui.rebuild()
				return
			ui.show_page("家庭日记", value.day)
			return
		"shelf": shelf = value
		"browse":
			mode = "选照"
			index = value
		"pin":
			if not value is Dictionary or not value.has("id"): return
			var data := View.source(ui.game, value.id)
			if data.get("ref") != value:
				message = "原图有变化，请重新选一张。"
			elif state.set_frame(s, slot, value):
				mode = "照片"
			else: message = "这张已在墙上。"
		"remove":
			if state.set_frame(s, slot, {}): message = "已从墙上取下，相册记录不变。"
		"toy":
			if state.set_toy(s, shelf, value):
				ui.game.photo_wall.sync(ui.game)
				ui.game.photo_wall.turn(ui.game, shelf)
		"turn":
			ui.game.photo_wall.turn(ui.game, shelf)
			return
		"walk":
			if s.is_bedtime() or s.story > 0. or s.meeting or s.days.night.active >= 0: return
			var spots: Array = ui.game.photo_wall.observe(ui.game).fixed_occupants
			var target := 0 if spots[0].is_empty() else 1
			if not spots[target].is_empty():
				message = "墙前有人，稍后再去。"
			elif s.order(1, View.SPOTS[target], Wall.PAGE, true, "", "", 0., true):
				ui.show_page("")
				return
			else: message = s.message
	ui.content.get_parent().scroll_vertical = 0
	ui.rebuild()

func _text(ui, words: String, emphasis := false) -> void:
	var l: Label = ui.label(ui.content, words, 18 if emphasis else 16, "275e53" if emphasis else "75533f")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", ui.bold if emphasis else ui.regular)

func _day(days, id: String) -> int:
	var frame: Dictionary = days.wall.frames[slot]
	if frame.get("id") != id or frame.family != Wall.family(days) or Wall.unique(days.photos, id).is_empty(): return 0
	var day: int = Wall.subjects(days, id).day
	if not Wall.Diary._date_ok(day): return 0
	var leaf: Dictionary = days.diary.pages.get(day, {})
	if leaf.get("lines", []).is_empty() and leaf.get("photos", []).is_empty(): return 0
	# 旧档可能只保留照片编号。不同来源若把同一张指向两天，宁可不跳。
	for key in days.diary.pages:
		if key != day and id in days.diary.pages[key].photos: return 0
	for event in days.bonds.events:
		if event.photo == id and event.kind == "合影" and event.date != day: return 0
	return day

func _picture(ui, texture: Texture2D, id: String) -> void:
	if texture:
		var image := TextureRect.new()
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		image.custom_minimum_size.y = 182 if ui.phone else 196
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		image.texture = texture
		ui.content.add_child(image)
	else:
		_text(ui, "这台设备上没有可用的原图", true)
	var d = ui.sim.days
	var pic := Wall.unique(d.photos, id)
	if pic.is_empty(): return
	_text(ui, pic.label)
	var info := Wall.subjects(d, id)
	var names := PackedStringArray()
	for i in info.who: names.append(ui.sim.HEROES[i])
	var line := "、".join(names) if not names.is_empty() else ("没有伙伴入镜" if info.known else "旧照未记录入镜伙伴")
	var day := _day(d, id) if mode == "照片" else 0
	if day:
		var row: HBoxContainer = ui.bar(ui.content)
		var date: Label = ui.label(row, Wall.Diary.calendar(day), 18, "275e53")
		date.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var link := _button(ui, row, "翻到那天", "diary", {"id":id, "day":day})
		link.size_flags_horizontal = Control.SIZE_SHRINK_END
		_text(ui, line, true)
	else:
		_text(ui, (Wall.Diary.calendar(info.day) + "    " if info.day else "") + line, true)
	for event in d.bonds.events:
		if event.photo == id and event.kind == "合影" and event.date == info.day and Wall._mask(event.who) == Wall._mask(info.who):
			_text(ui, event.detail)
			break

func _photos(ui, state: Wall) -> void:
	var d = ui.sim.days
	if mode == "选照" and not d.photos.is_empty():
		index = clampi(index, 0, d.photos.size() - 1)
		var pic: Dictionary = d.photos[index]
		var data := View.source(ui.game, pic.id)
		_picture(ui, data.get("texture"), pic.id)
		var row: HBoxContainer = ui.bar(ui.content)
		_button(ui, row, "上一张", "browse", posmod(index - 1, d.photos.size())).disabled = d.photos.size() <= 1
		_text_index(ui, row, d.photos.size())
		_button(ui, row, "下一张", "browse", (index + 1) % d.photos.size()).disabled = d.photos.size() <= 1
		var at := state.position(pic.id)
		var label: String = "已在" + NAMES[at] if at >= 0 else "贴到" + NAMES[slot]
		_button(ui, ui.content, label, "pin", data.get("ref"), true).disabled = data.is_empty() or at >= 0
		return
	var row: HBoxContainer = ui.bar(ui.content)
	for i in 4:
		_button(ui, row, NAMES[i], "slot", i, i == slot)
	var frame: Dictionary = state.frames[slot]
	if frame.is_empty():
		_text(ui, "这里还空着", true)
		if d.photos.is_empty(): _text(ui, "在菜单里拍照，回来就能贴在这里。")
	else:
		var texture: Texture2D = ui.game.photo_wall.paper[slot].texture if ui.sim.actor().zone == 1 else View.source(ui.game, frame.id).get("texture")
		_picture(ui, texture, frame.id)
	if not d.photos.is_empty():
		row = ui.bar(ui.content)
		var occupied := state.position(d.photos.front().id)
		var recent := {} if occupied >= 0 else View.source(ui.game, d.photos.front().id)
		var text := "贴最近一张" if frame.is_empty() else "换成最近一张"
		if occupied >= 0: text = "近照在" + NAMES[occupied]
		elif recent.is_empty(): text = "近照缺图"
		_button(ui, row, text, "pin", recent.get("ref"), true).disabled = recent.is_empty() or occupied >= 0
		_button(ui, row, "从相册选", "browse", 0)
		if not frame.is_empty(): _button(ui, row, "取下", "remove")

func _text_index(ui, row: Control, count: int) -> void:
	var l: Label = ui.label(row, "%d / %d" % [index + 1, count], 17)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _toys(ui, state: Wall) -> void:
	var row: HBoxContainer = ui.bar(ui.content)
	for i in 2:
		var held: int = state.toys[i]
		_button(ui, row, ("左边" if i == 0 else "右边") + " · " + (Wall.SHORT[held] if held >= 0 else "空着"), "shelf", i, i == shelf)
	_text(ui, "相框下的小火车", true)
	for i in 4:
		if i % 2 == 0: row = ui.bar(ui.content)
		_button(ui, row, Wall.SHORT[i], "toy", i, state.toys[shelf] == i).disabled = i in state.toys
	if state.toys[shelf] >= 0:
		row = ui.bar(ui.content)
		if not ui.motion_off and ui.sim.actor().zone == 1 and ui.sim.pace > 0.:
			_button(ui, row, "轻轻转一转", "turn", null, true)
		_button(ui, row, "收起小物", "toy", -1)

func page(ui) -> void:
	var s = ui.sim
	var state: Wall = s.days.wall
	if not Wall.available(s):
		_text(ui, "空闲时再来看照片。")
		return
	if _owner != state.get_instance_id():
		reset()
		_owner = state.get_instance_id()
		# 同一住户关页重进保留手选。空墙仅预选沙发默认视角能看到的右下格，不贴图。
		if _selection_owner != _owner:
			_selection_owner = _owner
			slot = 3 if state.frames.all(func(f): return f.is_empty()) else maxi(0, state.frames.find({}))
		ui.game.photo_wall.invalidate()
	_revision = state.revision
	_actor = s.selected
	_epoch += 1
	ui.game.photo_wall.sync(ui.game)
	ui.badge.text = "客厅照片墙" if mode != "选照" else "选一张 · " + NAMES[slot]
	if mode != "选照":
		var row: HBoxContainer = ui.bar(ui.content)
		_button(ui, row, "墙上照片", "tab", "照片", mode == "照片")
		_button(ui, row, "小摆件", "tab", "摆件", mode == "摆件")
	if mode == "摆件": _toys(ui, state)
	else: _photos(ui, state)
	if message != "": _text(ui, message)
	if s.actor().zone != 1 and mode != "选照":
		_button(ui, ui.content, "去墙边 · 排在行程后", "walk")
