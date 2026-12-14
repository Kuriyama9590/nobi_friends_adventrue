extends RefCounted

const Art = preload("res://actor/art.gd")
const Glyph = preload("res://lab/glyph.gd")
const INK := Color("273f42")
const MUTED := Color("587073")
const LINE := Color("dce4df")
const TEAL := Color("207a70")
const PALE := Color("e3f4ee")
const ORANGE := Color("ed7046")
const PAPER := Color("fffefa")


static func style(fill: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	if border.a > 0:
		box.border_color = border
		box.set_border_width_all(1)
	return box


static func card(parent: Control, rect: Rect2, fill := PAPER, radius := 18) -> Panel:
	var panel := Panel.new()
	var box := style(fill, radius, Color("daddd5"))
	box.shadow_color = Color("37372809")
	box.shadow_offset = Vector2(0, 3)
	box.shadow_size = 1
	panel.add_theme_stylebox_override("panel", box)
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel


static func label(parent: Control, text: String, rect: Rect2, pixels := 18, color := INK,
		bold := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var note := Label.new()
	note.text = text
	note.position = rect.position
	note.size = rect.size
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.horizontal_alignment = align
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_color_override("font_color", color)
	note.add_theme_font_size_override("font_size", pixels)
	if bold:
		note.add_theme_font_override("font", parent.get_theme_font("bold", "Label"))
	parent.add_child(note)
	return note


static func icon(parent: Control, key: String, center: Vector2, side: float, ink := INK) -> Control:
	var glyph := Glyph.new(key, ink, side)
	glyph.position = center - glyph.size / 2.0
	parent.add_child(glyph)
	return glyph


static func portrait(button: Control, hero: String) -> void:
	for part in ["fruit", "face", "leaves"]:
		var layer := Art.new()
		layer.part = part
		layer.set_hero(hero)
		layer.position = Vector2(25,25 if hero == "Yesbi" else 28)
		if part == "leaves":
			layer.position.y -= 10
		layer.scale = Vector2.ONE * 0.185
		button.add_child(layer)


static func button(parent: Control, rect: Rect2, title: String, symbol: String, action: Callable,
		variant := "plain", tip := "") -> Button:
	var b := Button.new()
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = tip
	b.accessibility_name = title if title else tip
	b.pressed.connect(action)
	b.set_meta("variant", variant)
	parent.add_child(b)
	var icon_pos := b.size * 0.5
	var text_rect := Rect2(Vector2.ZERO, b.size)
	var side := 21
	var pixels := 17
	match variant:
		"daily":
			icon_pos.x = 18
			side = 21
			pixels = 16
			text_rect = Rect2(29, 0, b.size.x - 33, b.size.y)
		"clip":
			icon_pos.y = 22
			side = 25
			pixels = 16
			text_rect = Rect2(0, 36, b.size.x, 30)
		"switch":
			text_rect = Rect2(44, 0, b.size.x - 90, b.size.y)
			pixels = 16
			b.draw.connect(_draw_switch.bind(b))
		"transport":
			side = 26
		"speed":
			pixels = 16
		"friend":
			text_rect = Rect2(44, 0, b.size.x - 49, b.size.y)
			pixels = 16
		_:
			if symbol and title:
				icon_pos.x = 23
				text_rect.position.x += 16
	if symbol:
		icon(b, symbol, icon_pos, side).name = "Icon"
	if title:
		var align := HORIZONTAL_ALIGNMENT_LEFT if variant == "switch" else HORIZONTAL_ALIGNMENT_CENTER
		label(b, title, text_rect, pixels, INK, variant in ["clip", "daily", "speed"], align).name = "Text"
	select(b, false)
	return b


static func select(b: Button, active: bool) -> void:
	var variant: String = b.get_meta("variant")
	var fg := TEAL if active else INK
	var bg := PALE if active else Color.TRANSPARENT
	var outline := Color.TRANSPARENT
	var rounding := 10
	match variant:
		"transport":
			rounding = 30
			bg = TEAL
			fg = Color.WHITE
		"clip", "daily":
			bg = TEAL if active else Color("f6f7f2")
			fg = Color.WHITE if active else INK
			rounding = 13
		"switch":
			bg = Color("f6f7f2")
			fg = INK
		"friend", "outlined":
			bg = PALE if active else PAPER
			outline = Color("a6d5c6") if active else LINE
		"speed":
			bg = TEAL if active else Color("f3f5f1")
			fg = Color.WHITE if active else MUTED
	b.set_meta("selected", active)
	var hover := bg.lightened(0.12) if bg == TEAL else Color("deefe8")
	b.add_theme_stylebox_override("normal", style(bg, rounding, outline))
	b.add_theme_stylebox_override("hover", style(hover, rounding, outline))
	b.add_theme_stylebox_override("pressed", style(hover.darkened(0.07), rounding, outline))
	if b.has_node("Text"):
		b.get_node("Text").add_theme_color_override("font_color", fg)
	if b.has_node("Icon"):
		var glyph := b.get_node("Icon")
		glyph.ink = fg
		glyph.queue_redraw()
	b.queue_redraw()


static func _draw_switch(b: Button) -> void:
	var on: bool = b.get_meta("selected")
	var start := Vector2(b.size.x - 53, b.size.y / 2.0)
	b.draw_style_box(style(TEAL if on else Color("bdcac8"), 13), Rect2(start - Vector2(0,12), Vector2(44,24)))
	b.draw_circle(start + Vector2(32 if on else 12, 0), 9, Color.WHITE, true, -1, true)
