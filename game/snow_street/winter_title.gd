extends CanvasLayer
## 日常游戏的封面。沿用圣诞篇的应用标识与存档目录。
## 由主会话 new() 后 add_child，再调用 present(g, has_save) 创建与呈现界面。
## start / resume / quit_button 的信号、页面切换与镜头取景全部留给主会话处理。

const PINE := Color("21594e")
const PINE_HOVER := Color("2b6b5d")
const PINE_PRESS := Color("173f35")
const CREAM := Color("fff6df")
const BERRY := Color("a22e41")
const INK := Color("4d2c27")
const NARR_INK := Color("6b4439")
const GAME_TITLE := "诺比小兔和朋友们的日常"
const OPENING := "五小只过圣诞"
const Icon=preload("res://snow_street/daily_icons.gd")

var start: Button
var resume: Button
var manual: Button
var story_tab: Button
var daily_tab: Button
var quit_button: Button
var warning: Label

var game = null
var regular: Font
var bold: Font
const Folio=preload("res://snow_street/journal_folio.gd")
var motion_off := false

var _built := false
var _has_save := false
var _daily := false
var _root: Control
var _art: CoverArt
var _title: Label
var _sub: Label
var _last_vs := Vector2.ZERO
var _fade_tween: Tween

var _sb_empty: StyleBoxEmpty
var _sb_p_n: StyleBoxFlat
var _sb_p_h: StyleBoxFlat
var _sb_p_p: StyleBoxFlat
var _sb_s_n: StyleBoxFlat
var _sb_s_h: StyleBoxFlat
var _sb_s_p: StyleBoxFlat
var _sb_q_n: StyleBoxFlat
var _sb_q_h: StyleBoxFlat
var _sb_q_p: StyleBoxFlat


class CoverArt extends Control:
	## 绘本封面左侧奶油纸面晕染、手绘冬青、小星星与缝边书签装帧。
	var patch := Rect2(80, 150, 420, 210)
	var ui_scale := 1.0
	var _sb_patch: StyleBoxFlat

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		_sb_patch = StyleBoxFlat.new()
		_sb_patch.bg_color = Color(1.0, 0.968, 0.898, 0.90)
		_sb_patch.border_color = Color("d8c19b")
		_sb_patch.set_border_width_all(1)
		_sb_patch.set_corner_radius_all(18)
		_sb_patch.shadow_size = 10
		_sb_patch.shadow_offset = Vector2(0, 4)
		_sb_patch.shadow_color = Color(0.24, 0.13, 0.06, 0.11)
		_sb_patch.anti_aliasing = true

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 64.0 or h < 64.0 or _sb_patch == null:
			return

		# 左侧绘本奶油纸面渐变，向右自然化开，不压右侧 55% 的合影。
		var x1 := w * 0.26
		var x2 := w * 0.49
		var c0 := Color(0.992, 0.957, 0.878, 0.91)
		var c1 := Color(0.992, 0.957, 0.878, 0.85)
		var c2 := Color(0.992, 0.957, 0.878, 0.0)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(x1, 0), Vector2(x1, h), Vector2(0, h)]), PackedColorArray([c0, c1, c1, c0]))
		draw_polygon(PackedVector2Array([Vector2(x1, 0), Vector2(x2, 0), Vector2(x2, h), Vector2(x1, h)]), PackedColorArray([c1, c2, c2, c1]))

		# 极浅的纸纹细纤维（固定种子，重绘不闪烁）。
		var seed_v := 241225
		for i in 64:
			seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
			var gx := float(seed_v % 1000) / 1000.0
			seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
			var gy := float(seed_v % 1000) / 1000.0
			var px := gx * w * 0.38
			var py := gy * h
			draw_line(Vector2(px, py), Vector2(px + 4.5, py - 0.7), Color(0.48, 0.30, 0.16, 0.042), 1.0, false)

		# 主标题书签下衬与内圈缝线。
		draw_style_box(_sb_patch, patch)
		_stitch_round_rect(patch.grow(-8.0 * ui_scale), 12.0 * ui_scale, Color(0.64, 0.45, 0.27, 0.58))

		# 左上角手绘冬青叶簇与浆果，轻覆书签一角。
		var s := ui_scale
		var tl := patch.position + Vector2(14.0 * s, 12.0 * s)
		_holly_leaf(tl, -2.62, 52.0 * s, 24.0 * s, Color("2a6754"))
		_holly_leaf(tl, -1.98, 62.0 * s, 27.0 * s, Color("357a64"))
		_holly_leaf(tl, -0.95, 48.0 * s, 22.0 * s, Color("285f4f"))
		_berry(tl + Vector2(-2.0, 5.0) * s, 6.6 * s)
		_berry(tl + Vector2(8.5, 9.5) * s, 6.0 * s)
		_berry(tl + Vector2(-9.0, 13.0) * s, 5.4 * s)

		# 右下角小叶与浆果呼应，保持轻巧留白。
		var br := Vector2(patch.end.x - 14.0 * s, patch.end.y - 10.0 * s)
		_holly_leaf(br, 0.36, 36.0 * s, 16.0 * s, Color("316f5c"))
		_holly_leaf(br, -0.32, 30.0 * s, 14.0 * s, Color("3d806a"))
		_berry(br + Vector2(-3.0, -2.0) * s, 4.8 * s)
		_berry(br + Vector2(4.5, -5.5) * s, 4.2 * s)

		# 小星星点缀书签四周。
		_sparkle(Vector2(patch.end.x + 18.0 * s, patch.position.y + 24.0 * s), 11.0 * s, Color("d9a84e"), 0.12)
		_sparkle(Vector2(patch.end.x + 36.0 * s, patch.position.y + 48.0 * s), 5.5 * s, Color(0.85, 0.62, 0.25, 0.72), 0.3)
		_sparkle(Vector2(patch.position.x - 20.0 * s, patch.position.y + patch.size.y * 0.56), 9.0 * s, Color(0.66, 0.22, 0.26, 0.78), -0.1)
		_sparkle(Vector2(patch.end.x - 30.0 * s, patch.position.y - 20.0 * s), 7.5 * s, Color("dca94e"), 0.2)
		_sparkle(Vector2(patch.position.x + patch.size.x * 0.55, patch.end.y + 20.0 * s), 6.0 * s, Color(0.85, 0.63, 0.28, 0.65), 0.0)

		# 书签与按钮之间的细缝线与一颗小星分隔符。
		var div_y := patch.end.y + 30.0 * s
		var div_cx := patch.position.x + patch.size.x * 0.5
		var stitch_col := Color(0.64, 0.45, 0.27, 0.34)
		draw_dashed_line(Vector2(div_cx - 78.0 * s, div_y), Vector2(div_cx - 18.0 * s, div_y), stitch_col, 1.2, 5.0, true, true)
		draw_dashed_line(Vector2(div_cx + 18.0 * s, div_y), Vector2(div_cx + 78.0 * s, div_y), stitch_col, 1.2, 5.0, true, true)
		_sparkle(Vector2(div_cx, div_y), 6.5 * s, Color(0.78, 0.30, 0.31, 0.72), PI * 0.25)

	func _berry(pos: Vector2, r: float) -> void:
		draw_circle(pos, r, Color("b4353f"), true, -1.0, true)
		draw_circle(pos + Vector2(-r * 0.28, -r * 0.32), r * 0.30, Color("ffe9d6"), true, -1.0, true)

	func _sparkle(center: Vector2, r: float, col: Color, tilt: float) -> void:
		var pts := PackedVector2Array()
		for i in 8:
			var a := tilt + float(i) * PI * 0.25
			var rr := r if i % 2 == 0 else r * 0.30
			pts.append(center + Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(pts, col)

	func _holly_leaf(origin: Vector2, angle: float, leaf_len: float, wid: float, col: Color) -> void:
		var dir := Vector2(cos(angle), sin(angle))
		var nrm := Vector2(-dir.y, dir.x)
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		var steps := 20
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var env := pow(sin(PI * clampf(t, 0.02, 0.995)), 0.72)
			var lobe := 0.70 + 0.30 * cos(t * PI * 2.0 * 4.5)
			var w := wid * 0.5 * env * lobe
			var lean := dir * (leaf_len * 0.05 * lobe * t)
			var spine := origin + dir * (leaf_len * t) + lean
			upper.append(spine + nrm * w)
			lower.append(spine - nrm * w)
		var poly := upper.duplicate()
		for i in range(lower.size() - 1, -1, -1):
			poly.append(lower[i])
		draw_colored_polygon(poly, col)
		draw_line(origin + dir * (leaf_len * 0.08), origin + dir * (leaf_len * 0.88), Color(0.80, 0.92, 0.82, 0.50), 1.2, true)
		for tv in [0.28, 0.50, 0.70]:
			var b: Vector2 = origin + dir * (leaf_len * float(tv))
			var reach := wid * 0.22
			draw_line(b, b + (nrm + dir * 0.55).normalized() * reach, Color(0.80, 0.92, 0.82, 0.30), 1.0, true)
			draw_line(b, b + (-nrm + dir * 0.55).normalized() * reach, Color(0.80, 0.92, 0.82, 0.30), 1.0, true)

	func _stitch_round_rect(r: Rect2, rad: float, col: Color) -> void:
		if r.size.x < 8.0 or r.size.y < 8.0:
			return
		var cr := minf(rad, minf(r.size.x, r.size.y) * 0.45)
		var straight_x := r.size.x - 2.0 * cr
		var straight_y := r.size.y - 2.0 * cr
		var arc_len := PI * 0.5 * cr
		var total := 2.0 * (straight_x + straight_y) + 4.0 * arc_len
		var period := 11.0
		var dash := 6.0
		var step := 2.0
		var d := 0.0
		var prev := _perim_point(r, cr, 0.0, straight_x, straight_y, arc_len)
		while d < total:
			var next_d := minf(d + step, total)
			var p := _perim_point(r, cr, next_d, straight_x, straight_y, arc_len)
			if fmod(d, period) < dash:
				draw_line(prev, p, col, 1.25, true)
			prev = p
			d = next_d

	func _perim_point(r: Rect2, cr: float, dist: float, sx: float, sy: float, arc_len: float) -> Vector2:
		var d := fposmod(dist, maxf(0.001, 2.0 * (sx + sy) + 4.0 * arc_len))
		var x0 := r.position.x
		var y0 := r.position.y
		var x1 := r.end.x
		var y1 := r.end.y
		if d < sx:
			return Vector2(x0 + cr + d, y0)
		d -= sx
		if d < arc_len:
			var a := -PI * 0.5 + d / maxf(cr, 0.01)
			return Vector2(x1 - cr + cos(a) * cr, y0 + cr + sin(a) * cr)
		d -= arc_len
		if d < sy:
			return Vector2(x1, y0 + cr + d)
		d -= sy
		if d < arc_len:
			var a2 := d / maxf(cr, 0.01)
			return Vector2(x1 - cr + cos(a2) * cr, y1 - cr + sin(a2) * cr)
		d -= arc_len
		if d < sx:
			return Vector2(x1 - cr - d, y1)
		d -= sx
		if d < arc_len:
			var a3 := PI * 0.5 + d / maxf(cr, 0.01)
			return Vector2(x0 + cr + cos(a3) * cr, y1 - cr + sin(a3) * cr)
		d -= arc_len
		if d < sy:
			return Vector2(x0, y1 - cr - d)
		d -= sy
		var a4 := PI + d / maxf(cr, 0.01)
		return Vector2(x0 + cr + cos(a4) * cr, y0 + cr + sin(a4) * cr)


func _ready() -> void:
	_ensure_built()
	_layout()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)


func _notification(what: int) -> void:
	if _built and what == NOTIFICATION_ENTER_TREE and is_inside_tree():
		_layout()


func _on_viewport_resized() -> void:
	_layout()


func _viewport_size() -> Vector2:
	if is_inside_tree() and get_viewport() != null:
		var r := get_viewport().get_visible_rect().size
		if is_finite(r.x) and is_finite(r.y) and r.x >= 64.0 and r.y >= 64.0:
			return r
	return Vector2(1280, 800)


func present(g, has_save: bool, has_manual := false, daily := false) -> void:
	game = g
	motion_off = g.ui.motion_off or DisplayServer.get_name() == "headless"
	_ensure_built()
	_has_save = has_save
	_daily = daily

	_sub.text = ("回家看看吧" if has_save else "周六早上，来做顿早饭吧") if daily else OPENING
	start.text = "重新开始" if has_save else ("从厨房开始" if daily else "开始故事")
	resume.text = "继续上次"
	quit_button.text = "退出游戏"
	resume.visible = has_save
	manual.visible = has_manual
	warning.text = "故事和日常分开存档"
	warning.add_theme_color_override("font_color", NARR_INK)

	var opening := not _root.visible
	_apply_button_roles()
	visible = true
	_root.visible = true
	_layout()
	if not opening:
		return

	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_root.modulate.a = 1.0
	if is_inside_tree() and not motion_off:
		_root.modulate.a = 0.0
		_fade_tween = _root.create_tween()
		_fade_tween.tween_property(_root, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func alert(words: String) -> void:
	warning.text = words
	warning.add_theme_color_override("font_color", BERRY)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	motion_off = DisplayServer.get_name() == "headless" or (game != null and game.ui.motion_off)

	regular = preload("res://snow_street/winter_fonts.gd").face(false, true)
	bold = preload("res://snow_street/winter_fonts.gd").face(true, true)

	_sb_empty = StyleBoxEmpty.new()
	_sb_p_n = _box(PINE, Color("e8c883"), 1, 15, 5, Vector2(0, 3), Color(0.16, 0.08, 0.03, 0.22), 0)
	_sb_p_h = _box(PINE_HOVER, Color("f5d994"), 2, 15, 6, Vector2(0, 3), Color(0.16, 0.08, 0.03, 0.24), 0)
	_sb_p_p = _box(PINE_PRESS, Color("d8b36a"), 2, 15, 1, Vector2(0, 1), Color(0.16, 0.08, 0.03, 0.20), 0)

	_sb_s_n = _box(Color("fff7e6"), Color("c69c64"), 2, 15, 4, Vector2(0, 2), Color(0.24, 0.12, 0.05, 0.14), 0)
	_sb_s_h = _box(Color("fffdf5"), Color("a87b42"), 2, 15, 5, Vector2(0, 3), Color(0.24, 0.12, 0.05, 0.18), 0)
	_sb_s_p = _box(Color("f0dcc0"), Color("9a6c36"), 2, 15, 0, Vector2.ZERO, Color(0, 0, 0, 0), 0)

	_sb_q_n = _box(Color(0.99, 0.955, 0.885, 0.86), Color("cfb38a"), 1, 15, 2, Vector2(0, 2), Color(0.24, 0.12, 0.05, 0.10), 0)
	_sb_q_h = _box(Color("fff8ea"), Color("b58e5a"), 2, 15, 3, Vector2(0, 2), Color(0.24, 0.12, 0.05, 0.14), 0)
	_sb_q_p = _box(Color("ecd8b8"), Color("9d7340"), 2, 15, 0, Vector2.ZERO, Color(0, 0, 0, 0), 0)

	_root = Control.new()
	_root.name = "WinterTitleRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.focus_mode = Control.FOCUS_NONE
	add_child(_root)

	_art = CoverArt.new()
	_art.name = "CoverOrnaments"
	_root.add_child(_art)

	_title = _make_label(GAME_TITLE, Folio.Marker, 52, PINE)
	_title.name = "TitleLabel"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_shadow_color", Color(1.0, 0.97, 0.90, 0.85))
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.add_theme_constant_override("shadow_offset_y", 2)
	_title.add_theme_constant_override("shadow_outline_size", 0)

	_sub = _make_label(OPENING, Folio.RoundFace, 22, Color("87333b"))
	_sub.name = "SubtitleLabel"
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	story_tab = _make_button("StoryTab", "圣诞故事")
	daily_tab = _make_button("DailyTab", "日常小家")
	Icon.new().attach(story_tab,"雪人",32.,12.)
	Icon.new().attach(daily_tab,"木屋",32.,12.)
	_mode_hint(story_tab, "两天剧情")
	_mode_hint(daily_tab, "自由生活")
	story_tab.tooltip_text = "从平安夜开始，慢慢过两天圣诞故事。"
	daily_tab.tooltip_text = "另开一份日常进度，做饭、种菜、去河边玩水。"
	resume = _make_button("ResumeButton", "继续上次")
	manual = _make_button("ManualButton", "读手动存档")
	manual.hide()
	start = _make_button("StartButton", "开始故事")
	quit_button = _make_button("QuitButton", "退出游戏")

	warning = _make_label("", regular, 15, BERRY)
	warning.name = "WarningLabel"
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.clip_text = true
	warning.add_theme_constant_override("line_spacing", 1)

	_apply_button_roles()
	_root.visible = false
	visible = false


func _box(bg: Color, border: Color, bw: int, radius: int, sh: int, sh_off: Vector2, sh_col: Color, mt: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.shadow_size = sh
	s.shadow_offset = sh_off
	s.shadow_color = sh_col
	s.anti_aliasing = true
	s.content_margin_top = mt
	s.content_margin_bottom = mt
	return s


func _make_label(txt: String, fnt: Font, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.focus_mode = Control.FOCUS_NONE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = false
	l.add_theme_font_override("font", fnt)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	_root.add_child(l)
	return l


func _make_button(nodename: String, txt: String) -> Button:
	var b := Button.new()
	b.name = nodename
	b.text = txt
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.clip_text = false
	b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", 21)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color("f1b755")
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(27)
	ring.set_expand_margin_all(4)
	b.add_theme_stylebox_override("focus", ring)
	b.add_theme_stylebox_override("disabled", _sb_s_n)
	b.add_theme_color_override("font_disabled_color", Color("9b8673"))
	_root.add_child(b)
	b.mouse_entered.connect(func(): _spring(b, 1.018, 0.0, 0.15))
	b.mouse_exited.connect(func(): _spring(b, 1.0, 0.0, 0.16))
	b.button_down.connect(func(): _spring(b, 0.975, 0.0, 0.08))
	b.button_up.connect(func(): _spring(b, 1.0, 0.0, 0.14))
	return b


func _apply_button_roles() -> void:
	var primary: Button = resume if _has_save else start
	for b in [resume, manual, start, quit_button]:
		var is_primary: bool = (b == primary)
		b.add_theme_font_override("font", bold if is_primary or b == start else regular)
		b.add_theme_color_override("font_color", CREAM if is_primary else INK)
		b.add_theme_color_override("font_hover_color", CREAM if is_primary else PINE)
		b.add_theme_color_override("font_pressed_color", CREAM if is_primary else INK)
		b.add_theme_color_override("font_hover_pressed_color", CREAM if is_primary else PINE_PRESS)
		b.add_theme_color_override("font_focus_color", CREAM if is_primary else INK)
		if is_primary:
			b.add_theme_stylebox_override("normal", _sb_p_n)
			b.add_theme_stylebox_override("hover", _sb_p_h)
			b.add_theme_stylebox_override("pressed", _sb_p_p)
		elif b == start:
			b.add_theme_stylebox_override("normal", _sb_s_n)
			b.add_theme_stylebox_override("hover", _sb_s_h)
			b.add_theme_stylebox_override("pressed", _sb_s_p)
		else:
			b.add_theme_stylebox_override("normal", _sb_q_n)
			b.add_theme_stylebox_override("hover", _sb_q_h)
			b.add_theme_stylebox_override("pressed", _sb_q_p)


func _mode_hint(button: Button, words: String) -> void:
	var hint := Label.new()
	hint.name = "ModeHint"
	hint.text = words
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", regular)
	button.add_child(hint)


func _tab(button: Button, selected: bool, rect: Rect2, scale_ui: float) -> void:
	var diameter := clampf(rect.size.x * .21, 22., maxf(34., rect.size.y * .58))
	var offset := diameter + 5.
	var text_width := rect.size.x - offset - 14.
	var font_size := _fit_font(Folio.RoundFace, button.text, roundi(20.*scale_ui), 13, text_width)
	button.add_theme_font_override("font", Folio.RoundFace)
	button.add_theme_font_size_override("font_size", font_size)
	var hint: Label = button.get_node("ModeHint")
	hint.visible = game != null and game.ui.phone
	button.accessibility_name = button.text + "，" + hint.text + ("，已选" if selected else "")
	# 两行文字都在原书签热区内，提示和重开警告各占自己的位置。
	var hint_h := rect.size.y * .42 if hint.visible else 0.
	if hint.visible:
		hint.add_theme_font_size_override("font_size", _fit_font(regular, hint.text, roundi(15.*scale_ui), 13, text_width))
		hint.add_theme_color_override("font_color", PINE if selected else NARR_INK)
		_place(hint, Rect2(offset + 2., rect.size.y - hint_h - 3.*scale_ui, rect.size.x - offset - 4., hint_h))
	for state in ["normal","hover","pressed"]:
		var style := (_sb_s_n if selected else _sb_q_n).duplicate() as StyleBoxFlat
		style.content_margin_left = offset + 2.
		style.content_margin_right = 2.
		style.content_margin_bottom = hint_h
		style.bg_color = Color("d9efdc" if selected else "fff9e9")
		style.border_color = PINE if selected else Color("c9b18b")
		if state != "normal":style.border_color = Color("be713b")
		style.shadow_size = 2 if state != "pressed" else 0
		style.set_corner_radius_all(12)
		button.add_theme_stylebox_override(state, style)
		button.add_theme_color_override("font_"+state+"_color" if state!="normal" else "font_color", PINE if selected else INK)
	button.add_theme_color_override("font_focus_color", PINE)
	_place(button, rect)
	button.pivot_offset = rect.size * .5
	var picture: Control = button.get_node("DailyIcon")
	var line_width := _measure(Folio.RoundFace,button.text,font_size)
	if hint.visible:line_width = maxf(line_width, _measure(regular, hint.text, hint.get_theme_font_size("font_size")))
	var left := (rect.size.x - line_width - offset) * .5
	_place(picture, Rect2(roundf(left),roundf((rect.size.y-diameter)*.5),diameter,diameter))


func _spring(node: Control, zoom: float, angle: float, seconds: float) -> void:
	if motion_off or not is_instance_valid(node) or not node.is_inside_tree():
		return
	var old: Tween = node.get_meta("spring_tween") if node.has_meta("spring_tween") else null
	if old != null and old.is_valid():
		old.kill()
	node.pivot_offset = node.size * 0.5
	var anim := node.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	node.set_meta("spring_tween", anim)
	anim.tween_property(node, "scale", Vector2.ONE * zoom, seconds)
	anim.tween_property(node, "rotation", angle, seconds)


static func _place(c: Control, r: Rect2) -> void:
	if c.position != r.position:
		c.position = r.position
	if c.size != r.size:
		c.size = r.size


func _measure(fnt: Font, text: String, sz: int) -> float:
	if text == "" or fnt == null:
		return 0.0
	var w := fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	if is_finite(w) and w > 0.0:
		return w
	return float(text.length()) * float(sz)


func _fit_font(fnt: Font, text: String, want_sz: int, min_sz: int, max_w: float) -> int:
	var sz := want_sz
	while sz > min_sz and _measure(fnt, text, sz) > max_w:
		sz -= 1
	return sz


func _layout() -> void:
	if not _built:
		return
	var vs := _viewport_size()
	_last_vs = vs
	_root.position = Vector2.ZERO
	_root.size = vs
	_art.position = Vector2.ZERO
	_art.size = vs

	var order: Array[Button] = []
	if _has_save:
		order.append(resume)
		if manual.visible:order.append(manual)
	order.append(start)
	order.append(quit_button)
	var n := order.size()
	var phone: bool = game != null and game.ui.phone
	var s := clampf(vs.y / 800.0, 0.72, 1.15)
	var margin_x := maxf(26.0, vs.x * 0.062)
	# 主视觉构图严格控制在左 40% 一带，不进入右侧 55% 的合影区。
	var patch_w := clampf(minf(vs.x * 0.34, 430.0 * s), 230.0, maxf(220.0, vs.x * 0.40 - margin_x - 24.0))
	var safe_top := 0.
	var safe_h := vs.y
	if phone:
		# 封面是独立 CanvasLayer。安全边距已是视口坐标，不再加游戏手帐的偏移量。
		var hud = game.ui.touch
		safe_top = hud.safe_top
		safe_h -= safe_top + hud.safe_bottom
		s = clampf(safe_h / 800., .68, 1.6)
		margin_x = maxf(hud.pad, vs.x * .048)
		patch_w = vs.x * .388 - margin_x
	var inner_pad := 28.0 * s
	var text_w := maxf(160.0, patch_w - inner_pad * 2.0)

	var title_sz := _fit_font(Folio.Marker, GAME_TITLE, roundi(52.0 * s), 14, text_w-2.)
	_title.add_theme_font_size_override("font_size", title_sz)
	var title_h := maxf(38.0, float(title_sz) * 1.42)

	var subtitle_size := maxi(15, roundi(22.0*s))
	var sub_sz := _fit_font(Folio.RoundFace, _sub.text, subtitle_size, 13, text_w-2.)
	_sub.add_theme_font_size_override("font_size", sub_sz)
	# 日常副标题更长，缩字时仍保留同一行高度，避免书签跟着跳动。
	var sub_h := maxf(24.0, float(subtitle_size if phone else sub_sz) * 1.55)

	var patch_y := maxf(34.0 * s, vs.y * .143)
	var patch_h := inner_pad * 1.85 + title_h + 4.0 * s + sub_h
	# 两个入口共享同一组操作，切换时书签留在原位。为手动档和两行提示预留高度。
	var bh := maxf(40.0, 56.0 * s)
	var gap := maxf(7.0, 14.0 * s)
	var tab_h := maxf(42., 52. * s)
	var warn_h := maxf(36., 46. * s)
	var top_gap := maxf(11., 39. * s)
	if phone:
		# 书签在切换进度时不跳动，下面的操作区按实际可见的两至四行分配。
		patch_y = safe_top + safe_h * .12
		top_gap = 48. * s
		tab_h = 80. * s
		warn_h = 70. * s
		gap = (24. if n == 2 else 15.) * s
		var action_y := patch_y + patch_h + top_gap + tab_h + warn_h + 6.
		var room := safe_top + safe_h - action_y - gap * (n - 1)
		# 有四行时先收底部留白，尽量保住每行 64 个设计单位。
		var bottom := clampf(room - n * 64. * s, 16. * s, 52. * s)
		bh = minf(108. * s, (room - bottom) / n)
	else:
		var max_stack := 4. * bh + 3. * gap
		var free_y := vs.y - patch_h - max_stack - tab_h - warn_h - 22.
		top_gap = clampf(free_y * .25, 9., top_gap)
		patch_y = maxf(8., minf(patch_y, free_y - top_gap))
	var patch_rect := Rect2(Vector2(margin_x, patch_y), Vector2(patch_w, patch_h))

	_place(_title, Rect2(margin_x + inner_pad, patch_y + inner_pad * 0.90, text_w, title_h))
	_place(_sub, Rect2(margin_x + inner_pad, _title.position.y + title_h + 4.0 * s, text_w, sub_h))

	_art.patch = patch_rect
	_art.ui_scale = s
	_art.queue_redraw()

	var bw := clampf(patch_w * 0.84, 210.0, 348.0 * s)
	bw = minf(bw, maxf(160.0, vs.x * 0.40 - margin_x))
	if phone:bw = patch_w
	var tab_width := minf(patch_w, maxf(bw, 216.))
	var tab_left := margin_x + (patch_w - tab_width) * .5
	var tab_y := patch_rect.end.y + top_gap
	var tab_gap := 16. * s if phone else 10.
	var half := (tab_width - tab_gap) * .5
	var tab_scale := 1.45 * s if phone else s
	_tab(story_tab, not _daily, Rect2(tab_left, tab_y, half, tab_h), tab_scale)
	_tab(daily_tab, _daily, Rect2(tab_left + half + tab_gap, tab_y, half, tab_h), tab_scale)
	var btn_top := tab_y + tab_h + warn_h + 6.
	var selected := daily_tab if _daily else story_tab
	for tab in [story_tab,daily_tab]:
		tab.focus_neighbor_bottom = tab.get_path_to(order.front())
	for index in order.size():
		var above:Button=selected if index==0 else order[index-1]
		order[index].focus_neighbor_top=order[index].get_path_to(above)

	for i in n:
		var b: Button = order[i]
		var by := btn_top + float(i) * (bh + gap)
		var fsz := maxi(17, roundi(21.0 * s))
		if phone:fsz = roundi(minf((34. if i == 0 else 29.) * s, bh * .46))
		b.add_theme_font_size_override("font_size", fsz)
		_place(b, Rect2(margin_x + (patch_w - bw) * 0.5, by, bw, bh))
		# 重新同步 pivot，保证悬停弹性缩放围绕按钮中心。
		b.pivot_offset = b.size * 0.5

	warning.add_theme_font_size_override("font_size", maxi(13, roundi((22. if phone else 15.) * s)))
	var warn_w := minf(patch_w, maxf(160.0, vs.x * 0.42 - margin_x))
	_place(warning, Rect2(margin_x, btn_top - warn_h - 3., warn_w, warn_h))
