extends RefCounted
## 街景细节与外壳同源，主屋、街坊的原点见一户建.js 和街坊.js。局部坐标面朝街道。
## 门阶净空、花箱和原灯位都不变。柱脚和雨樋贴在墙内，挑出的木件都在门楣以上。
const DARK:="w50332b"
const BEAM:="w845139"
const HONEY:="wac7146"
const COPPER:="mc28553"
const BRASS:="me5b664"
const IRON:="m465061"
const ZINC:="m63747d"
const SLATE:="g414961"
const SNOW:="sf2f7ff"
const FACE:=Basis(Vector3(1,0,0),Vector3(0,0,1),Vector3(0,-1,0))
const ROWS:=[
	[-3.,-32.,PI,2.36,6.2,"p7e4a3e"],[23.,-32.,PI,2.87,-6.2,"p476862"],
	[-13.,39.6,PI,2.65,0.,"p9c6248"],[25.,39.6,PI,2.14,6.2,"p546379"],
	[-16.,14.,0.,2.51,6.2,"p56695b"],[36.,14.,0.,2.13,0.,"p8e533c"]]

static func build(b)->void:
	_house(b)
	_neighbors(b)

# 前端卷起的圆瓦、檐口和略有下垂的积雪。ridgeline 为檐板前上沿，瓦片从板后搭上来。
static func eave(b,at:Vector3,width:float,slope:float,depth:float,tint:=SLATE,timber:=DARK)->void:
	var tilt:=Basis(Vector3.RIGHT,slope)
	var count:=roundi(width/.34)
	var step:=width/count
	b.box(at+Vector3(0.,-.125,-.074),Vector3(width,.183,.156),timber)
	b.box(at+Vector3(0.,-.072,.016),Vector3(width+.048,.051,.037),tint)
	for i in count:
		var x:=step*(i+.5)-width*.5
		var p:=at+Vector3.RIGHT*x
		var color:=tint if (i*31+count)%7>1 else ("g536076" if tint==SLATE else "g58505a")
		var offset:=.104+.023*sin(i*24.5+at.x)
		b.tile(p+tilt*Vector3(0.,-.014+.006*sin(i*4.306),offset-depth*.5),Vector3(step*.886,.179,depth),color,tilt)
	var runs:=maxi(1,roundi(width/3.9))
	for i in runs:
		b.snow(at+tilt*Vector3(width*((i+.5)/runs-.5),.119,-.101),Vector3(width/runs+.003,.34,.509),i,tilt)
	# 檐下出挑的椽头和端部箍带。
	for i in range(1,count,3):
		var p:=at+Vector3((i+.53)*step-width*.5,-.16,-.406)
		b.box(p,Vector3(.152,.164,.784),BEAM,tilt)
		b.box(p+tilt*Vector3(0.,0.,.326),Vector3(.164,.18,.061),tint,tilt)
		b.box(p+tilt*Vector3(0.,0.,.393),Vector3(.102,.1,.013),HONEY,tilt)

static func corbel(b,p:Vector3,depth:float,height:float,wood:=BEAM)->void:
	# p 在墙上，托着水平横梁的上表面。
	b.box(p+Vector3(0.,-height*.5,.04),Vector3(.112,height,.124),wood)
	b.box(p+Vector3(0.,-.064,depth*.5),Vector3(.129,.128,depth),wood)
	var knee:=Vector3(0.,height*.74,depth*.72)
	b.box(p+Vector3(0.,-height*.48,.083+depth*.36),Vector3(.09,knee.length(),.09),wood,Basis(Quaternion(Vector3.UP,knee.normalized())))
	b.cyl(p+Vector3(0.,-height+.059,.11),Vector3(.057,.031,.057),BRASS,FACE)

static func _gable(b,x:float,peak:float,z:float,width:float,run:float,rise:float)->void:
	var tilt:=atan(rise)
	for d:int in [-1,1]:
		var a:=Basis(Vector3.RIGHT,tilt*d)
		var start:=Vector3(x,peak-run*rise,z+d*run)
		# 雪层中露出几行错缝瓦垄，压住山墙收边。
		var beam_len:=run/cos(tilt)
		for edge:int in [-1,1]:
			var side:=start+Vector3.RIGHT*edge*width*.5
			b.box(side+a*Vector3(0.,.007,-d*beam_len*.5),Vector3(.174,.346,beam_len+.22),SLATE,a)
			b.box(side+a*Vector3(0.,.2,-d*beam_len*.5),Vector3(.191,.055,beam_len+.12),ZINC,a)
			b.box(side+a*Vector3(edge*.084,-.128,-d*beam_len*.5),Vector3(.036,.044,beam_len+.203),COPPER,a)
		if d==1:
			eave(b,start+Vector3(0.,.122,.082),width,.27,.84)
		else:
			b.box(start+Vector3(0.,-.072,-.12),Vector3(width,.225,.115),DARK)
			for i in 5:
				b.snow(start+Vector3(width*(i-2)/5.,.187,-.034),Vector3(width/5.,.313,.383),i,Basis(Vector3.UP,PI))
		# 雪挡由弯脚固定在下坡面，留缝供融雪排走。几段被扫到挡片的雪仍然很薄。
		for r in 2:
			var along:=1.22+r*3.69
			var guard:=start+a*Vector3(0.,.426,-d*along)
			var length:=width-.603
			b.box(guard,Vector3(length,.111,.077),ZINC,a)
			b.box(guard+a*Vector3(0.,.048,.023*d),Vector3(length,.03,.106),IRON,a)
			for i in 13:
				var foot:=guard+Vector3.RIGHT*(i-6)*length/12.65
				b.box(foot+a*Vector3(0.,-.095,.062*d),Vector3(.075,.275,.069),IRON,a)
				b.box(foot+a*Vector3(0.,.004,.059*d),Vector3(.079,.135,.078),COPPER,a)
			for i in 7:
				if (i+4*r)%3==1:continue
				var l:float=length/7.*(.61+.367*cos(8.*i+r))
				b.snow(guard+a*Vector3(length*(i-3)/7.,.032,-.156*d),Vector3(l,.167,.473),i,a if d>0 else a*Basis(Vector3.UP,PI))
		for i in 9:
			var c:=start+a*Vector3(width*(i-4.)/9.,.254,-d*(.97+float((i+1)%4)*1.68))
			b.ball(c,Vector3(2.569,.209,1.21),SNOW,a)
	var roll:=Vector3(x,peak+.161,z)
	var axis:=Basis(Vector3.FORWARD,PI*.5)
	b.cyl(roll,Vector3(.426,width+.52,.426),SLATE,axis)
	for i in 22:
		b.cyl(roll+Vector3((i-10.5)*width/21.,0,0),Vector3(.46,.066,.46),ZINC,axis)
	for d:int in [-1,1]:
		var cap:=roll+Vector3.RIGHT*d*(width*.5+.248)
		b.cyl(cap,Vector3(.518,.086,.518),SLATE,axis)
		b.cyl(cap+Vector3.RIGHT*d*.05,Vector3(.33,.041,.33),COPPER,axis)
	for i in 5:
		b.snow(roll+Vector3((i-2)*width/5.,.213,0.),Vector3(width/5.,.297,.479),i)

static func _brick_flue(b,x:float,z:float,y:float)->void:
	# 烟囱和客厅炉膛在同一竖轴。错缝砌砖、铅皮泛水，顶上空心。
	var base:=Vector3(x,y,z)
	b.box(base+Vector3.UP*.612,Vector3(.803,1.24,.733),"8d8378")
	b.box(base,Vector3(1.062,.16,1.003),ZINC)
	for row in 7:
		for face:int in [-1,1]:
			var ty:=.113+.171*row
			for i in 3:
				var x1:=clampf(-.45-.19*(row%2)+i*.45,-.45,.45)
				var x2:=minf(.45,x1+.45) if row%2==0 else minf(.45,-.64+(i+1)*.45)
				if x2-x1<.05:continue
				var paint:String=["a45b45","b57256","864535","984835"][(i+face+row*3+2)%4]
				b.soft(base+Vector3((x1+x2)*.5,ty,.37*face),Vector3(x2-x1-.013,.16,.105),paint)
				b.box(base+Vector3(.407*face,ty,(x1+x2)*.353),Vector3(.092,.16,(x2-x1)*.70-.012),paint)
	var brim:=base+Vector3.UP*1.281
	b.box(brim,Vector3(1.043,.117,.997),"695255")
	b.box(brim+Vector3.UP*.072,Vector3(.852,.034,.773),"302737")
	for face:int in [-1,1]:
		b.box(brim+Vector3(.424*face,.154,0),Vector3(.14,.198,.916),"925241")
		b.box(brim+Vector3(0,.154,.376*face),Vector3(.715,.198,.16),"ad614d")
		b.soft(brim+Vector3(.424*face,.277,0),Vector3(.2,.098,.935),SNOW)
		b.soft(brim+Vector3(0,.276,.376*face),Vector3(.767,.087,.205),SNOW)

static func _pipe(b,p:Vector3,h:float,z:float)->void:
	b.rod(p+Vector3.UP*.18,p+Vector3.UP*h,.069,ZINC)
	b.rod(p+Vector3.UP*h,p+Vector3(0.,h+.237,z),.075,ZINC)
	b.rod(p+Vector3.UP*.18,p+Vector3(0.,.106,.102),.078,IRON)
	for i in 4:
		var ring:=p+Vector3.UP*(.437+i*(h-.64)/3.)
		b.cyl(ring,Vector3(.166,.08,.166),IRON)
		b.box(ring+Vector3(0.,0.,-.087),Vector3(.247,.054,.105),IRON)
		b.cyl(ring+Vector3.UP*.03,Vector3(.173,.016,.173),COPPER)

static func _shutters(b,p:Vector3,width:float,height:float,color:String,full:bool)->void:
	# 两片贴墙折起的百叶，插销、黑铁合页，窗格边缘留一条窄亮面。
	for side:int in [-1,1]:
		var at:=p+Vector3.RIGHT*(width*.5+.073)*side
		b.box(at+Vector3(0.,0.,.177),Vector3(.046,height+.096,.074),HONEY)
		if not full:continue
		var leaf:=at+Vector3(.304*side,0.,.096)
		b.box(leaf,Vector3(.429,height,.071),DARK)
		for n in 3:
			b.box(leaf+Vector3((n-1)*.136,0.,.037),Vector3(.128,height-.032,.048),color)
		for d:int in [-1,1]:
			var rail:=leaf+Vector3(0.,height*.392*d,.076)
			b.box(rail,Vector3(.438,.098,.048),color)
			b.box(rail+Vector3(-.14*side,0.,.035),Vector3(.226,.052,.022),IRON)
			b.cyl(rail+Vector3(-.237*side,0.,.044),Vector3(.038,.134,.038),IRON)
			b.cyl(rail+Vector3(-.082*side,0.,.052),Vector3(.028,.018,.028),BRASS,FACE)
	var lintel:=p+Vector3(0.,height*.5+.105,.211)
	b.box(lintel,Vector3(width+.354,.049,.122),BEAM)
	b.box(lintel+Vector3(0.,-.045,-.025),Vector3(width+.198,.027,.063),HONEY)
	var sill:=p+Vector3(0.,-height*.5-.082,.224)
	b.box(sill,Vector3(width+.317,.044,.12),DARK)
	for side:int in [-1,1]:
		var catch:=p+Vector3(.053*side,-.147,.173)
		b.box(catch,Vector3(.056,.103,.027),COPPER)
		b.cyl(catch+Vector3(0.,0.,.02),Vector3(.036,.025,.036),BRASS,FACE)

static func _mail(b,p:Vector3,color:String)->void:
	var tilt:=Basis(Vector3.RIGHT,.236)
	b.soft(p,Vector3(.646,.502,.229),color)
	b.box(p+Vector3(0.,.206,.011),Vector3(.696,.099,.278),DARK)
	b.soft(p+Vector3(0.,.264,.037),Vector3(.761,.061,.33),color,tilt)
	b.snow(p+Vector3(0.,.309,.087),Vector3(.746,.105,.249),2,tilt)
	b.box(p+Vector3(0.,.089,.112),Vector3(.472,.082,.022),"432c29")
	b.box(p+Vector3(0.,.111,.137),Vector3(.516,.039,.051),COPPER,tilt)
	b.soft(p+Vector3(0.,-.084,.118),Vector3(.206,.118,.017),BRASS)
	b.soft(p+Vector3(0.,-.084,.133),Vector3(.171,.083,.015),"fff2d1")
	for s:int in [-1,1]:
		b.rod(p+Vector3(.085*s,-.045,.141),p+Vector3(0.,-.093,.141),.007,COPPER)
		b.cyl(p+Vector3(.245*s,-.178,.118),Vector3(.044,.016,.044),BRASS,FACE)

static func _stone(b,x:float,z:float,w:float,h:float)->void:
	var n:=ceili(w/.96)
	var span:=w/n
	for i in n:
		var color:String=["80777a","91827a","867e7b","82797c","977f70"][(i*3+floori(x))%5]
		b.soft(Vector3(x+(i-(n-1)*.5)*span,h*.5,z),Vector3(span-.009,h-.013,.169),color)
	b.box(Vector3(x,h,z),Vector3(w+.043,.052,.203),"a59282")

static func _house(b)->void:
	b.use("House")
	_gable(b,11.,9.593,7.5,19.806,7.35,.322)
	_brick_flue(b,10.904,6.686,9.578)
	eave(b,Vector3(11.,3.932,14.689),18.75,.094,.672)
	eave(b,Vector3(.704,3.934,14.706),2.86,.084,.647)
	eave(b,Vector3(14.,3.353,15.59),3.94,.116,1.521)
	# 门楣两侧托臂在两盏壁灯内侧，不越过门框。
	b.box(Vector3(14.,3.08,14.217),Vector3(2.548,.193,.237),DARK)
	b.box(Vector3(14.,2.991,14.222),Vector3(2.154,.048,.138),HONEY)
	b.box(Vector3(14.,3.09,15.301),Vector3(3.761,.195,.184),BEAM)
	for side:int in [-1,1]:
		var x:=14.+side*1.08
		corbel(b,Vector3(x,3.182,14.121),1.486,.741)
		for y:float in [.6,.69,2.862]:
			b.box(Vector3(x,y,14.113),Vector3(.209,.063,.229),IRON)
		for y:float in [.622,2.842]:
			b.cyl(Vector3(x,y,14.234),Vector3(.046,.044,.046),COPPER,FACE)
		b.box(Vector3(14.+side*.985,1.712,14.19),Vector3(.038,2.557,.071),HONEY)
		b.box(Vector3(14.+side*1.49,2.511,14.167),Vector3(.271,.803,.063),DARK)
		for k in 5:
			b.box(Vector3(14.+side*1.49,2.315+k*.097,14.414),Vector3(.259,.008,.01),"ba8048")
	for y:float in [.731,2.768]:
		b.box(Vector3(14.,y,14.15),Vector3(1.902,.079,.044),BEAM)
	b.box(Vector3(14.,.552,14.163),Vector3(1.913,.162,.068),DARK)
	b.box(Vector3(14.76,1.6,14.162),Vector3(.165,.775,.049),DARK)
	b.cyl(Vector3(14.76,1.609,14.235),Vector3(.047,.54,.047),BRASS)
	for h:float in [1.34,1.875]:
		b.cyl(Vector3(14.76,h,14.207),Vector3(.067,.121,.067),COPPER,FACE)
	_mail(b,Vector3(16.592,1.696,14.322),"pb03f30")
	_stone(b,6.415,14.069,12.87,.411)
	_stone(b,17.546,14.098,4.834,.414)
	for x:float in [3.11,9.04]:
		_shutters(b,Vector3(x,2.428,14.),3.998,1.641,"p536e65",true)
		for d:int in [-1,1]:
			corbel(b,Vector3(x+d*1.382,1.32,14.123),.478,.482,DARK)
			b.box(Vector3(x+d*1.517,1.464,14.592),Vector3(.065,.256,.036),IRON)
			b.cyl(Vector3(x+d*1.517,1.463,14.625),Vector3(.044,.03,.044),BRASS,FACE)
	b.box(Vector3(17.541,3.023,14.224),Vector3(4.764,.093,.08),DARK)
	b.box(Vector3(17.542,.763,14.217),Vector3(4.766,.133,.102),BEAM)
	_pipe(b,Vector3(19.755,0.,14.203),3.537,.446)
	_pipe(b,Vector3(.202,0.,14.168),3.551,.434)
	_pipe(b,Vector3(19.683,4.004,14.111),2.819,.624)

static func _neighbors(b)->void:
	b.use("Neighbors")
	for i in ROWS.size():
		var r:Array=ROWS[i]
		b.place(r[0],r[1],r[2])
		_gable(b,0.,6.28+r[3],-7.,20.976,7.55,r[3]/7.)
		eave(b,Vector3(0.,2.598,1.213),2.128,.134,1.08)
		for d:int in [-1,1]:
			var x:=d*6.2
			corbel(b,Vector3(.615*d,2.478,.052),.974,.565)
			b.box(Vector3(.613*d,1.271,.112),Vector3(.148,2.347,.123),BEAM)
			b.box(Vector3(.613*d,.336,.122),Vector3(.168,.417,.129),DARK)
			_shutters(b,Vector3(x,1.68,0.),3.65,1.3,r[5],true)
			if not is_equal_approx(x,r[4]):
				_shutters(b,Vector3(x,4.14,0.),3.01,1.22,r[5],i%2==0)
			_stone(b,5.447*d,.207,9.15,.291)
			for k in 2:
				var v:=Vector3(float(r[4])+d*(1.34-k*.19),2.981,.056)
				if k==0:corbel(b,v,1.123,.614,DARK)
				else:b.box(v+Vector3(0.,-.057,.554),Vector3(.072,.132,1.303),BEAM)
			_pipe(b,Vector3(9.564*d,0.,.14),5.56,.418)
			# 转角板墙两道盖缝，山墙侧伸到屋背，避开侧窗。
			for j in range(1,14):
				if j in [6,7,8]:continue
				b.box(Vector3(d*10.031,2.951,-j),Vector3(.067,5.24,.102),BEAM)
			for ty:float in [.604,2.951,5.668]:
				b.box(Vector3(d*10.047,ty,-7.),Vector3(.136,.096,13.91),DARK)
		if not is_zero_approx(r[4]):
			_shutters(b,Vector3(0.,4.14,0.),3.01,1.22,r[5],false)
		b.box(Vector3(0.,2.341,.131),Vector3(1.373,.091,.156),BEAM)
		b.box(Vector3(0.,.677,.153),Vector3(.882,.627,.04),BEAM)
		b.box(Vector3(0.,.677,.19),Vector3(.717,.49,.039),DARK)
		for k in 3:
			b.box(Vector3((k-1)*.227,.677,.218),Vector3(.208,.458,.041),r[5])
		b.cyl(Vector3(.311,1.139,.195),Vector3(.047,.21,.047),BRASS)
		b.snow(Vector3(r[4],4.179,1.227),Vector3(3.31,.152,.166),i)
