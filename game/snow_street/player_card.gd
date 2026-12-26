extends CanvasLayer
## 雪灯街坊 · 玩家开局报名卡（纯视觉与界面动效，不处理校验、存档或联网）。
## 由主会话 new() 后 add_child，再调用 present(g, player_id, allowed, first, online)。
## enter / dice / cancel / edit / opt 的信号全部留给主会话连接；本脚本只绑定内部详情页换页与悬停按压弹性动效。

signal paper_placed(bounds: Rect2)

const PAPER := Color("fff5df")
const PAPER_BACK := Color("f0d9b4")
const PAPER_EDGE := Color("d8b584")
const INK := Color("4d2c27")
const NARR_INK := Color("6b4439")
const PINE := Color("21594e")
const PINE_HOVER := Color("2d6e5f")
const PINE_PRESS := Color("173f35")
const PINE_MIST := Color("eef4e8")
const CREAM := Color("fff6df")
const BERRY := Color("b8353b")
const PLUM := Color("a22e41")

var edit: LineEdit
var opt: CheckBox
var enter: Button
var dice: Button
var cancel: Button
var warning: Label

var game = null
var regular: SystemFont
var bold: SystemFont
const Folio=preload("res://snow_street/journal_folio.gd")
var motion_off := false

var _built := false
var _root: Control
var _paper: PaperCard
var _tag_label: Label
var _title: Label
var _sub: Label
var _info_btn: Button
var _id_lbl: Label
var _id_hint: Label
var _format_hint: Label
var _share_desc: Label
var _net_note: Label
var _detail_title: Label
var _detail_labels: Array[Label] = []
var _detail_back: Button

var _first := true
var _online := false
var _detail_mode := false
var _last_vs := Vector2.ZERO

var _sb_card: StyleBoxFlat
var _sb_tag: StyleBoxFlat
var _sb_edit: StyleBoxFlat
var _sb_edit_focus: StyleBoxFlat
var _sb_p_n: StyleBoxFlat
var _sb_p_h: StyleBoxFlat
var _sb_p_p: StyleBoxFlat
var _sb_s_n: StyleBoxFlat
var _sb_s_h: StyleBoxFlat
var _sb_s_p: StyleBoxFlat
var _sb_info_n: StyleBoxFlat
var _sb_info_h: StyleBoxFlat
var _sb_empty: StyleBoxEmpty
var _cb_checked: ImageTexture
var _cb_unchecked: ImageTexture
var _cb_checked_dis: ImageTexture
var _cb_unchecked_dis: ImageTexture


class PaperCard extends Control:
	const C_BACK := Color("f0d9b4")
	const C_PINE_DARK := Color("1f5b49")
	const C_PINE_LIGHT := Color("4f9074")
	const C_BERRY := Color("d44843")

	var _rect := Rect2()
	var _share_rect := Rect2()
	var _show_share := false
	var _tag_rect := Rect2()
	var _tape_pts := PackedVector2Array()
	var _sb_card: StyleBoxFlat
	var _sb_share: StyleBoxFlat
	var _sb_tag: StyleBoxFlat

	func setup_boxes(sb_card: StyleBoxFlat, sb_tag: StyleBoxFlat) -> void:
		_sb_card = sb_card
		_sb_tag = sb_tag
		_sb_share = StyleBoxFlat.new()
		_sb_share.bg_color = Color("eef4e8")
		_sb_share.border_color = Color("bfd4bd")
		_sb_share.set_border_width_all(1)
		_sb_share.set_corner_radius_all(12)
		_sb_share.anti_aliasing = true

	func _draw() -> void:
		if _rect.size.x < 10.0 or _rect.size.y < 10.0 or _sb_card == null:
			return
		var r := Rect2(Vector2.ZERO, _rect.size)
		# 底层衬纸微斜，像手工卡片。
		var grow_r := r.grow(2.0)
		var ctr := grow_r.get_center()
		var corners: Array[Vector2] = [
			grow_r.position, Vector2(grow_r.end.x, grow_r.position.y),
			grow_r.end, Vector2(grow_r.position.x, grow_r.end.y),
		]
		var back := PackedVector2Array()
		for p in corners:
			back.append(ctr + (p - ctr).rotated(-0.011) + Vector2(3, 5))
		draw_colored_polygon(back, Color(0.22, 0.11, 0.04, 0.10))
		draw_colored_polygon(back, C_BACK)
		var back_line := back.duplicate()
		back_line.append(back[0])
		draw_polyline(back_line, Color("d2ae7a"), 1.2, true)

		draw_style_box(_sb_card, r)

		# 纸面极浅细纹。
		var seed_v := int(absf(r.size.x * 13.0 + r.size.y * 7.0)) + 31
		for i in 24:
			seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
			var gx := float(seed_v % 1000) / 1000.0
			seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
			var gy := float(seed_v % 1000) / 1000.0
			var px := 14.0 + gx * maxf(0.0, r.size.x - 34.0)
			var py := 16.0 + gy * maxf(0.0, r.size.y - 30.0)
			draw_line(Vector2(px, py), Vector2(px + 3.0, py - 0.6), Color(0.5, 0.32, 0.16, 0.045), 1.0, false)

		# 内圈虚线缝线。
		var sr := r.grow(-8.0)
		var stitch := Color(0.74, 0.55, 0.33, 0.36)
		draw_dashed_line(sr.position, Vector2(sr.end.x, sr.position.y), stitch, 1.2, 4.6, true, true)
		draw_dashed_line(Vector2(sr.position.x, sr.end.y), sr.end, stitch, 1.2, 4.6, true, true)
		draw_dashed_line(sr.position, Vector2(sr.position.x, sr.end.y), stitch, 1.2, 4.6, true, true)
		draw_dashed_line(Vector2(sr.end.x, sr.position.y), sr.end, stitch, 1.2, 4.6, true, true)

		# 数据说明小内框。
		if _show_share and _share_rect.size.x > 10.0 and _share_rect.size.y > 10.0:
			draw_style_box(_sb_share, _share_rect)

		# 左上松枝标签底。
		if _tag_rect.size.x > 10.0:
			draw_style_box(_sb_tag, _tag_rect)
			var o := _tag_rect.position + Vector2(1.0, _tag_rect.size.y * 0.5)
			draw_set_transform(o, -0.18, Vector2.ONE)
			draw_polyline(PackedVector2Array([Vector2(-12, 10), Vector2(-3, 0), Vector2(6, -8)]), Color("7d543b"), 2.0, true)
			draw_multiline(PackedVector2Array([
				Vector2(-7, 5), Vector2(-13, -1), Vector2(-4, 2), Vector2(-8, -6),
				Vector2(0, -2), Vector2(0, -10), Vector2(-2, 1), Vector2(1, 9),
			]), C_PINE_DARK, 1.8, true)
			draw_multiline(PackedVector2Array([
				Vector2(-6, 4), Vector2(-11, -2), Vector2(1, -3), Vector2(2, -10),
			]), C_PINE_LIGHT, 1.3, true)
			for b in [Vector3(-3, 6, 3.4), Vector3(3.5, -5, 3.0), Vector3(1.5, 1, 2.6)]:
				draw_circle(Vector2(b.x, b.y), b.z, C_BERRY, true, -1.0, true)
				draw_circle(Vector2(b.x - 1.0, b.y - 1.0), b.z * 0.3, Color("ffe9d6"), true, -1.0, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# 顶沿和纸胶带（已避开标签与右上角 i 按钮）。
		if _tape_pts.size() >= 3:
			draw_colored_polygon(_tape_pts, Color(0.96, 0.78, 0.40, 0.48))
			for x in [0.25, 0.5, 0.75]:
				var sx := lerpf(_tape_pts[0].x, _tape_pts[2].x, x)
				draw_line(Vector2(sx, _tape_pts[0].y + 1.5), Vector2(sx, _tape_pts[5].y - 1.2), Color(1.0, 0.97, 0.86, 0.45), 1.2, true)


func _ready() -> void:
	_ensure_built()
	_layout()


func _process(_delta: float) -> void:
	if not _built or not is_inside_tree():
		return
	var vs := _viewport_size()
	if vs.distance_to(_last_vs) > 0.5:
		_layout()


func _notification(what: int) -> void:
	if _built and what == NOTIFICATION_ENTER_TREE and is_inside_tree():
		_layout()


func _viewport_size() -> Vector2:
	if is_inside_tree() and get_viewport() != null:
		var r := get_viewport().get_visible_rect().size
		if is_finite(r.x) and is_finite(r.y) and r.x >= 64.0 and r.y >= 64.0:
			return r
	return Vector2(1280, 800)


func present(g, player_id: String, allowed: bool, first: bool, online: bool) -> void:
	game = g
	_ensure_built()
	_first = first
	_online = online
	_detail_mode = false
	edit.text = player_id
	opt.button_pressed = allowed
	opt.disabled = false
	warning.text = ""
	enter.text = "进屋吧" if first else "保存"
	cancel.text = "取消"
	_tag_label.text = "冬日报名卡" if first else "修改名片"
	if is_inside_tree():
		show()
	_layout()
	_paper.modulate.a = 1.0
	if is_inside_tree() and not motion_off:
		var tw := _paper.create_tween()
		_paper.modulate.a = 0.0
		tw.tween_property(_paper, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	motion_off = DisplayServer.get_name() == "headless"

	regular = SystemFont.new()
	regular.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "SimHei", "sans-serif"])
	bold = SystemFont.new()
	bold.font_names = regular.font_names
	bold.font_weight = 700
	regular.fallbacks = [preload("res://snow_street/diary/ChillRoundF.res"), preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")]
	bold.fallbacks = regular.fallbacks

	_sb_empty = StyleBoxEmpty.new()
	_sb_card = _box(PAPER, PAPER_EDGE, 2, 20, 16, Vector2(0, 6), Color(0.22, 0.11, 0.04, 0.22), 0)
	_sb_tag = _box(PLUM, Color("fbd395"), 1, 9, 4, Vector2(0, 2), Color(0.24, 0.1, 0.05, 0.24), 0)
	_sb_tag.content_margin_left = 12
	_sb_tag.content_margin_right = 12

	_sb_edit = _box(Color("fffdf6"), Color("c9a67a"), 1, 11, 0, Vector2.ZERO, Color(0, 0, 0, 0), 8)
	_sb_edit.content_margin_left = 14
	_sb_edit.content_margin_right = 14
	_sb_edit_focus = _box(Color("fffef9"), PINE, 2, 11, 0, Vector2.ZERO, Color(0, 0, 0, 0), 8)
	_sb_edit_focus.content_margin_left = 14
	_sb_edit_focus.content_margin_right = 14

	_sb_p_n = _box(PINE, Color("f2cf8b"), 1, 14, 3, Vector2(0, 3), Color(0.2, 0.1, 0.04, 0.26), 6)
	_sb_p_h = _box(PINE_HOVER, Color("ffe09a"), 1, 14, 4, Vector2(0, 3), Color(0.2, 0.1, 0.04, 0.28), 6)
	_sb_p_p = _box(PINE_PRESS, Color("e5b866"), 1, 14, 1, Vector2(0, 1), Color(0.2, 0.1, 0.04, 0.24), 6)

	_sb_s_n = _box(Color("fff8e8"), Color("c89352"), 1, 11, 1, Vector2(0, 1), Color(0.24, 0.12, 0.05, 0.18), 6)
	_sb_s_h = _box(Color("ffedd0"), Color("b67b38"), 1, 11, 2, Vector2(0, 2), Color(0.24, 0.12, 0.05, 0.20), 6)
	_sb_s_p = _box(Color("efd1a3"), Color("a8692c"), 1, 11, 0, Vector2.ZERO, Color(0, 0, 0, 0), 6)

	_sb_info_n = _box(PINE_MIST, PINE, 1, 10, 1, Vector2(0, 1), Color(0.12, 0.28, 0.2, 0.16), 0)
	_sb_info_h = _box(Color("d1e9d8"), PINE, 1, 10, 2, Vector2(0, 2), Color(0.12, 0.28, 0.2, 0.2), 0)

	_make_check_icons()

	_root = Control.new()
	_root.name = "WelcomeRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.focus_mode = Control.FOCUS_NONE
	add_child(_root)

	_paper = PaperCard.new()
	_paper.name = "CardPaper"
	_paper.mouse_filter = Control.MOUSE_FILTER_STOP
	_paper.focus_mode = Control.FOCUS_NONE
	_paper.setup_boxes(_sb_card, _sb_tag)
	_root.add_child(_paper)

	_tag_label = _make_label(_paper, "冬日报名卡", bold, 13, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	_title = _make_label(_paper, "雪灯街坊", Folio.Marker, 32, PINE, HORIZONTAL_ALIGNMENT_LEFT)
	_sub = _make_label(_paper, "今天怎么称呼你呀？", Folio.RoundFace, 19, NARR_INK, HORIZONTAL_ALIGNMENT_LEFT)
	_info_btn = _make_button(_paper, "i", _sb_info_n, _sb_info_h, _sb_p_p, bold, 17, PINE)
	_info_btn.tooltip_text = "看看会收集哪些数据、怎么关闭"
	_info_btn.pressed.connect(func(): _set_detail(not _detail_mode))

	_id_lbl = _make_label(_paper, "玩家 ID", bold, 16, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_id_hint = _make_label(_paper, "只留本机 · 不用真名", regular, 13, NARR_INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_format_hint = _make_label(_paper, "2–16 个字，中文、字母、数字或 - _", regular, 12, NARR_INK, HORIZONTAL_ALIGNMENT_LEFT)

	edit = LineEdit.new()
	edit.name = "PlayerIdEdit"
	edit.add_theme_font_override("font", regular)
	edit.add_theme_font_size_override("font_size", 19)
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_placeholder_color", Color("a68f78"))
	edit.add_theme_color_override("font_uneditable_color", NARR_INK)
	edit.add_theme_color_override("caret_color", PINE)
	edit.add_theme_color_override("font_selected_color", INK)
	edit.add_theme_color_override("selection_color", Color(0.31, 0.56, 0.45, 0.26))
	edit.add_theme_stylebox_override("normal", _sb_edit)
	edit.add_theme_stylebox_override("focus", _sb_edit_focus)
	edit.add_theme_stylebox_override("read_only", _sb_edit)
	edit.placeholder_text = "2–16 个字，不用真名"
	edit.max_length = 16
	edit.select_all_on_focus = true
	edit.custom_minimum_size = Vector2(60, 40)
	_paper.add_child(edit)

	dice = _make_button(_paper, "换一个", _sb_s_n, _sb_s_h, _sb_s_p, bold, 15, INK)
	dice.tooltip_text = "换一个随机昵称（不用真名）"

	warning = _make_label(_paper, "", regular, 14, BERRY, HORIZONTAL_ALIGNMENT_LEFT)
	warning.name = "WarningLabel"
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.clip_text = true
	warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	warning.add_theme_constant_override("line_spacing", 0)

	opt = CheckBox.new()
	opt.name = "ShareCheck"
	opt.text = "我愿意上传游玩数据"
	opt.focus_mode = Control.FOCUS_NONE
	opt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	opt.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	opt.add_theme_font_override("font", bold)
	opt.add_theme_font_size_override("font_size", 16)
	opt.add_theme_color_override("font_color", INK)
	opt.add_theme_color_override("font_hover_color", PINE)
	opt.add_theme_color_override("font_pressed_color", PINE_PRESS)
	opt.add_theme_color_override("font_hover_pressed_color", PINE_PRESS)
	opt.add_theme_color_override("font_disabled_color", Color("8b7a68"))
	opt.add_theme_color_override("font_focus_color", INK)
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		opt.add_theme_stylebox_override(s, _sb_empty)
	opt.add_theme_constant_override("h_separation", 8)
	opt.add_theme_icon_override("checked", _cb_checked)
	opt.add_theme_icon_override("unchecked", _cb_unchecked)
	opt.add_theme_icon_override("checked_disabled", _cb_checked_dis)
	opt.add_theme_icon_override("unchecked_disabled", _cb_unchecked_dis)
	opt.add_theme_icon_override("radio_checked", _cb_checked)
	opt.add_theme_icon_override("radio_unchecked", _cb_unchecked)
	_paper.add_child(opt)

	_share_desc = _make_label(_paper, "", regular, 13, NARR_INK, HORIZONTAL_ALIGNMENT_LEFT)
	_net_note = _make_label(_paper, "", regular, 13, NARR_INK, HORIZONTAL_ALIGNMENT_LEFT)

	enter = _make_button(_paper, "进屋吧", _sb_p_n, _sb_p_h, _sb_p_p, bold, 19, CREAM)
	cancel = _make_button(_paper, "取消", _sb_s_n, _sb_s_h, _sb_s_p, bold, 17, INK)
	cancel.tooltip_text = "保留原来的 ID 与设置"

	_detail_title = _make_label(_paper, "会传什么，不传什么", bold, 21, PINE, HORIZONTAL_ALIGNMENT_LEFT)
	var bullets: Array[String] = [
		"勾选后只发一个随机编号，以及：进度、时长、选择、小游戏次数，以及试衣和购买次数。",
		"保留 30 天：统计滚动保留 30 天，每个随机编号只保留最新一份。",
		"随时关闭：取消勾选，或在「时光」菜单里随时关闭，关闭后立即停止。",
		"不传你取的「玩家 ID」，也不传照片或截图。",
		"不勾也能完整游玩，以后想改主意随时可以回来。",
	]
	for b in bullets:
		var l := _make_label(_paper, "·  " + b, regular, 15, INK, HORIZONTAL_ALIGNMENT_LEFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.clip_text = true
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		l.add_theme_constant_override("line_spacing", 2)
		_detail_labels.append(l)

	_detail_back = _make_button(_paper, "返回", _sb_s_n, _sb_s_h, _sb_s_p, bold, 16, INK)
	_detail_back.pressed.connect(func(): _set_detail(false))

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


func _make_label(parent: Node, txt: String, fnt: Font, sz: int, col: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.focus_mode = Control.FOCUS_NONE
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = false
	l.add_theme_font_override("font", fnt)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _make_button(parent: Node, txt: String, n: StyleBoxFlat, h: StyleBoxFlat, p: StyleBoxFlat, fnt: Font, sz: int, col: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.clip_text = false
	b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_theme_font_override("font", fnt)
	b.add_theme_font_size_override("font_size", sz)
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", CREAM if col == CREAM else PINE)
	b.add_theme_color_override("font_pressed_color", col)
	b.add_theme_color_override("font_hover_pressed_color", col)
	b.add_theme_color_override("font_focus_color", col)
	b.add_theme_color_override("font_disabled_color", Color("efe0c4") if col == CREAM else Color("9b8673"))
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("disabled", n)
	b.add_theme_stylebox_override("focus", _sb_empty)
	b.mouse_entered.connect(func(): _spring(b, 1.018, 0.0, 0.15))
	b.mouse_exited.connect(func(): _spring(b, 1.0, 0.0, 0.16))
	b.button_down.connect(func(): _spring(b, 0.975, 0.0, 0.08))
	b.button_up.connect(func(): _spring(b, 1.0, 0.0, 0.14))
	parent.add_child(b)
	return b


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


func _make_check_icons() -> void:
	_cb_unchecked = _svg_tex('<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" viewBox="0 0 28 28"><rect x="3" y="3" width="22" height="22" rx="6" fill="#fffdf6" stroke="#946d49" stroke-width="2"/></svg>')
	_cb_checked = _svg_tex('<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" viewBox="0 0 28 28"><rect x="3" y="3" width="22" height="22" rx="6" fill="#21594e" stroke="#f3bc62" stroke-width="1.6"/><path d="M8 14.5l4.2 4.2L20.5 10" fill="none" stroke="#fff5df" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg>')
	_cb_unchecked_dis = _svg_tex('<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" viewBox="0 0 28 28"><rect x="3" y="3" width="22" height="22" rx="6" fill="#ece3d1" stroke="#b5a48d" stroke-width="2"/></svg>')
	_cb_checked_dis = _svg_tex('<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" viewBox="0 0 28 28"><rect x="3" y="3" width="22" height="22" rx="6" fill="#7aa396" stroke="#d5c7a8" stroke-width="1.4"/><path d="M8 14.5l4.2 4.2L20.5 10" fill="none" stroke="#f4efe2" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg>')


func _svg_tex(xml: String) -> ImageTexture:
	var im := Image.new()
	var err := im.load_svg_from_string(xml, 1.0)
	if err != OK:
		return null
	return ImageTexture.create_from_image(im)


func _set_detail(on: bool) -> void:
	_detail_mode = on
	_layout()


func _set_font_sz(c: Control, sz: int) -> void:
	if c.get_theme_font_size("font_size") != sz:
		c.add_theme_font_size_override("font_size", sz)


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


func _wrap_height(l: Label, fnt: Font, width: float, sz: int, min_h: float) -> float:
	_set_font_sz(l, sz)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size = Vector2(maxf(8.0, width), 200.0)
	var lh := maxf(12.0, float(fnt.get_height(sz)) + 2.0)
	var lines := 1
	if l.is_inside_tree():
		lines = maxi(1, l.get_line_count())
		lh = maxf(12.0, float(l.get_line_height()) + 1.0)
	else:
		var ms := fnt.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, maxf(8.0, width), sz)
		lines = clampi(roundi(ms.y / maxf(1.0, fnt.get_height(sz))), 1, 12)
	return maxf(min_h, float(lines) * lh + 3.0)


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
	_root.size = vs
	var compact := vs.y < 560.0 or vs.x < 860.0

	_tag_label.visible = true
	_title.visible = not _detail_mode
	_sub.visible = not _detail_mode
	_info_btn.visible = not _detail_mode
	_format_hint.visible = false
	for c in [edit, dice, warning, opt, _id_lbl, _id_hint, _share_desc, _net_note, enter]:
		c.visible = not _detail_mode
	cancel.visible = (not _first) and (not _detail_mode)
	_detail_title.visible = _detail_mode
	for l in _detail_labels:
		l.visible = _detail_mode
	_detail_back.visible = _detail_mode

	if compact:
		_layout_compact(vs)
	else:
		_layout_regular(vs)
	paper_placed.emit(_paper.get_global_rect())


func _layout_regular(vs: Vector2) -> void:
	opt.text = "我愿意上传游玩数据"
	var cw := clampf(vs.x * 0.375, 444.0, 486.0)
	var cx := clampf(vs.x * 0.045, 20.0, maxf(20.0, vs.x - cw - 20.0))
	var pad_x := 30.0
	var inner_w := cw - pad_x * 2.0

	_title.add_theme_font_override("font", Folio.Marker)
	_set_font_sz(_title, 32)
	_set_font_sz(_sub, 19)
	_set_font_sz(_id_lbl, 16)
	_set_font_sz(_id_hint, 13)
	_id_hint.text = "只留本机 · 不用真名"
	_set_font_sz(edit, 19)
	_set_font_sz(warning, 13)
	_set_font_sz(enter, 19)
	_set_font_sz(cancel, 17)
	_format_hint.text = "2–16 个字，中文、字母、数字或 - _"

	var share_h := 104.0
	var warn_band := 44.0
	var main_need := 26.0 + 42.0 + 3.0 + 25.0 + 11.0 + 23.0 + 3.0 + 46.0 + 4.0 + warn_band + 6.0 + share_h + 14.0 + 52.0 + 22.0
	var det_need := _detail_height(inner_w, false)
	var ch := minf(vs.y - 52.0, maxf(main_need, det_need))
	var cy := clampf((vs.y - ch) * 0.5 + 6.0, 26.0, maxf(26.0, vs.y - ch - 16.0))
	_apply_card_rect(Vector2(cx, cy), Vector2(cw, ch), _tag_width("冬日报名卡" if _first else "修改名片", 13), true)

	if not _detail_mode:
		var x0 := pad_x
		var y := 26.0
		_place(_title, Rect2(Vector2(x0, y), Vector2(inner_w - 46.0, 42)))
		_place(_sub, Rect2(Vector2(x0, y + 45.0), Vector2(inner_w, 25)))
		_place(_info_btn, Rect2(Vector2(cw - pad_x - 36.0, y + 2.0), Vector2(36, 38)))
		_set_font_sz(_info_btn, 17)

		var iy := y + 45.0 + 25.0 + 11.0
		_place(_id_lbl, Rect2(Vector2(x0, iy), Vector2(100, 23)))
		_place(_id_hint, Rect2(Vector2(x0 + 100, iy), Vector2(inner_w - 100, 23)))

		var ey := iy + 26.0
		var dice_w := clampf(_measure(bold, dice.text, 15) + 32.0, 86.0, 116.0)
		_set_font_sz(dice, 15)
		_place(dice, Rect2(Vector2(x0 + inner_w - dice_w, ey), Vector2(dice_w, 46)))
		_place(edit, Rect2(Vector2(x0, ey), Vector2(inner_w - dice_w - 10.0, 46)))
		edit.placeholder_text = "2–16 个字，不用真名"

		var wy := ey + 50.0
		_place(warning, Rect2(Vector2(x0, wy), Vector2(inner_w, warn_band - 4.0)))

		var sy := wy + warn_band + 6.0
		_paper._share_rect = Rect2(Vector2(x0 - 6.0, sy), Vector2(inner_w + 12.0, share_h))
		var tx := x0 + 10.0
		var tw := inner_w - 20.0
		_set_font_sz(opt, _fit_font(bold, opt.text, 17, 15, tw - 34.0))
		opt.add_theme_font_override("font", bold)
		opt.add_theme_constant_override("h_separation", 8)
		_place(opt, Rect2(Vector2(tx, sy + 7.0), Vector2(tw, 36)))

		_share_desc.text = "勾选才发随机编号与游玩统计；玩家取的 ID 只留本机，不勾也能玩。"
		_share_desc.add_theme_font_override("font", regular)
		_set_font_sz(_share_desc, _fit_font(regular, _share_desc.text, 13, 12, tw))
		_place(_share_desc, Rect2(Vector2(tx, sy + 44.0), Vector2(tw, 22)))

		_set_font_sz(_net_note, 13)
		if _online:
			_net_note.text = "保留 30 天 · 随时在「时光」关闭 · 详情点右上角 i"
			_net_note.add_theme_color_override("font_color", NARR_INK)
			_net_note.add_theme_font_override("font", regular)
			_set_font_sz(_net_note, _fit_font(regular, _net_note.text, 13, 12, tw))
		else:
			_net_note.text = "当前是离线试玩，不会上传。"
			_net_note.add_theme_color_override("font_color", PLUM)
			_net_note.add_theme_font_override("font", bold)
		_place(_net_note, Rect2(Vector2(tx, sy + 69.0), Vector2(tw, 23)))

		var by := sy + share_h + 14.0
		if _first:
			var ew := clampf(_measure(bold, enter.text, 19) + 72.0, 200.0, inner_w)
			_place(enter, Rect2(Vector2(x0 + (inner_w - ew) * 0.5, by), Vector2(ew, 52)))
		else:
			_place(cancel, Rect2(Vector2(x0, by), Vector2(116, 52)))
			_place(enter, Rect2(Vector2(x0 + 128.0, by), Vector2(inner_w - 128.0, 52)))
	else:
		_paper._share_rect = Rect2()
		_detail_layout_inner(Vector2(pad_x, 26.0), inner_w, ch - 26.0, false)


func _layout_compact(vs: Vector2) -> void:
	opt.text = "我愿意上传游玩数据"
	var cw := minf(vs.x - 24.0, clampf(vs.x * 0.6, 420.0, 496.0))
	cw = maxf(cw, minf(vs.x - 24.0, 280.0))
	var cx := clampf(vs.x * 0.024, 12.0, maxf(12.0, vs.x - cw - 12.0))
	var pad_x := 20.0
	var inner_w := cw - pad_x * 2.0
	var col_gap := 14.0
	var col_w := maxf(120.0, (inner_w - col_gap) * 0.5)
	var col_h := 104.0

	var warn_band := 38.0
	var main_need := 20.0 + 32.0 + 10.0 + col_h + 4.0 + warn_band + 6.0 + 42.0 + 14.0
	var det_need := _detail_height(inner_w, true)
	var ch := minf(vs.y - 32.0, maxf(main_need, det_need))
	var cy := clampf((vs.y - ch) * 0.5, 18.0, maxf(18.0, vs.y - ch - 10.0))
	_apply_card_rect(Vector2(cx, cy), Vector2(cw, ch), _tag_width("冬日报名卡" if _first else "修改名片", 12), false)

	if not _detail_mode:
		var x0 := pad_x
		var y := 20.0
		_title.add_theme_font_override("font", Folio.Marker)
		_set_font_sz(_title, 24)
		var tw := _measure(bold, "雪灯街坊", 24) + 4.0
		_place(_title, Rect2(Vector2(x0 + 2.0, y), Vector2(tw, 32)))
		var sx := x0 + 2.0 + tw + 10.0
		var max_sub_w := maxf(60.0, (x0 + inner_w - 38.0) - sx)
		var sub_fs := _fit_font(Folio.RoundFace, _sub.text, 15, 13, max_sub_w)
		_set_font_sz(_sub, sub_fs)
		_place(_sub, Rect2(Vector2(sx, y + 5.0), Vector2(max_sub_w, 24)))

		_place(_info_btn, Rect2(Vector2(x0 + inner_w - 34.0, y - 1.0), Vector2(34, 36)))
		_set_font_sz(_info_btn, 16)

		var cy0 := y + 42.0
		# 左栏：ID 标签、输入框与随机按钮、格式提示。
		_set_font_sz(_id_lbl, 15)
		_place(_id_lbl, Rect2(Vector2(x0, cy0), Vector2(col_w * 0.46, 22)))
		_set_font_sz(_id_hint, 12)
		_id_hint.text = "只留本机"
		_place(_id_hint, Rect2(Vector2(x0 + col_w * 0.46, cy0), Vector2(col_w * 0.54, 22)))
		var dice_w := clampf(_measure(bold, dice.text, 14) + 26.0, 66.0, 80.0)
		_set_font_sz(dice, 14)
		_place(dice, Rect2(Vector2(x0 + col_w - dice_w, cy0 + 26.0), Vector2(dice_w, 40)))
		_set_font_sz(edit, 18)
		_place(edit, Rect2(Vector2(x0, cy0 + 26.0), Vector2(maxf(60.0, col_w - dice_w - 8.0), 40)))
		edit.placeholder_text = "2–16 个字"
		_format_hint.text = "2–16 字 · 中英文/数字/-_"
		_set_font_sz(_format_hint, _fit_font(regular, _format_hint.text, 12, 11, col_w))
		_format_hint.visible = true
		_place(_format_hint, Rect2(Vector2(x0, cy0 + 70.0), Vector2(col_w, 22)))

		# 右栏：分享勾选 + 本机说明 + 联网/离线状态。
		var rx := x0 + col_w + col_gap
		_paper._share_rect = Rect2(Vector2(rx - 4.0, cy0), Vector2(col_w + 8.0, col_h))
		var tx := rx + 5.0
		var sw := col_w - 10.0
		opt.add_theme_font_override("font", bold)
		opt.add_theme_constant_override("h_separation", 5)
		var opt_sz := _fit_font(bold, opt.text, 15, 13, sw - 33.0)
		_set_font_sz(opt, opt_sz)
		_place(opt, Rect2(Vector2(tx, cy0 + 2.0), Vector2(sw, 36)))

		_share_desc.text = "ID 只留本机，不勾也能玩。"
		_share_desc.add_theme_font_override("font", regular)
		_share_desc.add_theme_color_override("font_color", NARR_INK)
		_set_font_sz(_share_desc, _fit_font(regular, _share_desc.text, 13, 12, sw))
		_place(_share_desc, Rect2(Vector2(tx, cy0 + 42.0), Vector2(sw, 21)))

		if _online:
			_net_note.text = "勾选才发匿名编号与统计"
			_net_note.add_theme_color_override("font_color", NARR_INK)
			_net_note.add_theme_font_override("font", regular)
		else:
			_net_note.text = "当前是离线试玩，不会上传。"
			_net_note.add_theme_color_override("font_color", PLUM)
			_net_note.add_theme_font_override("font", bold)
		_set_font_sz(_net_note, _fit_font(bold if not _online else regular, _net_note.text, 13, 12, sw))
		_place(_net_note, Rect2(Vector2(tx, cy0 + 65.0), Vector2(sw, 36)))

		var wy := cy0 + col_h + 4.0
		_set_font_sz(warning, 12 if inner_w < 360.0 else 13)
		_place(warning, Rect2(Vector2(x0, wy), Vector2(inner_w, warn_band - 4.0)))

		var by := wy + warn_band + 6.0
		if _first:
			_set_font_sz(enter, 18)
			var ew := clampf(_measure(bold, enter.text, 18) + 64.0, 184.0, inner_w)
			_place(enter, Rect2(Vector2(x0 + (inner_w - ew) * 0.5, by), Vector2(ew, 42)))
		else:
			_set_font_sz(enter, 18)
			_set_font_sz(cancel, 16)
			_place(cancel, Rect2(Vector2(x0, by), Vector2(92, 42)))
			_place(enter, Rect2(Vector2(x0 + 104.0, by), Vector2(inner_w - 104.0, 42)))
	else:
		_paper._share_rect = Rect2()
		_detail_layout_inner(Vector2(pad_x, 20.0), inner_w, ch - 20.0, true)


func _tag_width(txt: String, sz: int) -> float:
	return clampf(_measure(bold, txt, sz) + 48.0, 112.0, 178.0)


func _apply_card_rect(pos: Vector2, sz: Vector2, tag_w: float, roomy: bool) -> void:
	_paper.position = pos
	_paper.size = sz
	_paper._rect = Rect2(Vector2.ZERO, sz)
	_set_font_sz(_tag_label, 13 if roomy else 12)
	var th := 25.0 if roomy else 23.0
	var tr := Rect2(Vector2(34.0, -11.0 if roomy else -10.0), Vector2(tag_w, th))
	_paper._tag_rect = tr
	_place(_tag_label, Rect2(Vector2(tr.position.x + 10.0, tr.position.y), Vector2(tr.size.x - 12.0, tr.size.y)))
	_paper._show_share = not _detail_mode

	_paper._tape_pts.clear()
	var tw := 62.0 if roomy else 46.0
	var tx := sz.x - (124.0 if roomy else 108.0)
	if tx > tr.end.x + 24.0:
		var ty := -5.0
		_paper._tape_pts = PackedVector2Array([
			Vector2(tx + 1.0, ty), Vector2(tx + tw * 0.5, ty + 0.4), Vector2(tx + tw - 1.0, ty),
			Vector2(tx + tw - 1.4, ty + 4.0), Vector2(tx + tw - 0.8, ty + 9.0), Vector2(tx + tw - 1.4, ty + 12.0),
			Vector2(tx + tw * 0.5, ty + 11.4), Vector2(tx + 0.6, ty + 12.0), Vector2(tx + 0.2, ty + 5.0),
		])
	_paper.queue_redraw()


func _detail_height(inner_w: float, compact: bool) -> float:
	var fs := 13 if compact else 15
	var gap := 6.0 if compact else 8.0
	var text_w := inner_w - 20.0
	var total := 0.0
	for l in _detail_labels:
		total += _wrap_height(l, regular, text_w, fs, 20.0) + gap
	total -= gap
	var head_h := 30.0 if compact else 36.0
	var top_pad := 20.0 if compact else 26.0
	var btn_h := 38.0 if compact else 44.0
	return top_pad + head_h + (8.0 if compact else 12.0) + total + (10.0 if compact else 14.0) + btn_h + (14.0 if compact else 20.0)


func _detail_layout_inner(origin: Vector2, inner_w: float, avail_h: float, compact: bool) -> void:
	var y := origin.y
	_detail_title.add_theme_font_override("font", bold)
	_set_font_sz(_detail_title, 18 if compact else 22)
	_place(_detail_title, Rect2(Vector2(origin.x, y), Vector2(inner_w, 30.0 if compact else 36.0)))
	y += (30.0 if compact else 36.0) + (8.0 if compact else 12.0)

	var fs := 13 if compact else 15
	var gap := 6.0 if compact else 8.0
	var text_w := inner_w - 20.0
	var btn_h := 38.0 if compact else 44.0
	var budget_end := origin.y + avail_h - btn_h - (12.0 if compact else 18.0)
	for i in _detail_labels.size():
		var l: Label = _detail_labels[i]
		var h := _wrap_height(l, regular, text_w, fs, 20.0)
		var lh_box := minf(h, maxf(18.0, budget_end - y))
		_place(l, Rect2(Vector2(origin.x + 2.0, y), Vector2(text_w + 16.0, lh_box)))
		l.add_theme_color_override("font_color", PLUM if i == 4 else INK)
		y += lh_box + gap

	_detail_back.visible = true
	_set_font_sz(_detail_back, 16 if compact else 17)
	var bw := clampf(_measure(bold, _detail_back.text, 16 if compact else 17) + 44.0, 96.0, 140.0)
	_place(_detail_back, Rect2(Vector2(origin.x + inner_w - bw, budget_end + (12.0 if compact else 18.0) - 4.0), Vector2(bw, btn_h)))
