extends RefCounted

const Art = preload("res://actor/art.gd")
const Glyph = preload("res://lab/glyph.gd")
const Warm = preload("res://snow_street/ui/warm_ui.gd")
const INK := Warm.INK
const MUTED := Warm.EXIT_INK
const LINE := Warm.BORDER
const TEAL := Warm.PINE
const PALE := Warm.MINT
const ORANGE := Warm.APRICOT
const PAPER := Warm.PAPER_SOLID

# 固定画布的按钮自带字层、头像或符号。只裁去主题内距，保留原触区和各状态。
static func face(b:Button, kind:String, pixels:int) -> void:
	Warm.dress_button(b,kind,pixels,1)
	for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var sb:=b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		sb.set_content_margin_all(0.)
		sb.set_corner_radius_all(mini(int(b.size.y*.5),sb.corner_radius_top_left))
		if b.size.y<54:sb.shadow_size=mini(4,sb.shadow_size)
		b.add_theme_stylebox_override(state,sb)

static func style(fill: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	return Warm.make_box(fill,border,radius,1 if border.a>0. else 0,0,0)

static func card(parent: Control, rect: Rect2, fill := PAPER, radius := 18) -> Panel:
	var panel := Panel.new()
	var chip:=rect.size.y<=56.
	var box:=Warm.make_box(fill,Warm.BORDER_SOFT,roundi(rect.size.y*.5) if chip else maxi(radius,Warm.R_OUTER),2,0,0,.09)
	if chip:box.shadow_size=4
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
	note.add_theme_font_override("font", Warm.MARKER if bold else Warm.ROUND)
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
	var pixels := 19
	match variant:
		"switch":
			icon_pos.x = 23
			text_rect = Rect2(44, 0, b.size.x - 90, b.size.y)
			pixels = 20
			b.draw.connect(_draw_switch.bind(b))
		"transport":
			side = 26
		"speed":
			pixels = 18
		"friend":
			text_rect = Rect2(44, 0, b.size.x - 49, b.size.y)
			pixels = 17
		_:
			if symbol and title:
				icon_pos.x = 23
				text_rect.position.x = 37
				text_rect.size.x -= 42
				if Warm.ROUND.get_string_size(title,0,-1,pixels).x>text_rect.size.x:pixels=16
	if symbol:
		icon(b, symbol, icon_pos, side).name = "Icon"
	if title:
		var align := HORIZONTAL_ALIGNMENT_LEFT if variant == "switch" else HORIZONTAL_ALIGNMENT_CENTER
		label(b, title, text_rect, pixels, INK, variant == "speed", align).name = "Text"
	select(b, false)
	return b


static func select(b: Button, active: bool) -> void:
	var variant: String = b.get_meta("variant")
	var kind:="ghost"
	match variant:
		"transport":kind="primary"
		"speed":kind="tab_on" if active else "tab_off"
		"switch":kind="mint" if active else "secondary"
		"outlined":kind="sky" if active else "secondary"
		"friend":kind="primary" if active else "hud"
		_:kind="mint" if active else "ghost"
	b.set_meta("selected", active)
	if b.get_meta("warm_kind","")!=kind:
		b.set_meta("warm_kind",kind)
		face(b,kind,19)
	var fg:=b.get_theme_color("font_disabled_color" if b.disabled else "font_color")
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
