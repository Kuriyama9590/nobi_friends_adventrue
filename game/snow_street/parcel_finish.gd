extends RefCounted
## 可回收旧绿纸包的静态节日美术层（圣诞小屋 Banban 旧纸包）。
## 由外部在 mp_parcel_box 建成后调用一次：dress(p, art, bottom, lid, ribbon)。
## p 为外部传入的 tale_presents 预加载脚本；本文件不反向 preload、不新建材质体系、无文字与动态逻辑。
## 层级约定：
## - bottom/BoxBottom/Wrap（命名 Wrap，仅挂 bottom）：盒身四面酒红金边缎带 + 随绑带的小纸签，
##   外部解绑时与 lid/Ribbon 同步控制 Wrap.visible 即可整组隐藏。
## - ribbon（即 lid/Ribbon）：仅补左右盖裙酒红金边桥接带，沿用外部已有的 rib.visible 与松结位移。
## - bottom / lid 直属：纸面压边、折角、雪花与松枝，不随解绑消失；背面黄歪星、铃铛、蝴蝶结与尾带均保留。

const WINE := "8f2434"
const GOLD := "e8b94c"
const CREAM := "f4dfb4"
const FOLD_GREEN := "2a7862"


static func dress(p, art, bottom: Node3D, lid: Node3D, ribbon: Node3D) -> void:
	if p == null or art == null or bottom == null or lid == null or ribbon == null:
		return
	if bottom.has_node("Wrap"):
		return

	# --- 下盖直属：纸面压边与折角（避开正面中心绑带与背面黄星） ---
	_box4_band(bottom, art, p, GOLD, 0.0835, 0.0020, 0.36, 0.15, 0.0008, 0.0754, 0.1804)

	# 左下折角露出纸背乳白内衬，右下为小一号绿纸折片
	var cream_ear := _tri_mesh(
		Vector3(-0.1795, -0.084, 0.0756),
		Vector3(-0.147, -0.1145, 0.0756),
		Vector3(-0.1795, -0.1145, 0.0756)
	)
	art.mesh_at(bottom, cream_ear, Vector3.ZERO, Vector3.ONE, CREAM)
	var green_ear := _tri_mesh(
		Vector3(0.1795, -0.092, 0.0756),
		Vector3(0.153, -0.1145, 0.0756),
		Vector3(0.1795, -0.1145, 0.0756)
	)
	art.mesh_at(bottom, green_ear, Vector3.ZERO, Vector3.ONE, FOLD_GREEN)

	# 正面乳白主雪花（右）+ 金小星点与乳白松枝金果（左），中间留出干净纸面
	var flake_mesh := _snow_mesh()
	var front_flake: MeshInstance3D = art.mesh_at(bottom, flake_mesh, Vector3(0.100, 0.012, 0.0766), Vector3.ONE * 0.024, CREAM)
	front_flake.rotation = Vector3(0.0, 0.0, 0.18)
	p._star(art, bottom, Vector3(0.134, -0.046, 0.0766), 0.019, 0.0014, GOLD, -0.22)

	var sprig: MeshInstance3D = art.mesh_at(bottom, _sprig_mesh(), Vector3(-0.084, -0.026, 0.0766), Vector3.ONE * 0.044, CREAM)
	sprig.rotation = Vector3(0.0, 0.0, 0.34)
	p._ball(art, bottom, Vector3(-0.074, -0.002, 0.0772), Vector3(0.0072, 0.0072, 0.0036), GOLD)
	p._ball(art, bottom, Vector3(-0.067, -0.014, 0.0772), Vector3(0.0072, 0.0072, 0.0036), GOLD)

	# --- Wrap：仅挂 bottom，外部随松结控制 visible ---
	var wrap := Node3D.new()
	wrap.name = "Wrap"
	bottom.add_child(wrap)

	# 四面竖向穿盒缎带：金底略宽作镶边，酒红带面叠于其上（上端 y=0.0875 接住盖裙下沿 y≈0.088）
	# 背面 x=0 金底带宽 0.035（左右缘 ±0.0175），距背面黄星最右尖（x≈-0.0233）留 5.8mm 净距、酒红面留 >10mm。
	var seg_h := 0.202
	var seg_y := -0.0135
	for s in [-1.0, 1.0]:
		p._box(art, wrap, Vector3(0.0, seg_y, s * 0.0759), Vector3(0.035, seg_h, 0.0018), GOLD)
		p._box(art, wrap, Vector3(0.0, seg_y, s * 0.0776), Vector3(0.026, seg_h, 0.0020), WINE)
		p._box(art, wrap, Vector3(s * 0.1809, seg_y, 0.0), Vector3(0.0018, seg_h, 0.035), GOLD)
		p._box(art, wrap, Vector3(s * 0.1826, seg_y, 0.0), Vector3(0.0020, seg_h, 0.026), WINE)

	# 无字小纸签：系在正面酒红带上沿右侧，纸签整体在带面之上避免穿插
	p._box(art, wrap, Vector3(0.02015, 0.0790, 0.0798), Vector3(0.0245, 0.0016, 0.0016), GOLD, Vector3(0.0, 0.0, -0.57))
	p._ball(art, wrap, Vector3(0.010, 0.0855, 0.0796), Vector3(0.004, 0.004, 0.004), GOLD)
	p._box(art, wrap, Vector3(0.036, 0.050, 0.0798), Vector3(0.032, 0.048, 0.0016), CREAM, Vector3(0.0, 0.0, 0.24))
	p._star(art, wrap, Vector3(0.0367, 0.0471, 0.0812), 0.015, 0.0010, WINE, 0.10)

	# --- lid 直属：上盖内收金压线与两点扁平小饰（避开红带十字、蝴蝶结与尾带） ---
	p._box(art, lid, Vector3(0.0, 0.0265, 0.072), Vector3(0.3558, 0.0008, 0.0018), GOLD)
	p._box(art, lid, Vector3(0.0, 0.0265, -0.072), Vector3(0.3558, 0.0008, 0.0018), GOLD)
	p._box(art, lid, Vector3(0.177, 0.0265, 0.0), Vector3(0.0018, 0.0008, 0.1422), GOLD)
	p._box(art, lid, Vector3(-0.177, 0.0265, 0.0), Vector3(0.0018, 0.0008, 0.1422), GOLD)

	var lid_flake: MeshInstance3D = art.mesh_at(lid, flake_mesh, Vector3(-0.128, 0.0266, -0.034), Vector3.ONE * 0.016, CREAM)
	lid_flake.rotation = Vector3(-PI * 0.5, 0.0, 0.2)
	var lid_star = p._star(art, lid, Vector3(0.132, 0.0269, 0.032), 0.026, 0.0014, GOLD, 0.0)
	lid_star.rotation = Vector3(-PI * 0.5, 0.0, 0.28)

	# --- ribbon（lid 下的原 Ribbon）：补齐左右盖裙的竖向缎带，随原绑带一起隐藏/松脱 ---
	# ribbon 在 lid 局部原点；盖裙外侧 x=±0.189，局部 y=-0.005 高 0.046 与原前后红带一致。
	for s in [-1.0, 1.0]:
		p._box(art, ribbon, Vector3(s * 0.1899, -0.005, 0.0), Vector3(0.0018, 0.046, 0.035), GOLD)
		p._box(art, ribbon, Vector3(s * 0.1916, -0.005, 0.0), Vector3(0.0020, 0.046, 0.026), WINE)


static func _box4_band(parent: Node3D, art, p, hex: String, y: float, h: float, w: float, d: float, thick: float, z_off: float, x_off: float) -> void:
	p._box(art, parent, Vector3(0.0, y, z_off), Vector3(w, h, thick), hex)
	p._box(art, parent, Vector3(0.0, y, -z_off), Vector3(w, h, thick), hex)
	p._box(art, parent, Vector3(x_off, y, 0.0), Vector3(thick, h, d), hex)
	p._box(art, parent, Vector3(-x_off, y, 0.0), Vector3(thick, h, d), hex)


static func _push_tri(vs: PackedVector3Array, ns: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	# 与 life_art 默认 cull_back 匹配：正面满足 (b-a).cross(c-a).dot(n) < 0
	if (b - a).cross(c - a).dot(n) > 0.0:
		vs.append(a)
		vs.append(c)
		vs.append(b)
	else:
		vs.append(a)
		vs.append(b)
		vs.append(c)
	for k in 3:
		ns.append(n)


static func _commit(vs: PackedVector3Array, ns: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = ns
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


static func _tri_mesh(a: Vector3, b: Vector3, c: Vector3) -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	_push_tri(vs, ns, a, b, c, Vector3(0.0, 0.0, 1.0))
	return _commit(vs, ns)


static func _bar2d(vs: PackedVector3Array, ns: PackedVector3Array, p0: Vector2, p1: Vector2, hw: float) -> void:
	var dir := (p1 - p0).normalized()
	var perp := Vector2(-dir.y, dir.x) * hw
	var n := Vector3(0.0, 0.0, 1.0)
	var a := Vector3(p0.x - perp.x, p0.y - perp.y, 0.0)
	var b := Vector3(p0.x + perp.x, p0.y + perp.y, 0.0)
	var c := Vector3(p1.x + perp.x, p1.y + perp.y, 0.0)
	var d := Vector3(p1.x - perp.x, p1.y - perp.y, 0.0)
	_push_tri(vs, ns, a, b, c, n)
	_push_tri(vs, ns, a, c, d, n)


static func _snow_mesh() -> ArrayMesh:
	# 单位半径 1 的六角雪花，局部 XY 平面朝 +Z，调用方按半径缩放
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	for k in 6:
		var a := TAU * float(k) / 6.0
		var u := Vector2(cos(a), sin(a))
		var v := Vector2(-u.y, u.x)
		_bar2d(vs, ns, u * 0.10, u * 1.0, 0.065)
		var joint := u * 0.56
		_bar2d(vs, ns, joint, u * 0.82 + v * 0.24, 0.048)
		_bar2d(vs, ns, joint, u * 0.82 - v * 0.24, 0.048)
	return _commit(vs, ns)


static func _sprig_mesh() -> ArrayMesh:
	# 局部底端为原点、沿 +Y 生长的松枝，长度约 1.1，调用方统一缩放
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	_bar2d(vs, ns, Vector2(0.0, 0.0), Vector2(0.0, 1.0), 0.032)
	for y in [0.20, 0.37, 0.54, 0.70]:
		var reach: float = 0.32 - float(y) * 0.16
		_bar2d(vs, ns, Vector2(0.0, float(y)), Vector2(-reach, float(y) + 0.22), 0.028)
		_bar2d(vs, ns, Vector2(0.0, float(y)), Vector2(reach, float(y) + 0.22), 0.028)
	_bar2d(vs, ns, Vector2(0.0, 0.86), Vector2(0.0, 1.10), 0.026)
	return _commit(vs, ns)
