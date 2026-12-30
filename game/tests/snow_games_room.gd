extends SceneTree
## 只在隔离目录跑生活场景和模拟时钟。节点变换能核对停靠及回应，不能代替静音盲审。
const Life = preload("res://snow_street/life.tscn")
const Sim = preload("res://snow_street/life_state.gd")
const Games = preload("res://snow_street/home_games.gd")
const PROGRAM := {"shows": 2, "player": 0, "leads": [2, 4], "hits": [7, 8, 12]}
var checks := 0
var failures := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "/builds/verify/" not in OS.get_user_data_dir().replace("\\", "/"):
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok


func press(ui, word: String) -> bool:
	for button: Button in ui.content.find_children("*", "Button", true, false):
		if button.visible and not button.disabled and button.text == word:
			button.pressed.emit()
			return true
	return false


func household() -> Sim:
	var sim := Sim.new([])
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.teams = [[0, 1], [2, 3, 4]]
	for i in 5:
		sim.people[i].zone = 1
		sim.people[i].p = Sim.PARTY[i]
	return sim


func until(sim: Sim, done: Callable, limit := 600) -> bool:
	for i in limit:
		sim.update(.06, Vector2.ZERO, true)
		if done.call():
			return true
	return false


func idle(sim: Sim) -> bool:
	return until(sim, func(): return sim.people.all(Games.Choices.free_to_play), 1800)


func reread(sim: Sim) -> Sim:
	var copy := Sim.new([])
	var cfg := ConfigFile.new()
	check(cfg.parse(sim.snapshot().encode_to_text()) == OK and copy.read_config(cfg), "整档回读")
	return copy


func train(game) -> void:
	var sim: Sim = game.sim
	var ui = game.ui
	var games := sim.days.games
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
		sim.people[i].zone = 1
		sim.people[i].p = Sim.PARTY[i]
	sim.teams = [[0, 1], [2, 3, 4]]
	sim.select(0)
	var shop := Games.TOY_SHOP
	for i in [0, 1]:
		sim.people[i].zone = shop
		sim.people[i].p = sim.position_for(shop, Sim.Plan.Shops.landing(shop), i)
	check(games.ride_action(sim, true) == Games.Ride.NONE and not ui.games_menu.local(ui), "未买不抢柜台 F")
	var money := sim.bag.money
	ui.purchase(Games.TOY, "咔嗒玩具屋")
	check(idle(sim) and sim.bag.money == money - 22 and sim.bag.quantity(0, Games.TOY) == 1, "到柜台付一次钱")
	game._update_view()
	ui.render()
	var shortcut: Button = ui.games_menu.shortcut
	if not check(shortcut.visible and "二楼游戏室" in shortcut.text and not ui.games_menu.local(ui), "购买后提示回家、F 仍归商店"):
		print("shop ", sim.actor(), " ", shortcut.text, " ", ui.page, " ", sim.message)
		return
	shortcut.pressed.emit()
	check(sim.actor().tasks.size() == 1 and sim.people[1].tasks.size() == 1, "身边同队伙伴同行")
	var zones := [shop]
	var stairs := false
	for i in 1800:
		sim.update(.06, Vector2.ZERO, true)
		if sim.actor().zone != zones.back():
			zones.append(sim.actor().zone)
		stairs = stairs or sim.actor().stair >= 0.
		if Games.Choices.free_to_play(sim.actor()) and Games.Choices.free_to_play(sim.people[1]):
			break
	print("shop route ", zones, " stairs=", stairs, " at=", sim.actor().p)
	if not check(zones == [25, 0, 1, 2] and stairs and Games.near_train(sim, sim.actor()), "玩具屋出门过街经一楼上楼"):
		return
	game._update_view()
	ui.render()
	print("platform ", games.ride_action(sim, true), " ", shortcut.visible, " ", shortcut.text, " ", ui.page)
	check(shortcut.visible and "发车" in shortcut.text and sim.actor().busy == "", "到站先等玩家发车")
	if ui.phone:
		check(ui.touch.first.visible and ui.touch.first.text == "发车", "触屏发车提示")
		ui.touch.first.pressed.emit()
	else:
		game.interact()
	if not check(until(sim, func(): return Games.train_driver(sim) == 0, 20), "场景就地互动启动"):
		return
	check(not ui.games_menu.local(ui) and sim.actor().tasks.size() == 1, "连按不增派")
	var car: Node3D = game.art.rooms.get_node("Train")
	var hand: Node3D = game.art.models[1].parts.right_hand
	var xs: Array = []
	var origin: Transform3D
	for i in 50:
		if i in [0, 12, 21, 27, 38, 47]:
			game._update_view()
			ui.render()
			xs.append(car.position.x)
			if i == 0:
				origin = hand.transform
			if i == 21:
				check(game.art.moments.props.pieces.has("Train0") and game.art.moments.props.pieces.Train0.visible, "手中沿用已购火车")
				check(Games.train_friend(sim, 0) == 1 and hand.transform != origin and sim.HEROES[1] in shortcut.text, "伙伴挥手报站")
				sim.pace = 0.
				var left: float = sim.actor().remaining
				sim.update(.1, Vector2.ZERO, true)
				check(sim.actor().remaining == left, "暂停不跳站")
				sim.pace = 1.
				var copy := reread(sim)
				check(Games.train_driver(copy) == 0 and idle(copy) and copy.done.has(Games.TRAIN), "停靠中读档继续")
		sim.update(.1, Vector2.ZERO, true)
	print("Train.x ", xs)
	check(xs[0] == 0. and xs[1] > 0. and xs[1] < 2. and xs[2] == 2. and xs[3] == 2. \
			and xs[4] > 0. and xs[4] < 2. and xs[5] == 0., "启动、停靠两次采样、返程、归位")
	check(idle(sim) and sim.done.has(Games.TRAIN) and sim.bag.money == money - 22 and sim.bag.quantity(0, Games.TOY) == 1, "不消耗玩具、不二次扣费")
	game._update_view()
	ui.render()
	check(not game.art.moments.props.pieces.Train0.visible and not shortcut.disabled, "收回道具、可以再开")
	ui.show_page(Games.PAGE)
	check(press(ui, "小火车") and press(ui, "小火车发车") and ui.page == "", "家庭游戏页再次发车")
	check(until(sim, func(): return Games.train_driver(sim) == 0, 20), "重开成功")
	sim.queue(0, 1, Sim.PARTY[0], "下一项")
	sim.relocate(0, 0)
	game._update_view()
	check(car.position.x == 0. and sim.actor().tasks.size() == 1 and sim.actor().tasks[0].label == "下一项", "中途取消保留下项")
	check(idle(sim) and sim.actor().zone == 1, "继续原任务")
	ui.show_page(Games.PAGE)
	check(press(ui, "开始躲猫猫") and games.active(), "家庭游戏旧入口")
	if not check(until(sim, func(): return games.active() and games.session.ready), "跨层藏好"):
		return
	ui.show_page(Games.PAGE)
	check(press(ui, "再给个提示") and ui.content.find_children("*", "Label", true, false).any(
		func(l): return l.text == games.clue(sim, true)), "可按需查看具体位置")
	check(press(ui, "结束这轮") and not games.active() and games.wins == 0, "菜单半途退出")


func all_spots() -> void:
	var visits := [0, 0, 0, 0, 0, 0, 0, 0]
	for round_id in 4:
		var sim := household()
		sim.select(round_id)
		var games := sim.days.games
		games.rounds = round_id
		if round_id > 0:
			games.concert.program = PROGRAM.duplicate(true)
		var groups: Array = sim.teams.duplicate(true)
		if not check(games.start(sim) and until(sim, func(): return games.active() and games.session.ready), "轮换藏点 %d" % round_id):
			continue
		var spots: Array = games.session.spots.duplicate()
		var order: Array = games.session.order.duplicate()
		for i in 4:
			var place: Array = Games.SPOTS[spots[i]]
			var name: String = place[2]
			check(games.clue(sim).contains(sim.HEROES[order[i]]) and games.clue(sim, true).contains(name), "线索对应 " + name)
			check(sim.order(place[0], place[1], "找人") and idle(sim) and games.target(sim) == order[i], "实走 " + name)
			check(games.ride_action(sim, true) == Games.Ride.NONE, "躲猫猫优先 " + name)
			if not check(games.discover(sim) and not games.discover(sim), "只找一次 " + name):
				break
			visits[spots[i]] += 1
			if i == 1:
				var before := games.save()
				sim = reread(sim)
				games = sim.days.games
				check(games.save() == before and before.version == (1 if round_id == 0 else 2), "半局跨版本续找")
		check(games.wins == 1 and not games.active() and sim.teams == groups, "找齐还队")
		check(idle(sim) and sim.people.all(func(p): return p.stair < 0. and sim.nav.allows(p.zone, p.p)), "回程全部落地")
	print("spots ", visits)
	check(visits == [2, 2, 2, 2, 2, 2, 2, 2], "八处轮换各两次")


func guards() -> void:
	var sim := household()
	var games := sim.days.games
	check(games.ride_action(sim, false) == Games.Ride.WALK, "旧家用车不设购买门槛")
	sim.queue(1, 1, Vector2(6., 1.18), "在忙")
	var before: Array = sim.people[1].tasks.duplicate(true)
	check(games.ride(sim, Games.Ride.WALK) and sim.people[1].tasks == before, "只带自己，不改队友任务")
	check(not games.ride(sim, Games.Ride.WALK) and not games.start(sim), "不重复派路、不抢任务")
	check(idle(sim) and games.ride(sim, Games.Ride.START) and idle(sim) and sim.done.has(Games.TRAIN), "无玩具旧档仍能玩")
	sim = household()
	games = sim.days.games
	sim.actor().zone = 0
	sim.actor().p = Sim.Plan.Shops.street(Games.TOY_SHOP)
	check(sim.bag.buy(0, Games.TOY, "咔嗒玩具屋") and games.ride_action(sim, true) == Games.Ride.WALK, "店门外买也能见到回家入口")
	sim.actor().zone = 1
	sim.actor().p = Sim.Plan.door(0, 1)
	check(games.ride_action(sim, true) == Games.Ride.WALK, "自己回家在玄关仍有指引")
	sim.actor().zone = 2
	sim.actor().p = Vector2(13., 6.1)
	sim.queue(1, 2, Vector2(12., 6.1), Games.TRAIN, "日常", "", 8.)
	check(until(sim, func(): return Games.train_driver(sim) == 1) and games.ride_action(sim, true) == Games.Ride.NONE,
			"旧自主任务发车时不抢车")
	check(Games.train_progress(sim.people[1]) == 0. and idle(sim), "八秒任务按自身时长起步")
	sim.story = 1.
	check(games.ride_action(sim, true) == Games.Ride.NONE, "剧情不接手")
	sim.story = 0.
	sim.pace = 0.
	check(not games.ride(sim, Games.Ride.START), "暂停不能发车")
	sim = household()
	games = sim.days.games
	games.concert.program = PROGRAM.duplicate(true)
	var old := games.save()
	var bad: Dictionary = old.duplicate(true)
	bad.concert.hits[2] = 13
	check(not games.restore(bad) and games.save() == old, "坏节目单不污染")
	check(games.start(sim), "准备测任务调序")
	sim.queue(1, 1, Vector2(6., 1.18), "插队")
	sim.select(1)
	sim.relocate(1, -1)
	sim.update(.06, Vector2.ZERO, true)
	check(not games.active() and sim.actor().tasks.size() == 1 and sim.actor().tasks[0].label == "插队" \
			and not sim.actor().path.is_empty(), "调序后只移除藏身待办，保留首项路径")
	check(games.concert.program == PROGRAM and games.wins == 0, "中止保留节目单")
	sim = household()
	games = sim.days.games
	check(games.start(sim) and until(sim, func(): return games.active() and games.session.ready), "准备测同帧抢占")
	check(sim.order(1, Games.SPOTS[0][1], "走近") and idle(sim) and games.target(sim) == 1, "原本可找")
	sim.queue(2, 1, Vector2(6., 1.18), "别的任务")
	check(games.target(sim) == -1 and not games.discover(sim), "同帧另一人接任务后不能误发现")
	sim.update(.06, Vector2.ZERO, true)
	check(not games.active() and sim.people[2].tasks[0].label == "别的任务", "被打断保留他人待办")
	sim = household()
	games = sim.days.games
	check(games.start(sim) and until(sim, func(): return sim.people.any(func(p): return p.stair >= 0.)), "楼梯中止前")
	check(games.cancel(sim) and not games.active(), "楼梯上可以结束")
	sim = reread(sim)
	check(idle(sim) and sim.days.diary.pages.is_empty(), "中途落地不结算")
	for i in 5:
		check(sim.people[i].zone == 1 and sim.people[i].p.distance_to(Sim.PARTY[i]) <= .05, "回到原处 %d" % i)
	check(sim.days.games.start(sim), "退出后重开")


func run() -> void:
	var game = Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.sim.days.tale.key = "end"
	game.sim.date = 25
	game.sim.minutes = 770.
	game.tale.complete()
	game.sim.days.purse.unlock()
	game.sim.days.purse.coins = 40
	train(game)
	game.free()
	all_spots()
	guards()
	print("SNOW_GAMES_ROOM ", checks, " checks ", failures, " failures")
	quit(0 if failures == 0 else 1)
