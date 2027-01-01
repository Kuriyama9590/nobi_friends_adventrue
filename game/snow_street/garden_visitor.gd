extends RefCounted
## 北街最东端独行的羊街坊。沿河阶和东门错峰来往；近园只走右侧通道，
## 在树与长椅边短停，远河堤只偶尔经过，不跨进合影区域。
const Walk=preload("res://snow_street/neighbor_walk.gd")
const River=preload("res://snow_street/river_park.gd")
const INDEX:=9
const START:=400. # 06:40 从北街出发
const ARRIVE:=START+60. # 07:40 到花园东口
const HOME:=1360. # 22:40 沿河回北街
const PERIOD:=100.
const EAST:=Vector2(54.2,-26.75)
const STAIR:=Vector2(51.,-41.)
const TREE:=Vector2(49.12,-31.57)
const BENCH:=Vector2(47.96,-29.04)
const POND:=Vector2(44.3,-27.98)
const BANK:=Vector2(59.1,-26.75)
const PROMENADE:=Vector2(66.5,-26.75)
const RIVER_END:=Vector2(70.5,-26.75)
const GATE:=Vector2(47.96,-26.75)
const BEND:=Vector2(47.96,-31.54)
const RIVER_LOOK:=Vector2(1.,-.35)

var p:=Vector2.INF
var yaw:=0.
var phase:=0.
var pace:=0.
var glance:=0.
var last_clock:=-INF
var last_minute:=-INF
var elapsed:=0.
var state:=""

# 沿已有坡道和河岸的中心走，脚底高度按同一条河岸剖面计算。
func _river(t:float,origin:Vector2)->Vector2:
	t=clampf(t,0.,60.)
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

func _hold(point:Vector2,gaze:=Vector2.ZERO,tag:="hold",stride:=0.)->Dictionary:
	return {"p":point,"gaze":gaze,"dir":Vector2.ZERO,"state":tag,"stride":stride}

func _step_plan(a:Vector2,b:Vector2,t:float,duration:float,tag:String,base:float)->Dictionary:
	var q:=_leg(a,b,t,duration)
	return {"p":q,"gaze":Vector2.ZERO,"dir":(b-a).normalized(),"state":tag,
		"stride":base+q.distance_to(a)}

# 两种时段节拍都从东口出发并回到东口，边界处不重定位。近园段比远河段多，
# 每三个循环有一轮完全留在河侧，形成可恢复的近/远人气差。
func _visit_plan(t:float,far:bool)->Dictionary:
	var x:=fposmod(t,PERIOD)
	var eg:=EAST.distance_to(GATE)
	var gb:=GATE.distance_to(BEND)
	var bt:=BEND.distance_to(TREE)
	var bb:=BEND.distance_to(BENCH)
	var bg:=BENCH.distance_to(GATE)
	var ge:=GATE.distance_to(EAST)
	var eb:=EAST.distance_to(BANK)
	var ep:=EAST.distance_to(PROMENADE)
	var er:=EAST.distance_to(RIVER_END)
	var tree_gaze:Vector2=Vector2(50.15,-30.3)-TREE
	var bench_gaze:Vector2=POND-BENCH
	if far:
		var f0:=0.
		var f1:=f0+eb
		var f2:=f1+eb
		var f3:=f2+ep
		var f4:=f3+ep
		var f5:=f4+er
		if x<6.:return _hold(EAST,RIVER_LOOK,"east_wait",f0)
		if x<15.:return _step_plan(EAST,BANK,x-6.,9.,"to_bank",f0)
		if x<18.:return _hold(BANK,RIVER_LOOK,"bank_pause",f1)
		if x<27.:return _step_plan(BANK,EAST,x-18.,9.,"bank_return",f1)
		if x<34.:return _hold(EAST,Vector2.ZERO,"east_wait",f2)
		if x<46.:return _step_plan(EAST,PROMENADE,x-34.,12.,"to_promenade",f2)
		if x<50.:return _hold(PROMENADE,RIVER_LOOK,"promenade_pause",f3)
		if x<62.:return _step_plan(PROMENADE,EAST,x-50.,12.,"promenade_return",f3)
		if x<68.:return _hold(EAST,Vector2(-1.,0.),"east_wait",f4)
		if x<84.:return _step_plan(EAST,RIVER_END,x-68.,16.,"to_river_end",f4)
		if x<88.:return _hold(RIVER_END,RIVER_LOOK,"river_pause",f5)
		return _step_plan(RIVER_END,EAST,x-88.,12.,"river_return",f5)
	var n0:=0.
	var n1:=n0+eg
	var n2:=n1+gb
	var n3:=n2+bt
	var n4:=n3+bt
	var n5:=n4+bb
	var n6:=n5+bg
	var n7:=n6+ge
	var n8:=n7+eb
	var n9:=n8+eb
	var n10:=n9+ep
	var n11:=n10+ep
	if x<6.:return _hold(EAST,RIVER_LOOK,"east_wait",n0)
	if x<12.:return _step_plan(EAST,GATE,x-6.,6.,"to_gate",n0)
	if x<17.:return _step_plan(GATE,BEND,x-12.,5.,"to_bend",n1)
	if x<19.:return _step_plan(BEND,TREE,x-17.,2.,"to_tree",n2)
	if x<28.:return _hold(TREE,tree_gaze,"tree_pause",n3)
	if x<30.:return _step_plan(TREE,BEND,x-28.,2.,"from_tree",n3)
	if x<33.:return _step_plan(BEND,BENCH,x-30.,3.,"to_bench",n4)
	if x<42.:return _hold(BENCH,bench_gaze,"bench_pause",n5)
	if x<45.:return _step_plan(BENCH,GATE,x-42.,3.,"from_bench",n5)
	if x<52.:return _step_plan(GATE,EAST,x-45.,7.,"garden_exit",n6)
	if x<60.:return _step_plan(EAST,BANK,x-52.,8.,"to_bank",n7)
	if x<63.:return _hold(BANK,RIVER_LOOK,"bank_pause",n8)
	if x<72.:return _step_plan(BANK,EAST,x-63.,9.,"bank_return",n8)
	if x<82.:return _step_plan(EAST,PROMENADE,x-72.,10.,"to_promenade",n9)
	if x<85.:return _hold(PROMENADE,RIVER_LOOK,"promenade_pause",n10)
	if x<96.:return _step_plan(PROMENADE,EAST,x-85.,11.,"promenade_return",n10)
	return _hold(EAST,Vector2.ZERO,"east_wait",n11)

func _visit(t:float,far:bool)->Vector2:
	return _visit_plan(t,far).p

func _schedule_plan(elapsed_seconds:float)->Dictionary:
	var e:=maxf(0.,elapsed_seconds)
	var cycle:=int(floor(e/PERIOD))
	return _visit_plan(fposmod(e,PERIOD),cycle%3==2)

# 被队伍占用时只在合法地面里找最近的空位，绝不把访客直接投到队伍身上。
func _clear_target(sim,traffic,route:Vector2,anchor:Vector2)->Vector2:
	var found:=false
	var best:=route
	var best_cost:=INF
	for ring:float in [.58,1.02,1.48,1.98,2.55,3.15]:
		for k in 16:
			var q:Vector2=route+Vector2.RIGHT.rotated(k*TAU/16.)*ring
			if not sim.nav.allows(0,q) or not sim.nav.clear(0,route,q):continue
			if not traffic._safe(q,sim.people):continue
			var cost:=ring+(.55*q.distance_to(anchor) if anchor.is_finite() else 0.)
			if cost<best_cost:
				best=q
				best_cost=cost
				found=true
		if ring>=1.02 and found:break
	return best if found else route

# 本帧只走一步。上一位置已经安全时不踏进队伍的个人空间；若队伍主动贴近，
# 则沿合法线段退到最近的安全距离，仍保持同一实例连续更新。
func _advance_to(sim,traffic,previous:Vector2,target:Vector2,limit:float)->Vector2:
	if not traffic._safe(previous,sim.people):
		var escape:=target
		var best_cost:=INF
		for ring:float in [.08,.16,.28,.42,.58,.76,.96,1.18,1.42,1.7]:
			for k in 16:
				var q:Vector2=previous+Vector2.RIGHT.rotated(k*TAU/16.)*ring
				if not sim.nav.allows(0,q) or not sim.nav.clear(0,previous,q):continue
				if not traffic._safe(q,sim.people):continue
				var cost:=ring+.22*q.distance_to(target)
				if cost<best_cost:
					escape=q
					best_cost=cost
		if best_cost<INF:
			for f:float in [.25,.5,.75,1.]:
				var q2:=previous.lerp(escape,f)
				if traffic._safe(q2,sim.people) and sim.nav.clear(0,previous,q2):return q2
		return previous
	var step:=maxf(0.,limit)
	if step<=0.:return previous
	for f:float in [1.,.66,.33]:
		var next:=previous.move_toward(target,step*f)
		if traffic._safe(next,sim.people) and sim.nav.clear(0,previous,next):return next
	return previous

# 观景、拍照、机台快门和近镜时为街坊让路，不把会遮住主角的站姿留在镜头里。
func _covers_party(game,world:Vector3)->bool:
	var eye:Vector3=game.camera.position
	var c:=Vector2(eye.x,eye.z)
	var a:=Vector2(world.x,world.z)
	for person:Dictionary in game.sim.people:
		if int(person.zone)!=0:continue
		var b:Vector2=person.p
		var ray:=b-c
		var denom:=ray.length_squared()
		if denom<.09:continue
		var t:=(a-c).dot(ray)/denom
		if t<=.08 or t>=.92:continue
		var cross:=(a-c).cross(ray)
		if cross*cross/denom<.55*.55:return true
	return false

func _hidden_for_frame(game,world:Vector3)->bool:
	var to_camera:float=world.distance_to(game.camera.position)
	if game.north.active!="" and to_camera<6.:return true
	if game.arcade.active or game.snapping:return true
	if to_camera<1.35:return true
	return _covers_party(game,world)

func update(game,guest:Node3D,origin:Vector2,previous:Vector2,traffic)->bool:
	var sim=game.sim
	var minute:float=sim.minutes
	if minute<START or minute>=HOME+60. or not guest.has_meta(&"winter_kind"):
		last_clock=-INF
		last_minute=-INF
		state=""
		return false
	var dt:float=game.clock-last_clock
	var reset:=dt<0. or dt>.5 or absf(minute-last_minute)>.5
	last_clock=game.clock
	last_minute=minute
	if reset:elapsed=minute-ARRIVE
	else:elapsed+=maxf(0.,dt)
	var route:Vector2
	var gaze:=Vector2.ZERO
	var facing:=Vector2.ZERO
	var plan_stride:=-1.
	if minute<ARRIVE or minute>=HOME:
		var span:=minute-START if minute<ARRIVE else HOME+60.-minute
		route=_river(span,origin)
		state="arrive" if minute<ARRIVE else "leave"
		var ahead:=_river(minf(60.,span+.06),origin)
		if ahead.distance_to(route)>.004:facing=(ahead-route).normalized()
	else:
		var plan:=_schedule_plan(elapsed)
		route=plan.p
		gaze=plan.gaze
		facing=plan.dir
		plan_stride=float(plan.stride)
		state=plan.state
	if not sim.nav.allows(0,route):
		var prior:=previous.is_finite() and not previous.is_zero_approx()
		if prior and sim.nav.allows(0,previous):
			p=previous
			guest.position=Vector3(p.x,.019+River.height_at(p),p.y)
			guest.visible=false
			return true
		return false
	var has_previous:=previous.is_finite() and not previous.is_zero_approx()
	var target:=route
	if not traffic._safe(target,sim.people):
		target=_clear_target(sim,traffic,route,previous if has_previous else Vector2.INF)
		if not traffic._safe(target,sim.people):
			if has_previous and traffic._safe(previous,sim.people):
				target=previous
			else:return false
	if reset or not has_previous:
		p=target
	else:
		p=_advance_to(sim,traffic,previous,target,dt*2.35)
	var change:=p-previous
	if reset or not has_previous:
		var look_direction:=gaze if gaze!=Vector2.ZERO else facing
		yaw=atan2(look_direction.x,look_direction.y) if look_direction!=Vector2.ZERO else -PI*.5
		pace=0.
		glance=0.
		phase=plan_stride*8.51 if plan_stride>=0. else 0.
	elif dt>0.:
		var speed:=change.length()/dt
		var look:=change if speed>.08 else gaze
		if look==Vector2.ZERO:look=facing
		if look!=Vector2.ZERO:yaw=rotate_toward(yaw,atan2(look.x,look.y),dt*4.1)
		phase+=change.length()*8.51
		pace=move_toward(pace,minf(1.,speed),dt*5.)
		glance=move_toward(glance,.32*sin(elapsed*.83) if gaze!=Vector2.ZERO else 0.,dt*.65)
	var world:=Vector3(p.x,.019+River.height_at(p),p.y)
	guest.position=world
	guest.rotation.y=yaw
	guest.visible=not _hidden_for_frame(game,world)
	Walk.apply(guest,phase,pace,game.clock,0. if game.quiet_neighbors else glance,game.quiet_neighbors)
	return true
