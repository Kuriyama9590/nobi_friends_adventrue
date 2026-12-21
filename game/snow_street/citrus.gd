extends RefCounted
## 局部坐标。每颗橘子随环流漂移，进水时先被推开，再沿角色轮廓滑过。
const CENTER:=Vector2(17.45,-5.07)
const BANK:=Vector2(2.31,1.56)
# 水从东北角注入，六颗果实在池心和出水口旁回旋，避开西岸的起跳和落脚区。
const EDDIES:=[Vector2(-.22,-1.35),Vector2(-.08,-.85),Vector2(1.88,-.26),
	Vector2(-.21,.87),Vector2(-.05,1.33),Vector2(1.77,.56)]
const GAP:=.265
var points:=PackedVector2Array()
var last:=-1.

func clear_at(q:Vector2,discs:PackedVector3Array)->bool:
	if (q/BANK).length_squared()>1.00001:return false
	for d in discs:
		if q.distance_squared_to(Vector2(d.x,d.y))<d.z*d.z-.00001:return false
	return true

func resolve(q:Vector2,discs:PackedVector3Array)->Vector2:
	var start:=q
	for k in 8:
		q=(q/BANK).limit_length()*BANK
		for d in discs:
			var p:=Vector2(d.x,d.y)
			var delta:=q-p
			if delta.length_squared()<d.z*d.z:
				q=p+(delta.normalized() if delta!=Vector2.ZERO else Vector2.RIGHT)*(d.z+.001)
		if clear_at(q,discs):return q
	# 岸边夹缝或读档时几只同时入水。沿受阻点由近及远找空隙。
	for ring in range(1,81):
		for j in 48:
			var test:=start+Vector2.from_angle(j*TAU/48.)*ring*.05
			if clear_at(test,discs):return test
	return q

func step(now:float,bodies:PackedVector3Array)->void:
	var dt:=clampf(now-last,0.,.24) if last>=0. else 0.
	last=now
	var discs:=PackedVector3Array([Vector3(1.77,-.96,.35)])
	for body in bodies:
		var p:=Vector2(body.x,body.y)-CENTER
		if p.length()<3.2:discs.append(Vector3(p.x,p.y,body.z))
	for i in 6:
		var a:=now*.76+i*2.327
		var free:Vector2=EDDIES[i]+Vector2(.14*sin(a),.105*cos(a*.72))
		if i==points.size():points.append(free)
		var q:Vector2=points[i]
		if dt>0.:
			q=q.lerp(free,1.-exp(-dt*1.6))
			for d in discs:
				var delta:=q-Vector2(d.x,d.y)
				q+=delta.normalized()*maxf(0.,d.z+.095-delta.length())*minf(1.,dt*4.)
		points[i]=q if clear_at(q,discs) else resolve(q,discs)
		discs.append(Vector3(points[i].x,points[i].y,GAP))
