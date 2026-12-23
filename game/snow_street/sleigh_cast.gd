extends RefCounted
## 月光里的雪橇。坐标均以静止姿态标注，关节只在合批时减去轴心。
const Shop = preload("res://snow_street/fitting_room.gd")
const GOLD := "f7b54e"
const LIT := "ffe797"
const BRONZE := "b96333"
const WOOL := "fff5dd"
const SHADE := "efd5b8"
const RED := "db303e"
const WINE := "8b1934"
const PINE := "156056"
const INK := "311e2a"
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const SIDES := [-1., 1.]

static func _joint(root:Node3D, label:String, pivot:Vector3)->Node3D:
	var part := Node3D.new()
	part.name = label
	part.position = pivot
	root.add_child(part)
	return part

class Kit:
	var b := Shop.Builder.new({})
	var origin := Vector3.ZERO
	var r := Basis.IDENTITY

	func p(x:float,y:float,z:float)->Vector3:
		return origin + r * Vector3(x,y,z)

	func bead(v:Vector3,d:Vector3,c:String,roll:=0.,glow:=false)->void:
		b.ball(v,d,c,"glow" if glow else "solid",d.length()<.245,r*Basis(Z,roll))

	func dot(v:Vector3,d:float,c:String,glow:=false)->void:
		bead(v,Vector3.ONE*d,c,0.,glow)

	func ring(v:Vector3,d:float,w:float,c:String,axis:=UP)->void:
		b.torus(v,d,w,c,r*Basis(Quaternion(UP,axis.normalized())))

	# 共用平滑截面。法线随曲面弯折，边角也有连续的亮边。
	func strips(rows:Array,c:String)->void:
		var n:int = rows[0].size()
		var col := Color(c)
		var last := PackedVector3Array()
		for i in rows.size():
			var row:PackedVector3Array = rows[i]
			var before:PackedVector3Array = rows[maxi(i-1,0)]
			var after:PackedVector3Array = rows[mini(i+1,rows.size()-1)]
			var normals := PackedVector3Array()
			for j in n:
				var crosswise := row[(j+1)%n]-row[j-1]
				normals.append((after[j]-before[j]).cross(crosswise).normalized())
			if i>0:
				for j in n:
					b.tri_auto(before[j-1],before[j],row[j],last[j-1],last[j],normals[j],col)
					b.tri_auto(before[j-1],row[j],row[j-1],last[j-1],normals[j],normals[j-1],col)
			last=normals

	# 从下向上放置椭圆截面，每项为中心 x,y,z 和 x,z 半径。
	func shape(lines:Array,c:String,n:=24)->void:
		var rows := []
		for line in lines:
			var row := PackedVector3Array()
			for j in n:
				var a := TAU*j/n
				row.append(p(line[0]+cos(a)*line[3],line[1],line[2]+sin(a)*line[4]))
			rows.append(row)
		strips(rows,c)

	# 沿样条平移圆截面，避免弯钩和枝杈在拐弯处扭转。
	func cord(points:Array,d:float,c:String,steps:=4,n:=8)->void:
		var path := PackedVector3Array()
		for i in points.size()-1:
			var a:Vector3=points[i]
			for j in steps:
				path.append(a.cubic_interpolate(points[i+1],points[maxi(0,i-1)],points[mini(i+2,points.size()-1)],float(j)/steps))
		path.append(points[-1])
		var rows := []
		var u := r.z
		for i in path.size():
			var tangent := (path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)]).normalized()
			if absf(tangent.dot(u))>.98:
				u = r.y if absf(tangent.dot(r.y))<.9 else r.x
			var v := u.cross(tangent).normalized()
			u = tangent.cross(v)
			var row := PackedVector3Array()
			for j in n:
				var a := TAU*j/n
				row.append(path[i]+(u*cos(a)+v*sin(a))*d*.5)
			rows.append(row)
		strips(rows,c)

	func puff(center:Vector3,d:float)->void:
		dot(center,d*.93,WOOL)
		for j in 7:
			var a := TAU*j/7.
			dot(center+d*.29*(r.x*cos(a)+UP*sin(a)+r.z*.22*sin(3*a)),d*.47,WOOL)

	func sparkle(center:Vector3,d:float)->void:
		for i in 4:
			var a := PI*.25*i
			bead(center,Vector3(.12,1. if i%2==0 else .68,.10)*d,LIT,a)
		dot(center,.24*d,WOOL,true)

static func driver(root:Node3D,mats:Dictionary)->void:
	var k := Kit.new()
	_hull(k)
	_luggage(k)
	_coat(k)
	_sleeve(k,-1.)
	k.b.finish(root,mats,[])
	_joint(root,"Reins",Vector3(.64,1.035,-.27))
	var head := _joint(root,"Head",Vector3(.10,1.22,0))
	k = Kit.new()
	k.origin = Vector3(.10,1.49,0)-head.position
	k.r = Basis(UP,.75)
	_santa(k)
	k.b.finish(head,mats,[])
	var arm := _joint(root,"Arm",Vector3(.03,1.03,.30))
	k = Kit.new()
	k.origin = -arm.position
	_sleeve(k,1.)
	k.b.finish(arm,mats,[])
	_joint(arm,"Palm",k.p(.61,1.02,.49))

static func _hull(k:Kit)->void:
	# 漆木舷板与内衬沿同一条船沿弯曲，首尾金边跨过两侧。
	var edge := [[-1.03,.93],[-.93,.855],[-.75,.68],[-.49,.57],[-.17,.529],[.26,.538],[.52,.605],[.72,.76],[.85,.805],[.94,.762]]
	k.b.box(k.p(-.015,.258,0),Vector3(1.49,.103,.83),WINE)
	k.b.box(k.p(-.035,.351,0),Vector3(1.40,.11,.81),"7e3439")
	k.b.box(k.p(-.887,.57,0),Vector3(.108,.76,.83),"ad213a",Basis(Z,.39))
	k.b.box(k.p(.777,.505,0),Vector3(.103,.57,.83),RED,Basis(Z,-.40))
	for s:float in SIDES:
		var z := .42*s
		var rail := []
		var low := []
		var stripe := []
		for i in edge.size():
			var x:float=edge[i][0]
			var y:float=edge[i][1]
			var base := lerpf(-.756,.736,(x+1.03)/1.97)
			rail.append(k.p(x,y,z))
			low.append(k.p(base,.235,z))
			stripe.append(k.p(lerpf(x,base,.15),lerpf(y,.235,.15),z+s*.04))
			if i==0: continue
			for side:float in SIDES:
				var face := Z*s*side
				var shift := face*.04
				k.b.quad(low[i-1]+shift,low[i]+shift,rail[i]+shift,rail[i-1]+shift,face,RED if side>0 else WINE)
		k.cord(rail,.097,BRONZE)
		k.cord(rail.map(func(v):return v+UP*.017),.091,GOLD)
		k.cord(stripe,.016,LIT)
		k.cord([k.p(-.76,.234,z),k.p(.75,.234,z)],.088,GOLD)
		k.cord([k.p(-.77,.28,z+s*.04),k.p(.757,.28,z+s*.04)],.013,BRONZE)
		for a:float in SIDES:
			var q := z+s*.046
			k.cord([k.p(a*.105,.39,q),k.p(a*.305,.365,q),k.p(a*.514,.433,q),k.p(a*.64,.55,q),k.p(a*.70,.485,q),k.p(a*.632,.457,q)],.021,GOLD)
			k.dot(k.p(a*.632,.457,q),.038,LIT)
			for i in 3:
				k.b.ball(k.p(a*(.26+.073*i),.438+i*.013,q),Vector3(.062,.025,.018),GOLD,"solid",true,Basis(Z,-a*.55))
			k.b.rod(k.p(.54*a,.038,z),k.p(.389*a,.24,z),.074,BRONZE)
			k.b.rod(k.p(.54*a,.038,z),k.p(.637*a,.24,z),.061,GOLD)
		k.sparkle(k.p(0,.386,z+s*.052),.164)
		var blade := [k.p(-.917,.233,z),k.p(-1.05,.306,z),k.p(-1.087,.157,z),k.p(-.922,.055,z),k.p(-.63,.039,z),k.p(.52,.039,z),k.p(.848,.072,z),k.p(1.056,.221,z),k.p(1.086,.40,z),k.p(.996,.472,z),k.p(.926,.383,z),k.p(.987,.332,z)]
		k.cord(blade,.071,GOLD,6,12)
		k.cord(blade.map(func(v):return v+Z*s*.031),.014,LIT,6)
		for tip in [blade[0],blade[-1]]: k.dot(tip,.093,GOLD)
	for point in [edge[0],edge[-1]]:
		var v := k.p(point[0],point[1],0)
		k.b.rod(v-Z*.42,v+Z*.42,.115,GOLD)
		for s:float in SIDES: k.dot(v+Z*s*.421,.127,LIT)
	k.b.ball(k.p(-.27,.692,0),Vector3(.19,.74,.748),PINE,"solid",false,Basis(Z,.23))
	k.b.ball(k.p(.005,.473,0),Vector3(.931,.206,.816),"338566")

static func _luggage(k:Kit)->void:
	k.shape([[-.595,.42,-.062,.01,.01],[-.605,.505,-.062,.258,.285],[-.65,.72,-.062,.313,.331],[-.649,.89,-.064,.295,.295],[-.65,1.015,-.07,.224,.225],[-.718,1.106,-.09,.098,.091],[-.758,1.218,-.102,.18,.166],[-.756,1.231,-.102,.001,.001]],"a43646")
	for i in 9:
		var a := TAU*i/9.
		k.b.ball(k.p(-.763+.128*cos(a),1.20,-.1+.117*sin(a)),Vector3(.174,.102,.081),"ca4350","solid",true,Basis(UP,-a)*Basis(Z,.65))
	k.ring(k.p(-.715,1.109,-.09),.249,.049,GOLD)
	k.ring(k.p(-.715,1.13,-.09),.245,.021,LIT)
	for s:float in SIDES:
		var tip := k.p(-.758+.066*s,.933+s*.033,.19)
		k.cord([k.p(-.715,1.12,.01),k.p(-.758+.05*s,1.045,.131),tip],.022,GOLD)
		k.dot(tip,.058,LIT)
	# 彩纸和丝带按盒子局部轴包住四面。
	for gift in [[-.815,.835,.265,.275,"218c83","ffe49a",.19],[-.53,.711,.272,.228,"f59854","ffefb5",-.12],[-.454,.937,.228,.19,"5178a8","ffe5cc",-.17],[-.861,.877,-.266,.246,"dd9163","7b2443",.26]]:
		var v:=k.p(gift[0],gift[1],gift[2])
		var d:float=gift[3]
		var t:=Basis(Z,gift[6])
		k.b.box(v,Vector3.ONE*d,gift[4],t)
		k.b.box(v+t.y*d*.401,Vector3(1.055,.218,1.055)*d,gift[4],t)
		k.b.box(v,Vector3(.162,1.031,1.066)*d,gift[5],t)
		k.b.box(v,Vector3(1.066,1.032,.162)*d,gift[5],t)
		for s:float in SIDES:
			k.b.ball(v+t*Vector3(.141*s,.568,0)*d,Vector3(.36,.14,.17)*d,gift[5],"solid",true,t*Basis(Z,.345*s))
		k.dot(v+t.y*d*.567,.175*d,gift[5])

static func _coat(k:Kit)->void:
	for s:float in SIDES:
		k.b.ball(k.p(.362,.574,s*.182),Vector3(.536,.25,.302),WINE)
		k.b.ball(k.p(.593,.498,s*.182),Vector3(.255,.35,.232),INK)
		k.b.ball(k.p(.038,1.025,.27*s),Vector3(.29,.285,.258),RED)
	k.shape([[.075,.492,0,.03,.03],[.075,.531,0,.31,.295],[.075,.592,0,.405,.372],[.075,.706,0,.432,.39],[.075,.842,0,.412,.374],[.061,.943,0,.369,.346],[.047,1.061,0,.316,.292],[.05,1.15,0,.254,.242],[.086,1.222,0,.122,.154]],RED)
	k.shape([[.075,.702,0,.438,.397],[.075,.767,0,.437,.395],[.075,.816,0,.428,.39]],"552337")
	k.b.box(k.p(.513,.757,0),Vector3(.042,.132,.187),GOLD)
	k.b.box(k.p(.536,.757,0),Vector3(.012,.073,.124),INK)
	k.b.box(k.p(.548,.757,.028),Vector3(.017,.017,.085),LIT)
	for i in 18:
		var a := TAU*i/18.
		k.b.ball(k.p(.072+.371*cos(a),.598,.344*sin(a)),Vector3(.14,.12,.19),WOOL,"solid",true,Basis(UP,-a))
	k.b.ball(k.p(.12,1.145,0),Vector3(.616,.19,.605),SHADE)
	for i in 2:
		k.dot(k.p(.471-i*.039,.886+.079*i,.019),.074,GOLD)

static func _sleeve(k:Kit,s:float)->void:
	var near := s>0
	var hand := k.p(.61,1.02,.49) if near else k.p(.64,1.035,-.27)
	var elbow := k.p(.24,.873,.418 if near else -.337)
	var shoulder := k.p(.032,1.033,s*.284)
	var axis := (hand-elbow).normalized()
	var wrist := hand-axis*.154
	var t := Basis(Quaternion(X,axis))
	k.cord([shoulder,elbow,elbow.lerp(wrist,.57),wrist],.244,RED,6,16)
	k.dot(shoulder,.265,RED)
	k.b.ball(wrist,Vector3(.136,.296,.294),WOOL,"solid",false,t)
	for i in 10:
		var a := TAU*i/10.
		k.dot(wrist+t*Vector3(0,.105*cos(a),.105*sin(a)),.103,WOOL)
	k.ring(wrist+axis*.061,.224,.027,GOLD,axis)
	k.b.ball(hand,Vector3(.307,.231,.208),PINE,"solid",false,t)
	k.b.ball(hand+t*Vector3(-.031,.095,-s*.047),Vector3(.172,.111,.119),"25816a","solid",false,t*Basis(Z,.54))
	k.sparkle(hand+t*Vector3(.021,0,.099*s),.103)
	k.ring(hand-axis*.075,.209,.012,"53a48b",axis)

static func _santa(k:Kit)->void:
	# 面部朝局部 +Z，眼镜下移，眼睛能越过镜框看向窗台。
	k.bead(k.p(0,.023,-.051),Vector3(.822,.734,.694),SHADE)
	k.bead(k.p(0,.012,.031),Vector3(.772,.697,.651),"ffbb89")
	k.bead(k.p(0,-.213,.108),Vector3(.795,.485,.564),WOOL)
	for s:float in SIDES:
		k.bead(k.p(s*.365,-.011,.046),Vector3(.127,.168,.109),"ffab83")
		k.bead(k.p(s*.382,-.015,.083),Vector3(.068,.105,.067),"e77465")
		for i in 4:
			var u := i/3.
			k.bead(k.p(s*(.34-.277*u*u),-.095-u*.271,.123+.145*u),Vector3(.178,.217,.238),WOOL,.33*s)
		k.bead(k.p(s*.234,-.049,.269),Vector3(.183,.111,.095),"ff806c",s*.16)
		for i in 3:
			k.dot(k.p(s*(.212+.022*i),-.059+.014*(i%2),.315-.005*i),.012,"ffd1a3")
		var eye := k.p(s*.132,.059,.335)
		k.bead(eye,Vector3(.07,.087,.046),INK)
		k.bead(eye+k.r*Vector3(.002,-.021,.014),Vector3(.041,.029,.014),"944539")
		k.dot(eye+k.r*Vector3(-.009,.015,.021),.021,"fffaf1",true)
		k.bead(k.p(s*.145,.139,.302),Vector3(.154,.064,.067),WOOL,-s*.256)
		k.bead(k.p(s*.091,.154,.314),Vector3(.069,.048,.064),WOOL)
		var lens := k.p(s*.146,-.048,.373)
		k.ring(lens,.185,.013,"e99736",Vector3(s*.22,0,1))
		k.cord([lens+k.r*Vector3(s*.087,.003,-.021),k.p(s*.323,-.02,.254),k.p(s*.377,.034,.097)],.013,GOLD)
		k.dot(lens+k.r*Vector3(-.059,-.056,.014*s),.017,LIT,true)
		k.dot(lens+k.r*Vector3(.063,.061,-.014*s),.015,LIT,true)
	k.cord([k.p(-.063,-.042,.393),k.p(0,-.024,.426),k.p(.063,-.042,.393)],.015,GOLD)
	k.bead(k.p(0,-.174,.391),Vector3(.143,.134,.07),"631d31")
	k.bead(k.p(0,-.208,.419),Vector3(.089,.05,.022),"ff807e")
	for s:float in SIDES:
		k.bead(k.p(.099*s,-.118,.387),Vector3(.243,.115,.125),"fff9e8",-.34*s)
		k.bead(k.p(.173*s,-.133,.358),Vector3(.123,.08,.092),WOOL,.24*s)
	k.bead(k.p(0,-.05,.412),Vector3(.169,.132,.139),"fa7860")
	k.bead(k.p(-.021,-.023,.475),Vector3(.041,.018,.01),"ffcc98")
	# 帽冠向后倒下，绒球悬于礼物袋上方。
	k.shape([[0,.18,0,.365,.335],[0,.281,0,.397,.357],[-.021,.422,-.028,.367,.322],[-.056,.554,-.067,.327,.278],[-.13,.651,-.107,.271,.213],[-.212,.715,-.144,.215,.166],[-.278,.756,-.194,.139,.113],[-.313,.772,-.221,.036,.043],[-.317,.773,-.222,.001,.001]],RED,32)
	k.b.ball(k.p(-.411,.562,-.291),Vector3(.244,.461,.245),RED,"solid",false,k.r*Basis(Z,-.52))
	k.puff(k.p(-.531,.372,-.364),.239)
	k.ring(k.p(0,.252,0),.87,.149,WOOL)
	for i in 22:
		var a := TAU*i/22.
		k.b.ball(k.p(.373*cos(a),.251+.008*sin(3*a),.346*sin(a)),Vector3(.153,.169,.173),WOOL,"solid",false,k.r*Basis(UP,-a))
	var sprig := k.p(-.302,.248,.302)
	for i in 3:
		var a := .53+1.14*i
		k.bead(sprig+k.r*Vector3(.065*cos(a),.065*sin(a),0),Vector3(.129,.065,.051),PINE,a)
	for i in 3:
		k.dot(sprig+k.r*Vector3(.041*(i-1),.034*(i%2),.035),.059,RED)

static func deer(root:Node3D,mats:Dictionary)->void:
	var k := Kit.new()
	k.bead(k.p(0,.7,0),Vector3(1.05,.554,.52),"b36a43")
	k.bead(k.p(.067,.578,0),Vector3(.844,.356,.472),"ffe1ac")
	k.bead(k.p(-.553,.81,0),Vector3(.312,.169,.19),"d99154",-.648)
	k.bead(k.p(-.556,.777,0),Vector3(.302,.122,.172),WOOL,-.592)
	k.bead(k.p(-.632,.852,0),Vector3(.175,.137,.161),WOOL,-.601)
	k.bead(k.p(.349,.867,0),Vector3(.354,.589,.394),"bd7546",-.501)
	k.bead(k.p(.448,.827,0),Vector3(.221,.534,.322),"ffe3ad",-.456)
	for s:float in SIDES:
		for pair in [[-.405,.756],[-.316,.827],[-.239,.748],[-.167,.866],[-.114,.794],[-.33,.709]]:
			var x:float=pair[0]
			var y:float=pair[1]
			var z:=.26*sqrt(1.-pow(x/.525,2.)-pow((y-.70)/.277,2.))
			k.b.ball(k.p(x,y,s*z),Vector3(.069,.048,.028),"ffdb96","solid",true,Basis(Quaternion(Z,Vector3(x*.49,y-.70,s*z).normalized())))
		# 皮带在胸口汇合，肩侧镶铜扣。
		var buckle := k.p(.161,.701,.266*s)
		k.cord([k.p(-.023,.948,.071*s),k.p(.043,.893,.195*s),buckle,k.p(.329,.644,.213*s),k.p(.522,.646,0)],.065,"71322e")
		k.ring(buckle+Z*s*.03,.126,.024,GOLD,Z)
		k.dot(buckle+Z*s*.03,.048,LIT)
		k.cord([buckle,k.p(.098,.512,.182*s),k.p(.056,.412,0)],.041,"733630")
	k.ring(k.p(.336,.856,0),.492,.132,RED,Vector3(.48,.875,0))
	k.ring(k.p(.35,.883,0),.49,.056,"e95744",Vector3(.48,.875,0))
	k.ring(k.p(.358,.906,0),.469,.019,LIT,Vector3(.48,.875,0))
	k.bead(k.p(.182,.805,.188),Vector3(.31,.13,.107),RED,.34)
	k.bead(k.p(.238,.755,.201),Vector3(.226,.103,.09),WINE,.79)
	k.bead(k.p(.283,.842,.191),Vector3(.151,.147,.129),RED)
	k.ring(k.p(.534,.82,0),.08,.02,GOLD,Z)
	k.b.finish(root,mats,[])
	var bell := _joint(root,"Bell",Vector3(.545,.815,0))
	k=Kit.new()
	k.shape([[0,-.169,0,.001,.001],[0,-.171,0,.089,.089],[0,-.166,0,.091,.091],[0,-.141,0,.079,.079],[0,-.075,0,.064,.064],[0,-.042,0,.044,.044],[0,-.033,0,.005,.005]],GOLD)
	k.ring(k.p(0,-.164,0),.208,.028,LIT)
	k.ring(k.p(0,-.119,0),.161,.013,BRONZE)
	k.ring(k.p(0,-.028,0),.057,.015,GOLD,X)
	k.dot(k.p(0,-.184,0),.071,BRONZE)
	k.dot(k.p(.042,-.067,.045),.023,LIT,true)
	k.b.finish(bell,mats,[])
	var head := _joint(root,"Head",Vector3(.39,.94,0))
	k=Kit.new()
	k.origin = Vector3(.55,1.13,0)-head.position
	k.r = Basis(UP,1.391)
	_fawn(k)
	k.b.finish(head,mats,[])
	for j in 4:
		var leg := _joint(root,"L%d"%j,Vector3(.30 if j<2 else -.30,.66,.148 if j%2==0 else -.148))
		k = Kit.new()
		var bend:=.029 if j<2 else -.062
		k.shape([[.018,-.572,0,.052,.057],[0,-.475,0,.057,.058],[bend,-.335,0,.067,.068],[bend*.75,-.255,0,.069,.069],[0,-.14,0,.092,.085],[0,-.03,0,.115,.094],[0,.026,0,.11,.095],[0,.097,0,.078,.069],[0,.115,0,.002,.002]],"ae603b",16)
		k.bead(k.p(.003,-.512,0),Vector3(.152,.093,.146),"ffdda8")
		k.shape([[.029,-.66,0,.001,.001],[.029,-.66,0,.087,.072],[.03,-.642,0,.095,.079],[.03,-.599,0,.095,.081],[.017,-.55,0,.076,.069],[.014,-.536,0,.055,.042]],"50303b",16)
		k.b.finish(leg,mats,[])

static func _fawn(k:Kit)->void:
	k.bead(k.p(0,.014,-.024),Vector3(.578,.556,.561),"c37c4d")
	k.bead(k.p(0,-.074,.023),Vector3(.548,.398,.528),"d58a54")
	for s:float in SIDES:
		# 耳尖向前，内耳保留一圈奶油色绒边。
		k.bead(k.p(.294*s,.129,.01),Vector3(.347,.161,.137),"9d5737",.467*s)
		k.bead(k.p(.311*s,.135,.044),Vector3(.294,.137,.096),"ffd69e",.467*s)
		k.bead(k.p(.316*s,.14,.068),Vector3(.218,.094,.069),"ec9278",.467*s)
		var color := "885042" if s>0 else "754438"
		var tip := k.p(.352*s,.663,-.267-.07*s)
		k.cord([k.p(.131*s,.17,-.081),k.p(.161*s,.315,-.123),k.p(.283*s,.394,-.247),k.p(.335*s,.525,-.279-.064*s),tip],.079,color,5,10)
		k.dot(tip,.079,color)
		var prong := k.p(.303*s,.587,-.059-.07*s)
		k.cord([k.p(.312*s,.461,-.268-.048*s),k.p(.314*s,.492,-.139-.067*s),prong],.064,color)
		k.dot(prong,.064,color)
		var back := k.p(.374*s,.558,-.484-.05*s)
		k.cord([k.p(.245*s,.374,-.211),k.p(.322*s,.42,-.416-.05*s),back],.068,color)
		k.dot(back,.068,color)
		k.bead(k.p(.183*s,.004,.146),Vector3(.146,.156,.135),"f5b879")
		var eye:=k.p(.183*s,.014,.18)
		k.bead(eye,Vector3(.109,.135,.108),INK)
		k.bead(eye+k.r*Vector3(.017*s,-.026,.015),Vector3(.084,.064,.075),"793937")
		k.dot(eye+k.r*Vector3(.031*s,.022,.034),.033,WOOL,true)
		k.dot(eye+k.r*Vector3(.045*s,-.014,.026),.012,WOOL,true)
		k.bead(k.p(.169*s,.126,.156),Vector3(.095,.032,.042),"784033",-.26*s)
		k.bead(k.p(.219*s,-.075,.143),Vector3(.091,.056,.085),"f58667")
		for j in 2:
			k.dot(k.p(.244*s,-.07,.168-.014*j),.012,LIT)
	for i in 3:
		k.bead(k.p(-.068+.067*i,.241-.014*(i%2),.079),Vector3(.117,.184,.147),"e9a366",.54-.31*i)
	k.bead(k.p(0,-.095,.196),Vector3(.413,.263,.357),"ffe6b7")
	k.cord([k.p(-.116,-.132,.335),k.p(-.065,-.157,.342),k.p(0,-.15,.357),k.p(.065,-.157,.342),k.p(.116,-.132,.335)],.014,"75362a")
	k.bead(k.p(0,-.045,.355),Vector3(.212,.166,.17),"ee3444")
	k.bead(k.p(-.054,-.011,.418),Vector3(.056,.023,.027),"fff8dd",.265,true)
	k.dot(k.p(-.076,-.034,.407),.014,WOOL,true)
