extends SceneTree
## 隔离副本的真实生活场景，菜单用触屏同一组 Button，滑雪发屏幕触点。无头不写相片。
const Film = preload("res://snow_street/family_film.gd")
var game
var sim
var ui
var film: Film
var count := 0
var errors := 0
var camera: Array


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "/builds/verify/" not in OS.get_user_data_dir().replace("\\", "/"):
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	count += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		errors += 1


func find_button(word: String) -> Button:
	for b: Button in ui.content.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and word in b.text:
			return b
	return null


func press(word: String) -> bool:
	var b := find_button(word)
	var ok := b != null and not b.disabled and b.custom_minimum_size.y >= 60.
	check(ok, "按钮 " + word)
	if ok:
		b.pressed.emit()
	return ok


func view() -> Array:
	return [game.yaw, game.height_m, game.distance, game.tilt, game.bird, game.camera.cull_mask]


func returned() -> bool:
	game._update_view()
	ui.render()
	return ui.visible and ui.page == "" and film.step == Film.Step.CLOSED and not game.skiing.visible \
			and not game.eve.active and not game.snapping and view() == camera and game._page_clear()


func stand() -> void:
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
		sim.people[i].zone = 1
		sim.people[i].p = Vector2(2.61 + i * .48, 11.4)
	sim.select(0)
	game._update_view()
	ui.render()


func tv() -> bool:
	game._update_view()
	ui.render()
	if ui.phone:
		ui.touch.first.pressed.emit()
	else:
		game.interact()
	var ok: bool = ui.page == Film.PAGE and film.step == Film.Step.TV and not game.skiing.visible \
			and not game.eve.active and find_button("选片") != null and find_button("滑雪") != null
	check(ok, "电视先选片或滑雪")
	return ok


func sit() -> bool:
	if not press("一起入座"):
		return false
	for i in 240:
		sim.update(.05, Vector2.ZERO, true)
		game.lounge.sync(game, .05)
		if film.step != Film.Step.WALK:
			break
	game._update_view()
	var ok: bool = film.step == Film.Step.PICK and film.viewers.all(func(id): return sim.days.furniture.seated(sim, id) >= 0)
	check(ok, "全部实走入座后开片")
	return ok


func records() -> int:
	var today: Dictionary = sim.days.diary.pages.get(Film.Diary.day(sim), {})
	return today.get("lines", []).filter(func(line): return line.kind == "沙发电影夜").size()


func tap_ski(p: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = down
		e.position = game.skiing.margin + p * game.skiing.scale_ui
		game._input(e)


func exercise() -> void:
	stand()
	camera = view()
	var teams: Array = sim.teams.duplicate(true)
	var day := Film.Diary.day(sim)
	var mate: String = sim.HEROES[1]
	var third: String = sim.HEROES[2]
	sim.actor().p = Vector2(5.29, 11.47)
	game._update_view()
	game.interact()
	if not press("橘子汽水"):
		return
	check(sim.bag.quantity(0, "橘子汽水") == 1 and not sim.bag.take_drink(1, "橘子汽水", day), "小冰箱全家日限一瓶")
	stand()
	sim.queue(3, 1, sim.people[3].p, "等朋友", "日常", "", 60.)
	var busy: Dictionary = sim.people[3].tasks[0]
	if not tv() or not press("选片"):
		return
	var locked := find_button(sim.HEROES[3])
	check(locked != null and locked.disabled, "忙人禁选")
	press(mate)
	press(third)
	check(find_button(sim.HEROES[4]).disabled, "最多三只")
	press(mate)
	check(film.viewers == [0, 2], "撤选换人")
	press(mate)
	sim.queue(1, 1, sim.people[1].p, "临时任务")
	press("一起入座")
	check(film.step == Film.Step.INVITE and sim.actor().tasks.is_empty() and sim.people[2].tasks.is_empty(), "临开场有人忙，不留半队任务")
	press(mate)
	sim.clear(1)
	game.lounge.sync(game, .05)
	press(mate)
	if not sit():
		return
	check(film.viewers == [0, 2, 1] and sim.teams == teams and is_same(sim.people[3].tasks[0], busy), "三只到座，原队和无关任务不变")
	press("递出 橘子汽水")
	press("收回")
	check(sim.bag.quantity(0, "橘子汽水") == 1, "收回不扣")
	press("递出 橘子汽水")
	var old := find_button("接住")
	press("提前离开")
	check(returned() and records() == 0 and sim.bag.quantity(0, "橘子汽水") == 1, "接住前退出还操作，不扣不记")
	if not tv() or not press("选片") or not press(mate) or not sit():
		return
	press("递出 橘子汽水")
	old.pressed.emit()
	check(film.step == Film.Step.PASS and sim.bag.quantity(0, "橘子汽水") == 1, "上一场旧按钮无效")
	var catch_button := find_button("接住")
	press("接住")
	catch_button.pressed.emit()
	check(film.step == Film.Step.CAUGHT and sim.bag.quantity(0, "橘子汽水") == 0 and not sim.bag.take_drink(0, "橘子汽水", day), "接住和连点只吃一份，日限保留")
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(returned() and records() == 0 and sim.bag.quantity(0, "橘子汽水") == 0, "接住后系统返回不复制饮料")
	check(sim.bag.buy(0, "苹果") and sim.bag.buy(0, "苹果"), "实购两份苹果")
	if not tv() or not press("选片") or not press(mate) or not sit():
		return
	press("递出 苹果")
	catch_button = find_button("接住")
	press("接住")
	catch_button.pressed.emit()
	check(sim.bag.quantity(0, "苹果") == 1, "库存充足时连点也只扣一份")
	press("看看锅里")
	if not press("把毯子盖在伙伴腿上"):
		return
	check(film.blanket and film.step == Film.Step.END, "盖毯到片尾")
	var photos: Array = sim.days.photos.duplicate(true)
	var lens: Array = [game.camera.transform, game.camera.h_offset, game.camera.fov]
	game.art.models[1].hide()
	press("拍张照")
	check(ui.notice_text == "还有伙伴没入镜，等大家坐好再试试。" and sim.days.photos == photos, "缺人拒拍")
	game.art.models[1].show()
	press("拍张照")
	check(not game.snapping and sim.days.photos == photos and ui.notice_text == "请在图形试玩中拍照", "双人同框进入原拍照流程，无头不造照片")
	check(lens == [game.camera.transform, game.camera.h_offset, game.camera.fov], "合照拒拍退回原机位和焦距")
	var finish := find_button("散场")
	if not press("散场"):
		return
	finish.pressed.emit()
	check(returned() and records() == 1 and sim.teams == teams and sim.actor().tasks.is_empty(), "正常散场记一次并还原操作")
	check(is_same(sim.people[3].tasks[0], busy) and sim.people[3].remaining < 60., "无关任务照常计时")
	var fresh = sim.get_script().new(game.district.get_meta("paths"))
	check(sim.save_at("user://film.cfg") and fresh.read_at("user://film.cfg") and fresh.bag.dump() == sim.bag.dump() \
			and fresh.days.diary.pages == sim.days.diary.pages, "沿用旧档结构保存背包和日记")
	stand()
	if not tv() or not press("选片") or not press(third) or not press(mate) or not sit():
		return
	press("递出 苹果")
	sim.bag.eat(0, "苹果")
	press("接住")
	check(film.step == Film.Step.PICK and film.item == "" and sim.bag.quantity(0, "苹果") == 0, "临时失去库存回到选择")
	press("先不吃")
	press("看看锅里")
	press("靠着睡")
	check(not film.blanket and film.step == Film.Step.END, "不带点心也能看完，不盖毯")
	ui.notice_text = ""
	press("拍张照")
	check(ui.notice_text == "请在图形试玩中拍照" and sim.days.photos == photos, "三人同框调用原拍照，未写相册")
	press("散场")
	check(returned() and records() == 2, "第二场独立结算")
	if not tv() or not press("选片") or not press(mate) or not press("一起入座"):
		return
	sim.queue(1, 1, sim.people[1].p, "散场后任务")
	var extra: Dictionary = sim.people[1].tasks[1]
	game.lounge.sync(game, .05)
	check(returned() and is_same(sim.people[1].tasks[0], extra) and sim.actor().tasks.is_empty(), "行走中追加任务只撤本次落座")
	stand()
	if not tv() or not press("选片") or not press(mate) or not sit():
		return
	game.set_hero(2)
	check(returned() and sim.selected == 2 and sim.people[0].tasks.is_empty() and sim.teams == teams, "换主角安全退出")
	stand()
	if not tv() or not press("滑雪"):
		return
	check(game.skiing.visible and game.skiing.stage == "choose" and ui.page == "", "显式切换原滑雪")
	tap_ski(Vector2(400, 368))
	tap_ski(Vector2(600, 650))
	check(game.skiing.stage == "running", "触屏开始滑雪")
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(returned() and sim.teams == teams, "滑雪暂停后返回")


func interrupts() -> void:
	stand()
	sim.days.tale.key = "daily"
	sim.teams = [[0, 1], [2, 3], [4]]
	var mate: String = sim.HEROES[1]
	var room = sim.days.furniture
	check(room.sit(sim), "先用原沙发坐下")
	for tick in 50:
		sim.update(.05, Vector2.ZERO, true)
	if not tv() or not press("选片"):
		return
	check(find_button(sim.HEROES[2]).disabled, "不单独拉走另一队成员")
	var borrowed: Dictionary = sim.actor().tasks[0]
	if not press(mate) or not sit():
		return
	ui.show_page("背包")
	check(ui.page == "背包" and film.step == Film.Step.CLOSED and is_same(sim.actor().tasks[0], borrowed) \
			and sim.people[1].tasks.is_empty(), "切页保留借座，释放新增座位")
	ui.show_page("")
	stand()
	if not tv() or not press("选片") or not press(mate) or not sit():
		return
	sim.teams = [[0], [1], [2, 3], [4]]
	game.lounge.sync(game, .05)
	check(returned() and sim.teams == [[0], [1], [2, 3], [4]] and sim.people[1].tasks.is_empty(), "中途分队不覆盖新队伍")
	if not tv() or not press("选片") or not press(mate) or not sit():
		return
	sim.date += 1
	game.lounge.sync(game, .05)
	check(returned() and records() == 0 and sim.actor().tasks.is_empty(), "跨日中止，不挂座、不补记")
	if not tv() or not press("选片") or not press(mate) or not press("一起入座"):
		return
	var new_job: Dictionary = sim.people[1].tasks[0].duplicate()
	sim.people[1].tasks[0] = new_job
	game.lounge.sync(game, .05)
	check(returned() and is_same(sim.people[1].tasks[0], new_job), "同名新任务不误删")


func touch_menu() -> void:
	stand()
	if not tv():
		return
	for word in ["选片", sim.HEROES[1], "提前离开"]:
		for i in 3:
			await process_frame
		var b := find_button(word)
		if b == null:
			check(false, "找不到触点 " + word)
			return
		ui.content.get_parent().ensure_control_visible(b)
		await process_frame
		var point := b.get_global_transform_with_canvas() * (b.size * .5)
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.pressed = down
			event.position = point
			root.push_input(event, true)
		if word == "选片":
			check(film.step == Film.Step.INVITE, "视口触点选片")
		elif word == "提前离开":
			check(returned(), "视口触点取消")
		else:
			check(film.viewers == [0, 1], "视口触点选同伴")


func run() -> void:
	game = load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	sim = game.sim
	ui = game.ui
	film = game.lounge.film
	sim.days.tale.key = "end"
	sim.date = 25
	sim.minutes = 770.
	game.tale.complete()
	ui.motion_off = true
	exercise()
	if errors == 0:
		interrupts()
	if errors == 0 and ui.phone:
		await touch_menu()
	game.queue_free()
	await process_frame
	print("SNOW_FAMILY_FILM ", count, " checks ", errors, " failures")
	quit(int(errors != 0))
