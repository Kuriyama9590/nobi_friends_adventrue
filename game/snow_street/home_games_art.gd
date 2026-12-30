extends RefCounted
## 在正常角色绘制后复用原有动作。只藏这轮尚未发现的伙伴，不接管寻路或镜头。
const Games = preload("res://snow_street/home_games.gd")
const Pose = preload("res://snow_street/companion_pose.gd")
const MOTIONS := ["look", "wink", "look", "wink", "look"]
const PEEK := 1.85
# 车头在 Train 的房间坐标内，节点原点本身不在轨道上。
const ENGINE := Vector3(11.15, 4.5, 6.92)
var owner: int = -1
var seen: Array = []
var reveal: Dictionary = {}


func install(game) -> void:
	owner = game.sim.days.games.get_instance_id()
	seen = []
	reveal.clear()


func _gesture(game, who: int, kind: String, time: float) -> void:
	var model: Node3D = game.art.models[who]
	if not model.visible:
		return
	var event := {"kind": kind, "length": 3.2, "lead": who, "friend": -1, "ids": [who]}
	var frame := Pose.frame(event, time, who, game.sim, game.camera, Vector2.ZERO, game.ui.motion_off)
	if frame.is_empty():
		return
	model.rotation = frame.rot
	model.animate(frame.pose, frame.cel, game.sim.time, false)


func _platform_pose(game, event: Dictionary, who: int, engine: Vector3, t: float) -> void:
	var sim = game.sim
	var lead: bool = who == event.lead
	var mate: int = event.friend if lead else event.lead
	# signal 原有的半拍延迟留给回礼，开车前两只先一起看车。
	var sample := t if lead else t + .19 * (1. - smoothstep(0., .7, t))
	var frame := Pose.frame(event, sample, who, sim, game.camera, Vector2.ZERO, game.ui.motion_off)
	if frame.is_empty():
		return
	var at: Vector3 = sim.at(who)
	var view: Vector3 = game.camera.global_position - at
	if game.camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		view = game.camera.global_basis.z
	var front := atan2(view.x, view.z)
	var track := atan2(engine.x - at.x, engine.z - at.z)
	var look := clampf(angle_difference(front, track), -.37, .37)
	var stop := Games.STOP_BEGIN * Games.TRAIN_TIME
	var end := Games.STOP_END * Games.TRAIN_TIME
	var turn := Pose.band(t, 0., .18, Games.TRAIN_TIME - .64, Games.TRAIN_TIME)
	var strength := .43 if game.ui.motion_off else 1.
	var exchange := 0.
	if mate >= 0:
		# 驾驶者先转头招呼，伙伴等车停稳再抬头回礼。侧身幅度小于转头，给爪子留出轮廓。
		var delta: Vector3 = sim.at(mate) - at
		var toward := angle_difference(front, atan2(delta.x, delta.z))
		exchange = Pose.band(t, stop - .48 if lead else stop, stop if lead else stop + .31, end, end + .53)
		look = lerpf(look, clampf(toward, -.92, .92), exchange)
	var body := look * .25
	frame.rot.y = lerp_angle(sim.people[who].face, front + body, turn)
	var head: Transform3D = frame.pose.head
	var tilt := float(frame.tilt)
	head.basis = Basis(Vector3.UP, (look - body) * turn) \
			* Basis(Vector3.RIGHT, (-.05 - .19 * exchange) * turn * strength) * Basis(Vector3.BACK, tilt)
	frame.pose.head = head
	var call := Pose.band(t, stop - .42, stop, stop + .07, stop + .4)
	var reply := Pose.band(t, stop + .06, stop + .34, stop + .55, end)
	if not lead:
		frame.offset.y *= 2.6
		frame.cel = "laugh" if reply > .3 else "smile"
	var model: Node3D = game.art.models[who]
	var before := model.transform
	model.position = at + frame.offset
	model.rotation = frame.rot
	model.animate(frame.pose, frame.cel, sim.time, false)
	# 普通动作会把豆豆手收回身体两侧。沿用滑雪冲线时的抬爪做法，在限位后举到脸颊旁。
	var right: Node3D = model.parts.right_hand
	if frame.prop == "Train":
		right.position = right.position.lerp(Vector3(89., 86., 22.), frame.reveal)
	if mate >= 0:
		var paw: Node3D = model.parts.left_hand if lead else right
		var target := Vector3(-85. if lead else 85., 94., 39.)
		paw.position = paw.position.lerp(target, (call if lead else reply) * strength)
	# life_art 的背包随原来的朝向摆放，转身时也要跟着背部走。
	var bag: Node3D = game.art.bags[who]
	if bag.visible:
		bag.transform = model.transform * before.affine_inverse() * bag.transform
	frame.habit_elapsed = t
	game.art.moments.after_actor(game.art, who, model, frame)


func _train(game, driver: int) -> void:
	var sim = game.sim
	var progress := Games.train_progress(sim.people[driver])
	# life_art 先绘制房间。保持原来的两米行程和楼层显隐，在两端留出实际静止时间。
	var train: Node3D = game.art.rooms.get_node("Train")
	train.position.x = 2. * (smoothstep(.09, Games.STOP_BEGIN, progress) \
			- smoothstep(Games.STOP_END, Games.PARKED, progress))
	if not train.visible or game.ui.page == "衣橱" or game.eve.active or game.tale.visible() \
			or game.art.moments.petting or game.contact.rubbing or sim.story > 0. or sim.meeting:
		return
	var friend := Games.train_friend(sim, driver)
	var ids := [driver]
	if friend >= 0:
		ids.append(friend)
	# 复用两人挥手回应。买来的车从持有者手中亮相，轨道上的家用车仍可单独玩。
	var event := {"kind": "signal", "length": Games.TRAIN_TIME, "lead": driver, "friend": friend, "ids": ids}
	var elapsed := progress * Games.TRAIN_TIME
	for who: int in ids:
		var model: Node3D = game.art.models[who]
		if not model.visible or who in game.art.moments.current.get("ids", []):
			continue
		event.kind = "train" if who == driver and sim.bag.quantity(driver, Games.TOY) > 0 else "signal"
		_platform_pose(game, event, who, train.to_global(ENGINE), elapsed)


func update(game) -> void:
	var sim = game.sim
	var state: Games = sim.days.games
	if owner != state.get_instance_id():
		install(game)
	if not state.active() and sim.actor().zone in [1, 2]:
		var driver := Games.train_driver(sim)
		if driver >= 0:
			_train(game, driver)
	if not state.active() or state.session.seeker != sim.selected or game.eve.active \
			or game.tale.visible() or game.ui.page == "衣橱" or sim.story > 0. or sim.meeting:
		seen.clear()
		reveal.clear()
		return
	var actor: Dictionary = sim.actor()
	for who: int in state.session.order:
		var person: Dictionary = sim.people[who]
		if person.zone != actor.zone or not person.tasks.is_empty() and state.session.ready:
			continue
		if who in state.session.found:
			if who not in seen:
				reveal[who] = sim.time
			if reveal.has(who) and sim.time - reveal[who] < 3.2 and person.busy == "":
				_gesture(game, who, "wink", sim.time - reveal[who])
			continue
		var peek: bool = state.session.ready and state.session.moved and actor.stair < 0. \
				and actor.p.distance_to(person.p) < PEEK and sim.nav.clear(actor.zone, actor.p, person.p)
		game.art.icons[who].hide()
		game.art.bags[who].hide()
		if not peek:
			game.art.models[who].hide()
			game.art.shadows[who].hide()
		else:
			_gesture(game, who, MOTIONS[who], 1.6 if game.ui.motion_off else fmod(sim.time + who * .27, 3.2))
	seen = state.session.found.duplicate()
