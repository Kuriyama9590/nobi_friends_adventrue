extends Control
## 《等我敲完呀》角色故事字幕纸签（纯视觉、只排版与绘制，不连接任何信号）。
## 由主会话加入 game.ui(CanvasLayer) 最后；主会话自行调用 show()/hide() 并绑定五个按钮。
## 坐标说明：布局尺寸取 get_viewport_rect().size；本控件 position 恒为 Vector2.ZERO，
## 因此子控件 position 与 get_global_rect() 均落在 ui 本地空间（与 ui.compact 一致），
## 而屏幕坐标为 p + layer_offset。布局同时满足两套空间都在视口内、都不碰左上菜单。

var primary: Button
var secondary: Button
var reading: Button
var away: Button
var resume: Button

const SPEAKERS := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
const CHORUS := 5
const CHORUS_NAME := "大家"
const SPK_COLORS := [
	Color("b83b4b"), # Nobi 红果梅
	Color("467f8c"), # Bobo 湖蓝
	Color("ad7628"), # Bibi 暖蜜棕
	Color("86659e"), # Banban 薰衣草紫
	Color("3f7a58"), # Yesbi 叶绿松
]
const CHORUS_COLOR := Color("7a536a")

const PAPER := Color("fff5df")
const PAPER_BACK := Color("f2dbb4")
const PAPER_EDGE := Color("d8b584")
const INK := Color("4d2c27")
const NARR_INK := Color("6b4439")
const PINE := Color("21594e")
const PINE_HOVER := Color("2d6e5f")
const PINE_PRESS := Color("173f35")
const PINE_LIGHT := Color("4f9074")
const PINE_DARK := Color("1f5b49")
const PINE_MIST := Color("e0efe3")
const CREAM := Color("fff6df")
const BERRY := Color("d44843")
const PLUM := Color("a22e41")
const HONEY := Color("f3bc62")
const SAND_BG := Color("fbf1dc")
const SAND_HOVER := Color("fff0d4")
const SAND_PRESS := Color("efd7ad")
const SAND_EDGE := Color("d2b283")
const STITCH := Color(0.74, 0.55, 0.33, 0.38)
const TAPE := Color(0.96, 0.78, 0.40, 0.52)
const MENU_RECT := Rect2(Vector2(20, 17), Vector2(310, 75))

class KeyOverlay extends Control:
	var host = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func _draw() -> void:
		if host != null and is_instance_valid(host):
			host._draw_keycaps(self)

var _built := false
var _ui = null
var _regular: Font = null
var _bold: Font = null

var _chapter_label: Label
var _date_label: Label
var _badge_label: Label
var _badge_rect := Rect2()
var _badge_box: StyleBoxFlat
var _speaker_label: Label
var _text_label: Label
var _overlay: KeyOverlay

var _sb_card: StyleBoxFlat
var _sb_spk: StyleBoxFlat
var _sb_chapter_box: StyleBoxFlat
var _sb_key_p: StyleBoxFlat
var _sb_key_s: StyleBoxFlat
var _sb_p_n: StyleBoxFlat
var _sb_p_h: StyleBoxFlat
var _sb_p_p: StyleBoxFlat
var _sb_s_n: StyleBoxFlat
var _sb_s_h: StyleBoxFlat
var _sb_s_p: StyleBoxFlat
var _sb_meta_n: StyleBoxFlat
var _sb_meta_h: StyleBoxFlat
var _sb_meta_p: StyleBoxFlat
var _sb_auto_n: StyleBoxFlat
var _sb_auto_h: StyleBoxFlat
var _sb_auto_p: StyleBoxFlat
var _sb_resume_n: StyleBoxFlat
var _sb_resume_h: StyleBoxFlat
var _sb_resume_p: StyleBoxFlat
var _sb_rest_n: StyleBoxFlat
var _sb_rest_h: StyleBoxFlat
var _sb_rest_p: StyleBoxFlat
var _sb_empty: StyleBoxEmpty

# 纯数据快照，不持有外部字典引用。
var _speaker := -1
var _text := ""
var _primary_text := ""
var _secondary_text := ""
var _chapter := ""
var _auto := false
var _phone := false
var _soft := false
var _mode := "talk"
var _has_save := false

# 最近一次排版几何（本控件本地坐标；供自检读取）。
var _bounds := Rect2(Vector2.ZERO, Vector2(1280, 800))
var _card_rect := Rect2()
var _back_pts := PackedVector2Array()
var _tape_pts := PackedVector2Array()
var _tape_stripes := PackedVector2Array()
var _grain_segs := PackedVector2Array()
var _chapter_rect := Rect2()
var _spk_bg_rect := Rect2()
var _pine_origin := Vector2.ZERO
var _pine_scale := 1.0
var _draw_pine_flag := false
var _draw_narr_berry := false
var _show_card := false

var _pine_stem := PackedVector2Array()
var _pine_needles_a := PackedVector2Array()
var _pine_needles_b := PackedVector2Array()
var _pine_berries: Array[Vector3] = [Vector3(-5.5, -3.5, 2.7), Vector3(-10.5, -8.0, 2.4), Vector3(-8.0, -11.0, 2.1)]

var _subtitle := preload("res://snow_street/subtitle_flow.gd").new()
var _last_vs := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	_ensure_built()
	_relayout()
	_art_redraw()


func _notification(what: int) -> void:
	if not _built:
		return
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_VISIBILITY_CHANGED:
		if is_inside_tree():
			_relayout()
			_art_redraw()


func _process(_delta: float) -> void:
	if not _built:
		return
	var vs := _viewport_size()
	if vs != _last_vs:
		_relayout()
		_art_redraw()


# 由剧情本身的时钟驱动。打开设置、相册或暂停时，文字也停在原处。
func tick_subtitle(dt: float) -> void:
	if is_visible_in_tree():
		_subtitle.tick(dt)


func revealing_subtitle() -> bool:
	return is_visible_in_tree() and _subtitle.is_revealing()


func finish_subtitle() -> bool:
	return is_visible_in_tree() and _subtitle.finish()


func subtitle_hit(screen_position: Vector2) -> bool:
	if not is_visible_in_tree() or _mode != "talk" or not _text_label.is_visible_in_tree():
		return false
	var local := _text_label.get_global_transform_with_canvas().affine_inverse() * screen_position
	return Rect2(Vector2.ZERO, _text_label.size).has_point(local)


func setup(ui) -> void:
	_ui = ui
	if ui != null:
		if "regular" in ui and ui.regular != null:
			_regular = ui.regular
		if "bold" in ui and ui.bold != null:
			_bold = ui.bold
		if "phone" in ui:
			_phone = bool(ui.phone)
	_ensure_built()
	_apply_fonts()
	_relayout()
	_art_redraw()


static func speaker_name(index: int) -> String:
	if index >= 0 and index < SPEAKERS.size():
		return SPEAKERS[index]
	if index == CHORUS:
		return CHORUS_NAME
	return ""


func paint(d: Dictionary) -> void:
	_ensure_built()
	var raw_speaker := int(d.get("speaker", -1))
	_speaker = raw_speaker if raw_speaker >= -1 and raw_speaker <= CHORUS else -1
	_text = str(d.get("text", ""))
	_primary_text = str(d.get("primary", ""))
	_secondary_text = str(d.get("secondary", ""))
	_chapter = str(d.get("chapter", ""))
	_auto = bool(d.get("auto", false))
	_phone = bool(d.get("phone", _phone))
	_soft = bool(d.get("soft", false))
	var m := str(d.get("mode", "talk")).strip_edges().to_lower()
	_mode = m if m in ["talk", "walk", "rest"] else "talk"
	_has_save = bool(d.get("has_save", false))

	if _primary_text.strip_edges() != "":
		_set_text(primary, _primary_text)
	else:
		_set_text(primary, "回到故事" if _mode == "rest" else "继续")
	_set_text(secondary, _secondary_text)
	_set_text(reading, "自动阅读" if _auto else "手动阅读")
	_set_text(away, "先逛逛")
	_set_text(resume, "继续上次")
	_set_text(_speaker_label, speaker_name(_speaker))
	_set_text(_chapter_label, _chapter)
	_set_text(_date_label, str(d.get("date", "")))
	_set_text(_badge_label, str(d.get("badge", "")))
	_set_text(_text_label, _text)
	_set_font_col(_text_label, INK if _speaker >= 0 else NARR_INK)

	_relayout()
	# 路标、操作提示、无说话人的旁白直接显示。
	_subtitle.show_line(_text_label, _text, _speaker_label.text, _soft or _mode != "talk" or _speaker < 0)
	_art_redraw()


func _viewport_size() -> Vector2:
	if is_inside_tree():
		var r := get_viewport_rect().size
		if is_finite(r.x) and is_finite(r.y) and r.x >= 16.0 and r.y >= 16.0:
			return r
	return Vector2(1280.0, 800.0)


func _layer_offset() -> Vector2:
	var p := get_parent()
	if p is CanvasLayer:
		return (p as CanvasLayer).offset
	return Vector2.ZERO


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	if _regular == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "SimHei", "sans-serif"])
		f.fallbacks = [preload("res://snow_street/diary/ChillRoundF.res"), preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")]
		_regular = f
	if _bold == null:
		var fb := SystemFont.new()
		fb.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "SimHei", "sans-serif"])
		fb.fallbacks = [preload("res://snow_street/diary/ChillRoundF.res"), preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")]
		fb.font_weight = 700
		_bold = fb

	_sb_empty = StyleBoxEmpty.new()
	_sb_card = _box(Color(PAPER.r, PAPER.g, PAPER.b, 0.98), PAPER_EDGE, 1, 16, 10, Vector2(0, 4), Color(0.23, 0.12, 0.05, 0.20))
	_sb_spk = _box(SPK_COLORS[0], Color("f6dca4"), 1, 8, 3, Vector2(0, 1), Color(0.25, 0.1, 0.08, 0.24))
	_sb_chapter_box = _box(PINE, Color("e9c886"), 1, 9, 4, Vector2(0, 2), Color(0.2, 0.1, 0.04, 0.20))
	_badge_box = _box(Color("ffe7ad"), Color.TRANSPARENT, 0, 8, 0, Vector2.ZERO, Color.TRANSPARENT)
	_sb_key_p = _box(CREAM, Color("d3ad6e"), 1, 4, 0, Vector2.ZERO, Color(0, 0, 0, 0))
	_sb_key_s = _box(Color("efd7ab"), Color("b98e55"), 1, 4, 0, Vector2.ZERO, Color(0, 0, 0, 0))

	_sb_p_n = _box(PINE, Color("f2cf8b"), 1, 14, 5, Vector2(0, 2), Color(0.2, 0.1, 0.04, 0.26))
	_sb_p_h = _box(PINE_HOVER, Color("ffe09a"), 1, 14, 6, Vector2(0, 3), Color(0.2, 0.1, 0.04, 0.28))
	_sb_p_p = _box(PINE_PRESS, Color("e5b866"), 1, 14, 2, Vector2(0, 1), Color(0.2, 0.1, 0.04, 0.24))

	_sb_s_n = _box(Color("fff8e8"), Color("c89352"), 1, 11, 3, Vector2(0, 1), Color(0.24, 0.12, 0.05, 0.18))
	_sb_s_h = _box(Color("ffedd0"), Color("b67b38"), 1, 11, 3, Vector2(0, 2), Color(0.24, 0.12, 0.05, 0.20))
	_sb_s_p = _box(Color("efd1a3"), Color("a8692c"), 1, 11, 1, Vector2(0, 1), Color(0.24, 0.12, 0.05, 0.16))

	_sb_meta_n = _box(SAND_BG, SAND_EDGE, 1, 9, 1, Vector2(0, 1), Color(0.24, 0.12, 0.05, 0.12))
	_sb_meta_h = _box(SAND_HOVER, Color("c89b60"), 1, 9, 2, Vector2(0, 1), Color(0.24, 0.12, 0.05, 0.16))
	_sb_meta_p = _box(SAND_PRESS, Color("b3854c"), 1, 9, 0, Vector2.ZERO, Color(0, 0, 0, 0))

	_sb_auto_n = _box(PINE_MIST, PINE_LIGHT, 1, 9, 1, Vector2(0, 1), Color(0.12, 0.28, 0.2, 0.16))
	_sb_auto_h = _box(Color("d1e9d8"), PINE, 1, 9, 2, Vector2(0, 1), Color(0.12, 0.28, 0.2, 0.2))
	_sb_auto_p = _box(Color("bfe0cb"), PINE, 1, 9, 0, Vector2.ZERO, Color(0, 0, 0, 0))

	_sb_resume_n = _box(Color("f8e7cf"), Color("cf9a76"), 1, 9, 1, Vector2(0, 1), Color(0.24, 0.12, 0.05, 0.12))
	_sb_resume_h = _box(Color("fdeed8"), Color("b97c58"), 1, 9, 2, Vector2(0, 1), Color(0.24, 0.12, 0.05, 0.16))
	_sb_resume_p = _box(Color("f0d3b3"), Color("a86948"), 1, 9, 0, Vector2.ZERO, Color(0, 0, 0, 0))

	_sb_rest_n = _box(PINE, HONEY, 1, 20, 7, Vector2(0, 3), Color(0.2, 0.1, 0.04, 0.28))
	_sb_rest_h = _box(PINE_HOVER, Color("ffd98a"), 1, 20, 8, Vector2(0, 3), Color(0.2, 0.1, 0.04, 0.30))
	_sb_rest_p = _box(PINE_PRESS, Color("e5b866"), 1, 20, 3, Vector2(0, 1), Color(0.2, 0.1, 0.04, 0.24))

	_chapter_label = _new_label(_bold, 18, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	_date_label = _new_label(_bold, 15, Color("ffe1a1"), HORIZONTAL_ALIGNMENT_CENTER)
	_badge_label = _new_label(_bold, 15, INK, HORIZONTAL_ALIGNMENT_CENTER)
	_speaker_label = _new_label(_bold, 15, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	_text_label = _new_label(_regular, 20, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.add_theme_constant_override("line_spacing", 2)

	primary = _new_button(_bold)
	secondary = _new_button(_bold)
	reading = _new_button(_regular)
	away = _new_button(_regular)
	resume = _new_button(_regular)

	_overlay = KeyOverlay.new()
	_overlay.host = self
	add_child(_overlay)

	_build_pine_geometry()
	_apply_fonts()


func _box(bg: Color, border: Color, bw: int, radius: int, sh: int, sh_off: Vector2, sh_col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.shadow_size = sh
	s.shadow_offset = sh_off
	s.shadow_color = sh_col
	s.anti_aliasing = true
	return s


func _new_label(fnt: Font, sz: int, col: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.focus_mode = Control.FOCUS_NONE
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.add_theme_font_override("font", fnt)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	add_child(l)
	return l


func _new_button(fnt: Font) -> Button:
	var b := Button.new()
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.custom_minimum_size = Vector2.ZERO
	b.add_theme_font_override("font", fnt)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_hover_pressed_color", INK)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_disabled_color", INK)
	b.add_theme_stylebox_override("normal", _sb_meta_n)
	b.add_theme_stylebox_override("hover", _sb_meta_h)
	b.add_theme_stylebox_override("pressed", _sb_meta_p)
	b.add_theme_stylebox_override("disabled", _sb_meta_n)
	b.add_theme_stylebox_override("focus", _sb_empty)
	add_child(b)
	return b


func _apply_fonts() -> void:
	if _chapter_label == null:
		return
	_chapter_label.add_theme_font_override("font", _bold)
	_date_label.add_theme_font_override("font", _bold)
	_badge_label.add_theme_font_override("font", _bold)
	_speaker_label.add_theme_font_override("font", _bold)
	_text_label.add_theme_font_override("font", _regular)
	_set_btn_font(primary, _bold)
	_set_btn_font(secondary, _bold)
	_set_btn_font(reading, _bold if _auto else _regular)
	_set_btn_font(away, _regular)
	_set_btn_font(resume, _regular)


func _set_btn_font(b: Button, f: Font) -> void:
	if b.get_theme_font("font") != f:
		b.add_theme_font_override("font", f)


func _build_pine_geometry() -> void:
	_pine_stem.clear()
	_pine_needles_a.clear()
	_pine_needles_b.clear()
	for i in 7:
		var t := float(i) / 6.0
		_pine_stem.append(Vector2(-28.0 * t, -3.0 * t - 15.0 * t * t))
	for k in 12:
		var t := (float(k) + 0.5) / 12.0
		var pos := Vector2(-28.0 * t, -3.0 * t - 15.0 * t * t)
		var tan := Vector2(-28.0, -3.0 - 30.0 * t).normalized()
		var nrm := Vector2(-tan.y, tan.x)
		var len_l := lerpf(8.5, 4.5, t)
		var len_r := lerpf(7.8, 4.2, t)
		var dl := (tan * 0.42 + nrm * 0.92).normalized()
		var dr := (tan * 0.46 - nrm * 0.94).normalized()
		if k % 2 == 0:
			_pine_needles_a.append(pos - nrm * 0.8)
			_pine_needles_a.append(pos + dl * len_l)
			_pine_needles_b.append(pos - nrm * 0.4)
			_pine_needles_b.append(pos + dr * len_r)
		else:
			_pine_needles_b.append(pos - nrm * 0.8)
			_pine_needles_b.append(pos + dl * len_l)
			_pine_needles_a.append(pos - nrm * 0.4)
			_pine_needles_a.append(pos + dr * len_r)


static func _place(c: Control, r: Rect2) -> void:
	if c.position != r.position:
		c.position = r.position
	if c.size != r.size:
		c.size = r.size


static func _set_text(c, t: String) -> void:
	if c.text != t:
		c.text = t


func _set_font_sz(c: Control, sz: int) -> void:
	if c.get_theme_font_size("font_size") != sz:
		c.add_theme_font_size_override("font_size", sz)


func _set_font_col(l: Label, col: Color) -> void:
	if l.get_theme_color("font_color") != col:
		l.add_theme_color_override("font_color", col)


func _measure(fnt: Font, text: String, sz: int) -> float:
	if text == "" or fnt == null:
		return 0.0
	var w := fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	if is_finite(w) and w > 0.0:
		return w
	var est := 0.0
	for i in text.length():
		est += (1.0 if text.unicode_at(i) >= 0x2E80 else 0.56) * float(sz)
	return est


func _art_redraw() -> void:
	if not _built:
		return
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


# 本地（ui 本地）空间下的安全边界与禁入区：同时满足 get_global_rect() 与屏幕坐标约束。
func _space_info() -> Dictionary:
	var vs := _viewport_size()
	_last_vs = vs
	var off := _layer_offset()
	var b1 := Rect2(Vector2.ZERO, vs)
	var b2 := Rect2(-off, vs)
	var bounds := b1.intersection(b2)
	if bounds.size.x < 64.0 or bounds.size.y < 64.0:
		bounds = b1
		off = Vector2.ZERO

	var menus: Array = [
		MENU_RECT.grow(6.0),
		Rect2(MENU_RECT.position - off, MENU_RECT.size).grow(6.0),
	]

	var touch: Array = []
	if _phone:
		# 实际亮着的触控按钮始终避开。
		if _ui != null and is_instance_valid(_ui) and "touch" in _ui and _ui.touch != null and "actions" in _ui.touch:
			var hud = _ui.touch
			if "safe_top" in hud and "safe_bottom" in hud and "pad" in hud:
				var safe := Rect2(Vector2(hud.pad, hud.safe_top) - off, vs - Vector2(hud.pad * 2.0, hud.safe_top + hud.safe_bottom))
				# 首帧窗口或安全区可能还没有同步。无有效空间时沿用视口，不求负尺寸交集。
				if safe.size.x >= 320.0 and safe.size.y >= 240.0:
					var inner := bounds.intersection(safe)
					if inner.size.x >= 320.0 and inner.size.y >= 240.0:
						bounds = inner
			var act = _ui.touch.actions
			if act != null and is_instance_valid(act) and act is Control and act.visible:
				var act_c := act as Control
				var r_local: Rect2 = get_global_transform().affine_inverse() * act_c.get_global_transform() * Rect2(Vector2.ZERO, act_c.size)
				# 只把落在视口内的真实按钮矩形计入，屏幕外的不误抬字幕。
				var vis_scr := Rect2(Vector2.ZERO, vs)
				var r_scr := Rect2(r_local.position + off, r_local.size)
				if vis_scr.intersects(r_scr):
					touch.append(r_local.grow(8.0))
					touch.append(Rect2(r_local.position + off, r_local.size).grow(8.0))
		# 只有「先逛逛」仍能呼出日常操作键。完整剧情已收起键区，让字幕靠底、把脸留在画面里。
		if _mode == "rest":
			var tw := minf(478.0, vs.x * 0.38)
			var t_top := vs.y * 0.832
			var fr := Rect2(Vector2(vs.x - tw, t_top), Vector2(tw, maxf(10.0, vs.y - t_top)))
			touch.append(fr.grow(6.0))
			touch.append(Rect2(fr.position - off, fr.size).grow(6.0))
	return {"vs": vs, "off": off, "bounds": bounds, "menus": menus, "touch": touch}


func _fits(r: Rect2, bounds: Rect2, blocks: Array) -> bool:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return true
	if not bounds.encloses(r):
		return false
	for b in blocks:
		if b is Rect2 and (b as Rect2).size.x > 0.0 and r.intersects(b):
			return false
	return true


# 键帽度量：返回 [组宽, 键边长, 键间距, 右侧边距, 键与文字间距, content_margin_right]。
func _key_metrics(n: int, btn_h: float) -> Array:
	if n <= 0 or _phone:
		return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var ks := clampf(roundf(btn_h * 0.41), 12.0, 19.0)
	var kgap := maxf(2.0, roundf(ks * 0.16))
	var gw := float(n) * ks + float(n - 1) * kgap
	var right_pad := maxf(6.0, roundf(ks * 0.46))
	var text_gap := maxf(5.0, roundf(ks * 0.38))
	return [gw, ks, kgap, right_pad, text_gap, right_pad + gw + text_gap]


func _apply_btn_box(b: Button, n_sb: StyleBoxFlat, h_sb: StyleBoxFlat, p_sb: StyleBoxFlat, ml: float, mr: float, mt: float, mb: float, radius: int, font_col: Color) -> void:
	for sb in [n_sb, h_sb, p_sb]:
		sb.content_margin_left = ml
		sb.content_margin_right = mr
		sb.content_margin_top = mt
		sb.content_margin_bottom = mb
		sb.set_corner_radius_all(radius)
	b.add_theme_stylebox_override("normal", n_sb)
	b.add_theme_stylebox_override("hover", h_sb)
	b.add_theme_stylebox_override("pressed", p_sb)
	b.add_theme_stylebox_override("disabled", n_sb)
	b.add_theme_stylebox_override("focus", _sb_empty)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(k, font_col)


func _set_label_box(l: Label, pos: Vector2, w: float, h: float, fs: int) -> void:
	_set_font_sz(l, fs)
	_place(l, Rect2(pos, Vector2(maxf(2.0, w), maxf(4.0, h))))


# 返回 [fs, lines, needed_h]；在树内直接用 Label 实际折行，不在树内用字体多行度量兜底。
func _fit_text_wrap(txt: String, width: float, start_fs: int, min_fs: int, max_lines: int, max_h: float) -> Array:
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.clip_text = true
	var fs := start_fs
	var lines := 1
	var lh := float(maxf(8, start_fs))
	var need := lh + 2.0
	var fsz := _text_label.get_theme_font("font")
	if fsz == null:
		fsz = _regular
	while true:
		lh = maxf(8.0, fsz.get_height(fs) + 2.0)
		if _text_label.is_inside_tree():
			_set_font_sz(_text_label, fs)
			_place(_text_label, Rect2(Vector2.ZERO, Vector2(maxf(4.0, width), maxf(max_h + 80.0, 200.0))))
			lines = maxi(1, _text_label.get_line_count())
			lh = maxf(8.0, float(_text_label.get_line_height()))
		else:
			var ms := fsz.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, maxf(4.0, width), fs)
			lh = maxf(8.0, fsz.get_height(fs) + 2.0)
			lines = clampi(roundi(ms.y / maxf(1.0, fsz.get_height(fs))), 1, 20)
		need = float(lines) * lh + 2.0
		if (lines <= max_lines and need <= max_h + 0.5) or fs <= min_fs:
			break
		fs -= 1
	_set_font_sz(_text_label, fs)
	return [fs, lines, need]


func _chapter_tag_layout(vs: Vector2, off: Vector2, bounds: Rect2, menus: Array, ch_fs: int) -> void:
	_chapter_rect = Rect2()
	_badge_rect = Rect2()
	_chapter_label.visible = false
	_date_label.visible = false
	_badge_label.visible = false
	if _chapter == "" or _mode == "rest":
		return
	var compact := ch_fs < 16
	var fs := ch_fs
	var sm := 13 if compact else 15
	var left := bounds.position.x + 8.0
	for m in menus:
		left = maxf(left, (m as Rect2).end.x + 6.0)
	var right := bounds.end.x - 10.0
	var available := right - left
	if available < 64.0:
		return
	var pad := 30.0 if not compact else 25.0
	var tw := _measure(_bold, _chapter, fs) + 4.0
	var dw := _measure(_bold, _date_label.text, sm) + 25.0 if _date_label.text != "" else 0.0
	var bw := _measure(_bold, _badge_label.text, sm) + 22.0 if _badge_label.text != "" else 0.0
	# 目标优先。空间不足依次收起日期、提示，保留当前能做的事。
	if pad + dw + tw + bw + 14.0 > available:
		dw = 0.0
	if pad + dw + tw + bw + 14.0 > available:
		bw = 0.0
	while fs > 11 and pad + tw + 14.0 > available:
		fs -= 1
		tw = _measure(_bold, _chapter, fs) + 4.0
	var width := minf(available, pad + dw + tw + bw + 14.0)
	var height := 33.0 if compact else 43.0
	var y := bounds.position.y + (8.0 if compact else 14.0)
	var x := clampf(vs.x * 0.5 - off.x - width * .5, left, maxf(left, right - width))
	_chapter_rect = Rect2(x, y, width, height)
	var cursor := x + pad
	if dw > 0.0:
		_set_font_sz(_date_label, sm)
		_place(_date_label, Rect2(cursor, y, dw - 21.0, height))
		_date_label.show()
		cursor += dw
	_set_font_sz(_chapter_label, fs)
	_place(_chapter_label, Rect2(cursor, y, maxf(8., width - dw - bw - pad - 14.), height))
	_chapter_label.show()
	if bw > 0.0:
		_badge_rect = Rect2(x + width - bw - 3.0, y + 6.0, bw - 4.0, height - 12.0)
		_set_font_sz(_badge_label, sm)
		_place(_badge_label, _badge_rect)
		_badge_label.show()


func _relayout() -> void:
	if not _built:
		return
	_apply_fonts()
	var si := _space_info()
	var vs: Vector2 = si["vs"]
	var off: Vector2 = si["off"]
	var bounds: Rect2 = si["bounds"]
	_bounds = bounds
	var menus: Array = si["menus"]
	var touch: Array = si["touch"]

	# 三种布局都保留主按钮。换句时若先隐藏它，按着的手指会丢失释放事件，
	# 下一次新按下会被当成上一句的松手。
	for b in [secondary, reading, away, resume, _chapter_label, _date_label, _badge_label, _speaker_label, _text_label]:
		b.visible = false
	_card_rect = Rect2()
	_chapter_rect = Rect2()
	_spk_bg_rect = Rect2()
	_back_pts.clear()
	_tape_pts.clear()
	_tape_stripes.clear()
	_grain_segs.clear()
	_show_card = false
	_draw_pine_flag = false
	_draw_narr_berry = false

	var compact := vs.y < 520.0 or vs.x < 820.0
	if _mode == "rest":
		_layout_rest(bounds, menus, touch, compact)
	else:
		_chapter_tag_layout(vs, off, bounds, menus, 18 if not compact else (15 if vs.x >= 780.0 else 14))
		if _mode == "walk":
			_layout_walk(vs, off, bounds, menus, touch, compact)
		else:
			_layout_talk(vs, off, bounds, menus, touch, compact)


func _layout_rest(bounds: Rect2, menus: Array, touch: Array, compact: bool) -> void:
	# rest：只留 primary「回到故事」，放在下方偏左，远离左上菜单与右下触屏操作区。
	var fs := 19 if (not compact and bounds.size.y >= 640.0) else (15 if not compact else 13)
	var bh := 48.0 if not compact else 33.0
	var ml := 18.0 if not compact else 12.0
	var mr := ml
	var bw := maxf(_measure(_bold, primary.text, fs) + ml + mr + 4.0, 112.0 if not compact else 84.0)
	bw = minf(bw, maxf(48.0, bounds.size.x * 0.42))
	while fs > 10 and _measure(_bold, primary.text, fs) > bw - ml - mr:
		fs -= 1

	_apply_btn_box(primary, _sb_rest_n, _sb_rest_h, _sb_rest_p, ml, mr, 4.0, 4.0, roundi(bh * 0.45), CREAM)
	_set_font_sz(primary, fs)
	_set_btn_font(primary, _bold)

	var blocks: Array = menus.duplicate()
	for t in touch:
		blocks.append(t)
	# 额外避让一块常规右下操作区，即使未提供触屏节点也满足「位置避开触屏右下操作区」。
	var extra_w := minf(460.0, bounds.size.x * 0.36)
	var extra_h := minf(128.0, bounds.size.y * 0.22)
	blocks.append(Rect2(Vector2(bounds.end.x - extra_w, bounds.end.y - extra_h), Vector2(extra_w, extra_h)).grow(6.0))

	var x_left := bounds.position.x + (24.0 if not compact else 16.0)
	var y_bottom := bounds.end.y - (24.0 if not compact else 14.0) - bh
	var candidates: Array[Rect2] = [
		Rect2(Vector2(x_left, y_bottom), Vector2(bw, bh)),
		Rect2(Vector2(x_left, y_bottom - extra_h - 10.0), Vector2(bw, bh)),
		Rect2(Vector2(x_left, maxf(bounds.position.y + 100.0, bounds.get_center().y - bh * 0.5)), Vector2(bw, bh)),
		Rect2(Vector2(maxf(x_left, bounds.get_center().x - bw - 80.0), y_bottom), Vector2(bw, bh)),
	]
	var chosen := Rect2(Vector2(x_left, y_bottom), Vector2(bw, bh))
	for c in candidates:
		var r: Rect2 = c
		r.position.x = clampf(r.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - bw))
		r.position.y = clampf(r.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - bh))
		if _fits(r, bounds, blocks):
			chosen = r
			break
	_place(primary, chosen)
	primary.visible = true


func _layout_talk(vs: Vector2, off: Vector2, bounds: Rect2, menus: Array, touch: Array, compact: bool) -> void:
	var has_sec := _secondary_text.strip_edges() != ""
	var has_text := _text != ""
	var has_spk := _speaker >= 0 and _speaker <= CHORUS
	var has_resume := _has_save

	var text_fs0 := 22 if not compact else (15 if bounds.size.x >= 780.0 else 14)
	if _phone and not compact and bounds.size.y >= 640.0:
		text_fs0 = 23
	var btn_fs0 := 18 if not compact else (14 if bounds.size.x >= 780.0 else 13)
	var sec_fs0 := 17 if not compact else (13 if bounds.size.x >= 780.0 else 12)
	var meta_fs0 := 14 if not compact else (12 if bounds.size.x >= 780.0 else 11)
	var spk_fs := 16 if not compact else (13 if bounds.size.x >= 780.0 else 12)

	var pad_l := 30.0 if not compact else (20.0 if bounds.size.x >= 780.0 else 15.0)
	var pad_r := 24.0 if not compact else 13.0
	var col_gap := 22.0 if not compact else 10.0
	var pad_bottom := 12.0 if not compact else 8.0
	var inner_gap := 8.0 if not compact else 5.0

	# 卡片最大宽度：不铺满屏幕，两侧留呼吸；实际宽度随后按文本自然长度与工具行需求自适应。
	var side_margin := clampf(bounds.size.x * 0.035, 12.0, 48.0)
	var card_max_w := minf(bounds.size.x - 2.0 * side_margin, 1100.0 if not compact else 1040.0)
	card_max_w = maxf(180.0, minf(card_max_w, bounds.size.x))

	# 右侧主/次行动列宽：按按钮文字 + 键帽预留边距计算，上限给正文留足横向空间。
	var mb_h := 50.0 if not compact else (36.0 if bounds.size.x >= 780.0 else 32.0)
	var sb_h := 39.0 if not compact else (28.0 if bounds.size.x >= 780.0 else 26.0)
	var pair_gap := 8.0 if not compact else 5.0
	var pair_h := mb_h + ((pair_gap + sb_h) if has_sec else 0.0)

	var km_p := _key_metrics(2, mb_h)
	var km_s := _key_metrics(1, sb_h)
	var ml_p := 18.0 if not compact else 11.0
	var ml_s := 16.0 if not compact else 10.0
	var mr_p := maxf(12.0, float(km_p[5]))
	var mr_s := maxf(11.0, float(km_s[5]))
	var min_col_w := 184.0 if not compact else (124.0 if bounds.size.x >= 780.0 else 106.0)
	var max_col_w := minf(card_max_w * (0.32 if not compact else 0.36), 330.0 if not compact else 228.0)
	var p_need := _measure(_bold, primary.text, btn_fs0) + ml_p + mr_p
	var s_need := (_measure(_bold, secondary.text, sec_fs0) + ml_s + mr_s) if has_sec else 0.0
	var col_w := clampf(maxf(p_need, maxf(s_need, min_col_w)), min_col_w, maxf(min_col_w, max_col_w))

	# 先量工具行自然宽度，保证自适应卡片宽度下 reading/away/resume 也不必挤压。
	var meta_fs0_use := meta_fs0
	var meta_pad0 := 10.0 if not compact else 7.0
	var meta_gap0 := 8.0 if not compact else 5.0
	var meta_btns: Array = [reading, away, resume] if has_resume else [reading, away]
	var meta_natural := meta_gap0 * float(meta_btns.size() - 1)
	for b in meta_btns:
		var mf: Font = _bold if b == reading and _auto else _regular
		meta_natural += _measure(mf, (b as Button).text, meta_fs0_use) + 2.0 * meta_pad0 + 4.0

	var base_min_card_w := minf(card_max_w, maxf(290.0 if not compact else 270.0, card_max_w * (0.46 if not compact else 0.54)))
	var min_text_w := maxf(meta_natural, 120.0 if not compact else 96.0)
	var min_card_w := minf(card_max_w, maxf(base_min_card_w, pad_l + min_text_w + col_gap + col_w + pad_r))
	var text_natural := _measure(_regular, _text, text_fs0) + 10.0 if has_text else min_text_w
	var avail_for_text := maxf(24.0, card_max_w - pad_l - col_w - col_gap - pad_r)
	var want_text_w := minf(text_natural, avail_for_text)
	var card_w := clampf(pad_l + want_text_w + col_gap + col_w + pad_r, min_card_w, card_max_w)
	card_w = minf(card_w, bounds.size.x)
	var cx_local := vs.x * 0.5 - off.x
	var card_x := clampf(cx_local - card_w * 0.5, bounds.position.x, maxf(bounds.position.x, bounds.end.x - card_w))
	var col_left := card_x + card_w - pad_r - col_w
	var text_x := card_x + pad_l
	var text_w := maxf(24.0, col_left - col_gap - text_x)

	# 名字贴 perched 在卡片左上沿，正文起点固定在名字贴下沿下方 5px。
	var badge_h := 27.0 if not compact else 21.0
	var name_overhang := badge_h * 0.5 - 1.5
	var name_bottom_in_card := badge_h - name_overhang
	var pad_top := (name_bottom_in_card + 5.0) if has_spk else (14.0 if not compact else 9.0)
	var meta_h := 31.0 if not compact else (25.0 if bounds.size.x >= 780.0 else 22.0)
	var fixed_h := pad_top + pad_bottom + ((inner_gap + meta_h) if has_text else meta_h)
	var min_card_h := maxf(pair_h + 12.0, fixed_h + (12.0 if has_text else 0.0))

	# 触控区下沿限制：只看与卡片水平范围相交的触控禁入矩形。
	var bottom_limit := bounds.end.y - (20.0 if not compact else 9.0)
	var card_hspan := Rect2(Vector2(card_x, bounds.position.y), Vector2(card_w, bounds.size.y))
	for t in touch:
		var tr: Rect2 = t
		if card_hspan.intersects(tr):
			bottom_limit = minf(bottom_limit, tr.position.y - 6.0)

	# 主体中线保护：纸签顶与名字贴顶都不高于屏幕高度 48% 处。
	var mid_guard_local := vs.y * 0.48 - off.y + 4.0
	var top_limit := maxf(bounds.position.y + name_overhang, mid_guard_local + name_overhang)
	if bottom_limit - top_limit < min_card_h:
		top_limit = maxf(bounds.position.y + name_overhang, bottom_limit - min_card_h)
	var max_card_h := maxf(min_card_h, bottom_limit - top_limit)
	var text_max_h := maxf(16.0, max_card_h - fixed_h)

	var text_fs := text_fs0
	var need_text_h := 0.0
	if has_text:
		var min_tfs := 13 if not compact else 11
		var r := _fit_text_wrap(_text, text_w, text_fs0, min_tfs, 2, text_max_h)
		text_fs = r[0]
		need_text_h = minf(text_max_h, float(r[2]))
		# 若当前右侧列偏宽导致折行拥挤，收窄按钮列把宽度让给文字（文字优先）。
		if (int(r[1]) > 2 or float(r[2]) > text_max_h + 0.5 or int(r[0]) < text_fs0 - 2) and col_w > min_col_w:
			var try_col := maxf(min_col_w, minf(col_w, p_need - 6.0))
			try_col = minf(col_w, maxf(min_col_w, try_col - 12.0))
			if try_col < col_w:
				var try_tw := maxf(24.0, (card_x + card_w - pad_r - try_col) - col_gap - text_x)
				var r2 := _fit_text_wrap(_text, try_tw, text_fs0, min_tfs, 2, text_max_h)
				if float(r2[0]) >= text_fs and (int(r2[1]) < int(r[1]) or float(r2[2]) < need_text_h):
					col_w = try_col
					col_left = card_x + card_w - pad_r - col_w
					text_w = try_tw
					text_fs = r2[0]
					need_text_h = minf(text_max_h, float(r2[2]))

	var content_h := pad_top + need_text_h + ((inner_gap + meta_h) if has_text else meta_h) + pad_bottom
	var card_h := clampf(maxf(content_h, min_card_h), min_card_h, max_card_h)
	var card_y := bottom_limit - card_h
	# 最终夹紧，确保纸身完整在 bounds 内且不碰任何触控禁入区。
	card_y = maxf(bounds.position.y, card_y)
	if card_y + card_h > bottom_limit:
		card_y = maxf(bounds.position.y, bottom_limit - card_h)
	_card_rect = Rect2(Vector2(card_x, card_y), Vector2(card_w, card_h))
	_radius_card(not compact)

	# 右侧按钮
	var py := card_y + (card_h - pair_h) * 0.5
	py = clampf(py, card_y + 4.0, maxf(card_y + 4.0, card_y + card_h - pair_h - 4.0))
	var p_fs := btn_fs0
	while p_fs > 11 and _measure(_bold, primary.text, p_fs) > col_w - ml_p - mr_p:
		p_fs -= 1
	_apply_btn_box(primary, _sb_p_n, _sb_p_h, _sb_p_p, ml_p, mr_p, 4.0, 4.0, roundi(minf(14.0, mb_h * 0.36)), CREAM)
	_set_font_sz(primary, p_fs)
	_set_btn_font(primary, _bold)
	_place(primary, Rect2(Vector2(col_left, py), Vector2(col_w, mb_h)))
	primary.visible = true

	if has_sec:
		var s_fs := sec_fs0
		while s_fs > 11 and _measure(_bold, secondary.text, s_fs) > col_w - ml_s - mr_s:
			s_fs -= 1
		_apply_btn_box(secondary, _sb_s_n, _sb_s_h, _sb_s_p, ml_s, mr_s, 3.0, 3.0, roundi(minf(11.0, sb_h * 0.36)), INK)
		_set_font_sz(secondary, s_fs)
		_set_btn_font(secondary, _bold)
		_place(secondary, Rect2(Vector2(col_left, py + mb_h + pair_gap), Vector2(col_w, sb_h)))
		secondary.visible = true

	# 左下工具行：reading / away / 可选 resume，全部限制在正文横向宽度 text_w 内。
	var meta_fs := meta_fs0
	var meta_pad := 10.0 if not compact else 7.0
	var meta_gap := 8.0 if not compact else 5.0
	var m_btns: Array = [reading, away, resume] if has_resume else [reading, away]
	var m_widths: Array[float] = []
	var row_w := 0.0
	while true:
		m_widths.clear()
		row_w = meta_gap * float(m_btns.size() - 1)
		for b in m_btns:
			var f: Font = _bold if b == reading and _auto else _regular
			var w := _measure(f, (b as Button).text, meta_fs) + 2.0 * meta_pad + 4.0
			m_widths.append(w)
			row_w += w
		if row_w <= text_w + 0.5 or meta_fs <= 10:
			break
		meta_fs -= 1
		meta_pad = maxf(5.0, meta_pad - 1.0)
	if row_w > text_w and row_w > 1.0:
		var k := maxf(0.35, (text_w - meta_gap * float(m_btns.size() - 1)) / maxf(1.0, row_w - meta_gap * float(m_btns.size() - 1)))
		row_w = meta_gap * float(m_btns.size() - 1)
		for i in m_widths.size():
			m_widths[i] = maxf(16.0, m_widths[i] * k)
			row_w += m_widths[i]

	var my := card_y + card_h - pad_bottom - meta_h
	var mx := text_x
	for i in m_btns.size():
		var b: Button = m_btns[i]
		_set_font_sz(b, meta_fs)
		var ml_use := meta_pad
		if m_widths[i] < _measure(_regular if b != reading or not _auto else _bold, b.text, meta_fs) + 2.0 * meta_pad + 2.0:
			ml_use = maxf(3.0, (m_widths[i] - _measure(_regular if b != reading or not _auto else _bold, b.text, meta_fs)) * 0.5 - 1.0)
		if b == reading:
			_set_btn_font(b, _bold if _auto else _regular)
			if _auto:
				_apply_btn_box(b, _sb_auto_n, _sb_auto_h, _sb_auto_p, ml_use, ml_use, 2.0, 2.0, roundi(meta_h * 0.38), PINE)
			else:
				_apply_btn_box(b, _sb_meta_n, _sb_meta_h, _sb_meta_p, ml_use, ml_use, 2.0, 2.0, roundi(meta_h * 0.38), NARR_INK)
		elif b == away:
			_set_btn_font(b, _regular)
			_apply_btn_box(b, _sb_meta_n, _sb_meta_h, _sb_meta_p, ml_use, ml_use, 2.0, 2.0, roundi(meta_h * 0.38), NARR_INK)
		else:
			_set_btn_font(b, _regular)
			_apply_btn_box(b, _sb_resume_n, _sb_resume_h, _sb_resume_p, ml_use, ml_use, 2.0, 2.0, roundi(meta_h * 0.38), Color("7a4234"))
		_place(b, Rect2(Vector2(mx, my), Vector2(m_widths[i], meta_h)))
		b.visible = true
		mx += m_widths[i] + meta_gap

	# 正文 Label
	if has_text:
		_text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_set_font_col(_text_label, INK if has_spk else NARR_INK)
		var avail_band := maxf(10.0, (my - inner_gap) - (card_y + pad_top))
		var box_h := minf(need_text_h, avail_band)
		_set_label_box(_text_label, Vector2(text_x, card_y + pad_top), text_w, box_h, text_fs)
		_text_label.visible = true

	if has_spk:
		var spk_pad := 12.0 if not compact else 8.0
		var spk_w := _measure(_bold, _speaker_label.text, spk_fs) + 2.0 * spk_pad + 4.0
		_spk_bg_rect = Rect2(Vector2(card_x + pad_l - 4.0, card_y - name_overhang), Vector2(spk_w, badge_h))
		_set_font_sz(_speaker_label, spk_fs)
		_set_font_col(_speaker_label, CREAM)
		_place(_speaker_label, _spk_bg_rect)
		_speaker_label.visible = true

	_prepare_card_decoration(not compact and card_h >= 56.0, pad_top)


func _radius_card(desktop: bool) -> void:
	_sb_card.set_corner_radius_all(16 if desktop else 12)


func _layout_walk(vs: Vector2, off: Vector2, bounds: Rect2, menus: Array, touch: Array, compact: bool) -> void:
	var has_sec := _secondary_text.strip_edges() != ""
	var has_text := _text != ""
	var has_spk := _speaker >= 0 and _speaker <= CHORUS
	var text_fs0 := 18 if not compact else (15 if bounds.size.x >= 780.0 else 13)
	var btn_fs0 := 16 if not compact else (13 if bounds.size.x >= 780.0 else 12)
	var sec_fs0 := 15 if not compact else (12 if bounds.size.x >= 780.0 else 11)
	var spk_fs := 13 if not compact else 11

	var side_margin := clampf(bounds.size.x * 0.03, 10.0, 36.0)
	var max_strip_w := minf(bounds.size.x - 2.0 * side_margin, 980.0 if not compact else 900.0)
	max_strip_w = maxf(180.0, minf(max_strip_w, bounds.size.x))

	var pad_l := 18.0 if not compact else 11.0
	var pad_r := 14.0 if not compact else 10.0
	var pad_v := 10.0 if not compact else 7.0
	var gap_tw := 14.0 if not compact else 9.0
	var spk_gap := 10.0 if not compact else 7.0
	var btn_gap := 8.0 if not compact else 5.0

	var spk_w := 0.0
	var spk_chip_h := 0.0
	if has_spk:
		var spk_pad := 9.0 if not compact else 7.0
		spk_chip_h = 23.0 if not compact else 19.0
		spk_w = _measure(_bold, _speaker_label.text, spk_fs) + 2.0 * spk_pad + 4.0

	# 先尝试方案 A：左名字/文字 + 右侧并排按钮，收成一行（文字长则两行精简）。
	var btn_h_a := 40.0 if not compact else 30.0
	var ml_a := 14.0 if not compact else 10.0
	var mr_p_a := maxf(10.0, float(_key_metrics(2, btn_h_a)[5]))
	var mr_s_a := maxf(10.0, float(_key_metrics(1, btn_h_a)[5]))
	var pw_a := maxf(_measure(_bold, primary.text, btn_fs0) + ml_a + mr_p_a, 92.0 if not compact else 72.0)
	var sw_a := maxf(_measure(_bold, secondary.text, sec_fs0) + ml_a + mr_s_a, 74.0 if not compact else 58.0) if has_sec else 0.0
	pw_a = minf(pw_a, max_strip_w * 0.36)
	sw_a = minf(sw_a, max_strip_w * 0.28)
	var btns_w_a := pw_a + ((btn_gap + sw_a) if has_sec else 0.0)
	var fixed_a := pad_l + (spk_w + spk_gap if has_spk else 0.0) + (gap_tw if has_text else 0.0) + btns_w_a + pad_r

	var use_stack := false
	var text_fs := text_fs0
	var text_lines_h := 0.0
	var strip_w := max_strip_w
	var text_w := 0.0

	if has_text:
		var max_tw_a := maxf(24.0, max_strip_w - fixed_a)
		var want_tw_a := minf(_measure(_regular, _text, text_fs0) + 6.0, max_tw_a)
		var strip_w_a := minf(max_strip_w, maxf(fixed_a + 36.0, fixed_a + want_tw_a))
		text_w = maxf(24.0, strip_w_a - fixed_a)
		strip_w = strip_w_a
		var ra := _fit_text_wrap(_text, text_w, text_fs0, 13 if not compact else 11, 2, 400.0)
		text_fs = ra[0]
		var lines_a: int = ra[1]
		text_lines_h = float(ra[2])
		var min_ok_fs := 14 if not compact else 11
		# 一行放下且按钮不拥挤 -> 采用单行方案；两行放下且高度仍然纤细 -> 也可采用。
		var strip_h_if := maxf(btn_h_a, text_lines_h) + 2.0 * pad_v
		if text_lines_h > btn_h_a + 2.0 * pad_v * 0.2 and (float(text_fs) < min_ok_fs or lines_a > 2 or strip_h_if > (76.0 if not compact else 58.0)):
			use_stack = true
		if float(text_fs) < min_ok_fs or lines_a > 2:
			use_stack = true
	else:
		text_w = 0.0
		text_lines_h = 0.0
		strip_w = minf(max_strip_w, fixed_a - (gap_tw if not has_text else 0.0))

	# 方案 B：右侧主/次上下叠放，给正文让出宽度，邀请最多两行。
	var col_w := 0.0
	var btn_h := btn_h_a
	var sb_h := btn_h_a
	if use_stack:
		btn_h = 31.0 if not compact else 24.0
		sb_h = 28.0 if not compact else 22.0
		var pair_gap_w := 5.0 if not compact else 4.0
		var ml_b := 12.0 if not compact else 9.0
		var mr_pb := maxf(10.0, float(_key_metrics(2, btn_h)[5]))
		var mr_sb := maxf(9.0, float(_key_metrics(1, sb_h)[5]))
		var need_pw := _measure(_bold, primary.text, btn_fs0) + ml_b + mr_pb
		var need_sw := (_measure(_bold, secondary.text, sec_fs0) + ml_b + mr_sb) if has_sec else 0.0
		col_w = maxf(need_pw, maxf(need_sw, 94.0 if not compact else 76.0))
		col_w = minf(col_w, max_strip_w * 0.44)
		var fixed_b := pad_l + (spk_w + spk_gap if has_spk else 0.0) + (gap_tw if has_text else 0.0) + col_w + pad_r
		if has_text:
			var avail_tw := maxf(32.0, max_strip_w - fixed_b)
			text_w = minf(avail_tw, maxf(avail_tw * 0.6, _measure(_regular, _text, text_fs0) + 8.0))
			var rb := _fit_text_wrap(_text, text_w, text_fs0, 12 if not compact else 11, 2, 400.0)
			text_fs = rb[0]
			text_lines_h = float(rb[2])
			strip_w = minf(max_strip_w, fixed_b + minf(text_w, _measure(_regular, _text, text_fs) + 8.0))
			strip_w = maxf(strip_w, minf(max_strip_w, fixed_b + 60.0))
			text_w = maxf(24.0, strip_w - fixed_b)
		else:
			text_w = 0.0
			text_lines_h = 0.0
			strip_w = minf(max_strip_w, fixed_b)
		btn_gap = pair_gap_w

	var btn_col_h := (btn_h + btn_gap + sb_h) if (use_stack and has_sec) else (btn_h if use_stack else btn_h_a)
	if not use_stack:
		btn_h = btn_h_a
		sb_h = btn_h_a
	var content_h := maxf(btn_col_h, maxf(text_lines_h, spk_chip_h))
	var strip_h := content_h + 2.0 * pad_v
	strip_w = minf(strip_w, bounds.size.x)
	strip_h = minf(strip_h, maxf(24.0, bounds.size.y - 4.0))

	# 底部水平居中，避开菜单与触屏操作区。
	var bottom_margin := 16.0 if not compact else 10.0
	var base_x := vs.x * 0.5 - off.x - strip_w * 0.5
	var base_y := bounds.end.y - bottom_margin - strip_h
	var blocks: Array = menus.duplicate()
	for t in touch:
		blocks.append(t)
	# 菜单在顶部，只需保证底条不碰顶部菜单（极矮视口除外，由 _fits 把关）。
	var chosen := Rect2(Vector2(base_x, base_y), Vector2(strip_w, strip_h))
	chosen.position.x = clampf(chosen.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - strip_w))
	chosen.position.y = clampf(chosen.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - strip_h))
	if not _fits(chosen, bounds, blocks):
		var found := false
		# 1) 尝试移到各触控禁入区的左侧（保持底部位置，地面最通透）
		for t in touch:
			var tr: Rect2 = t
			var cand_x := tr.position.x - 10.0 - strip_w
			if cand_x < bounds.position.x:
				continue
			var cand := Rect2(Vector2(cand_x, base_y), Vector2(strip_w, strip_h))
			if _fits(cand, bounds, blocks):
				chosen = cand
				found = true
				break
		# 2) 抬到相交触控区上方
		if not found:
			var top_lim := bounds.end.y - bottom_margin
			for t in touch:
				if Rect2(Vector2(chosen.position.x, base_y), Vector2(strip_w, strip_h)).intersects(t):
					top_lim = minf(top_lim, (t as Rect2).position.y - 8.0)
			var cand2 := Rect2(Vector2(chosen.position.x, top_lim - strip_h), Vector2(strip_w, strip_h))
			cand2.position.y = maxf(bounds.position.y, cand2.position.y)
			if _fits(cand2, bounds, blocks):
				chosen = cand2
				found = true
		# 3) 兜底安全槽位
		if not found:
			var tries: Array[Vector2] = [
				Vector2(bounds.position.x + side_margin, base_y),
				Vector2(bounds.end.x - side_margin - strip_w, base_y),
				Vector2(base_x, bounds.position.y + 96.0),
				Vector2(bounds.position.x + side_margin, bounds.get_center().y),
			]
			for tp in tries:
				var r := Rect2(tp, Vector2(strip_w, strip_h))
				r.position.x = clampf(r.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - strip_w))
				r.position.y = clampf(r.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - strip_h))
				if _fits(r, bounds, blocks):
					chosen = r
					break
	_card_rect = chosen

	# 内部排布：左名字贴、中文字、右按钮，严格按 x 区间分隔。
	var cy := _card_rect.get_center().y
	var x_cur := _card_rect.position.x + pad_l
	if has_spk:
		_spk_bg_rect = Rect2(Vector2(x_cur, cy - spk_chip_h * 0.5), Vector2(spk_w, spk_chip_h))
		_set_font_sz(_speaker_label, spk_fs)
		_set_font_col(_speaker_label, CREAM)
		_place(_speaker_label, _spk_bg_rect)
		_speaker_label.visible = true
		x_cur += spk_w + spk_gap

	var btn_left := 0.0
	if use_stack:
		btn_left = _card_rect.end.x - pad_r - col_w
	else:
		btn_left = _card_rect.end.x - pad_r - btns_w_a
	var gap_label_btn := gap_tw if has_text else 0.0
	var final_text_w := maxf(0.0, btn_left - gap_label_btn - x_cur)

	if has_text and final_text_w >= 12.0:
		_text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_set_font_col(_text_label, INK if has_spk else NARR_INK)
		var lh := maxf(10.0, _text_label.get_line_height())
		var box_h := minf(maxf(text_lines_h, lh + 2.0), maxf(lh + 2.0, _card_rect.size.y - 6.0))
		_set_label_box(_text_label, Vector2(x_cur, cy - box_h * 0.5), final_text_w, box_h, text_fs)
		_text_label.visible = true

	if use_stack:
		var py := cy - btn_col_h * 0.5
		var ml_b := 12.0 if not compact else 9.0
		var mr_pb := maxf(10.0, float(_key_metrics(2, btn_h)[5]))
		var pfs := btn_fs0
		while pfs > 10 and _measure(_bold, primary.text, pfs) > col_w - ml_b - mr_pb:
			pfs -= 1
		_apply_btn_box(primary, _sb_p_n, _sb_p_h, _sb_p_p, ml_b, mr_pb, 2.0, 2.0, roundi(minf(10.0, btn_h * 0.38)), CREAM)
		_set_font_sz(primary, pfs)
		_set_btn_font(primary, _bold)
		_place(primary, Rect2(Vector2(btn_left, py), Vector2(col_w, btn_h)))
		primary.visible = true
		if has_sec:
			var mr_sb := maxf(9.0, float(_key_metrics(1, sb_h)[5]))
			var sfs := sec_fs0
			while sfs > 10 and _measure(_bold, secondary.text, sfs) > col_w - ml_b - mr_sb:
				sfs -= 1
			_apply_btn_box(secondary, _sb_s_n, _sb_s_h, _sb_s_p, ml_b, mr_sb, 2.0, 2.0, roundi(minf(10.0, sb_h * 0.38)), INK)
			_set_font_sz(secondary, sfs)
			_set_btn_font(secondary, _bold)
			_place(secondary, Rect2(Vector2(btn_left, py + btn_h + btn_gap), Vector2(col_w, sb_h)))
			secondary.visible = true
	else:
		var mr_pa := maxf(10.0, float(_key_metrics(2, btn_h_a)[5]))
		var pfs := btn_fs0
		while pfs > 10 and _measure(_bold, primary.text, pfs) > pw_a - ml_a - mr_pa:
			pfs -= 1
		_apply_btn_box(primary, _sb_p_n, _sb_p_h, _sb_p_p, ml_a, mr_pa, 3.0, 3.0, roundi(minf(13.0, btn_h_a * 0.36)), CREAM)
		_set_font_sz(primary, pfs)
		_set_btn_font(primary, _bold)
		_place(primary, Rect2(Vector2(btn_left, cy - btn_h_a * 0.5), Vector2(pw_a, btn_h_a)))
		primary.visible = true
		if has_sec:
			var mr_sa := maxf(10.0, float(_key_metrics(1, btn_h_a)[5]))
			var sfs := sec_fs0
			while sfs > 10 and _measure(_bold, secondary.text, sfs) > sw_a - ml_a - mr_sa:
				sfs -= 1
			_apply_btn_box(secondary, _sb_s_n, _sb_s_h, _sb_s_p, ml_a, mr_sa, 3.0, 3.0, roundi(minf(13.0, btn_h_a * 0.36)), INK)
			_set_font_sz(secondary, sfs)
			_set_btn_font(secondary, _bold)
			_place(secondary, Rect2(Vector2(btn_left + pw_a + btn_gap, cy - btn_h_a * 0.5), Vector2(sw_a, btn_h_a)))
			secondary.visible = true

	reading.visible = false
	away.visible = false
	resume.visible = false
	_prepare_card_decoration(not compact and strip_h >= 46.0, 8.0)


func _prepare_card_decoration(allow_tape: bool, pad_top: float) -> void:
	if _card_rect.size.x <= 0.0 or _card_rect.size.y <= 0.0:
		_show_card = false
		return
	_show_card = true
	var r := _card_rect
	var center := r.get_center()
	var grow_r := r.grow(2.0)
	_back_pts.clear()
	var ang := -0.01
	for c in [grow_r.position, Vector2(grow_r.end.x, grow_r.position.y), grow_r.end, Vector2(grow_r.position.x, grow_r.end.y)]:
		_back_pts.append(center + (c - center).rotated(ang))

	_grain_segs.clear()
	var seed_v := int(absf(r.size.x * 13.0 + r.size.y * 7.0 + r.position.x * 0.37)) + 29
	var n_grain := 20 if r.size.x > 500.0 else 10
	for i in n_grain:
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var gx := float(seed_v % 1000) / 1000.0
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var gy := float(seed_v % 1000) / 1000.0
		var px := r.position.x + 12.0 + gx * maxf(0.0, r.size.x - 32.0)
		var py := r.position.y + 8.0 + gy * maxf(0.0, r.size.y - 20.0)
		_grain_segs.append(Vector2(px, py))
		_grain_segs.append(Vector2(px + 2.5 + float(i % 4), py - 0.5 + float(i % 3) * 0.5))

	# 和纸胶带贴在顶沿偏中，避开左上名字贴。
	_tape_pts.clear()
	_tape_stripes.clear()
	if allow_tape and r.size.x >= 220.0 and r.size.y >= 44.0:
		var tw := minf(58.0, r.size.x * 0.14)
		var th := 10.0
		var left_guard := maxf(r.position.x + 60.0, _spk_bg_rect.end.x + 36.0 if _spk_bg_rect.size.x > 0.0 else r.position.x + 60.0)
		var tx := clampf(r.position.x + r.size.x * 0.34 - tw * 0.5, left_guard, maxf(left_guard, r.end.x - tw - 180.0))
		var ty := r.position.y - th * 0.34
		_tape_pts.append(Vector2(tx + 1.0, ty))
		_tape_pts.append(Vector2(tx + tw * 0.5, ty + 0.4))
		_tape_pts.append(Vector2(tx + tw - 1.0, ty))
		_tape_pts.append(Vector2(tx + tw - 1.5, ty + th * 0.25))
		_tape_pts.append(Vector2(tx + tw - 0.4, ty + th * 0.5))
		_tape_pts.append(Vector2(tx + tw - 1.4, ty + th * 0.75))
		_tape_pts.append(Vector2(tx + tw - 0.8, ty + th))
		_tape_pts.append(Vector2(tx + tw * 0.5, ty + th - 0.4))
		_tape_pts.append(Vector2(tx + 0.6, ty + th))
		_tape_pts.append(Vector2(tx + 0.3, ty + th * 0.75))
		_tape_pts.append(Vector2(tx + 1.2, ty + th * 0.5))
		_tape_pts.append(Vector2(tx + 0.3, ty + th * 0.25))
		for k in [0.25, 0.5, 0.75]:
			var sx: float = tx + tw * float(k)
			_tape_stripes.append(Vector2(sx, ty + 1.5))
			_tape_stripes.append(Vector2(sx, ty + th - 1.5))

	# 松枝小红果只画在名字贴所在的顶带内（正文顶沿以上），不碰正文或按钮，也不越出安全边界。
	_draw_pine_flag = false
	_draw_narr_berry = false
	if _mode == "talk":
		if _spk_bg_rect.size.x > 0.0:
			# 松枝最低点控制在正文顶沿上方 2px，水平夹在纸签左缘内；名字贴随后覆盖其上。
			var oy := r.position.y + pad_top - 4.0
			var band_h := maxf(10.0, oy - r.position.y + 4.0)
			var s := clampf(band_h / 26.0, 0.42, 0.72)
			_pine_scale = s
			var ox := clampf(_spk_bg_rect.position.x + 10.0, r.position.x + 38.0 * s, r.end.x - 40.0)
			_pine_origin = Vector2(ox, oy)
			_draw_pine_flag = true
		else:
			_draw_narr_berry = true


func _draw() -> void:
	if not _built or _mode == "rest":
		return

	if _chapter_rect.size.x > 2.0 and _chapter_label.visible:
		draw_style_box(_sb_chapter_box, _chapter_rect)
		if _date_label.visible:
			var dx := _date_label.get_rect().end.x + 10.0
			var cy := _chapter_rect.get_center().y
			draw_line(Vector2(dx, cy - 7.), Vector2(dx, cy + 7.), Color("e1c186ab"), 1.4, true)
		if _badge_label.visible:
			draw_style_box(_badge_box, _badge_rect)
		var bc := Vector2(_chapter_rect.position.x + 13.0, _chapter_rect.get_center().y + 1.0)
		draw_circle(bc + Vector2(-3.0, 1.0), 3.5, BERRY, true, -1.0, true)
		draw_circle(bc + Vector2(3.2, 0.0), 3.1, Color("e0554c"), true, -1.0, true)
		draw_circle(bc + Vector2(-4.0, 0.0), 1.1, Color("ffe6d2"), true, -1.0, true)
		draw_line(bc + Vector2(-1.0, -2.0), bc + Vector2(3.0, -7.0), PINE_LIGHT, 1.6, true)
		draw_line(bc + Vector2(1.0, -3.0), bc + Vector2(6.5, -4.5), PINE, 1.5, true)

	if _show_card:
		if _back_pts.size() == 4:
			var sh_pts := PackedVector2Array([_back_pts[0] + Vector2(0, 4), _back_pts[1] + Vector2(0, 4), _back_pts[2] + Vector2(0, 5), _back_pts[3] + Vector2(0, 5)])
			draw_colored_polygon(sh_pts, Color(0.22, 0.11, 0.04, 0.10))
			draw_colored_polygon(_back_pts, PAPER_BACK)
			var back_line := _back_pts.duplicate()
			back_line.append(_back_pts[0])
			draw_polyline(back_line, Color("d2ae7a"), 1.0, true)

		draw_style_box(_sb_card, _card_rect)

		for i in range(0, _grain_segs.size() - 1, 2):
			draw_line(_grain_segs[i], _grain_segs[i + 1], Color(0.5, 0.32, 0.16, 0.05), 1.0, false)

		var inset := 6.0 if _card_rect.size.y < 70.0 else 8.0
		var sr := _card_rect.grow(-inset)
		if sr.size.x > 12.0 and sr.size.y > 10.0:
			draw_dashed_line(sr.position, Vector2(sr.end.x, sr.position.y), STITCH, 1.0, 4.4, true, true)
			draw_dashed_line(Vector2(sr.position.x, sr.end.y), sr.end, STITCH, 1.0, 4.4, true, true)
			draw_dashed_line(sr.position, Vector2(sr.position.x, sr.end.y), STITCH, 1.0, 4.4, true, true)
			draw_dashed_line(Vector2(sr.end.x, sr.position.y), sr.end, STITCH, 1.0, 4.4, true, true)

		if _tape_pts.size() >= 3:
			draw_colored_polygon(_tape_pts, TAPE)
			if _tape_stripes.size() >= 6:
				for i in range(0, _tape_stripes.size() - 1, 2):
					draw_line(_tape_stripes[i], _tape_stripes[i + 1], Color(1.0, 0.97, 0.86, 0.45), 1.2, true)

		if _draw_pine_flag:
			draw_set_transform(_pine_origin, 0.0, Vector2(_pine_scale, _pine_scale))
			draw_polyline(_pine_stem, Color("7d543b"), 2.0, true)
			draw_multiline(_pine_needles_a, PINE_DARK, 1.6, true)
			draw_multiline(_pine_needles_b, PINE_LIGHT, 1.35, true)
			for bp in _pine_berries:
				var cp := Vector2(bp.x, bp.y)
				draw_circle(cp, bp.z, BERRY, true, -1.0, true)
				draw_circle(cp + Vector2(-bp.z * 0.3, -bp.z * 0.3), bp.z * 0.28, Color("ffe0cf"), true, -1.0, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif _draw_narr_berry and _card_rect.size.y >= 30.0:
			# 旁白纸签左缘内侧的一枚小红果书签点（在左侧内边距内，不碰正文）。
			var p := Vector2(_card_rect.position.x + 7.0, _card_rect.position.y + 16.0)
			draw_circle(p, 2.8, BERRY, true, -1.0, true)
			draw_circle(p + Vector2(0, 6.5), 2.2, Color("e0554c"), true, -1.0, true)
			draw_line(p + Vector2(0, -2.5), p + Vector2(4, -5.5), PINE_LIGHT, 1.4, true)

	if _spk_bg_rect.size.x > 2.0 and _speaker_label.visible:
		_sb_spk.bg_color = CHORUS_COLOR if _speaker == CHORUS else SPK_COLORS[clampi(_speaker, 0, SPK_COLORS.size() - 1)]
		_sb_spk.set_corner_radius_all(roundi(minf(8.0, _spk_bg_rect.size.y * 0.38)))
		draw_style_box(_sb_spk, _spk_bg_rect)


func _draw_keycaps(c: Control) -> void:
	if _phone or _mode == "rest":
		return
	if primary.visible:
		_draw_key_group(c, Rect2(primary.position, primary.size), ["F", "1"], _sb_key_p, PINE)
	if secondary.visible:
		_draw_key_group(c, Rect2(secondary.position, secondary.size), ["2"], _sb_key_s, INK)


func _draw_key_group(c: Control, r: Rect2, labels: Array, sb: StyleBoxFlat, col: Color) -> void:
	var n := labels.size()
	if n <= 0 or r.size.x <= 0.0:
		return
	var m := _key_metrics(n, r.size.y)
	if float(m[1]) <= 0.0:
		return
	var ks: float = m[1]
	var kgap: float = m[2]
	var right_pad: float = m[3]
	var gw: float = m[0]
	var x0 := r.end.x - right_pad - gw
	var y0 := r.get_center().y - ks * 0.5
	var kfs := clampi(roundi(ks * 0.64), 9, 13)
	for i in n:
		var kr := Rect2(Vector2(x0 + float(i) * (ks + kgap), y0), Vector2(ks, ks))
		var low := kr
		low.position.y += maxf(1.2, ks * 0.1)
		c.draw_style_box(sb, low)
		c.draw_style_box(sb, kr)
		var base_y := kr.get_center().y + (_bold.get_ascent(kfs) - _bold.get_descent(kfs)) * 0.5
		c.draw_string(_bold, Vector2(kr.position.x, base_y), str(labels[i]), HORIZONTAL_ALIGNMENT_CENTER, ks, kfs, col)
