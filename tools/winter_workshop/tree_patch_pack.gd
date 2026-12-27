extends SceneTree
## 只读取离线差分和街区资源头部。直接保存 Godot 原生压缩数组，不实例化街区。
const BASE := "res://snow_street/"
var bank: PackedByteArray


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or args.size() != 2 or not args[0].is_absolute_path() or not args[1].is_absolute_path():
		quit(2)
		return
	var error := _pack(args[0], args[1])
	if not error.is_empty():
		printerr(error)
		quit(1)
		return
	print("TREE_PATCH_SAVED")
	quit(0)


func _slice(span: Array) -> PackedByteArray:
	var offset := int(span[0])
	var size := int(span[1])
	if offset < 0 or size < 0 or offset > bank.size() - size:
		return PackedByteArray()
	return bank.slice(offset, offset + size)


func _digest(data: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if not data.is_empty() and context.update(data) != OK:
		return ""
	return context.finish().hex_encode()


func _pack(folder: String, target: String) -> String:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("tree_patch.json")))
	var binary := folder.path_join("tree_patch.bin")
	bank = FileAccess.get_file_as_bytes(binary)
	if not doc is Dictionary or doc.get("version") != 1 or bank.is_empty() \
			or doc.get("sha256") != _digest(bank):
		return "树木差分输入不完整"
	for file: String in ["district.scn", "winter_layout.res", "river_cut.res"]:
		if FileAccess.get_sha256(BASE + file) != doc["sources"][file]:
			return "变更中的源文件 " + file
	var original := load(BASE + "river_cut.res") as Resource
	var source: Dictionary = original.get_meta("scene_data")
	var old_street: PackedVector3Array = source["street"]
	var old_bulbs: PackedVector4Array = source["bulbs"]
	var old_colors: PackedColorArray = source["colors"]
	var meta: Dictionary = doc["metadata"]
	var counts := Vector3i(old_street.size(), old_bulbs.size(), old_colors.size())
	var expected: Array = meta["counts"]
	if counts != Vector3i(expected[0], expected[1], expected[2]) \
			or meta["before"] != [_digest(old_street.to_byte_array()), _digest(old_bulbs.to_byte_array()),
					_digest(old_colors.to_byte_array())]:
		return "河岸裁切后的灯光或遮挡不符"
	var street_data := _slice(meta["street"]).to_float32_array()
	var bulb_data := _slice(meta["bulbs"]).to_float32_array()
	if street_data.size() != (counts.x - 6627 * 3) * 3 or bulb_data.size() != counts.y * 4:
		return "遮挡或灯光长度不符"
	var street := PackedVector3Array()
	street.resize(street_data.size() / 3)
	for i: int in street.size():
		street[i] = Vector3(street_data[i*3], street_data[i*3+1], street_data[i*3+2])
	var bulbs := PackedVector4Array()
	bulbs.resize(counts.y)
	for i: int in bulbs.size():
		bulbs[i] = Vector4(bulb_data[i*4], bulb_data[i*4+1], bulb_data[i*4+2], bulb_data[i*4+3])
		if bulbs[i].w != old_bulbs[i].w:
			return "灯光强度变动"
	var batches: Array = []
	var paths: Dictionary = {}
	var removed := 0
	for entry: Dictionary in doc["batches"]:
		var path := NodePath(entry["path"])
		var count := int(entry["count"])
		var vertices := int(entry["vertices"])
		var bytes := _slice(entry["buffer"])
		if path.is_empty() or path.is_absolute() or paths.has(path) or count <= 0 or vertices <= 0 \
				or bytes.size() % 64 != 0 or bytes.size() > count * 64 or _digest(bytes) != entry["after"]:
			return "差分批次损坏 " + str(path)
		paths[path] = true
		removed += count - bytes.size() / 64
		batches.append([path, count, StringName(entry["mesh"]), vertices,
				String(entry["before"]).hex_decode(), bytes.to_float32_array()])
	if batches.size() != 878 or removed != 29419 - 574:
		return "批次或树件总数不符"
	var asset := Resource.new()
	asset.set_meta("format", 1)
	asset.set_meta("batches", batches)
	asset.set_meta("scene_data", {"counts": counts, "before": meta["before"], "street": street, "bulbs": bulbs})
	asset.set_meta("lamps_sha256", doc["lamps"])
	if ResourceSaver.save(asset, target, ResourceSaver.FLAG_COMPRESS) != OK:
		return "无法写入树木差分"
	return ""
