extends Node3D

## 两处屋舍都按水平方向落柱，瓦垄沿实际坡面下行，屋脊和烟道各有实体截面。
const Kit=preload("res://mill_3d/kit.gd")
const OAK=Color("814324")
const LOG=Color("623425")
const CUT=Color("ac6332")
const DEEP=Color("3c2630")
const GOLD=Color("efb84e")
const MORTAR=Color("877262")
const IVORY=Color("ffdfaa")
const TEAL=Color("347177")
const FLASH=Color("495768")
var k=Kit.new()
var rng:=RandomNumberGenerator.new()
var mill:bool
var w:float
var d:float
var h:float
var chimney:Vector3
var _font:SystemFont


func build(is_mill:bool) -> void:
	mill=is_mill
	rng.seed=44371
	w=6.9 if mill else 4.45
	d=5.0 if mill else 3.6
	h=5.25 if mill else 4.94
	k.box(Vector3(0,h*.5,0),Vector3(w*2,h,d*2),Color("f1d5a7") if mill else Color("f4dfb7"))
	_foundation()
	_frame()
	_roof()
	_entry()
	_windows()
	if mill: _flour()
	else: _balcony()
	var house=k.bake(self)
	house.name="水磨坊" if mill else "织工家"


func _stone() -> Color:
	return [Color("af937b"),Color("b8a087"),Color("9c877b"),Color("c9ab8d"),Color("af947c")][rng.randi_range(0,4)]


func _foundation() -> void:
	var rows:=5 if mill else 2
	for i in rows:
		var y:=.153+.307*i
		for s: float in [-1.,1.]:
			var x:=-w-.07
			while x<w+.06:
				var end:=minf(w+.07,x+rng.randf_range(.52,.99))
				k.box(Vector3((x+end)*.5,y,s*(d+.032)),Vector3(end-x-.016,.294,rng.randf_range(.12,.205)),_stone())
				x=end
			var z:=-d
			while z<d-.01:
				var end:=minf(d,z+rng.randf_range(.49,1.02))
				k.box(Vector3(s*(w+.03),y,(z+end)*.5),Vector3(rng.randf_range(.11,.165),.294,end-z-.015),_stone())
				z=end
	k.box(Vector3(0,rows*.307/2,0),Vector3(2*w+.12,rows*.307,2*d+.12),MORTAR)
	for i in 3:
		var width:=1.13-i*.15
		var dx:=1.53-.11*i
		k.box(Vector3(0,.059+i*.12,d+.03+width/2),Vector3(dx*2,.12,width),Color("c7a984"))
		k.box(Vector3(0,.113+i*.12,d+.035+width/2),Vector3(dx*2+.055,.055,width+.045),Color("edce9f"))


func _frame() -> void:
	var bay:=w*.355
	for y: float in [2.67,h-.045]:
		k.box(Vector3(0,y,0),Vector3(w*2+.41,.23,d*2+.38),LOG)
		k.box(Vector3(0,y+.106,0),Vector3(w*2+.46,.067,d*2+.45),CUT)
	for side: float in [-1.,1.]:
		for x: float in [-w+.06,-bay,bay,w-.06]:
			k.box(Vector3(x,h*.5,side*d),Vector3(.245,h,.28),OAK)
			k.box(Vector3(x,.26,side*d),Vector3(.35,.52,.35),MORTAR)
			k.box(Vector3(x,.52,side*d),Vector3(.39,.11,.41),Color("c7ac8d"))
			for dir: float in [-1.,1.]:
				if absf(x)>.8*w and x*dir>0: continue
				for y: float in [h-.1,2.62]:
					k.beam(Vector3(x,y-.85,side*(d+.062)),Vector3(x+dir*.8,y,side*(d+.062)),.145,.133,OAK)
		for j in 3:
			var z:=(j-1)*d*.53
			k.box(Vector3(side*w,h*.5,z),Vector3(.23,h,.22),OAK)
			for dir: float in [-1.,1.]:
				k.beam(Vector3(w*side,h-.96,z),Vector3(w*side,h-.1,z+.85*dir),.17,.17,OAK)
		for sy: float in [1.99,3.98]:
			for j in 2:
				var z:=(j-.5)*d*.93
				if side>0 and mill and sy<3: continue
				_glass(Vector3(side*(w+.02),sy,z),.96,1.06,side*PI/2,false)


func _roof() -> void:
	if mill:
		_gable(Vector3(0,h,0),d+.54,w+.47,3.28,PI/2)
		# 前山墙与主坡相交，后端收进主屋。
		_gable(Vector3(0,h,3.08),2.68,2.85,2.98,0.)
		_round_window(Vector3(0,h+1.08,5.62),.62)
	else:
		_gable(Vector3(0,h,0),w+.57,d+.64,2.96,0.)
		_round_window(Vector3(0,h+1.03,d+.33),.53)
		_flue()


func _gable(center:Vector3,run:float,half:float,rise:float,heading:float,tiles:=Color.TRANSPARENT) -> void:
	var frame:=Basis(Vector3.UP,heading)
	var x:=frame.x
	var y:=Vector3.UP
	var z:=frame.z
	var tip:=center+y*rise
	var lip:=.37
	for s: float in [-1.,1.]:
		var at:=center+z*(s*(half-lip))
		var end:=at+y*rise
		k.tri(at-x*run,end,at+x*run,IVORY)
		k.box(at,Vector3(2*run,.19,.21),LOG,frame)
		for j: int in [-2,-1,0,1,2]:
			var b:=at+x*(j*run*.302)
			k.beam(b,b+y*(rise*(1.-.302*absf(j))),.141,.141,OAK)
		for m: float in [-1.,1.]:
			var e:=at+x*m*run
			k.beam(e+z*s*.125,end+z*s*.125,.265,.265,LOG)
			k.beam(e+z*s*.218,end+z*s*.218,.123,.123,CUT)
			k.beam(at+x*m*run*.66,at+x*m*run*.28+y*rise*.72,.16,.16,OAK)
			k.cylinder(e+z*s*.16+y*.09-x*m*.25,e+z*s*.29+y*.09-x*m*.25,.044,GOLD)
	for s: float in [-1.,1.]:
		var descent:=x*s*run-y*rise
		var axis:=descent.normalized()
		var up:=(y*run+x*s*rise).normalized()
		var eave:=tip+descent
		var tile_basis:=Basis(z*-s,up,axis)
		k.box(tip+descent*.5-up*.065,Vector3(half*2,.17,descent.length()),LOG,tile_basis)
		k.beam(eave-z*half,eave+z*half,.22,.23,OAK)
		var rows:=ceili(descent.length()/(.41 if tiles.a==0 else .53))
		var length:=descent.length()/rows
		var cols:=ceili(half*2/(.48 if tiles.a==0 else .62))
		var width:=half*2/cols
		for j in rows:
			var start:=tip+axis*(j*length)
			for i in range(-j%2,cols):
				var a:=maxf(-half,-half+(i+j%2*.5)*width)
				var b:=minf(half,-half+(i+1+j%2*.5)*width)
				var tint:=Color("c05b38") if mill else Color("426887")
				var glaze:=Color("f69854") if mill else Color("89acb8")
				if tiles.a>0:
					tint=tiles
					glaze=tiles.lerp(IVORY,.52)
				tint=tint.lerp(glaze,rng.randf_range(.0,.38))
				tint=tint.darkened(rng.randf_range(0,.15))
				var foot:=start+axis*(length+rng.randf_range(.036,.068))+up*(.094+rng.randf_range(-.006,.006))
				var top:=start+up*.029
				var v:=up*.057
				var mid:=(a+b)*.5
				# 瓦心微拱，前唇压在下一排瓦背上。
				for u in [[a,mid,0.,1.],[mid,b,1.,0.]]:
					var c:Vector3=z*u[0]+up*u[2]*.033
					var f:Vector3=z*u[1]+up*u[3]*.033
					k.quad(top+c,top+f,foot+f,foot+c,tint)
					k.quad(foot+c,foot+f,foot+f-v,foot+c-v,tint.darkened(.19))
				if a==-half or b==half:
					var cap:=z*(a if a==-half else b)
					k.quad(top+cap,foot+cap,foot+cap-v,top+cap-v,tint.darkened(.1))
	var trim:=Color("aa4529") if mill else Color("305068")
	if tiles.a>0: trim=tiles.darkened(.18)
	var count:=ceili(2.*half/.5)
	for i in count:
		var a:=tip+z*half*(i*2./count-1.)+y*.025
		k.cylinder(a,a+z*(2.*half/count+.015),.165,trim.lightened(.04*(i%3)),10,.146)
	var crown:=tip+z*(half+.04)
	k.cylinder(crown,crown+y*.45,.053,LOG)
	k.ball(crown+y*.47,Vector3(.095,.2,.095),GOLD)
	k.ball(crown,Vector3(.112,.112,.068),GOLD)


func _flue() -> void:
	# 贯穿斜屋面。压边顺瓦垄倾斜，砖墙竖直，顶上空出真正的烟道口。
	var slope:=2.96/(w+.57)
	var x:=2.82
	var p:=Vector3(x,h+2.96-slope*x,-.61)
	var seat:=Basis(Vector3.BACK,-atan(slope))
	k.box(p+Vector3.UP*.142,Vector3(1.59,.12,1.19),FLASH,seat)
	k.box(p+Vector3.UP*.217,Vector3(1.42,.09,1.04),Color("6d7b8a"),seat)
	k.box(p+Vector3.UP*.849,Vector3(.876,2.7,.797),MORTAR)
	var brick:=[Color("b76444"),Color("aa5639"),Color("c47955"),Color("95513b")]
	for i in 13:
		var origin:=p+Vector3.UP*(-.38+i*.20)
		for s: float in [-1.,1.]:
			for j in 2:
				var q:=origin+Vector3(.445*(j-.5),0,s*.406)
				if i%2: q=origin+Vector3(s*.45,0,.406*(j-.5))
				k.box(q,Vector3(.43,.182,.07) if i%2==0 else Vector3(.07,.182,.392),brick[rng.randi()%4])
			k.box(origin+Vector3(s*.442,0,0) if i%2==0 else origin+Vector3(0,0,.403*s),
				Vector3(.07,.182,.8) if i%2==0 else Vector3(.89,.182,.07),brick[rng.randi()%4])
	chimney=p+Vector3.UP*2.38
	for row in 2:
		var top:=chimney-Vector3.UP*.179*(1-row)
		var span:=.62 if row else .54
		var c:=Color("e4be90") if row else Color("81432b")
		for s: float in [-1.,1.]:
			k.box(top+Vector3(s*(span-.115),0,0),Vector3(.23,.177,2*span-.06),c)
			k.box(top+Vector3(0,0,s*(span-.145)),Vector3(2*span-.46,.177,.23),c)
	k.box(chimney-Vector3.UP*.144,Vector3(.82,.04,.82),Color("241c22"))

func _round_window(p:Vector3,r:float) -> void:
	for ring in [[1.12,.025,LOG],[1.,.06,CUT],[.84,.09,TEAL]]:
		k.cylinder(p,p+Vector3.BACK*ring[1],r*ring[0],ring[2],24)
	for j: float in [-1.,0.,1.]:
		var a:=p+Vector3(r*j*.38,0,.11)
		var v:=Vector3.UP*r*(.84 if j==0 else .75)
		k.beam(a-v,a+v,.05,.055,GOLD)
	k.box(p+Vector3.BACK*.114,Vector3(r*1.84,.062,.07),CUT)


func _glass(p:Vector3,width:float,height:float,heading:float,flowers:bool) -> void:
	var frame:=Basis(Vector3.UP,heading)
	var x:=frame.x
	var y:=frame.y
	var z:=frame.z
	k.box(p+z*.015,Vector3(width+.21,height+.22,.13),LOG,frame)
	k.box(p+z*.091,Vector3(width,height,.067),TEAL,frame)
	for u: float in [-1.,1.]:
		for v: float in [-1.,1.]:
			k.box(p+x*width*.24*u+y*height*.23*v+z*.127,Vector3(width*.41,height*.392,.018),
				Color("568d9444") if u==v else Color("427c8928"),frame)
		k.box(p+x*(width*.5+.03)*u+z*.125,Vector3(.089,height+.16,.112),CUT,frame)
		k.box(p+y*(height*.5+.03)*u+z*.142,Vector3(width+.37,.115,.204),CUT,frame)
	k.box(p+z*.144,Vector3(.061,height,.056),Color("dda358"),frame)
	k.box(p+z*.144,Vector3(width,.06,.059),Color("dda358"),frame)
	if flowers: _planter(p+Vector3(0,-height*.5-.058,.27),width+.22)


func _planter(p:Vector3,width:float) -> void:
	k.box(p,Vector3(width,.237,.36),OAK)
	k.box(p+Vector3.UP*.09,Vector3(width+.035,.07,.38),CUT)
	for s: float in [-.39,.39]:
		k.box(p+Vector3(s*width,0,0),Vector3(.068,.245,.375),FLASH)
	for i in int(17*width):
		var pt:=p+Vector3(rng.randf_range(-width*.49,width*.49),rng.randf_range(.147,.304),rng.randf_range(-.145,.145))
		k.ball(pt,Vector3(.12,.115,.125),Color("498144").lerp(Color("a5b842"),rng.randf()),6)
		if i%2:
			var q:=pt+Vector3(.01,.077,.074)
			var ink:Color=[Color("f69767"),Color("f05637"),Color("ffc448"),Color("fff8da")][i%7%4]
			for j in 4:
				var a:=j*PI*.5
				k.ball(q+Vector3(cos(a),sin(a),.12)*.051,Vector3(.049,.048,.045),ink,5)
			k.ball(q+Vector3.BACK*.035,Vector3.ONE*.039,GOLD,6)


func _windows() -> void:
	if mill:
		for x: float in [-4.65,4.65]:
			_glass(Vector3(x,1.56,d+.14),1.61,1.12,0,x<0)
			for s: float in [-1.,1.]:
				var at:=Vector3(x+s*1.18,1.56,d+.146)
				k.box(at,Vector3(.46,1.34,.135),TEAL)
				k.beam(at+Vector3(-.21,-.49,.09),at+Vector3(.21,.49,.09),.084,.085,Color("3e5654"))
		_glass(Vector3(0,3.93,d+.02),1.51,1.45,0,true)
	else:
		for x: float in [-2.81,2.81]:
			_glass(Vector3(x,1.56,d+.025),1.38,1.32,0,true)
		for x: float in [-2.81,0.,2.81]:
			_glass(Vector3(x,3.85,d+.025),1.13,1.31,0,false)
	for x in [-w*.6,0.,w*.6]:
		_glass(Vector3(x,3.86,-d-.032),1.13,1.17,PI,false)


func _entry(title:="",paint:=Color.TRANSPARENT) -> void:
	var p:=Vector3(0,0,d+.202)
	k.box(p+Vector3.UP*1.32,Vector3(1.99,2.11,.199),DEEP)
	for i in 10:
		var x:=(i-4.5)*.158
		var wood:=Color("a45527") if mill else Color("4c8171")
		if paint.a>0: wood=paint
		k.box(p+Vector3(x,1.35,.116),Vector3(.153,1.995,.067),wood.darkened(rng.randf()*.17))
	for s: float in [-1.,1.]:
		var at:=p+Vector3(.924*s,1.36,.115)
		k.box(at,Vector3(.19,2.2,.244),OAK)
		k.box(at-Vector3.UP*.89,Vector3(.265,.46,.312),Color("bc9979"))
		k.box(at-Vector3.UP*.647,Vector3(.315,.102,.342),Color("dfba88"))
		var lite:=p+Vector3(s*.354,1.907,.173)
		var turn:=Basis(Vector3.BACK,PI*.25)
		k.box(lite,Vector3(.448,.448,.081),CUT,turn)
		k.box(lite+Vector3.BACK*.046,Vector3(.33,.33,.04),TEAL,turn)
		for j: float in [-1.,1.]:
			var a:=p+Vector3(s*.58,1.18+j*.38,.179)
			k.box(a,Vector3(.39,.087,.042),FLASH)
			k.ball(a+Vector3(-s*.147,0,.032),Vector3.ONE*.041,GOLD)
	var handle:=p+Vector3(.532,1.176,.21)
	k.ball(handle,Vector3.ONE*.107,GOLD)
	# 墙牌在门楣上，底板和字同向，侧看不会转向镜头。
	var center:=p+Vector3(0,2.625,.32) if mill or title!="" else p+Vector3(0,2.554,1.23)
	_plaque(center,title if title!="" else ("水磨坊" if mill else "织工家"))
	_lamp(p+Vector3(1.36,1.878,.212))


func _plaque(center:Vector3,title:String) -> void:
	var width:=maxf(2.67,title.length()*.423+.68)
	k.box(center,Vector3(width,.65,.219),CUT)
	k.box(center+Vector3.BACK*.057,Vector3(width-.1,.55,.159),LOG)
	for s: float in [-1.,1.]:
		k.ball(center+Vector3(s*(width*.5-.19),0,.15),Vector3.ONE*.056,GOLD)
	var sign:=Label3D.new()
	if not _font:
		_font=SystemFont.new()
		_font.font_names=["Microsoft YaHei","PingFang SC","Noto Sans CJK SC"]
		_font.font_weight=700
	sign.font=_font
	sign.font_size=88
	sign.pixel_size=.00472
	sign.outline_size=4
	sign.modulate=Color("ffecac")
	sign.outline_modulate=LOG
	sign.text=title
	sign.position=center+Vector3.BACK*.154
	add_child(sign)


func _lamp(lamp:Vector3) -> void:
	k.box(lamp+Vector3(0,.369,-.1),Vector3(.09,.083,.554),LOG)
	k.cylinder(lamp+Vector3.UP*.17,lamp+Vector3.UP*.39,.037,FLASH)
	k.cylinder(lamp-Vector3.UP*.192,lamp+Vector3.UP*.171,.138,Color("ffcd5800"),8,.19)
	for s: float in [-1.,1.]:
		k.cylinder(lamp+Vector3.UP*(.185*s-.055),lamp+Vector3.UP*(.185*s+.05),.23 if s>0 else .094,LOG,8,.088 if s>0 else .193)
	for i in 4:
		var v:=Vector3(cos(PI*.5*i),0,sin(PI*.5*i))
		k.cylinder(lamp+v*.145-Vector3.UP*.159,lamp+v*.19+Vector3.UP*.16,.014,LOG,6)


func _flour() -> void:
	var hatch:=Vector3(-4.6,3.925,d+.06)
	k.box(hatch,Vector3(2.59,2.01,.192),DEEP)
	k.box(hatch+Vector3(0,-1.01,.26),Vector3(2.9,.164,.884),CUT)
	for s: float in [-1.,1.]:
		var shutter:=hatch+Vector3(1.73*s,0,.105)
		for j in 4:
			k.box(shutter+Vector3((j-1.5)*.209,0,0),Vector3(.201,1.96,.119),CUT)
		k.beam(shutter+Vector3(-.38*s,-.805,.064),shutter+Vector3(.38*s,.805,.064),.128,.083,OAK)
		_sack(hatch+Vector3(.37*s,-.93,.22),.85)
	var hoist:=hatch+Vector3(0,1.057,1.375)
	k.box(hoist-Vector3.BACK*.82,Vector3(.188,.197,1.94),OAK)
	k.beam(hatch+Vector3(0,.24,0),hoist-Vector3.BACK*.29,.114,.114,LOG)
	k.cylinder(hoist-Vector3(.164,.198,0),hoist+Vector3(.164,-.198,0),.209,LOG)
	k.cylinder(hoist+Vector3(.166,-.198,0),hoist+Vector3(.192,-.198,0),.118,GOLD)
	var end:=Vector3(hoist.x,1.1,hoist.z+.13)
	k.cylinder(hoist+Vector3(0,-.19,.13),end,.029,Color("e1ae62"))
	k.ball(end,Vector3(.063,.106,.072),FLASH)
	var v:=Vector3(4.54,3.91,d+.071)
	k.box(v,Vector3(2.36,1.67,.156),DEEP)
	for i in 7:
		k.box(v+Vector3(0,i*.225-.66,.118),Vector3(2.27,.091,.23),CUT,Basis(Vector3.RIGHT,.45))
	for s: float in [-1.,1.]:
		k.box(v+Vector3(1.145*s,0,.123),Vector3(.141,1.79,.177),OAK)
	for a in [[-5.35,.59,1.08],[-4.43,.49,.96],[-4.97,1.19,.84],[3.54,.57,.91],[4.38,.57,1.04]]:
		_sack(Vector3(a[0],.01,d+a[1]),a[2])
	_barrel(Vector3(5.5,0,d+.69))
	_barrel(Vector3(-3.42,0,d+.48))


func _sack(p:Vector3,f:float) -> void:
	var linen:=Color("e4b87c")
	k.ball(p+Vector3.UP*.425*f,Vector3(.39,.51,.356)*f,linen,12)
	k.cylinder(p+Vector3.UP*.765*f,p+Vector3.UP*.958*f,.072*f,linen,9,.176*f)
	k.cylinder(p+Vector3.UP*.813*f,p+Vector3.UP*.861*f,.137*f,OAK)
	var stamp:=p+Vector3(0,.456,.353)*f
	k.beam(stamp-Vector3.UP*.151*f,stamp+Vector3.UP*.171*f,.021,.024,OAK)
	for s: float in [-1.,1.]:
		for i in 3:
			var at:=stamp+Vector3.UP*(i*.071-.051)*f
			k.beam(at,at+Vector3(s*.078,.083,-.01)*f,.044,.02,CUT)


func _barrel(p:Vector3) -> void:
	k.cylinder(p,p+Vector3.UP*.508,.394,CUT,14,.45)
	k.cylinder(p+Vector3.UP*.508,p+Vector3.UP*1.036,.45,CUT,14,.4)
	for y: float in [.106,.493,.915]:
		k.cylinder(p+Vector3.UP*y,p+Vector3.UP*(y+.088),.46 if y==.493 else .429,FLASH,14)


func _balcony() -> void:
	var at:=Vector3(0,2.57,d+.64)
	k.box(at,Vector3(2*w+.22,.202,1.27),LOG)
	k.box(at+Vector3(0,.098,0),Vector3(2*w+.22,.084,1.29),CUT)
	for i in 21:
		var x:=(i-10)*w/10.
		var base:=at+Vector3(x,0,.56)
		var width:=.146 if i%5==0 else .077
		k.box(base+Vector3.UP*.543,Vector3(width,.843,width),OAK)
		if i%5==0:
			k.box(base+Vector3.UP*.98,Vector3(.19,.187,.19),CUT)
			k.beam(base-Vector3(.0,.087,.16),base-Vector3(0,.897,1.15),.176,.176,OAK)
	k.box(at+Vector3(0,.93,.56),Vector3(2*w+.17,.128,.19),CUT)
	for s: float in [-1.,1.]:
		k.box(at+Vector3(w*s,.93,-.039),Vector3(.148,.126,1.313),CUT)
		for j in 3:
			k.box(at+Vector3(w*s,.536,-.39+j*.339),Vector3(.075,.763,.075),OAK)
		_planter(at+Vector3(w*.743*s,.823,.783),1.84)
	for i in 5:
		var x:=(i-2)*.779
		var p:=at+Vector3(x,.978,.59)
		var tint:Color=[Color("fff1ce"),Color("b45638"),TEAL,IVORY,Color("687492")][i]
		var length:=.49+.187*(i%2)
		k.box(p,Vector3(.596,.042,.222),tint)
		for j in 6:
			var v:=p+Vector3((j-2.5)*.1,-length*.5,.115+.015*sin(j*2.))
			k.box(v,Vector3(.103,length,.029),tint.darkened(.039*(j%2)))
			k.box(v+Vector3(0,-length*.36,.016),Vector3(.103,.051,.01),GOLD)
