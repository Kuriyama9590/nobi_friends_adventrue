extends Control
## 前院雪人互动纸签（纯视觉与排版：不连接任何信号，不处理输入，不抢焦点，不碰数据/存档/判定）。
## 由主会话挂到已有的 ui(CanvasLayer) 最上层，自行 show()/hide() 并绑定各按钮 pressed。
## 坐标与 ui.offset：本控件 position 恒为 Vector2.ZERO、size 取视口尺寸；
## 子控件位置放在 get_global_rect() 与屏幕坐标（+ layer offset）都安全且不碰菜单/镜头键的交集区域。

var primary: Button
var secondary: Button
var extra: Button
var leave: Button
var scarf: Button
var face: Button
var hat: Button

const MarkerFont = preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")

const PAPER := Color("fff6e2")
const PAPER_BACK := Color("eed3a8")
const PAPER_EDGE := Color("c79459")
const GINGER := Color("b9834b")
const STITCH := Color(0.66, 0.22, 0.20, 0.44)
const INK := Color("4a2b26")
const NARR_INK := Color("5c3a30")
const TITLE_INK := Color("7d2933")
const PINE := Color("21594e")
const PINE_HOVER := Color("2d6f5f")
const PINE_PRESS := Color("173f35")
const PINE_RIM := Color("e9c479")
const CREAM := Color("fff6df")
const SAND_BG := Color("fff8e8")
const SAND_HOVER := Color("fff0d4")
const SAND_PRESS := Color("eed3a8")
const GOLD := Color("f3c455")
const GOLD_DARK := Color("b87d22")
const BERRY := Color("b8323c")
const MENU_BLOCK := Rect2(Vector2(14.0, 12.0), Vector2(326.0, 86.0))

const PACK_AT := 0.70
const GOLD_AT := 0.82
const METER_CENTER := (GOLD_AT + 1.) * .5
const METER_HALF := (1. - GOLD_AT) * .5
signal input_lost

class DrawLayer extends Control:
	var host = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE

	func _draw() -> void:
		if host != null and is_instance_valid(host):
			host._draw_overlay(self)

var _built := false
var _ui = null
var _regular: Font = null
var _bold: Font = null
var _title_font: Font = MarkerFont
var _phone := false

var _title_lbl: Label
var _hint_lbl: Label
var _wish_lbl: Label
var _overlay: DrawLayer

var _sb_card: StyleBoxFlat
var _sb_wish: StyleBoxFlat
var _sb_empty: StyleBoxEmpty
var _btn_sbs: Dictionary = {} # Button -> [normal, hover, pressed]
var _btn_kinds: Dictionary = {} # Button -> String ("pine"/"sand")

var _title := ""
var _hint := ""
var _wish := ""
var _meter := -1.0
var _good := 0
var _color := Color("c9453e")
var _guide := Vector2.INF
var _guide_r := 0.
var _destination := Vector2.INF
var _held: Button

var _show_card := false
var _card_rect := Rect2()
var _wish_rect := Rect2()
var _meter_rect := Rect2()
var _meter_inner := Rect2()
var _grain_segs := PackedVector2Array()
var _snow_bumps: Array[Vector3] = []
var _title_fs := 21
var _hint_fs := 16

var _layout_sig := ""
var _last_vs := Vector2.ZERO
var _last_off := Vector2.INF


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	_ensure_built()
	_relayout(true)
	_redraw_all()


func _notification(what: int) -> void:
	if not _built:
		return
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		input_lost.emit()
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_VISIBILITY_CHANGED:
		if is_inside_tree():
			_relayout(true)
			_redraw_all()


func _process(_delta: float) -> void:
	if not _built or not is_visible_in_tree():
		return
	var vs := _viewport_size()
	var off := _layer_offset()
	if vs != _last_vs or off != _last_off:
		_relayout(true)
		_redraw_all()


func setup(ui) -> void:
	_ui = ui
	var src = ui
	if src != null and not ("regular" in src) and ("ui" in src) and src.ui != null:
		src = src.ui
	if src != null:
		if ("regular" in src) and src.regular != null:
			_regular = src.regular
		if ("bold" in src) and src.bold != null:
			_bold = src.bold
		if "phone" in src:
			_phone = bool(src.phone)
	if _regular == null:
		_regular = _make_sys_font(false)
	if _bold == null:
		_bold = _make_sys_font(true)
	_ensure_built()
	_apply_fonts()
	_relayout(true)
	_redraw_all()


func paint(d: Dictionary) -> void:
	_ensure_built()
	_title = str(d.get("title", ""))
	_hint = str(d.get("hint", ""))
	_wish = str(d.get("wish", ""))
	_meter = float(d.get("meter", -1.0))
	if not is_finite(_meter):
		_meter = -1.0
	_good = clampi(int(d.get("good", 0)), 0, 2)
	if d.has("color") and d["color"] is Color:
		_color = d["color"]
	_color.a = 1.0

	_set_btn_text(primary, str(d.get("primary", "")))
	_set_btn_text(secondary, str(d.get("secondary", "")))
	_set_btn_text(extra, str(d.get("extra", "")))
	_set_btn_text(leave, str(d.get("leave", "")))
	_set_btn_text(scarf, str(d.get("scarf", "")))
	_set_btn_text(face, str(d.get("face", "")))
	_set_btn_text(hat, str(d.get("hat", "")))
	_set_lbl_text(_title_lbl, _title)
	_set_lbl_text(_hint_lbl, _hint)
	_set_lbl_text(_wish_lbl, _wish)

	primary.visible = primary.text != ""
	secondary.visible = secondary.text != ""
	_set_pack_ready()
	extra.visible = extra.text != ""
	leave.visible = leave.text != ""
	scarf.visible = scarf.text != ""
	face.visible = face.text != ""
	hat.visible = hat.text != ""
	_title_lbl.visible = _title != ""
	_hint_lbl.visible = _hint != ""
	_wish_lbl.visible = _wish != ""

	var sig := _make_layout_sig()
	if sig != _layout_sig or _viewport_size() != _last_vs or _layer_offset() != _last_off:
		_layout_sig = sig
		_relayout(true)
		queue_redraw()
	# 进度值、好球数、围巾色变化只重绘动态图层，绝不重建控件或改动点击区域。
	if _overlay != null:
		_overlay.queue_redraw()


func update_meter(value: float) -> void:
	if _meter >= 0.0 and _meter != value:
		_meter = value
		_set_pack_ready()
		_overlay.queue_redraw()


func _set_pack_ready() -> void:
	var locked := _meter >= 0. and _meter < PACK_AT
	if secondary.disabled != locked:
		secondary.disabled = locked
		secondary.self_modulate = Color(1., 1., 1., .48) if locked else Color.WHITE


func button_at(screen: Vector2) -> Button:
	for b: Button in [primary, secondary, extra, scarf, face, hat, leave]:
		if not b.visible or b.disabled:
			continue
		var local := b.get_global_transform_with_canvas().affine_inverse() * screen
		if Rect2(Vector2.ZERO, b.size).has_point(local):
			return b
	return null


func held(button: Button) -> void:
	if _held == button:
		return
	if _held != null:
		_held.self_modulate = Color.WHITE
	_held = button
	if button != null:
		button.self_modulate = Color("f3d89e")


## 提示环和落点随真实雪球投影移动，不改变按钮热区。
func guide(screen: Vector2 = Vector2.INF, radius: float = 0., goal: Vector2 = Vector2.INF) -> void:
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var mark := inverse * screen if screen.is_finite() else Vector2.INF
	var target := inverse * goal if goal.is_finite() else Vector2.INF
	if _guide == mark and _guide_r == radius and _destination == target:
		return
	_guide = mark
	_guide_r = radius
	_destination = target
	_overlay.queue_redraw()


func _make_layout_sig() -> String:
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		_viewport_size(), _layer_offset(), _phone, _title, _hint, _wish,
		primary.text, secondary.text, extra.text, leave.text,
		scarf.text, face.text, hat.text, str(_meter >= 0.0)
	]


func _make_sys_font(bold: bool) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"])
	f.fallbacks = [preload("res://snow_street/diary/ChillRoundF.res"), MarkerFont]
	if bold:
		f.font_weight = 700
	return f


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	if _regular == null:
		_regular = _make_sys_font(false)
	if _bold == null:
		_bold = _make_sys_font(true)
	if _title_font == null:
		_title_font = _bold

	_sb_empty = StyleBoxEmpty.new()
	_sb_card = _box(PAPER, PAPER_EDGE, 1, 18, 8, Vector2(0, 4), Color(0.20, 0.11, 0.05, 0.22))
	_sb_card.border_width_bottom = 3
	_sb_card.border_color = GINGER
	_sb_wish = _box(Color("fff4da"), Color("c89458"), 1, 10, 4, Vector2(0, 2), Color(0.20, 0.11, 0.05, 0.18))
	_sb_wish.border_width_bottom = 3
	_sb_wish.border_color = GINGER

	_title_lbl = _new_label(_title_font, _title_fs, TITLE_INK, HORIZONTAL_ALIGNMENT_CENTER)
	_hint_lbl = _new_label(_regular, _hint_fs, INK, HORIZONTAL_ALIGNMENT_CENTER)
	_wish_lbl = _new_label(_title_font, 16, INK, HORIZONTAL_ALIGNMENT_LEFT)

	primary = _new_button()
	secondary = _new_button()
	extra = _new_button()
	leave = _new_button()
	scarf = _new_button()
	face = _new_button()
	hat = _new_button()

	_overlay = DrawLayer.new()
	_overlay.host = self
	add_child(_overlay)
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
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_override("font", fnt)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	add_child(l)
	return l


func _new_button() -> Button:
	var b := Button.new()
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.custom_minimum_size = Vector2.ZERO
	b.add_theme_stylebox_override("focus", _sb_empty)
	var n_sb := StyleBoxFlat.new()
	var h_sb := StyleBoxFlat.new()
	var p_sb := StyleBoxFlat.new()
	for s in [n_sb, h_sb, p_sb]:
		s.anti_aliasing = true
		s.shadow_size = 2
		s.shadow_offset = Vector2(0, 1)
		s.shadow_color = Color(0.22, 0.12, 0.05, 0.18)
	b.add_theme_stylebox_override("normal", n_sb)
	b.add_theme_stylebox_override("hover", h_sb)
	b.add_theme_stylebox_override("pressed", p_sb)
	b.add_theme_stylebox_override("disabled", n_sb)
	_btn_sbs[b] = [n_sb, h_sb, p_sb]
	_btn_kinds[b] = "sand"
	add_child(b)
	return b


func _apply_fonts() -> void:
	if _title_lbl == null:
		return
	_title_lbl.add_theme_font_override("font", _title_font)
	_hint_lbl.add_theme_font_override("font", _regular)
	_wish_lbl.add_theme_font_override("font", _title_font)
	for b in [primary, secondary, extra, leave, scarf, face, hat]:
		var f: Font = _regular if b == leave else _bold
		b.add_theme_font_override("font", f)
		for col_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
			b.add_theme_color_override(col_name, CREAM if _btn_kinds.get(b, "sand") == "pine" else INK)


static func _place(c: Control, r: Rect2) -> void:
	if c.position != r.position:
		c.position = r.position
	if c.size != r.size:
		c.size = r.size


static func _set_btn_text(b: Button, t: String) -> void:
	if b.text != t:
		b.text = t


static func _set_lbl_text(l: Label, t: String) -> void:
	if l.text != t:
		l.text = t


func _set_font_sz(c: Control, sz: int) -> void:
	if c.get_theme_font_size("font_size") != sz:
		c.add_theme_font_size_override("font_size", sz)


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


func _style_btn(b: Button, kind: String, fs: int, pad_l: float, pad_r: float, bh: float) -> void:
	var pair: Array = _btn_sbs.get(b, [])
	if pair.size() < 3:
		return
	var n_sb: StyleBoxFlat = pair[0]
	var h_sb: StyleBoxFlat = pair[1]
	var p_sb: StyleBoxFlat = pair[2]
	var radius := 9
	if kind == "pine":
		radius = 10
		n_sb.bg_color = PINE
		h_sb.bg_color = PINE_HOVER
		p_sb.bg_color = PINE_PRESS
		for s in [n_sb, h_sb]:
			s.border_color = PINE_RIM
			s.border_width_top = 1
			s.border_width_left = 1
			s.border_width_right = 1
			s.border_width_bottom = 3
		p_sb.border_color = Color("c9974c")
		p_sb.border_width_top = 2
		p_sb.border_width_left = 1
		p_sb.border_width_right = 1
		p_sb.border_width_bottom = 2
	elif kind == "leave":
		n_sb.bg_color = Color("fbf0da")
		h_sb.bg_color = Color("fff4dc")
		p_sb.bg_color = Color("efd6ad")
		for s in [n_sb, h_sb, p_sb]:
			s.border_color = Color("b9834f")
			s.border_width_top = 1
			s.border_width_left = 1
			s.border_width_right = 1
			s.border_width_bottom = 2
		radius = 9
	else:
		n_sb.bg_color = SAND_BG
		h_sb.bg_color = SAND_HOVER
		p_sb.bg_color = SAND_PRESS
		for s in [n_sb, h_sb]:
			s.border_color = Color("c89458")
			s.border_width_top = 1
			s.border_width_left = 1
			s.border_width_right = 1
			s.border_width_bottom = 3
		p_sb.border_color = Color("a86f36")
		p_sb.border_width_top = 2
		p_sb.border_width_left = 1
		p_sb.border_width_right = 1
		p_sb.border_width_bottom = 2

	for s in [n_sb, h_sb, p_sb]:
		s.set_corner_radius_all(radius)
		s.content_margin_left = pad_l
		s.content_margin_right = pad_r
		s.content_margin_top = 2.0
		s.content_margin_bottom = 2.0
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if pad_l >= 32.0 else HORIZONTAL_ALIGNMENT_CENTER
	var fcol: Color = CREAM if kind == "pine" else (Color("6b342c") if kind == "leave" else INK)
	for col_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(col_name, fcol)
	_btn_kinds[b] = kind
	_set_font_sz(b, fs)
	b.visible = b.text != "" and bh > 1.0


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
	if _ui != null and is_instance_valid(_ui) and ("offset" in _ui):
		var o = _ui.offset
		if o is Vector2:
			return o
	return Vector2.ZERO


func _add_rect_blockers(c: Control, out: Array) -> void:
	if c == null or not is_instance_valid(c) or c == self:
		return
	if not c.is_visible_in_tree():
		return
	var xf := get_global_transform().affine_inverse() * c.get_global_transform()
	out.append((xf * Rect2(Vector2.ZERO, c.size)).grow(6.0))


func _collect_blockers() -> Array:
	var vs := _viewport_size()
	var off := _layer_offset()
	var blocks: Array = [
		MENU_BLOCK.grow(4.0),
		Rect2(MENU_BLOCK.position - off, MENU_BLOCK.size).grow(4.0),
	]
	if _ui != null and is_instance_valid(_ui):
		for k in ["compact", "invite_button", "notice_label", "speaker", "prompt"]:
			if k in _ui and _ui.get(k) is Control:
				_add_rect_blockers(_ui.get(k), blocks)
		if "tray" in _ui and _ui.tray is Control and _ui.tray.visible:
			for ch in (_ui.tray as Control).get_children():
				if ch is Control and (ch as Control).visible:
					_add_rect_blockers(ch, blocks)
		if "bottom" in _ui and _ui.bottom is Control and _ui.bottom.visible:
			_add_rect_blockers(_ui.bottom, blocks)
		if "touch" in _ui and _ui.touch != null and "actions" in _ui.touch and _ui.touch.actions is Control:
			_add_rect_blockers(_ui.touch.actions, blocks)
	# 摄影/视角条常见占位（右上视角排，即使尚未实例化按钮也留出安全带）。
	blocks.append(Rect2(Vector2(bounds_x_right(vs, off) - 520.0, bounds_top(vs, off)), Vector2(520.0, 50.0)))
	return blocks


func bounds_top(vs: Vector2, off: Vector2) -> float:
	return maxf(0.0, -off.y)


func bounds_x_right(vs: Vector2, off: Vector2) -> float:
	return minf(vs.x, vs.x - off.x)


func _fits(r: Rect2, bounds: Rect2, blocks: Array) -> bool:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return true
	if not bounds.encloses(r):
		return false
	for b in blocks:
		if b is Rect2 and (b as Rect2).size.x > 0.0 and r.intersects(b):
			return false
	return true


func _swatch_row() -> Array[Button]:
	var out: Array[Button] = []
	if scarf.text != "":
		out.append(scarf)
	if face.text != "":
		out.append(face)
	if hat.text != "":
		out.append(hat)
	return out


func _action_buttons() -> Array[Button]:
	var out: Array[Button] = []
	var sw := _swatch_row()
	for b in sw:
		out.append(b)
	for b in [primary, secondary, extra]:
		if (b as Button).text != "":
			out.append(b)
	return out


func _btn_metrics(b: Button, base_fs: int) -> Array:
	var swatch := b in [scarf, face, hat]
	var ml := 36.0 if swatch else (22.0 if b == primary else 18.0)
	var mr := 14.0 if swatch else (22.0 if b == primary else 18.0)
	var min_w := 106.0 if swatch else (118.0 if b == primary else 96.0)
	var f: Font = _regular if b == leave else _bold
	var w := maxf(min_w, _measure(f, b.text, base_fs) + ml + mr + 4.0)
	return [w, ml, mr, min_w]


func _row_width(ws: Array, gaps: Array) -> float:
	var w := 0.0
	for i in ws.size():
		w += float(ws[i])
		if i < gaps.size():
			w += float(gaps[i])
	return w


func _make_gaps(rb: Array) -> Array:
	var gaps: Array = []
	for i in range(maxi(0, rb.size() - 1)):
		var a: Button = rb[i]
		var b: Button = rb[i + 1]
		var sw_a := a in [scarf, face, hat]
		var sw_b := b in [scarf, face, hat]
		gaps.append(10.0 if (sw_a and sw_b) else (18.0 if (sw_a or sw_b) else 12.0))
	return gaps


func _relayout(_force: bool) -> void:
	if not _built:
		return
	var vs := _viewport_size()
	var off := _layer_offset()
	_last_vs = vs
	_last_off = off
	if position != Vector2.ZERO:
		position = Vector2.ZERO
	if size != vs:
		size = vs
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_overlay.position = Vector2.ZERO
	_overlay.size = vs
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var b1 := Rect2(Vector2.ZERO, vs)
	var b2 := Rect2(-off, vs)
	var bounds := b1.intersection(b2)
	if bounds.size.x < 120.0 or bounds.size.y < 120.0:
		bounds = b1

	_apply_fonts()
	var blocks := _collect_blockers()
	for b in [primary, secondary, extra, scarf, face, hat, leave]:
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_STOP

	# 1) 右上小巧离开钮：优先贴安全右上沿，若与视角条/菜单/其它控件相交则向下避让。
	leave.visible = leave.text != ""
	leave.focus_mode = Control.FOCUS_NONE
	leave.mouse_filter = Control.MOUSE_FILTER_STOP
	if leave.visible:
		var lfs := 15
		var lbh := 34.0 if not _phone else 40.0
		while lfs > 12 and _measure(_regular, leave.text, lfs) > 190.0:
			lfs -= 1
		var lw := clampf(_measure(_regular, leave.text, lfs) + 32.0, 78.0, minf(240.0, bounds.size.x * 0.28))
		_style_btn(leave, "leave", lfs, 14.0, 14.0, lbh)
		var lr := Rect2(Vector2(bounds.end.x - lw - 18.0, bounds.position.y + 14.0), Vector2(lw, lbh))
		lr.position.x = clampf(lr.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - lw))
		for _i in 8:
			var hit := false
			for blk in blocks:
				var br: Rect2 = blk
				if lr.intersects(br):
					lr.position.y = br.end.y + 6.0
					hit = true
			if not hit:
				break
		lr.position.y = minf(lr.position.y, bounds.end.y - lbh - 120.0)
		lr.position.y = maxf(lr.position.y, bounds.position.y)
		_place(leave, lr)

	# 2) 上方小巧心愿签：避开菜单、离开钮、镜头条。
	_wish_rect = Rect2()
	_wish_lbl.visible = false
	if _wish != "":
		var wfs := 16
		var max_ww := minf(520.0, bounds.size.x * 0.56)
		while wfs > 12 and _measure(_title_font, _wish, wfs) > max_ww - 52.0:
			wfs -= 1
		var ww := clampf(_measure(_title_font, _wish, wfs) + 52.0, 120.0, max_ww)
		var wh := 36.0 if not _phone else 42.0
		_set_font_sz(_wish_lbl, wfs)
		var menu_right := bounds.position.x + MENU_BLOCK.end.x + 14.0
		var menu_bottom := bounds.position.y + MENU_BLOCK.end.y + 10.0
		var mid_x := clampf(bounds.get_center().x - ww * 0.5, bounds.position.x + 18.0, maxf(bounds.position.x + 18.0, bounds.end.x - ww - 18.0))
		var cands: Array[Vector2] = [
			Vector2(min(menu_right, maxf(bounds.position.x + 20.0, bounds.end.x - ww - 20.0)), bounds.position.y + 17.0),
			Vector2(bounds.position.x + 22.0, menu_bottom),
			Vector2(mid_x, bounds.position.y + 18.0),
			Vector2(bounds.position.x + 22.0, menu_bottom + 46.0),
			Vector2(mid_x, menu_bottom),
		]
		var chosen := Rect2(Vector2(bounds.position.x + 22.0, menu_bottom), Vector2(ww, wh))
		var all_blocks := blocks.duplicate()
		all_blocks.append(Rect2(leave.position, leave.size).grow(8.0) if leave.visible else Rect2())
		var found := false
		for cp in cands:
			var r := Rect2(Vector2(clampf(cp.x, bounds.position.x + 8.0, maxf(bounds.position.x + 8.0, bounds.end.x - ww - 8.0)), cp.y), Vector2(ww, wh))
			if _fits(r, bounds, all_blocks):
				chosen = r
				found = true
				break
		if not found:
			chosen.position.x = clampf(chosen.position.x, bounds.position.x + 8.0, maxf(bounds.position.x + 8.0, bounds.end.x - ww - 8.0))
			chosen.position.y = clampf(chosen.position.y, bounds.position.y + 8.0, maxf(bounds.position.y + 8.0, bounds.end.y - chosen.size.y - 8.0))
		_wish_rect = chosen
		_place(_wish_lbl, Rect2(chosen.position + Vector2(34.0, 0.0), Vector2(maxf(10.0, chosen.size.x - 46.0), chosen.size.y)))
		_wish_lbl.visible = true

	# 3) 底部中央圆角雪边纸签（含进度行与按钮行），总高严格限制在底部 24% 且 <=210 逻辑像素内。
	_card_rect = Rect2()
	_meter_rect = Rect2()
	_meter_inner = Rect2()
	_snow_bumps.clear()
	_grain_segs.clear()
	_show_card = false
	for b in [primary, secondary, extra, scarf, face, hat]:
		_style_btn(b, "pine" if b == primary else "sand", 16, 36.0 if b in [scarf, face, hat] else 18.0, 14.0, 0.0)
		b.visible = false

	var rb := _action_buttons()
	var has_meter := _meter >= 0.0
	var has_text := _title != "" or _hint != ""
	_show_card = has_text or rb.size() > 0 or has_meter
	if not _show_card:
		_redraw_all()
		return

	var pad_x := 28.0
	var card_max_w := maxf(280.0, minf(bounds.size.x - 40.0, 940.0))
	var bottom_margin := 16.0 if not _phone else 12.0
	var bottom_limit := bounds.end.y - bottom_margin
	var top_limit := maxf(maxf(bounds.position.y, vs.y * 0.76 - off.y), bottom_limit - 210.0)
	var avail_h := maxf(72.0, bottom_limit - top_limit)

	# 行高与字号（空间不足才按比例压缩；常规 1280x800 下完全不压缩，约 136px 高）。
	var title_h := 29.0 if _title != "" else 0.0
	var hint_h := 23.0 if _hint != "" else 0.0
	var th_gap := 3.0 if (_title != "" and _hint != "") else 0.0
	var act_h := (48.0 if not _phone else 54.0) if (rb.size() > 0 or has_meter) else 0.0
	var pad_t := 19.0
	var pad_b := 14.0
	var mid_gap := 10.0 if (title_h + hint_h > 0.0 and act_h > 0.0) else 0.0
	var k := 1.0
	var raw_h := pad_t + title_h + th_gap + hint_h + mid_gap + act_h + pad_b
	if raw_h > avail_h:
		k = clampf(avail_h / maxf(1.0, raw_h), 0.62, 1.0)
		title_h *= k
		hint_h *= k
		th_gap *= k
		act_h *= k
		pad_t *= k
		pad_b *= k
		mid_gap *= k
	var text_h := title_h + th_gap + hint_h
	var card_h := minf(avail_h, pad_t + text_h + mid_gap + act_h + pad_b)

	_title_fs = maxi(14, roundi(21.0 * k))
	_hint_fs = maxi(13, roundi(16.0 * k))
	while _title_fs > 13 and _measure(_title_font, _title, _title_fs) > card_max_w - 2.0 * pad_x:
		_title_fs -= 1
	while _hint_fs > 12 and _measure(_regular, _hint, _hint_fs) > card_max_w - 2.0 * pad_x:
		_hint_fs -= 1
	_set_font_sz(_title_lbl, _title_fs)
	_set_font_sz(_hint_lbl, _hint_fs)

	# 行动行按钮宽与字号自适应。
	var btn_base_fs := 17
	var gaps := _make_gaps(rb)
	var metrics: Array = []
	var nat_w := 0.0
	for _pass in 5:
		metrics.clear()
		nat_w = 0.0
		for i in rb.size():
			var b: Button = rb[i]
			var fs0 := (btn_base_fs + 1) if b == primary else btn_base_fs
			var m := _btn_metrics(b, fs0)
			m.append(fs0)
			metrics.append(m)
			nat_w += float(m[0])
		var gap_sum_pre := 0.0
		for gv in gaps:
			gap_sum_pre += float(gv)
		var gw_only := nat_w + gap_sum_pre
		var budget := card_max_w - 2.0 * pad_x - (230.0 if has_meter else 0.0)
		if gw_only <= budget or btn_base_fs <= 12:
			break
		btn_base_fs -= 1

	# 计算期望卡片宽，让文字与按钮都留白舒展。
	var text_need := maxf(_measure(_title_font, _title, _title_fs), _measure(_regular, _hint, _hint_fs))
	var gap_sum_all := 0.0
	for gv in gaps:
		gap_sum_all += float(gv)
	var min_row_need := nat_w + gap_sum_all
	if has_meter:
		min_row_need += 220.0
	var card_w := clampf(maxf(text_need, min_row_need) + 2.0 * pad_x, 340.0, card_max_w)
	if has_meter:
		card_w = maxf(card_w, minf(card_max_w, 700.0))
	var inner_w := maxf(80.0, card_w - 2.0 * pad_x)

	# 在 inner_w 内重分配按钮宽与进度宽。
	var gap_sum := 0.0
	for g in gaps:
		gap_sum += float(g)
	var ws: Array = []
	for m in metrics:
		ws.append(float(m[0]))
	var avail_btn_w := inner_w - gap_sum - (240.0 if has_meter else 0.0)
	if has_meter and avail_btn_w < 100.0:
		avail_btn_w = maxf(60.0, inner_w - gap_sum - 150.0)
	var cur_btn_w := _row_width(ws, [])
	if rb.size() > 0 and cur_btn_w > avail_btn_w and cur_btn_w > 1.0:
		var ratio := clampf(avail_btn_w / cur_btn_w, 0.45, 1.0)
		for i in ws.size():
			ws[i] = maxf(64.0, float(ws[i]) * ratio)

	var btn_row_w := _row_width(ws, [])
	var meter_total_w := 0.0
	if has_meter:
		var m_budget := inner_w - (btn_row_w + (14.0 if btn_row_w > 0.0 else 0.0))
		meter_total_w = clampf(m_budget, 0.0, 540.0)
		if meter_total_w < 140.0:
			meter_total_w = maxf(80.0, m_budget)

	var group_w := btn_row_w
	if has_meter:
		group_w = meter_total_w + (14.0 if btn_row_w > 0.0 else 0.0) + btn_row_w

	var card_x := clampf(vs.x * 0.5 - off.x - card_w * 0.5, bounds.position.x + 12.0, maxf(bounds.position.x + 12.0, bounds.end.x - card_w - 12.0))
	var card_y := maxf(top_limit, bottom_limit - card_h)
	card_y = minf(card_y, maxf(bounds.position.y, bounds.end.y - card_h))
	# 若与底部触控键/底部提示相交，依次尝试左让、右让，保持 3D 画面与按钮可点区域干净。
	var cand_rect := Rect2(Vector2(card_x, card_y), Vector2(card_w, card_h))
	if not _fits(cand_rect, bounds.grow(-10.0), blocks):
		var tries: Array[Vector2] = [Vector2(card_x, card_y)]
		for blk in blocks:
			var br: Rect2 = blk
			tries.append(Vector2(br.position.x - 14.0 - card_w, card_y))
			tries.append(Vector2(br.end.x + 14.0, card_y))
		for tp in tries:
			var r := Rect2(Vector2(clampf(tp.x, bounds.position.x + 10.0, maxf(bounds.position.x + 10.0, bounds.end.x - card_w - 10.0)), tp.y), Vector2(card_w, card_h))
			if _fits(r, bounds.grow(-8.0), blocks):
				cand_rect = r
				break
	_card_rect = cand_rect
	card_x = cand_rect.position.x

	# 标题与提示。
	var ty := card_y + pad_t
	if _title != "":
		_place(_title_lbl, Rect2(Vector2(card_x + 20.0, ty), Vector2(card_w - 40.0, title_h)))
		_title_lbl.visible = true
	else:
		_title_lbl.visible = false
	ty += title_h + th_gap
	if _hint != "":
		_place(_hint_lbl, Rect2(Vector2(card_x + 20.0, ty), Vector2(card_w - 40.0, hint_h)))
		_hint_lbl.visible = true
	else:
		_hint_lbl.visible = false

	var act_y := card_y + pad_t + text_h + mid_gap
	var cur_x := card_x + (card_w - group_w) * 0.5
	if has_meter:
		_meter_rect = Rect2(Vector2(cur_x, act_y), Vector2(maxf(40.0, meter_total_w), act_h))
		cur_x += meter_total_w + (14.0 if btn_row_w > 0.0 else 0.0)
	for i in rb.size():
		var b: Button = rb[i]
		var fs: int = int(metrics[i][4])
		var bw: float = ws[i]
		if b != primary:
			bw = maxf(bw, 64.0)
		# 图标按钮预留左侧线绘位，正文不压图标。
		var ml: float = float(metrics[i][1])
		var mr: float = float(metrics[i][2])
		if bw - ml - mr < _measure(_bold, b.text, fs):
			var target_fs := fs
			while target_fs > 11 and _measure(_bold, b.text, target_fs) > bw - ml - mr:
				target_fs -= 1
			fs = target_fs
		var bh := clampf(act_h - 2.0, 30.0, 48.0 if not _phone else 54.0)
		var by := act_y + (act_h - bh) * 0.5
		_style_btn(b, "pine" if b == primary else "sand", fs, ml, mr, bh)
		b.visible = true
		_place(b, Rect2(Vector2(cur_x, by), Vector2(bw, bh)))
		cur_x += bw + (float(gaps[i]) if i < gaps.size() else 0.0)

	# 纸面细纹（确定性伪随机，按尺寸播种，不抖动）。
	var seed_v := int(absf(card_w * 17.0 + card_h * 31.0)) + 11
	for i in 16:
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var gx := float(seed_v % 1000) / 1000.0
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var gy := float(seed_v % 1000) / 1000.0
		var px := card_x + 26.0 + gx * maxf(0.0, card_w - 56.0)
		var py := card_y + 22.0 + gy * maxf(0.0, card_h - 36.0)
		_grain_segs.append(Vector2(px, py))
		_grain_segs.append(Vector2(px + 3.0 + float(i % 3), py - 0.6))

	# 顶部雪边圆弧序列。
	var sx := card_x + 20.0
	var s_end := card_x + card_w - 20.0
	var idx := 0
	while sx <= s_end and idx < 140:
		var rr := 6.5 + float((idx * 37) % 7) * 0.55
		_snow_bumps.append(Vector3(sx, card_y + 1.5, rr))
		sx += rr * 1.55
		idx += 1
	_redraw_all()


func _redraw_all() -> void:
	if not _built:
		return
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


func _draw() -> void:
	if not _built:
		return

	# 底部纸签：姜饼底层纸、奶油纸面、雪边、暗红车线、纸纹。
	if _show_card and _card_rect.size.x > 2.0 and _card_rect.size.y > 2.0:
		var back_r := _card_rect
		back_r.position += Vector2(2.5, 3.5)
		draw_style_box(_sb_card, back_r.grow(1.0))
		draw_style_box(_sb_card, _card_rect)
		for i in range(0, _grain_segs.size() - 1, 2):
			draw_line(_grain_segs[i], _grain_segs[i + 1], Color(0.5, 0.32, 0.16, 0.055), 1.0, false)

		# 雪边阴影与雪盖（只停在顶部内边距内，不碰标题）。
		for bump in _snow_bumps:
			var c := Vector2(bump.x, bump.y + 2.2)
			draw_circle(c, bump.z, Color("dce8ec"), true, -1.0, true)
		for bump in _snow_bumps:
			draw_circle(Vector2(bump.x, bump.y), bump.z, Color("fffdf8"), true, -1.0, true)

		var inset := 8.0
		var sr := _card_rect.grow(-inset)
		if sr.size.x > 12.0 and sr.size.y > 10.0:
			draw_dashed_line(sr.position, Vector2(sr.end.x, sr.position.y), STITCH, 1.0, 4.2, true, true)
			draw_dashed_line(Vector2(sr.position.x, sr.end.y), sr.end, STITCH, 1.0, 4.2, true, true)
			draw_dashed_line(sr.position, Vector2(sr.position.x, sr.end.y), STITCH, 1.0, 4.2, true, true)
			draw_dashed_line(Vector2(sr.end.x, sr.position.y), sr.end, STITCH, 1.0, 4.2, true, true)

	# 上方心愿签：圆角奶油纸 + 姜饼压边 + 一枚小雪花点缀。
	if _wish_rect.size.x > 2.0 and _wish_lbl.visible:
		draw_style_box(_sb_wish, _wish_rect)
		var ic := Vector2(_wish_rect.position.x + 17.0, _wish_rect.get_center().y)
		_draw_snowflake(self, ic, 6.8, BERRY, 1.4)
		draw_circle(ic, 1.6, GOLD, true, -1.0, true)


func _draw_overlay(c: Control) -> void:
	if not _built:
		return
	if _guide.is_finite() and _guide_r > 0.:
		c.draw_arc(_guide, _guide_r, 0., TAU, 48, Color("7f551ba6"), 4., true)
		c.draw_arc(_guide, _guide_r, 0., TAU, 48, GOLD, 2., true)
		if _destination.is_finite():
			var delta := _destination - _guide
			if delta.length() > _guide_r + 26.:
				var unit := delta.normalized()
				c.draw_dashed_line(_guide + unit * _guide_r, _destination - unit * 23., GOLD_DARK, 2., 7., true, true)
			c.draw_arc(_destination, 21., 0., TAU, 32, GOLD_DARK, 5., true)
			c.draw_arc(_destination, 21., 0., TAU, 32, GOLD, 3., true)

	# 进度条（只在 meter >= 0 时显示；位置由 _relayout 固定，更新进度只改绘制）。
	if _meter >= 0.0 and _meter_rect.size.x > 24.0:
		_draw_meter(c)

	# 装扮三键左侧极简线绘：围巾色样 / 笑脸 / 帽子。
	if scarf.visible:
		var r := scarf.get_rect()
		var dy := 1.0 if scarf.is_pressed() else 0.0
		_draw_scarf_icon(c, Vector2(r.position.x + 19.0, r.get_center().y + dy))
	if face.visible:
		var r := face.get_rect()
		var dy := 1.0 if face.is_pressed() else 0.0
		_draw_face_icon(c, Vector2(r.position.x + 19.0, r.get_center().y + dy))
	if hat.visible:
		var r := hat.get_rect()
		var dy := 1.0 if hat.is_pressed() else 0.0
		_draw_hat_icon(c, Vector2(r.position.x + 19.0, r.get_center().y + dy))


func _draw_meter(c: Control) -> void:
	var r := _meter_rect
	var cy := r.get_center().y
	# 左侧好球雪花提示位（预留独立窄槽，不碰轨道）。
	var good_lane := 0.0
	if _meter_rect.size.x >= 250.0:
		good_lane = 44.0
		for i in 2:
			var gx := r.position.x + 12.0 + float(i) * 20.0
			if i < _good:
				_draw_snowflake(c, Vector2(gx, cy), 7.5, GOLD_DARK, 2.2)
				_draw_snowflake(c, Vector2(gx, cy), 6.5, GOLD, 1.6)
			else:
				_draw_snowflake(c, Vector2(gx, cy), 7.0, Color(0.62, 0.50, 0.34, 0.38), 1.2)

	var frame := Rect2(Vector2(r.position.x + good_lane, cy - 12.0), Vector2(maxf(60.0, r.size.x - good_lane), 24.0))
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color("f6efe0")
	frame_sb.border_color = Color("c39a63")
	frame_sb.set_border_width_all(1)
	frame_sb.set_corner_radius_all(7)
	c.draw_style_box(frame_sb, frame)

	# 两端各留 10px 留白，指针与最佳段都映射在同一条 inner 轨道上，刻度严格对齐数据。
	var inner := Rect2(frame.position + Vector2(10.0, 4.0), Vector2(maxf(40.0, frame.size.x - 20.0), frame.size.y - 8.0))
	_meter_inner = inner
	c.draw_rect(inner, Color("d3e2e6"))

	# 已滚积雪：填充到指针，并画柔软雪顶。
	var val := clampf(_meter, 0.0, 1.0)
	var px := inner.position.x + inner.size.x * val
	if px > inner.position.x + 0.5:
		c.draw_rect(Rect2(Vector2(inner.position.x, inner.position.y), Vector2(px - inner.position.x, inner.size.y)), Color("f9fdff"))
		c.draw_line(Vector2(inner.position.x, inner.position.y + 1.5), Vector2(px, inner.position.y + 1.5), Color("b8d8e4"), 1.4, true)

	# 绿线起可以拍实。金色区一直到末端，按得久也不会错过。
	var pack := inner.position.x + inner.size.x * PACK_AT
	c.draw_line(Vector2(pack, frame.position.y - 2.), Vector2(pack, frame.end.y + 2.), PINE, 2.5, true)
	var x0 := inner.position.x + inner.size.x * GOLD_AT
	var x1 := inner.end.x
	var bz_w := maxf(2.0, x1 - x0)
	c.draw_rect(Rect2(Vector2(x0, inner.position.y), Vector2(bz_w, inner.size.y)), Color(0.95, 0.77, 0.33, 0.86))
	var hx := x0 + 4.0
	while hx < x1 - 1.0:
		var top_x := minf(hx + 5.0, x1)
		c.draw_line(Vector2(hx, inner.end.y - 1.0), Vector2(top_x, inner.position.y + 1.0), Color(0.76, 0.50, 0.12, 0.55), 1.2, true)
		hx += 7.0
	c.draw_line(Vector2(x0, inner.position.y), Vector2(x0, inner.end.y), GOLD_DARK, 2.0, true)
	c.draw_line(Vector2(x1, inner.position.y), Vector2(x1, inner.end.y), GOLD_DARK, 2.0, true)
	for bx in [x0, x1]:
		c.draw_line(Vector2(bx, frame.position.y - 4.0), Vector2(bx, frame.position.y + 2.0), GOLD_DARK, 2.2, true)
		c.draw_line(Vector2(bx, frame.end.y - 2.0), Vector2(bx, frame.end.y + 4.0), GOLD_DARK, 2.2, true)
	var cx_mid := (x0 + x1) * 0.5
	var top_y := frame.position.y - 7.0
	var diamond := PackedVector2Array([
		Vector2(cx_mid, top_y - 4.5), Vector2(cx_mid + 4.5, top_y),
		Vector2(cx_mid, top_y + 4.5), Vector2(cx_mid - 4.5, top_y)
	])
	c.draw_colored_polygon(diamond, GOLD)
	diamond.append(diamond[0])
	c.draw_polyline(diamond, Color("7d5516"), 1.2, true)

	# 清晰动态指针：深描边 + 朱红针杆 + 顶部倒三角，任何底色上都醒目。
	c.draw_line(Vector2(px, cy - 15.0), Vector2(px, cy + 12.0), Color("3d2320"), 5.0, true)
	c.draw_line(Vector2(px, cy - 15.0), Vector2(px, cy + 12.0), BERRY, 2.6, true)
	var tri := PackedVector2Array([
		Vector2(px - 6.5, cy - 21.0), Vector2(px + 6.5, cy - 21.0), Vector2(px, cy - 12.5)
	])
	c.draw_colored_polygon(tri, BERRY)
	tri.append(tri[0])
	c.draw_polyline(tri, Color("3d2320"), 1.4, true)
	c.draw_circle(Vector2(px, cy), 3.2, CREAM, true, -1.0, true)
	c.draw_arc(Vector2(px, cy), 3.4, 0.0, TAU, 14, Color("3d2320"), 1.2, true)


func _draw_snowflake(c: CanvasItem, center: Vector2, r: float, col: Color, width: float) -> void:
	for i in 6:
		var a := float(i) * TAU / 6.0
		var dir := Vector2(cos(a), sin(a))
		var tip := center + dir * r
		c.draw_line(center, tip, col, width, true)
		var b1 := center + dir * (r * 0.58) + dir.rotated(0.85) * (r * 0.32)
		var b2 := center + dir * (r * 0.58) + dir.rotated(-0.85) * (r * 0.32)
		c.draw_line(center + dir * (r * 0.58), b1, col, width * 0.85, true)
		c.draw_line(center + dir * (r * 0.58), b2, col, width * 0.85, true)


func _draw_scarf_icon(c: CanvasItem, p: Vector2) -> void:
	var ink := INK
	# 围巾环身与结头：填当前围巾色，深线描边，末端两道流苏。
	var loop_pts := PackedVector2Array([
		p + Vector2(-8.5, -5.5), p + Vector2(7.5, -7.0), p + Vector2(9.5, -1.0),
		p + Vector2(-7.0, 0.5)
	])
	c.draw_colored_polygon(loop_pts, _color)
	loop_pts.append(loop_pts[0])
	c.draw_polyline(loop_pts, ink, 1.4, true)
	var tail_a := PackedVector2Array([p + Vector2(-5.5, 0.0), p + Vector2(1.5, -0.8), p + Vector2(3.5, 8.5), p + Vector2(-3.5, 9.0)])
	c.draw_colored_polygon(tail_a, _color.lightened(0.12))
	tail_a.append(tail_a[0])
	c.draw_polyline(tail_a, ink, 1.4, true)
	var tail_b := PackedVector2Array([p + Vector2(1.0, -1.0), p + Vector2(7.0, -1.5), p + Vector2(9.0, 6.5), p + Vector2(3.5, 7.5)])
	c.draw_colored_polygon(tail_b, _color.darkened(0.08))
	tail_b.append(tail_b[0])
	c.draw_polyline(tail_b, ink, 1.3, true)
	c.draw_line(p + Vector2(-3.0, 5.8), p + Vector2(2.2, 5.3), CREAM, 1.2, true)
	c.draw_line(p + Vector2(-3.4, 8.8), p + Vector2(-3.6, 10.6), ink, 1.2, true)
	c.draw_line(p + Vector2(-0.4, 8.8), p + Vector2(-0.2, 10.6), ink, 1.2, true)
	c.draw_line(p + Vector2(4.8, 7.2), p + Vector2(5.1, 9.0), ink, 1.2, true)
	c.draw_line(p + Vector2(7.6, 6.8), p + Vector2(8.0, 8.6), ink, 1.2, true)


func _draw_face_icon(c: CanvasItem, p: Vector2) -> void:
	c.draw_circle(p, 9.0, Color("fffaf0"), true, -1.0, true)
	c.draw_arc(p, 9.0, 0.0, TAU, 24, INK, 1.5, true)
	c.draw_circle(p + Vector2(-3.2, -2.2), 1.4, INK, true, -1.0, true)
	c.draw_circle(p + Vector2(3.2, -2.2), 1.4, INK, true, -1.0, true)
	c.draw_arc(p + Vector2(0.0, 0.8), 4.6, 0.22 * PI, 0.78 * PI, 12, INK, 1.5, true)
	c.draw_circle(p + Vector2(-5.6, 1.4), 1.7, Color(0.88, 0.38, 0.36, 0.45), true, -1.0, true)
	c.draw_circle(p + Vector2(5.6, 1.4), 1.7, Color(0.88, 0.38, 0.36, 0.45), true, -1.0, true)


func _draw_hat_icon(c: CanvasItem, p: Vector2) -> void:
	var dome := PackedVector2Array()
	for i in 13:
		var a := PI + float(i) / 12.0 * PI
		dome.append(p + Vector2(cos(a) * 8.5, -0.5 + sin(a) * 9.5))
	dome.append(p + Vector2(8.5, -0.5))
	c.draw_colored_polygon(dome, Color("d44843"))
	dome.append(dome[0])
	c.draw_polyline(dome, INK, 1.4, true)
	c.draw_circle(p + Vector2(0.5, -10.5), 3.0, CREAM, true, -1.0, true)
	c.draw_arc(p + Vector2(0.5, -10.5), 3.0, 0.0, TAU, 14, INK, 1.2, true)
	var brim := StyleBoxFlat.new()
	brim.bg_color = CREAM
	brim.border_color = INK
	brim.set_border_width_all(1)
	brim.set_corner_radius_all(3)
	c.draw_style_box(brim, Rect2(p + Vector2(-10.5, -2.0), Vector2(21.0, 5.2)))
