extends RefCounted
## 雪灯便利店临街玻璃上的圣诞电玩节小海报（纯建模与矢量色块，无字体/文字资源）。
## static func build(p, root: Node3D) -> void：正面朝 +Z，中心为原点，宽 .60、高 .78，总厚度 < .033，背面纯纸色无图案。
## 全部同色面合并为单 ArrayMesh（按六位色缓存复用），经 p.kit.mesh_at 挂载，沿用无光照贴色与材质缓存。

const PAPER := "fbf4e4"
const PAPER_BACK := "f5ecd9"
const CREAM_HI := "fffaf0"
const CREAM_SHADE := "eadbc1"
const PALE_MINT := "d4f3e8"
const MINT_MID := "9be2ce"
const MINT := "4ec4aa"
const MINT_DEEP := "229b83"
const RED := "df4133"
const RED_DEEP := "bb2d24"
const WOOD := "e4ae70"
const WOOD_DK := "b47a3f"
const COCOA := "6d4b40"
const TAPE_MINT := "bfe7d7"
const TAPE_MINT_HI := "e6f7f0"
const TAPE_PEACH := "f5d2c4"
const TAPE_PEACH_HI := "fdebe4"

const HALF_W := 0.30
const HALF_H := 0.39
const PAPER_T := 0.0040
const TAPE_Z := 0.0044

static var _baked: Dictionary = {}


class Batch extends RefCounted:
	var b: Dictionary = {}

	func quad(h: String, a: Vector3, c: Vector3, d: Vector3, e: Vector3, na: Vector3, nc: Vector3, nd: Vector3, ne: Vector3) -> void:
		# 拆成两个三角形，各自保留顶点法线以贴合微翘纸面。
		tri_n(h, a, c, d, na, nc, nd)
		tri_n(h, a, d, e, na, nd, ne)

	func tri_n(h: String, p0: Vector3, p1: Vector3, p2: Vector3, n0: Vector3, n1: Vector3, n2: Vector3) -> void:
		# life_art 默认 cull_back，正面满足 (b-a).cross(c-a).dot(n) <= 0。
		var cr: Vector3 = (p1 - p0).cross(p2 - p0)
		if cr.length_squared() < 1e-20:
			return
		var vb: Vector3 = p1
		var vc: Vector3 = p2
		var nb: Vector3 = n1
		var nc: Vector3 = n2
		if cr.dot(n0 + n1 + n2) > 0.0:
			vb = p2
			vc = p1
			nb = n2
			nc = n1
		if not b.has(h):
			b[h] = [PackedVector3Array(), PackedVector3Array()]
		var pair: Array = b[h]
		var vs: PackedVector3Array = pair[0]
		var ns: PackedVector3Array = pair[1]
		vs.append(p0)
		vs.append(vb)
		vs.append(vc)
		ns.append(n0.normalized())
		ns.append(nb.normalized())
		ns.append(nc.normalized())
		b[h] = [vs, ns]

	func meshes() -> Dictionary:
		var out: Dictionary = {}
		for k in b.keys():
			var h: String = str(k)
			var pair: Array = b[h]
			var vs: PackedVector3Array = pair[0]
			if vs.size() < 3:
				continue
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = vs
			arr[Mesh.ARRAY_NORMAL] = pair[1]
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out[h] = m
		return out


# ---------------------------------------------------------------------------
# 纸面微翘与坐标变换
# ---------------------------------------------------------------------------

static func _paper_z(x: float, y: float) -> float:
	var ax: float = absf(x)
	var ay: float = absf(y)
	var tx: float = clampf((ax - 0.205) / 0.095, 0.0, 1.0)
	var ty: float = clampf((ay - 0.295) / 0.095, 0.0, 1.0)
	var sx: float = tx * tx * (3.0 - 2.0 * tx)
	var sy: float = ty * ty * (3.0 - 2.0 * ty)
	var curl: float = 0.0105 * sx * sy
	var ex: float = clampf((ax - 0.27) / 0.03, 0.0, 1.0)
	var sgn: float = 1.0 if x >= 0.0 else -1.0
	var wave: float = 0.0010 * ex * ex * sin(y * 29.0 + sgn * 0.8)
	var by: float = clampf((-y - 0.345) / 0.045, 0.0, 1.0)
	var lift: float = 0.0016 * by * by
	return curl + wave + lift


static func _pnormal(x: float, y: float) -> Vector3:
	var e: float = 0.002
	var dzdx: float = (_paper_z(x + e, y) - _paper_z(x - e, y)) / (2.0 * e)
	var dzdy: float = (_paper_z(x, y + e) - _paper_z(x, y - e)) / (2.0 * e)
	return Vector3(-dzdx, -dzdy, 1.0).normalized()


static func _vp(p: Vector2, off: float) -> Vector3:
	return Vector3(p.x, p.y, _paper_z(p.x, p.y) + off)


static func _vn(p: Vector2) -> Vector3:
	return _pnormal(p.x, p.y)


static func _tp(local_p: Vector2, origin: Vector2, rot: float) -> Vector2:
	return origin + local_p.rotated(rot)


# ---------------------------------------------------------------------------
# 二维轮廓与笔触（全部带厚度贴合纸面）
# ---------------------------------------------------------------------------

static func _poly(bt: Batch, hex: String, local_pts: PackedVector2Array, origin: Vector2, rot: float, off: float) -> void:
	var pts := PackedVector2Array()
	for p in local_pts:
		pts.append(_tp(p, origin, rot))
	_poly_world(bt, hex, pts, off)


static func _poly_world(bt: Batch, hex: String, pts: PackedVector2Array, off: float) -> void:
	if pts.size() < 3:
		return
	var idx: PackedInt32Array = Geometry2D.triangulate_polygon(pts)
	var i: int = 0
	while i + 2 < idx.size():
		var a: Vector2 = pts[idx[i]]
		var c: Vector2 = pts[idx[i + 1]]
		var d: Vector2 = pts[idx[i + 2]]
		bt.tri_n(hex, _vp(a, off), _vp(c, off), _vp(d, off), _vn(a), _vn(c), _vn(d))
		i += 3


static func _disc(bt: Batch, hex: String, center: Vector2, rx: float, ry: float, rot: float, off: float, seg: int = 16) -> void:
	var local_pts := PackedVector2Array()
	for i in seg:
		var a: float = TAU * float(i) / float(seg)
		local_pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	_poly(bt, hex, local_pts, center, rot, off)


static func _ellipse_pts(cx: float, cy: float, rx: float, ry: float, seg: int = 36) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in seg:
		var a: float = TAU * float(i) / float(seg)
		pts.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	return pts


static func _stroke(bt: Batch, hex: String, local_pts: PackedVector2Array, origin: Vector2, rot: float, width: float, off: float, closed: bool = false) -> void:
	var n: int = local_pts.size()
	if n < 2:
		return
	var pts := PackedVector2Array()
	for p in local_pts:
		pts.append(_tp(p, origin, rot))
	var r: float = width * 0.5
	var seg_count: int = n if closed else n - 1
	for i in seg_count:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var d: Vector2 = b - a
		if d.length_squared() < 1e-12:
			continue
		var perp: Vector2 = Vector2(-d.y, d.x).normalized() * r
		var p0: Vector2 = a - perp
		var p1: Vector2 = a + perp
		var p2: Vector2 = b + perp
		var p3: Vector2 = b - perp
		bt.quad(hex, _vp(p0, off), _vp(p1, off), _vp(p2, off), _vp(p3, off), _vn(p0), _vn(p1), _vn(p2), _vn(p3))
	for j in n:
		_disc(bt, hex, pts[j], r, r, 0.0, off, 10)


static func _bez(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		var t: float = float(i) / float(steps)
		var u: float = 1.0 - t
		out.append(p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t))
	return out


static func _qbez(p0: Vector2, p1: Vector2, p2: Vector2, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		var t: float = float(i) / float(steps)
		var u: float = 1.0 - t
		out.append(p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t))
	return out


static func _append_pts(dst: PackedVector2Array, src: PackedVector2Array, skip_first: bool = true) -> PackedVector2Array:
	var out: PackedVector2Array = dst.duplicate()
	for i in src.size():
		if skip_first and i == 0:
			continue
		out.append(src[i])
	return out


static func _star_pts(r_out: float, r_in: float, points: int, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in points * 2:
		var a: float = rot + PI * float(k) / float(points)
		var r: float = r_out if k % 2 == 0 else r_in
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts


static func _blob_pts(cx: float, cy: float, rx: float, ry: float, seed: float, seg: int = 44) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in seg:
		var a: float = TAU * float(i) / float(seg)
		var w: float = 1.0 + 0.055 * sin(a * 3.0 + seed) + 0.035 * cos(a * 5.0 - seed * 1.7)
		pts.append(Vector2(cx + cos(a) * rx * w, cy + sin(a) * ry * w))
	return pts


# ---------------------------------------------------------------------------
# 纸张本体（正面网格 + 纯纸色背面 + 侧缘，四角与底边微翘）
# ---------------------------------------------------------------------------

static func _build_paper(bt: Batch) -> void:
	var nx: int = 32
	var ny: int = 40
	for ix in nx:
		var x0: float = lerpf(-HALF_W, HALF_W, float(ix) / float(nx))
		var x1: float = lerpf(-HALF_W, HALF_W, float(ix + 1) / float(nx))
		for iy in ny:
			var y0: float = lerpf(-HALF_H, HALF_H, float(iy) / float(ny))
			var y1: float = lerpf(-HALF_H, HALF_H, float(iy + 1) / float(ny))
			var a := Vector2(x0, y0)
			var c := Vector2(x1, y0)
			var d := Vector2(x1, y1)
			var e := Vector2(x0, y1)
			bt.quad(PAPER, _vp(a, 0.0), _vp(c, 0.0), _vp(d, 0.0), _vp(e, 0.0), _vn(a), _vn(c), _vn(d), _vn(e))
			# 背面法线朝 -Z，保持完全无图案。
			bt.quad(PAPER_BACK, _vp(a, -PAPER_T), _vp(c, -PAPER_T), _vp(d, -PAPER_T), _vp(e, -PAPER_T), -_vn(a), -_vn(c), -_vn(d), -_vn(e))
	# 四周边框侧壁，令卷曲纸边闭合不露缝。
	for ix in nx:
		var x0: float = lerpf(-HALF_W, HALF_W, float(ix) / float(nx))
		var x1: float = lerpf(-HALF_W, HALF_W, float(ix + 1) / float(nx))
		for sy: float in [-1.0, 1.0]:
			var yy: float = HALF_H * sy
			var a := Vector2(x0, yy)
			var c := Vector2(x1, yy)
			var nf := Vector3(0.0, sy, 0.0)
			bt.quad(PAPER_BACK, _vp(a, -PAPER_T), _vp(c, -PAPER_T), _vp(c, 0.0), _vp(a, 0.0), nf, nf, nf, nf)
	for iy in ny:
		var y0: float = lerpf(-HALF_H, HALF_H, float(iy) / float(ny))
		var y1: float = lerpf(-HALF_H, HALF_H, float(iy + 1) / float(ny))
		for sx: float in [-1.0, 1.0]:
			var xx: float = HALF_W * sx
			var a := Vector2(xx, y0)
			var c := Vector2(xx, y1)
			var nf := Vector3(sx, 0.0, 0.0)
			bt.quad(PAPER_BACK, _vp(a, -PAPER_T), _vp(c, -PAPER_T), _vp(c, 0.0), _vp(a, 0.0), nf, nf, nf, nf)


# ---------------------------------------------------------------------------
# 手绘色块、三角旗、星星、雪花与和纸胶带
# ---------------------------------------------------------------------------

static func _color_blocks(bt: Batch) -> void:
	# 鼓组背后的薄荷绿手绘底块，避开日期主视觉区。
	_poly(bt, PALE_MINT, _blob_pts(0.0, 0.138, 0.266, 0.106, 0.7), Vector2.ZERO, 0.0, 0.0005)
	# 两侧与底部点缀的朱红 / 薄荷小手绘色块。
	_poly(bt, RED, _blob_pts(-0.256, 0.232, 0.024, 0.017, 1.9), Vector2.ZERO, 0.28, 0.0005)
	_poly(bt, MINT, _blob_pts(0.256, 0.238, 0.024, 0.016, 3.1), Vector2.ZERO, -0.24, 0.0005)
	_poly(bt, RED, _blob_pts(-0.268, -0.025, 0.012, 0.026, 2.4), Vector2.ZERO, -0.18, 0.0006)
	_poly(bt, MINT, _blob_pts(0.268, -0.025, 0.012, 0.026, 4.2), Vector2.ZERO, 0.18, 0.0006)


static func _bunting(bt: Batch) -> void:
	# 两端正好伸进四角胶带下方，像被胶带贴住的挂旗绳。
	var p0 := Vector2(-0.256, 0.344)
	var pc := Vector2(0.0, 0.268)
	var p2 := Vector2(0.256, 0.344)
	var curve: PackedVector2Array = _qbez(p0, pc, p2, 36)
	_stroke(bt, COCOA, curve, Vector2.ZERO, 0.0, 0.0036, 0.0009)
	var ts: Array = [0.18, 0.34, 0.50, 0.66, 0.82]
	var cols: Array = [MINT, RED, MINT, RED, MINT]
	for k in ts.size():
		var t: float = float(ts[k])
		var u: float = 1.0 - t
		var pos: Vector2 = p0 * (u * u) + pc * (2.0 * u * t) + p2 * (t * t)
		var tang: Vector2 = ((pc - p0) * (2.0 * u) + (p2 - pc) * (2.0 * t)).normalized()
		var ang: float = tang.angle()
		# 飘动感的弧形三角旗：左右两边用二次曲线外鼓，旗尖略偏移。
		var flut: float = (-0.004 if k % 2 == 0 else 0.0045)
		var left_c: PackedVector2Array = _qbez(Vector2(-0.033, 0.0), Vector2(-0.021 + flut, -0.026), Vector2(flut, -0.049), 7)
		var right_c: PackedVector2Array = _qbez(Vector2(flut, -0.049), Vector2(0.022 + flut, -0.025), Vector2(0.033, 0.0), 7)
		var flag_poly: PackedVector2Array = _append_pts(left_c, right_c, true)
		_poly(bt, str(cols[k]), flag_poly, pos, ang, 0.0010 + float(k) * 0.00005)
		if k == 2 or k == 0 or k == 4:
			_poly(bt, CREAM_HI, _star_pts(0.0105, 0.0052, 5, PI * 0.5), _tp(Vector2(flut * 0.3, -0.021), pos, ang), 0.0, 0.0014)


static func _star_deco(bt: Batch, pos: Vector2, r: float, hex: String, rot: float = PI * 0.5) -> void:
	_poly(bt, hex, _star_pts(r, r * 0.48, 5, 0.0), pos, rot, 0.0012)


static func _sparkle4(bt: Batch, pos: Vector2, r: float, hex: String, off: float = 0.0013) -> void:
	_poly(bt, hex, _star_pts(r, r * 0.28, 4, 0.0), pos, PI * 0.5, off)


static func _snowflake(bt: Batch, center: Vector2, r: float, hex: String, rot: float = 0.0) -> void:
	var w: float = maxf(0.0022, r * 0.115)
	for k in 6:
		var a: float = rot + TAU * float(k) / 6.0
		var dir := Vector2(cos(a), sin(a))
		var side := Vector2(-dir.y, dir.x)
		var arm := PackedVector2Array([dir * r * 0.14, dir * r])
		_stroke(bt, hex, arm, center, 0.0, w, 0.0012)
		for sgn: float in [-1.0, 1.0]:
			var base: Vector2 = dir * r * 0.56
			var tip: Vector2 = dir * (r * 0.56 + r * 0.26) + side * (sgn * r * 0.23)
			_stroke(bt, hex, PackedVector2Array([base, tip]), center, 0.0, w * 0.82, 0.0012)
	_disc(bt, hex, center, r * 0.13, r * 0.13, 0.0, 0.0012, 10)


static func _tape_strip(bt: Batch, origin: Vector2, rot: float, base_hex: String, stripe_hex: String) -> void:
	var length: float = 0.10
	var width: float = 0.031
	var nu: int = 16
	var nv: int = 4
	# 顶面网格细分以贴合角部卷曲，短边带和纸胶带细锯齿裁口。
	for iu in nu:
		for iv in nv:
			var row_u: Array = []
			for k in 4:
				var iu_k: int = iu if k < 2 else iu + 1
				var iv_k: int = iv if k % 2 == 0 else iv + 1
				var u: float = lerpf(-length * 0.5, length * 0.5, float(iu_k) / float(nu))
				if iu_k == 0:
					u += 0.0014 if iv_k % 2 == 1 else -0.0008
				elif iu_k == nu:
					u += -0.0014 if iv_k % 2 == 1 else 0.0008
				var v: float = lerpf(-width * 0.5, width * 0.5, float(iv_k) / float(nv))
				row_u.append(Vector2(u, v))
			var a: Vector2 = _tp(row_u[0], origin, rot)
			var c: Vector2 = _tp(row_u[1], origin, rot)
			var d: Vector2 = _tp(row_u[2], origin, rot)
			var e: Vector2 = _tp(row_u[3], origin, rot)
			bt.quad(base_hex, _vp(a, TAPE_Z), _vp(c, TAPE_Z), _vp(d, TAPE_Z), _vp(e, TAPE_Z), _vn(a), _vn(c), _vn(d), _vn(e))
	# 两条浅色横纹（避开锯齿两端）。
	for su: float in [-0.024, 0.024]:
		for j in 8:
			var v0: float = lerpf(-width * 0.5, width * 0.5, float(j) / 8.0)
			var v1: float = lerpf(-width * 0.5, width * 0.5, float(j + 1) / 8.0)
			var q0: Vector2 = _tp(Vector2(su - 0.0024, v0), origin, rot)
			var q1: Vector2 = _tp(Vector2(su + 0.0024, v0), origin, rot)
			var q2: Vector2 = _tp(Vector2(su + 0.0024, v1), origin, rot)
			var q3: Vector2 = _tp(Vector2(su - 0.0024, v1), origin, rot)
			bt.quad(stripe_hex, _vp(q0, TAPE_Z + 0.0004), _vp(q1, TAPE_Z + 0.0004), _vp(q2, TAPE_Z + 0.0004), _vp(q3, TAPE_Z + 0.0004), _vn(q0), _vn(q1), _vn(q2), _vn(q3))


# ---------------------------------------------------------------------------
# 小鼓与鼓槌
# ---------------------------------------------------------------------------

static func _stick(bt: Batch, from_p: Vector2, to_p: Vector2, off: float, scale_w: float = 1.0) -> void:
	var d: Vector2 = to_p - from_p
	var ang: float = d.angle()
	# 木色外深内浅两道圆头描边 + 椭圆槌头，卡通而清晰；异色叠层保持 >= 0.0005 间距防深度闪烁。
	_stroke(bt, WOOD_DK, PackedVector2Array([from_p, to_p]), Vector2.ZERO, 0.0, 0.0122 * scale_w, off)
	_stroke(bt, WOOD, PackedVector2Array([from_p.lerp(to_p, 0.025), to_p.lerp(from_p, 0.03)]), Vector2.ZERO, 0.0, 0.0084 * scale_w, off + 0.0005)
	_disc(bt, WOOD_DK, to_p, 0.0074 * scale_w, 0.0059 * scale_w, ang, off + 0.0010, 14)
	_disc(bt, WOOD, to_p + Vector2(0.0, 0.0006), 0.0052 * scale_w, 0.0040 * scale_w, ang, off + 0.0015, 12)


static func _drum(bt: Batch, center: Vector2, rot: float, shell_hex: String, rim_hex: String) -> void:
	var top_cy: float = 0.042
	var bot_cy: float = -0.040
	var rx: float = 0.086
	var ry: float = 0.039
	# 剪影外轮廓（上下椭圆凸包）。
	var hull := PackedVector2Array()
	for i in 17:
		var a: float = PI - PI * float(i) / 16.0
		hull.append(Vector2(cos(a) * rx, top_cy + sin(a) * ry))
	for i in 17:
		var a: float = -PI * float(i) / 16.0
		hull.append(Vector2(cos(a) * rx, bot_cy + sin(a) * ry))
	# 投影与下鼓圈、鼓腔。
	_poly(bt, MINT_MID, hull, center + Vector2(0.006, -0.007), rot, 0.0008)
	_poly(bt, rim_hex, _ellipse_pts(0.0, bot_cy, rx + 0.004, ry + 0.002, 36), center, rot, 0.0010)
	_poly(bt, shell_hex, hull, center, rot, 0.0016)
	# 鼓腔两侧浅高光与竖向拉杆。
	for sx: float in [-0.058, -0.078, 0.058, 0.078]:
		_stroke(bt, CREAM_SHADE, PackedVector2Array([Vector2(sx, 0.028), Vector2(sx, -0.028)]), center, rot, 0.0040, 0.0021)
	# 手绘折线 Chevron 彩带。
	var zig := PackedVector2Array()
	for k in 11:
		var xx: float = lerpf(-0.080, 0.080, float(k) / 10.0)
		var yy: float = 0.012 if k % 2 == 1 else -0.010
		zig.append(Vector2(xx, yy))
	_stroke(bt, CREAM_HI, zig, center, rot, 0.0068, 0.0026)
	var zig2 := PackedVector2Array()
	for k in 11:
		var xx: float = lerpf(-0.078, 0.078, float(k) / 10.0)
		var yy: float = 0.000 if k % 2 == 1 else -0.022
		zig2.append(Vector2(xx, yy))
	_stroke(bt, rim_hex, zig2, center, rot, 0.0030, 0.0026)
	# 顶部鼓圈与奶白鼓面。
	_poly(bt, rim_hex, _ellipse_pts(0.0, top_cy, 0.094, 0.0445, 40), center, rot, 0.0031)
	_poly(bt, CREAM_HI, _ellipse_pts(0.0, top_cy, 0.083, 0.036, 40), center, rot, 0.0036)
	_stroke(bt, CREAM_SHADE, _ellipse_pts(0.0, top_cy, 0.072, 0.029, 36), center, rot, 0.0028, 0.0041, true)
	# 鼓圈金属小耳（奶油色圆点）。
	for la: float in [-0.45, -1.0, -2.14, -2.69]:
		var lp := Vector2(cos(la) * 0.0885, top_cy + sin(la) * 0.0402)
		_disc(bt, CREAM_HI, _tp(lp, center, rot), 0.0034, 0.0028, rot, 0.0046, 10)
	# 鼓面左侧柔光小弧。
	var gloss: PackedVector2Array = _qbez(Vector2(-0.052, top_cy + 0.012), Vector2(-0.032, top_cy + 0.027), Vector2(-0.008, top_cy + 0.029), 8)
	_stroke(bt, CREAM_SHADE, gloss, center, rot, 0.0032, 0.0041)


# ---------------------------------------------------------------------------
# 大号矢量日期 12 / 25（圆头粗描边 + 薄荷错位投影，绝不使用字体或字母）
# ---------------------------------------------------------------------------

static func _glyph_strokes(ch: String) -> Array:
	# 返回若干条折线（局部坐标以 gw、gh 归一前的绝对比例给出）。
	if ch == "1":
		var flag := PackedVector2Array([Vector2(-0.26, 0.27), Vector2(0.06, 0.50), Vector2(0.06, -0.50)])
		var foot := PackedVector2Array([Vector2(-0.24, -0.50), Vector2(0.34, -0.50)])
		return [flag, foot]
	if ch == "2":
		var top: PackedVector2Array = _bez(Vector2(-0.35, 0.25), Vector2(-0.40, 0.55), Vector2(0.40, 0.56), Vector2(0.38, 0.21), 16)
		var sweep: PackedVector2Array = _bez(Vector2(0.38, 0.21), Vector2(0.35, -0.08), Vector2(-0.20, -0.24), Vector2(-0.36, -0.50), 16)
		var all: PackedVector2Array = _append_pts(top, sweep, true)
		all.append(Vector2(0.40, -0.50))
		return [all]
	if ch == "5":
		var bar: PackedVector2Array = PackedVector2Array([Vector2(0.37, 0.50), Vector2(-0.33, 0.50), Vector2(-0.37, 0.08)])
		var bowl_a: PackedVector2Array = _bez(Vector2(-0.37, 0.08), Vector2(-0.10, 0.22), Vector2(0.40, 0.14), Vector2(0.39, -0.14), 14)
		var bowl_b: PackedVector2Array = _bez(Vector2(0.39, -0.14), Vector2(0.38, -0.50), Vector2(-0.14, -0.56), Vector2(-0.37, -0.38), 14)
		var b_all: PackedVector2Array = _append_pts(bowl_a, bowl_b, true)
		var out: Array = [bar, b_all]
		return out
	return []


static func _draw_glyph(bt: Batch, ch: String, center: Vector2, gw: float, gh: float, stroke_w: float, hex: String, off: float) -> void:
	var lines: Array = _glyph_strokes(ch)
	for l in lines:
		var src: PackedVector2Array = l
		var scaled := PackedVector2Array()
		for p in src:
			scaled.append(Vector2(p.x * gw, p.y * gh))
		_stroke(bt, hex, scaled, center, 0.0, stroke_w, off)


static func _date_band(bt: Batch) -> void:
	var cy: float = -0.082
	var gw: float = 0.088
	var gh: float = 0.156
	var sw: float = 0.0235
	# (字符, x 中心)；斜杠单独画，位置严格对应 12 / 25。
	var items: Array = [["1", -0.205], ["2", -0.095], ["2", 0.095], ["5", 0.205]]
	for it in items:
		var ch: String = str(it[0])
		var cx: float = float(it[1])
		_draw_glyph(bt, ch, Vector2(cx + 0.0048, cy - 0.0052), gw, gh, sw, MINT, 0.0013)
	for it2 in items:
		_draw_glyph(bt, str(it2[0]), Vector2(float(it2[1]), cy), gw, gh, sw, RED, 0.0021)
	# 中间斜杠：深薄荷绿，圆头粗线，清爽隔开两组数字。
	var slash := PackedVector2Array([Vector2(-0.022, cy - 0.087), Vector2(0.022, cy + 0.087)])
	_stroke(bt, CREAM_HI, slash, Vector2.ZERO, 0.0, 0.0275, 0.0016)
	_stroke(bt, MINT_DEEP, slash, Vector2.ZERO, 0.0, 0.0185, 0.0022)
	# 日期下方手绘双波浪底线与两侧小星芒。
	var line1 := PackedVector2Array()
	var line2 := PackedVector2Array()
	for i in 25:
		var t: float = float(i) / 24.0
		line1.append(Vector2(lerpf(-0.235, 0.235, t), -0.200 + 0.0018 * sin(t * 15.0)))
		line2.append(Vector2(lerpf(-0.175, 0.175, t), -0.213 + 0.0014 * sin(t * 12.0 + 1.0)))
	_stroke(bt, MINT, line1, Vector2.ZERO, 0.0, 0.0082, 0.0012)
	_stroke(bt, RED, line2, Vector2.ZERO, 0.0, 0.0044, 0.0012)
	_sparkle4(bt, Vector2(-0.270, cy), 0.014, RED)
	_sparkle4(bt, Vector2(0.270, cy), 0.014, MINT_DEEP)


static func _bottom_badge(bt: Batch) -> void:
	var c := Vector2(0.0, -0.292)
	# 朱红 12 瓣花形徽章 + 奶白内圆 + 交叉鼓槌。
	var scallop := PackedVector2Array()
	for i in 72:
		var a: float = TAU * float(i) / 72.0
		var r: float = 0.058 + 0.006 * cos(a * 12.0)
		scallop.append(Vector2(cos(a), sin(a)) * r)
	_poly(bt, RED, scallop, c, 0.0, 0.0012)
	_disc(bt, CREAM_HI, c, 0.048, 0.048, 0.0, 0.0016, 36)
	_stick(bt, c + Vector2(-0.033, -0.029), c + Vector2(0.033, 0.029), 0.0020, 0.72)
	_stick(bt, c + Vector2(0.033, -0.029), c + Vector2(-0.033, 0.029), 0.0038, 0.72)
	# 两侧雪花与小星点。
	_snowflake(bt, Vector2(-0.126, -0.292), 0.027, MINT_DEEP, 0.1)
	_snowflake(bt, Vector2(0.126, -0.292), 0.027, MINT, 0.35)
	_star_deco(bt, Vector2(-0.186, -0.248), 0.012, RED, PI * 0.45)
	_star_deco(bt, Vector2(0.186, -0.248), 0.012, MINT, PI * 0.55)
	_disc(bt, RED, Vector2(-0.178, -0.338), 0.0042, 0.0042, 0.0, 0.0012, 10)
	_disc(bt, MINT_DEEP, Vector2(0.178, -0.338), 0.0042, 0.0042, 0.0, 0.0012, 10)


# ---------------------------------------------------------------------------
# 总装
# ---------------------------------------------------------------------------

static func _compose(bt: Batch) -> void:
	_build_paper(bt)
	_color_blocks(bt)
	_bunting(bt)

	# 两面小鼓：左朱红配深红圈，右薄荷配深薄荷圈，略向外倾。
	_drum(bt, Vector2(-0.118, 0.128), 0.13, RED, RED_DEEP)
	_drum(bt, Vector2(0.118, 0.128), -0.13, MINT, MINT_DEEP)

	# 上方交叉落下的两支鼓槌，槌尖落在鼓面上。
	_stick(bt, Vector2(-0.226, 0.256), Vector2(-0.120, 0.172), 0.0052)
	_stick(bt, Vector2(0.226, 0.256), Vector2(0.120, 0.172), 0.0052)
	# 敲击处的动感星芒与小短线。
	_sparkle4(bt, Vector2(-0.182, 0.198), 0.0135, RED, 0.0074)
	_sparkle4(bt, Vector2(0.182, 0.198), 0.0135, MINT_DEEP, 0.0074)
	_stroke(bt, RED, PackedVector2Array([Vector2(-0.208, 0.190), Vector2(-0.222, 0.176)]), Vector2.ZERO, 0.0, 0.0032, 0.0013)
	_stroke(bt, MINT_DEEP, PackedVector2Array([Vector2(0.208, 0.190), Vector2(0.222, 0.176)]), Vector2.ZERO, 0.0, 0.0032, 0.0013)

	# 环绕装饰：星星与雪花，克制留白不抢日期。
	_star_deco(bt, Vector2(-0.264, 0.072), 0.014, RED, PI * 0.52)
	_star_deco(bt, Vector2(0.264, 0.072), 0.014, MINT_DEEP, PI * 0.48)
	_snowflake(bt, Vector2(-0.256, 0.176), 0.017, MINT_DEEP, 0.2)
	_snowflake(bt, Vector2(0.256, 0.176), 0.017, MINT, 0.5)
	_star_deco(bt, Vector2(-0.090, 0.262), 0.009, RED, PI * 0.4)
	_star_deco(bt, Vector2(0.090, 0.262), 0.009, MINT_DEEP, PI * 0.6)

	_date_band(bt)
	_bottom_badge(bt)

	# 四角短和纸胶带（略不平行手工感，压住彩旗绳两端）。
	_tape_strip(bt, Vector2(-0.248, 0.340), 0.72, TAPE_MINT, TAPE_MINT_HI)
	_tape_strip(bt, Vector2(0.248, 0.340), -0.69, TAPE_PEACH, TAPE_PEACH_HI)
	_tape_strip(bt, Vector2(-0.248, -0.340), -0.71, TAPE_PEACH, TAPE_PEACH_HI)
	_tape_strip(bt, Vector2(0.248, -0.340), 0.70, TAPE_MINT, TAPE_MINT_HI)


static func build(p, root: Node3D) -> void:
	if _baked.is_empty():
		var bt := Batch.new()
		_compose(bt)
		_baked = bt.meshes()
	for k in _baked.keys():
		var hex: String = str(k)
		var m: Mesh = _baked[k]
		var mi: MeshInstance3D = p.kit.mesh_at(root, m, Vector3.ZERO, Vector3.ONE, hex)
		mi.name = "Flyer_" + hex
