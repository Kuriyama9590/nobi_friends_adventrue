extends SceneTree
## 仅供临时项目副本使用。APPDATA、LOCALAPPDATA 均放在副本的
## game/builds/verify/snow-wallet-unified/ 下，运行前使用全新目录。

const Sim := preload("res://snow_street/life_state.gd")
const Life := preload("res://snow_street/life.tscn")
const Purse := preload("res://snow_street/carrot_purse.gd")
const Savings := preload("res://snow_street/family_savings.gd")
const Catalog := preload("res://snow_street/shop_catalog.gd")
const Arcade := preload("res://snow_street/arcade.gd")
const Furniture := preload("res://snow_street/family_furniture.gd")
const LIMIT := 9223372036854775807
var checks := 0
var failures := 0
var paths: Array
var prefix := ""


func _initialize() -> void:
	_run.call_deferred()


func _isolated() -> bool:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		return false
	var base := ProjectSettings.globalize_path("res://builds/verify/snow-wallet-unified").simplify_path().to_lower() + "/"
	for path: String in [OS.get_user_data_dir(), OS.get_environment("APPDATA"), OS.get_environment("LOCALAPPDATA")]:
		if not path.is_absolute_path() or not path.replace("\\", "/").simplify_path().to_lower().begins_with(base):
			return false
	return true


func _run() -> void:
	if not _isolated():
		printerr("SNOW_WALLET_UNIFIED isolation failed")
		quit(2)
		return
	prefix = "user://wallet_%d_%d_" % [OS.get_process_id(), Time.get_ticks_usec()]
	var district: Node = load("res://snow_street/district.scn").instantiate()
	paths = district.get_meta("paths").duplicate(true)
	district.free()
	await _entry(false)
	await _entry(true)
	_transactions()
	_errands()
	_first_course_retry()
	_migration()
	_corruption()
	_limits()
	print("SNOW_WALLET_UNIFIED checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok


func _balance(s: Sim, expected: int, label: String) -> void:
	_check(s.bag.money == expected and s.days.purse.coins == expected and Savings.balance(s, 1) == expected,
			"%s 预期 %d，背包 %d，钱包 %d" % [label, expected, s.bag.money, s.days.purse.coins])


func _fresh(unlocked := false) -> Sim:
	var s := Sim.new(paths)
	if unlocked:
		s.days.tale.key = "end"
		s.days.purse.unlock()
		s.story_seen = true
	return s


func _entry(daily: bool) -> void:
	var label := "日常" if daily else "故事"
	var game := Life.instantiate()
	game.set_process(false)
	game.eve.audio = false
	game.music.enabled = false
	game.chatter.enabled = false
	root.add_child(game)
	game.user_save = prefix + ("daily.cfg" if daily else "story.cfg")
	game.autosave.bind(game.user_save, daily)
	if daily:
		game.tale.begin_daily()
	else:
		game.tale.begin()
	var s: Sim = game.sim
	_check(s.days.tale.key == ("daily" if daily else "paper") and s.days.purse.unlocked == daily, label + "实际入口")
	_balance(s, 150, label + "仅一份本金")
	if not daily:
		_check(s.days.purse.first_course() == 0 and s.days.purse.kitchen_round() == 0
				and s.days.purse.game_finished("抓娃娃", 1, 0, 1, 1) == 0, "故事未开放额外奖励")
		_balance(s, 150, "锁定奖励不动本金")
	_check(s.bag.buy(0, "苹果", "红果篮") and s.bag.quantity(0, "苹果") == 1, label + "用本金买苹果")
	var manual := 150 - Catalog.price("红果篮", "苹果")
	_balance(s, manual, label + "购物实扣")
	game.autosave.begin(game, true)
	game.save_game()
	_check(FileAccess.file_exists(game.user_save), label + "手动写入")
	_check(s.bag.buy(0, "热可可", "雪灯便利店"), label + "自动档前买热可可")
	var auto_amount := manual - Catalog.price("雪灯便利店", "热可可")
	_balance(s, auto_amount, label + "自动档前")
	_check(game.autosave.flush(game), label + "实际自动保存")
	s.bag.money = 1
	_check(game.autosave.read(game, true) and game.autosave.loaded == game.user_save, label + "指定手动档")
	_balance(s, manual, label + "手动回读")
	_check(s.bag.quantity(0, "热可可") == 0 and s.days.purse.unlocked == daily, label + "手动档物品和解锁")
	_check(game.autosave.read(game) and game.autosave.loaded in game.autosave.auto_paths, label + "最近自动档")
	_balance(s, auto_amount, label + "自动回读")
	_check(s.bag.quantity(0, "热可可") == 1 and s.days.purse.unlocked == daily, label + "自动档物品和解锁")
	s.days.purse.unlock()
	_balance(s, auto_amount, label + "解锁不补发本金")
	_check(s.days.purse.kitchen_round() == 4, label + "回读后厨房练习")
	_balance(s, auto_amount + 4, label + "回读后奖励仍同步")
	game.autosave.active = false
	game.queue_free()
	await process_frame


func _transactions() -> void:
	var s := _fresh(true)
	s.bag.money = 7
	_balance(s, 7, "背包写入")
	s.days.purse.coins = 5
	_balance(s, 5, "钱包写入")
	s.arcade.tickets = 3
	for key: String in Savings.GOALS:
		var goal := s.days.savings.item(s, key)
		var available := 3 if key == "nightlight" else 5
		_check(goal.currency == (2 if key == "nightlight" else 1)
				and goal.left == maxi(0, goal.cost - available), "币种与差额 " + key)
	_check(not s.days.buy(s, "globe") and not s.days.purse.buy(0), "余额不足拒绝购买")
	_balance(s, 5, "买不起不扣")
	var counter := Arcade.new()
	counter.sim = s
	counter.station = "兑换台"
	counter.start()
	_check(s.arcade.tickets == 3 and not s.arcade.get("lamp", false), "奖券不够不兑换")
	_balance(s, 5, "不能拿币补奖券")
	s.arcade.tickets = 8
	s.bag.money = 46
	_check(s.days.buy(s, "globe") and "globe" in s.days.ledger.owned, "购买纪念品")
	_balance(s, 14, "纪念品实扣")
	_check(s.days.furniture.buy(s, Furniture.TRIM), "购买金边桌饰")
	_balance(s, 12, "软装实扣")
	_check(s.days.purse.buy(0) and s.days.purse.has(0), "购买冬装")
	_balance(s, 0, "冬装正好扣完")
	_check(not s.bag.buy(0, "苹果", "红果篮") and s.bag.quantity(0, "苹果") == 0, "奖券不能买苹果")
	_check(s.arcade.tickets == 8, "购物不扣券")
	counter.start()
	counter.start()
	_check(s.arcade.tickets == 2 and s.arcade.get("lamp", false), "兑换一次只扣六张券")
	# 独立兑换台不调用 setup()，播放器和两件场景道具都没有父节点。
	# 这里只释放本用例独立创建的节点，正式入口由 Life 场景树负责回收。
	for part: Node in [counter.track, counter.intro, counter.souvenir, counter.hockey_stage]:
		if part.get_parent() == null:
			part.free()
	counter.free()
	_balance(s, 0, "兑灯不动币")
	_check(s.days.purse.accept(0) and s.days.purse.game_finished("抓娃娃", 1, 0, 1, 1) == 2, "抓到蜂蜜熊")
	_balance(s, 2, "抓取奖励")
	_check(s.days.purse.claim() == 8 and s.days.purse.claim() == 0, "支线只领一次")
	_balance(s, 10, "支线奖励")
	_check(s.days.purse.first_course() == 2, "首尝奖励")
	_balance(s, 12, "首尝到账")
	var path := prefix + "tickets.cfg"
	var loaded := _fresh()
	_check(s.save_at(path) and loaded.read_at(path), "购买、奖励和奖券整档回读")
	_balance(loaded, 12, "回读奖励")
	_check(loaded.arcade.get("tickets") == 2 and loaded.arcade.get("lamp", false)
			and loaded.days.purse.has(0) and loaded.days.purse.cleared == 1, "券、灯、冬装和已领支线保留")


func _arrive(s: Sim, job: Dictionary) -> void:
	_check(s.days.accept(s, job.token), "接取委托 " + job.label)
	s.clear(s.selected)
	var place: Array = Sim.Plan.PLACES[job.place]
	s.actor().zone = place[0]
	s.actor().p = Vector2(place[1], place[2])
	s.actor().stair = -1.0


func _errands() -> void:
	for unlocked: bool in [false, true]:
		var s := _fresh(unlocked)
		var job: Dictionary = s.days.ledger.offers()[0]
		var reward := 11 if unlocked else 8
		_check(job.item == "" and job.pay == reward, "首封委托报价为基础八枚加解锁奖励")
		_arrive(s, job)
		_check(s.days.finish(s, s.selected, job.token), "实际交付委托")
		_balance(s, 150 + reward, "基础报酬与额外三枚各发一次")
		_check(not s.days.finish(s, s.selected, job.token) and s.days.ledger.total == 1, "拒绝重复交付")
		_balance(s, 150 + reward, "重交不重复结算")


# 按旧版 life v2 字段组装。只借用角色、日程等无关数据，两本账从字面量独立构造。
# 不经过 snapshot、save_at 或运行时余额 setter，损坏字段也保留原始类型。
func _legacy(money: Variant, coins: Variant, unlocked := true) -> ConfigFile:
	var s := _fresh(unlocked)
	var cfg := ConfigFile.new()
	cfg.set_value("life", "version", 2)
	cfg.set_value("life", "shop_plan", 2)
	for key in ["month", "year", "teams", "saved_teams", "selected", "people", "minutes", "date",
			"time", "done", "book", "tree_on", "dirt", "dirty_dishes", "story_seen", "greetings", "meeting", "story"]:
		cfg.set_value("life", key, s.get(key))
	var days := s.days.save()
	days.purse = {"version": 1, "unlocked": unlocked, "coins": coins, "owned": 1 if unlocked else 0,
			"quest": 1 if unlocked else -1, "ready": unlocked, "cleared": 1 if unlocked else 0}
	cfg.set_value("life", "days", days)
	cfg.set_value("life", "bag", {"version": 1, "money": money,
			"boxes": [{"苹果": 1}, {}, {}, {}, {}, {}, {"牛奶": 1}, {}]})
	cfg.set_value("life", "arcade", {"tickets": 7})
	return cfg


func _read_fixture(cfg: ConfigFile, s: Sim, name: String, valid: bool) -> bool:
	var path := prefix + name + ".cfg"
	if not _check(cfg.save(path) == OK, "写入原始样本 " + name):
		return false
	var raw := FileAccess.get_file_as_bytes(path)
	var before := s.snapshot().encode_to_text()
	var ok := s.read_at(path)
	_check(FileAccess.get_file_as_bytes(path) == raw, "读取不改原档 " + name)
	if not valid:
		_check(s.snapshot().encode_to_text() == before, "拒绝后整档不变 " + name)
	return _check(ok == valid, "原始档判定 " + name)


func _migration() -> void:
	var s := _fresh()
	var old := _legacy(83, 29)
	if not _read_fixture(old, s, "dual", true):
		return
	_balance(s, 112, "旧双余额一比一")
	_check(s.days.purse.has(0) and s.days.purse.quest == 1 and s.days.purse.ready
			and s.days.purse.cleared == 1 and s.arcade.get("tickets") == 7
			and s.bag.quantity(0, "苹果") == 1 and s.bag.quantity(6, "牛奶") == 1, "衣橱、支线、奖券和物品保留")
	_check(s.read_at(prefix + "dual.cfg"), "重读同一份旧档")
	_balance(s, 112, "重读旧档不累加")
	_check(s.days.purse.claim() == 8 and s.bag.buy(0, "热可可", "雪灯便利店"), "迁移后领奖与购物")
	_balance(s, 115, "迁移后收支")
	var path := prefix + "converted.cfg"
	_check(s.save_at(path), "迁移后另存")
	var disk := ConfigFile.new()
	if not _check(disk.load(path) == OK, "检查新档原始数据"):
		return
	var bag: Dictionary = disk.get_value("life", "bag")
	var days: Dictionary = disk.get_value("life", "days")
	_check(bag.version == 2 and days.purse.version == 2 and bag.money == 115 and days.purse.coins == 115,
			"两处新版本与余额相符")
	var other := _fresh()
	for i in 2:
		_check(other.read_at(path), "回读已迁移档 %d" % i)
		_balance(other, 115, "新档不重复合并")
		_check(other.days.purse.claim() == 0 and other.days.purse.cleared == 3, "已领支线不重发")
		_check(other.save_at(path), "新版再次保存")
	var equal := _legacy(20, 20)
	_read_fixture(equal, s, "equal", true)
	_balance(s, 40, "旧档同额也是两份")
	_read_fixture(_legacy(31, 0, false), s, "locked", true)
	_balance(s, 31, "未解锁旧档保留购物款")
	_check(not s.days.purse.unlocked and s.bag.buy(0, "苹果", "红果篮"), "未解锁旧档继续购物")
	_balance(s, 28, "旧档购物实扣")
	var early := _legacy(63, 0)
	var early_days: Dictionary = early.get_value("life", "days")
	early_days.erase("purse")
	early.set_value("life", "days", early_days)
	_read_fixture(early, s, "no_purse", true)
	_balance(s, 63, "无衣橱的早期家庭档只保留背包款")
	_check(s.days.purse.unlocked, "早期通关档补解锁")
	var first := _legacy(0, 0, false)
	first.set_value("life", "version", 1)
	first.erase_section_key("life", "days")
	_read_fixture(first, s, "v1", true)
	_balance(s, 0, "仅背包的零余额档不补本金")


func _corruption() -> void:
	var s := _fresh(true)
	_check(s.bag.buy(0, "苹果", "红果篮"), "拒档前保留已有交易")
	s.arcade.tickets = 13
	# 只降外层版本并删除 days，不能把缺少配套钱包的共享背包当成旧档。
	var downgraded := _legacy(32, 0, false)
	downgraded.set_value("life", "version", 1)
	downgraded.erase_section_key("life", "days")
	var shared_bag: Dictionary = downgraded.get_value("life", "bag")
	shared_bag.version = 2
	downgraded.set_value("life", "bag", shared_bag)
	_read_fixture(downgraded, s, "life_v1_bag_v2_no_days", false)
	_balance(s, 147, "拒绝缺少配套钱包的共享背包后保留原余额")
	var cases := {
		"negative_bag": _legacy(-1, 7), "float_bag": _legacy(5.5, 7), "string_bag": _legacy("5", 7),
		"negative_purse": _legacy(19, -1), "float_purse": _legacy(19, 1.5), "bool_purse": _legacy(19, true),
		"legacy_cap": _legacy(0, 10000), "locked_reward": _legacy(8, 1, false),
		"overflow": _legacy(LIMIT - 2, 3),
	}
	for name: String in cases:
		_read_fixture(cases[name], s, name, false)
	for name in ["mismatch", "only_bag_v2", "only_purse_v2", "no_purse_v2", "bad_boxes", "bad_owned",
			"missing_money", "missing_coins", "float_version", "bad_version", "negative_shared"]:
		var cfg := _legacy(32, 32)
		var bag: Dictionary = cfg.get_value("life", "bag")
		var days: Dictionary = cfg.get_value("life", "days")
		bag.version = 2
		days.purse.version = 2
		match name:
			"mismatch": days.purse.coins = 33
			"only_bag_v2": days.purse.version = 1
			"only_purse_v2": bag.version = 1
			"no_purse_v2": days.erase("purse")
			"bad_boxes": bag.boxes[0]["苹果"] = -1
			"bad_owned": days.purse.owned = 32
			"missing_money": bag.erase("money")
			"missing_coins": days.purse.erase("coins")
			"float_version": bag.version = 2.0
			"bad_version": days.purse.version = 3
			"negative_shared":
				bag.money = -1
				days.purse.coins = -1
		cfg.set_value("life", "bag", bag)
		cfg.set_value("life", "days", days)
		_read_fixture(cfg, s, name, false)
	_balance(s, 147, "整批拒档后余额不变")
	_check(s.days.purse.kitchen_round() == 4, "拒档后原钱包仍可领奖")
	_balance(s, 151, "拒档后引用仍同步")


func _first_course_retry() -> void:
	# 单测首尝结算，隔开厨房分食自身的餐具、日记和伙伴记录。
	var s := _fresh(true)
	var ledger := s.days.savings
	var dish := "胡萝卜浓汤"
	s.bag.money = Purse.MAX_COINS - 1
	var wave := s.days.wave
	_check(ledger.shared(s, dish) == 0, "只剩一枚容量时拒绝两枚首尝奖励")
	_balance(s, LIMIT - 1, "首尝失败不部分入账")
	_check(ledger.plates.is_empty() and s.days.wave == wave, "首尝失败不登记菜名、不递增 wave")
	_check(s.bag.buy(0, "苹果", "红果篮"), "买苹果腾出首尝奖励容量")
	_balance(s, LIMIT - 4, "购买后有足够容量")
	wave = s.days.wave
	_check(ledger.shared(s, dish) == 2, "原菜重试足额发奖")
	_balance(s, LIMIT - 2, "重试入账两枚")
	_check(ledger.plates == [dish] and s.days.wave == wave + 1, "首尝成功只登记一次、wave 只加一")
	# 此时仍能容纳两枚，重复领取必须由尝鲜簿拦截。
	_check(ledger.shared(s, dish) == 0, "容量充足仍不能重领同菜")
	_balance(s, LIMIT - 2, "同菜不重复入账")
	_check(ledger.plates == [dish] and s.days.wave == wave + 1, "重领不重复登记、不递增 wave")


func _limits() -> void:
	_check(Purse.MAX_COINS == LIMIT and Purse.LEGACY_MAX_COINS == 9999, "区分新版与旧版上限")
	var s := _fresh()
	_read_fixture(_legacy(150, 9999), s, "old_cap", true)
	_balance(s, 10149, "旧上限合并后不截断")
	_read_fixture(_legacy(LIMIT - 9999, 9999), s, "exact_cap", true)
	_balance(s, LIMIT, "合并恰好达到上限")
	var path := prefix + "limit.cfg"
	_check(s.save_at(path) and s.read_at(path), "最大余额整档回读")
	_balance(s, LIMIT, "最大余额精确保存")
	s.bag.money = LIMIT - 1
	var before := s.days.purse.save()
	_check(s.days.purse.first_course() == 0 and s.days.purse.claim() == 0
			and s.days.purse.save() == before, "空间不足整笔拒绝且保留待领奖励")
	_balance(s, LIMIT - 1, "不部分入账或绕回负数")
	s.bag.money = LIMIT - 8
	_check(s.days.purse.claim() == 8, "腾出空间后可领原支线奖励")
	_balance(s, LIMIT, "支线精确到上限")
	_check(s.bag.buy(0, "苹果", "红果篮"), "满额仍可消费")
	_balance(s, LIMIT - 3, "满额后正常扣款")
	var delivery := _fresh(true)
	var job: Dictionary = delivery.days.ledger.offers()[1]
	_check(job.item == "热可可" and job.pay == 17 and delivery.bag.buy(0, "热可可", "雪灯便利店"), "实购物品委托基础十四另加三枚")
	_arrive(delivery, job)
	delivery.bag.money = LIMIT - 16
	var guard := delivery.snapshot().encode_to_text()
	_check(not delivery.days.finish(delivery, 0, job.token) and delivery.snapshot().encode_to_text() == guard,
			"基础放得下但总额溢出时不扣货、不推进委托")
	_balance(delivery, LIMIT - 16, "拒绝委托不入账")
	delivery.bag.money = LIMIT - 17
	_check(delivery.days.finish(delivery, 0, job.token) and delivery.bag.quantity(0, "热可可") == 0
			and delivery.days.ledger.total == 1, "空间足够后原委托只扣一件")
	_balance(delivery, LIMIT, "委托合计恰好达到上限")
