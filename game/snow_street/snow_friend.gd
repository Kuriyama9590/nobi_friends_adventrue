extends Node3D
## 后院同款可换装雪人（《围巾借你一晚》+ sleigh_globe.gd _build_snowman 放大形象）。
## 根节点脚底原点、+Z 正脸；belly 枢轴 (0,.555,0)、head 枢轴 (0,1.435,.01)，各自直接挂在根下。
## 每个套装/部件先用顶点色几何合并成 1～2 个 ArrayMesh，dress() 只切换容器 visible，不改任何节点变换。
## 独立着色器只读模型自身的顶点色，近景与院子共用同一盏暖光。
const SNOW_SHADER := preload("res://snow_street/snow_friend.gdshader")

const BELLY_POS := Vector3(0.0, 0.555, 0.0)
const HEAD_POS := Vector3(0.0, 1.435, 0.01)
const BELLY_R := Vector3(0.61, 0.555, 0.59)
const HEAD_R := Vector3(0.586, 0.535, 0.555)

const SNOW_HI := "f8fcff"
const SNOW_MID := "edf5ff"
const SNOW_SHADE := "d4e6f8"
const SNOW_DENT := "c7dcf4"
const KNIT_WHITE := "fff2ce"
const KNIT_HI := "fffaf0"
const GLOVE_RED := "d93646"
const GLOVE_HI := "f7565a"
const INK := "533136"
const BLUSH_OUT := "ffc0bd"
const BLUSH_IN := "ffa19d"
const NOSE_BASE := "f2832e"
const NOSE_GOLD := "ffa53f"
const NOSE_HI := "ffd27a"
const GOLD_STAR := "ffd978"
const GOLD_DEEP := "e9a93a"

const SCARF_COLS := ["d93646", "168075", "427cc7", "a35491"]

var belly: Node3D
var head: Node3D

var _body_trim: Node3D
var _scarf_nodes: Array[Node3D] = []
var _face_nodes: Array[Node3D] = []
var _hat_nodes: Array[Node3D] = []
var _snow_mat: ShaderMaterial
var _night := -1.0
var _built := false
var _pending := [0, 0, 0]
var _applied := false
var _prim: Dictionary = {}


class Buf extends RefCounted:
	## 单材质桶顶点缓冲：tri 按项目 cull_back 约定检查绕序，引擎原生图元保持原索引顺序。
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var cache: Dictionary
	var wind_pos := true

	func _init(shared_cache: Dictionary) -> void:
		cache = shared_cache
		_cached("box")
		wind_pos = true

	func _col(v: Variant) -> Color:
		return v if v is Color else Color(str(v))

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		var cr := (b - a).cross(c - a)
		if cr.length_squared() < 1e-20:
			return
		# 与 cranberry_hanky.gd 一致：cull_back 下正面 (b-a)×(c-a)·n < 0。
		var ok: bool = (cr.dot(na + nb + nc) <= 0.0)
		if not ok:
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
		ns.append(na.normalized())
		ns.append(nb.normalized())
		ns.append(nc.normalized())
		cs.append(ca)
		cs.append(cb)
		cs.append(cc)

	func flat_tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (b - a).cross(c - a).normalized()
		tri(a, b, c, n, n, n, col, col, col)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
		tri(a, b, c, n, n, n, col, col, col)
		tri(a, c, d, n, n, n, col, col, col)

	func _cached(key: String) -> Array:
		if cache.has(key):
			return cache[key]
		var m: Mesh = null
		if key == "box":
			var b := BoxMesh.new()
			b.size = Vector3.ONE
			m = b
		elif key == "ball":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 20
			s.rings = 12
			m = s
		elif key == "bead":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 10
			s.rings = 6
			m = s
		elif key.begins_with("cyl_"):
			var parts := key.trim_prefix("cyl_").split("_")
			var ratio := float(parts[0])
			var segs := int(parts[1])
			var c := CylinderMesh.new()
			c.top_radius = 0.5 * ratio
			c.bottom_radius = 0.5
			c.height = 1.0
			c.radial_segments = segs
			c.rings = 1
			m = c
		elif key.begins_with("torus_"):
			var t_rel := float(key.trim_prefix("torus_"))
			var t := TorusMesh.new()
			t.outer_radius = 0.5
			t.inner_radius = 0.5 - t_rel
			t.rings = 40
			t.ring_segments = 10
			m = t
		var arr: Array = m.get_mesh_arrays()
		cache[key] = arr
		return arr

	func prim(kind: String, pos: Vector3, size: Vector3, col_v: Variant, rot: Basis = Basis.IDENTITY) -> void:
		var arr := _cached(kind)
		var sx := maxf(absf(size.x), 0.0004)
		var sy := maxf(absf(size.y), 0.0004)
		var sz := maxf(absf(size.z), 0.0004)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var col := _col(col_v)
		for k in idx.size():
			var i := idx[k]
			vs.append(pos + rot * Vector3(verts[i].x * sx, verts[i].y * sy, verts[i].z * sz))
			ns.append((rot * Vector3(norms[i].x / sx, norms[i].y / sy, norms[i].z / sz)).normalized())
			cs.append(col)

	func box(pos: Vector3, size: Vector3, col: Variant, rot: Basis = Basis.IDENTITY) -> void:
		prim("box", pos, size, col, rot)

	func ball(pos: Vector3, size: Vector3, col: Variant, rot: Basis = Basis.IDENTITY) -> void:
		prim("ball", pos, size, col, rot)

	func bead(pos: Vector3, size: Vector3, col: Variant, rot: Basis = Basis.IDENTITY) -> void:
		prim("bead", pos, size, col, rot)

	func cyl(pos: Vector3, size: Vector3, col: Variant, ratio: float = 1.0, rot: Basis = Basis.IDENTITY, segs: int = 20) -> void:
		var r := clampf(ratio, 0.05, 1.5)
		var key := "cyl_%.3f_%d" % [r, segs]
		_emit_arr(_cached(key), pos, size, col, rot)

	func torus(pos: Vector3, outer_d: float, tube: float, col: Variant, rot: Basis = Basis.IDENTITY) -> void:
		var t_rel := clampf(tube / maxf(outer_d, 0.001), 0.02, 0.45)
		var key := "torus_%.3f" % t_rel
		_emit_arr(_cached(key), pos, Vector3.ONE * outer_d, col, rot)

	func _emit_arr(arr: Array, pos: Vector3, size: Vector3, col_v: Variant, rot: Basis) -> void:
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var col := _col(col_v)
		for k in idx.size():
			var i := idx[k]
			vs.append(pos + rot * Vector3(verts[i].x * size.x, verts[i].y * size.y, verts[i].z * size.z))
			ns.append((rot * Vector3(norms[i].x / maxf(size.x, .0004), norms[i].y / maxf(size.y, .0004), norms[i].z / maxf(size.z, .0004))).normalized())
			cs.append(col)

	func rod(a: Vector3, b: Vector3, radius: float, col: Variant) -> void:
		var d := b - a
		var l := d.length()
		if l < 0.001:
			return
		cyl((a + b) * 0.5, Vector3(radius * 2.0, l + radius * 0.8, radius * 2.0), col, 1.0, Basis(Quaternion(Vector3.UP, d / l)), 8)

	# 椭圆截面环：截面不被非均匀缩放压扁，适合贴合椭圆腰身与领口。
	func ring_tube(center: Vector3, rx: float, rz: float, tube_r: float, tube_y: float, col: Variant, rot: Basis = Basis.IDENTITY, u_steps: int = 48, v_steps: int = 10) -> void:
		var cc := _col(col)
		for i in u_steps:
			var u0 := TAU * i / u_steps
			var u1 := TAU * (i + 1) / u_steps
			for j in v_steps:
				var v0 := TAU * j / v_steps
				var v1 := TAU * (j + 1) / v_steps
				var pts: Array[Vector3] = []
				var nrm: Array[Vector3] = []
				for uv: Vector2 in [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]:
					var ca := cos(uv.x)
					var sa := sin(uv.x)
					var cv := cos(uv.y)
					var sv := sin(uv.y)
					pts.append(center + rot * Vector3((rx + tube_r * cv) * ca, tube_y * sv, (rz + tube_r * cv) * sa))
					nrm.append((rot * Vector3(cv * ca, sv * maxf(rx, rz) / maxf(rx, .01), cv * sa)).normalized())
				tri(pts[0], pts[1], pts[2], nrm[0], nrm[1], nrm[2], cc, cc, cc)
				tri(pts[0], pts[2], pts[3], nrm[0], nrm[2], nrm[3], cc, cc, cc)

	# 立体五角星绣片（双锥十棱体，侧看有厚度不贴片）。
	func star(center: Vector3, r: float, thick: float, col_main: Color, col_alt: Color, frame: Basis = Basis.IDENTITY) -> void:
		var cf := center + frame * Vector3(0.0, 0.0, thick * 0.72)
		var cb := center + frame * Vector3(0.0, 0.0, -thick * 0.35)
		var ring: Array[Vector3] = []
		for j in 10:
			var a := PI * 0.5 + TAU * j / 10.0
			var rr := r if j % 2 == 0 else r * 0.52
			ring.append(center + frame * Vector3(cos(a) * rr, sin(a) * rr, 0.0))
		for j in 10:
			var p0 := ring[j]
			var p1 := ring[(j + 1) % 10]
			flat_tri(cf, p0, p1, col_main if j % 2 == 0 else col_alt)
			flat_tri(cb, p1, p0, col_alt)

	func commit() -> ArrayMesh:
		if vs.is_empty():
			return null
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = ns
		arr[Mesh.ARRAY_COLOR] = cs
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


class MultiBuf extends RefCounted:
	## 按材质键分桶，每个非空桶落成单个 MeshInstance3D。
	var bufs: Dictionary = {}
	var cache: Dictionary

	func _init(shared: Dictionary) -> void:
		cache = shared

	func b(key: String = "soft") -> Buf:
		if not bufs.has(key):
			bufs[key] = Buf.new(cache)
		return bufs[key]

	func flush(parent: Node3D, mats: Dictionary, prefix: String) -> void:
		for key in bufs.keys():
			var mesh: ArrayMesh = (bufs[key] as Buf).commit()
			if mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "%s_%s" % [prefix, key]
			mi.mesh = mesh
			mi.material_override = mats[key]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			parent.add_child(mi)


# ---------------------------------------------------------------------------
# 雪面形变与表面坐标（网格与贴合附件共用同一函数，半侧面也不悬空）
# ---------------------------------------------------------------------------

static func _dent_defs() -> Array:
	# [单位方向, 角宽(弧度), 深度]，分布于前后左右，让任意翻滚角度都有压痕可读。
	return [
		[Vector3(0.55, 0.25, 0.80).normalized(), 0.24, 0.016],
		[Vector3(-0.62, 0.38, 0.68).normalized(), 0.20, 0.013],
		[Vector3(0.82, -0.25, 0.50).normalized(), 0.22, 0.018],
		[Vector3(-0.35, -0.42, 0.84).normalized(), 0.25, 0.019],
		[Vector3(-0.88, 0.12, -0.45).normalized(), 0.23, 0.017],
		[Vector3(0.74, 0.46, -0.48).normalized(), 0.21, 0.015],
		[Vector3(0.12, -0.18, -0.97).normalized(), 0.27, 0.020],
		[Vector3(-0.46, -0.55, -0.70).normalized(), 0.20, 0.014],
		[Vector3(0.28, 0.88, 0.38).normalized(), 0.19, 0.012],
		[Vector3(-0.20, 0.92, -0.34).normalized(), 0.21, 0.013],
	]


static func _dent_amount(d: Vector3, kind: int) -> float:
	var sum := 0.0
	var defs := _dent_defs()
	for i in defs.size():
		var item: Array = defs[i]
		var dir: Vector3 = item[0]
		# 头脸正中央少压，保持表情干净；压痕主要落头侧与后脑。
		if kind == 1 and dir.z > 0.7 and absf(dir.x) < 0.6:
			continue
		var ang := d.angle_to(dir)
		var w: float = float(item[1])
		if ang < w * 1.6:
			sum += float(item[2]) * exp(-pow(ang / w, 2.0) * 1.35)
	return sum


static func _disp(radii: Vector3, d: Vector3, kind: int) -> float:
	var seed_off := 1.7 if kind == 0 else 5.3
	var micro := sin(d.x * 19.0 + seed_off) * cos(d.y * 23.0 - seed_off) * sin(d.z * 17.0 + 0.6) * 0.0045
	micro += sin(d.x * 37.0 + d.z * 29.0) * cos(d.y * 31.0 + seed_off) * 0.0022
	# 两极收束为零，保证身体顶精确 1.11、脚底精确 0.00。
	var pole_w := maxf(0.0, 1.0 - d.y * d.y)
	return (micro - _dent_amount(d, kind)) * pole_w


static func _surf(radii: Vector3, dir: Vector3, kind: int) -> Vector3:
	var d := dir.normalized()
	# 头部腮帮略宽、头顶略收。
	var cheek := 1.0
	if kind == 1:
		cheek = 1.0 + 0.03 * exp(-pow((d.y + 0.14) / 0.36, 2.0)) - 0.035 * maxf(0.0, d.y)
	var p := Vector3(d.x * radii.x * cheek, d.y * radii.y, d.z * radii.z * cheek)
	var n := Vector3(d.x / radii.x, d.y / radii.y, d.z / radii.z).normalized()
	return p + n * _disp(radii, d, kind)


static func _surf_n(radii: Vector3, dir: Vector3, kind: int) -> Vector3:
	var d := dir.normalized()
	var ref := Vector3.UP if absf(d.y) < 0.92 else Vector3.RIGHT
	var t1 := ref.cross(d).normalized()
	var t2 := d.cross(t1).normalized()
	var p := _surf(radii, d, kind)
	var pa := _surf(radii, (d + t1 * 0.016).normalized(), kind) - p
	var pb := _surf(radii, (d + t2 * 0.016).normalized(), kind) - p
	var n := pa.cross(pb).normalized()
	if n.dot(p) < 0.0:
		n = -n
	return n


static func _frame_at(radii: Vector3, dir: Vector3, kind: int, roll: float = 0.0) -> Basis:
	var n := _surf_n(radii, dir, kind)
	var ref := Vector3.UP if absf(n.y) < 0.94 else Vector3.BACK
	var y_ax := (ref - n * ref.dot(n)).normalized()
	var x_ax := y_ax.cross(n).normalized()
	var b := Basis(x_ax, y_ax, n)
	return b * Basis(Vector3(0, 0, 1), roll)


static func _surface_dir_pt(radii: Vector3, center_dir: Vector3, basis: Basis, dx: float, dy: float, lift: float, kind: int) -> Vector3:
	# 把局部平面偏移重新投回球面方向，弧线顺着球面弯曲。
	var approx_r := (radii.x + radii.z) * 0.5
	var d2 := (center_dir.normalized() + basis.x * (dx / approx_r) + basis.y * (dy / approx_r)).normalized()
	return _surf(radii, d2, kind) + _surf_n(radii, d2, kind) * lift


static func _col(h: String) -> Color:
	return Color(h)


static func _snow_color(d: Vector3, p: Vector3, kind: int) -> Color:
	var c := Color(SNOW_HI).lerp(Color(SNOW_MID), clampf(0.5 - d.y * 0.42, 0.0, 1.0) * 0.65)
	# 底部与凹陷带很淡的天蓝阴影，高处白高光。
	c = c.lerp(Color(SNOW_SHADE), clampf(-d.y * 0.55, 0.0, 0.35))
	var den := _dent_amount(d, kind)
	c = c.lerp(Color(SNOW_DENT), clampf(den / 0.024, 0.0, 1.0) * 0.55)
	var glint := sin(p.x * 41.0 + p.y * 37.0) * sin(p.z * 43.0 - p.y * 19.0)
	if glint > 0.55:
		c = c.lerp(Color("ffffff"), 0.45)
	return c


# ---------------------------------------------------------------------------
# 生命周期与公开接口
# ---------------------------------------------------------------------------

func _ready() -> void:
	if _built:
		return
	_built = true
	_snow_mat = _make_mat(0.90, 0.0)

	belly = Node3D.new()
	belly.name = "Belly"
	belly.position = BELLY_POS
	add_child(belly)

	head = Node3D.new()
	head.name = "Head"
	head.position = HEAD_POS
	add_child(head)

	_build_snowball(belly, BELLY_R, 0, true)
	_build_snowball(head, HEAD_R, 1, false)

	_body_trim = Node3D.new()
	_body_trim.name = "BodyTrim"
	belly.add_child(_body_trim)
	_build_body_trim(_body_trim)

	_scarf_nodes.clear()
	for i in 4:
		var sn := Node3D.new()
		sn.name = "Scarf%d" % i
		sn.visible = false
		belly.add_child(sn)
		_build_scarf(sn, String(SCARF_COLS[i]), i)
		_scarf_nodes.append(sn)

	_face_nodes.clear()
	for i in 3:
		var fn := Node3D.new()
		fn.name = "Face%d" % i
		fn.visible = false
		head.add_child(fn)
		_build_face(fn, i)
		_face_nodes.append(fn)

	_hat_nodes.clear()
	for i in 4:
		var hn := Node3D.new()
		hn.name = "Hat%d" % i
		hn.visible = false
		head.add_child(hn)
		_build_hat(hn, i)
		_hat_nodes.append(hn)

	dress(int(_pending[0]), int(_pending[1]), int(_pending[2]))


static func _make_mat(rough: float, metal: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SNOW_SHADER
	m.set_shader_parameter("shine", (1.0 - rough) * (0.15 + metal * 0.55))
	return m


func dress(scarf: int, face: int, hat: int) -> void:
	if _applied and _pending[0] == scarf and _pending[1] == face and _pending[2] == hat:
		return
	_pending = [scarf, face, hat]
	if not _built or belly == null or head == null:
		return
	_applied = true
	var s_ok := scarf >= 0 and scarf < 4
	_body_trim.visible = s_ok
	for i in _scarf_nodes.size():
		_scarf_nodes[i].visible = (i == scarf)
	for i in _face_nodes.size():
		_face_nodes[i].visible = (i == face)
	for i in _hat_nodes.size():
		_hat_nodes[i].visible = (i == hat)


func tint(night: float) -> void:
	if _snow_mat == null:
		return
	var k := clampf(night, 0.0, 1.0)
	if absf(k - _night) < 0.004:
		return
	_night = k
	for material in _mats_for().values():
		material.set_shader_parameter("dusk", k)


func _mats_for() -> Dictionary:
	if not _mat_cache.has("m"):
		_mat_cache["m"] = {
			"snow": _snow_mat,
			"soft": _make_mat(0.84, 0.0),
			"gloss": _make_mat(0.24, 0.05),
			"metal": _make_mat(0.34, 0.58),
		}
	return _mat_cache["m"]

var _mat_cache: Dictionary = {}


func _finish_mb(mb: MultiBuf, parent: Node3D, prefix: String) -> void:
	mb.flush(parent, _mats_for(), prefix)


# ---------------------------------------------------------------------------
# 两颗雪球：细腻表面微起伏、压痕天蓝阴影与顶点色雪纹（无凸起颗粒，滚动仍可辨）
# ---------------------------------------------------------------------------

func _build_snowball(parent: Node3D, radii: Vector3, kind: int, is_body: bool) -> void:
	var b := Buf.new(_prim)
	var segs := 64
	var rings := 40
	# 预计算顶点，再用中心差分得到平滑法线。
	var grid: Array = []
	var norm_grid: Array = []
	for i in rings + 1:
		var phi := -PI * 0.5 + PI * i / rings
		var cp := cos(phi)
		var row: Array[Vector3] = []
		for j in segs:
			var th := TAU * j / segs
			row.append(_surf(radii, Vector3(cp * cos(th), sin(phi), cp * sin(th)), kind))
		grid.append(row)
	for i in rings + 1:
		var nrow: Array[Vector3] = []
		for j in segs:
			var p: Vector3 = grid[i][j]
			var pu: Vector3 = grid[mini(i + 1, rings)][j] - grid[maxi(i - 1, 0)][j]
			var pv: Vector3 = grid[i][(j + 1) % segs] - grid[i][(j - 1 + segs) % segs]
			var n := pv.cross(pu).normalized()
			if n.dot(p) < 0.0:
				n = -n
			nrow.append(n)
		norm_grid.append(nrow)
	for i in rings:
		for j in segs:
			var j1 := (j + 1) % segs
			var quad_pts: Array[Vector3] = [grid[i][j], grid[i][j1], grid[i + 1][j1], grid[i + 1][j]]
			var quad_ns: Array[Vector3] = [norm_grid[i][j], norm_grid[i][j1], norm_grid[i + 1][j1], norm_grid[i + 1][j]]
			var quad_cs: Array[Color] = []
			for k in 4:
				var vp: Vector3 = quad_pts[k]
				quad_cs.append(_snow_color(vp.normalized(), vp, kind))
			b.tri(quad_pts[0], quad_pts[1], quad_pts[2], quad_ns[0], quad_ns[1], quad_ns[2], quad_cs[0], quad_cs[1], quad_cs[2])
			b.tri(quad_pts[0], quad_pts[2], quad_pts[3], quad_ns[0], quad_ns[2], quad_ns[3], quad_cs[0], quad_cs[2], quad_cs[3])

	# 不挂凸起雪粒，保持圆润雪面；细微雪粒感由上面的微起伏、压痕与顶点色承担。
	var mi := MeshInstance3D.new()
	mi.name = "SnowBody" if is_body else "SnowHead"
	mi.mesh = b.commit()
	mi.material_override = _snow_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)


# ---------------------------------------------------------------------------
# 身体装饰（随 belly 动；scarf=-1 时整体隐藏，只剩素雪球）
# ---------------------------------------------------------------------------

func _build_body_trim(parent: Node3D) -> void:
	var mb := MultiBuf.new(_prim)

	# 两枚圆木/浆果色纽扣，带米白十字线迹与细高光（位置略偏左，不压右侧垂巾）。
	for spec in [[-0.13, 0.03], [-0.10, -0.24]]:
		var az: float = float(spec[0])
		var el: float = float(spec[1])
		var dir := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
		var f := _frame_at(BELLY_R, dir, 0)
		var p := _surf(BELLY_R, dir, 0) + f.z * 0.010
		mb.b("soft").ball(p, Vector3(0.088, 0.088, 0.034), "783337", f)
		mb.b("gloss").ball(p + f.z * 0.014, Vector3(0.050, 0.050, 0.012), "8c4448", f)
		for ang in [PI * 0.25, -PI * 0.25]:
			var r := f * Basis(Vector3(0, 0, 1), ang)
			mb.b("soft").rod(p + f.z * 0.021 - r.x * 0.018, p + f.z * 0.021 + r.x * 0.018, 0.0045, KNIT_WHITE)

	# 手臂从胸前自然伸至手套：同一条袖轴线串联 P0(胸内)→P1(胸侧)→P2(肘前)→P3(手腕)，
	# 每节粗圆袖段与关节圆球大幅重叠；护腕套在 P3 手腕上，手套底沿再深套进护腕，杜绝悬空脱节。
	for side: float in [-1.0, 1.0]:
		var pts := [
			Vector3(side * 0.33, -0.03, 0.38),
			Vector3(side * 0.49, 0.16, 0.48),
			Vector3(side * 0.585, 0.32, 0.50),
			Vector3(side * 0.645, 0.43, 0.49),
		]
		var radii_arm := [0.092, 0.088, 0.084]
		for j in 3:
			var a: Vector3 = pts[j]
			var b2: Vector3 = pts[j + 1]
			mb.b("snow").rod(a, b2, radii_arm[j], SNOW_HI)
			mb.b("snow").ball(a, Vector3.ONE * radii_arm[j] * 2.04, SNOW_HI)
		mb.b("snow").ball(pts[3], Vector3.ONE * 0.166, SNOW_HI)

		var w_dir: Vector3 = (pts[3] - pts[2]).normalized()
		# 护腕：针织内筒 + 外圈罗纹环都套在手腕点 P3 上，包裹袖端并被手套根部包住。
		mb.b("soft").cyl(pts[3] - w_dir * 0.022, Vector3(0.186, 0.078, 0.186), KNIT_WHITE, 1.0, Basis(Quaternion(Vector3.UP, w_dir)), 18)
		mb.b("soft").torus(pts[3] - w_dir * 0.01, 0.232, 0.056, KNIT_HI, Basis(Quaternion(Vector3.UP, w_dir)))

		# 手套：局部 +Y 与末段手臂同向（w_dir），局部 +Z 尽量朝前外，保证掌心与星绣朝前。
		var m_up := w_dir
		var m_z := (Vector3(0, 0, 1) - m_up * m_up.z).normalized()
		var m_x := m_up.cross(m_z).normalized()
		var mrot := Basis(m_x, m_up, m_z)
		var mc: Vector3 = pts[3] + m_up * 0.108 # 手套底 (mc-.1225) 越过 P3 深入护腕内筒。
		mb.b("soft").ball(mc, Vector3(0.208, 0.248, 0.176), GLOVE_RED, mrot)
		# 掌心暖红软垫、内侧圆润小拇指（朝身体中线，不碰脸颊）。
		mb.b("soft").ball(mc + mrot * Vector3(0.0, 0.008, 0.060), Vector3(0.126, 0.145, 0.052), GLOVE_HI, mrot)
		mb.b("soft").ball(mc + mrot * Vector3(-side * 0.092, 0.032, 0.018), Vector3(0.082, 0.098, 0.074), GLOVE_RED, mrot)
		# 金色立体星星绣片嵌在掌心垫正面（背面嵌入垫内，正面凸起可读）。
		mb.b("gloss").star(mc + mrot * Vector3(0.0, 0.012, 0.080), 0.046, 0.020, Color(GOLD_STAR), Color(GOLD_DEEP), mrot)

	_finish_mb(mb, parent, "Trim")


func _build_scarf(parent: Node3D, hex_col: String, idx: int) -> void:
	var mb := MultiBuf.new(_prim)
	var base := Color(hex_col)
	var deep := base.darkened(0.18)
	var knit := Color(KNIT_WHITE)

	# 两圈微斜毛线围巾，下圈宽厚、上圈收口贴下巴（颈圈 y 为 belly 局部坐标）。
	var tilt := Basis(Vector3(0, 0, 1), -0.045 + idx * 0.025) * Basis(Vector3(1, 0, 0), 0.035)
	mb.b("soft").ring_tube(Vector3(0, 0.392, 0.012), 0.404, 0.388, 0.082, 0.074, deep, tilt)
	mb.b("soft").ring_tube(Vector3(0, 0.466, 0.014), 0.384, 0.370, 0.074, 0.068, base, tilt)
	# 两圈间的奶白毛线捻绳分界与上沿细压条。
	mb.b("soft").ring_tube(Vector3(0, 0.432, 0.013), 0.392, 0.378, 0.021, 0.022, knit, tilt)
	mb.b("soft").ring_tube(Vector3(0, 0.522, 0.014), 0.356, 0.346, 0.017, 0.018, knit, tilt)

	# 360° 白针脚：交错 V 形针织纹与罗纹棱，背影也完整。
	var n_knit := 38
	for k in n_knit:
		var a := TAU * k / n_knit + idx * 0.03
		for row_y: float in [0.398, 0.468]:
			var rx: float = 0.404 if row_y < 0.43 else 0.384
			var rz: float = 0.388 if row_y < 0.43 else 0.370
			var rr_scale: float = (0.082 if row_y < 0.43 else 0.074) / 0.08
			var dir_r := Vector3(cos(a), 0.0, sin(a)).normalized()
			var tan_dir := Vector3(-sin(a), 0.0, cos(a)).normalized()
			# 外侧面点在椭圆环外侧，略微嵌进毛线面。
			var surf_p := Vector3((rx + 0.062 * rr_scale) * cos(a), row_y, (rz + 0.060 * rr_scale) * sin(a))
			surf_p = tilt * (surf_p - Vector3(0, 0.0, 0)) + Vector3(0, 0.012, 0)
			var up_t := (tilt * Vector3.UP)
			for s: float in [-1.0, 1.0]:
				var p0 := surf_p - up_t * 0.022 - tan_dir * (s * 0.019)
				var p1 := surf_p + up_t * 0.022
				mb.b("soft").rod(p0, p1, 0.0072, KNIT_HI if k % 2 == 0 else knit)
	# 前右侧打结绒球结，引出垂巾。
	var knot_rot := Basis(Vector3(0, 0, 1), -0.24)
	_knot(mb, Vector3(0.235, 0.405, 0.348), base, deep, tilt * knot_rot)

	# 前右垂巾：逐段采样 belly 表面位置与法线，贴着雪球曲率下落，绝不直插或悬空。
	var segs := 13
	var tail_pts: Array[Vector3] = []
	var tail_frames: Array[Basis] = []
	for i in segs + 1:
		var t := float(i) / segs
		var az := lerpf(0.47, 0.63, t)
		var el := lerpf(0.58, -0.28, t)
		var dir := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
		var f := _frame_at(BELLY_R, dir, 0, -0.12 - t * 0.06)
		var p := _surf(BELLY_R, dir, 0) + f.z * 0.016
		tail_pts.append(p)
		tail_frames.append(f)
	for i in segs:
		var f := tail_frames[i]
		var p0 := tail_pts[i]
		var p1 := tail_pts[i + 1]
		var seg_l := p0.distance_to(p1)
		var mid := (p0 + p1) * 0.5
		# 段内方向对齐切线，沿 Y 排布；白滚边贯穿整条。
		var y_dir := (p1 - p0).normalized()
		var z_dir := f.z
		var x_dir := y_dir.cross(z_dir).normalized()
		z_dir = x_dir.cross(y_dir).normalized()
		var sf := Basis(x_dir, y_dir, z_dir)
		var col: Color = knit if i in [9, 11] else base
		mb.b("soft").box(mid, Vector3(0.205, seg_l + 0.012, 0.040), col, sf)
		# 两侧白色手针脚点（每条 3 针）。
		for edge: float in [-0.088, 0.088]:
			for st in 2:
				var sp := mid + sf * Vector3(edge, (st - 0.5) * seg_l * 0.48, 0.0205)
				mb.b("soft").box(sp, Vector3(0.014, 0.012, 0.008), KNIT_HI, sf)
	# 尾端 6 束奶白流苏（2 节圆线+绒球头，微微外撇成扇形）。
	var end_f := tail_frames[segs]
	var hem := tail_pts[segs] + Vector3(0, -0.012, 0.004)
	for k in 6:
		var off := (k - 2.5) * 0.034
		var start := hem + end_f.x * off
		var tip_dir := (Vector3.DOWN * 0.86 + end_f.x * (k - 2.5) * 0.08 + end_f.z * 0.24).normalized()
		var mid_t := start + tip_dir * 0.062
		var end_t := start + tip_dir * 0.118
		mb.b("soft").rod(start, mid_t, 0.0125, KNIT_WHITE)
		mb.b("soft").rod(mid_t, end_t, 0.0135, KNIT_WHITE)
		mb.b("soft").bead(end_t, Vector3(0.028, 0.032, 0.028), KNIT_HI)

	_finish_mb(mb, parent, "Scarf%d" % idx)


func _knot(mb: MultiBuf, at: Vector3, base: Color, deep: Color, rot: Basis) -> void:
	mb.b("soft").ball(at, Vector3(0.15, 0.13, 0.11), base, rot)
	mb.b("soft").ball(at + rot * Vector3(0.03, -0.02, 0.035), Vector3(0.09, 0.075, 0.06), deep, rot)
	mb.b("soft").box(at + rot * Vector3(0.0, 0.0, 0.056), Vector3(0.03, 0.09, 0.014), KNIT_WHITE, rot * Basis(Vector3(0, 0, 1), 0.6))


# ---------------------------------------------------------------------------
# 面部表情（头局部坐标；全部贴合 HEAD_R 球面）
# ---------------------------------------------------------------------------

func _blush(mb: MultiBuf, az: float, el: float, big: bool = false) -> void:
	var dir := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
	var f := _frame_at(HEAD_R, dir, 1, -az * 0.18)
	var p := _surf(HEAD_R, dir, 1) + f.z * 0.002
	var k := 1.12 if big else 1.0
	mb.b("soft").ball(p, Vector3(0.172 * k, 0.098, 0.024), BLUSH_OUT, f)
	mb.b("soft").ball(p + f.z * 0.005, Vector3(0.112 * k, 0.062, 0.020), BLUSH_IN, f)
	# 两点淡粉高光让腮红软糯不沉闷。
	for off: float in [-0.028, 0.018]:
		mb.b("soft").bead(p + f * Vector3(off, 0.008, 0.012), Vector3(0.022, 0.010, 0.008), "ffd8cf", f * Basis(Vector3(0, 0, 1), -0.35))


static func _arc_pts(radii: Vector3, dir_c: Vector3, f: Basis, w: float, y0: float, curve: float, lift: float, kind: int, n: int = 9) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in n:
		var u := -1.0 + 2.0 * i / float(n - 1)
		out.append(_surface_dir_pt(radii, dir_c, f, u * w * 0.5, y0 + curve * u * u, lift, kind))
	return out


static func _draw_arc(buf: Buf, pts: Array[Vector3], radius: float, col: Color) -> void:
	for i in pts.size() - 1:
		buf.rod(pts[i], pts[i + 1], radius, col)
		buf.bead(pts[i], Vector3.ONE * radius * 2.0, col)
	buf.bead(pts[pts.size() - 1], Vector3.ONE * radius * 2.0, col)


func _bean_eye(mb: MultiBuf, side: float) -> void:
	var dir := Vector3(sin(side * 0.39), 0.10, cos(side * 0.39)).normalized()
	var f := _frame_at(HEAD_R, dir, 1)
	var p := _surf(HEAD_R, dir, 1) + f.z * 0.006
	mb.b("gloss").ball(p, Vector3(0.112, 0.132, 0.068), INK, f)
	# 双高光豆眼，灵动不呆。
	mb.b("gloss").bead(p + f * Vector3(-0.020, 0.030, 0.033), Vector3(0.034, 0.038, 0.020), "fff8ee", f)
	mb.b("gloss").bead(p + f * Vector3(0.022, -0.022, 0.034), Vector3(0.018, 0.018, 0.014), "ffe9d4", f)


func _carrot_nose(mb: MultiBuf) -> void:
	var dir := Vector3(0.0, -0.035, 1.0).normalized()
	var f := _frame_at(HEAD_R, dir, 1)
	var surf_p := _surf(HEAD_R, dir, 1)
	var nose_axis := (f.z + Vector3.UP * 0.16).normalized()
	var rot := Basis(Quaternion(Vector3.UP, nose_axis))
	var base := surf_p - nose_axis * 0.026
	# 短而圆润的金胡萝卜：底托圆球嵌雪、圆台锥身、饱满圆头尖与两道高光纹。
	mb.b("soft").ball(base + nose_axis * 0.012, Vector3(0.132, 0.095, 0.132), NOSE_BASE, rot)
	mb.b("soft").cyl(base + nose_axis * 0.082, Vector3(0.126, 0.17, 0.126), NOSE_GOLD, 0.46, rot, 20)
	var tip := base + nose_axis * 0.168
	mb.b("soft").ball(tip, Vector3(0.062, 0.058, 0.062), NOSE_GOLD, rot)
	mb.b("soft").ball(tip + nose_axis * 0.008, Vector3(0.042, 0.036, 0.042), NOSE_HI)
	mb.b("gloss").rod(base + nose_axis * 0.035 + Vector3(-0.018, 0.032, 0.0) * 0.4, base + nose_axis * 0.125 + Vector3(-0.012, 0.022, 0.0) * 0.4, 0.0065, NOSE_HI)
	# 两道浅浅的胡萝卜节纹（暖橙深色，不画黑线）。
	for off: float in [0.068, 0.112]:
		var ring_p := base + nose_axis * off
		var rr := lerpf(0.058, 0.040, (off - 0.03) / 0.14)
		mb.b("soft").torus(ring_p, rr * 2.0 + 0.012, 0.009, "df7326", rot)


func _build_face(parent: Node3D, idx: int) -> void:
	var mb := MultiBuf.new(_prim)
	_blush(mb, -0.63, -0.10, idx == 2)
	_blush(mb, 0.63, -0.10, false)

	# 开心闭眼弧为 ∩（中间高、两端低，curve 取负值）；与下方 ∪ 笑嘴拉开纵向间距。
	match idx:
		0:
			for side: float in [-1.0, 1.0]:
				var dir := Vector3(sin(side * 0.40), 0.125, cos(side * 0.40)).normalized()
				var f := _frame_at(HEAD_R, dir, 1)
				var pts := _arc_pts(HEAD_R, dir, f, 0.13, -0.006, -0.032, 0.004, 1, 9)
				_draw_arc(mb.b("gloss"), pts, 0.0145, Color(INK))
		1:
			# 圆豆眼 + 开心微笑。
			_bean_eye(mb, -1.0)
			_bean_eye(mb, 1.0)
		2:
			# 单眼眨眼：左豆眼，右眼开心的 ∩ 弯月弧加外梢上翘小睫毛。
			_bean_eye(mb, -1.0)
			var dir := Vector3(sin(0.40), 0.125, cos(0.40)).normalized()
			var f := _frame_at(HEAD_R, dir, 1)
			var pts := _arc_pts(HEAD_R, dir, f, 0.128, -0.006, -0.030, 0.004, 1, 9)
			_draw_arc(mb.b("gloss"), pts, 0.0145, Color(INK))
			# 眼尾外梢微翘小睫毛。
			var lash_a := _surface_dir_pt(HEAD_R, dir, f, 0.056, -0.031, 0.005, 1)
			var lash_b := _surface_dir_pt(HEAD_R, dir, f, 0.088, -0.016, 0.006, 1)
			mb.b("gloss").rod(lash_a, lash_b, 0.0105, Color(INK))

	# 下弯笑嘴 ∪（中间低两端翘），下移避开眼睛与萝卜鼻尖。
	var mdir := Vector3(0.0, -0.255 if idx != 1 else -0.23, 1.0).normalized()
	var mf := _frame_at(HEAD_R, mdir, 1, 0.05 if idx == 2 else 0.0)
	var mw: float = 0.225 if idx != 1 else 0.205
	var mpts := _arc_pts(HEAD_R, mdir, mf, mw, 0.0, 0.036, 0.004, 1, 11)
	_draw_arc(mb.b("gloss"), mpts, 0.0125, Color(INK))
	if idx == 1:
		# 微笑下缘一点粉嫩小舌尖（嵌在笑弧中下方，小巧不抢戏）。
		var tp := _surface_dir_pt(HEAD_R, mdir, mf, 0.0, 0.012, 0.004, 1)
		mb.b("soft").ball(tp, Vector3(0.062, 0.034, 0.026), "f27c86", mf)

	_carrot_nose(mb)
	_finish_mb(mb, parent, "Face%d" % idx)


# ---------------------------------------------------------------------------
# 四款帽子（头局部坐标；最高点全部 ≤ y=.955，即世界 y≤2.39）
# ---------------------------------------------------------------------------

func _build_hat(parent: Node3D, idx: int) -> void:
	var mb := MultiBuf.new(_prim)
	match idx:
		0:
			_hat_beanie(mb)
		1:
			_hat_antlers(mb)
		2:
			_hat_orange(mb)
		3:
			_hat_bucket(mb)
	_finish_mb(mb, parent, "Hat%d" % idx)


func _hat_beanie(mb: MultiBuf) -> void:
	var tilt := Basis(Vector3(0, 0, 1), -0.15) * Basis(Vector3(1, 0, 0), 0.05)
	var red := Color("d93646")
	var red_deep := Color("b82838")
	# 奶白针织帽檐与水晶球参考一致：一整圈实色奶白毛线檐，上面排 32 颗交替奶白针织软圈，
	# 不在红帽身上散白点；32 颗软圈半嵌帽檐外沿，只起细针织起伏，不成散星。
	mb.b("soft").ring_tube(tilt * Vector3(0, 0.305, 0), 0.492, 0.474, 0.056, 0.064, Color(KNIT_WHITE), tilt, 48, 10)
	for k in 32:
		var a := TAU * k / 32.0
		var local_p := Vector3(cos(a) * 0.534, 0.305, sin(a) * 0.514)
		var wp := tilt * local_p
		var rb := tilt * Basis(Vector3.UP, -a)
		mb.b("soft").ball(wp, Vector3(0.052, 0.072, 0.046), KNIT_WHITE if k % 2 == 0 else "fff8df", rb)
	# 松垮绒帽冠：主圆帽体 + 右侧垂尾两段，底端深嵌头顶并被帽檐完整包住交界。
	mb.b("soft").ball(tilt * Vector3(0.005, 0.485, 0), Vector3(1.04, 0.63, 0.98), red, tilt)
	mb.b("soft").ball(tilt * Vector3(0.11, 0.625, -0.01), Vector3(0.80, 0.45, 0.76), red, tilt)
	mb.b("soft").ball(tilt * Vector3(0.27, 0.755, 0.01), Vector3(0.44, 0.30, 0.44), red_deep, tilt * Basis(Vector3(0, 0, 1), -0.52))

	# 大绒球与周围绒粒（帽顶最高 y≈.88，世界约 2.315≤2.39）。
	var pom := tilt * Vector3(0.42, 0.835, 0.02)
	mb.b("soft").ball(pom, Vector3(0.225, 0.225, 0.225), "fff9ee")
	for k in 12:
		var a := TAU * k / 12.0
		var off := Vector3(cos(a), 0.32 * sin(k * 2.1), sin(a)).normalized() * 0.088
		mb.b("soft").bead(pom + off, Vector3(0.088, 0.088, 0.088), "ffefd9" if k % 2 else "ffffff")
	# 帽正面一颗金色星星刺绣，呼应小雪人。
	var star_f := tilt * _frame_at(HEAD_R, Vector3(-0.22, 0.72, 0.68).normalized(), 1)
	mb.b("gloss").star(tilt * Vector3(-0.135, 0.515, 0.462), 0.058, 0.014, Color(GOLD_STAR), Color(GOLD_DEEP), Basis(star_f.x.normalized(), star_f.y.normalized(), star_f.z.normalized()))


func _hat_antlers(mb: MultiBuf) -> void:
	var band_col := Color("6f432e")
	# 耳到耳越过头顶的宽发箍：沿球面子午线逐节贴合，底侧嵌雪。
	var steps := 26
	var prev := Vector3.ZERO
	for i in steps + 1:
		var phi := lerpf(PI * 1.07, -PI * 0.07, float(i) / steps)
		var d := Vector3(cos(phi), sin(phi), -0.03).normalized()
		var f := _frame_at(HEAD_R, d, 1)
		var p := _surf(HEAD_R, d, 1) + f.z * 0.010
		if i > 0:
			var mid := (prev + p) * 0.5
			var seg := p - prev
			var yd := seg.normalized()
			var zd := f.z
			var xd := yd.cross(zd).normalized()
			zd = xd.cross(yd).normalized()
			mb.b("soft").box(mid, Vector3(0.078, seg.length() + 0.022, 0.052), band_col, Basis(xd, yd, zd))
		prev = p

	# 两侧鹿角：主杈圆润分叉 + 圆头球节，最高 y≈.89、最外 x≈.59。
	for side: float in [-1.0, 1.0]:
		var mount := Vector3(side * 0.42, 0.34, -0.02)
		var joints := [
			mount,
			Vector3(side * 0.47, 0.49, -0.02),
			Vector3(side * 0.53, 0.65, -0.03),
			Vector3(side * 0.56, 0.79, -0.02),
			Vector3(side * 0.53, 0.875, -0.01),
		]
		for j in joints.size() - 1:
			mb.b("soft").rod(joints[j], joints[j + 1], 0.036 - j * 0.0045, "a87045")
			mb.b("soft").bead(joints[j], Vector3.ONE * (0.072 - j * 0.007), "a87045")
		mb.b("soft").bead(joints[4], Vector3.ONE * 0.048, "d9ab74")
		# 三根分叉杈：内侧两杈朝头顶微收，前侧一杈朝前显立体。
		var branches := [
			[joints[1], Vector3(side * 0.37, 0.65, 0.01), Vector3(side * 0.34, 0.72, 0.02)],
			[joints[2], Vector3(side * 0.44, 0.79, 0.0), Vector3(side * 0.42, 0.86, 0.01)],
			[joints[2], Vector3(side * 0.57, 0.73, 0.12), Vector3(side * 0.58, 0.79, 0.16)],
		]
		for br in branches:
			mb.b("soft").rod(br[0], br[1], 0.026, "b37b4d")
			mb.b("soft").rod(br[1], br[2], 0.022, "c48d5b")
			mb.b("soft").bead(br[1], Vector3.ONE * 0.05, "b37b4d")
			mb.b("soft").bead(br[2], Vector3.ONE * 0.044, "dfb47e")

		# 发箍外下侧两只小鹿耳：棕耳壳 + 奶白内耳，微微外撇。
		var ed := Vector3(side * 0.90, 0.36, 0.24).normalized()
		var ef := _frame_at(HEAD_R, ed, 1, -side * 0.75)
		var ep := _surf(HEAD_R, ed, 1) + ef.z * 0.018
		mb.b("soft").ball(ep, Vector3(0.10, 0.185, 0.055), "a87045", ef)
		mb.b("soft").ball(ep + ef.z * 0.020, Vector3(0.062, 0.125, 0.032), "f2dcc0", ef)

	# 发箍正面左侧红蝴蝶结与小金铃，半侧面也能看见。
	var bow_p := _surf(HEAD_R, Vector3(-0.52, 0.83, 0.20).normalized(), 1) + Vector3(0, 0.01, 0.025)
	for s: float in [-1.0, 1.0]:
		mb.b("soft").ball(bow_p + Vector3(s * 0.055, 0.01, 0.0), Vector3(0.10, 0.075, 0.055), GLOVE_RED, Basis(Vector3(0, 0, 1), s * 0.35))
	mb.b("soft").ball(bow_p, Vector3(0.055, 0.055, 0.055), "b82838")
	mb.b("gloss").ball(bow_p + Vector3(0, -0.065, 0.02), Vector3(0.055, 0.058, 0.052), GOLD_STAR)


func _hat_orange(mb: MultiBuf) -> void:
	var c := Vector3(0.03, 0.575, -0.01)
	var tilt := Basis(Vector3(0, 0, 1), -0.08)
	var oc := Color("f79235")
	# 扁圆橙子：底部深嵌头顶雪面，皮孔小点与顶蒂圆环都是立体几何。
	mb.b("soft").ball(c, Vector3(0.79, 0.39, 0.76), oc, tilt)
	mb.b("soft").ball(c + tilt * Vector3(-0.06, 0.075, 0.06), Vector3(0.64, 0.28, 0.60), Color("fb9f40"), tilt)
	for k in 46:
		var yy := 1.0 - 2.0 * (float(k) + 0.5) / 46.0
		var rr := sqrt(maxf(0.0, 1.0 - yy * yy))
		var a := k * 2.39996
		var d := Vector3(cos(a) * rr, yy, sin(a) * rr)
		if d.y < -0.45:
			continue
		var local := Vector3(d.x * 0.392, d.y * 0.193, d.z * 0.378)
		var wp := c + tilt * local
		var n := (tilt * Vector3(d.x / .392, d.y / .193, d.z / .378)).normalized()
		mb.b("soft").bead(wp - n * 0.003, Vector3.ONE * 0.024, "e67d28", Basis(Quaternion(Vector3.UP, n)))

	# 顶部果蒂圆窝、短果柄与两片带中脉的厚叶子（叶尖最高 y≈.88）。
	var top_p := c + tilt * Vector3(0, 0.19, 0)
	mb.b("soft").torus(top_p, 0.11, 0.028, "b96529", tilt)
	mb.b("soft").cyl(top_p + Vector3(0.01, 0.045, 0), Vector3(0.045, 0.09, 0.045), "6b4a2f", 0.85, Basis(Vector3(0, 0, 1), -0.18))

	for spec in [[-1.0, -0.22, 0.36, "3f944a"], [1.0, 0.38, -0.25, "4aa251"]]:
		var side: float = float(spec[0])
		var lrot := tilt * Basis(Vector3(0, 0, 1), side * -0.30) * Basis(Vector3(1, 0, 0), float(spec[1]))
		var leaf_c := top_p + Vector3(side * 0.19, 0.042, float(spec[2]) * 0.25)
		mb.b("soft").ball(leaf_c, Vector3(0.32, 0.052, 0.15), String(spec[3]), lrot)
		# 叶尖微挑的小椭圆收口与中脉。
		mb.b("soft").ball(leaf_c + lrot.x * (side * 0.14), Vector3(0.11, 0.038, 0.10), String(spec[3]), lrot)
		mb.b("soft").rod(leaf_c - lrot.x * (side * 0.13) + lrot.z * 0.022, leaf_c + lrot.x * (side * 0.15) + lrot.z * 0.022, 0.007, "8fc96a")


func _hat_bucket(mb: MultiBuf) -> void:
	var yc := 0.612
	# 倒扣桶：开口（下沿）更宽 r=.345、桶底（现在朝上）r=.285，下沿嵌进头冠。
	mb.b("soft").cyl(Vector3(0, yc, 0), Vector3(0.69, 0.44, 0.69), "f4c542", 0.286 / 0.345, Basis.IDENTITY, 36)
	# 下沿翻边圈与上口（原桶底）压圈：外沿略出挑，近看有金属/塑料桶的层次。
	mb.b("soft").torus(Vector3(0, yc - 0.208, 0), 0.728, 0.046, "f8cf58", Basis.IDENTITY)
	mb.b("soft").ring_tube(Vector3(0, yc - 0.205, 0), 0.342, 0.342, 0.024, 0.032, Color("e8b235"), Basis.IDENTITY)
	mb.b("soft").torus(Vector3(0, yc + 0.216, 0), 0.592, 0.034, "dca229", Basis.IDENTITY)
	# 桶身两道浅浅加强箍线，不画花纹字。
	mb.b("soft").ring_tube(Vector3(0, yc + 0.10, 0), 0.318, 0.318, 0.009, 0.010, Color("e5ad2e"), Basis.IDENTITY)

	# 铁提手倒扣后自然垂向侧后方：两侧耳片 + 圆钢弯杆 + 中部防滑握套。
	for side: float in [-1.0, 1.0]:
		var ep := Vector3(side * 0.342, yc - 0.08, -0.06)
		mb.b("metal").box(ep, Vector3(0.026, 0.075, 0.07), "b9c4cc")
		mb.b("metal").ball(ep + Vector3(side * 0.012, 0, 0), Vector3(0.026, 0.032, 0.032), "dfe7ee")
	var arc_pts: Array[Vector3] = []
	for k in 11:
		var t := float(k) / 10.0
		# 从左侧耳片绕后下方弯到右侧耳片（z 偏向背面，正脸看桶面干净）。
		var a := PI * (1.0 - t)
		arc_pts.append(Vector3(cos(a) * 0.36, (yc - 0.08) - sin(a) * 0.25 - 0.06 * sin(a), -0.06 - sin(a) * 0.24))
	for k in arc_pts.size() - 1:
		mb.b("metal").rod(arc_pts[k], arc_pts[k + 1], 0.011, "b9c4cc")
	# 握套横在提手最低处（背面下方），朱红小点缀呼应手套。
	mb.b("soft").rod(arc_pts[4], arc_pts[6], 0.021, "d93646")

	# 桶顶一小撮新雪，呼应昨夜堆雪。
	mb.b("snow").ball(Vector3(0.05, yc + 0.228, -0.02), Vector3(0.34, 0.045, 0.30), SNOW_HI)
	mb.b("snow").ball(Vector3(-0.08, yc + 0.226, 0.05), Vector3(0.22, 0.036, 0.20), SNOW_MID)
