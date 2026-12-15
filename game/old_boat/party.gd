extends "res://old_boat/ink.gd"

## 记录脚下路径的弧长。路窄时前后走，停步后只向能直达的空地让开。
const Actor = preload("res://actor/actor.gd")
const Friend = preload("res://actor/actor.tscn")
const Yard = preload("res://world/yard.gd")
const Paths = preload("res://old_boat/footpaths.gd")
const START := Vector2(1490,1062)
const SHORE_OFFSETS := [Vector2.ZERO,Vector2(-96,6),Vector2(-185,-12),Vector2(-142,89),Vector2(-49,96)]
const SIZE := 0.43
const CABIN_FACTOR := 1.65
const SPACE := [0,86,171,247,307]
var actors: Array[Actor] = []
var paths: Paths
var trail := PackedVector2Array()
var steps := PackedFloat32Array([0,0,0,0,0])
var still := 0.0
var walking := false
var elapsed := 0.0
var leader: Actor
var focus := true
var posing := false
var indoor := false
var aboard: bool:
	get: return paths.aboard
var light_at := Vector2.INF
var _factor := 1.0
var _parking := PackedVector2Array()
var _stored := PackedVector2Array()


func _init(nav: Paths) -> void:
	paths = nav


func _ready() -> void:
	for i in 5:
		var actor: Actor = Friend.instantiate()
		actor.set_hero(Actor.HEROES[i])
		actor.scale = Vector2.ONE*SIZE*Yard.RATIO[i]
		actor.position = START+SHORE_OFFSETS[i]
		add_child(actor)
		actors.append(actor)
	leader = actors[0]
	for i in 86:
		trail.append(START-Vector2(i*4,0))
	still = 0.45
	for actor in actors: _parking.append(actor.position)
	advance(Vector2.ZERO,0.01,false)


func board(on_deck: bool) -> void:
	paths.aboard = on_deck
	if on_deck:
		enter_room(false)
	else:
		indoor = false
		_factor = 1.0
		_arrive(START,SHORE_OFFSETS)


func enter_room(inside: bool) -> void:
	indoor = inside
	_factor = CABIN_FACTOR if inside else 1.0
	# 掀帘后伙伴在门两侧让开中间的路。窄甲板上沿着布墙站，领队靠前。
	# 只记真实走过的路，等领队走出各自的间距再依次跟上。
	var start := Paths.ROOM+Vector2(405,609) if inside else Paths.BOAT+Vector2(-55,71)
	var offsets := [Vector2.ZERO, Vector2(-60,-150), Vector2(-145,160),
		Vector2(112,-139), Vector2(74,157)] if inside else [
		Vector2.ZERO, Vector2(-86,-78), Vector2(86,-78), Vector2(-165,-73), Vector2(165,-76)]
	_arrive(start,offsets)


func _arrive(start: Vector2,offsets: Array) -> void:
	trail = PackedVector2Array([start])
	_parking.clear()
	for i in actors.size():
		var actor := actors[i]
		actor.position = start+offsets[i]
		_parking.append(actor.position)
		actor.scale = Vector2.ONE*SIZE*Yard.RATIO[i]*_factor
		actor.sample("idle",0,false,false,false)
	still = 0.45
	walking = false
	queue_redraw()


func _park() -> void:
	_parking.clear()
	var p := leader.position
	_parking.append(p)
	var center := p+Vector2(0,32)*_factor
	var spots := PackedVector2Array()
	for radius in [84,150,215]:
		for j in 12:
			spots.append(p+Vector2.from_angle(j*PI/6)*radius*_factor)
	# 窄桥上不能围坐，允许伙伴继续排成一行。
	if not indoor:
		for offset in [-246,246,-330,330]:
			spots.append(p+Vector2.RIGHT*offset)
		for x in [-246,246]:
			for y in [-84,-168]:
				spots.append(p+Vector2(x,y))
	for i in range(1,5):
		var ideal: Vector2 = p+_factor*[Vector2.ZERO,Vector2(-95,16),Vector2(95,11),Vector2(-54,84),Vector2(52,84)][i]
		var current := actors[i].position
		var best := current
		var best_cost := INF
		var candidates := PackedVector2Array([ideal,current])+spots
		# 石头或桌角挡住队伍时，挤在一起的伙伴也能就近让开。
		for occupied in _parking:
			if current.distance_to(occupied) < 74*_factor:
				for j in 8:
					candidates.append(current+Vector2.from_angle(j*PI/4)*84*_factor)
				break
		for q in candidates:
			if not paths.allows(q) or not paths.clear_line(current,q):
				continue
			var cost := ideal.distance_to(q)*0.55+current.distance_to(q)*0.31
			if not indoor and paths.behind_site(q): cost += 400
			# 伙伴的脚底比 Nobi 靠前时，给脸和左右手边的灯都留出空间。
			var front := (q-p)/_factor
			if front.y >= -1 and front.y < 95 and absf(front.x) < 76:
				cost += 1000
			var nearest := Geometry2D.get_closest_point_to_segment(center,current,q)
			if nearest.distance_to(center) < minf(current.distance_to(center)-1,71*_factor):
				cost += 470
			for occupied in _parking:
				var space := (q-occupied)*Vector2(1.0,0.91)
				cost += maxf(0,74*_factor-space.length())*14.0
				# 后排就近让开，不从先停下的伙伴身上穿过去抢前排。
				var near := Geometry2D.get_closest_point_to_segment(occupied,current,q)
				var clearance := minf(60*_factor,current.distance_to(occupied))
				cost += maxf(0,clearance-near.distance_to(occupied))*5.0
			if cost < best_cost:
				best = q
				best_cost = cost
		_parking.append(best)


func _behind(index: int) -> Vector2:
	var distance: float = SPACE[index]*_factor
	var previous := leader.position
	for p in trail:
		var length := previous.distance_to(p)
		if length >= distance:
			return previous.move_toward(p,distance)
		distance -= length
		previous = p
	return actors[index].position


func travel_speed(running: bool) -> float:
	return (322.0 if running else 189.0)*sqrt(_factor)


func _slide(from: Vector2,step: Vector2) -> Vector2:
	var point := paths.slide(from,step)
	# 撞岸时整帧的步幅可能放不下，下一帧步幅变短又会挤进去，反复触发走停。
	# 用同一套碰撞规则补走到最后一个像素，停下时不再受帧长波动影响。
	if point == from and step.length_squared() > 1.0:
		return paths.slide(from,step.normalized())
	return point


func advance(direction: Vector2,delta: float,running: bool) -> void:
	if posing:
		return
	elapsed += delta
	var before := leader.position
	var speed := travel_speed(running)
	var step := direction.normalized()*speed*delta
	leader.position = _slide(before,step)
	var moved := leader.position.distance_to(before)
	walking = moved > 0.001
	if walking:
		still = 0.0
		if leader.position.distance_to(trail[0]) > 3*_factor:
			trail.insert(0,leader.position)
			if trail.size() > 135:
				trail.resize(135)
	else:
		var old := still
		still += delta
		if old < 0.22 and still >= 0.22:
			_park()
	_animate(0,leader.position-before,running)
	for i in range(1,5):
		var friend := actors[i]
		var past := friend.position
		var destination := _parking[i] if still >= 0.22 else _behind(i)
		var chase_speed := 200.0*_factor if still >= 0.22 else speed*1.27
		if not paths.clear_line(past,destination):
			# 转过树根、桌边或跳板端点时跟着历史拐角，不抄水面近道。
			for point in trail:
				if past.distance_to(point) < 90 and paths.clear_line(past,point):
					destination = point
					break
		var target := past.move_toward(destination,delta*chase_speed)
		friend.position = _slide(past,target-past)
		_animate(i,friend.position-past,running and walking)
	queue_redraw()


func _animate(i: int,change: Vector2,running: bool) -> void:
	var actor := actors[i]
	if change.length() <= 0.05:
		var face := actor.facing if still < 0.45 or i == 0 else Vector2.DOWN
		actor.sample("idle",fposmod(elapsed*0.49+i*0.13,1),false,false,false,face)
		return
	# 在八个扇区交界处保留约 4° 的余量，跟队拐弯时不因坐标舍入反复换脸。
	# 斜向保留两个符号，移动速度仍按真实路程计算。
	var direction := change.sign()
	var axis := change.abs()
	if axis.y < axis.x * (0.50 if actor.facing.y == 0 else 0.34):
		direction.y = 0
	elif axis.x < axis.y * (0.50 if actor.facing.x == 0 else 0.34):
		direction.x = 0
	steps[i] = fposmod(steps[i]+change.length()/(Actor.Gait.length_per_cycle(actor.hero,running)*actor.scale.x),1.0)
	actor.sample("run" if running else "walk",steps[i],false,false,false,direction)


# 侧身用靠镜头的手，斜向用伸向行进方向的手。左右共用镜像骨架，绳结仍在爪心。
func hold_lamp() -> Vector2:
	var profile := leader.facing.x != 0 and not leader.diagonal
	var hand: Bone2D = leader.body.get_node("LeftHand" if profile else "RightHand")
	var paw := hand.get_node("Paw")
	paw.set_layer(7)
	var center := Vector2.ZERO if walking or leader.facing.x != 0 else Vector2(7,1)
	var bob := clampf((leader.body.position.y+45)*0.46,-10,1.5)
	var grip := Vector2(53 if profile else 68,-63+bob)
	if leader.diagonal:
		grip = Vector2(61,-63+bob+leader.facing.y*4)
	hand.rotation_degrees = -12
	hand.position = leader.body.transform.affine_inverse()*grip-center.rotated(hand.rotation)
	return to_local(paw.to_global(center))


func pose(rotation_index: int,expression: int) -> void:
	if not posing:
		_stored.clear()
		for actor in actors:
			_stored.append(actor.position)
	posing = true
	var locations := [Vector2(530,606),Vector2(707,663),Vector2(1010,641),Vector2(1174,628),Vector2(862,723)]
	var actions := [["cheer","heart","cheer","clap","wave"],["idle","idle","idle","idle","idle"],
		["heart","cheer","nod","cheer","find"]]
	for i in 5:
		var slot := (i+rotation_index)%3 if i < 3 else i
		actors[i].position = Paths.ROOM+locations[slot]
		actors[i].sample(actions[expression][i],0.57 if expression != 1 else 0.08,false,false,false)
	queue_redraw()


func resume() -> void:
	if not posing:
		return
	posing = false
	for i in 5:
		actors[i].position = _stored[i]
	queue_redraw()


func _draw() -> void:
	for actor in actors:
		if not actor.visible:
			continue
		var p := actor.position
		if light_at.is_finite():
			var away := (p-light_at)*Vector2(1,0.68)
			var fade := 1-smoothstep(42,260*_factor,away.length())
			for j in 5:
				var q := p+away.normalized()*actor.scale.x*(13+j*17)
				oval(q.x,q.y,(73-j*3)*actor.scale.x,(22+j)*actor.scale.x,Color(0.14,0.07,0.14,0.09*fade))
		oval(p.x+7,p.y,88*actor.scale.x,22*actor.scale.x,Color("4c302953"))
		oval(p.x+14,p.y+7,91*actor.scale.x,30*actor.scale.x,Color("593c311c"))
	if not posing and focus:
		draw_set_transform(leader.position,0,Vector2(1,0.29)*_factor)
		draw_arc(Vector2.ZERO,39,0,TAU,48,Color("ffefab"),3,true)
