extends SceneTree
## 手工台独立验收。只使用内存中的角色、照片和作品，日记使用正式实现。
const Craft := preload("res://snow_street/family_craft.gd")
const Art := preload("res://snow_street/family_craft_art.gd")
const Menu := preload("res://snow_street/family_craft_menu.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Life := preload("res://snow_street/life_state.gd")


class Habits:
	func remember(_sim, _kind: String, _who: Array, _detail: String) -> void:
		pass


class Tale:
	func active() -> bool:
		return false


class Days:
	var diary := Diary.new()
	var craft := Craft.new()
	var habits := Habits.new()
	var bonds := Habits.new()
	var mail := Habits.new()
	var tale := Tale.new()
	var purse := {"unlocked": true}
	var photos := [{"id": "27", "label": "河边合影"}]
	var wave := 0


class Sim:
	const HEROES := Craft.Cast.HEROES
	var days := Days.new()
	var year := 2026
	var month := 12
	var date := 26
	var minutes := 750
	var selected := 0
	var people := [{"busy": ""}, {"busy": ""}, {"busy": "睡觉"}, {"busy": ""}, {"busy": ""}]
	var notes: Array = []

	func nearby(_a: int, b: int) -> bool:
		return b != 3

	func note(text: String) -> void:
		notes.append(text)


class Game extends Node3D:
	var sim := Sim.new()

	func photo_path(id: String) -> String:
		return "user://craft-test-" + id + ".png"


class TestPanel:
	var game: Game
	var menu := Menu.new()
	var page := "手工台"
	var phone := false
	var regular := FontFile.new()
	var badge := Label.new()
	var scroll := ScrollContainer.new()
	var content := VBoxContainer.new()

	func _init(source: Game) -> void:
		game = source
		scroll.add_child(content)

	func dress_page(_tint: String) -> void:
		pass

	func bar(parent: Node) -> HBoxContainer:
		var line := HBoxContainer.new()
		parent.add_child(line)
		return line

	func label(parent: Node, text: String, _size: int, _color: String) -> Label:
		var line := Label.new()
		line.text = text
		parent.add_child(line)
		return line

	func button(parent: Node, text: String, fn: Callable, _active: bool, _size: int) -> Button:
		var b := Button.new()
		b.text = text
		b.pressed.connect(fn)
		parent.add_child(b)
		return b

	func rebuild() -> void:
		for child: Node in content.get_children():
			content.remove_child(child)
			child.queue_free()
		menu.page(self)

	func press(text: String) -> bool:
		for b: Button in content.find_children("*", "Button", true, false):
			if b.text == text and not b.disabled:
				b.pressed.emit()
				return true
		return false


var checks := 0
var errors := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func check_book(sim: Sim) -> void:
	var book := sim.days.craft
	check(book.finish(sim) == -1 and book.entries.is_empty(), "空纸不能完成")
	check(book.set_option("kind", 1) and book.set_option("paper", 2) and book.set_option("frame", 3), "相框配色")
	check(book.set_option("photo", "27") and book.set_option("title", "河湾"), "相册编号与标题")
	check(not book.set_option("photo", "../1") and not book.set_option("title", "两\n行"), "非法编号和标题")
	var stroke := [Vector2i(64, 44), Vector2i(118, 72), Vector2i(180, 82)]
	check(book.stroke(stroke, 2, 1), "手绘")
	stroke.clear()
	check(book.draft.marks[0].points.size() == 3, "笔迹独立副本")
	for i in Craft.MOTIFS.size():
		check(book.stamp(i, Vector2i(56 + i * 62, 206), i, 1, i), "贴纸 %d" % i)
	var before := book.save()
	check(book.edit_mark(1, "turn", 3) and book.edit_mark(1, "position", Vector2i(164, 221)), "旋转与移动")
	check(book.undo() and book.undo() and book.save() == before, "连续撤回")
	check(book.redo() and book.redo() and book.draft.marks[1].turn == 3, "重做")
	check(book.remove_mark(2) and book.undo(), "删除后撤回")
	check(not book.stamp(0, Vector2i(-1, 0), 0) and not book.stroke([], 1), "越界和空笔迹")
	var photo := Image.create_empty(240, 140, false, Image.FORMAT_RGBA8)
	photo.fill(Color("44aabb"))
	var painted := Art.render(book.draft, photo)
	check(painted.get_size() == Craft.SIZE and painted.get_pixel(240, 160).is_equal_approx(Color("44aabb")), "相片居中")
	check(painted.get_pixel(0, 0).is_equal_approx(Color(Craft.FRAMES[3])), "相框颜色")
	var restored := Craft.new()
	check(restored.restore(bytes_to_var(var_to_bytes(book.save()))), "草稿读档")
	check(Art.render(restored.draft, photo).get_data() == painted.get_data(), "复原笔迹和贴纸")
	var id := book.finish(sim)
	check(id == 0 and book.draft == Craft.blank() and book.label(id) == "河湾 1号", "完成相框")
	check(book.display(sim, id, 0) and book.displayed(0) == id and book.market_items().is_empty(), "陈列独占")
	check(not book.gift(sim, id, 1) and not book.consign(sim, id), "陈列中不能送出或出售")
	check(book.stroke([Vector2i(100, 100), Vector2i(240, 132)], 1) and book.finish(sim) == 1, "手绘明信片")
	check(not book.display(sim, 1, 0) and book.display(sim, 1, 2), "拒绝占用同一格")
	sim.date += 1
	check(restored.restore(bytes_to_var(var_to_bytes(book.save()))), "跨日读档")
	sim.days.craft = restored
	check(restored.displayed(0) == 0 and restored.displayed(2) == 1 and restored.take_back(sim, 0), "收回装裱作品")
	check(not restored.gift(sim, 0, 0) and not restored.gift(sim, 0, 2) and not restored.gift(sim, 0, 3), "拒绝本人、睡眠或远处伙伴")
	check(restored.gift(sim, 0, 1) and restored.entry(0).owner == 1, "转赠改变归属")
	check(not restored.consign(sim, 0) and not restored.display(sim, 0, 1), "原作者权限失效")
	sim.selected = 1
	check(restored.consign(sim, 0) and restored.market_items() == [{"id": 0, "label": "河湾 1号", "remaining": 1, "whole": false}], "提交集市")
	check(not restored.sell(0, 2) and not restored.sell(0, 0) and restored.take_back(sim, 0), "数量异常和撤摊")
	check(restored.market_items().is_empty() and restored.consign(sim, 0), "再次寄售")
	var notes := sim.notes.size()
	check(restored.sell(0, 1) and not restored.sell(0, 1) and not restored.take_back(sim, 0), "只售一次")
	check(restored.market_items().is_empty() and restored.entry(0).owner == -1 and sim.notes.size() == notes, "扣除所有权，不写集市账")
	check(sim.days.diary.dates().size() == 2 and sim.days.diary.pages[20261227].lines[1].who == [0, 1], "家庭日记与赠送双方")
	var copy := restored.save()
	check(book.restore(copy) and book.save() == copy, "售出流水读档")
	for field in ["owner", "slot", "history", "design"]:
		var bad := copy.duplicate(true)
		match field:
			"owner": bad.entries[0].owner = 0
			"slot": bad.entries[1].slot = 4
			"history": bad.entries[0].history.pop_back()
			"design": bad.entries[1].design.marks[0].points[0] = Vector2i(-1, 0)
		check(not book.restore(bad) and book.save() == copy, "坏档原子拒绝 " + field)
	check(book.restore({}) and book.entries.is_empty() and book.draft == Craft.blank(), "旧档缺少手工册")


func check_panel() -> void:
	var game := Game.new()
	var rooms := Node3D.new()
	rooms.name = "Rooms"
	game.add_child(rooms)
	var upper := Node3D.new()
	upper.name = "Upper"
	rooms.add_child(upper)
	var art := Art.new()
	art.install(game)
	art.install(game)
	check(upper.get_child_count() == 1 and art.cards.size() == 3, "展架只安装一次")
	var ui := TestPanel.new(game)
	ui.rebuild()
	check(ui.press("下一张") and game.sim.days.craft.draft.photo == "27", "从家庭相册选择底图")
	var photo := Image.create_empty(160, 90, false, Image.FORMAT_RGBA8)
	photo.fill(Color("497f9a"))
	check(photo.save_png(game.photo_path("27")) == OK, "隔离测试照片")
	var picture := Art._photo(game, "27")
	check(picture != null and picture.get_size() == Vector2i(448, 252), "照片按原比例装裱")
	check(Art._photo(game, "28") == null and ui.press("取下照片"), "缺图回退和取下底图")
	check(ui.press("下一张"), "重新装入底图")
	check(ui.press("星星") and ui.press("金橙"), "菜单挑选图案和配色")
	var paper := ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	paper._down(Vector2(250, 150))
	paper._up(Vector2(250, 150))
	check(game.sim.days.craft.draft.marks.size() == 1, "点纸面落图案")
	check(ui.press("转 45°") and ui.press("预览"), "旋转、预览")
	var title := ui.content.find_children("*", "LineEdit", true, false).front() as LineEdit
	title.text_changed.emit("冬天的星星")
	check(game.sim.days.craft.save().draft.title == "冬天的星星", "标题随草稿保存")
	check(ui.press("完成作品") and game.sim.days.craft.entry(0).design.photo == "27", "相册作品完成")
	check(ui.press("第 1 格"), "挂上展架")
	art.update(game)
	check(art.cards[0].visible and not art.cards[1].visible and art.cards[0].material_override.albedo_texture != null, "实景作品")
	check(ui.press("从展架收回"), "菜单收回")
	art.update(game)
	check(not art.cards[0].visible, "实景移除")
	check(ui.press("交给周末集市") and ui.press("从集市收回") and ui.press("送给 Bobo"), "寄售与赠送入口")
	ui.phone = true
	check(ui.press("创作") and ui.press("画笔"), "手机宽页")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(600, 400)
	paper._down(Vector2(100, 120))
	paper._drag(Vector2(230, 270))
	paper._up(Vector2(240, 290))
	check(game.sim.days.craft.draft.marks[0].points.size() == 3 and ui.press("撤回"), "连续画线与撤回")
	ui.scroll.free()
	ui.badge.free()
	game.free()


## 创作台新增交互验收。标签末尾标注输入方式：【实发】pressed.emit、【调用】直接调方法、
## 【模拟】Pad._down/_drag/_up 触控模拟。
func check_bench() -> void:
	var game := Game.new()
	var rooms := Node3D.new()
	rooms.name = "Rooms"
	game.add_child(rooms)
	var upper := Node3D.new()
	upper.name = "Upper"
	rooms.add_child(upper)
	var art := Art.new()
	art.install(game)
	var ui := TestPanel.new(game)
	var book: Craft = game.sim.days.craft
	var photo := Image.create_empty(224, 126, false, Image.FORMAT_RGBA8)
	photo.fill(Color("4a7fb5"))
	check(photo.save_png(game.photo_path("27")) == OK, "隔离底图写入 【模拟】")
	ui.rebuild()
	check(ui.press("下一张"), "从相册选入底图 【实发】")
	var tools: Array = ["画笔"]
	for m: String in Craft.MOTIFS:
		tools.append(m)
	var icon_row: Array = ui.content.find_children("*", "Button", true, false).filter(
			func(b: Button): return b.text in tools)
	var vector := true
	for b: Button in icon_row:
		if b.get_child_count() == 0 or b.get_child(0).get("tool") == null:
			vector = false
	check(icon_row.size() == 7 and vector, "工具行七个矢量图标 【实发】")
	var ink_row: Array = ui.content.find_children("*", "Button", true, false).filter(
			func(b: Button): return b.text in Menu.COLORS)
	var swatched := true
	for b: Button in ink_row:
		if b.get_child_count() == 0 or b.get_child(0).get("swatch") == "":
			swatched = false
	check(ink_row.size() == 6 and swatched, "颜料行六块矢量色板 【实发】")
	var paper := ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.mouse_filter == Control.MOUSE_FILTER_STOP, "画笔态纸面可落笔 【实发】")
	check(ui.press("纸色与边框"), "展开纸框配色 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	var folded: Array = ui.content.find_children("*", "Button", true, false).filter(
			func(b: Button): return b.text in ["奶油", "冰蓝", "浅粉", "嫩绿", "胡桃", "松绿", "蜂蜜", "紫棕"])
	check(folded.size() == 8 and paper.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"展开八块色板且画纸收起输入 【实发】")
	check(ui.press("回到画笔") and ui.press("画笔"), "折叠配色回到画笔 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.mouse_filter == Control.MOUSE_FILTER_STOP, "折叠后画纸恢复输入 【实发】")
	paper._down(Vector2(150, 120))
	paper._drag(Vector2(190, 150))
	paper._drag(Vector2(236, 168))
	check(paper.points.size() == 3, "拖动中笔迹实时生长 【模拟】")
	paper._up(Vector2(240, 170))
	check(book.draft.marks.size() == 1 and book.draft.marks[0].ink == 0, "松手提交一笔墨蓝 【模拟】")
	check(bench_pixels(ui.content.find_child("CraftPaper", true, false) as Menu.Pad, book, Art._photo(game, "27")),
			"第 1 笔后预览纹理=全绘 【模拟】")
	check(ui.press("红莓"), "换选红莓 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	paper._down(Vector2(300, 120))
	paper._up(Vector2(304, 124))
	check(book.draft.marks[0].ink == 0 and book.draft.marks[1].ink == 1,
			"落笔后换色不改旧笔迹 【实发+模拟】")
	check(ui.press("金橙"), "再换金橙 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	paper._down(Vector2(60, 260))
	paper._drag(Vector2(96, 286))
	paper._up(Vector2(96, 286))
	check(book.draft.marks.size() == 3, "第三笔落账 【模拟】")
	check(bench_pixels(ui.content.find_child("CraftPaper", true, false) as Menu.Pad, book, Art._photo(game, "27")),
			"第 2 笔增量绘制仍=全绘 【模拟】")
	check(ui.press("星星"), "挑星星图章 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.pen == false and paper.motif == 2, "图章态关笔尖并带图案 【实发】")
	paper._down(Vector2(80, 80))
	paper._drag(Vector2(380, 240))
	check(paper.points.size() == 1 and paper.points[0] == Vector2i(380, 240),
			"按住拖动图章跟随 【模拟】")
	paper._up(Vector2(380, 240))
	check(book.draft.marks.size() == 4 and book.draft.marks[3].points[0] == Vector2i(380, 240),
			"纸内松手落章 【模拟】")
	check(bench_pixels(ui.content.find_child("CraftPaper", true, false) as Menu.Pad, book, Art._photo(game, "27")),
			"图章增量绘制=全绘 【模拟】")
	var marks_before: int = book.draft.marks.size()
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	paper._down(Vector2(120, 200))
	paper._drag(Vector2(560, 400))
	paper._up(Vector2(560, 400))
	check(book.draft.marks.size() == marks_before, "拖出纸面取消落章 【模拟】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	paper._down(Vector2(30, 30))
	paper._drag(Vector2(560, 400))
	paper._drag(Vector2(460, 280))
	paper._up(Vector2(460, 280))
	check(book.draft.marks.size() == marks_before + 1
			and book.draft.marks[4].points[0] == Vector2i(460, 280),
			"拖出又拖回按落点放章 【模拟】")
	check(ui.press("画笔"), "换回画笔 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	paper._down(Vector2.ZERO)
	paper._drag(Vector2(540, 380))
	paper._up(Vector2(540, 380))
	var edge: Dictionary = book.draft.marks.back()
	check(edge.points.front() == Vector2i.ZERO and edge.points.back() == Craft.SIZE - Vector2i.ONE,
			"对角笔画钳到纸边 【模拟】")
	check(bench_pixels(ui.content.find_child("CraftPaper", true, false) as Menu.Pad, book, Art._photo(game, "27")),
			"边缘笔迹预览=全绘 【模拟】")
	check(ui.press("调笔迹"), "进入调笔迹 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.mouse_filter == Control.MOUSE_FILTER_IGNORE and not paper.editing.is_empty()
			and paper.editing == book.draft.marks.back(), "调笔迹从末笔进入且纸面收输入 【实发】")
	check(paper.ink.is_equal_approx(Color(Craft.INKS[3])) and paper.width == 1,
			"进入载入末笔粗细颜色 【实发】")
	check(find_btn(ui, "移动") == null, "笔画无移动按钮 【实发】")
	check(ui.press("上一笔"), "上一笔切到图章笔 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.editing == book.draft.marks[4], "切到图章笔 【实发】")
	check(find_btn(ui, "移动") != null, "图章笔有移动按钮 【实发】")
	check(ui.press("转 45°"), "旋转当前图章 【实发】")
	check(book.draft.marks[4].turn == 1 and book.draft.marks[3].turn == 0, "旋转只改当前笔 【实发】")
	check(ui.press("雪白"), "调笔迹里改色 【实发】")
	check(book.draft.marks[4].ink == 5 and book.draft.marks[0].ink == 0, "改色只改当前笔 【实发】")
	check(ui.press("移动"), "进入移动当前图章 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.mouse_filter == Control.MOUSE_FILTER_STOP and paper.pen == false,
			"移动态纸面只收拖放 【实发】")
	paper._down(Vector2(160, 90))
	paper._drag(Vector2(200, 140))
	paper._up(Vector2(200, 140))
	check(book.draft.marks[4].points[0] == Vector2i(200, 140), "松手放到新位置 【模拟】")
	check(ui.press("调好了"), "退出调笔迹 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.mouse_filter == Control.MOUSE_FILTER_STOP, "退出后恢复画笔态 【实发】")
	check(bench_pixels(paper, book, Art._photo(game, "27")), "改动后全绘重印=全绘 【实发】")
	check(ui.press("调笔迹") and ui.press("删除"), "调笔迹里删除当前笔 【实发】")
	check(book.draft.marks.size() == 5, "删除落账 【实发】")
	check(ui.press("撤回"), "撤回删除 【实发】")
	check(book.draft.marks.size() == 6, "撤回恢复六笔 【实发】")
	check(ui.press("纸色与边框"), "展开配色 【实发】")
	check(ui.press("嫩绿"), "纸换嫩绿 【实发】")
	check(ui.press("蜂蜜"), "框换蜂蜜 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.texture.get_image().get_pixel(2, 2).is_equal_approx(Color(Craft.FRAMES[2])),
			"边线色立即上纹理 【实发】")
	check(ui.press("手工相框"), "换相框载体 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	check(paper.texture.get_image().get_pixel(11, 160).is_equal_approx(Color(Craft.FRAMES[2])),
			"木框加宽到 12px 【实发】")
	check(ui.press("回到画笔"), "折叠配色 【实发】")
	check(bench_pixels(ui.content.find_child("CraftPaper", true, false) as Menu.Pad, book, Art._photo(game, "27")),
			"换纸框载体后预览=全绘 【实发】")
	var swapped := Image.create_empty(300, 200, false, Image.FORMAT_RGBA8)
	swapped.fill(Color("a5443a"))
	check(swapped.save_png(game.photo_path("27")) == OK, "同编号改写底图 【模拟】")
	check(ui.press("下一张") and ui.press("上一张"), "经选图入口刷新底图 【实发】")
	paper = ui.content.find_child("CraftPaper", true, false) as Menu.Pad
	paper.size = Vector2(480, 320)
	var center: Color = paper.texture.get_image().get_pixel(240, 60)
	check(center.r > .5 and center.g < .5, "同编号新图整张重印 【实发】")
	check(bench_pixels(paper, book, Art._photo(game, "27")), "换图后预览=全绘 【模拟】")
	var before_undo: Dictionary = book.draft.duplicate(true)
	check(ui.press("撤回"), "撤回一步 【实发】")
	check(ui.press("重做") and book.draft == before_undo, "重做复原草稿 【实发】")
	check(ui.press("预览"), "进预览页 【实发】")
	var title := ui.content.find_children("*", "LineEdit", true, false).front() as LineEdit
	check(title != null and title.placeholder_text.contains("作品名称"), "标题输入在 【实发】")
	title.text_changed.emit("冬夜手工")
	check(book.draft.title == "冬夜手工", "标题随输入进草稿 【实发】")
	var reread := Craft.new()
	check(reread.restore(bytes_to_var(var_to_bytes(book.save())))
			and reread.draft.title == "冬夜手工"
			and reread.draft.marks.size() == book.draft.marks.size()
			and reread.draft.marks == book.draft.marks,
			"标题笔迹读回一致 【调用】")
	check(reread.draft.paper == 3 and reread.draft.frame == 2 and reread.draft.photo == "27"
			and reread.draft.kind == 1,
			"纸框载体与底图编号读回一致 【调用】")
	ui.scroll.free()
	ui.badge.free()
	game.free()


func find_btn(ui: TestPanel, word: String) -> Button:
	for b: Button in ui.content.find_children("*", "Button", true, false):
		if b.text == word:
			return b
	return null


func bench_pixels(paper: Menu.Pad, book: Craft, photo: Image) -> bool:
	## 预览纹理与 Art.render 全绘重印的首层像素逐字节比较。
	var want: Image = Art.render(book.draft, photo)
	var got := paper.texture.get_image()
	if got == null or got.get_size() != want.get_size():
		return false
	var da := got.get_data()
	var db := want.get_data()
	if da == db:
		return true
	for i in range(0, da.size(), 4):
		if da.slice(i, i + 4) != db.slice(i, i + 4):
			var px := i / 4
			print("DBG bench diff ", Vector2i(px % want.get_width(), px / want.get_width()), " got=", [da[i], da[i + 1], da[i + 2], da[i + 3]], " want=", [db[i], db[i + 1], db[i + 2], db[i + 3]])
			break
	return false



func check_market() -> void:
	var sim := Life.new([])
	if sim.days == null or sim.days.market == null or sim.days.mail == null:
		check(false, "正式生活账本依赖编译失败")
		return
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.date = 26
	sim.minutes = 12.0 * 60.0
	sim.actor().p = sim.days.Market.landing(0)
	var craft: Craft = sim.days.craft
	check(craft.set_option("title", "雪下的家"), "制作标题")
	check(craft.stamp(5, Vector2i(200, 160), 3) and craft.finish(sim) == 0 and craft.consign(sim, 0),
			"正式生活账本制作手作")
	var market = sim.days.market
	var price := 12
	var money: int = sim.bag.money
	check(market.open_stall(sim, 0) and market.list_good(sim, "c:0:0", price), "摊位上架")
	check(market.greet(sim) and market.pack(sim, "c:0:0"), "手作打包")
	check(not craft.take_back(sim, 0) and market.ticket == "c:0:0", "已打包时不能撤回作品")
	check(not market.checkout(sim, 0) and sim.bag.money == money and not craft.market_items().is_empty(),
			"找零错误保留货品")
	var cfg := ConfigFile.new()
	check(cfg.parse(sim.snapshot().encode_to_text()) == OK, "正式存档文本往返")
	var saved: Dictionary = cfg.get_value("life", "days")
	check(sim.days.restore(saved), "正式账本带待结算手作读档")
	market = sim.days.market
	check(market.checkout(sim, 8) and not market.checkout(sim, 8), "读档成交一次")
	check(sim.bag.money == money + price and market.revenue == price and market.sold == 1,
			"只有摊位入账")
	check(sim.days.craft.entry(0).state == Craft.SOLD and sim.days.craft.market_items().is_empty(), "作品售出")
	check(sim.days.restore(sim.days.save()) and sim.days.craft.entry(0).state == Craft.SOLD, "成交后读档")



func _initialize() -> void:
	var data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "/builds/verify/" in data:
		printerr("仅允许隔离的后台静音运行")
		quit(2)
		return
	print("ENV ", Engine.get_version_info().string, " ", DisplayServer.get_name(), " ", AudioServer.get_driver_name())
	check_book(Sim.new())
	check_panel()
	check_bench()
	check_market()
	print("FAMILY_CRAFT checks=", checks, " failed=", errors)
	quit(1 if errors else 0)
