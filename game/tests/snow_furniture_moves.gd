extends SceneTree
## 只在隔离的无头工程检查日常入口、陈列、作品和磁盘回读。
const Life = preload("res://snow_street/life.tscn")
const Plush = preload("res://snow_street/plush_home.gd")
var game
var ui
var sim
var checks := 0
var errors := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "--isolated" not in OS.get_cmdline_user_args() or "--touch-preview" not in OS.get_cmdline_user_args() \
			or not OS.get_user_data_dir().replace("\\", "/").begins_with(ProjectSettings.globalize_path("res://builds/verify/").replace("\\", "/")):
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		print("FAIL ", label)


func button(word: String) -> Button:
	for b: Button in ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and b.text == word:
			return b
	return null


func tap(word: String) -> void:
	var b := button(word)
	check(b != null, "按钮 " + word)
	if b:
		b.pressed.emit()


func local_action(place: String, word: String) -> void:
	ui.travel(place)
	for tick in 2100:
		sim.update(.075, Vector2.ZERO, true)
		if sim.people.all(func(a): return a.tasks.is_empty()):
			break
	game._update_view()
	ui.render()
	print(place, " near=", game.near_name, " spot=", game.lounge.spot(sim.actor()))
	check(game.near_name == place, "实走 " + place)
	game.interact()
	check(ui.page == "家居布置" and button(word) != null and not game.eve.active, place + " 当地动作 " + word)
	ui.show_page("")


func run() -> void:
	game = Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	game.tick(0.)
	ui = game.ui
	ui.motion_off = true
	await process_frame
	sim = game.sim
	sim.days.tale.key = sim.days.tale.DAILY
	sim.days.purse.unlock()
	sim.days.purse.coins = 40
	sim.minutes = 770.
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
	local_action("沙发", "自己坐下")
	local_action("客厅", "布置客厅")
	ui.show_page("家居布置")
	tap("布置客厅")
	tap("雪花小地毯")
	var buy := button("买下 · 3 枚")
	check(buy != null, "剧情开始前可购买")
	sim.story = 1.
	if buy:
		buy.pressed.emit()
	check(sim.days.purse.coins == 40 and not sim.days.furniture.has(1), "剧情期间旧购买失效")
	sim.story = 0.
	furnish()
	await display()
	works()
	reload_layout()
	print("snow_furniture_moves ", checks, " checks ", errors, " failures")
	game.free()
	quit(1 if errors else 0)


func furnish() -> void:
	var state = sim.days.furniture
	state.section = "布置"
	ui.rebuild()
	tap("双人沙发 · 软垫")
	tap("莓果在右")
	check(state.save().placed.is_empty(), "试摆不入档")
	tap("摆放")
	tap("换件家具")
	tap("雪花小地毯")
	tap("壁炉旁")
	var buy := button("买下 · 3 枚")
	tap("买下 · 3 枚")
	if buy:
		buy.pressed.emit()
	check(sim.days.purse.coins == 37, "购买仅扣一次")
	tap("转向")
	var stale := button("摆放")
	state.try_place(1, 0, 2)
	if stale:
		stale.pressed.emit()
	check(not state.placed.has(1), "预览改变后旧确认失效")
	ui.rebuild()
	tap("壁炉旁")
	tap("摆放")
	tap("换件家具")
	var layout: Dictionary = state.placed.duplicate()
	tap("清空客厅软装")
	check(state.placed.is_empty() and state.owned == 3, "清空不丢自带或购买")
	tap("撤销上次布置")
	check(state.placed == layout and sim.days.purse.coins == 37, "撤销清空不退款")
	tap("摆绘本和玩偶")
	check(ui.page == "房间布置" and game.display_home.slot == 10, "从客厅直达矮柜")


func touch(word: String) -> void:
	for i in 5:
		await process_frame
	var b := button(word)
	check(ui.phone and b != null, "触屏按钮 " + word)
	if not b:
		return
	var scroll: ScrollContainer = ui.content.get_parent()
	scroll.ensure_control_visible(b)
	for i in 4:
		await process_frame
	var rect := b.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, b.size)
	rect = rect.intersection(scroll.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, scroll.size)).intersection(root.get_visible_rect())
	var hits := [0]
	b.pressed.connect(func(): hits[0] += 1)
	check(rect.size.x > 8 and rect.size.y > 8, "可触达 " + word)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 8
		event.position = rect.get_center()
		event.pressed = down
		root.push_input(event, true)
		for i in 3:
			await process_frame
	check(hits[0] == 1, "单次触摸只执行一次 " + word)


func display() -> void:
	var home = game.display_home
	var a: Dictionary = sim.arcade
	a.plush_0 = 2
	home.choose(ui, 0)
	var old := button("台灯")
	tap("下一处 ›")
	if old:
		old.pressed.emit()
	check(Plush.item(a, 2) == -1, "上一房间的台灯按钮不得改新房间")
	home.choose(ui, 5)
	await touch("试摆")
	await touch("台灯")
	check(Plush.item(a, 10) < 0 and button("确认摆放") != null, "触摸试摆未改档")
	await touch("取消试摆")
	check(Plush.item(a, 10) < 0 and button("试摆") != null, "触摸取消")
	tap("试摆")
	tap("台灯")
	tap("确认摆放")
	check(Plush.item(a, 10) == 2, "矮柜台灯")
	tap("转向")
	tap("2")
	var toy: String = game.arcade.TOYS[0]
	tap(toy + "  × 2")
	tap("3")
	tap(toy + "  × 1")
	tap("转向")
	check(Plush.free_count(a, 0) == 0 and Plush.layout(a).count(0) == 2, "同款两件摆满")
	tap("从这里搬走")
	tap("下一处 ›")
	tap("移到这里")
	check(Plush.at(a, 12) == 0 and Plush.at(a, 15) == -1, "跨房试摆不改真值")
	tap("确认摆放")
	check(Plush.at(a, 11) == 0 and Plush.at(a, 12) == -1 and Plush.at(a, 15) == 0 \
			and Plush.read(a, "turns", 15, 8, 0) == 1, "只搬指定的第二件，朝向随行")
	var final: Dictionary = a.duplicate(true)
	tap("清空这处陈列")
	tap("确认摆放")
	check(Plush.free_count(a, 0) == 1 and Plush.at(a, 11) == 0, "只清当前房间")
	tap("撤销陈列")
	check(a == final, "同款跨房撤销清空")
	tap("从这里搬走")
	tap("‹ 上一处")
	tap("交换位置")
	tap("确认摆放")
	check(Plush.item(a, 15) == 2 and Plush.at(a, 10) == 0 and Plush.at(a, 11) == 0, "跨房交换台灯和玩偶")
	tap("撤销陈列")
	check(a == final, "交换撤销不遗留隐藏摆件")
	home.choose(ui, 6)
	tap("试摆")
	tap("花盆")
	var close := button("确认摆放")
	ui.show_page("")
	home.sync(game)
	if close:
		close.pressed.emit()
	check(a == final and home.layers[6].find_children("PlushShelf_*", "Node3D", false, false).size() == 1, "关页撤销实景预览")
	ui.show_page("房间布置")
	home.choose(ui, 6)
	tap("试摆")
	tap("花盆")
	var stale := button("确认摆放")
	sim.selected = 1
	if stale:
		stale.pressed.emit()
	check(a == final, "换人后旧确认无效")
	sim.selected = 0
	ui.rebuild()


func works() -> void:
	var book = sim.days.craft
	check(book.stamp(0, Vector2i(110, 100), 1) and book.finish(sim) == 0, "制作原件")
	ui.rebuild()
	tap("手工作品展架")
	tap("试摆第1格")
	check(book.displayed(0) < 0 and book.entry(0).history.size() == 1, "作品预览无流水")
	tap("取消试摆")
	tap("试摆第1格")
	tap("确认摆放")
	check(book.displayed(0) == 0 and book.entry(0).owner == 0, "作品只引原编号")
	tap("试摆第3格")
	tap("确认摆放")
	check(book.displayed(0) == -1 and book.displayed(2) == 0, "作品只占新格")
	tap("撤销作品布置")
	check(book.displayed(0) == 0 and book.displayed(2) == -1, "作品撤销复位")
	tap("收回作品")
	tap("确认收回")
	check(book.displayed(0) == -1 and book.entry(0).state == book.HOME, "原主收回")
	tap("撤销作品布置")
	check(book.displayed(0) == 0 and book.entries.size() == 1, "原件重摆")
	sim.selected = 1
	ui.rebuild()
	tap("手工作品展架")
	check(button("收回作品") == null and button("试摆第2格") == null, "其他人仅能查看")
	sim.selected = 0
	ui.rebuild()


func reload_layout() -> void:
	var path := "user://moves_%d.cfg" % Time.get_ticks_usec()
	var a: Dictionary = sim.arcade.duplicate(true)
	var furniture: Dictionary = sim.days.furniture.save()
	var work: Dictionary = sim.days.craft.entry(0).duplicate(true)
	tap("试摆")
	tap("绘本")
	var stale := button("确认摆放")
	check(sim.save_at(path), "预览期间写盘")
	sim.arcade.clear()
	sim.days.furniture.placed.clear()
	check(sim.read_at(path), "生活档读盘")
	if stale:
		stale.pressed.emit()
	check(sim.arcade == a and Plush.item(sim.arcade, 10) == 2 and Plush.owned(sim.arcade, 0) == 2, "旧按钮未污染重读位置和总量")
	check(sim.days.furniture.save() == furniture and sim.days.purse.coins == 37, "家具与余额回读")
	check(sim.days.craft.entry(0) == work and sim.days.craft.displayed(0) == 0, "作品引用、主人、流水回读")
	game.display_home.sync(game)
	game.craft_art.update(game)
	ui.show_page("")
	game.furniture_art.update(game)
	check(game.craft_art.cards[0].visible and not game.craft_art.cards[2].visible, "手工展架实际挂点")
	var art = game.furniture_art
	check(art.pieces[0].visible and art.pieces[1].visible and art.pieces[1].position == art.ANCHORS[1][1], "自带和购入实物挂点")
	for pair in [[5, 1], [6, 0]]:
		var layer: Node3D = game.display_home.layers[pair[0]]
		var pin := layer.get_node("Slot%d" % pair[1]) as Node3D
		var toys := layer.find_children("PlushShelf_*", "Node3D", false, false)
		check(toys.size() == 1 and toys[0].position.is_equal_approx(pin.position + Vector3(0, .042, -.294)), "同款实物数量与位置 %d" % pair[0])
