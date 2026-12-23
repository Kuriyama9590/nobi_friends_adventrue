extends Node3D
## 窗沿上的八音盒。让最后一扇矮窗、发条和包纸各自有能被推开的轴。
const Shop=preload("res://snow_street/fitting_room.gd")
const FRONT=Vector3.BACK
const TURN=Basis(Vector3.RIGHT,PI*.5)
const WOOD:="a85835"
const EVERGREEN:="227262"
const FIR:="15504e"
const SCARLET:="c23234"
const CREAM:="fff3cd"
const BRASS:="f2b244"
const DIAMOND:="fff3a6"
var parcel:Node3D
var bow:Node3D
var house:Node3D
var dial:Node3D
var door:Node3D
var trail:Node3D
var lamps:Array[Node3D]=[]
var cache:={}
var mats:Dictionary
var sparks:Array[Node3D]=[]

static func at(p:Node3D,label:String,point:=Vector3.ZERO)->Node3D:
	var n:=Node3D.new()
	n.name=label
	p.add_child(n)
	n.position=point
	return n

static func star(b,p:Vector3,r:float,col:String,lit:=false)->void:
	var pts:=PackedVector3Array()
	for i in 10:
		var a:=i*TAU*.1
		pts.append(p+Vector3(sin(a),cos(a),0.)*r*(1. if i%2==0 else .48))
	for i in 10:
		var a:=pts[i]
		var z:=pts[(i+1)%10]
		var c:=p+FRONT*r*.32
		var n:Vector3=(a-c).cross(c-z).normalized()
		b.tri_auto(a,z,c,n,n,n,Color(col if i%2==1 else ("ffdb65" if not lit else "fff9dc")),"glow" if lit else "solid")
		b.tri_auto(z,a,p-FRONT*r*.19,-FRONT,-FRONT,-FRONT,Color(col))

func build(paper:=true,custom:Dictionary={})->void:
	mats=custom if not custom.is_empty() else Shop._make_mats(.95)
	if paper:_wrap()
	house=at(self,"ChristmasMusicBox")
	var b=Shop.Builder.new(cache)
	# 木制底座三圈走边，玩具小屋在上面歪着一只烟囱。
	for row in [[.017,.034,.544,.282,FIR],[.035,.012,.552,.289,BRASS],[.048,.018,.54,.276,EVERGREEN],[.06,.014,.524,.26,CREAM]]:
		b.box(Vector3(0,row[0],0),Vector3(row[2],row[1],row[3]),row[4])
	for i in 15:
		b.ball(Vector3((i-7)*.033,.049,.139),Vector3.ONE*.005,"fce09d","solid",true)
	b.box(Vector3(0,.161,0),Vector3(.416,.192,.215),WOOD)
	for i in 10:
		var y:=.076+i*.019
		b.box(Vector3(0,y,0),Vector3(.42,.0175,.219),"ce8249" if i%3 else "bd6d3f")
	for sign_x:float in [-1.,1.]:
		var v:=Vector3.RIGHT*sign_x*.207
		for j:float in [-1.,1.]:
			b.box(v+Vector3(0,.163,j*.109),Vector3(.015,.198,.018),"ffe4ad")
		var slope:=Basis(FRONT,-sign_x*.418)
		b.box(Vector3(sign_x*.119,.292,0),Vector3(.276,.031,.282),SCARLET,slope)
		b.box(Vector3(sign_x*.12,.313,0),Vector3(.282,.014,.29),CREAM,slope)
		b.box(Vector3(sign_x*.107,.284,0),Vector3(.24,.018,.222),"813833",slope)
		for i in 10:
			var c:=Vector3((.018+i*.0245)*sign_x,.36-i*.0109,.14)
			b.ball(c,Vector3(.045,.03+.008*sin(5.11*i),.026),CREAM,"solid",true)
			if i%2:b.ball(c+Vector3(0,-.037,0),Vector3.ONE*.011,BRASS,"glow",true)
	# 三角山墙。
	for z:float in [-.108,.11]:
		var n:=FRONT*signf(z)
		b.tri_auto(Vector3(-.217,.247,z),Vector3(.217,.247,z),Vector3(0,.349,z),n,n,n,Color("a54538"))
	b.box(Vector3(-.113,.345,-.021),Vector3(.05,.098,.051),"b34435",Basis(FRONT,.14))
	b.box(Vector3(-.12,.399,-.021),Vector3(.065,.018,.066),CREAM,Basis(FRONT,.14))
	b.rod(Vector3(-.12,.395,-.021),Vector3(-.12,.432,-.021),.012,BRASS)
	b.torus(Vector3(0,.294,.12),.06,.009,FIR,TURN)
	Shop._bow(b,Vector3(0,.278,.131),.142)
	# 门边两棵树，窗下积了点没扫干净的雪。
	for side:float in [-1.,1.]:
		for j in 3:
			var w:=.074-.015*j
			b.cyl(Vector3(.229*side,.102+j*.039,.024),Vector3(w,.084,w),FIR if j==0 else EVERGREEN,.02)
			b.cyl(Vector3(.229*side,.12+j*.039,.024),Vector3(w*.68,.057,w*.68),CREAM,0.)
		b.ball(Vector3(.229*side,.23,.024),Vector3.ONE*.019,BRASS,"glow",true)
		b.box(Vector3(-.108+side*.024,.118,.114),Vector3(.029,.108,.011),"743427")
	b.box(Vector3(-.108,.118,.126),Vector3(.056,.093,.017),FIR)
	b.ball(Vector3(-.09,.115,.138),Vector3.ONE*.012,BRASS)
	b.box(Vector3(-.108,.072,.133),Vector3(.081,.012,.04),"dcad6c")
	for i in 5:
		var x:=.092 if i==4 else (i-1.5)*.097
		var y:=.115 if i==4 else .211
		var p:=Vector3(x,y,.117)
		b.box(p,Vector3(.071,.067,.019),"793729")
		b.box(p+FRONT*.007,Vector3(.063,.060,.014),"ffe3a3")
		b.box(p+FRONT*.012,Vector3(.052,.049,.01),"2e4356")
		var lamp:=at(house,"Light%d"%i,p+FRONT*.018)
		lamps.append(lamp)
		var lit=Shop.Builder.new(cache)
		lit.box(Vector3.ZERO,Vector3(.052,.049,.003),"ffe37c",Basis.IDENTITY,"glow")
		lit.halo(Vector3(0,0,.008),FRONT,.083,.074,"ffc758",.7)
		lit.finish(lamp,mats,[])
		b.box(p+FRONT*.022,Vector3(.005,.054,.005),CREAM)
		b.box(p+FRONT*.022,Vector3(.052,.005,.005),CREAM)
		b.box(p+Vector3(0,-.029,.015),Vector3(.079,.008,.031),"f8efe0")
		if i==4:
			door=at(house,"TinyShutter",p+Vector3(-.031,0,.028))
			var panel=Shop.Builder.new(cache)
			panel.box(Vector3(.031,0,0),Vector3(.062,.054,.005),EVERGREEN)
			for j in 4:panel.box(Vector3(.009+.015*j,0,.003),Vector3(.013,.049,.002),FIR)
			star(panel,Vector3(.03,0,.005),.017,BRASS)
			panel.ball(Vector3(.055,-.012,.006),Vector3.ONE*.009,BRASS)
			panel.finish(door,mats,[])
	b.finish(house,mats,[])
	dial=at(house,"Wind",Vector3(-.12,.443,-.021))
	b=Shop.Builder.new(cache)
	star(b,Vector3.ZERO,.054,BRASS)
	b.ball(Vector3(0,0,.017),Vector3.ONE*.015,"fff6be","glow",true)
	b.finish(dial,mats,[])
	trail=at(house,"ShootingStar")
	for j in 9:
		var glint:=at(trail,"Glint%d"%j)
		sparks.append(glint)
		b=Shop.Builder.new(cache)
		star(b,Vector3.ZERO,.031 if j==0 else (.013-j*.00096),DIAMOND,true)
		b.halo(Vector3(0,0,.004),FRONT,.069 if j==0 else .018,.069 if j==0 else .018,"ffb64a",.93)
		b.finish(glint,mats,[])
	show_box(0. if paper else 1.,0.,0.)

func _wrap()->void:
	parcel=at(self,"Parcel")
	bow=at(parcel,"GoldRibbon",Vector3(0,.495,0))
	var b=Shop.Builder.new(cache)
	b.box(Vector3(0,.235,0),Vector3(.595,.47,.33),"a41e2e")
	b.box(Vector3(0,.206,0),Vector3(.597,.407,.332),"c7323a")
	b.box(Vector3(0,.45,0),Vector3(.62,.09,.352),"de393e")
	for y:float in [.023,.415,.477]:
		b.box(Vector3(0,y,0),Vector3(.622 if y>.4 else .599,.007,.354 if y>.4 else .334),"f29453")
	for i in 7:
		for j in 5:
			if i==3 or j==2:continue
			var x:float=(i-3)*.084+(j%2)*.027
			var p:=Vector3(x,.06+j*.075,.168)
			if (i+j)%3==0:star(b,p,.019,"ffc473")
			else:
				for k in 3:
					var v:=Vector3.UP.rotated(FRONT,k*PI/3.)
					b.rod(p-v*.012,p+v*.012,.003,"ffdcb2")
	b.finish(parcel,mats,[])
	b=Shop.Builder.new(cache)
	b.box(Vector3(0,-.244,0),Vector3(.064,.496,.361),BRASS)
	b.box(Vector3(0,-.244,0),Vector3(.046,.497,.364),"ffdb78")
	b.box(Vector3(0,-.252,0),Vector3(.606,.06,.341),BRASS)
	b.box(Vector3(0,0,0),Vector3(.631,.01,.053),BRASS)
	for side:float in [-1.,1.]:
		var rot:=Basis(FRONT,.36*side)
		var center:=Vector3(side*.096,.056,0.)
		for i in 24:
			var angle:=i*TAU/24.
			var p0:=center+rot*Vector3(.111*cos(angle),.052*sin(angle),0)
			var p1:=center+rot*Vector3(.111*cos(angle+TAU/24.),.052*sin(angle+TAU/24.),0)
			b.box((p1+p0)*.5,Vector3(p0.distance_to(p1)+.002,.007,.064),"ffcb4e",Basis(FRONT,atan2(p1.y-p0.y,p1.x-p0.x)))
		b.box(Vector3(side*.126,.018,.08),Vector3(.273,.007,.046),BRASS,Basis(Vector3.UP,-.45*side))
	b.ball(Vector3(0,.035,.009),Vector3(.087,.074,.095),"ffbf44")
	b.box(Vector3(.13,-.122,.186),Vector3(.147,.082,.01),CREAM,Basis(FRONT,-.29))
	Shop._holly(b,Vector3(.132,-.114,.197),.77,Basis(FRONT,-.26))
	b.finish(bow,mats,[])

func show_box(opening:float,wind:float,last:float,soft:=false)->void:
	if parcel:
		parcel.visible=opening<1.
		var shrink:=maxf(.001,1.-smoothstep(.43,1.,opening))
		parcel.scale=Vector3(1.,shrink,1.)
		bow.visible=opening<.52
		bow.scale=Vector3.ONE*maxf(.001,1.-smoothstep(.22,.54,opening))
		bow.rotation.y=opening*2.6
		bow.position.y=.495+sin(opening*PI)*.077
	house.visible=opening>.1
	if not house.visible:return
	house.position.y=0. if soft else .084*sin(PI*opening)
	dial.rotation.z=-PI*smoothstep(.0,.53,wind)
	door.rotation.y=-1.96*smoothstep(0.,.49,last)
	for i in 5:lamps[i].visible=last>.21 if i==4 else wind>.17+.38*i
	trail.visible=last>.23 and last<3.3
	if trail.visible:
		for j in sparks.size():
			var k:=clampf((last-.26-.049*j)*.62,0.,1.)
			if soft:k=.72-j*.054
			sparks[j].position=Vector3(lerpf(-.295,.313,k),.347+.148*sin(k*PI),.15)
			sparks[j].rotation.z=k*1.32+j
			sparks[j].scale=Vector3.ONE*maxf(.001,smoothstep(0.,.17,k)*(1.-smoothstep(.85,1.,k)))
