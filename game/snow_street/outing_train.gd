extends RefCounted
## 南街「咔嗒玩具屋」木制小火车模型工厂（五节：Engine、Car1～Car4）。
## 纯建模与材质表现：不含玩法逻辑、角色、剧情、灯光、相机、字体、音频或 _process。
##
## 契约：
## - Train.build(parent) 在空 parent 下依次创建五个直接子节点 Engine, Car1, Car2, Car3, Car4，
##   五个车根节点局部变换均为单位变换（position=Vector3.ZERO），由调用方摆放（如 x=-1.16..1.16）。
## - 局部坐标：车头朝 -X，轨距方向 / 轮轴沿 Z（近侧朝镜头为 +Z），地面为局部 y=0。
## - 车体沿 X 长 .51（x∈[-.255,.255]），前后各伸出 .035 磁吸扣，扣端在局部 x=±.290；
##   相邻车距 .58 时两端磁吸面恰好相接、互不穿插。车宽 .35～.39，机车最高点 y=.470。
## - 所有车厢底板坐面上沿 y=.13。Car4 保持空座：前后栏顶 ≤.197，近侧(+Z)栏顶 .142 极低不挡人。
## - Car1 木积木小房子，Car2 迷你礼物，Car3 原创木雕小兔与小熊玩偶，Car4 空座。
## - Train.travel(parent, distance)：按带符号局部 X 位移 distance（单位米，正号表示向 +X 移动）
##   设置轮子绝对滚动角 rotation.z = -distance / R，并联动机车两侧连杆；绝不动各节车根变换。
## - Train.paint_last(parent, blue=false)：只切换 Car4/BodyPaint 的材质为浆果红(false，默认)
##   或湖蓝(true)。使用两份独立共享成品材质互换引用，不改材质参数，幂等且多实例互不污染。

const WHEEL_R := 0.058
const WHEEL_Z := 0.126
const CRANK_R := 0.026
const SEAT_Y := 0.13
const BERRY_HEX := "c92c3b"
const LAKE_HEX := "1e88ba"

const ROT_Z_TO_X := Basis(Vector3.BACK, PI * 0.5)   # 车削局部 Y 轴转到 ±X（锅炉、灯壳、缓冲垫）
const ROT_Y_TO_Z := Basis(Vector3.RIGHT, PI * 0.5)  # 车削局部 Y 轴转到 Z（车轮、车轴）

static var _meshes: Dictionary = {}
static var _mat_baked: StandardMaterial3D = null
static var _mat_red: StandardMaterial3D = null
static var _mat_blue: StandardMaterial3D = null


class Batch extends RefCounted:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var tint_only: bool = false

	static func lin(hex: String) -> Color:
		return Color(hex).srgb_to_linear()

	func bake(hex: String, n: Vector3, p: Vector3, kind: String) -> Color:
		var l: Vector3 = Vector3(-0.42, 0.80, 0.46).normalized()
		var v: Vector3 = Vector3(0.14, 0.22, 1.0).normalized()
		var h: Vector3 = (l + v).normalized()
		var ndh: float = maxf(0.0, n.dot(h))
		var wrap: float = clampf((n.dot(l) + 0.36) / 1.36, 0.0, 1.0)
		var hemi: float = 0.5 + 0.5 * n.y
		if tint_only:
			var m: float = 0.46 + 0.58 * wrap + 0.06 * hemi
			if kind == "brass":
				m += pow(ndh, 34.0) * 0.36
			elif kind == "paint":
				m += pow(ndh, 30.0) * 0.34
			elif kind == "wood":
				m += pow(ndh, 20.0) * 0.11
			return Color(m, m, m, 1.0)
		var base: Color = lin(hex)
		var c: Color
		if kind == "brass":
			var shade: float = 0.28 + 0.70 * wrap + 0.10 * hemi
			c = Color(base.r * shade, base.g * shade, base.b * shade, 1.0)
			var spec: float = pow(ndh, 34.0) * 0.62
			c = Color(c.r + spec, c.g + spec * 0.88, c.b + spec * 0.48, 1.0)
			var bronze: Color = lin("7c4d1a") * 0.85
			var k: float = (1.0 - wrap) * 0.30
			c = Color(lerpf(c.r, bronze.r, k), lerpf(c.g, bronze.g, k), lerpf(c.b, bronze.b, k), 1.0)
		elif kind == "glow":
			c = Color(minf(base.r * 1.22, 1.5), minf(base.g * 1.20, 1.5), minf(base.b * 1.12, 1.5), 1.0)
		elif kind == "dark":
			var ds: float = 0.42 + 0.54 * wrap + 0.06 * hemi
			c = Color(base.r * ds, base.g * ds, base.b * ds, 1.0)
		else:
			var shade: float = 0.40 + 0.60 * wrap + 0.08 * hemi
			if kind == "wood":
				shade *= 1.0 + 0.032 * sin(p.x * 205.0 + p.z * 118.0 + sin(p.y * 85.0) * 1.4)
			c = Color(base.r * shade, base.g * shade, base.b * shade, 1.0)
			var strength: float = 0.18 if kind == "paint" else 0.065
			var sp: float = pow(ndh, 28.0) * strength
			c = Color(c.r + sp, c.g + sp * 0.95, c.b + sp * 0.84, 1.0)
		return Color(clampf(c.r, 0.0, 1.6), clampf(c.g, 0.0, 1.6), clampf(c.b, 0.0, 1.6), 1.0)

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		var cr: Vector3 = (b - a).cross(c - a)
		if cr.length_squared() < 1e-24:
			return
		if cr.dot(na + nb + nc) > 0.0:
			var tb: Vector3 = b
			b = c
			c = tb
			var tn: Vector3 = nb
			nb = nc
			nc = tn
			var tc: Color = cb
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

	func quad_local(l0: Vector3, l1: Vector3, l2: Vector3, l3: Vector3, n0: Vector3, n1: Vector3, n2: Vector3, n3: Vector3, center: Vector3, rot: Basis, hex: String, kind: String) -> void:
		var w0: Vector3 = (rot * n0).normalized()
		var w1: Vector3 = (rot * n1).normalized()
		var w2: Vector3 = (rot * n2).normalized()
		var w3: Vector3 = (rot * n3).normalized()
		var a: Vector3 = center + rot * l0
		var b: Vector3 = center + rot * l1
		var c: Vector3 = center + rot * l2
		var d: Vector3 = center + rot * l3
		tri(a, b, c, w0, w1, w2, bake(hex, w0, a, kind), bake(hex, w1, b, kind), bake(hex, w2, c, kind))
		tri(a, c, d, w0, w2, w3, bake(hex, w0, a, kind), bake(hex, w2, c, kind), bake(hex, w3, d, kind))

	func emit_tri_local(la: Vector3, lb: Vector3, lc: Vector3, na: Vector3, nb: Vector3, nc: Vector3, center: Vector3, rot: Basis, hex: String, kind: String) -> void:
		var a: Vector3 = center + rot * la
		var b: Vector3 = center + rot * lb
		var c: Vector3 = center + rot * lc
		var wa: Vector3 = (rot * na).normalized()
		var wb: Vector3 = (rot * nb).normalized()
		var wc: Vector3 = (rot * nc).normalized()
		tri(a, b, c, wa, wb, wc, bake(hex, wa, a, kind), bake(hex, wb, b, kind), bake(hex, wc, c, kind))

	# 精确圆润倒角木盒：6 平面 + 12 圆弧边 + 8 球面角，无裂缝且法线平滑过渡。
	func rbox(center: Vector3, size: Vector3, radius: float, hex: String, rot: Basis = Basis.IDENTITY, kind: String = "wood") -> void:
		var h: Vector3 = size * 0.5
		var r: float = clampf(radius, 0.0004, minf(h.x, minf(h.y, h.z)) * 0.96)
		var b: Vector3 = h - Vector3.ONE * r
		for ax in 3:
			var ua: int = (ax + 1) % 3
			var va: int = (ax + 2) % 3
			for sg: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[ax] = sg
				var pts: Array[Vector3] = []
				var corners: Array[Vector2] = [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]
				for corner: Vector2 in corners:
					var p := Vector3.ZERO
					p[ax] = sg * h[ax]
					p[ua] = corner.x * b[ua]
					p[va] = corner.y * b[va]
					pts.append(p)
				quad_local(pts[0], pts[1], pts[2], pts[3], n, n, n, n, center, rot, hex, kind)
		for ax in 3:
			var ua: int = (ax + 1) % 3
			var va: int = (ax + 2) % 3
			for su: float in [-1.0, 1.0]:
				for sv: float in [-1.0, 1.0]:
					for seg in 2:
						var a0: float = seg * PI * 0.25
						var a1: float = (seg + 1) * PI * 0.25
						var pl0 := Vector3.ZERO
						pl0[ax] = -b[ax]
						pl0[ua] = su * (b[ua] + r * cos(a0))
						pl0[va] = sv * (b[va] + r * sin(a0))
						var pl1 := Vector3.ZERO
						pl1[ax] = -b[ax]
						pl1[ua] = su * (b[ua] + r * cos(a1))
						pl1[va] = sv * (b[va] + r * sin(a1))
						var pl2 := pl1
						pl2[ax] = b[ax]
						var pl3 := pl0
						pl3[ax] = b[ax]
						var n0 := Vector3.ZERO
						n0[ua] = su * cos(a0)
						n0[va] = sv * sin(a0)
						var n1 := Vector3.ZERO
						n1[ua] = su * cos(a1)
						n1[va] = sv * sin(a1)
						quad_local(pl0, pl1, pl2, pl3, n0, n1, n1, n0, center, rot, hex, kind)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var cc := Vector3(sx * b.x, sy * b.y, sz * b.z)
					var a := Vector3(sx, 0.0, 0.0)
					var bb := Vector3(0.0, sy, 0.0)
					var c := Vector3(0.0, 0.0, sz)
					var ab: Vector3 = (a + bb).normalized()
					var bc: Vector3 = (bb + c).normalized()
					var ca: Vector3 = (c + a).normalized()
					var tris: Array = [[a, ab, ca], [ab, bb, bc], [ca, bc, c], [ab, bc, ca]]
					for t in tris:
						var d0: Vector3 = t[0]
						var d1: Vector3 = t[1]
						var d2: Vector3 = t[2]
						emit_tri_local(cc + d0 * r, cc + d1 * r, cc + d2 * r, d0, d1, d2, center, rot, hex, kind)

	func lathe(center: Vector3, profile: Array, hex: String, rot: Basis = Basis.IDENTITY, segs: int = 24, kind: String = "wood", arc: float = TAU) -> void:
		var count: int = profile.size()
		if count < 2:
			return
		var norms: Array[Vector2] = []
		norms.resize(count)
		for j in count:
			var acc := Vector2.ZERO
			for k in [j - 1, j]:
				var kk: int = int(k)
				if kk >= 0 and kk + 1 < count:
					var d: Vector2 = (profile[kk + 1] as Vector2) - (profile[kk] as Vector2)
					if d.length_squared() > 1e-12:
						acc += Vector2(d.y, -d.x).normalized()
			if acc.length_squared() < 1e-12:
				acc = Vector2(1.0, 0.0)
			norms[j] = acc.normalized()
		for s in segs:
			var u0: float = arc * float(s) / float(segs)
			var u1: float = arc * float(s + 1) / float(segs)
			var c0: float = cos(u0)
			var s0: float = sin(u0)
			var c1: float = cos(u1)
			var s1: float = sin(u1)
			for j in range(count - 1):
				var p0: Vector2 = profile[j]
				var p1: Vector2 = profile[j + 1]
				var n0: Vector2 = norms[j]
				var n1: Vector2 = norms[j + 1]
				var l0 := Vector3(p0.x * c0, p0.y, p0.x * s0)
				var l1 := Vector3(p1.x * c0, p1.y, p1.x * s0)
				var l2 := Vector3(p1.x * c1, p1.y, p1.x * s1)
				var l3 := Vector3(p0.x * c1, p0.y, p0.x * s1)
				var m0 := Vector3(n0.x * c0, n0.y, n0.x * s0)
				var m1 := Vector3(n1.x * c0, n1.y, n1.x * s0)
				var m2 := Vector3(n1.x * c1, n1.y, n1.x * s1)
				var m3 := Vector3(n0.x * c1, n0.y, n0.x * s1)
				quad_local(l0, l1, l2, l3, m0, m1, m2, m3, center, rot, hex, kind)

	func cyl(center: Vector3, r: float, h: float, hex: String, rot: Basis = Basis.IDENTITY, segs: int = 24, kind: String = "wood", top_r: float = -1.0) -> void:
		var rt: float = r if top_r < 0.0 else top_r
		var prof: Array = [Vector2(0.0, -h * 0.5), Vector2(r, -h * 0.5), Vector2(rt, h * 0.5), Vector2(0.0, h * 0.5)]
		lathe(center, prof, hex, rot, segs, kind)

	func ring(center: Vector3, outer_r: float, inner_r: float, h: float, hex: String, rot: Basis = Basis.IDENTITY, segs: int = 28, kind: String = "brass") -> void:
		var h2: float = h * 0.5
		var e: float = minf(h * 0.22, (outer_r - inner_r) * 0.25)
		var prof: Array = [
			Vector2(inner_r + e, -h2), Vector2(outer_r - e, -h2),
			Vector2(outer_r, -h2 + e), Vector2(outer_r, h2 - e),
			Vector2(outer_r - e, h2), Vector2(inner_r + e, h2),
			Vector2(inner_r, h2 - e), Vector2(inner_r, -h2 + e),
			Vector2(inner_r + e, -h2)
		]
		lathe(center, prof, hex, rot, segs, kind)

	func ball(center: Vector3, radii: Vector3, hex: String, rot: Basis = Basis.IDENTITY, segs: int = 18, rings: int = 12, kind: String = "wood") -> void:
		for i in rings:
			var t0: float = PI * float(i) / float(rings)
			var t1: float = PI * float(i + 1) / float(rings)
			for s in segs:
				var u0: float = TAU * float(s) / float(segs)
				var u1: float = TAU * float(s + 1) / float(segs)
				var dirs: Array[Vector3] = [
					Vector3(sin(t0) * cos(u0), cos(t0), sin(t0) * sin(u0)),
					Vector3(sin(t1) * cos(u0), cos(t1), sin(t1) * sin(u0)),
					Vector3(sin(t1) * cos(u1), cos(t1), sin(t1) * sin(u1)),
					Vector3(sin(t0) * cos(u1), cos(t0), sin(t0) * sin(u1))
				]
				var lp: Array[Vector3] = []
				var ln: Array[Vector3] = []
				for d: Vector3 in dirs:
					lp.append(Vector3(d.x * radii.x, d.y * radii.y, d.z * radii.z))
					ln.append(Vector3(d.x / maxf(radii.x, 1e-5), d.y / maxf(radii.y, 1e-5), d.z / maxf(radii.z, 1e-5)).normalized())
				quad_local(lp[0], lp[1], lp[2], lp[3], ln[0], ln[1], ln[2], ln[3], center, rot, hex, kind)

	func torus(center: Vector3, major_r: float, minor_r: float, hex: String, rot: Basis = Basis.IDENTITY, major_segs: int = 22, minor_segs: int = 10, kind: String = "brass") -> void:
		for i in major_segs:
			var u0: float = TAU * float(i) / float(major_segs)
			var u1: float = TAU * float(i + 1) / float(major_segs)
			for j in minor_segs:
				var v0: float = TAU * float(j) / float(minor_segs)
				var v1: float = TAU * float(j + 1) / float(minor_segs)
				var lp: Array[Vector3] = []
				var ln: Array[Vector3] = []
				for uv: Vector2 in [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]:
					var n := Vector3(cos(uv.y) * cos(uv.x), sin(uv.y), cos(uv.y) * sin(uv.x))
					ln.append(n)
					lp.append(Vector3((major_r + minor_r * cos(uv.y)) * cos(uv.x), minor_r * sin(uv.y), (major_r + minor_r * cos(uv.y)) * sin(uv.x)))
				quad_local(lp[0], lp[1], lp[2], lp[3], ln[0], ln[1], ln[2], ln[3], center, rot, hex, kind)

	func rod(a: Vector3, b: Vector3, r: float, hex: String, kind: String = "brass") -> void:
		var d: Vector3 = b - a
		var len_d: float = d.length()
		if len_d < 0.0004:
			return
		var rot := Basis(Quaternion(Vector3.UP, d / len_d))
		cyl((a + b) * 0.5, r, len_d, hex, rot, 12, kind)

	func limb(a: Vector3, b: Vector3, thick: float, hex: String, kind: String = "wood") -> void:
		var d: Vector3 = b - a
		var len_d: float = d.length()
		if len_d < 0.0004:
			return
		var rot := Basis(Quaternion(Vector3.UP, d / len_d))
		ball((a + b) * 0.5, Vector3(thick, len_d * 0.5 + thick * 0.45, thick), hex, rot, 14, 10, kind)

	func star(center: Vector3, outer_r: float, inner_r: float, thick: float, hex: String, rot: Basis = Basis.IDENTITY, kind: String = "brass") -> void:
		var pts: Array[Vector2] = []
		for k in 10:
			var a: float = PI * 0.5 + float(k) * PI / 5.0
			var rr: float = outer_r if k % 2 == 0 else inner_r
			pts.append(Vector2(cos(a), sin(a)) * rr)
		var hz: float = thick * 0.5
		for k in 10:
			var p0: Vector2 = pts[k]
			var p1: Vector2 = pts[(k + 1) % 10]
			emit_tri_local(Vector3(0, 0, hz), Vector3(p0.x, p0.y, hz), Vector3(p1.x, p1.y, hz), Vector3.BACK, Vector3.BACK, Vector3.BACK, center, rot, hex, kind)
			emit_tri_local(Vector3(0, 0, -hz), Vector3(p1.x, p1.y, -hz), Vector3(p0.x, p0.y, -hz), Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, center, rot, hex, kind)
			var edge: Vector2 = p1 - p0
			var mid: Vector2 = (p0 + p1) * 0.5
			var n2 := Vector2(edge.y, -edge.x).normalized()
			if n2.dot(mid) < 0.0:
				n2 = -n2
			var n := Vector3(n2.x, n2.y, 0.0)
			quad_local(Vector3(p0.x, p0.y, -hz), Vector3(p1.x, p1.y, -hz), Vector3(p1.x, p1.y, hz), Vector3(p0.x, p0.y, hz), n, n, n, n, center, rot, hex, kind)

	func commit() -> ArrayMesh:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = ns
		arr[Mesh.ARRAY_COLOR] = cs
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


static func build(parent: Node3D) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_ensure_materials()
	var names: Array[String] = ["Engine", "Car1", "Car2", "Car3", "Car4"]
	for i in names.size():
		var car := Node3D.new()
		car.name = names[i]
		car.position = Vector3.ZERO
		car.rotation = Vector3.ZERO
		car.scale = Vector3.ONE
		parent.add_child(car)
		var static_mi := MeshInstance3D.new()
		static_mi.mesh = _static_mesh(i)
		static_mi.material_override = _mat_baked
		static_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == 4:
			static_mi.name = "Details"
			var body_mi := MeshInstance3D.new()
			body_mi.name = "BodyPaint"
			body_mi.mesh = _body_paint_mesh()
			body_mi.material_override = _mat_red
			body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body_mi.position = Vector3.ZERO
			car.add_child(body_mi)
		else:
			static_mi.name = "Static"
		static_mi.position = Vector3.ZERO
		car.add_child(static_mi)
		_add_running_gear(car, i == 0)


static func paint_last(parent: Node3D, blue: bool = false) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	_ensure_materials()
	var car4 := parent.get_node_or_null("Car4")
	if car4 == null:
		return
	var body := car4.get_node_or_null("BodyPaint") as MeshInstance3D
	if body != null:
		body.material_override = _mat_blue if blue else _mat_red


static func travel(parent: Node3D, distance: float) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	for child in parent.get_children():
		if child is Node3D:
			_travel_node(child as Node3D, distance)


static func _travel_node(node: Node3D, distance: float) -> void:
	if node.has_meta(&"ot_wheel_r"):
		var r: float = float(node.get_meta(&"ot_wheel_r"))
		if r > 0.0001:
			node.rotation = Vector3(0.0, 0.0, -distance / r)
	elif node.has_meta(&"ot_rod_base"):
		var base: Vector3 = node.get_meta(&"ot_rod_base")
		var crank: float = float(node.get_meta(&"ot_rod_crank"))
		# 曲柄销在轮局部初值为 (0, -crank)，随轮转过 theta=-distance/R 后偏移 (crank*sin(theta), -crank*cos(theta))。
		var theta: float = -distance / WHEEL_R
		node.position = Vector3(base.x + crank * sin(theta), WHEEL_R - crank * cos(theta), base.z)
	for child in node.get_children():
		if child is Node3D:
			_travel_node(child as Node3D, distance)


static func _ensure_materials() -> void:
	if _mat_baked == null:
		_mat_baked = StandardMaterial3D.new()
		_mat_baked.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_baked.vertex_color_use_as_albedo = true
		_mat_baked.vertex_color_is_srgb = false
		_mat_baked.cull_mode = BaseMaterial3D.CULL_BACK
	if _mat_red == null:
		_mat_red = _make_paint_mat(BERRY_HEX)
	if _mat_blue == null:
		_mat_blue = _make_paint_mat(LAKE_HEX)


static func _make_paint_mat(hex: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(hex)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = false
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat


static func _add_wheel(car: Node3D, name_s: String, pos: Vector3, drive: bool) -> void:
	var pivot := Node3D.new()
	pivot.name = name_s
	pivot.position = pos
	pivot.rotation = Vector3.ZERO
	pivot.set_meta(&"ot_wheel_r", WHEEL_R)
	car.add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = _wheel_mesh(drive)
	mi.material_override = _mat_baked
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3.ZERO
	pivot.add_child(mi)


static func _add_running_gear(car: Node3D, is_engine: bool) -> void:
	var axles: Array[float] = [-0.158, 0.158]
	if is_engine:
		axles = [-0.165, 0.0, 0.165]
	var idx: int = 0
	for ax: float in axles:
		for side: float in [-1.0, 1.0]:
			_add_wheel(car, "Wheel%d" % idx, Vector3(ax, WHEEL_R, side * WHEEL_Z), is_engine)
			idx += 1
	if is_engine:
		if not _meshes.has("rod"):
			var b := Batch.new()
			var span: float = axles[axles.size() - 1] - axles[0]
			var mx: float = (axles[axles.size() - 1] + axles[0]) * 0.5
			b.rbox(Vector3.ZERO, Vector3(span + 0.034, 0.016, 0.009), 0.0042, "d9b05b", Basis.IDENTITY, "brass")
			for ax: float in axles:
				var lx: float = ax - mx
				b.cyl(Vector3(lx, 0.0, 0.0), 0.0125, 0.012, "e8bd62", ROT_Y_TO_Z, 20, "brass")
				b.cyl(Vector3(lx, 0.0, 0.0062), 0.0045, 0.002, "4c3a2c", ROT_Y_TO_Z, 12, "dark")
				b.cyl(Vector3(lx, 0.0, -0.0062), 0.0045, 0.002, "4c3a2c", ROT_Y_TO_Z, 12, "dark")
			_meshes["rod"] = b.commit()
		var mid_x: float = (axles[axles.size() - 1] + axles[0]) * 0.5
		for side: float in [-1.0, 1.0]:
			var rod_mi := MeshInstance3D.new()
			rod_mi.name = "SideRodNear" if side > 0.0 else "SideRodFar"
			rod_mi.mesh = _meshes["rod"]
			rod_mi.material_override = _mat_baked
			rod_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var base := Vector3(mid_x, WHEEL_R - CRANK_R, side * 0.156)
			rod_mi.position = base
			rod_mi.set_meta(&"ot_rod_base", base)
			rod_mi.set_meta(&"ot_rod_crank", CRANK_R)
			car.add_child(rod_mi)


# ---------------------------------------------------------------------------
# 网格缓存入口
# ---------------------------------------------------------------------------

static func _static_mesh(idx: int) -> ArrayMesh:
	var key := "body%d" % idx
	if _meshes.has(key):
		return _meshes[key]
	var b := Batch.new()
	match idx:
		0:
			_build_engine(b)
		1:
			_build_car1(b)
		2:
			_build_car2(b)
		3:
			_build_car3(b)
		4:
			_build_car4_details(b)
	var m := b.commit()
	_meshes[key] = m
	return m


static func _body_paint_mesh() -> ArrayMesh:
	if _meshes.has("car4_paint"):
		return _meshes["car4_paint"]
	var b := Batch.new()
	b.tint_only = true
	_build_car4_paint(b)
	var m := b.commit()
	_meshes["car4_paint"] = m
	return m


static func _wheel_mesh(drive: bool) -> ArrayMesh:
	var key := "dwheel" if drive else "wheel"
	if _meshes.has(key):
		return _meshes[key]
	var b := Batch.new()
	b.ring(Vector3.ZERO, WHEEL_R, 0.048, 0.024, "4b3530", ROT_Y_TO_Z, 36, "dark")
	b.cyl(Vector3.ZERO, 0.0495, 0.019, "c98c4e", ROT_Y_TO_Z, 32, "wood")
	b.cyl(Vector3.ZERO, 0.039, 0.020, "dca66a", ROT_Y_TO_Z, 28, "wood")
	for side: float in [-1.0, 1.0]:
		for k in 6:
			var a: float = float(k) * PI / 3.0
			var dir := Vector3(cos(a), sin(a), 0.0)
			b.rbox(Vector3(dir.x * 0.032, dir.y * 0.032, side * 0.0105), Vector3(0.035, 0.009, 0.007), 0.0028, "f0c98a", Basis(Vector3.BACK, a), "wood")
	b.lathe(Vector3.ZERO, [Vector2(0, -0.016), Vector2(0.014, -0.016), Vector2(0.016, -0.014), Vector2(0.016, 0.014), Vector2(0.014, 0.016), Vector2(0, 0.016)], "e3b24c", ROT_Y_TO_Z, 24, "brass")
	for side: float in [-1.0, 1.0]:
		b.cyl(Vector3(0.0, 0.0, side * 0.0165), 0.0065, 0.004, "7c5424", ROT_Y_TO_Z, 14, "brass")
		if drive:
			b.cyl(Vector3(0.0, -CRANK_R, side * 0.019), 0.0065, 0.013, "e9c063", ROT_Y_TO_Z, 14, "brass")
	var m := b.commit()
	_meshes[key] = m
	return m


# ---------------------------------------------------------------------------
# 共用底盘、车轴、磁吸扣、车侧饰件
# ---------------------------------------------------------------------------

static func _build_chassis(b: Batch, axle_xs: Array) -> void:
	for side: float in [-1.0, 1.0]:
		b.rbox(Vector3(0.0, 0.106, side * 0.170), Vector3(0.486, 0.022, 0.020), 0.005, "6b3d2a", Basis.IDENTITY, "wood")
	for end_s: float in [-1.0, 1.0]:
		b.rbox(Vector3(end_s * 0.242, 0.106, 0.0), Vector3(0.022, 0.024, 0.348), 0.005, "7a4330", Basis.IDENTITY, "wood")
	# 地板：上表面精确 y=.130。
	b.rbox(Vector3(0.0, 0.123, 0.0), Vector3(0.510, 0.014, 0.370), 0.004, "dca45f", Basis.IDENTITY, "wood")
	for side: float in [-1.0, 1.0]:
		b.rbox(Vector3(0.0, 0.1265, side * 0.1845), Vector3(0.500, 0.005, 0.004), 0.0016, "f5e2ba", Basis.IDENTITY, "paint")
	# 沿 Z 车轴与外露黄铜轴销帽。
	for ax_v in axle_xs:
		var ax: float = float(ax_v)
		b.cyl(Vector3(ax, WHEEL_R, 0.0), 0.0065, 0.288, "6d5036", ROT_Y_TO_Z, 14, "dark")
		for side: float in [-1.0, 1.0]:
			b.cyl(Vector3(ax, WHEEL_R, side * 0.1445), 0.0082, 0.008, "e4b44e", ROT_Y_TO_Z, 14, "brass")
			b.ball(Vector3(ax, WHEEL_R, side * 0.1485), Vector3(0.0058, 0.0058, 0.0035), "f4cf72", Basis.IDENTITY, 12, 8, "brass")
	# 前后磁吸连接扣：端面精确在 x=±.290（车体端 .255 外伸 .035），相邻车距 .58 时两扣端刚好相吸不重叠。
	for end_s: float in [-1.0, 1.0]:
		b.rbox(Vector3(end_s * 0.265, 0.100, 0.0), Vector3(0.032, 0.016, 0.020), 0.004, "4c3a34", Basis.IDENTITY, "dark")
		b.cyl(Vector3(end_s * 0.267, 0.100, 0.0), 0.0036, 0.026, "d8a944", Basis.IDENTITY, 12, "brass")
		b.ring(Vector3(end_s * 0.2845, 0.100, 0.0), 0.0215, 0.0165, 0.011, "d9a943", ROT_Z_TO_X, 28, "brass")
		b.cyl(Vector3(end_s * 0.2835, 0.100, 0.0), 0.0172, 0.012, "3e3d45", ROT_Z_TO_X, 28, "dark")
		# 两侧小缓冲木垫（让开中央磁吸扣）。
		for side: float in [-1.0, 1.0]:
			b.cyl(Vector3(end_s * 0.256, 0.100, side * 0.112), 0.012, 0.012, "7c4b32", ROT_Z_TO_X, 16, "wood")
			b.cyl(Vector3(end_s * 0.263, 0.100, side * 0.112), 0.020, 0.006, "d8a24f", ROT_Z_TO_X, 20, "brass")


static func _side_star(b: Batch, x: float, y: float, side_z: float, r: float) -> void:
	var rot := Basis.IDENTITY if side_z > 0.0 else Basis(Vector3.UP, PI)
	b.star(Vector3(x, y, side_z), r, r * 0.46, 0.0035, "ecc059", rot, "brass")


static func _wagon_boards(b: Batch, body_hex: String, near_top: float, far_top: float) -> void:
	# 低边帮：近侧更低以便看货；底板顶 y=.130，木板下缘 .126 嵌进地板。
	var mid_near: float = (0.126 + near_top) * 0.5
	var mid_far: float = (0.126 + far_top) * 0.5
	b.rbox(Vector3(0.0, mid_near, 0.176), Vector3(0.510, near_top - 0.126, 0.012), 0.004, body_hex, Basis.IDENTITY, "paint")
	b.rbox(Vector3(0.0, mid_far, -0.176), Vector3(0.510, far_top - 0.126, 0.012), 0.004, body_hex, Basis.IDENTITY, "paint")
	# 两端挡板。
	for end_s: float in [-1.0, 1.0]:
		b.rbox(Vector3(end_s * 0.248, 0.150, 0.0), Vector3(0.014, 0.048, 0.340), 0.004, body_hex, Basis.IDENTITY, "paint")
		b.rbox(Vector3(end_s * 0.248, 0.176, 0.0), Vector3(0.018, 0.008, 0.350), 0.003, "e3b36f", Basis.IDENTITY, "wood")
	# 枫木扶手盖条。
	b.rbox(Vector3(0.0, near_top + 0.003, 0.176), Vector3(0.512, 0.008, 0.016), 0.003, "e8bc7c", Basis.IDENTITY, "wood")
	b.rbox(Vector3(0.0, far_top + 0.003, -0.176), Vector3(0.512, 0.008, 0.016), 0.003, "e8bc7c", Basis.IDENTITY, "wood")
	# 四角圆木柱（顶 ≤ .186）与铜帽。
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.rbox(Vector3(sx * 0.245, 0.155, sz * 0.176), Vector3(0.022, 0.058, 0.022), 0.007, body_hex, Basis.IDENTITY, "paint")
			b.ball(Vector3(sx * 0.245, 0.184, sz * 0.176), Vector3(0.007, 0.0045, 0.007), "e8ba52", Basis.IDENTITY, 12, 8, "brass")
	# 奶油细腰线、铜铆钉与小金星徽章。
	for side: float in [-1.0, 1.0]:
		b.rbox(Vector3(0.0, 0.143, side * 0.1825), Vector3(0.44, 0.004, 0.003), 0.0012, "f7e7c5", Basis.IDENTITY, "paint")
		_side_star(b, 0.0, 0.156, side * 0.183, 0.014)
		for rx: float in [-0.20, -0.10, 0.10, 0.20]:
			b.ball(Vector3(rx, 0.135, side * 0.1825), Vector3(0.0032, 0.0032, 0.0022), "e9be5c", Basis.IDENTITY, 10, 6, "brass")


# ---------------------------------------------------------------------------
# Engine：热红机车
# 最高点：烟囱顶 y=.470；最大宽度：脚踏板黄铜包边外沿 ±.187 -> .374。
# ---------------------------------------------------------------------------

static func _build_engine(b: Batch) -> void:
	const RED := "cf2d34"
	const RED_DK := "a9222b"
	const CREAM := "f8e7c4"

	_build_chassis(b, [-0.165, 0.0, 0.165])

	# 脚踏板与黄铜包边（顶 y=.140）。
	b.rbox(Vector3(0.0, 0.132, 0.0), Vector3(0.506, 0.016, 0.372), 0.005, RED_DK, Basis.IDENTITY, "paint")
	for side: float in [-1.0, 1.0]:
		b.rbox(Vector3(0.0, 0.134, side * 0.185), Vector3(0.504, 0.008, 0.004), 0.0016, "e4b44e", Basis.IDENTITY, "brass")

	# 锅炉鞍座与热红锅炉筒（中心 y=.248，半径 .102，底 .146，顶 .350，x∈[-.202,+.070]）。
	for sx: float in [-0.135, 0.015]:
		b.rbox(Vector3(sx, 0.148, 0.0), Vector3(0.036, 0.014, 0.14), 0.004, "5c2e2c", Basis.IDENTITY, "paint")
	b.lathe(Vector3(-0.066, 0.248, 0.0), [
		Vector2(0.0, -0.136), Vector2(0.094, -0.136), Vector2(0.101, -0.130),
		Vector2(0.102, -0.120), Vector2(0.102, 0.120), Vector2(0.101, 0.130),
		Vector2(0.094, 0.136), Vector2(0.0, 0.136)
	], RED, ROT_Z_TO_X, 40, "paint")
	for bx: float in [-0.182, -0.088, 0.012]:
		b.ring(Vector3(bx, 0.248, 0.0), 0.1065, 0.1005, 0.012, "e5b547", ROT_Z_TO_X, 40, "brass")

	# 烟箱前圈、红烟箱门与门前铜铆钉。
	b.ring(Vector3(-0.202, 0.248, 0.0), 0.106, 0.091, 0.012, "e6b84c", ROT_Z_TO_X, 40, "brass")
	b.cyl(Vector3(-0.208, 0.248, 0.0), 0.095, 0.012, RED_DK, ROT_Z_TO_X, 36, "paint")
	b.cyl(Vector3(-0.214, 0.248, 0.0), 0.087, 0.004, RED, ROT_Z_TO_X, 36, "paint")
	for k in 12:
		var a: float = TAU * float(k) / 12.0
		b.ball(Vector3(-0.2155, 0.248 + 0.076 * sin(a), 0.076 * cos(a)), Vector3(0.0032, 0.0032, 0.0032), "f0c55e", Basis.IDENTITY, 10, 6, "brass")

	# 热红头灯（居中装在烟箱门正面，朝 -X）：红灯壳 + 黄铜灯圈 + 暖奶油发光灯芯（烘色，无光源）。
	b.ring(Vector3(-0.2165, 0.248, 0.0), 0.031, 0.024, 0.005, "e7b94e", ROT_Z_TO_X, 28, "brass")
	b.lathe(Vector3(-0.228, 0.248, 0.0), [
		Vector2(0.0, -0.011), Vector2(0.026, -0.011), Vector2(0.030, -0.007),
		Vector2(0.030, 0.009), Vector2(0.027, 0.013), Vector2(0.0, 0.013)
	], RED, ROT_Z_TO_X, 32, "paint")
	b.ring(Vector3(-0.240, 0.248, 0.0), 0.031, 0.023, 0.007, "eec25a", ROT_Z_TO_X, 32, "brass")
	b.cyl(Vector3(-0.2425, 0.248, 0.0), 0.0232, 0.003, "ffcc52", ROT_Z_TO_X, 32, "glow")
	b.cyl(Vector3(-0.244, 0.248, 0.0), 0.0168, 0.0014, "fff4b8", ROT_Z_TO_X, 28, "glow")
	b.ball(Vector3(-0.228, 0.280, 0.0), Vector3(0.0065, 0.0065, 0.0065), "f2cb67", Basis.IDENTITY, 12, 8, "brass")

	# 热红烟囱（底座嵌进锅炉顶，顶部圆润翻边 y=.470）+ 黄铜顶箍，内腔用深木灰盖出黑洞。
	b.lathe(Vector3(-0.154, 0.0, 0.0), [
		Vector2(0.0, 0.334), Vector2(0.042, 0.334), Vector2(0.048, 0.340),
		Vector2(0.046, 0.348), Vector2(0.034, 0.354), Vector2(0.029, 0.376),
		Vector2(0.029, 0.428), Vector2(0.033, 0.442), Vector2(0.043, 0.454),
		Vector2(0.046, 0.462), Vector2(0.044, 0.468), Vector2(0.038, 0.470),
		Vector2(0.031, 0.466), Vector2(0.029, 0.456), Vector2(0.0, 0.454)
	], RED, Basis.IDENTITY, 36, "paint")
	b.ring(Vector3(-0.154, 0.4605, 0.0), 0.0468, 0.0408, 0.0055, "e7b94e", Basis.IDENTITY, 36, "brass")
	b.cyl(Vector3(-0.154, 0.4555, 0.0), 0.0285, 0.002, "2b2326", Basis.IDENTITY, 28, "dark")

	# 金铜蒸汽包与安全阀、黄铜小汽笛、两侧黄铜扶手杆。
	b.lathe(Vector3(-0.045, 0.0, 0.0), [
		Vector2(0.0, 0.342), Vector2(0.035, 0.342), Vector2(0.036, 0.350),
		Vector2(0.034, 0.360), Vector2(0.030, 0.372), Vector2(0.020, 0.382), Vector2(0.0, 0.386)
	], "e7b74a", Basis.IDENTITY, 28, "brass")
	b.cyl(Vector3(0.030, 0.362, 0.0), 0.0065, 0.030, "e7b74a", Basis.IDENTITY, 14, "brass")
	b.rbox(Vector3(0.030, 0.377, 0.0), Vector3(0.022, 0.007, 0.007), 0.0025, "f3cf70", Basis.IDENTITY, "brass")
	for side: float in [-1.0, 1.0]:
		b.rod(Vector3(-0.194, 0.292, side * 0.112), Vector3(0.058, 0.292, side * 0.112), 0.0032, "e8bd56", "brass")
		for sx: float in [-0.180, -0.060, 0.048]:
			b.rod(Vector3(sx, 0.292, side * 0.090), Vector3(sx, 0.292, side * 0.112), 0.0028, "dca844", "brass")

	# 驾驶室（x∈[.068,.246]，局部开放窗洞 + 黄铜窗框 + 金星徽章）。
	# 两侧墙：下墙板、前后立柱、窗上楣；窗洞 x∈[.106,.206]、y∈[.224,.352] 真正通透。
	for side: float in [-1.0, 1.0]:
		var zc: float = side * 0.170
		b.rbox(Vector3(0.157, 0.182, zc), Vector3(0.178, 0.084, 0.012), 0.004, RED, Basis.IDENTITY, "paint")
		b.rbox(Vector3(0.087, 0.265, zc), Vector3(0.038, 0.250, 0.012), 0.004, RED, Basis.IDENTITY, "paint")
		b.rbox(Vector3(0.226, 0.265, zc), Vector3(0.040, 0.250, 0.012), 0.004, RED, Basis.IDENTITY, "paint")
		b.rbox(Vector3(0.156, 0.371, zc), Vector3(0.100, 0.038, 0.012), 0.004, RED, Basis.IDENTITY, "paint")
		# 奶油腰线与黄铜窗框。
		b.rbox(Vector3(0.157, 0.205, side * 0.1768), Vector3(0.166, 0.005, 0.003), 0.001, CREAM, Basis.IDENTITY, "paint")
		b.rbox(Vector3(0.156, 0.225, side * 0.1768), Vector3(0.104, 0.005, 0.004), 0.0015, "e8bc52", Basis.IDENTITY, "brass")
		b.rbox(Vector3(0.156, 0.351, side * 0.1768), Vector3(0.104, 0.005, 0.004), 0.0015, "e8bc52", Basis.IDENTITY, "brass")
		for px: float in [0.105, 0.207]:
			b.rbox(Vector3(px, 0.288, side * 0.1768), Vector3(0.005, 0.126, 0.004), 0.0015, "e8bc52", Basis.IDENTITY, "brass")
		_side_star(b, 0.156, 0.176, side * 0.1775, 0.016)
	# 驾驶室前墙与后墙（后墙也留小方窗洞）。
	b.rbox(Vector3(0.075, 0.265, 0.0), Vector3(0.014, 0.250, 0.352), 0.004, RED, Basis.IDENTITY, "paint")
	b.rbox(Vector3(0.239, 0.182, 0.0), Vector3(0.014, 0.084, 0.352), 0.004, RED, Basis.IDENTITY, "paint")
	for side: float in [-1.0, 1.0]:
		b.rbox(Vector3(0.239, 0.307, side * 0.136), Vector3(0.014, 0.166, 0.078), 0.004, RED, Basis.IDENTITY, "paint")
	b.rbox(Vector3(0.239, 0.371, 0.0), Vector3(0.014, 0.038, 0.196), 0.004, RED, Basis.IDENTITY, "paint")

	# 驾驶室内锅炉背板、黄铜压力表（无字无数字）、手轮与阀柄。
	b.cyl(Vector3(0.086, 0.248, 0.0), 0.092, 0.012, "8f2329", ROT_Z_TO_X, 32, "paint")
	for side: float in [-1.0, 1.0]:
		b.ring(Vector3(0.093, 0.300, side * 0.034), 0.0155, 0.0115, 0.005, "e7b94e", ROT_Z_TO_X, 22, "brass")
		b.cyl(Vector3(0.0945, 0.300, side * 0.034), 0.0116, 0.003, "fbf0d4", ROT_Z_TO_X, 22, "wood")
		b.rod(Vector3(0.096, 0.300, side * 0.034), Vector3(0.096, 0.307, side * 0.034 + 0.004), 0.0012, "c92c3b", "paint")
	b.torus(Vector3(0.097, 0.244, 0.0), 0.019, 0.0032, "e9bd52", ROT_Z_TO_X, 22, 10, "brass")
	b.rbox(Vector3(0.097, 0.244, 0.0), Vector3(0.004, 0.036, 0.004), 0.0012, "d8a53e", Basis.IDENTITY, "brass")
	b.rbox(Vector3(0.097, 0.244, 0.0), Vector3(0.004, 0.004, 0.036), 0.0012, "d8a53e", Basis.IDENTITY, "brass")
	b.cyl(Vector3(0.099, 0.244, 0.0), 0.0055, 0.007, "f2c968", ROT_Z_TO_X, 14, "brass")
	for side: float in [-1.0, 1.0]:
		b.rod(Vector3(0.092, 0.214, side * 0.042), Vector3(0.102, 0.224, side * 0.048), 0.0022, "e8bc52", "brass")
		b.ball(Vector3(0.103, 0.225, side * 0.049), Vector3(0.0045, 0.0045, 0.0045), "cf2d34", Basis.IDENTITY, 10, 8, "paint")

	# 弧形红车顶：圆弧厚壳 x∈[.054,.258]，外半径 .30、内半径 .285，顶 y=.462，外宽 .366。
	_arch_roof(b, 0.054, 0.258, 0.162, 0.300, 0.285, 0.655, RED)
	# 车顶前后檐口奶油色细包边（沿弧线两端的小横段）。
	for side: float in [-1.0, 1.0]:
		b.rod(Vector3(0.054, 0.399, side * 0.181), Vector3(0.258, 0.399, side * 0.181), 0.0032, "e8bc52", "brass")


static func _arch_roof(b: Batch, x0: float, x1: float, yc: float, rout: float, rin: float, amax: float, hex: String) -> void:
	var segs: int = 16
	for i in segs:
		var a0: float = -amax + 2.0 * amax * float(i) / float(segs)
		var a1: float = -amax + 2.0 * amax * float(i + 1) / float(segs)
		var no0 := Vector3(0.0, cos(a0), sin(a0))
		var no1 := Vector3(0.0, cos(a1), sin(a1))
		# 外表面与内表面。
		var o00 := Vector3(x0, yc + rout * cos(a0), rout * sin(a0))
		var o10 := Vector3(x1, yc + rout * cos(a0), rout * sin(a0))
		var o11 := Vector3(x1, yc + rout * cos(a1), rout * sin(a1))
		var o01 := Vector3(x0, yc + rout * cos(a1), rout * sin(a1))
		b.quad_local(o00, o10, o11, o01, no0, no0, no1, no1, Vector3.ZERO, Basis.IDENTITY, hex, "paint")
		var i00 := Vector3(x0, yc + rin * cos(a0), rin * sin(a0))
		var i10 := Vector3(x1, yc + rin * cos(a0), rin * sin(a0))
		var i11 := Vector3(x1, yc + rin * cos(a1), rin * sin(a1))
		var i01 := Vector3(x0, yc + rin * cos(a1), rin * sin(a1))
		b.quad_local(i00, i10, i11, i01, -no0, -no0, -no1, -no1, Vector3.ZERO, Basis.IDENTITY, hex, "paint")
		# 前后（±X）端面厚边。
		var ex_n0 := Vector3(-1.0, 0.0, 0.0)
		var ex_n1 := Vector3(1.0, 0.0, 0.0)
		b.quad_local(o00, o01, i01, i00, ex_n0, ex_n0, ex_n0, ex_n0, Vector3.ZERO, Basis.IDENTITY, hex, "paint")
		b.quad_local(o10, o11, i11, i10, ex_n1, ex_n1, ex_n1, ex_n1, Vector3.ZERO, Basis.IDENTITY, hex, "paint")
		# 两端檐口封边（仅首尾段）。
		if i == 0:
			var en := Vector3(0.0, -sin(a0), cos(a0))
			b.quad_local(o00, o10, i10, i00, -en, -en, -en, -en, Vector3.ZERO, Basis.IDENTITY, hex, "paint")
		if i == segs - 1:
			var en2 := Vector3(0.0, -sin(a1), cos(a1))
			b.quad_local(o01, o11, i11, i01, en2, en2, en2, en2, Vector3.ZERO, Basis.IDENTITY, hex, "paint")


# ---------------------------------------------------------------------------
# Car1：木积木小房子（常青绿矮边帮车厢）
# ---------------------------------------------------------------------------

static func _tri_gable(b: Batch, half_w: float, y0: float, y_peak: float, zc: float, depth: float, hex: String) -> void:
	var hz: float = depth * 0.5
	var o := Vector3(0.0, 0.0, zc)
	var a := Vector3(-half_w, y0, hz)
	var c := Vector3(half_w, y0, hz)
	var p := Vector3(0.0, y_peak, hz)
	var a2 := Vector3(-half_w, y0, -hz)
	var c2 := Vector3(half_w, y0, -hz)
	var p2 := Vector3(0.0, y_peak, -hz)
	b.emit_tri_local(a, c, p, Vector3.BACK, Vector3.BACK, Vector3.BACK, o, Basis.IDENTITY, hex, "wood")
	b.emit_tri_local(a2, c2, p2, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, o, Basis.IDENTITY, hex, "wood")
	# 两坡侧面外法线。
	var rise: float = y_peak - y0
	var nl := Vector3(-rise, half_w, 0.0).normalized()
	var nr := Vector3(rise, half_w, 0.0).normalized()
	b.quad_local(a2, a, p, p2, nl, nl, nl, nl, o, Basis.IDENTITY, hex, "wood")
	b.quad_local(c2, c, p, p2, nr, nr, nr, nr, o, Basis.IDENTITY, hex, "wood")


static func _window_block(b: Batch, pos: Vector3, rot: Basis) -> void:
	b.rbox(pos, Vector3(0.046, 0.044, 0.010), 0.003, "f6e3bc", rot, "wood")
	b.rbox(pos + rot * Vector3(0, 0, 0.0045), Vector3(0.034, 0.032, 0.005), 0.0015, "2d5361", rot, "paint")
	b.rbox(pos + rot * Vector3(0, 0, 0.007), Vector3(0.004, 0.032, 0.003), 0.0008, "f6e3bc", rot, "wood")
	b.rbox(pos + rot * Vector3(0, 0, 0.007), Vector3(0.034, 0.004, 0.003), 0.0008, "f6e3bc", rot, "wood")


static func _build_car1(b: Batch) -> void:
	_build_chassis(b, [-0.158, 0.158])
	_wagon_boards(b, "2d7d66", 0.168, 0.176)

	# 木积木底座与小屋（块与块之间留 1mm 拼缝，凸显积木拼搭感）。
	b.rbox(Vector3(0.0, 0.138, 0.0), Vector3(0.292, 0.016, 0.208), 0.004, "d8a35c", Basis.IDENTITY, "wood")
	# 四块墙体圆角木块。
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.rbox(Vector3(sx * 0.053, 0.195, sz * 0.041), Vector3(0.105, 0.096, 0.081), 0.004, "f1d7a4", Basis.IDENTITY, "wood")
	# 角柱积木条（蜜糖木色）强调分块。
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.rbox(Vector3(sx * 0.104, 0.195, sz * 0.080), Vector3(0.016, 0.098, 0.016), 0.004, "cf9250", Basis.IDENTITY, "wood")
	# 正面小木门、铜门把与门楣积木。
	b.rbox(Vector3(0.0, 0.179, 0.083), Vector3(0.042, 0.066, 0.010), 0.003, "8a4b2e", Basis.IDENTITY, "wood")
	b.ball(Vector3(0.012, 0.177, 0.089), Vector3(0.0038, 0.0038, 0.0038), "eec25c", Basis.IDENTITY, 10, 8, "brass")
	b.rbox(Vector3(0.0, 0.218, 0.084), Vector3(0.062, 0.016, 0.012), 0.003, "c98345", Basis.IDENTITY, "wood")
	# 前后与两侧积木窗。
	_window_block(b, Vector3(-0.070, 0.190, 0.081), Basis.IDENTITY)
	_window_block(b, Vector3(0.070, 0.190, 0.081), Basis.IDENTITY)
	_window_block(b, Vector3(-0.068, 0.190, -0.081), Basis(Vector3.UP, PI))
	_window_block(b, Vector3(0.068, 0.190, -0.081), Basis(Vector3.UP, PI))
	_window_block(b, Vector3(0.107, 0.190, 0.0), Basis(Vector3.UP, PI * 0.5))
	_window_block(b, Vector3(-0.107, 0.190, 0.0), Basis(Vector3.UP, -PI * 0.5))

	# 前后三角山墙积木（山尖 y=.304）与小圆阁楼窗。
	_tri_gable(b, 0.110, 0.244, 0.304, 0.070, 0.024, "eccb92")
	_tri_gable(b, 0.110, 0.244, 0.304, -0.070, 0.024, "eccb92")
	b.ring(Vector3(0.0, 0.270, 0.083), 0.014, 0.008, 0.005, "f7e6c2", ROT_Y_TO_Z, 20, "wood")
	b.cyl(Vector3(0.0, 0.270, 0.084), 0.0082, 0.004, "2d5361", ROT_Y_TO_Z, 20, "paint")

	# 两片斜坡红屋顶积木 + 屋脊圆木条 + 小烟囱积木。
	var a: float = atan2(0.060, 0.122)
	for side: float in [-1.0, 1.0]:
		# side=-1 左坡（+X 端朝屋脊抬升，倾角 +a）；side=+1 右坡倾角 -a。
		var ang: float = -a if side > 0.0 else a
		var rot := Basis(Vector3.BACK, ang)
		var cpos := Vector3(side * 0.061, 0.274, 0.0) + Vector3(-sin(ang), cos(ang), 0.0) * 0.008
		b.rbox(cpos, Vector3(0.142, 0.016, 0.214), 0.0045, "c93238", rot, "paint")
		b.rbox(cpos + Vector3(0, -0.009, 0), Vector3(0.138, 0.004, 0.210), 0.0015, "f6e5c4", rot, "wood")
	b.rbox(Vector3(0.0, 0.310, 0.0), Vector3(0.024, 0.020, 0.216), 0.006, "b42830", Basis.IDENTITY, "paint")
	b.rbox(Vector3(0.052, 0.288, 0.046), Vector3(0.034, 0.052, 0.034), 0.004, "b84336", Basis.IDENTITY, "wood")
	b.rbox(Vector3(0.052, 0.317, 0.046), Vector3(0.042, 0.012, 0.042), 0.003, "f6e6c8", Basis.IDENTITY, "wood")

	# 车位前后空当散放两块小木积木（一块圆角方积木、一根圆柱积木），稳放底板 y=.13 上。
	b.rbox(Vector3(-0.198, 0.150, -0.105), Vector3(0.038, 0.040, 0.038), 0.006, "3c8f78", Basis(Vector3.UP, 0.22), "wood")
	b.cyl(Vector3(0.198, 0.150, -0.104), 0.020, 0.040, "d9933b", Basis.IDENTITY, 20, "wood")
	b.cyl(Vector3(0.198, 0.171, -0.104), 0.0205, 0.003, "f6e6c8", Basis.IDENTITY, 20, "wood")


# ---------------------------------------------------------------------------
# Car2：迷你礼物（蜂蜜金矮边帮车厢）
# ---------------------------------------------------------------------------

static func _gift(b: Batch, cx: float, cz: float, base_y: float, size: Vector3, yaw: float, box_hex: String, rib_hex: String) -> void:
	var rot := Basis(Vector3.UP, yaw)
	var center := Vector3(cx, base_y + size.y * 0.5, cz)
	b.rbox(center, size, minf(size.x, minf(size.y, size.z)) * 0.16, box_hex, rot, "paint")
	var rw: float = minf(size.x, size.z) * 0.19
	# 两条十字交叉包装带：薄板略大于盒身，四面与顶面一次包全。
	b.rbox(center, Vector3(size.x + 0.003, size.y + 0.003, rw), 0.002, rib_hex, rot, "paint")
	b.rbox(center, Vector3(rw, size.y + 0.003, size.z + 0.003), 0.002, rib_hex, rot, "paint")
	# 顶面蝴蝶结：两枚斜放缎带环 + 中心结 + 两条小飘带。
	var top_y: float = size.y * 0.5 + 0.004
	for s: float in [-1.0, 1.0]:
		var loop_off: Vector3 = rot * Vector3(s * size.x * 0.14, top_y + 0.005, 0.0)
		var loop_rot: Basis = rot * Basis(Vector3.BACK, -s * 0.46)
		b.ball(center + loop_off, Vector3(size.x * 0.14, 0.0085, size.z * 0.085), rib_hex, loop_rot, 14, 10, "paint")
		var tail_off: Vector3 = rot * Vector3(s * size.x * 0.10, top_y - 0.001, size.z * 0.09)
		b.rbox(center + tail_off, Vector3(size.x * 0.10, 0.003, size.z * 0.13), 0.001, rib_hex, rot * Basis(Vector3.UP, s * 0.35), "paint")
	b.ball(center + Vector3(0, top_y + 0.006, 0), Vector3(0.0075, 0.0065, 0.0075), rib_hex, rot, 12, 8, "brass")


static func _build_car2(b: Batch) -> void:
	_build_chassis(b, [-0.158, 0.158])
	_wagon_boards(b, "d89733", 0.166, 0.176)
	# 六只错落摆放的迷你礼盒 + 两枚小叠件，脚印互不重叠，整体顶高约 .298。
	_gift(b, -0.135, -0.055, 0.13, Vector3(0.12, 0.095, 0.12), 0.06, "c8303e", "f8e9c9")
	_gift(b, 0.005, -0.065, 0.13, Vector3(0.13, 0.100, 0.12), -0.05, "27755e", "e8b647")
	_gift(b, 0.145, -0.045, 0.13, Vector3(0.11, 0.080, 0.11), 0.12, "f6e6c8", "cf3340")
	_gift(b, -0.145, 0.085, 0.13, Vector3(0.10, 0.062, 0.09), -0.10, "2a83a8", "f8e9c9")
	_gift(b, -0.015, 0.080, 0.13, Vector3(0.105, 0.072, 0.10), 0.08, "a84568", "e8b647")
	_gift(b, 0.120, 0.095, 0.13, Vector3(0.085, 0.068, 0.08), -0.14, "e7c58e", "27755e")
	# 叠放在后排两盒上的小礼盒（y=.225 / .230 起）。
	_gift(b, -0.130, -0.052, 0.228, Vector3(0.068, 0.054, 0.064), -0.24, "f6e6c8", "c8303e")
	_gift(b, 0.012, -0.066, 0.233, Vector3(0.060, 0.048, 0.058), 0.30, "c95b4b", "f8e9c9")


# ---------------------------------------------------------------------------
# Car3：原创木雕小兔与小熊玩偶（赤陶橘矮边帮车厢）
# ---------------------------------------------------------------------------

static func _doll(b: Batch, px: float, pz: float, yaw: float, is_bunny: bool, fur_hex: String, inner_hex: String, collar_hex: String) -> void:
	var rb := Basis(Vector3.UP, yaw)
	var o := Vector3(px, 0.13, pz)
	var belly_hex := "f7e7cb"
	# 圆木底座与身体、肚皮贴片。
	b.ball(o + rb * Vector3(0, 0.013, 0), Vector3(0.034, 0.014, 0.030), fur_hex, rb, 18, 10, "wood")
	b.ball(o + rb * Vector3(0, 0.042, 0), Vector3(0.033, 0.038, 0.029), fur_hex, rb, 20, 12, "wood")
	b.ball(o + rb * Vector3(0, 0.043, 0.024), Vector3(0.020, 0.024, 0.009), belly_hex, rb, 16, 10, "wood")
	# 坐姿小脚与掌心木垫。
	for s: float in [-1.0, 1.0]:
		b.ball(o + rb * Vector3(s * 0.021, 0.012, 0.025), Vector3(0.012, 0.011, 0.017), fur_hex, rb, 14, 10, "wood")
		b.ball(o + rb * Vector3(s * 0.021, 0.012, 0.0395), Vector3(0.0065, 0.006, 0.003), inner_hex, rb, 12, 8, "wood")
	# 木雕小手臂（自然抱拢向前）。
	for s: float in [-1.0, 1.0]:
		b.limb(o + rb * Vector3(s * 0.029, 0.060, 0.004), o + rb * Vector3(s * 0.021, 0.035, 0.026), 0.0095, fur_hex, "wood")
	# 圆木脑袋。
	var hc := Vector3(0.0, 0.098, 0.003)
	b.ball(o + rb * hc, Vector3(0.033, 0.031, 0.030), fur_hex, rb, 22, 14, "wood")
	# 黑豆木眼（精确落在球面上略微内嵌，不悬空）。
	for s: float in [-1.0, 1.0]:
		var ex: float = s * 0.012
		var ey: float = 0.104
		var surf_z: float = hc.z + 0.030 * sqrt(maxf(0.05, 1.0 - pow(ex / 0.033, 2.0) - pow((ey - hc.y) / 0.031, 2.0)))
		b.ball(o + rb * Vector3(ex, ey, surf_z - 0.001), Vector3(0.0038, 0.0040, 0.0032), "3b2620", rb, 12, 8, "dark")
	if is_bunny:
		# 长椭圆木雕垂耳/立耳，向外微撇，内侧浅粉木色耳窝。
		for s: float in [-1.0, 1.0]:
			# Basis(Vector3.BACK, +a) 把 +Y 转向 -X，故右耳(s=+1)取负角外撇。
			var ear_rot: Basis = rb * Basis(Vector3.BACK, -s * 0.17)
			var ear_c: Vector3 = o + rb * Vector3(s * 0.015, 0.146, -0.001)
			b.ball(ear_c, Vector3(0.0105, 0.031, 0.0075), fur_hex, ear_rot, 14, 10, "wood")
			b.ball(ear_c + ear_rot * Vector3(0, 0.002, 0.0052), Vector3(0.0055, 0.021, 0.0035), inner_hex, ear_rot, 12, 8, "wood")
		# 两团圆木腮帮与小木鼻。
		for s: float in [-1.0, 1.0]:
			b.ball(o + rb * Vector3(s * 0.0065, 0.089, 0.028), Vector3(0.0085, 0.0075, 0.007), belly_hex, rb, 14, 10, "wood")
		b.ball(o + rb * Vector3(0.0, 0.094, 0.0345), Vector3(0.0036, 0.0028, 0.0026), "b65b52", rb, 12, 8, "paint")
	else:
		# 圆耳小熊与椭圆口鼻、深胡桃木鼻头。
		for s: float in [-1.0, 1.0]:
			b.ball(o + rb * Vector3(s * 0.026, 0.121, 0.001), Vector3(0.0125, 0.0125, 0.0075), fur_hex, rb, 14, 10, "wood")
			b.ball(o + rb * Vector3(s * 0.026, 0.121, 0.007), Vector3(0.0068, 0.0068, 0.0035), inner_hex, rb, 12, 8, "wood")
		b.ball(o + rb * Vector3(0.0, 0.089, 0.029), Vector3(0.015, 0.011, 0.010), belly_hex, rb, 16, 10, "wood")
		b.ball(o + rb * Vector3(0.0, 0.094, 0.0385), Vector3(0.0048, 0.0036, 0.003), "3b2620", rb, 12, 8, "dark")
	# 木刻小项圈与黄铜铃铛。
	b.ring(o + rb * Vector3(0.0, 0.069, 0.0), 0.025, 0.019, 0.009, collar_hex, Basis.IDENTITY, 22, "paint")
	b.ball(o + rb * Vector3(0.0, 0.061, 0.028), Vector3(0.0062, 0.0062, 0.0062), "eec25a", Basis.IDENTITY, 12, 8, "brass")


static func _build_car3(b: Batch) -> void:
	_build_chassis(b, [-0.158, 0.158])
	_wagon_boards(b, "c65b44", 0.168, 0.176)
	# 四只原创木雕玩偶沿 X 排开、微错 Z 与朝向，镜头从 +Z 看过去四张脸都不互挡。
	_doll(b, -0.148, -0.006, 0.10, true, "f2dfc2", "e7a598", "2d7d66")
	_doll(b, -0.049, 0.010, 0.04, false, "c4884d", "e3b47c", "cf2d34")
	_doll(b, 0.049, -0.008, -0.05, true, "d9a46b", "f4dfc2", "c92c3b")
	_doll(b, 0.148, 0.008, -0.11, false, "965a34", "d9a871", "2a7d68")


# ---------------------------------------------------------------------------
# Car4：空座留给 Yesbi（浆果红 / 湖蓝可切换车身）
# 地板坐面上沿 y=.13，内部净空 x∈[-.241,.241]、z∈[-.170,+.170] 完全平整无障碍。
# 前后栏顶 .192（木盖顶 .197 ≤ .205），远侧栏顶 .186（木盖顶 .190），近侧(+Z)栏顶仅 .142 极低不挡人。
# ---------------------------------------------------------------------------

static func _build_car4_details(b: Batch) -> void:
	_build_chassis(b, [-0.158, 0.158])
	# 顶盖枫木条与铜饰不随车身换色（放在 Details，保持木色与金铜原色）。
	b.rbox(Vector3(0.0, 0.189, -0.176), Vector3(0.512, 0.008, 0.016), 0.003, "e8bc7c", Basis.IDENTITY, "wood")
	for end_s: float in [-1.0, 1.0]:
		b.rbox(Vector3(end_s * 0.248, 0.194, 0.0), Vector3(0.018, 0.007, 0.350), 0.003, "e8bc7c", Basis.IDENTITY, "wood")
	# 前后栏内沿奶油细压线（贴在地板上方一点点，不侵入坐面净空：放在栏板内侧面顶部下方）。
	for end_s: float in [-1.0, 1.0]:
		b.rbox(Vector3(end_s * 0.2405, 0.184, 0.0), Vector3(0.002, 0.004, 0.30), 0.0008, "f7e7c5", Basis.IDENTITY, "paint")
	# 远侧外表面金铜小星与铜铆钉；近侧低矮栏只放小铜钉，不加高任何构件。
	_side_star(b, 0.0, 0.162, -0.183, 0.014)
	for rx: float in [-0.20, -0.10, 0.0, 0.10, 0.20]:
		b.ball(Vector3(rx, 0.134, 0.1823), Vector3(0.0028, 0.0028, 0.0018), "e9be5c", Basis.IDENTITY, 10, 6, "brass")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.ball(Vector3(sx * 0.244, 0.197, sz * 0.174), Vector3(0.0045, 0.0035, 0.0045), "e8ba52", Basis.IDENTITY, 10, 8, "brass")


static func _build_car4_paint(b: Batch) -> void:
	# 仅车身漆面板进入 BodyPaint 网格；材质只给亮度倍率，由浆果红/湖蓝材质 albedo 着色。
	b.rbox(Vector3(0.0, 0.134, 0.176), Vector3(0.510, 0.016, 0.012), 0.0045, "ffffff", Basis.IDENTITY, "paint")
	b.rbox(Vector3(0.0, 0.156, -0.176), Vector3(0.510, 0.060, 0.012), 0.0045, "ffffff", Basis.IDENTITY, "paint")
	for end_s: float in [-1.0, 1.0]:
		b.rbox(Vector3(end_s * 0.248, 0.159, 0.0), Vector3(0.014, 0.066, 0.340), 0.0045, "ffffff", Basis.IDENTITY, "paint")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.rbox(Vector3(sx * 0.244, 0.159, sz * 0.174), Vector3(0.022, 0.066, 0.022), 0.007, "ffffff", Basis.IDENTITY, "paint")
