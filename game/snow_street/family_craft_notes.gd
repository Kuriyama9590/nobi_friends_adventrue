extends RefCounted
## 明信片和相框的背面。按已存的赠送记录排字，读留言不生成物品，也不改动正面。
const Craft := preload("res://snow_street/family_craft.gd")
const Art := preload("res://snow_street/family_craft_art.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Folio := preload("res://snow_street/journal_folio.gd")
const SIGNATURES := ["994537", "286558", "3e648d", "925379", "ad5727"]


static func imprint(design: Dictionary) -> Dictionary:
	# 手画线条也可能是主角。只有作品上有雪人章，才在回话里提雪人。
	var last := {}
	for i in range(design.marks.size() - 1, -1, -1):
		var mark: Dictionary = design.marks[i]
		if mark.motif == Craft.SNOW:
			return mark
		if last.is_empty() and mark.motif >= 0:
			last = mark
	return last


static func words(design: Dictionary, writer: int, address: int) -> String:
	var mark := imprint(design)
	if mark.get("motif") == Craft.SNOW:
		var look: Array = mark.snow
		var scarf: String = Craft.Wishes.SCARVES[look[0]]
		match writer:
			0:
				if look[2] == 2:
					return "我盯着它头顶的小橘子看了好久。要不咱们也买两只？一人一只。"
				if look[2] == 3:
					return "我也想戴一顶小黄桶。咱俩去门口一站，你猜得出哪个是我吗？"
				return "我把手放在它的树枝上。来，你牵另一边，咱们三个一起走！"
			1:
				var ending := "等天冷了，我也想给你围一条。" if address == 0 else "下回我来扶着它，你来打结。"
				return "这条" + scarf + "围巾，我一眼就认出来了。" + ending
			2:
				if look[2] == 1:
					return "小鹿角冒出来的那天，雪人听见了森林里的声音。接下来这句，留给你写。"
				if look[2] == -1:
					return "没戴帽子的雪人，等到了一顶雪做的帽子。这个故事就这样开头，好不好？"
				return "它的树枝像两支小小的笔。要是能写字，它第一封信会寄给谁呢？"
			3:
				return ["它眯着眼，我也眯着眼。糟糕，谁来按快门？", "我和它比赛不眨眼。好吧，你印的这一只赢了。", "我偷偷回了它一个眨眼。别告诉它，我练了三遍。"][look[1]]
			_:
				return "我量过了。它的胡萝卜鼻子这么小，根本没地方长我这么大的叶子！"
	if design.photo != "":
		return ["这张我要看两遍。第一遍看照片，第二遍想你挑它时的样子。", "照片收好啦。下回拍的时候，记得也给自己留个位置。", "一张照片能装进这么多事。等我翻开书，再慢慢讲给你听。", "刚想把它拍下来，又想起来，这已经是照片啦！", "我给它挑了个好位置。踮起脚尖的时候，刚好看得见。"][writer]
	if design.kind == 1:
		return ["我想好了，下一张合照就用它。你站我旁边！", "留着这只相框，等下次我们一起去河边时用吧。", "空着的地方也很好看。可以装进去一个还没发生的故事。", "先别动，我隔着相框给你拍一张！", "我拿它比了比，刚好能装下我和头顶的叶子。"][writer]
	return ["本来想藏起来，走了两步，又忍不住想给大家看了。", "我最喜欢你把它递过来的那一刻。谢谢你。", "翻到书里最喜欢的那页时，我就想把这张夹进去。", "我想在背面画个惊喜，结果一落笔，就先写了这句话。", "我把边边角角都看过了。给我留的这一面，刚好够说谢谢。"][writer]


class Seal extends Control:
	var mark := {}

	func _draw() -> void:
		var ratio := minf(size.x / 102., size.y / 72.)
		draw_set_transform(size * .5, -.105, Vector2.ONE * ratio)
		var paper := Color("fffdf6")
		var border := Color("739687")
		draw_rect(Rect2(-24, -29, 60, 60), Color("472f2020"))
		draw_rect(Rect2(-26, -31, 60, 60), paper)
		for i in 9:
			var t := -23. + 6.75 * i
			for sign_at: float in [-1., 1.]:
				draw_circle(Vector2(t, -1. + sign_at * 30.), 2., paper)
				draw_circle(Vector2(4. + sign_at * 30., t - 5.), 2., paper)
		draw_rect(Rect2(-22, -27, 52, 52), Color("e0eddf"))
		draw_rect(Rect2(-22, -27, 52, 52), border, false, 1.4, true)
		var motif: int = mark.get("motif", 1)
		var tint := Color(Craft.INKS[mark.get("ink", 1)])
		if tint.get_luminance() > .75:
			tint = Color("5b7c74")
		Art._motif(self, {"points":[Vector2(4., -1.)],"size":0,"turn":0,"motif":motif,"snow":mark.get("snow", [])}, tint)
		var blue := Color("355e798a")
		for offset in [0, 4, 8]:
			draw_line(Vector2(-50, 4 + offset), Vector2(-14, 11 + offset), blue, 1.3, true)
		draw_circle(Vector2(-29, 11), 16., blue, false, 1.5, true)


static func page(ui, work: Dictionary, index: int) -> void:
	var event: Array = work.history[index]
	var writer: int = event[2]
	var ink: String = SIGNATURES[writer]
	var paper := PanelContainer.new()
	paper.name = "CraftBack"
	paper.add_theme_stylebox_override("panel", Folio.box("fcf3df","d6b893",12,20,13))
	ui.content.add_child(paper)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 9)
	paper.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var who: Label = ui.label(header, "给 " + ui.sim.HEROES[event[1]], 23, ink)
	who.add_theme_font_override("font", Folio.Marker)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var signet := Seal.new()
	signet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	signet.custom_minimum_size = Vector2(123., 90.) if ui.phone else Vector2(100., 73.)
	signet.mark = imprint(work.design)
	header.add_child(signet)
	var letter: Label = ui.label(body, words(work.design, writer, event[1]), 20, "4f483d")
	letter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	letter.add_theme_constant_override("line_spacing", 4)
	letter.add_theme_font_override("font", Folio.RoundFace)
	var signed: Label = ui.label(body, ui.sim.HEROES[writer], 22, ink)
	signed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	signed.add_theme_font_override("font", Folio.Marker)
	var received: Label = ui.label(body, Diary.calendar(event[3]) + "  收到", 15, "8c7159")
	received.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	received.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
