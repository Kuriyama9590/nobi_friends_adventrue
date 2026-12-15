extends SceneTree

## 八向行走与跑步。检查支撑脚、摆臂、手脚接点、风巾和方向切换。
const Party = preload("res://old_boat/party.gd")
const Outfit = preload("res://old_boat/trail_outfit.gd")
var party := Party.new(Party.Paths.new())
var outfit := Outfit.new()
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool,message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _run() -> void:
	root.add_child(party)
	outfit.attach(party)
	outfit.toggle()
	_check(Party.Actor.DIRECTIONS == [Vector2.DOWN,Vector2.LEFT,Vector2.UP,Vector2.RIGHT],"训练场保留四向次序")
	for run in [false,true]:
		for heading in Party.Actor.DIAGONALS+Party.Actor.DIRECTIONS:
			_straight(heading,run)
		for actor in party.actors:
			for heading in Party.Actor.DIAGONALS:
				_stride(actor,heading,run)
	for actor in party.actors:
		_attached(actor)
	_corner()
	_bank()
	_controls()
	party.free()
	print("Old boat stride: ",checks," checks, ",failed," failed")
	quit(1 if failed else 0)


func _advance(heading: Vector2,frame: int,running := true) -> Vector2:
	var dt := (1.0+0.12*sin(0.51*frame))/60.0
	party.advance(heading,dt,running)
	var grip := party.hold_lamp()
	outfit.advance(dt)
	return grip


func _check_grip(at: Vector2) -> void:
	var actor := party.leader
	var profile := actor.facing.x != 0 and actor.facing.y == 0
	var paw := actor.body.get_node("LeftHand/Paw" if profile else "RightHand/Paw") as Party.Actor.Art
	var path := _outline(paw)
	var bounds := Rect2(path[0],Vector2.ZERO)
	for point in path: bounds = bounds.expand(point)
	_check(paw.z_index == 7 and bounds.get_center().distance_to(party.to_global(at)) < 0.1,"提灯挂点在爪心")


func _straight(heading: Vector2,running: bool) -> void:
	party._arrive(Vector2(4110,1450),Party.SHORE_OFFSETS)
	var action := "run" if running else "walk"
	for frame in 240:
		var grip := _advance(heading,frame,running)
		# 先让最后一位跟上，再观察持续按键期间五人能否保持朝向。
		if frame < 150: continue
		_check_grip(grip)
		for i in 5:
			var actor := party.actors[i]
			var cloth := outfit._scarves[i]
			var ok := actor._clip == action and actor.facing == heading
			ok = ok and cloth.visible and cloth._facing == actor.facing and cloth._tail.global_transform.x.x > 0
			_check(ok,"%s 朝 %s %s 时有误转向、停步或风巾反向"%[actor.hero,heading,action])
			if not ok: return
	_check_grip(_advance(Vector2.ZERO,0))
	_check(party.leader.facing == heading and party.leader._clip == "idle","松开方向键保留朝向 %s"%heading)


func _stride(actor: Party.Actor,heading: Vector2,running: bool) -> void:
	var cycle := Party.Actor.Gait.length_per_cycle(actor.hero,running)
	var action := "run" if running else "walk"
	var toe: Bone2D = actor.body.get_node("LeftFoot")
	var wrist: Bone2D = actor.body.get_node("LeftHand")
	var start := Vector2.ZERO
	var hand := Vector2.ZERO
	actor.sample("idle",0.2,false,false,false,heading)
	_check(actor.facing == heading and actor.rig.transform.x.x == heading.x,"斜向站立与镜像")
	_check((wrist.get_node("Paw").z_index == 7) == (heading.y > 0),"斜前和斜后近手互换")
	for frame in (5 if running else 9):
		var t := frame/(12.0 if running else 16.0)
		actor.sample(action,t,false,false,false,heading)
		# 支撑脚在横向和压缩后的纵深轴上都必须抵消前进量。
		var foot := actor.body.transform*toe.position
		if frame == 0:
			start = foot
			hand = wrist.position
		var planted := foot+Vector2(1,heading.y*0.21)*t*cycle*sqrt(0.5)
		_check(actor.facing == heading and planted.distance_to(start) < 0.01,"%s 斜向支撑脚滑动"%actor.hero)
	var swing := wrist.position-hand
	_check(swing.x > 10 and swing.y*heading.y > 3,"%s 斜向摆臂应与同侧脚反向"%actor.hero)


func _corner() -> void:
	party._arrive(Vector2(3550,1450),Party.SHORE_OFFSETS)
	party.paths.block(Rect2(3800,1390,160,240))
	var turns := [[],[],[],[],[]]
	var expected := [Vector2.RIGHT,Vector2(1,1),Vector2.DOWN,Vector2(1,1),Vector2.RIGHT,Vector2(1,-1),Vector2.RIGHT]
	for frame in 350:
		var heading := Vector2.RIGHT
		if frame >= 42 and frame < 100: heading = Vector2(1,1)
		if frame >= 135 and frame < 240: heading = Vector2(1,-1)
		_advance(heading,frame)
		for i in 5:
			var actor := party.actors[i]
			# 后排先斜着归队，从第一次向右走起每个人都经过同一组拐角。
			if turns[i].is_empty() and actor.facing != Vector2.RIGHT: continue
			if turns[i].is_empty() or actor.facing != turns[i][-1]: turns[i].append(actor.facing)
			if frame > 60: _check(actor._clip == "run","绕过直角时突然停下")
	for i in 5:
		_check(turns[i] == expected,"%s 沿墙转弯时意外转身 %s"%[party.actors[i].hero,turns[i]])


func _outline(part: Party.Actor.Art) -> PackedVector2Array:
	return part.global_transform*part._silhouette()


func _attached(actor: Party.Actor) -> void:
	# 逐帧检查手脚的填色轮廓，不能只靠贴纸描边遮住关节缝隙。
	for action in ["idle","walk","run"]:
		var n: int = actor.clips()[action].frames
		for heading in Party.Actor.DIAGONALS:
			for j in n:
				actor.sample(action,float(j)/n,false,false,false,heading)
				var head := _outline(actor.head.get_node("Fruit"))
				var belly := _outline(actor.body.get_node("Belly"))
				for bone in ["LeftHand/Paw","RightHand/Paw","LeftFoot/Shoe","RightFoot/Shoe"]:
					var limb := _outline(actor.body.get_node(bone))
					var ok := not Geometry2D.intersect_polygons(limb,head).is_empty()
					if not ok and not belly.is_empty():
						ok = not Geometry2D.intersect_polygons(limb,belly).is_empty()
					_check(ok,"%s %s %s 第 %d 帧的 %s 悬空"%[actor.hero,heading,action,j,bone])


func _bank() -> void:
	# 这些起点在 30、60、144 帧附近分别会遇到「这一步迈不出，下一步能迈出」。
	for dt in [0.0333,0.01667,0.0069]:
		for x in [1600.25,1600.5,1600.75,1613.75]:
			party._arrive(Vector2(x,1062),Party.SHORE_OFFSETS)
			var switches := 0
			for frame in 50:
				var clip := party.leader._clip
				party.advance(Vector2.RIGHT,dt*(1+0.13*sin(0.91*frame)),true)
				if clip != party.leader._clip: switches += 1
			_check(switches == 2 and not party.walking and party.leader._clip == "idle",
				"从 %s 向岸边跑时动作切换 %s 次，帧长 %s"%[x,switches,dt])
			var end := party.leader.position
			_check(party.paths.allows(end) and not party.paths.allows(end+Vector2.RIGHT),"贴岸停在陆地边缘")


func _controls() -> void:
	party._arrive(Vector2(4200,1250),Party.SHORE_OFFSETS)
	for heading in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		_advance(heading,0)
		_check(party.leader.facing == heading,"直角转向和掉头应立即生效")
	var end := party.leader.position
	_advance(Vector2.ZERO,1)
	_check(not party.walking and party.leader._clip == "idle" and party.leader.position == end,"松键立即停步")
	for heading in [Vector2.RIGHT,Vector2(1,1)]:
		_advance(heading,0)
		for i in 30:
			_advance(Vector2(1,0.414+0.03*sin(i)),i)
			_check(party.leader.facing == heading,"正向与斜向分界附近不重复转身")
