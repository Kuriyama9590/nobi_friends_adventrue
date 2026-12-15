extends Node2D

## 五小只。动画时钟由测试场提供，采样不依赖上一帧或播放方向。
const Art = preload("res://actor/art.gd")

const Daily = preload("res://actor/daily.gd")
const Gait = preload("res://actor/gait.gd")
const HEROES := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]
const DIRECTIONS := [Vector2.DOWN, Vector2.LEFT, Vector2.UP, Vector2.RIGHT]
const DIRECTIONS_TEXT := ["正面", "向左", "背面", "向右"]
const DIAGONALS := [Vector2(-1,1), Vector2(-1,-1), Vector2(1,-1), Vector2(1,1)]

const CLIPS := {
	"idle": {"title": "待机", "frames": 48},
	"walk": {"title": "走路", "frames": Gait.WALK_FRAMES},
	"jump": {"title": "跳跃", "frames": 24},
	"cheer": {"title": "欢呼", "frames": 36},
	"hit": {"title": "受击", "frames": 18},
	"cast": {"title": "施法", "frames": 30},
}
const SUPPORT := {
	"wave": {"title": "招手", "frames": 28},
	"find": {"title": "找星星", "frames": 36},
}
const RUN := {"run": {"title": "跑步", "frames": Gait.RUN_FRAMES}}
var hero := "Nobi"
var facing := Vector2.DOWN
var diagonal: bool:
	get: return facing.x != 0 and facing.y != 0
var gait := Gait.new()
var daily := Daily.new()
var _daily := false
var _rest := 0.0
var _parts: Array[Node2D] = []
var _stepping := false


func set_hero(value: String) -> void:
	hero = value
	for layer in _parts:
		layer.set_hero(value)


func clips() -> Dictionary:
	var choices := CLIPS.duplicate()
	if hero == "Yesbi":
		choices.erase("hit")
		choices.erase("cast")
		choices.merge(SUPPORT)
	choices.merge(RUN)
	choices.merge(Daily.CLIPS)
	if hero == "Yesbi":
		choices.nap = Daily.CLIPS.nap.merged({"title": "倒头睡"}, true)
	return choices

# 每格按「起点、脸部原画、调试名称」记录，切换时直接换画，不做插值。
const CELS := {
	"wave": [[0.0,"smile","看过来"], [0.12,"laugh","挥手"], [0.58,"beam","眯眼笑"], [0.88,"smile","收手"]],
	"find": [[0.0,"smile","寻找"], [0.28,"wow","发现"], [0.48,"joy","捧起星星"], [0.86,"laugh","收好"]],
	"idle": [[0.0,"smile","呼吸"], [0.37,"blink","眨眼"], [0.42,"smile","呼吸"]],
	"walk": [[0.0,"smile","第一步着地"], [0.25,"smile","提脚经过"],
		[0.5,"smile","第二步着地"], [0.75,"smile","提脚经过"]],
	"run": [[0.0,"go","第一步着地"], [1.0/12,"go","压低重心"], [3.0/12,"go","蹬地"],
		[5.0/12,"go","腾空"], [0.5,"go","第二步着地"], [7.0/12,"go","压低重心"],
		[9.0/12,"go","蹬地"], [11.0/12,"go","腾空"]],
	"jump": [[0.0,"smile","准备"], [0.06,"brace","压低"], [0.2,"wow","蹬地"],
		[0.38,"laugh","腾空"], [0.69,"wow","下落"], [0.8,"squeeze","落地"],
		[0.89,"smile","回弹"]],
	"cheer": [[0.0,"smile","准备"], [0.08,"squeeze","蓄力"], [0.19,"joy","举爪"],
		[0.33,"joy","欢呼"], [0.48,"laugh","笑起来"], [0.59,"joy","再欢呼"], [0.74,"joy","摇一摇"],
		[0.87,"beam","满足"], [0.96,"smile","收势"]],
	"hit": [[0.0,"smile","准备"], [0.1,"wow","惊讶"], [0.16,"ouch","受击"],
		[0.44,"squeeze","缓冲"], [0.64,"wow","回神"], [0.8,"blink","眨眼"],
		[0.86,"smile","站稳"]],
	"cast": [[0.0,"smile","准备"], [0.07,"brace","集中"], [0.26,"joy","聚光"],
		[0.52,"laugh","施放"], [0.7,"beam","余光"], [0.88,"smile","收势"]]
}

@onready var rig: Skeleton2D = $Skeleton2D
@onready var body: Bone2D = $Skeleton2D/Body
@onready var head: Bone2D = $Skeleton2D/Body/Head
@onready var crown: Bone2D = $Skeleton2D/Body/Head/Crown
@onready var neck: Bone2D = $Skeleton2D/Body/Neck
@onready var prop := $Prop
@onready var effects: Node2D = $Effects
@onready var joints: Node2D = $Joints
var _pose_name := ""
var _clip := "idle"
var _time := 0.0
var _lift := 0.0


func _ready() -> void:
	for node in find_children("*", "Node2D", true, false):
		if node is Art:
			_parts.append(node)
			node.set_hero(hero)
	prop.draw.connect(_draw_prop)
	effects.draw.connect(_draw_effects)
	joints.draw.connect(_draw_joints)
	sample("idle", 0.0, false, false, false)


static func cels(key: String) -> Array:
	return Daily.CLIPS[key].cels if Daily.CLIPS.has(key) else CELS[key]


func get_pose_name() -> String:
	return _pose_name


func sample(clip: String, phase: float, hat: bool, scarf: bool, bones: bool,
		direction := Vector2.DOWN) -> void:
	_daily = Daily.CLIPS.has(clip)
	_clip = clip if _daily or CELS.has(clip) else "idle"
	if (hero == "Yesbi" and _clip in ["hit", "cast"]) or (hero != "Yesbi" and SUPPORT.has(_clip)):
		_clip = "idle"
	_stepping = _clip in ["walk", "run"]
	if _stepping or _clip == "idle":
		facing = direction if direction in DIRECTIONS or direction in DIAGONALS else Vector2.DOWN
	else:
		facing = direction if _clip == "jump" and direction in DIRECTIONS else Vector2.DOWN
	# 侧视骨架统一沿局部 +X 运动，左右两面各自绘制眼斑、垂耳与眼罩。
	rig.scale.x = -1.0 if facing.x < 0 else 1.0
	for layer in _parts:
		layer.set_view(facing, _stepping)
	var t := clampf(phase, 0.0, 1.0)
	_time = t
	var sequence := cels(_clip)
	var frame: Array = sequence[0]
	for cel in sequence:
		if t < cel[0]:
			break
		frame = cel
	head.get_node("Face").set_cel(frame[1])
	_pose_name = frame[2]
	crown.get_node("Headwear").set_cel("hat" if hat else "leaves")
	neck.get_node("Scarf").visible = scarf

	# 脚底不随躯干的挤压滑动。左右手用向外为零度的局部角度。
	var swing := sin(TAU * t)
	var height := 1.0
	var shift := 0.0
	var tilt := 0.0
	var left := 18.0
	var right := 18.0
	var lean := 0.0
	_lift = 0.0
	match _clip:
		"wave":
			var wave := _keys(t, [0,0, 0.14,1, 0.78,1, 1,0])
			right -= (74 + 20 * sin(6 * TAU * t)) * wave
			tilt = -8 * wave
			height = 1.0 + wave * 0.04 * sin(3 * TAU * t)
		"find":
			var found := _keys(t, [0,0, 0.25,0, 0.5,1, 0.78,1, 1,0])
			tilt = 14 * sin(TAU * t)
			height = _keys(t, [0,1, 0.25,0.87, 0.5,1.085, 0.82,1.0, 1,1])
			left -= 66 * found
			right = left
		"idle":
			height = 1.0 + 0.021 * swing
			tilt = 2.3 * swing
			if diagonal:
				lean = 4.0
				tilt *= 0.72 * facing.y
			left += 4 * swing
			right -= 4 * swing
		"walk", "run":
			gait.sample(hero, facing, _clip == "run", t)
			height = gait.height
			shift = gait.shift
			tilt = gait.tilt
			lean = gait.lean
			_lift = gait.lift
		"jump":
			height = _keys(t, [0,1, 0.16,0.83, 0.24,1.08, 0.43,1, 0.71,1.05,
				0.79,1, 0.84,0.82, 0.92,1.035, 1,1])
			var u := clampf((t - 0.22) / 0.57, 0.0, 1.0)
			_lift = 4.0 * 78.0 * u * (1.0 - u)
			tilt = -5 * sin(PI * u)
			left = _keys(t, [0,18, 0.16,38, 0.32,-54, 0.65,-42, 0.83,30, 1,18])
			right = left
		"cheer":
			var joy := _keys(t, [0,0, 0.14,0, 0.28,1, 0.76,1, 0.95,0])
			height = _keys(t, [0,1, 0.14,0.86, 0.23,1.09, 0.33,1, 0.79,1, 0.9,0.93, 1,1])
			height += 0.024 * sin(8 * PI * t) * joy
			var excitement: float = {"Nobi": 8.0, "Bobo": 5.0, "Bibi": 10.0, "Banban": 6.0, "Yesbi": 12.0}[hero]
			tilt = excitement * sin(4 * PI * t) * joy
			left = 18 + (-73 + 17 * sin(8 * PI * t)) * joy
			right = 18 + (-73 - 17 * sin(8 * PI * t)) * joy
		"hit":
			height = _keys(t, [0,1, 0.12,1, 0.21,0.85, 0.37,1.05, 0.55,0.95, 0.81,1])
			shift = _keys(t, [0,0, 0.12,0, 0.21,-25, 0.5,6, 0.72,-2, 1,0])
			tilt = shift * 0.62
			left += 1.8 * shift
			right += 2.6 * shift
		"cast":
			height = _keys(t, [0,1, 0.27,0.91, 0.52,1.04, 0.63,0.97, 0.9,1])
			shift = _keys(t, [0,0, 0.32,-9, 0.54,11, 0.72,4, 1,0])
			tilt = shift * 0.6
			right = _keys(t, [0,18, 0.28,-17, 0.52,-59, 0.64,-23, 0.81,-20, 1,18])
			left = _keys(t, [0,18, 0.4,34, 0.54,-8, 1,18])

	if _daily:
		daily.sample(_clip, hero, t)
		height = daily.height
		tilt = daily.tilt
	_rest = daily.rest if _daily else 0.0
	head.get_node("Fruit").set_cheeks(daily.cheeks if _daily else 0.0)
	prop.visible = _clip == "eat"
	if prop.visible:
		prop.queue_redraw()
	body.scale = Vector2(1.0 + (1.0 - height) * 0.57, height)
	body.position = Vector2(shift, -12 - 33 * height - _lift)
	head.position = Vector2(lean, -65) + (daily.offset if _daily else Vector2.ZERO)
	if diagonal and hero == "Yesbi": head.position.y += 6.0
	head.rotation_degrees = 0.0 if hero == "Bibi" and facing.x != 0.0 else tilt
	head.scale = Vector2(1 + 0.016 * _rest, 1 - 0.045 * _rest) if hero != "Yesbi" else Vector2.ONE
	var falling := hero == "Yesbi" and _clip == "nap"
	if falling:
		head.scale = Vector2(1 - daily.squash, 1 + 0.45 * daily.squash)
		# 倒地前脚尖承重，落地后最低点改为身体侧缘。
		var support: float = head.get_node("Fruit").bottom_edge(head.transform) + 2.4
		for side in [-1, 1]:
			support = maxf(support, head.transform.basis_xform(daily.carrot_foot(side)).y + 12)
		head.position.y = -body.position.y - support
	var trail := gait.trail if _stepping else swing
	crown.rotation_degrees = -0.5 * tilt + (trail * 8 if hero == "Yesbi" else 0.0)
	crown.position = Vector2(-4 if diagonal else -7 if facing.x != 0 else 0, -57)
	crown.scale = Vector2.ONE
	if falling:
		crown.rotation_degrees = 8 * trail * (1 - _rest) - (6 if hat else 13) * _rest
		crown.scale.x = 1.0 - (0.2 if hat else 0.09) * _rest
		var crest := head.transform * crown.transform
		var edge: float = crown.get_node("Headwear").bottom_edge(crest)
		var overlap := body.position.y + crest.origin.y + edge + 2.5
		# 叶尖落地后稍稍弯下贴住地面，帽子只需避开地面。
		var contact := 0.0 if hat else smoothstep(0.86, 1.0, _rest)
		var adjust := maxf(0, overlap) + clampf(overlap, -9, 0) * contact
		crown.position -= head.transform.affine_inverse().basis_xform(Vector2(0, adjust))
	neck.position = head.transform * Vector2(0, 69) if hero == "Yesbi" else Vector2(lean * 0.3, -5)
	neck.scale = Vector2(0.82, 0.76) if hero == "Yesbi" else Vector2.ONE
	var tail := $Skeleton2D/Body/Tail
	tail.visible = hero != "Yesbi" and (hero == "Banban" or facing != Vector2.DOWN or _rest > 0)
	if tail.visible:
		tail.set_layer(3 if facing.y < 0 else 1)
		var profile := facing.x != 0
		tail.position = Vector2(-39 if profile else (14 if facing == Vector2.UP else 42), 16)
		if diagonal: tail.position = Vector2(-29,4 if hero == "Banban" and facing.y < 0 else 16)
		tail.scale.x = -1 if profile else 1
		tail.rotation_degrees = (14 if _stepping else 6) * trail
		if _rest > 0:
			if hero == "Banban":
				tail.position = tail.position.lerp(Vector2(60, 10), _rest)
				tail.rotation_degrees += _rest * (-14 + 5 * sin(t * 4 * TAU))
			else:
				tail.position = Vector2(15, -15).lerp(Vector2(75, -14), _rest)
				tail.rotation_degrees *= 0.4
	if hero == "Bibi":
		head.get_node("Face").set_flop(trail * (7 if _stepping else 1.5))
	neck.rotation_degrees = 0.3 * tilt
	# 伏地时围巾退到下巴后面，侧卧时则随胡萝卜一起转动。
	neck.get_node("Scarf").set_layer(3 if _rest > 0.33 and not falling else 6)
	if falling:
		neck.rotation_degrees = tilt
		if scarf:
			var bottom: float = body.position.y + neck.position.y + neck.get_node("Scarf").bottom_edge(neck.transform) + 2.3
			neck.position.y -= maxf(0, bottom)
	elif _rest > 0:
		neck.position = neck.position.lerp(Vector2(64, -5), _rest)
		neck.rotation_degrees -= 73 * _rest
		neck.scale = Vector2.ONE.lerp(Vector2(0.5, 0.7), _rest)
	_arm($Skeleton2D/Body/LeftHand, -1.0, left)
	_arm($Skeleton2D/Body/RightHand, 1.0, right)
	_foot($Skeleton2D/Body/LeftFoot, -1.0)
	_foot($Skeleton2D/Body/RightFoot, 1.0)
	joints.visible = bones
	if bones:
		joints.queue_redraw()
	effects.queue_redraw()
	queue_redraw()


func _arm(bone: Bone2D, side: float, angle: float) -> void:
	var raise := smoothstep(-18.0, 55.0, -angle)
	var paw := bone.get_node("Paw")
	var small := hero == "Yesbi"
	bone.set_length(8.0 if small else 15.0)
	if diagonal:
		var near := side * facing.y < 0
		bone.position = gait.hand(side, small) if _stepping else Vector2(side * 42, 4 if near else -4)
		if small:
			bone.position = head.transform * (bone.position + Vector2(0, 58))
		paw.set_layer(7 if near else 1)
		bone.rotation_degrees = -side * gait.sway * 30 if _stepping else side * angle * 0.6
		return
	if _stepping:
		bone.position = gait.hand(side, small)
		if small:
			bone.position = head.transform * (bone.position + Vector2(0, 58))
		if facing.x != 0:
			paw.set_layer(7 if side < 0 else 1)
			bone.rotation_degrees = -side * gait.sway * 38
		else:
			var high := side * cos(TAU * (_time + (0.08 if gait.running else 0.0))) * facing.y
			paw.set_layer(7 if high > 0.05 else 3)
			bone.rotation_degrees = side * (30 - 60 * high)
		return
	if facing.x != 0:
		bone.position = Vector2(-4, 2 - raise * 21)
		paw.set_layer(7 if side < 0 else 1)
		bone.rotation_degrees = angle
		return
	if _clip == "cheer" and not small:
		var joy := _keys(_time, [0,0, 0.14,0, 0.28,1, 0.76,1, 0.95,0])
		var x := 57.0 if hero != "Bibi" else 54.0
		var wave := 4.0 * sin(8 * PI * _time + side)
		if hero == "Banban":
			wave += side * 5
		bone.position = Vector2(56 * side,-1).lerp(head.transform * Vector2(x * side,47 + wave),joy)
		bone.rotation_degrees = side * lerpf(18, -64, joy)
		paw.set_layer(7 if joy > 0.25 else 3)
		return
	if hero == "Yesbi":
		# 手直接挨着胡萝卜，歪头时一起转过去。
		bone.position = head.transform * Vector2(side * (58 - 5 * raise), 40 - 35 * raise)
		bone.set_length(8.0)
		bone.get_node("Paw").set_layer(7)
	else:
		var swing := clampf((18 - angle) / 30, -1.0, 1.0)
		bone.position = Vector2(side * (55 + 5 * swing + 6 * raise), -4 - 21 * raise)
		bone.set_length(15.0)
		bone.get_node("Paw").set_layer(7 if raise > 0.46 else 3)
	bone.rotation_degrees = side * angle
	if _daily:
		daily.pose_hand(bone, side, head.transform)


func _foot(bone: Bone2D, side: float) -> void:
	var shoe := bone.get_node("Shoe")
	var small := hero == "Yesbi"
	var profile := facing.x != 0
	var tuck := _lift / 78.0
	if _stepping:
		bone.position = gait.foot(side, small)
		if small and not diagonal:
			bone.position.x += head.position.x - sin(head.rotation) * 88.0
		bone.rotation_degrees = (side * gait.sway * (22 if gait.running else 12)) if profile else -side * 9.0
		if diagonal:
			bone.rotation_degrees = side * (gait.sway * (17 if gait.running else 10) - facing.y * 5)
	elif diagonal:
		bone.position = Vector2(side * (15 if small else 30) + (4 if small else 0), 34 - side * facing.y * 4)
		bone.rotation_degrees = -side * facing.y * 7
	elif profile:
		bone.position = Vector2(side * 21, 34 - 4 * tuck)
		bone.rotation_degrees = -side * 14 * tuck
	else:
		bone.position = Vector2(side * (47 - 2 * tuck), 33 - 5 * tuck)
		if small:
			var toe := head.transform * Vector2(side * 29, 94 - 3 * tuck)
			bone.position = Vector2(toe.x, 33 - 3 * tuck)
		if _daily:
			bone.position.x = side * (29.0 if small else 47.0) / body.scale.x
		bone.rotation_degrees = -side * tuck * 15
		if small and _clip == "nap":
			bone.position = head.transform * daily.carrot_foot(side)
			bone.rotation = head.rotation
		elif side > 0:
			bone.position.x += 36 * _rest
	if _stepping or profile:
		var near := side < 0 if profile else bone.position.y < 30
		if diagonal: near = side * facing.y < 0
		shoe.set_layer(3 if near else 1)
		shoe.set_cel("near" if near else "far")
	elif small:
		shoe.set_layer(3)
		shoe.set_cel("near")
	elif side > 0:
		body.get_node("Belly").update_feet()


static func _keys(t: float, pairs: Array) -> float:
	# 时间与骨骼参数成对排列，各关键姿势间用平滑插值。
	for i in range(2, pairs.size(), 2):
		if t <= pairs[i]:
			return lerpf(pairs[i-1], pairs[i+1], smoothstep(pairs[i-2], pairs[i], t))
	return pairs[-1]


func _draw() -> void:
	var lift_ratio := _lift / 78.0
	var radius := 75.0 - 24.0 * lift_ratio + 35 * _rest
	draw_set_transform(Vector2(0, -1), 0, Vector2(1, 0.17))
	for i in 5:
		draw_circle(Vector2.ZERO, radius - 4 * i, Color(0.46, 0.27, 0.15, 0.036 - lift_ratio * 0.021))


func _draw_prop() -> void:
	if _clip == "eat":
		daily.draw_cookie(prop, body.transform * head.transform)


func _draw_effects() -> void:
	if _daily:
		daily.draw(effects, body.transform * head.transform)
		return
	match _clip:
		"find":
			var shine := _keys(_time, [0,0, 0.24,0, 0.49,1, 0.79,1, 0.88,0])
			_flash(Vector2(92, -14 - 103 * shine), 23 * shine, 5)
		"cheer":
			var joy := _keys(_time, [0,0, 0.18,0, 0.28,1, 0.45,0.6, 0.61,1, 0.86,0])
			_flash(Vector2(-114,-158), 16 * joy)
			_flash(Vector2(-100,-179), 7 * joy)
			_flash(Vector2(112,-131), 12 * joy)
			_flash(Vector2(96,-160), 8 * joy)
		"hit":
			var flash := _keys(_time, [0,0, 0.1,0, 0.17,1, 0.42,0])
			_flash(Vector2(85,-144), 21 * flash, 7)
		"cast":
			var energy := _keys(_time, [0,0, 0.18,0, 0.43,0.66, 0.55,1, 0.84,0])
			var u := smoothstep(0.39, 0.83, _time)
			var center := Vector2(107 + u * 33, -84 - u * 49)
			_flash(center, 22 * energy, 5)
			for k in 4:
				var orbit := Vector2.from_angle(TAU * (k * 0.25 + _time))
				_flash(center + orbit * (26 + u * 16), 7 * energy)


func _flash(center: Vector2, radius: float, tips := 4) -> void:
	if radius < 1.0:
		return
	var star := Art.star(center, radius, tips, 0.42)
	effects.draw_colored_polygon(star, Art.GOLD)
	star.append(star[0])
	effects.draw_polyline(star, Art.INK, minf(radius * 0.32, 2.5), true)
	effects.draw_circle(center, radius * 0.23, Color.WHITE)


func _draw_joints() -> void:
	# 从真实骨骼读取调试坐标，避免调试图层与画面各有一份姿势。
	var points := PackedVector2Array([Vector2.ZERO])
	for index in rig.get_bone_count():
		var bone := rig.get_bone(index)
		var start := to_local(bone.get_parent().global_position)
		var joint := to_local(bone.global_position)
		_link(start, joint)
		points.append(joint)
		if bone.name in [&"LeftHand", &"RightHand", &"Crown"]:
			var tip := to_local(bone.to_global(Vector2.from_angle(bone.get_bone_angle()) * bone.get_length()))
			_link(joint, tip)
			points.append(tip)
	for point in points:
		joints.draw_circle(point, 5.0, Color("233452"))
		joints.draw_circle(point, 3.4, Color.WHITE)


func _link(start: Vector2, finish: Vector2) -> void:
	joints.draw_line(start, finish, Color("233452"), 5.0, true)
	joints.draw_line(start, finish, Color("4be3d4"), 2.6, true)
