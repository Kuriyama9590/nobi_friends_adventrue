extends RefCounted
## 五小只日常冬装立体衣片（wardrobe 槽位 id=20 专用）。
## 只使用 wardrobe 原关节、原 cloth/edge 着色器与 materials 缓存；
## 身体与头部曲面直接从当前角色网格采样，不改动原身任何部件。

const CREAM = "fff1ce"
const GOLD = "ffbd43"

# 各角色 id=20 时有衣片的槽位；未列出的槽位留空，支持单槽隐藏与还原。
const SLOTS = {
	"Nobi": [1, 2, 4, 5],
	"Bobo": [1, 2, 3, 4],
	"Bibi": [1, 2, 4],
	"Banban": [1, 2, 3, 4, 5],
	"Yesbi": [1, 3, 4],
}

static var _ell_cache = {}


class Geo:
	extends RefCounted
	var v = PackedVector3Array()
	var n = PackedVector3Array()
	var uv = PackedVector2Array()
	var idx = PackedInt32Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
			ua = Vector2.ZERO, ub = Vector2.ZERO, uc = Vector2.ZERO) -> void:
		var cr = (b - a).cross(c - a)
		if cr.length_squared() < 0.0000001:
			return
		if cr.dot(na + nb + nc) > 0.0:
			var tv = b
			b = c
			c = tv
			var tn = nb
			nb = nc
			nc = tn
			var tu = ub
			ub = uc
			uc = tu
		var base = v.size()
		v.append(a)
		v.append(b)
		v.append(c)
		n.append(na)
		n.append(nb)
		n.append(nc)
		uv.append(ua)
		uv.append(ub)
		uv.append(uc)
		idx.append(base)
		idx.append(base + 1)
		idx.append(base + 2)

	func append_geo(g: Geo, xf: Transform3D = Transform3D.IDENTITY, fix: Callable = Callable()) -> void:
		var base = v.size()
		var nb = xf.basis.inverse().transposed()
		for i in g.v.size():
			var p: Vector3 = xf * g.v[i]
			if fix.is_valid():
				p = fix.call(p)
			v.append(p)
			n.append((nb * g.n[i]).normalized())
			uv.append(g.uv[i] if i < g.uv.size() else Vector2.ZERO)
		var positive = xf.basis.determinant() >= 0.0
		var k = 0
		while k < g.idx.size():
			var i0: int = g.idx[k]
			var i1: int = g.idx[k + 1]
			var i2: int = g.idx[k + 2]
			if not positive:
				var t = i1
				i1 = i2
				i2 = t
			if fix.is_valid():
				var a: Vector3 = v[base + i0]
				var b: Vector3 = v[base + i1]
				var c: Vector3 = v[base + i2]
				var nsum: Vector3 = n[base + i0] + n[base + i1] + n[base + i2]
				if (b - a).cross(c - a).dot(nsum) > 0.0:
					var t2 = i1
					i1 = i2
					i2 = t2
			idx.append(base + i0)
			idx.append(base + i1)
			idx.append(base + i2)
			k += 3

	func to_mesh() -> ArrayMesh:
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = idx
		var m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return m


# 身体 / 头部三角网格的切片与射线查询，用于衣片贴合与表面装饰落位。
class SurfaceField:
	extends RefCounted
	var verts = PackedVector3Array()
	var norms = PackedVector3Array()
	var idx = PackedInt32Array()
	var tmin = PackedVector3Array()
	var tmax = PackedVector3Array()
	var slices = {}
	var ybins = {}
	var src_mesh = null

	func _init(mesh: ArrayMesh) -> void:
		src_mesh = mesh
		var arr = mesh.surface_get_arrays(0)
		verts = arr[Mesh.ARRAY_VERTEX]
		if arr[Mesh.ARRAY_NORMAL] != null:
			norms = arr[Mesh.ARRAY_NORMAL]
		else:
			norms = PackedVector3Array()
			norms.resize(verts.size())
		if arr[Mesh.ARRAY_INDEX] != null:
			idx = arr[Mesh.ARRAY_INDEX]
		else:
			idx = PackedInt32Array()
			for i in verts.size():
				idx.append(i)
		var tris = idx.size() / 3
		tmin.resize(tris)
		tmax.resize(tris)
		for k in tris:
			var a = verts[idx[3 * k]]
			var b = verts[idx[3 * k + 1]]
			var c = verts[idx[3 * k + 2]]
			tmin[k] = Vector3(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)), minf(a.z, minf(b.z, c.z)))
			tmax[k] = Vector3(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)), maxf(a.z, maxf(b.z, c.z)))
			var b_lo = int(floor(tmin[k].y / 2.0))
			var b_hi = int(floor(tmax[k].y / 2.0))
			for bi in range(b_lo, b_hi + 1):
				if not ybins.has(bi):
					ybins[bi] = []
				ybins[bi].append(k)

	func slice(y: float) -> PackedFloat32Array:
		var key = roundf(y * 2.0)
		if slices.has(key):
			return slices[key]
		var yy = key * 0.5
		var out = PackedFloat32Array()
		var base_bin = int(floor(yy / 2.0))
		# 三角形已按覆盖区间登记到所有跨过的桶，yy 所在桶即包含全部候选三角形。
		var tris: Array = ybins.get(base_bin, [])
		var xs = PackedFloat32Array()
		var zs = PackedFloat32Array()
		for k in tris:
			xs.clear()
			zs.clear()
			var i0: int = idx[3 * k]
			var i1: int = idx[3 * k + 1]
			var i2: int = idx[3 * k + 2]
			var a = verts[i0]
			var b = verts[i1]
			var c = verts[i2]
			if maxf(a.y, maxf(b.y, c.y)) < yy or minf(a.y, minf(b.y, c.y)) > yy:
				continue
			if (a.y <= yy and b.y > yy) or (b.y <= yy and a.y > yy):
				var t = (yy - a.y) / (b.y - a.y)
				xs.append(a.x + (b.x - a.x) * t)
				zs.append(a.z + (b.z - a.z) * t)
			if (b.y <= yy and c.y > yy) or (c.y <= yy and b.y > yy):
				var t2 = (yy - b.y) / (c.y - b.y)
				xs.append(b.x + (c.x - b.x) * t2)
				zs.append(b.z + (c.z - b.z) * t2)
			if (c.y <= yy and a.y > yy) or (a.y <= yy and c.y > yy):
				var t3 = (yy - c.y) / (a.y - c.y)
				xs.append(c.x + (a.x - c.x) * t3)
				zs.append(c.z + (a.z - c.z) * t3)
			if xs.size() >= 2:
				out.append(xs[0])
				out.append(zs[0])
				out.append(xs[1])
				out.append(zs[1])
		slices[key] = out
		return out

	func ray_ts(ox: float, oz: float, dx: float, dz: float, y: float, z_mul = 1.0) -> PackedFloat32Array:
		var segs = slice(y)
		var ts = PackedFloat32Array()
		var s = 0
		while s + 3 < segs.size():
			var ax: float = segs[s]
			var az: float = segs[s + 1] * z_mul
			var bx: float = segs[s + 2]
			var bz: float = segs[s + 3] * z_mul
			s += 4
			var ex = bx - ax
			var ez = bz - az
			var den = dx * ez - dz * ex
			if absf(den) < 0.00001:
				continue
			var qx = ax - ox
			var qz = az - oz
			var t = (qx * ez - qz * ex) / den
			var u = (qx * dz - qz * dx) / den
			if t > 0.001 and u >= -0.0005 and u <= 1.0005:
				ts.append(t)
		for i in range(1, ts.size()):
			var val = ts[i]
			var j = i - 1
			while j >= 0 and ts[j] > val:
				ts[j + 1] = ts[j]
				j -= 1
			ts[j + 1] = val
		return ts

	var pgrid = PackedFloat32Array()
	var pg_ymin = 0.0
	var pg_yspan = 1.0
	var pg_rows = 0
	const PG_NA = 48

	static func _max_t_slice(segs: PackedFloat32Array, dx: float, dz: float) -> float:
		var best = -1.0
		var s = 0
		while s + 3 < segs.size():
			var ax: float = segs[s]
			var az: float = segs[s + 1]
			var bx: float = segs[s + 2]
			var bz: float = segs[s + 3]
			s += 4
			var ex = bx - ax
			var ez = bz - az
			var den = dx * ez - dz * ex
			if absf(den) < 0.00001:
				continue
			var t = (ax * ez - az * ex) / den
			var u = (ax * dz - az * dx) / den
			if t > best and u >= -0.0005 and u <= 1.0005 and t > 0.001:
				best = t
		return best

	func _ensure_pgrid() -> void:
		if pgrid.size() > 0 or tmin.size() == 0:
			return
		var ymin = tmin[0].y
		var ymax = tmax[0].y
		for k in tmin.size():
			ymin = minf(ymin, tmin[k].y)
			ymax = maxf(ymax, tmax[k].y)
		pg_ymin = floorf(ymin - 1.0)
		var pg_yend = ceilf(ymax + 1.0)
		pg_yspan = maxf(1.0, pg_yend - pg_ymin)
		pg_rows = int(round(pg_yspan)) + 1
		pgrid.resize(pg_rows * PG_NA)
		for r in pg_rows:
			var yy = pg_ymin + float(r)
			var segs = slice(yy)
			for j in PG_NA:
				var aj = -PI + TAU * float(j) / float(PG_NA)
				var rv = _max_t_slice(segs, sin(aj), cos(aj))
				pgrid[r * PG_NA + j] = maxf(0.0, rv)

	func radius_at(y: float, a: float) -> float:
		_ensure_pgrid()
		if pgrid.size() == 0 or pg_rows < 2:
			return 20.0
		var aw = fposmod(a + PI, TAU)  # 0..TAU，与 -PI + j*da 对应
		var ua = aw / TAU * float(PG_NA)
		var j0 = int(floor(ua)) % PG_NA
		var j1 = (j0 + 1) % PG_NA
		var fa = ua - floor(ua)
		var gy = clampf(y - pg_ymin, 0.0, float(pg_rows - 1) - 0.001)
		var r0 = int(floor(gy))
		var r1 = mini(r0 + 1, pg_rows - 1)
		var fy = gy - float(r0)
		var b0 = r0 * PG_NA
		var b1 = r1 * PG_NA
		var va = lerpf(pgrid[b0 + j0], pgrid[b0 + j1], fa)
		var vb = lerpf(pgrid[b1 + j0], pgrid[b1 + j1], fa)
		var v = lerpf(va, vb, fy)
		if v > 0.01:
			return v
		# 极点外邻近有效行回退
		for r in pg_rows:
			var val = pgrid[r * PG_NA + j0]
			if val > 0.01:
				return val
		return 20.0

	func point_at(y: float, a: float, offset = 0.0) -> Vector3:
		var r = radius_at(y, a) + offset
		return Vector3(r * sin(a), y, r * cos(a))

	# 若点位于皮肤外轮廓内（耳瓣区域局部星形近似），沿径向推出到外侧 margin 处。
	func push_outside(p: Vector3, margin = 1.0) -> Vector3:
		# 耳沟中缝凹谷点保持原样，避免被推到外瓣远端。
		if absf(p.x) < 7.5 and p.y > 68.0:
			return p
		var r = Vector2(p.x, p.z).length()
		if r < 0.5:
			return p
		var a = atan2(p.x, p.z)
		var r_out = radius_at(p.y, a)
		if r_out <= 0.0 or r >= r_out:
			return p
		return Vector3(p.x / r * (r_out + margin), p.y, p.z / r * (r_out + margin))

	# 沿 z_mul 缩放后的水平截面求前表面 z（用于 body 空间对照 head.scale.z）。
	func front_z_at(x: float, y: float, z_mul = 1.0) -> float:
		var segs = slice(y)
		var best = -10000.0
		var found = false
		var s = 0
		while s + 3 < segs.size():
			var ax: float = segs[s]
			var bx: float = segs[s + 2]
			if (ax <= x and bx >= x) or (bx <= x and ax >= x):
				if absf(bx - ax) > 0.00001:
					var t = (x - ax) / (bx - ax)
					var z: float = (segs[s + 1] + t * (segs[s + 3] - segs[s + 1])) * z_mul
					best = maxf(best, z)
					found = true
			s += 4
		return best if found else -10000.0

	func cast_from(target: Vector3, dir: Vector3) -> Dictionary:
		var d = dir.normalized()
		var from = target - d * 280.0
		var dir_len = 420.0
		var best_t = 1e9
		var best_pos = target
		var best_n = -d
		var ok = false
		for k in tmin.size():
			var mn = tmin[k]
			var mx = tmax[k]
			var t0 = 0.0
			var t1 = dir_len
			var hit_box = true
			for axis in 3:
				var o = from[axis]
				var span = d[axis] * dir_len
				if absf(span) < 0.000001:
					if o < mn[axis] or o > mx[axis]:
						hit_box = false
						break
				else:
					var ta = (mn[axis] - o) / d[axis]
					var tb = (mx[axis] - o) / d[axis]
					if ta > tb:
						var tmp = ta
						ta = tb
						tb = tmp
					t0 = maxf(t0, ta)
					t1 = minf(t1, tb)
					if t0 > t1:
						hit_box = false
						break
			if not hit_box:
				continue
			var a = verts[idx[3 * k]]
			var b = verts[idx[3 * k + 1]]
			var c = verts[idx[3 * k + 2]]
			var e1 = b - a
			var e2 = c - a
			var h = d.cross(e2)
			var det = e1.dot(h)
			if absf(det) < 0.000001:
				continue
			var inv = 1.0 / det
			var sv = from - a
			var u = inv * sv.dot(h)
			if u < -0.001 or u > 1.001:
				continue
			var q = sv.cross(e1)
			var vv = inv * d.dot(q)
			if vv < -0.001 or u + vv > 1.001:
				continue
			var t = inv * e2.dot(q)
			if t > 0.0 and t < best_t and t < dir_len:
				best_t = t
				best_pos = from + d * t
				var n0 = norms[idx[3 * k]] if idx[3 * k] < norms.size() else Vector3.UP
				var n1 = norms[idx[3 * k + 1]] if idx[3 * k + 1] < norms.size() else Vector3.UP
				var n2 = norms[idx[3 * k + 2]] if idx[3 * k + 2] < norms.size() else Vector3.UP
				var nn = n0 * (1.0 - u - vv) + n1 * u + n2 * vv
				if nn.length_squared() < 0.001:
					nn = e1.cross(e2)
				nn = nn.normalized()
				if nn.dot(d) > 0.0:
					nn = -nn
				best_n = nn
				ok = true
		return {"ok": ok, "pos": best_pos, "n": best_n}


# 衣身外层曲面：在基础网格（或内层衣面）外沿径向偏移 table(y) 并叠加褶皱。
class ShellSurf:
	extends RefCounted
	var field: SurfaceField = null
	var base_surf: ShellSurf = null
	var table: Array = []
	var pleat_amp = 0.0
	var pleat_n = 16
	var pleat_phase = 0.0
	var pleat_y_top = 0.0
	var pleat_y_bot = -30.0
	var table_is_smooth = false

	static func _interp(tab: Array, y: float) -> float:
		if tab.size() == 0:
			return 0.0
		if y <= float(tab[0][0]):
			return float(tab[0][1])
		for i in range(1, tab.size()):
			var y0 = float(tab[i - 1][0])
			var y1 = float(tab[i][0])
			if y <= y1:
				var t = (y - y0) / maxf(0.001, y1 - y0)
				return lerpf(float(tab[i - 1][1]), float(tab[i][1]), t)
		return float(tab[tab.size() - 1][1])

	func base_r(y: float, a: float) -> float:
		var r = base_surf.base_r(y, a) if base_surf != null else (field.radius_at(y, a) if field != null else 50.0)
		r += _interp(table, y)
		if pleat_amp != 0.0:
			var fade = clampf((pleat_y_top - y) / maxf(1.0, pleat_y_top - pleat_y_bot), 0.0, 1.0)
			r += pleat_amp * fade * cos(float(pleat_n) * a + pleat_phase)
		return r

	func pt(y: float, a: float, lift = 0.0) -> Vector3:
		var r = base_r(y, a) + lift
		return Vector3(r * sin(a), y, r * cos(a))

	func nrm(y: float, a: float) -> Vector3:
		var pu = pt(y, a + 0.03) - pt(y, a - 0.03)
		var pv = pt(y + 1.0, a) - pt(y - 1.0, a)
		var n = pu.cross(pv)
		if n.length_squared() < 0.000001:
			return Vector3(sin(a), 0.0, cos(a)).normalized()
		n = n.normalized()
		if n.dot(Vector3(sin(a), 0.0, cos(a))) < 0.0:
			n = -n
		return n


# 围巾尾端在环面上的映射（带轻微外撇角）。
class TailMap:
	extends RefCounted
	var surf: ShellSurf
	var a_top: float
	var y_top: float
	var length: float
	var lift: float
	var splay: float

	func _init(s: ShellSurf, angle_top: float, top_y: float, len_y: float, base_lift: float, splay_amt: float) -> void:
		surf = s
		a_top = angle_top
		y_top = top_y
		length = len_y
		lift = base_lift
		splay = splay_amt

	func pt(lx: float, ly: float, lz: float) -> Vector3:
		var yc = y_top - length * 0.5
		var y = yc + ly
		var t = clampf((y_top - y) / maxf(1.0, length), -0.1, 1.2)
		var ac = a_top + splay * t
		var rr = maxf(14.0, surf.base_r(y, ac))
		var a = ac + lx / rr
		return surf.pt(y, a, lift + lz)

	func nrm(lx: float, ly: float) -> Vector3:
		var yc = y_top - length * 0.5
		var y = yc + ly
		var t = clampf((y_top - y) / maxf(1.0, length), -0.1, 1.2)
		var ac = a_top + splay * t
		var rr = maxf(14.0, surf.base_r(y, ac))
		return surf.nrm(y, ac + lx / rr)


# 贴片在环面上的 (lx, ly) -> 曲面三维坐标映射。
class PatchMap:
	extends RefCounted
	var surf: ShellSurf
	var a0: float
	var y0: float
	var lift: float

	func _init(s: ShellSurf, angle0: float, y_center: float, base_lift: float) -> void:
		surf = s
		a0 = angle0
		y0 = y_center
		lift = base_lift

	func pt(lx: float, ly: float, lz: float) -> Vector3:
		var y = y0 + ly
		var rr = maxf(14.0, surf.base_r(y, a0))
		var a = a0 + lx / rr
		return surf.pt(y, a, lift + lz)

	func nrm(lx: float, ly: float) -> Vector3:
		var y = y0 + ly
		var rr = maxf(14.0, surf.base_r(y, a0))
		var a = a0 + lx / rr
		return surf.nrm(y, a)


class Dresser:
	extends RefCounted
	var w = null
	var actor: Node3D
	var hero = ""
	var cloth: Node3D
	var groups = {}
	var order: Array = []
	var _fields = {}

	func _init(wardrobe, actor_node: Node3D, root_cloth: Node3D) -> void:
		w = wardrobe
		actor = actor_node
		hero = actor.hero
		cloth = root_cloth

	func field_of(joint: Node3D, key: String) -> SurfaceField:
		var meta_key = "wc_sf_" + key
		for c in joint.get_children():
			if c is MeshInstance3D and c.mesh is ArrayMesh:
				var mesh: ArrayMesh = c.mesh
				if actor.has_meta(meta_key):
					var cached = actor.get_meta(meta_key)
					if cached is SurfaceField and cached.src_mesh == mesh:
						return cached
				var sf = SurfaceField.new(mesh)
				actor.set_meta(meta_key, sf)
				return sf
		return null

	func group_for(parent: Node3D, color: String, edge: float, weave: int, accent: String) -> Geo:
		var key = [parent.get_instance_id(), color, edge, weave, accent]
		if not groups.has(key):
			groups[key] = {"parent": parent, "color": color, "edge": edge, "weave": weave, "accent": accent, "geo": Geo.new()}
			order.append(key)
		return groups[key]["geo"]

	func emit(g: Geo, color: String, edge = 0.0, weave = 0, accent = CREAM, parent: Node3D = null,
			xf: Transform3D = Transform3D.IDENTITY, fix: Callable = Callable()) -> void:
		if g == null or g.idx.size() == 0:
			return
		var p = parent if parent != null else cloth
		group_for(p, color, edge, weave, accent).append_geo(g, xf, fix)

	func make_group(parent: Node3D, pos: Vector3, rot = Vector3.ZERO) -> Node3D:
		var n = Node3D.new()
		n.position = pos
		n.rotation = rot
		parent.add_child(n)
		return n

	func finish() -> void:
		for key in order:
			var item: Dictionary = groups[key]
			var g: Geo = item["geo"]
			if g.idx.size() == 0:
				continue
			var prev: Node3D = w.cloth
			w.cloth = item["parent"]
			w._add(g.to_mesh(), item["color"], item["edge"], item["weave"], item["accent"])
			w.cloth = prev
		w.cloth = cloth


# ---------------------------------------------------------------------------
# 通用几何函数
# ---------------------------------------------------------------------------

static func _place(rot = Vector3.ZERO, pos = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot), pos)


static func _frame_basis(z_dir: Vector3, up_hint = Vector3.UP) -> Basis:
	var z = z_dir.normalized()
	var y = up_hint - z * up_hint.dot(z)
	if y.length_squared() < 0.001:
		y = Vector3.FORWARD - z * Vector3.FORWARD.dot(z)
		if y.length_squared() < 0.001:
			y = Vector3.RIGHT
	y = y.normalized()
	var x = y.cross(z).normalized()
	return Basis(x, y, z)


static func _ellipsoid(size: Vector3, scallop = 0.0, lobes = 9, nu = 28, nv = 18) -> Geo:
	var key = "%s_%.3f_%d_%d_%d" % [str(size), scallop, lobes, nu, nv]
	if _ell_cache.has(key):
		return _ell_cache[key]
	var g = Geo.new()
	var pos_at = func(lon: float, lat: float) -> Vector3:
		var ripple = 1.0 + scallop * cos(float(lobes) * lon) * cos(lat)
		return Vector3(size.x * cos(lat) * sin(lon) * ripple, size.y * sin(lat), size.z * cos(lat) * cos(lon) * ripple)
	var grid = []
	var ngrid = []
	for i in nv + 1:
		var lat = PI * (float(i) / float(nv) - 0.5)
		var row = []
		var nrow = []
		for j in nu + 1:
			var lon = TAU * float(j) / float(nu)
			row.append(pos_at.call(lon, lat))
			var du: Vector3 = pos_at.call(lon + 0.003, lat) - pos_at.call(lon - 0.003, lat)
			var dv: Vector3 = pos_at.call(lon, lat + 0.003) - pos_at.call(lon, lat - 0.003)
			var nn = du.cross(dv)
			if nn.length_squared() < 0.0000001:
				nn = Vector3(sin(lon), 0.0, cos(lon))
			nrow.append(nn.normalized())
		grid.append(row)
		ngrid.append(nrow)
	for i in nv:
		for j in nu:
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i + 1][j]
			var c: Vector3 = grid[i][j + 1]
			var d: Vector3 = grid[i + 1][j + 1]
			var na: Vector3 = ngrid[i][j]
			var nb: Vector3 = ngrid[i + 1][j]
			var nc: Vector3 = ngrid[i][j + 1]
			var nd: Vector3 = ngrid[i + 1][j + 1]
			g.tri(a, b, d, na, nb, nd, Vector2(float(j) / nu, float(i) / nv), Vector2(float(j) / nu, float(i + 1) / nv), Vector2(float(j + 1) / nu, float(i + 1) / nv))
			g.tri(a, d, c, na, nd, nc, Vector2(float(j) / nu, float(i) / nv), Vector2(float(j + 1) / nu, float(i + 1) / nv), Vector2(float(j + 1) / nu, float(i) / nv))
	_ell_cache[key] = g
	return g


static func _rr_poly(w: float, h: float, r: float, seg = 4) -> PackedVector2Array:
	var out = PackedVector2Array()
	var hw = w * 0.5
	var hh = h * 0.5
	var rr = minf(r, minf(hw, hh) * 0.95)
	var corners = [
		Vector2(hw - rr, -hh + rr), -PI * 0.5,
		Vector2(hw - rr, hh - rr), 0.0,
		Vector2(-hw + rr, hh - rr), PI * 0.5,
		Vector2(-hw + rr, -hh + rr), PI,
	]
	for c in range(0, corners.size(), 2):
		var center: Vector2 = corners[c]
		var a0: float = corners[c + 1]
		for s in seg + 1:
			var a: float = a0 + (PI * 0.5) * float(s) / float(seg)
			out.append(center + Vector2(cos(a), sin(a)) * rr)
	return out


static func _disc_poly(rx: float, ry: float, n = 32) -> PackedVector2Array:
	var out = PackedVector2Array()
	for i in n:
		var a = TAU * float(i) / float(n)
		out.append(Vector2(cos(a) * rx, sin(a) * ry))
	return out


static func _diamond_poly(w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, h * 0.5), Vector2(w * 0.5, 0), Vector2(0, -h * 0.5), Vector2(-w * 0.5, 0)])


static func _extrude(poly_in: PackedVector2Array, depth: float) -> Geo:
	var poly = poly_in.duplicate()
	var area = 0.0
	for i in poly.size():
		var p = poly[i]
		var q = poly[(i + 1) % poly.size()]
		area += p.x * q.y - q.x * p.y
	if area < 0.0:
		var rev = PackedVector2Array()
		for i in range(poly.size() - 1, -1, -1):
			rev.append(poly[i])
		poly = rev
	var g = Geo.new()
	var tris = Geometry2D.triangulate_polygon(poly)
	var fwd = Vector3(0, 0, 1)
	var bwd = Vector3(0, 0, -1)
	for k in range(0, tris.size(), 3):
		var a: Vector2 = poly[tris[k]]
		var b: Vector2 = poly[tris[k + 1]]
		var c: Vector2 = poly[tris[k + 2]]
		g.tri(Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(c.x, c.y, 0), fwd, fwd, fwd,
			Vector2(a.x * 0.05, a.y * 0.05), Vector2(b.x * 0.05, b.y * 0.05), Vector2(c.x * 0.05, c.y * 0.05))
		g.tri(Vector3(a.x, a.y, -depth), Vector3(b.x, b.y, -depth), Vector3(c.x, c.y, -depth), bwd, bwd, bwd)
	for i in poly.size():
		var a = poly[i]
		var b = poly[(i + 1) % poly.size()]
		var dx = b.x - a.x
		var dy = b.y - a.y
		var sn = Vector3(dy, -dx, 0).normalized()
		var p0 = Vector3(a.x, a.y, 0)
		var p1 = Vector3(b.x, b.y, 0)
		var p2 = Vector3(b.x, b.y, -depth)
		var p3 = Vector3(a.x, a.y, -depth)
		g.tri(p0, p1, p2, sn, sn, sn)
		g.tri(p0, p2, p3, sn, sn, sn)
	return g


static func _extrude_mapped(poly: PackedVector2Array, depth: float, map_pt: Callable, map_nrm: Callable) -> Geo:
	var p = poly.duplicate()
	var area = 0.0
	for i in p.size():
		var a = p[i]
		var b = p[(i + 1) % p.size()]
		area += a.x * b.y - b.x * a.y
	if area < 0.0:
		var rev = PackedVector2Array()
		for i in range(p.size() - 1, -1, -1):
			rev.append(p[i])
		p = rev
	var g = Geo.new()
	var tris = Geometry2D.triangulate_polygon(p)
	for k in range(0, tris.size(), 3):
		var a: Vector2 = p[tris[k]]
		var b: Vector2 = p[tris[k + 1]]
		var c: Vector2 = p[tris[k + 2]]
		g.tri(map_pt.call(a.x, a.y, 0.0), map_pt.call(b.x, b.y, 0.0), map_pt.call(c.x, c.y, 0.0),
			map_nrm.call(a.x, a.y), map_nrm.call(b.x, b.y), map_nrm.call(c.x, c.y))
		g.tri(map_pt.call(a.x, a.y, -depth), map_pt.call(b.x, b.y, -depth), map_pt.call(c.x, c.y, -depth),
			-map_nrm.call(a.x, a.y), -map_nrm.call(b.x, b.y), -map_nrm.call(c.x, c.y))
	for i in p.size():
		var a = p[i]
		var b = p[(i + 1) % p.size()]
		var p0: Vector3 = map_pt.call(a.x, a.y, 0.0)
		var p1: Vector3 = map_pt.call(b.x, b.y, 0.0)
		var p2: Vector3 = map_pt.call(b.x, b.y, -depth)
		var p3: Vector3 = map_pt.call(a.x, a.y, -depth)
		var mid = (p0 + p1 + p2 + p3) * 0.25
		var center: Vector3 = map_pt.call(0.0, 0.0, -depth * 0.5)
		var sn = (p1 - p0).cross(p2 - p0)
		if sn.length_squared() < 0.000001:
			sn = mid - center
		sn = sn.normalized()
		var out_hint: Vector3 = map_pt.call((a.x + b.x) * 0.5 + (b.y - a.y), (a.y + b.y) * 0.5 - (b.x - a.x), -depth * 0.5) - map_pt.call((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, -depth * 0.5)
		if out_hint.length_squared() > 0.001:
			if sn.dot(out_hint) < 0.0:
				sn = -sn
		elif sn.dot(mid - center) < 0.0:
			sn = -sn
		g.tri(p0, p1, p2, sn, sn, sn)
		g.tri(p0, p2, p3, sn, sn, sn)
	return g


# 凸多边形在曲面上的细分厚片：径向环 + 周向重采样，消除大贴片的弦内切问题。
static func _curved_slab(poly_in: PackedVector2Array, depth: float, map_pt: Callable, map_nrm: Callable, step = 2.5) -> Geo:
	var p = poly_in.duplicate()
	var area = 0.0
	for i in p.size():
		var a = p[i]
		var b = p[(i + 1) % p.size()]
		area += a.x * b.y - b.x * a.y
	if area < 0.0:
		var rev = PackedVector2Array()
		for i in range(p.size() - 1, -1, -1):
			rev.append(p[i])
		p = rev
	# 多边形质心：所有径向插值与中心扇都相对质心进行（支持偏心圆角矩形）
	var c2d = Vector2.ZERO
	for a in p:
		c2d += a
	c2d /= float(maxi(1, p.size()))
	# 沿边界按弧长均匀重采样
	var bnd: Array[Vector2] = []
	for i in p.size():
		var pa = p[i]
		var pb = p[(i + 1) % p.size()]
		var ns = maxi(1, ceili(pa.distance_to(pb) / step))
		for k in ns:
			bnd.append(pa.lerp(pb, float(k) / float(ns)))
	var kn = bnd.size()
	var max_r = 0.5
	for b in bnd:
		max_r = maxf(max_r, b.distance_to(c2d))
	var m = clampi(ceili(max_r / maxf(0.8, step)), 2, 14)
	var rings_top: Array = []
	var rings_bot: Array = []
	for s in range(1, m + 1):
		var t = float(s) / float(m)
		var rt: Array = []
		var rb: Array = []
		for j in kn:
			var lx = c2d.x + (bnd[j].x - c2d.x) * t
			var ly = c2d.y + (bnd[j].y - c2d.y) * t
			rt.append([map_pt.call(lx, ly, 0.0), map_nrm.call(lx, ly)])
			rb.append([map_pt.call(lx, ly, -depth), -map_nrm.call(lx, ly)])
		rings_top.append(rt)
		rings_bot.append(rb)
	var g = Geo.new()
	var c0: Vector3 = map_pt.call(c2d.x, c2d.y, 0.0)
	var nc0: Vector3 = map_nrm.call(c2d.x, c2d.y)
	var cb: Vector3 = map_pt.call(c2d.x, c2d.y, -depth)
	var ncb: Vector3 = -nc0
	for j in kn:
		var j2 = (j + 1) % kn
		var a1: Array = rings_top[0][j]
		var b1: Array = rings_top[0][j2]
		g.tri(c0, a1[0], b1[0], nc0, a1[1], b1[1])
		var ba: Array = rings_bot[0][j]
		var bb: Array = rings_bot[0][j2]
		g.tri(cb, ba[0], bb[0], ncb, ba[1], bb[1])
		for s in range(m - 1):
			var ra0: Array = rings_top[s][j]
			var rb0: Array = rings_top[s][j2]
			var ra1: Array = rings_top[s + 1][j]
			var rb1: Array = rings_top[s + 1][j2]
			g.tri(ra0[0], ra1[0], rb1[0], ra0[1], ra1[1], rb1[1])
			g.tri(ra0[0], rb1[0], rb0[0], ra0[1], rb1[1], rb0[1])
			var qa0: Array = rings_bot[s][j]
			var qb0: Array = rings_bot[s][j2]
			var qa1: Array = rings_bot[s + 1][j]
			var qb1: Array = rings_bot[s + 1][j2]
			g.tri(qa0[0], qa1[0], qb1[0], qa0[1], qa1[1], qb1[1])
			g.tri(qa0[0], qb1[0], qb0[0], qa0[1], qb1[1], qb0[1])
	# 侧边外法线
	var outer_top: Array = rings_top[m - 1]
	var outer_bot: Array = rings_bot[m - 1]
	for j in kn:
		var j2 = (j + 1) % kn
		var p0: Vector3 = outer_top[j][0]
		var p1: Vector3 = outer_top[j2][0]
		var p2: Vector3 = outer_bot[j2][0]
		var p3: Vector3 = outer_bot[j][0]
		var mid = (p0 + p1 + p2 + p3) * 0.25
		var center3 = (c0 + cb) * 0.5
		var sn = (p1 - p0).cross(p3 - p0)
		if sn.length_squared() < 0.000001:
			sn = mid - center3
		sn = sn.normalized()
		if sn.dot(mid - center3) < 0.0:
			sn = -sn
		g.tri(p0, p1, p2, sn, sn, sn)
		g.tri(p0, p2, p3, sn, sn, sn)
	return g


# 曲面扁盒（缝线、条纹、拉链、色带）：中心 (cx, cy)，方向 ux（二维单位向量）。
static func _box_patch(pm: PatchMap, center: Vector2, ux: Vector2, half_l: float, half_w: float, thick: float) -> Geo:
	var u = ux.normalized()
	var v = Vector2(-u.y, u.x)
	var poly = PackedVector2Array([
		center - u * half_l - v * half_w,
		center + u * half_l - v * half_w,
		center + u * half_l + v * half_w,
		center - u * half_l + v * half_w,
	])
	var st = maxf(1.4, minf(half_l, half_w) * 0.95)
	return _curved_slab(poly, thick, Callable(pm, "pt"), Callable(pm, "nrm"), st)


# 沿圆角矩形路径均匀排布缝线短划。
static func _stitch_loop(pm: PatchMap, w: float, h: float, inset: float, color_len = 2.0, gap = 1.8, thick = 0.55) -> Geo:
	var out = Geo.new()
	# 将 inset 后的圆角矩形离散成折线，再按弧长切段
	var path = _rr_poly(w - inset * 2.0, h - inset * 2.0, maxf(0.8, 2.5), 5)
	var pts = PackedVector2Array()
	for i in path.size() + 1:
		pts.append(path[i % path.size()])
	var seg_lens = PackedFloat32Array()
	var total = 0.0
	for i in pts.size() - 1:
		var l = pts[i].distance_to(pts[i + 1])
		seg_lens.append(l)
		total += l
	var pitch = color_len + gap
	var d = 0.0
	while d < total - color_len * 0.6:
		var mid_d = d + color_len * 0.5
		var acc = 0.0
		for i in seg_lens.size():
			if acc + seg_lens[i] >= mid_d:
				var t = (mid_d - acc) / maxf(0.0001, seg_lens[i])
				var pos = pts[i].lerp(pts[i + 1], t)
				var dir = (pts[i + 1] - pts[i]).normalized()
				out.append_geo(_box_patch(pm, pos, dir, color_len * 0.5, 0.45, thick))
				break
			acc += seg_lens[i]
		d += pitch
	return out


static func _sweep(pts: PackedVector3Array, normals_hint: PackedVector3Array, half_w: float, half_t: float,
		super_p = 2.0, closed = false, samples_per_seg = 4, cross_seg = 10, round_caps = true) -> Geo:
	if pts.size() < 2:
		return Geo.new()
	var path = PackedVector3Array()
	var nrm = PackedVector3Array()
	var count = pts.size()
	var seg_total = count if closed else count - 1
	for i in seg_total:
		var p0 = pts[(i - 1 + count) % count] if closed or i > 0 else pts[0] + (pts[0] - pts[1])
		var p1 = pts[i % count]
		var p2 = pts[(i + 1) % count]
		var p3 = pts[(i + 2) % count] if (closed or i + 2 < count) else pts[count - 1] + (pts[count - 1] - pts[count - 2])
		var n0 = normals_hint[i % count]
		var n1 = normals_hint[(i + 1) % count]
		for s in samples_per_seg:
			var t = float(s) / float(samples_per_seg)
			var t2 = t * t
			var t3 = t2 * t
			var v = 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			path.append(v)
			nrm.append(n0.lerp(n1, t).normalized())
	if not closed:
		path.append(pts[count - 1])
		nrm.append(normals_hint[count - 1])
	var rows = path.size()
	var cols = cross_seg
	var grid = []
	var ngrid = []
	var frames = []
	for i in rows:
		var prev_i = (i - 1 + rows) % rows if closed else maxi(i - 1, 0)
		var next_i = (i + 1) % rows if closed else mini(i + 1, rows - 1)
		var tan = path[next_i] - path[prev_i]
		if tan.length_squared() < 0.000001:
			tan = Vector3.FORWARD
		tan = tan.normalized()
		var nn = nrm[i] - tan * nrm[i].dot(tan)
		if nn.length_squared() < 0.0001:
			nn = tan.cross(Vector3.UP)
		nn = nn.normalized()
		var wdir = tan.cross(nn).normalized()
		frames.append([wdir, nn, tan])
	for i in rows:
		var row = []
		var nrow = []
		var wdir: Vector3 = frames[i][0]
		var nn: Vector3 = frames[i][1]
		for j in cols + 1:
			var phi = TAU * float(j % cols) / float(cols)
			var cp = cos(phi)
			var sp = sin(phi)
			var e = 2.0 / super_p
			var lx = half_w * signf(cp) * pow(absf(cp), e)
			var ly = half_t * signf(sp) * pow(absf(sp), e)
			var gx = signf(cp) * pow(maxf(absf(cp), 0.001), maxf(0.05, 2.0 / super_p - 1.0)) / maxf(half_w, 0.01)
			var gy = signf(sp) * pow(maxf(absf(sp), 0.001), maxf(0.05, 2.0 / super_p - 1.0)) / maxf(half_t, 0.01)
			row.append(path[i] + wdir * lx + nn * ly)
			nrow.append((wdir * gx + nn * gy).normalized())
		grid.append(row)
		ngrid.append(nrow)
	var g = Geo.new()
	var row_steps = rows if closed else rows - 1
	for i in row_steps:
		var i2 = (i + 1) % rows
		for j in cols:
			var u0 = float(j) / cols
			var u1 = float(j + 1) / cols
			var v0 = float(i) / row_steps
			var v1 = float(i + 1) / row_steps
			g.tri(grid[i][j], grid[i2][j], grid[i2][j + 1], ngrid[i][j], ngrid[i2][j], ngrid[i2][j + 1], Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1))
			g.tri(grid[i][j], grid[i2][j + 1], grid[i][j + 1], ngrid[i][j], ngrid[i2][j + 1], ngrid[i][j + 1], Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0))
	if not closed and round_caps:
		for end_sign in [-1.0, 1.0]:
			var ei = 0 if end_sign < 0.0 else rows - 1
			var wdir: Vector3 = frames[ei][0]
			var nn: Vector3 = frames[ei][1]
			var tan: Vector3 = frames[ei][2] * end_sign
			var cap_center = path[ei]
			var rings = []
			for r in 3:
				var ang = (PI * 0.5) * float(r + 1) / 4.0
				var rr_x = half_w * cos(ang)
				var rr_y = half_t * cos(ang)
				var adv = maxf(half_w, half_t) * 0.55 * sin(ang)
				var rrow = []
				for j in cols + 1:
					var phi = TAU * float(j % cols) / float(cols)
					rrow.append(cap_center + tan * adv + wdir * cos(phi) * rr_x + nn * sin(phi) * rr_y)
				rings.append(rrow)
			var tip = cap_center + tan * (maxf(half_w, half_t) * 0.65)
			for j in cols:
				var nc0: Vector3 = (grid[ei][j] - cap_center + tan * maxf(half_w, half_t) * 0.4).normalized()
				var nc1: Vector3 = (rings[0][j] - cap_center + tan * maxf(half_w, half_t) * 0.5).normalized()
				var nc2: Vector3 = (rings[1][j] - cap_center + tan * maxf(half_w, half_t) * 0.7).normalized()
				g.tri(grid[ei][j], rings[0][j], rings[0][j + 1], nc0, nc1, nc1)
				g.tri(grid[ei][j], rings[0][j + 1], grid[ei][j + 1], nc0, nc1, nc0)
				g.tri(rings[0][j], rings[1][j], rings[1][j + 1], nc1, nc2, nc2)
				g.tri(rings[0][j], rings[1][j + 1], rings[0][j + 1], nc1, nc2, nc1)
				g.tri(rings[1][j], tip, rings[1][j + 1], nc2, tan, nc2)
	return g


static func _loft_fn(rows: Array, n_seg: int, point_fn: Callable, holes: Array = [], a_min: float = -PI, a_max: float = PI, closed_loop: bool = true) -> Geo:
	var g = Geo.new()
	var rcount = rows.size()
	var grid = []
	for i in rcount:
		var row: Dictionary = rows[i]
		var rrow = []
		for j in n_seg + 1:
			var u = float(j) / float(n_seg)
			var a = lerpf(a_min, a_max, u) if closed_loop else lerpf(a_min, a_max, float(j) / float(n_seg))
			if closed_loop:
				a = lerpf(a_min, a_max, float(j % n_seg) / float(n_seg))
			rrow.append(point_fn.call(row, a))
		grid.append(rrow)
	var ngrid = []
	for i in rcount:
		var nrow = []
		var row: Dictionary = rows[i]
		var center = Vector3(float(row.get("cx", 0.0)), grid[i][0].y, float(row.get("cz", 0.0)))
		for j in n_seg + 1:
			var jp = ((j + 1) % n_seg) if closed_loop else mini(j + 1, n_seg)
			var jm = ((j - 1 + n_seg) % n_seg) if closed_loop else maxi(j - 1, 0)
			var arc: Vector3 = grid[i][jp] - grid[i][jm]
			var up: Vector3 = grid[mini(i + 1, rcount - 1)][j % n_seg] - grid[maxi(i - 1, 0)][j % n_seg]
			var nn = arc.cross(up)
			var radial = Vector3(grid[i][j].x - center.x, 0.0, grid[i][j].z - center.z)
			if nn.length_squared() < 0.000001:
				nn = radial if radial.length_squared() > 0.001 else Vector3.UP
			nn = nn.normalized()
			if radial.length_squared() > 0.01 and nn.dot(radial) < 0.0:
				nn = -nn
			nrow.append(nn)
		ngrid.append(nrow)
	for i in range(1, rcount):
		for j in range(1, n_seg + 1):
			var p_a: Vector3 = grid[i - 1][j - 1]
			var p_b: Vector3 = grid[i][j - 1]
			var p_c: Vector3 = grid[i - 1][j]
			var p_d: Vector3 = grid[i][j]
			if holes.size() > 0:
				var mid = (p_a + p_b + p_c + p_d) * 0.25
				if mid.z < 0.0:
					var in_hole = false
					for h in holes:
						var hx = (mid.x - float(h["x"])) / float(h["rx"])
						var hy = (mid.y - float(h["y"])) / float(h["ry"])
						if hx * hx + hy * hy < 0.85:
							in_hole = true
							break
					if in_hole:
						continue
			var ua0 = float(j - 1) / n_seg
			var ua1 = float(j) / n_seg
			var rv0 = float(i - 1) / float(rcount - 1)
			var rv1 = float(i) / float(rcount - 1)
			g.tri(p_a, p_b, p_d, ngrid[i - 1][j - 1], ngrid[i][j - 1], ngrid[i][j],
				Vector2(ua0, rv0), Vector2(ua0, rv1), Vector2(ua1, rv1))
			g.tri(p_a, p_d, p_c, ngrid[i - 1][j - 1], ngrid[i][j], ngrid[i - 1][j],
				Vector2(ua0, rv0), Vector2(ua1, rv1), Vector2(ua1, rv0))
	return g


static func _loft(rows: Array, n_seg = 72, holes: Array = []) -> Geo:
	var fn = func(row: Dictionary, a: float) -> Vector3:
		var rx = float(row["rx"])
		var rz = float(row["rz"])
		var sa = sin(a)
		var ca = cos(a)
		if row.has("square"):
			var e = 2.0 / float(row["square"])
			sa = signf(sa) * pow(absf(sa), e)
			ca = signf(ca) * pow(absf(ca), e)
		var rad_add = 0.0
		if row.has("fold"):
			rad_add += float(row["fold"]) * cos(float(row.get("fold_n", 16)) * a + float(row.get("fold_phase", 0.0)))
		if row.has("rib"):
			rad_add += float(row["rib"]) * cos(float(row.get("rib_n", 32)) * a)
		return Vector3((rx + rad_add) * sa + float(row.get("cx", 0.0)), float(row["y"]), (rz + rad_add) * ca + float(row.get("cz", 0.0)))
	return _loft_fn(rows, n_seg, fn, holes)


# 基于 ShellSurf 的环片放样；row 支持 add 偏移与 arch 裆部拱起幅度（高斯集中于前后中线，不产生行交叉）。
static func _loft_shell(surf: ShellSurf, rows: Array, n_seg = 96, holes: Array = [], y_mod: Callable = Callable()) -> Geo:
	var fn = func(row: Dictionary, a: float) -> Vector3:
		var yy = float(row["y"])
		if y_mod.is_valid():
			yy = float(y_mod.call(yy, a))
		if row.has("arch"):
			var s = sin(a) / 0.17
			yy += float(row["arch"]) * exp(-s * s)
		return surf.pt(yy, a, float(row.get("add", 0.0)))
	return _loft_fn(rows, n_seg, fn, holes)


# 背面椭圆尾孔滚边（与裁剪椭圆对齐覆盖切边）。
static func _tail_rim(surf: ShellSurf, hx: float, hy: float, hrx: float, hry: float, tube_r = 2.6, n = 48) -> Geo:
	var pts = PackedVector3Array()
	var nrms = PackedVector3Array()
	for i in n:
		var t = TAU * float(i) / float(n)
		var lx = hx + hrx * cos(t)
		var yy = hy + hry * sin(t)
		# 背面 z<0，迭代逼近 x=lx 的环面角度 a
		var r_est = maxf(20.0, surf.base_r(yy, PI))
		var a = PI - asin(clampf(lx / r_est, -0.92, 0.92))
		for k in 2:
			var p0 = surf.pt(yy, a, 0.0)
			var r0 = Vector2(p0.x, p0.z).length()
			if r0 > 1.0:
				a = PI - asin(clampf(lx / r0, -0.92, 0.92))
		pts.append(surf.pt(yy, a, tube_r * 0.35))
		nrms.append(surf.nrm(yy, a))
	return _sweep(pts, nrms, tube_r, tube_r * 0.85, 2.0, true, 2, 8)


# 贴片圆角凸面片
static func _patch(surf: ShellSurf, a0: float, y0: float, w: float, h: float, r: float, lift: float, depth: float) -> Geo:
	var pm = PatchMap.new(surf, a0, y0, lift)
	return _curved_slab(_rr_poly(w, h, r, 4), depth, Callable(pm, "pt"), Callable(pm, "nrm"), 2.4)


# 求环面上使表面点 x 坐标等于 x_target 的角度 a（a_start 给初值侧向，front 指定前半/后半圈）
static func _angle_for_x(surf: ShellSurf, y: float, x_target: float, front = true, lift = 0.0) -> float:
	var a = (clampf(x_target / 55.0, -0.85, 0.85)) if front else (PI - clampf(x_target / 55.0, -0.85, 0.85))
	for k in 5:
		var p = surf.pt(y, a, lift)
		var dxda = (surf.pt(y, a + 0.01, lift).x - p.x) / 0.01
		if absf(dxda) < 1.0:
			break
		a -= (p.x - x_target) / dxda
	return a


# 从头顶/耳侧投影挂载件（雪花夹、绒球夹），返回挂载 Node3D 与局部外法线框架。
static func _ear_mount(d: Dresser, hf: SurfaceField, target_local: Vector3, shoot_dir: Vector3, margin_in = 1.5) -> Node3D:
	var res = hf.cast_from(target_local, shoot_dir)
	var pos: Vector3 = res["pos"]
	var n: Vector3 = res["n"]
	if not res["ok"]:
		n = Vector3(target_local.x * 0.4, 0.25, 1.0).normalized()
	var basis = _frame_basis(n, Vector3.UP)
	var node = Node3D.new()
	node.position = pos - n * margin_in
	node.basis = basis
	d.cloth.add_child(node)
	return node


# ---------------------------------------------------------------------------
# 入口
# ---------------------------------------------------------------------------

static func dress(w, actor: Node3D, slot: int, joint: Node3D) -> void:
	if not SLOTS.has(actor.hero) or not (slot in SLOTS[actor.hero]):
		w.cloth = null
		return
	var root_cloth = Node3D.new()
	root_cloth.name = w.PLACE[slot]
	joint.add_child(root_cloth)
	w.cloth = root_cloth
	var d = Dresser.new(w, actor, root_cloth)
	match actor.hero:
		"Nobi":
			_nobi(d, slot, joint)
		"Bobo":
			_bobo(d, slot, joint)
		"Bibi":
			_bibi(d, slot, joint)
		"Banban":
			_banban(d, slot, joint)
		"Yesbi":
			_yesbi(d, slot, joint)
	d.finish()
	w.cloth = root_cloth


# 毛线帽共用模板（Nobi 奶油驼色 / Bobo 藏蓝浅蓝），建在 w.cloth（挂在 head 下）空间。
static func _beanie(d: Dresser, hf: SurfaceField, side: int, cfg: Dictionary) -> void:
	# 在局部帽座空间建模，再变换到 head 局部并用 hf 推出耳廓皮肤，避免任何埋入。
	var mount_pos = Vector3(float(cfg["px"]), float(cfg["py"]), float(cfg.get("pz", -2.0)))
	var rz_abs = float(cfg.get("rz", 0.18))
	var mount_rot = Vector3(float(cfg.get("rx", -0.06)), 0.0, rz_abs if side < 0 else -rz_abs)
	var xf = Transform3D(Basis.from_euler(mount_rot), mount_pos)
	var fix = func(ph: Vector3) -> Vector3:
		return hf.push_outside(ph, 0.9)

	var rx_c = float(cfg.get("rx_cuff", 40.0))
	var rz_c = float(cfg.get("rz_cuff", 49.0))
	# 罗纹翻边帽口（细罗纹几何 + weave 5 细针纹）
	var cuff_rows = [
		{"y": -11.5, "rx": rx_c - 3.5, "rz": rz_c - 3.5},
		{"y": -10.5, "rx": rx_c - 0.5, "rz": rz_c - 0.5, "rib": 0.35},
		{"y": -6.0, "rx": rx_c + 0.8, "rz": rz_c + 0.8, "rib": 0.45},
		{"y": -1.5, "rx": rx_c + 0.5, "rz": rz_c + 0.5, "rib": 0.45},
		{"y": 0.5, "rx": rx_c - 1.0, "rz": rz_c - 1.0},
		{"y": 1.2, "rx": rx_c - 4.0, "rz": rz_c - 4.0},
	]
	# _loft 的 rib 叠加在 row 字典上
	var cuff_fn = func(row: Dictionary, a: float) -> Vector3:
		var rb = float(row.get("rib", 0.0)) * cos(36.0 * a)
		return Vector3((float(row["rx"]) + rb) * sin(a), float(row["y"]), (float(row["rz"]) + rb) * cos(a))
	d.emit(_loft_fn(cuff_rows, 108, cuff_fn), cfg["cuff"], 0.75, 5, cfg["cuff"], null, xf, fix)

	# 帽顶圆顶
	var dome_rows = [
		{"y": -1.0, "rx": rx_c - 0.5, "rz": rz_c - 0.5},
		{"y": 5.0, "rx": rx_c + 0.2, "rz": rz_c + 0.2},
		{"y": 12.0, "rx": rx_c - 2.5, "rz": rz_c - 2.5},
		{"y": 19.0, "rx": rx_c - 6.5, "rz": rz_c - 6.5},
		{"y": 25.5, "rx": rx_c - 12.5, "rz": rz_c - 12.5},
		{"y": 30.0, "rx": rx_c - 19.0, "rz": rz_c - 19.0},
		{"y": 32.5, "rx": rx_c - 25.0, "rz": rz_c - 25.0},
		{"y": 33.5, "rx": 3.5, "rz": 3.5},
	]
	d.emit(_loft(dome_rows, 84), cfg["dome"], 0.65, 0, CREAM, null, xf, fix)

	# 帽顶毛球（圆球贴坐帽冠）
	var pom_pos = Vector3(0.0, 40.5, 0.0)
	var pr = float(cfg.get("pom_r", 10.8))
	d.emit(_ellipsoid(Vector3.ONE * pr, 0.0, 9, 28, 18), cfg["pom"], 0.7, 0, CREAM, null,
		xf * Transform3D(Basis.IDENTITY, pom_pos), fix)

	# 帽顶菱格带：10 枚小菱形贴附帽面（正面恰好 5 枚）
	var poly = _diamond_poly(float(cfg.get("dia_w", 8.6)), float(cfg.get("dia_h", 11.0)))
	var dia_wrap = Geo.new()
	for k in 10:
		var a = TAU * float(k) / 10.0
		var y0 = 10.5
		var rr_x = rx_c - 2.4
		var rr_z = rz_c - 2.4
		var normal = Vector3(sin(a), 0.18, cos(a)).normalized()
		var basis = _frame_basis(normal, Vector3.UP)
		var center = Vector3(rr_x * sin(a), y0, rr_z * cos(a))
		var dg = _extrude(poly, 2.8)
		dia_wrap.append_geo(dg, Transform3D(basis, center + normal * 2.4))
	d.emit(dia_wrap, cfg["diamond"], 0.0, 0, CREAM, null, xf, fix)


# 通用围巾垂尾（圆角平尾片 + 横向色条 + 短针织流苏），挂在 Scarf/Drop 下随 follow 轻摆。
static func _scarf_tail(d: Dresser, surf: ShellSurf, a_center: float, y_top: float, length: float, width: float,
		base_color: String, stripe_color: String, opts: Dictionary = {}) -> void:
	var drop = Node3D.new()
	drop.name = "Drop"
	var lift0 = float(opts.get("lift", 2.6))
	var splay = float(opts.get("splay", 0.05))
	var pivot = surf.pt(y_top, a_center, lift0 * 0.4)
	drop.position = pivot
	d.cloth.add_child(drop)
	var to_drop = Transform3D(Basis.IDENTITY, -pivot)

	var tm = TailMap.new(surf, a_center, y_top, length, lift0, splay)
	var tail_g = _curved_slab(_rr_poly(width, length, float(opts.get("corner_r", 2.6)), 4), 2.8,
		Callable(tm, "pt"), Callable(tm, "nrm"), 2.6)
	d.emit(tail_g, base_color, 0.7, 0, CREAM, drop, to_drop)

	# 尾片横条贴在前表面上方 0.45 处，不被尾片厚度掩埋
	var stripe_g = Geo.new()
	var stripe_n = int(opts.get("stripes", 4))
	for s in stripe_n:
		var t = float(s + 1) / float(stripe_n + 1)
		var yc = y_top - length * 0.5
		var yy = y_top - length * t
		var ly = yy - yc
		stripe_g.append_geo(_tail_stripe(tm, ly, width * 0.40))
	d.emit(stripe_g, stripe_color, 0.0, 0, CREAM, drop, to_drop)

	if bool(opts.get("fringe", true)):
		var fringe_g = Geo.new()
		var n_f = int(opts.get("fringe_n", 5))
		for f in n_f:
			var u = (float(f) / float(maxi(1, n_f - 1)) - 0.5) * 0.72
			# 流苏从尾端下缘伸出一小截短穗
			var p_top: Vector3 = tm.pt(u * width, -length * 0.5 + 0.8, -0.2)
			var p_bot: Vector3 = tm.pt(u * width, -length * 0.5 - 2.9, 0.4)
			var yy = y_top - length
			var aa = a_center + splay
			var nn = surf.nrm(yy, aa)
			var fpts = PackedVector3Array([p_top, (p_top + p_bot) * 0.5, p_bot])
			var fnrms = PackedVector3Array([nn, nn, nn])
			fringe_g.append_geo(_sweep(fpts, fnrms, 1.15, 0.95, 2.0, false, 2, 8, true))
		d.emit(fringe_g, stripe_color if bool(opts.get("fringe_accent", false)) else base_color, 0.0, 0, CREAM, drop, to_drop)


# 围巾尾横条：映射到 TailMap 前表面上方的窄圆角长条。
static func _tail_stripe(tm: TailMap, ly_center: float, half_w_x: float) -> Geo:
	var poly = _rr_poly(half_w_x * 2.0, 1.5, 0.65, 3)
	var map_pt = func(lx: float, ly: float, lz: float) -> Vector3:
		return tm.pt(lx, ly_center + ly, 0.45 + lz)
	var map_nrm = func(lx: float, ly: float) -> Vector3:
		return tm.nrm(lx, ly_center + ly)
	return _curved_slab(poly, 1.1, map_pt, map_nrm, 2.2)


# ---------------------------------------------------------------------------
# Nobi：草莓牛奶
# ---------------------------------------------------------------------------
static func _nobi(d: Dresser, slot: int, joint: Node3D) -> void:
	var pink = "f9a6c0"
	var pink_seam = "e882a4"
	var cream = "fff5e2"
	if slot == 1:
		var bf = d.field_of(joint, "body")
		var coat = ShellSurf.new()
		coat.field = bf
		# 两道绗缝：在 y=-4 与 y=-14 处收口，中间鼓成饱满枕条；领口在 y=12 以上内收进白领下
		coat.table = [
			[-22.0, 2.0], [-20.2, 4.8], [-19.2, 6.0], [-15.2, 5.6], [-14.3, 4.3], [-13.6, 5.2],
			[-9.0, 7.6], [-4.7, 5.3], [-4.0, 4.4], [-3.3, 5.3], [2.0, 7.8], [6.8, 6.2], [10.5, 5.0], [13.0, 2.2], [15.5, -3.5],
		]
		var holes = [{"x": 0.0, "y": -10.0, "rx": 14.5, "ry": 12.5}]
		var rows = [
			{"y": -21.8, "add": -0.6}, {"y": -20.4, "add": 0.2}, {"y": -19.4, "add": 0.2},
			{"y": -17.8, "add": 0.2}, {"y": -15.4, "add": 0.1}, {"y": -14.6, "add": 0.0}, {"y": -14.0, "add": 0.0}, {"y": -13.4, "add": 0.0},
			{"y": -11.2, "add": 0.3}, {"y": -9.0, "add": 0.4}, {"y": -6.8, "add": 0.3},
			{"y": -4.7, "add": 0.0}, {"y": -4.0, "add": 0.0}, {"y": -3.3, "add": 0.0},
			{"y": -0.8, "add": 0.3}, {"y": 2.0, "add": 0.4}, {"y": 4.4, "add": 0.2},
			{"y": 7.0, "add": 0.0}, {"y": 10.0, "add": -0.4}, {"y": 12.5, "add": -2.5}, {"y": 14.5, "add": -9.0},
		]
		# 两道绗缝位置让行表对准 y=-4 与 y=-14：在 y_mod 中给一道柔和笑弧
		var y_mod = func(y: float, a: float) -> float:
			return y - 0.9 * maxf(0.0, cos(a))
		d.emit(_loft_shell(coat, rows, 96, holes, y_mod), pink, 0.85, 0, CREAM)
		# 两道玫瑰色绗缝线（贴合凹缝，不带黑边）
		for sy in [-4.0, -14.0]:
			var pts = PackedVector3Array()
			var nrms = PackedVector3Array()
			for k in 81:
				var a = TAU * (float(k) / 80.0 - 0.5)
				var yy: float = y_mod.call(sy, a)
				pts.append(coat.pt(yy, a, -0.05))
				nrms.append(coat.nrm(yy, a))
			d.emit(_sweep(pts, nrms, 1.15, 0.7, 2.0, false, 2, 8, false), pink_seam, 0.0)
		# 后腰尾孔滚边（奶油粉白细滚边）
		d.emit(_tail_rim(coat, 0.0, -10.0, 14.2, 12.2, 2.1), "f7c4d4", 0.35)

		# 彼得潘奶油白领：两侧后领圈 + 两瓣独立圆润领片叠在后领圈外，V 口清晰无褶皱
		var band_rows = []
		for i in 5:
			var t = float(i) / 4.0
			band_rows.append({"y": t, "add": [1.0, 1.2, 1.2, 0.8, -4.5][i], "t": t})
		var band_fn = func(row: Dictionary, a: float) -> Vector3:
			var t: float = row["t"]
			# 后背与两侧底边约 y=11.5，领顶 y=15.2 位于下巴下缘内
			var yy = lerpf(11.2, 15.0, t)
			return coat.pt(yy, a, float(row["add"]))
		d.emit(_loft_fn(band_rows, 72, band_fn, [], 0.84, TAU - 0.84, false), cream, 0.65, 0, CREAM)
		# 左右两瓣领片：圆角椭圆领瓣向内微收形成小 V 缺口
		for side in [-1.0, 1.0]:
			var a0 = side * 0.48
			var pm_l = PatchMap.new(coat, a0, 12.3, 2.2)
			var base_poly = _rr_poly(45.0, 11.8, 5.6, 7)
			var lobe_poly = PackedVector2Array()
			for p in base_poly:
				# u_in 为正朝前中 V 口方向
				var u_in = -p.x * side
				var py = p.y
				py += -1.6 * exp(-pow((u_in + 3.0) / 11.0, 2.0))
				py += 1.9 * exp(-pow((u_in - 20.5) / 5.5, 2.0))
				lobe_poly.append(Vector2(p.x, py))
			var lg = _curved_slab(lobe_poly, 3.2, Callable(pm_l, "pt"), Callable(pm_l, "nrm"), 2.4)
			d.emit(lg, cream, 0.7, 0, CREAM)

		# 前襟白色拉链线与金色小拉片（白领 V 口下方至衣摆）
		var zip_g = Geo.new()
		var pm_zip = PatchMap.new(coat, 0.0, -5.6, 1.5)
		zip_g.append_geo(_box_patch(pm_zip, Vector2(0.0, 0.0), Vector2(0, 1), 11.8, 0.95, 1.4))
		d.emit(zip_g, "fffaf4", 0.0)
		var pull_pos = coat.pt(4.4, 0.0, 3.2)
		var pull_n = coat.nrm(3.2, 0.0)
		var pull_xf = Transform3D(_frame_basis(pull_n, Vector3.UP), pull_pos)
		d.emit(_ellipsoid(Vector3(2.5, 3.1, 1.6), 0.0, 9, 20, 12), GOLD, 0.0, 6, CREAM, null, pull_xf)
		d.emit(_ellipsoid(Vector3(1.5, 1.7, 1.2), 0.0, 9, 16, 10), "d99624", 0.0, 0, CREAM, null, Transform3D(_frame_basis(pull_n, Vector3.UP), pull_pos + Vector3(0, -2.8, 0)))

		# 草莓胸针：角色左胸 = 正面画面右侧（+X），位于白领下缘下方的衣胸处
		var a_berry = asin(27.0 / 64.0)
		var b_pos = coat.pt(-5.4, a_berry, 2.5)
		var b_n = coat.nrm(-4.8, a_berry)
		var b_basis = _frame_basis(b_n, Vector3.UP)
		var berry_base = Transform3D(b_basis, b_pos)
		# 草莓果身：上宽下圆的浆果轮廓
		var berry = Geo.new()
		var pos_b = func(lon: float, lat: float) -> Vector3:
			var taper = 1.0 - 0.24 * clampf(-sin(lat), 0.0, 1.0) + 0.06 * clampf(sin(lat), 0.0, 1.0)
			var rr = 6.6 * taper
			return Vector3(rr * cos(lat) * sin(lon), 7.4 * sin(lat), rr * 0.72 * cos(lat) * cos(lon))
		for i in 18:
			for j in 24:
				var lon0 = TAU * float(j) / 24.0
				var lon1 = TAU * float(j + 1) / 24.0
				var lat0 = PI * (float(i) / 18.0 - 0.5)
				var lat1 = PI * (float(i + 1) / 18.0 - 0.5)
				var p00: Vector3 = pos_b.call(lon0, lat0)
				var p10: Vector3 = pos_b.call(lon0, lat1)
				var p01: Vector3 = pos_b.call(lon1, lat0)
				var p11: Vector3 = pos_b.call(lon1, lat1)
				var n00: Vector3 = (Vector3(p00.x, p00.y * 0.85, p00.z * 1.2)).normalized()
				var n10: Vector3 = (Vector3(p10.x, p10.y * 0.85, p10.z * 1.2)).normalized()
				var n01: Vector3 = (Vector3(p01.x, p01.y * 0.85, p01.z * 1.2)).normalized()
				var n11: Vector3 = (Vector3(p11.x, p11.y * 0.85, p11.z * 1.2)).normalized()
				berry.tri(p00, p10, p11, n00, n10, n11)
				berry.tri(p00, p11, p01, n00, n11, n01)
		d.emit(berry, "e23a4e", 0.6, 0, CREAM, null, berry_base)
		# 奶油色小籽点
		var seeds = Geo.new()
		for row in 3:
			var lat = (-0.42 + 0.38 * float(row))
			for s in 5:
				var lon = (-1.15 + 0.575 * float(s)) + (0.22 if row % 2 == 1 else 0.0)
				var p: Vector3 = pos_b.call(lon, lat) * 1.02
				var sn = Vector3(sin(lon), sin(lat) * 0.6, cos(lon)).normalized()
				var sb = _frame_basis(sn, Vector3.UP)
				seeds.append_geo(_ellipsoid(Vector3(0.62, 0.95, 0.5), 0.0, 9, 10, 8), Transform3D(sb, p))
		d.emit(seeds, "ffe6ad", 0.0, 0, CREAM, null, berry_base)
		# 绿叶萼片：5 片小绿叶从果顶蒂部向外舒展
		var calyx = _disc_poly(4.6, 4.6, 20)
		var cal_geo = _extrude(calyx, 1.4)
		d.emit(cal_geo, "2b7346", 0.3, 0, CREAM, null, berry_base * Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3(0.0, 7.4, 0.0)))
		# 绿叶萼片：5 片小绿叶叶面朝前上方微倾，组成草莓顶部绿色小星萼
		var leaves = Geo.new()
		for k in 5:
			var la = TAU * float(k) / 5.0 - PI * 0.5 + 0.35
			var leaf_geo = _ellipsoid(Vector3(2.5, 3.9, 1.0), 0.0, 9, 14, 10)
			var blade_up = Vector3(0.0, 0.52, 0.85).normalized()
			var blade_dir = Vector3(sin(la) * 0.95, 0.55 + maxf(0.0, cos(la)) * 0.35, 0.05).normalized()
			var lb = _frame_basis(blade_up, blade_dir)
			var lx = Transform3D(lb, Vector3(sin(la) * 3.8, 7.9 + maxf(0.0, cos(la)) * 0.8, 1.6 + maxf(0.0, cos(la)) * 0.8))
			leaves.append_geo(leaf_geo, lx)
		d.emit(leaves, "358a52", 0.4, 0, CREAM, null, berry_base)

	elif slot == 2:
		# 奶油驼色毛线帽（画面左耳 -X）
		var hf = d.field_of(joint, "head")
		_beanie(d, hf, -1, {
			"px": -43.0, "py": 77.5, "pz": -2.0, "rz": 0.19, "rx": -0.06,
			"cuff": "eec197", "dome": "fff3dc", "diamond": "e3b48c", "pom": "f0bf95",
			"rx_cuff": 39.5, "rz_cuff": 48.5, "pom_r": 9.8, "dia_w": 7.8, "dia_h": 10.2,
		})

	elif slot == 4:
		# 奶油色小百褶裙（露出奶油裙边）
		var bf = d.field_of(joint, "body")
		var skirt = ShellSurf.new()
		skirt.field = bf
		skirt.pleat_amp = 1.9
		skirt.pleat_n = 18
		skirt.pleat_y_top = -15.0
		skirt.pleat_y_bot = -31.5
		skirt.table = [[-32.0, 10.2], [-26.0, 9.8], [-20.0, 8.2], [-15.0, 5.8]]
		var rows = [
			{"y": -32.2, "add": -0.5}, {"y": -31.2, "add": 0.2}, {"y": -29.5, "add": 0.2},
			{"y": -26.0, "add": 0.2}, {"y": -22.0, "add": 0.1}, {"y": -18.0, "add": 0.0}, {"y": -15.0, "add": -0.5},
		]
		d.emit(_loft_shell(skirt, rows, 126), "fff1d8", 0.8, 0, CREAM)
		# 裙褶谷阴影像牙棕细条：对准每个褶谷 cos(pleat_n*a)=-1 处，贴合褶皱外表面
		var bars = Geo.new()
		for k in 18:
			var a = (PI * (2.0 * float(k) + 1.0)) / 18.0 - PI
			# 褶谷半径最小处：提升少量 lift 仍高于褶谷面料
			var pm = PatchMap.new(skirt, a, -24.8, 0.85)
			bars.append_geo(_box_patch(pm, Vector2(0.0, 0.0), Vector2(0, 1), 3.7, 1.05, 0.9))
		d.emit(bars, "dfb899", 0.0)

	elif slot == 5:
		# 粉色毛绒球发夹（画面右耳 +X 前侧），带驼色发夹底条
		var hf = d.field_of(joint, "head")
		var mount = _ear_mount(d, hf, Vector3(55.0, 67.0, 20.0), Vector3(0.32, -0.18, -1.0), 1.0)
		# 发夹底条：从左下伸出的小驼色夹片
		var bar = _ellipsoid(Vector3(11.5, 3.1, 2.4), 0.0, 9, 20, 12)
		d.emit(bar, "e5b287", 0.55, 0, CREAM, mount, _place(Vector3(0.0, 0.0, 0.52), Vector3(-9.5, -5.8, 0.6)))
		# 毛绒粉球：扇形柔瓣绒球（scallop 让小球有绒球软瓣轮廓）
		d.emit(_ellipsoid(Vector3(13.6, 13.0, 10.6), 0.11, 11, 44, 24), "ffacc5", 0.7, 0, CREAM, mount, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 7.2)))


# ---------------------------------------------------------------------------
# Bobo：蓝莓牛角扣
# ---------------------------------------------------------------------------
static func _bobo(d: Dresser, slot: int, joint: Node3D) -> void:
	if slot == 1:
		var bf = d.field_of(joint, "body")
		var coat = ShellSurf.new()
		coat.field = bf
		coat.table = [[-21.0, 5.2], [-15.0, 6.6], [-6.0, 6.8], [4.0, 6.2], [14.0, 5.2], [19.0, 3.0]]
		var holes = [{"x": 0.0, "y": -10.0, "rx": 14.5, "ry": 12.5}]
		var rows = [
			{"y": -20.8, "add": -1.0}, {"y": -20.2, "add": 0.3}, {"y": -18.5, "add": 0.3}, {"y": -15.0, "add": 0.2},
			{"y": -10.0, "add": 0.2}, {"y": -4.0, "add": 0.2}, {"y": 3.0, "add": 0.1}, {"y": 9.0, "add": 0.0},
			{"y": 14.5, "add": -0.5}, {"y": 17.5, "add": -4.0},
		]
		var coat_blue = "7fa2c7"
		d.emit(_loft_shell(coat, rows, 96, holes), coat_blue, 0.85, 0, CREAM)
		# 蓝色衣身直接收口（露出下方素藏蓝短裤），下摆一道白色细车线
		d.emit(_tail_rim(coat, 0.0, -9.5, 14.2, 11.5, 2.0), coat_blue, 0.3)
		var stitch_hem = Geo.new()
		for k in 44:
			var a = TAU * float(k) / 44.0
			var pm = PatchMap.new(coat, a, -18.2, 0.55)
			stitch_hem.append_geo(_box_patch(pm, Vector2.ZERO, Vector2(1, 0), 1.05, 0.42, 0.5))
		d.emit(stitch_hem, "f4f7fb", 0.0)

		# 前襟中缝竖线（深蓝细条）
		var pm_mid = PatchMap.new(coat, 0.0, -6.5, 0.45)
		d.emit(_box_patch(pm_mid, Vector2.ZERO, Vector2(0, 1), 10.0, 0.65, 0.6), "5f81aa", 0.0)

		# 两枚牛角扣：深色横袢 + 奶油色木质牛角横扣，上下两枚
		for ty in [-1.6, -10.6]:
			var pm_loop = PatchMap.new(coat, 0.0, ty, 1.4)
			d.emit(_box_patch(pm_loop, Vector2(0.0, 0.0), Vector2(1, 0), 10.4, 2.2, 1.5), "2c405f", 0.0)
			for sx in [-1.0, 1.0]:
				d.emit(_ellipsoid(Vector3(2.4, 2.4, 1.7), 0.0, 9, 14, 10), "e8d3ae", 0.0, 0, CREAM, null,
					Transform3D(_frame_basis(coat.nrm(ty, sx * 0.12), Vector3.UP), coat.pt(ty, sx * 0.12, 2.1)))
			var tpos = coat.pt(ty, 0.0, 3.1)
			var tnrm = coat.nrm(ty, 0.0)
			d.emit(_ellipsoid(Vector3(8.4, 3.1, 2.8), 0.0, 9, 24, 14), "f7e3bf", 0.65, 0, CREAM, null, Transform3D(_frame_basis(tnrm, Vector3.UP), tpos))

		# 两个小贴袋（带袋盖暗线与白色车线），画面左右对称
		for side in [-1.0, 1.0]:
			var a_p = side * 0.58
			var p_patch = _patch(coat, a_p, -8.0, 19.0, 14.0, 2.2, 1.5, 2.6)
			d.emit(p_patch, "688fb8", 0.8, 0, CREAM)
			var pm_p = PatchMap.new(coat, a_p, -8.0, 2.05)
			d.emit(_box_patch(pm_p, Vector2(0.0, 4.3), Vector2(1, 0), 7.8, 1.9, 0.5), "5e85ae", 0.0)
			d.emit(_stitch_loop(pm_p, 19.0, 14.0, 2.0, 1.4, 1.9, 0.5), "eef5fc", 0.0)

	elif slot == 2:
		var hf = d.field_of(joint, "head")
		_beanie(d, hf, -1, {
			"px": -42.0, "py": 80.0, "pz": -2.0, "rz": 0.17, "rx": -0.05,
			"cuff": "a6cbe9", "dome": "243a5e", "diamond": "b5d8f4", "pom": "b2d3ef",
			"rx_cuff": 39.5, "rz_cuff": 48.5, "pom_r": 10.8, "dia_w": 8.4, "dia_h": 11.2,
		})

	elif slot == 3:
		# 姜黄格纹围巾 + 画面右侧（+X）垂尾与流苏
		var bf = d.field_of(joint, "body")
		# 围巾叠在上衣领口外：以体型外放 6.5~8 的净空保证盖住衣身上缘
		var scarf = ShellSurf.new()
		scarf.field = bf
		scarf.table = [[-2.0, 8.0], [2.0, 11.2], [7.0, 11.6], [12.0, 10.8], [16.5, 9.0], [20.0, 5.5]]
		scarf.pleat_amp = 0.35
		scarf.pleat_n = 28
		scarf.pleat_y_top = 18.0
		scarf.pleat_y_bot = -2.0
		var rows = [
			{"y": -1.5, "add": -1.5}, {"y": -0.5, "add": 0.2}, {"y": 2.0, "add": 0.3}, {"y": 6.0, "add": 0.4},
			{"y": 10.0, "add": 0.3}, {"y": 14.0, "add": 0.2}, {"y": 17.5, "add": -0.5}, {"y": 19.5, "add": -3.5},
		]
		d.emit(_loft_shell(scarf, rows, 96), "ffc332", 0.8, 0, CREAM)
		# 黄色格纹线：连续竖线 + 三道水平细线（深金黄格纹）
		var plaid = Geo.new()
		for k in 28:
			var a = TAU * float(k) / 28.0
			var pm = PatchMap.new(scarf, a, 7.5, 0.62)
			plaid.append_geo(_box_patch(pm, Vector2.ZERO, Vector2(0, 1), 5.6, 0.58, 0.5))
		for yy in [3.5, 8.0, 12.5]:
			var pts = PackedVector3Array()
			var nrms = PackedVector3Array()
			for k in 65:
				var a = TAU * (float(k) / 64.0 - 0.5)
				pts.append(scarf.pt(yy, a, 0.55))
				nrms.append(scarf.nrm(yy, a))
			plaid.append_geo(_sweep(pts, nrms, 0.62, 0.4, 4.0, false, 2, 6, false))
		d.emit(plaid, "df9418", 0.0)
		# 围巾尾落在 +X 前胸，垂在右侧口袋前
		_scarf_tail(d, scarf, 0.48, 10.5, 20.0, 18.0, "ffc332", "df9418", {"lift": 2.4, "splay": 0.03, "stripes": 4, "fringe": true, "fringe_n": 5})

	elif slot == 4:
		# 素藏蓝分腿短裤（取消残留金条）
		var bf = d.field_of(joint, "body")
		var pants = ShellSurf.new()
		pants.field = bf
		pants.table = [[-31.0, 5.5], [-24.0, 6.5], [-14.0, 6.0]]
		var navy = "283b5e"
		# 裤脚以高斯裆拱在前后中线抬起形成分腿口，行高单调不交叉；后腰略低给圆尾让位
		var y_waist = func(y: float, a: float) -> float:
			if y > -15.0:
				return y - 3.5 * maxf(0.0, -cos(a)) * smoothstep(-15.0, -12.0, y)
			return y
		var rows = [
			{"y": -31.4, "arch": 6.2, "add": -0.6},
			{"y": -30.6, "arch": 6.0, "add": 0.2},
			{"y": -28.6, "arch": 5.2, "add": 0.3},
			{"y": -23.2, "arch": 1.2, "add": 0.2},
			{"y": -18.5, "add": 0.1}, {"y": -14.0, "add": -0.5}, {"y": -12.5, "add": -2.5},
		]
		d.emit(_loft_shell(pants, rows, 108, [], y_waist), "2f4470", 0.85, 0, CREAM)
		# 裤脚细车线（素藏蓝浅蓝细线，无金条）
		var seam_g = Geo.new()
		for k in 36:
			var a = TAU * (float(k) + 0.5) / 36.0
			if absf(sin(a)) < 0.22:
				continue
			var yy = -31.4 + 6.2 * exp(-pow(sin(a) / 0.17, 2.0)) + 2.0
			var pm = PatchMap.new(pants, a, yy, 0.6)
			seam_g.append_geo(_box_patch(pm, Vector2.ZERO, Vector2(1, 0), 1.1, 0.4, 0.5))
		d.emit(seam_g, "8ea8cf", 0.0)


# ---------------------------------------------------------------------------
# Bibi：焦糖小熊
# ---------------------------------------------------------------------------
static func _bibi(d: Dresser, slot: int, joint: Node3D) -> void:
	# 共享卡其针织开衫表曲面参数，保证背带裙与开衫叠穿不互穿
	var card_table = [[-20.0, 3.6], [-14.0, 4.0], [0.0, 4.0], [12.0, 3.6], [19.0, 2.2]]

	if slot == 1:
		var bf = d.field_of(joint, "body")
		var card = ShellSurf.new()
		card.field = bf
		card.table = card_table
		var holes = [{"x": 0.0, "y": -11.0, "rx": 14.5, "ry": 12.0}]
		var rows = [
			{"y": -19.4, "add": -1.2}, {"y": -18.6, "add": 0.2}, {"y": -16.5, "add": 0.2}, {"y": -13.0, "add": 0.2},
			{"y": -6.0, "add": 0.2}, {"y": 2.0, "add": 0.2}, {"y": 9.0, "add": 0.0}, {"y": 14.5, "add": -0.4}, {"y": 18.0, "add": -4.0},
		]
		d.emit(_loft_shell(card, rows, 108, holes), "f7e6cb", 0.8, 0, CREAM)
		# 下摆罗纹针织边
		var rib_s = ShellSurf.new()
		rib_s.base_surf = card
		rib_s.table = [[-20.0, 0.2], [-14.5, 0.2]]
		d.emit(_loft_shell(rib_s, [{"y": -18.6, "add": 0.0}, {"y": -18.0, "add": 0.3}, {"y": -14.8, "add": 0.3}, {"y": -14.4, "add": -0.2}], 108, holes),
			"efd4b2", 0.45, 5, "efd4b2")

		# 麻花针织绞花柱：两股交错波浪线沿开衫表面绕圈（前片避开背带位置也可自然在背带下）
		var cables = Geo.new()
		var col_n = 22
		for c in col_n:
			var a_col = TAU * (float(c) / float(col_n) - 0.5) + PI
			for strand in 2:
				var ph = float(strand) * PI
				var pts = PackedVector3Array()
				var nrms = PackedVector3Array()
				for k in 15:
					var t = float(k) / 14.0
					var yy = lerpf(-13.6, 14.5, t)
					var aa = a_col + 0.024 * sin(t * 7.0 * PI + ph)
					var lift = 0.62 + 0.34 * sin(t * 7.0 * PI + ph)
					pts.append(card.pt(yy, aa, lift))
					nrms.append(card.nrm(yy, aa))
				cables.append_geo(_sweep(pts, nrms, 0.95, 0.65, 2.0, false, 3, 6, false))
		d.emit(cables, "e7c69e", 0.0)
		d.emit(_tail_rim(card, 0.0, -11.0, 14.2, 11.8, 1.9), "e6c59d", 0.3)

	elif slot == 2:
		# 焦糖贝雷帽戴在 -X 白耳上，+X 杏垂耳完全留空
		var hf = d.field_of(joint, "head")
		var mount_pos = Vector3(-45.0, 85.0, 2.0)
		var mount_rot = Vector3(-0.06, 0.0, 0.17)
		var xf = Transform3D(Basis.from_euler(mount_rot), mount_pos)
		var caramel = "c8763f"
		var fix_h = func(ph: Vector3) -> Vector3:
			return hf.push_outside(ph, 0.9)
		var fix_band = func(ph: Vector3) -> Vector3:
			return hf.push_outside(ph, 0.35)
		# 帽圈罗纹底带（贴合白耳冠）
		var band_fn = func(row: Dictionary, a: float) -> Vector3:
			var rb = 0.3 * cos(32.0 * a)
			return Vector3((float(row["rx"]) + rb) * sin(a) - 1.5, float(row["y"]), (float(row["rz"]) + rb) * cos(a))
		var band_rows = [
			{"y": -4.0, "rx": 30.5, "rz": 31.5},
			{"y": -2.2, "rx": 35.0, "rz": 36.0},
			{"y": 1.5, "rx": 37.0, "rz": 38.0},
			{"y": 2.6, "rx": 32.5, "rz": 33.5},
		]
		d.emit(_loft_fn(band_rows, 96, band_fn), "9e5029", 0.6, 5, "9e5029", null, xf, fix_band)
		# 贝雷软圆帽身（略向外侧饱满垂坠）
		var beret_rows = [
			{"y": 0.0, "rx": 34.0, "rz": 35.0, "cx": -1.5},
			{"y": 2.5, "rx": 41.5, "rz": 42.0, "cx": -2.2},
			{"y": 6.5, "rx": 43.5, "rz": 44.0, "cx": -2.8},
			{"y": 11.0, "rx": 40.5, "rz": 41.0, "cx": -3.2},
			{"y": 14.2, "rx": 30.0, "rz": 30.5, "cx": -3.0},
			{"y": 15.8, "rx": 15.0, "rz": 15.0, "cx": -2.5},
			{"y": 16.3, "rx": 2.0, "rz": 2.0, "cx": -2.0},
		]
		d.emit(_loft(beret_rows, 84), caramel, 0.85, 0, CREAM, null, xf, fix_h)
		# 小帽蒂（向外侧微斜的小圆柄）
		var stem_base = Vector3(-6.0, 15.2, 0.5)
		var stem_dir = Vector3(-0.38, 1.0, 0.05).normalized()
		var s_pts = PackedVector3Array([stem_base, stem_base + stem_dir * 4.0, stem_base + stem_dir * 7.0])
		var s_nr = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
		d.emit(_sweep(s_pts, s_nr, 2.9, 2.9, 2.0, false, 3, 12, true), "a5582c", 0.5, 0, CREAM, null, xf, fix_h)

		# 贝雷前沿内侧奶油小翅膀结 + 金铃扣（精确放在贝雷帽身插值表面外，不被帽身吞没）
		var py_p = 3.6
		var rx_p = 34.0
		var rz_p = 35.0
		var cx_p = -1.5
		for bi in range(1, beret_rows.size()):
			var r0: Dictionary = beret_rows[bi - 1]
			var r1: Dictionary = beret_rows[bi]
			if py_p <= float(r1["y"]):
				var bt = (py_p - float(r0["y"])) / maxf(0.001, float(r1["y"]) - float(r0["y"]))
				rx_p = lerpf(float(r0["rx"]), float(r1["rx"]), bt)
				rz_p = lerpf(float(r0["rz"]), float(r1["rz"]), bt)
				cx_p = lerpf(float(r0.get("cx", 0.0)), float(r1.get("cx", 0.0)), bt)
				break
		var pa = 0.68
		var p_surf_local = Vector3(cx_p + rx_p * sin(pa), py_p, rz_p * cos(pa))
		var p_nrm_local = Vector3(sin(pa), 0.10, cos(pa)).normalized()
		var pin_local = p_surf_local + p_nrm_local * 1.1
		var pin_world = xf * pin_local
		var pin_normal = (Basis.from_euler(mount_rot) * p_nrm_local).normalized()
		var pin_node = Node3D.new()
		pin_node.position = pin_world
		pin_node.basis = _frame_basis(pin_normal, Vector3.UP)
		d.cloth.add_child(pin_node)
		# 两片奶白小翅膀
		for s in [-1.0, 1.0]:
			d.emit(_ellipsoid(Vector3(7.4, 4.6, 2.0), 0.0, 9, 18, 12), "fff8ec", 0.5, 0, CREAM, pin_node,
				_place(Vector3(0.0, 0.0, s * -0.38), Vector3(s * 5.6, 0.8, -0.1)))
		# 金铃心
		d.emit(_ellipsoid(Vector3(3.2, 3.2, 2.4), 0.0, 9, 18, 12), GOLD, 0.0, 6, CREAM, pin_node, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)))

	elif slot == 4:
		# 棕色灯芯绒背带裙：前胸袋熊头、背带金扣、后背交叉背带、褶皱裙摆与白车线
		var bf = d.field_of(joint, "body")
		var card = ShellSurf.new()
		card.field = bf
		card.table = card_table
		var brown = "bf6b38"
		var brown_deep = "a9582c"
		var tan = "f5bd8c"

		# 背带裙壳体：套在开衫下摆外（比开衫外放更多，保证叠穿在外）
		var skirt = ShellSurf.new()
		skirt.base_surf = card
		skirt.table = [[-30.0, 6.2], [-24.0, 5.6], [-17.0, 4.6], [-10.0, 3.4]]
		skirt.pleat_amp = 1.5
		skirt.pleat_n = 20
		skirt.pleat_y_top = -19.0
		skirt.pleat_y_bot = -28.5
		var skirt_holes = [{"x": 0.0, "y": -11.5, "rx": 14.0, "ry": 10.5}]
		var sk_rows = [
			{"y": -28.8, "add": -0.8}, {"y": -28.0, "add": 0.2}, {"y": -25.0, "add": 0.2},
			{"y": -21.0, "add": 0.1}, {"y": -17.5, "add": 0.0}, {"y": -13.0, "add": 0.0}, {"y": -9.5, "add": -0.6},
		]
		d.emit(_loft_shell(skirt, sk_rows, 120, skirt_holes), brown, 0.85, 5, brown)

		# 前襟背带裙胸片（下段压在裙腰外，上段避开麻花针脚）
		var bib_surf = ShellSurf.new()
		bib_surf.base_surf = card
		bib_surf.table = [[-22.0, 5.8], [-14.0, 5.2], [0.0, 2.6], [20.0, 2.6]]
		d.emit(_patch(bib_surf, 0.0, -8.5, 55.0, 21.5, 3.0, 0.0, 2.6), brown, 0.8, 5, brown)
		# 熊头小口袋（胸片下半部略凸出的圆角口袋片）
		var pocket_surf = ShellSurf.new()
		pocket_surf.base_surf = bib_surf
		pocket_surf.table = [[-20.0, 1.8], [20.0, 1.8]]
		d.emit(_patch(pocket_surf, 0.0, -9.4, 41.0, 16.4, 2.4, 0.0, 1.8), "b46332", 0.7, 5, brown)
		# 口袋浅色细车线（贴合口袋表面）
		var pm_pk = PatchMap.new(pocket_surf, 0.0, -9.4, 0.5)
		d.emit(_stitch_loop(pm_pk, 41.0, 16.4, 1.9, 1.4, 1.8, 0.45), "f7e4c8", 0.0)

		# 裙摆白色车线与褶皱滚边、尾孔滚边
		var hem_stitch = Geo.new()
		for k in 40:
			var a = TAU * float(k) / 40.0
			var yy = -25.0
			var pm = PatchMap.new(skirt, a, yy, 0.8)
			hem_stitch.append_geo(_box_patch(pm, Vector2.ZERO, Vector2(1, 0), 1.1, 0.42, 0.5))
		d.emit(hem_stitch, "fff0d8", 0.0)
		d.emit(_tail_rim(skirt, 0.0, -11.5, 13.8, 10.3, 1.8), brown_deep, 0.3)

		# 两条前背带（从胸片上方两角到肩头），略向外斜；位于胸片前表面之上
		for s in [-1.0, 1.0]:
			var pts = PackedVector3Array()
			var nrms = PackedVector3Array()
			for k in 9:
				var t = float(k) / 8.0
				var yy = lerpf(0.8, 15.0, t)
				var xx = lerpf(24.5, 28.5, t) * s
				var aa = _angle_for_x(card, yy, xx, true, 4.4)
				pts.append(card.pt(yy, aa, 4.4))
				nrms.append(card.nrm(yy, aa))
			d.emit(_sweep(pts, nrms, 3.9, 1.1, 5.0, false, 3, 10, true), brown, 0.55, 5, brown)
			# 背带下端金色圆扣（钉在胸片上缘背带末端上）
			var bp_a = _angle_for_x(card, 0.7, 24.5 * s, true, 6.5)
			var b_pos = card.pt(0.7, bp_a, 6.5)
			var b_n = card.nrm(0.7, bp_a)
			d.emit(_ellipsoid(Vector3(3.3, 3.3, 1.9), 0.0, 9, 20, 12), GOLD, 0.0, 6, CREAM, null, Transform3D(_frame_basis(b_n, Vector3.UP), b_pos))

		# 后背交叉背带 X（避开尾孔，交叉点略高于尾球）
		for dir_s in [-1.0, 1.0]:
			var pts = PackedVector3Array()
			var nrms = PackedVector3Array()
			for k in 11:
				var t = float(k) / 10.0
				var yy = lerpf(15.0, -10.0, t)
				var xx = lerpf(-26.0 * dir_s, 24.0 * dir_s, t)
				var lift_s = 3.5 if dir_s < 0.0 else 4.9
				# 后背（z<0）求角度：a 在 PI 附近，sin(a) = x/r
				var a0 = PI - clampf(xx / 55.0, -0.85, 0.85)
				for it in 4:
					var p = card.pt(yy, a0, lift_s)
					var dxda = (card.pt(yy, a0 + 0.01, lift_s).x - p.x) / 0.01
					if absf(dxda) > 1.0:
						a0 -= (p.x - xx) / dxda
				pts.append(card.pt(yy, a0, lift_s))
				nrms.append(card.nrm(yy, a0))
			d.emit(_sweep(pts, nrms, 3.8, 1.15, 5.0, false, 3, 10, true), brown, 0.55, 5, brown)

		# 熊头小口袋上的小熊脸（贴合口袋外表面）
		var face_y = -9.4
		var bear_center = pocket_surf.pt(face_y, 0.0, 1.4)
		var bear_n = pocket_surf.nrm(face_y, 0.0)
		var bear_basis = _frame_basis(bear_n, Vector3.UP)
		# 两只圆耳朵
		for s in [-1.0, 1.0]:
			var ear_local = Vector3(s * 8.0, 7.4, -0.2)
			d.emit(_ellipsoid(Vector3(4.0, 4.0, 2.5), 0.0, 9, 20, 14), tan, 0.5, 0, CREAM, null, Transform3D(bear_basis, bear_center) * Transform3D(Basis.IDENTITY, ear_local))
		# 熊头圆饼
		d.emit(_ellipsoid(Vector3(10.8, 8.4, 3.9), 0.0, 9, 30, 20), tan, 0.65, 0, CREAM, null, Transform3D(bear_basis, bear_center))
		# 奶油嘴套
		d.emit(_ellipsoid(Vector3(5.0, 4.0, 2.3), 0.0, 9, 20, 14), "fff0d6", 0.35, 0, CREAM, null,
			Transform3D(bear_basis, bear_center) * Transform3D(Basis.IDENTITY, Vector3(0.0, -2.6, 2.8)))
		# 眼睛与鼻子
		for s in [-1.0, 1.0]:
			d.emit(_ellipsoid(Vector3(1.4, 1.6, 1.2), 0.0, 9, 12, 10), "2f1b14", 0.0, 0, CREAM, null,
				Transform3D(bear_basis, bear_center) * Transform3D(Basis.IDENTITY, Vector3(s * 4.6, 1.5, 3.7)))
		d.emit(_ellipsoid(Vector3(1.8, 1.35, 1.1), 0.0, 9, 12, 10), "2f1b14", 0.0, 0, CREAM, null,
			Transform3D(bear_basis, bear_center) * Transform3D(Basis.IDENTITY, Vector3(0.0, -1.8, 4.8)))
		d.emit(_ellipsoid(Vector3(0.5, 1.2, 0.6), 0.0, 9, 10, 8), "3d261b", 0.0, 0, CREAM, null,
			Transform3D(bear_basis, bear_center) * Transform3D(Basis.IDENTITY, Vector3(0.0, -3.1, 4.9)))


# ---------------------------------------------------------------------------
# Banban：丁香绗缝
# ---------------------------------------------------------------------------
static func _banban(d: Dresser, slot: int, joint: Node3D) -> void:
	if slot == 1:
		var bf = d.field_of(joint, "body")
		var coat = ShellSurf.new()
		coat.field = bf
		coat.table = [[-20.0, 5.0], [-16.0, 6.4], [-6.0, 6.8], [6.0, 6.2], [13.0, 5.4], [18.0, 3.5]]
		# 后腰尾孔略向 +X 偏并收窄，猫尾自然穿出（后视向画面左弯）
		var holes = [{"x": 22.0, "y": -10.0, "rx": 13.5, "ry": 10.5}]
		var rows = [
			{"y": -20.0, "add": -1.0}, {"y": -19.4, "add": 0.3}, {"y": -17.8, "add": 0.3}, {"y": -14.0, "add": 0.2},
			{"y": -7.5, "add": 0.2}, {"y": -1.0, "add": 0.2}, {"y": 6.0, "add": 0.1}, {"y": 11.5, "add": -0.2},
			{"y": 14.5, "add": -0.8}, {"y": 16.5, "add": -3.5},
		]
		d.emit(_loft_shell(coat, rows, 108, holes), "c09fe4", 0.85, 0, CREAM)
		# 下摆浅紫滚边
		var hem_s = ShellSurf.new()
		hem_s.base_surf = coat
		hem_s.table = [[-20.5, 0.2], [-16.5, 0.2]]
		d.emit(_loft_shell(hem_s, [{"y": -19.6, "add": 0.0}, {"y": -19.0, "add": 0.2}, {"y": -17.0, "add": 0.2}], 108, holes), "ad8ad8", 0.45)
		d.emit(_tail_rim(coat, 22.0, -10.0, 13.2, 10.2, 1.8), "ad8ad8", 0.3)

		# 菱格绗缝纹：两组对角交叉细绗缝条贴合整件棉衣（正背环绕）
		var quilt = Geo.new()
		var y0 = -16.5
		var y1 = 12.0
		var period_u = 0.072  # 周向菱形间距比例（约 14 单位弧宽）
		var period_y = 13.0
		var m_span = 16
		for dir_s in [-1.0, 1.0]:
			for m in range(-m_span, m_span + 1):
				var u_base = float(m) * period_u
				# 求 u 在 y0..y1 内与 [0, 1] 相交的 y 区间
				var ya = y0
				var yb = y1
				var ua = u_base + dir_s * 0.0
				var ub = u_base + dir_s * ((y1 - y0) / period_y) * period_u
				var umin = minf(ua, ub)
				var umax = maxf(ua, ub)
				if umax < -0.05 or umin > 1.05:
					continue
				# 裁剪到 u ∈ [-0.03, 1.03] 段
				var t_a = 0.0
				var t_b = 1.0
				if absf(ub - ua) > 0.00001:
					var t0 = (0.0 - ua) / (ub - ua)
					var t1 = (1.0 - ua) / (ub - ua)
					t_a = clampf(minf(t0, t1), 0.0, 1.0)
					t_b = clampf(maxf(t0, t1), 0.0, 1.0)
				if t_b - t_a < 0.04:
					continue
				var ya_c = lerpf(y0, y1, t_a)
				var yb_c = lerpf(y0, y1, t_b)
				var steps = maxi(4, ceili(absf(yb_c - ya_c) / 2.2))
				var pts = PackedVector3Array()
				var nrms = PackedVector3Array()
				for s in steps + 1:
					var yy = lerpf(ya_c, yb_c, float(s) / float(steps))
					var uu = u_base + dir_s * ((yy - y0) / period_y) * period_u
					var aa = TAU * (uu - 0.5)
					pts.append(coat.pt(yy, aa, 0.2))
					nrms.append(coat.nrm(yy, aa))
				quilt.append_geo(_sweep(pts, nrms, 0.72, 0.45, 4.0, false, 2, 6, false))
		d.emit(quilt, "9c75c6", 0.0)

		# 两粒奶油小圆扣
		for by in [-2.6, -10.6]:
			var a_b = 0.03
			var bp = coat.pt(by, a_b, 1.3)
			var bn = coat.nrm(by, a_b)
			d.emit(_ellipsoid(Vector3(3.0, 3.0, 1.8), 0.0, 9, 20, 12), "fff2d8", 0.45, 0, CREAM, null, Transform3D(_frame_basis(bn, Vector3.UP), bp))

	elif slot == 3:
		# 浅紫条纹针织围巾 + 正面右侧（+X）垂尾
		var bf = d.field_of(joint, "body")
		var scarf = ShellSurf.new()
		scarf.field = bf
		scarf.table = [[-1.5, 8.2], [2.0, 11.4], [7.0, 11.8], [12.0, 10.8], [16.5, 9.0], [20.0, 5.5]]
		var rows = [
			{"y": -1.0, "add": -1.5}, {"y": 0.0, "add": 0.2}, {"y": 3.0, "add": 0.3}, {"y": 7.0, "add": 0.4},
			{"y": 11.0, "add": 0.2}, {"y": 14.5, "add": -0.4}, {"y": 18.0, "add": -4.5},
		]
		d.emit(_loft_shell(scarf, rows, 96), "ecd3fa", 0.8, 0, CREAM)
		# 竖向浅紫罗纹短条（参考围巾上的紫色竖纹）
		var bars = Geo.new()
		for k in 34:
			var a = TAU * float(k) / 34.0
			var pm = PatchMap.new(scarf, a, 7.8, 0.5)
			bars.append_geo(_box_patch(pm, Vector2.ZERO, Vector2(0, 1), 4.2, 0.75, 0.5))
		d.emit(bars, "c29ee6", 0.0)
		_scarf_tail(d, scarf, 0.50, 10.5, 19.0, 18.0, "ecd3fa", "c29ee6", {"lift": 2.8, "splay": 0.04, "stripes": 4, "fringe": true, "fringe_n": 5})

	elif slot == 4:
		# 深紫分腿短裤 + 奶油侧竖条 + 白色裤脚车线
		var bf = d.field_of(joint, "body")
		var pants = ShellSurf.new()
		pants.field = bf
		pants.table = [[-31.0, 5.2], [-24.0, 6.2], [-14.0, 5.8]]
		var purple = "7c5a8e"
		var y_waist = func(y: float, a: float) -> float:
			if y > -14.0:
				return y - 2.5 * maxf(0.0, -cos(a)) * smoothstep(-14.0, -11.5, y)
			return y
		var rows = [
			{"y": -31.2, "arch": 6.0, "add": -0.6},
			{"y": -30.4, "arch": 5.8, "add": 0.2},
			{"y": -28.4, "arch": 4.8, "add": 0.3},
			{"y": -23.0, "arch": 1.2, "add": 0.2},
			{"y": -18.5, "add": 0.2}, {"y": -14.0, "add": 0.1}, {"y": -12.5, "add": -2.5},
		]
		d.emit(_loft_shell(pants, rows, 108, [], y_waist), purple, 0.85, 5, purple)
		# 外侧奶油竖条（正面左右靠近外侧缝，背面也各露一小段）
		for sx in [-1.0, 1.0]:
			for aa in [sx * 0.92, sx * 2.22]:
				var pts = PackedVector3Array()
				var nrms = PackedVector3Array()
				for k in 6:
					var yy = lerpf(-19.5, -28.5, float(k) / 5.0)
					var a2: float = aa
					pts.append(pants.pt(yy, a2, 0.85))
					nrms.append(pants.nrm(yy, a2))
				d.emit(_sweep(pts, nrms, 1.7, 0.6, 4.0, false, 2, 8, false), "f7f0ff", 0.0)
		# 裤脚白车线短划（避开前中裆拱，贴合裤脚边上方）
		var st = Geo.new()
		for k in 40:
			var a = TAU * (float(k) + 0.5) / 40.0
			if absf(sin(a)) < 0.24:
				continue
			var yy = -31.2 + 6.0 * exp(-pow(sin(a) / 0.17, 2.0)) + 2.2
			var pm = PatchMap.new(pants, a, yy, 0.65)
			st.append_geo(_box_patch(pm, Vector2.ZERO, Vector2(1, 0), 1.1, 0.42, 0.5))
		d.emit(st, "f6eeff", 0.0)

	elif slot == 2 or slot == 5:
		# 两枚尖耳前面的丁香底雪花夹：slot 2 在 -X，slot 5 在 +X
		var side = -1.0 if slot == 2 else 1.0
		var hf = d.field_of(joint, "head")
		var mount = _ear_mount(d, hf, Vector3(side * 49.0, 56.0, 20.0), Vector3(side * 0.28, -0.20, -1.0), 1.2)
		# 丁香圆底夹片（前面 z=0.4，嵌入耳毛内）
		var disc = _extrude(_disc_poly(14.0, 14.0, 44), 3.4)
		d.emit(disc, "a57ed0", 0.65, 0, CREAM, mount, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.4)))
		# 奶白六出雪花（主枝 + 侧枝），放在底片前表面
		var snow = Geo.new()
		for k in 6:
			var ang = PI * 0.5 + TAU * float(k) / 6.0
			var dir2 = Vector2(cos(ang), sin(ang))
			var arm_poly = _rr_poly(9.6, 3.2, 1.35, 3)
			var arm_xf = Transform3D(Basis(Vector3(0, 0, 1), ang), Vector3(dir2.x * 6.2, dir2.y * 6.2, 0.95))
			snow.append_geo(_extrude(arm_poly, 1.7), arm_xf)
			for bs in [-1.0, 1.0]:
				var b_ang = ang + bs * 0.62
				var bdir = Vector2(cos(b_ang), sin(b_ang))
				var bpoly = _rr_poly(4.6, 2.0, 0.9, 3)
				var bxf = Transform3D(Basis(Vector3(0, 0, 1), b_ang), Vector3(dir2.x * 7.2 + bdir.x * 2.0, dir2.y * 7.2 + bdir.y * 2.0, 0.95))
				snow.append_geo(_extrude(bpoly, 1.7), bxf)
		d.emit(snow, "fff8ef", 0.0, 0, CREAM, mount)
		# 中心金色小圆点
		d.emit(_ellipsoid(Vector3(2.1, 2.1, 1.3), 0.0, 9, 16, 10), GOLD, 0.0, 6, CREAM, mount, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.3)))


# ---------------------------------------------------------------------------
# Yesbi：鼠尾草背心（挂 root_joint，豆手脚与叶全部保留）
# ---------------------------------------------------------------------------
static func _yesbi(d: Dresser, slot: int, joint: Node3D) -> void:
	if slot == 1:
		# 鼠尾草绿薄棉背心：y_root -85..-48（围巾下缘约 -50 盖住背心领口）
		var rf = d.field_of(joint, "root")
		var vest = ShellSurf.new()
		vest.field = rf
		vest.table = [[-86.0, 4.2], [-80.0, 5.0], [-70.0, 5.4], [-58.0, 5.2], [-48.0, 4.2]]
		var rows = [
			{"y": -85.8, "add": -1.0}, {"y": -85.0, "add": 0.2}, {"y": -82.5, "add": 0.3}, {"y": -76.0, "add": 0.2},
			{"y": -68.0, "add": 0.2}, {"y": -60.0, "add": 0.2}, {"y": -53.0, "add": 0.0}, {"y": -49.0, "add": -1.5},
		]
		d.emit(_loft_shell(vest, rows, 108), "92b083", 0.85, 0, CREAM)
		# 背心下摆细罗纹收边
		var hem_s = ShellSurf.new()
		hem_s.base_surf = vest
		hem_s.table = [[-86.0, 0.2], [-81.0, 0.2]]
		d.emit(_loft_shell(hem_s, [{"y": -85.0, "add": 0.0}, {"y": -84.4, "add": 0.2}, {"y": -81.5, "add": 0.2}], 108), "85a676", 0.45, 5, "85a676")

		# 两个奶油方贴袋（方方正正微圆角、深色轮廓、内圈车线）与白色拉链
		for side in [-1.0, 1.0]:
			var a_p = side * 0.56
			d.emit(_patch(vest, a_p, -68.0, 24.5, 18.5, 2.0, 1.6, 2.6), "fff2d8", 0.8, 0, CREAM)
			var pm = PatchMap.new(vest, a_p, -68.0, 2.15)
			d.emit(_stitch_loop(pm, 24.5, 18.5, 2.4, 1.4, 1.8, 0.5), "cfa678", 0.0)
		# 白拉链前中竖条与顶端小拉头
		var pm_z = PatchMap.new(vest, 0.0, -67.2, 1.4)
		d.emit(_box_patch(pm_z, Vector2.ZERO, Vector2(0, 1), 16.6, 1.25, 1.5), "fdfcf6", 0.0)
		d.emit(_box_patch(PatchMap.new(vest, 0.0, -52.6, 1.9), Vector2.ZERO, Vector2(0, 1), 2.3, 1.9, 1.3), "f2eee4", 0.35)

	elif slot == 3:
		# 奶黄色针织围巾：y_root -50..-31，完整让开 y_root=-24 的豆手
		var rf = d.field_of(joint, "root")
		var scarf = ShellSurf.new()
		scarf.field = rf
		scarf.table = [[-53.0, 4.5], [-50.0, 7.2], [-45.0, 7.8], [-38.0, 7.6], [-33.0, 6.4], [-30.5, 3.5]]
		var rows = [
			{"y": -51.5, "add": -1.2}, {"y": -50.0, "add": 0.2}, {"y": -47.5, "add": 0.4}, {"y": -42.0, "add": 0.5},
			{"y": -36.5, "add": 0.3}, {"y": -33.0, "add": -0.2}, {"y": -31.2, "add": -3.5},
		]
		d.emit(_loft_shell(scarf, rows, 108), "ffe89e", 0.85, 0, CREAM)
		# 围巾折痕细横线与柔和针织纹
		var line_g = Geo.new()
		for yy in [-44.0]:
			var pts = PackedVector3Array()
			var nrms = PackedVector3Array()
			for k in 65:
				var a = TAU * (float(k) / 64.0 - 0.5)
				pts.append(scarf.pt(yy, a, 0.5))
				nrms.append(scarf.nrm(yy, a))
			line_g.append_geo(_sweep(pts, nrms, 0.6, 0.4, 4.0, false, 2, 6, false))
		d.emit(line_g, "ecc86f", 0.0)
		# 短尾落在正面画面右侧（+X），无长流苏
		_scarf_tail(d, scarf, 0.62, -39.5, 23.5, 17.0, "ffe89e", "ecc86f", {"lift": 2.8, "splay": 0.03, "stripes": 0, "fringe": false, "corner_r": 2.2})

	elif slot == 4:
		# 栗色短裤：沿胡萝卜下端收窄包住下尖，豆脚从下方露出
		var rf = d.field_of(joint, "root")
		var shorts = ShellSurf.new()
		shorts.field = rf
		shorts.table = [[-98.0, 3.8], [-92.0, 5.4], [-84.0, 6.2], [-78.0, 5.4]]
		# 裤脚下缘平滑圆顺，两侧包住豆脚上根但不吞掉豆脚
		var rows = [
			{"y": -95.8, "add": -0.5}, {"y": -95.2, "add": 0.2}, {"y": -92.0, "add": 0.2},
			{"y": -87.0, "add": 0.2}, {"y": -82.0, "add": 0.1}, {"y": -78.5, "add": -0.4}, {"y": -77.5, "add": -2.2},
		]
		d.emit(_loft_shell(shorts, rows, 96), "945b39", 0.85, 0, CREAM)
		# 栗色短裤前中小缝线
		var pm_c = PatchMap.new(shorts, 0.0, -90.0, 0.5)
		d.emit(_box_patch(pm_c, Vector2.ZERO, Vector2(0, 1), 4.5, 0.7, 0.5), "77462b", 0.0)
