extends SceneTree
## 雪灯街坊院墙穿模回归（精简无头版）：六户院墙 z=21/-39/32.6 + 自家木栅栏/x14 门/侧墙。
## oracle 来自 docs/圣诞小屋/街坊.js yard() 与 雪街.js buildFences/buildGates 的成品几何，不改生产代码。
## 用真实 life_state 逐帧输入：sim.update(1/60, 2.75m/s 世界方向, true)，与 life.gd 键盘路径一致；
## 覆盖五人贴墙斜走转弯（队尾跟随）、自动寻路、旧档读回与自家门通过三类输入。
## 逐人核对身体半径与外缘净距，不只看 allows：BODY_R=0.33（walk.gd DISPLAY_R 同源）；
## 中心落入墙盒记硬穿模 hard，净距<BODY_R 记贴墙 near，allows=true 且贴墙记通行缺陷 defect（回归信号）。
## 运行（必须隔离 APPDATA，不碰正式存档）：
##   $env:APPDATA="<仓库根>\game\builds\verify\glm-wall\appdata"
##   godot --headless --audio-driver Dummy --path game --script res://tests/snow_sign_walk.gd -- before
## 输出 res://builds/verify/glm-wall/<tag>__sign_walk.json；有违规退出 4，干净退出 0，环境受阻退出 3。

const DT := 1.0 / 60.0
const SPEED := 2.75
const BODY_R := 0.33
const OUT_DIR := "res://builds/verify/glm-wall"
const YARDS := [["A", -3.0, -39.0], ["B", 23.0, -39.0], ["C", -13.0, 32.6], ["D", 25.0, 32.6], ["E", -16.0, 21.0], ["F", 36.0, 21.0]]
## 旧档贴墙存档点 [位置, 离墙法线方向]：E 户墙、A 户墙、C 户墙、自家栅栏、自家门柱（walk 层须合法）。
const WALL_SPOTS := [[Vector2(-10, 21), Vector2(0, 1)], [Vector2(0, -39), Vector2(0, -1)],
	[Vector2(-18, 32.6), Vector2(0, -1)], [Vector2(4.85, 21), Vector2(0, 1)], [Vector2(12.7, 21), Vector2(0, 1)]]

var sim
var boxes: Array = []
var tag := "before"
var fatal: Array = []
var readback_wall: Array = []
var auto_meta: Array = []


func _initialize() -> void:
	parse_tag()
	if DisplayServer.get_name() != "headless":
		printerr("本用例只允许 --headless 运行")
		quit(3)
		return
	if not OS.get_user_data_dir().replace("\\", "/").to_lower().contains("glm-wall"):
		printerr("user:// 不在 glm-wall 隔离 APPDATA 下，拒绝运行: ", OS.get_user_data_dir())
		quit(3)
		return
	build_oracle()
	var district = load("res://snow_street/district.scn").instantiate()
	sim = load("res://snow_street/life_state.gd").new(district.get_meta("paths"))
	district.free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var reports: Array = []
	for sc in scenarios():
		var res := run_manual(sc)
		reports.append({"id": sc["id"], "end_p": snap(), "res": res})
	var res_auto := run_auto()
	reports.append({"id": "auto_route", "end_p": snap(), "res": res_auto, "auto_limits": auto_meta})
	var res_gate := run_oldsave()
	reports.append({"id": "oldsave_gate", "end_p": snap(), "res": res_gate})
	var res_wall := run_oldsave_wall()
	reports.append({"id": "oldsave_wall", "save_pts": WALL_SPOTS.map(func(s): return [s[0].x, s[0].y]),
		"readback_p": readback_wall, "end_p": snap(), "res": res_wall})
	var bad := 0
	for r in reports:
		for i in 5:
			var m: Dictionary = r["res"][i]
			var hit: bool = m["hard"] > 0 or m["defect"] > 0 or m["push_fail"] > 0 or m["move_fail"] > 0 \
				or m["illegal"] > 0
			bad += 1 if hit else 0
			print("%s %-14s #%d %-5s min_d=%.3f hard=%d near=%d defect=%d push=%d move=%d ill=%d %s" % [
				"FAIL" if hit else "ok  ", r["id"], i + 1, ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"][i],
				m["min_d"], m["hard"], m["near"], m["defect"], m["push_fail"], m["move_fail"],
				m["illegal"], m["label"]])
	var data := {"tool": "res://tests/snow_sign_walk.gd", "tag": tag, "dt": DT, "speed_mps": SPEED,
		"body_radius": BODY_R, "input": "life_state.update(1/60, 2.75m/s 世界方向, green=true) 逐帧；队尾走 follow 历史线",
		"user_data_dir": OS.get_user_data_dir(), "oracle_boxes": boxes, "reports": reports, "fatal": fatal}
	var path := "%s/%s__sign_walk.json" % [OUT_DIR, tag]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("无法写报告 " + path)
		quit(3)
		return
	f.store_string(JSON.stringify(data, "  ", true))
	f.close()
	print("SIGN_WALK tag=%s people_hits=%d/%d fatal=%d report=%s" % [tag, bad, reports.size() * 5, fatal.size(),
		ProjectSettings.globalize_path(path)])
	if not fatal.is_empty():
		print("SIGN_WALK BLOCKED ", fatal)
		quit(3)
		return
	quit(4 if bad > 0 else 0)


func box(cx: float, cz: float, w: float, d: float, kind: String, label: String) -> Dictionary:
	return {"rect": [cx - w * .5, cz - d * .5, cx + w * .5, cz + d * .5], "kind": kind, "label": label}


func build_oracle() -> void:
	# 街坊.js yard()：w=20、yard=7 → run=9.05，两段 bx=cx±5.475（基座 9.05×0.18 取最外缘），门柱 cx±1.05 方帽 0.26。
	for y in YARDS:
		for s in [-1.0, 1.0]:
			boxes.append(box(y[1] + s * 5.475, y[2], 9.05, 0.18, "wall", "%s户院墙蓝绿薄墙段(z=%s)" % [y[0], y[2]]))
			boxes.append(box(y[1] + s * 1.05, y[2], 0.26, 0.26, "post", "%s户院门柱方帽(z=%s)" % [y[0], y[2]]))
	# 雪街.js buildFences：南栏两段 z=21（雪顶宽 0.14 为外缘）、西沿 x=-3、东沿 x=23（z -8.9..20.9）、北栏 z=-9。
	boxes.append(box(4.85, 21.0, 15.5, 0.14, "wall", "自家栅栏左段(z=21)"))
	boxes.append(box(19.15, 21.0, 7.5, 0.14, "wall", "自家栅栏右段(z=21)"))
	boxes.append(box(-3.0, 6.0, 0.14, 29.8, "wall", "自家西侧沿围栏(x=-3)"))
	boxes.append(box(23.0, 6.0, 0.14, 29.8, "wall", "自家东侧沿围栏(x=23)"))
	boxes.append(box(10.0, -9.0, 25.8, 0.14, "wall", "自家北侧围栏(z=-9)"))
	# buildGates：院门木柱 x=12.7/15.3，方帽 0.34；x14 门径即 home_plan 追加矩形 [13.14,15.41,14.86,21.35]。
	for px in [12.7, 15.3]:
		boxes.append(box(px, 21.0, 0.34, 0.34, "post", "自家院门柱方帽(x=%.1f)" % px))


func box_dist(p: Vector2, r: Array) -> float:
	var dx := maxf(maxf(r[0] - p.x, 0.0), p.x - r[2])
	var dz := maxf(maxf(r[1] - p.y, 0.0), p.y - r[3])
	return Vector2(dx, dz).length()


func new_res() -> Array:
	var out: Array = []
	for i in 5:
		out.append({"min_d": INF, "label": "", "hard": 0, "near": 0, "defect": 0, "denied": 0,
			"offstreet": 0, "push_fail": 0, "move_fail": 0, "illegal": 0})
	return out


func audit(res: Array) -> void:
	for i in 5:
		var a: Dictionary = sim.people[i]
		if a.zone != 0:
			res[i]["offstreet"] += 1
			continue
		var p: Vector2 = a.p
		var ok: bool = sim.nav.allows(0, p)
		res[i]["denied"] += 0 if ok else 1
		var best := INF
		var bl := ""
		for b in boxes:
			var d: float = box_dist(p, b["rect"])
			if d < best:
				best = d
				bl = b["label"]
		if best <= 0.0:
			res[i]["hard"] += 1
		if best < BODY_R:
			res[i]["near"] += 1
			res[i]["defect"] += 1 if ok else 0
		if best < res[i]["min_d"]:
			res[i]["min_d"] = best
			res[i]["label"] = bl


func place_pts(pts: Array, check_start := true) -> void:
	sim.cancel()
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.history.clear()
	for k in [["selected", 0], ["manual", false], ["story", 0.0], ["meeting", false], ["pace", 1.0],
			["time", 0.0], ["north_light", true]]:
		sim.set(k[0], k[1])
	for i in 5:
		sim.clear(i)
		var a: Dictionary = sim.people[i]
		a.zone = 0
		a.p = pts[i]
		for k in [["face", 0.0], ["stair", -1.0], ["auto", false], ["moving", false],
				["waiting", false], ["next_idle", 1.0e9]]:
			a[k[0]] = k[1]
		if check_start and not sim.nav.allows(0, pts[i]):
			fatal.append("起点不合法 #%d %s" % [i, pts[i]])


func run_legs(legs: Array, res: Array) -> void:
	for leg in legs:
		var dir: Vector2 = leg["dir"]
		var vel := dir.normalized() * SPEED if dir.length_squared() > 0.000001 else Vector2.ZERO
		for f in int(leg["frames"]):
			sim.update(DT, vel, true)
			audit(res)


func run_manual(sc: Dictionary) -> Array:
	var pts: Array = [sc["start"]]
	var fdir: Vector2 = (sc["fdir"] as Vector2).normalized()
	for k in range(1, 5):
		pts.append(sc["start"] + fdir * (0.98 * k))
	place_pts(pts)
	var res := new_res()
	run_legs(sc["legs"], res)
	return res


func auto_stop(goal: Vector2, label: String, res: Array) -> void:
	sim.order(0, goal, label)
	if sim.people[0].tasks.is_empty():
		fatal.append("order 被拒 " + label)
		return
	# 时限按实际路线长度与自动行走速度 3.35m/s（life_state.advance）折算，留 1.6 倍绕行余量，不用固定 40 秒。
	var route: PackedVector2Array = sim.nav.solve(0, sim.people[0].p, goal)
	var dist := 0.0
	var cur: Vector2 = sim.people[0].p
	for q in route:
		dist += cur.distance_to(q)
		cur = q
	var limit := ceili(dist / 3.35 * 60.0 * 1.6) + 120
	var best := INF
	var stall := 0
	var n := 0
	while not sim.people[0].tasks.is_empty() and n < limit:
		sim.update(DT, Vector2.ZERO, true)
		audit(res)
		n += 1
		var d: float = sim.people[0].p.distance_to(goal)
		if d < best - 0.05:
			best = d
			stall = 0
		else:
			stall += 1
	if sim.people[0].tasks.is_empty():
		if sim.people[0].p.distance_to(goal) > 1.0:
			fatal.append("未到达 %s 剩%.2fm" % [label, sim.people[0].p.distance_to(goal)])
	elif stall >= 240:
		fatal.append("寻路停滞 %s 已%.1f秒未接近 剩%.2fm" % [label, stall / 60.0, best])
	else:
		fatal.append("寻路超时 %s 路线%.1fm 限%d帧 用%d帧" % [label, dist, limit, n])
	auto_meta.append({"goal": label, "route_m": snappedf(dist, 0.1), "limit_frames": limit, "frames_used": n,
		"done": sim.people[0].tasks.is_empty()})
	run_legs([{"name": "settle_松键停步", "frames": 120, "dir": Vector2.ZERO}], res)


func run_auto() -> Array:
	auto_meta = []
	place_pts([Vector2(10.0, 23.0), Vector2(10.98, 23.0), Vector2(11.96, 23.0), Vector2(12.94, 23.0), Vector2(13.92, 23.0)])
	var res := new_res()
	auto_stop(Vector2(8.2, -44.4), "雪灯夜市", res)
	auto_stop(Vector2(14.0, 21.85), "家门口", res)
	return res


func run_oldsave() -> Array:
	var yard: Array = [Vector2(13.5, 16.4), Vector2(14.2, 17.3), Vector2(13.6, 18.4), Vector2(14.4, 19.2), Vector2(14.0, 20.3)]
	place_pts(yard)
	var res := new_res()
	var path := "user://glm_wall_old.cfg"
	if not sim.save_at(path):
		fatal.append("存档失败")
		return res
	place_pts([Vector2(10.0, 23.0), Vector2(11.0, 23.0), Vector2(12.0, 23.0), Vector2(13.0, 23.0), Vector2(14.0, 23.0)])
	if not sim.read_at(path):
		fatal.append("读档失败")
		return res
	for i in 5:
		if sim.people[i].zone != 0 or sim.people[i].p.distance_to(yard[i]) > 0.01:
			fatal.append("旧档位置未恢复 #%d %s" % [i, sim.people[i].p])
	# 旧档现场：五人从自家前院向北经 x14 门出户，再停步；领队必须真的穿过门到街侧。
	run_legs([{"name": "gate_out_出户", "frames": 150, "dir": Vector2(0, 1)},
		{"name": "settle_松键停步", "frames": 40, "dir": Vector2.ZERO}], res)
	if sim.people[0].p.y <= 21.7:
		fatal.append("旧档出户未穿门 领队z=%.2f" % sim.people[0].p.y)
	return res


## 旧档贴墙：五人分别贴邻院墙/自家栅栏/门柱存档，读档后须就近推出身体净距（不可远传、不可整档失败）并能移动。
func run_oldsave_wall() -> Array:
	var pts: Array = []
	for s in WALL_SPOTS:
		pts.append(s[0])
	# 造旧档：刻意序列化墙内位置（新通行规则下非法），故绕过 place_pts 起点检查；落点合法性改在读档后逐人断言。
	place_pts(pts, false)
	var res := new_res()
	var path := "user://glm_wall_old2.cfg"
	if not sim.save_at(path):
		fatal.append("贴墙存档失败")
		return res
	place_pts([Vector2(10.0, 23.0), Vector2(11.0, 23.0), Vector2(12.0, 23.0), Vector2(13.0, 23.0), Vector2(14.0, 23.0)])
	if not sim.read_at(path):
		fatal.append("贴墙读档整档失败")
		return res
	readback_wall = snap()
	for i in 5:
		var back: Vector2 = sim.people[i].p
		if not sim.nav.allows(0, back):
			res[i]["illegal"] += 1
		if back.distance_to(pts[i]) > 1.5:
			res[i]["push_fail"] += 1
		if clearance(i) < BODY_R - 0.003:
			res[i]["push_fail"] += 1
	# 能移动：贴墙的 A/C 两户成员先后领队，向各自的街道侧走出，队尾随历史线散开。
	var lead := [1, 0]
	for id in lead:
		sim.select(id)
		run_legs([{"name": "move_out_%d" % id, "frames": 45, "dir": WALL_SPOTS[id][1]}], res)
	var after: Array = snap()
	for i in 5:
		if Vector2(after[i][0], after[i][1]).distance_to(Vector2(readback_wall[i][0], readback_wall[i][1])) <= 0.3:
			res[i]["move_fail"] += 1
	return res


func scenarios() -> Array:
	return [
		{"id": "yard_z21_E", "start": Vector2(-6.2, 22.8), "fdir": Vector2(1, 0), "legs": [
			{"name": "squeeze_斜挤墙", "frames": 78, "dir": Vector2(-0.42, -0.91)},
			{"name": "along_沿墙拐弯向西", "frames": 150, "dir": Vector2(-1, -0.06)},
			{"name": "settle_松键停步", "frames": 24, "dir": Vector2.ZERO}]},
		{"id": "yard_zm39_A", "start": Vector2(-5.8, -41.8), "fdir": Vector2(-1, 0.05), "legs": [
			{"name": "squeeze_斜挤墙", "frames": 78, "dir": Vector2(0.35, 0.94)},
			{"name": "along_沿墙拐弯向东", "frames": 165, "dir": Vector2(1, 0.06)},
			{"name": "settle_松键停步", "frames": 24, "dir": Vector2.ZERO}]},
		{"id": "yard_z32_6_C", "start": Vector2(-11.4, 30.5), "fdir": Vector2(1, 0), "legs": [
			{"name": "squeeze_斜挤墙", "frames": 78, "dir": Vector2(-0.32, 0.95)},
			{"name": "along_沿墙拐弯向西", "frames": 120, "dir": Vector2(-1, 0.08)},
			{"name": "settle_松键停步", "frames": 24, "dir": Vector2.ZERO}]},
		{"id": "home_gate_x14", "start": Vector2(9.6, 22.8), "fdir": Vector2(-1, 0), "legs": [
			{"name": "squeeze_斜挤栅栏", "frames": 78, "dir": Vector2(0.62, -0.78)},
			{"name": "along_沿栅栏向院门", "frames": 72, "dir": Vector2(0.75, -0.66)},
			{"name": "gate_turn_拐入窄门", "frames": 84, "dir": Vector2(0.05, -1)},
			{"name": "settle_松键停步", "frames": 30, "dir": Vector2.ZERO}]},
	]


func parse_tag() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		tag = RegEx.create_from_string("[^A-Za-z0-9_-]+").sub(String(args[0]).strip_edges(), "_", true)
	if tag.is_empty():
		tag = "before"


func snap() -> Array:
	var out: Array = []
	for i in 5:
		var p: Vector2 = sim.people[i].p
		out.append([snappedf(p.x, 0.001), snappedf(p.y, 0.001)])
	return out


func clearance(i: int) -> float:
	var best := INF
	var p: Vector2 = sim.people[i].p
	for b in boxes:
		best = minf(best, box_dist(p, b["rect"]))
	return best
