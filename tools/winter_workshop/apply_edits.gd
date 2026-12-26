extends SceneTree
## 离线应用 Blender 修改报告。只在全新的隔离目录写场景副本和 decor 变更清单。
## 在隔离图形会话验证 MultiMesh 缓冲。多个房间重复传 --patch，每份都以原始快照为基线。
## godot --audio-driver Dummy --path <隔离项目> --script <本文件> -- \
##   --snapshot=<含 layout.json/layout.bin 的目录> --patch=<patch JSON> --out=<新绝对目录>

const REQUIRED_SOURCES := [
	"arcade_gallery.gd", "backyard_handmade.gd", "bridge_handmade.gd", "district.scn",
	"home_handmade.gd", "listening_booth.gd", "river_handmade.gd", "rooms.scn",
	"shop_handmade.gd", "snow_architecture.gd", "toy_shopfront.gd", "winter_joinery.gd",
	"winter_shopfronts.gd", "winter_stalls.gd", "winter_sun.gd", "yard_stage.gd",
]
const ALLOWED_ROOTS := ["Rooms", "District"]
const TILED := ["background", "buildings"]
const MAX_F32 := 3.4028233e38
const MAX_JSON_INT := 9007199254740991.0

var _error := ""
var _snapshot := ""
var _layout_doc: Dictionary = {}
var _layout_digest := ""
var _bank := PackedByteArray()
var _rows: Array = []
var _starts: Array[int] = []
var _row_keys: Array[String] = []
var _by_path: Dictionary = {}
var _file_counts: Dictionary = {}
var _standalone_keys: Array[String] = []
var _changes: Array = []
var _decor_entries: Array = []
var _prepared: Array = []


func _initialize() -> void:
	# 与 prepare_winter_meshes.gd 同步。二次保存前须保留内嵌压缩图集。
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	quit(_run())


func _run() -> int:
	var args := _parse_args()
	if not _error.is_empty():
		return _finish(2)
	_snapshot = _resolve_input(str(args.get("snapshot", "")))
	var patch_paths: Array = args["patch"]
	var out := _resolve_out(str(args.get("out", "")))
	if _snapshot.is_empty() or not DirAccess.dir_exists_absolute(_snapshot):
		_fail("snapshot 必须是存在的绝对目录或 res:// 目录")
		return _finish(2)
	for raw in patch_paths:
		var path := _resolve_input(str(raw))
		if path.is_empty() or not FileAccess.file_exists(path):
			_fail("patch 必须是存在的绝对文件或 res:// 文件")
			return _finish(2)
	var layout_json := _snapshot.path_join("layout.json")
	var layout_bin := _snapshot.path_join("layout.bin")
	if not FileAccess.file_exists(layout_json) or not FileAccess.file_exists(layout_bin):
		_fail("snapshot 缺少 layout.json 或 layout.bin")
		return _finish(2)
	if out.is_empty():
		_fail("out 必须是新的绝对路径且不能含 URI 协议")
		return _finish(2)
	if DirAccess.dir_exists_absolute(out) or FileAccess.file_exists(out):
		_fail("out 必须是不存在的新目录: " + out)
		return _finish(2)
	var parent := out.get_base_dir()
	if parent.is_empty() or not DirAccess.dir_exists_absolute(parent):
		_fail("out 的父目录不存在: " + parent)
		return _finish(2)
	if _forbidden_out(out):
		_fail("拒绝写入源项目、引擎、用户数据或 snapshot 目录: " + out)
		return _finish(2)

	var layout_bytes := FileAccess.get_file_as_bytes(layout_json)
	if layout_bytes.is_empty():
		_fail("layout.json 为空或不可读")
		return _finish(1)
	_layout_digest = _sha256_bytes(layout_bytes)
	var doc_value: Variant = _parse_json_bytes(layout_bytes, "layout.json")
	if doc_value == null or not _load_layout_doc(doc_value):
		return _finish(1)
	if not _verify_sources(_layout_doc.get("sources")):
		return _finish(1)
	if not _load_bank(layout_bin):
		return _finish(1)
	if not _index_rows():
		return _finish(1)

	var files: Dictionary = {}
	for raw in patch_paths:
		var patch_bytes := FileAccess.get_file_as_bytes(_resolve_input(str(raw)))
		if patch_bytes.is_empty():
			_fail("patch 为空或不可读")
			return _finish(1)
		var patch_value: Variant = _parse_json_bytes(patch_bytes, "patch")
		if not (patch_value is Dictionary):
			_fail("patch 顶层必须是对象")
			return _finish(1)
		if not _validate_patch(patch_value):
			return _finish(1)
		if files.has(patch_value.file):
			_fail("同一房间只能传一份完整变更: " + str(patch_value.file))
			return _finish(1)
		files[patch_value.file] = true
	if not _prepare_base_outputs():
		return _finish(1)
	if not _write_outputs(out):
		return _finish(1)
	var base_count := 0
	for change in _changes:
		if str(change.get("phase", "")) == "base":
			base_count += 1
	print("APPLY_EDITS_OK layout=%s file=%s base=%d decor=%d out=%s" % [
		_layout_digest, ",".join(files.keys()), base_count, _decor_entries.size(), out])
	return 0


func _finish(code: int) -> int:
	if not _error.is_empty():
		printerr("APPLY_EDITS_ERROR: " + _error)
	return code


func _fail(message: String) -> bool:
	if _error.is_empty():
		_error = message
	return false


func _parse_args() -> Dictionary:
	var found: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		var text := str(arg)
		if not text.begins_with("--"):
			_fail("未知参数: " + text)
			return {}
		var equal := text.find("=")
		if equal <= 2:
			_fail("参数必须使用 --name=value: " + text)
			return {}
		var key := text.substr(2, equal - 2)
		if key != "snapshot" and key != "patch" and key != "out":
			_fail("未知参数: " + key)
			return {}
		if found.has(key) and key != "patch":
			_fail("参数重复: " + key)
			return {}
		var value := text.substr(equal + 1)
		if value.is_empty():
			_fail("参数值为空: " + key)
			return {}
		if key == "patch":
			if not found.has(key): found[key] = []
			found[key].append(value)
		else:
			found[key] = value
	for required in ["snapshot", "patch", "out"]:
		if not found.has(required):
			_fail("缺少参数 --%s=" % required)
			return {}
	return found


func _normalise_slashes(path: String) -> String:
	var result := path.replace("\\", "/").simplify_path()
	while result.length() > 1 and result.ends_with("/") and not result.ends_with(":/"):
		result = result.left(result.length() - 1)
	return result


func _resolve_input(raw: String) -> String:
	if raw.is_empty():
		return ""
	if raw.begins_with("res://") or raw.begins_with("user://"):
		return _normalise_slashes(ProjectSettings.globalize_path(raw))
	if not raw.is_absolute_path():
		return ""
	var slashed := raw.replace("\\", "/")
	if slashed.begins_with("//"):
		return ""
	return _normalise_slashes(slashed)


func _resolve_out(raw: String) -> String:
	if raw.is_empty() or raw.contains("://") or not raw.is_absolute_path():
		return ""
	var slashed := raw.replace("\\", "/")
	if slashed.begins_with("//"):
		return ""
	return _normalise_slashes(slashed)


func _comparison_path(path: String) -> String:
	return path.to_lower() if OS.get_name() == "Windows" else path


func _within(child: String, root: String) -> bool:
	if root.is_empty():
		return false
	var c := _comparison_path(child)
	var r := _comparison_path(root)
	if r.ends_with("/"):
		return c.begins_with(r)
	return c == r or c.begins_with(r + "/")


func _forbidden_out(out: String) -> bool:
	var project_root := _normalise_slashes(ProjectSettings.globalize_path("res://"))
	if _within(out, project_root) and not _within(out, project_root.path_join("builds")):
		return true
	var roots: Array[String] = [
		_normalise_slashes(project_root.path_join("../tools")),
		_normalise_slashes(OS.get_executable_path().get_base_dir()),
		_normalise_slashes(_snapshot),
	]
	var user_dir := OS.get_user_data_dir()
	if not user_dir.is_empty():
		roots.append(_normalise_slashes(user_dir))
	for root in roots:
		if _within(out, root):
			return true
	return false


func _parse_json_bytes(bytes: PackedByteArray, label: String) -> Variant:
	var json := JSON.new()
	var error := json.parse(bytes.get_string_from_utf8())
	if error != OK:
		_fail("%s JSON 解析失败，第 %d 行: %s" % [label, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


func _sha256_bytes(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK:
		_fail("无法初始化 SHA-256")
		return ""
	hash.update(bytes)
	return hash.finish().hex_encode().to_lower()


func _is_hex64(text: String) -> bool:
	if text.length() != 64:
		return false
	for i in text.length():
		var code := text.unicode_at(i)
		if not ((code >= 48 and code <= 57) or (code >= 97 and code <= 102)):
			return false
	return true


func _json_int(value: Variant) -> Variant:
	if typeof(value) == TYPE_INT:
		return int(value)
	if typeof(value) == TYPE_FLOAT:
		var number := float(value)
		if is_finite(number) and absf(number) <= MAX_JSON_INT and floor(number) == number:
			return int(number)
	return null


func _finite_nonnegative(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	var number := float(value)
	return is_finite(number) and number >= 0.0


func _valid_layout_path(path: String) -> bool:
	if path.is_empty() or path.contains("\\") or path.contains(":") or path.begins_with("/"):
		return false
	var parts := path.split("/", true)
	if parts.size() < 2 or not (str(parts[0]) in ALLOWED_ROOTS):
		return false
	for part in parts:
		var name := str(part)
		if name.is_empty() or name == "." or name == "..":
			return false
	return true


func _load_layout_doc(value: Variant) -> bool:
	if not (value is Dictionary):
		return _fail("layout.json 顶层必须是对象")
	var doc: Dictionary = value
	_layout_doc = doc
	var schema: Variant = _json_int(doc.get("schema"))
	if schema == null or int(schema) != 1:
		return _fail("layout schema 必须为 1")
	var errors: Variant = doc.get("errors")
	if not (errors is Array) or not (errors as Array).is_empty():
		return _fail("layout.errors 必须为空数组")
	if not (doc.get("rows") is Array) or (doc.get("rows") as Array).is_empty():
		return _fail("layout.rows 缺失或为空")
	if not (doc.get("meshes") is Array) or (doc.get("meshes") as Array).is_empty():
		return _fail("layout.meshes 缺失或为空")
	if not (doc.get("sources") is Dictionary):
		return _fail("layout.sources 必须是对象")
	if not (doc.get("standalone") is Array):
		return _fail("layout.standalone 必须是数组")
	if _json_int(doc.get("count")) == null:
		return _fail("layout.count 必须是整数")
	var digest: Variant = doc.get("sha256")
	if not (digest is String) or not _is_hex64(str(digest)):
		return _fail("layout.sha256 必须是 64 位小写十六进制")
	return true


func _verify_sources(value: Variant) -> bool:
	if not (value is Dictionary):
		return _fail("layout.sources 必须是对象")
	var sources: Dictionary = value
	if sources.size() != REQUIRED_SOURCES.size():
		return _fail("layout.sources 来源清单不完整")
	for name in REQUIRED_SOURCES:
		var expected: Variant = sources.get(name)
		if not (expected is String) or not _is_hex64(str(expected)):
			return _fail("来源摘要缺失或格式错误: " + str(name))
		var path := "res://snow_street/" + str(name)
		var actual := FileAccess.get_sha256(path).to_lower()
		# 另一台机器上的 Git 可能仅转换了换行符。场景和资源仍按原始字节校验。
		if path.ends_with(".gd") and actual != str(expected):
			var source := FileAccess.get_file_as_string(path)
			if source.contains("\r\n"):
				actual = _sha256_bytes(source.replace("\r\n","\n").to_utf8_buffer())
		# 归档时移除了店面脚本末尾的两个空行。只接受已核过的这对摘要。
		if name == "winter_shopfronts.gd" and str(expected) == "2cc7ef6e960dde64a556c2e7ac4933913732d645bc73f9c8a157e055d4264120" \
				and actual == "b725e64af74776a3a5017dcc28bc45ca2884b4449e2e34dd8484b1a485959cd7":
			continue
		# 本次迁移只替换了读取器。允许精确配对的新读取器和未改动的原始摆放包。
		if name == "winter_sun.gd" and str(expected) == "b6548f679767b00bc6613973c6335c20e2c805016993ac453174feae0cf489d9" \
				and actual == "d88a2a4450e584b0fe029db51486c8883b9a7c89c6e3501ca9b0a3035f25ef20" \
				and FileAccess.get_sha256("res://snow_street/winter_layout.res") == "c4ddca45781258bc32977282be0c3cdd63dd4030003bccbc70fe48a78c1976f4":
			continue
		if actual.is_empty() or actual != str(expected):
			return _fail("来源文件摘要与布局不符: " + str(name))
	return true


func _load_bank(path: String) -> bool:
	_bank = FileAccess.get_file_as_bytes(path)
	if _bank.is_empty():
		return _fail("layout.bin 为空或不可读")
	var expected := str(_layout_doc.get("sha256", ""))
	var actual := _sha256_bytes(_bank)
	if actual.is_empty() or actual != expected:
		return _fail("layout.bin 的 SHA-256 与 layout.json 不符")
	return true


func _bucket_key(path: String) -> String:
	var parts := path.split("/", true)
	var root := str(parts[0])
	var branch := str(parts[1])
	if root == "Rooms":
		if branch in ["Tableware", "Table", "Served"]:
			return "house_bits"
		if branch in ["Folded", "Together", "Bundle", "Quilts", "Sleeping"]:
			return "house_linen"
		if branch == "Lounge" or branch.begins_with("Wall1"):
			return "house_bottom"
		return "house_top"
	if branch.begins_with("Friend"):
		return "actors"
	for index in range(2, parts.size()):
		var node_name := str(parts[index])
		if node_name == "Clerk" or node_name == "Dining":
			return "actors"
	if branch == "Shops":
		if parts.size() < 3:
			return ""
		var shop := str(parts[2])
		if not (shop.begins_with("Shop") or shop.begins_with("Room")) or shop.length() <= 4:
			return ""
		var suffix := shop.substr(4)
		for i in suffix.length():
			var code := suffix.unicode_at(i)
			if code < 48 or code > 57:
				return ""
		var room := int(suffix)
		if room < 6 or room > 28 or room == 19:
			return ""
		return "shop_%02d" % room
	if branch.begins_with("Store"):
		return "street_shops"
	if branch.begins_with("Tram") or branch.begins_with("Car"):
		return "travel"
	if branch.begins_with("LampNorth") or branch in ["Stop", "Cross", "Amber", "Go"]:
		return "signals"
	match branch:
		"House":
			return "facade"
		"Garden":
			return "garden"
		"Hall":
			return "arcade_floor"
		"Music":
			return "arcade_music"
		"HallLid", "MusicLid", "Roof", "Shell", "Stairs", "LowerFront", "UpperFront":
			return "arcade_shell"
		"Bell":
			return "signals"
		"Ground":
			return "streetscape"
		"Horizon":
			return "background"
		"Neighbors":
			return "buildings"
		"Evening":
			return "evening"
		"Laneways":
			return "alley"
		"North":
			return "north"
		"Market":
			return "market"
		"Square":
			return "square"
		"Rest", "StreetSupper":
			return "dining"
		"Shop":
			return "street_shops"
	return "arcade_other"


func _cell_label(cell: int) -> String:
	var label := str(absi(cell))
	if label.length() < 2:
		label = "0" + label
	return ("p" if cell >= 0 else "m") + label


func _record(row_index: int, slot: int) -> PackedFloat32Array:
	var row: Dictionary = _rows[row_index]
	var bounds: Array = row.get("buf")
	var offset := int(bounds[0]) + slot * 64
	return _bank.slice(offset, offset + 64).to_float32_array()


func _index_rows() -> bool:
	var doc_rows: Array = _layout_doc.get("rows")
	var meshes: Array = _layout_doc.get("meshes")
	var total := 0
	_rows = doc_rows
	_starts.clear()
	_row_keys.clear()
	_by_path.clear()
	_file_counts.clear()
	for index in _rows.size():
		var row_value: Variant = _rows[index]
		if not (row_value is Dictionary):
			return _fail("layout.rows[%d] 必须是对象" % index)
		var row: Dictionary = row_value
		var path_value: Variant = row.get("path")
		if not (path_value is String) or not _valid_layout_path(str(path_value)):
			return _fail("layout.rows[%d] path 非法或越过 Rooms/District" % index)
		var path := str(path_value)
		if _by_path.has(path):
			return _fail("layout.rows path 重复: " + path)
		var count_value: Variant = _json_int(row.get("count"))
		if count_value == null or int(count_value) <= 0:
			return _fail("layout.rows[%d] count 非法" % index)
		var count := int(count_value)
		var stride_value: Variant = _json_int(row.get("stride"))
		if stride_value == null or int(stride_value) != 16:
			return _fail("layout.rows[%d] stride 必须为 16" % index)
		if typeof(row.get("custom")) != TYPE_BOOL or not bool(row.get("custom")):
			return _fail("layout.rows[%d] 必须启用 custom data" % index)
		if typeof(row.get("colors")) != TYPE_BOOL or bool(row.get("colors")):
			return _fail("layout.rows[%d] 不接受独立顶点色缓冲" % index)
		if not (row.get("phase") is String) or not (str(row.get("phase")) in ["base", "decor"]):
			return _fail("layout.rows[%d] phase 非法" % index)
		var shape_value: Variant = _json_int(row.get("shape"))
		if shape_value == null or int(shape_value) < 0 or int(shape_value) >= meshes.size():
			return _fail("layout.rows[%d] shape 越界" % index)
		var bounds_value: Variant = row.get("buf")
		if not (bounds_value is Array) or (bounds_value as Array).size() != 2:
			return _fail("layout.rows[%d] buf 必须是两个整数" % index)
		var bounds: Array = bounds_value
		var offset_value: Variant = _json_int(bounds[0])
		var length_value: Variant = _json_int(bounds[1])
		if offset_value == null or length_value == null:
			return _fail("layout.rows[%d] buf 整数非法" % index)
		var offset := int(offset_value)
		var length := int(length_value)
		if offset < 0 or offset % 4 != 0 or length != count * 64 \
				or offset > _bank.size() or length > _bank.size() - offset:
			return _fail("layout.rows[%d] 缓冲范围越界" % index)
		_starts.append(total)
		_row_keys.append("")
		_by_path[path] = index
		total += count
	var expected_total := int(_json_int(_layout_doc.get("count")))
	if total != expected_total:
		return _fail("layout.rows 的顺序计数与 layout.count 不符")

	var seen_paths := _by_path.duplicate()
	var standalone: Array = _layout_doc.get("standalone")
	_standalone_keys.clear()
	for index in standalone.size():
		var extra_value: Variant = standalone[index]
		if not (extra_value is Array) or (extra_value as Array).size() != 4:
			return _fail("layout.standalone[%d] 格式非法" % index)
		var extra: Array = extra_value
		if not (extra[0] is String) or not _valid_layout_path(str(extra[0])) or str(extra[1]) != "mesh":
			return _fail("layout.standalone[%d] 路径或类型非法" % index)
		if seen_paths.has(str(extra[0])):
			return _fail("layout.standalone[%d] 路径重复" % index)
		seen_paths[str(extra[0])] = true
		var shape_value: Variant = _json_int(extra[2])
		if shape_value == null or int(shape_value) < 0 or int(shape_value) >= meshes.size():
			return _fail("layout.standalone[%d] shape 越界" % index)
		var matrix: Variant = extra[3]
		if not (matrix is Array) or (matrix as Array).size() != 12:
			return _fail("layout.standalone[%d] matrix 非法" % index)
		for number in matrix:
			if (typeof(number) != TYPE_INT and typeof(number) != TYPE_FLOAT) or not is_finite(float(number)):
				return _fail("layout.standalone[%d] matrix 含非有限值" % index)
		var key := _bucket_key(str(extra[0]))
		if key.is_empty():
			return _fail("layout.standalone[%d] 无法归类" % index)
		if key in TILED:
			key += "_p00_p00"
		_standalone_keys.append(key)

	for index in _rows.size():
		var row: Dictionary = _rows[index]
		var key := _bucket_key(str(row.get("path")))
		if key.is_empty():
			return _fail("layout.rows[%d] 无法归类" % index)
		if key in TILED:
			var first := _record(index, 0)
			if first.size() != 16 or not is_finite(first[3]) or not is_finite(first[11]):
				return _fail("layout.rows[%d] 分块首实例非有限" % index)
			key += "_" + _cell_label(floori(first[3] / 80.0)) + "_" + _cell_label(floori(first[11] / 80.0))
		_row_keys[index] = key
		if key != "actors":
			_file_counts[key] = int(_file_counts.get(key, 0)) + int(row.get("count"))
	for key in _standalone_keys:
		if key != "actors":
			_file_counts[key] = int(_file_counts.get(key, 0)) + 1
	return true


func _raw_numbers(value: Variant, label: String) -> PackedFloat64Array:
	if not (value is Array) or (value as Array).size() != 16:
		_fail(label + " 必须是含 16 个数值的数组")
		return PackedFloat64Array()
	var numbers := PackedFloat64Array()
	numbers.resize(16)
	var list: Array = value
	for index in 16:
		var item: Variant = list[index]
		if typeof(item) != TYPE_INT and typeof(item) != TYPE_FLOAT:
			_fail("%s[%d] 不是数值" % [label, index])
			return PackedFloat64Array()
		var number := float(item)
		if not is_finite(number) or absf(number) > MAX_F32:
			_fail("%s[%d] 非有限或超出 float32 范围" % [label, index])
			return PackedFloat64Array()
		numbers[index] = number
	return numbers


func _validate_patch(patch_value: Variant) -> bool:
	var patch: Dictionary = patch_value
	var required := ["file", "checked", "max_matrix_error", "max_color_error",
		"max_geometry_error_m", "layout", "changes"]
	if patch.has("units"):
		var count: Variant = _json_int(patch["units"])
		if count == null or int(count) < 0:
			return _fail("patch.units 非法")
		required.append("units")
	if patch.size() != required.size():
		return _fail("patch 顶层字段不完整或夹带未知字段")
	for key in required:
		if not patch.has(key):
			return _fail("patch 缺少字段: " + str(key))
	var file_value: Variant = patch.get("file")
	if not (file_value is String) or str(file_value).is_empty():
		return _fail("patch.file 非法")
	var file_key := str(file_value)
	var digest_value: Variant = patch.get("layout")
	if not (digest_value is String) or not _is_hex64(str(digest_value)) \
			or str(digest_value) != _layout_digest:
		return _fail("patch.layout 与 snapshot/layout.json SHA-256 不符")
	var checked_value: Variant = _json_int(patch.get("checked"))
	if checked_value == null or int(checked_value) < 0 \
			or not _file_counts.has(file_key) or int(checked_value) != int(_file_counts[file_key]):
		return _fail("patch.checked 与声明房间的 layout 范围不符")
	for key in ["max_matrix_error", "max_color_error", "max_geometry_error_m"]:
		if not _finite_nonnegative(patch.get(key)):
			return _fail("patch.%s 非有限或为负" % str(key))
	var changes_value: Variant = patch.get("changes")
	if not (changes_value is Array) or (changes_value as Array).is_empty():
		return _fail("patch.changes 必须是非空数组")
	var seen_ids: Dictionary = {}
	var seen_locations: Dictionary = {}
	var change_keys := ["id", "path", "slot", "phase", "before", "after"]
	var changes: Array = changes_value
	for change_index in changes.size():
		var item_value: Variant = changes[change_index]
		var prefix := "patch.changes[%d]" % change_index
		if not (item_value is Dictionary):
			return _fail(prefix + " 必须是对象")
		var item: Dictionary = item_value
		if item.size() != change_keys.size():
			return _fail(prefix + " 字段不完整或夹带未知字段")
		for key in change_keys:
			if not item.has(key):
				return _fail(prefix + " 缺少 " + str(key))
		var id_value: Variant = _json_int(item.get("id"))
		var slot_value: Variant = _json_int(item.get("slot"))
		if id_value == null or slot_value == null:
			return _fail(prefix + " id/slot 必须是整数")
		var id := int(id_value)
		var slot := int(slot_value)
		if seen_ids.has(id):
			return _fail(prefix + " id 重复: %d" % id)
		var path_value: Variant = item.get("path")
		if not (path_value is String) or not _valid_layout_path(str(path_value)):
			return _fail(prefix + " path 非法或越过 Rooms/District")
		var path := str(path_value)
		if not _by_path.has(path):
			return _fail(prefix + " path 不在 layout.rows: " + path)
		var location := "%s#%d" % [path, slot]
		if seen_locations.has(location):
			return _fail(prefix + " 同一位置重复: " + location)
		var row_index := int(_by_path[path])
		var row: Dictionary = _rows[row_index]
		var count := int(row.get("count"))
		if slot < 0 or slot >= count:
			return _fail(prefix + " slot 越界")
		if id != _starts[row_index] + slot:
			return _fail(prefix + " id 与 layout.rows 顺序及 slot 不符")
		var phase_value: Variant = item.get("phase")
		if not (phase_value is String) or str(phase_value) != str(row.get("phase")):
			return _fail(prefix + " phase 与 layout.rows 顺序项不符")
		var phase := str(phase_value)
		var key := _row_keys[row_index]
		if key == "actors":
			return _fail(prefix + " 禁止改动角色记录")
		if key != file_key:
			return _fail(prefix + " 不属于 patch.file 声明的授权范围")
		var root := str(path).get_slice("/", 0)
		if not (root in ALLOWED_ROOTS):
			return _fail(prefix + " root 未授权")
		var before := _raw_numbers(item.get("before"), prefix + ".before")
		if not _error.is_empty():
			return false
		var after_raw := _raw_numbers(item.get("after"), prefix + ".after")
		if not _error.is_empty():
			return false
		var record := _record(row_index, slot)
		if record.size() != 16:
			return _fail(prefix + " layout.bin 记录长度错误")
		# JSON 数字按双精度读入，重新量化到引擎缓冲的单精度后逐项精确比较。
		var source32 := PackedFloat32Array(Array(before))
		for number_index in 16:
			if not is_finite(record[number_index]) or source32[number_index] != record[number_index]:
				return _fail(prefix + " before 与 layout.bin 原值不符")
		if after_raw[15] != before[15]:
			return _fail(prefix + " 禁止改变材质编号")
		for channel in range(12, 15):
			if after_raw[channel] < 0.0 or after_raw[channel] > 1.0:
				return _fail(prefix + " 颜色通道越界")
		var after := PackedFloat32Array()
		after.resize(16)
		for number_index in 16:
			after[number_index] = after_raw[number_index]
			if not is_finite(after[number_index]):
				return _fail(prefix + " after 转 float32 后非有限")
		if after[15] != record[15]:
			return _fail(prefix + " 材质编号改变或精度丢失")
		for channel in range(12, 15):
			if after[channel] < 0.0 or after[channel] > 1.0:
				return _fail(prefix + " 颜色通道越界")
		var a := float(after[0])
		var b := float(after[1])
		var c := float(after[2])
		var d := float(after[4])
		var e := float(after[5])
		var f := float(after[6])
		var g := float(after[8])
		var h := float(after[9])
		var i := float(after[10])
		var determinant := a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
		if not is_finite(determinant) or determinant <= 0.0:
			return _fail(prefix + " 姿态行列式必须为正且有限")
		var differs := false
		for number_index in 15:
			if after[number_index] != record[number_index]:
				differs = true
		if not differs:
			return _fail(prefix + " 未产生变换或颜色变化")
		seen_ids[id] = true
		seen_locations[location] = true
		var original: Dictionary = item.duplicate(true)
		_changes.append({
			"id": id,
			"slot": slot,
			"path": path,
			"root": root,
			"phase": phase,
			"row": row_index,
			"before": record,
			"after": after,
			"original": original,
			"patch_file": file_key,
		})
		if phase == "decor":
			_decor_entries.append(original)
	return true


func _prepare_base_outputs() -> bool:
	_prepared.clear()
	var groups: Dictionary = {}
	for change in _changes:
		if str(change.get("phase", "")) != "base":
			continue
		var root_id := str(change.get("root", ""))
		if not groups.has(root_id):
			var source_path := "res://snow_street/%s.scn" % root_id.to_lower()
			var packed_source: Resource = ResourceLoader.load(source_path, "PackedScene", ResourceLoader.CACHE_MODE_REUSE)
			if not (packed_source is PackedScene):
				_free_groups(groups)
				return _fail("无法加载源 PackedScene: " + source_path)
			var root_node := (packed_source as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
			if root_node == null:
				_free_groups(groups)
				return _fail("无法实例化源场景: " + source_path)
			groups[root_id] = {
				"root": root_node,
				"tree": _tree_snapshot(root_node),
				"before_mm": _multi_fingerprints(root_node),
				"nodes": {},
			}
		if not _error.is_empty():
			_free_groups(groups)
			return false
		var group: Dictionary = groups[root_id]
		var root_node: Node = group.get("root")
		var full_path := str(change.get("path", ""))
		var rel := full_path.substr(root_id.length() + 1)
		var row_index := int(change.get("row"))
		var row: Dictionary = _rows[row_index]
		var node_value := root_node.get_node_or_null(NodePath(rel))
		if node_value == null or not (node_value is MultiMeshInstance3D):
			_free_groups(groups)
			return _fail("源场景找不到对应 MultiMeshInstance3D: " + full_path)
		var node: MultiMeshInstance3D = node_value
		var mm: MultiMesh = node.multimesh
		if mm == null or mm.mesh == null or mm.transform_format != MultiMesh.TRANSFORM_3D \
				or not mm.use_custom_data or mm.use_colors or mm.instance_count != int(row.get("count")):
			_free_groups(groups)
			return _fail("源 MultiMesh 属性与 layout.rows 不符: " + full_path)
		var live := mm.buffer
		if live.size() != int(row.get("count")) * 16:
			_free_groups(groups)
			return _fail("源 MultiMesh 缓冲长度与 layout.rows 不符: " + full_path)
		var nodes: Dictionary = group.get("nodes")
		if not nodes.has(rel):
			var duplicate_mm := mm.duplicate(false) as MultiMesh
			if duplicate_mm == null:
				_free_groups(groups)
				return _fail("无法复制 MultiMesh: " + full_path)
			var original: PackedFloat32Array = live.duplicate()
			nodes[rel] = {
				"node": node,
				"mm": duplicate_mm,
				"original": original,
				"expected": original.duplicate(),
				"row": row_index,
			}
		var plan: Dictionary = nodes[rel]
		if int(plan.get("row", -1)) != row_index:
			_free_groups(groups)
			return _fail("同一节点映射到不同 layout.rows 项: " + full_path)
		var original: PackedFloat32Array = plan.get("original")
		var expected: PackedFloat32Array = plan.get("expected")
		var slot := int(change.get("slot"))
		var offset := slot * 16
		var before: PackedFloat32Array = change.get("before")
		var after: PackedFloat32Array = change.get("after")
		for number_index in 16:
			if original[offset + number_index] != before[number_index]:
				_free_groups(groups)
				return _fail("源场景现场缓冲与 layout.bin before 不符: " + full_path)
		for number_index in 16:
			expected[offset + number_index] = after[number_index]
		plan["expected"] = expected
	if _error.is_empty():
		for root_id in groups:
			var group: Dictionary = groups[root_id]
			var root_node: Node = group.get("root")
			var nodes: Dictionary = group.get("nodes")
			var targets: Dictionary = {}
			for rel in nodes:
				var plan: Dictionary = nodes[rel]
				var mm: MultiMesh = plan.get("mm")
				var expected: PackedFloat32Array = plan.get("expected")
				mm.buffer = expected
				mm.emit_changed()
				var node: MultiMeshInstance3D = plan.get("node")
				node.multimesh = mm
				targets[rel] = expected
			if not _same_data(_tree_snapshot(root_node), group.get("tree")):
				_free_groups(groups)
				return _fail("更新缓冲改变了节点层级、owner 或 metadata")
			var packed_out := PackedScene.new()
			var pack_error := packed_out.pack(root_node)
			if pack_error != OK:
				_free_groups(groups)
				return _fail("PackedScene.pack 失败: %s (%d)" % [root_id, pack_error])
			group["scene"] = packed_out
			group["targets"] = targets
			group["expected_mm"] = _multi_fingerprints(root_node)
	for root_id in groups:
		var group: Dictionary = groups[root_id]
		var packed_scene: PackedScene = group.get("scene")
		var root_node: Node = group.get("root")
		root_node.free()
		_prepared.append({
			"root_id": root_id,
			"scene": packed_scene,
			"tree": group.get("tree"),
			"mm": group.get("expected_mm"),
			"targets": group.get("targets"),
		})
	return true


func _free_groups(groups: Dictionary) -> void:
	for group_value in groups.values():
		var group: Dictionary = group_value
		var node: Variant = group.get("root")
		if node is Node and is_instance_valid(node):
			(node as Node).free()


func _write_outputs(out: String) -> bool:
	if DirAccess.dir_exists_absolute(out) or FileAccess.file_exists(out):
		return _fail("out 在写入前已存在: " + out)
	var make_error := DirAccess.make_dir_absolute(out)
	if make_error != OK:
		return _fail("无法新建 out 目录: %s (%d)" % [out, make_error])
	var written: Array[String] = []
	for group in _prepared:
		var root_id := str(group.get("root_id", ""))
		var destination := out.path_join(root_id.to_lower() + ".scn")
		var save_error := ResourceSaver.save(group.get("scene"), destination, ResourceSaver.FLAG_COMPRESS)
		if FileAccess.file_exists(destination):
			written.append(destination)
		if save_error != OK:
			_cleanup_output(out, written)
			return _fail("ResourceSaver.save 失败: %s (%d)" % [destination, save_error])
		if not _verify_scene(destination, group):
			_cleanup_output(out, written)
			return false
	if not _write_decor(out, written):
		_cleanup_output(out, written)
		return false
	return true


func _write_decor(out: String, written: Array[String]) -> bool:
	if _decor_entries.is_empty():
		return true
	var destination := out.path_join("decor_edits.json")
	var file := FileAccess.open(destination, FileAccess.WRITE)
	if file == null:
		return _fail("无法写入 decor_edits.json: %s" % FileAccess.get_open_error())
	written.append(destination)
	file.store_string(JSON.stringify(_decor_entries, "  ", false, true) + "\n")
	file.close()
	var reopened_value: Variant = _parse_json_bytes(FileAccess.get_file_as_bytes(destination), "decor_edits.json")
	if _error.is_empty() and (not (reopened_value is Array) or (reopened_value as Array).size() != _decor_entries.size()):
		_fail("decor_edits.json 回读条数不符")
	return _error.is_empty()


func _cleanup_output(out: String, written: Array[String]) -> void:
	for path in written:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if DirAccess.dir_exists_absolute(out):
		DirAccess.remove_absolute(out)


func _verify_scene(path: String, expected: Dictionary) -> bool:
	var loaded := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
	if not (loaded is PackedScene):
		return _fail("输出场景回读失败: " + path)
	var root_node := (loaded as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	if root_node == null:
		return _fail("输出场景无法实例化: " + path)
	if not _same_data(_tree_snapshot(root_node), expected.get("tree")):
		root_node.free()
		return _fail("输出场景层级、owner 或 metadata 与源不一致: " + path)
	if not _same_data(_multi_fingerprints(root_node), expected.get("mm")):
		root_node.free()
		return _fail("输出场景 MultiMesh 缓冲或属性与预期不一致: " + path)
	var targets: Dictionary = expected.get("targets")
	for rel in targets:
		var node_value := root_node.get_node_or_null(NodePath(rel))
		if node_value == null or not (node_value is MultiMeshInstance3D):
			root_node.free()
			return _fail("输出场景缺少目标 MultiMesh: " + str(rel))
		var mm: MultiMesh = (node_value as MultiMeshInstance3D).multimesh
		var wanted: PackedFloat32Array = targets[rel]
		if mm == null or mm.buffer.size() != wanted.size():
			root_node.free()
			return _fail("输出目标 MultiMesh 缓冲长度不符: " + str(rel))
		var live := mm.buffer
		for index in wanted.size():
			if live[index] != wanted[index]:
				root_node.free()
				return _fail("输出目标 MultiMesh 数值不符: " + str(rel))
	root_node.free()
	return true


func _same_data(left: Variant, right: Variant) -> bool:
	return JSON.stringify(left, "", true, true) == JSON.stringify(right, "", true, true)


func _tree_snapshot(root: Node) -> Dictionary:
	var entries: Array = []
	_collect_nodes(root, ".", entries)
	var paths: Dictionary = {}
	for entry in entries:
		paths[entry[1]] = entry[0]
	var nodes: Dictionary = {}
	for entry in entries:
		var rel := str(entry[0])
		var node: Node = entry[1]
		var owner_node := node.get_owner()
		var owner_path := "<null>"
		if owner_node != null:
			owner_path = str(paths.get(owner_node, "<outside>"))
		var child_paths: Array[String] = []
		for child in node.get_children():
			child_paths.append(str(paths.get(child, "<unknown>")))
		var meta_values: Dictionary = {}
		var meta_names: Array[String] = []
		for meta_name in node.get_meta_list():
			meta_names.append(str(meta_name))
		meta_names.sort()
		for meta_name in meta_names:
			meta_values[meta_name] = _stable_value(node.get_meta(StringName(meta_name)))
		var script_id := "<null>"
		var script: Variant = node.get_script()
		if script is Script:
			var resource_path := (script as Script).resource_path
			script_id = str(resource_path.get_slice("::", 0)) if not resource_path.is_empty() else (script as Script).get_class()
		nodes[rel] = {
			"class": node.get_class(),
			"owner": owner_path,
			"script": script_id,
			"children": child_paths,
			"meta": meta_values,
		}
	return {"root": str(root.name), "nodes": nodes, "atlases": _atlas_hashes(root)}


func _atlas_hashes(root: Node) -> Dictionary:
	var hashes: Dictionary = {}
	if root.name != &"District":
		return hashes
	for part: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		var material := part.material_override as ShaderMaterial
		if not material or not material.shader or not material.shader.resource_path.ends_with("/town.gdshader"):
			continue
		for key in ["portraits", "shop", "market_ink", "lights"]:
			var atlas := material.get_shader_parameter(key) as PortableCompressedTexture2D
			if not atlas or atlas.get("_data").is_empty():
				_fail("街区压缩图集缺失: " + key)
				return {}
			hashes[key] = _sha256_bytes(atlas.get("_data"))
		break
	if hashes.size() != 4:
		_fail("街区缺少含四张图集的材质")
	return hashes


func _collect_nodes(node: Node, rel: String, entries: Array) -> void:
	entries.append([rel, node])
	for child in node.get_children():
		var child_name := str(child.name)
		var child_rel := child_name if rel == "." else rel + "/" + child_name
		_collect_nodes(child, child_rel, entries)


func _stable_value(value: Variant) -> String:
	if value == null:
		return "null"
	var value_type := typeof(value)
	if value_type == TYPE_DICTIONARY:
		var pairs: Array[String] = []
		var dictionary: Dictionary = value
		for key in dictionary.keys():
			pairs.append(_stable_value(key) + "=>" + _stable_value(dictionary[key]))
		pairs.sort()
		return "dictionary{" + ",".join(PackedStringArray(pairs)) + "}"
	if value_type == TYPE_ARRAY:
		var items: Array[String] = []
		for item in value:
			items.append(_stable_value(item))
		return "array[" + ",".join(PackedStringArray(items)) + "]"
	if value_type == TYPE_OBJECT:
		if not is_instance_valid(value):
			return "object:<invalid>"
		if value is Resource:
			var resource: Resource = value
			var resource_path := resource.resource_path
			var stable_path := str(resource_path) if resource_path.begins_with("res://") and not resource_path.contains("::") else "<embedded>"
			return "resource:%s:%s:%s" % [resource.get_class(), str(resource.resource_name), stable_path]
		return "object:" + str((value as Object).get_class())
	return "%d:%s" % [value_type, var_to_str(value)]


func _multi_fingerprints(root: Node) -> Dictionary:
	var result: Dictionary = {}
	_collect_multi(root, ".", result)
	return result


func _collect_multi(node: Node, rel: String, result: Dictionary) -> void:
	if node is MultiMeshInstance3D:
		result[rel] = _multi_fingerprint(node as MultiMeshInstance3D)
	for child in node.get_children():
		var child_name := str(child.name)
		var child_rel := child_name if rel == "." else rel + "/" + child_name
		_collect_multi(child, child_rel, result)


func _multi_fingerprint(node: MultiMeshInstance3D) -> String:
	var mm: MultiMesh = node.multimesh
	if mm == null:
		return "multimesh:null"
	var mesh_info := "mesh:null"
	if mm.mesh != null:
		mesh_info = "mesh:%s:%d" % [mm.mesh.get_class(), mm.mesh.get_surface_count()]
	var header := "%d|%d|%d|%d|%d|%s" % [
		mm.instance_count,
		int(mm.transform_format),
		1 if mm.use_colors else 0,
		1 if mm.use_custom_data else 0,
		mm.visible_instance_count,
		mesh_info,
	]
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK:
		return "hash-error"
	hash.update(header.to_utf8_buffer())
	hash.update(mm.buffer.to_byte_array())
	return header + "|" + hash.finish().hex_encode()
