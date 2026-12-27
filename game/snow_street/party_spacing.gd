extends RefCounted
## 行走时让出队长即将经过的位置。半径计入耳朵与冬帽，身材较小的同伴能从旁边经过。
const RADIUS:=[.493,.496,.554,.376,.226]

static func step(sim,group:Array,i:int,goal:Vector2,travel:Vector2,limit:float)->Vector2:
	var f:Dictionary=sim.people[i]
	var p:Vector2=f.p
	var z:int=f.zone
	var desired:=p.move_toward(goal,limit)
	var away:=Vector2.ZERO
	var lead:Vector2=sim.actor().p
	var axis:=travel.normalized()
	var delta:=p-lead
	var ahead:=delta.dot(axis)
	var gap:float=RADIUS[sim.selected]+RADIUS[i]+.09
	# 迎面折返时先向近一侧让开，路边或柜台挡住时从另一边绕。
	if not axis.is_zero_approx() and ahead>=-.09 and ahead<gap+1.03:
		var side:=axis.orthogonal()
		var lateral:=delta.dot(side)
		if absf(lateral)<gap:
			if lateral<-.001 or (absf(lateral)<=.001 and i%2==0):side=-side
			var slip:=side*(gap-absf(lateral))
			if not sim.nav.allows(z,p+slip) and sim.nav.allows(z,p-side*(gap+absf(lateral))):
				slip=-side*(gap+absf(lateral))
			away=slip
			desired=p
	# 这里只改本帧唯一一次位移的方向。避免跟随和任务各自迈一步。
	for j in group:
		if j==i:continue
		var other:Dictionary=sim.people[j]
		if other.zone!=z or other.stair>=0.:continue
		var r:float=RADIUS[i]+RADIUS[j]
		var v:Vector2=desired-other.p
		if v.length_squared()>=r*r:continue
		var push:=v.normalized() if v.length_squared()>.00001 else Vector2.UP.rotated(i*2.4)
		away+=push*(r-v.length())
	if away.is_zero_approx():
		if z==0 and not sim.nav.clear(z,p,desired):return sim.nav.step(z,p,desired-p)
		return desired
	var next:=p.move_toward(desired+away,limit)
	if sim.nav.clear(z,p,next):return next
	return sim.nav.step(z,p,next-p)

# 停步后如果前面的伙伴正好挡住原脚印，就走到最近的空位，不动带任务的同伴。
static func settle(sim)->void:
	var group:Array=sim.team(sim.selected)
	var lead:Dictionary=sim.actor()
	var placed:={sim.selected:lead.p}
	for i in group:
		if i==sim.selected:continue
		var f:Dictionary=sim.people[i]
		if f.zone!=lead.zone or f.stair>=0. or f.busy!="":continue
		if not f.tasks.is_empty():
			placed[i]=f.tasks[0].goal if f.tasks[0].z==lead.zone else f.p
			continue
		var p:Vector2=f.p
		placed[i]=p
		if fits(i,p,placed):continue
		var pos:=p
		var best:=INF
		for ring in range(1,7):
			var r:=.244*ring
			if r>best:break
			for k in 16:
				var q:=p+Vector2.UP.rotated(k*PI/8.)*r
				var cost:float=r+.044*q.distance_to(lead.p)
				if cost>=best or not fits(i,q,placed) or not sim.nav.clear(f.zone,p,q):continue
				if f.zone==0 and sim.crossing(f,q,false):continue
				best=cost
				pos=q
		if pos!=p:
			placed[i]=pos
			sim.queue(i,f.zone,pos,"跟上队伍")

static func fits(i:int,p:Vector2,placed:Dictionary)->bool:
	for j in placed:
		if j==i:continue
		var r:float=RADIUS[i]+RADIUS[j]-.012
		if p.distance_squared_to(placed[j])<r*r:return false
	return true
