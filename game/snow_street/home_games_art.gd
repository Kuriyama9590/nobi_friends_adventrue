extends RefCounted
## 在正常角色绘制后复用原有动作。只藏这轮尚未发现的伙伴，不接管寻路或镜头。
const Games = preload("res://snow_street/home_games.gd")
const Pose = preload("res://snow_street/companion_pose.gd")
const MOTIONS := ["look", "wink", "look", "wink", "look"]
const PEEK := 1.85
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


func update(game) -> void:
	var sim = game.sim
	var state: Games = sim.days.games
	if owner != state.get_instance_id():
		install(game)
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
