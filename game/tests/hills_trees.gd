extends SceneTree
## 第十轮B 树木独立验收：逐株取真实 layout.trees 喂给 Boughs.grow，审生成语义。
## 复核各类数量、树根连续落地、外廓统计、顶点色 alpha（木质 1、松针 0.25、阔叶 0.5）、
## 每松三角上限，以及每类都有可风摆顶点与固定木质（canopy.gdshader 以 COLOR.a<0.75 分界）。
## 整镇合批、通道完整性与总面数由 hills_finish 复测，树干通行避让由 hills_edges 复测，此处不重复。
## 运行：godot --headless --audio-driver Dummy --path game --script res://tests/hills_trees.gd
const Boughs := preload("res://mill_hills/boughs.gd")
const Kit := preload("res://mill_3d/kit.gd")
const Terrain := preload("res://mill_hills/terrain.gd")
## 第十轮B 图纸基线：共 589 株、六类齐全。改图后同步更新此表。
const KIND_BASELINE := {0: 118, 1: 126, 2: 147, 3: 40, 4: 40, 5: 118}
## 验收目标写死，不从被测代码读取。木质固定不摆，松针（kind 0/5）0.25，阔叶（kind 1-4）0.5。
const WOOD_ALPHA := 1.0
const PINE_ALPHA := 0.25
const LEAF_ALPHA := 0.5
const SWAY_BELOW := 0.75
## 每株松树的三角形上限。
const PINE_TRI_LIMIT := 550
## 树根埋深：干底须低于地表 0.3 米以上；落地环逐顶点容差 0.01。
const PLANT_DEPTH := 0.3
const RING_TOLERANCE := 0.01
## 外廓占树高的合理倍数，按生成结构留裕量：松 [顶高上下限, 半径上下限]，阔叶同。
const OUTLINE := {true: [1.2, 1.6, 0.25, 0.7], false: [1.0, 1.5, 0.3, 0.85]}

var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	if ok:return
	push_error(msg)
	print("FAIL ", msg)
	failed += 1


func _pine(kind: int) -> bool:
	return kind == 0 or kind == 5


func _leaf_target(kind: int) -> float:
	return PINE_ALPHA if _pine(kind) else LEAF_ALPHA


func _run() -> void:
	var land: Node3D = Terrain.new()
	root.add_child(land)
	await process_frame
	land.load_ground()
	var trees: Array = land.layout.trees
	var counts := {}
	var rows := {}
	for kind: int in KIND_BASELINE:
		counts[kind] = 0
		rows[kind] = {"tri": [1 << 30, 0], "top": [10., 0.], "rad": [10., 0.], "sway": [10., 0.],
			"alpha_bad": 0, "sample": "", "ground_bad": 0, "ground_sample": "",
			"shape_bad": 0, "sway_bad": 0, "tri_over": 0}
	var total_tris := 0
	var pine_peak := 0
	var grew := 0
	for i in trees.size():
		var t: Array = trees[i]
		var kind: int = int(t[3])
		if not counts.has(kind):
			check(false, "树 %d 类别越界 kind=%d"%[i, kind])
			continue
		var h: float = float(t[2])
		var map: Vector2 = land.point(t)
		check(h > .5 and is_finite(h), "树 %d 高度异常 %s"%[i, h])
		check(map.x >= 0. and map.y >= 0. and map.x < land.width and map.y < land.depth,
			"树 %d 越出图纸 %s"%[i, map])
		counts[kind] += 1
		var row: Dictionary = rows[kind]
		var base: Vector3 = land.xyz(map) # 生产同款：树根落在地表
		var k := Kit.new()
		Boughs.grow(k, base, h, kind, i)
		var verts: PackedVector3Array = k._vertices
		var inks: PackedColorArray = k._inks
		if verts.is_empty():
			check(false, "树 %d kind=%d 无顶点"%[i, kind])
			continue
		grew += 1
		@warning_ignore("integer_division")
		var tri: int = k._indices.size() / 3
		total_tris += tri
		row.tri[0] = mini(row.tri[0], tri)
		row.tri[1] = maxi(row.tri[1], tri)
		if _pine(kind):
			pine_peak = maxi(pine_peak, tri)
			if tri > PINE_TRI_LIMIT:row.tri_over += 1
		# alpha 语义：>=0.75 视为固定木质且必须为 1，其余为叶且必须等于该类目标值。
		var wood := 0
		var sway := 0
		var alpha_bad := ""
		var target: float = _leaf_target(kind)
		for v in inks.size():
			var a: float = inks[v].a
			if a >= SWAY_BELOW:
				wood += 1
				if not is_equal_approx(a, WOOD_ALPHA) and alpha_bad.is_empty():
					alpha_bad = "顶点 %d 木质 alpha=%s"%[v, a]
			else:
				sway += 1
				if not is_equal_approx(a, target) and alpha_bad.is_empty():
					alpha_bad = "顶点 %d 叶 alpha=%s 目标 %s"%[v, a, target]
		if not alpha_bad.is_empty():
			row.alpha_bad += 1
			if row.sample.is_empty():row.sample = "树 %d %s"%[i, alpha_bad]
		row.sway[0] = minf(row.sway[0], float(sway) / inks.size())
		row.sway[1] = maxf(row.sway[1], float(sway) / inks.size())
		if wood == 0 or sway == 0:
			row.sway_bad += 1
			if row.sample.is_empty():row.sample = "树 %d 可风摆 %d 固定木质 %d"%[i, sway, wood]
		# 树根连续落地：最低一环全部为固定木质，且地表盖住每一只环脚。
		var low := INF
		for v in verts.size():low = minf(low, verts[v].y)
		var ring := 0
		var ring_wood := 0
		var covered := true
		for v in verts.size():
			if verts[v].y > low + .015:continue
			ring += 1
			if inks[v].a >= SWAY_BELOW:ring_wood += 1
			if land.ground_y(Vector2(verts[v].x, verts[v].z)) < verts[v].y - RING_TOLERANCE:
				covered = false
		if ring == 0 or ring_wood != ring or not covered or land.ground_y(map) - low < PLANT_DEPTH:
			row.ground_bad += 1
			if row.ground_sample.is_empty():
				row.ground_sample = "树 %d 干底 %.3f 地表 %.3f 环 %d 只木质 %d"%[i, low, land.ground_y(map), ring, ring_wood]
		# 外廓统计：顶高与水平半径相对树高的倍数。
		var top := 0.
		var rad := 0.
		for v in verts.size():
			var d: Vector3 = verts[v] - base
			top = maxf(top, d.y)
			rad = maxf(rad, Vector2(d.x, d.z).length())
		var band: Array = OUTLINE[_pine(kind)]
		if top / h < band[0] or top / h > band[1] or rad / h < band[2] or rad / h > band[3]:
			row.shape_bad += 1
		else:
			row.top[0] = minf(row.top[0], top / h)
			row.top[1] = maxf(row.top[1], top / h)
			row.rad[0] = minf(row.rad[0], rad / h)
			row.rad[1] = maxf(row.rad[1], rad / h)
	var expect := 0
	for kind: int in KIND_BASELINE:
		var want: int = KIND_BASELINE[kind]
		expect += want
		check(counts[kind] == want, "树类 %d 数量 %d 偏离基线 %d"%[kind, counts[kind], want])
		var row: Dictionary = rows[kind]
		var tag: String = "松" if _pine(kind) else "叶"
		check(row.alpha_bad == 0, "%d 株 %s类%d 叶alpha≠%s（%s）"%[row.alpha_bad, tag, kind, _leaf_target(kind), row.sample])
		check(row.sway_bad == 0, "%d 株 类%d 缺风摆或固定木质（%s）"%[row.sway_bad, kind, row.sample])
		check(row.ground_bad == 0, "%d 株 类%d 树根未连续落地（%s）"%[row.ground_bad, kind, row.ground_sample])
		check(row.shape_bad == 0, "%d 株 类%d 外廓出界"%[row.shape_bad, kind])
		if _pine(kind):check(row.tri_over == 0, "%d 株松类%d 超 %d 三角"%[row.tri_over, kind, PINE_TRI_LIMIT])
		print("KIND %d %s trees=%d tri=%d-%d top/h=%.3f-%.3f rad/h=%.3f-%.3f sway=%.3f-%.3f bad=%d/%d/%d/%d"%[
			kind, tag, counts[kind], row.tri[0], row.tri[1], row.top[0], row.top[1],
			row.rad[0], row.rad[1], row.sway[0], row.sway[1],
			row.alpha_bad, row.sway_bad, row.ground_bad, row.shape_bad])
	check(trees.size() == expect, "树总数 %d 偏离基线 %d"%[trees.size(), expect])
	check(grew == trees.size(), "仅 %d/%d 株完成生长"%[grew, trees.size()])
	print("TREES total=%d grew=%d tri_total=%d pine_peak=%d limit=%d"%[trees.size(), grew, total_tris, pine_peak, PINE_TRI_LIMIT])
	print("TREES failures=", failed)
	quit(int(failed > 0))
