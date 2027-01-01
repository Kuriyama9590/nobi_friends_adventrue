extends RefCounted
## 前院一条路的临时追踪。只借用另一队空闲伙伴的步行，不占任务、编队或存档槽。
## 在每次 sim.update 后 step(sim)，街面 art.paint 后 paint(game)。
const Front = preload("res://snow_street/front_yard.gd")
const Diary = preload("res://snow_street/family_diary.gd")
const Choices = preload("res://snow_street/companion_choices.gd")
const Menu = preload("res://snow_street/family_tracks_menu.gd")
const Library = preload("res://snow_street/winter_library.gd")
const TITLE := "雪地寻脚印"
const GATE := Vector2(14, 21.85)
const START := Vector2(14, 20.45)
const FORK := Vector2(14, 18.12)
const HIDE := Vector2(6.4, 16.2)
const WAYPOINTS := [FORK, Vector2(11.2, 18.12), Vector2(6.4, 18.12), HIDE]
const STAMP := "family_tracks_day"
const REACH := 1.48
const STEP := 2.75
const STRIDE := .39
const IMPRESSION := Color("394660")
const LIFT := .018

var finder := -1
var friend := -1
var prints := PackedVector2Array()
var followed := 0
var guess := -1
var message := ""
var serial := 0
var _days_id := 0
var _today := 0
var _teams := []
var _auto := false
var _stride := STRIDE
var _last := Vector2.ZERO
var _clock := 0.
var _path := PackedVector2Array()
var _armed := false
var _marks := {}
var _landings: Array[Transform3D] = []
var _prompted := false
var _reply := []
var _greeting := {}

func active() -> bool:
	return finder >= 0

static func _open(sim) -> bool:
	var d = sim.days
	return d.habits._open(sim) and d.duet.action == "" and d.bonds.action.is_empty() \
			and not d.games.active() and not d.furniture.reading.active()

static func _free(a: Dictionary, walking := false) -> bool:
	return a.zone == 0 and (walking or not a.moving) and not a.waiting and a.stair < 0. \
			and a.busy == "" and a.tasks.is_empty() and a.path.is_empty() and a.remaining <= 0. and not a.bath_wait

static func _near_gate(a: Dictionary) -> bool:
	return a.zone == 0 and a.p.distance_to(GATE) <= 2.65 and a.p.y >= 19.5

## 只读日常邀约和活动占用。寻迹不改自由活动偏好或计时。
static func _available(sim, id: int, walking := false) -> bool:
	var d = sim.days
	var a: Dictionary = sim.people[id]
	if not _free(a, walking): return false
	if d.habits._listed(id) or d.habits._reserved(sim, id): return false
	if id == d.river.fisher or id in d.river.party: return false
	return not d.bonds.holds_pair(sim) or id not in [d.bonds.invite.lead, d.bonds.invite.mate]

func _candidates(sim) -> Array:
	var ids := []
	for i in sim.people.size():
		if i != sim.selected and sim.team(i).size() == 1 and _near_gate(sim.people[i]) and _available(sim, i):
			ids.append(i)
	return ids

func blocked(sim) -> String:
	if active(): return "还有一串脚印没跟完呢。"
	if not _open(sim) or sim.pace <= 0.: return "等大家忙完，回到日常散步时再来吧。"
	if not _near_gate(sim.actor()): return "和伙伴先到「家门口」，在院门外碰头。"
	if not _free(sim.actor()) or sim.has_route(sim.team(sim.selected)):
		return "等这一队停下来再找，原来的安排会保留。"
	if _candidates(sim).is_empty():
		for i in sim.people.size():
			if i != sim.selected and sim.team(i).size() == 1:
				return "需要一位空闲的独行伙伴。先分开走，等行程结束，两队都到「家门口」再邀请。"
		return "先分开走。在「编队」的「同行」里让一位伙伴独行，两队都到「家门口」。"
	return ""

## 石灯之间的短横道和雪堆旁只认前院可走面，门外大街不留印。
static func on_snow(sim, p: Vector2) -> bool:
	var lane := absf(p.x - FORK.x) <= .62 and p.y >= 17.78 and p.y <= 21.35
	return (lane or Front.allows(p)) and sim.nav.allows(0, p) and is_equal_approx(sim.nav.ground(0, p), .05)

func start(sim) -> bool:
	if blocked(sim) != "": return false
	var id: int = _candidates(sim).pick_random()
	var p: Vector2 = sim.people[id].p
	var route := PackedVector2Array()
	var goals := WAYPOINTS.duplicate()
	# 先从伙伴原位真实走到门道内可读的启动点，再开始留印。门柱和站位会挡住
	# 贴门槛的那几枚印；不移动落点，也不另造印，只让雪地线索从能辨清的位置起头。
	var staged: bool = p.y > START.y + .10
	if staged:
		goals.push_front(START)
		if p.y > GATE.y or absf(p.x - GATE.x) > .62: goals.push_front(GATE)
	for goal: Vector2 in goals:
		if p.is_equal_approx(goal): continue
		var leg: PackedVector2Array = sim.nav.solve(0, p, goal)
		if leg.is_empty(): return false
		for q in leg:
			if not sim.nav.clear(0, p, q) or (goal != GATE and not on_snow(sim, q)):
				return false
			route.append(q)
			p = q
	finder = sim.selected
	friend = id
	_auto = sim.people[id].auto
	# 同体型沿用原步幅。小体型缩短实际落脚间距，保留压痕尺寸和转角。
	_stride = maxf(.29, STRIDE * sim.Cast.RATIO[id])
	_reply.clear()
	_greeting = {}
	_days_id = sim.days.get_instance_id()
	_today = Diary.day(sim)
	_teams = [sim.team(finder).duplicate(), sim.team(friend).duplicate()]
	_last = sim.people[friend].p
	_clock = sim.time
	_path = route
	_armed = not staged
	serial += 1
	sim.say("嘘，听见踩雪声了吗？顺着院门里那串脚印找一找。")
	return true

func _same_team(sim, id: int, before: Array) -> bool:
	var now: Array = sim.team(id)
	return now.size() == before.size() and now.all(func(i): return i in before)

func _valid(sim) -> bool:
	if not active() or _days_id != sim.days.get_instance_id() or _today != Diary.day(sim): return false
	if sim.selected != finder or sim.actor().zone != 0 or not _open(sim): return false
	if not _same_team(sim, finder, _teams[0]) or not _same_team(sim, friend, _teams[1]): return false
	var a: Dictionary = sim.people[friend]
	# 寻迹走动本身也会设 moving，绘制与菜单回调在同一帧仍要认这一步。
	return a.p == _last and a.auto == _auto and _available(sim, friend, true)

func occupant(sim, game = null, direction := Vector2.ZERO) -> int:
	if active(): return friend if _valid(sim) else -1
	if game == null or game.sim != sim or _reply.is_empty(): return -1
	return _reply[0] if _reply_live(game, direction) else -1

func _unlight() -> void:
	for mark in _marks.values():
		if is_instance_valid(mark):
			mark.hide()
			mark.queue_free()
	_marks.clear()

func stop() -> void:
	_unlight()
	finder = -1
	friend = -1
	_auto = false
	_stride = STRIDE
	guess = -1
	followed = 0
	_prompted = false
	_reply.clear()
	_greeting = {}
	message = ""
	prints.clear()
	_landings.clear()
	_path.clear()
	_armed = false
	_teams.clear()
	serial += 1

func _leave(sim) -> void:
	var same: bool = _days_id == sim.days.get_instance_id()
	stop()
	if same: sim.say("先散场啦。下回在家门口再玩。")

## 不把计划路点当脚印。每次只取伙伴实际走完的一小步，转角必留，隔墙不连。
func step(sim) -> void:
	if not active(): return
	if not _valid(sim):
		_leave(sim)
		return
	var elapsed := clampf(sim.time - _clock, 0., .12)
	_clock = sim.time
	if sim.pace <= 0. or elapsed <= 0.: return
	if not _path.is_empty():
		var actor: Dictionary = sim.people[friend]
		var distance := STEP * elapsed
		if _stride < STRIDE and not prints.is_empty():
			var remaining := _stride - _last.distance_to(prints[-1])
			if remaining > .0001 and _last.distance_to(_path[0]) >= remaining + .23:
				distance = minf(distance, remaining)
		var point := _last.move_toward(_path[0], distance)
		var snow := on_snow(sim, point)
		if not sim.nav.clear(0, _last, point) or (not snow and (not prints.is_empty() or point.distance_to(GATE) > 2.66)):
			_leave(sim)
			return
		sim.move(actor, point)
		_last = actor.p
		var corner := _last.distance_to(_path[0]) < .0002
		if corner:
			if not _armed and _last.is_equal_approx(START): _armed = true
			_path.remove_at(0)
		# 快到拐角时把这一步留给转折点，避免两枚印在同一处叠成团。
		var stride := prints.is_empty() or corner or (_last.distance_to(prints[-1]) >= _stride - .0001 \
				and _last.distance_to(_path[0]) >= .23)
		if _armed and snow and stride:
			if not prints.is_empty() and not sim.nav.clear(0, prints[-1], _last):
				_leave(sim)
				return
			_landings.append(_landing(sim, actor.face))
			prints.append(_last)
			# 第一脚踩上雪时，停在门口的领队目送伙伴。已经起步就由玩家掌握朝向。
			if prints.size() == 1 and _free(sim.actor()) and _near_gate(sim.actor()) \
					and sim.nav.clear(0, sim.actor().p, _last):
				_look_at(sim.actor(), _last)
	# 玩家必须自己逐段经过已留下的印，不能从岔口隔着石灯、雪堆直接认领。
	var here: Vector2 = sim.actor().p
	while followed < prints.size() and here.distance_to(prints[followed]) <= REACH \
			and sim.nav.clear(0, here, prints[followed]):
		followed += 1
	# 走到最后一印才回头。只转落单伙伴的朝向，站位和其他人的行程照旧。
	if not _prompted and _path.is_empty() and followed == prints.size() \
			and Choices.near(sim, finder, friend, REACH):
		var toward := here - _last
		if not toward.is_zero_approx():
			var partner: Dictionary = sim.people[friend]
			partner.face = rotate_toward(partner.face, atan2(toward.x, toward.y), elapsed * 14.)
	if not _prompted and _path.is_empty() and can_confirm(sim):
		_prompted = true
		_face_pair(sim)
		sim.say("追上啦！打开「雪地寻脚印」，叫一声名字吧。")

static func _look_at(actor: Dictionary, target: Vector2) -> void:
	var toward: Vector2 = target - actor.p
	if not toward.is_zero_approx(): actor.face = atan2(toward.x, toward.y)

func _face_pair(sim) -> void:
	_look_at(sim.actor(), _last)
	_look_at(sim.people[friend], sim.actor().p)

func can_confirm(sim) -> bool:
	return _valid(sim) and sim.pace > 0. and not prints.is_empty() and _path.is_empty() \
			and followed == prints.size() and _free(sim.actor()) and _free(sim.people[friend]) \
			and Choices.near(sim, finder, friend, REACH)

func hint(sim) -> String:
	if not _valid(sim): return ""
	if can_confirm(sim): return "追上啦！停在身边，叫一声名字吧。"
	if prints.is_empty(): return "等一等，院门里传来踩雪声了。"
	if followed == prints.size() and not _path.is_empty(): return "前面还有踩雪声，下一步会落在哪儿？"
	var p: Vector2 = prints[mini(followed, prints.size() - 1)]
	if p.y > FORK.y + .45: return "回到院门外，沿门道找第一串脚印。"
	if p.x > 11.5: return "在岔路往两盏石灯中间拐，别进玄关。"
	if p.x > 6.8: return "贴着雪堆靠街的一边走，绕到另一头。"
	return "绕过雪堆，看看最后一对脚印旁边。"

func ask(sim) -> String:
	if not _valid(sim) or sim.pace <= 0.: return ""
	var here: Vector2 = sim.actor().p
	var fork: bool = here.distance_to(FORK) <= 1.65 and sim.nav.clear(0, here, FORK)
	message = "街坊　我看见啦，脚印在两盏石灯中间拐弯了！" if fork and _last.x < 12.5 else hint(sim)
	return message

func try_name(sim, id: int) -> bool:
	if not _valid(sim) or sim.pace <= 0. or id not in range(5) or id == finder: return false
	guess = id
	message = "咦，没答应。再跟几步，换个名字试试？"
	if guess == friend: message = "「嗯！」雪地里传来一声回应。"
	return true

func confirm(sim) -> bool:
	if not can_confirm(sim) or guess != friend: return false
	var who := [finder, friend]
	# 叫名字前可能又绕了半圈。按当前站位互看，挥手结束也回到这个方向。
	_face_pair(sim)
	var answer: String = sim.HEROES[friend] + "　被你找到啦！咱俩挨近一点拍张照吧。"
	stop()
	if sim.done.get(STAMP, 0) != Diary.day(sim):
		sim.done[STAMP] = Diary.day(sim)
		sim.days.diary.record(sim, TITLE, who, "从两盏石灯间一路跟着脚印，在雪堆另一头找到了彼此。")
	sim.say(answer)
	return true

## 复用雪橇片的压痕，局部 X 轴顺着实际来向。雪面只留左右交替的印，不标脚心。
func _landing(sim, face: float) -> Transform3D:
	var side := Vector2(cos(face), -sin(face))
	var foot := _last + side * (.105 if prints.size() % 2 else -.105)
	if not on_snow(sim, foot) or not sim.nav.clear(0, _last, foot): foot = _last
	var ground: float = sim.nav.ground(0, foot)
	var basis := Basis(Vector3.UP, face - PI / 2.) * Basis.from_scale(Vector3(3.1, 1., 2.7))
	return Transform3D(basis, Vector3(foot.x, ground + LIFT, foot.y))

## 随街面的脚下圈一起在快门、换景时隐藏。每帧按世界坐标落地，完全不借普通导航。
func _stamp(ring: MeshInstance3D, i: int) -> void:
	if not _marks.has(i):
		var piece: MeshInstance3D
		if _marks.is_empty():
			var library := load("res://snow_street/library/sleigh_props.res")
			var ink := StandardMaterial3D.new()
			ink.albedo_color = IMPRESSION
			ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			piece = Library.single(library, "屋顶蹄印", {}, {"solid": ink})
			piece.layers = ring.layers
		else:
			piece = _marks.values()[0].duplicate()
		ring.add_child(piece)
		_marks[i] = piece
	var mark: MeshInstance3D = _marks[i]
	mark.global_transform = _landings[i]
	mark.show()

## 仅由直接相认的按钮在关页后发起。快门和失败的招呼都不留下待匹配的角色。
func greet_pair(game, partner: int, leader: int) -> void:
	var sim = game.sim
	var moments = game.art.moments
	if sim.selected != leader or _days_id != sim.days.get_instance_id() or _today != Diary.day(sim): return
	if not moments.greet(game, partner, "paw", 1): return
	_greeting = moments.current
	_greeting.friend = leader
	_greeting.ids.append(leader)
	_reply = [partner, leader]
	_teams = [sim.team(leader).duplicate(), sim.team(partner).duplicate()]
	_auto = sim.people[partner].auto

func _pair_present(game) -> bool:
	var sim = game.sim
	var partner: int = _reply[0]
	var leader: int = _reply[1]
	if _days_id != sim.days.get_instance_id() or _today != Diary.day(sim) or sim.selected != leader: return false
	if _greeting.kind != "greet" or _greeting.part != "paw" or _greeting.ids != _reply \
			or _greeting.lead != partner or _greeting.friend != leader: return false
	if game.pointing or not game.contact.fingers.is_empty() or game.contact.multiple \
			or game.touch_walk.stick_finger >= 0 or game.touch_walk.run_finger >= 0: return false
	if game.tale.guiding() or not game.art.moments.valid(game) or not _open(sim): return false
	if not _same_team(sim, leader, _teams[0]) or not _same_team(sim, partner, _teams[1]): return false
	return sim.people[partner].auto == _auto and _available(sim, partner) and _free(sim.actor()) \
			and Choices.near(sim, leader, partner, REACH)

## 排期先于 moments.step。每个模拟子步和绘制都只认按钮创建的那一个事件。
func _reply_live(game, direction := Vector2.ZERO) -> bool:
	var moments = game.art.moments
	var same := is_same(moments.current, _greeting) and not _greeting.is_empty()
	if same and direction == Vector2.ZERO and moments.elapsed < _greeting.length and _pair_present(game): return true
	if same: moments.halt()
	_reply.clear()
	_greeting = {}
	_teams.clear()
	return false

## 通用举爪姿势默认朝相机。只在本次双人回应里保持两人相认时的朝向。
func _face_reply(game) -> void:
	if not _reply_live(game): return
	var t: float = game.art.moments.elapsed
	var wave := smoothstep(.05, .38, t) * (1. - smoothstep(1.07, 1.68, t))
	for id in _reply:
		var model: Node3D = game.art.models[id]
		model.rotation.y = game.sim.people[id].face
		# 领队先招手，被找到的伙伴晚半拍回礼。沿用本帧招呼的双爪位移，
		# 只把举爪稍向对方送出。收手、打断和减弱动态仍随原来的招呼。
		var answer := smoothstep(.18, .39, t) if id == _reply[0] else 1.
		var pose: Dictionary = game.art.moments.frame(game, id).get("pose", {})
		for key in ["left_hand", "right_hand"]:
			if not model.parts.has(key) or not pose.has(key): continue
			var hand: Node3D = model.parts[key]
			var raised: Vector3 = pose[key].origin
			hand.position -= raised * (1. - answer)
			hand.position.z += minf(12., raised.z * .55) * answer
		# 身体一直朝着对方。举爪时跟着近侧的爪子稍稍偏头，留出两张侧脸。
		# 只叠加在本帧已有的招呼姿势上，不改角色朝向、机位或普通招呼。
		if not model.parts.has("head"): continue
		var side := model.to_local(game.camera.global_position).normalized().x
		var head: Node3D = model.parts.head
		head.basis = Basis(Vector3.UP, side * wave * (.31 if game.ui.motion_off else .41)) * head.basis

func paint(game) -> void:
	if not active():
		if not _reply.is_empty(): _face_reply(game)
		return
	for mark in _marks.values(): mark.hide()
	var sim = game.sim
	if not _valid(sim):
		_leave(sim)
		return
	if game.snapping or game.ui.page != "" or game.yard.active: return
	for i in range(maxi(0, followed - 3), prints.size()):
		_stamp(game.art.ring, i)

func page(ui) -> void:
	Menu.page(ui, self)
