extends SceneTree

## ensemble.gd 三人五只三段动作的无头回归：不打开窗口、不写文件、不联网。
## 运行：Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy --quit-after 200 --path game --script res://tests/ensemble_check.gd

const Ensemble := preload("res://nobi_study/ensemble.gd")
const Gestures := preload("res://nobi_study/gestures.gd")
const Rabbit := preload("res://nobi_study/nobi.gd")
const Carrot := preload("res://nobi_study/yesbi.gd")
const HEROES := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
const DURATIONS := [6.4, 5.6, 6.0]
const NAMES := ["瞌睡传染", "左右踏步", "合影倒数"]
const MAIN_KEYS := ["body", "tail", "head", "left_hand", "right_hand", "left_foot", "right_foot"]
const YESBI_KEYS := ["head", "left_hand", "right_hand", "left_foot", "right_foot"]
const ARM_MAX := 10.8
const EPS := 0.0001

var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func finite_vec(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

func finite_xf(t: Transform3D) -> bool:
	return finite_vec(t.origin) and finite_vec(t.basis.x) and finite_vec(t.basis.y) and finite_vec(t.basis.z)

func head_yaw(pose: Dictionary) -> float:
	var b: Basis = (pose["head"] as Transform3D).basis
	return atan2(b.z.x, b.z.z)

func head_roll(pose: Dictionary) -> float:
	var b: Basis = (pose["head"] as Transform3D).basis
	return atan2(-b.x.y, b.y.y)

func foot_rise(pose: Dictionary) -> float:
	return maxf((pose["left_foot"] as Transform3D).origin.y, (pose["right_foot"] as Transform3D).origin.y)

func arm_rel(pose: Dictionary, i: int, key: String) -> float:
	var h: Transform3D = pose[key]
	if i == 4:
		return h.origin.y
	return h.origin.y - (pose["body"] as Transform3D).origin.y

func idle_pose(pose: Dictionary, i: int) -> bool:
	for key in (YESBI_KEYS if i == 4 else MAIN_KEYS):
		var tr: Transform3D = pose[key]
		if not tr.is_equal_approx(Transform3D.IDENTITY):
			return false
	return true

func near_idle(pose: Dictionary, i: int, tol: float) -> bool:
	for key in (YESBI_KEYS if i == 4 else MAIN_KEYS):
		var tr: Transform3D = pose[key]
		if tr.origin.length() > tol:
			return false
		for axis in [tr.basis.x, tr.basis.y, tr.basis.z]:
			if (axis - axis.normalized()).length() > tol:
				return false
	return true

func run() -> void:
	var inst = Ensemble.new()
	check(inst is RefCounted, "ensemble.gd 应 extends RefCounted")
	var max_check := 0
	check(Ensemble.sample(-1, 0, 0.5) is Dictionary and Ensemble.sample(1, 9, 0.5) is Dictionary, "越界 which/i 应安全回退")

	# ---- 1. 三段通用密集采样：接口、约束、首尾、循环 ----
	for w in 3:
		var dur: float = DURATIONS[w]
		var steps := int(round(dur / 0.02))
		var faces := [{}, {}, {}, {}, {}]
		var first_sleep := [999.0, 999.0, 999.0, 999.0, 999.0]
		var last_sleep := [-1.0, -1.0, -1.0, -1.0, -1.0]
		var max_foot := [0.0, 0.0, 0.0, 0.0, 0.0]
		var max_head_y := 0.0
		var min_head_y := 999.0
		var min_foot_o := 999.0
		var max_arm_rel := 0.0
		var min_arm_rel := 999.0
		var max_head_off := 0.0
		for k in steps + 1:
			var t: float = minf(float(k) * 0.02, dur)
			for i in 5:
				var where := "[%s]%s t=%.2f" % [NAMES[w], HEROES[i], t]
				var r: Variant = Ensemble.sample(w, i, t)
				check(r is Dictionary, where + " 返回应为 Dictionary")
				if not (r is Dictionary):
					continue
				var rd: Dictionary = r
				check(rd.has("pose") and rd.has("face") and rd.has("yaw") and rd.size() == 3, where + " 键应恰为 pose/face/yaw")
				check(rd["pose"] is Dictionary and rd["face"] is String and (rd["yaw"] is float or rd["yaw"] is int), where + " 返回类型不符")
				var pose: Dictionary = rd["pose"]
				var cel: String = rd["face"]
				var yaw: float = float(rd["yaw"])
				check(is_finite(yaw) and absf(yaw) <= 0.35, where + " yaw=%.3f 异常" % yaw)
				check(cel in Gestures.FACES, where + " 表情 %s 不在 gestures.gd FACES" % cel)
				if not faces[i].has(cel):
					faces[i][cel] = t
				if cel == "sleep":
					first_sleep[i] = minf(first_sleep[i], t)
					last_sleep[i] = maxf(last_sleep[i], t)
				for key in (YESBI_KEYS if i == 4 else MAIN_KEYS):
					check(pose.has(key) and pose[key] is Transform3D, where + " 缺少关节 " + key)
					if pose.has(key) and pose[key] is Transform3D:
						var tr: Transform3D = pose[key]
						check(finite_xf(tr), where + " 关节 %s 非有限" % key)
				var head: Transform3D = pose["head"]
				var hh := Vector2(head.origin.x, head.origin.z).length()
				max_head_off = maxf(max_head_off, hh)
				check(hh <= 9.0 + EPS, where + " 头部横移 %.2f 超过 9" % hh)
				max_head_y = maxf(max_head_y, head.origin.y)
				min_head_y = minf(min_head_y, head.origin.y)
				check(head.origin.y <= 38.0 + EPS, where + " 头部抬升 %.2f 超过 38" % head.origin.y)
				for fkey in ["left_foot", "right_foot"]:
					var ft: Transform3D = pose[fkey]
					min_foot_o = minf(min_foot_o, ft.origin.y)
					max_foot[i] = maxf(max_foot[i], ft.origin.y)
					check(ft.origin.y >= -EPS, where + " %s origin.y=%.4f 穿地" % [fkey, ft.origin.y])
					check(absf(ft.origin.x) <= EPS and absf(ft.origin.z) <= EPS, where + " %s 有横向位移" % fkey)
				if i < 4:
					var body: Transform3D = pose["body"]
					var tail: Transform3D = pose["tail"]
					check(absf(body.origin.x) <= EPS and absf(body.origin.z) <= EPS, where + " 躯干横向位移")
					check(absf(tail.origin.x) <= EPS and absf(tail.origin.z) <= EPS, where + " 尾巴横向位移")
					# 头随身体：头与躯干的垂直差只由压缩/拉伸产生，不另起一段抬升
					var dy: float = head.origin.y - body.origin.y
					check(dy <= 0.01 + EPS and dy >= -4.2 - EPS, where + " 头与躯干脱节 dy=%.2f" % dy)
					for hkey in ["left_hand", "right_hand"]:
						var hd: Transform3D = pose[hkey]
						var rel: float = hd.origin.y - body.origin.y
						max_arm_rel = maxf(max_arm_rel, rel)
						min_arm_rel = minf(min_arm_rel, rel)
						check(rel >= -EPS and rel <= ARM_MAX + 0.001, where + " %s 相对躯干抬高 %.3f 超出 [0,%.1f]" % [hkey, rel, ARM_MAX])
						check(absf(hd.origin.x) <= 8.0 + EPS and hd.origin.z >= -6.0 - EPS and hd.origin.z <= 12.0 + 0.001, where + " %s 离身体太远 x=%.2f z=%.2f" % [hkey, hd.origin.x, hd.origin.z])
				else:
					for hkey in ["left_hand", "right_hand"]:
						var hd: Transform3D = pose[hkey]
						var rel: float = hd.origin.y
						max_arm_rel = maxf(max_arm_rel, rel)
						min_arm_rel = minf(min_arm_rel, rel)
						check(rel >= -EPS and rel <= ARM_MAX + 0.001, where + " Yesbi %s 相对根抬高 %.3f 超出 [0,%.1f]" % [hkey, rel, ARM_MAX])
						check(absf(hd.origin.x) <= 8.0 + EPS and hd.origin.z >= -6.0 - EPS and hd.origin.z <= 16.0 + EPS, where + " Yesbi %s 偏移过大 x=%.2f z=%.2f" % [hkey, hd.origin.x, hd.origin.z])
		# 首尾静止、循环、倒拖
		for i in 5:
			for spec in [[0.0, "0"], [dur, "D"], [-dur, "-D"], [dur * 2.0, "2D"]]:
				var tt: float = spec[0]
				var r: Dictionary = Ensemble.sample(w, i, tt)
				check(idle_pose(r["pose"], i), "[%s]%s t=%s 应为待机零位" % [NAMES[w], HEROES[i], spec[1]])
				check(r["face"] == "smile", "[%s]%s t=%s 应为 smile" % [NAMES[w], HEROES[i], spec[1]])
				check(absf(float(r["yaw"])) <= EPS, "[%s]%s t=%s yaw 应为 0" % [NAMES[w], HEROES[i], spec[1]])
			for edge in [0.0005, dur - 0.0005]:
				var r: Dictionary = Ensemble.sample(w, i, float(edge))
				check(near_idle(r["pose"], i, 2e-3), "[%s]%s t=%.4f 靠近首尾仍有位移" % [NAMES[w], HEROES[i], edge])
			var wa: Dictionary = Ensemble.sample(w, i, dur * 2.0 + 0.5)
			var wb: Dictionary = Ensemble.sample(w, i, 0.5)
			check(wa["pose"] == wb["pose"] and wa["face"] == wb["face"] and wa["yaw"] == wb["yaw"], "[%s]%s 循环取模不一致" % [NAMES[w], HEROES[i]])
			# 倒拖：从结尾往回取模与正向对应时刻一致
			var back_a: Dictionary = Ensemble.sample(w, i, dur - 0.7)
			var back_b: Dictionary = Ensemble.sample(w, i, -0.7)
			check(back_a["pose"] == back_b["pose"] and back_a["yaw"] == back_b["yaw"], "[%s]%s 负时间倒拖不一致" % [NAMES[w], HEROES[i]])
			check(faces[i].size() >= (5 if w == 0 else 3), "[%s]%s 表情变化太少 %s" % [NAMES[w], HEROES[i], str(faces[i].keys())])
			check(faces[i].has("smile"), "[%s]%s 缺少首尾 smile" % [NAMES[w], HEROES[i]])
		max_check = maxf(max_check, max_head_y)
		print("[%s] static: head_off<=%.2f headY=[%.2f,%.2f] footY>=%.4f arm=%.2f..%.2f" % [NAMES[w], max_head_off, min_head_y, max_head_y, min_foot_o, min_arm_rel, max_arm_rel])
		match w:
			0:
				_check_sleep(first_sleep, last_sleep)
			1:
				_check_steps(max_foot)
			2:
				_check_photo()

	# ---- 4. 真实模型 animate 接入：有限性、脚底、手部贴身 ----
	var models: Array = []
	for i in 5:
		var m
		if i == 4:
			m = Carrot.new()
		else:
			m = Rabbit.new()
			m.set("hero", HEROES[i])
		m.name = HEROES[i] + "_ensemble_check"
		root.add_child(m)
		models.append(m)
	await process_frame
	var min_foot_bottom := 999.0
	var min_mesh_y := 999.0
	var min_hand_step := 999.0
	var max_hand_step := -999.0
	var min_yesbi_rel := 999.0
	var max_yesbi_rel := -999.0
	var max_hand_dist := 0.0
	var max_hand_info := ""
	var probe := {
		0: [0.0, 0.9, 2.0, 3.0, 3.52, 3.66, 3.86, 4.12, 4.5, 4.7, 5.1, 6.4],
		1: [0.0, 0.62, 0.82, 1.2, 2.0, 3.0, 4.0, 4.85, 5.2, 5.6],
		2: [0.0, 0.66, 1.26, 1.76, 2.15, 2.65, 2.84, 3.1, 3.65, 4.2, 4.9, 5.5, 6.0],
	}
	for w in 3:
		var dur: float = DURATIONS[w]
		var n := int(round(dur / 0.04))
		for k in n + 1:
			var t: float = minf(float(k) * 0.04, dur)
			for i in 5:
				var m = models[i]
				var r: Dictionary = Ensemble.sample(w, i, t)
				m.animate(r["pose"], r["face"], t, false)
				for part_name in m.parts:
					var part: Node3D = m.parts[part_name]
					check(finite_xf(part.transform), "[%s]%s 实机 t=%.2f 关节 %s 异常" % [NAMES[w], HEROES[i], t, part_name])
				for fkey in ["left_foot", "right_foot"]:
					var joint: Node3D = m.parts[fkey]
					var radius: Vector3 = Vector3(8.6, 12.0, 9.0) if i == 4 else Vector3(16.0, 10.0, 15.0)
					var b: Basis = joint.basis
					var support := sqrt(pow(radius.x * b.x.y, 2.0) + pow(radius.y * b.y.y, 2.0) + pow(radius.z * b.z.y, 2.0))
					var bottom: float = joint.position.y - support
					min_foot_bottom = minf(min_foot_bottom, bottom)
					check(bottom >= -0.05, "[%s]%s 实机 t=%.2f %s 穿地 %.3f" % [NAMES[w], HEROES[i], t, fkey, bottom])
				if i < 4:
					var body: Node3D = m.parts["body"]
					for hkey in ["left_hand", "right_hand"]:
						var hand: Node3D = m.parts[hkey]
						var step_y: float = hand.position.y - body.position.y
						min_hand_step = minf(min_hand_step, step_y)
						if step_y > max_hand_step:
							max_hand_step = step_y
							max_hand_info = "%s %s t=%.2f handY=%.4f bodyY=%.4f pose_rel=%.4f" % [NAMES[w], HEROES[i] + " " + hkey, t, hand.position.y, body.position.y, arm_rel(r["pose"], i, hkey)]
						check(step_y >= 3.0 - 0.02 and step_y <= 14.0 + 0.02, "[%s]%s 实机 t=%.2f %s 相对躯干 %.2f 超出 14" % [NAMES[w], HEROES[i], t, hkey, step_y])
						var d: float = (hand.position - body.position).length()
						max_hand_dist = maxf(max_hand_dist, d)
						check(d <= 84.0, "[%s]%s 实机 t=%.2f %s 距躯干 %.1f 过远" % [NAMES[w], HEROES[i], t, hkey, d])
				else:
					for hkey in ["left_hand", "right_hand"]:
						var hand: Node3D = m.parts[hkey]
						var rel: float = hand.position.y + 24.0
						min_yesbi_rel = minf(min_yesbi_rel, rel)
						max_yesbi_rel = maxf(max_yesbi_rel, rel)
						check(rel >= -0.02 and rel <= ARM_MAX + 0.03, "[%s]Yesbi 实机 t=%.2f %s 相对根偏移 %.2f 超限" % [NAMES[w], t, hkey, rel])
						var d: float = Vector3(hand.position.x, hand.position.y, hand.position.z).length()
						max_hand_dist = maxf(max_hand_dist, d)
						check(d <= 75.0, "[%s]Yesbi 实机 t=%.2f %s 距根 %.1f 过远" % [NAMES[w], t, hkey, d])
		# 完整网格顶点最低点（关键帧，不穿地）
		for i in 5:
			var m = models[i]
			for tt in probe[w]:
				var r: Dictionary = Ensemble.sample(w, i, float(tt))
				m.animate(r["pose"], r["face"], float(tt), false)
				var low: float = lowest_mesh_y(m)
				min_mesh_y = minf(min_mesh_y, low)
				check(low >= -0.05, "[%s]%s 实机顶点最低 y=%.3f (t=%.2f) 穿地" % [NAMES[w], HEROES[i], low, tt])
	print("Ensemble live: minFootBottom=%.4f minMeshY=%.4f handRelBody=[%.3f,%.3f] yesbiHandRel=[%.2f,%.2f] maxHandDist=%.1f maxAt={%s}" % [min_foot_bottom, min_mesh_y, min_hand_step, max_hand_step, min_yesbi_rel, max_yesbi_rel, max_hand_dist, max_hand_info])
	for m in models:
		m.free()
	print("Ensemble check: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

# ---------- 0 瞌睡传染的节奏核验 ----------
func _check_sleep(first_sleep: Array, last_sleep: Array) -> void:
	# Bibi 最先犯困，接着两侧（Bobo、Banban）与 Nobi，最后 Yesbi；Yesbi 最先醒并跳起
	check(first_sleep[2] < first_sleep[1] and first_sleep[2] < first_sleep[3], "Bibi 应先于两侧犯困 %s" % str(first_sleep))
	check(first_sleep[1] < first_sleep[0] and first_sleep[3] < first_sleep[0], "两侧应先于 Nobi 犯困 %s" % str(first_sleep))
	check(first_sleep[0] < first_sleep[4], "Yesbi 应最后犯困 %s" % str(first_sleep))
	check(last_sleep[4] < last_sleep[2] and last_sleep[4] < last_sleep[1] and last_sleep[4] < last_sleep[0], "Yesbi 应最先醒来 %s" % str(last_sleep))
	# 歪头与呼吸压缩：完整犯困时各自明显
	for spec in [[2, 2.0, 0.15], [1, 2.4, 0.1], [3, 2.7, 0.1], [0, 3.2, 0.1], [4, 3.2, 0.1]]:
		var i: int = spec[0]
		var t: float = spec[1]
		var r: Dictionary = Ensemble.sample(0, i, t)
		var pose: Dictionary = r["pose"]
		var abs_tilt: float = absf(head_roll(pose))
		check(r["face"] == "sleep", "%s t=%.2f 犯困时应为 sleep 表情（实际 %s）" % [HEROES[i], t, r["face"]])
		check(abs_tilt > float(spec[2]), "%s t=%.2f 歪头不足 %.2f" % [HEROES[i], t, abs_tilt])
		var b: Basis = (pose["head"] as Transform3D).basis
		check(atan2(-b.z.y, b.y.y) > 0.10, "%s t=%.2f 低头打盹不足" % [HEROES[i], t])
		var low: float = (pose["head"] as Transform3D).origin.y
		check(low < -1.0, "%s t=%.2f 犯困压缩不足 %.2f" % [HEROES[i], t, low])
	# Yesbi 惊醒大跳，随后四只被惊起
	var y_peak := 0.0
	var y_peak_t := -1.0
	for k in 80:
		var t: float = 3.34 + float(k) * 0.01
		var p: Dictionary = Ensemble.sample(0, 4, t)["pose"]
		var hy: float = (p["head"] as Transform3D).origin.y
		if hy > y_peak:
			y_peak = hy
			y_peak_t = t
	check(y_peak > 12.0 and y_peak_t > 3.55 and y_peak_t < 3.80, "Yesbi 惊醒大跳不足（%.2f @ %.2f）" % [y_peak, y_peak_t])
	var jolt_peaks := [0.0, 0.0, 0.0, 0.0]
	var jolt_t := [-1.0, -1.0, -1.0, -1.0]
	for k in 140:
		var t: float = 3.70 + float(k) * 0.005
		for i in 4:
			var p: Dictionary = Ensemble.sample(0, i, t)["pose"]
			var hy: float = (p["head"] as Transform3D).origin.y
			if t <= 4.40 and hy > jolt_peaks[i]:
				jolt_peaks[i] = hy
				jolt_t[i] = t
	for i in 4:
		check(jolt_peaks[i] > 3.0, "%s 被惊醒的小跳不足 %.2f" % [HEROES[i], jolt_peaks[i]])
		check(jolt_t[i] > y_peak_t + 0.08, "%s 应在 Yesbi 起跳后才被惊起" % HEROES[i])
	check(jolt_t[2] < jolt_t[1] and jolt_t[1] < jolt_t[3] and jolt_t[3] < jolt_t[0], "惊醒先后应从近处 Bibi 扩到两侧与 Nobi %s" % str(jolt_t))
	# 全员松一口气的小跳
	for i in 5:
		var p: Dictionary = Ensemble.sample(0, i, 4.70)["pose"]
		check(foot_rise(p) > 3.0, "%s 在 t=4.70 应随全员小跳离地" % HEROES[i])

# ---------- 1 左右踏步的节拍、换脚、镜像、定格 ----------
func _check_steps(max_foot: Array) -> void:
	# t=0.62 与 0.82 分别是四分之一拍的两侧极值
	for spec in [[0.62, 1.0], [0.82, -1.0]]:
		var t: float = spec[0]
		var sgn: float = spec[1]
		for i in [0, 1, 3, 4]:
			var p: Dictionary = Ensemble.sample(1, i, t)["pose"]
			var diff: float = _foot_diff(p)
			var group_sign: float = [-1.0, -1.0, 0.0, 1.0, 1.0][i]
			check(diff * group_sign * sgn > 5.0, "%s t=%.2f 换脚方向/幅度不符 diff=%.2f" % [HEROES[i], t, diff])
			check(foot_rise(p) > 5.0, "%s t=%.2f 应抬起一只脚" % [HEROES[i], t])
		var pb: Dictionary = Ensemble.sample(1, 2, t)["pose"]
		check(foot_rise(pb) > 3.0 and foot_rise(pb) < 9.5, "Bibi 中间位换步幅度应较小 %.2f" % foot_rise(pb))
	# 分组镜像：Nobi/Bobo 同侧，Banban/Yesbi 反侧
	for t in [0.62, 0.82, 1.02, 1.22]:
		var dn: float = _foot_diff(Ensemble.sample(1, 0, t)["pose"])
		var db: float = _foot_diff(Ensemble.sample(1, 1, t)["pose"])
		var dban: float = _foot_diff(Ensemble.sample(1, 3, t)["pose"])
		var dy: float = _foot_diff(Ensemble.sample(1, 4, t)["pose"])
		check(absf(dn - db) < 1e-4, "Nobi/Bobo 应镜像同步 t=%.2f" % t)
		check(dban * dn <= 0.0001 and dy * dn <= 0.0001, "Banban/Yesbi 应与左侧反相 t=%.2f" % t)
	# 拍子：每 0.4 秒一压，0.52 起拍
	for k in 3:
		var base: float = 0.52 + float(k) * 0.4
		var down: Dictionary = Ensemble.sample(1, 0, base + 0.2)["pose"]
		var up: Dictionary = Ensemble.sample(1, 0, base)["pose"]
		check((down["body"] as Transform3D).origin.y < -2.5, "Nobi 第 %d 拍下压不足 %.2f" % [k, (down["body"] as Transform3D).origin.y])
		check((up["body"] as Transform3D).origin.y > -0.4, "Nobi 第 %d 拍拍点未回正" % k)
	# 最后定格：4.62~5.06 保持同一定格姿势，且与待机不同
	for i in 5:
		var pa: Dictionary = Ensemble.sample(1, i, 4.68)["pose"]
		var pb: Dictionary = Ensemble.sample(1, i, 5.00)["pose"]
		for key in (YESBI_KEYS if i == 4 else MAIN_KEYS):
			check((pa[key] as Transform3D).is_equal_approx(pb[key]), "%s 定格期间应保持不动 %s" % [HEROES[i], key])
		var top := maxf(arm_rel(pa, i, "left_hand"), arm_rel(pa, i, "right_hand"))
		check(top > 5.0, "%s 定格抬手不足 %.2f" % [HEROES[i], top])
		var face_a: String = Ensemble.sample(1, i, 4.85)["face"]
		check(face_a != "smile", "%s 定格时应保持欢呼表情" % HEROES[i])
		var pe: Dictionary = Ensemble.sample(1, i, 5.45)["pose"]
		check(near_idle(pe, i, 1e-3), "%s 定格后应松开回待机" % HEROES[i])
	# 节拍全程四拍换脚都发生
	for i in [0, 3]:
		var left_max := 0.0
		var right_max := 0.0
		for k in 200:
			var t: float = float(k) * 0.022
			var p: Dictionary = Ensemble.sample(1, i, t)["pose"]
			left_max = maxf(left_max, (p["left_foot"] as Transform3D).origin.y)
			right_max = maxf(right_max, (p["right_foot"] as Transform3D).origin.y)
		check(left_max > 5.0 and right_max > 5.0, "%s 应左右脚都抬起过" % HEROES[i])

func _foot_diff(pose: Dictionary) -> float:
	return (pose["left_foot"] as Transform3D).origin.y - (pose["right_foot"] as Transform3D).origin.y

# ---------- 2 合影倒数的互看、倒数、不同姿势与迟到补拍 ----------
func _check_photo() -> void:
	# 互看提醒：左往右提醒，右往左提醒，逐对呼应
	var pairs := [[0, 0.66, 1, 0.66], [1, 1.26, 2, 1.26], [2, 1.76, 3, 1.76]]
	for pair in pairs:
		var a: Dictionary = Ensemble.sample(2, pair[0], pair[1])["pose"]
		var b: Dictionary = Ensemble.sample(2, pair[2], pair[3])["pose"]
		check(head_yaw(a) > 0.20, "%s 向右提醒的转头不足 %.2f (t=%.2f)" % [HEROES[pair[0]], head_yaw(a), pair[1]])
		check(head_yaw(b) < -0.20, "%s 向左回应的转头不足 %.2f (t=%.2f)" % [HEROES[pair[2]], head_yaw(b), pair[3]])
	# Banban 提醒 Yesbi，Yesbi 迟到张望后再补拍
	var ban: Dictionary = Ensemble.sample(2, 3, 2.15)["pose"]
	check(head_yaw(ban) > 0.25, "Banban 应向右提醒 Yesbi")
	var yes_spot: Dictionary = Ensemble.sample(2, 4, 2.65)["pose"]
	check(head_yaw(yes_spot) < -0.15, "Yesbi 迟到张望应向左看 Banban %.2f" % head_yaw(yes_spot))
	var yes_early: Dictionary = Ensemble.sample(2, 4, 0.66)
	check(yes_early["face"] == "shy", "Yesbi 迟到前应显 shy（实际 %s）" % yes_early["face"])
	var eb: Basis = (yes_early["pose"]["head"] as Transform3D).basis
	check(atan2(-eb.z.y, eb.y.y) > 0.08, "Yesbi 迟到前应低头张望")
	check((yes_early["pose"]["head"] as Transform3D).origin.x < -1.0, "Yesbi 迟到前应向旁挪开张望")
	# 倒数三拍：3.10 / 3.65 / 4.20，各自离地后落下
	for center in [3.10, 3.65, 4.20]:
		for i in 5:
			if center == 3.10 and i == 4:
				continue
			var p: Dictionary = Ensemble.sample(2, i, center)["pose"]
			check(foot_rise(p) > 1.5, "%s 在倒数拍 %.2f 应小跳离地 %.2f" % [HEROES[i], center, foot_rise(p)])
	for gap in [[3.40, [0, 1, 2, 3]], [3.94, [0, 1, 2, 3, 4]], [4.45, [0, 1, 2, 3, 4]]]:
		for i in gap[1]:
			var p: Dictionary = Ensemble.sample(2, i, gap[0])["pose"]
			check(foot_rise(p) < 0.1, "%s 在拍间 t=%.2f 应落稳 %.2f" % [HEROES[i], gap[0], foot_rise(p)])
	# Yesbi 迟到：别人已摆好姿势时他还在赶路，靠第一拍小跳入场
	for i in 4:
		var pm: Dictionary = Ensemble.sample(2, i, 2.95)["pose"]
		check(foot_rise(pm) < 0.1, "%s 摆拍时应站稳" % HEROES[i])
		check(maxf(arm_rel(pm, i, "left_hand"), arm_rel(pm, i, "right_hand")) > 4.5, "%s 在 t=2.95 应已抬手摆姿势" % HEROES[i])
	var pe: Dictionary = Ensemble.sample(2, 4, 2.95)["pose"]
	check(maxf(arm_rel(pe, 4, "left_hand"), arm_rel(pe, 4, "right_hand")) < 1.0, "Yesbi 在 t=2.95 应还没摆好姿势")
	check((Ensemble.sample(2, 4, 2.84)["pose"]["head"] as Transform3D).origin.y > 3.5, "Yesbi 迟到入场小跳不足")
	check((Ensemble.sample(2, 0, 2.84)["pose"]["head"] as Transform3D).origin.y < 1.5, "其他人 t=2.84 不应跟着跳")
	# 朝镜头各摆不同姿势并保持到闪光
	var sigs: Array = []
	var poses: Array = []
	for i in 5:
		var r: Dictionary = Ensemble.sample(2, i, 4.90)
		var p: Dictionary = r["pose"]
		var top := maxf(arm_rel(p, i, "left_hand"), arm_rel(p, i, "right_hand"))
		check(top > 5.0, "%s 合影时抬手造型不足 %.2f" % [HEROES[i], top])
		check(absf(head_roll(p)) > 0.04, "%s 合影时应歪头摆姿势" % HEROES[i])
		check(absf(head_yaw(p)) < 0.30, "%s 合影时头应基本朝镜头" % HEROES[i])
		var al: Transform3D = p["left_hand"]
		var ar: Transform3D = p["right_hand"]
		var body_y: float = 0.0 if i == 4 else (p["body"] as Transform3D).origin.y
		sigs.append([al.origin.x, al.origin.y - body_y, al.origin.z, ar.origin.x, ar.origin.y - body_y, ar.origin.z, head_roll(p), float(r["yaw"])])
		poses.append(p)
	for a in 5:
		for b in range(a + 1, 5):
			var sa: Array = sigs[a]
			var sb: Array = sigs[b]
			var total := 0.0
			for j in 8:
				total += absf(float(sa[j]) - float(sb[j]))
			check(total > 1.5, "%s 与 %s 的合影姿势过于相似 %.2f" % [HEROES[a], HEROES[b], total])
	# 闪光时保持、表情各异，Yesbi 抢镜 love
	check(Ensemble.sample(2, 4, 4.80)["face"] == "love", "Yesbi 补拍时表情应为 love")
	for i in 4:
		check(Ensemble.sample(2, i, 4.80)["face"] != "love", "%s 闪光表情不应与 Yesbi 相同" % HEROES[i])
		var held: Dictionary = Ensemble.sample(2, i, 4.80)["pose"]
		for key in ["left_hand", "right_hand", "head"]:
			check((held[key] as Transform3D).is_equal_approx((poses[i][key] as Transform3D)), "%s 合影造型在闪光时不应走样 %s" % [HEROES[i], key])

func _max(values: Array) -> float:
	var out: float = -INF
	for v in values:
		out = maxf(out, float(v))
	return out

func _min(values: Array) -> float:
	var out: float = INF
	for v in values:
		out = minf(out, float(v))
	return out

func lowest_mesh_y(model) -> float:
	var low := INF
	var nodes: Array = model.find_children("*", "MeshInstance3D", true, false)
	for node in nodes:
		var mi: MeshInstance3D = node
		if mi.mesh == null or not mi.visible:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != model:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var arrays: Array = []
		if mi.mesh is ArrayMesh:
			for s in mi.mesh.get_surface_count():
				arrays.append((mi.mesh as ArrayMesh).surface_get_arrays(s))
		else:
			arrays.append(mi.mesh.get_mesh_arrays())
		for arr in arrays:
			var verts: Variant = arr[Mesh.ARRAY_VERTEX]
			if verts == null:
				continue
			for v in verts:
				var y: float = xf.origin.y + xf.basis.x.y * v.x + xf.basis.y.y * v.y + xf.basis.z.y * v.z
				if y < low:
					low = y
	return low
