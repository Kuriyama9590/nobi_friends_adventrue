extends RefCounted
## 窗边一口点心试样。选中时沿用原结算，后续只有镜头和关节，不排任务、改存档或接管输入。
const Eve = preload("res://snow_street/eve_dressing.gd")
const Supper = preload("res://snow_street/supper_motion.gd")
const Rig = preload("res://nobi_study/rig_adapter.gd")
const FINISH := 1.78
const SWALLOW := 1.15
const FIRST_BITE := .64
const SECOND_BITE := 1.03
const LAST_BITE := 1.37
const STAR_GONE := 1.48
const STAR_PARTS := ["整块星星饼", "一口星星饼", "两口星星饼", "最后一小口"]
var who := -1
var item := ""
var age := 0.
var food: Node3D
var _stars: Array[Mesh] = []
var _start: Vector2
var _yaw := 0.
var _view: Array


# house_bottom.blend 客厅台面上原有的果实与梗、奶油蛋糕与莓果、红白桶顶部的一口。
# 原件在同一坐标系，仅换共同枢轴，不拆散重排，也不从桌上移走东西。
func _portion(game, pivot: Vector3, dots: Array[int], layers: Array[int], dot: Vector3, layer: Vector3) -> Node3D:
	var room: Node3D = game.art.rooms.get_node("Lounge")
	var trim: MultiMeshInstance3D = room.get_node("Batch1")
	var wood: MultiMeshInstance3D = room.get_node("Batch4")
	var t := trim.multimesh.get_buffer()
	var w := wood.multimesh.get_buffer()
	if not game.lounge._at(t, dots[0], dot) or not game.lounge._at(w, layers[0], layer):
		push_error("窗边点心批次有变，请重新核对 " + item)
		return null
	var root := Node3D.new()
	root.name = item
	root.add_child(game.lounge._copy(trim, t, dots, "Topping", pivot))
	if item != "爆米花": # 100 是桶壁定位，不拿走纸桶。
		root.add_child(game.lounge._copy(wood, w, layers, "Base", pivot))
	for batch in root.get_children():batch.material_override = game.surface
	return root


func _controls(game) -> Array:
	return [game.yaw, game.tilt, game.distance, game.height_m, game.bird, game.oblique, game.map_pitch]


func ready(game) -> bool:
	var sim = game.sim
	return game.ui.visible and not game.snapping and not game.skiing.visible \
		and sim.days.furniture._ready_to_sit(sim, sim.selected) and not sim.meeting \
		and sim.story <= 0. and sim.days.night.active < 0 and sim.days.bonds.action.is_empty() \
		and game.art.moments.current.is_empty()


func stop() -> void:
	if is_instance_valid(food):
		food.hide()
		food.queue_free()
		food = null
	_stars.clear()
	who = -1
	item = ""


func begin(game, choice: String) -> bool:
	stop()
	who = game.sim.selected
	item = choice
	_start = game.sim.actor().p
	_yaw = PI * .5 if _start.y > 10.76 else PI
	age = 0.
	_view = _controls(game)
	match item:
		"水果":
			food = _portion(game, Vector3(8.25, 1.539, 12.178), [386, 387], [95],
				Vector3(8.25, 1.539, 12.178), Vector3(8.25, 1.651, 12.178))
		"星星饼干":
			var icing := StandardMaterial3D.new()
			icing.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			icing.vertex_color_use_as_albedo = true
			icing.vertex_color_is_srgb = true
			icing.cull_mode = BaseMaterial3D.CULL_DISABLED
			# 四个原件共用原点与糖衣。只保留双爪之间的一个实例。
			for label in STAR_PARTS:
				var part := Eve.part(label, {}, {"Icing":icing})
				_stars.append(part.mesh)
				if food == null:food = part
				else:part.free()
		"小蛋糕":
			food = _portion(game, Vector3(8.866, 1.502, 12.416), [438, 439], [112, 113],
				Vector3(8.866, 1.582, 12.422), Vector3(8.866, 1.477, 12.416))
		"爆米花":
			food = _portion(game, Vector3(9.163, 1.800, 11.821),
				[396, 397, 398, 399, 400, 401, 402, 403, 404, 405, 406, 407, 408], [100],
				Vector3(9.163, 1.824, 11.821), Vector3(9.163, 1.551, 11.998))
	if food:
		game.art.add_child(food)
		food.hide()
		return true
	stop()
	return false


func advance(game, dt: float, here: bool) -> void:
	age += dt
	if not here or game.sim.selected != who or game.ui.page != "" or not ready(game) \
			or game.sim.actor().p != _start or game.ui.expanded or _controls(game) != _view or age >= FINISH:
		stop()


func shot(game) -> Array[Vector3]:
	var size: float = game.art.RATIO[who]
	var aim: Vector3 = game.sim.at(who) + Vector3.UP * .5 * size
	return [aim + Vector3(.35, .39, 1.68).rotated(Vector3.UP, _yaw) * size, aim]


func paint(game) -> void:
	var model: Node3D = game.art.models[who]
	var t := age
	var star := item == "星星饼干"
	if star and game.ui.motion_off:
		# 定格取饼、触嘴、放低看缺口、最后一口和空爪笑，省去连续翻转。
		if age < .53:t = .4
		elif age < .87:t = .62
		elif age < 1.25:t = 1.2
		elif age < STAR_GONE:t = 1.44
		else:t = 1.6
	elif game.ui.motion_off:
		t = .48 if age < .72 else .98 if age < SWALLOW else 1.6
	var lift := smoothstep(.53, .93, t)
	var hold := smoothstep(0., .23, t) * (1. - smoothstep(1.18, 1.53, t))
	var swallow := SWALLOW
	if star:
		lift = smoothstep(.41, .59, t) - smoothstep(.65, .79, t) \
			+ smoothstep(.81, .97, t) - smoothstep(1.04, 1.17, t) + smoothstep(1.22, 1.35, t)
		swallow = STAR_GONE
		hold = smoothstep(0., .23, t) * (1. - smoothstep(swallow, 1.6, t))
	var tiny := who == 4
	var pose := {}
	Supper.pour_pose(pose, .17 if star else lerpf(.17, .4, lift), tiny)
	for side in [-1, 1]:
		var hand := "left_hand" if side < 0 else "right_hand"
		if tiny:
			pose[hand].origin += Vector3(-side * 25., -12. + 10. * lift, 26.)
		elif star:
			pose[hand].origin += Vector3(-side * 10., -1. + 10. * lift, 11.)
		else:
			pose[hand].origin += Vector3(-side * 10., -1. - 3. * lift, 11.)
		pose[hand].origin *= hold
	pose.head = Transform3D(Basis(Vector3.RIGHT, (.04 if tiny else .16) * lift * hold),
		Vector3(0., 0., -4.) * lift * hold)
	model.rotation.y = _yaw
	var face := "beam" if t >= swallow else "wow" if lift > .6 else "smile"
	if star and t < swallow:
		if t >= LAST_BITE:face = "munch"
		elif t >= SECOND_BITE:face = "bite" if t > 1.27 else "chew"
		elif t >= FIRST_BITE:face = "bite" if t > .86 else "munch"
		elif lift > .45:face = "bite"
	model.animate(pose, face, game.sim.time, false)
	# Yesbi 头身共用关节。沿用铺被子的末端对齐，按自身局部高度贴腹托住。
	if tiny:
		for side in [-1, 1]:
			var paw: Node3D = model.parts.left_hand if side < 0 else model.parts.right_hand
			var touch := Vector3(side * 16., 43. + 11. * lift, 42. + lift)
			paw.global_position = paw.global_position.lerp(model.to_global(touch), hold)
	if not food:return
	food.visible = model.visible and t >= .19 and t < swallow
	if not food.visible:return
	var grip: Vector3 = (model.parts.left_hand.global_position + model.parts.right_hand.global_position) * .5
	var mouth: Vector3 = game.art.rigs[who].anchor_global(Rig.Anchor.MOUTH).origin
	var local: Basis = model.global_basis
	# 角色限位之后取双爪中心，咬点跟头部挂点。大小用当事人自己的原画单位。
	var pinch := Vector3(0., -5. if tiny else -2., 17.)
	var rim := Vector3(0., 17., -7.)
	var orient := Basis.IDENTITY
	var units := 180.
	match item:
		"星星饼干":
			var cookie := food as MeshInstance3D
			var stage := int(t >= FIRST_BITE) + int(t >= SECOND_BITE) + int(t >= LAST_BITE)
			cookie.mesh = _stars[stage]
			units = .76
			# 先咬正上方的角，放低时转过一角。两处缺口朝上停一拍，再把短边送回嘴边。
			var last := smoothstep(1.22, 1.35, t)
			var turn := smoothstep(.66, .94, t) - .5 * (smoothstep(1.05, 1.17, t) + last)
			var tilt := Basis(Vector3.RIGHT, .18)
			orient = tilt * Basis(Vector3.BACK, PI * .5 - TAU / 5. * turn)
			rim = tilt * Vector3(0., lerpf(31., 22., last), -4.) * units
			# 先随掌心走，临近合口才贴嘴，避免低头与举爪叠加让饼上下反跳。
			pinch = Vector3(0., -5., 11.)
			lift = smoothstep(.65, 1., lift)
		"小蛋糕":
			units = 168.
			orient = Basis(Vector3.UP, PI * .5)
			rim = Vector3(0., 15., -5.)
		"爆米花":
			units = 194.
			rim = Vector3(0., 11., -6.)
	var center := (grip + local * pinch).lerp(mouth - local * rim, lift)
	food.global_transform = Transform3D(local * orient.scaled_local(Vector3.ONE * units), center)
