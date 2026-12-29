extends SceneTree
## 邀约笔记 outing_note.gd 独立回归（GLM）。经 life_state.gd 的真实 sim、days 与 purse 覆盖：
## 接口常量、未解锁全拒、通关解锁（days.restore 故事 end 的真实通路）、顺序 0 后 1 与 1 后 0、
## 每项 choice 0/1、重复与参数越界、不足两项不发、首次领 8 枚、重放不重领、满额与近上限、
## 余额越界防御、原任务与原支线不串、旧档无键、文件级与内存坏键拒绝且不覆盖、
## load_note 快照修改隔离、存读档继续，并核对 sim.done["outing_note"] 与日程波次 wave。
## 隔离：APPDATA 与 user:// 存档都指向 game\builds\verify\evening23\outing-tests24\appdata，
## 日志用 --log-file 写同目录；不碰真实玩家存档、无窗口、无图形、无音频、不联网。
## 运行（仓库根 PowerShell）：
##   $work="$PWD\game\builds\verify\evening23\outing-tests24"
##   New-Item -ItemType Directory -Force "$work\appdata" | Out-Null
##   $env:APPDATA="$work\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_outing_note.log" --script res://tests/snow_outing_note.gd

const Note := preload("res://snow_street/outing_note.gd")
const Sim := preload("res://snow_street/life_state.gd")
const Purse := preload("res://snow_street/carrot_purse.gd")
const SAVE_DIR := "user://verify/evening23/outing-tests24/"

var checks := 0
var failed := 0
var roads: Array

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	print("NOTE user=", OS.get_user_data_dir())
	if not OS.get_user_data_dir().contains("outing-tests24"):
		printerr("ABORT: APPDATA 未隔离到 outing-tests24，拒绝运行以免触碰真实存档")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	var packed: PackedScene = load("res://snow_street/district.scn")
	if packed == null:
		printerr("ABORT: 读不到 district.scn")
		quit(2)
		return
	var street: Node = packed.instantiate()
	roads = street.get_meta("paths") if street.has_meta("paths") else []
	street.free()
	if not roads is Array or roads.is_empty():
		printerr("ABORT: district 未提供导航 paths")
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", name)

func section(title: String, body: Callable) -> void:
	var c0 := checks
	var f0 := failed
	print("NOTE [", title, "]")
	body.call()
	print("NOTE [/", title, "] 检查 ", checks - c0, " 失败 ", failed - f0)

## 真实 sim：用街区导航数据建 life_state。
func fresh():
	return Sim.new(roads)

func empty_note() -> Dictionary:
	return {"first": -1, "outfit": -1, "car": -1, "kept": false}

## 通关解锁走真实通路：days.restore 在故事 end 且档里没有 purse 键时解锁钱包。
func graduate(sim) -> void:
	var opening: int = sim.bag.money
	var data: Dictionary = sim.days.save()
	data["tale"]["key"] = "end"
	data.erase("purse")
	check(sim.days.restore(data), "通关（故事 end、档无 purse 键）解锁钱包")
	check(sim.days.purse.unlocked and sim.days.purse.coins == opening and sim.bag.money == opening, "通关只解锁，保留入场余额")

func note_of(sim) -> Variant:
	return sim.done.get(Note.KEY)

## 拒绝后约定：无键、波次与余额都不动（用于尚未写键的场景）。
func expect_refused(sim, wave: int, coins: int, label: String) -> void:
	check(not sim.done.has(Note.KEY), label + "：不写 " + Note.KEY + " 键")
	check(sim.days.wave == wave, label + "：日程波次不变")
	check(sim.days.purse.coins == coins and sim.bag.money == coins, label + "：余额不变")

func run() -> void:
	section("接口与初始", _test_interface)
	section("未解锁全拒", _test_locked)
	section("通关解锁", _test_graduate)
	section("顺序0后1", _test_order_0_then_1)
	section("顺序1后0", _test_order_1_then_0)
	section("越界参数", _test_bounds)
	section("不足两项不发", _test_needs_two)
	section("满额与近上限", _test_caps)
	section("原任务与余额不串", _test_no_cross)
	section("旧档无键", _test_old_save_without_key)
	section("旧账合并与整档拒绝", _test_wallet_migration)
	section("存读档继续", _test_save_load_continue)
	section("文件级坏键", _test_bad_key_in_file)
	section("内存坏键记录", _test_bad_records_in_memory)
	section("快照修改隔离", _test_snapshot_isolation)
	print("snow_outing_note ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)

func _test_interface() -> void:
	check(Note.KEY == "outing_note", "KEY 为 outing_note")
	check(Note.REWARD == 8, "REWARD 为 8")
	var sim = fresh()
	check(sim.done.is_empty(), "新档 done 为空")
	check(not sim.done.has(Note.KEY), "新档无笔记键")
	check(Note.load_note(sim) == empty_note(), "无键时 load_note 为空记录")
	check(sim.days.wave == 0, "初始日程波次为 0")
	check(not sim.days.purse.unlocked and sim.days.purse.coins == 150 and sim.bag.money == 150, "初始衣橱未解锁，共用 150 枚")

func _test_locked() -> void:
	var sim = fresh()
	var wave: int = sim.days.wave
	var coins: int = sim.days.purse.coins
	check(not Note.pick(sim, 0, 0), "未解锁 pick(0,0) 拒绝")
	check(not Note.pick(sim, 0, 1), "未解锁 pick(0,1) 拒绝")
	check(not Note.pick(sim, 1, 0), "未解锁 pick(1,0) 拒绝")
	check(not Note.pick(sim, 1, 1), "未解锁 pick(1,1) 拒绝")
	check(Note.collect(sim) == 0, "未解锁 collect 拒绝")
	for pair in [[-1, 0], [2, 0], [0, -1], [0, 2]]:
		check(not Note.pick(sim, pair[0], pair[1]), "未解锁越界 pick(%d,%d) 拒绝" % [pair[0], pair[1]])
	expect_refused(sim, wave, coins, "未解锁")
	check(Note.load_note(sim) == empty_note(), "未解锁 load_note 仍为空记录")

func _test_graduate() -> void:
	var sim = fresh()
	var wave: int = sim.days.wave
	graduate(sim)
	check(sim.done.is_empty(), "通关解锁本身不写笔记键")
	check(Note.load_note(sim) == empty_note(), "通关后无键 load_note 为空记录")
	var coins: int = sim.days.purse.coins
	check(Note.collect(sim) == 0, "通关后两项未挑不发放")
	expect_refused(sim, wave, coins, "通关后空领")
	check(not Note.pick(sim, 0, 2), "通关后越界 choice 拒绝")
	expect_refused(sim, wave, coins, "通关后越界")

func _test_order_0_then_1() -> void:
	var sim = fresh()
	graduate(sim)
	var w: int = sim.days.wave
	check(Note.pick(sim, 0, 1), "裁缝店先记 outfit=1")
	check(Note.load_note(sim) == {"first": 0, "outfit": 1, "car": -1, "kept": false}, "首记后 first=0、car 未记")
	check(note_of(sim) == {"first": 0, "outfit": 1, "car": -1, "kept": false}, "done 键与 load_note 一致")
	check(sim.days.wave == w + 1, "首次记入推进一次波次")
	check(not Note.pick(sim, 0, 0), "同店重复拒绝")
	check(Note.load_note(sim)["outfit"] == 1 and sim.days.wave == w + 1, "重复不覆盖不推进")
	check(Note.pick(sim, 1, 0), "玩具店后记 car=0")
	check(Note.load_note(sim) == {"first": 0, "outfit": 1, "car": 0, "kept": false}, "0 后 1：first 仍 0")
	check(sim.days.wave == w + 2, "第二次记入再推进一次波次")
	var coins: int = sim.days.purse.coins
	check(Note.collect(sim) == 8, "首次领满 8 枚")
	check(sim.days.purse.coins == coins + 8 and Note.load_note(sim)["kept"], "余额 +8 且记 kept")
	check(sim.days.wave == w + 3, "领取推进一次波次")
	check(note_of(sim) == {"first": 0, "outfit": 1, "car": 0, "kept": true}, "领后 done 为完整记录")
	check(Note.collect(sim) == 0 and sim.days.purse.coins == coins + 8, "重放不重领")
	check(sim.days.wave == w + 3, "重放不推进波次")
	check(not Note.pick(sim, 0, 0) and not Note.pick(sim, 1, 1), "kept 后两店都拒")
	check(Note.load_note(sim) == {"first": 0, "outfit": 1, "car": 0, "kept": true}, "kept 后重复不覆盖")
	check(sim.days.wave == w + 3, "kept 后拒绝不推进波次")

func _test_order_1_then_0() -> void:
	var sim = fresh()
	graduate(sim)
	var w: int = sim.days.wave
	check(Note.pick(sim, 1, 1), "玩具店先记 car=1")
	check(Note.load_note(sim) == {"first": 1, "outfit": -1, "car": 1, "kept": false}, "首记后 first=1、outfit 未记")
	check(note_of(sim) == {"first": 1, "outfit": -1, "car": 1, "kept": false}, "done 键与 load_note 一致")
	check(sim.days.wave == w + 1, "首次记入推进一次波次")
	check(not Note.pick(sim, 1, 0), "同店重复拒绝")
	check(Note.load_note(sim)["car"] == 1 and sim.days.wave == w + 1, "重复不覆盖不推进")
	check(Note.pick(sim, 0, 0), "裁缝店后记 outfit=0")
	check(Note.load_note(sim) == {"first": 1, "outfit": 0, "car": 1, "kept": false}, "1 后 0：first 仍 1")
	check(sim.days.wave == w + 2, "第二次记入再推进一次波次")
	var coins: int = sim.days.purse.coins
	check(Note.collect(sim) == 8, "首次领满 8 枚")
	check(sim.days.purse.coins == coins + 8 and Note.load_note(sim)["kept"], "余额 +8 且记 kept")
	check(sim.days.wave == w + 3, "领取推进一次波次")
	check(note_of(sim) == {"first": 1, "outfit": 0, "car": 1, "kept": true}, "领后 done 为完整记录")
	check(Note.collect(sim) == 0 and sim.days.purse.coins == coins + 8, "重放不重领")
	check(sim.days.wave == w + 3, "重放不推进波次")
	check(not Note.pick(sim, 0, 1) and not Note.pick(sim, 1, 0), "kept 后两店都拒")
	check(Note.load_note(sim) == {"first": 1, "outfit": 0, "car": 1, "kept": true}, "kept 后重复不覆盖")
	check(sim.days.wave == w + 3, "kept 后拒绝不推进波次")

func _test_bounds() -> void:
	var sim = fresh()
	var opening: int = sim.bag.money
	graduate(sim)
	var w: int = sim.days.wave
	for pair in [[-1, 0], [2, 0], [-9, 1], [3, 1], [7, 7], [0, -1], [0, 2], [0, -8], [0, 9], [1, -1], [1, 2], [-1, -1]]:
		check(not Note.pick(sim, pair[0], pair[1]), "越界 pick(%d,%d) 拒绝" % [pair[0], pair[1]])
	expect_refused(sim, w, opening, "越界参数")
	check(Note.pick(sim, 1, 0), "越界后首个合法记录仍可写入")

func _test_needs_two() -> void:
	var sim = fresh()
	var opening: int = sim.bag.money
	graduate(sim)
	var w: int = sim.days.wave
	check(Note.collect(sim) == 0, "未挑任何项不发放")
	expect_refused(sim, w, opening, "空领")
	check(Note.pick(sim, 0, 0), "只挑裁缝店")
	w = sim.days.wave
	check(Note.collect(sim) == 0, "只挑一项不发放")
	check(Note.load_note(sim) == {"first": 0, "outfit": 0, "car": -1, "kept": false}, "只挑一项时不记 kept")
	check(sim.days.wave == w, "不足两项的领取不推进波次")
	check(Note.pick(sim, 1, 1), "补挑玩具店")
	check(Note.collect(sim) == 8 and sim.days.purse.coins == opening + 8 and sim.bag.money == opening + 8, "两项齐后领 8 枚")

func _test_caps() -> void:
	# 剩余空间不足时保留领取资格。
	var sim = fresh()
	graduate(sim)
	sim.days.purse.coins = Purse.MAX_COINS - 3
	check(Note.pick(sim, 0, 0) and Note.pick(sim, 1, 1), "近上限两项记入")
	var w: int = sim.days.wave
	var before: Dictionary = sim.done.duplicate(true)
	check(Note.collect(sim) == 0, "放不下 8 枚时整笔拒绝")
	check(sim.days.purse.coins == Purse.MAX_COINS - 3 and sim.bag.money == Purse.MAX_COINS - 3, "拒绝后余额不变")
	check(sim.done == before and not Note.load_note(sim)["kept"], "笔记原样待领")
	check(sim.days.wave == w, "未发放不推进波次")
	sim.bag.money -= 5
	check(Note.collect(sim) == 8 and sim.bag.money == Purse.MAX_COINS and Note.load_note(sim)["kept"] and sim.days.wave == w + 1, "腾出空间后可领足额")
	check(Note.collect(sim) == 0 and sim.days.wave == w + 1 and sim.bag.money == Purse.MAX_COINS, "领后重放不重发")
	# 恰好差 8 枚足额发放。
	var exact = fresh()
	graduate(exact)
	exact.days.purse.coins = Purse.MAX_COINS - 8
	check(Note.pick(exact, 1, 0) and Note.pick(exact, 0, 1), "差 8 枚两项记入")
	check(Note.collect(exact) == 8 and exact.days.purse.coins == Purse.MAX_COINS, "恰好差 8 枚足额发放")
	# 满额时不改笔记。
	var full = fresh()
	graduate(full)
	full.days.purse.coins = Purse.MAX_COINS
	check(Note.pick(full, 0, 0) and Note.pick(full, 1, 1), "满额两项记入")
	w = full.days.wave
	check(Note.collect(full) == 0, "满额发放为 0 枚")
	check(full.days.purse.coins == Purse.MAX_COINS, "满额余额不变")
	check(not Note.load_note(full)["kept"], "满额不记为已领")
	check(note_of(full) == {"first": 0, "outfit": 0, "car": 1, "kept": false}, "满额保留原笔记")
	check(full.days.wave == w, "满额领取不推进波次")
	check(Note.collect(full) == 0, "满额重放为 0")
	# 距离足额仅差 1 枚也应拒绝。
	var odd = fresh()
	graduate(odd)
	odd.days.purse.coins = Purse.MAX_COINS - 7
	check(Note.pick(odd, 0, 1) and Note.pick(odd, 1, 0), "奖励溢出时两项仍可记入")
	w = odd.days.wave
	check(Note.collect(odd) == 0, "奖励溢出拒绝")
	check(odd.days.purse.coins == Purse.MAX_COINS - 7, "奖励溢出时不改余额")
	check(not Note.load_note(odd)["kept"], "奖励溢出不记已领")
	check(odd.days.wave == w, "奖励溢出不推进波次")
	var neg = fresh()
	graduate(neg)
	neg.days.purse.coins = -1
	check(Note.pick(neg, 1, 1) and Note.pick(neg, 0, 0), "负余额时两项仍可记入")
	w = neg.days.wave
	check(Note.collect(neg) == 0 and neg.days.purse.coins == -1, "负余额拒绝且不改余额")
	check(not Note.load_note(neg)["kept"] and neg.days.wave == w, "负余额不记已领不推进")

func _test_no_cross() -> void:
	var sim = fresh()
	graduate(sim)
	sim.done["叠被子"] = true
	sim.done["街坊委托"] = true
	sim.done["bell"] = 123.45
	var done_base: Dictionary = sim.done.duplicate(true)
	sim.days.purse.coins = 5
	check(sim.days.purse.accept(0), "接原 0 号支线")
	sim.days.purse.check_bear(true)
	check(sim.days.purse.quest == 0 and sim.days.purse.ready, "原支线进行中且待交")
	var purse_base: Dictionary = sim.days.purse.save()
	var w: int = sim.days.wave
	check(Note.pick(sim, 0, 1), "笔记记裁缝店")
	check(Note.pick(sim, 1, 0), "笔记记玩具店")
	check(Note.collect(sim) == 8, "笔记发放 8 枚")
	check(sim.done.size() == done_base.size() + 1, "done 只新增一个键")
	for key in done_base:
		check(sim.done[key] == done_base[key], "原任务不被串改：" + str(key))
	check(note_of(sim) == {"first": 0, "outfit": 1, "car": 0, "kept": true}, "新键只记录笔记字段")
	var now: Dictionary = sim.days.purse.save()
	check(now["coins"] == purse_base["coins"] + 8, "余额只增加发放的 8 枚")
	for field in ["version", "unlocked", "owned", "quest", "ready", "cleared"]:
		check(now[field] == purse_base[field], "原支线 %s 不被串改" % field)
	check(sim.days.wave == w + 3, "波次只按笔记两记一领推进")

func _test_old_save_without_key() -> void:
	var old = fresh()
	check(old.save_at(SAVE_DIR + "outing_old.cfg"), "旧档落盘")
	check(not old.done.has(Note.KEY), "旧档无笔记键")
	var loaded = fresh()
	check(loaded.read_at(SAVE_DIR + "outing_old.cfg"), "读旧档成功")
	check(Note.load_note(loaded) == empty_note(), "旧档读出空笔记")
	check(not loaded.done.has(Note.KEY), "读旧档不补写笔记键")
	check(not Note.pick(loaded, 0, 0) and Note.collect(loaded) == 0, "旧档未解锁时笔记照旧拒绝")
	graduate(loaded)
	check(Note.pick(loaded, 0, 1) and Note.pick(loaded, 1, 0), "旧档通关后笔记可用")
	check(Note.collect(loaded) == 8 and loaded.days.purse.coins == old.bag.money + 8, "旧档通关后可领 8 枚")

func _test_wallet_migration() -> void:
	var legacy = fresh()
	graduate(legacy)
	check(Note.pick(legacy, 0, 1) and Note.pick(legacy, 1, 0), "旧档留有待领便条")
	var cfg: ConfigFile = legacy.snapshot()
	var days: Dictionary = cfg.get_value("life", "days")
	var bag: Dictionary = cfg.get_value("life", "bag")
	bag.version = 1
	bag.money = 73
	days.purse.version = 1
	days.purse.coins = 19
	cfg.set_value("life", "bag", bag)
	cfg.set_value("life", "days", days)
	var path := SAVE_DIR + "outing_merge.cfg"
	var loaded = fresh()
	check(cfg.save(path) == OK and loaded.read_at(path), "两笔非零旧账可以读入")
	check(loaded.bag.money == 92 and loaded.days.purse.coins == 92, "73 与 19 合为 92 枚")
	check(Note.collect(loaded) == 8 and loaded.bag.money == 100 and loaded.days.purse.coins == 100, "合账后首次领取只增 8 枚")
	var current: ConfigFile = loaded.snapshot()
	var shared_bag: Dictionary = current.get_value("life", "bag")
	var shared_days: Dictionary = current.get_value("life", "days")
	check(shared_bag.version == 2 and shared_days.purse.version == 2 and shared_bag.money == 100 and shared_days.purse.coins == 100, "新档版本和余额一致")
	var replay = fresh()
	check(current.save(path) == OK and replay.read_at(path), "合账后再读")
	check(replay.bag.money == 100 and replay.days.purse.coins == 100 and Note.load_note(replay).kept, "新档不二次相加")
	check(Note.collect(replay) == 0 and replay.bag.money == 100, "已领便条不重发")
	bag.money = Purse.MAX_COINS - 19
	cfg.set_value("life", "bag", bag)
	var exact = fresh()
	check(cfg.save(path) == OK and exact.read_at(path), "旧账相加恰好达到上限仍可读入")
	check(exact.bag.money == Purse.MAX_COINS and exact.days.purse.coins == Purse.MAX_COINS, "合账边界不截断")
	var before_bag: Dictionary = replay.bag.dump()
	var before_days: Dictionary = replay.days.save().duplicate(true)
	var before_done: Dictionary = replay.done.duplicate(true)
	var before_wave: int = replay.days.wave
	for sample in [[1, Purse.MAX_COINS - 18, 1, 19], [2, 73, 2, 74], [1, 73, 2, 73], [2, 73, 1, 73]]:
		bag.version = sample[0]
		bag.money = sample[1]
		days.purse.version = sample[2]
		days.purse.coins = sample[3]
		cfg.set_value("life", "bag", bag)
		cfg.set_value("life", "days", days)
		check(cfg.save(path) == OK and not replay.read_at(path), "拒绝合账溢出、余额或版本不一致 %s" % str(sample))
		check(replay.bag.dump() == before_bag and replay.days.save() == before_days and replay.done == before_done and replay.days.wave == before_wave, "拒绝整档后保留钱包、进度和已领便条")

func _test_save_load_continue() -> void:
	var a = fresh()
	var opening: int = a.bag.money
	graduate(a)
	check(Note.pick(a, 0, 1), "存档前记裁缝店")
	check(a.save_at(SAVE_DIR + "outing_mid.cfg"), "半途存档落盘")
	var b = fresh()
	check(b.read_at(SAVE_DIR + "outing_mid.cfg"), "读半途存档成功")
	check(Note.load_note(b) == {"first": 0, "outfit": 1, "car": -1, "kept": false}, "读档还原半途记录")
	# wave 是本局变更计数（life_menu 变更签名用），不在 days.save() 里，读档归 0 后按相对增量推进。
	check(b.days.purse.coins == opening and b.bag.money == opening, "读档还原余额")
	check(b.days.wave == 0, "波次不入档，读档从 0 重新计数")
	check(b.days.tale.key == "end" and b.days.purse.unlocked, "读档保持通关态")
	check(not Note.pick(b, 0, 0), "读档后同店重复仍拒绝")
	check(Note.pick(b, 1, 0), "读档后补挑玩具店")
	check(Note.collect(b) == 8 and b.days.purse.coins == opening + 8 and b.bag.money == opening + 8, "读档后领 8 枚")
	check(b.days.wave == 2, "读档后波次按相对增量推进")
	check(b.save_at(SAVE_DIR + "outing_done.cfg"), "领后存档落盘")
	var c = fresh()
	check(c.read_at(SAVE_DIR + "outing_done.cfg"), "读领后存档成功")
	check(Note.load_note(c) == {"first": 0, "outfit": 1, "car": 0, "kept": true}, "读档还原已领记录")
	check(Note.collect(c) == 0 and c.days.purse.coins == opening + 8 and c.bag.money == opening + 8, "读档后重放不重领")
	check(not Note.pick(c, 0, 0) and not Note.pick(c, 1, 1), "读档后 kept 仍拒绝重复")

func _test_bad_key_in_file() -> void:
	var a = fresh()
	var opening: int = a.bag.money
	graduate(a)
	check(Note.pick(a, 0, 0), "坏档来源先正常记一项")
	check(a.save_at(SAVE_DIR + "outing_badkey.cfg"), "坏档来源存档落盘")
	var cfg := ConfigFile.new()
	check(cfg.load(SAVE_DIR + "outing_badkey.cfg") == OK, "读回存档文件")
	var done: Dictionary = cfg.get_value("life", "done")
	done[Note.KEY] = "junk"
	cfg.set_value("life", "done", done)
	check(cfg.save(SAVE_DIR + "outing_badkey.cfg") == OK, "写回类型损坏的笔记记录")
	var b = fresh()
	check(b.read_at(SAVE_DIR + "outing_badkey.cfg"), "含坏键存档仍可读入（done 整体是字典）")
	var w: int = b.days.wave
	check(Note.load_note(b) == empty_note(), "坏键按空记录读出")
	check(b.done.has(Note.KEY) and b.done[Note.KEY] == "junk", "坏键原样保留不覆盖")
	check(Note.collect(b) == 0 and b.days.purse.coins == opening and b.bag.money == opening, "坏键不发放")
	check(not Note.pick(b, 0, 0) and not Note.pick(b, 1, 1), "坏键拒绝新记")
	check(b.done[Note.KEY] == "junk", "拒绝后坏键仍未覆盖")
	check(b.days.wave == w, "坏键期间波次不变")
	# 取值越界的字典坏记录也走一遍真实存档。
	var bad_dict: Dictionary = {"first": 2, "outfit": 0, "car": 0, "kept": false}
	done[Note.KEY] = bad_dict
	cfg.set_value("life", "done", done)
	check(cfg.save(SAVE_DIR + "outing_badkey2.cfg") == OK, "写回取值越界的笔记记录")
	var c = fresh()
	check(c.read_at(SAVE_DIR + "outing_badkey2.cfg"), "含取值越界记录的存档仍可读入")
	w = c.days.wave
	check(Note.load_note(c) == empty_note(), "取值越界按空记录读出")
	check(c.done[Note.KEY] == bad_dict, "取值越界记录原样保留")
	check(Note.collect(c) == 0 and not Note.pick(c, 1, 1), "取值越界不发放不记入")
	check(c.days.wave == w, "取值越界不推进波次")

func _test_bad_records_in_memory() -> void:
	var full: Dictionary = {"first": 0, "outfit": 0, "car": 0, "kept": false}
	var bads: Array = ["junk", 3, null, [], true, {}]
	for field in ["first", "outfit", "car", "kept"]:
		var missing: Dictionary = full.duplicate(true)
		missing.erase(field)
		bads.append(missing)
	for bad in [
		{"first": "0", "outfit": 0, "car": 0, "kept": false},
		{"first": 0.0, "outfit": 0, "car": 0, "kept": false},
		{"first": 0, "outfit": "1", "car": 0, "kept": false},
		{"first": 0, "outfit": 1.5, "car": 0, "kept": false},
		{"first": 0, "outfit": 0, "car": null, "kept": false},
		{"first": 0, "outfit": 0, "car": 0, "kept": 1},
		{"first": 0, "outfit": 0, "car": 0, "kept": "yes"},
		{"first": -2, "outfit": 0, "car": 0, "kept": false},
		{"first": 2, "outfit": 0, "car": 0, "kept": false},
		{"first": 0, "outfit": -2, "car": 0, "kept": false},
		{"first": 0, "outfit": 2, "car": 0, "kept": false},
		{"first": 0, "outfit": 0, "car": -3, "kept": false},
		{"first": 0, "outfit": 0, "car": 5, "kept": false},
		{"first": -1, "outfit": 0, "car": -1, "kept": false},
		{"first": -1, "outfit": -1, "car": 1, "kept": false},
		{"first": 0, "outfit": -1, "car": 0, "kept": false},
		{"first": 1, "outfit": 0, "car": -1, "kept": false},
		{"first": 0, "outfit": 0, "car": -1, "kept": true},
		{"first": -1, "outfit": -1, "car": -1, "kept": true},
		{"first": 0, "outfit": -1, "car": -1, "kept": true},
	]:
		bads.append(bad)
	var sim = fresh()
	graduate(sim)
	sim.days.purse.coins = 5
	var w: int = sim.days.wave
	for bad in bads:
		sim.done[Note.KEY] = bad.duplicate(true) if bad is Dictionary else bad
		check(Note.load_note(sim) == empty_note(), "坏记录按空读出：" + str(bad))
		check(not Note.pick(sim, 0, 0) and not Note.pick(sim, 1, 1), "坏记录拒绝记入：" + str(bad))
		check(Note.collect(sim) == 0, "坏记录不发放：" + str(bad))
		check(sim.done[Note.KEY] == bad, "坏记录原样保留：" + str(bad))
		check(sim.days.wave == w and sim.days.purse.coins == 5, "坏记录不改波次与余额：" + str(bad))
		sim.done.erase(Note.KEY)
	# 换成完整合法记录后可正常领取：拒绝不锁死台账。
	sim.done[Note.KEY] = {"first": 0, "outfit": 1, "car": 0, "kept": false}
	check(Note.collect(sim) == 8 and sim.days.purse.coins == 13, "修复为合法记录后可领 8 枚")

func _test_snapshot_isolation() -> void:
	var sim = fresh()
	var opening: int = sim.bag.money
	graduate(sim)
	check(Note.pick(sim, 0, 1), "隔离用例记裁缝店")
	check(Note.pick(sim, 1, 0), "隔离用例记玩具店")
	var stored: Dictionary = note_of(sim)
	var snap: Dictionary = Note.load_note(sim)
	var snap2: Dictionary = Note.load_note(sim)
	check(snap == snap2 and snap == stored, "两次快照与台账一致")
	snap["first"] = 9
	snap["outfit"] = 9
	snap["car"] = 9
	snap["kept"] = true
	snap["extra"] = "x"
	check(Note.load_note(sim) == stored, "改快照不影响 load_note")
	check(note_of(sim) == stored, "改快照不影响 done 台账")
	check(sim.days.wave == 2 and sim.days.purse.coins == opening, "改快照不改波次与余额")
	check(Note.collect(sim) == 8, "改快照后台账照常发放")
	var after: Dictionary = note_of(sim)
	var snap3: Dictionary = Note.load_note(sim)
	snap3["kept"] = false
	check(snap3 != after and Note.load_note(sim) == after, "再改快照仍不影响台账")
	check(sim.days.purse.coins == opening + 8, "快照改动不改余额")
