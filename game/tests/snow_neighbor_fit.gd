extends SceneTree
## snow_neighbor_fit —— 冬街日班 6 位 + 夜市散步 6 位共 12 位新动物（winter_kind 6..11）
## 的量体 / 接地 / 走路独立核对（GLM 独立测试，本单自测）。
## 入口 game/snow_street/life.tscn（--free-life）；用游戏实际 tick 推进多相位采样。
##
## 判据（不放宽，也不另设毫米级合格线；数值全部如实写入报告表，便于接手修）：
## - 定位：body 根节点 get_meta(&"winter_kind") ∈ 6..11；folk（日班）应 6 位、
##   strollers（夜市散步）应 6 位，共 12 位。
## - 量体：世界系下「脚底最低顶点 → 身体最高顶点」的高 H、左右宽 W、前后深 D。
##   脚底按 Left、Right 子树下【可见 Joinery* MultiMesh】的实例变换 × mesh 顶点
##   完整变换求相对 body 原点的高度（保留 body 缩放），不看关节原点；
##   旧阴影垫（Shade 子树）不参与接地/量体，只另报其偏置供参考。
##   企鹅(9) 的高 H 应小于其余五种（6/7/8/10/11）的每一个体。
## - 接地：多相位中每一相位至少一只脚的「相对 body 原点高度」不高于其自身跨相位
##   最低支撑面（摆动腿抬起、支撑腿踩地），容差仅 EPS_NUM=1e-4 m 吸收浮点噪声。
## - 跌穿：任何相位脚底世界 y < -EPS_NUM 判 FAIL（接地设计值为 0，容差不作合格线）。
## - 爪子跟随：PawL/PawR 位置随步态相位摆动（脚在动而爪完全不动判 FAIL），
##   并如实记录爪-脚摆动相关系数供人工复核。
## - 全程无 NaN/Inf；body 链若出现非偏航旋转，自动回退为逐相位全顶点重扫并如实标注。
##
## 运行约束：--headless --audio-driver Dummy；user:// 必须落在本单 verify 目录之下
## （APPDATA 重定向），真实玩家存档目录一律拒绝；不联网、不截图、不改游戏、不 Git 写。
##
## 命令（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_neighbor_fit/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/snow_neighbor_fit/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless `
##     --audio-driver Dummy --path (Resolve-Path 'game').Path `
##     --script res://tests/snow_neighbor_fit.gd -- --free-life

const OUT_DIR := "res://builds/verify/snow_neighbor_fit"
const LOG_PATH := OUT_DIR + "/fit_report.log"
const CSV_PATH := OUT_DIR + "/soles.csv"
## 纯数值容差：接地/踩地的设计参考面就是 0，只用它吸收浮点噪声，不作毫米级合格线。
const EPS_NUM := 1e-4

var app: Node
var ticker: Node
var tick_note := ""
var checks := 0
var errors := 0
var lines := PackedStringArray()
var csv := PackedStringArray()
var face_cache := {}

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

func fmt(v: float, d := 4) -> String:
	if is_finite(v):
		return String.num(v, d)
	return "非有限"

# ---------------------------------------------------------------- 引导

func _run() -> void:
	print("== snow_neighbor_fit start godot=", Engine.get_version_info().get("string"),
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
	app = load("res://snow_street/life.tscn").instantiate()
	if app == null:
		print("FATAL life.tscn 无法实例化")
		quit(2)
		return
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	app.set_physics_process(false)
	for i in 12:
		await process_frame

	ticker = _find_ticker()
	if ticker == null:
		say("FATAL 未找到能推进 clock 的游戏实际 tick 入口")
		_flush(2)
		return

	var actors := _collect_actors()
	var n_day := actors.filter(func(x): return x["grp"] == "day").size()
	var n_night := actors.filter(func(x): return x["grp"] == "night").size()
	say("snow_neighbor_fit 报告  godot=%s  场景加载+12帧耗时=%dms" % [
		Engine.get_version_info().get("string"), Time.get_ticks_msec() - t0])
	say("tick入口=%s  起始clock=%.3f" % [tick_note, float(ticker.get("clock"))])
	say("演员：日班folk冬季种=%d（应6）  夜市strollers冬季种=%d（应6）" % [n_day, n_night])
	ok(n_day == 6 and n_night == 6, "actors_12",
		"日班 %d + 夜市 %d，应 6+6=12" % [n_day, n_night])

	for a in actors:
		_scan_actor(a)

	# ---- 多相位采样：clock 单位为小时；先用细步长抓快相位，再用粗步长拉长窗口 ----
	var dts: Array[float] = []
	for i in 16: dts.append(0.05)
	for i in 16: dts.append(0.2)
	for i in 16: dts.append(0.6)
	csv.append("actor,kind,phase,clock,body_y,soleL,soleR,support_rel")
	for p in dts.size() + 1:
		if p > 0:
			ticker.call("tick", dts[p - 1])
		for a in actors:
			if a["rows"].size() and a["rows"][-1].get("dead", false):
				continue
			var row := _sample(a)
			a["rows"].append(row)
			if is_finite(row.get("L", NAN)) and is_finite(row.get("R", NAN)):
				csv.append("%s,%d,%d,%.4f,%.5f,%.5f,%.5f,%.5f" % [a["label"], a["kind"], p,
					row["clock"], row["by"], row["L"], row["R"], minf(row["L"], row["R"]) - row["by"]])
	say("采样：相位=%d（含初始态），clock %.3f → %.3f h" % [
		actors[0]["rows"].size() if actors.size() else 0,
		actors[0]["rows"][0]["clock"] if actors.size() else NAN,
		actors[0]["rows"][-1]["clock"] if actors.size() else NAN])

	# ---- 逐位判读 ----
	for a in actors:
		_judge(a)
	_compare_kinds(actors)
	_report_shades(actors)

	say("判定：checks=%d errors=%d  → %s" % [checks, errors, "FAIL" if errors > 0 else "PASS"])
	_flush(1 if errors > 0 else 0)

# ---------------------------------------------------------------- tick 入口定位

func _try_tick(node: Node, dt: float) -> bool:
	if node == null or not node.has_method("tick"):
		return false
	var folk = node.get("folk")
	if folk == null or (folk as Dictionary).is_empty():
		return false
	if node.get("strollers") == null or node.get("clock") == null:
		return false
	var c0: float = node.get("clock")
	node.call("tick", dt)
	return absf(float(node.get("clock")) - c0 - dt) < 1e-6

func _find_ticker() -> Node:
	var cands: Array = [app]
	for c in app.find_children("*", "Node", true, false):
		cands.append(c)
	for c in cands:
		if _try_tick(c, 0.01):
			var scr = c.get_script()
			tick_note = "%s@%s" % [String(c.name), scr.resource_path if scr else "无脚本"]
			return c
	return null

# ---------------------------------------------------------------- 演员收集

func _collect_actors() -> Array:
	var out: Array = []
	var folk: Dictionary = ticker.get("folk")
	var strollers: Array = ticker.get("strollers")
	for key in folk:
		var body = folk[key]
		if body is Node3D and body.has_meta(&"winter_kind"):
			var k := int(body.get_meta(&"winter_kind"))
			if k >= 6 and k <= 11:
				out.append({"grp": "day", "label": "日班folk#%d" % key, "uid": int(key),
					"kind": k, "body": body, "rows": [], "nan_keys": {}, "yaw_fallback": 0})
	for i in strollers.size():
		var body = strollers[i]
		if body is Node3D and body.has_meta(&"winter_kind"):
			var k := int(body.get_meta(&"winter_kind"))
			if k >= 6 and k <= 11:
				out.append({"grp": "night", "label": "夜市stroll#%d" % (18 + i), "uid": 18 + i,
					"kind": k, "body": body, "rows": [], "nan_keys": {}, "yaw_fallback": 0})
	out.sort_custom(func(x, y):
		if x["grp"] != y["grp"]:
			return x["grp"] == "day"
		return x["uid"] < y["uid"])
	return out

# ---------------------------------------------------------------- 几何工具

func faces_of(mesh: Mesh) -> PackedVector3Array:
	if mesh == null:
		return PackedVector3Array()
	var key := mesh.get_rid()
	if not face_cache.has(key):
		face_cache[key] = mesh.get_faces()
	return face_cache[key]

## Joinery 缓冲按 16 浮点/实例：行主序仿射三行 + 颜色/tag（winter_joinery._add 的写入顺序）。
func inst_xform(buf: PackedFloat32Array, n: int) -> Transform3D:
	var i := 16 * n
	return Transform3D(
		Basis(Vector3(buf[i], buf[i + 4], buf[i + 8]),
			Vector3(buf[i + 1], buf[i + 5], buf[i + 9]),
			Vector3(buf[i + 2], buf[i + 6], buf[i + 10])),
		Vector3(buf[i + 3], buf[i + 7], buf[i + 11]))

func in_shade(mmi: Node, body: Node) -> bool:
	var n: Node = mmi
	while n != null and n != body:
		if n.name == &"Shade":
			return true
		n = n.get_parent()
	return false

func visible_mmis(body: Node3D, joinery_only: bool) -> Array:
	var out: Array = []
	if body == null:
		return out
	for mmi in body.find_children("*", "MultiMeshInstance3D", true, false):
		if mmi.multimesh == null or mmi.multimesh.instance_count <= 0:
			continue
		if not mmi.visible:  # 旧 Batch 脚/购物袋在 uid<40 时已被 hide()
			continue
		if joinery_only and not String(mmi.name).begins_with("Joinery"):
			continue
		if in_shade(mmi, body):
			continue
		out.append(mmi)
	return out

func _chain_yaw_bad(body: Node3D) -> String:
	for nn in ["", "Head", "Torso", "Left", "Right", "PawL", "PawR", "Tail"]:
		var n: Node = body if nn.is_empty() else body.get_node_or_null(nn)
		if n == null:
			continue
		var b: Basis = (n as Node3D).global_transform.basis
		if absf(b.y.x) > 1e-5 or absf(b.y.z) > 1e-5 or b.y.y <= 0.0:
			return "(root)" if nn.is_empty() else nn
	return ""

## 相位 0 全量扫：身体包络（世界 min/max）、左右脚底 MMI 的局部最低点（供各相位复用）、
## 脚底脚印范围、旧阴影垫偏置。全部顶点级，不看关节原点。
func _scan_actor(a: Dictionary) -> void:
	var body: Node3D = a["body"]
	if not is_instance_valid(body):
		a["dead_scan"] = true
		return
	var all := visible_mmis(body, false)
	a["sole_l"] = []
	a["sole_r"] = []
	var min_y := INF
	var max_y := -INF
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	var ops := 0
	for mmi in all:
		var xf: Transform3D = mmi.global_transform
		var faces := faces_of(mmi.multimesh.mesh)
		var buf: PackedFloat32Array = mmi.multimesh.get_buffer()
		var count: int = mmi.multimesh.instance_count
		if buf.size() < count * 16 or faces.is_empty():
			a["skipped_mmis"] = int(a.get("skipped_mmis", 0)) + 1
			continue
		ops += count * faces.size()
		var joinery := String(mmi.name).begins_with("Joinery")
		var vmin := Vector3.ZERO
		var have := false
		for n in count:
			var t := xf * inst_xform(buf, n)
			var tl := inst_xform(buf, n)
			for v in faces:
				var pw := t * v
				if pw.y < min_y: min_y = pw.y
				if pw.y > max_y: max_y = pw.y
				if pw.x < min_x: min_x = pw.x
				if pw.x > max_x: max_x = pw.x
				if pw.z < min_z: min_z = pw.z
				if pw.z > max_z: max_z = pw.z
				var pl := tl * v
				if not have or pl.y < vmin.y:
					vmin = pl
					have = true
		# 只有脚底（Left/Right 子树的 Joinery）登记复用点
		if joinery and (in_tree_of(mmi, body.get_node_or_null("Left")) or in_tree_of(mmi, body.get_node_or_null("Right"))):
			var rec := {"mmi": mmi, "vmin": vmin}
			if in_tree_of(mmi, body.get_node_or_null("Left")):
				a["sole_l"].append(rec)
			else:
				a["sole_r"].append(rec)
	a["size"] = {"H": max_y - min_y, "W": max_x - min_x, "D": max_z - min_z,
		"top": max_y, "low": min_y, "min_x": min_x, "max_x": max_x, "min_z": min_z, "max_z": max_z}
	a["scan_ops"] = ops
	# 脚底脚印（世界 x/z 范围，相对 body 原点）
	for side in ["l", "r"]:
		var fx0 := INF
		var fx1 := -INF
		var fz0 := INF
		var fz1 := -INF
		for rec in a["sole_" + side]:
			var mmi: Node3D = rec["mmi"]
			var xf: Transform3D = mmi.global_transform
			var pw: Vector3 = xf * (rec["vmin"] as Vector3)
			# 最低点只是单点；脚印用 MMI 局部 AABB 角点估界（仅供量体参考，不判接地）
			var bb: AABB = mmi.multimesh.mesh.get_aabb()
			for cx in [bb.position.x, bb.end.x]:
				for cy in [bb.position.y, bb.end.y]:
					for cz in [bb.position.z, bb.end.z]:
						var pw2 := xf * Vector3(cx, cy, cz)
						fx0 = minf(fx0, pw2.x); fx1 = maxf(fx1, pw2.x)
						fz0 = minf(fz0, pw2.z); fz1 = maxf(fz1, pw2.z)
		a["foot_" + side] = {"w": fx1 - fx0, "d": fz1 - fz0,
			"cx": (fx0 + fx1) * .5 - body.global_position.x,
			"cz": (fz0 + fz1) * .5 - body.global_position.z}
	# 旧阴影垫偏置（供参考，不参与判定）
	var shade := []
	for mmi in body.find_children("*", "MultiMeshInstance3D", true, false):
		if mmi.multimesh == null or mmi.multimesh.instance_count <= 0:
			continue
		if in_shade(mmi, body):
			shade.append(mmi)
	a["shade_n"] = shade.size()
	a["shade_dy"] = NAN
	if shade.size():
		var sy := INF
		for mmi in shade:
			var xf: Transform3D = mmi.global_transform
			var faces := faces_of(mmi.multimesh.mesh)
			var buf: PackedFloat32Array = mmi.multimesh.get_buffer()
			if buf.size() < mmi.multimesh.instance_count * 16 or faces.is_empty():
				continue
			for n in mmi.multimesh.instance_count:
				var t := xf * inst_xform(buf, n)
				for v in faces:
					sy = minf(sy, (t * v).y)
		a["shade_dy"] = sy - body.global_position.y if is_finite(sy) else NAN

func in_tree_of(node: Node, ancestor: Node) -> bool:
	if node == null or ancestor == null:
		return false
	var n: Node = node
	while n != null:
		if n == ancestor:
			return true
		n = n.get_parent()
	return false

# ---------------------------------------------------------------- 相位采样

func _sole_min(a: Dictionary, side: String, yaw_ok: bool) -> float:
	var best := INF
	for rec in a["sole_" + side]:
		var mmi: Node3D = rec["mmi"]
		if not is_instance_valid(mmi):
			continue
		if yaw_ok:
			# 链上只有偏航+平移+正向缩放时，最低顶点不变，直接变换登记点（精确）
			best = minf(best, (mmi.global_transform * (rec["vmin"] as Vector3)).y)
		else:
			# 出现俯仰/滚转（新步态可能引入）：全顶点重扫，保持精确
			var faces := faces_of(mmi.multimesh.mesh)
			var buf: PackedFloat32Array = mmi.multimesh.get_buffer()
			var xf: Transform3D = mmi.global_transform
			if buf.size() < mmi.multimesh.instance_count * 16 or faces.is_empty():
				continue
			for n in mmi.multimesh.instance_count:
				var t := xf * inst_xform(buf, n)
				for v in faces:
					best = minf(best, (t * v).y)
	return best

func _sample(a: Dictionary) -> Dictionary:
	var body: Node3D = a["body"]
	var row := {}
	if not is_instance_valid(body) or a.get("dead_scan", false):
		row["dead"] = true
		return row
	var bog := body.global_transform
	row["clock"] = float(ticker.get("clock"))
	row["bx"] = bog.origin.x
	row["by"] = bog.origin.y
	row["bz"] = bog.origin.z
	var yaw_bad := _chain_yaw_bad(body)
	row["yaw_ok"] = yaw_bad.is_empty()
	if not yaw_bad.is_empty():
		a["yaw_fallback"] = int(a["yaw_fallback"]) + 1
		if not a.has("yaw_node"):
			a["yaw_node"] = yaw_bad
	row["L"] = _sole_min(a, "l", yaw_bad.is_empty())
	row["R"] = _sole_min(a, "r", yaw_bad.is_empty())
	var lf: Node3D = body.get_node_or_null("Left")
	var rt: Node3D = body.get_node_or_null("Right")
	var pl: Node3D = body.get_node_or_null("PawL")
	var pr: Node3D = body.get_node_or_null("PawR")
	row["Lfy"] = lf.position.y if lf else NAN
	row["Rfy"] = rt.position.y if rt else NAN
	row["Lfz"] = lf.position.z if lf else NAN
	row["Rfz"] = rt.position.z if rt else NAN
	row["Plz"] = pl.position.z if pl else NAN
	row["Prz"] = pr.position.z if pr else NAN
	row["step"] = NAN
	row["pace"] = NAN
	var state = ticker.get("state")
	if a["grp"] == "day" and state != null and state.has("walkers"):
		for w in state["walkers"]:
			if int(w.get("n")) == int(a["uid"]):
				row["step"] = float(w.get("step"))
				row["pace"] = float(w.get("pace"))
				break
	for k in ["L", "R", "Lfz", "Rfz", "Lfy", "Rfy", "Plz", "Prz", "bx", "by", "bz", "clock"]:
		if not is_finite(row[k]):
			a["nan_keys"][k] = int(a["nan_keys"].get(k, 0)) + 1
	return row

# ---------------------------------------------------------------- 统计与判读

func _std(series: Array) -> float:
	var xs: Array[float] = []
	for v in series:
		if is_finite(v):
			xs.append(v)
	if xs.size() < 2:
		return NAN
	var m := 0.0
	for v in xs:
		m += v
	m /= xs.size()
	var s := 0.0
	for v in xs:
		s += (v - m) * (v - m)
	return sqrt(s / xs.size())

func _corr(xs: Array, ys: Array) -> float:
	var p: Array = []
	for i in mini(xs.size(), ys.size()):
		if is_finite(xs[i]) and is_finite(ys[i]):
			p.append([xs[i], ys[i]])
	if p.size() < 3:
		return NAN
	var mx := 0.0
	var my := 0.0
	for q in p:
		mx += q[0]
		my += q[1]
	mx /= p.size()
	my /= p.size()
	var sxy := 0.0
	var sxx := 0.0
	var syy := 0.0
	for q in p:
		sxy += (q[0] - mx) * (q[1] - my)
		sxx += (q[0] - mx) * (q[0] - mx)
		syy += (q[1] - my) * (q[1] - my)
	if sxx <= 1e-12 or syy <= 1e-12:
		return NAN
	return sxy / sqrt(sxx * syy)

func _judge(a: Dictionary) -> void:
	var body: Node3D = a["body"]
	var rows: Array = a["rows"]
	var label: String = a["label"]
	var nmis_l: int = a["sole_l"].size()
	var nmis_r: int = a["sole_r"].size()
	ok(nmis_l > 0 and nmis_r > 0, "feet_" + label,
		"可见 Joinery 脚底批 L=%d R=%d（Left/Right 子树，顶点级）" % [nmis_l, nmis_r])
	var nan_keys: Dictionary = a["nan_keys"]
	ok(nan_keys.is_empty(), "nan_" + label,
		"" if nan_keys.is_empty() else str(nan_keys))
	if a.get("dead_scan", false) or (rows.size() and rows[-1].get("dead", false)):
		ok(false, "alive_" + label, "采样期间被移除")
		return

	var sup_rel: Array[float] = []
	var sole_min := INF
	var sole_max := -INF
	var moved := 0.0
	var prev := Vector3(NAN, NAN, NAN)
	var lfy: Array[float] = []
	var rfy: Array[float] = []
	var lfz: Array[float] = []
	var rfz: Array[float] = []
	var plz: Array[float] = []
	var prz: Array[float] = []
	var lsole: Array[float] = []
	var rsole: Array[float] = []
	for r in rows:
		if r.get("dead", false):
			continue
		var s := minf(r["L"], r["R"])
		if is_finite(s):
			sup_rel.append(s - r["by"])
			sole_min = minf(sole_min, s)
			sole_max = maxf(sole_max, maxf(r["L"], r["R"]))
			lsole.append(r["L"])
			rsole.append(r["R"])
		var cur := Vector3(r["bx"], r["by"], r["bz"])
		if is_finite(prev.x):
			moved += cur.distance_to(prev)
		prev = cur
		for arr in [[lfy, r["Lfy"]], [rfy, r["Rfy"]], [lfz, r["Lfz"]], [rfz, r["Rfz"]],
				[plz, r["Plz"]], [prz, r["Prz"]]]:
			if is_finite(arr[1]):
				arr[0].append(arr[1])

	var floor_rel: float = NAN
	var lift := NAN
	if sup_rel.size():
		floor_rel = sup_rel.min()
		lift = 0.0
		for v in sup_rel:
			lift = maxf(lift, v - floor_rel)
	var stance_ok := is_finite(lift) and lift <= EPS_NUM
	ok(stance_ok, "stance_" + label,
		"最低支撑面(相对body)=%s  最大抬离=%s（容差1e-4，逐相位至少一只脚踩地）" % [
			fmt(floor_rel), fmt(lift)])
	ok(sole_min >= -EPS_NUM, "ground_" + label,
		"脚底世界y 最小=%s(L %s / R %s) 最大=%s（设计参考面 0，负值即穿地）" % [
			fmt(sole_min), fmt(_minmax(lsole, true)), fmt(_minmax(rsole, true)), fmt(sole_max)])

	var foot_y_std := maxf(_std(lsole), _std(rsole))
	var foot_z_std := maxf(_std(lfz), _std(rfz))
	var paw_z_std := maxf(_std(plz), _std(prz))
	var corr_l := _corr(lfz, plz)
	var corr_r := _corr(rfz, prz)
	var gait_ok := foot_y_std > 1e-4 or foot_z_std > 1e-4 or moved > 0.02
	ok(gait_ok, "gait_" + label,
		"脚底y振幅std=%s 脚z振幅std=%s 位移=%s m 相位数=%d" % [
			fmt(foot_y_std), fmt(foot_z_std), fmt(moved, 2), sup_rel.size()])
	var paw_ok := true
	if gait_ok and foot_z_std > 1e-4:
		paw_ok = paw_z_std > 1e-5
	ok(paw_ok, "paws_" + label,
		"爪z振幅std=%s  爪-脚相关 L=%s R=%s（负值=正常反相摆动）" % [
			fmt(paw_z_std), fmt(corr_l, 2), fmt(corr_r, 2)])

	var size: Dictionary = a["size"]
	var kf := int(a["kind"])
	a["H"] = size["H"]
	a["W"] = size["W"]
	var yaw_fb := int(a["yaw_fallback"])
	if yaw_fb > 0:
		say("INFO  %s 有 %d 个相位出现非偏航姿态（来源节点=%s），脚底已回退为该相位全顶点重扫" % [
			label, yaw_fb, str(a.get("yaw_node", "?"))])
	say("量表  %s kind=%d uid=%d  scale=%s  k0=%s  H=%s W=%s D=%s  扫描顶点×实例=%d" % [
		label, kf, a["uid"], str(body.scale), fmt(float(body.get_meta(&"winter_unit")), 3),
		fmt(size["H"]), fmt(size["W"]), fmt(size["D"]), int(a["scan_ops"])])
	say("量表  %s  脚印 L 宽%s×深%s@z偏%s  R 宽%s×深%s@z偏%s  脚底y[%s, %s]  关节脚y L[%s,%s] R[%s,%s]" % [
		label, fmt(a["foot_l"]["w"]), fmt(a["foot_l"]["d"]), fmt(a["foot_l"]["cz"]),
		fmt(a["foot_r"]["w"]), fmt(a["foot_r"]["d"]), fmt(a["foot_r"]["cz"]),
		fmt(sole_min), fmt(sole_max),
		fmt(_minmax(lfy, true)), fmt(_minmax(lfy, false)),
		fmt(_minmax(rfy, true)), fmt(_minmax(rfy, false))])
	var by_lo := _minmax(rows.map(func(r): return r.get("by", NAN)), true)
	var by_hi := _minmax(rows.map(func(r): return r.get("by", NAN)), false)
	say("量表  %s  支撑面(相对body) min=%s max=%s  body_y范围=[%s, %s]  Shade垫=%d个 偏置=%s" % [
		label, fmt(floor_rel), fmt(floor_rel + lift), fmt(by_lo), fmt(by_hi),
		int(a["shade_n"]), fmt(a["shade_dy"])])

func _minmax(arr: Array, want_min: bool) -> float:
	var best := NAN
	for v in arr:
		if not is_finite(v):
			continue
		if not is_finite(best) or (want_min and v < best) or (not want_min and v > best):
			best = v
	return best

func _compare_kinds(actors: Array) -> void:
	var by_kind := {}
	for a in actors:
		if not a.has("H"):
			continue
		var k := int(a["kind"])
		if not by_kind.has(k):
			by_kind[k] = []
		by_kind[k].append(a)
	say("量体对比（世界高 H = 最高顶点−最低脚底，米）：")
	var h9_max := -INF
	var others_min := INF
	for k in [6, 7, 8, 9, 10, 11]:
		if not by_kind.has(k):
			say("  kind=%d  无样本" % k)
			continue
		var hs: Array = []
		var tops: Array = []
		for a in by_kind[k]:
			hs.append(float(a["H"]))
			tops.append(float(a["size"]["top"]))
		var hmax: float = hs.max()
		var hmin: float = hs.min()
		say("  kind=%d  n=%d  H=[%s, %s]  顶高=[%s, %s]  W样本=%s" % [k, hs.size(), fmt(hmin), fmt(hmax),
			fmt(tops.min()), fmt(tops.max()),
			str(by_kind[k].map(func(a): return fmt(float(a["W"]), 3)))])
		if k == 9:
			h9_max = hmax
		else:
			others_min = minf(others_min, hmin)
	if h9_max > -INF and others_min < INF:
		ok(h9_max < others_min, "penguin_smallest",
			"企鹅(9)最高 H=%s < 其余五种最低 H=%s" % [fmt(h9_max), fmt(others_min)])
	else:
		ok(false, "penguin_smallest", "样本不足：企鹅 %s 其他 %s" % [fmt(h9_max), fmt(others_min)])

func _report_shades(actors: Array) -> void:
	var parts: Array[String] = []
	for a in actors:
		parts.append("%s=%s" % [a["label"], fmt(a["shade_dy"])])
	say("旧阴影垫偏置（Shade 子树最低点−body原点y，不参与判定，仅供参考）：%s" % "  ".join(parts))

# ---------------------------------------------------------------- 落盘

func _flush(code: int) -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path(LOG_PATH), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	var g := FileAccess.open(ProjectSettings.globalize_path(CSV_PATH), FileAccess.WRITE)
	if g:
		g.store_string("\n".join(csv) + "\n")
		g.close()
	print("== snow_neighbor_fit done checks=%d errors=%d log=%s csv=%s ==" % [
		checks, errors, LOG_PATH, CSV_PATH])
	quit(code)
