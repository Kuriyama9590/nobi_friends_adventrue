extends RefCounted
## 家庭游戏。小火车复用生活待办计时，躲猫猫只借用空闲伙伴。
const Choices = preload("res://snow_street/companion_choices.gd")
const Concert = preload("res://snow_street/family_concert.gd")
var concert := Concert.new()
const Tent = preload("res://snow_street/home_tent.gd")
var tent := Tent.new()
const PAGE := "家庭游戏"
const READY_MESSAGE := "藏好了！走近可疑的地方，再按 F 找人。"
const TOY := "木质小火车"
const TRAIN := "玩小火车"
const TOY_SHOP := 25
const TRAIN_TIME := 5.
const STOP_BEGIN := .40
const STOP_END := .59
const PARKED := .92
enum Ride { NONE, WALK, START }
const SOLO := [[0], [1], [2], [3], [4]]
const WALK_JOB := "躲猫猫·藏好"
const RETURN_JOB := "躲猫猫·回去"
const REACH := 1.12
const SPOTS := [
	[1, Vector2(3.15, 5.74), "沙发扶手旁", "有一角毯子在轻轻动。"],
	[1, Vector2(9.47, 4.34), "圣诞树边", "星星下面有个影子，刚才还没有。"],
	[1, Vector2(4.45, 1.39), "北窗边", "窗上有一小团呼出来的白雾。"],
	[1, Vector2(7.65, 8.61), "餐桌外侧", "杯子旁边响了一声，像碰到了桌脚。"],
	[2, Vector2(6.44, 5.38), "卧室床尾", "被角刚刚翘起来了一点。"],
	[2, Vector2(13.22, 6.58), "游戏室", "小火车停着，怎么还有人学它呜呜叫？"],
	[2, Vector2(17.23, 4.76), "浴室门内", "水声里混进了两声轻轻的笑。"],
	[2, Vector2(11.13, 2.34), "游戏室北窗", "窗边的光里，有个影子一闪就没了。"],
]
const VOICES := [
	"我把耳朵都收好了。你听，", "我可没把东西碰倒呀。你听，",
	"刚好读到这里，线索是，", "猜猜看，谁的尾巴露出来了？",
	"我躲得很小很小。你看，",
]
const REPLIES := [
	"耳朵还是露出来了呀！", "我忍了好久才没笑出声。", "正好翻到下一页了。",
	"你是看见我的尾巴了吧！", "叶子也得一起藏好！",
]
const KEYS := ["seeker", "order", "spots", "found", "groups", "auto", "origins", "ready", "start", "moved"]
var rounds: int = 0
var wins: int = 0
var last: String = ""
var session: Dictionary = {}
var message: String = ""
var revision: int = 0


func active() -> bool:
	return not session.is_empty()


static func near_train(sim, person: Dictionary) -> bool:
	if person.zone != 2 or person.stair >= 0.:
		return false
	var room: Array = sim.Plan.PLACES["游戏室"]
	var platform := Vector2(room[1], room[2])
	return person.p.distance_to(platform) < 1.45 and sim.nav.clear(2, person.p, platform)


static func train_driver(sim) -> int:
	for i: int in sim.people.size():
		var person: Dictionary = sim.people[i]
		if person.busy != TRAIN or person.tasks.is_empty() or person.remaining <= 0.:
			continue
		var job: Dictionary = person.tasks[0]
		# 兼容旧菜单的五秒任务和伙伴自主安排的八秒日常。
		if job.kind in [TRAIN, "日常"] and job.label == TRAIN and job.z == 2 \
				and job.duration >= person.remaining and near_train(sim, person):
			return i
	return -1


static func train_progress(person: Dictionary) -> float:
	return 1. - person.remaining / person.tasks[0].duration


static func train_friend(sim, driver: int) -> int:
	if not sim.days.habits.runs.is_empty() or not sim.days.bonds.action.is_empty() or sim.days.night.playing():
		return -1
	var idle: Array = []
	for i: int in sim.people.size():
		if i != driver and Choices.free_to_play(sim.people[i]):
			idle.append(i)
	return Choices.best_friend(sim, idle, driver)


func ride_action(sim, shortcut: bool) -> Ride:
	var actor: Dictionary = sim.actor()
	if active() or concert.running or sim.manual or sim.pace <= 0. or not Choices.free_to_play(actor):
		return Ride.NONE
	var near := near_train(sim, actor)
	if not near and shortcut:
		if sim.bag.quantity(sim.selected, TOY) == 0:
			return Ride.NONE
		var foyer: bool = actor.zone == 1 and actor.p.distance_to(sim.Plan.door(0, 1)) < 2.3
		var outside: bool = actor.zone == 0 and sim.Plan.Shops.nearby(actor.p) == TOY_SHOP
		if not foyer and not outside and actor.zone != TOY_SHOP:
			return Ride.NONE
	if not _quiet(sim) or sim.days.furniture.reading.active() or train_driver(sim) >= 0:
		return Ride.NONE
	return Ride.START if near else Ride.WALK


func ride(sim, action: Ride) -> bool:
	if action == Ride.NONE or action != ride_action(sim, false):
		return false
	if action == Ride.START:
		return sim.visit("游戏室", true, TRAIN, "", TRAIN_TIME, true)
	# 和身边的空闲同队伙伴一起走。有人在忙或分处两地时只带自己，不改他人待办。
	var solo := false
	for i: int in sim.team(sim.selected):
		var person: Dictionary = sim.people[i]
		if person.zone != sim.actor().zone or not Choices.free_to_play(person) \
				or (person.zone == 0 and not sim.nearby(sim.selected, i)):
			solo = true
			break
	return sim.visit("游戏室", true, "", "", 0., solo)


func save() -> Dictionary:
	var data := {"version": 1, "rounds": rounds, "wins": wins, "last": last, "session": session.duplicate(true)}
	if not concert.program.is_empty():
		data.version = 2
		data.concert = concert.program.duplicate(true)
	if tent.built():
		data.version = 3
		data.tent = tent.save()
	return data


static func _ids(values: Variant, limit: int, required: int) -> bool:
	if not values is Array or values.size() != required:
		return false
	for value: Variant in values:
		if not value is int or value < 0 or value >= limit or values.count(value) != 1:
			return false
	return true


static func _point(value: Variant) -> bool:
	return value is Array and value.size() == 2 and value[0] is int and value[0] in [1, 2] \
			and value[1] is Vector2 and value[1].is_finite() and value[1].x >= .57 and value[1].x <= 19.48 \
			and value[1].y >= .62 and value[1].y <= 13.4


static func _valid_session(data: Dictionary) -> bool:
	if data.is_empty():
		return true
	if data.size() != KEYS.size() or not data.has_all(KEYS):
		return false
	if not data.seeker is int or data.seeker not in range(5) or not _ids(data.order, 5, 4) \
			or data.seeker in data.order or not _ids(data.spots, SPOTS.size(), 4):
		return false
	if not data.found is Array or data.found.size() > 3 or not _ids(data.found, 5, data.found.size()):
		return false
	for who: int in data.found:
		if who not in data.order:
			return false
	if not data.ready is bool or not data.moved is bool or not _point(data.start):
		return false
	if not data.ready and (data.moved or not data.found.is_empty()):
		return false
	if not data.groups is Array or data.groups.size() > 5 or not data.auto is Array or data.auto.size() != 5 \
			or not data.origins is Array or data.origins.size() != 5:
		return false
	var members: Array = []
	for group: Variant in data.groups:
		if not group is Array or group.is_empty() or group.size() > 5:
			return false
		members.append_array(group)
	for i: int in 5:
		if not data.auto[i] is bool or not _point(data.origins[i]):
			return false
	return _ids(members, 5, 5)


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(["version", "rounds", "wins", "last", "session"]):
		return false
	if not data.version is int or data.version not in [1, 2, 3] or not data.rounds is int or not data.wins is int:
		return false
	if data.version == 1 and data.size() != 5:
		return false
	if data.version == 2 and (data.size() != 6 or not Concert.valid_program(data.get("concert"))):
		return false
	var next_tent := Tent.new()
	if data.version == 3:
		if data.size() != 6 + int(data.has("concert")) or not next_tent.restore(data.get("tent")): return false
		if data.has("concert") and not Concert.valid_program(data.concert): return false
	if data.rounds < 0 or data.rounds > 1000000000 or data.wins < 0 or data.wins > data.rounds:
		return false
	if not data.last is String or data.last.length() > 120 or not data.session is Dictionary or not _valid_session(data.session):
		return false
	if not data.session.is_empty() and data.rounds <= data.wins:
		return false
	if next_tent.active() and not data.session.is_empty(): return false
	tent = next_tent
	rounds = data.rounds
	wins = data.wins
	last = data.last
	session = data.session.duplicate(true)
	concert = Concert.new()
	if data.has("concert"):
		concert.program = data.concert.duplicate(true)
	message = ""
	revision += 1
	return true


static func _quiet(sim) -> bool:
	var days = sim.days
	return days.purse.unlocked and days.tale.at_leisure() \
			and not sim.meeting and sim.story <= 0. and not sim.is_bedtime() \
			and days.night.active < 0 and not days.night.ending and days.duet.action == "" \
			and days.duet.state != "invited" and days.habits.runs.is_empty() and days.habits.invite.is_empty() \
			and days.bonds.action.is_empty() and days.bonds.invite.is_empty() \
			and days.river.host < 0 and days.river.fisher < 0 and not (days.using != "" and days.until > sim.time)


func _fail(text: String) -> bool:
	message = text
	return false


func _reachable(sim, from: Array, to: Array) -> bool:
	if from[0] == to[0]:
		return not sim.nav.solve(from[0], from[1], to[1]).is_empty()
	var lower: Vector2 = sim.Plan.door(2, from[0])
	var upper: Vector2 = sim.Plan.door(2, to[0])
	return not sim.nav.solve(from[0], from[1], lower).is_empty() \
			and not sim.nav.solve(to[0], upper, to[1]).is_empty()


func start(sim) -> bool:
	if tent.active(): return false
	if active():
		return _fail("这轮还在玩呢。")
	if not _quiet(sim) or sim.pace <= 0. or sim.manual or concert.running or sim.days.furniture.reading.active():
		return _fail("等午饭后的空闲时间，大家都忙完再玩吧。")
	var origins: Array = []
	var flags: Array = []
	for person: Dictionary in sim.people:
		if person.zone not in [1, 2] or not Choices.free_to_play(person) or person.remaining > 0. or person.bath_wait:
			return _fail("等五只都回到屋里、手头的事做完再开始。")
		origins.append([person.zone, person.p])
		flags.append(person.auto)
	var order: Array = []
	var spots: Array = []
	# 每轮换第一位藏的人，交错使用两层。四个地点各用一次。
	for i: int in 4:
		var who: int = (sim.selected + 1 + (i + rounds) % 4) % 5
		var spot: int = (rounds + int(i / 2)) % 4 + 4 * ((i + rounds) % 2)
		if not _reachable(sim, origins[who], SPOTS[spot]):
			return _fail("这条路暂时走不通，换个位置再试试。")
		order.append(who)
		spots.append(spot)
	rounds += 1
	session = {"seeker": sim.selected, "order": order, "spots": spots, "found": [],
			"groups": sim.teams.duplicate(true), "auto": flags, "origins": origins,
			"ready": false, "start": origins[sim.selected].duplicate(), "moved": false}
	sim.teams = SOLO.duplicate(true)
	for person: Dictionary in sim.people:
		person.auto = false
	for i: int in order.size():
		var place: Array = SPOTS[spots[i]]
		sim.queue(order[i], place[0], place[1], WALK_JOB, "", "家里躲猫猫", 0.)
	message = "大家去藏好啦，等一小会儿。"
	revision += 1
	sim.days.wave += 1
	return true


func _own_job(task: Dictionary, spot: int) -> bool:
	return task.label == WALK_JOB and task.item == "家里躲猫猫" and task.kind == "" \
			and task.z == SPOTS[spot][0] and task.goal == SPOTS[spot][1] and task.duration == 0.


func _end(sim, won: bool) -> void:
	var result: Dictionary = session
	var return_home: bool = _quiet(sim) and sim.teams == SOLO and sim.selected == result.seeker
	session = {}
	if sim.teams == SOLO:
		sim.teams = result.groups.duplicate(true)
	for i: int in 5:
		var person: Dictionary = sim.people[i]
		if not person.auto:
			person.auto = result.auto[i]
		if i == result.seeker:
			continue
		var idx: int = result.order.find(i)
		# 玩家可在待办页调序。撤走原来的藏身任务，保留当前行程和它的寻路。
		for j: int in range(person.tasks.size() - 1, 0, -1):
			if _own_job(person.tasks[j], result.spots[idx]):
				person.tasks.remove_at(j)
		if not person.tasks.is_empty() and _own_job(person.tasks[0], result.spots[idx]):
			if person.stair >= 0. and person.tasks.size() == 1:
				# 过梯中途不能清空任务，否则存档校验会拒绝该角色。直接改为落脚任务。
				var landing_zone: int = 3 - person.zone
				person.tasks[0] = {"z": landing_zone, "goal": sim.Plan.door(2, landing_zone),
						"label": RETURN_JOB, "kind": "", "item": "", "duration": 0.}
				var home: Array = result.origins[i]
				if return_home and _reachable(sim, [landing_zone, person.tasks[0].goal], home):
					sim.queue(i, home[0], home[1], RETURN_JOB)
				continue
			person.tasks.pop_front()
			person.path = PackedVector2Array()
			person.waiting = false
		if not return_home or not person.tasks.is_empty() or person.stair >= 0. or person.busy != "":
			continue
		if person.zone not in [1, 2] or not sim.nav.allows(person.zone, person.p):
			continue
		var origin: Array = result.origins[i]
		if sim.nav.allows(origin[0], origin[1]) and _reachable(sim, [person.zone, person.p], origin) \
				and (person.zone != origin[0] or person.p.distance_to(origin[1]) > .05):
			sim.queue(i, origin[0], origin[1], RETURN_JOB)
	if won:
		wins += 1
		var names := PackedStringArray()
		for who: int in result.found:
			names.append(sim.HEROES[who])
		var spot: Array = SPOTS[result.spots[result.order.find(result.found.back())]]
		last = "第 %d 轮，%s 找到了%s。最后在%s找到了%s。" % [
			rounds, sim.HEROES[result.seeker], "、".join(names), spot[2], names[-1]]
		sim.days.diary.record(sim, "躲猫猫", [result.seeker] + result.found, last)
		message = "四只都找到啦！"
	else:
		message = "这轮先玩到这里。"
	revision += 1
	sim.days.wave += 1


func cancel(sim) -> bool:
	if not active():
		return false
	_end(sim, false)
	return true


func _intact(sim) -> bool:
	if not _quiet(sim) or sim.teams != SOLO or sim.selected != session.seeker or sim.actor().zone not in [1, 2]:
		return false
	var seeker: Dictionary = sim.actor()
	if not seeker.tasks.is_empty() and (seeker.tasks[0].kind != "" or seeker.tasks[0].z not in [1, 2]):
		return false
	for person: Dictionary in sim.people:
		if person.auto:
			return false
	for i: int in session.order.size():
		var who: int = session.order[i]
		var person: Dictionary = sim.people[who]
		var spot: int = session.spots[i]
		if not session.ready and person.tasks.size() == 1 and _own_job(person.tasks[0], spot):
			continue
		if not person.tasks.is_empty() or person.stair >= 0. or person.busy != "" or person.zone != SPOTS[spot][0] \
				or person.p.distance_to(SPOTS[spot][1]) > .02:
			return false
	return true


func update(sim, dt: float) -> void:
	tent.update(sim, dt)
	if not active() or dt <= 0.:
		return
	if not _intact(sim):
		cancel(sim)
		return
	var actor: Dictionary = sim.actor()
	if not session.ready:
		for who: int in session.order:
			if not sim.people[who].tasks.is_empty():
				return
		session.ready = true
		session.start = [actor.zone, actor.p]
		message = READY_MESSAGE
		revision += 1
	elif not session.moved and (actor.zone != session.start[0] or actor.p.distance_to(session.start[1]) >= .32):
		session.moved = true
		revision += 1


func clue(sim, detail := false) -> String:
	if not active():
		return ""
	if not session.ready:
		return "伙伴们正在找地方藏。"
	for i: int in session.order.size():
		var who: int = session.order[i]
		if who in session.found:
			continue
		var place: Array = SPOTS[session.spots[i]]
		var floor_name: String = "一楼" if place[0] == 1 else "二楼"
		var hint: String = "%s · %s\n%s%s" % [sim.HEROES[who], floor_name, VOICES[who], place[3]]
		if detail:
			match place[2]:
				"北窗边": hint += "\n沿沙发往北走，到一楼北窗边看看。"
				"游戏室北窗": hint += "\n从小火车旁绕过桌子，去游戏室北窗看看。"
				_: hint += "\n去%s的%s看看吧。" % [floor_name, place[2]]
		return hint
	return ""


func target(sim) -> int:
	if not active() or not session.ready or not session.moved or sim.selected != session.seeker or sim.pace <= 0.:
		return -1
	if not _intact(sim):
		return -1
	var actor: Dictionary = sim.actor()
	if actor.stair >= 0. or actor.busy != "" or not actor.tasks.is_empty() or actor.waiting:
		return -1
	var best: int = -1
	var nearest: float = REACH
	for i: int in session.order.size():
		var who: int = session.order[i]
		if who in session.found:
			continue
		var place: Array = SPOTS[session.spots[i]]
		if actor.zone != place[0]:
			continue
		var gap: float = actor.p.distance_to(place[1])
		if gap < nearest and sim.nav.clear(actor.zone, actor.p, place[1]):
			best = who
			nearest = gap
	return best


func discover(sim) -> bool:
	var who := target(sim)
	if who < 0:
		return false
	session.found.append(who)
	if session.found.size() == 4:
		_end(sim, true)
	else:
		message = "%s：%s" % [sim.HEROES[who], REPLIES[who]]
		revision += 1
		sim.days.wave += 1
	return true
