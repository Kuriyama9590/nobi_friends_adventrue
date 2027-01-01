extends RefCounted
## 门口取景与相认姿态只影响本帧。相认复用本局实走落点，随回应撤回。
var _landings: Array[Transform3D] = []

func reunion(trail, game) -> void:
	if trail._reply.is_empty():
		if not _landings.is_empty():
			trail.snow.clear()
			_landings.clear()
		return
	_stage_pair(trail, game)
	trail.snow.paint(game, _landings)

func _stage_pair(trail, game) -> void:
	var t: float = game.art.moments.elapsed
	var found_env := smoothstep(.24, .38, t) * (1. - smoothstep(1.12, 1.64, t))
	var find_env := smoothstep(.06, .34, t) * (1. - smoothstep(1.12, 1.64, t))
	var strength := .45 if game.ui.motion_off else 1.
	# _reply 固定为 [被找到的伙伴, 寻找者]。寻找者先向外亮爪，伙伴晚半拍回应；四只手都抬离脸颊投影。
	_raise(trail, game, trail._reply[1], find_env * strength,
		Vector3(-54., 24., 22.), Vector3(62., 26., 20.), "joy")
	_raise(trail, game, trail._reply[0], found_env * strength,
		Vector3(-36., 24., 20.), Vector3(34., 24., 24.), "joy")

func _raise(_trail, game, id: int, env: float, left_add: Vector3, right_add: Vector3, cel: String) -> void:
	if id < 0 or id >= game.art.models.size() or env <= 0.: return
	var model: Node3D = game.art.models[id]
	if not is_instance_valid(model): return
	for item: Array in [["left_hand", left_add], ["right_hand", right_add]]:
		var key: String = item[0]
		if model.parts.has(key):
			(model.parts[key] as Node3D).position += (item[1] as Vector3) * env
	if model.get("ink") != null and model.get("canvas") != null and model.ink.cel != cel:
		model.ink.set_cel(cel)
		model.canvas.render_target_update_mode = SubViewport.UPDATE_ONCE


# 领队留在门槛时，低机位会沿同一条直线穿过领队和门柱。沿原机臂向上绕，
# 保持玩家的方位、焦点和臂长，走出门口或转到侧面就退回本帧的原镜头。
func gate_view(trail, game) -> void:
	if not game is Node or not game.boom.origin.is_finite() or game.snapping or game.bird or game.oblique or game.ui.page != "": return
	var at: Vector2 = game.sim.actor().p
	var weight := 1. - smoothstep(.15, 1.35, at.distance_to(trail.GATE))
	if weight <= 0. or trail.followed > 3: return
	var cam: Camera3D = game.camera
	var pivot: Vector3 = game.boom.origin
	var arm := cam.position - pivot
	var flat := Vector3(arm.x, 0., arm.z)
	if flat.length() < .01: return
	var heading := flat.normalized()
	weight *= smoothstep(-.12, .10, heading.z)
	weight *= smoothstep(0., .5, game.sim.time - trail._started_at)
	var pitch := atan2(arm.y, flat.length())
	if weight <= 0. or pitch >= 1.33: return
	# 侧看还要越过两座门灯的灯晕。保留手势对俯仰的调节量。
	var lift := lerpf(.58, .86, smoothstep(.45, .83, absf(heading.x)))
	var angle := lerpf(pitch, 1.33, lift * weight)
	var raised := (heading * cos(angle) + Vector3.UP * sin(angle)) * arm.length()
	if game.boom.available(game.boom.grids.street, pivot, raised) < raised.length() - .001: return
	cam.position = pivot + raised
	cam.look_at(pivot + Vector3.UP * game.tilt * minf(1., arm.length() / 3.))
