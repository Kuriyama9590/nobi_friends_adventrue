extends RefCounted
## 12 月 25 日二楼双鼓 answer / encore 的站位、表情、演员动作与分组镜头（纯显示层）。
## 入口：tale_stage.outside(d) 调用 Drum.paint(self)。只使用 stage.place / actor / aim_at / line_color / props 契约。
## 1) 敲击特写：鼓手面向斜鼓面，侧面小镜头同框鼓面/侧脸/槌尖，矮木墩落地贴脚；
##    槌头按 s.tap（原 0.33s 起落：击下瞬间 tap=0、随后弹开至 tap=1）在 s.is_beat 时触面再弹开，不改交互与模型。
## 2) 每场 5 组固定机位（含原 line_color="drum" 键），相邻对白用不同构图；answer 双鼓手拉近侧向对视，Yesbi 站矮凳更清晰。
## 3) 五只角色每一帧全部摆放并显示（位置全场固定不滑步），镜头若能看到鼓面则对应鼓旁鼓手也在画面内，杜绝无故消失。
## 鼓几何依 tools/snow_arcade.js drum07 / music07：中心 x=-51.48/-46.52、z=-66.90，地面 y=5.06，
## 鼓面法线 N=(0, cos0.78, sin0.78)（上倾朝南），鼓面中心 y≈6.025，鼓面半径约 0.70m。

const Props = preload("res://snow_street/tale_snacks.gd")

const BASE_XZ := Vector2(-49.0, -64.3)
const DRUM_N := Vector3(0.0, 0.7109135, 0.7032794) # (0, cos 0.78, sin 0.78)
const DRUM_SDOWN := Vector3(0.0, -0.7032794, 0.7109135) # 鼓面内沿坡向下的单位切向量
const DRUM_Y := 5.924 # music07 传给 drum07 的 y=5，drum07 轴向基高 y+.924
const DRUM_Z := -66.90

# answer 五只固定落点（Yesbi 在右鼓前矮凳上，raise=0.36；其余落地）
const A_XZ := [Vector2(-51.0, -62.7), Vector2(-52.33, -63.11), Vector2(-49.732, -63.04), Vector2(-48.068, -65.52), Vector2(-46.52, -66.02)]
const A_ANG_BASE := [0.2, 0.35, -0.25, 0.95, -1.05]
const A_ANG_DUO := [0.2, 0.35, -0.25, 1.15, -1.1]
const A_ANG_DRUM := [0.2, 0.35, -0.25, 0.85, 2.75]
const A_ANG_NOBI := [0.45, 0.3, -0.3, 0.95, -1.05]
const A_EYE_DUO := Vector3(-46.698, 6.19, -62.912)
const A_AIM_DUO := Vector3(-47.378, 5.668, -65.61)
const A_EYE_STAGE := Vector3(-49.68, 6.834, -57.35)
const A_AIM_STAGE := Vector3(-49.83, 5.56, -64.08)
const A_EYE_TRIO := Vector3(-50.648, 6.541, -58.421)
const A_AIM_TRIO := Vector3(-50.355, 5.628, -62.511)
const A_EYE_NOBI := Vector3(-49.87, 6.218, -59.492)
const A_AIM_NOBI := Vector3(-51.07, 5.71, -62.84)
const A_EYE_HIT := Vector3(-47.914, 6.353, -66.428)
const A_AIM_HIT := Vector3(-46.498, 5.734, -66.302)

# encore 五只固定落点（Banban 在左鼓前低木墩上，raise=0.26；Yesbi 整场固定在台下前方，真的下来了）
const E_XZ := [Vector2(-50.2, -63.85), Vector2(-47.4, -64.0), Vector2(-48.95, -64.05), Vector2(-51.48, -65.98), Vector2(-48.4, -61.246)]
const E_ANG_BASE := [0.15, -0.2, 0.05, 0.65, -0.15]
const E_ANG_DRUM := [0.15, -0.2, 0.05, 2.95, -0.15]
const E_ANG_POT := [0.25, -0.2, 0.15, 0.75, -0.15]
const E_ANG_NOBI := [0.35, -0.2, -0.15, 0.65, -0.15]
const E_EYE_HIT := Vector3(-49.348, 6.785, -66.42)
const E_AIM_HIT := Vector3(-51.303, 5.773, -66.205)
const E_EYE_CALL := Vector3(-49.4, 6.825, -57.56)
const E_AIM_CALL := Vector3(-49.09, 5.468, -62.66)
const E_EYE_COUNT := Vector3(-48.46, 6.35, -61.449)
const E_AIM_COUNT := Vector3(-48.78, 5.738, -63.9)
const E_EYE_POT := Vector3(-49.44, 6.4, -64.41)
const E_AIM_POT := Vector3(-51.49, 5.863, -65.97)
const E_EYE_NOBI := Vector3(-48.694, 6.165, -62.06)
const E_AIM_NOBI := Vector3(-49.6, 5.674, -63.948)


static func paint(stage) -> void:
	stage.place(BASE_XZ.x, BASE_XZ.y, 5.59, 2.58, 1.02)
	if stage.current == "answer":
		_answer(stage)
	else:
		_encore(stage)


static func _grow(age: float, low: bool) -> float:
	return 1.0 if low else smoothstep(0.04, 0.46, age)


static func _env(age: float, low: bool) -> float:
	return 0.0 if low else 1.0 - smoothstep(1.05, 2.15, age)


# 普通演员摆放：走 stage.actor 完成显示、阴影、热区与标记，再叠局部头姿/右手小动作；持槌则按原公式同步鼓槌。
# 所有调用处的固定位置、angle、hy 均与多画幅 NDC 核验表一致。
static func _put(s, i: int, xz: Vector2, raise_h: float, angle: float, thing: String, face: String,
		hand: Dictionary = {}, hy: float = 0.0, nod: float = 0.0, roll: float = 0.0) -> void:
	s.actor(i, xz.x - s.base.x, xz.y - s.base.z, angle, thing, face, 0, raise_h)
	var m: Node3D = s.art.models[i]
	var pose: Dictionary = Props.grasp(i, thing) if thing != "" else {}
	for key in hand:
		if thing == "stick" and key == "right_hand":
			continue
		pose[key] = hand[key]
	if thing == "stick" and s.is_beat:
		pose["right_hand"] = Transform3D(Basis(Vector3.BACK, 0.05), Vector3(-16.0, 22.0 - 24.0 * (1.0 - s.tap), 33.0))
	var m_reply: Vector2 = s.reply_motion(i)
	var n: float = nod + (0.0 if s.low else -0.031) + m_reply.x
	pose["head"] = Transform3D(Basis(Vector3.UP, hy) * Basis(Vector3.RIGHT, n) * Basis(Vector3.BACK, roll + m_reply.y), Vector3.ZERO)
	m.animate(pose, face, 0.0 if s.low else s.t + float(i) * 0.53, false)
	if thing == "stick":
		for side in [-1, 1]:
			var st: Node3D = s.props.hold(s.art, i, "stick", 0.49 if side < 0 else 0.56, side)
			st.rotate_object_local(Vector3.BACK, -float(side) * 0.69)
			if side > 0 and s.is_beat:
				st.rotate_object_local(Vector3.RIGHT, 1.08 * (1.0 - s.tap))
	if raise_h > 0.05:
		var sh: Node3D = s.art.shadows[i]
		sh.position = Vector3(m.position.x, s.base.y + raise_h + 0.008, m.position.z)
		sh.visible = true


static func _rhand(offset: Vector3, roll: float, s, shake: float = 0.0) -> Dictionary:
	var k: float = _grow(s.age, s.low)
	return {"right_hand": Transform3D(Basis(Vector3.BACK, roll + shake), offset * k)}


static func _cam(s, tag: String, eye: Vector3, aim: Vector3, lens: float) -> void:
	s.line_color = tag
	s.aim_at(eye, aim, lens)


# 鼓槌节点精确定位：局部 +Y 为槌杆朝向，圆头珠心在局部 (0, 0.523, 0)，缩放为角色 RATIO（与 props.hold 一致）。
static func _set_stick(n: Node3D, origin: Vector3, dir: Vector3, f: float) -> void:
	n.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), origin)
	n.scale = Vector3.ONE * f
	n.show()


# 敲击特写鼓手：身体面向斜鼓面（angle），右手鼓槌在 tap=0 时槌头圆心压到斜鼓面点上，随 tap→1 沿法线弹开。
# off0/off1/l_off 经 PawReach 包络数值求解，手心全程贴在木柄握持段上；左手槌外举在鼓面之外不碰鼓。
static func _strike(s, i: int, cx: float, xz: Vector2, stool_h: float, angle: float, hy: float,
		rd: float, lift_h: float, off0: Vector3, off1: Vector3, l_off: Vector3, face: String) -> void:
	s.actor(i, xz.x - s.base.x, xz.y - s.base.z, angle, "stick", face, 0, stool_h)
	var m: Node3D = s.art.models[i]
	var f: float = s.art.RATIO[i]
	var t: float = clampf(s.tap, 0.0, 1.0)
	var pose: Dictionary = Props.grasp(i, "stick")
	pose["right_hand"] = Transform3D(Basis.IDENTITY, off0.lerp(off1, t))
	pose["left_hand"] = Transform3D(Basis.IDENTITY, l_off)
	pose["head"] = Transform3D(Basis(Vector3.UP, hy) * Basis(Vector3.RIGHT, 0.03), Vector3.ZERO)
	m.animate(pose, face, 0.0 if s.low else s.t + float(i) * 0.53, false)
	# 斜鼓面中心 C=(cx,5.924,-66.90)+N*0.142，下坡切向 rd 处为击打面点；槌头圆心略压入鼓面使球面贴面无缝隙。
	var c_face: Vector3 = Vector3(cx, DRUM_Y, DRUM_Z) + DRUM_N * 0.142
	var p_face: Vector3 = c_face + DRUM_SDOWN * rd
	var b_hit: Vector3 = p_face + DRUM_N * (0.048 * f)
	var b_des: Vector3 = b_hit + DRUM_N * (lift_h * t)
	var length: float = 0.523 * f
	var hr: Vector3 = m.parts.right_hand.global_position
	var dir_r: Vector3 = (b_des - hr).normalized()
	_set_stick(s.props.hold(s.art, i, "stick", 0.0, 1), b_des - dir_r * length, dir_r, f)
	var hl: Vector3 = m.parts.left_hand.global_position
	var lat_l := Vector3(-cos(angle), 0.0, sin(angle))
	# 镜头在斑斑左手一侧。收低副槌，留出眼罩下的表情和脸颊。
	var lift_l := Vector3(0.0, 0.26, 0.81) if i == 3 else Vector3(0.0, 0.75, 0.25)
	var dir_l: Vector3 = (lat_l * 0.65 + lift_l).normalized()
	_set_stick(s.props.hold(s.art, i, "stick", 0.0, -1), hl - dir_l * 0.02, dir_l, f)
	var sh: Node3D = s.art.shadows[i]
	sh.position = Vector3(m.position.x, s.base.y + stool_h + 0.008, m.position.z)
	sh.visible = true
	# 玩家也可直接点鼓面触发原 choose("beat")，交互流程不变。
	s.targets.append(b_des)


# 小木凳/矮木墩：与现有手持道具同一套 art.mesh_at 无光照纯色材质，木色沿用大鼓架橡木/胡桃木与黄铜色。
# 缓存在 stage.props.cached 中，stage 每帧 props.clear() 自动隐藏，换场或 clear() 不残留；网格只建一次。
static func _stool(s, key: String, xz: Vector2, h: float, w: float, d: float) -> void:
	var root: Node3D
	if s.props.cached.has(key) and is_instance_valid(s.props.cached[key]):
		root = s.props.cached[key]
	else:
		root = Node3D.new()
		s.props.add_child(root)
		var box: BoxMesh = s.props.box
		var leg_h: float = h - 0.04
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				s.art.mesh_at(root, box, Vector3(sx * (w * 0.5 - 0.045), leg_h * 0.5, sz * (d * 0.5 - 0.045)), Vector3(0.05, leg_h, 0.05), "87442c")
		s.art.mesh_at(root, box, Vector3(0.0, h - 0.051, 0.0), Vector3(w - 0.03, 0.022, d - 0.03), "87442c")
		s.art.mesh_at(root, box, Vector3(0.0, h - 0.02, 0.0), Vector3(w, 0.04, d), "a75d36")
		s.art.mesh_at(root, box, Vector3(0.0, h - 0.02, d * 0.5 + 0.002), Vector3(w * 0.68, 0.01, 0.006), "edb75c")
		s.props.cached[key] = root
	root.global_transform = Transform3D(Basis.IDENTITY, Vector3(xz.x, s.base.y, xz.y))
	root.show()


# ---------------------------------------------------------------------------
# answer（五只位置全场固定，每帧全部入 marked 显示；5 组 line_color 键）
# ---------------------------------------------------------------------------

static func _answer(s) -> void:
	_stool(s, "drum_stool_yes", A_XZ[4], 0.36, 0.52, 0.46)
	if s.is_beat:
		# 原 is_beat 键与角色：Yesbi(4) 敲右鼓。侧面小镜头见右鼓鼓面、Yesbi 侧脸与右槌触面弹开。
		for i in [0, 1, 2, 3]:
			_put(s, i, A_XZ[i], 0.0, A_ANG_DRUM[i], "", "smile")
		_strike(s, 4, -46.52, A_XZ[4], 0.36, 2.75, 0.46, 0.44, 0.20,
			Vector3(8.0, 8.0, 34.0), Vector3(8.0, 14.0, 34.0), Vector3(-6.0, 14.0, 20.0), "grin")
		_cam(s, "drum", A_EYE_HIT, A_AIM_HIT, 40.0)
	elif s.line == 0 or s.line == 2 or (s.line == 3 and s.hot == "wait"):
		# 拉近侧面双人对视：Banban 与矮凳上的 Yesbi 侧向对话；右鼓在 Yesbi 旁且 Yesbi 在画面内。
		_cam(s, "drum_a_duo", A_EYE_DUO, A_AIM_DUO, 34.0)
		for i in [0, 1, 2]:
			_put(s, i, A_XZ[i], 0.0, A_ANG_DUO[i], "", "smile")
		if s.line == 0:
			_put(s, 3, A_XZ[3], 0.0, A_ANG_DUO[3], "", "smile", _rhand(Vector3(-8.0, 20.0, 22.0), -0.2, s), 0.0, -0.02, -0.04)
			_put(s, 4, A_XZ[4], 0.36, A_ANG_DUO[4], "stick", "puzzled", {}, 0.0, 0.03, 0.04)
		elif s.line == 2:
			_put(s, 3, A_XZ[3], 0.0, A_ANG_DUO[3], "", "beam")
			_put(s, 4, A_XZ[4], 0.36, A_ANG_DUO[4], "stick", "grin", {}, 0.0, 0.03)
		else:
			# Banban 收好鼓槌，等 Yesbi 敲完第三下再拿出来。
			_put(s, 3, A_XZ[3], 0.0, A_ANG_DUO[3], "", "smile")
			_put(s, 4, A_XZ[4], 0.36, A_ANG_DUO[4], "stick", "beam")
	elif s.line == 1:
		# line 1 切群像中景（不同构图，Banban 空手解释“你这一下敲完了，我再敲”）。
		_cam(s, "drum_a_stage", A_EYE_STAGE, A_AIM_STAGE, 40.0)
		_put(s, 0, A_XZ[0], 0.0, A_ANG_BASE[0], "", "smile")
		_put(s, 1, A_XZ[1], 0.0, A_ANG_BASE[1], "", "smile")
		_put(s, 2, A_XZ[2], 0.0, A_ANG_BASE[2], "", "smile")
		_put(s, 3, A_XZ[3], 0.0, A_ANG_BASE[3], "", "smile", _rhand(Vector3(-6.0, 24.0, 26.0), -0.15, s))
		_put(s, 4, A_XZ[4], 0.36, A_ANG_BASE[4], "stick", "smile")
	elif s.line == 3:
		# line 3 Nobi 台下“来啦！”（Nobi/Bobo/Bibi 三只清晰，鼓手也在画面内各自鼓旁）。
		_cam(s, "drum_a_trio", A_EYE_TRIO, A_AIM_TRIO, 38.0)
		var wave: float = 0.0 if s.low else 0.05 * sin(s.age * 6.5) * _env(s.age, s.low)
		_put(s, 0, A_XZ[0], 0.0, A_ANG_BASE[0], "", "beam", _rhand(Vector3(-12.0, 31.0, 22.0), 0.25 + wave, s))
		_put(s, 1, A_XZ[1], 0.0, A_ANG_BASE[1], "", "smile")
		_put(s, 2, A_XZ[2], 0.0, A_ANG_BASE[2], "", "beam")
		_put(s, 3, A_XZ[3], 0.0, A_ANG_BASE[3], "stick", "smile")
		_put(s, 4, A_XZ[4], 0.36, A_ANG_BASE[4], "stick", "grin")
	elif s.line == 4:
		# line 4 群像机位但人物朝向与表情区别于 line 1（Yesbi 逗 Nobi、Nobi 得意）。
		_cam(s, "drum_a_stage", A_EYE_STAGE, A_AIM_STAGE, 40.0)
		_put(s, 0, A_XZ[0], 0.0, A_ANG_BASE[0], "", "smug")
		_put(s, 1, A_XZ[1], 0.0, A_ANG_BASE[1], "", "smile")
		_put(s, 2, A_XZ[2], 0.0, A_ANG_BASE[2], "", "smile")
		_put(s, 3, A_XZ[3], 0.0, A_ANG_BASE[3], "stick", "smile")
		_put(s, 4, A_XZ[4], 0.36, A_ANG_BASE[4], "stick", "grin", {}, 0.0, -0.03)
	elif s.line == 5:
		# line 5 Nobi 闻到炒饭：换东侧近景机位（与 line 3 trio 不同构图），savor 满足脸+轻嗅+爪到脸边。
		_cam(s, "drum_a_nobi", A_EYE_NOBI, A_AIM_NOBI, 42.0)
		var sniff: float = 0.0 if s.low else -0.018 * sin(s.age * 8.0) * _env(s.age, s.low)
		_put(s, 0, A_XZ[0], 0.0, A_ANG_NOBI[0], "", "savor", _rhand(Vector3(-12.0, 28.0, 36.0), -0.3, s), 0.0, -0.08 + sniff, -0.03)
		_put(s, 1, A_XZ[1], 0.0, A_ANG_NOBI[1], "", "grin")
		_put(s, 2, A_XZ[2], 0.0, A_ANG_NOBI[2], "", "smile")
		_put(s, 3, A_XZ[3], 0.0, A_ANG_NOBI[3], "stick", "smile")
		_put(s, 4, A_XZ[4], 0.36, A_ANG_NOBI[4], "stick", "smile")
	else:
		# line 6：Yesbi 柔声对 Banban 说，回到拉近的双人侧向镜头收尾。
		_cam(s, "drum_a_duo", A_EYE_DUO, A_AIM_DUO, 34.0)
		for i in [0, 1, 2]:
			_put(s, i, A_XZ[i], 0.0, A_ANG_DUO[i], "", "smile")
		_put(s, 3, A_XZ[3], 0.0, A_ANG_DUO[3], "stick", "beam")
		_put(s, 4, A_XZ[4], 0.36, A_ANG_DUO[4], "stick", "smile", {}, 0.0, 0.03)


# ---------------------------------------------------------------------------
# encore（Yesbi 整场固定站在台下前方；5 组 line_color 键，每行切换不同构图）
# ---------------------------------------------------------------------------

static func _encore(s) -> void:
	_stool(s, "drum_block_ban", E_XZ[3], 0.26, 0.50, 0.44)
	if s.is_beat or s.hot == "beat":
		# 原 is_beat 键与角色：Banban(3) 敲左鼓。侧面小镜头见左鼓鼓面、Banban 侧脸与右槌触面弹开。
		for i in [0, 1, 2, 4]:
			_put(s, i, E_XZ[i], 0.0, E_ANG_DRUM[i], "", "smile")
		_strike(s, 3, -51.48, E_XZ[3], 0.26, 2.95, -0.45, 0.46, 0.20,
			Vector3(-14.0, 6.0, 30.0), Vector3(-10.0, 14.0, 32.0), Vector3(14.0, 14.0, 20.0), "grin")
		_cam(s, "drum", E_EYE_HIT, E_AIM_HIT, 39.0)
	elif s.line == 0:
		# line 0 或 beat 结束后的“来啦——！”：全员群像揭晓 Yesbi 已在台下，台上四只在后上方。
		_cam(s, "drum_e_call", E_EYE_CALL, E_AIM_CALL, 44.0)
		var wave: float = 0.0 if s.low else 0.06 * sin(s.age * 7.0) * _env(s.age, s.low)
		_put(s, 0, E_XZ[0], 0.0, E_ANG_BASE[0], "", "wow")
		_put(s, 1, E_XZ[1], 0.0, E_ANG_BASE[1], "", "beam")
		_put(s, 2, E_XZ[2], 0.0, E_ANG_BASE[2], "", "wow")
		_put(s, 3, E_XZ[3], 0.26, E_ANG_BASE[3], "stick", "laugh")
		_put(s, 4, E_XZ[4], 0.0, E_ANG_BASE[4], "", "beam", _rhand(Vector3(4.0, 30.0, 20.0), 0.0, s, wave), 0.0, -0.08)
	elif s.line == 1:
		# line 1 Bibi 点数纳闷：中近景三只（Banban 也在背景画面内，Yesbi 在台下画面外但不靠近可见鼓面）。
		_cam(s, "drum_e_count", E_EYE_COUNT, E_AIM_COUNT, 59.0)
		var tick: float = 0.0 if s.low else 0.05 * sin(s.age * 5.5) * _env(s.age, s.low)
		_put(s, 0, E_XZ[0], 0.0, E_ANG_BASE[0], "", "smile")
		_put(s, 1, E_XZ[1], 0.0, E_ANG_BASE[1], "", "smile")
		_put(s, 2, E_XZ[2], 0.0, E_ANG_BASE[2], "", "puzzled", _rhand(Vector3(-14.0, 28.0, 26.0), 0.1 + tick, s))
		_put(s, 3, E_XZ[3], 0.26, E_ANG_BASE[3], "stick", "smile")
		_put(s, 4, E_XZ[4], 0.0, E_ANG_BASE[4], "", "smile")
	elif s.line == 2:
		# line 2 Banban 指锅（方向与眼神带动 Nobi、Bibi 看向锅），Yesbi 仍在台下。
		_cam(s, "drum_e_pot", E_EYE_POT, E_AIM_POT, 43.0)
		_put(s, 0, E_XZ[0], 0.0, E_ANG_POT[0], "", "wow")
		_put(s, 1, E_XZ[1], 0.0, E_ANG_POT[1], "", "smile")
		_put(s, 2, E_XZ[2], 0.0, E_ANG_POT[2], "", "wow")
		_put(s, 3, E_XZ[3], 0.26, E_ANG_POT[3], "", "beam", _rhand(Vector3(-2.0, 22.0, 36.0), -0.2, s))
		_put(s, 4, E_XZ[4], 0.0, E_ANG_POT[4], "", "smile")
	elif s.line == 3:
		# line 3 Nobi 急着去大排档：近景 sparkle 期待脸，Bibi 在旁被逗笑。
		_cam(s, "drum_e_nobi", E_EYE_NOBI, E_AIM_NOBI, 47.0)
		_put(s, 0, E_XZ[0], 0.0, E_ANG_NOBI[0], "", "sparkle", _rhand(Vector3(-10.0, 33.0, 26.0), 0.2, s), 0.0, -0.04)
		_put(s, 1, E_XZ[1], 0.0, E_ANG_NOBI[1], "", "smile")
		_put(s, 2, E_XZ[2], 0.0, E_ANG_NOBI[2], "", "laugh")
		_put(s, 3, E_XZ[3], 0.26, E_ANG_NOBI[3], "", "smile")
		_put(s, 4, E_XZ[4], 0.0, E_ANG_NOBI[4], "", "smile")
	else:
		# encore:4 go 提示：回到全员群像，准备下楼去大排档。
		_cam(s, "drum_e_call", E_EYE_CALL, E_AIM_CALL, 44.0)
		_put(s, 0, E_XZ[0], 0.0, E_ANG_BASE[0], "", "grin")
		_put(s, 1, E_XZ[1], 0.0, E_ANG_BASE[1], "", "beam")
		_put(s, 2, E_XZ[2], 0.0, E_ANG_BASE[2], "", "smile", _rhand(Vector3(-8.0, 22.0, 20.0), 0.0, s))
		_put(s, 3, E_XZ[3], 0.26, E_ANG_BASE[3], "", "beam")
		_put(s, 4, E_XZ[4], 0.0, E_ANG_BASE[4], "", "smile")
