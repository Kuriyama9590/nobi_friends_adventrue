extends SceneTree
## 第六批 30。用自造的满册旧档联走周末摊位、旅行交换、跨年订单和点灯。
const Life = preload("res://snow_street/life.tscn")
const Sim = preload("res://snow_street/life_state.gd")
const Market = Sim.Days.Market
const Craft = Sim.Days.Craft
const Calendar = Sim.Days.Calendar
const Mail = Sim.Days.Mail
const Travel = Mail.Travel
const Diary = Mail.Diary
const OLD := "user://full96.cfg"
const BACKUP := "user://full96_backup.cfg"
const STEP := "user://delivery_step.cfg"
var game
var sim: Sim
var ui
var checks := 0
var errors := 0
var original := ""


func _initialize() -> void:
	var base := ProjectSettings.globalize_path("res://builds/verify").replace("\\", "/").simplify_path().to_lower().trim_suffix("/") + "/"
	var data := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "--isolated" not in args or "--free-life" not in args or not data.begins_with(base):
		printerr("只允许在独立工程 builds/verify 下隔离、无头、静音运行")
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	print("OK " if ok else "FAIL ", label)
	if not ok:
		errors += 1
	return ok


func button(prefix: String) -> Button:
	for b: Button in ui.content.find_children("*", "Button", true, false):
		if not b.disabled and b.text.begins_with(prefix):
			return b
	return null


func press(prefix: String) -> bool:
	var b := button(prefix)
	if not check(b != null, "按钮 " + prefix):
		return false
	b.pressed.emit()
	return true


func has_text(words: String) -> bool:
	for label: Label in ui.content.find_children("*", "Label", true, false):
		if words in label.text:
			return true
	return false


func at(i: int, place: String) -> void:
	var spot: Array = sim.Plan.PLACES[place]
	sim.people[i].zone = spot[0]
	sim.people[i].p = Vector2(spot[1], spot[2])


func reload_step(label: String) -> bool:
	var old := sim.days.get_instance_id()
	var bag := sim.bag.dump().duplicate(true)
	var before := sim.days.save().duplicate(true)
	return check(sim.save_at(STEP) and sim.read_at(STEP) and sim.days.get_instance_id() != old
			and sim.days.save() == before and sim.bag.dump() == bag, "整档重读核对家庭与背包 " + label)


func legacy() -> bool:
	sim.days.tale.key = Sim.Days.Tale.DAILY
	sim.days.purse.unlock()
	sim.teams = [[0, 1], [2, 3], [4]]
	sim.select(0)
	sim.year = 2026
	sim.month = 12
	sim.date = 26
	sim.minutes = 540.
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
		at(i, "客厅")
	var cfg := sim.snapshot()
	var days: Dictionary = cfg.get_value("life", "days")
	for key in ["calendar", "mail"]:
		days.erase(key)
	for key in ["destination", "traveler", "recipe_cards"]:
		days.market.erase(key)
	var draft := Craft.new()
	if not check(draft.stamp(0, Vector2i(70, 70), 0), "准备同名旧作和未完成草稿"):
		return false
	var entries: Array = []
	for id in 96:
		var work := {"id": id, "design": draft.draft.duplicate(true), "owner": 0,
				"state": Craft.HOME, "slot": -1, "history": [[Craft.MADE, 0, -1, 20261225]]}
		if id == 0:
			work.owner = 2
			work.history.append([Craft.GIFT, 0, 2, 20261225])
		elif id == 1:
			work.state = Craft.SHELF
			work.slot = 0
			work.history.append([Craft.SHELF, 0, 0, 20261225])
		elif id == 95:
			work.state = Craft.MARKET
			work.history.append([Craft.MARKET, 0, -1, 20261226])
		entries.append(work)
	days.craft = {"version": 1, "entries": entries, "draft": draft.draft}
	cfg.set_value("life", "days", days)
	if not check(cfg.save(OLD) == OK and DirAccess.copy_absolute(OLD, BACKUP) == OK, "合成 v1 满册并独立复制"):
		return false
	original = FileAccess.get_sha256(OLD)
	if not check(original != "" and FileAccess.get_sha256(BACKUP) == original and sim.read_at(BACKUP), "校验后只读备份迁移"):
		return false
	var book := sim.days.craft
	check(sim.days.mail.letters.is_empty() and sim.days.calendar.records.is_empty()
			and sim.days.market.recipe_cards.is_empty() and sim.days.market.destination == -1, "旧档不补造活动和信件")
	check(book.entries == entries and book.next_id == 96 and book.unsold_count() == 96, "保留所有编号、原归属和展架")
	var before := book.save()
	check(book.finish(sim) == -1 and book.save() == before, "未售满册不能完成，草稿未丢")
	return true


func weekend() -> void:
	var market := sim.days.market
	for i in sim.TASK_LIMIT:
		sim.queue(1, 1, sim.people[1].p, "原行程%d" % i)
	var group := sim.people.duplicate(true)
	check(not market.travel(sim, 0) and sim.people == group and market.destination == -1, "同行满载拒绝整队前往，无假目的地")
	sim.people[1].tasks.pop_back()
	check(market.travel(sim, 0) and sim.people[1].tasks.size() == sim.TASK_LIMIT
			and sim.people[1].tasks.slice(0, -1) == group[1].tasks.slice(0, -1), "腾一格后只追加")
	for i in [0, 1]:
		sim.clear(i)
		sim.people[i].zone = 0
		sim.people[i].p = Market.landing(0) + Vector2(i * .3, 0)
	var funds := sim.bag.money
	var before := sim.days.craft.save()
	const KEY := "c:95:0"
	check(market.open_stall(sim, 0) and market.list_good(sim, KEY, 11), "96 号按原编号挂价")
	check(not sim.days.craft.take_back(sim, 95) and market.unlist(sim, KEY), "价签未撤不能取回，撤下不耗物")
	check(market.list_good(sim, KEY, 11) and market.greet(sim) and market.pack(sim, KEY)
			and not market.checkout(sim, 8) and market.unpack(sim) and market.pack(sim, KEY), "错找零和反悔不结算")
	check(market.close(sim) and not market.close(sim) and not market.checkout(sim, 9)
			and market.turn == 0 and sim.bag.money == funds and sim.days.craft.save() == before, "带包撤摊不扣货、不扣客流")
	if not check(market.open_stall(sim, 0) and market.list_good(sim, KEY, 11)
			and market.greet(sim) and market.pack(sim, KEY), "重开同摊再打包"):
		return
	ui.show_page("周末集市")
	var stale := button("找 9 枚")
	if not check(stale != null, "打包后找零入口") or not reload_step("在途 96 号"):
		return
	market = sim.days.market
	ui.rebuild()
	stale.pressed.emit()
	check(market.ticket == KEY and sim.bag.money == funds, "重读旧按钮不能结账")
	stale = button("找 9 枚")
	if not check(stale != null and market.unpack(sim) and market.pack(sim, KEY), "同价同货换包"):
		return
	stale.pressed.emit()
	check(market.ticket == KEY and sim.bag.money == funds and market.turn == 0, "重包后仍可见的旧找零按钮失效")
	ui.rebuild()
	if not press("找 9 枚"):
		return
	var book := sim.days.craft
	check(market.sold == 1 and market.turn == 1 and market.revenue == 11 and sim.bag.money == funds + 11
			and market.shelf.is_empty() and not market.checkout(sim, 9), "只成交一次，摘掉旧价签")
	check(book.entry(95).state == Craft.SOLD and book.entry(95).owner == -1
			and book.entry(95).history.back() == [Craft.SOLD, 0, -1, 0] and book.unsold_count() == 95, "仅售出 96 号，保留原主流水")
	ui.show_page("")
	if not reload_step("已售 96 号"):
		return
	book = sim.days.craft
	market = sim.days.market
	if not check(book.finish(sim) == 96 and book.next_id == 97 and book.unsold_count() == 96, "售后完成 97 号"):
		return
	check(book.entries.slice(0, 95) == before.entries.slice(0, 95) and book.displayed(0) == 1
			and book.entry(0).owner == 2 and book.entry(96).owner == 0, "同名作品不串号，保留旧展架和赠送")
	check(not market.list_good(sim, KEY, 11) and not book.consign(sim, 95) and not book.gift(sim, 95, 1), "旧键不能卖新作或转送已售作品")
	check(book.gift(sim, 96, 1) and not book.consign(sim, 96) and book.entry(96).owner == 1, "97 号赠送后原主不能交摊")
	check(market.list_good(sim, "g:0:0", 1) and market.greet(sim) and market.pack(sim, "g:0:0"), "闭市前最后一包蔬果")
	var bag := sim.bag.dump().duplicate(true)
	sim.minutes = 1019.99
	ui.show_page("周末集市")
	stale = button("找 9 枚")
	sim.update(.06, Vector2.ZERO, true)
	if check(stale != null, "闭市前仍有找零入口"):
		stale.pressed.emit()
	check(not market.checkout(sim, 9) and market.cart == -1 and market.ticket == ""
			and market.sold == 1 and sim.bag.dump() == bag, "17 点取消未成交报价，保留库存和实收")
	ui.show_page("")
	for i in 3:
		ui.show_page("周末集市")
		check(has_text("12 月 27 日 09:00") and button("去家庭厨房备货") != null, "周六收摊后可为周日备货")
		ui.show_page("")
	if not reload_step("收摊进出三次"):
		return
	check(sim.bag.money == funds + 11 and sim.days.market.turn == 1 and sim.days.market.revenue == 11
			and sim.days.craft.entry(96).owner == 1, "重读不重算")
	sim.date = 27
	check(sim.days.market.next_session(sim) == 20270102, "错过周日指向跨年后首个周六")
	sim.queue(1, 0, sim.people[1].p, "先等伙伴")
	ui.show_page("家门信箱")
	check(press("去玄关收件") and sim.people[1].tasks.size() == 2 and sim.people[1].tasks[0].label == "先等伙伴"
			and sim.actor().tasks.back().label == "家门信箱", "去玄关只排到现有任务后面")
	for i in [0, 1]:
		sim.clear(i)
	at(0, "家门信箱")
	var mail := sim.days.mail
	if not check(mail.letters.size() == 1 and mail.open(sim, mail.serial), "只收到一封真实赠送来信"):
		return
	check(sim.days.craft.letter_note(mail.find(mail.serial), Diary.day(sim)) == Vector2i(96, 1)
			and mail.respond(sim, mail.serial, 0) and not mail.respond(sim, mail.serial, 0), "回信只认 97 号及本次赠送，不能重复回信")


func exchange() -> void:
	sim.date = 30
	sim.minutes = 540.
	at(0, "厨房")
	var kitchen := sim.days.kitchen
	var id := kitchen.cook(sim, kitchen.Recipes.recipe("胡萝卜浓汤"))
	if not check(id >= 0 and kitchen.pack(sim, id, 0, "竹编盒", 0), "本人便当留出一格"):
		return
	at(0, "家门信箱")
	var mail := sim.days.mail
	var bag := sim.bag.dump().duplicate(true)
	ui.show_page("家门信箱")
	if not press("旅商") or not press("山坡暖灯") or not press("胡萝卜浓汤"):
		return
	var old := button("交给旅行商人")
	if not check(old != null, "交换确认入口") or not press("换一格") or not press("胡萝卜浓汤"):
		return
	old.pressed.emit()
	check(kitchen.packs.size() == 1 and kitchen.entries[id].used == 0 and not Travel.sent(mail, 20261230), "重选同一格后旧确认失效")
	old = button("交给旅行商人")
	if not press("交给旅行商人"):
		return
	old.pressed.emit()
	var letter := Travel.letter(mail, 0)
	if not check(not letter.is_empty() and kitchen.packs.is_empty() and kitchen.entries[id].used == 1
			and sim.bag.dump() == bag and not mail.open(sim, letter.id), "只换一格，不提前收取"):
		return
	ui.show_page("")
	if not reload_step("换物未收"):
		return
	mail = sim.days.mail
	check(not Travel.available(mail, 20261230) and sim.days.calendar.day_info(sim, 20261231).letters == [letter.id], "当日限一次，日程显示次日到货")
	sim.minutes = 1439.99
	sim.update(.06, Vector2.ZERO, true)
	check(Diary.day(sim) == 20261231 and mail.open(sim, letter.id) and not mail.open(sim, letter.id)
			and Travel.stamped(mail) == 1 and sim.bag.quantity(6, "胡萝卜") == bag.boxes[6].get("胡萝卜", 0) + 2, "自然午夜只收一篮和一枚邮戳")
	ui.show_page("冬日日历")
	ui.calendar_menu._pick(20261230)
	check(press("下次来访") and ui.calendar_menu._chosen == 20270106, "错过旅商可翻到下周三")
	ui.calendar_menu._pick(20261227)
	check(press("下次集市") and ui.calendar_menu._chosen == 20270102, "错过集市可翻到下一场")
	ui.show_page("")


func year_end() -> void:
	sim.minutes = 540.
	for i in 5:
		at(i, "客厅")
	var mail := sim.days.mail
	var funds := sim.bag.money
	ui.show_page("家门信箱")
	if not press("订货") or not press("一锅暖汤"):
		return
	var stale := button("确认订购")
	if not check(stale != null and has_text("2027 年 1 月 1 日"), "12 月 31 日预告跨年送达"):
		return
	sim.select(1)
	stale.pressed.emit()
	check(sim.bag.money == funds and mail.serial == 2, "换人后未刷新旧订单不扣款")
	sim.select(0)
	ui.rebuild()
	stale = button("确认订购")
	if not press("确认订购"):
		return
	stale.pressed.emit()
	ui.show_page("")
	var order := mail.serial
	check(order == 3 and sim.bag.money == funds - Mail.price(0) and sim.days.calendar.day_info(sim, 20270101).letters == [order], "只扣一次，元旦有一件")
	at(0, "家门信箱")
	sim.minutes = 1260.
	check(not mail.open(sim, order), "调晚不发货")
	sim.minutes = 540.
	check(not mail.open(sim, order) and mail.unread(sim) == 0, "回拨不发货")
	sim.queue(1, 1, sim.people[1].p, "伙伴原待办")
	ui.show_page("冬日日历")
	if not press("‹ 返回月历") or not press("今天") or not press("去客厅"):
		return
	check(sim.people[1].tasks.size() == 2 and sim.people[1].tasks[0].label == "伙伴原待办"
			and sim.actor().tasks.back().label == "客厅", "去客厅不替换本队任务")
	for i in [0, 1]:
		sim.clear(i)
	at(0, "客厅")
	ui.show_page("冬日日历")
	if not press("一起点灯") or not press("莓红"):
		return
	stale = button("冰蓝")
	var prior := sim.days.calendar
	if not check(stale != null, "第二盏灯入口") or not reload_step("点亮一盏和在途订单"):
		return
	stale.pressed.emit()
	check(prior.pending.colors == [0] and sim.days.calendar.pending.colors == [0], "未刷新旧页不能修改任一本日历")
	ui.show_page("")
	if not check(sim.sleep_together(20270101), "真实日常过夜"):
		return
	for step in 3000:
		sim.update(.06, Vector2.ZERO, true)
		if not sim.is_bedtime():
			break
	if not check(not sim.is_bedtime() and Diary.day(sim) == 20270101 and sim.minutes == 540., "只过一夜，元旦九点"):
		return
	mail = sim.days.mail
	check(mail.unread(sim) == 1 and not mail.open(sim, order), "卧室不能隔空收件")
	at(0, "家门信箱")
	var count := sim.bag.quantity(6, "胡萝卜")
	ui.show_page("家门信箱")
	if not press("一锅暖汤") or not press("拆开包裹"):
		return
	for i in 3:
		ui.show_page("")
		ui.show_page("家门信箱")
		check(not mail.open(sim, order) and mail.unread(sim) == 0 and sim.bag.quantity(6, "胡萝卜") == count + 2, "反复进出不重领")
	ui.show_page("")
	for i in 5:
		at(i, "客厅")
	var cal := sim.days.calendar
	check(cal.begin(sim, 20270101) and cal.pending.colors == [0], "元旦续点同一串")
	for i in range(1, 5):
		check(cal.light(sim, i), "继续点灯 " + str(i))
	var records := cal.records.duplicate(true)
	check(records.size() == 1 and records[20261231].day == 20270101 and records[20261231].colors == [0, 1, 2, 3, 4], "跨年只存一次首次纪念")
	if not reload_step("元旦已收、已点灯"):
		return
	at(0, "家门信箱")
	mail = sim.days.mail
	check(not mail.open(sim, order) and not mail.open(sim, 2) and Travel.stamped(mail) == 1
			and sim.bag.quantity(6, "胡萝卜") == count + 2 and sim.days.market.revenue == 11, "两份包裹和摊款重读不复制")
	check(sim.days.craft.letter_note(mail.find(1), Diary.day(sim)) == Vector2i(96, 1)
			and sim.days.craft.entry(96).owner == 1 and sim.days.craft.displayed(0) == 1, "跨年仍能回查赠送原件与旧展架")
	sim.date = 2
	for i in 5:
		at(i, "客厅")
	cal = sim.days.calendar
	var diary := sim.days.diary.save()
	check(cal.begin(sim, 20261231), "错过仍可重温")
	for i in 5:
		check(cal.light(sim, 4 - i), "重温点灯 " + str(i))
	check(cal.records == records and sim.days.diary.save() == diary, "重温不覆盖、不追加首次纪念")
	sim.date = 6
	check(mail.quote(sim, 0) == Mail.price(0) - 2 and mail.quote(sim, 1) == Mail.price(1), "下周三仅已拆邮戳对应篮子折价")


func bounds() -> void:
	var market := Market.new()
	for day in [26, 27]:
		sim.year = 2026
		sim.month = 12
		sim.date = day
		sim.minutes = 539.
		market.day = Diary.day(sim)
		market.turn = 0
		check(market.next_session(sim) == market.day, "开市前指向当天 " + str(day))
		market.turn = Market.CAP
		sim.minutes = 560.
		check(market.next_session(sim) == (20261227 if day == 26 else 20270102), "客满后跳过当日 " + str(day))
	for t in [359.99, 360., 374.99, 375., 1139.99, 1140., 1439.99]:
		sim.minutes = t
		var weather := Calendar.weather(sim)
		check(weather.card == sim.days.snow_card(t) and weather.next == Calendar.Choices.WEATHER[sim.days.snow_card(fmod(t + 15. - fmod(t, 15.), 1440.))], "天气切换 " + str(t))
	var mail := sim.days.mail
	var funds := sim.bag.money
	sim.year = 9999
	sim.month = 12
	sim.date = 31
	var before := mail.save()
	check(not mail.order(sim, 0) and mail.save() == before and sim.bag.money == funds, "日历无次日不接单")
	sim.year = 2027
	mail.serial = Mail.LAST_ID
	before = mail.save()
	check(not mail.order(sim, 0) and mail.save() == before and sim.bag.money == funds, "没有可用编号不扣钱")
	check(FileAccess.get_sha256(OLD) == original and FileAccess.get_sha256(BACKUP) == original, "原档和恢复副本字节不变")


func run() -> void:
	game = Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.music.finish()
	ui = game.ui
	sim = game.sim
	if legacy():
		weekend()
		exchange()
		year_end()
		bounds()
	game.free()
	print("SNOW_DELIVERY_MARKET checks=", checks, " errors=", errors)
	quit(int(errors > 0 or checks < 110))
