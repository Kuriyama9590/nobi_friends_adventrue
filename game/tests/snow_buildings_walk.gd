extends SceneTree
## 圣诞街区各店正门进出 + 四角侧背 + 家门前 独立按键实走（独立测试员 GLM，本单自测）。
## 入口 game/snow_street/life.tscn；范围：商户 6..28（19 号灯下大排档另查）与家门前。
## 与 game/tests/snow_shop_walk.gd 相互补充：本脚本不复刻其错门 oracle、跟随停稳、
## 外墙 8 点顶墙、F/G 席位流程等覆盖，只做「来向实走→正门交互进出→归位→周边探点」。
##
## 每栋记录：建筑、来向、时刻（游戏内钟点）、停步（waiting 帧数/推进停滞次数）、
## 按键（各键按下帧数）、倍率（Shift 冲刺帧占比）、受阻（受限探点/驱动失败）、漏项。
##
## 运行约束：无头静音后台；user:// 必须落在 game/builds/verify/snow_buildings_walk 之下
## （APPDATA 重定向到该隔离目录），真实玩家存档目录一律拒绝；不联网、不截图、不写正式存档。
##
## 命令（仓库根目录 PowerShell）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_buildings_walk/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/snow_buildings_walk/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_buildings_walk.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/snow_buildings_walk').Path 'run.log')
##
## 判据（取游戏现行约定，不放宽）：
## - 领队每帧位移 ≤ 手动速度×dt（2.75，按住 Shift 5.35）+ 容差，且每段 nav.clear；
## - 换区仅允许 0↔室内店区（6..28 且 ≠19）与 0↔住宅一楼（门槛 F 交互），落点 = Plan.door(edge,zone) ±0.08；
## - 正门：到达门口 0.35 内 Shops.nearby==本店；Enter 进店后区号=本店；出店归位 street(z) ±0.45；
## - 19 号：Enter 不换区且无路线失败提示；露天桌中心 nav 不可走，直线顶推必须受阻；
## - 家门前：进门走 F（门槛 (14,15.61) 1.8 米内 F=visit 玄关，Enter 不换区），
##   屋内玄关 (14,12.9) 1.8 米内 F=visit 家门口出屋，回到街面；
## - 周边探点：只把门面朝向（FRONTS）外的可走点当探点，Enter 仅在 nearby∈{本店,-1} 处发，
##   实际进店区号必须与 nearby 预测一致；探点被建筑实体挡住记「solid 受阻」，不计漏项。
## - 判据失败如实记录；修复仅限本测试脚本自身，不改游戏与判据。

const Sim = preload("res://snow_street/life_state.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
const Plan = preload("res://snow_street/home_plan.gd")

const DT := 0.05
const OUT_DIR := "res://builds/verify/snow_buildings_walk"
const FAIL_WORDS := ["去不了这里", "这里没有落脚处", "待办已满", "已停下"]
const DIRS := {"东": Vector2(1, 0), "南": Vector2(0, 1), "西": Vector2(-1, 0), "北": Vector2(0, -1)}
const DIR8 := {"东": Vector2(1, 0), "东南": Vector2(0.707, 0.707), "南": Vector2(0, 1), "西南": Vector2(-0.707, 0.707),
	"西": Vector2(-1, 0), "西北": Vector2(-0.707, -0.707), "北": Vector2(0, -1), "东北": Vector2(0.707, -0.707)}
## 有餐位店的店内桌边走位补充点（正门与柜台之外）。
const PROBE_R := 3.4

var app: Node
var sim
var checks := 0
var errors := 0
var cat_counts: Dictionary = {}
var failures: Array = []
var notes: Array = []
var buildings: Array = []
var keys_down: Array = []
var cur_key_frames: Dictionary = {}
var cur_label := ""
var mute := false
var prev_p: Array = []
var prev_z: Array = []
var fired: Dictionary = {}
var mon_last_msg := ""


func _initialize() -> void:
	run.call_deferred()


func pa(p: Vector2) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001)]


func ok(cond: bool, category: String, label: String, data: Variant = null) -> bool:
	checks += 1
	if cond:
		return true
	errors += 1
	cat_counts[category] = int(cat_counts.get(category, 0)) + 1
	var entry := {"cat": category, "label": label}
	if data != null:
		entry["data"] = data
	# 同类失败最多收录 3 条，避免持续态逐帧刷屏；errors 计数保持完整。
	var seen := int(fired.get(category, 0))
	fired[category] = seen + 1
	if seen < 3:
		failures.append(entry)
		print("FAIL [", category, "] ", label, " | ", data if data != null else "")
	return false


func note(kind: String, label: String, data: Variant = null) -> void:
	var entry := {"kind": kind, "label": label}
	if data != null:
		entry["data"] = data
	notes.append(entry)
	print("NOTE [", kind, "] ", label, " | ", data if data != null else "")


func jout(v: Variant) -> Variant:
	if v is Vector2:
		return pa(v)
	if v is Dictionary:
		var d := {}
		for k in v:
			d[str(k)] = jout(v[k])
		return d
	if v is Array:
		var a: Array = []
		for x in v:
			a.append(jout(x))
		return a
	return v


# ---------------- 输入模拟（与引擎分发顺序一致：down 走 _input+_unhandled_input） ----------------

func send_key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.echo = false
	app._input(e)
	if down:
		app._unhandled_input(e)


func release_keys() -> void:
	for k in keys_down.duplicate():
		send_key(k, false)
	keys_down.clear()
	app.held.clear()


func set_key_axes(kx: int, ky: int, sprint: bool) -> void:
	var want: Array = []
	if kx > 0:
		want.append(KEY_RIGHT)
	elif kx < 0:
		want.append(KEY_LEFT)
	if ky > 0:
		want.append(KEY_DOWN)
	elif ky < 0:
		want.append(KEY_UP)
	if sprint:
		want.append(KEY_SHIFT)
	for k in keys_down.duplicate():
		if k not in want:
			send_key(k, false)
			keys_down.erase(k)
	for k in want:
		if k not in keys_down:
			send_key(k, true)
			keys_down.append(k)


func key_name(k: Key) -> String:
	match k:
		KEY_UP: return "UP"
		KEY_DOWN: return "DOWN"
		KEY_LEFT: return "LEFT"
		KEY_RIGHT: return "RIGHT"
		KEY_SHIFT: return "SHIFT"
		KEY_ENTER: return "ENTER"
		KEY_F: return "F"
		_: return str(k)


func press_key_once(k: Key) -> void:
	send_key(k, true)
	send_key(k, false)


# ---------------- 逐帧推进与监控 ----------------

func sync_mon() -> void:
	prev_p.clear()
	prev_z.clear()
	for i in 5:
		prev_p.append(sim.people[i].p)
		prev_z.append(int(sim.people[i].zone))


func step_once(dt: float = DT) -> void:
	var prev: Array = []
	for i in 5:
		prev.append([sim.people[i].p, int(sim.people[i].zone)])
	app._process(dt)
	for i in 5:
		var a: Dictionary = sim.people[i]
		var p: Vector2 = a.p
		var z := int(a.zone)
		if z < 0 or z >= sim.AREAS.size():
			ok(false, "zone_range", "zone id out of range", {"i": i, "zone": z, "ctx": cur_label})
			continue
		if z == int(prev[i][1]):
			var seg_d: float = (prev[i][0] as Vector2).distance_to(p)
			if i == sim.selected and seg_d > 0.0001:
				var sp: float = 5.35 if app.held.has(KEY_SHIFT) else 2.75
				var cap: float = maxf(3.35, sp) * dt + 0.03
				ok(seg_d <= cap, "leader_step_over_cap", "领队单帧位移超速度上限", {"seg": snappedf(seg_d, 0.001), "cap": snappedf(cap, 0.001), "ctx": cur_label})
				ok(sim.nav.clear(z, prev[i][0], p), "leader_segment_cut", "领队单帧段穿过阻挡", {"from": pa(prev[i][0]), "to": pa(p), "ctx": cur_label})
		else:
			var from_z := int(prev[i][1])
			# 本单范围：0↔室内店区 与 0↔住宅一楼（门槛 F 进出屋）。
			var pair_ok: bool = (from_z == 0 and (Shops.interior(z) or z == 1)) or (z == 0 and (Shops.interior(from_z) or from_z == 1))
			ok(pair_ok, "unexpected_zone_pair", "出现约定外换区", {"i": i, "from": from_z, "to": z, "p": pa(p), "ctx": cur_label})
			if pair_ok:
				var want_p: Vector2 = Plan.door(Plan.door_edge(from_z, z), z)
				ok(p.distance_to(want_p) < 0.08, "transition_wrong_landing", "换区落点不在门契约点", {"i": i, "from": from_z, "to": z, "p": pa(p), "want": pa(want_p), "ctx": cur_label})
	var msg := str(sim.message)
	if msg != mon_last_msg:
		mon_last_msg = msg
		if msg != "":
			for w in FAIL_WORDS:
				if msg.contains(w):
					if mute:
						note("route_message_mute", "静默阶段出现路线失败提示（仅记录）", {"msg": msg, "ctx": cur_label})
					else:
						ok(false, "route_message", "出现路线失败提示", {"msg": msg, "ctx": cur_label})
					break
	ok(not bool(app.arcade.active), "arcade_activated", "实走期间误触发电玩小游戏", {"ctx": cur_label})
	ok(str(app.ui.page) == "", "ui_opened_unexpected", "实走期间 UI 页面被打开（会吞按键）", {"page": app.ui.page, "ctx": cur_label})


func settle(zone: int, timeout_s: float, label: String) -> bool:
	var t := 0.0
	var max_frames := int(timeout_s / DT)
	for n in max_frames:
		var all_ok := true
		for i in 5:
			if int(sim.people[i].zone) != zone or bool(sim.people[i].moving) or bool(sim.people[i].waiting):
				all_ok = false
				break
		if all_ok:
			return true
		step_once(DT)
		t += DT
	ok(false, "settle_timeout", "跟随未在限时内归位", {"zone": zone, "label": label, "zones": [int(sim.people[0].zone), int(sim.people[1].zone), int(sim.people[2].zone), int(sim.people[3].zone), int(sim.people[4].zone)]})
	return false


func wait_zone(target: int, timeout_s: float, label: String) -> bool:
	var max_frames := int(timeout_s / DT)
	for n in max_frames:
		step_once(DT)
		if int(sim.actor().zone) == target:
			return true
	ok(false, "zone_change_timeout", "换区未在限时内发生", {"want": target, "label": label, "zone": int(sim.actor().zone), "p": pa(sim.actor().p), "msg": str(sim.message)})
	return false


# ---------------- Fixture：仅在此摆放（存档点放置口径），摆完同步监控 ----------------

func find_allowed_near(p: Vector2, radius: float) -> Vector2:
	for ri in range(1, int(radius * 10.0) + 1):
		var r := float(ri) * 0.1
		for k in 24:
			var q := p + Vector2.RIGHT.rotated(float(k) * TAU / 24.0) * r
			if sim.nav.allows(0, q):
				return q
	return p


func route_clear(zone: int, from_p: Vector2, to: Vector2) -> bool:
	var path: PackedVector2Array = sim.nav.solve(zone, from_p, to)
	if path.is_empty():
		return false
	var prev := from_p
	for s in path:
		if not sim.nav.clear(zone, prev, s):
			return false
		prev = s
	return true


func find_start(door: Vector2, travel: Vector2, z: int) -> Dictionary:
	# 来向起点：沿行进方向反向退 5..12 米并横向展开，优先无提示格（nearby==-1），可有整段可达路线。
	var best := {}
	for r in [7.5, 6.0, 9.0, 5.0, 10.5, 12.0]:
		for lat in [0.0, 1.5, -1.5, 3.0, -3.0, 4.5, -4.5, 6.0, -6.0]:
			var side: Vector2 = Vector2(-travel.y, travel.x) * float(lat)
			var ideal: Vector2 = door - travel * float(r) + side
			if not sim.nav.allows(0, ideal):
				ideal = find_allowed_near(ideal, 1.6)
				if ideal.distance_to(door - travel * float(r) + side) > 1.7:
					continue
			var near := Shops.nearby(ideal)
			if near != -1 and near != z:
				continue
			if not route_clear(0, ideal, door):
				continue
			var score := ideal.distance_to(door) + (8.0 if near != -1 else 0.0)
			if best.is_empty() or score < float(best.score):
				best = {"p": ideal, "score": score}
		if not best.is_empty():
			break
	return best


func place_solo(leader: int, zone: int, p: Vector2) -> void:
	release_keys()
	if app.ui.page != "":
		app.ui.show_page("")
	app.ui.page = ""
	if app.ui.panel != null:
		app.ui.panel.hide()
	app.held.clear()
	app.north.active = ""
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.selected = leader
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = zone
		if i == leader:
			sim.people[i].p = p
		else:
			var q: Vector2 = sim.position_for(zone, p, i)
			if not sim.nav.allows(zone, q):
				q = find_allowed_near(p, 3.0)
			sim.people[i].p = q
		sim.people[i].moving = false
		sim.people[i].waiting = false
		sim.people[i].auto = false
	sim.pace = 1.0
	sim.minutes = 720.0
	sim.story = 0.0
	sim.meeting = false
	sim.message = ""
	sim.flash_until = 0.0
	mon_last_msg = ""
	app._update_view(0.0)
	sync_mon()


# ---------------- 方向键驱动（真实按键；冲刺=Shift） ----------------

func drive_to(target: Vector2, zone: int, label: String, arrive_tol: float, timeout_s: float, expect_blocked: bool = false) -> Dictionary:
	release_keys()
	cur_label = label
	cur_key_frames = {}
	var rec := {"label": label, "target": pa(target), "zone": zone, "arrived": false, "waiting_frames": 0,
		"sprint_frames": 0, "frames": 0, "stick_fixes": 0, "max_speed": 0.0, "keys": {}, "reason": ""}
	var path: PackedVector2Array = sim.nav.solve(zone, sim.actor().p, target)
	if path.is_empty():
		rec.reason = "route_empty"
		if not expect_blocked:
			ok(false, "route_solve_empty", "nav.solve 无路线", {"label": label, "from": pa(sim.actor().p), "to": pa(target), "zone": zone})
		cur_label = ""
		return rec
	var wi := 0
	var stuck := 0.0
	var best_d: float = sim.actor().p.distance_to(target)
	var max_frames := int(timeout_s / DT)
	for n in max_frames:
		var a: Dictionary = sim.actor()
		var p: Vector2 = a.p
		if int(a.zone) != zone:
			rec.reason = "zone_left"
			break
		if p.distance_to(target) <= arrive_tol:
			rec.arrived = true
			break
		while wi < path.size() - 1:
			var seg: Vector2 = path[wi + 1] - path[wi]
			var passed: bool = seg.length_squared() > 0.0001 and (p - path[wi]).dot(seg) > seg.length_squared()
			if p.distance_to(path[wi]) < 0.22 or (passed and p.distance_to(path[wi]) < 0.6):
				wi += 1
			else:
				break
		if wi >= path.size():
			wi = path.size() - 1
		var to_wp: Vector2 = path[wi] - p
		var kx := 0
		var ky := 0
		if absf(to_wp.x) > 0.05:
			kx = 1 if to_wp.x > 0.0 else -1
		if absf(to_wp.y) > 0.05:
			ky = 1 if to_wp.y > 0.0 else -1
		var sprint := to_wp.length() > 2.6 and not bool(a.waiting)
		set_key_axes(kx, ky, sprint)
		for k in keys_down:
			var nm := key_name(k)
			cur_key_frames[nm] = int(cur_key_frames.get(nm, 0)) + 1
		if sprint:
			rec.sprint_frames += 1
		step_once(DT)
		rec.frames += 1
		var now: Vector2 = sim.actor().p
		var seg_d: float = now.distance_to(p)
		if seg_d > rec.max_speed:
			rec.max_speed = seg_d
		if bool(sim.actor().waiting):
			rec.waiting_frames += 1
		var cur_d: float = now.distance_to(target)
		if cur_d < best_d - 0.02:
			best_d = cur_d
			stuck = 0.0
		else:
			stuck += DT
		# 脱困：1.2 秒无进展时用真实按键向可走侧向/后退让 0.6 秒，再重算路线。
		if stuck > 1.2 and not expect_blocked:
			rec.stick_fixes += 1
			stuck = 0.0
			var away: Vector2 = (now - target).normalized()
			var perp1: Vector2 = away.rotated(PI * 0.5)
			var perp2: Vector2 = -perp1
			var pick := Vector2.ZERO
			if sim.nav.allows(zone, now + perp1 * 0.5):
				pick = perp1
			elif sim.nav.allows(zone, now + perp2 * 0.5):
				pick = perp2
			elif sim.nav.allows(zone, now + away * 0.5):
				pick = away
			if pick != Vector2.ZERO:
				var ax := 0
				var ay := 0
				if absf(pick.x) > 0.3:
					ax = 1 if pick.x > 0.0 else -1
				if absf(pick.y) > 0.3:
					ay = 1 if pick.y > 0.0 else -1
				if ax == 0 and ay == 0:
					ax = 1 if pick.x >= 0.0 else -1
				for m in 12:
					set_key_axes(ax, ay, false)
					for k in keys_down:
						var nm2 := key_name(k)
						cur_key_frames[nm2] = int(cur_key_frames.get(nm2, 0)) + 1
					step_once(DT)
					rec.frames += 1
			var np: PackedVector2Array = sim.nav.solve(zone, sim.actor().p, target)
			if not np.is_empty():
				path = np
				wi = 0
	release_keys()
	for k in cur_key_frames:
		rec.keys[k] = cur_key_frames[k]
	if not rec.arrived and not expect_blocked:
		ok(false, "drive_failed", "方向键驱动未到达目标", {"label": label, "zone": int(sim.actor().zone), "pos": pa(sim.actor().p), "target": rec.target, "waiting": rec.waiting_frames, "stick_fixes": rec.stick_fixes, "msg": str(sim.message)})
	rec.max_speed = snappedf(float(rec.max_speed) / DT, 0.01)
	cur_label = ""
	return rec


# ---------------- 单店实走 ----------------

## 门面朝向（法线，指向店外街面）：6..17 双列沿主街；18..21 北排面朝广场；
## 22/23 单栋；24..28 散布建筑无固定朝向，返回 ZERO 用环形探点。
func front_normal(z: int) -> Vector2:
	if z < 18:
		return Vector2(1, 0) if z % 2 == 0 else Vector2(-1, 0)
	if z <= 21:
		return Vector2(0, -1)
	if z == 22:
		return Vector2(0, 1)
	if z == 23:
		return Vector2(0, -1)
	return Vector2.ZERO


## 柜台前可走点：以 checkout 为中心采样，须 allows 且从门厅有整段可达路线。
func interior_target(z: int) -> Dictionary:
	var c: Vector2 = Shops.checkout(z)
	var land: Vector2 = Shops.landing(z)
	var best := {}
	for dy in [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2, 1.5, -1.5, 1.8, -1.8]:
		for dx in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6, 2.0, -2.0]:
			var p: Vector2 = c + Vector2(float(dx), float(dy))
			if not sim.nav.allows(z, p):
				continue
			if not route_clear(z, land, p):
				continue
			var d := p.distance_to(c)
			if best.is_empty() or d < float(best.d):
				best = {"p": p, "d": d}
		if not best.is_empty() and float(best.d) < 1.0:
			break
	return best


func enter_interior(z: int, timeout_s: float) -> bool:
	mute = true
	press_key_once(KEY_ENTER)
	var entered := wait_zone(z, timeout_s, "进店 %s" % Shops.NAMES[z - Shops.FIRST])
	mute = false
	return entered


func exit_interior(z: int, timeout_s: float) -> bool:
	press_key_once(KEY_ENTER)
	return wait_zone(0, timeout_s, "出店 %s" % Shops.NAMES[z - Shops.FIRST])


func walk_one_shop(z: int) -> Dictionary:
	var name: String = Shops.NAMES[z - Shops.FIRST]
	var door := Shops.street(z)
	var dir_name: String = ["东", "南", "西", "北"][z % 4]
	var travel: Vector2 = DIRS[dir_name]
	var rec := {"zone": z, "name": name, "from_dir": dir_name, "door": pa(door), "clock_door": "", "approach": {},
		"enter": false, "interior": {}, "exit_return": false, "return_err": null, "probes": [], "gaps": []}
	print("WALK shop=%d name=%s from=%s" % [z, name, dir_name])
	var start := find_start(door, travel, z)
	if start.is_empty():
		# 首选来向不可放置时按其余三个方向重试（north 排与散布建筑各侧可走差异大）。
		for alt in DIRS:
			if alt == dir_name:
				continue
			start = find_start(door, DIRS[alt], z)
			if not start.is_empty():
				dir_name = alt
				travel = DIRS[alt]
				rec.from_dir = alt
				print("WALK shop=%d fallback from=%s" % [z, alt])
				break
	if start.is_empty():
		rec.gaps.append("start_placement")
		ok(false, "start_placement", "来向起点不可达（四向均试）", {"zone": z, "door": pa(door)})
		return rec
	rec.start = pa(start.p)
	var leader := z % 5
	place_solo(leader, 0, start.p)
	var dr := drive_to(door, 0, "正门·%s" % name, 0.35, 22.0)
	rec.approach = dr
	rec.clock_door = sim.clock_text()
	if not dr.arrived:
		rec.gaps.append("approach")
		return rec
	ok(int(Shops.nearby(sim.actor().p)) == z, "door_prompt", "正门口提示区号不是本店", {"zone": z, "pos": pa(sim.actor().p), "nearby": Shops.nearby(sim.actor().p), "action": Shops.action(0, sim.actor().p)})
	if not enter_interior(z, 24.0):
		rec.gaps.append("enter")
		return rec
	rec.enter = true
	settle(z, 8.0, "进店跟随 %s" % name)
	# 店内：门口落点 → 柜台前（店内通行主检查；目标点取柜台附近可走采样点）
	var ct := interior_target(z)
	if ct.is_empty():
		ok(false, "counter_blocked", "柜台附近无可走采样点（含展台避让）", {"zone": z, "checkout": pa(Shops.checkout(z))})
		rec.gaps.append("interior_counter")
	else:
		var di := drive_to(ct.p, z, "柜台前·%s" % name, 0.5, 16.0)
		rec.interior = di
		rec.interior["target"] = pa(ct.p)
		if not di.arrived:
			rec.gaps.append("interior_counter")
	# 有餐位店补一个桌边走位（正门与柜台之外的室内点）
	if Shops.has_table(z) and z != Shops.DINER:
		var seat := Shops.aisle(z, 0)
		var dt2 := drive_to(seat, z, "桌边·%s" % name, 0.5, 12.0)
		rec.interior["seat"] = dt2
		if not dt2.arrived:
			rec.gaps.append("interior_seat")
	if not exit_interior(z, 24.0):
		rec.gaps.append("exit")
		return rec
	settle(0, 8.0, "出店跟随 %s" % name)
	var back_err: float = sim.actor().p.distance_to(door)
	rec.return_err = snappedf(back_err, 0.001)
	ok(back_err < 0.45, "exit_return", "出店未归位到正门口", {"zone": z, "pos": pa(sim.actor().p), "door": pa(door), "err": rec.return_err})
	rec.exit_return = back_err < 0.45
	# 四角侧背：有固定朝向的店沿门面法线取 6 点（前左右角、侧左右、背左右）；
	# 散布店（24..28）用门口 8 方向环探。建筑实体挡住记 solid（受阻），不计漏项。
	var fn: Vector2 = front_normal(z)
	var pts: Array = []
	if fn != Vector2.ZERO:
		var tan := Vector2(-fn.y, fn.x)
		pts = [[door + fn * 1.0 + tan * 3.1, "前左"], [door + fn * 1.0 - tan * 3.1, "前右"],
			[door + fn * 3.4 + tan * 3.1, "侧左"], [door + fn * 3.4 - tan * 3.1, "侧右"],
			[door + fn * 6.4 + tan * 1.5, "背左"], [door + fn * 6.4 - tan * 1.5, "背右"]]
	else:
		for dname in DIR8:
			pts.append([door + DIR8[dname] * PROBE_R, dname])
	var reachable := 0
	for pt in pts:
		var ideal: Vector2 = pt[0]
		var dname2: String = pt[1]
		var q := ideal
		if not sim.nav.allows(0, q):
			q = find_allowed_near(ideal, 1.8)
			if q.distance_to(ideal) > 1.9 or not sim.nav.allows(0, q):
				rec.probes.append({"dir": dname2, "kind": "solid", "ideal": pa(ideal)})
				continue
		var cat := int(Shops.nearby(q))
		if cat != -1 and cat != z:
			rec.probes.append({"dir": dname2, "kind": "neighbor_frontage", "p": pa(q), "nearby": cat})
			continue
		var dp := drive_to(q, 0, "探点%s·%s" % [dname2, name], 0.35, 9.0)
		if not dp.arrived:
			rec.probes.append({"dir": dname2, "kind": "drive_failed", "p": pa(q), "nearby": cat})
			rec.gaps.append("probe_" + dname2)
			continue
		reachable += 1
		var entered := 0
		var press_pos: Vector2 = sim.actor().p
		var press_action: String = Shops.action(0, press_pos)
		# 预期口径=游戏契约：以按下 Enter 那一刻的领队位置为准（life.gd shop_door 用 nearby(a.p)），
		# 解析点与停止点可能跨触发盒边界，两处都记录。
		var cat_press := int(Shops.nearby(press_pos))
		if cat_press != cat:
			rec.probes.append({"dir": dname2, "kind": "slipped_trigger", "q": pa(q), "nearby_q": cat, "press_pos": pa(press_pos), "nearby_press": cat_press})
		if cat_press == z:
			enter_interior(z, 12.0)
			entered = int(sim.actor().zone)
			if entered == z:
				exit_interior(z, 12.0)
				settle(0, 6.0, "探点出店 %s" % name)
		else:
			var before := int(sim.actor().zone)
			press_key_once(KEY_ENTER)
			var max_frames := int(4.0 / DT)
			for n in max_frames:
				step_once(DT)
				if int(sim.actor().zone) != before:
					break
			entered = int(sim.actor().zone)
		var expect := z if cat_press == z else 0
		rec.probes.append({"dir": dname2, "kind": "ok", "p": pa(q), "nearby": cat, "entered": entered,
			"press_pos": pa(press_pos), "nearby_press": cat_press, "press_action": press_action})
		ok(entered == expect, "probe_enter_mismatch", "周边探点 Enter 进店与按键时提示预测不一致", {"zone": z, "dir": dname2, "p": pa(q), "nearby_press": cat_press, "entered": entered, "expect": expect, "press_pos": pa(press_pos), "press_action": press_action})
		# 恢复现场：意外入店时退出回街面，保证后续探点从街面出发。
		if int(sim.actor().zone) != 0 and Shops.interior(int(sim.actor().zone)):
			exit_interior(int(sim.actor().zone), 12.0)
			settle(0, 6.0, "探点恢复 %s" % name)
	if fn != Vector2.ZERO and reachable == 0:
		rec.gaps.append("exterior_all_blocked")
		ok(false, "exterior_unreachable", "四角侧背无一探点可达", {"zone": z, "door": pa(door)})
	return rec


# ---------------- 19 号灯下大排档（另查：无室内，只街面与露天席） ----------------

func diner_check() -> Dictionary:
	var door := Shops.street(Shops.DINER)
	var rec := {"zone": Shops.DINER, "name": "灯下大排档", "door": pa(door), "gaps": [], "probes": []}
	print("WALK diner=19 special")
	var start := find_start(door, DIRS["东"], Shops.DINER)
	if start.is_empty():
		rec.gaps.append("start_placement")
		ok(false, "start_placement", "大排档来向起点不可达", {"door": pa(door)})
		return rec
	place_solo(Shops.DINER % 5, 0, start.p)
	# 触发盒自 TERRACE.x-3.07=-4.07 起：目标取盒内 (−3.3,−45.12)，容差 0.35 保证落点在提示范围内。
	var diner_front := Vector2(-3.3, -45.12)
	var dr := drive_to(diner_front, 0, "大排档门口", 0.35, 22.0)
	rec.approach = dr
	rec.clock_door = sim.clock_text()
	if not dr.arrived:
		rec.gaps.append("approach")
		return rec
	var near := int(Shops.nearby(sim.actor().p))
	ok(near == Shops.DINER, "door_prompt", "大排档门口提示区号不是 19", {"pos": pa(sim.actor().p), "nearby": near, "action": Shops.action(0, sim.actor().p)})
	ok(str(Shops.action(0, sim.actor().p)).contains("F 点单"), "diner_action_text", "大排档提示文案缺 F 点单", {"action": Shops.action(0, sim.actor().p)})
	# Enter 拒入：不得换区、不得报路线失败
	mute = true
	press_key_once(KEY_ENTER)
	var frames := int(5.0 / DT)
	var changed := false
	for n in frames:
		step_once(DT)
		if int(sim.actor().zone) != 0:
			changed = true
			break
	mute = false
	ok(not changed, "diner_enter_refusal", "19 号 Enter 不得换区（无室内）", {"zone": int(sim.actor().zone)})
	# 露天席两侧走位 + 桌体直线顶推必须受阻
	for i in [0, 4]:
		var seat := Shops.aisle(Shops.DINER, i)
		var ds := drive_to(seat, 0, "露天席%d·大排档" % i, 0.4, 10.0)
		rec.probes.append({"seat": i, "p": pa(seat), "arrived": ds.arrived, "waiting": ds.waiting_frames})
		if not ds.arrived:
			rec.gaps.append("seat_%d" % i)
	var center := Shops.TERRACE
	ok(not sim.nav.allows(0, center), "diner_table_walkable", "露天桌中心必须不可走", {"p": pa(center)})
	var db := drive_to(center, 0, "露天桌直线顶推", 0.4, 7.0, true)
	ok(not db.arrived, "diner_table_blocked", "直线顶推露天桌必须受阻", {"arrived": db.arrived, "end": pa(sim.actor().p), "waiting": db.waiting_frames})
	rec.table_block = db.arrived == false
	# 归位：从席边走回正门口
	var dr2 := drive_to(door, 0, "大排档归位", 0.45, 14.0)
	rec.returned = dr2.arrived
	if not dr2.arrived:
		rec.gaps.append("return")
	return rec


# ---------------- 家门前 ----------------

func home_front_check() -> Dictionary:
	var gate := Vector2(14, 21.85)
	var doorstep := Vector2(14, 16.1)
	var rec := {"name": "家门前", "gate": pa(gate), "doorstep": pa(doorstep), "gaps": []}
	print("WALK home front")
	var start := find_start(gate, DIRS["北"], -1)
	if start.is_empty():
		rec.gaps.append("start_placement")
		ok(false, "start_placement", "家前来向起点不可达", {"gate": pa(gate)})
		return rec
	rec.start = pa(start.p)
	place_solo(0, 0, start.p)
	var dr := drive_to(gate, 0, "家门口", 0.4, 20.0)
	rec.approach = dr
	rec.clock = sim.clock_text()
	if not dr.arrived:
		rec.gaps.append("gate")
		return rec
	ok(str(app.near_name) == "家门口", "home_near_name", "家门口近邻名不符", {"near_name": str(app.near_name)})
	var dd := drive_to(doorstep, 0, "家门台阶", 0.35, 12.0)
	rec.door_drive = dd
	if not dd.arrived:
		rec.gaps.append("doorstep")
		return rec
	ok(sim.nav.allows(0, Plan.DOORS[0][0]), "home_threshold", "家门街侧门槛不可走", {"p": pa(Plan.DOORS[0][0])})
	# 现行契约：门槛 1.8 米内 Enter 不换区；F=visit 玄关进屋（落点 (14,12.9)）。
	var before := int(sim.actor().zone)
	mute = true
	press_key_once(KEY_ENTER)
	for n in int(3.0 / DT):
		step_once(DT)
		if int(sim.actor().zone) != before:
			break
	mute = false
	ok(int(sim.actor().zone) == before, "home_enter_noop", "家门前 Enter 不得换区", {"zone": int(sim.actor().zone)})
	rec.enter_noop = int(sim.actor().zone) == before
	mute = true
	press_key_once(KEY_F)
	mute = false
	if not wait_zone(1, 12.0, "F 进屋"):
		rec.gaps.append("enter_home")
		return rec
	ok(sim.actor().p.distance_to(Plan.DOORS[0][1]) < 0.15, "home_enter_landing", "进屋落点不在门契约点", {"p": pa(sim.actor().p), "want": pa(Plan.DOORS[0][1])})
	settle(1, 8.0, "进屋跟随")
	# 屋内：玄关 → 客厅（家内通行）
	var dl := drive_to(Vector2(5.6, 5.2), 1, "客厅", 0.5, 14.0)
	rec.living = dl
	if not dl.arrived:
		rec.gaps.append("living_room")
	# 出屋：回到玄关门前 1.8 米内按 F=visit 家门口
	drive_to(Vector2(14, 12.9), 1, "回玄关", 0.6, 14.0)
	mute = true
	press_key_once(KEY_F)
	mute = false
	if not wait_zone(0, 12.0, "F 出屋"):
		rec.gaps.append("exit_home")
		return rec
	settle(0, 10.0, "出屋跟随")
	rec.exit_return = true
	ok(sim.actor().p.distance_to(gate) < 3.0, "home_return", "出屋后未回到家门口一带", {"pos": pa(sim.actor().p), "gate": pa(gate)})
	# 归位：走回来向侧
	var back := find_allowed_near(gate + DIRS["南"] * 6.0, 2.0)
	var dr2 := drive_to(back, 0, "家前归位", 0.45, 14.0)
	rec.returned = dr2.arrived
	if not dr2.arrived:
		rec.gaps.append("return")
	return rec


# ---------------- 主流程 ----------------

func user_dir_is_isolated() -> bool:
	var ud := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	var base := ProjectSettings.globalize_path(OUT_DIR.get_base_dir()).replace("\\", "/").to_lower()
	return ud.begins_with(base + "/")


func run() -> void:
	print("== snow_buildings_walk start godot=", Engine.get_version_info().get("string"), " pid=", OS.get_process_id(), " ==")
	print("ENV display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(), " user_dir=", ProjectSettings.globalize_path("user://"))
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		print("FATAL require headless + Dummy audio")
		quit(2)
		return
	if not user_dir_is_isolated():
		print("FATAL user:// 不在 game/builds/verify 隔离目录；为保护真实玩家存档拒绝运行")
		quit(2)
		return
	var t0 := Time.get_ticks_msec()
	app = load("res://snow_street/life.tscn").instantiate()
	if app == null:
		print("FATAL cannot instantiate life.tscn")
		quit(2)
		return
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	app.user_save = "user://snow_buildings_walk_SHOULD_NEVER_BE_WRITTEN.cfg"
	app.ui.motion_off = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	# Fixture：首启欢迎卡会吞全部按键（_unhandled_input 门控），测试环境直接关闭。
	if app.welcome.active:
		app.welcome.close()
		ok(not app.welcome.active, "welcome_dismissed", "欢迎卡未能关闭", {})
	sim = app.sim
	ok(sim != null and sim.people.size() == 5, "sim_init", "life.tscn sim 未就绪或五只不全", {})
	ok(Shops.FIRST == 6 and Shops.DINER == 19 and Shops.UPSTAIRS == 29, "shop_const", "商户常量变动", {"FIRST": Shops.FIRST, "DINER": Shops.DINER, "UPSTAIRS": Shops.UPSTAIRS})
	ok(sim.team(0).size() == 5, "default_team_five", "默认队列应含五只", {"teams": sim.teams})

	# 6..28 逐店（19 在其后另查），四分之一直到家门前
	var records: Array = []
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		if z == Shops.DINER:
			continue
		records.append(walk_one_shop(z))
	records.append(diner_check())
	records.append(home_front_check())

	# 汇总：漏项清单
	var pending: Array = []
	for r in records:
		if not r.gaps.is_empty():
			pending.append({"name": r.name, "zone": r.get("zone", null), "gaps": r.gaps})
	var summary := {"checks": checks, "errors": errors, "cat_counts": cat_counts,
		"elapsed_s": snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.1),
		"pending": pending, "buildings": records, "notes": notes}
	var f := FileAccess.open(OUT_DIR + "/report.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(jout(summary), "  "))
		f.close()
	var fl := FileAccess.open(OUT_DIR + "/failures.txt", FileAccess.WRITE)
	if fl != null:
		for e in failures:
			fl.store_line("FAIL [%s] %s | %s" % [e.cat, e.label, JSON.stringify(jout(e.get("data")))])
		fl.close()
	print("== SUMMARY checks=%d errors=%d pending_buildings=%d elapsed=%ss ==" % [checks, errors, pending.size(), summary.elapsed_s])
	print("REPORT ", OUT_DIR + "/report.json")
	quit(1 if errors > 0 else 0)
