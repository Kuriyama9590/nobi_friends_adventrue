extends RefCounted
## 圣诞小屋汤面三件套：noodles（大汤面）/ noodle_cup（小碗面汤）/ fried_rice（虾仁蛋炒饭）。
## 由 tale_snacks 调用 SoupNoodles.build(self, root, key)。原点在外底中心 y=0，+Y 向上，正面朝 +Z。
## 无热气、筷子与动画；细碎件全部合并进顶点色单网格（unshaded 烘色，沿用小镇近景质感），小碗内容物挂在直接子节点 Content 下。

static var _L := Vector3(-0.42, 0.80, 0.43).normalized()
static var _H := (Vector3(-0.42, 0.80, 0.43).normalized() + Vector3(0.04, 0.26, 1.0)).normalized()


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

	func cap_top(start: int, target_y: float) -> void:
		var m := -1e20
		for i in range(start, vs.size()):
			m = maxf(m, vs[i].y)
		if m <= target_y:
			return
		var dy := m - target_y
		for i in range(start, vs.size()):
			var p := vs[i]
			p.y -= dy
			vs[i] = p

	func remap_top(start: int, base_y: float, target_y: float) -> void:
		var m := -1e20
		for i in range(start, vs.size()):
			m = maxf(m, vs[i].y)
		if m - base_y < 1e-5:
			return
		var k := (target_y - base_y) / (m - base_y)
		for i in range(start, vs.size()):
			var p := vs[i]
			p.y = base_y + (p.y - base_y) * k
			vs[i] = p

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
# 基础颜色与几何工具
# ---------------------------------------------------------------------------

static func _col_c(srgb: Color, n: Vector3, gloss: float = 0.0, lift: float = 0.0) -> Color:
	var nn := n.normalized() if n.length_squared() > 1e-16 else Vector3.UP
	var c := srgb.srgb_to_linear()
	var d := maxf(nn.dot(_L), 0.0)
	var f := 0.66 + 0.13 * nn.y + 0.42 * d + lift
	var out := c * f
	if gloss > 0.0:
		var sp := pow(maxf(nn.dot(_H), 0.0), 30.0) * gloss
		out += Color(sp, sp * 0.96, sp * 0.85, 0.0)
	out.a = 1.0
	return out


static func _col(hex: String, n: Vector3, gloss: float = 0.0, lift: float = 0.0) -> Color:
	return _col_c(Color(hex), n, gloss, lift)


static func _lathe(b: Batch, prof: Array, seg: int, row_hex: Array, gloss: float, xf: Transform3D = Transform3D.IDENTITY, smooth: bool = true) -> void:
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
			b.quad(a, bb, cc, d, na, nb, nc, nd, _col(h0, na, gloss), _col(h1, nb, gloss), _col(h1, nc, gloss), _col(h0, nd, gloss))


static func _tube(b: Batch, pts: PackedVector3Array, rads: Array, sides: int, hex_a: String, hex_b: String = "", gloss: float = 0.0, side_hint: Vector3 = Vector3.UP, cap: bool = true) -> void:
	var n := pts.size()
	if n < 2:
		return
	var hb := hex_b if hex_b != "" else hex_a
	var ca := Color(hex_a)
	var cb := Color(hex_b if hex_b != "" else hex_a)
	var tang: Array = []
	var nrm: Array = []
	var bnr: Array = []
	var cur_n := Vector3.ZERO
	for i in n:
		var t := (pts[min(n - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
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
	var cols: Array = []
	for i in n:
		var r: Vector2 = rads[i] if rads[i] is Vector2 else Vector2(float(rads[i]), float(rads[i]))
		r.x = maxf(r.x, 1e-5)
		r.y = maxf(r.y, 1e-5)
		var row_p := PackedVector3Array()
		var row_n := PackedVector3Array()
		var row_c := PackedColorArray()
		var tcol := ca.lerp(cb, float(i) / float(n - 1))
		for k in sides:
			var a := TAU * float(k) / float(sides)
			var cs := cos(a)
			var sn := sin(a)
			var no: Vector3 = (nrm[i] * (cs / r.x) + bnr[i] * (sn / r.y)).normalized()
			row_p.append(pts[i] + nrm[i] * (cs * r.x) + bnr[i] * (sn * r.y))
			row_n.append(no)
			row_c.append(_col_c(tcol, no, gloss))
		rings.append(row_p)
		nrms.append(row_n)
		cols.append(row_c)
	for i in n - 1:
		for k in sides:
			var k1 := (k + 1) % sides
			var pa: Vector3 = rings[i][k]
			var pb: Vector3 = rings[i][k1]
			var pc: Vector3 = rings[i + 1][k1]
			var pd: Vector3 = rings[i + 1][k]
			b.quad(pa, pb, pc, pd, nrms[i][k], nrms[i][k1], nrms[i + 1][k1], nrms[i + 1][k], cols[i][k], cols[i][k1], cols[i + 1][k1], cols[i + 1][k])
	if cap:
		for end in 2:
			var idx := 0 if end == 0 else n - 1
			var cn: Vector3 = -tang[idx] if end == 0 else tang[idx]
			var ccol := _col_c(ca.lerp(cb, float(idx) / float(n - 1)), cn, gloss)
			for k in sides:
				var k1 := (k + 1) % sides
				var p0: Vector3 = rings[idx][k]
				var p1: Vector3 = rings[idx][k1]
				b.tri(pts[idx], p0, p1, cn, cn, cn, ccol, cols[idx][k], cols[idx][k1])


static func _ellipsoid(b: Batch, center: Vector3, radii: Vector3, basis: Basis, hex: String, seg: int = 10, rings: int = 5, gloss: float = 0.0, hex_top: String = "") -> void:
	var ct := Color(hex)
	var ctop := Color(hex_top if hex_top != "" else hex)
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
			var ct2 := cos(th)
			var nl := Vector3(st * cos(ph), ct2, st * sin(ph))
			var no := (basis * Vector3(nl.x / maxf(radii.x, 1e-5), nl.y / maxf(radii.y, 1e-5), nl.z / maxf(radii.z, 1e-5))).normalized()
			row_p.append(center + basis * Vector3(nl.x * radii.x, nl.y * radii.y, nl.z * radii.z))
			row_n.append(no)
			row_c.append(_col_c(ct.lerp(ctop, ct2 * 0.5 + 0.5), no, gloss))
		grid.append(row_p)
		ngrid.append(row_n)
		cgrid.append(row_c)
	for i in rings:
		for j in seg:
			var j1 := (j + 1) % seg
			b.quad(grid[i][j], grid[i + 1][j], grid[i + 1][j1], grid[i][j1], ngrid[i][j], ngrid[i + 1][j], ngrid[i + 1][j1], ngrid[i][j1], cgrid[i][j], cgrid[i + 1][j], cgrid[i + 1][j1], cgrid[i][j1])


static func _chamfer_box(b: Batch, center: Vector3, basis: Basis, half: Vector3, hex: String, gloss: float = 0.0) -> void:
	var c := minf(half.x, minf(half.y, half.z)) * 0.27
	var pts := PackedVector3Array()
	# 每个角 3 个斜切点：0 在 X 面、1 在 Y 面、2 在 Z 面
	for i in 8:
		var sx := -1.0 if (i & 1) == 0 else 1.0
		var sy := -1.0 if (i & 2) == 0 else 1.0
		var sz := -1.0 if (i & 4) == 0 else 1.0
		pts.append(center + basis * Vector3(sx * half.x, sy * (half.y - c), sz * (half.z - c)))
		pts.append(center + basis * Vector3(sx * (half.x - c), sy * half.y, sz * (half.z - c)))
		pts.append(center + basis * Vector3(sx * (half.x - c), sy * (half.y - c), sz * half.z))
	var ccol := Color(hex)
	for s in [-1.0, 1.0]:
		# X 面
		var ix := []
		for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			ix.append(3 * int((0 if s < 0 else 1) + (2 if q[0] > 0 else 0) + (4 if q[1] > 0 else 0)))
		_emit_flat_quad(b, pts, ix, basis * Vector3(s, 0, 0), ccol, gloss)
		# Y 面
		var iy := []
		for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			iy.append(3 * int((0 if q[0] < 0 else 1) + (2 if s > 0 else 0) + (4 if q[1] > 0 else 0)) + 1)
		_emit_flat_quad(b, pts, iy, basis * Vector3(0, s, 0), ccol, gloss)
		# Z 面
		var iz := []
		for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			iz.append(3 * int((0 if q[0] < 0 else 1) + (2 if q[1] > 0 else 0) + (4 if s > 0 else 0)) + 2)
		_emit_flat_quad(b, pts, iz, basis * Vector3(0, 0, s), ccol, gloss)
	# 12 条棱斜面（平行 X 变 x 定 (y,z)，平行 Y 变 y 定 (x,z)，平行 Z 变 z 定 (x,y)）
	for pair in [[-1, -1], [-1, 1], [1, -1], [1, 1]]:
		var u: float = pair[0]
		var v: float = pair[1]
		# 平行 X：固定 sy=u, sz=v
		var x0 := (2 if u > 0 else 0) + (4 if v > 0 else 0)
		var x1 := x0 + 1
		_emit_flat_quad(b, pts, [3 * x0 + 1, 3 * x0 + 2, 3 * x1 + 2, 3 * x1 + 1], basis * Vector3(0, u, v).normalized(), ccol, gloss)
		# 平行 Y：固定 sx=u, sz=v
		var y0 := (1 if u > 0 else 0) + (4 if v > 0 else 0)
		var y1 := y0 + 2
		_emit_flat_quad(b, pts, [3 * y0, 3 * y0 + 2, 3 * y1 + 2, 3 * y1], basis * Vector3(u, 0, v).normalized(), ccol, gloss)
		# 平行 Z：固定 sx=u, sy=v
		var z0 := (1 if u > 0 else 0) + (2 if v > 0 else 0)
		var z1 := z0 + 4
		_emit_flat_quad(b, pts, [3 * z0, 3 * z0 + 1, 3 * z1 + 1, 3 * z1], basis * Vector3(u, v, 0).normalized(), ccol, gloss)
	for i in 8:
		var sx := -1.0 if (i & 1) == 0 else 1.0
		var sy := -1.0 if (i & 2) == 0 else 1.0
		var sz := -1.0 if (i & 4) == 0 else 1.0
		var no := (basis * Vector3(sx, sy, sz)).normalized()
		b.tri(pts[3 * i], pts[3 * i + 1], pts[3 * i + 2], no, no, no, _col_c(ccol, no, gloss), _col_c(ccol, no, gloss), _col_c(ccol, no, gloss))


static func _emit_flat_quad(b: Batch, pts: PackedVector3Array, idx: Array, no: Vector3, ccol: Color, gloss: float) -> void:
	var nn := no.normalized()
	var col := _col_c(ccol, nn, gloss)
	b.quad(pts[idx[0]], pts[idx[1]], pts[idx[2]], pts[idx[3]], nn, nn, nn, nn, col, col, col, col)


static func _r_at_y(prof: Array, y: float) -> float:
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		if (y >= a.y and y <= b.y) or (y <= a.y and y >= b.y):
			if absf(b.y - a.y) < 1e-7:
				return maxf(a.x, b.x)
			var t := (y - a.y) / (b.y - a.y)
			return lerpf(a.x, b.x, clampf(t, 0.0, 1.0))
	return prof[prof.size() - 1].x


static func _y_at_r(prof: Array, r: float) -> float:
	# prof 按 r 递减排列（内壁由口沿到底心）
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		if (r <= a.x and r >= b.x):
			if absf(b.x - a.x) < 1e-7:
				return a.y
			return lerpf(a.y, b.y, (r - a.x) / (b.x - a.x))
	return prof[prof.size() - 1].y


# ---------------------------------------------------------------------------
# 青白瓷：釉面曲线、青花碗足印花与缠枝小花
# ---------------------------------------------------------------------------

static func _wall_pt_n(outer: Array, y: float, phi: float, off: float) -> Array:
	var r := _r_at_y(outer, y)
	var slope := 0.25
	for i in outer.size() - 1:
		var p0: Vector2 = outer[i]
		var p1: Vector2 = outer[i + 1]
		if y >= p0.y and y <= p1.y and p1.y - p0.y > 1e-6:
			slope = (p1.x - p0.x) / (p1.y - p0.y)
			break
	var nr := 1.0 / sqrt(1.0 + slope * slope)
	var ny := -slope / sqrt(1.0 + slope * slope)
	var n := Vector3(nr * sin(phi), ny, nr * cos(phi)).normalized()
	var p0w := Vector3(r * sin(phi), y, r * cos(phi))
	return [p0w + n * off, n]


static func _wall_oval(b: Batch, outer: Array, yc: float, phic: float, uc: float, vc: float, ru: float, rv: float, rot: float, hex: String, gloss: float = 0.12) -> void:
	var rref := maxf(_r_at_y(outer, yc), 0.02)
	var cinfo := _wall_pt_n(outer, yc + vc, phic + uc / rref, 0.00034)
	var cc := _col(hex, cinfo[1], gloss)
	var ring_p: Array = []
	var ring_c: Array = []
	for k in 8:
		var a := TAU * float(k) / 8.0
		var du := uc + cos(a) * ru * cos(rot) - sin(a) * rv * sin(rot)
		var dv := vc + cos(a) * ru * sin(rot) + sin(a) * rv * cos(rot)
		var inf := _wall_pt_n(outer, yc + dv, phic + du / rref, 0.00034)
		ring_p.append(inf[0])
		ring_c.append(_col(hex, inf[1], gloss))
	for k in 8:
		b.tri(cinfo[0], ring_p[k], ring_p[(k + 1) % 8], cinfo[1], cinfo[1], cinfo[1], cc, ring_c[k], ring_c[(k + 1) % 8])


static func _wall_stem(b: Batch, outer: Array, yc: float, phic: float, uvs: Array, w: float, hex: String) -> void:
	var rref := maxf(_r_at_y(outer, yc), 0.02)
	for i in uvs.size() - 1:
		var a: Vector2 = uvs[i]
		var b2: Vector2 = uvs[i + 1]
		var dir := (b2 - a).normalized()
		var per := Vector2(-dir.y, dir.x) * w * 0.5
		var pts2 := [a - per, a + per, b2 + per, b2 - per]
		var wp: Array = []
		var wn: Array = []
		for q in pts2:
			var inf := _wall_pt_n(outer, yc + q.y, phic + q.x / rref, 0.00030)
			wp.append(inf[0])
			wn.append(inf[1])
		b.quad(wp[0], wp[1], wp[2], wp[3], wn[0], wn[1], wn[2], wn[3], _col(hex, wn[0], 0.1), _col(hex, wn[1], 0.1), _col(hex, wn[2], 0.1), _col(hex, wn[3], 0.1))


static func _porcelain_print(b: Batch, outer: Array, foot: Array, k: float, motifs: int, phase: float) -> void:
	# 青花蓝料色
	var blue := "35698a"
	var blue_dk := "2b5674"
	# 碗足双蓝圈：直接贴在碗足外壁外侧 0.25mm 处
	for band in [[0.0016, 0.0034], [0.0102, 0.0113]]:
		var ya: float = band[0] * k
		var yb: float = band[1] * k
		var ra := _r_at_y(foot, ya) + 0.00028
		var rb := _r_at_y(foot, yb) + 0.00028
		_lathe(b, [Vector2(ra, ya), Vector2(rb, yb)], 64, [blue_dk, blue_dk], 0.2)
	# 碗足印花：一圈小五瓣梅花戳印，正面 +Z 处有一枚主花戳
	for m in motifs:
		var phi := phase + TAU * float(m) / float(motifs)
		var yf := 0.0068 * k
		_wall_oval(b, foot, yf, phi, 0.0, 0.0, 0.0011 * k, 0.0011 * k, 0.0, blue_dk, 0.15)
		for p in 5:
			var a := TAU * float(p) / 5.0 - PI * 0.5
			_wall_oval(b, foot, yf, phi, cos(a) * 0.0023 * k, sin(a) * 0.0023 * k, 0.0016 * k, 0.00105 * k, a, blue, 0.12)
	# 腹壁青花：主视 +Z 偏两侧对称布置折枝梅花，枝梗弯向碗足方向
	for m in 6:
		var phi := phase + (float(m) - 2.5) * (TAU / 7.4)
		var yc := 0.095 * k
		var stem: Array = []
		for s in 9:
			var t := float(s) / 8.0
			stem.append(Vector2(lerpf(-0.016, 0.017, t) * k, (-0.019 + 0.030 * t + 0.005 * sin(t * PI)) * k))
		_wall_stem(b, outer, yc, phi, stem, 0.0013 * k, blue_dk)
		# 三朵五瓣青花小花与叶子
		var flowers := [[-0.012, -0.010, 1.0], [0.001, 0.003, 1.15], [0.013, 0.010, 0.88]]
		for f in flowers:
			var fu: float = f[0] * k
			var fv: float = f[1] * k
			var fs: float = f[2] * k
			_wall_oval(b, outer, yc, phi, fu, fv, 0.0013 * fs, 0.0013 * fs, 0.0, blue_dk, 0.1)
			for p in 5:
				var a := TAU * float(p) / 5.0 + float(m) * 0.3
				_wall_oval(b, outer, yc, phi, fu + cos(a) * 0.0034 * fs, fv + sin(a) * 0.0034 * fs, 0.0027 * fs, 0.0018 * fs, a, blue, 0.16)
		for lf in [[-0.006, -0.004, -0.6], [0.008, -0.006, 0.7], [0.006, 0.007, -0.5]]:
			_wall_oval(b, outer, yc, phi, lf[0] * k, lf[1] * k, 0.0034 * k, 0.0014 * k, lf[2], blue, 0.12)


# ---------------------------------------------------------------------------
# 面条、溏心蛋、青菜、葱花与油星
# ---------------------------------------------------------------------------

static func _noodle_strand(b: Batch, rng: RandomNumberGenerator, inner: Array, soup_y: float, r_max: float, radius: float, curl_style: int, hex_a: String, hex_b: String) -> void:
	var steps := 28
	var pts := PackedVector3Array()
	var rads: Array = []
	var cx := rng.randf_range(-r_max * 0.55, r_max * 0.55)
	var cz := rng.randf_range(-r_max * 0.55, r_max * 0.55)
	var yaw := rng.randf() * TAU
	var dir := Vector2(cos(yaw), sin(yaw))
	var per := Vector2(-dir.y, dir.x)
	var length := rng.randf_range(0.075, 0.135) * (0.8 if curl_style == 1 else 1.0)
	var amp := rng.randf_range(0.0045, 0.0085)
	var waves := rng.randf_range(2.2, 4.2)
	var phase := rng.randf() * TAU
	var coil_r := rng.randf_range(0.009, 0.017)
	var turns := rng.randf_range(1.05, 1.45)
	for i in steps + 1:
		var t := float(i) / float(steps)
		var xz := Vector2.ZERO
		if curl_style == 0:
			# 波浪卷：主方向推进 + 横向 S 波 + 二次细卷
			var along := (t - 0.5) * length
			var side := sin(t * waves * TAU + phase) * amp + sin(t * 9.0 + phase * 1.7) * 0.0018
			xz = Vector2(cx, cz) + dir * along + per * side
		else:
			# 盘圈卷：椭圆小螺圈错位叠压
			var a := phase + t * TAU * turns
			xz = Vector2(cx, cz) + Vector2(cos(a) * coil_r, sin(a) * coil_r * 0.78) + dir * ((t - 0.5) * length * 0.45)
		# 汤面起伏：面条部分浸入汤内、部分露出，不悬浮
		var arch := sin(t * PI)
		var y := soup_y - 0.0016 + (0.0025 + 0.0075 * absf(sin(t * waves * PI + phase))) * (0.45 + 0.55 * arch)
		var lim := maxf(0.02, _r_at_y(inner, y) - 0.0065)
		var rad_xz := xz.length()
		if rad_xz > lim:
			xz *= lim / rad_xz
		pts.append(Vector3(xz.x, y, xz.y))
		rads.append(radius * (0.92 + 0.12 * sin(t * 17.0 + phase)))
	_tube(b, pts, rads, 6, hex_a, hex_b, 0.18, Vector3.UP, true)


static func _broth(b: Batch, inner: Array, soup_y: float, seg: int) -> void:
	var rw := _r_at_y(inner, soup_y + 0.0012) + 0.0012
	var r0 := _r_at_y(inner, soup_y - 0.014) - 0.002
	var prof := [
		Vector2(0.0, soup_y - 0.015), Vector2(r0, soup_y - 0.015),
		Vector2(rw, soup_y - 0.0002), Vector2(rw, soup_y + 0.0012),
		Vector2(rw * 0.72, soup_y + 0.0002), Vector2(0.0, soup_y),
	]
	_lathe(b, prof, seg, ["b9661b", "c87320", "d8872c", "d98930", "d27e26", "cc7a23"], 0.32, Transform3D.IDENTITY, true)


static func _egg_half(b: Batch, center: Vector3, basis: Basis, rng: RandomNumberGenerator) -> void:
	# 半颗溏心蛋：白肉半椭球托底，切口朝局部 +Y；外圈卤茶色薄边、内圈奶白蛋白、溏心蛋黄微凸
	var a := 0.0295
	var bw := 0.0215
	var depth := 0.0195
	var yr := 0.585
	var yolk_h := 0.0068
	var seg := 36
	# 白肉外弧（theta=0 为底部尖端，theta=PI/2 为切口平面 y=0）
	var rings_n := 8
	var grid: Array = []
	var ngrid: Array = []
	for i in rings_n + 1:
		var th := PI * 0.5 * float(i) / float(rings_n)
		var row_p := PackedVector3Array()
		var row_n := PackedVector3Array()
		for j in seg:
			var ph := TAU * float(j) / float(seg)
			var nl := Vector3(sin(th) * cos(ph) / a, -cos(th) / depth, sin(th) * sin(ph) / bw).normalized()
			row_p.append(center + basis * Vector3(a * sin(th) * cos(ph), -depth * cos(th), bw * sin(th) * sin(ph)))
			row_n.append((basis * nl).normalized())
		grid.append(row_p)
		ngrid.append(row_n)
	for i in rings_n:
		for j in seg:
			var j1 := (j + 1) % seg
			b.quad(grid[i][j], grid[i + 1][j], grid[i + 1][j1], grid[i][j1], ngrid[i][j], ngrid[i + 1][j], ngrid[i + 1][j1], ngrid[i][j1], _col("f2e3c4", ngrid[i][j], 0.18), _col("fbf1dc", ngrid[i + 1][j], 0.2), _col("fbf1dc", ngrid[i + 1][j1], 0.2), _col("f2e3c4", ngrid[i][j1], 0.18))
	# 切口蛋白面：外圈薄卤色环（.93..1.0）+ 内圈奶白蛋白（yr..0.93）
	var cut_n := (basis * Vector3.UP).normalized()
	var bands := [[0.93, 1.0, "e4c796"], [yr, 0.93, "fff6e2"]]
	for bd in bands:
		var r_in: float = bd[0]
		var r_out: float = bd[1]
		var hx: String = bd[2]
		for j in seg:
			var p0 := TAU * float(j) / float(seg)
			var p1 := TAU * float(j + 1) / float(seg)
			var a0 := center + basis * Vector3(a * r_in * cos(p0), 0.0, bw * r_in * sin(p0))
			var b0 := center + basis * Vector3(a * r_out * cos(p0), 0.0, bw * r_out * sin(p0))
			var c0 := center + basis * Vector3(a * r_out * cos(p1), 0.0, bw * r_out * sin(p1))
			var d0 := center + basis * Vector3(a * r_in * cos(p1), 0.0, bw * r_in * sin(p1))
			var col := _col(hx, cut_n, 0.22)
			b.quad(a0, b0, c0, d0, cut_n, cut_n, cut_n, cut_n, col, col, col, col)
	# 溏心蛋黄：边缘橙金、心部流心亮橙，微凸鼓面与高光
	var yh_cols := ["ffb22c", "ffaa26", "ff9c1d", "f48b17", "e67812", "d9650e"]
	for i in 5:
		var th0 := PI * 0.5 * float(i) / 5.0
		var th1 := PI * 0.5 * float(i + 1) / 5.0
		for j in seg:
			var row_p := []
			var row_n := []
			for q in [[th0, j], [th1, j], [th1, (j + 1) % seg], [th0, (j + 1) % seg]]:
				var th: float = q[0]
				var ph := TAU * float(q[1]) / float(seg)
				var nl := Vector3(sin(th) * cos(ph) / (a * yr), cos(th) / yolk_h, sin(th) * sin(ph) / (bw * yr)).normalized()
				row_p.append(center + basis * Vector3(a * yr * sin(th) * cos(ph), 0.00025 + yolk_h * cos(th), bw * yr * sin(th) * sin(ph)))
				row_n.append((basis * nl).normalized())
			var c0 := _col(yh_cols[i], row_n[0], 0.36)
			var c1 := _col(yh_cols[i + 1], row_n[1], 0.36)
			b.quad(row_p[0], row_p[1], row_p[2], row_p[3], row_n[0], row_n[1], row_n[2], row_n[3], c0, c1, c1, c0)
	# 一点点撒在蛋边的葱花由外部葱花统一散布
	rng.randf()


static func _leaf_blade(b: Batch, xf: Transform3D, length: float, width: float, lift_angle: float, col_base: String, col_tip: String) -> void:
	# 上海青叶片：沿局部 +Z 向外伸展、+Y 拱起；带中叶脉折痕、波浪边与闭合薄厚度
	var nu := 9
	var nv := 8
	var thick := 0.0011
	var top: Array = []
	var cup := 0.0042
	for i in nu + 1:
		var u := float(i) / float(nu)
		var row_p: Array = []
		var wp := width * pow(maxf(0.001, sin(PI * (0.10 + 0.88 * u))), 0.72) * 0.5
		for j in nv + 1:
			var v := -1.0 + 2.0 * float(j) / float(nv)
			var edge_wave := 0.0014 * sin(u * 26.0 + v * 4.0) * absf(v)
			var zz := u * length
			var yy := sin(lift_angle) * zz + 0.0055 * sin(u * PI) - 0.0032 * u * u + cup * (v * v) + 0.0016 * (1.0 - absf(v)) * (1.0 - u * 0.5) + edge_wave
			row_p.append(xf * Vector3(v * wp, yy, cos(lift_angle) * zz))
		top.append(row_p)
	var N: Array = []
	for i in nu + 1:
		var nr: Array = []
		for j in nv + 1:
			var p00: Vector3 = top[max(0, i - 1)][j]
			var p10: Vector3 = top[min(nu, i + 1)][j]
			var p01: Vector3 = top[i][max(0, j - 1)]
			var p11: Vector3 = top[i][min(nv, j + 1)]
			var no := (p10 - p00).cross(p11 - p01)
			if no.dot(xf.basis * Vector3.UP) < 0.0:
				no = -no
			if no.length_squared() < 1e-12:
				no = (xf.basis * Vector3.UP).normalized()
			nr.append(no.normalized())
		N.append(nr)
	var ca := Color(col_base)
	var cb := Color(col_tip)
	for i in nu:
		for j in nv:
			var cs := []
			for q in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var u: float = float(q[0]) / float(nu)
				var v: float = absf(-1.0 + 2.0 * float(q[1]) / float(nv))
				var vein := (1.0 - smoothstep(0.0, 0.32, v)) * 0.35
				var tcol := ca.lerp(cb, u * 0.75 + v * 0.25).lerp(Color("b8df86"), vein)
				cs.append(_col_c(tcol, N[q[0]][q[1]], 0.16))
			b.quad(top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1], N[i][j], N[i + 1][j], N[i + 1][j + 1], N[i][j + 1], cs[0], cs[1], cs[2], cs[3])
			var bot: Array = []
			var bn: Array = []
			for q in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var no: Vector3 = N[q[0]][q[1]]
				bot.append(top[q[0]][q[1]] - no * thick)
				bn.append(-no)
			var bcol := _col("4c9645", bn[0], 0.05)
			b.quad(bot[0], bot[1], bot[2], bot[3], bn[0], bn[1], bn[2], bn[3], bcol, bcol, bcol, bcol)
	# 边缘封口：外法线沿对应边界外推方向
	for j in nv:
		for i in [0, nu]:
			var pa: Vector3 = top[min(nu, i + 1)][j]
			var pb: Vector3 = top[max(0, i - 1)][j]
			var en: Vector3 = ((pa - pb) * (1.0 if i == nu else -1.0)).normalized()
			b.quad(top[i][j], top[i][j + 1], top[i][j + 1] - N[i][j + 1] * thick, top[i][j] - N[i][j] * thick, en, en, en, en, _col("5da24d", en), _col("5da24d", en), _col("4c8f42", en), _col("4c8f42", en))
	for i in nu:
		for j in [0, nv]:
			var pa2: Vector3 = top[i][min(nv, j + 1)]
			var pb2: Vector3 = top[i][max(0, j - 1)]
			var en: Vector3 = ((pa2 - pb2) * (1.0 if j == nv else -1.0)).normalized()
			b.quad(top[i][j], top[i + 1][j], top[i + 1][j] - N[i + 1][j] * thick, top[i][j] - N[i][j] * thick, en, en, en, en, _col("4c8f42", en), _col("4c8f42", en), _col("4c8f42", en), _col("4c8f42", en))


static func _bok_choy(b: Batch, pos: Vector3, yaw: float, k: float, limit_y: float) -> void:
	var start := b.count()
	var sprig_xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	# 三片叶（中间大叶 + 两侧小叶），叶柄奶青白渐变到嫩绿
	var leaves := [[0.0, 1.0, 0.0], [-0.58, 0.78, 0.004], [0.60, 0.80, -0.003]]
	for lf in leaves:
		var ly: float = lf[0]
		var ls: float = lf[1]
		var lbase: float = lf[2]
		var lxf := sprig_xf * Transform3D(Basis(Vector3.UP, ly), Vector3(lbase * 2.5, 0.0, 0.0))
		# 叶柄曲线
		var ppts := PackedVector3Array()
		var prads: Array = []
		for s in 9:
			var t := float(s) / 8.0
			ppts.append(lxf * Vector3(0.0, (0.024 * t - 0.003 * t * t) * k * ls, (0.012 * t * t) * k * ls))
			prads.append(Vector2(lerpf(0.0068, 0.0042, t) * k * ls, lerpf(0.0046, 0.0028, t) * k * ls))
		# 叶柄色彩：将 lxf 缩放已经含在坐标里，颜色用淡青白到嫩绿
		_tube_col_grad(b, ppts, prads, 8, Color("eaf1d4"), Color("9ed06e"), 0.14, lxf.basis * Vector3.RIGHT)
		var tip_origin: Vector3 = lxf * Vector3(0.0, 0.021 * k * ls, 0.011 * k * ls)
		# 叶片局部原点在叶柄顶端，沿局部 +Z 展开
		var blade_basis := Basis(Vector3.UP, ly) * Basis(Vector3.RIGHT, -0.12)
		var bxf := Transform3D(sprig_xf.basis * blade_basis, tip_origin)
		_leaf_blade(b, bxf, 0.036 * k * ls, 0.030 * k * ls, 0.34, "6db654", "338238")
	b.cap_top(start, limit_y)


static func _tube_col_grad(b: Batch, pts: PackedVector3Array, rads: Array, sides: int, ca: Color, cb: Color, gloss: float, side_hint: Vector3) -> void:
	# 与 _tube 同构，但支持 Color 渐变（叶柄奶白到嫩绿）
	var n := pts.size()
	var tang: Array = []
	var nrm: Array = []
	var bnr: Array = []
	var cur_n := Vector3.ZERO
	for i in n:
		var t := (pts[min(n - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
		tang.append(t)
		if i == 0:
			cur_n = side_hint - t * side_hint.dot(t)
			cur_n = cur_n.normalized() if cur_n.length_squared() > 1e-10 else Vector3.RIGHT
		else:
			cur_n = (cur_n - t * cur_n.dot(t)).normalized()
		nrm.append(cur_n)
		bnr.append(t.cross(cur_n).normalized())
	for i in n - 1:
		for k in sides:
			var quad_p := []
			var quad_n := []
			var quad_c := []
			for q in [[i, k], [i, (k + 1) % sides], [i + 1, (k + 1) % sides], [i + 1, k]]:
				var idx: int = q[0]
				var ang := TAU * float(q[1]) / float(sides)
				var r: Vector2 = rads[idx]
				var no: Vector3 = (nrm[idx] * (cos(ang) / r.x) + bnr[idx] * (sin(ang) / r.y)).normalized()
				quad_p.append(pts[idx] + nrm[idx] * (cos(ang) * r.x) + bnr[idx] * (sin(ang) * r.y))
				quad_n.append(no)
				quad_c.append(_col_c(ca.lerp(cb, float(idx) / float(n - 1)), no, gloss))
			b.quad(quad_p[0], quad_p[1], quad_p[2], quad_p[3], quad_n[0], quad_n[1], quad_n[2], quad_n[3], quad_c[0], quad_c[1], quad_c[2], quad_c[3])


static func _scallion_ring(b: Batch, pos: Vector3, basis: Basis, ro: float, h: float, rng: RandomNumberGenerator) -> void:
	var wall := rng.randf_range(0.30, 0.40)
	var ri := ro * (1.0 - wall)
	var prof := [Vector2(ri, 0.0), Vector2(ro, 0.0), Vector2(ro, h), Vector2(ri, h), Vector2(ri, 0.0)]
	var xf := Transform3D(basis, pos)
	_lathe(b, prof, 12, ["3f8f3c", "54a846", "54a846", "b9e388", "cdeba4"], 0.12, xf, false)


static func _oil_drop(b: Batch, pos: Vector3, r: float, basis: Basis) -> void:
	var prof := [Vector2(0.0, 0.0), Vector2(r * 0.82, 0.0), Vector2(r, 0.00028), Vector2(r * 0.72, 0.00052), Vector2(0.0, 0.00056)]
	_lathe(b, prof, 10, ["e89c28", "f0aa32", "ffc84e", "ffd86a", "ffe17c"], 0.5, Transform3D(basis, pos), true)


static func _scatter_garnish(b: Batch, rng: RandomNumberGenerator, inner: Array, soup_y: float, r_spread: float, egg_c: Vector2, egg_r: Vector2, n_scallion: int, n_oil: int) -> void:
	var placed := 0
	var tries := 0
	while placed < n_scallion and tries < 400:
		tries += 1
		var rr := sqrt(rng.randf()) * r_spread
		var a := rng.randf() * TAU
		var x := cos(a) * rr
		var z := sin(a) * rr
		var dp := Vector2((x - egg_c.x) / egg_r.x, (z - egg_c.y) / egg_r.y).length()
		if dp < 1.05:
			continue
		var y := soup_y + rng.randf_range(0.0035, 0.0115)
		var lim := _r_at_y(inner, y) - 0.008
		if Vector2(x, z).length() > lim:
			continue
		var ntilt := Vector3(rng.randf_range(-0.45, 0.45), 1.0, rng.randf_range(-0.45, 0.45)).normalized()
		var bx := ntilt.cross(Vector3.FORWARD if absf(ntilt.z) < 0.9 else Vector3.RIGHT).normalized()
		var bz := bx.cross(ntilt).normalized()
		_scallion_ring(b, Vector3(x, y, z), Basis(bx, ntilt, bz), rng.randf_range(0.0024, 0.0037), rng.randf_range(0.0017, 0.0027), rng)
		placed += 1
	for i in n_oil:
		var rr := sqrt(rng.randf()) * (r_spread + 0.016)
		var a := float(i) * 2.39996 + rng.randf_range(-0.2, 0.2)
		var x := cos(a) * rr
		var z := sin(a) * rr
		var y_s := soup_y + 0.00045
		if Vector2(x, z).length() > _r_at_y(inner, y_s) - 0.004:
			continue
		_oil_drop(b, Vector3(x, y_s, z), rng.randf_range(0.0017, 0.0046), Basis.IDENTITY)


# ---------------------------------------------------------------------------
# 三款餐品建模入口
# ---------------------------------------------------------------------------

static func build(p, root: Node3D, key: String) -> void:
	if p == null or root == null:
		return
	match key:
		"noodles":
			_build_noodles(root)
		"noodle_cup":
			_build_noodle_cup(root)
		"fried_rice":
			_build_fried_rice(root)


static func _build_noodles(root: Node3D) -> void:
	var b := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122401
	# 大汤面碗：口径 .38、高 .157、碗足触地 y=0；青白瓷配青花口沿与碗足印花
	var outer_wall := [
		Vector2(0.0758, 0.0018), Vector2(0.0766, 0.005), Vector2(0.078, 0.013),
		Vector2(0.084, 0.020), Vector2(0.104, 0.034), Vector2(0.126, 0.052),
		Vector2(0.145, 0.073), Vector2(0.161, 0.097), Vector2(0.173, 0.120),
		Vector2(0.181, 0.138), Vector2(0.186, 0.149), Vector2(0.190, 0.1552),
	]
	var inner_wall := [
		Vector2(0.181, 0.148), Vector2(0.175, 0.134), Vector2(0.166, 0.113),
		Vector2(0.153, 0.089), Vector2(0.137, 0.065), Vector2(0.116, 0.044),
		Vector2(0.090, 0.030), Vector2(0.062, 0.0235), Vector2(0.0, 0.0228),
	]
	var prof: Array = [
		Vector2(0.0, 0.0045), Vector2(0.054, 0.0045), Vector2(0.058, 0.0), Vector2(0.073, 0.0),
		Vector2(0.0752, 0.0012), Vector2(0.0758, 0.0018), Vector2(0.0766, 0.005), Vector2(0.078, 0.013),
		Vector2(0.084, 0.020), Vector2(0.104, 0.034), Vector2(0.126, 0.052), Vector2(0.145, 0.073),
		Vector2(0.161, 0.097), Vector2(0.173, 0.120), Vector2(0.181, 0.138), Vector2(0.186, 0.149),
		Vector2(0.1870, 0.1510), Vector2(0.1874, 0.1524), Vector2(0.1883, 0.1536), Vector2(0.1887, 0.1544),
		Vector2(0.1893, 0.1549), Vector2(0.1900, 0.1552), Vector2(0.1896, 0.1570), Vector2(0.1874, 0.1570),
		Vector2(0.1852, 0.1556), Vector2(0.1832, 0.1534), Vector2(0.1818, 0.1510), Vector2(0.1812, 0.1498),
		Vector2(0.181, 0.148),
	]
	var rhex: Array = [
		"cfe6e0", "d5ebe5", "c4dfd9", "c4dfd9", "cde6e0", "cde6e0", "cfe6e0", "d2e9e3",
		"d4ebe5", "d6ece7", "d8eee8", "daefe9", "dcefe9", "deefe9", "e0f1eb", "e0f1eb",
		"3d7192", "3d7192", "4c82a1", "4c82a1", "e2f2ec", "e6f4ef", "e8f5f0", "e5f3ee",
		"e1f1ec", "dcefe9", "3d7192", "4c82a1", "dceee8",
	]
	# 内壁续段颜色（青白釉略柔）
	for i in range(1, inner_wall.size()):
		prof.append(inner_wall[i])
		rhex.append("d8ebe5" if i < 4 else "cde4de")
	_lathe(b, prof, 72, rhex, 0.30)
	var foot_prof := [Vector2(0.0758, 0.0018), Vector2(0.0766, 0.005), Vector2(0.078, 0.013)]
	_porcelain_print(b, outer_wall, foot_prof, 1.0, 14, PI * 0.5 - TAU * 3.5 / 14.0)
	# 汤面与热汤面条
	var soup_y := 0.130
	_broth(b, inner_wall, soup_y, 64)
	var noodle_cols := [["f2d175", "f8dd8e"], ["e9c15e", "f4d479"], ["f7da84", "fbe39b"], ["e7b94f", "f1cb6a"]]
	for i in 72:
		var nc: Array = noodle_cols[i % noodle_cols.size()]
		var style := 0 if i < 48 else 1
		_noodle_strand(b, rng, inner_wall, soup_y, 0.125, rng.randf_range(0.0017, 0.00205), style, nc[0], nc[1])
	# 半颗溏心蛋：切口倾向 +Z 观众，完整留在碗口高度内
	var egg_start := b.count()
	var ny := Vector3(-0.10, 0.80, 0.59).normalized()
	var hx := Vector3(0.92, 0.0, 0.39)
	var nx := (hx - ny * hx.dot(ny)).normalized()
	var nz := nx.cross(ny).normalized()
	_egg_half(b, Vector3(-0.066, soup_y + 0.017, 0.082), Basis(nx, ny, nz), rng)
	b.cap_top(egg_start, 0.1535)
	# 青菜：三株小上海青，碧绿叶片配奶青梗
	_bok_choy(b, Vector3(0.084, soup_y - 0.004, 0.048), 1.02, 1.0, 0.1545)
	_bok_choy(b, Vector3(0.066, soup_y - 0.004, -0.062), 2.42, 0.92, 0.1540)
	_bok_choy(b, Vector3(-0.012, soup_y - 0.005, -0.098), 3.04, 0.80, 0.1535)
	# 葱花与汤汁油星
	_scatter_garnish(b, rng, inner_wall, soup_y, 0.136, Vector2(-0.066, 0.082), Vector2(0.032, 0.026), 38, 42)
	b.flush(root, "NoodleBowl")


static func _build_noodle_cup(root: Node3D) -> void:
	var b := Batch.new()
	# 小碗：直径 .207、高 .09，与大碗同系列青白瓷；汤料独立挂在 Content 下
	var outer_wall := [
		Vector2(0.0506, 0.0012), Vector2(0.0516, 0.008), Vector2(0.056, 0.013),
		Vector2(0.066, 0.021), Vector2(0.077, 0.031), Vector2(0.087, 0.043),
		Vector2(0.095, 0.058), Vector2(0.100, 0.072), Vector2(0.1025, 0.082), Vector2(0.103, 0.086),
	]
	var inner_wall := [
		Vector2(0.0975, 0.084), Vector2(0.0945, 0.074), Vector2(0.0895, 0.061),
		Vector2(0.081, 0.046), Vector2(0.070, 0.033), Vector2(0.055, 0.022),
		Vector2(0.035, 0.015), Vector2(0.0, 0.014),
	]
	var prof: Array = [
		Vector2(0.0, 0.0028), Vector2(0.036, 0.0028), Vector2(0.039, 0.0), Vector2(0.049, 0.0),
		Vector2(0.0506, 0.0012), Vector2(0.0516, 0.008), Vector2(0.056, 0.013), Vector2(0.066, 0.021),
		Vector2(0.077, 0.031), Vector2(0.087, 0.043), Vector2(0.095, 0.058), Vector2(0.100, 0.072),
		Vector2(0.1025, 0.082), Vector2(0.1028, 0.0838), Vector2(0.1030, 0.0848), Vector2(0.1033, 0.0864),
		Vector2(0.1035, 0.0880), Vector2(0.1032, 0.0900), Vector2(0.1016, 0.0900), Vector2(0.0998, 0.0886),
		Vector2(0.0988, 0.0864), Vector2(0.0980, 0.0844), Vector2(0.0975, 0.084),
	]
	var rhex: Array = [
		"cfe6e0", "d5ebe5", "c4dfd9", "c4dfd9", "cde6e0", "cfe6e0", "d4ebe5", "d8eee8",
		"dcefe9", "deefe9", "e0f1eb", "e0f1eb", "3d7192", "3d7192", "4c82a1", "4c82a1",
		"e6f4ef", "e8f5f0", "e5f3ee", "e1f1ec", "dcefe9", "3d7192", "dceee8",
	]
	for i in range(1, inner_wall.size()):
		prof.append(inner_wall[i])
		rhex.append("d8ebe5" if i < 4 else "cde4de")
	_lathe(b, prof, 64, rhex, 0.30)
	var foot_prof := [Vector2(0.0506, 0.0012), Vector2(0.0516, 0.008), Vector2(0.056, 0.013)]
	# 小碗碗足印花（缩小花戳间距与圈高比例）
	for band in [[0.0014, 0.0028], [0.0072, 0.0082]]:
		_lathe(b, [Vector2(_r_at_y(foot_prof, band[0]) + 0.00026, band[0]), Vector2(_r_at_y(foot_prof, band[1]) + 0.00026, band[1])], 56, ["2b5674", "2b5674"], 0.2)
	for m in 12:
		var phi := PI * 0.5 - TAU * 3.0 / 12.0 + TAU * float(m) / 12.0
		_wall_oval(b, foot_prof, 0.0048, phi, 0.0, 0.0, 0.0009, 0.0008, 0.0, "35698a", 0.14)
	# 小碗外腹细青花点花
	for m in 6:
		var phi := PI * 0.5 + (float(m) - 2.5) * 0.62
		_wall_oval(b, outer_wall, 0.056, phi, 0.0, 0.0, 0.0009, 0.0009, 0.0, "2b5674", 0.1)
		for p in 5:
			var a := TAU * float(p) / 5.0
			_wall_oval(b, outer_wall, 0.056, phi, cos(a) * 0.0024, sin(a) * 0.0024, 0.0019, 0.0013, a, "35698a", 0.14)
	b.flush(root, "Bowl")

	var content := Node3D.new()
	content.name = "Content"
	content.position = Vector3.ZERO
	root.add_child(content)
	var cb := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122402
	var soup_y := 0.047
	_broth(cb, inner_wall, soup_y, 56)
	var noodle_cols := [["f2d175", "f8dd8e"], ["e9c15e", "f4d479"], ["f7da84", "fbe39b"]]
	for i in 9:
		var nc: Array = noodle_cols[i % 3]
		_noodle_strand(cb, rng, inner_wall, soup_y, 0.060, 0.00155, 0 if i < 6 else 1, nc[0], nc[1])
	# 小碗少量面汤：少许葱花与油星，所有顶点高度低于 .067（碗口 .09）
	_scatter_garnish(cb, rng, inner_wall, soup_y, 0.060, Vector2(99, 99), Vector2(0.01, 0.01), 11, 11)
	cb.flush(content, "BrothNoodles")


# ---------------------------------------------------------------------------
# 蛋炒饭：酱红滚边瓷盘、半球炒饭、虾仁与小胡萝卜丁
# ---------------------------------------------------------------------------

const PLATE_INNER := [
	Vector2(0.1580, 0.0242), Vector2(0.1490, 0.0204), Vector2(0.1320, 0.0168),
	Vector2(0.1100, 0.0140), Vector2(0.0800, 0.0128), Vector2(0.0400, 0.0124), Vector2(0.0, 0.0124),
]


static func _mound_point(th: float, ph: float) -> Vector3:
	# 半球蛋炒饭主体：底心 y=.013，半径约 .116，峰顶约 .065（米粒置顶后精确到 .070）
	var lump := 1.0 + 0.032 * sin(3.0 * ph + 2.0 * th) + 0.022 * cos(5.0 * ph - 3.0 * th)
	return Vector3(0.114 * sin(th) * cos(ph) * lump, 0.0132 + 0.0515 * cos(th) * (1.0 + 0.018 * sin(4.0 * ph)), 0.112 * sin(th) * sin(ph) * lump)


static func _mound_normal(th: float, ph: float) -> Vector3:
	return Vector3(sin(th) * cos(ph) / 0.114, cos(th) / 0.0515, sin(th) * sin(ph) / 0.112).normalized()


static func _shrimp(b: Batch, pos: Vector3, basis: Basis, k: float) -> void:
	# 熟虾仁：蜷曲 C 形分段虾身、奶白腹线、珊瑚色尾扇，无头壳虾须
	var n := 22
	var centers := PackedVector3Array()
	var rads: Array = []
	for i in n + 1:
		var t := float(i) / float(n)
		var ang := lerpf(-0.62, 3.52, t)
		var rr := lerpf(0.0122, 0.0088, t * t)
		var local_p := Vector3(cos(ang) * rr, sin(ang) * rr * 0.94, 0.0) * k
		centers.append(pos + basis * local_p)
		var seg_wave := 1.0 + 0.11 * sin(t * PI * 14.0)
		var rad := lerpf(0.0074, 0.0024, pow(t, 0.86)) * seg_wave * k
		rads.append(Vector2(rad * 0.84, rad))
	_tube(b, centers, rads, 10, "f8835a", "ee6743", 0.26, basis * Vector3.FORWARD, true)
	# 腹节浅珊瑚环节箍（环绕虾身的薄环，与虾身表皮错开不共面）
	for s in 7:
		var t := 0.11 + float(s) * 0.115
		var idx := clampi(int(t * n), 1, n - 1)
		var tdir: Vector3 = (centers[idx + 1] - centers[idx - 1]).normalized()
		var rx: float = rads[idx].x
		var ry: float = rads[idx].y
		var w := 0.00048 * k
		var ring_prof := [Vector2(rx * 0.92, -w), Vector2(ry * 1.01, -w), Vector2(ry * 1.01, w), Vector2(rx * 0.92, w)]
		var x_ax := tdir.cross(basis * Vector3.FORWARD).normalized()
		if x_ax.length_squared() < 1e-6:
			x_ax = basis * Vector3.RIGHT
		var z_ax := x_ax.cross(tdir).normalized()
		_lathe(b, ring_prof, 12, ["ff9c74", "ffa680", "ffa680", "ff9c74"], 0.2, Transform3D(Basis(x_ax, tdir, z_ax), centers[idx]), false)
	# 奶白虾腹线：沿内弯弧
	var bpts := PackedVector3Array()
	var brads: Array = []
	for i in 15:
		var t := 0.06 + 0.86 * float(i) / 14.0
		var ang := lerpf(-0.62, 3.52, t)
		var rr := lerpf(0.0122, 0.0088, t * t)
		var rad := lerpf(0.0074, 0.0024, pow(t, 0.86))
		var lp := Vector3(cos(ang) * (rr - rad * 0.66), sin(ang) * (rr - rad * 0.66) * 0.94, 0.0) * k
		bpts.append(pos + basis * lp)
		brads.append(Vector2(rad * 0.26 * k, rad * 0.32 * k))
	_tube(b, bpts, brads, 6, "ffd9ba", "ffcda8", 0.18, basis * Vector3.FORWARD, true)
	# 尾扇三瓣
	var tail_t := Vector3(cos(3.52), sin(3.52) * 0.94, 0.0)
	var end_c: Vector3 = centers[n]
	for f in [-0.42, 0.0, 0.42]:
		var dir_local := (tail_t.normalized().rotated(Vector3.BACK, f)).normalized()
		var z_a := (basis * dir_local).normalized()
		var y_a := (basis * Vector3.FORWARD).normalized()
		var x_a := y_a.cross(z_a).normalized()
		y_a = z_a.cross(x_a).normalized()
		_ellipsoid(b, end_c + z_a * (0.0042 * k), Vector3(0.0034 * k, 0.0012 * k, 0.0056 * k), Basis(x_a, y_a, z_a), "e9583a" if f != 0.0 else "f46c47", 8, 4, 0.22, "ff8c69")


static func _build_fried_rice(root: Node3D) -> void:
	var b := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026122403
	# 温暖酱红滚边瓷盘：口径 .36、盘沿高约 .033、整体含饭峰高 .070，底足触地 y=0
	var cream := "f6e8d0"
	var cream_sh := "edd9ba"
	var red := "ba3c2c"
	var red_hi := "cb4836"
	var prof := [
		Vector2(0.0, 0.0042), Vector2(0.080, 0.0042), Vector2(0.083, 0.0), Vector2(0.095, 0.0),
		Vector2(0.0985, 0.0035), Vector2(0.103, 0.0085), Vector2(0.124, 0.0128), Vector2(0.148, 0.0176),
		Vector2(0.1670, 0.0218), Vector2(0.1742, 0.0206), Vector2(0.1782, 0.0228), Vector2(0.1800, 0.0260),
		Vector2(0.1792, 0.0296), Vector2(0.1758, 0.0322), Vector2(0.1710, 0.0330), Vector2(0.1664, 0.0314),
		Vector2(0.1632, 0.0286), Vector2(0.1612, 0.0258), Vector2(0.1580, 0.0242), Vector2(0.1458, 0.0195),
		Vector2(0.1444, 0.0192), Vector2(0.1430, 0.0190), Vector2(0.1320, 0.0168), Vector2(0.1100, 0.0140),
		Vector2(0.0800, 0.0128), Vector2(0.0400, 0.0124), Vector2(0.0, 0.0124),
	]
	var rhex := [
		cream_sh, cream_sh, cream, cream, cream, cream, cream, cream,
		red, red, red, red, red_hi, red_hi, red_hi, red, red, red,
		cream, cream, red, red, cream, cream, cream, cream, cream,
	]
	_lathe(b, prof, 80, rhex, 0.26)
	# 盘足细酱红线一圈呼应滚边
	_lathe(b, [Vector2(0.0980, 0.0030), Vector2(0.0992, 0.0050)], 72, [red, red_hi], 0.2)

	# ---- 以下为炒饭食物区，结束后统一精确封顶到 y=.070 ----
	var food_start := b.count()
	# 蛋炒饭半球底托（不规则手盛质感）
	var dseg := 48
	var drings := 12
	var dgrid: Array = []
	var dnrm: Array = []
	for i in drings + 1:
		var th := PI * 0.5 * float(i) / float(drings)
		var rp := PackedVector3Array()
		var rn := PackedVector3Array()
		for j in dseg:
			var ph := TAU * float(j) / float(dseg)
			rp.append(_mound_point(th, ph))
			rn.append(_mound_normal(th, ph))
		dgrid.append(rp)
		dnrm.append(rn)
	for i in drings:
		for j in dseg:
			var j1 := (j + 1) % dseg
			b.quad(dgrid[i][j], dgrid[i + 1][j], dgrid[i + 1][j1], dgrid[i][j1], dnrm[i][j], dnrm[i + 1][j], dnrm[i + 1][j1], dnrm[i][j1], _col("e2a63a", dnrm[i][j], 0.08), _col("e5ac3f", dnrm[i + 1][j], 0.08), _col("e5ac3f", dnrm[i + 1][j1], 0.08), _col("e2a63a", dnrm[i][j1], 0.08))
	# 蛋炒饭米粒：460 颗饱满椭圆米粒密布半球（暖金蛋裹色与奶白米粒交错）
	var grain_cols := ["f4c64f", "efc053", "f8d66e", "e8b23b", "fbe29a", "f6ce5c", "ffe7a6", "dca032"]
	for i in 460:
		var ct := rng.randf_range(0.035, 0.998)
		var th := acos(ct)
		var ph := float(i) * 2.399963 + rng.randf_range(-0.08, 0.08)
		var p0 := _mound_point(th, ph)
		var no := _mound_normal(th, ph)
		# 正交基：米粒局部 Y 沿法线，X/Z 在切面随机朝向
		var t1 := no.cross(Vector3.FORWARD if absf(no.z) < 0.9 else Vector3.RIGHT).normalized()
		var t2 := no.cross(t1).normalized()
		var ang := rng.randf() * TAU
		var tx := (t1 * cos(ang) + t2 * sin(ang)).normalized()
		var tz := tx.cross(no).normalized()
		var gl := rng.randf_range(0.0076, 0.0096)
		var gw := rng.randf_range(0.0032, 0.0040)
		var gt := rng.randf_range(0.0027, 0.0034)
		var gcol: String = grain_cols[i % grain_cols.size()]
		_ellipsoid(b, p0 + no * (gt * 0.22), Vector3(gl * 0.5, gt * 0.5, gw * 0.5), Basis(tx, no, tz), gcol, 8, 4, 0.10, "ffe79c" if i % 5 == 0 else gcol)
	# 盘边散落米粒（ realism：盛饭时掉在酱红滚边内侧奶油盘面的几粒米）
	for i in 58:
		var rr := rng.randf_range(0.120, 0.148)
		var a := rng.randf() * TAU
		var yf := _y_at_r(PLATE_INNER, rr)
		var ntilt := Vector3(rng.randf_range(-0.12, 0.12), 1.0, rng.randf_range(-0.12, 0.12)).normalized()
		var ang := rng.randf() * TAU
		var t1 := ntilt.cross(Vector3.FORWARD).normalized()
		var t2 := ntilt.cross(t1).normalized()
		var tx := (t1 * cos(ang) + t2 * sin(ang)).normalized()
		var tz := tx.cross(ntilt).normalized()
		var gl := rng.randf_range(0.0074, 0.0090)
		_ellipsoid(b, Vector3(cos(a) * rr, yf + 0.0015, sin(a) * rr), Vector3(gl * 0.5, 0.0015, 0.00185), Basis(tx, ntilt, tz), grain_cols[i % 7], 8, 4, 0.10)
	# 炒蛋碎块（嫩黄金黄不规则小团）
	for i in 66:
		var ct := rng.randf_range(0.06, 0.99)
		var th := acos(ct)
		var ph := rng.randf() * TAU
		var p0 := _mound_point(th, ph)
		var no := _mound_normal(th, ph)
		var s := rng.randf_range(0.0028, 0.0044)
		var bas := Basis(Vector3.UP, rng.randf() * TAU)
		_ellipsoid(b, p0 + no * 0.0012, Vector3(s * 1.15, s * 0.78, s * 0.95), bas * Basis(Vector3.RIGHT, 0.3), "ffd13f" if i % 3 else "f6ba26", 7, 4, 0.08, "ffe27a")
	# 虾仁：6 尾蜷曲粉橙虾仁点缀在蛋炒饭半球上（前三尾朝向 +Z 主视面）
	var shrimp_spots := [
		[0.92, 0.55, -0.3, 1.0], [0.78, 1.95, 0.5, 1.0], [0.86, 3.65, -0.6, 0.98],
		[0.64, 4.85, 0.9, 1.02], [0.52, 2.55, 1.4, 0.96], [0.45, 0.15, -1.1, 1.05],
	]
	for sp in shrimp_spots:
		var th: float = sp[0]
		var ph: float = sp[1]
		var p0 := _mound_point(th, ph)
		var no := _mound_normal(th, ph)
		# 虾仁蜷曲平面近似贴着饭坡切平面并略朝外立起，镜头易看清 C 形
		var z_dir := (no * 0.72 + Vector3(0.0, 0.35, 0.45)).normalized()
		var y_hint := Vector3(0.0, 1.0, 0.25)
		var x_dir := (y_hint - z_dir * y_hint.dot(z_dir)).normalized()
		if x_dir.length_squared() < 1e-6:
			x_dir = Vector3.RIGHT
		var y_dir := z_dir.cross(x_dir).normalized()
		var bas := Basis(x_dir, y_dir, z_dir) * Basis(Vector3.FORWARD, float(sp[2]))
		_shrimp(b, p0 + no * 0.0058, bas, float(sp[3]))
	# 小胡萝卜丁：切角小方块，橙亮温暖，散在饭面与盘沿奶油圈上
	for i in 52:
		var pos: Vector3
		var bas: Basis
		if i < 36:
			var ct := rng.randf_range(0.08, 0.96)
			var th := acos(ct)
			var ph := rng.randf() * TAU
			var p0 := _mound_point(th, ph)
			var no := _mound_normal(th, ph)
			pos = p0 + no * 0.0028
			bas = Basis(no.cross(Vector3.FORWARD).normalized(), no, no.cross(no.cross(Vector3.FORWARD).normalized()).normalized()) * Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
		else:
			var rr := rng.randf_range(0.122, 0.147)
			var a := rng.randf() * TAU
			pos = Vector3(cos(a) * rr, _y_at_r(PLATE_INNER, rr) + 0.0030, sin(a) * rr)
			bas = Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.18, 0.18))
		var h := rng.randf_range(0.0031, 0.0041)
		_chamfer_box(b, pos, bas, Vector3(h, h * 0.92, h), "f46e1f" if i % 3 else "ff842b", 0.06)
	# 少量翠绿葱花小粒点亮金黄饭面（极少量，不抢虾仁主体）
	for i in 22:
		var ct := rng.randf_range(0.05, 0.95)
		var th := acos(ct)
		var ph := float(i) * 2.7 + 0.4
		var p0 := _mound_point(th, ph)
		var no := _mound_normal(th, ph)
		var ntilt := (no + Vector3(0, 0.8, 0)).normalized()
		var bx := ntilt.cross(Vector3.FORWARD if absf(ntilt.z) < 0.9 else Vector3.RIGHT).normalized()
		_scallion_ring(b, p0 + no * 0.0038, Basis(bx, ntilt, bx.cross(ntilt).normalized()), 0.0026, 0.0018, rng)
	b.remap_top(food_start, 0.0124, 0.0700)
	b.flush(root, "FriedRicePlate")
