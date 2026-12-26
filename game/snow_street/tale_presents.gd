extends RefCounted
## 12 月 25 日圣诞早晨舞台调度：床边倒靴、窗前星孔吐司、树下袜子照片、拆礼盒与手风琴相册。
## 入口：tale_stage.gd 的 christmas(d) 委托 static func paint(s, d)。
## 只摆放镜头内演员与道具，不改角色模型与服装，不动导演/存档状态；s.low（精简动效）时收敛到完成态。

const Gifts = preload("res://snow_street/christmas_gifts.gd")
const Snacks = preload("res://snow_street/tale_snacks.gd")
const Cast = preload("res://nobi_study/friend_models.gd")
const Bed = preload("res://snow_street/bed_frame.gd")

const CASE_POS := [Vector3(3.33, 1.66, 8.867), Vector3(8.85, 0.45, 3.03)]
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


static func _card_shell(root: Node3D, art, keepsake, img_w: float, img_h: float, tex: Texture2D, borderless: bool) -> Node3D:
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
			preload("res://snow_street/parcel_finish.gd").dress(load("res://snow_street/tale_presents.gd"),art,bottom,lid,rib)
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
			keepsake.bind_leaves(book,root)
		"mp_card0", "mp_card1", "mp_card2", "mp_card3":
			var idx = int(key.substr(7, 1))
			return _card_shell(root, art, keepsake, CARD_W, CARD_H, keepsake.card(idx), false)
		"mp_shared_card":
			return _card_shell(root, art, keepsake, CARD_W, CARD_H, keepsake.card(0), false)
		"mp_card_pic":
			return _card_shell(root, art, keepsake, CARD_W, CARD_H, keepsake.portrait(), false)
		"mp_pair0":
			return _card_shell(root, art, keepsake, CARD_W, CARD_H, keepsake.card(0), true)
		"mp_pair1":
			return _card_shell(root, art, keepsake, CARD_W, CARD_H, keepsake.card(1), true)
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
	# 这几组镜头里，缝在毛线帽上的绒球和礼帽的帽檐比素体要高。
	var hats: bool = s.current in ["parcel","album"] or tag in [
		"pr_two_cards","pr_flip_back","pr_match_join","pr_fifth_sock","st_mug",
		"bf_burnt","bf_door","bf_collar","bf_hat_find","bf_toast_ready","bf_stars_plate","bf_discover","bf_stool","pr_card2_selfie","bf_stars_three"]
	if hats:
		lens += 6.0
		bias -= .043
		if tag in ["bf_burnt","bf_stool","bf_toast_ready","bf_hat_find","bf_door","bf_stars_plate"]:
			lens += 5.5
		if tag == "bf_discover":
			lens += 7.0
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


# 在毛衣领口附近转头，让低头的下巴仍贴着领口。Yesbi 的头和身体共用同一关节。
static func _look(s, i: int, basis: Basis) -> Transform3D:
	var wiping:bool = s.current=="frame" and s.line<=1
	if i == 4 or not wiping and s.current not in ["parcels","stockings","prints","parcel","album"]:
		return Transform3D(basis,Vector3.ZERO)
	var chin := Vector3(0., -49., 0.)
	return Transform3D(basis,chin - basis*chin - Vector3.UP*3.)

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
	p["head"] = _look(s, i, _head_basis(nod, roll, head_yaw))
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
	pose["head"] = _look(s, i, hb)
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
		_aim(s, "bf_door", Vector3(6.25, 1.68, 6.18), Vector3(6.18, 1.0, 3.6), 40.0, 0.05)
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
		_aim(s, "bf_burnt", Vector3(6.16, 1.61, 6.11), Vector3(6.19, 1.0, 3.66), 39.0, 0.05)
		return

	if ln in [7, 8]:
		_actor_g(s, 0, 6.12, 3.58, 0.1, "wow", Snacks.grasp(0, "toast"), 0.1)
		_hold_prop(s, 0, "toast", -0.12)
		_actor_g(s, 3, 7.12, 3.72, -0.52, "smile", {}, -0.06)
		_aim(s, "bf_discover", Vector3(6.46, 1.38, 5.50), Vector3(6.52, 1.024, 3.68), 37.0, 0.035)
		return

	var toast_done = _cue_done(s, 9, "toast")
	if s.hot == "toast" and not toast_done:
		_actor_g(s, 0, 6.0, 3.85, 0.48, "smile", Snacks.grasp(0, "toast"), 0.08)
		_hold_prop(s, 0, "toast", -0.18)
		_actor_g(s, 1, 7.05, 3.05, -0.2, "smile", {}, 0.0)
		_actor_g(s, 4, 7.75, 3.78, -0.45, "beam", {}, 0.05)
		_aim(s, "bf_toast_ready", Vector3(5.75, 1.47, 5.886), Vector3(6.5, 1.025, 3.45), 39.0, 0.05)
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
		var m4 = _actor_g(s, 4, 6.018, 3.055, 0.15, "wow", {}, 0.0, s.reply_motion(4).y)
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
		_aim(s, "bf_stool", Vector3(6.42, 1.63, 5.99), Vector3(6.69, 1.02, 3.2), 40.0, 0.05)
		return

	var tray = _node(s, "mp_tray")
	var tray_basis = Basis(Vector3.RIGHT, 0.24)
	if ln == 14:
		_actor_g(s, 3, 6.55, 3.55, 0.08, "smile", {}, 0.04)
		var tray_pos = Vector3(6.55, 0.735, 3.864)
		_put(tray, tray_pos, tray_basis, 1.0)
		for k in 5:
			var a = TAU * float(k) / 5.0 - PI * 0.5
			var p = tray_pos + tray_basis * Vector3(cos(a) * 0.12, 0.022, sin(a) * 0.12)
			_put(s.props.hold(s.art, k % 5, "toast_star", 0.0, 30 + k), p, _lay_flat_basis(a), 0.42)
		_ik2(s, 3, tray_pos + tray_basis * Vector3(-0.21, -0.015, 0.0), tray_pos + tray_basis * Vector3(0.21, -0.015, 0.0), "smile")
		_actor_g(s, 0, 5.42, 3.88, 0.55, "beam", {}, -0.05)
		_actor_g(s, 1, 7.68, 3.88, -0.45, "smile", {}, 0.0)
		s.targets.append(tray_pos)
		_aim(s, "bf_stars_plate", Vector3(6.45, 1.896, 6.55), Vector3(6.52, 1.03, 3.78), 38.0, 0.04)
		return

	if ln == 15:
		_actor_g(s, 3, 7.12, 3.66, -0.05, "smile", {}, 0.04)
		var tray_pos = Vector3(7.10, 0.735, 3.985)
		_put(tray, tray_pos, tray_basis, 1.0)
		for k in 3:
			var a = TAU * float(k) / 3.0 - PI * 0.5
			var p = tray_pos + tray_basis * Vector3(cos(a) * 0.11, 0.022, sin(a) * 0.11)
			_put(s.props.hold(s.art, k, "toast_star", 0.0, 40 + k), p, _lay_flat_basis(a), 0.44)
		_ik2(s, 3, tray_pos + tray_basis * Vector3(-0.21, -0.015, 0.0), tray_pos + tray_basis * Vector3(0.21, -0.015, 0.0), "smile")
		_actor_g(s, 2, 4.97, 3.94, 0.55, "smile")
		_hold_prop(s, 2, "toast_star", -0.2)
		_actor_g(s, 4, 7.96, 4.0, -0.5, "beam")
		_hold_prop(s, 4, "toast_star", -0.2)
		var m0 = _actor_g(s, 0, 6.12, 4.09, 0.35, "wow")
		_ik2(s, 0, m0.to_global(Vector3(-36.0, 45.0, 46.0)), m0.to_global(Vector3(40.0, 52.0, 54.0)), "wow")
		s.targets.append(tray_pos)
		_aim(s, "bf_stars_three", Vector3(6.50, 1.85, 7.13), Vector3(6.39, 1.01, 3.95), 43.0, 0.05)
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
	_aim(s, "bf_collar", Vector3(6.45, 1.43, 6.03), Vector3(6.52, 1.02, 3.8), 39.0, 0.035)


static func n_target_for(hole_c: Vector3, dir: Vector3, target_y: float) -> Vector3:
	var t = (target_y - hole_c.y) / (dir.y if absf(dir.y) > 0.05 else (0.05 if dir.y >= 0.0 else -0.05))
	return hole_c + dir * maxf(t, 0.2)


# ---------------------------------------------------------------------------
# 3. stockings：袜子挂在哪里
# ---------------------------------------------------------------------------

static func _stockings(s) -> void:
	var ln: int = s.line
	_base(s, 7.8, 4.3)

	if ln <= 6:
		_hanging_four(s, true, true, true)
		if ln not in [1, 2]:
			var bibi_pose = {}
			if ln in [3, 5]:
				bibi_pose["right_hand"] = Transform3D(Basis(Vector3.BACK, -0.3), Vector3(-18.0, 24.0, 50.0))
			_actor_g(s, 2, 7.65, 4.12, -0.38, "huffy" if ln in [3, 5] else "smile", bibi_pose, 0.04)
			_actor_g(s, 3, 8.78, 4.38, 0.1, "smile" if ln == 4 else "shy", {}, 0.22 if ln == 6 else 0.06, 0.08 if ln == 4 else 0.0)
		_actor_g(s, 1, 5.25, 4.5, 0.52, "shy" if ln == 2 else "smile", {}, 0.06 if ln == 2 else 0.0)
		var nobi := _actor_g(s, 0, 6.45, 4.3, -.46 if ln in [1,2] else .27, "smile")
		if ln in [0, 1, 2]:
			var mug = _node(s, "mp_mug")
			mug.show()
			var toward := nobi.to_global(Vector3(-30., 46., 51.))
			_ik1(s, 0, -1, toward, "smile", 12)
			_put(mug, _paw(nobi, -1) + Vector3(-.052, -.042, .083), Basis(Vector3.UP,-.25), 1.49)
			s.targets.append(mug.global_position)
		if ln in [1, 2]:
			_aim(s, "st_mug", Vector3(5.926, 1.591, 6.443), Vector3(5.859, .771, 4.36), 40., .043)
		else:
			_aim(s, "st_gossip", Vector3(7.18, 2.13, 8.19), Vector3(7.079, 1.02, 4.21), 43., .055)
		return

	# 摘的是有相片的那只。剩下的袜子还挂在树旁，留着最后给 Banban。
	_hanging_four(s,true,false,true)
	if ln in [7,8]:
		var waiting:bool=s.hot=="stocking"
		var nudge:=0. if waiting else (1. if s.low or ln>7 else smoothstep(.0,.444,s.age))
		var drop:=0. if waiting else (1. if s.low or ln>7 else smoothstep(.223,.935,s.age))
		var pull:=0. if ln==7 else (1. if s.low else smoothstep(.06,.665,s.age))
		var tap:=0. if s.low else sin(nudge*PI)
		var eye:=Vector3(7.537,1.37,6.25)
		var who:="beam" if waiting else "smile"
		var cat:="smile" if waiting else ("wow" if ln==7 else "grin")
		_actor_g(s,0,6.807+.054*tap,4.231,.973,"beam" if ln==8 else "smile",{},.109+.05*tap,-.01)
		_actor_g(s,4,7.485-.072*drop,4.155,.503,who,{},.017,.052)
		_actor_g(s,3,8.043-.068*drop,4.218,-1.008,cat,{},.072,-.029)
		var center:=Vector3(7.47-.246*drop,.716-.054*drop+.027*tap,4.412)
		if pull<.973:
			var sock:Node3D=s.props.hold(s.art,0,"stocking",0.,81)
			var angle:=-.33+nudge*2.07+.092*tap
			var origin:=center+Vector3(-.105*pull,-.032*pull,.0)
			var frame:=_face_basis(origin,eye)*Basis(Vector3.FORWARD,angle)
			_put(sock,origin,frame,.869)
			_ik1(s,0,-1,sock.to_global(Vector3(-.044,-.051,.02)),"smile")
			_ik1(s,4,-1,sock.to_global(Vector3(.08,.039,.0)),who)
			if waiting:s.targets.append(origin)
		var landing:=Vector3(7.702,.719,4.379)
		_ik1(s,3,1,landing+Vector3(.135,-.04,-.025),cat)
		if waiting:
			var corner:=_node(s,"mp_pc_4")
			_put(corner,center+Vector3(.048,.154,.0),Basis(Vector3.BACK,.213),.837)
		else:
			# 照片背朝上滑到 Banban 爪心，Yesbi 伸过来一只爪子让它闻闻。
			var card:=_node(s,"mp_shared_card")
			var dest:=landing+Vector3(.0,.029*pull,.008)
			var pos:Vector3=Vector3(7.571,.742,4.455).lerp(dest,drop)
			pos.y+=sin(PI*drop)*.079
			var tilt:=lerpf(1.54,.009,drop)
			var frame:=_face_basis(pos,eye)*Basis(Vector3.RIGHT,tilt)*Basis(Vector3.UP,PI)
			_put(card,pos,frame,lerpf(.61,.98,drop))
			_ik1(s,3,1,card.to_global(Vector3(-.132,-.043,-.019)),cat)
			_ik1(s,4,-1,card.to_global(Vector3(.127,.009,-.013)),who)
			s.targets.append(pos)
		_aim(s,"st_shake_sock" if waiting else ("st_card_drop" if ln==7 else "st_flip_smell"),eye,Vector3(7.421,.965,4.231),40.,.022)
		return

	if ln == 9:
		# 一人一张：四张真实卡分到四朋友手里，Banban 空手站旁
		var owners = [[0, 5.38, 4.32, 0.35, 0], [1, 6.254, 4.475, 0.19, 1], [2, 7.152, 4.36, -0.12, 2], [4, 7.891, 4.477, -0.337, 3]]
		for item in owners:
			var oi = int(item[0])
			_actor_g(s, oi, float(item[1]), float(item[2]), float(item[3]), "smile")
			var mc = s.art.models[oi]
			var cc = mc.to_global(Vector3(0.0, 48.0 if oi != 4 else 54.0, 52.0)) + Vector3(0.0, 0.04, 0.04)
			_place_card(s, _node(s, "mp_card" + str(int(item[4]))), oi, cc, Vector3(6.91,1.57,7.269),-.06,.743 if oi==4 else .91,"smile")
		_actor_g(s, 3, 8.555, 4.341, -.867, "beam", {}, 0.05)
		_hanging_four(s, true, false, true)
		_aim(s, "st_four_cards", Vector3(6.929,1.638,7.631), Vector3(6.934,1.013,4.35),45.,.02)
		return

	# Nobi 伸爪接住，Banban 还舍不得松。压住的是相纸边缘，别遮住照片里的胡萝卜。
	var let_go := 1. if s.low else smoothstep(.55,1.06,s.age)
	_actor_g(s,0,6.453,4.224,.935,"grin",{},.051,-.026)
	_actor_g(s,3,7.165,4.245,-.891,"shy",{},.039,.027)
	var eye := Vector3(6.903,1.391,6.184)
	var center := Vector3(6.841-.068*let_go,.717+.016*let_go,4.358)
	var card := _node(s,"mp_card0")
	_put(card,center,_face_basis(center,eye)*Basis(Vector3.UP,PI),1.141)
	_ik1(s,0,-1,card.to_global(Vector3(.14,-.048,.014)),"grin")
	_ik1(s,3,1,card.to_global(Vector3(-.134,.012,-.009))+Vector3(.132,.009,-.027)*let_go,"shy")
	s.targets.append(center)
	_aim(s,"st_last_paw",eye,Vector3(6.821,1.009,4.321),38.,.029)


# ---------------------------------------------------------------------------
# 4. prints：昨天你站在哪里
# ---------------------------------------------------------------------------

static func _prints(s) -> void:
	var ln: int = s.line
	_base(s, 6.9, 4.3)
	if ln <= 2:
		# 背面的红星翻过去，Bobo 也把自己那张凑过来。
		var bare:bool = ln == 0 and (s.hot == "print" or not _cue_done(s, 0, "print"))
		var face := "smile" if bare else ("wow" if ln == 0 else ("grin" if ln == 2 else "smile"))
		_actor_g(s, 0, 6.43, 4.156, .62, face, {}, .064, -.023)
		_actor_g(s, 1, 7.336, 4.162, -.69, "beam" if ln == 1 else "smile", {}, .05, .02)
		var eye := Vector3(6.845,1.423,6.232)
		var center := Vector3(6.668,.783,4.393)
		var u := 0. if bare else (1. if ln>0 or s.low else smoothstep(.02,.72,s.age))
		var pivot := _face_basis(center,eye)
		var b := pivot * Basis(Vector3.UP, PI*(1.-u))
		var card := _node(s,"mp_card0")
		center.y+=.027*sin(u*PI)
		_put(card,center,b,1.)
		var edge := card.to_global(Vector3(-.136 if u>.5 else .136,-.056,-.014))
		# 纸片翻身时沿底边换指，中央留给照片。
		_ik1(s,0,-1,edge,face)
		s.targets.append(center)
		if ln>0:
			var reveal:=1. if s.low or ln>1 else smoothstep(.04,.625,s.age)
			var twin:=Vector3(7.115,lerpf(.675,.779,reveal),4.401)
			var pair:=_node(s,"mp_card1")
			_put(pair,twin,_face_basis(twin,eye)*Basis(Vector3.BACK,.105*(1.-reveal)),1.)
			_ik1(s,1,1,pair.to_global(Vector3(.132,-.05,-.02)))
			s.targets.append(twin)
		_aim(s, "pr_flip_back" if ln == 0 else "pr_two_cards",eye,Vector3(6.88,1.016,4.24),38.,.025)
		return

	if ln in [3,4,5]:
		# 相机看向两张照片的接缝。说话的人在纸的另一边，画面这边只留两只拿照片的爪。
		var waiting:bool = s.hot == "match"
		var join := 0. if waiting else (1. if s.low or ln>3 else smoothstep(.03,.685,s.age))
		var eye:=Vector3(6.88,1.412,6.19)
		var mid:=Vector3(6.88,.757,4.471)
		var frame:=_face_basis(mid,eye)
		var gap:=.067*(1.-join)
		var corners:=[]
		for i in 2:
			var side:=float(i*2-1)
			var yaw:=-side*(.527+.137*join)
			var face:="smile" if waiting else ("wow" if ln == 3 and join>.68 else ("beam" if ln==4 or i==0 else "grin"))
			_actor_g(s,i,mid.x+side*(.421+gap*.622),4.223,yaw,face,{},.108,-side*.027)
			var photo:=_node(s,"mp_pair"+str(i))
			var center:=mid+frame*Vector3(side*(CARD_W*.5+gap),-side*.22*gap,0.)
			_put(photo,center,frame*Basis(Vector3.UP,-side*2.45*gap),1.)
			_ik1(s,i,int(side),photo.to_global(Vector3(side*.126,-.063,-.023)),face)
			for y in [-1.,1.]:
				corners.append(photo.to_global(Vector3(side*CARD_W*.5,y*CARD_H*.5,0.)))
		s.set_meta("mp_focus_pts",corners)
		s.targets.append(mid)
		_aim(s,"pr_match_join",eye,mid+Vector3(0.,.207,0.),37.,.018)
		return

	if ln in [6,7]:
		var b_face:="shy" if ln==7 else "grin"
		_actor_g(s,3,6.423,4.18,.797,b_face,{},.025,-.034)
		_actor_g(s,2,7.168,4.166,-.763,"beam" if ln==7 else "smile",{},.081,.029)
		var eye:=Vector3(6.83,1.383,6.107)
		var photo:=_node(s,"mp_card2")
		var fall:= (1. if s.low else smoothstep(.1,.63,s.age)) if ln==7 else .0
		var center:=Vector3(6.77-.008*fall,.755-.011*fall,4.347)
		_put(photo,center,_face_basis(center,eye)*Basis(Vector3.BACK,-.136+.161*fall),1.17)
		_ik1(s,3,-1,photo.to_global(Vector3(-.134,-.043,-.018)),b_face)
		_ik1(s,2,1,photo.to_global(Vector3(.129,-.057,-.014)))
		s.targets.append(center)
		_aim(s,"pr_card2_selfie",eye,Vector3(6.815,1.008,4.29),38.,.024)
		return

	if ln in [8,9,10]:
		# Yesbi 把照片侧过来给 Banban 看。照片再大，也要看得见它自己从锅边探出的眼睛。
		var proud:= (1. if s.low else smoothstep(.035,.575,s.age)) if ln==10 else .0
		var expression:="pout" if ln==8 else ("smile" if ln==9 else "beam")
		_actor_g(s,4,6.396,4.195,.83,expression,{},-.099+.101*proud,-.041)
		_actor_g(s,3,6.971,4.185,-.702,"grin" if ln==9 else "smile",{},.15,.044)
		var eye:=Vector3(6.66,1.221,5.911)
		var center:=Vector3(6.652,.766+.008*proud,4.344)
		var photo:=_node(s,"mp_card3")
		_put(photo,center,_face_basis(center,eye)*Basis(Vector3.BACK,.024+.056*proud),1.074)
		_ik1(s,4,-1,photo.to_global(Vector3(-.133,-.049+.053*proud,-.015)),expression)
		_ik1(s,3,1,photo.to_global(Vector3(.124,-.055,-.015)))
		s.targets.append(center)
		_aim(s,"pr_card3_soup",eye,Vector3(6.678,.893,4.211),38.,.014)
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
	var ln:int=s.line
	_base(s,6.81,4.15)
	var tying:bool=ln<4 or s.hot=="gift" or (ln==4 and not _cue_done(s,4,"gift"))
	var cat_face:="shy" if ln==0 else ("beam" if ln in [1,3,6] else ("wow" if ln in [4,9] else "smile"))
	var companion:int=[1,1,1,1,1,0,1,0,4,2][clampi(ln,0,9)]
	var friend_face:="beam" if ln in [0,2,5,7] else ("wow" if ln==9 else "smile")
	var t:=1. if s.low else smoothstep(.02,.82,s.age)
	var pull:=0. if tying else (1. if ln>4 or s.low else smoothstep(.06,.736,s.age))
	var opened:=0. if tying else (1. if ln>4 or s.low else smoothstep(.46,1.25,s.age))
	var lift:=0. if tying else (1. if ln>4 or s.low else smoothstep(.873,1.71,s.age))
	var stretch:=t if ln==9 else 0.
	var eye:=Vector3(6.797,1.383,6.301+.166*stretch)
	var mid:=Vector3(6.81,.718,4.401)
	if companion==4:eye=Vector3(6.826,1.231,5.866)
	# 礼物在两只中间、低于嘴巴。Banban 认得那颗歪星星，舍不得扯破去年的纸。
	_actor_g(s,3,6.451-.135*stretch,4.139,.897,cat_face,{},.04+.032*opened,-.037)
	_actor_g(s,companion,(7.089 if companion==4 else 7.25)+.175*stretch,4.119,-.89,friend_face,{},.022 if companion==4 else .081,.033)
	var box:=_node(s,"mp_parcel_box")
	var lid:=box.get_node("BoxLid") as Node3D
	var bottom:=box.get_node("BoxBottom") as Node3D
	var wrap:=bottom.get_node("Wrap") as Node3D
	var rib:=lid.get_node("Ribbon") as Node3D
	var bow:=rib.get_node("Bow") as Node3D
	var tails:=rib.get_node("Tails") as Node3D
	if ln<=4:
		var back:=t if ln==3 else 0.
		var turn:=PI*back
		var pose:=Basis(Vector3.RIGHT,.093+.062*back)*Basis(Vector3.UP,turn)*Basis(Vector3.BACK,.06*sin(turn))
		var center:=mid+Vector3(0.,.026*sin(turn)-.079*lift,.035*sin(turn)+.013+.322*lift)
		_put(box,center,pose,.916)
		bottom.position=Vector3.ZERO
		lid.position=Vector3(.267*opened,.115+.092*sin(opened*PI)-.104*opened,.056*opened)
		lid.rotation=Vector3(.091*opened,.217*opened,-1.36*opened)
		rib.visible=pull<.94
		rib.position=Vector3(-.252*pull*pull,.076*sin(pull*PI)-.1*pull*pull,.088*pull)
		wrap.visible=pull<.6
		wrap.position.z=.019*pull
		wrap.scale=Vector3(1.+.038*pull,1.-.12*pull,1.+.29*pull)
		bow.get_node("LoopL").position=Vector3(-.05-.074*pull,.055-.025*pull,.0)
		bow.get_node("LoopR").position=Vector3(.05+.087*pull,.055-.031*pull,.0)
		bow.scale=Vector3(1.-.12*pull,1.-.71*pull,1.)
		tails.position=Vector3(-.128*pull,-.038*pull,.055*pull)
		s.targets.append(center)
		var left:=center+Vector3(-.166+.093*sin(turn),-.019,.028)
		var right:=center+Vector3(.16-.09*sin(turn),.013,.028)
		if ln==0 or ln==4:
			var loop_pt:Vector3=tails.to_global(Vector3(.067,.032,.051))
			right=right.lerp(loop_pt,(1.-smoothstep(.038,.574,pull))*(.55 if ln==0 else .736))
		if ln==3:
			# 先翻到背面，再抹平翘起的贴纸。
			left=left.lerp(bottom.to_global(Vector3(-.043,.022,-.085)),.78*smoothstep(.65,1.,back))
		_ik1(s,3,-1,left,cat_face)
		_ik1(s,companion,1,right,friend_face)
		if ln==3 and back>.92:s.set_meta("mp_focus_pts",[bottom.to_global(Vector3(-.055,.022,-.0764))])
		if tying or lift<=.03:
			_aim(s,"prc_wrap_back" if back>.53 else "prc_wrap_front",eye,Vector3(6.85,.983,4.288),38.,.014)
			return

	# 折好的布册先从盒里提出来。指一指缝歪的地方，再接住第一道折页。
	var book:=_node(s,"mp_inner_album")
	var out:=Vector3(6.784,.751,4.447)
	if ln==8:out=Vector3(6.784,.693,4.411)
	var here:=Vector3(6.8,.726,4.396).lerp(out,lift)+Vector3(0.,.144*sin(PI*lift),.026*sin(PI*lift))
	var frame:=_face_basis(here,eye)*Basis(Vector3.BACK,(.019+.022*t) if ln==6 else .0)
	var spread:=.77+.19*stretch
	_put(book,here,frame,lerpf(.402,spread,lift))
	_ik1(s,3,-1,book.to_global(Vector3(-.275,-.066,-.104)),cat_face)
	var tab:=Vector3(.276,-.026,-.099)
	if ln in [5,7]:tab=tab.lerp(Vector3(.151,-.101,.02),t)
	if ln==8:tab=Vector3(.286,-.016,-.133)
	_ik1(s,companion,1,book.to_global(tab),friend_face)
	s.targets.append(here)
	var label:String=["prc_open_box","prc_thread","prc_scissors","prc_pressed_spot","prc_ear_tab","prc_so_long"][ln-4]
	_aim(s,label,eye,Vector3(6.854,.848 if ln==8 else .966,4.261),38.,.014)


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
		pivot.rotation = Vector3(0.0, lerpf(1.53, PI, u_open) if side < 0.0 else lerpf(1.61, 0.0, u_open), 0.0)
	s.targets.append(center)
	return root


static func _album(s) -> void:
	var ln:int=s.line
	_base(s,6.85,4.25)
	var closed:bool=ln==0 and (s.hot=="unfold" or not _cue_done(s,0,"unfold"))
	var inserting:bool=ln==7 and _cue_done(s,7,"insert")
	var root:=_node(s,"mp_album_stage")
	var book:=root.get_node("Book") as Node3D
	var under:=root.get_node("UnderPivot") as Node3D
	var surf:=book.get_node("PrintSurface") as Node3D
	var stand:=ln>=10
	var desk:=Vector2(6.85,4.45)
	var floor_y:float=s.sim.nav.ground(1,desk)
	var spot:=Vector3(desk.x,floor_y+(.412 if stand else .193),desk.y)
	var eye:=Vector3(6.85,1.44,6.527) if stand else Vector3(6.85,1.386,6.153)
	var open:=0. if closed else (1. if ln>0 or s.low else smoothstep(.05,1.12,s.age))
	var pinch:=0. if ln<10 else (1. if ln>10 or s.low else smoothstep(.071,.772,s.age))
	var sway:=0. if s.low or ln!=0 else .013*sin(open*PI)
	if stand:
		_put(_node(s,"mp_stool"),Vector3(desk.x,floor_y,desk.y),Basis.IDENTITY)
	# 下边靠在毯子上，折页往两边打开。最后竖到凳面上时把两边往回收一点。
	spot.y+=sway
	_place_album_stage(s,spot,eye,open)
	if stand:
		root.basis=Basis(Vector3.RIGHT,-.044)
		root.get_node("WingL").rotation.y=PI+.398*pinch
		root.get_node("WingR").rotation.y=-.398*pinch
	var left:=root.get_node("WingL") as Node3D
	var right:=root.get_node("WingR") as Node3D
	var page_l:=left.to_global(Vector3(.144,-.042,.012))
	var page_r:=right.to_global(Vector3(.144,-.04,-.011))
	var turn:=1. if s.low else smoothstep(.045,.805,s.age)
	var slide:=0. if not inserting else (1. if s.low else smoothstep(.01,.845,s.age))
	var in_place:bool=ln>7 or (inserting and slide>=1.)
	var mounted:=clampi(ln,0,4)
	if ln in [1,2,3,4] and turn<1.:mounted-=1
	s.game.keepsake.fill(book,in_place,mounted)
	under.visible=ln==6 or (ln==7 and slide<.88)
	under.rotation.x=-1.959*(turn if ln==6 else 1.)*(1.-slide)

	# 相册的正面始终留给镜头。每次换到送照片的那只，Banban 帮忙托住另一端。
	var left_id:=2
	var right_id:=3
	if ln in [1,2]:left_id=ln-1
	elif ln in [3,4,5,6,7]:
		left_id=3
		right_id=2 if ln==3 else 4
	elif ln in [8,9]:left_id=2
	elif ln>=10:left_id=0 if ln==12 else 1
	var left_face:="smile"
	var right_face:="smile"
	match ln:
		0: right_face="shy" if closed else "wow"
		1: left_face="beam"
		2: left_face="wink"
		3: right_face="grin"
		4: right_face="wow"
		5: left_face="beam"
		6: right_face="beam" if turn>.55 else "smile"
		7: left_face="wow"
		8: left_face="beam"
		9: right_face="grin"
		10: left_face="smile"
		11:
			left_face="grin"
			right_face="laugh"
		12: left_face="beam"
	var step:=.091*(1.-open)
	var left_offset:=.583 if left_id==3 else .662
	var right_offset:=.504 if right_id==4 else (.578 if right_id==3 else .659)
	var shy:=0. if ln!=11 or s.low else sin(PI*smoothstep(.012,.786,s.age))
	# 贴相片时爪子跟纸走，看完再抬眼看拍照的同伴。
	var glance:=.0 if s.low else smoothstep(.44,1.05,s.age)*(1.-smoothstep(1.61,2.25,s.age))
	var ask:=.0 if s.low else smoothstep(.1,.46,s.age)*(1.-smoothstep(.86,1.42,s.age))
	var left_look:=ask if s.speaker==left_id else glance
	var right_look:=ask if s.speaker==right_id else glance
	_actor_g(s,left_id,spot.x-left_offset+step,4.147 if not stand else 4.238,.81,left_face,{},.102-.104*left_look,-.018+.026*left_look,.173*left_look)
	var right_body:=_actor_g(s,right_id,spot.x+right_offset-step+.043*shy,4.138 if not stand else 4.24,-.86,right_face,{},(.036 if right_id==4 else .083)-.099*right_look,.031+.077*shy-.025*right_look,-.164*right_look)
	_ik1(s,left_id,-1,page_l,left_face)
	_ik1(s,right_id,1,page_r,right_face)
	if ln in [1,2,3,4] and turn<1.:
		var giver:=left_id if ln<3 else right_id
		var hand:=-1 if ln<3 else 1
		var paper:=_node(s,"mp_card"+str(ln-1))
		var target:Node3D=book.get_meta("sides")[ln-1]
		var start:=spot+Vector3(.374*hand,.103,.081)
		var end:=target.global_position
		var lift:=start.lerp(end,turn)+Vector3(.0,.043,.045)*sin(PI*turn)
		_put(paper,lift,_face_basis(start,eye).slerp(target.global_basis.orthonormalized(),turn),lerpf(.79,.421,turn))
		_ik1(s,giver,hand,paper.to_global(Vector3(hand*.131,-.051,-.018)))
		s.targets.append(lift)
	elif ln in [6,7] and not in_place:
		# 先掀起夹层。Yesbi 抽出合影给 Banban 看，玩家按下去才把相纸滑进相角。
		var picture:=_node(s,"mp_card_pic")
		s.game.keepsake.stamp(picture.get_node("Front"),Vector2(CARD_W,CARD_H),s.game.keepsake.portrait())
		var reveal:=smoothstep(.55,1.,turn) if ln==6 else 1.
		var start:=surf.to_global(Vector3(0.,.0,.002))
		var offset:=Vector3(.216,.058,.078)
		var out:=reveal*(1.-slide)
		var move:=start+offset*out+Vector3.UP*(.045*sin(PI*slide))
		_put(picture,move,book.global_basis.orthonormalized()*Basis(Vector3.BACK,.108*out),1.+.067*slide)
		_ik1(s,4,1,picture.to_global(Vector3(.127,-.038,-.018)),"beam")
		s.targets.append(move)
	elif ln==11:
		_ik1(s,3,1,right_body.to_global(Vector3(49.,59.,42.)),"laugh")
	elif ln==12:
		_ik1(s,0,-1,page_l,"beam")
	s.set_meta("mp_focus_pts",[page_l,page_r,surf.to_global(Vector3(-.16,-.09,0.)),surf.to_global(Vector3(.16,.09,0.))])
	var shot:="al_stand_fold" if stand else ("al_unfold_pull" if closed else "al_line_"+str(ln))
	var aim_y:=1.05 if stand else (.889 if right_id==4 else .968)
	_aim(s,shot,eye,Vector3(6.85,aim_y,4.332),38.,.016)


# ---------------------------------------------------------------------------
# 7. mantel：吃饭也能看见
# ---------------------------------------------------------------------------

static func _live_album_spot(s, to: int) -> Vector3:
	var ks = s.game.keepsake
	if ks.get("cabinet") != null and is_instance_valid(ks.cabinet) and ks.cabinet.visible:
		return ks.book.global_position
	return CASE_POS[to] + Vector3(0.0, .144 if to==0 else .641, -.047 if to==0 else .05)


static func _mantel(s) -> void:
	var ln:int=s.line
	_base(s,6.4,4.3)
	var choose:bool=s.hot=="place" or (ln==0 and not _cue_done(s,0,"place"))
	if choose:
		# 盒子刚打开时两侧的站位接下来沿用，Banban 不用把整个脑袋埋在相册后面。
		var eye:=Vector3(6.878,1.451,6.343)
		var center:=Vector3(6.85,.734,4.42)
		var root:=_place_album_stage(s,center,eye,1.)
		root.get_node("UnderPivot").hide()
		_album_fill(s,root.get_node("Book"),true)
		_actor_g(s,0,6.21,4.126,.82,"smile",{},.074)
		_actor_g(s,3,7.45,4.116,-.945,"beam",{},.027,.036)
		_ik1(s,0,-1,root.to_global(Vector3(-.423,-.057,-.147)))
		_ik1(s,3,1,root.to_global(Vector3(.431,-.046,-.149)))
		_aim(s,"mt_choose_spot",eye,Vector3(6.85,1.,4.26),38.,.021)
		return

	if ln<=2:
		# 从 Nobi 的方向看。先露出半幅，再看 Banban 往旁边挪开。两处摆位各取自己的镜头。
		var spot:int=clampi(int(s.sim.done.get("tale_album",0)),0,1)
		var desk:=spot==0
		var dest:=_live_album_spot(s,spot)
		var u:=0. if ln<2 else (1. if s.low else smoothstep(.036,.743,s.age))
		var eye:=Vector3(5.042-.823*u,2.171,7.087-.712*u) if desk else Vector3(7.835,1.363,5.149)
		var look:=dest+Vector3(.295 if desk else -.163,.172 if desk else -.013,0.)
		# 柜上是推到相册旁的猫，树边是站在小几前的猫。
		var pos:=Vector3(3.913+.132*u,1.66,8.637+.106*u) if desk else Vector3(8.48-.413*u,.52,3.614)
		var tilt:=.031 if s.low else .031+.051*sin(PI*u)
		var pose:={}
		if ln==2 and not s.low:
			pose["left_foot"]=Transform3D(Basis.IDENTITY,Vector3(.0,sin(PI*u)*9.,.0))
		_actor_at(s,3,pos.x,pos.z,pos.y,_yaw_to(pos,eye)+(.117 if desk else -.131),"shy" if ln==1 else ("beam" if u>.72 else "smile"),pose,.082,tilt)
		s.targets.append(dest)
		_aim(s,"mt_sofa_half",eye,look,38. if desk else 35.,.014)
		return

	if ln in [3,4]:
		# 从贴在后院玻璃上的爪子切到倒影，玻璃里显示的是这一刻的小猫与衣服。
		var peer:=0. if ln==3 else (1. if s.low else smoothstep(.04,.69,s.age))
		var who:=0 if ln==3 else 2
		_actor_g(s,who,5.04+.192*peer,1.118,.874,"beam" if ln==3 else "wow",{},.067,.018)
		var cat:=_actor_g(s,3,6.503,.69,PI+.322*peer,"shy" if ln==4 else "grin",{},-.023,-.05,-.17*peer)
		_ik1(s,3,-1,cat.to_global(Vector3(-56.,61.,54.)))
		_aim(s,"mt_two_banban",Vector3(4.993,1.329,2.83),Vector3(5.907,.992,.635),38.,.015)
		return

	# Banban 下意识要退回去够相机。Yesbi 把手留下，旁边三只也挪进玻璃里。
	var gather:=1. if ln>5 or s.low else smoothstep(.019,1.213,s.age)
	var together:=1. if ln>8 or (ln==8 and s.low) else (smoothstep(.013,.92,s.age) if ln==8 else 0.)
	var x:=6.01-.338*(1.-gather)
	var z:=1.146+.133*gather
	var face:="shy" if ln in [6,7,8] else "beam"
	var cat:=_actor_g(s,3,x,z,.255,face,{},.062 if ln==7 else .013,.02)
	_actor_g(s,4,x+.439,z+.171,-.52,"smile" if ln!=9 else "beam",{},-.091,.042)
	if ln==5:_hold_prop(s,3,"camera",.0,12)
	if ln in [6,7,8,9,10]:
		_hold_inner_hands(s,3,4,face,"beam" if ln==9 else "smile")
		var hands:Array=s.get_meta("mp_hold_pair",[3,1,4,-1])
		var free_side:=-int(hands[1])
		if ln==7:
			var dab:=1. if s.low else smoothstep(.035,.43,s.age)*(1.-.43*smoothstep(.84,1.22,s.age))
			var corner:Vector3=cat.to_global(Vector3(free_side*34.,87.,59.))
			_ik1(s,3,free_side,_paw(cat,free_side).lerp(corner,dab),"shy")
		elif ln==9:_ik1(s,3,free_side,cat.to_global(Vector3(44.*free_side,46.,32.)),"beam")
	# 等它眨眨眼，留两句近景，再把五只一起带回来。
	if ln not in [6,7]:
		var step:=.464*(1.-gather)
		_actor_g(s,0,5.052-step+.096*together,1.487+.248*step,.427,"smile",{},.052,.035)
		_actor_g(s,1,4.183-step+.143*together,1.204-.055*together,.70,"beam" if ln>=9 else "smile",{},.041,.035)
		_actor_g(s,2,7.409+step-.222*together,1.304+.115*together,-.786,"beam" if ln==9 else "smile",{},.074+.053*together,-.044)
	if ln in [6,7]:
		_aim(s,"mt_window_warm",Vector3(6.41,1.156,2.717),Vector3(6.182,.872,1.348),37.,.012)
	else:
		_aim(s,"mt_window_warm",Vector3(5.788,1.501,4.813),Vector3(5.862,1.018,1.218),41.,.024)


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
		if m.has_meta("mp_look_lock") or (s.current=="mantel" and i==3 and s.line in [3,4]):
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
		var cap := .235 if s.current in ["prints","parcel","album","mantel","stockings"] else .5
		var yaw_want = clampf(atan2(local_dir.x, maxf(local_dir.z, 0.15)) * 0.55, -cap, cap)
		var p: Dictionary = (m.get_meta("mp_last_pose") as Dictionary).duplicate()
		var old_h: Transform3D = p.get("head", Transform3D.IDENTITY)
		p["head"] = _look(s, i, old_h.basis * Basis(Vector3.UP, yaw_want))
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
