extends SceneTree
## 用 street_parts.blend 的现有构件替换衣帽库里的同类旧网格。
## 在独立目录写候选，按需读取 wardrobe.blend 的位姿和物体色，保留关节和自有截面。
const Joinery = preload("res://snow_street/winter_joinery.gd")
const LOOKS := "res://art/creatures/winter_looks.res"
const LINK := &"winter_component"


func _initialize() -> void:
	var target := OS.get_environment("WINTER_WARDROBE_OUT").replace("\\", "/")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or target.is_empty() or not target.is_absolute_path() or not DirAccess.dir_exists_absolute(target):
		printerr("请用独立工作目录、无窗口和静音方式关联街坊衣帽。")
		quit(2)
		return
	var output := target.path_join("winter_looks.res")
	if FileAccess.file_exists(output):
		printerr("请给衣帽候选选一个新目录。")
		quit(2)
		return
	var source := ResourceLoader.load(LOOKS, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	if not source or source.get_meta("format", 0) != 2:
		printerr("缺少当前版本的街坊衣帽。")
		quit(1)
		return
	quit(_link(source, output))


func _link(source: Resource, output: String) -> int:
	var looks: Dictionary = source.get_meta("looks", {})
	if looks.is_empty():
		printerr("衣帽清单为空。")
		return 1
	var clothes := OS.get_environment("WINTER_CLOTHES").replace("\\", "/")
	if not clothes.is_empty() and not _dress(looks, clothes):
		printerr("人物、挂点、实例变换或配色异常，已拒收衣帽原件。")
		return 1
	var parts := {}
	var types := {}
	for slot in Joinery.MODULES.size():
		var label: String = Joinery.MODULES[slot]
		if not Joinery.SOURCE_TYPES.has(label):
			continue
		var mesh := Joinery.unit(label)
		var name := StringName("Joinery%d_0_0" % slot)
		# 保存为库内共享的独立子资源，避免外链另一个 .res 的内部编号。
		var unit := mesh.duplicate(false) as ArrayMesh
		unit.resource_scene_unique_id = "StreetPiece%d" % slot
		unit.set_meta(LINK, label)
		parts[name] = unit
		types[name] = Joinery.source_type(mesh)
	var bound := {}
	var total := 0
	for look: Dictionary in looks.values():
		for record: Array in look.parts:
			total += 1
			var name: StringName = record[1]
			var batch: MultiMesh = record[2]
			if not batch or not batch.mesh:
				printerr("衣帽缺少构件 ", name)
				return 1
			var original := batch.mesh
			if original.has_meta(LINK):
				if not parts.has(name) or original.get_meta(LINK) != parts[name].get_meta(LINK):
					printerr("衣帽部件编号发生变化 ", name)
					return 1
			elif not parts.has(name) or not original is PrimitiveMesh or original.get_class() != types[name]:
				continue
			batch.mesh = parts[name]
			bound[batch] = true
	if bound.is_empty():
		printerr("没有找到可复用的 Blender 构件。")
		return 1
	var error := ResourceSaver.save(source, output, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		printerr("候选写入失败 ", error_string(error))
		return 1
	var uid := ResourceLoader.get_resource_uid(LOOKS)
	if uid != ResourceUID.INVALID_ID and ResourceSaver.set_uid(output, uid) != OK:
		printerr("无法沿用衣帽库的原编号。")
		return 1
	print("WINTER_WARDROBE people=", looks.size(), " batches=", total, " linked=", bound.size())
	return 0


func _dress(looks: Dictionary, folder: String) -> bool:
	var index := folder.path_join("clothes.json")
	var buffer := folder.path_join("clothes.bin")
	if not folder.is_absolute_path() or not FileAccess.file_exists(index) or not FileAccess.file_exists(buffer):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(index))
	if not data is Dictionary or data.get("version") != 1 or not data.get("batches") is Array \
			or data.get("sha256") != FileAccess.get_sha256(buffer):
		return false
	var values := FileAccess.get_file_as_bytes(buffer).to_float32_array()
	var offset := 0
	var serial := 0
	var ids := looks.keys()
	ids.sort()
	for uid: int in ids:
		for part: Array in looks[uid].parts:
			var batch: MultiMesh = part[2]
			if serial >= data.batches.size() or not batch or not batch.use_custom_data or batch.use_colors:
				return false
			var row: Variant = data.batches[serial]
			if not row is Array or row.size() != 4 or row[0] != uid or row[1] != str(part[0]) \
					or row[2] != String(part[1]) or row[3] != batch.instance_count:
				printerr("衣帽记录和原关节不符 ", uid, " ", part[1])
				return false
			var count := batch.instance_count * 16
			var original := batch.buffer
			if offset + count > values.size() or original.size() != count or count == 0:
				return false
			var changed := values.slice(offset, offset + count)
			for i in range(0, count, 16):
				for j in 16:
					var value := changed[i + j]
					if not is_finite(value) or (j >= 12 and j < 15 and (value < 0. or value > 1.)):
						return false
				# 不改着色器标记。保留旧库左右手原本就有的镜像，但不接受翻面或压扁。
				var sign_before := _determinant(original, i)
				var sign_after := _determinant(changed, i)
				if changed[i + 15] != original[i + 15] or not is_finite(sign_after) \
						or sign_before * sign_after <= 0.:
					return false
			if changed != original:
				batch.buffer = changed
			offset += count
			serial += 1
	if serial != data.batches.size() or offset != values.size():
		return false
	print("WINTER_DRESS batches=", serial, " instances=", offset / 16)
	return true


func _determinant(block: PackedFloat32Array, i: int) -> float:
	return Basis(Vector3(block[i], block[i + 1], block[i + 2]),
			Vector3(block[i + 4], block[i + 5], block[i + 6]),
			Vector3(block[i + 8], block[i + 9], block[i + 10])).determinant()
