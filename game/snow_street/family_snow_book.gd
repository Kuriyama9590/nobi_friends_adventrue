extends Control
## 《第六个听众》是沙发绘本的一张纸页。插图沿用明信片图章，只在玩家作出选择后更新书签。
const Wishes = preload("res://snow_street/snow_wishes.gd")
const CraftArt = preload("res://snow_street/family_craft_art.gd")
const PAGES := [
	["是谁在敲窗", "五个脑袋挤在一本书前。嗒，嗒。窗外又凑过来一个圆脑袋！玻璃上起雾了，小雪人看不清画。",
		["擦个圆窗", "一圈，又一圈。小雪人的脸正好装进一轮圆月亮。"],
		["擦颗星星", "先擦五个角，再抹一下中间。星星里冒出了一个胡萝卜鼻子。"]],
	["树枝举得好高", "隔着^，小雪人指指自己，又指指书角。「你也想翻一页呀？」",
		["捧到窗边", "窗户推开一条缝。一根细细的树枝伸了进来，轻轻挑起书角。"],
		["抱去前院", "五排脚印跑到它身边。小雪人先抖掉树枝上的雪，才轻轻挑起书角。"]],
	["这一页留给谁", "在^，小雪人慢慢翻过最后一页。咦，白白的，一个字也没有。嗒，嗒。「这一页，轮到谁讲啦？」",
		["请雪人讲", "树枝轻轻一抖，纸上落了五小点雪，又落下一大团。「我听懂啦！讲的是我们六个。」"],
		["讲我们的故事", "「从前，有五个小家伙，滚了两个雪球……」「嗒！」树枝点点自己。「对，后来就有了第六个。」"]],
]
const VOICES := [
	"呀，敲窗户的那只手，是我们捡的树枝！",
	"我往旁边坐一点，给它也留个位置。",
	"看它的围巾。我记得打结的地方。",
	"嗒，嗒！像不像？现在轮到你敲。",
	"这根胡萝卜我认得！它站得比我还直。",
]
const HATS := ["", "绒帽", "鹿角", "橘子", "小黄桶"]


static func available(sim) -> bool:
	return not Wishes.current(sim).is_empty()


static func identity(look: Array) -> int:
	return (look[0] * Wishes.EXPRESSIONS.size() + look[1]) * Wishes.HEADWEAR.size() + look[2] + 1


static func _add(items: Array[Dictionary], seen: Dictionary, look: Array, place: String) -> void:
	if not Wishes.valid_look(look):
		return
	var id := identity(look)
	if seen.has(id):
		return
	seen[id] = true
	var label: String = "系" + Wishes.SCARVES[look[0]] + "围巾的" + HATS[look[2] + 1] + "雪人"
	items.append({"id": id, "name": label, "place": place, "snow": look.duplicate()})


static func listeners(sim, saved: Array) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var current := Wishes.current(sim)
	if current.is_empty():
		return items
	var seen := {}
	_add(items, seen, current, "前院")
	if Wishes.valid_look(saved) and saved[2] < Wishes.hats(sim):
		_add(items, seen, saved, "书签")
	var diary = sim.days.diary
	for date: int in diary.dates():
		var lines: Array = diary.pages[date].lines
		for i in range(lines.size() - 1, -1, -1):
			if lines[i].kind != "玩雪":
				continue
			var look: Array = diary.snowman(sim, date, lines[i])
			if not look.is_empty():
				_add(items, seen, look, "%d.%02d.%02d" % [date / 10000, date / 100 % 100, date % 100])
	return items


static func subject(guest: Dictionary, mate: int, hero: String) -> String:
	if guest.is_empty():
		return ""
	var source: String = guest.place + "　·　" + guest.name
	return source + ("\n" + hero + "　" + VOICES[mate] if mate >= 0 else "")


static func passage(leaf: int, choices: Array) -> String:
	var line: String = PAGES[leaf][1]
	if leaf == 0 or choices.size() < leaf:
		return line
	var where := ["圆窗", "星星窗"] if leaf == 1 else ["窗台上", "前院里"]
	return line.replace("^", where[choices[leaf - 1]])


var outfit: Array
var opening := -1
var outside := false
var ending := -1
var leaf := 0


func show_page(parent: Control, phone: bool, guest: Dictionary, page: int, choices: Array, answered: bool) -> void:
	name = "SnowStory"
	outfit = guest.get("snow", []).duplicate()
	leaf = page
	# 重读也从起雾的窗开始，不提前画出上一次的答案。
	var known := page + int(answered)
	if known >= 1 and choices.size() >= 1:
		opening = choices[0]
	if known >= 2 and choices.size() >= 2:
		outside = choices[1] == 1
	if known >= 3 and choices.size() >= 3:
		ending = choices[2]
	custom_minimum_size.y = 211. if phone else 151.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(self)
	resized.connect(queue_redraw)


func _tile(rect: Rect2, radius: int, tone: String) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(tone)
	box.set_corner_radius_all(radius)
	draw_style_box(box, rect)


func _disc(x: float, y: float, radius: float, tone: String) -> void:
	draw_circle(Vector2(x, y), radius, Color(tone), true, -1., true)


func _pointed(at: Vector2, radius: float, waist: float, tint: String, count: int = 5) -> void:
	var shape := PackedVector2Array()
	for i in count * 2:
		shape.append(at + Vector2.UP.rotated(PI * i / count) * radius * (waist if i % 2 else 1.))
	draw_colored_polygon(shape, Color(tint))


func _sky() -> void:
	_tile(Rect2(0, 0, 432, 156), 16, "825040" if not outside else "345967")
	_tile(Rect2(5, 4, 422, 148), 13, "d3e4dc" if not outside else "395d72")
	_tile(Rect2(10, 8, 412, 136), 10, "33556c")
	for i in 32:
		var x := 19. + (37 * i) % 386
		var y := 16. + (53 * i) % 96
		if i % 6 == 0:
			_pointed(Vector2(x, y), 5.5, .36, "ffe7aa", 4)
		else:
			_disc(x, y, 1.4 + i % 2 * .7, "d2ebefc5")
	# 小丘在窗框之内，屋外读书时才露出脚印。
	_tile(Rect2(10, 99, 412, 45), 12, "c2dfe4")
	_tile(Rect2(192, 93, 201, 50), 22, "f7f6e7")
	for x: int in [23, 53, 144, 183, 393]:
		for branch in 3:
			var point := Vector2(x, 42 + x % 19 + branch * 13)
			var width := 16. + branch * 3.
			draw_colored_polygon(PackedVector2Array([point, point + Vector2(-width, 35.), point + Vector2(width, 35.)]), Color("286064"))
			draw_colored_polygon(PackedVector2Array([point, point + Vector2(-width * .63, 22.), point + Vector2(0., 18.), point + Vector2(width * .63, 22.)]), Color("e9f0e2"))
	if not outside:
		_tile(Rect2(208, 4, 11, 144), 3, "c08252")
		_tile(Rect2(210, 4, 4, 144), 2, "f1bf80")
		_tile(Rect2(3, 123, 426, 28), 6, "9a6248")
		_tile(Rect2(6, 123, 420, 5), 2, "edb878")
		_tile(Rect2(6, 133, 420, 3), 1, "a97552")
	else:
		for j in 5:
			_tile(Rect2(206 + j * 10, 133 - (j % 2) * 6, 6, 4), 2, "8baab9")
		_tile(Rect2(32, 116, 166, 28), 5, "b85043")
		for j in 14:
			draw_line(Vector2(40 + j * 11, 118), Vector2(40 + j * 11, 143), Color("f8c975"), 2.)
	# 木架上的小灯。
	draw_line(Vector2(72, 5), Vector2(72, 27), Color("c5945f"), 3.)
	_disc(72, 36, 29., "ffc85b2f")
	_disc(72, 36, 19., "ffcf7945")
	_tile(Rect2(60, 21, 24, 32), 6, "9b5538")
	_tile(Rect2(63, 24, 18, 26), 5, "ffdc76")
	_tile(Rect2(58, 20, 28, 6), 3, "b86c46")
	_disc(72, 39, 6., "fff7be")


func _listener() -> void:
	var center := Vector2(308, 70)
	if not outside:
		if opening >= 0:
			_tile(Rect2(219, 8, 203, 115), 9, "c9e5e4c4")
			if opening == 0:
				_disc(308, 68, 56., "fff2bd")
				_disc(308, 68, 53., "48748a")
			else:
				_pointed(center, 63., .61, "fff4be")
				_pointed(center, 58., .58, "48748a")
		else:
			_tile(Rect2(219, 8, 203, 115), 9, "bedfe778")
	_tile(Rect2(278, 108, 61, 10), 5, "40667f54")
	CraftArt._snow_stamp(self, {"points": [center], "size": 2, "turn": 0, "snow": outfit}, Color("315363"), false)
	if opening < 0:
		_tile(Rect2(219, 8, 203, 115), 9, "e5f4f260")
		for i in 6:
			var at := Vector2(239 + (i * 19) % 124, 22 + (i * 42) % 86)
			draw_line(at, at + Vector2(23, -7), Color("f4fffc71"), 3., true)
	if leaf <= 1:
		draw_arc(Vector2(257, 65), 11., 2.65, 4.2, 12, Color("ffdb86"), 2.5, true)
		draw_arc(Vector2(257, 65), 18., 2.65, 4.2, 12, Color("ffdb86"), 2.5, true)


func _paper() -> void:
	_tile(Rect2(42, 84, 165, 62), 8, "653c3755")
	_tile(Rect2(39, 79, 166, 63), 7, "973e3a")
	_tile(Rect2(42, 77, 160, 62), 6, "da9f6c")
	_tile(Rect2(45, 74, 77, 61), 6, "fff2d2")
	_tile(Rect2(122, 74, 77, 61), 6, "fff8df")
	draw_line(Vector2(122, 78), Vector2(122, 134), Color("d7bc94"), 2., true)
	_tile(Rect2(111, 125, 7, 24), 2, "358473")
	_disc(81, 97, 14., "ffcf71")
	_disc(86, 93, 12., "fff2d2")
	_pointed(Vector2(95, 96), 6., .41, "d88546")
	for r in 2:
		_tile(Rect2(55, 116 + r * 7, 49 - r * 9, 2.5), 1, "c7a780")
	if leaf < 2:
		for i in 5:
			_pointed(Vector2(144 + i * 9, 99 + (i % 2) * 9), 7., .56, "d58a54")
		_tile(Rect2(133, 117, 51, 3), 1, "d5b07d")
	elif ending >= 0:
		_tile(Rect2(131, 81, 59, 47), 7, "90b6c4")
		if ending == 0:
			for i in 5:
				_disc(140 + i * 10, 117 - (i % 2) * 4, 3.8, "fffaf1")
			_disc(160, 97, 10., "fffaf1")
		else:
			_disc(161, 111, 12., "fffaef")
			_disc(159, 94, 9., "fffaef")
	# 轻轻翘起的纸角。
	draw_colored_polygon(PackedVector2Array([Vector2(185, 74), Vector2(199, 88), Vector2(185, 88)]), Color("efc993"))


func _draw() -> void:
	if not Wishes.valid_look(outfit) or size.x < 1. or size.y < 1.:
		return
	var scale_by := minf(size.x / 432., size.y / 156.)
	draw_set_transform((size - Vector2(432, 156) * scale_by) * .5, 0., Vector2.ONE * scale_by)
	_sky()
	_listener()
	_paper()
