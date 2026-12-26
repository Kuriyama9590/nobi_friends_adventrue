extends RefCounted
## 覆盖保护：只读核对生活档是否仍是本会话读写过、或已确认覆盖的那份内容。

var _known: Dictionary = {}
var _pending_path := ""
var _pending_hash := ""
var _pending_unreadable := false
## 供界面区分的最近一次拒绝原因：""、"changed" 或 "unreadable"。
var last_reason := ""

func _is_file(path: String) -> bool:
	return not path.is_empty() and not DirAccess.dir_exists_absolute(path) and FileAccess.file_exists(path)

func _fingerprint(path: String) -> String:
	if not _is_file(path): return ""
	return FileAccess.get_sha256(path)

func needs_confirmation(path: String) -> bool:
	cancel() # 每次请求都替换旧的待确认。
	last_reason = ""
	var hash := _fingerprint(path)
	if hash.is_empty():
		# 存在却读不出指纹时也要确认；只有确实不存在才免确认。
		if _is_file(path):
			_pending_path = path
			_pending_unreadable = true
			last_reason = "unreadable"
			return true
		return false
	if _known.get(path, "") == hash: return false
	_pending_path = path
	_pending_hash = hash
	return true

func mark_current(path: String) -> void:
	cancel()
	var hash := _fingerprint(path)
	last_reason = ""
	if hash.is_empty():
		_known.erase(path)
		last_reason = "unreadable" if _is_file(path) else ""
	else: _known[path] = hash

func confirm(path: String) -> bool:
	var pending_path := _pending_path
	var pending_hash := _pending_hash
	var pending_unreadable := _pending_unreadable
	cancel()
	if pending_path.is_empty() or path != pending_path:
		last_reason = "changed"
		return false
	if pending_unreadable or pending_hash.is_empty():
		last_reason = "unreadable"
		return false
	var current := _fingerprint(path)
	if current.is_empty():
		last_reason = "unreadable" if _is_file(path) else "changed"
		return false
	if current != pending_hash:
		last_reason = "changed"
		return false
	last_reason = ""
	return true

func cancel() -> void:
	_pending_path = ""
	_pending_hash = ""
	_pending_unreadable = false
