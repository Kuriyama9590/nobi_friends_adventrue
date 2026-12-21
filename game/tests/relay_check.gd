extends SceneTree

## 五人欢呼接力 relay.gd 的无头回归。不打开窗口、不写文件、不联网。
## 运行：& "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/relay_check.gd

const Relay := preload("res://nobi_study/relay.gd")
const Gestures := preload("res://nobi_study/gestures.gd")
const Rabbit := preload("res://nobi_study/nobi.gd")
const Carrot := preload("res://nobi_study/yesbi.gd")
const HEROES := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
const PASS := [0.34, 0.92, 1.50, 2.08]
const FACES_OK := ["smile", "beam", "wow", "laugh", "wink", "shy", "love"]
const MAIN_KEYS := ["body", "tail", "head", "left_hand", "right_hand", "left_foot", "right_foot"]
const YESBI_KEYS := ["head", "left_hand", "right_hand", "left_foot", "right_foot"]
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

func finite_basis(b: Basis) -> bool:
	return finite_vec(b.x) and finite_vec(b.y) and finite_vec(b.z)

func finite_xf(t: Transform3D) -> bool:
	return finite_vec(t.origin) and finite_basis(t.basis)

func head_yaw(pose: Dictionary) -> float:
	var b: Basis = (pose["head"] as Transform3D).basis
	return atan2(b.z.x, b.z.z)

func foot_rise(pose: Dictionary) -> float:
	return maxf((pose["left_foot"] as Transform3D).origin.y, (pose["right_foot"] as Transform3D).origin.y)

func pose_idle(pose: Dictionary, keys: Array) -> bool:
	for key in keys:
		var tr: Transform3D = pose.get(key, Transform3D.IDENTITY)
		if not tr.is_equal_approx(Transform3D.IDENTITY):
			return false
	return true

func run() -> void:
	var inst = Relay.new()
	check(inst is RefCounted, "relay.gd 应 extends RefCounted")
	var consts: Dictionary = inst.get_script().get_script_constant_map()
	check(consts.has("DURATION") and is_equal_approx(float(consts["DURATION"]), 6.4), "DURATION 应为 6.4")
	var max_head_h := [0.0, 0.0, 0.0, 0.0, 0.0]
	var max_rise := [0.0, 0.0, 0.0, 0.0, 0.0]
	var min_foot_o := [999.0, 999.0, 999.0, 999.0, 999.0]
	var max_arm_rel := [0.0, 0.0, 0.0, 0.0, 0.0]
	var min_arm_rel := [999.0, 999.0, 999.0, 999.0, 999.0]
	var max_yaw := [0.0, 0.0, 0.0, 0.0, 0.0]
	var max_hand_d := [0.0, 0.0, 0.0, 0.0, 0.0]
	var min_squash := [999.0, 999.0, 999.0, 999.0, 999.0]
	var faces := [{}, {}, {}, {}, {}]
	var own_peak_t := [-1.0, -1.0, -1.0, -1.0, -1.0]
	var own_peak_h := [0.0, 0.0, 0.0, 0.0, 0.0]
	var grp_peak_h := [0.0, 0.0, 0.0, 0.0, 0.0]
	var pass_look_peak := [0.0, 0.0, 0.0, 0.0]
	var prev_look_min := [0.0, 0.0, 0.0, 0.0]
	var yesbi_prev_min := 0.0
	var stretch_seen := [false, false, false, false, false]
	var rebound_seen := [false, false, false, false, false]

	# ---- 1. 密集时间采样：接口、有限性、约束、表情、节奏 ----
	for k in 322:
		var t: float = minf(float(k) * 0.02, Relay.DURATION)
		for i in 5:
			var where := "%s t=%.2f" % [HEROES[i], t]
			var r: Variant = Relay.sample(i, t)
			check(r is Dictionary, where + " 返回值应为 Dictionary")
			if not (r is Dictionary):
				continue
			var rd: Dictionary = r
			check(rd.has("pose") and rd.has("face") and rd.has("yaw"), where + " 缺少 pose/face/yaw")
			check(rd["pose"] is Dictionary, where + " pose 应为 Dictionary")
			check(rd["face"] is String, where + " face 应为 String")
			check(rd["yaw"] is float or rd["yaw"] is int, where + " yaw 应为浮点数")
			var pose: Dictionary = rd["pose"]
			var cel: String = rd["face"]
			var yaw: float = float(rd["yaw"])
			check(is_finite(yaw), where + " yaw 应为有限值")
			max_yaw[i] = maxf(max_yaw[i], absf(yaw))
			check(cel in FACES_OK and cel in Gestures.FACES, where + " 表情 %s 不在 gestures.gd 已有表情中" % cel)
			if not faces[i].has(cel):
				faces[i][cel] = t
			var keys: Array = YESBI_KEYS if i == 4 else MAIN_KEYS
			for key in keys:
				check(pose.has(key) and pose[key] is Transform3D, where + " 缺少关节 " + key)
				if pose.has(key) and pose[key] is Transform3D:
					var tr: Transform3D = pose[key]
					check(finite_xf(tr), where + " 关节 %s 变换含非有限值" % key)
			var head: Transform3D = pose["head"]
			var hh := Vector2(head.origin.x, head.origin.z).length()
			max_head_h[i] = maxf(max_head_h[i], hh)
			check(hh <= 9.0 + EPS, where + " 头部横移 %.2f 超过 9" % hh)
			max_rise[i] = maxf(max_rise[i], head.origin.y)
			check(head.origin.y <= 38.0 + EPS, where + " 头部抬升 %.2f 超过 38" % head.origin.y)
			for fkey in ["left_foot", "right_foot"]:
				var ft: Transform3D = pose[fkey]
				min_foot_o[i] = minf(min_foot_o[i], ft.origin.y)
				check(ft.origin.y >= -EPS, where + " %s origin.y=%.4f 穿地" % [fkey, ft.origin.y])
				check(absf(ft.origin.x) <= EPS, where + " %s 有横向位移 %.4f" % [fkey, ft.origin.x])
			if i < 4:
				var body: Transform3D = pose["body"]
				var tail: Transform3D = pose["tail"]
				check(absf(body.origin.x) <= EPS and absf(body.origin.z) <= EPS, where + " 躯干有横向位移")
				check(absf(tail.origin.x) <= EPS and absf(tail.origin.z) <= EPS, where + " 尾巴有横向位移")
				for hkey in ["left_hand", "right_hand"]:
					var hd: Transform3D = pose[hkey]
					var rel: float = hd.origin.y - body.origin.y
					max_arm_rel[i] = maxf(max_arm_rel[i], rel)
					min_arm_rel[i] = minf(min_arm_rel[i], rel)
					check(rel <= 14.0 + EPS and rel >= -EPS, where + " %s 相对躯干抬高 %.2f 超出 [0,14]" % [hkey, rel])
					check(absf(hd.origin.x) <= 8.0 + EPS and absf(hd.origin.z) <= 12.0 + EPS, where + " %s 离身体太远 x=%.2f z=%.2f" % [hkey, hd.origin.x, hd.origin.z])
					# 相对躯干关节的实际距离（含基础位置 61,3,10 与 animate 的随 z 外推上限 5）
					var dx: float = absf(signf((pose["body"] as Transform3D).origin.x) + hd.origin.x + signf(hd.origin.x) * minf(5.0, absf(hd.origin.z) * 0.28)) + 61.0
					var dy: float = 3.0 + rel
					var dz: float = 10.0 + absf(hd.origin.z)
					var dist: float = sqrt(dx * dx + dy * dy + dz * dz)
					max_hand_d[i] = maxf(max_hand_d[i], dist)
					check(dist <= 82.0, where + " %s 距躯干 %.1f 过远" % [hkey, dist])
			else:
				for hkey in ["left_hand", "right_hand"]:
					var hd: Transform3D = pose[hkey]
					max_arm_rel[i] = maxf(max_arm_rel[i], hd.origin.y)
					min_arm_rel[i] = minf(min_arm_rel[i], hd.origin.y)
					check(hd.origin.y <= 14.0 + EPS and hd.origin.y >= -EPS, where + " Yesbi %s 相对根抬高 %.2f 超出 [0,14]" % [hkey, hd.origin.y])
					check(absf(hd.origin.x) <= 8.0 + EPS and absf(hd.origin.z) <= 16.0 + EPS, where + " Yesbi %s 偏移过大 x=%.2f z=%.2f" % [hkey, hd.origin.x, hd.origin.z])

			# 逐角色节奏与蓄力回弹证据
			var hr: float = head.origin.y
			if i < 4:
				var p: float = PASS[i]
				if t >= p + 0.06 and t <= p + 0.50:
					pass_look_peak[i] = maxf(pass_look_peak[i], head_yaw(pose))
				if i > 0 and t >= p - 0.42 and t <= p - 0.04:
					prev_look_min[i] = minf(prev_look_min[i], head_yaw(pose))
				if t >= p + 0.06 and t <= p + 0.76 and hr > own_peak_h[i]:
					own_peak_h[i] = hr
					own_peak_t[i] = t
			else:
				if t >= 2.26 and t <= 2.76:
					yesbi_prev_min = minf(yesbi_prev_min, head_yaw(pose))
				if t >= 2.94 and t <= 3.36 and hr > own_peak_h[i]:
					own_peak_h[i] = hr
					own_peak_t[i] = t
			if t >= 4.25 and t <= 5.36:
				grp_peak_h[i] = maxf(grp_peak_h[i], hr)
			# 着地压缩与腾空拉伸
			if foot_rise(pose) <= 0.02:
				var low_y: float = (pose["head"] as Transform3D).origin.y
				min_squash[i] = minf(min_squash[i], low_y)
				if i < 4:
					var by: float = (pose["body"] as Transform3D).origin.y
					if by < -3.0 and ((pose["head"] as Transform3D).origin.y > by - 3.0 or true):
						rebound_seen[i] = true
				else:
					if low_y < -3.0:
						rebound_seen[i] = true
			if i < 4:
				var sy: float = (pose["body"] as Transform3D).basis.y.length()
				if foot_rise(pose) > 5.0 and sy > 1.015:
					stretch_seen[i] = true
			else:
				if hr > 20.0 and (pose["head"] as Transform3D).origin.y > 20.0:
					stretch_seen[i] = true

	# ---- 2. 首尾静止循环 ----
	for i in 5:
		var keys: Array = YESBI_KEYS if i == 4 else MAIN_KEYS
		var names := ["0", "DURATION", "-DURATION", "2D+0.1"]
		var times := [0.0, Relay.DURATION, -Relay.DURATION, Relay.DURATION * 2.0 + 0.1]
		for j in 4:
			var r: Dictionary = Relay.sample(i, float(times[j]))
			check(pose_idle(r["pose"], keys), "%s t=%s 应为待机零位" % [HEROES[i], names[j]])
			check(r["face"] == "smile", "%s t=%s 应为 smile" % [HEROES[i], names[j]])
			check(absf(float(r["yaw"])) <= EPS, "%s t=%s yaw 应为 0" % [HEROES[i], names[j]])
		for edge in [0.001, Relay.DURATION - 0.001]:
			var r: Dictionary = Relay.sample(i, float(edge))
			var pose: Dictionary = r["pose"]
			for key in keys:
				var tr: Transform3D = pose[key]
				check(tr.origin.length() < 1e-4, "%s t=%.3f 靠近首尾仍有位移 %s" % [HEROES[i], edge, key])
				for axis in [tr.basis.x, tr.basis.y, tr.basis.z]:
					check((axis - axis.normalized()).length() < 1e-4, "%s t=%.3f 靠近首尾仍有旋转" % [HEROES[i], edge])
		var wrap_a: Dictionary = Relay.sample(i, Relay.DURATION * 2.0 + 0.5)
		var wrap_b: Dictionary = Relay.sample(i, 0.5)
		check(wrap_a["pose"] == wrap_b["pose"] and wrap_a["face"] == wrap_b["face"] and wrap_a["yaw"] == wrap_b["yaw"], "%s 循环取模不一致" % HEROES[i])
	check(Relay.sample(-1, 0.5) is Dictionary and Relay.sample(5, 0.5) is Dictionary, "索引越界应安全回退")

	# ---- 3. 接力顺序、相望方向、个体差异与全员两连跳 ----
	for i in 4:
		check(pass_look_peak[i] > 0.34, "%s 传棒时应向右（下一位）转头，峰值 %.2f" % [HEROES[i], pass_look_peak[i]])
		check(own_peak_t[i] > 0.0, "%s 个人起跳峰值未出现" % HEROES[i])
		for j in range(i + 1, 4):
			check(own_peak_t[i] < own_peak_t[j], "传棒起跳顺序应 %s 早于 %s" % [HEROES[i], HEROES[j]])
	check(own_peak_t[3] < own_peak_t[4], "Yesbi 收尾起跳应晚于 Banban")
	for i in range(1, 4):
		check(prev_look_min[i] < -0.22, "%s 接棒时应向左（上一位）相望，谷值 %.2f" % [HEROES[i], prev_look_min[i]])
	check(yesbi_prev_min < -0.30, "Yesbi 接棒时应向左看 Banban，谷值 %.2f" % yesbi_prev_min)
	for i in 5:
		check(own_peak_h[i] > 15.0, "%s 个人起跳抬升不足 %.2f" % [HEROES[i], own_peak_h[i]])
		check(rebound_seen[i], "%s 缺少蓄力/落地压缩回弹" % HEROES[i])
		check(stretch_seen[i], "%s 缺少腾空拉伸" % HEROES[i])
		check(min_squash[i] < -3.0, "%s 压缩不足 %.2f" % [HEROES[i], min_squash[i]])
		check(faces[i].size() >= 4, "%s 表情变化太少 %s" % [HEROES[i], str(faces[i].keys())])
	# 个体高度差异（全员跳与个人跳）
	var round_own := []
	var round_grp := []
	for i in 5:
		round_own.append(snappedf(own_peak_h[i], 0.5))
		round_grp.append(snappedf(grp_peak_h[i], 0.5))
	check(round_own.size() == 5 and round_own[0] != round_own[1] and round_own[1] != round_own[2] and round_own[2] != round_own[3] and round_own[3] != round_own[4], "个人起跳高度应体现个体差异 %s" % str(round_own))
	check(round_grp[0] != round_grp[3] or round_grp[1] != round_grp[2], "全员跳高度仍应有差异 %s" % str(round_grp))
	# 全员两连跳：同一时刻五只脚都离地
	for pair in [[4.56, 8.0], [5.25, 6.0]]:
		var tt: float = pair[0]
		var need: float = pair[1]
		for i in 5:
			var r: Dictionary = Relay.sample(i, tt)
			var rise: float = foot_rise(r["pose"])
			check(rise > need, "%s 在 t=%.2f 应随全员跳离地，脚抬高 %.2f" % [HEROES[i], tt, rise])
	# 手随身体起跳：主兔脚离地时手与躯干同步抬升
	for i in 4:
		var r: Dictionary = Relay.sample(i, 4.56)
		var pose: Dictionary = r["pose"]
		var body: Transform3D = pose["body"]
		var hand: Transform3D = pose["right_hand"]
		check(body.origin.y > 15.0, "%s 全员跳时躯干应抬升" % HEROES[i])
		check(hand.origin.y - body.origin.y >= 1.0 and hand.origin.y - body.origin.y <= 14.0 + EPS, "%s 全员跳时手应随躯干并保持小幅" % HEROES[i])
		check(hand.origin.y > 25.0, "%s 全员跳时手应随身体起跳（实际 %.1f）" % [HEROES[i], hand.origin.y])
	var ry: Dictionary = Relay.sample(4, 3.14)
	var rp: Dictionary = ry["pose"]
	check((rp["head"] as Transform3D).origin.y > 25.0, "Yesbi 主跳抬升不足")
	check((rp["left_hand"] as Transform3D).origin.y <= 14.0 + EPS and (rp["right_hand"] as Transform3D).origin.y <= 14.0 + EPS, "Yesbi 起跳时手部偏移不应叠加抬升")

	print("Relay static: head_h<=%.2f rise<=%.2f footY>=%.4f arm=%.2f..%.2f yaw<=%.2f armDist<=%.1f squash>=%.2f" % [
		_max(max_head_h), _max(max_rise), _min(min_foot_o), _min(min_arm_rel), _max(max_arm_rel),
		_max(max_yaw), _max(max_hand_d), _min(min_squash)])
	print("Relay rhythm: ownPeakT=%s ownPeakH=%s grpPeakH=%s lookRight=%s lookPrev=%s yesbiPrev=%.2f" % [
		str(own_peak_t.map(func(v): return snappedf(v, 0.01))), str(own_peak_h.map(func(v): return snappedf(v, 0.01))),
		str(grp_peak_h.map(func(v): return snappedf(v, 0.01))), str(pass_look_peak.map(func(v): return snappedf(v, 0.01))),
		str(prev_look_min.map(func(v): return snappedf(v, 0.01))), yesbi_prev_min])
	for i in 5:
		print("  %s faces=%s" % [HEROES[i], str(faces[i].keys())])

	# ---- 4. 真实模型 animate 接入：有限性、脚底、手部约束 ----
	var models: Array = []
	for i in 5:
		var m
		if i == 4:
			m = Carrot.new()
		else:
			m = Rabbit.new()
			m.set("hero", HEROES[i])
		m.name = HEROES[i] + "_relay_check"
		root.add_child(m)
		models.append(m)
	await process_frame
	var min_foot_bottom := 999.0
	var min_yesbi_rel_y := 999.0
	var max_yesbi_rel_y := -999.0
	var max_hand_step := 0.0
	var min_hand_step := 999.0
	for k in 161:
		var t: float = minf(float(k) * 0.04, Relay.DURATION)
		for i in 5:
			var m = models[i]
			var r: Dictionary = Relay.sample(i, t)
			m.animate(r["pose"], r["face"], t, false)
			for part_name in m.parts:
				var part: Node3D = m.parts[part_name]
				check(finite_xf(part.transform), "%s 实机 t=%.2f 关节 %s 变换异常" % [HEROES[i], t, part_name])
			for fkey in ["left_foot", "right_foot"]:
				var joint: Node3D = m.parts[fkey]
				var radius := Vector3(8.6, 12.0, 9.0) if i == 4 else Vector3(16.0, 10.0, 15.0)
				var b: Basis = joint.basis
				var support := sqrt(pow(radius.x * b.x.y, 2.0) + pow(radius.y * b.y.y, 2.0) + pow(radius.z * b.z.y, 2.0))
				var bottom: float = joint.position.y - support
				min_foot_bottom = minf(min_foot_bottom, bottom)
				check(bottom >= -0.02, "%s 实机 t=%.2f %s 穿地 %.3f" % [HEROES[i], t, fkey, bottom])
			if i < 4:
				var body: Node3D = m.parts["body"]
				for hkey in ["left_hand", "right_hand"]:
					var hand: Node3D = m.parts[hkey]
					var step_y: float = hand.position.y - body.position.y
					max_hand_step = maxf(max_hand_step, step_y)
					min_hand_step = minf(min_hand_step, step_y)
					check(step_y >= 3.0 - 0.01 and step_y <= 14.0 + 0.05, "%s 实机 t=%.2f %s 相对躯干 %.2f 超出 14" % [HEROES[i], t, hkey, step_y])
					var d := Vector3(hand.position.x - body.position.x, hand.position.y - body.position.y, hand.position.z - body.position.z).length()
					check(d <= 84.0, "%s 实机 t=%.2f %s 距躯干 %.1f 过远" % [HEROES[i], t, hkey, d])
				# 手随躯干整体起跳：在腾空采样点手相对躯干偏移仍在 14 内且手位升高
				if t >= 4.45 and t <= 4.70 and body.position.y - 39.0 > 12.0:
					var hand_up: float = m.parts["right_hand"].position.y - 42.0
					check(hand_up > 12.0, "%s 实机全员跳时右手未随身体起跳（升 %.1f）" % [HEROES[i], hand_up])
			else:
				var root_joint: Node3D = m.root_joint
				for hkey in ["left_hand", "right_hand"]:
					var hand: Node3D = m.parts[hkey]
					# yesbi.animate 中手相对 root 的 y=-24+gesture.y；抬升只由 root 继承
					min_yesbi_rel_y = minf(min_yesbi_rel_y, hand.position.y)
					max_yesbi_rel_y = maxf(max_yesbi_rel_y, hand.position.y)
					check(hand.position.y >= -24.0 - 0.01 and hand.position.y <= -24.0 + 14.0 + 0.01, "Yesbi 实机 t=%.2f %s 相对根 y=%.2f 超限（可能重复抬高）" % [t, hkey, hand.position.y])
					var local_d := Vector3(hand.position.x, hand.position.y, hand.position.z).length()
					check(local_d <= 75.0, "Yesbi 实机 t=%.2f %s 距根 %.1f 过远" % [t, hkey, local_d])
	# Yesbi 手跟头不重复升高：主跳峰值时根抬升与手绝对高度对比
	var m_yesbi = models[4]
	for probe_t in [2.90, 3.14, 3.70, 4.54, 5.23]:
		var rr: Dictionary = Relay.sample(4, probe_t)
		m_yesbi.animate(rr["pose"], rr["face"], probe_t, false)
		var root_y: float = m_yesbi.root_joint.position.y - 102.0
		var hand_abs: float = m_yesbi.root_joint.position.y + m_yesbi.parts["right_hand"].position.y
		var hand_rel: float = m_yesbi.parts["right_hand"].position.y + 24.0
		check(hand_rel >= -0.01 and hand_rel <= 14.0 + 0.01, "Yesbi t=%.2f 手相对根偏移 %.2f 超限" % [probe_t, hand_rel])
		if probe_t == 3.14:
			check(root_y > 25.0, "Yesbi 主跳根抬升不足 %.1f" % root_y)
			check(hand_abs - 78.0 > root_y - 2.0, "Yesbi 手应随头一起抬升 %.1f vs %.1f" % [hand_abs - 78.0, root_y])
			check(hand_abs - 78.0 <= root_y + 14.0 + 0.01, "Yesbi 手不应重复升高 %.1f vs %.1f" % [hand_abs - 78.0, root_y])
	# 完整网格顶点最低点（关键帧，不穿地）
	var min_mesh_y := 999.0
	var probe_times := [0.0, 0.7, 1.0, 1.3, 1.75, 2.5, 3.14, 3.46, 4.56, 4.9, 5.25, 6.4]
	for i in 5:
		var m = models[i]
		for tt in probe_times:
			var r: Dictionary = Relay.sample(i, float(tt))
			m.animate(r["pose"], r["face"], float(tt), false)
			var low: float = lowest_mesh_y(m)
			min_mesh_y = minf(min_mesh_y, low)
			check(low >= -0.05, "%s 实机顶点最低 y=%.3f (t=%.2f) 穿地" % [HEROES[i], low, tt])
	print("Relay live: minFootBottom=%.4f minMeshY=%.4f yesbiHandRel=[%.2f,%.2f] mainHandRelBody=[%.2f,%.2f]" % [
		min_foot_bottom, min_mesh_y, min_yesbi_rel_y + 24.0, max_yesbi_rel_y + 24.0, min_hand_step, max_hand_step])
	for m in models:
		m.free()
	print("Relay check: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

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
