extends SceneTree
## C5 钱包、背包与尝鲜簿独立复核。只使用 game/builds/verify/glm-days/c5-savings
## 下的隔离 APPDATA；不读玩家档，不改生产实现。

const Sim := preload("res://snow_street/life_state.gd")
const Savings := preload("res://snow_street/family_savings.gd")
const Purse := preload("res://snow_street/carrot_purse.gd")
const Furniture := preload("res://snow_street/family_furniture.gd")
const Recipes := preload("res://snow_street/kitchen_recipes.gd")
const Catalog := preload("res://snow_street/shop_catalog.gd")
const Life := preload("res://snow_street/life.tscn")

var mode := "logic"
var checks := 0
var failures := 0
var failures_log: Array = []
var key_count := 0
var mouse_count := 0
var touch_count := 0
var report := {}
var game: Node
var sim: Sim


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.get_slice("=", 1)
	var user := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var root_dir := ProjectSettings.globalize_path("res://builds/verify/glm-days/c5-savings").replace("\\", "/").to_lower()
	var isolated := user.contains(root_dir) and DisplayServer.get_name() == "headless" \
			and AudioServer.get_driver_name() == "Dummy"
	if not isolated or mode not in ["logic", "ui", "ui-touch", "progress-easy", "progress-focus", "clock", "clock-touch"]:
		printerr("C5 isolation failed: user=%s display=%s audio=%s mode=%s" % [
			OS.get_user_data_dir(), DisplayServer.get_name(), AudioServer.get_driver_name(), mode])
		quit(2)
		return
	report = {
		"mode": mode,
		"godot_user_dir": OS.get_user_data_dir(),
		"display": DisplayServer.get_name(),
		"audio_driver": AudioServer.get_driver_name(),
		"checks": 0,
		"failures": 0,
		"input": {},
		"metrics": {},
		"failures_detail": [],
	}
	if mode == "logic":
		await logic_suite()
	elif mode == "ui":
		await ui_suite(false)
	elif mode == "ui-touch":
		await ui_suite(true)
	elif mode == "clock":
		await ui_clock(false)
	elif mode == "clock-touch":
		await ui_clock(true)
	elif mode == "progress-easy":
		await progress_suite("easy")
	else:
		await progress_suite("focus")
	# 背包与时钟共用退出路径，打开页面或切换分组失败提前返回时也清理整棵场景树。
	if is_instance_valid(game):
		game.queue_free()
		await frames(2)
		game = null
		sim = null
	report["checks"] = checks
	report["failures"] = failures
	report["failures_detail"] = failures_log
	report["input"] = {"keys": key_count, "mouse": mouse_count, "touch": touch_count}
	var out := root_dir + "/" + mode + ".json"
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	print("C5_FAMILY_SAVINGS mode=%s checks=%d failures=%d report=%s" % [mode, checks, failures, out])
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


func frames(count: int = 2) -> void:
	for i in count:
		await process_frame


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


func wallet_is(state: Sim, expected: int) -> bool:
	return state.bag.money == expected and state.days.purse.coins == expected


func buy_material(sim_state: Sim, item: String) -> bool:
	var before := sim_state.bag.money
	if Catalog.KITCHEN_ORDER.has(item):
		var ordered := sim_state.days.kitchen.order(sim_state, item)
		check(ordered and wallet_is(sim_state, before - int(Catalog.KITCHEN_ORDER[item])), "厨房订货实扣 " + item)
		return ordered
	for shop: String in Catalog.SHOPS:
		if Catalog.sells(shop, item):
			var bought := sim_state.bag.buy(sim_state.selected, item, shop)
			check(bought and wallet_is(sim_state, before - Catalog.price(shop, item)), "店铺备料实扣 " + item)
			return bought
	check(false, "没有备料来源 " + item)
	return false


func stock(sim_state: Sim, needs: Dictionary) -> bool:
	var ok := true
	for item: String in needs:
		for i in int(needs[item]):
			ok = buy_material(sim_state, item) and ok
	return ok


func cooked(sim_state: Sim, plan: Dictionary) -> int:
	return sim_state.days.kitchen.cook(sim_state, plan)


func logic_suite() -> void:
	bag_and_food()
	savings_catalog()
	kitchen_rewards()
	save_roundtrip()
	cap_and_lock()


func bag_and_food() -> void:
	var sim_state := fresh_sim()
	unlock(sim_state)
	var before := sim_state.bag.dump()
	check(sim_state.bag.buy(0, "苹果", "红果篮"), "原背包真实采买苹果")
	check(sim_state.bag.transfer(0, 5, "苹果") and sim_state.bag.quantity(5, "苹果") == 1, "随身包转公共包")
	check(sim_state.bag.transfer(5, 0, "苹果") and sim_state.bag.quantity(0, "苹果") == 1, "公共包转回随身包")
	check(sim_state.bag.transfer(0, 6, "苹果") and sim_state.bag.quantity(6, "苹果") == 1, "随身包转其他位置冰箱")
	check(not sim_state.bag.transfer(6, 6, "苹果") and sim_state.bag.quantity(6, "苹果") == 1, "同容器拒绝")
	check(sim_state.bag.eat(6, "苹果") and sim_state.bag.quantity(6, "苹果") == 0, "冰箱食物可吃")
	var remote := fresh_sim()
	unlock(remote)
	remote.bag.buy(0, "苹果", "红果篮")
	var remote_before := remote.bag.dump()
	remote.people[0].zone = 0
	remote.people[0].p = Vector2(10, 22)
	remote.people[4].zone = 0
	remote.people[4].p = Vector2(70, -50)
	check(remote.bag.transfer(0, 4, "苹果"), "物理账本只按容器结算，距离由 UI 拦截")
	check(remote.bag.quantity(4, "苹果") == 1, "物理容器转交结果明确")
	check(remote.bag.dump() != remote_before, "物理层远距转交可观察")
	var locked := fresh_sim()
	locked.bag.buy(0, "热可可", "雪灯便利店")
	check(locked.bag.eat(0, "热可可"), "购买食物可直接吃")
	check(not locked.bag.eat(0, "苹果"), "不存在的不吃")
	var nonfood := fresh_sim()
	nonfood.bag.buy(0, "花束", "小椿花舍")
	var flower := nonfood.bag.dump()
	check(not nonfood.bag.eat(0, "花束") and nonfood.bag.dump() == flower, "花束不能吃")
	check(before.money == 150 and before.boxes.size() == 8, "初始背包为八容器账本")


func savings_catalog() -> void:
	var sim_state := fresh_sim()
	unlock(sim_state)
	var ledger: Savings = sim_state.days.savings
	check(Savings.GOALS.size() == 12, "攒一攒共十二款目标")
	var expected := {
		"trim": ["金边桌饰", 2, 1], "rug": ["雪花小地毯", 3, 1], "frame": ["伙伴相框", 4, 1],
		"globe": ["雪夜水晶球", 32, 1], "lamps": ["星星灯串", 40, 1], "tea": ["冬青茶具", 48, 1],
		"nightlight": ["雪花小夜灯", 6, 2],
	}
	for i in 5:
		expected["coat%d" % i] = [sim_state.HEROES[i] + " 的冬装", Purse.PRICE, 1]
	for key: String in Savings.GOALS:
		var data := ledger.item(sim_state, key)
		var want: Array = expected.get(key, ["", -1, -1])
		check(data.key == key and data.title == want[0], "目标标题 " + key, data)
		check(data.cost == want[1] and data.currency == want[2], "目标币种与价格 " + key, data)
		check(not data.owned and data.where != "", "目标来源与初始状态 " + key, data)
		check(data.left == maxi(0, data.cost - Savings.balance(sim_state, data.currency)), "差额按当前钱包计算 " + key, data)
	var chosen := {}
	for key: String in Savings.GOALS:
		check(ledger.choose(sim_state, key), "可选择目标 " + key)
		chosen[key] = true
	var saved := ledger.save()
	check(saved.goal == "nightlight" and saved.plates.is_empty(), "最后目标入档", saved)
	var restored := Savings.new()
	check(restored.restore(saved) and restored.goal == "nightlight", "目标档恢复")
	for bad in [{"version": 1, "goal": "bad", "plates": []}, {"version": 2, "goal": "trim", "plates": []},
			{"version": 1, "goal": "trim", "plates": "x"}, {"version": 1, "goal": "trim", "plates": [null]},
			{"version": 1, "goal": "trim", "plates": ["胡萝卜浓汤", "胡萝卜浓汤"]}]:
		var guard := restored.save()
		check(not restored.restore(bad) and restored.save() == guard, "坏目标档拒绝 " + str(bad))
	check(restored.restore({}) and restored.goal == "" and restored.plates.is_empty(), "旧空白目标档恢复")
	var plate_sim := fresh_sim()
	unlock(plate_sim)
	kitchen_family(plate_sim)
	stock(plate_sim, {"胡萝卜": 2, "牛奶": 1})
	var soup := cooked(plate_sim, Recipes.recipe("胡萝卜浓汤"))
	check(soup >= 0 and plate_sim.days.kitchen.share(plate_sim, soup, [0, 1]), "目标档样例可分享")
	check(plate_sim.days.savings.save().plates == ["胡萝卜浓汤"], "目标样例入尝鲜簿")
	check(plate_sim.days.savings.restore(plate_sim.days.savings.save()), "尝鲜簿恢复")


func kitchen_rewards() -> void:
	var sim_state := fresh_sim()
	unlock(sim_state)
	kitchen_family(sim_state)
	stock(sim_state, {"胡萝卜": 2, "牛奶": 1})
	var real_id := cooked(sim_state, Recipes.recipe("胡萝卜浓汤"))
	var coins := sim_state.days.purse.coins
	check(real_id >= 0 and sim_state.days.kitchen.share(sim_state, real_id, [0, 1]), "真实菜谱双人分享")
	check(wallet_is(sim_state, coins + Purse.COURSE_REWARD), "首尝奖励 +2", sim_state.days.purse.coins)
	check(sim_state.days.savings.plates == ["胡萝卜浓汤"], "真实菜谱记入尝鲜簿")
	var whole := sim_state.days
	var snapshot := whole.save()

	var resumed := fresh_sim()
	check(not resumed.read_at("user://logic_before_reread.cfg") and wallet_is(resumed, 150),
			"隔离目录没有旧样本，读不存在的档不动本金")
	check(sim_state.save_at("user://logic_first_course.cfg"), "首尝整档保存")
	resumed = fresh_sim()
	check(resumed.read_at("user://logic_first_course.cfg"), "首尝整档读取")
	check(wallet_is(resumed, coins + 2) and resumed.days.savings.plates == ["胡萝卜浓汤"], "重读不重发首尝")
	kitchen_family(resumed)
	stock(resumed, {"胡萝卜": 2, "牛奶": 1})
	var again_before := resumed.bag.money
	var again := cooked(resumed, Recipes.recipe("胡萝卜浓汤"))
	check(again >= 0 and resumed.days.kitchen.share(resumed, again, [0, 1]), "同菜第二次可吃")
	check(wallet_is(resumed, again_before), "重读后同菜不刷钱")
	check(resumed.days.savings.plates.size() == 1, "重读后尝鲜簿不重复")

	var rename := fresh_sim()
	unlock(rename)
	kitchen_family(rename)
	stock(rename, Recipes.GINGER)
	var ginger_before := rename.bag.money
	var ginger := cooked(rename, Recipes.recipe("姜饼"))
	check(ginger >= 0 and rename.days.kitchen.share(rename, ginger, [0, 1]) and wallet_is(rename, ginger_before + 2), "改名前姜饼首尝")
	check(rename.days.kitchen.rename(ginger, "星星饼干") and rename.days.kitchen.entries[ginger].title == "星星饼干", "菜名可改")
	stock(rename, Recipes.GINGER)
	var renamed_before := rename.bag.money
	var renamed := cooked(rename, Recipes.recipe("姜饼"))
	check(renamed >= 0 and rename.days.kitchen.share(rename, renamed, [0, 1]), "改名姜饼仍可分食")
	check(wallet_is(rename, renamed_before) and rename.days.savings.plates == ["姜饼"], "改菜名不刷钱")

	var solo := fresh_sim()
	unlock(solo)
	kitchen_family(solo)
	stock(solo, {"鸡蛋": 1})
	var solo_before := solo.bag.money
	var egg := cooked(solo, Recipes.recipe("煎蛋"))
	check(egg >= 0 and solo.days.kitchen.share(solo, egg, [0]), "独吃可执行")
	check(wallet_is(solo, solo_before) and solo.days.savings.plates.is_empty(), "独吃不发首尝奖")

	var plain := fresh_sim()
	unlock(plain)
	kitchen_family(plain)
	check(Recipes.table_food(Recipes.BASE_NAME), "基础蛋糕胚是可上桌成品")
	stock(plain, Recipes.BASE)
	var plain_before := plain.bag.money
	var plain_cake := cooked(plain, Recipes.recipe(Recipes.BASE_NAME))
	check(plain_cake >= 0 and plain.days.kitchen.cut(plain_cake), "基础蛋糕胚可切开")
	check(plain.days.kitchen.serve(plain, plain_cake)
			and plain.bag.items(7).has(Recipes.BASE_NAME), "基础蛋糕胚可上桌")
	check(plain.days.kitchen.entries[plain_cake].used == 1 and plain.days.kitchen.left(plain_cake) == 4,
			"上桌消耗基础蛋糕胚一片")
	check(plain.days.kitchen.share(plain, plain_cake, [0, 1]) and wallet_is(plain, plain_before + 2),
			"基础蛋糕胚双人首尝发奖")
	check(plain.days.kitchen.entries[plain_cake].used == 3 and plain.days.kitchen.left(plain_cake) == 2,
			"基础蛋糕胚分食按人次扣减")
	check(plain.days.savings.plates == [Recipes.BASE_NAME], "基础蛋糕胚记入尝鲜簿")
	var plain_saved := plain.days.savings.save()
	var plain_resumed := Savings.new()
	check(plain_resumed.restore(plain_saved) and plain_resumed.plates == [Recipes.BASE_NAME],
			"基础蛋糕胚账本可恢复")

	var slices := fresh_sim()
	unlock(slices)
	kitchen_family(slices)
	var cake_plan := Recipes.recipe("草莓奶油蛋糕")
	stock(slices, Recipes.needs(cake_plan))
	var cake_before := slices.bag.money
	var cake := cooked(slices, cake_plan)
	check(cake >= 0 and slices.days.kitchen.cut(cake), "蛋糕可切五片")
	check(slices.days.kitchen.share(slices, cake, [0, 1]) and wallet_is(slices, cake_before + 2),
			"草莓蛋糕双人首尝发奖")
	check(slices.days.kitchen.entries[cake].used == 2 and slices.days.kitchen.left(cake) == 3,
			"草莓蛋糕前两片结算", {"used": slices.days.kitchen.entries[cake].used,
			"left": slices.days.kitchen.left(cake)})
	check(slices.days.savings.plates == ["草莓奶油蛋糕"], "草莓蛋糕按成品名记入")
	check(slices.days.kitchen.share(slices, cake, [2, 3, 4]) and wallet_is(slices, cake_before + 2),
			"剩余三片每人一片不刷钱")
	check(slices.days.kitchen.entries[cake].used == 5 and slices.days.kitchen.left(cake) == 0,
			"五块蛋糕按人次守恒", {"used": slices.days.kitchen.entries[cake].used,
			"left": slices.days.kitchen.left(cake)})
	check(not slices.days.kitchen.share(slices, cake, [1]), "同一只五块蛋糕不能继续分")

	var free := fresh_sim()
	unlock(free)
	kitchen_family(free)
	stock(free, {"胡萝卜": 2, "牛奶": 1, "玉米": 1})
	var free_before := free.bag.money
	var free_plan := Recipes.plan("煮汤", {"胡萝卜": 2, "牛奶": 1, "玉米": 1})
	check(Recipes.resolve(free_plan).dish == "胡萝卜浓汤", "自由菜按原料命名")
	var free_id := cooked(free, free_plan)
	check(free_id >= 0 and free.days.kitchen.share(free, free_id, [0, 1]) and wallet_is(free, free_before + 2), "自由新菜首尝发奖")
	var free_named := Recipes.plan("煮汤", {"胡萝卜": 2, "牛奶": 1})
	check(Recipes.resolve(free_named).dish == "胡萝卜浓汤", "同名配方比较")
	stock(free, {"胡萝卜": 2, "牛奶": 1})
	var repeat_before := free.bag.money
	var free_repeat := cooked(free, free_named)
	check(free_repeat >= 0 and free.days.kitchen.share(free, free_repeat, [0, 1]), "同名自由菜可吃")
	check(wallet_is(free, repeat_before), "同名自由菜不重复发奖")

	var dark := fresh_sim()
	unlock(dark)
	kitchen_family(dark)
	var dark_plan := Recipes.plan("搅打", {"鲜鱼": 1, "草莓": 1, "浓可可": 1})
	check(stock(dark, dark_plan.items) and Recipes.resolve(dark_plan).dish == Recipes.DARK, "暗料理配方成立")
	var dark_before := dark.bag.money
	var dark_id := cooked(dark, dark_plan)
	check(dark_id >= 0, "暗料理做出来")
	check(not dark.days.kitchen.share(dark, dark_id, [0, 1]), "暗料理拒绝分享")
	check(wallet_is(dark, dark_before) and dark.days.savings.plates.is_empty(), "暗料理不发奖励")
	check("摇头" in dark.days.kitchen.taste(dark, dark_id, 1), "Bibi 拒绝暗料理")
	check(dark.days.kitchen.taste(dark, dark_id, 2) != "", "其他伙伴可自愿尝")
	check(dark.days.kitchen.discard(dark, dark_id), "暗料理可收起")

	var picnic := fresh_sim()
	unlock(picnic)
	kitchen_family(picnic)
	stock(picnic, Recipes.BASE)
	var picnic_before := picnic.bag.money
	var box_cake := cooked(picnic, Recipes.recipe(Recipes.BASE_NAME))
	check(box_cake >= 0 and picnic.days.kitchen.cut(box_cake), "便当蛋糕切片")
	check(picnic.days.kitchen.pack(picnic, box_cake, 0, "竹编盒", 0), "装随身便当")
	check(picnic.days.kitchen.left(box_cake) == 4 and picnic.days.kitchen.packs.size() == 1, "便当扣除一片")
	check(picnic.days.kitchen.share_pack(picnic, 0, 1), "便当可野餐分享")
	check(picnic.days.kitchen.packs.is_empty() and picnic.days.kitchen.left(box_cake) == 4
			and picnic.days.kitchen.entries[box_cake].used == 1, "便当份额只扣一次")
	check(wallet_is(picnic, picnic_before), "便当分享不走新菜奖励")
	stock(picnic, {"鸡蛋": 1})
	var packed_before := picnic.bag.money
	var packed_egg := cooked(picnic, Recipes.recipe("煎蛋"))
	check(picnic.days.kitchen.pack(picnic, packed_egg, 0, "兔耳盒", 0), "第二份便当装入")
	check(picnic.days.kitchen.eat_pack(picnic, 0) and picnic.days.kitchen.packs.is_empty()
			and picnic.days.kitchen.entries[packed_egg].used == 1, "本人吃便当只扣一次")
	check(wallet_is(picnic, packed_before), "吃便当不刷钱")
	check(snapshot.size() > 0 and snapshot.has("savings"), "厨房快照引用有效")


func save_roundtrip() -> void:
	var sim_state := fresh_sim()
	unlock(sim_state)
	kitchen_family(sim_state)
	check(sim_state.days.savings.choose(sim_state, "frame"), "选择相框目标")
	stock(sim_state, {"鸡蛋": 1})
	var before := sim_state.bag.money
	var dish := cooked(sim_state, Recipes.recipe("煎蛋"))
	check(sim_state.days.kitchen.share(sim_state, dish, [0, 1]), "分享获得首尝奖")
	check(wallet_is(sim_state, before + 2) and sim_state.days.savings.goal == "frame", "存档前钱包状态")
	var path := "user://logic_full_roundtrip.cfg"
	check(sim_state.save_at(path), "钱包与背包整档保存")
	var resumed := fresh_sim()
	check(resumed.read_at(path), "钱包与背包整档读取")
	check(wallet_is(resumed, before + 2) and resumed.days.purse.unlocked, "萝卜币账本整档恢复")
	check(resumed.days.savings.save() == sim_state.days.savings.save(), "目标与尝鲜簿整档恢复")
	check(resumed.bag.dump() == sim_state.bag.dump(), "八容器背包整档恢复")

	var days := resumed.days
	var good := days.save()
	var old := good.duplicate(true)
	old.erase("savings")
	old.erase("purse")
	var old_sim := fresh_sim()
	var old_days := old_sim.days
	check(old_sim.bag.buy(0, "苹果", "红果篮"), "局部恢复前真实采买")
	var remaining := 150 - Catalog.price("红果篮", "苹果")
	check(old_days.restore(old), "缺新字段的旧家庭档可读")
	check(old_days.savings.goal == "" and old_days.savings.plates.is_empty(), "旧档账本空白")
	check(old_days.purse.unlocked and wallet_is(old_sim, remaining), "通关旧家庭档只补解锁，不清零或重发本金")
	var standalone := Sim.Days.new()
	check(standalone.restore(old) and standalone.purse.unlocked and standalone.purse.coins == 0,
			"无背包的通关旧家庭档补空钱包")
	var bad := good.duplicate(true)
	bad.savings = {"version": 1, "goal": "not-a-goal", "plates": []}
	var guard_days := days.save()
	check(not days.restore(bad), "坏尝鲜簿整体拒绝")
	check(days.save() == guard_days, "拒绝后家庭档不变")
	var bad_purse := good.duplicate(true)
	bad_purse.purse.version = 1
	bad_purse.purse.coins = Purse.LEGACY_MAX_COINS + 1
	check(not days.restore(bad_purse), "超上限钱包档拒绝")
	check(days.save() == guard_days and wallet_is(resumed, before + 2), "拒绝后不污染共用余额")
	var purse := Purse.new()
	purse.unlock()
	purse.coins = 12
	purse.owned = 1
	var purse_save := purse.save()
	for bad_value in [{"version": 2}, {"version": 1, "unlocked": true}, {"version": 1, "unlocked": "yes"},
			{"version": 1, "unlocked": true, "coins": -1}, {"version": 1, "unlocked": true, "coins": 1.5},
			{"version": 1, "unlocked": true, "coins": 12, "owned": 32}]:
		var next_purse := Purse.new()
		check(not next_purse.restore(bad_value), "坏钱包字段拒绝 " + str(bad_value))
	check(purse.restore(purse_save) and purse.coins == 12 and purse.owned == 1, "合法钱包档恢复")


func cap_and_lock() -> void:
	var sim_state := fresh_sim()
	unlock(sim_state)
	var purse: Purse = sim_state.days.purse
	purse.coins = Purse.MAX_COINS
	check(purse.first_course() == 0 and wallet_is(sim_state, Purse.MAX_COINS), "满额拒绝首尝奖励")
	check(purse.errand() == 0 and wallet_is(sim_state, Purse.MAX_COINS), "满额拒绝委托奖励")
	check(purse.kitchen_round() == 0 and wallet_is(sim_state, Purse.MAX_COINS), "满额拒绝厨房练习奖励")
	check(purse.game_finished("抓娃娃", 1, 0, 1, 1) == 0 and wallet_is(sim_state, Purse.MAX_COINS), "满额拒绝小游戏奖励")
	var at_max := purse.save()
	check(at_max.coins == Purse.MAX_COINS, "上限可入档")
	var reject := Purse.new()
	check(not reject.restore({"version": 1, "unlocked": true, "coins": Purse.LEGACY_MAX_COINS + 1,
		"owned": 0, "quest": -1, "ready": false, "cleared": 0}), "超上限档拒绝")

	var locked := fresh_sim()
	locked.days.tale.key = "lunch"
	kitchen_family(locked)
	stock(locked, Recipes.BASE)
	var locked_before := locked.bag.money
	var locked_cake := cooked(locked, Recipes.recipe(Recipes.BASE_NAME))
	check(locked_cake >= 0 and locked.days.kitchen.cut(locked_cake), "主线期可做饭切蛋糕")
	var locked_ledger: Savings = locked.days.savings
	check(not locked_ledger.choose(locked, "trim"), "主线期不能选目标")
	check(locked.days.kitchen.share(locked, locked_cake, [0, 1]), "主线期双人分享仍可吃饭")
	check(wallet_is(locked, locked_before) and locked.days.savings.plates.is_empty(), "主线期分享不结算钱包")
	check(not locked.days.furniture.buy(locked, Furniture.TRIM), "主线期软装不上架")
	check(not locked.days.purse.buy(0), "主线期冬装不结算")


func button_by_text(parent: Node, text: String, exact := false) -> Button:
	for node: Node in parent.find_children("*", "Button", true, false):
		var b := node as Button
		if b and b.is_visible_in_tree() and not b.disabled and ((exact and b.text == text) or (not exact and b.text.begins_with(text))):
			return b
	return null


func press_control(b: Button, touch: bool) -> bool:
	if not check(b != null and is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,
			"可操作按钮 " + (b.text if b else "缺失")):
		return false
	var scroll: Node = b.get_parent()
	while scroll and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll:
		(scroll as ScrollContainer).ensure_control_visible(b)
		await frames()
	var point: Vector2 = b.get_global_transform_with_canvas() * (b.size * .5)
	if not check(root.get_visible_rect().has_point(point), "按钮在屏内 " + b.text, point):
		return false
	if touch:
		touch_count += 1
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = point
			event.pressed = down
			root.push_input(event, true)
			await frames()
	else:
		mouse_count += 1
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = point
			event.global_position = point
			event.pressed = down
			root.push_input(event, true)
		await frames(4)
	return true


func key(code: Key, ctrl := false) -> void:
	key_count += 1
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event, true)


func click_text(text: String, touch: bool, exact := false) -> bool:
	await frames(2)
	var b := button_by_text(game.ui.content, text, exact)
	return await press_control(b, touch)


func open_backpack(touch: bool) -> bool:
	game.ui.render()
	await frames(3)
	if game.ui.expanded:
		key(KEY_ESCAPE)
		await frames(2)
	if touch:
		if not await press_control(game.ui.compact, true):
			return false
	else:
		key(KEY_M)
		await frames(3)
	check(game.ui.expanded, "菜单已展开")
	var index: int = game.ui.PAGES.find("背包")
	check(index >= 0 and index < game.ui.tools.size(), "背包菜单工具存在")
	if not await press_control(game.ui.tools[index], touch):
		return false
	await frames(3)
	return check(game.ui.page == "背包", "键鼠/触摸进入背包页")


func ui_suite(touch: bool) -> void:
	game = Life.instantiate()
	game.set_process(false)
	game.eve.audio = false
	game.music.enabled = false
	game.chatter.enabled = false
	root.add_child(game)
	await frames(4)
	game.ui.motion_off = true
	sim = game.sim
	unlock_stage(false)
	kitchen_family(sim)
	check(game.ui.phone == touch, "触摸预览开关生效", {"phone": game.ui.phone, "touch": touch})
	if not await open_backpack(touch):
		return
	var tabs := []
	for b: Button in game.ui.content.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text in ["物品", "攒一攒", "尝鲜簿"]:
			tabs.append(b.text)
	check(tabs == ["物品", "攒一攒"], "主线锁定期只显示物品和攒钱目标")
	unlock_stage(true)
	game.ui.rebuild()
	await frames(3)
	check(await click_text("攒一攒", touch, true), "进入攒一攒")
	var goal_labels := 0
	for group in ["软装", "冬装", "纪念品", "奖券"]:
		if not await click_text(group, touch, true):
			return
		await frames(2)
		for node: Node in game.ui.content.find_children("*", "Button", true, false):
			var goal_button := node as Button
			if goal_button and goal_button.is_visible_in_tree():
				for goal: String in Savings.GOALS:
					if sim.days.savings.item(sim, goal).title == goal_button.text:
						goal_labels |= 1 << Savings.GOALS.find(goal)
	check(goal_labels == (1 << Savings.GOALS.size()) - 1, "UI 呈现十二款目标", goal_labels)
	check(await click_text("从哪里攒", touch, true), "打开收益说明")
	var coin_tip := false
	var ticket_tip := false
	for node: Node in game.ui.content.find_children("*", "Label", true, false):
		var label := node as Label
		if not label or not label.is_visible_in_tree():
			continue
		if "萝卜币" in label.text and "买菜" in label.text and "纪念品" in label.text:
			coin_tip = true
		if "奖券" in label.text and "6 张" in label.text and "雪花小夜灯" in label.text:
			ticket_tip = true
	check(coin_tip and ticket_tip, "收益说明可见，购物共用萝卜币、六张奖券另兑夜灯")

	check(await click_text("物品", touch, true), "回到物品页")
	sim.bag.buy(sim.selected, "苹果", "红果篮")
	game.ui.origin = sim.selected
	game.ui.dest = 5
	game.ui.pockets.picker = ""
	game.ui.rebuild()
	await frames(2)
	check(sim.bag.quantity(0, "苹果") == 1, "背包页准备苹果")
	check(await click_text("转交", touch, true), "UI 原背包转交")
	check(sim.bag.quantity(5, "苹果") == 1, "UI 转入公共包")
	check(await click_text("公共包", touch, true), "切换来源公共包")
	check(await click_text("转交", touch, true), "UI 公共包转交")
	check(sim.bag.quantity(0, "苹果") == 1, "UI 公共包转回随身包")
	game.ui.origin = sim.selected
	game.ui.dest = 5
	game.ui.pockets.picker = ""
	game.ui.rebuild()
	await frames(2)
	check(await click_text("其他位置", touch, true), "展开其他位置")
	check(await click_text("冰箱", touch, true), "切换来源冰箱")
	sim.clear(sim.selected)
	sim.people[sim.selected].zone = 1
	sim.people[sim.selected].stair = -1.0
	sim.people[sim.selected].p = Vector2(17.4, 2.8)
	game.ui.rebuild()
	await frames(2)
	check(await click_text("转交", touch, true), "UI 冰箱转交")
	check(sim.bag.quantity(5, "胡萝卜") == 1 and sim.bag.quantity(6, "牛奶") == 1,
			"UI 其他位置首项转入公共包")
	game.ui.origin = sim.selected
	game.ui.dest = 6
	game.ui.pockets.picker = ""
	sim.bag.buy(sim.selected, "苹果", "红果篮")
	sim.clear(sim.selected)
	sim.people[sim.selected].zone = 1
	sim.people[sim.selected].p = Vector2(14.55, 2.05)
	game.ui.rebuild()
	await frames(2)
	var before_far := sim.bag.dump()
	check(await click_text("转交", touch, true), "远距按钮可点")
	check("走近" in sim.message, "UI 远距拒绝提示", sim.message)
	check(sim.bag.dump() == before_far, "UI 远距拒绝不扣物")
	var apples_before: int = sim.bag.quantity(0, "苹果")
	check(await click_text("吃", touch, true), "UI 吃随身食物")
	check(sim.bag.quantity(0, "苹果") == apples_before - 1, "UI 吃掉一份苹果")

	kitchen_family(sim)
	for i in range(2, 5):
		sim.people[i].p = Vector2(80.0, -80.0)
	stock(sim, Recipes.BASE)
	var ui_before := sim.bag.money
	var ui_base := cooked(sim, Recipes.recipe(Recipes.BASE_NAME))
	check(ui_base >= 0 and sim.days.kitchen.cut(ui_base), "UI 基础蛋糕准备完成")
	check(wallet_is(sim, ui_before) and sim.days.savings.plates.is_empty(), "UI 基础蛋糕前余额同步且尚无首尝")
	game.ui.show_page("家庭厨房")
	await frames(3)
	check(game.ui.page == "家庭厨房" and game.ui.kitchen_menu.screen == "首页", "进入家庭厨房")
	check(await click_text("手记与饭盒", touch), "展开厨房日常")
	check(await click_text("手记", touch), "打开厨房手记")
	check(await click_text(Recipes.BASE_NAME, touch), "打开基础蛋糕胚")
	check(await click_text("一起吃", touch, true), "UI 基础蛋糕胚双人分享")
	check(sim.days.kitchen.entries[ui_base].used == 2 and wallet_is(sim, ui_before + 2)
			and sim.days.savings.plates == [Recipes.BASE_NAME], "UI 基础蛋糕胚结算真实账本")

	kitchen_family(sim)
	check(buy_material(sim, "鸡蛋"), "便当前买鸡蛋")
	var bento_id := cooked(sim, Recipes.recipe("煎蛋"))
	check(bento_id >= 0 and sim.days.kitchen.pack(sim, bento_id, 0, "兔耳盒", 0), "UI 状态装便当")
	var ui_used_before: int = sim.days.kitchen.entries[bento_id].used
	var ui_left_before: int = sim.days.kitchen.left(bento_id)
	game.ui.show_page("背包")
	game.ui.rebuild()
	await frames(2)
	check(await click_text("吃这一份", touch, true), "UI 吃便当")
	check(sim.days.kitchen.packs.is_empty() and sim.days.kitchen.entries[bento_id].used == ui_used_before + 1
			and sim.days.kitchen.left(bento_id) == ui_left_before, "UI 便当消耗只扣一次")

	var pockets_inputs := {"keys": key_count, "mouse": mouse_count, "touch": touch_count}
	var pockets_checks := checks
	var pockets_failures := failures
	await ui_pockets(touch)
	report["pockets_new"] = {"checks": checks - pockets_checks, "failures": failures - pockets_failures,
		"keys": key_count - int(pockets_inputs["keys"]), "mouse": mouse_count - int(pockets_inputs["mouse"]),
		"touch": touch_count - int(pockets_inputs["touch"])}

	game.ui.render()
	await frames(2)
	if touch:
		check(touch_count >= 12 and mouse_count == 0, "触摸预览只使用触点", {"touch": touch_count, "mouse": mouse_count})
	else:
		check(key_count >= 1 and mouse_count >= 8, "桌面键鼠混合操作", {"keys": key_count, "mouse": mouse_count})


## 2026-12-27 背包调整专项：origin 随个人切换、便当页、留饭与随身盒、只看不能吃。
func ui_pockets(touch: bool) -> void:
	kitchen_family(sim)
	check(buy_material(sim, "鸡蛋"), "口袋专项买鸡蛋")
	var mine := cooked(sim, Recipes.recipe("煎蛋"))
	check(mine >= 0 and sim.days.kitchen.pack(sim, mine, 0, "兔耳盒", 0), "口袋专项随身盒装格")
	check(stock(sim, Recipes.recipe("煎蛋").items), "口袋专项留饭备料")
	var soup := cooked(sim, Recipes.recipe("煎蛋"))
	check(soup >= 0 and sim.days.kitchen.pack(sim, soup, 0, "留饭", 0), "口袋专项留饭装盒")
	check(sim.bag.buy(0, "苹果", "红果篮") and sim.bag.buy(0, "苹果", "红果篮"), "口袋专项买两个苹果")
	check(stock(sim, Recipes.recipe("煎蛋").items), "口袋专项伙伴便当备料")
	var mate := cooked(sim, Recipes.recipe("煎蛋"))
	check(mate >= 0 and sim.days.kitchen.pack(sim, mate, 4, "竹编盒", 0), "口袋专项伙伴便当装格",
			{"id": mate, "err": sim.days.kitchen.error})
	# 换角色：背包随个人切换，目标回公共包
	sim.select(4)
	if game.ui.page != "背包":
		game.ui.show_page("背包")
	game.ui.rebuild()
	await frames(3)
	check(game.ui.origin == 4 and game.ui.dest == 5, "换角色后背包跟随并回默认目标",
			{"origin": game.ui.origin, "dest": game.ui.dest})
	check(not has_text(game.ui.content, "还空着"), "装了便当的个人包不说包里空")
	check(has_text(game.ui.content, "的竹编盒") and has_text(game.ui.content, "主格"),
			"随身饭盒与格子名可见", {"page": game.ui.page, "tab": game.ui.daily.pocket_tab,
			"children": game.ui.content.get_child_count()})
	check(has_text(game.ui.content, "煎蛋"), "便当菜名可见")
	check(count_buttons(game.ui.content, "吃这一份") == 1, "自己的便当可吃")
	check(not has_text(game.ui.content, "留在家里"), "别人的留饭不进自己背包")
	# 其他位置查看他人便当：只能看不能吃
	check(await click_text("其他位置", touch, true), "展开其他位置")
	check(await click_text("Nobi", touch, true), "切到 Nobi 的随身包")
	check(has_text(game.ui.content, "苹果 × " + str(sim.bag.quantity(0, "苹果"))),
			"个人包数量显示", sim.bag.quantity(0, "苹果"))
	check(has_text(game.ui.content, "的兔耳盒") and not has_text(game.ui.content, "留在家里"),
			"他人背包不显示他人留饭")
	check(count_buttons(game.ui.content, "吃这一份") == 0, "他人便当只能看不能吃")
	# 公共包不混入个人饭盒
	check(sim.bag.transfer(0, 5, "苹果"), "转一个苹果进公共包")
	check(await click_text("Yesbi", touch, true), "切回自己的随身包")
	check(await click_text("公共包", touch, true), "切到公共包")
	check(sim.bag.quantity(5, "苹果") == 1, "苹果已入公共包")
	check(count_buttons(game.ui.content, "吃这一份") == 0 and not has_text(game.ui.content, "的竹编盒"),
			"公共包不混入个人饭盒")
	# 同一人的留饭与随身盒共存；留饭只在家里一楼能吃
	check(await click_text("Yesbi", touch, true), "切回自己随身包")
	check(stock(sim, Recipes.recipe("煎蛋").items), "口袋专项自己留饭备料")
	var soup4 := cooked(sim, Recipes.recipe("煎蛋"))
	check(soup4 >= 0 and sim.days.kitchen.pack(sim, soup4, 4, "留饭", 0), "口袋专项自己留饭装格")
	game.ui.rebuild()
	await frames(2)
	check(has_text(game.ui.content, "留在家里"), "自己的留饭归在留在家里")
	sim.people[4].zone = 2
	sim.people[4].p = Vector2(6, 5)
	game.ui.rebuild()
	await frames(2)
	check(has_text(game.ui.content, "留在家里"), "自己的留饭归在留在家里")
	var upstairs: Array = []
	for node: Node in game.ui.content.find_children("*", "Button", true, false):
		var b := node as Button
		if b and b.is_visible_in_tree() and b.text == "吃这一份":
			upstairs.append(b)
	check(upstairs.size() == 2, "随身盒与留饭两行可操作", upstairs.size())
	var locked := 0
	for row_button: Button in upstairs:
		if row_button.disabled:
			locked += 1
			check("回到家里一楼再吃。" in String(row_button.tooltip_text), "留饭楼层提示")
	check(locked == 1, "二楼只有留饭不可吃", locked)
	# 读回与跨日
	var snap: Dictionary = sim.days.save()
	check(sim.days.restore(snap.duplicate(true)), "口袋专项整档读回")
	if sim.date >= 28:
		sim.month += 1
		sim.date = 1
	else:
		sim.date += 1
	game.ui.rebuild()
	await frames(2)
	check(has_text(game.ui.content, "的竹编盒") and has_text(game.ui.content, "留在家里"),
			"跨日与读回后便当页不变")
	# 一楼取餐：随身盒与留饭各实扣一份
	sim.people[4].zone = 1
	sim.people[4].p = Vector2(14.55, 2.05) + Vector2(4 * .34, 4 * .08)
	game.ui.rebuild()
	await frames(2)
	var packs_before := sim.days.kitchen.packs.size()
	var ids: Array = []
	for parcel: Dictionary in sim.days.kitchen.packs:
		ids.append(parcel.id)
	var used_before := 0
	for id: int in ids:
		used_before += sim.days.kitchen.entries[id].used
	check(await click_text("吃这一份", touch, true), "一楼吃第一份")
	check(sim.days.kitchen.packs.size() == packs_before - 1, "取餐减一格",
		{"packs": sim.days.kitchen.packs.size(), "before": packs_before,
		"message": sim.message})
	check(await click_text("吃这一份", touch, true), "一楼吃留饭",
			{"message": sim.message, "err": sim.days.kitchen.error})
	var used_after := 0
	for id: int in ids:
		used_after += sim.days.kitchen.entries[id].used
	check(sim.days.kitchen.packs.size() == packs_before - 2 and used_after == used_before + 2,
		"随身盒与留饭各实扣一份",
		{"packs": sim.days.kitchen.packs.size(), "used": used_after - used_before,
		"message": sim.message, "err": sim.days.kitchen.error})



## 2026-12-27 页面时钟专项：分钟刷新只改页眉文字、按住不被打断、跨日自动翻与保留、暂停走时。
func ui_clock(touch: bool) -> void:
	game = Life.instantiate()
	game.set_process(false)
	game.eve.audio = false
	game.music.enabled = false
	game.chatter.enabled = false
	root.add_child(game)
	await frames(4)
	game.ui.motion_off = true
	sim = game.sim
	unlock_stage(true)
	pin_idle(sim)
	var inputs0 := {"keys": key_count, "mouse": mouse_count, "touch": touch_count}
	var detail := {"daily": {}, "calendar": {}, "paused": {}}
	report["clock_detail"] = detail
	# 生活→今天：分钟与跨日都只改页眉文字，不重排页面。
	if game.ui.page != "生活":
		game.ui.show_page("生活")
	await frames(3)
	var daily: Object = game.ui.daily
	check(daily.life_tab == "今天", "生活页默认今天", daily.life_tab)
	var daily_label: Label = daily._clock
	check(daily_label != null and is_instance_valid(daily_label), "今天页眉时钟存在")
	var children0: int = game.ui.content.get_child_count()
	var label0: int = daily_label.get_instance_id()
	var text0: String = daily_label.text
	sim.minutes = floorf(sim.minutes / 60.0) * 60.0 + 30.5
	advance_minutes(sim, 1.0)
	game.ui.render()
	await frames(2)
	var sky: Dictionary = sim.days.Calendar.weather(sim)
	check(daily_label.get_instance_id() == label0 and game.ui.content.get_child_count() == children0,
			"分钟刷新不重建今天页", {"children": game.ui.content.get_child_count()})
	check(daily_label.text != text0 and sim.clock_text() in daily_label.text and sky.label in daily_label.text,
			"今天页眉随分钟更新时钟天气",
			{"text": daily_label.text, "want": [sim.clock_text(), sky.label]})
	detail["daily"]["clock"] = daily_label.text
	var header: Label = daily._clock
	var header_id: int = header.get_instance_id()
	var children_before: int = game.ui.content.get_child_count()
	var content_before: Dictionary = daily._today_content()
	sim.minutes = floorf(sim.minutes)
	next_day()
	game.ui.render()
	await frames(2)
	var expect_rebuild: bool = content_before != daily._today_content()
	var header2: Label = daily._clock
	check(header2 != null and is_instance_valid(header2), "跨日后今天页眉时钟存在")
	if not expect_rebuild:
		check(is_instance_valid(header) and header.get_instance_id() == header_id
			and game.ui.content.get_child_count() == children_before,
			"跨日只改页头不重建", {"children": game.ui.content.get_child_count()})
	check(str(sim.month) + " 月 " + str(sim.date) + " 日" in header2.text
			and sim.clock_text() in header2.text,
			"跨日后今天页眉日期不失步",
			{"text": header2.text, "want": [sim.month, sim.date]})
	detail["daily"]["date"] = {"text": header2.text, "rebuilt": expect_rebuild}
	# 15 分钟雪势变化：只改页头天气文字。
	var children_a3: int = game.ui.content.get_child_count()
	var sky_a: Dictionary = sim.days.Calendar.weather(sim)
	sim.minutes = floorf(sim.minutes / 15.0) * 15.0 + 14.5
	advance_minutes(sim, 1.0)
	game.ui.render()
	await frames(2)
	var sky_b: Dictionary = sim.days.Calendar.weather(sim)
	check(sky_a.card != sky_b.card, "跨过雪势档", {"a": sky_a.card, "b": sky_b.card})
	check(daily._clock.get_instance_id() == header2.get_instance_id()
			and game.ui.content.get_child_count() == children_a3,
			"天气变化只改页头不重建", {"children": game.ui.content.get_child_count()})
	check(sky_b.label in daily._clock.text and sim.clock_text() in daily._clock.text,
			"页头天气随档更新", {"text": daily._clock.text, "want": sky_b.label})
	detail["daily"]["weather"] = daily._clock.text
	# 主角实际入口变化才整页刷新。
	var before_children: int = game.ui.content.get_child_count()
	var before_label: Label = daily._clock
	var kitchen_before: bool = game.near_name == "厨房"
	game.near_name = "客厅" if kitchen_before else "厨房"
	game.ui.render()
	await frames(3)
	var refreshed: bool = not is_instance_valid(before_label) or before_label != daily._clock or game.ui.content.get_child_count() != before_children
	check(refreshed, "入口变化才刷新今天页", {"children": game.ui.content.get_child_count()})
	var spoon_expected: bool = game.near_name == "厨房"
	var spoon_found: bool = button_by_text(game.ui.content, "木勺", false) != null
	check(spoon_found == spoon_expected, "入口随厨房相邻刷新",
		{"near": game.near_name, "found": spoon_found})
	# 按住标签跨分钟：时钟只改文字，按住的动作不被打断。
	var hold_btn := button_by_text(game.ui.content, "家务", true)
	check(hold_btn != null, "家务标签存在")
	if hold_btn != null and await hold_press(
			hold_btn.get_global_transform_with_canvas() * (hold_btn.size * .5),
			touch, 1.0, hold_btn, "家务标签"):
		check(daily.life_tab == "家务", "按住家务标签不被分钟刷新打断", daily.life_tab)
	check(await click_text("今天", touch, true), "回到今天标签")
	check(daily.life_tab == "今天", "标签回到今天", daily.life_tab)
	# 冬日日历：页眉时钟、按住日格跨分钟、跨日自动翻页与保留所选。
	if game.ui.page != "冬日日历":
		game.ui.show_page("冬日日历")
	await frames(3)
	var menu: Object = game.ui.calendar_menu
	check(game.ui.page == "冬日日历", "打开冬日日历", game.ui.page)
	var today_key := day_key(sim)
	check(menu._today == today_key and menu._chosen == today_key, "日历默认今天",
			{"today": menu._today, "chosen": menu._chosen, "want": today_key})
	var cal_label: Label = menu._clock
	check(cal_label != null and is_instance_valid(cal_label), "日历页眉时钟存在")
	var cal_children: int = game.ui.content.get_child_count()
	var cal_id: int = cal_label.get_instance_id()
	sim.minutes = floorf(sim.minutes / 60.0) * 60.0 + 30.5
	advance_minutes(sim, 1.0)
	game.ui.render()
	await frames(2)
	var sky2: Dictionary = sim.days.Calendar.weather(sim)
	check(cal_label.get_instance_id() == cal_id and game.ui.content.get_child_count() == cal_children,
			"日历分钟刷新不重建页面", {"children": game.ui.content.get_child_count()})
	check(sim.clock_text() in cal_label.text and sky2.label in cal_label.text
			and sky2.next in cal_label.text and str(sky2.minutes) in cal_label.text,
			"日历页眉显示时钟与天气", cal_label.text)
	detail["calendar"]["clock"] = cal_label.text
	# 看今天时跨日：延迟重建自动翻到新今天。
	var grid0: Control = game.ui.content.find_child("Month", true, false)
	check(grid0 != null, "月历网格存在")
	next_day()
	game.ui.render()
	await frames(3)
	var new_today := day_key(sim)
	check(menu._today == new_today and menu._chosen == new_today, "看今天跨日自动翻页",
			{"today": menu._today, "chosen": menu._chosen, "want": new_today})
	check(str(new_today / 100 % 100) + " 月" in game.ui.badge.text, "跨日后月份牌更新",
			game.ui.badge.text)
	var grid1: Control = game.ui.content.find_child("Month", true, false)
	check(grid1 != null and not (is_instance_valid(grid0) and grid1 == grid0),
			"跨日后月历已重建", {"rebuilt": grid1 != grid0})
	# 按住日格跨分钟：月历不重建，松开仍选中目标日期。
	var target := 0
	var point := Vector2.ZERO
	for cand: int in [3, 8, 15, 22, 29]:
		if cand == new_today % 100:
			continue
		var idx: int = cand - 1
		if idx < 0 or idx >= grid1.days.size():
			continue
		var p: Vector2 = grid1.get_global_transform_with_canvas() * grid1._rect(idx).get_center()
		if root.get_visible_rect().has_point(p):
			target = cand
			point = p
			break
	check(target > 0, "找到可点日期", target)
	if target > 0 and await hold_press(point, touch, 1.0, grid1, "日格"):
		await frames(2)
		var want_key := new_today - new_today % 100 + target
		check(menu._chosen == want_key and menu._show_day, "松开选中目标日期",
				{"chosen": menu._chosen, "want": want_key})
		# 看其他日子时跨日：保留所选日期。
		next_day()
		game.ui.render()
		await frames(3)
		check(menu._chosen == want_key and menu._show_day, "跨日保留所选其他日子",
				{"chosen": menu._chosen, "want": want_key, "today": menu._today})
		check(menu._today == day_key(sim), "跨日后今天已更新", menu._today)
	# 暂停走时：菜单条显示已暂停，分钟不走；恢复后时钟回来。
	var pace0: float = sim.pace
	sim.pace = 0.0
	game.ui.render()
	await frames()
	check("已暂停" in game.ui.compact.text, "暂停时显示已暂停", game.ui.compact.text)
	var frozen: float = sim.minutes
	sim.update(0.12, Vector2.ZERO, true)
	sim.update(0.12, Vector2.ZERO, true)
	check(absf(sim.minutes - frozen) < 0.0001, "暂停时分钟不走", {"drift": sim.minutes - frozen})
	sim.pace = pace0
	game.ui.render()
	await frames()
	check(sim.clock_text() in game.ui.compact.text and not ("已暂停" in game.ui.compact.text),
			"恢复走时显示时钟", game.ui.compact.text)
	detail["paused"]["compact"] = game.ui.compact.text
	var delta := {"keys": key_count - int(inputs0["keys"]), "mouse": mouse_count - int(inputs0["mouse"]),
			"touch": touch_count - int(inputs0["touch"])}
	if touch:
		check(delta["touch"] >= 3 and delta["mouse"] == 0, "时钟专项只用触点", delta)
	else:
		check(delta["mouse"] >= 3 and delta["touch"] == 0, "时钟专项用鼠标点击", delta)
	game.ui.render()
	await frames(2)


func day_key(sim_state: Sim) -> int:
	return sim_state.year * 10000 + sim_state.month * 100 + sim_state.date


func next_day() -> void:
	if sim.date >= sim.days.Calendar.month_length(sim.year, sim.month):
		if sim.month >= 12:
			sim.year += 1
			sim.month = 1
		else:
			sim.month += 1
		sim.date = 1
	else:
		sim.date += 1


## 按住指定屏幕点跨分钟推进，验证刷新不重建控件、松开时动作仍生效。
func hold_press(point: Vector2, touch: bool, minutes: float, watch: Control, label: String) -> bool:
	if not check(root.get_visible_rect().has_point(point), "按住点在屏内 " + label, point):
		return false
	var watch_id: int = watch.get_instance_id() if watch != null else 0
	if touch:
		touch_count += 1
		var down := InputEventScreenTouch.new()
		down.position = point
		down.pressed = true
		root.push_input(down, true)
	else:
		mouse_count += 1
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.position = point
		down.global_position = point
		down.pressed = true
		root.push_input(down, true)
	await frames()
	advance_minutes(sim, minutes)
	game.ui.render()
	await frames()
	if watch != null:
		check(is_instance_valid(watch) and watch.get_instance_id() == watch_id,
				"按住期间控件未重建 " + label)
	if touch:
		var up := InputEventScreenTouch.new()
		up.position = point
		up.pressed = false
		root.push_input(up, true)
	else:
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.position = point
		up.global_position = point
		up.pressed = false
		root.push_input(up, true)
	await frames(3)
	return true



func has_text(parent: Node, fragment: String) -> bool:
	for node: Node in parent.find_children("*", "Label", true, false):
		var label := node as Label
		if label and label.is_visible_in_tree() and fragment in label.text:
			return true
	return false


func count_buttons(parent: Node, text: String) -> int:
	var total := 0
	for node: Node in parent.find_children("*", "Button", true, false):
		var b := node as Button
		if b and b.is_visible_in_tree() and b.text == text:
			total += 1
	return total


func unlock_stage(enabled: bool) -> void:
	if enabled:
		unlock(sim)
	else:
		sim.days.tale.key = "lunch"
		sim.days.purse.unlocked = false
	sim.story_seen = enabled
	sim.story = 0.0
	sim.meeting = false


func clock(sim_state: Sim) -> String:
	return "%d-%02d-%02d %s" % [sim_state.year, sim_state.month, sim_state.date, sim_state.clock_text()]


func advance_minutes(sim_state: Sim, amount: float) -> void:
	var left := amount
	var guard := 0
	while left > .00001 and guard < 20000:
		var step := minf(.12, left)
		sim_state.update(step, Vector2.ZERO, true)
		left -= step
		guard += 1
	check(left <= .00001, "游戏时钟推进完成", {"requested": amount, "left": left})


func pin_idle(sim_state: Sim) -> void:
	for person: Dictionary in sim_state.people:
		person.next_idle = 1000000000.0


func actual_errand(sim_state: Sim) -> bool:
	var job := {}
	for offer: Dictionary in sim_state.days.ledger.offers():
		if offer.item == "":
			job = offer
			break
	if not check(not job.is_empty() and sim_state.days.accept(sim_state, job.token), "接受无货委托", job):
		return false
	sim_state.clear(sim_state.selected)
	var place: Array = sim_state.Plan.PLACES[job.place]
	var actor: Dictionary = sim_state.actor()
	actor.zone = place[0]
	actor.stair = -1.0
	actor.p = Vector2(place[1], place[2])
	actor.moving = false
	actor.busy = ""
	actor.tasks = []
	var coins := sim_state.days.purse.coins
	var ok := check(sim_state.days.finish(sim_state, sim_state.selected, job.token), "完成真实委托", job)
	if ok:
		# 这一组始终接第一栏无货委托，报价已含解锁奖励。
		var base := -1
		for task: Dictionary in sim_state.days.Ledger.TASKS[0]:
			if task.who == job.who and task.place == job.place:
				base = task.pay
		check(base > 0, "委托可追溯到原始报酬", job)
		var reward := base + Purse.ERRAND_REWARD
		check(job.pay == reward and wallet_is(sim_state, coins + reward), "委托基础报酬另加三枚")
	pin_idle(sim_state)
	return ok


func actual_shared_dish(sim_state: Sim, dish: String, plan: Dictionary) -> bool:
	kitchen_family(sim_state)
	if not check(stock(sim_state, Recipes.needs(plan)), "备料 " + dish):
		return false
	var id := cooked(sim_state, plan)
	if not check(id >= 0 and Recipes.resolve(plan).dish == dish, "真实制作 " + dish, Recipes.resolve(plan)):
		return false
	var coins := sim_state.days.purse.coins
	var ok := check(sim_state.days.kitchen.share(sim_state, id, [0, 1]), "双人分食 " + dish)
	if ok:
		check(wallet_is(sim_state, coins + Purse.COURSE_REWARD), "首尝发萝卜币 +2 " + dish)
	pin_idle(sim_state)
	return ok


func progress_suite(pace: String) -> void:
	var sim_state := fresh_sim()
	unlock(sim_state)
	sim_state.year = 2026
	sim_state.month = 12
	sim_state.date = 26
	sim_state.minutes = 600.0
	kitchen_family(sim_state)
	pin_idle(sim_state)
	var events: Array = []
	var start_clock := clock(sim_state)
	var frame_id := Savings.FURNITURE["trim"]
	var bought_frame := false
	var bought_coat := false
	var coin_sources := {}
	var materials := 0

	if pace == "easy":
		for i in 5:
			advance_minutes(sim_state, 90.0)
			if not actual_errand(sim_state):
				return
			coin_sources["街坊委托（基础报酬另加3）"] = int(coin_sources.get("街坊委托（基础报酬另加3）", 0)) + 1
			events.append({"source": "街坊委托", "coins": sim_state.days.purse.coins, "game_time": clock(sim_state)})
			if not bought_frame and sim_state.days.purse.coins >= sim_state.days.savings.item(sim_state, "frame").cost:
				var before_trim := sim_state.bag.money
				bought_frame = sim_state.days.furniture.buy(sim_state, frame_id)
				check(wallet_is(sim_state, before_trim - 2), "金边桌饰只扣两枚")
				check(bought_frame, "轻松进度真实买第一件软装")
				events.append({"bought": "金边桌饰", "coins": sim_state.days.purse.coins, "game_time": clock(sim_state)})
		check(sim_state.days.purse.coins >= Purse.PRICE, "轻松进度攒够冬装")
		var before_coat := sim_state.bag.money
		bought_coat = sim_state.days.purse.buy(0)
		check(wallet_is(sim_state, before_coat - Purse.PRICE), "首件冬装只扣一次")
		check(bought_coat and sim_state.days.has_look(10, 0), "轻松进度真实买首件冬装")
		events.append({"bought": sim_state.HEROES[0] + " 的冬装", "coins": sim_state.days.purse.coins, "game_time": clock(sim_state)})
	else:
		var plans := [
			["煎蛋", Recipes.recipe("煎蛋")], ["苹果汁", Recipes.recipe("苹果汁")],
			["胡萝卜花", Recipes.recipe("胡萝卜花")], ["蛋花汤", Recipes.plan("煮汤", {"鸡蛋": 1})],
			["热奶饮", Recipes.plan("热饮", {"牛奶": 1})], ["姜饼", Recipes.recipe("姜饼")],
			["草莓牛奶", Recipes.recipe("草莓牛奶")],
		]
		for row: Array in plans:
			advance_minutes(sim_state, 15.0)
			var before_stock := sim_state.bag.money
			if not actual_shared_dish(sim_state, row[0], row[1]):
				return
			materials += before_stock + Purse.COURSE_REWARD - sim_state.bag.money
			coin_sources["双人首尝×2"] = int(coin_sources.get("双人首尝×2", 0)) + 1
			events.append({"source": row[0], "coins": sim_state.days.purse.coins, "game_time": clock(sim_state)})
			if not bought_frame and sim_state.days.purse.coins >= sim_state.days.savings.item(sim_state, "frame").cost:
				var before_trim := sim_state.bag.money
				bought_frame = sim_state.days.furniture.buy(sim_state, frame_id)
				check(wallet_is(sim_state, before_trim - 2), "金边桌饰只扣两枚")
				check(bought_frame, "集中进度真实买第一件软装")
				events.append({"bought": "金边桌饰", "coins": sim_state.days.purse.coins, "game_time": clock(sim_state)})
		check(sim_state.days.purse.coins >= Purse.PRICE, "集中进度攒够冬装")
		var before_coat := sim_state.bag.money
		bought_coat = sim_state.days.purse.buy(0)
		check(wallet_is(sim_state, before_coat - Purse.PRICE), "首件冬装只扣一次")
		check(bought_coat and sim_state.days.has_look(10, 0), "集中进度真实买首件冬装")
		events.append({"bought": sim_state.HEROES[0] + " 的冬装", "coins": sim_state.days.purse.coins, "game_time": clock(sim_state)})

	check(bought_frame and bought_coat, "两种进度都真实买到软装与冬装")
	report["metrics"] = {
		"pace": pace,
		"start": start_clock,
		"end": clock(sim_state),
		"elapsed_minutes": int(sim_state.minutes - 600.0 if sim_state.date == 26 else sim_state.minutes + 240.0),
		"frame_bought": bought_frame,
		"first_coat_bought": bought_coat,
		"coin_sources": coin_sources,
		"events": events,
		"final_coins": sim_state.days.purse.coins,
		"money_spent_on_materials": materials,
	}
