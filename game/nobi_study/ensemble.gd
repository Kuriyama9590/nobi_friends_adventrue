extends RefCounted
## 五人排练场三段正式动作，复用 relay.gd 的骨架与起跳曲线。
## sample(which,i,t) -> {pose,face,yaw}，pose 交给对应模型 animate(pose,face,t,false)；yaw 为角色相对正面朝向。
## which: 0 瞌睡传染 6.4s / 1 左右踏步 5.6s / 2 合影倒数 6.0s。三段均原地完成，首尾待机为零位。

const Relay := preload("res://nobi_study/relay.gd")
const DURATIONS := [6.4, 5.6, 6.0]
const NAMES := ["瞌睡传染", "左右踏步", "合影倒数"]
const FACES_OK := ["smile", "beam", "wow", "laugh", "wink", "shy", "love", "sleep"]
const ARM_MAX := 10.5

static func sample(which: int, i: int, t: float) -> Dictionary:
	var w := clampi(which, 0, 2)
	var time := fposmod(t, float(DURATIONS[w]))
	var idx := clampi(i, 0, 4)
	if w == 0:
		return _sleep(time, idx)
	if w == 1:
		return _steps(time, idx)
	return _photo(time, idx)

static func _band(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))

static func _pulse(t: float, c: float, w: float) -> float:
	var x := clampf((t - c) / w, -1.0, 1.0)
	return 0.5 * (1.0 + cos(PI * x))

static func _arm(a: Vector3, zmax: float) -> Vector3:
	# 手贴身：只保留相对躯干/根的小幅偏移，实机含基位差与收拢后不超过 14。
	return Vector3(clampf(a.x, -8.0, 8.0), clampf(a.y, 0.0, ARM_MAX), clampf(a.z, -6.0, zmax))

static func _rig(i: int, u: Dictionary) -> Dictionary:
	var arm_l: Vector3 = u.get("arm_l", Vector3.ZERO)
	var arm_r: Vector3 = u.get("arm_r", Vector3.ZERO)
	if i == 4:
		return {
			"lift": u.get("lift", 0.0), "squash": u.get("squash", 0.0),
			"yaw": u.get("head_yaw", 0.0), "pitch": u.get("head_pitch", 0.0), "roll": u.get("head_roll", 0.0),
			"head_x": u.get("head_x", 0.0), "head_z": u.get("head_z", 0.0),
			"left_hand": _arm(arm_l, 16.0), "right_hand": _arm(arm_r, 16.0),
			"foot_l_tuck": u.get("foot_l", 0.0), "foot_r_tuck": u.get("foot_r", 0.0),
		}
	var st: float = clampf(u.get("stretch", 0.0), 0.0, 1.0)
	return {
		"lift": u.get("lift", 0.0), "squash": u.get("squash", 0.0), "stretch": st,
		"head_yaw": u.get("head_yaw", 0.0), "head_pitch": u.get("head_pitch", 0.0), "head_roll": u.get("head_roll", 0.0),
		"head_x": u.get("head_x", 0.0), "head_z": u.get("head_z", 0.0),
		"body_roll": u.get("body_roll", 0.0), "body_pitch": u.get("body_pitch", 0.0),
		"tail_yaw": u.get("tail_yaw", 0.0), "tail_pitch": u.get("tail_pitch", 0.0),
		"left_hand": _arm(arm_l, 12.0), "right_hand": _arm(arm_r, 12.0),
		"foot_l_pitch": 0.08 * st, "foot_r_pitch": 0.08 * st,
		"foot_l_tuck": u.get("foot_l", 0.0), "foot_r_tuck": u.get("foot_r", 0.0),
	}

static func _out(i: int, u: Dictionary, cel: String, yaw: float) -> Dictionary:
	var pose: Dictionary = Relay._yesbi_rig(_rig(i, u)) if i == 4 else Relay._rabbit(_rig(i, u))
	return {"pose": pose, "face": cel, "yaw": yaw}

# ---------- 0. 瞌睡传染 6.4s ----------
const DOZE_START := [2.15, 1.35, 0.55, 1.55, 2.55]
const DOZE_WAKE := [3.80, 3.62, 3.55, 3.62, 3.36]
const DOZE_END := [4.12, 3.94, 3.86, 3.94, 3.52]
const DOZE_TILT := [-0.20, -0.18, 0.26, 0.20, 0.18]

static func _sleep(t: float, i: int) -> Dictionary:
	var d: float = _band(t, float(DOZE_START[i]), float(DOZE_START[i]) + 0.62, float(DOZE_WAKE[i]), float(DOZE_END[i]))
	var ph: float = TAU * (t - float(DOZE_START[i])) / 1.15
	var breath := 0.5 - 0.5 * cos(ph)
	var tilt: float = DOZE_TILT[i]
	var rig := {
		"head_roll": tilt * d + 0.018 * sin(ph) * d,
		"head_pitch": (0.17 + 0.05 * breath) * d,
		"head_x": 1.1 * signf(tilt) * d, "head_z": 0.8 * d,
		"body_roll": 0.022 * signf(tilt) * d,
		"tail_yaw": 0.06 * sin(ph) * d,
		"squash": (0.46 + 0.20 * breath) * d,
	}
	var lift := 0.0
	var squash := 0.0
	var st := 0.0
	var wake_t: float = DOZE_END[i]
	if i == 4:
		# Yesbi 惊醒的大跳与回弹
		var yh1 := Relay._hop(t, 3.52, 0.28, 17.0)
		var yh2 := Relay._hop(t, 4.00, 0.20, 7.5)
		lift += float(yh1["lift"]) + float(yh2["lift"])
		squash += float(yh1["squash"]) + float(yh2["squash"])
		st += float(yh1["stretch"]) + float(yh2["stretch"])
	else:
		# 其余四只被惊醒的小跳
		var wl: float = [4.02, 3.82, 3.76, 3.84][i]
		var wh: float = [7.0, 8.0, 7.0, 8.0][i]
		var jolt := Relay._hop(t, wl, 0.20, wh)
		lift += float(jolt["lift"])
		squash += float(jolt["squash"])
		st += float(jolt["stretch"])
	# 全员松一口气的小跳
	var gh: float = [7.0, 8.0, 7.0, 9.0, 11.0][i]
	var grp := Relay._hop(t, 4.58, 0.26, gh)
	lift += float(grp["lift"])
	squash += float(grp["squash"])
	st += float(grp["stretch"])
	rig["lift"] = lift
	rig["squash"] = float(rig.get("squash", 0.0)) + squash
	rig["stretch"] = st
	rig["foot_l"] = 1.6 * st
	rig["foot_r"] = 1.6 * st
	# 惊醒后的小幅挥爪与放松摇晃
	var cheer := _band(t, 4.42, 4.56, 5.30, 5.78)
	var wake := _band(t, wake_t + 0.08, wake_t + 0.26, wake_t + 0.48, wake_t + 0.78)
	var ystart := _band(t, 3.40, 3.52, 3.80, 4.14)
	var ph2 := TAU * (t - 4.58) / 0.52
	var arm_y: float = 8.4 * cheer + 4.5 * wake + 5.0 * ystart
	var arm_z: float = 7.5 * cheer + 4.0 * wake + 5.0 * ystart
	var arm_x: float = 4.0 * cheer * sin(ph2) + 2.0 * wake
	rig["arm_l"] = Vector3(-3.0 * cheer - 2.0 * ystart - arm_x, arm_y, arm_z)
	rig["arm_r"] = Vector3(3.0 * cheer + 2.0 * ystart + arm_x, arm_y, arm_z)
	rig["head_yaw"] = float(rig.get("head_yaw", 0.0)) - 0.05 * sin(ph2) * cheer + 0.10 * ystart
	rig["head_roll"] = float(rig.get("head_roll", 0.0)) + 0.035 * sin(ph2) * cheer + 0.05 * ystart * sin(TAU * t / 0.34)
	rig["head_pitch"] = float(rig.get("head_pitch", 0.0)) - 0.05 * cheer - 0.04 * ystart
	rig["body_roll"] = float(rig.get("body_roll", 0.0)) + 0.03 * sin(ph2) * cheer
	rig["body_pitch"] = -0.03 * cheer
	rig["tail_yaw"] = float(rig.get("tail_yaw", 0.0)) + 0.18 * sin(ph2) * cheer
	return _out(i, rig, _sleep_face(t, i), 0.045 * sin(ph2) * cheer)

static func _sleep_face(t: float, i: int) -> String:
	var on: float = DOZE_START[i] + 0.30
	var off: float = DOZE_WAKE[i] + 0.04
	var end: float = DOZE_END[i] + 0.20
	if t < on or t >= 5.92:
		return "smile"
	if t < off:
		return "sleep"
	if t < end:
		return "wow"
	if t < 5.72:
		return "laugh"
	if i == 2:
		return "shy"
	if i == 4:
		return "wink"
	return "beam"

# ---------- 1. 左右踏步 5.6s ----------
const BEAT_START := 0.52
const BEAT := 0.40
const GROUP_SIGN := [-1.0, -1.0, 0.0, 1.0, 1.0]

static func _steps(t: float, i: int) -> Dictionary:
	var env := _band(t, 0.36, 0.54, 4.34, 4.58)
	var swing := sin(TAU * (t - BEAT_START) / BEAT) * env
	var g: float = GROUP_SIGN[i]
	var my: float = swing * (g if i != 2 else -0.7)
	var bf := fposmod((t - BEAT_START) / BEAT, 1.0)
	var beat := 0.5 - 0.5 * cos(TAU * bf)
	var lleft := maxf(0.0, my)
	var lright := maxf(0.0, -my)
	var rig := {
		"squash": 0.72 * beat * env,
		"lift": 0.0, "stretch": 0.0,
		"head_roll": -0.5 * 0.055 * my + 0.025 * beat * env * (g if i != 2 else 0.0),
		"head_yaw": 0.08 * g * env * (1.0 if i != 2 else 0.0) - 0.05 * my,
		"head_pitch": 0.025 * beat * env,
		"head_x": 1.2 * my, "head_z": 0.5 * beat * env,
		"body_roll": 0.055 * my,
		"body_pitch": -0.02 * beat * env,
		"tail_yaw": 0.12 * my + 0.06 * env * sin(TAU * (t - BEAT_START) / (2.0 * BEAT)),
		"foot_l": 12.0 * lleft, "foot_r": 12.0 * lright,
		"arm_l": Vector3((-2.0 - 2.2 * lright) * env, 2.4 * env + 5.2 * lright + 1.2 * beat * env * (1.0 if i == 2 else 0.0), 3.2 * env),
		"arm_r": Vector3((2.0 + 2.2 * lleft) * env, 2.4 * env + 5.2 * lleft + 1.2 * beat * env * (1.0 if i == 2 else 0.0), 3.2 * env),
	}
	if i == 2:
		rig["arm_l"] = Vector3(4.5 * env, 4.2 * env + 2.2 * beat * env, 5.5 * env)
		rig["arm_r"] = Vector3(-4.5 * env, 4.2 * env + 2.2 * beat * env, 5.5 * env)
	# 最后定格
	var hold := _band(t, 4.46, 4.62, 5.06, 5.40)
	var fyaw: float = [0.04, -0.04, 0.0, 0.04, 0.05][i]
	var freeze_arm_l: Vector3 = [Vector3(1.5, 2.5, 2.0), Vector3(-4.5, 9.0, 6.5), Vector3(4.5, 7.5, 8.0), Vector3(5.0, 1.5, -1.5), Vector3(-3.5, 9.0, 10.0)][i]
	var freeze_arm_r: Vector3 = [Vector3(4.5, 9.5, 7.0), Vector3(1.5, 3.0, 2.5), Vector3(-4.5, 7.5, 8.0), Vector3(4.5, 10.0, 7.0), Vector3(3.5, 9.5, 10.0)][i]
	var freeze_head_roll: float = [0.07, -0.09, 0.10, -0.07, -0.09][i]
	var freeze_head_yaw: float = [0.10, -0.05, 0.0, -0.04, 0.06][i]
	rig["arm_l"] = (rig["arm_l"] as Vector3) + freeze_arm_l * hold
	rig["arm_r"] = (rig["arm_r"] as Vector3) + freeze_arm_r * hold
	rig["head_roll"] = float(rig["head_roll"]) + freeze_head_roll * hold
	rig["head_yaw"] = float(rig["head_yaw"]) + freeze_head_yaw * hold
	rig["body_roll"] = float(rig["body_roll"]) + 0.03 * hold * signf(freeze_head_roll)
	rig["tail_yaw"] = float(rig["tail_yaw"]) + 0.20 * hold
	var yaw := 0.04 * my + fyaw * hold
	return _out(i, rig, _steps_face(t, i), yaw)

static func _steps_face(t: float, i: int) -> String:
	match i:
		0:
			if t < 0.54 or t >= 5.40:
				return "smile"
			if t < 4.62:
				return "laugh" if fmod(t, 0.8) < 0.4 else "beam"
			return "beam" if t < 5.08 else "beam"
		1:
			if t < 0.54 or t >= 5.40:
				return "smile"
			if t < 4.62:
				return "laugh" if fmod(t + 0.2, 0.8) < 0.4 else "beam"
			return "wink" if t < 5.08 else "beam"
		2:
			if t < 0.54 or t >= 5.40:
				return "smile"
			if t < 4.62:
				return "beam" if fmod(t, 0.8) < 0.4 else "laugh"
			return "wink" if t < 5.08 else "beam"
		3:
			if t < 0.54 or t >= 5.40:
				return "smile"
			if t < 4.62:
				return "laugh" if fmod(t + 0.2, 0.8) < 0.4 else "beam"
			return "laugh" if t < 5.08 else "beam"
		_:
			if t < 0.54 or t >= 5.40:
				return "smile"
			if t < 4.62:
				return "laugh"
			return "love" if t < 5.08 else "beam"

# ---------- 2. 合影倒数 6.0s ----------
static func _photo(t: float, i: int) -> Dictionary:
	var rig := {}
	var yaw := 0.0
	var hy := 0.0
	var pitch := 0.0
	var roll := 0.0
	var hx := 0.0
	var hz := 0.0
	# 互看提醒
	if i == 0:
		var r1 := _band(t, 0.32, 0.50, 0.82, 1.02)
		var r2 := _band(t, 1.82, 1.98, 2.34, 2.55)
		hy += 0.46 * r1 + 0.40 * r2
		hx += 2.4 * (r1 + r2)
		hz += 0.8 * (r1 + r2)
		roll -= 0.03 * r1
		yaw += 0.04 * (r1 + r2)
	elif i == 1:
		var l1 := _band(t, 0.36, 0.52, 0.84, 1.04)
		var r1 := _band(t, 0.94, 1.10, 1.40, 1.62)
		var r2 := _band(t, 1.88, 2.04, 2.34, 2.55)
		hy += -0.44 * l1 + 0.44 * r1 + 0.32 * r2
		hx += -2.4 * l1 + 2.4 * r1 + 1.8 * r2
		hz += 0.8 * (l1 + r1 + r2)
		roll += 0.03 * l1 - 0.03 * r1
		yaw += -0.04 * l1 + 0.04 * r1 + 0.03 * r2
	elif i == 2:
		var l1 := _band(t, 0.92, 1.08, 1.40, 1.60)
		var r1 := _band(t, 1.46, 1.62, 1.86, 2.06)
		var r2 := _band(t, 2.00, 2.16, 2.36, 2.56)
		hy += -0.40 * l1 + 0.36 * r1 + 0.34 * r2
		hx += -2.0 * l1 + 2.0 * r1 + 1.8 * r2
		hz += 0.8 * (l1 + r1 + r2)
		roll += 0.03 * r1 - 0.03 * l1
		yaw += -0.04 * l1 + 0.035 * (r1 + r2)
	elif i == 3:
		var l1 := _band(t, 1.44, 1.60, 1.86, 2.06)
		var r1 := _band(t, 1.76, 1.92, 2.26, 2.50)
		hy += -0.40 * l1 + 0.48 * r1
		hx += -2.0 * l1 + 2.6 * r1
		hz += 0.8 * (l1 + r1)
		roll -= 0.03 * l1 + 0.03 * r1
		yaw += -0.04 * l1 + 0.05 * r1
	else:
		var dist := _band(t, 0.28, 0.60, 2.26, 2.44)
		var spot := _band(t, 2.34, 2.48, 2.70, 2.86)
		hy += -0.30 * dist - 0.42 * spot
		pitch += 0.12 * dist
		roll += 0.08 * dist
		hx += -1.5 * dist - 1.8 * spot
		yaw += -0.05 * dist + 0.025 * sin(TAU * t / 0.9) * dist - 0.26 * spot
	# 倒数小跳：3.10 / 3.65 / 4.20
	var p1 := _pulse(t, 3.10, 0.16) if i != 4 else 0.0
	var p2 := _pulse(t, 3.65, 0.16)
	var p3 := _pulse(t, 4.20, 0.16)
	var lift := 3.0 * p1 + 3.2 * p2 + 4.5 * p3
	var st := 0.0
	if i == 4:
		var h1 := Relay._hop(t, 2.74, 0.20, 9.0)
		var h2 := Relay._hop(t, 3.02, 0.18, 6.0)
		var h3 := Relay._hop(t, 3.72, 0.16, 4.0)
		lift += float(h1["lift"]) + float(h2["lift"]) + float(h3["lift"])
		st += float(h1["stretch"]) + float(h2["stretch"]) + float(h3["stretch"])
	rig["lift"] = lift
	rig["squash"] = 0.25 * (p1 + p2 + p3)
	rig["stretch"] = st
	rig["foot_l"] = 1.2 * st
	rig["foot_r"] = 1.2 * st
	# 朝镜头各摆不同姿势；Yesbi 迟到，第三拍前才摆好
	var strike := _band(t, 2.25, 2.85, 5.34, 5.78) if i != 4 else _band(t, 3.10, 3.56, 5.34, 5.78)
	var flash := _band(t, 4.56, 4.68, 5.30, 5.40)
	var arm_l: Vector3 = [Vector3(1.5, 2.5, 2.0), Vector3(-4.0, 8.8, 6.5), Vector3(5.0, 7.2, 8.0), Vector3(5.0, 1.5, -1.5), Vector3(-3.5, 8.8, 10.0)][i]
	var arm_r: Vector3 = [Vector3(4.0, 9.2, 6.5), Vector3(1.5, 3.0, 2.5), Vector3(-5.0, 7.2, 8.0), Vector3(4.5, 9.6, 7.0), Vector3(3.5, 9.4, 10.0)][i]
	var pose_roll: float = [0.07, -0.08, 0.10, -0.06, -0.07][i]
	var pose_yaw: float = [0.06, -0.04, 0.0, -0.03, 0.04][i]
	var body_roll: float = [0.025, -0.025, 0.02, 0.02, 0.0][i]
	var tail: float = [0.10, 0.12, 0.08, 0.24, 0.10][i]
	var pop := 1.0 + 0.12 * flash
	rig["arm_l"] = arm_l * (strike * pop) + Vector3(0.0, 1.0 * (p1 + p2 + p3) * strike, 0.0)
	rig["arm_r"] = arm_r * (strike * pop) + Vector3(0.0, 1.0 * (p1 + p2 + p3) * strike, 0.0)
	hy += pose_yaw * strike
	roll += pose_roll * strike + 0.025 * (p1 + p2 + p3) * strike * (1.0 if i < 4 else -1.0)
	pitch += -0.03 * strike - 0.02 * flash * strike
	rig["head_yaw"] = hy
	rig["head_pitch"] = pitch
	rig["head_roll"] = roll
	rig["head_x"] = hx
	rig["head_z"] = hz
	rig["body_roll"] = body_roll * strike + 0.015 * (p2 + p3) * strike
	rig["body_pitch"] = -0.015 * strike
	rig["tail_yaw"] = tail * strike + 0.10 * (p2 + p3) * strike
	if i == 4:
		# 紧张的左右小晃与迟到轻晃，摆好后归零
		var rush := _band(t, 3.30, 3.44, 4.36, 4.62) * (1.0 - strike)
		rig["head_yaw"] = float(rig["head_yaw"]) + 0.06 * sin(TAU * (t - 3.30) / 0.30) * rush
		rig["roll"] = float(rig.get("roll", 0.0)) + 0.04 * sin(TAU * (t - 3.30) / 0.30) * rush
		yaw += 0.05 * sin(TAU * (t - 3.30) / 0.30) * rush
	yaw += (pose_yaw * 0.5 if i != 4 else 0.05) * strike
	return _out(i, rig, _photo_face(t, i), yaw)

static func _photo_face(t: float, i: int) -> String:
	match i:
		0:
			if t < 0.34 or t >= 5.80:
				return "smile"
			if t < 0.96:
				return "beam"
			if t < 1.84:
				return "smile"
			if t < 2.50:
				return "beam"
			if t < 2.86:
				return "smile"
			if t < 4.56:
				return "beam"
			if t < 5.36:
				return "laugh"
			return "beam"
		1:
			if t < 0.36 or t >= 5.80:
				return "smile"
			if t < 0.54:
				return "wow"
			if t < 0.96:
				return "beam"
			if t < 1.58:
				return "beam"
			if t < 1.88:
				return "smile"
			if t < 2.50:
				return "beam"
			if t < 2.86:
				return "smile"
			if t < 4.56:
				return "beam"
			if t < 5.36:
				return "wink"
			return "beam"
		2:
			if t < 0.94 or t >= 5.80:
				return "smile"
			if t < 1.50:
				return "beam"
			if t < 2.04:
				return "beam"
			if t < 2.50:
				return "smile"
			if t < 2.86:
				return "beam"
			if t < 4.56:
				return "shy"
			if t < 5.36:
				return "beam"
			return "shy" if t < 5.60 else "beam"
		3:
			if t < 1.44 or t >= 5.80:
				return "smile"
			if t < 2.02:
				return "beam"
			if t < 2.46:
				return "wow"
			if t < 2.86:
				return "laugh"
			if t < 4.56:
				return "beam"
			if t < 5.36:
				return "laugh"
			return "beam"
		_:
			if t < 0.28 or t >= 5.80:
				return "smile"
			if t < 2.32:
				return "shy"
			if t < 2.72:
				return "wow"
			if t < 3.50:
				return "laugh"
			if t < 4.10:
				return "smile"
			if t < 4.56:
				return "beam"
			if t < 5.36:
				return "love"
			return "beam"
