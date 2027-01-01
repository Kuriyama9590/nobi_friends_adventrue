extends RefCounted
## 本地存档的跨进程互斥、过期锁回收与原子替换。手动档和两个自动槽共用同一把槽锁。

enum Result { OK, BUSY, CONFLICT, WRITE_FAILED, RENAME_FAILED, INVALID_PATH }

const ABSENT := "-"
const UNREADABLE := "?"
const LOCK_SUFFIX := ".lock"
const RESTORE_SUFFIX := ".restore.pending"
const RECOVERY_DIR := ".snow_save_recovery"
const LEGACY_STALE_MS := 10000
const DEAD_OWNER_GRACE_MS := 250
const UNTRUSTED_LOCK_GRACE_MS := 1500
## 保留旧诊断常量。新协议不按时间回收空固定锁目录，防止旧写者随后写入。
const EMPTY_LOCK_GRACE_MS := 1500
## 保留名称供旧诊断脚本读取；锁龄不再作为回收存活进程的依据。
const MAX_LOCK_AGE_MS := 120000
const POLL_MS := 10

enum OwnerFormat { UNKNOWN, COMPLETE, TRUNCATED_PID_TIME, LEGACY_PID }
enum ProcessState { UNKNOWN, LIVE, DEAD }

var _held_dir := ""
var _held_owner := ""
var _held_body := ""
var _release_pending := false
var _sequence := 0
var _untrusted_seen: Dictionary = {}
var _procfs_cache := 0

static func _absolute(path: String) -> String:
	return ProjectSettings.globalize_path(path).replace("\\", "/")

static func fingerprint(path: String) -> String:
	var absolute := _absolute(path)
	if absolute.strip_edges().is_empty():
		return ABSENT
	if DirAccess.dir_exists_absolute(absolute):
		return UNREADABLE
	if not FileAccess.file_exists(absolute):
		# 目录仍有此项却无法打开时，不得把占用或断链当作空槽。
		var parent := DirAccess.open(absolute.get_base_dir())
		if parent == null:
			return UNREADABLE
		parent.include_hidden = true
		if parent.list_dir_begin() != OK:
			return UNREADABLE
		var entry := parent.get_next()
		while not entry.is_empty():
			if entry == absolute.get_file() or (OS.get_name() == "Windows" and entry.nocasecmp_to(absolute.get_file()) == 0):
				return UNREADABLE
			entry = parent.get_next()
		return ABSENT
	var digest := FileAccess.get_sha256(absolute)
	return digest if not digest.is_empty() else UNREADABLE

static func restore_pending(path: String) -> bool:
	var journal := _absolute(path) + RESTORE_SUFFIX
	return _path_exists(journal) or fingerprint(journal) != ABSENT

## 仅本机的自动格保护。一个常用名，一个同名占用时的备用名，另有同目录的提交暂存。
## 文件名最多增加六字符。正文只含协议、完整指纹和绑定原格文件名的校验值。
const HOLD_NAMES := [".hold", ".hold2"]
const HOLD_TEMP := ".hold~"
const HOLD_HEADER := "snow-hold-1\n"
const HOLD_BYTES := 12 + 64 + 1 + 64 + 1

static func _hold_body(path: String, digest: String) -> PackedByteArray:
	var check := (path.get_file().to_lower() + "\n" + digest).sha256_text()
	return (HOLD_HEADER + digest + "\n" + check + "\n").to_ascii_buffer()

static func _hold_digest(path: String, suffix: String) -> String:
	var record := _absolute(path) + suffix
	if not FileAccess.file_exists(record):
		return ""
	var dir := DirAccess.open(record.get_base_dir())
	if dir == null or dir.is_link(record.get_file()) or dir.dir_exists(record.get_file()):
		return ""
	var file := FileAccess.open(record, FileAccess.READ)
	if file == null or file.get_length() != HOLD_BYTES:
		return ""
	var bytes := file.get_buffer(HOLD_BYTES)
	file.close()
	var digest := bytes.slice(HOLD_HEADER.length(), HOLD_HEADER.length() + 64).get_string_from_ascii()
	if digest.length() != 64 or not digest.is_valid_hex_number(false):
		return ""
	return digest if bytes == _hold_body(path, digest) else ""

static func auto_held(path: String, digest: String) -> bool:
	if digest.length() != 64:
		return false
	# 中断在完整写入与改名之间时也先保留原件，半截记录不能认领任何档。
	for suffix in HOLD_NAMES + [HOLD_TEMP]:
		if _hold_digest(path, suffix) == digest:
			return true
	return false

## 调用者持有家庭槽锁。只回收本槽能验明、且原内容已经离场的保护记录。
static func retire_holds_locked(path: String, current: String) -> void:
	if current == UNREADABLE:
		return
	for suffix in HOLD_NAMES + [HOLD_TEMP]:
		var prior := _hold_digest(path, suffix)
		if prior.is_empty() or prior == current:
			continue
		if fingerprint(path) == current and _hold_digest(path, suffix) == prior:
			DirAccess.remove_absolute(_absolute(path) + suffix)

static func _vacant_record(path: String) -> bool:
	var dir := DirAccess.open(path.get_base_dir())
	return dir != null and not dir.is_link(path.get_file()) and fingerprint(path) == ABSENT

static func recover_hold_locked(path: String, current: String) -> void:
	retire_holds_locked(path, current)
	if current.length() == 64 and _hold_digest(path, HOLD_TEMP) == current:
		hold_auto_locked(path, current)

static func hold_auto_locked(path: String, digest: String) -> bool:
	if digest.length() != 64 or fingerprint(path) != digest:
		return false
	var base := _absolute(path)
	for suffix in HOLD_NAMES:
		if _hold_digest(path, suffix) == digest:
			return true
	retire_holds_locked(path, digest)
	var temp := base + HOLD_TEMP
	if _hold_digest(path, HOLD_TEMP) != digest:
		if not _vacant_record(temp):
			return false
		var file := FileAccess.open(temp, FileAccess.WRITE)
		if file == null:
			return false
		file.store_buffer(_hold_body(path, digest))
		file.flush()
		var complete := file.get_error() == OK
		file.close()
		if not complete or _hold_digest(path, HOLD_TEMP) != digest:
			return false
	for suffix in HOLD_NAMES:
		var target := base + str(suffix)
		if not _vacant_record(target):
			continue
		if fingerprint(path) != digest or _hold_digest(path, HOLD_TEMP) != digest:
			return false
		if DirAccess.rename_absolute(temp, target) == OK:
			return _hold_digest(path, suffix) == digest
	return false

func acquire(target_path: String, wait_ms: int = 0) -> bool:
	if not _held_dir.is_empty():
		# 同一实例重入时，不能释放正在进行的外层读写。
		if not _release_pending:
			return false
		# 上一次释放若遇到短暂文件占用，保留状态并在下次取锁前重试清理。
		release()
		if not _held_dir.is_empty():
			return false
	if target_path.get_file().strip_edges().is_empty():
		return false
	var target := _absolute(target_path)
	if not DirAccess.dir_exists_absolute(target.get_base_dir()):
		return false
	var lock_dir := target + LOCK_SUFFIX
	var deadline := Time.get_ticks_msec() + maxi(0, wait_ms)
	while true:
		if _try_acquire(lock_dir):
			return true
		if _reclaim_stale(lock_dir):
			continue
		if Time.get_ticks_msec() >= deadline:
			return false
		OS.delay_msec(POLL_MS)
	return false

func release() -> void:
	if _held_dir.is_empty():
		return
	if not _held_owner.is_empty() and FileAccess.file_exists(_held_owner):
		# 只删除内容仍与本实例完整 owner 相同的唯一标记；异常改动留给排查。
		if not _held_body.is_empty() and FileAccess.get_file_as_string(_held_owner) == _held_body:
			for attempt in 8:
				if not FileAccess.file_exists(_held_owner) or DirAccess.remove_absolute(_held_owner) == OK:
					break
				OS.delay_msec(2)
	var owner_gone := _held_owner.is_empty() or not FileAccess.file_exists(_held_owner)
	var dir_gone := false
	if owner_gone:
		# remove_absolute 对目录是 rmdir；目录中混入别的 owner 时必然失败，不会误删。
		for attempt in 8:
			if not DirAccess.dir_exists_absolute(_held_dir) or DirAccess.remove_absolute(_held_dir) == OK:
				# 成功释放后，同名目录可能立刻被下一位持有者创建，不能再认领或重试删除。
				dir_gone = true
				break
			OS.delay_msec(2)
	_release_pending = not (owner_gone and dir_gone)
	if owner_gone and dir_gone:
		_untrusted_seen.erase(_held_dir)
		_untrusted_seen.erase(_held_owner)
		_held_dir = ""
		_held_owner = ""
		_held_body = ""

func write_config(path: String, cfg: ConfigFile, expect: Variant = null, wait_ms: int = 0,
		validator: Callable = Callable(), lock_target: String = "", prepare: Callable = Callable()) -> int:
	if path.get_file().strip_edges().is_empty():
		return Result.INVALID_PATH
	var target := _absolute(path)
	if not DirAccess.dir_exists_absolute(target.get_base_dir()):
		return Result.WRITE_FAILED
	var key := lock_target if not lock_target.is_empty() else path
	if not acquire(key, wait_ms):
		return Result.BUSY
	var result := Result.OK
	var committed := Callable()
	# 另一进程可能刚刚中断了三档替换。已有的会话也必须在同一把槽锁内停写。
	if restore_pending(key):
		result = Result.CONFLICT
	elif expect != null and (str(expect) == UNREADABLE or fingerprint(path) != str(expect)):
		result = Result.CONFLICT
	elif validator.is_valid() and not validator.call():
		result = Result.CONFLICT
	if result == Result.OK and prepare.is_valid():
		var prepared: Variant = prepare.call(cfg)
		if prepared is bool and not prepared:
			result = Result.WRITE_FAILED
		elif prepared is Callable:
			# 可选回执只传本次已提交文件的指纹，调用者在锁内更新基准，不再取锁。
			committed = prepared
	if result == Result.OK and expect != null and fingerprint(path) != str(expect):
		result = Result.CONFLICT
	if result == Result.OK and validator.is_valid() and not validator.call():
		result = Result.CONFLICT
	var temp := target + ".part." + str(OS.get_process_id())
	if result == Result.OK and cfg.save(temp) != OK:
		result = Result.WRITE_FAILED
	if result == Result.OK:
		var check := ConfigFile.new()
		if check.load(temp) != OK:
			result = Result.WRITE_FAILED
	if result == Result.OK and expect != null and fingerprint(path) != str(expect):
		result = Result.CONFLICT
	if result == Result.OK and validator.is_valid() and not validator.call():
		result = Result.CONFLICT
	var digest := fingerprint(temp) if result == Result.OK and committed.is_valid() else ""
	if result == Result.OK and committed.is_valid() and digest in ["", ABSENT, UNREADABLE]:
		result = Result.WRITE_FAILED
	if result == Result.OK and restore_pending(key):
		result = Result.CONFLICT
	if result == Result.OK and DirAccess.rename_absolute(temp, target) != OK:
		result = Result.RENAME_FAILED
	if result == Result.OK and committed.is_valid():
		if fingerprint(target) != digest:
			result = Result.CONFLICT
		else:
			committed.call(path, digest)
	if result != Result.OK and FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	release()
	return result

func _new_token() -> String:
	_sequence += 1
	return "%d.%d.%d.%d" % [OS.get_process_id(), int(Time.get_unix_time_from_system() * 1000.0), Time.get_ticks_usec(), _sequence]

static func _path_exists(path: String) -> bool:
	return DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path)

func _owner_body(token: String) -> String:
	return "%d\n%d\n%s" % [OS.get_process_id(), int(Time.get_unix_time_from_system() * 1000.0), token]

func _discard_claim(claim_dir: String, marker_name: String) -> void:
	if not marker_name.is_empty():
		var marker := claim_dir + "/" + marker_name
		if FileAccess.file_exists(marker):
			for attempt in 4:
				if DirAccess.remove_absolute(marker) == OK:
					break
				OS.delay_msec(2)
	if not claim_dir.is_empty():
		for attempt in 4:
			if not DirAccess.dir_exists_absolute(claim_dir) or DirAccess.remove_absolute(claim_dir) == OK:
				break
			OS.delay_msec(2)

## 先在唯一目录内写完 owner 并回读，确认完整后才有资格参与固定锁名 mkdir 选举。
func _prepare_lock_claim(lock_dir: String) -> Dictionary:
	var token := _new_token()
	var claim_dir := lock_dir + ".claim." + token
	if DirAccess.make_dir_absolute(claim_dir) != OK:
		return {}
	var marker_name := "owner." + token
	var marker := claim_dir + "/" + marker_name
	var body := _owner_body(token)
	var file := FileAccess.open(marker, FileAccess.WRITE)
	if file == null:
		_discard_claim(claim_dir, marker_name)
		return {}
	file.store_string(body)
	file.close()
	if not FileAccess.file_exists(marker) or FileAccess.get_file_as_string(marker) != body:
		_discard_claim(claim_dir, marker_name)
		return {}
	return {"dir": claim_dir, "marker": marker_name, "body": body, "token": token}

func _verify_published_lock(lock_dir: String, marker_name: String, body: String) -> bool:
	if not DirAccess.dir_exists_absolute(lock_dir):
		return false
	var dir := DirAccess.open(lock_dir)
	if dir == null:
		return false
	var entries: Array[String] = []
	dir.list_dir_begin()
	while true:
		var entry := dir.get_next()
		if entry.is_empty():
			break
		if entry != "." and entry != "..":
			entries.append(entry)
	dir.list_dir_end()
	if entries.size() != 1 or entries[0] != marker_name:
		return false
	var marker := lock_dir + "/" + marker_name
	return FileAccess.file_exists(marker) and FileAccess.get_file_as_string(marker) == body

func _remove_exact_marker(marker: String, body: String) -> void:
	if body.is_empty() or not FileAccess.file_exists(marker):
		return
	if FileAccess.get_file_as_string(marker) != body:
		return
	for attempt in 4:
		if not FileAccess.file_exists(marker) or DirAccess.remove_absolute(marker) == OK:
			break
		OS.delay_msec(2)

func _remove_empty_dir(path: String) -> void:
	for attempt in 4:
		if not DirAccess.dir_exists_absolute(path) or DirAccess.remove_absolute(path) == OK:
			break
		OS.delay_msec(2)

## 固定锁名的 mkdir 是与旧协议共同使用、跨 Windows/POSIX/Android 的原子选举。
## 选举成功后才把预备目录内完整 owner 移入；旧写者先建空目录时 mkdir 失败，
## POSIX rename 也不会替换一个非空既有锁，任何空固定锁目录都不按时间回收。
func _publish_lock_claim(claim: Dictionary, lock_dir: String) -> bool:
	var claim_dir := str(claim.get("dir", ""))
	var marker_name := str(claim.get("marker", ""))
	var body := str(claim.get("body", ""))
	if claim_dir.is_empty() or marker_name.is_empty() or body.is_empty():
		return false
	var claim_marker := claim_dir + "/" + marker_name
	if not DirAccess.dir_exists_absolute(claim_dir) or not FileAccess.file_exists(claim_marker) \
			or FileAccess.get_file_as_string(claim_marker) != body:
		_discard_claim(claim_dir, marker_name)
		return false
	if DirAccess.make_dir_absolute(lock_dir) != OK:
		_discard_claim(claim_dir, marker_name)
		return false
	var published := lock_dir + "/" + marker_name
	if _path_exists(published) or DirAccess.rename_absolute(claim_marker, published) != OK:
		_discard_claim(claim_dir, marker_name)
		# 绝不删除内容不明的既有项；rmdir 也只会在本实例新建的空目录上成功。
		_remove_empty_dir(lock_dir)
		return false
	_discard_claim(claim_dir, "")
	if not _verify_published_lock(lock_dir, marker_name, body):
		_remove_exact_marker(published, body)
		_remove_empty_dir(lock_dir)
		return false
	return true

func _try_acquire(lock_dir: String) -> bool:
	if _path_exists(lock_dir):
		return false
	var claim := _prepare_lock_claim(lock_dir)
	if claim.is_empty():
		return false
	if not _publish_lock_claim(claim, lock_dir):
		return false
	var marker := lock_dir + "/" + str(claim.get("marker", ""))
	_untrusted_seen.erase(lock_dir)
	_untrusted_seen.erase(marker)
	_held_dir = lock_dir
	_held_owner = marker
	_held_body = str(claim.get("body", ""))
	return true

static func _positive_int(text: String, limit: int = 2147483647) -> int:
	var clean := text.strip_edges()
	if clean.is_empty() or clean.length() > str(limit).length():
		return 0
	for i in clean.length():
		var code := clean.unicode_at(i)
		if code < 48 or code > 57:
			return 0
	var value := int(clean)
	return value if value > 0 and value <= limit else 0

static func _valid_token(text: String) -> bool:
	if text.is_empty():
		return false
	for i in text.length():
		var code := text.unicode_at(i)
		if code >= 48 and code <= 57:
			continue
		if code == 46 or code == 45 or code == 95:
			continue
		if (code >= 65 and code <= 90) or (code >= 97 and code <= 122):
			continue
		return false
	return true

## 精确识别完整 owner、只有 PID+时间的截断 owner，以及单 PID 旧格式。
func _classify_owner(raw: String, marker_name: String = "") -> Dictionary:
	var norm := raw.replace("\r\n", "\n").replace("\r", "\n")
	var lines := norm.split("\n")
	var count := lines.size()
	if count > 0 and lines[count - 1].is_empty():
		count -= 1
	var pid := _positive_int(lines[0]) if count >= 1 else 0
	# 毫秒时间戳需要 13 位，不能按 32 位 PID 解析。上限 18 位可在 int64 内精确表示。
	var born := _positive_int(lines[1], 999999999999999999) if count >= 2 else 0
	var fmt := OwnerFormat.UNKNOWN
	if count == 3 and pid > 0 and born > 0 and _valid_token(lines[2]) \
			and (marker_name.is_empty() or marker_name == "owner." + lines[2]):
		fmt = OwnerFormat.COMPLETE
	elif count == 2 and pid > 0 and born > 0:
		fmt = OwnerFormat.TRUNCATED_PID_TIME
	elif count == 1 and pid > 0:
		fmt = OwnerFormat.LEGACY_PID
	return {"format": fmt, "pid": pid, "born": born}

func _has_procfs() -> bool:
	if _procfs_cache != 0:
		return _procfs_cache > 0
	var probe := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if probe == null:
		_procfs_cache = -1
		return false
	probe.close()
	_procfs_cache = 1
	return true

func _proc_pid_state(pid: int) -> int:
	var stat := FileAccess.open("/proc/%d/stat" % pid, FileAccess.READ)
	if stat == null:
		if FileAccess.get_open_error() == ERR_FILE_NOT_FOUND:
			return ProcessState.DEAD
		return ProcessState.UNKNOWN
	# procfs 的 stat 报告长度为零。逐行读取才能得到进程状态。
	var raw := stat.get_line()
	stat.close()
	if raw.is_empty():
		return ProcessState.UNKNOWN
	var close := raw.rfind(")")
	if close < 0:
		return ProcessState.UNKNOWN
	var tail := raw.substr(close + 1).strip_edges()
	if tail.is_empty():
		return ProcessState.UNKNOWN
	var state := tail.substr(0, 1)
	if state in ["Z", "X", "x"]:
		return ProcessState.DEAD
	# 只读 procfs，不调用可能把非子进程误判为 false 的 OS.is_process_running。
	return ProcessState.LIVE

## Windows 用系统进程查询；Unix 有 /proc 时只用 procfs，无法确认时一律 UNKNOWN。
## UNKNOWN 不参与任何自动回收，避免误抢活进程或因 PID 复用伤及无关进程。
func _pid_state(pid: int) -> int:
	if pid <= 0:
		return ProcessState.UNKNOWN
	if OS.get_name() == "Windows":
		return ProcessState.LIVE if OS.is_process_running(pid) else ProcessState.DEAD
	if _has_procfs():
		return _proc_pid_state(pid)
	return ProcessState.UNKNOWN

func _untrusted_ready(path: String, signature: String, grace_ms: int) -> bool:
	var now := Time.get_ticks_msec()
	var prev: Variant = _untrusted_seen.get(path, null)
	if not prev is Dictionary or str(prev.get("sig", "")) != signature:
		_untrusted_seen[path] = {"at": now, "sig": signature}
		return false
	var since := int(prev.get("at", now))
	if now < since:
		prev["at"] = now
		_untrusted_seen[path] = prev
		return false
	return now - since >= grace_ms

func _lock_snapshot(lock_dir: String) -> Dictionary:
	if not DirAccess.dir_exists_absolute(lock_dir):
		return {}
	var dir := DirAccess.open(lock_dir)
	if dir == null:
		return {}
	var entries: Array[String] = []
	dir.list_dir_begin()
	while true:
		var entry := dir.get_next()
		if entry.is_empty():
			break
		if entry == "." or entry == "..":
			continue
		if dir.current_is_dir() or not entry.begins_with("owner."):
			return {}
		entries.append(entry)
	dir.list_dir_end()
	# 空目录可能是旧协议 mkdir 后、写 owner 前的活写者；多 owner 或杂项也保守拒绝。
	if entries.size() != 1:
		return {}
	var marker_name := entries[0]
	var marker := lock_dir + "/" + marker_name
	if not FileAccess.file_exists(marker):
		return {}
	var raw := FileAccess.get_file_as_string(marker)
	var modified := FileAccess.get_modified_time(marker) * 1000
	return {
		"marker": marker,
		"name": marker_name,
		"raw": raw,
		"modified": modified,
		"info": _classify_owner(raw, marker_name),
	}

func _snapshot_signature(snapshot: Dictionary) -> String:
	return str(snapshot.get("raw", "")) + "|" + str(int(snapshot.get("modified", 0)))

func _reclaimable_owner(snapshot: Dictionary, now_ms: int) -> bool:
	var info: Dictionary = snapshot.get("info", {})
	var fmt := int(info.get("format", OwnerFormat.UNKNOWN))
	var pid := int(info.get("pid", 0))
	if fmt == OwnerFormat.UNKNOWN or pid <= 0:
		return false
	# 活 PID、无法确认的状态以及可能的 PID 复用全部保守 BUSY，绝不接触其他进程。
	if _pid_state(pid) != ProcessState.DEAD:
		return false
	var marker := str(snapshot.get("marker", ""))
	if fmt == OwnerFormat.COMPLETE:
		_untrusted_seen.erase(marker)
		var age := now_ms - int(info.get("born", 0))
		return age < 0 or age >= DEAD_OWNER_GRACE_MS
	# 仅已确认 PID 死亡的二行截断和单行旧格式适用单调宽限。
	return _untrusted_ready(marker, _snapshot_signature(snapshot), UNTRUSTED_LOCK_GRACE_MS)

func _detach_stale(lock_dir: String, snapshot: Dictionary) -> bool:
	var seed := "%s\n%s\n%d" % [str(snapshot.get("name", "")), str(snapshot.get("raw", "")),
		int(snapshot.get("modified", 0))]
	var generation := seed.sha256_text()
	if generation.is_empty():
		return false
	var slot_key := lock_dir.get_file().sha256_text().substr(0, 24)
	var recovery_parent := lock_dir.get_base_dir() + "/" + RECOVERY_DIR + "/" + slot_key
	if DirAccess.make_dir_recursive_absolute(recovery_parent) != OK \
			and not DirAccess.dir_exists_absolute(recovery_parent):
		return false
	var guard := recovery_parent + "/" + generation
	if _path_exists(guard):
		return false
	# 回收目标由旧 owner 代次唯一决定且永不删除。它非空时，POSIX/Windows 都拒绝
	# 把任何迟到回收者看到的新锁目录覆盖进来，形成原子防重入的回收竞争点。
	return DirAccess.rename_absolute(lock_dir, guard) == OK

func _reclaim_stale(lock_dir: String) -> bool:
	# 旧式单文件 .lock 没有可用的跨平台 compare-and-rename；无法确认无竞争时不处理。
	if FileAccess.file_exists(lock_dir):
		return false
	if not DirAccess.dir_exists_absolute(lock_dir):
		_untrusted_seen.erase(lock_dir)
		return false
	var snapshot := _lock_snapshot(lock_dir)
	if snapshot.is_empty() or not _reclaimable_owner(snapshot, int(Time.get_unix_time_from_system() * 1000.)):
		return false
	# 重命名前再次核对精确内容、mtime 与存活状态；旧写者补写时不会被当成旧代次。
	var again := _lock_snapshot(lock_dir)
	if again.is_empty() or _snapshot_signature(again) != _snapshot_signature(snapshot) \
			or not _reclaimable_owner(again, int(Time.get_unix_time_from_system() * 1000.)):
		return false
	if not _detach_stale(lock_dir, snapshot):
		return false
	_untrusted_seen.erase(str(snapshot.get("marker", "")))
	_untrusted_seen.erase(lock_dir)
	return true

func _legacy_age_ms(path: String) -> int:
	var modified := FileAccess.get_modified_time(path) * 1000
	if modified <= 0:
		return 1 << 60
	return int(Time.get_unix_time_from_system() * 1000.) - modified
