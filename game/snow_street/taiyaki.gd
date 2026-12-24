extends RefCounted
## 夜市鲷鱼烧（可掰开款）。纯造型、无动画，网格与材质全部缓存复用。
## build(p, root) 后 root 下生成直接子节点 Head（+X 鱼头）与 Tail（-X 鱼尾），position 均为 ZERO。
## root 原点为掰开的分界面（x=0）；两半合拢时严丝合缝，掰开后可见焦脆烤边、松软饼心与深红豆沙馅。

const HEAD_SPAN := Vector4(0.00032, 0.197, 0.00034, 0.185)
const TAIL_SPAN := Vector4(-0.00032, -0.128, -0.00034, -0.114)
const KRY := 0.94
const NU := 32
const NT := 36

static var _head_crust: ArrayMesh = null
static var _head_gold: ArrayMesh = null
static var _tail_crust: ArrayMesh = null
static var _tail_gold: ArrayMesh = null
static var _cut_parts: Array = []


static func build(p, root: Node3D) -> void:
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3.ZERO
	root.add_child(head)

	var tail := Node3D.new()
	tail.name = "Tail"
	tail.position = Vector3.ZERO
	root.add_child(tail)

	var art = p.kit
	art.mesh_at(head, _body_mesh(true, false), Vector3.ZERO, Vector3.ONE, "b85e24")
	art.mesh_at(head, _body_mesh(true, true), Vector3.ZERO, Vector3.ONE, "f1ab4b")
	art.mesh_at(tail, _body_mesh(false, false), Vector3.ZERO, Vector3.ONE, "b85e24")
	art.mesh_at(tail, _body_mesh(false, true), Vector3.ZERO, Vector3.ONE, "f1ab4b")

	_cut_face(p, head, 1.0)
	_cut_face(p, tail, -1.0)
	_head_details(p, head)
	_tail_details(p, tail)


# ---------------------------------------------------------------------------
# 截面轮廓与网格生成（静态缓存，仅首次构建时生成）
# ---------------------------------------------------------------------------

static func _profile(is_head: bool) -> Array:
	if is_head:
		return [
			Vector4(0.00, 0.0855, 0.0442, 0.0000),
			Vector4(0.15, 0.0915, 0.0445, 0.0015),
			Vector4(0.32, 0.0905, 0.0442, 0.0025),
			Vector4(0.52, 0.0820, 0.0412, 0.0035),
			Vector4(0.70, 0.0675, 0.0348, 0.0045),
			Vector4(0.85, 0.0465, 0.0250, 0.0050),
			Vector4(0.94, 0.0265, 0.0150, 0.0050),
			Vector4(1.00, 0.0015, 0.0015, 0.0050),
		]
	return [
		Vector4(0.00, 0.0855, 0.0442, 0.0000),
		Vector4(0.18, 0.0810, 0.0430, -0.0008),
		Vector4(0.38, 0.0690, 0.0378, -0.0015),
		Vector4(0.60, 0.0525, 0.0305, -0.0008),
		Vector4(0.80, 0.0400, 0.0242, 0.0010),
		Vector4(1.00, 0.0330, 0.0205, 0.0020),
	]


static func _sample_prof(pts: Array, u: float) -> Vector3:
	if u <= (pts[0] as Vector4).x:
		var e0: Vector4 = pts[0]
		return Vector3(e0.y, e0.z, e0.w)
	var last: Vector4 = pts[pts.size() - 1]
	if u >= last.x:
		return Vector3(last.y, last.z, last.w)
	var k := 0
	for i in range(pts.size() - 1):
		if (pts[i] as Vector4).x <= u and u <= (pts[i + 1] as Vector4).x:
			k = i
			break
	var u0: float = (pts[k] as Vector4).x
	var u1: float = (pts[k + 1] as Vector4).x
	var t := (u - u0) / maxf(u1 - u0, 0.00001)
	var e1: Vector4 = pts[k]
	var e2: Vector4 = pts[k + 1]
	var e0: Vector4 = pts[maxi(0, k - 1)]
	var e3: Vector4 = pts[mini(pts.size() - 1, k + 2)]
	var p0 := Vector3(e0.y, e0.z, e0.w)
	var p1 := Vector3(e1.y, e1.z, e1.w)
	var p2 := Vector3(e2.y, e2.z, e2.w)
	var p3 := Vector3(e3.y, e3.z, e3.w)
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t)


static func _krz_ramp(ug: float) -> float:
	# 切口处内外层 Z 厚度一致（无凸唇），向内平滑鼓起成金色饼面。
	var t := clampf(ug / 0.14, 0.0, 1.0)
	return 1.0 + 0.15 * (t * t * (3.0 - 2.0 * t))


static func _push_tri(vs: PackedVector3Array, ns: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	# life_art 材质默认 cull_back，正面满足 (b-a).cross(c-a).dot(n) < 0。
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp := b
		b = c
		c = tmp
	vs.append(a)
	vs.append(b)
	vs.append(c)
	var nn := n.normalized()
	ns.append(nn)
	ns.append(nn)
	ns.append(nn)


static func _commit(vs: PackedVector3Array, ns: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = ns
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


static func _loft(x0: float, x1: float, span: Vector4, is_gold: bool, pts: Array) -> ArrayMesh:
	var grid: Array = []
	var ngrid: Array = []
	for i in range(NU + 1):
		var u := float(i) / NU
		var x := lerpf(x0, x1, u)
		var uc := (x - span.x) / (span.y - span.x)
		var s := _sample_prof(pts, uc)
		var ry := s.x
		var rz := s.y
		if is_gold:
			ry *= KRY
			rz *= _krz_ramp(u)
		var row: Array = []
		var nrow: Array = []
		for j in range(NT):
			var th := TAU * float(j) / NT
			var ct := cos(th)
			var st := sin(th)
			row.append(Vector3(x, s.z + ry * ct, rz * st))
			nrow.append(Vector3(0.0, ct / maxf(ry, 0.003), st / maxf(rz, 0.003)).normalized())
		grid.append(row)
		ngrid.append(nrow)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	for i in range(NU):
		for j in range(NT):
			var jn := (j + 1) % NT
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i][jn]
			var c: Vector3 = grid[i + 1][j]
			var d: Vector3 = grid[i + 1][jn]
			_push_tri(vs, ns, a, c, d, ngrid[i][j])
			_push_tri(vs, ns, a, d, b, ngrid[i][j])
	var dir := signf(x1 - x0)
	var c0 := Vector3(x0, _sample_prof(pts, (x0 - span.x) / (span.y - span.x)).z, 0.0)
	var c1 := Vector3(x1, _sample_prof(pts, (x1 - span.x) / (span.y - span.x)).z, 0.0)
	for j in range(NT):
		var jn := (j + 1) % NT
		_push_tri(vs, ns, c0, grid[0][j], grid[0][jn], Vector3(-dir, 0.0, 0.0))
		_push_tri(vs, ns, c1, grid[NU][j], grid[NU][jn], Vector3(dir, 0.0, 0.0))
	return _commit(vs, ns)


static func _body_mesh(is_head: bool, is_gold: bool) -> ArrayMesh:
	if is_head and not is_gold:
		if _head_crust == null:
			_head_crust = _loft(HEAD_SPAN.x, HEAD_SPAN.y, HEAD_SPAN, false, _profile(true))
		return _head_crust
	if is_head and is_gold:
		if _head_gold == null:
			_head_gold = _loft(HEAD_SPAN.z, HEAD_SPAN.w, HEAD_SPAN, true, _profile(true))
		return _head_gold
	if not is_head and not is_gold:
		if _tail_crust == null:
			_tail_crust = _loft(TAIL_SPAN.x, TAIL_SPAN.y, TAIL_SPAN, false, _profile(false))
		return _tail_crust
	if _tail_gold == null:
		_tail_gold = _loft(TAIL_SPAN.z, TAIL_SPAN.w, TAIL_SPAN, true, _profile(false))
	return _tail_gold


static func _annulus(ro_y: float, ro_z: float, ri_y: float, ri_z: float) -> ArrayMesh:
	# 在局部 x=0 平面上生成互不重叠的环面/圆盘，法线朝 -X（Tail 侧用 rotation.y=PI 翻向 +X）。
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var nseg := 48
	for j in range(nseg):
		var a0 := TAU * float(j) / nseg
		var a1 := TAU * float(j + 1) / nseg
		var o0 := Vector3(0.0, ro_y * cos(a0), ro_z * sin(a0))
		var o1 := Vector3(0.0, ro_y * cos(a1), ro_z * sin(a1))
		if ri_y <= 0.000001:
			_push_tri(vs, ns, Vector3.ZERO, o0, o1, Vector3(-1.0, 0.0, 0.0))
		else:
			var i0 := Vector3(0.0, ri_y * cos(a0), ri_z * sin(a0))
			var i1 := Vector3(0.0, ri_y * cos(a1), ri_z * sin(a1))
			_push_tri(vs, ns, o0, i0, i1, Vector3(-1.0, 0.0, 0.0))
			_push_tri(vs, ns, o0, i1, o1, Vector3(-1.0, 0.0, 0.0))
	return _commit(vs, ns)


static func _cut_mesh(idx: int) -> ArrayMesh:
	if _cut_parts.is_empty():
		_cut_parts = [
			_annulus(0.0855, 0.0442, 0.0750, 0.0375),
			_annulus(0.0750, 0.0375, 0.0650, 0.0315),
			_annulus(0.0650, 0.0315, 0.0555, 0.0260),
			_annulus(0.0555, 0.0260, 0.0, 0.0),
		]
	return _cut_parts[idx]


# ---------------------------------------------------------------------------
# 表面贴合查询（与 _loft 使用同一截面函数）
# ---------------------------------------------------------------------------

static func _gold_params(is_head: bool, x: float) -> Vector3:
	# 返回金色椭圆截面的 Vector3(gry, grz, gcy)。
	var span := HEAD_SPAN if is_head else TAIL_SPAN
	var pr := _sample_prof(_profile(is_head), (x - span.x) / (span.y - span.x))
	var ug := (x - span.z) / (span.w - span.z)
	return Vector3(pr.x * KRY, pr.y * _krz_ramp(ug), pr.z)


static func _gold_z(g: Vector3, y: float) -> float:
	var dz := (y - g.z) / maxf(g.x, 0.001)
	return g.y * sqrt(maxf(0.0, 1.0 - dz * dz))


static func _crust_z(is_head: bool, x: float, y: float) -> float:
	var sp := _profile(is_head)
	var span := HEAD_SPAN if is_head else TAIL_SPAN
	var pr := _sample_prof(sp, (x - span.x) / (span.y - span.x))
	var dy := (y - pr.z) / maxf(pr.x, 0.001)
	return pr.y * sqrt(maxf(0.0, 1.0 - dy * dy)) if absf(dy) < 1.0 else 0.0


# ---------------------------------------------------------------------------
# 切面：焦边环 + 饼皮环 + 松软心环 + 深红豆沙 + 豆粒（全部严格留在各自半侧 x 内）
# ---------------------------------------------------------------------------

static func _cut_face(p, half: Node3D, sx: float) -> void:
	var art = p.kit
	var cols := ["b25a22", "f0b356", "f8d182", "842023"]
	for i in range(4):
		var n: MeshInstance3D = art.mesh_at(half, _cut_mesh(i), Vector3(sx * 0.00025, 0.0, 0.0), Vector3.ONE, cols[i])
		if sx < 0.0:
			n.rotation.y = PI

	# 豆粒与豆沙高光：|x| 最小 0.0002，合拢时两半之间留有安全缝。
	var beans := [
		[0.0, 0.0, 0.011, 0.009, "9a2d2f"],
		[-0.017, 0.006, 0.012, 0.008, "6f1a1d"],
		[0.018, -0.005, 0.012, 0.009, "a63435"],
		[-0.029, -0.009, 0.011, 0.009, "93272a"],
		[0.031, 0.009, 0.011, 0.009, "7c1f22"],
		[-0.010, -0.014, 0.010, 0.007, "ad3738"],
		[0.011, 0.015, 0.010, 0.007, "94292c"],
		[-0.035, 0.011, 0.009, 0.008, "7a1d20"],
		[0.037, -0.011, 0.010, 0.008, "8d2528"],
		[0.004, -0.007, 0.008, 0.006, "c04944"],
		[-0.020, 0.001, 0.007, 0.006, "bf4742"],
		[0.022, 0.003, 0.008, 0.006, "b9413e"],
		[-0.004, 0.008, 0.007, 0.005, "cf564d"],
		[0.001, -0.016, 0.007, 0.005, "b53f3c"],
	]
	for b in beans:
		p.bead(half, Vector3(sx * 0.0005, b[0], b[1]), Vector3(0.0006, b[2], b[3]), b[4])

	if sx < 0.0:
		# 尾巴半侧的溢馅：切缘挤出的豆沙与尾边腹缝的一小滴溢馅（所有顶点 x < 0）。
		p.bead(half, Vector3(-0.00068, -0.047, 0.011), Vector3(0.00132, 0.020, 0.016), "8c2326")
		p.bead(half, Vector3(-0.00080, -0.054, -0.012), Vector3(0.0015, 0.017, 0.015), "9c2c2e")
		p.bead(half, Vector3(-0.00058, -0.036, -0.021), Vector3(0.0010, 0.011, 0.010), "b43c3a")
		p.bead(half, Vector3(-0.0068, -0.0848, 0.0), Vector3(0.011, 0.0085, 0.024), "8c2326")
		p.bead(half, Vector3(-0.0044, -0.0852, 0.014), Vector3(0.007, 0.0065, 0.012), "a93636")
		p.bead(half, Vector3(-0.0044, -0.0852, -0.014), Vector3(0.007, 0.0065, 0.012), "a93636")


# ---------------------------------------------------------------------------
# 鱼头细节：模压鳞纹、鱼眼、嘴线与鳃线、背鳍脆边、烤斑
# ---------------------------------------------------------------------------

static func _scale_row(p, half: Node3D, is_head: bool, u0: float, u1: float, cols: int, fracs: Array) -> void:
	var span := HEAD_SPAN if is_head else TAIL_SPAN
	for r in range(fracs.size()):
		var f: float = fracs[r]
		for c in range(cols):
			var t := float(c) / float(maxi(cols - 1, 1))
			var u := u0 + (u1 - u0) * t + (0.03 if r % 2 == 1 else 0.0)
			var x := lerpf(span.x, span.y, u)
			var gp := _gold_params(is_head, x)
			var y := gp.z + f * gp.x
			var s := clampf(gp.x / 0.082, 0.64, 1.0)
			var rot := -0.10 if f > 0.0 else (0.10 if f < 0.0 else 0.0)
			var sx := 0.030 * s
			var sy := 0.027 * s
			var sz := 0.006 * s
			for side in [-1.0, 1.0]:
				var zs := _gold_z(gp, y)
				var outer := minf(zs + 0.0023 * s, 0.0523)
				var cz := outer - sz * 0.5
				p.bead(half, Vector3(x, y, side * cz), Vector3(sx, sy, sz), "d88c35", rot)
				var tz2 := sz * 0.8
				var out2 := minf(outer + 0.0008, 0.0524)
				var cz2 := out2 - tz2 * 0.5
				p.bead(half, Vector3(x + 0.0028 * s, y, side * cz2), Vector3(sx * 0.78, sy * 0.76, tz2), "f8c86c", rot)


static func _head_details(p, head: Node3D) -> void:
	_scale_row(p, head, true, 0.10, 0.45, 4, [-0.50, 0.0, 0.50])

	# 小鱼背鳍脆边（圆润不超高 .199）。
	for bx:float in [0.028, 0.046, 0.064]:
		var uc := (bx - HEAD_SPAN.x) / (HEAD_SPAN.y - HEAD_SPAN.x)
		var pr := _sample_prof(_profile(true), uc)
		p.bead(head, Vector3(bx, pr.z + pr.x - 0.0035, 0.0), Vector3(0.020, 0.013, 0.032), "c66c26", -0.06)
		p.bead(head, Vector3(bx + 0.001, pr.z + pr.x - 0.0018, 0.0), Vector3(0.013, 0.009, 0.033), "e99c3e", -0.06)

	for side in [-1.0, 1.0]:
		# 鱼眼：烤色眼圈 + 深棕眼瞳 + 奶白高光。
		var ex := 0.140
		var ey := 0.027
		var zs := _gold_z(_gold_params(true, ex), ey)
		p.bead(head, Vector3(ex, ey, side * (zs + 0.0)), Vector3(0.029, 0.031, 0.008), "c2732a")
		p.bead(head, Vector3(ex - 0.001, ey + 0.001, side * (zs + 0.0034)), Vector3(0.021, 0.022, 0.006), "4f2820")
		p.bead(head, Vector3(ex - 0.0045, ey + 0.0055, side * (zs + 0.0062)), Vector3(0.0068, 0.0072, 0.004), "fff2d6")

		# 弧形小嘴与模压鳃线。
		for sp in [[0.175, -0.004, 0.007], [0.170, -0.013, 0.007], [0.161, -0.019, 0.0065]]:
			var mz := _gold_z(_gold_params(true, sp[0]), sp[1])
			p.bead(head, Vector3(sp[0], sp[1], side * (mz + 0.0002)), Vector3(sp[2], sp[2] * 0.85, 0.0045), "b56224")

		for g in [[0.120, 0.028], [0.118, 0.014], [0.118, 0.0], [0.118, -0.014], [0.120, -0.028]]:
			var gz := _gold_z(_gold_params(true, g[0]), g[1])
			p.bead(head, Vector3(g[0], g[1], side * (gz + 0.0002)), Vector3(0.0045, 0.010, 0.004), "d48a34")

		# 焦脆外圈上的烤制色点，全部压在深烤边上。
		for m in [[0.034, -1.0], [0.066, -1.0], [0.088, 1.0], [0.052, 1.0]]:
			var mx: float = m[0]
			var mcy: float = _sample_prof(_profile(true), (mx - HEAD_SPAN.x) / (HEAD_SPAN.y - HEAD_SPAN.x)).z
			var mry: float = _sample_prof(_profile(true), (mx - HEAD_SPAN.x) / (HEAD_SPAN.y - HEAD_SPAN.x)).x
			var my: float = mcy + m[1] * (mry - 0.0055)
			var mz2 := _crust_z(true, mx, my)
			p.bead(head, Vector3(mx, my, side * (mz2 + 0.0003)), Vector3(0.010, 0.0045, 0.003), "a9531e", m[1] * 0.3)


# ---------------------------------------------------------------------------
# 鱼尾细节：连接桥、双瓣扇形尾鳍、鳍条模压纹、后段鳞纹与尾鳍焦边压痕
# ---------------------------------------------------------------------------

static func _tail_details(p, tail: Node3D) -> void:
	_scale_row(p, tail, false, 0.14, 0.52, 3, [-0.46, 0.0, 0.46])

	# 尾柄与尾鳍连接桥（把截面末端完全包进圆润尾根）。
	p.bead(tail, Vector3(-0.123, 0.001, 0.0), Vector3(0.058, 0.078, 0.044), "c66c26")
	p.bead(tail, Vector3(-0.123, 0.001, 0.0), Vector3(0.050, 0.064, 0.047), "efa646")

	# 双瓣尾鳍：x 极值 -0.197，y 极值 ±0.0995（整鱼总长 .394、总高 .199）。
	var cx := -0.1525
	var cy := 0.05523
	for side:float in [-1.0, 1.0]:
		var lcy := cy * side
		var rot := -0.78 * side
		p.bead(tail, Vector3(cx, lcy, 0.0), Vector3(0.108, 0.064, 0.036), "c66c26", rot)
		var gpos := Vector3(cx + 0.003, lcy - 0.002 * side, 0.0)
		p.bead(tail, gpos, Vector3(0.092, 0.050, 0.039), "f1aa49", rot)

		# 每瓣三条扇形鳍条（两面都有），两端嵌在金色尾鳍内。
		for k in [-1, 0, 1]:
			var local := Vector2(0.002, k * 0.0115).rotated(rot)
			for face in [-1.0, 1.0]:
				p.bead(tail, Vector3(gpos.x + local.x, gpos.y + local.y, face * 0.0194), Vector3(0.056, 0.0042, 0.0042), "cf7e2d", rot)

		# 尾鳍外缘的三道焦脆压模印（用 block 做出模具压边的小棱角）。
		for k in [-1, 0, 1]:
			var edge_l := Vector2(0.030, k * 0.011 - 0.002 * side).rotated(rot)
			for face in [-1.0, 1.0]:
				p.block(tail, Vector3(gpos.x + edge_l.x, gpos.y + edge_l.y, face * 0.0188), Vector3(0.009, 0.0032, 0.004), "b55f22", rot)
