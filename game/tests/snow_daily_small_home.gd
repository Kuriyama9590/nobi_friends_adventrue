extends SceneTree
## 日常小家全新进度中长期验证。真实 tale.begin_daily 入口、默认 150 枚萝卜币与冰箱初始料，
## 两路线各 30 个游戏日（cook 居家生产 / social 交往娱乐）。只读生产，独立隔离存档，无头静音。

const Life := preload("res://snow_street/life.tscn")
const Sim := preload("res://snow_street/life_state.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Recipes := preload("res://snow_street/kitchen_recipes.gd")
const Market := preload("res://snow_street/weekend_market.gd")
const Shops := preload("res://snow_street/shop_plan.gd")
const Garden := preload("res://snow_street/patch_garden.gd")
const Songs := preload("res://snow_street/drum_repertoire.gd")
const Drum := preload("res://snow_street/drum_song.gd")
const DrumAudio := preload("res://snow_street/drum_audio.gd")
const HabitChoices := preload("res://snow_street/friend_habits_choices.gd")
const BooksB := preload("res://snow_street/family_reading_books.gd")

const TICK := 0.12
const PREFIX := "user://small_home_"

var paths: Array
var game: Node
var sim: Sim
var route := ""
var team_all := true
var checks := 0
var failures := 0
var failures_log: Array = []
var findings: Array = []
var stats_rows: Array = []
var invites_total := 0
var invites_unique: Dictionary = {}
var duet_rounds := 0
var errand_count := 0
var market_income := 0
var ticks := 0
var expected_money := 0
var route_mode := "both"
var report := {}
var invite_seen := {}
var invite_order: Array = []
var day_offers := {}
var runs_seen := {}
var script_polls := 0
var script_responses := 0
var script_accepts := 0
var missed_invites := 0
var last_invite_id := -1
var last_combo := ""
var consecutive_repeats := 0
var solo_runs := 0
var pair_runs := 0


func _initialize() -> void:
	var user := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var home_dir := ProjectSettings.globalize_path("res://builds/verify/glm-days/small-home").replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not user.contains(home_dir):
		printerr("SMALL_HOME isolation failed: user=%s display=%s audio=%s" % [
				OS.get_user_data_dir(), DisplayServer.get_name(), AudioServer.get_driver_name()])
		quit(2)
		return
	var district: Node = load("res://snow_street/district.scn").instantiate()
	paths = district.get_meta("paths")
	district.free()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--route="):
			route_mode = arg.get_slice("=", 1)
	_run.call_deferred()


func check(ok: bool, label: String, data: Variant = null) -> bool:
	checks += 1
	if ok:
		return true
	failures += 1
	failures_log.append({"route": route, "label": label, "data": data})
	print("FAIL ", route, " ", label, " ", data)
	return false


func finding(kind: String, detail: String) -> void:
	findings.append({"route": route, "kind": kind, "detail": detail})
	print("FINDING ", route, " ", kind, " ", detail)


func frames(count: int = 2) -> void:
	for i in count:
		await process_frame


func step() -> void:
	sim.update(TICK, Vector2.ZERO, true)
	ticks += 1
	sample_invites()


func activity_label(lead: int, index: int, paired: bool) -> String:
	var spec: Array = HabitChoices.activity(lead, index, paired)
	return String(spec[0]) + "·" + String(spec[3])


func sample_invites() -> void:
	if sim == null:
		return
	var habits = sim.days.habits
	var invite: Variant = habits.invite
	var current: int = -1
	if invite is Dictionary and not invite.is_empty():
		current = int(invite.id)
		if not invite_seen.has(current):
			var combo := "%d/%d/%d" % [int(invite.lead), int(invite.mate), int(invite.index)]
			invite_seen[current] = {"day": int(habits.day), "clock": sim.clock_text(),
					"minute": roundf(sim.minutes), "lead": int(invite.lead), "mate": int(invite.mate),
					"index": int(invite.index), "what": activity_label(int(invite.lead), int(invite.index), true),
					"combo": combo, "issued": float(invite.start), "seen": float(sim.time),
					"latency": roundf(maxf(0.0, float(sim.time) - float(invite.start))), "outcome": "pending"}
			invite_order.append(current)
			var gday: int = Diary.day(sim)
			invite_seen[current]["gday"] = gday
			invite_seen[current]["day_lag"] = int(habits.day) != gday
			day_offers[gday] = int(day_offers.get(gday, 0)) + 1
			if int(day_offers[gday]) == 4:
				finding("邀约", "单日邀约超过三次 day=" + str(gday))
			if combo == last_combo:
				consecutive_repeats += 1
			last_combo = combo
	elif last_invite_id >= 0 and invite_seen.has(last_invite_id) and String(invite_seen[last_invite_id]["outcome"]) == "pending":
		invite_seen[last_invite_id]["outcome"] = "错过窗口"
		invite_seen[last_invite_id]["gone_clock"] = sim.clock_text()
		missed_invites += 1
	last_invite_id = current
	for row: Dictionary in habits.runs.values():
		var rid: int = int(row.id)
		if not runs_seen.has(rid):
			runs_seen[rid] = {"day": Diary.day(sim), "lead": int(row.lead), "mate": int(row.mate),
					"what": activity_label(int(row.lead), int(row.index), int(row.mate) >= 0)}
			if int(row.mate) >= 0:
				pair_runs += 1
			else:
				solo_runs += 1


func day_summary(key: int) -> void:
	var accepted := 0
	var missed := 0
	var other := 0
	for id: int in invite_order:
		var row: Dictionary = invite_seen[id]
		if int(row["gday"]) != int(key):
			continue
		match String(row["outcome"]):
			"接受":
				accepted += 1
			"错过窗口":
				missed += 1
			_:
				other += 1
	stats_rows.append({"route": route, "tag": "day_invites", "day": key,
			"offers": int(day_offers.get(key, 0)), "accepted": accepted, "missed": missed,
			"other": other, "count_used": int(sim.days.habits.count)})
	print("INVITES ", route, " D", key, " issued=", int(day_offers.get(key, 0)),
			" accepted=", accepted, " missed=", missed, " other=", other)


func invite_reconcile() -> void:
	# 全期对账：按事件发生的游戏日期归组，逐条与每日总和一致，各时段不重发，到期后无刷屏。
	var habits = sim.days.habits
	var by_day: Dictionary = {}
	var lags := 0
	for id: int in invite_order:
		var row: Dictionary = invite_seen[id]
		var gday: int = int(row["gday"])
		if not by_day.has(gday):
			by_day[gday] = []
		(by_day[gday] as Array).append(row)
		if bool(row.get("day_lag", false)):
			lags += 1
	var keys: Array = by_day.keys()
	keys.sort()
	var total := 0
	for key: int in keys:
		var rows: Array = by_day[key]
		total += rows.size()
		check(int(day_offers.get(key, 0)) == rows.size(), "每日总和与逐条一致 " + str(key),
				[int(day_offers.get(key, 0)), rows.size()])
		check(rows.size() <= int(habits.MAX_OFFERS), "单日不超过三次 " + str(key), rows.size())
		rows.sort_custom(func(a, b): return float(a["issued"]) < float(b["issued"]))
		var last_issued := -1.0
		var seen_combo: Dictionary = {}
		for k in rows.size():
			var row: Dictionary = rows[k]
			check(float(row["minute"]) >= float(habits.OFFER_FROM[k]), "第" + str(k + 1) + "封在自身窗口 " + str(key),
					[float(row["minute"]), float(habits.OFFER_FROM[k])])
			var combo := String(row["combo"])
			check(not seen_combo.has(combo), "同日组合不重发 " + str(key), combo)
			seen_combo[combo] = true
			if last_issued >= 0.0:
				check(float(row["issued"]) - last_issued >= float(habits.PAUSE_TIME) - 0.5,
						"到期后无重发刷屏 " + str(key), float(row["issued"]) - last_issued)
			last_issued = float(row["issued"])
	check(total == invite_order.size(), "全期逐条总数一致", [total, invite_order.size()])
	var accepted := 0
	var missed := 0
	for id: int in invite_order:
		if String(invite_seen[id]["outcome"]) == "接受":
			accepted += 1
		else:
			missed += 1
	stats_rows.append({"route": route, "tag": "invite_totals", "offers": invite_order.size(),
			"accepted": accepted, "missed": missed, "lags": lags,
			"script_polls": script_polls, "script_responses": script_responses})
	print("INVITE_TOTALS ", route, " issued=", invite_order.size(), " accepted=", accepted,
			" missed=", missed, " lags=", lags, " polls=", script_polls,
			" responses=", script_responses)


func idle() -> bool:
	return sim.people.all(func(a): return a.tasks.is_empty() and a.stair < 0. and a.busy == "")


func busy_labels() -> Array:
	var result: Array = []
	for a in sim.people:
		if String(a.busy) != "":
			result.append(String(a.busy))
		elif a.tasks.size():
			result.append(String(a.tasks[0].label))
		else:
			result.append("空闲")
	return result


func arrive_all(label: String) -> bool:
	for frame in 2400:
		step()
		if idle():
			step()
			return true
	return check(false, "行程超时 " + label, busy_labels())


func arrive_actor(label: String) -> bool:
	for frame in 2400:
		step()
		var a: Dictionary = sim.actor()
		if a.tasks.is_empty() and a.busy == "" and a.stair < 0.:
			step()
			return true
	return check(false, "行程超时(主角) " + label, busy_labels())


func go(place: String, solo := false) -> bool:
	if not sim.Plan.PLACES.has(place):
		return check(false, "无效地名 " + place)
	var alone: bool = solo or not team_all
	sim.visit(place, false, "", "", 0., alone)
	if alone:
		if not arrive_actor(place):
			return false
	else:
		if not arrive_all(place):
			return false
	var loc: Array = sim.Plan.PLACES[place]
	return check(sim.actor().zone == loc[0] and sim.actor().p.distance_to(Vector2(loc[1], loc[2])) < .16,
			"实走 " + place)


func tick_until(key: int, minute: float) -> bool:
	var count := 0
	while Diary.day(sim) < key or (Diary.day(sim) == key and sim.minutes < minute):
		if count >= 370000:
			return check(false, "时钟停滞", [Diary.day(sim), key, sim.minutes])
		step()
		count += 1
	return check(Diary.day(sim) == key, "推进到 " + str(key), [Diary.day(sim), sim.clock_text()])


func tick_same_day(minute: float) -> void:
	var start_day: int = Diary.day(sim)
	var count := 0
	while Diary.day(sim) == start_day and sim.minutes < minute and count < 40000:
		step()
		count += 1


func stagger_idle() -> void:
	for i in 4:
		if sim.people[i].auto:
			sim.people[i].next_idle = sim.time + 10.0 + float(i) * 8.0


func sleep_and_roll(next_key: int, wake := 390.0) -> bool:
	sim.sleep_together()
	var ok := tick_until(next_key, wake)
	check(int(sim.days.habits.count) == 0, "跨日名额重置 " + str(next_key), int(sim.days.habits.count))
	return ok


func next_day_key(key: int) -> int:
	var unix := Time.get_unix_time_from_datetime_dict({"year": key / 10000, "month": key / 100 % 100,
			"day": key % 100, "hour": 0, "minute": 0, "second": 0})
	var t := Time.get_date_dict_from_unix_time(int(unix) + 86400)
	return int(t.year) * 10000 + int(t.month) * 100 + int(t.day)


func stock_all(item: String) -> int:
	var total := 0
	for box in 8:
		total += sim.bag.quantity(box, item)
	return total


func shop_open(shop: String) -> bool:
	var hours: Array = sim.Pantry.Catalog.hours(shop)
	if hours.size() < 2:
		return true
	return sim.minutes >= float(hours[0]) * 60. and sim.minutes < float(hours[1]) * 60.


func wait_open(shop: String) -> bool:
	if shop_open(shop):
		return true
	var hours: Array = sim.Pantry.Catalog.hours(shop)
	var open_at: float = float(hours[0]) * 60.
	var start_day: int = Diary.day(sim)
	var count := 0
	while Diary.day(sim) == start_day and not shop_open(shop) and count < 40000:
		step()
		count += 1
	return check(shop_open(shop), "等到开门 " + shop, sim.clock_text())


func buy(shop: String, item: String) -> bool:
	if not wait_open(shop):
		return false
	var price: int = sim.Pantry.Catalog.price(shop, item)
	if sim.bag.money < price:
		finding("钱不够", "买不起 " + shop + " " + item + "，需要 " + str(price) + " 枚萝卜币，剩余 " + str(sim.bag.money) + " 枚")
		return false
	var zone: int = Shops.FIRST + Shops.NAMES.find(shop)
	var old: int = sim.bag.quantity(sim.selected, item)
	sim.order(zone, Shops.checkout(zone), shop, false, "购物", item, 1.1, true)
	if not arrive_actor("购买 " + item):
		return false
	if not check(sim.bag.quantity(sim.selected, item) == old + 1, "购入 " + shop + " " + item + " " + str(price) + " 枚萝卜币",
			{"money": sim.bag.money, "msg": sim.message}):
		return false
	expected_money -= price
	return check(sim.bag.money == expected_money, "钱账一致 " + item, sim.bag.money)


func errand_once() -> void:
	var offers: Array = sim.days.ledger.offers()
	var job: Dictionary = {}
	for offer: Dictionary in offers:
		if String(offer.item) == "":
			job = offer
			break
	if job.is_empty():
		return
	if not sim.days.accept(sim, job.token):
		finding("委托", "接单失败 " + str(job))
		return
	if not go(String(job.place), true):
		return
	var coins: int = sim.days.purse.coins
	if sim.days.finish(sim, sim.selected, job.token):
		errand_count += 1
		expected_money += int(job.pay)
		check(sim.days.purse.coins == coins + int(job.pay) and sim.bag.money == expected_money,
				"委托全额一次到账，萝卜币 +" + str(job.pay))
	else:
		finding("委托", "完成失败 " + str(job))


func durable() -> Dictionary:
	var cfg: ConfigFile = sim.snapshot()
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


func reload_at(tag: String) -> bool:
	var path := PREFIX + route + "_" + tag + ".cfg"
	var before := durable()
	if not check(sim.save_at(path), "保存 " + tag):
		return false
	var next := Sim.new(paths)
	if not check(next.read_at(path), "新实例读档 " + tag):
		return false
	sim = next
	var after := durable()
	var changes: Array = []
	for key in before:
		if not same(before[key], after[key]):
			changes.append(key)
	if "days" in changes:
		for key in before.days:
			if not same(before.days[key], after.days.get(key)):
				changes.append("days." + str(key))
	return check(changes.is_empty(), "读档完整 " + tag + " " + str(changes))


func first_five() -> void:
	var start: float = sim.minutes
	var last: String = String(sim.message)
	var said: Array = []
	var invite_seen := false
	for i in 45:
		step()
		if String(sim.message) != last:
			said.append(String(sim.message))
			last = String(sim.message)
		if not sim.days.habits.invite.is_empty():
			invite_seen = true
	check(sim.minutes - start >= 5.0 - TICK, "开场 5 分钟可推进", sim.minutes - start)
	check(sim.days.tale.key == "daily", "开场仍为日常", sim.days.tale.key)
	stats_rows.append({"route": route, "tag": "first5", "said": said,
			"busy": busy_labels(), "invite": invite_seen})


func away_reload_cycle(tag: String) -> void:
	var before_card: int = sim.days.snow_card(sim.minutes)
	if not go("雪灯夜市", true):
		return
	var boundary: float = (floorf(sim.minutes / 15.0) + 1.0) * 15.0
	var start_day: int = Diary.day(sim)
	var count := 0
	while Diary.day(sim) == start_day and sim.minutes < boundary + 1.0 and count < 20000:
		step()
		count += 1
	go("客厅", true)
	stats_rows.append({"route": route, "tag": tag,
			"snow": [before_card, sim.days.snow_card(sim.minutes)]})
	reload_at(tag)


func stats(tag: String) -> void:
	var info: Dictionary = sim.days.calendar.day_info(sim, Diary.day(sim))
	var diary_dates: Array = sim.days.diary.dates()
	var diary_lines := 0
	for key: int in sim.days.diary.pages:
		diary_lines += (sim.days.diary.pages[key]["lines"] as Array).size()
	var favorites: Array = []
	for i in 5:
		favorites.append(String(sim.days.habits.profile(sim, i).get("favorite", "")))
	var repeats := 0
	for k: String in invites_unique:
		if int(invites_unique[k]) > 1:
			repeats += 1
	var bonds_detail: Array = sim.days.bonds.events.duplicate(true)
	if bonds_detail.size() > 6:
		bonds_detail = bonds_detail.slice(bonds_detail.size() - 6)
	stats_rows.append({"route": route, "tag": tag, "day": Diary.day(sim), "clock": sim.clock_text(),
			"money": sim.bag.money, "errands": errand_count,
			"market_income": market_income, "diary_dates": diary_dates.size(),
			"diary_lines": diary_lines, "bonds": sim.days.bonds.events.size(),
			"bonds_detail": bonds_detail, "invites_total": invites_total,
			"invites_unique": invites_unique.size(), "invites_repeated": repeats,
			"favorites": favorites, "kitchen_entries": sim.days.kitchen.entries.size(),
			"garden": [String(sim.days.garden.caption(sim, 0)), String(sim.days.garden.caption(sim, 1))],
			"market_sold": sim.days.market.sold, "mail": sim.days.mail.letters.size(),
			"mail_unread": sim.days.mail.unread(sim), "placed": sim.days.placed.size(),
			"tickets": int(sim.arcade.get("tickets", 0)), "tale": sim.days.tale.key,
			"festival": info.festival, "market_day": info.market, "duet_rounds": duet_rounds,
			"tea_favorite": String(sim.days.tea.favorite(sim.selected)),
			"tea_when": String(sim.days.tea.when()), "missed_invites": missed_invites,
			"script_polls": script_polls, "solo_runs": solo_runs, "pair_runs": pair_runs})
	print("TRACE ", route, " ", tag, " ", Diary.day(sim), " ", sim.clock_text(), " 萝卜币余额 ", sim.bag.money,
			" 日记", diary_dates.size(), "/", diary_lines, " 经历",
			sim.days.bonds.events.size(), " 邀约", invites_total, " 摆摊收入 ", market_income, " 枚 摊售",
			sim.days.market.sold, " 委托", errand_count)


func checkpoint(tag: String) -> void:
	stats(tag)
	check(sim.bag.money == expected_money, tag + " 钱账一致", [sim.bag.money, expected_money])
	check(sim.days.tale.key == "daily", tag + " 无假故事成就", sim.days.tale.key)
	reload_at(tag)


func garden_morning() -> void:
	if not go("后院菜园"):
		return
	var garden = sim.days.garden
	for plot in Garden.BOXES:
		var stage_now: int = garden.stage(sim, plot)
		if stage_now == Garden.READY:
			var before: int = sim.bag.quantity(6, "胡萝卜")
			if garden.harvest(sim, plot, [4]):
				check(sim.bag.quantity(6, "胡萝卜") >= before, "收成入库 " + str(plot))
			else:
				finding("菜园", "收成失败 " + garden.error)
		elif stage_now != Garden.EMPTY:
			garden.water(sim, plot, 4)
		elif stock_all("胡萝卜") > 0:
			if not garden.plant(sim, plot, "胡萝卜"):
				finding("菜园", "播种失败 " + garden.error)


func cook_round(first: bool) -> void:
	var plan: Dictionary = Recipes.recipe("胡萝卜浓汤")
	var need: Dictionary = Recipes.needs(plan)
	for item: String in need:
		var missing: int = int(need[item]) - stock_all(item)
		var shop: String = "田野集" if item == "胡萝卜" else "雪灯便利店"
		while missing > 0:
			if not buy(shop, item):
				return
			missing -= 1
	if not go("厨房"):
		return
	var kitchen = sim.days.kitchen
	var id: int = kitchen.cook(sim, plan, 1)
	if not check(id >= 0, "实际备料 胡萝卜浓汤", kitchen.error):
		return
	if first:
		if not kitchen.pack(sim, id, sim.selected, "兔耳盒", 0):
			finding("便当", "装随身盒失败 " + kitchen.error)
	else:
		var first_taste: bool = "胡萝卜浓汤" not in sim.days.savings.plates
		if not kitchen.share(sim, id, [0, 1, 2]):
			finding("便当", "分食失败 " + kitchen.error)
		else:
			if first_taste:
				expected_money += sim.days.Purse.COURSE_REWARD
			check("胡萝卜浓汤" in sim.days.savings.plates and sim.bag.money == expected_money
					and sim.days.purse.coins == expected_money, "分餐只在首尝时发萝卜币", sim.bag.money)
	check(kitchen.left(id) == 0, "浓汤份量守恒", kitchen.left(id))


func eat_bento() -> void:
	var kitchen = sim.days.kitchen
	var index := -1
	for i in kitchen.packs.size():
		if String(kitchen.packs[i].get("box", "")) == "兔耳盒":
			index = i
	if index < 0:
		finding("便当", "随身盒里没有便当")
		return
	var pid: int = int(kitchen.packs[index].id)
	var used_before: int = int(kitchen.entries[pid].used)
	if kitchen.eat_pack(sim, index):
		check(int(kitchen.entries[pid].used) == used_before + 1, "便当实吃一次不重复扣")
	else:
		finding("便当", "吃便当失败 " + kitchen.error)


func market_day_a(key: int) -> void:
	var index: int = Market.suggested(sim)
	if index < 0:
		stats_rows.append({"route": route, "tag": "market_empty", "day": key})
		return
	tick_same_day(540.0)
	if not Market.daytime(sim):
		stats_rows.append({"route": route, "tag": "market_closed", "day": key})
		return
	var market = sim.days.market
	if not market.travel(sim, index):
		finding("摆摊", "出行失败 " + market.error)
		return
	if not arrive_all("集市"):
		return
	if not check(Market.spot(sim) == index, "摆摊位置正确", index):
		return
	if not market.open_stall(sim, index, 1, 1, 1):
		finding("摆摊", "开摊失败 " + market.error)
		return
	var sold := 0
	for row: Dictionary in market.goods(sim):
		if sold >= 1:
			break
		if market.list_good(sim, row.key, 1) and market.greet(sim) and market.pack(sim, row.key):
			sold += 1
		else:
			finding("摆摊", "上架或打包失败 " + market.error)
	if sold > 0:
		var money_before: int = sim.bag.money
		if market.checkout(sim, market.change_due()):
			var income: int = sim.bag.money - money_before
			market_income += income
			expected_money += income
			check(sim.bag.money == expected_money, "摆摊收入入账 " + str(income) + " 枚萝卜币")
		else:
			finding("摆摊", "收款失败 " + market.error)
	if not market.close(sim):
		finding("摆摊", "收摊失败 " + market.error)
	check(sim.bag.money == expected_money, "摆摊后钱账", [sim.bag.money, expected_money])


func diary_has(fragment: String) -> bool:
	var found := false
	for key: int in sim.days.diary.pages:
		for line: Dictionary in sim.days.diary.pages[key]["lines"]:
			if fragment in String(line["detail"]):
				found = true
	return found


func habits_round(wait_minute := -1.0, limit := 150.0) -> void:
	script_polls += 1
	var wait_from := roundf(sim.minutes)
	var habits = sim.days.habits
	var waited := 0.0
	var seen: Array = []
	var was_invited := false
	while habits.invite.is_empty() and waited < limit and (wait_minute < 0.0 or sim.minutes < wait_minute):
		step()
		waited += TICK
		if was_invited and habits.invite.is_empty():
			seen.append(sim.clock_text())
		was_invited = not habits.invite.is_empty()
	if habits.invite.is_empty():
		var blockers: Array = []
		if int(habits.count) >= int(habits.MAX_OFFERS):
			blockers.append("次数用尽 " + str(int(habits.count)))
		if int(habits.day) != int(Diary.day(sim)):
			blockers.append("day未滚动")
		if float(habits.next_offer) > float(sim.time):
			blockers.append("未到next_offer")
		if habits._pair_running():
			blockers.append("有双人行动在跑")
		for i in 4:
			if not habits._free(sim, i):
				blockers.append(str(i) + "不空闲")
		var busy: Array = []
		for i in 4:
			var person: Dictionary = sim.people[i]
			var why: String = "空闲"
			if not bool(person.auto):
				why = "自主关闭"
			elif not person.tasks.is_empty():
				why = "忙:" + String(person.tasks[0].label)
			elif String(person.busy) != "":
				why = "忙:" + String(person.busy)
			elif bool(person.get("bath_wait", false)):
				why = "等泡澡"
			elif habits._reserved(sim, i):
				why = "合奏保留"
			busy.append(str(i) + ":" + why)
		var day_key: int = Diary.day(sim)
		var day_accepted := 0
		var day_missed := 0
		for id: int in invite_order:
			var row: Dictionary = invite_seen[id]
			if int(row["day"]) == day_key:
				if String(row["outcome"]) == "接受":
					day_accepted += 1
				elif String(row["outcome"]) == "错过窗口":
					day_missed += 1
		finding("邀约", "本次等候时段未遇邀约 day=" + str(day_key) + " 等候 " + str(wait_from) + "→" + str(roundf(sim.minutes))
				+ " 全天出" + str(int(day_offers.get(day_key, 0))) + "接" + str(day_accepted) + "错过" + str(day_missed)
				+ " " + "; ".join(blockers) + " " + "; ".join(busy) + " 窗口=" + str(seen))
		return
	invites_total += 1
	var invite: Dictionary = habits.invite
	var ikey := "%d-%d-%d" % [int(invite.lead), int(invite.mate), int(invite.index)]
	invites_unique[ikey] = int(invites_unique.get(ikey, 0)) + 1
	if not habits.respond(sim, "accept", int(invite.id)):
		finding("邀约", "接下失败 " + ikey)
		return
	script_responses += 1
	script_accepts += 1
	if invite_seen.has(int(invite.id)):
		invite_seen[int(invite.id)]["outcome"] = "接受"
	var guard := 0
	while not habits.runs.is_empty() and guard < 4200:
		step()
		guard += 1
	check(habits.runs.is_empty(), "邀约行动完成 " + ikey, habits.runs.keys())
func duet_round() -> void:
	var duet = sim.days.duet
	if String(duet.state) != "invited":
		return
	duet_rounds += 1
	if duet.respond(sim, "answered"):
		check(String(duet.state) != "invited", "合奏邀约已接", duet.state)
	else:
		finding("合奏", "应答失败 state=" + String(duet.state))


func drum_session() -> void:
	var song: Drum = Drum.new()
	song.start(1, false, Songs.KITCHEN)
	var human: Array = []
	for nt: Dictionary in song.notes:
		if int(nt.lane) == 0 and not bool(nt.cpu):
			human.append(nt)
	for nt: Dictionary in human:
		song.hit(float(nt.t), 0, bool(nt.rim))
	song.advance(DrumAudio.DURATION + 0.1)
	check(song.ended and song.tickets >= 0, "真实打完 木勺和锅盖",
			{"score": song.score, "tickets": song.tickets})
	if sim.days.duet.respond(sim, "answered"):
		duet_rounds += 1
	if sim.days.duet.remember(sim, 4, 3, "双鼓舞台", 1, 0, false, Songs.KITCHEN):
		check(diary_has("双鼓") or sim.days.bonds.events.size() > 0, "合奏留档")
	else:
		finding("合奏", "留档失败")


func reading_round() -> void:
	var reading = sim.days.furniture.reading
	if reading == null:
		finding("阅读", "找不到阅读系统")
		return
	if not go("客厅", true):
		return
	var room = sim.days.furniture
	var offered: Array = reading.companions(sim)
	var mate: int = 1
	if 1 not in offered and not offered.is_empty():
		finding("阅读", "指定读伴1当时不可用 可邀约=" + str(offered))
		mate = int(offered[0])
	if not reading.begin(sim, mate, []):
		var why: Array = ["quiet=" + str(room.quiet_room(sim)), "games=" + str(sim.days.games.active()),
				"offered=" + str(offered)]
		for who: int in [sim.selected, mate]:
			var person: Dictionary = sim.people[who]
			why.append(str(who) + ":ready=" + str(room._ready_to_sit(sim, who)) + ",tasks=" + str(person.tasks.size())
					+ ",zone=" + str(person.zone) + ",busy=" + String(person.busy))
		finding("阅读", "共读未能开始 hint=" + reading.hint + " " + " ".join(why))
		return
	var guard := 0
	while reading.active() and int(reading.step) == int(reading.Step.WALK) and guard < 1200:
		reading.update(sim)
		step()
		guard += 1
	check(int(reading.step) == int(reading.Step.SHELF), "共读落座待翻书", int(reading.step))
	if int(reading.step) == int(reading.Step.SHELF) and reading.open_book(sim, 0):
		var book_id: int = int(reading.book)
		var pages: int = BooksB.PAGES[book_id].size()
		for page in pages:
			reading.update(sim)
			step()
			if int(reading.step) == int(reading.Step.PAGE):
				check(reading.answer(sim, page % 2), "第" + str(page + 1) + "页作答")
			if int(reading.step) == int(reading.Step.REPLY) and page < pages - 1:
				check(reading.open_book(sim, book_id), "第" + str(page + 1) + "页翻页")
		reading.update(sim)
		step()
		check(int(reading.step) == int(reading.Step.REPLY), "末页答后停在回应", int(reading.step))
		check(reading.shelf(sim) and int(reading.step) == int(reading.Step.SHELF), "读完回书架")
		check(not reading.active() or int(reading.step) == int(reading.Step.SHELF), "绘本读完", int(reading.step))
		check(reading.bookmarks.has(book_id) and (reading.bookmarks[book_id]["choices"] as Array).size() == pages,
				"留下完整书签", reading.bookmarks.get(book_id, {}))
		var read_note := false
		for key: int in sim.days.diary.pages:
			for line: Dictionary in sim.days.diary.pages[key]["lines"]:
				if String(line["kind"]) == "阅读":
					read_note = true
		check(read_note, "共读写入日记")
		reading.close(sim, "读完收起")
		check(not reading.active(), "close 后收起阅读")
	else:
		finding("阅读", "开本失败 step=" + str(int(reading.step)))
func puzzle_round() -> void:
	var puzzle = sim.days.puzzle
	if not go("客厅", true):
		return
	var lock: String = puzzle.available(sim)
	if lock != "":
		finding("拼图", lock)
		return
	if not puzzle.start(sim, 6, 0):
		finding("拼图", puzzle.message)
		return
	var moves := 0
	var guard := 0
	while not puzzle.solved() and guard < 120:
		for i in puzzle.size():
			var piece: int = int(puzzle.board["pieces"][i])
			if piece != i:
				puzzle.swap(sim, i, piece)
				moves += 1
				break
		guard += 1
	check(puzzle.solved(), "拼图完成", {"moves": moves, "who": puzzle.board["who"]})


func tea_invite_evening() -> void:
	if not buy("青岚茶行", "桂花乌龙"):
		return
	var tea = sim.days.tea
	if not tea.chat(sim):
		finding("茶约", "搭话失败 " + String(tea.get("message")))
		return
	if not tea.invite(sim, true):
		finding("茶约", "邀约失败 " + String(tea.get("message")))


func tea_postpone_stale(key: int) -> void:
	var tea = sim.days.tea
	if tea.appointment.is_empty():
		return
	if int(tea.appointment.day) <= int(tea.today(sim)):
		if not tea.change(sim, true):
			finding("茶约", "延期失败 " + String(tea.get("message")))
func tea_reset() -> void:
	var tea = sim.days.tea
	if not tea.appointment.is_empty():
		if not tea.change(sim, false):
			finding("茶约", "取消失败 " + String(tea.get("message")))
	tick_same_day(600.0)
	if not buy("青岚茶行", "桂花乌龙"):
		return
	if not tea.chat(sim) or not tea.invite(sim, true):
		finding("茶约", "重新邀约失败 " + String(tea.get("message")))
func tea_host_morning() -> bool:
	var tea = sim.days.tea
	if tea.appointment.is_empty():
		finding("茶约", "重新邀约丢失")
		return false
	tick_same_day(365.0)
	go("客厅", true)
	if not tea.due(sim):
		finding("茶约", "窗口未生效 " + String(tea.when()))
		return false
	if not tea.host(sim):
		finding("茶约", "招待失败 " + String(tea.get("message")))
		return false
	check(String(tea.favorite(sim.selected)) != "", "茶约口味保留", tea.favorite(sim.selected))
	return true


func outing_round() -> void:
	var places: Array = ["便利店", "雪灯夜市", "静雪花园"]
	go(places[Diary.day(sim) % places.size()], true)
	var info: Dictionary = sim.days.calendar.day_info(sim, Diary.day(sim))
	if bool(info.market):
		go("雪灯夜市", true)


func boot_route(name: String) -> bool:
	route = name
	team_all = name == "cook"
	invites_total = 0
	invites_unique = {}
	duet_rounds = 0
	errand_count = 0
	market_income = 0
	invite_seen = {}
	invite_order = []
	day_offers = {}
	runs_seen = {}
	script_polls = 0
	script_responses = 0
	script_accepts = 0
	missed_invites = 0
	last_invite_id = -1
	last_combo = ""
	consecutive_repeats = 0
	solo_runs = 0
	pair_runs = 0
	if game != null:
		game.queue_free()
		await frames(2)
	game = Life.instantiate()
	root.add_child(game)
	await frames(4)
	if game == null or not is_instance_valid(game) or game.tale == null:
		printerr("SMALL_HOME boot blocked: Life 依赖脚本编译失败")
		return false
	game.eve.audio = false
	game.music.enabled = false
	game.chatter.enabled = false
	if not check(game.tale.running, "生活场景 tale 已 setup"):
		return false
	check(game.tale.st.key == "", "进入前无故事进度", game.tale.st.key)
	game.tale.begin_daily()
	game.set_process(false)
	if not check(game.tale.st.key == "daily", "真实日常入口生效", game.tale.st.key):
		return false
	sim = game.sim
	expected_money = sim.bag.money
	check(sim.date == 26 and absf(sim.minutes - 540.) < TICK, "入口 12/26 09:00", [sim.date, sim.minutes])
	check(sim.bag.money == sim.bag.INITIAL_MONEY, "默认钱包 " + str(sim.bag.INITIAL_MONEY), sim.bag.money)
	check(sim.days.purse.unlocked and sim.days.purse.coins == sim.bag.INITIAL_MONEY, "日常奖励解锁，初始萝卜币与背包一致", sim.days.purse.coins)
	check(sim.bag.quantity(6, "胡萝卜") == 2 and sim.bag.quantity(6, "牛奶") == 1,
			"冰箱初始浓汤料与入口提示一致", sim.bag.items(6))
	var kitchen_zone: int = sim.Plan.PLACES["厨房"][0]
	check(sim.people.all(func(a): return a.zone == kitchen_zone), "全家从厨房开始")
	check(sim.days.diary.pages.is_empty(), "全新日记为空")
	check(sim.days.bonds.events.is_empty(), "全新共同经历为空")
	check(sim.days.tale.key == "daily", "无假故事成就，进度为 daily", sim.days.tale.key)
	game.queue_free()
	await frames(2)
	game = null
	return true


func run_cook() -> void:
# COOK_V2_MARKER
	if not await boot_route("cook"):
		return
	first_five()
	away_reload_cycle("D1away")
	var n := 1
	while n <= 30:
		var key: int = Diary.day(sim)
		garden_morning()
		errand_once()
		if n % 2 == 1:
			cook_round(n == 1)
		if n == 2:
			eat_bento()
		var info: Dictionary = sim.days.calendar.day_info(sim, key)
		if bool(info.market):
			market_day_a(key)
		if n in [1, 2, 7, 30]:
			if n == 7:
				check(sim.year == 2027 and sim.month == 1, "自然跨年到 2027-01", [sim.year, sim.month])
			checkpoint("D%02d" % n)
		if n < 30:
			sleep_and_roll(next_day_key(key), 390.0)
		n += 1

func run_social() -> void:
	if not await boot_route("social"):
		return
	first_five()
	sim.select(4)
	for i in [0, 1, 2, 3]:
		sim.detach(i)
	for i in [0, 1, 2, 3]:
		sim.people[i].auto = true
		sim.people[i].next_idle = 0.
	stagger_idle()
	team_all = false
	away_reload_cycle("D1away")
	var n := 1
	var missed := 0
	var tea_hosted := false
	while n <= 30:
		var key: int = Diary.day(sim)
		if n >= 2 and n <= 8:
			tick_same_day(330.0)
			go("雪灯夜市", true)
			tick_same_day(481.0)
			go("客厅", true)
			if not sim.days.tea.appointment.is_empty() and int(sim.days.tea.appointment.day) == int(sim.days.tea.today(sim)):
				missed += 1
			tea_postpone_stale(key)
		if n == 1:
			puzzle_round()
			reading_round()
			tea_invite_evening()
		if n == 9:
			tea_hosted = tea_host_morning()
		else:
			habits_round(700.0, 400.0)
		duet_round()
		if n == 7:
			drum_session()
		if n == 8:
			tea_reset()
		outing_round()
		errand_once()
		habits_round(1005.0, 430.0)
		day_summary(key)
		if n in [1, 2, 7, 30]:
			if n == 7:
				check(sim.year == 2027 and sim.month == 1, "自然跨年到 2027-01", [sim.year, sim.month])
			checkpoint("D%02d" % n)
		if n < 30:
			sleep_and_roll(next_day_key(key), 330.0)
			stagger_idle()
		n += 1
	stats_rows.append({"route": route, "tag": "summary", "missed_tea": missed,
			"tea_hosted": tea_hosted})
	if missed != 7:
		finding("漏约", "计划漏约 7 次，实际记到 " + str(missed))
	if not tea_hosted:
		finding("茶约", "漏约一周后的补约招待未走通")
	invite_reconcile()


func write_report() -> void:
	var invite_rows: Array = []
	for id: int in invite_order:
		invite_rows.append(invite_seen[id])
	report = {"checks": checks, "failures": failures, "failures_log": failures_log,
			"findings": findings, "stats": stats_rows, "ticks": ticks, "invites": invite_rows,
			"script_polls": script_polls, "script_responses": script_responses,
			"script_accepts": script_accepts, "missed_invites": missed_invites,
			"consecutive_repeats": consecutive_repeats, "solo_runs": solo_runs,
			"pair_runs": pair_runs}
	var f := FileAccess.open(PREFIX + "report.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()


func _run() -> void:
	if route_mode != "social":
		await run_cook()
	if route_mode != "cook":
		await run_social()
	if checks == 0:
		printerr("SMALL_HOME blocked: 没有任何检查执行")
		quit(3)
		return
	write_report()
	print("SMALL_HOME checks=%d failures=%d findings=%d ticks=%d" % [
			checks, failures, findings.size(), ticks])
	for row in stats_rows:
		if row.has("tag") and row.has("money"):
			print("STATS ", row.route, " ", row.tag, " ", row.day, " 萝卜币余额 ", row.money,
					" 日记", row.diary_dates, "/", row.diary_lines, " 经历", row.bonds, " 邀约",
					row.invites_total, " 摆摊收入 ", row.market_income, " 枚 摊售", row.market_sold)
	quit(1 if failures > 0 else 0)
