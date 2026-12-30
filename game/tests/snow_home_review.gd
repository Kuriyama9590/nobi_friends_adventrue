extends SceneTree
## 独立 A5 验收。仅使用隔离目录中的合成存档。所有结算经过生活场景的输入和帧循环。
const Life = preload("res://snow_street/life.tscn")
const LifeState = preload("res://snow_street/life_state.gd")
const District = preload("res://snow_street/district.scn")
const Choices = preload("res://snow_street/friend_habits_choices.gd")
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
	if not ok:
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

func find_button(parent: Node, label: String, exact := false, allow_disabled := false) -> Button:
	if parent == null or not is_instance_valid(parent):
		return null
	for child in parent.find_children("*", "BaseButton", true, false):
		var b := child as Button
		if b != null and is_instance_valid(b) and not b.is_queued_for_deletion() and b.is_visible_in_tree() and (allow_disabled or not b.disabled):
			if (exact and b.text == label) or (not exact and b.text.begins_with(label)):
				return b
	return null

func button(parent: Node, label: String) -> Button:
	var b := find_button(parent, label, false, true)
	if b == null and label != "接上最后一拍":
		print("missing ", label, " page=", game.ui.page, " section=", game.ui.section_name)
	return b

func choose_destination(label: String) -> bool:
	var b := find_button(game.ui.content, label, true)
	if b != null:
		return await press(b, game.ui.phone)
	for area in game.ui.daily.GROUPS:
		var tab := find_button(game.ui.content, area, true)
		if tab == null or not await press(tab, game.ui.phone):
			continue
		b = find_button(game.ui.content, label, true)
		if b != null:
			return await press(b, game.ui.phone)
	return await press(null, game.ui.phone)

func choose_folded(label: String) -> bool:
	var b := find_button(game.ui.content, label)
	if b == null:
		var more := find_button(game.ui.content, "其他选择", true)
		if more != null:
			await press(more, game.ui.phone)
			b = find_button(game.ui.content, label)
	return await press(b, game.ui.phone)

func choose(label: String, touch := true) -> bool:
	await frames()
	return await press(button(game.ui.content, label), touch)

func menu(label: String) -> bool:
	if game.ui.page != "":
		key(KEY_ESCAPE)
	game.ui.render()
	await frames(5)
	if not game.ui.expanded:
		await press(game.ui.compact)
	await frames()
	game.ui.render()
	await frames(4)
	check(game.ui.expanded, "菜单已展开")
	return await press(find_button(game.ui.drawer.drawer, label), game.ui.phone)

func step(count: int) -> void:
	for i in count:
		game._process(0.06)

func resume() -> bool:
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
	await press(game.title.panel.resume)
	if game.welcome.active:
		# 隔离环境直接关闭首次登记层，不读取或填写任何信息。
		game.welcome.close()
	await frames()
	print("loaded ", game.autosave.loaded, " ", sim.days.tale.key, " ", sim.days.habits.day)
	return check(not game.title.active and not game.welcome.active and not game.autosave.loaded.is_empty(), "实际续档")

func fixture(id: String, old: bool, photos := false, date := 25) -> bool:
	slot = "user://home_" + id + ".cfg"
	var scene := District.instantiate()
	var s = LifeState.new(scene.get_meta("paths"))
	scene.free()
	s.days.tale.key = "end"
	s.days.purse.unlock()
	s.date = date
	s.story_seen = true
	s.minutes = 720.0
	for i in 5:
		s.people[i].zone = 1
		s.people[i].p = s.position_for(1, Vector2(5.6, 5.2), i)
		s.people[i].next_idle = 0.0
	var cfg: ConfigFile = s.snapshot()
	var days: Dictionary = cfg.get_value("life", "days")
	if old:
		# 没有衣橱的年代，背包里仍是一份 v1 的购物余额。
		cfg.set_value("life","bag",s.bag.dump())
		for field in LifeState.Days.FAMILY.keys() + ["purse"]:
			days.erase(field)
	if photos:
		# 无头环境下仅构造照片索引，专门检验换机缺图的路径。
		days.photos = [{"id":"1001","label":"前院合影"}, {"id":"1002","label":"厨房合影"}]
		days.diary = {"version":1,"pages":{20261231:{"lines":[],"photos":["1001","1002"],"cover":"1001","sticker":0}}}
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
	if not await click(name):
		return false
	return check(game.ui.page == name, "生活页进入 " + name)

func has_text(fragment: String) -> bool:
	for node in game.ui.content.find_children("*", "Label", true, false):
		if node.is_visible_in_tree() and fragment in node.text:
			return true
	return false

func equip(ids: Array) -> void:
	await menu("编队")
	await click("各自行动")
	key(KEY_ESCAPE)
	for i in ids:
		key(KEY_1 + i)
		await menu("编队")
		await click("自由活动")
		key(KEY_ESCAPE)
		check(sim.people[i].auto, "开启自由活动 " + sim.HEROES[i])
	key(KEY_5)
	step(3)

func invitation() -> Dictionary:
	for i in 700:
		if not sim.days.habits.invite.is_empty() and sim.time >= sim.days.habits.invite.start:
			break
		step(1)
	var row: Dictionary = sim.days.habits.invite.duplicate(true)
	print("invite ", row, " t=", sim.time, " selected=", sim.selected)
	check(not row.is_empty() and sim.time >= row.get("start", INF), "自由活动自然邀请")
	return row

func open_offer() -> bool:
	var shortcut: Button = game.ui.habits_menu.shortcut
	if not check(shortcut.visible and game.ui.page == "" and sim.pace > 0.0, "未抢焦点，邀请快捷入口可见"):
		return false
	await press(shortcut, game.ui.phone)
	return check(game.ui.page == "伙伴心情", "快捷入口到伙伴心情")

func habit_flow() -> void:
	if not await fixture("old", true) or not await resume():
		return
	check(sim.bag.money == 150 and sim.days.purse.coins == 150, "旧档只继承一份萝卜币")
	check(sim.days.purse.unlocked and sim.days.diary.pages.is_empty() and sim.days.habits.memory == [[],[],[],[],[]], "旧档无虚构经历")
	var bag: Dictionary = sim.bag.dump()
	var purse: Dictionary = sim.days.purse.save()
	var rooms: Array = sim.days.placed.duplicate(true)
	await equip([2,4])
	var offer := invitation()
	if offer.is_empty() or not await open_offer():
		return
	check(offer.lead == 2 and offer.mate == 4 and sim.selected == 4, "Bibi 邀 Yesbi")
	key(KEY_SPACE)
	step(8)
	var accept := button(game.ui.content, "一起去")
	if accept == null or not is_instance_valid(accept):
		check(false, "暂停时一起去按钮存在")
		return
	print("paused pace=", sim.pace, " button_disabled=", accept.disabled, " can_accept=", sim.days.habits.can_accept(sim))
	check(sim.pace == 0.0 and not sim.days.habits.can_accept(sim), "暂停时禁止接受")
	if not accept.disabled:
		await press(accept, game.ui.phone)
		check(sim.days.habits.runs.is_empty() and sim.days.habits.invite.id == offer.id, "暂停时点击不执行")
		check(false, "暂停中一起去按钮仍显示可点")
	key(KEY_SPACE)
	step(3)
	await choose_folded("稍后")
	check(sim.days.habits.invite.id == offer.id and sim.days.habits.invite.start > sim.time, "稍后保留原邀请")
	key(KEY_ESCAPE)
	if not await save_and_open("稍后"):
		return
	sim.pace = 4.0
	var again := invitation()
	if again.is_empty() or not await open_offer():
		return
	check(again.id == offer.id, "稍后只问同一件事")
	await click("一起去")
	step(4)
	check(sim.days.habits.runs.has(2) and game.ui.page == "", "接受后两只独立行程")
	if not await save_and_open("赴约中"):
		return
	sim.pace = 2.0
	for i in 500:
		step(1)
		if not sim.days.habits.runs.has(2):
			break
	var day: int = sim.days.Diary.day(sim)
	var lines: Array = sim.days.diary.pages.get(day, {}).get("lines", [])
	print("finished ", lines, " ", sim.days.habits.recent)
	check(lines.size() == 1 and lines[0].who == [2,4] and lines[0].kind == "生活邀约", "两只实际完成入册一次")
	check(sim.days.habits.memory[2].size() == 1 and sim.days.habits.memory[4].size() == 1 and sim.days.habits.memory[0].is_empty(), "只有参与者记住")
	check(sim.bag.dump() == bag and sim.days.purse.save() == purse and sim.days.placed == rooms, "自主活动无消费或改装")
	if not await save_and_open("赴约后"):
		return
	await view_page("家庭日记")
	check(has_text("生活邀约"), "日记显示完成的邀请")
	key(KEY_ESCAPE)
	sim.pace = 4.0
	again = invitation()
	if again.is_empty() or not await open_offer():
		return
	await choose_folded("这次不了")
	key(KEY_ESCAPE)
	check(sim.days.habits.invite.is_empty(), "婉拒收起邀请")
	step(70)
	check(sim.days.habits.invite.is_empty() and sim.days.diary.pages[day].lines.size() == 1, "婉拒不补记也不立刻重发")
	again = invitation()
	if again.is_empty() or not await open_offer():
		return
	await click("一起去")
	step(2)
	key(KEY_3)
	step(2)
	check(sim.days.habits.runs.is_empty() and sim.days.diary.pages[day].lines.size() == 1, "切人接手中断无虚假回忆")

func photo_flow() -> void:
	if not await fixture("photos", false, true, 31) or not await resume():
		return
	await view_page("家庭日记")
	check(has_text("这台设备上还没有这张照片") and has_text("0 件小事"), "只留照片的日期，缺图仍可翻页")
	await click("下一张")
	await click("设为封面")
	await click("贴张贴纸")
	await click("胡萝卜")
	var page: Dictionary = sim.days.diary.pages[20261231]
	check(page.cover == "1002" and page.sticker == 4 and page.lines.is_empty(), "手选封面和贴纸")
	key(KEY_ESCAPE)
	key(KEY_P)
	step(2)
	check(sim.days.photos.size() == 2 and page.photos.size() == 2 and not game.snapping, "无头拍照无幽灵记录")
	if not await save_and_open("封面"):
		return
	await menu("时光")
	await click("23:59")
	key(KEY_ESCAPE)
	step(25)
	check(sim.year == 2027 and sim.month == 1 and sim.date == 1 and sim.days.diary.dates() == [20261231], "跨年不补空白页")
	await view_page("家庭日记")
	await click("‹ 前一页")
	check(game.ui.family_pages.photo == "1002" and sim.days.diary.pages[20261231].sticker == 4, "前一页按新封面恢复")
	await click("今天")
	check(game.ui.family_pages.key == 20270101 and not sim.days.diary.pages.has(20270101), "仅回看不造记录")
	key(KEY_ESCAPE)

func kitchen_flow() -> void:
	if not await fixture("kitchen", false) or not await resume():
		return
	await menu("出发")
	if not await choose_destination("厨房"):
		check(false, "厨房出发")
		return
	for i in 320:
		step(1)
		if sim.people.all(func(a): return a.tasks.is_empty()):
			break
	key(KEY_F)
	step(2)
	check(game.ui.page == "家庭厨房", "厨房 F")
	if not await click("食谱") or not await click("汤与炖菜") or not await click("胡萝卜浓汤") or not await click("一起动手") or not await click("展开  更换搭档与分工") or not await click("Bobo") or not await click("分工好了"):
		check(false, "厨房选择搭档")
		return
	if not await click("切好配菜") or not await click("沿锅边搅拌") or not await click("舀一勺尝味"):
		check(false, "厨房完成煮汤")
		return
	check(sim.days.kitchen.entries.size() == 1 and sim.days.kitchen.practice(0) == 1 and sim.days.kitchen.practice(1) == 1, "搭档做汤熟练度各一次")
	check(sim.bag.quantity(6,"胡萝卜") == 0 and sim.bag.quantity(6,"牛奶") == 0, "只扣一锅材料")
	if not await click("收藏画片") and not await click("翻画片"):
		check(false, "厨房收藏画片")
		return
	if not await click("展开  上桌、送给伙伴或试味") or not await click("Bobo 尝尝"):
		check(false, "厨房试吃")
		return
	await frames(4)
	check(game.ui.kitchen_menu.screen == "出锅" and game.ui.kitchen_menu.drawer == "偏爱", "试味成功自动展开偏爱")
	if not await press(find_button(game.ui.content, "Bobo", true), game.ui.phone):
		check(false, "自动展开后的精确偏爱按钮")
		return
	check(sim.days.kitchen.favorites.get(1, -1) == 0, "Bobo 偏爱记录成功")
	if not await click("收起  记录最喜欢的做法与改良建议"):
		check(false, "手动收起偏爱")
		return
	check(game.ui.kitchen_menu.drawer == "" and find_button(game.ui.content, "Bobo", true) == null, "收起后隐藏偏爱按钮")
	if not await click("展开  记录最喜欢的做法与改良建议"):
		check(false, "手动展开偏爱")
		return
	check(game.ui.kitchen_menu.drawer == "偏爱" and find_button(game.ui.content, "Bobo", true) != null, "手动展开恢复偏爱按钮")
	if not await click("便当与留饭"):
		check(false, "厨房记录偏好")
		return
	if not await click("换一位伙伴") or not await press(find_button(game.ui.content, "Bobo", true), game.ui.phone) or not await click("换饭盒或留饭") or not await click("留饭") or not await click("装好这一份"):
		check(false, "厨房装留饭")
		return
	print("kitchen entry ", sim.days.kitchen.entries[0].chef, " helper=", sim.days.kitchen.entries[0].helper, " packs=", sim.days.kitchen.packs.size())
	check(sim.days.kitchen.packs.size() == 1 and sim.days.kitchen.packs[0].who == 1, "留饭交给 Bobo")
	key(KEY_ESCAPE)
	if not await save_and_open("家人合做"):
		return
	key(KEY_F)
	if not await click("手记与饭盒") or not await click("手记    ·"):
		check(false, "厨房打开手记")
		return
	if not await click("我的拿手菜") or not await click("回到手记"):
		check(false, "厨房打开拿手菜并返回")
		return
	check(sim.days.kitchen.practice(0) == 1 and sim.days.kitchen.practice(1) == 1 and sim.days.kitchen.practice(2) == 0, "反复翻页不涨熟练度")
	check(sim.days.habits.memory[0].size() > 0 and sim.days.habits.memory[1].size() > 0 and sim.days.habits.memory[2].is_empty(), "厨房经历仅参与者记住")
	key(KEY_ESCAPE)
	key(KEY_2)
	key(KEY_F)
	await click("饭盒")
	await click("吃这一份")
	check(sim.days.kitchen.packs.is_empty() and sim.days.kitchen.entries[0].used == 1, "吃完留饭仅扣一份")
	key(KEY_ESCAPE)

func clock(to: String) -> void:
	await menu("时光")
	await click(to)
	key(KEY_ESCAPE)
	step(1)

func memory_flow() -> void:
	if not await fixture("memory", false, false, 30) or not await resume():
		return
	await menu("出发")
	if not await choose_destination("厨房"):
		check(false, "共同回忆厨房出发")
		return
	for i in 350:
		step(1)
		if sim.people.all(func(a): return a.tasks.is_empty()):
			break
	key(KEY_F)
	if not await click("食谱") or not await click("汤与炖菜") or not await click("胡萝卜浓汤") or not await click("一起动手") or not await click("展开  更换搭档与分工") or not await click("Bobo") or not await click("分工好了"):
		check(false, "共同回忆厨房选择搭档")
		return
	if not await click("交给Bobo收尾"):
		check(false, "共同回忆厨房收尾")
		return
	key(KEY_ESCAPE)
	check(sim.days.bonds.events.size() == 1 and sim.days.bonds.events[0].who == [0,1], "共同经历只记实际搭档")
	for id in [0,1]:
		key(KEY_1 + id)
		await menu("编队")
		await click("自由活动")
		key(KEY_ESCAPE)
	key(KEY_1)
	await clock("23:59")
	step(50)
	var bonds = sim.days.bonds
	print("memory offer ", bonds.invite, " ", bonds.action)
	if not check(not bonds.invite.is_empty() and bonds.invite.lead == 1 and bonds.invite.mate == 0, "次日 Bobo 主动回想做饭"):
		return
	if not await save_and_open("回想前"):
		return
	var shortcut: Button = game.ui.bonds_menu.shortcut
	step(3)
	if not check(shortcut.visible, "共同回忆入口"):
		return
	await press(shortcut, game.ui.phone)
	await click("其他选择")
	await click("换人先来")
	check(sim.days.bonds.invite.lead == 0, "交换发起者")
	await click("一起回想")
	step(10)
	check(sim.days.bonds.action.get("accepted", false), "回想动画进行中")
	if not await save_and_open("回想中"):
		return
	step(140)
	check(sim.days.bonds.invite.is_empty() and sim.days.bonds.replies.size() == 1 and sim.days.bonds.replies[0].answer == "accept", "恢复回想只完成一次")
	var lines: Array = sim.days.diary.pages.get(20261231,{}).get("lines",[])
	check(lines.size() == 1 and lines[0].kind == "共同回忆" and lines[0].who == [0,1], "回忆写入次日日记")
	await clock("23:59")
	step(50)
	check(sim.days.bonds.invite.is_empty() and sim.days.bonds.replies.size() == 1, "不反复回想同一件事")

func week() -> void:
	if not await fixture("week", false) or not await resume():
		return
	await equip([0,1,2,3,4])
	var initial: Dictionary = sim.bag.dump()
	var wallet: Dictionary = sim.days.purse.save()
	var room: Array = sim.days.placed.duplicate(true)
	var solos: Array = [[],[],[],[],[]]
	var pairs: Array = [[],[],[],[],[]]
	var offered := 0
	var interrupted := 0
	var completed := 0
	var expired := 0
	var previous := ""
	var repeats := 0
	var last_id := -1
	for day in 7:
		key(KEY_1 + ((day+4)%5))
		await clock("09:00")
		sim.pace = 4.0
		var seen := []
		var seen_ids := []
		var date: int = sim.days.Diary.day(sim)
		for frame in 1750:
			step(1)
			var h = sim.days.habits
			for row in h.runs.values():
				if row.mate < 0 and row.elapsed > 0.0 and row.index not in solos[row.lead]:
					solos[row.lead].append(row.index)
			if h.invite.is_empty() or h.invite.id == last_id:
				continue
			last_id = h.invite.id
			var row: Dictionary = h.invite.duplicate(true)
			seen_ids.append(last_id)
			var tag := "%d:%d:%d" % [row.lead,row.mate,row.index]
			if tag == previous:
				repeats += 1
			previous = tag
			seen.append(tag)
			offered += 1
			if offered % 5 == 0:
				expired += 1
				continue
			if not await open_offer():
				continue
			await click("一起去")
			step(1)
			if not h.runs.has(row.lead):
				check(false, "邀约没有开始 " + tag)
				continue
			if offered % 4 == 0:
				key(KEY_1 + int(row.lead))
				step(1)
				check(not h.runs.has(row.lead), "切人后解除邀约")
				key(KEY_1 + ((day+4)%5))
				interrupted += 1
			else:
				for k in 420:
					step(1)
					if not h.runs.has(row.lead):
						break
				var recent: Array = h.recent[row.lead]
				if recent.any(func(item): return item.day == date and item.mate == row.mate and item.index == row.index):
					completed += 1
					pairs[row.lead].append(row.mate)
				else:
					check(false, "已接受的邀请未完成 " + tag)
		check(seen.size() <= 3 and sim.days.habits.count == seen.size(), "当日邀约上限和发起数")
		check(sim.bag.dump() == initial and sim.days.purse.save() == wallet and sim.days.placed == room, "自主无扣费或改装")
		check(sim.teams == [[0],[1],[2],[3],[4]], "不改分队")
		print("day ", date, " offers=", seen, " ids=", seen_ids, " diary=", sim.days.diary.pages.get(date,{}).get("lines",[]).size())
		await clock("23:59")
		step(12)
		check(sim.days.Diary.day(sim) != date and sim.days.habits.count <= 1, "跨日重置")
		if day in [0,3,6]:
			if not await save_and_open("第 %d 天结束" % (day+1)):
				return
	print("WEEK offers=",offered," completed=",completed," interrupted=",interrupted," expired=",expired," repeats=",repeats," solo=",solos," pairs=",pairs)
	check(offered == completed + interrupted + expired, "邀请数量与结果一致")

func offlines() -> void:
	if not await fixture("offline", false) or not await resume():
		return
	await equip([2,4])
	var row := invitation()
	if row.is_empty() or not await open_offer():
		return
	await click("一起去")
	step(3)
	if not await save_and_open("离线前"):
		return
	var before := snapshots()
	var previous: String = game.autosave.loaded
	for offset in [1,7,30]:
		slot = "user://return_%d.cfg" % offset
		var cfg := ConfigFile.new()
		check(cfg.load(previous) == OK, "读取隔离进度")
		cfg.set_value("life","saved_ms",int(Time.get_unix_time_from_system()*1000.0) - offset*86400000)
		check(cfg.save(slot) == OK, "合成 %d 天前的存档时间戳" % offset)
		if not await resume():
			return
		check(equivalent(snapshots(),before), "%d 天前时间戳恢复同一进度，无离线扣除和堆积" % offset)
		check(sim.days.habits.runs.has(row.lead) and sim.days.habits.runs[row.lead].id == row.id, "恢复原邀约")
		step(320)
		check(not sim.days.habits.runs.has(row.lead), "恢复后可以继续完成")
		print("OFFLINE days=",offset," date=",sim.days.Diary.day(sim)," clock=",sim.clock_text())

func run() -> void:
	if not check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy" and "agent-review-home" in OS.get_user_data_dir(), "隔离目录"):
		quit(2)
		return
	for path in ["life.gd","life_menu.gd","kitchen_menu.gd","friend_habits.gd","winter_days.gd","family_mail.gd","weekend_market.gd","family_bonds.gd"]:
		var script: Script = load("res://snow_street/" + path)
		if not check(script != null and script.can_instantiate(), "编译 " + path):
			quit(2)
			return
	var args := OS.get_cmdline_user_args()
	if "--memory" in args:
		await memory_flow()
	if "--offline" in args:
		await offlines()
	if "--week" in args:
		await week()
	if "--habit" in args or "--all" in args:
		await habit_flow()
	if "--photo" in args or "--all" in args:
		await photo_flow()
	if "--kitchen" in args or "--all" in args:
		await kitchen_flow()
	print("HOME checks=",checks," failures=",failures," keyboard=",key_count," mouse=",mouse_count," touch=",touch_count)
	quit(1 if failures else 0)
