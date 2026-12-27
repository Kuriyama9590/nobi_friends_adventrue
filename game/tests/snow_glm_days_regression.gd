extends SceneTree
## 真实日常流程的补充无头回归。只写 user://，不触碰玩家档。

const Sim := preload("res://snow_street/life_state.gd")
const Calendar := preload("res://snow_street/family_calendar.gd")
const Market := preload("res://snow_street/weekend_market.gd")
const Tea := preload("res://snow_street/tea_neighbours.gd")

const FESTIVAL := 20261231

var paths: Array
var checks := 0
var failures := 0


func _initialize() -> void:
	var user := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not user.contains("/builds/verify/agent-glm-days/"):
		quit(2)
		return
	var district: Node = load("res://snow_street/district.scn").instantiate()
	paths = district.get_meta("paths")
	district.free()
	tea_calendar_cycle()
	light_cancel_and_complete()
	market_trip_switch_and_close()
	print("SNOW_GLM_DAYS checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok


func unlock(sim: Sim) -> void:
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.story_seen = true
	sim.story = 0.0
	sim.meeting = false


func at_shop(sim: Sim) -> void:
	sim.selected = 0
	sim.clear(0)
	var actor: Dictionary = sim.actor()
	actor.zone = Tea.ROOM
	actor.p = Tea.Shops.checkout(Tea.ROOM)
	actor.moving = false
	actor.busy = ""
	actor.tasks = []


func make_tea_appointment(sim: Sim, morning: bool) -> int:
	sim.minutes = 620.0
	at_shop(sim)
	check(sim.days.tea.chat(sim) and sim.days.tea.taste(sim), "茶行熟悉度达到邀约条件")
	var invited := sim.days.tea.invite(sim, morning)
	var day := Tea.today(sim) + (1 if morning else 0)
	return day if check(invited and sim.days.tea.appointment.get("day", -1) == day, "次晨茶约已登记") else -1


func date_key(day: int) -> int:
	var parts := Time.get_date_dict_from_unix_time(day * 86400)
	return parts.year * 10000 + parts.month * 100 + parts.day


func tea_calendar_cycle() -> void:
	var sim := Sim.new(paths)
	unlock(sim)
	sim.year = 2026
	sim.month = 12
	sim.date = 26
	var appointment_day := make_tea_appointment(sim, true)
	var key := date_key(appointment_day)
	var info: Dictionary = sim.days.calendar.day_info(sim, key)
	check(info.appointments.any(func(line: String) -> bool: return "在家喝茶" in line), "次晨茶约进入日历")
	var path := "user://glm_tea_appointment.cfg"
	check(sim.save_at(path), "保存带茶约的整档")
	var resumed := Sim.new(paths)
	check(resumed.read_at(path) and resumed.days.tea.appointment.get("day", -1) == appointment_day, "读档保留茶约")
	info = resumed.days.calendar.day_info(resumed, key)
	check(info.appointments.any(func(line: String) -> bool: return "在家喝茶" in line), "读档日历保留茶约")
	resumed.days.tea.change(resumed, false)
	info = resumed.days.calendar.day_info(resumed, key)
	check(not info.appointments.any(func(line: String) -> bool: return "在家喝茶" in line), "取消后日历移除茶约")

	var eve := Sim.new(paths)
	unlock(eve)
	eve.year = 2026
	eve.month = 12
	eve.date = 31
	eve.minutes = 620.0
	at_shop(eve)
	check(eve.days.tea.chat(eve) and eve.days.tea.taste(eve), "跨年前建立茶行熟悉度")
	check(eve.days.tea.invite(eve, true) and date_key(eve.days.tea.appointment.day) == 20270101, "跨年可约次晨茶")
	check(eve.days.calendar.day_info(eve, 20270101).appointments.any(func(line: String) -> bool: return "在家喝茶" in line), "元旦日历保留跨年茶约")
	eve.year = 2027
	eve.month = 1
	eve.date = 1
	eve.minutes = 380.0
	eve.selected = 0
	eve.clear(0)
	var host: Dictionary = eve.actor()
	host.zone = 1
	host.stair = -1.0
	host.p = Vector2(5.6, 5.2)
	host.busy = ""
	host.tasks = []
	for i in range(1, 5):
		eve.clear(i)
		eve.people[i].zone = Tea.ROOM
		eve.people[i].p = Tea.Shops.checkout(Tea.ROOM)
		eve.people[i].moving = false
		eve.people[i].busy = ""
		eve.people[i].tasks = []
	eve.days.guest = ""
	check(eve.days.tea.host(eve), "次晨完成茶约")
	info = eve.days.calendar.day_info(eve, 20270101)
	check(info.appointments.any(func(line: String) -> bool: return "在家招待青岚茶行的店员" in line), "完成后的日历保留茶约记录")


func seat_everyone(sim: Sim) -> void:
	for i in 5:
		sim.clear(i)
		var actor: Dictionary = sim.people[i]
		actor.zone = 1
		actor.stair = -1.0
		actor.p = sim.position_for(1, Vector2(5.6, 5.2), i)
		actor.busy = ""
		actor.tasks = []
		actor.moving = false


func light_cancel_and_complete() -> void:
	var sim := Sim.new(paths)
	unlock(sim)
	sim.year = 2026
	sim.month = 12
	sim.date = 31
	sim.minutes = 450.0
	seat_everyone(sim)
	var calendar: Calendar = sim.days.calendar
	check(calendar.begin(sim, FESTIVAL), "开始点灯")
	check(calendar.light(sim, 1), "点一颗后可取消")
	calendar.cancel()
	check(calendar.pending.is_empty() and calendar.records.is_empty(), "取消清空未完成点灯且不产生记录")
	check(calendar.begin(sim, FESTIVAL), "重新开始点灯")
	for color in [0, 1, 2, 3, 4]:
		check(calendar.light(sim, color), "完成五颗星灯")
	check(calendar.records.has(FESTIVAL) and Calendar.EVENT in calendar.day_info(sim, FESTIVAL).joined, "完成记录进入日历")
	var saved: Dictionary = calendar.save()
	var resumed: Calendar = Calendar.new()
	check(resumed.restore(saved) and resumed.save() == saved, "完成点灯整档往返一致")
	check(resumed.restore({}) and resumed.records.is_empty(), "旧档日历按空记录恢复")


func market_trip_switch_and_close() -> void:
	var sim := Sim.new(paths)
	unlock(sim)
	sim.year = 2026
	sim.month = 12
	sim.date = 26
	sim.minutes = 600.0
	sim.clear(0)
	sim.actor().zone = 0
	sim.actor().p = Market.landing(0)
	check(sim.days.market.travel(sim, 1), "发起前往一号摊")
	sim.update(0.05, Vector2.ZERO, true)
	check(sim.days.market.destination == 1 and sim.days.market.traveler == 0, "在途目标保留")
	sim.clear(0)
	sim.actor().p = Market.landing(2)
	sim.update(0.05, Vector2.ZERO, true)
	check(sim.days.market.destination == -1 and sim.days.market.traveler == -1, "偏离目标自动取消行程")
	check(sim.days.market.travel(sim, 1), "重新发起前往一号摊")
	sim.update(0.05, Vector2.ZERO, true)
	var path := "user://glm_market_trip.cfg"
	check(sim.save_at(path), "保存摆摊在途档")
	var resumed := Sim.new(paths)
	check(resumed.read_at(path) and resumed.days.market.destination == 1 and resumed.days.market.traveler == 0, "读档保留在途目标")
	resumed.update(0.05, Vector2.ZERO, true)
	resumed.select(1)
	resumed.update(0.05, Vector2.ZERO, true)
	check(resumed.days.market.destination == -1 and resumed.days.market.traveler == -1, "切人取消原摊行程")
	resumed.selected = 0
	resumed.clear(0)
	resumed.actor().zone = 0
	resumed.actor().p = Market.landing(1)
	check(Market.spot(resumed) == 1 and not Market.shortcut(resumed), "普通路过只有近景，不给管摊快捷键")

	resumed.selected = 1
	resumed.clear(1)
	resumed.actor().zone = 0
	resumed.actor().p = Market.landing(1)
	check(resumed.bag.store_harvest("胡萝卜", 1), "备一份可售胡萝卜")
	sim.minutes = 1019.99
	check(resumed.days.market.open_stall(resumed, 1), "闭市前最后一刻可开摊")
	var opened: Dictionary = resumed.days.market.save()
	resumed.minutes = 1020.0
	resumed.days.market.update(resumed, 0.01)
	check(resumed.days.market.cart == -1 and resumed.days.market.shelf.is_empty(), "到点自动闭市")
	var reopened := Market.new()
	check(reopened.restore(opened) and reopened.cart == 1, "闭市前开摊状态可整档往返")
