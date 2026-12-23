extends RefCounted
## 覆盖保护：只读核对生活档是否仍是本会话读写过、或已确认覆盖的那份内容。

var _known: Dictionary = {}
var _pending_path := ""
var _pending_hash := ""

func _is_file(path: String) -> bool:
	return not path.is_empty() and not DirAccess.dir_exists_absolute(path) and FileAccess.file_exists(path)

func _fingerprint(path: String) -> String:
	if not _is_file(path): return ""
	return FileAccess.get_sha256(path)

func needs_confirmation(path: String) -> bool:
	cancel() # 每次请求都替换旧的待确认。
	var hash := _fingerprint(path)
	if hash.is_empty():
		# 存在却读不出指纹时也要确认；只有确实不存在才免确认。
		if _is_file(path):
			_pending_path = path
			return true
		return false
	if _known.get(path, "") == hash: return false
	_pending_path = path
	_pending_hash = hash
	return true

func mark_current(path: String) -> void:
	cancel()
	var hash := _fingerprint(path)
	if hash.is_empty(): _known.erase(path)
	else: _known[path] = hash

func confirm(path: String) -> bool:
	var pending_path := _pending_path
	var pending_hash := _pending_hash
	cancel()
	if pending_path.is_empty() or path != pending_path: return false
	return not pending_hash.is_empty() and pending_hash == _fingerprint(path)

func cancel() -> void:
	_pending_path = ""
	_pending_hash = ""
