extends SceneTree
## game/nobi_study/rabbit_lift.gd 无头自测：契约、循环连续、真实头身连接、双手可见且贴身、托手贴合、互不穿插、叠高接触。
## 运行：Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --path game --script res://tests/rabbit_lift.gd

const Lift = preload("res://nobi_study/rabbit_lift.gd")
const Rabbit = preload("res://nobi_study/nobi.gd")
const CELS := ["smile", "beam", "wow", "laugh", "sleep", "wink", "shy", "pout", "tear", "love", "blink", "joy"]
const BASE := Rabbit.BASE
const HEROES := ["Nobi", "Bobo", "Bibi"]
# 内缩椭球用于发现明显的穿插。外轮廓和描边另看隔离画面。
const CORE := {"head": [Vector3(0, 16, 2), Vector3(82, 60, 66)], "body": [Vector3(0, 2, 0), Vector3(50, 24, 34)],
	"left_hand": [Vector3.ZERO, Vector3(10, 10, 10)], "right_hand": [Vector3.ZERO, Vector3(10, 10, 10)],
	"left_foot": [Vector3.ZERO, Vector3(10, 8, 10)], "right_foot": [Vector3.ZERO, Vector3(10, 8, 10)]}
const CORE_PARTS := ["head", "body", "left_hand", "right_hand", "left_foot", "right_foot"]

var models := {}
var verts := {}
var triangles := {}
var dbg_pair := ""
var checks := 0
var failed := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 30:
			push_error(msg)

func _model(key: String):
	if models.has(key): return models[key]
	var m = Rabbit.new()
	m.hero = key.substr(2)
	root.add_child(m)
	if m.hero=="Bibi" and "--v17" not in OS.get_cmdline_user_args():
		var skull:MeshInstance3D=m.parts.head.get_child(0)
		skull.mesh=preload("res://nobi_study/bibi_round.gd").build(skull.mesh,"--soft" in OS.get_cmdline_user_args())
	models[key] = m
	return m

func _prepare() -> void:
	for key in ["A:Nobi", "B:Nobi", "A:Bobo", "B:Bobo", "A:Bibi", "B:Bibi"]:
		var m = _model(key)
		for i in 2:
			await process_frame
		for part in CORE_PARTS:
			var mesh: ArrayMesh = m.parts[part].get_child(0).mesh
			var src: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var stride := 1 if part == "body" else (2 if part == "head" else 6)
			var out := PackedVector3Array()
			var i := 0
			while i < src.size():
				out.append(src[i])
				i += stride
			verts[key + "/" + part] = out

func _apply(key: String, state: Dictionary, t: float) -> void:
	var m = _model(key)
	m.animate(state.pose, state.cel, t * 3.2 / Lift.DURATION, false)
	var xf := Transform3D(Basis(Vector3.UP, state.yaw), state.pos)
	m.parts.head.set_meta("world", xf)
	for part in m.parts:
		var j: Node3D = m.parts[part]
		j.set_meta("w", xf * j.transform)

func _world_verts(key: String, part: String) -> PackedVector3Array:
	var m = _model(key)
	var w: Transform3D = m.parts[part].get_meta("w")
	var src: PackedVector3Array = verts[key + "/" + part]
	var out := PackedVector3Array()
	out.resize(src.size())
	for i in src.size():
		out[i] = w * src[i]
	return out

func _abs_hands(pose: Dictionary) -> Dictionary:
	# 按 nobi.animate 的规则还原手掌关节位置（模型局部）。
	var out := {}
	for side in [-1.0, 1.0]:
		var key := "left_hand" if side < 0.0 else "right_hand"
		var sh: Transform3D = pose[key]
		var off := sh.origin
		off.x += side * minf(5.0, absf(off.z) * 0.28)
		out[key] = BASE[key] + off
	return out

func _pair_collision(a_key: String, b_key: String) -> float:
	var worst := 0.0
	var ma = _model(a_key)
	for kb in CORE_PARTS:
		var bv := _world_verts(b_key, kb)
		for ka in CORE_PARTS:
			var inv: Transform3D = (ma.parts[ka].get_meta("w") as Transform3D).affine_inverse()
			var c: Vector3 = CORE[ka][0]
			var r: Vector3 = CORE[ka][1]
			for p in bv:
				var q := (inv * p - c) / r
				var d := q.length()
				if d < 1.0:
					var depth := (1.0 - d) * minf(r.x, minf(r.y, r.z))
					if depth > worst:
						worst = depth
						dbg_pair = "%s/%s in A.%s" % [b_key, kb, ka]
	return worst

func _check_contract(kind: String) -> void:
	for t in [0.0, 0.37, 1.25, 2.5, 3.9, 4.99, 5.0, -0.4, 7.3]:
		var out: Array = Lift.sample(kind, t)
		check(out.size() == 2, "%s t=%.2f 应返回两项" % [kind, t])
		for i in 2:
			var s: Dictionary = out[i]
			for k in ["pos", "yaw", "pose", "cel"]:
				check(s.has(k), "%s[%d] 缺少 %s" % [kind, i, k])
			check(s.pos is Vector3 and s.pos.is_finite(), "%s[%d] pos 非法" % [kind, i])
			check(s.yaw is float and is_finite(s.yaw), "%s[%d] yaw 非法" % [kind, i])
			check(s.cel in CELS, "%s[%d] cel 非法 %s" % [kind, i, str(s.cel)])
			for key in ["head", "body", "left_hand", "right_hand", "left_foot", "right_foot", "tail"]:
				var tr: Transform3D = s.pose[key]
				check(tr.origin.is_finite() and tr.basis.x.is_finite() and tr.basis.y.is_finite() and tr.basis.z.is_finite(),
					"%s[%d] %s 非有限" % [kind, i, key])
	check(str(Lift.sample(kind, 0.0)) == str(Lift.sample(kind, 5.0)), "%s t=0 与 t=5 应完全一致" % kind)
	var idle: Array = Lift.sample(kind, 0.0)
	for i in 2:
		check(idle[i].cel == "smile", "%s[%d] 首尾应为 smile" % [kind, i])
		for key in ["head", "body", "left_hand", "right_hand", "left_foot", "right_foot"]:
			var tr: Transform3D = idle[i].pose[key]
			check(tr.origin.length() < 0.001 and tr.basis.is_equal_approx(Basis.IDENTITY), "%s[%d] t=0 %s 非待机" % [kind, i, key])

func _check_continuity(kind: String) -> void:
	var dt := 1.0 / 120.0
	var prev: Array = Lift.sample(kind, 0.0)
	var max_pos := 0.0
	var max_yaw := 0.0
	var max_hand := 0.0
	for k in range(1, 601):
		var cur: Array = Lift.sample(kind, k * dt)
		for i in 2:
			max_pos = maxf(max_pos, (cur[i].pos - prev[i].pos).length())
			max_yaw = maxf(max_yaw, absf(wrapf(cur[i].yaw - prev[i].yaw, -PI, PI)))
			var ph: Dictionary = _abs_hands(prev[i].pose)
			var ch: Dictionary = _abs_hands(cur[i].pose)
			for key in ph:
				max_hand = maxf(max_hand, (ch[key] - ph[key]).length())
		prev = cur
	check(max_pos < 14.0, "%s 位置帧间跳变 %.1fpx (1/120s)" % [kind, max_pos])
	check(max_yaw < 0.06, "%s yaw 帧间跳变 %.3f" % [kind, max_yaw])
	check(max_hand < 16.0, "%s 手掌帧间跳变 %.1fpx" % [kind, max_hand])
	var a: Array = Lift.sample(kind, 0.02)
	var z: Array = Lift.sample(kind, 0.0)
	var b: Array = Lift.sample(kind, 4.98)
	for i in 2:
		var v0: float = (a[i].pos - z[i].pos).length()
		var v1: float = (z[i].pos - b[i].pos).length()
		check(absf(v0 - v1) < 0.6, "%s[%d] 首尾速度不连续 %.3f/%.3f" % [kind, i, v0, v1])

func _check_body(key: String, state: Dictionary, t: float, where: String) -> void:
	_apply(key, state, t)
	var m = _model(key)
	var xf: Transform3D = m.parts.head.get_meta("world")
	var body_w: Transform3D = xf * m.parts.body.transform
	var head_w: Transform3D = xf * m.parts.head.transform
	var anchor: Vector3 = body_w * Vector3(0, 70, 0)
	# 头颈连接：横向随躯干转动，不允许向上拔起。
	var hx := head_w.origin.x - anchor.x
	var hz := head_w.origin.z - anchor.z
	var hy := head_w.origin.y - anchor.y
	check(Vector2(hx, hz).length() <= 8.05, "%s %s 头相对躯干横向偏移 %.1f" % [where, key, Vector2(hx, hz).length()])
	check(hy <= 0.05, "%s %s 头向上脱离躯干 %.2f" % [where, key, hy])
	# 真实网格：头底与躯干顶仍有重叠。
	var head_lo := INF
	var inv_head := head_w.affine_inverse()
	for p in _world_verts(key, "head"):
		var q: Vector3 = inv_head * p
		if absf(q.x) <= 25.0 and absf(q.z) <= 30.0:
			head_lo = minf(head_lo, p.y)
	var body_hi := -INF
	var inv_body := body_w.affine_inverse()
	for p in _world_verts(key, "body"):
		var q: Vector3 = inv_body * p
		if absf(q.x) <= 25.0 and absf(q.z) <= 30.0:
			body_hi = maxf(body_hi, p.y)
	check(body_hi - head_lo >= 10.0, "%s %s 头身网格重叠不足 %.1f" % [where, key, body_hi - head_lo])

func _check_hands(key: String, state: Dictionary, t: float, where: String, loose := false) -> void:
	_apply(key, state, t)
	var m = _model(key)
	var xf: Transform3D = m.parts.head.get_meta("world")
	var want := _abs_hands(state.pose)
	for hand in ["left_hand", "right_hand"]:
		var actual: Vector3 = xf * m.parts[hand].position
		var target: Vector3 = xf * want[hand]
		check(actual.distance_to(target) < 0.05, "%s %s %s 落点偏差 %.2f" % [where, key, hand, actual.distance_to(target)])
		# 手不能埋进自己的头或躯干，必须可见。
		var in_body: Vector3 = (m.parts.body.get_meta("w") as Transform3D).affine_inverse() * actual
		var qb := (in_body - CORE.body[0]) / (CORE.body[1] * 1.04)
		check(qb.length() >= 1.0, "%s %s %s 埋入躯干 %.2f" % [where, key, hand, qb.length()])
		var in_head: Vector3 = (m.parts.head.get_meta("w") as Transform3D).affine_inverse() * actual
		var qh := (in_head - CORE.head[0]) / (CORE.head[1] * 1.04)
		check(qh.length() >= 1.0, "%s %s %s 埋入头部 %.2f" % [where, key, hand, qh.length()])
		if loose:
			continue
		# 非托举者：手掌必须贴着肩侧，偏移受限、不飞离。
		var local: Vector3 = m.parts[hand].position
		var off: Vector3 = local - (BASE[hand] as Vector3)
		check(absf(off.x) <= 8.0 and off.y >= -1.0 and off.y <= 16.0, "%s %s %s 偏移越界 (%.1f,%.1f,%.1f)" % [where, key, hand, off.x, off.y, off.z])
		# 手与肩侧躯干表面不能脱开太远。
		var near := INF
		var bv := _world_verts(key, "body")
		for p in bv:
			near = minf(near, actual.distance_to(p))
		check(near <= 15.5, "%s %s %s 离躯干 %.1fpx 像悬空" % [where, key, hand, near])

func _lift_metrics(a_hero: String, b_hero: String) -> void:
	var ak := "A:" + a_hero
	var bk := "B:" + b_hero
	var worst_col := 0.0
	var worst_col_t := 0.0
	var min_body := INF
	var max_body := 0.0
	for k in 150:
		var t := k * (5.0 / 150.0)
		var out: Array = Lift.sample("lift", t)
		_apply(ak, out[0], t)
		_apply(bk, out[1], t)
		_check_body(ak, out[0], t, "lift %.2f A" % t)
		_check_body(bk, out[1], t, "lift %.2f B" % t)
		_check_hands(ak, out[0], t, "lift %.2f A" % t, true)
		if k % 3 == 0:
			_check_hands(bk, out[1], t, "lift %.2f B" % t)
		var col := _pair_collision(ak, bk)
		if col > worst_col:
			worst_col = col
			worst_col_t = t
		if t >= 0.46 and t <= 4.20:
			var ma = _model(ak)
			var mb = _model(bk)
			var xf: Transform3D = ma.parts.head.get_meta("world")
			var body_pts := _world_verts(bk, "body")
			for hand in ["left_hand", "right_hand"]:
				var paw: Vector3 = xf * ma.parts[hand].position
				var near := INF
				for p in body_pts:
					near = minf(near, paw.distance_to(p))
				min_body = minf(min_body, near)
				max_body = maxf(max_body, near)
				check(near >= 7.0 and near <= 13.0, "lift %.2f %s 托手 %s 离腰腹 %.1fpx" % [t, bk, hand, near])
				for fk in ["left_foot", "right_foot"]:
					var fw: Transform3D = mb.parts[fk].get_meta("w")
					var q := (fw.affine_inverse() * paw) / Vector3(16.0 + 12.0, 10.0 + 12.0, 15.0 + 12.0)
					check(q.length() >= 1.0, "lift %.2f %s 托手 %s 与 %s 相碰 %.2f" % [t, bk, hand, fk, q.length()])
				for fk in ["left_hand", "right_hand"]:
					var hp: Vector3 = (mb.parts[fk].get_meta("w") as Transform3D).origin
					check(hp.distance_to(paw) >= 8.5, "lift %.2f %s 托手 %s 压到被举者 %s %.1fpx" % [t, bk, hand, fk, hp.distance_to(paw)])
	check(worst_col < 1.0, "lift %s+%s 互穿 %.1fpx @%.2f (%s)" % [a_hero, b_hero, worst_col, worst_col_t, dbg_pair])
	print("lift %s+%s: 核心互穿 %.2fpx@%.2f [%s], 托手到腰腹面 %.1f..%.1fpx" % [a_hero, b_hero, worst_col, worst_col_t, dbg_pair, min_body, max_body])

func _tri(key: String) -> TriangleMesh:
	if triangles.has(key): return triangles[key]
	var mesh: Mesh = _model(key).parts["head"].get_child(0).mesh
	var tm := mesh.generate_triangle_mesh()
	triangles[key] = tm
	return tm

func _seat_gap(a_key: String, b_key: String, t: float) -> float:
	# 从上层底部采样点正上方垂直向下逐点打三角网，取 下层头表面y - 上层底面y 的最大值：
	# >0 为底面已压入下层头表面，<0 为悬空；没有任何命中点返回 -99。
	var out: Array = Lift.sample("stack", t)
	_apply(a_key, out[0], t)
	_apply(b_key, out[1], t)
	var tm := _tri(a_key)
	var hw: Transform3D = _model(a_key).parts.head.get_meta("w")
	var inv := hw.affine_inverse()
	var mb = _model(b_key)
	var xf: Transform3D = mb.parts.head.get_meta("world")
	var deep := -99.0
	for part in ["body", "left_foot", "right_foot"]:
		var w: Transform3D = xf * mb.parts[part].transform
		var step := 2 if part == "body" else 4
		var src: PackedVector3Array = verts[b_key + "/" + part]
		var idx := 0
		while idx < src.size():
			var lp: Vector3 = src[idx]
			idx += step
			if part == "body" and lp.y > -28.0: continue
			if part != "body" and lp.y > -6.0: continue
			var wp: Vector3 = w * lp
			var from: Vector3 = inv * Vector3(wp.x, 420.0, wp.z)
			var to: Vector3 = inv * Vector3(wp.x, wp.y - 40.0, wp.z)
			var hit: Dictionary = tm.intersect_segment(from, to)
			if hit.is_empty(): continue
			var hit_w: Vector3 = hw * (hit.position as Vector3)
			deep = maxf(deep, hit_w.y - wp.y)
	return deep

func _stack_metrics(a_hero: String, b_hero: String) -> void:
	var ak := "A:" + a_hero
	var bk := "B:" + b_hero
	var worst_col := 0.0
	var worst_col_t := 0.0
	var hold_pen := -99.0
	var hold_pen_t := 0.0
	for k in 150:
		var t := k * (5.0 / 150.0)
		var out: Array = Lift.sample("stack", t)
		_apply(ak, out[0], t)
		_apply(bk, out[1], t)
		_check_body(ak, out[0], t, "stack %.2f A" % t)
		_check_body(bk, out[1], t, "stack %.2f B" % t)
		check(out[0].pos.y == 0.0, "stack A 应站定地面")
		# 上层不得穿地（落地压扁时容许 ≤6px 挤压）。
		for part in ["left_foot", "right_foot", "body"]:
			var lo := INF
			for p in _world_verts(bk, part):
				lo = minf(lo, p.y)
			check(lo >= -6.0, "stack %.2f %s %s 穿地 %.1f" % [t, bk, part, lo])
		if k % 3 == 0:
			_check_hands(ak, out[0], t, "stack %.2f A" % t)
			_check_hands(bk, out[1], t, "stack %.2f B" % t)
		var col := _pair_collision(ak, bk)
		if col > worst_col:
			worst_col = col
			worst_col_t = t
		if t >= 1.30 and t <= 3.50:
			var g := _seat_gap(ak, bk, t)
			check(g >= -2.5, "stack %s 在下 %s 在上：悬空 %.1fpx @%.2f" % [a_hero, b_hero, g, t])
			if g > hold_pen:
				hold_pen = g
				hold_pen_t = t
	check(worst_col < 1.0, "stack %s+%s 互穿 %.1fpx @%.2f" % [a_hero, b_hero, worst_col, worst_col_t])
	check(hold_pen <= 7.5, "stack %s 在下 %s 在上：停留坐压过深 %.1fpx @%.2f" % [a_hero, b_hero, hold_pen, hold_pen_t])
	print("stack %s+%s: 核心互穿 %.2fpx@%.2f, 停留坐压 %.2fpx@%.2f" % [a_hero, b_hero, worst_col, worst_col_t, hold_pen, hold_pen_t])

func run() -> void:
	var src = load("res://nobi_study/rabbit_lift.gd") as GDScript
	check(src != null and src.can_instantiate(), "rabbit_lift.gd 无法加载")
	for kind in ["lift", "stack"]:
		_check_contract(kind)
		_check_continuity(kind)
	await _prepare()
	for a in HEROES:
		for b in HEROES:
			if a==b:continue
			_lift_metrics(a,b)
			_stack_metrics(a,b)
	print("Rabbit lift: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)
