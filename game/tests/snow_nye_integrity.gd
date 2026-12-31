extends "res://tests/legacy_family_checkpoint.gd"
## 3.1–3.3。全新隔离用户目录，--headless --audio-driver Dummy -- --free-life --isolated。
## 复用整档挂起、失焦、恢复检查。每组从同一手动档重进。
const TODAY := 20261231
const NEXT := 20270101
const SPLIT := [[0, 1], [2], [3, 4]]

func _initialize() -> void:
	if not isolated() or "--free-life" not in OS.get_cmdline_user_args():
		printerr("只允许在无头静音隔离副本内运行")
		quit(2)
		return
	run.call_deferred()

func prepare() -> bool:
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
	game.user_save = SLOT
	sim.days.tale.key = State.Days.Tale.DAILY
	sim.days.purse.unlock()
	sim.teams = SPLIT.duplicate(true)
	sim.select(0)
	sim.year = 2026
	sim.month = 12
	sim.date = 31
	sim.minutes = 540.
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
		at(i, "厨房")
	if not check(sim.save_at(SLOT), "独立日常手动基线"): return false
	game.autosave.bind(SLOT, true)
	return true

func until(done: Callable, label: String) -> bool:
	for tick in 3000:
		if done.call(): return check(true, label)
		sim.update(.05, Vector2.ZERO, true)
	print("TIMEOUT ", label, " ", routes(), " ", sim.message)
	return check(false, label)

func resting() -> bool:
	return sim.people.all(func(a): return a.tasks.is_empty() and a.busy == "" and not a.moving)

func bedtime(overnight: bool, interrupt: bool) -> bool:
	var tag := ("过夜" if overnight else "小憩") + ("重读" if interrupt else "连续")
	if not reload_slot(true, tag): return false
	# 五人已在各自床尾，第一帧 23:59 入睡，下一帧跨年。仅切换是否在两帧之间读档。
	for i in 5:
		sim.people[i].zone = 2
		sim.people[i].p = Vector2(3. + 1.5 * i, 4.98)
	sim.minutes = 1439.925
	if not check(sim.sleep_together(NEXT if overnight else -1), tag + " 预约成功"): return false
	sim.update(.05, Vector2.ZERO, true)
	if not check(sim.people.all(func(a): return a.busy == "睡觉") and Diary.day(sim) == TODAY \
			and lines("睡前").size() == 1, tag + " 到齐，当晚一次"): return false
	var events := sim.days.bonds.events.duplicate(true)
	if interrupt and not checkpoint(tag + " 入睡首帧"): return false
	sim.update(.05, Vector2.ZERO, true)
	print("MIDNIGHT ", tag, " day=", Diary.day(sim), " lines=", lines("睡前").size(), " events=", sim.days.bonds.events.size())
	check(Diary.day(sim) == NEXT and lines("睡前").size() == 1 and sim.days.bonds.events == events,
			tag + " 跨午夜不补第二次晚安")
	if not until(resting, tag + " 全员醒来"): return false
	check(Diary.day(sim) == NEXT and (sim.minutes == 540. if overnight else sim.minutes < 20.) \
			and sim.teams == SPLIT and sim.people.all(func(a): return a.zone == 2), tag + " 五人留在二楼，日期、起床时间和分队")
	return check(sim.days.bonds.events == events and lines("睡前").size() == 1, tag + " 醒来仍只记原晚一次")

func spring() -> bool:
	if not reload_slot(true, "分队温泉"): return false
	var before := sim.days.bonds.events.duplicate(true)
	game.ui.bath(true)
	if not check(sim.people.map(func(a): return a.tasks.size()) == [1,1,0,0,0], "仅当前双人队去温泉"): return false
	if not until(func(): return sim.people[0].busy.begins_with("泡澡") and sim.people[1].busy.begins_with("泡澡"), "两人确实入水"): return false
	if not checkpoint("泡温泉中"): return false
	if not until(resting, "两人离池"): return false
	return check(sim.teams == SPLIT and sim.people.map(func(a): return a.zone) == [3,3,1,1,1] \
			and sim.days.bonds.events == before and lines("睡前").is_empty(), "五人去向和分队不变，未虚构共同经历")

func button(prefix: String) -> Button:
	for b in game.ui.content.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and b.text.begins_with(prefix): return b
	return null

func press(prefix: String) -> bool:
	var b := button(prefix)
	if not check(b != null, "可操作 " + prefix): return false
	b.pressed.emit()
	return true

func insert_lost() -> bool:
	var before := sim.bag.dump(true)
	var jobs := routes()
	var q := sim.days.habits.lost
	if not check(not q.act(sim, "start") and routes() == jobs, "在途本人不能被寻物抢占"): return false
	sim.select(3)
	if not check(q.act(sim, "start") and q.act(sim, "ask", 4) and q.act(sim, "pause"), "另一队问到线索后暂离"): return false
	if not checkpoint("插入寻物"): return false
	q = sim.days.habits.lost
	if not check(q.finder == 3 and q.witness == 4 and q.paused and q.act(sim, "resume"), "读回寻找者与证人，继续寻物"): return false
	sim.select(0)
	return check(routes() == jobs and sim.bag.dump(true) == before, "切回出发队，行程、分队和钱物一致")

func shopping() -> bool:
	if not reload_slot(true, "自购") or not check(sim.bag.eat(6, "牛奶"), "消耗唯一的牛奶"): return false
	at(0, "冰箱")
	at(1, "冰箱")
	var before := sim.bag.dump(true)
	game.ui.kitchen_menu.open_breakfast(game.ui)
	if not press("牛奶 ×1"): return false
	sim.update(.05, Vector2.ZERO, true)
	if not check(sim.actor().moving and sim.people[1].tasks.size() == 1, "两人已出发"): return false
	if not insert_lost() or not until(resting, "恢复后实走到柜台"): return false
	game._update_view()
	if not check(game.ui.local_counter() == "麦穗巷" and sim.bag.dump(true) == before, "到店未扣款"): return false
	game.ui.purchase("牛奶", "麦穗巷")
	if not until(func(): return sim.actor().remaining > 0., "柜台结算中"): return false
	if not checkpoint("购物未扣款"): return false
	if not check(sim.bag.dump(true) == before and sim.actor().tasks.front().kind == "购物", "原购买任务仍待结算"): return false
	if not until(resting, "买奶完成") or not checkpoint("买奶已结算"): return false
	var expected := before.duplicate(true)
	expected.money -= 4
	expected.boxes[0]["牛奶"] = 1
	if not check(sim.visit("冰箱") and sim.teams == SPLIT, "原队回冰箱"): return false
	if not until(resting, "实走回家"): return false
	return check(sim.bag.dump(true) == expected and sim.people.all(func(a): return a.zone == 1) \
			and sim.days.habits.lost.finder == 3 and lines("失物招领").is_empty(), "回到家里仅扣四枚，奶在本人包，未虚报归还")

func pass_milk() -> bool:
	if not reload_slot(true, "转交") or not check(sim.bag.transfer(6, 1, "牛奶"), "同伴持奶"): return false
	at(0, "冰箱")
	at(1, "冰箱")
	var before := sim.bag.dump(true)
	var menu = game.ui.kitchen_menu
	menu.open_breakfast(game.ui)
	if not press("请 Bobo 转交"): return false
	var stale := button("确认转交")
	if not check(stale != null and sim.bag.dump(true) == before, "转交预览尚未结算"): return false
	if not checkpoint("转交确认前"): return false
	stale.pressed.emit()
	if not check(sim.bag.dump(true) == before, "旧确认不转交"): return false
	sim.select(3)
	if not check(sim.days.habits.lost.act(sim, "start") and sim.days.habits.lost.act(sim, "ask", 4), "转交前另一队寻物"): return false
	sim.select(0)
	menu.open_breakfast(game.ui)
	if not press("请 Bobo 转交") or not press("确认转交"): return false
	stale.pressed.emit()
	if not checkpoint("转交后"): return false
	var expected := before.duplicate(true)
	expected.boxes[1].erase("牛奶")
	expected.boxes[5]["牛奶"] = 1
	return check(sim.bag.dump(true) == expected and sim.teams == SPLIT and sim.days.habits.lost.finder == 3, "一份只到公共包一次，不扣款，保留寻物")

# 只测取景与账本。无头快门必须拒拍；冲印编号是隔离夹具，不代表 PNG。
const Album = preload("res://snow_street/album_view.gd")
func print_theme(id: String, pair := false) -> bool:
	var d := sim.days
	var target := d.stamps % 5
	var place: String = d.TRAIL[d.stamps % d.TRAIL.size()]
	sim.select(target)
	at(target, place)
	if d.PHOTO_SPOTS.has(place): sim.actor().p = d.PHOTO_SPOTS[place]
	for i in 5:
		if i == target: continue
		if pair and i == 1:
			at(i, place)
			sim.people[i].p = sim.actor().p + Vector2(1.12, 0.)
		else: at(i, "厨房" if sim.actor().zone != 1 else "卧室")
	game.yaw = 0.
	game._update_view()
	var mask: int = game.photo_subjects()
	var expected := 3 if pair else 1 << target
	if not check(mask == expected and Album.photo_hit(sim, mask), "主题 " + d.postcard(sim) + " 实际入镜 " + str(mask)): return false
	var n := d.stamps
	d.add_print(id, d.postcard(sim), Album.photo_hit(sim, mask))
	d.diary.add_photo(sim, id, mask)
	var shared := d.bonds.photo(sim, id, mask)
	return check(d.stamps == n + 1 and shared == pair and d.diary.pages[Diary.day(sim)].framed[id] == mask \
			and not d.bonds.photo(sim, id, mask) and not Album.photo_hit(sim, mask), "原位重试不重复计星或合影 " + id)

func full_midnight() -> bool:
	if not reload_slot(true, "满载"): return false
	var k := sim.days.kitchen
	at(2, "后院菜园")
	var dish := k.cook(sim, k.Recipes.recipe("胡萝卜浓汤"))
	if not check(dish >= 0 and k.pack_meal(sim, [{"id":dish,"slot":1}], 2, "留饭", "餐桌", 1), "出锅，给外出的 Bibi 留饭"): return false
	sim.select(2)
	at(2, "餐桌")
	if not check(k.open_leave(sim, k.packs[0]) and k.homecoming.cards.is_empty(), "只开盒不产生谢意"): return false
	sim.select(0)
	at(0, "家门信箱")
	if not check(sim.days.mail.order(sim, 0), "下单一锅暖汤"): return false
	order = sim.days.mail.letters.front().id
	var coins := sim.bag.money
	# 本作无背包格数上限。用实际冰箱单品上限压住包裹最后一项，查首项有没有偷入库。
	var cap := State.Pantry.MAX_AMOUNT
	if not check(sim.bag.receive_parcel({"牛奶":cap, "草莓":cap}), "冰箱牛奶和草莓均至单品上限"): return false
	sim.select(3)
	var q := sim.days.habits.lost
	if not check(q.act(sim, "start") and q.act(sim, "ask", 4), "满载仍可询问书签线索"): return false
	at(3, "餐桌")
	if not check(q.act(sim, "餐桌"), "从餐桌找到线索"): return false
	at(3, "冰箱")
	if not check(q.act(sim, "冰箱") and lines("失物招领").is_empty(), "找到未归还，未提前记功"): return false
	sim.minutes = 1439.975
	game.take_photo()
	if not check(sim.days.photos.is_empty() and lines("合影").is_empty(), "无头拒拍不记相片"): return false
	if not print_theme("31001", true): return false
	for row in sim.days.mail.letters:
		if row.type == "buddy" and row.sender == 1: buddy = row.id
	if not check(buddy >= 0 and sim.days.mail.find(buddy).owner == 0, "合影入册生成参与者来信"): return false
	if not checkpoint("午夜前已开未吃，合影及来信"): return false
	sim.update(.05, Vector2.ZERO, true)
	if not check(Diary.day(sim) == NEXT and sim.days.kitchen.homecoming.cards.is_empty(), "自然跨年未吃不发回信"): return false
	if not print_theme("31002"): return false
	var pages := sim.days.diary.pages
	if not check(pages[TODAY].photos == ["31001"] and pages[NEXT].photos == ["31002"] \
			and lines("合影").size() == 1 and lines("合影")[0].who == [0,1], "两天分册，单人照不补共同记忆"): return false
	sim.select(3)
	q = sim.days.habits.lost
	var inventory := sim.bag.dump(true)
	if not check(q.act(sim, "return") and not q.act(sim, "return") and sim.bag.dump(true) == inventory \
			and lines("失物招领").size() == 1 and lines("失物招领")[0].who == [3,2], "跨年归还一次，满载无虚构物品奖励"): return false
	sim.select(2)
	at(2, "餐桌")
	k = sim.days.kitchen
	if not check(k.eat_pack(sim, 0) and not k.eat_pack(sim, 0) and k.homecoming.cards.size() == 1 \
			and k.homecoming.cards[0].day == NEXT and k.homecoming.cards[0].found == TODAY, "跨午夜只吃一次，区分开盒日与进餐日"): return false
	sim.select(0)
	at(0, "家门信箱")
	var m := sim.days.mail
	var bag := sim.bag.dump(true)
	var archive := m.save()
	if not check(not m.open(sim, order) and not m.open(sim, buddy) and not m.respond(sim, buddy, 0) \
			and m.save() == archive and sim.bag.dump(true) == bag and lines("信箱").is_empty(), "满载包裹和来信均保留，未拆不能回复，无半包入账"): return false
	if not checkpoint("满载拒领"): return false
	sim.select(3)
	check(not sim.days.habits.lost.act(sim, "return") and lines("失物招领").size() == 1, "重读后不能重复归还")
	sim.select(0)
	m = sim.days.mail
	if not check(sim.bag.transfer(6, 5, "牛奶") and m.open(sim, order) and not m.open(sim, order) \
			and not m.open(sim, buddy) and sim.bag.quantity(6, "胡萝卜") == 2 and sim.bag.quantity(6, "牛奶") == cap, "只腾出牛奶，完整拆一包，草莓仍满"): return false
	if not check(sim.bag.transfer(6, 5, "草莓") and m.open(sim, buddy) and m.respond(sim, buddy, 0) \
			and not m.respond(sim, buddy, 0) and sim.bag.quantity(6, "草莓") == cap, "再腾草莓，收礼回信各一次"): return false
	if not checkpoint("已拆与已回应"): return false
	if not check(sim.days.kitchen.homecoming.visible_cards(sim).is_empty() and sim.sleep_together(20270102), "留饭回信等到进餐次日"): return false
	if not until(resting, "留饭后睡到次日") or not checkpoint("次日九点"): return false
	at(0, "家门信箱")
	var h := sim.days.kitchen.homecoming
	m = sim.days.mail
	if not check(Diary.day(sim) == 20270102 and h.visible_cards(sim).size() == 1 and h.open(sim, h.cards[0]), "次日仅一张留饭谢卡"): return false
	if not checkpoint("谢卡已读"): return false
	m = sim.days.mail
	return check(not m.open(sim, order) and not m.open(sim, buddy) and not m.respond(sim, buddy, 0) \
			and sim.bag.money == coins and sim.days.stamps == 2 and lines("信箱").size() == 2 and lines("回信").size() == 1 \
			and sim.days.kitchen.homecoming.cards.size() == 1 and sim.days.kitchen.homecoming.cards[0].opened \
			and sim.days.kitchen.packs.is_empty() and lines("留饭").size() == 1, "复读不补奖励、不重扣、无重复回信")

func run() -> void:
	var ok := prepare()
	if ok:
		for night in [false, true]:
			for interrupted in [false, true]:
				if not bedtime(night, interrupted): ok = false
		for test in [spring, shopping, pass_milk, full_midnight]:
			var result: bool = test.call()
			print("GROUP ", test.get_method(), " complete=", result)
			if not result: ok = false
	game.free()
	await process_frame
	print("SNOW_NYE_INTEGRITY checks=", checks, " failures=", failures, " complete=", ok)
	quit(int(not ok or failures > 0))
