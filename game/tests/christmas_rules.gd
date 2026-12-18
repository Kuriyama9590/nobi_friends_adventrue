extends SceneTree

## 圣诞小屋「回家记忆」的无窗口回归，覆盖 res://christmas/memory.gd。
## 约定：id 0..4 = Nobi、Bobo、Bibi、Banban、Yesbi；food 0 = 星星饼干，1 = 草莓。
## share(id, food) 表示把第一口给 id，返回它递给的伙伴；id 记为已喂，last_food(id) 记这一口。
## 只使用 user:// 下带进程号的临时存档，结束时删除。

const MEMORY_PATH := "res://christmas/memory.gd"
const COOKIE := 0
const STRAWBERRY := 1
const NAMES := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]

## 十对分食：给第一口后，它把同一块递给谁（行 id，列 food）。
const SHARE_TO := [
	[1, 2],  # Nobi：饼干给 Bobo，草莓给 Bibi
	[2, 3],  # Bobo：饼干给 Bibi，草莓给 Banban
	[3, 4],  # Bibi：饼干给 Banban，草莓给 Yesbi
	[4, 0],  # Banban：饼干给 Yesbi，草莓给 Nobi
	[0, 1],  # Yesbi：饼干给 Nobi，草莓给 Bobo
]

var checks := 0
var failed := 0
var Memory: Script
var temp_paths: Array[String] = []
var serial := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func label(id: int) -> String:
	return "%s(%d)" % [NAMES[id], id]


func new_memory():
	return Memory.new()


func _initialize() -> void:
	if not ResourceLoader.exists(MEMORY_PATH):
		check(false, "缺少 %s，等待主会话实现" % MEMORY_PATH)
		_finish()
		return
	Memory = load(MEMORY_PATH)
	if Memory == null or not Memory.can_instantiate():
		check(false, "%s 无法加载或不可实例化" % MEMORY_PATH)
		_finish()
		return
	_check_share_table()
	_check_last_food()
	_check_outfit_bits()
	_check_removal_keeps_memory()
	_check_independence()
	_check_save_load()
	_finish()


func _finish() -> void:
	_cleanup()
	print("Christmas rules: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func _check_share_table() -> void:
	for id in 5:
		for food in 2:
			var memory = new_memory()
			var partner: int = memory.share(id, food)
			var expected: int = SHARE_TO[id][food]
			var bite := "饼干" if food == COOKIE else "草莓"
			check(partner == expected,
				"%s 的第一口%s 应递给 %s，实际返回 %d"
					% [label(id), bite, label(expected), partner])
			check(partner != id, "%s 不会把第一口留给自己（%s）" % [label(id), bite])
			check(memory.last_food(id) == food,
				"%s 的第一口%s 记为最后一次食物" % [label(id), bite])
			for other in 5:
				if other == id or other == partner:
					continue
				check(memory.last_food(other) == -1,
					"给 %s 分食不会写 %s 的食物记忆" % [label(id), label(other)])
				check(not memory.knows(other),
					"给 %s 分食不会让 %s 直接满足两种体验" % [label(id), label(other)])


func _check_last_food() -> void:
	var memory = new_memory()
	for id in 5:
		check(memory.last_food(id) == -1, "%s 初始 last_food 为 -1" % label(id))
	check(memory.share(0, COOKIE) == 1, "Nobi 先吃饼干，递给 Bobo")
	check(memory.last_food(0) == COOKIE, "Nobi 记住饼干")
	check(memory.share(0, STRAWBERRY) == 2, "Nobi 再吃草莓，改递给 Bibi")
	check(memory.last_food(0) == STRAWBERRY, "重复分食只更新最后一次，不叠层")
	check(memory.share(0, STRAWBERRY) == 2, "同一口重复喂，伙伴不变")
	check(memory.last_food(0) == STRAWBERRY, "同一口重复喂，记忆不变")
	check(not memory.knows(0), "只喂过、没穿过，还不算两种都体验")


func _check_outfit_bits() -> void:
	var memory = new_memory()
	for id in 5:
		check(memory.outfit(id) == 0, "%s 初始没有衣饰" % label(id))
		check(not memory.knows(id), "%s 初始没有回忆" % label(id))
	memory.wear(2, true, false)
	check(memory.outfit(2) == 1, "只戴帽子，outfit 为 1")
	check(not memory.knows(2), "只戴帽子还没喂过，不算两种都体验")
	memory.wear(2, false, true)
	check(memory.outfit(2) == 2, "只围围巾，outfit 为 2（帽子已取下）")
	memory.wear(2, true, true)
	check(memory.outfit(2) == 3, "帽子与围巾叠穿，outfit 为 3")
	memory.wear(2, true, false)
	check(memory.outfit(2) == 1, "从叠穿取下围巾，只留帽子")
	memory.wear(2, false, true)
	check(memory.outfit(2) == 2, "从叠穿取下帽子，只留围巾")
	memory.wear(2, false, false)
	check(memory.outfit(2) == 0, "衣饰可以全部取下")
	check(memory.last_food(2) == -1, "换装不会写入食物记忆")


func _check_removal_keeps_memory() -> void:
	var memory = new_memory()
	memory.wear(3, true, false)
	check(not memory.knows(3), "Banban 只穿过，还没喂过")
	memory.share(3, COOKIE)
	check(memory.knows(3), "喂过且穿过，Banban 记住两种体验")
	memory.wear(3, false, false)
	check(memory.outfit(3) == 0, "Banban 取下全部衣饰")
	check(memory.knows(3), "移除衣饰不会抹掉回忆")
	check(memory.last_food(3) == COOKIE, "移除衣饰不会清掉食物记忆")
	memory.wear(3, true, true)
	check(memory.knows(3), "重新穿上仍保留回忆")

	var fed_first = new_memory()
	fed_first.share(4, STRAWBERRY)
	check(not fed_first.knows(4), "Yesbi 只喂过，还没穿过")
	fed_first.wear(4, false, true)
	check(fed_first.knows(4), "先喂后穿同样算两种都体验")

	var untouched = new_memory()
	untouched.wear(1, false, false)
	check(not untouched.knows(1), "从未穿上时，空 wear 不记为穿过")


func _check_independence() -> void:
	var memory = new_memory()
	memory.share(0, COOKIE)
	memory.wear(0, true, true)
	check(memory.knows(0), "Nobi 的记忆只来自自己")
	for other in [2, 3, 4]:
		check(memory.last_food(other) == -1,
			"喂 Nobi 不会写 %s 的食物记忆" % label(other))
		check(memory.outfit(other) == 0,
			"给 Nobi 穿衣不会动 %s 的衣饰" % label(other))
		check(not memory.knows(other),
			"Nobi 的回忆不会并给 %s" % label(other))
	check(memory.outfit(1) == 0, "喂 Nobi 不会给 Bobo 穿上衣饰")

	memory.share(2, STRAWBERRY)
	memory.wear(4, false, true)
	check(memory.last_food(0) == COOKIE, "后来喂 Bibi 不会改 Nobi 的食物记忆")
	check(memory.outfit(0) == 3, "后来给 Yesbi 穿衣不会改 Nobi 的衣饰")
	check(memory.knows(0), "Nobi 的回忆仍完整")
	check(memory.last_food(2) == STRAWBERRY, "Bibi 只记住自己的草莓")
	check(memory.outfit(2) == 0, "Bibi 没有跟着穿上衣饰")
	check(not memory.knows(2), "Bibi 缺衣饰回忆，不算两种都体验")
	check(memory.outfit(4) == 2, "Yesbi 只戴了自己的围巾")

	var a = new_memory()
	var b = new_memory()
	a.share(0, COOKIE)
	a.wear(0, true, false)
	check(b.last_food(0) == -1, "两个记忆实例互不串数据（食物）")
	check(b.outfit(0) == 0, "两个记忆实例互不串数据（衣饰）")
	check(not b.knows(0), "两个记忆实例互不串数据（回忆）")


func _check_save_load() -> void:
	var path := _temp_path("snapshot")
	var memory = new_memory()
	memory.share(0, STRAWBERRY)
	memory.share(3, COOKIE)
	memory.wear(0, true, true)
	memory.wear(3, false, true)
	var saved: bool = memory.save_to(path)
	check(saved, "save_to 成功时返回 true")
	check(FileAccess.file_exists(path), "save_to 之后存档文件存在")
	if not FileAccess.file_exists(path):
		return

	var restored = new_memory()
	for id in 5:
		check(restored.last_food(id) == -1 and restored.outfit(id) == 0
			and not restored.knows(id), "新实例读取前为默认空记忆")
	var loaded: bool = restored.load_from(path)
	check(loaded, "load_from 成功时返回 true")
	for id in 5:
		check(restored.last_food(id) == memory.last_food(id),
			"重开后 %s 的食物记忆一致" % label(id))
		check(restored.outfit(id) == memory.outfit(id),
			"重开后 %s 的衣饰一致" % label(id))
		check(restored.knows(id) == memory.knows(id),
			"重开后 %s 的回忆状态一致" % label(id))
	check(restored.last_food(0) == STRAWBERRY, "重开后 Nobi 记得最后一次是草莓")
	check(restored.last_food(3) == COOKIE, "重开后 Banban 记得最后一次是饼干")
	check(restored.outfit(0) == 3, "重开后 Nobi 仍戴着帽子与围巾")
	check(restored.outfit(3) == 2, "重开后 Banban 仍戴着围巾")
	check(restored.knows(0) and restored.knows(3), "重开后两人的回忆都在")
	check(not restored.knows(1), "重开后没经历过的人仍是空记忆")

	restored.share(1, COOKIE)
	restored.wear(1, true, false)
	check(restored.load_from(path), "同一存档可以再次读取")
	check(restored.last_food(1) == -1 and restored.outfit(1) == 0,
		"再次读取会覆盖内存里的改动，回到存档快照")
	check(restored.last_food(0) == STRAWBERRY, "再次读取保留 Nobi 的记忆")

	var missing := _temp_path("missing")
	var fresh = new_memory()
	check(not fresh.load_from(missing), "读取不存在的存档返回 false")
	check(not FileAccess.file_exists(missing), "读取失败不会生成杂散文件")


func _temp_path(tag: String) -> String:
	serial += 1
	var path := "user://christmas_rules_%d_%d_%d_%s.sav" % [
		OS.get_process_id(), Time.get_ticks_usec(), serial, tag]
	temp_paths.append(path)
	return path


func _cleanup() -> void:
	for path in temp_paths:
		if not FileAccess.file_exists(path):
			continue
		var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if err != OK:
			check(false, "清理临时存档失败：%s（错误 %d）" % [path, err])
	temp_paths.clear()
