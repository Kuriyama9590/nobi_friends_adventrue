extends Control

## 两个人一起翻礼物。翻错的两张给足查看时间，下一次点击再翻回。
const SYMBOLS = ["合影","赴约","换装","点心","找伙伴","手帐"]
var game: Node3D
var deck := []
var found := []
var turned := []
var cards := GridContainer.new()
var title := Label.new()
var attempts := 0
var old_best := 0
var entry := "free"

func _ready() -> void:
	size = Vector2(1280,800)
	mouse_filter = MOUSE_FILTER_IGNORE
	var shade := ColorRect.new()
	shade.color = Color("0c2336bc")
	shade.size = size
	add_child(shade)
	add_child(title)
	title.size = Vector2(1280,60)
	title.position.y = 38
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",30)
	title.add_theme_color_override("font_color",Color("ffecbe"))
	add_child(cards)
	cards.columns = 4
	cards.position = Vector2(302,132)
	cards.add_theme_constant_override("h_separation",18)
	cards.add_theme_constant_override("v_separation",16)
	for i in 12:
		var b := Button.new()
		b.custom_minimum_size = Vector2(155,149)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size",43)
		b.add_theme_color_override("font_color",Color("fff2c2"))
		b.add_theme_constant_override("icon_max_width",80)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(press.bind(i))
		cards.add_child(b)
	hide()

func begin() -> void:
	if game.mode!="cards": entry = game.mode
	attempts = 0
	deck = SYMBOLS.duplicate()+SYMBOLS.duplicate()
	deck.shuffle()
	turned.clear()
	found.clear()
	old_best = game.house.stamps.get("best",0)
	game.mode = "cards"
	game.note_left = 0.
	show()
	update_cards()
	game._refresh()

func press(i: int) -> void:
	if i in found: return
	if turned.size()==2: turned.clear()
	if i in turned: return
	turned.append(i)
	game.cue("select")
	if turned.size()==2:
		attempts += 1
		if deck[turned[0]]==deck[i]:
			found.append_array(turned)
			turned.clear()
			game.cue("light_on")
			if found.size()==12:
				if old_best==0 or attempts<old_best: game.house.stamps["best"] = attempts
				game.mark("cards")
				game.mark("pal"+str(game.selected))
				game.persist()
				game.cue("invite")
				game._refresh()
	update_cards()

func update_cards() -> void:
	if found.size()==12:
		title.text = "六对礼物都找到了！   ·   共翻 %d 轮    最佳 %d 轮" % [attempts,game.house.stamps.best]
	else:
		title.text = "礼物翻翻乐    ·    %d / 6 对     第 %d 轮" % [found.size()/2,attempts+1]
	for i in 12:
		var b: Button = cards.get_child(i)
		var open := i in found or i in turned
		b.text = "" if open else "✦"
		b.icon = game.badges.get_icon(deck[i]) if open else null
		var tone := "c4e6ca" if i in found else ("fff1d3" if open else "a73545")
		var normal: StyleBoxFlat = game._panel(tone,25,10)
		normal.set_border_width_all(4)
		normal.border_color = Color("f9cc80")
		b.add_theme_stylebox_override("normal",normal)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.border_color = Color("fff9de")
		b.add_theme_stylebox_override("hover",hover)
		b.add_theme_stylebox_override("pressed",hover)

func back() -> void:
	hide()
	game.mode = entry
	game._refresh()
