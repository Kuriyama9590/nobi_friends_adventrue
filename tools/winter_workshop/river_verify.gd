extends SceneTree
## 只读取离线布局与差分，使用 CPU 缓冲，不实例化游戏场景。
const Patch = preload("river_patch.gd")
var originals: Dictionary = {}
var cases: int = 0
var failures: int = 0


func _check(label: String, ok: bool) -> void:
	cases += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _read(path: String) -> PackedByteArray:
	return originals.get(path, PackedByteArray())


func _initialize() -> void:
	var root_path: String = OS.get_cmdline_user_args()[0]
	var exchange: String = root_path.path_join("artwork/winter/exchange")
	var data_path: String = root_path.path_join("game/builds/verify/agent-mapdata")
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(exchange.path_join("layout.json")))
	var source := FileAccess.open(exchange.path_join("layout.bin"), FileAccess.READ)
	var text: String = FileAccess.get_file_as_string(data_path.path_join("patch.json"))
	var doc: Dictionary = JSON.parse_string(text)
	var wanted: Dictionary = {}
	for batch: Dictionary in doc["batches"]:
		wanted[batch["path"]] = true
	for row: Dictionary in layout["rows"]:
		var path: String = row["path"]
		if not path.begins_with("District/") or not wanted.has(path.trim_prefix("District/")):
			continue
		var offsets: Array = row["buf"]
		source.seek(int(offsets[0]))
		originals[path.trim_prefix("District/")] = source.get_buffer(int(offsets[1]))
	var result: Dictionary = Patch.prepare(text, _read)
	_check("全部批次通过预检", result.has("buffers"))
	if result.has("buffers"):
		var buffers: Dictionary = result["buffers"]
		_check("批次数相符", buffers.size() == wanted.size() and not buffers.is_empty())
		for batch: Dictionary in doc["batches"]:
			var path: String = batch["path"]
			var floats: PackedFloat32Array = buffers[path]
			_check(path, Patch._digest(floats.to_byte_array()) == batch["after"])
	else:
		print(result)
	_check("空差分", Patch.prepare('{"version":1,"batches":[]}', _read).has("error"))
	var first: Dictionary = doc["batches"][0]
	var path: String = first["path"]
	var saved: PackedByteArray = originals[path]
	originals.erase(path)
	_check("缺少批次", Patch.prepare(text, _read).has("error"))
	var changed: PackedByteArray = saved.duplicate()
	changed[0] = changed[0] ^ 1
	originals[path] = changed
	_check("原始数据偏移", Patch.prepare(text, _read).has("error"))
	originals[path] = saved
	first["after"] = "bad"
	_check("目标数据损坏", Patch.prepare(JSON.stringify(doc), _read).has("error"))
	first["after"] = Patch._digest(Marshalls.base64_to_raw(first["data"]))
	doc["batches"].append(first)
	_check("重复批次", Patch.prepare(JSON.stringify(doc), _read).has("error"))
	print("river_verify cases=", cases, " failures=", failures)
	quit(1 if failures else 0)
