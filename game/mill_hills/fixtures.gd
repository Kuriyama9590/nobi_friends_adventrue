extends "res://mill_hills/timber.gd"
## 以墙上挂点为原点的小件。临近通道的底层构件收在角色半径以内。
const Wares=preload("res://mill_hills/wares.gd")
const RED:=Color("b74136")
const JADE:=Color("368671")
const GOLD:=Color("edac41")
const NAVY:=Color("355069")
const ROSE:=Color("e37073")
const PAPER:=Color("fff0cd")
const PALETTE:=[RED,JADE,GOLD,NAVY,ROSE,PAPER]

func _disc(x:float,y:float,z:float,r:float,c:Color,n:=16) -> void:
	k.cylinder(_p(x,y,z),_p(x,y,z+.053),r,c,n)

func _rod(x:float,y:float,a:float,b:float,c:Color,g:=.071,z:=.196) -> void:
	_frame(Vector2(x,y),Vector2(a,b),z,g,c)

func _shelf() -> void:
	_box(0,-.44,.133,1.79,.113,.317,CAP)
	_box(0,-.411,.295,1.733,.032,.026,PALE)
	for s:float in [-1.,1.]:
		_box(s*.61,-.557,.09,.118,.17,.168,TIMBER)
		k.beam(_p(s*.61,-.64,.068),_p(s*.61,-.493,.272),.066,.064,CAP)
		_disc(s*.774,-.457,.292,.03,GOLD,7)

func _wheel(kind:String,paint:Color) -> void:
	var gear:=kind=="齿轮"
	if gear:
		_gear(-.247,.09,.506,GOLD)
		_gear(.432,-.205,.291,paint)
		return
	var rim:=PALE if kind in ["钟盘","磨轮","箭靶"] else CAP
	_disc(0,0,.052,.654,TIMBER,24)
	_disc(0,0,.112,.571,rim,24)
	if kind=="箭靶":
		for i in 4:_disc(0,0,.17+.037*i,.489-.119*i,RED if i%2 else PAPER)
		return
	if kind=="磨轮":
		_disc(0,0,.17,.442,Color("a79987"),18)
	elif kind!="钟盘":
		_disc(0,0,.169,.444,paint.darkened(.46),20)
	for j in (12 if kind=="钟盘" else 8):
		var a:=TAU*j/(12. if kind=="钟盘" else 8.)
		var v:=Vector2(cos(a),sin(a))
		if kind=="钟盘":_frame(v*.436,v*.537,.207,.053,NAVY)
		else:
			_frame(v*.076,v*(.771 if kind=="舵轮" else .516),.238,.079,PALE)
			if kind=="水轮":k.box(_p(v.x*.59,v.y*.59,.237),Vector3(.231,.136,.125),GOLD,rot*Basis(Vector3.BACK,a+.31))
	if kind=="钟盘":
		_rod(0,0,.21,.21,NAVY)
		_rod(0,0,-.22,.393,NAVY)
	_disc(0,0,.291,.137,GOLD,10)

func _garden(kind:String) -> void:
	if kind=="藤架" or kind=="花架":
		for s:float in [-1.,0.,1.]:
			_box(s*.597,0,.098,.071,1.58,.092,CAP)
			_box(0,s*.53,.095,1.57,.076,.096,CAP)
	for j in 9:
		var x:=(j-4)*.176
		var y:=.19+.18*sin(j*2.78)
		if kind in ["花架","藤架"]:y=.51*cos(j*1.54)
		if kind=="香草":y=.12+.26*cos(j*1.35)
		_rod(x,-.35,x+.076,y,JADE,.032,.13)
		var bud:=_p(x+.076,y,.184)
		var green:=Color("628e44").darkened(.067*(j%4))
		for n in 6:
			var stem:=bud-rot.y*(.073+n*.048)
			var tip:=stem+rot*Vector3(.133 if n%2 else -.123,.096+.072*cos(j+n),.076)
			Frontage.leaf(k,stem,tip,rot.z,green.lightened(.046*n))
		if kind=="香草":
			for n in 6:
				var spray:=bud+rot*Vector3(.036*cos(n*2.8),.031*n,.048)
				k.ball(spray,Vector3(.038,.054,.037)*(1.-n*.077),Color("78509a").lightened(.067*n),6)
		elif kind!="藤架":
			Frontage.flower(k,bud+rot.z*.088,rot,PALETTE[[0,4,5,2][j%4]])
	if kind not in ["藤架","花架"]:
		_box(0,-.331,.169,1.73,.301,.304,CAP)
		_box(0,-.201,.173,1.77,.073,.334,TIMBER)
		for i in 11:_box((i-5)*.151,-.362,.325,.134,.202,.036,CAP.lightened(.04*(i%3)))
		for s:float in [-1.,1.]:
			_box(s*.62,-.348,.352,.078,.275,.029,SLATE)
			_disc(s*.62,-.336,.369,.024,GOLD,6)

func _stock(kind:String,paint:Color) -> void:
	_shelf()
	match kind:
		"货箱","吊架","瓦架","格栅":
			if kind=="吊架":
				_box(0,.793,.147,1.57,.106,.266,TIMBER)
				_disc(0,.626,.14,.179,GOLD)
				for s:float in [-1.,1.]:_rod(s*.17,.65,s*.59,.007,NAVY,.044)
			if kind=="瓦架":
				for j in 4:
					_box(0,-.31+.197*j,.141,1.63,.082,.266,TIMBER)
					for i in 6:_disc((i-2.5)*.243,-.207+.197*j,.22,.098,RED.lightened(i*.049),8)
				return
			for i in 8:_box((i-3.5)*.184,-.084,.124,.17,.596,.167,CAP if i%2 else TIMBER)
			for s:float in [-1.,1.]:
				_rod(-.767,-.08+s*.328,.767,-.08+s*.328,PALE,.111,.212)
				_rod(.702*s,-.346,0,.201,PALE,.079,.213)
				for t:float in [-1.,1.]:_disc(.68*t,-.08+.328*s,.268,.034,NAVY,6)
			_box(0,-.035,.279,.297,.22,.019,PAPER)
			k.box(_p(0,-.035,.302),Vector3(.114,.114,.024),paint,rot*Basis(Vector3.BACK,.785))
		"线轴","卷轴","粮袋","麦束","果筐","药瓶","奶桶","陶罐","茶壶","蜜罐","喷壶":
			# 染色背板与黄铜卡夹把三层器物连成一组，背板收在第一排货物之后。
			for i in 7:
				var backing:=paint.lerp(PAPER,.37+.047*(i%3))
				_box((i-3)*.24,.155,.008,.235,1.053,.012,backing)
			_box(0,.695,.134,1.82,.068,.296,CAP)
			for j in 3:
				var edge:=.531 if j%2 else -.547
				var h:=Wares.Y0+j*.35
				_box(edge,h-.03,.351,.239,.095,.026,PAPER)
				_box(edge,h-.018,.368,.139,.016,.012,paint)
				_box(edge,h+.027,.358,.038,.039,.021,GOLD)
			for y:float in [Wares.Y1,Wares.Y2]:
				_box(0,y-.014,.172,1.768,.028,.319,CAP)
				_box(0,y-.012,.328,1.75,.025,.018,PALE)
			for s:float in [-1.,1.]:
				_box(s*.873,.144,.122,.059,1.058,.206,TIMBER)
				for y:float in [-.327,.263,.586]:_disc(s*.873,y,.216,.021,GOLD,6)
			Wares.place(k,face,rot,kind,paint)
		"柴堆":
			for row in 4:
				for j in 6-row:_disc((j-2.5+row*.5)*.26,-.252+row*.236,.213,.13,TIMBER,9)
				for j in 6-row:_disc((j-2.5+row*.5)*.26,-.252+row*.236,.272,.094,PALE,9)
		"书架","账册","画笔","晶簇":
			for j in 9:
				var h:=.47+.37*absf(sin(j*1.733))
				var x:=(j-4)*.174
				if kind=="晶簇":
					var p:=_p(x,-.366,.157)
					k.cylinder(p,p+Vector3.UP*h,.137,Color("829ad9").lightened(.075*(j%4)),5,.012)
				elif kind=="画笔":
					_rod(x,-.36,x*.87,h-.14,CAP,.05)
					_disc(x*.87,h-.14,.234,.084,PALETTE[j%6],6)
				else:
					_box(x,h*.5-.36,.14,.159,h,.224,PALETTE[j%6] if kind=="书架" else NAVY)
					_box(x,-.211,.258,.15,.055,.023,PALE)
					_box(x,h-.439,.261,.15,.028,.021,GOLD)
					_box(x,h*.5-.304,.259,.081,.115,.017,PAPER)
					_box(x,h*.5-.286,.271,.057,.016,.011,TIMBER)
					_box(x,h-.353,.136,.119,.021,.189,PALE)
		_:push_error("未定义的陈设 "+kind)

func _hanging(kind:String,paint:Color) -> void:
	_box(0,.589,.111,1.737,.109,.168,CAP)
	match kind:
		"挂布":
			for j in 3:
				var x:=(j-1)*.533
				var h:=.93+.18*(j%2)
				var shade:Color=[paint,PAPER,RED][j]
				for n in 8:
					var a:=_p(x-.226+n*.057,.58,.169+.031*sin(n*2.15))
					var b:=_p(x-.226+(n+1)*.057,.58,.169+.031*sin((n+1)*2.15))
					var drop:=rot.y*h
					k.quad(a,b,b-drop+rot.y*.022*sin((n+1)*2.15),a-drop+rot.y*.022*sin(n*2.15),Color(shade,.85))
					k.beam(a-drop,a-drop-rot.y*.075,.014,.015,PALE)
				for s:float in [-1.,1.]:_box(x+s*.137,.599,.209,.042,.14,.049,CAP)
				for dy:float in [.083,.192]:_box(x,.58-h+dy,.204,.46,.046,.038,GOLD)
		"渔网","筛网":
			_box(0,-.492,.126,1.576,.087,.108,TIMBER)
			for s:float in [-1.,1.]:
				for j in 7:
					var x:=(j-3)*.185
					_rod(x-.176*s,.56,x+.176*s,-.487,PALE,.027)
			if kind=="渔网":
				for j in 5:_disc((j-2)*.361,-.51,.226,.081,RED)
		"盘绳":
			for j in 3:
				for i in 16:
					var a:=Vector2.RIGHT.rotated(TAU*i/16.)
					var b:=a.rotated(TAU/16.)
					_frame(a*(.349+j*.088),b*(.349+j*.088),.162,.079,PALE)
			_rod(0,.6,0,.198,TIMBER,.147)
		"铜铃","提灯","浮标":
			for j in 3:
				var x:=(j-1)*.574
				var y:=.19-.253*(j%2)
				_rod(x,.58,x,y,NAVY,.042)
				var p:=_p(x,y,.166)
				if kind=="铜铃":
					k.cylinder(p,p-Vector3.UP*.35,.091,GOLD,10,.209)
					k.cylinder(p-Vector3.UP*.346,p-Vector3.UP*.386,.224,Color("cd8434"),10,.229)
					k.cylinder(p-Vector3.UP*.291,p-Vector3.UP*.318,.202,PALE,10)
					k.ball(p-Vector3.UP*.402,Vector3.ONE*.062,TIMBER,6)
				else:
					k.cylinder(p,p-Vector3.UP*.392,.14,Color(.98,.64,.22,.062) if kind=="提灯" else RED,8)
					for dy:float in [0.,-.4]:k.cylinder(p+Vector3.UP*dy,p+Vector3.UP*(dy+.063),.167,TIMBER if kind=="提灯" else PAPER,8)
		"木梯","刻尺","水管":
			for s:float in [-1.,1.]:_rod(s*.424,.71,s*.424,-.697,paint if kind=="水管" else CAP,.108)
			for j in 5:_rod(-.451,j*.26-.513,.451 if kind=="木梯" or j%2 else -.047,j*.26-.513,PALE)
		"铜秤","扁担":
			_rod(0,.592,0,-.51,GOLD,.105)
			_rod(-.783,.227,.783,.399,PALE)
			for s:float in [-1.,1.]:
				for dx:float in [-.188,.188]:_rod(s*.582,.3,s*.582+dx,-.248,PALE,.035)
				_box(s*.582,-.254,.184,.453,.13,.212,GOLD)
		"工具","木锯","铁铲","船桨","钥匙":
			for s:float in [-1.,1.]:
				_rod(-.59*s,-.618,.584*s,.592,PALE,.096)
				var end:=_p(.482*s,.481,.228)
				var frame:=rot*Basis(Vector3.BACK,-s*.773)
				match kind:
					"船桨":
						k.box(end,Vector3(.205,.628,.098),paint,frame)
						for n in 2:k.box(end+frame.y*(.13+.08*n)+rot.z*.053,Vector3(.214,.041,.021),PALE,frame)
					"铁铲","工具":k.box(end,Vector3(.372,.285,.084),NAVY,frame)
					"木锯":
						k.box(end,Vector3(.594,.172,.098),Color("98b8b9"),frame)
						for n in 8:
							var point:=end+frame*Vector3(.069*(n-3.5),-.081,.032)
							k.tri(point-frame.x*.031,point+frame.x*.031,point-frame.y*.078,NAVY)
					"钥匙":_disc(.498*s,.47,.229,.173,GOLD,8)

func _plaque(kind:String,paint:Color) -> void:
	if kind=="药徽":
		_disc(0,0,.063,.699,PAPER,24)
		_box(0,0,.178,.296,1.052,.103,RED)
		_box(0,0,.181,1.052,.296,.108,RED)
	elif kind=="蜂巢":
		for i in 7:
			var v:=Vector2.ZERO if i==6 else Vector2.UP.rotated(TAU*i/6.)*.438
			_disc(v.x,v.y,.127,.255,GOLD,6)
			_disc(v.x,v.y,.183,.182,Color("924620"),6)
	elif kind=="信箱":
		_box(0,0,.144,1.35,.953,.277,RED)
		_box(0,.488,.162,1.48,.128,.316,CAP)
		_box(0,.234,.294,.914,.073,.075,NAVY)
		_box(0,-.148,.291,.706,.423,.034,PAPER)
		for s:float in [-1.,1.]:_rod(0,-.189,s*.331,.018,RED,.053,.314)
	else:
		_box(0,0,.079,1.579,1.251,.148,TIMBER)
		_box(0,0,.174,1.428,1.112,.057,NAVY if kind in ["盾徽","告示","相机"] else PAPER)
		match kind:
			"琴键":
				for i in 9:
					_box((i-4)*.16,0,.236,.023,1.116,.055,NAVY)
					if i%3!=1:_box((i-4)*.16,.226,.265,.098,.626,.064,NAVY)
			"棋盘":
				for i in 6:
					for j in 6:
						if (i+j)%2:_box((i-2.5)*.22,(j-2.5)*.178,.231,.221,.179,.046,paint)
			"相机":
				_disc(0,0,.204,.513,GOLD,16)
				_disc(0,0,.262,.422,NAVY,16)
				_disc(-.147,.154,.316,.103,PAPER)
				_box(-.385,.643,.122,.386,.17,.158,TIMBER)
			"盾徽":
				_disc(0,0,.207,.554,GOLD,6)
				_disc(0,0,.265,.438,paint,6)
				for s:float in [-1.,1.]:_rod(-.24*s,-.219,.24*s,.223,PAPER,.09,.31)
			"画板","画框":
				for i in 2:
					var x:=i*.541-.232
					k.tri(_p(x-.39,-.36,.216),_p(x,.198+i*.147,.216),_p(x+.39,-.36,.216),JADE if i else paint)
				_disc(-.44,.261,.213,.146,GOLD)
			"乐谱":
				for j in 5:_box(0,(j-2)*.129,.223,1.286,.029,.037,NAVY)
				for i in 4:_disc((i-1.5)*.282,sin(i*2)*.17,.245,.086,RED)
			"告示":
				for i in 3:
					_box((i-1)*.43,.02,.227,.357,.727,.041,PAPER)
					for j in 3:_box((i-1)*.43,.191-.143*j,.257,.21,.044,.032,CAP)
			_:push_error("未定义的立面物件 "+kind)

func mount(kit,base:Vector3,basis:Basis,kind:String,paint:Color,scale_m:=1.) -> void:
	k=kit
	face=base
	rot=basis.scaled(Vector3.ONE*scale_m)
	match kind:
		"磨轮","车轮","水轮","齿轮","舵轮","钟盘","箭靶":_wheel(kind,paint)
		"花架","花箱","香草","藤架":_garden(kind)
		"挂布","渔网","筛网","盘绳","铜铃","浮标","提灯","刻尺","水管","木梯","铜秤","扁担","工具","木锯","铁铲","船桨","钥匙":_hanging(kind,paint)
		"药徽","蜂巢","信箱","琴键","棋盘","相机","盾徽","画板","画框","乐谱","告示":_plaque(kind,paint)
		_:_stock(kind,paint)
