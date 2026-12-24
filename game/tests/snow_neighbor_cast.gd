extends SceneTree
## snow_neighbor_cast —— 冬街街坊选角独立核对（GLM 独立测试，本单自测）。
## 入口 game/snow_street/life.tscn（--free-life）；只读参考 winter_neighbors.gd、shop_shift.gd。
##
## 判据（取 winter_neighbors.install 现行编码与注释，不放宽）：
## - 编码：MultiMesh 缓冲按 16 浮点/实例读取；头实例第 16 个浮点 a 满足 floor(a)∈[64,75]，
##   物种=floor(a)-64，编号 uid=round(fract(a)*256)；Shade 批次与被 item.hide() 的
##   旧耳朵/购物袋批次不计入（本地 visible 标志过滤，残留仅记录）。
## - 每人一个可见头：路上居民（folk）、散步者（strollers）、小吃车摊主（keepers[12..22]）、
##   可进入店员（Room6..28\Clerk，19 除外）、橱窗换班实例（shift.on_street）、食客（dining）
##   各恰好 1 个可见头实例，uid 与 install 映射一致：
##   folk=hat 键（22→4、23→5、18→28）；散步者=18+i；摊主=29+i；店员=40+zone-6；
##   橱窗与同店店员同 uid；食客=63+i。
## - 身份号数量：路上居民∪散步者编号恰为 0..28（4、5 为同装双份的旧键重映射，允许重复）；
##   摊主 29..39（Winter.CART.size 个）；店员∪橱窗 40..62 且缺 53（19 号灯下大排档无店员）；
##   食客 63..62+Winter.DINING.size。
## - 物种分布：全场可见头 floor 共 12 种（64..75 全出现）；在 TYPES 里登记了冬季种的 uid
##   观察值必须一致，未登记的必须落在基础种 64..69；散步者中冬季种（floor≥70）恰 6 位
##   （「街口、长街、桥面、北街各留出新旧面孔」）。
## - 同一店室内外一致：floor、uid、头顶底毛色一致，且 MultiMesh 资源互不共享。
## - 小熊栗香记（uid52）底毛 = c68762（代码注明「炉边的小熊跟店里是同一个」），
##   场上另存在同物种同底毛色的头可与之相认。
## - 资源独立（防串色）：所有带头 MMI 的 MultiMesh 资源不跨人共享。
##
## 运行约束：无头静音后台；user:// 必须落在 game/builds/verify/snow_neighbor_cast 之下
## （APPDATA 重定向到该隔离目录），真实玩家存档目录一律拒绝；不联网、不截图、不改游戏。
##
## 命令（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_neighbor_cast/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/snow_neighbor_cast/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless `
##     --audio-driver Dummy --path (Resolve-Path 'game').Path `
##     --script res://tests/snow_neighbor_cast.gd -- --free-life

const Winter := preload("res://snow_street/winter_neighbors.gd")
const OUT_DIR := "res://builds/verify/snow_neighbor_cast"
const LOG_PATH := OUT_DIR + "/cast_report.log"

var app: Node
var checks := 0
var errors := 0
var actors: Array = []
var room_heads: Dictionary = {}
var clone_heads: Dictionary = {}
var rid_owner: Dictionary = {}
var hidden_leftovers := 0
var skipped_mmis := 0
var lines: PackedStringArray = []

func _initialize() -> void:
	_run()

func say(s: String) -> void:
	lines.append(s)

func ok(cond: bool, label: String, detail: String = "") -> bool:
	checks += 1
	if not cond:
		errors += 1
	say(("%s  %s" % ["PASS" if cond else "FAIL", label]) + (("  " + detail) if detail != "" else ""))
	return cond

func hat_uid(key: int) -> int:
	return 4 if key == 22 else (5 if key == 23 else (28 if key == 18 else key))

## 只扫本地可见的 MMI；缓冲按 16 浮点/实例，头材质 tag=f[15]。
func scan_heads(body: Node) -> Array:
	var found: Array = []
	for mmi in body.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = mmi.multimesh
		if mm == null or mm.instance_count <= 0:
			continue
		var buf := mm.get_buffer()
		if buf.size() < mm.instance_count * 16:
			skipped_mmis += 1
			continue
		for n in mm.instance_count:
			var i := 16 * n
			var tag := buf[i + 15]
			var fl := floorf(tag)
			if fl < 64.0 or fl > 75.0:
				continue
			found.append({"uid": roundi((tag - fl) * 256.0), "species": int(fl) - 64,
				"color": Color(buf[i + 12], buf[i + 13], buf[i + 14]).to_html(false),
				"rid": mm.get_instance_id(), "node": mmi})
		if not mmi.visible:
			hidden_leftovers += found.size()
	return found

func add_actor(group: String, label: String, node: Node, uid: int) -> void:
	actors.append({"group": group, "label": label, "node": node, "uid": uid})

func group_set(group: String) -> Dictionary:
	var s: Dictionary = {}
	for a in actors:
		if a.group == group:
			s[a.uid] = true
	return s

func span_set(lo: int, hi: int) -> Dictionary:
	var s: Dictionary = {}
	for v in range(lo, hi + 1):
		s[v] = true
	return s

func _run() -> void:
	print("== snow_neighbor_cast start godot=", Engine.get_version_info().get("string"), " pid=", OS.get_process_id(), " ==")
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
	app = load("res://snow_street/life.tscn").instantiate()
	if app == null:
		print("FATAL life.tscn 无法实例化")
		quit(2)
		return
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	for i in 12:
		await process_frame

	say("snow_neighbor_cast 报告  godot=%s  场景加载+12帧耗时=%dms" % [
		Engine.get_version_info().get("string"), Time.get_ticks_msec() - t0])
	say("clock=%.2f h  folk=%d  strollers=%d  keepers=%d  dining=%d" % [
		app.clock, app.folk.size(), app.strollers.size(), app.keepers.size(), app.dining.size()])

	# ---- 收集演员（映射照抄 winter_neighbors.install）----
	for key in app.folk:
		add_actor("walk", "居民#%d" % key, app.folk[key], hat_uid(key))
	ok(app.strollers.size() == 10, "strollers_10", "实际 %d" % app.strollers.size())
	for i in app.strollers.size():
		add_actor("stroll", "散步#%d" % (18 + i), app.strollers[i], 18 + i)
	ok(app.keepers.size() == 23, "keepers_23", "实际 %d（应为 12 橱窗 + 11 小吃车）" % app.keepers.size())
	var n_vendor: int = Winter.CART.size()
	for i in n_vendor:
		if 12 + i < app.keepers.size():
			add_actor("vendor", "摊主#%d" % (29 + i), app.keepers[12 + i], 29 + i)
	ok(Winter.SHOPS.size() == 23, "shops_23", "实际 %d" % Winter.SHOPS.size())
	for z in range(6, 6 + Winter.SHOPS.size()):
		if z == 19:
			continue
		var clerk: Node = app.art.stores.get_node_or_null("Room%d/Clerk" % z)
		add_actor("room", "店员z%d" % z, clerk, 40 + z - 6)
	var on_street: Dictionary = app.art.shift.on_street
	var want_keys: Dictionary = span_set(6, 17)
	var got_keys: Dictionary = {}
	for z in on_street:
		got_keys[z] = true
	ok(on_street.size() == 12 and got_keys == want_keys, "on_street_keys_6_17",
		"实际 %s" % str(got_keys.keys()))
	for z in on_street:
		add_actor("clone", "橱窗z%d" % z, on_street[z], 40 + z - 6)
	ok(app.dining.size() == Winter.DINING.size(), "dining_10",
		"实际 %d 应 %d" % [app.dining.size(), Winter.DINING.size()])
	for i in app.dining.size():
		add_actor("diner", "食客#%d" % (63 + i), app.dining[i], 63 + i)

	# ---- 逐人扫描：恰好 1 个可见头，uid 对号，物种对表 ----
	var dist: Dictionary = {}
	var heads_by_uid: Dictionary = {}
	for a in actors:
		if a.node == null:
			ok(false, "head_" + a.label, "节点缺失（get_node_or_null 为空）")
			continue
		var found := scan_heads(a.node)
		var vis: int = 0
		for f in found:
			if not f.node.visible:
				continue
			vis += 1
		var in_tree: bool = a.node.is_visible_in_tree()
		say("%s  uid=%d  可见头=%d  在树可见=%s  色=%s" % [a.label, a.uid, vis,
			"是" if in_tree else "否（时刻性隐藏）",
			str(found[0].color) if found.size() > 0 else "-"])
		ok(vis == 1, "head_" + a.label, "可见头实例应为 1，实际 %d" % vis)
		if vis == 1:
			var rec: Dictionary = {}
			for f in found:
				if f.node.visible:
					rec = f
					break
			a["species"] = rec.species
			a["color"] = rec.color
			ok(rec.uid == a.uid, "uid_" + a.label, "期望 %d 实际 %d" % [a.uid, rec.uid])
			var species: int = rec.species
			var listed: bool = Winter.TYPES.has(a.uid)
			if listed:
				ok(species == int(Winter.TYPES[a.uid]), "species_" + a.label,
					"TYPES=%d 实际 %d" % [int(Winter.TYPES[a.uid]), species])
			else:
				ok(species < 6, "species_" + a.label, "未登记 uid 应为基础种(64..69)，实际 %d" % species)
			dist[species] = int(dist.get(species, 0)) + 1
			if a.group == "room":
				room_heads[a.uid] = rec
			elif a.group == "clone":
				clone_heads[a.uid] = rec
			else:
				if heads_by_uid.has(a.uid):
					say("INFO  同装双份 uid=%d：%s 与 %s（folk 键重映射，允许）" % [
						a.uid, heads_by_uid[a.uid], a.label])
				else:
					heads_by_uid[a.uid] = a.label
			if rid_owner.has(rec.rid) and rid_owner[rec.rid] != a.label:
				ok(false, "res_isolated_" + a.label,
					"MultiMesh 资源与 %s 共享（串色风险）" % rid_owner[rec.rid])
			else:
				rid_owner[rec.rid] = a.label
	ok(skipped_mmis == 0, "buffer_stride_16", "非 16 浮点布局的 MMI 跳过数 %d" % skipped_mmis)
	say("INFO  被隐藏批次中的头残留（旧耳朵/购物袋，不计入）：%d" % hidden_leftovers)

	# ---- 身份号数量与组间边界 ----
	var street: Dictionary = group_set("walk")
	street.merge(group_set("stroll"), true)
	ok(street == span_set(0, 28), "street_uids_0_28", "实际 %s" % str(street.keys()))
	ok(group_set("vendor") == span_set(29, 28 + n_vendor), "vendor_uids_29_39",
		"实际 %s" % str(group_set("vendor").keys()))
	var shop: Dictionary = group_set("room")
	shop.merge(group_set("clone"), true)
	var want_shop: Dictionary = span_set(40, 62)
	want_shop.erase(53)
	ok(shop == want_shop, "shop_uids_40_62_no_53", "实际 %s" % str(shop.keys()))
	ok(group_set("diner") == span_set(63, 62 + Winter.DINING.size()), "diner_uids_63_72",
		"实际 %s" % str(group_set("diner").keys()))

	# ---- 物种分布：12 种齐全；散步者中恰 6 位冬季种新脸 ----
	ok(dist.size() == 12, "species_12", "出现 %d 种：%s" % [dist.size(), str(dist)])
	var stroll_winter: Array = []
	for a in actors:
		if a.group == "stroll" and a.get("species") != null and int(a.species) >= 6:
			stroll_winter.append(a.uid)
	stroll_winter.sort()
	var want_winter: Array = []
	for uid in Winter.TYPES:
		if uid >= 18 and uid <= 27 and int(Winter.TYPES[uid]) >= 6:
			want_winter.append(uid)
	want_winter.sort()
	ok(stroll_winter == want_winter, "stroll_new_faces_6",
		"冬季种新脸应 %s 实际 %s" % [str(want_winter), str(stroll_winter)])

	# ---- 同店室内外一致 + 资源独立 ----
	for uid in clone_heads:
		var label: String = "shoppair_uid%d" % uid
		if not room_heads.has(uid):
			ok(false, label, "橱窗实例无同号室内店员")
			continue
		var r: Dictionary = room_heads[uid]
		var c: Dictionary = clone_heads[uid]
		ok(r.species == c.species and r.color == c.color, label,
			"室内(z+%d,%s) vs 橱窗(z+%d,%s)" % [r.species, r.color, c.species, c.color])
		ok(r.rid != c.rid, "res_clone_uid%d" % uid, "室内外必须各持独立 MultiMesh 资源")

	# ---- 小熊栗香记：uid52 底毛固定，场上有人与它同种同色相认 ----
	if room_heads.has(52):
		var bear: Dictionary = room_heads[52]
		ok(bear.color == "c68762", "uid52_coat_c68762", "实际 %s" % bear.color)
		var mates: Array = []
		for a in actors:
			if a.group == "room" or a.group == "clone" or a.node == null:
				continue
			if a.get("species") != null and int(a.species) == bear.species and str(a.color) == bear.color:
				mates.append(a.label)
		ok(mates.size() >= 1, "uid52_recognized",
			"同物种同底毛（%d,%s）的场外伙伴：%s" % [bear.species, bear.color, str(mates)])
	else:
		ok(false, "uid52_coat_c68762", "未找到 uid52 店员（Room18/Clerk）")

	# ---- 落盘与退出 ----
	say("判定：checks=%d errors=%d  → %s" % [checks, errors, "FAIL" if errors > 0 else "PASS"])
	var f := FileAccess.open(ProjectSettings.globalize_path(LOG_PATH), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	print("== snow_neighbor_cast done checks=%d errors=%d log=%s ==" % [checks, errors, LOG_PATH])
	quit(1 if errors > 0 else 0)
