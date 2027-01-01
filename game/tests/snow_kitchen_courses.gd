extends SceneTree
## 通用菜谱全量覆盖（03:54:46 版数据）：45 道菜单非蛋糕 + Finds 非蛋糕示例 +
## 8 做法暗黑 + 8 原料上限 + 35 食材混搭。真实控件 setup、InputEvent 进 _gui_input、
## release 回调计次、确认前不扣料。蛋糕专用接口（3 夹心蛋糕、2 Finds 蛋糕示例、
## 基础蛋糕胚/塌陷/水果杯救援）另列不跑。无 GPU、无存档、无账本写入。
const R = preload("res://snow_street/kitchen_recipes.gd")
const F = preload("res://snow_street/kitchen_finds.gd")
const Hands = preload("res://snow_street/kitchen_hands.gd")
const Course = preload("res://snow_street/kitchen_course.gd")
const Stove = preload("res://snow_street/kitchen_stove.gd")

const MIX_AT := Vector2(171, 68)
const SOURCE := Vector2(98, 68)
const DEST := Vector2(264, 68)
const PAN_AT := Vector2(163, 70)

var checks := 0
var failed := 0
var plays := {"Hands": 0, "Course": 0, "Stove": 0}
var events := 0
var entered := 0


func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", title)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_data_baseline()
	await _menu_sweep()
	await _finds_sweep()
	await _dark_sweep()
	await _max_and_mixes()
	print("snow_kitchen_courses ", checks, " checks, ", failed, " failures, ",
			plays, " board plays, ", events, " input events")
	if failed == 0:
		print("RESULT: PASS")
	quit(int(failed > 0))


func _data_baseline() -> void:
	check(R.MENU.size() == 48, "菜单恰 48 项 实际 %d" % R.MENU.size())
	check(R.METHODS.size() == 8, "做法恰 8 种 实际 %d" % R.METHODS.size())
	check(R.MATERIALS.size() == 35, "食材恰 35 种 实际 %d" % R.MATERIALS.size())
	var seen := {}
	for item in R.MATERIALS:
		seen[item] = 1
	check(seen.size() == 35, "食材清单无重复")
	var cakes := []
	for dish in R.MENU:
		if R.MENU[dish].size() > 2:
			cakes.append(dish)
	check(cakes == ["草莓奶油蛋糕", "可可夹心蛋糕", "胡萝卜蛋糕"],
			"夹心蛋糕恰 3 个（本轮剔除）" + str(cakes))
	check(F.CLUES.has("苹果夹心蛋糕") and F.CLUES.has("双层奶油蛋糕"), "Finds 蛋糕示例 2 条（剔除）")
	for dish in R.MENU:
		var plan: Dictionary = R.recipe(dish)
		check(R.valid(plan), "菜单配方合法 " + dish)
		check(R.resolve(plan).get("dish", "") == dish, "菜单配方解析 " + dish)


func _board_for(plan: Dictionary, stage: int) -> GDScript:
	# 镜像 kitchen_menu._together 的选板规则。
	if Hands.available(R.resolve(plan).get("dish", "")):
		return Hands
	if stage == 1 and plan.get("method", "") in ["煎炒", "蒸煮"]:
		return Stove
	return Course


func _pt(board: Control, at: Vector2) -> Vector2:
	return board.size * 0.5 + (at - board.WORK_SIZE * 0.5) * board._zoom()


func _touch(board: Control, at: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = pressed
	ev.position = _pt(board, at)
	events += 1
	board._gui_input(ev)


func _drag(board: Control, from: Vector2, to: Vector2, steps := 16) -> void:
	_touch(board, from, true)
	for i in range(1, steps + 1):
		var ev := InputEventScreenDrag.new()
		ev.index = 0
		ev.position = _pt(board, from.lerp(to, float(i) / steps))
		events += 1
		board._gui_input(ev)
	_touch(board, to, false)


func _tap(board: Control, at: Vector2) -> void:
	_touch(board, at, true)
	_touch(board, at, false)


func _mouse_drag(board: Control, from: Vector2, to: Vector2, steps := 8) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = _pt(board, from)
	events += 1
	board._gui_input(down)
	for i in range(1, steps + 1):
		var mo := InputEventMouseMotion.new()
		mo.button_mask = MOUSE_BUTTON_MASK_LEFT
		mo.position = _pt(board, from.lerp(to, float(i) / steps))
		events += 1
		board._gui_input(mo)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = _pt(board, to)
	events += 1
	board._gui_input(up)


func _play(plan: Dictionary, stage: int, hidden: bool, via_drag := "", mouse := false) -> void:
	entered += 1
	check(not plan.is_empty(), "_play 收到空计划 #%d" % entered)
	if plan.is_empty():
		return
	var cls := _board_for(plan, stage)
	var dish: String = R.resolve(plan).get("dish", "")
	var board: Control = cls.new()
	board.hidden_dish = hidden
	var note := Label.new()
	var snapshot_hash: int = plan.hash()
	var fired := [0]
	var cb := func() -> void: fired[0] += 1
	board.setup(plan, stage, {}, false, note, cb)
	root.add_child(board)
	await process_frame
	var label: String = "%s/%s/%d/%s" % [cls.resource_path.get_file().get_basename(),
			dish, stage, via_drag if via_drag != "" else ("mouse" if mouse else "tap")]
	check(board.recipe.hash() == snapshot_hash, "setup 复制不改原计划 " + label)
	if stage == 0:
		var taps: int = 3 if cls == Hands else plan.items.size()
		if via_drag == "slide":
			if taps > 4:
				_drag(board, board.station(0), board.station(3))
				_drag(board, board.station(4), board.station(taps - 1))
			else:
				_drag(board, board.station(0), board.station(taps - 1))
		elif mouse:
			_mouse_drag(board, board.station(0), board.station(taps - 1))
		else:
			for i in taps:
				_tap(board, board.station(i))
	elif stage == 1:
		if cls == Stove:
			if plan.method == "煎炒":
				if via_drag == "push":
					_drag(board, PAN_AT + Vector2(0, 40), PAN_AT + Vector2(0, 6), 6)
					_drag(board, PAN_AT + Vector2(0, 40), PAN_AT + Vector2(0, 6), 6)
				else:
					_tap(board, PAN_AT)
					_tap(board, PAN_AT)
			elif via_drag == "lid":
				_drag(board, DEST, SOURCE, 12)
				_drag(board, SOURCE, SOURCE + Vector2(0, -36), 6)
			else:
				_tap(board, DEST)
				_tap(board, SOURCE)
		elif via_drag == "stir":
			var edge := MIX_AT + Vector2(44, 0)
			_touch(board, edge, true)
			for i in range(1, 17):
				var ev := InputEventScreenDrag.new()
				ev.index = 0
				ev.position = _pt(board, MIX_AT + Vector2(44, 0).rotated(TAU * i / 16.0))
				events += 1
				board._gui_input(ev)
			_touch(board, edge, false)
		elif via_drag == "tray":
			_drag(board, SOURCE, DEST)
		elif plan.get("method", "") == "烘烤":
			_tap(board, SOURCE)
			_tap(board, DEST)
		elif plan.get("method", "") == "压模":
			for i in 3:
				_tap(board, board.station(i))
		else:
			for i in 4:
				_tap(board, MIX_AT)
	elif stage == 2:
		if plan.get("method", "") == "压模":
			for i in 3:
				if via_drag == "tray" and i == 0:
					_drag(board, SOURCE, DEST)
				else:
					_tap(board, SOURCE)
					_tap(board, DEST)
		elif via_drag == "tray":
			_drag(board, SOURCE, DEST)
		else:
			_tap(board, SOURCE)
			_tap(board, DEST)
	check(board._enough(), "点按完成 " + label)
	check(fired[0] == 1, "确认回调恰一次 " + label + " 实际 %d" % fired[0])
	_tap(board, SOURCE)
	check(fired[0] == 1 and board._enough(), "封板后事件被忽略 " + label)
	check(plan.hash() == snapshot_hash, "手势不改原配方 " + label)
	check(R.resolve(plan).get("dish", "") == dish, "解析稳定 " + label)
	check(note.text != "", "提示已刷新 " + label)
	if stage == 2:
		check("确认后才用料" in note.text, "确认前状态文案 " + label + " 「" + note.text + "」")
	var key: String = cls.resource_path.get_file().get_basename().trim_prefix("kitchen_").capitalize()
	plays[key] += 1
	board.queue_free()
	note.free()
	await process_frame


func _menu_sweep() -> void:
	var count := 0
	for dish in R.MENU:
		if R.MENU[dish].size() > 2:
			continue
		count += 1
		var plan: Dictionary = R.recipe(dish)
		for stage in 3:
			await _play(plan, stage, false)
	check(count == 45, "菜单非蛋糕恰 45 项 实际 %d" % count)


func _finds_sweep() -> void:
	var count := 0
	for name in F.CLUES:
		if name in ["苹果夹心蛋糕", "双层奶油蛋糕"]:
			continue
		var plan: Dictionary = F.example(name)
		check(not plan.is_empty() and R.valid(plan), "示例合法 " + name)
		count += 1
		for stage in 3:
			await _play(plan, stage, true)
	check(count == 36, "Finds 非蛋糕示例恰 36 条 实际 %d" % count)


func _dark_sweep() -> void:
	var darks := {
		"煮汤": {"鲜鱼": 1, "浓可可": 1},
		"煎炒": {"鲜鱼": 1, "肉桂": 1},
		"烘烤": {"奶油": 2},
		"压模": {"面粉": 1, "鲜鱼": 1},
		"搅打": {"鸡蛋": 1},
		"热饮": {"意面": 1},
		"蒸煮": {"海苔": 1},
		"拌装": {"鲜鱼": 1},
	}
	for method in darks:
		var plan: Dictionary = R.plan(method, darks[method])
		check(R.valid(plan), "暗黑组合合法 " + method)
		check(R.resolve(plan).get("dish", "") == R.DARK, "暗黑结果 " + method)
		for stage in 3:
			await _play(plan, stage, true)


func _max_and_mixes() -> void:
	var veg := {}
	for item in R.VEGETABLES:
		veg[item] = 6
	check(veg.size() == 8, "8 种原料齐备")
	var max_plan: Dictionary = R.plan("煮汤", veg)
	check(R.valid(max_plan), "8 原料×6 份合法")
	check(R.resolve(max_plan).get("dish", "") == "田园杂蔬汤", "上限计划有结果")
	for stage in 3:
		await _play(max_plan, stage, true)
	await _play(max_plan, 0, true, "slide")
	var groups := [
		["胡萝卜", "玉米", "香菇", "蘑菇", "白菜", "番茄", "南瓜"],
		["土豆", "草莓", "苹果", "蜜橘", "红提", "柚子", "面粉"],
		["糯米粉", "意面", "燕麦", "米饭", "麦穗吐司", "海苔", "茶叶"],
		["牛奶", "鸡蛋", "黄油", "奶油", "奶酪", "石磨豆浆", "鲜鱼"],
		["嫩豆腐", "浓可可", "肉桂", "咖喱块", "气泡水", "松子", "核桃仁"],
	]
	var union := {}
	for group in groups:
		var items := {}
		for item in group:
			items[item] = 1
		union.merge(items)
		var plan: Dictionary = R.plan("煮汤", items)
		check(R.valid(plan), "混搭合法 " + str(group))
		check(not R.resolve(plan).is_empty(), "混搭有计划 " + str(group))
		for stage in 3:
			await _play(plan, stage, true)
	check(union.size() == 35, "混搭覆盖全部 35 食材 实际 %d" % union.size())
	var covered := {}
	for dish in R.MENU:
		if R.MENU[dish].size() == 2:
			covered.merge(R.MENU[dish][1])
	for name in F.CLUES:
		if name not in ["苹果夹心蛋糕", "双层奶油蛋糕"]:
			covered.merge(F.example(name).items)
	for method in R.METHODS:
		for item in R.MATERIALS:
			var probe: Dictionary = R.plan(method, {item: 1})
			if not R.resolve(probe).is_empty():
				covered[item] = 1
	var missing: Array = R.MATERIALS.filter(func(x): return not covered.has(x))
	check(covered.size() == 35, "全路径合计覆盖 35 食材 实际 %d 缺 %s" % [covered.size(), str(missing)])
	await _drag_specials()


func _drag_specials() -> void:
	var soup: Dictionary = R.recipe("胡萝卜浓汤")
	# 与其余分节一致：先核计划有效，再进播放，避免连锁噪音。
	var specials := {
		"胡萝卜浓汤": soup,
		"缤纷沙拉": F.example("缤纷沙拉"),
		"香煎鲜鱼": F.example("香煎鲜鱼"),
		"蒸蛋羹": F.example("蒸蛋羹"),
		"牛奶面包": R.recipe("牛奶面包"),
		"手工小饼干": F.example("手工小饼干"),
		"海苔卷": R.recipe("海苔卷"),
		"苹果兔子": R.recipe("苹果兔子"),
	}
	for name in specials:
		check(not specials[name].is_empty() and R.valid(specials[name]),
				"专项计划有效 " + name)
	await _play(soup, 0, true, "slide")
	await _play(soup, 1, true, "stir")
	await _play(soup, 2, true, "tray")
	var salad: Dictionary = F.example("缤纷沙拉")
	await _play(salad, 1, true, "stir")
	var fish: Dictionary = F.example("香煎鲜鱼")
	await _play(fish, 1, false, "push")
	var steam: Dictionary = F.example("蒸蛋羹")
	await _play(steam, 1, false, "lid")
	var bread: Dictionary = R.recipe("牛奶面包")
	await _play(bread, 1, false, "tray")
	var cookie: Dictionary = F.example("手工小饼干")
	await _play(cookie, 2, false, "tray")
	var rolls: Dictionary = R.recipe("海苔卷")
	await _play(rolls, 0, false, "slide")
	var bunny: Dictionary = R.recipe("苹果兔子")
	await _play(bunny, 0, false, "", true)
