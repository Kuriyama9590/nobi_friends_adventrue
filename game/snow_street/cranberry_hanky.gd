extends RefCounted
## 圣诞小屋《等我敲完呀》Bobo 替 Nobi 擦苹果糖的棉纱手帕。
## 用法：CranberryHanky.build(root)，不修改 root 变换；局部 XY 为正面、+Z 朝镜头，原点 (0,0,0) 为 Bobo 豆豆手捏住的下半部。
## 卷折朝上，最上方留给擦拭的奶白软布尖中心约 (0, .094)，背面约 z=-.02；整体 x∈[-.075,.075]、y∈[-.08,.10]、z∈[-.021,.026]。
## 奶白棉纱（经纬纱色微差、捏褶阴影与少量松散纤维）、细红棋盘格滚边（顶部擦拭尖留口）、左上角针脚绣两颗红莓与绿叶。
## 自包含烘光顶点色 + ArrayMesh，静态缓存，仅 1 个 MeshInstance3D，关闭投影避免挡脸或把阴影投到 Nobi 脸上；无文字、无外部依赖。

const NU := 56
const NV := 68
const PINCH_V := 0.36
const EMB_U := -0.50
const EMB_V := 0.70

static var _mesh: ArrayMesh = null
static var _mat: StandardMaterial3D = null


class Batch extends RefCounted:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		var cr := (b - a).cross(c - a)
		if cr.length_squared() < 1e-20:
			return
		# 与项目既有烘光小道具一致：cull_back 下正面绕序满足 (b-a)×(c-a)·normal < 0
		if cr.dot(na + nb + nc) > 0.0:
			var tb := b
			b = c
			c = tb
			var tn := nb
			nb = nc
			nc = tn
			var tc := cb
			cb = cc
			cc = tc
		vs.append(a)
		vs.append(b)
		vs.append(c)
		ns.append(na)
		ns.append(nb)
		ns.append(nc)
		cs.append(ca)
		cs.append(cb)
		cs.append(cc)

	func quad4(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
		tri(a, b, c, na, nb, nc, ca, cb, cc)
		tri(a, c, d, na, nc, nd, ca, cc, cd)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
		quad4(a, b, c, d, n, n, n, n, col, col, col, col)


static func build(root: Node3D) -> void:
	if root == null or root.get_node_or_null("CranberryHanky") != null:
		return
	if _mesh == null:
		_mesh = _build_mesh()
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.cull_mode = BaseMaterial3D.CULL_BACK
	var mi := MeshInstance3D.new()
	mi.name = "CranberryHanky"
	mi.mesh = _mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3.ZERO
	root.add_child(mi)


static func _hash(n: float) -> float:
	return fposmod(sin(n * 12.9898 + 4.1414) * 43758.5453, 1.0)


static func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# 手捏处收拢，向上扇形展开成约 .15m 宽，下角微宽并自然垂下
static func _half_w(v: float) -> float:
	if v < PINCH_V:
		return 0.030 + 0.0315 * pow((PINCH_V - v) / PINCH_V, 0.85)
	return 0.030 + 0.0435 * pow((v - PINCH_V) / (1.0 - PINCH_V), 0.78)


# 中面位置：捏点在原点附近，底部两角垂至 y≈-.079，顶缘向前卷折，顶端奶白软布尖微翘
static func _mid(u: float, v: float) -> Vector3:
	var hw := _half_w(v)
	var x := u * hw + 0.0015 * sin(v * PI) * (1.0 - u * u)
	var y := 0.0
	if v < PINCH_V:
		y = -0.0650 * pow((PINCH_V - v) / PINCH_V, 1.12)
	else:
		y = 0.0923 * pow((v - PINCH_V) / (1.0 - PINCH_V), 0.86)
	y -= 0.0135 * u * u * pow(maxf(0.0, (PINCH_V - v) / PINCH_V), 1.2)
	y -= 0.0072 * u * u * _smooth(0.55, 1.0, v)
	var rf := maxf(0.0, (v - 0.86) / 0.14)
	var roll := sin(rf * PI * 0.92)
	y += 0.0022 * roll
	var tab := exp(-pow(u / 0.20, 2.0)) * _smooth(0.90, 1.0, v)
	y += 0.0042 * tab

	var z := -0.011 + 0.021 * v + 0.005 * sin(v * PI) - 0.0035 * u * u * (0.4 + 0.6 * v)
	var amp := 0.0042 + 0.0036 * absf(v - PINCH_V) / 0.64
	var ph := u * 6.4 + 1.6 * v + 0.25 * sin(v * 5.0)
	z += amp * sin(ph)
	z += 0.0045 * roll + 0.0015 * tab + 0.0022 * u * (v - 0.3)
	return Vector3(x, y, z)


static func _nrm(u: float, v: float) -> Vector3:
	var e := 0.0006
	var du := _mid(minf(1.0, u + e), v) - _mid(maxf(-1.0, u - e), v)
	var dv := _mid(u, minf(1.0, v + e)) - _mid(u, maxf(0.0, v - e))
	var n := du.cross(dv)
	if n.length_squared() < 1e-16:
		return Vector3.BACK
	n = n.normalized()
	if n.z < 0.0:
		n = -n
	return n


static func _half_t(v: float) -> float:
	return 0.0014 + 0.0007 * sin(maxf(0.0, (v - 0.86) / 0.14) * PI)


# 正面布面上的点，lift 为沿正面法线再抬起的米数
static func _sp(u: float, v: float, lift: float = 0.0) -> Vector3:
	var n := _nrm(u, v)
	return _mid(u, v) + n * (_half_t(v) + lift)


static func _cloth_col(u: float, v: float, n: Vector3, back: bool) -> Color:
	var col := Color("f7efe0")
	# 顶部擦拭用的一点奶白软布，不压红边，颜色更纯更柔
	var wipe := exp(-pow(u / 0.20, 2.0)) * _smooth(0.86, 0.97, v)
	col = col.lerp(Color("fffbf3"), wipe)

	# 棉纱经纬与竹节纱微差（约 2.6mm 纱距，近看有织物颗粒而不抢 0.01m 造型）
	var x_m := u * _half_w(v) * 2.0
	var y_m := v * 0.165
	var warp := sin(x_m * TAU / 0.0026)
	var weft := sin(y_m * TAU / 0.0026)
	var slub := pow(maxf(0.0, sin(y_m * TAU / 0.013 + u * 2.0)), 8.0)
	var weave := 1.0 + 0.016 * warp * weft + 0.012 * slub

	# 柔和烘光：左上暖主光包裹 + 捏褶谷地与手捏处轻度 AO
	var ldir := Vector3(-0.42, 0.62, 0.66).normalized()
	var wrap := clampf((n.dot(ldir) + 0.38) / 1.38, 0.0, 1.0)
	var amp := 0.0042 + 0.0036 * absf(v - PINCH_V) / 0.64
	var ph := u * 6.4 + 1.6 * v + 0.25 * sin(v * 5.0)
	var valley := 0.5 - 0.5 * sin(ph) * clampf(amp / 0.0078, 0.0, 1.0)
	var pinch_ao := exp(-pow((v - PINCH_V) / 0.075, 2.0)) * (0.5 + 0.5 * cos(u * 6.4)) * 0.12
	var ao := 1.0 - 0.10 * valley - pinch_ao
	var shade := (0.76 + 0.30 * wrap) * ao * weave
	if back:
		shade *= 0.93
		col = col.lerp(Color("efe5d4"), 0.35)
	return Color(minf(1.0, col.r * shade), minf(1.0, col.g * shade), minf(1.0, col.b * shade), 1.0)


static func _build_mesh() -> ArrayMesh:
	var b := Batch.new()
	_emit_cloth(b)
	_emit_borders(b)
	_emit_embroidery(b)
	_emit_fibers(b)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = b.vs
	arrays[Mesh.ARRAY_NORMAL] = b.ns
	arrays[Mesh.ARRAY_COLOR] = b.cs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


# ---------------------------------------------------------------------------
# 柔软有厚度的双层布身与包边侧面
# ---------------------------------------------------------------------------

static func _emit_cloth(b: Batch) -> void:
	var fp := []
	var bp := []
	var fn := []
	var bn := []
	var fc := []
	var bc := []
	for j in range(NV + 1):
		var v := float(j) / float(NV)
		for i in range(NU + 1):
			var u := -1.0 + 2.0 * float(i) / float(NU)
			var n := _nrm(u, v)
			var ht := _half_t(v)
			var m := _mid(u, v)
			fp.append(m + n * ht)
			bp.append(m - n * ht)
			fn.append(n)
			bn.append(-n)
			fc.append(_cloth_col(u, v, n, false))
			bc.append(_cloth_col(u, v, -n, true))

	for j in range(NV):
		for i in range(NU):
			var a := j * (NU + 1) + i
			var c := a + 1
			var d := a + (NU + 1)
			var e := d + 1
			b.quad4(fp[a], fp[c], fp[e], fp[d], fn[a], fn[c], fn[e], fn[d], fc[a], fc[c], fc[e], fc[d])
			b.quad4(bp[a], bp[d], bp[e], bp[c], bn[a], bn[d], bn[e], bn[c], bc[a], bc[d], bc[e], bc[c])

	var red := Color("c8323d")
	var cream := Color("f4ecdc")
	# 四圈侧面厚度条：滚边段露细红线，顶端留口处露奶白布边
	for i in range(NU):
		var u0 := -1.0 + 2.0 * float(i) / float(NU)
		var u1 := -1.0 + 2.0 * float(i + 1) / float(NU)
		var bc_col: Color = cream if absf((u0 + u1) * 0.5) < 0.25 else red
		var n0 := Vector3(0.0, -1.0, 0.0)
		b.quad4(fp[i], bp[i], bp[i + 1], fp[i + 1], n0, n0, n0, n0, bc_col, bc_col, bc_col, bc_col)
		var top_a := NV * (NU + 1) + i
		b.quad4(fp[top_a], fp[top_a + 1], bp[top_a + 1], bp[top_a], Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, bc_col, bc_col, bc_col, bc_col)
	for j in range(NV):
		var l0 := j * (NU + 1)
		var l1 := (j + 1) * (NU + 1)
		var nl := Vector3.LEFT
		b.quad4(fp[l0], fp[l1], bp[l1], bp[l0], nl, nl, nl, nl, red, red, red, red)
		var r0 := l0 + NU
		var r1 := l1 + NU
		var nr := Vector3.RIGHT
		b.quad4(fp[r0], bp[r0], bp[r1], fp[r1], nr, nr, nr, nr, red, red, red, red)


# ---------------------------------------------------------------------------
# 细红棋盘格滚边：约 3.8mm 方格，深红/浅粉/奶白三色织格，外圈细圆滚绳收口
# ---------------------------------------------------------------------------

# mode: 0 左边, 1 右边, 2 底边, 3 顶左段, 4 顶右段
static func _edge_uv(mode: int, t: float) -> Vector2:
	match mode:
		0:
			return Vector2(-1.0, t)
		1:
			return Vector2(1.0, t)
		2:
			return Vector2(t, 0.0)
		_:
			return Vector2(t, 1.0)


static func _inset_uv(mode: int, t: float, inset: float) -> Vector2:
	var e := _edge_uv(mode, t)
	var pe := _mid(e.x, e.y)
	var steps := 32
	for k in range(1, steps + 1):
		var s := float(k) / float(steps)
		var u := e.x
		var v := e.y
		if mode == 0 or mode == 1:
			u = e.x * (1.0 - s)
		else:
			v = e.y + (0.5 - e.y) * s
		var p := _mid(u, v)
		if Vector2(p.x - pe.x, p.y - pe.y).length() >= inset:
			return Vector2(u, v)
	return Vector2(e.x * 0.9, lerpf(e.y, 0.5, 0.1))


static func _gingham_col(row: int, idx: int, shift: int) -> Color:
	var odd := ((idx + shift) % 2 + 2) % 2 == 1
	if row == 1 and odd:
		return Color("c9323d")
	if row == 1 or odd:
		return Color("e59095")
	return Color("fbf4e8")


static func _emit_one_band(b: Batch, mode: int, t0: float, t1: float, shift: int) -> void:
	var samples := 90
	var ts := []
	var us := []
	var vs := []
	var dist := []
	ts.append(t0)
	var c0 := _inset_uv(mode, t0, 0.0048)
	us.append(c0.x)
	vs.append(c0.y)
	dist.append(0.0)
	var total := 0.0
	var prev := _sp(c0.x, c0.y, 0.0)
	for k in range(1, samples + 1):
		var t := lerpf(t0, t1, float(k) / float(samples))
		var c := _inset_uv(mode, t, 0.0048)
		var p := _sp(c.x, c.y, 0.0)
		total += p.distance_to(prev)
		prev = p
		ts.append(t)
		us.append(c.x)
		vs.append(c.y)
		dist.append(total)

	var m := maxi(2, int(round(total / 0.0038)))
	var cursor := 0
	for j in range(m):
		var s0 := total * float(j) / float(m)
		var s1 := total * float(j + 1) / float(m)
		while cursor < samples - 1 and dist[cursor + 1] < s0:
			cursor += 1
		var t_a := _arc_param(ts, dist, cursor, s0)
		var t_b := _arc_param(ts, dist, cursor, s1)
		# 每格细分 2 段以贴合布面弯褶
		for sub in range(2):
			var ta := lerpf(t_a, t_b, float(sub) * 0.5)
			var tb := lerpf(t_a, t_b, float(sub + 1) * 0.5)
			var oa := _inset_uv(mode, ta, 0.0013)
			var ob := _inset_uv(mode, tb, 0.0013)
			var ma := _inset_uv(mode, ta, 0.0048)
			var mb := _inset_uv(mode, tb, 0.0048)
			var ia := _inset_uv(mode, ta, 0.0084)
			var ib := _inset_uv(mode, tb, 0.0084)
			var lift := 0.00048
			var c_out := _gingham_col(0, j, shift)
			var c_in := _gingham_col(1, j, shift)
			b.quad(_sp(oa.x, oa.y, lift), _sp(ob.x, ob.y, lift), _sp(mb.x, mb.y, lift), _sp(ma.x, ma.y, lift), _nrm(ma.x, ma.y), c_out)
			b.quad(_sp(ma.x, ma.y, lift), _sp(mb.x, mb.y, lift), _sp(ib.x, ib.y, lift), _sp(ia.x, ia.y, lift), _nrm(ma.x, ma.y), c_in)


static func _arc_param(ts: Array, dist: Array, start_idx: int, s: float) -> float:
	var i := start_idx
	while i < ts.size() - 1 and dist[i + 1] < s:
		i += 1
	var span: float = maxf(1e-6, dist[i + 1] - dist[i])
	var f := clampf((s - dist[i]) / span, 0.0, 1.0)
	return lerpf(ts[i], ts[i + 1], f)


static func _cord(b: Batch, uv_pts: Array, radius: float) -> void:
	var nseg := uv_pts.size()
	if nseg < 2:
		return
	var rings := []
	var norms := []
	for i in range(nseg):
		var uv: Vector2 = uv_pts[i]
		var p := _sp(uv.x, uv.y, 0.00015)
		var prev_uv: Vector2 = uv_pts[maxi(0, i - 1)]
		var next_uv: Vector2 = uv_pts[mini(nseg - 1, i + 1)]
		var pn := _sp(next_uv.x, next_uv.y, 0.00015) - _sp(prev_uv.x, prev_uv.y, 0.00015)
		var tang := pn.normalized() if pn.length_squared() > 1e-12 else Vector3.UP
		var b1 := tang.cross(Vector3.BACK)
		if b1.length_squared() < 1e-8:
			b1 = tang.cross(Vector3.UP)
		b1 = b1.normalized()
		var b2 := tang.cross(b1).normalized()
		var ring := []
		var nrms := []
		for k in range(6):
			var ang := TAU * float(k) / 6.0
			var dir := b1 * cos(ang) + b2 * sin(ang)
			ring.append(p + dir * radius)
			nrms.append(dir)
		rings.append(ring)
		norms.append(nrms)

	var ldir := Vector3(-0.42, 0.62, 0.66).normalized()
	var base := Color("c42f3b")
	for i in range(nseg - 1):
		for k in range(6):
			var k1 := (k + 1) % 6
			var na: Vector3 = norms[i][k]
			var nb: Vector3 = norms[i][k1]
			var nc: Vector3 = norms[i + 1][k1]
			var nd: Vector3 = norms[i + 1][k]
			var sa := 0.84 + 0.24 * clampf(na.dot(ldir) * 0.5 + 0.5, 0.0, 1.0)
			var sb := 0.84 + 0.24 * clampf(nb.dot(ldir) * 0.5 + 0.5, 0.0, 1.0)
			var sc := 0.84 + 0.24 * clampf(nc.dot(ldir) * 0.5 + 0.5, 0.0, 1.0)
			var sd := 0.84 + 0.24 * clampf(nd.dot(ldir) * 0.5 + 0.5, 0.0, 1.0)
			b.quad4(rings[i][k], rings[i][k1], rings[i + 1][k1], rings[i + 1][k], na, nb, nc, nd, _mul_col(base, sa), _mul_col(base, sb), _mul_col(base, sc), _mul_col(base, sd))


static func _mul_col(c: Color, s: float) -> Color:
	return Color(minf(1.0, c.r * s), minf(1.0, c.g * s), minf(1.0, c.b * s), 1.0)


static func _emit_borders(b: Batch) -> void:
	# 侧边避开底边与顶边内条带，四角由连续红滚绳收口，避免共面叠格闪烁
	_emit_one_band(b, 0, 0.052, 0.940, 0)
	_emit_one_band(b, 1, 0.052, 0.940, 1)
	_emit_one_band(b, 2, -0.86, 0.86, 0)
	# 顶部左右两段红格滚边，中央 |u|<.25（约 x∈[-.018,.018]）留给奶白擦拭软布尖
	_emit_one_band(b, 3, -0.87, -0.25, 0)
	_emit_one_band(b, 4, 0.25, 0.87, 1)

	var path := []
	# 顶左内端 → 左外缘 → 左下角 → 底边 → 右下角 → 右外缘 → 顶右内端，连续滚绳遮住接缝
	for k in range(13):
		var u := lerpf(-0.25, -0.985, float(k) / 12.0)
		path.append(_inset_uv(3, u, 0.0014))
	for k in range(41):
		var v := lerpf(0.988, 0.010, float(k) / 40.0)
		path.append(_inset_uv(0, v, 0.0014))
	for k in range(37):
		var u := lerpf(-0.985, 0.985, float(k) / 36.0)
		path.append(_inset_uv(2, u, 0.0014))
	for k in range(41):
		var v := lerpf(0.010, 0.988, float(k) / 40.0)
		path.append(_inset_uv(1, v, 0.0014))
	for k in range(13):
		var u := lerpf(0.985, 0.25, float(k) / 12.0)
		path.append(_inset_uv(4, u, 0.0014))
	_cord(b, path, 0.0010)

	# 擦拭软布尖的柔软卷唇：两道极浅的奶白棉纱弧线，把视线收向 y≈.094 的擦拭点
	var lip1 := []
	var lip2 := []
	for k in range(21):
		var f := float(k) / 20.0
		lip1.append(Vector2(lerpf(-0.22, 0.22, f), 0.962 + 0.018 * sin(f * PI)))
		lip2.append(Vector2(lerpf(-0.17, 0.17, f), 0.918 + 0.024 * sin(f * PI)))
	_tube_line(b, lip1, 0.00055, 0.00045, Color("fffaf0"))
	_tube_line(b, lip2, 0.00055, 0.00040, Color("f3eadb"))


static func _tube_line(b: Batch, uv_pts: Array, lift: float, radius: float, col: Color) -> void:
	var rings := []
	for i in range(uv_pts.size()):
		var uv: Vector2 = uv_pts[i]
		var p := _sp(uv.x, uv.y, lift)
		var pa: Vector2 = uv_pts[maxi(0, i - 1)]
		var pb: Vector2 = uv_pts[mini(uv_pts.size() - 1, i + 1)]
		var tang := (_sp(pb.x, pb.y, lift) - _sp(pa.x, pa.y, lift)).normalized()
		var b1 := tang.cross(_nrm(uv.x, uv.y)).normalized()
		var b2 := _nrm(uv.x, uv.y)
		var ring := []
		for k in range(5):
			var a := TAU * float(k) / 5.0
			ring.append(p + (b1 * cos(a) + b2 * sin(a)) * radius)
		rings.append(ring)
	for i in range(rings.size() - 1):
		for k in range(5):
			var k1 := (k + 1) % 5
			var n := _nrm(uv_pts[i].x, uv_pts[i].y)
			b.quad(rings[i][k], rings[i][k1], rings[i + 1][k1], rings[i + 1][k], n, col)


# ---------------------------------------------------------------------------
# 角落刺绣：两颗红莓 + 绿叶，用真实方向的短针脚（缎面绣 + 轮廓绣 + 种子小结）铺在曲面上
# ---------------------------------------------------------------------------

static var _emb_lu := 0.0
static var _emb_lv := 0.0


static func _motif_uv(dx: float, dy: float) -> Vector2:
	# 锚点处每单位参数的物理长度，保证毫米尺寸在弯曲布面上不失真
	if _emb_lu == 0.0:
		_emb_lu = (_mid(EMB_U + 0.02, EMB_V) - _mid(EMB_U - 0.02, EMB_V)).length() / 0.04
		_emb_lv = (_mid(EMB_U, EMB_V + 0.02) - _mid(EMB_U, EMB_V - 0.02)).length() / 0.04
	return Vector2(EMB_U + dx / _emb_lu, EMB_V + dy / _emb_lv)


static func _msp(dx: float, dy: float, lift: float) -> Vector3:
	var uv := _motif_uv(dx, dy)
	return _sp(uv.x, uv.y, lift)


static func _mn(dx: float, dy: float) -> Vector3:
	var uv := _motif_uv(dx, dy)
	return _nrm(uv.x, uv.y)


static func _stitch(b: Batch, p0: Vector2, p1: Vector2, w: float, col: Color, lift: float) -> void:
	var d := p1 - p0
	if d.length_squared() < 1e-10:
		return
	var perp := Vector2(-d.y, d.x).normalized() * (w * 0.5)
	var pm := (p0 + p1) * 0.5
	var hi := col.lightened(0.10)
	b.quad(_msp(p0.x + perp.x, p0.y + perp.y, lift), _msp(pm.x + perp.x, pm.y + perp.y, lift), _msp(pm.x - perp.x, pm.y - perp.y, lift), _msp(p0.x - perp.x, p0.y - perp.y, lift), _mn(pm.x, pm.y), col)
	b.quad(_msp(pm.x + perp.x, pm.y + perp.y, lift), _msp(p1.x + perp.x, p1.y + perp.y, lift), _msp(p1.x - perp.x, p1.y - perp.y, lift), _msp(pm.x - perp.x, pm.y - perp.y, lift), _mn(pm.x, pm.y), hi)


static func _leaf(b: Batch, base_p: Vector2, angle: float, length: float, width: float) -> void:
	var dir := Vector2(cos(angle), sin(angle))
	var side := Vector2(-dir.y, dir.x)
	# 叶片底色薄垫，避免针脚缝隙漏出布色
	for k in range(8):
		var t0 := float(k) / 8.0
		var t1 := float(k + 1) / 8.0
		var w0 := sin(t0 * PI) * width * 0.46
		var w1 := sin(t1 * PI) * width * 0.46
		var c0 := base_p + dir * (length * t0)
		var c1 := base_p + dir * (length * t1)
		var n := _mn(c0.x, c0.y)
		b.quad(_msp(c0.x + side.x * w0, c0.y + side.y * w0, 0.00050), _msp(c1.x + side.x * w1, c1.y + side.y * w1, 0.00050), _msp(c1.x - side.x * w1, c1.y - side.y * w1, 0.00050), _msp(c0.x - side.x * w0, c0.y - side.y * w0, 0.00050), n, Color("3d7739"))
	# 两侧斜向缎面绣针脚 + 浅色叶脉
	for k in range(1, 9):
		var t := float(k) / 10.0
		var hw := sin(t * PI) * width * 0.48
		var c := base_p + dir * (length * t)
		var tip_off := dir * (width * 0.16)
		var col_l := Color("67a652").lerp(Color("82ba64"), _hash(float(k) * 3.7) * 0.6)
		var col_r := Color("4f8c43").lerp(Color("67a652"), _hash(float(k) * 5.3) * 0.6)
		_stitch(b, c, c + side * hw + tip_off, 0.00135, col_l, 0.00078)
		_stitch(b, c, c - side * hw + tip_off, 0.00135, col_r, 0.00078)
	for k in range(4):
		var t0 := 0.08 + float(k) * 0.21
		var t1 := t0 + 0.16
		_stitch(b, base_p + dir * (length * t0), base_p + dir * (length * t1), 0.00075, Color("c4dfa8"), 0.00105)


static func _berry(b: Batch, center: Vector2, r: float, salt: float) -> void:
	# 深红底衬
	var seg := 20
	for k in range(seg):
		var a0 := TAU * float(k) / float(seg)
		var a1 := TAU * float(k + 1) / float(seg)
		var p0 := center + Vector2(cos(a0), sin(a0)) * r
		var p1 := center + Vector2(cos(a1), sin(a1)) * r
		b.tri(_msp(center.x, center.y, 0.0010), _msp(p0.x, p0.y, 0.0010), _msp(p1.x, p1.y, 0.0010), _mn(center.x, center.y), _mn(p0.x, p0.y), _mn(p1.x, p1.y), Color("9b1b27"), Color("9b1b27"), Color("9b1b27"))
	# 横向缎面绣排线，左上受光更鲜亮
	var rows := 13
	for j in range(rows):
		var yy := (-0.88 + 1.76 * float(j) / float(rows - 1)) * r
		var chord := sqrt(maxf(0.0, r * r - yy * yy)) * 0.93
		if chord < 0.0005:
			continue
		var base := Color("c91f30").lerp(Color("e23342"), clampf(0.5 - yy / (2.0 * r) + (_hash(salt + float(j)) - 0.5) * 0.25, 0.0, 1.0))
		_stitch(b, center + Vector2(-chord, yy), center + Vector2(chord, yy), r * 0.205, base, 0.00118 + 0.0002 * float(j % 2))
	# 轮廓绣一圈酒红短针
	for k in range(20):
		var a0 := TAU * float(k) / 20.0
		var a1 := a0 + TAU / 24.0
		var p0 := center + Vector2(cos(a0), sin(a0)) * r * 0.96
		var p1 := center + Vector2(cos(a1), sin(a1)) * r * 0.96
		_stitch(b, p0, p1, 0.00095, Color("8d1522"), 0.00138)
	# 六颗浅浅的种子小结，呼应红莓而非苹果糖
	for k in range(6):
		var a := TAU * float(k) / 6.0 + 0.4
		var rr := r * (0.38 if k % 2 == 0 else 0.62)
		var sp := center + Vector2(cos(a), sin(a) * 0.92) * rr
		var n := _mn(sp.x, sp.y)
		var s := 0.00062
		var col := Color("f8d8c4")
		b.quad(_msp(sp.x - s, sp.y, 0.00155), _msp(sp.x, sp.y + s, 0.00172), _msp(sp.x + s, sp.y, 0.00155), _msp(sp.x, sp.y - s, 0.00172), n, col)


static func _emit_embroidery(b: Batch) -> void:
	# 绿叶先绣在底层，两颗红莓压在叶柄前，左上角落位置避开顶部擦拭尖和手捏点
	_leaf(b, Vector2(-0.004, 0.004), 2.30, 0.0165, 0.0078)
	_leaf(b, Vector2(0.000, 0.005), 1.35, 0.0175, 0.0076)
	_leaf(b, Vector2(0.003, 0.003), 0.48, 0.0160, 0.0072)
	# 细绿梗
	_stitch(b, Vector2(-0.005, 0.008), Vector2(0.001, -0.002), 0.0011, Color("3f7a38"), 0.0010)
	_stitch(b, Vector2(0.004, 0.009), Vector2(0.002, -0.001), 0.0011, Color("4d8b42"), 0.0010)
	_berry(b, Vector2(-0.0062, 0.0008), 0.0060, 11.0)
	_berry(b, Vector2(0.0058, -0.0026), 0.0054, 29.0)
	# 红莓顶端小萼片
	for k in range(5):
		var a := TAU * float(k) / 5.0 + 0.3
		var d := Vector2(cos(a), sin(a))
		_stitch(b, Vector2(-0.0062, 0.0048), Vector2(-0.0062, 0.0048) + d * 0.0030, 0.0010, Color("3c7a36"), 0.00175)


# ---------------------------------------------------------------------------
# 少量棉纱纤维：表面细纱头与擦拭尖的柔软绒毛，均保持在给定包围范围内
# ---------------------------------------------------------------------------

static func _emit_fibers(b: Batch) -> void:
	for i in range(34):
		var u := -0.80 + 1.60 * _hash(float(i) * 7.13 + 1.0)
		var v := 0.06 + 0.84 * _hash(float(i) * 11.71 + 2.0)
		# 避开刺绣花位，纤维只落在素布纱面上
		if u > -0.80 and u < -0.20 and v > 0.52 and v < 0.88:
			continue
		var ang := _hash(float(i) * 3.17) * PI
		var len_m := 0.0035 + 0.0035 * _hash(float(i) * 5.91)
		var dx := cos(ang) * len_m * 0.5 / (2.0 * _half_w(v))
		var dv := sin(ang) * len_m * 0.5 / 0.165
		var pts := [Vector2(u - dx, v - dv), Vector2(u + dv * 0.8, v + dv), Vector2(u + dx, v + dv - dv * 0.3)]
		_tube_line(b, pts, 0.00025 + 0.0003 * _hash(float(i)), 0.00022, Color("fffaf1"))

	# 擦拭软布尖上的细细绒圈
	for i in range(14):
		var f := float(i) / 13.0
		var u := lerpf(-0.13, 0.13, f) + (_hash(float(i) * 9.1) - 0.5) * 0.02
		var v := 0.935 + 0.05 * _hash(float(i) * 4.7)
		var pts := [Vector2(u - 0.012, v - 0.004), Vector2(u, v + 0.003), Vector2(u + 0.012, v - 0.003)]
		_tube_line(b, pts, 0.0007 + 0.0004 * _hash(float(i) * 2.3), 0.00028, Color("fffdf7"))
