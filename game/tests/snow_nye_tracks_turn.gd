extends "res://tests/snow_tracks_walk.gd"
## 同一路线上保留全部原断言，补测实际来路和近距离回头的每一步。
var turn_steps:=0
var previous:=INF
var before_turn:=INF
var after_turn:=INF

func _advance(count:=1)->void:
	for i in count:
		super._advance()
		if trail==null or not trail.active() or not trail._path.is_empty() or marks!=3:continue
		var partner:Dictionary=sim.people[trail.friend]
		var from:Vector2=partner.p
		var to:Vector2=sim.actor().p
		var angle:=float(partner.face)
		if is_finite(previous):
			var delta:=absf(angle_difference(previous,angle))
			if delta>.01:
				turn_steps+=1
				if turn_steps==1:before_turn=previous
				after_turn=angle
				print("TURN distance=",from.distance_to(to)," moving=",sim.actor().moving," face=",angle," delta=",delta)
		previous=angle

func _verify()->bool:
	if not await super._verify():return false
	return check(turn_steps>=2 and absf(angle_difference(before_turn,after_turn))>1.5,
		"相认前有连续转身，不在一个更新步里翻向",turn_steps)
