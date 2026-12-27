extends SceneTree
## 周末集市备货专项（GLM 独立测试，只读生产）。
## 覆盖：仅有汤装便当空货开摊失败（周六、周日两天开局）、空货前往手工台不清草稿、
## 半成品继续做、for_market 优先当前人收藏并略过已送人/已售/展架/额度封顶/他人、
## 96 件占满无可用备选去厨房、客人结账前不卖、撤回价签守卫、存读、换队、
## 离开摊位与返回、17 时闭市、作品册与家庭厨房返回导航（含原入口）。
## 真实 tale.begin_daily 入口，无头静音，独立隔离存档，不跑整套。

const Life := preload("res://snow_street/life.tscn")
const Sim := preload("res://snow_street/life_state.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Recipes := preload("res://snow_street/kitchen_recipes.gd")
const Market := preload("res://snow_street/weekend_market.gd")
const Craft := preload("res://snow_street/family_craft.gd")

const TICK := 0.12
const PREFIX := "user://market_prep_"

var paths: Array
var game: Node
var sim
var mode := "logic"
var checks := 0
var failures := 0
var failures_log: Array = []
var findings: Array = []
var ticks := 0
var report := {}
var fingers: Array = []
var report_rows: Array = []


func _initialize() -> void:
	var user := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var home_dir := ProjectSettings.globalize_path("res://builds/verify/glm-days/market-prep").replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not user.contains(home_dir):
		printerr("MARKET_PREP isolation failed: user=%s display=%s audio=%s" % [
				OS.get_user_data_dir(), DisplayServer.get_name(), AudioServer.get_driver_name()])
		quit(2)
		return
	var district: Node = load("res://snow_street/district.scn").instantiate()
	paths = district.get_meta("paths")
	district.free()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.get_slice("=", 1)
	for fname in ["weekend_market.gd", "family_craft.gd", "weekend_market_menu.gd",
			"family_craft_menu.gd", "daily_pages.gd", "life_menu.gd"]:
		fingers += fingerprint(fname)
	_run.call_deferred()


func fingerprint(fname: String) -> Array:
	var full := "res://snow_street/" + fname
	var f := FileAccess.open(full, FileAccess.READ)
	if f == null:
		return [{"file": full, "error": "missing"}]
	var data := f.get_buffer(f.get_length())
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return [{"file": full, "sha256": ctx.finish().hex_encode(), "bytes": data.size(),
			"mtime": FileAccess.get_modified_time(full)}]


func check(ok: bool, label: String, data: Variant = null) -> bool:
	checks += 1
	if ok:
		return true
	failures += 1
	failures_log.append({"mode": mode, "label": label, "data": data})
	print("FAIL ", label, " ", data)
	return false


func finding(kind: String, detail: String) -> void:
	findings.append({"mode": mode, "kind": kind, "detail": detail})
	print("FINDING ", kind, " ", detail)


func frames(count: int = 2) -> void:
	for i in count:
		await process_frame


func step() -> void:
	sim.update(TICK, Vector2.ZERO, true)
	ticks += 1
	guard_invites()


func guard_invites() -> void:
	# 测试守卫：婉拒所有邀约与合奏，避免自动结对把摊主或家人带离场景。
	var habits = sim.days.habits
	var inv: Variant = habits.invite
	if inv is Dictionary and not inv.is_empty():
		habits.respond(sim, "decline", int(inv.id))
	var duet = sim.days.duet
	if String(duet.state) == "invited":
		duet.respond(sim, "declined")


func idle_all() -> bool:
	return sim.people.all(func(a): return a.tasks.is_empty() and a.stair < 0. and a.busy == "")


func idle_actor() -> bool:
	var a: Dictionary = sim.actor()
	return a.tasks.is_empty() and a.stair < 0. and a.busy == ""


func busy_labels() -> Array:
	var out: Array = []
	for a in sim.people:
		if String(a.busy) != "":
			out.append(String(a.busy))
		elif a.tasks.size():
			out.append(String(a.tasks[0].label))
		else:
			out.append("空闲")
	return out


func arrive_all(label: String) -> bool:
	for frame in 3600:
		step()
		if idle_all():
			step()
			return true
	return check(false, "行程超时 " + label, busy_labels())


func arrive_actor(label: String) -> bool:
	for frame in 3600:
		step()
		if idle_actor():
			step()
			return true
	return check(false, "行程超时(主角) " + label, busy_labels())


func go_team(place: String) -> bool:
	if not sim.Plan.PLACES.has(place):
		return check(false, "无效地名 " + place)
	sim.visit(place, false, "", "", 0., false)
	if not arrive_all(place):
		return false
	var loc: Array = sim.Plan.PLACES[place]
	return check(sim.actor().zone == loc[0] and sim.actor().p.distance_to(Vector2(loc[1], loc[2])) < .16,
			"实走 " + place)


func tick_same_day(minute: float) -> void:
	var start_day: int = Diary.day(sim)
	var count := 0
	while Diary.day(sim) == start_day and sim.minutes < minute and count < 40000:
		step()
		count += 1


func next_day_key(key: int) -> int:
	var unix := Time.get_unix_time_from_datetime_dict({"year": key / 10000, "month": key / 100 % 100,
			"day": key % 100, "hour": 0, "minute": 0, "second": 0})
	var t := Time.get_date_dict_from_unix_time(int(unix) + 86400)
	return int(t.year) * 10000 + int(t.month) * 100 + int(t.day)


func tick_until(key: int, minute: float) -> bool:
	var count := 0
	while Diary.day(sim) < key or (Diary.day(sim) == key and sim.minutes < minute):
		if count >= 370000:
			return check(false, "时钟停滞", [Diary.day(sim), key, sim.minutes])
		step()
		count += 1
	return check(Diary.day(sim) == key, "推进到 " + str(key), [Diary.day(sim), sim.clock_text()])


func stock_all(item: String) -> int:
	var total := 0
	for box in 8:
		total += sim.bag.quantity(box, item)
	return total


func press_button(words: String) -> bool:
	for node in game.ui.content.find_children("*", "Button", true, false):
		var b: Button = node
		if b.visible and not b.disabled and words in b.text:
			b.pressed.emit()
			return true
	return false


func page_labels() -> Array:
	var out: Array = []
	for node in game.ui.content.find_children("*", "Label", true, false):
		if node is Label and node.visible:
			out.append(String(node.text))
	return out


func has_text(words: String) -> bool:
	for t: String in page_labels():
		if words in t:
			return true
	return false


func draw_one(book) -> void:
	book.stamp(ticks % Craft.MOTIFS.size(), Vector2i(60 + ticks % 200, 60 + ticks % 120),
			ticks % Craft.INKS.size())


func finish_work(book, what: String) -> int:
	draw_one(book)
	var id: int = book.finish(sim)
	check(id >= 0, "完成作品 " + what, book.error)
	return id


func cap_work(book, id: int) -> void:
	# 通过公开展示/收回循环把流水推到 MAX_EVENTS-1，触发额度封顶。
	var guard := 0
	while int(book.entry(id)["history"].size()) < Craft.MAX_EVENTS - 1 and guard < 200:
		if String(book.entry(id)["state"]) == Craft.HOME:
			if not book.display(sim, id, 1):
				check(false, "封顶循环展示 " + str(id), book.error)
				return
		else:
			if not book.take_back(sim, id):
				check(false, "封顶循环收回 " + str(id), book.error)
				return
		guard += 1
	check(int(book.entry(id)["history"].size()) >= Craft.MAX_EVENTS - 1, "额度封顶",
			book.entry(id)["history"].size())
	check(not book.consign(sim, id), "封顶件拒绝寄售", book.error)


func cook_soup_pack() -> bool:
	var plan: Dictionary = Recipes.recipe("胡萝卜浓汤")
	var need: Dictionary = Recipes.needs(plan)
	for item: String in need:
		if int(need[item]) > stock_all(item):
			return check(false, "备料不足 " + item, stock_all(item))
	if not go_team("厨房"):
		return false
	var kitchen = sim.days.kitchen
	var id: int = kitchen.cook(sim, plan, 1)
	if not check(id >= 0, "真实备料制作 胡萝卜浓汤", kitchen.error):
		return false
	var left_before: int = kitchen.left(id)
	if not kitchen.pack(sim, id, sim.selected, "兔耳盒", 0):
		return check(false, "装随身便当", kitchen.error)
	check(left_before > 0, "浓汤有份量", left_before)
	check(kitchen.packs.size() == 1, "随身便当一份", kitchen.packs.size())
	check(kitchen.left(id) == 0, "便当装完无剩余", kitchen.left(id))
	check(kitchen.market_items().is_empty(), "便当不进摊货", kitchen.market_items().size())
	check(sim.days.market.goods(sim).is_empty(), "仅有汤装便当时摊货为空")
	return true


func snap_goods(tag: String) -> void:
	var brief: Array = []
	for r: Dictionary in sim.days.market.goods(sim):
		brief.append({"key": r.get("key"), "label": r.get("label"), "remaining": r.get("remaining")})
	report_rows.append({"tag": tag, "goods": brief, "shelf": sim.days.market.shelf.duplicate(true),
			"ticket": String(sim.days.market.ticket), "for_market": sim.days.craft.for_market(sim.selected)})


func boot() -> bool:
	if game != null and is_instance_valid(game):
		game.queue_free()
		await frames(2)
	game = Life.instantiate()
	root.add_child(game)
	await frames(4)
	if game == null or not is_instance_valid(game) or game.tale == null:
		printerr("MARKET_PREP boot blocked: Life 依赖脚本编译失败")
		return false
	game.eve.audio = false
	game.music.enabled = false
	game.chatter.enabled = false
	game.set_process(false)
	if not check(game.tale.running, "生活场景 tale 已 setup"):
		return false
	game.tale.begin_daily()
	if not check(game.tale.st.key == "daily", "真实日常入口生效", game.tale.st.key):
		return false
	sim = game.sim
	check(sim.date == 26 and absf(sim.minutes - 540.) < TICK, "入口 12/26 09:00", [sim.date, sim.minutes])
	check(Market.weekday(sim) == 6, "第一天是周六集市日", Market.weekday(sim))
	check(sim.days.purse.unlocked, "生活已解锁", sim.days.purse.unlocked)
	check(sim.bag.quantity(6, "胡萝卜") == 2 and sim.bag.quantity(6, "牛奶") == 1,
			"冰箱初始浓汤料与入口一致", sim.bag.items(6))
	return true


func durable_of(target) -> Dictionary:
	var cfg: ConfigFile = target.snapshot()
	var data: Dictionary = {}
	for key in cfg.get_section_keys("life"):
		data[key] = cfg.get_value("life", key)
	data.people = data.people.duplicate(true)
	for person in data.people:
		person.erase("path")
	return data


func same(a, b) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is float:
		return absf(a - b) < 0.00000001
	if a is Dictionary:
		if a.size() != b.size():
			return false
		for key in a:
			if not b.has(key) or not same(a[key], b[key]):
				return false
		return true
	if a is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not same(a[i], b[i]):
				return false
		return true
	return a == b


func save_compare(tag: String) -> void:
	var before := durable_of(sim)
	var path := PREFIX + mode + "_" + tag + ".cfg"
	if not check(sim.save_at(path), "保存 " + tag):
		return
	var next := Sim.new(paths)
	if not check(next.read_at(path), "读档 " + tag):
		return
	var after := durable_of(next)
	var changes: Array = []
	for key in before:
		if not after.has(key):
			changes.append(str(key) + " 缺失")
		elif not same(before[key], after[key]):
			if key == "days":
				for dkey in before[key]:
					if not same(before[key][dkey], after[key].get(dkey)):
						changes.append("days." + str(dkey))
			elif key == "people":
				for i in before[key].size():
					if not same(before[key][i], after[key][i]):
						changes.append("people." + str(i))
			else:
				changes.append(str(key))
	check(changes.is_empty(), "存读完整 " + tag + " " + str(changes))


func run_logic() -> void:
	if not await boot():
		return
	if not await cook_soup_pack():
		return
	var market = sim.days.market
	var book = sim.days.craft
	# 第一天（周六）空货实走到摊前，开摊必须拒绝。
	var idx: int = Market.suggested(sim)
	snap_goods("D1开局")
	check(market.travel(sim, idx), "第一天前往 %d 号摊" % (idx + 1))
	if not arrive_all("第一天摊车"):
		return
	check(Market.spot(sim) == idx, "到达摊前")
	check(not market.open_stall(sim, idx, 1, 1), "周六空货开摊失败")
	check(market.error == "没有能卖的货。先做点菜，或带些蔬果和手作来吧。", "周六空货文案", market.error)
	if not go_team("厨房"):
		return
	# UI：空货引导前往手工台，草稿必须保留。
	book.stamp(0, Vector2i(120, 80), 0)
	check(book.draft.marks.size() == 1, "半成品落笔")
	game.ui.show_page("周末集市")
	await frames(2)
	check(has_text("还没备货。画一笔或盖个章"), "空货提示可见")
	check(press_button("接着做手上的作品"), "空货引导按钮")
	await frames(2)
	check(game.ui.page == "手工台", "引导打开手工台", game.ui.page)
	check(book.draft.marks.size() == 1, "手工台草稿未被清空", book.draft.marks.size())
	var daily = game.ui.daily
	check(daily.back.visible and daily.back.tooltip_text == "回到周末集市", "返回按钮指向原入口",
			[daily.back.visible, daily.back.tooltip_text])
	daily.back.pressed.emit()
	await frames(2)
	check(game.ui.page == "周末集市", "返回原入口", game.ui.page)
	# 半成品继续做并完成，再从作品册公开寄售。
	book.stamp(2, Vector2i(200, 140), 3)
	var id0: int = book.finish(sim)
	check(id0 == 0, "半成品继续做完成 1 号作品", book.error)
	check(book.entry(0).state == Craft.HOME and book.entry(0).owner == sim.selected, "1 号在当前人收藏")
	game.ui.rebuild()
	await frames(2)
	check(press_button("从作品册挑一件"), "作品册引导")
	await frames(2)
	check(game.ui.page == "手工台", "引导进作品册", game.ui.page)
	check(int(game.ui.craft_menu._tab) == 2 and int(game.ui.craft_menu._selected) == id0,
			"作品册直达当前人可交件", [int(game.ui.craft_menu._tab), int(game.ui.craft_menu._selected)])
	check(press_button("交给周末集市"), "作品册交给集市按钮")
	await frames(2)
	check(book.entry(id0).state == Craft.MARKET, "寄售状态生效", book.entry(id0).state)
	check(book.market_items().size() == 1, "寄售进入摊货", book.market_items().size())
	check(press_button("回到周末集市"), "作品册返回集市按钮")
	await frames(2)
	check(game.ui.page == "周末集市", "作品册回跳原入口", game.ui.page)
	# for_market 优先级：已送人/展架/封顶/他人全部略过，只取当前人最新收藏。
	var id1: int = finish_work(book, "送人件")
	check(book.gift(sim, id1, 1), "已送人件归属伙伴", book.error)
	var id2: int = finish_work(book, "展架件")
	check(book.display(sim, id2, 0), "展架件上架", book.error)
	var id3: int = finish_work(book, "封顶件")
	cap_work(book, id3)
	var id4: int = finish_work(book, "可交摊件")
	check(book.for_market(0) == id4, "优先当前人最新收藏", book.for_market(0))
	check(book.for_market(1) == id1, "他人视角取自己收藏", book.for_market(1))
	check(book.consign(sim, id4), "寄售可交摊件", book.error)
	check(book.for_market(0) == -1, "寄售后无可交件", book.for_market(0))
	snap_goods("寄售后")
	# 第二次实走到摊，开张、挂价、招呼、打包。
	idx = Market.suggested(sim)
	check(market.travel(sim, idx), "二次前往摊车")
	if not arrive_all("二次摊车"):
		return
	check(Market.spot(sim) == idx, "二次到达摊前")
	check(market.open_stall(sim, idx, 1, 1), "周六开张", market.error)
	check(market.cart == idx and market.owner == 0, "摊主就位")
	var key4 := "c:%d:0" % id4
	check(market.list_good(sim, key4, 1), "挂 1 元价签", market.error)
	check(market.shelf.size() == 1, "货架一件", market.shelf.size())
	check(market.greet(sim), "招呼客人", market.error)
	check(market.pack(sim, key4), "打包", market.error)
	check(book.entry(id4).state == Craft.MARKET and book.entry(id4).owner == 0, "客人结账前不卖")
	snap_goods("打包后")
	save_compare("midstall")
	var due: int = market.change_due()
	var money_before: int = sim.bag.money
	check(market.checkout(sim, due), "找零成交", market.error)
	check(sim.bag.money == money_before + 1, "售出入账 1 元", sim.bag.money - money_before)
	check(book.entry(id4).state == Craft.SOLD and int(book.entry(id4).owner) == -1, "成交后售出转移")
	check(market.sold == 1 and market.revenue == 1, "当日账本", [market.sold, market.revenue])
	check(book.for_market(0) == -1, "已售与寄售后无可交件", book.for_market(0))
	# 换队：非摊主不能管摊，页面给出租回提示。
	sim.select(1)
	check(not market._check(sim) and market.error == "请摊主回到自己的摊前。", "换队后摊位锁定", market.error)
	game.ui.rebuild()
	await frames(2)
	check(has_text("这摊由"), "换队提示可见")
	sim.select(0)
	check(market._check(sim), "换回摊主可继续")
	# 离开摊位：挂价与管摊都拒绝，页面给出租回按钮。
	var away: int = (idx + 1) % 4
	sim.order(0, Market.landing(away), "走开一下")
	if not arrive_actor("走开"):
		return
	check(Market.spot(sim) != market.cart, "已离开摊位")
	check(not market.list_good(sim, "c:%d:0" % id0, 1), "离开后拒绝挂价", market.error)
	game.ui.rebuild()
	await frames(2)
	check(has_text("离开时摊位暂停"), "离开提示可见", [game.ui.page, page_labels().slice(0, 10)])
	check(press_button("回到 %d 号摊" % (market.cart + 1)), "返回摊位按钮")
	if not arrive_actor("回摊"):
		return
	check(Market.spot(sim) == market.cart, "回到摊位")
	# 撤回守卫：挂着价签不能收回，撤签后才行。
	var key0 := "c:%d:0" % id0
	check(market.list_good(sim, key0, 1), "挂 0 号作品价签", market.error)
	check(not book.take_back(sim, id0), "有价签拒收回", book.error)
	check(book.error == "请先在周末集市撤下这件作品的价签。", "收回文案", book.error)
	check(market.unlist(sim, key0), "撤下价签", market.error)
	check(book.take_back(sim, id0), "撤签后收回", book.error)
	check(book.entry(id0).state == Craft.HOME and int(book.entry(id0).slot) == -1, "收回后回收藏")
	check(book.for_market(0) == id0, "收回后最新可交", book.for_market(0))
	# 17 时闭市。
	tick_same_day(1019.0)
	var close_msg := ""
	var guard2 := 0
	while market.cart >= 0 and guard2 < 400:
		step()
		guard2 += 1
		if market.cart < 0 and close_msg == "":
			close_msg = String(market.message)
	if close_msg == "":
		market.update(sim, 0.)
		close_msg = String(market.message)
	check(market.cart == -1 and market.shelf.is_empty(), "17 时闭市清摊", market.cart)
	check(close_msg.contains("集市收摊啦"), "闭市文案", close_msg)
	check(market.sold == 1 and market.revenue == 1, "闭市保留营业额", [market.sold, market.revenue])
	var closed_diary := false
	for key: int in sim.days.diary.pages:
		for line: Dictionary in sim.days.diary.pages[key]["lines"]:
			if "集市收摊" in String(line["detail"]):
				closed_diary = true
	check(closed_diary, "闭市写入日记")
	check(not market.open_stall(sim, idx, 1, 1), "闭市后拒绝开摊", market.error)
	# 第二天（周日）开局仍空货。
	sim.sleep_together()
	var sunday := next_day_key(20261226)
	if not tick_until(sunday, 540.0):
		return
	check(Market.weekday(sim) == 0, "第二天是周日集市日", Market.weekday(sim))
	var idx2: int = Market.suggested(sim)
	check(market.travel(sim, idx2), "周日前往摊车")
	if not arrive_all("周日摊车"):
		return
	check(not market.open_stall(sim, idx2, 1, 1), "周日空货开摊失败")
	check(market.error == "没有能卖的货。先做点菜，或带些蔬果和手作来吧。", "周日空货文案", market.error)
	check(market.cart == -1, "周日未开摊")
	snap_goods("D2开局")


func run_full96() -> void:
	if not await boot():
		return
	if not await cook_soup_pack():
		return
	var book = sim.days.craft
	# 96 件占满并全部送出，自己收藏里没有任何可交摊的作品。
	for i in Craft.MAX_WORKS:
		draw_one(book)
		var id: int = book.finish(sim)
		if not check(id == i, "第 %d 件完成" % (i + 1), book.error):
			return
		var recipient: int = 1 + (i % 4)
		if not book.gift(sim, id, recipient):
			check(false, "送出第 %d 件给 %d" % [id + 1, recipient], book.error)
			return
	check(book.entries.size() == Craft.MAX_WORKS, "手工册 96 件占满", book.entries.size())
	check(book.for_market(sim.selected) == -1, "96 件全部无可用 for_market=-1")
	check(sim.days.market.goods(sim).is_empty(), "96 件无可用时摊货为空")
	# UI：备选去厨房。
	game.ui.show_page("周末集市")
	await frames(2)
	check(has_text("还没备货。可以做份家常菜"), "满册提示导向厨房")
	check(press_button("看看家庭厨房"), "备选去厨房按钮")
	await frames(2)
	check(game.ui.page == "家庭厨房", "备选入口打开家庭厨房", game.ui.page)
	var daily = game.ui.daily
	check(daily.back.visible and daily.back.tooltip_text == "回到周末集市", "厨房页返回指向原入口")
	daily.back.pressed.emit()
	await frames(2)
	check(game.ui.page == "周末集市", "厨房页返回原入口", game.ui.page)
	# 第 97 件拒绝。
	draw_one(book)
	var extra: int = book.finish(sim)
	check(extra == -1 and book.error == "手工册放满了。", "第 97 件拒绝", [extra, book.error])
	# 实走到摊前，开摊仍然失败。
	var idx: int = Market.suggested(sim)
	check(sim.days.market.travel(sim, idx), "前往摊车")
	if not arrive_all("摊车"):
		return
	check(Market.spot(sim) == idx, "到达摊前")
	check(not sim.days.market.open_stall(sim, idx, 1, 1), "96 件无可用开摊失败")
	check(sim.days.market.error == "没有能卖的货。先做点菜，或带些蔬果和手作来吧。", "开摊文案", sim.days.market.error)
	snap_goods("满册")


func write_report() -> void:
	var market = sim.days.market
	var book = sim.days.craft
	report = {"mode": mode, "checks": checks, "failures": failures, "failures_log": failures_log,
			"findings": findings, "ticks": ticks, "fingerprints": fingers, "rows": report_rows,
			"day": Diary.day(sim), "clock": sim.clock_text(),
			"market": {"sold": market.sold, "revenue": market.revenue, "cart": market.cart,
				"day": market.day, "turn": market.turn},
			"craft": {"entries": book.entries.size(), "for_market": book.for_market(sim.selected)}}
	var f := FileAccess.open(PREFIX + "report.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()


func _run() -> void:
	if mode == "full96":
		await run_full96()
	else:
		await run_logic()
	if checks == 0:
		printerr("MARKET_PREP blocked: 没有任何检查执行")
		quit(3)
		return
	write_report()
	print("MARKET_PREP mode=%s checks=%d failures=%d findings=%d ticks=%d" % [
			mode, checks, failures, findings.size(), ticks])
	quit(1 if failures > 0 else 0)
