extends "res://mill_3d/friends.gd"

# 记录领队走过的折线。空地上按横排散开，在窄巷保留单列落脚位。
var path := PackedVector2Array()
var soles := PackedVector3Array()
var _rest := 0.
var _last := Vector2.ZERO
var _arrival_angle:=0.
# 桥面容不下完整横排时收拢成浅弧，避免五人沿镜头轴叠成一人。
const ARC := [Vector2.ZERO,Vector2(-1.02,.58),Vector2(1.02,.58),Vector2(-1.92,-.41),Vector2(1.91,-.41)]
const FANS := [Vector2.ZERO,Vector2(-1.41,.24),Vector2(1.41,.24),Vector2(-2.61,.75),Vector2(2.55,.75)]

func place(town,at: Vector2,arrival_yaw:=0.) -> void:
	_arrival_angle=arrival_yaw
	path.clear()
	soles.resize(5)
	var behind:=Vector2.DOWN
	for dir in [Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT]:
		var free:=true
		for index in 47:
			if not town.walkable(at+dir*(index*.1)):
				free=false
				break
		if free:
			behind=dir
			break
	for j in range(52,-1,-1):
		path.append(at+behind*(j*.088))
	for i in 5:
		_points[i]=at
		_headings[i]=Vector2.DOWN
		_steps[i]=0.
	_rest=1.
	_last=at
	sync(town,at,0.,false,arrival_yaw,.7,Vector3.ONE)

func _space(town,p:Vector2,offset:Vector2) -> bool:
	for j in range(1,7):
		if not town.walkable(p+offset*j/6.):return false
	return true

# 急转时直追队形会在墙角反复撞墙。回到可达的旧脚印，再沿领队来路转弯。
func _turn(town,from:Vector2,next:Vector2,index:int) -> Vector2:
	if from.distance_to(next)>.08 and town.move_step(from,next-from).distance_to(next)<.005:
		return next
	var best:=from
	var gap:=INF
	for n in range(path.size()-1,-1,-1):
		var p:=path[n]
		var d:=from.distance_to(p)
		if d<.075 or d>8.:continue
		if town.move_step(from,p-from).distance_to(p)>.005:continue
		if n<=index+1:return p
		if n-index<gap:
			gap=n-index
			best=p
	return best

func sync(town,at: Vector2,dt: float,running: bool,yaw: float,pitch: float,light: Vector3) -> void:
	_elapsed+=dt
	_rest=_rest+dt if at.distance_squared_to(_last)<.000001 else 0.
	if _rest==0.:_arrival_angle=0.
	_last=at
	if path[-1].distance_to(at)>.055:
		path.append(at)
		if path.size()>135:path.remove_at(0)
	face_view(yaw,pitch,light)
	var j:=path.size()-1
	var next:=at
	var formation:Array=[]
	if _rest>.25:
		for pattern:Array in [FANS,ARC]:
			var clear:=true
			for offset:Vector2 in pattern:
				if not _space(town,at,offset.rotated(-_arrival_angle)):
					clear=false
					break
			if clear:
				formation=pattern
				break
	var fan:=not formation.is_empty()
	for i in 5:
		if i>0:
			var left:=1.12 if i<3 else .95
			while left>.0001 and j>=0:
				var part:=next.distance_to(path[j])
				if part<=left:
					next=path[j]
					left-=part
					j-=1
				else:
					next=next.move_toward(path[j],left)
					left=0.
		var goal:=next
		if fan:
			goal=at+formation[i].rotated(-_arrival_angle)
		elif i>0:
			var flank:=Vector2(-.53 if i%2 else .53,0)
			if _space(town,next,flank):goal+=flank
		if not town.walkable(goal):goal=_points[i]
		var step:=goal-_points[i]
		if dt>0. and i>0:
			var stride:=(9.1 if running else 6.1)*dt
			if step.length()>.14 and town.move_step(_points[i],step).distance_to(goal)>.005:
				# 横排目标被拐角挡住时，沿脚印追向领队，避免在自己的旧落脚点原地打转。
				goal=_turn(town,_points[i],at,path.size()-1) if fan else _turn(town,_points[i],next,j)
				step=goal-_points[i]
			goal=town.move_step(_points[i],step.limit_length(stride))
		var motion:=goal-_points[i] if dt>0. else Vector2.ZERO
		if motion.length()>.0005:_headings[i]=motion.normalized()
		elif fan:_headings[i]=Vector2.DOWN
		_animate(i,motion.rotated(yaw),running,yaw)
		_points[i]=goal
		soles[i]=town.xyz(goal,.035)
		_feet[i].position=soles[i]
		_coats[i].set_shader_parameter("head",_actors[i].head.global_position)
		_coats[i].set_shader_parameter("belly",_actors[i].body.global_position)
	leader=soles[0]
