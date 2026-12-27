extends RefCounted
## 在家躲猫猫。只借用空闲伙伴，以普通寻路任务去藏身点。找人只认当前玩家的走动和确认。
const Choices = preload("res://snow_street/companion_choices.gd")
const PAGE := "家庭游戏"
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


func save() -> Dictionary:
	return {"version": 1, "rounds": rounds, "wins": wins, "last": last, "session": session.duplicate(true)}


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
	if not data is Dictionary or data.size() != 5 or not data.has_all(["version", "rounds", "wins", "last", "session"]):
		return false
	if not data.version is int or data.version != 1 or not data.rounds is int or not data.wins is int:
		return false
	if data.rounds < 0 or data.rounds > 1000000000 or data.wins < 0 or data.wins > data.rounds:
		return false
	if not data.last is String or data.last.length() > 120 or not data.session is Dictionary or not _valid_session(data.session):
		return false
	if not data.session.is_empty() and data.rounds <= data.wins:
		return false
	rounds = data.rounds
	wins = data.wins
	last = data.last
	session = data.session.duplicate(true)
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
	if active():
		return _fail("这轮还在玩呢。")
	if not _quiet(sim) or sim.pace <= 0. or sim.manual:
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


func _own_job(person: Dictionary, spot: int) -> bool:
	if person.tasks.is_empty():
		return false
	var task: Dictionary = person.tasks[0]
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
		if _own_job(person, result.spots[idx]):
			if person.stair >= 0. and person.tasks.size() == 1:
				# 过梯中途不能清空任务，否则存档校验会拒绝该角色。直接改为落脚任务。
				var landing_zone: int = 3 - person.zone
				person.tasks[0] = {"z": landing_zone, "goal": sim.Plan.door(2, landing_zone),
						"label": RETURN_JOB, "kind": "", "item": "", "duration": 0.}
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


func update(sim, dt: float) -> void:
	if not active() or dt <= 0.:
		return
	if not _quiet(sim) or sim.teams != SOLO or sim.selected != session.seeker or sim.actor().zone not in [1, 2]:
		cancel(sim)
		return
	var seeker: Dictionary = sim.actor()
	if not seeker.tasks.is_empty() and (seeker.tasks[0].kind != "" or seeker.tasks[0].z not in [1, 2]):
		cancel(sim)
		return
	for person: Dictionary in sim.people:
		if person.auto:
			cancel(sim)
			return
	var waiting := false
	for i: int in session.order.size():
		var who: int = session.order[i]
		var person: Dictionary = sim.people[who]
		var spot: int = session.spots[i]
		if not session.ready and _own_job(person, spot) and person.tasks.size() == 1:
			waiting = true
			continue
		if not person.tasks.is_empty() or person.stair >= 0. or person.busy != "" or person.zone != SPOTS[spot][0] \
				or person.p.distance_to(SPOTS[spot][1]) > .02:
			cancel(sim)
			return
	if waiting:
		return
	var actor: Dictionary = sim.actor()
	if not session.ready:
		session.ready = true
		session.start = [actor.zone, actor.p]
		message = "藏好了！走近可疑的地方，再按 F 找人。"
		revision += 1
	elif not session.moved and (actor.zone != session.start[0] or actor.p.distance_to(session.start[1]) >= .32):
		session.moved = true
		revision += 1


func clue(sim) -> String:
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
		return "%s · %s\n%s%s" % [sim.HEROES[who], floor_name, VOICES[who], place[3]]
	return ""


func target(sim) -> int:
	if not active() or not session.ready or not session.moved or sim.selected != session.seeker or sim.pace <= 0.:
		return -1
	if not _quiet(sim) or sim.teams != SOLO:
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
	if not _quiet(sim):
		return false
	var who := target(sim)
	if who < 0:
		return false
	var person: Dictionary = sim.people[who]
	var place: Array = SPOTS[session.spots[session.order.find(who)]]
	if person.zone != place[0] or person.stair >= 0. or not person.tasks.is_empty() or person.p.distance_to(place[1]) > .02:
		return false
	session.found.append(who)
	if session.found.size() == 4:
		_end(sim, true)
	else:
		message = "%s：%s" % [sim.HEROES[who], REPLIES[who]]
		revision += 1
		sim.days.wave += 1
	return true
