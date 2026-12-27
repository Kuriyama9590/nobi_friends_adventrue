extends SceneTree
## 食材来源专项：只测自家收成与买来食材的账本、厨房、钓鱼、集市与存读。
## 只写 game/builds/verify/glm-days/harvest 隔离目录；不改生产实现。

const Sim := preload("res://snow_street/life_state.gd")
const Pantry := preload("res://snow_street/pantry.gd")
const Recipes := preload("res://snow_street/kitchen_recipes.gd")
const Catalog := preload("res://snow_street/shop_catalog.gd")
const RiverPark := preload("res://snow_street/river_park.gd")

var checks := 0
var failures := 0
var failures_log: Array = []
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mode := "logic"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.get_slice("=", 1)
	var user := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var root := ProjectSettings.globalize_path("res://builds/verify/glm-days/harvest").replace("\\", "/").to_lower()
	var isolated := user.contains(root) and DisplayServer.get_name() == "headless" \
			and AudioServer.get_driver_name() == "Dummy" and mode == "logic"
	if not isolated:
		printerr("HARVEST isolation failed: user=%s display=%s audio=%s mode=%s" % [
			OS.get_user_data_dir(), DisplayServer.get_name(), AudioServer.get_driver_name(), mode])
		quit(2)
		return
	report = {"mode": mode, "display": DisplayServer.get_name(), "audio_driver": AudioServer.get_driver_name(),
		"godot_user_dir": OS.get_user_data_dir(), "checks": 0, "failures": 0, "failures_detail": []}
	priority_and_boxes()
	cooking_flows()
	outside_flows()
	rollback_and_saves()
	report["checks"] = checks
	report["failures"] = failures
	report["failures_detail"] = failures_log
	var file := FileAccess.open(root + "/logic.json", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	print("HARVEST_SOURCE mode=%s checks=%d failures=%d report=%s" % [mode, checks, failures, root + "/logic.json"])
	quit(1 if failures > 0 else 0)


func check(ok: bool, label: String, data: Variant = null) -> bool:
	checks += 1
	if ok:
		return true
	failures += 1
	var row := {"label": label}
	if data != null:
		row["data"] = data
	failures_log.append(row)
	printerr("FAIL ", label, " ", data)
	return false


func fresh_sim() -> Sim:
	var district: Node = load("res://snow_street/district.scn").instantiate()
	var result: Sim = Sim.new(district.get_meta("paths"))
	district.free()
	return result


func unlock(sim_state: Sim) -> void:
	sim_state.days.tale.key = "end"
	sim_state.days.purse.unlock()
	sim_state.story_seen = true
	sim_state.story = 0.0
	sim_state.meeting = false


func kitchen_family(sim_state: Sim) -> void:
	for i in 5:
		sim_state.clear(i)
		sim_state.people[i].zone = 1
		sim_state.people[i].stair = -1.0
		sim_state.people[i].p = Vector2(14.55, 2.05) + Vector2(i * .34, i * .08)
		sim_state.people[i].busy = ""
		sim_state.people[i].tasks = []
		sim_state.people[i].next_idle = 1000000000.0
	sim_state.select(0)


func shop_for(item: String) -> String:
	for shop: String in Catalog.SHOPS:
		if Catalog.sells(shop, item):
			return shop
	return ""


func buy_item(sim_state: Sim, item: String, who: int = 0) -> bool:
	var shop := shop_for(item)
	if Catalog.KITCHEN_ORDER.has(item) and shop == "":
		return sim_state.bag.kitchen_order(who, item)
	return sim_state.bag.buy(who, item, shop)


func put_fridge(sim_state: Sim, item: String) -> bool:
	if Catalog.KITCHEN_ORDER.has(item) and shop_for(item) == "":
		return sim_state.bag.kitchen_order(0, item)
	if not sim_state.bag.buy(0, item, shop_for(item)):
		return false
	return sim_state.bag.transfer(0, 6, item)


func harvest_to(sim_state: Sim, item: String, who: int) -> bool:
	if not sim_state.bag.store_harvest(item, 1):
		return false
	if who == 6:
		return true
	return sim_state.bag.transfer(6, who, item)


func marks(sim_state: Sim, who: int, item: String) -> int:
	return sim_state.bag.harvested(who, item)


func priority_and_boxes() -> void:
	var mixed := fresh_sim()
	unlock(mixed)
	check(mixed.bag.store_harvest("胡萝卜", 2), "同一冰箱加入两份收成")
	check(mixed.bag.quantity(6, "胡萝卜") == 4 and marks(mixed, 6, "胡萝卜") == 2,
			"同容器实数与来源分离", {"stock": mixed.bag.quantity(6, "胡萝卜"),
			"harvest": mixed.bag.harvested(6, "胡萝卜")})
	var preview: Dictionary = mixed.bag.preview_harvest(0, {"胡萝卜": 1})
	check(preview == {"胡萝卜": 1}, "预览优先同容器收成", preview)
	var receipt: Dictionary = {}
	check(mixed.bag.take_ingredients(0, {"胡萝卜": 4}, receipt), "取完混合容器")
	check(receipt == {"胡萝卜": 2}, "来源只记录收成份数", receipt)
	check(mixed.bag.quantity(6, "胡萝卜") == 0 and marks(mixed, 6, "胡萝卜") == 0,
			"来源数不超实数且耗尽清空")

	var cross := fresh_sim()
	unlock(cross)
	check(buy_item(cross, "胡萝卜", 0), "随身包放入买来胡萝卜")
	check(harvest_to(cross, "胡萝卜", 5), "公共包获得一份收成")
	var cross_preview: Dictionary = cross.bag.preview_harvest(0, {"胡萝卜": 2})
	check(cross_preview == {"胡萝卜": 1}, "跨包先随身后公共，公共优先收成", cross_preview)
	var cross_receipt: Dictionary = {}
	check(cross.bag.take_ingredients(0, {"胡萝卜": 2}, cross_receipt), "跨包取两份")
	check(cross_receipt == {"胡萝卜": 1}, "随身买来货不入收成账", cross_receipt)
	var third_receipt: Dictionary = {}
	check(cross.bag.take_ingredients(0, {"胡萝卜": 1}, third_receipt), "第三份从冰箱取")
	check(third_receipt.is_empty(), "冰箱剩余买来货无来源", third_receipt)

	var moved := fresh_sim()
	unlock(moved)
	check(harvest_to(moved, "草莓", 6), "冰箱存草莓收成")
	check(moved.bag.transfer(6, 5, "草莓"), "收成草莓转公共包")
	check(marks(moved, 5, "草莓") == 1 and marks(moved, 6, "草莓") == 0, "转交保留来源")
	check(buy_item(moved, "草莓") and moved.bag.transfer(0, 5, "草莓"),
			"公共包同格混入买来草莓", moved.bag.error)
	check(moved.bag.transfer(5, 0, "草莓"), "混合公共包转随身包")
	check(marks(moved, 0, "草莓") == 1 and marks(moved, 5, "草莓") == 0,
			"混合转交优先带走收成", {"stock0": moved.bag.quantity(0, "草莓"),
			"mark0": moved.bag.harvested(0, "草莓")})
	check(moved.bag.eat(0, "草莓") and moved.bag.quantity(0, "草莓") == 0
			and marks(moved, 0, "草莓") == 0, "吃掉一份只减一次来源")

	var ordered := fresh_sim()
	unlock(ordered)
	kitchen_family(ordered)
	check(harvest_to(ordered, "胡萝卜", 6), "订货前冰箱已有收成")
	check(ordered.days.kitchen.order(ordered, "奶油"), "真实厨房订货奶油", ordered.bag.error)
	check(ordered.bag.quantity(6, "奶油") == 1 and marks(ordered, 6, "胡萝卜") == 1
			and ordered.bag.quantity(6, "胡萝卜") == 3,
			"订货同种食材不猜成收成")


func cooking_flows() -> void:
	var quick := fresh_sim()
	unlock(quick)
	kitchen_family(quick)
	check(quick.bag.store_harvest("胡萝卜", 1), "快速做饭前冰箱混入收成")
	quick.visit("厨房", true, "烹饪", "胡萝卜浓汤", 5.0, true)
	quick.complete(0)
	check(quick.bag.items(7).has("胡萝卜浓汤"), "快速做饭上桌")
	var day_key: int = quick.year * 10000 + quick.month * 100 + quick.date
	check(quick.days.diary.pages.has(day_key), "快速做饭入日记")
	var found_quick := false
	for line: Dictionary in quick.days.diary.pages[day_key].lines:
		if line.kind == "厨房" and "用上了后院的胡萝卜 ×1" in line.detail:
			found_quick = true
	check(found_quick, "快速做饭日记记录来源")
	check(marks(quick, 6, "胡萝卜") == 0 and quick.bag.quantity(6, "胡萝卜") == 1,
			"快速做饭优先消耗收成", {"stock": quick.bag.quantity(6, "胡萝卜"),
			"mark": quick.bag.harvested(6, "胡萝卜")})

	var kitchen := fresh_sim()
	unlock(kitchen)
	kitchen_family(kitchen)
	check(kitchen.bag.store_harvest("胡萝卜", 1), "手账做饭前混入收成")
	var soup_id := kitchen.days.kitchen.cook(kitchen, Recipes.recipe("胡萝卜浓汤"))
	check(soup_id >= 0 and kitchen.days.kitchen.entries[soup_id].harvest == {"胡萝卜": 1},
			"厨房成品记录收成", kitchen.days.kitchen.entries[soup_id].get("harvest", {}))
	check(kitchen.days.kitchen.restore(kitchen.days.kitchen.save()), "厨房手账可读")
	check(kitchen.days.kitchen.entries[soup_id].harvest == {"胡萝卜": 1}, "成品来源随档恢复")

	var plain_sim := fresh_sim()
	unlock(plain_sim)
	kitchen_family(plain_sim)
	check(buy_item(plain_sim, "牛奶") and buy_item(plain_sim, "面粉")
			and buy_item(plain_sim, "鸡蛋"), "烤基础蛋糕胚备料")
	var base := plain_sim.days.kitchen.cook(plain_sim, Recipes.recipe(Recipes.BASE_NAME))
	check(base >= 0, "烤出基础蛋糕胚")
	check(harvest_to(plain_sim, "草莓", 0), "随身包获得草莓收成")
	check(buy_item(plain_sim, "草莓") and buy_item(plain_sim, "奶油"), "装饰另备买来料")
	var decorated := plain_sim.days.kitchen.decorate(plain_sim, base, Recipes.recipe("草莓奶油蛋糕"))
	check(decorated and plain_sim.days.kitchen.entries[base].harvest == {"草莓": 1},
			"装饰蛋糕优先用收成并记录", plain_sim.days.kitchen.entries[base].get("harvest", {}))

	var failed_plan := Recipes.plan("烘烤", Recipes.BASE)
	failed_plan.bake = {"mix": "快速搅打", "heat": "高温快烤", "job": "打发", "rescued": false}
	var rescue_sim := fresh_sim()
	unlock(rescue_sim)
	kitchen_family(rescue_sim)
	check(buy_item(rescue_sim, "牛奶") and buy_item(rescue_sim, "面粉")
			and buy_item(rescue_sim, "鸡蛋"), "烤塌陷蛋糕胚备料")
	var bad_cake := rescue_sim.days.kitchen.cook(rescue_sim, failed_plan)
	check(bad_cake >= 0 and Recipes.resolve(rescue_sim.days.kitchen.entries[bad_cake].plan).dish
			== Recipes.SUNKEN, "做出塌陷蛋糕胚")
	check(harvest_to(rescue_sim, "苹果", 0) and buy_item(rescue_sim, "苹果"),
			"救塌前随身包混入苹果")
	check(rescue_sim.days.kitchen.rescue(rescue_sim, bad_cake), "塌陷蛋糕胚可救")
	check(rescue_sim.days.kitchen.entries[bad_cake].harvest == {"苹果": 1},
			"救塌用掉随身收成苹果", rescue_sim.days.kitchen.entries[bad_cake].get("harvest", {}))


func outside_flows() -> void:
	var fish := fresh_sim()
	unlock(fish)
	fish.clear(0)
	fish.people[0].zone = 0
	fish.people[0].stair = -1.0
	fish.people[0].p = Vector2(RiverPark.shore_x(9.5) - 0.2, 9.5)
	fish.people[0].busy = ""
	fish.people[0].tasks = []
	var river = fish.days.river
	check(river.cast(fish, 0), "真实岸钓抛竿", river.error)
	river.update(fish, river.delay + 1.0)
	check(river.reel(fish), "等待咬钩后提竿")
	check(river.decide(fish, true), "真实钓获收入冰箱")
	check(fish.bag.quantity(6, "鲜鱼") == 1 and marks(fish, 6, "鲜鱼") == 1,
			"钓鱼来源入账")

	var sell := fresh_sim()
	unlock(sell)
	sell.year = 2026
	sell.month = 12
	sell.date = 26
	sell.minutes = 600.0
	check(harvest_to(sell, "胡萝卜", 0), "摊主获得胡萝卜收成")
	check(buy_item(sell, "胡萝卜"), "摊主同格混入买来胡萝卜")
	sell.clear(0)
	sell.people[0].zone = 0
	sell.people[0].stair = -1.0
	sell.people[0].p = Vector2(-19.35, -45.0)
	var market = sell.days.market
	var goods: Array = market.goods(sell)
	var row := {}
	for offer: Dictionary in goods:
		if offer.source == "g" and offer.flavor == "胡萝卜":
			row = offer
			break
	check(not row.is_empty(), "集市识别胡萝卜货", goods)
	check(market.open_stall(sell, 0), "真实周末开摊")
	check(market.list_good(sell, row.key, 2), "挂出售价两元")
	check(market.greet(sell) and market.pack(sell, row.key), "客人打包胡萝卜")
	check(market.checkout(sell, 8), "找零八元成交", market.error)
	check(market.sold == 1 and sell.bag.money == 149, "集市收入入账",
			{"sold": market.sold, "money": sell.bag.money})
	check(sell.bag.quantity(0, "胡萝卜") == 1 and marks(sell, 0, "胡萝卜") == 0,
			"集市售卖优先消耗收成")

	var gift := fresh_sim()
	unlock(gift)
	check(harvest_to(gift, "胡萝卜", 0), "送礼人获得胡萝卜收成")
	gift.clear(0)
	gift.clear(1)
	gift.people[0].zone = 1
	gift.people[1].zone = 1
	gift.people[0].stair = -1.0
	gift.people[1].stair = -1.0
	gift.people[0].p = Vector2(10.0, 4.0)
	gift.people[1].p = Vector2(10.7, 4.0)
	gift.order(1, gift.people[0].p, "送礼", false, "送礼", "1", 1.5, true)
	gift.complete(0)
	check(gift.bag.quantity(1, "胡萝卜") == 1 and marks(gift, 1, "胡萝卜") == 1,
			"真实送礼保留来源")


func rollback_and_saves() -> void:
	var rollback := fresh_sim()
	unlock(rollback)
	check(harvest_to(rollback, "胡萝卜", 6), "回滚前加入收成")
	var before: Dictionary = rollback.bag.dump()
	var missing_preview: Dictionary = rollback.bag.preview_harvest(0, {"胡萝卜": 1, "鲜鱼": 1})
	check(missing_preview.is_empty(), "缺料预览无来源")
	var receipt: Dictionary = {}
	check(not rollback.bag.take_ingredients(0, {"胡萝卜": 1, "鲜鱼": 1}, receipt),
			"缺料取料拒绝")
	check(rollback.bag.dump() == before, "缺料完全回滚")
	check(rollback.bag.eat(6, "牛奶"), "移除快速做饭所需牛奶")
	var quick_receipt: Dictionary = {}
	check(not rollback.bag.cook(0, "胡萝卜浓汤", quick_receipt), "缺奶快速做饭拒绝",
			rollback.bag.error)
	check(rollback.bag.items(7).is_empty() and not rollback.bag.items(7).has("胡萝卜浓汤")
			and rollback.bag.harvested(6, "胡萝卜") == 1,
			"缺菜做饭不留成品")

	var old := fresh_sim()
	var old_data: Dictionary = old.bag.dump()
	old_data.erase("harvest")
	var old_sim := fresh_sim()
	check(old_sim.bag.restore(old_data), "旧背包档无来源可读")
	check(old_sim.bag.harvested(6, "胡萝卜") == 0
			and old_sim.bag.preview_harvest(0, {"胡萝卜": 1}).is_empty(),
			"旧档无标记不猜来源")

	var saved := fresh_sim()
	unlock(saved)
	check(saved.bag.store_harvest("胡萝卜", 1), "存档前有收成")
	check(saved.bag.restore(saved.bag.dump()), "内存背包档还原")
	check(saved.bag.harvested(6, "胡萝卜") == 1, "收成标记还原")

	var path := "user://harvest_full.cfg"
	check(saved.save_at(path), "整档保存")
	var resumed := fresh_sim()
	check(resumed.read_at(path), "整档读取")
	check(resumed.bag.dump() == saved.bag.dump(), "背包实数与来源一致恢复")

	var guard := fresh_sim()
	unlock(guard)
	check(guard.bag.store_harvest("胡萝卜", 1), "坏档前有收成")
	var good: Dictionary = guard.bag.dump()
	var guard_before: Dictionary = good.duplicate(true)
	var bad_marks := [
		{"6": {"胡萝卜": 1}}, {9: {"胡萝卜": 1}}, {6: {"毒蘑菇": 1}},
		{6: {"胡萝卜": "1"}}, {6: {"胡萝卜": 99}}, {6: {"牛奶": 1}},
	]
	for bad: Dictionary in bad_marks:
		var data: Dictionary = good.duplicate(true)
		data.harvest = bad
		check(not guard.bag.restore(data), "坏来源档拒绝 " + str(bad))
		check(guard.bag.dump() == guard_before, "坏来源档不改背包")
	var over: Dictionary = good.duplicate(true)
	over.harvest = {6: {"胡萝卜": 4}}
	check(not guard.bag.restore(over), "来源数超实数拒绝")
	check(guard.bag.dump() == guard_before, "超来源档不改背包")
