extends RefCounted

## 摊面、货品与房屋共用一张静态网格。各铺面的左右分区沿用平面试玩。
const Kit = preload("res://mill_3d/kit.gd")
const Life = preload("res://mill_3d/village_life.gd")
const OAK = Color("844226")
const LOG = Color("59312a")
const WOOD = Color("c87c3f")
const CREAM = Color("fff2c5")
const GOLD = Color("f7b744")
const RED = Color("cc4735")
const IRON = Color("4e5054")
const SEA = Color("36888b")
var k: Kit
var stage: Vector3


func shop(id: String,p: Vector3,width: float,side: float) -> bool:
	if id in ["05","11","18"]:
		width = minf(3.98,width)
		_counter(p,width)
		_canopy(p,width,RED if id=="05" else SEA if id=="18" else WOOD)
		var stock := p+Vector3(0,.935,.59)
		if id=="05":
			_bread(stock,width,side>0)
		elif id=="18":
			_fruit(stock,width)
		elif side<0:
			_cakes(stock,width)
		else:
			_pan(stock)
		return true
	if id=="09" or id=="10" and side<0:
		if id=="09" and side<0:
			_scale(p+Vector3.BACK*.52)
		else:
			for i in 3:
				var bag := p+Vector3((i-1)*.692,.461,.53)
				k.ball(bag,Vector3(.357,.488,.334),Color("e1b578"))
				k.cylinder(bag+Vector3.UP*.369,bag+Vector3.UP*.627,.066,CREAM,7,.184)
				k.cylinder(bag+Vector3.UP*.385,bag+Vector3.UP*.439,.121,OAK,7)
		return true
	if id in ["06","10"] and side>0:
		_coach(p+Vector3(0,0,.39))
		return true
	if side<0:
		match id:
			"03","17":
				_notice(p,minf(2.83,width))
			"12","H07":
				for i in 6:
					var root := p+Vector3((i-3)*.23,0,.726)
					k.beam(root,root+Vector3(.36,1.89+.156*(i%3),-.58),.212,.141,WOOD.lerp(OAK,i%3*.31))
			_: return false
		return true
	return false


func _notice(p: Vector3,width: float) -> void:
	p += Vector3(0,1.62,.159)
	k.box(p,Vector3(width,1.81,.191),LOG)
	k.box(p+Vector3.BACK*.089,Vector3(width-.224,1.57,.131),WOOD)
	for i in 3:
		var q := p+Vector3((i-1)*width*.266,.126*(i%2),.177)
		k.box(q,Vector3(width*.224,1.07,.023),CREAM,Basis(Vector3.BACK,(i-1)*.105))
		k.ball(q+Vector3(0,.406,.031),Vector3(.064,.064,.03),RED)
		for j in 5: k.box(q+Vector3(0,j*.117-.306,.016),Vector3(width*.16,.028,.01),OAK)


func _counter(p: Vector3,width: float) -> void:
	k.box(p+Vector3(0,.415,.56),Vector3(width-.16,.83,.851),OAK)
	for j in 4:
		k.box(p+Vector3(0,.123+j*.199,1.006),Vector3(width-.13,.182,.057),WOOD)
	k.box(p+Vector3(0,.828,.546),Vector3(width,.136,1.067),LOG)
	k.box(p+Vector3(0,.891,.546),Vector3(width+.041,.067,1.101),Color("eca45f"))


func _canopy(p: Vector3,width: float,color: Color) -> void:
	k.box(p+Vector3(0,1.684,.066),Vector3(width-.26,1.79,.191),Color("42242a"))
	var strip := width/9.
	for s: float in [-1.,1.]:
		var rod := p+Vector3(s*width*.49,2.409,1.134)
		k.beam(rod,p+Vector3(s*width*.49,1.89,.147),.065,.066,OAK)
		k.cylinder(rod,rod+Vector3.RIGHT*s*.104,.068,GOLD,8)
		k.ball(rod+Vector3.RIGHT*s*.116,Vector3.ONE*.079,GOLD,7)
	k.box(p+Vector3(0,2.879,.076),Vector3(width+.199,.09,.102),WOOD)
	for i in 9:
		var q := p+Vector3((i-4)*strip,2.871,.064)
		var tint := color if i%2==0 else CREAM
		var side := Vector3.RIGHT*strip*.5
		var tip := q
		for j in 5:
			var t := (j+1)*.2
			var lower := q+Vector3(0,-.459*sqrt(t),1.114*t)
			k.quad(tip-side,tip+side,lower+side,lower-side,tint)
			tip = lower
		for j in 6:
			var a := j/6.
			var b := (j+1)/6.
			var u := tip+Vector3.RIGHT*(a-.5)*strip
			var v := tip+Vector3.RIGHT*(b-.5)*strip
			var edge1 := u+Vector3.DOWN*(.128+.115*sin(PI*a))
			var edge2 := v+Vector3.DOWN*(.128+.115*sin(PI*b))
			k.quad(u,edge1,edge2,v,tint.darkened(.036))
			k.beam(edge1,edge2,.022,.023,GOLD)
		if i%2==0:
			var at := tip+Vector3.DOWN*.257
			k.cylinder(at-Vector3.UP*.096,at,.049,GOLD,6,.011)
			k.ball(at,Vector3.ONE*.036,GOLD,6)


func banner(p: Vector3,c: Color) -> void:
	k.box(p,Vector3(1.09,.089,.13),GOLD)
	k.box(p-Vector3.UP*1.106,Vector3(.965,2.24,.093),c)
	for j in 4:
		var axis := Basis(Vector3.BACK,j*PI*.25)
		var r := .423 if j%2==0 else .285
		var center := p+Vector3(0,-1.04,.069)
		k.beam(center-axis.y*r,center+axis.y*r,.064,.047,GOLD)


func _bread(p: Vector3,width: float,rounds: bool) -> void:
	var panel := p+Vector3(0,-.502,.477)
	for s: float in [-1.,1.]:
		var post := panel+Vector3(s*(width*.5-.13),0,0)
		k.box(post,Vector3(.188,.751,.108),OAK)
		for h: float in [-.287,.287]:
			k.box(post+Vector3.UP*h,Vector3(.214,.148,.132),LOG)
			k.ball(post+Vector3(.0,h,.063),Vector3.ONE*.048,GOLD,6)
		if not rounds:
			Life.wheat(k,panel+Vector3(0,-.301,.073),s,.693)
			Life.wheat(k,panel+Vector3(s*.151,-.301,.073),s,.493)
	for m in 3:
		var center := p+Vector3((m-1)*width*.306,0,0)
		# 竹篮沿口的两圈藤，餐巾一角翻到外面，立起的长棍和圆包分开摆。
		for i in 18:
			var a := i*TAU/18.
			var b := (i+1)*TAU/18.
			var l := Vector3(.585*cos(a),0,.412*sin(a))
			var r := Vector3(.585*cos(b),0,.412*sin(b))
			k.quad(center+l*.82,center+l+Vector3.UP*.185,center+r+Vector3.UP*.185,center+r*.82,WOOD.darkened(i%2*.19))
			for j in 2:
				var ring := center+Vector3.UP*(.172+j*.043)
				k.beam(ring+l,ring+r,.052,.052,Color("d99442") if j else OAK)
		k.cylinder(center+Vector3.UP*.092,center+Vector3.UP*.146,.373,CREAM,12)
		if m==1:
			var left := center+Vector3(-.32,.244,.389)
			var right := center+Vector3(.32,.244,.389)
			var corner := center+Vector3(.053,-.052,.565)
			k.tri(left,right,corner,CREAM)
			k.beam(left+Vector3(.076,0,.018),corner+Vector3(.033,.038,.01),.027,.021,RED)
		for j in 3:
			var loaf := center+Vector3((j-1)*.278,.373 if j==1 else .275,-.083 if j==1 else .017)
			var crust := Color("bd5922").lerp(GOLD,.207*((m+j)%4))
			if rounds or m==2:
				k.ball(loaf,Vector3(.244,.196,.251),crust,10)
				for i in 3:
					var slash := loaf+Vector3((i-1)*.082,.15-abs(i-1)*.016,.108)
					k.beam(slash+Vector3(.041,.043,-.106),slash-Vector3(.041,.043,-.092),.029,.024,CREAM)
			else:
				var end := loaf+Vector3((j-1)*.114,.579+(j%2)*.082,-.083)
				k.cylinder(loaf-Vector3.UP*.133,end,.122,crust,9,.139)
				k.ball(end,Vector3(.14,.158,.14),crust)
				for i in 4:
					var slash := loaf.lerp(end,.243*i+.21)+Vector3.BACK*.128
					k.box(slash,Vector3(.179,.027,.023),CREAM,Basis(Vector3.BACK,.38))


func _fruit(p: Vector3,width: float) -> void:
	for i in 4:
		var q := p+Vector3(0,.105,0)
		var face := i%2==0
		q += (Vector3.RIGHT*(width*.5-.106) if face else Vector3.BACK*.38)*(-1 if i<2 else 1)
		k.box(q,Vector3(.081,.256,.847) if face else Vector3(width-.166,.256,.081),WOOD)
	for i in 20:
		var q := p+Vector3((i%7-3)*(width-.465)/7.,.264+(i%2)*.05,(int(i/7)-1)*.222)
		k.ball(q,Vector3(.159,.164,.151),RED.lerp(GOLD,(i%4)*.131))
		k.ball(q+Vector3(.051,.144,0),Vector3(.089,.038,.044),Color("78a344"),5)


func _cakes(p: Vector3,width: float) -> void:
	for side: float in [-1.,1.]:
		var q := p+Vector3(side*width*.219,0,0)
		k.cylinder(q,q+Vector3.UP*.045,.388,SEA,16,.439)
		for i in 5 if side<0 else 3:
			var at := q+Vector3.UP*(.048+i*.07)
			k.cylinder(at,at+Vector3.UP*.064,.357,CREAM.lerp(GOLD,.117*i),14)


func _pan(p: Vector3) -> void:
	stage = p
	var rim := p+Vector3.UP*.247
	k.cylinder(p,p+Vector3.UP*.121,.449,OAK)
	k.cylinder(p+Vector3.UP*.121,rim,.442,IRON,16,.631)
	k.cylinder(rim,rim+Vector3.UP*.021,.575,LOG,16)
	k.beam(rim+Vector3.RIGHT*.493,rim+Vector3(1.09,.285,0),.092,.113,IRON)


func _scale(p: Vector3) -> void:
	k.box(p+Vector3.UP*.169,Vector3(1.78,.338,.89),OAK)
	k.box(p+Vector3.UP*.379,Vector3(1.86,.089,.919),GOLD)
	k.box(p+Vector3(0,1.061,-.334),Vector3(.131,1.64,.102),LOG)
	var dial := p+Vector3(0,1.661,-.312)
	k.cylinder(dial,dial+Vector3.BACK*.177,.547,GOLD,16)
	dial += Vector3.BACK*.178
	k.cylinder(dial,dial+Vector3.BACK*.027,.486,CREAM,16)
	for i in range(-5,6):
		var axis := Basis(Vector3.BACK,i*.32)
		k.box(dial+axis.y*.415+Vector3.BACK*.032,Vector3(.022,.099,.015),LOG,axis)
	k.beam(dial+Vector3.BACK*.054,dial+Vector3(.217,.277,.054),.035,.042,RED)


func _coach(p: Vector3) -> void:
	k.box(p+Vector3.UP*1.224,Vector3(2.64,1.24,.674),Color("903e2d"))
	k.box(p+Vector3.UP*1.873,Vector3(2.836,.126,.788),OAK)
	k.box(p+Vector3(0,1.307,.362),Vector3(2.481,.617,.048),SEA)
	for s: float in [-1.,1.]:
		k.box(p+Vector3(s*.496,1.332,.412),Vector3(.067,.694,.084),GOLD)
		var center := p+Vector3(.882*s,.533,.563)
		for i in 12:
			var a := Vector3(cos(i*PI/6.),sin(i*PI/6.),0)
			var b := Vector3(cos((i+1)*PI/6.),sin((i+1)*PI/6.),0)
			k.beam(center+a*.49,center+b*.49,.092,.117,LOG)
			k.beam(center,center+a*.48,.036,.041,WOOD)
		k.cylinder(center,center+Vector3.BACK*.126,.115,GOLD)
	k.box(p+Vector3(0,1.304,.422),Vector3(.681,.433,.084),CREAM)
	for s: float in [-1.,1.]:
		k.beam(p+Vector3(0,1.255,.477),p+Vector3(s*.335,1.51,.477),.038,.029,RED)


func market(id: String,w: float,d: float) -> void:
	var width := w*2-.64
	_counter(Vector3(0,0,d-1.046),width)
	var stock := Vector3(0,.942,d-.51)
	stage = stock
	match id:
		"14":
			_cakes(stock,width*.88)
		"15": _pan(stock)
		"16":
			for i in 5:
				if i==2: continue
				var p := stock+Vector3((i-2)*.647,0,0)
				var c: Color = [RED,SEA,GOLD,SEA,RED][i]
				k.cylinder(p,p+Vector3.UP*.363,.25,c,10,.126)
				k.cylinder(p+Vector3.UP*.359,p+Vector3.UP*.506,.069,GOLD)
				k.ball(p+Vector3.UP*.544,Vector3.ONE*.084,WOOD)
