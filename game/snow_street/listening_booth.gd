extends RefCounted
## 二楼选曲台三台复古节日点歌机的正面与斜顶外露细部（纯模型，只用 winter_joinery 合批接口）。
## 调用约定：调用方已完成 j.begin(...) 与 j.use("Music")，并在 arcade_gallery.build(j) 装饰建立后调用；
## 本文件不调用 use/begin/finish/place，不改 j.frame，不建灯光、碰撞、文字节点或每帧逻辑。
## 坐标：世界米制（Music 父节点与 j.frame 均为单位位姿）。
## 原机台（snow_arcade.js music07）：中心 x=-62.342/-60.433/-58.524，机身 z∈[-61.0,-59.0]、顶面 y=6.4465；
## 斜顶发光板中心 (cx,6.545,-59.795)、绕 X 倾角 0.29、尺寸 1.71×0.124×1.346。
## 避让 arcade_gallery._selector 既有构件：下裙板与铜线(y≤5.208)、机间铜条与隔片(|u|≥0.94)、外护板(|u|≥0.9055)，
## 正面最低 5.24、横向 |u|≤0.83；所有零件均在 home_plan.BLOCKS[5] 选曲台阻挡带内，不伸向角色站位。

const TILT := 0.29
const TOP_CY := 6.545
const TOP_CZ := -59.795
const PANEL_HALF_T := 0.062
const BOARD_F := -58.977 # 正面胡桃木背板正面所在 z（背板背面嵌入机身正面 5mm）
const SURF := -58.966 # 正面漆面嵌板表面所在 z

# 暖木、黄铜与黑胶（w/p/m 前缀对应 winter_joinery 木纹/漆面/金属材质，+ 前缀为节拍发光材质）
const WALNUT := "w7a4a2f"
const OAK := "w9d6334"
const WOOD_DARK := "w5a3527"
const BRASS := "medb75c"
const BRASS_DARK := "mb8863e"
const IRON := "m28303c"
const VINYL := "m17202e"
const GROOVE_A := "m25324a"
const GROOVE_B := "m1b2638"
const CONE_IN := "m38475c"
const CREAM := "pf7ecd8"
const TITLE_DARK := "223048"
const GLOW_GOLD := "+ffd98a"
const GLOW_CREAM := "+fff1cf"
const GLOW_CORAL := "+ff9d84"

static var _cyl: CylinderMesh


static func _cyl_mesh() -> CylinderMesh:
	if _cyl == null:
		_cyl = CylinderMesh.new()
		_cyl.top_radius = 0.5
		_cyl.bottom_radius = 0.5
		_cyl.height = 1.0
		_cyl.radial_segments = 32
		_cyl.rings = 1
	return _cyl


static func build(j) -> void:
	var centers: Array[float] = [-62.342, -60.433, -58.524]
	var lacs: Array[String] = ["pb52b34", "p246e5c", "p263f6b"] # 莓红、松绿、午夜蓝三台漆色
	var labels: Array[String] = ["pca343c", "p3f8c62", "pf7ecd8"] # 唱片标签色
	var notes: Array = [[GLOW_GOLD, GLOW_CORAL], [GLOW_CORAL, GLOW_GOLD], [GLOW_GOLD, GLOW_CREAM]]
	var button_sets: Array = [
		[CREAM, "pca343c", "pe6b84c", "p3f8c62"],
		[CREAM, "pe6b84c", "pca343c", "pb52b34"],
		[CREAM, "p3f8c62", "pe6b84c", "pca343c"],
	]
	for i in 3:
		_front(j, centers[i], lacs[i], labels[i], button_sets[i])
		_top(j, centers[i], labels[i], notes[i][0], notes[i][1])


# ---------- 正面辅助：所有圆盘轴线朝 +Z，背面向支承面内嵌 embed，返回正面 z ----------

static func _disc(j, center: Vector3, dia: float, thick: float, col: String, basis: Basis) -> void:
	j.part(_cyl_mesh(), center, col, basis * Basis.from_scale(Vector3(dia, thick, dia)))


static func _fbox(j, x: float, y: float, base_z: float, w: float, h: float, d: float, col: String, embed: float = 0.002) -> float:
	j.box(Vector3(x, y, base_z - embed + d * 0.5), Vector3(w, h, d), col)
	return base_z - embed + d


static func _fdisc(j, x: float, y: float, base_z: float, dia: float, d: float, col: String, embed: float = 0.002) -> float:
	_disc(j, Vector3(x, y, base_z - embed + d * 0.5), dia, d, col, Basis(Vector3.RIGHT, PI * 0.5))
	return base_z - embed + d


# ---------- 正面：木框嵌面、左右喇叭、圆唱片、投币指示灯与双排选曲键 ----------

static func _front(j, cx: float, lac_col: String, label_col: String, btn_cols: Array) -> void:
	# 背板嵌入机身正面 5mm；下沿 y=5.24，高于既有裙板铜线顶 5.208 约 3.2cm。
	j.soft(Vector3(cx, 5.80, -58.991), Vector3(1.66, 1.12, 0.028), WALNUT)
	j.box(Vector3(cx, 5.80, -58.972), Vector3(1.44, 0.98, 0.012), lac_col)

	# 四根凸起的橡木框条（榫接不重叠），把漆面嵌板压出内凹层次。
	_fbox(j, cx, 6.325, BOARD_F, 1.66, 0.07, 0.016, OAK, 0.004)
	_fbox(j, cx, 5.275, BOARD_F, 1.66, 0.07, 0.016, OAK, 0.004)
	_fbox(j, cx - 0.775, 5.80, BOARD_F, 0.11, 0.98, 0.016, OAK, 0.004)
	_fbox(j, cx + 0.775, 5.80, BOARD_F, 0.11, 0.98, 0.016, OAK, 0.004)

	# 内圈细铜压条，与木框内沿留缝不重叠。
	_fbox(j, cx - 0.705, 5.80, SURF, 0.012, 0.95, 0.012, BRASS, 0.002)
	_fbox(j, cx + 0.705, 5.80, SURF, 0.012, 0.95, 0.012, BRASS, 0.002)
	_fbox(j, cx, 6.275, SURF, 1.398, 0.012, 0.012, BRASS, 0.002)
	_fbox(j, cx, 5.325, SURF, 1.398, 0.012, 0.012, BRASS, 0.002)

	# 上框木梁嵌五盏暖色跑马小灯（黄铜灯碗 + 圆灯泡，不共面）。
	const RAIL_F := BOARD_F - 0.004 + 0.016
	var lamp_cols: Array[String] = [GLOW_GOLD, GLOW_CREAM, GLOW_GOLD, GLOW_CREAM, GLOW_GOLD]
	for k in 5:
		var lx: float = cx + (float(k) - 2.0) * 0.28
		var lf: float = _fdisc(j, lx, 6.325, RAIL_F, 0.034, 0.008, BRASS, 0.0015)
		j.ball(Vector3(lx, 6.325, lf - 0.003), Vector3(0.026, 0.026, 0.024), lamp_cols[k])

	# 左右圆形喇叭：胡桃木盆架圈、黄铜外圈、铁灰纸盆、内盆台阶、黄铜防尘帽与四颗铆钉。
	for sx in [-0.475, 0.475]:
		var px: float = cx + sx
		const SY := 5.88
		var z1: float = _fdisc(j, px, SY, SURF, 0.42, 0.022, WOOD_DARK, 0.004)
		var z2: float = _fdisc(j, px, SY, z1, 0.37, 0.018, BRASS, 0.002)
		var z3: float = _fdisc(j, px, SY, z2, 0.305, 0.012, IRON, 0.002)
		var z4: float = _fdisc(j, px, SY, z3, 0.215, 0.007, CONE_IN, 0.001)
		j.ball(Vector3(px, SY, z4 - 0.004), Vector3(0.088, 0.088, 0.034), BRASS)
		for a in [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]:
			j.ball(Vector3(px + cos(a) * 0.169, SY + sin(a) * 0.169, z2 + 0.001), Vector3(0.017, 0.017, 0.012), BRASS_DARK)

	# 中央黑胶圆唱片：黄铜外圈、黑色盘面、两道微凸纹槽、纸标与中心轴钉。
	const RY := 5.99
	var rz1: float = _fdisc(j, cx, RY, SURF, 0.48, 0.020, BRASS, 0.004)
	var rz2: float = _fdisc(j, cx, RY, rz1, 0.43, 0.016, VINYL, 0.002)
	var rz3: float = _fdisc(j, cx, RY, rz2, 0.36, 0.005, GROOVE_A, 0.0015)
	var rz4: float = _fdisc(j, cx, RY, rz3, 0.28, 0.0045, GROOVE_B, 0.001)
	var rz5: float = _fdisc(j, cx, RY, rz4, 0.16, 0.006, CREAM, 0.001)
	_fbox(j, cx, RY, rz5, 0.112, 0.022, 0.004, label_col, 0.001)
	_fdisc(j, cx, RY, rz5, 0.024, 0.009, BRASS_DARK, 0.001)

	# 唱片下方的投币口与左右宝石指示灯。
	var pz: float = _fbox(j, cx, 5.648, SURF, 0.38, 0.105, 0.014, BRASS, 0.003)
	_fbox(j, cx, 5.648, pz, 0.024, 0.06, 0.007, IRON, 0.001)
	for side in [-1.0, 1.0]:
		var pilot_x: float = cx + side * 0.115
		var pf: float = _fdisc(j, pilot_x, 5.648, pz, 0.044, 0.006, BRASS_DARK, 0.001)
		j.ball(Vector3(pilot_x, 5.648, pf - 0.002), Vector3(0.03, 0.03, 0.022), GLOW_CORAL if side < 0.0 else GLOW_GOLD)

	# 双排选曲键：黄铜键台、深色曲名窗、八张曲名小纸签与 16 颗半球灯帽选曲键。
	var kp_z: float = _fbox(j, cx, 5.44, SURF, 1.26, 0.21, 0.016, BRASS, 0.003)
	var tw_z: float = _fbox(j, cx, 5.518, kp_z, 1.14, 0.034, 0.007, TITLE_DARK, 0.001)
	for k in 8:
		var ux: float = cx + (float(k) - 3.5) * 0.138
		_fbox(j, ux, 5.518, tw_z, 0.106, 0.014, 0.004, CREAM, 0.0008)
		for row in 2:
			var by: float = 5.466 if row == 0 else 5.386
			var bb: float = _fdisc(j, ux, by, kp_z, 0.05, 0.01, BRASS_DARK, 0.0015)
			j.ball(Vector3(ux, by, bb - 0.004), Vector3(0.034, 0.034, 0.024), btn_cols[(k + row) % btn_cols.size()])


# ---------- 斜顶辅助：局部 u 沿机身横向，v 沿斜面向前下（朝向玩家），h 为面板表面之上的法向高度 ----------

static func _tpos(cx: float, u: float, v: float, h: float) -> Vector3:
	return Vector3(cx, TOP_CY, TOP_CZ) + Basis(Vector3.RIGHT, TILT) * Vector3(u, PANEL_HALF_T + h, v)


static func _tbox(j, cx: float, u: float, v: float, base_h: float, w: float, thick: float, len_v: float, col: String, embed: float = 0.002, soft_box: bool = false) -> float:
	var h_top: float = base_h - embed + thick
	var p: Vector3 = _tpos(cx, u, v, base_h - embed + thick * 0.5)
	var b: Basis = Basis(Vector3.RIGHT, TILT)
	if soft_box:
		j.soft(p, Vector3(w, thick, len_v), col, b)
	else:
		j.box(p, Vector3(w, thick, len_v), col, b)
	return h_top


static func _tdisc(j, cx: float, u: float, v: float, base_h: float, dia: float, thick: float, col: String, embed: float = 0.002) -> float:
	var h_top: float = base_h - embed + thick
	_disc(j, _tpos(cx, u, v, base_h - embed + thick * 0.5), dia, thick, col, Basis(Vector3.RIGHT, TILT))
	return h_top


# ---------- 顶面：胡桃木铜边画框、黑胶唱盘与唱臂、两盏立体音符小灯 ----------

static func _top(j, cx: float, label_col: String, note_col_l: String, note_col_r: String) -> void:
	# 沿斜顶边缘的暖木框，中间留出原薄荷发光面板作唱片台玻璃底。
	_tbox(j, cx, -0.795, 0.0, 0.0, 0.085, 0.028, 1.32, OAK, 0.004)
	_tbox(j, cx, 0.795, 0.0, 0.0, 0.085, 0.028, 1.32, OAK, 0.004)
	_tbox(j, cx, 0.0, -0.6175, 0.0, 1.505, 0.028, 0.085, OAK, 0.004)
	_tbox(j, cx, 0.0, 0.6175, 0.0, 1.505, 0.028, 0.085, OAK, 0.004)

	# 内圈细铜线（首尾榫接在侧条内沿之间，不叠面）。
	_tbox(j, cx, -0.738, 0.0, 0.0, 0.012, 0.012, 1.15, BRASS, 0.002)
	_tbox(j, cx, 0.738, 0.0, 0.0, 0.012, 0.012, 1.15, BRASS, 0.002)
	_tbox(j, cx, 0.0, -0.569, 0.0, 1.464, 0.012, 0.012, BRASS, 0.002)
	_tbox(j, cx, 0.0, 0.569, 0.0, 1.464, 0.012, 0.012, BRASS, 0.002)

	# 中央偏左的黑胶唱盘：胡桃木圆角底座 + 铜盘缘 + 黑胶与纹槽 + 唱片标 + 铜轴钉。
	var ph: float = _tbox(j, cx, -0.04, -0.12, 0.0, 0.72, 0.022, 0.72, WOOD_DARK, 0.003, true)
	ph = _tdisc(j, cx, -0.04, -0.12, ph, 0.62, 0.018, BRASS, 0.002)
	ph = _tdisc(j, cx, -0.04, -0.12, ph, 0.56, 0.012, VINYL, 0.002)
	ph = _tdisc(j, cx, -0.04, -0.12, ph, 0.48, 0.004, GROOVE_A, 0.0005)
	ph = _tdisc(j, cx, -0.04, -0.12, ph, 0.39, 0.004, GROOVE_B, 0.0005)
	ph = _tdisc(j, cx, -0.04, -0.12, ph, 0.19, 0.005, CREAM, 0.001)
	ph = _tdisc(j, cx, -0.04, -0.12, ph, 0.11, 0.003, label_col, 0.0008)
	_tdisc(j, cx, -0.04, -0.12, ph, 0.024, 0.022, BRASS, 0.001)

	# 右侧唱臂：铜轴座、枢轴球、斜伸铜臂与压针壳（针壳悬于唱片纹槽上方，不相交）。
	var pv_h: float = _tdisc(j, cx, 0.45, -0.28, 0.0, 0.115, 0.034, BRASS_DARK, 0.003)
	var b_top := Basis(Vector3.RIGHT, TILT)
	j.ball(_tpos(cx, 0.45, -0.28, pv_h + 0.012), Vector3(0.075, 0.05, 0.075), BRASS, b_top)
	var arm_s: Vector3 = _tpos(cx, 0.45, -0.28, 0.062)
	var arm_e: Vector3 = _tpos(cx, 0.14, -0.02, 0.068)
	j.rod(arm_s, arm_e, 0.0105, BRASS)
	var arm_yaw: float = atan2(0.14 - 0.45, 0.26)
	j.box(arm_e - b_top * Vector3(0.0, 0.003, 0.0), Vector3(0.046, 0.018, 0.062), IRON, b_top * Basis(Vector3.UP, arm_yaw))

	# 前左、前右两盏立式八分双音符小灯（♫）：铜底座、铜细支柱、发光椭圆符头、符杆与斜梁。
	_note_lamp(j, cx, -0.50, 0.29, note_col_l)
	_note_lamp(j, cx, 0.50, 0.29, note_col_r)


static func _note_lamp(j, cx: float, u_n: float, v_n: float, col: String) -> void:
	var top_h: float = _tbox(j, cx, u_n, v_n, 0.0, 0.25, 0.022, 0.15, BRASS_DARK, 0.003, true)
	var base: Vector3 = _tpos(cx, u_n, v_n, top_h)
	# base 在倾斜底座上表面中心；同 z 水平偏移 dx 仍落在底座上表面平面内。
	var head_l: Vector3 = base + Vector3(-0.048, 0.072, 0.0)
	var head_r: Vector3 = base + Vector3(0.048, 0.088, 0.0)
	j.rod(base + Vector3(-0.048, -0.01, 0.0), head_l - Vector3(0.0, 0.022, 0.0), 0.006, BRASS)
	j.rod(base + Vector3(0.048, -0.01, 0.0), head_r - Vector3(0.0, 0.022, 0.0), 0.006, BRASS)
	var tilt_head := Basis(Vector3.FORWARD, 0.28)
	j.oval(head_l, Vector3(0.084, 0.062, 0.038), col, tilt_head)
	j.oval(head_r, Vector3(0.084, 0.062, 0.038), col, tilt_head)
	var s1_a: Vector3 = head_l + Vector3(0.028, 0.012, 0.0)
	var s1_b: Vector3 = head_l + Vector3(0.028, 0.185, 0.0)
	var s2_a: Vector3 = head_r + Vector3(0.028, 0.012, 0.0)
	var s2_b: Vector3 = head_r + Vector3(0.028, 0.185, 0.0)
	j.rod(s1_a, s1_b, 0.011, col)
	j.rod(s2_a, s2_b, 0.011, col)
	j.rod(s1_b, s2_b, 0.014, col)
