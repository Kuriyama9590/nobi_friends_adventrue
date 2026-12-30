extends SceneTree
## 阅读角独立验收（GLM-5.3 Flash 测试岗）：真实入口、双人与独自、玩偶与留影、
## 四种中断、跨日、存读续页、坏档拒绝、日记有界不刷钱、家具买入/撤销/移动、
## 全员落座与合奏接拍共存。只写本文件；磁盘存档全部落在隔离的 user://
## （运行器已把 APPDATA/LOCALAPPDATA 指向 game/builds/verify/glm-reading）。

const Life = preload("res://snow_street/life.tscn")
const Sim = preload("res://snow_street/life_state.gd")
const Furniture = preload("res://snow_street/family_furniture.gd")
const Reading = preload("res://snow_street/family_reading.gd")
const Books = preload("res://snow_street/family_reading_books.gd")
const Plush = preload("res://snow_street/plush_home.gd")
const DAY1 := 20261225
const DAY2 := 20261226
const FILE := "user://snow-family-reading.cfg"
const FILE2 := "user://snow-family-reading-walk.cfg"

var game
var sim
var ui
var count := 0
var errors := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "/builds/verify/" in OS.get_user_data_dir().replace("\\", "/"):
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, item: String) -> void:
	count += 1
	if not ok:
		errors += 1
		if errors <= 25:
			print("FAIL ", item)


func bail(item: String) -> void:
	errors += 1
	print("ABORT ", item)
	print("SNOW_FAMILY_READING ", count, " checks ", errors, " failures")
	if game != null:
		game.free()
	quit(1)


func push(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and word in b.text:
			b.pressed.emit()
			return true
	return false


func has_button(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and word in b.text:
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


func room() -> Furniture:
	return sim.days.furniture


func kind_lines(day: int, kind: String) -> int:
	var book: Dictionary = sim.days.diary.pages.get(day, {})
	if book.is_empty():
		return 0
	var total := 0
	for line in book.lines:
		if line.kind == kind:
			total += 1
	return total


func settle(seconds: float) -> void:
	for i in int(seconds / .05):
		sim.update(.05, Vector2.ZERO, true)


func wait_shelf(seconds: float) -> bool:
	return wait_shelf_ex(seconds, false)


func wait_shelf_ex(seconds: float, _watch: bool) -> bool:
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
	var goal: Array = sim.Plan.PLACES[place]
	check(sim.actor().zone == goal[0] and sim.actor().p.distance_to(Vector2(goal[1], goal[2])) < .15,
			"实走 " + place)


func open_page() -> void:
	ui.show_page("")
	game._update_view()
	game.interact()
	if game.near_name=="冰箱":
		check(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="冰箱","大冰箱打开库存页")
		ui.show_page("")
		if ui.page_motion and ui.page_motion.is_valid():ui.page_motion.custom_step(.5)
		ui.compact.pressed.emit()
		check(ui.expanded and ui.drawer.life_card.is_visible_in_tree(),"收起库存后能从菜单进生活")
		ui.drawer.life_card.pressed.emit()
	# 读完后座位就在电视前。互动键可以选择滑雪，仍可从菜单回到生活页。
	if game.lounge.spot(sim.actor()) == "电视机":
		check(ui.page=="电视机" and push("滑雪 · 雪夜下山"),"电视主动选滑雪")
		check(game.skiing.visible and game.skiing.stage == "choose", "沙发前互动打开滑雪选角")
		game.skiing.back()
		check(not game.skiing.visible and ui.visible and ui.page == "", "退出滑雪回到沙发")
		if ui.page_motion and ui.page_motion.is_valid():ui.page_motion.custom_step(.5)
		ui.compact.pressed.emit()
		check(ui.expanded and ui.drawer.life_card.is_visible_in_tree(), "沙发能打开生活菜单")
		ui.drawer.life_card.pressed.emit()
	if ui.page != "生活":
		check(false, "interact 打开生活页")
		bail("开窗被其他互动接管")
		return
	var daily_ok: bool = push("小家的日常")
	if not daily_ok or ui.page != "小家的日常":
		check(false, "进入小家的日常")
		bail("小家的日常入口失败")
		return
	var decor_ok: bool = push("家居布置")
	if not decor_ok or ui.page != "家居布置":
		check(false, "在家页进入家居布置")
		bail("家居布置入口失败")
		return
	ui.rebuild()


func mark_ok(mark: Dictionary, choices: Array, last: int, linked: bool, item: String) -> void:
	var same: bool = true
	if mark["choices"].size() != choices.size():
		same = false
	else:
		for i in choices.size():
			if mark["choices"][i] != choices[i]:
				same = false
	check(same and mark["last"] == last and mark["linked"] == linked, item)


func run() -> void:
	game = Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim = game.sim
	ui = game.ui
	sim.days.tale.key = "end"
	sim.year = 2026
	sim.month = 12
	sim.date = 25
	sim.minutes = 770.
	game.tale.complete()
	sim.days.purse.unlock()
	sim.days.purse.coins = 40
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
	check(sim.days.photos.is_empty(), "开局相册为空")
	check(sim.days.duet.state == "" and sim.days.duet.pairs.is_empty(), "开局无接拍记录")
	# 合奏线：首曲记在 25 日，接拍邀请按设计次日（26 日）才发出。
	check(sim.days.duet.remember(sim, 3, 4, "双鼓舞台", 1, 0, true)
			and sim.days.duet.state == "waiting", "双鼓首曲入档等待接拍")
	check(rd().bookmarks.is_empty() and not rd().active(), "开局无书签")
	# 玩偶数据：雪兔上矮柜，蜂蜜熊只留在家中收藏。
	sim.arcade["plush_0"] = 1
	sim.arcade["plush_1"] = 2
	check(Plush.put(sim.arcade, 10, 0), "雪兔放上客厅矮柜")
	var toys: Array = Books.toys(sim, game.arcade.TOYS)
	check(toys.size() == 2 and toys[0]["id"] == 0 and toys[0]["place"] == "客厅矮柜",
			"矮柜玩偶排第一")
	check(toys[1]["id"] == 1 and toys[1]["place"] == "玩偶收藏", "收藏里的玩偶也能当乘客")
	check(not Books.cabinet_book(sim), "矮柜还没有绘本摆件")

	walk("客厅")
	if errors > 0:
		bail("开场准备未通过")
		return

	# 客厅点位在圣诞小剧场吸附圈内：开窗先演「一起看书」，退出后才能继续开窗。
	game.interact()
	var eve_took: bool = game.eve.active
	check(eve_took or ui.page == "生活", "客厅开窗进小剧场或生活页")
	if eve_took:
		check(ui.page == "", "小剧场接管时不留页面")
		game.eve.leave()
		check(not game.eve.active and ui.page == "", "小剧场退出后回到客厅")
	if errors > 0:
		bail("客厅开窗行为不符")
		return

	# —— 真实流程：生活 → 小家的日常 → 在家 → 家居布置 ——
	walk("冰箱")
	if errors > 0:
		bail("实走 冰箱失败")
		return
	open_page()
	if errors > 0:
		bail("家居布置入口失败")
		return
	check(ui.page == "家居布置" and has_button("布置客厅"), "家居布置主页含布置客厅")
	push("布置客厅")
	check(has_button("摆绘本和玩偶"), "布置客厅段含摆绘本和玩偶")
	push("回到客厅")
	check(has_button("和 Bibi 读绘本") and button_note("和 Bibi 读绘本") == "双人沙发",
			"Bibi 发起双人读")
	check(has_button("换个读伴") and has_button("布置客厅") and has_button("坐下歇歇"),
			"客厅页兼顾读伴与布置")

	# —— 双人 + 真玩偶：读完《雪夜的末班车》 ——
	push("和 Bibi 读绘本")
	check(rd().active() and rd().step == Reading.Step.WALK and rd().readers.size() == 2,
			"接受邀请，两人排队入座")
	check(rd().readers.size() == 2 and rd().readers[0] == 0 and rd().readers[1] == 2,
			"读伴是 Bibi")
	if not rd().active() or rd().readers.size() != 2:
		bail("双人应约失败")
		return
	check(sim.people[0].tasks.size() == 1 and sim.people[0].tasks[0]["item"] == "家居落座",
			"主角落座任务已排")
	check(sim.people[2].tasks.size() == 1 and sim.people[2].tasks[0]["item"] == "家居落座",
			"Bibi 落座任务已排")
	check(has_button("先不读了"), "行走中可以反悔")
	if not wait_shelf(12.):
		bail("双人入座超时")
		return
	check(button_note("《雪夜的末班车》") == "翻开", "新书签提示翻开")
	check(button_note("《窗框里的相馆》") == "翻开", "第二本也是新书")
	check(labels().contains("在沙发上挑一本绘本"), "无摆件时的书架标题")
	push("《雪夜的末班车》")
	check(rd().step == Reading.Step.PAGE and rd().book == Books.TRAIN and rd().leaf == 0,
			"翻开末班车第 1 页")
	var page_text := labels()
	check(page_text.contains("雪兔") and page_text.contains("客厅矮柜"), "真玩偶进故事")
	check(has_button("换个乘客"), "两件玩偶可换乘客")
	push("换个乘客")
	page_text = labels()
	check(page_text.contains("蜂蜜熊") and page_text.contains("玩偶收藏"), "换乘客切到收藏")
	push("挤到窗边")
	check(rd().step == Reading.Step.REPLY and rd().bookmarks[Books.TRAIN]["linked"],
			"首答记下玩偶之缘")
	check(kind_lines(DAY1, "阅读") == 1, "日记记 1 行")
	push("翻到下一页")
	check(rd().leaf == 1, "翻到第 2 页")
	push("屏住呼吸听")
	check(kind_lines(DAY1, "阅读") == 1, "中间页不记日记")
	push("翻到下一页")
	check(rd().leaf == 2, "翻到第 3 页")
	push("踩着脚印走")
	check(kind_lines(DAY1, "阅读") == 2, "末页再记 1 行")
	mark_ok(rd().bookmarks[Books.TRAIN], [0, 1, 1], 2, true, "末班车书签完整")
	push("合上绘本")
	check(not rd().active(), "读完主动合上")
	check(sim.people[0].tasks.is_empty() and sim.people[2].tasks.is_empty(), "合上后座位任务收回")

	# —— 中断一：排队阶段主动反悔 ——
	ui.rebuild()
	push("和 Bibi 读绘本")
	check(rd().step == Reading.Step.WALK and rd().readers.size() == 2, "再次应约")
	push("先不读了")
	check(not rd().active() and sim.people[0].tasks.is_empty() and sim.people[2].tasks.is_empty(),
			"排队阶段反悔干净")

	# —— 中断二：外力清走伙伴任务 ——
	ui.rebuild()
	push("和 Bibi 读绘本")
	check(rd().active() and rd().readers.size() == 2, "第三次应约")
	sim.clear(2)
	settle(.3)
	check(not rd().active(), "伙伴任务被清后阅读收场")
	check(sim.people[0].tasks.is_empty() and sim.people[2].tasks.is_empty(), "外力中断无残留任务")

	# —— 中断三：独自读卡住超过 30 秒（人为定住不落座） ——
	ui.rebuild()
	push("换个读伴")
	check(has_button("自己读绘本") and has_button("和 Bibi 一起读"), "读伴页可自读")
	push("自己读绘本")
	check(rd().active() and rd().readers.size() == 1, "独自开始")
	var started: float = sim.time
	for i in 330:
		if not rd().active():
			break
		sim.people[0].remaining = 4.
		sim.people[0].p = Vector2(6, 1.18)
		sim.update(.1, Vector2.ZERO, true)
	check(not rd().active() and sim.time - started > 30., "停留 30 秒后自动合书")
	check(room().message == "先把书合上吧，下次从书签接着读。", "提示下次接读书签")
	check(sim.people[0].tasks.is_empty(), "超时后任务收回")

	# —— 中断四：翻走页面即合书 ——
	ui.rebuild()
	push("和 Bibi 读绘本")
	if not rd().active() or rd().readers.size() != 2:
		bail("第四次应约失败")
		return
	if not wait_shelf_ex(12., true):
		bail("第四次入座超时")
		return
	push("《雪夜的末班车》")
	check(rd().step == Reading.Step.PAGE, "翻到待选页")
	ui.show_page("")
	game._update_view()
	check(not rd().active(), "离开家居布置页即收场")
	check(room().section == "" and room().preview.is_empty(), "页面状态一并复位")

	# —— 独自读《窗框里的相馆》：无留影，读到一半存档再续 ——
	open_page()
	if errors > 0:
		bail("独自轮入口失败")
		return
	push("换个读伴")
	push("自己读绘本")
	if not rd().active() or rd().readers.size() != 1:
		bail("独自应约失败")
		return
	if not wait_shelf(12.):
		bail("独自入座超时")
		return
	check(Books.photos(sim).is_empty(), "还没有留影")
	push("《窗框里的相馆》")
	check(rd().book == Books.WINDOW and rd().leaf == 0, "翻开相馆")
	check(labels().contains("想一个地方"), "无留影时的开场语")
	check(not has_button("换张留影"), "没有留影可换")
	push("往窗角看")
	check(kind_lines(DAY1, "阅读") == 3, "相馆首页记 1 行")
	check(not rd().bookmarks[Books.WINDOW]["linked"], "无收藏不记缘")
	var saved_furniture: Dictionary = room().save()
	check(sim.save_at(FILE) and sim.read_at(FILE), "答到一半存读")
	check(not rd().active(), "当次阅读不进存档")
	check(room().save() == saved_furniture, "书签与布置原样恢复")
	check(rd().bookmarks.has(Books.WINDOW) and rd().bookmarks[Books.WINDOW]["last"] == 0,
			"首页书签在档")
	var marks_copy := Reading.new()
	check(marks_copy.restore(saved_furniture["reading"])
			and marks_copy.save() == saved_furniture["reading"], "书签档独立读回")
	ui.rebuild()
	# 读档只带书签，当次翻页不保留；重新应约入座后书架按书签提示接读。
	push("换个读伴")
	push("自己读绘本")
	if not rd().active() or rd().readers.size() != 1:
		bail("续读应约失败")
		return
	if not wait_shelf(12.):
		bail("续读入座超时")
		return
	check(button_note("《窗框里的相馆》") == "接读第 2 页", "书架提示接读第 2 页")
	push("《窗框里的相馆》")
	check(rd().leaf == 1, "书签续到第 2 页")
	push("把窗框抬起来")
	check(kind_lines(DAY1, "阅读") == 3, "续读中间页不记")
	push("翻到下一页")
	push("写给拍照的人")
	check(kind_lines(DAY1, "阅读") == 4, "末页记满相馆")
	mark_ok(rd().bookmarks[Books.WINDOW], [0, 0, 0], 2, false, "相馆书签未缘")
	push("合上绘本")

	# —— 真留影：相册与手工展架两种来源 ——
	var album0: int = sim.days.photos.size()
	sim.days.add_print("27", "窗前的合影", true)
	sim.days.add_print("12", "炉边打盹的猫", false)
	check(sim.days.photos.size() == album0 + 2, "两张留影入册")
	var album: Array = Books.photos(sim)
	check(album.size() == 2 and album[0]["place"] == "相册" and album[1]["place"] == "相册",
			"无展架时都算相册")
	var craft = sim.days.craft
	check(craft.set_option("photo", "27"), "选留影做手工")
	var work: int = craft.finish(sim)
	check(work >= 0, "完成照片手工")
	check(craft.display(sim, work, 0), "摆上手作展架")
	var shown: Array = Books.photos(sim)
	check(shown[0]["place"] == "手工展架" and shown[1]["place"] == "相册", "展架留影排前")
	open_page()
	if errors > 0:
		bail("留影轮入口失败")
		return
	push("和 Bibi 读绘本")
	if not rd().active() or rd().readers.size() != 2:
		bail("留影轮应约失败")
		return
	if not wait_shelf(12.):
		bail("留影轮入座超时")
		return
	push("《窗框里的相馆》")
	page_text = labels()
	check(page_text.contains("手工展架") and page_text.contains("窗前的合影"), "展架留影开场")
	check(has_button("换张留影"), "两张留影可换")
	push("换张留影")
	page_text = labels()
	check(page_text.contains("相册") and page_text.contains("炉边打盹的猫"), "换到相册留影")
	push("往远处看")
	check(rd().bookmarks[Books.WINDOW]["linked"], "留影之缘记入书签")
	check(kind_lines(DAY1, "阅读") == 5, "首页缘记 1 行")
	push("翻到下一页")
	push("一起往前挪")
	check(kind_lines(DAY1, "阅读") == 5, "中间页仍不记")
	push("翻到下一页")
	push("写给明天的自己")
	# 重读整轮只记首页那条「第一次带真收藏」，中间页与末页都不再记。
	check(kind_lines(DAY1, "阅读") == 5, "末页带缘不重复记")
	mark_ok(rd().bookmarks[Books.WINDOW], [1, 1, 1], 2, true, "相馆书签补缘")
	push("合上绘本")
	check(sim.days.purse.coins == 40, "阅读全程不动萝卜币")

	# —— 跨日重读不重复记 ——
	sim.date = 26
	check(kind_lines(DAY2, "阅读") == 0, "新的一天无日记")
	ui.rebuild()
	push("和 Bibi 读绘本")
	if not wait_shelf(10.):
		bail("跨日重读入座超时")
		return
	check(button_note("《窗框里的相馆》") == "再读一次", "读完的书提示再读一次")
	check(button_note("《雪夜的末班车》") == "再读一次", "两本都读完")
	push("《窗框里的相馆》")
	push("往窗角看")
	push("翻到下一页")
	push("把窗框抬起来")
	push("翻到下一页")
	push("写给拍照的人")
	check(kind_lines(DAY2, "阅读") == 0, "重读全程不新增日记")
	check(rd().bookmarks[Books.WINDOW]["choices"].size() == 3, "重读覆盖各自选择")
	push("合上绘本")

	# —— 合奏接拍与阅读互不打断 ——
	var duet = sim.days.duet
	for i in [3, 4]:
		sim.people[i].auto = true
		sim.people[i].zone = 1
		sim.people[i].p = Sim.PARTY[i]
		sim.people[i].remaining = 0.
		sim.people[i].next_idle = sim.time + 900.
	var invited := false
	for i in 60:
		sim.update(.05, Vector2.ZERO, true)
		if duet.state == "invited":
			invited = true
			break
	check(invited and duet.action != "", "次日在家发起接拍")
	check(not rd().begin(sim, 2, game.arcade.TOYS), "接拍小剧场挡住开书")
	var cleared := false
	for i in 120:
		sim.update(.05, Vector2.ZERO, true)
		if duet.action == "":
			cleared = true
			break
	check(cleared and duet.state == "invited", "小剧场播完仍等回应")
	check(duet.respond(sim, "answered"), "接上最后一拍")
	check(kind_lines(DAY2, "合奏") == 1, "合奏记入日记")
	check(kind_lines(DAY2, "阅读") == 0, "合奏不冒充阅读")
	check(duet.action != "", "回应也有小剧场")
	check(not rd().begin(sim, 2, game.arcade.TOYS), "回应小剧场同样挡开书")
	var answered_done := false
	for i in 120:
		sim.update(.05, Vector2.ZERO, true)
		if duet.action == "":
			answered_done = true
			break
	check(answered_done, "接拍小剧场收尾")
	sim.people[3].auto = false
	sim.people[4].auto = false
	sim.clear(3)
	sim.clear(4)
	ui.rebuild()
	check(push("和 Bibi 读绘本"), "接拍之后照常开书")
	check(rd().active() and rd().step == Reading.Step.WALK and rd().readers.size() == 2,
			"再次排队入座")
	push("先不读了")
	check(not rd().active(), "试读即收")

	# —— 家具买入 / 摆放 / 撤销与书签共存 ——
	var coins: int = sim.days.purse.coins
	ui.rebuild()
	check(has_button("布置客厅"), "客厅页有布置入口")
	push("布置客厅")
	check(has_button("雪花小地毯") and has_button("金边桌饰") and has_button("伙伴相框"),
			"布置清单齐全")
	push("雪花小地毯")
	check(has_button("买下 · 3 枚"), "未拥有的家具显示价格")
	push("买下 · 3 枚")
	check(sim.days.purse.coins == coins - 3 and room().has(1), "买下小地毯")
	check(push("壁炉旁") and room().preview[1] == Vector2i(1, 0), "预览壁炉旁")
	push("转向")
	check(room().preview[1] == Vector2i(1, 1), "转向换角度")
	push("摆放")
	check(room().placed[1] == Vector2i(1, 1) and room().preview.is_empty(), "摆进客厅")
	check(push("换件家具"), "返回清单")
	push("雪花小地毯")
	push("收回")
	check(not room().placed.has(1), "收回柜子")
	push("换件家具")
	push("撤销上次布置")
	check(room().placed[1] == Vector2i(1, 1), "撤销收回")
	push("雪花小地毯")
	push("窗边")
	check(room().preview[1] == Vector2i(0, 1), "预览窗边")
	push("取消预览")
	check(room().preview.is_empty(), "取消预览")
	push("换件家具")
	push("摆绘本和玩偶")
	check(ui.page == "房间布置", "矮柜陈列跳转")
	ui.show_page("家居布置")
	ui.rebuild()
	push("换件家具")
	push("回到客厅")

	# —— 全员落座与沙发双人共存 ——
	Plush.set_item(sim.arcade, 12, 1)
	check(Books.cabinet_book(sim), "矮柜摆上绘本")
	var toys2: Array = Books.toys(sim, game.arcade.TOYS)
	check(toys2.size() == 2, "绘本摆件不冒充玩偶")
	# 合书后的真实场景：主角仍坐在沙发左座休息，此时立刻邀全员一起坐下。
	check(room().seated(sim, 0) == 0, "合书后主角仍在左座休息")
	push("坐下歇歇")
	check(has_button("一起坐下"), "落座选择")
	# 有人另有安排时整单缓议：不排座、不续时、不改任何人的任务。
	var left_rem: float = sim.people[0].remaining
	sim.queue(2, 1, Vector2(14, 3), "擦桌子", "日常", "家务", 12.)
	push("一起坐下")
	check(room().message == "等同行的伙伴到客厅，空下来再一起坐。", "有人另有安排时整单缓议")
	check(sim.people[2].tasks.size() == 1 and sim.people[2].tasks[0]["item"] == "家务",
			"伙伴旧日常任务原样保留")
	check(sim.people[0].remaining == left_rem and room().seated(sim, 0) == 0,
			"缓议时不打断主角休息")
	check(sim.people[1].tasks.is_empty() and sim.people[3].tasks.is_empty()
			and sim.people[4].tasks.is_empty(), "缓议时未给空闲伙伴排座")
	sim.clear(2)
	push("一起坐下")
	check(room().message == "", "留座补位邀约成功")
	# 生产以 REST-SETTLE 续休（SETTLE=.55 为落座动画段），已坐稳的伙伴不重播坐下动作。
	check(room().seated(sim, 0) == 0
			and sim.people[0].remaining == Furniture.REST - Furniture.SETTLE,
			"主角沿用原座并续足休息")
	check(sim.people[1].tasks.size() == 1 and sim.people[2].tasks.size() == 1
			and sim.people[3].tasks.size() == 1 and sim.people[4].tasks.size() == 1,
			"其余四人各自补位排队")
	var seated_all := false
	# 四人走位加 9 秒休息，400 帧的模拟时间才够完成全员落座。
	for i in 400:
		sim.update(.06, Vector2.ZERO, true)
		var ok := true
		for who in 5:
			if room().seated(sim, who) != who:
				ok = false
		if ok:
			seated_all = true
			break
	check(seated_all, "五人各自落座")
	# 成功邀约后生产会收起菜单（show_page 翻转关页，缺陷另行报告）；走真实入口回到家居布置页。
	if ui.page != "家居布置":
		open_page()
	# 全员就座后重复邀请：整单婉拒，不重排、不续时、不改任何人的任务。
	var seated_rem: float = sim.people[0].remaining
	push("回到客厅")
	push("坐下歇歇")
	push("一起坐下")
	check(room().message == "已经坐好了。", "重复坐下婉拒")
	check(sim.people[0].remaining == seated_rem and room().seated(sim, 0) == 0,
			"婉拒不续主角计时")
	check(sim.people[1].tasks.size() == 1 and sim.people[2].tasks.size() == 1
			and sim.people[3].tasks.size() == 1 and sim.people[4].tasks.size() == 1,
			"婉拒不改伙伴任务")
	push("回到客厅")
	ui.rebuild()
	check(has_button("和 Bobo 读绘本"), "只有沙发两位可开书")
	push("和 Bobo 读绘本")
	check(rd().active() and rd().readers.size() == 2 and rd().readers[0] == 0
			and rd().readers[1] == 1, "沙发双人就位")
	if not rd().active() or rd().readers.size() != 2:
		bail("沙发双人应约失败")
		return
	if not wait_shelf(10.):
		bail("沙发双人入书超时")
		return
	check(labels().contains("从矮柜挑一本绘本"), "矮柜有绘本时换标题")
	push("《雪夜的末班车》")
	push("挤到窗边")
	check(kind_lines(DAY2, "阅读") == 0, "沙发重读不记")
	push("合上绘本")
	check(not rd().active(), "合书")
	check(room().seated(sim, 0) == 0 and room().seated(sim, 1) == 1, "借来的座位不收回")
	var drained := false
	for i in 260:
		sim.update(.06, Vector2.ZERO, true)
		if sim.people.all(func(a): return a.tasks.is_empty()):
			drained = true
			break
	check(drained and room().seated(sim, 0) < 0, "休息自然结束离座")

	# —— 排队中途存读：座位任务保留、当次阅读不进档 ——
	ui.rebuild()
	push("和 Bibi 读绘本")
	check(rd().active() and rd().readers.size() == 2, "开新一轮书")
	if not rd().active() or rd().readers.size() != 2:
		bail("存读前应约失败")
		return
	check(sim.save_at(FILE2) and sim.read_at(FILE2), "行走中途存读")
	check(not rd().active(), "当次阅读不进存档")
	check(rd().bookmarks.has(Books.TRAIN) and rd().bookmarks.has(Books.WINDOW), "两本书签都在")
	check(sim.people[0].tasks.size() == 1 and sim.people[0].tasks[0]["item"] == "家居落座",
			"主角座位任务保留")
	check(sim.people[2].tasks.size() == 1, "Bibi 座位任务保留")
	var sat := false
	for i in 220:
		sim.update(.06, Vector2.ZERO, true)
		if room().seated(sim, 0) == 0 and room().seated(sim, 2) == 1:
			sat = true
			break
	check(sat and not rd().active(), "保留的落座照常完成")
	var drained2 := false
	for i in 260:
		sim.update(.06, Vector2.ZERO, true)
		if sim.people.all(func(a): return a.tasks.is_empty()):
			drained2 = true
			break
	check(drained2, "普通休息结束")

	# —— 坏书签整体拒绝、现役不被污染、旧档兼容 ——
	var good: Dictionary = room().save()
	check(good.has("reading"), "布置档带书签")
	var copy := Furniture.new()
	check(copy.restore(good) and copy.save() == good, "带书签布置档可读回")
	var good_marks: Dictionary = good["reading"]
	var bads: Array = [
		{"version": 2, "books": {}},
		{"version": 1},
		{"version": 1, "books": []},
		{"version": 1, "books": {"x": good_marks["books"][Books.WINDOW]}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [0], "last": 0}}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [0], "last": 0, "linked": false, "extra": 1}}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [], "last": -1, "linked": false}}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [0, 1, 0, 1], "last": 3, "linked": false}}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [2], "last": 0, "linked": false}}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [0], "last": 1, "linked": false}}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [0], "last": -1, "linked": true}}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [0], "last": 0, "linked": "yes"}}},
		{"version": 1, "books": {Books.WINDOW: 3}},
		{"version": 1, "books": {Books.WINDOW: {"choices": [0.0], "last": 0, "linked": false}}},
	]
	for i in bads.size():
		var payload: Dictionary = good.duplicate(true)
		payload["reading"] = bads[i]
		var probe := Furniture.new()
		check(not probe.restore(payload), "坏书签 %d 拒绝" % i)
	var poison: Dictionary = good.duplicate(true)
	poison["reading"] = bads[3]
	check(not room().restore(poison) and room().save() == good, "坏档不污染现役布置")
	var data: Dictionary = sim.days.save()
	var fresh_days := Sim.Days.new()
	check(fresh_days.restore(data) and fresh_days.furniture.save() == good, "生活档整读回")
	data["furniture"]["reading"] = bads[3]
	check(not Sim.Days.new().restore(data), "生活档坏书签整体拒绝")
	var legacy: Dictionary = sim.days.save()
	legacy["furniture"].erase("reading")
	var legacy_days := Sim.Days.new()
	check(legacy_days.restore(legacy) and legacy_days.furniture.reading.bookmarks.is_empty(),
			"无书签旧档可读")
	var minimal: Dictionary = sim.days.save()
	minimal.erase("furniture")
	var minimal_days := Sim.Days.new()
	check(minimal_days.restore(minimal), "无布置字段旧档可读")
	check(minimal_days.furniture.owned == 1 and minimal_days.furniture.placed.is_empty(),
			"旧档回到默认家具")
	var partial := Reading.new()
	check(partial.restore({"version": 1, "books":
			{Books.TRAIN: {"choices": [1], "last": 0, "linked": false}}}), "未读完书签合法")
	check(partial.next_leaf(Books.TRAIN) == 1, "书签指向未读页")

	print("SNOW_FAMILY_READING ", count, " checks ", errors, " failures")
	game.free()
	quit(1 if errors > 0 else 0)
