extends RefCounted
## 五人欢呼接力：固定 Nobi、Bobo、Bibi、Banban、Yesbi 从左到右，朝相机 +Z。
## 6.4 秒循环：依次转头相望、小幅挥爪起跳传递，Yesbi 收尾并带全员两连跳；首尾回到待机。
## sample(i,t) 返回 {pose, face, yaw}：pose 交给对应模型 animate(pose,face,t,false)，yaw 是相对正面的自身朝向。
## 所有位移都在角色局部原地完成，无横向漂移；手随躯干起跳，手臂相对躯干抬高不超过 10.8（含基位差实机不超过 14）。

const DURATION := 6.4
const HEROES := preload("res://nobi_study/friend_models.gd").HEROES
const PASS := [0.34, 0.92, 1.50, 2.08]
const ARM_MAX := 10.8

static func sample(i: int, t: float) -> Dictionary:
	var time := fposmod(t, DURATION)
	var idx := clampi(i, 0, 4)
	if idx == 0:
		return _nobi(time)
	if idx == 1:
		return _bobo(time)
	if idx == 2:
		return _bibi(time)
	if idx == 3:
		return _banban(time)
	return _yesbi(time)

# ---------- 共用曲线 ----------

static func _band(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))

static func _hop(t: float, launch: float, air: float, height: float) -> Dictionary:
	# 起跳前 0.24 秒蓄力下压，腾空抛物线抬升并拉伸，落地 0.24 秒回弹压缩。
	var lift := 0.0
	var squash := sin(PI * clampf((t - (launch - 0.24)) / 0.24, 0.0, 1.0))
	var stretch := 0.0
	var u := -1.0
	if t >= launch and t <= launch + air:
		u = (t - launch) / air
		lift = 4.0 * height * u * (1.0 - u)
		stretch = sin(PI * u)
	squash += sin(PI * clampf((t - (launch + air)) / 0.24, 0.0, 1.0))
	return {"lift": lift, "squash": squash, "stretch": stretch, "u": u}

static func _group(t: float, l1: float, a1: float, h1: float, l2: float, a2: float, h2: float) -> Dictionary:
	var g1 := _hop(t, l1, a1, h1)
	var g2 := _hop(t, l2, a2, h2)
	return {
		"lift": float(g1["lift"]) + float(g2["lift"]),
		"squash": float(g1["squash"]) + float(g2["squash"]),
		"stretch": float(g1["stretch"]) + float(g2["stretch"]),
	}

static func _pass(i: int, t: float) -> Dictionary:
	var p: float = PASS[i]
	var next := _band(t, p - 0.08, p + 0.10, p + 0.46, p + 0.70)
	var prev := 0.0
	if i > 0:
		prev = _band(t, p - 0.56, p - 0.38, p - 0.10, p + 0.06)
	return {
		"p": p,
		"next": next,
		"prev": prev,
		"wave": _band(t, p - 0.04, p + 0.14, p + 0.48, p + 0.72),
		"attentive": _band(t, p + 0.60, p + 0.90, 4.04, 4.24),
	}

static func _wave_arm(t: float, p: float, env: float, freq: float, x0: float, y0: float,
		xamp: float, yamp: float, z0: float) -> Vector3:
	var ph := freq * (t - p)
	return Vector3(x0 + xamp * sin(ph), y0 + yamp * cos(ph), z0 + 0.6 * yamp * sin(ph + 0.7)) * env

static func _cheer_arm(side: float, env: float, ph: float, wave: float, base_y: float) -> Vector3:
	return Vector3(side * (3.0 + 1.2 * wave * sin(ph + side)), base_y + 1.4 * wave * cos(ph), 5.5 + 1.0 * wave * sin(ph + 0.5)) * env

# ---------- 通用骨架 ----------

static func _rabbit_foot(pitch: float, lift: float, tuck: float, z: float) -> Transform3D:
	# animate 对脚 y 再乘 0.97；按椭球绕 X 旋转后的下半高补偿，保证脚底不低于地面。
	var ext := sqrt(pow(10.0 * cos(pitch), 2.0) + pow(15.0 * sin(pitch), 2.0))
	var y0 := maxf(0.0, lift + tuck) + (ext - 10.0)
	return Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0.0, y0 / 0.97, z))

static func _rabbit(rig: Dictionary) -> Dictionary:
	var lift: float = rig.get("lift", 0.0)
	var c: float = clampf(rig.get("squash", 0.0), 0.0, 1.5)
	var st: float = clampf(rig.get("stretch", 0.0), 0.0, 1.0)
	var body_basis := Basis(Vector3.BACK, rig.get("body_roll", 0.0)) * Basis(Vector3.RIGHT, rig.get("body_pitch", 0.0))
	body_basis = body_basis.scaled(Vector3(1.0 + 0.040 * c - 0.022 * st, 1.0 - 0.058 * c + 0.035 * st, 1.0 + 0.026 * c - 0.012 * st))
	var by: float = lift - 6.2 * c
	var body_off := Vector3(0.0, by, 0.0)
	var pose := {}
	pose.body = Transform3D(body_basis, body_off)
	var tail_rot := Basis(Vector3.UP, rig.get("tail_yaw", 0.0)) * Basis(Vector3.RIGHT, rig.get("tail_pitch", 0.0))
	pose.tail = Transform3D(tail_rot, Vector3(0.0, by, 0.0))
	var head_basis := Basis(Vector3.BACK, rig.get("head_roll", 0.0)) * Basis(Vector3.RIGHT, rig.get("head_pitch", 0.0)) * Basis(Vector3.UP, rig.get("head_yaw", 0.0))
	head_basis = head_basis.scaled(Vector3(1.0 + 0.02 * c - 0.012 * st, 1.0 - 0.03 * c + 0.018 * st, 1.0))
	var head_y: float = lift - 7.0 * c - 2.4 * st
	pose.head = Transform3D(head_basis, Vector3(clampf(rig.get("head_x", 0.0), -5.5, 5.5), head_y, clampf(rig.get("head_z", 0.0), -2.5, 2.5)))
	for key in ["left_hand", "right_hand"]:
		var a: Vector3 = rig.get(key, Vector3.ZERO)
		# 手随躯干整体起跳，手臂只做相对躯干的小幅动作。
		var off := Vector3(clampf(a.x, -8.0, 8.0), by + clampf(a.y, 0.0, ARM_MAX), clampf(a.z, -6.0, 12.0))
		pose[key] = Transform3D(Basis.IDENTITY, off)
	pose.left_foot = _rabbit_foot(rig.get("foot_l_pitch", 0.0), lift, rig.get("foot_l_tuck", 0.0), rig.get("foot_l_z", 0.0))
	pose.right_foot = _rabbit_foot(rig.get("foot_r_pitch", 0.0), lift, rig.get("foot_r_tuck", 0.0), rig.get("foot_r_z", 0.0))
	return pose

static func _yesbi_rig(rig: Dictionary) -> Dictionary:
	# Yesbi 的 head 就是胡萝卜根；手是根的子节点，只给相对根的小幅偏移，随根一起起跳。
	var lift: float = rig.get("lift", 0.0)
	var c: float = clampf(rig.get("squash", 0.0), 0.0, 1.5)
	var y: float = maxf(-6.4, lift - clampf(6.0 * c, 0.0, 6.4))
	var basis := Basis(Vector3.BACK, rig.get("roll", 0.0)) * Basis(Vector3.RIGHT, rig.get("pitch", 0.0)) * Basis(Vector3.UP, rig.get("yaw", 0.0))
	var pose := {}
	pose.head = Transform3D(basis, Vector3(clampf(rig.get("head_x", 0.0), -5.5, 5.5), y, clampf(rig.get("head_z", 0.0), -2.5, 2.5)))
	for key in ["left_hand", "right_hand"]:
		var a: Vector3 = rig.get(key, Vector3.ZERO)
		pose[key] = Transform3D(Basis.IDENTITY, Vector3(clampf(a.x, -8.0, 8.0), clampf(a.y, 0.0, ARM_MAX), clampf(a.z, -6.0, 16.0)))
	var fl: float = clampf((maxf(0.0, lift) + maxf(0.0, rig.get("foot_l_tuck", 0.0))) / 0.7, 0.0, 90.0)
	var fr: float = clampf((maxf(0.0, lift) + maxf(0.0, rig.get("foot_r_tuck", 0.0))) / 0.7, 0.0, 90.0)
	pose.left_foot = Transform3D(Basis.IDENTITY, Vector3(0.0, fl, 0.0))
	pose.right_foot = Transform3D(Basis.IDENTITY, Vector3(0.0, fr, 0.0))
	return pose

static func _air_foot(rig: Dictionary, st: float, side: float) -> void:
	# 主兔脚部：腾空时脚尖绷直、后跟微收。
	rig["foot_l_pitch"] = 0.10 * st
	rig["foot_r_pitch"] = 0.10 * st
	rig["foot_l_tuck"] = 2.0 * st + 0.8 * maxf(0.0, side) * st
	rig["foot_r_tuck"] = 2.0 * st + 0.8 * maxf(0.0, -side) * st

# ---------- 五位角色 ----------

static func _nobi(t: float) -> Dictionary:
	var c := _pass(0, t)
	var p: float = c["p"]
	var nx: float = c["next"]
	var w: float = c["wave"]
	var att: float = c["attentive"]
	var h := _hop(t, p + 0.18, 0.36, 25.0)
	var g := _group(t, 4.34, 0.44, 26.0, 5.10, 0.30, 15.0)
	var lift: float = float(h["lift"]) + float(g["lift"])
	var st: float = float(h["stretch"]) + float(g["stretch"])
	var cheer := _band(t, 4.20, 4.36, 5.56, 5.98)
	var cph := TAU * (t - 4.34) / 0.44
	var rig := {
		"lift": lift, "squash": float(h["squash"]) + float(g["squash"]), "stretch": st,
		"head_yaw": 0.46 * nx + 0.20 * att - 0.04 * cheer,
		"head_roll": -0.035 * nx + 0.05 * st + 0.03 * sin(cph) * cheer,
		"head_pitch": -0.05 * st + 0.02 * nx - 0.04 * cheer,
		"head_x": 2.6 * nx + 1.0 * att, "head_z": 1.0 * nx + 0.6 * att,
		"body_roll": 0.035 * nx + 0.04 * st + 0.03 * sin(cph) * cheer,
		"body_pitch": 0.035 * nx - 0.03 * st + 0.02 * cheer,
		"tail_yaw": 0.22 * st + 0.16 * sin(cph) * cheer,
		"left_hand": Vector3(2.0 * w, 3.0 * w, 2.5 * w) + _cheer_arm(-1.0, cheer, cph, 0.8, 9.4),
		"right_hand": _wave_arm(t, p, w, 11.5, 3.4, 8.0, 2.6, 2.2, 6.0) + _cheer_arm(1.0, cheer, cph, 0.8, 9.4),
	}
	_air_foot(rig, st, 0.0)
	return {"pose": _rabbit(rig), "face": _nobi_face(t), "yaw": 0.10 * nx + 0.05 * att + 0.04 * sin(cph) * cheer}

static func _bobo(t: float) -> Dictionary:
	var c := _pass(1, t)
	var p: float = c["p"]
	var nx: float = c["next"]
	var pv: float = c["prev"]
	var w: float = c["wave"]
	var att: float = c["attentive"]
	var h := _hop(t, p + 0.20, 0.34, 28.0)
	var r := _hop(t, p + 0.70, 0.18, 6.5)
	var g := _group(t, 4.36, 0.44, 29.0, 5.10, 0.30, 18.0)
	var lift: float = float(h["lift"]) + float(r["lift"]) + float(g["lift"])
	var st: float = float(h["stretch"]) + float(r["stretch"]) + float(g["stretch"])
	var cheer := _band(t, 4.20, 4.36, 5.56, 5.98)
	var cph := TAU * (t - 4.36) / 0.44
	var rig := {
		"lift": lift, "squash": float(h["squash"]) + float(r["squash"]) + float(g["squash"]), "stretch": st,
		"head_yaw": 0.50 * nx - 0.44 * pv + 0.22 * att - 0.05 * cheer,
		"head_roll": -0.04 * nx + 0.045 * pv + 0.06 * st + 0.04 * sin(cph) * cheer,
		"head_pitch": -0.06 * st + 0.025 * nx - 0.04 * cheer,
		"head_x": 2.8 * nx - 2.6 * pv + 1.2 * att, "head_z": 1.1 * nx + 0.8 * att,
		"body_roll": 0.045 * nx - 0.03 * pv + 0.05 * st + 0.04 * sin(cph + 0.4) * cheer + 0.03 * w * sin(14.0 * (t - p)),
		"body_pitch": 0.04 * nx - 0.035 * st + 0.025 * cheer,
		"tail_yaw": 0.26 * st + 0.20 * sin(cph) * cheer + 0.10 * w * sin(14.0 * (t - p)),
		"left_hand": Vector3(3.0 * w, 4.5 * w, 3.0 * w) + _cheer_arm(-1.0, cheer, cph + 0.3, 0.9, 9.5),
		"right_hand": _wave_arm(t, p, w, 14.0, 3.6, 8.4, 3.0, 2.4, 6.4) + _cheer_arm(1.0, cheer, cph + 0.3, 0.9, 9.5),
	}
	_air_foot(rig, st, 1.0)
	return {"pose": _rabbit(rig), "face": _bobo_face(t), "yaw": 0.12 * nx - 0.10 * pv + 0.05 * att + 0.05 * sin(cph) * cheer}

static func _bibi(t: float) -> Dictionary:
	var c := _pass(2, t)
	var p: float = c["p"]
	var nx: float = c["next"]
	var pv: float = c["prev"]
	var w: float = c["wave"]
	var att: float = c["attentive"]
	var h := _hop(t, p + 0.20, 0.30, 20.0)
	var g := _group(t, 4.32, 0.42, 22.0, 5.08, 0.30, 12.0)
	var lift: float = float(h["lift"]) + float(g["lift"])
	var st: float = float(h["stretch"]) + float(g["stretch"])
	var cheer := _band(t, 4.18, 4.34, 5.56, 5.98)
	var cph := TAU * (t - 4.32) / 0.42
	var rig := {
		"lift": lift, "squash": float(h["squash"]) + float(g["squash"]), "stretch": st,
		"head_yaw": 0.42 * nx - 0.36 * pv + 0.16 * att - 0.06 * cheer,
		"head_roll": 0.07 * nx - 0.05 * pv + 0.05 * st + 0.035 * sin(TAU * t / 1.2) * w + 0.04 * sin(cph) * cheer,
		"head_pitch": -0.04 * st + 0.03 * nx - 0.05 * cheer,
		"head_x": 2.2 * nx - 2.0 * pv + 0.8 * att, "head_z": 0.9 * nx + 0.5 * att,
		"body_roll": 0.03 * nx - 0.025 * pv + 0.03 * st + 0.025 * sin(cph) * cheer,
		"body_pitch": 0.03 * nx - 0.025 * st + 0.02 * cheer,
		"tail_yaw": 0.16 * st + 0.10 * sin(cph) * cheer,
		"left_hand": Vector3(5.0 * w, 5.0 * w, 6.0 * w) + _cheer_arm(-1.0, cheer, cph, 0.7, 8.4),
		"right_hand": _wave_arm(t, p, w, 10.5, 2.8, 7.0, 2.2, 1.8, 5.4) + _cheer_arm(1.0, cheer, cph, 0.7, 8.4),
	}
	_air_foot(rig, st, -1.0)
	return {"pose": _rabbit(rig), "face": _bibi_face(t), "yaw": 0.10 * nx - 0.08 * pv + 0.04 * att + 0.035 * sin(cph) * cheer}

static func _banban(t: float) -> Dictionary:
	var c := _pass(3, t)
	var p: float = c["p"]
	var nx: float = c["next"]
	var pv: float = c["prev"]
	var w: float = c["wave"]
	var att: float = c["attentive"]
	var h := _hop(t, p + 0.22, 0.36, 29.0)
	var r := _hop(t, p + 0.74, 0.16, 7.0)
	var g := _group(t, 4.35, 0.46, 30.0, 5.12, 0.30, 17.0)
	var lift: float = float(h["lift"]) + float(r["lift"]) + float(g["lift"])
	var st: float = float(h["stretch"]) + float(r["stretch"]) + float(g["stretch"])
	var cheer := _band(t, 4.21, 4.37, 5.56, 5.98)
	var cph := TAU * (t - 4.35) / 0.46
	var rig := {
		"lift": lift, "squash": float(h["squash"]) + float(r["squash"]) + float(g["squash"]), "stretch": st,
		"head_yaw": 0.52 * nx - 0.38 * pv + 0.22 * att - 0.05 * cheer,
		"head_roll": -0.045 * nx + 0.04 * pv + 0.05 * st + 0.04 * sin(cph + 0.5) * cheer,
		"head_pitch": -0.07 * st + 0.03 * nx - 0.05 * cheer,
		"head_x": 2.8 * nx - 2.2 * pv + 1.0 * att, "head_z": 1.0 * nx + 0.6 * att,
		"body_roll": 0.05 * nx - 0.03 * pv + 0.05 * st + 0.04 * sin(cph + 0.3) * cheer,
		"body_pitch": 0.045 * nx - 0.035 * st + 0.03 * cheer,
		"tail_yaw": 0.32 * (0.5 + 0.5 * sin(TAU * (t - p) / 0.36 + 0.6)) * st + 0.26 * sin(cph) * cheer + 0.14 * w * sin(13.0 * (t - p)),
		"tail_pitch": 0.06 * st,
		"left_hand": Vector3(5.5 * w, 1.5 * w, -2.0 * w) + _cheer_arm(-1.0, cheer, cph + 0.2, 0.9, 9.5),
		"right_hand": _wave_arm(t, p, w, 13.0, 4.0, 8.7, 2.8, 2.1, 6.2) + _cheer_arm(1.0, cheer, cph + 0.2, 0.9, 9.5),
	}
	_air_foot(rig, st, 1.0)
	return {"pose": _rabbit(rig), "face": _banban_face(t), "yaw": 0.14 * nx - 0.10 * pv + 0.06 * att + 0.05 * sin(cph) * cheer}

static func _yesbi(t: float) -> Dictionary:
	var recv := _band(t, 2.10, 2.30, 2.72, 2.94)
	var h1 := _hop(t, 2.94, 0.40, 34.0)
	var h2 := _hop(t, 3.60, 0.20, 8.5)
	var g := _group(t, 4.34, 0.40, 34.0, 5.08, 0.30, 20.0)
	var lift: float = float(h1["lift"]) + float(h2["lift"]) + float(g["lift"])
	var st: float = float(h1["stretch"]) + float(h2["stretch"]) + float(g["stretch"])
	var cheer := _band(t, 2.86, 2.98, 5.56, 5.98)
	var wig := _band(t, 3.78, 3.88, 4.04, 4.18)
	var shim := sin(TAU * (t - 3.80) / 0.30) * wig
	var gsw := sin(TAU * (t - 4.34) / 0.42) * _band(t, 4.34, 4.46, 5.42, 5.62)
	var impl := sin(TAU * (t - 2.90) / 0.30)
	# 只做相对胡萝卜根的手部动作；起跳抬升由 head/根关节带入，不在这里叠加。
	var raise: float = cheer * (8.0 + 1.6 * impl)
	var lx: float = -3.0 * recv - 3.2 * cheer + 1.6 * cheer * impl
	var rx: float = 3.0 * recv + 3.2 * cheer - 1.6 * cheer * impl
	var ly: float = 2.0 * recv + raise + cheer * cos(TAU * (t - 2.90) / 0.30)
	var ry: float = 2.0 * recv + raise - cheer * cos(TAU * (t - 2.90) / 0.30)
	var lz: float = 3.0 * recv + 6.5 * cheer + 1.4 * cheer * sin(TAU * t / 0.30 + 0.8)
	var rz: float = 3.0 * recv + 6.5 * cheer - 1.4 * cheer * sin(TAU * t / 0.30 + 0.8)
	var rig := {
		"lift": lift, "squash": float(h1["squash"]) + float(h2["squash"]) + float(g["squash"]),
		"yaw": -0.42 * recv + 0.20 * shim + 0.14 * gsw,
		"roll": -0.05 * recv + 0.07 * sin(TAU * (t - 2.90) / 0.34) * cheer + 0.06 * gsw,
		"pitch": -0.04 * st + 0.03 * recv,
		"head_x": -2.0 * recv, "head_z": -0.8 * recv,
		"left_hand": Vector3(lx, ly, lz), "right_hand": Vector3(rx, ry, rz),
		"foot_l_tuck": 1.8 * st + 0.8 * maxf(0.0, sin(TAU * (t - 2.94) / 0.30)) * st,
		"foot_r_tuck": 1.8 * st + 0.8 * maxf(0.0, -sin(TAU * (t - 2.94) / 0.30)) * st,
	}
	return {"pose": _yesbi_rig(rig), "face": _yesbi_face(t), "yaw": -0.16 * recv + 0.12 * shim + 0.10 * gsw}

# ---------- 表情（只用 gestures.gd 已有表情） ----------

static func _nobi_face(t: float) -> String:
	if t < 0.24 or t >= 6.02:
		return "smile"
	if t < 0.64:
		return "beam"
	if t < 0.94:
		return "laugh"
	if t < 1.62:
		return "smile"
	if t < 2.94:
		return "beam"
	if t < 3.50:
		return "wow"
	if t < 4.16:
		return "laugh"
	if t < 4.80:
		return "laugh"
	if t < 5.12:
		return "beam"
	if t < 5.48:
		return "laugh"
	return "beam"

static func _bobo_face(t: float) -> String:
	if t < 0.34 or t >= 6.04:
		return "smile"
	if t < 0.62:
		return "wow"
	if t < 1.06:
		return "beam"
	if t < 1.62:
		return "laugh"
	if t < 1.90:
		return "wink"
	if t < 2.44:
		return "smile"
	if t < 2.94:
		return "beam"
	if t < 3.50:
		return "wow"
	if t < 4.18:
		return "laugh"
	if t < 4.78:
		return "laugh"
	if t < 5.12:
		return "wink"
	if t < 5.46:
		return "laugh"
	return "beam"

static func _bibi_face(t: float) -> String:
	if t < 0.94 or t >= 6.02:
		return "smile"
	if t < 1.30:
		return "wow"
	if t < 1.66:
		return "beam"
	if t < 1.98:
		return "laugh"
	if t < 2.18:
		return "wink"
	if t < 2.80:
		return "shy"
	if t < 3.46:
		return "wow"
	if t < 4.14:
		return "beam"
	if t < 4.76:
		return "laugh"
	if t < 5.08:
		return "beam"
	if t < 5.42:
		return "laugh"
	if t < 5.70:
		return "shy"
	return "beam"

static func _banban_face(t: float) -> String:
	if t < 1.50 or t >= 6.02:
		return "smile"
	if t < 1.90:
		return "beam"
	if t < 2.26:
		return "beam"
	if t < 2.98:
		return "laugh"
	if t < 3.50:
		return "wow"
	if t < 4.16:
		return "laugh"
	if t < 4.78:
		return "laugh"
	if t < 5.10:
		return "wow"
	if t < 5.46:
		return "laugh"
	return "beam"

static func _yesbi_face(t: float) -> String:
	if t < 2.12 or t >= 6.02:
		return "smile"
	if t < 2.82:
		return "wow"
	if t < 3.34:
		return "laugh"
	if t < 3.62:
		return "wink"
	if t < 4.10:
		return "love"
	if t < 4.74:
		return "laugh"
	if t < 5.08:
		return "beam"
	if t < 5.40:
		return "laugh"
	if t < 5.72:
		return "wink"
	return "beam"
