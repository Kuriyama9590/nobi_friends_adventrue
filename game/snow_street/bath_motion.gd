extends RefCounted
## 位置用该次任务的剩余时间求值。停表、切人、读档都不会重置动作。
const BANK=[Vector2(14.63,-5.04),Vector2(14.92,-6.03),Vector2(15.7,-6.77),Vector2(14.91,-4.07),Vector2(15.85,-3.38)]
const SEATS=[Vector2(16.02,-5.06),Vector2(16.45,-5.99),Vector2(18.17,-6.14),Vector2(16.46,-4.04),Vector2(18.19,-4.01)]

# 动作从任务终点跳上木凳或地垫，出浴时也回到该点。左凳南边缘 z=4.928，
# 留出半米才是地砖。两人同时派发时也给候位者及先前已预订的落点让空。
const TILES:=[Vector2(17.05,5.43),Vector2(18.6,4.54),Vector2(16.89,5.48),
	Vector2(18.12,5.48),Vector2(18.77,4.96),Vector2(16.93,6.52),Vector2(17.73,5.35)]

static func landing(sim,group:Array,rank:int)->Vector2:
	var occupied:Array[Vector2]=[]
	for i in sim.people.size():
		if group.find(i)>=rank:continue
		var person:Dictionary=sim.people[i]
		if person.zone==2 and person.tasks.is_empty():occupied.append(person.p)
		for job in person.tasks:
			if job.z==2:occupied.append(job.goal)
	var best:Vector2=TILES[rank]
	var score:=-INF
	for tile:Vector2 in TILES:
		if not sim.nav.allows(2,tile):continue
		var gap:=1.04
		for p in occupied:gap=minf(gap,p.distance_to(tile))
		var value:=gap-.16*tile.distance_to(TILES[rank])
		if value>score:
			best=tile
			score=value
	return best

static func band(t:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,t)*(1.-smoothstep(c,d,t))

static func arc(t:float)->float:
	return 4.*t*(1.-t)

static func sample(start:Vector3,t:float,slot:int,tub:bool,size:float,pose:Dictionary)->Dictionary:
	var reach:=Vector3(17.06 if slot==0 else 18.61,4.55 if slot==0 else 4.15,4.32)
	var lip:=Vector3(17.43+slot*1.14,5.042,3.38)
	var seat:=Vector3(lip.x,4.484,2.45)
	if not tub:
		var b:Vector2=BANK[slot]
		lip=Vector3(b.x,.738,b.y)
		reach=start+Vector3(.18,0,0)
		seat=Vector3(SEATS[slot].x,.315,SEATS[slot].y)
	seat.y+=(1.-size)*.353
	var u:=t-.24*slot
	var v:=14.-t
	var step:=smoothstep(.02,.73,u)
	var rim:=smoothstep(.72,1.49,u)
	var plunge:=smoothstep(1.8,2.87,u)
	var climb:=smoothstep(.04,1.12,3.14-v)
	var hop:=smoothstep(1.24,2.03,3.14-v)
	var home:=smoothstep(2.28,3.13,3.14-v)
	var p:=start.lerp(reach,step)
	p.y+=arc(step)*(.36 if tub else .048)
	if tub:
		p=p.lerp(seat,plunge)
		p.y+=arc(plunge)*1.13
	else:
		p=p.lerp(lip,rim)
		# 用抛物线越过灌木和积雪，不在树篱里停脚。
		p.y+=arc(rim)*1.19
		p=p.lerp(seat,plunge)
		p.y+=arc(plunge)*.46
	var wet:=band(u,2.53,2.89,10.76-.24*slot,11.25-.24*slot)
	var dip:=band(u,2.68,2.94,2.99,3.39)
	var swim:=0. if tub or slot!=0 else band(t,4.15,6.98,7.34,10.1)
	var drive:=0. if tub or slot!=0 else band(t,4.02,4.6,9.86,10.32)
	var beat:=sin(6.1*t+slot*.84)
	p.x+=2.88*swim
	p.z+=.15*sin(t*1.57)*drive
	p.y+=wet*(.026*beat-.048*drive)-.079*dip
	p=p.lerp(lip,climb)
	p.y+=arc(climb)*(.68 if tub else .48)
	p=p.lerp(reach,hop)
	p.y+=arc(hop)*(.46 if tub else 1.19)
	p=p.lerp(start,home)
	p.y+=arc(home)*(.29 if tub else .048)
	var shake:=sin(31.*v)*band(v,.22,.54,1.04,1.21)
	var jump:=arc(plunge)+arc(climb)+arc(hop)+(0. if tub else arc(rim))
	var yaw:=PI if tub else PI*.5
	var rest:=.29*(1-2*slot) if tub else -.55
	var glance:=atan2(16.02+swim*2.88-seat.x,-5.06-seat.z)
	if slot>0 and not tub:rest=lerp_angle(rest,glance,band(t,4.,5.,8.9,10.))
	if slot==0:rest=lerpf(rest,PI*.5-PI*smoothstep(6.76,7.68,t),drive)
	yaw=lerp_angle(yaw,rest,smoothstep(2.,3.44,u))
	yaw=lerp_angle(yaw,0. if tub else -PI*.5,smoothstep(10.22,11.45,t))
	var peek:=band(u,1.19,1.58,1.8,2.03)
	var pitch:=peek*.18+.34*drive-.15*jump+.14*dip
	var roll:=.093*shake+wet*beat*(.037+.06*drive)
	for side in [-1,1]:
		var arm:="left" if side<0 else "right"
		var paddle:float=sin(t*6.+slot)*side
		pose[arm+"_hand"]=Transform3D(Basis.IDENTITY,Vector3(-side*(12.*jump+17.*drive),13.*jump+wet*11.*paddle,21.*jump+wet*(21.+22.*drive*cos(t*6.)*side)))
		pose[arm+"_foot"]=Transform3D(Basis(Vector3.RIGHT,paddle*.36*wet),Vector3(0,7.*jump+4.*peek,18.*drive*paddle+peek*13.))
	var cel:="beam" if jump>.26 or absf(shake)>.37 or drive>.28 else "sleep" if dip>.13 or (wet>.8 and (t<4.7 or t>9. or tub)) else "smile"
	var pulse:=maxf(band(u,2.59,2.89,2.93,3.58),band(t,10.79,11.02,11.14,11.55))
	return {"p":p,"rot":Vector3(pitch,yaw+.14*shake,roll),"cel":cel,"wet":wet,"hit":pulse,"drive":drive,"phase":u}
