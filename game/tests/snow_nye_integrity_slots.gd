extends "res://tests/snow_nye_integrity.gd"
## 3.4。沿用无头静音与独立目录检查。两份合成旧档，按来源和摘要找回恢复前备份。
const STORY := "user://nye.cfg"
const DAILY := "user://nye.daily.cfg"
var originals := {}
var stages := {}
var copies := {}

func seed_slots() -> bool:
	for path in [STORY, DAILY]:
		if not check(transfer.fingerprints(path) == {"manual":"-", "auto_a":"-", "auto_b":"-"}, "全新空槽 " + path): return false
		var daily: bool = path == DAILY
		var state := State.new(transfer.world_paths)
		state.days.tale.key = "daily" if daily else "end"
		state.days.purse.unlock()
		state.date = 26 if daily else 25
		state.minutes = 540. if daily else 1080.
		state.teams = SPLIT.duplicate(true) if daily else [[0],[1,2],[3,4]]
		state.bag.money = 71 if daily else 93
		var cfg := state.snapshot()
		var d: Dictionary = cfg.get_value("life", "days")
		# 旧版不带后加的家庭玩法、星标与追踪字段。
		for field in ["stamps", "tracking", "diary", "bonds", "mail", "habits", "kitchen", "games"]:
			d.erase(field)
		cfg.set_value("life", "days", d)
		if not check(cfg.save(path) == OK, "合成旧档 " + path): return false
		originals[path] = FileAccess.get_file_as_bytes(path)
		var opposite := "story" if daily else "daily"
		if not check(transfer.decode_and_validate(originals[path], opposite).is_empty(), "拒绝跨户导入 " + path): return false
	return true

func state_now() -> Array:
	var people := []
	for a in sim.people: people.append([a.p, a.remaining, a.stair])
	return [Diary.day(sim), sim.minutes, routes(), people, sim.bag.dump(true), sim.days.save(), sim.done, sim.story_log].duplicate(true)

func enter(path: String) -> bool:
	# 与首餐触屏脚本相同，--free-life 后补开正式封面，按书签续读。
	game.user_save = STORY
	game.title.open(game)
	var panel = game.title.panel
	if path == DAILY: panel.daily_tab.pressed.emit()
	else: panel.story_tab.pressed.emit()
	if not check(panel.resume.visible and game.user_save == path and game.autosave.slot == path, "封面选中 " + path): return false
	panel.resume.pressed.emit()
	game.stats.endpoint = ""
	if game.welcome.active:
		game.welcome.panel.opt.button_pressed = false
		game.welcome.submit()
	return check(not game.title.active and not game.welcome.active and game.autosave.active and not game.stats.allowed \
			and sim.days.daily_home() == (path == DAILY), "离线续读 " + path)

func progress(path: String) -> bool:
	var daily := path == DAILY
	var prefix := 42000 if daily else 41000
	var old_state := state_now()
	if not check(old_state[0] == (20261226 if daily else 20261225) and sim.days.photos.is_empty() \
			and sim.days.stamps == 0 and sim.days.bonds.events.is_empty(), "旧档日期正确，未补照片和共同经历"): return false
	for n in 39:
		if not print_theme(str(prefix + n)): return false
	var job: Dictionary = sim.days.ledger.offers()[0]
	var coins := sim.bag.money
	if not check(job.item == "" and sim.days.accept(sim, job.token), "领取无需采购的真实街坊委托"): return false
	var manual := state_now()
	game.save_game()
	var bytes := FileAccess.get_file_as_bytes(path)
	if not check(bytes != originals[path] and not game.confirming_save(), "手动档保留 39 组和待办"): return false
	if not until(resting, "委托实走完成"): return false
	if not check(sim.days.ledger.total == 1 and sim.bag.money == coins + job.pay \
			and not sim.days.finish(sim, sim.selected, job.token), "委托只进账一次"): return false
	game.autosave.tick(game, 30.)
	if not check(game.autosave.has_auto(), "定时自动存已领奖进度"): return false
	if not print_theme(str(prefix + 39)): return false
	if not check(sim.days.stamps == 40 and sim.days.photos.size() == 40 and sim.days.postcard(sim) == "Nobi  ·  圣诞树", "四十组完成，下一轮回首张"): return false
	if not check(sim.visit("厨房" if daily else "餐桌"), "新行程区分两户"): return false
	var latest := state_now()
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	var slot := Transfer.path_slot(path)
	var newest := transfer.latest_local_progress(slot, path)
	var files := transfer.fingerprints(path)
	if not check(not newest.is_empty() and newest.source in ["auto_a","auto_b"] and files.auto_a != "-" \
			and files.auto_b != "-" and FileAccess.get_file_as_bytes(path) == bytes, "后台保存后手动及两格自动独立"): return false
	stages[path] = {"old":old_state, "manual":manual, "auto":latest}
	copies[path] = {"manual":bytes, "auto":newest.bytes, "source":newest.source}
	return true

func install(path: String, stage: String) -> bool:
	game.open_save_desk()
	var desk = game.save_desk
	var slot := Transfer.path_slot(path)
	if not check(game.managing_saves() and desk.mode == "home" and desk.slot == slot, "本机备份页 " + slot): return false
	var before := transfer.fingerprints(path)
	var raw: PackedByteArray
	if stage == "old":
		raw = originals[path]
		desk._preview(raw, "", "隔离旧档")
	else:
		raw = copies[path][stage]
		var source: String = "manual" if stage == "manual" else copies[path].source
		var digest := Transfer.sha256_hex(raw)
		desk._local_list()
		for row in desk.history:
			if row.source == source and row.sha256 == digest:
				desk._select(row, true)
				break
	if not check(desk.mode == "preview" and desk.incoming.bytes == raw and transfer.fingerprints(path) == before, "按来源核对预览 " + stage): return false
	desk._restore()
	var after := transfer.fingerprints(path)
	if not check(not game.managing_saves() and game.autosave.active and game.autosave.loaded == path \
			and after.manual == Transfer.sha256_hex(raw) and after.auto_a == "-" and after.auto_b == "-" \
			and not transfer.has_pending(path), "安装原字节，自动槽不抢读 " + stage): return false
	var expected: Array = stages[path][stage]
	if not check(state_now() == expected, "恢复日期、五人、任务、相册、钱包、奖励、进度 " + stage): return false
	var previous := sim.days.get_instance_id()
	game.load_game(false)
	print("RESTORE ", slot, " ", stage, " day=", Diary.day(sim), " stamps=", sim.days.stamps, " paid=", sim.days.ledger.total, " coins=", sim.bag.money)
	return check(sim.days.get_instance_id() != previous and state_now() == expected, "重读全量比对 " + stage)

func alternate() -> bool:
	for path in [STORY, DAILY, STORY, DAILY]:
		var other := STORY if path == DAILY else DAILY
		var before := transfer.fingerprints(other)
		if not enter(path): return false
		if not stages.has(path):
			if not progress(path): return false
		else:
			if not check(state_now() == stages[path].auto, "交替续读本户 40 组及已领奖进度"): return false
			for stage in ["old", "manual", "auto", "manual", "auto"]:
				if not install(path, stage): return false
				if not check(transfer.fingerprints(other) == before, "恢复未写另一户三槽"): return false
		if not check(transfer.fingerprints(other) == before, "切签全过程保留另一户"): return false
	return true

func run() -> void:
	var ok := prepare() and seed_slots() and alternate()
	game.free()
	await process_frame
	print("SNOW_NYE_INTEGRITY_SLOTS checks=", checks, " failures=", failures, " complete=", ok)
	quit(int(not ok or failures > 0))
