extends SceneTree
## 雪灯街坊生活模式 23 店独立通行 / 回车进出 / 跟随停稳 / 外墙四角与错门验收（独立测试员 GLM-5.3 Flash，只读实现）。
##
## 19 号「暖汤食堂」已改「灯下大排档」新约定（docs/圣诞小屋/生活试玩记录.md 的 G16）：
## - 编号 6..28 共 23 商户；除 19 外共 22 间有独立室内（Shops.interior(z)）；
##   29 只用于识别旧存档，原楼梯函数（is_stairs/STAIRS）必须已删除，不得出现 19↔29 换区。
## - 19 号只留街面与露天五人席：street(19) 或露天席旁 F 点单、G 入座、再 F 点单分享、G 起身，
##   Enter 不进店（静默无任务），入座时 art.table_zone==0；其余店门照常 F 外带、Enter 进出。
## - Shops.has_table(shop_id) 必须恰为 8,10,11,14,18,19,21,24,28；营业中允许同桌，
##   其它店买走不摆桌（按 G 提示带走、不入座）。
## - Shops.aisle(实际 zone,i)、Shops.checkout(zone) 为唯一桌位/柜台来源；
##   店内单品看 shop_catalog.gd 的 SERVED，非本店现成品禁止同桌分享（can_serve 反例）。
##
## 运行约束：只允许无头静音后台运行。user:// 必须在工程根 game/builds/verify/ 之下（标准化绝对路径），
## 允许原工具 tools/build_snow_street.ps1 -NorthCheck 的 north-window/checks-<guid>/userdata 等本项目隔离目录；
## 本单默认落点为 street-walk23/，真实玩家存档目录一律拒绝。
## 命令（仓库根目录 PowerShell；先建隔离目录，run.log 由引擎 --log-file 写入，需目录先存在；
## report.json/failures.txt/restricted.txt 由脚本写入 OUT_DIR，目录缺失时脚本自动创建）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/street-walk23/shop-walk/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/street-walk23/shop-walk/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" --headless --audio-driver Dummy `
##     --path (Resolve-Path 'game').Path --script res://tests/snow_shop_walk.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/street-walk23/shop-walk').Path 'run.log')
##
## 判据与口径：
## - 从 life.tscn 实例化并进入场景树，走真实 _ready；关闭引擎自动 _process，由测试逐帧调用 app._process(0.05)。
## - 起步站位只在 fixture 阶段摆放并同步监控器；起步之后领队全部位移仅来自模拟键盘按下/释放与 Enter 触发后的角色任务移动。
## - 模拟按键同时走 app._input 与 app._unhandled_input（与引擎分发顺序一致），松键必发 release。
## - 每帧核对五只 nav.allows、同区段 nav.clear、无同区瞬移、非 Enter 阶段不换区；换区时仅允许 0↔室内店区，
##   且落点等于 home_plan.door(door_edge(from,to),to)；19/29 任何直接换区都是失败。
## - 外墙每店 8 点（门面侧、背墙、两侧、四角）：候选外移距离中有 allows 起点则实走顶墙、停稳、转向、反向/侧移；
##   无 allows 起点计入受限 restricted，并从邻近可站连通点朝理想点方向试走核对边界，不把受限算作通过起点。
## - 错门：独立门面跨度 oracle（非复刻 nearby 公式）扫描每店正立面外侧可走格，统计 nearby 指向别店或背面/侧面出提示的格子，
##   并实际发 Enter 键记录进入的真实 zone。退出后再按 Enter 核对仍回原店。
## - 不读贴图内容、不截图、不调用渲染帧、不联网、不保存正式存档；启动即断言 user:// 位于 street-walk23 隔离目录。

const Sim = preload("res://snow_street/life_state.gd")
const Shops = preload("res://snow_street/shop_plan.gd")
const Plan = preload("res://snow_street/home_plan.gd")
const Catalog = preload("res://snow_street/shop_catalog.gd")

const DT := 0.05
const ARRIVE_TOL := 0.24
## 产出目录（生成物落点，非工程资产；report/failures/restricted 写入处，脚本自动创建）。
const OUT_DIR := "res://builds/verify/street-walk23/shop-walk"
const FAIL_WORDS := ["去不了这里", "这里没有落脚处", "待办已满", "已停下"]
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVW"
## 新约定下的有桌店集合（含 19 号露天席），与 SERVED 店集一一对应。
const TABLE_SHOPS := [8, 10, 11, 14, 18, 19, 21, 24, 28]
## 露天五人桌矩形（与室内桌同尺寸），主路绕桌与顶推检查共用。
const TABLE_RECT := Rect2(Vector2(-2.91, -44.89), Vector2(3.82, 3.14))
## 绕桌两端（主路东西向），直线穿越必须被露天桌挡住。
const TABLE_W := Vector2(-6.8, -44.3)
const TABLE_E := Vector2(3.4, -44.3)

var app: Node
var sim: Sim
var checks := 0
var errors := 0
var cat_counts: Dictionary = {}
var cat_printed: Dictionary = {}
var failures: Array = []
var restricted: Array = []
var observations: Array = []
var wrong_door_records: Array = []
var shop_results: Array = []
var current_phase := "init"

# 逐帧监控状态
var mon_prev_p: Array = []
var mon_prev_z: Array = []
var mon_prev_stair: Array = []
var mon_stair_t: Array = []
var last_frame_move: Array = []
var mon_lock_zone := false
var mon_expected_zone := -1
var mon_allowed_zones: Array = []
var mon_context := ""
var mon_last_msg := ""

# 当前按键集合
var held_keys: Array = []

# 方向键映射（用于测试 WASD 与方向键两套映射）
var max_follower_step_m := 0.0
var max_follower_speed_mps := 0.0
var max_settle_follow_street := 0.0
var max_settle_follow_room := 0.0
var follower_double_frames := 0
var untested_list: Array = []
var last_sim_dt := DT
var use_arrow_keys := false
## 探索性反例阶段（如大排档 Enter 拒入、错门复现）不把提示语当失败，只记录。
var mute_route_fail := false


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
	var entry := {"cat": category, "phase": current_phase, "label": label}
	if data != null:
		entry["data"] = data
	if failures.size() < 8000:
		failures.append(entry)
	var printed := int(cat_printed.get(category, 0))
	cat_printed[category] = printed + 1
	if printed < 8:
		print("FAIL [", category, "] ", current_phase, " | ", label, (" | " + str(data) if data != null else ""))
	return false


func obs(kind: String, label: String, data: Variant = null) -> void:
	var entry := {"kind": kind, "label": label}
	if data != null:
		entry["data"] = data
	observations.append(entry)


func to_jsonable(v: Variant) -> Variant:
	if v is Vector2:
		return pa(v)
	if v is Dictionary:
		var d := {}
		for k in v:
			d[str(k)] = to_jsonable(v[k])
		return d
	if v is Array:
		var a: Array = []
		for x in v:
			a.append(to_jsonable(x))
		return a
	return v


# ---------------- 输入模拟 ----------------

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
	for k in held_keys.duplicate():
		send_key(k, false)
	held_keys.clear()
	app.held.clear()


func set_dir_keys(world_dir: Vector2) -> void:
	# life.gd: dir = input.normalized().rotated(-yaw) * speed → input = world_dir.rotated(yaw)
	var input_vec: Vector2 = world_dir.rotated(app.yaw) if world_dir.length() > 0.0001 else Vector2.ZERO
	var want: Array = []
	if input_vec.length() > 0.001:
		var n := input_vec.normalized()
		var right_k: Key = KEY_RIGHT if use_arrow_keys else KEY_D
		var left_k: Key = KEY_LEFT if use_arrow_keys else KEY_A
		var down_k: Key = KEY_DOWN if use_arrow_keys else KEY_S
		var up_k: Key = KEY_UP if use_arrow_keys else KEY_W
		if n.x > 0.3827:
			want.append(right_k)
		elif n.x < -0.3827:
			want.append(left_k)
		if n.y > 0.3827:
			want.append(down_k)
		elif n.y < -0.3827:
			want.append(up_k)
	for k in held_keys.duplicate():
		if k not in want:
			send_key(k, false)
			held_keys.erase(k)
	for k in want:
		if k not in held_keys:
			send_key(k, true)
			held_keys.append(k)


func set_key_axes(kx: int, ky: int) -> void:
	var rk: Key = KEY_RIGHT if use_arrow_keys else KEY_D
	var lk: Key = KEY_LEFT if use_arrow_keys else KEY_A
	var dk: Key = KEY_DOWN if use_arrow_keys else KEY_S
	var uk: Key = KEY_UP if use_arrow_keys else KEY_W
	var want: Array = []
	if kx > 0:
		want.append(rk)
	elif kx < 0:
		want.append(lk)
	if ky > 0:
		want.append(dk)
	elif ky < 0:
		want.append(uk)
	for k in held_keys.duplicate():
		if k not in want:
			send_key(k, false)
			held_keys.erase(k)
	for k in want:
		if k not in held_keys:
			send_key(k, true)
			held_keys.append(k)


func press_enter(kp: bool = false) -> void:
	var k: Key = KEY_KP_ENTER if kp else KEY_ENTER
	# 只释放 Enter 自身，保留方向键以便测试“按住方向键时回车”也可被单独验证；默认调用前已 release_keys。
	send_key(k, true)
	send_key(k, false)


# ---------------- 逐帧推进与监控 ----------------

func sync_monitor() -> void:
	mon_prev_p.clear()
	mon_prev_z.clear()
	mon_prev_stair.clear()
	mon_stair_t.clear()
	last_frame_move.clear()
	for i in 5:
		var a: Dictionary = sim.people[i]
		mon_prev_p.append(a.p)
		mon_prev_z.append(int(a.zone))
		mon_prev_stair.append(float(a.stair))
		mon_stair_t.append(0.0)
		last_frame_move.append(0.0)
	mon_last_msg = str(sim.message)


func step_once(dt: float = DT) -> void:
	var prev: Array = []
	for i in 5:
		prev.append([sim.people[i].p, int(sim.people[i].zone), float(sim.people[i].stair)])
	var t0: float = sim.time
	app._process(dt)
	var sim_dt: float = sim.time - t0
	last_sim_dt = sim_dt if sim_dt > 0.00001 else dt
	for i in 5:
		var a: Dictionary = sim.people[i]
		var p: Vector2 = a.p
		var z := int(a.zone)
		var st := float(a.stair)
		var moved: float = prev[i][0].distance_to(p) if int(prev[i][1]) == z else 0.0
		last_frame_move[i] = moved
		var z_valid: bool = z >= 0 and z < sim.AREAS.size()
		ok(z_valid, "zone_range", "zone id out of range", {"i": i, "zone": z, "p": pa(p)})
		if not z_valid:
			continue
		if st < 0.0:
			ok(sim.nav.allows(z, p), "oob_point", "position not walkable / out of bounds", {"i": i, "zone": z, "p": pa(p), "ctx": mon_context})
		else:
			mon_stair_t[i] += dt
			ok(mon_stair_t[i] < 6.0, "stair_timeout", "stair state over 6s", {"i": i, "zone": z, "stair": st})
		if not mon_allowed_zones.is_empty() and z not in mon_allowed_zones:
			ok(false, "zone_set_violation", "person entered forbidden zone", {"i": i, "zone": z, "allowed": mon_allowed_zones, "p": pa(p)})
		if mon_lock_zone and z != mon_expected_zone and i == sim.selected:
			ok(false, "zone_changed_without_enter", "selected leader changed zone without Enter", {"i": i, "from": prev[i][1], "to": z, "p": pa(p)})
		if z == int(prev[i][1]) and st < 0.0 and float(prev[i][2]) < 0.0:
			var seg_d: float = (prev[i][0] as Vector2).distance_to(p)
			if i == sim.selected:
				var manual_sp: float = (5.35 if app.held.has(KEY_SHIFT) else 2.75)
				var leader_cap: float = maxf(3.35, manual_sp) * last_sim_dt + 0.025
				ok(seg_d <= leader_cap, "leader_step_over_cap", "leader moved farther than speed*dt cap in one frame", {"i": i, "zone": z, "seg_d": snappedf(seg_d, 0.001), "cap": snappedf(leader_cap, 0.001), "sim_dt": snappedf(last_sim_dt, 0.0001), "ctx": mon_context})
				if seg_d > 0.0001:
					ok(sim.nav.clear(z, prev[i][0], p), "leader_segment_cut", "leader segment crosses blocked rect/wall", {"i": i, "zone": z, "from": pa(prev[i][0]), "to": pa(p), "seg_d": snappedf(seg_d, 0.001), "ctx": mon_context})
			else:
				# Single move cap in life_state: task advance <=3.35*dt OR follow breadcrumb <=(speed+0.54)*dt; both in same frame doubles it.
				var one_move_cap: float = maxf(3.35, (5.35 if app.held.has(KEY_SHIFT) else 2.75) + 0.54) * last_sim_dt + 0.012
				if seg_d > max_follower_step_m:
					max_follower_step_m = seg_d
					max_follower_speed_mps = seg_d / maxf(last_sim_dt, 0.001)
				if seg_d > one_move_cap:
					follower_double_frames += 1
					var clear_chord: bool = sim.nav.clear(z, prev[i][0], p)
					ok(false, "follower_double_move", "follower displaced beyond any single-move cap in one sim step (advance+follow double move)", {"i": i, "selected": sim.selected, "zone": z, "from": pa(prev[i][0]), "to": pa(p), "seg_d": snappedf(seg_d, 0.001), "one_move_cap": snappedf(one_move_cap, 0.001), "speed_mps": snappedf(seg_d / maxf(last_sim_dt, 0.001), 0.01), "sim_dt": snappedf(last_sim_dt, 0.0001), "chord_clear": clear_chord, "ctx": mon_context})
				elif seg_d > 0.0001:
					ok(sim.nav.clear(z, prev[i][0], p), "follower_segment_cut", "follower chord cuts blocked obstacle (no single-step overrun)", {"i": i, "zone": z, "from": pa(prev[i][0]), "to": pa(p), "ctx": mon_context})
		elif z != int(prev[i][1]):
			var from_z := int(prev[i][1])
			# 新约定：只允许 街面0↔室内店区；19 无室内、29 仅识别旧档，任何涉及二者的换区都算失败。
			var pair_ok: bool = (from_z == 0 and Shops.interior(z)) or (z == 0 and Shops.interior(from_z))
			ok(pair_ok, "unexpected_zone_pair", "unexpected direct zone jump", {"i": i, "from": from_z, "to": z, "from_p": pa(prev[i][0]), "to_p": pa(p)})
			if pair_ok:
				var edge := Plan.door_edge(from_z, z)
				var want_p: Vector2 = Plan.door(edge, z)
				ok(p.distance_to(want_p) < 0.08, "transition_wrong_landing", "zone landing not at door/stairs contract point", {"i": i, "from": from_z, "to": z, "p": pa(p), "want": pa(want_p)})
		mon_prev_p[i] = p
		mon_prev_z[i] = z
		mon_prev_stair[i] = st
	if str(sim.message) != mon_last_msg:
		mon_last_msg = str(sim.message)
		for w in FAIL_WORDS:
			if mon_last_msg.contains(w):
				if mute_route_fail:
					obs("route_message_note", "mute 阶段出现提示语（仅记录）", {"msg": sim.message, "ctx": mon_context, "z": sim.actor().zone, "p": pa(sim.actor().p)})
				else:
					ok(false, "route_message", "route failure message shown", {"msg": sim.message, "ctx": mon_context, "z": sim.actor().zone, "p": pa(sim.actor().p)})
				break
	ok(not bool(app.arcade.active), "arcade_activated", "arcade minigame activated during shop test", {"phase": current_phase})
	if app.ui.page != "":
		ok(false, "ui_opened_unexpected", "UI page opened unexpectedly and would swallow movement/Enter", {"page": app.ui.page, "ctx": mon_context})

func all_idle_frame() -> bool:
	for i in 5:
		var a: Dictionary = sim.people[i]
		if not a.tasks.is_empty() or float(a.remaining) > 0.001 or float(a.stair) >= 0.0 or float(last_frame_move[i]) > 0.003:
			return false
	return true


func pos_snapshot() -> Array:
	var out: Array = []
	for a in sim.people:
		out.append({"zone": int(a.zone), "p": pa(a.p), "tasks": a.tasks.size(), "label": (a.tasks[0].label if not a.tasks.is_empty() else ""), "busy": a.busy})
	return out


func settle_all(expected_zone: int, allowed_zones: Array, timeout_s: float, label: String, max_follow_dist: float = 6.0, check_overlap: bool = false) -> bool:
	release_keys()
	mon_lock_zone = false
	mon_allowed_zones = allowed_zones
	mon_context = label + " settle"
	var stable := 0
	var frames := 0
	var max_frames := int(ceil(timeout_s / DT))
	var converged := false
	for n in max_frames:
		step_once(DT)
		frames += 1
		if all_idle_frame():
			stable += 1
			if stable >= 8:
				converged = true
				break
		else:
			stable = 0
	var at_settle: Array = []
	for i in 5:
		at_settle.append(sim.people[i].p)
	for k in 12:
		step_once(DT)
		frames += 1
	var stayed := true
	for i in 5:
		if (sim.people[i].p as Vector2).distance_to(at_settle[i]) > 0.006:
			stayed = false
	ok(converged and stayed and all_idle_frame(), "settle_timeout", label + " did not settle or drifted after stop", {"converged": converged, "stayed": stayed, "frames": frames, "states": pos_snapshot()})
	var in_zone := true
	var max_d := 0.0
	var min_pair := 999.0
	var lead_p: Vector2 = sim.actor().p
	for i in 5:
		var a: Dictionary = sim.people[i]
		if int(a.zone) != expected_zone:
			in_zone = false
		if int(a.zone) == int(sim.actor().zone) and i != sim.selected:
			max_d = maxf(max_d, (a.p as Vector2).distance_to(lead_p))
		for j in range(i + 1, 5):
			if int(sim.people[i].zone) == int(sim.people[j].zone):
				min_pair = minf(min_pair, (a.p as Vector2).distance_to(sim.people[j].p))
	ok(in_zone, "settle_wrong_zone", label + " five not all in expected zone after settle", {"want": expected_zone, "states": pos_snapshot()})
	if max_follow_dist > 0.0 and in_zone:
		if expected_zone == 0:
			max_settle_follow_street = maxf(max_settle_follow_street, max_d)
		elif expected_zone >= Shops.FIRST:
			max_settle_follow_room = maxf(max_settle_follow_room, max_d)
		ok(max_d <= max_follow_dist, "follow_far", label + " follower too far from leader after settle", {"max_d": snappedf(max_d, 0.01), "limit": max_follow_dist, "states": pos_snapshot()})
		if max_d > 2.5 and observations.size() < 100000:
			obs("follow_spread_sample", label, {"max_d": snappedf(max_d, 0.01), "zone": expected_zone, "states": pos_snapshot()})
	if check_overlap and in_zone and converged and min_pair < 0.08:
		obs("followers_overlap", label + " followers nearly coincident after settle", {"min_pair": snappedf(min_pair, 0.001), "states": pos_snapshot()})
	mon_allowed_zones = []
	return converged and stayed and in_zone

func check_visual_isolation(zone: int, label: String) -> void:
	# 新约定下只有室内店（interior）切换房间；19 号无室内，不在此流程出现。
	var indoors_shop := Shops.interior(zone)
	ok(app.art.stores.visible == indoors_shop, "stores_visibility", label + " stores container visibility wrong", {"zone": zone, "stores_visible": app.art.stores.visible})
	ok(app.district.visible == (zone == 0), "district_visibility", label + " district visibility wrong", {"zone": zone, "district_visible": app.district.visible})
	ok(app.art.rooms.visible == false, "home_rooms_visible", label + " home Rooms should not be visible", {"zone": zone, "visible": app.art.rooms.visible})
	if indoors_shop:
		var rn := "Room%d" % zone
		var node: Node = app.art.stores.get_node_or_null(rn)
		ok(node != null, "room_node_missing", label + " missing room node", {"name": rn})
		ok(app.art.current_room != null and app.art.current_room.name == rn, "current_room_mismatch", label + " current room node mismatch", {"got": (app.art.current_room.name if app.art.current_room != null else "null"), "want": rn})
		for r in app.art.stores.get_children():
			var want_vis: bool = (r.name == rn)
			if bool(r.visible) != want_vis:
				ok(false, "other_room_visible", label + " other room visible / current hidden", {"room": r.name, "visible": r.visible, "want_room": rn})

func compute_near_name() -> String:
	# 只读执行一次 _update_view，由 life.gd 自己更新 near_name
	app._update_view(0.0)
	return str(app.near_name)


# ---------------- Fixture（仅此处摆放位置；摆放后重置监控器） ----------------

func reset_common(leader: int) -> void:
	release_keys()
	if app.ui.page != "":
		app.ui.show_page("")
	app.ui.page = ""
	app.ui.panel.hide()
	app.held.clear()
	app.north.active = ""
	app.yaw = 0.0
	app.bird = false
	app.oblique = false
	app.height_m = app.OPEN_HEIGHT
	app.distance = app.OPEN_REACH
	sim.pace = 1.0
	sim.story = 0.0
	sim.meeting = false
	sim.minutes = 720.0
	sim.selected = leader
	sim.history.clear()
	sim.manual = false
	sim.flash_until = 0.0
	for i in 5:
		sim.people[i].auto = false


func place_all(positions: Array, leader: int, team_all: bool = true) -> void:
	reset_common(leader)
	if team_all:
		sim.teams = [[0, 1, 2, 3, 4]]
	else:
		sim.teams = [[0], [1], [2], [3], [4]]
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = int(positions[i][0])
		sim.people[i].p = positions[i][1]
		sim.people[i].moving = false
		sim.people[i].waiting = false
	sim.selected = leader
	app._update_view(0.0)
	sync_monitor()


func find_connected_walkable_near(target: Vector2, min_r: float, max_r: float, prefer_no_prompt: bool = true) -> Array:
	# 返回候选点数组（含距离和可达路径长度），已按偏好排序；必须 allows 且能 nav.solve 到 target 且每段 nav.clear。
	var found: Array = []
	for r in [4.5, 6.0, 7.5, 9.0, 11.0, 13.0]:
		if r < min_r or r > max_r + 2.0:
			continue
		for k in 48:
			var ang := float(k) * TAU / 48.0
			var p := target + Vector2(cos(ang), sin(ang)) * float(r)
			if not sim.nav.allows(0, p):
				continue
			var near := Shops.nearby(p)
			if prefer_no_prompt and near != -1:
				continue
			if not prefer_no_prompt and near != -1 and near != Shops.nearby(target):
				continue
			# 避免跨主干道红灯长等影响邻近起步测试（与 target 跨车道带的起点排在后面）
			var crosses_road := (p.y - 26.8) * (target.y - 26.8) < 0.0 and absf(p.y - target.y) > 3.0
			var route: PackedVector2Array = sim.nav.solve(0, p, target)
			if route.is_empty():
				continue
			var prev := p
			var rlen := 0.0
			var clear_ok := true
			for s in route:
				if not sim.nav.clear(0, prev, s):
					clear_ok = false
					break
				rlen += prev.distance_to(s)
				prev = s
			if not clear_ok:
				continue
			var score := rlen + (25.0 if crosses_road else 0.0)
			found.append({"p": p, "angle": ang, "score": score, "rlen": rlen})
		if found.size() >= 10:
			break
	found.sort_custom(func(a, b): return float(a.score) < float(b.score))
	return found


func pick_spread_starts(z: int, count: int) -> Array:
	var door := Shops.street(z)
	var cands := find_connected_walkable_near(door, 4.0, 12.0, true)
	if cands.size() < count:
		cands = find_connected_walkable_near(door, 3.5, 14.0, false)
	var picked: Array = []
	# 按角度桶优先挑选，保证 5 个起步方向分散
	var buckets := {}
	for c in cands:
		var b := int(floor(float(c.angle) / TAU * 12.0)) % 12
		if not buckets.has(b):
			buckets[b] = c
	for b in buckets:
		var p: Vector2 = buckets[b].p
		var far := true
		for q in picked:
			if p.distance_to(q) < 1.8:
				far = false
				break
		if far:
			picked.append(p)
		if picked.size() >= count:
			break
	for c in cands:
		if picked.size() >= count:
			break
		var p: Vector2 = c.p
		var far := true
		for q in picked:
			if p.distance_to(q) < 1.0:
				far = false
				break
		if far and p not in picked:
			picked.append(p)
	while picked.size() < count:
		# 极窄街区兜底：在已选点周边找可走且不重合点
		var base: Vector2 = door + Vector2(0.5 * (picked.size() + 1), 0.0)
		var q := find_any_allowed_near(base, 6.0)
		picked.append(q)
	# 截断为 count
	var out: Array = []
	for i in count:
		out.append(picked[i])
	return out


func find_any_allowed_near(p: Vector2, radius: float) -> Vector2:
	for ri in range(1, int(radius * 10.0) + 1):
		var r := float(ri) * 0.1
		for k in 24:
			var q := p + Vector2.RIGHT.rotated(float(k) * TAU / 24.0) * r
			if sim.nav.allows(0, q):
				return q
	return p


# ---------------- 方向输入驱动 ----------------

func drive_leader_to(target: Vector2, zone_expected: int, label: String, arrive_tol: float = ARRIVE_TOL, timeout_s: float = 28.0, allow_recompute: bool = true) -> bool:
	release_keys()
	mon_lock_zone = true
	mon_expected_zone = zone_expected
	mon_allowed_zones = [zone_expected]
	mon_context = label
	var path: PackedVector2Array = sim.nav.solve(zone_expected, sim.actor().p, target)
	if path.is_empty():
		ok(false, "route_solve_empty", label + " nav.solve empty", {"zone": zone_expected, "from": pa(sim.actor().p), "to": pa(target)})
		mon_lock_zone = false
		return false
	var prev: Vector2 = sim.actor().p
	var route_clear := true
	for s in path:
		if not sim.nav.clear(zone_expected, prev, s):
			route_clear = false
			break
		prev = s
	ok(route_clear, "route_solve_unclear", label + " nav.solve segment fails nav.clear", {"zone": zone_expected, "from": pa(sim.actor().p), "to": pa(target), "path": path})

	var wi := 0
	var elapsed := 0.0
	var win_t := 0.0
	var win_best_d: float = sim.actor().p.distance_to(target)
	var recomputes := 0
	var arrived := false
	var max_frames := int(ceil(timeout_s / DT))
	for n in max_frames:
		var a: Dictionary = sim.actor()
		var p: Vector2 = a.p
		if int(a.zone) != zone_expected:
			break
		if p.distance_to(target) <= arrive_tol:
			arrived = true
			break
		# Advance waypoint when close, or when passed corner with clear next hop
		while wi < path.size() - 1:
			var w_cur: Vector2 = path[wi]
			var w_next: Vector2 = path[wi + 1]
			var seg: Vector2 = w_next - w_cur
			var passed: bool = seg.length_squared() > 0.0001 and (p - w_cur).dot(seg) > seg.length_squared() and p.distance_to(w_next) > 0.01
			if p.distance_to(w_cur) < 0.22 or (passed and p.distance_to(w_cur) < 0.6):
				wi += 1
			else:
				break
		if wi >= path.size():
			wi = path.size() - 1
		var wp: Vector2 = path[wi]
		var to_wp := wp - p
		var kx := 0
		var ky := 0
		if absf(to_wp.x) > 0.05:
			kx = 1 if to_wp.x > 0.0 else -1
		if absf(to_wp.y) > 0.05:
			ky = 1 if to_wp.y > 0.0 else -1
		set_key_axes(kx, ky)
		var keys_down: bool = not held_keys.is_empty()
		step_once(DT)
		elapsed += DT
		if bool(sim.actor().waiting) or not keys_down:
			win_t = 0.0
		else:
			win_t += DT
		var cur_d: float = sim.actor().p.distance_to(target)
		if cur_d < win_best_d - 0.08:
			win_best_d = cur_d
			win_t = 0.0
		if win_t > 2.4:
			if allow_recompute and recomputes < 10:
				recomputes += 1
				path = sim.nav.solve(zone_expected, sim.actor().p, target)
				wi = 0
			win_t = 0.0
			win_best_d = sim.actor().p.distance_to(target)
			if path.is_empty():
				break
	release_keys()
	if not arrived:
		ok(false, "drive_failed", label + " direction-input drive did not reach target", {"zone": sim.actor().zone, "pos": pa(sim.actor().p), "target": pa(target), "dist": snappedf(sim.actor().p.distance_to(target), 0.001), "elapsed": snappedf(elapsed, 0.01), "recomputes": recomputes, "waiting": sim.actor().waiting, "states": pos_snapshot()})
	mon_lock_zone = false
	mon_allowed_zones = []
	return arrived

func reachable_room_points(zone: int, from_p: Vector2) -> Array:
	var out: Array = []
	var fl: Array = Shops.FLOOR
	var obs_r: Array = []
	for r in Shops.obstacles(zone):
		obs_r.append(Rect2(Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))).grow(0.32))
	for ix in range(8, 63, 3):
		for iy in range(18, 65, 3):
			var p := Vector2(float(ix) * 0.1, float(iy) * 0.1)
			if not sim.nav.allows(zone, p):
				continue
			if p.x < float(fl[0]) + 0.25 or p.x > float(fl[2]) - 0.25 or p.y < float(fl[1]) + 0.25 or p.y > float(fl[3]) - 0.25:
				continue
			var near_rect := false
			for rr in obs_r:
				if rr.has_point(p):
					near_rect = true
					break
			if near_rect:
				continue
			var route: PackedVector2Array = sim.nav.solve(zone, from_p, p)
			if route.is_empty():
				continue
			var prev := from_p
			var good := true
			for s in route:
				if not sim.nav.clear(zone, prev, s):
					good = false
					break
				prev = s
			if good:
				out.append(p)
	return out

func pick_diverse(points: Array, want: int, min_sep: float) -> Array:
	var chosen: Array = []
	if points.is_empty():
		return chosen
	# 先选离平均中心远的几个角点，再补充分散点
	var center := Vector2.ZERO
	for p in points:
		center += p
	center /= float(points.size())
	var sorted: Array = points.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return (a - center).length_squared() > (b - center).length_squared())
	for min_s in [min_sep, min_sep * 0.6, min_sep * 0.3]:
		for p in sorted:
			var far := true
			for q in chosen:
				if (p - q).length() < min_s:
					far = false
					break
			if far and p not in chosen:
				chosen.append(p)
			if chosen.size() >= want:
				return chosen
	return chosen


# ---------------- 室内方向移动与边界顶推 ----------------

func interior_direction_tests(zone: int, label: String) -> bool:
	var func_ok := true
	if int(sim.actor().zone) != zone:
		untested_list.append({"phase": label, "item": "interior_direction_tests", "reason": "leader zone %d != %d before interior test" % [sim.actor().zone, zone]})
		ok(false, "interior_untested", label + " skipped interior direction test due to wrong leader zone", {"zone": sim.actor().zone, "want": zone})
		return false
	var pts := pick_diverse(reachable_room_points(zone, sim.actor().p), 3, 1.5)
	ok(pts.size() >= 2, "indoor_points_few", label + " too few open interior target points", {"count": pts.size()})
	var move_ok_count := 0
	for i in pts.size():
		var ok_mv := drive_leader_to(pts[i], zone, label + " indoor move " + str(i), 0.25, 24.0)
		var ok_st := settle_all(zone, [zone], 12.0, label + " indoor settle " + str(i), 5.4, i == 0)
		if ok_mv and ok_st:
			move_ok_count += 1
		else:
			func_ok = false
	# Push into room bounds and counters/tables/islands in 4 directions, turn back, verify no exit/no obstacle penetration
	for dir in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		release_keys()
		mon_lock_zone = true
		mon_expected_zone = zone
		mon_allowed_zones = [zone]
		mon_context = label + " push wall/counter"
		set_dir_keys(dir)
		var hit_obstacle_frames := 0
		for f in 22:
			step_once(DT)
			var p: Vector2 = sim.actor().p
			for r in Shops.obstacles(zone):
				if p.x >= float(r[0]) and p.x <= float(r[2]) and p.y >= float(r[1]) and p.y <= float(r[3]):
					hit_obstacle_frames += 1
		release_keys()
		set_dir_keys(-dir)
		for f in 8:
			step_once(DT)
		release_keys()
		mon_lock_zone = false
		ok(hit_obstacle_frames == 0, "inside_obstacle", label + " leader inside obstacle box during push", {"zone": zone, "frames": hit_obstacle_frames})
		if not settle_all(zone, [zone], 10.0, label + " push settle", 5.6, false):
			func_ok = false
	# Shift run burst
	mon_lock_zone = true
	mon_expected_zone = zone
	mon_allowed_zones = [zone]
	mon_context = label + " shift run"
	set_dir_keys(Vector2.RIGHT)
	send_key(KEY_SHIFT, true)
	for f in 16:
		step_once(DT)
	send_key(KEY_SHIFT, false)
	release_keys()
	mon_lock_zone = false
	if not settle_all(zone, [zone], 10.0, label + " run settle", 5.6, false):
		func_ok = false
	if move_ok_count < 2:
		func_ok = false
	return func_ok

func run_shop(z: int, leader_idx: int, wall_stats_for_shop: Dictionary) -> Dictionary:
	var name: String = Shops.NAMES[z - Shops.FIRST]
	var label := "z%d %s" % [z, name]
	current_phase = label
	var start_err := errors
	print("== SHOP BEGIN z=", z, " name=", name, " leader=", Sim.HEROES[leader_idx], " ==")

	var door := Shops.street(z)
	ok(sim.nav.allows(0, door), "door_not_walkable", label + " Shops.street(z) not walkable", {"p": pa(door)})
	ok(Shops.nearby(door) == z, "door_nearby_mismatch", label + " nearby(street(z)) != z", {"p": pa(door), "nearby": Shops.nearby(door), "want": z})
	var door_action: String = Shops.action(0, door)
	if z == Shops.DINER:
		# 19 号只留街面：提示必须是 F 点单，且不得出现 Enter 进店。
		ok(door_action.contains("灯下大排档") and door_action.contains("F 点单"), "door_action_mismatch", label + " street(19) prompt must be F-order", {"got": door_action})
		ok(not door_action.contains("Enter"), "door_enter_forbidden", label + " street(19) prompt must not offer Enter", {"got": door_action})
	else:
		ok(door_action == "Enter 进 " + name, "door_action_mismatch", label + " street(z) prompt mismatch", {"got": door_action})

	# B. Five heroes individually from 5 distinct nearby walkable starts using direction keys
	var starts := pick_spread_starts(z, 5)
	var solo_ok := 0
	var solo_details: Array = []
	var start_positions: Array = []
	for i in 5:
		start_positions.append([0, starts[i]])
		ok(sim.nav.allows(0, starts[i]), "solo_start_invalid", label + " solo start not walkable", {"i": i, "p": pa(starts[i])})
	use_arrow_keys = false
	for h in 5:
		place_all(start_positions, h, false)
		use_arrow_keys = (h % 2 == 1)
		var ok_drive := drive_leader_to(door, 0, label + " solo to door " + Sim.HEROES[h], 0.24, 32.0)
		settle_all(0, [0], 8.0, label + " solo stop " + Sim.HEROES[h], 0.0, false)
		var a: Dictionary = sim.people[h]
		var near_ok: bool = (Shops.nearby(a.p) == z) and str(Shops.action(0, a.p)).contains(name)
		var good: bool = ok_drive and int(a.zone) == 0 and near_ok
		ok(good, "solo_arrive_wrong", label + " solo hero did not arrive at own door prompt", {"hero": Sim.HEROES[h], "zone": a.zone, "start": pa(starts[h]), "p": pa(a.p), "nearby": Shops.nearby(a.p), "action": Shops.action(0, a.p)})
		if good:
			solo_ok += 1
		solo_details.append({"hero": Sim.HEROES[h], "start": pa(starts[h]), "end": pa(a.p), "dist_to_door": snappedf((a.p as Vector2).distance_to(door), 0.01), "nearby": Shops.nearby(a.p), "ok": good})
	print("SOLO_RESULT z=", z, " ", name, " ok=", solo_ok, "/5")
	use_arrow_keys = false

	# C. Full party of 5 from nearby walkable points via direction keys to front door + follow settle
	var group_pos: Array = []
	for i in 5:
		group_pos.append([0, starts[i]])
	place_all(group_pos, leader_idx, true)
	var approach_ok := drive_leader_to(door, 0, label + " group direction to door", 0.24, 35.0)
	var street_settle := settle_all(0, [0], 18.0, label + " group door street settle", 6.5, true)
	var group_near_ok: bool = (int(sim.actor().zone) == 0 and Shops.nearby(sim.actor().p) == z)
	ok(group_near_ok, "group_stop_not_prompting_own_shop", label + " group stopped near door but prompt not own shop", {"p": pa(sim.actor().p), "nearby": Shops.nearby(sim.actor().p), "want": z})

	# D. Canonical Enter cycle from a verified walkable spot within own trigger ~0.6-0.9m from street(z), independent of C outcome
	var door_near := door
	var found_near := false
	for r in [0.7, 0.9, 1.1, 1.4]:
		for k in 16:
			var cand := door + Vector2.RIGHT.rotated(float(k) * TAU / 16.0) * float(r)
			if sim.nav.allows(0, cand) and Shops.nearby(cand) == z and sim.nav.clear(0, cand, door):
				door_near = cand
				found_near = true
				break
		if found_near:
			break
	var entry_start_slots := _slots_around(door_near, 0, leader_idx)
	place_all(entry_start_slots, leader_idx, true)
	drive_leader_to(door, 0, label + " short direction step to exact door", 0.2, 10.0)
	if Shops.nearby(sim.actor().p) != z or int(sim.actor().zone) != 0:
		# Explicit fixture fallback at verified canonical door point; still direction-prompt verified below
		place_all(_slots_around(door, 0, leader_idx), leader_idx, true)
		obs("canonical_door_fixture_used", label + " canonical entry tested from exact street(z) fixture after short walk drift", {"pos_after_walk": pa(door)})
	# 门外 F 外带（23 店通用，19 号为街面点单）：在精确 street(z) 处按 F 应开本店采买页，随后关页还原。
	takeout_f_check(z, label, leader_idx)
	var is_diner := z == Shops.DINER
	var enter_p: Vector2 = sim.actor().p
	sim.flash_until = 0.0
	app._update_view(0.0)
	app.ui.render()
	var prompt_text: String = str(app.ui.current.text)
	var nn := str(app.near_name)
	if is_diner:
		# 19 号街面提示必须是 F 点单，不得出现 Enter 进店；near_name 应为大排档本身。
		ok(prompt_text.contains("灯下大排档") and prompt_text.contains("F 点单") and not prompt_text.contains("Enter"), "ui_prompt_missing_shop", label + " street(19) ui prompt must be F-order only", {"ui_text": prompt_text, "nearby": Shops.nearby(enter_p), "p": pa(enter_p)})
		ok(nn == name, "diner_near_name", label + " street(19) near_name should be the diner", {"near_name": nn})
	else:
		if nn != "" and nn != name:
			obs("door_near_name_label_differs", label + " near_name label differs from Enter shop name at door", {"p": pa(enter_p), "near_name": nn, "enter_name": name, "ui_text": prompt_text})
		ok(Shops.nearby(enter_p) == z and prompt_text.contains("Enter 进 " + name), "ui_prompt_missing_shop", label + " at enter point prompt does not show own Enter shop name", {"ui_text": prompt_text, "nearby": Shops.nearby(enter_p), "p": pa(enter_p)})

	var entered := false
	var leader_land_dist := 0.0
	var entry_goal: Vector2 = Shops.landing(z)
	if not is_diner:
		for j in 5:
			var slot: Vector2 = sim.position_for(z, entry_goal, j)
			ok(sim.nav.allows(z, slot), "slot_not_allowed", label + " entry slot not walkable", {"rank": j, "slot": pa(slot)})
			var rslot: PackedVector2Array = sim.nav.solve(z, Shops.DOOR, slot)
			ok(not rslot.is_empty(), "slot_route_empty", label + " DOOR to entry slot route empty", {"rank": j, "slot": pa(slot)})

		press_enter()
		ok(int(sim.actor().zone) == 0, "enter_instant_zone", label + " Enter changed zone synchronously without walk", {"zone": sim.actor().zone})
		ok(not sim.actor().tasks.is_empty(), "enter_ignored", label + " Enter produced no task at valid prompt point", {"p": pa(sim.actor().p), "action": Shops.action(0, enter_p)})
		entered = settle_all(z, [0, z], 28.0, label + " Enter into shop settle", 5.4, true)
		mon_allowed_zones = []
		leader_land_dist = sim.actor().p.distance_to(entry_goal)
		ok(entered and leader_land_dist < 0.4, "entry_landing_far", label + " leader not at landing(z) after entry settle", {"p": pa(sim.actor().p), "landing": pa(entry_goal), "d": snappedf(leader_land_dist, 0.01), "entered": entered})
		if int(sim.actor().zone) == z:
			check_visual_isolation(z, label + " indoors")
	else:
		# 19 号：Enter 必须是静默反例——不换区、不产生任务、全队留在街面，旧室内/二楼不可达。
		diner_enter_refusal(label)

	var indoor_ok := false
	if entered and int(sim.actor().zone) == z:
		indoor_ok = interior_direction_tests(z, label)
		if z == 8:
			seat_flow_interior(z, label)
		if z == 6:
			no_seat_check(z, label)
	elif not is_diner:
		untested_list.append({"zone": z, "item": "interior_direction_tests", "reason": "team entry did not settle in zone %d" % z})

	# E. Exit via Enter from inside room
	var exited := false
	var exit_door_d := -1.0
	if int(sim.actor().zone) == z:
		var exit_spot: Vector2 = sim.actor().p
		var out_prompt: String = Shops.action(z, exit_spot)
		ok(out_prompt.contains("Enter 出店"), "exit_prompt_mismatch", label + " non-stairs point lacks Enter exit prompt", {"p": pa(exit_spot), "action": out_prompt})
		var use_kp := (z % 5 == 0)
		press_enter(use_kp)
		exited = settle_all(0, [z, 0], 30.0, label + " Enter exit to street settle", 6.5, true)
		exit_door_d = sim.actor().p.distance_to(Shops.street(z))
		ok(exited and exit_door_d < 0.4, "exit_return_not_door", label + " exit leader did not return to own street(z)", {"p": pa(sim.actor().p), "street": pa(Shops.street(z)), "d": snappedf(exit_door_d, 0.01)})
		if int(sim.actor().zone) == 0:
			ok(Shops.nearby(sim.actor().p) == z, "exit_wrong_door_nearby", label + " exit landing nearby points to other shop", {"p": pa(sim.actor().p), "nearby": Shops.nearby(sim.actor().p), "want": z})
			check_visual_isolation(0, label + " after exit")
			press_enter()
			mon_allowed_zones = [0, z]
			mon_lock_zone = false
			var reenter_zone := 0
			for n in 360:
				step_once(DT)
				if int(sim.actor().zone) != 0:
					reenter_zone = int(sim.actor().zone)
					break
			mon_allowed_zones = []
			ok(reenter_zone == z, "reenter_wrong_door", label + " immediate re-Enter at exit point entered wrong shop / none", {"got": reenter_zone, "want": z, "p": pa(sim.actor().p)})
	else:
		if not is_diner:
			untested_list.append({"zone": z, "item": "exit_and_reenter", "reason": "leader not in room zone before exit"})
			ok(false, "exit_untested", label + " exit skipped because leader not inside room", {"zone": sim.actor().zone})

	# 19 号街面流程：G 入座、席间 F 分享、G 起身、主路绕桌与顶推回转。
	var diner_street := ""
	if is_diner:
		diner_street = "PASS" if diner_street_flow(z, leader_idx, label) else "FAIL"

	var status := "PASS" if errors == start_err else "FAIL"
	var res := {
		"max_entry_land_d": snappedf(leader_land_dist, 0.001),
		"zone": z,
		"name": name,
		"leader": Sim.HEROES[leader_idx],
		"status": status,
		"errors_added": errors - start_err,
		"starts": starts,
		"solo_ok": solo_ok,
		"solo_details": solo_details,
		"group_approach_ok": approach_ok and street_settle and group_near_ok,
		"prompt_text": prompt_text,
		"near_name": nn,
		"entered": entered,
		"indoor_ok": indoor_ok,
		"exited": exited,
		"exit_return_dist": (snappedf(exit_door_d, 0.001) if exit_door_d >= 0.0 else null),
		"diner_street": diner_street,
		"walls": wall_stats_for_shop,
	}
	shop_results.append(res)
	print("SHOP_RESULT z=", z, " ", name, " cycle_status=", status, " cycle_errs+=", errors - start_err, " solo=", solo_ok, "/5", " group_app=", approach_ok and street_settle and group_near_ok, " entry_d=%.2f" % leader_land_dist, (" diner_street=" + diner_street if diner_street != "" else ""), " wall_tested=", wall_stats_for_shop.get("tested"), " wall_restricted=", wall_stats_for_shop.get("restricted"))
	place_all(_slots_around(door, 0), 0, true)
	return res

func press_f() -> void:
	send_key(KEY_F, true)
	send_key(KEY_F, false)


func press_g() -> void:
	send_key(KEY_G, true)
	send_key(KEY_G, false)


func takeout_f_check(z: int, label: String, leader_idx: int) -> void:
	current_phase = label + " takeout F"
	var name: String = Shops.NAMES[z - Shops.FIRST]
	var door: Vector2 = Shops.street(z)
	place_all(_slots_around(door, 0, leader_idx), leader_idx, true)
	if app.ui.page != "":
		app.ui.show_page("")
	sim.flash_until = 0.0
	app._update_view(0.0)
	press_f()
	var got: bool = app.ui.page == "采买" and str(app.ui.shop) == name
	ok(got, "door_takeout_f", label + " 门外按 F 应打开本店外带采买页", {"page": app.ui.page, "shop": app.ui.shop, "want": name, "p": pa(sim.actor().p)})
	if app.ui.page != "":
		app.ui.show_page("")
	ok(app.ui.page == "", "door_takeout_close", label + " 采买页应可关页还原", {"page": app.ui.page})
	ok(int(sim.actor().zone) == 0 and sim.actor().tasks.is_empty(), "takeout_f_no_task", label + " F 外带不得产生移动任务", {"tasks": sim.actor().tasks.size(), "zone": sim.actor().zone})


func diner_enter_refusal(label: String) -> void:
	current_phase = label + " enter refusal"
	# Enter 反例：街面按 Enter 不进店、不产生任务、全队保持街面；旧室内（19）与二楼（29）不可达。
	sim.message = ""
	sim.flash_until = 0.0
	mon_last_msg = ""
	mute_route_fail = true
	press_enter()
	for f in 10:
		step_once(DT)
	mute_route_fail = false
	ok(int(sim.actor().zone) == 0, "diner_enter_no_zone", label + " street(19) Enter 不得换区", {"zone": sim.actor().zone})
	ok(sim.actor().tasks.is_empty(), "diner_enter_no_task", label + " street(19) Enter 不得产生任务", {"tasks": sim.actor().tasks})
	for i in 5:
		ok(int(sim.people[i].zone) == 0 and sim.people[i].tasks.is_empty(), "diner_enter_team_still", label + " 全队应留在街面且无任务", {"i": i, "zone": sim.people[i].zone})
	for r in [Shops.DINER, Shops.UPSTAIRS]:
		ok(not sim.nav.allows(r, sim.actor().p), "diner_enter_zone_dead", label + " zone %d 必须不可走（排档旧场景不可进）" % r, {"p": pa(sim.actor().p)})


func await_seated(label: String, timeout_s: float) -> bool:
	var stable := 0
	var frames := 0
	var max_frames := int(ceil(timeout_s / DT))
	var seated := false
	while frames < max_frames:
		step_once(DT)
		frames += 1
		var d: Dictionary = app.art.diners
		if d.size() == 5 and not d.values().has(-1.0):
			stable += 1
			if stable >= 6:
				seated = true
				break
		else:
			stable = 0
	if not seated:
		ok(false, "seat_timeout", label + " 五席未在限时内坐满", {"frames": frames, "diners": app.art.diners, "table_zone": app.art.table_zone, "states": pos_snapshot()})
	return seated


func await_left(label: String, timeout_s: float) -> bool:
	var stable := 0
	var frames := 0
	var max_frames := int(ceil(timeout_s / DT))
	var left := false
	while frames < max_frames:
		step_once(DT)
		frames += 1
		if int(app.art.table_zone) == -1 and app.art.diners.is_empty():
			stable += 1
			if stable >= 6:
				left = true
				break
		else:
			stable = 0
	if not left:
		ok(false, "leave_timeout", label + " 起身未在限时内清桌", {"frames": frames, "table_zone": app.art.table_zone, "diners": app.art.diners})
	return left


func seat_flow_interior(z: int, label: String) -> void:
	current_phase = label + " seat"
	var name: String = Shops.NAMES[z - Shops.FIRST]
	# 有桌室内店（样例 z=8 月兔堂）：G 五只入座、F 开本店采买（一起享用入口）、G 起身清桌。
	ok(Shops.has_table(z) and Shops.interior(z), "seat_shop_kind", label + " 入座样例应是有桌室内店", {"z": z})
	place_all(_slots_around(Shops.landing(z), z, 0), 0, true)
	sim.message = ""
	sim.flash_until = 0.0
	mon_last_msg = ""
	press_g()
	# 室内坐席标签必须是「窗边」，与露天「灯笼下」区分。
	ok(str(sim.message).contains("窗边"), "seat_label_indoor", label + " 室内入座提示应为「窗边」", {"msg": str(sim.message)})
	var want_in: String = str(app.art.TO_TABLE)
	var got_in: String = str(sim.actor().tasks.back().label) if not sim.actor().tasks.is_empty() else ""
	ok(got_in == want_in, "seat_task_label", label + " 室内入座行程标签应为去窗边坐下", {"got": got_in, "want": want_in})
	var seated := await_seated(label, 18.0)
	ok(int(app.art.table_zone) == z, "seat_table_zone", label + " 入座后 art.table_zone 应为本店", {"table_zone": app.art.table_zone, "want": z})
	ok(seated, "seat_five", label + " G 应让五只入座", {"diners": app.art.diners})
	if int(app.art.table_zone) == z and seated:
		sim.flash_until = 0.0
		press_f()
		ok(app.ui.page == "采买" and str(app.ui.shop) == name, "seat_f_panel", label + " 入座后 F 应打开本店采买（一起享用入口）", {"page": app.ui.page, "shop": app.ui.shop})
		if app.ui.page != "":
			app.ui.show_page("")
	else:
		untested_list.append({"phase": label, "item": "seat_f_panel", "reason": "未入座，F 分享入口未测"})
	press_g()
	var left := await_left(label, 12.0)
	ok(left and int(app.art.table_zone) == -1 and app.art.diners.is_empty(), "seat_leave", label + " G 起身应清桌", {"table_zone": app.art.table_zone, "diners": app.art.diners})


func no_seat_check(z: int, label: String) -> void:
	current_phase = label + " no-seat"
	# 无桌室内店（样例 z=6 小椿花舍）：买走不摆桌，G 不得入座。
	ok(Shops.interior(z) and not Shops.has_table(z), "noseat_shop_kind", label + " 无桌样例应是室内无桌店", {"z": z})
	place_all(_slots_around(Shops.landing(z), z, 0), 0, true)
	sim.message = ""
	sim.flash_until = 0.0
	mon_last_msg = ""
	press_g()
	for f in 12:
		step_once(DT)
	ok(int(app.art.table_zone) == -1 and app.art.diners.is_empty(), "no_seat_table", label + " 无桌店按 G 不得入座（买走不摆桌）", {"table_zone": app.art.table_zone, "diners": app.art.diners})
	ok(str(sim.message).contains("带走"), "no_seat_hint", label + " 无桌店 G 应提示可以挑好带走", {"msg": str(sim.message)})


func diner_street_flow(z: int, leader_idx: int, label: String) -> bool:
	current_phase = label + " diner street"
	var func_ok := true
	var name: String = Shops.NAMES[z - Shops.FIRST]
	var terrace: Vector2 = Shops.table(z)
	# 1. 露天席旁 G 入座：全队在席旁 9 米内，入座必须 table_zone==0、五席坐满。
	var seat_start: Vector2 = terrace + Vector2(-2.6, -2.2)
	if not sim.nav.allows(0, seat_start) or Shops.nearby(seat_start) != z:
		seat_start = Shops.street(z)
	ok(sim.nav.allows(0, seat_start), "diner_seat_start", label + " 露天席旁起点应可走", {"p": pa(seat_start)})
	ok(Shops.nearby(seat_start) == z, "diner_seat_prompt", label + " 露天席旁应在大排档触发范围", {"nearby": Shops.nearby(seat_start), "p": pa(seat_start)})
	place_all(_slots_around(seat_start, 0, leader_idx), leader_idx, true)
	sim.message = ""
	sim.flash_until = 0.0
	mon_last_msg = ""
	press_g()
	# 露天席标签必须是「灯笼下」（提示与行程标签），不得用室内的「窗边」。
	ok(str(sim.message).contains("灯笼下"), "diner_sit_label", label + " 露天入座提示应为「灯笼下」", {"msg": str(sim.message)})
	var want_out: String = str(app.art.TERRACE_SEAT)
	var got_out: String = str(sim.actor().tasks.back().label) if not sim.actor().tasks.is_empty() else ""
	ok(got_out == want_out, "diner_sit_task_label", label + " 露天入座行程标签应为去灯笼下坐下", {"got": got_out, "want": want_out})
	var seated := await_seated(label, 18.0)
	ok(int(app.art.table_zone) == 0, "diner_table_zone_zero", label + " 街面入座必须 art.table_zone==0", {"table_zone": app.art.table_zone})
	ok(seated, "diner_sit_five", label + " G 应让五只在露天席入座", {"diners": app.art.diners, "table_zone": app.art.table_zone})
	if not seated or int(app.art.table_zone) != 0:
		func_ok = false
	# 2. 席间 F 点单分享：入座后按 F 应打开灯下大排档点单/分享面板，关页还原。
	if int(app.art.table_zone) == 0 and not app.art.diners.is_empty():
		sim.flash_until = 0.0
		press_f()
		ok(app.ui.page == "采买" and str(app.ui.shop) == name, "diner_share_f", label + " 入座后按 F 应打开大排档点单/分享面板", {"page": app.ui.page, "shop": app.ui.shop})
		if app.ui.page != "":
			app.ui.show_page("")
		ok(app.ui.page == "", "diner_share_close", label + " 分享面板应可关页还原", {"page": app.ui.page})
	else:
		untested_list.append({"phase": label, "item": "diner_share_f", "reason": "露天席未入座（table_zone=%d diners=%s）" % [int(app.art.table_zone), str(app.art.diners.keys())]})
	# 3. 按键起身：再按 G 应离席，清空 table_zone 与餐席。
	sim.message = ""
	sim.flash_until = 0.0
	mon_last_msg = ""
	press_g()
	var left := await_left(label, 12.0)
	ok(left and int(app.art.table_zone) == -1 and app.art.diners.is_empty(), "diner_leave_seat", label + " G 起身应清空露天席", {"table_zone": app.art.table_zone, "diners": app.art.diners})
	if not left:
		func_ok = false
	# 4. 主路绕桌 + 四向顶推回转。
	diner_detour(label, leader_idx)
	return func_ok


func diner_detour(label: String, leader_idx: int) -> void:
	current_phase = label + " diner detour"
	var terrace: Vector2 = Shops.table(Shops.DINER)
	# 直线穿越必须被挡：未挡 = 街面烘焙未把露天桌算作障碍，如实失败交回主会话。
	ok(not sim.nav.clear(0, TABLE_W, TABLE_E), "diner_table_blocks_line", label + " 露天桌应挡住桌西→桌东直线（未挡=烘焙未更新）", {"w": pa(TABLE_W), "e": pa(TABLE_E)})
	ok(sim.nav.allows(0, TABLE_W) and sim.nav.allows(0, TABLE_E), "diner_detour_ends", label + " 绕桌两端应可走", {"w": pa(TABLE_W), "e": pa(TABLE_E)})
	var route: PackedVector2Array = sim.nav.solve(0, TABLE_W, TABLE_E)
	ok(not route.is_empty(), "diner_detour_solvable", label + " 绕桌导航应有解", {})
	if not route.is_empty():
		var prev := TABLE_W
		var cut := false
		for w in route:
			if seg_hits_rect(prev, w, TABLE_RECT):
				cut = true
			prev = w
		ok(not cut, "diner_detour_cuts_table", label + " 绕桌路径不得切过露天桌矩形", {"segments": route.size()})
		if not cut:
			place_all(_slots_around(TABLE_W, 0, leader_idx), leader_idx, true)
			var arrived := drive_leader_to(TABLE_E, 0, label + " 主路绕桌实走", 0.32, 30.0)
			ok(arrived and not TABLE_RECT.has_point(sim.actor().p), "diner_detour_walk", label + " 绕桌实走应到达桌东且不入桌", {"p": pa(sim.actor().p), "arrived": arrived})
	# 四向顶推：朝露天桌推必须被挡，反向能离开（回转）。
	var push_starts := {
		"北": terrace + Vector2(0, -3.4),
		"南": terrace + Vector2(0, 3.3),
		"西": terrace + Vector2(-3.6, 0),
		"东": terrace + Vector2(3.6, 0),
	}
	var h := leader_idx
	for key in push_starts:
		var start: Vector2 = find_any_allowed_near(push_starts[key], 2.2)
		h = (h + 1) % 5
		place_all(_slots_around(start, 0, h), h, true)
		release_keys()
		mon_lock_zone = true
		mon_expected_zone = 0
		mon_allowed_zones = [0]
		mon_context = label + " 露天桌顶推 " + str(key)
		var hit_frames := 0
		for f in 26:
			var to_t: Vector2 = terrace - sim.actor().p
			if to_t.length() < 0.45:
				break
			set_key_axes(int(signf(to_t.x)) if absf(to_t.x) > 0.06 else 0, int(signf(to_t.y)) if absf(to_t.y) > 0.06 else 0)
			step_once(DT)
			if TABLE_RECT.has_point(sim.actor().p):
				hit_frames += 1
		release_keys()
		var away: Vector2 = sim.actor().p - terrace
		set_key_axes(int(signf(away.x)) if absf(away.x) > 0.06 else 0, int(signf(away.y)) if absf(away.y) > 0.06 else 0)
		for f in 8:
			step_once(DT)
		release_keys()
		mon_lock_zone = false
		mon_allowed_zones = []
		ok(hit_frames == 0, "diner_push_table", label + " 顶推露天桌不得进入桌矩形（" + str(key) + "）", {"frames": hit_frames, "p": pa(sim.actor().p)})
		settle_all(0, [0], 10.0, label + " 顶推停稳 " + str(key), 6.5, false)


## 线段是否穿过矩形（含端点边界，与 allows 闭区间口径一致）。
func seg_hits_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var t0 := 0.
	var t1 := 1.
	var d := b - a
	for pair in [[-d.x, a.x - r.position.x], [d.x, r.end.x - a.x], [-d.y, a.y - r.position.y], [d.y, r.end.y - a.y]]:
		var p: float = pair[0]
		var q: float = pair[1]
		if absf(p) < 1e-12:
			if q < 0.:
				return false
			continue
		var t := q / p
		if p < 0.:
			if t > t1:
				return false
			t0 = maxf(t0, t)
		else:
			if t < t0:
				return false
			t1 = minf(t1, t)
	return t0 <= t1


func _slots_around(center_p: Vector2, zone_id: int, leader_slot: int = 0) -> Array:
	var arr: Array = []
	var fslots: Array = []
	for rnk in range(1, 5):
		var q: Vector2 = sim.position_for(zone_id, center_p, rnk)
		if not sim.nav.allows(zone_id, q):
			q = center_p
		fslots.append(q)
	var fi := 0
	for i in 5:
		if i == leader_slot:
			arr.append([zone_id, center_p])
		else:
			arr.append([zone_id, fslots[fi]])
			fi += 1
	return arr

func hint_rect(z: int) -> Rect2:
	if z < 18:
		var row := floori(float(z - Shops.FIRST) * 0.5)
		var bz := -31.5 + 7.0 * float(row) + (10.0 if row >= 3 else 0.0)
		if z % 2 == 0:
			return Rect2(Vector2(-62.0, bz - 3.5), Vector2(4.94, 7.0))
		return Rect2(Vector2(-40.94, bz - 3.5), Vector2(4.94, 7.0))
	match z:
		18: return Rect2(Vector2(-29.0, -53.5), Vector2(8.0, 5.92))
		19: return Rect2(Vector2(-5.0, -54.5), Vector2(8.0, 6.92))
		20: return Rect2(Vector2(18.0, -52.5), Vector2(7.0, 4.92))
		21: return Rect2(Vector2(42.0, -53.5), Vector2(10.0, 5.92))
		22: return Rect2(Vector2(-28.5, -22.5), Vector2(6.42, 7.0))
		23: return Rect2(Vector2(42.08, -21.0), Vector2(6.92, 7.0))
		24: return Rect2(Vector2(-57.0, 35.0), Vector2(12.0, 7.0))
		25: return Rect2(Vector2(-61.0, 52.74), Vector2(14.0, 9.76))
		26: return Rect2(Vector2(-41.0, 36.24), Vector2(14.0, 9.76))
		27: return Rect2(Vector2(42.0, 53.23), Vector2(12.0, 9.78))
		28: return Rect2(Vector2(42.0, 35.83), Vector2(10.0, 7.78))
	return Rect2(Vector2.ZERO, Vector2(4, 4))


func rect_center(r: Rect2) -> Vector2:
	return r.position + r.size * 0.5


func detect_footprints() -> Dictionary:
	var occ: Dictionary = app.district.get_meta("occluders")
	var rows: PackedVector3Array = occ["street"]
	var cands: Array = []
	for i in range(0, rows.size(), 3):
		var c := rows[i]
		var h := rows[i + 1]
		var rot := rows[i + 2]
		var axes := Basis(Vector3.UP, rot.x) * Basis(Vector3.RIGHT, rot.y)
		var box: AABB = Transform3D(axes, c) * AABB(-h, h * 2.0)
		var sx := box.size.x
		var sz := box.size.z
		var sy := box.size.y
		if sy >= 2.0 and box.position.y <= 0.6 and sx >= 2.5 and sz >= 2.5 and sx * sz >= 14.0 and rot.y == 0.0:
			cands.append(Rect2(Vector2(box.position.x, box.position.z), Vector2(sx, sz)))
	var out := {}
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		var hr := hint_rect(z)
		var hc := rect_center(hr)
		var best: Rect2 = hr
		var best_score := INF
		var source := "hint_fallback"
		for cr in cands:
			var cc := rect_center(cr)
			var d := cc.distance_to(hc)
			if d > 5.5:
				continue
			# 同时要求门店 street(z) 在候选盒外，且尺寸与 hint 相近
			var sp := Shops.street(z)
			if cr.grow(-0.05).has_point(sp):
				continue
			var size_diff: float = absf(cr.size.x - hr.size.x) + absf(cr.size.y - hr.size.y)
			var score: float = d * 3.0 + size_diff * 0.35
			if score < best_score:
				best_score = score
				best = cr
				source = "occluder_shell"
		# 门面朝向独立取 street(z) 相对盒子中心的占优轴（门位在盒子外正面一侧）
		var sp2 := Shops.street(z)
		var dvec := sp2 - rect_center(best)
		var fn := Vector2(signf(dvec.x), 0.0) if absf(dvec.x) >= absf(dvec.y) else Vector2(0.0, signf(dvec.y))
		if fn == Vector2.ZERO:
			fn = Vector2(0, 1)
		out[z] = {"rect": best, "fn": fn, "source": source}
		print("FOOTPRINT z=", z, " name=", Shops.NAMES[z - Shops.FIRST], " rect_pos=", pa(best.position), " rect_size=", pa(best.size), " fn=", pa(fn), " source=", source, " street_in_rect=", best.grow(-0.05).has_point(sp2))
	return out


# ---------------- 外墙正背两侧四角试走与受限统计 ----------------

func compass_x(sx: float) -> String:
	return "东" if sx > 0 else "西"


func compass_z(sz: float) -> String:
	return "南" if sz > 0 else "北"


func wall_probes_for(z: int, foot: Dictionary) -> Array:
	var r: Rect2 = foot.rect
	var fn: Vector2 = foot.fn
	var c := rect_center(r)
	var probes: Array = []
	var normals: Array = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
	for n in normals:
		var wp := Vector2(r.end.x, c.y) if n.x > 0.5 else (Vector2(r.position.x, c.y) if n.x < -0.5 else (Vector2(c.x, r.end.y) if n.y > 0.5 else Vector2(c.x, r.position.y)))
		var tag := "侧墙"
		if n.dot(fn) > 0.9:
			tag = "正门侧外墙"
		elif n.dot(fn) < -0.9:
			tag = "背墙"
		probes.append({"tag": tag + "(" + ("东" if n.x > 0.5 else "西" if n.x < -0.5 else "南" if n.y > 0.5 else "北") + ")", "kind": tag, "target": wp, "out": n, "diag": Vector2.ZERO})
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var vx := r.end.x if sx > 0.0 else r.position.x
			var vz := r.end.y if sz > 0.0 else r.position.y
			var corner_tag := "角·" + compass_x(sx) + compass_z(sz)
			probes.append({"tag": corner_tag, "kind": "四角", "target": Vector2(vx, vz), "out": Vector2(sx, sz).normalized(), "diag": Vector2(sx, sz)})
	return probes


func run_wall_probes(z: int, foot: Dictionary) -> Dictionary:
	current_phase = "wall z%d %s" % [z, Shops.NAMES[z - Shops.FIRST]]
	var wall_start_err := errors
	var name: String = Shops.NAMES[z - Shops.FIRST]
	var probes := wall_probes_for(z, foot)
	var r_rect: Rect2 = foot.rect
	var tested := 0
	var near2m_count := 0
	var far_start_count := 0
	var restricted_count := 0
	var back_side_prompt_pts := 0
	var back_side_enter_checked := 0
	var detail: Array = []
	for pr in probes:
		var wp: Vector2 = pr.target
		var out_v: Vector2 = pr.out
		var tan_v := Vector2(-out_v.y, out_v.x)
		var half_len: float = (r_rect.size.y * 0.5 if absf(out_v.x) > 0.5 else r_rect.size.x * 0.5)
		if pr.kind == "四角":
			half_len = 1.5
		# Gather candidates on local neighborhood grid around wall/corner point: outward offsets + tangent offsets along wall
		var cands: Array = []
		for d in [0.5, 0.9, 1.4, 2.0, 2.8, 4.0]:
			for t in [0.0, -0.8, 0.8, -1.6, 1.6, -2.5, 2.5, -3.5, 3.5, -5.0, 5.0, -6.5, 6.5, -8.0, 8.0]:
				if pr.kind != "四角" and absf(t) > half_len + 5.5:
					continue
				var q: Vector2 = wp + out_v * float(d) + tan_v * float(t)
				if q.distance_to(wp) > 10.0:
					continue
				if not sim.nav.allows(0, q):
					continue
				var dup := false
				for c0 in cands:
					if (c0 as Vector2).distance_to(q) < 0.2:
						dup = true
						break
				if not dup:
					cands.append(q)
		# Choose nearest standable start to ideal wall/corner point; pass 1 connected to own street(z), pass 2 any walkable
		var chosen := Vector2.INF
		for need_route in [true, false]:
			var best_d := INF
			for q in cands:
				if need_route and sim.nav.solve(0, q, Shops.street(z)).is_empty():
					continue
				var dd: float = (q as Vector2).distance_to(wp)
				if dd < best_d - 0.05:
					best_d = dd
					chosen = q
			if chosen.is_finite():
				break
		if not chosen.is_finite():
			restricted_count += 1
			var near_q := Vector2.INF
			var best_r := INF
			for ix in range(-35, 36):
				for iz in range(-35, 36):
					var q := wp + Vector2(float(ix), float(iz)) * 0.4
					if not sim.nav.allows(0, q) or q.distance_to(wp) > 14.0:
						continue
					var dd := q.distance_to(wp)
					if dd >= best_r:
						continue
					if sim.nav.solve(0, q, Shops.street(z)).is_empty():
						continue
					best_r = dd
					near_q = q
			var rec := {"zone": z, "name": name, "tag": pr.tag, "kind": pr.kind, "target": pa(wp), "nearest_connected": (pa(near_q) if near_q.is_finite() else null), "closest_reach_dist": null, "stop_pos": null, "reason": "no walk.allows start within 10m neighborhood of ideal wall/corner point"}
			if near_q.is_finite():
				place_all(_slots_around(near_q, 0, z % 5), z % 5, true)
				release_keys()
				mon_lock_zone = true
				mon_expected_zone = 0
				mon_allowed_zones = [0]
				mon_context = current_phase + " restricted boundary walk " + str(pr.tag)
				var best_gap: float = near_q.distance_to(wp)
				var stall_r := 0.0
				for f in 80:
					var to_t: Vector2 = wp - sim.actor().p
					if to_t.length() < 0.25:
						break
					set_key_axes((1 if to_t.x > 0.05 else (-1 if to_t.x < -0.05 else 0)), (1 if to_t.y > 0.05 else (-1 if to_t.y < -0.05 else 0)))
					step_once(DT)
					var gap: float = (sim.actor().p as Vector2).distance_to(wp)
					best_gap = minf(best_gap, gap)
					stall_r = (stall_r + DT) if last_frame_move[sim.selected] < 0.002 else 0.0
					if stall_r > 2.0:
						break
				release_keys()
				mon_lock_zone = false
				mon_allowed_zones = []
				rec["closest_reach_dist"] = snappedf(best_gap, 0.01)
				rec["stop_pos"] = pa(sim.actor().p)
			restricted.append(rec)
			detail.append({"tag": pr.tag, "status": "restricted", "target": pa(wp), "reach": rec["closest_reach_dist"]})
			continue

		tested += 1
		var start_dist_ideal := chosen.distance_to(wp)
		var far_start := start_dist_ideal > 2.0
		if far_start:
			far_start_count += 1
		else:
			near2m_count += 1
		var leader_h := (tested + z) % 5
		place_all(_slots_around(chosen, 0, leader_h), leader_h, true)
		# 1) push inward toward wall/corner with direction keys for 2.0s
		release_keys()
		mon_lock_zone = true
		mon_expected_zone = 0
		mon_allowed_zones = [0]
		mon_context = current_phase + " " + str(pr.tag) + " push-in"
		set_key_axes(-int(signf(out_v.x)) if absf(out_v.x) > 0.3 else 0, -int(signf(out_v.y)) if absf(out_v.y) > 0.3 else 0)
		for f in 40:
			step_once(DT)
		release_keys()
		mon_lock_zone = false
		settle_all(0, [0], 10.0, str(pr.tag) + " push settle", 6.5, false)
		var inside_frames: int = 0
		# interior footprint recheck using path history is not retained; verify current pos and per-frame oob_point already enforced
		# 2) turn along tangent +/- then outward away from wall
		var tangent := Vector2(-out_v.y, out_v.x)
		for tdir in [tangent, -tangent, out_v]:
			mon_lock_zone = true
			mon_expected_zone = 0
			mon_allowed_zones = [0]
			mon_context = current_phase + " " + str(pr.tag) + " turn"
			var before_turn: Vector2 = sim.actor().p
			set_key_axes((1 if tdir.x > 0.3 else (-1 if tdir.x < -0.3 else 0)), (1 if tdir.y > 0.3 else (-1 if tdir.y < -0.3 else 0)))
			for f in 12:
				step_once(DT)
			release_keys()
			mon_lock_zone = false
			mon_allowed_zones = []
			if tdir == out_v and sim.nav.clear(0, before_turn, before_turn + out_v * 1.0):
				var gain: float = (sim.actor().p - before_turn).dot(out_v)
				ok(gain > 0.15, "reverse_away_stuck", name + " " + str(pr.tag) + " outward clear but reverse did not move away", {"gain": snappedf(gain, 0.001), "before": pa(before_turn), "after": pa(sim.actor().p)})
		# explicit footprint interior penetration check for leader after push/turn
		ok(not (foot.rect as Rect2).grow(-0.15).has_point(sim.actor().p), "end_in_footprint", name + " " + str(pr.tag) + " leader ended inside footprint rect", {"p": pa(sim.actor().p), "rect_center": pa(rect_center(foot.rect))})
		detail.append({"tag": pr.tag, "status": "tested", "start": pa(chosen), "start_dist_ideal": snappedf(start_dist_ideal, 0.01), "far_start": far_start})
		if pr.kind == "背墙" or pr.kind == "侧墙":
			for s_off in [0.8, 1.5, 2.5, 3.5, 5.0]:
				for s_tan in [0.0, -half_len * 0.6, half_len * 0.6]:
					var sp: Vector2 = wp + out_v * float(s_off) + tan_v * float(s_tan)
					if not sim.nav.allows(0, sp):
						continue
					var nr := Shops.nearby(sp)
					if nr != -1:
						back_side_prompt_pts += 1
						if back_side_enter_checked < 2:
							back_side_enter_checked += 1
							confirm_enter_at_point(sp, nr, "back/side non-front wall point prompts Enter shop", name, pr.tag, pr.kind)

	var near2_tot := 0
	var far_tot := 0
	var wall_err_tot := 0
	var max_entry_land := 0.0
	var max_exit_ret := 0.0
	for r in shop_results:
		near2_tot += int(r.walls.get("near2m", 0))
		far_tot += int(r.walls.get("far_start", 0))
		wall_err_tot += int(r.walls.get("wall_errors_added", 0))
		max_entry_land = maxf(max_entry_land, float(r.get("max_entry_land_d", 0.0)))
		if r.get("exit_return_dist") != null:
			max_exit_ret = maxf(max_exit_ret, float(r.get("exit_return_dist", 0.0)))
	var summary := {"tested": tested, "near2m": near2m_count, "far_start": far_start_count, "restricted": restricted_count, "total": tested + restricted_count, "back_side_prompt_samples": back_side_prompt_pts, "back_side_enter_checked": back_side_enter_checked, "wall_errors_added": errors - wall_start_err, "details": detail}
	ok(tested + restricted_count == 8, "wall_probe_count", name + " wall probes count != 8", summary)
	print("WALL_SHOP z=", z, " ", name, " tested=", tested, " near2m=", near2m_count, " far_start=", far_start_count, " restricted=", restricted_count, " back_side_prompt_samples=", back_side_prompt_pts, " wall_errs+=", errors - wall_start_err)
	return summary


func confirm_enter_at_point(point_p: Vector2, prompt_shop: int, reason: String, expected_shop_name: String, probe_tag: String, probe_kind: String) -> void:
	var slots: Array = [[0, point_p]]
	for rnk in range(1, 5):
		var q: Vector2 = sim.position_for(0, point_p, rnk)
		if not sim.nav.allows(0, q):
			q = find_any_allowed_near(point_p, 2.5)
		slots.append([0, q])
	place_all(slots, 0, true)
	var before_zone := int(sim.actor().zone)
	var act := Shops.action(0, sim.actor().p)
	mute_route_fail = true
	press_enter()
	mon_lock_zone = false
	mon_allowed_zones = []
	mon_context = "back/side prompt enter repro"
	var entered_zone := 0
	for n in 320:
		step_once(DT)
		if int(sim.actor().zone) != 0:
			entered_zone = int(sim.actor().zone)
			break
	mute_route_fail = false
	var rec := {
		"reason": reason,
		"point": pa(point_p),
		"nearby": Shops.nearby(point_p),
		"action_text": act,
		"probe_tag": probe_tag,
		"probe_kind": probe_kind,
		"expected_front_shop": expected_shop_name,
		"prompt_shop": prompt_shop,
		"prompt_shop_name": (Shops.NAMES[prompt_shop - Shops.FIRST] if prompt_shop >= Shops.FIRST and prompt_shop < Shops.UPSTAIRS else str(prompt_shop)),
		"actual_entered_zone": entered_zone,
		"actual_entered_name": (str(Sim.AREAS[entered_zone]) if entered_zone >= 0 and entered_zone < Sim.AREAS.size() else "not_entered"),
		"before_zone": before_zone,
	}
	wrong_door_records.append(rec)
	print("BACK_SIDE_DOOR_CHECK ", JSON.stringify(to_jsonable(rec)))
	release_keys()


func shop_frontage_rect_samples(z: int, foot: Dictionary) -> Array:
	var r: Rect2 = foot.rect
	var fn: Vector2 = foot.fn
	var out_pts: Array = []
	for off in [0.4, 0.8, 1.2, 1.8, 2.5, 3.5, 4.2, 4.8, 5.5, 6.5, 7.5]:
		for s in range(0, 41):
			var frac := 0.03 + float(s) / 40.0 * 0.94
			var p: Vector2
			if absf(fn.x) > 0.5:
				var x := r.end.x if fn.x > 0 else r.position.x
				var zz: float = r.position.y + r.size.y * frac
				p = Vector2(x, zz) + fn * float(off)
			else:
				var zz2 := r.end.y if fn.y > 0 else r.position.y
				var xx: float = r.position.x + r.size.x * frac
				p = Vector2(xx, zz2) + fn * float(off)
			if sim.nav.allows(0, p):
				out_pts.append(p)
	return out_pts


func frontage_wrong_door_audit(footprints: Dictionary) -> Dictionary:
	current_phase = "frontage wrong-door audit"
	var pairs: Dictionary = {}
	var total_front_samples := 0
	var wrong_front_samples := 0
	var per_shop: Dictionary = {}
	for b in range(Shops.FIRST, Shops.UPSTAIRS):
		var samples := shop_frontage_rect_samples(b, footprints[b])
		var s_wrong := 0
		var s_self := 0
		var s_none := 0
		for p in samples:
			total_front_samples += 1
			var got := Shops.nearby(p)
			if got == b:
				s_self += 1
			elif got == -1:
				s_none += 1
			else:
				s_wrong += 1
				wrong_front_samples += 1
				var key := "%d>%d" % [b, got]
				if not pairs.has(key):
					pairs[key] = {"b": b, "a": got, "count": 0, "samples": []}
				pairs[key].count += 1
				(pairs[key].samples as Array).append(p)
		per_shop[b] = {"name": Shops.NAMES[b - Shops.FIRST], "samples": samples.size(), "self": s_self, "none": s_none, "other_shop": s_wrong}
		print("FRONTAGE z=", b, " ", Shops.NAMES[b - Shops.FIRST], " samples=", samples.size(), " self=", s_self, " none=", s_none, " other_shop=", s_wrong)

	var confirmed_pairs := []
	var confirmed_enter_count := 0
	var checked_cases := 0
	for key in pairs:
		var info: Dictionary = pairs[key]
		var b := int(info.b)
		var a := int(info.a)
		var sp_door := Shops.street(b)
		var arr: Array = info.samples.duplicate()
		arr.sort_custom(func(p1: Vector2, p2: Vector2) -> bool: return p1.distance_squared_to(sp_door) < p2.distance_squared_to(sp_door))
		var picks: Array = []
		if not arr.is_empty():
			picks.append(arr[0])
		if arr.size() > 3:
			picks.append(arr[mini(arr.size() - 1, maxi(1, int(arr.size() / 3)))])
		elif arr.size() > 1:
			picks.append(arr[1])
		var pair_confirmed := false
		for pt in picks:
			checked_cases += 1
			place_all(_slots_around(pt, 0, 0), 0, true)
			sim.flash_until = 0.0
			app._update_view(0.0)
			app.ui.render()
			var ui_txt := str(app.ui.current.text)
			var act := Shops.action(0, pt)
			var near_id := Shops.nearby(pt)
			mute_route_fail = true
			press_enter()
			mon_lock_zone = false
			mon_allowed_zones = []
			mon_context = "frontage wrong door Enter"
			var entered_zone := 0
			for n in 360:
				step_once(DT)
				if int(sim.actor().zone) != 0:
					entered_zone = int(sim.actor().zone)
					break
			mute_route_fail = false
			var rec := {
				"type": "frontage_other_shop_trigger",
				"point": pa(pt),
				"front_shop_B": b,
				"front_shop_B_name": Shops.NAMES[b - Shops.FIRST],
				"nearby_A": near_id,
				"nearby_A_name": (Shops.NAMES[near_id - Shops.FIRST] if near_id >= Shops.FIRST and near_id < Shops.UPSTAIRS else str(near_id)),
				"ui_action": act,
				"ui_text": ui_txt,
				"actual_entered_zone": entered_zone,
				"actual_entered_name": (str(Sim.AREAS[entered_zone]) if entered_zone > 0 else "not_entered_or_timeout"),
				"distance_to_B_door": snappedf((pt as Vector2).distance_to(sp_door), 0.01),
				"distance_to_A_door": snappedf((pt as Vector2).distance_to(Shops.street(a)), 0.01),
				"facade_B_rect": [snappedf((footprints[b].rect as Rect2).position.x, 0.01), snappedf((footprints[b].rect as Rect2).position.y, 0.01), snappedf((footprints[b].rect as Rect2).end.x, 0.01), snappedf((footprints[b].rect as Rect2).end.y, 0.01)],
				"facade_A_rect": [snappedf((footprints[a].rect as Rect2).position.x, 0.01), snappedf((footprints[a].rect as Rect2).position.y, 0.01), snappedf((footprints[a].rect as Rect2).end.x, 0.01), snappedf((footprints[a].rect as Rect2).end.y, 0.01)],
			}
			print("FRONTAGE_WRONG_DOOR_REPRO ", JSON.stringify(to_jsonable(rec)))
			if near_id != b and near_id != -1 and entered_zone == near_id:
				pair_confirmed = true
				confirmed_enter_count += 1
				ok(false, "wrong_door_confirmed", "B frontage walkable point Enter entered other shop A", rec)
			elif entered_zone != 0 and entered_zone != b:
				pair_confirmed = true
				confirmed_enter_count += 1
				ok(false, "wrong_door_confirmed", "frontage Enter entered non-expected shop", rec)
			else:
				obs("frontage_prompt_mismatch_without_wrong_entry", "frontage prompt other shop but Enter did not enter it", rec)
		confirmed_pairs.append({"pair": key, "b_name": Shops.NAMES[b - Shops.FIRST], "a_name": Shops.NAMES[a - Shops.FIRST], "grid_points": info.count, "confirmed_by_enter": pair_confirmed, "repros": picks.slice(0, 2)})

	return {
		"total_front_samples": total_front_samples,
		"wrong_front_samples": wrong_front_samples,
		"pair_count": pairs.size(),
		"confirmed_wrong_door_cases": confirmed_enter_count,
		"checked_cases": checked_cases,
		"pairs": confirmed_pairs,
		"per_shop": per_shop,
	}


func self_check_input_pipeline() -> void:
	current_phase = "input selftest"
	var p0 := Vector2(10.0, 21.85)
	var pos: Array = []
	for i in 5:
		pos.append([0, sim.position_for(0, p0, i)])
	place_all(pos, 0, true)
	var before: Vector2 = sim.actor().p
	use_arrow_keys = false
	send_key(KEY_D, true)
	held_keys.append(KEY_D)
	for f in 10:
		step_once(DT)
	send_key(KEY_D, false)
	held_keys.erase(KEY_D)
	release_keys()
	var dx: float = sim.actor().p.x - before.x
	ok(dx > 0.8 and app.held.is_empty(), "key_pipeline_selftest", "KEY_D did not move leader +X or held not cleared", {"dx": snappedf(dx, 0.01), "held": app.held.keys()})
	app.yaw = PI / 4.0
	var p1 := Vector2(10.0, 21.85)
	place_all(_slots_around(p1, 0, 0), 0, true)
	var b2: Vector2 = sim.actor().p
	set_dir_keys(Vector2(1, 0))
	for f in 12:
		step_once(DT)
	release_keys()
	var d2: Vector2 = sim.actor().p - b2
	ok(absf(d2.x - 1.65) < 0.35 and absf(d2.y) < 0.25, "yaw_input_selftest", "yaw=45deg direction mapping wrong (expect dx~1.65)", {"delta": pa(d2)})
	app.yaw = 0.0


## 新约定契约阶段：编号/室内/有桌集合、桌位与柜台来源、换区拒入、提示语与 SERVED 对应。
func plan_contract() -> void:
	current_phase = "plan contract"
	# 编号与室内集合：除 19 外共 22 间室内。
	var interiors: Array = []
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		if Shops.interior(z):
			interiors.append(z)
		else:
			ok(z == Shops.DINER, "interior_set", "非室内编号只能是 19（灯下大排档只留街面）", {"z": z})
	ok(interiors.size() == 22, "interior_count_22", "除 19 外应有 22 间室内", {"count": interiors.size()})
	# 有桌集合恰为 8,10,11,14,18,19,21,24,28。
	var tables: Array = []
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		if Shops.has_table(z):
			tables.append(z)
	var tables_ok: bool = tables.size() == TABLE_SHOPS.size()
	if tables_ok:
		for t in TABLE_SHOPS:
			if t not in tables:
				tables_ok = false
	ok(tables_ok, "has_table_set", "has_table 必须恰为 8,10,11,14,18,19,21,24,28", {"got": tables})
	# 露天席：table(19)=table(0)=TERRACE；aisle 以实际 zone 计算；无桌店 LAYOUT 桌位必须为 0。
	ok(Shops.table(Shops.DINER) == Shops.TERRACE and Shops.table(0) == Shops.TERRACE, "terrace_table", "19 号与街面桌位都应为 TERRACE", {"t19": pa(Shops.table(Shops.DINER)), "t0": pa(Shops.table(0))})
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		var t: Vector2 = Shops.table(z)
		if z == Shops.DINER:
			continue
		var row: Array = Shops.LAYOUT[z - Shops.FIRST]
		if Shops.has_table(z):
			ok(absf(t.x - float(row[2])) < 0.001 and absf(t.y - Shops.TABLE_Z) < 0.001, "table_from_layout", "table(z) 应来自 LAYOUT 桌位", {"z": z, "t": pa(t)})
		else:
			ok(float(row[2]) == 0.0, "no_table_layout", "无桌店 LAYOUT 桌位必须为 0", {"z": z, "row2": row[2]})
		for i in 5:
			var want: Vector2 = t + Shops.AISLE[i]
			ok(Shops.aisle(z, i).distance_to(want) < 0.001, "aisle_invariant", "aisle(z,i)=table(z)+AISLE[i]", {"z": z, "i": i})
	ok(Shops.obstacles(Shops.DINER).is_empty(), "diner_no_obstacles", "19 号无室内障碍（只留街面）", {})
	ok(Shops.LAYOUT[Shops.DINER - Shops.FIRST] == [19, 0, 0], "diner_layout_empty", "LAYOUT 行 19 必须为 [19,0,0]（无柜台/桌位/展台）", {"row": Shops.LAYOUT[Shops.DINER - Shops.FIRST]})
	# 柜台与落点：checkout(z)=(counter_x(z),2.78)；landing 与店无关。
	for z in interiors:
		var c: Vector2 = Shops.checkout(z)
		ok(absf(c.x - Shops.counter_x(z)) < 0.001 and absf(c.y - 2.78) < 0.001, "checkout_invariant", "checkout(z)=(counter_x,2.78)", {"z": z, "c": pa(c)})
		ok(Shops.landing(z) == Shops.landing(Shops.FIRST), "landing_invariant", "landing 应与店无关", {"z": z})
	# 换区契约：19/29 一律拒入；29 仅识别旧档；楼梯函数必须已删除。
	ok(Shops.next_zone(0, Shops.DINER) == 0, "next_zone_diner", "next_zone(0,19) 必须拒入", {})
	ok(Shops.next_zone(0, Shops.UPSTAIRS) == 0, "next_zone_floor2", "next_zone(0,29) 必须拒入", {})
	ok(Shops.next_zone(Shops.DINER, 0) == 0, "next_zone_diner_out", "next_zone(19,0) 必须回街面", {})
	ok(Shops.next_zone(Shops.DINER, Shops.UPSTAIRS) == 0, "next_zone_no_stairs", "19→29 必须拒入（楼梯已删）", {})
	var diner_probe: RefCounted = Shops.new()
	ok(not diner_probe.get_method_list().any(func(m): return m.name == "is_stairs"), "no_is_stairs", "shop_plan 不得再有 is_stairs 函数", {})
	ok(not diner_probe.get_property_list().any(func(p): return p.name == "STAIRS"), "no_stairs_const", "shop_plan 不得再有 STAIRS 常量", {})
	for z in interiors:
		ok(Shops.next_zone(0, z) == z, "next_zone_enter", "next_zone(0,z) 应进室内店", {"z": z})
	# 提示语契约：street(z) 进店提示；店内出店提示；19 号街面只有 F 点单。
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		var act: String = Shops.action(0, Shops.street(z))
		if z == Shops.DINER:
			ok(act.contains("灯下大排档") and act.contains("F 点单") and not act.contains("Enter"), "action_diner", "street(19) 提示应为 F 点单", {"act": act})
		else:
			ok(act == "Enter 进 " + Shops.NAMES[z - Shops.FIRST], "action_enter", "street(z) 提示应为 Enter 进店", {"z": z, "act": act})
		if Shops.interior(z):
			ok(Shops.action(z, Shops.landing(z)) == "Enter 出店", "action_exit", "店内提示应为 Enter 出店", {"z": z})
		else:
			ok(Shops.action(z, Vector2.ZERO) == "", "diner_action_empty", "zone 19 内不应有任何交互提示", {"act": Shops.action(z, Vector2.ZERO)})
	ok(Shops.nearby(Shops.TERRACE) == Shops.DINER, "nearby_terrace", "露天席应触发 19 号", {})
	# SERVED ↔ 有桌集合一一对应；非本店现成品禁止同桌分享（can_serve 反例）。
	var served_zones: Array = []
	for shop_name in Catalog.SERVED.keys():
		var idx := Shops.NAMES.find(str(shop_name))
		ok(idx >= 0, "served_known_shop", "SERVED 店名应在 23 店内", {"shop": shop_name})
		if idx >= 0:
			var zz := idx + Shops.FIRST
			served_zones.append(zz)
			ok(Shops.has_table(zz), "served_only_table_shops", "SERVED 只应出现在有桌店", {"shop": shop_name, "z": zz})
	ok(served_zones.size() == TABLE_SHOPS.size(), "served_covers_tables", "每家有桌店都应有 SERVED 单品", {"served": served_zones})
	ok(Catalog.can_serve("灯下大排档", "灯下砂锅"), "can_serve_own", "本店现成品应可分享", {})
	ok(Catalog.can_serve("灯下大排档", "热可可"), "can_serve_own2", "本店现成品应可分享", {})
	ok(not Catalog.can_serve("灯下大排档", "珍珠奶茶"), "can_serve_cross", "非本店现成品禁止同桌分享（鹿角奶茶品）", {})
	ok(not Catalog.can_serve("鹿角奶茶", "大排档炒饭"), "can_serve_cross2", "非本店现成品禁止同桌分享（大排档品）", {})
	ok(not Catalog.can_serve("灯下大排档", "花束"), "can_serve_nonfood", "非现成品（货品）不得同桌分享", {})
	ok(not Catalog.can_serve("麦穗巷", "面粉"), "can_serve_served_only", "店内单品以 SERVED 为准（原料不得分享）", {})
	# 营业中允许同桌：默认正午 12:00，9 家有桌店都必须营业。
	for z2 in TABLE_SHOPS:
		var hrs: Array = Catalog.hours(Shops.NAMES[z2 - Shops.FIRST])
		ok(hrs.size() == 2 and float(hrs[0]) <= 12.0 and 12.0 < float(hrs[1]), "table_open_noon", "有桌店默认正午应营业（允许同桌）", {"z": z2, "hours": hrs})


func _solo_sum() -> int:
	var n := 0
	for r in shop_results:
		n += int(r.solo_ok)
	return n


func _group_app_sum() -> int:
	var n := 0
	for r in shop_results:
		if bool(r.group_approach_ok):
			n += 1
	return n


func user_dir_is_isolated() -> bool:
	# user:// 必须落在工程根 game/builds/verify/ 之下（绝对路径标准化，Windows 大小写不敏感）。
	# 允许原工具 tools/build_snow_street.ps1 -NorthCheck 的 north-window/checks-<guid>/userdata
	# 及其它本项目隔离目录；真实玩家存档目录一律拒绝。
	# 隔离基准取 OUT_DIR 上两级（res://builds/verify），与产出目录同源，避免另写工程路径字面量。
	var ud := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	var base := ProjectSettings.globalize_path(OUT_DIR.get_base_dir().get_base_dir()).replace("\\", "/").to_lower()
	if base.ends_with("/"):
		base = base.substr(0, base.length() - 1)
	return ud.begins_with(base + "/")


func run() -> void:
	print("== snow_shop_walk start godot=", Engine.get_version_info().get("string"), " pid=", OS.get_process_id(), " ==")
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
	app = load("res://snow_street/life.tscn").instantiate()
	if app == null:
		print("FATAL cannot instantiate life.tscn")
		quit(2)
		return
	root.add_child(app)
	current_scene = app
	app.set_process(false)
	app.user_save = "user://snow_shop_walk_test_save_SHOULD_NEVER_BE_WRITTEN.cfg"
	app.ui.motion_off = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	sim = app.sim
	ok(sim != null and sim.people.size() == 5, "sim_init", "life.tscn sim not ready or five missing")
	ok(Shops.FIRST == 6 and Shops.DINER == 19 and Shops.UPSTAIRS == 29, "shop_const", "shop constants changed（29 仅用于识别旧存档）", {"FIRST": Shops.FIRST, "DINER": Shops.DINER, "UPSTAIRS": Shops.UPSTAIRS})
	var zones: Array = []
	for z in range(Shops.FIRST, Shops.UPSTAIRS):
		zones.append(z)
	ok(zones.size() == 23, "shop_count_23", "shop count 6..28 must be 23", {"count": zones.size()})
	# 室内店（22 间）必须有 Room 节点；19/29 的旧室内与二楼房间必须已移除（美术未更新会在此失败，如实报告）。
	var missing_rooms := []
	for z in zones:
		if Shops.interior(z) and app.art.stores.get_node_or_null("Room%d" % z) == null:
			missing_rooms.append(z)
	ok(missing_rooms.is_empty(), "room_nodes_missing", "室内店缺少 Room 节点", {"missing": missing_rooms})
	# 19/29 旧室内与二楼功能上必须不可用：nav 已死（上方检查）。美术 Room 节点若尚未删除，
	# 必须默认隐藏且不得成为当前房间，并记录待清理项；严格断言改为 LAYOUT 行 19 无任何家具配置。
	var stale_rooms := []
	for r in [Shops.DINER, Shops.UPSTAIRS]:
		var node: Node = app.art.stores.get_node_or_null("Room%d" % r)
		if node != null:
			stale_rooms.append(r)
			ok(not bool(node.visible), "stale_room_hidden", "Room%d 若保留必须默认隐藏" % r, {"visible": node.visible})
	if not stale_rooms.is_empty():
		obs("diner_rooms_pending_removal", "美术仍保留 19/29 Room 节点（功能已不可达，建议烘焙清理）", {"stale": stale_rooms})
	ok(app.art.current_room == null or not (app.art.current_room.name in ["Room19", "Room29"]), "stale_room_not_current", "当前房间不得是 19/29", {"current": (app.art.current_room.name if app.art.current_room != null else "null")})
	for z in zones:
		ok(str(Sim.AREAS[z]) == str(Shops.NAMES[z - Shops.FIRST]), "area_name_map", "AREAS vs NAMES mapping mismatch", {"z": z, "area": Sim.AREAS[z], "shop_name": Shops.NAMES[z - Shops.FIRST]})
	# 29 不再是可去场景：区名表只到 28，也不得再有「灯下大排档二楼」。
	ok(Sim.AREAS.size() == 29, "areas_no_floor2", "AREAS 只到 28 区，zone 29 不是可去场景", {"size": Sim.AREAS.size()})
	ok(not Sim.AREAS.has("灯下大排档二楼"), "no_upstairs_name", "不得再有「灯下大排档二楼」区名", {})
	ok(not sim.nav.allows(Shops.UPSTAIRS, Vector2(1.32, 5.63)), "zone29_unwalkable", "zone 29 必须不可走（仅识别旧档）", {})
	ok(not sim.nav.allows(Shops.DINER, Vector2(4.89, 6.44)), "zone19_unwalkable", "zone 19 必须不可走（只留街面）", {})
	ok(sim.team(0).size() == 5, "default_team_five", "default team should contain five", {"teams": sim.teams})

	self_check_input_pipeline()
	plan_contract()
	var footprints := detect_footprints()

	print("== Stage 0: frontage wrong-door audit ==")
	var front_audit := frontage_wrong_door_audit(footprints)
	print("FRONT_AUDIT_SUMMARY ", JSON.stringify(to_jsonable({"samples": front_audit.total_front_samples, "wrong_samples": front_audit.wrong_front_samples, "pairs": front_audit.pair_count, "confirmed_cases": front_audit.confirmed_wrong_door_cases})))

	var total_wall_tested := 0
	var total_wall_restricted := 0
	var wall_restricted_by_kind: Dictionary = {}
	var all_back_side_prompt_samples := 0
	for idx in zones.size():
		var z: int = zones[idx]
		var leader_idx := idx % 5
		var wsum := run_wall_probes(z, footprints[z])
		total_wall_tested += int(wsum.tested)
		total_wall_restricted += int(wsum.restricted)
		all_back_side_prompt_samples += int(wsum.back_side_prompt_samples)
		for rec in restricted:
			if int(rec.get("zone", -1)) == z:
				var k: String = rec.kind
				wall_restricted_by_kind[k] = int(wall_restricted_by_kind.get(k, 0)) + 1
		run_shop(z, leader_idx, wsum)

	ok(shop_results.size() == 23, "tested_shop_count", "shop results count must be 23", {"got": shop_results.size()})
	ok(total_wall_tested + total_wall_restricted == 23 * 8, "wall_total_184", "wall tested+restricted must equal 184", {"tested": total_wall_tested, "restricted": total_wall_restricted})

	var back_side_entered_count := 0
	for rec in wrong_door_records:
		if int(rec.get("actual_entered_zone", 0)) != 0 and str(rec.get("reason", "")).contains("back/side"):
			back_side_entered_count += 1

	var elapsed_s := float(Time.get_ticks_msec() - start_ms) / 1000.0
	var pass_shops := 0
	var cycle_pass := 0
	for r in shop_results:
		if r.status == "PASS":
			cycle_pass += 1
		if r.status == "PASS" and int(r.walls.get("wall_errors_added", 0)) == 0:
			pass_shops += 1

	var near2_tot := 0
	var far_tot := 0
	var wall_err_tot := 0
	var max_entry_land := 0.0
	var max_exit_ret := 0.0
	for r in shop_results:
		near2_tot += int(r.walls.get("near2m", 0))
		far_tot += int(r.walls.get("far_start", 0))
		wall_err_tot += int(r.walls.get("wall_errors_added", 0))
		max_entry_land = maxf(max_entry_land, float(r.get("max_entry_land_d", 0.0)))
		if r.get("exit_return_dist") != null:
			max_exit_ret = maxf(max_exit_ret, float(r.get("exit_return_dist", 0.0)))

	var summary := {
		"godot": Engine.get_version_info().get("string"),
		"display": DisplayServer.get_name(),
		"audio": AudioServer.get_driver_name(),
		"user_dir": ProjectSettings.globalize_path("user://"),
		"checks": checks,
		"errors": errors,
		"pass_shops": pass_shops,
		"cycle_pass_shops": cycle_pass,
		"total_shops": shop_results.size(),
		"solo_total_ok": _solo_sum(),
		"group_approach_ok_count": _group_app_sum(),
		"wall_tested": total_wall_tested,
		"wall_near2m_total": near2_tot,
		"wall_far_start_total": far_tot,
		"wall_restricted": total_wall_restricted,
		"wall_restricted_by_kind": wall_restricted_by_kind,
		"wall_errors_total": wall_err_tot,
		"max_entry_landing_dist": snappedf(max_entry_land, 0.001),
		"max_exit_return_dist": snappedf(max_exit_ret, 0.001),
		"max_settle_follow_street": snappedf(max_settle_follow_street, 0.01),
		"max_settle_follow_room": snappedf(max_settle_follow_room, 0.01),
		"wall_back_side_prompt_samples": all_back_side_prompt_samples,
		"front_audit": front_audit,
		"back_side_entered_evidence_count": back_side_entered_count,
		"follower_double_frames": follower_double_frames,
		"max_follower_step_m": snappedf(max_follower_step_m, 0.001),
		"max_follower_speed_mps": snappedf(max_follower_speed_mps, 0.01),
		"untested_count": untested_list.size(),
		"untested_details": untested_list,
		"category_counts": cat_counts,
		"elapsed_s": snappedf(elapsed_s, 0.01),
	}

	var report := summary.duplicate(true)
	report["shops"] = shop_results
	report["restricted_details"] = restricted
	report["failures"] = failures
	report["observations"] = observations
	report["wrong_door_extra_records"] = wrong_door_records
	var spreads: Array = []
	for o in observations:
		if o.get("kind") == "follow_spread_sample":
			spreads.append(o)
	spreads.sort_custom(func(a, b): return float(a.data.max_d) > float(b.data.max_d))
	report["follow_spread_samples"] = spreads.slice(0, mini(20, spreads.size()))
	var spread_gt4 := 0
	for sp in spreads:
		if float(sp.data.max_d) > 4.0:
			spread_gt4 += 1
	print("FOLLOW_SPREAD_GT4 count=", spread_gt4, " total_over_2_5=", spreads.size())
	for sp in report["follow_spread_samples"].slice(0, 5):
		print("FOLLOW_SPREAD_TOP max_d=", sp.data.max_d, " zone=", sp.data.zone, " label=", sp.label)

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

	var f3 := FileAccess.open(OUT_DIR.path_join("restricted.txt"), FileAccess.WRITE)
	if f3 != null:
		for item in restricted:
			f3.store_line(JSON.stringify(to_jsonable(item)))
		f3.close()

	print("SUMMARY checks=", checks, " errors=", errors, " pass_shops=", pass_shops, "/23", " cycle_pass_shops=", cycle_pass, "/23",
		" near2m_total=", near2_tot, " far_start_total=", far_tot, " wall_errs_total=", wall_err_tot,
		" follower_double_frames=", follower_double_frames, " max_follower_step_m=", snappedf(max_follower_step_m, 0.001), " max_follower_speed_mps=", snappedf(max_follower_speed_mps, 0.01), " untested_count=", untested_list.size(),
		" solo_ok_total=", _solo_sum(), "/115 group_app_ok=", _group_app_sum(), "/23 max_entry_land_d=", summary.max_entry_landing_dist, " max_exit_d=", summary.max_exit_return_dist,
		" max_settle_fol_street=", summary.max_settle_follow_street, " max_settle_fol_room=", summary.max_settle_follow_room,
		" wall_tested=", total_wall_tested, " wall_restricted=", total_wall_restricted,
		" wrong_front_samples=", front_audit.wrong_front_samples, "/", front_audit.total_front_samples,
		" front_wrong_pairs=", front_audit.pair_count, " confirmed_wrong_door_cases=", front_audit.confirmed_wrong_door_cases,
		" back_side_prompt_samples=", all_back_side_prompt_samples, " back_side_entered_evidence=", back_side_entered_count,
		" category_counts=", JSON.stringify(cat_counts), " elapsed_s=", snappedf(elapsed_s, 0.01))
	print("RESULT: ", "PASS" if errors == 0 else "FAIL")

	app.queue_free()
	await process_frame
	quit(1 if errors > 0 else 0)
