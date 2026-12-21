extends SceneTree

## 雪灯街坊轮换委托、奖励、收藏与读档账本 errands.gd 的无头回归：
## 不发网络、不读写文件、不打开窗口或音频。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/snow_errands.gd
## 覆盖接口与目录、完成三槽及独立轮换、送货消耗与公共包、重复和旧 token、非法输入、循环任务、零余额与收藏购买、损坏读档与原子还原、游戏币一致性。

const Errands := preload("res://snow_street/errands.gd")
const Pantry := preload("res://snow_street/pantry.gd")
const PLACES := ["听雪亭", "静雪花园", "雪场", "灯笼广场", "雪灯桥", "街角歇脚处", "兑换台"]
const PRICES := {"globe": 32, "lamps": 40, "tea": 48, "rose": 28, "mint": 36, "ginger": 40}
const FIELDS := ["token", "who", "label", "place", "item", "pay"]
const BOXES := [0, 1, 2, 3, 4, 5, 6, 7]

var checks := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", message)


func _has_chinese(text: String) -> bool:
	for i in text.length():
		var code: int = text.unicode_at(i)
		if code >= 0x4E00 and code <= 0x9FFF:
			return true
	return false


func _expect_fail(e, bag, result: bool, label: String, before_e: Dictionary, before_b = null) -> void:
	check(not result, label + "：应返回 false")
	check(_has_chinese(e.error), label + "：error 应为中文失败提示")
	check(e.dump() == before_e, label + "：委托状态应保持不变")
	if before_b != null:
		check(bag.dump() == before_b, label + "：背包状态应保持不变")


func _offer_signature(offer: Dictionary) -> Array:
	return [offer["who"], offer["label"], offer["place"], offer["item"], offer["pay"]]


func _all_tokens(e) -> Array:
	var tokens: Array = []
	for offer in e.offers():
		tokens.append(offer["token"])
	return tokens


func _buy_delivery_item(bag, who: int, item: String) -> bool:
	var price: int = int(Pantry.PRICES[item])
	if bag.money < price:
		return false
	if not bag.buy(who, item):
		return false
	return true


func run() -> void:
	_test_interface_and_catalog()
	_test_finish_and_rotation()
	_test_delivery_and_bag_rules()
	_test_invalid_inputs()
	_test_loops_and_tasks()
	_test_purchase()
	_test_restore()
	_test_currency_consistency()
	print("snow_errands_check ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)


func _test_interface_and_catalog() -> void:
	var e = Errands.new()
	check(e is RefCounted, "errands.gd 应继承 RefCounted")
	check(e.error is String and e.error == "", "初始 error 应为空字符串")
	check(e.owned is Array and e.owned.is_empty(), "初始 owned 应为空数组")
	check(typeof(e.total) == TYPE_INT and e.total == 0, "初始 total 应为整数 0")
	check(e.history is Dictionary and e.history.is_empty(), "初始 history 应为空字典")
	var d: Dictionary = e.dump()
	check(d is Dictionary, "dump 应返回字典")
	check(d.has("version") and d.has("owned") and d.has("total") and d.has("history") and d.has("progress"), "dump 应包含版本、收藏、总数、街坊记录和轮换进度")
	check(d == {"version": 1, "owned": [], "total": 0, "history": {}, "progress": [0, 0, 0]}, "初始存档内容应干净")
	check(not is_same(d["owned"], e.owned), "dump 不应直接暴露内部 owned 数组")
	check(not is_same(d["history"], e.history), "dump 不应直接暴露内部 history 字典")

	check(Errands.PRICES is Dictionary, "PRICES 应为字典")
	check(Errands.PRICES.size() == 6, "PRICES 应只有 6 个英文键")
	for key in PRICES:
		check(Errands.PRICES.has(key), "PRICES 缺少 " + key)
		if Errands.PRICES.has(key):
			var value = Errands.PRICES[key]
			check(typeof(value) == TYPE_INT and int(value) == int(PRICES[key]), key + " 价格应为指定整数")
	for key in Errands.PRICES:
		check(typeof(key) == TYPE_STRING and PRICES.has(key), "PRICES 不应含额外键：" + str(key))

	var offers: Array = e.offers()
	check(offers is Array and offers.size() == 3, "offers 应返回 3 个委托")
	check(e.error == "", "offers 成功后 error 应为空")
	var seen_tokens: Dictionary = {}
	for row in 3:
		var offer: Dictionary = offers[row]
		check(offer is Dictionary, "第 %d 槽应为字典" % row)
		check(offer.size() == FIELDS.size(), "第 %d 槽字段数量应严格为 6" % row)
		for field in FIELDS:
			check(offer.has(field), "第 %d 槽缺少字段 %s" % [row, field])
		check(offer["token"] is String and String(offer["token"]) != "", "第 %d 槽 token 应为非空字符串" % row)
		check(not seen_tokens.has(offer["token"]), "同一轮三槽 token 应互不相同")
		seen_tokens[offer["token"]] = true
		check(offer["who"] is String and String(offer["who"]) != "", "第 %d 槽 who 应为非空字符串" % row)
		check(offer["label"] is String and _has_chinese(String(offer["label"])), "第 %d 槽 label 应为中文说明" % row)
		check(offer["place"] is String and String(offer["place"]) in PLACES, "第 %d 槽 place 应限于指定地点" % row)
		check(offer["item"] is String, "第 %d 槽 item 应为字符串" % row)
		check(typeof(offer["pay"]) == TYPE_INT and int(offer["pay"]) > 0, "第 %d 槽 pay 应为正整数" % row)
	check(offers[0]["item"] == "", "第一槽应永远是无需商品的免费帮忙")
	check(offers[2]["item"] == "", "第三槽应永远是无需商品的免费帮忙")
	check(offers[1]["item"] == "热可可", "第二槽送货第一轮应为热可可")
	check(Pantry.PRICES.has(offers[1]["item"]), "送货商品应是商店在售商品")

	# offers 返回副本，不能反向改动内部任务表。
	offers[0]["pay"] = 99999
	offers[0]["token"] = "篡改"
	offers[0]["place"] = "不存在"
	offers.clear()
	var again: Array = e.offers()
	check(again.size() == 3, "清空 offers 返回值不应影响内部状态")
	check(int(again[0]["pay"]) != 99999 and String(again[0]["place"]) in PLACES, "篡改 offers 返回值不应影响下次查询")
	check(String(again[0]["token"]) != "篡改", "篡改 offers token 不应影响内部轮次")


func _test_finish_and_rotation() -> void:
	var e = Errands.new()
	var bag = Pantry.new()
	var start_money: int = bag.money
	var before_offers: Array = e.offers()
	var first: Dictionary = before_offers[0].duplicate(true)
	var slot1_keep: Dictionary = before_offers[1].duplicate(true)
	var slot2_keep: Dictionary = before_offers[2].duplicate(true)

	check(e.finish(first["token"], 0, bag), "第一槽免费帮忙应可完成")
	check(e.error == "", "成功完成委托后 error 应为空")
	check(bag.money == start_money + int(first["pay"]), "完成免费帮忙应准确加钱")
	check(e.total == 1, "完成一次委托后 total 应为 1")
	check(e.history == {first["who"]: 1}, "完成委托应按委托人记一次")
	var after_first: Array = e.offers()
	check(after_first[0]["token"] != first["token"], "完成的槽应轮换到新 token")
	check(_offer_signature(after_first[0]) != _offer_signature(first), "完成的槽应换到下一件任务")
	check(after_first[1] == slot1_keep, "第一槽完成不应轮换第二槽")
	check(after_first[2] == slot2_keep, "第一槽完成不应轮换第三槽")

	# 重复 token 必须拒绝，且不能重复领奖。
	var before_e: Dictionary = e.dump()
	var before_b: Dictionary = bag.dump()
	_expect_fail(e, bag, e.finish(first["token"], 0, bag), "重复使用已完成 token", before_e, before_b)
	_expect_fail(e, bag, e.finish(first["token"], 4, bag), "重复 token 换角色", before_e, before_b)
	check(e.total == 1 and bag.money == start_money + int(first["pay"]), "重复 token 不应增加次数或金钱")

	# 第三槽先完成，只轮换第三槽。
	var current: Array = e.offers()
	var third: Dictionary = current[2].duplicate(true)
	var keep0: Dictionary = current[0].duplicate(true)
	var keep1: Dictionary = current[1].duplicate(true)
	var money_before: int = bag.money
	check(e.finish(third["token"], 4, bag), "第三槽免费帮忙应可完成")
	check(bag.money == money_before + int(third["pay"]), "第三槽应准确加钱")
	check(e.total == 2, "完成两次委托后 total 应为 2")
	check(e.history.get(third["who"], 0) == 1, "第三槽应更新其委托人次数")
	var after_third: Array = e.offers()
	check(after_third[0] == keep0, "第三槽完成不应轮换第一槽")
	check(after_third[1] == keep1, "第三槽完成不应轮换第二槽")
	check(after_third[2]["token"] != third["token"], "第三槽应独立轮换")

	# 第二槽送货缺货拒绝；商品在别人包里不算本人包或公共包。
	var delivery: Dictionary = after_third[1].duplicate(true)
	before_e = e.dump()
	before_b = bag.dump()
	_expect_fail(e, bag, e.finish(delivery["token"], 0, bag), "送货缺货", before_e, before_b)
	check(bag.money == money_before + int(third["pay"]), "送货缺货不应加钱")
	check(e.total == 2 and e.offers()[1] == delivery, "送货缺货不应轮换或改记录")

	check(_buy_delivery_item(bag, 1, delivery["item"]), "准备送货商品到人物 1 的包")
	var item_in_other_bag: bool = int(bag.items(1).get(delivery["item"], 0)) == 1
	check(item_in_other_bag, "商品应购买到人物 1 的包")
	before_e = e.dump()
	before_b = bag.dump()
	_expect_fail(e, bag, e.finish(delivery["token"], 0, bag), "送货商品只在别人包里", before_e, before_b)
	check(int(bag.items(1).get(delivery["item"], 0)) == 1, "拒绝送货不应扣掉别人的商品")

	var money_pre_finish: int = bag.money
	check(e.finish(delivery["token"], 1, bag), "本人包有货时应能完成送货")
	check(int(bag.items(1).get(delivery["item"], 0)) == 0, "送货应消耗本人包一份商品")
	check(bag.money == money_pre_finish + int(delivery["pay"]), "送货完成应准确加钱")
	check(e.total == 3 and e.history.get(delivery["who"], 0) == 1, "送货应更新总数与街坊记录")
	var after_delivery: Array = e.offers()
	check(after_delivery[0] == keep0 and after_delivery[2] == after_third[2], "第二槽完成不应轮换第一、三槽")
	check(after_delivery[1]["token"] != delivery["token"], "第二槽应独立轮换")


func _test_delivery_and_bag_rules() -> void:
	# 公共包也可交付，且由任意指定角色执行。
	var e = Errands.new()
	var bag = Pantry.new()
	bag.money = 500
	var delivery: Dictionary = e.offers()[1].duplicate(true)
	var item: String = String(delivery["item"])
	check(bag.buy(0, item), "购买首轮送货商品")
	check(bag.transfer(0, 5, item), "将首轮送货商品放入公共包")
	check(bag.items(0).is_empty() and int(bag.items(5).get(item, 0)) == 1, "公共包应有一份商品")
	var money_before: int = bag.money
	check(e.finish(delivery["token"], 3, bag), "公共包有货时任意角色应能完成送货")
	check(bag.items(5).is_empty(), "送货应消耗公共包一份商品")
	check(bag.money == money_before + int(delivery["pay"]), "公共包送货应准确加钱")

	# 本人包与公共包都有货时只消耗一份。
	var next_delivery: Dictionary = e.offers()[1].duplicate(true)
	var next_item: String = String(next_delivery["item"])
	bag.money = 500
	check(bag.buy(2, next_item) and bag.buy(2, next_item), "购买两份下一轮送货商品")
	check(bag.transfer(2, 5, next_item), "放一份到公共包")
	check(int(bag.items(2).get(next_item, 0)) == 1 and int(bag.items(5).get(next_item, 0)) == 1, "两处各一份")
	var pair_cost: int = int(Pantry.PRICES[next_item])
	var pair_money: int = bag.money
	check(pair_money == 500 - pair_cost * 2, "购买两份商品应扣两份价钱")
	check(e.finish(next_delivery["token"], 2, bag), "本人包和公共包都有货时应成功")
	var left_personal: int = int(bag.items(2).get(next_item, 0))
	var left_public: int = int(bag.items(5).get(next_item, 0))
	check(left_personal + left_public == 1, "只应消耗一份商品")
	check(bag.money == pair_money + int(next_delivery["pay"]), "只消耗一份仍只发一次奖励")

	# 零余额仍可靠第一槽免费帮忙起步。
	var zero = Errands.new()
	var empty_bag = Pantry.new()
	empty_bag.money = 0
	var free: Dictionary = zero.offers()[0].duplicate(true)
	var zero_delivery: Dictionary = zero.offers()[1].duplicate(true)
	var before_e: Dictionary = zero.dump()
	var before_b: Dictionary = empty_bag.dump()
	_expect_fail(zero, empty_bag, zero.finish(zero_delivery["token"], 0, empty_bag), "零余额送货", before_e, before_b)
	check(zero.finish(free["token"], 0, empty_bag), "零余额应能完成免费帮忙")
	check(empty_bag.money == int(free["pay"]), "零余额完成免费帮忙后应有首笔收入")
	check(zero.total == 1 and empty_bag.money > 0, "零余额起步后账本和钱应一致")


func _test_invalid_inputs() -> void:
	var e = Errands.new()
	var bag = Pantry.new()
	bag.money = 500
	var delivery: Dictionary = e.offers()[1].duplicate(true)
	var item: String = String(delivery["item"])
	check(bag.buy(0, item), "准备非法输入测试的商品")
	var before_e: Dictionary = e.dump()
	var before_b: Dictionary = bag.dump()
	for bad_who in [-99, -1, 5, 6, 100]:
		_expect_fail(e, bag, e.finish(delivery["token"], bad_who, bag), "finish 非法人物 %d" % bad_who, before_e, before_b)
	for bad_token in ["", "slot0:1", "slot9:0", "slot 0:0", "SLOT0:0", "slot1:0 ", "旧token"]:
		_expect_fail(e, bag, e.finish(bad_token, 0, bag), "finish 非法 token [%s]" % bad_token, before_e, before_b)
	check(int(bag.items(0).get(item, 0)) == 1, "非法输入不应消耗商品")

	# 旧 token：推进一槽后再用原 token。
	var first_token: String = String(e.offers()[0]["token"])
	check(e.finish(first_token, 0, bag), "推进第一槽以产生旧 token")
	before_e = e.dump()
	before_b = bag.dump()
	_expect_fail(e, bag, e.finish(first_token, 0, bag), "旧 token 嵌入新状态", before_e, before_b)
	_expect_fail(e, bag, e.finish(first_token, 2, bag), "旧 token 换角色", before_e, before_b)
	var stale: String = String(delivery["token"])
	# delivery 仍有效；完成它后原 token 立即过期。
	check(e.finish(stale, 0, bag), "完成当前第二槽")
	before_e = e.dump()
	before_b = bag.dump()
	_expect_fail(e, bag, e.finish(stale, 0, bag), "刚完成的第二槽旧 token", before_e, before_b)

	# 非法 bag：None、非对象、缺少 money 的对象。
	var free: Dictionary = e.offers()[0].duplicate(true)
	before_e = e.dump()
	for bad_bag in [null, "bag", {}, [], 42]:
		var result = e.finish(free["token"], 0, bad_bag)
		check(not result, "finish 非法 bag %s 应返回 false" % str(bad_bag))
		check(_has_chinese(e.error), "finish 非法 bag 应有中文错误")
		check(e.dump() == before_e, "finish 非法 bag 不应改动状态")
	var blank := RefCounted.new()
	var blank_result = e.finish(free["token"], 0, blank)
	check(not blank_result and _has_chinese(e.error) and e.dump() == before_e, "finish 缺 money 的对象应被拒绝")
	var purchase_before: Dictionary = e.dump()
	var bad_purchase = e.purchase("globe", blank)
	check(not bad_purchase and _has_chinese(e.error) and e.dump() == purchase_before, "purchase 缺 money 的对象应被拒绝")
	var null_purchase = e.purchase("globe", null)
	check(not null_purchase and _has_chinese(e.error) and e.dump() == purchase_before, "purchase 空对象应被拒绝")


func _test_loops_and_tasks() -> void:
	# 每槽独立循环 12 轮，至少 3 种任务，并按周期复现。
	for row in 3:
		var e = Errands.new()
		var bag = Pantry.new()
		bag.money = 2000
		var signatures: Array = []
		var tokens: Dictionary = {}
		var fixed_other_tokens: Array = []
		var initial_offers: Array = e.offers()
		for other in 3:
			if other != row:
				fixed_other_tokens.append(initial_offers[other]["token"])
		for round_index in 12:
			var offer: Dictionary = e.offers()[row].duplicate(true)
			check(offer["place"] in PLACES, "第 %d 槽第 %d 轮地点应合法" % [row, round_index])
			if row == 0 or row == 2:
				check(offer["item"] == "", "免费槽第 %d 槽第 %d 轮不应要商品" % [row, round_index])
			else:
				check(offer["item"] != "" and Pantry.PRICES.has(offer["item"]), "送货槽第 %d 轮应是商店商品" % round_index)
			var token: String = String(offer["token"])
			check(not tokens.has(token), "循环 token 应永不重复：%s" % token)
			tokens[token] = true
			signatures.append(_offer_signature(offer))
			if offer["item"] != "":
				check(_buy_delivery_item(bag, round_index % 5, String(offer["item"])), "循环送货应可购买商品")
			var money_before: int = bag.money
			check(e.finish(token, round_index % 5, bag), "循环完成第 %d 槽第 %d 轮" % [row, round_index])
			check(bag.money == money_before + int(offer["pay"]), "循环奖励应准确")
			var now: Array = e.offers()
			for other in 3:
				if other != row:
					check(now[other]["token"] == fixed_other_tokens[other if other < row else other - 1], "第 %d 槽循环不应带动其他槽" % row)
			check(e.total == round_index + 1, "循环总数应逐次递增")
			var history_sum: int = 0
			for key in e.history:
				history_sum += int(e.history[key])
			check(history_sum == e.total, "循环中街坊次数合计应等于总数")
		var period: int = 0
		for candidate in range(1, signatures.size()):
			if signatures[candidate] == signatures[0]:
				period = candidate
				break
		check(period >= 3, "第 %d 槽至少应有 3 种任务，实际周期 %d" % [row, period])
		if period > 0:
			for i in signatures.size():
				check(signatures[i] == signatures[i % period], "第 %d 槽第 %d 轮应按周期循环" % [row, i])

	# 三槽交替长跑 30 次，每槽轮换互不影响且 token 全局唯一。
	var long = Errands.new()
	var long_bag = Pantry.new()
	long_bag.money = 0
	var earned: int = 0
	var all_tokens: Dictionary = {}
	for cycle in 10:
		for row in [0, 2, 1]:
			var offer: Dictionary = long.offers()[row].duplicate(true)
			var token: String = String(offer["token"])
			check(not all_tokens.has(token), "交替长跑 token 不应重复")
			all_tokens[token] = true
			var who: int = (cycle + row) % 5
			var cost: int = 0
			if offer["item"] != "":
				check(_buy_delivery_item(long_bag, who, String(offer["item"])), "交替长跑应能买送货商品")
				cost = int(Pantry.PRICES[offer["item"]])
			var before_money: int = long_bag.money
			check(long.finish(token, who, long_bag), "交替长跑完成第 %d 轮第 %d 槽" % [cycle, row])
			check(long_bag.money == before_money + int(offer["pay"]), "交替长跑奖励应准确")
			earned += int(offer["pay"]) - cost
			check(long_bag.money == earned, "交替长跑累计钱数应与收支配平")
			check(long_bag.money >= 0, "交替长跑余额不应为负")
	check(long.total == 30, "交替长跑总数应为 30")
	var total_history: int = 0
	for who_name in long.history:
		check(who_name is String and _has_chinese(String(who_name)), "街坊记录的键应为中文委托人")
		check(typeof(long.history[who_name]) == TYPE_INT and int(long.history[who_name]) > 0, "街坊次数应为正整数")
		total_history += int(long.history[who_name])
	check(total_history == long.total, "长跑街坊次数合计应等于总数")


func _test_purchase() -> void:
	var e = Errands.new()
	var bag = Pantry.new()
	bag.money = 1000
	var boxes_before: Array = bag.dump()["boxes"]

	for key in PRICES:
		var price: int = int(PRICES[key])
		var money_before: int = bag.money
		check(e.purchase(key, bag), "购买收藏品 %s 应成功" % key)
		check(e.error == "", "购买成功后 error 应为空")
		check(bag.money == money_before - price, "购买 %s 应准确扣款" % key)
		check(e.owned.count(key) == 1 and key in e.owned, "购买后 %s 应加入 owned 且只一份" % key)
		check(e.total == 0 and e.history.is_empty(), "购买收藏品不应改动委托记录")
	check(bag.dump()["boxes"] == boxes_before, "购买收藏品不应改动背包物品")
	check(e.owned.size() == 6, "全部买齐后 owned 应有 6 项")
	for key in PRICES:
		var before_e: Dictionary = e.dump()
		var before_b: Dictionary = bag.dump()
		_expect_fail(e, bag, e.purchase(key, bag), "重复购买 " + key, before_e, before_b)

	var uniq: Dictionary = {}
	for owned_key in e.owned:
		check(owned_key is String and PRICES.has(owned_key), "owned 应只含 6 个合法字符串键")
		check(not uniq.has(owned_key), "owned 不应有重复项")
		uniq[owned_key] = true

	var invalid_keys: Array = ["", "Globe", "GLOBE", "snow", "carrot", "胡萝卜", "globe ", " globe", "lamp", "teas", "rose2"]
	for bad_key in invalid_keys:
		var fresh = Errands.new()
		var before_e: Dictionary = fresh.dump()
		var before_b: Dictionary = bag.dump()
		var result = fresh.purchase(bad_key, bag)
		_expect_fail(fresh, bag, result, "购买非法键 %s" % str(bad_key), before_e, before_b)
		check(fresh.owned.is_empty(), "非法键不应写入 owned")

	# 每一种收藏品都验证差 1 元、零余额、恰好够钱与成功后的零余额。
	for key in PRICES:
		var price: int = int(PRICES[key])
		var short = Errands.new()
		var short_bag = Pantry.new()
		short_bag.money = price - 1
		var before_e: Dictionary = short.dump()
		var before_b: Dictionary = short_bag.dump()
		_expect_fail(short, short_bag, short.purchase(key, short_bag), "差 1 元购买 " + key, before_e, before_b)
		check(short_bag.money == price - 1 and short.owned.is_empty(), "余额不足不应扣款或入库")
		short_bag.money = 0
		before_e = short.dump()
		before_b = short_bag.dump()
		_expect_fail(short, short_bag, short.purchase(key, short_bag), "零余额购买 " + key, before_e, before_b)
		check(short_bag.money == 0, "零余额购买不应扣款")
		var exact = Errands.new()
		var exact_bag = Pantry.new()
		exact_bag.money = price
		check(exact.purchase(key, exact_bag), "恰好够钱应能购买 " + key)
		check(exact_bag.money == 0 and exact.owned == [key], "恰好够钱应扣到 0 并收藏")
		var before_e2: Dictionary = exact.dump()
		var before_b2: Dictionary = exact_bag.dump()
		_expect_fail(exact, exact_bag, exact.purchase(key, exact_bag), "零余额重复购买 " + key, before_e2, before_b2)

	# 零余额靠免费委托攒钱再购买：8 + 9 + 8 + 10 = 35，买 rose 28 余 7。
	var earn = Errands.new()
	var wallet = Pantry.new()
	wallet.money = 0
	for row in [0, 2, 0, 0]:
		var offer: Dictionary = earn.offers()[row].duplicate(true)
		check(earn.finish(offer["token"], 0, wallet), "零余额攒钱完成免费委托")
	check(wallet.money == 35, "零余额完成四个免费委托应得 35 元")
	check(earn.purchase("rose", wallet), "攒够 35 元应能购买 28 元收藏品")
	check(wallet.money == 7 and earn.owned == ["rose"], "购买后应余 7 元并收藏 rose")
	var before_e3: Dictionary = earn.dump()
	var before_b3: Dictionary = wallet.dump()
	_expect_fail(earn, wallet, earn.purchase("rose", wallet), "已拥有后再次购买 rose", before_e3, before_b3)


func _corrupt(base: Dictionary, mutate: Callable) -> Dictionary:
	var copy: Dictionary = base.duplicate(true)
	mutate.call(copy)
	return copy


func _expect_bad_save(target, base: Dictionary, mutate: Callable, label: String) -> void:
	var before_e: Dictionary = target.dump()
	var before_offers: Array = target.offers()
	var bad: Dictionary = _corrupt(base, mutate)
	var result: bool = target.restore(bad)
	check(not result, "读档 " + label + "：应返回 false")
	check(_has_chinese(target.error), "读档 " + label + "：error 应为中文提示")
	check(target.dump() == before_e, "读档 " + label + "：失败后原状态应保持不变")
	check(target.offers() == before_offers, "读档 " + label + "：失败后当前轮次应保持不变")


func _test_restore() -> void:
	var e = Errands.new()
	var bag = Pantry.new()
	bag.money = 500
	var old_tokens: Array = _all_tokens(e)
	var first: Dictionary = e.offers()[0].duplicate(true)
	check(e.finish(first["token"], 0, bag), "读档测试完成第一槽")
	var delivery: Dictionary = e.offers()[1].duplicate(true)
	check(_buy_delivery_item(bag, 2, String(delivery["item"])), "读档测试购买送货商品")
	check(e.finish(delivery["token"], 2, bag), "读档测试完成第二槽")
	check(e.purchase("rose", bag), "读档测试购买 rose")
	var third: Dictionary = e.offers()[2].duplicate(true)
	check(e.finish(third["token"], 4, bag), "读档测试完成第三槽")
	var second_round: Dictionary = e.offers()[0].duplicate(true)
	check(e.finish(second_round["token"], 1, bag), "读档测试再完成一轮第一槽")
	check(e.purchase("mint", bag), "读档测试购买 mint")

	var snapshot: Dictionary = e.dump()
	var offers_snapshot: Array = e.offers()
	var clone = Errands.new()
	check(clone.restore(snapshot), "合法存档应可还原")
	check(clone.error == "", "成功读档后 error 应为空")
	check(clone.dump() == snapshot, "读档后 dump 应与存档一致")
	check(clone.offers() == offers_snapshot, "读档后当前委托和 token 应与存档一致")
	check(clone.owned == ["rose", "mint"], "读档后收藏应一致")
	check(clone.total == 4, "读档后总数应一致")
	var hist_sum: int = 0
	for key in clone.history:
		hist_sum += int(clone.history[key])
	check(hist_sum == clone.total, "读档后街坊次数合计应等于总数")

	# 存档和内部状态互不共享。
	var snapshot_probe: Dictionary = snapshot.duplicate(true)
	snapshot["owned"].append("globe")
	snapshot["history"]["赤狐"] = 999
	snapshot["progress"][0] = 99
	check(clone.dump() == snapshot_probe, "改动外部存档字典不应影响已读档对象")

	# 还原后的旧 token 仍被拒绝；当前 token 可继续。
	var clone_bag = Pantry.new()
	clone_bag.money = 200
	var rejected_old: bool = clone.finish(old_tokens[0], 0, clone_bag)
	check(not rejected_old and _has_chinese(clone.error), "读档后早期旧 token 应被拒绝")
	check(clone.dump() == snapshot_probe, "读档后拒绝旧 token 不应改动状态")
	var current_probe: Dictionary = clone.offers()[0].duplicate(true)
	var before_clone: Dictionary = clone.dump()
	check(clone.finish(current_probe["token"], 0, clone_bag), "读档后当前 token 应可完成")
	check(clone.total == 5 and clone.dump() != before_clone, "读档后继续完成应推进状态")
	check(not clone.finish(current_probe["token"], 0, clone_bag), "读档后同一 token 不应重复领奖")
	check(clone.total == 5, "读档后重复 token 不应再增加总数")

	# 直接覆盖原对象，不依赖新实例。
	var target = Errands.new()
	var target_bag = Pantry.new()
	target_bag.money = 500
	check(target.purchase("globe", target_bag), "准备目标对象旧状态")
	var t_free: Dictionary = target.offers()[0].duplicate(true)
	check(target.finish(t_free["token"], 0, target_bag), "目标对象完成一次")
	check(target.dump() != snapshot_probe, "目标对象状态应不同于待读档快照")

	# 逐类破坏存档：缺失、多余、版本、收藏、总数、街坊记录、轮换进度。
	for key in ["version", "owned", "total", "history", "progress"]:
		_expect_bad_save(target, snapshot_probe, func(d): d.erase(key), "缺失字段 " + key)
	_expect_bad_save(target, snapshot_probe, func(d): d["extra"] = 1, "多余字段")
	for bad_version in [0, 2, "1", 1.0, true, null]:
		_expect_bad_save(target, snapshot_probe, func(d): d["version"] = bad_version, "版本 %s" % str(bad_version))
	for bad_owned in ["rose", {"rose": true}, 3, null]:
		_expect_bad_save(target, snapshot_probe, func(d): d["owned"] = bad_owned, "收藏类型损坏 %s" % str(bad_owned))
	_expect_bad_save(target, snapshot_probe, func(d): d["owned"].append("bogus"), "未知收藏")
	_expect_bad_save(target, snapshot_probe, func(d): d["owned"].append("rose"), "重复收藏")
	_expect_bad_save(target, snapshot_probe, func(d): d["owned"].append(3), "非字符串收藏")
	_expect_bad_save(target, snapshot_probe, func(d): d["owned"].append({"key": "globe"}), "字典收藏项")
	for bad_total in ["4", 4.0, true, null, -1, -99]:
		_expect_bad_save(target, snapshot_probe, func(d): d["total"] = bad_total, "总数 %s" % str(bad_total))
	for bad_history in [[], "history", 5, null]:
		_expect_bad_save(target, snapshot_probe, func(d): d["history"] = bad_history, "街坊记录类型损坏 %s" % str(bad_history))
	_expect_bad_save(target, snapshot_probe, func(d): d["history"]["陌生人"] = 1, "未知街坊")
	_expect_bad_save(target, snapshot_probe, func(d): d["history"][1] = 1, "非字符串街坊键")
	var a_name: String = String(snapshot_probe["history"].keys()[0])
	_expect_bad_save(target, snapshot_probe, func(d): d["history"][a_name] = 0, "街坊次数为零")
	_expect_bad_save(target, snapshot_probe, func(d): d["history"][a_name] = -1, "街坊次数为负")
	_expect_bad_save(target, snapshot_probe, func(d): d["history"][a_name] = 1.0, "街坊次数为浮点")
	_expect_bad_save(target, snapshot_probe, func(d): d["history"][a_name] = "1", "街坊次数为字符串")
	_expect_bad_save(target, snapshot_probe, func(d): d["history"] = {}, "街坊记录清空")
	_expect_bad_save(target, snapshot_probe, func(d): d["history"][a_name] = int(d["history"][a_name]) + 1, "街坊合计多于总数")
	_expect_bad_save(target, snapshot_probe, func(d): d.erase("history"), "街坊记录缺失")
	_expect_bad_save(target, snapshot_probe, func(d): d["history"].erase(a_name), "街坊记录少一项")
	_expect_bad_save(target, snapshot_probe, func(d): d["total"] = int(d["total"]) + 1, "总数与街坊合计不符")
	for bad_progress in [{}, "000", 3, null]:
		_expect_bad_save(target, snapshot_probe, func(d): d["progress"] = bad_progress, "轮换进度类型损坏 %s" % str(bad_progress))
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"] = [1, 1], "轮换进度槽数少")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"] = [1, 1, 1, 1], "轮换进度槽数多")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"][0] = 1.0, "轮换进度浮点")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"][0] = "1", "轮换进度字符串")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"][0] = -1, "轮换进度负数")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"] = [0, 0, 0], "轮换进度全零但总数非零")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"] = [99, 0, 0], "单槽进度超过总数")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"] = [1, 1, 1], "轮换进度合计少于总数")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"][0] = int(d["progress"][0]) + 1, "轮换进度合计多于总数")
	_expect_bad_save(target, snapshot_probe, func(d): d["progress"].append(0), "轮换进度多余项")

	# 合法的另一份快照（重排收藏）应仍能整体还原并清空错误。
	var alt: Dictionary = snapshot_probe.duplicate(true)
	alt["owned"] = ["ginger", "globe"]
	check(target.restore(alt), "合法变体存档应可还原")
	check(target.error == "" and target.owned == ["ginger", "globe"], "合法还原应清空 error 并替换收藏")
	check(target.total == 4 and target.history == snapshot_probe["history"], "合法还原应整体替换记录")
	var expected_offers: Array = []
	for row in 3:
		var step: int = int(alt["progress"][row])
		expected_offers.append(step)
	check(target.offers().size() == 3, "合法还原后仍应提供 3 个委托")
	var restored_tokens: Array = _all_tokens(target)
	check(restored_tokens.size() == 3 and not (old_tokens[0] in restored_tokens), "合法还原后 token 应与进度对应")

	# 失败读档后再成功读档，错误应清空。
	var harmless_bad: Dictionary = snapshot_probe.duplicate(true)
	harmless_bad["version"] = 0
	check(not target.restore(harmless_bad) and _has_chinese(target.error), "故意失败读档应保留中文错误")
	check(target.restore(snapshot_probe), "随后合法读档应成功")
	check(target.error == "" and target.dump() == snapshot_probe, "合法读档应清空错误并还原快照")


func _test_currency_consistency() -> void:
	# 从零余额起步，反复完成三槽并买收藏品，逐步核对钱包账目。
	var e = Errands.new()
	var bag = Pantry.new()
	bag.money = 0
	var expected: int = 0
	var total_spent_collectibles: int = 0
	var completed: int = 0
	var sequence: Array = [[0, 0], [2, 4], [1, 2], [0, 1], [2, 3], [1, 0], [0, 2], [2, 1], [1, 3]]
	for step in sequence:
		var row: int = int(step[0])
		var who: int = int(step[1])
		var offer: Dictionary = e.offers()[row].duplicate(true)
		var cost: int = 0
		if offer["item"] != "":
			var price: int = int(Pantry.PRICES[offer["item"]])
			check(bag.money >= price, "游戏币一致性：送货前余额应够买商品")
			check(bag.buy(who, offer["item"]), "游戏币一致性：购买送货商品")
			expected -= price
			cost = price
		var before_money: int = bag.money
		check(e.finish(offer["token"], who, bag), "游戏币一致性：完成委托")
		expected += int(offer["pay"])
		completed += 1
		check(bag.money == before_money + int(offer["pay"]), "游戏币一致性：单次奖励准确")
		check(bag.money == expected, "游戏币一致性：钱包等于初始 + 奖励 - 商品")
		check(bag.money >= 0, "游戏币一致性：余额不应为负")
		check(not e.finish(offer["token"], who, bag), "游戏币一致性：重复 token 应拒绝")
		check(bag.money == expected and e.total == completed, "游戏币一致性：拒绝后账目不变")
		if completed == 4:
			check(e.purchase("rose", bag), "游戏币一致性：第四单后购买 rose")
			expected -= 28
			total_spent_collectibles += 28
			check(bag.money == expected, "游戏币一致性：买 rose 后余额准确")
		if completed == 6:
			var pb_dup: Dictionary = bag.dump()
			var eb_dup: Dictionary = e.dump()
			check(not e.purchase("rose", bag), "游戏币一致性：重复购买应拒绝")
			check(bag.dump() == pb_dup and e.dump() == eb_dup, "游戏币一致性：重复购买失败不应扣钱")
		if completed == 8:
			# 此时余额 44 元不足以买最贵的 tea，确认不扣款不入库；随后可买 ginger。
			check(bag.money == 44 and bag.money < int(PRICES["tea"]), "游戏币一致性：第 8 单后余额应不足买 tea")
			var pb2: Dictionary = bag.dump()
			var eb2: Dictionary = e.dump()
			check(not e.purchase("tea", bag), "游戏币一致性：余额不足购买应拒绝")
			check(bag.dump() == pb2 and e.dump() == eb2, "游戏币一致性：余额不足不应扣钱")
			check(e.purchase("ginger", bag), "游戏币一致性：第 8 单后购买 ginger")
			expected -= 40
			total_spent_collectibles += 40
			check(bag.money == expected, "游戏币一致性：买 ginger 后余额准确")
	check(completed == 9 and e.total == 9, "游戏币一致性：应完成 9 单")
	var hist_total: int = 0
	for key in e.history:
		hist_total += int(e.history[key])
	check(hist_total == 9, "游戏币一致性：街坊次数合计应为 9")
	check(bag.money == expected, "游戏币一致性：最终钱包应与流水一致")
	check(e.owned == ["rose", "ginger"], "游戏币一致性：收藏列表应保持唯一且有序")
	check(total_spent_collectibles == 68, "游戏币一致性：收藏支出应为 68")
	var dump: Dictionary = e.dump()
	var restored = Errands.new()
	check(restored.restore(dump), "游戏币一致性：账本应可原样读档")
	check(restored.dump() == dump and restored.offers() == e.offers(), "游戏币一致性：读档后账本与委托应一致")
