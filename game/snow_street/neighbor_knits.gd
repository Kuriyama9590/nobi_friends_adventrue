extends RefCounted
## 冬衣和林地街坊的小爪。单位与居民骨架相同，所有轮廓从同一组纵向截面放样。
const N:=24

# 截面按高度、侧向中心、前后中心、半宽、半深排列。
static func _fabric(b,key:String,rows:Array,paint:String,side:=1,grooves:=false,wool:=false)->void:
	if b.profiles.has(key):
		b.part(b.profiles[key],Vector3.ZERO,paint,Basis.from_scale(Vector3(side,1,1)))
		return
	var count:=48 if (grooves or wool) else N
	var points:=PackedVector3Array()
	for row:Array in rows:
		for i in count:
			var a:=i*TAU/count
			var u:=sin(a)
			var v:=cos(a)
			var tuck:=1.
			var lift:=0.
			if grooves and v>.44:
				tuck-=.096*exp(-pow((absf(u)-.38)/.092,2.))*smoothstep(.021,.05,row[0])*(1.-smoothstep(.083,.132,row[0]))
			if wool:
				tuck+=.005*sin(11.*a+.78)+.004*cos(17.*a)
				lift=.004*sin(4.*a+.582)+.005*u
			points.append(Vector3(row[1]+u*row[3]*tuck,row[0]+lift,row[2]+v*row[4]*tuck))
	b.part(b.loft(key,points,count),Vector3.ZERO,paint,Basis.from_scale(Vector3(side,1,1)))

static func arm(b,species:int,side:int,coat:String,shade:String,sleeve:String,cuff:String)->void:
	# 肩在绒衣里，肘尖向后，腕部收细并向前弯，收口的线边缝在袖子上。
	_fabric(b,"wood-sleeve",[
		[.358,.568,.12,.045,.055],[.372,.57,.113,.096,.091],[.404,.555,.091,.112,.128],
		[.453,.528,.069,.124,.15],[.487,.497,.056,.128,.144],[.533,.461,.031,.112,.116],
		[.552,.423,.023,.074,.069],[.56,.405,.023,.018,.018]],"f"+sleeve,side)
	var p:=Vector3(.58*side,.395,.145)
	var elbow:=Basis(Quaternion(Vector3.UP,Vector3(-.31*side,.42,-.724).normalized()))
	b.oval(p,Vector3(.23,.117,.218),"f"+cuff,elbow)
	b.cyl(p+elbow.y*.023,Vector3(.224,.018,.22),"f"+sleeve,elbow)
	var warm:="j"+("dbab81" if species==6 else shade)
	_fabric(b,"wood-mitt",[
		[.245,.583,.211,.009,.011],[.252,.584,.21,.048,.052],[.278,.588,.211,.085,.082],
		[.317,.59,.206,.098,.098],[.36,.592,.192,.097,.104],[.405,.588,.175,.077,.086],
		[.444,.568,.141,.044,.031]],warm,side)
	b.oval(Vector3(.527*side,.352,.254),Vector3(.085,.117,.094),warm,Basis(Vector3.BACK,side*.411))
	var seam:="j"+("b17a55" if species==6 else Color(shade).darkened(.19).to_html(false))
	for i in [-1,1]:
		b.rod(Vector3(.59*side+.026*i,.273,.28),Vector3(.59*side+.029*i,.307,.302),.004,seam)

static func foot(b,species:int,side:int,coat:String,shade:String)->void:
	# 脚趾上方有两道浅凹，趾线顺着脚背弧度消失。脚踝向上伸入大衣。
	var ink:="j"+("b57850" if species==6 else shade)
	_fabric(b,"wood-step",[
		[.001,.368,.109,.095,.152],[.012,.37,.114,.124,.185],[.034,.371,.122,.131,.198],
		[.053,.371,.122,.133,.20],[.077,.371,.121,.13,.199],[.087,.37,.115,.128,.189],
		[.109,.371,.098,.124,.167],[.132,.37,.074,.118,.138],[.161,.366,.049,.108,.111],
		[.208,.352,.03,.109,.113],[.275,.326,.013,.118,.119]],ink,side,true)
	_fabric(b,"wood-sock",[
		[.126,.371,.057,.114,.14],[.137,.371,.061,.122,.142],[.157,.368,.057,.121,.137],
		[.186,.362,.044,.118,.134],[.201,.356,.041,.104,.123]],"f"+("f3cea3" if species==6 else "a69682"),side)
	for s in [-1,1]:
		var x:float=side*.371+s*.047
		b.rod(Vector3(x,.042,.294),Vector3(x,.08,.289),.004,"j"+shade)

static func dress(b,species:int,dye:String,uid:int)->void:
	var cloth:="f"+dye.left(6)
	var trim:="f"+dye.right(6)
	var dark:="f"+Color(dye.left(6)).darkened(.14).to_html(false)
	var edge:="f"+Color(dye.right(6)).lightened(.265).to_html(false)
	_fabric(b,"bell-coat",[
		[.133,0,0,.427,.27],[.144,0,0,.51,.352],[.169,0,0,.542,.379],[.215,0,0,.552,.39],
		[.284,0,0,.573,.407],[.361,0,0,.587,.419],[.422,0,0,.57,.411],[.474,0,0,.541,.391],
		[.543,0,0,.49,.351],[.604,0,0,.423,.302],[.653,0,0,.302,.249]],cloth,1,false,true)
	_fabric(b,"coat-rib",[
		[.128,0,0,.471,.33],[.132,0,0,.511,.357],[.151,0,0,.542,.381],[.175,0,0,.554,.389],
		[.183,0,0,.552,.387],[.19,0,0,.53,.374]],dark,1,false,true)
	_fabric(b,"hem-gilt",[[.188,0,0,.55,.389],[.202,0,0,.555,.391]],trim,1,false,true)
	# 围脖后颈扎实，前襟自然压低，亮边与暗边分别沿受力的上下沿走。
	_fabric(b,"winter-cowl",[
		[.448,0,.014,.488,.369],[.454,0,.012,.568,.417],[.48,0,.012,.604,.456],
		[.503,0,.012,.613,.458],[.552,0,.014,.601,.453],[.576,0,.01,.579,.429],
		[.6,0,.007,.527,.403],[.616,0,0,.417,.314]],trim,1,false,true)
	_fabric(b,"cowl-braid",[
		[.471,0,.012,.601,.453],[.478,0,.012,.611,.461],[.489,0,.012,.611,.463],
		[.493,0,.012,.603,.453]],edge,1,false,true)
	var side:=1 if uid%2==0 else -1
	if species in [6,7,10]:
		_fabric(b,"scarf-end",[
			[.24,.285,.376,.063,.029],[.254,.285,.379,.079,.039],[.347,.272,.399,.086,.046],
			[.408,.251,.412,.09,.047],[.484,.238,.405,.101,.041],[.553,.223,.395,.067,.026]],trim,side)
		for i in 2:
			b.soft(Vector3(.285*side,.266+i*.032,.418+i*.009),Vector3(.135,.016,.016),edge)
		for i in 5:
			var x:float=.285*side+(i-2)*.029
			b.rod(Vector3(x,.248,.381),Vector3(x+.016*side,.205+.005*(i%2),.392),.009,edge)
	if species==9:
		# 胸前一朵奶白雪花，衣摆的菱格从背后也能看到。
		for i in 6:
			var a:=i*PI/3.
			var p:=Vector3(0.,.34,.423)
			var u:=Vector3(sin(a),cos(a),-.074)
			var v:=Vector3(u.y,-u.x,0.)
			b.rod(p,p+.089*u,.009,"fffe7bc")
			for s in [-1,1]:b.rod(p+.051*u,p+.074*u+.023*v*s,.008,"ffff3d9")
		for i in 20:
			var a:=TAU*(i+.5)/20.
			b.soft(Vector3(.565*sin(a),.262,.402*cos(a)),Vector3(.044,.044,.026),edge,Basis(Vector3.UP,a)*Basis(Vector3.BACK,.785))
	elif species in [8,11]:
		b.soft(Vector3(0.,.348,.409),Vector3(.037,.236,.028),dark)
		for y in [.294,.391]:
			for s in [-1,1]:
				b.oval(Vector3(.108*s,y,.414),Vector3(.091,.058,.028),dark)
				b.rod(Vector3(.116*s,y,.428),Vector3(0.,y,.441),.011,"fffe7bc")
			b.rod(Vector3(-.046,y-.011,.452),Vector3(.048,y+.009,.452),.018,"wdc9856")
	else:
		for y in [.273,.391]:
			var z:=.409 if y<.3 else .421
			b.oval(Vector3(0.,y,z),Vector3(.081,.081,.027),dark)
			b.oval(Vector3(0.,y,z+.014),Vector3(.069,.069,.029),"we5b16c")
			for s in [-1,1]:b.ball(Vector3(.012*s,y,z+.029),Vector3.ONE*.009,"975334")
		var seam:=Basis(Vector3.UP,-.361*side)
		b.soft(Vector3(-.266*side,.298,.357),Vector3(.174,.113,.045),dark,seam)
		b.soft(Vector3(-.266*side,.34,.373),Vector3(.189,.029,.048),trim,seam)

# 工作围裙贴合肚子的弧度，肩带和口袋在胸前，背后的两根棉绳绕开尾根。
static func uniform_coat(b,dye:String,uid:int)->void:
	var main:="f"+dye.left(6)
	var cuff:="f"+dye.right(6)
	var shade:="f"+Color(dye.left(6)).darkened(.146).to_html(false)
	var linen:="f"+Color(dye.left(6)).lerp(Color("fff0d2"),.179).to_html(false)
	_fabric(b,"wool-overcoat",[
		[.118,0,0,.422,.279],[.143,0,0,.513,.356],[.18,0,0,.55,.38],[.337,0,0,.575,.403],
		[.419,0,0,.563,.397],[.477,0,0,.54,.371],[.567,0,0,.479,.326],[.639,0,0,.333,.209]],main,1,false,true)
	_fabric(b,"apron-band",[
		[.319,0,0,.57,.405],[.328,0,0,.584,.413],[.364,0,0,.584,.415],[.374,0,0,.569,.405]],cuff,1,false,true)
	_fabric(b,"work-scarf",[
		[.475,0,0,.508,.383],[.489,0,0,.572,.425],[.525,0,0,.575,.43],[.593,0,0,.551,.409],[.613,0,0,.475,.354]],cuff,1,false,true)
	if not b.profiles.has("apron-fold"):
		# 前后一层薄布，两端折进去压缝，背层收进上衣内部。
		const N:=32
		var points:=PackedVector3Array()
		for row:Array in [[.119,.488,.351,1.26],[.146,.549,.396,1.232],[.23,.586,.417,1.159],[.34,.596,.425,1.113],[.358,.593,.426,1.1],[.37,.596,.426,.626],[.422,.578,.417,.62],[.477,.562,.39,.586],[.492,.56,.388,.586]]:
			for j in N:
				var t:float=2.*float(j if j<16 else N-j-1)/15.-1.
				var a:float=t*row[3]
				var seam:float=.011 if j in [0,15,16,31] else 0.
				var rise:float=.009*cos(a*14.)*(1.-smoothstep(.13,.342,row[0]))
				var rad:float=1.+seam+rise-(.057 if j>=16 else 0.)
				points.append(Vector3(sin(a)*row[1]*rad,row[0]+.009*t*t,cos(a)*row[2]*rad))
		b.loft("apron-fold",points,N)
	b.part(b.profiles["apron-fold"],Vector3.ZERO,linen)
	for side in [-1,1]:
		b.rod(Vector3(side*.265,.453,.343),Vector3(side*.326,.586,.187),.036,shade)
		b.oval(Vector3(side*.267,.468,.351),Vector3(.046,.047,.033),"md2a456")
		b.oval(Vector3(side*.079,.336,-.425),Vector3(.161,.079,.054),cuff,Basis(Vector3.FORWARD,side*.434))
	b.oval(Vector3(.0,.343,-.433),Vector3(.072,.068,.059),cuff)
	b.soft(Vector3(-.124,.262,.421),Vector3(.204,.139,.027),shade,Basis(Vector3.UP,-.159))
	b.soft(Vector3(-.124,.316,.437),Vector3(.221,.033,.027),cuff,Basis(Vector3.UP,-.159))
	var pin:=Vector3(.156,.406,.415)
	b.soft(pin,Vector3(.194,.08,.026),"pfae4b9",Basis(Vector3.UP,.172))
	for i in 3:
		var off:=Vector3(-.057+i*.056,.004*(i-1),.014-i*.008)
		b.oval(pin+off+Vector3.BACK*.013,Vector3(.039,.041,.015),["mca7e48","fb9543a","f2c705f"][(i+uid)%3])

# 徽章的背衬。保留额顶绒毛与耳朵，发带跟着椭圆的额头收紧，下面翻一圈浅色包边。
static func headband(b,zone:int,dye:String)->void:
	var high:=zone in [15,25,27]
	var edge:=.269 if high else .223
	var key:="counter-headband-high" if high else "counter-headband-low"
	var linen:="f"+dye.left(6)
	var piping:="f"+dye.right(6)
	var rows:=[]
	for offset in [[0.,.003],[.009,.032],[.035,.044],[.113,.044],[.151,.028],[.158,-.012]]:
		var h:float=edge+offset[0]
		var curve:=sqrt(1.-pow((h-.07)/.65,2.))
		var w:=.83*curve*(1.-.086*(h-.07)/.65)
		rows.append([h,0.,.008,w+offset[1],.656*curve+offset[1]])
	_fabric(b,key,rows,linen,1,false,true)
	var rim:=[]
	for i in [0,1,2]:
		var r:Array=rows[i].duplicate()
		r[0]+=.007
		r[3]+=.009
		r[4]+=.009
		rim.append(r)
	_fabric(b,key+"-hem",rim,piping,1,false,true)
	# 低处给胸针留位置，再让布料的小线脚绕到耳后。
	for i in range(-2,3):
		var h:=edge+.117
		var curve:=sqrt(1.-pow((h-.07)/.65,2.))
		var a:=i*.099
		b.oval(Vector3(.78*sin(a),h,.008+(.656*curve+.046)*cos(a)),Vector3(.043,.014,.012),piping,Basis(Vector3.UP,a))
