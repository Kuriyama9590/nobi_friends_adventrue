extends SceneTree
## shop_light.gd 独立无头回归：LANES 图集、门洞、22 店室内与往返、19 露天/30 试衣排除、
## 随店绑定与释放、门牌位置、临街正视与切墙、日夜动态参数与贴图实际尺寸（独立测试员 GLM-5.3 Flash，只读实现）。
##
## 运行约束：无头静音后台；user:// 必须落在 game/builds/verify 之下；不重烘任何资源，
## 不截图、不读像素渲染帧、不联网；图像验证由委托方另做。
## 命令（仓库根目录 PowerShell；目录先建，run.log 由 --log-file 写入）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_shop_glass/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/snow_shop_glass/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_shop_glass.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/snow_shop_glass').Path 'run.log')
##
## 驱动方式：实例化 life.tscn 走真实 _ready，关闭自动 _process，全部场景态只经
## life.gd 的 _update_view() 驱动 shop_lighting.update（本脚本不直接调用它）。
## 判据来源：shop_light.gd / shop_plan.gd / shop_catalog.gd / shop_glass.gdshaderinc /
## shop_door.gdshader 的现行实现；切墙判据独立来自 Room/Front 烘焙网格采样（非复刻公式）。

const ShopLight = preload("res://snow_street/shop_light.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
const Catalog = preload("res://snow_street/shop_catalog.gd")
const LightScriptPath := "res://snow_street/shop_light.gd"

const OUT_DIR := "res://builds/verify/snow_shop_glass"
const NOON := 720.
const NIGHT := 1230.
const ZONES := [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 20, 21, 22, 23, 24, 25, 26, 27, 28]
## 门洞四边形（shop_light.gd 常量）：中心、尺寸与内缩采样区。
const DOOR_POS := Vector3(1.32, 1.242, 7.401)
const DOOR_SIZE := Vector2(1.86, 2.68)
const SLAB := 0.16

var checks := 0
var errors := 0
var cat_counts := {}
var failures := []
var phase := "init"
var report := {"atlas": {}, "light": {}, "shops": {}, "notes": []}
var app = null


func _initialize() -> void:
	run.call_deferred()


func ok(cond: bool, cat: String, label: String, data: Variant = null) -> bool:
	checks += 1
	if cond:
		return true
	errors += 1
	cat_counts[cat] = int(cat_counts.get(cat, 0)) + 1
	var entry := {"cat": cat, "phase": phase, "label": label, "data": data}
	if failures.size() < 4000:
		failures.append(entry)
	if int(cat_counts[cat]) <= 6:
		print("FAIL [", cat, "] ", phase, " | ", label, " | ", data)
	return false


func note(text: String) -> void:
	report.notes.append(text)
	print("NOTE ", text)


## smoothstep 复刻（与 life.gd 黄昏公式、shop_light.gd 顶灯公式一致）。
func ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


func twilight(minutes: float) -> float:
	return 1. - ss(308., 402., minutes) + ss(1070., 1170., minutes)


## shop_light.gd update() 的顶灯期望值（24 号常亮）。
func lamps_expected(zone: int, minutes: float) -> float:
	if zone == 24:
		return 1.
	var h: Vector2 = ShopLightHours(zone)
	return .94 + .06 * ss(h.x - 8., h.x, minutes) * (1. - ss(h.y + 2., h.y + 11., minutes))


## Catalog.hours 换算成分钟区间；缺失记失败并返回零区间。
func ShopLightHours(zone: int) -> Vector2:
	var bounds: Array = Catalog.hours(Shops.cashier(zone))
	if not ok(bounds.size() == 2, "hours", "营业时刻表缺失", {"zone": zone, "name": Shops.cashier(zone), "hours": bounds}):
		return Vector2.ZERO
	return Vector2(float(bounds[0]) * 60., float(bounds[1]) * 60.)


## 白色系数表（shop_light.gd update() 内联表，按优先级复刻）。
func white_expected(zone: int) -> float:
	return .87 if zone in [12, 24, 27] else .62 if zone in [6, 9, 16, 17, 22, 23, 26] else .25 if zone in [8, 10, 11, 18, 21, 28] else .42


func user_dir_is_isolated() -> bool:
	var ud := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	var base := ProjectSettings.globalize_path(OUT_DIR.get_base_dir()).replace("\\", "/").to_lower()
	if base.ends_with("/"):
		base = base.substr(0, base.length() - 1)
	return ud.begins_with(base + "/")


## ---------- 阶段 A：LANES 静态契约 ----------

func plan_checks() -> void:
	phase = "plan"
	var keys: Array = ShopLight.LANES.keys()
	keys.sort()
	ok(keys == ZONES, "lanes_set", "LANES 应恰为 22 家室内店", {"count": keys.size(), "keys": keys})
	for z in [Shops.DINER, Shops.UPSTAIRS, Shops.TAILOR]:
		ok(not ShopLight.LANES.has(z), "lanes_exclude", "餐馆/旧二楼/试衣店不得出现在 LANES", {"zone": z})
		ok(not Shops.interior(z), "interior_exclude", "该编号必须非室内", {"zone": z})
	for z in ZONES:
		ok(Shops.interior(z), "interior_cover", "室内店编号应被 interior 覆盖", {"zone": z})
		var path: String = ShopLight.LANES[z]
		ok(ResourceLoader.exists(path, "Texture2D"), "lanes_file", "图集资源缺失", {"zone": z, "path": path})
		var row: Array = Shops.LAYOUT[z - Shops.FIRST]
		ok(row.size() >= 3 and int(row[0]) == z, "layout_row", "LAYOUT 行号不符", {"zone": z, "row0": row[0] if row.size() > 0 else null})
	ok(Shops.has_table(Shops.DINER), "diner_outdoor", "19 号必须保留露天五人席（table=TERRACE）", {"table": Shops.table(Shops.DINER)})
	ok(Shops.walkable_room(Shops.TAILOR), "tailor_walkable", "30 号试衣店可走但不属于本系统", {})


## ---------- 阶段 B：图集与光场贴图实际尺寸、非空、日夜排有差别、无串图 ----------

func h8(bytes: PackedByteArray) -> String:
	return String.num_uint64(hash(bytes), 16).substr(0, 8)


func texture_checks() -> void:
	phase = "atlas"
	var sizes := {}
	var day_hashes := {}
	var full_hashes := {}
	for z in ZONES:
		var tex: Texture2D = load(ShopLight.LANES[z])
		if not ok(tex != null and tex is Texture2D, "atlas_load", "图集加载失败", {"zone": z}):
			continue
		var img := tex.get_image()
		var size := tex.get_size()
		ok(not img.is_empty() and size.x > 0 and size.y > 0, "atlas_nonempty", "图集为空", {"zone": z, "size": size})
		ok(int(size.x) % 3 == 0 and int(size.y) % 2 == 0, "atlas_grid", "图集应可切 3×2（沿街左/对街/沿街右，第二排入夜）", {"zone": z, "size": size})
		sizes[z] = size
		var w := int(size.x)
		var half := int(size.y) / 2
		var day := img.get_region(Rect2i(0, 0, w, half)).get_data()
		var night := img.get_region(Rect2i(0, half, w, half)).get_data()
		var dh := h8(day)
		var nh := h8(night)
		ok(dh != nh, "atlas_day_night", "同店图集日排与夜排必须有差别", {"zone": z, "day": dh, "night": nh})
		day_hashes[z] = dh
		full_hashes[z] = h8(img.get_data())
		report.atlas[str(z)] = {"path": ShopLight.LANES[z].get_file(), "size": [int(size.x), int(size.y)], "day": dh, "night": nh}
	var seen_day := {}
	var first: Vector2 = sizes[ZONES[0]]
	for z in ZONES:
		ok(sizes.get(z, Vector2.ZERO) == first, "atlas_size_uniform", "各店图集尺寸不一致", {"zone": z, "size": sizes.get(z)})
	for z in ZONES:
		ok(not seen_day.has(day_hashes[z]), "atlas_swap", "不同店图集日排串图（哈希相同）", {"zone": z, "hash": day_hashes[z]})
		seen_day[day_hashes[z]] = true
	var seen_full := {}
	for z in ZONES:
		ok(not seen_full.has(full_hashes[z]), "atlas_swap", "不同店整图串图（哈希相同）", {"zone": z, "hash": full_hashes[z]})
		seen_full[full_hashes[z]] = true


## ---------- 阶段 C：门洞切墙（Front 烘焙网格独立采样，非复刻公式） ----------

## 收集 Front 下的烘焙网格（MultiMesh 批次或普通网格），排除本系统动态挂入的 ViewToStreet。
func collect_meshes(n: Node, out: Array) -> void:
	if n.name != "ViewToStreet" and (n is MeshInstance3D or n is MultiMeshInstance3D):
		out.append(n)
	for c in n.get_children():
		collect_meshes(c, out)


func xcross(v: Vector2, w: Vector2) -> float:
	return v.x * w.y - v.y * w.x


func pt_in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1 := xcross(b - a, p - a)
	var d2 := xcross(c - b, p - b)
	var d3 := xcross(a - c, p - c)
	return not ((d1 < -1e-9 or d2 < -1e-9 or d3 < -1e-9) and (d1 > 1e-9 or d2 > 1e-9 or d3 > 1e-9))


## 门洞内区采样窗（四边形内缩 0.18，实测洞缘向内约 0.05-0.17 属墙体厚度正常范围）。
const INNER_MIN := Vector2(0.57, 0.12)
const INNER_MAX := Vector2(2.07, 2.22)


func in_inner(px: float, py: float) -> bool:
	return px > INNER_MIN.x and px < INNER_MAX.x and py > INNER_MIN.y and py < INNER_MAX.y


## 检查门洞（证据驱动，证据见 run.log / report.json）：
## - 烘焙墙（排除运行时 Joinery 五金）必须在某 z 平面围住门洞：外圈覆盖≥50%、门洞内区为零（切墙成立）。
## - 任何几何（烘焙+Joinery）不得位于门洞四边形（z=7.401）临街一侧并覆盖门洞内区（临街正视不被遮挡）；
##   Joinery 门玻璃在四边形背后（z 更小）属实现设计，仅记录覆盖率。
func door_hole_checks(z: int, room: Node3D) -> void:
	phase = "door_hole_%d" % z
	var front: Node3D = room.get_node_or_null("Front")
	if not ok(front != null, "front_missing", "Room 缺 Front 节点", {"zone": z}):
		return
	var meshes := []
	collect_meshes(front, meshes)
	if not ok(meshes.size() > 0, "front_mesh", "Front 下没有网格", {"zone": z}):
		return
	var cell := 0.025
	var x0 := 0.30
	var x1 := 2.34
	var y0 := -0.20
	var y1 := 2.70
	var nx := int((x1 - x0) / cell) + 1
	var ny := int((y1 - y0) / cell) + 1
	var baked: Array = []
	var joinery: Array = []
	var inv: Transform3D = front.global_transform.affine_inverse()
	for mi in meshes:
		var out: Array = joinery if str(mi.name).begins_with("Joinery") else baked
		if mi is MultiMeshInstance3D:
			var mm: MultiMesh = mi.multimesh
			if mm == null or mm.mesh == null:
				continue
			gather_mesh_tris(mm.mesh, instance_xforms(mm, inv * mi.global_transform), out)
		elif mi is MeshInstance3D:
			gather_mesh_tris(mi.mesh, [inv * mi.global_transform], out)
	if not ok(baked.size() > 0, "front_mesh", "Front 下没有烘焙网格", {"zone": z, "joinery_tris": joinery.size()}):
		return
	## 候选墙面 z 从烘焙顶点自助发现（不预设 DOOR_POS.z），按外圈覆盖挑主平面。
	var zhist := {}
	for t: Array in baked:
		for p: Vector3 in t:
			if p.x > 0.2 and p.x < 2.5 and p.y > -0.4 and p.y < 3.0:
				var key := snappedf(p.z, .05)
				zhist[key] = int(zhist.get(key, 0)) + 1
	var z_wall := INF
	var best_ring := -1.
	var best_inner := -1
	var best_cells := 0
	var best_covered := 0
	for zk in zhist:
		if zk <= 6.6 or zk >= 8.4 or int(zhist[zk]) < 8:
			continue
		var cov := PackedByteArray()
		cov.resize(nx * ny)
		var wall_tris := raster_plane(baked, zk, cov, nx, x0, y0, cell)
		var inner := 0
		var ring_cells := 0
		var ring_covered := 0
		for gx in nx:
			for gy in ny:
				var px := x0 + gx * cell
				var py := y0 + gy * cell
				var in_quad := px > DOOR_POS.x - DOOR_SIZE.x * .5 and px < DOOR_POS.x + DOOR_SIZE.x * .5 \
					and py > DOOR_POS.y - DOOR_SIZE.y * .5 and py < DOOR_POS.y + DOOR_SIZE.y * .5
				if in_inner(px, py):
					if cov[gy * nx + gx] == 1:
						inner += 1
				elif in_quad:
					ring_cells += 1
					if cov[gy * nx + gx] == 1:
						ring_covered += 1
		var ratio := float(ring_covered) / maxf(1., float(ring_cells))
		# 只把"洞内为空"的平面当墙面候选；有洞平面里取外圈覆盖最高者。
		if inner > 0 or ratio < 0.5:
			continue
		if ratio > best_ring:
			best_ring = ratio
			best_inner = inner
			best_cells = ring_cells
			best_covered = ring_covered
			z_wall = zk
	if not ok(z_wall < INF and best_ring >= 0.5 and best_inner == 0, "front_wall",
			"烘焙墙找不到围住门洞的平面（外圈≥50% 且洞内为空）",
			{"zone": z, "z_wall": z_wall, "ring": best_covered, "cells": best_cells, "inner": best_inner, "zhist_top": top_zhist(zhist)}):
		front_diagnose(z, front, baked, joinery, zhist, nx, ny, x0, y0, cell)
		return
	## 临街正视：门洞四边形临街一侧（z>7.401+SLAB）不得有覆盖门洞内区的几何。
	var occluders := 0
	for t: Array in baked + joinery:
		var zlo := minf(t[0].z, minf(t[1].z, t[2].z))
		if zlo <= DOOR_POS.z + SLAB:
			continue
		for p: Vector3 in t:
			if in_inner(p.x, p.y):
				occluders += 1
				break
	ok(occluders == 0, "front_clear", "门洞四边形临街一侧有几何遮挡", {"zone": z, "occluder_tris": occluders})
	## 门牌证据：门洞上方（y>2.2）的贴墙装饰带位置（ baked 面）。
	var sign_planes := {}
	for t: Array in baked:
		var ylo := minf(t[0].y, minf(t[1].y, t[2].y))
		if ylo <= 2.2:
			continue
		var key := snappedf(t[0].z, .1)
		sign_planes[key] = int(sign_planes.get(key, 0)) + 1
	report.shops[str(z)]["hole"] = {"z_wall": z_wall, "ring": best_covered, "cells": best_cells, "inner": best_inner,
		"occluders": occluders, "sign_planes": sign_planes, "baked_tris": baked.size(), "joinery_tris": joinery.size()}


## 把贴墙平面（|z-zc|≤SLAB）的三角形栅格化到覆盖图，返回栅格化的三角形数。
func raster_plane(tris: Array, zc: float, cov: PackedByteArray, nx: int, x0: float, y0: float, cell: float) -> int:
	var count := 0
	for t: Array in tris:
		var a3: Vector3 = t[0]
		var b3: Vector3 = t[1]
		var c3: Vector3 = t[2]
		if absf(a3.z - zc) > SLAB or absf(b3.z - zc) > SLAB or absf(c3.z - zc) > SLAB:
			continue
		count += 1
		var a := Vector2(a3.x, a3.y)
		var b := Vector2(b3.x, b3.y)
		var c := Vector2(c3.x, c3.y)
		var cx0 := clampi(int(floor((minf(a.x, minf(b.x, c.x)) - x0) / cell)), 0, nx - 1)
		var cx1 := clampi(int(ceil((maxf(a.x, maxf(b.x, c.x)) - x0) / cell)), 0, nx - 1)
		var cy0 := clampi(int(floor((minf(a.y, minf(b.y, c.y)) - y0) / cell)), 0, cov.size() / nx - 1)
		var cy1 := clampi(int(ceil((maxf(a.y, maxf(b.y, c.y)) - y0) / cell)), 0, cov.size() / nx - 1)
		for gx in range(cx0, cx1 + 1):
			for gy in range(cy0, cy1 + 1):
				var px := x0 + gx * cell
				var py := y0 + gy * cell
				if pt_in_tri(Vector2(px, py), a, b, c) or pt_in_tri(Vector2(px + cell, py), a, b, c) \
						or pt_in_tri(Vector2(px, py + cell), a, b, c) or pt_in_tri(Vector2(px + cell, py + cell), a, b, c):
					cov[gy * nx + gx] = 1
	return count


## headless 下 get_instance_transform 不回读（恒为单位，见 snow_home_stairs.gd 同款问题），
## 从 MultiMesh CPU 缓冲按每实例 12 浮点（基 9 + 原点 3）重建变换。
func instance_xforms(mm: MultiMesh, base: Transform3D) -> Array:
	var out: Array = []
	var buf := mm.buffer
	var n := mm.instance_count
	# 缓冲为 4 宽行主序：每行 3 个基元素 + 行末原点分量；轴向量取同列跨行读回。
	var stride := 12 + (4 if mm.use_custom_data else 0) + (4 if mm.use_colors else 0)
	for i in n:
		var xf: Transform3D
		if buf.size() >= (i + 1) * stride:
			var o := i * stride
			var b := Basis(
				Vector3(buf[o], buf[o + 4], buf[o + 8]),
				Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
				Vector3(buf[o + 2], buf[o + 6], buf[o + 10]))
			xf = Transform3D(b, Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
		else:
			xf = mm.get_instance_transform(i)
		out.append(base * xf)
	return out


## 把（MultiMesh 实例或网格）三角形变换到 Front 局部空间，只保留门洞 xy 邻域内的。
func gather_mesh_tris(mesh: Mesh, xforms: Array, tris: Array) -> void:
	if mesh == null:
		return
	for s in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			for i in verts.size():
				idx.append(i)
		for xf: Transform3D in xforms:
			for t in range(0, idx.size(), 3):
				var a: Vector3 = xf * verts[idx[t]]
				var b: Vector3 = xf * verts[idx[t + 1]]
				var c: Vector3 = xf * verts[idx[t + 2]]
				if (maxf(a.x, maxf(b.x, c.x)) < 0.2 or minf(a.x, minf(b.x, c.x)) > 2.5
						or maxf(a.y, maxf(b.y, c.y)) < -0.4 or minf(a.y, minf(b.y, c.y)) > 3.0):
					continue
				tris.append([a, b, c])


func top_zhist(zhist: Dictionary) -> Dictionary:
	var pairs := []
	for k in zhist:
		pairs.append([k, zhist[k]])
	pairs.sort_custom(func(x, y): return int(y[1]) < int(x[1]))
	var out := {}
	for p in pairs.slice(0, 4):
		out[str(p[0])] = p[1]
	return out


## front_wall 失败时打印：烘焙几何包围盒 + 各候选平面的外圈/洞内覆盖表，用于人工判读。
var diagnosed := false

func front_diagnose(z: int, front: Node3D, baked: Array, joinery: Array, zhist: Dictionary, nx: int, ny: int, x0: float, y0: float, cell: float) -> void:
	if diagnosed:
		return
	diagnosed = true
	var room: Node3D = front.get_parent()
	print("DIAG zone=", z, " room=", room.name, " front_origin=", front.global_position, " baked_bbox=", bbox_of(baked))
	print("DIAG joinery_tris=", joinery.size(), " joinery_bbox=", bbox_of(joinery))
	var rows := []
	for zk in zhist:
		if int(zhist[zk]) < 6:
			continue
		var cov := PackedByteArray()
		cov.resize(nx * ny)
		raster_plane(baked, zk, cov, nx, x0, y0, cell)
		var inner := 0
		var cells := 0
		var covered := 0
		for gx in nx:
			for gy in ny:
				var px := x0 + gx * cell
				var py := y0 + gy * cell
				if in_inner(px, py):
					if cov[gy * nx + gx] == 1:
						inner += 1
				elif px > DOOR_POS.x - DOOR_SIZE.x * .5 and px < DOOR_POS.x + DOOR_SIZE.x * .5 \
						and py > DOOR_POS.y - DOOR_SIZE.y * .5 and py < DOOR_POS.y + DOOR_SIZE.y * .5:
					cells += 1
					if cov[gy * nx + gx] == 1:
						covered += 1
		rows.append({"z": zk, "verts": zhist[zk], "ring": covered, "cells": cells, "inner": inner})
	rows.sort_custom(func(a, b): return int(b["ring"]) < int(a["ring"]))
	for r in rows.slice(0, 10):
		print("DIAG plane=", r)



func bbox_of(tris: Array) -> Dictionary:
	if tris.is_empty():
		return {"empty": true}
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for t: Array in tris:
		for p: Vector3 in t:
			lo = lo.min(p)
			hi = hi.max(p)
	return {"min": [snappedf(lo.x, .01), snappedf(lo.y, .01), snappedf(lo.z, .01)], "max": [snappedf(hi.x, .01), snappedf(hi.y, .01), snappedf(hi.z, .01)]}


## ---------- 阶段 D：场景驱动（life.tscn 的真实 _update_view） ----------

func goto_zone(z: int, p: Vector2) -> void:
	var a: Dictionary = app.sim.actor()
	a.zone = z
	a.p = p
	a.tasks = []
	app._update_view(0.)


func landing(z: int) -> Vector2:
	return Shops.landing(z) if Shops.interior(z) else Shops.street(z)


func check_bound(zone: int, tag: String, first_grid: Variant, first_strip: Variant) -> void:
	phase = "%s_z%d" % [tag, zone]
	var light = app.shop_lighting
	var surf: ShaderMaterial = app.surface
	ok(light.room_id == zone, "bind_room", "room_id 未随店绑定", {"zone": zone, "room_id": light.room_id})
	ok(bool(surf.get_shader_parameter("shop_room")), "bind_room", "shop_room 应为 true", {"zone": zone})
	var strip: Variant = surf.get_shader_parameter("street_strip")
	var want: Texture2D = load(ShopLight.LANES[zone])
	ok(strip == want, "bind_strip", "street_strip 未绑定本店图集", {"zone": zone, "got": strip})
	ok(light.lane_glass.get_shader_parameter("street_strip") == want, "bind_strip", "门洞材质未绑定本店图集", {"zone": zone})
	ok(light.volumes.has(zone) and light.volumes[zone] != null, "bind_grid", "本店光场网格缺失", {"zone": zone})
	ok(surf.get_shader_parameter("shop_grid") == light.volumes[zone], "bind_grid", "shop_grid 未指向本店光场", {"zone": zone})
	ok(bool(surf.get_shader_parameter("baked_shop")), "bind_grid", "baked_shop 应为 true", {"zone": zone})
	var grid: ImageTexture3D = light.volumes[zone]
	ok(grid.get_width() == ShopLight.SLICE.x and grid.get_height() == ShopLight.SLICE.y and grid.get_depth() == ShopLight.HEIGHT_LAYERS, "grid_size", "光场 3D 尺寸不符", {"zone": zone, "size": [grid.get_width(), grid.get_height(), grid.get_depth()]})
	if tag == "enter" and first_grid != null:
		ok(grid == first_grid, "grid_swap", "重进同店光场实例变化（应为缓存命中）", {"zone": zone})
	if tag == "enter" and first_strip != null:
		ok(strip == first_strip, "strip_swap", "重进同店图集实例变化", {"zone": zone})
	ok(light.volumes.size() <= 2, "cache_limit", "光场缓存超过当前房间+上一间", {"zone": zone, "size": light.volumes.size()})
	ok(light.last_interior == zone, "bind_room", "last_interior 未更新", {"zone": zone, "last": light.last_interior})
	# 陈列与店主参数逐项核对。
	var layout: Array = Shops.LAYOUT[zone - Shops.FIRST]
	var stands: PackedVector4Array = surf.get_shader_parameter("merchandise")
	if ok(stands.size() == 3, "merch", "merchandise 应为 3 槽", {"zone": zone, "size": stands.size()}):
		var want_stands := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
		for i in range(3, layout.size()):
			var r: Array = layout[i]
			want_stands[i - 3] = Vector4(r[0], r[1], r[2] * .5, r[3] * .5)
		for i in 3:
			ok(stands[i] == want_stands[i], "merch", "展台参数不符", {"zone": zone, "slot": i, "got": stands[i], "want": want_stands[i]})
	var merchant: Vector4 = surf.get_shader_parameter("merchant")
	var want_m := Vector4(layout[1], layout[2], white_expected(zone), zone)
	ok(merchant == want_m, "merchant", "店主参数不符", {"zone": zone, "got": merchant, "want": want_m})
	# 门洞四边形：常量位置、尺寸、朝向、随店挂到本店 Front。
	var dw: MeshInstance3D = light.doorway
	if ok(dw != null and dw.get_parent() != null, "doorway", "门洞节点缺失", {"zone": zone}):
		var front: Node3D = app.art.stores.get_node("Room%d" % zone).get_node("Front")
		ok(dw.get_parent() == front, "doorway_parent", "门洞未挂本店 Front", {"zone": zone, "parent": dw.get_parent().name})
		ok(dw.position.is_equal_approx(DOOR_POS), "doorway_pos", "门牌位置不符", {"zone": zone, "got": dw.position, "want": DOOR_POS})
		var quad: QuadMesh = dw.mesh
		ok(quad is QuadMesh and quad.size.is_equal_approx(DOOR_SIZE), "doorway_mesh", "门洞四边形尺寸不符", {"zone": zone, "size": quad.size if quad else null})
		ok(dw.basis.is_equal_approx(Basis()), "doorway_facing", "门洞应正对临街（+Z，无旋转）", {"zone": zone, "basis": dw.basis})
		ok(dw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "doorway_shadow", "门洞应不投影", {"zone": zone})
		ok(light.lane_glass.shader != null and light.lane_glass.shader.resource_path.ends_with("shop_door.gdshader"), "doorway_shader", "门洞着色器不符", {"zone": zone})
		ok(dw.material_override == light.lane_glass, "doorway_mat", "门洞材质覆盖不符", {"zone": zone})


func check_dynamic(zone: int, minutes: float, tag: String) -> float:
	phase = "%s_z%d_m%d" % [tag, zone, int(minutes)]
	var want_dusk := twilight(minutes)
	ok(app.dusk == want_dusk, "dusk_snap", "黄昏值未按时刻收敛", {"zone": zone, "minutes": minutes, "dusk": app.dusk, "want": want_dusk})
	ok(app.shop_lighting.lane_glass.get_shader_parameter("dusk") == want_dusk, "dusk_bind", "门洞 dusk 参数未同步", {"zone": zone})
	var want := lamps_expected(zone, minutes)
	var got: float = app.surface.get_shader_parameter("work_lights")
	ok(absf(got - want) < 1e-4, "work_lights", "顶灯动态参数不符", {"zone": zone, "minutes": minutes, "got": got, "want": want})
	ok(app.shop_lighting.hours.is_equal_approx(ShopLightHours(zone)), "hours_bind", "营业时刻未随店绑定", {"zone": zone, "got": app.shop_lighting.hours})
	return got


## 光场 PNG（Room 的 room_light 元数据）独立解码核对尺寸、非空与无串图。
func light_png_checks() -> void:
	phase = "light_png"
	var light_hashes := {}
	for z in ZONES:
		var room: Node3D = app.art.stores.get_node_or_null("Room%d" % z)
		if not ok(room != null, "room_missing", "Room 节点缺失", {"zone": z}):
			continue
		var meta: Variant = room.get_meta("room_light") if room.has_meta("room_light") else null
		if not ok(meta is PackedByteArray and (meta as PackedByteArray).size() > 0, "light_meta", "room_light 元数据缺失或为空", {"zone": z}):
			continue
		var li := Image.new()
		var code: int = li.load_png_from_buffer(meta)
		var expect := Vector2i(ShopLight.SLICE.x, ShopLight.SLICE.y * ShopLight.HEIGHT_LAYERS)
		ok(code == OK and li.get_size() == expect, "light_png", "光场 PNG 尺寸/解码不符", {"zone": z, "got": li.get_size(), "expect": expect})
		var lh := h8(li.get_data())
		ok(not light_hashes.has(lh), "light_swap", "不同店光场串图（哈希相同）", {"zone": z, "hash": lh})
		light_hashes[lh] = z
		report.light[str(z)] = {"png": [li.get_size().x, li.get_size().y], "hash": lh}


func scenario_checks() -> void:
	phase = "boot"
	app = load("res://snow_street/life.tscn").instantiate()
	if not ok(app != null, "boot", "life.tscn 实例化失败", {}):
		quit(2)
		return
	root.add_child(app)
	app.set_process(false)
	app.user_save = "user://snow_shop_glass_never_write.cfg"
	app.ui.motion_off = true
	ok(app.shop_lighting.get_script() == ShopLight, "impl", "life 运行的不是被测 shop_light 实现", {"script": app.shop_lighting.get_script().resource_path})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	light_png_checks()
	var light = app.shop_lighting
	var door_world_first: Vector3 = Vector3.INF
	var world_spread := 0.
	var grids := {}
	var strips := {}
	var wl := {}
	for z in ZONES:
		phase = "z%d" % z
		report.shops[str(z)] = {}
		var room: Node3D = app.art.stores.get_node("Room%d" % z)
		# 进店（正午）
		app.sim.minutes = NOON
		app.dusk = -1.
		goto_zone(z, Shops.landing(z))
		check_bound(z, "enter", null, null)
		grids[z] = light.volumes[z]
		strips[z] = app.surface.get_shader_parameter("street_strip")
		wl[str(z)] = {"noon": check_dynamic(z, NOON, "day")}
		var dw: MeshInstance3D = light.doorway
		var wpos: Vector3 = dw.global_position
		if door_world_first == Vector3.INF:
			door_world_first = wpos
		world_spread = maxf(world_spread, wpos.distance_to(door_world_first))
		door_hole_checks(z, room)
		# 夜间
		app.sim.minutes = NIGHT
		app.dusk = -1.
		app._update_view(0.)
		wl[str(z)]["night"] = check_dynamic(z, NIGHT, "night")
		# 同店再驱动一帧：绑定不得漂移
		var strip_a: Variant = app.surface.get_shader_parameter("street_strip")
		app._update_view(0.)
		ok(app.surface.get_shader_parameter("street_strip") == strip_a and light.volumes.size() <= 2, "stable", "同店重复驱动发生重绑定", {"zone": z})
		# 出店：释放图集，光场缓存保留
		app.sim.minutes = NOON
		app.dusk = -1.
		goto_zone(0, Shops.street(z))
		phase = "exit_z%d" % z
		ok(light.room_id == 0, "release", "出店后 room_id 应为 0", {"zone": z, "room_id": light.room_id})
		ok(not bool(app.surface.get_shader_parameter("shop_room")), "release", "出店后 shop_room 应为 false", {"zone": z})
		ok(app.surface.get_shader_parameter("street_strip") == null, "release", "出店后街面图集未释放", {"zone": z})
		ok(light.lane_glass.get_shader_parameter("street_strip") == null, "release", "出店后门洞图集未释放", {"zone": z})
		ok(light.volumes.size() <= 2, "cache_limit", "出店后缓存越界", {"zone": z, "size": light.volumes.size()})
		ok(light.doorway.get_parent() == room.get_node("Front"), "doorway_keep", "出店后门洞节点应留在原房（释放的是贴图不是节点）", {"zone": z})
		# 往返：重进同店，图集与光场应原样恢复
		goto_zone(z, Shops.landing(z))
		check_bound(z, "reenter", grids[z], strips[z])
		wl[str(z)]["reenter_strip_ok"] = app.surface.get_shader_parameter("street_strip") == strips[z]
		report.shops[str(z)]["door_world"] = [snappedf(wpos.x, .001), snappedf(wpos.y, .001), snappedf(wpos.z, .001)]
		print("SHOP %d done wl=%s" % [z, JSON.stringify(wl[str(z)])])
	ok(world_spread < 0.01, "doorway_align", "各店门洞世界坐标不一致（门牌错位）", {"spread": world_spread})
	## 缓存释放链：6→7→8 只留 7,8；出街后再进 6 变 8,6。
	app.sim.minutes = NOON
	app.dusk = -1.
	goto_zone(7, Shops.landing(7))
	ok(sorted_keys(light.volumes) == [7, 28], "cache_evict", "进 7 应只保留上一间与当前", {"keys": sorted_keys(light.volumes)})
	goto_zone(8, Shops.landing(8))
	ok(sorted_keys(light.volumes) == [7, 8], "cache_evict", "进 8 应释放 28", {"keys": sorted_keys(light.volumes)})
	ok(app.surface.get_shader_parameter("shop_grid") == light.volumes[8], "bind_grid", "进 8 后 shop_grid 指向错误", {})
	goto_zone(0, Shops.street(8))
	goto_zone(6, Shops.landing(6))
	ok(sorted_keys(light.volumes) == [6, 8], "cache_evict", "重进 6 应释放 7", {"keys": sorted_keys(light.volumes)})
	## 排除项：19 露天餐馆与 30 试衣店不得进入本系统。
	for z in [Shops.DINER, Shops.TAILOR]:
		phase = "exclude_z%d" % z
		var keys_before := sorted_keys(light.volumes)
		var parent_before: Node = light.doorway.get_parent()
		var dusk_before: Variant = light.lane_glass.get_shader_parameter("dusk")
		goto_zone(z, landing(z))
		ok(light.room_id == z, "exclude", "排除店 room_id 应照常记录", {"zone": z, "room_id": light.room_id})
		ok(not bool(app.surface.get_shader_parameter("shop_room")), "exclude", "排除店不得置 shop_room", {"zone": z})
		ok(app.surface.get_shader_parameter("street_strip") == null, "exclude", "排除店不得绑定图集", {"zone": z})
		ok(light.lane_glass.get_shader_parameter("street_strip") == null, "exclude", "排除店门洞不得绑定图集", {"zone": z})
		ok(sorted_keys(light.volumes) == keys_before, "exclude", "排除店不得动光场缓存", {"zone": z, "keys": sorted_keys(light.volumes)})
		ok(light.doorway.get_parent() == parent_before, "exclude", "排除店不得挪门洞", {"zone": z})
		ok(light.lane_glass.get_shader_parameter("dusk") == dusk_before, "exclude", "排除店不得改门洞 dusk", {"zone": z})
		goto_zone(0, Shops.street(0))
	## 回到街面终态核对。
	phase = "final_street"
	ok(app.surface.get_shader_parameter("street_strip") == null, "release", "终态街面图集应已释放", {})
	ok(light.volumes.size() <= 2, "cache_limit", "终态缓存越界", {"size": light.volumes.size()})
	report.shops["work_lights"] = wl
	report.summary = {"checks": checks, "errors": errors, "zones": ZONES.size()}


func sorted_keys(d: Dictionary) -> Array:
	var k: Array = d.keys()
	k.sort()
	return k


## ---------- 汇总 ----------

func to_jsonable(v: Variant) -> Variant:
	if v is Vector2 or v is Vector3 or v is Vector4:
		var out := []
		for c in str(v).trim_prefix("(").trim_suffix(")").split(","):
			out.append(c.strip_edges())
		return out
	if v is Vector2i or v is Vector3i:
		var out2 := []
		for c in str(v).trim_prefix("(").trim_suffix(")").split(","):
			out2.append(c.strip_edges())
		return out2
	if v is Dictionary:
		var d := {}
		for k in v:
			d[str(k)] = to_jsonable(v[k])
		return d
	if v is Array:
		var a := []
		for item in v:
			a.append(to_jsonable(item))
		return a
	return v


func run() -> void:
	print("== snow_shop_glass start godot=", Engine.get_version_info().get("string"), " pid=", OS.get_process_id(), " ==")
	print("ENV display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(), " user_dir=", ProjectSettings.globalize_path("user://"))
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		print("FATAL require headless and Dummy audio")
		quit(2)
		return
	if not user_dir_is_isolated():
		print("FATAL user:// not inside game/builds/verify isolated APPDATA; abort to protect player saves")
		quit(2)
		return
	var start_ms := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	plan_checks()
	texture_checks()
	scenario_checks()
	var elapsed := (Time.get_ticks_msec() - start_ms) / 1000.
	report.meta = {"godot": Engine.get_version_info().get("string"), "user_dir": ProjectSettings.globalize_path("user://"),
		"driver": "life.tscn _update_view", "impl": LightScriptPath, "elapsed_s": snappedf(elapsed, .01)}
	var f := FileAccess.open(OUT_DIR.path_join("report.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(to_jsonable(report), "  "))
		f.close()
	else:
		print("WARN cannot write report.json: ", FileAccess.get_open_error())
	var f2 := FileAccess.open(OUT_DIR.path_join("failures.txt"), FileAccess.WRITE)
	if f2 != null:
		for item in failures:
			f2.store_line(JSON.stringify(to_jsonable(item)))
		f2.close()
	print("SUMMARY checks=", checks, " errors=", errors, " zones=", ZONES.size(), " category_counts=", JSON.stringify(cat_counts), " elapsed_s=", snappedf(elapsed, .01))
	print("RESULT: ", "PASS" if errors == 0 else "FAIL")
	app.queue_free()
	await process_frame
	quit(1 if errors > 0 else 0)
