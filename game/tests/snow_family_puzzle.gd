extends SceneTree
## 家庭拼图独立验收（GLM-5.3 Flash 测试岗）：数据核心、真实 UI、留影原图与缺图、
## 换画确认、伙伴提示、躲猫猫互斥、存读续玩、坏档拒绝、日记与完成数。
## 只写本文件；磁盘存档与测试 PNG 全部落在隔离的 user://（运行器指向 game/builds/verify）。

const Life = preload("res://snow_street/life.tscn")
const Sim = preload("res://snow_street/life_state.gd")
const Puzzle = preload("res://snow_street/family_puzzle.gd")
const Print = preload("res://snow_street/family_puzzle_print.gd")
const Wishes = preload("res://snow_street/snow_wishes.gd")
const Album = preload("res://snow_street/album_view.gd")
const DAY := 20261225
const FILE := "user://snow-family-puzzle.cfg"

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
	print("SNOW_FAMILY_PUZZLE ", count, " checks ", errors, " failures")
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


func labels() -> String:
	var words := ""
	for l in ui.content.find_children("*", "Label", true, false):
		words += l.text + "\n"
	return words


func all_texts() -> String:
	var words := labels()
	for b in ui.content.find_children("*", "Button", true, false):
		words += b.text + "\n"
	return words


func pz() -> Puzzle:
	return sim.days.puzzle


func menu():
	return ui.games_menu.puzzles


func board_ui():
	return ui.content.find_child("PuzzleBoard", true, false)


func cells() -> Array:
	var frame = board_ui()
	return frame.find_children("Piece*", "Button", true, false) if frame != null else []


func kind_lines(kind: String) -> int:
	var book: Dictionary = sim.days.diary.pages.get(DAY, {})
	if book.is_empty():
		return 0
	var total := 0
	for line in book.lines:
		if line.kind == kind:
			total += 1
	return total


func open_tab() -> void:
	ui.show_page("")
	game._update_view()
	game.interact()
	if game.near_name=="冰箱":
		check(ui.page=="家庭厨房" and ui.kitchen_menu.screen=="冰箱","实物先到冰箱页")
		ui.show_page("")
		ui.show_page("生活")
	check(ui.page == "生活", "进入生活页")
	check(push("小家的日常") and ui.page == "小家的日常", "进入小家的日常")
	check(push("家庭游戏") and ui.page == "家庭游戏", "进入家庭游戏")
	ui.rebuild()
	check(push("家庭拼图"), "切到家庭拼图页签")
	check(ui.daily.game_tab == "家庭拼图", "页签状态在拼图")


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


func solve_by_buttons(limit: int) -> void:
	var pieces: Array = pz().board.pieces
	for step in limit:
		if pz().solved():
			break
		var slot := -1
		for i in pieces.size():
			if pieces[i] != i:
				slot = i
				break
		var source := -1
		for i in pieces.size():
			if pieces[i] == slot:
				source = i
				break
		var pile: Array = cells()
		check(pile.size() == pz().size(), "棋盘按钮数量")
		pile[slot].pressed.emit()
		pile[source].pressed.emit()
		pieces = pz().board.pieces
	check(pz().solved(), "点选交换拼完整幅")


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
	walk("冰箱")
	# travel 会按编队把队员排在主角周围，落定后再把无关伙伴挪到沙发落点一带，
	# 避免污染身旁提示的判定。
	for i in [2, 3, 4]:
		sim.people[i].zone = 1
	sim.people[2].p = Vector2(2.013, 11.14)
	sim.people[3].p = Vector2(2.827, 11.14)
	sim.people[4].p = Vector2(3.6, 11.1)
	if errors > 0:
		bail("开场准备未通过")
		return

	# —— 数据核心：空档、外层坏档、可用条件 ——
	var fresh := Puzzle.new()
	check(fresh.save() == {} and fresh.restore({}), "空档读写")
	for bad: Variant in [null, 3, {"version": 2, "board": {}, "clears": [0, 0]},
			{"version": 1, "board": {}, "clears": [0]},
			{"version": 1, "board": {}, "clears": [-1, 0]},
			{"version": 1, "board": [], "clears": [0, 0]},
			{"version": 1, "board": 5, "clears": [0, 0]}]:
		check(not fresh.restore(bad), "坏外层拒绝 %d" % count)
	check(pz().save() == {}, "开局无拼图档")
	check(pz().available(sim) == "", "在家空闲可用")
	sim.story = 1.
	check(pz().available(sim) != "", "剧情进行时锁定")
	sim.story = 0.
	sim.actor().zone = 0
	check(pz().available(sim).contains("回到家里"), "离开家门要回来")
	sim.actor().zone = 1
	check(sim.days.games.start(sim), "开局躲猫猫")
	check(pz().available(sim).contains("躲猫猫"), "躲猫猫期间不能拼图")
	check(not pz().start(sim, 6, 0), "躲猫猫期间开局被拒")
	var games_wins: int = sim.days.games.wins
	check(sim.days.games.cancel(sim), "结束躲猫猫")
	check(not sim.days.games.active() and sim.days.games.wins == games_wins, "躲猫猫记录无损")

	# —— 开局、交换、偷看、提示 ——
	check(pz().start(sim, 6, 0), "摊开 6 块晴雪小屋")
	# 复制开局快照，避免与棋盘共用同一数组让对调断言恒真。
	var pieces: Array = pz().board.pieces.duplicate()
	check(pieces.size() == 6, "六块棋盘")
	var identity := true
	for i in 6:
		if pieces[i] != i:
			identity = false
	check(not identity, "开局没有归位碎片")
	check(pz().board.moves == 0 and pz().board.who.is_empty() and pz().board.hints == 0
			and pz().board.peeks == 0, "开局计数清零")
	check(pz().title(sim) == "晴雪小屋", "内置小画标题")
	var keep: Dictionary = pz().board.duplicate(true)
	check(not pz().start(sim, 12, 1) and pz().message.contains("没拼完"), "未拼完不能直接换画")
	check(pz().board == keep, "拒绝开局不改棋盘")
	check(not pz().swap(sim, 0, 0) and not pz().swap(sim, -1, 2) and not pz().swap(sim, 2, 9),
			"非法交换被拒")
	check(pz().board.moves == 0, "非法交换不计数")
	check(pz().swap(sim, 0, 1), "点两块交换")
	check(pz().board.moves == 1 and pz().board.who == [0], "交换记一步一人")
	check(pz().board.pieces[0] == pieces[1] and pz().board.pieces[1] == pieces[0], "碎片真的对调")
	check(pz().peek(sim) and pz().board.peeks == 1, "看原图计数")
	check(kind_lines("家庭拼图") == 0, "中途不记日记")
	sim.people[1].zone = 1
	# 冰箱东侧是墙块，伙伴站位一律向西，保证通行检查通过。
	sim.people[1].p = sim.actor().p + Vector2(-1.2, 0.)
	check(pz().helpers(sim) == [1], "身旁空闲伙伴可提示")
	var pair: Array = pz().hint(sim, 1, 0)
	check(pair.size() == 2 and pz().board.hints == 1, "伙伴指路计数")
	check(pz().board.who == [0, 1], "提示把双方记入参与")
	check(pz().board.pieces[pair[0]] == pair[1], "提示给出该槽碎片")
	sim.people[1].p = Vector2(6, 1.18)
	check(pz().helpers(sim).is_empty(), "离远了不能提示")
	check(pz().hint(sim, 1, 0).is_empty() and pz().board.hints == 1, "远处的提示被拒")
	sim.queue(1, 1, Vector2(6, 1.18), "帮忙搬东西", "日常", "搬东西", 4.)
	check(pz().helpers(sim).is_empty(), "忙着的伙伴不插手")
	sim.clear(1)

	# —— 存读续玩（不拼完也退出，回家接着拼） ——
	var mid_save: Dictionary = pz().save()
	check(mid_save.has("board") and mid_save["clears"] == [0, 0], "中途档带棋盘")
	check(sim.save_at(FILE) and sim.read_at(FILE), "中途存读")
	var round_trip := Puzzle.new()
	check(round_trip.restore(mid_save) and round_trip.save() == mid_save, "中途档可读回")
	check(round_trip.board.moves == pz().board.moves and round_trip.board.who == [0, 1],
			"步数与参与者保留")

	# —— 内层坏档 ——
	var good_board: Dictionary = pz().board.duplicate(true)
	var good_save: Dictionary = pz().save()
	var bads: Array = [
		{"scene": 999, "photo": "", "pieces": good_board.pieces, "moves": 0, "who": [], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "九", "pieces": good_board.pieces, "moves": 0, "who": [], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": [0, 1, 2], "moves": 0, "who": [], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": [0, 0, 2, 3, 4, 5], "moves": 0, "who": [], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": [0, 1, 2, 3, 4, 9], "moves": 0, "who": [], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": good_board.pieces, "moves": -1, "who": [], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": good_board.pieces, "moves": 1.5, "who": [], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": good_board.pieces, "moves": 0, "who": [], "hints": 1, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": good_board.pieces, "moves": 2, "who": [], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": good_board.pieces, "moves": 0, "who": [0, 0], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": [0, 1, 2, 3, 4, 5], "moves": 0, "who": [0], "hints": 0, "peeks": 0},
		{"scene": 0, "photo": "", "pieces": [0, 1, 2, 3, 4, 5], "moves": 0, "who": [], "hints": 0, "peeks": 1},
		{"scene": 0, "photo": "", "pieces": good_board.pieces, "moves": 0, "who": [], "hints": 0, "peeks": 0, "extra": 1},
	]
	for i in bads.size():
		var probe := Puzzle.new()
		check(not probe.restore({"version": 1, "board": bads[i], "clears": [0, 0]}),
				"坏棋盘 %d 拒绝" % i)
	var solved_board: Dictionary = good_board.duplicate(true)
	solved_board.pieces = [0, 1, 2, 3, 4, 5]
	check(not fresh.restore({"version": 1, "board": solved_board, "clears": [0, 0]}),
			"成品零完成数拒绝")
	check(not fresh.restore({"version": 1, "board": solved_board, "clears": [1, 0], "extra": 1}),
			"外层多余键拒绝")
	var ok_solved: Dictionary = solved_board.duplicate(true)
	ok_solved.moves = 12
	check(fresh.restore({"version": 1, "board": ok_solved, "clears": [1, 0]}),
			"成品带步数可读回")
	check(not pz().restore({"version": 1, "board": bads[3], "clears": [0, 0]})
			and pz().save() == good_save, "坏档不污染现役")

	# —— 选画页与桌面 UI ——
	open_tab()
	check(push("换一幅") and has_button("6 块　随手拼") and has_button("12 块　慢慢拼"),
			"桌上换一幅进选画页，两种规格都在")
	check(labels().contains("晴雪小屋"), "内置小画标题")
	push("下一张")
	check(labels().contains("夜市亮灯"), "翻到第二张小画")
	push("下一张")
	check(labels().contains("河湾散步"), "翻到第三张小画")
	push("下一张")
	check(labels().contains("晴雪小屋"), "未拆信袋时翻页跳过明信片回绕首张")
	var keep_moves: int = pz().board.moves
	check(not pz().start(sim, 6, 3, "", true) and pz().message.contains("明信片"),
			"未拆信袋的明信片开局被拒")
	check(pz().board.moves == keep_moves and pz().board.pieces.size() == 6,
			"拒绝开局不动桌上的盘")
	push("上一张")
	check(labels().contains("河湾散步"), "翻回上一张仍是内置画")
	push("上一张")
	push("上一张")
	check(labels().contains("晴雪小屋"), "翻回第一张小画复位画选")
	check(not has_button("从相册挑一张"), "没有留影时不出相册入口")
	check(labels().contains("出去拍张照"), "提示去拍照")
	check(push("回到桌上"), "回桌入口可用")
	ui.rebuild()
	check(board_ui() != null and cells().size() == 6, "桌上摆出六格")
	var pile: Array = cells()
	for i in 6:
		var found := false
		for n in pile[i].find_children("*", "", true, false):
			if n is Print:
				found = true
				check(n.piece == pz().board.pieces[i], "格子 %d 裁片对应" % i)
				check(n.across == 3 and n.rows == 2, "六块裁 3x2")
		check(found and pile[i].focus_mode == Control.FOCUS_ALL, "格子 %d 可聚焦" % i)
	check(pile[0].get_focus_neighbor(SIDE_LEFT).is_empty(), "左边界无左邻")
	check(pile[0].get_focus_neighbor(SIDE_RIGHT) == pile[0].get_path_to(pile[1]),
			"焦点右邻接第二格")
	check(pile[0].get_focus_neighbor(SIDE_BOTTOM) == pile[0].get_path_to(pile[3]),
			"焦点下邻接下一行")
	check(pile[0].accessibility_name.contains("第 1 行，第 1 列"), "无障碍命名")
	pile[0].pressed.emit()
	pile[0].pressed.emit()
	check(pz().board.moves == 1, "点同一块取消不交换")
	solve_by_buttons(12)
	check(pz().solved() and pz().clears[0] == 1 and pz().clears[1] == 0, "六块完成数")
	check(kind_lines("家庭拼图") == 1, "完成记 1 行日记")
	var lines: Array = sim.days.diary.pages[DAY].lines
	var row: Dictionary = lines[lines.size() - 1]
	check(row.kind == "家庭拼图" and row.who == [0, 1] and row.detail.contains("晴雪小屋")
			and row.detail.contains("6"), "日记参与者与画名")
	check(not pz().swap(sim, 0, 1), "成品不能再动")
	ui.rebuild()
	check(labels().contains("拼好啦"), "桌上显示完成")
	check(has_button("再挑一幅") and has_button("翻翻家庭日记"), "完成页按钮")

	# —— 换画确认：成品开新盘 → 打乱 → 确认保留或收走 ——
	push("再挑一幅")
	push("6 块　随手拼")
	push("摊开拼图")
	check(pz().board.moves == 0 and pz().board.scene == 0 and pz().board.pieces.size() == 6,
			"成品可直接开新盘")
	check(pz().swap(sim, 0, 1) and not pz().solved() and pz().board.moves == 1, "制造未完成拼盘")
	ui.rebuild()
	push("换一幅")
	push("12 块　慢慢拼")
	push("摊开拼图")
	check(labels().contains("还差") and has_button("接着拼原来的") and has_button("收走，换一幅"),
			"换画确认页")
	push("接着拼原来的")
	check(pz().board.moves == 1 and pz().board.pieces.size() == 6, "保留原盘")
	push("换一幅")
	push("12 块　慢慢拼")
	push("摊开拼图")
	push("收走，换一幅")
	check(pz().board.moves == 0 and pz().board.pieces.size() == 12 and pz().board.scene == 0,
			"确认后换上 12 块")
	check(pz().clears[0] == 1, "收走不清完成数")

	# —— 留影拼图：真 PNG、缺图、翻张 ——
	var album_dir := DirAccess.open("user://")
	check(album_dir != null and album_dir.make_dir_recursive("winter_album") == OK, "相册目录")
	var img := Image.create(480, 300, false, Image.FORMAT_RGBA8)
	img.fill(Color("3a6ea5"))
	for x in range(0, 480, 6):
		for y in range(0, 300, 6):
			if (x / 6 + y / 6) % 2 == 0:
				img.set_pixel(x, y, Color(float(x) / 480., float(y) / 300., 0.35, 1.))
	check(img.save_png("user://winter_album/901.png") == OK, "测试留影写入隔离相册")
	sim.days.add_print("902", "缺图的合影", false)
	# 相册按 push_front 存放，后加的 901 排最前，选画页默认先看到它。
	sim.days.add_print("901", "测试合影", false)
	check(Album.cached_photo_texture(game.photo_path("901")) != null, "原图能加载成纹理")
	check(Album.cached_photo_texture(game.photo_path("902")) == null, "缺图时纹理为空")
	check(pz().picture(sim, "901") == "测试合影", "留影题签可读")
	ui.rebuild()
	check(push("换一幅"), "桌上换一幅进选画")
	check(push("从相册挑一张"), "切到相册留影")
	check(labels().contains("测试合影"), "留影预览标题")
	push("下一张")
	check(labels().contains("缺图的合影"), "翻到缺图留影")
	var spread: Button = null
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and "摊开拼图" in b.text:
			spread = b
	check(spread != null and spread.disabled, "缺图不能摊开")
	check(labels().contains("缺少原图"), "缺图提示在")
	push("上一张")
	check(labels().contains("测试合影"), "回到测试合影")
	push("摊开拼图")
	check(labels().contains("还差"), "留影开局也走换画确认")
	push("收走，换一幅")
	check(pz().board.photo == "901" and pz().board.pieces.size() == 12 and pz().board.moves == 0,
			"留影开局")
	ui.rebuild()
	var pile2: Array = cells()
	if pile2.is_empty():
		check(false, "留影开局后桌面重建出棋盘")
		bail("留影桌面未重建")
		return
	var got := false
	for n in pile2[0].find_children("*", "", true, false):
		if n is Print:
			got = true
			check(n.picture != null, "留影裁片带原图纹理")
			check(n.across == 4 and n.rows == 3, "十二块裁 4x3")
	check(got, "留影裁片挂载")
	sim.days.photos.remove_at(sim.days.photos.find_custom(func(p): return p.id == "901"))
	check(pz().title(sim) == "相册留影", "缺题签时的兜底名")
	sim.days.add_print("901", "测试合影", false)

	# —— 日记入口：只选好画面，不自动覆盖桌上的盘 ——
	# 相机拍下的照片会记进当天日记照片列表，这里补上等价状态后走真实按钮。
	var leaf: Dictionary = sim.days.diary.pages[DAY]
	leaf.photos.append("901")
	leaf.cover = "901"
	ui.show_page("家庭日记")
	check(push("用这张照片"), "日记照片页展开做法")
	check(push("拼成一幅画"), "日记里的拼成一幅画可点")
	check(menu().mode == "选画" and menu().photo == "901", "日记按钮选中照片进选画")
	var diary_keep: Dictionary = pz().board.duplicate(true)
	menu().from_diary(ui, "901")
	check(menu().mode == "选画" and menu().photo == "901" and ui.page == "家庭游戏"
			and ui.daily.game_tab == "家庭拼图", "日记入口进拼图选画并选中照片")
	check(pz().board == diary_keep, "日记入口不覆盖桌上的盘")
	menu().from_diary(ui, "九")
	check(menu().photo == "901", "日记入口坏编号不改选择")
	menu()._source()
	menu()._go("桌上")
	ui.rebuild()

	# —— 离家锁定与读档续玩 ——
	var live_save: Dictionary = pz().save()
	sim.actor().zone = 0
	open_tab()
	check(labels().contains("回到家里") and labels().contains("拼到的位置都留着"), "离家锁定提示")
	check(pz().board.moves == 0 and pz().board.pieces.size() == 12, "离开不清棋盘")
	sim.actor().zone = 1
	check(pz().available(sim) == "", "回家可以接着拼")
	check(sim.save_at(FILE) and sim.read_at(FILE), "留影轮存读")
	check(pz().save() == live_save, "存读后棋盘一致")
	var stale: Array = ui.content.find_children("Piece*", "Button", true, false)
	var moves_before: int = pz().board.moves
	if stale.size() == 12:
		stale[0].pressed.emit()
		stale[1].pressed.emit()
	check(pz().board.moves == moves_before, "读档后旧棋盘按钮先失效")
	open_tab()
	ui.rebuild()
	check(board_ui() != null and cells().size() == 12, "读档后棋盘重建")
	var moves_now: int = pz().board.moves
	var pile3: Array = cells()
	pile3[0].pressed.emit()
	pile3[1].pressed.emit()
	check(pz().board.moves == moves_now + 1, "重建后可以继续拼")
	check(pz().swap(sim, 0, 1), "演示交换换回")

	# —— 逐格归位拼完十二块（数据交换） ——
	sim.people[1].zone = 1
	sim.people[1].p = sim.actor().p + Vector2(-1.1, 0.4)
	var photo_hint: Array = pz().hint(sim, 1, -1)
	check(photo_hint.size() == 2 and pz().board.hints == 1, "留影盘伙伴提示可帮放一块")
	var pieces12: Array = pz().board.pieces
	for step in 24:
		if pz().solved():
			break
		var slot := -1
		for i in pieces12.size():
			if pieces12[i] != i:
				slot = i
				break
		var source := -1
		for i in pieces12.size():
			if pieces12[i] == slot:
				source = i
				break
		check(pz().swap(sim, slot, source), "归位交换 %d" % step)
		pieces12 = pz().board.pieces
	check(pz().solved() and pz().clears[1] == 1, "十二块完成数")
	check(kind_lines("家庭拼图") == 2, "两幅各记 1 行")
	var rows: Array = sim.days.diary.pages[DAY].lines
	var last: Dictionary = rows[rows.size() - 1]
	check(last.who == [0, 1] and last.detail.contains("测试合影") and last.detail.contains("12"),
			"留影日记记题签与块数")

	# —— 生活档整读回与拼图照片核对 ——
	var data: Dictionary = sim.days.save()
	var days2 := Sim.Days.new()
	check(days2.restore(data) and days2.puzzle.save() == pz().save(), "生活档带拼图读回")
	data = sim.days.save()
	var poison: Dictionary = data["puzzle"]["board"].duplicate(true)
	poison.photo = "903"
	data["puzzle"]["board"] = poison
	check(not Sim.Days.new().restore(data), "档里留影缺记录时整体拒绝")
	data = sim.days.save()
	data["puzzle"]["board"].photo = "abc"
	check(not Sim.Days.new().restore(data), "非法编号拒绝")
	data = sim.days.save()
	data.erase("puzzle")
	var legacy := Sim.Days.new()
	check(legacy.restore(data) and legacy.puzzle.board.is_empty()
			and legacy.puzzle.clears == [0, 0], "无拼图旧档回默认")


	# —— 作品册→拼图（v2 work 盘）：雪人特写、同名、缺底图续拼、邮局切换 ——
	var book = sim.days.craft
	sim.done["yard_snow"] = {"v": 1, "scarf": 1, "face": 2, "hat": 3, "memory": 0, "rounds": 6}
	var snow_line := {"time": 605, "kind": "玩雪", "who": [0, 1, 2, 3, 4],
			"detail": Wishes.diary_line([1, 2, 3])}
	sim.days.diary.pages[DAY].lines.append(snow_line)
	var snow_source := {"date": DAY, "line": snow_line}
	check(book.set_option("title", "雪人特写")
			and book.stamp_snow(sim, Vector2i(240, 160), 2, 1, 0, snow_source)
			and book.finish(sim) == 0, "单章特写原作")
	check(book.set_option("title", "多笔小船") and book.stamp(2, Vector2i(120, 140), 1)
			and book.stamp(3, Vector2i(300, 140), 3) and book.finish(sim) == 1, "多笔原作")
	check(book.set_option("title", "合影相框") and book.set_option("kind", 1)
			and book.set_option("photo", "901") and book.finish(sim) == 2, "照片相框原作")
	check(book.set_option("title", "同名画") and book.stamp(4, Vector2i(200, 150), 2)
			and book.finish(sim) == 3, "同名画 4号")
	check(book.set_option("title", "同名画") and book.stamp(0, Vector2i(360, 150), 1)
			and book.finish(sim) == 4, "同名画 5号")
	check(book.gift(sim, 3, 1), "同名 4号 转赠 Bobo")
	check(book.consign(sim, 4) and book.sell(4, 1), "同名 5号 寄售成交")
	var design0: Dictionary = book.entry(0).design.duplicate(true)
	var card: Dictionary = Print.snow_portrait(sim, 0)
	var mark0: Dictionary = book.entry(0).design.marks[0]
	check(card.mark.get("snow") == [1, 2, 3] and card.mark.points == [Vector2i.ZERO]
			and card.mark.ink == mark0.ink and card.mark.size == mark0.size
			and card.mark.turn == mark0.turn, "特写保留墨色粗细方向与装扮")
	check(card.paper == design0.paper and card.frame == design0.frame, "特写保留纸色与边框")
	check(Print.snow_portrait(sim, 1).is_empty(), "多笔仍用整幅原图")
	check(Print.snow_portrait(sim, 2).is_empty(), "照片作品不用特写")
	check(Print.snow_portrait(sim, 99).is_empty() and Print.snow_portrait(sim, -1).is_empty(),
			"越界编号无特写")
	var clears_before: Array = pz().clears.duplicate()
	menu().from_work(ui, 0)
	check(menu().mode == "选画" and menu().work == 0 and ui.page == "家庭游戏"
			and ui.daily.game_tab == "家庭拼图", "作品册入口进选画选中手作")
	check(all_texts().contains("雪人特写 · 6 块"), "特写摊开按钮标注")
	var preview_card: Print = null
	for n in ui.content.find_children("*", "", true, false):
		if n is Print:
			preview_card = n
	check(preview_card != null and not preview_card.portrait.is_empty()
			and preview_card.picture != null, "特写预览挂载并带底图纹理")
	check(push("摊开拼图"), "特写 6 块摊开")
	check(pz().board.has("work") and pz().board.work == 0 and pz().board.scene == 0
			and pz().board.photo == "" and pz().board.pieces.size() == 6
			and pz().board.moves == 0, "作品盘开局六块")
	check(pz().title(sim) == "雪人特写 1号", "作品盘标题用手作题签")
	ui.rebuild()
	check(board_ui() != null and board_ui().handmade, "作品盘走纸扣模式")
	var work_cells := cells()
	check(work_cells.size() == 6, "作品盘桌面重建六格")
	var tabs_seen := false
	for i in work_cells.size():
		for edge in work_cells[i].find_children("Border", "", true, false):
			tabs_seen = true
			check(edge.piece == pz().board.pieces[i], "纸扣对齐碎片 %d" % i)
	check(tabs_seen, "每个裁口画半枚纸扣")
	check(labels().contains("把同色的半枚纸扣拼成圆"), "作品盘提示纸扣拼圆")
	var six: Array = pz().board.pieces
	for step in 12:
		if pz().solved():
			break
		var slot := -1
		for i in six.size():
			if six[i] != i:
				slot = i
				break
		var source := -1
		for i in six.size():
			if six[i] == slot:
				source = i
				break
		check(pz().swap(sim, slot, source), "特写归位 %d" % step)
		six = pz().board.pieces
	check(pz().solved() and pz().clears[0] == clears_before[0] + 1, "特写盘完成计数")
	ui.rebuild()
	check(labels().contains("拼好啦") and labels().contains("雪人特写 1号"), "拼好回执")
	var done_card: Print = null
	for n in ui.content.find_children("*", "", true, false):
		if n is Print:
			done_card = n
	check(done_card != null and done_card.portrait == Print.snow_portrait(sim, 0),
			"拼成后成品特写与原章一致")
	check(book.entry(0).design == design0, "拼图不改原作卡")
	menu().from_work(ui, 3)
	check(push("摊开拼图"), "转赠后的同名手作仍可开局")
	check(pz().board.work == 3 and pz().title(sim) == "同名画 4号", "转赠作品盘按编号读题签")
	check(pz().swap(sim, 0, 1), "同名盘交换一步")
	menu().from_work(ui, 1)
	check(push("摊开拼图") and labels().contains("还差"), "未拼完换画进确认页")
	check(push("接着拼原来的") and pz().board.work == 3 and pz().board.moves == 1,
			"确认页可保留原盘")
	menu().from_work(ui, 1)
	check(push("摊开拼图") and push("收走，换一幅"), "确认页收走换一幅")
	check(pz().board.work == 1 and pz().board.moves == 0, "多笔作品盘开局")
	ui.rebuild()
	var plain_card: Print = null
	for n in ui.content.find_children("*", "", true, false):
		if n is Print:
			plain_card = n
	check(plain_card != null and plain_card.portrait.is_empty() and plain_card.picture != null,
			"多笔作品盘裁整幅原图")
	menu().from_work(ui, 2)
	check(push("12 块"), "照片手作选十二块")
	check(push("摊开拼图") and push("收走，换一幅"), "照片手作盘开局")
	check(pz().board.work == 2 and pz().board.pieces.size() == 12
			and pz().title(sim) == "合影相框 3号", "照片手作十二块开局")
	check(pz().swap(sim, 0, 1), "照片手作盘交换一步")
	var photo_board: Dictionary = pz().board.duplicate(true)
	var album_dir2 := DirAccess.open("user://winter_album")
	check(album_dir2 != null and album_dir2.remove("901.png") == OK, "模拟换机缺底图")
	menu().from_work(ui, 2)
	var spread2: Button = null
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and "摊开拼图" in b.text:
			spread2 = b
	check(spread2 != null and spread2.disabled, "缺底图不能摊开")
	check(labels().contains("底图不在这台设备上"), "缺底图选画提示")
	menu()._go("桌上")
	ui.rebuild()
	check(labels().contains("找回原照片后可以接着拼"), "缺底图桌面提示续拼")
	check(pz().board == photo_board, "缺底图期间棋盘原样")
	var img2 := Image.create(480, 300, false, Image.FORMAT_RGBA8)
	img2.fill(Color("7a4f9e"))
	check(img2.save_png("user://winter_album/901.png") == OK, "重写同名底图")
	var cached := Album.cached_photo_texture(game.photo_path("901"))
	var cached_img: Image = cached.get_image() if cached != null else null
	check(cached_img != null and cached_img.get_size() == Vector2i(480, 300)
			and cached_img.get_pixel(8, 8) == Color("7a4f9e"), "找回后缓存换新像素")
	menu()._go("桌上")
	ui.rebuild()
	var back_cells := cells()
	check(back_cells.size() == 12, "找回底图后棋盘重建")
	var back_art: Print = null
	for n in back_cells[0].find_children("*", "", true, false):
		if n is Print:
			back_art = n
	check(back_art != null and back_art.picture != null, "找回后续拼裁片带原图")
	check(pz().swap(sim, 1, 2), "找回后可以接着拼")
	var work_save: Dictionary = pz().save()
	check(work_save.version == 2 and work_save.board.has("work"), "作品盘存成 v2")
	var probe := Puzzle.new()
	check(probe.restore(work_save.duplicate(true)) and probe.save() == work_save, "v2 往返一致")
	var v1_work := {"version": 1, "board": work_save.board.duplicate(true), "clears": [0, 0]}
	check(not probe.restore(v1_work), "v1 带 work 严格拒收")
	var v2_plain := {"version": 2, "board": {"scene": 0, "photo": "", "pieces": [1, 0, 2, 3, 4, 5],
			"moves": 1, "who": [0], "hints": 0, "peeks": 0}, "clears": [0, 0]}
	check(not probe.restore(v2_plain), "v2 无 work 拒收")
	# 作品的稳定编号可超过同时持有的件数。具体归属在整档载入时再校验。
	var extended:Dictionary=work_save.duplicate(true)
	extended.board.work=96
	check(probe.restore(extended) and probe.save()==extended,"第 97 件对应的拼图可按原编号恢复")
	for bad_work in [-1, Puzzle.Craft.MAX_ARCHIVE, "0"]:
		var bad_board: Dictionary = work_save.board.duplicate(true)
		bad_board.work = bad_work
		check(not probe.restore({"version": 2, "board": bad_board, "clears": [0, 0]}),
				"v2 work 非法拒收 %s" % str(bad_work))
	var wrong_scene: Dictionary = work_save.board.duplicate(true)
	wrong_scene.scene = 1
	check(not probe.restore({"version": 2, "board": wrong_scene, "clears": [0, 0]}),
			"v2 作品盘 scene 必须为 0")
	var wrong_photo: Dictionary = work_save.board.duplicate(true)
	wrong_photo.photo = "901"
	check(not probe.restore({"version": 2, "board": wrong_photo, "clears": [0, 0]}),
			"v2 作品盘 photo 必须为空")
	var v1_scene := {"version": 1, "board": {"scene": 0, "photo": "", "pieces": [1, 0, 2, 3, 4, 5],
			"moves": 1, "who": [0], "hints": 0, "peeks": 0}, "clears": [0, 0]}
	check(probe.restore(v1_scene) and probe.save().version == 1, "旧 v1 桌盘兼容")
	var mail_lost: int = menu().scene
	menu().from_mail(ui, 0)
	check(menu().scene == mail_lost and menu().work == 2, "未拆明信片不可选")
	sim.days.mail.letters.append({"id": 9001, "date": 20261224, "type": "travel",
			"sender": 0, "owner": 0, "detail": "山坡暖灯", "opened": false,
			"reply": -1, "favourite": false})
	menu().from_mail(ui, 0)
	check(menu().scene == mail_lost, "未拆的明信片仍不可选")
	sim.days.mail.letters[-1].opened = true
	menu().from_mail(ui, 0)
	check(menu().scene == 3 and menu().work == -1 and menu().photo == "", "拆信后明信片可选")
	check(labels().contains("山坡暖灯"), "明信片预览标题")
	check(push("6 块"), "明信片选六块")
	check(push("摊开拼图") and push("收走，换一幅"), "明信片盘开局")
	check(pz().board.scene == 3 and not pz().board.has("work")
			and pz().board.pieces.size() == 6, "明信片六块开局")
	ui.rebuild()
	check(board_ui() != null and not board_ui().handmade, "雪景盘不走纸扣")
	var scene_cells := cells()
	var plain_tabs := true
	for i in scene_cells.size():
		for edge in scene_cells[i].find_children("Border", "", true, false):
			if edge.piece != -1:
				plain_tabs = false
	check(scene_cells.size() == 6 and plain_tabs, "雪景盘裁口无纸扣")
	check(not labels().contains("把同色的半枚纸扣拼成圆"), "雪景盘提示普通换位")
	check(pz().swap(sim, 2, 3), "明信片盘可换位")
	var travel_save: Dictionary = pz().save()
	check(travel_save.version == 1 and probe.restore(travel_save.duplicate(true))
			and probe.save() == travel_save, "明信片盘收起读回")
	check(book.entry(0).design == design0, "整轮结束原作卡仍未改动")

	print("SNOW_FAMILY_PUZZLE ", count, " checks ", errors, " failures")
	game.free()
	quit(1 if errors > 0 else 0)
