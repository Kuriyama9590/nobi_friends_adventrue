extends SceneTree
## 独立 A5 验收。仅使用隔离目录中的合成存档。所有结算经过生活场景的输入和帧循环。
const Life = preload("res://snow_street/life.tscn")
const LifeState = preload("res://snow_street/life_state.gd")
const District = preload("res://snow_street/district.scn")
var slot := "user://home.cfg"
var game
var sim
var checks := 0
var failures := 0
var touch_count := 0
var mouse_count := 0
var key_count := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		print("FAIL ", label)
		failures += 1
	return ok

func key(code: Key, ctrl := false) -> void:
	key_count += 1
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event, true)

func frames(count: int = 2) -> void:
	for i in count:
		await process_frame

func press(button: Button, touch := true) -> bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled, "可操作按钮 " + (button.text if button else "缺失")):
		return false
	var scroll := button.get_parent()
	while scroll and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll:
		scroll.ensure_control_visible(button)
		await frames()
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	if not check(root.get_visible_rect().has_point(point), "屏内 " + button.text):
		print("outside ", point, " ", root.get_visible_rect())
		return false
	if touch:
		touch_count += 1
		for down in [true, false]:
			var tap := InputEventScreenTouch.new()
			tap.position = point
			tap.pressed = down
			root.push_input(tap, true)
			await process_frame
	else:
		mouse_count += 1
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = point
			click.global_position = point
			click.pressed = down
			root.push_input(click, true)
	if not game.title.active and not game.welcome.active:
		game.ui.render()
	await frames(5)
	return true

func button(parent: Node, label: String) -> Button:
	for child in parent.find_children("*", "Button", true, false):
		if child.is_visible_in_tree() and child.text.begins_with(label):
			return child
	print("missing ", label, " page=", game.ui.page, " section=", game.ui.section_name)
	return null

func choose(label: String, touch := true) -> bool:
	await frames()
	return await press(button(game.ui.content, label), touch)

func menu(label: String) -> bool:
	if game.ui.page != "":
		key(KEY_ESCAPE)
	game.ui.render()
	await frames(5)
	if not game.ui.expanded:
		await press(game.ui.compact,game.ui.phone)
	await frames()
	game.ui.render()
	await frames(4)
	check(game.ui.expanded, "菜单已展开")
	return await press(game.ui.tools[game.ui.PAGES.find(label)],game.ui.phone)

func step(count: int) -> void:
	for i in count:
		game._process(0.06)

func resume() -> bool:
	if is_instance_valid(game):
		await settle_audio()
	game = Life.instantiate()
	game.user_save = slot
	if not check(change_scene_to_node(game) == OK, "启动 life.tscn"):
		return false
	await frames(3)
	game.set_process(false)
	game.ui.motion_off = true
	sim = game.sim
	if not check(game.title.active and game.title.panel.resume.visible, "标题页继续上次"):
		return false
	await press(game.title.panel.resume,game.ui.phone)
	if game.welcome.active:
		# 隔离环境直接关闭首次登记层，不读取或填写任何信息。
		game.welcome.close()
	await frames()
	print("loaded ", game.autosave.loaded, " ", sim.days.tale.key, " ", sim.days.habits.day)
	return check(not game.title.active and not game.welcome.active and not game.autosave.loaded.is_empty(), "实际续档")

func fixture(id: String, old: bool, date := 25, outside := false, unlocked := true) -> bool:
	slot = "user://home_" + id + ".cfg"
	var scene := District.instantiate()
	var s = LifeState.new(scene.get_meta("paths"))
	scene.free()
	if unlocked:
		s.days.tale.key = "end"
		s.days.purse.unlock()
	s.date = date
	s.story_seen = true
	s.minutes = 720.0
	for i in 5:
		s.people[i].zone = 1
		s.people[i].p = s.position_for(1, Vector2(5.6, 5.2), i)
		s.people[i].next_idle = 0.0
	if outside:
		s.people[4].zone = 0
		s.people[4].p = Vector2(10, 22.75)
	var cfg: ConfigFile = s.snapshot()
	var days: Dictionary = cfg.get_value("life", "days")
	if old:
		for field in ["games", "market", "mail"]:
			days.erase(field)
		cfg.set_value("life", "days", days)
	return check(cfg.save(slot) == OK, "生成合成档 " + id)

func snapshots() -> Dictionary:
	return {"date":[sim.year,sim.month,sim.date,snappedf(sim.minutes,0.00001),snappedf(sim.time,0.00001)],"team":sim.teams.duplicate(true),"selected":sim.selected,
		"bag":sim.bag.dump(),"days":sim.days.save(),"arcade":sim.arcade.duplicate(true),"tasks":sim.people.map(func(a): return a.tasks.duplicate(true))}

func equivalent(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is float:
		return absf(a-b) <= 0.000001
	if a is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not equivalent(a[k], b[k]):
				return false
		return true
	if a is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not equivalent(a[i], b[i]):
				return false
		return true
	return a == b

func save_and_open(label: String) -> bool:
	var before := snapshots()
	key(KEY_S, true)
	if game.confirming_save():
		await frames()
		await press(button(game.save_prompt, "覆盖保存"), false)
	if not check(not game.confirming_save() and sim.last_save_result == 0 and FileAccess.file_exists(slot), label + " 保存"):
		return false
	if not await resume():
		return false
	var after := snapshots()
	if after != before:
		for field in before:
			if before[field] != after[field]:
				print("diff ", label, " ", field)
				if field == "days":
					for part in before.days:
						if before.days[part] != after.days[part]:
							print("diff days.", part)
							if part == "habits":
								for name in before.days.habits:
									if before.days.habits[name] != after.days.habits[name]:
										print("diff habits.",name, " ",before.days.habits[name]," -> ",after.days.habits[name])
	return check(equivalent(before, after), label + " 重开状态一致")

func click(word: String) -> bool:
	await frames(4)
	return await press(button(game.ui.content, word), game.ui.phone)

func view_page(name: String) -> bool:
	if not await menu("生活"):
		return false
	if not await click("小家的日常"):
		return false
	if name == "周末集市" and not await click("街坊"):
		return false
	if not await click(name):
		return false
	return check(game.ui.page == name, "生活页进入 " + name)

func has_text(fragment: String) -> bool:
	for node in game.ui.content.find_children("*", "Label", true, false):
		if node.is_visible_in_tree() and fragment in node.text:
			return true
	return false


func settle_audio() -> void:
	if game.ui.page != "":
		key(KEY_ESCAPE)
	game.music.finish()
	game.chatter.silence()
	game.eve.sound.stop_all()
	await create_timer(0.18, true, false, true).timeout

func buttons() -> Array:
	var result := []
	for node in game.ui.content.find_children("*", "Button", true, false):
		if node.is_visible_in_tree():
			result.append(node.text)
	return result

func walk_until_idle(limit := 1600) -> bool:
	for i in limit:
		if sim.actor().tasks.is_empty() and sim.actor().stair < 0.:
			game.ui.render()
			return true
		step(1)
	print("walk stopped ",sim.actor().zone," ",sim.actor().p," ",sim.actor().tasks)
	return false

func local_action() -> void:
	game.ui.render()
	await frames(3)
	if game.ui.phone and game.ui.touch.first.is_visible_in_tree():
		print("touch shortcut ", game.ui.touch.first.text)
		await press(game.ui.touch.first)
	else:
		key(KEY_F)
		game.ui.render()
		await frames(4)

func day_clock(label: String) -> void:
	if await menu("时光"):
		await click(label)
		key(KEY_ESCAPE)
		step(1)

func test_gate() -> void:
	if not fixture("before",false,25,false,false) or not await resume():
		return
	if not await menu("生活"):
		return
	check(not sim.days.purse.unlocked and not buttons().any(func(t):return t.begins_with("小家的日常")),"午饭前暂不显示小家入口")

func test_mail() -> void:
	if not fixture("mail",true) or not await resume():
		return
	check(sim.days.mail.letters.is_empty() and sim.days.market.cart == -1 and not sim.days.games.active(),"缺三字段旧档默认值")
	if not await view_page("家门信箱"):
		return
	check(has_text("木信袋里还空着"),"空信袋")
	var money: int = sim.bag.money
	var carrots: int = sim.bag.kitchen_stock(sim.selected,"胡萝卜")
	var milk: int = sim.bag.kitchen_stock(sim.selected,"牛奶")
	if not await click("订货") or not await click("一锅暖汤") or not await click("确认订购"):
		return
	var cost: int = money - sim.bag.money
	print("ordered ",cost," ",sim.days.mail.letters)
	check(cost > 0 and sim.days.mail.letters.size() == 1 and sim.days.mail.unread(sim) == 0,"预付一次，今天未到")
	key(KEY_ESCAPE)
	await save_and_open("在途")
	if not await view_page("家门信箱"):
		return
	print("mail list ",buttons()," ",sim.days.mail.letters)
	if not await click("一锅暖汤"):
		return
	print("mail detail ",buttons())
	check(has_text("还在路上") and not "拆开包裹" in buttons(),"当日不能拆")
	await day_clock("23:59")
	step(20)
	check(sim.date == 26 and sim.days.mail.unread(sim) == 1,"跨日送达")
	await day_clock("09:00")
	if not await view_page("家门信箱") or not await click("信袋") or not await click("一锅暖汤"):
		return
	check(not "拆开包裹" in buttons(),"远处不能拆")
	if not await click("去玄关收件") or not check(walk_until_idle(),"实走玄关"):
		return
	print("mail arrival ",sim.actor().zone," ",sim.actor().p)
	await local_action()
	if not check(game.ui.page == "家门信箱","就地信袋入口"):
		return
	if "拆开包裹" not in buttons() and not await click("一锅暖汤"):
		return
	if not await click("拆开包裹"):
		return
	check(sim.days.mail.unread(sim) == 0 and sim.bag.money == money-cost and sim.bag.kitchen_stock(sim.selected,"胡萝卜") == carrots+2 and sim.bag.kitchen_stock(sim.selected,"牛奶") == milk+1,"只收一次，材料到账")
	key(KEY_ESCAPE)
	await save_and_open("已拆")
	await local_action()
	if await click("一锅暖汤"):
		check("拆开包裹" not in buttons() and sim.bag.kitchen_stock(sim.selected,"胡萝卜") == carrots+2,"续档无重复收货")

func test_market() -> void:
	if not fixture("closed",true) or not await resume() or not await view_page("周末集市"):
		return
	check(has_text("下次摆摊") and has_text("12 月 26 日 09:00") and has_text("原摊车照常点单"),
			"周五提示周六开市时间，原摊车仍营业")
	check(not buttons().any(func(title):return title.begins_with("开摊") or title.begins_with("去 ")) \
			and sim.days.market.cart < 0 and sim.days.market.destination < 0, "周五不派出摊行程也不能开摊")
	if not fixture("market",false,26) or not await resume() or not await view_page("周末集市"):
		return
	var destination: String = ""
	for title in buttons():
		if title.begins_with("去 "):
			destination = title
			break
	if not check(not destination.is_empty(),"周六可选摊") or not await click(destination):
		return
	print("market travel ",destination," ",sim.days.market.destination)
	if not check(walk_until_idle(),"实走北口摊车"):
		return
	print("market arrival ",sim.actor().zone," ",sim.actor().p)
	await local_action()
	if not check(game.ui.page == "周末集市","主动前往后就地管摊"):
		return
	if not await click("开摊"):
		print(buttons())
		return
	check(sim.days.market.cart >= 0 and sim.days.market.owner == sim.selected,"摊主开张")
	if "挑货与改价    ·    货架空了" in buttons():
		await click("挑货与改价")
	if not await click("胡萝卜") or not await click("-1") or not await click("挂价签"):
		print(buttons())
		return
	print("shelf ",sim.days.market.shelf," ",buttons())
	key(KEY_ESCAPE)
	await save_and_open("摊货")
	await local_action()
	if not await click("招呼 ") or not await click("打包一份"):
		print(buttons())
		return
	key(KEY_ESCAPE)
	await save_and_open("已打包")
	await local_action()
	var due: int = sim.days.market.change_due()
	var price: int = sim.days.market.shelf[0].price
	var money: int = sim.bag.money
	var carrots: int = sim.bag.kitchen_stock(sim.selected,"胡萝卜")
	print("checkout ",due," ",price," ",buttons())
	for title in buttons():
		if title.begins_with("找 ") and title.ends_with(" 枚") and title != "找 %d 枚"%due:
			await click(title)
			check(sim.bag.money == money and sim.days.market.sold == 0 and sim.bag.kitchen_stock(sim.selected,"胡萝卜") == carrots,"找错钱不扣货")
			break
	if not await click("找 %d 枚"%due):
		return
	check(sim.days.market.sold == 1 and sim.bag.money == money+price and sim.bag.kitchen_stock(sim.selected,"胡萝卜") == carrots-1,"卖出一份，到账")
	key(KEY_ESCAPE)
	await save_and_open("成交")
	await day_clock("18:00")
	check(sim.days.market.cart == -1 and sim.days.market.sold == 1,"过点自动收摊")
	await local_action()
	check(game.ui.page != "周末集市","收摊后归还旧近景")


func ready_to_find() -> bool:
	for i in 700:
		if not sim.days.games.active():
			break
		if sim.days.games.session.ready:
			return true
		step(1)
	print("hide state ",sim.days.games.session," ",sim.people.map(func(p):return [p.zone,p.p,p.tasks]))
	return false

func move_near(spot: Array) -> bool:
	var floor_id: int = spot[0]
	var target: Vector2 = spot[1]
	var place: String = {"沙发扶手旁":"沙发","圣诞树边":"圣诞树","卧室床尾":"卧室","游戏室":"游戏室"}[spot[2]]
	if not await menu("出发") or not await click("家里") or not await click(place):
		return false
	if not check(walk_until_idle() and sim.actor().zone == floor_id,"实走 " + place):
		return false
	step(3)
	print("near ",spot[2]," ",sim.actor().p," ",sim.days.games.target(sim))
	if sim.actor().p.distance_to(target) >= 1.12:
		var event := InputEventKey.new()
		event.keycode = KEY_S
		event.pressed = true
		root.push_input(event,true)
		step(4)
		event.pressed = false
		root.push_input(event,true)
		key_count += 1
		step(3)
		print("adjust ",sim.actor().p)
	return check(sim.actor().p.distance_to(target)<1.12,"进入寻找距离")

func test_games() -> void:
	if not fixture("outside",true,25,true) or not await resume() or not await view_page("家庭游戏"):
		return
	if not await click("开始躲猫猫"):
		return
	check(not sim.days.games.active() and sim.days.games.rounds == 0,"一人在外拒绝开局")
	if not fixture("play",true) or not await resume() or not await view_page("家庭游戏"):
		return
	var teams: Array = sim.teams.duplicate(true)
	var flags: Array = sim.people.map(func(p):return p.auto)
	var money: int = sim.bag.money
	if not await click("开始躲猫猫"):
		return
	if not check(sim.days.games.active() and sim.days.games.session.order.size()==4,"四人分头藏"):
		print(sim.days.games.message)
		return
	step(5)
	await save_and_open("藏人途中")
	if not check(ready_to_find(),"四人到位"):
		return
	print("ready ",sim.days.games.session)
	check(sim.days.games.target(sim)<0 and sim.days.games.session.found.is_empty(),"原地不能发现")
	if game.ui.page != "":
		key(KEY_ESCAPE)
	var order: Array = sim.days.games.session.order.duplicate()
	var spots: Array = sim.days.games.session.spots.duplicate()
	for index in [0,2,1,3]:
		var spot: Array = sim.days.games.SPOTS[spots[index]]
		if not await move_near(spot):
			return
		if not check(sim.days.games.target(sim)==order[index],"实际目标 "+spot[2]):
			return
		await local_action()
		if index == 3:
			break
		if not check(sim.days.games.active() and order[index] in sim.days.games.session.found,"找到 "+sim.HEROES[order[index]]):
			return
		var count: int = sim.days.games.session.found.size()
		check(sim.days.games.target(sim)<0 and sim.days.games.session.found.size()==count,"不可重复发现")
		if game.ui.page != "":
			key(KEY_ESCAPE)
		if index == 0:
			await save_and_open("找到一人")
			if not check(sim.days.games.session.found.size()==1,"续档保留已找"):
				return
	check(not sim.days.games.active() and sim.days.games.wins == 1 and sim.days.games.rounds == 1,"找齐结算一次")
	check(sim.teams == teams and sim.people.map(func(p):return p.auto)==flags and sim.bag.money==money,"恢复原队伍和自主状态，不发钱")
	var entries: Array = sim.days.diary.pages[20261225].lines
	check(entries.filter(func(row):return row.kind=="躲猫猫").size()==1,"日记只记一条")
	await save_and_open("完成")
	if await view_page("家庭游戏"):
		check(has_text("找齐过 1 次"),"页面胜场")
		if await click("翻翻家庭日记"):
			check(game.ui.page=="家庭日记","日记入口")

func test_travel_save() -> void:
	if not fixture("trip",false,26) or not await resume() or not await view_page("周末集市"):
		return
	for title in buttons():
		if title.begins_with("去 "):
			await click(title)
			break
	var index: int = sim.days.market.destination
	if not check(index >= 0,"已指定摊车"):
		return
	step(12)
	await save_and_open("摆摊途中")
	print("trip ",sim.days.market.destination," ",sim.actor().tasks)
	if not check(walk_until_idle(),"续档实走摊车"):
		return
	await local_action()
	print("trip shortcut ",game.ui.page," ",game.near_name)
	if not check(game.ui.page=="周末集市","主动选摊途中续档，抵达后保留管摊入口"):
		key(KEY_ESCAPE)
		if await view_page("周末集市"):
			check(button(game.ui.content,"开摊") != null,"经生活菜单仍可开摊")

func test_early_action() -> void:
	if not fixture("early",false) or not await resume() or not await view_page("家庭游戏"):
		return
	if not await click("开始躲猫猫") or not check(ready_to_find(),"原地互动前藏好"):
		return
	key(KEY_F)
	step(2)
	print("early F ",game.ui.page," eve ",game.eve.active," album ",game.keepsake.nearby()," active ",sim.days.games.active()," position ",sim.actor().p)
	check(not sim.days.games.active() or sim.days.games.session.found.is_empty(),"原地 F 无发现")
	if game.eve.active:
		key(KEY_ESCAPE)
		step(3)
		check(not game.eve.active and sim.days.games.active() and sim.days.games.session.ready,"演出退出保留本轮")
		if await move_near(sim.days.games.SPOTS[0]):
			await local_action()
			check(sim.days.games.session.found.size()==1,"演出后仍能找人")

func test_cancel() -> void:
	if not fixture("cancel",false) or not await resume() or not await view_page("家庭游戏"):
		return
	var teams: Array = sim.teams.duplicate(true)
	if not await click("开始躲猫猫") or not check(ready_to_find(),"第二组藏好"):
		return
	if not await view_page("家庭游戏") or not await click("结束这轮"):
		return
	check(not sim.days.games.active() and sim.days.games.wins == 0 and sim.teams == teams,"主动结束不算赢")
	await save_and_open("退局后")
	if not fixture("switch",false) or not await resume() or not await view_page("家庭游戏"):
		return
	if not await click("开始躲猫猫") or not check(ready_to_find(),"换人前就位"):
		return
	key(KEY_2)
	step(2)
	check(not sim.days.games.active() and sim.days.games.wins == 0,"换人退局")
	await save_and_open("换人后")

func run() -> void:
	if not check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy" and "agent-review-home" in OS.get_user_data_dir(), "隔离目录"):
		quit(2)
		return
	for path in ["life.gd","life_menu.gd","winter_days.gd","family_mail.gd","home_games.gd","weekend_market.gd"]:
		var script: Script = load("res://snow_street/" + path)
		if not check(script != null and script.can_instantiate(), "编译 " + path):
			quit(2)
			return
	var args := OS.get_cmdline_user_args()
	if "--gate" in args or "--all" in args:
		await test_gate()
	if "--games" in args or "--all" in args:
		await test_games()
	if "--early" in args or "--all" in args:
		await test_early_action()
	if "--cancel" in args or "--all" in args:
		await test_cancel()
	if "--mail" in args or "--all" in args:
		await test_mail()
	if "--trip" in args or "--all" in args:
		await test_travel_save()
	if "--market" in args or "--all" in args:
		await test_market()
	if is_instance_valid(game):
		await settle_audio()
		game.queue_free()
		await frames()
	print("HOME checks=",checks," failures=",failures," keyboard=",key_count," mouse=",mouse_count," touch=",touch_count)
	quit(1 if failures else 0)
