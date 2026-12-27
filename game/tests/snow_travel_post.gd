extends SceneTree
## D2 旅行商人独立复核（GLM-5.3 Flash 测试岗，只测不改生产）。
## 覆盖：周三行程判定与日历接线、真实便当换画守卫链（玄关距离/留饭/他人便当/
## 非随身/同天重申/全家一份/份数守恒/编号上限）、多周不同行程、拆包与重复、
## 过周不强制、邮戳折扣与跨日价、家庭拼图解锁与未领拒绝、整档存读与坏档。
## 证据只写 game/builds/verify/glm-days/travel-*；必须 --headless --audio-driver Dummy
## 且用户目录隔离在 travel-* 下，否则退出码 2。

const Sim := preload("res://snow_street/life_state.gd")
const Mail := preload("res://snow_street/family_mail.gd")
const Travel := preload("res://snow_street/travel_post.gd")
const Puzzle := preload("res://snow_street/family_puzzle.gd")
const Calendar := preload("res://snow_street/family_calendar.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Recipes := preload("res://snow_street/kitchen_recipes.gd")
const Catalog := preload("res://snow_street/shop_catalog.gd")
const Life := preload("res://snow_street/life.tscn")

const STAND := Vector2(11.13, 12.72)
const KITCHEN := Vector2(14.55, 2.05)

var mode := ""
var checks := 0
var failures := 0
var failures_log: Array = []
var key_count := 0
var mouse_count := 0
var touch_count := 0
var metrics := {}
var game: Node
var sim: Sim
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.get_slice("=", 1)
	if mode not in ["logic", "ui", "ui-touch"]:
		printerr("travel mode invalid: " + mode)
		quit(2)
		return
	var user := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var root_dir := ProjectSettings.globalize_path("res://builds/verify/glm-days").replace("\\", "/").to_lower()
	var isolated := user.contains(root_dir + "/travel-") and DisplayServer.get_name() == "headless" \
			and AudioServer.get_driver_name() == "Dummy"
	if not isolated:
		printerr("travel isolation failed: user=%s display=%s audio=%s" % [
			OS.get_user_data_dir(), DisplayServer.get_name(), AudioServer.get_driver_name()])
		quit(2)
		return
	var started := Time.get_ticks_msec()
	report = {
		"mode": mode,
		"godot_user_dir": OS.get_user_data_dir(),
		"display": DisplayServer.get_name(),
		"audio_driver": AudioServer.get_driver_name(),
		"prod_files": prod_inputs(),
		"metrics": metrics,
		"failures_detail": failures_log,
	}
	if mode == "logic":
		await logic_suite()
	elif mode == "ui":
		await ui_suite(false)
	else:
		await ui_suite(true)
	report["checks"] = checks
	report["failures"] = failures
	report["failures_detail"] = failures_log
	report["inputs"] = {"keys": key_count, "mouse": mouse_count, "touch": touch_count}
	report["elapsed_ms"] = Time.get_ticks_msec() - started
	var out := root_dir + "/travel-post/" + mode + ".json"
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	print("TRAVEL_POST mode=%s checks=%d failures=%d keys=%d mouse=%d touch=%d report=%s" % [
		mode, checks, failures, key_count, mouse_count, touch_count, out])
	quit(1 if failures > 0 else 0)


func prod_inputs() -> Array:
	var names := ["travel_post.gd", "family_mail.gd", "family_mail_menu.gd", "family_calendar.gd",
		"family_calendar_menu.gd", "family_puzzle.gd", "family_puzzle_menu.gd",
		"family_puzzle_print.gd", "winter_days.gd", "kitchen_book.gd", "life_menu.gd", "life.gd"]
	var rows: Array = []
	for name: String in names:
		var path := "res://snow_street/" + name
		var info := FileAccess.open(path, FileAccess.READ)
		if info == null:
			rows.append({"file": name, "error": "missing"})
			continue
		var buf := info.get_buffer(info.get_length())
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(buf)
		rows.append({"file": name, "sha256": hash.finish().hex_encode(), "bytes": buf.size()})
	return rows


func check(ok: bool, label: String, data: Variant = null) -> bool:
	checks += 1
	if ok:
		return true
	failures += 1
	failures_log.append({"n": checks, "fail": label, "data": data})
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


func unlock(stage: Sim) -> void:
	stage.days.tale.key = "end"
	stage.days.purse.unlock()
	stage.story_seen = true
	stage.story = 0.0
	stage.meeting = false


func buy_material(stage: Sim, item: String) -> bool:
	if Catalog.KITCHEN_ORDER.has(item):
		return stage.days.kitchen.order(stage, item)
	for shop: String in Catalog.SHOPS:
		if Catalog.sells(shop, item):
			return stage.bag.buy(stage.selected, item, shop)
	return false


func stock(stage: Sim, needs: Dictionary) -> bool:
	var ok := true
	for item: String in needs:
		for i in int(needs[item]):
			ok = buy_material(stage, item) and ok
	return ok


func move_actor(stage: Sim, pos: Vector2) -> void:
	var a: Dictionary = stage.people[stage.selected]
	a.zone = 1
	a.stair = -1.0
	a.busy = ""
	a.tasks = []
	a.p = pos


func day_key(stage: Sim) -> int:
	return Diary.day(stage)


func goto_key(stage: Sim, key: int) -> void:
	stage.year = key / 10000
	stage.month = key / 100 % 100
	stage.date = key % 100


func advance_day(stage: Sim) -> void:
	goto_key(stage, Calendar.next_day(Diary.day(stage)))


func next_wednesday(key: int) -> int:
	for i in 9:
		if Travel.wednesday(key):
			return key
		key = Calendar.next_day(key)
	return 0


func advance_week(stage: Sim) -> void:
	goto_key(stage, next_wednesday(Calendar.next_day(Diary.day(stage))))


func make_bento(stage: Sim, dish: String, do_cut := false, box := "竹编盒", slot := 0) -> Dictionary:
	stock(stage, Recipes.recipe(dish).items)
	move_actor(stage, KITCHEN)
	var id: int = stage.days.kitchen.cook(stage, Recipes.recipe(dish))
	if id < 0:
		return {}
	if do_cut and not stage.days.kitchen.cut(id):
		return {}
	if not stage.days.kitchen.pack(stage, id, stage.selected, box, slot):
		return {}
	move_actor(stage, STAND)
	return stage.days.kitchen.packs.back()


func send_ok(stage: Sim, parcel: Dictionary, index: int) -> bool:
	return Travel.send(stage, stage.days.mail, index, parcel, Diary.day(stage))


## ───────────────────────── logic 模式 ─────────────────────────

func logic_suite() -> void:
	logic_wednesday()
	logic_guards()
	logic_weeks()
	logic_puzzle()
	logic_saves()


func logic_wednesday() -> void:
	var w := next_wednesday(20261224)
	check(w > 0 and Travel.wednesday(w), "能找到出发周三", w)
	check(Calendar.weekday(w) == 2, "旅商日与日历星期一致")
	var count := 0
	var key := w
	for i in 7:
		if Travel.wednesday(key):
			count += 1
		key = Calendar.next_day(key)
	check(count == 1, "每七天恰有一趟", count)
	for back in range(1, 7):
		var probe := w
		for k in back:
			probe = Calendar.next_day(probe)
		check(Travel.wednesday(probe) == (back == 7), "仅周三判定成立 back=%d" % back)
	check(Travel.next_visit(w + 1) == next_wednesday(Calendar.next_day(w)),
			"过周指向下一趟", Travel.next_visit(w + 1))
	check(Travel.wednesday(99991231) == false and Travel.next_visit(99991231) == 0,
			"末日没有下一趟")
	check(not Travel.wednesday(20260230), "坏日期不算旅商日")
	var jan := next_wednesday(20270101)
	check(jan > 0 and jan / 10000 == 2027, "跨年后仍有旅商日", jan)
	check(not Travel.wednesday(jan - 1) and Travel.wednesday(jan), "跨年前后判定正确")
	# 日历接线：信件在到件日出现在 day_info
	var s := fresh_sim()
	unlock(s)
	s.days.mail._add(s, "travel", 0, 3, "0")
	var today: int = Diary.day(s)
	var arrival := Calendar.next_day(today)
	var book: Calendar = Calendar.new()
	var letters_day: Array = book.day_info(s, arrival).letters
	check(letters_day.size() == 1, "到件日进日历信件点", letters_day)
	var letters_today: Array = book.day_info(s, today).letters
	check(letters_today.is_empty(), "寄出当天不在日历信件点")


func logic_guards() -> void:
	var g := fresh_sim()
	unlock(g)
	select_pair(g)
	goto_key(g, next_wednesday(20261224))
	var bento := make_bento(g, "煎蛋")
	check(not bento.is_empty() and g.days.kitchen.packs.size() == 1, "随身便当就绪",
			g.days.kitchen.packs)
	var today: int = Diary.day(g)
	# 非周三
	advance_day(g)
	move_actor(g, STAND)
	check(not send_ok(g, bento, 0) and g.days.mail.error == "商人每周三来，便当还在你身边。",
			"非周三拒绝", g.days.mail.error)
	goto_key(g, today)
	# 玄关距离
	move_actor(g, KITCHEN)
	check(not send_ok(g, bento, 0) and g.days.mail.error == "到玄关信袋前交便当吧。",
			"远离玄关拒绝", g.days.mail.error)
	move_actor(g, STAND + Vector2(1.2, 0))
	check(not Mail.near(g), "1.2 米外不再算到信袋前")
	move_actor(g, STAND + Vector2(1.0, 0))
	check(Mail.near(g), "1.0 米内算到信袋前")
	move_actor(g, STAND)
	# 曲目越界
	check(not send_ok(g, bento, -1) and g.days.mail.error == "这趟已经换过啦，挑另一张小画吧。",
			"画号 -1 拒绝")
	check(not send_ok(g, bento, 6) and g.days.mail.error == "这趟已经换过啦，挑另一张小画吧。",
			"画号 6 拒绝")
	# 便当不在随身袋
	check(not send_ok(g, {"id": bento.id, "who": g.selected, "box": "竹编盒", "slot": 0}, 0)
			and g.days.mail.error == "只用自己随身便当里的一格。", "伪造便当格拒绝")
	# 留饭
	stock(g, Recipes.recipe("煎蛋").items)
	move_actor(g, KITCHEN)
	var soup_id: int = g.days.kitchen.cook(g, Recipes.recipe("煎蛋"))
	check(g.days.kitchen.pack(g, soup_id, g.selected, "留饭", 0), "留饭装盒成功",
			g.days.kitchen.error)
	move_actor(g, STAND)
	check(not send_ok(g, g.days.kitchen.packs[1], 0)
			and g.days.mail.error == "只用自己随身便当里的一格。", "留饭拒绝")
	# 其他伙伴的便当
	g.people[4].p = KITCHEN + Vector2(0.4, 0.3)
	g.people[4].zone = 1
	stock(g, Recipes.recipe("煎蛋").items)
	move_actor(g, KITCHEN)
	var mate_id: int = g.days.kitchen.cook(g, Recipes.recipe("煎蛋"))
	var mate_packed: bool = g.days.kitchen.pack(g, mate_id, 4, "兔耳盒", 0)
	check(mate_packed, "伙伴便当装盒成功", {"id": mate_id, "err": g.days.kitchen.error})
	move_actor(g, STAND)
	if mate_packed:
		check(not send_ok(g, g.days.kitchen.packs[2], 0)
				and g.days.mail.error == "只用自己随身便当里的一格。", "他人便当拒绝")
	# 坏条目号
	var real_id: int = bento.id
	bento.id = -1
	check(not send_ok(g, bento, 0) and g.days.mail.error == "换一格便当吧。", "坏条目号拒绝")
	bento.id = real_id
	# 非上桌菜
	var plan_backup: Dictionary = g.days.kitchen.entries[real_id].plan
	g.days.kitchen.entries[real_id].plan = {"method": "煮汤", "items": {"石头": 1}}
	var fake_result: Dictionary = Recipes.resolve(g.days.kitchen.entries[real_id].plan)
	check(not send_ok(g, bento, 0) and g.days.mail.error == "这份便当不能带上路。",
			"非上桌菜拒绝", {"err": g.days.mail.error, "dish": fake_result.get("dish", ""),
			"sent": Travel.sent(g.days.mail, Diary.day(g)),
			"parcel": bento.duplicate(true), "entries": g.days.kitchen.entries.size()})
	g.days.kitchen.entries[real_id].plan = plan_backup
	# 未切多份菜
	var cake := make_bento(g, "基础蛋糕胚", true, "竹编盒", 1)
	check(not cake.is_empty(), "整只蛋糕可装一格")
	if not cake.is_empty():
		g.days.kitchen.entries[cake.id].cut = false
		check(not send_ok(g, cake, 0) and g.days.mail.error == "这份便当不能带上路。",
				"未切多份菜拒绝")
		g.days.kitchen.entries[cake.id].cut = true
	# 已分完
	var used_backup: int = g.days.kitchen.entries[real_id].used
	g.days.kitchen.entries[real_id].used = 1
	check(not send_ok(g, bento, 0) and g.days.mail.error == "这份便当不能带上路。",
			"已分完拒绝", {"err": g.days.mail.error,
			"used": g.days.kitchen.entries[real_id].used,
			"sent": Travel.sent(g.days.mail, Diary.day(g))})
	g.days.kitchen.entries[real_id].used = used_backup
	# 编号上限（放在首次成功换物前，当天还没寄出才能到达这一守卫）
	var serial_backup: int = g.days.mail.serial
	g.days.mail.serial = 2147483647
	check(not send_ok(g, bento, 0) and g.days.mail.error == "信袋编号已满，便当留在身边。",
			"编号上限拒绝", g.days.mail.error)
	g.days.mail.serial = serial_backup
	# 成功换物
	var packs_before: int = g.days.kitchen.packs.size()
	check(send_ok(g, bento, 0), "周三玄关交便当成功")
	check("换好啦。明天到信袋里收明信片和食材吧。" in g.message, "成功提示", g.message)
	check(g.days.kitchen.packs.size() == packs_before - 1, "只带走这一格")
	check(g.days.kitchen.entries[real_id].used == 1, "账本实扣一份")
	var row: Dictionary = g.days.mail.letters.front()
	check(String(row.type) == "travel" and int(row.sender) == 0 and int(row.owner) == g.selected
			and String(row.detail) == str(real_id) and not bool(row.opened)
			and int(row.date) == today and int(row.reply) == -1, "信件字段完整", row)
	var diary_ok := false
	for page_key: int in g.days.diary.pages:
		for line: Dictionary in g.days.diary.pages[page_key]["lines"]:
			if String(line["kind"]) == "信箱" and "煎蛋" in String(line["detail"]) \
					and Travel.TITLES[0] in String(line["detail"]):
				diary_ok = true
	check(diary_ok, "日记记换物与菜名画名")
	# 同天重申
	var bento2 := make_bento(g, "煎蛋", false, "竹编盒", 2)
	check(not bento2.is_empty(), "第二份便当就绪")
	check(not send_ok(g, bento2, 0) and g.days.mail.error == "这趟已经换过啦，挑另一张小画吧。",
			"同画同天重申拒绝")
	check(not send_ok(g, bento2, 1) and g.days.mail.error == "这一趟的饭盒已经带走了，下周三再见。",
			"同天第二格拒绝")
	# 全家一份
	g.select(4)
	move_actor(g, STAND)
	check(not send_ok(g, g.days.kitchen.packs[1], 1)
			and g.days.mail.error == "这一趟的饭盒已经带走了，下周三再见。", "全家周三只换一份")
	g.select(3)
	check(not Travel.available(g.days.mail, Diary.day(g)), "本周已换不再开放")
	check(not Travel.available(g.days.mail, Calendar.next_day(Diary.day(g))), "非周三不开放")


func select_pair(stage: Sim) -> void:
	for i in 5:
		stage.clear(i)
		stage.people[i].auto = true
		stage.people[i].zone = 1
		stage.people[i].p = Vector2(14.55, 2.05) + Vector2(i * 0.3, i * 0.1)
	stage.select(3)


func logic_weeks() -> void:
	var s := fresh_sim()
	unlock(s)
	select_pair(s)
	goto_key(s, next_wednesday(20261224))
	var stamped := 0
	for k in 6:
		var today: int = Diary.day(s)
		check(Travel.wednesday(today) and Travel.available(s.days.mail, today),
				"第 %d 周周三开放" % (k + 1))
		if k == 3:
			advance_week(s)
			check(not Travel.sent(s.days.mail, Diary.day(s))
					and Travel.available(s.days.mail, Diary.day(s)), "空过一周不强制")
			check(Travel.stamped(s.days.mail) == stamped, "空过一周不补发邮戳")
			today = Diary.day(s)
		var bento := make_bento(s, "煎蛋")
		check(not bento.is_empty(), "第 %d 周便当就绪" % (k + 1))
		if bento.is_empty():
			return
		check(send_ok(s, bento, k), "第 %d 周换第 %d 幅" % [k + 1, k + 1])
		var row := Travel.letter(s.days.mail, k)
		check(int(row.get("detail", "-1")) == bento.id and int(row.get("date", 0)) == today,
				"第 %d 周信件对应本次便当" % (k + 1), row)
		check(Travel.stamped(s.days.mail) == stamped, "未拆不计邮戳")
		move_actor(s, STAND)
		check(not s.days.mail.open(s, row.id) and s.days.mail.error == "明天才能送到。",
				"寄出当天拆包拒绝")
		advance_day(s)
		var basket: Dictionary = Mail.PARCELS[k][1]
		var arrived: bool = s.days.mail.open(s, row.id)
		var open_err: String = s.days.mail.error
		var fridge_ok := true
		for item: String in basket:
			fridge_ok = s.bag.quantity(6, item) >= int(basket[item]) and fridge_ok
		check(arrived and fridge_ok, "第 %d 周拆包入冰箱" % (k + 1),
				{"ok": arrived, "err": open_err, "basket": basket})
		stamped += 1
		check(Travel.stamped(s.days.mail) == stamped, "邮戳按已拆累计",
				{"want": stamped, "got": Travel.stamped(s.days.mail), "err": open_err})
		check(Puzzle.unlocked(s.days.mail, Puzzle.BASE_COUNT + k), "第 %d 幅拼图解锁" % (k + 1))
		check(not s.days.mail.open(s, row.id) and s.days.mail.error == "这份已经收下啦。",
				"重复拆包拒绝")
		check(not Travel.available(s.days.mail, Diary.day(s)), "拆包当天不是周三不开放")
		advance_week(s)
	check(Travel.stamped(s.days.mail) == 6, "六幅邮戳收齐")
	var full_price: int = Mail.price(0)
	check(s.days.mail.quote(s, 0) == full_price - 2, "周三已拆画订货减 2 元")
	var wallet: int = s.bag.money
	check(s.days.mail.order(s, 0, full_price - 2), "折价成交")
	check(s.bag.money == wallet - (full_price - 2), "按折价扣款")
	check(s.days.mail.letters.front().type == "parcel", "订货单入信袋")
	check(s.days.mail.unread(s) == 0, "当日单不计未读")
	advance_day(s)
	check(s.days.mail.quote(s, 1) == Mail.price(1), "跨日恢复原价")
	check(not s.days.mail.order(s, 1, Mail.price(1) - 2)
			and s.days.mail.error == "订价有变化，看看今天的价格再决定吧。", "旧折价拒付")
	check(not s.days.mail.order(s, 1, Mail.price(1) + 1), "抬价拒付")
	check(s.days.mail.order(s, 1, Mail.price(1)), "现价成交")


func logic_puzzle() -> void:
	var w := fresh_sim()
	unlock(w)
	select_pair(w)
	var locked := Puzzle.new()
	check(not locked.start(w, 6, Puzzle.BASE_COUNT)
			and locked.message == "先在信箱拆开这张明信片吧。", "未拆邮戳不能开旅行画")
	for i in 6:
		w.days.mail._add(w, "travel", i, 3, str(90 + i))
	for row: Dictionary in w.days.mail.letters:
		row.opened = true
	for i in Puzzle.SCENES.size():
		check(Puzzle.unlocked(w.days.mail, i), "邮戳齐后第 %d 幅解锁" % i)
	check(not Puzzle.unlocked(w.days.mail, 9), "越界画不解锁")
	check(w.days.puzzle.start(w, 6, 5), "已拆邮戳开 6 块画")
	check(w.days.puzzle.board.scene == 5 and w.days.puzzle.board.moves == 0
			and not w.days.puzzle.solved(), "开局未完成")
	var swaps := 0
	for slot in w.days.puzzle.size():
		var where: int = w.days.puzzle.board.pieces.find(slot)
		if where != slot:
			swaps += 1
			check(w.days.puzzle.swap(w, slot, where), "交换第 %d 块" % slot)
	check(w.days.puzzle.solved(), "全部归位")
	check(w.days.puzzle.clears == [1, 0], "6 块通关计数", w.days.puzzle.clears)
	check(w.days.puzzle.board.moves == swaps and w.days.puzzle.board.who == [w.selected],
			"步数与参与者入账", w.days.puzzle.board)
	var diary_ok := false
	for page_key: int in w.days.diary.pages:
		for line: Dictionary in w.days.diary.pages[page_key]["lines"]:
			if String(line["kind"]) == "家庭拼图" and "海边的早班车" in String(line["detail"]):
				diary_ok = true
	check(diary_ok, "通关写日记")
	check(not w.days.puzzle.swap(w, 0, 1) and w.days.puzzle.message == "这幅已经收好了。",
			"完成后不能再动")
	var saved: Dictionary = w.days.puzzle.save()
	var mirror := Puzzle.new()
	check(mirror.restore(saved.duplicate(true)) and mirror.board == w.days.puzzle.board
			and mirror.clears == w.days.puzzle.clears, "拼图档往返")
	check(mirror.restore({}) and mirror.board.is_empty() and mirror.clears == [0, 0], "空档重置")
	for bad_board: Dictionary in [
		{"scene": 9, "photo": "", "pieces": range(6), "moves": 0, "who": [], "hints": 0, "peeks": 0},
		{"scene": 5, "photo": "", "pieces": [0, 0, 1, 1, 2, 2], "moves": 1, "who": [3], "hints": 0, "peeks": 0},
		{"scene": 5, "photo": "", "pieces": range(6), "moves": -1, "who": [], "hints": 0, "peeks": 0},
		{"scene": 5, "photo": "", "pieces": range(6), "moves": 0, "who": [3], "hints": 0, "peeks": 0},
	]:
		var probe := Puzzle.new()
		check(not probe.restore({"version": 1, "clears": [0, 0], "board": bad_board}),
				"坏棋盘拒绝", bad_board)
	# 整档层用真实寄信状态核对未领拼图与照片。
	var d := fresh_sim()
	unlock(d)
	select_pair(d)
	goto_key(d, next_wednesday(20261224))
	var db := make_bento(d, "煎蛋")
	check(send_ok(d, db, 0), "整档演练换出真信")
	advance_day(d)
	var picked: bool = d.days.mail.open(d, d.days.mail.letters.front().id)
	check(picked, "整档演练拆开包裹", d.days.mail.error)
	check(d.days.puzzle.start(d, 6, 3), "用第一幅旅行画开拼")
	if d.days.puzzle.solved():
		d.days.puzzle.board.pieces = [1, 0, 2, 3, 4, 5]
		d.days.puzzle.board.moves = 1
		d.days.puzzle.board.who = [d.selected]
	var snap: Dictionary = d.days.save()
	var stolen: Dictionary = snap.duplicate(true)
	var kept := []
	for row2: Dictionary in stolen.mail.letters:
		if row2.type != "travel":
			kept.append(row2)
	var stolen_mail: Dictionary = stolen.mail
	stolen_mail.letters = kept
	check(not d.days.restore(stolen), "撤掉邮戳后整档拒绝（未领拼图）")
	var ghost: Dictionary = snap.duplicate(true)
	var ghost_board: Dictionary = ghost.puzzle.board
	ghost_board.photo = "999999"
	check(not d.days.restore(ghost), "拼图照片不在相册拒绝")
	check(d.days.restore(snap.duplicate(true)), "健康整档仍可读")


func logic_saves() -> void:
	var s := fresh_sim()
	unlock(s)
	select_pair(s)
	goto_key(s, next_wednesday(20261224))
	var bento := make_bento(s, "煎蛋")
	check(send_ok(s, bento, 0), "存读演练第一幅换出")
	var good: Dictionary = s.days.mail.save()
	var mirror := Mail.new()
	check(mirror.restore(good.duplicate(true)) and mirror.letters == s.days.mail.letters
			and mirror.serial == s.days.mail.serial, "信袋档往返")
	var singles := [
		{"label": "收信人越界", "field": "owner", "value": 5},
		{"label": "信件多字段", "field": "extra", "value": 1},
		{"label": "信件缺字段", "erase": "opened"},
		{"label": "序号越界", "field": "id", "value": s.days.mail.serial + 1},
	]
	for case: Dictionary in singles:
		var trial: Dictionary = good.duplicate(true)
		var target: Dictionary = trial.letters.front()
		if case.has("field"):
			target[case.field] = case.value
		if case.has("erase"):
			target.erase(case.erase)
		var probe := Mail.new()
		check(not probe.restore(trial), "坏信拒绝 " + String(case.label), case)
	var w1: int = next_wednesday(20261224)
	var w2: int = next_wednesday(Calendar.next_day(w1))
	var duo: Dictionary = {"version": 1, "serial": 2, "letters": [
		{"id": 2, "date": w2, "type": "travel", "sender": 1, "owner": 3, "detail": "7",
			"opened": false, "reply": -1, "favourite": false},
		{"id": 1, "date": w1, "type": "travel", "sender": 0, "owner": 3, "detail": "6",
			"opened": false, "reply": -1, "favourite": false},
	]}
	check(Mail.new().restore(duo.duplicate(true)), "双画合法档可读")
	var bad_travel := [
		{"label": "画号越界", "field": "sender", "value": 6},
		{"label": "重复画号", "field": "sender", "value": 0},
		{"label": "非周三日期", "field": "date", "value": w2 + 1},
		{"label": "重复日期", "field": "date", "value": w1},
		{"label": "已回信", "field": "reply", "value": 0},
		{"label": "字母明细", "field": "detail", "value": "abc"},
		{"label": "负明细", "field": "detail", "value": "-1"},
		{"label": "非规范明细", "field": "detail", "value": "01"},
		{"label": "空明细", "field": "detail", "value": ""},
		{"label": "未拆却收藏", "field": "favourite", "value": true},
		{"label": "坏日期格式", "field": "date", "value": 20260230},
	]
	for case: Dictionary in bad_travel:
		var trial: Dictionary = duo.duplicate(true)
		var target: Dictionary = trial.letters.front()
		target[case.field] = case.value
		var probe := Mail.new()
		check(not probe.restore(trial), "坏旅行信拒绝 " + String(case.label), case)
	var crossed: Dictionary = duo.duplicate(true)
	crossed.letters.reverse()
	check(not Mail.new().restore(crossed), "信件编号必须降序")
	var whole: Dictionary = s.days.save()
	var legacy: Dictionary = whole.duplicate(true)
	legacy.erase("mail")
	var legacy_days := fresh_sim().days
	check(legacy_days.restore(legacy), "缺信袋的旧档可读")
	check(legacy_days.mail.letters.is_empty(), "旧档信袋空白")
	var c := fresh_sim()
	unlock(c)
	select_pair(c)
	goto_key(c, next_wednesday(20261224))
	var plan := Recipes.recipe(Recipes.BASE_NAME)
	stock(c, plan.items)
	move_actor(c, KITCHEN)
	var cake_id: int = c.days.kitchen.cook(c, plan)
	check(cake_id >= 0 and c.days.kitchen.cut(cake_id), "蛋糕切开")
	check(c.days.kitchen.pack(c, cake_id, c.selected, "竹编盒", 0), "装第一格")
	move_actor(c, STAND)
	check(send_ok(c, c.days.kitchen.packs.back(), 0), "第一周寄出蛋糕片")
	advance_week(c)
	move_actor(c, KITCHEN)
	var repacked: bool = c.days.kitchen.pack(c, cake_id, c.selected, "竹编盒", 0)
	check(repacked, "第二周再装同只蛋糕",
			{"err": c.days.kitchen.error, "left": c.days.kitchen.left(cake_id),
			"packs": c.days.kitchen.packs.size()})
	move_actor(c, STAND)
	check(send_ok(c, c.days.kitchen.packs.back(), 1), "第二周寄出第二片")
	check(c.days.kitchen.entries[cake_id].used == 2 and c.days.kitchen.left(cake_id) == 3,
			"同一账本实扣两片")
	var cake_days: Dictionary = c.days.save()
	var cake_mirror := fresh_sim().days
	check(cake_mirror.restore(cake_days.duplicate(true))
			and cake_mirror.mail.letters.size() == 2, "双片整档可读")
	var over: Dictionary = cake_days.duplicate(true)
	var over_entry: Dictionary = over.kitchen.entries[cake_id]
	over_entry.used = 1
	check(not fresh_sim().days.restore(over), "寄出份数超账本拒绝")
	var blunt: Dictionary = cake_days.duplicate(true)
	var blunt_entry: Dictionary = blunt.kitchen.entries[cake_id]
	blunt_entry.cut = false
	check(not fresh_sim().days.restore(blunt), "整只未切多份拒绝")


## ───────────────────────── ui 模式 ─────────────────────────

func has_text(parent: Node, fragment: String) -> bool:
	for node: Node in parent.find_children("*", "Label", true, false):
		var label := node as Label
		if label and label.is_visible_in_tree() and fragment in label.text:
			return true
	return false


func has_button_text(parent: Node, fragment: String) -> bool:
	for node: Node in parent.find_children("*", "Button", true, false):
		var b := node as Button
		if b and b.is_visible_in_tree() and fragment in b.text:
			return true
	return false


func button_by_text(parent: Node, text: String, exact := false) -> Button:
	for node: Node in parent.find_children("*", "Button", true, false):
		var b := node as Button
		var match: bool = (exact and b.text == text) or (not exact and b.text.begins_with(text))
		if b and b.is_visible_in_tree() and not b.disabled and match:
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


func key(code: Key) -> void:
	key_count += 1
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func click_text(text: String, touch: bool, exact := false) -> bool:
	await frames(2)
	var b := button_by_text(game.ui.content, text, exact)
	return await press_control(b, touch)


func boot(touch: bool) -> bool:
	game = Life.instantiate()
	game.set_process(false)
	game.eve.audio = false
	game.music.enabled = false
	game.chatter.enabled = false
	root.add_child(game)
	await frames(4)
	game.ui.motion_off = true
	sim = game.sim
	unlock(sim)
	return check(game.ui.phone == touch, "触摸预览开关生效", {"phone": game.ui.phone, "want": touch})


func open_mail(touch: bool) -> bool:
	game._update_view()
	game.ui.render()
	await frames(2)
	if touch:
		if not await press_control(game.ui.touch.first, true):
			return false
	else:
		key(KEY_F)
		await frames(3)
	return check(game.ui.page == "家门信箱", "打开家门信箱", game.ui.page)


func ui_suite(touch: bool) -> void:
	if not await boot(touch):
		return
	goto_key(sim, next_wednesday(20261224))
	select_pair(sim)
	var bento := make_bento(sim, "煎蛋")
	check(not bento.is_empty() and sim.days.kitchen.packs.size() == 1, "随身便当就绪")
	if bento.is_empty():
		return
	# 停在玄关信袋 1 米内、玄关门位 2.5 米内，兼顾信袋距离与触摸「互动」按钮可见。
	move_actor(sim, STAND + Vector2(0.9, 0))
	if not await open_mail(touch):
		return
	check(await click_text("旅商", touch, true), "进入旅商页")
	check(has_text(game.ui.content, "0 / 6"), "邮戳册从零开始")
	check(await click_text("山坡暖灯", touch, true), "选第一幅画")
	check(await click_text("煎蛋", touch, true), "从便当里挑煎蛋")
	check(await click_text("交给旅行商人", touch, true), "交给旅行商人")
	check(sim.days.mail.letters.size() == 1 and sim.days.kitchen.packs.is_empty()
			and Travel.sent(sim.days.mail, Diary.day(sim)), "便当换画入信袋")
	check(has_text(game.ui.content, "还在路上"), "当天显示在路上")
	check("换好啦。明天到信袋里收明信片和食材吧。" in sim.message, "成功提示", sim.message)
	advance_day(sim)
	game.ui.render()
	await frames(3)
	check(await click_text("拆开包裹", touch, true), "次日拆包")
	var basket: Dictionary = Mail.PARCELS[0][1]
	var fridge_ok := true
	for item: String in basket:
		fridge_ok = sim.bag.quantity(6, item) >= int(basket[item]) and fridge_ok
	check(fridge_ok, "食材入冰箱", basket)
	check(Travel.stamped(sim.days.mail) == 1, "邮戳 +1")
	check(await click_text("把这张拼起来", touch, true), "从信里开拼图")
	check(game.ui.page == "家庭游戏" and game.ui.daily.game_tab == "家庭拼图",
			"跳到家庭游戏拼图页", game.ui.page)
	check(game.ui.games_menu.puzzles.scene == Puzzle.BASE_COUNT, "预选第一幅旅行画",
			game.ui.games_menu.puzzles.scene)
	game.ui.show_page("家门信箱")
	await frames(2)
	check(await click_text("翻邮戳册", touch, true), "打开邮戳册")
	check(has_text(game.ui.content, "1 / 6"), "邮戳册计 1")
	goto_key(sim, next_wednesday(Calendar.next_day(Diary.day(sim))))
	game.ui.render()
	await frames(3)
	check(await click_text("订货", touch, true), "进入订货页")
	check(has_button_text(game.ui.content, "已省 2 元"), "周三已拆画折扣可见")
	check(await click_text("一锅暖汤", touch), "查看暖汤篮")
	var price: int = sim.days.mail.quote(sim, 0)
	var wallet: int = sim.bag.money
	check(await click_text("确认订购", touch), "确认订购")
	check(sim.bag.money == wallet - price and sim.days.mail.letters.front().type == "parcel",
			"订货扣款入信袋")
	advance_day(sim)
	game.ui.render()
	await frames(3)
	check(await click_text("订货", touch, true), "次日再看订货")
	check(not has_button_text(game.ui.content, "已省"), "跨日不再显示折扣")
	if touch:
		check(touch_count > 6 and key_count == 0 and mouse_count == 0, "触屏全程只用触点",
				{"touch": touch_count, "keys": key_count, "mouse": mouse_count})
	else:
		check(key_count >= 1 and mouse_count > 6 and touch_count == 0, "键鼠混合操作",
				{"keys": key_count, "mouse": mouse_count, "touch": touch_count})
