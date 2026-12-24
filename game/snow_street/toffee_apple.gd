extends RefCounted
## 圣诞夜市苹果糖：琥珀红脆糖壳、灯笼暖色反光与 Nobi 偷咬后的金色果肉和两颗小牙印。
## 用法：ToffeeApple.build(p, root)，root 直接子节点 Whole / Bitten 互斥切换（原点均为 0），木签常显。
## 苹果果心 (0, .192, 0)，直径 .213；木签沿 +Y，底端 y=0 在手；镜头在 +Z 侧，咬口在 +X/+Y/+Z 右上方。

const CENTER := Vector3(0.0, 0.192, 0.0)
const R_OUT := 0.1065
const SHELL_T := 0.0042
const R_IN := R_OUT - SHELL_T
const BITE_DIST := 0.13
const BITE_R := 0.082
const TOOTH_DEPTH := 0.0068

static var _shell_mat: StandardMaterial3D = null
static var _flesh_mat: StandardMaterial3D = null
static var _stick_cyl: CylinderMesh = null
static var _band_cyl: CylinderMesh = null
static var _collar_torus: TorusMesh = null


static func build(p, root: Node3D) -> void:
	_ensure_materials()
	var whole := Node3D.new()
	whole.name = "Whole"
	whole.position = Vector3.ZERO
	root.add_child(whole)

	var bitten := Node3D.new()
	bitten.name = "Bitten"
	bitten.position = Vector3.ZERO
	root.add_child(bitten)

	_add_mesh(whole, _whole_shell_mesh(), _shell_mat, "CandyShell")
	_add_mesh(bitten, _bitten_shell_mesh(), _shell_mat, "CandyShell")
	_add_mesh(bitten, _bitten_flesh_mesh(), _flesh_mat, "AppleFlesh")
	bitten.visible = false
	whole.visible = true

	_build_stick_and_trim(p, root)


static func _ensure_materials() -> void:
	if _shell_mat == null:
		_shell_mat = StandardMaterial3D.new()
		_shell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shell_mat.vertex_color_use_as_albedo = true
		_shell_mat.vertex_color_is_srgb = true
		_shell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _flesh_mat == null:
		_flesh_mat = StandardMaterial3D.new()
		_flesh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flesh_mat.vertex_color_use_as_albedo = true
		_flesh_mat.vertex_color_is_srgb = true
		_flesh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _stick_cyl == null:
		_stick_cyl = CylinderMesh.new()
		_stick_cyl.top_radius = 0.5
		_stick_cyl.bottom_radius = 0.5
		_stick_cyl.height = 1.0
		_stick_cyl.radial_segments = 22
	if _band_cyl == null:
		_band_cyl = CylinderMesh.new()
		_band_cyl.top_radius = 0.5
		_band_cyl.bottom_radius = 0.5
		_band_cyl.height = 1.0
		_band_cyl.radial_segments = 20
	if _collar_torus == null:
		_collar_torus = TorusMesh.new()
		_collar_torus.inner_radius = 0.008
		_collar_torus.outer_radius = 0.0205
		_collar_torus.rings = 28
		_collar_torus.ring_segments = 10


static func _add_mesh(parent: Node3D, mesh: ArrayMesh, mat: Material, node_name: String) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


# 木签底端原点在手（y=0），焦糖领口与小糖滴在果顶/果底安全区，两种状态都保留
static func _build_stick_and_trim(p, root: Node3D) -> void:
	p.kit.mesh_at(root, _stick_cyl, Vector3(0.0, 0.059, 0.0), Vector3(0.02, 0.118, 0.02), "de9a51")
	p.bead(root, Vector3(0.0, 0.005, 0.0), Vector3(0.02, 0.01, 0.02), "de9a51")
	p.kit.mesh_at(root, _band_cyl, Vector3(0.0, 0.023, 0.0), Vector3(0.0226, 0.022, 0.0226), "ba343b")
	p.kit.mesh_at(root, _collar_torus, Vector3(0.0, 0.088, 0.0), Vector3.ONE, "b8282b")
	p.bead(root, Vector3(-0.017, 0.086, 0.034), Vector3(0.013, 0.024, 0.012), "cf2d29", -0.14)
	p.bead(root, Vector3(0.021, 0.087, -0.031), Vector3(0.011, 0.018, 0.011), "de4230", 0.12)
	# 顶部一小颗圆润的焦糖珠，呼应原 candy 顶饰
	p.bead(root, Vector3(0.0, 0.299, 0.0), Vector3(0.044, 0.016, 0.042), "b32428")


static func _bite_axis() -> Vector3:
	return Vector3(0.76, 0.52, 0.64).normalized()


# 球（O, r_s）与咬球（Cb, rb）相交圆：返回 Vector2(圆平面距 O 沿 u 的距离 x_c, 圆半径 r_c)
static func _intersect_circle(r_s: float, d: float, rb: float) -> Vector2:
	var xc: float = (r_s * r_s - rb * rb + d * d) / (2.0 * d)
	var rc: float = sqrt(maxf(r_s * r_s - xc * xc, 0.0))
	return Vector2(xc, rc)


static func _basis_xz(u: Vector3) -> Array:
	var e1: Vector3 = u.cross(Vector3.BACK).normalized()
	var e2: Vector3 = u.cross(e1).normalized()
	return [e1, e2]


static func _emit_grid(st: SurfaceTool, pts: PackedVector3Array, nrm: PackedVector3Array, col: PackedColorArray, cols: int, rows: int, wrap_cols: bool) -> void:
	var lim_i: int = cols if wrap_cols else cols - 1
	for j in rows:
		for i in lim_i:
			var inext: int = (i + 1) % cols
			var a: int = j * cols + i
			var b: int = (j + 1) * cols + i
			var c: int = (j + 1) * cols + inext
			var d: int = j * cols + inext
			_emit_tri(st, pts, nrm, col, a, b, c)
			_emit_tri(st, pts, nrm, col, a, c, d)


static func _emit_tri(st: SurfaceTool, pts: PackedVector3Array, nrm: PackedVector3Array, col: PackedColorArray, a: int, b: int, c: int) -> void:
	if (pts[b] - pts[a]).length_squared() < 1e-13 or (pts[c] - pts[b]).length_squared() < 1e-13 or (pts[a] - pts[c]).length_squared() < 1e-13:
		return
	st.set_normal(nrm[a])
	st.set_color(col[a])
	st.add_vertex(pts[a])
	st.set_normal(nrm[b])
	st.set_color(col[b])
	st.add_vertex(pts[b])
	st.set_normal(nrm[c])
	st.set_color(col[c])
	st.add_vertex(pts[c])


static func _whole_shell_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 96
	var rows := 56
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	pts.resize((rows + 1) * cols)
	nrm.resize((rows + 1) * cols)
	col.resize((rows + 1) * cols)
	for j in range(rows + 1):
		var th: float = PI * float(j) / float(rows)
		for i in cols:
			var ph: float = TAU * float(i) / float(cols)
			# 经线从 +Y 顶端起，接缝藏在 -Z 背面
			var dir := Vector3(sin(th) * cos(ph), cos(th), -sin(th) * sin(ph))
			var k: int = j * cols + i
			pts[k] = CENTER + dir * R_OUT
			nrm[k] = dir
			col[k] = _shell_color(dir)
	_emit_grid(st, pts, nrm, col, cols, rows, true)
	return st.commit()


static func _bitten_shell_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u := _bite_axis()
	var bas := _basis_xz(u)
	var e1: Vector3 = bas[0]
	var e2: Vector3 = bas[1]
	var d: float = BITE_DIST
	var rb: float = BITE_R

	# 外壳外表面：从咬痕交界圆 (theta0) 到南极
	var c_out := _intersect_circle(R_OUT, d, rb)
	var th_out: float = atan2(c_out.y, c_out.x)
	var cols := 96
	var rows := 44
	var outer_pts := PackedVector3Array()
	var outer_n := PackedVector3Array()
	var outer_col := PackedColorArray()
	outer_pts.resize((rows + 1) * cols)
	outer_n.resize((rows + 1) * cols)
	outer_col.resize((rows + 1) * cols)
	for j in range(rows + 1):
		var th: float = lerpf(th_out, PI, float(j) / float(rows))
		for i in cols:
			var ph: float = TAU * float(i) / float(cols)
			var dir: Vector3 = u * cos(th) + (e1 * cos(ph) + e2 * sin(ph)) * sin(th)
			var k: int = j * cols + i
			outer_pts[k] = CENTER + dir * R_OUT
			outer_n[k] = dir
			outer_col[k] = _shell_color(dir)
	_emit_grid(st, outer_pts, outer_n, outer_col, cols, rows, true)

	# 糖壳内壁（薄壳内侧，深红焦糖色）
	var c_in := _intersect_circle(R_IN, d, rb)
	var th_in: float = atan2(c_in.y, c_in.x)
	var irows := 10
	var in_pts := PackedVector3Array()
	var in_n := PackedVector3Array()
	var in_col := PackedColorArray()
	in_pts.resize((irows + 1) * cols)
	in_n.resize((irows + 1) * cols)
	in_col.resize((irows + 1) * cols)
	for j in range(irows + 1):
		var t: float = float(j) / float(irows)
		var th: float = lerpf(th_in, PI, t)
		for i in cols:
			var ph: float = TAU * float(i) / float(cols)
			var dir: Vector3 = u * cos(th) + (e1 * cos(ph) + e2 * sin(ph)) * sin(th)
			var k: int = j * cols + i
			in_pts[k] = CENTER + dir * R_IN
			in_n[k] = -dir
			in_col[k] = Color("d14b2a").lerp(Color("8f1720"), smoothstep(0.0, 0.35, t))
	_emit_grid(st, in_pts, in_n, in_col, cols, irows, true)

	# 糖壳断口厚度圈：连接外圆与内圆，琥珀红脆糖截面高光
	var rim_rows := 5
	var rim_pts := PackedVector3Array()
	var rim_n := PackedVector3Array()
	var rim_col := PackedColorArray()
	rim_pts.resize((rim_rows + 1) * cols)
	rim_n.resize((rim_rows + 1) * cols)
	rim_col.resize((rim_rows + 1) * cols)
	for j in range(rim_rows + 1):
		var t: float = float(j) / float(rim_rows)
		for i in cols:
			var k: int = j * cols + i
			var p0: Vector3 = outer_pts[i]
			var p1: Vector3 = in_pts[i]
			rim_pts[k] = p0.lerp(p1, t)
			var radial: Vector3 = (e1 * cos(TAU * float(i) / float(cols)) + e2 * sin(TAU * float(i) / float(cols))).normalized()
			var n: Vector3 = (p1 - p0).cross(radial)
			if n.dot(u) < 0.0:
				n = -n
			n = n.normalized() if n.length_squared() > 1e-12 else u
			rim_n[k] = n
			var c0: Color = outer_col[i]
			var c_mid := Color("f4682c").lerp(Color("ffa14c"), sin(t * PI) * 0.65)
			var c_end := Color("d64526")
			rim_col[k] = c0.lerp(c_mid, smoothstep(0.0, 0.38, t)).lerp(c_end, smoothstep(0.55, 1.0, t) * 0.75)
	_emit_grid(st, rim_pts, rim_n, rim_col, cols, rim_rows, true)
	return st.commit()


# 牙印平面基：t1 尽量朝屏幕右（+X），t2 尽量朝屏幕上（+Y），均垂直于咬痕轴 u
static func _tooth_basis(u: Vector3) -> Array:
	var t1: Vector3 = (Vector3.RIGHT - u * u.x).normalized()
	var t2: Vector3 = u.cross(t1).normalized()
	if t2.dot(Vector3.UP) < 0.0:
		t2 = -t2
	return [t1, t2]


static func _tooth_dent(x: float, y: float) -> float:
	# 两颗并排小门牙椭圆槽：超椭圆衰减让牙印略带方圆形
	var sep := 0.0115
	var wx := 0.0086
	var hy := 0.0195
	var yc := 0.0025
	var a1: float = pow(absf(x + sep) / wx, 2.8) + pow(absf(y - yc) / hy, 2.8)
	var a2: float = pow(absf(x - sep) / wx, 2.8) + pow(absf(y - yc) / hy, 2.8)
	return minf(exp(-a1) + exp(-a2), 1.04)


static func _bitten_flesh_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u := _bite_axis()
	var w := -u
	var bas := _basis_xz(u)
	var e1: Vector3 = bas[0]
	var e2: Vector3 = bas[1]
	var tb := _tooth_basis(u)
	var t1: Vector3 = tb[0]
	var t2: Vector3 = tb[1]
	var cb: Vector3 = CENTER + u * BITE_DIST
	var rb: float = BITE_R
	var rf: float = R_IN + 0.0003
	var p_pole: Vector3 = cb + w * rb

	# 果肉外皮（贴着糖壳内壁，防止任何缝隙透光）
	var cf := _intersect_circle(rf, BITE_DIST, rb)
	var th_f: float = atan2(cf.y, cf.x)
	var cols := 96
	var orows := 22
	var opts := PackedVector3Array()
	var onrm := PackedVector3Array()
	var ocol := PackedColorArray()
	opts.resize((orows + 1) * cols)
	onrm.resize((orows + 1) * cols)
	ocol.resize((orows + 1) * cols)
	for j in range(orows + 1):
		var th: float = lerpf(th_f, PI, float(j) / float(orows))
		for i in cols:
			var ph: float = TAU * float(i) / float(cols)
			var dir: Vector3 = u * cos(th) + (e1 * cos(ph) + e2 * sin(ph)) * sin(th)
			var k: int = j * cols + i
			opts[k] = CENTER + dir * rf
			onrm[k] = dir
			ocol[k] = Color("e8ac3e")
	_emit_grid(st, opts, onrm, ocol, cols, orows, true)

	# 咬面果肉凹坑：咬球面向果心的球冠，叠加两颗小牙印，外圈无缝衔接交界圆
	var al0: float = acos(clampf((BITE_DIST - cf.x) / rb, -1.0, 1.0))
	var crows := 36
	var grid: Array = []
	grid.resize((crows + 1) * cols)
	var dent_arr: PackedFloat32Array = PackedFloat32Array()
	dent_arr.resize((crows + 1) * cols)
	var alpha_arr: PackedFloat32Array = PackedFloat32Array()
	alpha_arr.resize((crows + 1) * cols)
	for j in range(crows + 1):
		var al: float = al0 * float(j) / float(crows)
		for i in cols:
			var ph: float = TAU * float(i) / float(cols)
			var dir_b: Vector3 = w * cos(al) + (e1 * cos(ph) + e2 * sin(ph)) * sin(al)
			var p0: Vector3 = cb + dir_b * rb
			var rel: Vector3 = p0 - p_pole
			var x: float = rel.dot(t1)
			var y: float = rel.dot(t2)
			var dent: float = _tooth_dent(x, y)
			# 沿远离咬球心方向压入果肉（越深越靠近苹果中心）
			var push_dir: Vector3 = (p0 - cb).normalized()
			var idx: int = j * cols + i
			grid[idx] = p0 + push_dir * (TOOTH_DEPTH * dent)
			dent_arr[idx] = dent
			alpha_arr[idx] = al

	var cpts := PackedVector3Array()
	var cnrm := PackedVector3Array()
	var ccol := PackedColorArray()
	cpts.resize((crows + 1) * cols)
	cnrm.resize((crows + 1) * cols)
	ccol.resize((crows + 1) * cols)
	var l_flesh := Vector3(-0.36, 0.66, 0.66).normalized()
	for j in range(crows + 1):
		var jm: int = maxi(j - 1, 0)
		var jp: int = mini(j + 1, crows)
		for i in cols:
			var ip: int = (i + 1) % cols
			var im: int = (i + cols - 1) % cols
			var idx: int = j * cols + i
			var p: Vector3 = grid[idx]
			var dj: Vector3 = grid[jp * cols + i] - grid[jm * cols + i]
			var di: Vector3 = grid[j * cols + ip] - grid[j * cols + im]
			var ref_n: Vector3 = (cb - p).normalized()
			var n: Vector3 = di.cross(dj)
			if n.length_squared() < 1e-12:
				n = ref_n
			else:
				n = n.normalized()
				if n.dot(ref_n) < 0.0:
					n = -n
			cpts[idx] = p
			cnrm[idx] = n
			# 凹面烘焙光照 + 牙印蜜糖色加深 + 断口焦糖浸润圈
			var lit: float = clampf(n.dot(l_flesh) * 0.5 + 0.5, 0.0, 1.0)
			var c := Color("d99b33").lerp(Color("ffe38a"), smoothstep(0.12, 0.94, lit))
			var da: float = clampf(dent_arr[idx], 0.0, 1.0)
			c = c.lerp(Color("c07b21"), da * 0.68)
			var lip: float = exp(-pow((da - 0.3) / 0.15, 2.0))
			c = c.lerp(Color("fff0b8"), lip * 0.34)
			var edge: float = clampf((alpha_arr[idx] - (al0 - 0.17)) / 0.17, 0.0, 1.0)
			c = c.lerp(Color("ea8b2b"), edge * 0.62)
			ccol[idx] = c
	_emit_grid(st, cpts, cnrm, ccol, cols, crows, true)
	return st.commit()


# 琥珀红糖壳底色 + 灯笼暖橙反光 + 沿曲面渐变的柔和高光（全部来自原 candy 色板，无硬贴白片）
static func _shell_color(d: Vector3) -> Color:
	var c_shadow := Color("8f1320")
	var c_deep := Color("a31624")
	var c_mid := Color("e23735")
	var c_amber := Color("f2662d")
	var c_salmon := Color("f07552")
	var c_peach := Color("ffcf97")
	var c_cream := Color("fff1c4")

	var l_key := Vector3(-0.32, 0.72, 0.62).normalized()
	var t: float = clampf((d.dot(l_key) + 0.32) / 1.18, 0.0, 1.0)
	var col := c_deep.lerp(c_mid, smoothstep(0.08, 0.82, t))
	col = col.lerp(c_shadow, clampf(-d.y - 0.15, 0.0, 1.0) * 0.55)

	# 糖壳下透出的琥珀暖光
	var amber_w: float = pow(maxf(0.0, d.dot(Vector3(0.35, -0.78, 0.52).normalized())), 2.4) * 0.62
	col = col.lerp(c_amber, amber_w)

	# 夜市灯笼的暖橙反光（左侧主反光团 + 柔金核心 + 右侧一圈暖轮廓）
	var lan_dir := Vector3(-0.7, 0.44, 0.57).normalized()
	var lan_cos: float = maxf(0.0, d.dot(lan_dir))
	col = col.lerp(Color("ff8f36"), pow(lan_cos, 4.5) * 0.72)
	col = col.lerp(Color("ffc36a"), pow(lan_cos, 16.0) * 0.62)
	var rim_dir := Vector3(0.88, 0.36, 0.3).normalized()
	col = col.lerp(Color("ff9d42"), pow(maxf(0.0, d.dot(rim_dir)), 9.0) * 0.38)

	# 主高光：弯在球面上的椭圆柔光与伴生小光点
	var h1 := Vector3(-0.33, 0.63, 0.7).normalized()
	var h1x: Vector3 = (Vector3.RIGHT - h1 * h1.x).normalized()
	var h1y: Vector3 = h1.cross(h1x).normalized()
	var off: Vector3 = d - h1
	var ox: float = off.dot(h1x)
	var oy: float = off.dot(h1y)
	var r2: float = pow(ox / 0.25, 2.0) + pow(oy / 0.155, 2.0)
	col = col.lerp(c_salmon, exp(-r2 * 1.4) * 0.55)
	col = col.lerp(c_peach, exp(-r2 * 4.2) * 0.92)
	col = col.lerp(c_cream, exp(-r2 * 12.0) * 0.95)
	var qx: float = (ox - 0.058) / 0.068
	var qy: float = (oy + 0.052) / 0.052
	col = col.lerp(c_cream, exp(-(qx * qx + qy * qy) * 3.5) * 0.85)

	# 右下小而柔的第二处暖反光
	var h2 := Vector3(0.56, -0.2, 0.8).normalized()
	var c2: float = maxf(0.0, d.dot(h2))
	col = col.lerp(c_salmon, pow(c2, 24.0) * 0.35)
	col = col.lerp(c_peach, pow(c2, 85.0) * 0.72)
	return col
