extends RefCounted
## 双兔动作：举高高 lift 与叠高高 stack。固定 5 秒循环，[0,5) 内播放，两端回到待机姿态可无缝衔接。
## sample(kind, t) 返回 [0号, 1号] 两个字典 {pos, yaw, pose, cel}：
##   lift  —— 0号是托举者（站定原位），1号是被举高者。
##   stack —— 0号是下层（站定原位），1号是叠在上面的那只。
## pos 为模型像素单位（地面 y=0），yaw 为世界弧度（0 即正脸朝 +Z），pose 直接交给 nobi.animate。
## 两只兔子均按站立基准设计；调用方可以把结果整体再旋转与平移，不影响相对接触。
## 头部相对躯干只有跟随连接（不脱离）；head 额外偏移横向 ≤8px、竖直只向下。

const DURATION := 5.0
const IDS := ["lift", "stack"]
const PAW_R := 13.4
const BASE_HAND := Vector3(61.0, 42.0, 10.0)
const LIFT_A_POS := Vector3(0.0, 0.0, 0.0)
const LIFT_B_GROUND := Vector3(128.0, 0.0, 100.0)
const LIFT_B_HOLD := Vector3(93.0, 93.0, 90.0)
# 被举者下腹斜前侧托点（躯干关节网格坐标）与外法线；在双脚前上方，不挡手也不碰手。
const FLANK := Vector3(46.0, -10.0, 26.0)
const FLANK_N := Vector3(0.643, 0.0, 0.766)
const STACK_A_POS := Vector3(-100.0, 0.0, 0.0)
const STACK_B_GROUND := Vector3(104.0, 0.0, 10.0)
# 坐点：下层头部网格坐标中，上层的臀部底面中心落在这里。
const SEAT := Vector3(2.0, 86.5, 20.0)

static func sample(kind: String, t: float) -> Array:
	var time := fposmod(t, DURATION)
	if kind == "stack":
		return _stack(time)
	return _lift(time)

# ---------- 共用小工具 ----------

static func _band(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))

static func _bump(t: float, c: float, w: float) -> float:
	var x := clampf((t - c) / w, -1.0, 1.0)
	return 0.5 * (1.0 + cos(PI * x))

static func _rz(a: float) -> Basis: return Basis(Vector3.BACK, a)
static func _rx(a: float) -> Basis: return Basis(Vector3.RIGHT, a)
static func _ry(a: float) -> Basis: return Basis(Vector3.UP, a)

static func _hand(origin: Vector3, rot: Basis, side: float) -> Transform3D:
	# origin 为手掌在模型空间的绝对落点；预留 animate() 对手掌 x 的随 z 外推。
	var off := origin - Vector3(side * BASE_HAND.x, BASE_HAND.y, BASE_HAND.z)
	off.x -= side * minf(5.0, absf(off.z) * 0.28)
	return Transform3D(rot, off)

static func _hand_at(offset: Vector3, side: float) -> Vector3:
	return Vector3(side * BASE_HAND.x, BASE_HAND.y, BASE_HAND.z) + offset

static func _head_off(body_basis: Basis, body_off: Vector3) -> Vector3:
	# 头心跟随躯干的旋转、挤压和位移，不单独拔高。
	const NECK := Vector3(0.0, 70.0, 0.0)
	return body_off + body_basis * NECK - NECK

static func _pose(hand_l: Vector3, hand_r: Vector3, foot_l: Transform3D, foot_r: Transform3D,
		body_basis: Basis, body_off: Vector3, head_basis: Basis, head_off: Vector3, tail: Transform3D) -> Dictionary:
	var pose := {}
	pose.body = Transform3D(body_basis, body_off)
	pose.head = Transform3D(head_basis, head_off)
	pose.left_hand = _hand(hand_l, Basis.IDENTITY, -1.0)
	pose.right_hand = _hand(hand_r, Basis.IDENTITY, 1.0)
	pose.left_foot = foot_l
	pose.right_foot = foot_r
	pose.tail = tail
	return pose

# ---------- 举高高 ----------

static func _lift_y(t: float) -> float:
	const H := LIFT_B_HOLD.y
	if t < 0.64:
		return 0.0
	if t < 1.40:
		var u := (t - 0.64) / 0.76
		return (H + 5.5) * (u * u * (3.0 - 2.0 * u))
	if t < 1.58:
		var u := (t - 1.40) / 0.18
		return H + 5.5 + (-4.4 - 5.5) * (u * u * (3.0 - 2.0 * u))
	if t < 1.80:
		var u := (t - 1.58) / 0.22
		return H - 4.4 * (1.0 - u * u * (3.0 - 2.0 * u))
	if t < 3.42:
		var s := (t - 1.80) / 1.62
		return H + 2.2 * sin(TAU * 2.0 * s) * pow(sin(PI * s), 2.0)
	if t < 4.02:
		var u := (t - 3.42) / 0.60
		return H * (1.0 - u * u * (3.0 - 2.0 * u))
	return 0.0

static func _lift_cel_a(t: float) -> String:
	if t < 1.30 or t >= 3.50:
		return "smile"
	if t >= 2.55 and t < 3.05:
		return "wink"
	return "beam"

static func _lift_cel_b(t: float) -> String:
	if t < 0.42:
		return "smile"
	if t < 0.66:
		return "wow"
	if t < 1.42:
		return "laugh"
	if t < 2.45:
		return "beam"
	if t < 2.95:
		return "wink"
	if t < 3.42:
		return "laugh"
	if t < 4.05:
		return "wow"
	if t < 4.40:
		return "beam"
	return "smile"

static func _lift_b_pose(t: float) -> Dictionary:
	var s := (t - 1.80) / 1.62
	var hw := 0.0
	if s > 0.0 and s < 1.0:
		hw = pow(sin(PI * s), 2.0)
	var hp := TAU * s * 2.0
	var arm := smoothstep(0.66, 1.12, t) * (1.0 - smoothstep(3.48, 3.96, t))
	var q := 0.085 * _band(t, 0.40, 0.54, 0.62, 0.78)
	q -= 0.045 * _band(t, 0.66, 0.88, 1.28, 1.44)
	q += 0.075 * _bump(t, 1.60, 0.13)
	q += 0.010 * sin(hp) * hw
	q -= 0.035 * _band(t, 3.42, 3.60, 3.88, 4.02)
	q += 0.105 * _bump(t, 4.13, 0.14)
	q -= 0.030 * _bump(t, 4.38, 0.14)
	q += 0.012 * _bump(t, 4.58, 0.11)
	var body_basis := _rz(0.022 * hw * sin(hp + 1.0)).scaled(Vector3(1.0 + 0.5 * q, 1.0 - q, 1.0 + 0.35 * q))
	var body_off := Vector3.ZERO
	var tilt := 0.055 * arm + 0.075 * hw * sin(hp + 0.6)
	var pitch := -0.04 * arm + 0.05 * hw * sin(hp + 1.7)
	var yaw_h := 0.07 * hw * sin(hp + 0.2)
	var head_basis := (_rz(tilt) * _rx(pitch) * _ry(yaw_h)).scaled(Vector3(1.0 + 0.2 * q, 1.0 - 0.42 * q, 1.0))
	var wave := hw * sin(hp - 0.5)
	# 手掌贴着肩侧抬起，偏移仅向外 5px、向上 11px、略向脸前，不脱离身体。
	var hand_l := _hand_at(Vector3(-5.0 * arm + 1.5 * wave, 11.0 * arm + 1.5 * wave, 6.0 * arm + 1.5 * hw * sin(hp)), -1.0)
	var hand_r := _hand_at(Vector3(5.0 * arm + 1.5 * wave, 11.0 * arm - 1.5 * wave, 6.0 * arm - 1.5 * hw * sin(hp)), 1.0)
	var a := TAU * (t - 1.35) / 0.72
	var kick := sin(a) * arm
	var foot_l := Transform3D(_rx(0.30 * kick), Vector3(4.0 * arm, 3.0 * arm + 2.5 * kick, 5.0 * arm + 7.0 * kick))
	var foot_r := Transform3D(_rx(-0.30 * kick), Vector3(-4.0 * arm, 3.0 * arm - 2.5 * kick, 5.0 * arm - 7.0 * kick))
	var tail := Transform3D(_ry(0.30 * hw * sin(hp + 0.4)), Vector3(0.0, 2.0 * arm, 0.0))
	return _pose(hand_l, hand_r, foot_l, foot_r, body_basis, body_off, head_basis, _head_off(body_basis, body_off), tail)

static func _lift_b_state(t: float) -> Dictionary:
	var carry := _band(t, 0.92, 1.46, 3.34, 3.92)
	var s := (t - 1.80) / 1.62
	var hw := 0.0
	if s > 0.0 and s < 1.0:
		hw = pow(sin(PI * s), 2.0)
	var yaw := -0.10 - 0.05 * carry + 0.05 * hw * sin(TAU * s + 0.8)
	var pos := Vector3(lerpf(LIFT_B_GROUND.x, LIFT_B_HOLD.x, carry), _lift_y(t), lerpf(LIFT_B_GROUND.z, LIFT_B_HOLD.z, carry))
	return {"pos": pos, "yaw": yaw}

static func _lift_hand_path(base: Vector3, target: Vector3, center: Vector3, g: float) -> Vector3:
	# 0→1 沿围绕对方身体中心的弧线绕行：中途保持安全半径，末尾再压向托点；
	# g=0 恰在待机位，g=1 恰在托点，避免松手/探手时直线横穿对方躯干。
	if g <= 0.0:
		return base
	if g >= 1.0:
		return target
	var v0 := base - center
	v0.y = 0.0
	var v1 := target - center
	v1.y = 0.0
	var r0 := v0.length()
	var r1 := v1.length()
	if r0 < 1.0 or r1 < 1.0:
		return base.lerp(target, clampf(g, 0.0, 1.0))
	var a0 := atan2(v0.z, v0.x)
	var a1 := atan2(v1.z, v1.x)
	var ang := a0 + wrapf(a1 - a0, -PI, PI) * smoothstep(0.0, 1.0, g)
	var r := lerpf(r0, r1 + 26.0, smoothstep(0.0, 0.72, g))
	r = lerpf(r, r1, smoothstep(0.80, 1.0, g))
	var p := center + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
	p.y = lerpf(base.y, target.y, smoothstep(0.0, 1.0, g)) + 8.0 * sin(PI * g)
	return p

static func _flank_world(b_pos: Vector3, b_yaw: float, b_pose: Dictionary, side: float, sink: float) -> Vector3:
	var bt: Transform3D = b_pose.body
	var anchor := Vector3(side * FLANK.x, FLANK.y, FLANK.z)
	var normal := Vector3(side * FLANK_N.x, FLANK_N.y, FLANK_N.z).normalized()
	var p: Vector3 = Vector3(0.0, 39.0, 0.0) + bt.origin + bt.basis * anchor
	var n: Vector3 = (bt.basis * normal).normalized()
	return b_pos + _ry(b_yaw) * (p + n * (PAW_R - sink))

static func _lift(t: float) -> Array:
	var b_pose := _lift_b_pose(t)
	var b_state := _lift_b_state(t)
	var b_pos: Vector3 = b_state.pos
	var b_yaw: float = b_state.yaw

	var s := (t - 1.80) / 1.62
	var hw := 0.0
	if s > 0.0 and s < 1.0:
		hw = pow(sin(PI * s), 2.0)
	var hp := TAU * s * 2.0
	# --- 托举者 ---
	var grip := _band(t, 0.06, 0.44, 4.22, 4.78)
	var reach := smoothstep(0.08, 0.46, t) * (1.0 - smoothstep(0.62, 1.06, t))
	var land_reach := smoothstep(3.74, 4.02, t) * (1.0 - smoothstep(4.24, 4.80, t))
	var lean := reach + 0.7 * land_reach
	var crouch := smoothstep(0.10, 0.58, t) * (1.0 - smoothstep(0.62, 1.16, t))
	crouch += 0.92 * smoothstep(3.78, 4.04, t) * (1.0 - smoothstep(4.26, 4.80, t))
	crouch -= 0.17 * _band(t, 1.04, 1.36, 1.50, 1.94)
	var look := smoothstep(0.52, 1.12, t) * (1.0 - smoothstep(3.48, 4.0, t))
	var roll_a := 0.026 * hw * sin(hp + 0.4)
	var pitch_a := 0.045 * lean - 0.02 * look
	var body_off_a := Vector3(0.0, -8.5 * crouch, 3.2 * lean - 1.2 * look)
	var body_a := (_rz(roll_a) * _rx(pitch_a)).scaled(Vector3(1.0 + 0.05 * crouch, 1.0 - 0.062 * crouch, 1.0 + 0.035 * crouch))
	var tilt_a := -0.075 * look + 0.025 * hw * sin(hp + 0.9)
	var hpitch_a := 0.05 * lean - 0.17 * look + 0.02 * hw * sin(hp)
	var hyaw_a := 0.10 * look
	var head_a := (_rz(tilt_a) * _rx(hpitch_a) * _ry(hyaw_a)).scaled(Vector3(1.0 + 0.02 * crouch, 1.0 - 0.03 * crouch, 1.0))
	var head_off_a := _head_off(body_a, body_off_a)

	var sink := 1.4 + 1.4 * _band(t, 0.42, 0.56, 0.64, 0.84) + 1.4 * _band(t, 3.96, 4.08, 4.20, 4.38)
	sink += 0.4 * hw * (0.5 + 0.5 * sin(hp))
	var hand_l := Vector3(-BASE_HAND.x, BASE_HAND.y, BASE_HAND.z)
	var hand_r := Vector3(BASE_HAND.x, BASE_HAND.y, BASE_HAND.z)
	if grip > 0.0:
		var tl := _flank_world(b_pos, b_yaw, b_pose, -1.0, sink) - LIFT_A_POS
		var tr := _flank_world(b_pos, b_yaw, b_pose, 1.0, sink) - LIFT_A_POS
		var bt: Transform3D = b_pose.body
		var cb: Vector3 = (b_pos + _ry(b_yaw) * (Vector3(0.0, 39.0, 0.0) + bt.origin)) - LIFT_A_POS
		hand_l = _lift_hand_path(hand_l, tl, cb, grip)
		hand_r = _lift_hand_path(hand_r, tr, cb, grip)
	var tail_a := Transform3D(_ry(0.28 * hw * sin(hp + 0.3)), Vector3(0.0, 1.5 * hw, 0.0))
	var a_pose := _pose(hand_l, hand_r, Transform3D.IDENTITY, Transform3D.IDENTITY, body_a, body_off_a, head_a, head_off_a, tail_a)
	var a := {"pos": LIFT_A_POS, "yaw": 0.0, "pose": a_pose, "cel": _lift_cel_a(t)}
	var b := {"pos": b_pos, "yaw": b_yaw, "pose": b_pose, "cel": _lift_cel_b(t)}
	return [a, b]

# ---------- 叠高高 ----------

const ST_OFF := 0.66
const ST_AIR := 0.50
const ST_LAND := 1.16
const ST_SQUAT := 3.54
const ST_OFF2 := 3.86
const ST_AIR2 := 0.62
const ST_LAND2 := 4.48

static func _stack_a_cel(t: float) -> String:
	if t < 0.44 or t >= 4.12:
		return "smile"
	if t < 0.86:
		return "wow"
	if t < 2.10:
		return "smile"
	if t < 2.62:
		return "beam"
	if t < 3.10:
		return "wink"
	if t < 3.56:
		return "beam"
	return "wow"

static func _stack_b_cel(t: float) -> String:
	if t < 0.62 or t >= 4.78:
		return "smile"
	if t < 0.80:
		return "wow"
	if t < 1.16:
		return "laugh"
	if t < 1.90:
		return "beam"
	if t < 2.50:
		return "laugh"
	if t < 3.02:
		return "wink"
	if t < 3.58:
		return "laugh"
	if t < 4.00:
		return "beam"
	if t < 4.42:
		return "laugh"
	return "beam"

static func _stack_hold(t: float, a: float, b: float) -> Array:
	# 返回 [窗口, 相位]；窗口在活动段两端为零且导数为零。
	if t <= a or t >= b:
		return [0.0, 0.0]
	var s := (t - a) / (b - a)
	return [pow(sin(PI * s), 2.0), TAU * 2.0 * s]

static func _stack_a_pose(t: float) -> Dictionary:
	var hm := _stack_hold(t, 1.86, 3.56)
	var hw: float = hm[0]
	var hp: float = hm[1]
	var brace := smoothstep(0.44, 0.66, t) * (1.0 - smoothstep(0.66, 0.80, t))
	var impact := smoothstep(1.15, 1.25, t) * (1.0 - smoothstep(1.33, 1.86, t))
	var prep := smoothstep(3.56, 3.82, t) * (1.0 - smoothstep(3.86, 4.02, t))
	var unload := _band(t, 3.88, 4.02, 4.12, 4.36)
	var c := 0.35 * brace + 0.95 * impact + 0.5 * prep - 0.35 * unload
	c -= 0.22 * _bump(t, 2.0, 0.24)
	var roll := 0.055 * hw * sin(hp)
	var body_off := Vector3(0.0, -7.0 * c, 0.0)
	var body_basis := (_rz(roll) * _rx(0.02 * c)).scaled(Vector3(1.0 + 0.04 * c, 1.0 - 0.05 * c, 1.0 + 0.03 * c))
	var roll_h := -0.85 * roll + 0.02 * hw * sin(hp + 0.8)
	var pitch_h := 0.04 * impact + 0.015 * hw * sin(hp + 0.2)
	var yaw_h := 0.05 * hw * sin(hp + 0.3)
	var head_basis := (_rz(roll_h) * _rx(pitch_h) * _ry(yaw_h)).scaled(Vector3(1.0 + 0.045 * c, 1.0 - 0.07 * c, 1.0))
	var out := smoothstep(0.42, 0.66, t) * (1.0 - smoothstep(4.46, 4.86, t))
	var raise := _band(t, 1.15, 1.24, 1.30, 1.62)
	var sway := 2.5 * hw * sin(hp + 0.5)
	var hand_l := _hand_at(Vector3(-5.0 * out - 1.0 * raise, 11.0 * out + 2.0 * raise + sway, 5.0 * out), -1.0)
	var hand_r := _hand_at(Vector3(5.0 * out + 1.0 * raise, 11.0 * out + 2.0 * raise + sway, 5.0 * out), 1.0)
	var tail := Transform3D(_ry(0.28 * hw * sin(hp + 0.7)), Vector3.ZERO)
	return _pose(hand_l, hand_r, Transform3D.IDENTITY, Transform3D.IDENTITY, body_basis, body_off, head_basis, _head_off(body_basis, body_off), tail)

static func _stack_b_pose(t: float) -> Dictionary:
	var hm := _stack_hold(t, 1.86, 3.56)
	var hw: float = hm[0]
	var hp: float = hm[1]
	var sit := smoothstep(1.02, 1.16, t) * (1.0 - smoothstep(3.86, 4.02, t))
	var yay := smoothstep(0.62, 0.78, t) * (1.0 - smoothstep(1.02, 1.16, t))
	yay += smoothstep(3.86, 4.02, t) * (1.0 - smoothstep(4.36, 4.50, t))
	var prep := smoothstep(0.44, 0.63, t) * (1.0 - smoothstep(0.66, 0.80, t))
	prep += smoothstep(3.56, 3.84, t) * (1.0 - smoothstep(3.86, 4.02, t))
	var q := 0.11 * smoothstep(0.44, 0.63, t) * (1.0 - smoothstep(0.66, 0.80, t))
	q -= 0.07 * _band(t, 0.68, 0.80, 0.95, 1.08)
	q += 0.10 * _bump(t, 1.20, 0.10)
	q -= 0.032 * _bump(t, 1.50, 0.15)
	q += 0.014 * _bump(t, 1.78, 0.13)
	q += 0.012 * sin(hp) * hw
	q += 0.10 * smoothstep(3.54, 3.82, t) * (1.0 - smoothstep(3.88, 4.04, t))
	q -= 0.06 * _band(t, 3.90, 4.04, 4.22, 4.38)
	q += 0.11 * _bump(t, 4.52, 0.11)
	q -= 0.035 * _bump(t, 4.72, 0.12)
	q += 0.012 * _bump(t, 4.86, 0.10)
	var body_off := Vector3(0.0, -8.0 * prep, 0.0)
	var body_basis := _rz(0.03 * hw * sin(hp + 0.9)).scaled(Vector3(1.0 + 0.5 * q, 1.0 - q, 1.0 + 0.35 * q))
	var tilt := 0.03 * yay + 0.085 * hw * sin(hp + 0.5)
	var pitch := -0.05 * yay + 0.045 * hw * sin(hp + 1.6)
	var yaw_h := 0.065 * hw * sin(hp + 0.2)
	var head_basis := (_rz(tilt) * _rx(pitch) * _ry(yaw_h)).scaled(Vector3(1.0 + 0.2 * q, 1.0 - 0.42 * q, 1.0))
	var a := TAU * (t - 1.86) / 0.425
	var hand_l := _hand_at(Vector3(-5.0 * yay - 5.0 * sit + 1.5 * sin(a) * sit, 11.0 * yay + 11.0 * sit + 1.5 * sin(a) * sit, 6.0 * yay + 5.0 * sit + 1.5 * sin(a + 1.0) * sit), -1.0)
	var hand_r := _hand_at(Vector3(5.0 * yay + 5.0 * sit + 1.5 * sin(a) * sit, 11.0 * yay + 11.0 * sit - 1.5 * sin(a) * sit, 6.0 * yay + 5.0 * sit - 1.5 * sin(a + 1.0) * sit), 1.0)
	var tuck := Vector3(0.0, 8.0 * yay, 2.0 * yay)
	var kick := sin(a) * sit
	var foot_l := Transform3D(_rx(0.42 * sit + 0.45 * yay + 0.22 * kick) * _ry(0.16 * sit), Vector3(-7.0 * sit, 2.0 * sit + 2.5 * kick, 9.0 * sit) + tuck)
	var foot_r := Transform3D(_rx(0.42 * sit + 0.45 * yay - 0.22 * kick) * _ry(-0.16 * sit), Vector3(7.0 * sit, 2.0 * sit - 2.5 * kick, 9.0 * sit) + tuck)
	var twist := sin(TAU * (t - 0.66) / ST_AIR) * yay
	var tail := Transform3D(_ry(0.33 * hw * sin(hp + 0.4) + 0.12 * twist * yay), Vector3(0.0, 3.0 * yay, 0.0))
	return _pose(hand_l, hand_r, foot_l, foot_r, body_basis, body_off, head_basis, _head_off(body_basis, body_off), tail)

static func _seat_root(a_pose: Dictionary, b_pose: Dictionary, yaw_b: float) -> Vector3:
	var ht: Transform3D = a_pose.head
	var seat: Vector3 = STACK_A_POS + Vector3(0.0, 109.0, 0.0) + ht.origin + ht.basis * SEAT
	var bt: Transform3D = b_pose.body
	var butt: Vector3 = Vector3(0.0, 39.0, 0.0) + bt.origin + bt.basis * Vector3(0.0, -31.0, 0.0)
	return seat - _ry(yaw_b) * butt

static func _stack_b_state(t: float, a_pose: Dictionary, b_pose: Dictionary) -> Dictionary:
	if t < ST_OFF:
		return {"pos": STACK_B_GROUND, "yaw": 0.0}
	if t < ST_LAND:
		# 先在原地拔高，越过下层头顶后再横移落下。
		var end := _seat_root(_stack_a_pose(ST_LAND), _stack_b_pose(ST_LAND), 0.0)
		var u := (t - ST_OFF) / ST_AIR
		var h10 := u * (1.0 - u) * (1.0 - u)
		var h01 := u * u * (3.0 - 2.0 * u)
		var h11 := u * u * (u - 1.0)
		var y := h10 * 760.0 + h01 * end.y + h11 * (-160.0)
		var x := lerpf(STACK_B_GROUND.x, end.x, smoothstep(0.50, 0.98, u))
		var z := lerpf(STACK_B_GROUND.z, end.z, smoothstep(0.0, 1.0, u))
		return {"pos": Vector3(x, y, z), "yaw": 0.22 * sin(PI * u)}
	if t < ST_OFF2:
		var hm := _stack_hold(t, 1.86, 3.56)
		var yaw := 0.045 * float(hm[0]) * sin(float(hm[1]) + 0.6)
		return {"pos": _seat_root(a_pose, b_pose, yaw), "yaw": yaw}
	if t < ST_LAND2:
		# 先向上弹离头顶，再向右前划弧落到地面。
		var start := _seat_root(_stack_a_pose(ST_OFF2), _stack_b_pose(ST_OFF2), 0.0)
		var u := (t - ST_OFF2) / ST_AIR2
		var apex := start.y + 72.0
		var u1 := 0.52
		var xm := -10.0
		var z := lerpf(start.z, STACK_B_GROUND.z, smoothstep(0.0, 1.0, u))
		if u <= u1:
			var p := u / u1
			var y := start.y + (apex - start.y) * sin(0.5 * PI * p)
			return {"pos": Vector3(lerpf(start.x, xm, smoothstep(0.12, 1.0, p)), y, z), "yaw": 0.0}
		var q := (u - u1) / (1.0 - u1)
		var y2 := apex * (1.0 - q * q)
		var x2 := lerpf(xm, STACK_B_GROUND.x, smoothstep(0.0, 1.0, q))
		return {"pos": Vector3(x2, y2, z), "yaw": -0.22 * sin(PI * q)}
	return {"pos": STACK_B_GROUND, "yaw": 0.0}

static func _stack(t: float) -> Array:
	var a_pose := _stack_a_pose(t)
	var b_pose := _stack_b_pose(t)
	var b_state := _stack_b_state(t, a_pose, b_pose)
	var a := {"pos": STACK_A_POS, "yaw": 0.0, "pose": a_pose, "cel": _stack_a_cel(t)}
	var b := {"pos": b_state.pos, "yaw": b_state.yaw, "pose": b_pose, "cel": _stack_b_cel(t)}
	return [a, b]
