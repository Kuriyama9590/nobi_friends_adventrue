extends RefCounted
## 圣诞早晨手持小道具：toast / toast_star / parcel / album / stocking / soup。
## 在传入空 root 下生成，原点为两爪中心，局部 +Z 朝观众；不改动 root 变换。
## 全部网格实例经 art.mesh_at 创建（沿用 unshaded 贴色与材质缓存），同色小件合并以省绘制。

# 调色（六位不透明色，走 art.mats 缓存，避免半透明排序闪烁）
const C_CRUST = "c9823a"
const C_CRUMB = "f9e1ac"
const C_CRUMB_SIDE = "e8bf78"
const C_CUT_EDGE = "d8a252"
const C_JAM = "e03b4b"
const C_JAM_HI = "ff9fb0"
const C_PINE = "1d6a52"
const C_PINE_DK = "175541"
const C_RIBBON = "cc3040"
const C_RIBBON_DK = "b02435"
const C_RIBBON_HI = "e86972"
const C_GOLD = "f2ba3d"
const C_GOLD_HI = "ffe08a"
const C_GOLD_DK = "8c5b1e"
const C_PAPER = "f4e6c8"
const C_PAPER_HI = "fbf0da"
const C_PAPER_EDGE = "e2cba0"
const C_PHOTO = "fffcf4"
const C_CREAM = "fff4e2"
const C_CUFF_SHADE = "e5d4b6"
const C_RED = "cf2f40"
const C_RED_DK = "ad2232"
const C_BOWL = "f6ecd8"
const C_SOUP = "e88726"
const C_SOUP_HI = "f6ad52"
const C_CARROT = "ffa23a"
const C_CARROT_DK = "c95016"
const C_CARROT_LT = "ffc168"
const C_HERB = "4e8c3f"
const C_TAB = "d96b5d"


class Batch:
	extends RefCounted
	var b = {}

	func _bucket(hex: String) -> Dictionary:
		if not b.has(hex):
			b[hex] = {"v": PackedVector3Array(), "n": PackedVector3Array()}
		return b[hex]

	# 与 life_art 的 StandardMaterial3D 默认 cull_back 对齐：前表面绕序 cross·normal < 0。
	# 退化阈值取叉积长度平方 1e-20（仅滤零面积三角形，不误删毫米级小件）。
	func tri(hex: String, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		var cr = (b - a).cross(c - a)
		if cr.length_squared() < 1e-20:
			return
		var va = a
		var vb = b
		var vc = c
		var n0 = na.normalized()
		var n1 = nb.normalized()
		var n2 = nc.normalized()
		if cr.dot(n0 + n1 + n2) > 0.0:
			vb = c
			vc = b
			var tn = n1
			n1 = n2
			n2 = tn
		var pk = _bucket(hex)
		var vs: PackedVector3Array = pk["v"]
		var ns: PackedVector3Array = pk["n"]
		vs.append(va)
		vs.append(vb)
		vs.append(vc)
		ns.append(n0)
		ns.append(n1)
		ns.append(n2)
		pk["v"] = vs
		pk["n"] = ns

	func mesh_arrays(arr: Array, xf: Transform3D, hex: String) -> void:
		var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var has_n = nn.size() == vv.size()
		var ii = arr[Mesh.ARRAY_INDEX]
		var has_i = ii != null and ii.size() >= 3
		var nb = xf.basis.inverse().transposed()
		var count = int(ii.size() / 3) if has_i else int(vv.size() / 3)
		for t in count:
			var i0 = int(ii[3 * t]) if has_i else 3 * t
			var i1 = int(ii[3 * t + 1]) if has_i else 3 * t + 1
			var i2 = int(ii[3 * t + 2]) if has_i else 3 * t + 2
			var p0 = xf * vv[i0]
			var p1 = xf * vv[i1]
			var p2 = xf * vv[i2]
			var n0 = (nb * nn[i0]).normalized() if has_n else (p1 - p0).cross(p2 - p0).normalized()
			var n1 = (nb * nn[i1]).normalized() if has_n else n0
			var n2 = (nb * nn[i2]).normalized() if has_n else n0
			tri(hex, p0, p1, p2, n0, n1, n2)

	func flush(art, root: Node3D) -> Array:
		var out := []
		for hex in b.keys():
			var pk: Dictionary = b[hex]
			var vs: PackedVector3Array = pk["v"]
			if vs.size() < 3:
				continue
			var arrays = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vs
			arrays[Mesh.ARRAY_NORMAL] = pk["n"]
			var mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi: MeshInstance3D = art.mesh_at(root, mesh, Vector3.ZERO, Vector3.ONE, hex)
			mi.name = "M_" + str(hex)
			out.append(mi)
		return out


static var _box_mesh: BoxMesh = null
static var _cyl_mesh: CylinderMesh = null
static var _tor_mesh: TorusMesh = null
static var _mesh_arr_cache = {}


static func _box_arr() -> Array:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3.ONE
		_mesh_arr_cache["box"] = _box_mesh.get_mesh_arrays()
	return _mesh_arr_cache["box"]


static func _sph_arr(art) -> Array:
	if art != null and art.unit != null and art.unit.get_surface_count() > 0:
		return art.unit.get_mesh_arrays()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	return s.get_mesh_arrays()


static func _cyl_arr() -> Array:
	if _cyl_mesh == null:
		_cyl_mesh = CylinderMesh.new()
		_cyl_mesh.top_radius = 0.5
		_cyl_mesh.bottom_radius = 0.5
		_cyl_mesh.height = 1.0
		_cyl_mesh.radial_segments = 24
		_cyl_mesh.rings = 1
		_mesh_arr_cache["cyl"] = _cyl_mesh.get_mesh_arrays()
	return _mesh_arr_cache["cyl"]


static func _tor_arr() -> Array:
	if _tor_mesh == null:
		_tor_mesh = TorusMesh.new()
		_tor_mesh.inner_radius = 0.014
		_tor_mesh.outer_radius = 0.03
		_tor_mesh.rings = 24
		_tor_mesh.ring_segments = 12
		_mesh_arr_cache["tor"] = _tor_mesh.get_mesh_arrays()
	return _mesh_arr_cache["tor"]


static func _put(b: Batch, arr: Array, pos: Vector3, scl: Vector3, hex: String, basis: Basis = Basis()) -> void:
	var bs = basis * Basis.from_scale(scl) if basis != Basis() else Basis.from_scale(scl)
	b.mesh_arrays(arr, Transform3D(bs, pos), hex)


static func _ball(b: Batch, sph: Array, pos: Vector3, diam: Vector3, hex: String, rot := Vector3.ZERO) -> void:
	_put(b, sph, pos, diam, hex, Basis.from_euler(rot))


static func _block(b: Batch, pos: Vector3, size: Vector3, hex: String, rot := Vector3.ZERO) -> void:
	_put(b, _box_arr(), pos, size, hex, Basis.from_euler(rot))


static func _block_basis(b: Batch, pos: Vector3, size: Vector3, hex: String, basis: Basis) -> void:
	_put(b, _box_arr(), pos, size, hex, basis)


static func _rod(b: Batch, hex: String, p0: Vector3, p1: Vector3, thick: float) -> void:
	var d = p1 - p0
	var len = d.length()
	if len < 0.00001:
		return
	var mid = (p0 + p1) * 0.5
	var by = d.normalized()
	var bx = Vector3(1, 0, 0) - by * by.x
	if bx.length_squared() < 0.001:
		bx = Vector3(0, 0, 1) - by * by.z
	bx = bx.normalized()
	var bz = bx.cross(by).normalized()
	var frame = Basis(bx, by, bz)
	b.mesh_arrays(_cyl_arr(), Transform3D(frame * Basis.from_scale(Vector3(thick, len, thick)), mid), hex)


# ---------------------------------------------------------------------------
# 二维轮廓与基础体块
# ---------------------------------------------------------------------------

static func _cross2(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x


static func _ensure_ccw(poly: PackedVector2Array) -> PackedVector2Array:
	var area = 0.0
	for i in poly.size():
		var p = poly[i]
		var q = poly[(i + 1) % poly.size()]
		area += p.x * q.y - q.x * p.y
	if area >= 0.0:
		return poly
	var rev = PackedVector2Array()
	for i in range(poly.size() - 1, -1, -1):
		rev.append(poly[i])
	return rev


static func _rr_poly(w: float, h: float, r: float, seg = 5, c := Vector2.ZERO) -> PackedVector2Array:
	var out = PackedVector2Array()
	var hw = w * 0.5
	var hh = h * 0.5
	var rr = minf(r, minf(hw, hh) * 0.95)
	var cs = [
		Vector2(hw - rr, -hh + rr), -PI * 0.5,
		Vector2(hw - rr, hh - rr), 0.0,
		Vector2(-hw + rr, hh - rr), PI * 0.5,
		Vector2(-hw + rr, -hh + rr), PI,
	]
	for k in range(0, cs.size(), 2):
		var ctr: Vector2 = cs[k]
		var a0: float = cs[k + 1]
		for s in seg + 1:
			var a = a0 + PI * 0.5 * float(s) / float(seg)
			out.append(c + ctr + Vector2(cos(a), sin(a)) * rr)
	return _ensure_ccw(out)


static func _disc_poly(rx: float, ry: float, n = 32, c := Vector2.ZERO) -> PackedVector2Array:
	var out = PackedVector2Array()
	for i in n:
		var a = TAU * float(i) / float(n)
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return _ensure_ccw(out)


static func _star_poly(r_out: float, inner_ratio = 0.52) -> PackedVector2Array:
	var out = PackedVector2Array()
	for k in 10:
		var a = PI * 0.5 + TAU * float(k) / 10.0
		var r = r_out if k % 2 == 0 else r_out * inner_ratio
		out.append(Vector2(cos(a), sin(a)) * r)
	return out


static func _star_radius_for_width(w: float) -> float:
	return w / 1.902113


static func _subdivide_poly(poly: PackedVector2Array, per_edge: int) -> PackedVector2Array:
	var out = PackedVector2Array()
	for i in poly.size():
		var a = poly[i]
		var b = poly[(i + 1) % poly.size()]
		for s in per_edge:
			out.append(a.lerp(b, float(s) / float(per_edge)))
	return out


static func _ray_poly_dist(o: Vector2, dir: Vector2, poly: PackedVector2Array) -> float:
	var best = 1e9
	for i in poly.size():
		var a = poly[i]
		var b = poly[(i + 1) % poly.size()]
		var e = b - a
		var den = _cross2(dir, e)
		if absf(den) < 0.0000001:
			continue
		var q = a - o
		var t = _cross2(q, e) / den
		var u = _cross2(q, dir) / den
		if t > 0.0001 and u >= -0.0001 and u <= 1.0001 and t < best:
			best = t
	return best if best < 1e8 else 0.05


static func _catmull_closed(pts: PackedVector2Array, per_seg = 5) -> PackedVector2Array:
	var out = PackedVector2Array()
	var n = pts.size()
	for i in n:
		var p0 = pts[(i - 1 + n) % n]
		var p1 = pts[i]
		var p2 = pts[(i + 1) % n]
		var p3 = pts[(i + 2) % n]
		for s in per_seg:
			var t = float(s) / float(per_seg)
			var t2 = t * t
			var t3 = t2 * t
			var v = 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			out.append(v)
	return out


static func _extrude_poly(b: Batch, hex: String, poly_in: PackedVector2Array, z0: float, z1: float) -> void:
	var poly = _ensure_ccw(poly_in)
	var tris = Geometry2D.triangulate_polygon(poly)
	var fz = Vector3(0, 0, 1)
	var bz = Vector3(0, 0, -1)
	for k in range(0, tris.size(), 3):
		var a = poly[tris[k]]
		var c1 = poly[tris[k + 1]]
		var c2 = poly[tris[k + 2]]
		b.tri(hex, Vector3(a.x, a.y, z1), Vector3(c1.x, c1.y, z1), Vector3(c2.x, c2.y, z1), fz, fz, fz)
		b.tri(hex, Vector3(a.x, a.y, z0), Vector3(c1.x, c1.y, z0), Vector3(c2.x, c2.y, z0), bz, bz, bz)
	for i in poly.size():
		var p = poly[i]
		var q = poly[(i + 1) % poly.size()]
		var n = Vector3(q.y - p.y, -(q.x - p.x), 0).normalized()
		b.tri(hex, Vector3(p.x, p.y, z1), Vector3(q.x, q.y, z1), Vector3(q.x, q.y, z0), n, n, n)
		b.tri(hex, Vector3(p.x, p.y, z1), Vector3(q.x, q.y, z0), Vector3(p.x, p.y, z0), n, n, n)


static func _extrude_ring(b: Batch, hex: String, outer: PackedVector2Array, inner: PackedVector2Array, z0: float, z1: float) -> void:
	var n = mini(outer.size(), inner.size())
	if n < 3:
		return
	var on = PackedVector3Array()
	var inn = PackedVector3Array()
	for j in n:
		var to = outer[(j + 1) % n] - outer[(j - 1 + n) % n]
		on.append(Vector3(to.y, -to.x, 0).normalized())
		var ti = inner[(j + 1) % n] - inner[(j - 1 + n) % n]
		inn.append(Vector3(-ti.y, ti.x, 0).normalized())
	var f = Vector3(0, 0, 1)
	var bk = Vector3(0, 0, -1)
	for j in n:
		var j2 = (j + 1) % n
		var o0 = outer[j]
		var o1 = outer[j2]
		var i0 = inner[j]
		var i1 = inner[j2]
		b.tri(hex, Vector3(o0.x, o0.y, z1), Vector3(i0.x, i0.y, z1), Vector3(i1.x, i1.y, z1), f, f, f)
		b.tri(hex, Vector3(o0.x, o0.y, z1), Vector3(i1.x, i1.y, z1), Vector3(o1.x, o1.y, z1), f, f, f)
		b.tri(hex, Vector3(o0.x, o0.y, z0), Vector3(i0.x, i0.y, z0), Vector3(i1.x, i1.y, z0), bk, bk, bk)
		b.tri(hex, Vector3(o0.x, o0.y, z0), Vector3(i1.x, i1.y, z0), Vector3(o1.x, o1.y, z0), bk, bk, bk)
		b.tri(hex, Vector3(o0.x, o0.y, z0), Vector3(o1.x, o1.y, z0), Vector3(o1.x, o1.y, z1), on[j], on[j2], on[j2])
		b.tri(hex, Vector3(o0.x, o0.y, z0), Vector3(o1.x, o1.y, z1), Vector3(o0.x, o0.y, z1), on[j], on[j2], on[j])
		b.tri(hex, Vector3(i0.x, i0.y, z0), Vector3(i1.x, i1.y, z0), Vector3(i1.x, i1.y, z1), inn[j], inn[j2], inn[j2])
		b.tri(hex, Vector3(i0.x, i0.y, z0), Vector3(i1.x, i1.y, z1), Vector3(i0.x, i0.y, z1), inn[j], inn[j2], inn[j])


# 旋转体（profile 为 (r, y)；由外底向上绕唇口再向内下行的截面法线取 (dy, -dr) 朝外）
static func _lathe(b: Batch, hex: String, profile: PackedVector2Array, seg = 48, closed = false) -> void:
	var m = profile.size()
	if m < 2:
		return
	var n2 = []
	for i in m:
		var prev_i = (i - 1 + m) % m if closed else maxi(i - 1, 0)
		var next_i = (i + 1) % m if closed else mini(i + 1, m - 1)
		var d1 = profile[next_i] - profile[i] if next_i != i else Vector2.ZERO
		var d0 = profile[i] - profile[prev_i] if prev_i != i else Vector2.ZERO
		var n_a = Vector2(d1.y, -d1.x).normalized() if d1.length_squared() > 1e-12 else Vector2.ZERO
		var n_b = Vector2(d0.y, -d0.x).normalized() if d0.length_squared() > 1e-12 else Vector2.ZERO
		var nn = n_a + n_b
		if nn.length_squared() < 1e-8:
			nn = n_a if n_a.length_squared() > 0.1 else Vector2(1, 0)
		n2.append(nn.normalized())
	var row_steps = m if closed else m - 1
	for i in row_steps:
		var i2 = (i + 1) % m
		for j in seg:
			var a0 = TAU * float(j) / float(seg)
			var a1 = TAU * float(j + 1) / float(seg)
			var p00 = profile[i]
			var p01 = profile[i2]
			var v00 = Vector3(p00.x * cos(a0), p00.y, p00.x * sin(a0))
			var v01 = Vector3(p01.x * cos(a0), p01.y, p01.x * sin(a0))
			var v10 = Vector3(p00.x * cos(a1), p00.y, p00.x * sin(a1))
			var v11 = Vector3(p01.x * cos(a1), p01.y, p01.x * sin(a1))
			var na0 = Vector3(n2[i].x * cos(a0), n2[i].y, n2[i].x * sin(a0))
			var na1 = Vector3(n2[i2].x * cos(a0), n2[i2].y, n2[i2].x * sin(a0))
			var nb0 = Vector3(n2[i].x * cos(a1), n2[i].y, n2[i].x * sin(a1))
			var nb1 = Vector3(n2[i2].x * cos(a1), n2[i2].y, n2[i2].x * sin(a1))
			b.tri(hex, v00, v01, v11, na0, na1, nb1)
			b.tri(hex, v00, v11, v10, na0, nb1, nb0)


# ---------------------------------------------------------------------------
# 入口
# ---------------------------------------------------------------------------

static func add_prop(art, root: Node3D, kind: String) -> void:
	if art == null or root == null:
		return
	var sph = _sph_arr(art)
	var b = Batch.new()
	match kind:
		"toast":
			_make_toast(b, sph)
		"toast_star":
			_make_toast_star(b, sph)
		"parcel":
			_make_parcel(b, sph)
		"album":
			_make_album(b, sph, art, root)
		"stocking":
			_make_stocking(b, sph)
		"soup":
			_make_soup(b, sph)
		_:
			return
	b.flush(art, root)


# ---------------------------------------------------------------------------
# 1 & 2：吐司与掰出的星形小吐司
# ---------------------------------------------------------------------------

static func _make_toast(b: Batch, sph: Array) -> void:
	# 厚吐司宽 .34、高约 .29、厚 .052；中央真五角星透空孔（剧情“隔着这颗星看见帽子”）
	var tw = 0.34
	var th = 0.29
	var td = 0.052
	var sc = Vector2(0.0, 0.012)
	var outer_rect = _rr_poly(tw, th, 0.048, 8, Vector2.ZERO)
	var r_hole = _star_radius_for_width(0.174)
	var star_corners = _star_poly(r_hole, 0.52)
	var star_c = PackedVector2Array()
	for p in star_corners:
		star_c.append(p + sc)
	var s_loop = _subdivide_poly(star_c, 3)
	var n = s_loop.size()
	var o_out = PackedVector2Array()
	var o_cin = PackedVector2Array()
	var j_out = PackedVector2Array()
	for i in n:
		var v = s_loop[i] - sc
		var dist = v.length()
		var dir = v / maxf(dist, 0.0001)
		var ro = _ray_poly_dist(sc, dir, outer_rect)
		o_out.append(sc + dir * ro)
		o_cin.append(sc + dir * maxf(ro - 0.016, 0.02))
		j_out.append(sc + dir * (dist + 0.017))

	# 外皮烤黄边全厚，内瓤微退 .002 显层次不共面
	_extrude_ring(b, C_CRUST, o_out, o_cin, -td * 0.5, td * 0.5)
	_extrude_ring(b, C_CRUMB, o_cin, s_loop, -td * 0.5 + 0.002, td * 0.5 - 0.002)
	# 背面薄烘色底圈（略低于底面外、不共面）
	_extrude_ring(b, C_CRUMB_SIDE, o_cin, s_loop, -td * 0.5 - 0.0008, -td * 0.5 - 0.0002)
	# 星孔周围薄薄一圈草莓果酱（内圈即星孔边，薄薄贴在正面内瓤上）
	_extrude_ring(b, C_JAM, j_out, s_loop, td * 0.5 - 0.003, td * 0.5 - 0.0002)
	# 果酱高光小点（嵌在果酱上表面）
	var z_jam_top = td * 0.5 - 0.0002
	for pt in [Vector2(-0.056, 0.045), Vector2(0.06, 0.034), Vector2(0.03, -0.034)]:
		_ball(b, sph, Vector3(pt.x, pt.y + sc.y, z_jam_top - 0.0006), Vector3(0.011, 0.0065, 0.004), C_JAM_HI)
	# 内瓤两粒淡淡烘色小点（靠近四角留白处，远离果酱圈）
	_ball(b, sph, Vector3(-0.122, 0.078, td * 0.5 - 0.0022), Vector3(0.016, 0.01, 0.0025), C_CUT_EDGE)
	_ball(b, sph, Vector3(0.12, -0.072, td * 0.5 - 0.0022), Vector3(0.015, 0.011, 0.0025), C_CUT_EDGE)


static func _make_toast_star(b: Batch, sph: Array) -> void:
	# 掰出的一口星形小吐司：宽 .18，与吐司星孔同星形比例，焦黄切边+软瓤
	var r_out = _star_radius_for_width(0.18)
	var outer = _star_poly(r_out, 0.52)
	var inner = _star_poly(r_out * 0.87, 0.52)
	var d = 0.048
	_extrude_ring(b, C_CUT_EDGE, outer, inner, -d * 0.5, d * 0.5)
	_extrude_poly(b, C_CRUMB, inner, -d * 0.5 + 0.0015, d * 0.5 - 0.0015)
	# 边角一点蹭上的草莓果酱（位于内瓤右下瓣，清楚可见）
	_ball(b, sph, Vector3(0.03, -0.016, d * 0.5 - 0.0008), Vector3(0.028, 0.018, 0.0045), C_JAM)


# ---------------------------------------------------------------------------
# 3：松绿红带小扁礼物（金铃蝴蝶结）
# ---------------------------------------------------------------------------

static func _make_parcel(b: Batch, sph: Array) -> void:
	var w = 0.41
	var h = 0.28
	var d = 0.096
	_block(b, Vector3.ZERO, Vector3(w, h, d), C_PINE)
	# 包装纸折角（正面下两角三角折痕）
	var fold1 = PackedVector2Array([Vector2(-0.205, -0.14), Vector2(-0.145, -0.14), Vector2(-0.205, -0.08)])
	var fold2 = PackedVector2Array([Vector2(0.205, -0.14), Vector2(0.145, -0.14), Vector2(0.205, -0.08)])
	_extrude_poly(b, C_PINE_DK, fold1, d * 0.5 + 0.0002, d * 0.5 + 0.0018)
	_extrude_poly(b, C_PINE_DK, fold2, d * 0.5 + 0.0002, d * 0.5 + 0.0018)

	# 红织带十字包扎六面连续；侧/顶/底面织带不超出盒外廓，正面横竖带错层 .0005 防共面
	var rw = 0.034
	_block(b, Vector3(0, 0, d * 0.5 + 0.0022), Vector3(rw, h, 0.004), C_RIBBON)
	_block(b, Vector3(0, 0, -d * 0.5 - 0.0022), Vector3(rw, h, 0.004), C_RIBBON)
	_block(b, Vector3(0, h * 0.5 + 0.0002, 0), Vector3(rw, 0.0018, d), C_RIBBON)
	_block(b, Vector3(0, -h * 0.5 - 0.0002, 0), Vector3(rw, 0.0018, d), C_RIBBON)
	_block(b, Vector3(0, 0, d * 0.5 + 0.0027), Vector3(w, rw, 0.0042), C_RIBBON)
	_block(b, Vector3(0, 0, -d * 0.5 - 0.0027), Vector3(w, rw, 0.0042), C_RIBBON)
	_block(b, Vector3(w * 0.5 + 0.0002, 0, 0), Vector3(0.0018, rw, d), C_RIBBON)
	_block(b, Vector3(-w * 0.5 - 0.0002, 0, 0), Vector3(0.0018, rw, d), C_RIBBON)
	# 织带浅色细织纹线
	_block(b, Vector3(0, rw * 0.5 - 0.004, d * 0.5 + 0.0051), Vector3(w - 0.004, 0.003, 0.0015), C_RIBBON_HI)
	_block(b, Vector3(0, -rw * 0.5 + 0.004, d * 0.5 + 0.0051), Vector3(w - 0.004, 0.003, 0.0015), C_RIBBON_HI)

	# 蝴蝶结：两个椭圆镂空环结圈 + 结心 + 两条织带飘带尾
	var loop_basis = Basis(Vector3(1, 0, 0), PI * 0.5) # 圆环由 XZ 立到 XY，面朝 +Z
	var z_bow = d * 0.5 + 0.011
	for s in [-1.0, 1.0]:
		var rot_z = Basis(Vector3(0, 0, 1), s * 0.44)
		var bs = rot_z * loop_basis * Basis.from_scale(Vector3(1.12, 1.0, 1.32))
		b.mesh_arrays(_tor_arr(), Transform3D(bs, Vector3(s * 0.05, 0.058, z_bow)), C_RIBBON)
	# 结心
	_ball(b, sph, Vector3(0, 0.054, z_bow + 0.004), Vector3(0.044, 0.036, 0.028), C_RIBBON_DK)
	_ball(b, sph, Vector3(0, 0.055, z_bow + 0.007), Vector3(0.036, 0.03, 0.024), C_RIBBON)
	# 飘带尾（短而向外下撇两条，收在蝴蝶结结心附近，轮廓分明不混进竖织带）
	_block(b, Vector3(-0.04, 0.036, d * 0.5 + 0.009), Vector3(0.022, 0.062, 0.007), C_RIBBON, Vector3(0, 0, -0.58))
	_block(b, Vector3(0.04, 0.036, d * 0.5 + 0.009), Vector3(0.022, 0.062, 0.007), C_RIBBON, Vector3(0, 0, 0.58))
	_block(b, Vector3(-0.04, 0.036, d * 0.5 + 0.0128), Vector3(0.005, 0.05, 0.002), C_RIBBON_HI, Vector3(0, 0, -0.58))
	_block(b, Vector3(0.04, 0.036, d * 0.5 + 0.0128), Vector3(0.005, 0.05, 0.002), C_RIBBON_HI, Vector3(0, 0, 0.58))

	# 拴在蝴蝶结下的金铃：短金绳 + 顶环 + 铃身 + 铃口横缝 + 高光（位置都在蝴蝶结正下方）
	var z_bell = d * 0.5 + 0.014
	_block(b, Vector3(0, 0.03, z_bell - 0.004), Vector3(0.007, 0.026, 0.007), C_GOLD_DK)
	_ball(b, sph, Vector3(0, -0.002, z_bell), Vector3(0.05, 0.048, 0.036), C_GOLD)
	_ball(b, sph, Vector3(0, 0.023, z_bell), Vector3(0.017, 0.015, 0.014), C_GOLD_DK)
	_ball(b, sph, Vector3(0, -0.022, z_bell), Vector3(0.036, 0.012, 0.03), C_GOLD_DK)
	_block(b, Vector3(0, -0.019, z_bell + 0.016), Vector3(0.024, 0.005, 0.004), C_GOLD_DK)
	_ball(b, sph, Vector3(-0.012, 0.007, z_bell + 0.014), Vector3(0.013, 0.015, 0.007), C_GOLD_HI)


# ---------------------------------------------------------------------------
# 4：横向半展开手工风琴相册
# ---------------------------------------------------------------------------

static func _make_album(b: Batch, sph: Array, art, root: Node3D) -> void:
	# 中页：深松绿封底衬板 + 暖厚纸芯 + 前页，面片法线严格 +Z
	_block(b, Vector3(0, 0, -0.012), Vector3(0.37, 0.266, 0.008), C_PINE)
	_block(b, Vector3(0, 0, 0.0), Vector3(0.356, 0.252, 0.014), C_PAPER)
	_block(b, Vector3(0, 0, 0.008), Vector3(0.358, 0.254, 0.004), C_PAPER_HI)
	var z_page_front = 0.010
	# 相纸外框 .336 x .196，内部精确留白 .32 x .18 供贴照片
	_block(b, Vector3(0, 0, z_page_front + 0.002), Vector3(0.336, 0.196, 0.004), C_PHOTO)
	var z_photo_front = z_page_front + 0.004 # = 0.014
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			_block(b, Vector3(sx * 0.1645, sy * 0.0945, z_photo_front - 0.0012), Vector3(0.006, 0.006, 0.0016), C_TAB if sx * sy > 0 else C_PINE)

	# PrintSurface：空 Node3D，直接在 root 下，局部 +Z 与相纸面片对齐，位于相纸表面前 .002
	var ps = Node3D.new()
	ps.name = "PrintSurface"
	ps.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, z_photo_front + 0.002))
	root.add_child(ps)

	# 两侧 52° 半展开折翼（全部并入主批次按颜色合并，减少绘制节点）
	var theta = deg_to_rad(52.0)
	var w_side = 0.188
	var xh = 0.178
	var xmid = xh + cos(theta) * w_side * 0.5
	var zmid = -sin(theta) * w_side * 0.5
	for s in [-1.0, 1.0]:
		var wpos = Vector3(s * xmid, 0.0, zmid)
		var wbasis = Basis(Vector3.UP, s * theta)
		# 外封深松绿硬壳
		_block_basis(b, wpos + wbasis * Vector3(0, 0, -0.010), Vector3(w_side + 0.016, 0.268, 0.010), C_PINE, wbasis)
		# 封壳外红织带贴条
		_block_basis(b, wpos + wbasis * Vector3(0, -0.118, -0.016), Vector3(w_side - 0.01, 0.012, 0.004), C_RIBBON_DK, wbasis)
		# 暖厚纸两层叠页
		_block_basis(b, wpos + wbasis * Vector3(0, 0, 0.0), Vector3(w_side - 0.004, 0.25, 0.012), C_PAPER, wbasis)
		_block_basis(b, wpos + wbasis * Vector3(0, 0, 0.008), Vector3(w_side - 0.006, 0.248, 0.004), C_PAPER_HI, wbasis)
		# 空白相片位（内衬浅卡纸边 + 暖白相纸）
		_block_basis(b, wpos + wbasis * Vector3(0, 0.012, 0.0105), Vector3(0.138, 0.106, 0.001), C_PAPER_EDGE, wbasis)
		_block_basis(b, wpos + wbasis * Vector3(0, 0.012, 0.0115), Vector3(0.128, 0.096, 0.003), C_PHOTO, wbasis)
		# 外侧松绿小书签带
		_block_basis(b, wpos + wbasis * Vector3(s * (w_side * 0.5 - 0.022), -0.128, 0.009), Vector3(0.016, 0.03, 0.004), C_PINE_DK, wbasis)

	# 最外侧手风琴 Z 字回折窄页（向后内扣形成锯齿折页轮廓）
	var w_ret = 0.072
	var th2 = deg_to_rad(78.0)
	for s in [-1.0, 1.0]:
		var ox = s * (xh + cos(theta) * w_side)
		var oz = -sin(theta) * w_side
		var dirx = -s * cos(th2)
		var dirz = -sin(th2)
		var mid_ret = Vector3(ox + dirx * w_ret * 0.5, 0.0, oz + dirz * w_ret * 0.5)
		var yaw_ret = atan2(-dirz, dirx)
		_block(b, mid_ret, Vector3(w_ret, 0.246, 0.008), C_PAPER, Vector3(0, yaw_ret, 0))
		_block(b, mid_ret + Vector3(0, 0.124, 0), Vector3(w_ret, 0.004, 0.009), C_PINE, Vector3(0, yaw_ret, 0))

	# 折缝纸层厚度（左右铰链处层叠薄纸边，手风琴折层感）
	for s in [-1.0, 1.0]:
		for k in 3:
			_block(b, Vector3(s * (0.173 + 0.004 * k), 0.0, -0.006 - 0.004 * k), Vector3(0.0035, 0.252 - 0.006 * k, 0.018), C_PAPER_EDGE if k % 2 == 1 else C_PAPER)

	# 圣诞线装：相页左纸边红棉线长针脚 + 交叉线装 X 针 + 下端小线结（在相纸外侧 x≈-0.174，不碰 .32 相片区）
	var x_thread = -0.1735
	_block(b, Vector3(x_thread, 0.0, z_page_front + 0.0012), Vector3(0.003, 0.208, 0.0024), C_RIBBON)
	for k in 6:
		var yy = -0.095 + 0.038 * k
		_rod(b, C_RIBBON, Vector3(x_thread - 0.004, yy - 0.012, z_page_front + 0.0022), Vector3(x_thread + 0.004, yy + 0.012, z_page_front + 0.0022), 0.0028)
		_rod(b, C_RIBBON_DK, Vector3(x_thread - 0.004, yy + 0.012, z_page_front + 0.0032), Vector3(x_thread + 0.004, yy - 0.012, z_page_front + 0.0032), 0.0026)
		_ball(b, sph, Vector3(x_thread, yy, z_page_front + 0.0032), Vector3(0.0055, 0.0055, 0.004), C_RIBBON)
	# 线装下端小线球结
	_ball(b, sph, Vector3(x_thread, -0.116, z_page_front + 0.0025), Vector3(0.012, 0.012, 0.008), C_RIBBON)
	# 右侧折缝处少量松绿细线点缀（背面与折缝也带手工线装感）
	for s in [-1.0, 1.0]:
		for k in 3:
			var yy = -0.06 + 0.06 * k
			_rod(b, C_PINE, Vector3(s * 0.174, yy - 0.012, -0.002), Vector3(s * 0.174, yy + 0.012, -0.022), 0.003)

	# 织带小蝴蝶夹：夹在相页左上外缘（远离 .32 x .18 相片区）
	var z_clip = 0.0155
	_block(b, Vector3(-0.145, 0.132, z_clip - 0.002), Vector3(0.046, 0.012, 0.005), C_GOLD_DK)
	for s in [-1.0, 1.0]:
		_ball(b, sph, Vector3(-0.145 + s * 0.019, 0.142, z_clip + 0.004), Vector3(0.034, 0.026, 0.014), C_RIBBON, Vector3(0, 0, s * 0.38))
		_ball(b, sph, Vector3(-0.145 + s * 0.020, 0.142, z_clip + 0.008), Vector3(0.016, 0.012, 0.006), C_RIBBON_DK, Vector3(0, 0, s * 0.38))
	_block(b, Vector3(-0.168, 0.108, z_clip + 0.002), Vector3(0.012, 0.042, 0.006), C_RIBBON, Vector3(0, 0, -0.28))
	_block(b, Vector3(-0.156, 0.11, z_clip - 0.001), Vector3(0.011, 0.036, 0.005), C_RIBBON_DK, Vector3(0, 0, 0.22))
	_ball(b, sph, Vector3(-0.145, 0.14, z_clip + 0.01), Vector3(0.016, 0.016, 0.012), C_RIBBON)


# ---------------------------------------------------------------------------
# 5：红白针织圣诞袜（弯脚头与雪花）
# ---------------------------------------------------------------------------

static func _make_stocking(b: Batch, sph: Array) -> void:
	# 弯脚袜轮廓（脚尖弯向画面左 -X），红袜身范围 y∈[-.17, +.16]，袜口顶到 +.17，总高精确 .34
	var ctrl = PackedVector2Array([
		Vector2(-0.066, 0.168), Vector2(0.066, 0.168),
		Vector2(0.063, 0.075), Vector2(0.061, -0.005),
		Vector2(0.073, -0.06), Vector2(0.066, -0.112),
		Vector2(0.02, -0.146), Vector2(-0.05, -0.152),
		Vector2(-0.112, -0.14), Vector2(-0.12, -0.108),
		Vector2(-0.096, -0.076), Vector2(-0.048, -0.06),
		Vector2(-0.061, -0.015), Vector2(-0.064, 0.075),
	])
	var sm = _catmull_closed(ctrl, 5)
	var ymin = 1e9
	var ymax = -1e9
	for p in sm:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	var sc_y = 0.33 / (ymax - ymin)
	var body_poly = PackedVector2Array()
	for p in sm:
		body_poly.append(Vector2(p.x * sc_y, (p.y - ymin) * sc_y - 0.17))
	var body_d = 0.06
	var z_body_front = body_d * 0.5 # 0.03
	# 红针织袜身整体挤出
	_extrude_poly(b, C_RED, body_poly, -body_d * 0.5, body_d * 0.5)
	# 正面微鼓针织软面（缩 .95 略偏下，鼓出 .004）
	var puff_front = PackedVector2Array()
	for p in body_poly:
		puff_front.append(p * 0.95 + Vector2(0.0, -0.004))
	_extrude_poly(b, C_RED, puff_front, z_body_front - 0.002, z_body_front + 0.004)
	var z_sock_face = z_body_front + 0.004 # 0.034

	# 顶部白色罗纹厚袜口：单个圆角挤出块完整包住袜顶（前后厚于袜身，杜绝红块穿出）
	var cuff_y = 0.139 # 顶 0.170，底 0.108
	var cuff_poly = _rr_poly(0.15, 0.062, 0.012, 4, Vector2(0.0, cuff_y))
	_extrude_poly(b, C_CREAM, cuff_poly, -0.039, 0.039)
	# 袜口罗纹竖纹贴在袜口表面外（z=±0.039 外 .0012，不共面）
	for k in range(-4, 5):
		var xx = k * 0.015
		_block(b, Vector3(xx, cuff_y - 0.002, 0.0398), Vector3(0.0034, 0.04, 0.0018), C_CUFF_SHADE)
		_block(b, Vector3(xx, cuff_y - 0.002, -0.0398), Vector3(0.0034, 0.04, 0.0018), C_CUFF_SHADE)
	# 袜口下沿红细滚边线（前后薄条）
	_block(b, Vector3(0, 0.1095, 0.0398), Vector3(0.136, 0.0045, 0.002), C_RED)
	_block(b, Vector3(0, 0.1095, -0.0398), Vector3(0.136, 0.0045, 0.002), C_RED)

	# 白色脚尖针织贴（平面椭圆薄贴完全位于红脚尖轮廓内，不外鼓不侧凸）
	var toe_c = Vector2(-0.076, -0.122)
	_extrude_poly(b, C_CREAM, _disc_poly(0.021, 0.018, 24, toe_c), z_sock_face + 0.0004, z_sock_face + 0.0032)
	_extrude_poly(b, C_CREAM, _disc_poly(0.021, 0.018, 24, toe_c), -z_sock_face - 0.0032, -z_sock_face - 0.0004)
	# 踝部两道白色针织横条
	for yy in [-0.044, -0.055]:
		_block(b, Vector3(-0.002, yy, z_sock_face + 0.001), Vector3(0.106, 0.004, 0.0024), C_CREAM)
		_block(b, Vector3(-0.002, yy, -z_sock_face - 0.001), Vector3(0.106, 0.004, 0.0024), C_CREAM)

	# 腿面六出雪花（前后两面白色针织雪花）
	var snow_c = Vector2(-0.002, 0.044)
	for side_z in [1.0, -1.0]:
		var zz = side_z * (z_sock_face + 0.0026)
		for k in 6:
			var a = PI * 0.5 + TAU * float(k) / 6.0
			var dir = Vector2(cos(a), sin(a))
			_snow_bar(b, snow_c + dir * 0.006, snow_c + dir * 0.036, zz, 0.0052, 0.004)
			for bs in [-1.0, 1.0]:
				var ba = a + bs * 0.62
				var bd = Vector2(cos(ba), sin(ba))
				var q0 = snow_c + dir * 0.022
				_snow_bar(b, q0, q0 + bd * 0.012, zz, 0.004, 0.004)
		_ball(b, sph, Vector3(snow_c.x, snow_c.y, zz), Vector3(0.012, 0.012, 0.007), C_CREAM)
	for side_z in [-1.0, 1.0]:
		for xx in [-0.024, 0.024]:
			_ball(b, sph, Vector3(xx, -0.016, side_z * (z_sock_face + 0.0018)), Vector3(0.009, 0.009, 0.005), C_CREAM)


static func _snow_bar(b: Batch, p0: Vector2, p1: Vector2, zz: float, w: float, thick: float) -> void:
	var dx = p1.x - p0.x
	var dy = p1.y - p0.y
	var len = sqrt(dx * dx + dy * dy)
	var mid = Vector3((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5, zz)
	_block(b, mid, Vector3(len, w, thick), C_CREAM, Vector3(0, 0, atan2(dy, dx)))


# ---------------------------------------------------------------------------
# 6：米白红边大口暖陶碗 + 胡萝卜浓汤与胡萝卜花
# ---------------------------------------------------------------------------

static func _make_soup(b: Batch, sph: Array) -> void:
	# 碗口径 .34、总高 .16（y∈[-.08, +.08]）。米白陶身唇顶略低，红边带完整包住唇口，单圈干净红边。
	var prof = PackedVector2Array([
		Vector2(0.0, -0.08), Vector2(0.082, -0.08), Vector2(0.106, -0.072),
		Vector2(0.13, -0.05), Vector2(0.151, -0.016), Vector2(0.163, 0.022),
		Vector2(0.1685, 0.056), Vector2(0.168, 0.074), Vector2(0.1655, 0.0775),
		Vector2(0.1515, 0.0765), Vector2(0.149, 0.062), Vector2(0.1445, 0.05),
		Vector2(0.134, 0.024), Vector2(0.106, -0.018), Vector2(0.072, -0.04),
		Vector2(0.0, -0.044),
	])
	_lathe(b, C_BOWL, prof, 56, false)
	# 红边碗口唇圈：简单矩形截面旋转成闭合圆环（r .149.. .17，y .06.. .08），不共面、单圈红边
	var rim_ring = PackedVector2Array([
		Vector2(0.149, 0.060), Vector2(0.170, 0.060), Vector2(0.170, 0.080), Vector2(0.149, 0.080),
	])
	_lathe(b, C_RED, rim_ring, 56, true)

	# 胡萝卜浓汤液面抬高至 y=.063（距碗口 1.7cm），半径贴合红圈内壁让橙汤清晰可见
	var soup_y = 0.063
	# 红圈内壁半径在 y=.063 处为 .149；汤面半径 .1505 嵌入内壁下缘（y=.060）后缘，正面无缝
	var soup_prof = PackedVector2Array([
		Vector2(0.0, soup_y - 0.006), Vector2(0.145, soup_y - 0.006), Vector2(0.1505, soup_y - 0.0015),
		Vector2(0.1505, soup_y), Vector2(0.0, soup_y),
	])
	_lathe(b, C_SOUP, soup_prof, 56, false)
	# 汤面浅金橙旋纹（汤面之上 .0012，薄环不共面）
	_lathe(b, C_SOUP_HI, PackedVector2Array([
		Vector2(0.072, soup_y + 0.0008), Vector2(0.085, soup_y + 0.0012), Vector2(0.094, soup_y + 0.0008),
	]), 48, false)
	_lathe(b, C_SOUP_HI, PackedVector2Array([
		Vector2(0.028, soup_y + 0.0008), Vector2(0.04, soup_y + 0.0012), Vector2(0.048, soup_y + 0.0008),
	]), 40, false)

	# 一朵小胡萝卜花：暗橙描边外圈 + 亮金橙六瓣花面 + 奶油花心，平贴汤面略朝观众倾，不与橙汤融为一体
	var f_poly = PackedVector2Array()
	for k in 72:
		var a = TAU * float(k) / 72.0
		var r = 0.039 + 0.0072 * cos(6.0 * a)
		f_poly.append(Vector2(cos(a) * r, sin(a) * r))

	var fb = Batch.new()
	# 深橙底托形成花瓣外轮廓边
	_extrude_poly(fb, C_CARROT_DK, f_poly, -0.0025, 0.0032)
	# 亮金橙花瓣面（内缩 .88 露出外圈深橙边）
	_extrude_poly(fb, C_CARROT, _scaled_poly(f_poly, 0.88), 0.0030, 0.0056)

	# 局部 +Z 为花面朝上：绕 X 旋转到接近水平（仅前倾约 8° 朝观众），完整保留花片尺寸
	var flower_rot = Basis(Vector3(1, 0, 0), -PI * 0.5 + 0.20) * Basis(Vector3(0, 1, 0), 0.15)
	# 以亮橙花瓣主面（C_CARROT）顶点旋转后的最大 y 定位在汤面上方 .0062，底托自然浸在浓汤里
	var main_top_y = -1e9
	var main_vv: PackedVector3Array = fb.b[C_CARROT]["v"]
	for v in main_vv:
		main_top_y = maxf(main_top_y, (flower_rot * v).y)
	var f_center = Vector3(-0.01, (soup_y + 0.0062) - main_top_y, 0.022)
	for hex in fb.b.keys():
		var pk: Dictionary = fb.b[hex]
		var vv2: PackedVector3Array = pk["v"]
		var nn: PackedVector3Array = pk["n"]
		for t in range(0, vv2.size(), 3):
			var a = f_center + flower_rot * vv2[t]
			var b1 = f_center + flower_rot * vv2[t + 1]
			var c1 = f_center + flower_rot * vv2[t + 2]
			var n0: Vector3 = (flower_rot * nn[t]).normalized()
			var n1: Vector3 = (flower_rot * nn[t + 1]).normalized()
			var n2: Vector3 = (flower_rot * nn[t + 2]).normalized()
			b.tri(hex, a, b1, c1, n0, n1, n2)
	# 花心奶油小圆点（贴在花面中央表面外）
	var c_nrm = (flower_rot * Vector3(0, 0, 1)).normalized()
	_ball(b, sph, f_center + c_nrm * 0.0072, Vector3(0.017, 0.017, 0.009), C_CREAM)
	# 汤面两小片嫩绿香叶点缀（扁贴汤面之上）
	_ball(b, sph, Vector3(0.062, soup_y + 0.0018, 0.042), Vector3(0.024, 0.004, 0.015), C_HERB, Vector3(0, 0.4, 0))
	_ball(b, sph, Vector3(-0.068, soup_y + 0.0018, 0.046), Vector3(0.02, 0.004, 0.013), C_HERB, Vector3(0, -0.3, 0))


static func _scaled_poly(poly: PackedVector2Array, f: float) -> PackedVector2Array:
	var out = PackedVector2Array()
	for p in poly:
		out.append(p * f)
	return out
