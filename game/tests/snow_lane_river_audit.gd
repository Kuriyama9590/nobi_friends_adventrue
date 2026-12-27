extends SceneTree

const Cut := preload("res://snow_street/river_cut.gd")
const BAKE_JSON := "res://builds/verify/street-bake/scene.json"
const RIVER := AABB(Vector3(75.6, -3.1, -5.88), Vector3(15.2, 8.8, 3.76))


func _initialize() -> void:
	_run.call_deferred()


func box_aabb(row: Array) -> AABB:
	var pos := Vector3(float(row[1]), float(row[2]), float(row[3]))
	var basis := Basis(Vector3.UP, float(row[11])) * Basis(Vector3.RIGHT, float(row[12]))
	var half := Vector3(float(row[4]), float(row[5]), float(row[6])) * 0.5
	var aabb := AABB(pos, Vector3.ZERO)
	for cx in [-1.0, 1.0]:
		for cy in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				aabb = aabb.expand(pos + basis * (half * Vector3(cx, cy, cz)))
	return aabb


func source_path(label: String, row: Array) -> String:
	var path := label
	if label in ["Ground", "Horizon", "Neighbors", "House", "Market", "Garden", "Laneways", "Hall", "Music", "Shell", "Square", "Evening", "North"] \
			and Vector3(float(row[4]), float(row[5]), float(row[6])).length() < 20.0:
		path += "/C%d_%d" % [floori(float(row[1]) / 16.0), floori(float(row[3]) / 16.0)]
	return path + "/Batch%d" % int(row[0])


func replacement_aabb(values: PackedFloat32Array, offset: int) -> AABB:
	var center := Vector3(values[offset + 3], values[offset + 7], values[offset + 11])
	var half := Vector3.ZERO
	for axis in 3:
		half[axis] = (absf(values[offset + axis * 4]) + absf(values[offset + axis * 4 + 1]) + absf(values[offset + axis * 4 + 2])) * 0.5
	return AABB(center - half, half * 2.0)


func _run() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var bake: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BAKE_JSON))
	if bake == null or not bake.has("layers"):
		print("AUDIT_FAIL scene.json")
		quit(1)
		return
	var replaced := {}
	for batch: Array in Cut.CUT.get_meta("batches"):
		replaced[str(batch[0])] = batch[5]
	print("AUDIT_BEGIN intersects=", RIVER)
	for label: String in bake["layers"]:
		for row: Array in bake["layers"][label]:
			var box := box_aabb(row)
			if not box.intersects(RIVER):
				continue
			var path := source_path(label, row)
			print("RAW_PATH=", path, " replaced=", replaced.has(path), " pos=", box.position, " size=", box.size, " row=", row)
	for path: String in replaced:
		if not path.begins_with("Horizon/") and not path.begins_with("Ground/"):
			continue
		var values: PackedFloat32Array = replaced[path]
		for offset in range(0, values.size(), 16):
			var box := replacement_aabb(values, offset)
			if box.intersects(RIVER):
				print("CUT_PATH=", path, " offset=", offset, " pos=", box.position, " size=", box.size)
	print("AUDIT_END")
	quit()
