extends SceneTree
## 萝卜币衣橱账本 carrot_purse.gd 的无头单测。
## 纯内存逻辑，不读写文件、不联网、不打开窗口、不依赖其他脚本。
## 运行示例（仓库根 PowerShell，隔离 APPDATA 与日志）：
##   $work="$PWD\game\builds\verify\evening23\talePurse"
##   New-Item -ItemType Directory -Force "$work\appdata" | Out-Null
##   $env:APPDATA="$work\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_carrot_purse.log" --script res://tests/snow_carrot_purse.gd

const Purse := preload("res://snow_street/carrot_purse.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", msg)

func _has_chinese(text: String) -> bool:
	for i in text.length():
		var code: int = text.unicode_at(i)
		if code >= 0x4E00 and code <= 0x9FFF:
			return true
	return false

func _unlocked() -> RefCounted:
	var p = Purse.new()
	p.unlock()
	return p

func _bad_restore(target, base: Dictionary, mutate: Callable, label: String) -> void:
	var before: Dictionary = target.save()
	var bad: Dictionary = base.duplicate(true)
	mutate.call(bad)
	var result: bool = target.restore(bad)
	check(not result, "restore 拒绝 " + label)
	check(_has_chinese(target.error), "restore 中文错误 " + label)
	check(target.save() == before, "restore 失败不污染 " + label)

func run() -> void:
	_test_interface()
	_test_unlock_and_has()
	_test_buy()
	_test_accept_cancel()
	_test_check_bear()
	_test_game_finished_validation()
	_test_game_finished_rewards()
	_test_quest_ready()
	_test_errand_and_claim()
	_test_caps()
	_test_save_restore()
	print("snow_carrot_purse_check ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)

func _test_interface() -> void:
	var p = Purse.new()
	check(p is RefCounted, "继承 RefCounted")
	check(Purse.PRICE == 12, "PRICE 为 12")
	check(p.unlocked == false and p.coins == 0 and p.owned == 0, "初始解锁/金币/冬装默认值")
	check(p.quest == -1 and p.ready == false and p.cleared == 0, "初始支线/待交/已领位图默认值")
	check(p.error is String and p.error == "", "初始 error 为空字符串")
	check(Purse.CLOTHES == 5 and Purse.QUEST_COUNT == 3 and Purse.PRIZE_COUNT == 13, "规模常量")
	check(Purse.FIELDS == ["version", "unlocked", "coins", "owned", "quest", "ready", "cleared"], "存档字段列表")
	check(Purse.KINDS == ["抓娃娃", "气垫球", "双鼓舞台", "练习鼓", "选曲台"], "小游戏类型列表")
	var raw: Dictionary = p.save()
	check(raw == {"version": Purse.VERSION, "unlocked": false, "coins": 0, "owned": 0, "quest": -1, "ready": false, "cleared": 0}, "初始 save 内容完整")
	raw["coins"] = 999
	check(p.coins == 0, "外部改动 save 副本不影响实例")

func _test_unlock_and_has() -> void:
	var p = Purse.new()
	p.unlock()
	check(p.unlocked and p.coins == 0 and p.owned == 0, "unlock 只解锁不送币")
	check(p.error == "", "unlock 清空 error")
	for who in 5:
		check(not p.has(who), "刚解锁未拥有 %d" % who)
	check(not p.has(-1) and _has_chinese(p.error), "has(-1) 拒绝并报中文")
	check(not p.has(5) and _has_chinese(p.error), "has(5) 拒绝并报中文")
	check(not p.has(99) and _has_chinese(p.error), "has(99) 拒绝并报中文")
	var locked = Purse.new()
	check(not locked.has(0) and _has_chinese(locked.error), "未解锁 has 拒绝")
	check(locked.error != "" and not locked.unlocked and locked.coins == 0, "未解锁 has 拒绝不污染")
	check(locked.save() == {"version": Purse.VERSION, "unlocked": false, "coins": 0, "owned": 0, "quest": -1, "ready": false, "cleared": 0}, "未解锁 has 后状态不变")

func _test_buy() -> void:
	var locked = Purse.new()
	locked.coins = 50
	var locked_before: Dictionary = locked.save()
	check(not locked.buy(0), "未解锁不买")
	check(_has_chinese(locked.error), "未解锁 buy 报中文")
	check(locked.save() == locked_before, "未解锁 buy 不扣币")
	var p = _unlocked()
	p.coins = 30
	check(not p.buy(-1) and _has_chinese(p.error), "buy(-1) 拒绝")
	check(not p.buy(5) and _has_chinese(p.error), "buy(5) 拒绝")
	check(p.coins == 30 and p.owned == 0, "非法 who 不扣币")
	check(p.buy(0), "30 币买 0 号冬装成功")
	check(p.error == "" and p.coins == 18 and p.owned == 1, "扣 12 并记录 0 号位")
	check(p.has(0) and not p.has(1), "has 与 owned 对应")
	var before: Dictionary = p.save()
	check(not p.buy(0) and _has_chinese(p.error), "重复买 0 号拒绝")
	check(p.save() == before, "重复买不扣币不改状态")
	check(p.coins == 18, "买第二件前余额 18")
	check(p.buy(4), "买 4 号冬装成功")
	check(p.coins == 6 and p.owned == (1 | 16), "扣 12 并记录 4 号位")
	check(p.has(4) and not p.has(2), "has(4) 为真 has(2) 为假")
	check(not p.buy(1) and _has_chinese(p.error), "余额 6 不足拒绝")
	check(p.coins == 6 and p.owned == 17, "余额不足不扣币")
	p.coins = 11
	check(not p.buy(1) and p.coins == 11, "余额 11 不足拒绝")
	p.coins = 12
	check(p.buy(1) and p.coins == 0 and p.owned == 19, "恰好 12 枚可买且归零")
	# 逐只买齐五只共 60 枚。
	var full = _unlocked()
	full.coins = 60
	for who in 5:
		check(full.buy(who), "逐只购买 %d" % who)
		check(full.has(who), "买后拥有 %d" % who)
	check(full.coins == 0 and full.owned == 31, "五只买齐花 60 枚且位图为 31")
	check(not full.buy(2) and full.owned == 31, "买齐后重复买拒绝")
	# 非顺序购买不影响其他位。
	var single = _unlocked()
	single.coins = 12
	check(single.buy(3) and single.owned == 8 and single.coins == 0, "只买 3 号时位图为 8")
	check(single.has(3) and not single.has(0) and not single.has(1) and not single.has(2) and not single.has(4), "只拥有 3 号")

func _test_accept_cancel() -> void:
	var locked = Purse.new()
	check(not locked.accept(0) and _has_chinese(locked.error), "未解锁不能接支线")
	check(not locked.accept(1) and not locked.accept(2) and locked.quest == -1, "未解锁各支线都不能接")
	var p = _unlocked()
	check(not p.accept(-1) and _has_chinese(p.error), "accept(-1) 拒绝")
	check(not p.accept(3) and _has_chinese(p.error), "accept(3) 拒绝")
	check(p.quest == -1, "非法 id 不改变 quest")
	for id in 3:
		var q = _unlocked()
		check(q.accept(id), "接支线 %d" % id)
		check(q.quest == id and not q.ready and q.error == "", "接支线 %d 字段正确" % id)
		check(not q.accept(id) and _has_chinese(q.error), "已接 %d 时不能重接" % id)
		check(not q.accept((id + 1) % 3) and _has_chinese(q.error), "已接 %d 时不能接别的" % id)
		check(q.quest == id, "重接/误接后 quest 不变")
		q.cancel()
		check(q.quest == -1 and not q.ready and q.error == "", "cancel 清掉当前支线")
		check(q.accept(id) and q.quest == id, "cancel 后可再接 %d" % id)
		check(not q.accept(0) and _has_chinese(q.error), "cancel 后再接 %d 后不能接 0" % id)
	check(p.save() == {"version": Purse.VERSION, "unlocked": true, "coins": 0, "owned": 0, "quest": -1, "ready": false, "cleared": 0}, "非法 accept 后新实例状态未变")
	check(p.accept(0) and p.quest == 0 and p.error == "", "接到 0 号支线并清空 error")
	p.cancel()
	p.cancel()
	check(p.quest == -1 and not p.ready and p.error == "", "空手 cancel 幂等无害")
	# cancel 不动金币、冬装与已领位图。
	var rich = _unlocked()
	rich.coins = 24
	rich.buy(0)
	rich.cleared = 1 | 4
	rich.accept(1)
	rich.ready = true
	var before: Dictionary = rich.save()
	rich.cancel()
	check(rich.coins == 12 and rich.owned == 1 and rich.cleared == 5, "cancel 保留金币、冬装、已领位图")
	check(rich.quest == -1 and not rich.ready, "cancel 清掉进行中与待交")
	check(rich.error == "", "cancel 成功清空 error")
	check(rich.save() != before, "cancel 确实改变了存档中的支线字段")
	check(not rich.accept(2) and _has_chinese(rich.error), "已领过的 2 号不能再接")
	check(not rich.accept(0) and rich.quest == -1, "已领过的 0 号也不能再接")
	check(rich.accept(1) and rich.quest == 1, "未领过的 1 号仍可接")
	# 未解锁 cancel 不改动也不崩。
	var locked2 = Purse.new()
	locked2.cancel()
	check(locked2.quest == -1 and not locked2.ready and locked2.coins == 0, "未解锁 cancel 无副作用")

func _test_check_bear() -> void:
	var locked = Purse.new()
	locked.check_bear(true)
	check(locked.quest == -1 and not locked.ready, "未解锁 check_bear 无效")
	var p = _unlocked()
	p.check_bear(true)
	check(not p.ready and p.quest == -1 and p.error == "", "未接支线 check_bear 不置待交")
	p.accept(1)
	p.check_bear(true)
	check(not p.ready, "接了 1 号气垫球时 check_bear 不置待交")
	p.cancel()
	p.accept(2)
	p.check_bear(true)
	check(not p.ready, "接了 2 号双鼓时 check_bear 不置待交")
	check(not p.accept(0) and _has_chinese(p.error), "当前 2 号时不能直接接 0 号")
	p.cancel()
	check(p.accept(0), "接 0 号蜂蜜熊支线")
	p.check_bear(false)
	check(not p.ready and p.error == "", "没有蜂蜜熊时不置待交")
	p.check_bear(true)
	check(p.ready and p.quest == 0 and p.error == "", "接了 0 且持有蜂蜜熊则 ready")
	p.check_bear(false)
	check(p.ready, "达成后再次传入 false 不撤销 ready")
	p.check_bear(true)
	check(p.ready, "重复传入 true 保持 ready")
	# 已摆放等价于持有：主会话传 true 即 ready。
	var placed = _unlocked()
	placed.accept(0)
	placed.check_bear(true)
	check(placed.ready, "已摆放的蜂蜜熊也可置 ready")

func _test_game_finished_validation() -> void:
	var locked = Purse.new()
	var g = locked.game_finished("抓娃娃", 2, 0, 1, 1)
	check(g == 0 and locked.coins == 0, "未解锁 game_finished 返回 0 不加币")
	check(_has_chinese(locked.error), "未解锁 game_finished 报中文")
	var p = _unlocked()
	p.coins = 5
	var before: Dictionary = p.save()
	for kind in ["", "抓娃娃机", "气垫球 ", "电玩城", "兑换台", "合影亭", "双鼓", "basket"]:
		check(p.game_finished(kind, 2, 0, 1, -1) == 0, "非法 kind 拒绝：「%s」" % kind)
		check(_has_chinese(p.error), "非法 kind 报中文：「%s」" % kind)
		check(p.save() == before, "非法 kind 不污染：" + kind)
	check(p.game_finished("抓娃娃", -1, 0, 1, -1) == 0 and _has_chinese(p.error), "won 为负拒绝")
	check(p.game_finished("抓娃娃", Purse.MAX_TICKETS + 1, 0, 1, 1) == 0, "won 超上限拒绝")
	check(p.save() == before, "非法 won 不污染")
	for who in [-1, 5, 99]:
		check(p.game_finished("气垫球", 3, who, 1, -1) == 0 and _has_chinese(p.error), "非法 who %d 拒绝" % who)
		check(p.save() == before, "非法 who %d 不污染" % who)
	for mate in [-2, 5, 0]:
		# mate==0 与 who==0 相同视为非法；mate==who 任何情况都无效。
		check(p.game_finished("抓娃娃", 2, 0, mate, 1) == 0 and _has_chinese(p.error), "非法 mate %d 拒绝" % mate)
		check(p.save() == before, "非法 mate %d 不污染" % mate)
	for prize in [-2, 13, 99]:
		check(p.game_finished("抓娃娃", 2, 0, 1, prize) == 0 and _has_chinese(p.error), "prize %d 越界拒绝" % prize)
		check(p.save() == before, "prize %d 越界不污染" % prize)
	for prize in [null, "1", 1.0, true, false, [], {}]:
		check(p.game_finished("抓娃娃", 2, 0, 1, prize) == 0 and _has_chinese(p.error), "prize 类型 %s 拒绝" % [prize])
		check(p.save() == before, "prize 类型 %s 不污染" % [prize])
	# 抓娃娃中奖必须带 0..12 奖品；未获奖必须 prize -1，否则伪造。
	check(p.game_finished("抓娃娃", 2, 0, 1, -1) == 0 and _has_chinese(p.error), "抓中却缺 prize 拒绝")
	for prize in 13:
		check(p.game_finished("抓娃娃", 0, 0, 1, prize) == 0 and _has_chinese(p.error), "抓娃娃 0 券却带 prize %d 拒绝" % prize)
	check(p.save() == before, "抓娃娃 prize 关系非法不污染")
	for kind in ["气垫球", "双鼓舞台", "练习鼓", "选曲台"]:
		for prize in [0, 1, 12]:
			check(p.game_finished(kind, 3, 0, 1, prize) == 0 and _has_chinese(p.error), "%s 非抓娃娃不得带 prize %d" % [kind, prize])
			check(p.save() == before, "%s 带 prize %d 不污染" % [kind, prize])
	check(p.save() == before and p.error != "", "非法调用后状态原样且 error 非空")
	# 合法零奖券调用会清空 error，后续非法调用再写回。
	check(p.game_finished("练习鼓", 0, 0, -1, -1) == 0 and p.error == "", "合法 0 券清空 error")
	check(p.coins == 5, "合法 0 券不加币")
	# mate 可为 -1（独自游玩）。
	check(p.game_finished("气垫球", 3, 4, -1) == 4 and p.error == "", "mate=-1 单人游玩合法")
	# 队员有效范围 0..4 且不等于自己。
	var solo = _unlocked()
	for who in 5:
		var mate := (who + 1) % 5
		check(solo.game_finished("抓娃娃", 2, who, mate, 0) == 2, "who=%d mate=%d 合法" % [who, mate])
		check(solo.game_finished("抓娃娃", 2, who, -1, 12) == 2, "who=%d mate=-1 合法" % who)

func _test_game_finished_rewards() -> void:
	# 抓娃娃：中奖 +2，没中 +0。
	var p = _unlocked()
	check(p.game_finished("抓娃娃", 1, 0, -1, 0) == 2 and p.coins == 2, "抓娃娃 1 券 +2")
	check(p.game_finished("抓娃娃", 3, 0, 1, 7) == 2 and p.coins == 4, "抓娃娃 3 券仍 +2")
	check(p.game_finished("抓娃娃", 0, 0, 1, -1) == 0 and p.coins == 4 and p.error == "", "抓娃娃没中 +0")
	# 气垫球：赢（>=3 券）+4，输（0..2 券）+0。
	check(p.game_finished("气垫球", 3, 0, 1, -1) == 4 and p.coins == 8, "气垫球经典赢 3 券 +4")
	check(p.game_finished("气垫球", 5, 2, 3, -1) == 4 and p.coins == 12, "气垫球进阶赢 5 券 +4")
	check(p.game_finished("气垫球", 2, 0, 1, -1) == 0 and p.coins == 12, "气垫球输 2 券 +0")
	check(p.game_finished("气垫球", 1, 0, 1, -1) == 0 and p.coins == 12, "气垫球输 1 券 +0")
	check(p.game_finished("气垫球", 0, 0, 1, -1) == 0 and p.coins == 12, "气垫球输 0 券 +0")
	# 打鼓三种：拿到奖券 +4，0 券 +0。
	for kind in ["双鼓舞台", "练习鼓", "选曲台"]:
		var d = _unlocked()
		check(d.game_finished(kind, 1, 0, 1, -1) == 4 and d.coins == 4, "%s 1 券 +4" % kind)
		check(d.game_finished(kind, 8, 0, 1, -1) == 4 and d.coins == 8, "%s 8 券 +4" % kind)
		check(d.game_finished(kind, 0, 0, 1, -1) == 0 and d.coins == 8, "%s 0 券 +0" % kind)
	# 24 枚萝卜币可以买两件冬装（6 次抓娃娃中奖）。
	var rich = _unlocked()
	for i in 6:
		rich.game_finished("抓娃娃", 2, 0, -1, 3)
	check(rich.coins == 12 and rich.buy(0) and rich.coins == 0, "小游戏收入可兑换冬装")

func _test_quest_ready() -> void:
	# 0 号：抓中蜂蜜熊（1 号奖品）。
	var bear = _unlocked()
	check(bear.accept(0), "接 0 号")
	check(bear.game_finished("抓娃娃", 2, 0, 1, 0) == 2 and not bear.ready, "抓中 0 号雪兔不触发蜂蜜熊支线")
	check(bear.game_finished("抓娃娃", 2, 0, 1, 2) == 2 and not bear.ready, "抓中 2 号小企鹅不触发")
	check(bear.game_finished("抓娃娃", 0, 0, 1, -1) == 0 and not bear.ready, "没抓中不触发")
	check(bear.game_finished("抓娃娃", 2, 2, 4, 1) == 2 and bear.ready, "抓中 1 号蜂蜜熊置 ready（不限谁抓）")
	check(bear.quest == 0 and bear.ready, "0 号待交且 quest 保留")
	bear.game_finished("抓娃娃", 0, 0, 1, -1)
	check(bear.ready, "之后没抓中不撤销 ready")
	# 没接 0 号时抓中蜂蜜熊不自动接任务也不置 ready。
	var noquest = _unlocked()
	noquest.game_finished("抓娃娃", 2, 0, 1, 1)
	check(noquest.quest == -1 and not noquest.ready, "未接支线时抓中蜂蜜熊不置 ready")
	# 1 号：Nobi(0) 与 Bobo(1) 搭档对战气垫球完整结束（输也行）。
	var hk = _unlocked()
	check(hk.accept(1), "接 1 号")
	check(hk.game_finished("气垫球", 3, 0, 2, -1) == 4 and not hk.ready, "Nobi 与 Bibi 打赢不触发 Bobo 支线")
	check(hk.game_finished("气垫球", 3, 1, 0, -1) == 4, "Bobo 主玩家、Nobi 队友赢了")
	check(hk.ready and hk.quest == 1, "Nobi+Bobo 反向搭档也触发 1 号 ready")
	var hk2 = _unlocked()
	hk2.accept(1)
	check(hk2.game_finished("气垫球", 0, 0, 1, -1) == 0 and hk2.ready, "Nobi+Bobo 搭档输 0 券也 ready")
	var hk3 = _unlocked()
	hk3.accept(1)
	check(hk3.game_finished("气垫球", 2, 1, 0, -1) == 0 and hk3.coins == 0 and hk3.ready, "气垫球输 2 券不加币但 ready")
	var hk4 = _unlocked()
	hk4.accept(1)
	check(hk4.game_finished("气垫球", 5, 0, 1, -1) == 4 and hk4.ready, "进阶 5 券也 ready 且加 4")
	var hk5 = _unlocked()
	hk5.accept(1)
	hk5.game_finished("气垫球", 3, 0, -1, -1)
	check(not hk5.ready, "Nobi 单独打气垫球不触发")
	hk5.game_finished("气垫球", 3, 2, 3, -1)
	check(not hk5.ready, "其他搭档不触发 1 号")
	var hk6 = _unlocked()
	hk6.accept(1)
	hk6.game_finished("抓娃娃", 2, 0, 1, 1)
	check(not hk6.ready, "Nobi+Bobo 抓娃娃不触发气垫球支线")
	hk6.game_finished("双鼓舞台", 5, 0, 1, -1)
	check(not hk6.ready, "Nobi+Bobo 打双鼓不触发气垫球支线")
	# 2 号：Banban(3) 与 Yesbi(4) 在双鼓舞台合奏拿到奖券。
	var dr = _unlocked()
	check(dr.accept(2), "接 2 号")
	check(dr.game_finished("双鼓舞台", 0, 3, 4, -1) == 0 and not dr.ready, "双鼓舞台 0 券不触发 2 号")
	check(dr.game_finished("练习鼓", 8, 3, 4, -1) == 4 and not dr.ready, "练习鼓不触发 2 号")
	check(dr.game_finished("选曲台", 8, 3, 4, -1) == 4 and not dr.ready, "选曲台不触发 2 号")
	check(dr.game_finished("双鼓舞台", 8, 2, 4, -1) == 4 and not dr.ready, "Bibi+Yesbi 不合奏 2 号")
	check(dr.game_finished("双鼓舞台", 5, 3, 2, -1) == 4 and not dr.ready, "Banban+Bibi 不合奏 2 号")
	check(dr.game_finished("双鼓舞台", 5, 3, -1, -1) == 4 and not dr.ready, "Banban 单打双鼓不触发 2 号")
	check(dr.game_finished("双鼓舞台", 3, 4, 3, -1) == 4 and dr.ready, "Yesbi 主玩家、Banban 队友合奏有奖券触发 ready")
	var dr2 = _unlocked()
	dr2.accept(2)
	check(dr2.game_finished("双鼓舞台", 1, 3, 4, -1) == 4 and dr2.ready, "Banban+Yesbi 双鼓舞台 1 张奖券也 ready")
	dr2.game_finished("双鼓舞台", 0, 3, 4, -1)
	check(dr2.ready and dr2.quest == 2, "ready 后 0 券不撤销")
	# 打扫除跨支线不串。
	var mix = _unlocked()
	mix.accept(2)
	mix.game_finished("抓娃娃", 2, 3, 4, 1)
	mix.game_finished("气垫球", 5, 3, 4, -1)
	check(not mix.ready and mix.quest == 2, "其他项目成就不触发双鼓支线")
	var mix2 = _unlocked()
	mix2.accept(0)
	mix2.game_finished("气垫球", 5, 0, 1, -1)
	check(not mix2.ready and mix2.quest == 0, "气垫球不触发 0 号支线")
	mix2.check_bear(true)
	check(mix2.ready, "之后持有蜂蜜熊仍可达成 0 号")
	mix2.cancel()
	mix2.accept(0)
	check(not mix2.ready, "取消重接后旧 ready 已清")
	mix2.check_bear(true)
	check(mix2.ready, "重接后持有蜂蜜熊可再达成 0 号")

func _test_errand_and_claim() -> void:
	var locked = Purse.new()
	check(locked.errand() == 0 and _has_chinese(locked.error) and locked.coins == 0, "未解锁 errand 无结果")
	check(locked.claim() == 0 and _has_chinese(locked.error), "未解锁 claim 无结果")
	var p = _unlocked()
	check(p.errand() == 3 and p.coins == 3 and p.error == "", "首次委托 +3")
	check(p.errand() == 3 and p.coins == 6, "再次真实委托再 +3")
	check(p.errand() == 3 and p.coins == 9, "第三次委托 +3")
	check(p.coins == 9 and not p.buy(0) and p.coins == 9, "9 枚不够买冬装")
	check(p.errand() == 3 and p.coins == 12 and p.buy(1) and p.coins == 0 and p.has(1), "4 次委托攒 12 枚可买冬装")
	# 没有可交付支线时 claim 拒绝。
	check(p.claim() == 0 and _has_chinese(p.error), "无支线时 claim 拒绝")
	check(p.coins == 0 and p.cleared == 0, "空 claim 不加币不记位图")
	# 已接未达成不可领。
	check(p.accept(0), "接 0 号准备交付")
	check(p.claim() == 0 and _has_chinese(p.error), "未达成 claim 拒绝")
	check(p.coins == 0 and p.quest == 0 and p.cleared == 0 and not p.ready, "未达成 claim 不改变状态")
	# 达成后 claim 加 8、清 quest 与 ready、记位图。
	p.game_finished("抓娃娃", 2, 0, -1, 1)
	check(p.ready and p.coins == 2, "抓中蜂蜜熊后 ready 且已有 2 枚")
	check(p.claim() == 8 and p.coins == 10 and p.error == "", "交付 0 号 +8")
	check(p.quest == -1 and not p.ready and p.cleared == 1, "交付后清 quest 与 ready 并记 0 号位")
	check(p.save() == {"version": Purse.VERSION, "unlocked": true, "coins": 10, "owned": 2, "quest": -1, "ready": false, "cleared": 1}, "交付后存档字段正确")
	check(p.claim() == 0 and _has_chinese(p.error), "重复 claim 拒绝")
	check(p.coins == 10 and p.cleared == 1, "重复 claim 不加币")
	check(not p.accept(0) and _has_chinese(p.error), "已领 0 号不得重接")
	var again = _unlocked()
	again.cleared = 1
	check(not again.accept(0) and _has_chinese(again.error), "已领位图阻止再接 0 号")
	check(again.quest == -1 and again.cleared == 1, "拒绝重接不改 quest/cleared")
	# 三条各奖 8，可依次接、达、领。
	var all = _unlocked()
	all.accept(0)
	all.check_bear(true)
	check(all.claim() == 8 and all.coins == 8, "0 号领 8")
	check(all.accept(1), "领完 0 号可接 1 号")
	all.game_finished("气垫球", 3, 0, 1, -1)
	check(all.claim() == 8 and all.coins == 20, "1 号再领 8（含气垫球奖励 4）")
	all.cancel()
	check(all.accept(2), "接 2 号")
	all.game_finished("双鼓舞台", 5, 3, 4, -1)
	check(all.claim() == 8 and all.coins == 32, "2 号再领 8（含打鼓奖励 4）")
	check(all.cleared == 7 and all.quest == -1 and not all.ready, "三条领完位图 7 且清空")
	for id in 3:
		check(not all.accept(id) and _has_chinese(all.error), "清过不得重接 %d" % id)
	check(all.coins == 32, "重复接拒绝不改金币")
	check(all.errand() == 3 and all.coins == 35, "委托独立于支线照常给 3")
	# 领完 32 枚 + 委托可买下多件冬装。
	check(all.buy(0) and all.coins == 23, "买 0 号后余 23")
	check(all.buy(1) and all.coins == 11, "买 1 号后余 11")
	check(not all.buy(2) and _has_chinese(all.error), "余 11 买 2 号不够")
	check(all.errand() == 3 and all.coins == 14 and all.buy(2) and all.coins == 2, "再做一次委托凑够买第 3 件")
	check(all.owned == 7 and all.has(0) and all.has(1) and all.has(2) and not all.has(3), "冬装位图与 has 对应")
	# cancel 暂放支线后重新接仍可达成并领。
	var drop = _unlocked()
	drop.accept(0)
	drop.check_bear(true)
	drop.cancel()
	check(drop.coins == 0 and not drop.ready and drop.quest == -1 and drop.cleared == 0, "cancel 不改金币/位图/待交")
	check(drop.accept(0), "cancel 后可再接 0 号")
	check(not drop.ready, "重接后清掉旧 ready 需重新达成")
	drop.check_bear(true)
	check(drop.ready and drop.claim() == 8, "重新达成后可交付")

func _test_caps() -> void:
	var p = _unlocked()
	check(Purse.LEGACY_MAX_COINS == 9999 and Purse.MAX_COINS == 9223372036854775807, "旧档和共用余额上限")
	p.coins = 9999
	check(p.errand() == 3 and p.coins == 10002 and p.save().version == 2, "越过旧上限后按 v2 保存")
	# 每局独立接约，避免上一局留下的 ready 掩盖这次是否达成。
	for game in [[0, "抓娃娃", 2, 0, -1, 1], [1, "气垫球", 3, 0, 1, -1], [2, "双鼓舞台", 1, 3, 4, -1]]:
		for room in [1, 0]:
			var wallet = _unlocked()
			wallet.coins = Purse.MAX_COINS - room
			var label := "%s 剩余空间 %d" % [game[1], room]
			check(wallet.accept(game[0]) and not wallet.ready, label + " 接约后尚未达成")
			var expected: Dictionary = wallet.save()
			expected.ready = true
			check(wallet.game_finished(game[1], game[2], game[3], game[4], game[5]) == 0 and _has_chinese(wallet.error) and wallet.save() == expected, label + " 溢出不入账，仅标记支线达成")
			check(wallet.claim() == 0 and _has_chinese(wallet.error) and wallet.save() == expected, label + " 奖励仍待领")
			wallet.coins = Purse.MAX_COINS - 8
			check(wallet.claim() == 8 and wallet.coins == Purse.MAX_COINS and wallet.cleared == (1 << int(game[0])) and wallet.quest == -1 and not wallet.ready, label + " 腾出空间后领取约定奖励")
	var lost = _unlocked()
	lost.coins = Purse.MAX_COINS
	check(lost.accept(1) and not lost.ready, "满额时接下气垫球邀约")
	var after_loss: Dictionary = lost.save()
	after_loss.ready = true
	check(lost.game_finished("气垫球", 0, 0, 1) == 0 and lost.error == "" and lost.save() == after_loss, "满额输球也达成邀约，无入账错误")
	check(p.accept(0), "准备蜂蜜熊支线")
	for room in [2, 1, 0]:
		p.coins = Purse.MAX_COINS - room
		var before_job: Dictionary = p.save()
		check(p.errand() == 0 and _has_chinese(p.error) and p.save() == before_job, "委托溢出整笔拒绝，剩余空间 %d" % room)
	p.coins = Purse.MAX_COINS - 2
	check(p.game_finished("抓娃娃", 2, 0, -1, 1) == 2 and p.coins == Purse.MAX_COINS and p.ready, "刚好入账并达成支线")
	p.coins = Purse.MAX_COINS - 4
	var pending: Dictionary = p.save()
	check(p.claim() == 0 and _has_chinese(p.error) and p.save() == pending, "支线奖励放不下时保持待领")
	check(p.kitchen_round() == 4 and p.coins == Purse.MAX_COINS, "厨房奖励恰好入账")
	pending = p.save()
	check(p.first_course() == 0 and _has_chinese(p.error) and p.save() == pending, "新菜奖励溢出拒绝")
	check(p.kitchen_round() == 0 and _has_chinese(p.error) and p.save() == pending, "厨房奖励溢出拒绝")
	p.coins = Purse.MAX_COINS - 8
	check(p.claim() == 8 and p.coins == Purse.MAX_COINS and p.cleared == 1 and p.quest == -1 and not p.ready, "腾出空间后领取完整奖励")
	check(p.claim() == 0 and p.cleared == 1 and p.coins == Purse.MAX_COINS, "满额重领拒绝")
	var maxed = _unlocked()
	maxed.coins = Purse.MAX_COINS
	check(maxed.claim() == 0 and maxed.cleared == 0, "无支线满币 claim 仍拒绝")
	check(maxed.buy(0) and maxed.coins == Purse.MAX_COINS - 12 and maxed.has(0), "满币可正常购买")
	check(maxed.errand() == 3 and maxed.coins == Purse.MAX_COINS - 9, "满币购买后可再赚币")
	# 劳保：巨大奖券数也接受（只是不按奖券数发币）。
	var big = _unlocked()
	check(big.game_finished("气垫球", Purse.MAX_TICKETS, 0, -1) == 4 and big.coins == 4, "奖券上限内正常结算")

func _test_save_restore() -> void:
	var t = _unlocked()
	var base: Dictionary = {"version": Purse.VERSION, "unlocked": true, "coins": 10, "owned": 4, "quest": 2, "ready": true, "cleared": 1}
	check(t.restore(base), "合法存档可还原")
	check(t.unlocked and t.coins == 10 and t.owned == 4 and t.quest == 2 and t.ready and t.cleared == 1, "还原字段一致")
	check(t.error == "", "成功读档清空 error")
	var legal_edges: Array = [
		{"version": 1, "unlocked": false, "coins": 0, "owned": 0, "quest": -1, "ready": false, "cleared": 0},
		{"version": 1, "unlocked": true, "coins": 0, "owned": 0, "quest": -1, "ready": false, "cleared": 0},
		{"version": 1, "unlocked": true, "coins": 9999, "owned": 31, "quest": -1, "ready": false, "cleared": 7},
		{"version": 2, "unlocked": false, "coins": 150, "owned": 0, "quest": -1, "ready": false, "cleared": 0},
		{"version": 2, "unlocked": true, "coins": Purse.MAX_COINS, "owned": 31, "quest": -1, "ready": false, "cleared": 7},
		{"version": 1, "unlocked": true, "coins": 0, "owned": 31, "quest": 0, "ready": false, "cleared": 6},
		{"version": 1, "unlocked": true, "coins": 0, "owned": 0, "quest": 1, "ready": true, "cleared": 5},
		{"version": 1, "unlocked": true, "coins": 7, "owned": 16, "quest": 2, "ready": true, "cleared": 3},
	]
	for edge in legal_edges:
		check(t.restore(edge), "边界合法存档：" + str(edge))
		check(t.save() == edge, "边界字段原样保存：" + str(edge))
	# 读档后可继续按规则使用。
	check(t.restore(base), "重新读入 base")
	check(t.claim() == 8 and t.coins == 18 and t.cleared == 5, "读到待交 2 号可交付 +8 并记 2 号位")
	check(t.buy(0) and t.coins == 6 and t.owned == 5 and t.has(0) and t.has(2) and not t.has(1), "读档后买 0 号冬装保留已有 2 号位")
	check(t.restore(base) and t.save() == base, "读档可覆盖回 base")
	# 非字典与缺字段/多字段。
	check(not t.restore([]) and _has_chinese(t.error), "非字典数组拒绝")
	check(not t.restore(null) and _has_chinese(t.error), "null 拒绝")
	check(not t.restore("save") and _has_chinese(t.error), "字符串拒绝")
	check(not t.restore(123) and _has_chinese(t.error), "整数拒绝")
	check(not t.restore(true) and _has_chinese(t.error), "布尔拒绝")
	check(t.save() == base, "非字典拒绝不污染")
	for field in Purse.FIELDS:
		_bad_restore(t, base, func(d): d.erase(field), "缺字段 " + field)
	_bad_restore(t, base, func(d): d.erase("version"), "缺 version")
	_bad_restore(t, base, func(d): d["extra"] = 1, "多字段")
	_bad_restore(t, base, func(d): d["version"] = 3, "未知钱包版本")
	_bad_restore(t, base, func(d): d["version"] = "1", "version 字符串")
	_bad_restore(t, base, func(d): d["version"] = 1.0, "version 浮点")
	# unlocked 类型。
	for bad_bool in [0, 1, "true", null, 1.0]:
		_bad_restore(t, base, func(d): d["unlocked"] = bad_bool, "unlocked 类型 " + str(bad_bool))
	# coins 类型与范围。
	for bad_value in [-1, Purse.LEGACY_MAX_COINS + 1, 100000, "10", 10.0, true, false, null]:
		_bad_restore(t, base, func(d): d["coins"] = bad_value, "coins 非法 " + str(bad_value))
	# owned 类型与范围。
	for bad_value in [-1, 32, 33, 99, 6.0, "5", true, false, null]:
		_bad_restore(t, base, func(d): d["owned"] = bad_value, "owned 非法 " + str(bad_value))
	# quest 类型与范围。
	for bad_value in [-2, 3, 99, "-1", 1.0, true, false, null]:
		_bad_restore(t, base, func(d): d["quest"] = bad_value, "quest 非法 " + str(bad_value))
	# ready 类型。
	for bad_bool in [0, 1, "true", null, 1.0]:
		_bad_restore(t, base, func(d): d["ready"] = bad_bool, "ready 类型 " + str(bad_bool))
	# cleared 类型与范围。
	for bad_value in [-1, 8, 9, 99, 3.0, "1", true, false, null]:
		_bad_restore(t, base, func(d): d["cleared"] = bad_value, "cleared 非法 " + str(bad_value))
	# 状态关系校验。
	var locked_base: Dictionary = {"version": 1, "unlocked": false, "coins": 0, "owned": 0, "quest": -1, "ready": false, "cleared": 0}
	for dirty in [
		{"coins": 1},
		{"owned": 1},
		{"owned": 31},
		{"quest": 0},
		{"quest": 2},
		{"ready": true},
		{"cleared": 1},
		{"cleared": 7},
		{"coins": 1, "quest": 0},
	]:
		_bad_restore(t, base, func(d): d.merge(locked_base, true); d.merge(dirty, true), "未解锁却有进度 " + str(dirty))
	_bad_restore(t, base, func(d): d["quest"] = -1, "ready=true 却 quest=-1")
	_bad_restore(t, base, func(d): d["quest"] = -1; d["cleared"] = 1, "ready=true 无当前支线（改 -1）")
	for id in 3:
		var dirty: Dictionary = base.duplicate(true)
		dirty["quest"] = id
		dirty["ready"] = true
		dirty["cleared"] = 1 << id
		# base 的待交为 2 号；当 id=2 时 ready 与位图齐全仍非法，因为当前支线已经领过。
		check(not t.restore(dirty) and _has_chinese(t.error), "当前支线 %d 已在 cleared 位图中拒绝" % id)
		check(t.save() == base, "当前支线重复位图拒绝不污染 %d" % id)
	var only_ready_no_quest: Dictionary = base.duplicate(true)
	only_ready_no_quest["quest"] = -1
	only_ready_no_quest["ready"] = true
	check(not t.restore(only_ready_no_quest) and _has_chinese(t.error), "直接传入无支线待交拒绝")
	check(t.save() == base, "状态关系非法不污染")
	# 已清过的 quest 可以重新读档但不允许重接。
	var after: Dictionary = {"version": 1, "unlocked": true, "coins": 13, "owned": 9, "quest": -1, "ready": false, "cleared": 7}
	check(t.restore(after), "清完三条的存档合法")
	check(not t.accept(0) and not t.accept(1) and not t.accept(2), "清过的三条读档后仍不可重接")
	# 失败后仍能恢复合法存档。
	check(t.restore(base), "失败多次后仍可合法读档")
	check(t.save() == base and t.error == "", "恢复 base 后字段一致且 error 清空")
	# 用读档伪造高金币也会被上限拦住。
	var too_rich: Dictionary = base.duplicate(true)
	too_rich["coins"] = 999999
	check(not t.restore(too_rich) and _has_chinese(t.error) and t.save() == base, "伪造高金币拒绝且不污染")
