extends RefCounted
## 电视试映只在当前菜单有效。中途保存仍是普通家居落座和真实背包，不存临时场次。
const Diary = preload("res://snow_street/family_diary.gd")
const TITLE := "《没拍到的那朵花》"
const PAGE := "电视机"
const TREATS := ["苹果", "草莓", "姜饼", "蜜橘", "红提", "月兔团子", "草莓大福", "栗子糕",
	"草莓夹心蛋糕", "肉桂卷", "牛角包", "热可可", "牛奶", "草莓牛奶"]
enum Step { CLOSED, TV, INVITE, WALK, PICK, PASS, CAUGHT, NAP, END }
signal closed
var step := Step.CLOSED
var viewers: Array[int] = []
var item := ""
var blanket := false
var message := ""
var _day := 0
var _started := 0.
var _seats: Dictionary = {}
var _groups: Array = []


func open(sim) -> void:
	close(sim)
	_day = Diary.day(sim)
	viewers.append(sim.selected)
	step = Step.TV


func close(sim) -> void:
	if step == Step.CLOSED:
		return
	for who: int in _seats:
		var seat: Dictionary = _seats[who]
		var person: Dictionary = sim.people[who]
		if seat.borrowed or person.tasks.is_empty() or not is_same(person.tasks[0], seat.job):
			continue
		if person.zone != 1 or person.stair >= 0. or sim.days.furniture._reserved(person) != seat.slot:
			continue
		if sim.days.night.active >= 0 and who in sim.days.night.pair():
			continue
		# 只撤这次放在队首的落座，后来追加的行程仍用原对象。
		var rest: Array = person.tasks.slice(1)
		sim.clear(who)
		person.tasks = rest
	_seats.clear()
	_groups.clear()
	viewers.clear()
	item = ""
	blanket = false
	message = ""
	step = Step.CLOSED
	closed.emit()


func _quiet(sim) -> bool:
	var days = sim.days
	return days.furniture.quiet_room(sim) and not days.furniture.reading.active() \
			and not days.games.active() and not days.games.concert.running


func available(sim, who: int) -> bool:
	if who not in range(sim.people.size()) or not _quiet(sim):
		return false
	if who not in sim.team(sim.selected) and sim.team(who).size() > 1:
		return false
	var room = sim.days.furniture
	var person: Dictionary = sim.people[who]
	if room.seated(sim, who) >= 0:
		return person.tasks.size() == 1 and not person.bath_wait and room.unclaimed(sim, who)
	return room._ready_to_sit(sim, who) and not person.trail


func toggle(sim, who: int) -> bool:
	if step != Step.INVITE or who == viewers[0]:
		return false
	if who in viewers:
		viewers.erase(who)
	elif viewers.size() < 3 and available(sim, who):
		viewers.append(who)
	else:
		return false
	message = ""
	return true


func begin(sim) -> bool:
	if step != Step.INVITE or viewers.size() not in [2, 3] or sim.selected != viewers[0] or Diary.day(sim) != _day:
		return false
	var room = sim.days.furniture
	var free: Array[int] = room._free_slots(sim)
	var plan := {}
	# 逐人试排，任何一位不可达都不动现有队列。
	for who: int in viewers:
		if not available(sim, who):
			message = sim.HEROES[who] + " 现在不方便，换一位吧。"
			return false
		var slot: int = room.seated(sim, who)
		var borrowed := slot >= 0
		if not borrowed:
			if free.is_empty() or sim.pace <= 0.:
				message = "等座位空出来，恢复走动再入座吧。"
				return false
			slot = free.pop_front()
			if sim.nav.solve(1, sim.people[who].p, room.LANDINGS[slot]).is_empty():
				message = sim.HEROES[who] + " 走不到这里。"
				return false
		plan[who] = {"slot":slot, "borrowed":borrowed}
	for who: int in viewers:
		if not plan[who].borrowed:
			room._queue(sim, who, plan[who].slot)
		plan[who].job = sim.people[who].tasks[0]
	_seats = plan
	_groups = sim.teams.duplicate(true)
	_started = sim.time
	message = ""
	step = Step.WALK
	return true


func valid(sim) -> bool:
	if step == Step.CLOSED or sim.selected != viewers[0] or Diary.day(sim) != _day:
		return false
	if step < Step.WALK:
		return true
	if not _quiet(sim) or sim.teams != _groups or (step == Step.WALK and sim.time - _started > 30.):
		return false
	var room = sim.days.furniture
	for who: int in viewers:
		var person: Dictionary = sim.people[who]
		var seat: Dictionary = _seats[who]
		if person.zone != 1 or person.stair >= 0. or person.bath_wait or person.tasks.size() != 1 \
				or not is_same(person.tasks[0], seat.job) or room._reserved(person) != seat.slot or not room.unclaimed(sim, who):
			return false
		if step != Step.WALK and room.seated(sim, who) != seat.slot:
			return false
	return true


func settle(sim) -> void:
	var room = sim.days.furniture
	var ready := true
	for who: int in viewers:
		if room.seated(sim, who) < 0:
			ready = false
			continue
		var person: Dictionary = sim.people[who]
		if sim.pace > 0. and person.remaining > room.REST - room.SETTLE:
			ready = false
		person.remaining = maxf(person.remaining, 1.)
	if ready and step == Step.WALK:
		step = Step.PICK


func treats(sim) -> Array[String]:
	var result: Array[String] = []
	for food: String in sim.bag.items(viewers[0]):
		if (food in TREATS or food in sim.bag.DRINKS) and sim.bag.Catalog.is_food(food):
			result.append(food)
	return result


func offer(sim, food: String) -> bool:
	if step != Step.PICK or not valid(sim):
		return false
	if food not in treats(sim):
		message = "这份已经不在包里了，再挑一样吧。"
		return false
	message = ""
	item = food
	step = Step.PASS
	return true


func catch_food(sim) -> bool:
	if step != Step.PASS or not valid(sim):
		return false
	if not sim.bag.eat(viewers[0], item):
		item = ""
		message = "这份已经不在包里了，再挑一样吧。"
		step = Step.PICK
		return false
	step = Step.CAUGHT
	return true


func finish(sim) -> bool:
	if step != Step.END or not valid(sim):
		return false
	var detail := "在沙发上一起看了" + TITLE + "。"
	if item != "":
		detail += sim.HEROES[viewers[1]] + " 接过了" + item + "。"
	if blanket:
		detail += "给睡着的伙伴盖了毯子。"
	sim.days.diary.record(sim, "沙发电影夜", viewers, detail)
	close(sim)
	return true
