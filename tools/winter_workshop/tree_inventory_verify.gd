extends SceneTree
## 只校验快照、裁切后的缓冲和筛选结果。没有场景节点或模型生成。
const Remove = preload("tree_inventory_remove.gd")
const OUT := "res://builds/verify/agent-tree-inventory/"
var sources: Dictionary = {}
var checks: int = 0
var failed: int = 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", label)


func read_batch(path: String) -> PackedByteArray:
	return sources.get(path, PackedByteArray())


func verify(folder: String, expected: int) -> void:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "remove.json"))
	var raw := FileAccess.get_file_as_bytes(folder + "remove.bin")
	var result: Dictionary = Remove.prepare(plan, raw, read_batch)
	check(result.has("buffers"), str(result.get("error", "")))
	if not result.has("buffers"):
		return
	var removed: int = 0
	for row: Dictionary in plan["batches"]:
		var path: String = row["path"]
		var values: PackedFloat32Array = result["buffers"][path]
		check(Remove.digest(values.to_byte_array()) == row["after_sha256"], path)
		removed += int(row["count"]) - values.size() / 16
	check(removed == expected, "树件数")
	var first: Dictionary = plan["batches"][0]
	var path: String = first["path"]
	var saved: PackedByteArray = sources[path]
	var changed: PackedByteArray = saved.duplicate()
	changed[0] ^= 1
	sources[path] = changed
	check(Remove.prepare(plan, raw, read_batch).has("error"), "原缓冲变化")
	sources[path] = saved
	var corrupt: PackedByteArray = raw.duplicate()
	corrupt[0] ^= 1
	check(Remove.prepare(plan, corrupt, read_batch).has("error"), "差分损坏")
	first["slots"][0] = first["count"]
	check(Remove.prepare(plan, raw, read_batch).has("error"), "槽号越界")
	print(folder, " batches=", plan["batches"].size(), " removed=", removed)


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var files: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT + "static.json"))
	var cut := FileAccess.open(OUT + "static.bin", FileAccess.READ)
	var archive: String = OS.get_cmdline_user_args()[0].path_join("artwork/winter/exchange")
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(archive.path_join("layout.json")))
	var data := FileAccess.open(archive.path_join("layout.bin"), FileAccess.READ)
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT + "remove.json"))
	var needed: Dictionary = {}
	for row: Dictionary in plan["batches"]:
		needed[row["path"]] = true
	for row: Dictionary in layout["rows"]:
		var path: String = row["path"]
		if not path.begins_with("District/") or not needed.has(path.trim_prefix("District/")):
			continue
		path = path.trim_prefix("District/")
		var ref: Array = row["buf"]
		var source := data
		if files["cut"].has(path):
			ref = files["cut"][path][2]
			source = cut
		source.seek(int(ref[0]))
		sources[path] = source.get_buffer(int(ref[1]))
	check(sources.size() == needed.size(), "数据来源完整")
	verify(OUT, 29419)
	verify(OUT + "subset/", 368)
	print("tree_inventory_verify checks=", checks, " failed=", failed)
	quit(0 if failed == 0 else 1)
