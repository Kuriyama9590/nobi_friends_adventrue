extends RefCounted
## 夜市行人共享原来的步速和往返路线。先按同一列各人的占用区间找空隙，
## 不把道路另一侧本来没有碰到的同伴往玩家身上推。
const Spacing=preload("res://snow_street/party_spacing.gd")
var previous:=PackedVector2Array()
var garden:=preload("res://snow_street/garden_visitor.gd").new()

static func _safe(p:Vector2,visitors:Array)->bool:
	for i in 5:
		var v:Dictionary=visitors[i]
		if v.zone!=0:continue
		var gap:float=Spacing.RADIUS[i]+.397
		if p.distance_squared_to(v.p)<gap*gap:return false
	return true

static func _gap(p:Vector2,visitors:Array,side:float)->Vector2:
	var q:=p
	for step in 5:
		var before:=q.y
		for i in 5:
			var v:Dictionary=visitors[i]
			if v.zone!=0:continue
			var dx:float=q.x-v.p.x
			var gap:float=Spacing.RADIUS[i]+.425
			var margin:=gap*gap-dx*dx
			if margin<=0.:continue
			if (q.y-v.p.y)*(q.y-v.p.y)<margin:q.y=v.p.y+side*(sqrt(margin)+.005)
		if q.y==before:break
	return q

func update(game,dt:float)->void:
	var sim=game.sim
	var crowd:Array=sim.people
	if previous.size()!=game.strollers.size():previous.resize(game.strollers.size())
	for index in game.strollers.size():
		var guest:Node3D=game.strollers[index]
		var origin:Vector3=game.stroller_origins[index]
		guest.visible=game.north.active=="" or origin.distance_to(game.camera.position)>6.
		var foot:=Vector2(origin.x,origin.z)
		var q:=foot
		var last:=previous[index]
		if index==garden.INDEX and garden.update(game,guest,foot,last,self):
			previous[index]=garden.p
			continue
		if not _safe(foot,crowd):
			var score:=INF
			for dx in [0.,-.48,.48,-.98,.98,-1.5,1.5]:
				if absf(dx)>score:continue
				for side in [1.,-1.]:
					var p:=_gap(foot+Vector2(dx,0.),crowd,side)
					if p.y< -44.8 or p.y> -39.14 or not sim.nav.allows(0,p):continue
					var cost:=p.distance_to(foot)+.24*p.distance_to(last)
					if cost<score:
						score=cost
						q=p
			if score==INF:q=_gap(foot,crowd,1.)
		if last!=Vector2.ZERO and last.distance_squared_to(q)<9.:
			var next:=last.move_toward(q,maxf(.0,dt*maxf(sim.pace,1.))*3.1)
			if _safe(next,crowd):q=next
		previous[index]=q
		guest.position=Vector3(q.x,origin.y,q.y)
