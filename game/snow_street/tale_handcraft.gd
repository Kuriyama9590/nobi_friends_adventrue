extends RefCounted
## 12 月 24 日晚餐后手作（sewing）与 12 月 25 日树下互赠（parcels）互动演出（纯视觉层）。
## 入口：tale_stage 调用 static func pose(s)。只摆镜头内演员、道具与显示热区，
## 不改台词行、动作、计时、输入、玩法、存档与声音；s.low 收敛到同构图的完整静态画面。

const P = preload("res://snow_street/tale_presents.gd")

# 与 tale_feast 一致的餐桌与席位（桌面高 0.917）
const TABLE_C = Vector2(7.72, 6.46)
const TABLE_Y = 0.917
const SEAT_XZ = [Vector2(8.557, 6.46), Vector2(8.0, 5.67), Vector2(8.0, 7.25), Vector2(7.072, 6.034), Vector2(7.1, 6.868)]
const SEAT_H = [0.854, 0.854, 0.854, 0.893, 0.944]
const CHAR_SEAT = [3, 1, 2, 0, 4]

const BAG_BOTTOM_Y = -0.2035
const CRAYON_TIP_Z = 0.058
const ND_TIP_Z = 0.06
const ND_EYE_Z = -0.048
const ST_HANDLE_YAW = 0.15
const ST_STITCH_LOC = Vector3(0.05, 0.045, 0.05)
const ST_GRIP_LOCAL = Vector3(-0.04, 0.04, 0.008)
const ST_NEEDLE_LX = 50.0
const ST_NEEDLE_LZ = 32.0
const ST_H_MIN = -0.014
const ST_H_MAX = 0.052

static var _box_mesh: BoxMesh = null


# ---------------------------------------------------------------------------
# 基础造型与数学工具
# ---------------------------------------------------------------------------

static func _box(art, parent: Node3D, pos: Vector3, size: Vector3, hex: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	var n: MeshInstance3D = art.mesh_at(parent, _box_mesh, pos, size, hex)
	n.rotation = rot
	return n


static func _ball(art, parent: Node3D, pos: Vector3, size: Vector3, hex: String) -> MeshInstance3D:
	return art.mesh_at(parent, art.unit, pos, size, hex)


static func _cyl(art, parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, hex: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 18
	var n: MeshInstance3D = art.mesh_at(parent, cm, pos, Vector3.ONE, hex)
	n.rotation = rot
	return n


static func _torus(art, parent: Node3D, pos: Vector3, r_in: float, r_out: float, hex: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 20
	tm.ring_segments = 8
	var n: MeshInstance3D = art.mesh_at(parent, tm, pos, Vector3.ONE, hex)
	n.rotation = rot
	return n


static func _basis_z(dir: Vector3, up: Vector3 = Vector3.UP) -> Basis:
	var z = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.FORWARD
	var x = up.cross(z)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT.cross(z)
	if x.length_squared() < 1e-6:
		x = Vector3.FORWARD
	x = x.normalized()
	return Basis(x, z.cross(x).normalized(), z)


# 面向树前 +Z 相机的道具基准（避免先算相机再摆道具的循环依赖）
static func _front_b(tilt: float = 0.0, yaw: float = 0.0) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.10) * Basis(Vector3.BACK, tilt)


# 平放在桌面：局部 +Z 朝上（朝向镜头上方），局部 -Y 的绳耳朝 +Z 近侧
static func _flat_b(yaw: float = 0.0) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)


static func _put(n: Node3D, pos: Vector3, b: Basis, scl: float = 1.0) -> void:
	n.global_transform = Transform3D(b.orthonormalized(), pos)
	n.scale = Vector3.ONE * scl
	n.show()


static func _paw(m: Node3D, side: int) -> Vector3:
	return (m.parts["left_hand" if side < 0 else "right_hand"] as Node3D).global_position


static func _near_side(m: Node3D, pt: Vector3) -> int:
	return -1 if _paw(m, -1).distance_to(pt) < _paw(m, 1).distance_to(pt) else 1


static func _sway(s, freq: float, amp: float, ph: float = 0.0) -> float:
	if s.low:
		return 0.0
	return sin(s.age * freq + ph) * amp


static func _prog(s, dur: float, cue_line: int) -> float:
	if s.low or s.line > cue_line:
		return 1.0
	return clampf(s.age / maxf(dur, 0.01), 0.0, 1.0)


static func _cue_done(s, cue_line: int, action: String) -> bool:
	if s.hot == action:
		return false
	if s.line > cue_line:
		return true
	return str(s.sim.done.get("tale_cue", "")) == str(s.current) + ":" + str(cue_line)


static func _seat_pos_stool(ci: int) -> Vector3:
	var v: Vector2 = SEAT_XZ[ci]
	return Vector3(v.x, float(SEAT_H[ci]) + 0.009 - 0.028, v.y)


static func _seat_pos(i: int) -> Vector3:
	return _seat_pos_stool(int(CHAR_SEAT[i]))


static func _sit_feet() -> Dictionary:
	return {
		"left_foot": Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0, -4, 22)),
		"right_foot": Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0, -4, 22)),
	}


static func _head_ref(m: Node3D) -> Vector3:
	return m.to_global(Vector3(0.0, 90.0, 6.0))


# ---------------------------------------------------------------------------
# 自带小道具：全部只创建一次，挂到 s.props 并进入 cached（craft_ 前缀，自动随 clear 收起）
# ---------------------------------------------------------------------------

static func _own(s, key: String) -> Node3D:
	var handle = "craft_" + key
	var cache: Dictionary = s.props.cached
	if cache.has(handle) and is_instance_valid(cache[handle]):
		return cache[handle]
	var root := Node3D.new()
	root.name = handle
	s.props.add_child(root)
	_build_own(s.art, root, key)
	cache[handle] = root
	root.hide()
	return root


static func _build_own(art, root: Node3D, key: String) -> void:
	match key:
		"storybook":
			preload("res://snow_street/eve_reading.gd").illustrate(root)
		"scissors":
			# 刃朝局部 +Z，指环在 -Z，可平放或捏住指环
			_box(art, root, Vector3(-0.009, 0.0, 0.048), Vector3(0.011, 0.004, 0.105), "ece8de", Vector3(0, -0.22, 0))
			_box(art, root, Vector3(0.009, 0.004, 0.048), Vector3(0.011, 0.004, 0.105), "dcd7cb", Vector3(0, 0.22, 0))
			_torus(art, root, Vector3(-0.026, 0.0, -0.048), 0.013, 0.022, "c84345")
			_torus(art, root, Vector3(0.026, 0.002, -0.048), 0.013, 0.022, "d64e50")
			_cyl(art, root, Vector3(0, 0.005, -0.002), 0.007, 0.007, 0.007, "e2b34c")
		"needle":
			# 12cm 亮银针杆：针尖局部 z=+0.06，金色针眼在 z=-0.048（绣线锚点）
			_box(art, root, Vector3.ZERO, Vector3(0.006, 0.006, 0.12), "f6faf9")
			_box(art, root, Vector3(0, 0, ND_EYE_Z), Vector3(0.012, 0.012, 0.014), "e3ae49")
		"spool_blue", "spool_red":
			var col = "326394" if key == "spool_blue" else "c94357"
			_cyl(art, root, Vector3(0, 0, 0), 0.020, 0.020, 0.048, col)
			_cyl(art, root, Vector3(0, 0.027, 0), 0.028, 0.028, 0.007, "c48b55")
			_cyl(art, root, Vector3(0, -0.027, 0), 0.028, 0.028, 0.007, "c48b55")
			_cyl(art, root, Vector3(0, 0.031, 0), 0.007, 0.007, 0.002, "5c3829")
		"fleece":
			_box(art, root, Vector3.ZERO, Vector3(0.21, 0.014, 0.16), "f6b0b6")
			_box(art, root, Vector3(0.018, 0.008, 0.008), Vector3(0.15, 0.004, 0.12), "fac4c8")
			_box(art, root, Vector3(-0.088, 0.004, 0), Vector3(0.008, 0.012, 0.14), "fff3d9")
		"crayon":
			# 笔尖朝局部 +Z，笔尾在 -Z
			_box(art, root, Vector3(0, 0, -0.012), Vector3(0.017, 0.017, 0.085), "eba34f")
			_box(art, root, Vector3(0, 0, -0.012), Vector3(0.018, 0.018, 0.028), "326394")
			_cyl(art, root, Vector3(0, 0, 0.044), 0.0018, 0.0085, 0.028, "4a86c8", Vector3(PI * 0.5, 0, 0))
		"thread_blue", "thread_red", "thread_blue_tail", "thread_red_tail":
			var is_blue: bool = key.begins_with("thread_blue")
			var col = "245aa8" if is_blue else "b3253c"
			_box(art, root, Vector3.ZERO, Vector3.ONE, col)
		"fold_album":
			# 绿折页相册：右半固定在桌面，左半 WingL 绕书脊（局部 Y）向上合拢到右半上
			var w := 0.19
			var h := 0.24
			_box(art, root, Vector3(w * 0.5, 0, 0.004), Vector3(w, h, 0.008), "216552")
			_box(art, root, Vector3(w * 0.5, 0, 0.012), Vector3(w - 0.012, h - 0.012, 0.010), "f8ecd2")
			_box(art, root, Vector3(w * 0.52, 0.008, 0.0176), Vector3(0.12, 0.11, 0.0016), "e6c9a0")
			_box(art, root, Vector3(w * 0.52, -0.072, 0.0176), Vector3(0.10, 0.016, 0.0016), "c98f7a")
			_box(art, root, Vector3(0, 0, 0.008), Vector3(0.012, h, 0.014), "1b5445")
			_box(art, root, Vector3(w - 0.012, -h * 0.36, 0.0178), Vector3(0.026, 0.022, 0.002), "d6484a")
			var wing := Node3D.new()
			wing.name = "WingL"
			root.add_child(wing)
			wing.position = Vector3(0.0, 0.0, 0.0175)
			_box(art, wing, Vector3(-w * 0.5, 0, -0.0135), Vector3(w, h, 0.008), "26705a")
			_box(art, wing, Vector3(-w * 0.5, 0, -0.0045), Vector3(w - 0.012, h - 0.012, 0.009), "fbf2dc")
			_box(art, wing, Vector3(-w + 0.024, -h * 0.34, 0.0012), Vector3(0.034, 0.024, 0.002), "d6484a")
			_box(art, wing, Vector3(-w * 0.48, 0.03, 0.0008), Vector3(0.11, 0.09, 0.0014), "efe2c6")


# ---------------------------------------------------------------------------
# 道具调用、缎带与 IK 组合
# ---------------------------------------------------------------------------

static func _item(s, key: String, handle_id: String) -> Node3D:
	var n: Node3D = s.props.item(s.art, key, "craft_" + handle_id)
	n.scale = Vector3.ONE
	return n


static func _bundle(s, handle_id: String) -> Node3D:
	var n := _item(s, "bundle", "bundle_" + handle_id)
	# 子 Ribbon 每帧先复位变换与可见性，再做解开位移，避免跨帧累积
	var rib := n.get_node_or_null("Ribbon") as Node3D
	if rib != null:
		rib.transform = Transform3D.IDENTITY
		rib.scale = Vector3.ONE
		rib.visible = true
	return n


static func _untie_ribbon(bun: Node3D, u_rib: float) -> void:
	var rib := bun.get_node_or_null("Ribbon") as Node3D
	if rib == null:
		return
	# 每次都从单位变换重设
	rib.transform = Transform3D.IDENTITY
	rib.visible = u_rib < 0.86
	if u_rib > 0.0:
		rib.position = Vector3(0.06 * u_rib, 0.14 * u_rib, 0.12 * u_rib)
		rib.rotation = Vector3(-0.55 * u_rib, 0.35 * u_rib, 0.85 * u_rib)
		rib.scale = Vector3.ONE * lerpf(1.0, 0.55, u_rib)


static func _hide_craft_cache(s) -> void:
	var cache: Dictionary = s.props.cached
	for k in cache.keys():
		if str(k).begins_with("craft_") and is_instance_valid(cache[k]):
			(cache[k] as Node3D).hide()


# 双手目标不交叉分配（以当前左右爪距离代价最小为准）
static func _hands_to(s, i: int, ta: Vector3, tb: Vector3, face: String) -> void:
	var m: Node3D = s.art.models[i]
	var pl := _paw(m, -1)
	var pr := _paw(m, 1)
	if pl.distance_squared_to(ta) + pr.distance_squared_to(tb) <= pl.distance_squared_to(tb) + pr.distance_squared_to(ta):
		P._ik2(s, i, ta, tb, face, -999.0, -999.0, -999.0, 6)
	else:
		P._ik2(s, i, tb, ta, face, -999.0, -999.0, -999.0, 6)


# 单手抓道具：先 IK，再按真实爪位残差微调道具，最后复解一次 IK，保证道具贴在爪里
static func _grip_hand(s, i: int, side: int, n: Node3D, center: Vector3, b: Basis, scl: float, loc_grip: Vector3, face: String) -> Vector3:
	var m: Node3D = s.art.models[i]
	var sd = _near_side(m, center) if side == 0 else side
	var c := center
	for pass_k in 2:
		_put(n, c, b, scl)
		var gt := n.to_global(loc_grip)
		P._ik1(s, i, sd, gt, face, 14)
		var d: Vector3 = (_paw(m, sd) - gt) * 0.85
		c += d.limit_length(0.09)
	_put(n, c, b, scl)
	P._ik1(s, i, sd, n.to_global(loc_grip), face, 14)
	return c


# 同一角色双手捧道具
static func _grip2(s, i: int, n: Node3D, center: Vector3, b: Basis, scl: float, la: Vector3, lb: Vector3, face: String) -> Vector3:
	var m: Node3D = s.art.models[i]
	var c := center
	for pass_k in 2:
		_put(n, c, b, scl)
		var wa := n.to_global(la)
		var wb := n.to_global(lb)
		_hands_to(s, i, wa, wb, face)
		var pm := (_paw(m, -1) + _paw(m, 1)) * 0.5
		c += ((pm - (wa + wb) * 0.5) * 0.85).limit_length(0.08)
	_put(n, c, b, scl)
	_hands_to(s, i, n.to_global(la), n.to_global(lb), face)
	return c


# 两人内侧爪向 meet 靠拢直至接触，返回双爪实际接触中点
static func _meet_paws(s, ia: int, ib: int, meet: Vector3, fa: String, fb: String) -> Vector3:
	var ma: Node3D = s.art.models[ia]
	var mb: Node3D = s.art.models[ib]
	var sa := P._inner_hand_side(ma, mb.global_position)
	var sb := P._inner_hand_side(mb, ma.global_position)
	var t := meet
	for k in 4:
		P._ik1(s, ia, sa, t, fa, 14)
		P._ik1(s, ib, sb, t, fb, 14)
		var pm := (_paw(ma, sa) + _paw(mb, sb)) * 0.5
		t = pm.lerp(meet, 0.35)
	return (_paw(ma, sa) + _paw(mb, sb)) * 0.5


static func _rod(n: Node3D, a: Vector3, b: Vector3, w: float) -> void:
	var len := a.distance_to(b)
	if len < 0.005:
		n.hide()
		return
	n.global_transform = Transform3D(_basis_z(b - a, Vector3.UP), (a + b) * 0.5)
	n.scale = Vector3(w, w, len)
	n.show()


# 由最终道具中心与两人真实头部位置计算机位（镜头在 +Z 看向 -Z），切镜头用独立 tag 立即对齐
static func _aim_pair(s, tag: String, prop_c: Vector3, head_mid: Vector3, dz: float, lens: float, mix_h: float = 0.34, dx: float = 0.08) -> void:
	var look := prop_c.lerp(head_mid, mix_h)
	var eye := Vector3(look.x + dx, look.y + dz * 0.28, look.z + dz)
	s.line_color = tag
	s.aim_at(eye, look, lens)


# ===========================================================================
# 主入口
# ===========================================================================

static func pose(s) -> void:
	if s == null or s.props == null or s.art == null:
		return
	s.props.kit = s.art
	s.set_meta("mp_frame_id", int(s.get_meta("mp_frame_id", 0)) + 1)
	_hide_craft_cache(s)
	match str(s.current):
		"sewing":
			_sewing(s)
		"parcels":
			_parcels(s)


# ===========================================================================
# 一、sewing：24 日晚餐桌「剪刀借我一下」
# ===========================================================================

static func _table_setup(s) -> void:
	# 原版圆桌和饼干盘烘在同一批次里。保留桌布与五张凳子，只把桌上的零食收走。
	# 模型按需复制一次，不动房间资源。生活模式每帧会按饭点重新决定显示哪一桌。
	var table:Node3D = s.art.rooms.get_node("Table")
	s.art.rooms.get_node("Served").hide()
	table.hide()
	var key := "craft_cleared_table"
	if not s.props.cached.has(key):
		var tidy:Node3D = table.duplicate(0)
		s.props.add_child(tidy)
		tidy.global_transform = table.global_transform
		for batch:MultiMeshInstance3D in tidy.find_children("*", "MultiMeshInstance3D", true, false):
			var orig := batch.multimesh
			var keep:Array[int] = []
			for i in orig.instance_count:
				var pos := batch.to_global(orig.get_instance_transform(i).origin)
				if pos.y<=TABLE_Y+.007 or Vector2(pos.x,pos.z).distance_to(TABLE_C)>.47:
					keep.append(i)
			if keep.is_empty():
				batch.hide()
			elif keep.size()!=orig.instance_count:
				var mesh := MultiMesh.new()
				mesh.mesh = orig.mesh
				mesh.transform_format = MultiMesh.TRANSFORM_3D
				mesh.use_custom_data = true
				mesh.instance_count = keep.size()
				for j in keep.size():
					mesh.set_instance_transform(j,orig.get_instance_transform(keep[j]))
					mesh.set_instance_custom_data(j,orig.get_instance_custom_data(keep[j]))
				batch.multimesh = mesh
		s.props.cached[key] = tidy
	s.props.cached[key].show()


static func _handle_on_table(s, red: bool, pos: Vector3, yaw: float) -> Node3D:
	var key = "handle_red" if red else "handle_blue"
	var n := _item(s, key, key)
	# 厚度半高约 .047，底面贴 0.917 桌面；不自动加 targets，避免 sew 点选被默认蓝色截走
	_put(n, Vector3(pos.x, TABLE_Y + 0.049, pos.z), _flat_b(yaw), 1.0)
	return n


# 缝提手小动作：针轨迹直接锚在布面局部坐标，不再由爪子残差把针拉离布面
# 左爪（right_hand, side=+1）轻压左外布边，右爪（left_hand, side=-1）靠针眼捏上段针杆，两爪分开不遮针
# 多轮续解 IK：沿用上轮 mp_last_pose，避开单轮线搜索平台期
static func _reach_hand(s, i: int, side: int, goal: Vector3, face: String, rounds: int = 6) -> void:
	for k in rounds:
		P._ik1(s, i, side, goal, face, 18)


static func _stitch_basis_nd() -> Basis:
	return _basis_z(Vector3(-0.22, -0.974, 0.05).normalized(), Vector3.UP)


# 从针爪目标点（nd 局部 ST_GRIP_LOCAL）指向针尖的固定世界向量
static func _stitch_tip_from_paw() -> Vector3:
	return _stitch_basis_nd() * (Vector3(0.0, 0.0, ND_TIP_Z) - ST_GRIP_LOCAL)


# 给定针尖高出布面的高度 h，反解针爪在 m0 局部可达盒内的 y（m0 仅绕 Y 旋转）
static func _stitch_ly_for_h(m0: Node3D, h: float) -> float:
	var s := m0.global_transform.basis.get_scale().y
	var surf_y := TABLE_Y + 0.05
	return (surf_y + h - _stitch_tip_from_paw().y - m0.global_position.y) / maxf(s, 1e-6)


# 由低针位反推布中心，使针尖始终落在同一条缝线上且整圈布在桌面可达半径内
static func _stitch_ch_pos(m0: Node3D) -> Vector3:
	var paw_low: Vector3 = m0.to_global(Vector3(ST_NEEDLE_LX, _stitch_ly_for_h(m0, ST_H_MIN), ST_NEEDLE_LZ))
	var tip_low: Vector3 = paw_low + _stitch_tip_from_paw()
	var st_off: Vector3 = _flat_b(ST_HANDLE_YAW) * Vector3(ST_STITCH_LOC.x, ST_STITCH_LOC.y, 0.0)
	return Vector3(tip_low.x - st_off.x, TABLE_Y + 0.049, tip_low.z - st_off.z)


static func _stitch_on_handle(s, chosen: Node3D, ch_pos: Vector3, red_choice: bool) -> void:
	var m0: Node3D = s.art.models[0]
	# 线轴在提手套右后侧的桌面上，出线点朝向针眼
	var spool := _own(s, "spool_red" if red_choice else "spool_blue")
	var spool_p := Vector3(ch_pos.x + 0.27, TABLE_Y + 0.034, ch_pos.z - 0.05)
	_put(spool, spool_p, Basis.IDENTITY, 1.0)

	# 周期 0.68s（正好覆盖 sw_stitch 特写窗）：穿进布面 -> 提针拉出 -> 回针到入针高度；low 停在拉起的完整静帧
	var h := 0.036
	if not s.low:
		var u: float = fposmod(s.age, 0.68) / 0.68
		if u < 0.35:
			h = lerpf(0.05, ST_H_MIN, smoothstep(0.0, 1.0, u / 0.35))
		elif u < 0.78:
			h = lerpf(ST_H_MIN, ST_H_MAX, smoothstep(0.0, 1.0, (u - 0.35) / 0.43))
		else:
			h = lerpf(ST_H_MAX, 0.05, smoothstep(0.0, 1.0, (u - 0.78) / 0.22))

	var surf: Vector3 = chosen.to_global(ST_STITCH_LOC)
	var hole: Vector3 = chosen.to_global(Vector3(ST_STITCH_LOC.x - 0.024, ST_STITCH_LOC.y, 0.05))
	var tip_w := Vector3(surf.x, surf.y + h, surf.z)
	var b_nd := _stitch_basis_nd()
	var nd := _own(s, "needle")
	_put(nd, tip_w - b_nd * Vector3(0.0, 0.0, ND_TIP_Z), b_nd, 1.0)

	# 针爪（left_hand）在针杆左后上侧捏住针身，针眼金圈与针尖都露在爪轮廓外
	var needle_paw_goal: Vector3 = nd.to_global(ST_GRIP_LOCAL)
	# 压布爪（right_hand）轻压左外布边，与针爪拉开约 0.19m，不叠爪不遮针
	var press_goal: Vector3 = chosen.to_global(Vector3(-0.155, 0.0, 0.05)) + Vector3(0.0, 0.05, 0.0)
	_reach_hand(s, 0, -1, needle_paw_goal, "smile", 7)
	_reach_hand(s, 0, 1, press_goal, "smile", 7)

	# 绣线从线轴线柱侧出线点连到针眼金圈，再由针眼连回布面上针孔；两端都锚在实物节点上，不穿模脱节
	var eye_w: Vector3 = nd.to_global(Vector3(0.0, 0.0, ND_EYE_Z))
	var sp: Vector3 = spool.global_position
	var d_sp := Vector3(eye_w.x - sp.x, 0.0, eye_w.z - sp.z)
	if d_sp.length_squared() < 1e-6:
		d_sp = Vector3.RIGHT
	d_sp = d_sp.normalized()
	var spool_out := sp + d_sp * 0.020 + Vector3(0.0, 0.012, 0.0)
	var th := _own(s, "thread_red" if red_choice else "thread_blue")
	var th_tail := _own(s, "thread_red_tail" if red_choice else "thread_blue_tail")
	_rod(th, spool_out, eye_w, 0.0055)
	_rod(th_tail, eye_w, hole, 0.0045)


static func _sewing(s) -> void:
	_table_setup(s)
	s.place(TABLE_C.x, TABLE_C.y, 3.1, 2.4, 1.12)
	var ln: int = s.line
	var hot: String = str(s.hot)
	var red_choice: bool = bool(s.sim.done.get("tale_red_thread", false))
	var sel_key = "handle_red" if red_choice else "handle_blue"
	var sew_done := _cue_done(s, 1, "sew")
	var fold_done := _cue_done(s, 6, "fold")
	var work_key = sel_key if sew_done else "handle_blue"

	var sp0 := _seat_pos(0) # Nobi C3 (7.072, 0.874, 6.034)
	var sp1 := _seat_pos(1) # Bobo C1 (8.0, 0.835, 5.67)

	# ---------------- ln 0：Nobi 怕 Bobo 发现提手套 ----------------
	if ln <= 0:
		var m0 := P._actor_at(s, 0, sp0.x, sp0.z, sp0.y, 0.30, "shy", _sit_feet(), 0.08, -0.05, 0.30)
		var m1 := P._actor_at(s, 1, sp1.x, sp1.z, sp1.y, -0.30, "smile", _sit_feet(), 0.06, 0.03, -0.24)
		var hp := m0.to_global(Vector3(-28.0, 46.0, 36.0))
		var hn := _item(s, work_key, work_key)
		_grip2(s, 0, hn, hp, _front_b(0.18, 0.2), 1.0, Vector3(-0.115, 0.0, 0.0), Vector3(0.115, 0.0, 0.0), "shy")
		# Bobo 好奇伸爪想摸，Nobi 把提手套往怀里收
		var bcur: Vector3 = hn.global_position + Vector3(-0.06, 0.06, 0.05)
		P._ik1(s, 1, P._inner_hand_side(m1, bcur), bcur, "smile", 14)
		# Bobo 拎回的胡萝卜纸袋放在桌面右后侧（袋底贴桌面）
		var bag := _item(s, "bag", "bag")
		var bag_s := 0.68
		_put(bag, Vector3(8.08, TABLE_Y - BAG_BOTTOM_Y * bag_s, 6.12), Basis(Vector3.UP, -0.25), bag_s)
		s.targets.append(hn.global_position)
		_aim_pair(s, "sw_hide", Vector3(7.53,1.07,6.17), (_head_ref(m0) + _head_ref(m1)) * 0.5, 2.16, 40., .63, .11)
		return

	# ---------------- ln 1：摊开蓝左红右两条，选色后只留下所选颜色缝好 ----------------
	if ln == 1:
		if hot == "sew" or (hot == "" and not sew_done):
			var bp := Vector3(7.46, TABLE_Y + 0.049, 6.28)
			var rp := Vector3(7.90, TABLE_Y + 0.049, 6.28)
			var blue_n := _handle_on_table(s, false, bp, 0.05)
			var red_n := _handle_on_table(s, true, rp, -0.04)
			# 供主会话按颜色点选：严格先蓝后红 append 世界中心
			s.color_threads.append(blue_n.global_position)
			s.color_threads.append(red_n.global_position)
			var m0 := P._actor_at(s, 0, sp0.x, sp0.z, sp0.y, 0.22, "worry", _sit_feet(), 0.14, 0.04, 0.20)
			var m1 := P._actor_at(s, 1, sp1.x, sp1.z, sp1.y, -0.32, "wink", _sit_feet(), 0.14, -0.03, -0.10)
			# Nobi 用绒布遮住 Bobo 的剪刀刃，近侧露出一截红柄（剪刀平放在局部 XZ 面）
			var sc := _own(s, "scissors")
			_put(sc, Vector3(7.35, TABLE_Y + 0.0045, 6.56), Basis(Vector3.UP, 0.25), 1.0)
			var cloth := _own(s, "fleece")
			_put(cloth, Vector3(7.32, TABLE_Y + 0.006, 6.62), Basis(Vector3.UP, 0.18), 0.78)
			# 爪子在两条上方比划，不遮住中心点与颜色
			var mid_top := Vector3(7.66, TABLE_Y + 0.19, 6.30)
			P._ik1(s, 0, _near_side(m0, mid_top), mid_top + Vector3(-0.06, 0.02, 0), "worry", 12)
			P._ik1(s, 1, _near_side(m1, rp), rp + Vector3(0.02, 0.15, 0.02), "wink", 12)
			s.line_color = "sw_threads"
			s.aim_at(Vector3(7.59,2.12,7.15),Vector3(7.68,1.07,6.27),37.)
			return

		# 选色完成：只留所选颜色，放在 Nobi 可达工位（红蓝统一），缝好；先摆演员再做 IK
		var m0s := P._actor_at(s, 0, sp0.x, sp0.z, sp0.y, 0.30, "smile", _sit_feet(), 0.20, 0.0, 0.08)
		var m1s := P._actor_at(s, 1, sp1.x, sp1.z, sp1.y, -0.26, "smile", _sit_feet(), 0.14, 0.0, -0.12)
		var ch_pos := _stitch_ch_pos(m0s)
		var chosen := _handle_on_table(s, red_choice, ch_pos, ST_HANDLE_YAW)
		_stitch_on_handle(s, chosen, ch_pos, red_choice)
		s.targets.append(chosen.global_position)
		if not s.low and s.age < .69:
			s.line_color = "sw_stitch"
			s.aim_at(ch_pos+Vector3(-.04,.806,.76),ch_pos+Vector3.UP*.112,38.)
		else:
			_aim_pair(s, "sw_stitch_answer", ch_pos, (_head_ref(m0s)+_head_ref(m1s))*.5+Vector3.UP*.095, 2.34, 40., .72, .09)
		return

	# ---------------- ln 2-3：Bobo 拿绒布用剪刀，Nobi 藏着提手套并往兜里钻 ----------------
	if ln in [2, 3]:
		var pocket_scene: bool = ln == 3
		var n_off := Vector3(0.12, 0.0, -0.05) if pocket_scene else Vector3.ZERO
		var n_xz: Vector3 = sp0 + n_off
		var yaw_n := 0.72 if pocket_scene else 0.36
		var face_n = "wink" if pocket_scene else "wow"
		var face_b = "huffy" if pocket_scene else "smile"
		var m0p := P._actor_at(s, 0, n_xz.x, n_xz.z, n_xz.y, yaw_n, face_n, _sit_feet(), 0.06, 0.05 if pocket_scene else 0.0, 0.24)
		var m1p := P._actor_at(s, 1, sp1.x, sp1.z, sp1.y, -0.24, face_b, _sit_feet(), 0.14, -0.03, -0.18)

		var fl_p := Vector3(7.80, TABLE_Y + 0.0075, 6.28)
		var fleece := _own(s, "fleece")
		_put(fleece, fl_p, Basis(Vector3.UP, -0.14), 1.0)
		var bag2 := _item(s, "bag", "bag")
		_put(bag2, Vector3(8.12, TABLE_Y - BAG_BOTTOM_Y * 0.62, 6.02), Basis(Vector3.UP, -0.25), 0.62)

		# Bobo 捏着剪刀指环在绒布上方比划
		var sc_b := _basis_z(Vector3(-0.32, -0.45, 0.83).normalized(), Vector3.UP)
		var sc_c := fl_p + Vector3(0.05, 0.075, -0.02) + (_sway(s, 5.5, 0.012) * Vector3(1, 0.4, 0))
		var sc_n := _own(s, "scissors")
		var sc_side := _near_side(m1p, sc_c)
		_grip_hand(s, 1, sc_side, sc_n, sc_c, sc_b, 1.0, Vector3(0, 0, -0.048), face_b)
		var other_b := 1 if sc_side < 0 else -1
		P._ik1(s, 1, other_b, fl_p + Vector3(-0.08, 0.02, 0.04), face_b, 12)

		# Nobi 把所选提手套收在远离 Bobo 的外侧手里
		var hold_side := -P._inner_hand_side(m0p, m1p.global_position)
		var hx := -float(hold_side) * 34.0
		var hp2 := m0p.to_global(Vector3(hx, 36.0, 24.0))
		var hn2 := _item(s, sel_key, sel_key)
		_grip_hand(s, 0, hold_side, hn2, hp2, _front_b(-0.2, -0.25), 1.0, Vector3(0.0, 0.0, 0.02), face_n)

		var sc_actual: Vector3 = sc_n.global_position
		if pocket_scene:
			# 往 Bobo 兜里钻，被 Bobo 伸爪拦住手腕：双爪在兜口真实相触
			var in_b := P._inner_hand_side(m1p, m0p.global_position)
			var pocket_w := m1p.to_global(Vector3(-float(in_b) * 34.0, 28.0, 18.0))
			var touch := _meet_paws(s, 0, 1, pocket_w, face_n, face_b)
			s.targets.append(touch)
		else:
			# 指着 Bobo 手里的剪刀问「你怎么也用剪刀呀」
			P._ik1(s, 0, -hold_side, sc_actual.lerp(m0p.to_global(Vector3(0, 52, 42)), 0.25), face_n, 14)

		_aim_pair(s, "sw_pocket" if pocket_scene else "sw_shears", sc_actual.lerp(hn2.global_position, 0.35), (_head_ref(m0p) + _head_ref(m1p)) * 0.5, 1.982, 40.0, 0.62, 0.05)
		return

	# ---------------- ln 4-5：Yesbi 给小熊书签画鞋，Bibi 回答 ----------------
	if ln in [4, 5]:
		var sp4 := _seat_pos(4) # Yesbi C4 (7.1, 0.925, 6.868)
		var sp2 := _seat_pos(2) # Bibi C2 (8.0, 0.835, 7.25)
		var m4 := P._actor_at(s, 4, sp4.x, sp4.z, sp4.y, 0.58, "smile", _sit_feet(), 0.10, -0.04, 0.16)
		var face_b2 = "smile" if ln == 4 else "taunt"
		var m2 := P._actor_at(s, 2, sp2.x, sp2.z, sp2.y, -0.58, face_b2, _sit_feet(), 0.08, 0.04, -0.28 if ln == 4 else 0.18)

		var bc := _item(s, "bear_clip", "bear_clip")
		var pb_w := m4.to_global(Vector3(55., 70., 61.))
		var b_bear := _front_b(-0.12, -0.12)
		var b_side := _near_side(m4, pb_w)
		# 捏住书签左侧边，熊脸和两只鞋全部露出
		_grip_hand(s, 4, b_side, bc, pb_w, b_bear, 1.0, Vector3(-0.044, -0.02, -0.006), "smile")

		var tip_goal := bc.to_global(Vector3(0.026, -0.107, 0.018))
		var tip_dir := Vector3(0.16, -0.86, -0.48).normalized()
		var b_cr := _basis_z(tip_dir, Vector3.FORWARD)
		if ln == 5:
			var wig := Vector3.ZERO if s.low else Vector3(cos(s.age * 11.0) * 0.005, sin(s.age * 9.0) * 0.007, 0.0)
			tip_goal += wig
		else:
			tip_goal += Vector3(0.025, 0.04, 0.025)
		var cr := _own(s, "crayon")
		var cr_center := tip_goal - b_cr * Vector3(0, 0, CRAYON_TIP_Z)
		_grip_hand(s, 4, -b_side, cr, cr_center, b_cr, 1.0, Vector3(0, 0, -0.008), "smile")

		# 小熊原本就只有一只蓝鞋，按 Bibi 说的把另一只留白。
		var mid_prop := bc.global_position.lerp(tip_goal, 0.4)
		if ln == 5:
			_aim_pair(s, "sw_shoe_answer", mid_prop, _head_ref(m2).lerp(_head_ref(m4), .36), 2.39, 40., .85, -.04)
			return
		s.line_color = "sw_shoe_draw"
		s.aim_at(mid_prop+Vector3(-.26,.31,.94),mid_prop+Vector3(-.071,.082,.0),39.)
		return

	# ---------------- ln 6：Bibi 把绿折页相册合起来（fold） ----------------
	var fold_wait: bool = (hot == "fold") or (ln == 6 and hot == "" and not fold_done)
	# Bibi 坐 C3（左），Nobi 坐 C1（右，帮按相纸角）
	var seat_c3 := _seat_pos_stool(3)
	var seat_c1 := _seat_pos_stool(1)
	var m2f := P._actor_at(s, 2, seat_c3.x, seat_c3.z, seat_c3.y, 0.22, "smile", _sit_feet(), 0.20, 0.02, 0.06)
	var m0f := P._actor_at(s, 0, seat_c1.x, seat_c1.z, seat_c1.y, -0.28, "smile", _sit_feet(), 0.18, -0.02, -0.06)

	var u_close: float = 0.0
	if not fold_wait:
		u_close = 1.0 if s.low else smoothstep(0.0, 1.0, _prog(s, 0.85, 6))
	var alb_c := Vector3(7.651, TABLE_Y + 0.002, 6.23)
	var alb := _own(s, "fold_album")
	_put(alb, alb_c, _flat_b(-0.06), 1.32)
	var wing := alb.get_node("WingL") as Node3D
	wing.position = Vector3(0.0, 0.0, 0.0175)
	wing.rotation = Vector3(0.0, u_close * PI, 0.0)
	wing.scale = Vector3.ONE

	# Bibi 一手跟着左封面外缘合下，一手按住右页；Nobi 帮按边角并在合上时把爪挪到书外
	var wing_tip := wing.to_global(Vector3(-0.17, -0.02, -0.004))
	var settle := smoothstep(0.45, 1.0, u_close)
	var guide_goal := wing_tip.lerp(alb.to_global(Vector3(0.04, -0.02, 0.034)), settle) + Vector3(0, 0.018, 0)
	var bibi_press := alb.to_global(Vector3(0.12, -0.08, 0.024))
	_hands_to(s, 2, bibi_press, guide_goal, "smile")

	var n_from := alb.to_global(Vector3(0.08, -0.05, 0.028))
	var n_to := alb.to_global(Vector3(0.25, -0.09, 0.018))
	P._ik1(s, 0, P._inner_hand_side(m0f, alb.global_position), n_from.lerp(n_to, settle), "smile", 14)
	if fold_wait:
		s.targets.append(wing_tip)
	s.targets.append(alb.global_position)
	if not fold_wait and u_close >= .98:
		_aim_pair(s, "sw_done", alb_c, (_head_ref(m2f)+_head_ref(m0f))*.5+Vector3.UP*.09, 2.37, 40., .74, .09)
		return
	s.line_color = "sw_fold"
	s.aim_at(Vector3(7.6,2.032,6.958),Vector3(7.69,1.03,6.22),38.)


# ===========================================================================
# 二、parcels：25 日晨树下「先别告诉我是谁」
# 树前 x8.5 z4.4，镜头一律在 +Z 朝 -Z 拍，避开餐桌椅
# ===========================================================================

# 两个镜头都以小包所在的位置为轴。递吐司时保持左右站位，避免反打让人认错收礼人。
static func _parcels(s) -> void:
	s.place(8.5, 4.41, 2.5, 1.3, .85)
	var ln:int = s.line
	var clip := ln >= 6
	var opening := ln in [0, 4, 6]
	var u := 0.0 if s.hot != "" else (smoothstep(.08, 1.1, s.age) if opening and not s.low else 1.0)
	var reveal := smoothstep(.18, .8, u)
	var ia := 2 if clip else 1
	var ib := 4 if clip else 0
	var left_face := "smile"
	var right_face := "smile"
	match ln:
		0:
			left_face = "beam" if reveal > .52 else "smile"
			right_face = "wow" if reveal < .75 else "beam"
		1:
			right_face = "pout"
		2:
			left_face = "beam"
			right_face = "wow"
		3:
			left_face = "beam"
			right_face = "wink"
		4:
			left_face = "wow" if reveal < .8 else "beam"
		5:
			right_face = "beam"
		6:
			left_face = "wow" if reveal > .25 else "smile"
			right_face = "beam"
		7:
			left_face = "beam"
			right_face = "shy"
		8:
			left_face = "beam"
			right_face = "beam"

	# 肩膀始终留给对方，先对望，再垂眼看两爪之间的小包。Yesbi 得仰一点头才看得到 Bibi。
	var pass_to := 1.0 if ln < 4 else -1.0
	var giving := smoothstep(.07, .84, u) if opening else 1.0
	var look_down := smoothstep(.02, .47, u) * (1.0 - smoothstep(.76, 1., u)) if opening else 0.0
	if ln in [2,3,5,7]: look_down = .78
	var turn := lerpf(1.044, .934, look_down)
	var point := (1. if s.low else smoothstep(.04,.61,s.age)) if ln == 7 else 0.
	# 身体、毛衣和头用同一条中轴，靠挪近站位交接，避免毛衣从下巴里探出来。
	# 伸爪前挪一小步。夹书签时两人一起凑到书边，手臂不用离开毛衣去够下一页。
	var toast_step := 1. if ln in [2,3] else .0
	var page := (1. if s.low else smoothstep(.03,.94,s.age)) if ln==8 else 0.
	var close_l := Vector2(.029+.016*page,.041+.027*point+.105*page) if clip else Vector2(.039,.052)*toast_step
	var close_r := Vector2.ZERO
	if clip:close_r=Vector2(-.012*page,.016+.096*page)
	else:close_r=Vector2(-.011,.016)*toast_step
	P._actor_g(s, ia, (8.122 if clip else 8.082)+close_l.x, 4.471+close_l.y, .957 if clip else turn-.067*toast_step,
		left_face, {}, (.087 if clip else .012) + .063*look_down + s.reply_motion(ia).x, -.019, .128)
	P._actor_g(s, ib, (8.735 - .029*point if clip else 8.918)+close_r.x, (4.505 if clip else 4.471)+close_r.y, -1.152 if clip else -turn,
		right_face, {}, (-.13 if clip else .016) + .064*look_down + s.reply_motion(ib).x, .022, -.129)
	# 以包为命中目标，防止轻点角色也把包拆开。
	if opening and s.hot != "": s.targets.clear()
	var center:Vector3 = s.base + Vector3(.019 if clip else .0, .222 if clip else .259, .197 if clip else .19)
	var carry := pass_to * lerpf(-.044, .012, giving)
	if clip: carry = lerpf(-.04, -.014, giving)
	# 才接住第一块，Nobi 已经想把兜和吐司一起拢到怀里。
	if ln == 3: carry += .032 * (1. if s.low else smoothstep(.61,1.24,s.age))
	var pivot := center + Vector3(carry, .015*sin(PI*giving), -.017)
	var kind := "bear_clip" if clip else ("mitt" if ln < 4 else ("handle_red" if s.sim.done.get("tale_red_thread",false) else "handle_blue"))
	var sides := Vector3(.171,-.018,.047)
	var left := pivot + Vector3(-sides.x,sides.y,sides.z)
	var right := pivot + sides
	var wrap := pivot + (Vector3(-.044,-.01,.022) if clip else Vector3(.0,0.,.024))
	if clip:
		left.x -= .055 * (1. - reveal)
		right.x -= .056 * (1. - reveal)
	# 解开结，袋口向镜头翻落。礼物从袋口抬起来，双爪随之换到新握点。
	if opening and u < 1.:
		var bun := _bundle(s,kind)
		var drop := smoothstep(.25,1.,u)
		var bottom := Vector3(wrap.x,s.base.y+.018,wrap.z+.274)
		_put(bun,wrap.lerp(bottom,drop),Basis(Vector3.RIGHT, -lerpf(.13,1.52,drop)))
		if clip: bun.scale *= .81
		bun.scale.z *= lerpf(1.,.12,drop)
		_untie_ribbon(bun,smoothstep(.0,.49,u))
		s.targets.append(bun.global_position)
	if reveal > 0.:
		var gift := _item(s,kind,kind)
		var here := pivot + Vector3(0.,.038*sin(reveal*PI),.0)
		var frame := _front_b(-.038 * pass_to * (1. - giving), -.118 * pass_to)
		if clip:
			here += Vector3(.0,.022 + .061*point,.012 + .039*point)
			frame = _front_b(-.072 if ln == 7 else .045, .115)
			sides = Vector3(.076,-.027,-.01)
			if ln == 8:
				# 翻回昨晚没听完的那页。耳朵从书口露出来，爪子还按着书签。
				var book := _own(s,"storybook")
				var tuck := page
				var pos := Vector3(8.463,s.base.y+.115,4.682)
				_put(book,pos,Basis(Vector3.RIGHT,.98),.94)
				here = here.lerp(book.to_global(Vector3(.04,.086,-.069)),tuck)
				frame = frame.slerp(Basis(Vector3.RIGHT,-.49),tuck)
		elif ln <= 3:
			sides = Vector3(.145,-.025,.038)
			if ln >= 2:
				var down := 0. if ln == 2 else (1. if s.low else smoothstep(.12,.91,s.age))
				var toast := _item(s,"toast","toast")
				# 先在两张脸前举给 Nobi 看，星形窗和持物爪一起朝兜口落下。
				var pos := here + frame * Vector3(-.065*(1.-down),lerpf(.084,.092,down),.186*(1.-down))
				_put(toast,pos,frame*Basis(Vector3.BACK,.19*(1.-down)),.58)
				left = toast.to_global(Vector3(-.144,-.096,-.04)).lerp(here+Vector3(-.153,-.02,.058),smoothstep(.22,.91,down))
		else:
			here.y += .033
			sides = Vector3(.173,-.009,.02)
			# 谢谢昨晚帮忙拎袋子的那只手。两圈提手各缝一条，颜色沿用玩家的选择。
			if ln == 5:
				var bag := _item(s,"bag","bag")
				var other := _item(s,kind,"second_"+kind)
				_put(bag,here+Vector3(.0,-.16,-.07),frame)
				_put(other,bag.to_global(Vector3(.0,.16,-.07)),frame)
		_put(gift,here,frame,lerpf(.68,1.,reveal))
		s.targets.append(gift.global_position)
		if ln not in [2,3]:
			left = left.lerp(gift.to_global(Vector3(-sides.x,sides.y,sides.z)),reveal)
		right = right.lerp(gift.to_global(sides),reveal)
		if ln == 7:
			right = gift.to_global(Vector3(.081,-.095,.012))
	# 两只都用靠镜头的那只手，避免转身和吐司滑进兜时左右爪跳换。
	P._ik1(s,ia,-1,left,left_face,14)
	P._ik1(s,ib,1,right,right_face,14)

	s.line_color = "clip_pair" if clip else "mitt_pair"
	var eye := Vector3(8.199 if clip else (8.424 if ln < 4 else 8.783),1.382,6.483 if clip else 6.665)
	var aim := Vector3(8.396 if clip else 8.495,1.017 if clip else 1.065,4.533)
	if opening and not s.low:
		eye.z -= .18 * sin(PI * u)
	if ln == 8:
		eye = Vector3(8.398,1.452,6.517)
		aim = Vector3(8.406,.978,4.633)
	elif ln == 7:
		# 小熊的鞋只涂好了一只。靠近一点看 Yesbi 指的位置。
		aim = Vector3(8.496,.984,4.602)
		eye = Vector3(8.49,1.22,6.41)
	elif ln == 3 or ln == 5:
		aim = Vector3(8.506,1.009,4.562)
		eye = Vector3(8.662 if ln==3 else 8.307,1.407 if ln==3 else 1.495,6.365)
	# 高帽子的帽尖要避开上沿的章节条，别让收礼的爪子掉到对白框背后。
	if clip:
		eye.z += .146
		aim.y += .038
	s.aim_at(eye, aim + Vector3.UP * .09, 45.5)
