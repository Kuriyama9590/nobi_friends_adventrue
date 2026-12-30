extends SceneTree
## 《第六个听众》独立验收（GLM-5.3 Flash 测试岗）。只写本文件。
## 无头：--headless --audio-driver Dummy，APPDATA 指向 game/builds/verify 下新目录。
## GPU：verify_render.ps1 的 snow_family_snow_book 专用入口（隔离桌面，
## APPDATA 落在 game/builds/verify/glm-days/snow-book/<新目录>/userdata）。
## 覆盖：无雪人无第三本、真实堆雪人解锁、独读/合读、首末页真实读者、
## 重读改分支不刷日记、换装回书签、旧日记听众、跨年、两个结尾、
## 坏书签拒读、v1/v2 存读、旧两本回归、插画不压文字。
## 触屏段：旧档续读按书签落页并标注接读页码，真实 UI 翻到末页用
## 「再从头读」卷回第 1 页后再拍起雾与星星窗，含换听众旧作、
## 窄横屏与前院、两雪球结尾。取景复核：读书时 ui.render 后用
## game._update_view(.05) 真实驱动至少 10 帧稳定，再拍独读/合读/
## 换书，几何断言读伴脸耳在书页或面板左侧，拍照与合书走动后
## 镜头偏移恢复。
## 取景几何：读伴脸耳距画面左缘留白、帽顶与脚下都入画、读伴整体
## 在书页或面板左侧；另以 Bobo+Banban、Yesbi+Bibi 两组真实共读
## 覆盖书架普通距离与翻页拉近、少动效与退出恢复。

const Life = preload("res://snow_street/life.tscn")
const Reading = preload("res://snow_street/family_reading.gd")
const Books = preload("res://snow_street/family_reading_books.gd")
const Wishes = preload("res://snow_street/snow_wishes.gd")

var game
var sim
var ui
var folder := ""
var rendered := false
var count := 0
var errors := 0
var photos := 0


func _initialize() -> void:
	rendered = DisplayServer.get_name() != "headless"
	var app := OS.get_environment("APPDATA").replace("\\", "/")
	if AudioServer.get_driver_name() != "Dummy" \
			or not "/builds/verify/" in OS.get_user_data_dir().replace("\\", "/"):
		quit(2)
		return
	if rendered:
		if not "/glm-days/snow-book/" in app \
				or not OS.get_user_data_dir().replace("\\", "/").begins_with(app):
			printerr("请使用 verify_render.ps1 -Test snow_family_snow_book 或无头隔离目录运行。")
			quit(2)
			return
		folder = app.get_base_dir() + "/"
	run.call_deferred()


func check(ok: bool, item: String) -> void:
	count += 1
	if not ok:
		errors += 1
		print("FAIL ", item)


func push(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and word in b.text:
			b.pressed.emit()
			return true
	check(false, "按钮未命中「" + word + "」")
	return false


func has_button(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and word in b.text:
			return true
	return false


func button_note(word: String) -> String:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and word in b.text:
			var note: Node = b.get_node_or_null("Summary")
			return note.text if note != null else ""
	return ""


func labels() -> String:
	var words := ""
	for l in ui.content.find_children("*", "Label", true, false):
		words += l.text + "\n"
	return words


func rd() -> Reading:
	return sim.days.furniture.reading


func kind_lines(day: int, kind: String) -> int:
	var book: Dictionary = sim.days.diary.pages.get(day, {})
	if book.is_empty():
		return 0
	var total := 0
	for line in book.lines:
		if line.kind == kind:
			total += 1
	return total


func readers_of(day: int, index: int) -> Array:
	var line: Dictionary = reading_line(day, index)
	return line.get("who", [])


func reading_line(day: int, index: int) -> Dictionary:
	var book: Dictionary = sim.days.diary.pages.get(day, {})
	if book.is_empty():
		return {}
	var hits: Array = book.lines.filter(func(l): return l.kind == "阅读")
	return hits[index] if index < hits.size() else {}


func wait_shelf(seconds: float) -> bool:
	for i in int(seconds / .05):
		sim.update(.05, Vector2.ZERO, true)
		if rd().step == Reading.Step.SHELF:
			game._update_view()
			ui.rebuild()
			return true
	return rd().step == Reading.Step.SHELF


func walk(place: String) -> void:
	ui.travel(place)
	for i in 2100:
		sim.update(.075, Vector2.ZERO, true)
		if sim.people.all(func(a): return a.tasks.is_empty()):
			break
	for i in 3:
		sim.update(.05, Vector2.ZERO, true)
	game._update_view()
	ui.render()


func instance(date: int) -> void:
	if game != null:
		game.free()
	game = Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim = game.sim
	ui = game.ui
	sim.days.tale.key = "end"
	sim.year = int(date / 10000)
	sim.month = int(date / 100 % 100)
	sim.date = date % 100
	sim.minutes = 770.
	game.tale.complete()
	sim.days.purse.unlock()
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false


func build_snowman(look: Array, remake: bool) -> bool:
	var rules = Wishes.new()
	rules.begin(sim, false, remake)
	if not remake:
		if not rules.roll(1.) or not rules.roll(1.) or not rules.stack():
			return false
	var bare: bool = look[2] < 0
	var reply: Dictionary = rules.commit(sim, look[0], look[1], 0 if bare else look[2], bare)
	if not reply.ok:
		return false
	sim.days.diary.record(sim, "玩雪", [0, 1, 2, 3, 4], Wishes.diary_line(look))
	return true


func enter_menu() -> bool:
	walk("冰箱")
	ui.show_page("")
	game._update_view()
	game.interact()
	check(game.near_name == "冰箱" and ui.page == "家庭厨房" and ui.kitchen_menu.screen == "冰箱",
			"走到大冰箱，主操作先看库存")
	ui.show_page("")
	if ui.page_motion and ui.page_motion.is_valid():
		ui.page_motion.custom_step(.5)
	ui.compact.pressed.emit()
	check(ui.expanded and ui.drawer.life_card.is_visible_in_tree(), "收起库存后能从菜单进入生活")
	ui.drawer.life_card.pressed.emit()
	if ui.page != "生活":
		check(false, "生活菜单打开生活页")
		return false
	push("小家的日常")
	if ui.page != "小家的日常":
		check(false, "进入小家的日常")
		return false
	push("家居布置")
	if ui.page != "家居布置":
		check(false, "进入家居布置")
		return false
	push("布置客厅")
	push("回到客厅")
	return true


func snap(tag: String) -> void:
	if not rendered:
		return
	if ui.visible:
		ui.render()
	for i in 3:
		await RenderingServer.frame_post_draw
	var pic: Image = root.get_texture().get_image()
	if pic == null or pic.is_empty():
		check(false, tag + " 空图")
		return
	if pic.save_png(folder + tag + ".png") != OK:
		check(false, tag + " 保存失败")
		return
	photos += 1


func check_picture(item: String) -> void:
	for i in 2:
		await process_frame
	var pic: Control = ui.content.find_child("SnowStory", true, false)
	check(pic != null and pic.is_visible_in_tree(), item + " 插画在场")
	if pic == null:
		return
	var box: Rect2 = pic.get_global_rect()
	check(box.size.y >= 1. and box.size.x >= 1., item + " 插画有实际尺寸")
	for l in ui.content.find_children("*", "Label", true, false):
		if not l.visible or l.text.is_empty():
			continue
		var text_rect: Rect2 = l.get_global_rect()
		if text_rect.size == Vector2.ZERO:
			continue
		check(not box.intersects(text_rect), item + " 插画不压「" + l.text.left(10) + "」")


func settle_view(frames: int) -> void:
	ui.render()
	var history: Array[float] = [game.camera.h_offset]
	for i: int in maxi(frames, 26):
		game._update_view(.05)
		await process_frame
		history.append(game.camera.h_offset)
	var moved: float = 0.
	for i: int in range(history.size() - 10, history.size()):
		moved = maxf(moved, absf(history[i] - history[i - 1]))
	check(moved < .01, "镜头稳定（末 10 帧最大位移 %.3f）" % moved)


func _visible_patch(img: Image, at: Vector2) -> bool:
	var lum: Array[float] = []
	for dx: int in range(-10, 11, 2):
		for dy: int in range(-10, 11, 2):
			var px: Color = img.get_pixel(
					clampi(int(at.x) + dx, 0, img.get_width() - 1),
					clampi(int(at.y) + dy, 0, img.get_height() - 1))
			lum.append(px.get_luminance())
	var mean: float = 0.
	for v: float in lum:
		mean += v
	mean /= lum.size()
	var spread: float = 0.
	for v: float in lum:
		spread += (v - mean) * (v - mean)
	return mean > .45 and sqrt(spread / lum.size()) > .04


func check_reading_view(item: String) -> void:
	check(rd().active(), item + " 仍在读书")
	check(absf(game.camera.h_offset) > .03, item + " 读书取景带横向偏移")
	var room = sim.days.furniture
	var pic: Control = ui.content.find_child("SnowStory", true, false)
	var left_x: float
	var what: String = "面板"
	if pic != null and pic.is_visible_in_tree():
		left_x = pic.get_global_transform_with_canvas().origin.x
		what = "书页"
	else:
		left_x = ui.panel.get_global_transform_with_canvas().origin.x
	var seats: Dictionary = {}
	for who: int in rd().readers:
		var slot: int = room.seated(sim, who)
		check(slot in [0, 1], item + " 读伴在沙发座")
		if slot in [0, 1]:
			seats[who] = slot
	if seats.size() != rd().readers.size():
		return
	var xs: Array[float] = []
	var view: Vector2 = game.get_viewport().get_visible_rect().size
	var shot: Image = null
	if rendered:
		await RenderingServer.frame_post_draw
		shot = root.get_texture().get_image()
		check(shot != null and not shot.is_empty(), item + " 取到实际画面")
	for who: int in rd().readers:
		var head: Vector3 = room.SEATS[seats[who]] + Vector3.UP * .52
		var at: Vector2 = game.camera.unproject_position(head)
		var top: Vector2 = game.camera.unproject_position(head + Vector3.UP * .22)
		var right: Vector3 = game.camera.global_basis.x
		var half_w: float = absf(game.camera.unproject_position(head + right * .13).x
				- game.camera.unproject_position(head - right * .13).x) * .5
		var ear: float = maxf(maxf(at.y - top.y, half_w), 10.)
		check(at.x - ear > 10., item + " 脸耳距画面左缘留白（%.0f px）" % (at.x - ear))
		check(top.y > 6., item + " 帽顶在画面内（y=%.0f）" % top.y)
		var foot_px: Vector2 = game.camera.unproject_position(
				room.SEATS[seats[who]] + Vector3.UP * .05)
		check(foot_px.y + 6. < view.y and foot_px.x > 6. and foot_px.x < view.x - 6.,
				item + " 脚下在画面内（%.0f, %.0f）" % [foot_px.x, foot_px.y])
		if shot != null:
			var hat: Vector2 = at + Vector2(0., -(at.y - top.y) * .6)
			# 窄横屏仍按逻辑画布排版，像素采样必须换到实际截图的分辨率。
			var scale_px := Vector2(shot.get_size()) / view
			var face_px := at * scale_px
			var hat_px := hat * scale_px
			check(_visible_patch(shot, face_px) or _visible_patch(shot, hat_px),
					item + " 读伴未被遮挡（脸 %.0f,%.0f 或帽 %.0f,%.0f）"
					% [face_px.x, face_px.y, hat_px.x, hat_px.y])
		check(at.x + ear < left_x, item + " 脸耳不压" + what
				+ "（头 x=%.0f 含耳 %.0f 左缘 %.0f）" % [at.x, at.x + ear, left_x])
		xs.append(at.x)
	if xs.size() == 2:
		check(absf(xs[0] - xs[1]) > 24., item + " 两位读伴左右分开（%.0f px）"
				% absf(xs[0] - xs[1]))


func summary() -> void:
	if game != null:
		game.free()
	if rendered:
		print("SNOW_BOOK_VIEW checks=", count, " photos=", photos, " failures=", errors)
	else:
		print("SNOW_BOOK ", count, " checks ", errors, " failures")
	quit(1 if errors > 0 else 0)


func run() -> void:
	# —— 档一：合读全流程（2026-12-25） ——
	instance(20261225)
	check(Books.PAGES[2] == Books.Snow.PAGES and Books.PAGES[2][0][0] == "是谁在敲窗",
			"第三本页表接的是雪人绘本")
	check(Books.TITLES == ["雪夜的末班车", "窗框里的相馆", "第六个听众"], "书名表未动旧两本")
	sim.date = 24
	sim.days.diary.record(sim, "玩雪", [0, 1, 2, 3, 4], Wishes.diary_line([2, 2, 1]))
	sim.date = 25
	check(Wishes.current(sim).is_empty() and not Books.Snow.available(sim),
			"旧日记不冒充当前雪人，未堆雪人前第三本不可读")
	check(not rd().new_story(sim), "无雪人时没有新书")
	if not build_snowman([0, 1, 1], false):
		print("ABORT 真实堆雪人未通过")
		summary()
		return
	check(Wishes.current(sim) == [0, 1, 1], "当前雪人造型入档")
	check(rd().new_story(sim), "堆过完整雪人后出现新书")
	if not enter_menu():
		summary()
		return
	check(button_note("和 Bibi 读绘本") == "新书 · 第六个听众", "沙发座邀请点名新书")
	push("和 Bibi 读绘本")
	check(rd().active() and rd().readers == [0, 2], "合读读者为 Nobi+Bibi")
	if not wait_shelf(12.):
		print("ABORT 合读入座超时")
		summary()
		return
	check(button_note("《第六个听众》") == "翻开", "新书在书架且提示翻开")
	await settle_view(26)
	await check_reading_view("合读书架取景")
	await snap("book-shelf")
	push("《第六个听众》")
	check(rd().step == Reading.Step.PAGE and rd().book == Books.SNOW and rd().leaf == 0,
			"翻开第六个听众第 1 页")
	check(rd().keepsake.get("place", "") == "前院", "当前雪人当第一位听众")
	await check_picture("第1页")
	check(labels().contains("窗外又凑过来一个圆脑袋"), "第 1 页正文在场")
	await settle_view(26)
	await check_reading_view("合读起雾第1页取景")
	await snap("snow-fog")
	push("擦个圆窗")
	check(rd().step == Reading.Step.REPLY, "首答进入回应页")
	check(kind_lines(20261225, "阅读") == 1, "首页首读记 1 行")
	check(readers_of(20261225, 0) == [0, 2], "日记只写真实读者")
	check(labels().contains("圆月亮"), "圆窗分支回应在场")
	await settle_view(26)
	await check_reading_view("合读圆窗回应取景")
	await snap("snow-round")
	push("翻到下一页")
	check(labels().contains("隔着圆窗"), "第 2 页正文带回圆窗分支")
	push("捧到窗边")
	check(kind_lines(20261225, "阅读") == 1, "中间页不记日记")
	push("翻到下一页")
	check(labels().contains("在窗台上"), "第 3 页正文带回窗台分支")
	push("请雪人讲")
	check(kind_lines(20261225, "阅读") == 2, "末页首读再记 1 行")
	var mark: Dictionary = rd().bookmarks[Books.SNOW]
	check(mark["choices"] == [0, 0, 0] and mark["last"] == 2 and mark["linked"],
			"书签记录三个分支选择")
	check(mark.get("snow", []) == [0, 1, 1], "书签绑定雪人造型")
	check(rd().save().get("version", 0) == 2, "含雪人书签存档升 v2")
	await snap("snow-end-dots")
	push("再从头读")
	check(labels().contains("上一次，书签停在「擦个圆窗」"), "重读显示上次书签")
	push("擦颗星星")
	check(kind_lines(20261225, "阅读") == 2, "重答首页不刷日记")
	check(labels().contains("胡萝卜鼻子"), "星星窗回应在场")
	await settle_view(26)
	await check_reading_view("合读星星窗取景")
	await snap("snow-star")
	ui.motion_off = true
	await settle_view(12)
	await check_reading_view("少动效星星窗取景")
	await snap("cam-duo-motion-off")
	ui.motion_off = false
	await settle_view(8)
	if rendered:
		await game.take_photo()
		check(not game.snapping and ui.visible, "拍照后界面恢复")
		await settle_view(10)
		await check_reading_view("拍照后取景恢复")
	push("翻到下一页")
	check(labels().contains("隔着星星窗"), "星星窗分支可区分")
	push("抱去前院")
	push("翻到下一页")
	check(labels().contains("在前院里"), "前院分支正文可区分")
	push("讲我们的故事")
	check(kind_lines(20261225, "阅读") == 2, "改末页答案不刷日记")
	check(rd().bookmarks[Books.SNOW]["choices"] == [1, 1, 1], "重读改写全部分支")
	await snap("snow-end-balls")
	push("换一本读")
	check(button_note("《第六个听众》") == "再读一次", "读完书架提示再读一次")
	if not build_snowman([1, 0, 0], true):
		print("ABORT 改装新雪人未通过")
		summary()
		return
	check(Wishes.current(sim) == [1, 0, 0], "换装后当前雪人更新")
	check(kind_lines(20261225, "玩雪") == 2, "两代雪人都有玩雪日记")
	push("《第六个听众》")
	check(rd().keepsake.get("place", "") == "书签", "重开自动回到书签雪人")
	var folks: Array = Books.Snow.listeners(sim, rd().bookmarks[Books.SNOW]["snow"])
	check(folks.size() == 3, "听众含前院、书签与旧日记")
	check(folks[2].get("place", "") == "2026.12.24", "旧日记按日期入听众")
	push("换一只雪人")
	check(rd().keepsake.get("place", "") == "2026.12.24", "换听众轮到旧日记")
	push("擦个圆窗")
	check(kind_lines(20261225, "阅读") == 2, "旧听众重答仍不刷日记")
	push("换一本读")
	push("《第六个听众》")
	check(rd().keepsake.get("place", "") == "书签",
			"重开自动回到书签位（鹿角帽已解锁）")
	push("换一本读")
	push("合上绘本")
	check(not rd().active() and sim.people[0].tasks.is_empty() and sim.people[2].tasks.is_empty(),
			"合书后座位任务收回")
	if not (sim.people[0].tasks.is_empty() and sim.people[2].tasks.is_empty()):
		print("DIAG active=", rd().active(), " msg=", sim.days.furniture.message,
				" t0=", sim.people[0].tasks, " t2=", sim.people[2].tasks,
				" zone0=", sim.people[0].zone, " zone2=", sim.people[2].zone,
				" seat0=", sim.days.furniture.seated(sim, 0),
				" seat2=", sim.days.furniture.seated(sim, 2))
	# —— 桌面机位收齐后，切横屏触控：旧档续读，真实 UI 读回第 1 页再拍窗形 ——
	ui.phone = true
	if ui.touch.drawer == null:
		ui.touch.install(ui)
	if not enter_menu():
		summary()
		return
	push("和 Bibi 读绘本")
	if not wait_shelf(12.):
		print("ABORT 触控入座超时")
		summary()
		return
	var resume: int = rd().next_leaf(Books.SNOW)
	check(resume == 1, "旧书签推算续读落点为第 2 页")
	check(button_note("《第六个听众》") == "接读第 2 页", "触屏书架标注接读第 2 页")
	await settle_view(12)
	await check_reading_view("触屏书架取景")
	await snap("book-shelf-phone")
	push("《第六个听众》")
	check(rd().step == Reading.Step.PAGE and rd().leaf == resume, "触屏续读落在书签后一页")
	check(labels().contains("《第六个听众》　·　第 2 页"), "触屏续读页标题为第 2 页")
	check(rd().keepsake.get("place", "") == "书签", "触屏续读听众是书签上的旧作")
	check(has_button("换一只雪人") and has_button("换一本读"), "触屏续读页按键齐全")
	check(labels().contains("隔着圆窗"), "触屏续读正文按书签圆窗分支")
	await check_picture("触屏续读第2页")
	var round_pic: Control = ui.content.find_child("SnowStory", true, false)
	check(round_pic != null and round_pic.opening == 0, "触屏续读第 2 页仍是圆窗旧分支")
	await settle_view(12)
	await check_reading_view("触屏续读取景")
	await snap("snow-resume-phone")
	print("DIAG touch resume leaf=", rd().leaf, " keepsake=", rd().keepsake.get("place", ""),
			" mark=", rd().bookmarks[Books.SNOW])
	push("换一只雪人")
	check(rd().keepsake.get("place", "") == "2026.12.25", "触屏换听众到 12.25 旧日记作")
	check(labels().contains("2026.12.25"), "触屏页显示旧作来历")
	push("换一只雪人")
	check(rd().keepsake.get("place", "") == "前院", "触屏换听众到前院新作")
	push("换一只雪人")
	check(rd().keepsake.get("place", "") == "书签", "触屏换听众回书签旧作")
	push("抱去前院")
	check(rd().step == Reading.Step.REPLY, "触屏接读页可作答")
	push("翻到下一页")
	check(rd().step == Reading.Step.PAGE and rd().leaf == 2, "触屏翻到末页")
	push("讲我们的故事")
	check(rd().step == Reading.Step.REPLY and rd().leaf == 2, "触屏末页可作答")
	push("再从头读")
	check(rd().step == Reading.Step.PAGE and rd().leaf == 0, "再从头读回到第 1 页")
	check(rd().keepsake.get("place", "") == "书签", "从头读仍带书签旧作")
	check(labels().contains("上一次，书签停在「擦个圆窗」"), "触屏重读显示上次书签")
	await check_picture("触屏第1页")
	var fog_pic: Control = ui.content.find_child("SnowStory", true, false)
	check(fog_pic != null and fog_pic.opening == -1, "触屏起雾窗不提前揭示")
	await settle_view(12)
	await check_reading_view("触屏起雾第1页取景")
	await snap("snow-fog-phone")
	push("擦颗星星")
	check(rd().step == Reading.Step.REPLY, "触屏首答进入回应页")
	check(labels().contains("胡萝卜鼻子"), "触屏星星窗回应在场")
	var star_pic: Control = ui.content.find_child("SnowStory", true, false)
	check(star_pic != null and star_pic.opening == 1, "触屏星星窗成形")
	check(labels().contains("《第六个听众》　·　第 1 页"), "触屏星星窗在第 1 页")
	await settle_view(12)
	await check_reading_view("触屏星星窗取景")
	await snap("snow-star-phone")
	root.size = Vector2i(960, 440)
	for i in 4:
		await process_frame
	await settle_view(12)
	await check_reading_view("窄横屏星星窗取景")
	await check_picture("窄横屏第1页")
	await snap("snow-star-narrow")
	root.size = Vector2i(1280, 800)
	for i in 4:
		await process_frame
	await settle_view(6)
	push("翻到下一页")
	check(labels().contains("隔着星星窗"), "触屏第 2 页正文带回星星窗")
	push("抱去前院")
	push("翻到下一页")
	check(labels().contains("在前院里"), "触屏前院页正文在场")
	var yard_pic: Control = ui.content.find_child("SnowStory", true, false)
	check(yard_pic != null and yard_pic.outside, "触屏前院页在屋外")
	await settle_view(12)
	await check_reading_view("触屏前院页取景")
	await snap("snow-yard-phone")
	push("讲我们的故事")
	var balls_pic: Control = ui.content.find_child("SnowStory", true, false)
	check(balls_pic != null and balls_pic.ending == 1, "触屏两雪球结尾成形")
	await snap("snow-end-balls-phone")
	check(kind_lines(20261225, "阅读") == 2, "触屏重播不刷日记")
	push("合上绘本")
	check(not rd().active(), "触屏合上绘本")
	walk("冰箱")
	print("DIAG touch walked page=", ui.page, " active=", rd().active(),
			" seat=", sim.days.furniture.seated(sim, sim.selected),
			" zone=", sim.actor().zone, " h=", game.camera.h_offset)
	await settle_view(26)
	print("DIAG touch close h=", game.camera.h_offset)
	check(absf(game.camera.h_offset) < .02, "触屏合书走动后镜头偏移恢复")
	ui.phone = false
	ui.touch.restore()

	# —— 档二：独读 + 跨年 + 存读与坏书签 ——
	instance(20261231)
	check(not Books.Snow.available(sim), "新档仍需先堆雪人")
	if not build_snowman([0, 1, 1], false):
		print("ABORT 档二堆雪人未通过")
		summary()
		return
	if not enter_menu():
		summary()
		return
	push("换个读伴")
	check(has_button("自己读绘本"), "读伴页可自读")
	push("自己读绘本")
	check(rd().active() and rd().readers == [0], "独读读者只有自己")
	if not wait_shelf(12.):
		print("ABORT 独读入座超时")
		summary()
		return
	await settle_view(26)
	await check_reading_view("独读书架取景")
	await snap("cam-solo-shelf")
	push("《第六个听众》")
	await settle_view(26)
	await check_reading_view("独读起雾第1页取景")
	await snap("cam-solo-fog")
	push("擦颗星星")
	check(kind_lines(20261231, "阅读") == 1, "独读首页记在 12-31")
	check(readers_of(20261231, 0) == [0], "独读日记只有自己")
	push("翻到下一页")
	push("抱去前院")
	sim.year = 2027
	sim.month = 1
	sim.date = 1
	push("翻到下一页")
	check(labels().contains("在前院里"), "跨年后书签分支保持")
	push("请雪人讲")
	check(kind_lines(20270101, "阅读") == 1, "跨年末页记在 2027-01-01")
	check(kind_lines(20261231, "阅读") == 1, "跨年前首行留在原日期")
	push("合上绘本")
	var data: Dictionary = rd().save()
	check(data["version"] == 2 and data["books"].has(Books.SNOW), "独读存档为 v2")
	check(rd().restore(data), "存档读回通过")
	var bad_mark: Dictionary = data["books"][Books.SNOW].duplicate()
	bad_mark.erase("snow")
	check(not rd().restore({"version": 2, "books": {Books.SNOW: bad_mark}}), "缺 snow 字段拒读")
	bad_mark = data["books"][Books.SNOW].duplicate()
	bad_mark["linked"] = false
	check(not rd().restore({"version": 2, "books": {Books.SNOW: bad_mark}}),
			"雪人书签 linked 必须为真")
	bad_mark = data["books"][Books.SNOW].duplicate()
	bad_mark["snow"] = "坏"
	check(not rd().restore({"version": 2, "books": {Books.SNOW: bad_mark}}), "坏造型拒读")
	bad_mark = data["books"][Books.SNOW].duplicate()
	bad_mark["choices"] = []
	check(not rd().restore({"version": 2, "books": {Books.SNOW: bad_mark}}), "空选择拒读")
	bad_mark = data["books"][Books.SNOW].duplicate()
	bad_mark["choices"] = [0, 0, 0, 0]
	check(not rd().restore({"version": 2, "books": {Books.SNOW: bad_mark}}), "超出页数拒读")
	bad_mark = data["books"][Books.SNOW].duplicate()
	bad_mark["choices"] = [0, 2]
	check(not rd().restore({"version": 2, "books": {Books.SNOW: bad_mark}}), "非 0/1 选择拒读")
	check(not rd().restore({"version": 1, "books": {Books.SNOW: data["books"][Books.SNOW]}}),
			"含雪人书签的 v1 拒读")
	check(not rd().restore({"version": 2, "books": {5: data["books"][Books.SNOW]}}),
			"未知书号拒读")
	check(rd().bookmarks.has(Books.SNOW), "拒读后原书签保留")
	var v1: Dictionary = {"version": 1, "books": {Books.TRAIN: {"choices": [0, 1], "last": 1, "linked": true}}}
	check(rd().restore(v1), "旧版两本存档照常读回")
	check(rd().next_leaf(Books.TRAIN) == 2 and not rd().bookmarks.has(Books.SNOW),
			"读了两页的旧档回卷到第 3 页且新书重新可开")
	var v1b: Dictionary = {"version": 1, "books": {Books.TRAIN: {"choices": [0], "last": 0, "linked": false}}}
	check(rd().restore(v1b) and rd().next_leaf(Books.TRAIN) == 1,
			"未读完的旧档接读下一页")
	check(rd().restore(data), "读回真实 v2 档")
	data["books"][Books.TRAIN] = {"choices": [0], "last": 0, "linked": false}
	check(rd().restore(data), "双书签 v2 档读回通过")
	if not enter_menu():
		summary()
		return
	push("和 Bibi 读绘本")
	if not wait_shelf(12.):
		print("ABORT 档二复坐超时")
		summary()
		return
	push("《雪夜的末班车》")
	check(rd().leaf == 1, "旧书接读第 2 页不受新书影响")
	check(labels().contains("隧道里的声音"), "旧书正文未动")
	check(not rd().bookmarks[Books.TRAIN].has("snow"), "旧书签没有雪人字段")
	await settle_view(26)
	await check_reading_view("换旧书取景")
	await snap("cam-solo-train")
	push("换一本读")
	check(rd().step == Reading.Step.SHELF, "旧书回到书架再收")
	push("合上绘本")
	check(not rd().active(), "旧书合上")
	await settle_view(12)
	walk("冰箱")
	print("DIAG solo walked page=", ui.page, " active=", rd().active(),
			" seat=", sim.days.furniture.seated(sim, sim.selected),
			" zone=", sim.actor().zone, " h=", game.camera.h_offset)
	await settle_view(26)
	print("DIAG solo close h=", game.camera.h_offset)
	check(absf(game.camera.h_offset) < .02, "合书走动后镜头偏移恢复")
	await snap("cam-after-close")

	# —— 档三：无雪人时全书不可见 ——
	instance(20261226)
	check(not Books.Snow.available(sim) and not rd().new_story(sim), "无雪人新档无新书")
	if not enter_menu():
		summary()
		return
	check(button_note("和 Bibi 读绘本") == "双人沙发", "无新书时座邀不点名")
	push("和 Bibi 读绘本")
	if not wait_shelf(12.):
		print("ABORT 档三入座超时")
		summary()
		return
	check(has_button("《雪夜的末班车》") and has_button("窗框里的相馆")
			and not has_button("第六个听众"), "书架只摆旧两本")
	check(labels().contains("在沙发上挑一本绘本"), "书架标题正常")
	check(not rd().open_book(sim, Books.SNOW), "直开第三本被拒")
	push("合上绘本")
	check(kind_lines(20261226, "阅读") == 0, "未读不写日记")
	# —— 档四/五：Bobo+Banban、Yesbi+Bibi 两组真实共读取景 ——
	for pair: Array in [[1, 3], [4, 2]]:
		instance(20261227)
		if not build_snowman([0, 1, 1], false):
			print("ABORT 共读档堆雪人未通过 pair=", pair)
			summary()
			return
		sim.selected = pair[0]
		if not enter_menu():
			summary()
			return
		print("DIAG pair=", pair, " companions=", rd().companions(sim),
				" zones=", [sim.people[0].zone, sim.people[1].zone, sim.people[2].zone,
				sim.people[3].zone, sim.people[4].zone],
				" tasks=", [sim.people[0].tasks.size(), sim.people[1].tasks.size(),
				sim.people[2].tasks.size(), sim.people[3].tasks.size(),
				sim.people[4].tasks.size()])
		push("换个读伴")
		push("和 %s 一起读" % sim.HEROES[pair[1]])
		check(rd().active() and rd().readers == [pair[0], pair[1]], "共读组合真实入座")
		if not wait_shelf(12.):
			print("ABORT 共读入座超时 pair=", pair)
			summary()
			return
		await settle_view(26)
		await check_reading_view("共读书架取景")
		await snap("cam-pair%d-shelf" % pair[0])
		push("《第六个听众》")
		check(rd().leaf == 0 and rd().keepsake.get("place", "") == "前院", "共读从第 1 页起读")
		await settle_view(26)
		await check_reading_view("共读起雾第1页取景")
		await snap("cam-pair%d-fog" % pair[0])
		push("擦颗星星")
		check(rd().step == Reading.Step.REPLY, "共读首答回应")
		await settle_view(26)
		await check_reading_view("共读星星窗取景")
		await snap("cam-pair%d-star" % pair[0])
		ui.motion_off = true
		await settle_view(12)
		await check_reading_view("共读少动效取景")
		await snap("cam-pair%d-motion-off" % pair[0])
		ui.motion_off = false
		await settle_view(8)
		push("合上绘本")
		check(not rd().active(), "共读合上绘本")
		walk("冰箱")
		await settle_view(26)
		check(absf(game.camera.h_offset) < .02, "共读合书走动后镜头偏移恢复")
		await snap("cam-pair%d-after-close" % pair[0])
	summary()
