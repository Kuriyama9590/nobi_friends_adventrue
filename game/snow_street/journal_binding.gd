extends Control
## 冬日手帐的自绘装帧：松针绿布面封壳、米白叠页、金属装订环、织带金线与五小只头像贴纸。
## 全部纯视觉绘制，mouse_filter 恒为 IGNORE，不遮挡文字、不拦截真实按钮回调。

const FACE = preload("res://snow_street/badges.res")
const PINE_CLOTH := Color("1f4d40")
const GOLD_LINE := Color("f0c66e")
const HERO_TINTS: Array[Color] = [
	Color("e58d87"), Color("74b5c2"), Color("e2ab4c"), Color("b297c6"), Color("9cb96e")
]

static var _paper_tex: ImageTexture
static var _cloth_tex: ImageTexture
static var _tex_ready := false

var mode := "book"
var tab_key := ""
var tab_active := false
var phone_mode := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func attach(host: Control, draw_mode: String, key := "", active := false) -> Control:
	mode = draw_mode
	tab_key = key
	tab_active = active
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return self


static func _ensure_tex() -> void:
	if _tex_ready:
		return
	_tex_ready = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 122401
	# 极细纸纹：低透明度的暖褐纤维点与米白棉丝，不产生脏点或视觉噪声。
	var paper := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	paper.fill(Color(0, 0, 0, 0))
	for y in 96:
		for x in 96:
			var r := rng.randf()
			if r < 0.20:
				paper.set_pixel(x, y, Color(0.42, 0.30, 0.16, rng.randf_range(0.016, 0.036)))
			elif r < 0.42:
				paper.set_pixel(x, y, Color(1.0, 0.99, 0.94, rng.randf_range(0.08, 0.18)))
	for i in 26:
		var fx := rng.randi_range(1, 92)
		var fy := rng.randi_range(1, 94)
		for k in rng.randi_range(1, 3):
			if fx + k < 96:
				paper.set_pixel(fx + k, fy, Color(0.48, 0.35, 0.2, 0.05))
	paper.generate_mipmaps()
	_paper_tex = ImageTexture.create_from_image(paper)
	# 布面织纹：经纬交错的细格，叠加在松针绿底上像真实的棉布封壳。
	var cloth := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	cloth.fill(Color(0, 0, 0, 0))
	for y in 8:
		for x in 8:
			if (int(x / 2) + int(y / 2)) % 2 == 0:
				cloth.set_pixel(x, y, Color(0.85, 0.96, 0.88, 0.06 if y % 2 == 0 else 0.03))
			else:
				cloth.set_pixel(x, y, Color(0.02, 0.08, 0.05, 0.08 if x % 2 == 0 else 0.04))
	cloth.generate_mipmaps()
	_cloth_tex = ImageTexture.create_from_image(cloth)


static func _round_pts(r: Rect2, rad: float, steps := 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var rc := minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var centers := [
		Vector2(r.position.x + rc, r.position.y + rc),
		Vector2(r.end.x - rc, r.position.y + rc),
		Vector2(r.end.x - rc, r.end.y - rc),
		Vector2(r.position.x + rc, r.end.y - rc)
	]
	for c in 4:
		var a0 := PI + float(c) * PI * 0.5
		for s in range(steps + 1):
			var a := a0 + PI * 0.5 * float(s) / float(steps)
			pts.append(centers[c] + Vector2(cos(a), sin(a)) * rc)
	return pts


static func _rot_pts(local_pts: PackedVector2Array, at: Vector2, deg: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cr := cos(deg_to_rad(deg))
	var sr := sin(deg_to_rad(deg))
	for p in local_pts:
		out.append(Vector2(p.x * cr - p.y * sr, p.x * sr + p.y * cr) + at)
	return out


func _draw_card(r: Rect2, rad: int, bg: Color, shade_a := 0.0, shade_y := 2.0, shade_size := 4) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(rad)
	s.anti_aliasing = true
	if shade_a > 0.0:
		s.shadow_color = Color(0.30, 0.19, 0.10, shade_a)
		s.shadow_size = shade_size
		s.shadow_offset = Vector2(0, shade_y)
	draw_style_box(s, r)


func _draw_outline(r: Rect2, rad: float, col: Color, width := 1.1) -> void:
	var pts := _round_pts(r, rad)
	pts.append(pts[0])
	draw_polyline(pts, col, width, true)


func _fill_round_local(r: Rect2, rad: float, col: Color) -> void:
	draw_colored_polygon(_round_pts(r, rad), col)


static func _star_pts(center: Vector2, ro: float, ri: float, rot := -PI * 0.5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var rad := ro if i % 2 == 0 else ri
		pts.append(center + Vector2(cos(rot + i * PI / 5.0), sin(rot + i * PI / 5.0)) * rad)
	return pts


func _draw_star(center: Vector2, ro: float, ri: float, col: Color, rot := -PI * 0.5) -> void:
	draw_colored_polygon(_star_pts(center, ro, ri, rot), col)


func _draw_sparkle(center: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0, -r), center + Vector2(r * 0.28, -r * 0.28),
		center + Vector2(r, 0), center + Vector2(r * 0.28, r * 0.28),
		center + Vector2(0, r), center + Vector2(-r * 0.28, r * 0.28),
		center + Vector2(-r, 0), center + Vector2(-r * 0.28, -r * 0.28)
	])
	draw_colored_polygon(pts, col)


func _draw_snowflake(center: Vector2, r: float, col: Color, width := 1.15) -> void:
	for k in 6:
		var a := float(k) * PI / 3.0
		var dir := Vector2(cos(a), sin(a))
		var side := Vector2(-sin(a), cos(a))
		draw_line(center, center + dir * r, col, width, true)
		var root := center + dir * r * 0.55
		draw_line(root, root + dir * r * 0.26 + side * r * 0.22, col, width * 0.85, true)
		draw_line(root, root + dir * r * 0.26 - side * r * 0.22, col, width * 0.85, true)


static func _leaf_pts(from: Vector2, to: Vector2, half_w: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var axis := to - from
	var len_v := axis.length()
	var dir := axis / maxf(len_v, 0.01)
	var side := Vector2(-dir.y, dir.x)
	for i in range(17):
		var t := float(i) / 16.0
		var lobe := 1.0 + 0.22 * sin(t * PI * 5.0)
		pts.append(from + axis * t + side * sin(t * PI) * half_w * lobe)
	for i in range(16, -1, -1):
		var t := float(i) / 16.0
		var lobe := 1.0 + 0.22 * sin(t * PI * 5.0)
		pts.append(from + axis * t - side * sin(t * PI) * half_w * lobe)
	return pts


func _draw_holly(pos: Vector2, u := 1.0) -> void:
	# 两片弯叶 + 三颗小浆果，节制的角落点缀。
	var shifted_a := PackedVector2Array()
	for p in _rot_pts(_leaf_pts(Vector2(-2, 2), Vector2(-20, -10), 5.2), Vector2.ZERO, -7.0):
		shifted_a.append(pos + p * u)
	draw_colored_polygon(shifted_a, Color("2c6b4d"))
	var shifted_b := PackedVector2Array()
	for p in _rot_pts(_leaf_pts(Vector2(2, 2), Vector2(19, -11), 5.0), Vector2.ZERO, 8.0):
		shifted_b.append(pos + p * u)
	draw_colored_polygon(shifted_b, Color("255c41"))
	draw_line(pos + Vector2(-3, 1) * u, pos + Vector2(-17, -8) * u, Color(0.62, 0.82, 0.66, 0.55), 1.0, true)
	draw_line(pos + Vector2(3, 1) * u, pos + Vector2(16, -9) * u, Color(0.62, 0.82, 0.66, 0.5), 1.0, true)
	for b in [Vector3(-4, 5, 3.6), Vector3(4, 4.5, 3.6), Vector3(0, 10, 3.5)]:
		var bc := pos + Vector2(b.x, b.y) * u
		draw_circle(bc + Vector2(0, 0.8) * u, b.z * u, Color(0.25, 0.12, 0.08, 0.18), true, -1, true)
		draw_circle(bc, b.z * u, Color("c84743"), true, -1, true)
		draw_circle(bc + Vector2(-1.1, -1.1) * u, b.z * 0.32 * u, Color(1, 0.88, 0.82, 0.85), true, -1, true)


func _draw() -> void:
	_ensure_tex()
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	match mode:
		"book":
			_draw_book()
		"divider":
			_draw_divider()
		"memory":
			_draw_memory()
		"tab":
			_draw_tab_art()


func _draw_book() -> void:
	var w := size.x
	var h := size.y
	var big := w > 980.0
	var left_w := 272.0 if big else 224.0
	var seam := 302.0 if big else 254.0
	var cover_r := Rect2(-45.0, -37.0, w + 95.0, h + 69.0)

	# 松针绿布面封壳 + 经纬织纹 + 极细烫金边线。
	_draw_card(cover_r, 18, PINE_CLOTH, 0.14, 3.0, 6)
	draw_texture_rect(_cloth_tex, cover_r, true, Color(1, 1, 1, 0.95))
	_draw_outline(cover_r.grow_individual(-5.5, -5.5, -5.5, -5.5), 13.0, Color(0.86, 0.71, 0.42, 0.40), 1.1)
	_draw_outline(cover_r.grow_individual(-7.5, -7.5, -7.5, -7.5), 12.0, Color(0.04, 0.12, 0.09, 0.22), 0.9)

	# 米白叠页：下方三层错开的纸边，像一沓厚实的暖棉纸。
	var pages := Rect2(-29.0, -22.0, w + 62.0, h + 37.0)
	_draw_card(Rect2(pages.position + Vector2(0, 7), pages.size), 11, Color("e5d7b8"))
	_draw_card(Rect2(pages.position + Vector2(0, 3.5), pages.size), 11, Color("efe4cb"))
	_draw_card(pages, 10, Color("fdf9ef"), 0.12, 1.5, 3)
	for j in 4:
		var yy := h + 16.6 + float(j) * 1.55
		draw_line(Vector2(-24.0, yy), Vector2(w + 27.0, yy), Color(0.58, 0.46, 0.30, 0.22), 0.85, true)

	# 左页略暖、右页干净留白，中间用书脊沟槽过渡。
	draw_colored_polygon(_round_pts(Rect2(-28.5, -21.5, seam + 28.5, h + 36.0), 9.0), Color("f7f0e1"))
	draw_texture_rect(_paper_tex, pages, true, Color(1, 1, 1, 0.85))

	# 纸张嵌入封壳的阴影与书脊弯折渐变。
	for i in range(-36, 37):
		var a := 0.135 * exp(-pow(absf(float(i)) / 10.5, 1.5))
		draw_line(Vector2(seam + i, -22.0), Vector2(seam + i, h + 15.0), Color(0.35, 0.23, 0.12, a), 1.15)
	draw_line(Vector2(seam - 33, -21), Vector2(seam - 33, h + 14), Color(1, 1, 0.97, 0.30), 1.5, true)
	draw_line(Vector2(seam + 33, -21), Vector2(seam + 33, h + 14), Color(1, 1, 0.97, 0.30), 1.5, true)
	draw_line(Vector2(-27.5, -18), Vector2(-27.5, h + 12), Color(0.34, 0.23, 0.12, 0.07), 4.0, true)

	# 金属装订：六个独立活页环，带纸孔、金属厚度与高光。
	for r_i in 6:
		var cy := lerpf(44.0, h - 38.0, float(r_i) / 5.0)
		_draw_ring(seam, cy)

	# 左页标题右上方的一小枝冬青，避开标题文字；右上纸边一枚淡金雪花。
	_draw_holly(Vector2(left_w - 26.0, 6.0), 0.92 if not big else 1.05)
	_draw_snowflake(Vector2(w + 19.0, -12.5), 5.4, Color(0.76, 0.58, 0.28, 0.46), 1.0)


func _draw_ring(seam: float, cy: float) -> void:
	# 半宽 20 的黄铜拱形金属段：两端插进纸孔，不画闭合椭圆，不贴右页文字。
	var hw := 20.0
	var ry := 14.5
	var arch := PackedVector2Array()
	for k in 25:
		var a := PI + float(k) / 24.0 * PI
		arch.append(Vector2(seam + cos(a) * hw, cy + sin(a) * ry))

	# 贴近纸面的局部弧影：只落在拱腹下方，随高度衰减，不在两端拉成圈。
	var sh0 := PackedVector2Array()
	var sh1 := PackedVector2Array()
	var sh2 := PackedVector2Array()
	for k in range(4, 21):
		var p: Vector2 = arch[k]
		sh0.append(Vector2(p.x + 1.6, cy + 5.5 + (p.y - cy + ry) * 0.28))
		sh1.append(sh0[sh0.size() - 1] + Vector2(0, 0.4))
		sh2.append(sh1[sh1.size() - 1])
	draw_polyline(sh0, Color(0.34, 0.23, 0.12, 0.05), 8.5, true)
	draw_polyline(sh1, Color(0.34, 0.23, 0.12, 0.065), 4.8, true)
	draw_polyline(sh2, Color(0.32, 0.21, 0.10, 0.08), 2.4, true)

	# 小圆纸孔：浅金压痕圈、下沿纸边反光、上壁暗部形成穿孔深度。
	for side in [-1.0, 1.0]:
		var hc := Vector2(seam + side * hw, cy)
		draw_circle(hc + Vector2(0, 1.0), 5.9, Color(0.72, 0.56, 0.30, 0.20), true, -1, true)
		draw_arc(hc, 5.0, 0, TAU, 36, Color(0.81, 0.63, 0.32, 0.80), 1.25, true)
		draw_arc(hc, 4.4, 0.08 * PI, 0.92 * PI, 14, Color(1.0, 0.96, 0.84, 0.78), 1.0, true)
		draw_circle(hc, 3.5, Color(0.29, 0.21, 0.13, 0.90), true, -1, true)
		draw_arc(hc, 2.7, PI * 1.08, PI * 1.92, 12, Color(0.14, 0.09, 0.05, 0.78), 1.5, true)

	# 黄铜圆柱厚度：深铜底沿下移、暖黄铜主体、上亮带与高光芯。
	var under := PackedVector2Array()
	var topband := PackedVector2Array()
	var spec := PackedVector2Array()
	var glint := PackedVector2Array()
	for p in arch:
		under.append(p + Vector2(0.2, 1.25))
		topband.append(p + Vector2(0, -0.65))
	for k in range(3, 22):
		spec.append(arch[k] + Vector2(0, -1.25))
	for k in range(6, 14):
		glint.append(arch[k] + Vector2(0, -1.35))
	draw_polyline(under, Color("765324"), 5.5, true)
	draw_polyline(arch, Color("c89c4f"), 4.7, true)
	draw_polyline(topband, Color("e7c477"), 2.6, true)
	draw_polyline(spec, Color("fff0c4"), 1.15, true)
	draw_polyline(glint, Color(1, 0.98, 0.88, 0.85), 0.9, true)

	# 孔口暗缘压住拱端收口，让金属末端真正没入纸孔。
	for side in [-1.0, 1.0]:
		var hc := Vector2(seam + side * hw, cy)
		draw_circle(hc, 2.3, Color(0.23, 0.16, 0.10, 0.85), true, -1, true)
		draw_arc(hc, 3.8, 0.15 * PI, 0.85 * PI, 10, Color(0.16, 0.11, 0.06, 0.42), 1.2, true)


func _draw_divider() -> void:
	var y := size.y * 0.5
	draw_line(Vector2(2, y), Vector2(size.x - 38, y), Color(0.73, 0.57, 0.34, 0.42), 1.0, true)
	_draw_sparkle(Vector2(size.x - 27.0, y), 4.2, Color(0.88, 0.68, 0.32, 0.85))
	_draw_snowflake(Vector2(size.x - 12.0, y), 4.6, Color(0.28, 0.50, 0.42, 0.55), 0.95)


func _draw_memory() -> void:
	var card := Rect2(3.0, 7.0, size.x - 6.0, size.y - 14.0)
	_draw_card(card, 10, Color("fffbf2"), 0.10, 2.0, 4)
	_draw_outline(card.grow_individual(-3.0, -3.0, -3.0, -3.0), 8.0, Color(0.75, 0.58, 0.36, 0.16), 0.9)
	# 两条半透明纸胶带角贴，像亲手贴进手帐的小卡片。
	_draw_tape(Vector2(21.0, 8.5), -0.34, Color(0.92, 0.76, 0.42, 0.62))
	_draw_tape(Vector2(size.x - 21.0, 8.5), 0.32, Color(0.60, 0.79, 0.68, 0.62))

	var step := (size.x - 24.0) / 5.0
	var r := minf(20.5, step * 0.44)
	var cy := card.position.y + card.size.y * 0.5 + 2.0
	for i in 5:
		var cx := 12.0 + step * (float(i) + 0.5)
		var c := Vector2(cx, cy)
		draw_circle(c + Vector2(0, 1.6), r + 2.5, Color(0.30, 0.20, 0.10, 0.13), true, -1, true)
		draw_circle(c, r + 2.5, Color("fffdf8"), true, -1, true)
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var src_c := Vector2(i * 192 + 96, 78 if i == 4 else 85)
		var span := 156.0
		for k in 36:
			var a := float(k) / 36.0 * TAU
			var unit := Vector2(cos(a), sin(a))
			pts.append(c + unit * r)
			uvs.append((src_c + unit * span * 0.5) / Vector2(960.0, 192.0))
		draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, FACE)
		draw_arc(c, r + 1.2, 0, TAU, 40, HERO_TINTS[i], 1.5, true)
	_draw_sparkle(Vector2(size.x - 16.0, 11.5), 4.0, Color(0.91, 0.72, 0.34, 0.9))


func _draw_tape(at: Vector2, rot: float, col: Color) -> void:
	var local := PackedVector2Array([Vector2(-11, -4.5), Vector2(11, -4.5), Vector2(10.2, 4.5), Vector2(-10.5, 4.5)])
	draw_colored_polygon(_rot_pts(local, at, rot), col)
	draw_line(at + Vector2(-7, -4).rotated(rot), at + Vector2(-7, 4).rotated(rot), Color(1, 1, 1, 0.25), 1.0)
	draw_line(at + Vector2(5, -4).rotated(rot), at + Vector2(5, 4).rotated(rot), Color(1, 1, 1, 0.25), 1.0)


# 以下为左页 8 个页签按钮的专用图标与织带金线绘制（40×40 局部坐标系）。

func _draw_tab_art() -> void:
	var mid := size.y * 0.5
	if tab_active:
		for yy in range(11, maxi(12, int(size.y) - 10), 3):
			draw_line(Vector2(12.0, yy), Vector2(size.x - 12.0, yy), Color(1.0, 0.91, 0.80, 0.065), 1.0)
		for y in [6.5, size.y - 6.5]:
			draw_line(Vector2(13.0, y), Vector2(size.x - 13.0, y), GOLD_LINE, 1.35, true)
		for y in [9.3, size.y - 9.3]:
			draw_line(Vector2(13.0, y), Vector2(size.x - 13.0, y), Color(0.97, 0.81, 0.46, 0.52), 0.8, true)
		_draw_sparkle(Vector2(size.x - 18.0, mid), 5.0, Color("f5d47c"))

	var center := Vector2(29.5 if phone_mode else 27.0, mid)
	var u := clampf((size.y / 50.0) * (1.10 if phone_mode else 1.0), 0.90, 1.22)
	draw_set_transform(center, 0.0, Vector2(u, u))
	match tab_key:
		"心愿":
			_icon_pot()
		"委托":
			_icon_mail()
		"家居":
			_icon_sweater()
		"朋友":
			_icon_friends()
		"相约":
			_icon_bell()
		"留影":
			_icon_camera()
		"布置":
			_icon_tree()
		"平安夜":
			_icon_bauble()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _icon_pot() -> void:
	# 心愿·晚饭计划：带小金星的手绘汤锅
	draw_line(Vector2(-6, -15), Vector2(-8, -20), Color(0.70, 0.56, 0.44, 0.50), 1.5, true)
	draw_line(Vector2(4, -15), Vector2(6, -20), Color(0.70, 0.56, 0.44, 0.50), 1.5, true)
	_fill_round_local(Rect2(-19.5, -4, 5, 8), 2.0, Color("c98e3e"))
	_fill_round_local(Rect2(14.5, -4, 5, 8), 2.0, Color("c98e3e"))
	_fill_round_local(Rect2(-15.5, -6, 31, 21), 6.0, Color("c9554b"))
	draw_colored_polygon(PackedVector2Array([Vector2(-13.5, 8), Vector2(13.5, 8), Vector2(10.5, 14.5), Vector2(-10.5, 14.5)]), Color("b0433c"))
	draw_line(Vector2(-11, -2), Vector2(-11, 6), Color(1, 0.85, 0.78, 0.40), 2.2, true)
	# 锅盖椭圆与金色小把手
	draw_colored_polygon(_ellipse_pts(Vector2(0, -6.5), 16.0, 4.4), Color("f8ecd2"))
	draw_circle(Vector2(0, -10.5), 3.0, Color("e0a949"), true, -1, true)
	_draw_star(Vector2(0, 3.2), 5.4, 2.6, Color("f8d16c"))


func _ellipse_pts(center: Vector2, rx: float, ry: float, n := 28) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n:
		var a := float(k) / float(n) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _icon_mail() -> void:
	# 委托·街坊来信：露出信纸的火漆封信封，微倾 6 度
	draw_colored_polygon(_rot_pts(_round_pts(Rect2(-13, -16, 26, 15), 2.0), Vector2.ZERO, -7.0), Color("fffdf6"))
	draw_line(Vector2(-8, -11), Vector2(8, -12), Color(0.55, 0.62, 0.56, 0.5), 1.2)
	draw_line(Vector2(-8, -7.5), Vector2(4, -8), Color(0.55, 0.62, 0.56, 0.4), 1.2)
	var body := _rot_pts(_round_pts(Rect2(-18, -10.5, 36, 24), 3.5), Vector2.ZERO, -7.0)
	draw_colored_polygon(body, Color("f1dfba"))
	var flap := _rot_pts(PackedVector2Array([Vector2(-17.5, -10), Vector2(0, 3.5), Vector2(17.5, -10), Vector2(17.5, -6.5), Vector2(0, 6.5), Vector2(-17.5, -6.5)]), Vector2.ZERO, -7.0)
	draw_colored_polygon(flap, Color("fff4dc"))
	var seal_c := Vector2(0, 3.0).rotated(deg_to_rad(-7.0))
	draw_circle(seal_c, 5.6, Color("c44b47"), true, -1, true)
	draw_circle(seal_c, 3.9, Color("d65c55"), true, -1, true)
	_draw_sparkle(seal_c, 2.6, Color("f8dfb2"))


func _icon_sweater() -> void:
	# 家居与新衣：莓红雪花纹小毛衣
	var pts := PackedVector2Array([
		Vector2(-8.5, -14), Vector2(-15, -12), Vector2(-21, 1), Vector2(-15, 4.5),
		Vector2(-12.5, -2.5), Vector2(-12.5, 14.5), Vector2(12.5, 14.5), Vector2(12.5, -2.5),
		Vector2(15, 4.5), Vector2(21, 1), Vector2(15, -12), Vector2(8.5, -14)
	])
	draw_colored_polygon(pts, Color("c6504c"))
	draw_colored_polygon(_round_pts(Rect2(-12.5, 11, 25, 3.6), 1.0), Color("a93f3b"))
	_fill_round_local(Rect2(-8.5, -15.2, 17, 5.2), 2.2, Color("faefd8"))
	var zig := PackedVector2Array([Vector2(-11, 2.5), Vector2(-7.5, -0.8), Vector2(-4, 2.5), Vector2(0, -0.8), Vector2(4, 2.5), Vector2(7.5, -0.8), Vector2(11, 2.5)])
	draw_polyline(zig, Color("faefd8"), 1.8, true)
	for x in [-8.0, -2.5, 3.0, 8.5]:
		draw_circle(Vector2(x, 6.2), 1.0, Color("f5c86b"), true, -1, true)
	draw_line(Vector2(-17.5, -7.5), Vector2(-18.5, -4.5), Color(1, 0.9, 0.82, 0.32), 1.6, true)


func _icon_friends() -> void:
	# 朋友·拜访朋友：两颗靠在一起的心与小星光
	_draw_heart(Vector2(-6.0, 2.0), 12.5, -10.0, Color("c74e54"), Color("a93c43"))
	_draw_heart(Vector2(6.5, 0.0), 11.5, 11.0, Color("eda06b"), Color("cf804f"))
	_draw_sparkle(Vector2(10.0, -13.5), 4.4, Color("f1c45d"))


func _draw_heart(at: Vector2, size_h: float, deg: float, col: Color, shade: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(33):
		var t := float(i) / 32.0 * TAU
		# 标准心形参数曲线，缩小到合适比例
		var x := 16.0 * pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(Vector2(x, y) * (size_h / 26.0))
	var out := _rot_pts(pts, at, deg)
	draw_colored_polygon(out, col)
	# 左上半边柔光
	var hi := PackedVector2Array()
	for i in range(6, 15):
		hi.append(out[i].lerp(at, 0.18))
	draw_polyline(hi, Color(1, 0.92, 0.88, 0.42), 1.6, true)


func _icon_bell() -> void:
	# 相约·伙伴邀约：系莓红蝴蝶结的小铜铃
	# 蝴蝶结两条飘带
	draw_colored_polygon(PackedVector2Array([Vector2(-2, -11), Vector2(-7, -4), Vector2(-4, -5), Vector2(-4, -3)]), Color("b53e3c"))
	draw_colored_polygon(PackedVector2Array([Vector2(2, -11), Vector2(7, -4), Vector2(4, -5), Vector2(4, -3)]), Color("b53e3c"))
	# 铃身圆拱（上半圆弧从 PI 到 2PI，sin 为负即向上弯起）
	var dome := PackedVector2Array()
	for k in range(17):
		var a := PI + float(k) / 16.0 * PI
		dome.append(Vector2(cos(a) * 9.5, -1.5 + sin(a) * 9.5))
	dome.append(Vector2(14.0, 10.5))
	dome.append(Vector2(-14.0, 10.5))
	draw_colored_polygon(dome, Color("e3aa4c"))
	# 右侧暗面与左侧高光，让铜铃有体积
	draw_colored_polygon(PackedVector2Array([Vector2(3.5, -9), Vector2(9.5, -1.5), Vector2(14, 10.5), Vector2(6, 10.5), Vector2(4.5, -1)]), Color("c98b35"))
	draw_line(Vector2(-6.5, -3.5), Vector2(-9.5, 7.5), Color(1, 0.93, 0.72, 0.7), 2.0, true)
	_fill_round_local(Rect2(-15, 9.5, 30, 3.8), 1.8, Color("c38731"))
	draw_circle(Vector2(0, 14.0), 3.2, Color("9e6524"), true, -1, true)
	# 顶部蝴蝶结
	draw_circle(Vector2(-6.0, -12.5), 4.6, Color("c94d49"), true, -1, true)
	draw_circle(Vector2(6.0, -12.5), 4.6, Color("c94d49"), true, -1, true)
	draw_circle(Vector2(-6.5, -13.0), 2.2, Color("dc6b62"), true, -1, true)
	draw_circle(Vector2(5.5, -13.0), 2.2, Color("dc6b62"), true, -1, true)
	draw_circle(Vector2(0, -11.8), 2.8, Color("ab3735"), true, -1, true)


func _icon_camera() -> void:
	# 留影·相册：松绿奶油小相机
	_fill_round_local(Rect2(-8.5, -15, 17, 6), 2.0, Color("f4e8cf"))
	_fill_round_local(Rect2(9.5, -12.5, 5.5, 3), 1.0, Color("eab854"))
	_fill_round_local(Rect2(-18, -10.5, 36, 24.5), 5.0, Color("4f8d7a"))
	_fill_round_local(Rect2(-18, -0.5, 36, 14.5), 4.5, Color("3d7563"))
	_fill_round_local(Rect2(-18, -10.5, 36, 9.5), 4.0, Color("f6ecd6"))
	draw_circle(Vector2(0, 2.0), 10.0, Color("fbf3df"), true, -1, true)
	draw_circle(Vector2(0, 2.0), 7.2, Color("2c564c"), true, -1, true)
	draw_circle(Vector2(0, 2.0), 4.8, Color("86c2bf"), true, -1, true)
	draw_circle(Vector2(-1.8, 0.2), 1.6, Color("f2fbf9"), true, -1, true)
	draw_circle(Vector2(12.5, -6.5), 1.5, Color("e7b34f"), true, -1, true)


func _icon_tree() -> void:
	# 布置·房间布置：陶盆小松树与彩灯
	_draw_star(Vector2(0, -18.5), 4.6, 2.1, Color("f3c55e"))
	draw_colored_polygon(PackedVector2Array([Vector2(0, -16), Vector2(-9, -4), Vector2(9, -4)]), Color("5aa378"))
	draw_colored_polygon(PackedVector2Array([Vector2(0, -11), Vector2(-12.5, 2), Vector2(12.5, 2)]), Color("4b916a"))
	draw_colored_polygon(PackedVector2Array([Vector2(0, -5), Vector2(-15, 9), Vector2(15, 9)]), Color("3b7d5c"))
	for p in [Vector2(-5, 3), Vector2(5.5, 5.5), Vector2(-7, -3), Vector2(6, -5)]:
		draw_circle(p, 1.6, Color("d9534e"), true, -1, true)
	draw_circle(Vector2(0, -0.5), 1.4, Color("f5cb64"), true, -1, true)
	draw_colored_polygon(PackedVector2Array([Vector2(-9.5, 9.5), Vector2(9.5, 9.5), Vector2(7.2, 18), Vector2(-7.2, 18)]), Color("c86b4c"))
	_fill_round_local(Rect2(-10.8, 8.0, 21.6, 4.0), 1.5, Color("d97f5f"))


func _icon_bauble() -> void:
	# 平安夜·今晚挤一挤：挂着金帽的莓红彩球
	draw_line(Vector2(0, -20), Vector2(0, -16), Color("b98a3a"), 1.5, true)
	_fill_round_local(Rect2(-4.2, -16.5, 8.4, 5.0), 1.2, Color("dca94b"))
	draw_circle(Vector2(0, 2.5), 13.5, Color("c64b4c"), true, -1, true)
	draw_colored_polygon(_arc_sector(Vector2(0, 2.5), 13.5, -0.35, 1.45), Color("ad393c"))
	draw_colored_polygon(_ellipse_pts(Vector2(-5.5, -3.0), 3.6, 5.2), Color(0.98, 0.62, 0.58, 0.45))
	_draw_snowflake(Vector2(0.5, 2.5), 6.2, Color("fbe8c8"), 1.2)
	_draw_sparkle(Vector2(9.5, -8.5), 3.4, Color("f3ca68"))


func _arc_sector(c: Vector2, r: float, a0: float, a1: float) -> PackedVector2Array:
	var pts := PackedVector2Array([c])
	for k in range(17):
		var a := lerpf(a0, a1, float(k) / 16.0)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts
