extends SceneTree
## 仅在 verify_snow_suite.py 的临时工程和隔离 appdata 中运行。
## 不接受外部目录参数，不访问网络。用真实落盘边界和新 Transfer 实例模拟重启。

const Sim := preload("res://snow_street/life_state.gd")
const Transfer := preload("res://snow_street/save_transfer.gd")
const Store := preload("res://snow_street/save_store.gd")
const NAMES := ["manual", "auto_a", "auto_b"]
const LARGE := 9007199254740993
const LIMIT := 9223372036854775807
const MARK := '"T007_VALUE"'

var checks := 0
var failures := 0
var work := ""
var paths: Array = []
var samples: Array[PackedByteArray] = []
var serial := 0


func _normalize(path: String) -> String:
	var absolute := ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path().trim_suffix("/")
	return absolute.to_lower() if OS.get_name() == "Windows" else absolute


func _isolated() -> bool:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		return false
	if OS.get_cmdline_user_args() != PackedStringArray(["--isolated"]):
		return false
	var base := _normalize("res://builds/verify")
	var home := _normalize(OS.get_environment("APPDATA"))
	var user := _normalize("user://")
	return home.begins_with(base + "/") and home.ends_with("/appdata") \
		and home == _normalize(OS.get_environment("LOCALAPPDATA")) \
		and user == _normalize(OS.get_user_data_dir()) and user.begins_with(home + "/")


func _initialize() -> void:
	if not _isolated():
		printerr("TRANSFER_GUARD ABORT isolation")
		quit(2)
		return
	work = "user://transfer_guard_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(work)) != OK:
		printerr("TRANSFER_GUARD ABORT workspace")
		quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL TRANSFER_GUARD #", checks, " ", label)
	return ok


func _fresh() -> Transfer:
	var transfer := Transfer.new()
	transfer.world_paths = paths
	return transfer


func _inside(path: String) -> bool:
	return not path.is_empty() and _normalize(path).begins_with(_normalize(work) + "/")


func _write(path: String, raw: PackedByteArray) -> bool:
	if not _check(_inside(path), "仅写合成样本目录"):
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "打开合成文件"):
		return false
	file.store_buffer(raw)
	file.close()
	return _check(_read(path) == raw, "合成文件完整回读")


func _read(path: String) -> PackedByteArray:
	if not _inside(path) or not FileAccess.file_exists(path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(path)


func _move(source: String, dest: String) -> bool:
	if not _check(_inside(source) and _inside(dest) and not FileAccess.file_exists(dest)
			and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dest)), "改名范围及目标空闲"):
		return false
	return _check(DirAccess.rename_absolute(ProjectSettings.globalize_path(source),
			ProjectSettings.globalize_path(dest)) == OK, "模拟一次改名")


func _files(manual: String) -> Array[String]:
	var stem := manual.get_basename()
	return [manual, stem + ".auto_a.cfg", stem + ".auto_b.cfg"]


func _seed(mask := 7) -> String:
	serial += 1
	var folder := work + "/case_%d" % serial
	if not _check(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)) == OK, "独立样本目录"):
		return ""
	var files := _files(folder + "/winter_life_1.cfg")
	for i in 3:
		if (mask & (1 << i)) != 0 and not _write(files[i], samples[i]):
			return ""
	return files[0]


func _hashes(manual: String) -> Dictionary:
	var result := {}
	var files := _files(manual)
	for i in 3:
		result[NAMES[i]] = FileAccess.get_sha256(files[i]) if FileAccess.file_exists(files[i]) else Store.ABSENT
	return result


func _story(index: int) -> ConfigFile:
	var sim := Sim.new(paths)
	sim.days.tale.key = "paper"
	sim.bag.money = 150 + index
	sim.done["guard"] = "T007_VALUE"
	var cfg := sim.snapshot()
	cfg.set_value("life", "save_rev", index + 1)
	return cfg


func _bytes(cfg: ConfigFile) -> PackedByteArray:
	return cfg.encode_to_text().to_utf8_buffer()


func _reject(transfer: Transfer, raw: PackedByteArray, label: String) -> void:
	var decoded := transfer.decode_and_validate(raw, "story")
	_check(decoded.is_empty() and not transfer.last_error.is_empty(), "拒绝 " + label)


func _syntax() -> void:
	var transfer := _fresh()
	var base := samples[0].get_string_from_utf8()
	if not _check(base.count(MARK) == 1 and not transfer.decode_and_validate(samples[0], "story").is_empty(),
			"合法基线和唯一替换点"):
		return
	var manual := _seed()
	if manual.is_empty():
		return
	var before := _hashes(manual)
	# 在合法且由游戏保留的 done 字典内替换一个值，避免未知顶层字段造成假阳性。
	var bad := [
		"Object(RefCounted,)", "Resource()", "Callable()", "RID()", 'NodePath("x")',
		"Array[Object]([])", "Array[Resource]([])", 'Array[int]([1, "2"])',
		"nan", "inf", "-inf", "1e999", "1e-999", "1e", "1e+", "1.", ".1", "01", "--1",
		"9223372036854775808", "-9223372036854775809", "1.0.0", "0x20", "true false",
		"Vector2(1, inf)", "Vector2(1e100, 0)", "Vector2i(2147483648, 1)", "Vector2(1, 2, 3)",
		"PackedVector2Array(1, 2, 3)", "PackedVector2Array(0, 1e100)",
		'{"same": 1, "same": 2}', '{"same": 1, &"same": 2}', "{1: 2, 1: 3}",
		'{"x": [1, 2}', "[true,]", '"bad\\q"', '"bad\\u0000"', "false; ignored",
		"[".repeat(70) + "1" + "]".repeat(70), '"' + "x".repeat(65537) + '"',
	]
	for i in bad.size():
		_reject(transfer, base.replace(MARK, bad[i]).to_utf8_buffer(), "嵌套值 %d" % i)
	for suffix in ["version=2", "[life]\nversion=2", "[other]\nx=1", "foreign=2", "arriving=true extra", "#tail"]:
		_reject(transfer, (base + "\n" + suffix + "\n").to_utf8_buffer(), "尾缀或区段")
	for prefix in ["\ufeff", "\rX", "[extra]\n", "version=2\n"]:
		_reject(transfer, (prefix + base).to_utf8_buffer(), "非法前缀")
	var broken := samples[0].duplicate()
	broken.append_array(PackedByteArray([0xc0, 0x80]))
	_reject(transfer, broken, "非法 UTF-8")
	broken = samples[0].duplicate()
	broken.append(0)
	_reject(transfer, broken, "NUL")
	broken.resize(Transfer.MAX_CFG_BYTES + 1)
	_reject(transfer, broken, "超过字节上限")
	for version in [0, 3, 2.0, "2"]:
		var cfg := _story(0)
		cfg.set_value("life", "version", version)
		_reject(transfer, _bytes(cfg), "不支持的版本")
	var poisoned := base.replace(MARK, bad[0]).to_utf8_buffer()
	_check(not transfer.safe_write_bytes("story", manual, poisoned, "", before), "非法载荷不能进入安装")
	_check(transfer.decode_and_validate(samples[0], "daily").is_empty(), "跨槽拒绝")
	_check(transfer.decode_and_validate(samples[0], "story", "0".repeat(64)).is_empty(), "摘要不符")
	_check(_hashes(manual) == before and transfer.local_history("story", manual).is_empty(), "拒绝及预览无写档副作用")


func _legacy(money: int, coins: int, first := false) -> PackedByteArray:
	var sim := Sim.new(paths)
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.story_seen = true
	var cfg := sim.snapshot()
	cfg.set_value("life", "bag", {"version":1, "money":money, "boxes":[{}, {}, {}, {}, {}, {}, {}, {}]})
	if first:
		cfg.set_value("life", "version", 1)
		cfg.erase_section_key("life", "days")
	else:
		var days: Dictionary = cfg.get_value("life", "days")
		days.purse.version = 1
		days.purse.coins = coins
		cfg.set_value("life", "days", days)
	return _bytes(cfg)


func _progress() -> void:
	var transfer := _fresh()
	var manual := _seed(0)
	if manual.is_empty():
		return
	for row in [[83, 29, false], [20, 20, false], [31, 0, true], [LIMIT - 9999, 9999, false]]:
		var old := _legacy(row[0], row[1], row[2])
		var sum: int = row[0] + row[1]
		var result := transfer.decode_and_validate(old, "story")
		_check(is_same(result.get("coins"), sum) and result.get("version") == (1 if row[2] else 2), "旧钱包预览精确合账")
		if not _check(transfer.safe_write_bytes("story", manual, old, "", _hashes(manual)), "安装旧版原档"):
			continue
		_check(_read(manual) == old, "旧档安装逐字节保真")
		var restored := Sim.new(paths)
		if _check(restored.read_at(manual) and restored.bag.money == sum, "正式读取旧档"):
			var next := transfer.decode_and_validate(_bytes(restored.snapshot()), "story")
			_check(is_same(next.get("coins"), sum), "再次存读不重复合账")
	_reject(transfer, _legacy(LIMIT - 2, 3), "旧钱包合并溢出")
	var sim := Sim.new(paths)
	sim.days.tale.key = "daily"
	sim.days.purse.unlock()
	sim.days.first_christmas = false
	sim.selected = 2
	sim.bag.money = LARGE
	sim.year = 2026
	sim.month = 12
	sim.date = 31
	sim.minutes = 1439.95
	sim.update(.1, Vector2.ZERO, false)
	_check(sim.year == 2027 and sim.month == 1 and sim.date == 1, "真实更新跨年")
	var typed: Array[String] = ["风雪", "引号\"与反斜线\\", "Object(RefCounted,)"]
	sim.done["typed"] = typed
	sim.done["name"] = &"winter"
	sim.done["point"] = Vector2(1.25, -2.5)
	sim.done["grid"] = Vector2i(3, 4)
	sim.done["walk"] = PackedVector2Array([Vector2(1, 2), Vector2(3, 4)])
	var raw := _bytes(sim.snapshot())
	var decoded := transfer.decode_and_validate(raw, "daily")
	if not _check(not decoded.is_empty(), "跨日、类型化数组和向量可读"):
		return
	_check(is_same(decoded.coins, LARGE) and decoded.year == 2027 and decoded.month == 1 and decoded.day == 1
			and is_equal_approx(decoded.minutes, sim.minutes) and decoded.hero == 2 and decoded.zone == sim.actor().zone
			and decoded.chapter == "daily", "八项预览及超过 2^53 的整数精度")
	var data: Dictionary = decoded.cfg.get_value("life", "done")
	_check(data.typed.is_same_typed(typed) and data.typed == typed and data.name is StringName
			and data.name == &"winter" and data.point == sim.done.point and data.grid == sim.done.grid
			and data.walk == sim.done.walk, "类型和值保真")
	var daily := manual.get_basename() + ".daily.cfg"
	var before := _hashes(manual)
	_check(transfer.safe_write_bytes("daily", daily, raw, "", _hashes(daily)) and _read(daily) == raw
			and _hashes(manual) == before, "日常档字节一致且故事档不变")


func _fingerprints() -> void:
	var transfer := _fresh()
	var incoming := samples[3]
	var cloud := {"slot":"story", "bytes":incoming, "sha256":Transfer.sha256_hex(incoming)}
	var source := work + "/import.cfg"
	if not _write(source, incoming):
		return
	for i in 3:
		for change in ["新增", "改写", "删除"]:
			var manual := _seed((7 ^ (1 << i)) if change == "新增" else 7)
			if manual.is_empty():
				return
			var stale := transfer.fingerprints(manual)
			_check(stale == _hashes(manual), "预览三档摘要与缺失状态")
			var path := _files(manual)[i]
			if change == "删除":
				_move(path, path + ".removed")
			else:
				_write(path, samples[(i + 1) % 3])
			var now := _hashes(manual)
			var label: String = change + NAMES[i]
			_check(stale != now and transfer.fingerprints(manual) == now, label + " 指纹改变")
			_check(not transfer.safe_write_bytes("story", manual, incoming, "", stale)
					and _hashes(manual) == now, label + " 字节安装拒绝")
			_check(not transfer.restore_cloud("story", manual, "", cloud, stale)
					and _hashes(manual) == now, label + " 云恢复拒绝")
			_check(not transfer.import_file(source, manual, "story", "", stale)
					and _hashes(manual) == now, label + " 文件导入拒绝")
			_check(transfer.local_history("story", manual).is_empty(), label + " 冲突不创建备份")
	var blocked := _seed(0)
	if blocked.is_empty():
		return
	_check(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(_files(blocked)[1])) == OK,
			"以同名目录模拟不可读自动档")
	_check(transfer.fingerprints(blocked).is_empty() and not transfer.last_error.is_empty(), "不可读不能当作缺失")
	_check(transfer.has_pending(blocked), "活动档位不可读时不能证明写入安全")
	for mask in [2, 4, 6]:
		var manual := _seed(mask)
		if manual.is_empty():
			return
		var latest := transfer.prepare_upload("story", manual)
		var newest := 2 if mask & 4 else 1
		_check(latest.get("source") == NAMES[newest] and latest.get("bytes") == samples[newest], "只剩自动档仍可选择最近进度")
		_check(is_same(latest.get("skipped"), false), "正常缺失手动档或另一自动档不算跳过")
		var current := transfer.fingerprints(manual)
		var ok := transfer.import_file(source, manual, "story", "", current) if mask == 2 \
				else transfer.restore_cloud("story", manual, "", cloud, current)
		if not _check(ok, "只剩自动档时可恢复"):
			continue
		var backup: String = transfer.last_metadata.get("backup_dir", "")
		_check(_inside(backup) and not FileAccess.file_exists(backup + "/manual.cfg"), "不伪造缺失手动档")
		_check(_read(manual) == incoming and _only_manual(manual), "新手动档替换活动自动档")
		_history(manual, mask)


func _candidate_warnings() -> void:
	var transfer := _fresh()
	var manual := _seed()
	if manual.is_empty():
		return
	var files := _files(manual)
	var clean := transfer.latest_local_progress("story", manual)
	_check(clean.get("source") == "auto_b" and is_same(clean.get("skipped"), false), "三档可读不提示跳过")
	if not _write(files[2], "broken".to_utf8_buffer()):
		return
	var older := transfer.latest_local_progress("story", manual)
	_check(older.get("source") == "auto_a" and is_same(older.get("skipped"), true)
			and is_same(transfer.last_metadata.get("skipped"), true), "坏自动档回退且摘要标记跳过")
	var upload := transfer.prepare_upload("story", manual)
	_check(upload.get("bytes") == samples[1] and is_same(upload.get("skipped"), true), "上传二次校验保留跳过提示")
	if not _write(files[2], samples[2]) or not _write(manual, "bad manual".to_utf8_buffer()):
		return
	var newest := transfer.latest_local_progress("story", manual)
	_check(newest.get("source") == "auto_b" and is_same(newest.get("skipped"), true), "坏候选较旧也必须提示")
	var unreadable := _seed(1)
	if unreadable.is_empty():
		return
	_check(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(_files(unreadable)[1])) == OK,
			"不可读候选与有效手动档共存")
	var fallback := transfer.latest_local_progress("story", unreadable)
	_check(fallback.get("source") == "manual" and is_same(fallback.get("skipped"), true), "不可读候选触发跳过提示")
	var malformed := _seed(0)
	if malformed.is_empty():
		return
	var marker := malformed + Transfer.PENDING_SUFFIX
	var marker_bytes := "invalid marker".to_utf8_buffer()
	if not _write(marker, marker_bytes):
		return
	_check(transfer.has_pending(malformed) and not transfer.recover_pending("story", malformed)
			and transfer.has_pending(malformed) and _read(marker) == marker_bytes, "异常同名文件阻止继续且原件保留")
	_check(not transfer.safe_write_bytes("story", malformed, samples[3], "", _hashes(malformed))
			and not FileAccess.file_exists(malformed), "异常事务不允许新写入")
	_check(transfer.has_pending(work + "/missing/slot.cfg"), "无法列举父目录时拦截")
	_check(transfer.has_pending("") and transfer.has_pending(files[1]), "无效目标不视为可写")


func _only_manual(manual: String) -> bool:
	var files := _files(manual)
	return FileAccess.file_exists(manual) and not FileAccess.file_exists(files[1]) and not FileAccess.file_exists(files[2])


func _history(manual: String, mask: int) -> void:
	var history := _fresh().local_history("story", manual)
	var seen := 0
	for row in history:
		var i := NAMES.find(row.get("source"))
		var path: String = row.get("path", "")
		if not _check(i >= 0 and path.is_absolute_path() and _inside(path), "历史条目的来源和绝对路径"):
			continue
		_check(not (seen & (1 << i)) and row.get("created_ms", 0) > 0
				and row.get("sha256") == Transfer.sha256_hex(samples[i]) and _read(path) == samples[i],
				"历史条目原文和摘要一致")
		seen |= 1 << i
	_check(seen == mask, "备份只包含原有档位")


# 使用生产备份和日志格式，独立列出每次改名。每个前缀都有自己的样本目录。
# 0 准备完成，1 发布记录，2/3 移走 A/B，4 移走手动档，5 提交新档，6 归档。
func _interrupt(boundary: int, rollback_steps := 0, damaged: Variant = null) -> String:
	var manual := _seed()
	if manual.is_empty():
		return ""
	if damaged != null and not _write(_files(manual)[2], damaged):
		return ""
	var transfer := _fresh()
	var target := ProjectSettings.globalize_path(manual).replace("\\", "/")
	var before := _hashes(manual)
	var root_dir := target.get_base_dir().path_join(Transfer.BACKUP_DIR)
	var folder := transfer._backup(target, root_dir, before, {"slot":"story", "path":manual, "source":"write"})
	if not _check(_inside(folder), "事务备份仅在隔离目录"):
		return ""
	var journal := Transfer._manifest(target, "story", before, Transfer.sha256_hex(samples[3]))
	if not _write(folder + "/journal", journal) or not _write(folder + "/incoming", samples[3]):
		return ""
	var pending := target + Transfer.PENDING_SUFFIX
	var files := _files(target)
	var moves := [
		[folder, pending],
		[files[1], pending + "/auto_a.old"],
		[files[2], pending + "/auto_b.old"],
		[files[0], pending + "/manual.old"],
		[pending + "/incoming", target],
		[pending, folder],
	]
	for step in boundary:
		if not _move(moves[step][0], moves[step][1]):
			return ""
	for i in rollback_steps:
		if not _move(pending + "/" + str(NAMES[i]) + ".old", files[i]):
			return ""
	return manual


func _restart(boundary: int, rollback_steps := 0) -> void:
	var manual := _interrupt(boundary, rollback_steps)
	if manual.is_empty():
		return
	var label := "改名边界 %d，已回退 %d" % [boundary, rollback_steps]
	var reboot := _fresh()
	_check(reboot.has_pending(manual) == (boundary >= 1 and boundary <= 5), label + " 启动前事务判断")
	if not _check(reboot.recover_pending("story", manual), label + " 重启恢复"):
		return
	_check(not reboot.has_pending(manual), label + " 归档后解除拦截")
	_check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(manual + Transfer.PENDING_SUFFIX)),
			label + " 未决记录已归档")
	if boundary >= 5:
		_check(_read(manual) == samples[3] and _only_manual(manual), label + " 保留已提交新档")
	else:
		for i in 3:
			_check(_read(_files(manual)[i]) == samples[i], label + " 完整复原 " + str(NAMES[i]))
	_history(manual, 7)
	var settled := _hashes(manual)
	_check(_fresh().recover_pending("story", manual) and _hashes(manual) == settled, label + " 再启动幂等")


func _damaged_restart() -> void:
	var oversized := PackedByteArray()
	oversized.resize(Transfer.MAX_CFG_BYTES+1)
	for bad in [PackedByteArray(), "broken".to_utf8_buffer(), oversized]:
		var manual := _interrupt(4, 0, bad)
		if manual.is_empty():
			return
		var transfer := _fresh()
		var copy := transfer.recovery_copy("story", manual)
		_check(copy.get("bytes") == samples[1], "待恢复目录可导出最近一份健康旧档")
		var dest := manual.get_base_dir()+"/export.cfg"
		_check(transfer.export_preview(copy,dest,"story") and _read(dest)==samples[1], "原件从预览安全导出")
		_check(not transfer.export_preview(copy,dest,"story") and _read(dest)==samples[1], "原件导出不覆盖")
		if not _check(transfer.recover_pending("story",manual), "有坏档时其余两档仍可落回本机"):
			continue
		var backup: String = transfer.last_metadata.backup_dir
		_check(transfer.last_metadata.get("isolated")==["auto_b"] and not transfer.has_pending(manual),
				"坏档隔离不阻塞家庭")
		_check(_read(manual)==samples[0] and _read(_files(manual)[1])==samples[1]
				and not FileAccess.file_exists(_files(manual)[2]),"只回退健康的槽位")
		_check(FileAccess.file_exists(backup+"/auto_b.old") and _read(backup+"/auto_b.old")==bad
				and _read(backup+"/auto_b.cfg")==bad,"坏档原件和副本仍在")
		_check(_fresh().recover_pending("story",manual) and not FileAccess.file_exists(_files(manual)[2]),
				"再次重启不误装已隔离的文件")


func _evidence(manual: String) -> Dictionary:
	var pending := manual + Transfer.PENDING_SUFFIX
	var result := _hashes(manual)
	var dir := DirAccess.open(pending)
	if dir != null:
		for leaf in dir.get_files():
			result["pending/" + leaf] = FileAccess.get_sha256(pending + "/" + leaf)
	return result


func _unresolved() -> void:
	for fault in ["日志", "备份", "原件", "待安装", "新增进度", "提交后改写", "完整待决"]:
		var manual := _interrupt(5 if fault == "提交后改写" else 4)
		if manual.is_empty():
			return
		var pending := manual + Transfer.PENDING_SUFFIX
		match fault:
			"日志": _write(pending + "/journal", "truncated".to_utf8_buffer())
			"备份": _write(pending + "/auto_b.cfg", samples[0])
			"原件": _write(pending + "/auto_b.old", samples[0])
			"待安装": _write(pending + "/incoming", samples[1])
			"新增进度": _write(_files(manual)[2], samples[3])
			"提交后改写": _write(manual, samples[1])
		var before := _evidence(manual)
		var transfer := _fresh()
		_check(transfer.has_pending(manual), fault + " 正常及异常未决事务均拦截")
		_check(not transfer.safe_write_bytes("story", manual, samples[0], "", _hashes(manual))
				and not transfer.last_error.is_empty() and _evidence(manual) == before, fault + " 禁止新事务覆盖")
		_check(_normalize(transfer.last_metadata.get("backup_dir", "")) == _normalize(pending),
				fault + " 拒绝新写入后保留原件导出位置")
		if fault == "完整待决":
			continue
		for attempt in 2:
			var reboot := _fresh()
			_check(not reboot.recover_pending("story", manual) and not reboot.last_error.is_empty()
					and _evidence(manual) == before, fault + " 不确定时保留全部原件与日志")
			var problem := reboot.last_error
			_check(reboot.has_pending(manual) and reboot.last_error == problem
					and _normalize(reboot.last_metadata.get("backup_dir", "")) == _normalize(pending)
					and _normalize(reboot.last_metadata.get("metadata_path", "")) == _normalize(pending + "/metadata.json"),
					fault + " 查询不清除错误和备份位置")
	# 即使备份说明指向同一沙盒中的诱饵文件，也只能复原本槽的三个固定路径。
	var manual := _interrupt(4)
	if manual.is_empty():
		return
	var decoy := work + "/decoy.cfg"
	var info := manual + Transfer.PENDING_SUFFIX + "/metadata.json"
	var meta: Dictionary = JSON.parse_string(_read(info).get_string_from_utf8())
	meta.manual_path = decoy
	for row in meta.files:
		row.original = decoy
		row.backup = decoy
	if not _write(decoy, samples[3]) or not _write(info, JSON.stringify(meta).to_utf8_buffer()):
		return
	_check(_fresh().recover_pending("story", manual) and _read(decoy) == samples[3], "不跟随备份说明中的外来路径")
	for i in 3:
		_check(_read(_files(manual)[i]) == samples[i], "复原目标由正式手动档派生")


func _run() -> void:
	var district: Node = load("res://snow_street/district.scn").instantiate()
	paths = district.get_meta("paths", []).duplicate(true)
	district.free()
	if _check(not paths.is_empty(), "正式街区通行路径"):
		for i in 4:
			samples.append(_bytes(_story(i)))
		_syntax()
		_progress()
		_fingerprints()
		_candidate_warnings()
		_damaged_restart()
		for boundary in 7:
			_restart(boundary)
		for restored in range(1, 4):
			_restart(4, restored)
		_unresolved()
	print("TRANSFER_GUARD %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
