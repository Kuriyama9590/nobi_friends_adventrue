extends RefCounted
## 自主日常参数帧。只写现有显示关节与表情，世界位移由 offset/rot 交给 life_art。

const RATIO := [1.0, 1.0, 1.0, 0.75, 0.58]
const SEATS := [
	Vector3(2.013, 0.937, 10.031), Vector3(2.827, 0.937, 10.031),
	Vector3(1.023, 0.687, 10.597), Vector3(3.865, 0.687, 10.628),
	Vector3(3.118, 0.687, 11.31),
]
const SEAT_YAW := [0.14, -0.14, 0.53, -0.51, -0.42]
const KINDS := ["nap_form", "nap_guard", "nudge", "echo_yesbi", "echo_nobi"]


static func band(t: float, a: float, b: float, c: float, d: float) -> float:
	if b <= a:
		return 1.0 if t >= a and t < c else 0.0
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, maxf(c + 0.001, d), t))


static func _w(t: float, length: float, a: float, b: float, c: float, d: float) -> float:
	return band(t, length * a, length * b, length * c, length * d)


static func _pulse(t: float, center: float, half_width: float) -> float:
	var x := clampf(1.0 - absf(t - center) / maxf(half_width, 0.001), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _face_of(sim, who: int) -> float:
	if sim != null and who >= 0 and who < sim.people.size():
		return float(sim.people[who].get("face", 0.0))
	return 0.0


static func _at(sim, who: int) -> Vector3:
	if sim == null or who < 0 or who >= sim.people.size():
		return Vector3.ZERO
	return sim.at(who)


static func _camera_yaw(camera: Camera3D, pos: Vector3, fallback: float) -> float:
	if camera == null or not is_instance_valid(camera) or not camera.is_inside_tree():
		return fallback
	var view := camera.global_position - pos
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		view = camera.global_basis.z
	if Vector2(view.x, view.z).length_squared() < 0.00001:
		return fallback
	return atan2(view.x, view.z)


static func _map_value(values: Variant, who: int, fallback: Variant) -> Variant:
	if values is Dictionary:
		if values.has(who):
			return values[who]
		if values.has(str(who)):
			return values[str(who)]
	return fallback


static func _pose_base() -> Dictionary:
	return {
		"head": Transform3D.IDENTITY,
		"body": Transform3D.IDENTITY,
		"tail": Transform3D.IDENTITY,
		"left_hand": Transform3D.IDENTITY,
		"right_hand": Transform3D.IDENTITY,
		"left_foot": Transform3D.IDENTITY,
		"right_foot": Transform3D.IDENTITY,
	}


static func _basis(pan: float, nod: float, tilt: float) -> Basis:
	return Basis(Vector3.UP, pan) * Basis(Vector3.RIGHT, nod) * Basis(Vector3.BACK, tilt)


static func _result(pose: Dictionary, cel: String, offset: Vector3, rot: Vector3, kind: String, t: float,
		flick: float = 0.0, pulse: float = 0.0, tilt: float = 0.0) -> Dictionary:
	return {
		"pose": pose, "cel": cel, "offset": offset, "rot": rot,
		"flick": flick, "pulse": pulse, "tilt": tilt, "kind": kind,
		"prop": "", "reveal": 0.0, "bite": 0.0, "point": 0.0,
		"press": 0.0, "cream": false, "flash": false, "powder": false,
		"habit_elapsed": t,
	}


static func _roles(event: Dictionary, kind: String, variant: int) -> Dictionary:
	var lead := int(event.get("lead", -1))
	var friend := int(event.get("friend", -1))
	var ids: Array = event.get("ids", [])
	if kind == "nudge":
		if lead < 0 or lead >= 5:
			lead = friend if friend >= 0 and friend < 5 else 0
		if friend < 0 or friend >= 5 or friend == lead:
			friend = -1
			for candidate in ids:
				if int(candidate) in range(5) and int(candidate) != lead:
					friend = int(candidate)
					break
			if friend < 0:
				for candidate in [3, 2, 1, 4]:
					if candidate != lead:
						friend = candidate
						break
		return {"lead": lead, "mate": friend}
	if kind == "echo_yesbi":
		if lead not in [2, 4]:
			lead = friend if friend in [2, 4] and variant < 2 else (4 if variant >= 2 else 2)
		return {"lead": lead, "mate": 4 if lead == 2 else 2}
	if kind == "echo_nobi":
		if lead not in [0, 1]:
			lead = friend if friend in [0, 1] and variant < 2 else (1 if variant >= 2 else 0)
		return {"lead": lead, "mate": 1 if lead == 0 else 0}
	return {"lead": lead, "mate": friend}


static func _pair_facing(who: int, mate: int, sim, camera: Camera3D, t: float, length: float,
		mate_weight: float) -> Dictionary:
	var pos := _at(sim, who)
	var mate_pos := _at(sim, mate)
	var delta := mate_pos - pos
	delta.y = 0.0
	var base_face := _face_of(sim, who)
	var toward := atan2(delta.x, delta.z) if delta.length_squared() > 0.0025 else base_face
	var front := _camera_yaw(camera, pos, base_face)
	var target_yaw := lerp_angle(front, toward, mate_weight)
	var weight := smoothstep(0.0, length * 0.12, t) * (1.0 - smoothstep(length * 0.85, length, t))
	var yaw := lerp_angle(base_face, target_yaw, weight)
	var local_mate := Basis(Vector3.UP, -yaw) * delta
	var dir_x := signf(local_mate.x) if absf(local_mate.x) > 0.01 else 1.0
	return {"yaw": yaw, "delta": delta, "gap": delta.length(), "dir_x": dir_x, "toward": toward}


static func _nap_target(event: Dictionary, who: int, sim, fallback_pos: Vector3) -> Vector3:
	var raw: Variant = _map_value(event.get("targets", {}), who, fallback_pos)
	return raw if raw is Vector3 else fallback_pos


static func _nap_nap_form(event: Dictionary, t: float, length: float, who: int, sim, amp: float, soft: bool,
		variant: int) -> Dictionary:
	var pos := _at(sim, who)
	var target := _nap_target(event, who, sim, pos)
	var seat_slot := clampi(int(event.get("slot", 0)), 0, SEATS.size() - 1)
	var yaw := float(_map_value(event.get("yaws", {}), who, SEAT_YAW[seat_slot]))
	var b := amp * (0.76 if soft else 1.0)
	var motion := amp * (0.16 if soft else 1.0)
	var side := -1.0 if variant % 2 == 0 else 1.0
	var loaf := smoothstep(length * 0.07, length * 0.17, t)
	var wake_hint := _w(t, length, 0.80, 0.86, 0.92, 0.97)
	loaf *= 1.0 - 0.22 * wake_hint
	var pitch := (0.80 if variant < 2 else 0.73) * loaf + 0.10 * wake_hint
	pitch = pitch * b + 0.012 * sin(t * TAU / 4.2) * motion
	var breath := sin(t * TAU / 4.2 + 0.35) * motion
	var knead_env := _w(t, length, 0.02, 0.05, 0.14, 0.19)
	var wave := sin(t * 6.1)
	var left_wave := wave if side < 0.0 else -wave
	var knead_l := knead_env * (maxf(0.0, left_wave) if not soft else 0.42)
	var knead_r := knead_env * (maxf(0.0, -left_wave) if not soft else 0.42)
	var guard_side := side
	var guard_raw: Variant = _map_value(event.get("targets", {}), 2, _at(sim, 2))
	if guard_raw is Vector3 and (guard_raw as Vector3).distance_to(target) < 1.45:
		var to_guard := (guard_raw as Vector3) - target
		var local_guard := Basis(Vector3.UP, -yaw) * to_guard
		if absf(local_guard.x) > 0.03:
			guard_side = signf(local_guard.x)
	var lift_px := 21.0 * loaf
	var lift_vec := Vector3(0.0, lift_px * cos(pitch), -lift_px * sin(pitch))
	var body_sway := guard_side * 2.4 * loaf
	var body_off := lift_vec + Vector3(body_sway, (-2.2 + 1.5 * breath) * loaf, 1.5 * loaf)
	var body_scale := Vector3(1.0 + (0.045 * loaf + 0.018 * breath), 1.0 - (0.05 * loaf - 0.016 * breath), 1.0 + 0.035 * loaf)
	var pose := _pose_base()
	pose.body = Transform3D(_basis(0.0, 0.02 * loaf * b, guard_side * 0.035 * loaf * b) * Basis.from_scale(Vector3.ONE.lerp(body_scale, b)), body_off * b)
	pose.head = Transform3D(
		_basis((guard_side * (0.055 * loaf + 0.05 * sin(t * 1.3) * motion)) * b, (-0.27 * loaf + 0.12 * wake_hint) * b,
			guard_side * (0.12 * loaf + 0.025 * breath) * b),
		(lift_vec + Vector3(body_sway * 1.25, (-2.8 + 1.2 * breath) * loaf, 1.0 * loaf)) * b)
	for q: float in [-1.0, 1.0]:
		var key := "left_hand" if q < 0.0 else "right_hand"
		var knead := knead_l if q < 0.0 else knead_r
		var paw_off := (lift_vec + Vector3(-q * (22.0 * loaf - knead * 4.0), (-8.0 + knead * 5.0) * loaf, (23.0 + knead * 3.0) * loaf)) * b
		pose[key] = Transform3D(_basis(0.0, (0.12 - knead * 0.16) * loaf * b, -q * 0.12 * loaf * b), paw_off)
		var foot_key := "left_foot" if q < 0.0 else "right_foot"
		pose[foot_key] = Transform3D(_basis(0.0, -0.32 * loaf * b, 0.0), (lift_vec * 0.42 + Vector3(q * 2.0 * loaf, 0.0, -3.0 * loaf)) * b)
	pose.tail = Transform3D(_basis(0.0, -0.2 * loaf * b, guard_side * 0.18 * loaf * b),
		(lift_vec * 0.68 + Vector3(guard_side * 11.0 * loaf, 2.0 * loaf, 5.0 * loaf)) * b)
	var tail_twitch := 0.0
	var tail_clock := fmod(t + float(variant) * 0.73, 5.4)
	if tail_clock < 0.52:
		tail_twitch = sin(tail_clock / 0.52 * PI) * motion
	var cel := "sleep" if loaf > 0.72 and wake_hint < 0.45 else "beam" if knead_env > 0.35 else "smile"
	if amp < 0.28:
		cel = "smile"
	return _result(pose, cel, target - pos, Vector3(pitch, yaw, guard_side * 0.025 * loaf * b), "nap_form", t,
		0.45 * tail_twitch, (0.22 * sin(t * TAU / 4.2) * loaf + 0.45 * tail_twitch) * (0.35 if soft else 1.0) * amp,
		-guard_side * 0.06 * loaf)


static func _nap_nap_guard(event: Dictionary, t: float, length: float, who: int, sim, amp: float, soft: bool,
		variant: int) -> Dictionary:
	var pos := _at(sim, who)
	var target := _nap_target(event, who, sim, pos)
	var seat_slot := clampi(int(event.get("slot", 2)), 0, SEATS.size() - 1)
	var yaw := float(_map_value(event.get("yaws", {}), who, SEAT_YAW[seat_slot]))
	var b := amp * (0.68 if soft else 1.0)
	var motion := amp * (0.18 if soft else 1.0)
	var variant_side := -1.0 if variant % 2 == 0 else 1.0
	var cat_pos := _nap_target(event, 3, sim, _at(sim, 3))
	var to_cat := cat_pos - target
	var local_cat := Basis(Vector3.UP, -yaw) * to_cat
	var cat_side := signf(local_cat.x) if absf(local_cat.x) > 0.02 else variant_side
	var sit := smoothstep(0.0, length * 0.07, t)
	var pat1 := _w(t, length, 0.08, 0.13, 0.20, 0.25)
	var pat2 := _w(t, length, 0.28, 0.33, 0.40, 0.45)
	var pat := maxf(pat1, pat2 * 0.9)
	var pat_rub := sin(t * 5.8) * pat * motion
	var lean := _w(t, length, 0.30, 0.45, 0.83, 0.94)
	var glance := sin(t * 0.72) * 0.07 * motion * (1.0 - lean * 0.6)
	var toward_cat_yaw := atan2(local_cat.x, maxf(local_cat.z, 0.05))
	var pan := clampf(toward_cat_yaw, -0.48, 0.48) * (0.58 + 0.18 * pat) + glance * variant_side
	var breath := sin(t * TAU / 3.9) * motion
	var pose := _pose_base()
	var body_off := Vector3(cat_side * 3.2 * lean, -1.5 * lean + 0.8 * breath, 1.5 * lean)
	pose.body = Transform3D(_basis(0.0, 0.025 * lean * b, cat_side * 0.055 * lean * b), body_off * b)
	pose.head = Transform3D(_basis(pan * b, (0.11 * lean - 0.06 * pat_rub) * b, cat_side * 0.135 * lean * b),
		(body_off + Vector3(cat_side * 2.4 * lean, -1.5 * lean, 1.2 * lean)) * b)
	for q: float in [-1.0, 1.0]:
		var key := "left_hand" if q < 0.0 else "right_hand"
		var active_hand := maxf(0.0, q * cat_side)
		var reach := active_hand * pat
		var lap := Vector3(q * -3.0, 8.0 + 0.6 * breath, 19.0) * sit
		var pat_off := Vector3(q * (4.0 + 12.0 * reach), 10.0 + 9.0 * reach + pat_rub * 2.5, 26.0 + 19.0 * reach)
		var origin := lap.lerp(pat_off, clampf(reach * 1.4, 0.0, 1.0)) * b
		pose[key] = Transform3D(_basis(0.0, 0.08 * reach * b, -q * 0.16 * reach * b), origin)
		var foot_key := "left_foot" if q < 0.0 else "right_foot"
		pose[foot_key] = Transform3D(Basis(Vector3.RIGHT, -0.55 * sit * b), Vector3(0.0, 6.0 * sit * b, 22.0 * sit * b))
	pose.tail = Transform3D(_basis(0.0, 0.05 * lean * b, cat_side * 0.06 * lean * b), Vector3(cat_side * 3.0 * lean, 0.0, 1.0) * b)
	var blink_window := t > length * 0.52 and t < length * 0.84 and fmod(t, 5.6) < 0.15 and not soft
	var cel := "sleep" if blink_window else "shy" if lean > 0.52 else "beam" if pat > 0.32 else "smile"
	if amp < 0.28:
		cel = "smile"
	var pitch := (0.035 * sit + 0.045 * lean) * b
	return _result(pose, cel, target - pos, Vector3(pitch, yaw, cat_side * 0.018 * lean * b), "nap_guard", t,
		(0.24 * pat + 0.08 * sin(t * 3.2) * lean) * b, 0.22 * breath, -cat_side * 0.08 * lean)


static func _pair_nudge(event: Dictionary, t: float, length: float, who: int, sim, camera: Camera3D, amp: float,
		soft: bool, variant: int) -> Dictionary:
	var roles := _roles(event, "nudge", variant)
	var lead: int = roles.lead
	var friend: int = roles.mate
	var is_lead := who == lead
	var mate := friend if is_lead else lead
	var side := -1.0 if variant % 2 == 0 else 1.0
	var facing := _pair_facing(who, mate, sim, camera, t, length, 0.28)
	var delta: Vector3 = facing.delta
	var yaw: float = facing.yaw
	var gap: float = facing.gap
	var dir_x: float = facing.dir_x
	var clearance := clampf((gap - 0.52) / 0.34, 0.3, 1.0)
	var b := amp * (0.64 if soft else 1.0)
	var motion := amp * (0.14 if soft else 1.0)
	var init_hit := _pulse(t, length * 0.11, length * 0.045) + _pulse(t, length * 0.29, length * 0.05) * 1.1
	var resp_hit := (_pulse(t, length * 0.19, length * 0.04) + _pulse(t, length * 0.215, length * 0.03) * 0.55) \
			+ (_pulse(t, length * 0.37, length * 0.045) + _pulse(t, length * 0.395, length * 0.03) * 0.6) * 1.1
	var own_push: float = clampf(init_hit if is_lead else resp_hit, 0.0, 1.3)
	var incoming: float = clampf(resp_hit if is_lead else init_hit, 0.0, 1.2)
	var hold := _w(t, length, 0.42, 0.50, 0.79, 0.88)
	var chuckle := _w(t, length, 0.45, 0.51, 0.68, 0.78) * sin(t * 8.2) * motion
	var lean_amount := (0.11 * own_push - 0.035 * incoming + 0.065 * hold) * clearance
	var toward_local := Basis(Vector3.UP, -yaw) * delta
	var local_toward_x := signf(toward_local.x) if absf(toward_local.x) > 0.01 else dir_x
	var lateral := local_toward_x * lean_amount * 54.0
	var bob := -3.2 * (own_push + incoming * 0.5) * clearance + 2.2 * chuckle + 1.5 * hold
	var body_shift := Vector3(lateral * 0.68, bob * 0.75, 2.0 * hold) * b
	var pose := _pose_base()
	pose.body = Transform3D(_basis(0.0, 0.035 * own_push * b, -local_toward_x * lean_amount * 0.42 * b), body_shift)
	var pan := clampf(angle_difference(facing.toward, yaw), -0.42, 0.42) * (0.72 - 0.32 * hold) + side * 0.06 * hold
	pose.head = Transform3D(_basis(pan * b, (0.06 * own_push + 0.05 * chuckle) * b,
			(local_toward_x * (lean_amount * 1.55 + 0.06 * hold) + side * 0.03 * hold) * b),
		body_shift + Vector3(lateral * 0.32, -1.8 * own_push * b, 2.2 * hold * b))
	for q: float in [-1.0, 1.0]:
		var key := "left_hand" if q < 0.0 else "right_hand"
		var inner := maxf(0.0, q * local_toward_x)
		var outer := maxf(0.0, q * side)
		var lift := (0.42 * own_push * inner + 0.34 * chuckle * outer + 0.16 * hold * outer)
		var hand_origin := Vector3(q * (-5.0 * lift + 3.0 * hold * inner), 14.0 * lift + 4.0 * hold,
			24.0 * lift + 7.0 * hold * inner) * b
		pose[key] = Transform3D(_basis(0.0, -0.08 * lift * b, -q * 0.22 * lift * b), hand_origin)
		var foot_key := "left_foot" if q < 0.0 else "right_foot"
		var kick := (0.28 * own_push + 0.12 * hold) * b
		pose[foot_key] = Transform3D(Basis(Vector3.RIGHT, -0.2 * kick), Vector3(0.0, 4.0 * kick, 6.0 * kick))
	pose.tail = Transform3D(_basis(0.0, 0.0, local_toward_x * 0.14 * own_push * b),
		Vector3(local_toward_x * 3.0 * own_push, 2.0 * own_push, 0.0) * b)
	var flat := Vector3(delta.x, 0.0, delta.z)
	var drift := flat.normalized() * minf(0.06, maxf(0.0, gap - 0.84) * 0.2) * hold * amp if flat.length_squared() > 0.001 else Vector3.ZERO
	if not soft:
		drift.y = 0.032 * maxf(0.0, own_push - 0.35) * sqrt(RATIO[who]) * amp
	var laugh := clampf(own_push + incoming, 0.0, 1.0) > 0.48 or (hold > 0.5 and absf(chuckle) > 0.05)
	var cel := "laugh" if laugh else "taunt" if is_lead and t < length * 0.32 and t > length * 0.05 \
			else "wink" if not is_lead and own_push > 0.32 else "beam" if hold > 0.25 else "smile"
	if amp < 0.28:
		cel = "smile"
	return _result(pose, cel, drift, Vector3(0.035 * own_push * b, yaw, -local_toward_x * lean_amount * 0.22 * b),
		"nudge", t, chuckle * 0.55 + 0.3 * own_push, chuckle + 0.25 * own_push, local_toward_x * lean_amount)


static func _pair_echo_yesbi(event: Dictionary, t: float, length: float, who: int, sim, camera: Camera3D, amp: float,
		soft: bool, variant: int) -> Dictionary:
	var roles := _roles(event, "echo_yesbi", variant)
	var lead: int = roles.lead
	var mate: int = roles.mate
	var is_lead := who == lead
	var side := -1.0 if variant % 2 == 0 else 1.0
	var style_mirror := variant >= 2
	var facing := _pair_facing(who, mate, sim, camera, t, length, 0.36)
	var delta: Vector3 = facing.delta
	var yaw: float = facing.yaw
	var gap: float = facing.gap
	var b := amp * (0.64 if soft else 1.0)
	var motion := amp * (0.16 if soft else 1.0)
	var phrase1 := _w(t, length, 0.06, 0.12, 0.22, 0.29) if is_lead else _w(t, length, 0.24, 0.30, 0.40, 0.47)
	var phrase2 := _w(t, length, 0.48, 0.54, 0.62, 0.69) if is_lead else _w(t, length, 0.61, 0.66, 0.75, 0.82)
	var watch := _w(t, length, 0.05, 0.10, 0.38, 0.48) if is_lead else _w(t, length, 0.03, 0.09, 0.24, 0.30)
	watch = maxf(watch, _w(t, length, 0.47, 0.52, 0.77, 0.86) if is_lead else _w(t, length, 0.59, 0.64, 0.77, 0.84))
	var p1_side := side if is_lead or not style_mirror else -side
	var p2_side := -side
	var left_w := phrase1 * (1.0 if p1_side < 0.0 else 0.0) + phrase2 * (1.0 if p2_side < 0.0 else 0.0)
	var right_w := phrase1 * (1.0 if p1_side > 0.0 else 0.0) + phrase2 * (1.0 if p2_side > 0.0 else 0.0)
	var mimic_extra := 1.0 if is_lead else (1.16 if who == 4 else 0.9)
	left_w *= mimic_extra
	right_w *= mimic_extra
	var total_w := left_w + right_w
	var signed_tilt := phrase1 * p1_side * mimic_extra + phrase2 * p2_side * mimic_extra
	var hop := (_pulse(t, length * (0.14 if is_lead else 0.32), length * 0.04)
			+ _pulse(t, length * (0.56 if is_lead else 0.69), length * 0.04)) * (0.0 if soft else amp)
	var sway := sin(t * 5.2 + (0.0 if is_lead else 0.8)) * total_w * motion
	var pan_sway := sway * (0.04 if side > 0.0 else -0.04)
	var pose := _pose_base()
	var body_shift := Vector3(signed_tilt * 5.0, -2.5 * total_w + hop * 16.0, 2.0 * total_w) * b
	pose.body = Transform3D(_basis(0.0, 0.025 * total_w * b, -signed_tilt * 0.11 * b), body_shift)
	var gaze_pan := clampf(angle_difference(facing.toward, yaw), -0.48, 0.48) * (0.42 * watch + 0.18 * total_w)
	pose.head = Transform3D(_basis((gaze_pan + pan_sway) * b, (-0.09 * total_w + 0.04 * watch) * b, signed_tilt * 0.28 * b),
		(body_shift + Vector3(signed_tilt * 4.0 * b, -1.5 * total_w * b, 1.5 * total_w * b)))
	for q: float in [-1.0, 1.0]:
		var w := left_w if q < 0.0 else right_w
		var key := "left_hand" if q < 0.0 else "right_hand"
		pose[key] = Transform3D(_basis(0.0, -0.12 * w * b, -q * 0.2 * w * b), Vector3(-q * 7.0 * w, 28.0 * w, 32.0 * w) * b)
		var foot_key := "left_foot" if q < 0.0 else "right_foot"
		pose[foot_key] = Transform3D(Basis(Vector3.RIGHT, -0.28 * hop), Vector3(0.0, 7.0 * hop, 5.0 * hop))
	pose.tail = Transform3D(_basis(0.0, 0.0, signed_tilt * 0.12 * b), Vector3(signed_tilt * 3.0, total_w * 2.0, 0.0) * b)
	var flat := Vector3(delta.x, 0.0, delta.z)
	var drift := flat.normalized() * minf(0.045, maxf(0.0, gap - 0.86) * 0.12) * (phrase2 + watch * 0.4) * amp \
			if flat.length_squared() > 0.001 else Vector3.ZERO
	var cel := "laugh" if phrase2 > 0.55 and t > length * 0.62 else "wink" if total_w > 0.52 and who == 4 \
			else "beam" if total_w > 0.25 or watch > 0.55 else "smile"
	if amp < 0.28:
		cel = "smile"
	return _result(pose, cel, drift, Vector3(0.02 * total_w * b, yaw, -signed_tilt * 0.045 * b),
		"echo_yesbi", t, sway * 0.4, sway * 0.5, signed_tilt * 0.12)


static func _pair_echo_nobi(event: Dictionary, t: float, length: float, who: int, sim, camera: Camera3D, amp: float,
		soft: bool, variant: int) -> Dictionary:
	var roles := _roles(event, "echo_nobi", variant)
	var lead: int = roles.lead
	var mate: int = roles.mate
	var is_lead := who == lead
	var delay := 0.0 if is_lead else length * 0.055
	var local_t := t - delay
	var side := -1.0 if variant % 2 == 0 else 1.0
	var facing := _pair_facing(who, mate, sim, camera, t, length, 0.52)
	var delta: Vector3 = facing.delta
	var yaw: float = facing.yaw
	var gap: float = facing.gap
	var clearance := clampf((gap - 0.44) / 0.32, 0.25, 1.0)
	var b := amp * (0.66 if soft else 1.0)
	var motion := amp * (0.18 if soft else 1.0)
	var close := band(local_t, length * 0.08, length * 0.23, length * 0.78, length * 0.89) * clearance
	var reach := band(local_t, length * 0.14, length * 0.28, length * 0.74, length * 0.86)
	var nuzzle1 := _pulse(local_t, length * 0.35, length * 0.075)
	var nuzzle2 := _pulse(local_t, length * 0.53, length * 0.08) * (0.5 if soft else 1.0)
	var nuzzle := nuzzle1 + nuzzle2 * 0.85
	var squeeze := _pulse(local_t, length * 0.43, length * 0.06) + _pulse(local_t, length * 0.61, length * 0.065) * 0.8
	var breath := sin(t * TAU / 3.6 + (0.0 if who == 0 else 0.5)) * motion
	var hold := _w(t, length, 0.62, 0.68, 0.81, 0.89)
	var toward_local := Basis(Vector3.UP, -yaw) * delta
	var dir_x := signf(toward_local.x) if absf(toward_local.x) > 0.01 else (-side if is_lead else side)
	var inset := (5.5 * close + 2.5 * nuzzle + 1.4 * squeeze) * clearance
	var dip := -2.4 * close - 2.2 * nuzzle + 0.9 * breath
	var belly := Vector3(dir_x * 1.8 * close, -2.6 * close + 0.8 * breath, 2.2 * close)
	var neck := belly + Vector3(dir_x * inset, dip, 1.4 * close + 1.2 * nuzzle)
	var pose := _pose_base()
	var target_body_scale := Vector3(1.0 + 0.025 * squeeze, 1.0 - 0.03 * close - 0.018 * squeeze, 1.0 + 0.025 * close)
	pose.body = Transform3D(_basis(0.0, 0.035 * close * b, dir_x * 0.025 * close * b)
			* Basis.from_scale(Vector3.ONE.lerp(target_body_scale, b)), belly * b)
	var pan := clampf(angle_difference(facing.toward, yaw), -0.42, 0.42) * (0.45 * close - 0.18 * nuzzle)
	var tilt := dir_x * (0.11 * close + 0.07 * nuzzle) + side * 0.018 * hold
	pose.head = Transform3D(_basis(pan * b, (0.075 * close + 0.055 * nuzzle) * b, tilt * b), neck * b)
	for q in [-1.0, 1.0]:
		var key := "left_hand" if q < 0.0 else "right_hand"
		var inner := maxf(0.0, q * dir_x)
		var wrap := reach * (0.85 + 0.25 * inner)
		var z := (8.0 * close + 15.0 * wrap) * (0.85 + 0.3 * inner)
		var x: float = q * (-3.0 * close - (7.0 if inner > 0.5 else -3.0) * wrap)
		var origin := Vector3(x, (-2.0 + 10.0 * close + 4.0 * inner * wrap) + belly.y * 0.4, z) * b
		pose[key] = Transform3D(_basis(0.0, -0.06 * wrap * b, -q * 0.14 * wrap * b), origin)
		var foot_key := "left_foot" if q < 0.0 else "right_foot"
		var step_center := length * (0.13 if (q * dir_x > 0.0) == is_lead else 0.2)
		var step := maxf(0.0, 1.0 - absf(local_t - step_center) / (length * 0.07)) * close
		pose[foot_key] = Transform3D(Basis(Vector3.RIGHT, -0.14 * step * b), Vector3(0.0, 4.0 * step * b, 7.0 * step * b))
	pose.tail = Transform3D(_basis(0.0, 0.0, dir_x * 0.12 * close * b), belly * b)
	var flat := Vector3(delta.x, 0.0, delta.z)
	var drift := flat.normalized() * minf(0.095, maxf(0.0, gap - 0.70) * 0.26) * close * amp if flat.length_squared() > 0.001 else Vector3.ZERO
	var cel := "love" if who in [0, 1] and nuzzle > 0.55 and t > length * 0.25 else "wink" if squeeze > 0.6 \
			else "shy" if close > 0.55 and who == 1 else "beam" if close > 0.3 else "smile"
	if amp < 0.28:
		cel = "smile"
	return _result(pose, cel, drift, Vector3(0.025 * close * b, yaw, dir_x * 0.018 * close * b),
		"echo_nobi", t, nuzzle * 0.35, breath * 0.5 + nuzzle * 0.2, tilt * b)


static func frame(event: Dictionary, t: float, who: int, sim, camera: Camera3D, soft: bool) -> Dictionary:
	var kind := str(event.get("kind", ""))
	if kind not in KINDS or who < 0 or who >= 5 or not is_finite(t):
		return {}
	var ids: Array = event.get("ids", [])
	if not ids.is_empty() and who not in ids:
		return {}
	var default_length := 16.0 if kind in ["nap_form", "nap_guard"] else 6.1
	var length := maxf(float(event.get("length", default_length)), 0.5)
	if t < 0.0 or t >= length:
		return {}
	var fade_in := minf(0.85 if kind in ["nap_form", "nap_guard"] else 0.42, length * 0.14)
	var fade_out := minf(1.25 if kind in ["nap_form", "nap_guard"] else 0.78, length * 0.17)
	var amp := band(t, 0.0, fade_in, length - fade_out, length)
	if amp <= 0.0001:
		return {}
	var variant := clampi(int(event.get("variant", 0)), 0, 3)
	match kind:
		"nap_form":
			if who != 3:
				return {}
			return _nap_nap_form(event, t, length, who, sim, amp, soft, variant)
		"nap_guard":
			if who != 2:
				return {}
			return _nap_nap_guard(event, t, length, who, sim, amp, soft, variant)
		"nudge":
			var roles := _roles(event, kind, variant)
			if who != roles.lead and who != roles.mate:
				return {}
			return _pair_nudge(event, t, length, who, sim, camera, amp, soft, variant)
		"echo_yesbi":
			var roles := _roles(event, kind, variant)
			if who not in [roles.lead, roles.mate] or who not in [2, 4]:
				return {}
			return _pair_echo_yesbi(event, t, length, who, sim, camera, amp, soft, variant)
		"echo_nobi":
			var roles := _roles(event, kind, variant)
			if who not in [roles.lead, roles.mate] or who not in [0, 1]:
				return {}
			return _pair_echo_nobi(event, t, length, who, sim, camera, amp, soft, variant)
	return {}
