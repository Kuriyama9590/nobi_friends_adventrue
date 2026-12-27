extends SceneTree
## 比较已经打包的候选与给定基线。逐通道检查，含各组的原点、缩放和材质编码。
const PARTS := ["Ground", "Coping", "Stone", "Foundation"]
var checked := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func compare(source: Resource, candidate: Resource) -> void:
	if source == null or candidate == null:
		check(false, "资源读取失败")
		return
	var old: Dictionary = source.get_meta("batches", {})
	var fresh: Dictionary = candidate.get_meta("batches", {})
	check(source.get_meta("format", 0) == 3 and candidate.get_meta("format", 0) == 3, "格式")
	check(old.size() == 4 and fresh.size() == 4 and old.has_all(PARTS) and fresh.has_all(PARTS), "物件")
	if failures:
		return
	for name: String in PARTS:
		var a: ArrayMesh = old[name][0]
		var b: ArrayMesh = fresh[name][0]
		check(old[name][1] == fresh[name][1], name + " 实例数据")
		check(a.get_surface_count() == 1 and b.get_surface_count() == 1, name + " 面数")
		check(a.surface_get_format(0) == b.surface_get_format(0), name + " 布局")
		check(a.get("_surfaces") == b.get("_surfaces"), name + " 完整原始面缓冲")
		var before := a.surface_get_arrays(0)
		var after := b.surface_get_arrays(0)
		for channel in Mesh.ARRAY_MAX:
			check(before[channel] == after[channel], name + " 通道 %d" % channel)
		var v: PackedVector3Array = before[Mesh.ARRAY_VERTEX]
		var face: PackedInt32Array = before[Mesh.ARRAY_INDEX]
		print(name, " vertices=", v.size(), " triangles=", face.size() / 3)
		if before[Mesh.ARRAY_NORMAL] != after[Mesh.ARRAY_NORMAL]:
			var n: PackedVector3Array = before[Mesh.ARRAY_NORMAL]
			var m: PackedVector3Array = after[Mesh.ARRAY_NORMAL]
			var count := 0
			var delta := 0.0
			for i in n.size():
				if n[i] != m[i]:
					count += 1
					delta = maxf(delta, n[i].distance_to(m[i]))
			print("normal_diff=", count, " max=", delta)


func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify").replace("\\", "/").simplify_path().to_lower().trim_suffix("/")
	var user := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().to_lower()
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not user.begins_with(base + "/") or args.size() != 2:
		quit(2)
		return
	compare(ResourceLoader.load(args[0]), ResourceLoader.load(args[1]))
	print("RIVER_TERRAIN_VERIFY checks=", checked, " failed=", failures)
	quit(1 if failures else 0)
