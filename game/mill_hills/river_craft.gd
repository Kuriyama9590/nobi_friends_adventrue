extends RefCounted
## 靠船板的浅吃水篷船。局部原点在船尾水线，+X 为船头，篷两端敞开。
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const OAK:=Color("7c432e")
const HONEY:=Color("d48a49")
const JADE:=Color("206465")
const FLAX:=Color("ffdfa2")
const IRON:=Color("354652")
const RED:=Color("c3412d")
const LENGTH:=4.75
const LANTERN:=Vector3(.859,1.28,.372)

# 同一串横剖面控制底板、外壳、舷内侧及压条，首尾翘起，腰部外张。
static func _rim(t:float,s:float) -> Vector3:
	var w:=.58+.32*sin(PI*t)-.558*pow(t,5.)
	return Vector3(LENGTH*t,.485+.12*pow(1.-t,5.)+.27*pow(t,6.),s*w)

static func _station(t:float,s:float) -> PackedVector3Array:
	var p:=_rim(t,s)
	return PackedVector3Array([
		Vector3(p.x,-.18,p.z*.64),Vector3(p.x,.085,p.z*.88),
		Vector3(p.x,p.y-.235,p.z*.957),p-Y*.115,p-Y*.085,p,
		p-Z*minf(.081,absf(p.z)*.65)*s,Vector3(p.x,.19,p.z*.84)])

static func hull(k,origin:Vector3,freight:=false) -> void:
	var inks:=[IRON,OAK,HONEY,FLAX,JADE,HONEY,OAK]
	for side:float in [-1.,1.]:
		var prev:=_station(0.,side)
		for i in range(1,25):
			var t:=i/24.
			var row:=_station(t,side)
			for j in inks.size():
				k.quad(origin+prev[j],origin+row[j],origin+row[j+1],origin+prev[j+1],inks[j])
			k.beam(origin+prev[5],origin+row[5],.048,.052,FLAX)
			for j in [0,7]:
				var a:=origin+prev[j]
				var b:=origin+row[j]
				k.quad(a,b,Vector3(b.x,b.y,origin.z),Vector3(a.x,a.y,origin.z),IRON if j==0 else HONEY.lightened(.054*(i%3)))
			if i%3==0:
				k.beam(origin+row[6],origin+row[7],.055,.058,HONEY)
			prev=row
		for t:float in [0.,1.]:
			var edge:=_station(t,side)
			for j in 5:
				var a:=origin+edge[j]
				var b:=origin+edge[j+1]
				k.quad(a,b,Vector3(b.x,b.y,origin.z),Vector3(a.x,a.y,origin.z),inks[j])
			k.beam(origin+edge[5],origin+Vector3(edge[5].x,edge[5].y,0),.056,.062,FLAX)
	# 尾座、船头踏板与两道内座。
	for x:float in [.34,1.24,2.68,3.61]:
		var half:=_rim(x/LENGTH,1.).z-.09
		for s:float in [-1.,1.]:
			k.box(origin+Vector3(x,.298,half*.69*s),Vector3(.18,.23,.09),OAK)
		k.box(origin+Vector3(x,.40,0),Vector3(.295,.076,half*2.),HONEY)
		k.box(origin+Vector3(x,.441,0),Vector3(.017,.009,half*2.),OAK)
	if not freight:_canopy(k,origin)
	# 船头的缆桩、盘绳，舷边挂软木碰垫。
	var cleat:=origin+Vector3(4.22,.19,0)
	k.cylinder(cleat,cleat+Y*.51,.07,OAK)
	k.box(cleat+Y*.48,Vector3(.13,.062,.32),IRON)
	for i in 4:ring(k,cleat+Y*(.035+i*.049),X,Z,.135-.012*i,.046,FLAX)
	for s:float in [-1.,1.]:
		for x:float in [.86,3.28]:
			var hook:=origin+_rim(x/LENGTH,s)
			var end:=hook+Vector3(.04,-.238,.062*s)
			k.beam(hook,end,.024,.024,FLAX)
			k.ball(end,Vector3(.094,.164,.084),FLAX,10)
			k.cylinder(end-Y*.043,end+Y*.043,.096,RED,10)
		var a:=origin+Vector3(1.09,.55,.787*s)
		var b:=origin+Vector3(3.61,.59,.766*s)
		k.cylinder(a,b,.032,HONEY,8)
		k.box(b-X*.23,Vector3(.49,.13,.044),OAK)
		k.box(b-X*.083,Vector3(.06,.137,.051),RED)

static func _arc(x:float,i:int) -> Vector3:
	var a:=i*PI/16.
	return Vector3(x,1.035+.786*sin(a),.805*cos(a))

static func _canopy(k,p:Vector3) -> void:
	for i in 16:
		var a:=p+_arc(.97,i)
		var b:=p+_arc(.97,i+1)
		k.quad(a,b,b+X*2.16,a+X*2.16,Color("bb4432").lightened(.024*(i%3)))
		k.quad(a-Y*.029,b-Y*.029,b+X*2.16-Y*.029,a+X*2.16-Y*.029,Color("8e3826"))
		for dx:float in [0.,.16,1.08,2.,2.16]:
			k.beam(a+X*dx,b+X*dx,.052,.056,FLAX if dx in [.16,2.] else OAK)
	for s:float in [-1.,1.]:
		var wall:=p+Z*(s*.78)
		for x:float in [1.,2.05,3.1]:
			k.box(wall+Vector3(x,.74,0),Vector3(.079,.68,.086),OAK)
			k.box(wall+Vector3(x,.925,0),Vector3(.086,.05,.096),HONEY)
		k.box(wall+Vector3(2.05,1.03,0),Vector3(2.26,.094,.118),HONEY)
		# 半卷的青布帘，束带留出舱内视线。
		for x:float in [1.54,2.57]:
			var roller:=wall+Vector3(x,.90,.046*s)
			k.cylinder(roller-X*.468,roller+X*.468,.096,JADE,12)
			for j:float in [-.29,.29]:
				k.cylinder(roller+X*(j-.023),roller+X*(j+.023),.101,FLAX,12)
		var buoy:=wall+Vector3(1.51,.603,.11*s)
		ring(k,buoy,X,Y,.22,.084,FLAX,true)
	# 入舱处垂一盏四棱船灯。
	var light:=p+LANTERN
	k.beam(light,light+Y*.43,.021,.021,IRON)
	k.cylinder(light-Y*.144,light+Y*.144,.131,Color("ffbb4908"),8)
	for s:float in [-1.,1.]:
		var at:=light+Y*(s*.14)
		k.cylinder(at-Y*.024,at+Y*.024,.147,IRON,8,.103)
	for j in 4:
		var corner:=light+X.rotated(Y,PI*j*.5)*.13
		k.beam(corner-Y*.14,corner+Y*.14,.019,.019,IRON)

static func ring(k,p:Vector3,a:Vector3,b:Vector3,r:float,d:float,ink:Color,striped:=false) -> void:
	var last:=p+a*r
	for i in 24:
		var t:=(i+1)*TAU/24.
		var q:=p+(a*cos(t)+b*sin(t))*r
		k.cylinder(last,q,d*.5,RED if striped and i%6<2 else ink,7)
		last=q

# 木台铺面统一用中心标高，木桩向下入水。钓具只占两角，中央留给队伍。
static func pier(k,p:Vector3) -> void:
	for z:float in [-1.76,1.76]:
		k.box(p+Vector3(0,-.198,z),Vector3(4.,.19,.16),OAK)
	for i in 14:
		var x:=(i-6.5)*4./14.
		k.box(p+Vector3(x,-.059,0),Vector3(.276,.118,4.),Color("b16f42").lightened(.048*((i*7)%4)))
		for z:float in [-1.76,1.76]:
			var nail:=p+Vector3(x,0,z)
			k.cylinder(nail,nail+Y*.01,.024,IRON,7)
	for s:float in [-1.,1.]:
		var post:=p+Vector3(1.78,0,1.76*s)
		k.cylinder(post-Y*.68,post+Y*.74,.138,OAK,12)
		k.cylinder(post+Y*.72,post+Y*.79,.156,JADE,12)
		k.cylinder(post+Y*.79,post+Y*.812,.119,HONEY,12)
		for i in 3:ring(k,post+Y*(.51+.052*i),X,Z,.146,.047,FLAX)
	# 钓竿搁在叉架上，竿尖向水面弯落。
	var start:=p+Vector3(.76,.34,-1.49)
	var reel:=start+Vector3(.309,-.009,.004)
	k.cylinder(reel-Z*.057,reel+Z*.057,.099,IRON,12)
	k.cylinder(reel+Z*.057,reel+Z*.076,.077,HONEY,12)
	k.beam(reel+Z*.08,reel+Vector3(-.068,-.056,.08),.022,.024,IRON)
	k.cylinder(reel+Vector3(-.068,-.056,.08),reel+Vector3(-.068,-.056,.146),.022,JADE,7)
	var thread:=reel-Y*.075
	var last:=start
	for i in 12:
		var t:=(i+1)/12.
		var end:=start+Vector3(t*2.97,t*(1.18-.69*t),-.23*t)
		k.cylinder(last,end,.041-.025*t,JADE if i<2 else HONEY,8)
		k.cylinder(last,last.lerp(end,.14),.045-.025*t,IRON,8)
		if i in [2,5,8,11]:
			var guide:=end-Y*.063
			ring(k,guide,Y,Z,.036,.012,IRON)
			k.beam(thread,guide,.009,.009,FLAX)
			thread=guide
		last=end
	var fork:=start+Vector3(.58,-.34,-.044)
	k.cylinder(fork,fork+Y*.48,.037,OAK)
	for s:float in [-1.,1.]:k.beam(fork+Y*.47,fork+Y*.64+Z*(.092*s),.032,.032,OAK)
	var float_top:=Vector3(last.x+.22,p.y-.035,last.z)
	k.beam(thread,float_top,.009,.009,FLAX)
	k.ball(float_top-Y*.092,Vector3(.052,.117,.052),RED,10)
	k.cylinder(float_top-Y*.142,float_top-Y*.086,.054,FLAX,10)
	# 竹篓、提绳与带搪瓷沿的小鱼桶。
	var creel:=p+Vector3(.84,0,1.47)
	k.cylinder(creel,creel+Y*.45,.29,HONEY,14,.231)
	for i in 7:ring(k,creel+Y*(.022+i*.067),X,Z,.291-.009*i,.024,OAK)
	for i in 12:
		var d:=X.rotated(Y,i*TAU/12.)
		k.beam(creel+d*.297,creel+d*.234+Y*.46,.029,.026,FLAX)
	k.cylinder(creel+Y*.45,creel+Y*.461,.18,OAK,14)
	k.cylinder(creel+Y*.46,creel+Y*.479,.103,IRON,12)
	var bucket:=creel+X*.534-Z*.079
	k.cylinder(bucket,bucket+Y*.32,.138,JADE,12,.201)
	k.cylinder(bucket+Y*.318,bucket+Y*.34,.205,FLAX,12)
	k.cylinder(bucket+Y*.34,bucket+Y*.345,.18,Color("478f9e"),12)
	last=bucket+X*.19+Y*.286
	for i in 10:
		var a:=(i+1)*PI/10.
		var q:=bucket+X*.19*cos(a)+Y*(.286+.232*sin(a))
		k.beam(last,q,.021,.021,IRON)
		last=q
