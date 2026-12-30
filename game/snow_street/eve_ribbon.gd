extends CanvasLayer
## 平安夜五幕近景演出的手帐字幕签。
## 只负责显示与提供点按范围：所有控件均忽略鼠标，不处理输入、玩法或存档。

var areas: Dictionary = {}

const PAPER := Color("fff5df")
const PAPER_BORDER := Color("d8b584")
const INK := Color("4d2c27")
const NARRATION_INK := Color("6b4439")
const PINE := Color("21594e")
const PINE_LIGHT := Color("4f9074")
const PINE_DARK := Color("1f5b49")
const PLUM := Color("a22e41")
const CREAM := Color("fff6df")
const HONEY := Color("f3bc62")
const STAR_FILL := Color("ffdc78")
const STAR_EDGE := Color("995439")
const BERRY := Color("d44843")
const INNER_RATIOS := [0.5, 0.46, 0.51, 0.45, 0.49]
const MAX_CHOICES := 3

class RibbonArt extends Control:
	var host = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if host != null and is_instance_valid(host):
			host._draw_art(self)

var _built := false
var _root: Control
var _art: RibbonArt
var _chapter_label: Label
var _speaker_label: Label
var _line_label: Label
var _status_label: Label
var _return_btn: Button
var _pause_btn: Button
var _capture_btn: Button
var _can_capture := false
var _choice_btns: Array = []

var _regular: Font
var _bold: Font
var _sb_tag: StyleBoxFlat
var _sb_slip: StyleBoxFlat
var _sb_speaker: StyleBoxFlat
var _sb_status: StyleBoxFlat
var _sb_top: StyleBoxFlat
var _sb_top_hover: StyleBoxFlat
var _sb_top_press: StyleBoxFlat
var _sb_pause_on: StyleBoxFlat
var _sb_choice: StyleBoxFlat
var _sb_choice_hover: StyleBoxFlat
var _sb_choice_press: StyleBoxFlat
var _sb_thread_bg: StyleBoxFlat
var _sb_thread_fill: StyleBoxFlat
var _sb_empty: StyleBoxEmpty

# 当前状态（只存纯数据，不保留外部字典引用）。
var _title := ""
var _num := 1
var _speaker := ""
var _line := ""
var _cids: Array[String] = []
var _ctexts: Array[String] = []
var _anchors_map: Dictionary = {}
var _phone := false
var _safe := Vector3.ZERO  # 画布上的侧边留白、顶部状态栏、底部手势区
var _paused := false
var _reduced := false
var _remaining := 1.0
var _time := 0.0
var _seq := false

var _subtitle := preload("res://snow_street/subtitle_flow.gd").new()
var _anim_t := 0.0
var _last_vs := Vector2.ZERO

# 布局结果（屏幕/画布坐标，原点为 Vector2.ZERO，尺寸取 get_visible_rect().size）。
var _top_limit := 72.0
var _zone_top := 664.0
var _chapter_bg_rect := Rect2()
var _tag_star_pos := Vector2.ZERO
var _tag_star_r := 5.0
var _pip_pos := PackedVector2Array()
var _pip_r := 3.5
var _slip_rect := Rect2()
var _has_speaker := false
var _speaker_bg_rect := Rect2()
var _status_bg_rect := Rect2()
var _slip_star_pos := Vector2.ZERO
var _slip_star_r := 6.0
var _thread_rect := Rect2()
var _thread_track_w := 0.0
var _thread_bottom_inset := 6.0
var _draw_tape := false
var _tape_pts := PackedVector2Array()
var _grain_rect := Rect2()
var _grain_segs := PackedVector2Array()
var _pine_stem := PackedVector2Array()
var _pine_needles_a := PackedVector2Array()
var _pine_needles_b := PackedVector2Array()
var _pine_berries: Array[Vector3] = [Vector3(-7.0, -4.5, 3.1), Vector3(-14.0, -11.0, 2.8), Vector3(-10.5, -14.5, 2.5)]
var _anchor_base := PackedVector2Array()
var _stars: Dictionary = {}
var _anchor_r := 10.0
var _poly10 := PackedVector2Array()
var _line11 := PackedVector2Array()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 12
	_ensure_ready()
	_bind_viewport()
	_relayout()
	_art.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE and _built:
		_bind_viewport()
		_relayout()
		if _art != null:
			_art.queue_redraw()


func _bind_viewport() -> void:
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_vp_size_changed):
		vp.size_changed.connect(_on_vp_size_changed)


func _on_vp_size_changed() -> void:
	if not _built:
		return
	_bind_viewport()
	_relayout()
	_art.queue_redraw()


func _process(delta: float) -> void:
	if not _built or _paused or _reduced:
		return
	_anim_t = fmod(_anim_t + minf(delta, 0.1), 600.0)
	if _anchor_base.size() > 0 and visible:
		_art.queue_redraw()


# 快门时只收起这一层的根控件，保留各按钮自身的可见状态。
func present(on: bool) -> void:
	_ensure_ready()
	_root.visible = on
	if not on:
		areas.clear()
		show_press("")


# 纸签只显示输入层认领的那一键，不另接 GUI 的鼠标或触摸事件。
func show_press(id: String) -> void:
	_return_btn.set_pressed_no_signal(id == "return")
	_pause_btn.set_pressed_no_signal(id == "pause")
	_capture_btn.set_pressed_no_signal(id == "capture")
	for i in _choice_btns.size():
		_choice_btns[i].set_pressed_no_signal(i < _cids.size() and _cids[i] == id)


func paint(state: Dictionary) -> void:
	_ensure_ready()
	_title = str(state.get("title", ""))
	_num = clampi(int(state.get("number", 1)), 1, 5)
	_speaker = str(state.get("speaker", "")).strip_edges()
	_line = str(state.get("line", ""))

	_cids.clear()
	_ctexts.clear()
	var raw_c = state.get("choices", [])
	if raw_c is Array:
		for item in raw_c:
			if _cids.size() >= MAX_CHOICES:
				break
			var cid := ""
			var ctxt := ""
			if item is Dictionary:
				if item.has("id"):
					cid = str(item["id"])
				if item.has("文字"):
					ctxt = str(item["文字"])
				elif item.has("text"):
					ctxt = str(item["text"])
				elif item.has("label"):
					ctxt = str(item["label"])
			elif item is Array:
				if item.size() >= 1:
					cid = str(item[0])
				if item.size() >= 2:
					ctxt = str(item[1])
			elif item is String:
				cid = item
				ctxt = item
			if cid == "" or cid in _cids:
				continue
			if ctxt.strip_edges() == "":
				ctxt = cid
			_cids.append(cid)
			_ctexts.append(ctxt)

	_anchors_map.clear()
	var raw_a = state.get("anchors", {})
	if raw_a is Dictionary:
		for k in raw_a:
			var v = raw_a[k]
			if v is Vector2:
				_anchors_map[str(k)] = v
			elif v is Vector2i:
				_anchors_map[str(k)] = Vector2(v)

	_phone = bool(state.get("phone", false))
	_can_capture = bool(state.get("capture", false))
	_safe = state.get("safe", Vector3.ZERO) if _phone else Vector3.ZERO
	_paused = bool(state.get("paused", false))
	_reduced = bool(state.get("reduced", false))
	_remaining = float(state.get("remaining", 1.0))
	if not is_finite(_remaining):
		_remaining = 1.0
	_remaining = clampf(_remaining, 0.0, 1.0)
	_time = float(state.get("time", 0.0))
	_seq = bool(state.get("seq", false))

	# 手动分围巾会停在这一拍。只借对白后的空纸签提示，不写入对白记录。
	if not _seq and not _paused and _line.is_empty() and _speaker.is_empty() and "tassel" in _cids:
		_line = "围巾怎么分？点上面的按钮选一种吧。" if _phone else "围巾怎么分？点上面的按钮，或按 1、2。"

	_relayout()
	_subtitle.show_line(_line_label, _line, _speaker, _reduced or _speaker.is_empty(), float(state.get("subtitle_span", 0.0)))
	_art.queue_redraw()


func tick_subtitle(dt: float) -> void:
	if not _paused and _root.visible:
		_subtitle.tick(dt)


func _viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var sz := vp.get_visible_rect().size
		if sz.x >= 16.0 and sz.y >= 16.0 and is_finite(sz.x) and is_finite(sz.y):
			return sz
	return Vector2(1280.0, 800.0)


func _measure(fnt: Font, text: String, sz: int) -> float:
	if text == "" or fnt == null:
		return 0.0
	var w := fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	if is_finite(w) and w > 0.0:
		return w
	# 无文本服务器度量时的兜底估算，保证无头/极端环境也不塌缩。
	var est := 0.0
	for i in text.length():
		est += (1.0 if text.unicode_at(i) >= 0x2E80 else 0.56) * float(sz)
	return est


func _ensure_ready() -> void:
	if _built:
		return
	_built = true
	layer = 12
	_poly10.resize(10)
	_line11.resize(11)

	_regular = preload("res://snow_street/winter_fonts.gd").face(false, true)
	_bold = preload("res://snow_street/winter_fonts.gd").face(true, true)

	_sb_tag = _make_box(Color("fff4daf2"), Color("d8b787"), 1, 14, 6, Vector2(0, 2), Color("331a122b"))
	_sb_slip = _make_box(Color("fff5dff7"), PAPER_BORDER, 1, 10, 14, Vector2(0, 4), Color("2e18123d"))
	_sb_speaker = _make_box(PLUM, Color("f2cf96"), 1, 8, 3, Vector2(0, 1), Color("3a161b3d"))
	_sb_status = _make_box(PINE, Color("cfe6d2"), 1, 8, 0, Vector2.ZERO, Color(0, 0, 0, 0))
	_sb_top = _make_box(Color("fff5e0f0"), Color("cfa876"), 1, 16, 5, Vector2(0, 2), Color("331a122e"))
	_sb_top_hover = _make_box(Color("ffe9c2"), Color("cfa876"), 1, 16, 5, Vector2(0, 2), Color("331a122e"))
	_sb_top_press = _make_box(Color("f0cfa0"), Color("b98b54"), 1, 16, 4, Vector2(0, 1), Color("331a122e"))
	_sb_pause_on = _make_box(PLUM, Color("f5cf8b"), 1, 16, 6, Vector2(0, 2), Color("3a121a4d"))
	_sb_choice = _make_box(Color("fff8e8fa"), Color("c89352"), 1, 18, 6, Vector2(0, 2), Color("361c1436"))
	_sb_choice_hover = _make_box(Color("ffefd0"), Color("b67b38"), 1, 18, 6, Vector2(0, 2), Color("361c1436"))
	_sb_choice_press = _make_box(Color("f2d5a7"), Color("a8692c"), 1, 18, 4, Vector2(0, 1), Color("361c1436"))
	_sb_thread_bg = _make_box(Color("e3cda68c"), Color(0, 0, 0, 0), 0, 2, 0, Vector2.ZERO, Color(0, 0, 0, 0))
	_sb_thread_fill = _make_box(PINE_LIGHT, Color(0, 0, 0, 0), 0, 2, 0, Vector2.ZERO, Color(0, 0, 0, 0))
	_sb_empty = StyleBoxEmpty.new()

	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_art = RibbonArt.new()
	_art.host = self
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_art)

	_chapter_label = _new_label(_bold, 16, PINE, HORIZONTAL_ALIGNMENT_LEFT)
	_speaker_label = _new_label(_bold, 15, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	_line_label = _new_label(_regular, 22, INK, HORIZONTAL_ALIGNMENT_LEFT)
	_status_label = _new_label(_bold, 13, CREAM, HORIZONTAL_ALIGNMENT_CENTER)

	_return_btn = _new_button(_bold)
	_pause_btn = _new_button(_bold)
	_capture_btn = _new_button(_bold)
	_capture_btn.text = "留影"
	_return_btn.text = "返回"
	_pause_btn.text = "暂停"
	for i in MAX_CHOICES:
		_choice_btns.append(_new_button(_bold))

	_build_pine_geometry()


func _make_box(bg: Color, border: Color, bw: int, radius: int, sh: int, sh_off: Vector2, sh_col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.shadow_size = sh
	s.shadow_offset = sh_off
	s.shadow_color = sh_col
	s.anti_aliasing = true
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 4
	s.content_margin_bottom = 4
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
	_root.add_child(l)
	return l


func _new_button(fnt: Font) -> Button:
	var b := Button.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_ARROW
	b.toggle_mode = true
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.clip_text = true
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_theme_font_override("font", fnt)
	b.add_theme_stylebox_override("focus", _sb_empty)
	b.add_theme_stylebox_override("disabled", _sb_choice)
	_root.add_child(b)
	return b


func _build_pine_geometry() -> void:
	_pine_stem.clear()
	_pine_needles_a.clear()
	_pine_needles_b.clear()
	for i in 7:
		var t := float(i) / 6.0
		_pine_stem.append(Vector2(-36.0 * t, -4.0 * t - 22.0 * t * t))
	for k in 16:
		var t := (float(k) + 0.5) / 16.0
		var pos := Vector2(-36.0 * t, -4.0 * t - 22.0 * t * t)
		var tan := Vector2(-36.0, -4.0 - 44.0 * t).normalized()
		var nrm := Vector2(-tan.y, tan.x)
		var len_l := lerpf(12.5, 6.0, t)
		var len_r := lerpf(11.0, 5.5, t)
		var dl := (tan * 0.42 + nrm * 0.92).normalized()
		var dr := (tan * 0.46 - nrm * 0.94).normalized()
		var seg_l0 := pos - nrm * 1.2
		var seg_l1 := pos + dl * len_l
		var seg_r0 := pos - nrm * 0.5
		var seg_r1 := pos + dr * len_r
		if k % 2 == 0:
			_pine_needles_a.append(seg_l0)
			_pine_needles_a.append(seg_l1)
			_pine_needles_b.append(seg_r0)
			_pine_needles_b.append(seg_r1)
		else:
			_pine_needles_b.append(seg_l0)
			_pine_needles_b.append(seg_l1)
			_pine_needles_a.append(seg_r0)
			_pine_needles_a.append(seg_r1)


static func _place(c: Control, r: Rect2) -> void:
	if c.position != r.position:
		c.position = r.position
	if c.size != r.size:
		c.size = r.size


static func _vis(c: Control, on: bool) -> void:
	if c.visible != on:
		c.visible = on


static func _set_text(c, t: String) -> void:
	if c.text != t:
		c.text = t


func _set_font_sz(l: Label, sz: int) -> void:
	if l.get_theme_font_size("font_size") != sz:
		l.add_theme_font_size_override("font_size", sz)


func _set_font_col(l: Label, col: Color) -> void:
	if l.get_theme_color("font_color") != col:
		l.add_theme_color_override("font_color", col)


func _radius(sb: StyleBoxFlat, r: int) -> void:
	if sb.corner_radius_top_left != r:
		sb.set_corner_radius_all(maxi(r, 0))


func _pad_h(sb: StyleBoxFlat, pad: float) -> void:
	var p := maxf(0.0, pad)
	if sb.content_margin_left != p:
		sb.content_margin_left = p
		sb.content_margin_right = p


func _btn_box(b: Button, sb_n: StyleBoxFlat, sb_h: StyleBoxFlat, sb_p: StyleBoxFlat) -> void:
	if b.get_theme_stylebox("normal") != sb_n:
		b.add_theme_stylebox_override("normal", sb_n)
	if b.get_theme_stylebox("hover") != sb_h:
		b.add_theme_stylebox_override("hover", sb_h)
	if b.get_theme_stylebox("pressed") != sb_p:
		b.add_theme_stylebox_override("pressed", sb_p)


func _btn_color(b: Button, col: Color) -> void:
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		if b.get_theme_color(k) != col:
			b.add_theme_color_override(k, col)


func _btn_font_sz(b: Button, sz: int) -> void:
	if b.get_theme_font_size("font_size") != sz:
		b.add_theme_font_size_override("font_size", sz)


func _relayout() -> void:
	var vs := _viewport_size()
	_last_vs = vs
	var w := vs.x
	var h := vs.y
	_place(_root, Rect2(Vector2.ZERO, vs))
	_place(_art, Rect2(Vector2.ZERO, vs))

	areas.clear()

	# ---------- 顶部 9%：极简一行 ----------
	var top_limit := h * 0.09 + _safe.y
	var top_margin := clampf(h * 0.016, 3.0, 13.0) + _safe.y
	_top_limit = top_limit
	var u := clampf(minf(h / 800.0, w / 800.0), 0.4, 1.6)
	var u_wide := maxf(u, 0.62)
	var top_h_cap := maxf(10.0, top_limit - top_margin - maxf(1.5, 2.0 * u))
	var top_btn_h := minf((58.0 if _phone else 40.0) * u_wide, top_h_cap)
	var side_margin := maxf(_safe.x, clampf(w * 0.022, 10.0, 32.0))
	var top_gap := clampf(w * 0.01, 7.0, 14.0)

	var top_fs := clampi(roundi((21.0 if _phone else 16.0) * maxf(u, 0.68)), 12, 23)
	var top_pad_min := 16.0 if _phone else 12.0
	var top_pad := maxf(top_pad_min, (20.0 if _phone else 15.0) * u)
	var ret_text_w := _measure(_bold, "返回", top_fs)
	var pause_text_w := maxf(_measure(_bold, "暂停", top_fs), _measure(_bold, "继续", top_fs))
	var ret_w := maxf(ret_text_w + 2.0 * top_pad, top_fs * 2.0 + top_pad_min * 2.0)
	var pause_w := maxf(pause_text_w + 2.0 * top_pad, top_fs * 2.0 + top_pad_min * 2.0)

	var pause_x := w - side_margin - pause_w
	var return_x := pause_x - top_gap - ret_w
	if return_x < side_margin:
		# 极窄屏兜底：收紧右侧按钮与间距，保证都在屏幕内且不重叠。
		return_x = side_margin
		ret_w = maxf(16.0, pause_x - top_gap - return_x)
	var ret_rect := Rect2(Vector2(return_x, top_margin), Vector2(ret_w, top_btn_h))
	var pause_rect := Rect2(Vector2(pause_x, top_margin), Vector2(pause_w, top_btn_h))

	_place(_return_btn, ret_rect)
	_place(_pause_btn, pause_rect)
	_vis(_return_btn, true)
	_vis(_pause_btn, true)
	_set_text(_return_btn, "返回")
	_set_text(_pause_btn, "继续" if _paused else "暂停")
	_btn_font_sz(_return_btn, top_fs)
	_btn_font_sz(_pause_btn, top_fs)
	_radius(_sb_top, roundi(top_btn_h * 0.45))
	_radius(_sb_top_hover, roundi(top_btn_h * 0.45))
	_radius(_sb_top_press, roundi(top_btn_h * 0.45))
	_radius(_sb_pause_on, roundi(top_btn_h * 0.45))
	_pad_h(_sb_top, top_pad)
	_pad_h(_sb_top_hover, top_pad)
	_pad_h(_sb_top_press, top_pad)
	_pad_h(_sb_pause_on, top_pad)
	_btn_box(_return_btn, _sb_top, _sb_top_hover, _sb_top_press)
	_btn_color(_return_btn, INK)
	if _paused:
		_btn_box(_pause_btn, _sb_pause_on, _sb_pause_on, _sb_top_press)
		_btn_color(_pause_btn, CREAM)
	else:
		_btn_box(_pause_btn, _sb_top, _sb_top_hover, _sb_top_press)
		_btn_color(_pause_btn, PINE)
	areas["return"] = ret_rect
	areas["pause"] = pause_rect

	# 左上章节小纸签（星标 + 章节名 + 五幕小星进度）。
	var chapter_text := "第 %d 幕 · %s" % [_num, _title] if _title != "" else "第 %d 幕" % _num
	# 完整演出在返回键左侧还有「演出总览」。标题过长时先给右侧操作留位置。
	var tag_max_w := maxf(0.0, return_x - top_gap - side_margin - (172.0 if _phone else 136.0))
	# 给总览保留原位，手机留影键从标题一侧取空间。自动快门净框期间没有第二个入口。
	_vis(_capture_btn, _can_capture and tag_max_w >= ret_w)
	if _capture_btn.visible:
		var shutter := Rect2(Vector2(side_margin + tag_max_w - ret_w, top_margin), Vector2(ret_w, top_btn_h))
		_place(_capture_btn, shutter)
		_btn_font_sz(_capture_btn, top_fs)
		_btn_box(_capture_btn, _sb_top, _sb_top_hover, _sb_top_press)
		_btn_color(_capture_btn, PINE)
		areas["capture"] = shutter
		tag_max_w = maxf(0.0, tag_max_w - ret_w - top_gap)
	var tag_star_r := maxf(3.2, minf(7.0, top_btn_h * 0.2))
	var tag_lpad := maxf(6.0, 12.0 * u)
	var tag_rpad := maxf(6.0, 12.0 * u)
	var star_gap := maxf(4.0, 8.0 * u)
	var pip_step := maxf(9.0, 14.0 * u)
	var pip_r := maxf(2.0, minf(4.2, top_btn_h * 0.11))
	var pips_span := 4.0 * pip_step + 2.0 * pip_r
	var pip_gap := maxf(6.0, 12.0 * u)
	var chap_fs := top_fs
	var ch_text_w := _measure(_bold, chapter_text, chap_fs)
	var fixed_w := tag_lpad + tag_star_r * 2.0 + star_gap + pip_gap + pips_span + tag_rpad
	while chap_fs > 10 and fixed_w + ch_text_w > tag_max_w:
		chap_fs -= 1
		ch_text_w = _measure(_bold, chapter_text, chap_fs)
	var tag_w := minf(tag_max_w, fixed_w + ch_text_w)
	if tag_w >= 24.0 and tag_max_w >= 24.0:
		_chapter_bg_rect = Rect2(Vector2(side_margin, top_margin), Vector2(tag_w, top_btn_h))
		_tag_star_pos = Vector2(side_margin + tag_lpad + tag_star_r, top_margin + top_btn_h * 0.5)
		_tag_star_r = tag_star_r
		_pip_r = pip_r
		var pip_first_x := side_margin + tag_w - tag_rpad - pips_span + pip_r
		_pip_pos.clear()
		for i in 5:
			_pip_pos.append(Vector2(pip_first_x + float(i) * pip_step, top_margin + top_btn_h * 0.5))
		var label_x := side_margin + tag_lpad + tag_star_r * 2.0 + star_gap
		var label_w := maxf(4.0, (pip_first_x - pip_r - pip_gap) - label_x)
		_place(_chapter_label, Rect2(Vector2(label_x, top_margin), Vector2(label_w, top_btn_h)))
		_vis(_chapter_label, true)
		_set_text(_chapter_label, chapter_text)
		_set_font_sz(_chapter_label, chap_fs)
		_set_font_col(_chapter_label, PINE)
	else:
		_chapter_bg_rect = Rect2()
		_pip_pos.clear()
		_vis(_chapter_label, false)

	# ---------- 底部 17%：手帐纸签 + 小巧选择签 ----------
	var zone_top := h * 0.83 - _safe.z
	_zone_top = zone_top
	var bottom_margin := clampf(h * 0.012, 3.0, 10.0) + _safe.z
	var zone_bottom := h - bottom_margin
	var budget := maxf(10.0, zone_bottom - zone_top)
	var n_c := mini(_cids.size(), MAX_CHOICES)
	var has_c := n_c > 0

	var line_fs := clampi(roundi(22.0 * u), 13, 26)
	var spk_fs := clampi(roundi(15.0 * u), 11, 18)
	_has_speaker = _speaker != ""
	var spk_pad := maxf(7.0, 11.0 * u)
	var spk_gap := (maxf(6.0, 12.0 * u) if _has_speaker else 0.0)
	var spk_text_w := _measure(_bold, _speaker, spk_fs) if _has_speaker else 0.0
	var badge_w := (spk_text_w + 2.0 * spk_pad) if _has_speaker else 0.0
	var bmin := spk_fs * 1.45
	var bmax := maxf(bmin, 31.0 * maxf(u, 0.6))

	# 正文纸签只随画布与文字尺寸计算，与选项数量无关；选择签固定在纸签上方，不推挤纸签。
	var slip_h := minf(clampf(56.0 * u, 28.0, 60.0), maxf(12.0, budget * 0.58))
	var slip_y := zone_bottom - slip_h
	var ch_h := 0.0
	var ch_y := 0.0
	if has_c:
		var row_room := maxf(0.0, slip_y - zone_top)
		var gap := minf(clampf(row_room * 0.13, 2.5, 8.0), maxf(0.0, row_room - 1.0))
		var ch_avail := maxf(1.0, row_room - gap)
		var ch_ideal := (62.0 if _phone else 46.0) * clampf(u, 0.88, 1.25)
		ch_h = minf(ch_ideal, ch_avail)
		ch_y = maxf(zone_top, slip_y - gap - ch_h)
	bmax = maxf(bmin, minf(bmax, maxf(bmin, slip_h - 4.0)))
	var badge_h := minf(clampf(28.0 * u, bmin, bmax), maxf(8.0, slip_h - 2.0))

	# 右侧留白/状态牌宽度。
	var right_w := 0.0
	var status_w := 0.0
	var status_pad_r := maxf(8.0, 14.0 * u)
	if _paused:
		status_w = _measure(_bold, "已暂停", spk_fs) + 2.0 * spk_pad
		right_w = status_w + status_pad_r + maxf(8.0, 12.0 * u)
	else:
		right_w = maxf(26.0, 44.0 * u)

	var sprig_zone_w := slip_h * 0.84
	var inner_tail := maxf(6.0, 10.0 * u)
	var line_w := _measure(_regular, _line, line_fs)
	var max_slip_w := minf(w - 2.0 * side_margin, minf(920.0, maxf(300.0, w * 0.84)))
	max_slip_w = maxf(40.0, max_slip_w)
	var need_w := sprig_zone_w + (badge_w + spk_gap if _has_speaker else 0.0) + line_w + right_w + inner_tail
	while line_fs > 12 and need_w > max_slip_w:
		line_fs -= 1
		line_w = _measure(_regular, _line, line_fs)
		need_w = sprig_zone_w + (badge_w + spk_gap if _has_speaker else 0.0) + line_w + right_w + inner_tail
	var slip_w := minf(max_slip_w, maxf(need_w, minf(max_slip_w, 300.0 * u)))
	slip_w = minf(slip_w, maxf(20.0, w - 2.0 * side_margin))
	var slip_x := maxf(0.0, (w - slip_w) * 0.5)
	_slip_rect = Rect2(Vector2(slip_x, slip_y), Vector2(slip_w, slip_h))
	_radius(_sb_slip, roundi(clampf(slip_h * 0.17, 5.0, 11.0)))

	var span_l := slip_x + sprig_zone_w
	var span_r := maxf(span_l + 4.0, slip_x + slip_w - right_w)
	var span_w := maxf(4.0, span_r - span_l)
	var group_w := (badge_w + spk_gap if _has_speaker else 0.0) + line_w
	var gx := span_l + maxf(0.0, (span_w - group_w) * 0.5)
	var cy := slip_y + slip_h * 0.5

	if _has_speaker:
		_speaker_bg_rect = Rect2(Vector2(gx, cy - badge_h * 0.5), Vector2(badge_w, badge_h))
		_place(_speaker_label, _speaker_bg_rect)
		_vis(_speaker_label, true)
		_set_text(_speaker_label, _speaker)
		_set_font_sz(_speaker_label, spk_fs)
		_set_font_col(_speaker_label, CREAM)
		gx += badge_w + spk_gap
	else:
		_speaker_bg_rect = Rect2()
		_vis(_speaker_label, false)

	var line_avail := maxf(4.0, span_r - gx - maxf(2.0, 4.0 * u))
	var line_lw := minf(line_avail, line_w + maxf(4.0, 6.0 * u))
	var line_lh := minf(maxf(8.0, slip_h - 2.0), line_fs * 1.5)
	_place(_line_label, Rect2(Vector2(gx, cy - line_lh * 0.5), Vector2(line_lw, line_lh)))
	_vis(_line_label, not _line.is_empty())
	_set_text(_line_label, _line)
	_set_font_sz(_line_label, line_fs)
	_set_font_col(_line_label, INK if _has_speaker else NARRATION_INK)

	if _paused:
		var st_h := minf(badge_h, maxf(8.0, slip_h - 4.0))
		var st_w := minf(status_w, maxf(8.0, slip_x + slip_w - (gx + line_w + 6.0) - status_pad_r))
		var st_x := maxf(gx + line_w + 4.0, slip_x + slip_w - status_pad_r - st_w)
		_status_bg_rect = Rect2(Vector2(st_x, cy - st_h * 0.5), Vector2(st_w, st_h))
		_place(_status_label, _status_bg_rect)
		_vis(_status_label, _status_bg_rect.size.x > 4.0)
		_set_text(_status_label, "已暂停")
		_set_font_sz(_status_label, spk_fs)
		_set_font_col(_status_label, CREAM)
		_slip_star_r = 0.0
	else:
		_status_bg_rect = Rect2()
		_vis(_status_label, false)
		_slip_star_pos = Vector2(slip_x + slip_w - right_w * 0.52, cy)
		_slip_star_r = clampf(slip_h * 0.13, 3.5, 8.0)

	# 纸签底部进度细线（seq 为顺序播放进度，非 seq 仅作淡色书签线）。
	_thread_bottom_inset = maxf(3.5, slip_h * 0.1)
	var thread_h := maxf(1.6, minf(3.2, slip_h * 0.05))
	var thread_pad_x := maxf(12.0, slip_h * 0.38)
	var track_w := maxf(4.0, slip_w - 2.0 * thread_pad_x)
	_thread_rect = Rect2(Vector2(slip_x + thread_pad_x, slip_y + slip_h - _thread_bottom_inset), Vector2(track_w, thread_h))
	_thread_track_w = track_w
	_radius(_sb_thread_bg, roundi(thread_h * 0.5))
	_radius(_sb_thread_fill, roundi(thread_h * 0.5))

	# 顶部和纸胶带与纸纹仅随纸签尺寸变化重算。
	_draw_tape = slip_h >= 42.0
	if _draw_tape:
		var tw := minf(64.0 * u, slip_w * 0.2)
		var th := minf(12.0 * u, 13.0)
		var tx := slip_x + slip_w * 0.5 - tw * 0.5 + minf(22.0 * u, slip_w * 0.08)
		var ty := maxf(zone_top + 1.0, slip_y - th * 0.28)
		_tape_pts.clear()
		# 手撕和纸胶带：上下微起伏、左右细锯齿的闭合多边形。
		_tape_pts.append(Vector2(tx + 1.2, ty))
		_tape_pts.append(Vector2(tx + tw * 0.5, ty + 0.5))
		_tape_pts.append(Vector2(tx + tw - 1.2, ty))
		_tape_pts.append(Vector2(tx + tw - 1.8, ty + th * 0.25))
		_tape_pts.append(Vector2(tx + tw - 0.4, ty + th * 0.5))
		_tape_pts.append(Vector2(tx + tw - 1.8, ty + th * 0.75))
		_tape_pts.append(Vector2(tx + tw - 1.2, ty + th))
		_tape_pts.append(Vector2(tx + tw * 0.5, ty + th - 0.5))
		_tape_pts.append(Vector2(tx + 1.2, ty + th))
		_tape_pts.append(Vector2(tx + 1.8, ty + th * 0.75))
		_tape_pts.append(Vector2(tx + 0.4, ty + th * 0.5))
		_tape_pts.append(Vector2(tx + 1.8, ty + th * 0.25))

	if _slip_rect != _grain_rect:
		_grain_rect = _slip_rect
		_grain_segs.clear()
		var seed_v := int(absf(slip_w * 13.0 + slip_h * 7.0 + slip_x * 0.37)) + 17
		for i in 26:
			seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
			var gx_r := float(seed_v % 1000) / 1000.0
			seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
			var gy_r := float(seed_v % 1000) / 1000.0
			var px := slip_x + 10.0 + gx_r * maxf(0.0, slip_w - 26.0)
			var py := slip_y + 7.0 + gy_r * maxf(0.0, slip_h - 18.0)
			_grain_segs.append(Vector2(px, py))
			_grain_segs.append(Vector2(px + 3.0 + float(i % 5), py - 0.8 + float(i % 3) * 0.8))

	# 选择小按钮：固定在纸签上方（手帐索引签），出现/消失时正文纸签不动。
	var ch_fs := clampi(roundi((19.0 if _phone else 18.0) * u), 12, 23)
	var max_row_w := minf(w - 2.0 * side_margin, minf(920.0, maxf(300.0, w * 0.86)))
	max_row_w = maxf(30.0, max_row_w)
	var ch_gap_x := clampf(w * 0.016, 10.0, 24.0)
	var pad_c := maxf(11.0, (24.0 if _phone else 20.0) * u)
	var min_btn_w := maxf(58.0, (132.0 if _phone else 110.0) * u)

	var cw: Array[float] = []
	var text_ws: Array[float] = []
	for i in MAX_CHOICES:
		text_ws.append(0.0)
		cw.append(0.0)

	if n_c > 0:
		var min_w_now := min_btn_w
		var tot := 0.0
		for pass_i in 30:
			tot = float(n_c - 1) * ch_gap_x
			for i in n_c:
				text_ws[i] = _measure(_bold, _ctexts[i], ch_fs)
				cw[i] = maxf(text_ws[i] + 2.0 * pad_c + 4.0, min_w_now)
				tot += cw[i]
			if tot <= max_row_w or pass_i == 29:
				break
			if ch_fs > 11:
				ch_fs -= 1
			elif min_w_now > 36.0:
				min_w_now = maxf(36.0, min_w_now * 0.88)
			pad_c = maxf(6.0, pad_c * 0.94)
		if tot > max_row_w and tot > 0.0:
			var ratio := maxf(float(n_c) * 4.0, max_row_w) / tot
			ch_gap_x *= ratio
			for i in n_c:
				cw[i] *= ratio

	_radius(_sb_choice, roundi(ch_h * 0.44))
	_radius(_sb_choice_hover, roundi(ch_h * 0.44))
	_radius(_sb_choice_press, roundi(ch_h * 0.44))
	_pad_h(_sb_choice, minf(pad_c, 14.0))
	_pad_h(_sb_choice_hover, minf(pad_c, 14.0))
	_pad_h(_sb_choice_press, minf(pad_c, 14.0))

	var row_w := float(n_c - 1) * ch_gap_x if n_c > 0 else 0.0
	for i in n_c:
		row_w += cw[i]
	var x_cursor := maxf(0.0, (w - row_w) * 0.5)
	for i in MAX_CHOICES:
		var b: Button = _choice_btns[i]
		if i < n_c:
			var cr := Rect2(Vector2(x_cursor, ch_y), Vector2(cw[i], ch_h))
			_place(b, cr)
			_vis(b, true)
			_set_text(b, _ctexts[i])
			_btn_font_sz(b, ch_fs)
			_btn_box(b, _sb_choice, _sb_choice_hover, _sb_choice_press)
			_btn_color(b, INK)
			b.disabled = _paused
			b.self_modulate = Color(1, 1, 1, 0.55) if _paused else Color.WHITE
			var cid := _cids[i]
			if not areas.has(cid):
				areas[cid] = cr
			x_cursor += cw[i] + ch_gap_x
		else:
			_vis(b, false)
	_radius(_sb_speaker, roundi(maxf(0.0, _speaker_bg_rect.size.y * 0.3)))
	_radius(_sb_status, roundi(maxf(0.0, _status_bg_rect.size.y * 0.32)))
	_recompute_anchor_stars(u, w, h)


func _recompute_anchor_stars(u: float, w: float, h: float) -> void:
	_anchor_base.clear()
	_stars.clear()
	_anchor_r = clampf(10.5 * u, 6.5, 13.5)
	if _anchors_map.is_empty():
		return
	var r := _anchor_r
	var safe_min_y := _top_limit + r + 6.0
	var safe_max_y := _zone_top - r - 6.0
	if safe_max_y < safe_min_y:
		safe_min_y = r + 4.0
		safe_max_y = maxf(safe_min_y, h - r - 4.0)
	# 边缘也要留出一指宽。金星的光晕与轻微摆动不能伸到安全区外。
	var min_x := maxf(r + 8.0, _safe.x + maxf(32., r * 2.2)) if _phone else r + 8.0
	var max_x := maxf(min_x, w - min_x)
	var s_off := clampf(u, 0.65, 1.4)
	var offsets := [
		Vector2(14, -26), Vector2(-22, -26), Vector2(26, -8),
		Vector2(-30, -8), Vector2(12, 24), Vector2(-22, 24),
		Vector2(36, -32), Vector2(-38, -32)
	]
	for k in _anchors_map.keys():
		var ap: Vector2 = _anchors_map[k]
		if not is_finite(ap.x) or not is_finite(ap.y):
			continue
		var chosen := Vector2.ZERO
		var found := false
		for off_v in offsets:
			var cand := ap + (off_v as Vector2) * s_off
			cand.x = clampf(cand.x, min_x, max_x)
			cand.y = clampf(cand.y, safe_min_y, safe_max_y)
			if not _star_far_enough(cand, r):
				continue
			chosen = cand
			found = true
			break
		if not found:
			# 锚点密集或贴边时围绕锚点按小环带错开，仍停在安全舞台且尽量贴近锚点。
			chosen = Vector2(clampf(ap.x, min_x, max_x), clampf(ap.y, safe_min_y, safe_max_y))
			for ring in 3:
				for step_i in 12:
					var ang := float(step_i) * TAU / 12.0
					var cand := ap + Vector2(cos(ang), sin(ang)) * r * (3.0 + float(ring) * 1.5)
					cand.x = clampf(cand.x, min_x, max_x)
					cand.y = clampf(cand.y, safe_min_y, safe_max_y)
					if _star_far_enough(cand, r):
						chosen = cand
						break
				if _star_far_enough(chosen, r):
					break
		_anchor_base.append(chosen)
		_stars[k] = chosen


func star_at(key: String) -> Vector2:
	if not _root.visible or _paused:return Vector2.INF
	return _stars.get(key, Vector2.INF)


func _star_far_enough(p: Vector2, r: float) -> bool:
	for q in _anchor_base:
		if p.distance_squared_to(q) < (r * 3.2) * (r * 3.2):
			return false
	return true


func _draw_art(c: Control) -> void:
	if not _built:
		return
	# 1. 左上章节纸签与小星进度。
	if _chapter_bg_rect.size.x > 0.0:
		c.draw_style_box(_sb_tag, _chapter_bg_rect)
		_draw_star(c, _tag_star_pos, _tag_star_r, -0.12, STAR_FILL, STAR_EDGE, maxf(0.9, _tag_star_r * 0.2))
		for i in _pip_pos.size():
			var on := i < _num
			var col := STAR_FILL if on else Color("ead8b8")
			var edge := STAR_EDGE if on else Color("c2a67c")
			var rr := _pip_r * (1.16 if i == _num - 1 else 1.0)
			_draw_star(c, _pip_pos[i], rr, -0.08, col, edge, maxf(0.7, _pip_r * 0.28))

	# 2. 底部手帐纸签：纸底、纸纹、虚线缝线、和纸胶带、松枝、小金星与进度线。
	# 动作和钟声单独占一拍，选项仍留在原处，不画空纸条。
	if (_paused or not _line.is_empty()) and _slip_rect.size.x > 0.0 and _slip_rect.size.y > 0.0:
		c.draw_style_box(_sb_slip, _slip_rect)
		if _grain_segs.size() >= 2:
			for i in range(0, _grain_segs.size() - 1, 2):
				c.draw_line(_grain_segs[i], _grain_segs[i + 1], Color(0.5, 0.32, 0.16, 0.06), 1.0, false)

		var inset_x := maxf(5.0, _slip_rect.size.y * 0.14)
		var inset_top := inset_x
		var stitch_bottom_inset := maxf(_thread_bottom_inset + 4.0, inset_x * 1.4)
		var sr := _slip_rect
		var sc := Color("c8a26b59")
		var lw := maxf(0.8, minf(1.2, sr.size.y * 0.02))
		var dash := maxf(2.2, sr.size.y * 0.065)
		c.draw_dashed_line(Vector2(sr.position.x + inset_x, sr.position.y + inset_top), Vector2(sr.end.x - inset_x, sr.position.y + inset_top), sc, lw, dash, true, true)
		c.draw_dashed_line(Vector2(sr.position.x + inset_x, sr.position.y + inset_top), Vector2(sr.position.x + inset_x, sr.end.y - stitch_bottom_inset), sc, lw, dash, true, true)
		c.draw_dashed_line(Vector2(sr.end.x - inset_x, sr.position.y + inset_top), Vector2(sr.end.x - inset_x, sr.end.y - stitch_bottom_inset), sc, lw, dash, true, true)

		if _draw_tape and _tape_pts.size() >= 3:
			c.draw_colored_polygon(_tape_pts, Color("f2c46d66"))

		_draw_pine(c, Vector2(sr.position.x + _slip_rect.size.y * 0.76, sr.end.y - sr.size.y * 0.22), minf(1.0, sr.size.y / 58.0))

		if _has_speaker and _speaker_bg_rect.size.x > 0.0:
			c.draw_style_box(_sb_speaker, _speaker_bg_rect)
		if _paused and _status_bg_rect.size.x > 0.0:
			c.draw_style_box(_sb_status, _status_bg_rect)
		elif not _paused and _slip_star_r > 0.0:
			_draw_star(c, _slip_star_pos, _slip_star_r, 0.1, HONEY, STAR_EDGE, maxf(0.9, _slip_star_r * 0.2))

		if _thread_rect.size.x > 0.0 and _thread_rect.size.y > 0.0:
			c.draw_style_box(_sb_thread_bg, _thread_rect)
			if _seq:
				var fw := clampf(_thread_rect.size.x * _remaining, 0.0, _thread_rect.size.x)
				if fw > 0.5:
					c.draw_style_box(_sb_thread_fill, Rect2(_thread_rect.position, Vector2(fw, _thread_rect.size.y)))
				if _slip_rect.size.y >= 36.0:
					var tip_x := _thread_rect.position.x + fw
					var tr := maxf(3.4, _slip_rect.size.y * 0.078)
					_draw_star(c, Vector2(tip_x, _thread_rect.position.y + _thread_rect.size.y * 0.5), tr, 0.0, STAR_FILL, STAR_EDGE, 1.0)

	# 3. 可点物体附近的小金星（无文字标签，避开顶部与底部 UI 带）。
	var animating := not _reduced and not _paused
	for i in _anchor_base.size():
		var base := _anchor_base[i]
		var bob := Vector2.ZERO
		var sway := -0.1
		var twk := 1.0
		var halo_a := 0.2
		if animating:
			var fi := float(i)
			bob = Vector2(sin(_anim_t * 1.9 + fi * 1.7) * 1.4, sin(_anim_t * 3.2 + fi * 2.3) * 2.4)
			sway += sin(_anim_t * 2.4 + fi) * 0.1
			twk = 1.0 + sin(_anim_t * 4.1 + fi * 1.9) * 0.05
			halo_a = 0.2 + (sin(_anim_t * 3.4 + fi * 1.3) + 1.0) * 0.05
		var p := base + bob
		var r := _anchor_r * twk
		c.draw_circle(p, r * 1.85, Color(1.0, 0.85, 0.4, halo_a), true, -1.0, true)
		_draw_star(c, p, r, sway, STAR_FILL, STAR_EDGE, maxf(1.0, _anchor_r * 0.16))
		c.draw_circle(p + Vector2(r * 1.25, -r * 1.05), maxf(1.2, r * 0.16), Color("ffe28a"), true, -1.0, true)


func _draw_pine(c: Control, origin: Vector2, s: float) -> void:
	if s <= 0.05:
		return
	c.draw_set_transform(origin, -0.08, Vector2(s, s))
	c.draw_polyline(_pine_stem, Color("7d543b"), 2.2, true)
	c.draw_multiline(_pine_needles_a, PINE_DARK, 1.8, true)
	c.draw_multiline(_pine_needles_b, PINE_LIGHT, 1.5, true)
	for bp in _pine_berries:
		var cp := Vector2(bp.x, bp.y)
		c.draw_circle(cp, bp.z, BERRY, true, -1.0, true)
		c.draw_circle(cp + Vector2(-bp.z * 0.3, -bp.z * 0.3), bp.z * 0.28, Color("ffe0cf"), true, -1.0, true)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_star(c: Control, center: Vector2, r: float, rot: float, fill: Color, edge: Color, lw: float) -> void:
	if r <= 0.1:
		return
	for i in 10:
		var ang := rot + float(i) * PI / 5.0 - PI * 0.5
		var rad := r if i % 2 == 0 else r * float(INNER_RATIOS[i / 2])
		var p := center + Vector2(cos(ang), sin(ang)) * rad
		_poly10[i] = p
		_line11[i] = p
	_line11[10] = _poly10[0]
	c.draw_colored_polygon(_poly10, fill)
	c.draw_polyline(_line11, edge, lw, true)
