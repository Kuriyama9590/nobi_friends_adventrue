extends RefCounted
## 展柜按原来的柜脚定位，模型与所属店铺共用一张网格。
const U:=Vector3.UP
const Z:=Vector3.BACK
const X:=Vector3.RIGHT
const BRASS:=Color("eeb24e")
const RED:=Color("be383e")
const TEAL:=Color("31807a")
const NAVY:=Color("284050")
const CREAM:=Color("ffedc7")
const COCOA:=Color("67332b")
const JADE:=Color("589043")
const JAM:=[Color("b83146"),Color("d97826"),Color("933766"),Color("558047")]

static func preserve(k,p:Vector3,i:int) -> void:
	var tone:Color=JAM[i%4]
	k.cylinder(p,p+U*.042,.129,tone.darkened(.32),10,.158)
	k.cylinder(p+U*.042,p+U*.276,.158,tone,10,.16)
	k.cylinder(p+U*.276,p+U*.329,.16,tone.lightened(.18),10,.126)
	k.cylinder(p+U*.095,p+U*.231,.164,CREAM,10)
	k.cylinder(p+U*.161+Z*.153,p+U*.161+Z*.168,.054,tone,9)
	k.beam(p+U*.209+Z*.17,p+U*.227+Z*.17+X*.041,.022,.024,JADE)
	# 布盖折边与麻绳封口。
	var cloth:Color=[RED,BRASS,TEAL,Color("597699")][i%4]
	k.cylinder(p+U*.34,p+U*.39,.141,cloth,12)
	for j in 12:
		var a:=X.rotated(U,TAU*j/12.)
		var b:=X.rotated(U,TAU*(j+1)/12.)
		k.quad(p+a*.135+U*.371,p+a*.19+U*(.268+.019*(j%2)),p+b*.19+U*(.287-.019*(j%2)),p+b*.135+U*.371,CREAM if j%3==0 else cloth)
	k.cylinder(p+U*.32,p+U*.341,.169,Color("e2b379"),12)
	k.beam(p+U*.119+Vector3(-.12,0,.117),p+U*.261+Vector3(-.12,0,.117),.014,.014,CREAM)

static func loaf(k,p:Vector3,i:int) -> void:
	var crust:Color=[Color("ba6227"),Color("d98a35"),Color("a55224")][i%3]
	if i%3==1:
		for j in 5:
			var x:float=(j-2)*.107
			k.ball(p+X*x+U*(.078+.063*cos(x*8.))+Z*x*x*2.,Vector3(.094,.15-absf(x)*.39,.16-absf(x)*.36),crust.lightened(.047*(j%2)),9)
	else:
		k.ball(p+U*.12,Vector3(.281,.155,.175),crust,12)
		k.ball(p+U*.165,Vector3(.25,.141,.16),crust.lightened(.108),10)
		for j in 3:
			var x:float=(j-1)*.114
			var ridge:=p+X*x+U*(.309-.041*absf(j-1))
			k.beam(ridge+Vector3(-.048,-.112,.158),ridge+Z*.045,.03,.025,Color("ffda83"))
			k.beam(ridge+Z*.045,ridge+Vector3(.04,-.045,-.115),.03,.023,CREAM)
	for j in 4:
		var a:=p+Vector3(.077*j-.13,.19+.032*sin(j*3.+i),.162)
		if i%3==0:k.ball(a,Vector3(.018,.012,.009),CREAM,5)

static func patisserie(k,base:Vector3) -> void:
	for row in 2:
		var shelf:=base+U*(.994+.61*row)
		k.box(shelf,Vector3(1.76,.076,.392),COCOA)
		k.box(shelf+Z*.192,Vector3(1.74,.036,.019),BRASS)
		for i in 3:
			var p:=shelf+X*(i-1)*.532+U*.041
			var flavor:Color=[RED,COCOA,Color("59954a"),Color("945083"),Color("e58f30"),RED][row*3+i]
			k.cylinder(p,p+U*.041,.211,TEAL if row else CREAM,14,.232)
			var cake:=p+U*.044
			for n in 5:
				var tint:Color=CREAM if n%2 else (flavor if n==4 else COCOA if i==1 else Color("e4a66b"))
				k.cylinder(cake+U*.046*n,cake+U*.046*(n+1),.181,tint,14)
			for j in 8:
				var point:=cake+U*.239+X.rotated(U,j*TAU/8.)*.123
				k.ball(point,Vector3(.057,.046,.056),CREAM,6)
			var top:=cake+U*.283
			if i==1:
				k.box(top+U*.028,Vector3(.158,.154,.031),COCOA,Basis(Z,.38))
				k.box(top+U*.028+Z*.022,Vector3(.117,.017,.009),BRASS,Basis(Z,.38))
			else:
				k.ball(top,Vector3(.074,.088,.072),RED if i==0 else Color("655084"),9)
				k.beam(top+U*.07,top+U*.134+X*.046,.017,.018,JADE)
				k.tri(top+U*.088,top+Vector3(-.062,.15,0),top+Vector3(-.12,.105,0),JADE)
	# 橱窗上的细绳与小旗。
	k.beam(base+Vector3(-.83,2.28,.05),base+Vector3(.83,2.28,.05),.022,.022,BRASS)
	for j in 7:
		var point:=base+U*2.27+X*(j-3)*.224+Z*.052
		k.tri(point-X*.092,point+X*.092,point-U*(.139+.04*(j%2)),[RED,BRASS,CREAM,TEAL][j%4])

static func railway(k,base:Vector3) -> void:
	k.box(base+U*.882,Vector3(2.42,.072,.385),NAVY)
	k.box(base+U*.904+Z*.191,Vector3(2.42,.027,.016),BRASS)
	for i in 4:
		var p:=base+X*(i-1.5)*.571+U*1.041
		var paint:Color=[RED,Color("d6982c"),TEAL,Color("ca4a33")][i]
		k.box(p,Vector3(.566,.077,.284),COCOA)
		k.box(p+U*.139,Vector3(.507,.233,.265),paint)
		for s:float in [-1.,1.]:
			var axis:=p+X*.152*s
			k.cylinder(axis+Z*.104,axis+Z*.168,.116,NAVY,14)
			k.cylinder(axis+Z*.169,axis+Z*.191,.082,paint,12)
			k.cylinder(axis+Z*.191,axis+Z*.203,.04,BRASS,10)
		if i==3:
			k.box(p+Vector3(-.132,.385,0),Vector3(.237,.288,.239),RED)
			k.box(p+Vector3(-.132,.388,.125),Vector3(.167,.179,.028),CREAM)
			k.box(p+Vector3(-.132,.388,.145),Vector3(.121,.135,.018),NAVY)
			k.box(p+Vector3(-.132,.562,0),Vector3(.352,.064,.364),TEAL)
			var pipe:=p+X*.134+U*.245
			k.cylinder(pipe,pipe+U*.182,.059,NAVY,10,.088)
			k.cylinder(pipe+U*.175,pipe+U*.229,.11,BRASS,10)
			k.ball(p+X*.254+U*.166,Vector3(.058,.073,.082),BRASS,8)
		else:
			k.box(p+U*.257,Vector3(.534,.034,.28),CREAM)
			for j in 2:
				var center:=p+X*(j-.5)*.217+U*.352
				k.box(center,Vector3(.195,.177,.198),[TEAL,BRASS,RED][(i+j)%3])
				k.box(center,Vector3(.044,.195,.215),CREAM)
				k.ball(center+U*.105,Vector3(.067,.031,.049),CREAM,6)
			k.box(p+U*.174+Z*.135,Vector3(.083,.084,.022),CREAM,Basis(Z,PI*.25))
	# 悬在货车上方的风车，叶片向前折起。
	for j in 3:
		var center:=base+Vector3(-.724+j*.578,1.855+.182*(j%2),-.008)
		k.beam(center+U*.47,center,.015,.014,BRASS)
		for i in 5:
			var v:=U.rotated(Z,i*TAU/5.+j)
			var tip:=center+v*.217
			var side:=v.cross(Z)*.132
			k.tri(center,tip,tip+side+Z*.065,[CREAM,RED,BRASS,TEAL,CREAM][i])
			k.tri(center,tip-side*.23,tip,Color("dfbd87"))
		k.ball(center+Z*.029,Vector3.ONE*.046,BRASS,7)

# 三个摊的柜身与陈列合并，让布篷、立柱和台面一起响应镜头遮挡。
static func market(k,p:Vector3,size:Vector2,id:String) -> void:
	var front:=p+Z*size.y*.5
	var paint:Color={"14":TEAL,"15":RED,"16":Color("d98c30")}[id]
	var count:=roundi(size.x/.4)
	for i in count:
		var step:=size.x/count
		var center:=front+X*((i+.5)*step-size.x*.5)
		k.box(center+U*.397,Vector3(step-.022,.781,.052),Color("995837").lightened(.036*(i%3)))
		var dye:Color=CREAM if i%2 else paint
		var rear:=center-Z*size.y
		var apex:=center-Z*size.y*.5+U*2.688
		var span:=X*step*.5
		for end:Vector3 in [center,rear]:
			var corner:=end+U*2.09
			var fold:=apex.lerp(corner,.57)-U*.09
			k.quad(apex-span,apex+span,fold+span,fold-span,dye)
			k.quad(fold-span,fold+span,corner+span,corner-span,dye.lightened(.067))
			for j in 5:
				var a:=corner+span*(j*.4-1.)
				var b:=a+span*.4
				var low_a:=a-U*(.177+.098*sin(PI*j/5.))
				var low_b:=b-U*(.177+.098*sin(PI*(j+1)/5.))
				k.quad(a,b,low_b,low_a,dye)
				k.quad(low_a,low_b,low_b-U*.026,low_a-U*.026,BRASS)
	var ends:=X*(size.x*.5)
	for s:float in [-1.,1.]:
		var a:=front+ends*s
		var b:=a-Z*size.y
		var top:=(a+b)*.5+U*2.668
		k.tri(a+U*2.071,top,b+U*2.071,paint)
		k.beam(a+U*2.041,top,.097,.082,COCOA)
		k.beam(b+U*2.041,top,.097,.082,COCOA)
		for z:float in [0.,-size.y]:
			var foot:=a+Z*z
			k.beam(foot+U*1.42,foot-X*s*.53+U*2.019,.071,.077,COCOA)
			k.box(foot+U*1.315,Vector3(.158,.081,.16),BRASS)
	k.box(front+U*.805,Vector3(size.x,.064,.141),BRASS)
	k.box(front+U*.081,Vector3(size.x,.122,.129),COCOA)
	k.box(front+U*2.017-Z*.08,Vector3(size.x,.113,.112),COCOA)
	for i in 4:
		var tray:=front+X*(i-1.5)*1.085+U*.873-Z*.427
		k.box(tray,Vector3(1.04,.111,.76),Color("b87945"))
		for side:float in [-1.,1.]:
			k.box(tray+Z*.366*side+U*.086,Vector3(1.04,.113,.061),Color("9b5436"))
			k.box(tray+X*.498*side+U*.086,Vector3(.061,.125,.724),Color("a86b3e"))
		var card:=tray+Z*.443+U*.046
		k.box(card,Vector3(.33,.179,.024),CREAM,Basis(Z,.053*(i-2)))
		for j in (i%3)+1:
			var coin:=card+Z*.017+X*(j-(i%3)*.5)*.077
			k.cylinder(coin,coin+Z*.014,.031,paint,7)
		if id=="15":
			# 后排装纸袋，前排露出栗壳和浅色果底。
			for j in 2:
				var bag:=tray+X*(j-.5)*.439+Z*(-.149)+U*.053
				k.cylinder(bag,bag+U*.349,.13,Color("e4b372"),7,.189)
				k.cylinder(bag+U*.27,bag+U*.295,.184,RED,7)
				k.cylinder(bag+U*.336,bag+U*.351,.157,COCOA,7)
				for n in 4:
					var fruit:=bag+U*(.371+.036*(n%2))+X.rotated(U,n*1.57)*.085
					k.ball(fruit,Vector3.ONE*.081,Color("95442a"),6)
			for j in 5:
				var chestnut:=tray+X*(j-2)*.18+Z*.189+U*(.112+.027*cos(j+i))
				k.cylinder(chestnut,chestnut+U*.072,.074,Color("d99952"),8,.101)
				k.cylinder(chestnut+U*.072,chestnut+U*.183,.103,Color("7c351c"),8,.022)
		elif id=="14":
			for j in 5:
				var q:=tray+X*(j%3-1)*.304+Z*(-.138+.268*floorf(j/3.))+U*.183
				var tilt:=Basis(U,.21*sin(3*i+j))
				k.box(q,Vector3(.25,.262,.236),Color("78babe").lightened(.07*(j%3)),tilt)
				k.box(q+U*.134,Vector3(.231,.026,.221),Color("e1f7ed"),tilt)
				k.beam(q+tilt*Vector3(-.104,.018,.123),q+tilt*Vector3(-.012,.11,.123),.018,.022,CREAM)
		else:
			for j in 2:preserve(k,tray+X*(j-.5)*.415+U*.063+Z*.056,i+j)
		for s:float in [-1.,1.]:
			var at:=tray+X*.389*s+U*.077+Z*.401
			k.cylinder(at,at+Z*.022,.024,BRASS,7)
	# 摊前吊挂的布旗、纸袋与玩具小铃。
	for j in 9:
		var at:=front+X*(j-4)*.468+U*1.88-Z*.139
		var end:=at-U*(.167+.106*sin(.74*j))
		k.beam(at,end,.017,.02,COCOA)
		if id=="16":
			k.cylinder(end-U*.147,end,.128,BRASS,9,.054)
			k.ball(end-U*.16,Vector3.ONE*.046,COCOA,6)
		else:
			k.tri(end-X*.16,end+X*.16,end-U*.21,paint if j%2 else BRASS)
