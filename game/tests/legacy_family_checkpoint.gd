extends SceneTree
## 仅供 snow_legacy_family.gd 继承。每次重进都经过生活场景的读档收尾。
const Life = preload("res://snow_street/life.tscn")
const State = preload("res://snow_street/life_state.gd")
const Transfer = preload("res://snow_street/save_transfer.gd")
const Craft = State.Days.Craft
const Diary = State.Days.Diary
const Garden = State.Days.Garden
const SLOT := "user://legacy38.daily.cfg"
const ORIGINAL := "user://full96.daily.cfg"
var game
var sim: State
var transfer := Transfer.new()
var checks := 0
var failures := 0
var old := {}
var original_bytes := PackedByteArray()
var works := {}
var puzzle := {}
var buddy := -1
var order := -1

func isolated() -> bool:
	var base := ProjectSettings.globalize_path("res://builds/verify").replace("\\", "/").simplify_path().to_lower() + "/"
	var data := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower() + "/"
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "--isolated" not in OS.get_cmdline_user_args() or not data.begins_with(base):
		return false
	for key in ["APPDATA", "LOCALAPPDATA", "TEMP", "TMP"]:
		var path := OS.get_environment(key).replace("\\", "/").simplify_path().to_lower() + "/"
		if not path.begins_with(base) or (key == "APPDATA" and not data.begins_with(path)):
			return false
	for path in [SLOT, ORIGINAL] + Transfer.auto_paths(SLOT):
		if FileAccess.file_exists(path): return false
	return true

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)
	return ok

func at(i: int, place: String) -> void:
	var p: Array = sim.Plan.PLACES[place]
	sim.people[i].zone = p[0]
	sim.people[i].p = Vector2(p[1], p[2])

func lines(kind: String) -> Array:
	var result := []
	for page in sim.days.diary.pages.values():
		for line in page.lines:
			if line.kind == kind: result.append(line)
	return result

func routes() -> Array:
	var snapshot := [sim.teams, sim.selected]
	for a in sim.people:
		snapshot.append([a.tasks, a.busy, a.auto, a.zone])
	return snapshot.duplicate(true)

func reload_slot(manual: bool, label: String) -> bool:
	var previous := sim.days.get_instance_id()
	game.load_game(manual)
	return check(previous != sim.days.get_instance_id() and game.autosave.active and not game.autosave.recovered \
			and (game.autosave.loaded == SLOT if manual else game.autosave.loaded in game.autosave.auto_paths),
			label + " 读回指定槽 " + game.autosave.loaded)

func checkpoint(label: String) -> bool:
	var before := transfer.fingerprints(SLOT)
	var jobs := routes()
	var progress := []
	for a in sim.people: progress.append([a.p, a.remaining, a.stair])
	var date := Diary.day(sim)
	var minutes := sim.minutes
	var bag := sim.bag.dump(true).duplicate(true)
	var days := sim.days.save().duplicate(true)
	var done := sim.done.duplicate(true)
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var after := transfer.fingerprints(SLOT)
	if not check(after.size() == 3 and after.manual == before.manual and \
			int(before.auto_a != after.auto_a) + int(before.auto_b != after.auto_b) == 1,
			label + " 挂起只写一份自动档 " + game.autosave.error): return false
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(transfer.fingerprints(SLOT) == after, label + " 再失焦与恢复不轮换第二份")
	if not reload_slot(false, label): return false
	check(routes() == jobs and sim.bag.dump(true) == bag and sim.done == done, label + " 分队、任务顺序、背包和完成标记")
	var kept := Diary.day(sim) == date and is_equal_approx(sim.minutes, minutes)
	for i in 5:
		var a: Dictionary = sim.people[i]
		kept = kept and a.p.is_equal_approx(progress[i][0]) and is_equal_approx(a.remaining, progress[i][1]) \
				and is_equal_approx(a.stair, progress[i][2])
	check(kept, label + " 日期、时钟、五人位置和任务剩余时间")
	var read := sim.days.save()
	if not check(read == days, label + " 全部家庭账本一致"):
		for key in days:
			if days[key] != read.get(key): print("DIFF ", key)
		return false
	return true

# 对齐第 26 项 snow_craft_capacity.legacy_full 的 v1 线格式和三件特殊作品。
# 固定 96，不随将来的容量常量漂移。模拟旧档只包含已存在的作品流水。
func legacy_full() -> Dictionary:
	var entries := []
	for id in 96:
		var design := {"title":"旧作", "kind":0, "paper":0, "frame":0, "photo":"",
				"marks":[{"motif":0, "ink":id % Craft.INKS.size(), "size":1, "turn":0,
				"points":[Vector2i(40 + id % 360, 30 + (id * 7) % 240)]}]}
		var history := [[Craft.MADE, 0, -1, 20261225]]
		if id == 0: history.append([Craft.GIFT, 0, 1, 20261226])
		if id == 1: history.append([Craft.SHELF, 0, 0, 20261225])
		if id == 2: history.append([Craft.MARKET, 0, -1, 20261226])
		entries.append({"id":id, "design":design, "owner":int(id == 0),
				"state":Craft.SHELF if id == 1 else (Craft.MARKET if id == 2 else Craft.HOME),
				"slot":0 if id == 1 else -1, "history":history})
	return {"version":1, "draft":Craft.blank(), "entries":entries}

func clean_history(label: String) -> bool:
	var d := sim.days
	check(d.craft.entries == old.entries and d.craft.next_id == 96 and d.craft.displayed(0) == 1,
			label + " v1 逐件编号、归属、展架和流水一致")
	check(not d.habits.save().has("lost") and not d.games.save().has("concert") and d.games.concert.program.is_empty(),
			label + " 无失物、节目单")
	check(d.kitchen.entries.is_empty() and d.kitchen.packs.is_empty() and d.kitchen.homecoming.save().is_empty(),
			label + " 无接力、留饭和回信")
	return check(d.diary.pages.is_empty() and d.photos.is_empty() and d.mail.letters.is_empty() and d.puzzle.board.is_empty() \
			and not sim.done.has("family_tracks_day"), label + " 无日记、合影、信件、拼图和脚印印记")

func early_story() -> bool:
	# 最早的生活 v1 没有 days，只有旧背包。与日常小家的手工册 v1 分开验证。
	var cfg := State.new(transfer.world_paths).snapshot()
	cfg.set_value("life", "version", 1)
	cfg.erase_section_key("life", "days")
	check(transfer.decode_and_validate(cfg.encode_to_text().to_utf8_buffer(), "story").is_empty(),
			"共享背包缺配套钱包，不能冒充生活 v1")
	cfg.set_value("life", "bag", {"version":1, "money":0, "boxes":[{}, {}, {}, {}, {}, {}, {}, {}]})
	var raw := cfg.encode_to_text().to_utf8_buffer()
	var preview := transfer.decode_and_validate(raw, "story")
	var probe := State.new(transfer.world_paths)
	if not check(preview.get("ok", false) and probe.read_config(preview.cfg), "生活 v1 旧背包可导入"): return false
	check(transfer.decode_and_validate(raw, "daily").is_empty(), "生活 v1 不跨入日常槽")
	var d := probe.days
	check(probe.bag.money == 0 and d.purse.coins == 0 and d.craft.entries.is_empty() and d.mail.letters.is_empty(),
			"生活 v1 零余额不补款、作品或信件")
	check(d.kitchen.entries.is_empty() and d.kitchen.homecoming.save().is_empty() and d.habits.lost.save().is_empty() \
			and d.games.concert.program.is_empty() and d.diary.pages.is_empty() and d.photos.is_empty() \
			and not probe.done.has("family_tracks_day"), "生活 v1 不生成六项历史")
	var current := transfer.decode_and_validate(probe.snapshot().encode_to_text().to_utf8_buffer(), "story")
	return check(current.get("version") == 2 and current.get("coins") == 0, "生活 v1 迁移再读仍为零余额")

func seed() -> bool:
	if not early_story(): return false
	sim.days.tale.key = "daily"
	sim.days.purse.unlock()
	sim.teams = [[0, 1], [2], [3, 4]]
	sim.selected = 0
	sim.year = 2026
	sim.month = 12
	sim.date = 26
	sim.minutes = 540.
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
		at(i, "厨房")
	var cfg := sim.snapshot()
	var days: Dictionary = cfg.get_value("life", "days")
	for key in ["diary", "games", "habits", "kitchen", "mail", "puzzle", "garden"]:
		days.erase(key)
	old = legacy_full()
	days.craft = old.duplicate(true)
	cfg.set_value("life", "days", days)
	if not check(cfg.save(ORIGINAL) == OK, "合成 96 件旧版日常档"): return false
	original_bytes = FileAccess.get_file_as_bytes(ORIGINAL)
	var ok := transfer.import_file(ORIGINAL, SLOT, "daily", "", transfer.fingerprints(SLOT))
	if not check(ok, "旧档经本地导入校验 " + transfer.last_error): return false
	game.user_save = SLOT
	game.autosave.bind(SLOT, true)
	if not reload_slot(true, "旧档") or not clean_history("首次"): return false
	game.save_game()
	var disk := ConfigFile.new()
	if not check(disk.load(SLOT) == OK, "经手动入口另存"): return false
	var migrated: Dictionary = disk.get_value("life", "days").craft
	if not check(migrated.version == Craft.VERSION and migrated.next_id == 96 and migrated.entries == old.entries,
			"升级后保留全部旧作和下一号"): return false
	return reload_slot(true, "升级") and clean_history("升级重读")

func trade() -> bool:
	var book := sim.days.craft
	check(book.set_option("title", "新作") and book.stamp(0, Vector2i(80, 80), 0), "第 97 件草稿")
	var full := book.save()
	check(book.finish(sim) == -1 and book.save() == full, "未售前拒绝第 97 件且保留草稿")
	sim.actor().zone = 0
	sim.actor().p = sim.days.Market.landing(0)
	var market := sim.days.market
	var money: int = sim.bag.money
	if not check(book.consign(sim, 10) and market.open_stall(sim, 0) and market.list_good(sim, "c:10:0", 12) \
			and market.greet(sim) and market.pack(sim, "c:10:0"), "11 号寄卖、打包"): return false
	if not checkpoint("集市待找零"): return false
	market = sim.days.market
	book = sim.days.craft
	check(not market.checkout(sim, 0) and sim.bag.money == money, "找零错误不入账")
	if not check(market.checkout(sim, 8) and not market.checkout(sim, 8) and sim.bag.money == money + 12 \
			and market.sold == 1 and market.revenue == 12 and market.close(sim), "找零成功只付一次"): return false
	var other := book.entries.duplicate(true)
	other[10] = old.entries[10]
	check(other == old.entries and book.entry(10).owner == -1 and book.entry(10).state == Craft.SOLD \
			and book.entry(10).history.back() == [Craft.SOLD, 0, -1, 0], "售出保留原号，另 95 件不变")
	at(0, "厨房")
	if not check(book.finish(sim) == 96 and book.gift(sim, 96, 1) and book.next_id == 97 and book.unsold_count() == 96,
			"追加 97 号并赠给伙伴"): return false
	for row in sim.days.mail.letters:
		if row.type == "buddy" and row.sender == 1 and row.detail == book.gift_text(96, 1): buddy = row.id
	check(buddy >= 0 and Craft.notes(book.entry(96), Diary.day(sim)).is_empty(), "当天有伙伴投信，尚无背面留言")
	var p := sim.days.puzzle
	if not check(p.start(sim, 6, 0, "", false, 96) and p.swap(sim, 0, 1) and not p.solved(),
			"97 号半盘拼图"): return false
	puzzle = p.save()
	works = book.save()
	return checkpoint("97 号赠送和半盘")

func references(label: String) -> void:
	var d := sim.days
	check(d.craft.save() == works and d.craft.displayed(0) == 1 and d.craft.entry(96).owner == 1 \
			and d.craft.entry(10).state == Craft.SOLD and d.craft.next_id == 97, label + " 97 件流水和归属")
	check(d.puzzle.save() == puzzle and d.puzzle.board.work == 96 and d.puzzle.title(sim) == "新作 97号",
			label + " 半盘和题签")
	check(d.craft.letter_note(d.mail.find(buddy), Diary.day(sim)) == Vector2i(96, 1) \
			and Craft.notes(d.craft.entry(96), Diary.day(sim)) == [1] and Craft.notes(d.craft.entry(0), Diary.day(sim)) == [1],
			label + " 伙伴信指向 97 号赠送，旧新背面留言各一条")
