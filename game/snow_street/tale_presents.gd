extends RefCounted
## 12 月 25 日圣诞早晨舞台调度：床边倒靴、窗前星孔吐司、树下袜子照片、拆礼盒与手风琴相册。
## 入口：tale_stage.gd 的 christmas(d) 委托 static func paint(s, d)。
## 只摆放镜头内演员与道具，不改角色模型与服装，不动导演/存档状态；s.low（精简动效）时收敛到完成态。

const Gifts = preload("res://snow_street/christmas_gifts.gd")
const Snacks = preload("res://snow_street/tale_snacks.gd")
const Cast = preload("res://nobi_study/friend_models.gd")
const Bed = preload("res://snow_street/bed_frame.gd")

const CASE_POS := [Vector3(3.68, 1.66, 8.76), Vector3(8.85, 0.45, 3.03)]
const CARD_W := 0.30
const CARD_H := CARD_W * 288.0 / 512.0
const HOLE_CY := 0.012

static var _star_mesh: ArrayMesh = null


# ---------------------------------------------------------------------------
# 造型构件（仅首次创建缓存节点时执行；全部经 art.mesh_at 复用材质与 unshaded 着色）
# ---------------------------------------------------------------------------

static func _box(art, parent: Node3D, pos: Vector3, size: Vector3, hex: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm = BoxMesh.new()
	bm.size = size
	var n: MeshInstance3D = art.mesh_at(parent, bm, pos, Vector3.ONE, hex)
	n.rotation = rot
	return n


static func _ball(art, parent: Node3D, pos: Vector3, size: Vector3, hex: String) -> MeshInstance3D:
	return art.mesh_at(parent, art.unit, pos, size, hex)


static func _cyl(art, parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, hex: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cm = CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 24
	var n: MeshInstance3D = art.mesh_at(parent, cm, pos, Vector3.ONE, hex)
	n.rotation = rot
	return n


static func _torus(art, parent: Node3D, pos: Vector3, r_in: float, r_out: float, hex: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var tm = TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 24
	tm.ring_segments = 8
	var n: MeshInstance3D = art.mesh_at(parent, tm, pos, Vector3.ONE, hex)
	n.rotation = rot
	return n


static func _push_tri(vs: PackedVector3Array, ns: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	# life_art 材质默认 cull_back，正面满足 (b-a).cross(c-a).dot(n) < 0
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


static func _unit_star_mesh() -> ArrayMesh:
	if _star_mesh != null:
		return _star_mesh
	var poly := PackedVector2Array()
	for k in 10:
		var a = PI * 0.5 + TAU * float(k) / 10.0
		var r = 1.0 if k % 2 == 0 else 0.52
		poly.append(Vector2(cos(a), sin(a)) * r)
	var tris = Geometry2D.triangulate_polygon(poly)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	for k in range(0, tris.size(), 3):
		var p0 = Vector3(poly[tris[k]].x, poly[tris[k]].y, 0.5)
		var p1 = Vector3(poly[tris[k + 1]].x, poly[tris[k + 1]].y, 0.5)
		var p2 = Vector3(poly[tris[k + 2]].x, poly[tris[k + 2]].y, 0.5)
		_push_tri(vs, ns, p0, p1, p2, Vector3(0, 0, 1))
		_push_tri(vs, ns, Vector3(p0.x, p0.y, -0.5), Vector3(p1.x, p1.y, -0.5), Vector3(p2.x, p2.y, -0.5), Vector3(0, 0, -1))
	for i in poly.size():
		var p = poly[i]
		var q = poly[(i + 1) % poly.size()]
		var nn = Vector3(p.y - q.y, q.x - p.x, 0.0).normalized()
		var mid = (p + q) * 0.5
		if nn.x * mid.x + nn.y * mid.y < 0.0:
			nn = -nn
		_push_tri(vs, ns, Vector3(p.x, p.y, 0.5), Vector3(q.x, q.y, 0.5), Vector3(q.x, q.y, -0.5), nn)
		_push_tri(vs, ns, Vector3(p.x, p.y, 0.5), Vector3(q.x, q.y, -0.5), Vector3(p.x, p.y, -0.5), nn)
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = ns
	var am = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_star_mesh = am
	return am


static func _star(art, parent: Node3D, pos: Vector3, width: float, thick: float, hex: String, rot_z: float = 0.0) -> MeshInstance3D:
	var r = width / 1.902113
	var n: MeshInstance3D = art.mesh_at(parent, _unit_star_mesh(), pos, Vector3(r, r, thick), hex)
	n.rotation.z = rot_z
	return n


static func _card_shell(art, keepsake, img_w: float, img_h: float, tex: Texture2D, borderless: bool) -> Node3D:
	var root = Node3D.new()
	if borderless:
		_box(art, root, Vector3(0.0, 0.0, -0.0040), Vector3(img_w - 0.0004, img_h - 0.0004, 0.005), "f7e7c6")
	else:
		_box(art, root, Vector3(0.0, 0.0, -0.0040), Vector3(img_w + 0.018, img_h + 0.018, 0.005), "fff2d4")
		_star(art, root, Vector3(-img_w * 0.3, 0.016, -0.0074), 0.034, 0.0012, "cf4a4d", 0.18)
		_box(art, root, Vector3(0.022, 0.022, -0.0074), Vector3(img_w * 0.42, 0.006, 0.0012), "b98a63")
		_box(art, root, Vector3(0.008, -0.008, -0.0074), Vector3(img_w * 0.32, 0.006, 0.0012), "c69b74")
	var front = Node3D.new()
	front.name = "Front"
	front.position = Vector3.ZERO
	root.add_child(front)
	keepsake.stamp(front, Vector2(img_w, img_h), tex)
	return root


static func _wing_panel(art, parent: Node3D) -> void:
	# 在折翼铰链子节点内，翼片沿父节点 +X 延伸 w_leaf 宽
	var w_leaf = 0.16
	_box(art, parent, Vector3(w_leaf * 0.5, 0.0, 0.0), Vector3(w_leaf, 0.244, 0.004), "f8ecd2")
	_box(art, parent, Vector3(w_leaf - 0.004, -0.108, -0.0028), Vector3(0.018, 0.028, 0.003), "2b6e5b")
	_box(art, parent, Vector3(w_leaf + 0.012, -0.02, 0.0), Vector3(0.03, 0.04, 0.01), "d6484a")


static func _make_custom(art, keepsake, key: String) -> Node3D:
	var root = Node3D.new()
	if key.begins_with("mp_peg"):
		_box(art, root, Vector3.ZERO, Vector3(0.018, 0.055, 0.026), "d9a86b")
		return root
	if key.begins_with("mp_pc"):
		_box(art, root, Vector3.ZERO, Vector3(0.118, 0.088, 0.004), "fff6df")
		_box(art, root, Vector3(0.0, -0.012, -0.0026), Vector3(0.096, 0.056, 0.0014), "e8c99a")
		return root

	match key:
		"mp_boot_foot", "mp_boot_hand":
			_box(art, root, Vector3(0.0, 0.016, 0.032), Vector3(0.118, 0.032, 0.252), "5b2c26")
			_ball(art, root, Vector3(0.0, 0.068, 0.035), Vector3(0.118, 0.105, 0.24), "984639")
			_ball(art, root, Vector3(0.0, 0.06, 0.112), Vector3(0.114, 0.088, 0.12), "b35a45")
			_cyl(art, root, Vector3(0.0, 0.132, -0.012), 0.054, 0.058, 0.13, "984639")
			_torus(art, root, Vector3(0.0, 0.194, -0.012), 0.048, 0.064, "fff1d2", Vector3(PI * 0.5, 0, 0))
			_cyl(art, root, Vector3(0.0, 0.188, -0.012), 0.048, 0.048, 0.008, "3b211c")
			for j in 3:
				_ball(art, root, Vector3(0.0, 0.105 + j * 0.028, 0.044 - j * 0.008), Vector3(0.018, 0.012, 0.012), "ffe6b8")
		"mp_sock":
			_ball(art, root, Vector3(0.0, -0.012, 0.04), Vector3(0.074, 0.056, 0.16), "fff0d2")
			_ball(art, root, Vector3(0.0, 0.026, -0.026), Vector3(0.07, 0.09, 0.066), "d24144")
			_ball(art, root, Vector3(0.0, 0.062, -0.026), Vector3(0.074, 0.024, 0.07), "fff0d2")
			_ball(art, root, Vector3(0.0, -0.014, 0.098), Vector3(0.072, 0.054, 0.05), "d24144")
			_box(art, root, Vector3(0.0, 0.006, -0.026), Vector3(0.072, 0.012, 0.068), "fff0d2")
		"mp_mug":
			_cyl(art, root, Vector3(0.0, 0.04, 0.0), 0.042, 0.038, 0.08, "fff4d8")
			_cyl(art, root, Vector3(0.0, 0.081, 0.0), 0.038, 0.038, 0.003, "6d4429")
			_torus(art, root, Vector3(0.044, 0.042, 0.0), 0.016, 0.026, "fff4d8", Vector3(0, PI * 0.5, 0))
			_torus(art, root, Vector3(0.0, 0.018, 0.0), 0.039, 0.044, "4f8ea8", Vector3(PI * 0.5, 0, 0))
		"mp_knife":
			_box(art, root, Vector3(0.0, 0.0, -0.048), Vector3(0.022, 0.022, 0.095), "a34b3e")
			_box(art, root, Vector3(0.0, 0.0, 0.045), Vector3(0.034, 0.005, 0.105), "f4efe2")
			_ball(art, root, Vector3(0.0, 0.0, 0.096), Vector3(0.034, 0.005, 0.026), "f4efe2")
			_box(art, root, Vector3(0.0, 0.0032, 0.05), Vector3(0.018, 0.0015, 0.055), "e0565e")
		"mp_scissors":
			_box(art, root, Vector3(-0.016, 0.0, 0.04), Vector3(0.012, 0.005, 0.11), "e8e4da", Vector3(0, 0.26, 0))
			_box(art, root, Vector3(0.016, 0.004, 0.04), Vector3(0.012, 0.005, 0.11), "dcd7cb", Vector3(0, -0.26, 0))
			_torus(art, root, Vector3(-0.03, 0.0, -0.05), 0.016, 0.026, "c84345")
			_torus(art, root, Vector3(0.03, 0.004, -0.05), 0.016, 0.026, "c84345")
		"mp_seat_cushion":
			_cyl(art, root, Vector3(0.0, 0.035, 0.0), 0.32, 0.33, 0.07, "d96462")
			_torus(art, root, Vector3(0.0, 0.07, 0.0), 0.26, 0.3, "f8e4c4", Vector3(PI * 0.5, 0, 0))
		"mp_stool":
			_cyl(art, root, Vector3(0.0, 0.25, 0.0), 0.23, 0.23, 0.05, "b97c4b")
			_torus(art, root, Vector3(0.0, 0.25, 0.0), 0.222, 0.236, "cf4344", Vector3(PI * 0.5, 0, 0))
			for k in 4:
				var a = TAU * float(k) / 4.0 + PI * 0.25
				_cyl(art, root, Vector3(cos(a) * 0.145, 0.115, sin(a) * 0.145), 0.024, 0.028, 0.23, "8d5a36", Vector3(sin(a) * 0.12, 0, -cos(a) * 0.12))
		"mp_tray":
			_cyl(art, root, Vector3.ZERO, 0.255, 0.235, 0.02, "fff4d8")
			_torus(art, root, Vector3(0.0, 0.006, 0.0), 0.242, 0.258, "c84243")
		"mp_sock_line":
			_box(art, root, Vector3.ZERO, Vector3(1.9, 0.008, 0.008), "a33d3f")
			_ball(art, root, Vector3(-0.95, 0.0, 0.0), Vector3(0.026, 0.026, 0.026), "f2c46b")
			_ball(art, root, Vector3(0.95, 0.0, 0.0), Vector3(0.026, 0.026, 0.026), "f2c46b")
		"mp_scorch":
			_ball(art, root, Vector3(0.0, 0.0, 0.0), Vector3(0.082, 0.062, 0.0014), "a8653c")
			_ball(art, root, Vector3(0.03, -0.02, 0.0), Vector3(0.05, 0.04, 0.0014), "b97744")
		"mp_fifth":
			var st = Node3D.new()
			st.name = "Body"
			root.add_child(st)
			Gifts.add_prop(art, st, "stocking")
			var bulge = Node3D.new()
			bulge.name = "Bulge"
			root.add_child(bulge)
			_ball(art, bulge, Vector3(0.008, -0.028, 0.032), Vector3(0.19, 0.17, 0.12), "cf3941")
			_ball(art, bulge, Vector3(-0.06, -0.12, 0.028), Vector3(0.11, 0.075, 0.09), "cf3941")
			var peek = Node3D.new()
			peek.name = "Peek"
			root.add_child(peek)
			_box(art, peek, Vector3(0.012, 0.205, 0.0), Vector3(0.125, 0.11, 0.08), "246e59", Vector3(0.08, 0.2, -0.22))
			_star(art, peek, Vector3(0.016, 0.208, 0.043), 0.046, 0.004, "f4c65e", -0.38)
			_box(art, peek, Vector3(0.012, 0.206, 0.042), Vector3(0.014, 0.106, 0.006), "c94343", Vector3(0.08, 0, -0.22))
		"mp_quilt_tuck", "mp_quilt_tuck2":
			_ball(art, root, Vector3(0.0, 0.0, 0.0), Vector3(0.86, 0.27, 0.76), "f8e8c8")
			_ball(art, root, Vector3(-0.16, 0.02, -0.08), Vector3(0.5, 0.24, 0.56), "fbf0da")
			_ball(art, root, Vector3(0.22, 0.015, 0.08), Vector3(0.44, 0.21, 0.48), "f4dfc0")
			_box(art, root, Vector3(0.0, 0.114, 0.12), Vector3(0.6, 0.016, 0.08), "d96d6b", Vector3(0, 0.18, 0))
		"mp_ear_bump":
			_ball(art, root, Vector3.ZERO, Vector3(0.34, 0.15, 0.28), "f8e8c8")
			_ball(art, root, Vector3(0.02, 0.055, 0.0), Vector3(0.2, 0.06, 0.16), "fbf0da")
		"mp_hook5":
			_cyl(art, root, Vector3(0.0, 0.018, 0.0), 0.11, 0.12, 0.036, "8d5a36")
			_cyl(art, root, Vector3(0.0, 0.29, -0.03), 0.016, 0.02, 0.56, "a86e42")
			_box(art, root, Vector3(0.0, 0.565, -0.01), Vector3(0.022, 0.02, 0.06), "a86e42")
		"mp_inner_album":
			Gifts.add_prop(art, root, "album")
			_box(art, root, Vector3(-0.312, -0.02, -0.152), Vector3(0.036, 0.044, 0.012), "d6484a", Vector3(0, deg_to_rad(52.0), 0))
			_box(art, root, Vector3(0.312, -0.02, -0.152), Vector3(0.036, 0.044, 0.012), "d6484a", Vector3(0, -deg_to_rad(52.0), 0))
		"mp_parcel_box":
			var w = 0.36
			var h = 0.23
			var d = 0.15
			var wall = 0.006
			var bottom = Node3D.new()
			bottom.name = "BoxBottom"
			root.add_child(bottom)
			_box(art, bottom, Vector3(0.0, -h * 0.5 + wall * 0.5, 0.0), Vector3(w, wall, d), "216552")
			_box(art, bottom, Vector3(0.0, 0.0, d * 0.5 - wall * 0.5), Vector3(w, h, wall), "256e5a")
			_box(art, bottom, Vector3(0.0, 0.0, -d * 0.5 + wall * 0.5), Vector3(w, h, wall), "256e5a")
			_box(art, bottom, Vector3(-w * 0.5 + wall * 0.5, 0.0, 0.0), Vector3(wall, h, d - wall * 2.0), "216552")
			_box(art, bottom, Vector3(w * 0.5 - wall * 0.5, 0.0, 0.0), Vector3(wall, h, d - wall * 2.0), "216552")
			_box(art, bottom, Vector3(0.0, -h * 0.5 + wall + 0.002, 0.0), Vector3(w - wall * 2.0 - 0.004, 0.003, d - wall * 2.0 - 0.004), "f4dfb4")
			_star(art, bottom, Vector3(-0.055, 0.022, -d * 0.5 - 0.0014), 0.068, 0.002, "f6c959", 0.46)
			_star(art, bottom, Vector3(-0.055, 0.022, -d * 0.5 - 0.0028), 0.034, 0.001, "ffe28a", 0.46)
			var star_in = _star(art, bottom, Vector3(0.06, -h * 0.5 + wall + 0.004, -0.03), 0.046, 0.0016, "e8b94c", -0.38)
			star_in.rotation = Vector3(-PI * 0.5, 0, -0.38)
			var lid = Node3D.new()
			lid.name = "BoxLid"
			root.add_child(lid)
			_box(art, lid, Vector3(0.0, 0.022, 0.0), Vector3(w + 0.018, 0.008, d + 0.018), "2a7862")
			_box(art, lid, Vector3(0.0, -0.004, (d + 0.012) * 0.5), Vector3(w + 0.018, 0.046, 0.006), "2a7862")
			_box(art, lid, Vector3(0.0, -0.004, -(d + 0.012) * 0.5), Vector3(w + 0.018, 0.046, 0.006), "2a7862")
			_box(art, lid, Vector3((w + 0.012) * 0.5, -0.004, 0.0), Vector3(0.006, 0.046, d + 0.006), "24705b")
			_box(art, lid, Vector3(-(w + 0.012) * 0.5, -0.004, 0.0), Vector3(0.006, 0.046, d + 0.006), "24705b")
			var rib = Node3D.new()
			rib.name = "Ribbon"
			lid.add_child(rib)
			_box(art, rib, Vector3(0.0, 0.0275, 0.0), Vector3(0.032, 0.003, d + 0.02), "c83d40")
			_box(art, rib, Vector3(0.0, 0.0295, 0.0), Vector3(w + 0.02, 0.003, 0.032), "c83d40")
			_box(art, rib, Vector3(0.0, -0.005, (d + 0.016) * 0.5 + 0.001), Vector3(0.032, 0.046, 0.003), "b53338")
			_box(art, rib, Vector3(0.0, -0.005, -(d + 0.016) * 0.5 - 0.001), Vector3(0.032, 0.046, 0.003), "b53338")
			var bow = Node3D.new()
			bow.name = "Bow"
			rib.add_child(bow)
			for s in [-1.0, 1.0]:
				var lp = Node3D.new()
				lp.name = "LoopL" if s < 0 else "LoopR"
				bow.add_child(lp)
				lp.position = Vector3(s * 0.05, 0.055, 0.0)
				lp.rotation = Vector3(0, 0, s * 0.42)
				_torus(art, lp, Vector3.ZERO, 0.036, 0.05, "c83d40", Vector3(PI * 0.5, 0, 0))
			_ball(art, bow, Vector3(0.0, 0.046, 0.0), Vector3(0.044, 0.032, 0.04), "a82c31")
			_ball(art, bow, Vector3(0.0, 0.049, 0.002), Vector3(0.034, 0.026, 0.034), "c83d40")
			var tails = Node3D.new()
			tails.name = "Tails"
			rib.add_child(tails)
			_box(art, tails, Vector3(-0.042, 0.038, 0.03), Vector3(0.022, 0.007, 0.085), "c83d40", Vector3(0.25, 0.35, 0.0))
			_box(art, tails, Vector3(0.046, 0.037, 0.036), Vector3(0.022, 0.007, 0.095), "c83d40", Vector3(0.22, -0.42, 0.0))
			_ball(art, rib, Vector3(0.0, 0.004, (d + 0.02) * 0.5 + 0.018), Vector3(0.046, 0.046, 0.04), "f2be4c")
			_box(art, rib, Vector3(0.0, -0.015, (d + 0.02) * 0.5 + 0.036), Vector3(0.026, 0.005, 0.004), "9c6b21")
		"mp_album_stage":
			var book = Node3D.new()
			book.name = "Book"
			root.add_child(book)
			Gifts.add_prop(art, book, "album")
			var under_pivot = Node3D.new()
			under_pivot.name = "UnderPivot"
			root.add_child(under_pivot)
			under_pivot.position = Vector3(0.0, 0.089, 0.0212)
			_box(art, under_pivot, Vector3(0.0, -0.089, 0.0), Vector3(0.318, 0.178, 0.0016), "fbf2dc")
			_box(art, under_pivot, Vector3(0.0, -0.168, 0.0011), Vector3(0.08, 0.008, 0.0012), "d98a76")
			for side in [-1.0, 1.0]:
				var pivot = Node3D.new()
				pivot.name = "WingL" if side < 0.0 else "WingR"
				root.add_child(pivot)
				pivot.position = Vector3(side * 0.294, 0.0, -0.158)
				_wing_panel(art, pivot)
		"mp_card0", "mp_card1", "mp_card2", "mp_card3":
			var idx = int(key.substr(7, 1))
			return _card_shell(art, keepsake, CARD_W, CARD_H, keepsake.card(idx), false)
		"mp_shared_card":
			return _card_shell(art, keepsake, CARD_W, CARD_H, keepsake.card(0), false)
		"mp_card_pic":
			return _card_shell(art, keepsake, CARD_W, CARD_H, keepsake.portrait(), false)
		"mp_pair0":
			return _card_shell(art, keepsake, CARD_W, CARD_H, keepsake.card(0), true)
		"mp_pair1":
			return _card_shell(art, keepsake, CARD_W, CARD_H, keepsake.card(1), true)
	return root


static func _node(s, key: String) -> Node3D:
	var cached: Dictionary = s.props.cached
	if cached.has(key) and is_instance_valid(cached[key]):
		return cached[key]
	var n = _make_custom(s.art, s.game.keepsake, key)
	n.name = key
	s.props.add_child(n)
	cached[key] = n
	n.hide()
	return n


# ---------------------------------------------------------------------------
# 通用舞台、角色与相机工具
# ---------------------------------------------------------------------------

static func _zone(s) -> int:
	return 2 if s.current == "morning" else 1


static func _base(s, wx: float, wz: float) -> void:
	s.place(wx, wz, 3.6, 1.6, 0.85)


static func _aim(s, tag: String, eye: Vector3, look: Vector3, lens: float, bias: float = 0.05) -> void:
	s.perform = true
	s.eye = eye
	var target_aim = look - Vector3.UP * (eye.distance_to(look) * bias)
	var c = target_aim
	for k in 4:
		c = target_aim + Vector3.UP * (eye.distance_to(c) * 0.046)
	s.center = c
	s.zoom = lens
	s.line_color = tag


static func _basis_from_z(z_dir: Vector3, up: Vector3 = Vector3.UP) -> Basis:
	var z = z_dir.normalized()
	var x = up.cross(z)
	if x.length_squared() < 1e-8:
		x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	return Basis(x, z.cross(x).normalized(), z)


static func _face_basis(pos: Vector3, eye: Vector3, up: Vector3 = Vector3.UP) -> Basis:
	return _basis_from_z(eye - pos, up)


static func _yaw_to(from_p: Vector3, to_p: Vector3) -> float:
	return atan2(to_p.x - from_p.x, to_p.z - from_p.z)


static func _put(n: Node3D, pos: Vector3, basis: Basis, scale_f: float = 1.0) -> void:
	n.global_transform = Transform3D(basis.orthonormalized(), pos)
	n.scale = Vector3.ONE * scale_f
	n.show()


static func _paw(m: Node3D, side: int) -> Vector3:
	return m.parts["left_hand" if side < 0 else "right_hand"].global_position


static func _head_c(m: Node3D, i: int) -> Vector3:
	if i == 4:
		return m.get("root_joint").global_position
	return m.parts.head.global_position


static func _face_p(m: Node3D, i: int) -> Vector3:
	if i == 4:
		return m.to_global(Vector3(0.0, 96.0, 50.0))
	return m.to_global(Vector3(0.0, 94.0, 61.0))


static func _nose_p(m: Node3D, i: int) -> Vector3:
	if i == 4:
		return m.to_global(Vector3(0.0, 95.0, 52.0))
	if i == 1:
		return m.to_global(Vector3(0.0, 96.0, 64.0))
	return m.to_global(Vector3(0.0, 95.0, 62.0))


static func _hat_p(m: Node3D) -> Vector3:
	var rj: Node3D = m.get("root_joint")
	var hat: Node3D = rj.get_node_or_null("Hat")
	if hat != null and hat.visible:
		var box = AABB()
		var has = false
		for mi in hat.find_children("*", "MeshInstance3D", true, false):
			if mi is MeshInstance3D and mi.mesh != null:
				var b = hat.global_transform.affine_inverse() * mi.global_transform * mi.mesh.get_aabb()
				if not has:
					box = b
					has = true
				else:
					box = box.merge(b)
		if has:
			return hat.global_transform * box.get_center()
	return m.to_global(Vector3(0.0, 162.0, 10.0))


static func _ear_l_local(m: Node3D) -> Vector3:
	if m.has_meta("mp_ear_local"):
		return m.get_meta("mp_ear_local")
	var inv_h = m.parts.head.global_transform.affine_inverse()
	var best = Vector3(-70.0, 45.0, 0.0)
	var best_score = -1e9
	for ch in m.parts.head.get_children():
		if ch is MeshInstance3D and ch.mesh != null:
			var faces = ch.mesh.get_faces()
			var rel = inv_h * ch.global_transform
			for v in faces:
				var lv: Vector3 = rel * v
				if lv.x < -35.0:
					var score = -lv.x + lv.y * 0.25
					if score > best_score:
						best_score = score
						best = lv
	m.set_meta("mp_ear_local", best)
	return best


static func _ear_l(m: Node3D) -> Vector3:
	return m.parts.head.to_global(_ear_l_local(m))


static func _head_basis(nod: float, roll: float, yaw: float = 0.0) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, nod) * Basis(Vector3.BACK, roll)


static func _apply_pose(s, i: int, pose: Dictionary, face: String) -> void:
	var m: Node3D = s.art.models[i]
	m.animate(pose, face, s.t + float(i) * 0.53, false)
	m.set_meta("mp_last_pose", pose.duplicate())
	m.set_meta("mp_last_face", face)
	m.set_meta("mp_pose_frame", s.get_meta("mp_frame_id", 0))


static func _actor_at(s, i: int, wx: float, wz: float, wy: float, yaw: float, face: String, pose: Dictionary = {}, nod: float = 0.0, roll: float = 0.0, head_yaw: float = 0.0) -> Node3D:
	var m: Node3D = s.art.models[i]
	s.actor(i, wx - s.base.x, wz - s.base.z, yaw, "", face, 0, wy - s.base.y)
	var p = pose.duplicate()
	p["head"] = Transform3D(_head_basis(nod, roll, head_yaw), Vector3.ZERO)
	_apply_pose(s, i, p, face)
	m.set_meta("mp_nry", Vector3(nod, roll, head_yaw))
	return m


static func _actor_g(s, i: int, wx: float, wz: float, yaw: float, face: String, pose: Dictionary = {}, nod: float = 0.0, roll: float = 0.0, head_yaw: float = 0.0) -> Node3D:
	var wy: float = s.sim.nav.ground(_zone(s), Vector2(wx, wz))
	return _actor_at(s, i, wx, wz, wy, yaw, face, pose, nod, roll, head_yaw)


static func _ik2(s, i: int, wl: Vector3, wr: Vector3, face: String = "", nod: float = -999.0, roll: float = -999.0, head_yaw: float = -999.0, iters: int = 4) -> void:
	# 双手防 windup 回退线搜索 IK：误差和单调不增，shift 限幅在合理臂展范围
	var m: Node3D = s.art.models[i]
	var base_p: Dictionary = {}
	if m.has_meta("mp_last_pose") and int(m.get_meta("mp_pose_frame", -999)) == int(s.get_meta("mp_frame_id", -1)):
		base_p = (m.get_meta("mp_last_pose") as Dictionary).duplicate()
	var nry: Vector3 = m.get_meta("mp_nry") if m.has_meta("mp_nry") else Vector3.ZERO
	if nod > -900.0:
		nry.x = nod
	if roll > -900.0:
		nry.y = roll
	if head_yaw > -900.0:
		nry.z = head_yaw
	m.set_meta("mp_nry", nry)
	var hb = _head_basis(nry.x, nry.y, nry.z)
	var hl0: Transform3D = base_p.get("left_hand", Transform3D.IDENTITY)
	var hr0: Transform3D = base_p.get("right_hand", Transform3D.IDENTITY)
	var ol: Vector3 = hl0.origin.limit_length(110.0)
	var orr: Vector3 = hr0.origin.limit_length(110.0)
	var pose = base_p.duplicate()
	pose["head"] = Transform3D(hb, Vector3.ZERO)
	var face_use = face
	if face_use == "":
		face_use = str(m.get_meta("mp_last_face")) if m.has_meta("mp_last_face") else "smile"
	pose["left_hand"] = Transform3D(hl0.basis, ol)
	pose["right_hand"] = Transform3D(hr0.basis, orr)
	m.animate(pose, face_use, s.t + float(i) * 0.53, false)
	var err0 = m.parts.left_hand.global_position.distance_to(wl) + m.parts.right_hand.global_position.distance_to(wr)
	var step = 0.75
	for k in maxi(iters * 2, 10):
		var l_now: Vector3 = m.parts.left_hand.global_position
		var r_now: Vector3 = m.parts.right_hand.global_position
		var dl = (m.to_local(wl) - m.to_local(l_now)) * step
		var dr = (m.to_local(wr) - m.to_local(r_now)) * step
		var tol = (ol + dl).limit_length(110.0)
		var tor = (orr + dr).limit_length(110.0)
		var p_try = pose.duplicate()
		p_try["left_hand"] = Transform3D(hl0.basis, tol)
		p_try["right_hand"] = Transform3D(hr0.basis, tor)
		m.animate(p_try, face_use, s.t + float(i) * 0.53, false)
		var e_try = m.parts.left_hand.global_position.distance_to(wl) + m.parts.right_hand.global_position.distance_to(wr)
		if e_try < err0 - 0.0005:
			ol = tol
			orr = tor
			pose = p_try
			err0 = e_try
			step = minf(0.9, step * 1.3)
		else:
			step *= 0.5
			if step < 0.02:
				break
	m.animate(pose, face_use, s.t + float(i) * 0.53, false)
	m.set_meta("mp_last_pose", pose.duplicate())
	m.set_meta("mp_last_face", face_use)


static func _ik1(s, i: int, side: int, target: Vector3, face: String = "", iters: int = 10) -> void:
	# 单手防 windup 回退线搜索 IK：保持另一只手/脚/头不变，误差单调不增
	var m: Node3D = s.art.models[i]
	var base_p: Dictionary = {}
	if m.has_meta("mp_last_pose") and int(m.get_meta("mp_pose_frame", -999)) == int(s.get_meta("mp_frame_id", -1)):
		base_p = (m.get_meta("mp_last_pose") as Dictionary).duplicate()
	var face_use = face
	if face_use == "":
		face_use = str(m.get_meta("mp_last_face")) if m.has_meta("mp_last_face") else "smile"
	var key_h = "left_hand" if side < 0 else "right_hand"
	var h0: Transform3D = base_p.get(key_h, Transform3D.IDENTITY)
	var pose := base_p.duplicate()
	var off = h0.origin.limit_length(110.0)
	pose[key_h] = Transform3D(h0.basis, off)
	m.animate(pose, face_use, s.t + float(i) * 0.53, false)
	var err_cur = m.parts[key_h].global_position.distance_to(target)
	var step = 0.7
	for k in maxi(iters, 16):
		var now_p: Vector3 = m.parts[key_h].global_position
		var delta_m = (m.to_local(target) - m.to_local(now_p)) * step
		var try_off = (off + delta_m).limit_length(110.0)
		var p_try = pose.duplicate()
		p_try[key_h] = Transform3D(h0.basis, try_off)
		m.animate(p_try, face_use, s.t + float(i) * 0.53, false)
		var err_try = m.parts[key_h].global_position.distance_to(target)
		if err_try < err_cur - 0.0002:
			off = try_off
			pose = p_try
			err_cur = err_try
			step = minf(0.95, step * 1.35)
		else:
			step *= 0.5
			if step < 0.004:
				break
	# 非光滑包络棱线坐标抛光（小步单轴微扰，继续沿边界面逼近目标）
	var cur_off: Vector3 = pose[key_h].origin
	for st_m in [5.0, 1.8]:
		for pass_c in 2:
			for ax in 3:
				for sg in [-1.0, 1.0]:
					var dv = Vector3.ZERO
					dv[ax] = st_m * sg
					var p_t = pose.duplicate()
					p_t[key_h] = Transform3D(h0.basis, cur_off + dv)
					m.animate(p_t, face_use, s.t + float(i) * 0.53, false)
					var d_t = m.parts[key_h].global_position.distance_to(target)
					if d_t < err_cur - 0.0002:
						cur_off += dv
						pose = p_t
						err_cur = d_t
	m.animate(pose, face_use, s.t + float(i) * 0.53, false)
	m.set_meta("mp_last_pose", pose.duplicate())
	m.set_meta("mp_last_face", face_use)


static func _inner_hand_side(m: Node3D, toward_pos: Vector3) -> int:
	return -1 if _paw(m, -1).distance_to(toward_pos) < _paw(m, 1).distance_to(toward_pos) else 1


static func _hold_inner_hands(s, ia: int, ib: int, face_a: String, face_b: String) -> void:
	# 自动选朝向彼此的内侧手，用单手 IK 反复把两手拉向共同可达点直至相触
	var ma: Node3D = s.art.models[ia]
	var mb: Node3D = s.art.models[ib]
	var sa = _inner_hand_side(ma, mb.global_position)
	var sb = _inner_hand_side(mb, ma.global_position)
	var t = (_paw(ma, sa) + _paw(mb, sb)) * 0.5
	for rk in 8:
		_ik1(s, ia, sa, t, face_a, 18)
		_ik1(s, ib, sb, t, face_b, 18)
		t = (_paw(ma, sa) + _paw(mb, sb)) * 0.5
	s.set_meta("mp_hold_pair", [ia, sa, ib, sb])


static func _head_box_local(s, i: int) -> AABB:
	var m: Node3D = s.art.models[i]
	if m.has_meta("mp_head_box_local"):
		return m.get_meta("mp_head_box_local")
	var root_n: Node3D = m.get("root_joint") if i == 4 else m.parts.head
	var inv = root_n.global_transform.affine_inverse()
	var b = AABB()
	var has = false
	for mi in root_n.find_children("*", "MeshInstance3D", true, false):
		if mi is MeshInstance3D and mi.mesh != null:
			var pnm = str(mi.get_parent().name)
			if pnm in ["left_hand", "right_hand", "left_foot", "right_foot"]:
				continue
			if i == 4 and mi.get_parent() != root_n and mi.get_parent().name != "Hat":
				continue
			var bb = inv * mi.global_transform * mi.mesh.get_aabb()
			if not has:
				b = bb
				has = true
			else:
				b = b.merge(bb)
	m.set_meta("mp_head_box_local", b)
	return b


static func _ellip_with_shift(s, i: int, m_shift: Node3D, j: int) -> float:
	# 模型 m_shift 平移后（仅位移）与另一个角色头椭球的分离指标（与自检同款公式）
	var m_j: Node3D = s.art.models[j]
	var lb1 = _head_box_local(s, i)
	var lb2 = _head_box_local(s, j)
	var m_i: Node3D = m_shift
	var root_i: Node3D = m_i.get("root_joint") if i == 4 else m_i.parts.head
	var root_j: Node3D = m_j.get("root_joint") if j == 4 else m_j.parts.head
	var c1 = root_i.to_global(lb1.get_center())
	var c2 = root_j.to_global(lb2.get_center())
	var sc1: Vector3 = root_i.global_transform.basis.get_scale().abs()
	var sc2: Vector3 = root_j.global_transform.basis.get_scale().abs()
	var h1 = lb1.size * 0.5 * sc1 * 0.88
	var h2 = lb2.size * 0.5 * sc2 * 0.88
	var df = c1 - c2
	return (df.x / (h1.x + h2.x)) * (df.x / (h1.x + h2.x)) + (df.y / (h1.y + h2.y)) * (df.y / (h1.y + h2.y)) + (df.z / (h1.z + h2.z)) * (df.z / (h1.z + h2.z))


static func _hold_prop(s, i: int, key: String, tilt: float = 0.0, side: int = 0) -> Node3D:
	var n: Node3D = s.props.hold(s.art, i, key, tilt, side)
	s.targets.append(n.global_position)
	return n


static func _place_card(s, node: Node3D, i: int, center: Vector3, eye: Vector3, tilt_back: float = 0.0, scale_f: float = 1.0, face: String = "") -> Node3D:
	var b_vis = _face_basis(center, eye) * Basis(Vector3.RIGHT, tilt_back)
	_put(node, center, b_vis, scale_f)
	s.targets.append(center)
	var grip_l = center + b_vis * Vector3(-CARD_W * 0.33 * scale_f, -CARD_H * 0.52 * scale_f, -0.035 * scale_f)
	var grip_r = center + b_vis * Vector3(CARD_W * 0.33 * scale_f, -CARD_H * 0.52 * scale_f, -0.035 * scale_f)
	_ik2(s, i, grip_l, grip_r, face, -999.0, -999.0, -999.0)
	return node


static func _cue_done(s, cue_line: int, action: String) -> bool:
	if s.hot == action:
		return false
	if s.line > cue_line:
		return true
	return str(s.sim.done.get("tale_cue", "")) == s.current + ":" + str(cue_line)


static func _prog(s, dur: float, cue_line: int) -> float:
	if s.low or s.line > cue_line:
		return 1.0
	return clampf(s.age / maxf(dur, 0.01), 0.0, 1.0)


static func _sway(s, freq: float, amp: float, ph: float = 0.0) -> float:
	if s.low:
		return 0.0
	return sin(s.age * freq + ph) * amp


static func _lay_flat_basis(a: float) -> Basis:
	return Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -PI * 0.5)


static func hot_speaker_is(s, who: int, ln: int) -> bool:
	if ln == 4 and s.hot == "":
		return true
	if s.hot == "match":
		return false
	return false


static func _hanging_four(s, visible_flag: bool, peek_corners: bool, fifth_on_string: bool) -> void:
	if not visible_flag:
		return
	var line_n = _node(s, "mp_sock_line")
	_put(line_n, Vector3(9.62, 1.31, 3.24), Basis.IDENTITY, 1.0)
	var xs = [8.90, 9.30, 9.70, 10.10]
	var yaws = [-0.18, 0.12, -0.08, 0.2]
	var rolls = [0.05, -0.04, 0.06, -0.03]
	for k in 4:
		var st: Node3D = s.props.hold(s.art, k, "stocking", 0.0, 70 + k)
		var b = Basis.from_euler(Vector3(0.0, yaws[k], rolls[k]))
		_put(st, Vector3(xs[k], 1.12, 3.25), b, 1.0)
		var peg = _node(s, "mp_peg_" + str(k))
		_put(peg, Vector3(xs[k] + 0.005, 1.305, 3.25), Basis.IDENTITY, 1.0)
		if peek_corners:
			var pc = _node(s, "mp_pc_" + str(k))
			pc.show()
			_put(pc, st.to_global(Vector3(0.0, 0.196, 0.0)), b * Basis(Vector3.RIGHT, -0.12) * Basis(Vector3.BACK, -0.18 + 0.12 * k), 1.0)
	if fifth_on_string:
		var fifth = _node(s, "mp_fifth")
		_put(fifth, Vector3(10.46, 1.1, 3.25), Basis.from_euler(Vector3(0, -0.22, -0.05)), 1.0)
		fifth.get_node("Bulge").visible = true
		fifth.get_node("Peek").visible = true


# ---------------------------------------------------------------------------
# 1. morning：谁先醒的
# ---------------------------------------------------------------------------

static func _morning(s) -> void:
	var ln: int = s.line
	_base(s, 5.2, 4.9)
	var post_sock = _cue_done(s, 3, "sock")

	var n_xz = Vector2(4.30, 3.08)
	var b_xz = Vector2(5.12, 3.80)
	var bibi_xz = Vector2(5.98, 3.18)

	var boot_off = ln >= 2 and (ln > 2 or s.low or s.age > 1.2)
	if s.hot == "sock" or post_sock:
		boot_off = true

	var move_away = 0.0
	if ln == 8:
		move_away = 1.0 if s.low else smoothstep(0.0, 1.0, clampf((s.age - 0.35) / 0.9, 0.0, 1.0))
	var lift_foot = 0.0
	if ln == 2 and not boot_off and not s.low:
		lift_foot = 0.65 * sin(clampf(s.age / 1.2, 0.0, 1.0) * PI)

	var face3 = "shy" if ln in [4, 6, 7] else ("beam" if ln == 8 else "smile")
	var lf_shift = Vector3(-14.0 * move_away, 30.0 * lift_foot + 36.0 * move_away, 12.0 * move_away)
	var pose3 = {"left_foot": Transform3D(Basis.IDENTITY, lf_shift)}
	var nod3 = 0.14 if ln in [2, 3, 6, 7, 8] else 0.04

	# 先根据 Bibi 未转时的近似耳位摆 Banban，随后一次性校准左脚到耳朵旁
	var roll_bibi = 1.15 if (ln == 6 or ln == 7 or ln == 8) else 0.15
	var m2 = _actor_at(s, 2, bibi_xz.x, bibi_xz.y, 4.38, -0.1 if roll_bibi > 0.5 else -0.24, "huffy" if ln in [6, 8] else "smile", {}, 0.08, roll_bibi)
	var ear_p0 = _ear_l(m2)
	var bx_adj = b_xz.x
	var bz_adj = b_xz.y + 0.14 * move_away
	# 估算左脚在模型左侧约 -0.075 的位置
	var est_foot_x = bx_adj - 0.06
	var est_foot_z = bz_adj + 0.03
	bx_adj += clampf(ear_p0.x + 0.13 - est_foot_x, -0.2, 0.2) * 0.8 * (1.0 - move_away)
	bz_adj += clampf(ear_p0.z + 0.07 - est_foot_z, -0.1, 0.1) * 0.5 * (1.0 - move_away)

	var best_bx = bx_adj
	var best_bz = bz_adj
	if ln in [6, 7, 8]:
		var best_score = 1e9
		var ear_for_search = ear_p0
		for cx_try in [4.5, 4.7, 4.9, 5.1, 5.3, 5.5, 5.7, 5.9]:
			for cz_try in [3.3, 3.5, 3.7, 3.9, 4.1, 4.3]:
				var foot_nat_xz = Vector2(cx_try - 0.05, cz_try + 0.03)
				var f_dist = Vector2(foot_nat_xz.x - ear_for_search.x, foot_nat_xz.y - ear_for_search.z).length()
				if f_dist > 0.62:
					continue
				var m3_tmp = s.art.models[3]
				m3_tmp.position = Vector3(cx_try, 4.62, cz_try)
				m3_tmp.rotation = Vector3(0, 0.2, 0)
				m3_tmp.animate({"head": Transform3D(Basis.IDENTITY, Vector3.ZERO)}, face3, s.t, false)
				if _ellip_with_shift(s, 3, m3_tmp, 2) < 1.25 or _ellip_with_shift(s, 3, m3_tmp, 0) < 1.15:
					continue
				var score = f_dist + absf(cz_try - 3.75) * 0.2
				if score < best_score:
					best_score = score
					best_bx = cx_try
					best_bz = cz_try
	var m3 = _actor_at(s, 3, best_bx, best_bz, 4.62, 0.2 + 0.18 * move_away, face3, pose3, nod3)
	var m0 = _actor_at(s, 0, n_xz.x, n_xz.y, 4.40, 0.36, "sleep" if (ln == 0 and s.age < 0.8 and not s.low) else "smile", {}, 0.06, -0.05 if ln == 7 else 0.0)
	var ear_anchor = ear_p0
	pose3 = m3.get_meta("mp_last_pose").duplicate()
	if ln in [6, 7, 8]:
		ear_anchor = _ear_l(m2)
		var foot_now = m3.parts.left_foot.global_position
		var bhc_e = _head_c(m2, 2)
		var out_dir = Vector3(ear_anchor.x - bhc_e.x, 0.0, ear_anchor.z - bhc_e.z)
		out_dir = out_dir.normalized() if out_dir.length_squared() > 1e-4 else Vector3.LEFT
		var goal_xz = Vector2(ear_anchor.x, ear_anchor.z) + Vector2(out_dir.x, out_dir.z) * (0.1 + 0.45 * move_away)
		var delta_w = Vector3(goal_xz.x - foot_now.x, 0.0, goal_xz.y - foot_now.z)
		var delta_m = m3.global_transform.basis.inverse() * delta_w
		pose3["left_foot"].origin += delta_m.limit_length(lerpf(88.0, 108.0, move_away))
		pose3["left_foot"].origin.y += 4.0 * (1.0 - move_away)

	# 班班用右脚支撑。身体跟着被面起伏，左脚仍按原高度提靴、挪开。
	var planted: Vector3 = m3.parts.right_foot.global_position
	# 掌心越过绗缝时，两侧也有支撑。
	var support := Bed.top(planted.x, planted.z)
	for dx in [-0.016, 0.016]:
		support = maxf(support, Bed.top(planted.x + dx, planted.z) - 0.003)
	var rise: float = support + 0.003 - m3.position.y
	m3.position.y += rise
	pose3["left_foot"].origin.y -= rise / m3.scale.y
	_apply_pose(s, 3, pose3, face3)

	_put(_node(s, "mp_quilt_tuck"), Vector3(n_xz.x + 0.04, 4.60, n_xz.y + 0.14), Basis.IDENTITY, 1.0)
	_put(_node(s, "mp_quilt_tuck2"), Vector3(m2.position.x - 0.04, 4.61, m2.position.z + 0.1), Basis.IDENTITY, 1.0)

	var boot_foot = _node(s, "mp_boot_foot")
	var boot_hand = _node(s, "mp_boot_hand")
	var yaw3 = m3.rotation.y
	var release := 0.36
	if not boot_off:
		_put(boot_foot, m3.parts.left_foot.global_position + Vector3(0.0, -0.042, 0.0), Basis(Vector3.UP, yaw3), 1.0)
		s.targets.append(boot_foot.global_position)
	else:
		var shake = _sway(s, 15.0, 0.26) if (s.hot == "sock" and not post_sock) else 0.0
		if post_sock and ln == 3 and not s.low:
			shake = 2.05 * smoothstep(0.0, release, s.age)
		elif post_sock:
			shake = 1.15
		var est_boot = _paw(m3, 1) + Vector3(0.04, 0.02 + 0.07 * smoothstep(1.15, 2.05, shake), 0.03 - move_away * 0.13)
		_ik2(s, 3, est_boot + Vector3(-0.08, 0.05, 0.0), est_boot, face3)
		var hr = _paw(m3, 1)
		var bb = Basis(Vector3.UP, yaw3) * Basis(Vector3.FORWARD, shake)
		_put(boot_hand, hr + Vector3(0.02, 0.02, 0.03), bb, 1.0)
		s.targets.append(boot_hand.global_position)

	var sock = _node(s, "mp_sock")
	if post_sock:
		sock.show()
		# 靴口朝班班右边翻转。袜子先随靴子转，再沿同一方向落到被面上。
		var land_p = Vector3(5.94, Bed.top(5.94, 3.82) + 0.038, 3.82)
		var u := 1.0 if s.low or ln > 3 else clampf((s.age - release) / (0.95 - release), 0.0, 1.0)
		var pour: Basis = boot_hand.global_basis.orthonormalized()
		var mouth_p: Vector3 = boot_hand.global_position + pour * Vector3(0.0, 0.205, -0.01)
		var p_sock = mouth_p.lerp(land_p, u)
		p_sock.y += 0.19 * u * (1.0 - u)
		var tip: Basis = pour * Basis(Vector3.RIGHT, 1.15)
		_put(sock, p_sock, tip.slerp(Basis(Vector3.UP, 0.48), u), lerpf(0.85, 1.0, u))
		s.targets.append(p_sock)
	elif s.hot == "sock":
		sock.show()
		var b_b = boot_hand.global_basis.orthonormalized()
		_put(sock, boot_hand.global_transform * Vector3(0.0, 0.205, -0.01), b_b * Basis(Vector3.RIGHT, 1.15), 0.85)

	var ear_p = ear_anchor
	if ln in [0, 1]:
		var p0_goal = m0.to_global(Vector3(28.0, 48.0, 48.0))
		var p3_goal = m3.to_global(Vector3(-32.0, 40.0, 42.0))
		var mid_q = (p0_goal + p3_goal) * 0.5
		_ik2(s, 0, _paw(m0, -1), p0_goal.lerp(mid_q, 0.35), "smile")
		_ik2(s, 3, p3_goal.lerp(mid_q, 0.35), _paw(m3, 1), face3)
	elif ln == 7:
		# Banban 低头道歉，伸爪往耳朵方向示意“我给你揉揉？”（随后 Bibi 拒绝：先把脚挪开）
		_ik1(s, 3, _inner_hand_side(m3, ear_p), m3.to_global(Vector3(38.0 if _inner_hand_side(m3, ear_p) > 0 else -38.0, 54.0, 44.0)), "shy")
	elif ln == 8:
		_ik2(s, 2, _paw(m2, -1), m2.to_global(Vector3(-52.0, 36.0, 46.0)), "huffy")

	_put(_node(s, "mp_ear_bump"), ear_p.lerp(Vector3(m2.position.x, 4.62, m2.position.z), 0.4) + Vector3(0.0, -0.04, 0.0), Basis.IDENTITY, 1.0)

	if ln <= 2 and not boot_off and s.hot != "sock":
		_aim(s, "m_bed_wig", Vector3(4.3, 5.74, 7.15), Vector3(5.15, 4.98, 3.45), 40.0, 0.045)
	elif s.hot == "sock" or (ln == 3 and post_sock and s.age < 1.6):
		_aim(s, "m_sock_tip", Vector3(5.65, 5.87, 6.45), Vector3(5.15, 4.96, 3.7), 38.0, 0.04)
	elif ln in [6, 7, 8]:
		_aim(s, "m_ear_focus", Vector3(5.15, 5.86, 6.14), Vector3(5.3, 4.86, 3.5), 38.0, 0.035)
	else:
		_aim(s, "m_talk", Vector3(5.92, 6.05, 6.75), Vector3(5.15, 4.96, 3.5), 39.0, 0.045)


# ---------------------------------------------------------------------------
# 2. breakfast：楼下有股糊味儿
# ---------------------------------------------------------------------------

static func _breakfast(s) -> void:
	var ln: int = s.line
	_base(s, 6.6, 3.6)

	if ln <= 2:
		var bobo_pose = {"right_hand": Transform3D(Basis(Vector3.BACK, -0.25), Vector3(-30.0, 26.0, 46.0))}
		_actor_g(s, 1, 6.32, 3.78, 0.95, "smile", bobo_pose, -0.04, 0.06)
		_actor_g(s, 4, 7.14, 3.46, 1.15, "beam", {}, 0.0, -0.06)
		_hold_prop(s, 4, "book", -0.25)
		_actor_g(s, 0, 5.35, 3.95, 0.62, "smile", {}, 0.02, 0.05)
		_aim(s, "bf_door", Vector3(6.25, 1.68, 6.05), Vector3(6.35, 1.0, 3.6), 40.0, 0.05)
		return

	if ln in [3, 4, 5, 6]:
		var flip_roll = 0.0
		if ln == 3:
			flip_roll = (PI if s.low else smoothstep(0.0, 1.0, clampf((s.age - 0.25) / 0.65, 0.0, 1.0)) * PI)
		else:
			flip_roll = PI
		var face3 = "smile" if ln != 5 else "shy"
		_actor_g(s, 3, 6.22, 3.62, 0.16, face3, Snacks.grasp(3, "toast"), 0.06)
		_actor_g(s, 0, 5.22, 3.95, 0.5, "smile" if ln != 4 else "wow", {}, 0.04)
		_actor_g(s, 2, 7.18, 3.8, -0.5, "smile", {}, 0.04)
		var tn: Node3D = s.props.hold(s.art, 3, "toast", 0.12, 0)
		tn.show()
		var tb = tn.global_basis.orthonormalized() * Basis(Vector3.FORWARD, flip_roll)
		_put(tn, tn.global_position, tb, float(s.art.RATIO[3]))
		s.targets.append(tn.global_position)
		_put(_node(s, "mp_scorch"), tn.to_global(Vector3(0.032, 0.02, -0.0254)), tn.global_basis.orthonormalized(), tn.scale.x)
		if ln == 6:
			var kn = _node(s, "mp_knife")
			kn.show()
			var scrape_target = tn.global_position + Vector3(-0.09, -0.05, 0.05)
			var hand_goal = scrape_target + Vector3(0.09, -0.04, 0.04)
			_ik2(s, 2, _paw(s.art.models[2], -1), hand_goal, "smile")
			var hp = _paw(s.art.models[2], -1)
			var tip_dir = (scrape_target - hp).normalized()
			_put(kn, hp + tip_dir * 0.05, _basis_from_z(tip_dir), 1.0)
			s.targets.append(kn.global_position)
		_aim(s, "bf_burnt", Vector3(6.15, 1.56, 5.65), Vector3(6.22, 1.0, 3.66), 39.0, 0.05)
		return

	if ln in [7, 8]:
		_actor_g(s, 0, 6.12, 3.58, 0.1, "wow", Snacks.grasp(0, "toast"), 0.1)
		_hold_prop(s, 0, "toast", -0.12)
		_actor_g(s, 3, 7.12, 3.72, -0.52, "smile", {}, -0.06)
		_aim(s, "bf_discover", Vector3(6.22, 1.34, 5.05), Vector3(6.24, 0.98, 3.75), 37.0, 0.035)
		return

	var toast_done = _cue_done(s, 9, "toast")
	if s.hot == "toast" and not toast_done:
		_actor_g(s, 0, 6.0, 3.85, 0.48, "smile", Snacks.grasp(0, "toast"), 0.08)
		_hold_prop(s, 0, "toast", -0.18)
		_actor_g(s, 1, 7.05, 3.05, -0.2, "smile", {}, 0.0)
		_actor_g(s, 4, 7.75, 3.78, -0.45, "beam", {}, 0.05)
		_aim(s, "bf_toast_ready", Vector3(5.75, 1.45, 5.55), Vector3(6.5, 0.98, 3.45), 39.0, 0.05)
		return

	if ln in [9, 10]:
		# Nobi 把星孔吐司举到窗前对光：低机位（在地板之上）穿过星孔，视线延长线正好落在站在地面的 Bobo 鼻尖上。
		var lift_k = 1.0
		if ln == 9 and not s.low:
			lift_k = lerpf(0.65, 1.0, smoothstep(0.0, 1.0, clampf(s.age / 0.6, 0.0, 1.0)))
		var m0 = _actor_g(s, 0, 5.72, 4.05, 0.85, "smile")
		var t_pos = m0.to_global(Vector3(8.0, lerpf(52.0, 62.0, lift_k), 50.0))
		var horiz_to_eye = Vector3(-0.58, 0.0, 0.81).normalized()
		var eye0 = Vector3(t_pos.x, 0.0, t_pos.z) + horiz_to_eye * 0.98
		var fl_e = s.sim.nav.ground(1, Vector2(eye0.x, eye0.z))
		var eye = Vector3(eye0.x, clampf(t_pos.y - 0.13, fl_e + 0.18, t_pos.y - 0.08), eye0.z)
		var t_node: Node3D = s.props.hold(s.art, 0, "toast", 0.0, 0)
		_put(t_node, t_pos, _face_basis(t_pos, eye), 1.0)
		var tb0 = t_node.global_basis.orthonormalized()
		_ik2(s, 0, t_pos + tb0 * Vector3(-0.185, -0.05, -0.045), t_pos + tb0 * Vector3(0.185, -0.05, -0.045), "smile", -999.0, -999.0, -999.0, 8)
		_put(t_node, t_pos, _face_basis(t_pos, eye), 1.0)
		var hole_f = t_node.to_global(Vector3(0.0, HOLE_CY, 0.0))
		var dir_f = (hole_f - eye).normalized()
		var nose_y_off = 96.0 * float(s.art.RATIO[1]) * Cast.HOME_UNIT
		var t_sol = 0.75
		var yaw1 = _yaw_to(hole_f + dir_f * t_sol, eye)
		var nose_off = Basis(Vector3.UP, yaw1) * Vector3(0.0, 96.0 * float(s.art.RATIO[1]), 64.0 * float(s.art.RATIO[1])) * Cast.HOME_UNIT
		for outer in 4:
			var off_h = Vector3(nose_off.x, 0.0, nose_off.z)
			var l_a = 0.1
			var q_a = hole_f + dir_f * l_a
			var f_a = q_a.y - (s.sim.nav.ground(1, Vector2(q_a.x - off_h.x, q_a.z - off_h.z)) + nose_y_off)
			var found_r = false
			for k in range(1, 300):
				var l_b = 0.1 + float(k) * 0.01
				var q_b = hole_f + dir_f * l_b
				var f_b = q_b.y - (s.sim.nav.ground(1, Vector2(q_b.x - off_h.x, q_b.z - off_h.z)) + nose_y_off)
				if f_a * f_b <= 0.0:
					var lo = l_a
					var hi = l_b
					var f_lo = f_a
					for j in 18:
						var lm = (lo + hi) * 0.5
						var qm = hole_f + dir_f * lm
						var fm = qm.y - (s.sim.nav.ground(1, Vector2(qm.x - off_h.x, qm.z - off_h.z)) + nose_y_off)
						if f_lo * fm <= 0.0:
							hi = lm
						else:
							lo = lm
							f_lo = fm
					t_sol = (lo + hi) * 0.5
					found_r = true
					break
				l_a = l_b
				f_a = f_b
			if not found_r:
				eye.y = maxf(fl_e + 0.14, hole_f.y - 0.1)
				_put(t_node, t_pos, _face_basis(t_pos, eye), 1.0)
				hole_f = t_node.to_global(Vector3(0.0, HOLE_CY, 0.0))
				dir_f = (hole_f - eye).normalized()
				t_sol = 0.7
			var q_sol = hole_f + dir_f * t_sol
			yaw1 = _yaw_to(q_sol, eye)
			nose_off = Basis(Vector3.UP, yaw1) * Vector3(0.0, 96.0 * float(s.art.RATIO[1]), 64.0 * float(s.art.RATIO[1])) * Cast.HOME_UNIT
		var n_final = hole_f + dir_f * t_sol
		var origin1 = Vector3(n_final.x - nose_off.x, 0.0, n_final.z - nose_off.z)
		origin1.y = s.sim.nav.ground(1, Vector2(origin1.x, origin1.z))
		var hr = 0.22 if ln == 9 else 0.15
		if ln == 9 and not s.low:
			hr = lerpf(0.0, 0.22, smoothstep(0.0, 1.0, clampf(s.age / 0.9, 0.0, 1.0)))
		var m1 = _actor_at(s, 1, origin1.x, origin1.z, origin1.y, yaw1, "shy" if ln == 10 else "smile", {}, -0.08 if ln == 10 else 0.02, hr)
		if ln == 10:
			_ik2(s, 1, _paw(m1, -1), m1.to_global(Vector3(-58.0, 50.0, 44.0)), "shy")
		s.targets.append(t_node.global_position)
		s.set_meta("mp_focus_pts", [hole_f])
		_aim(s, "bf_star_nose", eye, hole_f, 38.0, 0.005)
		return

	if ln == 11:
		_actor_g(s, 0, 5.45, 3.95, 0.35, "smile", Snacks.grasp(0, "toast"), 0.06)
		_hold_prop(s, 0, "toast", -0.22)
		_actor_g(s, 1, 6.62, 4.25, -0.15, "smile", {}, 0.04)
		var m4 = _actor_g(s, 4, 6.6, 3.1, 0.15, "wow", {}, 0.0, _sway(s, 5.0, 0.1))
		_ik2(s, 4, m4.to_global(Vector3(-64.0, 96.0, 32.0)), m4.to_global(Vector3(64.0, 96.0, 32.0)), "wow")
		_aim(s, "bf_hat_find", Vector3(6.1, 1.56, 5.85), Vector3(6.2, 1.0, 3.6), 40.0, 0.05)
		return

	if ln == 12:
		# Bibi 拿星孔吐司，星孔只框 Yesbi 的帽子（脸在星孔外下方）
		var m2 = _actor_g(s, 2, 5.65, 4.15, 0.55, "smile")
		var t_pos = m2.to_global(Vector3(0.0, 50.0, 46.0))
		var t_node: Node3D = s.props.hold(s.art, 2, "toast", -0.08, 0)
		var y4_xz = Vector2(6.75, 2.5)
		var M_target = 2.62
		var eye = Vector3(5.0, 0.78, 4.9)
		for k in 3:
			_put(t_node, t_pos, _face_basis(t_pos, eye), 1.0)
			var hole_c = t_node.to_global(Vector3(0.0, HOLE_CY, 0.0))
			# 由 Yesbi 站位估帽高
			var g4 = s.sim.nav.ground(1, y4_xz)
			var m4_tmp = s.art.models[4]
			var yaw_tmp = _yaw_to(Vector3(y4_xz.x, 0, y4_xz.y), eye)
			m4_tmp.position = Vector3(y4_xz.x, g4, y4_xz.y)
			m4_tmp.rotation = Vector3(0, yaw_tmp, 0)
			m4_tmp.animate({}, "beam", 0.0, false)
			var hat_c = _hat_p(m4_tmp) + Vector3(0.0, 0.006, 0.0)
			var L_hat = hole_c.distance_to(hat_c)
			var d_cam = L_hat / (M_target - 1.0)
			var dir = (hat_c - hole_c).normalized()
			eye = hole_c - dir * d_cam
		# 最终对齐一次 toast 朝向 eye，并按最终射线水平交点精确摆 Yesbi（脚在地面）
		_put(t_node, t_pos, _face_basis(t_pos, eye), 1.0)
		var hole_f = t_node.to_global(Vector3(0.0, HOLE_CY, 0.0))
		var dir_f = (hole_f - eye).normalized()
		var g4_f = s.sim.nav.ground(1, y4_xz)
		var m4_pre = s.art.models[4]
		m4_pre.rotation = Vector3(0, 0.0, 0.0)
		m4_pre.position = Vector3(0, 0, 0)
		m4_pre.animate({}, "beam", 0.0, false)
		var hat_rel_y = _hat_p(m4_pre).y # m4_pre 在原点时帽中心世界 y 即相对高度
		# 射线在帽中心高度的水平交点
		var target_hat_y = g4_f + hat_rel_y
		var t_al = (target_hat_y - eye.y) / maxf(dir_f.y, 0.05)
		var on_ray_h = eye + dir_f * t_al
		var yaw4 = _yaw_to(on_ray_h, eye)
		m4_pre.rotation = Vector3(0, yaw4, 0)
		m4_pre.position = Vector3.ZERO
		m4_pre.animate({}, "beam", 0.0, false)
		var hat_h_off = _hat_p(m4_pre) # position 为 0，故即相对原点偏移
		var origin4_xz = Vector2(on_ray_h.x - hat_h_off.x, on_ray_h.z - hat_h_off.z)
		var m4 = _actor_at(s, 4, origin4_xz.x, origin4_xz.y, s.sim.nav.ground(1, origin4_xz), yaw4, "beam")
		_ik2(s, 2, t_pos + t_node.global_basis * Vector3(-0.18, -0.055, -0.03), t_pos + t_node.global_basis * Vector3(0.18, -0.055, -0.03), "smile")
		s.targets.append(t_node.global_position)
		_aim(s, "bf_hat_hole", eye, t_node.to_global(Vector3(0.0, HOLE_CY, 0.0)), 38.0, 0.008)
		return

	if ln == 13:
		var stool = _node(s, "mp_stool")
		var st_xz = Vector2(6.85, 2.85)
		var g_st = s.sim.nav.ground(1, st_xz)
		_put(stool, Vector3(st_xz.x, g_st, st_xz.y), Basis.IDENTITY, 1.0)
		var hop = sin(clampf(s.age / 0.65, 0.0, 1.0) * PI) * 0.09 if (not s.low and s.age < 0.65) else 0.0
		var m4 = _actor_at(s, 4, st_xz.x, st_xz.y, g_st + 0.275 + hop, -0.12, "beam")
		_ik2(s, 4, m4.to_global(Vector3(-72.0, 104.0, 38.0)), m4.to_global(Vector3(72.0, 104.0, 38.0)), "beam")
		_actor_g(s, 2, 5.72, 3.68, 0.52, "smile", Snacks.grasp(2, "toast"), -0.08)
		_hold_prop(s, 2, "toast", -0.25)
		_actor_g(s, 0, 7.68, 3.78, -0.55, "smile", {}, 0.06)
		_aim(s, "bf_stool", Vector3(6.3, 1.56, 5.75), Vector3(6.6, 1.02, 3.2), 40.0, 0.05)
		return

	var tray = _node(s, "mp_tray")
	var tray_basis = Basis(Vector3.RIGHT, 0.42)
	if ln == 14:
		_actor_g(s, 3, 6.55, 3.55, 0.08, "smile", {}, 0.04)
		var tray_pos = Vector3(6.55, 0.86, 4.02)
		_put(tray, tray_pos, tray_basis, 1.0)
		for k in 5:
			var a = TAU * float(k) / 5.0 - PI * 0.5
			var p = tray_pos + tray_basis * Vector3(cos(a) * 0.12, 0.022, sin(a) * 0.12)
			_put(s.props.hold(s.art, k % 5, "toast_star", 0.0, 30 + k), p, _lay_flat_basis(a), 0.42)
		_ik2(s, 3, tray_pos + tray_basis * Vector3(-0.21, -0.015, 0.0), tray_pos + tray_basis * Vector3(0.21, -0.015, 0.0), "smile")
		_actor_g(s, 0, 5.42, 3.88, 0.55, "beam", {}, -0.05)
		_actor_g(s, 1, 7.68, 3.88, -0.45, "smile", {}, 0.0)
		s.targets.append(tray_pos)
		_aim(s, "bf_stars_plate", Vector3(6.45, 1.62, 6.05), Vector3(6.52, 0.98, 3.8), 38.0, 0.04)
		return

	if ln == 15:
		_actor_g(s, 3, 6.65, 3.62, 0.1, "smile", {}, 0.04)
		var tray_pos = Vector3(6.62, 0.88, 4.05)
		_put(tray, tray_pos, tray_basis, 1.0)
		for k in 3:
			var a = TAU * float(k) / 3.0 - PI * 0.5
			var p = tray_pos + tray_basis * Vector3(cos(a) * 0.11, 0.022, sin(a) * 0.11)
			_put(s.props.hold(s.art, k, "toast_star", 0.0, 40 + k), p, _lay_flat_basis(a), 0.44)
		_ik2(s, 3, tray_pos + tray_basis * Vector3(-0.21, -0.015, 0.0), tray_pos + tray_basis * Vector3(0.21, -0.015, 0.0), "smile")
		_actor_g(s, 2, 5.05, 4.15, 0.55, "smile")
		_hold_prop(s, 2, "toast_star", -0.2)
		_actor_g(s, 4, 7.82, 4.0, -0.5, "beam")
		_hold_prop(s, 4, "toast_star", -0.2)
		var m0 = _actor_g(s, 0, 6.08, 4.58, 0.35, "wow")
		_ik2(s, 0, m0.to_global(Vector3(-36.0, 45.0, 46.0)), m0.to_global(Vector3(40.0, 52.0, 54.0)), "wow")
		s.targets.append(tray_pos)
		_aim(s, "bf_stars_three", Vector3(6.55, 1.78, 6.35), Vector3(6.55, 1.0, 3.95), 41.0, 0.05)
		return

	_actor_g(s, 0, 6.0, 3.85, 0.48, "wow" if ln == 16 else "smile")
	_actor_g(s, 1, 7.12, 3.78, -0.48, "smile" if ln != 18 else "beam")
	var m0b = s.art.models[0]
	var tucked_pos = m0b.to_global(Vector3(0.0, 50.0, 63.0))
	_put(s.props.hold(s.art, 0, "toast_star", 0.0, 55), tucked_pos, _face_basis(tucked_pos, Vector3(6.5, 1.45, 5.8)) * Basis(Vector3.FORWARD, 0.2), 0.56)
	s.targets.append(tucked_pos)

	if ln == 16:
		_ik2(s, 0, _paw(m0b, -1), tucked_pos + Vector3(-0.08, -0.08, 0.04), "wow")
		_ik2(s, 1, _paw(s.art.models[1], -1), tucked_pos + Vector3(0.07, -0.03, 0.05), "smile")
	elif ln == 17:
		_ik2(s, 0, tucked_pos + Vector3(-0.075, -0.11, 0.03), tucked_pos + Vector3(0.075, -0.11, 0.03), "beam")
		_hold_prop(s, 1, "toast_star", -0.18, 1)
	elif ln == 18:
		_ik2(s, 0, tucked_pos + Vector3(-0.075, -0.11, 0.03), tucked_pos + Vector3(0.075, -0.11, 0.03), "smile")
		var st1 = _hold_prop(s, 1, "toast_star", -0.15, 1)
		var kn = _node(s, "mp_knife")
		kn.show()
		var right_hold = st1.global_position + Vector3(0.09, 0.03 + _sway(s, 6.0, 0.018), 0.045)
		var jam_dir = (st1.global_position - right_hold).normalized()
		_put(kn, right_hold + jam_dir * 0.03, _basis_from_z(jam_dir), 1.0)
		_ik2(s, 1, _paw(s.art.models[1], -1), right_hold - jam_dir * 0.04, "beam")
		s.targets.append(kn.global_position)
	_aim(s, "bf_collar", Vector3(6.45, 1.42, 5.75), Vector3(6.52, 0.98, 3.8), 37.0, 0.035)


static func n_target_for(hole_c: Vector3, dir: Vector3, target_y: float) -> Vector3:
	var t = (target_y - hole_c.y) / (dir.y if absf(dir.y) > 0.05 else (0.05 if dir.y >= 0.0 else -0.05))
	return hole_c + dir * maxf(t, 0.2)


# ---------------------------------------------------------------------------
# 3. stockings：袜子往哪儿挂
# ---------------------------------------------------------------------------

static func _stockings(s) -> void:
	var ln: int = s.line
	_base(s, 7.8, 4.3)

	if ln <= 6:
		_hanging_four(s, true, true, true)
		var bibi_pose = {}
		if ln in [3, 5]:
			bibi_pose["right_hand"] = Transform3D(Basis(Vector3.BACK, -0.3), Vector3(-18.0, 24.0, 50.0))
		_actor_g(s, 2, 7.65, 4.12, -0.38, "huffy" if ln in [3, 5] else "smile", bibi_pose, 0.04)
		_actor_g(s, 3, 8.78, 4.38, 0.1, "smile" if ln == 4 else "shy", {}, 0.22 if ln == 6 else 0.06, 0.08 if ln == 4 else 0.0)
		_actor_g(s, 1, 5.25, 4.5, 0.52, "shy" if ln == 2 else "smile", {}, 0.06 if ln == 2 else 0.0)
		_actor_g(s, 0, 6.45, 4.3, 0.45, "smile")
		if ln in [0, 1, 2]:
			var mug = _node(s, "mp_mug")
			mug.show()
			_ik2(s, 0, _paw(s.art.models[0], -1) + Vector3(-0.03, 0.02, 0.02), _paw(s.art.models[0], 1), "smile")
			_put(mug, _paw(s.art.models[0], -1) + Vector3(0.0, 0.02, 0.03), Basis.IDENTITY, 1.0)
			s.targets.append(mug.global_position)
		_aim(s, "st_gossip", Vector3(7.55, 1.88, 6.85), Vector3(7.85, 1.06, 3.95), 42.0, 0.055)
		return

	var fifth = _node(s, "mp_fifth")
	fifth.get_node("Bulge").visible = true
	fifth.get_node("Peek").visible = ln <= 8

	if s.hot == "stocking":
		# cue stocking 提示期分组近景：Yesbi 抱沉袜、Banban 托底、Nobi 轻拍、Bibi 在左侧看（4 人分组）
		_hanging_four(s, true, true, false)
		_actor_g(s, 4, 7.75, 4.35, 0.12, "beam")
		_actor_g(s, 3, 8.78, 4.4, -0.35, "smile")
		_actor_g(s, 0, 6.55, 4.42, 0.35, "smile")
		_actor_g(s, 2, 5.35, 4.3, 0.5, "smile")
		var shake_y = _sway(s, 18.0, 0.012)
		var center_y = s.art.models[4].to_global(Vector3(0.0, 74.0, 42.0)) + Vector3(0.0, 0.05 + shake_y, 0.08)
		var b5 = _face_basis(center_y, Vector3(7.6, 1.4, 6.0)) * Basis(Vector3.FORWARD, -0.35 + _sway(s, 18.0, 0.06))
		_put(fifth, center_y, b5, 1.0)
		_ik2(s, 4, center_y + b5 * Vector3(-0.07, -0.11, 0.03), center_y + b5 * Vector3(0.07, -0.11, 0.03), "beam")
		_ik2(s, 3, _paw(s.art.models[3], -1), center_y + b5 * Vector3(0.06, -0.15, 0.02), "smile")
		_ik2(s, 0, _paw(s.art.models[0], -1), center_y + Vector3(-0.12, 0.05, 0.04), "smile")
		s.targets.append(fifth.global_position)
		_aim(s, "st_shake_ready", Vector3(7.65, 1.74, 6.35), Vector3(7.8, 0.98, 4.25), 41.0, 0.05)
		return

	if ln == 7:
		# 抖袜后一张相片正面朝下落到掌心平台，多只爪子按住又抬起
		_hanging_four(s, true, true, false)
		_actor_g(s, 4, 7.85, 4.3, 0.12, "smile")
		_actor_g(s, 3, 8.82, 4.4, -0.38, "huffy")
		_actor_g(s, 0, 6.75, 4.42, 0.35, "smile")
		_actor_g(s, 2, 5.75, 4.45, 0.5, "smile")
		var shake_d = 0.0 if s.low else exp(-s.age * 3.5) * sin(s.age * 26.0) * 0.05
		var m4 = s.art.models[4]
		var fy = m4.to_global(Vector3(0.0, 74.0, 42.0)) + Vector3(0.0, 0.05, 0.08)
		_put(fifth, fy, _face_basis(fy, Vector3(7.5, 1.4, 6.0)) * Basis(Vector3.FORWARD, 0.45 + shake_d), 1.0)
		var cuff_start = fifth.to_global(Vector3(0.0, 0.19, 0.0))
		var center_hold = Vector3(7.55, 0.82, 4.62)
		var u_out = _prog(s, 0.8, 7)
		var cp = cuff_start.lerp(center_hold, u_out)
		var flat_b = Basis(Vector3.UP, 0.15) * Basis(Vector3.RIGHT, PI * 0.5)
		_put(_node(s, "mp_shared_card"), cp, flat_b, 1.0)
		_ik2(s, 4, center_hold + Vector3(-0.09, -0.03, 0.02), center_hold + Vector3(0.06, -0.03, 0.04), "smile")
		var lift_off = 1.0 if s.low else clampf((s.age - 0.55) / 0.7, 0.0, 1.0)
		var b_stop = center_hold.lerp(m3_stop_ref(s), lift_off)
		_ik2(s, 3, _paw(s.art.models[3], -1), b_stop, "huffy")
		_ik2(s, 0, center_hold + Vector3(-0.05, 0.045 + lift_off * 0.1, 0.04), _paw(s.art.models[0], 1), "smile")
		s.targets.append(cp)
		_aim(s, "st_card_drop", Vector3(7.4, 1.8, 6.1), Vector3(7.55, 0.95, 4.5), 38.0, 0.045)
		return

	if ln == 8:
		# Yesbi 洗过手了 + 翻面相片
		_hanging_four(s, true, false, false)
		_actor_g(s, 4, 7.95, 4.3, 0.12, "smile")
		_actor_g(s, 3, 8.88, 4.4, -0.38, "smile")
		_actor_g(s, 0, 6.85, 4.45, 0.35, "smile")
		_actor_g(s, 2, 5.6, 4.45, 0.5, "smile")
		var cp8 = Vector3(7.48, 0.84, 4.58)
		var u_flip = smoothstep(0.0, 1.0, _prog(s, 0.75, 8))
		var flip_ang = lerpf(PI * 0.5, -PI * 0.5 + 0.35, u_flip)
		_put(_node(s, "mp_shared_card"), cp8, Basis(Vector3.UP, 0.1) * Basis(Vector3.RIGHT, flip_ang), 1.0)
		_ik2(s, 4, cp8 + Vector3(-0.11, -0.03, 0.02), s.art.models[4].to_global(Vector3(64.0, 106.0, 44.0)), "smile")
		_ik2(s, 3, cp8 + Vector3(0.1, -0.03, 0.02), _paw(s.art.models[3], 1), "smile")
		s.targets.append(cp8)
		_aim(s, "st_flip_smell", Vector3(7.4, 1.54, 5.95), Vector3(7.55, 0.98, 4.45), 38.0, 0.04)
		return

	if ln == 9:
		# 一人一张：四张真实卡分到四朋友手里，Banban 空手站旁
		var owners = [[0, 5.28, 4.32, 0.28, 0], [1, 6.22, 4.56, 0.18, 1], [2, 7.18, 4.35, -0.1, 2], [4, 8.12, 4.58, -0.28, 3]]
		for item in owners:
			var oi = int(item[0])
			_actor_g(s, oi, float(item[1]), float(item[2]), float(item[3]), "smile")
			var mc = s.art.models[oi]
			var cc = mc.to_global(Vector3(0.0, 50.0 if oi != 4 else 72.0, 52.0)) + Vector3(0.0, 0.04, 0.04)
			_place_card(s, _node(s, "mp_card" + str(int(item[4]))), oi, cc, Vector3(6.9, 1.4, 6.3), -0.06, 0.92, "smile")
		_actor_g(s, 3, 8.78, 4.32, -0.4, "beam", {}, 0.05)
		_hanging_four(s, true, false, true)
		_aim(s, "st_four_cards", Vector3(6.85, 1.66, 6.6), Vector3(6.95, 1.02, 4.35), 41.0, 0.045)
		return

	# ln >= 10：Nobi 催 Banban 松手，只剩 Banban 一只爪按着
	var m0 = _actor_g(s, 0, 6.32, 4.18, 0.35, "grin")
	var eye10 = Vector3(6.65, 1.42, 5.85)
	var c_center = m0.to_global(Vector3(8.0, 48.0, 56.0)) + Vector3(0.0, 0.05, 0.06) + Vector3(-_sway(s, 4.5, 0.01), 0.0, 0.0)
	_place_card(s, _node(s, "mp_card0"), 0, c_center, eye10, 0.0, 1.0, "grin")
	_actor_g(s, 3, 7.32, 4.28, -0.48, "shy")
	# Nobi 手已托卡下沿，Banban 左手（内侧手）按在卡片右上边缘
	_ik1(s, 3, -1, _node(s, "mp_card0").to_global(Vector3(CARD_W * 0.28, CARD_H * 0.42, 0.015)), "shy")
	_aim(s, "st_last_paw", eye10, c_center + Vector3(0.08, 0.06, 0.0), 38.0, 0.035)


static func m3_stop_ref(s) -> Vector3:
	return s.art.models[3].to_global(Vector3(48.0, 62.0, 36.0))


# ---------------------------------------------------------------------------
# 4. prints：昨天你站在哪儿
# ---------------------------------------------------------------------------

static func _prints(s) -> void:
	var ln: int = s.line
	_base(s, 6.9, 4.3)

	if ln <= 2:
		_hanging_four(s, true, false, false)
		if ln == 0 and (s.hot == "print" or not _cue_done(s, 0, "print")):
			var m0 = _actor_g(s, 0, 6.45, 4.12, 0.18, "smile")
			_actor_g(s, 1, 7.38, 4.32, -0.35, "smile")
			_actor_g(s, 3, 5.48, 4.35, 0.45, "smile")
			var eye_p = Vector3(6.5, 1.34, 5.62)
			var center = m0.to_global(Vector3(0.0, 50.0, 56.0)) + Vector3(0.0, 0.04, 0.03)
			var b_vis = _face_basis(center, eye_p)
			_put(_node(s, "mp_card0"), center, b_vis * Basis(Vector3.UP, PI), 1.0)
			_ik2(s, 0, center + b_vis * Vector3(-CARD_W * 0.34, -CARD_H * 0.52, -0.03), center + b_vis * Vector3(CARD_W * 0.34, -CARD_H * 0.52, -0.03), "smile")
			s.targets.append(center)
			_aim(s, "pr_flip_back", eye_p, center, 37.0, 0.03)
			return
		if ln == 0:
			# 翻开第一张照片（翻牌动画展示背面->card(0) 正面）
			var m0f = _actor_g(s, 0, 6.45, 4.12, 0.18, "wow")
			_actor_g(s, 1, 7.38, 4.32, -0.35, "smile")
			_actor_g(s, 3, 5.48, 4.35, 0.45, "smile")
			var eye_p = Vector3(6.5, 1.36, 5.65)
			var center = m0f.to_global(Vector3(0.0, 50.0, 56.0)) + Vector3(0.0, 0.04, 0.03)
			var b_vis = _face_basis(center, eye_p)
			var flip = lerpf(PI, 0.0, smoothstep(0.0, 1.0, _prog(s, 0.65, 0)))
			_put(_node(s, "mp_card0"), center, b_vis * Basis(Vector3.UP, flip), 1.0)
			_ik2(s, 0, center + b_vis * Vector3(-CARD_W * 0.33, -CARD_H * 0.52, -0.035), center + b_vis * Vector3(CARD_W * 0.33, -CARD_H * 0.52, -0.035), "wow")
			s.targets.append(center)
			_aim(s, "pr_flip_back", eye_p, center, 37.0, 0.03)
			return
		var eye2 = Vector3(6.8, 1.42, 6.15)
		_actor_g(s, 0, 6.05, 4.12, 0.22, "grin" if ln == 2 else "smile")
		_actor_g(s, 1, 7.58, 4.12, -0.2, "beam" if ln == 1 else "smile")
		_actor_g(s, 2, 8.58, 4.42, -0.48, "smile")
		var m0b = s.art.models[0]
		var m1b = s.art.models[1]
		var c0_c = m0b.to_global(Vector3(-6.0, 50.0, 56.0)) + Vector3(-0.05, 0.04, 0.06)
		var c1_c = m1b.to_global(Vector3(6.0, 52.0 if ln == 1 else 50.0, 56.0)) + Vector3(0.05, 0.05, 0.06)
		_place_card(s, _node(s, "mp_card0"), 0, c0_c, eye2, -0.06 if ln == 1 else 0.02, 1.0)
		_place_card(s, _node(s, "mp_card1"), 1, c1_c, eye2, -0.04 if ln == 1 else 0.0, 1.0)
		_aim(s, "pr_two_cards", eye2, Vector3(6.85, 1.02, 4.22), 40.0, 0.04)
		return

	if s.hot == "match" or ln in [3, 4, 5]:
		# 紧凑三人分组近景：Nobi、Bobo 在前托两张卡，说话人从后侧面探入（纵深压缩横向跨度，让拼接照片占足画面）
		_hanging_four(s, false, false, false)
		_actor_g(s, 0, 6.48, 4.06, 0.16, "smile")
		_actor_g(s, 1, 7.28, 4.26, -0.16, "smile" if ln != 4 else "beam")
		if ln == 4 and s.hot == "":
			_actor_g(s, 4, 5.84, 3.8, 0.45, "beam")
		elif ln == 3 or s.hot == "match":
			_actor_g(s, 2, 7.95, 3.74, -0.48, "beam")
		else:
			_actor_g(s, 3, 7.92, 3.76, -0.48, "grin")
			_hold_prop(s, 3, "camera", -0.1, 2)

		var eye_m = Vector3(6.88, 1.3, 5.64)
		var c_des = Vector3(6.88, 0.88, 4.34)
		var b_pair = _face_basis(c_des, eye_m)
		var u_join = 0.0
		if s.hot != "match":
			u_join = 1.0 if (s.low or ln > 3) else smoothstep(0.0, 1.0, clampf(s.age / 0.55, 0.0, 1.0))
		var gap_half = lerpf(0.085, 0.0, u_join)
		var yaw_off = lerpf(0.18, 0.0, u_join)
		var dy_off = lerpf(0.016, 0.0, u_join)
		var p0 = c_des + b_pair * Vector3(-CARD_W * 0.5 - gap_half, dy_off, 0.0)
		var p1 = c_des + b_pair * Vector3(CARD_W * 0.5 + gap_half, -dy_off, 0.0)
		var b0 = b_pair
		var b1 = b_pair
		if u_join < 1.0:
			b0 = (b_pair * Basis(Vector3.UP, yaw_off)).orthonormalized()
			b1 = (b_pair * Basis(Vector3.UP, -yaw_off)).orthonormalized()
		var n0 = _node(s, "mp_pair0")
		var n1 = _node(s, "mp_pair1")
		_put(n0, p0, b0, 1.0)
		_put(n1, p1, b1, 1.0)
		s.targets.append(c_des)
		_ik2(s, 0, p0 + b_pair * Vector3(-CARD_W * 0.44, -CARD_H * 0.52, -0.035), p0 + b_pair * Vector3(CARD_W * 0.2, -CARD_H * 0.62, -0.035), "smile")
		_ik2(s, 1, p1 + b_pair * Vector3(-CARD_W * 0.2, -CARD_H * 0.62, -0.035), p1 + b_pair * Vector3(CARD_W * 0.44, -CARD_H * 0.52, -0.035), "smile")
		if ln == 3 and s.hot != "match" and (2 in s.marked):
			var m2 = s.art.models[2]
			var seam_pt = c_des
			var shoulder = m2.to_global(Vector3(-30.0, 46.0, 28.0))
			var dir_s = (seam_pt - shoulder).normalized()
			_ik2(s, 2, _paw(m2, -1), shoulder + dir_s * 0.23, "beam")
		elif ln == 4 and s.hot == "" and (4 in s.marked):
			var m4p = s.art.models[4]
			var tip_hint = c_des + b_pair * Vector3(-0.02, 0.0, 0.0)
			var sh4 = m4p.to_global(Vector3(40.0, 88.0, 34.0))
			var dir_t = (tip_hint - sh4).normalized()
			_ik2(s, 4, _paw(m4p, -1), sh4 + dir_t * 0.15, "beam")
		s.set_meta("mp_focus_pts", [
			n0.to_global(Vector3(-CARD_W * 0.5, CARD_H * 0.5, 0.0)),
			n1.to_global(Vector3(CARD_W * 0.5, CARD_H * 0.5, 0.0)),
			n0.to_global(Vector3(-CARD_W * 0.5, -CARD_H * 0.5, 0.0)),
			n1.to_global(Vector3(CARD_W * 0.5, -CARD_H * 0.5, 0.0)),
		])
		_aim(s, "pr_match_join", eye_m, c_des + Vector3(0.0, 0.02, 0.0), 36.0, 0.016)
		return

	if ln in [6, 7]:
		_hanging_four(s, true, false, false)
		_actor_g(s, 3, 6.35, 4.15, 0.2, "shy" if ln == 7 else "grin")
		_actor_g(s, 2, 7.38, 4.36, -0.5, "smile")
		var eye67 = Vector3(6.7, 1.38, 5.95)
		var mc3 = s.art.models[3]
		var cc = mc3.to_global(Vector3(0.0, 52.0, 56.0)) + Vector3(0.0, 0.05, 0.03)
		if ln == 7:
			cc = cc.lerp(mc3.to_global(Vector3(0.0, 48.0, 44.0)), 0.4)
		_place_card(s, _node(s, "mp_card2"), 3, cc, eye67, -0.05 if ln == 6 else 0.08, 0.92, "shy" if ln == 7 else "grin")
		if ln == 6:
			_ik2(s, 2, _paw(s.art.models[2], -1), cc + Vector3(0.16, 0.02, 0.04), "smile")
		_aim(s, "pr_card2_selfie", eye67, Vector3(6.8, 1.0, 4.25), 38.0, 0.04)
		return

	if ln in [8, 9, 10]:
		_hanging_four(s, false, false, false)
		var eye8 = Vector3(6.75, 1.34, 5.85)
		_actor_g(s, 4, 6.22, 4.12, 0.22, "pout" if ln == 8 else ("smile" if ln == 9 else "beam"))
		_actor_g(s, 3, 7.25, 4.38, -0.45, "grin" if ln == 9 else "smile")
		var m4 = s.art.models[4]
		var cc = m4.to_global(Vector3(0.0, 74.0, 54.0)) + Vector3(0.0, 0.04, 0.05)
		var cn = _node(s, "mp_card3")
		_place_card(s, cn, 4, cc, eye8, -0.04, 1.0, "pout" if ln == 8 else "beam")
		if ln == 10:
			var cb = cn.global_basis.orthonormalized()
			_ik2(s, 4, cc + cb * Vector3(-CARD_W * 0.36, -CARD_H * 0.55, -0.03), cc + cb * Vector3(-CARD_W * 0.19, -CARD_H * 0.42, 0.045), "beam")
		_aim(s, "pr_card3_soup", eye8, Vector3(6.65, 0.98, 4.25), 38.0, 0.04)
		return

	# ln 11..13：鞋里那只袜子与挂着的第五只袜（第五只挂在伸手可及的低高度）
	_hanging_four(s, true, false, false)
	var hook = _node(s, "mp_hook5")
	var hk_xz = Vector2(8.12, 4.16)
	var g_hk = s.sim.nav.ground(1, hk_xz)
	_put(hook, Vector3(hk_xz.x, g_hk, hk_xz.y), Basis(Vector3.UP, -0.3), 1.0)
	var fifth_h = _node(s, "mp_fifth")
	fifth_h.get_node("Bulge").visible = false
	fifth_h.get_node("Peek").visible = false
	_put(fifth_h, hook.global_transform * Vector3(-0.04, 0.27, 0.06), Basis.from_euler(Vector3(0, -0.35, 0.06)), 1.0)
	# 袜肚靠外侧低点（手能按到的高度）
	var belly_w = fifth_h.to_global(Vector3(-0.055, -0.055, 0.035))
	# 让袜肚高度不低于地面 + .17 且便于 Banban 摸
	if belly_w.y < g_hk + 0.17:
		var lift_f = (g_hk + 0.18) - belly_w.y
		fifth_h.global_transform = Transform3D(fifth_h.global_basis.orthonormalized(), fifth_h.global_position + Vector3(0, lift_f, 0))
		belly_w = fifth_h.to_global(Vector3(-0.055, -0.055, 0.035))

	_actor_g(s, 0, 6.3, 4.44, 0.55, "smile")
	_actor_g(s, 2, 8.84, 4.52, -0.5, "smile")
	if ln == 11:
		_actor_g(s, 3, 7.45, 4.42, 0.18, "wow")
		_ik2(s, 3, _paw(s.art.models[3], -1), s.art.models[3].to_global(Vector3(-24.0, 22.0, 44.0)), "wow")
		_ik2(s, 0, _paw(s.art.models[0], -1), s.art.models[3].to_global(Vector3(-20.0, 20.0, 40.0)), "smile")
		_put(_node(s, "mp_sock"), s.art.models[3].parts.right_foot.global_position + Vector3(0, -0.012, 0.018), Basis(Vector3.UP, s.art.models[3].rotation.y), 0.85)
	elif ln == 12:
		var pf = {"right_foot": Transform3D(Basis.IDENTITY, Vector3(0.0, 26.0, 18.0))}
		_actor_at(s, 3, 7.45, 4.42, s.sim.nav.ground(1, Vector2(7.45, 4.42)), 0.22, "grin", pf, 0.18)
		var m3b = s.art.models[3]
		_put(_node(s, "mp_sock"), m3b.parts.right_foot.global_position + Vector3(0, -0.018, 0.022), Basis(Vector3.UP, m3b.rotation.y), 0.85)
		_hold_prop(s, 3, "camera", -0.12)
	else:
		# line 13：Banban 站在袜肚左旁，伸右手摸上去（站位由 belly_w 反推保证在可达包络内）
		var b_xz13 = Vector2(belly_w.x - 0.16, belly_w.z + 0.1)
		_actor_g(s, 3, b_xz13.x, b_xz13.y, 0.35, "smile")
		_ik1(s, 3, 1, belly_w, "smile")
		_ik1(s, 2, -1, fifth_h.to_global(Vector3(0.05, 0.02, 0.05)), "smile")
	s.targets.append(fifth_h.global_position)
	_aim(s, "pr_fifth_sock", Vector3(7.5, 1.56, 6.28), Vector3(7.65, 0.98, 4.28), 39.0, 0.045)


# ---------------------------------------------------------------------------
# 5. parcel：最底下还有一个
# ---------------------------------------------------------------------------

static func _parcel(s) -> void:
	var ln: int = s.line
	_base(s, 6.7, 4.2)
	var gift_done = _cue_done(s, 4, "gift")
	var box = _node(s, "mp_parcel_box")
	var lid = box.get_node("BoxLid") as Node3D
	var bottom = box.get_node("BoxBottom") as Node3D
	var rib = lid.get_node("Ribbon") as Node3D
	var bow = rib.get_node("Bow") as Node3D
	var loop_l = bow.get_node("LoopL") as Node3D
	var loop_r = bow.get_node("LoopR") as Node3D
	var tails = rib.get_node("Tails") as Node3D
	var inner_album = _node(s, "mp_inner_album")

	bottom.position = Vector3.ZERO
	bottom.visible = true
	lid.visible = true
	rib.visible = true
	inner_album.hide()

	if ln <= 3 or s.hot == "gift":
		_actor_g(s, 3, 6.68, 4.16, 0.16, "smile" if ln != 4 else "beam")
		_actor_g(s, 1, 7.72, 4.38, -0.48, "smile" if ln != 0 else "beam")
		_actor_g(s, 0, 5.58, 4.4, 0.5, "smile")
		var turn = 0.0
		if ln == 3 and s.hot != "gift":
			turn = PI * (1.0 if s.low else smoothstep(0.0, 1.0, clampf(s.age / 0.65, 0.0, 1.0)))
		var box_center = s.art.models[3].to_global(Vector3(0.0, 50.0, 54.0)) + Vector3(0.0, 0.03, 0.03)
		var eye_p = Vector3(6.85, 1.38, 5.88) if turn > 1.5 else Vector3(6.6, 1.4, 5.95)
		var b_face = _face_basis(box_center, eye_p)
		var b_box = (b_face * Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -0.12 if turn < 1.5 else 0.05)).orthonormalized()
		_put(box, box_center, b_box, 1.0)
		lid.position = Vector3(0.0, 0.115, 0.0)
		lid.rotation = Vector3.ZERO
		bow.position = Vector3.ZERO
		loop_l.position = Vector3(-0.05, 0.055, 0.0)
		loop_r.position = Vector3(0.05, 0.055, 0.0)
		tails.position = Vector3(_sway(s, 3.0, 0.003), 0.0, 0.0)
		_ik2(s, 3, box_center + b_box * Vector3(-0.17, -0.05, -0.01), box_center + b_box * Vector3(0.17, -0.05, -0.01), "smile")
		s.targets.append(box_center)

		if ln == 0 or ln == 1:
			_ik2(s, 1, _paw(s.art.models[1], -1), box.to_global(Vector3(-0.042, 0.14, 0.09)), "smile")
		elif s.hot == "gift":
			_ik2(s, 1, _paw(s.art.models[1], -1), box_center + b_box * Vector3(0.15, 0.11, 0.06), "smile")
			_ik2(s, 0, _paw(s.art.models[0], -1), box_center + b_box * Vector3(-0.14, -0.08, 0.06), "smile")
		if turn > 1.5:
			var star_pt = box.to_global(Vector3(-0.055, 0.022, -0.0764))
			s.set_meta("mp_focus_pts", [star_pt, box.to_global(Vector3(0.16, 0.12, -0.075)), box.to_global(Vector3(-0.16, -0.12, -0.075))])
		_aim(s, "prc_wrap_back" if turn > 1.5 else "prc_wrap_front", eye_p, box_center, 37.0, 0.035)
		return

	# gift 已解开：拆丝带、掀盖、取出小相册
	var u_untie = 1.0 if (s.low or ln > 4) else smoothstep(0.0, 1.0, clampf(s.age / 0.75, 0.0, 1.0))
	var u_lid = 1.0 if (s.low or ln > 4) else smoothstep(0.0, 1.0, clampf((s.age - 0.45) / 0.85, 0.0, 1.0))

	_actor_g(s, 3, 6.68, 4.16, 0.16, "beam" if ln in [4, 9] else "smile")
	var eye_box = Vector3(6.6, 1.42, 5.95)
	var box_center = s.art.models[3].to_global(Vector3(0.0, 50.0, 54.0)) + Vector3(0.0, 0.03, 0.03)
	var b_box = _face_basis(box_center, eye_box)
	var drop_box = 0.0
	if not s.low:
		drop_box = 1.0 if ln > 5 else (smoothstep(0.0, 1.0, clampf((s.age - 0.4) / 0.8, 0.0, 1.0)) if ln == 5 else 0.0)

	if ln >= 6:
		bottom.visible = false
		lid.visible = false
	else:
		_put(box, box_center, b_box, 1.0)
		bottom.position = Vector3(-0.05 * drop_box, -0.18 * drop_box, -0.04 * drop_box)
		lid.position = Vector3(0.0, 0.115, 0.0).lerp(Vector3(0.31, 0.2, -0.06), u_lid) + Vector3(0.0, -0.18 * drop_box, 0.0)
		lid.rotation = Vector3(0.0, 0.2 * u_lid, -1.05 * u_lid)
		rib.visible = u_untie < 0.98
		loop_l.position = Vector3(-0.05 - u_untie * 0.07, 0.055 - u_untie * 0.02, 0.0)
		loop_r.position = Vector3(0.05 + u_untie * 0.07, 0.055 - u_untie * 0.02, 0.0)
		tails.position = Vector3(-u_untie * 0.16, -u_untie * 0.04, 0.04 * u_untie)
		rib.position = Vector3(-0.32 * u_untie * u_untie, 0.14 * u_untie - 0.18 * u_untie * u_untie, 0.0)
		_ik2(s, 3, box_center + b_box * Vector3(-0.17, -0.05 - 0.18 * drop_box, -0.01), box_center + b_box * Vector3(0.17, -0.05 - 0.18 * drop_box, -0.01), "smile")
		s.targets.append(box_center)

	var lift_al = 1.0 if (s.low or ln > 4) else smoothstep(0.0, 1.0, clampf((s.age - 0.8) / 0.8, 0.0, 1.0))
	var held_al_pos = s.art.models[3].to_global(Vector3(0.0, 50.0, 58.0)) + Vector3(0.0, 0.06, 0.06)
	var al_pos = (box_center + b_box * Vector3(0.0, -0.02, 0.0)).lerp(held_al_pos, lift_al)
	var al_basis = _face_basis(al_pos, eye_box) * Basis(Vector3.RIGHT, -0.1)

	if ln == 4:
		# 刚解开的礼盒里露出小相册
		_actor_g(s, 1, 7.72, 4.38, -0.5, "smile")
		_actor_g(s, 0, 5.58, 4.4, 0.5, "smile")
		_put(inner_album, al_pos, al_basis, 0.5)
		_ik2(s, 3, al_pos + al_basis * Vector3(-0.08, -0.06, 0.02), al_pos + al_basis * Vector3(0.08, -0.06, 0.02), "beam")
		s.targets.append(al_pos)
		_aim(s, "prc_open_box", eye_box, box_center + Vector3(0.0, 0.06, 0.0), 38.0, 0.035)
		return

	if ln == 5:
		_actor_g(s, 0, 5.62, 4.38, 0.55, "beam")
		al_basis = _face_basis(al_pos, eye_box) * Basis(Vector3.UP, 0.3)
		_put(inner_album, al_pos, al_basis, 0.72)
		_ik2(s, 3, al_pos + al_basis * Vector3(0.08, -0.09, -0.02), al_pos + al_basis * Vector3(-0.08, -0.1, -0.02), "smile")
		_ik2(s, 0, _paw(s.art.models[0], -1), inner_album.to_global(Vector3(-0.125, -0.04, 0.012)), "beam")
		s.targets.append(al_pos)
		_aim(s, "prc_thread", eye_box, al_pos, 37.0, 0.035)
		return

	if ln == 6:
		_actor_g(s, 1, 7.72, 4.38, -0.5, "smile")
		_put(inner_album, al_pos, al_basis, 0.72)
		_ik2(s, 3, al_pos + al_basis * Vector3(-0.09, -0.1, -0.02), al_pos + al_basis * Vector3(0.09, -0.1, -0.02), "smile")
		var sc = _node(s, "mp_scissors")
		sc.show()
		_ik2(s, 1, _paw(s.art.models[1], -1), s.art.models[1].to_global(Vector3(-40.0, 50.0, 48.0)), "smile")
		_put(sc, _paw(s.art.models[1], -1) + Vector3(0.0, 0.01, 0.035), Basis(Vector3.UP, -0.5) * Basis(Vector3.RIGHT, -0.5), 0.85)
		s.targets.append(al_pos)
		_aim(s, "prc_scissors", eye_box, Vector3(6.85, 1.0, 4.25), 38.0, 0.04)
		return

	if ln == 7:
		# Nobi 两只手按着角，Yesbi 凑近看那个位置
		_actor_g(s, 0, 5.96, 4.38, 0.55, "smile")
		_actor_g(s, 4, 5.38, 4.68, 0.72, "wow")
		al_pos = Vector3(6.36, 0.82, 4.42)
		al_basis = _face_basis(al_pos, Vector3(6.25, 1.3, 5.85))
		_put(inner_album, al_pos, al_basis, 0.8)
		_ik2(s, 3, _paw(s.art.models[3], -1), inner_album.to_global(Vector3(0.09, -0.08, -0.01)), "smile")
		var pressed_corner = inner_album.to_global(Vector3(-0.115, -0.075, 0.012))
		_ik2(s, 0, pressed_corner + Vector3(-0.015, 0.015, 0.02), pressed_corner + Vector3(0.03, -0.01, 0.03), "smile")
		_ik2(s, 4, _paw(s.art.models[4], -1), s.art.models[4].to_global(Vector3(-45.0, 54.0, 40.0)), "wow")
		s.targets.append(pressed_corner)
		_aim(s, "prc_pressed_spot", Vector3(6.25, 1.28, 5.75), pressed_corner + Vector3(0.05, 0.02, 0.0), 37.0, 0.035)
		return

	if ln == 8:
		_actor_g(s, 0, 5.52, 4.4, 0.55, "smile")
		_actor_g(s, 4, 7.62, 4.45, -0.5, "smile")
		al_pos = Vector3(6.5, 0.88, 4.38)
		al_basis = _face_basis(al_pos, eye_box)
		_put(inner_album, al_pos, al_basis, 0.76)
		_ik2(s, 3, al_pos + Vector3(0.06, -0.07, -0.02), al_pos + Vector3(-0.06, -0.07, -0.02), "smile")
		_ik2(s, 4, _paw(s.art.models[4], -1), inner_album.to_global(Vector3(0.237, -0.015, -0.115)), "smile")
		s.targets.append(al_pos)
		_aim(s, "prc_ear_tab", eye_box, al_pos, 38.0, 0.04)
		return

	# ln == 9：“这么长！帮我接一下那头！”
	inner_album.visible = true
	_actor_g(s, 2, 5.72, 4.22, 0.45, "wow")
	_actor_g(s, 0, 8.05, 4.45, -0.5, "smile")
	var p_al = Vector3(6.38, 0.88, 4.44)
	var b_al = _face_basis(p_al, Vector3(6.4, 1.35, 5.9))
	var u_len = 1.0 if s.low else smoothstep(0.0, 1.0, clampf(s.age / 1.0, 0.0, 1.0))
	var sx = lerpf(0.5, 1.0, u_len) * 0.95
	inner_album.global_transform = Transform3D(b_al * Basis.from_scale(Vector3(sx, 0.95, 0.95)), p_al)
	inner_album.show()
	var far_left = inner_album.to_global(Vector3(-0.295, -0.02, -0.12))
	var near_right = inner_album.to_global(Vector3(0.26, -0.04, -0.06))
	_ik2(s, 3, _paw(s.art.models[3], -1), near_right, "beam")
	_ik2(s, 2, far_left, _paw(s.art.models[2], 1), "wow")
	s.targets.append(p_al)
	_aim(s, "prc_so_long", Vector3(6.4, 1.42, 6.05), Vector3(6.38, 0.96, 4.35), 39.0, 0.04)


# ---------------------------------------------------------------------------
# 6. album：别把我折进去
# ---------------------------------------------------------------------------

static func _album_fill(s, book: Node3D, inserted: bool) -> void:
	book.scale = Vector3.ONE
	s.game.keepsake.fill(book, inserted)


static func _place_album_stage(s, center: Vector3, eye: Vector3, u_open: float, rot_y_extra: float = 0.0, pitch: float = 0.0) -> Node3D:
	var root = _node(s, "mp_album_stage")
	var book = root.get_node("Book") as Node3D
	book.scale = Vector3.ONE
	book.position = Vector3.ZERO
	book.rotation = Vector3.ZERO
	var b = (_face_basis(center, eye) * Basis(Vector3.UP, rot_y_extra) * Basis(Vector3.RIGHT, pitch)).orthonormalized()
	_put(root, center, b, 1.0)
	(root.get_node("UnderPivot") as Node3D).position = Vector3(0.0, 0.089, 0.0212)
	for side in [-1.0, 1.0]:
		var pivot = root.get_node("WingL" if side < 0.0 else "WingR") as Node3D
		pivot.position = Vector3(side * 0.294, 0.0, -0.158)
		pivot.rotation = Vector3(0.0, lerpf(1.22, PI, u_open) if side < 0.0 else lerpf(1.92, 0.0, u_open), 0.0)
	s.targets.append(center)
	return root


static func _album(s) -> void:
	var ln: int = s.line
	_base(s, 6.85, 4.25)
	var unfold_done = _cue_done(s, 0, "unfold")
	var insert_done = _cue_done(s, 7, "insert")
	var st_root = _node(s, "mp_album_stage")
	var book = st_root.get_node("Book") as Node3D
	var under_p = st_root.get_node("UnderPivot") as Node3D
	under_p.visible = false
	under_p.rotation = Vector3.ZERO

	if s.hot == "unfold" or (ln == 0 and not unfold_done):
		_actor_g(s, 3, 7.05, 4.15, -0.15, "smile")
		_actor_g(s, 2, 5.75, 4.2, 0.45, "smile")
		_actor_g(s, 4, 6.42, 4.62, 0.05, "smile")
		var pull = _sway(s, 3.5, 0.015)
		var c_un = Vector3(6.4, 0.86, 4.38)
		var eye_u = Vector3(6.42, 1.32, 5.92)
		_place_album_stage(s, c_un, eye_u, 0.05, -0.18)
		_ik2(s, 3, c_un + Vector3(0.26 + pull, -0.06, 0.0), c_un + Vector3(0.16, -0.1, -0.02), "smile")
		_ik2(s, 2, c_un + Vector3(-0.28 - pull, -0.06, 0.0), c_un + Vector3(-0.18, -0.1, -0.02), "smile")
		_ik2(s, 4, c_un + Vector3(-0.09, -0.14, 0.04), c_un + Vector3(0.09, -0.14, 0.04), "smile")
		_aim(s, "al_unfold_pull", eye_u, c_un, 38.0, 0.04)
		return

	var u_open = 1.0 if (s.low or ln > 0) else smoothstep(0.0, 1.0, clampf(s.age / 0.9, 0.0, 1.0))
	var inserted = ln > 7 or (ln == 7 and insert_done)

	if ln in [10, 11, 12]:
		# 立在小凳面上：Bobo 合两边、Banban 笑躲折痕、Nobi 按住一角；任何人均不站在镜头到相框的视线上
		var stool = _node(s, "mp_stool")
		var st_xz = Vector2(6.85, 4.45)
		var g_st = s.sim.nav.ground(1, st_xz)
		_put(stool, Vector3(st_xz.x, g_st, st_xz.y), Basis.IDENTITY, 1.0)
		var eye_st = Vector3(6.85, 1.52, 6.12)
		var base_c = Vector3(st_xz.x, g_st + 0.275 + 0.148, st_xz.y)
		var nudge = _sway(s, 4.0, 0.018) if ln == 10 else 0.0
		if ln == 10:
			_actor_g(s, 1, 5.65, 4.48, 0.65, "smile")
			_actor_g(s, 3, 8.05, 4.38, -0.62, "smile")
			_place_album_stage(s, base_c + Vector3(nudge * 0.3, 0.0, 0.0), eye_st, 1.0, 0.0, -0.06)
			_album_fill(s, book, true)
			_ik2(s, 1, _paw(s.art.models[1], -1), base_c + Vector3(-0.27 - nudge, -0.04, 0.02), "smile")
			_ik2(s, 3, _paw(s.art.models[3], -1), base_c + Vector3(0.27 + nudge, -0.04, 0.02), "smile")
		elif ln == 11:
			_actor_g(s, 1, 5.65, 4.48, 0.65, "grin")
			_actor_g(s, 3, 8.15, 4.5, -0.68, "laugh")
			_place_album_stage(s, base_c, eye_st, 1.0, 0.0, -0.06)
			_album_fill(s, book, true)
			var m3l = s.art.models[3]
			_ik2(s, 3, m3l.to_global(Vector3(-52.0, 54.0, 40.0)), m3l.to_global(Vector3(52.0, 54.0, 40.0)), "laugh")
		else:
			# 12：双人近景（Nobi 站在相册左前外侧伸右手按住左外缘，头让开所有照片采样点视线）
			var press_goal = base_c + Vector3(-0.24, -0.07, 0.0)
			var n_xz12 = Vector2(press_goal.x - 0.14, press_goal.z - 0.02)
			_actor_g(s, 3, 8.05, 4.45, -0.6, "smile")
			_actor_g(s, 0, n_xz12.x, n_xz12.y, 0.85, "smile")
			_place_album_stage(s, base_c, eye_st, 1.0, 0.0)
			_album_fill(s, book, true)
			_ik1(s, 0, 1, press_goal, "smile", 18)
		s.targets.append(base_c)
		_aim(s, "al_stand_fold", eye_st, base_c + Vector3(0.0, 0.04, 0.0), 38.0, 0.04)
		return

	var eye_m = Vector3(6.85, 1.44, 6.15)
	var c_main = Vector3(6.85, 0.96, 4.35)
	if ln <= 3:
		_actor_g(s, 3, 7.62, 4.18, -0.3, "smile" if ln > 0 else "shy")
		_actor_g(s, 0, 5.72, 4.32, 0.45, "smile")
		_actor_g(s, 1, 8.48, 4.45, -0.5, "smile")
		_actor_g(s, 2, 6.48, 4.72, 0.12, "smile")
	elif ln in [4, 5, 6]:
		_actor_g(s, 4, 5.78, 4.42, 0.48, "wow" if ln == 4 else "smile")
		_actor_g(s, 3, 7.78, 4.2, -0.38, "beam" if ln == 5 else "smile")
		_actor_g(s, 0, 6.62, 4.72, 0.2, "smile")
	else:
		_actor_g(s, 3, 7.62, 4.2, -0.38, "wow" if ln == 7 else ("smile" if ln == 8 else "grin"))
		_actor_g(s, 4, 5.88, 4.35, 0.48, "smile" if ln != 7 else "beam")
		_actor_g(s, 2, 8.52, 4.45, -0.55, "smile")

	_place_album_stage(s, c_main, eye_m, u_open, 0.0)
	_album_fill(s, book, inserted)
	var peek_pic = _node(s, "mp_card_pic")
	# 顶片纸层与底下合影只在第 6 行出现（第 7 行用 Yesbi 手中的照片展示待插入合影）
	if ln == 6:
		under_p.visible = true
		var peel = 1.0 if s.low else smoothstep(0.0, 1.0, clampf((s.age - 0.2) / 0.8, 0.0, 1.0))
		under_p.rotation = Vector3(-peel * 1.85, 0.0, 0.0)
		s.game.keepsake.stamp(peek_pic.get_node("Front"), Vector2(CARD_W, CARD_H), s.game.keepsake.portrait())
		_put(peek_pic, book.to_global(Vector3(0.0, 0.0, 0.0178)), book.global_basis.orthonormalized(), 1.0)
		s.targets.append(peek_pic.global_position)

	if ln == 1:
		# Nobi 递上 card(0)（放在相册左前下方手位置，不挡中央框）
		_place_card(s, _node(s, "mp_card0"), 0, Vector3(6.05, 0.86, 4.86), eye_m, -0.05, 0.8, "smile")
	elif ln == 2:
		var c0p = Vector3(6.02, 0.88, 4.88)
		var c1p = c0p + Vector3(CARD_W * 0.82 + 0.004, 0.0, 0.0)
		_put(_node(s, "mp_card0"), c0p, _face_basis(c0p, eye_m), 0.8)
		_put(_node(s, "mp_card1"), c1p, _face_basis(c1p, eye_m), 0.8)
		s.targets.append(c0p)
		s.targets.append(c1p)
		_ik2(s, 1, c1p + Vector3(-0.07, -0.07, -0.02), c1p + Vector3(0.07, -0.07, -0.02), "smile")
	elif ln == 3:
		_ik2(s, 2, _paw(s.art.models[2], -1), c_main + Vector3(-0.26, -0.02, 0.14), "smile")
	elif ln == 5:
		_ik2(s, 3, _paw(s.art.models[3], -1), c_main + Vector3(0.22, -0.04, 0.12), "beam")
	elif ln == 6:
		_ik2(s, 4, _paw(s.art.models[4], -1), under_p.to_global(Vector3(0.08, -0.155, 0.01)), "smile")
	elif ln == 7 and not insert_done:
		var pic = _node(s, "mp_card_pic")
		s.game.keepsake.stamp(pic.get_node("Front"), Vector2(CARD_W, CARD_H), s.game.keepsake.portrait())
		var m4h = s.art.models[4]
		var pic_pos = m4h.to_global(Vector3(24.0, 72.0, 56.0)) + Vector3(0.04, 0.05, 0.03)
		_put(pic, pic_pos, _face_basis(pic_pos, eye_m), 0.72)
		_ik2(s, 4, pic_pos + Vector3(-0.07, -0.05, -0.02), pic_pos + Vector3(0.07, -0.05, -0.02), "beam")
		s.targets.append(pic_pos)
	elif ln == 7 and insert_done:
		# 插入合影落位动画：手中照片滑入 PrintSurface 前方 .002，落稳后隐藏手中的复制件，只留 fill 真相片
		var surf: Node3D = book.get_node("PrintSurface")
		var u_in = 1.0 if s.low else smoothstep(0.0, 1.0, clampf(s.age / 0.55, 0.0, 1.0))
		if u_in < 1.0:
			var m4h2 = s.art.models[4]
			var start_p = m4h2.to_global(Vector3(24.0, 72.0, 56.0)) + Vector3(0.04, 0.05, 0.03)
			var end_p = surf.to_global(Vector3(0.0, 0.0, 0.0022))
			var p_in = start_p.lerp(end_p, u_in)
			var pic2 = _node(s, "mp_card_pic")
			s.game.keepsake.stamp(pic2.get_node("Front"), Vector2(CARD_W, CARD_H), s.game.keepsake.portrait())
			_put(pic2, p_in, _face_basis(p_in, eye_m), lerpf(0.72, 1.0, u_in))
			s.targets.append(p_in)
		s.targets.append(surf.global_position)

	var ps_node: Node3D = book.get_node("PrintSurface")
	s.set_meta("mp_focus_pts", [
		ps_node.to_global(Vector3(-0.16, -0.09, 0.0)),
		ps_node.to_global(Vector3(0.16, -0.09, 0.0)),
		ps_node.to_global(Vector3(0.16, 0.09, 0.0)),
		ps_node.to_global(Vector3(-0.16, 0.09, 0.0)),
	])
	_aim(s, "al_line_" + str(mini(ln, 10)), eye_m, c_main + Vector3(0.0, 0.03, 0.0), 38.0, 0.035)


# ---------------------------------------------------------------------------
# 7. mantel：吃饭也能看见
# ---------------------------------------------------------------------------

static func _live_album_spot(s, to: int) -> Vector3:
	var ks = s.game.keepsake
	if ks.get("cabinet") != null and is_instance_valid(ks.cabinet) and ks.cabinet.visible:
		return ks.cabinet.global_transform * Vector3(0.0, 0.42, 0.05)
	return CASE_POS[to] + Vector3(0.0, 0.36, 0.05)


static func _mantel(s) -> void:
	var ln: int = s.line
	_base(s, 6.4, 4.3)
	var place_done = _cue_done(s, 0, "place")

	if s.hot == "place" or not place_done:
		var st_root = _node(s, "mp_album_stage")
		(st_root.get_node("UnderPivot") as Node3D).visible = false
		_actor_g(s, 3, 6.55, 4.18, 0.1, "beam")
		_actor_g(s, 0, 5.5, 4.4, 0.45, "smile")
		_actor_g(s, 2, 7.62, 4.42, -0.4, "smile")
		var eye_p = Vector3(6.5, 1.5, 6.08)
		var c_al = s.art.models[3].to_global(Vector3(0.0, 56.0, 54.0)) + Vector3(0.0, 0.05, 0.04)
		_place_album_stage(s, c_al, eye_p, 1.0, 0.0)
		_album_fill(s, st_root.get_node("Book"), true)
		_ik2(s, 3, c_al + Vector3(-0.21, -0.1, 0.0), c_al + Vector3(0.21, -0.1, 0.0), "beam")
		# 两手势交替指向矮柜和树旁方向：Bibi 也帮忙指一边
		var cab_pt = CASE_POS[0] + Vector3(0.0, 0.35, 0.0)
		var tree_pt = CASE_POS[1] + Vector3(0.0, 0.6, 0.0)
		var choose_cab = (int(s.age * 0.45) % 2 == 0) if not s.low else true
		var m2p = s.art.models[2]
		var target_dir_pt = cab_pt if choose_cab else tree_pt
		var sh2 = m2p.to_global(Vector3(30.0, 46.0, 24.0))
		_ik2(s, 2, _paw(m2p, -1), sh2 + (target_dir_pt - sh2).normalized() * 0.23, "smile")
		_aim(s, "mt_choose_spot", eye_p, Vector3(6.5, 1.02, 4.3), 40.0, 0.045)
		return

	var to = int(s.sim.done.get("tale_album", 0))
	if to not in [0, 1]:
		to = 0
	var dest = _live_album_spot(s, to)

	if ln in [0, 1, 2]:
		# 玩家已选位置：Nobi 坐软垫看向 dest，Banban 站在视线附近挡一半（0–1 行），第 2 行把头/身挪开
		var n_xz: Vector2 = Vector2(2.85, 4.85) if to == 0 else Vector2(3.2, 4.55)
		if not s.sim.nav.allows(1, n_xz):
			n_xz = s.sim.nav.point(1, n_xz, 1.2)
		var g_n = s.sim.nav.ground(1, n_xz)
		var yaw_n = _yaw_to(Vector3(n_xz.x, g_n, n_xz.y), dest)
		var cushion = _node(s, "mp_seat_cushion")
		_put(cushion, Vector3(n_xz.x, g_n, n_xz.y), Basis.IDENTITY, 1.0)
		var m0n = _actor_at(s, 0, n_xz.x, n_xz.y, g_n + 0.06, yaw_n, "smile")
		var nobi_face = _face_p(m0n, 0)

		var a_aim = dest + (Vector3(0.12, 0.02, 0.0) if ln == 1 else Vector3.ZERO)
		# 候选 Banban 地面点（离 dest 方向前/侧可行走格）与 eye 距离组合，选满足画面与安全且挡/不挡指标的解
		var vp_size: Vector2 = s.game.get_viewport().get_visible_rect().size
		var aspect_m = vp_size.x / maxf(vp_size.y, 1.0)
		var chosen_eye = Vector3(3.2, 1.6, 6.8)
		var chosen_b = Vector3(3.6, s.sim.nav.ground(1, Vector2(3.6, 5.4)), 5.4)
		var found_c = false
		var best_sc = 1e9
		var perp_d = Vector3(-(a_aim.z - nobi_face.z), 0.0, a_aim.x - nobi_face.x).normalized()

		# 先摆 Banban 基准拿头高（之后每个候选临时改 m3 位置测头心）
		var m3_tmp: Node3D = s.art.models[3]
		for bx_c in [3.1, 3.5, 3.9, 4.3, 4.7, 5.1, 5.6, 6.2, 6.8, 7.4, 8.0]:
			for bz_c in [3.85, 4.15, 4.45, 4.75, 5.05, 5.45, 5.85, 6.25, 7.2, 7.6]:
				if not s.sim.nav.allows(1, Vector2(bx_c, bz_c)):
					continue
				var gz_b = s.sim.nav.ground(1, Vector2(bx_c, bz_c))
				# Banban 到相册的视线向量
				var b_to_a = Vector3(a_aim.x - bx_c, a_aim.y - (gz_b + 0.4), a_aim.z - bz_c)
				var eye_dir = -b_to_a.normalized() # 从相册看向 Banban 再往相机
				for d_cam in [0.9, 1.15, 1.4, 1.7]:
					var hb_est = Vector3(bx_c, gz_b + 0.41, bz_c)
					var eye_c = hb_est + eye_dir * d_cam
					if eye_c.y < 1.05 or eye_c.y > 2.3 or not s.sim.nav.allows(1, Vector2(eye_c.x, eye_c.z)):
						continue
					# 估算 eye_c 相机（cam_aim 对准 a_aim 附近，bias .04）下三者投影
					var tgt_aim = a_aim.lerp(eye_c, 0.12) - Vector3.UP * (0.04 * eye_c.distance_to(a_aim.lerp(eye_c, 0.12)))
					var f_n = _proj_frac(eye_c, tgt_aim, nobi_face, 40.0, aspect_m)
					var f_b = _proj_frac(eye_c, tgt_aim, hb_est, 40.0, aspect_m)
					var f_a = _proj_frac(eye_c, tgt_aim, a_aim, 40.0, aspect_m)
					if f_n.z < 0.3 or f_b.z < 0.3 or f_a.z < 0.5:
						continue
					if f_n.x < 0.08 or f_n.x > 0.92 or f_n.y < 0.14 or f_n.y > 0.68 or f_b.x < 0.08 or f_b.x > 0.92 or f_b.y < 0.12 or f_b.y > 0.68:
						continue
					if f_a.x < 0.08 or f_a.x > 0.92 or f_a.y < 0.1 or f_a.y > 0.7:
						continue
					# 挡/让开评分：Banban 投影与 dest 投影距离 / 相框像素宽
					var vw_px = 0.28 * f_a.z * tan(deg_to_rad(20.0)) * 0.45
					var sep_norm = Vector2(f_b.x - f_a.x, f_b.y - f_a.y).length() * 2.2
					var sc_pen = 0.0
					if ln == 1:
						sc_pen = absf(sep_norm - 0.22) * 3.0 # 偏半遮：头部中心偏离框心约四分之一框宽
					elif ln == 2:
						sc_pen = maxf(0.0, 0.65 - sep_norm) * 6.0 + maxf(0.0, absf(bx_c - n_xz.x) - 4.0)
					else:
						sc_pen = absf(sep_norm - 0.28)
					sc_pen += d_cam * 0.12
					if sc_pen < best_sc:
						best_sc = sc_pen
						chosen_eye = eye_c
						chosen_b = Vector3(bx_c, gz_b, bz_c)

		# Banban 落点与第 2 行挪头让开
		var lean_side = 0.0
		if ln == 2:
			lean_side = 1.0 if s.low else smoothstep(0.0, 1.0, clampf(s.age / 0.7, 0.0, 1.0))
		var b_pos_use = chosen_b
		if lean_side > 0.0:
			# 沿垂直视线方向挪开约 .34m（优先可行走方向）
			for sgn in [1.0, -1.0]:
				var tx = chosen_b.x + perp_d.x * 0.38 * lean_side * sgn
				var tz = chosen_b.z + perp_d.z * 0.38 * lean_side * sgn
				if s.sim.nav.allows(1, Vector2(tx, tz)):
					b_pos_use = Vector3(tx, s.sim.nav.ground(1, Vector2(tx, tz)), tz)
					break
		_actor_g(s, 3, b_pos_use.x, b_pos_use.z, _yaw_to(Vector3(b_pos_use.x, 0.0, b_pos_use.z), chosen_eye), "smile", {}, 0.0, -0.35 * lean_side)
		# Nobi 看着 Banban 或相册方向（保证热区与头朝向 dest）
		_aim(s, "mt_sofa_half", chosen_eye, a_aim.lerp(chosen_eye, 0.1), 40.0, 0.04)
		return

	if ln in [3, 4]:
		var eye_w = Vector3(6.1, 1.48, 3.65)
		_actor_g(s, 0, 4.65, 2.2, 0.35, "beam")
		_actor_g(s, 3, 6.55, 0.68, 2.65, "shy" if ln == 4 else "grin")
		if ln == 4:
			_actor_g(s, 2, 5.62, 1.62, 0.85, "wow")
		var m0n = s.art.models[0]
		var c_p = m0n.to_global(Vector3(18.0, 50.0, 56.0)) + Vector3(0.0, 0.04, 0.04)
		_place_card(s, _node(s, "mp_card2"), 0, c_p, eye_w, -0.04, 0.9, "beam")
		var m3w = s.art.models[3]
		var base3 = (m3w.get_meta("mp_last_pose") as Dictionary).duplicate()
		base3["head"] = Transform3D(Basis(Vector3.UP, -1.35) * Basis(Vector3.RIGHT, -0.1), Vector3.ZERO)
		_apply_pose(s, 3, base3, "shy" if ln == 4 else "grin")
		m3w.set_meta("mp_nry", Vector3(-0.1, 0.0, 0.0))
		if ln == 4:
			_ik2(s, 2, _paw(s.art.models[2], -1), Vector3(6.15, 1.12, 0.85), "wow")
		_aim(s, "mt_two_banban", eye_w, Vector3(5.75, 1.0, 1.35), 41.0, 0.045)
		return

	# ln >= 5（含 mantel:10 go）：窗前暖心相聚（错落不罚站，Yesbi 拉住 Banban 的手）
	var u_gather = 1.0
	if ln == 5 and not s.low:
		u_gather = smoothstep(0.0, 1.0, clampf(s.age / 1.2, 0.0, 1.0))
	var bx3 = lerpf(5.85, 6.42, u_gather)
	var bz3 = lerpf(1.48, 1.32, u_gather)
	if ln >= 8:
		bx3 = 6.42
		bz3 = 1.32
	# Banban 与 Yesbi 一前一后错位靠拢（内手自然相牵，不头碰头；参数经实测掌距约 3cm、椭球指标 1.35）
	_actor_g(s, 3, bx3, bz3, 0.0, "beam" if ln != 7 else "pout")
	_actor_g(s, 4, bx3 + 0.38, bz3 + 0.24, -0.2, "smile")

	var m3g = s.art.models[3]
	var m4g = s.art.models[4]
	var rest_l3 = m3g.to_global(Vector3(-46.0, 40.0, 24.0))

	if ln == 5:
		_hold_prop(s, 3, "camera", 0.0, 12)
	elif ln in [6, 7, 8, 9]:
		# 先把手牵上并钉住牵手手，再用另一只空着的手揉眼/轻摆，互不覆盖
		_hold_inner_hands(s, 3, 4, "pout" if ln == 7 else "smile", "smile")
		var hp_meta: Array = s.get_meta("mp_hold_pair", [3, 1, 4, -1])
		var free_side = -int(hp_meta[1])
		if ln == 7:
			# 揉靠近外侧的那只眼睛（头微低凑近手）
			var eye_local = m3g.parts.head.global_transform * Vector3(22.0 * float(free_side) * s.art.RATIO[3], 10.0 * s.art.RATIO[3], 50.0 * s.art.RATIO[3])
			_ik1(s, 3, free_side, eye_local + Vector3(0.0, -0.02, 0.015), "pout")
		elif ln == 9:
			_ik1(s, 3, free_side, m3g.to_global(Vector3(44.0 * float(free_side), 46.0, 32.0)), "beam")

	if ln == 5:
		_actor_g(s, 0, lerpf(4.55, 5.25, u_gather), lerpf(2.05, 1.8, u_gather), 0.5, "smile")
		_actor_g(s, 1, lerpf(3.95, 4.45, u_gather), lerpf(2.85, 2.55, u_gather), 0.65, "smile")
		_actor_g(s, 2, 7.7, 2.2, -0.5, "smile")
	elif ln == 6 or ln == 7:
		_actor_g(s, 0, 5.2, 1.85, 0.5, "smile")
		_actor_g(s, 1, 4.42, 2.6, 0.65, "smile")
		_actor_g(s, 2, 7.82, 2.28, -0.5, "smile")
	elif ln == 8:
		_actor_g(s, 0, 4.95, 2.15, 0.48, "smile")
		_actor_g(s, 1, 4.4, 2.95, 0.6, "beam")
		_actor_g(s, 2, 5.35, 1.44, 1.25, "smile")
	else:
		# 9、10：站位温馨定格，仍保留呼吸与朝向层次
		_actor_g(s, 0, 4.95, 2.2, 0.48, "smile")
		_actor_g(s, 1, 4.42, 2.98, 0.6, "beam")
		_actor_g(s, 2, 5.32, 1.5, 1.0, "smile")

	_aim(s, "mt_window_warm", Vector3(6.05, 1.72, 4.65), Vector3(5.95, 1.02, 1.55), 40.0, 0.045)


# ---------------------------------------------------------------------------
# 问答眼神跟随与入口
# ---------------------------------------------------------------------------

static func _finish_looks(s) -> void:
	# 有问有应：非自身说话且对方在镜头内时，轻转视线看对方（限制转角，保留已摆好的手势/头部倾侧）。
	# 注意 Yesbi(i==4) 的手在 root_joint 下，转 root_joint 会连带把手转走，故不对 Yesbi 做后置 head 偏转。
	var marked_arr: Array = s.marked
	for i in marked_arr:
		if i == 4:
			continue
		var m: Node3D = s.art.models[i]
		if m.has_meta("mp_look_lock"):
			continue
		var focus: Vector3 = Vector3.ZERO
		var do_look = false
		if s.speaker >= 0 and s.speaker != i and (s.speaker in marked_arr):
			focus = _head_c(s.art.models[s.speaker], s.speaker)
			do_look = true
		if not do_look or not m.has_meta("mp_last_pose"):
			continue
		var head_w = _head_c(m, i)
		var local_dir = (m.global_transform.basis.inverse() * (focus - head_w)).normalized()
		var yaw_want = clampf(atan2(local_dir.x, maxf(local_dir.z, 0.15)) * 0.55, -0.5, 0.5)
		var p: Dictionary = (m.get_meta("mp_last_pose") as Dictionary).duplicate()
		var old_h: Transform3D = p.get("head", Transform3D.IDENTITY)
		p["head"] = Transform3D(old_h.basis * Basis(Vector3.UP, yaw_want), old_h.origin)
		_apply_pose(s, i, p, str(m.get_meta("mp_last_face")) if m.has_meta("mp_last_face") else "smile")


static func _proj_frac(eye: Vector3, target_aim: Vector3, p: Vector3, lens: float, aspect: float) -> Vector3:
	# 返回 Vector3(x_frac, y_frac, depth)，坐标规则与 Camera3D 透视投影一致
	var b_cam = Basis.looking_at(target_aim - eye, Vector3.UP)
	var local = b_cam.inverse() * (p - eye)
	var depth = -local.z
	if depth < 0.05:
		return Vector3(-9.0, -9.0, depth)
	var tv = tan(deg_to_rad(lens) * 0.5)
	var nx = 0.5 + (local.x / depth) / (2.0 * tv * aspect)
	var ny = 0.5 - (local.y / depth) / (2.0 * tv)
	return Vector3(nx, ny, depth)


static func _ensure_framing(s) -> void:
	# 防裁切收尾：只增焦距或沿原视线退远（不穿墙优先靠焦距），保证在场角色面部在字幕与菜单安全带内
	var marked_arr: Array = s.marked
	if marked_arr.is_empty():
		return
	var pts: Array = []
	for i in marked_arr:
		var m: Node3D = s.art.models[i]
		pts.append(_face_p(m, i))
		pts.append(_head_c(m, i) + Vector3.UP * (0.16 * float(s.art.RATIO[i])))
	var extra_pts: Array = s.get_meta("mp_focus_pts", []) if s.has_meta("mp_focus_pts") else []
	for ep in extra_pts:
		pts.append(ep)

	var vp: Vector2 = s.game.get_viewport().get_visible_rect().size
	var aspect = vp.x / maxf(vp.y, 1.0)
	var base_eye = s.eye
	var base_center = s.center
	var anchor_for_pull = s.eye
	var lens = float(s.zoom)
	var bias = 0.046

	# 防裁切收尾：优先增焦距，必要时沿 center->eye 方向退远；每次移动 eye 都校验落在室内可行走空地（不碰墙与家具占地）。
	var zone_idx = _zone(s)
	var lens_cap = 44.0 if str(s.line_color) in ["bf_star_nose", "bf_hat_hole"] else 58.0
	var old_d = s.eye.distance_to(s.center)
	var target_aim_fixed = s.center - Vector3.UP * (old_d * 0.046)
	var cur_eye = s.eye
	for it in 36:
		var ok_all = true
		var cam_pos_est = base_center + (cur_eye - base_center) * 0.97
		var target_aim_est = base_center - Vector3.UP * (cam_pos_est.distance_to(base_center) * 0.046)
		for p in pts:
			var f = _proj_frac(cam_pos_est, target_aim_est, p, lens, aspect)
			if f.z < 0.3 or f.x < 0.075 or f.x > 0.925 or f.y < 0.12 or f.y > 0.71:
				ok_all = false
				break
		if ok_all:
			break
		if lens < lens_cap:
			lens = minf(lens_cap, lens + 1.5)
		else:
			var dir_out = (cur_eye - base_center).normalized()
			var cand_e = cur_eye + dir_out * 0.12
			var ok_step = false
			if zone_idx == 2:
				ok_step = cand_e.x > 2.8 and cand_e.x < 18.5 and cand_e.z > 1.5 and cand_e.z < 10.2 and cand_e.y > 4.55 and cand_e.y < 6.4
			else:
				ok_step = cand_e.x > 1.0 and cand_e.x < 18.5 and cand_e.z > 0.7 and cand_e.z < 13.1 and cand_e.y > 1.0 and cand_e.y < 2.9
			if ok_step and s.sim.nav.allows(zone_idx, Vector2(cand_e.x, cand_e.z)):
				cur_eye = cand_e
			else:
				# 退远被墙/家具占地挡住时继续只放大焦距（最高 62，项目既有上限内）
				if lens < 62.0:
					lens = minf(62.0, lens + 2.0)
				else:
					break
	s.eye = cur_eye
	s.zoom = lens
	# 固定原构图光轴点 target_aim_fixed 重算补偿 center，使后退后光轴方向仍指向原目标
	var c_new = target_aim_fixed
	for k in 4:
		c_new = target_aim_fixed + Vector3.UP * (s.eye.distance_to(c_new) * 0.046)
	s.center = c_new


static func paint(s, d) -> void:
	if s == null or s.props == null or s.art == null:
		return
	s.props.kit = s.art
	var fid = int(s.get_meta("mp_frame_counter", 0)) + 1
	s.set_meta("mp_frame_counter", fid)
	s.set_meta("mp_frame_id", fid)
	s.set_meta("mp_focus_pts", [])
	match s.current:
		"morning":
			_morning(s)
		"breakfast":
			_breakfast(s)
		"stockings":
			_stockings(s)
		"prints":
			_prints(s)
		"parcel":
			_parcel(s)
		"album":
			_album(s)
		"mantel":
			_mantel(s)
	_finish_looks(s)
	_ensure_framing(s)
