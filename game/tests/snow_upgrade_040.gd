extends SceneTree
## 仅由 verify_snow_upgrade.ps1 启动。每次进程只开一次封面，
## 以独立保存的 0.4.0 原始槽为期望值，不用新版序列化器生成旧档。
const LIFE := "res://snow_street/life.tscn"
const MANUAL := "user://winter_life_1.cfg"
const A := "user://winter_life_1.auto_a.cfg"
const B := "user://winter_life_1.auto_b.cfg"

var game
var sample: String
var phase: String
var lunch: bool
var damaged: bool
var checks := 0
var failures := 0
var source := ConfigFile.new()

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[0] != "--isolated" or args[1] not in ["lunch", "opening", "fallback", "same_second"] or args[2] not in ["inherit", "restart", "manual"]:
		quit(2)
		return
	sample = args[1]
	phase = args[2]
	lunch = sample in ["lunch", "fallback"]
	damaged = sample in ["fallback", "same_second"]
	# 暂存版不含 tests。隔离目录以外部脚本所在的仓库为准。
	var repo_game := ProjectSettings.globalize_path(get_script().resource_path).get_base_dir().get_base_dir()
	var base := repo_game.path_join("builds/verify/upgrade040").replace("\\", "/").simplify_path()
	var appdata := OS.get_environment("APPDATA").replace("\\", "/").simplify_path()
	var run_dir := appdata.get_base_dir().get_base_dir()
	var name := str(ProjectSettings.get_setting("application/config/name"))
	var user := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var version := Engine.get_version_info()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or version.major != 4 or version.minor != 8 or run_dir.get_base_dir() != base \
			or appdata != run_dir.path_join(sample + "/appdata") \
			or name not in ["五小只的训练场", "五小只过圣诞"] or user != appdata.path_join("Godot/app_userdata/" + name) \
			or (name == "五小只过圣诞" and ProjectSettings.get_setting("application/run/main_scene") != LIFE):
		printerr("拒绝运行，需用 verify_snow_upgrade.ps1 隔离存档、窗口和声音。")
		quit(2)
		return
	if source.load(appdata.get_base_dir().path_join("expected.cfg")) != OK:
		quit(3)
		return
	print("UPGRADE_INPUT ", name, " ", user, " source_ms=", original("saved_ms"))
	run.call_deferred()

func original(key: String) -> Variant:
	return source.get_value("life", key)

func check(ok: bool, label: String) -> bool:
	checks += 1
	print("PASS " if ok else "FAIL ", sample, "/", phase, " ", label)
	if not ok:
		failures += 1
	return ok

func finish() -> void:
	print("UPGRADE040 ", OS.get_process_id(), " ", sample, " ", phase, " ", checks, " checks ", failures, " failures")
	quit(0 if failures == 0 else 1)

func verify_state(selected: int, line: int) -> void:
	var s = game.sim
	var days: Dictionary = original("days")
	print("LOADED ", game.autosave.loaded, " recovered=", game.autosave.recovered,
		" date=", s.date, " time=", s.time, " minutes=", s.minutes, " selected=", s.selected,
		" money=", s.bag.money, " story=", s.days.tale.key, "/", s.days.tale.line)
	check(s.year == 2026 and s.month == 12 and s.date == (25 if lunch else 24), "日期")
	check(absf(s.minutes - original("minutes")) < 0.0001 and absf(s.time - original("time")) < 0.0001, "游戏时钟与原槽吻合")
	check(s.selected == selected and s.teams == original("teams"), "主控与队伍")
	var expected_bag: Dictionary = original("bag").duplicate(true)
	var expected_purse: Dictionary = days.purse.duplicate(true)
	check(expected_bag.version == 1 and expected_purse.version == 1 and expected_bag.money == (73 if lunch else 150), "原始 0.4.0 双账样本")
	var merged: int = expected_bag.money + expected_purse.coins
	expected_bag.money = merged
	expected_purse.version = 2
	expected_purse.coins = merged
	check(s.bag.dump() == expected_bag and s.bag.money == merged, "背包物品不变，两笔旧余额仅相加一次")
	check(s.done == original("done") and s.book == original("book"), "剧情标记与手帐")
	check(s.days.purse.save() == expected_purse and s.days.purse.unlocked == lunch and s.days.purse.coins == s.bag.money, "邀约解锁和余额")
	check(s.days.eve.save() == days.eve and s.days.shared == days.shared, "平安夜选择与分享记录")
	check(s.days.photos == days.photos and s.days.photos.size() == (2 if lunch else 0), "相册索引")
	for pic in days.photos:
		check(FileAccess.file_exists(game.photo_path(pic.id)), "旧照片文件可寻址 " + pic.id)
	for i in 5:
		var old: Dictionary = original("people")[i]
		var actor: Dictionary = s.people[i]
		check(actor.zone == old.zone and actor.p.distance_to(old.p) < 0.001 and actor.look == old.look, "区域、落脚点与穿戴 %d" % i)
	check(s.days.tale.key == ("end" if lunch else "paper") and s.days.tale.line == line, "篇章与行号")
	if lunch:
		check(not game.tale.guiding() and s.done.get("tale_terrace", false) and s.done.get("tale_soup_shared", false), "午饭后可自由活动")
	else:
		check(game.tale.guiding() and (game.tale.action == "hello" if line == 0 else game.tale.talking), "开场操作或接续对白")

func check_slot(path: String, selected: int, line: int, previous_ms: int) -> int:
	var cfg := ConfigFile.new()
	if not check(cfg.load(path) == OK, "可重新解析 " + path):
		return 0
	var ms: int = cfg.get_value("life", "saved_ms", 0)
	var tale: Dictionary = cfg.get_value("life", "days", {}).get("tale", {})
	check(cfg.get_value("life", "version", 0) == 2, "沿用存档格式 v2 " + path)
	var bag: Dictionary = cfg.get_value("life", "bag", {})
	var purse: Dictionary = cfg.get_value("life", "days", {}).get("purse", {})
	var merged: int = original("bag").money + original("days").purse.coins
	check(bag.get("version") == 2 and purse.get("version") == 2 and bag.get("money") == merged and purse.get("coins") == merged, "升级后两处余额及版本一致 " + path)
	check(ms > previous_ms, "递增毫秒 %s %d > %d" % [path, ms, previous_ms])
	check(cfg.get_value("life", "selected", -1) == selected and tale.get("line", -1) == line and tale.get("key", "") == original("days").tale.key, "槽内进度 " + path)
	return ms

func write_progress() -> void:
	var a := FileAccess.get_sha256(A)
	var b := FileAccess.get_sha256(B)
	var ms: int = original("saved_ms")
	if sample == "lunch":
		game.save_game()
		ms = check_slot(MANUAL, 2, 0, ms)
		var manual := FileAccess.get_sha256(MANUAL)
		check(a == FileAccess.get_sha256(A) and b == FileAccess.get_sha256(B), "手动保存不动旧自动档")
		game.set_hero(3)
		game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		ms = check_slot(B, 3, 0, ms)
		check(a == FileAccess.get_sha256(A), "先替换较旧的 B 槽")
		b = FileAccess.get_sha256(B)
		game.set_hero(4)
		game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check_slot(A, 4, 0, ms)
		check(b == FileAccess.get_sha256(B) and manual == FileAccess.get_sha256(MANUAL), "轮换到 A 后 B 和手动档字节不变")
	else:
		if lunch:
			game.set_hero(3)
		else:
			game.tale.choose()
			check(game.sim.days.tale.line == 1, "纸条可翻到下一句")
		game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		check_slot(B if lunch else A, 3 if lunch else 0, 0 if lunch else 1, ms)
		check(a == FileAccess.get_sha256(A) if lunch else b == FileAccess.get_sha256(B), "未覆盖另一份旧槽（含坏档）")
		check(not FileAccess.file_exists(MANUAL), "自动存档未创建手动档")
	check(game.autosave.error.is_empty(), "保存完成 " + game.autosave.error)

func run() -> void:
	if not check(change_scene_to_file(LIFE) == OK, "加载生活入口"):
		finish()
		return
	await scene_changed
	game = current_scene
	game.set_process(false)
	if not check(game.title.active and not game.autosave.active, "真实标题页，尚未自动落盘"):
		finish()
		return
	var panel = game.title.panel
	var with_manual := sample == "lunch" and phase != "inherit"
	check(game.user_save == MANUAL and game.autosave.auto_paths == [A, B], "独立包沿用三个文件名")
	check(panel.resume.is_visible_in_tree() and not panel.resume.disabled, "继续按钮可用")
	check(panel.manual.is_visible_in_tree() == with_manual and (not with_manual or not panel.manual.disabled), "按实际档位显示手动读档")
	if phase == "manual":
		panel.manual.pressed.emit()
	else:
		panel.resume.pressed.emit()
	if not check(not game.title.active and game.autosave.active, "成功离开标题并启用自动保存"):
		finish()
		return
	check(not game.welcome.active and not game.stats.ask and not game.stats.allowed and not game.stats.enabled(), "沿用本机登记，未开启上传")
	var expected := A if sample in ["lunch", "same_second"] else B
	if phase == "manual":
		expected = MANUAL
	elif phase == "restart" and not lunch:
		expected = A
	check(game.autosave.loaded == expected, "指定档位 " + expected)
	if phase == "inherit" and sample == "fallback":
		check(game.autosave.recovered and game.ui.notice_text.contains("前一次"), "最新档损坏后显示回退提示")
	elif not damaged:
		check(not game.autosave.recovered, "健康档不误报回退")
	var selected := int(original("selected"))
	if phase == "restart" and lunch:
		selected = 3 if damaged else 4
	verify_state(selected, 1 if phase == "restart" and not lunch else 0)
	if phase == "inherit" and failures == 0:
		write_progress()
	elif phase == "restart" and sample == "fallback" and failures == 0:
		# 第一进程已回退并保存，重启时好槽比坏槽新，不能因读到好槽就忘记保护坏档。
		var bad := FileAccess.get_sha256(A)
		var saved := ConfigFile.new()
		if check(saved.load(B) == OK, "重启前的健康槽可读"):
			game.set_hero(4)
			game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			check_slot(B, 4, 0, saved.get_value("life", "saved_ms", 0))
			check(FileAccess.get_sha256(A) == bad, "重启再保存仍保留坏 A 槽")
	else:
		# 其余复读阶段只查盘，退出时不让手动进度再次写入自动槽。
		game.autosave.active = false
	finish()
