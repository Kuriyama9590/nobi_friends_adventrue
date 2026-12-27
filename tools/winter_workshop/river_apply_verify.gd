extends SceneTree
## 独立加载正式场景和装配包，仅在内存中验证差分，不启动游戏或读取存档。
const Cut = preload("res://snow_street/river_cut.gd")
const Scene = preload("res://snow_street/district.scn")
const Layout = preload("res://snow_street/winter_layout.res")
const Joinery = preload("res://snow_street/winter_joinery.gd")
const Booth = preload("res://snow_street/listening_booth.gd")
const YardStage = preload("res://snow_street/yard_stage.gd")
var cases: int = 0
var failures: int = 0


func check(label: String, ok: bool) -> void:
	cases += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func make_district() -> Node3D:
	var district := Scene.instantiate() as Node3D
	var joinery := Joinery.new(district)
	joinery.begin(district, ShaderMaterial.new(), true)
	joinery.meshes.append(Booth._cyl_mesh())
	var zones: Dictionary = Layout.get_meta("layers")
	for row: Array in zones[0]:
		joinery.groups[[district.get_node(row[0]), row[1], row[2]]] = row[3]
	joinery.finish()
	return district


func exercise(read_back: bool) -> void:
	var district := make_district()
	var rows: Array = Cut.CUT.get_meta("batches")
	var shapes: Dictionary = district.get_meta("occluders")
	var first := district.get_node(rows[0][0]) as MultiMeshInstance3D
	var original: MultiMesh = first.multimesh
	var last := district.get_node(rows.back()[0]) as MultiMeshInstance3D
	var count: int = last.multimesh.instance_count
	last.multimesh.visible_instance_count = count - 1
	var error: String = Cut._apply(district, read_back)
	check("错误头部整批拒绝", not error.is_empty() and first.multimesh == original \
			and district.get_meta("occluders") == shapes)
	last.multimesh.visible_instance_count = -1
	if read_back:
		var saved: PackedFloat32Array = last.multimesh.buffer
		var edited := saved.duplicate()
		edited[3] += 0.1
		last.multimesh.buffer = edited
		check("原缓冲变化整批拒绝", not Cut._apply(district, true).is_empty() and first.multimesh == original)
		last.multimesh.buffer = saved
	error = Cut._apply(district, true) if read_back else Cut.apply(district)
	check("应用 " + error, error.is_empty())
	if error.is_empty():
		for row: Array in rows:
			var path: NodePath = row[0]
			var batch := district.get_node_or_null(path) as MultiMeshInstance3D
			var values: PackedFloat32Array = row[5]
			if values.is_empty():
				check(str(path), batch == null)
			else:
				check(str(path), batch != null and batch.multimesh.instance_count == values.size() / 16 \
						and batch.multimesh.buffer == values)
		var meta: Dictionary = Cut.CUT.get_meta("scene_data")
		check("遮挡盒", district.get_meta("occluders")["street"] == meta["street"] \
				and shapes["street"].size() == meta["counts"].x)
		check("灯点", district.get_meta("bulbs") == meta["bulbs"] and district.get_meta("bulb_colors") == meta["colors"])
		check("保留重要对象", district.has_node("TramNorth") and district.has_node("House/Stones") \
				and district.has_node("Garden/Joinery0_0_-1"))
		check("拒绝重复应用", not Cut.apply(district).is_empty())
		var joinery := Joinery.new(district)
		joinery.begin(district, ShaderMaterial.new(), true)
		joinery.use("Garden")
		YardStage.snowbank(joinery)
		joinery.finish()
		var snow := district.get_node_or_null("Garden/Joinery2_0_0") as MultiMeshInstance3D
		check("原宅装饰批次", (district.get_node("House/Joinery2_0_0") as MultiMeshInstance3D).multimesh.instance_count == 18)
		var values: PackedFloat32Array = snow.multimesh.buffer if snow != null else PackedFloat32Array()
		check("新前院雪堆", snow != null and snow.multimesh.instance_count == 13 and values.size() == 208 and
				Vector3(values[195], values[199], values[203]).is_equal_approx(Vector3(8., .03, 16.5)))
	district.free()


func _initialize() -> void:
	exercise(false)
	exercise(true)
	print("river_apply_verify cases=", cases, " failures=", failures)
	quit(0 if failures == 0 else 1)
