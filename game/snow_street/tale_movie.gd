extends RefCounted
## 雪灯街坊可选本地剧情短片 A / B 的读取与播放生命周期。
## 只认固定文件名（A.ogv、B.ogv）和固定来源顺序，不联网，不碰游戏暂停、输入、音乐、存档或界面。
## 播放结束、超时或 stop() 都只清理一次，随后发出一次 ended；重复 stop() 幂等，重入不再重复发信号。
## 所有失败都安静、有界地返回 false，不改动任何剧情状态。

signal ended

const ALLOWED_KEYS: Array[String] = ["A", "B"]
const MOVIE_DIR: String = "winter_movies"
const MAX_FILE_BYTES: int = 268435456
const MAX_PAGES: int = 200000
const MIN_TIMEOUT_SEC: float = 1.5
const TIMEOUT_MARGIN_SEC: float = 1.0
const TIMEOUT_FACTOR: float = 1.35
const TIMEOUT_PAD_MAX: float = 30.0
## 引擎开始缓冲的宽限；超过后才检查流长度和播放状态，避免把启动瞬间误判为失败。
const STARTUP_GRACE_SEC: float = 0.2
## 刚写入的短片不读缓存，避免同一秒内替换同名文件时按旧 mtime 复用核验结果。
const CACHE_SETTLE_SEC: int = 3

var active: bool = false
var _player: VideoStreamPlayer = null
var _elapsed: float = 0.0
var _timeout: float = 0.0
var _cleanup_pending: bool = false
var _emitting: bool = false
var _check_cache: Dictionary = {}
var _crc_table: PackedInt64Array = PackedInt64Array()


## 绑定外部提供的空播放器；传 null 时本模块保持不可用，但保留信号与幂等的 stop()。
func setup(player: VideoStreamPlayer) -> void:
	if _player != null and not is_instance_valid(_player):
		if active:
			stop()
		_player = null
	if player == _player:
		if _player != null and not _player.finished.is_connected(_on_player_finished):
			_player.finished.connect(_on_player_finished)
		return
	if active:
		stop()
	if _player != null and is_instance_valid(_player) and _player.finished.is_connected(_on_player_finished):
		_player.finished.disconnect(_on_player_finished)
	_player = player
	if _player == null:
		return
	# 只做保守设置，不动总线、输入、界面或游戏自身的暂停状态。
	_player.loop = false
	_player.autoplay = false
	if not _player.finished.is_connected(_on_player_finished):
		_player.finished.connect(_on_player_finished)


## 本机是否有一份通过了固定来源与 Ogg/Theora 结构核验的 A / B 短片。
func available(key: String) -> bool:
	return _resolve(key) != ""


## 开始播放 A / B。返回 true 表示已真正进入播放；false 表示安静拒绝或失败，不留下半开状态。
func start(key: String) -> bool:
	if active or _emitting:
		return false
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		_teardown()
		return false
	var path: String = _resolve(key)
	if path == "":
		_teardown()
		return false
	var stream: VideoStreamTheora = VideoStreamTheora.new()
	stream.file = path
	_cleanup_pending = true
	_player.stream = stream
	var duration: float = _player.get_stream_length()
	if not (duration > 0.0) or duration > 36000.0:
		_teardown()
		return false
	_player.play()
	if not _player.is_playing():
		_teardown()
		return false
	_elapsed = 0.0
	_timeout = clampf(duration * TIMEOUT_FACTOR + TIMEOUT_MARGIN_SEC, MIN_TIMEOUT_SEC, duration + TIMEOUT_PAD_MAX)
	active = true
	return true


## 播放结束、超时、点跳过或外部停止都走这里。未播放时也安全且幂等，每段播放最多发出一次 ended。
func stop() -> void:
	var notify: bool = active
	_teardown()
	if notify:
		_emit_once()


## 每帧推进超时检测，并清理卡在“无效流 / 未在播放”的播放。
func tick(dt: float) -> void:
	if not active:
		return
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		_teardown()
		_emit_once()
		return
	var step: float = dt if dt > 0.0 else 0.0
	if step > 3600.0:
		step = 3600.0
	_elapsed += step
	if _elapsed >= _timeout:
		_teardown()
		_emit_once()
		return
	if _elapsed < STARTUP_GRACE_SEC:
		return
	if _player.get_stream_length() <= 0.0:
		_teardown()
		_emit_once()
		return
	if not _player.is_playing():
		_teardown()
		_emit_once()


func _on_player_finished() -> void:
	if not active:
		return
	_teardown()
	_emit_once()


## 固定来源顺序：先 user://winter_movies/，再导出应用同级 winter_movies，编辑器最后查 res://winter_movies。
func _resolve(key: String) -> String:
	if ALLOWED_KEYS.find(key) < 0:
		return ""
	var file_name: String = "%s.ogv" % key
	var candidates: Array[String] = []
	var user_abs: String = ProjectSettings.globalize_path("user://%s/%s" % [MOVIE_DIR, file_name])
	if user_abs != "":
		candidates.append(user_abs)
	if not OS.has_feature("editor"):
		var exe_dir: String = OS.get_executable_path().get_base_dir()
		if exe_dir != "":
			var sibling_abs: String = exe_dir.path_join(MOVIE_DIR).path_join(file_name)
			if not candidates.has(sibling_abs):
				candidates.append(sibling_abs)
	if OS.has_feature("editor"):
		var res_abs: String = ProjectSettings.globalize_path("res://%s/%s" % [MOVIE_DIR, file_name])
		if res_abs != "" and not candidates.has(res_abs):
			candidates.append(res_abs)
	for candidate in candidates:
		if _valid_ogv(candidate):
			return candidate
	return ""


## 结构核验：常规文件、可读、大小有界，逐页校验 Ogg 页头与 CRC32、序号连续，
## 含 Theora 识别头（0x80 "theora"、主版本 3、帧率字段可信）、至少一个视频数据页与结束页。
## 截断、伪装后缀、纯音频、坏 CRC（会让引擎解码线程失控）与尾随垃圾都在进入引擎前被拒绝。
func _valid_ogv(path: String) -> bool:
	if path == "" or not path.to_lower().ends_with(".ogv"):
		return false
	if not FileAccess.file_exists(path):
		return false
	var probe: FileAccess = FileAccess.open(path, FileAccess.READ)
	if probe == null:
		return false
	var size: int = int(probe.get_length())
	probe.close()
	if size < 27 or size > MAX_FILE_BYTES:
		return false
	var mtime: int = int(FileAccess.get_modified_time(path))
	var now: int = int(Time.get_unix_time_from_system())
	var settled: bool = (now - mtime) > CACHE_SETTLE_SEC
	var cached = _check_cache.get(path)
	if settled and cached != null and cached["size"] == size and cached["mtime"] == mtime:
		return cached["ok"]
	var ok: bool = _inspect_ogv(path, size)
	if settled:
		_check_cache[path] = {"size": size, "mtime": mtime, "ok": ok}
	return ok


func _inspect_ogv(path: String, size: int) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	_ensure_crc_table()
	var pos: int = 0
	var pages: int = 0
	var video_serial: int = -1
	var next_seq: int = 0
	var data_pages: int = 0
	var has_granule: bool = false
	var eos: bool = false
	while pos + 27 <= size and pages < MAX_PAGES:
		var page_start: int = pos
		file.seek(page_start)
		var hdr: PackedByteArray = file.get_buffer(27)
		if hdr.size() < 27 or hdr[4] != 0 or not _starts_with(hdr, 0, "OggS"):
			break
		var header_type: int = hdr[5] & 0xFF
		if (header_type & 0xF8) != 0:
			break
		var nseg: int = hdr[26] & 0xFF
		file.seek(page_start + 27)
		var segs: PackedByteArray = file.get_buffer(nseg)
		if segs.size() < nseg:
			break
		var body_len: int = 0
		for i in nseg:
			body_len += segs[i] & 0xFF
		var body_pos: int = page_start + 27 + nseg
		var page_end: int = body_pos + body_len
		if page_end > size:
			break
		file.seek(page_start)
		var page_bytes: PackedByteArray = file.get_buffer(page_end - page_start)
		if page_bytes.size() != page_end - page_start:
			break
		var expected_crc: int = _read_u32_le(hdr, 22)
		page_bytes[22] = 0
		page_bytes[23] = 0
		page_bytes[24] = 0
		page_bytes[25] = 0
		if _ogg_crc(page_bytes) != expected_crc:
			break
		var gran: int = _read_i64_le(hdr, 6)
		var serial: int = _read_u32_le(hdr, 14)
		var seq: int = _read_u32_le(hdr, 18)
		if video_serial < 0:
			# 识别头必须是该页首个数据包：0x80 "theora"。
			if body_len >= 42:
				file.seek(body_pos)
				var head: PackedByteArray = file.get_buffer(mini(body_len, 64))
				if head.size() >= 36 and (head[0] & 0xFF) == 0x80 and _starts_with(head, 1, "theora") \
						and _parse_theora_fps(head, 1) > 0.0:
					video_serial = serial
					next_seq = seq + 1
		elif serial == video_serial:
			if seq != next_seq:
				break
			next_seq += 1
			if (header_type & 4) != 0:
				eos = true
			var is_header: bool = false
			if body_len >= 7:
				file.seek(body_pos)
				var peek: PackedByteArray = file.get_buffer(7)
				var b0: int = peek[0] & 0xFF
				if (b0 == 0x81 or b0 == 0x82) and _starts_with(peek, 1, "theora"):
					is_header = true
			if not is_header:
				if body_len > 0:
					data_pages += 1
				if gran > 0:
					has_granule = true
		pos = page_end
		pages += 1
	file.close()
	return video_serial >= 0 and data_pages >= 1 and has_granule and eos and pos == size


func _ensure_crc_table() -> void:
	if _crc_table.size() == 256:
		return
	var table: PackedInt64Array = PackedInt64Array()
	table.resize(256)
	for i in 256:
		var r: int = i << 24
		for _j in 8:
			if (r & 0x80000000) != 0:
				r = ((r << 1) & 0xFFFFFFFF) ^ 0x04C11DB7
			else:
				r = (r << 1) & 0xFFFFFFFF
		table[i] = r
	_crc_table = table


## Ogg 的 CRC32：多项式 0x04C11DB7、初值 0、不反射、无最终异或；校验时 CRC 字段先按 0 参与。
func _ogg_crc(data: PackedByteArray) -> int:
	var crc: int = 0
	var table: PackedInt64Array = _crc_table
	for i in data.size():
		var idx: int = ((crc >> 24) & 0xFF) ^ (data[i] & 0xFF)
		crc = ((crc << 8) & 0xFFFFFFFF) ^ table[idx]
	return crc


func _parse_theora_fps(data: PackedByteArray, at: int) -> float:
	# Theora 识别头：签名后 6..8 版本，9..10/11..12 宏块尺寸，13..18 像素尺寸，19..20 偏移，21..24 FRN，25..28 FRD（大端）。
	if at < 0 or at + 29 > data.size():
		return 0.0
	if data[at + 6] != 3:
		return 0.0
	var num: int = _read_u32_be(data, at + 21)
	var den: int = _read_u32_be(data, at + 25)
	if num <= 0 or den <= 0:
		return 0.0
	var fps: float = float(num) / float(den)
	if fps < 1.0 or fps > 240.0:
		return 0.0
	return fps


func _teardown() -> void:
	active = false
	_elapsed = 0.0
	if not _cleanup_pending:
		return
	_cleanup_pending = false
	if is_instance_valid(_player):
		if _player.is_inside_tree() and _player.is_playing():
			_player.stop()
		_player.stream = null


func _emit_once() -> void:
	if _emitting:
		return
	_emitting = true
	ended.emit()
	_emitting = false


func _starts_with(data: PackedByteArray, at: int, needle: String) -> bool:
	return _find_bytes(data, needle, at, at + needle.length()) == at


func _find_bytes(data: PackedByteArray, needle: String, start: int, cap: int) -> int:
	var n: int = needle.length()
	if n <= 0 or start < 0 or start + n > data.size():
		return -1
	var end: int = mini(cap, data.size() - n + 1)
	for i in range(start, end):
		if data[i] != needle.unicode_at(0):
			continue
		var ok: bool = true
		for j in range(1, n):
			if data[i + j] != needle.unicode_at(j):
				ok = false
				break
		if ok:
			return i
	return -1


func _read_u32_le(data: PackedByteArray, at: int) -> int:
	if at < 0 or at + 4 > data.size():
		return 0
	return (data[at] & 0xFF) | ((data[at + 1] & 0xFF) << 8) | ((data[at + 2] & 0xFF) << 16) | ((data[at + 3] & 0xFF) << 24)


func _read_u32_be(data: PackedByteArray, at: int) -> int:
	if at < 0 or at + 4 > data.size():
		return 0
	return ((data[at] & 0xFF) << 24) | ((data[at + 1] & 0xFF) << 16) | ((data[at + 2] & 0xFF) << 8) | (data[at + 3] & 0xFF)


func _read_i64_le(data: PackedByteArray, at: int) -> int:
	if at < 0 or at + 8 > data.size():
		return 0
	var v: int = 0
	for i in 8:
		v |= (data[at + i] & 0xFF) << (8 * i)
	# 最高位为 1 时按无符号溢出处理为 -1，交给调用方当作“无 granule”丢弃。
	if v < 0:
		return 0
	return v
