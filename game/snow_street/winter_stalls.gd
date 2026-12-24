extends RefCounted
## 北街、连廊和四扇商店橱窗。只在商品后方和柜体、檐口做细部，保留收银台、对话和门洞。
const Wood=preload("res://snow_street/snow_architecture.gd")
const NORTH:=[
	[-25.,-46.5,8.,7.,0.,2,"p883d22"],[-1.,-46.5,8.,8.,0.,3,"p294457"],[21.5,-46.5,7.,6.,0.,1,"paf3c38"],
	[47.,-46.5,10.,7.,0.,2,"p296052"],[-21.,-19.,7.,7.5,PI*.5,2,"p873958"],[41.,-17.5,7.,8.,-PI*.5,1,"p30756d"]]
const FRONT:=[[-54.,52.5,14.,4.18,"p87502f"],[-34.,36.,14.,4.52,"p75435b"],[48.,53.,12.,4.52,"p287671"],[47.,35.6,10.,4.2,"p723922"]]
const LINEN:=["fc44246","f285e51","f963f50","f254965","f985321","f713f30","f175072","fa6382e","f2a6d77","f5d4550","f456232","fb35325"]
const MILK:="gfff0cb"
const OAK:="wa7673f"
const PINE:="w5f392e"
const GOLD:="md19c52"
const INK:="p283b44"
const CANVAS:="fffe7b9"
const BRICK:="ga44830"
const LEAF:="g35725f"
const FACE:=Wood.FACE

static func build(b)->void:
	for i in NORTH.size():
		b.use("StoreNorth%d"%i)
		var s:Array=NORTH[i]
		b.place(s[0],s[1],s[4])
		_north(b,i,s[2],s[3],s[5],s[6])
	for i in FRONT.size():
		b.use("Store%d"%(i+2))
		var s:Array=FRONT[i]
		b.place(s[0],s[1],PI)
		_window(b,i,s[2],s[3],s[4])
	b.use("Market")
	for i in 12:
		var side:=1. if i%2 else -1.
		var row:=floori(i*.5)
		b.place(-49.+5.*side,-31.5+row*7.+(10. if row>=3 else 0.),-side*PI*.5)
		_market(b,i)

# 实木牌匾上的包角和沉头钉，不在招牌文字上加图案。
static func _frame(b,p:Vector3,w:float,h:float)->void:
	for d:int in [-1,1]:
		for s:int in [-1,1]:
			var v:=p+Vector3(d*w*.5,s*h*.5,0.)
			b.box(v+Vector3(-d*.066,0.,0.),Vector3(.159,.038,.025),GOLD)
			b.box(v+Vector3(0.,-s*.046,0.),Vector3(.038,.118,.024),GOLD)
			b.cyl(v+Vector3(0.,0.,.019),Vector3(.035,.026,.035),Wood.BRASS,FACE)

static func _north(b,i:int,w:float,d:float,floors:int,color:String)->void:
	var h:=3.85+2.92*(floors-1)
	var timber:=PINE if i!=5 else LEAF
	var slope:=.299 if i not in [2,4] else .0
	var top:=h+.531-d*.28*sin(slope) if slope>.0 else h+.166
	Wood.eave(b,Vector3(0.,top,.261),w+.71,slope,.794,INK,timber)
	# 掌柜头顶的布帘固定在穿杆上，端头有铜环。
	b.rod(Vector3(-1.323,2.842,-.172),Vector3(1.323,2.842,-.172),.034,Wood.DARK)
	for s:int in [-1,1]:
		b.ball(Vector3(1.324*s,2.842,-.172),Vector3(.108,.108,.108),GOLD)
		b.box(Vector3(1.223*s,2.859,-.271),Vector3(.043,.179,.24),Wood.IRON)
		var x:float=s*(w*.5-.165)
		b.box(Vector3(x,1.483,.076),Vector3(.229,2.919,.089),timber)
		b.box(Vector3(x,.212,.097),Vector3(.263,.362,.118),INK)
		for ty:float in [.39,.475,2.735]:
			b.box(Vector3(x,ty,.119),Vector3(.269,.04,.099),Wood.COPPER)
		Wood.corbel(b,Vector3(x,2.952,.096),.64,.624,timber)
		var wing:=(w-3.46)*.5
		Wood.eave(b,Vector3((w-wing)*s*.5,3.125,.792),wing+.058,.318,1.092,INK,timber)
		# 双层木梁和固定绳通到灯笼上方。
		b.box(Vector3(x,2.928,.365),Vector3(.132,.088,.716),OAK)
		b.rod(Vector3(w*.429*s,2.991,.382),Vector3(x,2.948,.382),.033,Wood.IRON)
		for j in floors-1:
			var y:=5.274+2.92*j
			b.box(Vector3(x,y,-.148),Vector3(.167,2.56,.358),timber)
			b.box(Vector3(x,y+.79,.043),Vector3(.19,.112,.074),Wood.COPPER)
	for floor_index in floors-1:
		var y:=5.274+2.92*floor_index
		b.box(Vector3(0.,y+.91,-.51),Vector3(w-.15,.114,.759),Wood.DARK)
		b.box(Vector3(0.,y+.846,-.117),Vector3(w-.29,.059,.042),OAK)
		for j in range(1,floori(w/1.68)):
			var x:float=w*j/floori(w/1.68)-w*.5
			b.box(Vector3(x,y,-.758),Vector3(.13,1.846,.419),timber)
			Wood.corbel(b,Vector3(x,y+.842,-.543),.396,.376)
	_frame(b,Vector3(0.,3.344,.951),3.396,.936)
	b.snow(Vector3(0.,3.896,.835),Vector3(3.568,.171,.262),i)
	if i==1:
		_diner(b)
		return
	var left:=2.235-w*.5
	var right:=w*.5-.206
	var span:=right-left
	var mid:=(left+right)*.5
	b.box(Vector3(mid,.12,.071),Vector3(span,.177,.088),timber)
	b.box(Vector3(mid,.879,.067),Vector3(span,.077,.102),timber)
	b.box(Vector3(mid,.919,.106),Vector3(span,.027,.036),OAK)
	b.box(Vector3(mid,.994,.148),Vector3(span,.039,.021),OAK)
	for j in 4:
		var x:=left+(j+.333)*span/3.666
		b.box(Vector3(x,.499,.059),Vector3(.097,.882,.093),timber)
		for y:float in [.169,.827]:b.cyl(Vector3(x,y,.112),Vector3(.04,.024,.04),GOLD,FACE)
	# 老柜后的工作架，留出三扇透光的窗。左边给店主下单和取货。
	_shelf(b,right-1.109,1.594,2.037,.329,timber)
	_shelf(b,right-1.109,2.025,2.037,.316,timber)
	if i!=0:_shelf(b,mid-1.148,2.053,span-2.366,.169,timber)
	var side_x:=right-1.877
	match i:
		0:_roaster(b,side_x)
		2:_candy(b,side_x)
		3:_tea(b,side_x)
		4:_prints(b,side_x)
		5:_flowers(b,side_x)
	# 朴素的小价签，压在展示的前沿。
	for n in 3:
		var x:=lerpf(left+.32,right-.44,[.062,.511,.851][n])
		if i==0 and x<1.74:continue
		var v:=Vector3(x,.946,.175)
		b.box(v,Vector3(.243,.157,.02),CANVAS)
		b.box(v+Vector3(0.,.074,.012),Vector3(.278,.032,.021),color)
		b.cyl(v+Vector3(-.065,.006,.013),Vector3(.062,.011,.062),color,FACE)
		for k in 2:b.box(v+Vector3(.029,.018-.039*k,.018),Vector3(.086-.032*k,.013,.008),PINE)

static func _shelf(b,x:float,y:float,width:float,depth:float,wood:String)->void:
	var back:=-.929
	b.box(Vector3(x,y-.032,back+depth*.5),Vector3(width,.067,depth),wood)
	b.box(Vector3(x,y-.022,back+depth),Vector3(width+.03,.036,.025),OAK)
	for s:int in [-1,1]:
		var leg:=Vector3(x+(width*.5-.127)*s,y-.059,back)
		b.box(leg+Vector3(0.,-.104,.029),Vector3(.056,.22,.071),wood)
		b.rod(leg+Vector3(0.,-.19,.025),leg+Vector3(0.,0.,depth*.867),.028,wood)

static func _jar(b,pos:Vector3,col:String,h:float,seal:String=CANVAS)->void:
	var r:=.221
	b.cyl(pos+Vector3.UP*h*.415,Vector3(r,h*.83,r),col)
	b.ball(pos+Vector3.UP*h*.781,Vector3(.219,h*.186,.219),col)
	b.cyl(pos+Vector3.UP*h*.88,Vector3(.179,h*.09,.179),PINE)
	b.cyl(pos+Vector3.UP*h*.954,Vector3(.198,h*.13,.198),GOLD)
	b.box(pos+Vector3(0.,h*.488,.112),Vector3(.106,h*.422,.014),seal)
	b.cyl(pos+Vector3(0.,h*.506,.122),Vector3(.048,.012,.048),col,FACE)

static func _roaster(b,x:float)->void:
	# 牛皮纸包扎好细绳。下排靠着秤盘的是一把装栗子的长柄铜勺。
	for j in 5:
		var p:=Vector3(x+j*.34,1.59,-.752)
		var h:=.281+.025*cos(j*1.362)
		b.soft(p+Vector3.UP*h*.5,Vector3(.247,h,.213),"fce8e51")
		b.box(p+Vector3.UP*h,Vector3(.243,.053,.097),"feecc81",Basis(Vector3.RIGHT,.17))
		b.box(p+Vector3.UP*h*.55,Vector3(.259,.028,.226),BRICK)
		b.box(p+Vector3.UP*h*.51,Vector3(.026,h+.043,.221),CANVAS)
		b.cyl(p+Vector3(0.,h*.548,.118),Vector3(.078,.018,.078),BRICK,FACE)
	for j in 4:_jar(b,Vector3(x+.16+j*.376,2.024,-.749),[LEAF,INK,BRICK,INK][j],.239+.038*(j%2))

static func _candy(b,x:float)->void:
	for j in 6:
		_jar(b,Vector3(x+j*.298,1.592,-.748),[BRICK,"gea9842",LEAF,"g9f5692","gcf4655","g9d4823"][j],.303+.025*sin(j*.96))
	for j in 3:
		var p:=Vector3(x+.233+.584*j,2.024,-.746)
		b.soft(p+Vector3.UP*.108,Vector3(.456,.215,.252),[LEAF,"p942a35","pc48532"][j])
		b.box(p+Vector3.UP*.182,Vector3(.468,.021,.266),GOLD)
		for k in range(-1,2):b.cyl(p+Vector3(.108*k,.107,.125),Vector3(.075,.015,.075),MILK,FACE)
	for side:int in [-1,1]:
		var p:=Vector3(side*1.072,1.045,-.342)
		b.cyl(p+Vector3.UP*.126,Vector3(.169,.257,.165),MILK)
		for k in 5:
			var end:=p+Vector3(.071*(k-2),.487+.078*sin(k*3.56),.021*cos(k*2.))
			b.rod(p+Vector3.UP*.12,end,.012,OAK)
			b.ball(end,Vector3(.079,.094,.074),["gd94144","ge2ab40","g45885f"][k%3])

static func _tea(b,x:float)->void:
	for j in 5:
		_jar(b,Vector3(x+j*.352,2.024,-.749),[LEAF,INK,BRICK,LEAF,INK][j],.303 if j%2 else .254)
	for j in 4:
		for k in range(2+j%2):
			var p:=Vector3(x+.093+j*.418,1.593+k*.097,-.733)
			b.ball(p+Vector3.UP*.088,Vector3(.232,.169,.232),MILK)
			b.cyl(p+Vector3.UP*.137,Vector3(.227,.034,.227),LEAF)
			b.cyl(p+Vector3.UP*.148,Vector3(.193,.024,.193),"805338")
	for j in range(-1,2):
		var x1:=.665*j
		var p:=Vector3(x1,1.238,-.259)
		var old:=p+Vector3.LEFT*.202
		for idx in range(1,9):
			var a:=PI-idx*PI/8.
			var tip:=p+Vector3(.211*cos(a),.321*sin(a)+.166*idx/8.,0.)
			b.rod(old,tip,.024,"p583b2c")
			old=tip
		b.cyl(Vector3(x1,1.071,-.259),Vector3(.554,.052,.551),PINE)
	var tea_tray:=Vector3(-1.71,1.097,-.213)
	b.soft(tea_tray,Vector3(.576,.104,.336),INK)
	for side:int in [-1,1]:
		var p:=tea_tray+Vector3(.13*side,.051,0.)
		b.cyl(p+Vector3.UP*.062,Vector3(.165,.123,.165),MILK)
		b.cyl(p+Vector3.UP*.119,Vector3(.142,.024,.142),"a46826")

static func _prints(b,x:float)->void:
	for j in 5:
		var fold:=Vector3(x+.338*j,1.653,-.762)
		for k in 3:
			b.box(fold+Vector3.UP*(k*.073-.034),Vector3(.295,.064,.255),[CANVAS,"fbc4f59","f7f9b87","f9a5b7b"][(k+j)%4])
		b.box(fold+Vector3.UP*.048,Vector3(.084,.216,.26),CANVAS)
	for j in 6:
		_jar(b,Vector3(x+.291*j,2.024,-.734),[INK,LEAF,BRICK][j%3],.251,CANVAS)
	for j in 5:
		var p:=Vector3(.756*j-1.11,2.236,-.485)
		b.rod(p+Vector3(-.26,.019,0.),p+Vector3(.498,.045,0.),.009,OAK)
		var tilt:=Basis(Vector3.BACK,.12*sin(j*4.))
		b.box(p+Vector3(0.,-.121,0.),Vector3(.174,.278,.018),CANVAS,tilt)
		b.box(p+Vector3(0.,-.107,.011),Vector3(.135,.195,.012),["f9b4462","f386960","fc7704b"][j%3],tilt)
		b.box(p+Vector3(0.,.014,.019),Vector3(.039,.085,.043),OAK,tilt)

static func _flowers(b,x:float)->void:
	for j in 4:
		var p:=Vector3(x+.072+j*.409,1.594,-.751)
		b.cyl(p+Vector3.UP*.102,Vector3(.224,.2,.226),"pbc6843")
		b.cyl(p+Vector3.UP*.18,Vector3(.248,.057,.249),"pdb8658")
		b.cyl(p+Vector3.UP*.205,Vector3(.209,.027,.209),PINE)
		for k in 5:
			var tilt:=Basis(Vector3.UP,k*2.395+j*.734)*Basis(Vector3.BACK,.56+.14*k)
			b.ball(p+Vector3.UP*.21+tilt*Vector3.UP*.086,Vector3(.11,.24,.052),["509650","699e53","3e7757"][k%3],tilt)
	for j in 3:
		var p:=Vector3(x+.036+j*.615,2.021,-.733)
		for k in 3:
			b.cyl(p+Vector3.UP*(.089+k*.062),Vector3(.24,.149,.24),MILK)
			b.cyl(p+Vector3.UP*(.145+k*.062),Vector3(.25,.033,.25),LEAF)
	# 转角的吊篮，三缕藤蔓顺着窗侧垂下来。
	for side:int in [-1,1]:
		var p:=Vector3(-.882 if side<0 else 2.948,1.904,-.489)
		for k in 3:
			var l:=Vector3(.16*cos(2.094*k),0.,.161*sin(k*2.094))
			b.rod(p+l,p+Vector3.UP*.542,.011,OAK)
		b.ball(p,Vector3(.403,.281,.383),OAK)
		b.cyl(p+Vector3.UP*.073,Vector3(.403,.072,.403),PINE)
		for k in 5:
			var a:=k*1.18
			b.ball(p+Vector3(.165*cos(a),.083,.165*sin(a)),Vector3(.192,.188,.185),LEAF)
		for j in 3:
			for k in range(3+j):
				var xx:=.109*(j-1)+.031*cos(k*3.)
				b.ball(p+Vector3(xx,.075-.074*k,.188),Vector3(.088,.117,.035),"5b9757",Basis(Vector3.BACK,cos(k*3.)*.698))

static func _diner(b)->void:
	# 临街大排档是敞开的。灯笼仍挂在立柱上，门楣下是弯钩、小菜单和走菜口的红布。
	for s:int in [-1,1]:
		var x:=3.51*s
		b.box(Vector3(x,2.847,.155),Vector3(.524,.063,.232),PINE)
		for j in 3:
			var tag:=Vector3(x+s*(j-1)*.137,2.589,.203)
			b.rod(tag+Vector3.UP*.148,tag+Vector3.UP*.255,.01,INK)
			b.box(tag,Vector3(.118,.372,.037),[CANVAS,"fbd4b38",CANVAS][j])
			for k in 3:
				b.box(tag+Vector3(0.,.082-.083*k,.019),Vector3(.041+.007*k,.036,.008),CANVAS if j==1 else BRICK)
	# 檐下两盏窄条暖灯，把门口让给来吃饭的客人。
	for x in [-2.,2.]:
		b.box(Vector3(x,2.872,-.113),Vector3(1.227,.144,.215),PINE)
		b.box(Vector3(x,2.812,-.061),Vector3(1.106,.093,.186),"+ffca79")
		for k in 5:
			b.box(Vector3(x+.239*(k-2),2.804,-.052),Vector3(.027,.102,.19),INK)

static func _window(b,i:int,w:float,h:float,color:String)->void:
	var half:=w*.5
	var pitch:=.08 if i==2 else .277
	Wood.eave(b,Vector3(0.,h+.079,.243),w+.672,pitch,.949)
	Wood.eave(b,Vector3(0.,3.016,1.106),w+.293,.153,1.336,INK)
	_frame(b,Vector3(0.,h-.55,.429),4.283,.751)
	for s:int in [-1,1]:
		b.box(Vector3(s*(half-.16),1.456,.204),Vector3(.203,2.86,.18),PINE)
		b.box(Vector3(s*(half-.16),1.548,.301),Vector3(.129,2.231,.051),color)
		for y:float in [.293,2.695]:
			b.box(Vector3(s*(half-.16),y,.21),Vector3(.238,.132,.21),INK)
			b.cyl(Vector3(s*(half-.16),y,.325),Vector3(.055,.018,.059),GOLD,FACE)
		for ax:float in [1.083,half-.159]:
			Wood.corbel(b,Vector3(ax*s,2.892,.172),.86,.443)
		var x:=s*(w*.25+.48)
		var span:=half-1.628
		var n:=roundi(span/.867)
		# 陈列台是有深度的框扇柜，加入踢脚、黄铜嵌线，沿用原有的橱窗展示品。
		b.box(Vector3(x,.299,.549),Vector3(span-.06,.549,.123),PINE)
		b.box(Vector3(x,.071,.546),Vector3(span+.036,.105,.183),Wood.DARK)
		b.box(Vector3(x,.517,.625),Vector3(span+.031,.044,.076),OAK)
		b.box(Vector3(x,.122,.638),Vector3(span+.019,.03,.041),OAK)
		for j in n:
			var u:=x+span*((j+.5)/n-.5)
			b.box(Vector3(u,.312,.62),Vector3(span/n-.079,.328,.051),color)
			b.box(Vector3(u,.312,.656),Vector3(span/n-.15,.253,.029),PINE)
			b.box(Vector3(u,.314,.674),Vector3(span/n-.191,.212,.015),color)
			b.cyl(Vector3(u,.416,.706),Vector3(.042,.058,.042),GOLD,FACE)
		for j in 6:
			var u:=s*(1.444+(half-1.918)*j/5.)
			b.box(Vector3(u,2.47,.247),Vector3(.122,.096,.067),OAK)
			b.box(Vector3(u,2.369,.243),Vector3(.096,.054,.064),GOLD)
		b.box(Vector3(x,2.69,.256),Vector3(span-.217,.049,.07),GOLD)
		b.box(Vector3(x,2.536,.238),Vector3(span-.231,.047,.056),PINE)
		var bar:=Vector3(s*(half-.354),2.278,.21)
		b.rod(bar,bar+Vector3(0.,0.,.295),.029,GOLD)
		# 每间作坊都有一枚悬在边框里的漆木徽章。
		var crest:=bar+Vector3(0.,-.377,.293)
		b.rod(bar+Vector3(0.,0.,.293),crest,.016,GOLD)
		b.cyl(crest,Vector3(.456,.061,.456),GOLD,FACE)
		b.cyl(crest+Vector3(0.,0.,.028),Vector3(.401,.038,.401),color,FACE)
		_mark(b,crest+Vector3(0.,0.,.056),i)
		for j in 3:
			var v:=Vector3(s*lerpf(2.603,half-.596,j*.5),h-.613,.118)
			b.box(v,Vector3(.049,.477,.036),Wood.COPPER)
			b.cyl(v+Vector3(0.,0.,.028),Vector3(.061,.056,.061),GOLD,FACE)

static func _mark(b,v:Vector3,i:int)->void:
	match i:
		0:
			b.box(v,Vector3(.225,.147,.031),MILK)
			b.box(v+Vector3.UP*.071,Vector3(.263,.045,.035),MILK)
			b.box(v,Vector3(.048,.19,.043),BRICK)
			for s:int in [-1,1]:
				b.ball(v+Vector3(.049*s,.124,0.),Vector3(.11,.062,.041),BRICK,Basis(Vector3.BACK,.546*s))
		1:
			b.box(v,Vector3(.276,.173,.029),MILK)
			b.box(v+Vector3.UP*.074,Vector3(.134,.09,.031),MILK)
			b.cyl(v+Vector3(0.,0.,.02),Vector3(.164,.043,.164),INK,FACE)
			b.cyl(v+Vector3(0.,0.,.044),Vector3(.104,.019,.104),GOLD,FACE)
		2:
			for s:int in [-1,1]:
				b.ball(v+Vector3(.062*s,-.057,0.),Vector3(.13,.109,.022),MILK)
			b.ball(v+Vector3(.039,.06,0.),Vector3(.107,.113,.024),MILK)
			b.ball(v+Vector3(-.082,.087,0.),Vector3(.052,.053,.02),MILK)
		3:
			b.cyl(v+Vector3(.086,.0,.009),Vector3(.122,.021,.122),MILK,FACE)
			b.cyl(v+Vector3(.086,.0,.02),Vector3(.079,.021,.079),"p723922",FACE)
			b.box(v+Vector3(-.025,-.021,.023),Vector3(.168,.131,.042),MILK)
			b.box(v+Vector3(-.025,.053,.02),Vector3(.204,.031,.041),MILK)
			b.rod(v+Vector3(-.035,.089,.0),v+Vector3(-.071,.136,.0),.013,Wood.BRASS)

static func _market(b,i:int)->void:
	var old:=i in [1,2,6,8,9]
	var width:=3.54 if old else 3.26
	var fabric:String=LINEN[i]
	_frame(b,Vector3(0.,3.991,.321),width-.054,.79)
	for d:int in [-1,1]:
		var x:=d*3.37
		var base:=Vector3(x,3.173,.168)
		b.box(base+Vector3(0.,-.086,.438),Vector3(.148,.163,1.068),PINE)
		b.box(base+Vector3(0.,-.128,.455),Vector3(.109,.082,1.117),OAK)
		Wood.corbel(b,Vector3(x,3.096,.164),.922,.675,PINE)
		b.box(Vector3(x,2.717,.193),Vector3(.244,.043,.101),Wood.COPPER)
		for h:float in [.171,.583,2.711,2.887]:
			b.cyl(Vector3(x,h,.213),Vector3(.069,.061,.065),GOLD,FACE)
		# 两端落在边柱的斜拉杆，不占门洞。
		b.rod(Vector3(x,3.829,.161),Vector3(x,3.089,1.176),.02,Wood.IRON)
		b.cyl(Vector3(x,3.088,1.16),Vector3(.129,.083,.129),Wood.COPPER,FACE)
		b.box(Vector3(2.43*d,3.971,.242),Vector3(.912,.344,.133),Wood.DARK)
		for j in range(-2,3):
			b.box(Vector3(2.428*d+j*.162,3.97,.311),Vector3(.091,.294,.052),OAK)
		b.box(Vector3(2.43*d,3.756,.195),Vector3(1.18,.064,.343),PINE)
		b.box(Vector3(2.43*d,4.173,.181),Vector3(1.17,.065,.34),OAK)
	b.box(Vector3(0.,4.415,.225),Vector3(6.817,.073,.246),PINE)
	b.box(Vector3(0.,4.464,.257),Vector3(6.828,.035,.224),OAK)
	if old:
		b.rod(Vector3(-3.354,3.218,1.023),Vector3(3.354,3.218,1.023),.043,OAK)
		for k in 7:
			var u:=(k-3)*.824
			var y:=2.816-.052*sin(i+(k-3)*2.)
			for s:int in [-1,1]:
				b.box(Vector3(u+s*.246,3.157,1.032),Vector3(.096,.212,.084),fabric)
				b.box(Vector3(u+s*.338,y,1.025),Vector3(.031,.717,.019),PINE,Basis(Vector3.RIGHT,-.088))
				b.cyl(Vector3(u+.247*s,3.167,1.077),Vector3(.034,.017,.034),GOLD,FACE)
	else:
		b.rod(Vector3(-3.361,3.16,1.192),Vector3(3.361,3.16,1.192),.038,PINE)
		for k in 14:
			var u:=(k-6.5)*.464
			var seam:=CANVAS if k%2 else fabric
			b.box(Vector3(u,3.101,1.294),Vector3(.452,.018,.014),seam)
			b.cyl(Vector3(u,3.058,1.286),Vector3(.038,.018,.038),GOLD,FACE)
	# 窗后的小订单夹，远离左侧走道，底边不压柜台上原有餐具。
	b.box(Vector3(.134,2.696,-2.551),Vector3(2.778,.082,.309),PINE)
	for j in 6:
		var x:=.31*(j-2.5)+.071
		var h:=.368+.054*cos(j*3.674+i)
		var tilt:=Basis(Vector3.BACK,.096*sin(j*3.38+i))
		b.box(Vector3(x,2.715-.5*h,-2.398),Vector3(.211,h,.012),CANVAS,tilt)
		b.box(Vector3(x,2.686,-2.386),Vector3(.063,.106,.029),Wood.COPPER)
		for n in 3:
			b.box(Vector3(x,2.595-n*.059,-2.384),Vector3(.109-.016*n,.018,.013),fabric,tilt)
