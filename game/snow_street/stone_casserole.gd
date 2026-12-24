extends RefCounted
## 灯下大排档最后一餐：热腾腾双耳砂锅（不含锅盖与热气，由主会话另接）。
## 由主会话调用 StoneCasserole.build(self, root)。原点在外底中心 y=0，+Y 向上，正面朝 +Z。
## 锅身外径 .428、总高 .182、单耳外伸约 .052；3/4 顶视近景构图，全部内容合并为单个顶点色网格。
## 沿用 soup_noodles.gd 的 unshaded 顶点色烘光，叠加宽暖环境反光与润亮高光，表现亮面粗陶釉与热汤油润感。

const SOUP_Y := 0.150
const POT_R := 0.214
const POT_H := 0.182

static var _L := Vector3(-0.38, 0.82, 0.43).normalized()
static var _FILL := Vector3(0.62, 0.42, -0.66).normalized()
static var _H := (Vector3(-0.38, 0.82, 0.43).normalized() + Vector3(0.0, 0.42, 0.91).normalized()).normalized()
static var _HE := (Vector3(0.30, 0.92, 0.25).normalized() + Vector3(-0.25, 0.45, 0.86).normalized()).normalized()


class Batch extends RefCounted:
	static var shared_mat: StandardMaterial3D = null
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()

	func count() -> int:
		return vs.size()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		var cr := (b - a).cross(c - a)
		if cr.length_squared() < 1e-20:
			return
		var va := a
		var vb := b
		var vc := c
		var n0 := na.normalized() if na.length_squared() > 1e-20 else Vector3.UP
		var n1 := nb.normalized() if nb.length_squared() > 1e-20 else Vector3.UP
		var n2 := nc.normalized() if nc.length_squared() > 1e-20 else Vector3.UP
		var col0 := ca
		var col1 := cb
		var col2 := cc
		# cull_back 正面绕序：(b-a)×(c-a)·normal < 0
		if cr.dot(n0 + n1 + n2) > 0.0:
			vb = c
			vc = b
			n1 = nc.normalized() if nc.length_squared() > 1e-20 else Vector3.UP
			n2 = nb.normalized() if nb.length_squared() > 1e-20 else Vector3.UP
			col1 = cc
			col2 = cb
		vs.append(va)
		vs.append(vb)
		vs.append(vc)
		ns.append(n0)
		ns.append(n1)
		ns.append(n2)
		cs.append(col0)
		cs.append(col1)
		cs.append(col2)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
		tri(a, b, c, na, nb, nc, ca, cb, cc)
		tri(a, c, d, na, nc, nd, ca, cc, cd)

	func flush(parent: Node3D, node_name: String) -> MeshInstance3D:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vs
		arrays[Mesh.ARRAY_NORMAL] = ns
		arrays[Mesh.ARRAY_COLOR] = cs
		var mesh := ArrayMesh.new()
		if vs.size() >= 3:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = mesh
		mi.position = Vector3.ZERO
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if shared_mat == null:
			shared_mat = StandardMaterial3D.new()
			shared_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			shared_mat.vertex_color_use_as_albedo = true
			shared_mat.cull_mode = BaseMaterial3D.CULL_BACK
		mi.material_override = shared_mat
		parent.add_child(mi)
		return mi


# ---------------------------------------------------------------------------
# 色彩与灯光烘焙
# ---------------------------------------------------------------------------

static func _col_c(srgb: Color, n: Vector3, gloss: float = 0.0, lift: float = 0.0) -> Color:
	var nn := n.normalized() if n.length_squared() > 1e-16 else Vector3.UP
	var c := srgb.srgb_to_linear()
	var d := maxf(nn.dot(_L), 0.0)
	var fill := maxf(nn.dot(_FILL), 0.0)
	var f := 0.58 + 0.13 * nn.y + 0.48 * d + 0.10 * fill + lift
	var out := c * f
	out.r *= 1.04
	out.b *= 0.95
	# 冬日暖色环境反光：灯笼与热汤映在釉面/汤面上的琥珀色宽反射
	var env := pow(maxf(nn.dot(_HE), 0.0), 6.0) * (0.025 + 0.30 * gloss)
	out += Color(env * 0.95, env * 0.58, env * 0.22, 0.0)
	# 来自汤面与木桌方向的暖橙反弹
	var bounce := maxf(0.30 - 0.4 * nn.y, 0.0) * 0.10
	out.r += c.r * bounce * 1.4
	out.g += c.g * bounce * 1.05
	out.b += c.b * bounce * 0.65
	if gloss > 0.0:
		var sp := pow(maxf(nn.dot(_H), 0.0), 44.0) * gloss * 0.95
		out += Color(sp, sp * 0.93, sp * 0.78, 0.0)
	out.a = 1.0
	return out


static func _col(hex: String, n: Vector3, gloss: float = 0.0, lift: float = 0.0) -> Color:
	return _col_c(Color(hex), n, gloss, lift)


static func _gf(g, i: int) -> float:
	if g is Array:
		return float(g[i])
	return float(g)


static func _gcol(c, i: int) -> Color:
	if c is Array:
		return c[i]
	return c


# ---------------------------------------------------------------------------
# 基础几何工具
# ---------------------------------------------------------------------------

static func _lathe(b: Batch, prof: Array, seg: int, row_hex: Array, gloss_rows, xf: Transform3D = Transform3D.IDENTITY, smooth: bool = true, speckle: float = 0.0) -> void:
	var pn: Array = []
	for i in prof.size():
		var acc := Vector2.ZERO
		if i > 0:
			var d0: Vector2 = prof[i] - prof[i - 1]
			if d0.length() > 1e-7:
				acc += Vector2(d0.y, -d0.x).normalized()
		if i < prof.size() - 1:
			var d1: Vector2 = prof[i + 1] - prof[i]
			if d1.length() > 1e-7:
				acc += Vector2(d1.y, -d1.x).normalized()
		if acc.length_squared() < 1e-12:
			acc = Vector2(1.0, 0.0)
		pn.append(acc.normalized())
	for i in prof.size() - 1:
		var p0: Vector2 = prof[i]
		var p1: Vector2 = prof[i + 1]
		if (p1 - p0).length_squared() < 1e-12:
			continue
		var ds := (p1 - p0).normalized()
		var sn2 := Vector2(ds.y, -ds.x)
		var h0: String = row_hex[i]
		var h1: String = row_hex[i + 1]
		var g0 := _gf(gloss_rows, i)
		var g1 := _gf(gloss_rows, i + 1)
		for j in seg:
			var ph0 := TAU * float(j) / float(seg)
			var ph1 := TAU * float(j + 1) / float(seg)
			var c0 := cos(ph0)
			var s0 := sin(ph0)
			var c1 := cos(ph1)
			var s1 := sin(ph1)
			var n0: Vector2 = pn[i] if smooth else sn2
			var n1: Vector2 = pn[i + 1] if smooth else sn2
			var nl_a := Vector3(n0.x * s0, n0.y, n0.x * c0).normalized()
			var nl_b := Vector3(n1.x * s0, n1.y, n1.x * c0).normalized()
			var nl_c := Vector3(n1.x * s1, n1.y, n1.x * c1).normalized()
			var nl_d := Vector3(n0.x * s1, n0.y, n0.x * c1).normalized()
			var a := xf * Vector3(p0.x * s0, p0.y, p0.x * c0)
			var bb := xf * Vector3(p1.x * s0, p1.y, p1.x * c0)
			var cc := xf * Vector3(p1.x * s1, p1.y, p1.x * c1)
			var d := xf * Vector3(p0.x * s1, p0.y, p0.x * c1)
			var na := (xf.basis * nl_a).normalized()
			var nb := (xf.basis * nl_b).normalized()
			var nc := (xf.basis * nl_c).normalized()
			var nd := (xf.basis * nl_d).normalized()
			var l0 := 1.0
			var l1 := 1.0
			if speckle > 0.0:
				l0 = speckle * sin(float(j) * 12.9898 + float(i) * 4.1414)
				l1 = speckle * sin(float(j + 1) * 12.9898 + float(i + 1) * 4.1414)
			b.quad(a, bb, cc, d, na, nb, nc, nd, _col(h0, na, g0, l0), _col(h1, nb, g1, l1), _col(h1, nc, g1, l1), _col(h0, nd, g0, l0))


static func _tube(b: Batch, pts: PackedVector3Array, rads: Array, sides: int, cols, gloss_rows, side_hint: Vector3 = Vector3.UP, cap: bool = true) -> void:
	var n := pts.size()
	if n < 2:
		return
	var tang: Array = []
	var nrm: Array = []
	var bnr: Array = []
	var cur_n := Vector3.ZERO
	for i in n:
		var t := (pts[mini(n - 1, i + 1)] - pts[maxi(0, i - 1)]).normalized()
		if t.length_squared() < 1e-12:
			t = Vector3.UP
		tang.append(t)
		if i == 0:
			cur_n = side_hint - t * side_hint.dot(t)
			if cur_n.length_squared() < 1e-10:
				cur_n = t.cross(Vector3.RIGHT).normalized()
			else:
				cur_n = cur_n.normalized()
		else:
			cur_n = cur_n - t * cur_n.dot(t)
			if cur_n.length_squared() < 1e-12:
				cur_n = t.cross(Vector3.FORWARD).normalized()
			else:
				cur_n = cur_n.normalized()
		var bn := t.cross(cur_n).normalized()
		nrm.append(cur_n)
		bnr.append(bn)
	var rings: Array = []
	var nrms: Array = []
	var cols_out: Array = []
	for i in n:
		var r: Vector2 = rads[i] if rads[i] is Vector2 else Vector2(float(rads[i]), float(rads[i]))
		r.x = maxf(r.x, 1e-5)
		r.y = maxf(r.y, 1e-5)
		var base_c := _gcol(cols, i)
		var gl := _gf(gloss_rows, i)
		var row_p := PackedVector3Array()
		var row_n := PackedVector3Array()
		var row_c := PackedColorArray()
		for k in sides:
			var a := TAU * float(k) / float(sides)
			var cs := cos(a)
			var sn := sin(a)
			var no: Vector3 = (nrm[i] * (cs / r.x) + bnr[i] * (sn / r.y)).normalized()
			row_p.append(pts[i] + nrm[i] * (cs * r.x) + bnr[i] * (sn * r.y))
			row_n.append(no)
			row_c.append(_col_c(base_c, no, gl))
		rings.append(row_p)
		nrms.append(row_n)
		cols_out.append(row_c)
	for i in n - 1:
		for k in sides:
			var k1 := (k + 1) % sides
			b.quad(rings[i][k], rings[i + 1][k], rings[i + 1][k1], rings[i][k1], nrms[i][k], nrms[i + 1][k], nrms[i + 1][k1], nrms[i][k1], cols_out[i][k], cols_out[i + 1][k], cols_out[i + 1][k1], cols_out[i][k1])
	if cap:
		for end in 2:
			var idx := 0 if end == 0 else n - 1
			var cn: Vector3 = -tang[idx] if end == 0 else tang[idx]
			var ccol := _col_c(_gcol(cols, idx), cn, _gf(gloss_rows, idx))
			for k in sides:
				var k1 := (k + 1) % sides
				b.tri(pts[idx], rings[idx][k], rings[idx][k1], cn, cn, cn, ccol, cols_out[idx][k], cols_out[idx][k1])


static func _ellipsoid(b: Batch, center: Vector3, radii: Vector3, basis: Basis, hex_a: String, hex_b: String, seg: int = 14, rings: int = 7, gloss: float = 0.3, lump: float = 0.0) -> void:
	var ca := Color(hex_a)
	var cb := Color(hex_b)
	var grid: Array = []
	var ngrid: Array = []
	var cgrid: Array = []
	for i in rings + 1:
		var th := PI * float(i) / float(rings)
		var row_p := PackedVector3Array()
		var row_n := PackedVector3Array()
		var row_c := PackedColorArray()
		for j in seg:
			var ph := TAU * float(j) / float(seg)
			var st := sin(th)
			var ct := cos(th)
			var wob := 1.0 + lump * (sin(3.0 * ph + 1.3) * sin(2.0 * th) * 0.6 + cos(5.0 * ph - 0.7) * sin(th) * 0.4)
			var nl := Vector3(st * cos(ph), ct, st * sin(ph))
			var pos_l := Vector3(nl.x * radii.x, nl.y * radii.y, nl.z * radii.z) * wob
			var no := (basis * Vector3(nl.x / maxf(radii.x, 1e-5), nl.y / maxf(radii.y, 1e-5), nl.z / maxf(radii.z, 1e-5))).normalized()
			row_p.append(center + basis * pos_l)
			row_n.append(no)
			var m := clampf(0.5 + 0.35 * sin(3.0 * ph + 2.0 * th) + 0.2 * cos(4.0 * th), 0.0, 1.0)
			row_c.append(_col_c(ca.lerp(cb, m * (0.35 + 0.65 * (1.0 - ct) * 0.5)), no, gloss))
		grid.append(row_p)
		ngrid.append(row_n)
		cgrid.append(row_c)
	for i in rings:
		for j in seg:
			var j1 := (j + 1) % seg
			b.quad(grid[i][j], grid[i + 1][j], grid[i + 1][j1], grid[i][j1], ngrid[i][j], ngrid[i + 1][j], ngrid[i + 1][j1], ngrid[i][j1], cgrid[i][j], cgrid[i + 1][j], cgrid[i + 1][j1], cgrid[i][j1])


static func _box_quad(b: Batch, pts: PackedVector3Array, idx: Array, no: Vector3, hex: String, gloss: float) -> void:
	var nn := no.normalized()
	var col := _col(hex, nn, gloss)
	b.quad(pts[idx[0]], pts[idx[1]], pts[idx[2]], pts[idx[3]], nn, nn, nn, nn, col, col, col, col)


static func _chamfer_box(b: Batch, center: Vector3, basis: Basis, half: Vector3, hex_top: String, hex_side: String, gloss: float) -> void:
	var c := minf(half.x, minf(half.y, half.z)) * 0.26
	var pts := PackedVector3Array()
	for i in 8:
		var sx := -1.0 if (i & 1) == 0 else 1.0
		var sy := -1.0 if (i & 2) == 0 else 1.0
		var sz := -1.0 if (i & 4) == 0 else 1.0
		pts.append(center + basis * Vector3(sx * half.x, sy * (half.y - c), sz * (half.z - c)))
		pts.append(center + basis * Vector3(sx * (half.x - c), sy * half.y, sz * (half.z - c)))
		pts.append(center + basis * Vector3(sx * (half.x - c), sy * (half.y - c), sz * half.z))
	for s in [-1.0, 1.0]:
		var ix := []
		for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			ix.append(3 * int((0 if s < 0 else 1) + (2 if q[0] > 0 else 0) + (4 if q[1] > 0 else 0)))
		_box_quad(b, pts, ix, basis * Vector3(s, 0, 0), hex_side, gloss)
		var iy := []
		for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			iy.append(3 * int((0 if q[0] < 0 else 1) + (2 if s > 0 else 0) + (4 if q[1] > 0 else 0)) + 1)
		_box_quad(b, pts, iy, basis * Vector3(0, s, 0), hex_top if s > 0 else hex_side, gloss)
		var iz := []
		for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			iz.append(3 * int((0 if q[0] < 0 else 1) + (2 if q[1] > 0 else 0) + (4 if q[1] > 0 else 0)) + 2)
		_box_quad(b, pts, iz, basis * Vector3(0, 0, s), hex_side, gloss)
	for pair in [[-1, -1], [-1, 1], [1, -1], [1, 1]]:
		var u: float = pair[0]
		var v: float = pair[1]
		var x0 := (2 if u > 0 else 0) + (4 if v > 0 else 0)
		_box_quad(b, pts, [3 * x0 + 1, 3 * x0 + 2, 3 * (x0 + 1) + 2, 3 * (x0 + 1) + 1], basis * Vector3(0, u, v).normalized(), hex_top, gloss)
		var y0 := (1 if u > 0 else 0) + (4 if v > 0 else 0)
		_box_quad(b, pts, [3 * y0, 3 * y0 + 2, 3 * (y0 + 2) + 2, 3 * (y0 + 2)], basis * Vector3(u, 0, v).normalized(), hex_top, gloss)
		var z0 := (1 if u > 0 else 0) + (2 if v > 0 else 0)
		_box_quad(b, pts, [3 * z0, 3 * z0 + 1, 3 * (z0 + 2) + 1, 3 * (z0 + 2)], basis * Vector3(u, v, 0).normalized(), hex_top, gloss)
	for i in 8:
		var sx := -1.0 if (i & 1) == 0 else 1.0
		var sy := -1.0 if (i & 2) == 0 else 1.0
		var sz := -1.0 if (i & 4) == 0 else 1.0
		var no := (basis * Vector3(sx, sy, sz)).normalized()
		b.tri(pts[3 * i], pts[3 * i + 1], pts[3 * i + 2], no, no, no, _col(hex_top, no, gloss), _col(hex_top, no, gloss), _col(hex_top, no, gloss))


static func _grid_normals_local(grid: Array, hint: Vector3) -> Array:
	var nu := grid.size() - 1
	var nv:int = grid[0].size() - 1
	var out: Array = []
	for i in nu + 1:
		var row: Array = []
		for j in nv + 1:
			var p00: Vector3 = grid[maxi(0, i - 1)][j]
			var p10: Vector3 = grid[mini(nu, i + 1)][j]
			var p01: Vector3 = grid[i][maxi(0, j - 1)]
			var p11: Vector3 = grid[i][mini(nv, j + 1)]
			var n := (p10 - p00).cross(p11 - p01)
			if n.dot(hint) < 0.0:
				n = -n
			if n.length_squared() < 1e-12:
				n = hint
			row.append(n.normalized())
		out.append(row)
	return out


# ---------------------------------------------------------------------------
# 锅身、露胎锅耳与汤面
# ---------------------------------------------------------------------------

static func _build_pot(b: Batch) -> void:
	# [半径 r, 高度 y, 色值, 光泽]：y=0 圈足触地，外径最大 .214，口沿顶 y=.182
	# 露胎部位：圈足底、口沿顶一圈干爽陶胎；其余为暖黑褐粗陶亮釉（含铁锈棕窑变与细砂点）
	var table := [
		[0.0, 0.0045, "5a3d2b", 0.05],
		[0.104, 0.0045, "6b4933", 0.04],
		[0.109, 0.0, "7a553b", 0.04],
		[0.131, 0.0, "835c40", 0.04],
		[0.135, 0.0038, "6d4b34", 0.05],
		[0.139, 0.0095, "3b251a", 0.34],
		[0.151, 0.020, "42291c", 0.44],
		[0.168, 0.038, "4b2e1f", 0.48],
		[0.186, 0.062, "563423", 0.50],
		[0.199, 0.090, "603b28", 0.52],
		[0.208, 0.118, "683f2a", 0.54],
		[0.2125, 0.140, "6b422c", 0.54],
		[0.2138, 0.155, "74492f", 0.52],
		[0.2140, 0.164, "7a4e33", 0.50],
		[0.2134, 0.1715, "6b432c", 0.42],
		[0.2114, 0.1774, "9c704d", 0.10],
		[0.2074, 0.1812, "b4855e", 0.06],
		[0.2026, 0.1820, "bc8d66", 0.06],
		[0.1982, 0.1811, "a97b56", 0.08],
		[0.1954, 0.1772, "5d3824", 0.40],
		[0.1944, 0.1690, "54311f", 0.42],
		[0.1928, 0.1580, "6c4327", 0.44],
		[0.1910, 0.1500, "7a4c28", 0.46],
		[0.1830, 0.1200, "5e3a20", 0.30],
		[0.1620, 0.0740, "53321c", 0.25],
		[0.1280, 0.0420, "4d2e19", 0.22],
		[0.0, 0.0330, "4d2e19", 0.22],
	]
	var prof: Array = []
	var rhex: Array = []
	var rgls: Array = []
	for row in table:
		prof.append(Vector2(row[0], row[1]))
		rhex.append(row[2])
		rgls.append(row[3])
	_lathe(b, prof, 64, rhex, rgls, Transform3D.IDENTITY, true, 0.028)


static func _catmull(pts: Array, t: float) -> Vector3:
	var n := pts.size()
	var ft := clampf(t, 0.0, 1.0) * float(n - 1)
	var i := mini(int(ft), n - 2)
	var u := ft - float(i)
	var p0: Vector3 = pts[maxi(i - 1, 0)]
	var p1: Vector3 = pts[i]
	var p2: Vector3 = pts[i + 1]
	var p3: Vector3 = pts[mini(i + 2, n - 1)]
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u)


static func _build_handles(b: Batch) -> void:
	# 双耳位于 ±X，拱环抓握处露胎哑光粗陶、根部接亮釉；单耳最外缘 x≈.266（外伸 .052）
	var ctrl := [
		Vector3(0.196, 0.147, -0.049),
		Vector3(0.236, 0.153, -0.046),
		Vector3(0.2542, 0.158, -0.026),
		Vector3(0.2558, 0.160, 0.0),
		Vector3(0.2542, 0.158, 0.026),
		Vector3(0.236, 0.153, 0.046),
		Vector3(0.196, 0.147, 0.049),
	]
	var steps := 22
	for s in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		var rads: Array = []
		var cols: Array = []
		var gls: Array = []
		for i in steps + 1:
			var t := float(i) / float(steps)
			var p := _catmull(ctrl, t)
			pts.append(Vector3(p.x * s, p.y, p.z))
			var taper := sin(PI * clampf(t, 0.04, 0.96))
			rads.append(Vector2(lerpf(0.0125, 0.0102, taper), lerpf(0.0135, 0.0122, taper)))
			var crown := smoothstep(0.14, 0.30, t) * (1.0 - smoothstep(0.70, 0.86, t))
			var raw := Color("a67852").lerp(Color("b98c64"), 0.5 + 0.5 * sin(t * 31.0))
			cols.append(Color("603b26").lerp(raw, crown))
			gls.append(lerpf(0.40, 0.05, crown))
		_tube(b, pts, rads, 10, cols, gls, Vector3(s, 0, 0), false)


static func _build_broth(b: Batch) -> void:
	# 清透琥珀高汤：靠锅壁微弯月面爬升，汤面平缓；后左一弯暖灯柔亮倒影
	var prof := [
		Vector2(0.1922, SOUP_Y + 0.0016),
		Vector2(0.1890, SOUP_Y + 0.0004),
		Vector2(0.1780, SOUP_Y + 0.0001),
		Vector2(0.1400, SOUP_Y - 0.0002),
		Vector2(0.0900, SOUP_Y - 0.0003),
		Vector2(0.0400, SOUP_Y - 0.0003),
		Vector2(0.0, SOUP_Y - 0.0003),
	]
	var rhex := ["e5a546", "e39f3d", "d89330", "d58c2c", "cf8628", "cc8226", "ca8025"]
	_lathe(b, prof, 56, rhex, 0.62)
	for k in 9:
		var t := float(k) / 8.0
		var cx := lerpf(-0.106, -0.042, t)
		var cz := lerpf(-0.110, -0.126, t)
		_ellipsoid(b, Vector3(cx, SOUP_Y - 0.0002, cz), Vector3(0.0125, 0.00045, 0.0034), Basis(Vector3.UP, -0.25), "f7c86c", "f2bc56", 10, 3, 0.75)


# ---------------------------------------------------------------------------
# 娃娃菜、白萝卜、花刀香菇、胡萝卜小花、肉圆豆腐、葱花油星
# ---------------------------------------------------------------------------

static func _cabbage_leaf(b: Batch, pos: Vector3, yaw: float, length: float, blade_hw: float, theta0: float, theta1: float, rise: float, phase: float, roll: float) -> void:
	# 娃娃菜叶：奶白厚叶梗贴汤而设，嫩黄绿叶身杯状拱起、叶尖翻卷、边缘细波与侧脉压痕
	var nu := 10
	var nv := 8
	var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, roll), pos)
	var zc: Array = [0.0]
	var yc: Array = [0.0]
	var acc_z := 0.0
	var acc_y := 0.0
	var ds := length / float(nu)
	for i in range(1, nu + 1):
		var um := (float(i) - 0.5) / float(nu)
		var th := lerpf(theta0, theta1, um)
		acc_z += ds * cos(th)
		acc_y += ds * sin(th)
		zc.append(acc_z)
		yc.append(acc_y)
	var max_y := 1e-5
	for v in yc:
		max_y = maxf(max_y, float(v))
	var top_l: Array = []
	for i in nu + 1:
		var u := float(i) / float(nu)
		var yy0: float = float(yc[i]) / max_y * rise
		var zz0: float = zc[i]
		var env := pow(maxf(0.0, sin(PI * (0.07 + 0.90 * u))), 0.62)
		var hw := lerpf(0.0128, blade_hw, smoothstep(0.10, 0.52, u)) * env + 0.0012
		var row: Array = []
		for j in nv + 1:
			var v := -1.0 + 2.0 * float(j) / float(nv)
			var av := absf(v)
			var cup := (0.0068 * v * v) * (0.35 + 0.85 * u)
			var ruffle := (0.0024 * sin(u * 33.0 + v * 3.4 + phase) + 0.0012 * sin(u * 61.0 - phase)) * pow(av, 2.0) * smoothstep(0.16, 0.52, u)
			var vein := 0.00042 * sin(av * 19.0 - u * 26.0) * (1.0 - av) * smoothstep(0.2, 0.5, u)
			var rib := 0.0014 * (1.0 - smoothstep(0.0, 0.38, av)) * (1.0 - 0.6 * u)
			var lat := v * hw * (1.0 + 0.06 * sin(u * 21.0 + phase) * av)
			row.append(Vector3(lat, yy0 + cup + ruffle + vein + rib, zz0 - 0.004 * u * u * av * av))
		top_l.append(row)
	var n_l := _grid_normals_local(top_l, Vector3.UP)
	var ca_stalk := Color("f4efd6")
	var ca_mid := Color("dfe6a8")
	var ca_leaf := Color("a9c954")
	var ca_rim := Color("8ebb45")
	var top_w: Array = []
	var bot_w: Array = []
	var top_nw: Array = []
	var bot_nw: Array = []
	var top_c: Array = []
	var bot_c: Array = []
	for i in nu + 1:
		var u := float(i) / float(nu)
		var tr: Array = []
		var br: Array = []
		var tnr: Array = []
		var bnr: Array = []
		var tc: Array = []
		var bc: Array = []
		for j in nv + 1:
			var v := -1.0 + 2.0 * float(j) / float(nv)
			var av := absf(v)
			var nl: Vector3 = n_l[i][j]
			var thick := lerpf(0.0054, 0.0012, u) * (1.0 - 0.52 * v * v)
			var pw: Vector3 = xf * top_l[i][j]
			var bw: Vector3 = xf * (top_l[i][j] - nl * thick)
			var nw := (xf.basis * nl).normalized()
			tr.append(pw)
			br.append(bw)
			tnr.append(nw)
			bnr.append(-nw)
			var base_col := ca_stalk.lerp(ca_mid, smoothstep(0.14, 0.48, u)).lerp(ca_leaf, smoothstep(0.34, 0.85, u) * 0.85)
			base_col = base_col.lerp(ca_rim, av * 0.38 * smoothstep(0.25, 0.7, u))
			var crinkle := 0.045 * sin(u * 33.0 + v * 3.4 + phase) * smoothstep(0.3, 0.6, u)
			if crinkle >= 0.0:
				base_col = base_col.lightened(crinkle)
			else:
				base_col = base_col.darkened(-crinkle)
			tc.append(_col_c(base_col, nw, 0.28))
			bc.append(_col_c(ca_mid.darkened(0.06).lerp(ca_leaf, u * 0.55), -nw, 0.18))
		top_w.append(tr)
		bot_w.append(br)
		top_nw.append(tnr)
		bot_nw.append(bnr)
		top_c.append(tc)
		bot_c.append(bc)
	for i in nu:
		for j in nv:
			b.quad(top_w[i][j], top_w[i + 1][j], top_w[i + 1][j + 1], top_w[i][j + 1], top_nw[i][j], top_nw[i + 1][j], top_nw[i + 1][j + 1], top_nw[i][j + 1], top_c[i][j], top_c[i + 1][j], top_c[i + 1][j + 1], top_c[i][j + 1])
			b.quad(bot_w[i][j], bot_w[i + 1][j], bot_w[i + 1][j + 1], bot_w[i][j + 1], bot_nw[i][j], bot_nw[i + 1][j], bot_nw[i + 1][j + 1], bot_nw[i][j + 1], bot_c[i][j], bot_c[i + 1][j], bot_c[i + 1][j + 1], bot_c[i][j + 1])
	# 四周边缘封口：外法线取相邻内点的反方向在切平面上的投影
	var edge_hex := "e6e9be"
	for i in [0, nu]:
		var other := 1 if i == 0 else nu - 1
		for j in nv:
			var en:Vector3 = ((top_w[i][j + 1] + top_w[i][j]) * 0.5 - (top_w[other][j + 1] + top_w[other][j]) * 0.5)
			var nn: Vector3 = (top_nw[i][j] + top_nw[i][j + 1]).normalized()
			en = (en - nn * en.dot(nn)).normalized()
			b.quad(top_w[i][j], top_w[i][j + 1], bot_w[i][j + 1], bot_w[i][j], en, en, en, en, _col(edge_hex, en, 0.18), _col(edge_hex, en, 0.18), _col(edge_hex, en, 0.15), _col(edge_hex, en, 0.15))
	for j in [0, nv]:
		var other_j := 1 if j == 0 else nv - 1
		for i in nu:
			var en:Vector3 = (top_w[i][j] - top_w[i][other_j])
			var nn: Vector3 = top_nw[i][j]
			en = (en - nn * en.dot(nn)).normalized()
			b.quad(top_w[i][j], top_w[i + 1][j], bot_w[i + 1][j], bot_w[i][j], en, en, en, en, _col(edge_hex, en, 0.18), _col(edge_hex, en, 0.18), _col(edge_hex, en, 0.15), _col(edge_hex, en, 0.15))


static func _radish(b: Batch, pos: Vector3, yaw: float, tilt: float, radius: float) -> void:
	# 白萝卜半月厚片：平切面朝上微倾，奶白半透明感、外圈煨汤微黄、倒角圆润
	var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt), pos)
	var seg := 16
	var ht := 0.0058
	var arcs_r: Array = []
	var arcs_b: Array = []
	for j in seg + 1:
		var a := PI * float(j) / float(seg)
		var dir := Vector3(cos(a), 0.0, sin(a))
		arcs_r.append(xf * (dir * (radius * 0.86) + Vector3(0, ht, 0)))
		arcs_b.append(xf * (dir * radius + Vector3(0, ht - 0.0017, 0)))
	var bot_b: Array = []
	for j in seg + 1:
		var a := PI * float(j) / float(seg)
		bot_b.append(xf * (Vector3(cos(a), 0.0, sin(a)) * radius + Vector3(0, -ht, 0)))
	var top_c := xf * Vector3(0, ht, 0)
	var bot_c := xf * Vector3(0, -ht, 0)
	var n_up := (xf.basis * Vector3.UP).normalized()
	var n_dn := -n_up
	var col_in := _col("f8f5eb", n_up, 0.34)
	var col_out := _col("ece6d2", n_up, 0.30)
	for j in seg + 1:
		var j1 := (j + 1) if j < seg else 0
		b.tri(top_c, arcs_r[j], arcs_r[j1], n_up, n_up, n_up, col_in, col_out, col_out)
		b.quad(arcs_r[j], arcs_b[j], arcs_b[j1], arcs_r[j1], n_up, n_up, n_up, n_up, col_out, _col("e3dac2", n_up, 0.28), _col("e3dac2", n_up, 0.28), col_out)
		var sn := (xf.basis * Vector3(cos(PI * (float(j) + 0.5) / float(seg)), 0.0, sin(PI * (float(j) + 0.5) / float(seg)))).normalized()
		b.quad(arcs_b[j], bot_b[j], bot_b[j1], arcs_b[j1], sn, sn, sn, sn, _col("e3dac2", sn, 0.28), _col("ddd3ba", sn, 0.22), _col("ddd3ba", sn, 0.22), _col("e3dac2", sn, 0.28))
	for j in seg + 1:
		var j1 := (j + 1) if j < seg else 0
		b.tri(bot_c, bot_b[j1], bot_b[j], n_dn, n_dn, n_dn, _col("e8e0cb", n_dn, 0.2), _col("e8e0cb", n_dn, 0.2), _col("e8e0cb", n_dn, 0.2))


static func _shiitake(b: Batch, pos: Vector3, normal: Vector3, radius: float, phase: float) -> void:
	# 切花刀香菇：深色油亮菇盖刻五芒花刀，刀口露出奶白菇肉；菇柄与菌褶底托浸在汤里
	var ny := normal.normalized()
	var nx := ny.cross(Vector3.FORWARD if absf(ny.z) < 0.9 else Vector3.RIGHT).normalized()
	var nz := nx.cross(ny).normalized()
	var basis := Basis(nx, ny, nz)
	var seg := 40
	var nr := 7
	var height := radius * 0.58
	var grid_l: Array = []
	var m_l: Array = []
	for i in nr + 1:
		var th := PI * 0.5 * float(i) / float(nr)
		var row: Array = []
		var mrow: Array = []
		for j in seg:
			var ph := TAU * float(j) / float(seg)
			var best_d := 99.0
			for k in 5:
				var cut_ph := phase + TAU * float(k) / 5.0
				var dd := absf(wrapf(ph - cut_ph + PI, 0.0, TAU) - PI)
				best_d = minf(best_d, dd)
			var m := 1.0 - smoothstep(0.072, 0.165, best_d)
			var sin_t := sin(th)
			var wob := 1.0 + (1.0 - m) * 0.03 * sin(3.0 * ph + phase)
			var rr := radius * sin_t * (1.0 - 0.14 * m) * wob
			var yy := height * cos(th) - 0.0048 * m * (0.30 + 0.70 * sin_t)
			row.append(Vector3(rr * cos(ph), yy, rr * sin(ph)))
			mrow.append(m)
		grid_l.append(row)
		m_l.append(mrow)
	var nl := _grid_normals_local(grid_l, Vector3.UP)
	var gw: Array = []
	var gn: Array = []
	var gc: Array = []
	for i in nr + 1:
		var wr: Array = []
		var wnr: Array = []
		var wc: Array = []
		for j in seg:
			var m: float = m_l[i][j]
			var p: Vector3 = pos + basis * grid_l[i][j]
			var n:Vector3 = (basis * nl[i][j]).normalized()
			var th_r := float(i) / float(nr)
			var skin := Color("4a2b1c").lerp(Color("683d26"), sin(th_r * PI * 0.5) * 0.55).darkened(0.16 * pow(th_r, 4.0))
			var bevel := Color("b58958")
			var flesh := Color("f0dec2").lerp(Color("e5cb9f"), m * 0.45)
			var ccol := skin.lerp(bevel, clampf(m * 1.9, 0.0, 1.0)).lerp(flesh, smoothstep(0.34, 0.80, m))
			wr.append(p)
			wnr.append(n)
			wc.append(_col_c(ccol, n, lerpf(0.42, 0.24, m)))
		gw.append(wr)
		gn.append(wnr)
		gc.append(wc)
	for i in nr:
		for j in seg:
			var j1 := (j + 1) % seg
			b.quad(gw[i][j], gw[i + 1][j], gw[i + 1][j1], gw[i][j1], gn[i][j], gn[i + 1][j], gn[i + 1][j1], gn[i][j1], gc[i][j], gc[i + 1][j], gc[i + 1][j1], gc[i][j1])
	# 菌褶底面圆环 + 菇柄
	var inner_pts: Array = []
	var in_norm := -ny
	var c_gill := _col("d9c39b", in_norm, 0.18)
	for j in seg:
		var ph := TAU * float(j) / float(seg)
		inner_pts.append(pos + basis * Vector3(0.0092 * cos(ph), -0.0012, 0.0092 * sin(ph)))
	for j in seg:
		var j1 := (j + 1) % seg
		b.quad(gw[nr][j], inner_pts[j], inner_pts[j1], gw[nr][j1], in_norm, in_norm, in_norm, in_norm, c_gill, c_gill, c_gill, c_gill)
	var spts := PackedVector3Array([pos + basis * Vector3(0, -0.0015, 0), pos + basis * Vector3(0, -0.018, 0)])
	_tube(b, spts, [0.0094, 0.0084], 10, Color("e6d5b3"), 0.2, nx, true)


static func _carrot_flower(b: Batch, pos: Vector3, basis: Basis, radius: float) -> void:
	# 胡萝卜刻五瓣梅花片：浅芯橙心、润亮切面、圆润花瓣缺口，斜倚肉圆面向 3/4 主视
	var seg := 50
	var ht := 0.0034
	var rings_h := [ht + 0.0005, ht, ht - 0.0012, -ht + 0.0008]
	var r_rings: Array = []
	var n_up := (basis * Vector3.UP).normalized()
	for k in 4:
		var row: Array = []
		var frac: float = [0.62, 0.88, 1.0, 1.0][k]
		var hy: float = rings_h[k]
		for j in seg:
			var a := TAU * float(j) / float(seg)
			var rp := radius * (0.73 + 0.27 * cos(5.0 * a)) * frac
			row.append(pos + basis * Vector3(rp * cos(a), hy, rp * sin(a)))
		r_rings.append(row)
	var top_c := pos + basis * Vector3(0, ht + 0.0005, 0)
	var bot_c := pos + basis * Vector3(0, -ht, 0)
	for j in seg:
		var j1 := (j + 1) % seg
		b.tri(top_c, r_rings[0][j], r_rings[0][j1], n_up, n_up, n_up, _col("ff9f3e", n_up, 0.38), _col("ffa042", n_up, 0.38), _col("ffa042", n_up, 0.38))
		b.quad(r_rings[0][j], r_rings[1][j], r_rings[1][j1], r_rings[0][j1], n_up, n_up, n_up, n_up, _col("ffa042", n_up, 0.38), _col("f78324", n_up, 0.38), _col("f78324", n_up, 0.38), _col("ffa042", n_up, 0.38))
		b.quad(r_rings[1][j], r_rings[2][j], r_rings[2][j1], r_rings[1][j1], n_up, n_up, n_up, n_up, _col("f78324", n_up, 0.38), _col("f1731c", n_up, 0.36), _col("f1731c", n_up, 0.36), _col("f78324", n_up, 0.38))
		var a := TAU * (float(j) + 0.5) / float(seg)
		var sn := (basis * Vector3(cos(a), 0.0, sin(a))).normalized()
		b.quad(r_rings[2][j], r_rings[3][j], r_rings[3][j1], r_rings[2][j1], sn, sn, sn, sn, _col("e86d19", sn, 0.32), _col("dd6415", sn, 0.28), _col("dd6415", sn, 0.28), _col("e86d19", sn, 0.32))
		b.tri(bot_c, r_rings[3][j1], r_rings[3][j], -n_up, -n_up, -n_up, _col("e26f1b", -n_up, 0.2), _col("e26f1b", -n_up, 0.2), _col("e26f1b", -n_up, 0.2))


static func _scallion_ring(b: Batch, pos: Vector3, basis: Basis, ro: float, h: float) -> void:
	var ri := ro * 0.62
	var prof := [Vector2(ri, 0.0), Vector2(ro, 0.0), Vector2(ro, h), Vector2(ri, h)]
	_lathe(b, prof, 8, ["3c8c35", "4da843", "b5e17e", "6bc053"], 0.22, Transform3D(basis, pos), false)


static func _bubble_dome(b: Batch, pos: Vector3, r: float) -> void:
	var h := r * 0.64
	var prof := [Vector2(0.0, 0.0), Vector2(r, 0.0), Vector2(r * 0.86, h * 0.58), Vector2(r * 0.45, h * 0.93), Vector2(0.0, h)]
	_lathe(b, prof, 8, ["d48b28", "e5a53a", "f4c15c", "ffd97e", "ffe49c"], 0.72, Transform3D.IDENTITY.translated(pos), true)


static func _oil_lens(b: Batch, pos: Vector3, r: float) -> void:
	var prof := [Vector2(0.0, 0.0), Vector2(r, 0.0), Vector2(r * 0.72, r * 0.20), Vector2(0.0, r * 0.26)]
	_lathe(b, prof, 8, ["e89a26", "f2ad32", "ffd260", "ffe285"], 0.80, Transform3D.IDENTITY.translated(pos), true)


static func _clear_of_food(x: float, z: float, fp: Array, margin: float) -> bool:
	var p := Vector2(x, z)
	for f in fp:
		var v: Vector3 = f
		if p.distance_to(Vector2(v.x, v.y)) < v.z + margin:
			return false
	return true


# ---------------------------------------------------------------------------
# 入口：单网格合并交付
# ---------------------------------------------------------------------------

static func build(p, root: Node3D) -> void:
	if root == null:
		return
	var b := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122412
	var fp: Array = []

	_build_pot(b)
	_build_handles(b)
	_build_broth(b)

	# 娃娃菜：六片沿锅内壁向中心舒展、自然翻卷；正前方留空突出胡萝卜小花与汤面
	var leaves := [
		[-2.45, 0.161, 0.144, 0.088, 0.030, 0.24, 2.32, 0.0242, 0.3, 0.12],
		[3.08, 0.160, 0.144, 0.084, 0.028, 0.22, 2.22, 0.0248, 1.7, -0.10],
		[2.32, 0.161, 0.144, 0.089, 0.031, 0.26, 2.30, 0.0234, 2.9, -0.14],
		[-1.62, 0.162, 0.145, 0.079, 0.027, 0.20, 1.92, 0.0215, 4.1, 0.10],
		[1.52, 0.162, 0.145, 0.080, 0.027, 0.22, 1.96, 0.0220, 5.3, -0.08],
		[-0.78, 0.158, 0.145, 0.067, 0.023, 0.18, 1.42, 0.0145, 0.9, 0.06],
	]
	for lf in leaves:
		var phi: float = lf[0]
		var rb: float = lf[1]
		var pos := Vector3(rb * sin(phi), lf[2], rb * cos(phi))
		_cabbage_leaf(b, pos, phi + PI, lf[3], lf[4], float(lf[5]), float(lf[6]), float(lf[7]), float(lf[8]), float(lf[9]))

	# 香菇三朵（五芒花刀，露出奶白刀口）
	var mush := [
		[Vector3(-0.068, 0.154, -0.042), Vector3(-0.20, 0.95, 0.24), 0.0285, 0.30],
		[Vector3(0.086, 0.1535, -0.024), Vector3(0.24, 0.94, 0.25), 0.0270, 0.85],
		[Vector3(-0.012, 0.153, -0.098), Vector3(-0.06, 0.97, -0.14), 0.0255, 0.05],
	]
	for m in mush:
		_shiitake(b, m[0], m[1], m[2], m[3])
		fp.append(Vector3(m[0].x, m[0].z, m[2] * 0.92))

	# 白萝卜半月厚片五片
	var rads := [
		[Vector3(-0.034, 0.1518, 0.124), -0.45, 0.10, 0.0255],
		[Vector3(0.074, 0.1516, 0.126), 0.85, -0.08, 0.0240],
		[Vector3(-0.134, 0.1514, 0.004), 1.75, 0.12, 0.0245],
		[Vector3(0.138, 0.1514, -0.036), -1.20, -0.10, 0.0235],
		[Vector3(-0.092, 0.1512, -0.112), 2.60, 0.08, 0.0235],
	]
	for rd in rads:
		_radish(b, rd[0], rd[1], rd[2], rd[3])
		fp.append(Vector3(rd[0].x, rd[0].z, rd[3] * 0.85))

	# 豆腐五块（切角软方，微斜浸汤）
	var tofus := [
		[Vector3(-0.098, 0.1545, 0.082), 0.42, 0.14],
		[Vector3(0.114, 0.154, 0.024), -0.48, -0.12],
		[Vector3(-0.046, 0.1535, 0.012), 0.88, 0.10],
		[Vector3(0.070, 0.1535, -0.106), -0.26, -0.14],
		[Vector3(-0.124, 0.1525, -0.056), 0.18, 0.12],
	]
	var tofu_n: Array = []
	for tf in tofus:
		var tp: Vector3 = tf[0]
		var yaw: float = tf[1]
		var tx: float = tf[2]
		var bas := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tx)
		_chamfer_box(b, tp, bas, Vector3(0.0165, 0.0110, 0.0152), "f5eed7", "eadcb9", 0.26)
		tofu_n.append(bas * Vector3.UP)
		fp.append(Vector3(tp.x, tp.z, 0.020))

	# 肉圆五颗（手揉微凹凸，酱金棕润亮）；其中一颗正好托在胡萝卜小花背后
	var meats := [
		[Vector3(-0.050, 0.1562, 0.066), 0.0215],
		[Vector3(0.036, 0.1555, 0.064), 0.0215],
		[Vector3(0.096, 0.1558, 0.070), 0.0210],
		[Vector3(-0.108, 0.1552, 0.034), 0.0205],
		[Vector3(0.028, 0.1548, -0.030), 0.0210],
	]
	var meat_tops: Array = []
	for i in meats.size():
		var mp: Vector3 = meats[i][0]
		var mr: float = meats[i][1]
		var bas_m := Basis(Vector3.UP, float(i) * 1.1) * Basis(Vector3.RIGHT, 0.12 * (float(i) - 2.0) * 0.4)
		_ellipsoid(b, mp, Vector3(mr, mr * 0.88, mr * 0.96), bas_m, "b06f3d", "8a4f29", 16, 8, 0.36, 0.055)
		meat_tops.append(mp + Vector3(0, mr * 0.88 * 0.94, 0))
		fp.append(Vector3(mp.x, mp.z, mr * 0.95))

	# 胡萝卜刻花一朵：五瓣小花斜倚在肉圆旁，花面迎向 +Z 的 3/4 镜头
	var flower_n := Vector3(0.10, 0.83, 0.55).normalized()
	var flower_x := Vector3.RIGHT - flower_n * flower_n.x
	flower_x = flower_x.normalized()
	var flower_basis := Basis(flower_x, flower_n, flower_x.cross(flower_n).normalized())
	_carrot_flower(b, Vector3(0.024, 0.1625, 0.095), flower_basis, 0.0238)
	fp.append(Vector3(0.024, 0.095, 0.025))

	# 葱花：落在肉圆顶、豆腐顶与汤面空隙，不悬空
	for i in meat_tops.size():
		var c0: Vector3 = meat_tops[i]
		for k in 2:
			var ox := (0.0048 if k == 0 else -0.0042) + rng.randf_range(-0.0012, 0.0012)
			var oz := (0.0036 if k == 0 else -0.0038) + rng.randf_range(-0.0012, 0.0012)
			var mp: Vector3 = meats[i][0]
			var mr: float = meats[i][1]
			var ry := mr * 0.88
			var ys := mp.y + ry * sqrt(maxf(0.0, 1.0 - (ox / mr) * (ox / mr) - (oz / mr) * (oz / mr)))
			var nn := Vector3(ox / mr, ys - mp.y, oz / mr).normalized()
			var bx := nn.cross(Vector3.FORWARD).normalized()
			_scallion_ring(b, Vector3(c0.x + ox, ys - 0.0003, c0.z + oz), Basis(bx, nn, bx.cross(nn).normalized()), rng.randf_range(0.0024, 0.0031), 0.0021)
	for i in tofus.size():
		var tp: Vector3 = tofus[i][0]
		var up: Vector3 = tofu_n[i]
		var tx := up.cross(Vector3.FORWARD).normalized()
		var tz := up.cross(tx).normalized()
		for k in 2:
			var off := tx * rng.randf_range(-0.007, 0.007) + tz * rng.randf_range(-0.006, 0.006)
			var bp := Vector3(tp.x, tp.y + 0.0105, tp.z) + off
			_scallion_ring(b, bp, Basis(tx, up, tz), rng.randf_range(0.0022, 0.0029), 0.0017)

	var placed_g := 0
	var tries := 0
	while placed_g < 15 and tries < 300:
		tries += 1
		var rr := sqrt(rng.randf()) * 0.168
		var a := rng.randf() * TAU
		var x := cos(a) * rr
		var z := sin(a) * rr
		if not _clear_of_food(x, z, fp, 0.006):
			continue
		var tilt_g := Vector3(rng.randf_range(-0.22, 0.22), 1.0, rng.randf_range(-0.22, 0.22)).normalized()
		var bx := tilt_g.cross(Vector3.FORWARD).normalized()
		_scallion_ring(b, Vector3(x, SOUP_Y + 0.0003, z), Basis(bx, tilt_g, bx.cross(tilt_g).normalized()), rng.randf_range(0.0022, 0.0032), 0.0017)
		fp.append(Vector3(x, z, 0.0045))
		placed_g += 1
	# 翠绿葱段小粒撒在菇盖边与汤面
	for i in 14:
		var rr := sqrt(rng.randf()) * 0.160
		var a := float(i) * 2.39996 + 0.7
		var x := cos(a) * rr
		var z := sin(a) * rr
		if not _clear_of_food(x, z, fp, 0.004):
			continue
		var bas_g := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.18, 0.18))
		_chamfer_box(b, Vector3(x, SOUP_Y + 0.0011, z), bas_g, Vector3(0.0027, 0.0011, 0.0044), "63be4a", "42983a", 0.24)

	# 冒泡小泡：沿锅壁聚一圈沸腾泡群，再在菇与叶边补零散泡与破裂泡圈
	for i in 26:
		var a := -PI * 0.92 + float(i) / 25.0 * PI * 1.84
		var rr := rng.randf_range(0.181, 0.1865)
		_bubble_dome(b, Vector3(sin(a) * rr, SOUP_Y - 0.0002, cos(a) * rr), rng.randf_range(0.0020, 0.0044))
	var bcount := 0
	tries = 0
	while bcount < 18 and tries < 250:
		tries += 1
		var rr := sqrt(rng.randf()) * 0.160
		var a := rng.randf() * TAU
		var x := cos(a) * rr
		var z := sin(a) * rr
		if not _clear_of_food(x, z, fp, 0.004):
			continue
		_bubble_dome(b, Vector3(x, SOUP_Y - 0.0002, z), rng.randf_range(0.0018, 0.0042))
		bcount += 1

	# 油星：成簇金亮油花，浮在清透汤面与食材间隙
	var clusters := [Vector2(-0.06, 0.088), Vector2(0.085, 0.098), Vector2(-0.122, -0.02), Vector2(0.122, -0.085), Vector2(0.05, -0.062), Vector2(-0.04, -0.068), Vector2(0.145, 0.065), Vector2(-0.118, 0.115)]
	var drops := 0
	tries = 0
	while drops < 58 and tries < 500:
		tries += 1
		var cc: Vector2 = clusters[drops % clusters.size()]
		var spread := 0.011 if drops % 5 != 0 else 0.004
		var x := cc.x + rng.randf_range(-spread, spread) * 1.4
		var z := cc.y + rng.randf_range(-spread, spread) * 1.4
		if Vector2(x, z).length() > 0.184 or not _clear_of_food(x, z, fp, 0.0025):
			continue
		var r_oil := rng.randf_range(0.0024, 0.0048) if drops % 5 == 0 else rng.randf_range(0.0014, 0.0026)
		_oil_lens(b, Vector3(x, SOUP_Y + 0.00015, z), r_oil)
		drops += 1

	b.flush(root, "StoneCasserole")
