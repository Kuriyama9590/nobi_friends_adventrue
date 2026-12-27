extends SceneTree
## 作品册背面留言独立验收（GLM-5.3 Flash 测试岗）。
## 覆盖：imprint/words 纯逻辑、赠送后跨日翻面（真实 album_day_changed 自动刷新）、
## 翻面与做成拼图并排、信件拆信与「翻面看留言」直达、letter_note/diary_note 边界、
## 玩雪章从家庭日记带入、96 件目录筛选分页、足迹分页、送礼两行、
## _owned 126/127/128 边界、坏档原子拒绝、草稿不被跨日刷新打断。
## 只写本文件。运行器把 APPDATA/LOCALAPPDATA/TMP/TEMP 指到 game/builds/verify/glm-notes，
## 全程 headless + Dummy 音频，不触真实存档，不联网，不开前台。

const Life = preload("res://snow_street/life.tscn")
const Craft = preload("res://snow_street/family_craft.gd")
const Notes = preload("res://snow_street/family_craft_notes.gd")
const Mail = preload("res://snow_street/family_mail.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const Wishes = preload("res://snow_street/snow_wishes.gd")

var game
var sim
var ui
var count := 0
var errors := 0
var money0 := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "/builds/verify/glm-notes/" in OS.get_user_data_dir().replace("\\", "/"):
		printerr("仅允许 glm-notes 隔离目录下的后台静音运行")
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, item: String) -> void:
	count += 1
	if not ok:
		errors += 1
		if errors <= 200:
			print("FAIL ", item)


func bail(item: String) -> void:
	errors += 1
	print("ABORT ", item)
	print("SNOW_CRAFT_NOTES ", count, " checks ", errors, " failures")
	if game != null:
		game.free()
	quit(1)


func book() -> Craft:
	return sim.days.craft


func letters() -> Mail:
	return sim.days.mail


func cm():
	return ui.craft_menu


func frames(n: int) -> void:
	for i in n:
		await process_frame


func ids(got) -> Array:
	var out: Array = []
	for v in got:
		out.append(v)
	return out


func push(word: String) -> bool:
	var exact: Button = null
	var partial: Button = null
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled:
			if b.text == word:
				exact = b
				break
			if partial == null and word in b.text:
				partial = b
	if exact == null:
		exact = partial
	if exact == null:
		return false
	exact.pressed.emit()
	return true


func has_button(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and (b.text == word or word in b.text):
			return true
	return false


func any_button(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and (b.text == word or word in b.text):
			return true
	return false


func goto_page(name: String, diary_date := 0) -> void:
	# show_page 对当前页同名调用是「再点一次收起回主页」，这里只在需要时切换。
	if ui.page != name:
		ui.show_page(name, diary_date)
	if diary_date > 0 and name == "家庭日记" and ui.family_pages.key != diary_date:
		ui.family_pages.key = diary_date
		ui.rebuild()


func all_texts() -> String:
	var words := labels()
	for b in ui.content.find_children("*", "Button", true, false):
		words += b.text + "\n"
	return words


func mail_list() -> void:
	if ui.page != "家门信箱":
		ui.show_page("家门信箱")
	ui.rebuild()
	push("放回信袋")


func off_button(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and b.disabled and (b.text == word or word in b.text):
			return true
	return false


func buttons(word: String) -> Array:
	var found: Array = []
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and (b.text == word or word in b.text):
			found.append(b)
	return found


func labels() -> String:
	var words := ""
	for l in ui.content.find_children("*", "Label", true, false):
		words += l.text + "\n"
	return words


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
	if sim.actor().zone != goal[0] or sim.actor().p.distance_to(Vector2(goal[1], goal[2])) >= .15:
		bail("实走 " + place)


func regroup() -> void:
	# 每次实走后把四只伙伴排到主角西侧近旁，保证 gift 的 nearby 判定成立。
	var at: Vector2 = sim.actor().p
	var spots: Array = [Vector2(-0.8, 0.05), Vector2(-1.4, 0.1), Vector2(-2.0, 0.15), Vector2(-2.6, 0.2)]
	for k in 4:
		sim.people[k + 1].zone = 1
		sim.people[k + 1].busy = ""
		sim.people[k + 1].p = at + spots[k]


func bag_total(name: String) -> int:
	var total := 0
	for box in 7:
		total += int(sim.bag.items(box).get(name, 0))
	return total


func run() -> void:
	print("METHOD headless+Dummy, user=", OS.get_user_data_dir())
	for path in ["family_craft", "family_craft_notes", "family_craft_menu", "family_mail",
			"family_diary", "family_puzzle", "family_puzzle_menu", "family_puzzle_board", "winter_days"]:
		print("ENV ", FileAccess.get_md5("res://snow_street/%s.gd" % path), " ", path)
	var source := FileAccess.get_file_as_string("res://snow_street/family_craft_menu.gd")
	check(source.contains("album_day_changed") and source.contains("做成拼图"), "菜单含跨日刷新与做成拼图")

	game = Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim = game.sim
	ui = game.ui
	sim.days.tale.key = "end"
	sim.year = 2026
	sim.month = 12
	sim.date = 26
	sim.minutes = 590.
	game.tale.complete()
	sim.days.purse.unlock()
	sim.days.purse.coins = 40
	money0 = sim.bag.money
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
	sim.done["yard_snow"] = {"v": 1, "scarf": 1, "face": 2, "hat": 3, "memory": 0, "rounds": 6}
	check(Wishes.current(sim) == [1, 2, 3] and Wishes.hats(sim) == 4, "院中雪人造型就绪")
	walk("冰箱")
	regroup()
	if errors > 0:
		bail("开场准备未通过")
		return

	# —— A：imprint 与 words 纯逻辑 ——
	print("SECTION A")
	check(Notes.imprint(Craft.blank()).is_empty(), "空稿无主笔")
	var snow_design := Craft.blank()
	snow_design.marks.append({"motif": Craft.SNOW, "ink": 2, "size": 1, "turn": 0,
			"points": [Vector2i(240, 160)], "snow": [1, 2, 3]})
	snow_design.marks.append({"motif": 2, "ink": 0, "size": 1, "turn": 0, "points": [Vector2i(90, 80)]})
	var pick := Notes.imprint(snow_design)
	check(pick.get("motif") == Craft.SNOW and pick.get("snow") == [1, 2, 3], "雪人章优先于后来的图章")
	var stroke_only := Craft.blank()
	stroke_only.marks.append({"motif": -1, "ink": 1, "size": 1, "turn": 0,
			"points": [Vector2i(1, 1), Vector2i(20, 20)]})
	check(Notes.imprint(stroke_only).is_empty(), "纯笔迹没有主笔图章")
	check(Notes.words(stroke_only, 0, 1) != Notes.words(stroke_only, 1, 0), "不同作者回话不同")
	for writer in 5:
		check(Notes.words(snow_design, writer, 0).length() > 6, "雪人回话 %d" % writer)
	check(Notes.words(snow_design, 1, 0).contains("松针绿"), "围巾颜色进入回话")
	check(Notes.words(snow_design, 1, 0).contains("等天冷了"), "写给原主的围巾回话")
	check(Notes.words(snow_design, 1, 3).contains("下回我来扶着它"), "写给别人的围巾回话")
	check(Notes.words(snow_design, 0, 0).contains("小黄桶"), "小黄桶帽回话")
	var antler := Craft.blank()
	antler.marks.append({"motif": Craft.SNOW, "ink": 2, "size": 1, "turn": 0,
			"points": [Vector2i(240, 160)], "snow": [1, 1, 1]})
	check(Notes.words(antler, 2, 0).contains("小鹿角") and Notes.words(antler, 2, 0).contains("留给你写"),
			"小鹿角分支")
	var bare := Craft.blank()
	bare.marks.append({"motif": Craft.SNOW, "ink": 2, "size": 1, "turn": 0,
			"points": [Vector2i(240, 160)], "snow": [1, 1, -1]})
	check(Notes.words(bare, 2, 0).contains("没戴帽子"), "没戴帽子的回话")
	check(Notes.words(snow_design, 3, 2).contains("练了三遍"), "表情分支")
	var photo_design := Craft.blank()
	photo_design.photo = "27"
	check(Notes.words(photo_design, 0, 1).contains("照片") and Notes.words(photo_design, 4, 1).length() > 6,
			"照片作品回话")
	var frame_design := Craft.blank()
	frame_design.kind = 1
	frame_design.marks.append({"motif": 0, "ink": 1, "size": 1, "turn": 0, "points": [Vector2i(50, 50)]})
	check(Notes.words(frame_design, 1, 2).contains("相框"), "相框作品回话")

	# —— B：12月26日 制作、赠送、同日不可翻 ——
	print("SECTION B")
	var bk: Craft = book()
	ui.show_page("手工台")
	ui.rebuild()
	check(bk.set_option("title", "雪山"), "标题")
	check(bk.stamp_snow(sim, Vector2i(240, 160), 2, 1, 0, {}), "盖下院中雪人章")
	check(bk.stamp(2, Vector2i(90, 80), 0), "补一枚星星")
	check(bk.finish(sim) == 0 and bk.entry(0).design.marks[0].get("snow") == [1, 2, 3], "完成雪山")
	var design_backup: Dictionary = bk.entry(0).design.duplicate(true)
	check(bk.label(0) == "雪山 1号" and bk.label(0, true) == "1号  雪山", "题签两种排法")
	check(Craft.notes(bk.entry(0), 20261226).is_empty(), "同日还没有留言")
	check(bk.gift(sim, 0, 1) and bk.entry(0).owner == 1, "送给 Bobo 并转移归属")
	var gift_line: String = bk.gift_text(0, 1)
	var rows: Array = letters().letters
	check(rows.size() == 1 and rows[0].type == "buddy" and rows[0].sender == 1
			and rows[0].owner == 0 and rows[0].date == 20261226
			and rows[0].detail == gift_line and not rows[0].opened, "真实伙伴信已生成")
	check(letters().serial == 1, "信件序号 1")
	var gift_rows: Array = sim.days.diary.pages[20261226].lines.filter(
			func(l): return l.kind == "手工" and l.who == [0, 1])
	check(gift_rows.size() == 1 and gift_rows[0].detail == gift_line, "日记记录赠送双方")
	# API finish 不会像菜单 _finish 那样自动翻页：真实赠出后再点「作品册」页签。
	ui.rebuild()
	check(push("作品册") and cm()._tab == 2, "真实赠出后切到作品册")
	check(labels().contains("明天再翻到背面，看看朋友写了什么。"), "同日提示")
	check(not has_button("翻面看留言") and has_button("做成拼图"), "同日只有做成拼图")
	check(labels().contains("雪山 1号  ·  Bobo  ·  收藏"), "正面显示新主人")
	check(not has_button("送给 "), "转交后没有送礼按钮")
	mail_list()
	check(any_button("在路上"), "当日信还在路上")
	check(not has_button("拆信"), "没有可拆的按钮")

	# —— C：跨日真实刷新、翻面/做成拼图并排、读留言不改数据 ——
	print("SECTION C")
	goto_page("手工台")
	ui.rebuild()
	check(cm()._tab == 2 and not has_button("翻面看留言"), "跨日前作品册正面")
	sim.date = 27
	ui.render()
	await frames(3)
	check(has_button("翻面看留言"), "跨日后出现翻面按钮")
	var flip: Button = null
	var puzzle_btn: Button = null
	for b in ui.content.find_children("*", "Button", true, false):
		if b.text == "翻面看留言":
			flip = b
		elif b.text == "做成拼图":
			puzzle_btn = b
	check(flip != null and puzzle_btn != null and flip.get_parent() == puzzle_btn.get_parent()
			and flip.get_parent() is HBoxContainer, "翻面与做成拼图同一行")
	var c_snap: Dictionary = bk.save()
	var m_snap: Dictionary = letters().save()
	var wave0: int = sim.days.wave
	var d_snap: Dictionary = sim.days.diary.save()
	for i in 3:
		check(push("翻面看留言"), "翻面 %d" % i)
		check(ui.content.find_child("CraftBack", true, false) != null, "背面出现 %d" % i)
		var text := labels()
		check(text.contains("给 Nobi") and text.contains("Bobo") and text.contains("松针绿")
				and text.contains("等天冷了"), "留言抬头与正文 %d" % i)
		check(text.contains("2026 年 12 月 26 日  收到"), "留言日期 %d" % i)
		check(push("翻回正面"), "翻回 %d" % i)
		check(ui.content.find_child("CraftBack", true, false) == null, "正面恢复 %d" % i)
	check(bk.save() == c_snap and letters().save() == m_snap and sim.days.wave == wave0
			and sim.days.diary.save() == d_snap, "读留言不写任何数据")
	check(push("做成拼图"), "做成拼图入口")
	check(ui.page == "家庭游戏" and ui.daily.game_tab == "家庭拼图", "跳到家庭游戏拼图页")
	check(ui.games_menu.puzzles.mode == "选画" and ui.games_menu.puzzles.work == 0,
			"只选好画面，不覆盖桌上")
	check(sim.days.puzzle.board.is_empty(), "桌上仍空")
	goto_page("手工台")
	ui.rebuild()
	check(has_button("做成拼图") and has_button("翻面看留言"), "回到正面")

	# —— D：拆信、信里直达背面、连环转赠 ——
	print("SECTION D")
	walk("家门信箱")
	regroup()
	mail_list()
	var berry0 := bag_total("草莓")
	check(push("待拆"), "打开 Bobo 的信")
	check(push("拆信，收下心意"), "拆信")
	check(bag_total("草莓") == berry0 + 1, "草莓进冰箱")
	check(labels().contains("草莓 ×1"), "回执列出礼物")
	var bobo_id: int = letters().letters[0].id
	check(letters().find(bobo_id).opened, "信已拆")
	check(push("翻面看留言"), "信里直达背面")
	check(ui.page == "手工台" and ui.content.find_child("CraftBack", true, false) != null
			and cm()._selected == 0 and cm()._note == 1, "从信直达第一条留言")
	cm()._note = -1
	goto_page("家庭日记")
	cm().from_letter(ui, bobo_id)
	check(cm()._note == -1, "非信箱页不响应 from_letter")
	check(not letters().open(sim, bobo_id) and letters().serial == 1
			and bag_total("草莓") == berry0 + 1, "重复拆信被拒且不再得物")
	walk("冰箱")
	regroup()
	sim.selected = 1
	check(book().gift(sim, 0, 2), "Bobo 转赠 Bibi")
	check(letters().serial == 2 and letters().letters.size() == 2, "Bibi 的信")
	sim.selected = 2
	check(book().gift(sim, 0, 3), "Bibi 转赠 Banban")
	check(letters().serial == 3 and letters().letters.size() == 3, "Banban 的信")
	check(ids(Craft.notes(book().entry(0), 20261228)) == [3, 2, 1], "三条留言从新到旧")
	sim.selected = 0

	# —— E：同名作品、留言判定边界、玩雪章从日记带入 ——
	print("SECTION E")
	check(book().set_option("title", "小船") and book().stamp(2, Vector2i(120, 140), 1)
			and book().finish(sim) == 1, "小船 2号")
	check(book().set_option("title", "小船") and book().stamp(3, Vector2i(300, 140), 3)
			and book().finish(sim) == 2, "小船 3号")
	check(book().label(1) == "小船 2号" and book().label(2) == "小船 3号"
			and book().label(1, true) == "2号  小船", "同名不同编号题签")
	check(book().set_option("title", "界碑") and book().stamp(4, Vector2i(200, 200), 2)
			and book().finish(sim) == 3, "界碑 4号")
	check(book().consign(sim, 3) and book().take_back(sim, 3), "寄售与收回")
	check(book().entry(3).state == Craft.HOME and book().entry(3).owner == 0, "收回后回到收藏")
	check(book().gift(sim, 1, 2), "小船 2号送给 Bibi")
	check(book().gift(sim, 2, 3), "小船 3号送给 Banban")
	check(letters().letters.size() == 3 and letters().serial == 3, "老朋友不重复寄信")
	var bobo_row: Dictionary = letters().find(bobo_id)
	check(bk.letter_note(bobo_row, 20261227) == Vector2i(0, 1), "信件定位留言")
	var tamper: Dictionary = bobo_row.duplicate(true)
	tamper.owner = 4
	check(bk.letter_note(tamper, 20261227) == Vector2i(-1, -1), "收信人不符被拒")
	tamper = bobo_row.duplicate(true)
	tamper.sender = 0
	check(bk.letter_note(tamper, 20261227) == Vector2i(-1, -1), "寄件人不符被拒")
	tamper = bobo_row.duplicate(true)
	tamper.detail = "别的事"
	check(bk.letter_note(tamper, 20261227) == Vector2i(-1, -1), "原文不符被拒")
	tamper = bobo_row.duplicate(true)
	tamper.date = 20261227
	check(bk.letter_note(tamper, 20261227) == Vector2i(-1, -1), "日期不符被拒")
	tamper = bobo_row.duplicate(true)
	tamper.opened = false
	check(bk.letter_note(tamper, 20261227) == Vector2i(-1, -1), "未拆信不定位")
	check(bk.diary_note({"kind": "手工", "who": [0], "detail": book().made_text(1)},
			20261227, 20261227) == Vector2i(1, -1), "日记定位制作原作")
	check(bk.diary_note({"kind": "手工", "who": [0, 1], "detail": gift_line},
			20261226, 20261227) == Vector2i(0, 1), "日记定位赠送双方")
	check(bk.diary_note({"kind": "手工", "who": [0, 1], "detail": gift_line},
			20261226, 20261226) == Vector2i(0, -1), "当日赠礼先不翻留言")
	check(bk.diary_note({"kind": "玩雪", "who": [0], "detail": "x"}, 20261227, 20261227)
			== Vector2i(-1, -1), "非手工行不定位")
	check(bk.diary_note({"kind": "手工", "who": [0, 1, 2], "detail": gift_line},
			20261226, 20261227) == Vector2i(-1, -1), "人数不符不定位")
	check(bk.diary_note({"kind": "手工", "who": [0], "detail": "别的作品"}, 20261227, 20261227)
			== Vector2i(-1, -1), "原文不符不定位")
	var snow_line := {"time": 600, "kind": "玩雪", "who": [0, 1, 2, 3, 4],
			"detail": Wishes.diary_line([1, 2, 3])}
	sim.days.diary.pages[20261227].lines.append(snow_line)
	var stale_source := {"date": 20261227, "line": snow_line.duplicate(true)}
	goto_page("家庭日记", 20261227)
	check(push("玩雪 · 盖章"), "日记里的玩雪章入口")
	check(ui.page == "手工台" and cm()._tool == Craft.SNOW
			and cm()._snow_from.get("date") == 20261227, "带出当天的雪人造型")
	var paper = ui.content.find_child("CraftPaper", true, false)
	check(paper != null, "画纸就绪")
	paper.size = Vector2(480, 320)
	paper._down(Vector2(240, 150))
	paper._up(Vector2(240, 150))
	var marks_now: Array = book().draft.marks
	check(marks_now.size() == 1 and marks_now[0].get("snow") == [1, 2, 3], "盖下日记雪人章 【模拟】")
	check(book().undo() and book().draft.marks.is_empty(), "撤回试盖的章")
	sim.days.diary.pages[20261227].lines.erase(snow_line)
	check(not book().stamp_snow(sim, Vector2i(200, 160), 0, 1, 0, stale_source)
			and book().error.contains("找不到那天") and book().draft.marks.is_empty(),
			"行已移出日记时拒章")
	sim.days.diary.pages[20261227].lines.append(snow_line)
	goto_page("手工台")
	ui.rebuild()
	var tool_before: int = cm()._tool
	var from_before: Dictionary = cm()._snow_from.duplicate(true)
	cm().from_entry(ui, 20261227, snow_line)
	check(ui.page == "手工台" and tool_before == Craft.SNOW and cm()._tool == tool_before
			and cm()._snow_from == from_before and not from_before.is_empty(),
			"非日记页不响应 from_entry")
	sim.days.diary.pages[20261227].lines.erase(snow_line)
	goto_page("家庭日记", 20261226)
	var sel_before: int = cm()._selected
	cm().from_entry(ui, 20261227, {"kind": "手工", "who": [0], "detail": book().made_text(1)})
	check(cm()._selected == sel_before, "key 不符时 from_entry 不响应")
	var fake_line := {"time": 601, "kind": "手工", "who": [1], "detail": book().made_text(1)}
	sim.days.diary.pages[20261227].lines.append(fake_line)
	goto_page("家庭日记", 20261227)
	var rows_before := buttons("手工  ·  看原作")
	check(rows_before.size() == 7, "冒名行不生成入口，七行有入口")
	var expect_open: Array = [0, 0, 1, 2, 3, 1, 2]
	for step in expect_open.size():
		var entry_rows := buttons("手工  ·  看原作")
		check(entry_rows.size() == 7 - step, "看原作入口剩 %d 行" % (7 - step))
		if entry_rows.is_empty():
			break
		var row_line: Dictionary = entry_rows[0].get_parent().get_meta("diary_entry", {})
		check(push("手工  ·  看原作"), "看原作 %d" % step)
		check(ui.page == "手工台" and cm()._selected == expect_open[step] and cm()._note == -1,
				"打开第 %d 行原作" % step)
		sim.days.diary.pages[20261227].lines.erase(row_line)
		goto_page("家庭日记", 20261227)
	sim.days.diary.pages[20261227].lines.erase(fake_line)

	# —— F：隔天与跨年的留言 ——
	print("SECTION F")
	sim.date = 28
	cm()._selected = 0
	cm()._note = -1
	goto_page("手工台")
	ui.render()
	await frames(3)
	check(has_button("翻面看留言"), "28日可见翻面")
	check(push("翻面看留言") and cm()._note == 3, "最新一条留言在前")
	var t := labels()
	check(t.contains("给 Bibi") and t.contains("Banban") and t.contains("我偷偷回了它一个眨眼"),
			"第三条留言的抬头与正文")
	check(t.contains("2026 年 12 月 27 日  收到"), "第三条的日期")
	check(push("下一条留言") and cm()._note == 2, "第二条")
	check(labels().contains("它的树枝像两支小小的笔"), "第二条正文")
	check(push("下一条留言") and cm()._note == 1, "第一条")
	check(labels().contains("等天冷了，我也想给你围一条。"), "第一条正文")
	check(push("下一条留言") and cm()._note == 3, "绕回第三条")
	walk("家门信箱")
	regroup()
	mail_list()
	var apple0 := bag_total("苹果")
	check(push("Banban") and push("拆信，收下心意"), "拆 Banban 的信")
	check(bag_total("苹果") == apple0 + 1, "苹果到冰箱")
	mail_list()
	var tea0 := bag_total("茶叶")
	check(push("Bibi") and push("拆信，收下心意"), "拆 Bibi 的信")
	check(bag_total("茶叶") == tea0 + 1, "茶叶到冰箱")
	sim.date = 29
	cm()._selected = 2
	cm()._note = -1
	goto_page("手工台")
	ui.render()
	await frames(3)
	check(ids(Craft.notes(book().entry(2), 20261229)) == [1], "隔天一条留言")
	check(push("翻面看留言"), "翻面小船 3号")
	var t2 := labels()
	check(t2.contains("给 Nobi") and t2.contains("Banban"), "隔天抬头")
	check(t2.contains("2026 年 12 月 27 日  收到"), "隔天日期")
	sim.date = 31
	walk("冰箱")
	regroup()
	sim.selected = 0
	check(book().gift(sim, 3, 4), "界碑送给 Yesbi")
	check(letters().serial == 4 and letters().letters.size() == 4, "Yesbi 的信")
	sim.year = 2027
	sim.month = 1
	sim.date = 1
	var w3_notes := ids(Craft.notes(book().entry(3), 20270101))
	check(w3_notes == [3], "跨年后可见留言（界碑第 4 条流水才是赠送）")
	cm()._selected = 3
	cm()._note = -1
	goto_page("手工台")
	ui.render()
	await frames(3)
	check(push("翻面看留言"), "跨年翻面")
	var t3 := labels()
	check(t3.contains("给 Nobi") and t3.contains("Yesbi")
			and t3.contains("我把边边角角都看过了"), "跨年抬头与回话（无雪人章走通用回话）")
	check(t3.contains("2026 年 12 月 31 日  收到"), "跨年留言保留去年日期")
	walk("家门信箱")
	regroup()
	mail_list()
	var carrot0 := bag_total("胡萝卜")
	check(push("Yesbi") and push("拆信，收下心意"), "拆 Yesbi 的信")
	check(bag_total("胡萝卜") == carrot0 + 2, "两根胡萝卜")

	# —— G：96 件目录、筛选与分页 ——
	print("SECTION G")
	walk("冰箱")
	regroup()
	var filled := true
	for fill in range(4, 96):
		var ok_w: bool = book().set_option("title", "量产")
		if fill % 9 == 0:
			ok_w = ok_w and book().stamp_snow(sim, Vector2i(120 + fill % 200, 160), fill % 6, 1, 0, {})
		else:
			ok_w = ok_w and book().stamp(fill % 6, Vector2i(120 + fill % 200, 160), fill % 6, 1, fill % 8)
		ok_w = ok_w and book().finish(sim) == fill
		filled = filled and ok_w
	check(filled, "量产到 96 件")
	check(book().entries.size() == 96, "手工册满 96")
	check(book().set_option("title", "第九十七") and book().stamp(0, Vector2i(30, 30), 0)
			and book().finish(sim) == -1 and book().error.contains("放满"), "第 97 件被拒")
	check(ids(book().directory(Craft.ShelfView.ALL, 0, 20270101)).size() == 96, "全部 96 件")
	var owned := ids(book().directory(Craft.ShelfView.OWNED, 0, 20270101))
	if owned.size() != 92:
		print("DBG owned=", owned.size())
	check(owned.size() == 92 and owned[0] == 95 and owned[1] == 94 and not owned.has(0)
			and not owned.has(1) and not owned.has(2) and not owned.has(3), "我持有 92 件")
	var snow := ids(book().directory(Craft.ShelfView.SNOWMEN, 0, 20270101))
	check(snow == [90, 81, 72, 63, 54, 45, 36, 27, 18, 9, 0], "雪人章 11 件倒序")
	var lets := ids(book().directory(Craft.ShelfView.LETTERS, 0, 20270101))
	if lets != [3, 2, 1, 0]:
		print("DBG letters=", lets)
	check(lets == [3, 2, 1, 0], "留言按最近赠送日排序，同日编号从大到小")
	cm()._selected = 95
	cm()._note = -1
	goto_page("手工台")
	ui.rebuild()
	check(push("目录"), "打开目录")
	check(all_texts().contains("1–6 / 96") and all_texts().contains("96号"), "目录第一页")
	check(push("下一页") and labels().contains("7–12 / 96"), "下一页")
	var pages := 0
	while push("下一页"):
		pages += 1
	check(pages == 14 and labels().contains("91–96 / 96"), "共 15 页翻到底")
	check(off_button("下一页"), "到底后下一页禁用")
	check(all_texts().contains("1号  雪山"), "末页可见第一件")
	check(push("上一页") and labels().contains("85–90 / 96"), "上一页")
	check(push("留言") and all_texts().contains("新近收到的留言在前面"), "留言分组提示")
	check(all_texts().contains("4号  界碑") and all_texts().contains("Yesbi 留言"), "留言行与状态")
	check(push("4号  界碑") and ui.content.find_child("CraftBack", true, false) != null,
			"从留言组直达背面")
	check(push("翻回正面"), "回到正面")
	check(push("目录") and push("雪人") and all_texts().contains("91号")
			and not all_texts().contains("92号"), "雪人组只列带章作品")
	check(push("我持有") and all_texts().contains("96号") and not all_texts().contains("1号  雪山"),
			"我持有不含送出的作品")
	check(push("回到这件作品") and has_button("做成拼图"), "回到这件作品")
	check(push("目录") and push("回到这件作品") and has_button("做成拼图"), "目录可随时回到作品")

	# —— H：足迹分页与送礼两行 ——
	print("SECTION H")
	sim.selected = 4
	check(book().display(sim, 3, 0) and book().take_back(sim, 3)
			and book().display(sim, 3, 1) and book().take_back(sim, 3)
			and book().display(sim, 3, 2) and book().take_back(sim, 3)
			and book().display(sim, 3, 0) and book().take_back(sim, 3)
			and book().display(sim, 3, 1) and book().take_back(sim, 3), "展架来回补足迹")
	check(book().entry(3).history.size() == 14 and book().entry(3).state == Craft.HOME
			and book().displayed(0) == -1 and book().displayed(1) == -1, "收回后展架空")
	cm()._selected = 3
	cm()._note = -1
	ui.rebuild()
	check(labels().contains("9–14 / 14"), "足迹第一页")
	check(has_button("更早的足迹") and off_button("新近的足迹"), "两端状态")
	check(push("更早的足迹") and labels().contains("3–8 / 14") and labels().contains("Nobi 送给 Yesbi"),
			"更早一页含赠送记录")
	check(push("更早的足迹") and labels().contains("1–2 / 14"), "最早一页")
	check(off_button("更早的足迹") and has_button("新近的足迹"), "最早页端点状态")
	check(push("新近的足迹") and labels().contains("3–8 / 14"), "新近翻回")
	cm()._selected = 95
	sim.selected = 0
	ui.rebuild()
	check(not has_button("更早的足迹") and labels().contains("Nobi 制作"), "单条足迹无翻页")
	var g := buttons("送给 ")
	check(g.size() == 4, "四位伙伴可收礼")
	if g.size() != 4:
		bail("送礼按钮数异常 " + str(g.size()))
		return
	check(g[0].get_parent() == g[1].get_parent() and g[2].get_parent() == g[3].get_parent()
			and g[0].get_parent() != g[2].get_parent(), "送礼按钮两行排布")
	sim.people[3].busy = "睡觉"
	ui.rebuild()
	var g2 := buttons("送给 ")
	check(g2.size() == 3, "睡着后剩三位可收")
	if g2.size() == 3:
		check(g2[0].get_parent() == g2[1].get_parent()
				and g2[2].get_parent() != g2[1].get_parent(), "睡着后 2+1 两行")
	sim.people[3].busy = ""

	# —— I：_owned 126/127/128 边界（调用层） ——
	print("SECTION I")
	sim.selected = 4
	var gg := book().save()
	var e3: Dictionary = gg.entries[3]
	var day := 20261205
	while e3.history.size() < 126:
		e3.history.append([Craft.SHELF, 4, 0, day])
		e3.history.append([Craft.HOME, 4, -1, day])
	var probe := Craft.new()
	check(probe.restore(gg.duplicate(true)) and probe.save() == gg, "126 条流水可读回")
	check(book().restore(gg), "装回 grown 手工册")
	cm()._selected = 3
	cm()._note = -1
	ui.rebuild()
	check(has_button("第 1 格") and has_button("交给周末集市"), "126 还可摆放与寄售")
	check(book().display(sim, 3, 0) and book().entry(3).history.size() == 127, "126 摆放到 127")
	ui.rebuild()
	check(has_button("从展架收回"), "127 展架可收回")
	check(book().take_back(sim, 3) and book().entry(3).history.size() == 128, "127 收回到 128")
	ui.rebuild()
	check(labels().contains("足迹写满啦。这件作品留在收藏里，随时可以回来拼。"), "128 完整提示")
	check(not has_button("第 1 格") and not has_button("送给 ") and not has_button("交给周末集市"),
			"128 收藏无操作按钮")
	check(not book().display(sim, 3, 0) and not book().consign(sim, 3)
			and not book().gift(sim, 3, 2) and not book().take_back(sim, 3), "128 全部拒绝")
	var s128 := book().save()
	var s128_probe := Craft.new()
	check(s128_probe.restore(s128.duplicate(true)) and s128_probe.save() == s128, "128 条存读一致")
	gg = book().save()
	var e93: Dictionary = gg.entries[93]
	while e93.history.size() < 125:
		e93.history.append([Craft.SHELF, 0, 2, day])
		e93.history.append([Craft.HOME, 0, -1, day])
	check(book().restore(gg), "装回批量 93")
	sim.selected = 0
	check(book().display(sim, 93, 2) and book().take_back(sim, 93)
			and book().entry(93).history.size() == 127, "125 摆放收回后到 127")
	check(not book().consign(sim, 93) and not book().display(sim, 93, 0),
			"127 不可再寄售或上架")
	cm()._selected = 93
	cm()._note = -1
	ui.rebuild()
	check(labels().contains("足迹只剩一格。还可以送给一位朋友。"), "127 条时的提示")
	check(not has_button("第 1 格") and not has_button("交给周末集市") and has_button("送给 "),
			"127 只能送出")
	check(book().gift(sim, 93, 1) and book().entry(93).history.size() == 128
			and book().entry(93).owner == 1, "127 送出后到 128")
	check(not book().display(sim, 93, 0) and not book().consign(sim, 93)
			and not book().gift(sim, 93, 2), "128 停止一切转移")
	gg = book().save()
	var e94: Dictionary = gg.entries[94]
	while e94.history.size() < 125:
		e94.history.append([Craft.SHELF, 0, 1, day])
		e94.history.append([Craft.HOME, 0, -1, day])
	check(book().restore(gg), "装回批量 94")
	check(book().consign(sim, 94) and book().sell(94, 1), "125 寄售成交到 127")
	check(book().entry(94).state == Craft.SOLD and book().entry(94).owner == -1
			and book().entry(94).history.size() == 127, "售出状态与流水")
	check(book().market_items().is_empty(), "售出后集市无货")
	check(not book().sell(94, 1) and not book().take_back(sim, 94)
			and not book().display(sim, 94, 0), "售出后不可再动")
	check(book().consign(sim, 4) and book().market_items().any(func(o): return o.id == 4)
			and book().sell(4, 1), "批量 4 正常寄售成交")
	check(book().for_market(0) == 95, "出门翻件：找到 96 号")

	# —— I2：送回给 Nobi，第五位作者与多次流转 ——
	print("SECTION I2")
	sim.selected = 2
	check(book().gift(sim, 1, 0), "小船 2号转回给 Nobi")
	sim.date = 2
	check(ids(Craft.notes(book().entry(1), 20270102)) == [2, 1], "同一件作品两条留言")
	cm()._selected = 1
	cm()._note = -1
	goto_page("手工台")
	ui.render()
	await frames(3)
	check(push("翻面看留言") and cm()._note == 2, "最新留言在前")
	var t4 := labels()
	check(t4.contains("给 Bibi") and t4.contains("Nobi")
			and t4.contains("本来想藏起来"), "第五位作者落款")
	sim.selected = 0

	# —— J：存读与坏档 ——
	print("SECTION J")
	var good := book().save()
	var roundtrip := Craft.new()
	check(roundtrip.restore(good.duplicate(true)) and roundtrip.save() == good, "96 件档往返一致")
	var bads: Array = []
	var mut: Dictionary = good.duplicate(true)
	mut.entries[11].history[0] = [Craft.GIFT, 0, 1, 20270101]
	bads.append(["首条不是制作", mut])
	mut = good.duplicate(true)
	mut.entries[12].history.append([Craft.GIFT, 0, 0, 20270101])
	bads.append(["自赠", mut])
	mut = good.duplicate(true)
	mut.entries[13].history[0][3] = 20260230
	bads.append(["坏日期", mut])
	mut = good.duplicate(true)
	mut.entries[14].history[0][0] = "邮寄"
	bads.append(["未知动作", mut])
	mut = good.duplicate(true)
	mut.entries[3].history.append([Craft.HOME, 1, -1, 20270101])
	bads.append(["超出 128", mut])
	mut = good.duplicate(true)
	mut.entries[4].owner = 2
	bads.append(["归属不符", mut])
	for bad in bads:
		check(not book().restore(bad[1]) and book().save() == good, "坏档原子拒绝 · " + bad[0])
	var probe_data: Dictionary = good.duplicate(true)
	probe_data.entries[20].owner = 3
	var probe_copy: Dictionary = probe_data.duplicate(true)
	var probe2 := Craft.new()
	check(not probe2.restore(probe_data) and probe_data == probe_copy, "拒绝坏档不改输入")
	var old_design := Craft.blank()
	old_design.marks.append({"motif": 2, "ink": 1, "size": 1, "turn": 0, "points": [Vector2i(60, 60)]})
	var old := {"version": 1, "draft": Craft.blank(), "entries": [{
			"id": 0, "design": old_design, "owner": 0, "state": Craft.HOME, "slot": -1,
			"history": [[Craft.MADE, 0, -1, 20270101]]}]}
	var legacy := Craft.new()
	check(legacy.restore(old.duplicate(true)) and legacy.entries.size() == 1
			and Craft.notes(legacy.entry(0), 20270101).is_empty(), "仅制作的旧档可读、无留言")
	check(legacy.restore({}) and legacy.entries.is_empty(), "空档回空白")
	var mail_snap := letters().save()
	var mail_back := Mail.new()
	check(mail_back.restore(mail_snap.duplicate(true)), "信件档往返")
	var row_back: Dictionary = mail_back.letters[mail_back.letters.size() - 1]
	check(roundtrip.letter_note(row_back, 20270102) == Vector2i(0, 1), "读回后仍能定位首条留言")
	var dup := {"version": 1, "serial": 3, "letters": [
			{"id": 3, "date": 20261227, "type": "buddy", "sender": 1, "owner": 0,
				"detail": "一", "opened": true, "reply": -1, "favourite": false},
			{"id": 2, "date": 20261227, "type": "buddy", "sender": 1, "owner": 1,
				"detail": "二", "opened": true, "reply": -1, "favourite": false},
			{"id": 1, "date": 20261227, "type": "buddy", "sender": 2, "owner": 0,
				"detail": "三", "opened": true, "reply": -1, "favourite": false}]}
	check(not Mail.new().restore(dup), "同一位伙伴两封信被拒")

	# —— K：草稿不被流程打断、收尾 ——
	print("SECTION K")
	check(book().set_option("title", "未完成的长标题草稿")
			and book().stroke([Vector2i(10, 10), Vector2i(80, 40)], 3), "起草")
	var draft_keep: Dictionary = book().draft.duplicate(true)
	goto_page("手工台")
	ui.rebuild()
	check(push("作品册") and push("目录") and push("回到这件作品"), "翻目录不打断草稿")
	goto_page("家门信箱")
	ui.rebuild()
	goto_page("手工台")
	ui.rebuild()
	check(push("创作"), "回到创作页")
	check(book().draft == draft_keep, "草稿原样")
	check(book().entry(0).design == design_backup, "第一件作品的正面未被改动")
	sim.date = 3
	check(not cm().album_day_changed(), "创作页不因跨日刷新")
	check(push("预览") and not cm().album_day_changed(), "预览页也不打断")
	var title := ui.content.find_children("*", "LineEdit", true, false).front() as LineEdit
	check(title != null, "标题框在")
	title.text_changed.emit("创作页不打断")
	check(book().draft.title == "创作页不打断", "跨日后仍能落标题")
	sim.date = 1
	ui.render()
	await frames(2)
	check(sim.bag.money == money0, "零钱分文未动")
	# —— L：旧档第 128 条恰好上展架/集市，仅原主主动撤回最后一条 ——
	print("SECTION L")
	var old128_day := 20261205
	var old128 := book().save()
	var e1: Dictionary = old128.entries[1]
	while e1.history.size() < 127:
		e1.history.append([Craft.SHELF, 0, 0, old128_day])
		e1.history.append([Craft.HOME, 0, -1, old128_day])
	e1.history.append([Craft.SHELF, 0, 0, 20270101])
	e1.state = Craft.SHELF
	e1.slot = 0
	check(book().restore(old128.duplicate(true)) and book().entry(1).history.size() == 128
			and book().entry(1).state == Craft.SHELF, "128 条上架旧档可读")
	var undo_design: Dictionary = book().entry(1).design.duplicate(true)
	var undo_history: Array = book().entry(1).history.slice(0, 127)
	var undo_notes: Array = ids(Craft.notes(book().entry(1), Diary.day(sim)))
	var undo_money: int = sim.bag.money
	var diary_page: int = Diary.day(sim)
	sim.selected = 2
	check(not book().take_back(sim, 1) and book().entry(1).history.size() == 128
			and book().entry(1).state == Craft.SHELF, "非原主不能撤回")
	sim.selected = 0
	cm()._selected = 1
	cm()._note = -1
	goto_page("手工台")
	ui.rebuild()
	check(push("作品册"), "L 段进作品册页签")
	check(labels().contains("撤回最后一次摆放，就能收回收藏"),
			"128 上架显示旧作提示")
	var recall := buttons("撤回最后一次摆放")
	check(recall.size() == 1, "原主看 128 上架有撤回按钮")
	if recall.is_empty():
		bail("L 段缺少撤回按钮")
		return
	var recall_btn: Button = recall[0]
	recall_btn.pressed.emit()
	check(book().entry(1).history.size() == 127 and book().entry(1).state == Craft.HOME
			and book().entry(1).slot == -1, "原主点撤回回退最后一次摆放")
	recall_btn.pressed.emit()
	check(book().entry(1).history.size() == 127 and book().entry(1).state == Craft.HOME,
			"过期按钮重复按下不再误操作")
	check(not book().take_back(sim, 1) and book().error.contains("只能收回"),
			"连点撤回被拒")
	check(book().entry(1).history == undo_history, "前 127 条足迹原样保留")
	check(ids(Craft.notes(book().entry(1), diary_page)) == undo_notes, "留言保留")
	check(book().entry(1).design == undo_design, "原稿未改")
	check(sim.bag.money == undo_money, "款项未动")
	var recall_rows: Array = sim.days.diary.pages[diary_page].lines.filter(
			func(l): return l.kind == "手工" and l.who == [0] and l.detail.contains("收回了「小船 2号」"))
	check(recall_rows.size() == 1, "日记补一条收回记录")
	check(labels().contains("足迹只剩一格"), "回到收藏提示 127")
	var old128_save: Dictionary = book().save()
	var old128_probe := Craft.new()
	check(old128_probe.restore(old128_save.duplicate(true))
			and old128_probe.save() == old128_save, "撤回后读档一致")
	var old128_market: Dictionary = book().save()
	var e90: Dictionary = old128_market.entries[90]
	while e90.history.size() < 127:
		e90.history.append([Craft.SHELF, 0, 1, old128_day])
		e90.history.append([Craft.HOME, 0, -1, old128_day])
	e90.history.append([Craft.MARKET, 0, -1, 20270101])
	e90.state = Craft.MARKET
	check(book().restore(old128_market.duplicate(true))
			and book().entry(90).state == Craft.MARKET, "128 条寄售旧档可读")
	cm()._selected = 90
	cm()._note = -1
	ui.rebuild()
	check(has_button("撤回最后一次寄卖"), "128 寄售有撤回按钮")
	sim.days.market.shelf.append({"key": "c:90:0"})
	check(not book().take_back(sim, 90) and book().error.contains("价签")
			and book().entry(90).history.size() == 128, "有价签要先撤")
	sim.days.market.shelf.pop_back()
	check(book().take_back(sim, 90) and book().entry(90).history.size() == 127
			and book().entry(90).state == Craft.HOME, "撤签后原主可撤回寄卖")

	var lines := 0
	for key in sim.days.diary.pages:
		lines += sim.days.diary.pages[key].lines.size()
	print("DIARY pages=", sim.days.diary.pages.size(), " lines=", lines,
			" letters=", letters().letters.size(), " serial=", letters().serial)
	print("SNOW_CRAFT_NOTES ", count, " checks ", errors, " failures")
	game.free()
	quit(1 if errors > 0 else 0)
