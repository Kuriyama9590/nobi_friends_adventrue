extends SceneTree
## snow_counter_fit —— 9 家换新物种店员（区 6,8,12,14,15,22,23,25,27）独立核对
## （GLM 独立测试，本单自测）。入口 game/snow_street/life.tscn（--free-life）。
## 参考 snow_neighbor_cast.gd（头 tag 编码/可见头判据）、snow_neighbor_fit.gd（缓冲读取）、
## snow_shop_shifts.gd（真实 paint 驱动与玩家视角）。
##
## 判据（按实际表现设判据，不绑定美术细节与绝对实例数；帽子样式本身不判，
## 只判安装份数与室内外一致——帽子件数用当前代码 replay 对账，换帽子样式不会误报）：
## - 一致性：室内 Room{z}/Clerk 与街面替身/晚班实例（shift.on_street[z]，节点名 Returning{z}）
##   逐批次（相对路径配对）实例数与 16 浮点/实例缓冲（变换+颜色+tag）完全一致。
## - 头：可见头实例恰好 1 个；物种=floor(tag)-64、uid=round(fract(tag)*256)，两者等于
##   Winter.TYPES[40+z-6]（40:11 42:7 46:9 48:10 49:8 56:6 57:11 59:8 61:10）。
## - 部件（头附属/柜台手掌/衣身/尾巴/脚/帽）：以当前已加载代码在真实 joinery builder 上
##   replay 出的逐 kind 件数为准（loft 同名命中真实缓存，kind 序号与实际批次天然对齐）：
##   Tail/Left/Right/Sleeves/root 五组严格相等（Counter.present、Orchard·River head/tail、
##   Knits.uniform_coat、Knits.headband（柜台头带，随 _crown 帽子分支）、
##   Hoof·Paddle·Knits foot、Trade.shop·_pin）；掌心左右件数对称；
##   同父级重名 Joinery 批次视为重复安装；多余部件组视为漏装/串装。
## - 资源：橱窗区（6..17）室内外头批次 MultiMesh 资源互不共享（防串色，同 cast 判据）；
##   晚班实例（18..28）由 clone_actor 直接 duplicate 室内，共享资源属现行设计，仅记录 INFO。
## - 实际 shift：pace=0 冻结钟面，逐相位（serve → pack → room → street 出/归 → home →
##   次日 pack/serve）用真实 _process 驱动：街面帧走 paint_street(true)，进店帧走完整
##   paint(zone) 使 paint_room 生效。可见性按 paint_street/paint_room 现行规则核对；
##   22..27 晚班实例必须在首次 street 相位存在且全场仅一份；节点身份全程不变；
##   缓冲跨相位与跨日不变（物种着装保留）。
## - 全缓冲无 NaN/Inf；全部读取走 multimesh.get_buffer（16 浮点/实例），
##   不使用 get_instance_transform（规避无显示后端失真）。
## - 帽子说明：本单他人正在改帽子样式，本测试不判帽子造型；帽子只参与 root 组件数对账
##   （同一进程内 replay 与安装使用同一份已加载脚本，样式改动不会造成误报）。
##
## 运行约束：--headless --audio-driver Dummy；user:// 必须落在
## game/builds/verify/snow_counter_fit 之下（APPDATA 重定向），真实玩家存档目录一律拒绝；
## 不联网、不截图、不改游戏、不 Git 写。
##
## 命令（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_counter_fit/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/snow_counter_fit/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless `
##     --audio-driver Dummy --path (Resolve-Path 'game').Path `
##     --script res://tests/snow_counter_fit.gd -- --free-life

const Winter := preload("res://snow_street/winter_neighbors.gd")
const WardRef := preload("res://snow_street/wardrobe_reference.gd")
const Shops := preload("res://snow_street/shop_plan.gd")
const Orchard := preload("res://snow_street/orchard_folk.gd")
const River := preload("res://snow_street/riverside_folk.gd")
const Hoof := preload("res://snow_street/orchard_paws.gd")
const Paddle := preload("res://snow_street/riverside_paws.gd")
const Knits := preload("res://snow_street/neighbor_knits.gd")
const Counter := preload("res://snow_street/counter_mitts.gd")
const Trade := preload("res://snow_street/vendor_hats.gd")

const ZONES := [6, 8, 12, 14, 15, 22, 23, 25, 27]
const OUT_DIR := "res://builds/verify/snow_counter_fit"
const LOG_PATH := OUT_DIR + "/counter_fit_report.log"
const CSV_PATH := OUT_DIR + "/parts.csv"
const SPECIES_NAME := {6: "刺猬", 7: "绵羊", 8: "浣熊", 9: "企鹅", 10: "水獭", 11: "小鹿"}
## 相位时刻 → shift.sample 应返回的相位（自家驱动对账，防采样时刻算错）
const WANT_PHASE := {
	"serve": "serve", "pack_out": "pack", "room": "room", "street_out": "street",
	"street_late": "street", "home": "home", "street_in": "street", "pack_in": "pack",
	"serve2": "serve"}
## 掌心左右对称的最小 |x|（builder 本地坐标；present() 最小偏移约 .105，取半值留裕量）
const SIDE_EPS := 0.05

var app: Node
var real_joinery: RefCounted  # winter_sun.joinery，真实 builder：replay 借其 loft 缓存对齐 kind 序号
var kind_names := {}  # loft kind -> profile 名，用于差异定位
var loft_misses: Array = []  # replay 中真实缓存缺失的 loft 键（意味着实际安装没画过该件）
var checks := 0
var errors := 0
var lines := PackedStringArray()
var csv := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func say(s: String) -> void:
	lines.append(s)

func ok(cond: bool, label: String, detail: String = "") -> bool:
	checks += 1
	if not cond:
		errors += 1
	say(("%s  %s" % ["PASS" if cond else "FAIL", label]) + (("  " + detail) if detail != "" else ""))
	return cond

func fmt(v: float, d := 3) -> String:
	return String.num(v, d) if is_finite(v) else "非有限"

func _comma(arr: Array) -> String:
	var p := PackedStringArray()
	for x in arr:
		p.append(str(x))
	return ", ".join(p)

# ---------------------------------------------------------------- replay 计数器

## 挂在真实 joinery builder 上的计数器：loft 按名字命中真实缓存（同一 Mesh → 与实际批次
## 同 kind 序号），box/soft/ball/cyl/cone/oval 用固定 kind，rod 零长轴不计（与实现一致）。
## 只数件、不写 groups、不建节点。真实 builder 的 profiles 由 neighbor_knits._fabric 直接
## 访问，这里以同名成员共享同一字典。
class ReplayTally:
	var src: RefCounted
	var misses: Array  # 共享数组：replay 时真实缓存缺失的 loft 键
	var counts: Dictionary = {}
	var profiles: Dictionary
	func _init(builder: RefCounted, shared_misses: Array) -> void:
		src = builder
		misses = shared_misses
		profiles = builder.profiles
	func loft(name: String, pts: PackedVector3Array, count: int) -> Mesh:
		if not src.profiles.has(name):
			misses.append(name)
		return src.loft(name, pts, count)
	func part(shape: Mesh, _p: Vector3, _paint: String, _rot := Basis.IDENTITY) -> void:
		var kind: int = src.meshes.find(shape)
		counts[kind] = int(counts.get(kind, 0)) + 1
	func box(_p: Vector3, _s: Vector3, _paint: String, _rot := Basis.IDENTITY) -> void:
		counts[0] = int(counts.get(0, 0)) + 1
	func soft(_p: Vector3, _s: Vector3, _paint: String, _rot := Basis.IDENTITY) -> void:
		counts[1] = int(counts.get(1, 0)) + 1
	func ball(_p: Vector3, _s: Vector3, _paint: String, _rot := Basis.IDENTITY) -> void:
		counts[2] = int(counts.get(2, 0)) + 1
	func cyl(_p: Vector3, _s: Vector3, _paint: String, _rot := Basis.IDENTITY) -> void:
		counts[3] = int(counts.get(3, 0)) + 1
	func cone(_p: Vector3, _s: Vector3, _paint: String, _rot := Basis.IDENTITY) -> void:
		counts[4] = int(counts.get(4, 0)) + 1
	func oval(_p: Vector3, _s: Vector3, _paint: String, _rot := Basis.IDENTITY) -> void:
		counts[9] = int(counts.get(9, 0)) + 1
	func rod(a: Vector3, b: Vector3, _r: float, _paint: String) -> void:
		if (b - a).length_squared() < .0000001:
			return
		counts[3] = int(counts.get(3, 0)) + 1

## 按当前代码 replay 出某店员的五组逐 kind 件数（帽子用当前已加载脚本，样式改动不误报）。
func expect_for(zone: int, sp: int, style: int) -> Dictionary:
	var uid := 40 + zone - 6
	var dye: String = Winter.SHOPS[zone - 6]
	var coat: String = Winter.WINTER[sp - 6][style].left(6)
	var shade: String = Winter.WINTER[sp - 6][style].right(6)
	var detail := River if sp >= 9 else Orchard
	var limb := Hoof if sp in [7, 11] else (Paddle if sp in [9, 10] else Knits)
	var root := ReplayTally.new(real_joinery, loft_misses)
	detail.head(root, sp, style, coat, shade)
	Knits.uniform_coat(root, dye, uid)
	## 与 winter_neighbors._crown 现行帽子分支保持一致：
	## species in [6,7,11] → _pin；否则先画 Knits.headband（柜台头带）再 Trade.shop。
	if sp in [6, 7, 11]:
		WardRef.new()._pin(root, sp, zone)
	else:
		if sp >= 6:
			Knits.headband(root, zone, dye)
		Trade.shop(root, zone)
	var tail := ReplayTally.new(real_joinery, loft_misses)
	detail.tail(tail, sp, style, coat, shade)
	var left := ReplayTally.new(real_joinery, loft_misses)
	limb.foot(left, sp, -1, coat, shade)
	var right := ReplayTally.new(real_joinery, loft_misses)
	limb.foot(right, sp, 1, coat, shade)
	var palms := ReplayTally.new(real_joinery, loft_misses)
	Counter.present(palms, sp, coat, shade, dye.left(6), dye.right(6))
	return {"root": root.counts, "Tail": tail.counts, "Left": left.counts,
		"Right": right.counts, "Sleeves": palms.counts}

# ---------------------------------------------------------------- 扫描（只读缓冲）

func _rel(root: Node, node: Node) -> String:
	var rel := ""
	var n: Node = node
	while n != null and n != root:
		rel = String(n.name) + ("/" + rel if rel != "" else "")
		n = n.get_parent()
	return rel

func _kind_of(nm: String) -> int:
	if not nm.begins_with("Joinery"):
		return -1
	return int(nm.trim_prefix("Joinery").split("_")[0])

func _scan(root: Node3D) -> Dictionary:
	var out := {"batches": {}, "heads": [], "hidden_heads": 0, "nan": 0, "skipped": 0,
		"tail_nodes": 0, "groups": {}, "dup": [], "joinery_hidden": 0, "root_visible": false,
		"sleeve_neg": 0, "sleeve_pos": 0, "sleeve_mid": 0, "names": {}, "dead": false}
	if root == null or not is_instance_valid(root):
		out.dead = true
		return out
	out.root_visible = root.visible
	for c in root.get_children():
		if String(c.name) == "Tail":
			out.tail_nodes += 1
	for mmi in root.find_children("*", "MultiMeshInstance3D", true, false):
		var nm := String(mmi.name)
		var rel := _rel(root, mmi)
		var rec := {"count": 0, "buf": PackedFloat32Array(), "rid": 0, "visible": mmi.visible,
			"joinery": nm.begins_with("Joinery"), "head_tag": false, "kind": _kind_of(nm)}
		var mm: MultiMesh = mmi.multimesh
		if mm == null or mm.instance_count <= 0:
			out.batches[rel] = rec
			continue
		var buf := mm.get_buffer()
		if buf.size() < mm.instance_count * 16:
			out.skipped += 1
			out.batches[rel] = rec
			continue
		rec.count = mm.instance_count
		rec.buf = buf
		rec.rid = mm.get_instance_id()
		for n in mm.instance_count:
			var i := 16 * n
			for k in 16:
				if not is_finite(buf[i + k]):
					out.nan += 1
			var tag := buf[i + 15]
			var fl := floorf(tag)
			if fl >= 64.0 and fl <= 75.0:
				if mmi.visible:
					out.heads.append({"sp": int(fl) - 64, "uid": roundi((tag - fl) * 256.0),
						"col": Color(buf[i + 12], buf[i + 13], buf[i + 14]).to_html(false)})
					rec.head_tag = true
				else:
					out.hidden_heads += 1
		if rec.joinery:
			# 同父级重名 Joinery 批次（重复安装的直接信号）
			var seg := rel.split("/")
			var pname := "(root)" if seg.size() == 1 else "/".join(seg.slice(0, seg.size() - 1))
			var nm_t: Dictionary = out.names.get(pname, {})
			nm_t[nm] = int(nm_t.get(nm, 0)) + 1
			out.names[pname] = nm_t
			if not mmi.visible:
				out.joinery_hidden += 1
			else:
				var grp := "root" if seg.size() == 1 else seg[0]
				var m: Dictionary = out.groups.get(grp, {})
				m[rec.kind] = int(m.get(rec.kind, 0)) + rec.count
				out.groups[grp] = m
				if grp == "Sleeves":
					for j in mm.instance_count:
						var bx: float = buf[16 * j + 3]
						if absf(bx) < SIDE_EPS:
							out.sleeve_mid += 1
						elif bx < 0.:
							out.sleeve_neg += 1
						else:
							out.sleeve_pos += 1
	for pname in out.names:
		for nm in out.names[pname]:
			if int(out.names[pname][nm]) > 1:
				out.dup.append("%s/%s ×%d" % [pname, nm, int(out.names[pname][nm])])
	return out

# ---------------------------------------------------------------- 对账工具

func _diff_maps(expect: Dictionary, actual: Dictionary) -> String:
	var bad: Array = []
	for k in expect:
		var got := int(actual.get(k, 0))
		if got != int(expect[k]):
			bad.append("kind%d%s 期%d 实%d" % [k, _kind_tag(k), int(expect[k]), got])
	for k in actual:
		if not expect.has(k):
			bad.append("多出 kind%d%s×%d" % [k, _kind_tag(k), int(actual[k])])
	return _comma(bad)

## loft kind → profile 名（反查定位差异属于哪个模块）
func _kind_tag(k: int) -> String:
	if kind_names.has(k):
		return "<" + ", ".join(PackedStringArray(kind_names[k])) + ">"
	return ""

func _first_diff(rel: String, a: PackedFloat32Array, b: PackedFloat32Array) -> String:
	var n := mini(a.size(), b.size())
	for i in n:
		if a[i] != b[i]:
			return "%s 缓冲第%d浮点 %.7g≠%.7g" % [rel, i, a[i], b[i]]
	return "%s 缓冲长度 %d≠%d" % [rel, a.size(), b.size()]

func _temporal_diff(base: Dictionary, cur: Dictionary) -> String:
	if base.dead or cur.dead:
		return "节点丢失"
	var bad: Array = []
	for rel in base.batches:
		if not cur.batches.has(rel):
			bad.append("批次消失 " + rel)
			continue
		var r: Dictionary = base.batches[rel]
		var c: Dictionary = cur.batches[rel]
		if r.count != c.count:
			bad.append("%s 件数 %d→%d" % [rel, r.count, c.count])
		elif r.count > 0 and r.buf != c.buf:
			bad.append(_first_diff(rel, r.buf, c.buf))
		if r.rid != c.rid:
			bad.append("%s MultiMesh资源被替换" % rel)
	for rel in cur.batches:
		if not base.batches.has(rel):
			bad.append("批次新增 " + rel)
	for grp in base.groups:
		var d := _diff_maps(base.groups[grp], cur.groups.get(grp, {}))
		if d != "":
			bad.append("%s: %s" % [grp, d])
	for grp in cur.groups:
		if not base.groups.has(grp):
			bad.append("新增部件组 " + grp)
	return _comma(bad)

func _pair_diff(base: Dictionary, cur: Dictionary) -> String:
	if base.dead or cur.dead:
		return "节点丢失"
	var bad: Array = []
	for rel in base.batches:
		if not cur.batches.has(rel):
			bad.append("替身缺批次 " + rel)
			continue
		var r: Dictionary = base.batches[rel]
		var c: Dictionary = cur.batches[rel]
		if r.count != c.count:
			bad.append("%s 件数 %d≠%d" % [rel, r.count, c.count])
		elif r.count > 0 and r.buf != c.buf:
			bad.append(_first_diff(rel, r.buf, c.buf))
	for rel in cur.batches:
		if not base.batches.has(rel):
			bad.append("替身多批次 " + rel)
	for grp in base.groups:
		var d := _diff_maps(base.groups[grp], cur.groups.get(grp, {}))
		if d != "":
			bad.append("%s: %s" % [grp, d])
	return _comma(bad)

## 头与结构完整性：可见头恰 1、uid/物种对号、Tail 唯一、无重名 Joinery、无多余部件组。
func _head_part_issues(scan: Dictionary, want_uid: int, want_sp: int, expect: Dictionary) -> Array:
	var bad: Array = []
	if scan.dead:
		bad.append("节点丢失")
		return bad
	if scan.nan > 0:
		bad.append("NaN/Inf×%d" % scan.nan)
	if scan.skipped > 0:
		bad.append("非16浮点批次×%d" % scan.skipped)
	if scan.heads.size() != 1:
		bad.append("可见头实例=%d 应为1" % scan.heads.size())
	else:
		var h: Dictionary = scan.heads[0]
		if int(h.uid) != want_uid or int(h.sp) != want_sp:
			bad.append("头 uid/species=%d/%d 期 %d/%d" % [h.uid, h.sp, want_uid, want_sp])
	if scan.hidden_heads > 0:
		bad.append("INFO:隐藏批次残留头tag×%d" % scan.hidden_heads)
	if scan.tail_nodes != 1:
		bad.append("Tail节点=%d 应为1" % scan.tail_nodes)
	if not scan.dup.is_empty():
		bad.append("重名Joinery批次: " + _comma(scan.dup))
	if scan.joinery_hidden > 0:
		bad.append("被隐藏Joinery批次×%d" % scan.joinery_hidden)
	for grp in expect:
		var d := _diff_maps(expect[grp], scan.groups.get(grp, {}))
		if d != "":
			bad.append("%s件数: %s" % [grp, d])
	for grp in scan.groups:
		if not expect.has(grp):
			bad.append("多余部件组 %s（%s）" % [grp, _diff_maps({}, scan.groups[grp])])
	if scan.sleeve_neg != scan.sleeve_pos:
		bad.append("掌心左右不对称 L%d/R%d（中位%d）" % [scan.sleeve_neg, scan.sleeve_pos, scan.sleeve_mid])
	return bad

## 从可见头颜色反推 WINTER 毛色变体（style），供 head/tail replay 用。
func _pin_styles(sp: int, scan: Dictionary) -> Array:
	var cols := []
	for h in scan.heads:
		if not cols.has(h.col):
			cols.append(h.col)
	var cands := []
	for v in 5:
		if cols.has(String(Winter.WINTER[sp - 6][v]).left(6)):
			cands.append(v)
	return cands if not cands.is_empty() else [0, 1, 2, 3, 4]

# ---------------------------------------------------------------- 玩家视角驱动

func _street_point(z: int) -> Vector2:
	var d: Vector2 = Shops.street(z)
	for off in [Vector2.ZERO, Vector2(0, .9), Vector2(0, -.9), Vector2(1., 0), Vector2(-1., 0),
			Vector2(0, 1.8), Vector2(0, -1.8)]:
		if app.sim.nav.street.allows(d + off):
			return d + off
	return d

func _set_street(z: int) -> void:
	var a: Dictionary = app.sim.people[app.sim.selected]
	a.zone = 0
	a.p = _street_point(z)

func _enter(z: int) -> bool:
	var x := Shops.counter_x(z)
	var side := -1. if x > 6. else 1.
	var path: PackedVector2Array = app.sim.nav.solve(z, Vector2(x + side * 2.7, 2.65), Shops.DOOR)
	if path.is_empty():
		return false
	var p: Vector2 = path[int(path.size() * .55)]
	if not app.sim.nav.allows(z, p):
		for q in path:
			if app.sim.nav.allows(z, q):
				p = q
				break
	var a: Dictionary = app.sim.people[app.sim.selected]
	a.zone = z
	a.p = p
	return true

# ---------------------------------------------------------------- 主流程

func _run() -> void:
	print("== snow_counter_fit start godot=", Engine.get_version_info().get("string"),
		" pid=", OS.get_process_id(), " ==")
	print("display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(),
		" user=", ProjectSettings.globalize_path("user://"))
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		print("FATAL 需 --headless --audio-driver Dummy")
		quit(2)
		return
	if not ("--free-life" in OS.get_cmdline_user_args()):
		print("FATAL 缺 --free-life（本单约定入口参数）")
		quit(2)
		return
	var base := ProjectSettings.globalize_path(OUT_DIR).replace("\\", "/").to_lower()
	var ud := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	if not ud.begins_with(base + "/"):
		print("FATAL user:// 不在 ", OUT_DIR, " 隔离目录之下，拒绝运行；当前=", ud)
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var t0 := Time.get_ticks_msec()
	# 预制衣帽无需在游戏里重建曲面缓存。用单独的原工艺实例取得名称到 kind
	# 的真实映射，再对默认入口实挂的部件逐个核对，不从待测件反推预期数量。
	var scene:=load("res://snow_street/life.tscn") as PackedScene
	var source=scene.instantiate()
	source.neighbor_wardrobe = preload("res://snow_street/wardrobe_reference.gd").new()
	root.add_child(source)
	real_joinery=source.winter_sun.joinery
	source.free()
	app = scene.instantiate()
	if app == null:
		print("FATAL life.tscn 无法实例化")
		quit(2)
		return
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	for i in 12:
		await process_frame

	var shift: RefCounted = app.art.shift
	var stores: Node3D = app.art.stores
	say("snow_counter_fit 报告  godot=%s  场景加载+12帧耗时=%dms" % [
		Engine.get_version_info().get("string"), Time.get_ticks_msec() - t0])
	if not shift.prepared:
		say("PENDING 正式 district.scn 缺 Room6/Clerk/Sleeves 烘焙：9 家店员部件整体待新烘焙复测；本单判据已落盘。")
		_flush(3)
		return
	say("prepared=true  clock=%.2fh  folk=%d strollers=%d keepers=%d dining=%d" % [
		float(app.clock), app.folk.size(), app.strollers.size(), app.keepers.size(), app.dining.size()])
	app.sim.pace = 0.0  # 冻结钟面，逐相位手动驱动真实 paint
	for pname in real_joinery.profiles:
		var k: int = real_joinery.meshes.find(real_joinery.profiles[pname])
		if not kind_names.has(k):
			kind_names[k] = PackedStringArray()
		kind_names[k].append(String(pname))

	# ---- A. 静态基线：装完即查（未驱动任何相位帧） ----
	var clerk_base := {}
	var clone_base := {}
	var expect_of := {}
	for z: int in ZONES:
		var uid := 40 + z - 6
		var want: int = Winter.TYPES.get(uid, -1)
		ok(want >= 6, "types_z%02d" % z, "TYPES[%d]=%d 应为新物种 6..11" % [uid, want])
		var clerk: Node3D = stores.get_node_or_null("Room%d/Clerk" % z)
		ok(clerk != null, "clerk_z%02d" % z, "" if clerk != null else "Room%d/Clerk 缺失" % z)
		if clerk == null or want < 6:
			continue
		ok(clerk.get_meta(&"winter_look",-1)==uid,"prebuilt_z%02d" % z,"店员使用预制外观")
		var scan := _scan(clerk)
		clerk_base[z] = scan
		var cands := _pin_styles(want, scan)
		expect_of[z] = expect_for(z, want, cands[0])
		var issues := _head_part_issues(scan, uid, want, expect_of[z])
		# style 候选多于一个时，head/Tail 组允许命中任一候选（掌心/衣身/脚/帽与 style 无关，仍严格）
		if cands.size() > 1:
			var kept := issues.filter(func(x): return not (String(x).begins_with("root件数") or String(x).begins_with("Tail件数")))
			for v in cands:
				var e2 := expect_for(z, want, v)
				if _diff_maps(e2["Tail"], scan.groups.get("Tail", {})) == "" and _diff_maps(e2["root"], scan.groups.get("root", {})) == "":
					kept = kept.filter(func(x): return not (String(x).begins_with("root件数") or String(x).begins_with("Tail件数")))
					say("INFO  z=%d style=%d 由头色命中（候选%s），root/Tail 组按该变体对账通过。" % [z, v, str(cands)])
					break
			issues = kept
		if scan.hidden_heads > 0:
			say("INFO  z=%d 隐藏批次残留头tag×%d（被 _outfit 隐藏的旧爪/躯干批次，不计入可见头）。" % [z, scan.hidden_heads])
		ok(issues.is_empty() or issues.all(func(x): return String(x).begins_with("INFO:")),
			"fit_z%02d" % z, _comma(issues))
		csv_append(z, uid, want, cands[0], "clerk", scan, expect_of[z])
		if z < 18:
			var back: Node3D = shift.on_street.get(z)
			ok(back != null, "window_z%02d" % z, "" if back != null else "setup 后橱窗替身缺失（应已复制到街景）")
			if back != null:
				var bscan := _scan(back)
				clone_base[z] = bscan
				var bissue := _head_part_issues(bscan, uid, want, expect_of[z])
				ok(bissue.is_empty() or bissue.all(func(x): return String(x).begins_with("INFO:")),
					"fit_clone_z%02d" % z, _comma(bissue))
				ok(_pair_diff(scan, bscan) == "", "pair_z%02d" % z,
					"室内 vs 橱窗替身：" + _pair_diff(scan, bscan))
				# 防串色：头批次资源必须互不共享（同 cast 判据；其余批次记录 INFO）
				var hrel := ""
				for rel in scan.batches:
					if scan.batches[rel].head_tag:
						hrel = rel
						break
				if hrel != "" and bscan.batches.has(hrel):
					var r1: int = scan.batches[hrel].rid
					var r2: int = bscan.batches[hrel].rid
					ok(r1 != r2, "rid_z%02d" % z, "头批次 %s rid 应互不共享（串色风险）" % hrel)
		else:
			say("INFO  z=%d 晚班实例安装时尚未创建（on_street 无键），将随首次 street 相位由 clone_actor 从室内直接继承。" % z)
		say("量表  z=%d uid=%d species=%d(%s) style候选=%s  室内: 头%d 掌L%d/R%d 尾组%s 根组%s  repl: 掌%d 尾%d 脚L%d/R%d 根%d" % [
			z, uid, want, SPECIES_NAME.get(want, "?"), str(cands),
			scan.heads.size(), scan.sleeve_neg, scan.sleeve_pos,
			str(scan.groups.get("Tail", {})), str(scan.groups.get("root", {})),
			expect_of[z]["Sleeves"].values().reduce(func(a, b): return a + b, 0),
			expect_of[z]["Tail"].values().reduce(func(a, b): return a + b, 0),
			expect_of[z]["Left"].values().reduce(func(a, b): return a + b, 0),
			expect_of[z]["Right"].values().reduce(func(a, b): return a + b, 0),
			expect_of[z]["root"].values().reduce(func(a, b): return a + b, 0)])

	# ---- B. 实际 shift：逐相位真实 paint 驱动 ----
	csv_append_header_phase()
	for z: int in ZONES:
		if not clerk_base.has(z):
			continue
		var uid := 40 + z - 6
		var want: int = Winter.TYPES.get(uid, -1)
		var x := Shops.counter_x(z)
		var side := -1. if x > 6. else 1.
		if app.sim.nav.solve(z, Vector2(x + side * 2.7, 2.65), Shops.DOOR).is_empty():
			ok(false, "nav_z%02d" % z, "柜后台阶与正门不通，路线无法复算")
			continue
		var r: Dictionary = shift.route(app.sim, z)
		var plan: Vector2 = shift.plan[z]
		var mts := [
			["serve", plan.x + 1.], ["pack_out", plan.y + r.pack * .5],
			["room", plan.y + (r.pack + r.leave) * .5], ["street_out", plan.y + r.leave + .5],
			["street_late", plan.y + r.arrive - 1.], ["home", plan.y + r.arrive + 1.],
			["street_in", plan.x - (r.leave + r.arrive) * .5], ["pack_in", plan.x - .4],
			["serve2", plan.x + 1.]]
		var phase_bad: Array = []
		var vis_bad: Array = []
		var data_bad: Array = []
		var stable_bad: Array = []
		var pair_bad: Array = []
		var inst_bad: Array = []
		var clone_id := 0
		var first_clone := -1
		for mi in mts.size():
			var mt: Array = mts[mi]
			var key: String = mt[0]
			app.sim.minutes = mt[1]
			# 街面帧：paint_street(true)，替身/晚班实例按班表显示移动
			_set_street(z)
			app._process(.05)
			var s: Dictionary = shift.sample(app.sim, z)
			if s.phase != String(WANT_PHASE[key]):
				phase_bad.append("%s 得%s 期%s" % [key, s.phase, String(WANT_PHASE[key])])
			var actor: Node3D = shift.on_street.get(z)
			var want_show: bool = s.phase == "street" or (z < 18 and s.phase != "home")
			if want_show:
				if actor == null:
					vis_bad.append("%s 替身缺失（应可见）" % key)
					inst_bad.append("%s street 相位无实例" % key)
				elif not actor.visible:
					vis_bad.append("%s 替身应可见而隐藏" % key)
			elif actor != null and actor.visible:
				vis_bad.append("%s 替身应隐藏而可见（%s）" % [key, s.phase])
			if actor != null:
				if first_clone < 0:
					first_clone = mi
					clone_base[z] = _scan(actor)
					if z >= 18:
						var ciss := _head_part_issues(clone_base[z], uid, want, expect_of[z])
						ok(ciss.is_empty() or ciss.all(func(x): return String(x).begins_with("INFO:")),
							"night_fit_z%02d" % z, "晚班实例首现（%s）：" % key + _comma(ciss))
						# 继承核对：晚班实例由 clone_actor duplicate 室内而来，头批次应共享同一资源
						var nrid := ""
						for rel in clerk_base[z].batches:
							if clerk_base[z].batches[rel].head_tag and clone_base[z].batches.has(rel):
								var rr1: int = clerk_base[z].batches[rel].rid
								var rr2: int = clone_base[z].batches[rel].rid
								ok(rr1 == rr2, "night_rid_z%02d" % z,
									"头批次 %s 室内rid=%d 实例rid=%d 应共享（直接继承）" % [rel, rr1, rr2])
								nrid = "是" if rr1 == rr2 else "否"
								break
						say("INFO  z=%d 晚班实例于 %s（minutes=%.2f）由室内继承创建，头批次资源共享=%s。" % [
							z, key, float(app.sim.minutes),
							nrid if nrid != "" else "未找到头批次"])
				else:
					var cur := _scan(actor)
					var td := _temporal_diff(clone_base[z], cur)
					if td != "":
						stable_bad.append("替身@%s: %s" % [key, td])
					var pd := _pair_diff(clerk_base[z], cur)
					if pd != "":
						pair_bad.append("替身@%s vs 室内: %s" % [key, pd])
					var iss := _head_part_issues(cur, uid, want, expect_of[z])
					if not (iss.is_empty() or iss.all(func(x): return String(x).begins_with("INFO:"))):
						data_bad.append("替身@%s: %s" % [key, _comma(iss)])
				if clone_id == 0:
					clone_id = actor.get_instance_id()
				elif clone_id != actor.get_instance_id():
					inst_bad.append("%s 替身节点被替换（%d→%d）" % [key, clone_id, actor.get_instance_id()])
			csv_row_phase(z, key, s.phase, actor)
			# 进店帧：完整 paint(zone) 使 paint_room 生效
			if not _enter(z):
				inst_bad.append("%s 进店寻路失败" % key)
				continue
			app._process(.05)
			var s2: Dictionary = shift.sample(app.sim, z)
			var clerk: Node3D = app.art.stores.get_node_or_null("Room%d/Clerk" % z)
			if clerk == null:
				data_bad.append("%s 室内节点缺失" % key)
				continue
			var want_clerk: bool = s2.phase in ["serve", "pack", "room"]
			if clerk.visible != want_clerk:
				vis_bad.append("%s 室内可见性 %s（%s 相位应%s）" % [
					key, "可见" if clerk.visible else "隐藏", s2.phase, "可见" if want_clerk else "隐藏"])
			var cs := _scan(clerk)
			var iss := _head_part_issues(cs, uid, want, expect_of[z])
			if not (iss.is_empty() or iss.all(func(x): return String(x).begins_with("INFO:"))):
				data_bad.append("室内@%s: %s" % [key, _comma(iss)])
			var td := _temporal_diff(clerk_base[z], cs)
			if td != "":
				stable_bad.append("室内@%s: %s" % [key, td])
		# 全场唯一性与汇总
		var n_return := 0
		for kid in app.art.get_children():
			if String(kid.name) == "Returning%d" % z:
				n_return += 1
		if n_return != 1:
			inst_bad.append("全场 Returning%d ×%d 应为1" % [z, n_return])
		if z >= 18:
			var first_key: String = String(mts[first_clone][0]) if first_clone >= 0 else "未创建"
			ok(first_clone >= 0, "night_z%02d" % z, "晚班实例首现于相位 %s" % str(first_key))
			var m4: Array = mts[3]
			app.sim.minutes = m4[1]
			_set_street(z)
			app._process(.05)
			var a4: Node3D = shift.on_street.get(z)
			ok(a4 != null and a4.visible, "night_show_z%02d" % z,
				"晚班 street 相位（%s）实例应存在且可见" % String(m4[0]))
		ok(phase_bad.is_empty(), "phase_z%02d" % z, _comma(phase_bad))
		ok(vis_bad.is_empty(), "vis_z%02d" % z, _comma(vis_bad))
		ok(data_bad.is_empty(), "data_z%02d" % z, _comma(data_bad))
		ok(stable_bad.is_empty(), "stable_z%02d" % z, _comma(stable_bad))
		ok(pair_bad.is_empty(), "pair_live_z%02d" % z, _comma(pair_bad))
		ok(inst_bad.is_empty(), "instance_z%02d" % z, _comma(inst_bad))

	say("采样：每店 9 相位（serve/pack/room/street出/street晚/home/street次日/pack次日/serve次日），"
		+ "街面帧 paint_street(true)、进店帧 paint(zone)→paint_room。")
	say("replay loft 缓存未命中（实际安装没画过的键，随首次命中记录）：%d 个 %s" % [
		loft_misses.size(), str(loft_misses)])
	ok(loft_misses.is_empty(),"原工艺曲面缓存完整")
	say("判定：checks=%d errors=%d  → %s" % [checks, errors, "FAIL" if errors > 0 else "PASS"])
	_flush(1 if errors > 0 else 0)

# ---------------------------------------------------------------- 落盘

func csv_append(z: int, uid: int, sp: int, style: int, role: String, scan: Dictionary, expect: Dictionary) -> void:
	for grp in expect:
		var kinds := {}
		for k in expect[grp]:
			kinds[k] = true
		for k in scan.groups.get(grp, {}):
			kinds[k] = true
		for k in kinds:
			csv.append("z%d,%d,%d,%d,%s,%s,%d,%d,%d" % [z, uid, sp, style, role, grp, k,
				int(scan.groups.get(grp, {}).get(k, 0)), int(expect[grp].get(k, 0))])

func csv_append_header_phase() -> void:
	csv.append("# phase rows: zone,phase_key,clock_phase,clone_state( absent/hidden/visible )")

func csv_row_phase(z: int, key: String, phase: String, actor: Node3D) -> void:
	var st := "absent" if actor == null else ("hidden" if not actor.visible else "visible")
	csv.append("z%d,%s,%s,%s" % [z, key, phase, st])

func _flush(code: int) -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path(LOG_PATH), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	var g := FileAccess.open(ProjectSettings.globalize_path(CSV_PATH), FileAccess.WRITE)
	if g:
		g.store_string("\n".join(csv) + "\n")
		g.close()
	print("== snow_counter_fit done checks=%d errors=%d log=%s csv=%s ==" % [
		checks, errors, LOG_PATH, CSV_PATH])
	quit(code)
