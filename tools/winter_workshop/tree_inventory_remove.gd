extends RefCounted
## 纯数据过滤。调用方传入已经完成 river_cut 的原批次 CPU 缓冲，不读取或改动场景。
## 返回 path -> PackedFloat32Array。原缓冲完全移除时返回空数组。任何不符整份退回。
static func digest(raw: PackedByteArray) -> String:
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if not raw.is_empty() and hash.update(raw) != OK:
		return ""
	return hash.finish().hex_encode()


static func prepare(plan: Dictionary, bank: PackedByteArray, read_batch: Callable) -> Dictionary:
	if plan.get("version") != 1 or not plan.get("batches") is Array or plan["batches"].is_empty() \
			or plan.get("bytes_sha256") != digest(bank):
		return {"error": "差分版本或数据摘要不符"}
	var result: Dictionary = {}
	var cursor: int = 0
	for entry: Dictionary in plan["batches"]:
		var path: String = entry["path"]
		if path.is_empty() or path.begins_with("/") or path.contains("..") or result.has(path):
			return {"error": "路径重复或无效 " + path}
		var source: Variant = read_batch.call(path)
		var count: int = int(entry["count"])
		if not source is PackedByteArray or count <= 0 or source.size() != count * 64 \
				or digest(source) != entry["sha256"]:
			return {"error": "原批次不符 " + path}
		var indices: Array = entry["slots"]
		var offset: int = int(entry["bytes"][0])
		var length: int = int(entry["bytes"][1])
		if indices.is_empty() or offset != cursor or length < 0 or length != (count - indices.size()) * 64 \
				or offset + length > bank.size():
			return {"error": "差分长度不符 " + path}
		var filtered := PackedByteArray()
		var next: int = 0
		for index: Variant in indices:
			if not (index is int or index is float) or int(index) != index or index < next or index >= count:
				return {"error": "重复或越界槽号 " + path}
			var cut: int = int(index)
			if next < cut:
				filtered.append_array(source.slice(next * 64, cut * 64))
			next = cut + 1
		if next < count:
			filtered.append_array(source.slice(next * 64))
		if digest(filtered) != entry["after_sha256"] or filtered != bank.slice(offset, offset + length):
			return {"error": "非树实例发生变化 " + path}
		result[path] = filtered.to_float32_array()
		cursor += length
	if cursor != bank.size():
		return {"error": "多余数据"}
	return {"buffers": result, "occluder_rows": plan["occluder_rows"], "lamp_rows": plan["lamp_rows"]}
