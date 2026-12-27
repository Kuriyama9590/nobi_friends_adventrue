extends SceneTree
## 真实住宅、角色和生活寻路。仅用内存快照，不启动生活主场景。
const Sim = preload("res://snow_street/life_state.gd")
const Furniture = preload("res://snow_street/family_furniture.gd")
const Art = preload("res://snow_street/family_furniture_art.gd")
const Menu = preload("res://snow_street/family_furniture_menu.gd")
const Cast = preload("res://nobi_study/friend_models.gd")
const Rooms = preload("res://snow_street/rooms.scn")
const District = preload("res://snow_street/district.scn")
var cases: int = 0
var failures: int = 0


class House extends Node3D:
	var sim
	var district: Node3D
	var interior: ShaderMaterial
	var art: Dictionary = {"models": [], "icons": [], "bags": [], "shadows": [], "ring": Node3D.new()}
	var eve := {"active": false}
	var ui := {"page": "", "motion_off": false}


class DailyFixture extends RefCounted:
	## 生产菜单的 _line 委托给 ui.daily._line，这里用同样的按钮行为做最小桩。
	var content: Control

	func _line(word: String, symbol: String, to: Callable, _detail := "", _first := false,
			parent: Control = null, _stamp: Control = null, _icon_size := 0.) -> Button:
		var b := Button.new()
		b.text = word
		b.pressed.connect(to)
		(content if parent == null else parent).add_child(b)
		return b


class MenuFixture extends RefCounted:
	var redraws: int = 0
	var trash: Array[Node] = []
	var frame := ScrollContainer.new()
	var content := VBoxContainer.new()
	var daily := DailyFixture.new()
	var menu
	var game
	var sim
	var phone: bool = false
	var page: String = ""

	func _init() -> void:
		frame.add_child(content)
		daily.content = content

	func label(parent: Node, text: String, _size: int, _color: String) -> Label:
		var line := Label.new()
		line.text = text
		parent.add_child(line)
		return line

	func button(parent: Node, text: String, callback: Callable, _active: bool) -> Button:
		var b := Button.new()
		b.text = text
		b.pressed.connect(callback)
		parent.add_child(b)
		return b

	func bar(parent: Node) -> HBoxContainer:
		var row := HBoxContainer.new()
		parent.add_child(row)
		return row

	func rebuild() -> void:
		redraws += 1
		if menu == null:
			return
		for child: Node in content.get_children():
			content.remove_child(child)
			trash.append(child)
		menu.page(self)

	func flush() -> void:
		for node: Node in trash:
			node.free()
		trash.clear()


func check(ok: bool, name: String) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("FAIL ", name)


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	run.call_deferred()


func run() -> void:
	var sim := Sim.new([])
	var state: Furniture = sim.days.furniture
	var first: Dictionary = state.save()
	check(state.has(0) and not state.has(1), "开局所有权")
	check(state.try_place(0, 0, 0) and state.save() == first, "预览不入账")
	check(state.commit() and state.placed[0] == Vector2i.ZERO, "摆放")
	check(state.try_place(0, 1, 1) and state.commit(), "移动和转向")
	check(state.collect(0) and state.has(0) and state.placed.is_empty(), "收回")
	check(state.undo() and state.placed[0] == Vector2i.ONE, "撤销收回")
	check(state.undo() and state.placed[0] == Vector2i.ZERO, "撤销移动")
	check(not state.buy(sim, 1), "未解锁")
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.days.purse.coins = 1
	check(not state.buy(sim, 1) and sim.days.purse.coins == 1, "余额不足")
	sim.days.purse.coins = 12
	for i: int in range(1, 4):
		check(state.try_place(i, 0, 0) and not state.commit(), "未购买只预览")
		check(state.buy(sim, i) and state.commit(), "购买并放置")
		check(not state.buy(sim, i), "禁止重复扣款")
	check(sim.days.purse.coins == 3, "余额")
	var saved: Dictionary = state.save()
	var copy := Furniture.new()
	check(copy.restore(saved) and copy.save() == saved, "存读")
	var days := Sim.Days.new()
	var data: Dictionary = sim.days.save()
	check(days.restore(data) and days.furniture.save() == saved, "生活存档回读")
	data.erase("furniture")
	check(days.restore(data) and days.furniture.save() == first, "旧档默认家具")
	for bad: Variant in [null, {}, {"version": 2, "placed": {}, "owned": 1},
			{"version": 1, "placed": {1: Vector2i.ZERO}, "owned": 1},
			{"version": 1, "placed": {0: Vector2i(2, 0)}, "owned": 1},
			{"version": 1, "placed": {0: Vector2i(0, 2)}, "owned": 1},
			{"version": 1, "placed": {0: [0, 1]}, "owned": 1},
			{"version": 1, "placed": {}, "owned": 31}]:
		check(not copy.restore(bad) and copy.save() == saved, "坏档原子拒绝")
	for who: int in 5:
		sim.people[who].zone = 1
		sim.people[who].p = Sim.PARTY[who]
		for door: Vector2 in [Vector2(6, 1.18), Vector2(17, 8.85), Vector2(14, 12.9)]:
			var path: PackedVector2Array = sim.nav.solve(1, Furniture.LANDINGS[who], door)
			check(not path.is_empty() and path[-1] == door, "各座位可达门口")
	sim.story = 1.
	check(not state.sit(sim, true) and sim.people[0].tasks.is_empty(), "剧情保护")
	sim.story = 0.
	sim.queue(2, 1, Vector2(6, 1.18), "已有任务")
	check(not state.sit(sim, true) and sim.people[2].tasks.size() == 1 and sim.people[0].tasks.is_empty(), "已有任务保护")
	sim.clear(2)
	sim.days.habits.invite = {"lead": 2, "mate": 0}
	check(not state.sit(sim, true) and sim.people[0].tasks.is_empty(), "保留伙伴邀约")
	sim.days.habits.invite.clear()
	sim.days.bonds.invite = {"lead": 1, "mate": 2}
	check(not state.sit(sim, true) and sim.people[1].tasks.is_empty(), "保留共同回忆邀约")
	sim.days.bonds.invite.clear()
	check(state.sit(sim, true), "五人落座")
	# 实际步行经过餐桌和沙发侧面的转角。等所有人到座后再测坐稳姿态。
	for tick: int in 92:
		sim.update(.06, Vector2.ZERO, true)
	for who: int in 5:
		check(state.seated(sim, who) == who, "落座 %d" % who)
		check(sim.nav.allows(1, sim.people[who].p), "落座时逻辑位置合法")
	check(not state.sit(sim), "重复落座被拒绝")
	check(sim.teams == [[0, 1, 2, 3, 4]], "队伍不变")
	var house := House.new()
	house.district = District.instantiate()
	var rooms := Rooms.instantiate()
	rooms.name = "Rooms"
	house.add_child(rooms)
	house.interior = (rooms.get_node("Lounge/Batch0") as MultiMeshInstance3D).material_override
	house.sim = sim
	for who: int in 5:
		var model := Cast.make(who)
		house.add_child(model)
		house.art.models.append(model)
		for key: String in ["shadows", "bags", "icons"]:
			house.art[key].append(Node3D.new())
	root.add_child(house)
	var art := Art.new()
	art.install(house)
	art.install(house)
	check(art.pieces.size() == 4 and art.root.get_parent() == rooms.get_node("Lounge"), "几何挂载")
	for item: int in 4:
		check(art.pieces[item].visible and art.pieces[item].get_child_count() > 0, "模型 %d" % item)
		for place: int in 2:
			for direction: int in Furniture.ITEMS[item][3]:
				house.ui.page = Furniture.PAGE
				check(state.try_place(item, place, direction), "合法位置和角度")
				art.update(house)
				check(art.pieces[item].position == Art.ANCHORS[item][place], "预览对应模型")
		state.cancel_preview()
		art.update(house)
	for who: int in 5:
		var expected: Vector3 = Furniture.SEATS[who]
		if who < 2:
			expected.y += .048
		check(house.art.models[who].position.is_equal_approx(expected), "实际坐姿 %d" % who)
	for dusk: float in [0., .17]:
		house.interior.set_shader_parameter("night", dusk)
		art.update(house)
		check(art.pieces[0].get_child(0).material_override == house.interior, "日夜共用材质")
	house.ui.page = Furniture.PAGE
	state.try_place(1, 1, 2)
	art.update(house)
	check(art.pieces[1].position == Art.ANCHORS[1][1] and state.save() == saved, "预览位置")
	house.ui.page = ""
	art.update(house)
	check(state.preview.is_empty() and art.pieces[1].position == Art.ANCHORS[1][0], "关页取消预览")
	var menu := Menu.new()
	var ui := MenuFixture.new()
	ui.menu = menu
	ui.game = house
	ui.sim = sim
	ui.page = Furniture.PAGE
	for phone: bool in [false, true]:
		ui.phone = phone
		state.section = ""
		state.message = ""
		menu.page(ui)
		var lounge := ui.content.find_children("*", "Button", true, false)
		check(lounge.any(func(b: Button): return b.text == "布置客厅"), "客厅页布置入口")
		for b: Button in lounge:
			if b.text == "布置客厅":
				b.pressed.emit()
		ui.flush()
		var buttons := ui.content.find_children("*", "Button", true, false)
		var names := buttons.map(func(b: Button): return b.text)
		check(buttons.size() >= 6 and "雪花小地毯" in names and "伙伴相框" in names
				and "摆绘本和玩偶" in names and "回到客厅" in names, "布置清单部件齐全")
		for b: Button in buttons:
			if b.text == "雪花小地毯":
				b.pressed.emit()
		ui.flush()
		buttons = ui.content.find_children("*", "Button", true, false)
		check(buttons.any(func(b: Button): return b.text == "转向"), "摆放页转向按钮")
		for b: Button in buttons:
			if b.text == "转向":
				b.pressed.emit()
		ui.flush()
		check(state.preview.has(1) and ui.redraws > 0, "转向进预览")
		state.cancel_preview()
		for child: Node in ui.content.get_children():
			child.free()
	ui.frame.free()
	for key: String in ["shadows", "bags", "icons"]:
		for node: Node3D in house.art[key]:
			node.free()
	house.art.ring.free()
	house.district.free()
	house.free()
	for tick: int in 210:
		sim.update(.06, Vector2.ZERO, true)
	for who: int in 5:
		check(state.seated(sim, who) < 0 and sim.people[who].tasks.is_empty(), "离座")
	sim.teams = [[0], [1], [2], [3], [4]]
	sim.people[1].auto = true
	sim.people[1].next_idle = sim.time + 6.
	sim.days.habits.invite = {"lead": 1, "mate": 0}
	state.update(sim, .06)
	check(sim.people[1].tasks.is_empty(), "邀约优先于自主坐下")
	sim.days.habits.invite.clear()
	state.update(sim, .06)
	check(sim.people[1].tasks.size() == 1 and sim.people[1].tasks[0].item == "家居落座", "伙伴主动坐下")
	sim.cancel(false)
	sim.clear(1)
	state.update(sim, .06)
	check(sim.people[1].tasks.is_empty(), "主动坐下有间隔")
	print("snow_family_furniture cases=", cases, " failures=", failures)
	quit(0 if failures == 0 else 1)
