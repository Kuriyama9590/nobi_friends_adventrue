extends Node2D

## 西湖里的小银鱼。只在湖面入镜时游动。
const Bank = preload("res://old_boat/riverbank.gd")
const Motion = preload("res://old_boat/river_motion.gd")
const Party = preload("res://old_boat/party.gd")
const LAKE := Bank.LAKE
const RADII := Bank.RADII
const BOUNDS := Rect2(LAKE-RADII,RADII*2)
const COUNT := 9
var _fish := PackedVector2Array()
var _speed := PackedVector2Array()
var _tail := PackedFloat32Array()
var _clock := 0.0
var _accum := 0.0
var _previous := Vector2.INF
var _wake := 1.4
var _view := Rect2()


func _ready() -> void:
	for i in COUNT:
		_fish.append(LAKE+Vector2(-360,-65)+Vector2.from_angle(i*2.4)*(39+10*i))
		_speed.append(Vector2(17+i,38))
		_tail.append(i*1.7)


func advance(delta: float,party: Party,motion: Motion,area: Rect2) -> void:
	visible = not party.indoor and area.intersects(BOUNDS)
	if not visible:
		_previous = Vector2.INF
		return
	_accum += delta
	if _accum < 1.0/30: return
	var dt := minf(_accum,0.08)
	_accum = 0
	_clock += dt
	_wake -= dt
	_view = area.grow(32)
	var foot := party.leader.position
	var shore := ((foot-LAKE)/RADII).normalized()*RADII
	var distance := foot.distance_to(LAKE+shore)
	var watching := smoothstep(0.75,2.1,party.still)*(1.0-smoothstep(130,235,distance))
	var passing := party.walking and _previous.is_finite() and foot.distance_to(_previous) > 225*dt
	_previous = foot
	# 平时沿湖绕游。岸上安静下来，鱼群才靠近浅水，给彼此留出转身的位置。
	var angle := PI+0.2-0.17*_clock+0.12*sin(_clock*0.87)
	var center := Vector2.from_angle(angle)*RADII*(0.61+0.14*sin(_clock*0.53))
	center = LAKE+center.lerp(shore*0.78,watching)
	for i in COUNT:
		var p := _fish[i]
		var drift := i*2.4+_clock*0.43+0.36*sin(_clock*0.73+i*3.2)
		var spread := Vector2.from_angle(drift)*(43+9*i+19*sin(_clock*0.81+i))
		var course := (center+spread*(1.0-0.32*watching)-p)*(0.95+watching*0.52)
		var away := _alarm(p,foot,passing,motion)
		var flee := away != Vector2.ZERO
		if flee: course = away.rotated(0.32*sin(i*4.2))*275
		course = course.limit_length(275 if flee else 128+64*watching)
		for j in COUNT:
			if i == j: continue
			var gap := p-_fish[j]
			if gap.length_squared() < 42*42:
				course += gap.normalized()*(42-gap.length())*5.4
		var v := _speed[i].lerp(course.limit_length(275),1-exp(-dt*(8.0 if flee else 2.9)))
		# 鱼尾也留在水中。贴岸时卸去朝外的速度，沿着椭圆切线转弯。
		var q := (p+v*dt-LAKE)/RADII
		if q.length_squared() > 0.89*0.89:
			q = q.normalized()*0.89
			var normal := (q/RADII).normalized()
			v -= normal*maxf(0.0,v.dot(normal))
		_fish[i] = LAKE+q*RADII
		_speed[i] = v
		_tail[i] += dt*(6.8+v.length()*0.07)
		if _wake <= 0 and area.has_point(p) and motion._waves.size() < Motion.MAX_WAVES-2:
			motion.ripple(p,0.36 if flee else 0.19)
			_wake = 2.4+0.7*sin(_clock)
	queue_redraw()


func _alarm(p: Vector2,foot: Vector2,passing: bool,motion: Motion) -> Vector2:
	# 鱼尾、落叶和轻脚步产生的弱水波不惊动鱼群。
	for i in range(motion._waves.size()-1,-1,-1):
		var wave := motion._waves[i]
		if wave.z > 0.4: break
		if wave.w < 1.0: continue
		var gap := p-Vector2(wave.x,wave.y)
		if gap.length_squared() < 245*245:
			return gap.normalized() if gap.length_squared() > 1 else p.direction_to(LAKE)
	if passing and p.distance_squared_to(foot) < 205*205: return foot.direction_to(p)
	return Vector2.ZERO


func _draw() -> void:
	for i in COUNT:
		if not _view.has_point(_fish[i]): continue
		var scale_factor := 0.78+0.11*(i%4)
		var turn := _speed[i].angle()
		var beat := sin(_tail[i])
		var light := 0.51+0.29*sin(_clock*1.85+i*1.6+turn)
		var offset := Vector2(-10,beat*1.6)
		var fin := Vector2(-17,beat*4.2)
		var silver := Color(0.77,0.97,0.93,light)
		var dark := Color("133f589b")
		draw_set_transform(_fish[i]+Vector2(3,6),turn,Vector2.ONE*scale_factor)
		draw_colored_polygon([fin,offset+Vector2(2,-1),Vector2(1,-4),Vector2(8,-2),
			Vector2(10,0),Vector2(6,3),Vector2(-1,4),offset+Vector2(1,1)],Color("0c304c59"))
		draw_set_transform(_fish[i],turn,Vector2.ONE*scale_factor)
		draw_colored_polygon([offset+Vector2(2,-1),fin+Vector2(-1,-5),fin+Vector2(2,0),
			fin+Vector2(-1,5),offset+Vector2(2,1)],silver)
		draw_colored_polygon([offset,Vector2(-3,-4),Vector2(4,-4),Vector2(10,-1),
			Vector2(11,1),Vector2(6,4),Vector2(-1,4)],dark)
		draw_colored_polygon([offset,Vector2(-2,-3),Vector2(5,-3),Vector2(10,0),
			Vector2(6,2),Vector2(0,2)],silver)
		draw_line(Vector2(-3,-1),Vector2(5,-2),Color(1,1,0.89,light),1.5,true)
		draw_circle(Vector2(7,0),1.1,Color("174655"),true,-1,true)
	draw_set_transform(Vector2.ZERO)
