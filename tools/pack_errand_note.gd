extends SceneTree
## 圣诞小屋餐桌边的铅笔小纸条：宽 .51m、高 .64m，原点在纸中心，正面朝 +Z、+Y 向上、+X 向右。
## 在仓库根目录用 Godot --headless --audio-driver Dummy --path game --script ../tools/pack_errand_note.gd 重建。
## 六层纸面按故事进度分别显示。
##   Base   米色横纹纸、底部折边与打孔，左上糖霜星星饼干、中间胡萝卜浓汤与俩小勾
##   Extra  y=-0.183 手写「再来一碗」，碗字下划两道
##   Checks 那行字下方两个歪歪的红绿小勾
##   Kitty  右上与星星相邻的 Banban 眼罩猫咪，嘴边挂着两根像胡须的面条
##   Bowl   末尾在浓汤旁边添的一只蓝边碗
##   Back   朝 -Z 背面：上方手写 25 日、大鼓图样，下方留大块空白
## 全部图案由程序逐像素画进 ImageTexture（铅笔纸纹颗粒、蜡笔质感、贝塞尔笔画），
## 不依赖运行时字体或外部资源，不用实时离屏渲染；每组仅 1 张曲面网格贴合纸面。

const PW := 0.51
const PH := 0.64
const TEX_W := 612
const TEX_H := 768
const FOLD_Y := -0.296
const HOLE_C := Vector2(0.0, 0.276)
const HOLE_R := 0.0115

const GRAPHITE := "57504b"
const GRAPHITE_SOFT := "7d746d"
const INK_CAT := "514947"

static var _tex: Dictionary = {}


class PencilCanvas extends RefCounted:
	var img: Image
	var w: int
	var h: int

	func _init(image: Image) -> void:
		img = image
		w = img.get_width()
		h = img.get_height()

	static func col(hex: String, a: float = 1.0) -> Color:
		var c := Color(hex)
		c.a = a
		return c

	static func hash01(x: int, y: int, s: int) -> float:
		var n: int = (x * 374761393 + y * 668265263 + s * 1442695041) & 0x7fffffff
		n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
		n = n ^ (n >> 16)
		return float(n & 1023) * (1.0 / 1023.0)

	func to_px(v: Vector2) -> Vector2:
		return Vector2((v.x / 0.51 + 0.5) * float(w), (0.5 - v.y / 0.64) * float(h))

	func xf(local_pts: Array, origin: Vector2, rot: float = 0.0) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in local_pts:
			var v: Vector2 = p
			out.append(origin + v.rotated(rot))
		return out

	func _mix(x: int, y: int, cr: float, cg: float, cb: float, a: float) -> void:
		if x < 0 or y < 0 or x >= w or y >= h or a <= 0.004:
			return
		if a >= 0.992:
			img.set_pixel(x, y, Color(cr, cg, cb, 1.0))
			return
		var d: Color = img.get_pixel(x, y)
		var ia: float = 1.0 - a
		var oa: float = a + d.a * ia
		if oa < 0.001:
			return
		var k: float = d.a * ia / oa
		var s: float = a / oa
		img.set_pixel(x, y, Color(cr * s + d.r * k, cg * s + d.g * k, cb * s + d.b * k, oa))

	# kind: 0 铅笔（纸纹凹凸吃铅不均）, 1 蜡笔（蜡质颗粒与飞白）, 2 柔和色块
	func dab(cx: float, cy: float, r: float, c: Color, alpha: float, kind: int, seed_v: int) -> void:
		var rr: float = maxf(0.75, r)
		var r2: float = (rr * 1.12) * (rr * 1.12)
		var x0: int = maxi(0, int(floor(cx - rr - 1.0)))
		var x1: int = mini(w - 1, int(ceil(cx + rr + 1.0)))
		var y0: int = maxi(0, int(floor(cy - rr - 1.0)))
		var y1: int = mini(h - 1, int(ceil(cy + rr + 1.0)))
		for y in range(y0, y1 + 1):
			var dy: float = float(y) - cy
			for x in range(x0, x1 + 1):
				var dx: float = float(x) - cx
				var d2: float = dx * dx + dy * dy
				if d2 > r2:
					continue
				var t: float = sqrt(d2) / (rr * 1.12)
				var soft: float = clampf((1.0 - t) * 3.4, 0.0, 1.0)
				if soft <= 0.0:
					continue
				var f: float = 1.0
				if kind == 0:
					var n: float = hash01(x, y, seed_v)
					var tooth: float = hash01(x >> 1, y >> 1, seed_v + 77)
					f = (0.66 + 0.34 * n) * (0.42 + 0.58 * tooth)
					if tooth < 0.15:
						f *= 0.18
				elif kind == 1:
					var n2: float = hash01(x, y, seed_v)
					var wax: float = hash01(x >> 1, y, seed_v + 31)
					f = (0.52 + 0.48 * n2) * (0.62 + 0.38 * wax)
					if n2 < 0.11:
						f *= 0.2
				else:
					f = 0.95 + 0.05 * hash01(x, y, seed_v)
				_mix(x, y, c.r, c.g, c.b, alpha * soft * f)

	# 折线手绘笔画：沿弧长细分，带轻微手抖与两端提笔压力变化。
	func stroke(pts: PackedVector2Array, width_m: float, hex: String, kind: int = 0, alpha: float = 1.0, taper: float = 0.2, wobble: float = 0.12, closed: bool = false) -> void:
		if pts.size() < 2:
			return
		var pp := PackedVector2Array()
		for p in pts:
			pp.append(to_px(p))
		if closed:
			pp.append(pp[0])
		var cum: PackedFloat32Array = PackedFloat32Array()
		cum.append(0.0)
		var total: float = 0.0
		for i in range(1, pp.size()):
			total += pp[i - 1].distance_to(pp[i])
			cum.append(total)
		if total < 0.5:
			return
		var c := col(hex)
		var base_r: float = width_m * 1000.0 # 2000px/m -> width_m*2000*0.5
		var step: float = maxf(1.0, base_r * 0.55)
		var samples: int = maxi(2, int(ceil(total / step)))
		var seg: int = 0
		var seed_v: int = int(absf(pts[0].x * 7919.0 + pts[0].y * 104729.0)) % 997 + 11
		for s in range(samples + 1):
			var u: float = float(s) / float(samples)
			var dist: float = u * total
			while seg < pp.size() - 2 and cum[seg + 1] < dist:
				seg += 1
			var seg_len: float = maxf(0.001, cum[seg + 1] - cum[seg])
			var lt: float = clampf((dist - cum[seg]) / seg_len, 0.0, 1.0)
			var a: Vector2 = pp[seg]
			var b: Vector2 = pp[seg + 1]
			var pos: Vector2 = a.lerp(b, lt)
			var dir: Vector2 = (b - a).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var wob: float = sin(u * 21.0 + float(seed_v)) * wobble * base_r * 0.35
			pos += perp * wob
			var press: float = 1.0 - taper * pow(absf(u * 2.0 - 1.0), 2.6)
			press *= 0.92 + 0.16 * hash01(s, seed_v, 5)
			dab(pos.x, pos.y, maxf(0.85, base_r * press), c, alpha, kind, seed_v + s / 3)

	# 扫描线多边形填充，带少量蜡笔颗粒。
	func fill_poly(pts: PackedVector2Array, hex: String, alpha: float = 1.0, grain: float = 0.05) -> void:
		var n: int = pts.size()
		if n < 3:
			return
		var pp := PackedVector2Array()
		var min_y: float = 1e20
		var max_y: float = -1e20
		for p in pts:
			var q: Vector2 = to_px(p)
			pp.append(q)
			min_y = minf(min_y, q.y)
			max_y = maxf(max_y, q.y)
		var y0: int = maxi(0, int(floor(min_y)))
		var y1: int = mini(h - 1, int(ceil(max_y)))
		var c := col(hex)
		for y in range(y0, y1 + 1):
			var yc: float = float(y) + 0.5
			var xs: Array = []
			for i in n:
				var a: Vector2 = pp[i]
				var b: Vector2 = pp[(i + 1) % n]
				if (a.y <= yc and b.y > yc) or (b.y <= yc and a.y > yc):
					var t: float = (yc - a.y) / (b.y - a.y)
					xs.append(a.x + (b.x - a.x) * t)
			xs.sort()
			var k: int = 0
			while k + 1 < xs.size():
				var xa: int = maxi(0, int(ceil(float(xs[k]) - 0.5)))
				var xb: int = mini(w - 1, int(floor(float(xs[k + 1]) - 0.5)))
				for x in range(xa, xb + 1):
					var g: float = 1.0 - grain + grain * 2.0 * hash01(x, y, 91)
					_mix(x, y, c.r, c.g, c.b, alpha * g)
				k += 2

	func ellipse_pts(center: Vector2, rx: float, ry: float, rot: float = 0.0, seg: int = 48, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
		var out := PackedVector2Array()
		var count: int = maxi(4, seg)
		for i in range(count + 1):
			var a: float = lerpf(a0, a1, float(i) / float(count))
			out.append(center + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
		if absf(a1 - a0 - TAU) < 0.001:
			out.remove_at(out.size() - 1)
		return out

	func fill_ellipse(center: Vector2, rx: float, ry: float, hex: String, rot: float = 0.0, alpha: float = 1.0) -> void:
		fill_poly(ellipse_pts(center, rx, ry, rot, 44), hex, alpha, 0.04)

	func ring_ellipse(center: Vector2, rx: float, ry: float, width_m: float, hex: String, rot: float = 0.0, alpha: float = 0.95) -> void:
		stroke(ellipse_pts(center, rx, ry, rot, 48), width_m, hex, 0, alpha, 0.08, 0.08, true)

	func bez(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps: int = 18) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in range(steps + 1):
			var t: float = float(i) / float(steps)
			var u: float = 1.0 - t
			out.append(p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t))
		return out

	func star_pts(center: Vector2, r_out: float, r_in: float, rot: float = PI * 0.5, n: int = 5) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for k in range(n * 2):
			var a: float = rot + PI * float(k) / float(n)
			var r: float = r_out if k % 2 == 0 else r_in
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		return pts

	func sparkle(center: Vector2, r: float, hex: String) -> void:
		fill_poly(star_pts(center, r, r * 0.28, 0.0, 4), hex, 0.92, 0.03)

	func _hanzi(ch: String) -> Array:
		match ch:
			"再":
				return [
					[Vector2(-0.46, 0.42), Vector2(-0.1, 0.43), Vector2(0.45, 0.45)],
					[Vector2(-0.32, 0.24), Vector2(-0.32, -0.13), Vector2(-0.34, -0.45)],
					[Vector2(-0.32, 0.22), Vector2(0.02, 0.23), Vector2(0.32, 0.24), Vector2(0.34, -0.34), Vector2(0.32, -0.44), Vector2(0.28, -0.46), Vector2(0.17, -0.4)],
					[Vector2(0, 0.42), Vector2(-0.01, 0.21), Vector2(-0.01, -0.2)],
					[Vector2(-0.3, 0.01), Vector2(0.02, 0.02), Vector2(0.3, 0.03)],
					[Vector2(-0.47, -0.2), Vector2(-0.17, -0.18), Vector2(0.45, -0.17)],
				]
			"来":
				return [
					[Vector2(-0.38, 0.31), Vector2(0, 0.33), Vector2(0.36, 0.34)],
					[Vector2(-0.27, 0.2), Vector2(-0.2, 0.1), Vector2(-0.18, 0.06)],
					[Vector2(0.26, 0.23), Vector2(0.22, 0.16), Vector2(0.15, 0.06)],
					[Vector2(-0.46, 0), Vector2(0.09, 0.01), Vector2(0.46, 0.03)],
					[Vector2(0, 0.47), Vector2(-0.01, -0.05), Vector2(0, -0.46)],
					[Vector2(-0.03, 0), Vector2(-0.2, -0.19), Vector2(-0.44, -0.36)],
					[Vector2(0.05, 0), Vector2(0.22, -0.18), Vector2(0.44, -0.32)],
				]
			"一":
				return [
					[Vector2(-0.43, -0.02), Vector2(-0.10, 0.01), Vector2(0.20, 0.04), Vector2(0.43, 0.06)],
				]
			"碗":
				return [
					[Vector2(-0.5, 0.34), Vector2(-0.23, 0.35)],
					[Vector2(-0.35, 0.34), Vector2(-0.4, 0.12), Vector2(-0.51, -0.1)],
					[Vector2(-0.43, 0.03), Vector2(-0.43, -0.35)],
					[Vector2(-0.43, 0.03), Vector2(-0.25, 0.05), Vector2(-0.24, -0.3)],
					[Vector2(-0.43, -0.29), Vector2(-0.25, -0.28)],
					[Vector2(0.11, 0.48), Vector2(0.17, 0.39)],
					[Vector2(-0.15, 0.33), Vector2(-0.17, 0.22)],
					[Vector2(-0.15, 0.32), Vector2(0.14, 0.34), Vector2(0.45, 0.36), Vector2(0.4, 0.24)],
					[Vector2(-0.03, 0.2), Vector2(-0.1, 0.05), Vector2(-0.21, -0.07)],
					[Vector2(-0.09, 0.09), Vector2(0.08, 0.11), Vector2(0.03, -0.1), Vector2(-0.07, -0.28), Vector2(-0.22, -0.44)],
					[Vector2(-0.14, 0), Vector2(-0.06, -0.09), Vector2(-0.03, -0.14)],
					[Vector2(0.19, 0.13), Vector2(0.38, 0.16), Vector2(0.38, -0.09), Vector2(0.35, -0.16), Vector2(0.28, -0.12)],
					[Vector2(0.19, 0.14), Vector2(0.17, -0.31), Vector2(0.2, -0.38), Vector2(0.3, -0.4), Vector2(0.43, -0.39), Vector2(0.48, -0.34), Vector2(0.49, -0.23)],
				]
			"日":
				return [
					[Vector2(-0.29, 0.43), Vector2(-0.31, 0.0), Vector2(-0.30, -0.44)],
					[Vector2(-0.29, 0.43), Vector2(0.0, 0.44), Vector2(0.29, 0.43), Vector2(0.30, -0.43), Vector2(0.24, -0.38)],
					[Vector2(-0.29, 0.01), Vector2(0.0, 0.02), Vector2(0.29, 0.01)],
					[Vector2(-0.30, -0.44), Vector2(0.0, -0.44), Vector2(0.30, -0.44)],
				]
			"2":
				var top := bez(Vector2(-0.34, 0.25), Vector2(-0.38, 0.55), Vector2(0.40, 0.56), Vector2(0.37, 0.20), 14)
				var sweep := bez(Vector2(0.37, 0.20), Vector2(0.34, -0.08), Vector2(-0.18, -0.24), Vector2(-0.35, -0.44), 14)
				for p in sweep:
					top.append(p)
				top.append(Vector2(0.38, -0.45))
				return [top]
			"5":
				var bowl_a := bez(Vector2(-0.32, 0.07), Vector2(-0.08, 0.22), Vector2(0.39, 0.14), Vector2(0.38, -0.14), 14)
				var bowl_b := bez(Vector2(0.38, -0.14), Vector2(0.36, -0.48), Vector2(-0.14, -0.54), Vector2(-0.36, -0.36), 14)
				for p in bowl_b:
					bowl_a.append(p)
				return [
					[Vector2(0.34, 0.45), Vector2(-0.30, 0.45), Vector2(-0.32, 0.07)],
					bowl_a,
				]
		return []

	func hanzi(ch: String, center: Vector2, size: Vector2, rot: float, hex: String, width_m: float, kind: int = 0, alpha: float = 0.94, taper: float = 0.22) -> void:
		var lines: Array = _hanzi(ch)
		for line in lines:
			var arr: Array = line
			var scaled := PackedVector2Array()
			for p in arr:
				var v: Vector2 = p
				scaled.append(center + Vector2(v.x * size.x, v.y * size.y).rotated(rot))
			stroke(scaled, width_m, hex, kind, alpha, taper, 0.11)

	func check_mark(center: Vector2, size_m: float, rot: float, hex: String, width_m: float, kind: int, alpha: float = 0.94) -> void:
		var local := [
			Vector2(-0.50, 0.10) * size_m,
			Vector2(-0.18, -0.12) * size_m,
			Vector2(-0.05, -0.34) * size_m,
			Vector2(0.52, 0.44) * size_m,
		]
		stroke(xf(local, center, rot), width_m, hex, kind, alpha, 0.18, 0.16)


# ---------------------------------------------------------------------------
# 纸面：几何微翘 + 底部折边（所有组共用同一曲面函数，避免层间穿插）
# ---------------------------------------------------------------------------

static func _paper_z(x: float, y: float) -> float:
	var tx: float = clampf((absf(x) - 0.165) / 0.09, 0.0, 1.0)
	var ty: float = clampf((absf(y) - 0.225) / 0.095, 0.0, 1.0)
	var sx: float = tx * tx * (3.0 - 2.0 * tx)
	var sy: float = ty * ty * (3.0 - 2.0 * ty)
	var z: float = 0.0042 * sx * sy
	z += 0.0005 * clampf((absf(x) - 0.21) / 0.045, 0.0, 1.0) * sin(y * 25.0)
	if y < FOLD_Y:
		# 底部 2.4cm 往观众方向折起一小折边。
		z += (FOLD_Y - y) * 0.44
	return z


static func _sheet_mesh(off: float, is_back: bool) -> ArrayMesh:
	var nx: int = 36
	var ny: int = 48
	var vs := PackedVector3Array()
	var uvs := PackedVector2Array()
	var ns := PackedVector3Array()
	var idx := PackedInt32Array()
	for iy in range(ny + 1):
		var y: float = lerpf(-PH * 0.5, PH * 0.5, float(iy) / float(ny))
		for ix in range(nx + 1):
			var x: float = lerpf(-PW * 0.5, PW * 0.5, float(ix) / float(nx))
			vs.append(Vector3(x, y, _paper_z(x, y) + off))
			var u: float = 0.5 - x / PW if is_back else x / PW + 0.5
			uvs.append(Vector2(u, 0.5 - y / PH))
			ns.append(Vector3(0.0, 0.0, -1.0 if is_back else 1.0))
	for iy in ny:
		for ix in nx:
			var a: int = iy * (nx + 1) + ix
			var b: int = a + 1
			var c: int = a + (nx + 1)
			var d: int = c + 1
			idx.append(a)
			idx.append(b)
			idx.append(c)
			idx.append(b)
			idx.append(d)
			idx.append(c)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _mat(tex: ImageTexture, scissor: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.metallic_specular = 0.0
	if scissor:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.5
	else:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.render_priority = 4
	return mat


static func _finish_tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------------------
# 米色纸底（一次逐像素生成，横纹、纸纤维、底折边、打孔镂空）
# ---------------------------------------------------------------------------

static func _make_paper() -> Image:
	var img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
	var base := Color("f5ebd6")
	var edge := Color("e6d4b3")
	for y in TEX_H:
		var pm_y: float = (0.5 - float(y) / float(TEX_H)) * PH
		for x in TEX_W:
			var pm_x: float = (float(x) / float(TEX_W) - 0.5) * PW
			var n: float = PencilCanvas.hash01(x, y, 17)
			var n2: float = PencilCanvas.hash01(x >> 2, y >> 1, 53)
			var c: Color = base.lerp(Color("fbf4e3"), n2 * 0.42)
			var shade: float = (n - 0.5) * 0.036
			c.r = clampf(c.r + shade, 0.0, 1.0)
			c.g = clampf(c.g + shade, 0.0, 1.0)
			c.b = clampf(c.b + shade * 0.9, 0.0, 1.0)
			# 柔和四边烘烤色纸边
			var margin_m: float = minf(minf(pm_x + PW * 0.5, PW * 0.5 - pm_x), minf(PH * 0.5 - pm_y, pm_y + PH * 0.5))
			if margin_m < 0.009:
				var t: float = 1.0 - clampf(margin_m / 0.009, 0.0, 1.0)
				c = c.lerp(edge, t * t * 0.55)
			# 底部折边：折痕阴影 + 翻折小条的稍亮纸背色
			if pm_y < FOLD_Y:
				c = c.lerp(Color("faf2df"), 0.65)
			elif pm_y < FOLD_Y + 0.0045:
				var ft: float = 1.0 - (pm_y - FOLD_Y) / 0.0045
				c = c.lerp(Color("dcc7a3"), ft * 0.55)
			# 打孔孔内镂空（外圈纸厚暗影在打孔后画）
			var hd: float = Vector2(pm_x, pm_y).distance_to(HOLE_C)
			if hd < HOLE_R:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			else:
				img.set_pixel(x, y, c)
		# 消除未用变量警告占位（保持清晰）
	var c := PencilCanvas.new(img)
	# 淡横纹（笔记本浅蓝灰细线）
	for i in range(12):
		var ly: float = 0.192 - float(i) * 0.040
		var pts := PackedVector2Array()
		for k in range(25):
			var t: float = float(k) / 24.0
			pts.append(Vector2(lerpf(-0.234, 0.234, t), ly + 0.00035 * sin(t * 17.0 + float(i))))
		c.stroke(pts, 0.0014, "c5d1d2", 0, 0.42, 0.04, 0.03)
	# 打孔的纸厚暗圈与淡淡铅笔圈
	c.ring_ellipse(HOLE_C, HOLE_R + 0.0011, HOLE_R + 0.0011, 0.0022, "cbb897", 0.0, 0.75)
	c.ring_ellipse(HOLE_C, HOLE_R + 0.0036, HOLE_R + 0.0036, 0.0012, "a89c8a", 0.0, 0.38)
	# 折边外侧细折痕亮线
	var crease := PackedVector2Array()
	for k in range(29):
		var t: float = float(k) / 28.0
		crease.append(Vector2(lerpf(-0.245, 0.245, t), FOLD_Y - 0.0005 + 0.0003 * sin(t * 12.0)))
	c.stroke(crease, 0.0016, "e3d2b4", 2, 0.65, 0.0, 0.03)
	return img


# ---------------------------------------------------------------------------
# Base：糖霜金黄五角星饼干、胡萝卜浓汤与俩小勾
# ---------------------------------------------------------------------------

static func _draw_cookie(c: PencilCanvas) -> void:
	var center := Vector2(-0.142, 0.200)
	var rot: float = PI * 0.5 + 0.10
	# 纸上浅浅的饼干投影
	c.fill_poly(c.star_pts(center + Vector2(0.0045, -0.0055), 0.068, 0.033, rot), "e2cda7", 0.75, 0.06)
	# 烤色外圈与金黄饼身
	var outer: PackedVector2Array = c.star_pts(center, 0.066, 0.0315, rot)
	c.fill_poly(outer, "d89535", 1.0, 0.10)
	var inner: PackedVector2Array = c.star_pts(center + Vector2(-0.0008, 0.0012), 0.0605, 0.0285, rot)
	c.fill_poly(inner, "f2bf59", 1.0, 0.09)
	# 奶白糖霜五角星
	var icing: PackedVector2Array = c.star_pts(center, 0.0465, 0.0205, rot)
	c.fill_poly(icing, "fff6de", 1.0, 0.03)
	c.stroke(icing, 0.0016, "e9d2a4", 2, 0.85, 0.05, 0.06, true)
	# 外轮廓铅笔/彩铅勾线
	c.stroke(outer, 0.0026, "a56824", 0, 0.92, 0.12, 0.10, true)
	# 糖珠与糖晶
	var beads: Array = [
		[Vector2(-0.024, 0.021), "e86c66"],
		[Vector2(0.026, 0.019), "71c39d"],
		[Vector2(0.0, 0.031), "f39cad"],
		[Vector2(-0.031, -0.018), "f39cad"],
		[Vector2(0.030, -0.020), "e86c66"],
	]
	for b in beads:
		var arr: Array = b
		c.fill_ellipse(center + (arr[0] as Vector2), 0.0036, 0.0034, str(arr[1]))
	for p in [Vector2(-0.012, 0.031), Vector2(0.017, 0.030), Vector2(-0.036, 0.004), Vector2(0.037, 0.002), Vector2(-0.02, -0.029), Vector2(0.021, -0.030)]:
		c.fill_ellipse(center + (p as Vector2), 0.0015, 0.0015, "ffffff", 0.0, 0.95)
	# 小表情与腮红
	c.fill_ellipse(center + Vector2(-0.0085, -0.002), 0.0023, 0.0027, "6e4426")
	c.fill_ellipse(center + Vector2(0.0085, -0.002), 0.0023, 0.0027, "6e4426")
	c.stroke(c.bez(center + Vector2(-0.005, -0.008), center + Vector2(-0.002, -0.012), center + Vector2(0.002, -0.012), center + Vector2(0.005, -0.008), 8), 0.0019, "6e4426", 0, 0.95, 0.2, 0.03)
	c.fill_ellipse(center + Vector2(-0.015, -0.008), 0.0044, 0.0028, "f4a3a8", 0.0, 0.8)
	c.fill_ellipse(center + Vector2(0.015, -0.008), 0.0044, 0.0028, "f4a3a8", 0.0, 0.8)
	# 周围小星芒与饼干碎屑
	c.sparkle(Vector2(-0.214, 0.258), 0.0095, "e8a93e")
	c.sparkle(Vector2(-0.070, 0.148), 0.0075, "e8a93e")
	c.sparkle(Vector2(-0.222, 0.146), 0.0055, "e5786c")
	for p in [Vector2(-0.196, 0.124), Vector2(-0.186, 0.118), Vector2(-0.084, 0.120)]:
		c.fill_ellipse(p, 0.0026, 0.0021, "d89535")


static func _draw_soup(c: PencilCanvas) -> void:
	var bc := Vector2(-0.015, 0.020)
	# 碗脚
	c.fill_ellipse(bc + Vector2(0.0, -0.079), 0.046, 0.009, "efe1c3")
	c.ring_ellipse(bc + Vector2(0.0, -0.079), 0.046, 0.009, 0.0022, "6a5c50", 0.0, 0.9)
	# 碗身（下半椭圆）
	var body: PackedVector2Array = c.ellipse_pts(bc, 0.118, 0.084, 0.0, 36, PI, TAU)
	body.append(Vector2(bc.x - 0.118, bc.y))
	c.fill_poly(body, "fff4dc", 1.0, 0.04)
	# 薄荷与珊瑚两道弧形碗纹
	for spec in [[0.026, 0.0055, "7cc4ad"], [0.044, 0.0042, "e87b62"]]:
		var s: Array = spec
		# 按椭圆下弧偏移生成条纹
		var arc := PackedVector2Array()
		for i in range(33):
			var x: float = lerpf(-0.108, 0.108, float(i) / 32.0)
			var yy: float = sqrt(maxf(0.0, 1.0 - (x / 0.118) * (x / 0.118)))
			arc.append(Vector2(bc.x + x, bc.y - float(s[0]) * (0.55 + 0.45 * yy)))
		c.stroke(arc, float(s[1]), str(s[2]), 1, 0.92, 0.05, 0.05)
	# 碗身铅笔外轮廓
	c.stroke(body, 0.0028, "62564c", 0, 0.94, 0.08, 0.09, true)
	# 汤面与浓汤
	c.fill_ellipse(bc, 0.119, 0.0355, "fff6e2")
	c.fill_ellipse(bc, 0.107, 0.0275, "f6a23a")
	c.fill_ellipse(bc + Vector2(-0.018, 0.004), 0.072, 0.017, "f9b456", 0.0, 0.65)
	# 奶油旋纹
	var swirl := c.bez(bc + Vector2(-0.056, 0.004), bc + Vector2(-0.020, 0.021), bc + Vector2(0.040, 0.014), bc + Vector2(0.034, -0.004), 16)
	swirl = swirl + c.bez(bc + Vector2(0.034, -0.004), bc + Vector2(0.028, -0.018), bc + Vector2(-0.014, -0.015), bc + Vector2(-0.012, -0.004), 12)
	c.stroke(swirl, 0.0044, "ffe09b", 2, 0.95, 0.2, 0.05)
	for p in [Vector2(-0.066, 0.005), Vector2(0.060, 0.006), Vector2(0.016, 0.013), Vector2(-0.036, -0.011)]:
		c.fill_ellipse(bc + (p as Vector2), 0.0045, 0.0032, "e97d24")
	for p in [Vector2(-0.048, 0.013), Vector2(0.048, -0.006), Vector2(0.004, 0.016), Vector2(0.072, -0.003), Vector2(-0.016, 0.008), Vector2(-0.072, -0.006)]:
		c.fill_ellipse(bc + (p as Vector2), 0.0027, 0.0024, "67ab4f")
	c.ring_ellipse(bc, 0.119, 0.0355, 0.0028, "62564c")
	c.ring_ellipse(bc, 0.109, 0.0285, 0.0016, "e58c2b", 0.0, 0.75)
	# 勺子和热气
	c.stroke(PackedVector2Array([Vector2(-0.106, 0.010), Vector2(-0.158, 0.084)]), 0.0082, "8c969e", 2, 0.95)
	c.stroke(PackedVector2Array([Vector2(-0.106, 0.012), Vector2(-0.158, 0.086)]), 0.0048, "dde2e5", 2, 0.95)
	c.fill_ellipse(Vector2(-0.160, 0.087), 0.0135, 0.0185, "dde2e5", -0.58)
	c.ring_ellipse(Vector2(-0.160, 0.087), 0.0135, 0.0185, 0.0020, "7d8890", -0.58)
	for spec in [[-0.052, 0.066, 0.045], [-0.008, 0.068, 0.052], [0.034, 0.066, 0.041]]:
		var s: Array = spec
		var x: float = float(s[0])
		var y0: float = float(s[1])
		var h: float = float(s[2])
		var st := c.bez(Vector2(x, y0), Vector2(x - 0.010, y0 + h * 0.33), Vector2(x + 0.010, y0 + h * 0.66), Vector2(x, y0 + h), 16)
		c.stroke(st, 0.0025, "ab9f94", 0, 0.68, 0.42, 0.14)
	# 中间浓汤旁俩小勾（Bibi 与 Yesbi 的铅笔勾）
	c.check_mark(Vector2(0.150, 0.036), 0.027, -0.12, GRAPHITE, 0.0036, 0, 0.92)
	c.check_mark(Vector2(0.190, 0.031), 0.026, 0.10, GRAPHITE, 0.0035, 0, 0.90)


# ---------------------------------------------------------------------------
# Kitty：Banban 眼罩猫咪（灰毛、半脸深色眼罩、粉耳、嘴边两根面条胡须）
# ---------------------------------------------------------------------------

static func _draw_kitty(c: PencilCanvas) -> void:
	var kc := Vector2(0.122, 0.196)
	# 耳朵
	var ear_l := c.xf([Vector2(-0.056, 0.028), Vector2(-0.072, 0.095), Vector2(-0.010, 0.064)], kc)
	var ear_r := c.xf([Vector2(0.056, 0.028), Vector2(0.074, 0.092), Vector2(0.012, 0.064)], kc)
	c.fill_poly(ear_l, "cbc9c4")
	c.fill_poly(ear_r, "cbc9c4")
	c.fill_poly(c.xf([Vector2(-0.049, 0.042), Vector2(-0.062, 0.083), Vector2(-0.021, 0.063)], kc), "f0b2b8")
	c.fill_poly(c.xf([Vector2(0.049, 0.042), Vector2(0.064, 0.081), Vector2(0.023, 0.063)], kc), "f0b2b8")
	# 脑袋（腮帮略圆）
	var head := PackedVector2Array()
	for i in range(56):
		var a: float = TAU * float(i) / 56.0
		var x: float = cos(a) * 0.069
		var y: float = sin(a) * 0.057
		if y < 0.0:
			x *= 1.06
		head.append(kc + Vector2(x, y))
	c.fill_poly(head, "cbc9c4")
	# 额头虎斑短纹
	for x in [-0.014, 0.002, 0.018]:
		c.stroke(PackedVector2Array([kc + Vector2(x, 0.052), kc + Vector2(x * 0.8, 0.039)]), 0.0024, "a7a39f", 0, 0.75)
	# 左侧半脸眼罩斑纹（柔和灰紫眼罩形）
	var mask := PackedVector2Array()
	for i in range(44):
		var a: float = TAU * float(i) / 44.0
		var wob: float = 1.0 + 0.06 * sin(a * 3.0 + 0.6)
		mask.append(kc + Vector2(-0.029, 0.012) + Vector2(cos(a) * 0.041 * wob, sin(a) * 0.045 * wob))
	c.fill_poly(mask, "8a8492", 1.0, 0.07)
	# 眼罩上的小星星刺绣
	c.fill_poly(c.star_pts(kc + Vector2(-0.033, 0.036), 0.0072, 0.0034, PI * 0.5, 5), "efe4f6", 0.95, 0.03)
	# 奶白嘴套
	c.fill_ellipse(kc + Vector2(-0.011, -0.021), 0.018, 0.0135, "f6f1e5", 0.0, 0.88)
	c.fill_ellipse(kc + Vector2(0.011, -0.021), 0.018, 0.0135, "f6f1e5", 0.0, 0.88)
	# 左眼（眼罩里圆亮绿瞳）
	c.fill_ellipse(kc + Vector2(-0.030, 0.006), 0.0092, 0.0112, INK_CAT)
	c.fill_ellipse(kc + Vector2(-0.030, 0.0035), 0.0062, 0.0068, "b4d96d")
	c.fill_ellipse(kc + Vector2(-0.030, 0.002), 0.0036, 0.0050, INK_CAT)
	c.fill_ellipse(kc + Vector2(-0.033, 0.010), 0.0028, 0.0028, "ffffff")
	c.fill_ellipse(kc + Vector2(-0.0265, 0.001), 0.0013, 0.0013, "ffffff")
	# 右眼（亮绿瞳 + 小爱心高光，呼应 Banban 的心心眼特征）
	c.fill_ellipse(kc + Vector2(0.028, 0.006), 0.0102, 0.0118, INK_CAT)
	c.fill_ellipse(kc + Vector2(0.028, 0.0035), 0.0072, 0.0074, "b4d96d")
	c.fill_ellipse(kc + Vector2(0.028, 0.002), 0.0042, 0.0056, INK_CAT)
	c.fill_ellipse(kc + Vector2(0.0245, 0.0105), 0.0030, 0.0030, "ffffff")
	c.fill_poly(c.xf([Vector2(0.032, 0.0), Vector2(0.034, 0.003), Vector2(0.036, 0.0), Vector2(0.034, -0.002)], kc), "ffffff")
	c.stroke(PackedVector2Array([kc + Vector2(-0.039, 0.012), kc + Vector2(-0.044, 0.016)]), 0.0022, INK_CAT)
	c.stroke(PackedVector2Array([kc + Vector2(0.038, 0.012), kc + Vector2(0.044, 0.017)]), 0.0022, INK_CAT)
	# 腮红
	for sx: float in [-1.0, 1.0]:
		c.fill_ellipse(kc + Vector2(0.046 * sx, -0.013), 0.011, 0.0062, "f2a3ad", 0.0, 0.72)
		c.stroke(PackedVector2Array([kc + Vector2(0.042 * sx, -0.011), kc + Vector2(0.044 * sx, -0.016)]), 0.0014, "e58490", 0, 0.7)
		c.stroke(PackedVector2Array([kc + Vector2(0.048 * sx, -0.011), kc + Vector2(0.050 * sx, -0.016)]), 0.0014, "e58490", 0, 0.7)
	# 鼻子与 ω 嘴
	c.fill_poly(c.xf([Vector2(-0.0048, -0.010), Vector2(0.0048, -0.010), Vector2(0.0, -0.0155)], kc), "e98691")
	c.stroke(c.bez(kc + Vector2(0.0, -0.015), kc + Vector2(-0.004, -0.020), kc + Vector2(-0.010, -0.020), kc + Vector2(-0.012, -0.023), 10), 0.0023, INK_CAT)
	c.stroke(c.bez(kc + Vector2(0.0, -0.015), kc + Vector2(0.004, -0.020), kc + Vector2(0.010, -0.020), kc + Vector2(0.012, -0.023), 10), 0.0023, INK_CAT)
	# 嘴边挂着的两根面条，弯弯曲曲向外垂下像胡须
	var noodle_l := c.bez(kc + Vector2(-0.010, -0.022), kc + Vector2(-0.034, -0.028), kc + Vector2(-0.062, -0.020), kc + Vector2(-0.078, -0.035), 12)
	noodle_l = noodle_l + c.bez(kc + Vector2(-0.078, -0.035), kc + Vector2(-0.090, -0.048), kc + Vector2(-0.098, -0.036), kc + Vector2(-0.108, -0.048), 10)
	var noodle_r := c.bez(kc + Vector2(0.010, -0.022), kc + Vector2(0.036, -0.031), kc + Vector2(0.062, -0.022), kc + Vector2(0.078, -0.039), 12)
	noodle_r = noodle_r + c.bez(kc + Vector2(0.078, -0.039), kc + Vector2(0.090, -0.053), kc + Vector2(0.099, -0.039), kc + Vector2(0.109, -0.049), 10)
	for noodle in [noodle_l, noodle_r]:
		c.stroke(noodle, 0.0080, "c99232", 1, 0.98, 0.16, 0.06)
		c.stroke(noodle, 0.0058, "f5cd5e", 1, 1.0, 0.18, 0.06)
		c.stroke(noodle, 0.0017, "fff0b2", 2, 0.85, 0.3, 0.06)
	# 胡须根小点 + 头部铅笔外轮廓
	for p in [Vector2(-0.020, -0.018), Vector2(-0.024, -0.023), Vector2(0.020, -0.018), Vector2(0.024, -0.023)]:
		c.fill_ellipse(kc + (p as Vector2), 0.0013, 0.0013, INK_CAT, 0.0, 0.8)
	c.stroke(ear_l, 0.0026, INK_CAT, 0, 0.94, 0.1, 0.08, true)
	c.stroke(ear_r, 0.0026, INK_CAT, 0, 0.94, 0.1, 0.08, true)
	c.stroke(head, 0.0027, INK_CAT, 0, 0.95, 0.08, 0.09, true)
	c.sparkle(kc + Vector2(0.092, 0.068), 0.007, "e8a93e")


# ---------------------------------------------------------------------------
# Back：上方手写 25 日、大鼓图样，下半张留大块空白
# ---------------------------------------------------------------------------

static func _draw_back(c: PencilCanvas) -> void:
	# 手写 25 日
	c.hanzi("2", Vector2(-0.106, 0.228), Vector2(0.044, 0.058), -0.05, GRAPHITE, 0.0048, 0, 0.92, 0.24)
	c.hanzi("5", Vector2(-0.042, 0.229), Vector2(0.044, 0.058), 0.04, GRAPHITE, 0.0048, 0, 0.92, 0.24)
	c.hanzi("日", Vector2(0.062, 0.227), Vector2(0.042, 0.052), -0.03, GRAPHITE, 0.0044, 0, 0.92, 0.2)
	# 25 日旁淡淡铅笔小星与弧线
	c.sparkle(Vector2(-0.150, 0.236), 0.0075, "d58d7a")
	c.sparkle(Vector2(0.106, 0.238), 0.0075, "76bfa9")

	var dc := Vector2(0.0, 0.088)
	# 温柔薄荷蜡笔底晕
	c.fill_ellipse(dc, 0.120, 0.092, "dcefe6", 0.0, 0.62)
	# 下鼓圈
	c.fill_ellipse(dc + Vector2(0.0, -0.034), 0.095, 0.030, "bd3e35")
	# 鼓腔外形
	var hull := PackedVector2Array()
	for i in range(21):
		var a: float = PI - PI * float(i) / 20.0
		hull.append(dc + Vector2(cos(a) * 0.090, 0.032 + sin(a) * 0.031))
	for i in range(21):
		var a: float = -PI * float(i) / 20.0
		hull.append(dc + Vector2(cos(a) * 0.090, -0.034 + sin(a) * 0.029))
	c.fill_poly(hull, "df5549", 1.0, 0.12)
	# 鼓腔侧高光与彩带 Chevron
	for sx: float in [-0.068, 0.068]:
		c.stroke(PackedVector2Array([dc + Vector2(sx, 0.022), dc + Vector2(sx, -0.022)]), 0.0042, "ef8d80", 2, 0.75)
	var zig := PackedVector2Array()
	for k in range(13):
		var x: float = lerpf(-0.084, 0.084, float(k) / 12.0)
		zig.append(dc + Vector2(x, -0.004 if k % 2 == 1 else -0.022))
	c.stroke(zig, 0.0068, "fff4da", 1, 0.96, 0.08, 0.05)
	c.stroke(zig, 0.0024, "e3a13c", 1, 0.85, 0.08, 0.05)
	# 鼓腔外轮廓铅笔线
	c.stroke(PackedVector2Array([dc + Vector2(-0.090, 0.032), dc + Vector2(-0.090, -0.034)]), 0.0026, "6b4a3d")
	c.stroke(PackedVector2Array([dc + Vector2(0.090, 0.032), dc + Vector2(0.090, -0.034)]), 0.0026, "6b4a3d")
	# 上鼓圈与奶白鼓面
	c.fill_ellipse(dc + Vector2(0.0, 0.032), 0.099, 0.040, "b93c33")
	c.ring_ellipse(dc + Vector2(0.0, 0.032), 0.099, 0.040, 0.0028, "6b4a3d")
	c.fill_ellipse(dc + Vector2(0.0, 0.032), 0.088, 0.032, "fff5df")
	c.ring_ellipse(dc + Vector2(0.0, 0.032), 0.076, 0.026, 0.0018, "ecd8b4", 0.0, 0.85)
	for la in [0.2, 1.0, 2.14, 2.94, -0.45, -2.69]:
		var lp := dc + Vector2(cos(la) * 0.094, 0.032 + sin(la) * 0.036)
		c.fill_ellipse(lp, 0.0032, 0.0027, "fff4da")
	# 交叉落下的两支鼓槌
	for pair in [[Vector2(-0.118, 0.186), Vector2(-0.034, 0.114)], [Vector2(0.118, 0.186), Vector2(0.034, 0.114)]]:
		var a: Vector2 = pair[0]
		var b: Vector2 = pair[1]
		c.stroke(PackedVector2Array([a, b]), 0.0084, "b3793f", 1, 1.0)
		c.stroke(PackedVector2Array([a, b]), 0.0056, "e8b06a", 1, 1.0)
		c.fill_ellipse(b, 0.0082, 0.0066, "e8b06a", (b - a).angle())
		c.ring_ellipse(b, 0.0082, 0.0066, 0.0018, "a86d36", (b - a).angle())
	# 鼓旁点缀小星（下界保持在 y > -0.02，下面全留白）
	c.fill_poly(c.star_pts(dc + Vector2(-0.132, 0.010), 0.012, 0.0058, PI * 0.5, 5), "e56b5d")
	c.fill_poly(c.star_pts(dc + Vector2(0.132, 0.008), 0.012, 0.0058, PI * 0.5, 5), "55bfa5")
	c.sparkle(dc + Vector2(-0.140, 0.155), 0.0075, "55bfa5")
	c.sparkle(dc + Vector2(0.140, 0.152), 0.0075, "e56b5d")


# ---------------------------------------------------------------------------
# 纹理组缓存（同一进程多次 build 不重复画像素）
# ---------------------------------------------------------------------------

static func _ensure_textures() -> void:
	if _tex.is_empty():
		var paper: Image = _make_paper()
		var base_clean: ImageTexture = _finish_tex(paper.duplicate())

		var base_img: Image = paper.duplicate()
		var bc := PencilCanvas.new(base_img)
		_draw_cookie(bc)
		_draw_soup(bc)
		var base_front: ImageTexture = _finish_tex(base_img)

		var extra_img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
		extra_img.fill(Color(0.0, 0.0, 0.0, 0.0))
		var ec := PencilCanvas.new(extra_img)
		# y = -0.183 大号手写「再来一碗」
		ec.hanzi("再", Vector2(-0.144, -0.183), Vector2(0.082, 0.084), -0.035, "544e49", 0.0058, 0, 0.95, 0.22)
		ec.hanzi("来", Vector2(-0.048, -0.183), Vector2(0.082, 0.084), 0.025, "544e49", 0.0058, 0, 0.95, 0.22)
		ec.hanzi("一", Vector2(0.048, -0.183), Vector2(0.082, 0.084), -0.02, "544e49", 0.0062, 0, 0.95, 0.34)
		ec.hanzi("碗", Vector2(0.144, -0.183), Vector2(0.089, 0.087), -0.045, "544e49", 0.00465, 0, 0.95, 0.22)
		# 碗字下划两道（略不齐的手画双横线）
		for spec in [[-0.231, 0.097, 0.192, 0.0036], [-0.240, 0.101, 0.189, 0.0031]]:
			var s: Array = spec
			var line := PackedVector2Array()
			for k in range(15):
				var t: float = float(k) / 14.0
				line.append(Vector2(lerpf(float(s[1]), float(s[2]), t), float(s[0]) + 0.0010 * sin(t * 8.0 + float(s[0]) * 10.0)))
			ec.stroke(line, float(s[3]), "5b534d", 0, 0.94, 0.28, 0.10)
		var extra_tex: ImageTexture = _finish_tex(extra_img)

		var checks_img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
		checks_img.fill(Color(0.0, 0.0, 0.0, 0.0))
		var cc := PencilCanvas.new(checks_img)
		cc.check_mark(Vector2(-0.052, -0.267), 0.048, -0.19, "df5048", 0.0064, 1, 0.94)
		cc.check_mark(Vector2(0.052, -0.269), 0.049, 0.24, "49a064", 0.0062, 1, 0.94)
		var checks_tex: ImageTexture = _finish_tex(checks_img)

		var kitty_img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
		kitty_img.fill(Color(0.0, 0.0, 0.0, 0.0))
		_draw_kitty(PencilCanvas.new(kitty_img))
		var kitty_tex: ImageTexture = _finish_tex(kitty_img)

		var bowl_img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
		bowl_img.fill(Color.TRANSPARENT)
		var bcup := PencilCanvas.new(bowl_img)
		var bowl := Vector2(-.172,-.077)
		bcup.stroke(bcup.ellipse_pts(bowl,.048,.013,-.124),.0049,"596c8c",1)
		bcup.stroke(bcup.ellipse_pts(bowl,.048,.045,-.124,28,PI,TAU),.0047,"596c8c",1)
		bcup.stroke(bcup.ellipse_pts(bowl+Vector2(-.005,-.046),.016,.004,-.124),.0045,"596c8c",1)
		for off in [-.018,.0,.018]:
			var a:=bowl+Vector2(off,.023)
			bcup.stroke(PackedVector2Array([a,a+Vector2(-.006,.011),a+Vector2(.004,.025),a+Vector2(.001,.033)]),.0037,"d88347",1)
		var bowl_tex:=_finish_tex(bowl_img)

		var back_img: Image = paper.duplicate()
		_draw_back(PencilCanvas.new(back_img))
		var back_tex: ImageTexture = _finish_tex(back_img)

		_tex = {
			"paper_clean": base_clean,
			"base": base_front,
			"extra": extra_tex,
			"checks": checks_tex,
			"kitty": kitty_tex,
			"bowl": bowl_tex,
			"back": back_tex,
		}


static func _mesh_node(parent: Node3D, node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func build(root: Node3D) -> void:
	_ensure_textures()
	# 纸厚分层偏移：正面 Base 在 0，文字与涂鸦依次贴前；纸背在 -0.0010，Back 在 -0.0016。
	# 从 -Z 看时 Back 位于最外侧且贴合同一微翘纸面，不会被正面纸挡住。
	var base_group := Node3D.new()
	base_group.name = "Base"
	root.add_child(base_group)
	_mesh_node(base_group, "Paper", _sheet_mesh(0.0, false), _mat(_tex["base"], true))
	_mesh_node(base_group, "PaperBack", _sheet_mesh(-0.0010, true), _mat(_tex["paper_clean"], true))

	_mesh_node(root, "Extra", _sheet_mesh(0.00040, false), _mat(_tex["extra"], false))
	_mesh_node(root, "Checks", _sheet_mesh(0.00052, false), _mat(_tex["checks"], false))
	_mesh_node(root, "Kitty", _sheet_mesh(0.00064, false), _mat(_tex["kitty"], false))
	_mesh_node(root, "Bowl", _sheet_mesh(0.00076, false), _mat(_tex["bowl"], false))
	_mesh_node(root, "Back", _sheet_mesh(-0.0016, true), _mat(_tex["back"], true))

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var paper := Node3D.new()
	paper.name = "ErrandNote"
	build(paper)
	for child in paper.find_children("*", "", true, false):
		child.owner = paper
	var scene := PackedScene.new()
	var result := scene.pack(paper)
	paper.free()
	if result == OK:
		result = ResourceSaver.save(scene, "res://snow_street/errand_note.scn", ResourceSaver.FLAG_COMPRESS)
	print("Errand note packed ", result)
	quit(0 if result == OK else 1)
