extends RefCounted
## 月光里的雪橇。坐标均以静止姿态标注，关节只在合批时减去轴心。
const Shop = preload("res://snow_street/fitting_room.gd")
const Assets = preload("res://art/asset_loader.gd")
const REINDEER_GLB := "res://art/creatures/reindeer_rig.glb"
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

const SEAT:=Vector3(.054,.657,0.)
const NECK:=Vector3(.10,1.22,0.)
const FACE_TURN:=.75

static func shoulder(s:float)->Vector3:
	return Vector3(.032,1.033,s*.284)

static func elbow(s:float)->Vector3:
	return Vector3(.24,.873,.418 if s>0. else -.337)

static func mitten(s:float)->Vector3:
	return Vector3(.61,1.02,.49) if s>0. else Vector3(.64,1.035,-.27)

static func driver(root:Node3D,mats:Dictionary)->void:
	var k := Kit.new()
	_hull(k)
	_luggage(k)
	for s:float in SIDES:
		k.b.ball(k.p(.362,.574,s*.182),Vector3(.536,.25,.302),WINE)
		k.b.ball(k.p(.593,.498,s*.182),Vector3(.255,.35,.232),INK)
	k.b.finish(root,mats,[])
	# 座椅与靴子不动，腰、肩膀和下臂分别受力。两只手各自握住一条缰。
	var rider:=_joint(root,"Rider",SEAT)
	k=Kit.new()
	k.origin=-SEAT
	_coat(k)
	k.b.finish(rider,mats,[])
	for s:float in SIDES:_sleeve(root,mats,s)
	var head:=_joint(root,"Head",NECK)
	k=Kit.new()
	k.origin=Vector3(.10,.27,0)
	k.r=Basis(UP,FACE_TURN)
	_santa(k)
	k.b.finish(head,mats,[])
	for s:float in SIDES:
		var eye:=_joint(head,"EyeL" if s>0. else "EyeR",k.p(s*.132,.059,.335))
		var pupil:=Kit.new()
		pupil.r=k.r
		pupil.bead(Vector3.ZERO,Vector3(.07,.087,.046),INK)
		pupil.bead(pupil.p(.002,-.021,.014),Vector3(.041,.029,.014),"944539")
		pupil.dot(pupil.p(-.009,.015,.021),.021,"fffaf1",true)
		pupil.b.finish(eye,mats,[])
		var lid:=_joint(head,"LidL" if s>0. else "LidR",eye.position)
		var arc:=Kit.new()
		arc.r=k.r
		arc.cord([arc.p(-.034,-.008,.019+s*.011),arc.p(-.018,.006,.021+s*.006),
			arc.p(0.,.01,.021),arc.p(.018,.006,.021-s*.006),arc.p(.034,-.008,.019-s*.011)],.012,INK,4)
		arc.b.finish(lid,mats,[])
		lid.hide()
	var cap:=_joint(head,"CapTip",k.p(-.317,.726,-.222))
	var tuft:=Kit.new()
	tuft.origin=k.origin-cap.position
	tuft.r=k.r
	tuft.b.ball(tuft.p(-.411,.562,-.291),Vector3(.244,.461,.245),RED,"solid",false,k.r*Basis(Z,-.52))
	tuft.puff(tuft.p(-.531,.372,-.364),.239)
	tuft.b.finish(cap,mats,[])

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

static func _sleeve(root:Node3D,mats:Dictionary,s:float)->void:
	var near:=s>0.
	var top:=shoulder(s)
	var mid:=elbow(s)
	var hand:=mitten(s)
	var arm:=_joint(root,"Arm" if near else "Guide",top)
	var fore:=_joint(arm,"Elbow",mid-top)
	var palm:=_joint(fore,"Palm",hand-mid)
	_joint(root,"Reins" if near else "FarReins",hand)
	var k:=Kit.new()
	k.cord([Vector3.ZERO,(mid-top)*.47,mid-top],.244,RED,3,16)
	k.dot(Vector3.ZERO,.265,RED)
	k.dot(mid-top,.245,RED)
	k.b.finish(arm,mats,[])
	var axis:=(hand-mid).normalized()
	var wrist:=hand-mid-axis*.154
	var t:=Basis(Quaternion(X,axis))
	k=Kit.new()
	k.cord([Vector3.ZERO,wrist*.55,wrist],.244,RED,4,16)
	k.b.ball(wrist,Vector3(.136,.296,.294),WOOL,"solid",false,t)
	for i in 10:
		var a := TAU*i/10.
		k.dot(wrist+t*Vector3(0,.105*cos(a),.105*sin(a)),.103,WOOL)
	k.ring(wrist+axis*.061,.224,.027,GOLD,axis)
	k.b.finish(fore,mats,[])
	k=Kit.new()
	hand=Vector3.ZERO
	k.b.ball(hand,Vector3(.307,.231,.208),PINE,"solid",false,t)
	k.b.ball(hand+t*Vector3(-.031,.095,-s*.047),Vector3(.172,.111,.119),"25816a","solid",false,t*Basis(Z,.54))
	k.sparkle(hand+t*Vector3(.021,0,.099*s),.103)
	k.ring(hand-axis*.075,.209,.012,"53a48b",axis)
	_joint(palm,"Grip",t*Vector3(.095,.031,-s*.023))
	k.b.finish(palm,mats,[])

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

# 鹿毛、面部和眼睛随各自的骨骼走。借用未贴图曲面的 UV 区分毛流和角膜反光。
class Winter extends Kit:
	var coat:=Vector2.ZERO

const BODY:=Vector2(-1,0)
const THROAT:=Vector2(-2,0)
const FACE:=Vector2(-3,0)
const CORNEA:=Vector2(-4,0)
const EAR:=Vector2(-5,0)
const LEGS:=Vector2(-6,0)

static func _deer_pv(k:Winter,v:Vector3)->Vector3:
	return k.origin+k.r*v

# 加厚加宽的成年驯鹿躯干截面（x，中心 y，背侧半径，侧半径，腹侧半径）：竖向约+40%、横向约+25%，包住肩胯腿根。
static func _deer_sections()->Array:
	return [
		[-.59,.885,.06,.055,.06],[-.565,.885,.145,.12,.145],[-.515,.885,.205,.172,.2],
		[-.41,.88,.224,.19,.215],[-.3,.882,.21,.182,.2],[-.18,.888,.178,.152,.168],
		[-.06,.892,.168,.138,.158],[.07,.885,.192,.16,.185],[.19,.875,.222,.182,.23],
		[.29,.872,.238,.192,.245],[.365,.885,.208,.175,.21],[.43,.9,.15,.125,.145],[.458,.908,.045,.045,.045]]

static func _deer_torso_at(lines:Array,x:float)->Vector4:
	for i in lines.size()-1:
		var a:Array = lines[i]
		var b:Array = lines[i+1]
		if x>=float(a[0]) and x<=float(b[0]):
			var t:float = clampf((x-float(a[0]))/maxf(.0001,float(b[0])-float(a[0])),0.,1.)
			return Vector4(lerpf(a[1],b[1],t),lerpf(a[2],b[2],t),lerpf(a[3],b[3],t),lerpf(a[4],b[4],t))
	var last:Array = lines[-1]
	return Vector4(last[1],last[2],last[3],last[4])

# 根节点名驱动的细微个体毛色差，只影响栗色毛与骨色，不改红金挽具。
static func _deer_tintc(hex:String,shift:float,warm:=0.)->Color:
	var c := Color(hex)
	return Color(clampf(c.r*(1.+shift)+warm,0.,1.),clampf(c.g*(1.+shift*.95),0.,1.),clampf(c.b*(1.+shift*.88-warm*.5),0.,1.))

# 与 Builder.tri_auto 同绕序规则，但每个顶点可带独立毛色，做连续毛色过渡。
static func _deer_emit_tri(k:Winter,a:Vector3,bv:Vector3,c:Vector3,na:Vector3,nb:Vector3,nc:Vector3,ca:Color,cb:Color,cc:Color,kind:="solid")->void:
	var n_avg := (na+nb+nc).normalized()
	if ((bv-a).cross(c-a).dot(n_avg)>.0)!=k.b.wind_pos:
		k.b.push_v(kind,a,na,ca,k.coat)
		k.b.push_v(kind,c,nc,cc,k.coat)
		k.b.push_v(kind,bv,nb,cb,k.coat)
	else:
		k.b.push_v(kind,a,na,ca,k.coat)
		k.b.push_v(kind,bv,nb,cb,k.coat)
		k.b.push_v(kind,c,nc,cc,k.coat)

# 半径按相邻截面斜率连续变化，避免每到一个截面就停一下、留下环状棱线。
static func _radius(r:Array,i:int,t:float)->float:
	var a:float=r[i]
	var b:float=r[i+1]
	var d:=b-a
	var u:=a-float(r[maxi(0,i-1)])
	var v:=float(r[mini(i+2,r.size()-1)])-b
	u=2.*u*d/(u+d) if u*d>0. else 0.
	v=2.*v*d/(v+d) if v*d>0. else 0.
	return lerpf(a,b,t*t*(3.-2.*t))+t*(1.-t)*(u*(1.-t)-v*t)

# 平面脊柱变截面网格：rt 为背侧(+u)半径、rb 为腹侧(-u)半径、rs 为侧向(+Z)半径，返回局部曲面供五官精确贴附。
static func _deer_loft(k:Winter,pts:Array,rt:Array,rs:Array,rb:Array,ct:Array,cm:Array,cb:Array,steps:=4,n:=24,round_start:=true,round_end:=true,cap_k:=1.)->Dictionary:
	var cs:Array = []
	var rts:Array = []
	var rss:Array = []
	var rbs:Array = []
	var ct_a:Array = []
	var cm_a:Array = []
	var cb_a:Array = []
	for i in pts.size()-1:
		var p0:Vector3 = pts[maxi(0,i-1)]
		var p1:Vector3 = pts[i]
		var p2:Vector3 = pts[i+1]
		var p3:Vector3 = pts[mini(pts.size()-1,i+2)]
		for j in steps:
			var t := float(j)/steps
			var t2 := t*t
			var t3 := t2*t
			var st := t*t*(3.-2.*t)
			cs.append(.5*((2.*p1)+(-p0+p2)*t+(2.*p0-5.*p1+4.*p2-p3)*t2+(-p0+3.*p1-3.*p2+p3)*t3))
			rts.append(_radius(rt,i,t))
			rss.append(_radius(rs,i,t))
			rbs.append(_radius(rb,i,t))
			ct_a.append(Color(ct[mini(i,ct.size()-1)]).lerp(Color(ct[mini(i+1,ct.size()-1)]),st))
			cm_a.append(Color(cm[mini(i,cm.size()-1)]).lerp(Color(cm[mini(i+1,cm.size()-1)]),st))
			cb_a.append(Color(cb[mini(i,cb.size()-1)]).lerp(Color(cb[mini(i+1,cb.size()-1)]),st))
	cs.append(pts[-1])
	rts.append(float(rt[-1]))
	rss.append(float(rs[-1]))
	rbs.append(float(rb[-1]))
	ct_a.append(ct[-1])
	cm_a.append(cm[-1])
	cb_a.append(cb[-1])
	if round_end and float(rt[-1])>.0003:
		var e_c:Vector3 = cs[-1]
		var e_t := (e_c-Vector3(cs[cs.size()-2])).normalized()
		var e_rt:float = rts[-1]
		var e_rs:float = rss[-1]
		var e_rb:float = rbs[-1]
		var e_ct:Color = ct_a[-1]
		var e_cm:Color = cm_a[-1]
		var e_cb:Color = cb_a[-1]
		for item in [[.32,.86],[.64,.62],[.9,.28],[.98,.02]]:
			cs.append(e_c+e_t*e_rt*float(item[0])*cap_k)
			rts.append(e_rt*float(item[1]))
			rss.append(e_rs*float(item[1]))
			rbs.append(e_rb*float(item[1]))
			ct_a.append(e_ct)
			cm_a.append(e_cm)
			cb_a.append(e_cb)
	if round_start and float(rt[0])>.003:
		var b_c:Vector3 = cs[0]
		var b_t := (Vector3(cs[1])-b_c).normalized()
		var b_rt:float = rts[0]
		var b_rs:float = rss[0]
		var b_rb:float = rbs[0]
		var b_ct:Color = ct_a[0]
		var b_cm:Color = cm_a[0]
		var b_cb:Color = cb_a[0]
		var pre_cs:Array = []
		var pre_rt:Array = []
		var pre_rs:Array = []
		var pre_rb:Array = []
		var pre_ct:Array = []
		var pre_cm:Array = []
		var pre_cb:Array = []
		for item in [[.98,.02],[.9,.28],[.64,.62],[.32,.86]]:
			pre_cs.append(b_c-b_t*b_rt*float(item[0])*cap_k)
			pre_rt.append(b_rt*float(item[1]))
			pre_rs.append(b_rs*float(item[1]))
			pre_rb.append(b_rb*float(item[1]))
			pre_ct.append(b_ct)
			pre_cm.append(b_cm)
			pre_cb.append(b_cb)
		pre_cs.append_array(cs)
		pre_rt.append_array(rts)
		pre_rs.append_array(rss)
		pre_rb.append_array(rbs)
		pre_ct.append_array(ct_a)
		pre_cm.append_array(cm_a)
		pre_cb.append_array(cb_a)
		cs = pre_cs
		rts = pre_rt
		rss = pre_rs
		rbs = pre_rb
		ct_a = pre_ct
		cm_a = pre_cm
		cb_a = pre_cb
	var ts:Array = []
	var us:Array = []
	var vs:Array = []
	for i in cs.size():
		var tvec := (Vector3(cs[mini(cs.size()-1,i+1)])-Vector3(cs[maxi(0,i-1)])).normalized()
		if k.coat==FACE:tvec=X
		var vv := Z-tvec*Z.dot(tvec)
		if vv.length()<.01:
			vv = X-tvec*X.dot(tvec)
		vv = vv.normalized()
		var uv := vv.cross(tvec).normalized()
		ts.append(tvec)
		us.append(uv)
		vs.append(vv)
	var rows:Array = []
	var norms:Array = []
	var cols:Array = []
	for i in cs.size():
		var uvec:Vector3 = us[i]
		var vvec:Vector3 = vs[i]
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		for j in n:
			var a := TAU*float(j)/float(n)
			var ca := cos(a)
			var sa := sin(a)
			var rv:float = rts[i] if ca>=0. else rbs[i]
			var point:=Vector3(cs[i])+uvec*(ca*rv)+vvec*(sa*float(rss[i]))
			if k.coat==FACE:
				# 颧弓和眉弓之间留出眼窝，鼻梁两侧向内收，下颚留宽。
				var socket:=Vector2((point.x-.667)/.057,(point.y-1.448)/.034)
				var brow:=Vector2((point.x-.657)/.062,(point.y-1.485)/.025)
				var cheek:=Vector2((point.x-.617)/.084,(point.y-1.394)/.056)
				point.z+=sa*(.012*exp(-cheek.length_squared())+.009*exp(-brow.length_squared())-.008*exp(-socket.length_squared()))
				point.z*=1.-.17*smoothstep(.712,.836,point.x)*smoothstep(.23,.94,ca)
				point.y+=.012*smoothstep(.776,.935,point.x)*sa*sa*minf(ca,0.)
			row.append(point)
			crow.append(Color(cm_a[i]).lerp(Color(ct_a[i]),pow(ca,1.15)) if ca>=0. else Color(cm_a[i]).lerp(Color(cb_a[i]),pow(-ca,1.15)))
		rows.append(row)
		cols.append(crow)
	for i in cs.size():
		var nrow := PackedVector3Array()
		var prev_r:PackedVector3Array = rows[maxi(0,i-1)]
		var next_r:PackedVector3Array = rows[mini(cs.size()-1,i+1)]
		var cur_r:PackedVector3Array = rows[i]
		for j in n:
			var dl := next_r[j]-prev_r[j]
			var dc := cur_r[(j+1)%n]-cur_r[(j-1+n)%n]
			nrow.append(dc.cross(dl).normalized())
		norms.append(nrow)
	for i in rows.size()-1:
		var jn := n
		for j in jn:
			var j1 := (j+1)%n
			var a0:Vector3 = rows[i][j]
			var b0:Vector3 = rows[i+1][j]
			var c0:Vector3 = rows[i+1][j1]
			var d0:Vector3 = rows[i][j1]
			_deer_emit_tri(k,_deer_pv(k,a0),_deer_pv(k,b0),_deer_pv(k,c0),k.r*norms[i][j],k.r*norms[i+1][j],k.r*norms[i+1][j1],cols[i][j],cols[i+1][j],cols[i+1][j1])
			_deer_emit_tri(k,_deer_pv(k,a0),_deer_pv(k,c0),_deer_pv(k,d0),k.r*norms[i][j],k.r*norms[i+1][j1],k.r*norms[i][j1],cols[i][j],cols[i+1][j1],cols[i][j1])
	if k.coat in [BODY,THROAT,FACE]:_guard_hair(k,rows,norms,cols)
	return {"cs":cs,"rt":rts,"rs":rss,"rb":rbs,"rows":rows,"norms":norms,"n":n}

# 轮廓上的针毛和胸前绒毛。按截面固定取样，随骨骼一起移动，不用逐帧重建。
static func _guard_hair(k:Winter,rows:Array,norms:Array,colors:Array)->void:
	var neck:=k.coat==THROAT
	var face:=k.coat==FACE
	var per_ring:=19 if neck else 8
	var rng:=RandomNumberGenerator.new()
	rng.seed=1225+rows.size()
	var count:int=rows[0].size()
	for i in range(1,rows.size()-2):
		for h in per_ring:
			var j:=rng.randi_range(0,count-1)
			var j1:=(j+1)%count
			var a:=rng.randf()
			var b:=rng.randf()
			var start:Vector3=rows[i][j].lerp(rows[i][j1],a)
			var end:Vector3=rows[i+1][j].lerp(rows[i+1][j1],a)
			var p:=start.lerp(end,b)
			if face and (p.x>.807 or p.distance_to(Vector3(.667,1.444,p.z))<.054):continue
			if neck and absf(p.y-1.098+.41*(p.x-.37))<.057:continue
			var n:Vector3=norms[i][j].lerp(norms[i+1][j],b).lerp(norms[i][j1],a*.62).normalized()
			var flow:Vector3=(start-end).normalized()
			var thickness:=.0012
			var length:=.014
			if neck:
				var mane:=smoothstep(.0,.74,n.x)
				flow=flow.lerp(Vector3.DOWN,.8*mane).normalized()
				thickness=.0021
				length=.01+.024*mane
			elif face:
				length=.008
				thickness=.00115
			var dir:=flow.lerp(n,rng.randf_range(.14,.355))
			var tip:=p+dir*length*rng.randf_range(.63,1.46)
			# 领口上侧的长毛不要穿过皮带和金线。
			if neck and p.y-1.098+.41*(p.x-.37)>0. and tip.y-1.098+.41*(tip.x-.37)<.049:continue
			var across:=n.cross(flow).normalized()*thickness
			var c:Color=colors[i][j].lerp(colors[i][j1],a)
			var fur:=c*rng.randf_range(.93,1.076)
			fur.a=1.
			_deer_emit_tri(k,_deer_pv(k,p-across),_deer_pv(k,p+across),_deer_pv(k,tip),n,n,n,fur,fur,fur)

# 按 x 坐标在网格行上定位，随后在该处截面角 a 取精确曲面上的点与外法线。
static func _deer_loft_f(d:Dictionary,x_pos:float)->float:
	var cs:Array = d["cs"]
	for i in cs.size()-1:
		var x0:float = Vector3(cs[i]).x
		var x1:float = Vector3(cs[i+1]).x
		if x_pos>=minf(x0,x1) and x_pos<=maxf(x0,x1) and absf(x1-x0)>.00001:
			return float(i)+clampf((x_pos-x0)/(x1-x0),0.,1.)
	return float(cs.size()-2)

static func _deer_loft_eval(d:Dictionary,x_pos:float,a:float,lift:float)->Array:
	var rows:Array = d["rows"]
	var norms:Array = d["norms"]
	var n:int = d["n"]
	var f := clampf(_deer_loft_f(d,x_pos),0.,float(rows.size()-2))
	var i0 := int(floor(f))
	var i1 := mini(i0+1,rows.size()-1)
	var ft := f-float(i0)
	var fj:float = fposmod(a,TAU)/TAU*float(n)
	var j0 := int(floor(fj))%n
	var j1 := (j0+1)%n
	var jt:float = fj-floor(fj)
	var r0:PackedVector3Array = rows[i0]
	var r1:PackedVector3Array = rows[i1]
	var q0:PackedVector3Array = norms[i0]
	var q1:PackedVector3Array = norms[i1]
	var pa := r0[j0].lerp(r0[j1],jt).lerp(r1[j0].lerp(r1[j1],jt),ft)
	var na := q0[j0].lerp(q0[j1],jt).lerp(q1[j0].lerp(q1[j1],jt),ft).normalized()
	return [pa+na*lift,na]

static func _deer_ring_pos(d:Dictionary,x_pos:float,a:float)->Vector3:
	var rows:Array = d["rows"]
	var n:int = d["n"]
	var f := clampf(_deer_loft_f(d,x_pos),0.,float(rows.size()-2))
	var i0 := int(floor(f))
	var i1 := mini(i0+1,rows.size()-1)
	var ft := f-float(i0)
	var fj:float = fposmod(a,TAU)/TAU*float(n)
	var j0 := int(floor(fj))%n
	var j1 := (j0+1)%n
	var jt:float = fj-floor(fj)
	var r0:PackedVector3Array = rows[i0]
	var r1:PackedVector3Array = rows[i1]
	return r0[j0].lerp(r0[j1],jt).lerp(r1[j0].lerp(r1[j1],jt),ft)

# 面部按纵截面雕刻，截面一侧的高度从额顶单调下降到下颌。
static func _deer_loft_a_at_y(d:Dictionary,x_pos:float,y_target:float,s:float)->float:
	var top:=0.
	var low:=PI
	for i in 13:
		var mid:=(top+low)*.5
		if _deer_ring_pos(d,x_pos,mid*s).y>y_target:top=mid
		else:low=mid
	return (top+low)*.5*s

# 给定期望的 (x,y)，在侧 s 上精确取头面曲面点与外法线。
static func _deer_surf_xy(d:Dictionary,x_t:float,y_t:float,s:float,lift:float)->Array:
	var a := _deer_loft_a_at_y(d,x_t,y_t,s)
	return _deer_loft_eval(d,x_t,a,lift)

# 沿 Catmull-Rom 曲线扫掠椭圆截面并平行输运法向，末端收成圆尖，避免圆柱拼接感。
static func _deer_tube(k:Winter,pts:Array,ra:Array,rb:Array,c:String,steps:=5,n:=16,hint:=Vector3.UP,round_end:=true,round_start:=true)->void:
	var cs := PackedVector3Array()
	var r_a := PackedFloat32Array()
	var r_b := PackedFloat32Array()
	var count := pts.size()
	for i in count-1:
		var p0:Vector3 = pts[maxi(0,i-1)]
		var p1:Vector3 = pts[i]
		var p2:Vector3 = pts[i+1]
		var p3:Vector3 = pts[mini(count-1,i+2)]
		var a0:float = ra[i]
		var a1:float = ra[i+1]
		var b0:float = rb[i]
		var b1:float = rb[i+1]
		for j in steps:
			var t := float(j)/steps
			var t2 := t*t
			var t3 := t2*t
			cs.append(.5*((2.*p1)+(-p0+p2)*t+(2.*p0-5.*p1+4.*p2-p3)*t2+(-p0+3.*p1-3.*p2+p3)*t3))
			var st := t*t*(3.-2.*t)
			r_a.append(lerpf(a0,a1,st))
			r_b.append(lerpf(b0,b1,st))
	cs.append(pts[count-1])
	r_a.append(float(ra[count-1]))
	r_b.append(float(rb[count-1]))
	var m := cs.size()
	var ts := PackedVector3Array()
	for i in m:
		ts.append((cs[mini(m-1,i+1)]-cs[maxi(0,i-1)]).normalized())
	if round_end and r_a[m-1]>.008:
		var tend := ts[m-1]
		var tail:Array = [[.32,.86],[.64,.62],[.9,.28],[.98,.02]]
		for item in tail:
			var f:float = item[0]
			cs.append(cs[m-1]+tend*r_a[m-1]*f)
			ts.append(tend)
			r_a.append(r_a[m-1]*float(item[1]))
			r_b.append(r_b[m-1]*float(item[1]))
	if round_start and r_a[0]>.004:
		var tstart := ts[0]
		var head:Array = [[.98,.02],[.9,.28],[.64,.62],[.32,.86]]
		var pre_cs := PackedVector3Array()
		var pre_ts := PackedVector3Array()
		var pre_ra := PackedFloat32Array()
		var pre_rb := PackedFloat32Array()
		for item in head:
			pre_cs.append(cs[0]-tstart*r_a[0]*float(item[0]))
			pre_ts.append(tstart)
			pre_ra.append(r_a[0]*float(item[1]))
			pre_rb.append(r_b[0]*float(item[1]))
		pre_cs.append_array(cs)
		pre_ts.append_array(ts)
		pre_ra.append_array(r_a)
		pre_rb.append_array(r_b)
		cs = pre_cs
		ts = pre_ts
		r_a = pre_ra
		r_b = pre_rb
	var rows := []
	var u := hint-ts[0]*hint.dot(ts[0])
	if u.length()<.05: u = Z-ts[0]*Z.dot(ts[0])
	u = u.normalized()
	for i in cs.size():
		var t := ts[i]
		u = (u-t*u.dot(t)).normalized()
		var v := u.cross(t).normalized()
		var row := PackedVector3Array()
		for j in n:
			var ang := TAU*j/n
			row.append(_deer_pv(k,cs[i]+u*cos(ang)*r_a[i]+v*sin(ang)*r_b[i]))
		rows.append(row)
	k.strips(rows,c)

static func _deer_bead(k:Winter,p:Vector3,size:Vector3,c:String,rot:=Basis.IDENTITY,low:=false,glow:=false)->void:
	k.b.ball(_deer_pv(k,p),size,c,"glow" if glow else "solid",low,k.r*rot)

static func _deer_cord(k:Winter,pts:Array,d:float,c:String,steps:=5,n:=10)->void:
	var mapped := []
	for v:Vector3 in pts: mapped.append(_deer_pv(k,v))
	k.cord(mapped,d,c,steps,n)

# 驯鹿分趾蹄：左右两枚独立角质蹄瓣，中间留蹄缝，底面各自平齐局部 y=0。
static func _deer_hoof(k:Winter,cx:float,cz:float)->void:
	var lines:Array = [[0.,.0002,.0002],[0.,.033,.0175],[.005,.0345,.018],[.026,.032,.017],[.048,.025,.014],[.061,.016,.01],[.063,.0002,.0002]]
	for s:float in SIDES:
		var rows := []
		for line:Array in lines:
			var row := PackedVector3Array()
			var ox:float = cx+.004*(1.-float(line[0])/.063)
			var zc:float = cz+s*.02
			for j in 16:
				var a := TAU*j/16.
				row.append(_deer_pv(k,Vector3(ox+cos(a)*float(line[1]),float(line[0]),zc+sin(a)*float(line[2]))))
			rows.append(row)
		k.strips(rows,"36212b")

# 耳窝朝外偏前，侧面投影仍看得到叶片厚度。
static func _deer_ear(k:Winter,s:float,outer_c:Color)->void:
	var base := Vector3(.533,1.465,s*.076)
	var tip := Vector3(.392,1.59,s*.214)
	var span := tip-base
	var ed := span.normalized()
	var wd := (UP-ed*UP.dot(ed)).normalized()
	var nd := ed.cross(wd).normalized()
	if nd.dot(Vector3(.78,.04,s*.62))<0.:
		nd = -nd
	var rim_c := _deer_tintc("ffe7b4",0.)
	var center_c := _deer_tintc("d7775a",0.)
	# [沿耳轴比例 t，wd 半宽，厚度半径]；t=-0.1 埋进颅侧，t=1 精确到指定耳尖。
	var spec:Array = [[-.1,.015,.014],[0.,.028,.019],[.2,.04,.021],[.45,.051,.021],[.68,.045,.017],[.86,.029,.013],[1.,.004,.004]]
	var rows:Array = []
	var nrm_rows:Array = []
	var col_rows:Array = []
	var nn := 20
	for st:Array in spec:
		var t:float = st[0]
		var wh:float = st[1]
		var th:float = st[2]
		var c0 := base+span*t
		var row := PackedVector3Array()
		var crow := PackedColorArray()
		for j in nn:
			var b := TAU*float(j)/float(nn)
			var sb := sin(b)
			var nd_f := (.12+.63*cos(b)*cos(b)) if sb>=0. else lerpf(.75,-1.,pow(absf(sb),.8))
			row.append(c0+wd*(cos(b)*wh)+nd*(nd_f*th))
			var col:Color
			if sb>=0.:
				col = center_c.lerp(rim_c,clampf((absf(cos(b))-.48)/.3,0.,1.))
			else:
				col = outer_c.lerp(rim_c,clampf(1.+sb*5.,0.,1.))
			col = col.lerp(rim_c,clampf((t-.8)/.2,0.,1.)*.65)
			crow.append(col)
		rows.append(row)
		col_rows.append(crow)
	for i in rows.size():
		var prev_r:PackedVector3Array = rows[maxi(0,i-1)]
		var next_r:PackedVector3Array = rows[mini(rows.size()-1,i+1)]
		var cur:PackedVector3Array = rows[i]
		var nr := PackedVector3Array()
		for j in nn:
			var dl := next_r[j]-prev_r[j]
			var dc := cur[(j+1)%nn]-cur[(j-1+nn)%nn]
			nr.append(dc.cross(dl).normalized())
		# j=5 对应 b=PI/2 的内耳窝中心，整行法线朝 +nd（耳窝开口）。
		if nr[5].dot(nd)<0.:
			for j in nn:
				nr[j] = -nr[j]
		nrm_rows.append(nr)
	for i in rows.size()-1:
		for j in nn:
			var j1 := (j+1)%nn
			_deer_emit_tri(k,_deer_pv(k,rows[i][j]),_deer_pv(k,rows[i+1][j]),_deer_pv(k,rows[i+1][j1]),k.r*nrm_rows[i][j],k.r*nrm_rows[i+1][j],k.r*nrm_rows[i+1][j1],col_rows[i][j],col_rows[i+1][j],col_rows[i+1][j1])
			_deer_emit_tri(k,_deer_pv(k,rows[i][j]),_deer_pv(k,rows[i+1][j1]),_deer_pv(k,rows[i][j1]),k.r*nrm_rows[i][j],k.r*nrm_rows[i+1][j1],k.r*nrm_rows[i][j1],col_rows[i][j],col_rows[i+1][j1],col_rows[i][j1])

# 鹿角主梁先扫向后方再向额前回钩。由同一片骨色过渡至尖端，不重复套管。
static func _deer_antlers(k:Winter,shift:float)->void:
	var bone:=_deer_tintc("a9683d",shift).to_html(false)
	var tine:=_deer_tintc("d3985a",shift).to_html(false)
	for s:float in SIDES:
		var r:=s*(.98+shift*.5)
		var h:=.024*s+shift*.4
		var base:=Vector3(.563,1.509,.065*s)
		_deer_tube(k,[base,Vector3(.536,1.607,.098*r),Vector3(.414,1.716,.159*r),Vector3(.286,1.854,.235*r),Vector3(.284,1.971+h,.268*r),Vector3(.404,2.028+h,.259*r),Vector3(.538,2.033+h,.249*r),Vector3(.658,2.072+h,.218*r)],
			[.032,.027,.024,.022,.02,.025,.02,.004],[.028,.025,.021,.018,.018,.015,.011,.002],bone,6,12,Z)
		# 角冠各支顺着弧线长出，近处的角与远处略微错落。
		_deer_tube(k,[Vector3(.349,2.014+h,.261*r),Vector3(.422,2.063+h,.305*r),Vector3(.506,2.103+h,.293*r)],[.019,.013,.002],[.016,.011,.002],tine,5,10)
		_deer_tube(k,[Vector3(.443,2.03+h,.257*r),Vector3(.541,2.061+h,.289*r),Vector3(.622,2.097+h,.283*r)],[.019,.012,.002],[.013,.011,.002],tine,5,10)
		_deer_tube(k,[Vector3(.294,1.84,.225*r),Vector3(.22,1.917,.276*r),Vector3(.192,1.99+h,.298*r)],[.015,.011,.002],[.014,.009,.002],bone,5,10)
		_deer_tube(k,[Vector3(.479,1.668,.129*r),Vector3(.535,1.75,.159*r),Vector3(.671,1.831,.185*r),Vector3(.735,1.885,.193*r)],[.021,.016,.012,.002],[.018,.012,.01,.002],bone,6,12)
		_deer_tube(k,[Vector3(.618,1.80,.173*r),Vector3(.633,1.864,.181*r),Vector3(.643,1.897,.19*r)],[.011,.007,.002],[.01,.007,.002],tine,5,10)
		# 一侧眉叉更长，下探到鼻梁前上方的小扁掌。
		if s<0.:
			_deer_tube(k,[Vector3(.541,1.592,-.092),Vector3(.643,1.612,-.071),Vector3(.768,1.566,-.037),Vector3(.834,1.566,-.024),Vector3(.876,1.61,-.021)],[.018,.015,.015,.028,.003],[.014,.013,.012,.01,.002],bone,5,12,UP)
			_deer_tube(k,[Vector3(.815,1.562,-.026),Vector3(.865,1.558,-.021),Vector3(.892,1.576,-.018)],[.016,.012,.002],[.011,.008,.002],tine,4,10)
		else:
			_deer_tube(k,[Vector3(.54,1.584,.09),Vector3(.611,1.598,.099),Vector3(.713,1.599,.072)],[.017,.014,.002],[.016,.012,.002],bone,6,10)

# 杏仁形贴面穹片：按目标 (x,y) 精确贴到头面网格上，dome>0 形成微凸眼球，dome=0 作毛圈或扁鼻孔。
static func _deer_eye_shape(k:Winter,d:Dictionary,x_c:float,y_c:float,s:float,wx:float,hy:float,col:Color,lift:float,dome:float,tilt:float)->void:
	var npt := 20
	var qs := [1.0,.56]
	var ring_pts:Array = []
	var ring_nrm:Array = []
	for q:float in qs:
		var rp := PackedVector3Array()
		var rn := PackedVector3Array()
		for j in npt:
			var t := TAU*float(j)/float(npt)
			var dx := wx*q*cos(t)
			var dy0 := hy*q*signf(sin(t))*pow(absf(sin(t)),.78)
			var rx := dx*cos(tilt)-dy0*sin(tilt)
			var ry := dx*sin(tilt)+dy0*cos(tilt)
			var ev:Array = _deer_surf_xy(d,x_c+rx,y_c+ry,s,lift+dome*(1.-q*q))
			rp.append(_deer_pv(k,ev[0]))
			rn.append((k.r*ev[1]).normalized())
		ring_pts.append(rp)
		ring_nrm.append(rn)
	var c_ev:Array = _deer_surf_xy(d,x_c,y_c,s,lift+dome)
	var cp:Vector3 = _deer_pv(k,c_ev[0])
	var cn:Vector3 = (k.r*c_ev[1]).normalized()
	var outer:PackedVector3Array = ring_pts[0]
	var outer_n:PackedVector3Array = ring_nrm[0]
	var mid:PackedVector3Array = ring_pts[1]
	var mid_n:PackedVector3Array = ring_nrm[1]
	for j in npt:
		var j1 := (j+1)%npt
		_deer_emit_tri(k,cp,mid[j],mid[j1],cn,mid_n[j],mid_n[j1],col,col,col)
		_deer_emit_tri(k,mid[j],outer[j],outer[j1],mid_n[j],outer_n[j],outer_n[j1],col,col,col)
		_deer_emit_tri(k,mid[j],outer[j1],mid[j1],mid_n[j],outer_n[j1],mid_n[j1],col,col,col)

# 同一片角膜上采两次位置。UV 存睁眼到闭眼的侧向位移，慢放、读档都贴着脸收拢。
static func _deer_eye(k:Winter,d:Dictionary,s:float,shift:float)->void:
	var steps:=24
	var slices:=10
	var pts:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var side:=Color(0.,0.,1. if shift>0. else 0.)
	for i in steps+1:
		var u:=-cos(PI*i/steps)
		var arc:=maxf(.009,sqrt(maxf(0.,1.-u*u)))
		var x:=.667+.031*u
		for j in slices+1:
			var h:=2.*j/slices-1.
			var center:=1.444-.0025*u
			var y:=center+(.027 if h>0. else .023)*arc*h
			var lid_y:=center+.0041*arc*arc+.0035*h*arc
			var top:=_deer_surf_xy(d,x,y,s,.0)
			var shut:=_deer_surf_xy(d,x,lid_y,s,.0)
			var dome:=.0087*arc*arc*(1.-h*h)
			var v:Vector3=top[0]+s*Z*(.0021+dome)
			var closed:Vector3=shut[0]+s*Z*.0023
			pts.append(_deer_pv(k,v))
			normals.append(top[1])
			uv.append(CORNEA+Vector2(closed.z-v.z,closed.y-v.y))
	for i in steps:
		for j in slices:
			var a:=i*(slices+1)+j
			var b:=a+slices+1
			for tri in [[a,b,b+1],[a,b+1,a+1]]:
				if (s>0.)!=k.b.wind_pos:tri.reverse()
				for idx:int in tri:
					k.b.push_v("solid",pts[idx],normals[idx],side,uv[idx])

# 眼眶上方宽，鼻梁收窄，再在鼻翼处稍稍转宽。
static func _deer_head(k:Winter,shift:float)->void:
	k.coat=FACE
	var head_pts:Array = [
		Vector3(.48,1.403,0),Vector3(.558,1.42,0),Vector3(.623,1.416,0),Vector3(.693,1.4,0),Vector3(.751,1.374,0),
		Vector3(.81,1.349,0),Vector3(.878,1.327,0),Vector3(.924,1.315,0),Vector3(.949,1.313,0),Vector3(.967,1.315,0)]
	var rt:Array = [.09,.132,.141,.122,.091,.078,.077,.07,.053,.0002]
	var rs:Array = [.085,.12,.127,.114,.09,.078,.082,.078,.058,.0002]
	var rb:Array = [.093,.142,.15,.131,.102,.086,.078,.07,.052,.0002]
	# 从赭褐的额头到蜂蜜色脸颊，吻端另留暖褐色的鼻镜。
	var ct:Array=[]
	var cm:Array=[]
	var cb:Array=[]
	for colors in [
		["954f37","bd7550","f2c695"],["a35839","c97d50","f2c591"],
		["ad6241","d58c58","f2c18d"],["b56942","d98d54","f9d6a8"],
		["bc7144","e49a59","fce3bb"],["bb7147","e7ac73","ffe8c6"],
		["b67250","efb87a","ffedcd"],["784232","b97955","ffe8c8"],
		["613530","6f4238","cf9372"],["512e2b","59322c","8b5141"]]:
		ct.append(_deer_tintc(colors[0],shift))
		cm.append(_deer_tintc(colors[1],shift))
		cb.append(_deer_tintc(colors[2],shift*.32))
	var hd := _deer_loft(k,head_pts,rt,rs,rb,ct,cm,cb,5,48,true,false,.52)
	for s:float in SIDES:
		_deer_eye(k,hd,s,shift)
		k.coat=Vector2.ZERO
		# 鼻翼开口靠前且向外，靠上缘遮光，下缘稍亮。
		_deer_eye_shape(k,hd,.934,1.326,s,.017,.0088,Color("291925"),.0024,.0024,.43)
		var crease:Array=[]
		for v in [[.921,1.337],[.934,1.343],[.946,1.343],[.951,1.337]]:
			crease.append(_deer_surf_xy(hd,v[0],v[1],s,.0012)[0])
		_deer_cord(k,crease,.0027,"855041",3,6)
	_deer_antlers(k,shift)

# 躯干在 (x,y) 处的侧面位置，肩带和铆钉沿躯干表面贴合。
static func _deer_body_side(sections:Array,x:float,y:float,s:float,lift:float)->Vector3:
	var sec := _deer_torso_at(sections,x)
	var vert_r:float = sec.y if y>=sec.x else sec.w
	var yy:float = clampf((y-sec.x)/vert_r,-.97,.97)
	var z:float = sec.z*sqrt(1.-yy*yy)
	return Vector3(x,y,s*(z+lift))

# 贴着喉部的实际截面围一条红呢带，边缘窄金线与布料一起弯曲。
static func _deer_collar(k:Winter,neck:Dictionary)->Vector3:
	var n:int=neck.n
	var edge:=PackedVector3Array()
	var center:Vector3=neck.cs[14]
	var tangent:Vector3=(neck.cs[15]-neck.cs[13]).normalized()
	for j in n:
		var p:Vector3=neck.rows[14][j]
		edge.append(p+(p-center).normalized()*.017)
	var band:=[]
	for spec in [[-.034,-.005],[-.032,.001],[-.023,.004],[.021,.004],[.031,.001],[.033,-.005]]:
		var section:=PackedVector3Array()
		for j in n:
			var radial:=edge[j]-center
			section.append(edge[j]+tangent*float(spec[0])+radial.normalized()*(float(spec[1])-.24*float(spec[0])))
		band.append(section)
	band.reverse()
	k.strips(band,"c32337")
	for side:float in SIDES:
		var seam:=[]
		for j in n+1:
			var radial:=edge[j%n]-center
			seam.append(edge[j%n]+tangent*.025*side+radial.normalized()*(.005-.006*side))
		_deer_cord(k,seam,.0073,"e6b359",2,7)
		for j in [5,9,12]:
			var p:=edge[j if side>0. else n-j]
			k.dot(p+(p-center).normalized()*.006,.015,"dfab54")
	return edge[n/2]

static func deer(root:Node3D,mats:Dictionary,compare_glb:=false)->void:
	# 22 骨样件仅供显式对照。它的 gallop 独立播放，下面的同名空锚点无法驱动蒙皮落蹄。
	var glb_deer:Node3D=Assets.instantiate(REINDEER_GLB) if compare_glb else null
	if glb_deer!=null:
		glb_deer.name="ReindeerGLB"
		# glTF 驯鹿正面朝 +Z，雪橇坐标系鹿首朝 +X，绕 Y 轴旋转 +90° 对齐
		glb_deer.rotation.y=PI*.5
		var shift_s:float=1.0 if root.name=="Deer0" else 0.96
		glb_deer.scale=Vector3.ONE*shift_s
		root.add_child(glb_deer)
		var ap:=glb_deer.find_child("AnimationPlayer",true,false) as AnimationPlayer
		if ap!=null:
			if ap.has_animation("gallop"):
				ap.get_animation("gallop").loop_mode=Animation.LOOP_LINEAR
				ap.play("gallop")
			elif ap.get_animation_list().size()>0:
				ap.play(ap.get_animation_list()[0])
		var rz_abs:=.19
		_joint(root,"TackL",Vector3(.16,.875,rz_abs))
		_joint(root,"TackR",Vector3(.16,.875,-rz_abs))
		_joint(root,"Bell",Vector3(.48,1.02,0.))
		var head_pivot:=Vector3(.50,1.24,0.)
		var head:=_joint(root,"Head",head_pivot)
		_joint(head,"Nose",Vector3(.967,1.315,0.)-head_pivot)
		for s:float in SIDES:
			_joint(head,"EarL" if s>0. else "EarR",Vector3(.533,1.465,s*.076)-head_pivot)
		for j in 4:
			var fore:=j<2
			var side:=1. if j%2==0 else -1.
			var lpos:=Vector3(.32 if fore else -.33,.86,(.112 if fore else .119)*side)
			var joint_c:=Vector3(.35,.48,lpos.z) if fore else Vector3(-.385,.47,lpos.z)
			var sole_c:=Vector3(.35,0.,lpos.z) if fore else Vector3(-.345,0.,lpos.z)
			var leg:=_joint(root,"L%d"%j,lpos)
			var shin:=_joint(leg,"Shin",joint_c-lpos)
			_joint(shin,"Hoof",sole_c-joint_c)
			_joint(shin,"Sole",sole_c-joint_c)
		return
	# 正片让头、腿、蹄和肩扣随放映时间一起运动。两只鹿各自保留稳定的毛色。
	var shift:=-.023 if root.name=="Deer0" else .046
	var coat_top := _deer_tintc("88422d",shift)
	var coat_mid := _deer_tintc("bf7144",shift)
	var coat_belly := _deer_tintc("ffe0b4",shift)
	var k := Winter.new()
	var sections := _deer_sections()
	var body_pts:Array = []
	var body_rt:Array = []
	var body_rs:Array = []
	var body_rb:Array = []
	for line:Array in sections:
		body_pts.append(Vector3(line[0],line[1],0))
		body_rt.append(line[2])
		body_rs.append(line[3])
		body_rb.append(line[4])
	var bt:Array = []
	var bm:Array = []
	var bb:Array = []
	for i in sections.size():
		bt.append(coat_top)
		bm.append(coat_mid)
		bb.append(coat_belly)
	k.coat=BODY
	_deer_loft(k,body_pts,body_rt,body_rs,body_rb,bt,bm,bb,4,32,true,true)
	# 自然短尾下垂贴臀：上深下浅。
	_deer_loft(k,[Vector3(-.545,.92,0),Vector3(-.6,.91,0),Vector3(-.635,.87,0),Vector3(-.645,.838,0)],
		[.034,.034,.026,.017],[.032,.03,.024,.014],[.034,.034,.026,.017],
		[_deer_tintc("954831",shift),_deer_tintc("954831",shift),_deer_tintc("954831",shift),_deer_tintc("954831",shift)],
		[coat_mid,coat_mid,coat_mid,coat_mid],
		[_deer_tintc("ffebc8",shift),_deer_tintc("ffebc8",shift),_deer_tintc("ffebc8",shift),_deer_tintc("ffebc8",shift)],3,14,true,true)
	# 喉胸白色长毛直接长在颈部曲面，颈背与胸骨以不同弧度汇入肩峰。
	k.coat=THROAT
	var neck_pts:Array = [Vector3(.297,.856,0),Vector3(.324,.99,0),Vector3(.381,1.116,0),Vector3(.43,1.229,0),Vector3(.469,1.307,0),Vector3(.545,1.395,0)]
	var nrt:Array = [.182,.192,.161,.131,.116,.081]
	var nrs:Array = [.18,.169,.144,.126,.113,.082]
	var nrb:Array = [.205,.203,.182,.159,.128,.082]
	var nt:Array = []
	var nm_arr:Array = []
	var nb:Array = []
	for i in neck_pts.size():
		nt.append(_deer_tintc("994d31",shift))
		nm_arr.append(coat_mid.lerp(_deer_tintc("e9ac76",shift),smoothstep(.0,3.,i)*.82))
		nb.append(_deer_tintc("ffedd0",shift*.15))
	var neck_d := _deer_loft(k,neck_pts,nrt,nrs,nrb,nt,nm_arr,nb,5,32,true,true)
	k.coat=Vector2.ZERO
	var front:=_deer_collar(k,neck_d)
	# 红色肩带与金扣跟随加厚躯干表面贴合，两枚 Tack 分居左右且在各铜环中心（|z|>=.16）。
	var rz_abs := maxf(.175,absf(_deer_body_side(sections,.16,.875,1.,0.).z)+.014)
	var belly_sec := _deer_torso_at(sections,.11)
	var belly_y:float = belly_sec.x-belly_sec.w
	for s:float in SIDES:
		var ring_c := Vector3(.16,.875,s*rz_abs)
		_deer_cord(k,[Vector3(.352,1.112,s*.159),_deer_body_side(sections,.275,.99,s,.012),_deer_body_side(sections,.21,.93,s,.012),ring_c+Vector3(.008,.032,-s*.01)],.03,RED,5,10)
		_deer_cord(k,[ring_c+Vector3(-.01,-.03,-s*.008),_deer_body_side(sections,.13,.78,s,.012),_deer_body_side(sections,.11,.735,s,.011),Vector3(.11,belly_y,0)],.028,RED,5,10)
		var pad_p := _deer_body_side(sections,.16,.875,s,.006)
		_deer_bead(k,pad_p,Vector3(.102,.12,.018),"6e2b2d")
		k.ring(_deer_pv(k,ring_c),.1,.02,GOLD,Z)
		k.dot(_deer_pv(k,ring_c+Vector3(.024,.022,s*.008)),.021,LIT)
		for i in 3:
			k.dot(_deer_pv(k,_deer_body_side(sections,.29-.036*i,1.0-.04*i,s,.014)),.017,GOLD)
	# 项圈前下方的红金挂带与铃铛挂环，落在浅色胸毛前。
	var bell_top := front+Vector3(.024,-.129,0.)
	_deer_cord(k,[front,front+Vector3(.013,-.043,0.),bell_top],.027,"b21b2d",4,8)
	k.ring(bell_top+UP*.019,.047,.013,GOLD,Z)
	k.b.finish(root,mats,[])
	_joint(root,"TackL",Vector3(.16,.875,rz_abs))
	_joint(root,"TackR",Vector3(.16,.875,-rz_abs))
	# 红金铃铛。
	var bell := _joint(root,"Bell",bell_top)
	bell.scale=Vector3.ONE*.76
	k = Winter.new()
	k.shape([[0,-.152,0,.001,.001],[0,-.153,0,.078,.078],[0,-.149,0,.08,.08],[0,-.126,0,.07,.07],[0,-.068,0,.056,.056],[0,-.038,0,.04,.04],[0,-.03,0,.004,.004]],GOLD)
	k.ring(k.p(0,-.147,0),.184,.026,LIT)
	k.ring(k.p(0,-.106,0),.142,.012,BRONZE)
	k.ring(k.p(0,-.025,0),.052,.014,GOLD,X)
	k.dot(k.p(0,-.162,0),.062,BRONZE)
	k.dot(k.p(.036,-.062,.04),.022,LIT,true)
	k.b.finish(bell,mats,[])
	# 以颈骨顶端为转轴，鼻端锚点同时给呼气和相机校验使用。
	var head_pivot := Vector3(.50,1.24,0)
	var head := _joint(root,"Head",head_pivot)
	k = Winter.new()
	k.origin = -head_pivot
	_deer_head(k,shift)
	k.b.finish(head,mats,[])
	_joint(head,"Nose",Vector3(.967,1.315,0)-head_pivot)
	for s:float in SIDES:
		var root_p:=Vector3(.533,1.465,s*.076)
		var ear:=_joint(head,"EarL" if s>0 else "EarR",root_p-head_pivot)
		var leaf:=Winter.new()
		leaf.origin=-root_p
		leaf.coat=EAR
		_deer_ear(leaf,s,_deer_tintc("ac643e",shift))
		leaf.b.finish(ear,mats,[])
	# L0..L3 / Shin / Hoof / Sole 层级与底部接地不变；上腿起点更深埋入肩胯肌团，小腿深毛色到分趾蹄。
	for j in 4:
		var fore := j<2
		var side := 1. if j%2==0 else -1.
		var lpos := Vector3(.32 if fore else -.33,.86,(.112 if fore else .119)*side)
		var joint_c := Vector3(.35,.48,lpos.z) if fore else Vector3(-.385,.47,lpos.z)
		var sole_c := Vector3(.35,0.,lpos.z) if fore else Vector3(-.345,0.,lpos.z)
		var leg := _joint(root,"L%d"%j,lpos)
		var ku := Winter.new()
		ku.origin = -lpos
		ku.coat=LEGS
		var knee_c := _deer_tintc("a95f3e",shift)
		if fore:
			_deer_loft(ku,[Vector3(.318,.936,lpos.z*.751),lpos,Vector3(.335,.69,lpos.z),Vector3(.346,.58,lpos.z),joint_c],
				[.059,.106,.064,.045,.043],[.038,.079,.054,.043,.039],[.052,.1,.068,.047,.043],
				[coat_mid,coat_mid,coat_mid,coat_mid,knee_c],[coat_mid,coat_mid,coat_mid,coat_mid,knee_c],[coat_mid,coat_mid,coat_mid,coat_mid,knee_c],4,18,true,false)
		else:
			_deer_loft(ku,[Vector3(-.335,.937,lpos.z*.634),lpos,Vector3(-.315,.7,lpos.z),Vector3(-.35,.585,lpos.z),joint_c],
				[.065,.144,.089,.05,.044],[.044,.082,.062,.045,.04],[.059,.126,.084,.05,.044],
				[coat_mid,coat_mid,coat_mid,coat_mid,knee_c],[coat_mid,coat_mid,coat_mid,coat_mid,knee_c],[coat_mid,coat_mid,coat_mid,coat_mid,knee_c],4,18,true,false)
		_deer_bead(ku,joint_c,Vector3(.082,.09,.076),knee_c.darkened(.13).to_html(false))
		ku.b.finish(leg,mats,[])
		var shin := _joint(leg,"Shin",joint_c-lpos)
		var ks := Winter.new()
		ks.origin = -joint_c
		ks.coat=LEGS
		_deer_bead(ks,joint_c,Vector3(.078,.086,.072),knee_c.darkened(.13).to_html(false))
		var d1 := _deer_tintc("734133",shift*.5)
		var d2 := _deer_tintc("572f2a",shift*.5)
		var d3 := _deer_tintc("462527",shift*.5)
		# 落地时蹄底保持水平，小腿末端埋入两趾之间，给踝部转动留出重叠。
		var ankle:=sole_c+UP*.036
		if fore:
			_deer_loft(ks,[joint_c+UP*.005,Vector3(.35,.39,lpos.z),Vector3(.35,.28,lpos.z),Vector3(.35,.15,lpos.z),ankle],
				[.04,.032,.026,.027,.031],[.037,.03,.025,.026,.029],[.04,.032,.026,.027,.031],
				[knee_c,d1,d2,d2,d3],[knee_c,d1,d2,d2,d3],[knee_c,d1,d2,d2,d3],4,16,true,true)
		else:
			_deer_loft(ks,[joint_c+UP*.005,Vector3(-.372,.38,lpos.z),Vector3(-.358,.27,lpos.z),Vector3(-.348,.15,lpos.z),ankle],
				[.039,.031,.025,.027,.03],[.036,.029,.024,.026,.028],[.039,.031,.025,.027,.03],
				[knee_c,d1,d2,d2,d3],[knee_c,d1,d2,d2,d3],[knee_c,d1,d2,d2,d3],4,16,true,true)
		for s:float in SIDES:
			_deer_bead(ks,Vector3(sole_c.x-.024,.088,lpos.z+s*.014),Vector3(.018,.024,.016),"39212a")
		ks.b.finish(shin,mats,[])
		var hoof := _joint(shin,"Hoof",sole_c-joint_c)
		var kh := Winter.new()
		kh.origin = -sole_c
		_deer_hoof(kh,sole_c.x,lpos.z)
		kh.b.finish(hoof,mats,[])
		_joint(shin,"Sole",sole_c-joint_c)
