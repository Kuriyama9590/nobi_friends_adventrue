extends SceneTree
# 五版山镇穿模独立定位（只读场景）：真实植被三角 × 固定物三角的精确交叉。
# 依据 AGENTS.md 验证规范，后台无窗无声；不改生产代码，只写本脚本与 clip_audit 输出。
# 输出 JSON + Markdown 到 game/builds/verify/clip_audit/，全流程固定种子，同参复测可直接对比。
#
# 用法：
#   Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path game --script res://tests/hills_clipping.gd
#   可选参数（放在 -- 之后）：
#     --region=x,z,r   只统计方形内命中（复测提速）
#     --min-poke=米    只保留露出/陷入不低于该值的簇
#     --tag=名字       输出文件名后缀，如 --tag=baseline
#
# 类别判定按材质着色器：plants/meadow=植被，finish/paint=固定物；
# 树冠(canopy)、麦浪(wheat)、地形(terrain)、水面(basin/wheel_wake)、动物(fleece/自定义) 不在本次范围。
# 检测基于静止姿态；plants/meadow 顶点着色器有风摆（UV.x 幅度约 0.07~0.13m），擦边级命中需结合风摆复核。

const OUT_DIR := "res://builds/verify/clip_audit"
const VEG_SHADERS: Array[String] = ["res://mill_hills/plants.gdshader", "res://mill_hills/meadow.gdshader"]
const FIX_SHADERS: Array[String] = ["res://mill_3d/finish.gdshader", "res://mill_hills/paint.gdshader"]
const CELL := 2.0 # 固定物三角的空间格边长（米）
const EPS := 1e-4 # 交叉判定与贴面容差（米）：恰好贴面不算交叉
const TOP_LIMIT := 3.3 # 只收固定物中低于此高度的三角（最高藤花以下）
const SPLIT_RADIUS := 2.3 # Square 批里坐凳/邮筒的划分半径（米）
const BENCH_CENTERS: Array[Vector2] = [Vector2(120, 109), Vector2(136, 109), Vector2(120, 117), Vector2(136, 117), Vector2(122, 110)]
# 关键分区（图纸坐标，米）。钓鱼台/水闸尺寸来自 terrain.gd，外扩约 3m 便于归簇。
const ZONES := {
	"钓鱼台": Rect2(171, 106, 10, 10),
	"水闸": Rect2(88, 148, 11, 11),
	"冰市": Rect2(209, 121, 38, 31),
	"南廊桥": Rect2(120, 154, 26, 6),
	"柳堤码头": Rect2(165, 124, 18, 20),
}
const FIX_HINTS := { # 报告里的修复参考：固定物名前缀 → 建议留白
	"SluiceAndPier": "平台/水闸周边 0.8m 内沿岸留白（outdoors.gd _shoreline 生成 q 处加范围跳过）",
	"OldBoat": "船体两舷 0.5m 内沿岸留白",
	"CargoBoat": "货船两舷 0.5m 内沿岸留白",
	"Quay": "码头构件周边 0.5m 留白（WillowQuay/QuayShed/QuayHoist/QuaySeat/QuayLamp）",
	"Fair_": "摊位周边 0.5m 留白（冰市 9 摊：Fair_14/15/16_柜台·手车·北架）",
	"StoneSteps": "台阶带内不播草（terrain._sow 按 STAIRS 跳过）",
	"Lot_": "墙根和窗下草丛回退（terrain._sow 的 plant_space 可统一收口）",
	"@": "桥栏/街道小件周边 0.5m 留白（桥栏由 town.gd _rail 逐段烘焙，节点无名）",
}

var region := Rect2()
var min_poke := 0.0
var tag := ""
var probe := Vector3.ZERO # --probe=x,z,r：诊断单区（掩码图+数量+最小间隙），不跑全镇
var town # 保持无类型，与 hills_clearance 相同，便于访问 town._surface 等内部数据
var fix_faces := PackedVector3Array() # 世界坐标三角汤，3 点一三角形
var fix_owner := PackedInt32Array() # 每三角所属固定物节点序号
var fix_nodes: Array[Dictionary] = [] # {label, faces_kept, faces_all}
var grid := {} # Vector2i(x,z) -> PackedInt32Array（固定物三角下标）
var veg_nodes: Array[Dictionary] = []
var meadow_bad_roots: Array[String] = []
var big_dropped := 0
var debug := false
var hits: Array[Dictionary] = [] # 每次精确交叉: {fix, veg, mid, coplanar}
var clusters: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _args() -> bool:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() != 2:
			continue
		match kv[0]:
			"--region":
				var v := kv[1].split(",")
				if v.size() != 3:
					print("BADARG --region=x,z,r")
					return false
				region = Rect2(float(v[0]), float(v[1]), 0, 0).grow(float(v[2]))
			"--min-poke":
				min_poke = maxf(0., kv[1].to_float())
			"--tag":
				tag = kv[1].validate_filename()
			"--debug":
				debug = kv[1] != "0"
			"--probe":
				var pv := kv[1].split(",")
				if pv.size() != 3:
					print("BADARG --probe=x,z,r")
					return false
				probe = Vector3(float(pv[0]), float(pv[1]), float(pv[2]))
	return true

func _run() -> void:
	if not _args():
		quit(2)
		return
	if not ResourceLoader.exists("res://mill_hills/hills.tscn"):
		print("缺少 res://mill_hills/hills.tscn")
		quit(2)
		return
	town = load("res://mill_hills/hills.tscn").instantiate()
	# 入场前挂审计标记：terrain._sow 据此把草丛真实矩阵备份进 patch meta（无头读回会退化成同一中心）。
	town.set_meta("audit_grass", true)
	root.add_child(town)
	await process_frame
	await process_frame
	_collect(town)
	if veg_nodes.is_empty() or fix_nodes.is_empty() or town.get("houses") == null or town.houses.size() != 81:
		push_error("场景或检测数据不全，无法判断交叉")
		quit(2)
		return
	if probe.z > 0.:
		_run_probe()
		town.queue_free()
		quit(0)
		return
	_scan_mesh_veg()
	_scan_meadow()
	var report := _report()
	town.queue_free()
	_finish_report(report)

# ---------- 场景收集 ----------

func _shader_path(node: GeometryInstance3D) -> String:
	var mat: Material = node.material_override
	if mat is ShaderMaterial and mat.shader != null:
		return mat.shader.resource_path
	return ""

func _label(node: Node3D) -> String:
	var parent := node.get_parent()
	var prefix := "" if parent == null or parent == town else String(parent.name) + "/"
	return prefix + String(node.name)

func _collect(node: Node) -> void:
	for child in node.get_children():
		_collect(child)
	if node is MultiMeshInstance3D:
		if _shader_path(node) == "res://mill_hills/meadow.gdshader":
			veg_nodes.append({"label": _label(node), "kind": "multi", "node": node, "faces": 0, "shader": "meadow"})
		return
	if not (node is MeshInstance3D):
		return
	var mi := node as MeshInstance3D
	if mi.mesh == null:
		return
	var path := _shader_path(mi)
	if path in VEG_SHADERS:
		_add_veg(mi, path)
	elif path in FIX_SHADERS:
		_add_fixture(mi)
	# 其余（树冠/麦浪/地形/水面/动物/自定义着色器）不在本次范围。

func _add_veg(mi: MeshInstance3D, path: String) -> void:
	var label := _label(mi)
	if label == "Square":
		_split_square(mi) # Square 批混有坐凳/邮筒（与花坛同批），按位置拆成两个伪节点。
		return
	veg_nodes.append({"label": label, "kind": "mesh", "node": mi, "faces": mi.mesh.get_faces().size() / 3, "shader": path.get_file()})

func _split_square(mi: MeshInstance3D) -> void:
	var src := mi.mesh.get_faces()
	var t := mi.global_transform
	var flowers := PackedVector3Array()
	var props := PackedVector3Array()
	for i in range(0, src.size(), 3):
		var a: Vector3 = t * src[i]
		var b: Vector3 = t * src[i + 1]
		var c: Vector3 = t * src[i + 2]
		var mid := (a + b + c) / 3.
		var near_post := mid.y < 1.7
		if near_post:
			near_post = false
			for bench in BENCH_CENTERS:
				if Vector2(mid.x, mid.z).distance_to(bench) <= SPLIT_RADIUS:
					near_post = true
					break
		var bag := props if near_post else flowers
		bag.append_array([a, b, c])
	veg_nodes.append({"label": "Square/花坛", "kind": "raw", "faces": flowers.size() / 3, "raw": flowers, "shader": "plants"})
	veg_nodes.append({"label": "Square/坐凳邮筒", "kind": "raw", "faces": props.size() / 3, "raw": props, "shader": "plants(坐凳侧)"})

func _add_fixture(mi: MeshInstance3D) -> void:
	var idx := fix_nodes.size()
	fix_nodes.append({"label": _label(mi), "faces_kept": 0, "faces_all": 0})
	var src := mi.mesh.get_faces()
	var t := mi.global_transform
	var kept := 0
	for i in range(0, src.size(), 3):
		var a: Vector3 = t * src[i]
		var b: Vector3 = t * src[i + 1]
		var c: Vector3 = t * src[i + 2]
		# 按局部地高筛：全镇高差大，绝对高度会把坡上建筑的墙脚漏掉。
		var bottom := minf(a.y, minf(b.y, c.y))
		var mid := (a + b + c) / 3.
		if bottom > float(town.ground_y(Vector2(mid.x, mid.z))) + TOP_LIMIT:
			continue # 整个面都高出植被，保留从地面贯穿到屋顶的长墙
		# 只滤单个大三角（远景坡面 42m 级），保留跨全镇的合并批（钓鱼台+水闸同批）。
		if a.distance_to(b) > 25. or b.distance_to(c) > 25. or c.distance_to(a) > 25.:
			big_dropped += 1
			continue
		kept += 1
		var base := fix_faces.size()
		fix_faces.append_array([a, b, c])
		fix_owner.append(idx)
		fix_owner.append(idx)
		fix_owner.append(idx)
		_insert_grid(base, a, b, c)
	fix_nodes[idx].faces_kept = kept
	fix_nodes[idx].faces_all = src.size() / 3

func _insert_grid(base: int, a: Vector3, b: Vector3, c: Vector3) -> void:
	var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
	var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
	var x0 := floori(lo.x / CELL)
	var x1 := floori(hi.x / CELL)
	var z0 := floori(lo.y / CELL)
	var z1 := floori(hi.y / CELL)
	if (x1 - x0 + 1) * (z1 - z0 + 1) > 64: # 超大面只记中心格，避免大三角撑爆格子
		x0 = floori((lo.x + hi.x) * .5 / CELL)
		x1 = x0
		z0 = floori((lo.y + hi.y) * .5 / CELL)
		z1 = z0
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			var key := Vector2i(cx, cz)
			var bag: PackedInt32Array = grid.get(key, PackedInt32Array())
			bag.append(base)
			grid[key] = bag # PackedArray 写回，避免容器内副本失效

# ---------- 交叉检测 ----------

func _scan_mesh_veg() -> void:
	for v in veg_nodes:
		if v.kind != "mesh" and v.kind != "raw":
			continue
		var arr: PackedVector3Array = v.raw if v.kind == "raw" else _world_faces(v.node)
		for i in range(0, arr.size(), 3):
			_test_tri([arr[i], arr[i + 1], arr[i + 2]], v.label)

# --probe 诊断：单区掩码图（水线/栈道/路面在哪）、植被与固定物数量、最小间隙。用于核对零命中是否为真。
func _run_probe() -> void:
	var r := int(probe.z)
	print("=== probe (%.1f, %.1f) r=%d | .草 r路 w栈道 ~水 ?其他 ===" % [probe.x, probe.y, r])
	for gz in range(-r, r + 1):
		var line := "%5.0f " % (probe.y + gz)
		for gx in range(-r, r + 1):
			var at := Vector2(probe.x + gx, probe.y + gz)
			if at.x < 0. or at.y < 0. or at.x >= town.width or at.y >= town.depth:
				line += " "
				continue
			var v: int = town._surface[town._surface_index(at)]
			line += "." if v < 25 else ("r" if v == 50 else ("w" if v == 100 else ("~" if v == 150 else "?")))
		print(line)
	print("x 从 %5.0f 到 %5.0f" % [probe.x - r, probe.x + r])
	var rect := Rect2(probe.x - r, probe.y - r, r * 2., r * 2.)
	var veg_hit: Dictionary = {}
	for v in veg_nodes:
		var n := _veg_in_rect(v, rect)
		if n > 0:
			veg_hit[v.label] = n
	print("区域内植被: ")
	for k in veg_hit:
		print("  %s × %d" % [k, veg_hit[k]])
	var fix_hit: Dictionary = {}
	for f in _fix_in_rect(rect):
		var owner: int = fix_owner[f]
		fix_hit[owner] = fix_hit.get(owner, 0) + 1
	print("区域内固定物: ")
	for k in fix_hit:
		print("  %s × %d 面" % [fix_nodes[k].label, fix_hit[k]])
	# 最小间隙：区域内植被三角 × 附近固定物三角，双向点面距近似。
	var best: Array[Dictionary] = []
	for v in veg_nodes:
		_probe_gap(v, rect, best)
	best.sort_custom(func(a, b): return a.dist < b.dist)
	print("最小间隙（静止姿态）: ")
	if best.is_empty():
		print("  区域内无植被或无固定物")
	for i in mini(8, best.size()):
		var b: Dictionary = best[i]
		print("  %.3fm veg(%s) @%s × fix(%s) @%s" % [b.dist, b.veg, str(b.vp), b.fix, str(b.fp)])

func _veg_in_rect(v: Dictionary, rect: Rect2) -> int:
	var n := 0
	if v.kind == "multi":
		var mmi: MultiMeshInstance3D = v.node
		var roots: Variant = mmi.get_meta("roots", null)
		if roots is Array:
			var pt := mmi.global_transform
			for inst_local in roots:
				var o: Vector3 = (pt * inst_local).origin
				if rect.has_point(Vector2(o.x, o.z)):
					n += 1
		return n
	var arr: PackedVector3Array = v.raw if v.kind == "raw" else _world_faces(v.node)
	for i in range(0, arr.size(), 3):
		var mid := (arr[i] + arr[i + 1] + arr[i + 2]) / 3.
		if rect.has_point(Vector2(mid.x, mid.z)):
			n += 1
	return n

func _fix_in_rect(rect: Rect2) -> Array:
	var out := []
	var seen := {}
	for f in _candidates(Vector3(rect.position.x, -1e6, rect.position.y), Vector3(rect.end.x, 1e6, rect.end.y)):
		var box := _tri_box(f)
		var mid := (box.position + box.end) * .5
		if rect.has_point(Vector2(mid.x, mid.z)):
			out.append(f)
	return out

func _probe_gap(v: Dictionary, rect: Rect2, best: Array[Dictionary]) -> void:
	if v.kind != "mesh" and v.kind != "raw":
		return
	var arr: PackedVector3Array = v.raw if v.kind == "raw" else _world_faces(v.node)
	for i in range(0, arr.size(), 3):
		var tri := [arr[i], arr[i + 1], arr[i + 2]]
		var mid := (arr[i] + arr[i + 1] + arr[i + 2]) / 3.
		if not rect.has_point(Vector2(mid.x, mid.z)):
			continue
		var lo: Vector3 = mid - Vector3.ONE * 1.2
		var hi: Vector3 = mid + Vector3.ONE * 1.2
		for f in _candidates(lo, hi):
			var ft := [fix_faces[f], fix_faces[f + 1], fix_faces[f + 2]]
			var d := 1e9
			var vp: Vector3 = mid
			var fp: Vector3 = mid
			for j in 3:
				var dj := _point_tri(tri[j], ft)
				if dj < d:
					d = dj
					vp = tri[j]
					fp = _closest_on_tri(tri[j], ft)
			for j in 3:
				var dj := _point_tri(ft[j], tri)
				if dj < d:
					d = dj
					vp = _closest_on_tri(ft[j], tri)
					fp = ft[j]
			if d < 2.:
				best.append({"dist": d, "veg": v.label, "vp": Vector2(snappedf(vp.x, .01), snappedf(vp.z, .01)), "fix": fix_nodes[fix_owner[f]].label, "fp": Vector2(snappedf(fp.x, .01), snappedf(fp.z, .01))})

func _closest_on_tri(p: Vector3, t: Array) -> Vector3:
	# 点到三角的最近点：先投影，出界就取最近边上的点。
	var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0])
	var ln := n.length()
	if ln < 1e-12:
		return t[0]
	var d: float = n.dot(p - t[0]) / ln
	var proj: Vector3 = p - n * (d / ln)
	var axis := 0
	if absf(n.y) >= absf(n.x) and absf(n.y) >= absf(n.z):
		axis = 1
	elif absf(n.z) >= absf(n.x):
		axis = 2
	var poly := PackedVector2Array()
	for v in t:
		if axis == 1:
			poly.append(Vector2(v.x, v.z))
		elif axis == 2:
			poly.append(Vector2(v.x, v.y))
		else:
			poly.append(Vector2(v.y, v.z))
	var q: Vector2
	if axis == 1:
		q = Vector2(proj.x, proj.z)
	elif axis == 2:
		q = Vector2(proj.x, proj.y)
	else:
		q = Vector2(proj.y, proj.z)
	if Geometry2D.is_point_in_polygon(q, poly):
		return proj
	var best_p := Vector3.ZERO
	var best_d := 1e9
	for j in 3:
		var a: Vector3 = t[j]
		var b: Vector3 = t[(j + 1) % 3]
		var ab := b - a
		var tt := 0. if ab.length_squared() < 1e-14 else clampf((p - a).dot(ab) / ab.length_squared(), 0., 1.)
		var cand := a + ab * tt
		var dd := p.distance_to(cand)
		if dd < best_d:
			best_d = dd
			best_p = cand
	return best_p

func _world_faces(mi: MeshInstance3D) -> PackedVector3Array:
	var src := mi.mesh.get_faces()
	var t := mi.global_transform
	var arr := PackedVector3Array()
	arr.resize(src.size())
	for i in src.size():
		arr[i] = t * src[i]
	return arr

func _scan_meadow() -> void:
	for v in veg_nodes:
		if v.kind != "multi":
			continue
		var mmi: MultiMeshInstance3D = v.node
		var mm := mmi.multimesh
		if mm == null or mm.instance_count == 0:
			continue
		var mesh := mm.mesh
		var src := mesh.get_faces()
		var per_inst := src.size() / 3
		var patch_t := mmi.global_transform
		var aabb := mesh.get_aabb()
		var ext := aabb.size * .5
		var root_bad := 0
		# 优先用 terrain._sow 备份的真实矩阵；meta 缺失才退回读回接口（无头下会退化成同一中心）。
		var roots: Variant = mmi.get_meta("roots", null)
		if roots is Array:
			for inst_local in roots:
				root_bad += _test_meadow_instance(patch_t * inst_local, src, patch_t, aabb, ext, v.label)
		else:
			for i in mm.instance_count:
				root_bad += _test_meadow_instance(patch_t * mm.get_instance_transform(i), src, patch_t, aabb, ext, v.label)
		v.faces = (roots.size() if roots is Array else mm.instance_count) * per_inst
		if root_bad > 0:
			v.label += "（草根出草区 %d 处）" % root_bad

# 单个草丛实例：落点掩码复核 + 包围盒粗筛 + 精确三角测试。返回 1 表示草根落在非草区。
func _test_meadow_instance(inst: Transform3D, src: PackedVector3Array, patch_t: Transform3D, aabb: AABB, ext: Vector3, veg_label: String) -> int:
	var rp := Vector2(inst.origin.x, inst.origin.z)
	if region.size.x > 0. and not region.has_point(rp):
		return 0
	if rp.x >= 0. and rp.y >= 0. and rp.x < town.width and rp.y < town.depth:
		if town._surface[town._surface_index(rp)] >= 25:
			if meadow_bad_roots.size() < 12:
				meadow_bad_roots.append("(%.2f, %.2f) 掩码值 %d" % [rp.x, rp.y, town._surface[town._surface_index(rp)]])
			return 1
	# 实例包围盒粗筛：中心 + |基|×半长。
	var bx := inst.basis
	var ab := Vector3(absf(bx.x.x) + absf(bx.y.x) + absf(bx.z.x), absf(bx.x.y) + absf(bx.y.y) + absf(bx.z.y), absf(bx.x.z) + absf(bx.y.z) + absf(bx.z.z))
	var c := inst * (aabb.position + ext)
	var e := ab * ext + Vector3(.01, .01, .01)
	if _candidates(c - e, c + e, true).is_empty():
		return 0
	for j in range(0, src.size(), 3):
		_test_tri([inst * src[j], inst * src[j + 1], inst * src[j + 2]], veg_label)
	return 0

# 返回与包围盒相交的固定物三角下标。quick=true 时只看格子是否非空（粗筛）。
func _candidates(lo: Vector3, hi: Vector3, quick := false) -> Array:
	var bags := []
	var x0 := floori(lo.x / CELL)
	var x1 := floori(hi.x / CELL)
	var z0 := floori(lo.z / CELL)
	var z1 := floori(hi.z / CELL)
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			var bag: Variant = grid.get(Vector2i(cx, cz))
			if bag != null:
				bags.append(bag)
	if bags.is_empty() or quick:
		return bags
	var out := []
	var seen := {}
	for bag in bags:
		for f in bag:
			if seen.has(f):
				continue
			seen[f] = true
			var box := _tri_box(f)
			if box.position.x > hi.x or box.end.x < lo.x or box.position.z > hi.z or box.end.z < lo.z:
				continue
			if box.position.y > hi.y or box.end.y < lo.y:
				continue
			out.append(f)
	return out

func _tri_box(f: int) -> AABB:
	var a := fix_faces[f]
	var b := fix_faces[f + 1]
	var c := fix_faces[f + 2]
	var lo := Vector3(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)), minf(a.z, minf(b.z, c.z)))
	var hi := Vector3(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)), maxf(a.z, maxf(b.z, c.z)))
	return AABB(lo, hi - lo)

func _test_tri(tri: Array, veg_label: String) -> void:
	var lo := Vector3(minf(tri[0].x, minf(tri[1].x, tri[2].x)), minf(tri[0].y, minf(tri[1].y, tri[2].y)), minf(tri[0].z, minf(tri[1].z, tri[2].z)))
	var hi := Vector3(maxf(tri[0].x, maxf(tri[1].x, tri[2].x)), maxf(tri[0].y, maxf(tri[1].y, tri[2].y)), maxf(tri[0].z, maxf(tri[1].z, tri[2].z)))
	if region.size.x > 0. and not Rect2(lo.x, lo.z, hi.x - lo.x, hi.z - lo.z).intersects(region):
		return
	for f in _candidates(lo, hi):
		var hit := _tri_tri(tri, [fix_faces[f], fix_faces[f + 1], fix_faces[f + 2]])
		if hit.is_empty():
			continue
		hits.append({"fix": fix_owner[f], "veg": veg_label, "mid": hit.mid, "coplanar": hit.get("coplanar", false), "vtop": hi.y})

# 三角×三角：平面距离分桶 → 交叉线段求重叠（Müller 法）。顶点/边级擦触按 EPS 丢弃。
func _tri_tri(a: Array, b: Array) -> Dictionary:
	var na: Vector3 = (a[1] - a[0]).cross(a[2] - a[0])
	var nb: Vector3 = (b[1] - b[0]).cross(b[2] - b[0])
	if nb.length_squared() < 1e-14 or na.length_squared() < 1e-14:
		return {}
	na = na.normalized()
	nb = nb.normalized()
	var da := [nb.dot(a[0] - b[0]), nb.dot(a[1] - b[0]), nb.dot(a[2] - b[0])]
	var pa := 0
	var qa := 0
	for d in da:
		if d > EPS:
			pa += 1
		elif d < -EPS:
			qa += 1
	if pa == 3 or qa == 3:
		return {}
	var db := [na.dot(b[0] - a[0]), na.dot(b[1] - a[0]), na.dot(b[2] - a[0])]
	var pb := 0
	var qb := 0
	for d in db:
		if d > EPS:
			pb += 1
		elif d < -EPS:
			qb += 1
	if pb == 3 or qb == 3:
		return {}
	if pa == 0 and qa == 0:
		# 共面仍需逐边投影，高度相同且包围盒相交不足以判定穿模。
		for tri in [a,b]:
			for i in 3:
				var axis:=nb.cross(tri[i]-tri[i-1]).normalized()
				var ra:=Vector2(INF,-INF)
				var rb:=Vector2(INF,-INF)
				for j in 3:
					ra=Vector2(minf(ra.x,axis.dot(a[j])),maxf(ra.y,axis.dot(a[j])))
					rb=Vector2(minf(rb.x,axis.dot(b[j])),maxf(rb.y,axis.dot(b[j])))
				if minf(ra.y,rb.y)-maxf(ra.x,rb.x)<=EPS:return {}
		return {"mid": (a[0] + a[1] + a[2]) / 3., "coplanar": true}
	var sa := _plane_pts(a, da)
	var sb := _plane_pts(b, db)
	if sa.size() < 2 or sb.size() < 2:
		return {}
	var dir := na.cross(nb)
	if dir.length_squared() < 1e-14:
		return {}
	dir = dir.normalized()
	var ta0: float = sa[0].dot(dir)
	var ta1: float = sa[1].dot(dir)
	var tb0: float = sb[0].dot(dir)
	var tb1: float = sb[1].dot(dir)
	var la := minf(ta0, ta1)
	var ha := maxf(ta0, ta1)
	var lb := minf(tb0, tb1)
	var hb := maxf(tb0, tb1)
	var lo := maxf(la, lb)
	var hi := minf(ha, hb)
	if hi - lo <= EPS:
		return {} # 顶点/边擦触
	var span := ha - la
	var t := 0. if span < 1e-12 else ((lo + hi) * .5 - la) / span
	return {"mid": sa[0].lerp(sa[1], t if ta0<=ta1 else 1.-t), "coplanar": false}

func _plane_pts(verts: Array, dists: Array) -> Array:
	var pts := []
	for i in 3:
		if absf(dists[i]) <= EPS:
			pts.append(verts[i])
	for i in 3:
		var j := (i + 1) % 3
		if absf(dists[i]) > EPS and absf(dists[j]) > EPS and dists[i] * dists[j] < 0.:
			pts.append(verts[i].lerp(verts[j], dists[i] / (dists[i] - dists[j])))
	return pts

# ---------- 归簇、量化与误报标注 ----------

func _report() -> Dictionary:
	for h in hits:
		var key := "%d|%d|%d" % [h.fix, floori(h.mid.x), floori(h.mid.z)]
		var target: Dictionary = {}
		for c in clusters:
			if c.key == key:
				target = c
				break
		if target.is_empty():
			target = {"key": key, "fix": h.fix, "veg": h.veg, "n": 0, "sum": Vector3.ZERO, "veg_top": -1e9, "fix_top": -1e9, "mids": [], "coplanar": false}
			clusters.append(target)
		_fold(target, h)
	var out: Array[Dictionary] = []
	for c in clusters:
		var center: Vector3 = c.sum / c.n
		var depth := _depth(center, c.fix)
		var poke: float = c.veg_top - c.fix_top
		var zone := ""
		for z in ZONES:
			if ZONES[z].has_point(Vector2(center.x, center.z)):
				zone = z
				break
		var sev := "擦边"
		if poke >= .25 or depth >= .10:
			sev = "明显穿模"
		elif poke >= .05 or depth >= .03:
			sev = "可见交叉"
		if min_poke > 0. and poke < min_poke and depth < min_poke:
			continue
		var notes: Array[String] = []
		if c.coplanar:
			notes.append("共面接触")
		if sev == "擦边":
			notes.append("静止姿态判定，风摆 ±~0.13m 内需复核")
		if _post_like(c.fix, center):
			notes.append("细桩/小件脚部接触，误报候选（石围桩脚为常态）")
		if poke < .02 and depth < .02:
			notes.append("表面擦触，误报候选")
		out.append({"zone": zone, "veg": c.veg, "fixture": fix_nodes[c.fix].label, "center": [snappedf(center.x, .01), snappedf(center.y, .01), snappedf(center.z, .01)], "pairs": c.n, "poke_m": snappedf(poke, .001), "depth_m": snappedf(depth, .001), "severity": sev, "notes": notes, "samples": c.mids})
	out.sort_custom(_rank)
	var veg_total := 0
	for v in veg_nodes:
		veg_total += v.faces
	return {
		"meta": {
			"scene": "res://mill_hills/hills.tscn（五版山镇）",
			"godot": Engine.get_version_info().string,
			"args": {"region": str(region) if region.size.x > 0. else "全镇", "min_poke": min_poke, "tag": tag},
			"veg_tris": veg_total, "veg_nodes": veg_nodes.size(),
			"fix_tris": fix_faces.size() / 3, "fix_nodes": fix_nodes.size(),
			"exact_hits": hits.size(), "clusters": out.size(),
			"top_limit_m": TOP_LIMIT, "eps_m": EPS, "big_tris_dropped": big_dropped,
			"sway_note": "检测基于静止姿态；plants/meadow 着色器风摆幅度约 ±0.07~0.13m",
			"zones": "钓鱼台(174,109) 水闸(91,151) 冰市9摊(Fair_14/15/16) 南廊桥 柳堤码头",
		},
		"veg_inventory": _plain_veg(),
		"fixture_inventory": fix_nodes,
		"meadow_roots_off_grass": meadow_bad_roots,
		"clusters": out,
	}

func _plain_veg() -> Array:
	var plain := []
	for v in veg_nodes:
		plain.append({"label": v.label, "faces": v.faces, "shader": v.shader, "kind": v.kind})
	return plain

func _fold(c: Dictionary, h: Dictionary) -> void:
	c.n += 1
	c.sum += h.mid
	if c.mids.size() < 4:
		c.mids.append([snappedf(h.mid.x, .01), snappedf(h.mid.y, .01), snappedf(h.mid.z, .01)])
	if h.coplanar:
		c.coplanar = true
	c.veg_top = maxf(c.veg_top, h.vtop)
	var lo: Vector3 = h.mid - Vector3.ONE * .8
	var hi: Vector3 = h.mid + Vector3.ONE * .8
	for f in _candidates(lo, hi):
		if fix_owner[f] != c.fix:
			continue
		c.fix_top = maxf(c.fix_top, _tri_box(f).end.y)

func _depth(center: Vector3, fix_idx: int) -> float:
	# 交叉中点到该固定物表面的最近距离 = 陷入深度。
	var best := 1e9
	for f in _candidates(center - Vector3.ONE * 1.5, center + Vector3.ONE * 1.5):
		if fix_owner[f] != fix_idx:
			continue
		best = minf(best, _point_tri(center, [fix_faces[f], fix_faces[f + 1], fix_faces[f + 2]]))
	return 0. if best > 1e8 else best

func _point_tri(p: Vector3, t: Array) -> float:
	var n: Vector3 = (t[1] - t[0]).cross(t[2] - t[0])
	var ln := n.length()
	var edges := _seg_dist(p, t[0], t[1])
	edges = minf(edges, _seg_dist(p, t[1], t[2]))
	edges = minf(edges, _seg_dist(p, t[2], t[0]))
	if ln < 1e-12:
		return edges
	var d: float = n.dot(p - t[0]) / ln
	var proj := p - n * (d / ln)
	var axis := 0
	if absf(n.y) >= absf(n.x) and absf(n.y) >= absf(n.z):
		axis = 1
	elif absf(n.z) >= absf(n.x):
		axis = 2
	var poly := PackedVector2Array()
	for v in t:
		if axis == 1:
			poly.append(Vector2(v.x, v.z))
		elif axis == 2:
			poly.append(Vector2(v.x, v.y))
		else:
			poly.append(Vector2(v.y, v.z))
	var q := Vector2(proj.x, proj.z) if axis == 1 else (Vector2(proj.x, proj.y) if axis == 2 else Vector2(proj.y, proj.z))
	if Geometry2D.is_point_in_polygon(q, poly):
		return absf(d)
	return edges

func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := 0. if ab.length_squared() < 1e-14 else clampf((p - a).dot(ab) / ab.length_squared(), 0., 1.)
	return p.distance_to(a + ab * t)

func _post_like(fix_idx: int, center: Vector3) -> bool:
	# 簇附近该固定物的三角 xz 包围是否收在细桩尺寸内（<0.5m）。
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := -Vector3(1e9, 1e9, 1e9)
	var any := false
	for f in _candidates(center - Vector3.ONE * 1.2, center + Vector3.ONE * 1.2):
		if fix_owner[f] != fix_idx:
			continue
		any = true
		var box := _tri_box(f)
		lo = lo.min(box.position)
		hi = hi.max(box.end)
	if not any:
		return false
	return maxf(hi.x - lo.x, hi.z - lo.z) < .5

func _rank(a: Dictionary, b: Dictionary) -> bool:
	return _rank_of(a) < _rank_of(b)

func _rank_of(c: Dictionary) -> int:
	var s := 2
	if c.severity == "明显穿模":
		s = 0
	elif c.severity == "可见交叉":
		s = 1
	if c.zone != "":
		s -= 1
	return s

# ---------- 输出 ----------

func _finish_report(report: Dictionary) -> void:
	var dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var suffix := "" if tag.is_empty() else "-" + tag
	var jpath := dir + "/clip_report%s.json" % suffix
	var f := FileAccess.open(jpath, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	var mpath := dir + "/clip_summary%s.md" % suffix
	_write_md(mpath, report)
	var by_sev := {"明显穿模": 0, "可见交叉": 0, "擦边": 0}
	for c in report.clusters:
		by_sev[c.severity] += 1
	var by_zone := {}
	for c in report.clusters:
		var z: String = c.zone
		if z == "":
			z = "区外"
		by_zone[z] = by_zone.get(z, 0) + 1
	print("=== hills_clipping | 植被三角 %d / 固定物三角 %d | 精确交叉 %d → 簇 %d（明显 %d / 可见 %d / 擦边 %d）===" % [report.meta.veg_tris, report.meta.fix_tris, report.meta.exact_hits, report.meta.clusters, by_sev["明显穿模"], by_sev["可见交叉"], by_sev["擦边"]])
	var zone_line := PackedStringArray()
	for z in by_zone:
		zone_line.append("%s %d" % [z, by_zone[z]])
	print("分区命中: " + "  ".join(zone_line))
	for i in mini(10, report.clusters.size()):
		var c: Dictionary = report.clusters[i]
		print("  TOP%d %s %s @%s 露出 %.2fm 陷入 %.2fm veg=%s fix=%s" % [i + 1, c.severity, c.zone if c.zone != "" else "区外", str(Vector3(c.center[0], c.center[1], c.center[2])), c.poke_m, c.depth_m, c.veg, c.fixture])
	if report.meadow_roots_off_grass.size() > 0:
		print("草根出草区样本: " + "; ".join(report.meadow_roots_off_grass))
	print("输出: %s" % jpath)
	print("输出: %s" % mpath)
	print("RESULT: ", "OK" if report.clusters.is_empty() else "有交叉，请检查报告")
	quit(0 if report.clusters.is_empty() else 1)

func _write_md(path: String, report: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string("# 山镇穿模定位报告（%s）\n\n" % report.meta.godot)
	f.store_string("- 场景：%s\n- 参数：%s\n- 植被三角 %d（%d 批）/ 固定物三角 %d（%d 批，滤掉远景大三角 %d）→ 精确交叉 %d 处，归簇 %d\n- %s\n- 露出为负 = 命中在固定物侧面/内部（如草穿墙），以陷入深度为准；露出为正 = 从顶部穿出（如香蒲穿平台板）\n- 分区：%s\n\n" % [report.meta.scene, str(report.meta.args), report.meta.veg_tris, report.meta.veg_nodes, report.meta.fix_tris, report.meta.fix_nodes, report.meta.big_tris_dropped, report.meta.exact_hits, report.meta.clusters, report.meta.sway_note, report.meta.zones])
	if report.meadow_roots_off_grass.size() > 0:
		f.store_string("## 草根落在非草区（掩码复核）\n\n")
		for s in report.meadow_roots_off_grass:
			f.store_string("- %s\n" % s)
		f.store_string("\n")
	f.store_string("## 命中簇（按严重度排序）\n\n")
	f.store_string("| 严重度 | 分区 | 中心(x,y,z) | 露出m | 陷入m | 三角对 | 植被批 | 固定物 | 备注 |\n")
	f.store_string("| --- | --- | --- | --- | --- | --- | --- | --- | --- |\n")
	for c in report.clusters:
		var pos := Vector3(c.center[0], c.center[1], c.center[2])
		f.store_string("| %s | %s | %s | %.3f | %.3f | %d | %s | %s | %s |\n" % [c.severity, c.zone if c.zone != "" else "区外", pos, c.poke_m, c.depth_m, c.pairs, c.veg, c.fixture, "; ".join(c.notes)])
	f.store_string("\n## 修复位置参考（按分区汇总，坐标为图纸 x,z 米）\n\n")
	var by_zone := {}
	for c in report.clusters:
		if c.zone == "":
			continue
		if not by_zone.has(c.zone):
			by_zone[c.zone] = []
		if by_zone[c.zone].size() < 12:
			by_zone[c.zone].append(c)
	for z in by_zone:
		var hint := ""
		for k in FIX_HINTS:
			if str(by_zone[z][0].fixture).begins_with(k):
				hint = FIX_HINTS[k]
				break
		if hint.is_empty():
			hint = "结合命中簇中心就地留白或移栽"
		f.store_string("### %s — %s\n\n" % [z, hint])
		for c in by_zone[z]:
			f.store_string("- (%.2f, %.2f) 高 %.2f：%s × %s，露出 %.2fm / 陷入 %.2fm，%d 对\n" % [c.center[0], c.center[2], c.center[1], c.veg, c.fixture, c.poke_m, c.depth_m, c.pairs])
		f.store_string("\n")
	f.store_string("## 复测\n\n修复后运行（全流程固定种子，同参即同结果，可与本报告逐簇对比）：\n\n```\nGodot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path game --script res://tests/hills_clipping.gd -- --tag=fix1\n```\n")
	f.close()
