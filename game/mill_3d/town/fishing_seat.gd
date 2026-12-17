extends RefCounted

## 跳上凳面和拿竿在推镜到位后才开始。退镜先反向走完已播部分，随时可打断。
const Party=preload("res://old_boat/party.gd")
const Water=preload("res://mill_3d/town/moments_water.gd")
const Tackle=preload("res://mill_3d/town/fishing_tackle.gd")
const JUMP:=.72
const REACH:=.29
const RAISE:=.38
var origin:=Vector2.ZERO
var approach:=Vector2.ZERO
var seat:=Vector2.ZERO
var facing:=Vector2.DOWN
var walk:=0.
var time:=0.
var duration:=0.
var retreat:=false
var grasped:=false


func prepare(party: Party,site: Node2D) -> void:
	origin=party.leader.position
	facing=party.leader.facing
	seat=site.position+Vector2(15,-36)
	var pos:=origin-site.position
	# 台边近处直接起跳。从下游的互动站位进来时，先走到凳前。
	var launch:=Vector2(-39,4)
	if pos.y>41: launch=Vector2(clampf(pos.x,-26,12),42)
	elif pos.y< -77: launch=Vector2(4,-78)
	elif pos.x>90: launch=Vector2(98,44)
	approach=site.position+launch
	if origin.distance_to(approach)<27: approach=origin
	walk=origin.distance_to(approach)/210.
	time=0.
	duration=walk+JUMP+REACH+RAISE
	retreat=false
	grasped=false


func advance(dt: float,entering: bool) -> void:
	retreat=not entering
	time=clampf(time+dt*(1. if entering else -1.48),0,duration)


func ready() -> bool:
	return time>=duration and not retreat


func pose(party: Party,rod: Tackle,state: Water) -> void:
	var actor:=party.leader
	var jump:=clampf((time-walk)/JUMP,0.,1.)
	var reach:=smoothstep(0.,REACH,time-walk-JUMP)
	var lift:=smoothstep(0.,RAISE,time-walk-JUMP-REACH)
	grasped=reach>=1.
	# 居民排序给每位演员分配独立的绝对层。让握把在风巾上面、两只爪子下面。
	rod.z_as_relative=false
	# 竿身还在凳面时从下巴后面穿过，举到右侧后才到风巾前方。
	rod.z_index=actor.z_index+(7 if lift>.88 else 3) if jump>=.8 else 0
	rod.set_grip(lift)
	party.focus=time<=0
	if time<=0:
		actor.position=origin
		actor.sample("idle",fposmod(party.elapsed*.49,1.),false,false,false,facing)
	elif time<walk:
		actor.position=origin.lerp(approach,time/walk)
		var axis:=(origin-approach if retreat else approach-origin).normalized()
		var dir:=Vector2(roundf(axis.x),roundf(axis.y))
		actor.sample("walk",fposmod(time*2.48,1.),false,false,false,dir)
	elif jump<1.:
		# 原骨架的离地段是 22% 到 79%，蹬腿前和落地后脚底固定。
		var airborne:=clampf((jump-.22)/.57,0.,1.)
		actor.position=approach.lerp(seat,airborne)
		var turn:=Vector2.RIGHT if seat.x>=approach.x else Vector2.LEFT
		actor.sample("jump",jump,false,false,false,turn)
		actor.body.position.y-=4.*34.*airborne*(1.-airborne)
	else:
		actor.position=seat
		actor.sample("idle",fposmod(state.time*.55,1.),false,false,false,Vector2(1,1))
		var body:=actor.body
		body.position.y+=8.*smoothstep(.87,1.,jump)
		body.get_node("Tail").position=Vector2(-36,-2)
		for side in [-1,1]:
			var foot: Bone2D=body.get_node("LeftFoot" if side<0 else "RightFoot")
			foot.position=Vector2(side*32+10,28)
			foot.rotation_degrees=side*8
			foot.get_node("Shoe").set_layer(3)
		var lean:=sin(PI*clampf((time-walk-JUMP)/(RAISE+REACH),0.,1.))
		actor.head.position+=Vector2(-7*lean,3*lean)
		actor.head.rotation+=.074*lean-.06*lift
		for side in [-1,1]:
			var hand: Bone2D=body.get_node("LeftHand" if side<0 else "RightHand")
			var point:=body.to_local(rod.to_global(rod.grasp(3. if side<0 else 16.)))
			hand.rotation=lerp_angle(hand.rotation,-.36*side,reach)
			hand.position=hand.position.lerp(point-Vector2(side*7,1).rotated(hand.rotation),reach)
			hand.get_node("Paw").set_layer(8)
		if state.mode in ["bite","fish","weed"]:
			actor.head.get_node("Face").set_cel("wow" if state.mode=="bite" else "beam" if state.mode=="fish" else "doubt")
	party.queue_redraw()
