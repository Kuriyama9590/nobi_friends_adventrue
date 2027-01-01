extends RefCounted
## 暖光手作绘本 UI 体系：色阶、字阶、圆角、按钮层级、底板与滚动条。
## 纯静态接口与资源缓存，不依赖 snow_street，不扫描整树，不在帧循环里新建资源。

const ROUND = preload("res://snow_street/diary/ChillRoundF.res")
const MARKER = preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")

const PAPER := Color("FFF8EE")
const PAPER_CLEAR := Color("FFF8EEF2")
const PAPER_SOLID := Color("FFF9F1")
const SAND := Color("F3E7D4")
const SAND_DEEP := Color("E9D8BC")
const INK := Color("4A3525")
const INK_WARM := Color("3A2415")
const MUTED := Color("826C5B")
const PINE := Color("3B6E52")
const PINE_DEEP := Color("2A513B")
const PINE_SOFT := Color("E4EFE7")
const MINT := Color("DCEEE3")
const MINT_EDGE := Color("B5D6C2")
const SKY := Color("D9EAF4")
const SKY_EDGE := Color("AFCFDF")
const SKY_INK := Color("285A74")
const APRICOT := Color("E88846")
const APRICOT_HOVER := Color("F39B57")
const APRICOT_PRESS := Color("D57633")
const APRICOT_SOFT := Color("FCE9D7")
const GOLD := Color("F2A93B")
const GOLD_SOFT := Color("FFF1D2")
const BERRY := Color("B94A48")
const BERRY_DEEP := Color("963736")
const BERRY_SOFT := Color("F5DED8")
const EXIT_BG := Color("EAE0D0")
const EXIT_HOVER := Color("DFD2BD")
const EXIT_INK := Color("6F5C4B")
const BORDER := Color("DEC9AE")
const BORDER_SOFT := Color("EBDCC7")
const FOCUS := Color("F2A93B")
const DISABLED_BG := Color("EDE6DA")
const DISABLED_EDGE := Color("D8CEBE")
const DISABLED_INK := Color("A39586")

const R_OUTER := 26
const R_INNER := 18
const R_CARD := 22
const R_PILL := 999

const PAD := 22
const GAP_GROUP := 16
const GAP_BUTTON := 12
const BTN_H := 52
const BTN_H_TOUCH := 68

const PT_TITLE := 28
const PT_SECTION := 22
const PT_BODY := 20
const PT_BTN := 20
const PT_TAG := 16
const PT_TITLE_TOUCH := 34
const PT_SECTION_TOUCH := 26
const PT_BODY_TOUCH := 23
const PT_BTN_TOUCH := 23

static var _boxes: Dictionary = {}
static var _icons: Dictionary = {}
static var _paper_tex: ImageTexture


static func round_font() -> Font:
	return ROUND


static func title_font() -> Font:
	return MARKER


static func make_box(bg: Color, edge: Color, radius: int, border: int = 2, pad_h: int = 20, pad_v: int = 12, shadow_a: float = 0.0, bottom_extra: int = 0, pad_left: int = -1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_width_bottom = border + bottom_extra
	s.content_margin_left = pad_h if pad_left < 0 else pad_left
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	s.corner_detail = 16
	s.anti_aliasing = true
	s.anti_aliasing_size = 0.85
	if shadow_a > 0.001:
		s.shadow_color = Color(0.22, 0.13, 0.07, shadow_a)
		s.shadow_size = 14
		s.shadow_offset = Vector2(0, 5)
	return s


static func _btn_palette(kind: String) -> Dictionary:
	match kind:
		"primary", "apricot":
			return {"bg": APRICOT, "hover": APRICOT_HOVER, "press": APRICOT_PRESS, "edge": Color("C96F2E"), "hover_edge": Color("B85E22"), "ink": INK_WARM, "hover_ink": INK_WARM, "press_ink": INK_WARM, "font": MARKER, "bottom": 4, "shadow": 0.16}
		"pine", "green":
			return {"bg": PINE, "hover": Color("478060"), "press": PINE_DEEP, "edge": PINE_DEEP, "hover_edge": PINE_DEEP, "ink": PAPER_SOLID, "hover_ink": GOLD_SOFT, "press_ink": PAPER_SOLID, "font": MARKER, "bottom": 4, "shadow": 0.14}
		"mint":
			return {"bg": MINT, "hover": Color("CBE7D5"), "press": Color("B5DAC3"), "edge": MINT_EDGE, "hover_edge": Color("86B698"), "ink": PINE_DEEP, "hover_ink": PINE_DEEP, "press_ink": PINE_DEEP, "font": ROUND, "bottom": 3, "shadow": 0.08}
		"sky":
			return {"bg": SKY, "hover": Color("C6E2F1"), "press": Color("B2D6EA"), "edge": SKY_EDGE, "hover_edge": Color("7EB3CF"), "ink": SKY_INK, "hover_ink": SKY_INK, "press_ink": SKY_INK, "font": ROUND, "bottom": 3, "shadow": 0.08}
		"berry":
			return {"bg": BERRY_SOFT, "hover": Color("F0CCC3"), "press": Color("E5B3A8"), "edge": Color("E3B4A8"), "hover_edge": Color("CE8478"), "ink": BERRY_DEEP, "hover_ink": BERRY_DEEP, "press_ink": BERRY_DEEP, "font": ROUND, "bottom": 3, "shadow": 0.06}
		"gold":
			return {"bg": GOLD_SOFT, "hover": Color("FFE6B5"), "press": Color("F5D089"), "edge": Color("E9C87E"), "hover_edge": Color("D9A645"), "ink": INK_WARM, "hover_ink": INK_WARM, "press_ink": INK_WARM, "font": ROUND, "bottom": 3, "shadow": 0.07}
		"exit", "back":
			return {"bg": EXIT_BG, "hover": EXIT_HOVER, "press": Color("D2C3AC"), "edge": Color("D6C7B2"), "hover_edge": Color("BFA98B"), "ink": EXIT_INK, "hover_ink": Color("4E3B2C"), "press_ink": Color("4E3B2C"), "font": ROUND, "bottom": 2, "shadow": 0.03}
		"tab_on":
			return {"bg": PINE, "hover": Color("478060"), "press": PINE_DEEP, "edge": PINE_DEEP, "hover_edge": PINE_DEEP, "ink": PAPER_SOLID, "hover_ink": GOLD_SOFT, "press_ink": PAPER_SOLID, "font": MARKER, "bottom": 3, "shadow": 0.1}
		"tab_off":
			return {"bg": SAND, "hover": Color("EADAC0"), "press": Color("DFCCA9"), "edge": BORDER_SOFT, "hover_edge": BORDER, "ink": Color("6E5845"), "hover_ink": PINE_DEEP, "press_ink": PINE_DEEP, "font": ROUND, "bottom": 2, "shadow": 0.02}
		"ghost":
			return {"bg": Color("FFF8EE00"), "hover": Color("F3E7D4CC"), "press": Color("E9D8BCAA"), "edge": Color("DEC9AE00"), "hover_edge": BORDER_SOFT, "ink": PINE, "hover_ink": PINE_DEEP, "press_ink": PINE_DEEP, "font": ROUND, "bottom": 0, "shadow": 0.0}
		"hud":
			return {"bg": Color("FFF8EEF2"), "hover": Color("FFFDF8"), "press": Color("F3E2C8"), "edge": Color("D4B48C"), "hover_edge": APRICOT, "ink": PINE_DEEP, "hover_ink": BERRY_DEEP, "press_ink": INK_WARM, "font": MARKER, "bottom": 3, "shadow": 0.2}
		_:
			return {"bg": PAPER_SOLID, "hover": Color("FFF2DF"), "press": Color("F1DFC5"), "edge": BORDER, "hover_edge": Color("CFA677"), "ink": INK, "hover_ink": PINE_DEEP, "press_ink": INK_WARM, "font": ROUND, "bottom": 3, "shadow": 0.09}


static func button_style(kind: String, state: String, radius: int = -1) -> StyleBoxFlat:
	var default_r := R_PILL if kind in ["tab_on", "tab_off", "hud"] else R_INNER
	var r := default_r if radius < 0 else radius
	var key := "%s|%s|%d" % [kind, state, r]
	if _boxes.has(key):
		return _boxes[key]
	var p := _btn_palette(kind)
	var s: StyleBoxFlat
	var pv := 10
	match state:
		"normal":
			s = make_box(p.bg, p.edge, r, 2, 22, pv, p.shadow, int(p.bottom))
		"hover":
			s = make_box(p.hover, p.hover_edge, r, 2, 22, pv, maxf(0.12, float(p.shadow)), int(p.bottom))
		"pressed", "hover_pressed":
			s = make_box(p.press, p.hover_edge, r, 2, 22, maxi(4, pv - 2), 0.04, 0)
		"disabled":
			s = make_box(DISABLED_BG, DISABLED_EDGE, r, 2, 22, pv, 0.0, 0)
		"focus":
			s = make_box(Color(0, 0, 0, 0), FOCUS, r, 3, 0, 0, 0.0, 0)
			s.shadow_color = Color(0.95, 0.66, 0.23, 0.30)
			s.shadow_size = 6
			s.shadow_offset = Vector2.ZERO
		_:
			s = make_box(p.bg, p.edge, r, 2, 22, pv, p.shadow, int(p.bottom))
	_boxes[key] = s
	return s


static func box(kind: String) -> StyleBoxFlat:
	if _boxes.has("box|" + kind):
		return _boxes["box|" + kind]
	var s: StyleBoxFlat
	match kind:
		"card", "panel":
			s = make_box(PAPER_CLEAR, Color("E5D2B8"), R_OUTER, 2, PAD, PAD, 0.20, 2)
		"card_solid", "dialog":
			s = make_box(PAPER_SOLID, Color("E2CEB2"), R_OUTER, 2, PAD, PAD, 0.22, 2)
		"card_soft":
			s = make_box(SAND, Color("E5D2B8"), R_INNER, 1, 18, 14, 0.0, 0)
		"sand":
			s = make_box(SAND, Color("E5D2B8"), R_INNER, 1, 18, 14, 0.0, 0)
		"well":
			s = make_box(Color("F7ECDA"), BORDER_SOFT, R_INNER, 1, 16, 12, 0.0, 0)
		"pine_card":
			s = make_box(PINE_SOFT, MINT_EDGE, R_INNER, 2, 18, 14, 0.04, 0)
		"mint_card":
			s = make_box(MINT, MINT_EDGE, R_INNER, 2, 18, 14, 0.0, 0)
		"sky_card":
			s = make_box(SKY, SKY_EDGE, R_INNER, 2, 18, 14, 0.0, 0)
		"berry_card":
			s = make_box(BERRY_SOFT, Color("E3B4A8"), R_INNER, 2, 18, 14, 0.0, 0)
		"apricot_card":
			s = make_box(APRICOT_SOFT, Color("F0C8A2"), R_INNER, 2, 18, 14, 0.0, 0)
		"gold_card":
			s = make_box(GOLD_SOFT, Color("E9C87E"), R_INNER, 2, 18, 14, 0.0, 0)
		"hud":
			s = make_box(Color("FFF8EEF2"), Color("D4B48C"), 22, 2, 20, 10, 0.20, 2)
		"hint", "tooltip":
			s = make_box(Color("2E4F40F2"), Color("F0C77A"), 20, 2, 20, 10, 0.22, 0)
		"speaker":
			s = make_box(Color("FFF8EEF8"), Color("D5AE78"), 22, 2, 20, 12, 0.18, 0)
		"notice":
			s = make_box(Color("2D5143F5"), Color("F0C77A"), 22, 2, 20, 11, 0.22, 2)
		"chip":
			s = make_box(MINT, MINT_EDGE, R_PILL, 1, 12, 5, 0.0, 0)
		"chip_warm":
			s = make_box(APRICOT_SOFT, Color("EAB88C"), R_PILL, 1, 12, 5, 0.0, 0)
		_:
			s = button_style(kind, "normal")
	_boxes["box|" + kind] = s
	return s


static func icon_margins(b: Button) -> Vector2:
	if b == null:
		return Vector2(-1.0, -1.0)
	var left := -1.0
	var right_extra := 0.0
	for ch in b.get_children():
		if not (ch is Control) or not (ch as Control).visible:
			continue
		var c := ch as Control
		if c.name in ["DailyIcon", "DishIcon"]:
			var r: float = maxf(c.position.x + c.size.x, c.offset_left + c.size.x)
			left = maxf(left, r + (14.0 if not b.has_meta("tight") else 10.0))
		elif c is Label and (c.name == "Summary" or c.get("text") != null):
			var lbl := c as Label
			if lbl.text.strip_edges() != "" and c.name != "WarmIconOverlay":
				var anchor_pos: float = c.anchor_left * maxf(b.size.x, 1.0) + c.offset_left
				if anchor_pos > b.size.x * 0.35:
					right_extra = maxf(right_extra, lbl.get_combined_minimum_size().x + 30.0)
	if b.icon != null:
		left = maxf(left, float(b.get_theme_constant("icon_max_width") if b.has_theme_constant("icon_max_width") else 28) + b.get_theme_constant("h_separation") + 24.0)
	return Vector2(left, right_extra)

static func dress_button(b: Button, kind: String = "secondary", pt: int = 0, min_h: int = 0, phone: bool = false) -> void:
	if b == null:
		return
	var font_size := pt if pt > 0 else (PT_BTN_TOUCH if phone else PT_BTN)
	var min_height := min_h if min_h > 0 else (BTN_H_TOUCH if phone else BTN_H)
	var p := _btn_palette(kind)
	var margins := icon_margins(b)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var sb_state: String = "pressed" if state == "hover_pressed" else state
		var base_sb := button_style(kind, sb_state)
		if margins.x >= 0.0 or margins.y > 0.0:
			var cp := base_sb.duplicate() as StyleBoxFlat
			if margins.x >= 0.0:
				cp.content_margin_left = maxf(cp.content_margin_left, margins.x)
			if margins.y > 0.0:
				cp.content_margin_right = maxf(cp.content_margin_right, margins.y)
			b.add_theme_stylebox_override(state, cp)
		else:
			b.add_theme_stylebox_override(state, base_sb)
	b.add_theme_color_override("font_color", p.ink)
	b.add_theme_color_override("font_hover_color", p.hover_ink)
	b.add_theme_color_override("font_pressed_color", p.press_ink)
	b.add_theme_color_override("font_hover_pressed_color", p.press_ink)
	b.add_theme_color_override("font_focus_color", p.ink)
	b.add_theme_color_override("font_disabled_color", DISABLED_INK)
	b.add_theme_font_override("font", p.font)
	b.add_theme_font_size_override("font_size", font_size)
	if b.custom_minimum_size.y < min_height:
		b.custom_minimum_size.y = min_height


static func dress_label(l: Label, role: String = "body", phone: bool = false) -> void:
	if l == null:
		return
	var pt := PT_BODY_TOUCH if phone else PT_BODY
	var col := INK
	var font: Font = ROUND
	match role:
		"title":
			pt = PT_TITLE_TOUCH if phone else PT_TITLE
			col = PINE_DEEP
			font = MARKER
		"section":
			pt = PT_SECTION_TOUCH if phone else PT_SECTION
			col = PINE_DEEP
			font = MARKER
		"muted":
			pt = PT_BODY_TOUCH if phone else PT_BODY
			col = MUTED
		"tag":
			pt = 20 if phone else PT_TAG
			col = PINE_DEEP
			font = MARKER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", pt)
	l.add_theme_color_override("font_color", col)


static func dress_panel(p: PanelContainer, kind: String = "card") -> void:
	if p != null:
		p.add_theme_stylebox_override("panel", box(kind))


static func dress_scroll(sc: ScrollContainer) -> void:
	if sc == null:
		return
	sc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var vbar := sc.get_v_scroll_bar()
	if vbar != null:
		vbar.add_theme_stylebox_override("scroll", make_box(Color("E9D8BC80"), Color(0, 0, 0, 0), 8, 0, 3, 6))
		vbar.add_theme_stylebox_override("grabber", make_box(Color("C98B5A"), Color("B7784B"), 8, 1, 4, 8))
		vbar.add_theme_stylebox_override("grabber_highlight", make_box(APRICOT, Color("C96F2E"), 8, 1, 4, 8))
		vbar.add_theme_stylebox_override("grabber_pressed", make_box(APRICOT_PRESS, Color("B85E22"), 8, 1, 4, 8))


static func dress_progress(pb: ProgressBar, fill: Color = APRICOT) -> void:
	if pb == null:
		return
	pb.add_theme_stylebox_override("background", make_box(SAND_DEEP, Color(0, 0, 0, 0), 10, 0, 0, 0))
	pb.add_theme_stylebox_override("fill", make_box(fill, Color(0, 0, 0, 0), 10, 0, 0, 0))


static func dress_line_edit(edit: LineEdit, phone: bool = false) -> void:
	if edit == null:
		return
	var pt := 25 if phone else 21
	edit.add_theme_font_override("font", ROUND)
	edit.add_theme_font_size_override("font_size", pt)
	edit.add_theme_color_override("font_color", INK)
	edit.add_theme_color_override("font_placeholder_color", MUTED)
	edit.add_theme_stylebox_override("normal", make_box(PAPER_SOLID, BORDER, 16, 2, 16, 10))
	edit.add_theme_stylebox_override("focus", make_box(PAPER_SOLID, FOCUS, 16, 3, 16, 10, 0.08))
	edit.custom_minimum_size.y = maxf(edit.custom_minimum_size.y, BTN_H_TOUCH if phone else BTN_H)


static func section_box(parent: Control, tint: String = "sand", pad: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := box(tint).duplicate() as StyleBoxFlat
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = maxi(12, pad - 2)
	sb.content_margin_bottom = maxi(12, pad - 2)
	p.add_theme_stylebox_override("panel", sb)
	if parent != null:
		parent.add_child(p)
	return p


static func badge_chip(parent: Control, text: String, tint: String = "chip", pt: int = 16, text_color: Color = PINE_DEEP) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", MARKER)
	l.add_theme_font_size_override("font_size", pt)
	l.add_theme_color_override("font_color", text_color)
	l.add_theme_stylebox_override("normal", box(tint))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if parent != null:
		parent.add_child(l)
	return l


static func paper_texture() -> ImageTexture:
	if _paper_tex != null:
		return _paper_tex
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20270101
	for y in 64:
		for x in 64:
			var a := rng.randf_range(0.012, 0.032)
			img.set_pixel(x, y, Color(0.45, 0.31, 0.16, a) if (x + y) % 2 == 0 else Color(1.0, 1.0, 0.96, a))
	img.generate_mipmaps()
	_paper_tex = ImageTexture.create_from_image(img)
	return _paper_tex


static func infer_kind(text: String, active: bool) -> String:
	if active:
		return "primary"
	var t := text.strip_edges()
	if t.begins_with("F ") or t.begins_with("P ") or t.begins_with("Esc"):
		return "primary" if not t.begins_with("Esc") else "exit"
	for w in ["收起", "离开", "退出", "取消", "返回", "晚点", "关掉"]:
		if t == w or t.begins_with(w + " ") or t.begins_with(w + "·") or t == "收起面板":
			return "exit"
	if t.length() <= 18:
		for w in ["开始", "去客厅", "去二楼", "醒来看", "翻一页", "钻进去", "搭帐篷", "确认", "保存", "读取", "购买", "吃这一份", "我来吃", "一起做", "一起回家", "一起去", "出发", "拍照", "换一张", "查看", "打开"]:
			if t.begins_with(w):
				return "primary"
	return "secondary"


static func card_kind_for_color(color: String) -> String:
	match color.to_lower():
		"804739", "6e4937":
			return "warm"
		"386671", "386052":
			return "sky"
		"5d4d72":
			return "berry"
		"315945", "275e53":
			return "pine"
		_:
			return "warm"
