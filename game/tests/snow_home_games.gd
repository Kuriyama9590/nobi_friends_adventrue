extends SceneTree
## 只使用生活模拟、室内寻路和内存存档。不得启动真实生活场景。
const Sim = preload("res://snow_street/life_state.gd")
const Games = preload("res://snow_street/home_games.gd")
const Menu = preload("res://snow_street/home_games_menu.gd")
const GameArt = preload("res://snow_street/home_games_art.gd")
var cases: int = 0
var failures: int = 0


class GameDays extends "res://snow_street/winter_days.gd":
	# 主会话接入前也可以单独运行接口测试。
	var fixture := Games.new()

	func _get(property: StringName) -> Variant:
		return fixture if property == &"games" else null


class App extends RefCounted:
	var sim: Sim
	var tale: Dialogue
	var eve := {"active": false}
	var snapping: bool = false
	var art := {"moments": {"petting": false}, "models": [], "icons": [], "shadows": [], "bags": []}
	var contact := {"rubbing": false}
	var arcade := {"active": false}
	var workshop := {"active": false}
	var outing := {"active": false}
	var yard := {"active": false}
	var fitting := {"active": false}
	var ui := {"page": "", "motion_off": true}
	var camera: Camera3D

	func confirming_save() -> bool:
		return false


class Screen extends CanvasLayer:
	var content := VBoxContainer.new()
	var game: App
	var page: String = ""
	var phone: bool = false
	var expanded: bool = false
	var compact := Button.new()
	var invite_button := Button.new()
	var notice_text: String = ""

	func label(parent: Node, text: String, _size: int, _color: String) -> Label:
		var child := Label.new()
		parent.add_child(child)
		child.text = text
		return child

	func bar(parent: Node) -> HBoxContainer:
		var child := HBoxContainer.new()
		parent.add_child(child)
		return child

	func button(parent: Node, text: String, action: Callable, _main: bool, _size: int = 16) -> Button:
		var child := Button.new()
		child.text = text
		parent.add_child(child)
		child.pressed.connect(action)
		return child

	func show_page(name: String) -> void:
		page = name

	func notice(text: String) -> void:
		notice_text = text

	func rebuild() -> void:
		pass


class Dialogue extends RefCounted:
	var displaying: bool = false

	func visible() -> bool:
		return displaying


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


func household() -> Sim:
	var sim := Sim.new([])
	sim.days = GameDays.new()
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.teams = [[3, 1], [0, 2, 4]]
	for i: int in 5:
		sim.people[i].p = Sim.PARTY[i]
		sim.people[i].zone = 1
		sim.people[i].auto = i % 2 == 0
	return sim


func advance(sim: Sim, games: Games, frames: int) -> void:
	for i: int in frames:
		sim.update(.06, Vector2.ZERO, true)
		if not Sim.Days.FAMILY.has("games") or sim.days.get("games") != games:
			games.update(sim, .06)


func arrival(sim: Sim, games: Games) -> bool:
	for i: int in 450:
		advance(sim, games, 1)
		if not games.active() or games.session.ready:
			break
	return games.active() and games.session.ready


func walk(sim: Sim, games: Games, who: int) -> bool:
	var place: Array = Games.SPOTS[games.session.spots[games.session.order.find(who)]]
	sim.order(place[0], place[1], "走去找人")
	for i: int in 450:
		advance(sim, games, 1)
		if not games.active() or sim.actor().tasks.is_empty():
			break
	return games.active() and games.target(sim) == who


func run() -> void:
	var sim := household()
	var games: Games = sim.days.get("games")
	var groups: Array = sim.teams.duplicate(true)
	var flags: Array = sim.people.map(func(p: Dictionary) -> bool: return p.auto)
	var initial: Dictionary = games.save()
	check(Menu.new().shortcut == null and GameArt.new().seen.is_empty(), "界面和表现入口")
	for i: int in Games.SPOTS.size():
		var place: Array = Games.SPOTS[i]
		check(sim.nav.allows(place[0], place[1]), "藏身点脚下 %d" % i)
		var path: PackedVector2Array = sim.nav.solve(place[0], place[1], Sim.Plan.door(2, place[0]))
		check(not path.is_empty() and path[-1] == Sim.Plan.door(2, place[0]), "通往楼梯 %d" % i)
	sim.queue(1, 1, Vector2(6., 1.18), "原有任务")
	check(not games.start(sim) and sim.people[1].tasks.size() == 1 and sim.teams == groups, "不抢任务")
	sim.clear(1)
	sim.days.habits.invite = {"lead": 2, "mate": 3}
	check(not games.start(sim) and games.save() == initial, "不抢邀约")
	sim.days.habits.invite.clear()
	sim.story = 3.
	check(not games.start(sim), "剧情期间拒绝开局")
	sim.story = 0.
	check(games.start(sim) and not games.start(sim), "开始和重复开始")
	if not games.active():
		quit(1)
		return
	var order: Array = games.session.order.duplicate()
	var stages: Array = games.session.spots.duplicate()
	check(order.size() == 4 and stages.size() == 4 and sim.teams == Games.SOLO, "四只分散藏好")
	check(not games.discover(sim) and games.session.found.is_empty(), "未藏好不能找")
	var before: Dictionary = games.save()
	var copy := Games.new()
	check(copy.restore(before) and copy.save() == before, "藏好途中存读")
	for update: Dictionary in [{"order": [1, 1, 2, 3]}, {"spots": [0, 0, 2, 3]}, {"found": [0]},
			{"groups": [[0, 1, 1, 3, 4]]}, {"auto": [true]}, {"start": [1, Vector2.INF]}]:
		var bad: Dictionary = before.duplicate(true)
		bad.session.merge(update, true)
		check(not copy.restore(bad) and copy.save() == before, "异常档案不可污染进度")
	check(arrival(sim, games), "实际跨层藏好")
	if not games.active():
		print("stopped ", games.message)
		quit(1)
		return
	check(not games.discover(sim) and not games.session.moved, "原地不能找")
	check(games.clue(sim).contains(sim.HEROES[order[0]]), "性格线索")
	var menu := Menu.new()
	var ui := Screen.new()
	var dialogue := Dialogue.new()
	ui.game = App.new()
	ui.game.sim = sim
	ui.game.tale = dialogue
	var actors := Node3D.new()
	root.add_child(actors)
	ui.game.camera = Camera3D.new()
	actors.add_child(ui.game.camera)
	ui.game.camera.position = Vector3(4., 9., 8.)
	for n: int in 5:
		var model := Sim.Cast.make(n)
		actors.add_child(model)
		ui.game.art.models.append(model)
		for key: String in ["icons", "shadows", "bags"]:
			var node := Node3D.new()
			actors.add_child(node)
			ui.game.art[key].append(node)
	var visual := GameArt.new()
	visual.install(ui.game)
	visual.update(ui.game)
	check(not ui.game.art.models[order[0]].visible and ui.game.art.models[sim.selected].visible, "藏身只影响伙伴")
	ui.invite_button.hide()
	menu.hud(ui)
	check(menu.shortcut.visible and not menu.local(ui), "菜单入口和远处 F 让行")
	ui.page = Games.PAGE
	menu.page(ui)
	check(ui.content.find_children("*", "Button", true, false).size() >= 2, "进度页可继续和结束")
	ui.page = ""
	for i: int in order.size():
		var who: int = order[i]
		check(walk(sim, games, who), "主动走近 %d" % who)
		if not games.active():
			quit(1)
			return
		# 正常角色绘制会在每帧重置可见性，再由躲猫猫表现层隐藏远处伙伴。
		for model: Node3D in ui.game.art.models:
			model.show()
		visual.update(ui.game)
		check(ui.game.art.models[who].visible and not ui.game.art.icons[who].visible, "走近才露面")
		sim.pace = 0.
		check(not games.discover(sim), "暂停不推进")
		sim.pace = 1.
		dialogue.displaying = true
		check(not menu.local(ui), "不盖对白")
		dialogue.displaying = false
		check(menu.local(ui) and not menu.local(ui), "按键只认一次 %d" % who)
		visual.update(ui.game)
		if i == 0:
			var cfg := ConfigFile.new()
			cfg.set_value("life", "games", games.save())
			var restored := ConfigFile.new()
			check(restored.parse(cfg.encode_to_text()) == OK, "内存序列化")
			check(games.restore(restored.get_value("life", "games")) and games.session.found == [who], "中局继续")
	check(not games.active() and games.wins == 1 and sim.teams == groups, "结束恢复队伍")
	check(sim.people.map(func(p: Dictionary) -> bool: return p.auto) == flags, "恢复自由活动")
	var page: Dictionary = sim.days.diary.pages.get(sim.days.diary.day(sim), {})
	check(page.get("lines", []).size() == 1 and page.lines[0].kind == "躲猫猫" and page.lines[0].who.size() == 5, "结局记日记")
	check(not games.cancel(sim) and page.lines.size() == 1, "重复结束不记账")
	menu.hud(ui)
	check(not menu.shortcut.visible, "结束后收起快捷入口")
	ui.content.free()
	ui.invite_button.free()
	ui.compact.free()
	ui.free()
	actors.free()
	sim = household()
	check(games.start(sim) and games.session.order != order and games.session.spots != stages, "换伙伴与位置")
	for i: int in 150:
		advance(sim, games, 1)
		if sim.people.any(func(p: Dictionary) -> bool: return p.stair >= 0.):
			break
	check(sim.people.any(func(p: Dictionary) -> bool: return p.stair >= 0.), "途中跨层")
	var transfer := ConfigFile.new()
	transfer.set_value("life", "games", games.save())
	transfer.set_value("life", "people", sim.people)
	transfer.set_value("life", "teams", sim.teams)
	var reloaded := ConfigFile.new()
	check(reloaded.parse(transfer.encode_to_text()) == OK, "楼梯中途序列化")
	var mid := household()
	mid.people = reloaded.get_value("life", "people")
	mid.teams = reloaded.get_value("life", "teams")
	for person: Dictionary in mid.people:
		person.path = PackedVector2Array()
	var restored_game: Games = mid.days.get("games")
	check(restored_game.restore(reloaded.get_value("life", "games")) and arrival(mid, restored_game), "楼梯中途回读并继续藏好")
	check(restored_game.cancel(mid) and mid.teams == groups, "恢复后中止")
	check(games.cancel(sim) and sim.teams == groups and sim.days.diary.pages.is_empty(), "中止不记账")
	for person: Dictionary in sim.people:
		check(person.stair < 0. or not person.tasks.is_empty(), "过梯保留任务")
		if person.stair >= 0.:
			check(person.tasks[0].label == Games.RETURN_JOB and sim.nav.allows(person.tasks[0].z, person.tasks[0].goal), "出口目标安全")
	advance(sim, games, 280)
	for person: Dictionary in sim.people:
		check(person.stair < 0. and sim.nav.allows(person.zone, person.p), "结束后脚下安全")
	sim = household()
	check(games.start(sim), "退出轮次")
	sim.order(0, Vector2(14., 15.65), "出门")
	advance(sim, games, 1)
	check(not games.active() and sim.actor().tasks[0].label == "出门" and sim.teams == groups, "出门保留原指令")
	sim = household()
	check(games.start(sim), "重开后切换角色")
	sim.select(3)
	advance(sim, games, 1)
	check(not games.active() and sim.selected == 3 and sim.teams == groups, "换人中止")
	sim = household()
	check(games.start(sim), "外部任务打断")
	sim.queue(2, 1, Vector2(6., 1.18), "接下原任务")
	advance(sim, games, 1)
	check(not games.active() and sim.people[2].tasks.size() == 1 and sim.people[2].tasks[0].label == "接下原任务", "保留新增任务")
	sim = household()
	check(games.start(sim), "剧情打断")
	sim.story = 9.
	advance(sim, games, 1)
	check(not games.active() and sim.story > 8. and sim.people.all(func(p: Dictionary) -> bool: return p.tasks.is_empty()), "不清空剧情")
	print("snow_home_games cases=", cases, " failures=", failures)
	quit(0 if failures == 0 else 1)
