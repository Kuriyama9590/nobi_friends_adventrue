extends SceneTree
## Bibi 18 版与圆颊、厚耳根试样（soft）精简形体回归；无头、不渲染、不发声、不读写存档。
## 契约：friends.gd.new() 挂树 set_process(false)+select_hero(2)；models[2] 为 Bibi，默认 18（bibi_new=true、bibi_soft=false）；set_bibi_soft(true/false) 切试样/回 18，bibi_soft 为布尔。
## 判据：与 18 网格比，UV.x<.1 且 y<0 的下颊最宽 x 收窄；x<0 白耳左冠与 x>22 杏耳右冠顶高度差缩小；UV.x>.8 垂耳最低点与尾巴不变；背面微转约 10° 时杏耳外缘 y35..60 无内凹缺口；斜前视 yaw -32.5°（头深 .84）右耳顶投影轮廓无局部弦下凹折角；回 18 原网与顶点还原。
## 运行：Godot --headless --audio-driver Dummy --path game --script res://tests/bibi_side.gd
const EPS := 1e-4
# 背面微转 10°：局部坐标绕 Y 转 PI-10°，相机看到左侧杏耳（x>0）与略偏左的尾巴。
const REAR_YAW := PI - deg_to_rad(10.0)
# 杏耳外缘弦内凹上限（局部坐标，0 即不比端点连线更凹）；修前导出为 1.708，修后为 0。
const NOTCH_Y0 := 35.0
const NOTCH_Y1 := 60.0
const NOTCH_MAX := 0.35
# 斜前视耳顶折角：yaw -32.5°、头深 .84，沿投影 x 取真实三角边截面顶端 y，量右耳顶局部弦下凹。
# 调整前的圆颊试样约 0.173，18 版约 0.159，调整后约 0.015。
const EAR_YAW := deg_to_rad(-32.5)
const EAR_DEPTH := preload("res://nobi_study/nobi.gd").HEAD_DEPTH
const EAR_X0 := 34.0
const EAR_X1 := 58.0
const EAR_REACH := 1.0
const EAR_STRIDE := 0.25
const EAR_DIP_MAX := 0.06
var checks := 0
var failed := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failed += 1; push_error(message)
func arr(mi: MeshInstance3D, key: int) -> Variant: return mi.mesh.surface_get_arrays(0)[key]
func span_x(v: PackedVector3Array, uv: PackedVector2Array) -> Vector2:
	var lo := INF
	var hi := -INF
	for i in v.size():
		if uv[i].x < .1 and v[i].y < 0.0: lo = minf(lo, v[i].x); hi = maxf(hi, v[i].x)
	return Vector2(lo, hi)
func top_y(v: PackedVector3Array, left: bool) -> float:
	var top := -INF
	for p in v:
		var hit: bool = p.x < 0.0 if left else p.x > 22.0
		if hit: top = maxf(top, p.y)
	return top
func ear_low(v: PackedVector3Array, uv: PackedVector2Array) -> float:
	var low := INF
	for i in v.size():
		if uv[i].x > .8: low = minf(low, v[i].y)
	return low
# 正面投影，沿脸侧到下巴的五个方向分别找左右轮廓的切线。
func corner(v: PackedVector3Array, side: float, uv := PackedVector2Array()) -> PackedFloat32Array:
	var offsets := PackedFloat32Array()
	for angle in [15, 30, 45, 60, 75]:
		var normal := Vector2(side, 0.0).rotated(-side * deg_to_rad(angle))
		var edge := -INF
		for i in v.size():
			if v[i].y >= 0.0 or (not uv.is_empty() and uv[i].x >= .1): continue
			edge = maxf(edge, normal.dot(Vector2(v[i].x, v[i].y)))
		offsets.append(edge)
	return offsets

func contour_error(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var total := 0.0
	for i in a.size(): total += absf(a[i] - b[i])
	return total / a.size()

# 背面微转正交投影：按高度 h 取真实三角边截面，返回杏耳一侧轮廓最外的投影 x（左为负）。
func rear_edge(v: PackedVector3Array, ids: PackedInt32Array, h: float) -> float:
	var c := cos(REAR_YAW)
	var s := sin(REAR_YAW)
	var edge := INF
	for k in range(0, ids.size(), 3):
		for j in 3:
			var pa := v[ids[k + j]]
			var pb := v[ids[k + (j + 1) % 3]]
			if is_equal_approx(pa.y, pb.y):
				if is_equal_approx(pa.y, h):
					edge = minf(edge, minf(pa.x * c + pa.z * s, pb.x * c + pb.z * s))
				continue
			if (pa.y - h) * (pb.y - h) >= 0.0: continue
			var t := (h - pa.y) / (pb.y - pa.y)
			edge = minf(edge, lerpf(pa.x, pb.x, t) * c + lerpf(pa.z, pb.z, t) * s)
	return edge

# 弦内凹：y0..y1 的杏耳外缘相对端点连线向内缩的最大值；0 表示不比弦更凹。
func rear_notch(v: PackedVector3Array, ids: PackedInt32Array) -> float:
	var a := rear_edge(v, ids, NOTCH_Y0)
	var b := rear_edge(v, ids, NOTCH_Y1)
	if not (is_finite(a) and is_finite(b)): return INF
	var depth := 0.0
	for h in range(int(NOTCH_Y0) + 1, int(NOTCH_Y1)):
		depth = maxf(depth, rear_edge(v, ids, float(h)) - lerpf(a, b, (h - NOTCH_Y0) / (NOTCH_Y1 - NOTCH_Y0)))
	return depth

# 斜前视投影 x 处，真实三角边截面的顶端 y。
func ear_top(v: PackedVector3Array, ids: PackedInt32Array, px: PackedFloat32Array, x: float) -> float:
	var top := -INF
	for k in range(0, ids.size(), 3):
		for j in 3:
			var ia := ids[k + j]
			var ib := ids[k + (j + 1) % 3]
			var xa := px[ia]
			var xb := px[ib]
			if is_equal_approx(xa, xb):
				if is_equal_approx(xa, x): top = maxf(top, maxf(v[ia].y, v[ib].y))
				continue
			if (xa - x) * (xb - x) > 0.0: continue
			top = maxf(top, lerpf(v[ia].y, v[ib].y, (x - xa) / (xb - xa)))
	return top

# 右耳顶 [EAR_X0, EAR_X1] 投影轮廓相对局部弦 (x±EAR_REACH) 的最大下凹；无有效截面返回 INF。
func ear_dip(v: PackedVector3Array, ids: PackedInt32Array) -> float:
	var c := cos(EAR_YAW)
	var s := sin(EAR_YAW) * EAR_DEPTH
	var px := PackedFloat32Array()
	px.resize(v.size())
	for i in v.size(): px[i] = c * v[i].x + s * v[i].z
	var ys := PackedFloat32Array()
	var x := EAR_X0
	while x <= EAR_X1 + EPS:
		ys.append(ear_top(v, ids, px, x))
		x += EAR_STRIDE
	var k := int(round(EAR_REACH / EAR_STRIDE))
	var depth := -INF
	for i in range(k, ys.size() - k):
		if is_finite(ys[i]) and is_finite(ys[i - k]) and is_finite(ys[i + k]):
			depth = maxf(depth, 0.5 * (ys[i - k] + ys[i + k]) - ys[i])
	return maxf(depth, 0.0) if is_finite(depth) else INF

func run() -> void:
	var group := preload("res://nobi_study/friends.gd").new()
	root.add_child(group)
	group.set_process(false)
	await process_frame
	group.select_hero(2)
	check(int(group.selected) == 2, "select_hero(2) 后 selected 应为 2，实际 %d" % int(group.selected))
	check(group.has_method("set_bibi_soft") and group.get("bibi_soft") is bool, "缺少 set_bibi_soft 或布尔成员 bibi_soft")
	if failed > 0: group.free(); quit(1); return
	check(bool(group.bibi_new) and not bool(group.bibi_soft), "默认应为 18 版且 bibi_soft=false")
	check(str(group.models[2].get("hero")) == "Bibi", "models[2] 应为 Bibi")
	var bibi: Node3D = group.models[2]
	var skull := bibi.parts.head.get_child(0) as MeshInstance3D
	if skull == null or not (skull.mesh is ArrayMesh):
		check(false, "Bibi parts.head 子节点应为带 ArrayMesh 的头网实例")
		group.free(); quit(1); return
	var v18: PackedVector3Array = arr(skull, Mesh.ARRAY_VERTEX)
	var uv18: PackedVector2Array = arr(skull, Mesh.ARRAY_TEX_UV)
	var ids: PackedInt32Array = arr(skull, Mesh.ARRAY_INDEX)
	var rid18 := skull.mesh.get_rid()
	var tail := bibi.parts.tail.get_child(0) as MeshInstance3D
	var tail_rid := tail.mesh.get_rid(); var tail_xf := tail.transform; var tail_scale := tail.scale
	group.set_bibi_soft(true)
	check(bool(group.bibi_new) and bool(group.bibi_soft), "set_bibi_soft(true) 后 bibi_new 与 bibi_soft 应均为 true")
	check(skull.mesh.get_rid() != rid18, "试样应换成新的头网")
	var vs: PackedVector3Array = arr(skull, Mesh.ARRAY_VERTEX)
	var uvs: PackedVector2Array = arr(skull, Mesh.ARRAY_TEX_UV)
	var finite := true
	for p in vs:
		if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)): finite = false
	check(finite and vs.size() == v18.size() and uvs == uv18, "试样顶点应有限，数量与 UV 与 18 版一致")
	var nobi: PackedVector3Array = arr(group.models[0].parts.head.get_child(0), Mesh.ARRAY_VERTEX)
	for side in [-1.0, 1.0]:
		var ref := corner(nobi, side)
		var old_error := contour_error(ref, corner(v18, side, uv18))
		var new_error := contour_error(ref, corner(vs, side, uvs))
		print("正面脸角方向 %d 与 Nobi 轮廓平均偏差 %.3f→%.3f" % [side, old_error, new_error])
		check(new_error < old_error, "左右脸角都应更接近 Nobi 的正面弧线")
	var depth_change := 0.0
	var root_gain := 0.0
	var root_count := 0
	for i in mini(v18.size(), vs.size()):
		if uv18[i].x < .1 and v18[i].y < 0.0:
			depth_change = maxf(depth_change, absf(vs[i].z - v18[i].z))
		if v18[i].y > 45.0 and absf(v18[i].x - 45.0) < 15.0 and absf(v18[i].z) > 22.0:
			root_gain += absf(vs[i].z) - absf(v18[i].z)
			root_count += 1
	check(depth_change < EPS, "下颊各点的前后深度应与 18 版一致")
	check(root_count > 0 and root_gain > root_count * EPS, "杏色垂耳根部平均厚度应增加")
	var s18 := span_x(v18, uv18); var ss := span_x(vs, uvs)
	var w18 := s18.y - s18.x; var ws := ss.y - ss.x
	check(is_finite(ss.x) and is_finite(ss.y) and ws < w18 - EPS, "最宽下颊 x 方向应比 18 版收窄：%.3f→%.3f" % [w18, ws])
	var l18 := top_y(v18, true); var r18 := top_y(v18, false)
	var ls := top_y(vs, true); var rs := top_y(vs, false)
	var d18 := absf(l18 - r18); var ds := absf(ls - rs)
	check(is_finite(ls) and is_finite(rs) and ds < d18 - EPS, "白耳左冠与杏耳右冠顶高度差应缩小：%.3f→%.3f" % [d18, ds])
	var e18 := ear_low(v18, uv18); var es := ear_low(vs, uvs)
	check(is_finite(es) and absf(es - e18) <= EPS, "垂耳（UV.x>.8）最低点应不变：%.3f→%.3f" % [e18, es])
	var n18 := rear_notch(v18, ids); var ns := rear_notch(vs, ids)
	check(is_finite(ns) and ns <= NOTCH_MAX, "背面微转约 10° 的杏耳外缘 y%.0f..%.0f 弦内凹应 ≤ %.2f（18 版 %.3f），实际 %.3f" % [NOTCH_Y0, NOTCH_Y1, NOTCH_MAX, n18, ns])
	var fold18 := ear_dip(v18, ids); var folds := ear_dip(vs, ids)
	check(is_finite(folds) and folds <= EAR_DIP_MAX, "斜前视 -32.5° 右耳顶投影轮廓局部弦下凹应 ≤ %.2f（18 版 %.3f），实际 %.3f" % [EAR_DIP_MAX, fold18, folds])
	check(tail.mesh.get_rid() == tail_rid and tail.transform.is_equal_approx(tail_xf) and tail.scale.is_equal_approx(tail_scale), "尾巴网格与变换应不变")
	group.set_bibi_soft(false)
	check(bool(group.bibi_new) and not bool(group.bibi_soft), "set_bibi_soft(false) 后应回 18 版且 bibi_soft=false")
	check(skull.mesh.get_rid() == rid18 and arr(skull, Mesh.ARRAY_VERTEX) == v18 and arr(skull, Mesh.ARRAY_TEX_UV) == uv18, "回 18 版应还原原头网与顶点/UV")
	print("Bibi soft: 下颊最宽 %.2f→%.2f；左/右耳冠顶 %.2f/%.2f→%.2f/%.2f，差 %.2f→%.2f；垂耳最低 %.3f→%.3f；背面10°杏耳弦内凹 18=%.3f soft=%.3f（阈值 %.2f）；斜前视-32.5°右耳顶弦下凹 18=%.3f soft=%.3f（阈值 %.2f）；%d checks, %d failed" % [w18, ws, l18, r18, ls, rs, d18, ds, e18, es, n18, ns, NOTCH_MAX, fold18, folds, EAR_DIP_MAX, checks, failed])
	group.free()
	quit(1 if failed > 0 else 0)
