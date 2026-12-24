extends RefCounted
## 圣诞小屋绘本离线彩页：纯程序蜡笔与彩铅笔触，不读取外部图片、字体或文字。
## spread(0) 冬夜钻进星星蓝被窝 / 被窝只露圆耳朵与床边蓝拖鞋；
## spread(1) 清晨赤狐摆拖鞋 / 小熊穿蓝拖鞋举红鼓槌奔向两面红太鼓；
## spread(2) 晚间前篇：白睡衣小熊与赤狐在格子软毯下找蜂蜜罐 / 小蜜蜂三瓣花蜂蜜罐藏在绘本与蓝枕头间。

const PAGE_W := 1024
const PAGE_H := 640

static var _paper_cache: Image = null


static func spread(index: int) -> Image:
	var page_index: int = clampi(index, 0, 2)
	if _paper_cache == null:
		_paper_cache = _make_paper(PAGE_W, PAGE_H)
	var out: Image = _paper_cache.duplicate() as Image
	if out == null:
		out = Image.create(PAGE_W, PAGE_H, false, Image.FORMAT_RGB8)
		out.fill(Color("f6ecd8"))
	var cv := StoryCanvas.new(out)
	if page_index == 0:
		cv.night_left()
		cv.night_right()
	elif page_index == 1:
		cv.morning_left()
		cv.morning_right()
	else:
		cv.honey_eve_left()
		cv.honey_jar_right()
	cv.binding_gutter()
	out.convert(Image.FORMAT_RGB8)
	return out


static func _make_paper(pw: int, ph: int) -> Image:
	var paper := Image.create(pw, ph, false, Image.FORMAT_RGB8)
	for y in range(ph):
		var fy: float = float(y)
		var laid: float = sin(fy * 0.73) * 0.0045 + sin(fy * 0.17) * 0.003
		for x in range(pw):
			var n: int = (x * 374761393 + y * 668265263) & 0x3fffffff
			n = ((n ^ (n >> 13)) * 1274126177) & 0x3fffffff
			var grain: float = (float(n & 1023) / 1023.0 - 0.5) * 0.036
			var dx: float = minf(float(x), float(pw - 1 - x)) / float(pw)
			var edge: float = clampf((0.045 - minf(dx, fy / float(ph))) * 2.2, 0.0, 0.025)
			var v: float = 1.0 + grain + laid - edge * 2.0
			paper.set_pixel(x, y, Color(
				clampf(0.968 * v, 0.0, 1.0),
				clampf(0.928 * v, 0.0, 1.0),
				clampf(0.848 * v, 0.0, 1.0), 1.0))
	# 稀疏纸纤维，避免纸面像塑料底色。
	for i in range(1150):
		var hx: int = (i * 7919 + 17) & 0x3fffffff
		var hy: int = (i * 104729 + 91) & 0x3fffffff
		var x: int = hx % pw
		var y: int = hy % ph
		var d: Color = paper.get_pixel(x, y).darkened(0.035)
		paper.set_pixel(x, y, d)
		if x + 1 < pw and (i % 3) == 0:
			paper.set_pixel(x + 1, y, d)
	return paper


class StoryCanvas extends RefCounted:
	const INK := "4e3931"
	const INK_SOFT := "6e5548"
	const BEAR := "b57445"
	const BEAR_DARK := "8d522f"
	const BEAR_LIGHT := "cf8f5c"
	const MUZZLE := "f3d9ae"
	const FOX := "dc6d34"
	const FOX_DARK := "b64d26"
	const FOX_CREAM := "fcf0d8"
	const BLUE := "438ed8"
	const BLUE_LIGHT := "79b8ef"
	const BLUE_DARK := "2c64a5"
	const QUILT_LINE := "334e79"
	const CREAM := "fbf0da"
	const WOOD := "9d6747"
	const WOOD_LIGHT := "c08a62"
	const WOOD_DARK := "71472f"
	const TAODAO := "c93f35"

	var img: Image
	var w: int
	var h: int

	func _init(image: Image) -> void:
		img = image
		w = img.get_width()
		h = img.get_height()

	static func c(hex: String, a: float = 1.0) -> Color:
		var col := Color(hex)
		col.a = a
		return col

	static func hash01(x: int, y: int, s: int) -> float:
		var n: int = (x * 374761393 + y * 668265263 + s * 1442695041) & 0x3fffffff
		n = ((n ^ (n >> 13)) * 1274126177) & 0x3fffffff
		n = n ^ (n >> 16)
		return float(n & 1023) * (1.0 / 1023.0)

	static func lp(origin: Vector2, x: float, y: float, rot: float, sc: float, flip_y: float = 1.0) -> Vector2:
		return origin + Vector2(x * sc, y * sc * flip_y).rotated(rot)

	func blend_px(x: int, y: int, col: Color, a: float) -> void:
		if x < 0 or y < 0 or x >= w or y >= h or a <= 0.003:
			return
		if a >= 0.992:
			img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))
			return
		var dst: Color = img.get_pixel(x, y)
		var ia: float = 1.0 - a
		img.set_pixel(x, y, Color(
			col.r * a + dst.r * ia,
			col.g * a + dst.g * ia,
			col.b * a + dst.b * ia, 1.0))

	func dab(cx: float, cy: float, r: float, col: Color, alpha: float, kind: int, seed_v: int) -> void:
		var rr: float = maxf(0.7, r)
		var reach: float = rr * 1.12
		var x0: int = maxi(0, int(floor(cx - reach - 1.0)))
		var x1: int = mini(w - 1, int(ceil(cx + reach + 1.0)))
		var y0: int = maxi(0, int(floor(cy - reach - 1.0)))
		var y1: int = mini(h - 1, int(ceil(cy + reach + 1.0)))
		for py in range(y0, y1 + 1):
			var dy: float = float(py) - cy
			for px in range(x0, x1 + 1):
				var dx: float = float(px) - cx
				var t: float = sqrt(dx * dx + dy * dy) / reach
				if t >= 1.0:
					continue
				var soft: float = clampf((1.0 - t) * 3.8, 0.0, 1.0)
				var f: float = 1.0
				if kind == 0:
					var tooth: float = hash01(px >> 1, py >> 1, seed_v + 71)
					var fine: float = hash01(px, py, seed_v)
					f = (0.68 + 0.32 * fine) * (0.38 + 0.62 * tooth)
					if tooth < 0.14:
						f *= 0.22
				elif kind == 1:
					var wax: float = hash01(px, py >> 1, seed_v + 19)
					f = 0.62 + 0.38 * wax
					if wax < 0.1:
						f *= 0.3
				blend_px(px, py, col, alpha * soft * f)

	func stroke(pts: PackedVector2Array, width_px: float, hex: String, alpha: float = 0.85, kind: int = 2, taper: float = 0.12, wobble: float = 0.3, closed: bool = false) -> void:
		if pts.size() < 2 or width_px <= 0.0 or alpha <= 0.0:
			return
		var pp := PackedVector2Array(pts)
		if closed:
			pp.append(pts[0])
		var count: int = pp.size()
		var cum := PackedFloat32Array()
		cum.append(0.0)
		var total: float = 0.0
		for i in range(1, count):
			total += pp[i - 1].distance_to(pp[i])
			cum.append(total)
		if total < 0.5:
			return
		var col := c(hex)
		var radius: float = width_px * 0.56
		var step: float = clampf(radius * 0.52, 0.65, 2.2)
		var samples: int = clampi(int(ceil(total / step)), 2, 2600)
		var seg: int = 0
		var seed_base: int = absi(int(pp[0].x * 37.0 + pp[0].y * 91.0)) % 997 + 13
		var pass_alpha: float = alpha * (0.34 if kind == 0 else (0.30 if kind == 1 else 0.62))
		for s in range(samples + 1):
			var u: float = float(s) / float(samples)
			var dist: float = u * total
			while seg < count - 2 and cum[seg + 1] < dist:
				seg += 1
			var seg_len: float = maxf(0.0005, cum[seg + 1] - cum[seg])
			var lt: float = clampf((dist - cum[seg]) / seg_len, 0.0, 1.0)
			var a: Vector2 = pp[seg]
			var b: Vector2 = pp[seg + 1]
			var dir: Vector2 = (b - a).normalized()
			if dir.length_squared() < 0.01:
				continue
			var perp := Vector2(-dir.y, dir.x)
			var pos: Vector2 = a.lerp(b, lt) + perp * sin(u * 19.0 + float(seed_base)) * wobble
			var press: float = 1.0 - taper * pow(absf(u * 2.0 - 1.0), 2.4)
			press *= 0.94 + 0.12 * hash01(s, seed_base, 5)
			dab(pos.x, pos.y, maxf(0.65, radius * press), col, pass_alpha, kind, seed_base + int(s / 3))

	func catmull(points: PackedVector2Array, closed: bool = true, steps: int = 8) -> PackedVector2Array:
		var out_pts := PackedVector2Array()
		var n: int = points.size()
		if n < 3:
			return points
		var segs: int = n if closed else n - 1
		for i in range(segs):
			var p0: Vector2 = points[(i - 1 + n) % n] if closed else points[maxi(0, i - 1)]
			var p1: Vector2 = points[i]
			var p2: Vector2 = points[(i + 1) % n]
			var p3: Vector2 = points[(i + 2) % n] if closed else points[mini(n - 1, i + 2)]
			for k in range(steps):
				var t: float = float(k) / float(steps)
				var t2: float = t * t
				var t3: float = t2 * t
				var v: Vector2 = 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
				out_pts.append(v)
		if not closed:
			out_pts.append(points[n - 1])
		return out_pts

	func bez(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps: int = 20) -> PackedVector2Array:
		var out_pts := PackedVector2Array()
		for i in range(steps + 1):
			var t: float = float(i) / float(steps)
			var u: float = 1.0 - t
			out_pts.append(p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t))
		return out_pts

	func ellipse_pts(center: Vector2, rx: float, ry: float, rot: float = 0.0, seg: int = 44, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
		var out_pts := PackedVector2Array()
		for i in range(seg + 1):
			var a: float = lerpf(a0, a1, float(i) / float(seg))
			out_pts.append(center + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
		if absf(a1 - a0 - TAU) < 0.001 and out_pts.size() > 1:
			out_pts.remove_at(out_pts.size() - 1)
		return out_pts

	func rrect_pts(center: Vector2, rw: float, rh: float, rad: float, rot: float = 0.0, seg: int = 7) -> PackedVector2Array:
		var hx: float = rw * 0.5
		var hy: float = rh * 0.5
		var r: float = minf(rad, minf(hx, hy) * 0.95)
		var out_pts := PackedVector2Array()
		var centers: Array[Vector2] = [
			Vector2(hx - r, -hy + r), Vector2(hx - r, hy - r),
			Vector2(-hx + r, hy - r), Vector2(-hx + r, -hy + r)]
		for k in range(4):
			var base_a: float = -PI * 0.5 + float(k) * PI * 0.5
			for j in range(seg + 1):
				var a: float = base_a + PI * 0.5 * float(j) / float(seg)
				var v: Vector2 = centers[k] + Vector2(cos(a), sin(a)) * r
				out_pts.append(center + v.rotated(rot))
		return out_pts

	func star_pts(center: Vector2, ro: float, ri: float, rot: float = -PI * 0.5, points_count: int = 5) -> PackedVector2Array:
		var out_pts := PackedVector2Array()
		for k in range(points_count * 2):
			var a: float = rot + PI * float(k) / float(points_count)
			var r: float = ro if k % 2 == 0 else ri
			out_pts.append(center + Vector2(cos(a), sin(a)) * r)
		return out_pts

	func xform(local_pts: PackedVector2Array, origin: Vector2, rot: float, sc: Vector2, flip_y: float = 1.0) -> PackedVector2Array:
		var out_pts := PackedVector2Array()
		for v in local_pts:
			out_pts.append(origin + Vector2(v.x * sc.x, v.y * sc.y * flip_y).rotated(rot))
		return out_pts

	func inside_poly(poly_pts: PackedVector2Array, pt: Vector2) -> bool:
		var inside_now: bool = false
		var n: int = poly_pts.size()
		if n < 3:
			return false
		var j: int = n - 1
		for i in range(n):
			var pi: Vector2 = poly_pts[i]
			var pj: Vector2 = poly_pts[j]
			if ((pi.y > pt.y) != (pj.y > pt.y)) and (pt.x < (pj.x - pi.x) * (pt.y - pi.y) / (pj.y - pi.y + 0.000001) + pi.x):
				inside_now = not inside_now
			j = i
		return inside_now

	func fill_poly_raw(pts: PackedVector2Array, hex: String, alpha: float = 1.0, grain: float = 0.06, shade: float = 0.06) -> void:
		var n: int = pts.size()
		if n < 3 or alpha <= 0.0:
			return
		var base := c(hex)
		var top_col: Color = base.lightened(shade)
		var bot_col: Color = base.darkened(shade * 1.15)
		var min_y: float = 1e20
		var max_y: float = -1e20
		for p in pts:
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
		var y0: int = maxi(0, int(floor(min_y)))
		var y1: int = mini(h - 1, int(ceil(max_y)))
		var span: float = maxf(1.0, max_y - min_y)
		for py in range(y0, y1 + 1):
			var yc: float = float(py) + 0.5
			var xs: Array[float] = []
			for i in range(n):
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[(i + 1) % n]
				if (a.y <= yc and b.y > yc) or (b.y <= yc and a.y > yc):
					var t: float = (yc - a.y) / (b.y - a.y)
					xs.append(a.x + (b.x - a.x) * t)
			xs.sort()
			var k: int = 0
			var row_col: Color = top_col.lerp(bot_col, clampf((yc - min_y) / span, 0.0, 1.0))
			while k + 1 < xs.size():
				var xa: int = maxi(0, int(ceil(xs[k])))
				var xb: int = mini(w - 1, int(ceil(xs[k + 1])) - 1)
				for px in range(xa, xb + 1):
					var g: float = 1.0 - grain + grain * 2.0 * hash01(px, py, 91)
					var rc := Color(row_col.r * g, row_col.g * g, row_col.b * g, 1.0)
					blend_px(px, py, rc, alpha)
				k += 2

	func poly(pts: PackedVector2Array, fill_hex: String, lw: float = 3.2, line_hex: String = INK, alpha: float = 1.0, line_alpha: float = 0.88, shade: float = 0.07, grain: float = 0.06, smooth: bool = false) -> void:
		if pts.size() < 3:
			return
		var shape: PackedVector2Array = catmull(pts, true, 8) if smooth else pts
		if fill_hex != "":
			fill_poly_raw(shape, fill_hex, alpha, grain, shade)
		if lw > 0.0:
			stroke(shape, lw, line_hex, line_alpha, 0, 0.1, 0.38, true)

	func ellipse(cx: float, cy: float, rx: float, ry: float, fill_hex: String, rot: float = 0.0, lw: float = 3.2, line_hex: String = INK, alpha: float = 1.0, shade: float = 0.1, grain: float = 0.05) -> void:
		var crx: float = maxf(1.0, rx)
		var cry: float = maxf(1.0, ry)
		if fill_hex != "" and alpha > 0.0:
			var reach: float = maxf(crx, cry) + 2.0
			var x0: int = maxi(0, int(floor(cx - reach)))
			var x1: int = mini(w - 1, int(ceil(cx + reach)))
			var y0: int = maxi(0, int(floor(cy - reach)))
			var y1: int = mini(h - 1, int(ceil(cy + reach)))
			var cs: float = cos(rot)
			var sn: float = sin(rot)
			var base := c(fill_hex)
			var hi: Color = base.lightened(shade)
			var lo: Color = base.darkened(shade)
			for py in range(y0, y1 + 1):
				var dy: float = float(py) + 0.5 - cy
				for px in range(x0, x1 + 1):
					var dx: float = float(px) + 0.5 - cx
					var lx: float = (dx * cs + dy * sn) / crx
					var ly: float = (-dx * sn + dy * cs) / cry
					var d: float = sqrt(lx * lx + ly * ly)
					var cov: float = clampf((1.0 - d) * minf(crx, cry) * 1.2, 0.0, 1.0)
					if cov <= 0.0:
						continue
					var t: float = clampf(0.5 + ly * 0.42 + lx * 0.2, 0.0, 1.0)
					var col: Color = hi.lerp(lo, t)
					var g: float = 1.0 - grain + grain * 2.0 * hash01(px >> 1, py, 33)
					blend_px(px, py, Color(col.r * g, col.g * g, col.b * g, 1.0), alpha * cov)
		if lw > 0.0:
			stroke(ellipse_pts(Vector2(cx, cy), crx, cry, rot, 48), lw, line_hex, alpha * 0.95, 0, 0.06, 0.32, true)

	func wash(cx: float, cy: float, rx: float, ry: float, hex: String, alpha: float, seed_v: int = 1) -> void:
		var col := c(hex)
		var x0: int = maxi(0, int(floor(cx - rx)))
		var x1: int = mini(w - 1, int(ceil(cx + rx)))
		var y0: int = maxi(0, int(floor(cy - ry)))
		var y1: int = mini(h - 1, int(ceil(cy + ry)))
		for py in range(y0, y1 + 1):
			var dy: float = (float(py) - cy) / maxf(1.0, ry)
			for px in range(x0, x1 + 1):
				var dx: float = (float(px) - cx) / maxf(1.0, rx)
				var d2: float = dx * dx + dy * dy
				if d2 >= 1.0:
					continue
				var fall: float = pow(1.0 - d2, 1.55)
				var n: float = 0.86 + 0.28 * hash01(px >> 2, py >> 2, seed_v)
				blend_px(px, py, col, alpha * fall * n)

	func soft_rect(x0: float, y0: float, x1: float, y1: float, hex: String, alpha: float, feather: float, seed_v: int) -> void:
		var col := c(hex)
		var ix0: int = maxi(0, int(floor(x0 - feather - 12.0)))
		var ix1: int = mini(w - 1, int(ceil(x1 + feather + 12.0)))
		var iy0: int = maxi(0, int(floor(y0 - feather - 12.0)))
		var iy1: int = mini(h - 1, int(ceil(y1 + feather + 12.0)))
		var cx: float = (x0 + x1) * 0.5
		var cy: float = (y0 + y1) * 0.5
		var hx: float = (x1 - x0) * 0.5
		var hy: float = (y1 - y0) * 0.5
		for py in range(iy0, iy1 + 1):
			var wy: float = sin(float(py) * 0.043 + float(seed_v)) * 3.2 + sin(float(py) * 0.13) * 1.4
			for px in range(ix0, ix1 + 1):
				var wx: float = sin(float(px) * 0.039 + float(seed_v) * 1.7) * 3.0
				var qx: float = absf(float(px) + wx - cx) - (hx - 10.0)
				var qy: float = absf(float(py) + wy - cy) - (hy - 10.0)
				var sd: float = sqrt(maxf(qx, 0.0) * maxf(qx, 0.0) + maxf(qy, 0.0) * maxf(qy, 0.0)) + minf(maxf(qx, qy), 0.0) - 10.0
				var t: float = clampf(0.5 - sd / maxf(4.0, feather), 0.0, 1.0)
				var smooth_t: float = t * t * (3.0 - 2.0 * t)
				if smooth_t <= 0.0:
					continue
				var n: float = 0.93 + 0.14 * hash01(px >> 2, py >> 1, seed_v + 9)
				blend_px(px, py, col, alpha * smooth_t * n)

	func stroke_in(pts: PackedVector2Array, clip_pts: PackedVector2Array, width_px: float, hex: String, alpha: float) -> void:
		var run := PackedVector2Array()
		for p in pts:
			if inside_poly(clip_pts, p):
				run.append(p)
			else:
				if run.size() >= 3:
					stroke(run, width_px, hex, alpha, 1, 0.2, 0.2, false)
				run.clear()
		if run.size() >= 3:
			stroke(run, width_px, hex, alpha, 1, 0.2, 0.2, false)

	func limb(ctrl: PackedVector2Array, r0: float, r1: float, fill_hex: String, lw: float = 3.2, line_hex: String = INK) -> void:
		if ctrl.size() < 2:
			return
		var samples: PackedVector2Array = catmull(ctrl, false, 7) if ctrl.size() >= 3 else _line_samples(ctrl[0], ctrl[ctrl.size() - 1], 14)
		var n: int = samples.size()
		var lefts := PackedVector2Array()
		var rights := PackedVector2Array()
		for i in range(n):
			var prev_p: Vector2 = samples[maxi(0, i - 1)]
			var next_p: Vector2 = samples[mini(n - 1, i + 1)]
			var dir: Vector2 = (next_p - prev_p).normalized()
			if dir.length_squared() < 0.01:
				dir = Vector2.RIGHT
			var normal := Vector2(-dir.y, dir.x)
			var w_now: float = lerpf(r0, r1, float(i) / float(maxi(1, n - 1)))
			lefts.append(samples[i] + normal * w_now)
			rights.append(samples[i] - normal * w_now)
		var outline := PackedVector2Array()
		for p in lefts:
			outline.append(p)
		var end_dir: Vector2 = (samples[n - 1] - samples[maxi(0, n - 3)]).normalized()
		var end_n := Vector2(-end_dir.y, end_dir.x)
		var end_r: float = r1
		for k in range(1, 8):
			var a: float = end_n.angle() - PI * (float(k) / 8.0)
			outline.append(samples[n - 1] + Vector2(cos(a), sin(a)) * end_r)
		for i in range(n - 1, -1, -1):
			outline.append(rights[i])
		var start_dir: Vector2 = (samples[mini(n - 1, 2)] - samples[0]).normalized()
		var start_n := Vector2(-start_dir.y, start_dir.x)
		for k in range(1, 8):
			var a: float = start_n.angle() + PI * (1.0 - float(k) / 8.0)
			outline.append(samples[0] + Vector2(cos(a), sin(a)) * r0)
		poly(outline, fill_hex, lw, line_hex, 1.0, 0.88, 0.08, 0.06, false)

	static func _line_samples(a: Vector2, b: Vector2, count: int) -> PackedVector2Array:
		var out_pts := PackedVector2Array()
		for i in range(count + 1):
			out_pts.append(a.lerp(b, float(i) / float(count)))
		return out_pts

	func binding_gutter() -> void:
		var mid: int = int(w / 2)
		var brown := c("5e463b")
		var cream_col := c("fff8e8")
		for py in range(h):
			for px in range(mid - 64, mid + 65):
				if px < 0 or px >= w:
					continue
				var dx: float = float(px - mid)
				var broad: float = exp(-pow(dx / 35.0, 2.0)) * 0.17
				var crease: float = exp(-pow((dx + 0.8) / 4.2, 2.0)) * 0.13
				var a: float = (broad + crease) * (0.95 + 0.1 * hash01(px, py >> 2, 401))
				blend_px(px, py, brown, a)
				var ridge: float = exp(-pow((dx - 8.0) / 6.5, 2.0)) * 0.14
				blend_px(px, py, cream_col, ridge)

	# ---------- 场景：跨页 0（冬夜） ----------

	func night_left() -> void:
		soft_rect(-8.0, 6.0, 518.0, 462.0, "858ca6", 0.94, 30.0, 3)
		wash(78.0, 285.0, 230.0, 225.0, "f6c678", 0.34, 11)
		wash(205.0, 170.0, 210.0, 170.0, "9cc3ee", 0.2, 12)
		soft_rect(-12.0, 438.0, 522.0, 656.0, "b98963", 0.95, 24.0, 5)
		_floor_planks(448.0, "8b6147")

		_window(Vector2(190.0, 169.0), 236.0, 238.0, true)

		# 床头灯与圆木小柜，只作暖色衬托。
		ellipse(42.0, 434.0, 56.0, 13.0, "6b4b3d", 0.0, 0.0, INK, 0.22)
		poly(rrect_pts(Vector2(38.0, 398.0), 66.0, 70.0, 9.0), WOOD, 3.0, WOOD_DARK, 0.96)
		ellipse(38.0, 363.0, 42.0, 10.0, WOOD_LIGHT, 0.0, 2.6, WOOD_DARK)
		limb(PackedVector2Array([Vector2(38.0, 360.0), Vector2(38.0, 318.0)]), 4.0, 4.0, "b7824e", 2.2)
		poly(PackedVector2Array([Vector2(15.0, 323.0), Vector2(24.0, 283.0), Vector2(53.0, 283.0), Vector2(63.0, 323.0)]), "f4cc79", 2.8, "9b6a3d", 0.98, 0.8, 0.08, 0.08, true)
		wash(39.0, 310.0, 92.0, 85.0, "ffe3a0", 0.24, 21)

		# 木床、床头板与软枕。
		poly(rrect_pts(Vector2(430.0, 300.0), 102.0, 322.0, 38.0, -0.04), WOOD, 4.0, WOOD_DARK, 0.98, 0.85, 0.12)
		poly(rrect_pts(Vector2(430.0, 300.0), 68.0, 260.0, 28.0, -0.04), WOOD_LIGHT, 2.6, WOOD_DARK, 0.72, 0.45, 0.1)
		ellipse(278.0, 554.0, 238.0, 32.0, "5d453c", 0.0, 0.0, INK, 0.22)
		poly(PackedVector2Array([Vector2(24.0, 458.0), Vector2(486.0, 450.0), Vector2(492.0, 536.0), Vector2(28.0, 548.0)]), WOOD, 3.8, WOOD_DARK, 0.98, 0.85, 0.1, 0.08, true)
		poly(PackedVector2Array([Vector2(30.0, 300.0), Vector2(468.0, 298.0), Vector2(486.0, 470.0), Vector2(22.0, 478.0)]), "ead9bd", 3.2, INK_SOFT, 1.0, 0.65, 0.08, 0.05, true)
		poly(catmull(PackedVector2Array([Vector2(292.0, 242.0), Vector2(368.0, 224.0), Vector2(452.0, 250.0), Vector2(464.0, 306.0), Vector2(388.0, 326.0), Vector2(286.0, 306.0)]), true, 7), "f8ecd2", 3.2, INK_SOFT, 1.0, 0.62, 0.06, 0.05)

		# 光脚小腿先画，蓝被子随后压住腿根，清楚表现“刚钻进去”。
		limb(PackedVector2Array([Vector2(270.0, 446.0), Vector2(206.0, 462.0), Vector2(140.0, 478.0)]), 22.0, 18.0, BEAR, 3.4)
		bear_paw(Vector2(119.0, 483.0), 34.0, 24.0, -0.18, true)
		limb(PackedVector2Array([Vector2(292.0, 486.0), Vector2(232.0, 522.0), Vector2(178.0, 544.0)]), 24.0, 19.0, BEAR_LIGHT, 3.4)
		bear_paw(Vector2(154.0, 551.0), 38.0, 26.0, -0.32, true)
		ellipse(130.0, 512.0, 52.0, 11.0, "5d453c", -0.1, 0.0, INK, 0.16)
		ellipse(165.0, 580.0, 56.0, 11.0, "5d453c", -0.1, 0.0, INK, 0.15)

		# 睡衣肩胸与举到脸边揉眼的袖子。
		poly(PackedVector2Array([Vector2(278.0, 300.0), Vector2(356.0, 286.0), Vector2(414.0, 320.0), Vector2(404.0, 374.0), Vector2(272.0, 370.0)]), CREAM, 3.2, INK_SOFT, 1.0, 0.75, 0.05, 0.06, true)
		limb(PackedVector2Array([Vector2(402.0, 332.0), Vector2(432.0, 292.0), Vector2(431.0, 258.0)]), 20.0, 17.0, CREAM, 3.0, INK_SOFT)
		bear_paw(Vector2(429.0, 246.0), 21.0, 19.0, 0.3, false)

		bear_head(Vector2(355.0, 232.0), 72.0, 0.1, "sleepy", Vector2(-0.25, 0.3))

		# 星星蓝被子大弧线鼓起，脚端偏左留下露腿开口。
		var quilt := catmull(PackedVector2Array([
			Vector2(266.0, 314.0), Vector2(334.0, 300.0), Vector2(418.0, 314.0),
			Vector2(476.0, 358.0), Vector2(492.0, 448.0), Vector2(478.0, 526.0),
			Vector2(386.0, 548.0), Vector2(294.0, 540.0), Vector2(236.0, 520.0),
			Vector2(224.0, 492.0), Vector2(252.0, 446.0), Vector2(264.0, 386.0)]), true, 8)
		quilt_starry(quilt, PackedVector2Array([
			Vector2(260.0, 314.0), Vector2(336.0, 299.0), Vector2(422.0, 314.0), Vector2(482.0, 362.0)]), 61)

		# 搭在被子折边上的小熊爪，增强刚躺下还没睡着的神气。
		limb(PackedVector2Array([Vector2(305.0, 322.0), Vector2(294.0, 348.0), Vector2(282.0, 362.0)]), 19.0, 16.0, CREAM, 3.0, INK_SOFT)
		bear_paw(Vector2(278.0, 366.0), 23.0, 19.0, -0.15, false)
		stroke(bez(Vector2(226.0, 492.0), Vector2(236.0, 512.0), Vector2(248.0, 518.0), Vector2(262.0, 521.0), 12), 4.0, BLUE_LIGHT, 0.7, 1)

	func night_right() -> void:
		soft_rect(508.0, 8.0, 1034.0, 436.0, "8b91ab", 0.94, 30.0, 23)
		wash(545.0, 320.0, 150.0, 210.0, "f5cb83", 0.22, 25)
		soft_rect(504.0, 424.0, 1034.0, 656.0, "bd8d67", 0.96, 24.0, 26)
		_floor_planks(432.0, "8b6147")

		# 右侧门洞与昏暗走廊，小赤狐稍后从门框后探出。
		soft_rect(926.0, 58.0, 1042.0, 584.0, "66515f", 0.96, 10.0, 31)
		wash(964.0, 380.0, 90.0, 190.0, "a77764", 0.16, 32)

		# 大床与鼓起的蓝被窝，几乎占满整页。
		poly(PackedVector2Array([Vector2(508.0, 488.0), Vector2(922.0, 486.0), Vector2(926.0, 558.0), Vector2(506.0, 564.0)]), WOOD, 3.8, WOOD_DARK, 0.98, 0.86, 0.1, 0.07, true)
		ellipse(730.0, 566.0, 210.0, 24.0, "5e4438", 0.0, 0.0, INK, 0.22)
		poly(catmull(PackedVector2Array([Vector2(518.0, 256.0), Vector2(612.0, 226.0), Vector2(696.0, 250.0), Vector2(700.0, 322.0), Vector2(522.0, 330.0)]), true, 7), "f7ebd1", 3.0, INK_SOFT, 1.0, 0.6, 0.06, 0.05)

		# 被窝里的小熊只露出两只圆耳朵，脸完全藏在蓝被下。
		bear_ear(Vector2(728.0, 226.0), 30.0, -0.24)
		bear_ear(Vector2(815.0, 222.0), 31.0, 0.2)
		var quilt := catmull(PackedVector2Array([
			Vector2(496.0, 294.0), Vector2(578.0, 272.0), Vector2(666.0, 252.0),
			Vector2(726.0, 240.0), Vector2(774.0, 236.0), Vector2(826.0, 240.0),
			Vector2(882.0, 266.0), Vector2(922.0, 322.0), Vector2(928.0, 486.0),
			Vector2(828.0, 516.0), Vector2(684.0, 518.0), Vector2(564.0, 508.0),
			Vector2(502.0, 476.0)]), true, 8)
		quilt_starry(quilt, PackedVector2Array([
			Vector2(506.0, 292.0), Vector2(650.0, 254.0), Vector2(770.0, 236.0),
			Vector2(874.0, 262.0), Vector2(920.0, 320.0)]), 83)
		# 被面捏出耳朵下方的小起伏，强化藏猫猫轮廓。
		stroke(bez(Vector2(720.0, 270.0), Vector2(748.0, 250.0), Vector2(794.0, 248.0), Vector2(826.0, 268.0), 18), 5.0, BLUE_DARK, 0.38, 1)
		stroke(bez(Vector2(728.0, 264.0), Vector2(754.0, 248.0), Vector2(792.0, 246.0), Vector2(818.0, 262.0), 16), 2.6, BLUE_LIGHT, 0.65, 1)

		# 奶油色编织地毯只衬出唯一一只醒目的蓝拖鞋。
		ellipse(690.0, 558.0, 152.0, 56.0, "eadbc0", 0.04, 2.8, "b49a7b", 0.96, 0.05, 0.06)
		stroke(ellipse_pts(Vector2(690.0, 558.0), 130.0, 42.0, 0.04, 56), 2.2, "d4bfa0", 0.55, 1, 0.1, 0.6, true)
		stroke(ellipse_pts(Vector2(690.0, 558.0), 108.0, 31.0, 0.04, 52), 1.8, "d4bfa0", 0.4, 1, 0.1, 0.6, true)
		ellipse(662.0, 566.0, 84.0, 24.0, "6b5142", -0.22, 0.0, INK, 0.24)
		slipper_side(Vector2(668.0, 548.0), 1.5, -0.24, 1.0)
		# 刚掉下来的两道轻铅笔弧线。
		stroke(bez(Vector2(590.0, 500.0), Vector2(582.0, 510.0), Vector2(580.0, 518.0), Vector2(582.0, 526.0), 8), 2.4, INK_SOFT, 0.45, 0)
		stroke(bez(Vector2(576.0, 506.0), Vector2(569.0, 516.0), Vector2(569.0, 524.0), Vector2(572.0, 531.0), 8), 2.0, INK_SOFT, 0.38, 0)

		# 先画门后的小狐狸，再用门框盖住右半边，形成真正“探头”。
		fox_tail(PackedVector2Array([Vector2(1004.0, 480.0), Vector2(988.0, 526.0), Vector2(950.0, 532.0), Vector2(934.0, 512.0)]), 22.0, 14.0)
		fox_torso(Vector2(990.0, 448.0), 88.0, 112.0, -0.12)
		fox_head(Vector2(918.0, 336.0), 60.0, 0.22, "peek", Vector2(-0.55, 0.42))
		# 另一只蓝星星拖鞋藏在赤狐背后：鞋身与大半个手掌被门框挡住，只露右侧一截蓝鞋尖和手。
		slipper_side(Vector2(978.0, 444.0), 0.76, -0.12, 1.0)
		fox_paw(Vector2(998.0, 420.0), 16.0, 13.0, 0.2)
		poly(rrect_pts(Vector2(970.0, 322.0), 34.0, 524.0, 4.0), WOOD, 3.6, WOOD_DARK, 1.0, 0.9, 0.08)
		stroke(PackedVector2Array([Vector2(960.0, 80.0), Vector2(959.0, 564.0)]), 3.0, WOOD_LIGHT, 0.55, 1)
		bear_like_fox_grip(Vector2(954.0, 404.0), -0.15)

	# ---------- 场景：跨页 1（第二天清晨与节庆） ----------

	func morning_left() -> void:
		soft_rect(0.0, 6.0, 518.0, 350.0, "f0dfc2", 0.95, 28.0, 44)
		wash(138.0, 158.0, 250.0, 215.0, "fff0b8", 0.36, 45)
		soft_rect(-10.0, 336.0, 524.0, 658.0, "cc9d6f", 0.96, 22.0, 46)
		_floor_planks(348.0, "9f704c")
		poly(PackedVector2Array([Vector2(-6.0, 334.0), Vector2(518.0, 338.0), Vector2(518.0, 350.0), Vector2(-6.0, 346.0)]), "e7cda7", 1.8, "b28b63", 0.9, 0.6, 0.03, 0.04)
		# 清晨斜照进屋的暖光落在空地板上。
		poly(PackedVector2Array([Vector2(226.0, 350.0), Vector2(314.0, 350.0), Vector2(468.0, 636.0), Vector2(330.0, 636.0)]), "f7d894", 0.0, INK, 0.2, 0.0, 0.0, 0.04, false)

		_window(Vector2(88.0, 136.0), 152.0, 198.0, false)

		# 床沿与昨晚掀开的星星蓝被子，和第一跨页呼应。
		poly(rrect_pts(Vector2(68.0, 316.0), 168.0, 86.0, 18.0), WOOD, 3.8, WOOD_DARK, 0.98, 0.86, 0.1)
		poly(catmull(PackedVector2Array([Vector2(-10.0, 274.0), Vector2(48.0, 260.0), Vector2(112.0, 274.0), Vector2(122.0, 312.0), Vector2(-10.0, 316.0)]), true, 7), "f8ecd3", 2.8, INK_SOFT, 1.0, 0.6, 0.06)
		var tossed := catmull(PackedVector2Array([
			Vector2(-12.0, 302.0), Vector2(46.0, 294.0), Vector2(96.0, 310.0),
			Vector2(110.0, 356.0), Vector2(88.0, 416.0), Vector2(36.0, 428.0),
			Vector2(-12.0, 418.0)]), true, 8)
		quilt_starry(tossed, PackedVector2Array([Vector2(-8.0, 302.0), Vector2(48.0, 294.0), Vector2(98.0, 312.0)]), 101)

		# 后排木地板上一排整齐的不同颜色鞋子，全部避开前景人物与耳朵。
		var shoe_cols: Array[String] = ["c94d43", "e0ad3e", "6b9c78", "8d668f"]
		var styles: Array[String] = ["boot", "buckle", "fuzzy", "strap"]
		for i in range(4):
			var cx: float = 220.0 + float(i) * 82.0
			var cy: float = 374.0 + float(i) * 2.0
			var ang: float = -0.06
			ellipse(cx, cy + 20.0, 31.0, 9.0, "6e4d38", ang, 0.0, INK, 0.2)
			floor_shoe(Vector2(cx - 15.0, cy), 28.0, 50.0, ang, shoe_cols[i], styles[i])
			floor_shoe(Vector2(cx + 15.0, cy + 1.0), 28.0, 50.0, ang, shoe_cols[i], styles[i])

		# 小熊坐在小木凳上，裸脚悬在拖鞋上方，捂嘴看赤狐悄悄摆鞋。
		bear_seated_body()
		# 狐狸的大尾巴先画在身体后面，向右下方舒展。
		fox_tail(PackedVector2Array([Vector2(352.0, 560.0), Vector2(412.0, 592.0), Vector2(468.0, 582.0), Vector2(486.0, 548.0)]), 27.0, 17.0)
		fox_torso(Vector2(326.0, 548.0), 100.0, 112.0, -0.12)
		limb(PackedVector2Array([Vector2(342.0, 590.0), Vector2(360.0, 610.0)]), 15.0, 12.0, FOX, 2.8)
		ellipse(366.0, 612.0, 18.0, 10.0, FOX_DARK, 0.05, 2.4, INK)
		limb(PackedVector2Array([Vector2(294.0, 530.0), Vector2(242.0, 544.0), Vector2(184.0, 544.0)]), 15.0, 11.0, FOX, 2.9)
		fox_head(Vector2(308.0, 482.0), 50.0, 0.18, "sly", Vector2(-0.55, 0.45))

		# 两只蓝拖鞋并排摆在裸脚正下方，与后排鞋列同向。
		ellipse(154.0, 572.0, 36.0, 11.0, "6e4d38", 0.08, 0.0, INK, 0.22)
		ellipse(222.0, 578.0, 36.0, 11.0, "6e4d38", 0.08, 0.0, INK, 0.22)
		floor_slipper(Vector2(152.0, 552.0), 50.0, 82.0, -0.06)
		floor_slipper(Vector2(220.0, 558.0), 50.0, 82.0, -0.06)

		# 狐狸两只前爪分别扶正两只鞋跟，动作轻而专注。
		fox_paw(Vector2(168.0, 542.0), 16.0, 13.0, 0.35)
		limb(PackedVector2Array([Vector2(340.0, 548.0), Vector2(292.0, 574.0), Vector2(238.0, 560.0)]), 15.0, 11.0, FOX, 2.9)
		fox_paw(Vector2(226.0, 554.0), 16.0, 13.0, -0.2)

		# 踮脚轻放的细铅笔弧线。
		stroke(bez(Vector2(358.0, 628.0), Vector2(372.0, 631.0), Vector2(386.0, 630.0), Vector2(396.0, 626.0), 8), 2.0, INK_SOFT, 0.4, 0)

	func morning_right() -> void:
		soft_rect(506.0, 4.0, 1034.0, 398.0, "c4dfe7", 0.96, 32.0, 62)
		wash(830.0, 180.0, 270.0, 200.0, "fff1c9", 0.42, 63)
		pine_soft(Vector2(560.0, 290.0), 62.0, 146.0, "9dc0bf")
		pine_soft(Vector2(994.0, 296.0), 68.0, 158.0, "9dc0bf")
		soft_rect(506.0, 348.0, 1034.0, 392.0, "b98d69", 0.5, 10.0, 65)
		soft_rect(504.0, 376.0, 1034.0, 658.0, "f3efe4", 0.98, 28.0, 66)
		wash(890.0, 572.0, 160.0, 52.0, "b9cdd8", 0.34, 67)
		wash(684.0, 574.0, 120.0, 32.0, "b4c9d7", 0.32, 68)

		# 节庆彩旗成串迎风飘，红色灯笼不写任何字。
		bunting(Vector2(512.0, 30.0), Vector2(1020.0, 44.0), 50.0, 15)
		bunting(Vector2(534.0, 88.0), Vector2(1016.0, 104.0), 34.0, 12)
		lantern(Vector2(546.0, 142.0), 20.0)
		lantern(Vector2(988.0, 148.0), 20.0)

		# 笑眯眯赤狐在左旁加油，与蓝拖鞋上下错开。
		fox_tail(PackedVector2Array([Vector2(574.0, 446.0), Vector2(544.0, 482.0), Vector2(540.0, 506.0)]), 20.0, 13.0)
		fox_torso(Vector2(580.0, 440.0), 74.0, 98.0, 0.08)
		limb(PackedVector2Array([Vector2(568.0, 478.0), Vector2(564.0, 494.0)]), 12.0, 10.0, FOX, 2.6)
		limb(PackedVector2Array([Vector2(590.0, 478.0), Vector2(592.0, 494.0)]), 12.0, 10.0, FOX, 2.6)
		ellipse(562.0, 499.0, 15.0, 9.0, FOX_DARK, -0.1, 2.2, INK)
		ellipse(594.0, 499.0, 15.0, 9.0, FOX_DARK, 0.1, 2.2, INK)
		limb(PackedVector2Array([Vector2(552.0, 418.0), Vector2(536.0, 392.0), Vector2(538.0, 374.0)]), 12.0, 9.0, FOX, 2.6)
		fox_paw(Vector2(539.0, 370.0), 12.0, 11.0, 0.0)
		fox_head(Vector2(578.0, 334.0), 48.0, -0.06, "smile", Vector2(0.3, -0.2))
		limb(PackedVector2Array([Vector2(604.0, 418.0), Vector2(622.0, 392.0), Vector2(624.0, 374.0)]), 12.0, 9.0, FOX, 2.6)
		fox_paw(Vector2(625.0, 370.0), 12.0, 11.0, 0.2)

		# 两面大红色太鼓，上下错落排布在右侧，鼓面完全露出且不与拖鞋重叠。
		taiko(Vector2(944.0, 298.0), 62.0, 58.0, Vector2(18.0, -14.0))
		taiko(Vector2(884.0, 440.0), 86.0, 78.0, Vector2(36.0, -22.0))

		# 小熊兴奋奔来：上身前倾，红围巾在头顶上方迎风飞起。
		ribbon(PackedVector2Array([Vector2(648.0, 292.0), Vector2(618.0, 252.0), Vector2(588.0, 232.0), Vector2(566.0, 210.0)]), 12.0, 8.0, TAODAO, 2.6)

		# 两条奔跑的小腿与脚上两只醒目蓝拖鞋，均与鼓面留出干净间距。
		limb(PackedVector2Array([Vector2(660.0, 388.0), Vector2(646.0, 454.0), Vector2(660.0, 508.0)]), 23.0, 17.0, BEAR, 3.4)
		slipper_side(Vector2(650.0, 538.0), 1.05, 2.95, -1.0)
		limb(PackedVector2Array([Vector2(698.0, 394.0), Vector2(718.0, 442.0), Vector2(712.0, 464.0)]), 24.0, 18.0, BEAR, 3.4)
		slipper_side(Vector2(726.0, 494.0), 1.06, 0.24, 1.0)

		# 举起的双臂与两只红鼓槌，手腕动态朝向红鼓。
		limb(PackedVector2Array([Vector2(638.0, 312.0), Vector2(618.0, 262.0), Vector2(626.0, 208.0)]), 20.0, 15.0, CREAM, 3.2, INK_SOFT)
		drumstick(Vector2(624.0, 214.0), Vector2(612.0, 110.0))
		bear_paw(Vector2(625.0, 200.0), 19.0, 17.0, -0.2, false)

		limb(PackedVector2Array([Vector2(722.0, 312.0), Vector2(764.0, 264.0), Vector2(778.0, 208.0)]), 20.0, 15.0, CREAM, 3.2, INK_SOFT)
		drumstick(Vector2(776.0, 216.0), Vector2(842.0, 124.0))
		bear_paw(Vector2(779.0, 200.0), 19.0, 17.0, 0.3, false)

		# 圆润毛衣身体与围巾领口。
		poly(PackedVector2Array([
			Vector2(642.0, 296.0), Vector2(690.0, 280.0), Vector2(732.0, 308.0),
			Vector2(734.0, 368.0), Vector2(706.0, 404.0), Vector2(658.0, 398.0),
			Vector2(634.0, 360.0)]), CREAM, 3.6, INK_SOFT, 1.0, 0.85, 0.08, 0.07, true)
		for i in range(4):
			var yy: float = 326.0 + float(i) * 15.0
			stroke(PackedVector2Array([Vector2(646.0, yy), Vector2(716.0, yy + 4.0)]), 1.8, "d8bf96", 0.55, 1, 0.1, 0.5)
		stroke(bez(Vector2(636.0, 296.0), Vector2(660.0, 316.0), Vector2(702.0, 320.0), Vector2(728.0, 302.0), 16), 15.0, TAODAO, 0.95, 1, 0.05, 0.4)
		stroke(bez(Vector2(638.0, 291.0), Vector2(664.0, 310.0), Vector2(702.0, 314.0), Vector2(724.0, 297.0), 16), 3.0, "ef7b68", 0.7, 1)

		bear_head(Vector2(680.0, 212.0), 70.0, 0.1, "joy", Vector2(0.48, -0.15))

		# 奔跑速度线、鼓点飞溅的小彩纸与雪粉（无文字无标志）。
		stroke(bez(Vector2(598.0, 548.0), Vector2(586.0, 554.0), Vector2(576.0, 562.0), Vector2(570.0, 570.0), 8), 2.8, INK_SOFT, 0.5, 0)
		stroke(bez(Vector2(604.0, 530.0), Vector2(592.0, 536.0), Vector2(582.0, 542.0), Vector2(576.0, 550.0), 8), 2.4, INK_SOFT, 0.45, 0)
		stroke(bez(Vector2(594.0, 142.0), Vector2(602.0, 128.0), Vector2(606.0, 114.0), Vector2(608.0, 100.0), 8), 2.4, "b6493f", 0.45, 1)
		stroke(bez(Vector2(854.0, 158.0), Vector2(868.0, 144.0), Vector2(878.0, 130.0), Vector2(882.0, 116.0), 10), 2.6, "b6493f", 0.5, 1)
		_confetti()

	# ---------- 共享部件 ----------

	func _floor_planks(y_start: float, line_hex: String) -> void:
		for i in range(4):
			var yy: float = y_start + float(i) * 44.0
			if yy < 632.0:
				stroke(PackedVector2Array([Vector2(-4.0, yy), Vector2(516.0, yy + 4.0)]), 2.0, line_hex, 0.32, 1, 0.1, 0.8)
				stroke(PackedVector2Array([Vector2(516.0, yy), Vector2(1028.0, yy - 2.0)]), 2.0, line_hex, 0.32, 1, 0.1, 0.8)
		# 小面积板缝，不画过密网格。
		for j in range(7):
			var xx: float = 46.0 + float(j) * 151.0
			var yy2: float = y_start + float(j % 3) * 42.0
			stroke(PackedVector2Array([Vector2(xx, yy2), Vector2(xx - 4.0, yy2 + 24.0)]), 1.8, line_hex, 0.24, 1)

	func _window(center: Vector2, ww: float, hh: float, night: bool) -> void:
		ellipse(center.x + 4.0, center.y + hh * 0.5 + 12.0, ww * 0.56, 14.0, "4d3c38", 0.0, 0.0, INK, 0.18)
		poly(rrect_pts(center, ww + 26.0, hh + 26.0, 28.0), WOOD, 3.8, WOOD_DARK, 1.0, 0.88, 0.1)
		var glass_rect := rrect_pts(center, ww, hh, 20.0)
		poly(glass_rect, "20365f" if night else "bfe0e8", 2.6, WOOD_DARK, 1.0, 0.8, 0.1, 0.05)
		# 窗景雪丘与远松都限制在玻璃框内。
		for i in range(24 if night else 14):
			var sx: float = center.x - ww * 0.42 + float((i * 53) % int(ww * 0.84))
			var sy: float = center.y - hh * 0.4 + float((i * 37) % int(hh * 0.66))
			var sr: float = 2.2 + float(i % 3) * 1.1
			ellipse(sx, sy, sr, sr, "eef5ff" if night else "ffffff", 0.0, 0.0, INK, 0.86 if night else 0.7)
		if night:
			ellipse(center.x + ww * 0.27, center.y - hh * 0.26, 20.0, 20.0, "f7e7ae", 0.0, 0.0, INK, 0.95, 0.02)
			ellipse(center.x + ww * 0.27 + 8.0, center.y - hh * 0.26 - 5.0, 18.0, 18.0, "223a65", 0.0, 0.0, INK, 1.0, 0.0, 0.01)
			for s in range(5):
				var st := Vector2(center.x - ww * 0.3 + float(s) * 34.0, center.y - hh * 0.34 + float(s % 2) * 24.0)
				poly(star_pts(st, 5.5, 2.2, -0.4, 4), "f6e7b0", 0.0, INK, 0.85, 0.0, 0.0, 0.02)
		else:
			wash(center.x - ww * 0.18, center.y - hh * 0.2, ww * 0.45, hh * 0.36, "fff4c8", 0.65, 77)
		# 雪丘
		var hill := PackedVector2Array([
			Vector2(center.x - ww * 0.5, center.y + hh * 0.24),
			Vector2(center.x - ww * 0.2, center.y + hh * 0.14),
			Vector2(center.x + ww * 0.1, center.y + hh * 0.2),
			Vector2(center.x + ww * 0.36, center.y + hh * 0.12),
			Vector2(center.x + ww * 0.5, center.y + hh * 0.2),
			Vector2(center.x + ww * 0.5, center.y + hh * 0.5),
			Vector2(center.x - ww * 0.5, center.y + hh * 0.5)])
		poly(hill, "d9e7f2" if night else "f8f7f0", 0.0, INK, 0.92, 0.0, 0.03, 0.03, true)
		# 细木窗棂与积雪窗台
		poly(PackedVector2Array([Vector2(center.x - 5.0, center.y - hh * 0.5), Vector2(center.x + 5.0, center.y - hh * 0.5), Vector2(center.x + 5.0, center.y + hh * 0.5), Vector2(center.x - 5.0, center.y + hh * 0.5)]), WOOD_LIGHT, 2.0, WOOD_DARK, 1.0, 0.8)
		poly(PackedVector2Array([Vector2(center.x - ww * 0.5, center.y - 4.0), Vector2(center.x + ww * 0.5, center.y - 4.0), Vector2(center.x + ww * 0.5, center.y + 5.0), Vector2(center.x - ww * 0.5, center.y + 5.0)]), WOOD_LIGHT, 2.0, WOOD_DARK, 1.0, 0.8)
		poly(rrect_pts(Vector2(center.x, center.y + hh * 0.5 + 8.0), ww + 46.0, 20.0, 8.0), WOOD_LIGHT, 3.0, WOOD_DARK, 1.0, 0.85)
		stroke(bez(Vector2(center.x - ww * 0.44, center.y + hh * 0.5 + 1.0), Vector2(center.x - ww * 0.1, center.y + hh * 0.5 - 7.0), Vector2(center.x + ww * 0.2, center.y + hh * 0.5 - 4.0), Vector2(center.x + ww * 0.44, center.y + hh * 0.5 + 1.0), 18), 8.0, "f7f5ee", 0.92, 1, 0.1, 0.8)

	func pine_soft(base_pt: Vector2, pw: float, ph: float, hex: String) -> void:
		for tier in range(3):
			var t: float = float(tier) / 3.0
			var yy: float = base_pt.y - ph + float(tier) * ph * 0.27
			var half_w: float = pw * (0.32 + t * 0.42)
			poly(PackedVector2Array([
				Vector2(base_pt.x, yy - 8.0),
				Vector2(base_pt.x + half_w, yy + ph * 0.34),
				Vector2(base_pt.x - half_w, yy + ph * 0.34)]), hex, 0.0, INK, 0.7, 0.0, 0.05, 0.04, true)

	func lantern(center: Vector2, r: float) -> void:
		stroke(PackedVector2Array([Vector2(center.x, center.y - 48.0), Vector2(center.x, center.y - r * 0.85)]), 2.0, "7b4c3a", 0.65, 1)
		ellipse(center.x, center.y, r * 1.08, r * 0.92, "d8493c", 0.0, 2.4, "8f332d", 0.95, 0.12, 0.07)
		for off in [-0.48, 0.0, 0.48]:
			stroke(bez(center + Vector2(off * r, -r * 0.72), center + Vector2(off * r * 1.3, -r * 0.2), center + Vector2(off * r * 1.3, r * 0.2), center + Vector2(off * r, r * 0.72), 10), 1.6, "f08562", 0.45, 1)
		poly(rrect_pts(Vector2(center.x, center.y - r * 0.88), r * 0.75, 7.0, 2.0), "d8a34a", 1.8, "80582f")
		poly(rrect_pts(Vector2(center.x, center.y + r * 0.88), r * 0.75, 7.0, 2.0), "d8a34a", 1.8, "80582f")
		stroke(PackedVector2Array([Vector2(center.x, center.y + r), Vector2(center.x, center.y + r + 22.0)]), 3.0, "d8a34a", 0.85, 1)

	func bunting(p0: Vector2, p1: Vector2, sag: float, count: int) -> void:
		var cord := PackedVector2Array()
		for i in range(33):
			var t: float = float(i) / 32.0
			cord.append(p0.lerp(p1, t) + Vector2(0.0, sin(t * PI) * sag))
		stroke(cord, 2.6, "6f5345", 0.78, 1, 0.05, 0.5)
		var palette: Array[String] = ["d94c43", "e7b545", "5d9e97", "4f8fd0", "e37f68", "f3dfb4"]
		for i in range(count):
			var t0: float = (float(i) + 0.15) / float(count)
			var t1: float = (float(i) + 0.86) / float(count)
			var a: Vector2 = p0.lerp(p1, t0) + Vector2(0.0, sin(t0 * PI) * sag)
			var b: Vector2 = p0.lerp(p1, t1) + Vector2(0.0, sin(t1 * PI) * sag)
			var tip: Vector2 = (a + b) * 0.5 + Vector2(14.0 + float(i % 3) * 4.0, 32.0 + float(i % 2) * 5.0)
			poly(PackedVector2Array([a, b, tip]), palette[i % palette.size()], 2.0, "7c5849", 0.96, 0.8, 0.06, 0.1, true)
			stroke(PackedVector2Array([a.lerp(b, 0.2), a.lerp(tip, 0.7)]), 1.5, "fff2d8", 0.42, 1)

	func _confetti() -> void:
		var cols: Array[String] = ["d94c43", "e8b94c", "5da39b", "5592d4"]
		for i in range(26):
			var x: float = 530.0 + float((i * 83) % 480)
			var y: float = 118.0 + float((i * 59) % 230)
			if x > 660.0 and x < 850.0 and y > 150.0:
				continue
			var r: float = float((i % 5) - 2) * 0.32
			poly(xform(PackedVector2Array([Vector2(-4, -2), Vector2(5, -3), Vector2(4, 3), Vector2(-5, 3)]), Vector2(x, y), r, Vector2.ONE), cols[i % 4], 0.0, INK, 0.85, 0.0, 0.04, 0.05)

	func ribbon(ctrl: PackedVector2Array, r0: float, r1: float, fill_hex: String, lw: float = 2.8) -> void:
		limb(ctrl, r0, r1, fill_hex, lw, INK)

	func bear_ear(center: Vector2, r: float, rot: float) -> void:
		ellipse(center.x, center.y, r, r * 1.03, BEAR, rot, 3.4, INK, 1.0, 0.12, 0.07)
		ellipse(center.x + r * 0.05, center.y + r * 0.12, r * 0.57, r * 0.58, "dfa078", rot, 2.0, "9a5c3d", 0.92, 0.05, 0.05)
		stroke(ellipse_pts(center + Vector2(-r * 0.1, -r * 0.12), r * 0.74, r * 0.72, rot, 24, -2.6, -1.2), 2.4, BEAR_LIGHT, 0.65, 1)

	func bear_paw(center: Vector2, rx: float, ry: float, rot: float, pads: bool) -> void:
		ellipse(center.x, center.y, rx, ry, BEAR, rot, 3.2, INK, 1.0, 0.11, 0.07)
		if pads:
			ellipse(center.x, center.y + ry * 0.14, rx * 0.52, ry * 0.46, "e4ad86", rot, 1.6, "b97b5c", 0.92, 0.03, 0.04)
			for i in range(3):
				var local := Vector2((float(i) - 1.0) * rx * 0.44, -ry * 0.46).rotated(rot)
				ellipse(center.x + local.x, center.y + local.y, rx * 0.15, ry * 0.16, "e4ad86", rot, 1.0, "b97b5c", 0.92, 0.02, 0.03)
		else:
			for i in range(2):
				var a: Vector2 = center + Vector2(rx * (0.25 + float(i) * 0.26), -ry * 0.25).rotated(rot)
				var b: Vector2 = center + Vector2(rx * (0.2 + float(i) * 0.26), ry * 0.22).rotated(rot)
				stroke(PackedVector2Array([a, a.lerp(b, 0.5) + Vector2(1.5, 0), b]), 1.8, BEAR_DARK, 0.65, 2, 0.25, 0.2)
		stroke(ellipse_pts(center + Vector2(-rx * 0.16, -ry * 0.2), rx * 0.62, ry * 0.54, rot, 16, -2.6, -1.5), 2.2, BEAR_LIGHT, 0.6, 1)

	func bear_head(center: Vector2, r: float, rot: float, mode: String, look: Vector2) -> void:
		var ear_l: Vector2 = center + Vector2(-r * 0.66, -r * 0.63).rotated(rot)
		var ear_r: Vector2 = center + Vector2(r * 0.66, -r * 0.63).rotated(rot)
		bear_ear(ear_l, r * 0.3, rot - 0.2)
		bear_ear(ear_r, r * 0.3, rot + 0.2)
		var local_shape := PackedVector2Array([
			Vector2(-0.62, -0.76), Vector2(-0.2, -0.93), Vector2(0.28, -0.91),
			Vector2(0.68, -0.72), Vector2(0.92, -0.28), Vector2(0.96, 0.24),
			Vector2(0.76, 0.68), Vector2(0.32, 0.93), Vector2(-0.22, 0.95),
			Vector2(-0.72, 0.74), Vector2(-0.95, 0.28), Vector2(-0.92, -0.3)])
		var outline: PackedVector2Array = xform(local_shape, center, rot, Vector2(r, r))
		poly(outline, BEAR, 4.0, INK, 1.0, 0.9, 0.12, 0.07, true)
		# 额头与两颊短蜡笔毛丝，避免光头圆形图标感。
		for k in range(5):
			var fx: float = (float(k) - 2.0) * r * 0.14
			var a: Vector2 = lp(center, fx, -0.74 * r, rot, 1.0)
			var b: Vector2 = lp(center, fx + r * 0.05, -0.61 * r, rot, 1.0)
			stroke(PackedVector2Array([a, b]), 2.0, BEAR_LIGHT, 0.65, 1, 0.35, 0.2)

		# 奶白嘴鼻区（眼睛上方留白，五官不挤在一起）
		var muzzle_p: Vector2 = lp(center, 0.02 * r, 0.35 * r, rot, 1.0)
		ellipse(muzzle_p.x, muzzle_p.y, r * 0.4, r * 0.27, MUZZLE, rot + 0.03, 2.2, "a56c48", 0.96, 0.06, 0.05)
		# 腮红水彩点染落在两侧脸颊上
		for side in [-1.0, 1.0]:
			var bp: Vector2 = lp(center, side * r * 0.61, 0.26 * r, rot, 1.0)
			wash(bp.x, bp.y, r * 0.2, r * 0.13, "e9867c", 0.42, int(center.x) + int(side * 13.0))

		# 眼睛与眉毛按情绪变化
		for side in [-1.0, 1.0]:
			var ep: Vector2 = lp(center, side * r * 0.36, -0.1 * r, rot, 1.0)
			if mode == "sleepy":
				stroke(bez(ep + Vector2(-r * 0.11, -r * 0.01).rotated(rot), ep + Vector2(-r * 0.04, r * 0.08).rotated(rot), ep + Vector2(r * 0.05, r * 0.08).rotated(rot), ep + Vector2(r * 0.11, -r * 0.02).rotated(rot), 10), 3.4, INK, 0.92, 2, 0.25, 0.1)
			else:
				ellipse(ep.x, ep.y, r * 0.073, r * 0.094, "3c2823", rot, 0.0, INK, 0.96, 0.02, 0.02)
				ellipse(ep.x + look.x * r * 0.025 - r * 0.02, ep.y + look.y * r * 0.025 - r * 0.028, r * 0.026, r * 0.03, "ffffff", 0.0, 0.0, INK, 0.92, 0.0, 0.0)
				if mode == "joy":
					stroke(bez(ep + Vector2(-r * 0.1, -r * 0.16).rotated(rot), ep + Vector2(-r * 0.03, -r * 0.22).rotated(rot), ep + Vector2(r * 0.06, -r * 0.21).rotated(rot), ep + Vector2(r * 0.1, -r * 0.16).rotated(rot), 8), 2.5, INK_SOFT, 0.85, 2, 0.2, 0.1)

		# 巧克力色圆鼻与高光
		var np: Vector2 = lp(center, 0.02 * r, 0.24 * r, rot, 1.0)
		ellipse(np.x, np.y, r * 0.11, r * 0.084, "4b3027", rot, 0.0, INK, 0.98, 0.06, 0.03)
		ellipse(np.x - r * 0.03, np.y - r * 0.026, r * 0.032, r * 0.019, "d9b49a", rot, 0.0, INK, 0.75, 0.0, 0.0)

		if mode == "joy":
			var mouth_c: Vector2 = lp(center, 0.02 * r, 0.47 * r, rot, 1.0)
			ellipse(mouth_c.x, mouth_c.y, r * 0.15, r * 0.12, "6d352e", rot, 2.2, INK, 0.96, 0.03, 0.03)
			ellipse(mouth_c.x, mouth_c.y + r * 0.05, r * 0.095, r * 0.055, "e9847d", rot, 0.0, INK, 0.9, 0.02, 0.03)
		else:
			stroke(PackedVector2Array([np + Vector2(0.0, r * 0.065), lp(center, 0.02 * r, 0.4 * r, rot, 1.0)]), 2.2, INK, 0.85, 2, 0.15, 0.05)
			stroke(bez(lp(center, -0.15 * r, 0.4 * r, rot, 1.0), lp(center, -0.08 * r, 0.48 * r, rot, 1.0), lp(center, -0.01 * r, 0.47 * r, rot, 1.0), lp(center, 0.02 * r, 0.42 * r, rot, 1.0), 10), 2.4, INK, 0.88, 2, 0.2, 0.1)
			stroke(bez(lp(center, 0.02 * r, 0.42 * r, rot, 1.0), lp(center, 0.08 * r, 0.47 * r, rot, 1.0), lp(center, 0.14 * r, 0.46 * r, rot, 1.0), lp(center, 0.18 * r, 0.39 * r, rot, 1.0), 10), 2.4, INK, 0.88, 2, 0.2, 0.1)

	func bear_seated_body() -> void:
		# 小木凳与两条腿：光着脚丫悬在蓝拖鞋上方。
		poly(rrect_pts(Vector2(110.0, 396.0), 124.0, 18.0, 6.0), WOOD_LIGHT, 3.0, WOOD_DARK)
		poly(rrect_pts(Vector2(58.0, 420.0), 12.0, 40.0, 4.0), WOOD, 2.4, WOOD_DARK)
		poly(rrect_pts(Vector2(160.0, 420.0), 12.0, 40.0, 4.0), WOOD, 2.4, WOOD_DARK)
		limb(PackedVector2Array([Vector2(112.0, 372.0), Vector2(132.0, 424.0), Vector2(148.0, 462.0)]), 22.0, 17.0, BEAR, 3.4)
		bear_paw(Vector2(152.0, 474.0), 25.0, 20.0, 0.1, true)
		limb(PackedVector2Array([Vector2(152.0, 374.0), Vector2(180.0, 430.0), Vector2(200.0, 466.0)]), 22.0, 17.0, BEAR, 3.4)
		bear_paw(Vector2(204.0, 480.0), 25.0, 20.0, -0.05, true)
		poly(PackedVector2Array([
			Vector2(74.0, 272.0), Vector2(126.0, 256.0), Vector2(176.0, 278.0),
			Vector2(186.0, 340.0), Vector2(168.0, 380.0), Vector2(94.0, 378.0),
			Vector2(72.0, 338.0)]), CREAM, 3.5, INK_SOFT, 1.0, 0.85, 0.07, 0.07, true)
		stroke(bez(Vector2(90.0, 368.0), Vector2(118.0, 374.0), Vector2(148.0, 374.0), Vector2(170.0, 368.0), 12), 4.0, "d7be95", 0.7, 1)
		limb(PackedVector2Array([Vector2(80.0, 290.0), Vector2(58.0, 334.0), Vector2(66.0, 376.0)]), 18.0, 14.0, CREAM, 3.0, INK_SOFT)
		bear_paw(Vector2(68.0, 380.0), 19.0, 15.0, -0.2, false)
		limb(PackedVector2Array([Vector2(178.0, 288.0), Vector2(156.0, 248.0)]), 16.0, 13.0, CREAM, 3.0, INK_SOFT)
		bear_head(Vector2(126.0, 198.0), 68.0, -0.05, "happy", Vector2(0.5, 0.55))
		bear_paw(Vector2(148.0, 238.0), 16.0, 19.0, -0.35, false)
		stroke(PackedVector2Array([Vector2(143.0, 228.0), Vector2(154.0, 248.0)]), 1.8, BEAR_DARK, 0.55, 2)

	func quilt_starry(quilt_pts: PackedVector2Array, top_ctrl: PackedVector2Array, seed_base: int) -> void:
		var min_x: float = 1e20
		var max_x: float = -1e20
		var min_y: float = 1e20
		var max_y: float = -1e20
		for p in quilt_pts:
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
		ellipse((min_x + max_x) * 0.5 + 6.0, max_y - 2.0, (max_x - min_x) * 0.42, 16.0, "3e3543", 0.0, 0.0, INK, 0.12)
		poly(quilt_pts, "4d88cf", 4.2, QUILT_LINE, 1.0, 0.88, 0.15, 0.1, false)

		# 蜡笔绗缝斜线只画在被子内部。
		for k in range(-4, 12):
			var x0: float = min_x + float(k) * 52.0
			var seam_a := PackedVector2Array()
			for s in range(25):
				var t: float = float(s) / 24.0
				seam_a.append(Vector2(x0 + t * 130.0, min_y + t * (max_y - min_y)))
			stroke_in(seam_a, quilt_pts, 2.0, "8cc0ef", 0.36)
		for k in range(-4, 12):
			var x0: float = min_x + float(k) * 58.0
			var seam_b := PackedVector2Array()
			for s in range(25):
				var t: float = float(s) / 24.0
				seam_b.append(Vector2(x0 - t * 110.0, min_y + t * (max_y - min_y)))
			stroke_in(seam_b, quilt_pts, 1.8, "396cb0", 0.32)

		# 大小错落的奶油星与浅蓝星，严格避开被角外缘。
		var star_cols: Array[String] = ["f8e7ad", "f2c86c", "dceeff", "fff2cc"]
		var idx: int = 0
		var row: int = 0
		var yy: float = min_y + 34.0
		while yy < max_y - 20.0:
			var xx: float = min_x + 28.0 + float(row % 2) * 24.0
			while xx < max_x - 20.0:
				var jitter_x: float = (hash01(idx, seed_base, 7) - 0.5) * 12.0
				var jitter_y: float = (hash01(idx, seed_base, 19) - 0.5) * 10.0
				var sc_star := Vector2(xx + jitter_x, yy + jitter_y)
				var ro: float = 10.0 + float((idx * 7 + seed_base) % 9)
				var rot_s: float = hash01(idx, seed_base, 41) * TAU
				var sp := star_pts(sc_star, ro, ro * 0.46, rot_s, 5)
				var all_in: bool = true
				for v in sp:
					if not inside_poly(quilt_pts, v):
						all_in = false
						break
				if all_in:
					poly(sp, star_cols[(idx + seed_base) % 4], 0.0, INK, 0.88, 0.0, 0.04, 0.06)
				elif inside_poly(quilt_pts, sc_star):
					ellipse(sc_star.x, sc_star.y, 3.0, 3.0, "dceeff", 0.0, 0.0, INK, 0.6, 0.02, 0.04)
				idx += 1
				xx += 54.0
			yy += 52.0
			row += 1

		# 被头厚实翻折边与柔软高光。
		var fold_poly := PackedVector2Array()
		for i in range(top_ctrl.size()):
			fold_poly.append(top_ctrl[i])
		for i in range(top_ctrl.size() - 1, -1, -1):
			fold_poly.append(top_ctrl[i] + Vector2(-4.0 if i == 0 else 8.0, 36.0 + sin(float(i) * 1.4) * 6.0))
		poly(fold_poly, "79b4eb", 3.2, QUILT_LINE, 0.98, 0.78, 0.08, 0.08, true)
		stroke(catmull(top_ctrl, false, 6), 4.0, "a7d2f5", 0.62, 1, 0.15, 0.5)

	func slipper_side(center: Vector2, sc: float, angle: float, flip_y: float) -> void:
		var local_body := PackedVector2Array([
			Vector2(-54, -8), Vector2(-51, -28), Vector2(-35, -35), Vector2(-10, -31),
			Vector2(14, -29), Vector2(34, -24), Vector2(50, -14), Vector2(57, 1),
			Vector2(54, 16), Vector2(40, 24), Vector2(10, 26), Vector2(-26, 25),
			Vector2(-50, 21), Vector2(-56, 7)])
		var body_pts: PackedVector2Array = xform(local_body, center, angle, Vector2(sc, sc), flip_y)
		poly(body_pts, BLUE, 3.4, "2d4b78", 1.0, 0.92, 0.14, 0.09, true)

		# 深蓝鞋底边
		var sole_local := PackedVector2Array([
			Vector2(-54, 14), Vector2(-26, 18), Vector2(12, 19), Vector2(44, 17),
			Vector2(55, 10), Vector2(54, 18), Vector2(40, 25), Vector2(8, 27), Vector2(-28, 26), Vector2(-52, 21)])
		poly(xform(sole_local, center, angle, Vector2(sc, sc), flip_y), BLUE_DARK, 2.0, "274473", 0.95, 0.8, 0.05, 0.06, true)

		# 奶白羊羔绒鞋口与深色内里：明显是拖鞋而不是雨靴。
		var cuff_c: Vector2 = lp(center, -22.0, -25.0, angle, sc, flip_y)
		var cuff_rot: float = angle + 0.04 * flip_y
		ellipse(cuff_c.x, cuff_c.y, 27.0 * sc, 12.5 * sc, "f8edd8", cuff_rot, 2.4, "546b8e", 0.98, 0.05, 0.08)
		ellipse(cuff_c.x + 1.5 * sc, cuff_c.y + 1.2 * sc * flip_y, 21.0 * sc, 7.6 * sc, "28588f", cuff_rot, 1.4, "3c6ea8", 0.96, 0.1, 0.06)
		stroke(ellipse_pts(cuff_c, 25.0 * sc, 10.5 * sc, cuff_rot, 20, PI + 0.2, TAU - 0.2), 2.2, "ffffff", 0.65, 1)

		# 鞋面小星星（与蓝被子呼应，非文字标志）和蜡笔高光。
		var star_c: Vector2 = lp(center, 24.0, -3.0, angle, sc, flip_y)
		poly(star_pts(star_c, 8.5 * sc, 3.9 * sc, angle - PI * 0.5, 5), "f7e6ad", 0.0, INK, 0.95, 0.0, 0.03, 0.04)
		var h0: Vector2 = lp(center, 8.0, -20.0, angle, sc, flip_y)
		var h1: Vector2 = lp(center, 42.0, -13.0, angle, sc, flip_y)
		stroke(bez(h0, h0.lerp(h1, 0.35) + Vector2(0.0, -3.0 * flip_y), h0.lerp(h1, 0.7) + Vector2(0.0, -3.0 * flip_y), h1, 10), 3.2, BLUE_LIGHT, 0.78, 1, 0.25, 0.3)

	func floor_shoe(center: Vector2, sw: float, sh: float, angle: float, hex: String, style: String) -> void:
		var local_shape := PackedVector2Array([
			Vector2(-0.34, -0.48), Vector2(0.0, -0.52), Vector2(0.34, -0.48),
			Vector2(0.43, -0.2), Vector2(0.5, 0.22), Vector2(0.4, 0.46),
			Vector2(0.0, 0.54), Vector2(-0.4, 0.46), Vector2(-0.5, 0.22), Vector2(-0.43, -0.2)])
		poly(xform(local_shape, center, angle, Vector2(sw, sh)), hex, 2.8, INK, 1.0, 0.88, 0.12, 0.08, true)
		# 鞋底深色细边
		var sole_l := PackedVector2Array([Vector2(-0.42, 0.34), Vector2(0.0, 0.52), Vector2(0.42, 0.34), Vector2(0.38, 0.46), Vector2(0.0, 0.56), Vector2(-0.38, 0.46)])
		var sole_hex: String = "68463a" if style != "fuzzy" else _shade_hex(hex, -0.2)
		poly(xform(sole_l, center, angle, Vector2(sw, sh)), sole_hex, 1.2, INK, 0.85, 0.6, 0.02, 0.04)
		var open_c: Vector2 = center + Vector2(0.0, -sh * 0.24).rotated(angle)
		if style == "fuzzy":
			ellipse(open_c.x, open_c.y, sw * 0.43, sh * 0.22, CREAM, angle, 2.0, INK_SOFT, 1.0, 0.04, 0.1)
			ellipse(open_c.x, open_c.y, sw * 0.28, sh * 0.13, hex, angle, 1.2, INK_SOFT, 0.9, 0.08, 0.06)
			poly(star_pts(center + Vector2(0.0, sh * 0.2).rotated(angle), sw * 0.18, sw * 0.08, angle - PI * 0.5, 5), CREAM, 0.0, INK, 0.85, 0.0, 0.03, 0.04)
		else:
			ellipse(open_c.x, open_c.y, sw * 0.28, sh * 0.14, _shade_hex(hex, -0.42), angle, 1.5, INK, 0.95, 0.06, 0.05)
			if style == "buckle":
				var buckle_c: Vector2 = center + Vector2(0.0, sh * 0.06).rotated(angle)
				poly(xform(rrect_pts(Vector2.ZERO, sw * 0.62, sh * 0.1, 2.0), center + Vector2(0.0, sh * 0.06).rotated(angle), angle, Vector2.ONE), _shade_hex(hex, -0.18), 1.4, INK, 0.95, 0.7, 0.03, 0.04)
				ellipse(buckle_c.x, buckle_c.y, sw * 0.1, sw * 0.1, "f4d275", angle, 1.2, INK, 0.95, 0.03)
			elif style == "strap":
				poly(xform(PackedVector2Array([Vector2(-0.4, -0.02), Vector2(0.4, -0.02), Vector2(0.4, 0.1), Vector2(-0.4, 0.1)]), center, angle, Vector2(sw, sh)), hex, 1.6, INK, 0.95, 0.7, 0.05, 0.06)
		stroke(xform(PackedVector2Array([Vector2(-0.24, 0.2), Vector2(0.0, 0.34), Vector2(0.24, 0.2)]), center, angle, Vector2(sw, sh)), 2.0, "fff0d0", 0.45, 1, 0.25, 0.3)

	func floor_slipper(center: Vector2, sw: float, sh: float, angle: float) -> void:
		var local_shape := PackedVector2Array([
			Vector2(-0.34, -0.48), Vector2(0.0, -0.52), Vector2(0.34, -0.48),
			Vector2(0.44, -0.18), Vector2(0.5, 0.24), Vector2(0.38, 0.48),
			Vector2(0.0, 0.55), Vector2(-0.38, 0.48), Vector2(-0.5, 0.24), Vector2(-0.44, -0.18)])
		poly(xform(local_shape, center, angle, Vector2(sw, sh)), BLUE, 3.2, "2d4b78", 1.0, 0.92, 0.14, 0.09, true)
		var open_c: Vector2 = center + Vector2(0.0, -sh * 0.23).rotated(angle)
		ellipse(open_c.x, open_c.y, sw * 0.44, sh * 0.22, "f8edd8", angle, 2.4, "4a6590", 1.0, 0.05, 0.1)
		ellipse(open_c.x, open_c.y + 1.0, sw * 0.29, sh * 0.13, "28588f", angle, 1.4, "3c6ea8", 0.96, 0.1, 0.06)
		poly(star_pts(center + Vector2(0.0, sh * 0.21).rotated(angle), sw * 0.2, sw * 0.09, angle - PI * 0.5, 5), "f7e6ad", 0.0, INK, 0.95, 0.0, 0.03, 0.04)
		stroke(xform(PackedVector2Array([Vector2(-0.24, 0.02), Vector2(0.0, 0.08), Vector2(0.24, 0.02)]), center, angle, Vector2(sw, sh)), 2.2, BLUE_LIGHT, 0.72, 1, 0.2, 0.2)

	static func _shade_hex(hex: String, amount: float) -> String:
		var base := c(hex)
		return (base.darkened(-amount) if amount < 0.0 else base.lightened(amount)).to_html(false)

	# ---------- 赤狐部件 ----------

	func fox_paw(center: Vector2, rx: float, ry: float, rot: float) -> void:
		ellipse(center.x, center.y, rx, ry, FOX, rot, 2.8, INK, 1.0, 0.1, 0.07)
		for i in range(2):
			var a: Vector2 = center + Vector2((float(i) - 0.5) * rx * 0.65, -ry * 0.2).rotated(rot)
			var b: Vector2 = center + Vector2((float(i) - 0.5) * rx * 0.65, ry * 0.45).rotated(rot)
			stroke(PackedVector2Array([a, b]), 1.6, FOX_DARK, 0.65, 2)

	func bear_like_fox_grip(center: Vector2, rot: float) -> void:
		fox_paw(center, 19.0, 16.0, rot)

	func fox_tail(ctrl: PackedVector2Array, r0: float, r1: float) -> void:
		limb(ctrl, r0, r1, FOX, 3.4, INK)
		var pts: PackedVector2Array = catmull(ctrl, false, 8)
		var n: int = pts.size()
		var start_i: int = int(float(n) * 0.62)
		var tip_poly := PackedVector2Array()
		var left_edge := PackedVector2Array()
		var right_edge := PackedVector2Array()
		for i in range(start_i, n):
			var prev_p: Vector2 = pts[maxi(0, i - 1)]
			var next_p: Vector2 = pts[mini(n - 1, i + 1)]
			var dir: Vector2 = (next_p - prev_p).normalized()
			if dir.length_squared() < 0.01:
				dir = Vector2.RIGHT
			var norm_v := Vector2(-dir.y, dir.x)
			var t: float = float(i - start_i) / float(maxi(1, n - 1 - start_i))
			var rw: float = lerpf(lerpf(r0, r1, 0.62), r1, t) + 0.8
			left_edge.append(pts[i] + norm_v * rw)
			right_edge.append(pts[i] - norm_v * rw)
		for p in left_edge:
			tip_poly.append(p)
		for k in range(1, 7):
			var a: float = (left_edge[left_edge.size() - 1] - pts[n - 1]).angle() - PI * float(k) / 7.0
			var cap_r: float = r1 + 0.6
			tip_poly.append(pts[n - 1] + Vector2(cos(a), sin(a)) * cap_r)
		for i in range(right_edge.size() - 1, -1, -1):
			tip_poly.append(right_edge[i])
		# 内侧边界用一条平滑内弧线收口，避免细碎锯齿互相穿插。
		var inner_dir: Vector2 = (pts[mini(n - 1, start_i + 2)] - pts[start_i]).normalized()
		tip_poly.append((left_edge[0] + right_edge[0]) * 0.5 - inner_dir * 6.0)
		poly(tip_poly, FOX_CREAM, 2.6, INK, 0.98, 0.85, 0.03, 0.07)
		# 尾尖几道奶白绒毛笔触
		stroke(bez(pts[n - 5], pts[n - 4], pts[n - 3], pts[n - 1], 8), 2.4, "ffffff", 0.55, 1)

	func fox_torso(center: Vector2, fw: float, fh: float, rot: float) -> void:
		var shape_local := PackedVector2Array([
			Vector2(-0.34, -0.48), Vector2(0.0, -0.53), Vector2(0.34, -0.48),
			Vector2(0.5, -0.08), Vector2(0.52, 0.36), Vector2(0.24, 0.52),
			Vector2(-0.24, 0.52), Vector2(-0.52, 0.36), Vector2(-0.5, -0.08)])
		poly(xform(shape_local, center, rot, Vector2(fw, fh)), FOX, 3.4, INK, 1.0, 0.9, 0.13, 0.08, true)
		var bib_local := PackedVector2Array([
			Vector2(-0.22, -0.42), Vector2(0.0, -0.48), Vector2(0.22, -0.42),
			Vector2(0.26, -0.06), Vector2(0.0, 0.36), Vector2(-0.26, -0.06)])
		poly(xform(bib_local, center, rot, Vector2(fw, fh)), FOX_CREAM, 1.8, "b98362", 0.95, 0.45, 0.04, 0.06, true)

	func fox_head(center: Vector2, r: float, rot: float, mode: String, look: Vector2) -> void:
		# 尖耳朵外轮廓与深暖色内耳
		for side in [-1.0, 1.0]:
			var ear_pts := PackedVector2Array([
				Vector2(side * r * 0.28, -r * 0.55),
				Vector2(side * r * 0.5, -r * 1.28),
				Vector2(side * r * 0.8, -r * 1.12),
				Vector2(side * r * 0.78, -r * 0.4)])
			poly(xform(ear_pts, center, rot, Vector2.ONE), FOX, 3.2, INK, 1.0, 0.9, 0.12, 0.08, true)
			var inner_pts := PackedVector2Array([
				Vector2(side * r * 0.4, -r * 0.62),
				Vector2(side * r * 0.53, -r * 1.08),
				Vector2(side * r * 0.68, -r * 0.98),
				Vector2(side * r * 0.66, -r * 0.55)])
			poly(xform(inner_pts, center, rot, Vector2.ONE), "743b30", 1.4, INK, 0.95, 0.6, 0.06, 0.06, true)
			poly(xform(PackedVector2Array([Vector2(side * r * 0.4, -r * 0.58), Vector2(side * r * 0.52, -r * 0.78), Vector2(side * r * 0.62, -r * 0.58)]), center, rot, Vector2.ONE), FOX_CREAM, 0.0, INK, 0.92, 0.0, 0.03, 0.05, true)

		var head_local := PackedVector2Array([
			Vector2(-0.54, -0.62), Vector2(0.0, -0.74), Vector2(0.54, -0.62),
			Vector2(0.84, -0.2), Vector2(1.02, 0.16), Vector2(0.72, 0.34),
			Vector2(0.36, 0.68), Vector2(0.0, 0.82), Vector2(-0.36, 0.68),
			Vector2(-0.72, 0.34), Vector2(-1.02, 0.16), Vector2(-0.84, -0.2)])
		poly(xform(head_local, center, rot, Vector2(r, r)), FOX, 3.6, INK, 1.0, 0.9, 0.12, 0.08, true)

		# 白色脸颊绒毛与嘴套
		for side in [-1.0, 1.0]:
			var cheek_local := PackedVector2Array([
				Vector2(side * r * 0.94, r * 0.08), Vector2(side * r * 0.62, r * 0.02),
				Vector2(side * r * 0.3, r * 0.38), Vector2(0.0, r * 0.78),
				Vector2(side * r * 0.46, r * 0.66), Vector2(side * r * 0.76, r * 0.32)])
			poly(cheek_local, FOX_CREAM, 0.0, INK, 0.96, 0.0, 0.03, 0.06, true)
			var bp: Vector2 = center + Vector2(side * r * 0.48, r * 0.2).rotated(rot)
			wash(bp.x, bp.y, r * 0.18, r * 0.12, "ef8678", 0.38, int(center.y) + int(side * 7.0))

		# 额头小撮深色毛纹
		for side in [-1.0, 0.0, 1.0]:
			var a: Vector2 = center + Vector2(side * r * 0.16, -r * 0.55).rotated(rot)
			var b: Vector2 = center + Vector2(side * r * 0.12, -r * 0.4).rotated(rot)
			stroke(PackedVector2Array([a, b]), 2.2, FOX_DARK, 0.6, 1, 0.4, 0.1)

		# 眼睛：笑眯眯弯月眼或灵动圆眼
		for side in [-1.0, 1.0]:
			var ep: Vector2 = center + Vector2(side * r * 0.37, -r * 0.05).rotated(rot)
			if mode == "smile":
				stroke(bez(ep + Vector2(-r * 0.14, r * 0.04).rotated(rot), ep + Vector2(-r * 0.06, -r * 0.12).rotated(rot), ep + Vector2(r * 0.06, -r * 0.12).rotated(rot), ep + Vector2(r * 0.14, r * 0.03).rotated(rot), 10), 3.4, INK, 0.94, 2, 0.2, 0.1)
			else:
				ellipse(ep.x, ep.y, r * 0.1, r * 0.12, "382622", rot, 0.0, INK, 0.96, 0.02, 0.02)
				ellipse(ep.x + look.x * r * 0.035 - r * 0.025, ep.y + look.y * r * 0.035 - r * 0.035, r * 0.036, r * 0.04, "ffffff", 0.0, 0.0, INK, 0.94, 0.0, 0.0)
				if mode == "peek":
					stroke(bez(ep + Vector2(-r * 0.13, -r * 0.2).rotated(rot), ep + Vector2(0.0, -r * 0.25).rotated(rot), ep + Vector2(r * 0.06, -r * 0.24).rotated(rot), ep + Vector2(r * 0.14, -r * 0.18).rotated(rot), 8), 2.4, INK_SOFT, 0.78, 2, 0.25, 0.1)

		var np: Vector2 = center + Vector2(0.0, r * 0.54).rotated(rot)
		poly(PackedVector2Array([
			np + Vector2(-r * 0.09, -r * 0.04).rotated(rot),
			np + Vector2(r * 0.09, -r * 0.04).rotated(rot),
			np + Vector2(0.0, r * 0.06).rotated(rot)]), "3b2722", 1.2, INK, 0.98, 0.9, 0.02, 0.02, true)
		stroke(bez(np + Vector2(-r * 0.16, r * 0.09).rotated(rot), np + Vector2(-r * 0.06, r * 0.16).rotated(rot), np + Vector2(r * 0.06, r * 0.16).rotated(rot), np + Vector2(r * 0.16, r * 0.08).rotated(rot), 10), 2.4, INK, 0.88, 2, 0.2, 0.1)

	# ---------- 太鼓与鼓槌 ----------

	func drumstick(hand_p: Vector2, tip_p: Vector2) -> void:
		var dir: Vector2 = (tip_p - hand_p).normalized()
		stroke(PackedVector2Array([hand_p - dir * 18.0, tip_p - dir * 8.0]), 11.0, "c9322b", 0.98, 1, 0.08, 0.2)
		stroke(PackedVector2Array([hand_p - dir * 14.0 + Vector2(-1.5, -1.5), tip_p - dir * 12.0 + Vector2(-1.5, -1.5)]), 3.0, "f46d58", 0.85, 1)
		ellipse(tip_p.x, tip_p.y, 10.5, 10.5, "e5483b", 0.0, 2.6, "7d2723", 1.0, 0.14, 0.06)
		ellipse(tip_p.x - 3.0, tip_p.y - 3.0, 3.2, 3.0, "ffb09a", 0.0, 0.0, INK, 0.8, 0.0, 0.0)

	static func _cross2(a: Vector2, b: Vector2) -> float:
		return a.x * b.y - a.y * b.x

	func convex_hull(points: PackedVector2Array) -> PackedVector2Array:
		var arr: Array[Vector2] = []
		for p in points:
			arr.append(p)
		# 点数很少，直接插入排序，避免依赖额外可调用对象。
		for i in range(1, arr.size()):
			var key: Vector2 = arr[i]
			var j: int = i - 1
			while j >= 0 and (arr[j].x > key.x + 0.001 or (absf(arr[j].x - key.x) <= 0.001 and arr[j].y > key.y)):
				arr[j + 1] = arr[j]
				j -= 1
			arr[j + 1] = key
		var lower: Array[Vector2] = []
		for p in arr:
			while lower.size() >= 2 and _cross2(lower[lower.size() - 1] - lower[lower.size() - 2], p - lower[lower.size() - 1]) <= 0.0:
				lower.pop_back()
			lower.append(p)
		var upper: Array[Vector2] = []
		for i in range(arr.size() - 1, -1, -1):
			var p: Vector2 = arr[i]
			while upper.size() >= 2 and _cross2(upper[upper.size() - 1] - upper[upper.size() - 2], p - upper[upper.size() - 1]) <= 0.0:
				upper.pop_back()
			upper.append(p)
		lower.pop_back()
		upper.pop_back()
		var hull := PackedVector2Array()
		for p in lower:
			hull.append(p)
		for p in upper:
			hull.append(p)
		return hull

	func taiko(face_c: Vector2, rx: float, ry: float, depth_v: Vector2) -> void:
		var back_c: Vector2 = face_c + depth_v
		# 地面阴影
		ellipse(face_c.x + 24.0, face_c.y + ry + 64.0, rx * 1.35, 22.0, "667c8c", 0.0, 0.0, INK, 0.24)

		# 深色实木 A 字鼓架，先画在后面。
		var leg_top_y: float = face_c.y + ry * 0.22
		var leg_bot_y: float = face_c.y + ry + 66.0
		var mid_x: float = (face_c.x + back_c.x) * 0.5
		limb(PackedVector2Array([Vector2(mid_x - rx * 0.66, leg_top_y), Vector2(mid_x - rx * 0.92, leg_bot_y)]), 11.0, 10.0, "755035", 2.8, "4c3426")
		limb(PackedVector2Array([Vector2(mid_x + rx * 0.72, leg_top_y), Vector2(mid_x + rx * 1.02, leg_bot_y)]), 11.0, 10.0, "6c4831", 2.8, "4c3426")
		limb(PackedVector2Array([Vector2(mid_x - rx * 0.88, leg_bot_y - 28.0), Vector2(mid_x + rx * 0.96, leg_bot_y - 28.0)]), 8.0, 8.0, "8b5e3d", 2.6, "4c3426")

		# 后半鼓圈与鼓腔桶身
		ellipse(back_c.x, back_c.y, rx * 0.97, ry * 0.97, "7d2623", 0.0, 3.0, "51231f", 1.0, 0.1, 0.06)
		var hull_pts := PackedVector2Array()
		for p in ellipse_pts(face_c, rx, ry, 0.0, 36):
			hull_pts.append(p)
		for p in ellipse_pts(back_c, rx * 0.95, ry * 0.95, 0.0, 36):
			hull_pts.append(p)
		var body: PackedVector2Array = convex_hull(hull_pts)
		poly(body, TAODAO, 4.0, "692521", 1.0, 0.92, 0.18, 0.09)

		# 鼓腔漆面弧线高光与深色箍带
		for t in [0.28, 0.62]:
			var band_c: Vector2 = face_c.lerp(back_c, float(t))
			stroke(ellipse_pts(band_c, rx * 0.97, ry * 0.97, 0.0, 26, -1.25, 1.25), 5.0, "8e2a25", 0.62, 1, 0.1, 0.5)
		stroke(bez(face_c.lerp(back_c, 0.12) + Vector2(-rx * 0.35, -ry * 0.78), face_c.lerp(back_c, 0.4) + Vector2(-rx * 0.3, -ry * 0.9), face_c.lerp(back_c, 0.75) + Vector2(-rx * 0.2, -ry * 0.88), back_c + Vector2(-rx * 0.18, -ry * 0.72), 16), 9.0, "f2745c", 0.52, 1, 0.35, 0.8)
		stroke(bez(face_c.lerp(back_c, 0.2) + Vector2(-rx * 0.3, -ry * 0.84), face_c.lerp(back_c, 0.5) + Vector2(-rx * 0.24, -ry * 0.9), face_c.lerp(back_c, 0.8) + Vector2(-rx * 0.18, -ry * 0.82), back_c + Vector2(-rx * 0.16, -ry * 0.7), 14), 3.0, "ffd1a8", 0.5, 1, 0.3, 0.6)

		# 黑色深漆鼓圈、奶油鼓面与一圈铜鼓钉。
		ellipse(face_c.x, face_c.y, rx * 1.04, ry * 1.04, "5b2522", 0.0, 3.2, "43201d", 1.0, 0.08, 0.05)
		ellipse(face_c.x, face_c.y, rx * 0.92, ry * 0.92, "f5dfb3", 0.0, 2.4, "b98d5a", 1.0, 0.1, 0.06)
		stroke(ellipse_pts(face_c, rx * 0.68, ry * 0.67, 0.0, 44), 2.0, "d9b984", 0.38, 1, 0.2, 0.6, true)
		wash(face_c.x - rx * 0.24, face_c.y - ry * 0.26, rx * 0.42, ry * 0.36, "fff6de", 0.42, int(face_c.x))
		for k in range(16):
			var a: float = TAU * float(k) / 16.0
			var tack: Vector2 = face_c + Vector2(cos(a) * rx * 0.98, sin(a) * ry * 0.98)
			ellipse(tack.x, tack.y, 3.8, 3.8, "e2b65a", 0.0, 1.2, "6d482b", 0.96, 0.08, 0.03)

	# ---------- 场景：跨页 2（晚间前篇，找蜂蜜罐） ----------

	func honey_eve_left() -> void:
		soft_rect(-10.0, 4.0, 520.0, 450.0, "ecd3a4", 0.96, 30.0, 131)
		wash(446.0, 280.0, 255.0, 235.0, "f7c363", 0.36, 132)
		wash(190.0, 250.0, 190.0, 165.0, "ffe5aa", 0.18, 133)
		soft_rect(-12.0, 430.0, 522.0, 658.0, "c49368", 0.96, 22.0, 134)
		_floor_planks(444.0, "966949")

		# 夜色窗子：星月与窗外小雪。
		_window(Vector2(136.0, 146.0), 194.0, 200.0, true)

		# 右侧暖灯与小圆桌，把蜂蜜奶油色灯光洒向毯子。
		ellipse(450.0, 452.0, 54.0, 13.0, "6e4d38", 0.0, 0.0, INK, 0.22)
		poly(rrect_pts(Vector2(450.0, 412.0), 70.0, 82.0, 9.0), WOOD, 3.2, WOOD_DARK, 0.98, 0.86, 0.1)
		ellipse(450.0, 370.0, 46.0, 11.0, WOOD_LIGHT, 0.0, 2.8, WOOD_DARK)
		limb(PackedVector2Array([Vector2(450.0, 366.0), Vector2(450.0, 314.0)]), 5.0, 5.0, "b98544", 2.2)
		wash(450.0, 292.0, 128.0, 108.0, "ffe08c", 0.34, 135)
		poly(catmull(PackedVector2Array([
			Vector2(423.0, 262.0), Vector2(477.0, 262.0), Vector2(495.0, 312.0),
			Vector2(450.0, 318.0), Vector2(405.0, 312.0)]), true, 7), "f8d37c", 3.0, "9b6b3c", 0.98, 0.86, 0.08, 0.07)
		stroke(bez(Vector2(408.0, 309.0), Vector2(430.0, 315.0), Vector2(470.0, 315.0), Vector2(492.0, 309.0), 14), 4.0, "fff0b8", 0.85, 1)
		stroke(bez(Vector2(430.0, 270.0), Vector2(436.0, 283.0), Vector2(436.0, 294.0), Vector2(431.0, 304.0), 8), 3.0, "fff5d6", 0.7, 1)

		# 地毯与靠垫底座。
		ellipse(256.0, 548.0, 232.0, 66.0, "efe1c4", -0.02, 2.6, "b79b7a", 0.98, 0.05, 0.06)
		stroke(ellipse_pts(Vector2(256.0, 548.0), 206.0, 51.0, -0.02, 60), 2.4, "d6b98f", 0.55, 1, 0.1, 0.8, true)

		# 白睡衣小熊与赤狐的上身（先画身体，随后被格子软毯盖住）。
		fox_torso(Vector2(306.0, 344.0), 92.0, 96.0, 0.08)
		white_pajama_torso()

		# 两只依偎的圆脑袋：赤狐侧头靠向小熊，视线一起落向被掀开的毯角。
		bear_head(Vector2(188.0, 222.0), 72.0, -0.08, "happy", Vector2(-0.3, 0.62))
		# 白睡衣蓝滚边圆领压在下颌下方的领口处，清楚不被下巴遮没。
		ellipse(164.0, 296.0, 21.0, 12.0, "ffffff", -0.26, 2.4, "8da6c6", 1.0, 0.03, 0.03)
		ellipse(208.0, 296.0, 21.0, 12.0, "ffffff", 0.26, 2.4, "8da6c6", 1.0, 0.03, 0.03)
		fox_head(Vector2(304.0, 252.0), 58.0, -0.14, "sly", Vector2(-0.48, 0.55))

		# 小熊搂住赤狐肩膀的手臂（白袖子蓝滚边）。
		limb(PackedVector2Array([Vector2(224.0, 310.0), Vector2(274.0, 332.0), Vector2(324.0, 338.0)]), 18.0, 14.0, "fdfbf4", 3.0, "7f756e")
		stroke(bez(Vector2(314.0, 328.0), Vector2(318.0, 335.0), Vector2(320.0, 341.0), Vector2(319.0, 347.0), 6), 3.0, "9fb8d6", 0.8, 1)
		bear_paw(Vector2(336.0, 338.0), 20.0, 16.0, 0.1, false)

		# 格子软毯主体。
		var b0 := Vector2(36.0, 532.0)
		var b3 := Vector2(476.0, 540.0)
		var t0 := Vector2(32.0, 352.0)
		var t3 := Vector2(482.0, 372.0)
		var top_curve := bez(t0, Vector2(160.0, 382.0), Vector2(330.0, 352.0), t3, 30)
		var bottom_curve := bez(b0, Vector2(160.0, 560.0), Vector2(350.0, 566.0), b3, 32)
		var main_blanket := PackedVector2Array()
		for p in top_curve:
			main_blanket.append(p)
		var right_side := bez(t3, Vector2(494.0, 424.0), Vector2(490.0, 496.0), b3, 12)
		for i in range(1, right_side.size()):
			main_blanket.append(right_side[i])
		for i in range(bottom_curve.size() - 2, -1, -1):
			main_blanket.append(bottom_curve[i])
		var left_side := bez(b0, Vector2(22.0, 478.0), Vector2(24.0, 410.0), t0, 12)
		for i in range(1, left_side.size() - 1):
			main_blanket.append(left_side[i])
		plaid_fill(main_blanket, "f2d8a4", 201)

		# 毯摆罗纹与一排柔软毛线流苏。
		stroke(bottom_curve, 5.0, "fff0d2", 0.65, 1, 0.1, 0.6)
		for i in range(3, bottom_curve.size() - 2, 3):
			var fp: Vector2 = bottom_curve[i]
			stroke(PackedVector2Array([Vector2(fp.x, fp.y - 3.0), Vector2(fp.x + float(i % 2) * 1.5 - 0.7, fp.y + 12.0)]), 4.2, "d9a26e" if i % 2 == 0 else "f7e8cb", 0.9, 1, 0.15, 0.3)

		# 毯下黑暖暖的开口与被掀起的一角。
		ellipse(152.0, 388.0, 86.0, 26.0, "6e503f", -0.04, 2.6, "5a4236", 0.9, 0.04, 0.06)
		wash(150.0, 384.0, 64.0, 16.0, "3f2e29", 0.32, 217)
		var lip_curve := bez(Vector2(40.0, 350.0), Vector2(106.0, 380.0), Vector2(172.0, 384.0), Vector2(222.0, 376.0), 24)
		stroke(lip_curve, 12.0, "f8ecd2", 0.98, 1, 0.06, 0.4)
		var flap_top := bez(Vector2(40.0, 350.0), Vector2(104.0, 336.0), Vector2(168.0, 342.0), Vector2(222.0, 376.0), 20)
		var flap_shape := PackedVector2Array()
		for p in flap_top:
			flap_shape.append(p)
		for i in range(lip_curve.size() - 2, 0, -1):
			flap_shape.append(lip_curve[i])
		plaid_fill(flap_shape, "f6dfb0", 211)
		stroke(lip_curve, 2.4, "b98c60", 0.7, 0, 0.1, 0.3)

		# 小熊另一手与赤狐近侧前爪共同掀开毯角往里瞧。
		limb(PackedVector2Array([Vector2(132.0, 306.0), Vector2(110.0, 332.0), Vector2(106.0, 354.0)]), 18.0, 14.0, "fdfbf4", 3.0, "7f756e")
		stroke(bez(Vector2(96.0, 348.0), Vector2(104.0, 350.0), Vector2(110.0, 350.0), Vector2(116.0, 348.0), 6), 3.0, "9fb8d6", 0.85, 1)
		bear_paw(Vector2(104.0, 360.0), 21.0, 17.0, -0.2, false)
		limb(PackedVector2Array([Vector2(280.0, 336.0), Vector2(254.0, 362.0), Vector2(224.0, 374.0)]), 14.0, 10.0, FOX, 2.8)
		fox_paw(Vector2(218.0, 377.0), 15.0, 12.0, -0.25)

		# 地上的绒线球与松松垂落的毛线。
		stroke(bez(Vector2(40.0, 584.0), Vector2(92.0, 618.0), Vector2(150.0, 584.0), Vector2(118.0, 576.0), 20), 3.4, "c96f53", 0.85, 1)
		yarn_ball(Vector2(74.0, 566.0), 33.0, "d47b5c", 301)
		yarn_ball(Vector2(124.0, 600.0), 21.0, "f2e3c2", 302)
		stroke(bez(Vector2(438.0, 598.0), Vector2(394.0, 618.0), Vector2(352.0, 594.0), Vector2(374.0, 578.0), 20), 3.2, "88a187", 0.85, 1)
		yarn_ball(Vector2(442.0, 570.0), 31.0, "8ca589", 303)

		# 灯光暖意在前景薄薄笼一层，不盖掉轮廓。
		wash(432.0, 360.0, 160.0, 150.0, "ffd983", 0.1, 321)

	func honey_jar_right() -> void:
		soft_rect(504.0, 4.0, 1036.0, 480.0, "f2dfb5", 0.97, 32.0, 241)
		# 左页暖灯的光跨过装订缝洒到右页，蜂蜜罐周围再笼一圈柔光。
		wash(548.0, 290.0, 230.0, 230.0, "f7c869", 0.32, 242)
		wash(796.0, 348.0, 230.0, 205.0, "ffe59f", 0.36, 243)

		# 矮柜木面与奶油编织圆垫。
		soft_rect(504.0, 446.0, 1034.0, 656.0, "cf9f6f", 0.95, 24.0, 244)
		ellipse(804.0, 526.0, 252.0, 76.0, "f3e5c7", -0.02, 3.0, "b69a78", 0.99, 0.05, 0.06)
		stroke(ellipse_pts(Vector2(804.0, 526.0), 230.0, 61.0, -0.02, 68), 2.6, "d8bd94", 0.6, 1, 0.1, 0.9, true)
		stroke(ellipse_pts(Vector2(804.0, 526.0), 208.0, 48.0, -0.02, 64), 2.0, "c79d6c", 0.38, 1, 0.1, 0.9, true)

		# 三件物品组合投影。
		ellipse(798.0, 474.0, 190.0, 34.0, "6e503c", -0.02, 0.0, INK, 0.2)
		ellipse(794.0, 432.0, 68.0, 16.0, "6b482c", 0.0, 0.0, INK, 0.28)

		# 蜂蜜罐先画，绘本与蓝枕头分别从两侧轻轻挡住它的一角。
		honey_jar(Vector2(794.0, 356.0))
		leaning_picture_book(Vector2(682.0, 398.0), 132.0, 178.0, 0.2)
		plump_blue_pillow(Vector2(930.0, 374.0), 88.0, 108.0, 0.16)

		# 罐口旁两点细微暖金反光，让小朋友的目光落回小罐子。
		poly(star_pts(Vector2(868.0, 262.0), 7.0, 2.6, -0.2, 4), "fff5d4", 0.0, INK, 0.85, 0.0, 0.02, 0.02)
		poly(star_pts(Vector2(716.0, 286.0), 5.5, 2.0, 0.1, 4), "fff5d4", 0.0, INK, 0.75, 0.0, 0.02, 0.02)

	# ---------- 跨页 2 专用部件 ----------

	func white_pajama_torso() -> void:
		poly(catmull(PackedVector2Array([
			Vector2(124.0, 284.0), Vector2(182.0, 274.0), Vector2(232.0, 294.0),
			Vector2(246.0, 350.0), Vector2(130.0, 364.0), Vector2(112.0, 328.0)]), true, 7), "fdfbf4", 3.4, "7d746d", 1.0, 0.86, 0.05, 0.05)
		# 淡蓝灰衣褶阴影与蓝滚边圆领，白睡衣一眼可辨。
		stroke(bez(Vector2(128.0, 300.0), Vector2(132.0, 320.0), Vector2(136.0, 340.0), Vector2(132.0, 356.0), 10), 4.0, "cbd6e6", 0.65, 1)
		stroke(bez(Vector2(226.0, 304.0), Vector2(230.0, 322.0), Vector2(232.0, 338.0), Vector2(228.0, 352.0), 10), 3.6, "cbd6e6", 0.6, 1)
		stroke(bez(Vector2(146.0, 280.0), Vector2(168.0, 300.0), Vector2(202.0, 302.0), Vector2(228.0, 282.0), 16), 2.6, "9fb8d6", 0.85, 1)
		for by in [316.0, 338.0]:
			ellipse(188.0, float(by), 3.4, 3.4, "b9cde4", 0.0, 1.2, "7f96b4", 0.95, 0.03, 0.02)

	func plaid_fill(shape_pts: PackedVector2Array, base_hex: String, seed_v: int) -> void:
		poly(shape_pts, base_hex, 3.8, "7b5a44", 1.0, 0.88, 0.1, 0.08)
		var min_x: float = 1e20
		var max_x: float = -1e20
		var min_y: float = 1e20
		var max_y: float = -1e20
		for p in shape_pts:
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
			min_y = minf(min_y, p.y)
			max_y = maxf(max_y, p.y)
		# 经纬两组半透明蜡笔色带叠出柔和苏格兰格，边缘限制在毯面内。
		var ix: float = min_x + 12.0
		var col_i: int = 0
		while ix < max_x - 4.0:
			var vband := PackedVector2Array()
			for s in range(21):
				var t: float = float(s) / 20.0
				var yy: float = lerpf(min_y - 6.0, max_y + 6.0, t)
				vband.append(Vector2(ix + sin(yy * 0.028 + float(col_i) + float(seed_v % 13) * 0.07) * 3.5, yy))
			stroke_in(vband, shape_pts, 18.0, "c97457", 0.3)
			stroke_in(vband, shape_pts, 4.0, "ad5b44", 0.36)
			var sband := PackedVector2Array()
			for p in vband:
				sband.append(p + Vector2(22.0, 0.0))
			stroke_in(sband, shape_pts, 9.0, "8da386", 0.28)
			ix += 46.0
			col_i += 1
		var hy: float = min_y + 14.0
		var row_i: int = 0
		while hy < max_y - 4.0:
			var hband := PackedVector2Array()
			for s in range(25):
				var t: float = float(s) / 24.0
				var xx: float = lerpf(min_x - 6.0, max_x + 6.0, t)
				hband.append(Vector2(xx, hy + sin(xx * 0.024 + float(row_i)) * 3.0))
			stroke_in(hband, shape_pts, 17.0, "c97457", 0.27)
			stroke_in(hband, shape_pts, 3.6, "ad5b44", 0.32)
			stroke_in(hband, shape_pts, 3.0, "fff0d0", 0.36)
			var hgreen := PackedVector2Array()
			for p in hband:
				hgreen.append(p + Vector2(0.0, 21.0))
			stroke_in(hgreen, shape_pts, 8.0, "8da386", 0.24)
			hy += 46.0
			row_i += 1
		# 软毯垂坠的明暗长褶，限制在毯内。
		for k in range(4):
			var fx: float = lerpf(min_x + 36.0, max_x - 30.0, float(k) / 3.0)
			var fold := bez(Vector2(fx, min_y + 20.0), Vector2(fx - 10.0, min_y + 68.0), Vector2(fx + 12.0, max_y - 64.0), Vector2(fx - 4.0, max_y - 12.0), 18)
			stroke_in(fold, shape_pts, 5.0, "b98754", 0.22)
		# 外轮廓再轻轻压一遍，保证色带不糊掉铅笔边。
		stroke(shape_pts, 3.2, "7b5a44", 0.72, 0, 0.08, 0.35, true)

	func yarn_ball(center: Vector2, r: float, hex: String, seed_v: int) -> void:
		ellipse(center.x + 3.0, center.y + r * 0.78, r * 1.02, r * 0.3, "6b4e3d", 0.0, 0.0, INK, 0.22)
		ellipse(center.x, center.y, r, r * 0.96, hex, 0.0, 3.0, INK, 1.0, 0.12, 0.08)
		var base := c(hex)
		var dark_hex: String = base.darkened(0.24).to_html(false)
		var light_hex: String = base.lightened(0.22).to_html(false)
		for k in range(6):
			var ang: float = float(k) * PI / 6.0 + float(seed_v % 7) * 0.05
			var band := ellipse_pts(center, r * 0.94, r * (0.36 + 0.06 * float(k % 3)), ang, 36)
			stroke(band, 2.4, dark_hex, 0.62, 1, 0.05, 0.35, true)
		for k in range(3):
			var ang2: float = float(k) * PI / 3.0 + 0.35
			stroke(ellipse_pts(center + Vector2(-r * 0.12, -r * 0.14), r * 0.78, r * 0.5, ang2, 28), 2.0, light_hex, 0.55, 1, 0.1, 0.4, true)

	func honey_jar(center: Vector2) -> void:
		# 圆润金黄罐身
		var body_local := PackedVector2Array([
			Vector2(-46, -62), Vector2(-22, -70), Vector2(22, -70), Vector2(46, -62),
			Vector2(60, -40), Vector2(65, -6), Vector2(62, 34), Vector2(50, 58),
			Vector2(24, 70), Vector2(-24, 70), Vector2(-50, 58), Vector2(-62, 34),
			Vector2(-65, -6), Vector2(-60, -40)])
		var body_pts: PackedVector2Array = xform(body_local, center, 0.0, Vector2.ONE)
		poly(body_pts, "eda62c", 4.0, "8a5628", 1.0, 0.9, 0.16, 0.07, true)
		# 蜂蜜透亮的暖金心部与琥珀底影
		wash(center.x + 4.0, center.y + 8.0, 52.0, 54.0, "ffd45c", 0.58, 351)
		ellipse(center.x, center.y + 52.0, 52.0, 16.0, "cf8620", 0.0, 0.0, INK, 0.32, 0.04, 0.05)
		stroke(bez(center + Vector2(-50.0, -34.0), center + Vector2(-58.0, -6.0), center + Vector2(-54.0, 20.0), center + Vector2(-44.0, 38.0), 14), 7.0, "fff1c4", 0.42, 1, 0.3, 0.4)
		stroke(bez(center + Vector2(-44.0, -36.0), center + Vector2(-49.0, -14.0), center + Vector2(-47.0, 4.0), center + Vector2(-42.0, 16.0), 12), 2.8, "fffbe8", 0.75, 1, 0.35, 0.3)

		# 手绘在罐身上的三瓣花（严格三片花瓣）
		flower_three(center + Vector2(-8.0, 10.0), 15.5, "d95f50", -0.3)
		flower_three(center + Vector2(26.0, 30.0), 13.0, "fff4da", 0.4)
		flower_three(center + Vector2(-17.0, 36.0), 10.5, "e06b58", 0.1)
		# 小绿叶把三朵花轻轻串起来
		ellipse(center.x + 6.0, center.y + 32.0, 7.0, 3.6, "8fa678", 0.5, 1.2, "5f7749", 0.85, 0.05)
		ellipse(center.x + 14.0, center.y + 44.0, 6.5, 3.4, "8fa678", -0.4, 1.2, "5f7749", 0.85, 0.05)

		# 两只圆滚滚小蜜蜂与点状飞行弧线
		honey_bee(center + Vector2(23.0, -24.0), 1.05, -0.18)
		honey_bee(center + Vector2(-13.0, -34.0), 0.74, 0.22)
		for dpos in [Vector2(-32.0, -26.0), Vector2(-36.0, -18.0), Vector2(42.0, -36.0), Vector2(46.0, -28.0)]:
			ellipse(center.x + dpos.x, center.y + dpos.y, 1.7, 1.7, "7a4e2b", 0.0, 0.0, INK, 0.65, 0.0, 0.0)

		# 格纹布盖（先画格纹布裙，再系麻绳蝴蝶结）
		gingham_cap(center)
		stroke(bez(center + Vector2(-47.0, -57.0), center + Vector2(-20.0, -52.0), center + Vector2(20.0, -52.0), center + Vector2(47.0, -57.0), 16), 5.0, "a67a48", 0.95, 1, 0.05, 0.3)
		ellipse(center.x - 12.0, center.y - 54.0, 12.0, 7.5, "c49a64", -0.35, 2.2, "7b5934", 0.98, 0.06)
		ellipse(center.x + 12.0, center.y - 54.0, 12.0, 7.5, "c49a64", 0.35, 2.2, "7b5934", 0.98, 0.06)
		ellipse(center.x, center.y - 54.0, 4.5, 4.5, "b3864f", 0.0, 1.6, "7b5934", 1.0, 0.04)
		stroke(bez(center + Vector2(-2.0, -52.0), center + Vector2(-10.0, -44.0), center + Vector2(-14.0, -36.0), center + Vector2(-18.0, -31.0), 8), 3.2, "a67a48", 0.9, 1)
		stroke(bez(center + Vector2(2.0, -52.0), center + Vector2(10.0, -43.0), center + Vector2(14.0, -36.0), center + Vector2(19.0, -33.0), 8), 3.2, "a67a48", 0.9, 1)

	func gingham_cap(center: Vector2) -> void:
		var cap_local := PackedVector2Array()
		# 圆润鼓起的布顶弧线
		for i in range(19):
			var a: float = PI + PI * float(i) / 18.0
			cap_local.append(Vector2(cos(a) * 49.0, -82.0 + sin(a) * 16.0))
		# 右侧垂裙
		cap_local.append(Vector2(58.0, -58.0))
		# 波浪小花边下摆（右向左）
		var scallops: int = 8
		for s in range(scallops * 4 + 1):
			var t: float = float(s) / float(scallops * 4)
			var x: float = lerpf(58.0, -58.0, t)
			var wave: float = sin(t * PI * float(scallops)) * 3.5
			cap_local.append(Vector2(x, -56.0 + wave))
		cap_local.append(Vector2(-49.0, -76.0))
		var cap_pts: PackedVector2Array = xform(cap_local, center, 0.0, Vector2.ONE)
		poly(cap_pts, "fff0d5", 0.0, INK, 1.0, 0.0, 0.05, 0.06)
		# 红白格纹：两组半透明红蜡笔带交叠成深浅格
		for gx in range(-56, 60, 19):
			var vb := PackedVector2Array()
			for k in range(12):
				var yy: float = lerpf(-102.0, -48.0, float(k) / 11.0)
				vb.append(center + Vector2(float(gx), yy))
			stroke_in(vb, cap_pts, 12.0, "d96452", 0.44)
		for gy in [-96.0, -82.0, -68.0]:
			var hb := PackedVector2Array()
			for k in range(15):
				var xx: float = lerpf(-62.0, 62.0, float(k) / 14.0)
				hb.append(center + Vector2(xx, float(gy)))
			stroke_in(hb, cap_pts, 11.0, "d96452", 0.4)
		stroke(cap_pts, 3.4, "8f4438", 0.9, 0, 0.08, 0.3, true)
		# 一圈清晰的小手缝针脚（等距小线段，不穿帮出布边）
		for sx in range(-46, 48, 9):
			var fx: float = (float(sx) + 58.0) / 116.0
			var wave_y: float = sin(fx * PI * float(scallops)) * 3.5
			var p1: Vector2 = center + Vector2(float(sx) - 2.2, -63.0 + wave_y)
			var p2: Vector2 = center + Vector2(float(sx) + 2.2, -62.0 + wave_y)
			stroke(PackedVector2Array([p1, p2]), 2.0, "9c4b3d", 0.82, 2, 0.1, 0.05)
		# 布顶柔亮高光
		stroke(ellipse_pts(center + Vector2(-8.0, -86.0), 30.0, 9.0, 0.0, 18, -2.5, -0.9), 3.0, "fffaf0", 0.72, 1)

	func flower_three(fc: Vector2, r: float, petal_hex: String, rot: float) -> void:
		# 三片圆润花瓣绕花心排成 120° 品字花
		for k in range(3):
			var a: float = rot - PI * 0.5 + TAU * float(k) / 3.0
			var pc: Vector2 = fc + Vector2(cos(a), sin(a)) * r * 0.52
			ellipse(pc.x, pc.y, r * 0.37, r * 0.55, petal_hex, a - PI * 0.5, 1.6, "9e5d49", 0.96, 0.05, 0.05)
		ellipse(fc.x, fc.y, r * 0.25, r * 0.25, "f2b93f", 0.0, 1.4, "9e6828", 0.98, 0.05, 0.04)

	func honey_bee(bc: Vector2, sc: float, rot: float) -> void:
		# 奶白半透明小翅膀先画在圆身子后
		var wl: Vector2 = lp(bc, -5.0 * sc, -11.0 * sc, rot, 1.0)
		var wr: Vector2 = lp(bc, 5.0 * sc, -11.0 * sc, rot, 1.0)
		ellipse(wl.x, wl.y, 10.0 * sc, 7.0 * sc, "f7fbf7", rot - 0.55, 1.8, "7d8b96", 0.92, 0.03, 0.04)
		ellipse(wr.x, wr.y, 10.0 * sc, 7.0 * sc, "f7fbf7", rot + 0.55, 1.8, "7d8b96", 0.92, 0.03, 0.04)
		# 身体外一圈淡奶白边，让它在金黄罐身上更跳
		ellipse(bc.x, bc.y, 16.0 * sc, 11.8 * sc, "fff3cf", rot, 0.0, INK, 0.7, 0.02, 0.03)
		ellipse(bc.x, bc.y, 14.0 * sc, 10.0 * sc, "f6c743", rot, 2.2, "5d3c28", 1.0, 0.1, 0.05)
		# 两道黑棕条纹沿椭圆弦长内缩，不出界
		for ox in [-4.5, 3.0]:
			var half_h: float = 10.0 * sc * sqrt(maxf(0.0, 1.0 - pow(ox * sc / (14.0 * sc), 2.0))) * 0.88
			var top_p: Vector2 = lp(bc, ox * sc, -half_h, rot, 1.0)
			var mid_p: Vector2 = lp(bc, (ox - 1.2) * sc, 0.0, rot, 1.0)
			var bot_p: Vector2 = lp(bc, ox * sc, half_h, rot, 1.0)
			stroke(PackedVector2Array([top_p, mid_p, bot_p]), 3.4 * sc, "5d3c28", 0.94, 2, 0.12, 0.1)
		# 小圆头、亮点眼睛与小触角
		var head_p: Vector2 = lp(bc, 13.0 * sc, -0.5 * sc, rot, 1.0)
		ellipse(head_p.x, head_p.y, 6.4 * sc, 6.2 * sc, "5d3c28", rot, 1.2, "4a2e20", 0.98, 0.04, 0.03)
		ellipse(head_p.x + 1.4 * sc, head_p.y - 1.4 * sc, 1.8 * sc, 1.8 * sc, "ffffff", 0.0, 0.0, INK, 0.9, 0.0, 0.0)
		stroke(PackedVector2Array([lp(bc, 15.0 * sc, -5.0 * sc, rot, 1.0), lp(bc, 18.0 * sc, -11.0 * sc, rot, 1.0)]), 1.8, "5d3c28", 0.9, 2)

	func leaning_picture_book(center: Vector2, bw: float, bh: float, rot: float) -> void:
		ellipse(center.x + 12.0, center.y + bh * 0.5, bw * 0.52, 16.0, "5c4336", rot, 0.0, INK, 0.22)
		# 米白纸页厚度块与三道书页线
		var page_c: Vector2 = center + Vector2(6.0, 1.0).rotated(rot)
		poly(rrect_pts(page_c, bw, bh, 10.0, rot), "fbf0d5", 2.8, "8f6d52", 1.0, 0.8, 0.05, 0.05)
		for k in range(3):
			var a: Vector2 = lp(page_c, bw * 0.48 - float(k) * 2.4, -bh * 0.44, rot, 1.0)
			var b: Vector2 = lp(page_c, bw * 0.48 - float(k) * 2.4, bh * 0.45, rot, 1.0)
			stroke(PackedVector2Array([a, b]), 1.2, "d8c29c", 0.65, 1)
		# 红色布面精装封皮（呼应屋内绘本的红壳与金星）
		poly(rrect_pts(center, bw, bh, 10.0, rot), "b94740", 3.6, "6e2f2b", 1.0, 0.9, 0.12, 0.07)
		poly(rrect_pts(center + Vector2(2.0, 0.0).rotated(rot), bw - 28.0, bh - 34.0, 8.0, rot), "c9584b", 2.0, "f1c77d", 0.85, 0.5, 0.08, 0.06)
		# 封面纯图案：一颗大金星与小蓝星、圆月点，没有任何文字
		poly(star_pts(center + Vector2(4.0, -12.0).rotated(rot), 27.0, 12.0, rot - PI * 0.5, 5), "f4c966", 2.2, "8f4b32", 0.96, 0.85, 0.06, 0.05)
		poly(star_pts(center + Vector2(-26.0, -48.0).rotated(rot), 9.0, 4.0, rot, 5), "8ec0e8", 0.0, INK, 0.9, 0.0, 0.04, 0.04)
		ellipse(center.x - 20.0, center.y + 34.0, 6.0, 6.0, "f4c966", 0.0, 1.4, "8f4b32", 0.9, 0.04)

	func plump_blue_pillow(center: Vector2, rx: float, ry: float, rot: float) -> void:
		var local_pts := PackedVector2Array([
			Vector2(-0.86, -0.9), Vector2(-0.3, -1.0), Vector2(0.3, -0.99), Vector2(0.86, -0.88),
			Vector2(1.0, -0.42), Vector2(0.96, 0.24), Vector2(0.9, 0.88), Vector2(0.32, 1.0),
			Vector2(-0.32, 1.0), Vector2(-0.88, 0.88), Vector2(-0.99, 0.26), Vector2(-0.98, -0.38)])
		poly(xform(local_pts, center, rot, Vector2(rx, ry)), "6fa6de", 3.8, "3d6296", 1.0, 0.9, 0.15, 0.08, true)
		# 抱枕滚边与四角捏褶
		stroke(xform(rrect_pts(Vector2.ZERO, 1.68, 1.76, 0.28), center, rot, Vector2(rx * 0.9, ry * 0.9)), 2.4, "a5cdf2", 0.55, 1, 0.1, 0.4, true)
		for corner in [Vector2(-0.78, -0.78), Vector2(0.78, -0.78), Vector2(0.78, 0.78), Vector2(-0.78, 0.78)]:
			var a: Vector2 = center + Vector2(corner.x * rx, corner.y * ry).rotated(rot)
			var b: Vector2 = center + Vector2(corner.x * rx * 0.66, corner.y * ry * 0.66).rotated(rot)
			stroke(PackedVector2Array([a, b]), 3.0, "4d82be", 0.45, 1, 0.3, 0.2)
		for sc_pos in [Vector2(-0.22, -0.38), Vector2(0.28, 0.12), Vector2(-0.18, 0.42)]:
			var stc: Vector2 = center + Vector2(sc_pos.x * rx, sc_pos.y * ry).rotated(rot)
			poly(star_pts(stc, 11.0, 5.0, rot - 0.2, 5), "f8ecc6", 0.0, INK, 0.82, 0.0, 0.04, 0.05)
		wash(center.x - rx * 0.42, center.y - ry * 0.3, rx * 0.46, ry * 0.5, "d5ebff", 0.24, 371)
