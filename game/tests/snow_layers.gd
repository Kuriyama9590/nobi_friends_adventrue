extends SceneTree
## 无头回归：生活场景的界面收起/展开、页面切换与室内外分层隔离。

var app
var ui
var sim
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", name)

func key(code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	app._unhandled_input(e)
	e.pressed = false
	app._input(e)

func place(place_name: String, other_zone: int, other_place: String = "") -> void:
	for i in 5:
		sim.clear(i)
	var spot: Array = sim.Plan.PLACES[place_name]
	var target: Dictionary = sim.people[0]
	target.zone = int(spot[0])
	target.p = sim.position_for(target.zone, Vector2(spot[1], spot[2]), 0)
	target.face = 0.0
	for i in range(1, 5):
		var person: Dictionary = sim.people[i]
		person.zone = other_zone
		var goal := Vector2(10.0 + i, 23.0)
		if other_place != "":
			var other: Array = sim.Plan.PLACES[other_place]
			goal = Vector2(other[1], other[2])
		person.p = sim.position_for(person.zone, goal, i)
		person.face = 0.0
	sim.selected = 0
	app._update_view()

func check_models(hero_visible: int, label: String) -> void:
	for i in 5:
		var expected: bool = i == hero_visible
		expect(app.art.models[i].is_visible_in_tree() == expected, "%s：角色模型 %d %s" % [label, i, "可见" if expected else "不可见"])

func check_ui() -> void:
	expect(ui.expanded == false, "默认菜单收起")
	expect(not ui.roster[0].is_visible_in_tree(), "默认成员栏隐藏")
	key(KEY_M)
	expect(ui.expanded == true, "M 展开菜单")
	expect(ui.roster[0].is_visible_in_tree(), "展开后成员栏可见")
	key(KEY_M)
	expect(ui.expanded == false, "再按 M 收起菜单")
	expect(not ui.roster[0].is_visible_in_tree(), "收起后成员栏隐藏")
	key(KEY_M)
	expect(ui.expanded == true, "M 再次展开菜单")
	key(KEY_ESCAPE)
	expect(ui.expanded == false, "Esc 收起展开的菜单")
	expect(not ui.roster[0].is_visible_in_tree(), "Esc 后成员栏隐藏")
	key(KEY_B)
	expect(ui.page == "背包", "B 只打开背包页")
	expect(not ui.expanded, "打开背包时菜单保持收起")
	expect(not ui.roster[0].is_visible_in_tree(), "背包页不显示成员栏")
	expect(ui.panel.is_visible_in_tree(), "背包页内容面板可见")
	key(KEY_ESCAPE)
	expect(ui.page == "", "Esc 关闭背包页")
	expect(not ui.expanded, "关闭页面后菜单仍收起")
	expect(not ui.roster[0].is_visible_in_tree(), "关闭页面后成员栏隐藏")
	expect(ui.visible, "H 前界面层可见")
	key(KEY_H)
	expect(not ui.visible, "H 隐藏整个界面层")
	key(KEY_H)
	expect(ui.visible, "再按 H 恢复整个界面层")

func check_home_1f(label: String, place_name: String, other_place: String) -> void:
	place(place_name, int(sim.Plan.PLACES[other_place][0]), other_place)
	var rooms: Node = app.art.rooms
	expect(not app.district.visible, label + "：室外场景 visible=false")
	expect(not app.district.is_visible_in_tree(), label + "：室外场景不可见")
	expect(rooms.is_visible_in_tree(), label + "：室内场景可见")
	expect(rooms.get_node("Lounge").is_visible_in_tree(), label + "：一楼折返梯 Lounge 可见")
	expect(not rooms.get_node("Upper").is_visible_in_tree(), label + "：二楼 Upper 隐藏")
	expect(not rooms.get_node("Train").is_visible_in_tree(), label + "：二楼小火车隐藏")
	for side in ["N", "W", "S", "E"]:
		expect(not rooms.get_node("Wall2" + side).is_visible_in_tree(), label + "：二楼独立墙体 Wall2" + side + " 隐藏")
	for layer in ["Quilts", "Folded", "Together", "Bundle", "Sleeping"]:
		expect(not rooms.get_node(layer).is_visible_in_tree(), label + "：二楼床品 " + layer + " 隐藏")
	var meal_served: bool = rooms.get_node("Served").is_visible_in_tree()
	expect(meal_served or rooms.get_node("Table").is_visible_in_tree(), label + "：一楼餐桌陈设可见")
	expect(not (meal_served and rooms.get_node("Table").is_visible_in_tree()), label + "：Served 与 Table 不重叠")
	check_models(0, label)

func check_home_2f(label: String, place_name: String, other_place: String) -> void:
	place(place_name, int(sim.Plan.PLACES[other_place][0]), other_place)
	var rooms: Node = app.art.rooms
	expect(not app.district.visible, label + "：室外场景 visible=false")
	expect(not app.district.is_visible_in_tree(), label + "：室外场景不可见")
	expect(rooms.is_visible_in_tree(), label + "：室内场景可见")
	expect(rooms.get_node("Lounge").is_visible_in_tree(), label + "：楼梯与一楼共用网格 Lounge 必须可见")
	expect(rooms.get_node("Upper").is_visible_in_tree(), label + "：二楼 Upper 可见")
	expect(rooms.get_node("Train").is_visible_in_tree(), label + "：二楼小火车可见")
	for side in ["N", "W", "S", "E"]:
		expect(not rooms.get_node("Wall1" + side).is_visible_in_tree(), label + "：一楼独立墙体 Wall1" + side + " 隐藏")
	expect(not rooms.get_node("Table").is_visible_in_tree(), label + "：一楼 Table 隐藏")
	expect(not rooms.get_node("Served").is_visible_in_tree(), label + "：一楼 Served 隐藏")
	check_models(0, label)

func check_arcade(label: String, place_name: String, other_place: String, floor_node: String, hidden_floor_node: String) -> void:
	place(place_name, int(sim.Plan.PLACES[other_place][0]), other_place)
	expect(app.district.is_visible_in_tree(), label + "：电玩城所在场景可见")
	expect(not app.art.rooms.is_visible_in_tree(), label + "：住宅室内隐藏")
	expect(app.district.get_node(floor_node).is_visible_in_tree(), label + "：当前楼层可见")
	expect(not app.district.get_node(hidden_floor_node).is_visible_in_tree(), label + "：另一楼层隐藏")
	expect(not app.district.get_node("House").is_visible_in_tree(), label + "：街景房屋隐藏")
	check_models(0, label)

func check_street(label: String, other_place: String) -> void:
	place("家门口", int(sim.Plan.PLACES[other_place][0]), other_place)
	expect(app.district.visible, label + "：室外场景 visible=true")
	expect(app.district.is_visible_in_tree(), label + "：室外场景恢复可见")
	expect(not app.art.rooms.is_visible_in_tree(), label + "：住宅室内隐藏")
	expect(app.district.get_node("House").is_visible_in_tree(), label + "：街景房屋恢复可见")
	expect(not app.art.rooms.get_node("Lounge").is_visible_in_tree(), label + "：一楼房间隐藏")
	expect(not app.art.rooms.get_node("Upper").is_visible_in_tree(), label + "：二楼房间隐藏")
	check_models(0, label)

func run() -> void:
	app = load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	ui = app.ui
	sim = app.sim
	check_ui()
	check_home_1f("住宅一楼", "客厅", "卧室")
	check_home_2f("住宅二楼", "卧室", "客厅")
	check_street("离开住宅回到街上", "卧室")
	check_arcade("电玩城一楼", "电玩城", "双鼓舞台", "Hall", "Music")
	check_arcade("电玩城二楼", "双鼓舞台", "电玩城", "Music", "Hall")
	check_street("离开电玩城回到街上", "双鼓舞台")
	print("SNOW_LAYERS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
