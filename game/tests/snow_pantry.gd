extends SceneTree

## 雪灯街坊生活物品系统 pantry.gd 的无头回归：不发网络、不读写文件、不打开窗口或音频。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/snow_pantry.gd
## 覆盖接口与常量、初始状态、购买/转交/存取、跨容器烹饪与原子失败、食用、存读档往返、损坏拒绝与重复读档。

const Pantry := preload("res://snow_street/pantry.gd")
const REQUIRED_ITEMS := ["胡萝卜", "牛奶", "面粉", "草莓", "热可可", "茶叶", "鸡蛋", "苹果", "鲜鱼", "花束"]
const REQUIRED_RECIPES := ["胡萝卜浓汤", "姜饼", "草莓牛奶"]
const ALL_BOXES := [0, 1, 2, 3, 4, 5, 6, 7]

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


func _expect_fail(p, before: Dictionary, result: bool, label: String) -> void:
	check(not result, label + "：应返回 false")
	check(_has_chinese(p.error), label + "：error 应为中文失败提示")
	check(p.dump() == before, label + "：失败后状态应保持不变")


func _expect_items_fail(p, box: int, label: String) -> void:
	var before: Dictionary = p.dump()
	var got: Dictionary = p.items(box)
	check(got.is_empty(), label + "：应返回空字典")
	check(_has_chinese(p.error), label + "：error 应为中文失败提示")
	check(p.dump() == before, label + "：失败后状态应保持不变")


func _corrupt(base: Dictionary, mutate: Callable) -> Dictionary:
	var copy: Dictionary = base.duplicate(true)
	mutate.call(copy)
	return copy


func run() -> void:
	_test_interface_and_initial_state()
	_test_items_and_buy()
	_test_transfer()
	_test_cook()
	_test_eat()
	_test_save_restore()
	print("snow_pantry_check ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)


func _test_interface_and_initial_state() -> void:
	var p = Pantry.new()
	check(p is RefCounted, "pantry.gd 应继承 RefCounted")
	check(p.error == "", "初始 error 应为空")
	check(typeof(p.money) == TYPE_INT and p.money > 0, "money 应为正整数")

	check(Pantry.PRICES is Dictionary, "PRICES 应为字典")
	check(Pantry.RECIPES is Dictionary, "RECIPES 应为字典")
	var catalog_total: int = 0
	for item in REQUIRED_ITEMS:
		check(Pantry.PRICES.has(item), "PRICES 缺少 " + item)
		if Pantry.PRICES.has(item):
			var price: Variant = Pantry.PRICES[item]
			check(typeof(price) == TYPE_INT and int(price) > 0, item + " 价格应为正整数")
			catalog_total += int(price)
	for recipe in REQUIRED_RECIPES:
		check(Pantry.RECIPES.has(recipe), "RECIPES 缺少 " + recipe)
		if Pantry.RECIPES.has(recipe):
			var needs: Variant = Pantry.RECIPES[recipe]
			check(needs is Dictionary and not (needs as Dictionary).is_empty(), recipe + " 应有材料表")
			if needs is Dictionary:
				for ingredient in needs:
					check(typeof(ingredient) == TYPE_STRING and Pantry.PRICES.has(ingredient), recipe + " 的材料应可购买：" + str(ingredient))
					check(typeof(needs[ingredient]) == TYPE_INT and int(needs[ingredient]) > 0, recipe + " 材料数量应为正整数")
	check(p.money >= catalog_total * 3, "初始钱应够买三轮全部商品")

	for box in ALL_BOXES:
		check(p.items(box) is Dictionary, "容器 %d 应可读取" % box)
	for box in [0, 1, 2, 3, 4, 5, 7]:
		check(p.items(box).is_empty(), "初始容器 %d 应为空" % box)
	var fridge: Dictionary = p.items(6)
	var soup_needs: Dictionary = Pantry.RECIPES["胡萝卜浓汤"]
	for ingredient in soup_needs:
		check(int(fridge.get(ingredient, 0)) >= int(soup_needs[ingredient]), "初始冰箱应备齐 " + str(ingredient))

	# 初始冰箱确实可直接做浓汤。
	var q = Pantry.new()
	check(q.cook(0, "胡萝卜浓汤"), "初始冰箱应能直接做胡萝卜浓汤")
	check(q.items(7).get("胡萝卜浓汤", 0) == 1, "浓汤应放到餐桌")
	check(q.error == "", "成功烹饪后 error 应清空")

	# 8 个容器互不共享底层数据。
	var fresh = Pantry.new()
	for box in ALL_BOXES:
		check(not is_same(fresh.items(box), fresh.items(box)), "items(%d) 每次应返回新字典" % box)


func _test_items_and_buy() -> void:
	var p = Pantry.new()
	check(p.items(0).is_empty(), "初始随身包为空")

	for bad_box in [-99, -1, 8, 9, 100]:
		_expect_items_fail(p, bad_box, "items(%d)" % bad_box)

	var price: int = int(Pantry.PRICES["苹果"])
	var start_money: int = p.money
	check(p.buy(0, "苹果"), "买苹果应成功")
	check(p.money == start_money - price, "买苹果应扣款")
	check(p.items(0) == {"苹果": 1}, "苹果应进入人物 0 的包")
	check(p.error == "", "购买成功后 error 应为空")

	# items 返回值不能反向修改内部账本。
	var leaked: Dictionary = p.items(0)
	leaked["苹果"] = 999
	leaked["胡萝卜"] = 7
	check(p.items(0) == {"苹果": 1}, "修改 items 返回值不应影响内部账本")

	# 失败操作原子：人物、商品、余额不足。
	var before: Dictionary = p.dump()
	for bad_who in [-5, -1, 5, 6, 7, 8, 99]:
		_expect_fail(p, before, p.buy(bad_who, "苹果"), "buy 人物编号 %d" % bad_who)
	for bad_item in ["", "钻石", "胡萝卜浓汤", "热可可粉"]:
		_expect_fail(p, before, p.buy(0, bad_item), "buy 无效商品 [%s]" % bad_item)

	var poor = Pantry.new()
	poor.money = price - 1
	var poor_before: Dictionary = poor.dump()
	_expect_fail(poor, poor_before, poor.buy(0, "苹果"), "余额少 1 元")
	check(poor.money == price - 1, "余额不足时不应扣款")

	# 恰好够钱可以买，余额变为 0。
	var exact = Pantry.new()
	exact.money = price
	check(exact.buy(4, "苹果"), "恰好够钱应能购买")
	check(exact.money == 0 and exact.items(4) == {"苹果": 1}, "恰好够钱应扣到 0 并入库")

	# 五位人物都可购买，所有标价商品都可购买。
	var shop = Pantry.new()
	shop.money = 10000
	var spent: int = 0
	for i in 5:
		var item: String = REQUIRED_ITEMS[i]
		check(shop.buy(i, item), "人物 %d 应能买 %s" % [i, item])
		spent += int(Pantry.PRICES[item])
		check(shop.items(i) == {item: 1}, "人物 %d 应收到 %s" % [i, item])
	for i in range(5, REQUIRED_ITEMS.size()):
		var item: String = REQUIRED_ITEMS[i]
		check(shop.buy(i % 5, item), "应能买 %s" % item)
		spent += int(Pantry.PRICES[item])
	check(shop.money == 10000 - spent, "连续购买应只扣对应总价")
	check(shop.error == "", "连续购买成功后 error 应为空")

	# 不设容量上限。
	var bulk = Pantry.new()
	bulk.money = 100000
	for i in 100:
		check(bulk.buy(0, "胡萝卜"), "批量买胡萝卜第 %d 次" % i)
	check(bulk.items(0) == {"胡萝卜": 100}, "随身包应无容量上限")
	check(bulk.money == 100000 - 100 * int(Pantry.PRICES["胡萝卜"]), "批量购买应正确扣款")

	# 余额用完后继续购买失败且不增加物品。
	var empty_wallet = Pantry.new()
	empty_wallet.money = 0
	var zero_before: Dictionary = empty_wallet.dump()
	_expect_fail(empty_wallet, zero_before, empty_wallet.buy(0, "牛奶"), "零余额购买")


func _test_transfer() -> void:
	var p = Pantry.new()
	check(p.buy(0, "苹果") and p.buy(0, "苹果") and p.buy(0, "草莓"), "准备转交物品")
	var before: Dictionary = p.dump()

	for bad_src in [-1, 8, 99]:
		_expect_fail(p, before, p.transfer(bad_src, 1, "苹果"), "transfer 来源 %d" % bad_src)
	for bad_dst in [-1, 8, 99]:
		_expect_fail(p, before, p.transfer(0, bad_dst, "苹果"), "transfer 目标 %d" % bad_dst)
	for box in ALL_BOXES:
		_expect_fail(p, before, p.transfer(box, box, "苹果"), "transfer 同容器 %d" % box)
	_expect_fail(p, before, p.transfer(1, 2, "苹果"), "transfer 来源为空")
	_expect_fail(p, before, p.transfer(0, 1, "牛奶"), "transfer 不存在的物品")
	_expect_fail(p, before, p.transfer(0, 1, ""), "transfer 空物品名")

	# 人物之间转交，多份只扣一份。
	check(p.transfer(0, 1, "苹果"), "人物 0 转交苹果给人物 1 应成功")
	check(p.error == "", "转交成功后 error 应为空")
	check(p.items(0) == {"苹果": 1, "草莓": 1}, "转交后来源应只少一份")
	check(p.items(1) == {"苹果": 1}, "转交后目标应多一份")

	# 经公共包、冰箱、餐桌存取整条链路。
	check(p.transfer(0, 5, "草莓"), "存入公共包")
	check(p.items(5) == {"草莓": 1} and not p.items(0).has("草莓"), "公共包应收到草莓")
	check(p.transfer(5, 6, "草莓"), "公共包存入冰箱")
	check(p.items(6).get("草莓", 0) == 1 and not p.items(5).has("草莓"), "冰箱应收到草莓")
	check(p.transfer(6, 7, "草莓"), "冰箱取出放餐桌")
	check(p.items(7) == {"草莓": 1} and not p.items(6).has("草莓"), "餐桌应收到草莓")
	check(p.transfer(7, 4, "草莓"), "餐桌取给人物 4")
	check(p.items(4) == {"草莓": 1} and p.items(7).is_empty(), "人物 4 应收到草莓")
	check(p.transfer(1, 3, "苹果"), "人物 1 转交苹果给人物 3")
	check(p.items(1).is_empty() and p.items(3) == {"苹果": 1}, "人物 3 应收到苹果")

	# 失败转交不改动任一容器。
	var after: Dictionary = p.dump()
	_expect_fail(p, after, p.transfer(1, 2, "苹果"), "空包再次转交")

	# 转交不设容量上限。
	var bulk = Pantry.new()
	bulk.money = 100000
	for i in 100:
		check(bulk.buy(0, "牛奶"), "批量买牛奶第 %d 次" % i)
	for i in 100:
		check(bulk.transfer(0, 3, "牛奶"), "批量转交牛奶第 %d 次" % i)
	check(bulk.items(0).is_empty(), "批量转交后来源应为空")
	check(bulk.items(3) == {"牛奶": 100}, "目标应无容量上限")

	# 初始冰箱里的食材也可正常取出再放回。
	var fresh = Pantry.new()
	check(fresh.transfer(6, 0, "胡萝卜"), "从冰箱取出一份胡萝卜")
	check(fresh.items(6) == {"胡萝卜": 1, "牛奶": 1}, "冰箱剩余材料")
	check(fresh.transfer(0, 6, "胡萝卜"), "把胡萝卜放回冰箱")
	check(fresh.items(6) == {"胡萝卜": 2, "牛奶": 1}, "冰箱恢复初始材料")


func _test_cook() -> void:
	# 初始冰箱浓汤：扣材料、成品上桌。
	var p = Pantry.new()
	var fridge_before: Dictionary = p.items(6)
	check(p.cook(3, "胡萝卜浓汤"), "人物 3 用初始冰箱做浓汤应成功")
	check(p.error == "", "烹饪成功后 error 应为空")
	check(p.items(3).is_empty() and p.items(5).is_empty(), "只消耗本人/公共包/冰箱，不凭空多出物品")
	check(p.items(6).is_empty(), "初始浓汤材料应全部消耗并清掉零项")
	check(fridge_before.get("胡萝卜", 0) == 2 and fridge_before.get("牛奶", 0) == 1, "初始冰箱材料核对")
	check(p.items(7) == {"胡萝卜浓汤": 1}, "成品应放在餐桌")

	# 再做一次失败：材料已空，餐桌既有成品不能被改动或增加。
	var before_fail: Dictionary = p.dump()
	_expect_fail(p, before_fail, p.cook(0, "胡萝卜浓汤"), "材料不足再煮浓汤")
	check(p.items(7) == {"胡萝卜浓汤": 1}, "烹饪失败不应增加餐桌成品")

	# 人物编号、菜谱无效均为原子失败。
	for bad_who in [-1, 5, 6, 7, 8]:
		_expect_fail(p, before_fail, p.cook(bad_who, "胡萝卜浓汤"), "cook 人物编号 %d" % bad_who)
	for bad_recipe in ["", "钻石", "胡萝卜", "浓汤"]:
		_expect_fail(p, before_fail, p.cook(0, bad_recipe), "cook 无效菜谱 [%s]" % bad_recipe)

	# 别人包里的材料不能拿来给本人做饭，失败时不扣任何人材料。
	var shortage = Pantry.new()
	shortage.money = 10000
	check(shortage.buy(0, "面粉"), "准备 1 份面粉")
	check(shortage.buy(0, "鸡蛋"), "准备 1 份鸡蛋")
	check(shortage.buy(1, "牛奶"), "牛奶放在人物 1 包里")
	var shortage_before: Dictionary = shortage.dump()
	_expect_fail(shortage, shortage_before, shortage.cook(0, "姜饼"), "缺面粉且不能借用他人牛奶")
	check(shortage.items(0) == {"面粉": 1, "鸡蛋": 1}, "失败后本人材料应保留")
	check(shortage.items(1) == {"牛奶": 1}, "失败后他人材料应保留")
	check(shortage.items(7).is_empty(), "失败后餐桌不应有成品")

	# 跨本人→公共包→冰箱补足，且按顺序优先消耗前面容器。
	var spread = Pantry.new()
	spread.money = 10000
	check(spread.buy(0, "面粉"), "本人 1 份面粉")
	check(spread.buy(0, "鸡蛋"), "本人 1 份鸡蛋")
	check(spread.buy(0, "牛奶"), "本人 1 份牛奶")
	check(spread.buy(1, "面粉"), "公共包 1 份面粉")
	check(spread.buy(1, "牛奶") and spread.buy(1, "牛奶"), "公共包 2 份牛奶")
	check(spread.buy(2, "面粉") and spread.buy(2, "面粉"), "冰箱 2 份面粉")
	check(spread.buy(2, "鸡蛋") and spread.buy(2, "鸡蛋"), "冰箱 2 份鸡蛋")
	check(spread.transfer(1, 5, "面粉") and spread.transfer(1, 5, "牛奶") and spread.transfer(1, 5, "牛奶"), "材料存入公共包")
	check(spread.transfer(2, 6, "面粉") and spread.transfer(2, 6, "面粉"), "面粉存入冰箱")
	check(spread.transfer(2, 6, "鸡蛋") and spread.transfer(2, 6, "鸡蛋"), "鸡蛋存入冰箱")
	check(spread.items(0) == {"面粉": 1, "鸡蛋": 1, "牛奶": 1}, "本人备料")
	check(spread.items(5) == {"面粉": 1, "牛奶": 2}, "公共包备料")
	check(spread.items(6) == {"胡萝卜": 2, "牛奶": 1, "面粉": 2, "鸡蛋": 2}, "冰箱备料")
	check(spread.cook(0, "姜饼"), "跨容器做姜饼应成功")
	check(spread.items(0).is_empty(), "姜饼应先用光本人材料")
	check(spread.items(5) == {"牛奶": 2}, "姜饼只从公共包补 1 份面粉，不动公共包牛奶")
	check(spread.items(6) == {"胡萝卜": 2, "牛奶": 1, "面粉": 2, "鸡蛋": 2}, "本人和公共包够用时不消耗冰箱")
	check(spread.items(7) == {"姜饼": 1}, "姜饼应上餐桌")

	# 本人和公共包不够时继续向冰箱取材。
	var fallback = Pantry.new()
	fallback.money = 10000
	check(fallback.buy(0, "胡萝卜"), "本人 1 份胡萝卜")
	check(fallback.transfer(0, 5, "胡萝卜"), "胡萝卜存入公共包")
	check(fallback.cook(0, "胡萝卜浓汤"), "公共包补 1 份、冰箱补 1 份胡萝卜和 1 份牛奶")
	check(fallback.items(5).is_empty(), "公共包胡萝卜应耗尽")
	check(fallback.items(6) == {"胡萝卜": 1}, "冰箱应剩 1 份胡萝卜、牛奶耗尽")
	check(fallback.items(7) == {"胡萝卜浓汤": 1}, "公共包+冰箱混合浓汤应上桌")

	# 仅公共包或仅冰箱也能独立完成烹饪。
	var public_only = Pantry.new()
	public_only.money = 10000
	check(public_only.buy(0, "草莓") and public_only.buy(0, "牛奶"), "准备草莓牛奶")
	check(public_only.transfer(0, 5, "草莓") and public_only.transfer(0, 5, "牛奶"), "材料放公共包")
	check(public_only.cook(4, "草莓牛奶"), "仅公共包也应能烹饪")
	check(public_only.items(5).is_empty() and public_only.items(7) == {"草莓牛奶": 1}, "公共包草莓牛奶结果")
	check(public_only.items(6) == {"胡萝卜": 2, "牛奶": 1}, "公共包烹饪不动冰箱")

	var fridge_only = Pantry.new()
	check(fridge_only.cook(0, "胡萝卜浓汤"), "仅用初始冰箱做浓汤")
	check(fridge_only.items(7) == {"胡萝卜浓汤": 1}, "仅冰箱浓汤上桌")

	# 连续烹饪：成品按份累加；不同成品共用餐桌且不设容量。
	var many = Pantry.new()
	many.money = 10000
	check(many.cook(0, "胡萝卜浓汤"), "第一份浓汤")
	check(many.buy(0, "胡萝卜") and many.buy(0, "胡萝卜") and many.buy(0, "牛奶"), "准备第二份浓汤")
	check(many.cook(0, "胡萝卜浓汤"), "第二份浓汤")
	check(many.buy(0, "草莓") and many.buy(0, "牛奶"), "准备草莓牛奶")
	check(many.cook(0, "草莓牛奶"), "第一份草莓牛奶")
	check(many.items(7) == {"胡萝卜浓汤": 2, "草莓牛奶": 1}, "餐桌应累加不同成品")
	check(many.items(6).is_empty(), "初始冰箱材料已在第一份浓汤用完")

	# 大数量烹饪不设上限，且材料完全耗尽后清键。
	var batch = Pantry.new()
	batch.money = 100000
	for i in 60:
		check(batch.buy(0, "草莓"), "批量备草莓 %d" % i)
		check(batch.buy(0, "牛奶"), "批量备牛奶 %d" % i)
	for i in 60:
		check(batch.cook(0, "草莓牛奶"), "批量做草莓牛奶 %d" % i)
	check(batch.items(0).is_empty(), "批量烹饪后材料键应清空")
	check(batch.items(7) == {"草莓牛奶": 60}, "批量成品无容量上限")


func _test_eat() -> void:
	var p = Pantry.new()
	p.money = 10000
	check(p.buy(0, "苹果") and p.buy(3, "鲜鱼"), "准备可食用物品")

	# 随身包、他人包、冰箱、餐桌均可按容器编号食用。
	check(p.eat(0, "苹果"), "吃人物 0 的苹果应成功")
	check(p.error == "", "食用成功后 error 应为空")
	check(p.items(0).is_empty(), "吃完后包内应清空")
	check(p.eat(3, "鲜鱼"), "吃人物 3 的鲜鱼应成功")
	check(p.items(3).is_empty(), "人物 3 鲜鱼应清空")
	check(p.eat(6, "牛奶"), "可直接吃冰箱里的牛奶")
	check(p.items(6) == {"胡萝卜": 2}, "冰箱牛奶应少一份")
	check(p.buy(0, "牛奶") and p.transfer(0, 6, "牛奶"), "补一份牛奶回冰箱")
	check(p.cook(0, "胡萝卜浓汤"), "用剩余冰箱做浓汤")
	check(p.eat(7, "胡萝卜浓汤"), "吃餐桌上的浓汤应成功")
	check(p.items(7).is_empty(), "吃完浓汤餐桌应为空")

	# 多份逐份减，最后一份删除键。
	var q = Pantry.new()
	q.money = 10000
	check(q.buy(0, "热可可") and q.buy(0, "热可可"), "准备两份热可可")
	check(q.transfer(0, 7, "热可可") and q.transfer(0, 7, "热可可"), "热可可放餐桌")
	check(q.eat(7, "热可可"), "吃第一份热可可")
	check(q.items(7) == {"热可可": 1}, "应剩一份热可可")
	check(q.eat(7, "热可可"), "吃第二份热可可")
	check(q.items(7).is_empty(), "两份吃完应无零值键")

	# 花束是礼物，不能吃；失败不改状态，但可正常转交。
	var gift = Pantry.new()
	check(gift.buy(0, "花束"), "买花束")
	var before: Dictionary = gift.dump()
	_expect_fail(gift, before, gift.eat(0, "花束"), "吃花束")
	check(gift.items(0) == {"花束": 1}, "拒食花束应保留物品")
	check(gift.transfer(0, 1, "花束"), "花束仍可转交")
	check(gift.items(1) == {"花束": 1}, "花束应送达人物 1")

	# 容器无效、物品不存在、空容器均失败且状态不变。
	var guard = Pantry.new()
	guard.money = 10000
	check(guard.buy(0, "鸡蛋"), "准备鸡蛋")
	var guard_before: Dictionary = guard.dump()
	for bad_box in [-1, 8, 99]:
		_expect_fail(guard, guard_before, guard.eat(bad_box, "鸡蛋"), "eat 容器编号 %d" % bad_box)
	for missing_item in ["", "苹果", "钻石", "胡萝卜浓汤"]:
		_expect_fail(guard, guard_before, guard.eat(0, missing_item), "eat 不存在的物品 [%s]" % missing_item)
	check(guard.items(0) == {"鸡蛋": 1}, "多次失败后鸡蛋应还在")

	# 吃完最后一份后再吃失败且不产生负数。
	check(guard.eat(0, "鸡蛋"), "吃掉鸡蛋")
	var empty_before: Dictionary = guard.dump()
	_expect_fail(guard, empty_before, guard.eat(0, "鸡蛋"), "空包再吃鸡蛋")

	# 三道菜成品都可食用。
	for recipe in REQUIRED_RECIPES:
		var meal = Pantry.new()
		meal.money = 100000
		var needs: Dictionary = Pantry.RECIPES[recipe]
		for ingredient in needs:
			for i in int(needs[ingredient]):
				check(meal.buy(0, str(ingredient)), "为 %s 准备 %s" % [recipe, str(ingredient)])
		check(meal.cook(0, recipe), "制作 " + recipe)
		check(meal.eat(7, recipe), "食用 " + recipe)
		check(meal.items(7).is_empty(), recipe + " 食用后餐桌应清空")


func _test_save_restore() -> void:
	var p = Pantry.new()
	p.money = 10000
	check(p.buy(0, "苹果") and p.buy(0, "苹果") and p.buy(0, "花束"), "准备存档物品")
	check(p.buy(1, "面粉") and p.buy(1, "牛奶") and p.buy(2, "草莓") and p.buy(2, "茶叶"), "准备更多存档物品")
	check(p.transfer(1, 5, "牛奶"), "公共包存档物品")
	check(p.transfer(2, 6, "茶叶"), "冰箱存档物品")
	check(p.transfer(0, 3, "花束"), "转交给人物 3")
	check(p.cook(0, "胡萝卜浓汤"), "餐桌存档成品")

	var saved: Dictionary = p.dump()
	check(saved.has("version") and saved.has("money") and saved.has("boxes"), "dump 应含版本、金钱和 8 个容器")
	check(saved["money"] == p.money, "dump 金钱应与实例一致")
	check(saved["boxes"] is Array and (saved["boxes"] as Array).size() == 8, "dump 应含 8 个容器")
	for box in ALL_BOXES:
		check(saved["boxes"][box] == p.items(box), "dump 容器 %d 应与 items 一致" % box)
	var saved_money: int = p.money

	# dump 返回值与实例隔离。
	var leak: Dictionary = p.dump()
	leak["money"] = 1
	leak["version"] = 999
	(leak["boxes"][0] as Dictionary)["苹果"] = 888
	(leak["boxes"] as Array).clear()
	check(p.money == saved_money, "修改 dump 金钱不应影响实例")
	check(p.items(0) == {"苹果": 2}, "修改 dump 容器不应影响实例")
	check(p.dump() == saved, "dump 返回值修改后重新 dump 应仍等于原快照")

	# 完整恢复并覆盖当前状态，多余的新物品不会残留。
	var target = Pantry.new()
	target.money = 0
	check(target.buy(4, "苹果") == false, "目标初始无钱")
	target.money = 500
	check(target.buy(4, "鲜鱼") and target.buy(4, "鲜鱼"), "目标先放一些原状态没有的物品")
	check(target.restore(saved), "恢复合法存档应成功")
	check(target.error == "", "恢复成功后 error 应为空")
	check(target.money == saved_money, "恢复后金钱应一致")
	check(target.dump() == saved, "恢复后整份状态应与快照一致")
	check(target.items(4).is_empty(), "恢复应彻底覆盖旧容器")

	# 同一快照重复读档幂等：不叠加金钱或物品。
	for i in 3:
		check(target.buy(4, "苹果"), "重复读档前制造变化 %d" % i)
		check(target.transfer(0, 4, "苹果"), "重复读档前转交变化 %d" % i)
		check(target.restore(saved), "重复读档第 %d 次" % i)
		check(target.money == saved_money, "重复读档金钱不叠加 %d" % i)
		check(target.items(0) == saved["boxes"][0], "重复读档容器 0 不叠加 %d" % i)
		check(target.items(4).is_empty(), "重复读档容器 4 不叠加 %d" % i)
		check(target.dump() == saved, "重复读档后快照完全一致 %d" % i)

	# 连续读档后再存再读仍稳定。
	var second: Dictionary = target.dump()
	check(target.restore(second) and target.dump() == saved, "再次以 dump 结果读档应稳定")

	# restore 深拷贝输入，外部事后再改快照不影响实例。
	var external: Dictionary = saved.duplicate(true)
	var deep_target = Pantry.new()
	check(deep_target.restore(external), "读档深拷贝测试")
	external["money"] = 1
	(external["boxes"][0] as Dictionary)["苹果"] = 777
	(external["boxes"] as Array).clear()
	check(deep_target.dump() == saved, "读档后修改输入不应影响实例")
	for box in ALL_BOXES:
		check(not is_same(deep_target.items(box), saved["boxes"][box]), "恢复后的容器不应引用快照字典 %d" % box)

	# 两个实例互不影响。
	var a = Pantry.new()
	var b = Pantry.new()
	check(a.restore(saved), "实例 A 读档")
	check(b.buy(0, "牛奶"), "实例 B 单独购买")
	check(a.dump() == saved and b.dump() != saved, "不同实例状态应独立")

	# 模拟 ConfigFile 使用的 Variant 文本往返（纯内存，不落盘）。
	var encoded: String = var_to_str(saved)
	var decoded: Variant = str_to_var(encoded)
	check(decoded is Dictionary, "存档应能写成 Variant 文本再读回")
	if decoded is Dictionary:
		var codec = Pantry.new()
		check(codec.restore(decoded), "Variant 文本往返后读档成功")
		check(codec.dump() == saved, "Variant 文本往返后状态一致")

	# 损坏存档：全部拒绝，error 为中文，且原状态完全不变。
	var corrupt_cases: Array = [
		["空字典", func(d: Dictionary) -> void: d.clear()],
		["缺版本", func(d: Dictionary) -> void: d.erase("version")],
		["版本过新", func(d: Dictionary) -> void: d["version"] = 2],
		["版本为零", func(d: Dictionary) -> void: d["version"] = 0],
		["版本为字符串", func(d: Dictionary) -> void: d["version"] = "1"],
		["版本为浮点", func(d: Dictionary) -> void: d["version"] = 1.0],
		["版本为布尔", func(d: Dictionary) -> void: d["version"] = true],
		["缺金钱", func(d: Dictionary) -> void: d.erase("money")],
		["缺容器", func(d: Dictionary) -> void: d.erase("boxes")],
		["多余顶层字段", func(d: Dictionary) -> void: d["extra"] = 1],
		["金钱为负", func(d: Dictionary) -> void: d["money"] = -1],
		["金钱为浮点", func(d: Dictionary) -> void: d["money"] = 10.0],
		["金钱为字符串", func(d: Dictionary) -> void: d["money"] = "10"],
		["金钱为布尔", func(d: Dictionary) -> void: d["money"] = true],
		["金钱为空", func(d: Dictionary) -> void: d["money"] = null],
		["容器不是数组", func(d: Dictionary) -> void: d["boxes"] = {}],
		["容器少一个", func(d: Dictionary) -> void: (d["boxes"] as Array).pop_back()],
		["容器多一个", func(d: Dictionary) -> void: (d["boxes"] as Array).append({})],
		["容器元素不是字典", func(d: Dictionary) -> void: (d["boxes"] as Array)[0] = []],
		["容器元素为空", func(d: Dictionary) -> void: (d["boxes"] as Array)[3] = null],
		["未知物品", func(d: Dictionary) -> void: (d["boxes"][0] as Dictionary)["钻石"] = 1],
		["非字符串物品键", func(d: Dictionary) -> void: (d["boxes"][0] as Dictionary)[0] = 1],
		["数量为零", func(d: Dictionary) -> void: (d["boxes"][0] as Dictionary)["苹果"] = 0],
		["数量为负", func(d: Dictionary) -> void: (d["boxes"][0] as Dictionary)["苹果"] = -2],
		["数量为浮点", func(d: Dictionary) -> void: (d["boxes"][0] as Dictionary)["苹果"] = 1.0],
		["数量为字符串", func(d: Dictionary) -> void: (d["boxes"][0] as Dictionary)["苹果"] = "2"],
		["数量为布尔", func(d: Dictionary) -> void: (d["boxes"][0] as Dictionary)["苹果"] = true],
		["数量为空", func(d: Dictionary) -> void: (d["boxes"][0] as Dictionary)["苹果"] = null],
		["容器中有坏项和好项", func(d: Dictionary) -> void:
			(d["boxes"][5] as Dictionary)["牛奶"] = 1
			(d["boxes"][5] as Dictionary)["钻石"] = 3],
	]
	for case in corrupt_cases:
		var label: String = case[0]
		var corrupt: Dictionary = _corrupt(saved, case[1])
		var guard = Pantry.new()
		check(guard.restore(saved), "损坏测试前装入基准状态：" + label)
		var before_bad: Dictionary = guard.dump()
		_expect_fail(guard, before_bad, guard.restore(corrupt), "损坏存档 " + label)
		check(guard.dump() == saved, "损坏存档后原状态应完整保留：" + label)
		check(guard.restore(saved), "损坏拒绝后仍可读入合法存档：" + label)
		check(guard.dump() == saved, "修复读档后状态恢复：" + label)

	# 重复损坏输入不会叠加错误状态；成功后 error 清空。
	var bad: Dictionary = _corrupt(saved, func(d: Dictionary) -> void: d["money"] = -1)
	var guard2 = Pantry.new()
	check(not guard2.restore(bad), "重复损坏读档第一次应失败")
	check(not guard2.restore(bad), "重复损坏读档第二次应失败")
	check(_has_chinese(guard2.error), "重复损坏后仍应有中文提示")
	var guard2_before: Dictionary = guard2.dump()
	check(not guard2.restore(bad), "重复损坏读档第三次应失败")
	check(guard2.dump() == guard2_before, "重复损坏读档不改动初始状态")
	check(guard2.restore(saved) and guard2.error == "", "重复损坏后成功读档应清空 error")

	# 合法但结构不同的状态：空存档、非初始金钱、成品和所有物品名都可恢复。
	var minimal: Dictionary = {
		"version": 1,
		"money": 0,
		"boxes": [{}, {}, {}, {}, {}, {}, {}, {}],
	}
	var blank = Pantry.new()
	check(blank.restore(minimal), "最小合法空存档应可恢复")
	check(blank.money == 0 and blank.dump() == minimal, "最小合法空存档恢复一致")
	(blank.items(0) as Dictionary).clear()
	check(blank.items(0).is_empty(), "空容器读取安全")

	var all_items: Dictionary = {}
	for item in Pantry.PRICES:
		all_items[item] = 1
	for recipe in Pantry.RECIPES:
		all_items[recipe] = 2
	var boxes: Array = [{}, {}, {}, {}, {}, {}, {}, {}]
	boxes[7] = all_items
	var full: Dictionary = {"version": 1, "money": 123456, "boxes": boxes}
	var full_target = Pantry.new()
	check(full_target.restore(full), "含全部已知物品与成品的大存档应可恢复")
	check(full_target.items(7) == all_items and full_target.money == 123456, "大存档恢复内容正确")
	check(full_target.restore(full) and full_target.dump() == full, "大存档重复读取不重复计数")
