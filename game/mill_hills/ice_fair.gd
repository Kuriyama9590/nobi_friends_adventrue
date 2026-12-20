extends RefCounted
## 14、15、16 保留各自的图纸范围。柜子面向南街，手车稍退，让出排队的地方。
const IDS:=["14","15","16"]
const Goods=preload("res://mill_hills/window_goods.gd")
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const WOOD:=Color("925036")
const TRIM:=Color("613931")
const MAPLE:=Color("e09b55")
const MILK:=Color("fff0cd")
const GOLD:=Color("ffbb42")
const TEAL:=Color("208280")
const RED:=Color("c74236")
const NAVY:=Color("244c60")
const COLORS:=[TEAL,RED,Color("d98421")]

static func pads(id:String,poly:PackedVector2Array) -> Array[Rect2]:
	var lot:=Rect2(poly[0],Vector2.ZERO)
	for v in poly:lot=lot.expand(v)
	var x:=lot.position.x
	var z:=lot.end.y-(1.36 if id=="15" else .38)
	var east:=id=="15"
	var counter_x:=lot.end.x-2.61 if east else x+.13
	var cart_x:=x+.09 if east else lot.end.x-1.59
	var rear_z:=lot.position.y+.13 if not east else lot.position.y+.035
	# 北侧独立货架朝北，保留后排与主柜之间的工作通道。
	return [Rect2(counter_x,z-1.,2.48,1.),Rect2(cart_x,z-1.59,1.5,1.04),
		Rect2(lot.end.x-2.19 if not east else x+1.07,rear_z,2.08,.65)]

static func corners(box:Rect2) -> PackedVector2Array:
	return PackedVector2Array([box.position,box.position+Vector2.RIGHT*box.size.x,box.end,box.position+Vector2.DOWN*box.size.y])

static func build(town,id:String,poly:PackedVector2Array) -> void:
	var n:=IDS.find(id)
	var pair:=pads(id,poly)
	for i in pair.size():
		var k=town.Kit.new()
		var p:Vector3=town.xyz(pair[i].get_center())
		if i==0:
			_counter(k,p,n)
			_awning(k,p,n)
		elif i==1:_cart(k,p,n)
		else:_north(k,p,n)
		var obj:MeshInstance3D=k.bake(town)
		obj.name="Fair_%s_%d"%[id,i]
		town._piece(obj)
	if n>0:
		var prev:=pads(IDS[n-1],town.outlines[IDS[n-1]])[0]
		var a:Vector3=town.xyz(prev.get_center())+Vector3(1.14,2.91,-.3)
		var b:Vector3=town.xyz(pair[0].get_center())+Vector3(-1.14,2.91,-.3)
		_garland(town,a,b)

static func _counter(k,p:Vector3,n:int) -> void:
	var ink:Color=COLORS[n]
	for s:float in [-1.,1.]:
		for d:float in [-1.,1.]:
			var leg:=p+Vector3(1.14*s,.35,.387*d)
			k.box(leg,Vector3(.117,.997,.117),TRIM)
		k.box(p+Vector3(1.167*s,.429,0),Vector3(.069,.598,.82),WOOD)
		for z:float in [-.423,.423]:
			k.box(p+Vector3(0,.412+s*.293,z),Vector3(2.416,.084,.081),TRIM)
	# 前围裙与背面的备货格，留出台下空隙。
	for i in 9:
		var x:=(i-4)*.25
		k.box(p+Vector3(x,.408,.41),Vector3(.237,.577,.06),ink.darkened(.1*(i%2)))
	for i in 4:k.box(p+Vector3(0,.764,(i-1.5)*.243),Vector3(2.48,.1,.236),MAPLE.lightened(.04*(i%2)))
	k.box(p+Vector3(0,.179,0),Vector3(2.31,.066,.78),WOOD)
	for j in 3:
		var bin_pos:=p+Vector3((j-1)*.705,.345,.018)
		k.box(bin_pos,Vector3(.609,.265,.62),MAPLE)
		k.box(bin_pos-Z*.319,Vector3(.2,.052,.024),TRIM)
		for s:float in [-1.,1.]:k.box(bin_pos+Vector3(0,s*.11,-.32),Vector3(.66,.049,.035),WOOD)
	# 秤盘 / 烤锅 / 果酱与小铃。
	for j in 3:
		var at:=p+Vector3((j-1)*.721,.816,.034)
		if j==0 and n!=2:
			if n==0:_scale(k,at)
			else:_pan(k,at)
		else:
			_tray(k,at)
			if n==0:_ice(k,at+Y*.065,j)
			if n==1:_nuts(k,at+Y*.065,j)
			if n==2:
				for row in 2:
					for col in 2:Goods.preserve(k,at+Vector3((col-.5)*.319,.069,(row-.5)*.322),j+row+col)
		var label:=at+Vector3(0,-.046,.47)
		k.box(label,Vector3(.342,.202,.042),TRIM)
		k.box(label+Z*.026,Vector3(.305,.17,.02),MILK)
		for m in j+1:
			var coin:=label+Z*.039+X*(m-j*.5)*.081
			k.cylinder(coin,coin+Z*.014,.029,ink,9)

static func _awning(k,p:Vector3,n:int) -> void:
	var ink:Color=COLORS[n]
	for s:float in [-1.,1.]:
		var base:=p+Vector3(s*1.14,0,-.30)
		k.box(base+Y*1.82,Vector3(.092,2.26,.092),TRIM)
		k.ball(base+Y*2.975,Vector3.ONE*.077,GOLD)
		k.beam(base+Y*1.625,base+Vector3(0,2.199,.873),.076,.079,WOOD)
		k.beam(base+Vector3(0,2.43,-.455),base+Vector3(0,2.167,1.022),.078,.084,WOOD)
		for y:float in [1.37,2.81]:k.box(base+Y*y,Vector3(.116,.06,.118),GOLD)
	k.box(p+Vector3(0,2.171,.71),Vector3(2.645,.091,.083),TRIM)
	k.box(p+Vector3(0,2.412,-.744),Vector3(2.645,.098,.083),TRIM)
	# 不同铺面配不同条纹，垂边沿真实弧线收口。
	for j in 9:
		var hue:=ink if j%2==0 else MILK
		var a:=p+Vector3((j-4.5)*.30,2.47,-.79)
		var w:=X*.3
		for step in range(1,7):
			var t:=step/6.
			var b:=p+Vector3((j-4.5)*.30,2.47-.25*t-.085*sin(t*PI),-.79+1.6*t)
			k.quad(a,a+w,b+w,b,hue)
			a=b
		for m in 6:
			var u:=a+X*m*.05
			var v:=u+X*.05
			var low:=u-Y*(.136+.076*sin(m*PI/6))
			var end:=v-Y*(.136+.076*sin((m+1)*PI/6))
			k.quad(u,v,end,low,hue)
			k.quad(low,end,end-Y*.022,low-Y*.022,GOLD)
	# 三种招牌分别是雪花、开口栗和铜铃。
	var sign:=p+Vector3(0,2.495,.747)
	k.cylinder(sign,sign+Z*.091,.351,WOOD,24)
	k.cylinder(sign+Z*.092,sign+Z*.115,.311,ink,24)
	sign+=Z*.137
	if n==0:
		for i in 6:
			var r:=Y.rotated(Z,TAU*i/6)
			k.beam(sign,sign+r*.25,.036,.036,MILK)
			for s:float in [-1.,1.]:k.beam(sign+r*.139,sign+r*.139+r.rotated(Z,.77*s)*.091,.025,.025,MILK)
	elif n==1:
		k.ball(sign,Vector3(.214,.182,.063),TRIM,12)
		k.ball(sign-Y*.086+Z*.023,Vector3(.19,.086,.06),MAPLE,12)
		k.beam(sign+Vector3(-.083,.097,.056),sign+Vector3(.073,.04,.069),.037,.038,MILK)
	else:_bell(k,sign+Y*.16,.17)
	for j in 5:
		var hook:=p+Vector3((j-2)*.437,2.164,.53)
		var tip:=hook-Y*(.208+.091*(j%2))
		k.beam(hook,tip,.016,.016,TRIM)
		if n==2:_bell(k,tip,.103)
		elif n==1:
			k.cylinder(tip-Y*.214,tip,.079,MAPLE,8,.109)
			k.cylinder(tip-Y*.079,tip-Y*.055,.102,RED,8)
		else:
			k.tri(tip-X*.12,tip+X*.12,tip-Y*.196,GOLD if j%2 else TEAL)

static func _bell(k,p:Vector3,r:float) -> void:
	k.cylinder(p-Y*r*1.45,p,r,GOLD,12,r*.48)
	k.cylinder(p-Y*r*1.54,p-Y*r*1.26,r*1.1,MAPLE,12)
	k.ball(p-Y*r*1.63,Vector3.ONE*r*.34,TRIM)

static func _tray(k,p:Vector3) -> void:
	k.box(p+Y*.031,Vector3(.67,.062,.76),WOOD)
	for d:float in [-1.,1.]:
		k.box(p+Vector3(0,.094,d*.363),Vector3(.676,.103,.034),MAPLE)
		k.box(p+Vector3(d*.326,.094,0),Vector3(.026,.103,.699),MAPLE)

static func _ice(k,p:Vector3,n:int) -> void:
	for j in 5:
		var q:=p+Vector3((j%2-.5)*.283,.119,(floorf(j/2.)-.5)*.30)
		if j==4:q=p+Vector3(.025,.361,0)
		var r:=Basis(Y,.12*sin(j*4.+n))
		k.box(q,Vector3(.248,.235,.247),Color("7acbdb").lightened(.062*(j%3)),r)
		k.box(q+Y*.12,Vector3(.246,.015,.246),Color("d9faf6"),r)
		k.beam(q+r*Vector3(-.103,-.016,.126),q+r*Vector3(.012,.092,.126),.019,.022,MILK)

static func _scale(k,p:Vector3) -> void:
	k.box(p+Y*.056,Vector3(.5,.112,.44),NAVY)
	k.cylinder(p+Y*.11,p+Y*.386,.16,TEAL,12,.092)
	var at:=p+Vector3(0,.254,.145)
	k.cylinder(at,at+Z*.051,.157,GOLD,18)
	k.cylinder(at+Z*.052,at+Z*.064,.132,MILK,18)
	k.beam(at+Z*.069,at+Vector3(.057,.09,.069),.018,.019,RED)
	k.cylinder(p+Y*.381,p+Y*.453,.13,GOLD,16,.29)

static func _nuts(k,p:Vector3,seed:int) -> void:
	for j in 2:
		var bag:=p+Vector3((j-.5)*.302,0,-.141)
		k.cylinder(bag,bag+Y*.326,.106,Color("efbb74"),7,.15)
		k.cylinder(bag+Y*.20,bag+Y*.236,.141,RED,7)
		k.cylinder(bag+Y*.318,bag+Y*.331,.148,TRIM,7)
		for i in 4:k.ball(bag+Y*.339+X.rotated(Y,i*1.57)*.074,Vector3.ONE*.061,WOOD)
	for i in 6:
		var q:=p+Vector3((i%3-1)*.193,.013,.087+.163*floorf(i/3.))
		k.cylinder(q,q+Y*.044,.058,MAPLE,8,.087)
		k.cylinder(q+Y*.044,q+Y*(.138+.023*sin(i+seed)),.089,TRIM,9,.016)

static func _pan(k,p:Vector3) -> void:
	k.cylinder(p,p+Y*.238,.257,RED,14,.237)
	k.cylinder(p+Y*.216,p+Y*.336,.17,NAVY,16,.339)
	for i in 18:
		var q:=p+X.rotated(Y,2.4*i)*sqrt(i)*.061+Y*.352
		k.ball(q,Vector3.ONE*.058,WOOD.lightened(.073*(i%3)),7)
	k.beam(p+Y*.356,p+Vector3(-.213,.59,-.21),.036,.042,MAPLE)

static func _cart(k,p:Vector3,n:int) -> void:
	var shade:Color=[Color("719f44"),Color("ef9739"),Color("508db1")][n]
	for s:float in [-1.,1.]:
		var hub:=p+Vector3(.32*s,.292,.44)
		k.cylinder(hub-Z*.05,hub+Z*.05,.283,TRIM,14)
		k.cylinder(hub+Z*.051,hub+Z*.062,.214,MAPLE,14)
		k.cylinder(hub+Z*.063,hub+Z*.085,.067,TRIM,10)
		k.box(p+Vector3(.48*s,.25,-.333),Vector3(.077,.66,.089),WOOD)
	k.box(p+Y*.537,Vector3(1.465,.155,.84),WOOD)
	k.box(p+Y*.634,Vector3(1.51,.073,.91),MAPLE)
	for i in 2:
		var at:=p+X*(i-.5)*.706+Y*.672
		_tray(k,at)
		if n==0:_drinks(k,at+Y*.066,i)
		elif n==1:_buns(k,at+Y*.066,i)
		else:
			for j in 8:
				var q:=at+X.rotated(Y,j*2.4)*.071*sqrt(j)+Y*(.244-.014*j)
				k.ball(q,Vector3.ONE*.122,RED if i==0 else GOLD,8)
				k.ball(q+Y*.114,Vector3(.068,.024,.031),Goods.JADE)
	# 中间的蒸笼车挂小布幌，低于串旗。路人从侧面也看得到蒸包图案。
	if n==1:
		var mast:=p+Vector3(-.64,0,-.37)
		k.cylinder(mast,mast+Y*2.34,.038,TRIM,8)
		k.ball(mast+Y*2.36,Vector3.ONE*.066,GOLD)
		var top:=mast+Y*2.205
		k.beam(top-X*.082,top+X*.719,.052,.047,WOOD)
		var panel:=top+X*.356-Y*.393
		k.box(panel,Vector3(.57,.789,.029),shade)
		for s:float in [-1.,1.]:
			k.box(panel+X*.267*s,Vector3(.032,.791,.035),RED)
			k.box(panel+Y*.324*s,Vector3(.561,.037,.038),MILK)
		k.ball(panel-Y*.105,Vector3(.194,.122,.067),MILK,12)
		for j in 3:
			var steam:=panel+Vector3((j-1)*.091,.076,.024)
			k.beam(steam,steam+Vector3(.024,.124,0),.021,.02,MILK)
		return
	var pole:=p-Z*.471
	k.cylinder(pole-Y*.093,pole+Y*2.31,.042,WOOD)
	var top:=pole+Y*2.339
	for i in 12:
		var a:=X.rotated(Y,i*TAU/12.)
		var b:=X.rotated(Y,(i+1)*TAU/12.)
		var rim:=top-Y*.394
		var tone:=MILK if i%2==0 else shade
		k.tri(top,rim+a*.96,rim+b*.96,tone)
		k.quad(rim+a*.96,rim+b*.96,rim+b*.96-Y*.114,rim+a*.96-Y*.114,tone)
	k.ball(top,Vector3.ONE*.066,GOLD)

static func _garland(town,a:Vector3,b:Vector3) -> void:
	var k=town.Kit.new()
	var n:=ceili(a.distance_to(b)/.46)
	var last:=a
	for i in n:
		var t:=(i+1.)/n
		var q:=a.lerp(b,t)-Y*.205*sin(PI*t)
		k.beam(last,q,.018,.018,TRIM)
		var mid:=(last+q)*.5
		k.tri(last.lerp(q,.11),last.lerp(q,.89),mid-Y*.276,[RED,GOLD,TEAL,MILK][i%4])
		last=q
	k.bake(town)

static func _drinks(k,p:Vector3,i:int) -> void:
	for j in 4:
		var cup:=p+Vector3((j%2-.5)*.293,0,(floorf(j/2.)-.5)*.323)
		k.cylinder(cup,cup+Y*.274,.081,TEAL if i else RED,10,.125)
		k.cylinder(cup+Y*.244,cup+Y*.284,.127,MILK,10)
		k.ball(cup+Y*.269,Vector3.ONE*.11,Color("b5e6eb"),8)
		k.beam(cup+Y*.34,cup+Y*.493+X*.073,.019,.019,RED)

static func _buns(k,p:Vector3,i:int) -> void:
	k.cylinder(p,p+Y*.137,.293,MAPLE,16)
	k.cylinder(p+Y*.129,p+Y*.146,.264,TRIM,16)
	for j in 5:
		var bun:=p+X.rotated(Y,TAU*j/5)*.161+Y*.168
		k.ball(bun,Vector3(.096,.084,.096),MILK if i else GOLD,8)
		k.ball(bun+Y*.083,Vector3.ONE*.023,RED,6)

# 背街的窄架从北侧补货，三处各卖一种货。
static func _north(k,p:Vector3,n:int) -> void:
	var tint:Color=[Color("507595"),Color("a75048"),Color("649056")][n]
	for s:float in [-1.,1.]:
		k.box(p+Vector3(s*.969,.978,.236),Vector3(.093,2.27,.096),TRIM)
		k.box(p+Vector3(s*.969,.301,-.246),Vector3(.089,.844,.096),WOOD)
		k.box(p+Vector3(0,1.132+s*.511,0),Vector3(2.076,.103,.636),MAPLE)
	k.box(p+Y*.344,Vector3(1.842,.462,.543),tint)
	for s:float in [-1.,1.]:
		k.box(p+Vector3(0,.19,.277*s),Vector3(1.84,.04,.02),MILK)
		for j in 7:
			k.box(p+Vector3((j-3)*.242,.394,.277*s),Vector3(.111,.111,.021),GOLD,Basis(Z,PI*.25))
	for i in 7:
		var pos:=p+Vector3((i-3)*.301,2.132,0)
		k.box(pos,Vector3(.298,.077,.91),tint if i%2==0 else MILK,Basis(X,-.18))
		k.box(pos+Vector3(0,-.164,-.444),Vector3(.298,.161,.048),tint if i%2==0 else MILK)
		# 上层是陈列样品，留出下层货品和立柱。
		if i%2==1:
			var sample:=p+Vector3((i-3)*.278,1.699,0)
			var hue:Color=[TEAL,RED,Goods.JADE][n]
			k.cylinder(sample,sample+Y*.182,.13,hue,10,.113)
			k.cylinder(sample+Y*.177,sample+Y*.217,.122,MILK,10)
			k.cylinder(sample+Y*.074,sample+Y*.113,.129,GOLD,10)
		var q:=p+Vector3((i-3)*.266,.683,0)
		match n:
			0:
				# 成排的彩色保冷瓶。
				k.cylinder(q,q+Y*.391,.107,[tint,TEAL,Color("bd5861")][i%3],10)
				k.cylinder(q+Y*.391,q+Y*.481,.107,MILK,10,.063)
				k.cylinder(q+Y*.479,q+Y*.548,.067,GOLD,10)
			1:
				k.cylinder(q,q+Y*.314,.111,MAPLE,10,.126)
				k.cylinder(q+Y*.284,q+Y*.318,.13,MILK,10)
				for j in 3:
					var a:=q+Z*(j-1)*.061
					k.beam(a+Y*.3,a+Y*.716,.014,.014,WOOD)
					for h in 3:k.ball(a+Y*(.417+.099*h),Vector3.ONE*.057,RED if j!=1 else GOLD)
			2:
				k.cylinder(q,q+Y*.248,.081,WOOD,10,.122)
				for j in 3:
					var bud:=q+Vector3((j-1)*.071,.42+.076*(j%2),.048*sin(i+j))
					k.beam(q+Y*.174,bud,.023,.023,Goods.JADE)
					k.ball(bud,Vector3.ONE*.079,[MILK,RED,GOLD][(i+j)%3],8)
