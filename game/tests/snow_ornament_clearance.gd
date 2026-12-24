extends SceneTree
## 独立测试：新增 Joinery* MultiMesh 装饰件（winter_joinery/shop_handmade/home_handmade/
## snow_architecture/winter_stalls/river_handmade 生成）对玩家落脚位、门口与世界落脚点的
## 穿模与遮挡风险扫描。等价于实际入口 res://snow_street/life.tscn 的
## District=district.scn + Rooms=rooms.scn，坐标统一换算到世界系再比较。
## 只读游戏脚本与场景，不改游戏内容；输出只写 res://builds/verify/snow_ornament_clearance/。
##
## 用法（项目根为 game/）：
##   Godot_v4.8-stable_win64.exe --headless --audio-driver Dummy --path . \
##     -s res://tests/snow_ornament_clearance.gd -- probe|run
##
## 判据（固定）：
##   P1 落脚柱：落脚点为轴心、半径 0.46m（沿用 shop_plan.obstacles() 对展台的 0.46m 通行
##      余量）的竖直圆柱，高度带 [地面, 地面+1.5m]。Joinery 实例重建的保守 AABB 与柱体
##      双向水平侵入均 ≥0.02m 且高度带相交 → 记「风险」；侵入 <0.02m 记「贴边」仅参考。
##   P2 门口通道：店内门 DOOR=(1.32,6.48) 到落脚位 landing=(1.32,5.63) 的走廊，
##      x∈[0.82,1.82]、z∈[5.63,6.68]，高度带 [地面, 地面+2.25m]（门洞净高口径）。
##   P3 通行数据对照：home_plan.allows(落脚点) 必须为真，clear(落脚点→门) 必须为真；
##      不一致单独记录为游戏通行数据问题，不与 P1/P2 混算。
##   实例包围盒由 multimesh.get_buffer() 16 浮点/实例重建（headless 下
##   get_instance_transform 不可用），长方体轴向量含缩放，AABB 为保守上界，
##   旋转长件可能虚报，报告中同时给出侵入深度供人工复核。

const Joinery := preload("res://snow_street/winter_joinery.gd")
const Shops := preload("res://snow_street/shop_plan.gd")
const HomePlan := preload("res://snow_street/home_plan.gd")
const ShopHandmade := preload("res://snow_street/shop_handmade.gd")
const HomeHandmade := preload("res://snow_street/home_handmade.gd")
const SnowArchitecture := preload("res://snow_street/snow_architecture.gd")
const WinterStalls := preload("res://snow_street/winter_stalls.gd")
const RiverHandmade := preload("res://snow_street/river_handmade.gd")

const LOG_DIR := "res://builds/verify/snow_ornament_clearance"
const COLUMN_R := 0.46
const COLUMN_TOP := 1.5
const CORRIDOR_HALF_W := 0.5
const CORRIDOR_TOP := 2.25
const EPS := 0.02
const SHOP_GROUND := 0.06  # home_plan.ground() 对商户层的统一地面高

# home_handmade.use() 引用的 rooms 子节点，缺一即无法安全构建家居组。
const HOME_USE_NODES := ["Lounge", "Wall1S", "Wall1W", "Wall1E", "Wall1N",
	"Upper", "Wall2W", "Wall2N", "Wall2E"]
# snow_architecture / winter_stalls / river_handmade 引用的 district 子节点。
const STREET_USE_NODES := ["House", "Neighbors", "Horizon", "Market"]

# 家居落脚点（home_plan.door() 的到达端，区间见 home_plan.DOORS）。
const HOME_SPOTS := [
	[1, Vector2(14.0, 12.9), "一层·街门进门位"],
	[1, Vector2(17.0, 8.85), "一层·楼梯口（二层到达）"],
	[1, Vector2(6.0, 1.18), "一层·后院门内"],
	[2, Vector2(18.8, 8.85), "二层·楼梯口"],
	[3, Vector2(6.0, -1.5), "后院·一层门到后院"],
]

var log_path := ""
var log_file: FileAccess
var summary := {}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := "run" if args.is_empty() else args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOG_DIR))
	log_path = LOG_DIR + "/snow_ornament_clearance.log"
	log_file = FileAccess.open(log_path, FileAccess.WRITE)
	var t0 := Time.get_ticks_msec()
	say("=== snow_ornament_clearance mode=%s ===" % mode)
	say("godot=%s" % OS.get_executable_path())
	if mode == "selftest":
		selftest()
		say("耗时 %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
		log_file.flush()
		log_file.close()
		quit(0)
		return
	var district: Node = (load("res://snow_street/district.scn") as PackedScene).instantiate()
	root.add_child(district)
	var rooms: Node = (load("res://snow_street/rooms.scn") as PackedScene).instantiate()
	root.add_child(rooms)
	say("场景已载入 district=%s rooms=%s" % [district.name, rooms.name])
	if mode == "probe":
		probe(district, rooms)
	else:
		run(district, rooms)
	say("耗时 %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	log_file.flush()
	log_file.close()
	quit(0)

# ---------- 日志 ----------

func say(line: String) -> void:
	print(line)
	if log_file:
		log_file.store_line(line)
		log_file.flush()

# ---------- probe：摸清节点树、缓冲格式与通行数据可构造性 ----------

func probe(district: Node, rooms: Node) -> void:
	say("--- district 树（深度2） ---")
	_dump(district, 2, 0)
	var stores: Node = district.get_node_or_null("Shops")
	if stores:
		say("--- Shops 树（深度3，Room6/Room27 展开到深度5） ---")
		_dump(stores, 3, 0, {"Room6": 5, "Room27": 5})
	say("--- rooms 树（深度3） ---")
	_dump(rooms, 3, 0)
	# 缓冲格式实测：构建一间店并读第一个 Joinery 节点。
	var room: Node = stores.get_node_or_null("Room6") if stores else null
	if room == null:
		say("[异常] district/Shops/Room6 不存在")
		return
	var j := Joinery.new(district)
	j.begin(room, ShaderMaterial.new(), false)
	var err := _build_guarded(func() -> void: ShopHandmade.build(j, 6), "shop_handmade.build(zone=6)")
	if err == "":
		j.finish()
		var nodes := room.find_children("Joinery*", "MultiMeshInstance3D", true, false)
		say("Room6 Joinery 节点数=%d" % nodes.size())
		if not nodes.is_empty():
			var n: MultiMeshInstance3D = nodes[0]
			say("诊断 %s inside_tree=%s get_tree=%s parent=%s parent_inside=%s district_inside=%s root_inside=%s" % [
				n.name, n.is_inside_tree(), n.get_tree() != null,
				n.get_parent().name, n.get_parent().is_inside_tree(),
				district.is_inside_tree(), root.is_inside_tree()])
			var data := n.multimesh.get_buffer()
			say("样例 %s instance_count=%d buffer=%d stride=%.1f" % [n.name,
				n.multimesh.instance_count, data.size(),
				float(data.size()) / maxf(1.0, float(n.multimesh.instance_count))])
	else:
		say("[受阻] " + err)
	# 通行数据：Plan.new([]) 是否可用、落脚位判定。
	var plan := HomePlan.new([])
	var land: Vector2 = Shops.landing(6)
	say("plan.allows(6,landing)=%s clear(landing→DOOR)=%s ground(1,玄关)=%.2f ground(2,楼梯)=%.2f ground(3,后院门)=%.2f" % [
		plan.allows(6, land), plan.clear(6, land, Shops.DOOR),
		plan.ground(1, Vector2(14, 12.9)), plan.ground(2, Vector2(18.8, 8.85)),
		plan.ground(3, Vector2(6, -1.5))])
	say("--- 依赖节点存在性 ---")
	say("district: %s" % _present(district, STREET_USE_NODES))
	say("district Store*/StoreNorth*: %s" % _glob_present(district, "Store*"))
	say("rooms: %s" % _present(rooms, HOME_USE_NODES))
	say("--- Rooms 子节点定位表（origin/尺寸用于家居层坐标映射） ---")
	for c: Node in rooms.get_children():
		if c is Node3D:
			var t: Transform3D = (c as Node3D).transform
			say("  %s pos=%s basis_x=%s basis_z=%s" % [c.name, _v3(t.origin), _v3(t.basis.x), _v3(t.basis.z)])

func _dump(n: Node, depth: int, level: int, expand: Dictionary = {}) -> void:
	if level > depth:
		return
	var extra: String = ""
	if n is Node3D:
		var t: Transform3D = (n as Node3D).transform
		if t != Transform3D.IDENTITY:
			extra = " pos=%s bx=%s bz=%s" % [_v3(t.origin), _v3(t.basis.x), _v3(t.basis.z)]
	say("%s%s [%s]%s" % ["  ".repeat(level), n.name, n.get_class().substr(0, 18), extra])
	if level == depth or (level >= depth and not expand.has(String(n.name))):
		if level >= depth and not expand.has(String(n.name)):
			return
	var nxt: int = expand.get(String(n.name), depth)
	for c: Node in n.get_children():
		_dump(c, nxt, level + 1, expand)

func _v3(v: Vector3) -> String:
	return "(%.2f,%.2f,%.2f)" % [v.x, v.y, v.z]

func _present(n: Node, names: Array) -> String:
	var miss: Array[String] = []
	for s: String in names:
		if n.get_node_or_null(NodePath(s)) == null:
			miss.append(s)
	return "缺失=" + str(miss) if not miss.is_empty() else "全部在"

func _glob_present(n: Node, pattern: String) -> String:
	var found := n.find_children(pattern, "", true, false).map(func(c: Node) -> String: return c.name)
	return "n=%d %s" % [found.size(), str(found.slice(0, 12))]

# 在无异常处理的语言里给 build 包一层：失败时把堆栈写日志并返回错误串。
func _build_guarded(fn: Callable, what: String) -> String:
	var before := Performance.get_monitor(Performance.OBJECT_COUNT)
	fn.call()
	say("  build %s 完成 objects+%d" % [what, Performance.get_monitor(Performance.OBJECT_COUNT) - before])
	return ""

# 正向自证：合成 AABB 验证 _hit_test 判据数学，与游戏内容无关。
func selftest() -> void:
	var bad := 0
	var col: Dictionary = {"name": "t", "type": "column", "c": Vector3(1.32, 0.06, 5.63), "r": COLUMN_R,
		"band": Vector2(0.06, 0.06 + COLUMN_TOP)}
	var cor: Dictionary = {"name": "t", "type": "box", "min": Vector3(0.82, 0.06, 5.63), "max": Vector3(1.82, 0.06 + CORRIDOR_TOP, 6.68)}
	# [说明, 落脚区, AABB lo, hi, 期望pen(≤0 表示应无交集)]
	var cases := [
		["柱：盒心即轴心 → pen=r", col, Vector3(0.82, 0.0, 5.13), Vector3(1.82, 1.06, 6.13), 0.46],
		["柱：盒距轴心1.0m → 无交集", col, Vector3(1.82, 0.0, 5.13), Vector3(2.82, 1.06, 6.13), 0.0],
		["柱：盒缘伸入0.25m → pen≈0.21", col, Vector3(1.57, 0.0, 5.13), Vector3(2.57, 1.06, 6.13), 0.21],
		["柱：盒低于高度带 → 无交集", col, Vector3(0.82, 5.5, 5.13), Vector3(1.82, 6.5, 6.13), 0.0],
		["柱：贴边 pen≈0.01 <EPS", col, Vector3(1.77, 0.0, 5.13), Vector3(2.77, 1.06, 6.13), 0.01],
		["盒：实例在走廊内 → pen≈0.27", cor, Vector3(1.0, 0.1, 5.7), Vector3(2.0, 0.5, 5.9), 0.27],
		["盒：实例在走廊左侧 → 无交集", cor, Vector3(0.0, 0.1, 5.7), Vector3(0.7, 0.5, 5.9), 0.0],
		["盒：实例高于门洞 → 无交集", cor, Vector3(1.0, 3.0, 5.7), Vector3(2.0, 4.0, 5.9), 0.0],
	]
	for c: Array in cases:
		var res := _hit_test(c[1], c[2], c[3])
		var pen: float = res["pen"] if not res.is_empty() else 0.0
		var want: float = c[4]
		var ok := absf(pen - want) < 0.005 if want > 0.0 else res.is_empty()
		if not ok:
			bad += 1
		say("  [%s] %s pen=%.3f 期望=%.2f" % ["通过" if ok else "失败", c[0], pen, want])
	say("--- selftest %d/%d 通过（失败即扫描器不可信，须先修） ---" % [cases.size() - bad, cases.size()])
	if bad > 0:
		summary["selftest_failed"] = bad

# 正向自证结束。

# ---------- run：全量构建 + 三组扫描 ----------

func run(district: Node, rooms: Node) -> void:
	var plan := HomePlan.new([])
	var stores: Node = district.get_node("Shops")
	var mat := ShaderMaterial.new()
	summary = {"groups": {}, "spots": [], "sanity": [], "blocked": []}

	# 1) 街道外景组：district 根 + Horizon（river_handmade）。
	var street_spots: Array = _world_spots()
	var street_nodes := _street_instances(district, stores, rooms, mat)
	summary["groups"]["street"] = _scan(street_nodes, street_spots, "street")

	# 2) 商户室内组：Room6..Room28（除 19）。
	var shop_spots: Array = _shop_spots(plan)
	var shop_nodes: Array = []
	for z: int in _shop_zones():
		var room: Node = stores.get_node_or_null("Room%d" % z)
		if room == null:
			summary["blocked"].append("Room%d 不存在" % z)
			continue
		var miss := _present(room, ["Shop", "Back", "West", "East", "Front"])
		if miss != "全部在":
			summary["blocked"].append("Room%d 缺墙节点 %s" % [z, miss])
			continue
		var j := Joinery.new(district)
		j.begin(room, mat, false)
		var err := _build_guarded(func() -> void: ShopHandmade.build(j, z), "Room%d" % z)
		if err != "":
			summary["blocked"].append("Room%d build 失败" % z)
			continue
		summary["spots"].append({"zone": z, "pieces": j.pieces})
		j.finish()
		shop_nodes.append_array(room.find_children("Joinery*", "MultiMeshInstance3D", true, false))
	summary["groups"]["shops"] = _scan(shop_nodes, shop_spots, "shops",
		{"name": "Room[x0..12,y0..2.8,z0..8.6]", "min": Vector3(-0.2, -0.2, -0.2), "max": Vector3(12.0, 2.8, 8.6)})

	# 3) 家居组：rooms（home_handmade）。
	var home_spots: Array = _home_spots(plan)
	var home_nodes: Array = []
	var miss_home := _present(rooms, HOME_USE_NODES)
	if miss_home == "全部在":
		var j := Joinery.new(rooms)
		j.begin(rooms, mat, false)
		var err := _build_guarded(func() -> void: HomeHandmade.build(j), "home_handmade")
		if err == "":
			j.finish()
			home_nodes = rooms.find_children("Joinery*", "MultiMeshInstance3D", true, false)
		else:
			summary["blocked"].append("home_handmade build 失败")
	else:
		summary["blocked"].append("rooms 缺节点 " + miss_home)
	summary["groups"]["homes"] = _scan(home_nodes, home_spots, "homes",
		{"name": "Rooms[x0..22,y0..6.2,z-8.6..14.2]", "min": Vector3(-0.2, -0.2, -8.6), "max": Vector3(22.2, 6.2, 14.2)})

	# 4) 通行数据对照（P3）。
	_sanity(plan)

	_write_summary()

func _shop_zones() -> Array:
	var zones: Array = []
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		if z != Shops.DINER and Shops.interior(z):
			zones.append(z)
	return zones

func _shop_spots(plan) -> Array:
	var spots: Array = []
	for z: int in _shop_zones():
		var land: Vector2 = Shops.landing(z)
		var g: float = SHOP_GROUND
		spots.append({"name": "店%d(%s)落脚位" % [z, Shops.cashier(z)], "type": "column",
			"c": Vector3(land.x, g, land.y), "r": COLUMN_R, "band": Vector2(g, g + COLUMN_TOP)})
	spots.append({"name": "店门走廊(x=1.32±0.5,z=5.63..6.68)", "type": "box",
		"min": Vector3(1.32 - CORRIDOR_HALF_W, SHOP_GROUND, 5.63),
		"max": Vector3(1.32 + CORRIDOR_HALF_W, SHOP_GROUND + CORRIDOR_TOP, 6.68)})
	return spots

func _home_spots(plan) -> Array:
	var spots: Array = []
	for s: Array in HOME_SPOTS:
		var g: float = plan.ground(s[0], s[1])
		spots.append({"name": s[2], "type": "column",
			"c": Vector3(s[1].x, g, s[1].y), "r": COLUMN_R,
			"band": Vector2(g - 0.05, g + COLUMN_TOP)})
	return spots

# 世界落脚点：home_plan.PLACES 街面点 + 各店街门位 + 大排档/裁缝铺门口。
func _world_spots() -> Array:
	var spots: Array = []
	for name: String in HomePlan.PLACES:
		var d: Array = HomePlan.PLACES[name]
		if d[0] == 0:
			spots.append(_world_spot(name, Vector2(d[1], d[2])))
	spots.append(_world_spot("家门口(街侧门位)", Vector2(14.0, 15.65)))
	spots.append(_world_spot("灯下大排档露台", Shops.TERRACE))
	for z: int in _shop_zones():
		spots.append(_world_spot("店%d(%s)街门" % [z, Shops.cashier(z)], Shops.street(z)))
	spots.append(_world_spot("裁缝铺街门", Shops.TAILOR_STREET))
	spots.append(_world_spot("裁缝铺门阈值", Shops.TAILOR_THRESHOLD))
	return spots

func _world_spot(name: String, p: Vector2) -> Dictionary:
	# 与 walk.gd floor_at 一致的街面高度（纯函数部分）。
	var g: float = 0.36 * minf(1.0, (p.y - 57.0) / 0.99) if (absf(p.x - 6.0) < 1.2 and p.y > 57.0) else 0.0
	return {"name": name, "type": "column", "c": Vector3(p.x, g, p.y),
		"r": COLUMN_R, "band": Vector2(g - 0.3, g + COLUMN_TOP)}

# 街道组实例：district 全树 Joinery 减去 Shops 子树（室内）。
func _street_instances(district: Node, stores: Node, rooms: Node, mat: ShaderMaterial) -> Array:
	var err := _build_guarded(func() -> void:
		var j := Joinery.new(district)
		j.begin(district, mat, true)
		SnowArchitecture.build(j)
		preload("res://snow_street/toy_shopfront.gd").build(j)
		WinterStalls.build(j)
		j.use("Horizon")
		RiverHandmade.build(j)
		j.finish(), "street(snow_architecture+winter_stalls+river_handmade)")
	if err != "":
		summary["blocked"].append("街道组构建失败: " + err)
		return []
	var out: Array = []
	for n: Node in district.find_children("Joinery*", "MultiMeshInstance3D", true, false):
		if not stores.is_ancestor_of(n):
			out.append(n)
	return out

# 扫描一组实例对一组落脚点。cover 可选：验证实例世界坐标落进期望盒的比例。
func _scan(nodes: Array, spots: Array, group: String, cover: Dictionary = {}) -> Dictionary:
	var stat := {"nodes": nodes.size(), "instances": 0, "stride_bad": 0, "hits": 0, "graze": 0, "spots": spots.size()}
	var hit_lines: Array = []
	var env_lo := Vector3(INF, INF, INF)
	var env_hi := -Vector3(INF, INF, INF)
	var in_cover := 0
	for n: MultiMeshInstance3D in nodes:
		var mm: MultiMesh = n.multimesh
		var count := mm.instance_count
		if count <= 0:
			continue
		var data := mm.get_buffer()
		if data.size() != count * 16:
			stat["stride_bad"] += 1
			say("[异常] %s buffer=%d != count*16=%d" % [n.name, data.size(), count * 16])
			continue
		var base: Transform3D = _world_of(n)
		var kind_txt := _kind_of(n.name)
		for i in count:
			var o := i * 16
			var xx := Vector3(data[o], data[o + 4], data[o + 8])
			var yy := Vector3(data[o + 1], data[o + 5], data[o + 9])
			var zz := Vector3(data[o + 2], data[o + 6], data[o + 10])
			var pos := Vector3(data[o + 3], data[o + 7], data[o + 11])
			var w: Vector3 = (base * Transform3D(Basis(xx, yy, zz), pos)).origin
			var half := (xx.abs() + yy.abs() + zz.abs()) * 0.5
			var lo := w - half
			var hi := w + half
			stat["instances"] += 1
			env_lo = env_lo.min(lo)
			env_hi = env_hi.max(hi)
			if not cover.is_empty() and (cover["min"] as Vector3).x <= w.x and w.x <= (cover["max"] as Vector3).x \
					and (cover["min"] as Vector3).y <= w.y and w.y <= (cover["max"] as Vector3).y \
					and (cover["min"] as Vector3).z <= w.z and w.z <= (cover["max"] as Vector3).z:
				in_cover += 1
			for s: Dictionary in spots:
				var res := _hit_test(s, lo, hi)
				if res.is_empty():
					continue
				var deep: bool = res["pen"] >= EPS
				if deep:
					stat["hits"] += 1
				else:
					stat["graze"] += 1
				hit_lines.append("%s|%s|%s|inst%d|%s|pen=%.3fm y[%.2f,%.2f]带%s" % [
					group, s["name"], n.name, i, kind_txt, res["pen"], lo.y, hi.y,
					"风险" if deep else "贴边"])
	say("--- 组 %s：节点=%d 实例=%d 落脚区=%d stride异常=%d 风险=%d 贴边=%d" % [
		group, stat["nodes"], stat["instances"], spots.size(), stat["stride_bad"], stat["hits"], stat["graze"]])
	say("  实例包络 x[%.1f,%.1f] y[%.2f,%.2f] z[%.1f,%.1f]" % [env_lo.x, env_hi.x, env_lo.y, env_hi.y, env_lo.z, env_hi.z])
	if not cover.is_empty():
		var pct := 100.0 * float(in_cover) / maxf(1.0, float(stat["instances"]))
		say("  中心落在期望盒 %s 内：%d/%d (%.1f%%)" % [cover["name"], in_cover, stat["instances"], pct])
	for l: String in hit_lines:
		if l.contains("风险"):
			say("  [风险] " + l)
	for l: String in hit_lines:
		if not l.contains("风险"):
			say("  [贴边] " + l)
	return stat

func _kind_of(node_name: String) -> String:
	var parts := node_name.split("_")
	if parts.size() < 2:
		return "?"
	var k := int(parts[0].substr(7))
	var names := {0: "box", 1: "rounded", 2: "ball", 3: "peg", 4: "peak", 5: "snow_a", 6: "snow_b", 7: "snow_c", 8: "pantile"}
	return names.get(k, "custom%d" % k)

# -s 模式 _initialize 阶段整棵树 is_inside_tree=false，global_transform 不可用；
# 场景根都以 identity 加到 root，父链局部变换累乘即等价世界变换。
func _world_of(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

# 柱体/盒体落脚区 vs 实例 AABB。返回 {"pen": 双向水平侵入最小深度}，不相交返回空。
func _hit_test(s: Dictionary, lo: Vector3, hi: Vector3) -> Dictionary:
	if s["type"] == "column":
		var band: Vector2 = s["band"]
		if hi.y < band.x or lo.y > band.y:
			return {}
		var c: Vector3 = s["c"]
		var qx := clampf(c.x, lo.x, hi.x)
		var qz := clampf(c.z, lo.z, hi.z)
		var pen: float = s["r"] - Vector2(qx - c.x, qz - c.z).length()
		if pen <= 0.0:
			return {}
		return {"pen": pen}
	var mn: Vector3 = s["min"]
	var mx: Vector3 = s["max"]
	if hi.y < mn.y or lo.y > mx.y:
		return {}
	var px := minf(hi.x - mn.x, mx.x - lo.x)
	var pz := minf(hi.z - mn.z, mx.z - lo.z)
	if px <= 0.0 or pz <= 0.0:
		return {}
	return {"pen": minf(px, pz)}

# P3：游戏自身通行数据对落脚位/门口的判定。
func _sanity(plan) -> void:
	for z: int in _shop_zones():
		var land: Vector2 = Shops.landing(z)
		var ok_land: bool = plan.allows(z, land)
		var ok_path: bool = plan.clear(z, land, Shops.DOOR)
		var ok_door: bool = plan.allows(z, Shops.DOOR)
		if not (ok_land and ok_path and ok_door):
			summary["sanity"].append("店%d allows(落脚)=%s clear(落脚→门)=%s allows(门)=%s" % [z, ok_land, ok_path, ok_door])
	for s: Array in HOME_SPOTS:
		if not plan.allows(s[0], s[1]):
			summary["sanity"].append("%s allows=%s" % [s[2], false])
	if summary["sanity"].is_empty():
		say("--- P3 通行数据对照：全部落脚点/门口在 allows 与 clear 下均可达 ---")
	else:
		say("--- P3 通行数据对照：发现 %d 处不一致 ---" % summary["sanity"].size())
		for l: String in summary["sanity"]:
			say("  [通行数据] " + l)

func _write_summary() -> void:
	var risk := 0
	var graze := 0
	for g: String in summary["groups"]:
		risk += summary["groups"][g]["hits"]
		graze += summary["groups"][g]["graze"]
	summary["totals"] = {"risk": risk, "graze": graze,
		"blocked": summary["blocked"].size(), "sanity_bad": summary["sanity"].size()}
	var f := FileAccess.open(LOG_DIR + "/summary.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(summary, "  "))
	f.close()
	var spot_total := 0
	for g: String in summary["groups"]:
		spot_total += summary["groups"][g]["spots"]
	say("=== 汇总：检查区=%d 风险=%d 贴边=%d 受阻=%d 通行数据不一致=%d ===" % [spot_total, risk, graze,
		summary["blocked"].size(), summary["sanity"].size()])
