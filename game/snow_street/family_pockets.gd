extends RefCounted
## 随身包、公用收纳与家里的小目标。只有点击物品行的动作才会动库存。
const Icon = preload("res://snow_street/daily_icons.gd")
const Warm = preload("res://snow_street/ui/warm_ui.gd")
const Catalog = preload("res://snow_street/shop_catalog.gd")
const Savings = preload("res://snow_street/family_savings.gd")
const GROUPS := ["软装", "冬装", "纪念品", "奖券"]
var menu
var sim
var ledger: Savings
var picker := ""
var group := ""
var tips := false
var sheet := 0
var owner := -1


func reset() -> void:
	picker = ""
	group = ""
	tips = false
	sheet = 0
	owner = -1


func _fold(key: String, value: String) -> void:
	set(key, "" if get(key) == value else value)
	menu.rebuild()


func _line(word: String, symbol: String, action: Callable, note := "", active := false, in_row: Control = null) -> Button:
	return menu.daily._line(word, symbol, action, note, active, in_row)


func _note(words: String) -> void:
	menu.daily._note(words)


func _tag(parent: Control, text: String, action: Callable, strong := false) -> Button:
	var b: Button = menu.button(parent, text, action, strong, 16)
	Warm.dress_button(b, "tab_on" if strong else "tab_off", 22 if menu.phone else 18, 64 if menu.phone else 44, menu.phone)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = 1.0
	return b


func _switch(index: int, destination: bool) -> void:
	if destination:
		if index == menu.origin:
			menu.origin = menu.dest
		menu.dest = index
	else:
		if index == menu.dest:
			menu.dest = menu.origin
		menu.origin = index
	picker = ""
	menu.rebuild()


func _other(destination: bool) -> void:
	var current: int = menu.dest if destination else menu.origin
	var list: Array[int] = []
	for index in 8:
		if not destination and index in [sim.selected, 5]:
			continue
		if destination and index == menu.origin:
			continue
		list.append(index)
	var row: HBoxContainer
	for i in list.size():
		if i % 3 == 0:
			row = menu.bar(menu.content)
		var index := list[i]
		_tag(row, menu.BOXES[index], _switch.bind(index, destination), index == current)
	_note("离得远也能先看看。递东西和吃东西时，要走近对应的位置。")


func _sign(item: String) -> String:
	if item in ["苹果", "草莓", "红提", "花束", "盆栽"]: return "花草"
	if item in ["胡萝卜", "南瓜", "土豆", "番茄"]: return "菜园"
	if item in ["热可可", "热牛奶", "牛奶", "茶叶", "草莓牛奶"]: return "喝茶"
	if item == "鲜鱼": return "钓鱼"
	if item == "洗衣液": return "清洁"
	return "餐点" if Catalog.is_food(item) else "礼物"


func _contents() -> void:
	var source: HBoxContainer = menu.bar(menu.content)
	for index: int in [sim.selected, 5]:
		_tag(source, menu.BOXES[index], _switch.bind(index, false), index == menu.origin)
	var other: String = "其他位置" if menu.origin in [sim.selected, 5] else menu.BOXES[menu.origin]
	_tag(source, other, _fold.bind("picker", "origin"), picker == "origin" or menu.origin not in [sim.selected, 5])
	if picker == "origin": _other(false)
	var box: Dictionary = sim.bag.items(menu.origin)
	# 便当登记在厨房账本里。切换随身包时，饭盒也跟着换，不把它算进公共包。
	var person: bool = menu.origin in range(5)
	var lunch: bool = person and sim.days.kitchen.packs.any(func(item):
		return item.who == menu.origin and item.box != "留饭")
	if box.is_empty() and not lunch:
		var owner_name: String = menu.BOXES[menu.origin]
		var card := Warm.section_box(menu.content, "mint_card", 18)
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 8)
		card.add_child(inner)
		var art_row := HBoxContainer.new()
		art_row.add_theme_constant_override("separation", 14)
		inner.add_child(art_row)
		var bag_host := Control.new()
		bag_host.custom_minimum_size = Vector2(68, 68)
		art_row.add_child(bag_host)
		Icon.new().attach(bag_host, "背包", 64, 0)
		var copy := VBoxContainer.new()
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
		copy.add_theme_constant_override("separation", 4)
		art_row.add_child(copy)
		var title: Label = menu.label(copy, (owner_name + " 的随身包" if menu.origin < 5 else owner_name) + "里还空着", 23 if menu.phone else 21, "2A513B")
		title.add_theme_font_override("font", Warm.title_font())
		var sub: Label = menu.label(copy, "从冰箱或餐桌装点吃的，路上随手分享。", 19 if menu.phone else 17, "5A6E62")
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	elif not box.is_empty():
		menu.header("转交到")
		var destination: HBoxContainer = menu.bar(menu.content)
		_line(menu.BOXES[menu.dest], "伙伴" if menu.dest < 5 else "背包", _fold.bind("picker", "dest"),
				"点这里换位置" if menu.accessible(menu.dest) else "还要走近些", false, destination)
		if picker == "dest": _other(true)
		for item: String in box:
			var row: HBoxContainer = menu.bar(menu.content)
			row.add_theme_constant_override("separation", 12)
			var d := 54 if menu.phone else 44
			var mark := Control.new()
			mark.custom_minimum_size = Vector2(d, d)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(mark)
			Icon.new().attach(mark, _sign(item), d, 0)
			var label: Label = menu.label(row, item + " × " + str(box[item]), 20 if not menu.phone else 24, "4A3525")
			label.add_theme_font_override("font", Warm.title_font())
			var harvested:int=sim.bag.harvested(menu.origin,item)
			if harvested>0:label.text+="\n"+("岸钓" if item=="鲜鱼" else "后院")+" × "+str(harvested)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			label.custom_minimum_size.x = 240 if menu.phone else 159
			_tag(row, "转交", menu.transfer.bind(item, false))
			if Catalog.is_food(item):
				_tag(row, "吃", menu.transfer.bind(item, true), true)
	if person and not sim.days.kitchen.packs.is_empty():
		menu.kitchen_menu.packed_page(menu, menu.origin)
	var go: HBoxContainer = menu.bar(menu.content)
	go.add_theme_constant_override("separation", 12)
	var fr: Button = _line("去冰箱", "冰箱", menu.travel.bind("冰箱"), "", false, go)
	var tb: Button = _line("去餐桌", "餐点", menu.travel.bind("餐桌"), "", false, go)
	fr.custom_minimum_size.y = 62 if menu.phone else 56
	tb.custom_minimum_size.y = fr.custom_minimum_size.y


func _choose(key: String) -> void:
	if ledger.choose(sim, key):
		group = ""
		menu.content.get_parent().scroll_vertical = 0
	menu.rebuild()


func _where(key: String) -> void:
	if key in Savings.FURNITURE:
		if sim.actor().zone == 1: menu.show_page("家居布置")
		else: menu.travel("客厅")
	elif key.begins_with("coat"):
		menu.show_page("衣橱")
	elif key == "nightlight":
		menu.travel("兑换台")
	else:
		menu.section_name = "家居"
		menu.show_page("手帐")


func _choose_group() -> void:
	var bar: HBoxContainer = menu.bar(menu.content)
	for name: String in GROUPS:
		_tag(bar, name, _fold.bind("group", name), group == name)
	if group == "": return
	var found := false
	for key: String in Savings.GOALS:
		if group == "软装" and key not in Savings.FURNITURE: continue
		if group == "冬装" and not key.begins_with("coat"): continue
		if group == "纪念品" and key not in sim.days.USE: continue
		if group == "奖券" and key != "nightlight": continue
		var data := ledger.item(sim, key)
		if data.owned or key == ledger.goal: continue
		found = true
		_line(data.title, data.icon, _choose.bind(key), "%d %s" % [data.cost, data.unit])
	if not found: _note("这一栏都已经挑过啦。")


func _how() -> void:
	tips = not tips
	menu.rebuild()


func _progress(data: Dictionary) -> void:
	var label: Label = menu.label(menu.content, "想攒给　" + data.title, 20, "2e6454")
	label.add_theme_font_override("font", menu.bold)
	var track := ProgressBar.new()
	track.show_percentage = false
	track.max_value = data.cost
	track.value = data.cost if data.owned else data.cost - data.left
	track.custom_minimum_size.y = 15 if menu.phone else 11
	for key: String in ["background", "fill"]:
		var style: StyleBoxFlat = menu.style("eadcc4" if key == "background" else "70b993", 0)
		style.set_corner_radius_all(10)
		style.set_border_width_all(0)
		track.add_theme_stylebox_override(key, style)
	menu.content.add_child(track)
	if data.owned:
		_note("已经带回家了。再挑一件喜欢的吧。")
	else:
		var suffix: String = "攒够啦" if data.left == 0 else "还差 %d %s" % [data.left, data.unit]
		_note("%s　%d %s　·　%s" % [Savings.TRACKS[data.currency], data.cost, data.unit, suffix])
		_line(data.title, data.icon, _where.bind(data.key), "去看看", true)
		_note(data.where)
	_tag(menu.content, "先放下这个心愿", _choose.bind(""))


func _wallet() -> void:
	var totals := PackedStringArray()
	for i in [Savings.CARROTS, Savings.TICKETS]:
		totals.append("%s %d" % [Savings.TRACKS[i], Savings.balance(sim, i)])
	var text: Label = menu.label(menu.content, "     ".join(totals), 19, "245546")
	text.add_theme_font_override("font", menu.bold)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.y = 62 if menu.phone else 49
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if sim.days.purse.unlocked:
		if ledger.goal != "": _progress(ledger.item(sim, ledger.goal))
		_note("挑一件想攒的东西。只记心愿，随时能换。")
		_choose_group()
	_line("从哪里攒", "来信", _how, "收起" if tips else "看看玩法")
	if tips:
		_note("买菜、挑衣服、添家具和纪念品都用萝卜币。帮街坊做委托、周末卖菜和手作，都能攒到。")
		if sim.days.purse.unlocked:
			_note("每道新菜头一回两只以上一起分着吃，得 %d 枚萝卜币。街坊来信写的报酬已含额外的 %d 枚。抓到娃娃得 2 枚，气垫球获胜或打鼓拿到奖券得 4 枚。" % [sim.days.Purse.COURSE_REWARD, sim.days.Purse.ERRAND_REWARD])
		_note("电玩城小游戏能赢奖券。攒满 6 张，到兑换台换一盏雪花小夜灯。")


func _turn(index: int) -> void:
	sheet = index
	menu.content.get_parent().scroll_vertical = 0
	menu.rebuild()


func _tastings() -> void:
	var count := ledger.plates.size()
	_note("已经一起尝过 %d 道新菜。大家分着吃，每道菜头一回可以攒 %d 枚萝卜币。" % [count, sim.days.Purse.COURSE_REWARD])
	_line("家庭厨房", "家庭厨房", menu.show_page.bind("家庭厨房"), "再做一道", true)
	if count == 0: return
	sheet = clampi(sheet, 0, (count - 1) / 8)
	for i in range(sheet * 8, mini(count, sheet * 8 + 8)):
		var dish := ledger.plates[count - 1 - i]
		var row: HBoxContainer = menu.bar(menu.content)
		var mark := Control.new()
		var d := 47 if menu.phone else 37
		mark.custom_minimum_size = Vector2(d, d)
		row.add_child(mark)
		Icon.new().attach(mark, _sign(dish), d, 0)
		var name: Label = menu.label(row, dish, 18, "36584f")
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if count > 8:
		var row: HBoxContainer = menu.bar(menu.content)
		if sheet > 0: _tag(row, "上一页", _turn.bind(sheet - 1))
		if (sheet + 1) * 8 < count: _tag(row, "下一页", _turn.bind(sheet + 1))


func show(menu_ui) -> void:
	menu = menu_ui
	sim = menu.sim
	ledger = sim.days.savings
	if owner != sim.selected:
		if owner >= 0:
			menu.origin = sim.selected
			menu.dest = 5
			picker = ""
		owner = sim.selected
	menu.daily._start(menu)
	var tabs := ["物品", "攒一攒"]
	if sim.days.purse.unlocked: tabs.append("尝鲜簿")
	if menu.daily.pocket_tab not in tabs: menu.daily.pocket_tab = "物品"
	menu.daily._tabs("pocket_tab", tabs)
	match menu.daily.pocket_tab:
		"物品": _contents()
		"攒一攒": _wallet()
		"尝鲜簿": _tastings()
