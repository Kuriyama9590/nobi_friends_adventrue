extends RefCounted

## 到岗、站摊和等候的居民先占住自己的位置。只有路上走动的居民会侧身让路。
const Plan=preload("res://mill_3d/town/plan.gd")
const Party=preload("res://old_boat/party.gd")
const METRIC:=Plan.FOOT_SCALE
const GATHER_RADIUS:=3.5*Plan.M
# 窄路上停稳后允许保留小半步间距，免得反复撞向同一个站位。
const STEP_MARGIN:=8.0
var offsets: Dictionary={}
var _used:=PackedVector2Array()
var _width:=PackedFloat32Array()
var _nav: Plan
var _remaining:=PackedFloat32Array([0,0,0,0,0])
var _retry_at:=0.0


func _free(at: Vector2,r: float) -> bool:
	for j in _used.size():
		if ((at-_used[j])*METRIC).length_squared()<pow(r+_width[j],2): return false
	return true


func _reserve(item: Node2D,p: Vector2,r: float) -> void:
	item.position=p
	_used.append(p)
	_width.append(r)


func _settle(center: Vector2,r: float,last: Vector2) -> Vector2:
	# 先沿碰撞法线推开；靠墙时保留上次让行的方向，沿墙滑向最近的可站位置。
	var desired:=center
	for round_index in 3:
		for j in _used.size():
			var v:=(desired-_used[j])*METRIC
			if v.length_squared()>=pow(r+_width[j],2): continue
			var away:=v.normalized() if v.length_squared()>1 else (last-_used[j]).normalized()
			if away.length_squared()<0.1: away=Vector2.RIGHT
			desired=_used[j]+away*(r+_width[j]+.3)/METRIC
		if _free(desired,r) and _nav.allows(desired) and _nav.clear_line(center,desired):
			return desired
	if _free(last,r) and _nav.allows(last): return last
	var bias:=(last-center).angle()
	for radius in [18,36,54,72,96,128,162,203]:
		var best:=Vector2.INF
		var cost:=INF
		for i in 16:
			var q: Vector2=center+Vector2.from_angle(i*PI/8+bias)*radius
			if not _free(q,r) or not _nav.allows(q) or not _nav.clear_line(center,q): continue
			var d:=q.distance_squared_to(last)
			if d<cost:
				cost=d
				best=q
		if best.is_finite(): return best
	return center


func _clear_step(p: Vector2,q: Vector2,r: float) -> bool:
	for k in _used.size():
		var spot:=_used[k]
		var start:=(p-spot)*METRIC
		var end:=(q-spot)*METRIC
		var clearance:=Plan.PASSAGE if k<_nav.standing.size() else r+_width[k]
		var near:=Geometry2D.get_closest_point_to_segment(Vector2.ZERO,start,end)
		if near.length()<minf(clearance,start.length())-.01: return false
	return _nav.clear_line(p,q)


func _gather(leader: Vector2,p: Vector2,r: float) -> Vector2:
	# 老队形在窄门前排成一列时，给后排留出向两边错开的落脚点。
	# 只换目标，伙伴仍由 Party 按步速走过去，居民和房屋都不让位。
	var best:=p
	var cost:=INF
	var spaces:=PackedVector2Array()
	for radius in [72,96,120,144,156,GATHER_RADIUS,GATHER_RADIUS+6]:
		var n:=96 if radius>=GATHER_RADIUS else 32
		for j in n:
			var q: Vector2=leader+Vector2.from_angle(j*TAU/n)*radius
			var score: float=p.distance_to(q)+radius*.5
			if score>=cost or not _free(q,r+.2) or not _nav.allows(q): continue
			if _nav.behind_site(q): continue
			if _clear_step(p,q,r):
				cost=score
				best=q
			else: spaces.append(q)
	if best!=p or spaces.is_empty(): return best
	# 同伴挡在面前时，先向旁边让一步，再从空的一侧靠拢。
	for step in [32,64,96,120]:
		for j in 16:
			var side: Vector2=p+Vector2.from_angle(j*TAU/16)*step
			if not _free(side,r) or _nav.behind_site(side) or not _clear_step(p,side,r): continue
			for q in spaces:
				var score: float=step+side.distance_to(q)+leader.distance_to(q)*.5
				if score<cost and _clear_step(side,q,r):
					cost=score
					best=side
	return best


func _check_spot(party: Party,i: int,p: Vector2,r: float) -> void:
	# 碰到同伴后可能在原地左右晃。用到目标的剩余距离判断是否真在靠近。
	var origin:=party.leader.position
	var goal:=party._parking[i]
	var stuck:=_retry_at>0 and p.distance_to(goal)>_remaining[i]-STEP_MARGIN
	if stuck or (goal.distance_to(origin)>GATHER_RADIUS+1 and (_retry_at==0 or p.distance_to(goal)<1)):
		party._parking[i]=p if p.distance_to(origin)<=GATHER_RADIUS+STEP_MARGIN else _gather(origin,p,r)
	_remaining[i]=p.distance_to(party._parking[i])


func arrange(plan: Plan,party: Party,people: Dictionary,delta: float) -> void:
	_nav=plan
	_used.clear()
	_width.clear()
	plan.standing.clear()
	for key in offsets.keys():
		if not people.has(key) or not people[key].get("walking",false): offsets.erase(key)
	for person in people.values():
		if person.get("walking",false): continue
		plan.standing.append(person.point)
		_reserve(person.actor,person.point,30)
	if party.still<.22: _retry_at=0.0
	var check:=party.still>=.22 and party.still>=_retry_at
	for i in 5:
		var a:=party.actors[i]
		var p:=a.position
		var radius:=30.0*Party.Yard.RATIO[i]
		if not _free(p,radius):
			p=_settle(p,radius,p)
			if i==0:
				party.trail[0]=p
			elif party.still>=.22 and p.distance_to(party.leader.position)<=GATHER_RADIUS:
				# 给同伴半秒让位，狭窄木廊上已经靠拢便不再来回挤。
				if party.still>.55 or p.distance_to(party._parking[i])<35:
					party._parking[i]=p
		if check and i>0: _check_spot(party,i,p,radius)
		_reserve(a,p,radius)
	if check: _retry_at=party.still+.32
	for key in people:
		var person: Dictionary=people[key]
		if not person.get("walking",false): continue
		var base: Vector2=person.point
		var previous: Vector2=offsets.get(key,Vector2.ZERO)
		var r:=30.0
		var move:=previous.move_toward(Vector2.ZERO,delta*108)
		var p:=base+move
		if not _free(p,r) or (move!=Vector2.ZERO and not plan.clear_line(base,p)):
			p=_settle(p,r,base+previous)
			if not plan.clear_line(base,p): p=_settle(base,r,base)
		offsets[key]=p-base
		person.point=p
		_reserve(person.actor,p,r)
	var bodies: Array=[]
	bodies.append_array(party.actors)
	for person in people.values(): bodies.append(person.actor)
	bodies.sort_custom(func(a,b): return a.position.y<b.position.y)
	for i in bodies.size():
		bodies[i].z_as_relative=false
		bodies[i].z_index=124+32*i
