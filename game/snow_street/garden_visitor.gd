extends RefCounted
## 北街最东端独行的羊街坊。沿河阶和东门来回，拱下留给合影。
const Walk=preload("res://snow_street/neighbor_walk.gd")
const River=preload("res://snow_street/river_park.gd")
const INDEX:=9
const START:=400. # 06:40 从北街出发
const HOME:=1360. # 22:40 沿河回北街
const EAST:=Vector2(54.2,-26.75)
const STAIR:=Vector2(51.,-41.)
const TREE:=Vector2(49.12,-31.57)
const BENCH:=Vector2(47.96,-29.04)
const POND:=Vector2(44.3,-27.98)

var p:=Vector2.INF
var yaw:=0.
var phase:=0.
var pace:=0.
var glance:=0.
var last_clock:=-INF
var last_minute:=-INF
var elapsed:=0.

# 沿已有坡道和河岸的中心走，脚底高度按同一条河岸剖面计算。
func _river(t:float,origin:Vector2)->Vector2:
	if t<10.:return origin.lerp(STAIR,smoothstep(0.,10.,t))
	if t<28.:return STAIR.lerp(Vector2(River.path_x(-41.),-41.),(t-10.)/18.)
	if t<42.:
		var z:=lerpf(-41.,River.GARDEN_Z,(t-28.)/14.)
		return Vector2(River.path_x(z),z)
	return Vector2(River.path_x(River.GARDEN_Z),River.GARDEN_Z).lerp(EAST,(t-42.)/18.)

# 直行段等速，停步前后缓收。转弯在花坛和树之间完成，不切过树根。
func _leg(a:Vector2,b:Vector2,t:float,duration:float)->Vector2:
	var edge:=minf(.42,duration*.24)
	var d:=clampf(t,0.,duration)
	if d<edge:d=.5*d*d/edge
	elif d>duration-edge:d=duration-edge-.5*(duration-d)*(duration-d)/edge
	else:d-=.5*edge
	return a.lerp(b,d/(duration-edge))

func _visit(t:float,late:bool)->Vector2:
	var gate:=Vector2(47.96,-26.75)
	var bend:=Vector2(47.96,-31.54)
	var leave:=36. if late else 32.
	if t<6.:return _leg(EAST,gate,t,6.)
	if t<11.:return _leg(gate,bend,t-6.,5.)
	if t<13.:return _leg(bend,TREE,t-11.,2.)
	if t<22.:return TREE
	if t<24.:return _leg(TREE,bend,t-22.,2.)
	if t<27.:return _leg(bend,BENCH,t-24.,3.)
	if t<leave:return BENCH
	if t<leave+3.:return _leg(BENCH,gate,t-leave,3.)
	if t<leave+10.:return _leg(gate,EAST,t-leave-3.,7.)
	# 在坡道上走到能看见河湾的地方，驻足片刻再回望雪灯。
	var bank:=Vector2(59.1,-26.75)
	if t<leave+15.:return _leg(EAST,bank,t-leave-10.,5.)
	return _leg(bank,EAST,t-55.,5.)

func update(game,guest:Node3D,origin:Vector2,previous:Vector2,traffic)->bool:
	var sim=game.sim
	var minute:float=sim.minutes
	if minute<START or minute>=HOME+60. or not guest.has_meta(&"winter_kind"):
		last_clock=-INF
		return false
	var dt:float=game.clock-last_clock
	var reset:=dt<0. or dt>.5 or absf(minute-last_minute)>.5
	last_clock=game.clock
	last_minute=minute
	# 剧情阅读时日历可能停住，仍跟随街坊共用的生活时钟。暂停不迈步。
	if reset:elapsed=minute-START
	else:elapsed+=dt
	var t:=fposmod(elapsed,60.)
	var route:Vector2
	var gaze:=Vector2.ZERO
	if minute<START+60. or minute>=HOME:
		route=_river(minf(minute-START,HOME+60.-minute),origin)
	else:
		route=_visit(t,minute>=1080.)
		if route==TREE:gaze=Vector2(50.15,-30.3)-route
		elif route==BENCH:gaze=POND-route
		elif route.x>59.:gaze=Vector2(1.,-.4)
	if not sim.nav.allows(0,route):return false
	p=route
	if not traffic._safe(p,sim.people):
		# 先让到同侧雪地，再沿路退让。只移街坊，不给玩家增加碰撞。
		var best:=INF
		for dir in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			for dist:float in [.52,1.05,1.55]:
				var q:Vector2=route+dir*dist
				if not traffic._safe(q,sim.people) or not sim.nav.clear(0,route,q):continue
				var cost:float=dist+.55*q.distance_to(previous)
				if cost<best:
					p=q
					best=cost
				break
	var moving:=not reset and previous!=Vector2.ZERO
	if moving:
		var next:=previous.move_toward(p,dt*2.35)
		if traffic._safe(next,sim.people) and sim.nav.clear(0,previous,next):p=next
	var change:=p-previous
	if reset:
		yaw=atan2(gaze.x,gaze.y) if gaze!=Vector2.ZERO else -PI*.5
		pace=0.
	elif dt>0.:
		var speed:=change.length()/dt
		var facing:=change if speed>.08 else gaze
		if facing!=Vector2.ZERO:yaw=rotate_toward(yaw,atan2(facing.x,facing.y),dt*4.1)
		phase+=change.length()*8.51
		pace=move_toward(pace,minf(1.,speed),dt*5.)
		glance=move_toward(glance,.32*sin(elapsed*.83) if gaze!=Vector2.ZERO else 0.,dt*.65)
	guest.position=Vector3(p.x,.019+River.height_at(p),p.y)
	guest.rotation.y=yaw
	guest.visible=game.north.active=="" or guest.position.distance_to(game.camera.position)>6.
	Walk.apply(guest,phase,pace,game.clock,0. if game.quiet_neighbors else glance,game.quiet_neighbors)
	return true
