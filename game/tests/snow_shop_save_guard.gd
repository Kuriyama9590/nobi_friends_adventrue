extends SceneTree
## 25 号「咔嗒玩具屋」命名全链路 + 圣诞存档同秒坏档/双进程互斥锁边界测试。

const Checkpoint := preload("res://snow_street/winter_checkpoint.gd")
const ShopPlan := preload("res://snow_street/shop_plan.gd")
const ShopCatalog := preload("res://snow_street/shop_catalog.gd")

class FakeSim:
	var good_paths: Dictionary = {}
	func read_at(p: String) -> bool:
		return good_paths.get(p, false)
	func snapshot() -> ConfigFile:
		var cfg := ConfigFile.new()
		cfg.set_value("life", "day", 1)
		return cfg

class FakeGame:
	var user_save := ""
	var sim := FakeSim.new()
	var title := {"active": false}
	var welcome := {"active": false}
	var snapping := false
	var eve := {"capturing": false}
	var tale := {"prior_save": false}
	var outing := {"active": false, "replay": false}
	var ui = null

func _init() -> void:
	var checks := 0
	var failures := 0

	# 1. 25 号「咔嗒玩具屋」全链路核对
	var plan_name: String = ShopPlan.NAMES[25 - ShopPlan.FIRST]
	checks += 1
	if plan_name != "咔嗒玩具屋":
		push_error("ShopPlan 25 名称错误: " + plan_name)
		failures += 1
	var cat_src := FileAccess.get_file_as_string("res://snow_street/shop_catalog.gd")
	checks += 1
	if cat_src.find("\"咔嗒玩具屋\"") < 0:
		push_error("ShopCatalog 缺少 咔嗒玩具屋")
		failures += 1
	var outing_src := FileAccess.get_file_as_string("res://snow_street/outing.gd")
	checks += 1
	if outing_src.find("去玩具店") >= 0 or outing_src.find("去咔嗒玩具屋") < 0:
		push_error("outing.gd 未统一为 去咔嗒玩具屋")
		failures += 1

	# 2. 同秒坏档（缺 saved_ms）优先落回合法档测试
	var tmp_dir := "user://test_ckpt_guard_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(tmp_dir))
	var slot := tmp_dir + "/winter_life_1.cfg"
	var cp := Checkpoint.new()
	cp.bind(slot)
	var a: String = cp.auto_paths[0]
	var b: String = cp.auto_paths[1]

	# 写合法旧档 a（缺 saved_ms，如 0.4.0 档）和同秒坏档 b
	var cfg_a := ConfigFile.new()
	cfg_a.set_value("life", "day", 1)
	assert(cfg_a.save(a) == OK)
	var fb := FileAccess.open(b, FileAccess.WRITE)
	fb.store_string("[[[CORRUPTED_NO_MS")
	fb.close()

	var date_a: int = cp._date(a)
	var date_b: int = cp._date(b)
	checks += 1
	if date_a <= date_b:
		push_error("同秒合法无 saved_ms 档排序未优于坏档: a=%d b=%d" % [date_a, date_b])
		failures += 1

	var g := FakeGame.new()
	g.user_save = slot
	g.sim.good_paths[a] = true
	g.sim.good_paths[b] = false
	var ok_read: bool = cp.read(g)
	checks += 1
	if not ok_read or cp.loaded != a:
		push_error("读档未落回合法档 a: ok=%s loaded=%s" % [str(ok_read), cp.loaded])
		failures += 1

	# 3. 另一进程持有锁时 _acquire_lock 应返回 false
	var lp := ProjectSettings.globalize_path(slot + ".lock")
	var fl := FileAccess.open(lp, FileAccess.WRITE)
	fl.store_string("999999")
	fl.close()
	checks += 1
	if cp._acquire_lock():
		push_error("外部进程持锁时 _acquire_lock 不应成功")
		failures += 1

	# 清除外部锁后本进程获取并释放锁应成功
	DirAccess.remove_absolute(lp)
	checks += 1
	if not cp._acquire_lock():
		push_error("无锁时 _acquire_lock 失败")
		failures += 1
	cp._release_lock()
	checks += 1
	if FileAccess.file_exists(lp):
		push_error("_release_lock 未清理锁文件")
		failures += 1

	# 清理临时目录
	for p in [a, b, slot]:
		var gp := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(gp):
			DirAccess.remove_absolute(gp)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_dir))

	print("SHOP_SAVE_GUARD checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
