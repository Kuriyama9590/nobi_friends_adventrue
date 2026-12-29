extends SceneTree
## 由 tools/verify_winter_cloud.py 驱动。不同进程共享各自设备的临时 user://。
## 禁止打印请求、响应、环境变量和同步码。失败只输出可定位的检查编号。

const Sim = preload("res://snow_street/life_state.gd")
const CloudSave = preload("res://snow_street/cloud_save.gd")
const SaveTransfer = preload("res://snow_street/save_transfer.gd")
const TOKEN_ENV := "NOBI_T007_EPHEMERAL"
const BACKUPS := "user://backups"
const DEVICES := {"seed":"A", "receive":"B", "trade":"A", "rollback":"B", "revoked":"B", "verify":"A"}
const COST := {"daily":4, "story":3}
const PHOTO := {"daily":"1798500000001", "story":"1798500000002"}

var paths: Array = []
var cloud := CloudSave.new()
var transfer := SaveTransfer.new()
var phase := ""
var endpoint := ""
var checks := 0
var failures := 0
var replies := 0
var reply: Dictionary = {}

func normalized(path: String) -> String:
	var value := path.replace("\\", "/").simplify_path().trim_suffix("/")
	return value.to_lower() if OS.get_name() == "Windows" else value

func isolated(args: PackedStringArray) -> bool:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		return false
	if args.size() != 4 or args[0] != "--isolated" or not DEVICES.has(args[1]) or DEVICES[args[1]] != args[2]:
		return false
	var home := normalized(ProjectSettings.globalize_path("res://builds/verify/snow-cloud-roundtrip/" + args[2] + "/appdata"))
	for key in ["APPDATA", "LOCALAPPDATA"]:
		if normalized(OS.get_environment(key)) != home:
			return false
	var user := normalized(OS.get_user_data_dir())
	if not user.begins_with(home + "/") or normalized(ProjectSettings.globalize_path("user://")) != user:
		return false
	var port := int(args[3])
	return str(port) == args[3] and port > 0 and port <= 65535

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not isolated(args):
		printerr("ABORT T007 isolation")
		quit(2)
		return
	phase = args[1]
	endpoint = "http://127.0.0.1:" + args[3]
	run.call_deferred()

func check(ok: bool) -> bool:
	checks += 1
	if not ok:
		failures += 1
		var frames := get_stack()
		var line := int(frames[1].get("line", 0)) if frames.size() > 1 else 0
		print("FAIL T007 #", checks, " line=", line)
	return ok

func manual(slot: String) -> String:
	return "user://winter_life_1.daily.cfg" if slot == "daily" else "user://winter_life_1.cfg"

func other(slot: String) -> String:
	return "story" if slot == "daily" else "daily"

func read_bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()

func finished(ok: bool, action: String, status: int, result: Dictionary) -> void:
	replies += 1
	reply = {"ok":ok, "action":action, "status":status, "result":result}

func request(method: String, args: Array, status: int, duplicate := false) -> Dictionary:
	var serial := replies
	var action := "history" if method == "list_history" else method
	if not check(cloud.callv(method, args) == true and cloud.busy):
		return {}
	if duplicate:
		# 同一帧再次请求另一条入口，必须拒绝且不抢占首次回执。
		check(not cloud.fetch(other(args[0])) and cloud.busy and serial == replies)
	var deadline := Time.get_ticks_msec() + 25000
	while replies == serial and Time.get_ticks_msec() < deadline:
		await process_frame
	if not check(replies == serial + 1 and not cloud.busy):
		cloud.cancel()
		return {}
	await process_frame
	check(replies == serial + 1 and reply.action == action and reply.status == status)
	check(reply.ok == (status == 200) and cloud.last_code == status)
	print("T007_HTTP %s %s %d" % [args[0], action, reply.status])
	var result: Dictionary = reply.result
	if status != 401:
		check(result.get("slot") == args[0])
	if status == 404:
		check(result.get("not_found") == true)
	elif status == 401:
		check(result.get("auth_invalid") == true and not result.has("bytes"))
	elif status == 409:
		check(result.get("conflict") == true)
	return result

func upload(slot: String, raw: PackedByteArray, base: int) -> void:
	var receipt := await request("upload", [slot, raw, base], 200, true)
	check(receipt.get("revision") == base + 1 and receipt.get("sha256") == SaveTransfer.sha256_hex(raw))

func download(slot: String, revision: int, expected: int) -> Dictionary:
	var record := await request("download", [slot, revision], 200)
	var raw: PackedByteArray = record.get("bytes", PackedByteArray())
	check(not raw.is_empty() and record.get("revision") == expected)
	check(record.get("sha256") == SaveTransfer.sha256_hex(raw))
	return record

func history(slot: String, expected: Array) -> void:
	var result := await request("list_history", [slot], 200)
	var versions: Array = result.get("versions", [])
	if not check(result.has("versions") and versions.size() == expected.size()):
		return
	for i in expected.size():
		check(versions[i].revision == expected.size() - i)
		check(versions[i].sha256 == SaveTransfer.sha256_hex(expected[i]))

func balance(sim: Sim, amount: int) -> bool:
	return sim.bag.money == amount and sim.days.purse.coins == amount

func verify_file(slot: String, path: String, amount: int) -> bool:
	var sim := Sim.new(paths)
	var cfg := ConfigFile.new()
	if not check(sim.read_at(path) and cfg.load(path) == OK):
		return false
	var bag: Dictionary = cfg.get_value("life", "bag")
	var days: Dictionary = cfg.get_value("life", "days")
	check(bag.version == 2 and days.purse.version == 2)
	check(bag.money == amount and days.purse.coins == amount and balance(sim, amount))
	print("T007_WALLET %s %d %d" % [slot, bag.money, days.purse.coins])
	check(sim.days.tale.key == ("daily" if slot == "daily" else "paper"))
	check(sim.days.photos.size() == 1 and sim.days.photos[0].id == PHOTO[slot])
	return failures == 0

func seed_slot(slot: String) -> void:
	await request("fetch", [slot], 404)
	await history(slot, [])
	var sim := Sim.new(paths)
	if slot == "daily":
		sim.days.tale.key = "daily"
		sim.days.first_christmas = false
		sim.days.purse.unlock()
		sim.date = 26
		sim.minutes = 540.
		for i in 5:
			sim.people[i].zone = 1
			sim.people[i].p = sim.position_for(1, Vector2(14.55, 2.05), i)
			sim.people[i].look = 12
	else:
		sim.days.tale.key = "paper"
		sim.days.purse.unlocked = false
	sim.days.tale.line = 0
	check(balance(sim, 150))
	var picture := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	picture.fill(Color.RED if slot == "daily" else Color.GREEN)
	check(picture.save_png("user://winter_album/" + PHOTO[slot] + ".png") == OK)
	sim.days.add_print(PHOTO[slot], "T007 " + slot, false)
	var path := manual(slot)
	if not check(sim.save_at(path, int(Time.get_unix_time_from_system() * 1000.))):
		return
	if not verify_file(slot, path, 150):
		return
	var raw := read_bytes(path)
	var prepared := transfer.prepare_upload(slot, path)
	if not check(prepared.get("bytes") == raw):
		return
	check(not cloud.upload(other(slot), raw, 0) and not cloud.busy)
	await upload(slot, prepared.bytes, 0)
	var fetched := await request("fetch", [slot], 200)
	check(fetched.get("revision") == 1 and not fetched.has("bytes"))

func receive(slot: String) -> void:
	var path := manual(slot)
	var expected: Dictionary = transfer.fingerprints(path)
	check(not expected.is_empty() and not FileAccess.file_exists(path))
	var record := await download(slot, 1, 1)
	var raw: PackedByteArray = record.get("bytes", PackedByteArray())
	if not check(transfer.safe_write_bytes(slot, path, raw, BACKUPS, expected)):
		return
	check(read_bytes(path) == raw)
	verify_file(slot, path, 150)
	check(not FileAccess.file_exists("user://winter_album/" + PHOTO[slot] + ".png"))
	var wrong := other(slot)
	var elsewhere := manual(wrong)
	var prior: Dictionary = transfer.fingerprints(elsewhere)
	check(not transfer.safe_write_bytes(wrong, elsewhere, raw, BACKUPS, prior))
	check(not transfer.restore_cloud(wrong, elsewhere, BACKUPS, record, prior))
	check(prior == transfer.fingerprints(elsewhere))

func trade(slot: String) -> void:
	var path := manual(slot)
	var sim := Sim.new(paths)
	if not check(sim.read_at(path) and balance(sim, 150)):
		return
	check(sim.bag.buy(0, "牛奶" if slot == "daily" else "胡萝卜"))
	var amount := 150 - int(COST[slot])
	check(balance(sim, amount))
	var auto_path := SaveTransfer.auto_paths(path)[0]
	var stamp := int(Time.get_unix_time_from_system() * 1000.)
	check(sim.save_at(auto_path, stamp))
	if not verify_file(slot, auto_path, amount):
		return
	var raw := read_bytes(auto_path)
	var chosen: Dictionary = transfer.prepare_upload(slot, path)
	if not check(chosen.get("source") == "auto_a" and chosen.get("bytes") == raw):
		return
	await upload(slot, chosen.bytes, 1)
	var current := await download(slot, 0, 2)
	check(current.get("bytes") == raw)

func rollback(slot: String) -> void:
	var path := manual(slot)
	var original := read_bytes(path)
	var autos := SaveTransfer.auto_paths(path)
	var stale: Dictionary = transfer.fingerprints(path)
	var sim := Sim.new(paths)
	if not check(sim.read_at(path) and balance(sim, 150)):
		return
	check(sim.bag.buy(0, "热可可") and balance(sim, 145))
	check(sim.save_at(autos[0]))
	var local := read_bytes(autos[0])
	check(sim.bag.buy(0, "热可可") and balance(sim, 140))
	check(sim.save_at(autos[1]))
	var newer := read_bytes(autos[1])
	var current: Dictionary = transfer.fingerprints(path)
	check(current != stale)
	await request("upload", [slot, newer, 1], 409)
	check(current == transfer.fingerprints(path))
	var latest := await download(slot, 0, 2)
	var changed: PackedByteArray = latest.get("bytes", PackedByteArray())
	check(changed != original and changed != newer)
	await history(slot, [changed, original])
	var first := await download(slot, 1, 1)
	check(first.get("bytes") == original)
	await request("download", [slot, 99], 404)
	# 确认框打开后两个自动槽都变了，旧指纹不能授权覆盖。
	check(not transfer.restore_cloud(slot, path, BACKUPS, latest, stale))
	check(not transfer.safe_write_bytes(slot, path, changed, BACKUPS, stale))
	check(current == transfer.fingerprints(path))
	if not check(transfer.restore_cloud(slot, path, BACKUPS, latest, current)):
		return
	var backup: String = transfer.last_metadata.get("backup_dir", "")
	if not check(not backup.is_empty()):
		return
	check(read_bytes(backup.path_join("manual.cfg")) == original)
	check(read_bytes(backup.path_join("auto_a.cfg")) == local)
	check(read_bytes(backup.path_join("auto_b.cfg")) == newer)
	check(not FileAccess.file_exists(autos[0]) and not FileAccess.file_exists(autos[1]))
	check(read_bytes(path) == changed)
	verify_file(slot, path, 150 - int(COST[slot]))
	var fresh: Dictionary = transfer.fingerprints(path)
	if not check(transfer.restore_cloud(slot, path, BACKUPS, first, fresh)):
		return
	var rollback_dir: String = transfer.last_metadata.get("backup_dir", "")
	check(not rollback_dir.is_empty() and rollback_dir != backup and read_bytes(rollback_dir.path_join("manual.cfg")) == changed)
	check(read_bytes(path) == original)
	verify_file(slot, path, 150)
	# 恢复旧内容后以当前云端版本为基线发布新版本，历史仍完整保留。
	await upload(slot, read_bytes(path), 2)
	await history(slot, [original, changed, original])

func verify(slot: String) -> void:
	var path := manual(slot)
	var original := read_bytes(path)
	var changed := read_bytes(SaveTransfer.auto_paths(path)[0])
	var latest := await download(slot, 0, 3)
	var second := await download(slot, 2, 2)
	check(latest.get("bytes") == original and second.get("bytes") == changed)
	await history(slot, [original, changed, original])
	verify_file(slot, path, 150)
	verify_file(slot, SaveTransfer.auto_paths(path)[0], 150 - int(COST[slot]))

func run() -> void:
	var district: Node = load("res://snow_street/district.scn").instantiate()
	paths = district.get_meta("paths")
	district.free()
	if not check(not paths.is_empty() and transfer.has_method("fingerprints")):
		quit(1)
		return
	transfer.world_paths = paths
	cloud.world_paths = paths
	root.add_child(cloud)
	cloud.cloud_finished.connect(finished)
	var code := OS.get_environment(TOKEN_ENV)
	OS.unset_environment(TOKEN_ENV)
	if not check(CloudSave.is_valid_sync_code(code)):
		quit(1)
		return
	if phase == "seed":
		var wrong := ("0" if code[0] != "0" else "1") + code.substr(1)
		check(cloud.configure(endpoint, wrong))
		await request("fetch", ["daily"], 401)
		check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://winter_album")) == OK)
	check(cloud.configure(endpoint, code))
	code = ""
	for slot: String in ["daily", "story"]:
		var before: Dictionary = transfer.fingerprints(manual(other(slot)))
		match phase:
			"seed": await seed_slot(slot)
			"receive": await receive(slot)
			"trade": await trade(slot)
			"rollback": await rollback(slot)
			"revoked":
				await request("download", [slot], 401)
				await request("upload", [slot, read_bytes(manual(slot)), 3], 401)
				verify_file(slot, manual(slot), 150)
			"verify": await verify(slot)
		check(before == transfer.fingerprints(manual(other(slot))))
		if failures > 0:
			break
	cloud.clear_auth()
	cloud.queue_free()
	await process_frame
	print("T007 %s %d checks, %d failures" % [phase, checks, failures])
	quit(1 if failures else 0)
