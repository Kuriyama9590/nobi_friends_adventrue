extends "res://tests/legacy_family_checkpoint.gd"
## 第 38 项。在同一份合成家庭中交错真实账本、玩法中断、跨日和备份撤回。
const Tracks = preload("res://snow_street/family_tracks.gd")
const Film = preload("res://snow_street/family_film.gd")
const Relay = preload("res://snow_street/kitchen_relay.gd")
const Lost = preload("res://snow_street/family_lost.gd")
const TODAY := 20261227
const TOMORROW := 20261228

func _initialize() -> void:
	if not isolated():
		printerr("仅限全新隔离副本、独立 builds/verify 环境、--isolated 和无头静音")
		quit(2)
		return
	run.call_deferred()

func prepare_garden() -> bool:
	at(0, "后院菜园")
	var g := sim.days.garden
	if not check(g.plant(sim, 0, "胡萝卜") and g.plant(sim, 1, "胡萝卜") and g.water(sim, 0), "两箱只浇第一箱"): return false
	sim.minutes = 1439.99
	sim.update(.06, Vector2.ZERO, true)
	sim.minutes = 540.
	if not check(Diary.day(sim) == TODAY and g.water(sim, 0) and g.stage(sim, 0) == Garden.FLOWER \
			and g.stage(sim, 1) == Garden.SPROUT, "第二次浇水后两箱进度不同"): return false
	at(0, "家门信箱")
	var mail := sim.days.mail
	if not check(mail.order(sim, 0), "早九点订购一锅暖汤"): return false
	order = mail.letters[0].id
	return check(not mail.open(sim, order), "订货当天禁止领取")

func lost() -> bool:
	var bag := sim.bag.dump(true)
	var quest := sim.days.habits.lost
	at(0, "沙发")
	at(1, "沙发")
	if not check(quest.act(sim, "start") and quest.act(sim, "ask", 1) and quest.act(sim, "pause"), "N08 询问后暂离"): return false
	if not checkpoint("N08 暂离"): return false
	quest = sim.days.habits.lost
	if not check(quest.step == Lost.TABLE and quest.witness == 1 and quest.finder == 0 and quest.paused \
			and not quest.act(sim, "return") and quest.act(sim, "resume"), "N08 保留证人、寻找者和线索"): return false
	at(0, "餐桌")
	check(quest.act(sim, "餐桌"), "N08 餐桌线索")
	at(0, "冰箱")
	at(2, "冰箱")
	if not check(quest.act(sim, "冰箱") and quest.step == Lost.FOUND, "N08 找到未归还"): return false
	if not checkpoint("N08 归还前"): return false
	quest = sim.days.habits.lost
	if not check(quest.act(sim, "return") and not quest.act(sim, "return"), "N08 交还一次"): return false
	if not checkpoint("N08 归还后"): return false
	quest = sim.days.habits.lost
	return check(quest.step == Lost.DONE and not quest.act(sim, "return") and lines("失物招领").size() == 1 \
			and sim.bag.dump(true) == bag, "N08 已完成不能重复交还，无背包增减")

func concert() -> bool:
	var arcade := sim.arcade.duplicate(true)
	var menu = game.ui.concert_menu
	game.ui.show_page("小家音乐会")
	menu._act(menu._epoch, "pick", 1)
	menu._act(menu._epoch, "pick", 2)
	menu._act(menu._epoch, "play")
	var c := sim.days.games.concert
	if not check(menu.active() and c.tap(sim, 4.8), "N17 正式开演第一段"): return false
	menu._sheet.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(c.paused and not c.tap(sim, 14.4), "N17 暂停不记拍")
	menu._sheet.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	menu._act(menu._epoch, "resume")
	check(not c.paused and c.tap(sim, 14.4), "N17 回前台手动继续跟拍")
	if not checkpoint("N17 尾声前"): return false
	var next := sim.days.games.concert
	check(not menu.active() and not next.running and next.program.is_empty() and not c.tap(sim, 15.6),
			"N17 临时拍点不续，旧场次不能补结算")
	if not check(next.begin(sim, [1, 2], false) and next.tap(sim, 4.8) and next.tap(sim, 14.4), "N17 重演两段"): return false
	next.advance(sim, 40.)
	next.advance(sim, 42.)
	if not checkpoint("N17 尾声后"): return false
	return check(sim.days.games.concert.program == {"shows":1, "player":0, "leads":[1, 2], "hits":[1, 1, 0]} \
			and sim.arcade == arcade, "N17 只记一次节目单，无机台奖励")

func press(text: String) -> bool:
	for b: Button in game.ui.content.find_children("*", "Button", true, false):
		if text in b.text and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return true
	return check(false, "未找到可用按钮 " + text)

func seats() -> bool:
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = 1
		sim.people[i].p = Vector2(2.61 + i * .48, 11.4)
	game._update_view()
	game.ui.render()
	game.interact()
	if not press("选片") or not press(sim.HEROES[1]) or not press("一起入座"): return false
	for i in 240:
		sim.update(.05, Vector2.ZERO, true)
		game.lounge.sync(game, .05)
		if game.lounge.film.step != Film.Step.WALK: break
	return check(game.lounge.film.step == Film.Step.PICK, "N05 实走入座")

func movie() -> bool:
	var n := sim.bag.quantity(0, "苹果")
	if not check(sim.bag.buy(0, "苹果") and sim.bag.buy(0, "苹果"), "N05 买两只苹果"): return false
	var film: Film = game.lounge.film
	for caught in [false, true]:
		if not seats() or not press("递出 苹果"): return false
		if caught and not press("接住"): return false
		if not checkpoint("N05 接住后" if caught else "N05 递出未接"): return false
		check(film.step == Film.Step.CLOSED and not film.catch_food(sim) and lines("沙发电影夜").is_empty() \
				and sim.bag.quantity(0, "苹果") == n + 2 - int(caught), "N05 场次清除，按实际接住扣减，不补散场")
		check(sim.days.furniture.seated(sim, 0) >= 0 and sim.days.furniture.seated(sim, 1) >= 0, "N05 普通落座任务保留")
	if not seats() or not press("递出 苹果") or not press("接住") or not press("看看锅里") \
			or not press("把毯子盖在伙伴腿上"): return false
	if not check(film.step == Film.Step.END and film.blanket, "N05 盖腿后进入片尾") or not press("散场"): return false
	if not checkpoint("N05 散场后"): return false
	var records := lines("沙发电影夜")
	return check(records.size() == 1 and records[0].who == [0, 1] and "毯子" in records[0].detail \
			and sim.bag.quantity(0, "苹果") == n and not film.finish(sim), "N05 记录一场，苹果不回滚或重扣")

func track_start() -> bool:
	sim.teams = [[0], [1], [2, 3], [4]]
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = 0
		sim.people[i].p = Vector2(6. + i, 23.)
	sim.people[0].p = Tracks.GATE
	sim.people[1].p = Vector2(15.2, 22.5)
	return check(game.tracks.start(sim) and game.tracks.friend == 1, "N13 前院开始")

func walk(point: Vector2) -> bool:
	for i in 240:
		var delta: Vector2 = point - sim.actor().p
		var done := delta.length() < .04
		sim.update(.05, Vector2.ZERO if done else delta.limit_length(.1375) / .05, true)
		game.tracks.step(sim)
		if done: return true
	return check(false, "N13 未走到 " + str(point))

func tracks() -> bool:
	var t: Tracks = game.tracks
	if not track_start(): return false
	for i in 35:
		sim.update(.05, Vector2.ZERO, true)
		t.step(sim)
	if not check(not t.prints.is_empty() and t.try_name(sim, 1) and not t.confirm(sim), "N13 途中猜对不能远程确认"): return false
	var p: Vector2 = sim.people[1].p
	if not checkpoint("N13 寻找中"): return false
	check(not t.active() and t.guess == -1 and t.prints.is_empty() and sim.people[1].p.is_equal_approx(p) \
			and not sim.done.has(Tracks.STAMP) and lines(Tracks.TITLE).is_empty(), "N13 留位置，清路线、猜测，不补日记")
	for attempt in 2:
		if not track_start(): return false
		for i in 300:
			sim.update(.05, Vector2.ZERO, true)
			t.step(sim)
			if sim.people[1].p.is_equal_approx(Tracks.HIDE): break
		for point in [Tracks.FORK, Vector2(11.2, 18.12), Vector2(6.4, 18.12), Vector2(6.4, 17.46)]:
			if not walk(point): return false
		if not check(t.try_name(sim, 1) and t.confirm(sim) and not t.confirm(sim), "N13 沿路实走相认一次"): return false
		if not checkpoint("N13 相认后 " + str(attempt)): return false
		check(sim.done.get(Tracks.STAMP) == TODAY and lines(Tracks.TITLE).size() == 1 and sim.days.photos.is_empty(),
				"N13 同日重玩不重记，不造合影")
	return true

func board() -> Relay:
	game.ui.show_page("家庭厨房")
	var menu = game.ui.kitchen_menu
	menu._open_plan(sim.days.kitchen.Recipes.recipe("胡萝卜浓汤"))
	menu._start()
	menu._move_on()
	menu._move_on()
	menu._pair(menu._pantry_revision, 0, 1)
	return game.ui.content.find_child("KitchenRelay", true, false) as Relay

func relay() -> bool:
	sim.teams = [[0, 1], [2], [3, 4]]
	for i in 5:
		sim.clear(i)
		at(i, "厨房")
	sim.people[1].p += Vector2(.64, .2)
	if not check(sim.bag.receive_parcel({"胡萝卜":4, "牛奶":2}), "N07 备料"): return false
	var bag := sim.bag.dump(true).duplicate(true)
	var carrots := sim.bag.kitchen_stock(0, "胡萝卜")
	var milk := sim.bag.kitchen_stock(0, "牛奶")
	for attempt in 3:
		var b := board()
		if not check(is_instance_valid(b) and b.step == Relay.Step.READY, "N07 每次重进重新舀汤"): return false
		b._action()
		if not check(b.step == Relay.Step.PASSING, "N07 交接开始"): return false
		if attempt == 0:
			b.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			check(b.step == Relay.Step.READY, "N07 交接中断退回准备")
		else:
			for tick in 11: b._process(.1)
			if not check(b.step == Relay.Step.HELD, "N07 托稳，仍须确认"): return false
		if attempt == 2:
			b._serve()
			b._serve()
			break
		if not checkpoint("N07 确认前 " + str(attempt)): return false
		b._serve()
		check(sim.bag.dump(true) == bag and sim.days.kitchen.entries.is_empty(), "N07 旧画板不能扣料、出锅")
	if not checkpoint("N07 确认后"): return false
	var entries := sim.days.kitchen.entries
	return check(entries.size() == 1 and entries[0].helper == 1 and entries[0].chef == 0 \
			and entries[0].relay == {"ladle":0, "helped":false} and sim.bag.kitchen_stock(0, "胡萝卜") == carrots - 2 \
			and sim.bag.kitchen_stock(0, "牛奶") == milk - 1, "N07 连按只扣一锅，保留分工")

func prepare_night() -> bool:
	at(2, "后院菜园")
	var k := sim.days.kitchen
	if not check(k.pack_meal(sim, [{"id":0, "slot":1}], 2, "留饭", "餐桌", 1), "N02 出锅留给外出的 Bibi"): return false
	if not checkpoint("N02 等待归家"): return false
	k = sim.days.kitchen
	if not check(k.homecoming.waiting.size() == 1 and k.homecoming.waiting[0].paper == 1 \
			and k.packs[0].place == "餐桌" and not k.open_leave(sim, k.packs[0]), "N02 纸条、地点保留，送者不能代开"): return false
	sim.minutes = 1439.99
	game.save_game()
	return reload_slot(true, "午夜前手动档") and check(Diary.day(sim) == TODAY and sim.minutes > 1439.9 \
			and sim.days.kitchen.packs.size() == 1 and not sim.days.mail.find(order).opened, "同一份午夜前基线")

func advance(sleeping: bool) -> bool:
	for i in 3000:
		sim.update(.06, Vector2.ZERO, true)
		if sleeping and sim.people.all(func(a): return a.busy == "睡觉"): return true
		if not sim.is_bedtime(): return not sleeping
	return false

func exercise_night() -> bool:
	sim.select(2)
	at(2, "餐桌")
	var k := sim.days.kitchen
	if not check(not k.eat_pack(sim, 0) and k.open_leave(sim, k.packs[0]), "N02 本人须先开盒"): return false
	if not checkpoint("N02 开盒未吃"): return false
	k = sim.days.kitchen
	check(k.homecoming.cards.is_empty() and not k.open_leave(sim, k.packs[0]), "N02 仅开盒无谢意，不能再开")
	if not check(k.eat_pack(sim, 0) and not k.eat_pack(sim, 0) and k.entries[0].used == 1, "N02 收件者只吃一次"): return false
	sim.select(0)
	check(k.homecoming.visible_cards(sim).is_empty(), "N02 当晚不可读")
	if not checkpoint("N02 吃过待次日"): return false
	var teams := sim.teams.duplicate(true)
	check(sim.queue(4, 1, sim.people[4].p, "先扫地", "扫地", "", .6), "过夜前为 Yesbi 排入扫地")
	var first: Dictionary = sim.people[4].tasks[0].duplicate(true)
	if not check(sim.sleep_together(TOMORROW) and not sim.sleep_together(TOMORROW) \
			and sim.people[4].tasks.size() == 2 and sim.people[4].tasks[0] == first, "赴床不吞前项，不能重复预约"): return false
	sim.update(.06, Vector2.ZERO, true)
	if not check(Diary.day(sim) == TOMORROW and sim.minutes < 1., "赴床中途自然午夜"): return false
	if not checkpoint("午夜后赴床中"): return false
	if not check(advance(true) and sim.done.get("扫地", false), "扫完再睡下"): return false
	if not checkpoint("五只睡中"): return false
	if not check(advance(false) and Diary.day(sim) == TOMORROW and sim.minutes == 540. and sim.teams == teams,
			"只进一天，到原定早九点"): return false
	var home := sim.days.kitchen.homecoming
	if not check(home.cards.size() == 1 and home.cards[0].who == 2 and home.cards[0].sender == 0 \
			and home.cards[0].slot == 1 and home.cards[0].day == TODAY, "N02 次日唯一回信归属格位正确"): return false
	at(0, "后院菜园")
	check(not home.open(sim, home.cards[0]), "N02 送者未回家不能读")
	at(0, "厨房")
	check(home.open(sim, home.cards[0]) and not home.awaiting_open(sim), "N02 送者回家已读")
	return true

func collect(label: String) -> bool:
	var g := sim.days.garden
	check(Diary.day(sim) == TOMORROW and g.stage(sim, 0) == Garden.READY and g.stage(sim, 1) == Garden.FLOWER,
			label + " 浇两次的成熟，未浇只长叶")
	at(0, "后院菜园")
	if not check(g.harvest(sim, 0) and not g.harvest(sim, 0) and not g.harvest(sim, 1), label + " 只收一次"): return false
	at(0, "家门信箱")
	var m := sim.days.mail
	var carrots := sim.bag.quantity(6, "胡萝卜")
	var milk := sim.bag.quantity(6, "牛奶")
	if not check(m.open(sim, order) and not m.open(sim, order) and sim.bag.quantity(6, "胡萝卜") == carrots + 2 \
			and sim.bag.quantity(6, "牛奶") == milk + 1, label + " 只拆一次，到账两根胡萝卜一份牛奶"): return false
	if not check(m.open(sim, buddy) and m.respond(sim, buddy, 0) and not m.respond(sim, buddy, 0),
			label + " 97 号赠礼回信只回复一次"): return false
	if not checkpoint(label + " 收获拆信后"): return false
	return no_repeat(label)

func no_repeat(label: String) -> bool:
	references(label)
	var d := sim.days
	var bag := sim.bag.dump(true).duplicate(true)
	var history := d.diary.save().duplicate(true)
	at(0, "家门信箱")
	check(d.mail.find(order).opened and not d.mail.open(sim, order) and not d.mail.open(sim, buddy) \
			and not d.mail.respond(sim, buddy, 0), label + " 重进不补包裹和赠礼")
	at(0, "后院菜园")
	check(d.garden.stage(sim, 0) == Garden.EMPTY and not d.garden.harvest(sim, 0) and not d.garden.harvest(sim, 1),
			label + " 重进不能再收菜")
	at(0, "厨房")
	check(not d.market.checkout(sim, 8) and not d.craft.sell(10, 1), label + " 不能再售出、再入账")
	return check(sim.bag.dump(true) == bag and d.diary.save() == history and Diary.day(sim) == TOMORROW,
			label + " 物资、钱、日记、日期均不变")

func backup() -> bool:
	if not checkpoint("撤回目标"): return false
	game.open_save_desk()
	var desk = game.save_desk
	if not check(game.managing_saves() and desk.mode == "home" and desk.slot == "daily", "打开日常小家的本机备份页"): return false
	var before := transfer.fingerprints(SLOT)
	var last := transfer.latest_local_progress("daily", SLOT)
	if not check(not last.is_empty() and not last.skipped and last.source in ["auto_a", "auto_b"] \
			and desk.current.sha256 == last.sha256, "三槽完整校验，最新进度为已领取的自动档 " + transfer.last_error): return false
	var expected := sim.days.save().duplicate(true)
	var bag := sim.bag.dump(true).duplicate(true)
	var forged := sim.snapshot()
	var d: Dictionary = forged.get_value("life", "days")
	d.puzzle.board.work = 97
	forged.set_value("life", "days", d)
	check(not transfer.safe_write_bytes("daily", SLOT, forged.encode_to_text().to_utf8_buffer(), "", before) \
			and transfer.fingerprints(SLOT) == before and sim.days.save() == expected, "不存在的 98 号拼图引用拒绝安装，保留三槽")
	desk._preview(original_bytes, "", "合成 96 件旧档")
	if not check(desk.mode == "preview" and desk.incoming.bytes == original_bytes and transfer.fingerprints(SLOT) == before,
			"预览旧版满册原件不动现场"): return false
	desk._restore()
	if not check(not game.managing_saves() and game.autosave.active and game.autosave.loaded == SLOT \
			and sim.days.craft.entries == old.entries, "备份页恢复旧版并立即接回游戏"): return false
	var rolled := transfer.fingerprints(SLOT)
	check(FileAccess.get_file_as_bytes(SLOT) == original_bytes and rolled.auto_a == "-" and rolled.auto_b == "-" \
			and not transfer.has_pending(SLOT), "旧版原字节，自动槽不抢读，无未决事务")
	if not reload_slot(true, "恢复旧版") or not clean_history("回滚后"): return false
	var history := transfer.local_history("daily", SLOT)
	var copy := ""
	var fingerprints := {}
	for item in history:
		fingerprints[item.source] = item.sha256
		if item.source == last.source and item.sha256 == last.sha256: copy = item.path
	if not check(history.size() == 3 and fingerprints == before and copy != "", "归档手动和两份自动，按来源及摘要找回撤回目标"): return false
	check(not transfer.import_file(copy, SLOT, "daily", "", before) and transfer.fingerprints(SLOT) == rolled,
			"过期预览拒绝覆盖")
	game.open_save_desk()
	desk._local_list()
	if not check(desk.mode == "local_list", "找回本机备份"): return false
	for row in desk.history:
		if row.path == copy:
			desk._select(row, true)
			break
	if not check(desk.mode == "preview" and desk.incoming.bytes == last.bytes, "核对已拆收的自动档备份"): return false
	desk._restore()
	if not check(not game.managing_saves() and game.autosave.active and sim.days.save() == expected \
			and FileAccess.get_file_as_bytes(SLOT) == last.bytes, "从备份撤回恢复原字节，立即接回已拆进度"): return false
	if not reload_slot(true, "撤回"): return false
	check(sim.days.save() == expected and sim.bag.dump(true) == bag and sim.minutes == 540., "撤回找回六项结果和余额")
	if not no_repeat("撤回后"): return false
	var kitchen := sim.days.kitchen
	var home := kitchen.homecoming
	sim.select(2)
	at(2, "餐桌")
	check(kitchen.packs.is_empty() and not kitchen.eat_pack(sim, 0) and kitchen.entries[0].used == 1, "撤回不补餐")
	sim.select(0)
	for place in ["后院菜园", "厨房"]:
		at(0, place)
		sim.update(.06, Vector2.ZERO, true)
	check(home.cards.size() == 1 and home.cards[0].opened and not home.awaiting_open(sim), "撤回再进屋不重发谢意")
	if not checkpoint("撤回后继续存读"): return false
	return check(FileAccess.get_file_as_bytes(ORIGINAL) == original_bytes and FileAccess.get_file_as_bytes(copy) == last.bytes,
			"合成旧档、自动备份均未被后续写入改变")

func branches() -> bool:
	# 同一份基线回拨到白天，取回饭盒后单独走主动跳日，再与赴床途中已过午夜对照。
	sim.minutes = 720.
	var k := sim.days.kitchen
	if not check(k.reclaim(sim, 0) and not k.reclaim(sim, 0) and k.left(0) == 1, "N02 送者只取回一份"): return false
	at(0, "家门信箱")
	var before := transfer.fingerprints(SLOT)
	game.autosave.tick(game, 120.)
	if not check(transfer.fingerprints(SLOT) != before and not sim.days.mail.open(sim, order), "定时自动保存，白天回拨不拆单"): return false
	if not reload_slot(false, "定时保存"): return false
	if not check(sim.days.kitchen.packs.is_empty() and sim.days.kitchen.homecoming.waiting.is_empty() \
			and sim.sleep_together(TOMORROW) and advance(true) and Diary.day(sim) == TODAY, "白天取回后在原日睡下"): return false
	if not checkpoint("白天睡中"): return false
	if not check(advance(false) and Diary.day(sim) == TOMORROW and sim.minutes == 540. \
			and sim.days.kitchen.homecoming.cards.is_empty() and sim.days.kitchen.left(0) == 1, "主动跳日，取回不补回信"): return false
	if not collect("白天主动过夜") or not reload_slot(true, "重回午夜前"): return false
	sim.update(.06, Vector2.ZERO, true)
	if not check(Diary.day(sim) == TOMORROW and sim.minutes < 1. and sim.days.kitchen.packs.size() == 1 \
			and sim.days.kitchen.homecoming.cards.is_empty(), "自然午夜，未归不发回信"): return false
	if not collect("自然午夜"): return false
	if not reload_slot(true, "回到同一手动档"): return false
	check(Diary.day(sim) == TODAY and sim.days.kitchen.packs.size() == 1 and not sim.days.mail.find(order).opened,
			"回到未拆、未吃状态")
	if not exercise_night() or not collect("赴床途中跨午夜"): return false
	return backup()

func run() -> void:
	print("ENV ", Engine.get_version_info().string, " ", DisplayServer.get_name(), " ", AudioServer.get_driver_name())
	game = Life.instantiate()
	game.music.enabled = false
	game.eve.audio = false
	game.chatter.enabled = false
	root.add_child(game)
	game.set_process(false)
	game.music.finish()
	game.ui.motion_off = true
	sim = game.sim
	transfer.world_paths = game.district.get_meta("paths")
	var completed := 0
	for test in [seed, prepare_garden, trade, lost, concert, movie, tracks, relay, prepare_night, branches]:
		var start := checks
		var errors := failures
		var ok: bool = test.call()
		print("GROUP ", test.get_method(), " checks=", checks - start, " failed=", failures - errors, " complete=", ok)
		if not ok: break
		completed += 1
	game.free()
	await process_frame
	print("SNOW_LEGACY_FAMILY checks=", checks, " failed=", failures, " groups=", completed, "/10")
	quit(int(failures > 0 or completed != 10))
