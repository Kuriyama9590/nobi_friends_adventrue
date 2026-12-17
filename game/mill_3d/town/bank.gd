extends Node2D

## 花坡蝶群的运动只算一次，场景由 street_actions.gd 显示。
const Plan = preload("res://mill_3d/town/plan.gd")
const Party = preload("res://old_boat/party.gd")
var plan: Plan
var party: Party
var _bloom := PackedVector2Array()
var _swarm := PackedVector2Array()
var _velocity := PackedVector2Array()
var t := 0.0
var on_leaf := false


func setup(data: Plan,team: Party) -> void:
	plan=data
	party=team
	var rng:=RandomNumberGenerator.new()
	rng.seed=185
	for i in 260:
		var p:=plan.stop("flowers")+Vector2.from_angle(rng.randf_range(0,TAU))*Vector2(305,137)*sqrt(rng.randf())
		_bloom.append(p)
	for i in 14:
		_swarm.append(_bloom[i*17]-Vector2(0,35))
		_velocity.append(Vector2.ZERO)


func advance(delta: float,time: float) -> void:
	t=time
	var dist: Vector2=(party.leader.position-plan.stop("flowers"))/Vector2(300,173)
	var rest:=dist.length()<=1 and party.still>1.25
	on_leaf=false
	if dist.length()>8: return
	for i in _swarm.size():
		var p:=_swarm[i]
		var target:=_bloom[(17*i+int(t*.26)*21)%_bloom.size()]+Vector2(sin(t+i)*22,-28+cos(t*2+i)*12)
		var perch:=rest and i==0
		if perch: target=to_local(party.actors[4].head.to_global(Vector2(0,-111)))
		var force:=(target-p).limit_length(114)*11.0
		if not perch:
			for actor in party.actors:
				var offset:=p-actor.position+Vector2(0,35)
				if offset.length()<114: force+=(offset.normalized()+Vector2.UP)*1500*(1-smoothstep(7,114,offset.length()))
		_velocity[i]=(_velocity[i]+force*delta)*exp(-delta*4.6)
		_swarm[i]+=_velocity[i]*delta
		if perch and p.distance_to(target)<6: on_leaf=true
