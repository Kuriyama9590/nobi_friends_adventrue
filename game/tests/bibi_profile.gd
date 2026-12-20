extends SceneTree
## Bibi 耳瓣高度切面专项回归：静态 14 版放样基准对照当前 bibi_head.res 网格。
## 不读取归档脚本、不渲染、不读写存档；只报告逐点差与最大偏差，不设审美通过阈值。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/bibi_profile.gd

const HEAD_RES := "res://nobi_study/bibi_head.res"
const Z_SCALE := 0.84
const EAR_U_MIN := 0.5
const HEIGHTS := [3.0, 8.0, 17.0, 29.0, 43.0, 56.0, 68.0, 78.0]

# 14 版耳瓣放样数据（来自 builds/verify/nobi/review14/nobi_study/shapes.gd 的 flop()，静态抄录）。
const BASELINE_AXIS := [
	Vector3(68.0, 1.0, 81.0),
	Vector3(68.0, 3.0, 81.0),
	Vector3(67.5, 8.0, 81.0),
	Vector3(66.0, 17.0, 80.0),
	Vector3(64.5, 29.0, 75.0),
	Vector3(62.5, 43.0, 65.0),
	Vector3(58.0, 56.0, 52.0),
	Vector3(52.0, 68.0, 37.0),
	Vector3(48.0, 78.0, 25.0),
	Vector3(47.0, 84.0, 16.0),
	Vector3(47.0, 86.0, 11.0),
]
const BASELINE_RADII := [
	Vector2.ZERO,
	Vector2(12.0, 9.0),
	Vector2(22.0, 16.0),
	Vector2(30.0, 22.0),
	Vector2(34.0, 26.0),
	Vector2(37.0, 32.0),
	Vector2(41.0, 37.0),
	Vector2(40.0, 38.0),
	Vector2(30.0, 30.0),
	Vector2(16.0, 19.0),
	Vector2.ZERO,
]
const BASELINE_YAW := 0.56
const BASELINE_YAW_Y0 := 28.0
const BASELINE_YAW_Y1 := 82.0

func _initialize() -> void:
	run.call_deferred()

func _baseline_front_z(height: float) -> float:
	var index := -1
	for i in BASELINE_AXIS.size():
		if is_equal_approx((BASELINE_AXIS[i] as Vector3).y, height):
			index = i
			break
	if index < 0:
		return NAN
	var p: Vector3 = BASELINE_AXIS[index]
	var r: Vector2 = BASELINE_RADII[index]
	var yaw := BASELINE_YAW * (1.0 - smoothstep(BASELINE_YAW_Y0, BASELINE_YAW_Y1, p.y))
	# 椭圆截面绕 Y 旋转后的 Z 方向支撑半径。
	var support := sqrt(pow(sin(yaw) * r.x, 2.0) + pow(cos(yaw) * r.y, 2.0))
	return p.z + support

func _mesh_front_z(verts: PackedVector3Array, uvs: PackedVector2Array, ids: PackedInt32Array, height: float) -> float:
	var hi := -INF
	var tri_count := ids.size() / 3
	for t in tri_count:
		var tri := [ids[t * 3], ids[t * 3 + 1], ids[t * 3 + 2]]
		for j in 3:
			var ia: int = tri[j]
			var ib: int = tri[(j + 1) % 3]
			if uvs[ia].x <= EAR_U_MIN or uvs[ib].x <= EAR_U_MIN:
				continue
			var pa := verts[ia]
			var pb := verts[ib]
			if (pa.y < height and pb.y < height) or (pa.y > height and pb.y > height):
				continue
			if is_equal_approx(pa.y, pb.y):
				if is_equal_approx(pa.y, height):
					hi = maxf(hi, maxf(pa.z, pb.z))
				continue
			var k := clampf((height - pa.y) / (pb.y - pa.y), 0.0, 1.0)
			hi = maxf(hi, lerpf(pa.z, pb.z, k))
	return hi

func run() -> void:
	if not ResourceLoader.exists(HEAD_RES):
		push_error("缺少头部网格：%s" % HEAD_RES)
		quit(1)
		return
	var mesh := load(HEAD_RES) as Mesh
	if mesh == null or mesh.get_surface_count() < 1:
		push_error("头部网格无法读取或缺少表面：%s" % HEAD_RES)
		quit(1)
		return
	var data := mesh.surface_get_arrays(0)
	var verts_var: Variant = data[Mesh.ARRAY_VERTEX]
	var uvs_var: Variant = data[Mesh.ARRAY_TEX_UV]
	var ids_var: Variant = data[Mesh.ARRAY_INDEX]
	if not (verts_var is PackedVector3Array) or not (uvs_var is PackedVector2Array) or not (ids_var is PackedInt32Array):
		push_error("头部网格缺少顶点、UV 或索引数组")
		quit(1)
		return
	var verts: PackedVector3Array = verts_var
	var uvs: PackedVector2Array = uvs_var
	var ids: PackedInt32Array = ids_var
	if verts.is_empty() or verts.size() != uvs.size() or ids.is_empty() or ids.size() % 3 != 0:
		push_error("头部网格数据规模无效：verts=%d uvs=%d indices=%d" % [verts.size(), uvs.size(), ids.size()])
		quit(1)
		return
	var bad_index := 0
	var nonfinite := 0
	for i in verts.size():
		if not (is_finite(verts[i].x) and is_finite(verts[i].y) and is_finite(verts[i].z) and is_finite(uvs[i].x) and is_finite(uvs[i].y)):
			nonfinite += 1
	for id in ids:
		if id < 0 or id >= verts.size():
			bad_index += 1
	if nonfinite > 0 or bad_index > 0:
		push_error("头部网格数据无效：非有限=%d 越界索引=%d" % [nonfinite, bad_index])
		quit(1)
		return
	print("Bibi 耳瓣高度切面（14 版几何基准 vs 当前网格 U>%.1f，两侧 Z 均乘 %.2f）" % [EAR_U_MIN, Z_SCALE])
	var failed := false
	var max_abs := 0.0
	var max_y := 0.0
	for height: float in HEIGHTS:
		var base_raw := _baseline_front_z(height)
		var mesh_raw := _mesh_front_z(verts, uvs, ids, height)
		if not is_finite(base_raw) or not is_finite(mesh_raw):
			push_error("y=%.1f 缺少基准或耳瓣切面：base=%s mesh=%s" % [height, str(base_raw), str(mesh_raw)])
			failed = true
			continue
		var base_z := base_raw * Z_SCALE
		var mesh_z := mesh_raw * Z_SCALE
		var diff := mesh_z - base_z
		var abs_diff := absf(diff)
		if abs_diff > max_abs:
			max_abs = abs_diff
			max_y = height
		print("  y=%4.0f  14版=%8.3f  网格=%8.3f  差(网格-14版)=%+8.3f  偏差=%7.3f" % [height, base_z, mesh_z, diff, abs_diff])
	if failed:
		quit(1)
		return
	print("最大偏差=%.3f（y=%.0f）；仅报告，不设审美阈值" % [max_abs, max_y])
	quit(0)
