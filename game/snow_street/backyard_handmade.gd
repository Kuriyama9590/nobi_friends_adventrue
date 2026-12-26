extends RefCounted
## 家后院「晾手套的灯下长椅」与西北柴架（x25-yard，纯模型增量）。
## 调用约定：主会话已完成 begin(game.district, game.surface, true) 并 b.use("Garden") 后调用；
## 本模块不调用 use/begin/finish/place，不改 b.frame，不建碰撞、灯光、文字节点或外部贴图依赖。
## 坐标：世界米制（Garden 节点与 joinery frame 均为单位位姿）。x 向右（东），-z 北，+z 面向小屋。
## 标高（对照雪街.js 32-43 与实包 district.scn）：草坪顶 y=.075（x5.15..14.85 z-8.6..-4.0），四周原雪地顶 y=.03，
## 北栅栏在 z=-9.0（柱顶约 .79），石板路在 x3.15..4.95，温泉池与竹屏在东面 x≥13.87，花槽在 z≥-3.99。
## 柴架落点说明：任务建议框 x0.82..2.22 z-8.14..-6.51 在实包 district.scn 内实有 veranda 的 4 团松枝雪墩
## （中心 x=1.84, z=-7.26/-6.56/-5.86/-5.16）与 home06 的 5 棵小雪松（主干 x=1.61, z=-7.69 起每 .65m 一棵），
## 直接放入会大量穿枝。故将柴架组整体置于紧邻北侧、同样落在原雪地 y=.03 上的干净空带（北栅栏柱内皮 z=-8.92 以南），
## 全组位于可通行 BOUNDS[3] 北界 z=-8.25 以北（包络 z∈[-8.87,-8.30]），避开松枝雪墩与小雪松低枝、不占石板路；改位只改 RACK_ORIGIN。

# 色票：六位 RRGGBB 或 winter_joinery.TAG 允许的 w/p/f/g/m/+ 前缀加六位（雪与原街雪一致用六位 #eef4ff 普通材质号）。
const WOOD_HINOKI := "wbf8b5c"
const WOOD_CEDAR := "w965d3c"
const WOOD_DARK := "w75452f"
const WOOD_POST := "wad7348"
const WOOD_END := "w8e5c40"
const BARK_A := "w6b4430"
const BARK_B := "w7b5138"
const CUT_PALE := "e3c28c"
const CUT_HEART := "c7985d"
const CUT_PITH := "a87743"

const KNIT_CREAM := "ff4ebd8"
const KNIT_RED := "fc13b40"
const KNIT_GREEN := "f2c6e52"
const KNIT_GOLD := "fe8b943"
const MITT_RED := "fb93440"
const TWINE := "c8a271"

const BRONZE := "m634e3c"
const BRASS := "mca9850"
const IRON_DARK := "m434e59"
const IRON_MID := "m64757f"
const STEEL := "m8fa2b2"
const RED_PAINT := "pd12d34"

const AMBER_GLASS := "+ffc874"
const GLOW_HONEY := "+ffd484"
const GLOW_CREAM := "+ffe4ad"
const PINE_A := "2f5d4b"
const PINE_B := "3b6f58"
const GRASS_SAGE := "6f947a"
const GRASS_STRAW := "b5a16e"
const BERRY_RED := "d83d38"
const SNOW_A := "eef4ff"
const SNOW_B := "f5f9ff"
const CORD := "3b332e"

const LAWN_Y := 0.075
const SNOW_Y := 0.03
const SEAT_TOP := 0.60
const SEAT_CZ := -7.685

# 柴架组地面原点（世界 x, z；底面自动取原雪地 y=.03），整体沿北栅栏单坡向院内。
const RACK_ORIGIN := Vector3(2.06, 0.03, -8.60)


const Loader := preload("res://art/asset_loader.gd")
const WOODPILE_SCENE := "res://art/props/yard/woodpile.tscn"
const PROP_NAMES := [&"YardWoodrackGLB", &"YardShovelGLB"]

static func build(b, garden_node: Node3D = null) -> void:
	_bench(b)
	var mounted_glb := false
	if garden_node != null:
		mounted_glb = _mount_woodpile_glb(garden_node, RACK_ORIGIN)
	if not mounted_glb:
		_woodpile(b, RACK_ORIGIN)
	else:
		# 铁提桶仍保留原细节，等待后续铁桶 .glb 替换。
		_iron_bucket(b, RACK_ORIGIN + Vector3(0.92, 0.0, -0.19))
	_edge_details(b)


## 可选场景不能 preload。先检查场景、规格和导入的贴图，避免缺件时 Godot 加载半组资源。
static func _resources_present(path: String, seen: Dictionary) -> bool:
	if seen.has(path):
		return true
	if not ResourceLoader.exists(path):
		return false
	seen[path] = true
	if path.get_extension() in ["tscn", "tres", "glb", "scn", "res"]:
		for dep in ResourceLoader.get_dependencies(path):
			# 带 UID 的依赖末段是可用于发布副本的 res:// 路径。
			if not _resources_present(dep.rsplit("::", true, 1)[-1], seen):
				return false
	return true


## 整组在树外检查。把编辑器里的相对摆放移到原锚点，保留 Garden 下的直系节点路径。
static func _mount_woodpile_glb(garden: Node3D, o: Vector3) -> bool:
	if not _resources_present(WOODPILE_SCENE, {}):
		return false
	var group := Loader.instantiate(WOODPILE_SCENE)
	if not group:
		return false
	for prop_name in PROP_NAMES:
		var prop := group.get_node_or_null(NodePath(prop_name)) as Node3D
		if not prop or not prop.has_method("is_complete") or not prop.is_complete():
			group.free()
			return false
	for prop_name in PROP_NAMES:
		var prop := group.get_node(NodePath(prop_name)) as Node3D
		prop.owner = null
		group.remove_child(prop)
		prop.position += o
		prop.set_meta(&"art_asset_source", prop.get_node("Model").scene_file_path)
		prop.set_meta(&"art_fallback_nodes", [])
		garden.add_child(prop)
	group.free()
	return true


# =====================================================================
# 一、长木凳：连续坐面 y=.6、细木脚榫卯、压雪靠背、格纹薄垫、围巾与晾手套、两端暖灯与松枝串灯
# =====================================================================

static func _bench(b) -> void:
	# 坐面木底板（精确边界 x5.73..11.43，z-8.13..-7.24，顶 y=.552）
	b.box(Vector3(8.58, 0.536, SEAT_CZ), Vector3(5.70, 0.032, 0.89), WOOD_HINOKI)
	_knit_cushion(b)

	# 四边裙板（顶面贴底板底 .520，不碰坐垫；全部在坐面水平包络内）
	b.box(Vector3(8.58, 0.484, -7.262), Vector3(5.64, 0.072, 0.045), WOOD_CEDAR)   # 前裙板 z∈[-7.2845,-7.2395]
	b.box(Vector3(8.58, 0.484, -8.102), Vector3(5.64, 0.072, 0.045), WOOD_CEDAR)   # 后裙板 z∈[-8.1245,-8.0795]
	for sx in [5.762, 11.398]:
		b.box(Vector3(sx, 0.484, -7.682), Vector3(0.044, 0.072, 0.795), WOOD_CEDAR)

	# 底部横撑与纵撑（细木方料，深藏榫头；截面小于腿料，不与腿外表面共面）
	for sz in [-7.262, -8.102]:
		b.box(Vector3(8.58, 0.21, sz), Vector3(5.42, 0.032, 0.032), WOOD_DARK)
	for lx in [5.87, 6.95, 8.03, 9.13, 10.21, 11.29]:
		# 六组前后细腿：底落草坪 .075（嵌 2mm），顶部榫头伸入裙板底 .448 至 .466
		for lz in [-7.262, -8.102]:
			b.box(Vector3(lx, 0.2695, lz), Vector3(0.056, 0.393, 0.056), WOOD_CEDAR)
			# 裙板外侧木销与榫楔帽（凸出表面 4mm，不共面）
			var pin_z: float = lz - 0.0255 if lz < -8.0 else lz + 0.0255
			b.box(Vector3(lx, 0.492, pin_z), Vector3(0.018, 0.018, 0.008), WOOD_END)
		# 前后腿间横向短撑（顶 y=.206 低于纵撑顶 .226，避免交叉处顶面共面）
		b.box(Vector3(lx, 0.19, -7.682), Vector3(0.03, 0.032, 0.78), WOOD_DARK)

	_backrest(b)
	_scarf_and_mittens(b)
	_bench_lamps_and_garland(b)


static func _knit_cushion(b) -> void:
	# 薄针织垫基体：底贴木底板 .552，顶面 y=.596（四周倒圆很小，中央平整）。
	b.soft(Vector3(8.58, 0.574, SEAT_CZ), Vector3(5.70, 0.044, 0.89), KNIT_CREAM)
	# 长向色带：顶面全部精确 y=.600（厚 .004 落在 .596 基体上，互不重叠）
	var ribbons: Array = [
		[-8.020, 0.024, KNIT_RED], [-7.915, 0.050, KNIT_GREEN], [-7.815, 0.026, KNIT_GOLD],
		[-7.685, 0.076, KNIT_RED], [-7.555, 0.026, KNIT_GOLD], [-7.455, 0.050, KNIT_GREEN], [-7.350, 0.024, KNIT_RED],
	]
	for r in ribbons:
		b.box(Vector3(8.58, 0.598, r[0]), Vector3(5.64, 0.004, r[1]), r[2])

	# 横向纬线只填在长带之间的空隙里（两侧各留 2mm 织隙，不重叠 -> 顶面同为 y=.600 无闪烁）
	# 且保证 5 个座位中心 x 上恰好有纬线经过，使 (seat_x, .600, -7.59) 实测表面高度恰为 .600。
	var ticks: Array[float] = []
	for sc in [6.32, 7.45, 8.58, 9.71, 10.84]:
		for off in [-0.275, -0.165, -0.055, 0.0, 0.055, 0.165, 0.275]:
			ticks.append(sc + off)
	# 两端补少量散点使纹样延伸到两端
	for ex in [5.80, 5.91, 11.25, 11.36]:
		ticks.append(ex)
	ticks.sort()
	var gaps: Array = []
	var cursor: float = -8.105
	for r in ribbons:
		var z0: float = r[0] - r[1] * 0.5
		if z0 - cursor > 0.012:
			gaps.append([cursor, z0])
		cursor = r[0] + r[1] * 0.5
	if -7.265 - cursor > 0.012:
		gaps.append([cursor, -7.265])
	for g in gaps:
		var zc: float = (g[0] + g[1]) * 0.5
		var depth: float = (g[1] - g[0]) - 0.004
		for i in ticks.size():
			var col: String = KNIT_GREEN if i % 3 == 0 else (KNIT_RED if i % 3 == 2 else KNIT_CREAM)
			b.box(Vector3(ticks[i], 0.598, zc), Vector3(0.032, 0.004, depth), col)

	# 坐垫前沿侧面针织罗纹条与缝线（凸出面有高度差，不共面，也不抬顶面 y=.6）
	b.box(Vector3(8.58, 0.574, -7.239), Vector3(5.62, 0.016, 0.004), KNIT_RED)
	for i in range(28):
		var sx: float = 5.80 + i * 0.202
		b.box(Vector3(sx, 0.574, -7.236), Vector3(0.012, 0.022, 0.003), KNIT_CREAM if i % 2 == 0 else KNIT_GOLD)


static func _backrest(b) -> void:
	# 靠背全部 z < -8.1：三根立柱 z 中心 -8.22（前沿 -8.189），柱顶精确抵住顶靠板底 1.019。
	for px in [5.87, 8.58, 11.29]:
		b.box(Vector3(px, (0.073 + 1.019) * 0.5, -8.22), Vector3(0.062, 1.019 - 0.073, 0.062), WOOD_CEDAR)
	# 顶靠板（底 y=1.019 落在三柱顶，顶 y=1.081，z∈[-8.29,-8.18]）
	b.soft(Vector3(8.58, 1.050, -8.235), Vector3(5.54, 0.062, 0.11), WOOD_HINOKI)
	# 下横档（端头抵左右外柱内侧面，中间与立柱同木色相交不外露异色缝）
	b.box(Vector3(8.58, 0.87, -8.225), Vector3(5.358, 0.065, 0.032), WOOD_HINOKI)
	# 六根细竖棂（在下横档顶 .9025 与顶靠板底 1.019 之间，避开中柱 x=8.58）
	for sx in [6.42, 7.12, 7.82, 9.34, 10.04, 10.74]:
		b.box(Vector3(sx, (0.9025 + 1.019) * 0.5, -8.225), Vector3(0.026, 1.019 - 0.9025, 0.024), WOOD_HINOKI)
	# 压雪靠背：五段柔雪团分置顶靠板顶 y=1.081（底部嵌 4mm 防滑，段间留缝不互压顶面）
	var snow_runs: Array = [[6.14, 1.00], [7.27, 1.06], [8.58, 1.10], [9.89, 1.06], [11.02, 1.00]]
	for s in snow_runs:
		b.soft(Vector3(s[0], 1.081 + 0.0265 - 0.004, -8.235), Vector3(s[1], 0.053, 0.122), SNOW_A)


static func _scarf_and_mittens(b) -> void:
	# 左端搭流苏围巾：座面上折段 x∈[5.73,6.00]（离最近座位中心 6.32 有 32cm 净空），外端垂至 y≈.30。
	b.box(Vector3(5.865, 0.612, -7.66), Vector3(0.27, 0.024, 0.38), KNIT_RED)
	# 三条浅色织纹贴在围巾顶面（顶 .625，位于座位中心之外）
	for zoff in [-0.13, 0.0, 0.13]:
		b.box(Vector3(5.865, 0.6252, -7.66 + zoff), Vector3(0.25, 0.0024, 0.022), KNIT_CREAM if zoff == 0.0 else KNIT_GOLD)
	# 垂下段：顶嵌上折段底，贴在坐垫底板左端外侧 x≈5.72（x∈[5.700,5.730]，仍大于硬边界 5.52）
	b.soft(Vector3(5.715, 0.455, -7.66), Vector3(0.03, 0.31, 0.38), KNIT_RED)
	for yb in [0.36, 0.50]:
		b.box(Vector3(5.699, yb, -7.66), Vector3(0.004, 0.024, 0.34), KNIT_GOLD)
	# 下摆流苏：8 根短绒条上端嵌入围巾底（底 y=.30），自然下垂至 y≈.245
	for i in 8:
		var zf: float = -7.825 + i * 0.047
		b.box(Vector3(5.715, 0.273, zf), Vector3(0.018, 0.056, 0.020), KNIT_CREAM if i % 2 == 0 else KNIT_GOLD)

	# 「晾手套」主题：左端暖灯柱伸出铜钩横杆挂一双红针织连指手套（两只在顶靠板/压雪前沿以北或下方净空，不碰靠背柱与顶板）。
	var hook_end := Vector3(5.76, 1.20, -8.15)
	b.rod(Vector3(5.68, 1.20, -8.30), hook_end, 0.008, BRASS)
	b.ball(hook_end, Vector3.ONE * 0.018, BRASS)
	var tops: Array[Vector3] = [Vector3(5.755, 1.04, -8.16), Vector3(5.875, 1.04, -8.075)]
	for i in 2:
		var top: Vector3 = tops[i]
		b.rod(hook_end, top, 0.0035, TWINE)
		b.box(top + Vector3(0.0, -0.015, 0.0), Vector3(0.074, 0.028, 0.042), KNIT_CREAM)
		b.soft(top + Vector3(0.0, -0.090, 0.0), Vector3(0.070, 0.125, 0.036), MITT_RED)
		# 拇指朝外侧（两只一左一右，远离靠背左柱与灯柱）
		var side_x: float = -0.032 if i == 0 else 0.032
		b.oval(top + Vector3(side_x, -0.082, 0.004), Vector3(0.028, 0.062, 0.026), MITT_RED, Basis(Vector3.FORWARD, side_x * 3.5))
		b.box(top + Vector3(0.0, -0.105, 0.019), Vector3(0.042, 0.016, 0.004), KNIT_GOLD)


static func _bench_lamps_and_garland(b) -> void:
	# 两端外侧细柱 x=5.66 / 11.50，z=-8.32；柱顶木帽 y≤3.124，雪帽顶 ≤3.15（柱不超 3.18）。
	var configs: Array = [[5.66, 1.0, 5.93], [11.50, -1.0, 11.23]] # x、朝内方向、灯下吊点 x
	for c in configs:
		var px: float = c[0]
		var inward: float = c[1]
		var lx: float = c[2]
		var zc: float = -8.32
		# 柱身底 y=.073 顶 y=3.10；柱脚深色护套与柱顶帽
		b.box(Vector3(px, (0.073 + 3.10) * 0.5, zc), Vector3(0.072, 3.10 - 0.073, 0.072), WOOD_POST)
		b.box(Vector3(px, 0.1585, zc), Vector3(0.086, 0.175, 0.086), WOOD_DARK) # 底 .071 略低于柱底，不与柱底共面
		b.box(Vector3(px, 3.112, zc), Vector3(0.10, 0.024, 0.10), WOOD_CEDAR)   # 顶 3.124
		b.soft(Vector3(px, 3.134, zc), Vector3(0.104, 0.022, 0.104), SNOW_A)   # 顶约 3.145 ≤ 3.18

		# 横挑臂（朝向凳内，顶 y=3.03）+ 斜撑木
		var arm_cx: float = px + inward * 0.14
		b.box(Vector3(arm_cx, 3.005, zc), Vector3(0.36, 0.05, 0.06), WOOD_CEDAR)
		b.rod(Vector3(px + inward * 0.03, 2.82, zc), Vector3(px + inward * 0.28, 2.982, zc), 0.016, WOOD_DARK)

		# 暖灯：吊杆从挑臂底 2.98 接到斗笠灯帽，琥珀发光玻璃外绕细铜护条（只发光材质，不加灯节点）。
		b.rod(Vector3(lx, 2.985, zc), Vector3(lx, 2.865, zc), 0.006, BRONZE)
		b.cyl(Vector3(lx, 2.855, zc), Vector3(0.26, 0.075, 0.26), BRONZE)        # 笠帽下底 y=2.8175
		b.box(Vector3(lx, 2.818, zc), Vector3(0.20, 0.022, 0.20), BRASS)         # 帽下铜盘
		b.cyl(Vector3(lx, 2.723, zc), Vector3(0.158, 0.172, 0.158), AMBER_GLASS) # 灯罩 y∈[2.637,2.809] 顶入铜盘
		b.cyl(Vector3(lx, 2.723, zc), Vector3(0.166, 0.016, 0.166), BRASS)       # 中段细铜箍（外圈凸出）
		b.cyl(Vector3(lx, 2.632, zc), Vector3(0.19, 0.03, 0.19), BRONZE)         # 底托（顶 2.647 包住灯罩底）
		b.ball(Vector3(lx, 2.608, zc), Vector3(0.042, 0.034, 0.042), BRASS)      # 底坠
		for k in 4:
			var a: float = PI * 0.25 + k * PI * 0.5
			b.rod(Vector3(lx + cos(a) * 0.084, 2.645, zc + sin(a) * 0.084), Vector3(lx + cos(a) * 0.084, 2.805, zc + sin(a) * 0.084), 0.005, BRONZE)

	# 松枝串灯：横过椅后 z=-8.40，支点 y=3.04，最低点电线 y=2.64、灯泡底 ≥2.575（满足最低 y2.55）。
	var ga := Vector3(5.70, 3.04, -8.40)
	var gb := Vector3(11.46, 3.04, -8.40)
	# 与两端柱子的短连接线
	b.rod(Vector3(5.66, 3.04, -8.32), ga, 0.006, CORD)
	b.rod(Vector3(11.50, 3.04, -8.32), gb, 0.006, CORD)
	var curve := func(t: float) -> Vector3:
		return ga.lerp(gb, t) + Vector3.DOWN * (0.40 * 4.0 * t * (1.0 - t))
	var segs: int = 28
	var prev: Vector3 = curve.call(0.0)
	for i in range(1, segs + 1):
		var p: Vector3 = curve.call(float(i) / segs)
		b.rod(prev, p, 0.0048, CORD)
		prev = p
	# 松枝小簇：沿线 17 簇，向上/两侧舒展（向下伸展不超过线位 .015，保证整体最低点 ≥2.55）
	for k in 17:
		var t: float = lerpf(0.035, 0.965, float(k) / 16.0)
		var p: Vector3 = curve.call(t)
		for j in 3:
			var ang: float = -0.55 + j * 0.55 + (0.2 if k % 2 == 0 else -0.15)
			var d := Vector3(sin(ang) * 0.6, 0.8, (j - 1) * 0.42).normalized()
			b.cone(p + d * 0.032, Vector3(0.042, 0.085, 0.042), PINE_A if (k + j) % 2 == 0 else PINE_B, Basis(Quaternion(Vector3.UP, d)))
		if k % 3 == 0:
			b.ball(p + Vector3(0.0, 0.028, -0.01), Vector3(0.05, 0.032, 0.045), SNOW_A)
	# 灯串泡：13 盏稀疏分布，挂在细铜灯头上，最低点在抛物线底 2.64 - .063 = 2.577
	for k in 13:
		var t: float = lerpf(0.06, 0.94, float(k) / 12.0)
		var wp: Vector3 = curve.call(t)
		b.cyl(wp + Vector3(0.0, -0.013, 0.0), Vector3(0.02, 0.026, 0.02), BRONZE)
		b.ball(wp + Vector3(0.0, -0.039, 0.0), Vector3(0.044, 0.048, 0.044), GLOW_HONEY if k % 3 != 1 else GLOW_CREAM)


# =====================================================================
# 二、西北单坡雪帽小柴架、可见年轮劈柴、red D 把雪铲、铁提桶
# =====================================================================

static func _woodpile(b, o: Vector3) -> void:
	# 局部坐标 y 相对地面 o.y（=.03），局部 +Z 朝院内（劈柴端面朝 +Z 可见）。
	var p := func(lx: float, ly: float, lz: float) -> Vector3:
		return o + Vector3(lx, ly, lz)
	# 屋顶平面：后沿 local z=-.24, 顶 local y=1.07；前沿 local z=+.26, 顶 local y=.96（世界 z 对应 -8.78..-8.28）
	var p_back := Vector3(0.0, 1.07, -0.24)
	var p_front := Vector3(0.0, 0.96, 0.26)
	var mid_local := (p_back + p_front) * 0.5
	var theta: float = atan2(p_back.y - p_front.y, p_front.z - p_back.z)
	var roof_rot := Basis(Vector3.RIGHT, theta)
	var slope_len: float = (p_front - p_back).length()

	# 四根立柱（前后高度按屋面底精确收口，留 5mm 嵌入椽底）
	for lx in [-0.68, 0.68]:
		for lz in [-0.20, 0.21]:
			var top_y: float = _roof_under_local_y(lz, p_back, p_front)
			b.box(p.call(lx, (0.0 + top_y) * 0.5 - 0.002, lz), Vector3(0.062, top_y + 0.002, 0.062), WOOD_CEDAR)
	# 两侧横档（局部 x=±.68，长度精确嵌在前后立柱内侧面之间，不穿柱）
	for lx in [-0.68, 0.68]:
		for ry in [0.25, 0.80]:
			b.box(p.call(lx, ry, 0.005), Vector3(0.034, 0.042, 0.348), WOOD_CEDAR)
	# 背面两根挡柴横档（贴在后排立柱背面外表面，不嵌入柱体）
	for by in [0.36, 0.70]:
		b.box(p.call(0.0, by, -0.239), Vector3(1.36, 0.05, 0.018), WOOD_DARK)

	# 底部垫木枕（贴雪地面 y_local=0）+ 横梁（承托圆木）
	for sz in [-0.17, 0.18]:
		b.box(p.call(0.0, 0.021, sz), Vector3(1.46, 0.046, 0.06), WOOD_DARK) # 顶 local y=.044
	for bx in [-0.56, -0.19, 0.19, 0.56]:
		b.box(p.call(bx, 0.044 + 0.021, 0.005), Vector3(0.055, 0.042, 0.44), WOOD_CEDAR) # 顶 local y=.086

	# 劈柴堆：轴线沿 Z（年轮端面朝 +Z），5 行各 9 根 + 顶层 5 根；每根带浅色端面、心材年轮、髓心与外圈树皮。
	var rot_z := Basis(Vector3.RIGHT, PI * 0.5)
	for row in 6:
		var count: int = 9 if row < 5 else 5
		var pitch_x: float = 0.134
		for i in count:
			var lx: float = (float(i) - float(count - 1) * 0.5) * pitch_x + (0.008 if row % 2 == 1 and row < 5 else 0.0)
			var ly: float = 0.086 + 0.059 + row * 0.117
			var d: float = 0.108 + 0.009 * (0.5 + 0.5 * sin(float(row * 7 + i) * 2.37))
			var lz_c: float = 0.025
			var log_len: float = 0.38
			b.cyl(p.call(lx, ly, lz_c), Vector3(d, log_len, d), BARK_A if (row + i) % 3 != 0 else BARK_B, rot_z)
			var z_face: float = lz_c + log_len * 0.5 # local z=+.215
			# 端面三层阶梯圆片（顶面依次 +.007 / +.012 / +.016，互不共面）
			b.cyl(p.call(lx, ly, z_face + 0.003), Vector3(d * 0.90, 0.008, d * 0.90), CUT_PALE, rot_z)
			b.cyl(p.call(lx, ly, z_face + 0.009), Vector3(d * 0.60, 0.006, d * 0.60), CUT_HEART, rot_z)
			b.cyl(p.call(lx, ly, z_face + 0.014), Vector3(d * 0.25, 0.004, d * 0.25), CUT_PITH, rot_z)
			# 外圈径向干燥裂口（位于心材环外的浅材带，不穿心材环）
			var ca: float = float((row * 5 + i * 3) % 11) * 0.57
			var dir2 := Vector3(cos(ca), sin(ca), 0.0)
			var cc: Vector3 = p.call(lx, ly, z_face + 0.0075) + dir2 * (d * 0.38)
			b.box(cc, Vector3(d * 0.14, 0.004, 0.003), BARK_B, rot_z * Basis(Vector3.FORWARD, ca))

	# 四根斜椽（顶面贴屋面板底 local normal -0.03，外两根正对前后立柱）+ 屋面板 + 厚雪帽与起伏雪丘
	# 中心点计算：mid_local + 沿屋面法线偏移（roof_rot * 法向向量），保证斜面层层贴合。
	for rx in [-0.68, -0.23, 0.23, 0.68]:
		var rc: Vector3 = mid_local + Vector3(rx, 0.0, 0.0) + roof_rot * Vector3(0.0, -0.055, 0.0)
		b.box(o + rc, Vector3(0.052, 0.05, slope_len + 0.02), WOOD_DARK, roof_rot)
	var deck_c: Vector3 = o + mid_local + roof_rot * Vector3(0.0, -0.015, 0.0)
	b.box(deck_c, Vector3(1.62, 0.03, slope_len + 0.03), WOOD_CEDAR, roof_rot)
	# 雪帽主体（厚 .068，底面嵌屋面板顶 3mm）
	var snow_c: Vector3 = o + mid_local + roof_rot * Vector3(0.0, 0.034 - 0.003, 0.0)
	b.soft(snow_c, Vector3(1.66, 0.068, slope_len + 0.055), SNOW_B, roof_rot)
	# 雪帽上错落小圆雪包（底嵌入雪帽顶面内，沿斜面法线叠放，不悬空）
	for i in 7:
		var lx: float = -0.68 + i * 0.225
		var along: float = 0.06 if i % 2 == 0 else -0.09
		var lump_c: Vector3 = o + mid_local + roof_rot * Vector3(lx, 0.062, along)
		b.ball(lump_c, Vector3(0.26, 0.052, 0.20), SNOW_A, roof_rot)

	_snow_shovel(b, o)
	_iron_bucket(b, o + Vector3(0.92, 0.0, -0.19))


static func _roof_under_local_y(lz: float, pb: Vector3, pf: Vector3) -> float:
	# 屋面顶面 local y(z) = pb.y + (lz - pb.z) * (pf.y - pb.y)/(pf.z - pb.z)
	var slope: float = (pf.y - pb.y) / (pf.z - pb.z)
	var deck_y: float = pb.y + (lz - pb.z) * slope
	# 椽底在屋面顶面法向 -0.08（板厚 .03 + 椽厚 .05），固定 lz 处竖向落差为 .08/cos(theta)，再加 .005 使柱顶嵌入椽底
	return deck_y - 0.08 * sqrt(1.0 + slope * slope) + 0.005


static func _snow_shovel(b, o: Vector3) -> void:
	# 靠在柴架右侧：铲头平放雪地面（底 y=o.y），木杆斜倚右侧横档外表面，顶端红色 D 把（D 面平行于侧档，不横插侧档）。
	var blade_c := Vector3(o.x + 0.94, o.y + 0.008, o.z + 0.06)
	b.box(blade_c, Vector3(0.24, 0.016, 0.25), STEEL)
	b.box(blade_c + Vector3(-0.116, 0.014, 0.0), Vector3(0.012, 0.024, 0.24), IRON_MID)
	b.box(blade_c + Vector3(0.116, 0.014, 0.0), Vector3(0.012, 0.024, 0.24), IRON_MID)
	b.box(blade_c + Vector3(0.0, 0.022, 0.122), Vector3(0.236, 0.042, 0.012), STEEL, Basis(Vector3.RIGHT, -0.38))
	# 木杆与杆套：下端插在铲面后部杆套，上端落在右侧横档外表面（local x=.697 + 杆半径 .013 = .710）
	var s0 := Vector3(blade_c.x - 0.02, blade_c.y + 0.01, blade_c.z - 0.075)
	var s1: Vector3 = o + Vector3(0.710, 0.79, 0.01)
	b.cyl(s0 + Vector3(0.0, 0.022, 0.0), Vector3(0.032, 0.055, 0.032), IRON_DARK)
	b.rod(s0, s1, 0.013, "wd49c78")
	var dir: Vector3 = (s1 - s0).normalized()
	b.rod(s1 - dir * 0.12, s1 - dir * 0.10, 0.0145, RED_PAINT)
	# Red D 把：梯形扩张 + 两侧 + 加粗横握把（局部 +Z 方向展开，整把贴在侧档外侧平面）
	var side_u := Vector3(0.0, 0.0, 1.0)
	var pts: Array[Vector3] = [
		s1,
		s1 + dir * 0.028 - side_u * 0.054,
		s1 + dir * 0.095 - side_u * 0.048,
		s1 + dir * 0.095 + side_u * 0.048,
		s1 + dir * 0.028 + side_u * 0.054,
	]
	for i in 4:
		b.rod(pts[i], pts[i + 1], 0.0135 if i == 2 else 0.010, RED_PAINT)
	b.ball(pts[1], Vector3.ONE * 0.022, RED_PAINT)
	b.ball(pts[4], Vector3.ONE * 0.022, RED_PAINT)


static func _iron_bucket(b, base: Vector3) -> void:
	# 铁提桶：底贴雪面 o.y（嵌 2mm 防滑），两段圆筒收分感 + 宽口铜铁箍 + 深色桶口与铁提梁。
	var c := Vector3(base.x, base.y, base.z)
	b.cyl(c + Vector3(0.0, 0.065 - 0.002, 0.0), Vector3(0.166, 0.134, 0.166), IRON_MID)
	b.cyl(c + Vector3(0.0, 0.175, 0.0), Vector3(0.19, 0.092, 0.19), STEEL)
	b.cyl(c + Vector3(0.0, 0.222, 0.0), Vector3(0.204, 0.024, 0.204), IRON_MID) # 桶口圈顶 local y=.234
	b.cyl(c + Vector3(0.0, 0.224, 0.0), Vector3(0.18, 0.006, 0.18), IRON_DARK)   # 深口内面（顶 .227 < 桶圈顶 .234）
	# 提梁耳
	for sx in [-0.105, 0.105]:
		b.cyl(c + Vector3(sx, 0.222, 0.0), Vector3(0.028, 0.018, 0.028), IRON_DARK, Basis(Vector3.FORWARD, PI * 0.5))
	# 半圆铁提梁（7 段圆杆折弧，两端落在耳轴上；略向一侧倾斜像随手靠放）
	var prev: Vector3 = c + Vector3(-0.105, 0.222, 0.0)
	for k in range(1, 9):
		var a: float = PI - float(k) * PI / 8.0
		var p: Vector3 = c + Vector3(cos(a) * 0.105, 0.222 + sin(a) * 0.105, 0.018 * sin(a * 0.5))
		b.rod(prev, p, 0.0045, IRON_DARK)
		prev = p


# =====================================================================
# 三、木凳两端、柴架周边与草坪后沿的小雪堆、细草与红果（全部雪堆顶 ≤.13，中央草坪零凸起）
# =====================================================================

static func _edge_details(b) -> void:
	# 木凳两端（严格在 x5.52..11.65 z-8.48..-7.21 内，草坪顶 .075 上）
	_snow_drift(b, Vector3(5.63, LAWN_Y, -7.52), 0.10, 0.09, 0.04)
	_grass_berries(b, Vector3(5.59, LAWN_Y, -7.86), true)
	_snow_drift(b, Vector3(11.53, LAWN_Y, -7.62), 0.10, 0.09, 0.04)
	_grass_berries(b, Vector3(11.57, LAWN_Y, -7.98), true)

	# 柴架周边（原雪地 y=.03 上，左侧贴空档、避开工具与雪灌木）
	_snow_drift(b, Vector3(1.11, SNOW_Y, -8.40), 0.085, 0.11, 0.05)
	_grass_berries(b, Vector3(1.11, SNOW_Y, -8.56), false)
	_snow_drift(b, Vector3(1.12, SNOW_Y, -8.70), 0.08, 0.09, 0.045)

	# 草坪后沿（凳外两侧草坪顶 .075 上，z≤-8.26 位于可通行北界以北；雪堆顶最高 .12 < .13）
	_snow_drift(b, Vector3(12.10, LAWN_Y, -8.40), 0.15, 0.11, 0.04)
	_grass_berries(b, Vector3(12.28, LAWN_Y, -8.35), true)
	_snow_drift(b, Vector3(12.96, LAWN_Y, -8.38), 0.12, 0.10, 0.036)
	_grass_berries(b, Vector3(12.96, LAWN_Y, -8.33), true)
	_snow_drift(b, Vector3(5.23, LAWN_Y, -8.40), 0.14, 0.11, 0.042)
	_grass_berries(b, Vector3(5.24, LAWN_Y, -8.30), true)


static func _snow_drift(b, c: Vector3, rx: float, rz: float, h: float) -> void:
	# 三枚扁椭圆软雪堆错叠成不规则轮廓；底嵌承托面，草坪上最高顶约 .117m（< .13 上限）。
	var p1 := Vector3(c.x, c.y + h * 0.5 - 0.003, c.z)
	b.ball(p1, Vector3(rx * 2.0, h + 0.006, rz * 2.0), SNOW_A)
	b.ball(Vector3(c.x + rx * 0.42, c.y + h * 0.36, c.z - rz * 0.22), Vector3(rx * 1.15, h * 0.82, rz * 1.2), SNOW_B)
	b.ball(Vector3(c.x - rx * 0.38, c.y + h * 0.30, c.z + rz * 0.30), Vector3(rx * 0.95, h * 0.68, rz * 0.95), SNOW_A)


static func _grass_berries(b, base: Vector3, with_berries: bool) -> void:
	# 细草簇：5 根向外微倾的细锥草叶，底部嵌地 4mm，高 .08-.14m（冬草高度，不挡视线）。
	for i in 5:
		var a: float = i * TAU / 5.0 + base.x * 1.7
		var d := Vector3(cos(a) * 0.32, 1.0, sin(a) * 0.32).normalized()
		var h: float = 0.095 + 0.032 * (0.5 + 0.5 * sin(i * 2.1 + base.z * 3.0))
		var root := Vector3(base.x + cos(a) * 0.016, base.y + h * 0.5 - 0.004, base.z + sin(a) * 0.016)
		b.cone(root, Vector3(0.014, h, 0.014), GRASS_SAGE if i % 2 == 0 else GRASS_STRAW, Basis(Quaternion(Vector3.UP, d)))
	if not with_berries:
		# 不加红果时只留一小丛贴雪细枝（底端嵌雪 2mm）
		b.rod(base + Vector3(-0.03, -0.002, 0.02), base + Vector3(0.04, 0.05, -0.02), 0.004, WOOD_DARK)
		return
	# 红果枝：一小段斜立细枝 + 两枚小叶 + 3 颗小红果（果球贴枝端，不悬空）
	var top: Vector3 = base + Vector3(0.018, 0.105, -0.012)
	b.rod(base + Vector3(-0.01, -0.003, 0.01), top, 0.0045, WOOD_DARK)
	b.box(base + Vector3(0.016, 0.068, -0.008), Vector3(0.042, 0.008, 0.022), PINE_B, Basis(Vector3.UP, 0.5))
	b.box(base + Vector3(-0.006, 0.052, 0.012), Vector3(0.036, 0.008, 0.020), PINE_A, Basis(Vector3.UP, -0.6))
	for off in [Vector3(0.0, 0.006, 0.0), Vector3(0.024, -0.018, 0.012), Vector3(-0.022, -0.022, -0.006)]:
		var bc: Vector3 = top + off
		# 每颗果由短果梗接在主枝梢附近，底嵌枝/果，保证不悬空
		b.rod(top - Vector3(0.0, 0.018, 0.0), bc, 0.0028, WOOD_DARK)
		b.ball(bc, Vector3(0.026, 0.026, 0.026), BERRY_RED)
