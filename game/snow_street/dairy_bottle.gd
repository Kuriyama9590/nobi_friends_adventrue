extends RefCounted
## 雪灯便利店玻璃鲜牛奶（一瓶，无文字、无运行时贴图）。
## 用法：DairyBottle.build(p, root)。不修改 root 变换；瓶底中心为原点 (0,0,0)，+Y 向上，正面标签朝 +Z。
## 总高 .305、腹部玻璃外径 .134、蓝锡纸盖外半径约 .044，奶液满至颈部收口（y≈.2545）。
## 全部零件合并为一个顶点烘色 ArrayMesh，网格与材质静态缓存，采购手持与回家桌面复用完全一致。


const TOTAL_H := 0.305
const BELLY_R := 0.067
const CAP_R := 0.044
const MILK_Y := 0.2545
const CAP_SEG := 144
const PLEATS := 36
const BOTTLE_SEG := 64

static var _mesh: ArrayMesh = null
static var _mat: StandardMaterial3D = null
static var _lin_cache: Dictionary = {}


class Batch extends RefCounted:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		var n0 := na.normalized() if na.length_squared() > 1e-16 else Vector3.UP
		var n1 := nb.normalized() if nb.length_squared() > 1e-16 else n0
		var n2 := nc.normalized() if nc.length_squared() > 1e-16 else n0
		var cr := (b - a).cross(c - a)
		if cr.length_squared() < 1e-20:
			return
		# cull_back 正面绕序：(b-a)×(c-a)·normal < 0
		if cr.dot(n0 + n1 + n2) > 0.0:
			var tb := b
			b = c
			c = tb
			var tn := n1
			n1 = n2
			n2 = tn
			var tc := cb
			cb = cc
			cc = tc
		vs.append(a)
		vs.append(b)
		vs.append(c)
		ns.append(n0)
		ns.append(n1)
		ns.append(n2)
		cs.append(ca)
		cs.append(cb)
		cs.append(cc)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
		tri(a, b, c, na, nb, nc, ca, cb, cc)
		tri(a, c, d, na, nc, nd, ca, cc, cd)


static func build(p, root: Node3D) -> void:
	if _mesh == null:
		_mesh = _build_mesh()
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.vertex_color_use_as_albedo = true
		_mat.cull_mode = BaseMaterial3D.CULL_BACK
		_mat.roughness = 0.22
	var mi := MeshInstance3D.new()
	mi.name = "DairyBottle"
	mi.mesh = _mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3.ZERO
	root.add_child(mi)


# ---------------------------------------------------------------------------
# 颜色与光照（线性空间烘色，配合 vertex_color_is_srgb = false）
# ---------------------------------------------------------------------------

static func _lin(hex: String) -> Color:
	if _lin_cache.has(hex):
		return _lin_cache[hex]
	var c := Color(hex).srgb_to_linear()
	c.a = 1.0
	_lin_cache[hex] = c
	return c


static func _clamp01(v: float) -> float:
	return clampf(v, 0.0, 1.0)


static func _mix(a: Color, b: Color, t: float) -> Color:
	var c := a.lerp(b, _clamp01(t))
	c.a = 1.0
	return c


static func _key_light() -> Vector3:
	return Vector3(-0.44, 0.78, 0.45).normalized()


static func _half_vec(l: Vector3) -> Vector3:
	return (l + Vector3(0.10, 0.20, 1.0).normalized()).normalized()


static func _sd_round_box(p: Vector2, b: Vector2, r: float) -> float:
	var q := Vector2(absf(p.x), absf(p.y)) - b + Vector2(r, r)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


static func _sd_ellipse(p: Vector2, c: Vector2, rad: Vector2, rot: float = 0.0) -> float:
	var q := (p - c).rotated(-rot)
	var k0 := Vector2(q.x / maxf(rad.x, 0.0001), q.y / maxf(rad.y, 0.0001)).length()
	return (k0 - 1.0) * minf(rad.x, rad.y)


static func _smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / maxf(k, 1e-6)
	return minf(a, b) - h * h * k * 0.25


# ---------------------------------------------------------------------------
# 瓶身截面：底部内凹+站立圈+瓶底压圈+圆润腹部+肩部+收口瓶颈+厚玻璃唇口+奶液面
# ---------------------------------------------------------------------------

static func _outer_rows() -> Array:
	# 从底部中心外展再沿外壁上升至瓶口唇顶（y 在站立圈后严格递增的子段见 _wall_rows）
	return [
		Vector2(0.0000, 0.0038), Vector2(0.0180, 0.0035), Vector2(0.0340, 0.0025),
		Vector2(0.0450, 0.0012), Vector2(0.0510, 0.0003), Vector2(0.0530, 0.0000),
		Vector2(0.0558, 0.0000), Vector2(0.0586, 0.0008), Vector2(0.0610, 0.0026),
		Vector2(0.0630, 0.0052), Vector2(0.0644, 0.0080), Vector2(0.0650, 0.0104),
		Vector2(0.0647, 0.0118), Vector2(0.0658, 0.0134), Vector2(0.0668, 0.0154),
		Vector2(0.0670, 0.0172), Vector2(0.0666, 0.0190), Vector2(0.0655, 0.0208),
		Vector2(0.0653, 0.0224), Vector2(0.0663, 0.0248), Vector2(0.0668, 0.0286),
		Vector2(0.0670, 0.0350), Vector2(0.0670, 0.0480), Vector2(0.0670, 0.0620),
		Vector2(0.0670, 0.0780), Vector2(0.0670, 0.0940), Vector2(0.0670, 0.1100),
		Vector2(0.0669, 0.1260), Vector2(0.0668, 0.1420), Vector2(0.0665, 0.1580),
		Vector2(0.0661, 0.1700), Vector2(0.0654, 0.1810), Vector2(0.0640, 0.1910),
		Vector2(0.0616, 0.2010), Vector2(0.0582, 0.2100), Vector2(0.0538, 0.2180),
		Vector2(0.0488, 0.2248), Vector2(0.0434, 0.2304), Vector2(0.0396, 0.2336),
		Vector2(0.0362, 0.2384), Vector2(0.0340, 0.2434), Vector2(0.0326, 0.2480),
		Vector2(0.0322, 0.2515), Vector2(0.0324, MILK_Y), Vector2(0.0328, 0.2556),
		Vector2(0.0333, 0.2586), Vector2(0.0340, 0.2622), Vector2(0.0348, 0.2650),
		Vector2(0.0355, 0.2672), Vector2(0.0353, 0.2696), Vector2(0.0340, 0.2726),
		Vector2(0.0338, 0.2760), Vector2(0.0344, 0.2800), Vector2(0.0352, 0.2835),
		Vector2(0.0352, 0.2895), Vector2(0.0348, 0.2942), Vector2(0.0338, 0.2952),
	]


static func _inner_rows() -> Array:
	return [
		Vector2(0.0306, 0.2952), Vector2(0.0298, 0.2910), Vector2(0.0294, 0.2800),
		Vector2(0.0288, 0.2670), Vector2(0.0282, 0.2552), Vector2(0.0240, 0.2548),
		Vector2(0.0150, 0.2542), Vector2(0.0060, 0.2539), Vector2(0.0000, 0.2538),
	]


static func _wall_rows() -> Array:
	# 站立圈外沿起到瓶口外唇，y 严格递增，供标签精确贴合玻璃表面
	return _outer_rows().slice(7)


static func _outer_r_at(y: float) -> float:
	var w := _wall_rows()
	var n := w.size()
	if y <= (w[0] as Vector2).y:
		return (w[0] as Vector2).x
	for i in range(n - 1):
		var a: Vector2 = w[i]
		var b: Vector2 = w[i + 1]
		if y <= b.y:
			var t := (y - a.y) / maxf(b.y - a.y, 1e-7)
			return lerpf(a.x, b.x, t)
	return (w[n - 1] as Vector2).x


static func _bottle_outer_color(pos: Vector3, n: Vector3) -> Color:
	var y := pos.y
	# 乳白奶液基底：微暖奶油白，下部略厚润
	var milk := _mix(_lin("f4efe3"), _lin("fbf7ee"), smoothstep(0.02, 0.16, y))
	# 奶液液面与上方空玻璃段（满至收口）
	var meniscus := 1.0 - smoothstep(0.0004, 0.0012, absf(y - MILK_Y))
	var headspace := smoothstep(MILK_Y, MILK_Y + 0.0011, y)
	milk = _mix(milk, _lin("d5edf2"), headspace)

	# 柔和包裹光（线性）：拉开奶白体积明暗，让外层玻璃高光浮现
	var l := _key_light()
	var wrap := _clamp01((n.dot(l) + 0.42) / 1.42)
	var shade := 0.62 + 0.40 * wrap + 0.05 * n.y
	var cool_shadow := _mix(milk, _lin("cfdde0"), (1.0 - wrap) * 0.46)
	var col := Color(cool_shadow.r * shade, cool_shadow.g * shade, cool_shadow.b * shade, 1.0)

	# 空颈玻璃略带冷青通透感，液面高光圈清晰
	col = _mix(col, _lin("bfe6ef"), headspace * 0.28)
	col = _mix(col, _lin("fffef9"), meniscus * 0.92)

	# 厚玻璃底部冷青折射与瓶底压圈圆润亮边
	var base_glass := 1.0 - smoothstep(0.008, 0.030, y)
	col = _mix(col, _lin("8fd9e7"), base_glass * 0.48)
	var ring_band := 1.0 - smoothstep(0.0009, 0.0020, absf(y - 0.0172))
	col = _mix(col, _lin("f2feff"), ring_band * 0.34)
	var groove_shadow := (1.0 - smoothstep(0.0004, 0.0012, absf(y - 0.0118))) + (1.0 - smoothstep(0.0004, 0.0012, absf(y - 0.0224)))
	col = _mix(col, _lin("8ccad8"), minf(groove_shadow, 1.0) * 0.14)

	# 冷青透光边：两侧掠射轮廓泛冷青玻璃光，外沿带亮折射线，厚底与空颈更明显
	var graze := _clamp01(1.0 - absf(n.z))
	var rim_soft := pow(graze, 2.0)
	var rim_deep := pow(graze, 6.0)
	var rim_glint := pow(graze, 26.0)
	var rim_k := 0.54 + 0.20 * base_glass + 0.18 * headspace
	col = _mix(col, _lin("74cfe2"), minf(rim_soft * rim_k, 0.88))
	col = _mix(col, _lin("4fb1cc"), rim_deep * 0.32)
	col = _mix(col, _lin("dcfbff"), rim_glint * 0.56)

	# 圆润高光：解析高光 + 外层玻璃锐利反光灯带（主带+伴生细线+右侧细条）
	var h := _half_vec(l)
	var sp := pow(maxf(n.dot(h), 0.0), 42.0) * 0.30
	col = Color(minf(col.r + sp, 1.0), minf(col.g + sp * 0.99, 1.0), minf(col.b + sp * 0.96, 1.0), 1.0)

	var phi := atan2(pos.x, pos.z)
	var env_l := smoothstep(0.024, 0.046, y) * (1.0 - smoothstep(0.188, 0.228, y))
	# 高光旁玻璃折射微暗带，衬出玻璃表层反光
	var d_refr := absf(phi - (-0.71))
	var refr_band := (1.0 - smoothstep(0.018, 0.052, d_refr)) * env_l
	col = _mix(col, _lin("cde7ec"), refr_band * 0.28)

	var dl := absf(phi - (-0.56))
	var halo_l := (1.0 - smoothstep(0.05, 0.13, dl)) * env_l
	var band_l := (1.0 - smoothstep(0.018, 0.044, dl)) * env_l
	var core_l := (1.0 - smoothstep(0.006, 0.018, dl)) * env_l
	col = _mix(col, _lin("ffffff"), halo_l * 0.24 + band_l * 0.58 + core_l * 0.36)

	# 厚玻璃双折射伴生细光带
	var d_comp := absf(phi - (-0.83))
	var comp_env := smoothstep(0.04, 0.065, y) * (1.0 - smoothstep(0.15, 0.185, y))
	col = _mix(col, _lin("f6feff"), (1.0 - smoothstep(0.005, 0.016, d_comp)) * comp_env * 0.32)

	# 右侧细玻璃亮条
	var env_r := smoothstep(0.034, 0.056, y) * (1.0 - smoothstep(0.172, 0.204, y))
	var dr := absf(phi - 0.76)
	var soft_r := (1.0 - smoothstep(0.009, 0.028, dr)) * env_r
	col = _mix(col, _lin("ffffff"), soft_r * 0.38)

	# 空颈玻璃竖向高光（贯穿空颈段，与液面衔接）
	var env_neck := smoothstep(0.256, 0.260, y) * (1.0 - smoothstep(0.272, 0.278, y))
	var dn := absf(phi - (-0.56))
	col = _mix(col, _lin("ffffff"), (1.0 - smoothstep(0.025, 0.075, dn)) * env_neck * 0.52)

	# 肩部小椭圆高光与瓶颈玻璃环亮斑
	var sh := Vector2((phi - (-0.44)) / 0.065, (y - 0.205) / 0.0065).length()
	var sp_sh := 1.0 - smoothstep(0.30, 1.0, sh)
	col = _mix(col, _lin("ffffff"), sp_sh * 0.58)
	var nk := Vector2((phi - (-0.50)) / 0.06, (y - 0.2672) / 0.0016).length()
	var sp_nk := 1.0 - smoothstep(0.25, 1.0, nk)
	col = _mix(col, _lin("ffffff"), sp_nk * 0.5)
	return col


static func _bottle_inner_color(pos: Vector3, n: Vector3) -> Color:
	var y := pos.y
	if y < MILK_Y + 0.001:
		# 奶液面：中心微凹、边缘弯月面亮圈
		var edge := smoothstep(0.018, 0.028, sqrt(pos.x * pos.x + pos.z * pos.z))
		return _mix(_lin("fbf8ee"), _lin("ffffff"), edge * 0.85)
	var shade := 0.72 + 0.24 * _clamp01(n.dot(_key_light()) * 0.5 + 0.5)
	var base := _lin("b7dfe9")
	var col := Color(base.r * shade, base.g * shade, base.b * shade, 1.0)
	var line := 1.0 - smoothstep(0.0005, 0.0015, absf(y - MILK_Y - 0.0007))
	return _mix(col, _lin("f6feff"), line * 0.7)


static func _emit_bottle(b: Batch) -> void:
	var outer := _outer_rows()
	var inner := _inner_rows()
	var rows: Array = outer.duplicate()
	rows.append_array(inner)
	# inner 起点与 outer 终点构成瓶口唇面环，同属一条连续闭合截面路径
	var nrows := rows.size()
	var grid: Array = []
	var nrm: Array = []
	var col: Array = []
	# 外壁行索引 0..outer_last，唇口顶面与内壁从 outer_last+1 起
	var outer_last := outer.size() - 1
	for i in range(nrows):
		var p0: Vector2 = rows[i]
		var a: Vector2 = rows[maxi(0, i - 1)]
		var c: Vector2 = rows[mini(nrows - 1, i + 1)]
		var d := Vector2(c.x - a.x, c.y - a.y)
		var n2 := Vector2(d.y, -d.x).normalized()
		if n2.length_squared() < 1e-10:
			n2 = Vector2(1.0, 0.0)
		var is_inner := i > outer_last
		var prow: Array = []
		var nrow: Array = []
		var crow: Array = []
		for j in range(BOTTLE_SEG):
			var ph := TAU * float(j) / float(BOTTLE_SEG)
			var sp := sin(ph)
			var cp := cos(ph)
			var pos := Vector3(p0.x * sp, p0.y, p0.x * cp)
			var nn := Vector3(n2.x * sp, n2.y, n2.x * cp).normalized()
			prow.append(pos)
			nrow.append(nn)
			crow.append(_bottle_inner_color(pos, nn) if is_inner else _bottle_outer_color(pos, nn))
		grid.append(prow)
		nrm.append(nrow)
		col.append(crow)
	for i in range(nrows - 1):
		for j in range(BOTTLE_SEG):
			var jn := (j + 1) % BOTTLE_SEG
			b.quad(grid[i][j], grid[i + 1][j], grid[i + 1][jn], grid[i][jn],
				nrm[i][j], nrm[i + 1][j], nrm[i + 1][jn], nrm[i][jn],
				col[i][j], col[i + 1][j], col[i + 1][jn], col[i][jn])


# ---------------------------------------------------------------------------
# 蓝锡纸盖：36 道压纹裙边、奶油色环带、顶部压纹凸圈与小雪花压花
# ---------------------------------------------------------------------------

static func _cap_rows() -> Array:
	# Vector4(r_base, y, pleat_amp, side_sign)
	return [
		Vector4(0.0422, 0.2770, 0.0018, 1.0),
		Vector4(0.0422, 0.2784, 0.0018, 1.0),
		Vector4(0.0421, 0.2805, 0.00165, 1.0),
		Vector4(0.0419, 0.2830, 0.00145, 1.0),
		Vector4(0.0417, 0.2850, 0.00125, 1.0),
		Vector4(0.0414, 0.2875, 0.00095, 1.0),
		Vector4(0.0410, 0.2898, 0.0006, 1.0),
		Vector4(0.0406, 0.2918, 0.00025, 1.0),
		Vector4(0.0405, 0.2932, 0.0, 1.0),
		Vector4(0.0409, 0.2946, 0.0, 1.0),
		Vector4(0.0406, 0.2960, 0.0, 1.0),
		Vector4(0.0398, 0.2980, 0.0, 1.0),
		Vector4(0.0382, 0.3002, 0.0, 1.0),
		Vector4(0.0355, 0.3022, 0.0, 1.0),
		Vector4(0.0318, 0.3036, 0.0, 1.0),
		Vector4(0.0304, 0.3050, 0.0, 1.0),
		Vector4(0.0280, 0.3050, 0.0, 1.0),
		Vector4(0.0270, 0.3043, 0.0, 1.0),
		Vector4(0.0200, 0.3042, 0.0, 1.0),
		Vector4(0.0100, 0.3042, 0.0, 1.0),
		Vector4(0.0000, 0.3042, 0.0, 1.0),
	]


static func _cap_inner_rows() -> Array:
	return [
		Vector4(0.0404, 0.2770, 0.0018, -1.0),
		Vector4(0.0401, 0.2810, 0.0015, -1.0),
		Vector4(0.0398, 0.2850, 0.0011, -1.0),
		Vector4(0.0392, 0.2880, 0.0005, -1.0),
		Vector4(0.0360, 0.2892, 0.0, -1.0),
	]


static func _foil_color(y: float, n: Vector3, is_band: bool, s: float) -> Color:
	var l := _key_light()
	var l2 := Vector3(0.58, 0.62, 0.53).normalized()
	var wrap := _clamp01((n.dot(l) + 0.35) / 1.35)
	var c := _mix(_lin("1d63a6"), _lin("4fb5ee"), wrap)
	if s < 0.0:
		c = c.lerp(_lin("1b528c"), 0.45)
	var h1 := (l + Vector3(0.0, 0.15, 1.0).normalized()).normalized()
	var h2 := (l2 + Vector3(0.0, 0.15, 1.0).normalized()).normalized()
	var sp1 := pow(maxf(n.dot(h1), 0.0), 22.0) * 0.72
	var sp2 := pow(maxf(n.dot(h2), 0.0), 64.0) * 0.85
	# 锡纸裙边奶油白细环带（随压褶起伏反光）
	if is_band:
		var band := smoothstep(0.2828, 0.2833, y) * (1.0 - smoothstep(0.2845, 0.2850, y)) * s
		c = _mix(c, _lin("f5fbff"), band * 0.92)
		sp1 *= 1.0 - band * 0.35
	c = Color(c.r + sp1 * 0.85 + sp2, c.g + sp1 * 0.97 + sp2, c.b + sp1 + sp2 * 0.96, 1.0)
	return Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), 1.0)


static func _lathe_pleated(b: Batch, rows: Array) -> void:
	var nrows := rows.size()
	var pos_grid: Array = []
	for i in range(nrows):
		var r4: Vector4 = rows[i]
		var row: Array = []
		for j in range(CAP_SEG):
			var th := TAU * float(j) / float(CAP_SEG)
			var r := r4.x + r4.z * cos(float(PLEATS) * th)
			row.append(Vector3(r * sin(th), r4.y, r * cos(th)))
		pos_grid.append(row)
	var nrm_grid: Array = []
	var col_grid: Array = []
	for i in range(nrows):
		var r4: Vector4 = rows[i]
		var s := r4.w
		var nrow: Array = []
		var crow: Array = []
		for j in range(CAP_SEG):
			var prev_j := (j - 1 + CAP_SEG) % CAP_SEG
			var next_j := (j + 1) % CAP_SEG
			var tj: Vector3 = pos_grid[i][next_j] - pos_grid[i][prev_j]
			var ti: Vector3 = pos_grid[mini(nrows - 1, i + 1)][j] - pos_grid[maxi(0, i - 1)][j]
			var nn := tj.cross(ti) * s
			if nn.length_squared() < 1e-14:
				nn = Vector3.UP if s > 0.0 else Vector3.DOWN
			nn = nn.normalized()
			nrow.append(nn)
			crow.append(_foil_color(r4.y, nn, i < 9, s))
		nrm_grid.append(nrow)
		col_grid.append(crow)
	for i in range(nrows - 1):
		for j in range(CAP_SEG):
			var jn := (j + 1) % CAP_SEG
			b.quad(pos_grid[i][j], pos_grid[i + 1][j], pos_grid[i + 1][jn], pos_grid[i][jn],
				nrm_grid[i][j], nrm_grid[i + 1][j], nrm_grid[i + 1][jn], nrm_grid[i][jn],
				col_grid[i][j], col_grid[i + 1][j], col_grid[i + 1][jn], col_grid[i][jn])


static func _emit_cap(b: Batch) -> void:
	_lathe_pleated(b, _cap_rows())
	_lathe_pleated(b, _cap_inner_rows())
	# 底口卷边厚度环：外底圈连接内底圈，法线朝下
	var outer0: Vector4 = _cap_rows()[0]
	var inner0: Vector4 = _cap_inner_rows()[0]
	for j in range(CAP_SEG):
		var jn := (j + 1) % CAP_SEG
		var th0 := TAU * float(j) / float(CAP_SEG)
		var th1 := TAU * float(jn) / float(CAP_SEG)
		var ro0 := outer0.x + outer0.z * cos(float(PLEATS) * th0)
		var ro1 := outer0.x + outer0.z * cos(float(PLEATS) * th1)
		var ri0 := inner0.x + inner0.z * cos(float(PLEATS) * th0)
		var ri1 := inner0.x + inner0.z * cos(float(PLEATS) * th1)
		var po0 := Vector3(ro0 * sin(th0), outer0.y, ro0 * cos(th0))
		var po1 := Vector3(ro1 * sin(th1), outer0.y, ro1 * cos(th1))
		var pi0 := Vector3(ri0 * sin(th0), inner0.y, ri0 * cos(th0))
		var pi1 := Vector3(ri1 * sin(th1), inner0.y, ri1 * cos(th1))
		var col := _foil_color(outer0.y, Vector3.DOWN, false, 1.0)
		b.quad(po0, pi0, pi1, po1, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, col, col, col, col)


# ---------------------------------------------------------------------------
# 标签与装饰：在 (u, y) 平面绘制平滑 SDF 浮雕并投影到瓶身柱面，纯几何无贴图无文字
# ---------------------------------------------------------------------------

static func _label_pos(uv: Vector2, h: float) -> Vector3:
	var r := _outer_r_at(uv.y) + h
	var th := uv.x / BELLY_R
	return Vector3(r * sin(th), uv.y, r * cos(th))


static func _label_nrm(uv: Vector2) -> Vector3:
	var y := uv.y
	var drdy := (_outer_r_at(y + 0.001) - _outer_r_at(y - 0.001)) * 500.0
	var th := uv.x / BELLY_R
	var nr := 1.0 / sqrt(1.0 + drdy * drdy)
	return Vector3(sin(th) * nr, -drdy * nr, cos(th) * nr).normalized()


static func _contour(sdf: Callable, center: Vector2, n: int, t_hi: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	for j in range(n):
		var phi := TAU * float(j) / float(n)
		var dir := Vector2(cos(phi), sin(phi))
		var lo := 0.0
		var hi := t_hi
		for k in range(15):
			var mid := (lo + hi) * 0.5
			var v: float = sdf.call(center + dir * mid)
			if v <= 0.0:
				lo = mid
			else:
				hi = mid
		out[j] = center + dir * lo
	return out


static func _blob(b: Batch, center: Vector2, sdf: Callable, n: int, h: float, dome: float, col_edge: Color, col_top: Color, col_ctr: Color, t_hi: float = 0.06) -> void:
	var pts := _contour(sdf, center, n, t_hi)
	var pc := _label_pos(center, h + dome)
	var nc := _label_nrm(center)
	for j in range(n):
		var jn := (j + 1) % n
		var e0 := pts[j]
		var e1 := pts[jn]
		var m0 := center.lerp(e0, 0.62)
		var m1 := center.lerp(e1, 0.62)
		var pm0 := _label_pos(m0, h + dome * 0.86)
		var pm1 := _label_pos(m1, h + dome * 0.86)
		var pe0 := _label_pos(e0, h)
		var pe1 := _label_pos(e1, h)
		var nm0 := _label_nrm(m0)
		var nm1 := _label_nrm(m1)
		var ne0 := _label_nrm(e0)
		var ne1 := _label_nrm(e1)
		# 内圈以上半高光为主，外圈过渡到边缘色
		var cm0 := _mix(col_ctr, col_top, clampf((m0.y - center.y) / maxf(absf(e0.y - center.y), 0.002), -0.5, 1.0) * 0.35 + 0.2)
		var cm1 := _mix(col_ctr, col_top, clampf((m1.y - center.y) / maxf(absf(e1.y - center.y), 0.002), -0.5, 1.0) * 0.35 + 0.2)
		b.tri(pc, pm0, pm1, nc, nm0, nm1, col_ctr, cm0, cm1)
		b.quad(pm0, pe0, pe1, pm1, nm0, ne0, ne1, nm1, cm0, col_edge, col_edge, cm1)


static func _solid_blob(b: Batch, center: Vector2, sdf: Callable, n: int, h: float, dome: float, col: Color, t_hi: float = 0.06) -> void:
	_blob(b, center, sdf, n, h, dome, col, _mix(col, _lin("ffffff"), 0.12), col, t_hi)


static func _map_label(uv: Vector2, h: float) -> Vector3:
	return _label_pos(uv, h)


static func _map_cap_top(uv: Vector2, h: float) -> Vector3:
	return Vector3(uv.x, h, uv.y)


static func _nrm_label(uv: Vector2) -> Vector3:
	return _label_nrm(uv)


static func _nrm_up(_uv: Vector2) -> Vector3:
	return Vector3.UP


static func _bar(b: Batch, p0: Vector2, p1: Vector2, w0: float, w1: float, h: float, ca: Color, cb: Color, pos_fn: Callable, nrm_fn: Callable) -> void:
	var d := (p1 - p0).normalized()
	var perp := Vector2(-d.y, d.x)
	var a := p0 - perp * w0
	var bb := p0 + perp * w0
	var c := p1 + perp * w1
	var dd := p1 - perp * w1
	b.quad(pos_fn.call(a, h), pos_fn.call(bb, h), pos_fn.call(c, h), pos_fn.call(dd, h),
		nrm_fn.call(a), nrm_fn.call(bb), nrm_fn.call(c), nrm_fn.call(dd), ca, ca, cb, cb)


static func _hex(b: Batch, center: Vector2, r: float, rot: float, h: float, col: Color, pos_fn: Callable, nrm_fn: Callable) -> void:
	for i in range(6):
		var a0 := rot + TAU * float(i) / 6.0
		var a1 := rot + TAU * float(i + 1) / 6.0
		var p0 := center + Vector2(cos(a0), sin(a0)) * r
		var p1 := center + Vector2(cos(a1), sin(a1)) * r
		b.tri(pos_fn.call(center, h), pos_fn.call(p0, h), pos_fn.call(p1, h),
			nrm_fn.call(center), nrm_fn.call(p0), nrm_fn.call(p1), col, col, col)


static func _snowflake(b: Batch, center: Vector2, r: float, col: Color, h_arm: float, h_twig: float, pos_fn: Callable, nrm_fn: Callable) -> void:
	var h_crest := h_arm + 0.00003
	var col_hi := _mix(col, _lin("ffffff"), 0.25)
	for k in range(6):
		var ang := PI * 0.5 + float(k) * PI / 3.0
		var dir := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-dir.y, dir.x)
		_bar(b, center + dir * (r * 0.14), center + dir * r, r * 0.085, r * 0.052, h_arm, col, col_hi, pos_fn, nrm_fn)
		for s in [-1.0, 1.0]:
			var side: float = s
			for t in [[0.50, 0.28], [0.73, 0.20]]:
				var st: float = t[0]
				var ln: float = t[1]
				var start := center + dir * (r * st) + perp * (side * r * 0.03)
				var tdir := (dir * 0.72 + perp * side * 0.69).normalized()
				_bar(b, start, start + tdir * (r * ln), r * 0.048, r * 0.032, h_twig, col, col_hi, pos_fn, nrm_fn)
		# 六芒之间的小雪点
		var dot_c := center + (dir + perp * 0.0).rotated(PI / 6.0) * (r * 0.55)
		_hex(b, dot_c, r * 0.052, 0.0, h_twig, col_hi, pos_fn, nrm_fn)
	_hex(b, center, r * 0.185, 0.0, h_crest, col_hi, pos_fn, nrm_fn)


static func _strip_uv(b: Batch, u0: float, u1: float, cols: int, bot_fn: Callable, top_fn: Callable, h: float, col_bot: Color, col_top: Color) -> void:
	for i in range(cols):
		var ua := lerpf(u0, u1, float(i) / float(cols))
		var ub := lerpf(u0, u1, float(i + 1) / float(cols))
		var ba := Vector2(ua, float(bot_fn.call(ua)))
		var bb := Vector2(ub, float(bot_fn.call(ub)))
		var ta := Vector2(ua, float(top_fn.call(ua)))
		var tb := Vector2(ub, float(top_fn.call(ub)))
		b.quad(_label_pos(ba, h), _label_pos(bb, h), _label_pos(tb, h), _label_pos(ta, h),
			_label_nrm(ba), _label_nrm(bb), _label_nrm(tb), _label_nrm(ta), col_bot, col_bot, col_top, col_top)


static func _arc_ribbon(b: Batch, center: Vector2, half_span: float, rise: float, sag: float, hw: float, h: float, col: Color, segs: int) -> void:
	var prev_l := Vector2.ZERO
	var prev_r := Vector2.ZERO
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var u := lerpf(-half_span, half_span, t)
		var s := u / half_span
		# 抛物线两端上翘成微笑弧
		var y := center.y + (rise + sag) * s * s
		var slope := 2.0 * (rise + sag) * s / maxf(half_span, 1e-6)
		var perp := Vector2(-slope, 1.0).normalized() * hw
		var pl := Vector2(u, y) - perp
		var pr := Vector2(u, y) + perp
		if i > 0:
			b.quad(_label_pos(prev_l, h), _label_pos(pl, h), _label_pos(pr, h), _label_pos(prev_r, h),
				_label_nrm(prev_l), _label_nrm(pl), _label_nrm(pr), _label_nrm(prev_r), col, col, col, col)
		prev_l = pl
		prev_r = pr


static func _emit_label(b: Batch) -> void:
	var cream_c := Vector2(0.0, 0.103)
	var blue := _lin("43a4da")
	var blue_hi := _lin("63bce8")
	var cream := _lin("fff9ec")
	var cream_hi := _lin("fffdf7")
	var line_blue := _lin("8fd0ef")
	var outline_blue := _lin("5a90b0")
	var white_c := _lin("fffdf8")
	var white_hi := _lin("ffffff")
	var dark := _lin("3c4553")
	var pink := _lin("f8b6c5")
	var pink_hi := _lin("ffd4de")
	var muzzle_edge := _lin("e292a6")
	var nose_col := _lin("b45b73")

	# 贴纸白边 + 蓝框 + 淡蓝细线 + 奶白底
	_solid_blob(b, cream_c, func(p: Vector2) -> float:
		return _sd_round_box(p - cream_c, Vector2(0.0488, 0.0493), 0.017)
	, 64, 0.00028, 0.00008, _lin("e6f6fc"))
	_blob(b, cream_c, func(p: Vector2) -> float:
		return _sd_round_box(p - cream_c, Vector2(0.0478, 0.0483), 0.016)
	, 64, 0.00052, 0.00010, blue, blue_hi, blue)
	_solid_blob(b, cream_c, func(p: Vector2) -> float:
		return _sd_round_box(p - cream_c, Vector2(0.0438, 0.0443), 0.0125)
	, 64, 0.00074, 0.00006, line_blue)
	_blob(b, cream_c, func(p: Vector2) -> float:
		return _sd_round_box(p - cream_c, Vector2(0.0428, 0.0433), 0.0118)
	, 64, 0.00096, 0.00006, cream, cream_hi, cream)

	# 底部牛奶波纹带（显式条带网格，纯净连续双波纹，无重叠无碎片、无文字感）
	var wave_top := func(u: float) -> float:
		return 0.0678 + 0.0018 * sin(u * 150.0)
	var wave_bot := func(u: float) -> float:
		var au := absf(u)
		var yc := 0.0597
		if au > 0.0310:
			yc = 0.0715 - sqrt(maxf(0.0118 * 0.0118 - (au - 0.0310) * (au - 0.0310), 0.0))
		return yc + 0.0009
	_strip_uv(b, -0.0385, 0.0385, 56, wave_top, func(u: float) -> float:
		return float(wave_top.call(u)) + 0.0013
	, 0.00118, _lin("c4ebfb"), _lin("dcf5fe"))
	_strip_uv(b, -0.0385, 0.0385, 56, wave_bot, wave_top, 0.00134, _lin("3592ca"), blue_hi)

	# 顶部雪花图标与两颗小雪点
	_snowflake(b, Vector2(0.0, 0.1348), 0.0084, _lin("2f95d2"), 0.00134, 0.00128, _map_label, _nrm_label)
	for side in [-1.0, 1.0]:
		var dc := Vector2(side * 0.0148, 0.1348)
		_solid_blob(b, dc, func(p: Vector2) -> float:
			return _sd_ellipse(p, dc, Vector2(0.0015, 0.0015))
		, 12, 0.00130, 0.00004, _lin("5cb6e6"), 0.01)

	# 可爱奶牛头像（左耳奶白、右耳深色 patch，对角呼应左眼斑）
	var head_c := Vector2(0.0, 0.0985)
	var head_sdf := func(p: Vector2) -> float:
		var a := _sd_ellipse(p, Vector2(0.0, 0.1000), Vector2(0.0200, 0.0180))
		var c := _sd_ellipse(p, Vector2(0.0, 0.0925), Vector2(0.0215, 0.0142))
		return _smin(a, c, 0.0055)

	for side in [-1.0, 1.0]:
		var s: float = side
		var ec := Vector2(s * 0.0232, 0.1105)
		var erot := -0.38 * s
		_solid_blob(b, ec, func(p: Vector2) -> float:
			return _sd_ellipse(p, ec, Vector2(0.0102, 0.0059), erot)
		, 24, 0.00130, 0.00006, outline_blue)
		var ear_col := white_c if s < 0.0 else dark
		_solid_blob(b, ec, func(p: Vector2) -> float:
			return _sd_ellipse(p, ec, Vector2(0.0092, 0.0050), erot)
		, 24, 0.00152, 0.00012, ear_col, 0.03)
		var ic := Vector2(s * 0.0238, 0.1100)
		_solid_blob(b, ic, func(p: Vector2) -> float:
			return _sd_ellipse(p, ic, Vector2(0.0054, 0.0027), erot)
		, 18, 0.00174, 0.00006, pink, 0.03)

		# 小角（象牙奶油色，底部带暖金描边）
		var hc := Vector2(s * 0.0122, 0.1182)
		var hrot := -0.40 * s
		_solid_blob(b, hc, func(p: Vector2) -> float:
			return _sd_ellipse(p, hc, Vector2(0.0037, 0.0054), hrot)
		, 18, 0.00130, 0.00005, _lin("d8b15e"), 0.03)
		_blob(b, hc, func(p: Vector2) -> float:
			return _sd_ellipse(p, hc, Vector2(0.0030, 0.0047), hrot)
		, 18, 0.00152, 0.00014, _lin("e7c16d"), _lin("fff0c6"), _lin("f6d88f"), 0.03)

	# 头部蓝灰细描边 + 奶白圆润脸
	_solid_blob(b, head_c, func(p: Vector2) -> float:
		return float(head_sdf.call(p)) - 0.0013
	, 52, 0.00162, 0.00012, outline_blue, 0.06)
	_blob(b, head_c, head_sdf, 52, 0.00186, 0.00022, _lin("edf4f5"), white_hi, white_c, 0.06)

	# 左眼斑（裁剪在头部内）与奶白眼圈、额头小斑
	var patch_c := Vector2(-0.0112, 0.1055)
	var patch_sdf := func(p: Vector2) -> float:
		var a := _sd_ellipse(p, patch_c, Vector2(0.0082, 0.0086), -0.22)
		var c := _sd_ellipse(p, Vector2(-0.0140, 0.1105), Vector2(0.0048, 0.0042), -0.35)
		var u := _smin(a, c, 0.003)
		return maxf(u, float(head_sdf.call(p)) + 0.0005)
	_solid_blob(b, patch_c, patch_sdf, 30, 0.00220, 0.00006, dark, 0.05)

	var l_eye_c := Vector2(-0.0102, 0.1045)
	_solid_blob(b, l_eye_c, func(p: Vector2) -> float:
		return _sd_ellipse(p, l_eye_c, Vector2(0.0041, 0.0046))
	, 20, 0.00234, 0.00004, white_c, 0.02)

	var spot_c := Vector2(0.0116, 0.1122)
	var spot_sdf := func(p: Vector2) -> float:
		return maxf(_sd_ellipse(p, spot_c, Vector2(0.0040, 0.0030), 0.45), float(head_sdf.call(p)) + 0.0008)
	_solid_blob(b, spot_c, spot_sdf, 20, 0.00220, 0.00005, dark, 0.04)

	# 腮红
	for side in [-1.0, 1.0]:
		var s: float = side
		var bc := Vector2(s * 0.0172, 0.0955)
		_solid_blob(b, bc, func(p: Vector2) -> float:
			return _sd_ellipse(p, bc, Vector2(0.0032, 0.0019))
		, 18, 0.00222, 0.00005, _lin("ffb6c7"), 0.03)

	# 粉色圆鼻吻
	var mz_c := Vector2(0.0, 0.0888)
	_solid_blob(b, mz_c, func(p: Vector2) -> float:
		return _sd_ellipse(p, mz_c, Vector2(0.0160, 0.0100))
	, 40, 0.00222, 0.00008, muzzle_edge, 0.04)
	_blob(b, mz_c, func(p: Vector2) -> float:
		return _sd_ellipse(p, mz_c, Vector2(0.0150, 0.0091))
	, 40, 0.00244, 0.00020, _lin("f0a4b8"), pink_hi, pink, 0.04)

	# 鼻孔、微笑弧线
	for side in [-1.0, 1.0]:
		var s: float = side
		var nc2 := Vector2(s * 0.0058, 0.0908)
		_solid_blob(b, nc2, func(p: Vector2) -> float:
			return _sd_ellipse(p, nc2, Vector2(0.0016, 0.0022), -0.18 * s)
		, 14, 0.00280, 0.00003, nose_col, 0.02)
	_arc_ribbon(b, Vector2(0.0, 0.0848), 0.0042, 0.0017, 0.0, 0.00052, 0.00284, nose_col, 10)

	# 亮晶晶豆豆眼与高光点
	for side in [-1.0, 1.0]:
		var s: float = side
		var ec2 := Vector2(s * 0.0102, 0.1045)
		_solid_blob(b, ec2, func(p: Vector2) -> float:
			return _sd_ellipse(p, ec2, Vector2(0.0033, 0.0039))
		, 22, 0.00280, 0.00005, _lin("2c3240"), 0.02)
		var g1 := ec2 + Vector2(-0.0011, 0.0014)
		_solid_blob(b, g1, func(p: Vector2) -> float:
			return _sd_ellipse(p, g1, Vector2(0.00115, 0.00125))
		, 10, 0.00298, 0.00002, white_hi, 0.01)
		var g2 := ec2 + Vector2(0.0009, -0.0011)
		_solid_blob(b, g2, func(p: Vector2) -> float:
			return _sd_ellipse(p, g2, Vector2(0.00055, 0.0006))
		, 8, 0.00298, 0.00002, _lin("fff6f8"), 0.01)


# ---------------------------------------------------------------------------
# 总装与静态缓存
# ---------------------------------------------------------------------------

static func _build_mesh() -> ArrayMesh:
	var b := Batch.new()
	_emit_bottle(b)
	_emit_cap(b)
	_emit_label(b)

	# 瓶盖顶面小雪花压花（深蓝压印底+冰蓝棱线高光，低于 0.305 顶面）
	_snowflake(b, Vector2.ZERO, 0.014, _lin("2379be"), 0.30464, 0.30456, _map_cap_top, _nrm_up)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = b.vs
	arrays[Mesh.ARRAY_NORMAL] = b.ns
	arrays[Mesh.ARRAY_COLOR] = b.cs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am
