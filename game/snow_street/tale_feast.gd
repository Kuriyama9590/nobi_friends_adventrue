extends RefCounted
## 《等我敲完呀》锅边与壁炉餐桌的角色表演、道具动画与镜头（纯视觉层）。
## 由 tale_stage.supper(d) 调用 Feast.paint(self, d)。只写视觉与显示层热区，不改账本、故事状态、节拍器或声音。
## 镜头分组与 supper 的机位词汇一致（outside_spoon / whole_stove / chef / pot / five_stools / second_bowl / give），
## 并自带同参数的 _shot 回退（含慢跟随与字幕下沿偏移），宿主保留或省略后置 aim_at 时画面一致。

const KitchenEcho = preload("res://snow_street/kitchen_echo.gd")
const Props = preload("res://snow_street/tale_snacks.gd")
const Motion = preload("res://snow_street/bath_motion.gd")

const POT_C = Vector3(14.0, 1.692, 4.93)
const POT_RIM_Y = 1.996
const ISLAND_Y = 1.589
# 静置锅盖放在北台面干净处（x∈[12.26,12.84] 避开 x≥13.0 沥水架；z 圈在 [0.14,1.30] 台面内）
const LID_REST = Vector3(12.55, 1.577, 0.85)
const LID_ON = Vector3(14.0, 1.994, 4.93)
const BOOSTER_POS = Vector3(14.18, 1.433, 4.19)
const YESBI_FOOT_Y = 1.9065

# 壁炉圆桌（炉边晚餐.js supperTable）
const TABLE_CENTER = Vector2(7.72, 6.46)
const TABLE_TOP = 0.917
const SEAT_XZ = [Vector2(8.557, 6.46), Vector2(8.0, 5.67), Vector2(8.0, 7.25), Vector2(7.072, 6.034), Vector2(7.1, 6.868)]
const SEAT_H = [0.854, 0.854, 0.854, 0.893, 0.944]
# five_stools 全席角色-座位映射：Nobi@C3、Bobo@C1、Bibi@C2、Banban@C0、Yesbi@C4
const CHAR_SEAT = [3, 1, 2, 0, 4]

# Yesbi 站 booster 中踏板（脚 y=1.9065）朝锅心角度约 -0.219 时预解的左爪 pose 偏移
const YESBI_YAW_POT = -0.219
const LHAND_READY = Vector3(40.0, 22.0, 48.0)
const LHAND_RIM1 = Vector3(35.0, -15.0, 28.0)
const LHAND_RIM2 = Vector3(35.0, 15.0, 20.0)
const LHAND_LID = Vector3(40.0, -15.0, 64.0)
const LHAND_POT_SIDE = Vector3(30.0, 5.0, 40.0)

const RIM_HIT_1 = Vector3(13.90, POT_RIM_Y, 4.635)
const RIM_HIT_2 = Vector3(14.08, POT_RIM_Y, 4.63)
const LID_HIT = Vector3(14.04, 2.062, 4.71)

# 与 supper 一致的机位参数
const EYE_OUTSIDE = Vector3(12.47, 1.51, 5.08)
const AIM_OUTSIDE = Vector3(12.54, 1.125, 3.35)
const LENS_OUTSIDE = 54.0
const EYE_WHOLE = Vector3(12.62, 3.31, 5.81)
const AIM_WHOLE = Vector3(13.29, 1.355, 4.00)
const LENS_WHOLE = 60.0
const EYE_CHEF = Vector3(14.95, 2.78, 6.58)
const AIM_CHEF = Vector3(14.12, 2.065, 4.6)
const LENS_CHEF = 37.0
const EYE_POT = Vector3(14.84, 2.82, 6.58)
const AIM_POT = Vector3(14.1, 2.05, 4.63)
const LENS_POT = 36.0
const EYE_5STOOL = Vector3(6.42, 3.01, 8.55)
const AIM_5STOOL = Vector3(7.72, 1.25, 6.26)
const LENS_5STOOL = 46.0
const EYE_2BOWL = Vector3(7.85, 2.6, 7.97)
const AIM_2BOWL = Vector3(7.455, 1.36, 5.99)
const LENS_2BOWL = 43.0
const EYE_GIVE = Vector3(7.31, 3.02, 8.25)
const AIM_GIVE = Vector3(7.51, 1.3, 6.13)
const LENS_GIVE = 44.0

static var _box_mesh: BoxMesh
static var _sphere_mesh: SphereMesh

static func _box_m() -> BoxMesh:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	return _box_mesh

static func _sphere_m() -> SphereMesh:
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radial_segments = 16
		_sphere_mesh.rings = 8
	return _sphere_mesh

# ---------------------------------------------------------------------------
# 基础工具
# ---------------------------------------------------------------------------

static func _own(s, key: String) -> Node3D:
	var handle := "feast_" + key
	if key in ["soup", "toast_star"]:
		# 复用 s.props.item：原生进 cached，props.clear()/stage.clear() 自动收起
		return s.props.item(s.art, key, handle)
	if s.props.cached.has(handle) and is_instance_valid(s.props.cached[handle]):
		return s.props.cached[handle]
	var root := Node3D.new()
	root.name = handle
	s.props.add_child(root)
	if key == "teaspoon":
		s.art.mesh_at(root, _box_m(), Vector3(0, 0, 0.062), Vector3(0.017, 0.013, 0.125), "c98b52")
		s.art.mesh_at(root, _box_m(), Vector3(0, 0, 0.006), Vector3(0.024, 0.018, 0.024), "a9683c")
		s.art.mesh_at(root, _sphere_m(), Vector3(0, -0.004, 0.145), Vector3(0.044, 0.018, 0.058), "dcaa6b")
	elif key == "star_or":
		s.art.mesh_at(root, _sphere_m(), Vector3.ZERO, Vector3(0.095, 0.095, 0.045), "ffdf7d")
		for k in 5:
			var a := k * TAU / 5.0
			var arm: MeshInstance3D = s.art.mesh_at(root, _box_m(), Vector3(sin(a) * 0.052, cos(a) * 0.052, 0.0), Vector3(0.042, 0.095, 0.034), "f3be3e")
			arm.rotation.z = -a
		s.art.mesh_at(root, _sphere_m(), Vector3(0, 0.118, 0), Vector3(0.026, 0.03, 0.022), "c83e3c")
		s.art.mesh_at(root, _box_m(), Vector3(0, 0.085, 0), Vector3(0.009, 0.045, 0.009), "d9a648")
	elif key == "twig":
		s.art.mesh_at(root, _box_m(), Vector3(0, 0.02, -0.08), Vector3(0.018, 0.018, 0.18), "6b4228")
		for k in 4:
			var zz := -0.02 - k * 0.04
			s.art.mesh_at(root, _sphere_m(), Vector3(-0.032, 0.012, zz), Vector3(0.082, 0.05, 0.072), "1d6a52" if k % 2 == 0 else "287a5e")
			s.art.mesh_at(root, _sphere_m(), Vector3(0.032, 0.01, zz - 0.01), Vector3(0.082, 0.05, 0.072), "22735c" if k % 2 == 0 else "328664")
	root.hide()
	s.props.cached[handle] = root
	return root

static func _place(n: Node3D, pos: Vector3, yaw: float, scl: Vector3, tilt := 0.0) -> void:
	var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)).scaled_local(scl)
	n.global_transform = Transform3D(b, pos)
	n.show()

static func _z_basis(dir: Vector3, up_hint := Vector3.UP) -> Basis:
	var z := dir.normalized()
	var x := up_hint.cross(z)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)

static func _hand_w(m: Node3D, hand_key: String) -> Vector3:
	return (m.parts[hand_key] as Node3D).global_position

static func _mid_hands(m: Node3D) -> Vector3:
	return (_hand_w(m, "left_hand") + _hand_w(m, "right_hand")) * 0.5

static func _hand_offset(pose: Dictionary, hand_key: String, target_offset: Vector3) -> void:
	pose[hand_key] = Transform3D(Basis.IDENTITY, target_offset)

static func _mix_hand(pose: Dictionary, hand_key: String, a: Vector3, b: Vector3, w: float) -> void:
	pose[hand_key] = Transform3D(Basis.IDENTITY, a.lerp(b, clampf(w, 0.0, 1.0)))

# 精确刚体敲击中勺：勺柄绿柄段握点落在真实左爪 paw 上（贴爪不悬浮），勺头碗底精确落在 target；不缩放不拉伸。
static func _ladle_strike(s, pot, paw: Vector3, target: Vector3) -> Vector3:
	pot.cooker.show()
	pot.cooker.scale = Vector3.ONE
	var d := target - paw
	var dist := maxf(d.length(), 0.05)
	var zg: float = clampf(0.54 - sqrt(maxf(0.0, dist * dist - 0.049 * 0.049)), -0.055, 0.095)
	var w_local := Vector3(0.0, -0.049, 0.54 - zg)
	var b := Basis(Quaternion(w_local.normalized(), d.normalized()))
	var origin := paw - b * Vector3(0.0, 0.0, zg)
	pot.ladle.global_transform = Transform3D(b, origin)
	pot.ladle.show()
	return pot.ladle.to_global(Vector3(0, -0.049, 0.54))

static func _ladle_hold(s, pot, paw: Vector3, dir_w: Vector3, roll := 0.0) -> void:
	pot.cooker.show()
	pot.cooker.scale = Vector3.ONE
	var b := _z_basis(dir_w, Vector3.UP)
	if absf(roll) > 0.0001:
		b = b * Basis(Vector3.BACK, roll)
	pot.ladle.global_transform = Transform3D(b, paw - b * Vector3(0, 0, 0.015))
	pot.ladle.show()

# 每帧先收起 ladle（避免默认局部位置从锅体戳出），要拿勺的调用方再显式 _ladle_strike/_ladle_hold。
static func _show_cooker(s, pot, hot_soup: bool, lid_on: bool) -> void:
	pot.cooker.show()
	pot.cooker.scale = Vector3.ONE
	pot.ladle.hide()
	pot.booster.show()
	pot.booster.position = BOOSTER_POS
	pot.booster.rotation = Vector3.ZERO
	pot.booster.scale = Vector3.ONE
	pot.broth.show()
	pot.broth.rotation.y = 0.0 if s.low else -s.t * 1.4
	if hot_soup and not lid_on and not s.low:
		pot.steam.show()
		pot.puff(pot.steam, s.t, 0.133)
	else:
		pot.steam.hide()

static func _lid(s, pot) -> Node3D:
	if not is_instance_valid(s.lid):
		s.lid = KitchenEcho.make_lid(pot, s.props)
		s.lid.name = "FeastPotLid"
	return s.lid

static func _lid_at(s, pot, pos: Vector3, scl := 1.0) -> Node3D:
	var lid := _lid(s, pot)
	lid.global_transform = Transform3D(Basis.IDENTITY.scaled_local(Vector3.ONE * scl), pos)
	lid.show()
	return lid

static func _bowl(s, pot, idx: int, pos: Vector3, yaw: float, tilt: float, with_soup: bool, scl := 1.0) -> Node3D:
	var b: Node3D = pot.bowls[clampi(idx, 0, 4)]
	b.global_transform = Transform3D((Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)).scaled_local(Vector3.ONE * scl), pos)
	b.show()
	var liquid := b.get_node_or_null("Liquid")
	if liquid:
		liquid.visible = with_soup
	var steam := b.get_node_or_null("Steam")
	if steam:
		if with_soup and not s.low:
			steam.show()
			pot.puff(steam, s.t + idx * 1.73, 0.048)
		else:
			steam.hide()
	return b

static func _teaspoon_paw(s, m: Node3D, side: String, dir_local: Vector3, scl := 1.0) -> Node3D:
	var n := _own(s, "teaspoon")
	var mb := m.global_basis.orthonormalized()
	var dir_w := (mb * dir_local).normalized()
	var b := _z_basis(dir_w, Vector3.UP)
	var paw := _hand_w(m, side + "_hand")
	n.global_transform = Transform3D(b.scaled_local(Vector3.ONE * scl), paw - b * Vector3(0, 0, 0.01) * scl)
	n.show()
	s.targets.append(paw)
	return n

static func _cast(s, i: int, pos: Vector3, yaw: float, face: String, pose: Dictionary, ground_shadow := true, hop := 0.0) -> Node3D:
	var b: Vector3 = s.base
	s.actor(i, pos.x - b.x, pos.z - b.z, yaw, "", face, 0, pos.y - b.y)
	var m: Node3D = s.art.models[i]
	if hop != 0.0 and not s.low:
		m.position.y += hop
	var p := pose.duplicate()
	if not p.has("head"):
		var motion:Vector2 = s.reply_motion(i)
		var nod := 0.0 if s.low else -.031 + motion.x
		var lean := motion.y
		p["head"] = Transform3D(Basis(Vector3.RIGHT, nod) * Basis(Vector3.BACK, lean), Vector3.ZERO)
	var anim_t: float = 0.0 if s.low else s.t + i * 0.53
	m.animate(p, face, anim_t, false)
	var shadow: Node3D = s.art.shadows[i]
	var gy: float = s.sim.nav.ground(1, Vector2(m.position.x, m.position.z))
	shadow.position = Vector3(m.position.x, gy, m.position.z) + Vector3.UP * 0.015
	shadow.visible = ground_shadow and (m.position.y - gy) < 0.12
	return m

static func _shot(s, tag: String, eye: Vector3, aim: Vector3, lens: float, focus := Vector3.INF, follow_amt := 0.12) -> void:
	s.line_color = tag
	var aim_t := aim
	if focus != Vector3.INF and follow_amt > 0.0 and not s.low:
		aim_t = aim.lerp(focus, follow_amt)
	var eye_t := eye + (aim_t - aim) * 0.55
	var st: Dictionary = s.get_meta("feast_cam", {})
	var now: float = s.t
	var prev_t: float = float(st.get("t", now))
	var dt: float = clampf(now - prev_t, 0.0, 0.08)
	if now < prev_t:
		dt = 0.0
	var fresh: bool = st.is_empty() or str(st.get("tag", "")) != tag or s.low or dt <= 0.0
	var eye_out := eye_t
	var aim_out := aim_t
	if not fresh:
		var k := 1.0 - exp(-dt * 2.1)
		eye_out = (st["eye"] as Vector3).lerp(eye_t, k)
		aim_out = (st["aim"] as Vector3).lerp(aim_t, k)
	st["t"] = now
	st["tag"] = tag
	st["eye"] = eye_out
	st["aim"] = aim_out
	s.set_meta("feast_cam", st)
	s.aim_at(eye_out, aim_out, lens)

static func _shot_host(s, tag: String, eye: Vector3, aim: Vector3, lens: float) -> void:
	# 与宿主 aim_at 完全一致的参数作回退（宿主后置 aim_at 时幂等；无后置时镜头平滑切到该机位）
	s.line_color = tag
	s.aim_at(eye, aim, lens)

# ---------------------------------------------------------------------------
# 主入口
# ---------------------------------------------------------------------------
static func paint(s, d) -> void:
	if is_instance_valid(s.lid):
		s.lid.hide()
	var pot = s.art.supper
	match s.current:
		"kitchen", "cook":
			_kitchen_cook(s, d, pot)
		"pot":
			_pot(s, d, pot)
		"meal":
			_meal(s, d, pot)
		"bowl":
			_bowl_seg(s, d, pot)
		"star":
			_star_seg(s, d, pot)
		_:
			_kitchen_cook(s, d, pot)

# ---------------------------------------------------------------------------
# 厨房镜头组判定（与宿主 supper(d) 的前置分支严格同序）
# ---------------------------------------------------------------------------
static func _kitchen_shot_group(s) -> String:
	if s.hot == "cook" or (s.current == "cook" and s.line < 2):
		return "divide" if s.current == "kitchen" else "tree"
	if s.speaker in [0, 2, 3]:
		return "outside_spoon"
	if s.line == 0 or (s.line == 3 and s.current == "cook"):
		return "whole_stove"
	return "chef"

static func _table_shot_group(s) -> String:
	if s.speaker == 3 or (s.current == "meal" and s.line < 2):
		return "five_stools"
	if s.current == "meal" and s.line in [4, 5, 6, 7]:
		return "second_bowl"
	return "give"

# ---------------------------------------------------------------------------
# kitchen / cook 统一入口（按镜头组分配演员与道具，保证当前机位里只摆该镜头需要的人）
# ---------------------------------------------------------------------------
static func _kitchen_cook(s, d, pot) -> void:
	var group := _kitchen_shot_group(s)
	match group:
		"divide":
			_kitchen_divide(s, d, pot)
		"tree":
			_tree_lines(s, d, pot)
		"outside_spoon":
			_kitchen_outside(s, d, pot)
		"whole_stove":
			_kitchen_whole(s, d, pot)
		_:
			_kitchen_chef(s, d, pot)

static func _kitchen_divide(s, d, pot) -> void:
	s.place(11.7, 4.3, 5.0, 2.4, 1.35, 0.0)
	_show_cooker(s, pot, true, false)
	_lid_at(s, pot, LID_REST, 1.0)

	var yesbi_p := Vector3(14.18, YESBI_FOOT_Y, 4.12)
	var ypose := {}
	_hand_offset(ypose, "left_hand", LHAND_READY)
	_hand_offset(ypose, "right_hand", Vector3(38.0, 24.0, 50.0))
	_cast(s, 4, yesbi_p, -0.62, "beam", ypose, false)
	_ladle_hold(s, pot, _hand_w(s.art.models[4], "left_hand"), (s.art.models[4].global_basis.orthonormalized() * Vector3(0.15, 0.75, 0.65)).normalized())
	s.targets.append(POT_C + Vector3.UP * 0.31)

	# 去摆碗组：Bibi 捧碗、Banban 拿小勺去餐桌方向
	var bibi_p := Vector3(9.87, 0.46, 5.53)
	var ban_p := Vector3(9.73, 0.46, 4.54)
	_cast(s, 2, bibi_p, -1.25, "smile", Props.grasp(2, "soup"), true)
	_bowl(s, pot, 2, _mid_hands(s.art.models[2]), -1.25, 0.0, false, 0.92)
	_cast(s, 3, ban_p, -1.25, "beam", {"right_hand": Transform3D(Basis.IDENTITY, Vector3(-10.0, 24.0, 38.0))}, true)
	_teaspoon_paw(s, s.art.models[3], "right", Vector3(0.1, 0.6, 0.8), 1.1)

	# 去挂星组离开树下的礼盒，从壁炉前往厨房看。
	var bobo_p := Vector3(11.41, 0.46, 3.49)
	var nobi_p := Vector3(11.35, 0.46, 4.54)
	_cast(s, 1, bobo_p, -PI * 0.5, "smile", {
		"right_hand": Transform3D(Basis.IDENTITY, Vector3(8.0, 2.0, 14.0)),
		"head": Transform3D(Basis(Vector3.UP, 0.22), Vector3.ZERO),
	}, true)
	_cast(s, 0, nobi_p, -PI * 0.5, "beam", {
		"left_hand": Transform3D(Basis.IDENTITY, Vector3(8.0, 2.0, 14.0)),
		"right_hand": Transform3D(Basis.IDENTITY, Vector3(-10.0, 26.0, 42.0)),
		"head": Transform3D(Basis(Vector3.UP, -0.25), Vector3.ZERO),
	}, true)
	_shot(s, "divide", Vector3(7.12, 2.46, 4.66), Vector3(10.86, 1.22, 4.61), 58.0, Vector3(11.7, 1.35, 4.3), 0.0)

# outside_spoon 门口反打：只摆门口这一对（不摆 booster 上的 Yesbi，避免近景反打出画）
# kitchen 行 1/2/4：Nobi 与 Bibi（Nobi 拿木勺），cook 行 2/4：Nobi 与 Banban 端空碗。
static func _kitchen_outside(s, d, pot) -> void:
	s.place(12.4, 3.7, 2.1, 1.52, 1.08, 0.0)
	_show_cooker(s, pot, true, false)
	_lid_at(s, pot, LID_REST, 1.0)

	# 站在同一排，给中间的木勺留出空间。
	var a_xz := Vector2(11.99, 3.38)
	var b_xz := Vector2(13.05, 3.45) if s.current == "cook" else Vector2(13.16, 3.33)
	var pa := Vector3(a_xz.x, s.sim.nav.ground(1, a_xz), a_xz.y)
	var pb := Vector3(b_xz.x, s.sim.nav.ground(1, b_xz), b_xz.y)
	# 镜头在南（z≈5.8），让两人大体面向镜头偏室内
	var yaw_a := 0.33
	var yaw_b := -0.365

	if s.current == "kitchen":
		# kitchen 1/2/4：Nobi(左) 拿木勺，Bibi(右)
		var np := {}
		_hand_offset(np, "left_hand", Vector3(8.0, 6.0, 20.0))
		var nface := "shy" if s.line == 1 else ("grin" if s.line == 4 else "smile")
		if s.line == 1:
			_hand_offset(np, "right_hand", Vector3(-16.0, 14.0, 38.0)) # 把勺子拿出来递一点
		else:
			_hand_offset(np, "right_hand", Vector3(14.0, 6.0, 18.0))
		var m_n := _cast(s, 0, pa, yaw_a, nface, np, true)
		var ldir_w := (m_n.global_basis.orthonormalized() * Vector3(0.35, 0.62, 0.7)).normalized()
		_ladle_hold(s, pot, _hand_w(m_n, "right_hand"), ldir_w)

		var bp := {}
		_hand_offset(bp, "left_hand", Vector3(14.0, 8.0, 24.0))
		var bface := "beam" if s.line == 2 else "smile"
		if s.line == 2:
			_hand_offset(bp, "left_hand", Vector3(11.0, 18.0, 42.0)) # Bibi 举起小勺
		else:
			_hand_offset(bp, "right_hand", Vector3(-10.0, 8.0, 22.0))
		_cast(s, 2, pb, yaw_b, bface, bp, true)
		# Bibi 爪前小木勺/空手比划：line 2 拿小木勺强调“只有四把勺”
		if s.line == 2:
			_teaspoon_paw(s, s.art.models[2], "left", Vector3(-0.17, 0.87, 0.42), 1.12)
		s.targets.append(pa + Vector3.UP * 0.5)
		s.targets.append(pb + Vector3.UP * 0.5)
	else:
		# cook 2/4：Nobi 与 Banban 端空碗在门口探头
		var np: Dictionary = Props.grasp(0, "soup")
		var bp: Dictionary = Props.grasp(3, "soup")
		var nface := "sparkle" if s.line == 2 else "huffy"
		var bface := "beam"
		var pb_use := pb
		if s.line == 4:
			# Banban 说话时往旁边挤，Nobi 斜眼
			pb_use += Vector3(0.05, 0.0, -0.04)
			_hand_offset(bp, "right_hand", Vector3(-40.0, 18.0, 24.0))
			bface = "beam"
		var m_n := _cast(s, 0, pa, yaw_a, nface, np, true)
		var m_b := _cast(s, 3, pb_use, yaw_b, bface, bp, true)
		_bowl(s, pot, 0, _mid_hands(m_n), yaw_a, 0.0, false, 0.94)
		_bowl(s, pot, 3, _mid_hands(m_b), yaw_b, 0.0, false, 0.94)
		s.targets.append(pa + Vector3.UP * 0.5)
		s.targets.append(pb + Vector3.UP * 0.5)

	_shot_host(s, "outside_spoon", EYE_OUTSIDE, AIM_OUTSIDE, LENS_OUTSIDE)

# whole_stove 厨房全景：line 0（kitchen）三人组；line 3（cook）锅边 Yesbi 磕汤 + 端碗两人
static func _kitchen_whole(s, d, pot) -> void:
	s.place(13.2, 4.2, 2.37, 1.95, 1.58, 0.0)
	_show_cooker(s, pot, true, false)
	_lid_at(s, pot, LID_REST, 1.0)
	var yesbi_p := Vector3(14.18, YESBI_FOOT_Y, 4.12)

	if s.current == "kitchen" and s.line == 0:
		# kitchen line 0（已实测 whole_stove 机位：Yesbi、Nobi(12.05,3.95)、Bibi(13.0,3.5) 头距 ~217px 全在画面安全区）
		var yp := {}
		_hand_offset(yp, "left_hand", LHAND_POT_SIDE)
		_hand_offset(yp, "right_hand", Vector3(52.0, 24.0, 60.0))
		_cast(s, 4, yesbi_p, -0.55, "beam", yp, false)

		var np := {}
		# Nobi 藏勺在身后（木勺在她右爪背后）
		_hand_offset(np, "left_hand", Vector3(14.0, -6.0, -28.0))
		_hand_offset(np, "right_hand", Vector3(-14.0, -4.0, -28.0))
		var m_n := _cast(s, 0, Vector3(12.02, 0.46, 3.42), 0.55, "wink", np, true)
		_ladle_hold(s, pot, _hand_w(m_n, "right_hand"), (m_n.global_basis.orthonormalized() * Vector3(-0.45, 0.45, -0.55)).normalized())

		_cast(s, 2, Vector3(13.04, 0.46, 2.57), -0.2, "smile", Props.grasp(2, "soup"), true)
		_bowl(s, pot, 2, _mid_hands(s.art.models[2]), -0.2, 0.0, false, 0.96)
		s.targets.append(POT_C + Vector3.UP * 0.31)
	else:
		# 从操作台西侧露出端碗的两只。
		var yp := {}
		var tap_wave := 0.3 if s.low else maxf(0.0, sin(s.age * 8.0)) * Motion.band(s.age, 0.0, 0.2, 1.8, 2.4)
		_hand_offset(yp, "left_hand", LHAND_RIM1.lerp(LHAND_READY, clampf(tap_wave * 1.4, 0.0, 1.0)))
		_hand_offset(yp, "right_hand", Vector3(22.0, 12.0, 34.0))
		var m_y := _cast(s, 4, yesbi_p, -0.25, "smile", yp, false)
		_ladle_strike(s, pot, _hand_w(m_y, "left_hand"), RIM_HIT_1.lerp(RIM_HIT_1 + Vector3(0, 0.11, -0.02), tap_wave))

		_cast(s, 0, Vector3(12.09, 0.46, 3.50), 0.62, "wink", Props.grasp(0, "soup"), true)
		_bowl(s, pot, 0, _mid_hands(s.art.models[0]), 0.62, 0.0, false, 0.94)
		_cast(s, 3, Vector3(13.03, 0.46, 2.51), -0.1, "smile", Props.grasp(3, "soup"), true)
		_bowl(s, pot, 3, _mid_hands(s.art.models[3]), -0.1, 0.0, false, 0.94)
		s.targets.append(POT_C + Vector3.UP * 0.31)

	_shot_host(s, "whole_stove", EYE_WHOLE, AIM_WHOLE, LENS_WHOLE)

# chef 锅边近景（Yesbi 说话：kitchen 3/5、cook 5）：只摆 Yesbi 在锅边示范/说话
static func _kitchen_chef(s, d, pot) -> void:
	s.place(14.12, 4.6, 1.98, 2.65, 2.06, 0.0)
	_show_cooker(s, pot, true, false)
	# 此近景下 ladle 在 Yesbi 左爪，锅盖放在旁边台面可见处（岛台西北内沿若离机位远也不影响）
	_lid_at(s, pot, LID_REST, 1.0)
	var yesbi_p := Vector3(14.18, YESBI_FOOT_Y, 4.12)
	var yp := {}
	var yface := "smile"
	var do_strike := false
	var strike_target := RIM_HIT_1 + Vector3(0, 0.08, 0)

	if s.current == "kitchen" and s.line == 3:
		# “那你怎么已经来三趟了？”左爪持勺，右手无奈比划
		_hand_offset(yp, "left_hand", LHAND_POT_SIDE)
		_hand_offset(yp, "right_hand", Vector3(38.0, 20.0, 42.0))
		yface = "huffy"
		do_strike = false
	elif s.current == "kitchen" and s.line == 5:
		# “Nobi，你先把搭在这上面的脚拿下去。”左爪持勺，右手指向 Nobi 方向
		_hand_offset(yp, "left_hand", LHAND_POT_SIDE)
		_hand_offset(yp, "right_hand", Vector3(50.0, 18.0, 50.0))
		yface = "huffy"
	else:
		# cook line 5 示范“两下锅沿，再一下锅盖”
		var phase := 0.5 if s.low else fposmod(s.age, 3.2)
		if phase < 1.6:
			var k := 0.35 if s.low else (0.5 + 0.5 * sin(phase * TAU * 0.95))
			_hand_offset(yp, "left_hand", LHAND_RIM1.lerp(LHAND_READY, k * 0.65))
			strike_target = RIM_HIT_1 + Vector3(0, 0.05 + 0.07 * k, -0.02)
		else:
			_hand_offset(yp, "left_hand", LHAND_LID.lerp(LHAND_READY, 0.35))
			strike_target = LID_HIT + Vector3(0, 0.06, -0.02)
		yface = "beam"
		do_strike = true

	var m_y := _cast(s, 4, yesbi_p, -0.22, yface, yp, false)
	if do_strike:
		_ladle_strike(s, pot, _hand_w(m_y, "left_hand"), strike_target)
	else:
		_ladle_hold(s, pot, _hand_w(m_y, "left_hand"), (m_y.global_basis.orthonormalized() * Vector3(0.2, 0.65, 0.7)).normalized())
	s.targets.append(POT_C + Vector3.UP * 0.31)
	_shot_host(s, "chef", EYE_CHEF, AIM_CHEF, LENS_CHEF)

static func _tree_lines(s, d, pot) -> void:
	# 从客厅这一侧拍树的西缘，窗帘和树冠都在演员身后。
	s.place(8.85, 2.35, 3.2, 1.5, 1.05, 0.0)
	pot.booster.show()
	pot.booster.position = Vector3(8.83, 0.52, 2.33)
	pot.booster.scale = Vector3(0.72, 0.62, 0.68)
	pot.booster.rotation = Vector3.ZERO
	pot.cooker.hide()
	pot.ladle.hide()

	var nobi_p: Vector3 = pot.booster.position + Vector3.UP * (0.47 * 0.62 + 0.003)
	var bobo_p := Vector3(7.85, 0.52, 2.59)
	var n_yaw := 1.11 if s.line == 0 else .89

	var bp := {}
	_hand_offset(bp, "right_hand", Vector3(18.0, 22.0, 48.0))
	_hand_offset(bp, "left_hand", Vector3(8.0, 10.0, 28.0))
	var bface := "smile"
	var b_yaw := 1.14
	if s.line == 1:
		bface = "worry"
		_hand_offset(bp, "right_hand", Vector3(24.0, 26.0, 50.0))
		b_yaw = 1.21
	_cast(s, 1, bobo_p, b_yaw, bface, bp, true)

	var np := {}
	var m_n: Node3D
	if s.line == 0:
		_hand_offset(np, "right_hand", Vector3(-4.0, 34.0, 54.0))
		_hand_offset(np, "left_hand", Vector3(15.0, 29.0, 65.0))
		m_n = _cast(s, 0, nobi_p, n_yaw, "beam", np, false)
	else:
		_hand_offset(np, "right_hand", Vector3(-2.0, 30.0, 52.0))
		_hand_offset(np, "left_hand", Vector3(12.0, 26.0, 61.0))
		var tug_hop := 0.0 if s.low else -0.018 * absf(sin(s.age * 8.0))
		m_n = _cast(s, 0, nobi_p, n_yaw, "huffy", np, false, tug_hop)

	var star_n := _own(s, "star_or")
	var twig_n := _own(s, "twig")
	var paw_r := _hand_w(m_n, "left_hand")
	var branch_pt := Vector3(9.29, 1.115, 2.65)
	var inward := Vector3(10.38 - branch_pt.x, 0.0, 1.79 - branch_pt.z).normalized()
	var twig_yaw := atan2(-inward.x, -inward.z)
	_place(twig_n, branch_pt + Vector3(0, 0.07, 0) - inward * 0.02, twig_yaw, Vector3(1.33, 1.33, 2.76), -0.12)
	if s.line == 0:
		_place(star_n, paw_r + Vector3(.103, .046, .05), .47, Vector3.ONE * 1.30, -0.1)
	else:
		_place(star_n, branch_pt + Vector3(0, 0.02, 0.02), 0.4, Vector3.ONE * 1.30, 0.06)
		s.targets.append(branch_pt)
	s.targets.append(paw_r)
	_shot(s, "cook_tree", Vector3(10.37, 1.92, 4.93), Vector3(8.78, 1.27, 2.35), 39.0)

# ---------------------------------------------------------------------------
# pot：得等最后一下（宿主 pot 机位 EYE_POT/AIM_POT/LENS_POT）
# 门边偷看落点经实测：Nobi (12.0, 0.46, 3.7) yaw=PI/2 头 px≈(150,473) 不被岛台/墙挡；
# 右爪 origin.z 在 20（碗被岛台挡住）与 -40（碗伸到左侧可见空档）之间变化实现“冒出半碗→缩回留耳”。
# ---------------------------------------------------------------------------
static func _pot(s, d, pot) -> void:
	s.place(14.1, 4.63, 2.4, 2.8, 2.05, 0.0)
	var beats = d.beats
	var cnt: int = beats.count
	var since: float = maxf(0.0, beats.since)
	var tap := 0.0 if s.low else clampf(since / 0.33, 0.0, 1.0)

	var lid_on_pot := cnt >= 2
	if lid_on_pot:
		_show_cooker(s, pot, true, true)
		var drop := 0.0
		if cnt == 2 and since < 0.2 and not s.low:
			drop = (1.0 - smoothstep(0.0, 0.2, since)) * 0.14
		_lid_at(s, pot, LID_ON + Vector3(0, drop, 0), 1.0)
	else:
		_show_cooker(s, pot, true, false)
		_lid_at(s, pot, LID_REST, 1.0)

	var lvec := LHAND_READY
	var strike_target := POT_C + Vector3(-0.12, 0.304, -0.23)
	var yface := "beam"
	if cnt == 0:
		lvec = LHAND_RIM1.lerp(LHAND_READY, 0.55)
		strike_target = RIM_HIT_1 + Vector3(0, 0.1, -0.02)
	elif cnt == 1:
		lvec = LHAND_RIM1.lerp(LHAND_READY, tap)
		strike_target = RIM_HIT_1.lerp(RIM_HIT_1 + Vector3(0.03, 0.13, -0.03), tap)
		yface = "smile"
	elif cnt == 2:
		var w: float = 1.0 if s.low else smoothstep(0.05, 0.36, since)
		lvec = LHAND_RIM2.lerp(LHAND_LID.lerp(LHAND_READY, 0.3), w)
		strike_target = RIM_HIT_2.lerp(LID_HIT + Vector3(0, 0.1, -0.02), w)
		if s.low:
			lvec = LHAND_RIM2.lerp(LHAND_LID, 0.35)
			strike_target = LID_HIT + Vector3(0, 0.06, -0.02)
		yface = "beam"
	else:
		lvec = LHAND_LID.lerp(LHAND_READY, tap)
		strike_target = LID_HIT.lerp(LID_HIT + Vector3(0.0, 0.14, -0.03), tap)
		yface = "laugh" if (s.low or since < 0.9) else "beam"

	var yp := {}
	_hand_offset(yp, "left_hand", lvec)
	_hand_offset(yp, "right_hand", Vector3(24.0, 10.0, 32.0))
	var m_yesbi := _cast(s, 4, Vector3(14.18, YESBI_FOOT_Y, 4.12), YESBI_YAW_POT, yface, yp, false)
	_ladle_strike(s, pot, _hand_w(m_yesbi, "left_hand"), strike_target)

	# 听到敲锅声的门边反应
	if cnt == 1:
		# 第一下：只探耳朵/头（碗还没探出来）
		_nobi_pot_peek(s, pot, 0.0, false, face_react("wow", "beam", since, s.low))
	elif cnt == 2:
		var bowl_out := 0.85 if s.low else smoothstep(0.0, 0.45, since) * (1.0 - smoothstep(1.8, 6.5, since))
		_nobi_pot_peek(s, pot, bowl_out, true, face_react("beam", "smile", since, s.low))
		# Banban 在 Nobi 北侧门洞里跟着探头（实测 px≈(333,415)，与 Nobi(150,473) 距约 192px）
		var bz_v := Vector3(12.1, 0.46, 2.8)
		_cast(s, 3, bz_v, 0.9, face_react("stunned", "sparkle", since, s.low), {}, true)
	elif cnt >= 3:
		# 锅盖响了：Nobi、Banban、Bibi、Bobo 四个声音一起答应（实测位置组合头距 ~196px 均在安全区）
		var cheer_t := 0.0 if s.low else since
		var fade_c := 1.0 - smoothstep(0.25, 0.46, cheer_t)
		_cheer_person(s, pot, 0, Vector3(11.2, 0.46, 2.7), 0.6, "laugh", 0.025 * absf(sin(cheer_t * 10.0)) * fade_c, true)
		_cheer_person(s, pot, 3, Vector3(12.0, 0.46, 3.9), 0.55, "joy", 0.02 * absf(sin(cheer_t * 10.0 + 1.0)) * fade_c, false)
		_cheer_person(s, pot, 2, Vector3(12.2, 0.46, 2.7), 0.4, "beam", 0.02 * absf(sin(cheer_t * 10.0 + 2.0)) * fade_c, false)
		_cheer_person(s, pot, 1, Vector3(13.2, 0.46, 3.1), 0.3, "laugh", 0.02 * absf(sin(cheer_t * 10.0 + 3.0)) * fade_c, false)

	s.targets.append(strike_target)
	s.targets.append(POT_C + Vector3(0, 0.3, -0.1))
	s.targets.append(LID_ON + Vector3(0, 0.08, 0) if lid_on_pot else LID_REST)
	s.targets.append(_hand_w(m_yesbi, "left_hand"))

	# pot 段保持同一 line_color="pot"（宿主 pot 分支不覆盖 line_color，所以宿主与回退镜头一致）
	s.line_color = "pot"
	s.aim_at(EYE_POT, AIM_POT, LENS_POT)

static func face_react(a: String, b: String, since: float, low: bool) -> String:
	if low:
		return b
	return a if since < 0.35 else b

static func _nobi_pot_peek(s, pot, bowl_out: float, with_bowl: bool, face: String) -> void:
	var pos := Vector3(12.0, 0.46, 3.7)
	var p := {}
	_hand_offset(p, "left_hand", Vector3(12.0, 6.0, 18.0))
	# yaw=PI/2 时右爪 pose.z 大（+20）往岛台后伸（被挡=收回），小（-40）往门口可见侧探出
	var rz: float = lerpf(20.0, -40.0, clampf(bowl_out, 0.0, 1.0)) if with_bowl else 0.0
	p["right_hand"] = Transform3D(Basis.IDENTITY, Vector3(6.0, 10.0, rz))
	p["head"] = Transform3D(Basis(Vector3.UP, 0.12) * Basis(Vector3.BACK, -0.08), Vector3.ZERO)
	var m := _cast(s, 0, pos, PI * 0.5, face, p, true)
	if with_bowl:
		var paw_r := _hand_w(m, "right_hand")
		var bowl_pos := paw_r + Vector3(0.02, 0.05, 0.0)
		_bowl(s, pot, 0, bowl_pos, 0.3, 0.0, false, 0.9)
		s.targets.append(bowl_pos)
	s.targets.append(m.position + Vector3(0, 0.6, 0.0))

static func _cheer_person(s, pot, who: int, pos: Vector3, yaw: float, face: String, hop: float, with_bowl: bool) -> void:
	var p: Dictionary = Props.grasp(who, "soup") if with_bowl else {}
	if not with_bowl:
		_hand_offset(p, "right_hand", Vector3(10.0, 34.0, 26.0))
		_hand_offset(p, "left_hand", Vector3(-10.0, 30.0, 24.0))
	var m := _cast(s, who, pos, yaw, face, p, true, hop)
	if with_bowl:
		_bowl(s, pot, who, _mid_hands(m), yaw, -0.12, true, 0.95)
	s.targets.append(m.position + Vector3.UP * 0.5)

# ---------------------------------------------------------------------------
# 餐桌工具与房间桌面设置
# ---------------------------------------------------------------------------
static func _seat_pos(i: int) -> Vector3:
	var ci: int = CHAR_SEAT[i]
	var v: Vector2 = SEAT_XZ[ci]
	return Vector3(v.x, SEAT_H[ci] + 0.009 - 0.028, v.y)

static func _on_table_dir(dir_xz: Vector2, r := 0.40) -> Vector3:
	var d := dir_xz.normalized()
	return Vector3(TABLE_CENTER.x + d.x * r, TABLE_TOP + 0.08, TABLE_CENTER.y + d.y * r)

static func _seat_bowl_spot(i: int) -> Vector3:
	var ci: int = CHAR_SEAT[i]
	var v: Vector2 = SEAT_XZ[ci]
	var dir := (v - TABLE_CENTER).normalized()
	return Vector3(TABLE_CENTER.x + dir.x * 0.425, TABLE_TOP + 0.071, TABLE_CENTER.y + dir.y * 0.425)

static func _seat_yaw(i: int, eye: Vector3, toward := Vector3.INF, toward_w := 0.25) -> float:
	var ci: int = CHAR_SEAT[i]
	var v: Vector2 = SEAT_XZ[ci]
	var to_cam := atan2(eye.x - v.x, eye.z - v.y)
	if toward == Vector3.INF:
		toward = Vector3(TABLE_CENTER.x, 0, TABLE_CENTER.y)
	var to_t := atan2(toward.x - v.x, toward.z - v.y)
	return lerp_angle(to_cam, to_t, toward_w)

static func _sit_pose(i: int, hold_soup := true) -> Dictionary:
	var p: Dictionary = Props.grasp(i, "soup") if hold_soup else {}
	for side in ["left", "right"]:
		p[side + "_foot"] = Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0, -4, 22))
	return p

static func _table_room_setup(s) -> void:
	if is_instance_valid(s.art.rooms):
		var served: Node3D = s.art.rooms.get_node_or_null("Served")
		var table: Node3D = s.art.rooms.get_node_or_null("Table")
		if served:
			served.visible = false
		if table:
			table.visible = true

static func _table_shot_cam(s, group: String) -> void:
	match group:
		"five_stools":
			_shot_host(s, "five_stools", EYE_5STOOL, AIM_5STOOL, LENS_5STOOL)
		"second_bowl":
			_shot_host(s, "second_bowl", EYE_2BOWL, AIM_2BOWL, LENS_2BOWL)
		_:
			_shot_host(s, "give", EYE_GIVE, AIM_GIVE, LENS_GIVE)

# Bibi 靠着凳沿向画面右侧让开。捧碗的两爪随上身一起倾斜，脚仍落在凳面上。
static func _lean_bibi(m, pose: Dictionary, right: Vector3) -> void:
	var lean := Basis(Vector3.UP.cross(right), 0.31)
	for part in ["body", "head", "tail", "left_hand", "right_hand"]:
		var joint: Transform3D = pose.get(part, Transform3D.IDENTITY)
		var pivot: Vector3 = m.BASE[part]
		pose[part] = Transform3D(lean * joint.basis, lean * (pivot + joint.origin) - pivot)
	for foot in ["left_foot", "right_foot"]:
		pose[foot].origin += right * 9.0

# 只把当帧镜头里出现的角色摆上桌（未摆的角色由 stage.paint 尾部自动 hide，不会卡在画面下沿）
static func _meal_common_place(s, pot, show_ids: Array, faces: Dictionary, poses: Dictionary, eye: Vector3, yaw_map: Dictionary) -> Dictionary:
	var models := {}
	for i in show_ids:
		var yaw_i: float = float(yaw_map.get(i, _seat_yaw(i, eye)))
		var seat := _seat_pos(i)
		var pose: Dictionary = poses.get(i, _sit_pose(i, false))
		if eye == EYE_5STOOL and i in [2, 3]:
			var right := Vector3.UP.cross(eye - AIM_5STOOL).normalized()
			seat += right * (0.16 if i == 2 else -0.07)
			if i == 2:
				_lean_bibi(s.art.models[i], pose, Basis(Vector3.UP, -yaw_i) * right)
		models[i] = _cast(s, i, seat, yaw_i, str(faces.get(i, "smile")), pose, false)
	return models

# ---------------------------------------------------------------------------
# meal
# ---------------------------------------------------------------------------
static func _meal(s, d, pot) -> void:
	_table_room_setup(s)
	s.place(7.72, 6.46, 3.14, 2.65, 1.05, 0.48)
	var group := _table_shot_group(s)
	var eye := EYE_GIVE
	if group == "five_stools":
		eye = EYE_5STOOL
	elif group == "second_bowl":
		eye = EYE_2BOWL

	var line_n: int = s.line
	var is_choice: bool = (str(d.action) == "bowl" and not d.talking)
	if is_choice:
		line_n = 8

	if group == "second_bowl":
		# second_bowl 中景只放 Nobi(0)@C3 与 Bobo(1)@C1（实测头 px≈(479,381)/(881,310)），碗全程在两人爪间/桌边交接
		_meal_second_bowl_lines(s, d, pot, eye)
		return

	# five_stools（meal 0/1 或 speaker=3）全员五席；give（meal 2/3/8）说话人都是 Nobi/Bobo，放 [0,1,3] 三人避免 C2/C4 前排压小屏字幕
	var show_ids: Array = [0, 1, 2, 3, 4] if group == "five_stools" else [0, 1, 3]
	var faces := {0: "smile", 1: "smile", 2: "savor", 3: "beam", 4: "smile"}
	var poses := {
		0: _sit_pose(0, false),
		1: _sit_pose(1, true),
		2: _sit_pose(2, true),
		3: _sit_pose(3, false),
		4: _sit_pose(4, false),
	}
	var place_table := true
	var spot_b1 := _on_table_dir(Vector2(8.0 - TABLE_CENTER.x, 5.67 - TABLE_CENTER.y), 0.41)
	var table_pos := spot_b1
	var holder_a := 1
	var holder_b := -1
	var mix_u := 0.0

	match line_n:
		0:
			place_table = true
			table_pos = spot_b1
			faces[1] = "beam"
		1:
			place_table = false
			holder_a = 1
			var offer := 1.0 if s.low else smoothstep(0.12, 0.84, s.age)
			_mix_hand(poses[3], "left_hand", Vector3(6, 0, 15), Vector3(17, 3, 47), offer)
			faces[3] = "beam"
		2:
			place_table = false
			holder_a = 1
			faces[1] = "beam"
			faces[0] = "sparkle"
			# line 2 speaker=1 -> give 镜头（show_ids 不含 Bibi）
		3:
			place_table = true
			table_pos = _on_table_dir(Vector2(-0.2, -1.0), 0.40)
			_hand_offset(poses[0], "right_hand", Vector3(-26.0, 22.0, 44.0))
			_hand_offset(poses[0], "left_hand", Vector3(26.0, 4.0, 22.0))
			faces[0] = "smug"
		8:
			place_table = false
			holder_a = 1
			holder_b = 0
			mix_u = 0.28
			faces[0] = "shy"
			faces[3] = "smile"

	# meal:8 明确摆出 Nobi 面前的空碗（“你这只碗怎么空了？”）
	if line_n == 8:
		_bowl(s, pot, 0, _seat_bowl_spot(0), 0.0, 0.0, false, 1.0)
		s.targets.append(_seat_bowl_spot(0))

	if line_n in [2, 3] and not is_choice and 3 in show_ids and group == "five_stools":
		poses[3] = _sit_pose(3, true)
		_hand_offset(poses[3], "left_hand", Vector3(36.0, 20.0, 46.0))
		_hand_offset(poses[3], "right_hand", Vector3(-36.0, 20.0, 46.0))
		faces[3] = "smug"

	# 桌面个人碗：five_stools 摆满（Bobo 碗位留给共享流程），give 只摆 meal:8 的空碗
	for i in 5:
		if i == 1:
			continue
		if group == "give":
			continue # give 镜头紧凑，桌面只放共享碗与手中碗（meal:8 空碗上面已单独摆）
		var spot := _seat_bowl_spot(i)
		if i == 3:
			# 碗放到另一只爪前，露出木勺的轮廓。
			spot += Vector3(-.055, 0, .23)
		_bowl(s, pot, i, spot, 0.0, 0.0, not (i == 0 and is_choice), 1.0)

	var yaw_map := {}
	for i in show_ids:
		var target_to := Vector3.INF
		var tw := 0.22
		if i == 0 and line_n in [2, 8]:
			target_to = _seat_pos(1)
			tw = 0.32
		elif i == 1 and line_n == 8:
			target_to = _seat_bowl_spot(0)
			tw = 0.32
		elif i == 1 and line_n == 3:
			target_to = _seat_pos(0)
			tw = 0.3
		yaw_map[i] = _seat_yaw(i, eye, target_to, tw)
	if 4 in show_ids and line_n == 0:
		poses[4] = _sit_pose(4, false)
		_hand_offset(poses[4], "right_hand", Vector3(12.0, 30.0, 38.0))

	var models := _meal_common_place(s, pot, show_ids, faces, poses, eye, yaw_map)

	if 2 in models:
		_bowl(s, pot, 2, _mid_hands(models[2]), models[2].rotation.y, -0.06, true, 0.95)
	if 3 in models:
		if line_n == 1:
			_teaspoon_paw(s, models[3], "left", Vector3(-.79, .44, .63), 1.92)
		elif line_n in [2, 3] and not is_choice:
			_bowl(s, pot, 3, _mid_hands(models[3]) + Vector3(0, 0.05, 0), models[3].rotation.y, -0.32, false, 0.92)

	var shared_node := _own(s, "soup")
	var shared_pos := table_pos
	var shared_yaw := 0.2
	if not place_table:
		var ma: Node3D = models[holder_a]
		var pa := _mid_hands(ma)
		shared_pos = pa + Vector3(sin(ma.rotation.y), 0, cos(ma.rotation.y)) * 0.015
		shared_yaw = ma.rotation.y
		if holder_b >= 0 and models.has(holder_b):
			shared_pos = shared_pos.lerp(_mid_hands(models[holder_b]), mix_u * 0.85)
	_place(shared_node, shared_pos, shared_yaw, Vector3.ONE, 0.0)
	s.targets.append(shared_pos)

	var star_table := _own(s, "toast_star")
	_place(star_table, Vector3(TABLE_CENTER.x + 0.06, TABLE_TOP + 0.088, TABLE_CENTER.y + 0.08), 0.4, Vector3.ONE * 0.92, -PI * 0.5 + 0.18)

	_table_shot_cam(s, group)

# second_bowl 机位（meal 4~7）：Nobi(0) 与 Bobo(1) 两人递碗特写（只摆 0、1，碗在两人爪间）
static func _meal_second_bowl_lines(s, d, pot, eye: Vector3) -> void:
	var line_n: int = s.line
	var faces := {0: "beam", 1: "smile"}
	var poses := {0: _sit_pose(0, false), 1: _sit_pose(1, true)}
	var mix_u := 0.24
	match line_n:
		4:
			# Bobo 端给她，Nobi 卷袖
			mix_u = 0.26
			_hand_offset(poses[0], "left_hand", Vector3(24.0, 16.0, 46.0))
			_hand_offset(poses[0], "right_hand", Vector3(34.0, 26.0, 44.0))
			faces[0] = "beam"
		5:
			mix_u = 0.22
			_hand_offset(poses[0], "right_hand", Vector3(-24.0, 22.0, 48.0))
			faces[0] = "taunt"
			faces[1] = "wink"
		6:
			mix_u = 0.18
			faces[1] = "wow"
			faces[0] = "beam"
		_:
			mix_u = 0.18
			faces[0] = "wink"

	var nobi_yaw := _seat_yaw(0, eye, _seat_pos(1), 0.3)
	var bobo_yaw := _seat_yaw(1, eye, _seat_pos(0), 0.25)
	poses[0]["head"] = Transform3D(Basis(Vector3.RIGHT, 0.04), Vector3.ZERO)
	var m_n := _cast(s, 0, _seat_pos(0), nobi_yaw, str(faces[0]), poses[0], false)
	var m_b := _cast(s, 1, _seat_pos(1), bobo_yaw, str(faces[1]), poses[1], false)

	var shared_node := _own(s, "soup")
	var pa := _mid_hands(m_b)
	var pb := _mid_hands(m_n)
	var shared_pos := pa.lerp(pb, mix_u)
	_place(shared_node, shared_pos, m_b.rotation.y, Vector3.ONE, 0.0)
	s.targets.append(shared_pos)
	s.targets.append(m_n.position + Vector3(0, 0.45, 0))
	s.targets.append(m_b.position + Vector3(0, 0.45, 0))
	_table_shot_cam(s, "second_bowl")

# ---------------------------------------------------------------------------
# bowl
# ---------------------------------------------------------------------------
static func _bowl_seg(s, d, pot) -> void:
	_table_room_setup(s)
	s.place(7.72, 6.46, 3.14, 2.65, 1.05, 0.48)
	var group := _table_shot_group(s)
	var eye := EYE_GIVE if group != "five_stools" else EYE_5STOOL
	var choice: int = s.sim.days.tale.bowl
	if choice != 0:
		choice = 1
	var line_n: int = s.line

	# five_stools 只出现在 line 2（speaker=3 Banban）：全员五席 + Banban 动作（choice0 指盘星 / choice1 举星）
	# give 出现在 line 0、1：摆 Nobi/Bobo/Banban（说话人 0/1 都在画面内，前排不压字幕）
	var show_ids: Array = [0, 1, 2, 3, 4] if group == "five_stools" else [0, 1, 3]
	var faces := {0: "shy", 1: "smile", 2: "savor", 3: "sparkle", 4: "smile"}
	var poses := {
		0: _sit_pose(0, false),
		1: _sit_pose(1, true),
		2: _sit_pose(2, true),
		3: _sit_pose(3, false),
		4: _sit_pose(4, false),
	}
	var holder_a := 1
	var holder_b := -1
	var mix_u := 0.0
	var place_table := false
	var table_pos := Vector3(7.86, TABLE_TOP + 0.08, 6.06)

	if choice == 0:
		holder_a = 1
		if line_n == 0:
			faces[0] = "shy"
			_hand_offset(poses[0], "right_hand", Vector3(-28.0, 18.0, 38.0))
		elif line_n == 1:
			place_table = true
			faces[1] = "smug"
			faces[0] = "wink"
	else:
		holder_a = 0
		if line_n == 0:
			faces[0] = "savor"
			_hand_offset(poses[0], "left_hand", Vector3(36.0, 12.0, 48.0))
			_hand_offset(poses[0], "right_hand", Vector3(-36.0, 12.0, 48.0))
		elif line_n == 1:
			holder_a = 0
			holder_b = 1
			mix_u = 0.5
			poses[1] = _sit_pose(1, true)
			faces[1] = "smug"
			faces[0] = "wink"

	if line_n == 2:
		poses[3] = {}
		if choice == 0:
			_hand_offset(poses[3], "right_hand", Vector3(-20.0, 22.0, 54.0))
			_hand_offset(poses[3], "left_hand", Vector3(8.0, 4.0, 20.0))
			faces[3] = "sparkle"
		else:
			_hand_offset(poses[3], "right_hand", Vector3(-12.0, 38.0, 46.0))
			_hand_offset(poses[3], "left_hand", Vector3(10.0, 12.0, 26.0))
			faces[3] = "beam"
		faces[0] = "beam" if choice == 0 else "smile"
		faces[1] = "smile"

	# 桌面个人碗：five_stools 摆非手中碗；give 紧凑镜头只摆手中与共享碗
	if group == "five_stools":
		_bowl(s, pot, 0, _seat_bowl_spot(0), 0.0, 0.0, false, 1.0)
		_bowl(s, pot, 1, _seat_bowl_spot(1), 0.0, 0.0, true, 1.0)
		_bowl(s, pot, 4, _seat_bowl_spot(4), 0.0, 0.0, true, 0.95)

	var yaw_map := {}
	for i in show_ids:
		var target_to := Vector3.INF
		var tw := 0.2
		if line_n == 2:
			target_to = Vector3(TABLE_CENTER.x + 0.06, 1.0, TABLE_CENTER.y + 0.08)
			tw = 0.38 if i == 3 else 0.26
		elif i == 0:
			target_to = _seat_pos(1)
			tw = 0.3
		elif i == 1 and choice == 1:
			target_to = _seat_pos(0)
			tw = 0.3
		yaw_map[i] = _seat_yaw(i, eye, target_to, tw)

	var models := _meal_common_place(s, pot, show_ids, faces, poses, eye, yaw_map)
	if 2 in models:
		_bowl(s, pot, 2, _mid_hands(models[2]), models[2].rotation.y, -0.06, true, 0.95)
	if 3 in models and line_n != 2 and group == "five_stools":
		_bowl(s, pot, 3, _seat_bowl_spot(3), 0.0, 0.0, true, 0.95)

	var shared_node := _own(s, "soup")
	var shared_pos := table_pos
	if not place_table:
		var ma: Node3D = models[holder_a]
		shared_pos = _mid_hands(ma) + Vector3(sin(ma.rotation.y), 0, cos(ma.rotation.y)) * 0.015
		if holder_b >= 0 and models.has(holder_b):
			shared_pos = shared_pos.lerp(_mid_hands(models[holder_b]), mix_u)
	var shared_yaw: float = float(models[holder_a].rotation.y) if not place_table else 0.2
	var shared_tilt := -0.12 if (choice == 1 and line_n == 0 and not s.low) else 0.0
	_place(shared_node, shared_pos, shared_yaw, Vector3.ONE, shared_tilt)
	s.targets.append(shared_pos)

	var star_table := _own(s, "toast_star")
	if line_n == 2 and choice == 1:
		var paw_b := _hand_w(models[3], "right_hand")
		_place(star_table, paw_b + Vector3(0, 0.02, 0), models[3].rotation.y, Vector3.ONE * 1.05, -0.3)
		s.targets.append(star_table.global_position)
	else:
		_place(star_table, Vector3(TABLE_CENTER.x + 0.06, TABLE_TOP + 0.088, TABLE_CENTER.y + 0.08), 0.4, Vector3.ONE * 0.92, -PI * 0.5 + 0.18)
		if line_n == 2 and choice == 0:
			s.targets.append(star_table.global_position)

	_table_shot_cam(s, group)

# ---------------------------------------------------------------------------
# star（star:0 scene cue，speaker=1 -> give 机位）
# ---------------------------------------------------------------------------
static func _star_seg(s, d, pot) -> void:
	_table_room_setup(s)
	s.place(7.72, 6.46, 3.14, 2.65, 1.05, 0.48)
	var eye := EYE_GIVE
	# give 机位放 Nobi(0)@C3、Bobo(1)@C1、Banban(3)@C0（三人全部在安全区）
	var bobo_pose := {}
	_hand_offset(bobo_pose, "right_hand", Vector3(-18.0, 32.0, 44.0))
	_hand_offset(bobo_pose, "left_hand", Vector3(24.0, 6.0, 28.0))
	var m_bobo := _cast(s, 1, _seat_pos(1), _seat_yaw(1, eye, _seat_pos(0), 0.3), "beam", bobo_pose, false)
	var nobi_pose := _sit_pose(0, false)
	_hand_offset(nobi_pose, "left_hand", Vector3(20.0, 18.0, 42.0))
	var m_nobi := _cast(s, 0, _seat_pos(0), _seat_yaw(0, eye, _seat_pos(1), 0.36), "sparkle", nobi_pose, false)
	var ban_pose := {}
	_hand_offset(ban_pose, "right_hand", Vector3(5.0, 14.0, 30.0))
	_cast(s, 3, _seat_pos(3), _seat_yaw(3, eye, _seat_pos(1), 0.28), "smile", ban_pose, false)

	var star_node := _own(s, "toast_star")
	var paw_b := _hand_w(m_bobo, "right_hand")
	var star_pos := paw_b + Vector3(0, 0.03, 0.02)
	_place(star_node, star_pos, m_bobo.rotation.y + 0.2, Vector3.ONE * 1.05, -0.35)
	s.targets.append(star_pos)
	s.targets.append(m_nobi.position + Vector3.UP * 0.55)
	s.targets.append(m_bobo.position + Vector3.UP * 0.55)
	_table_shot_cam(s, "give")
