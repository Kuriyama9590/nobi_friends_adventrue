extends "res://mill_3d/town/rooms_art.gd"

## 家具以脚下中心为原点。只有会动的设备与近景需要连续重绘。
var key := ""
var time := 0.0
var _last := 0.0


func advance(delta: float) -> void:
	time += delta
	if time - _last < 1.0/30 and time >= _last: return
	_last = time
	if key in ["wheel","mill","soup","oven","spring","vista","hoist","dry","rope","knot","reply"]: queue_redraw()


func _draw() -> void:
	if key in ["up","down"]:
		if key=="up": _stairs()
		else: _stairwell()
		return
	halo(Vector2(6,0),Vector2(173,33),Color("2d152698"))
	halo(Vector2(3,-5),Vector2(146,15),Color("25122186"))
	match key:
		"plan":
			box(Rect2(-145,-153,290,148),HONEY,9,4)
			box(Rect2(-139,-147,278,136),CREAM,5,2)
			for i in labels.size():
				_tag(-69+138*(i%2),-114+69*floori(i/2.0),labels[i])
			shape(Art.star(Vector2(0,-80),16,5,0.62),GOLD,2)
		"wheel": _wheel()
		"mill": _mill()
		"grain","wheat","cases","hoist": _cargo()
		"ice","spring","reply": _tower()
		"oven","soup": _oven()
		"bed","guest": _bed()
		"basket": _basket()
		"keeper","taste","guild","wage","dinner","mix","seat","bench": _counter()
		"photo": _camera()
		"score","requests","map","post","dry","watch","vista","rope","knot": _rack()
		"book","market_list","list","receipts","carve","dye","paper","repair": _workbench()
		_: _rack()


func _table(cloth := SEA) -> void:
	for x in [-96,96]:
		halo(Vector2(x,0),Vector2(28,8),Color("27151bdc"))
		Craft.beam(self,Vector2(x,-50),Vector2(x,0),17)
		tack(x,-9)
	Craft.beam(self,Vector2(-112,-38),Vector2(112,-38),44)
	Craft.beam(self,Vector2(-116,-53),Vector2(116,-53),33,Color(1.35,1.25,1.12))
	line(Vector2(-110,-40),Vector2(110,-40),Color("ffe4a68a"),1.4)
	wash(Rect2(-65,-68,130,29),cloth.darkened(.18),cloth.lightened(.08))
	wash(Rect2(-65,-39,130,21),cloth.darkened(.02),cloth.darkened(.41))
	Etch.grain(self,Rect2(-65,-68,130,50))
	draw_dashed_line(Vector2(-61,-24),Vector2(61,-24),Color("f2d58ec0"),1.25,5)
	for x in [-94,94]: tack(x,-28)


## 一楼由左下往右后方走，沿东墙的平台折返。二楼看见的是回折段的上半截。
## 踏板、踢面、侧梁和栏杆共用梯级端点。只从原图集取黄铜柱头、雕花和车木件。
func _board(a: Vector2,across: Vector2,back: Vector2,index: int,light: float) -> void:
	var tint := Color(1.14,1.08,1.01)*Color(light,light,light)
	var sample_rect := Rect2(649,637+78*posmod(index,8),569,60)
	Craft.surface(self,[a,a+across,a+across+back,a+back],sample_rect,
		[tint,tint.darkened(.07),tint.darkened(.27),tint.darkened(.17)],index%2==0)
	draw_line(a,a+across,Color("ffdf9f")*Color(1,1,1,clampf(light*.53,0.,.82)),1.5,true)


func _rail(a: Vector2,b: Vector2,count: int,h: float,major := true) -> void:
	var rise := Vector2.UP*h
	var sheet := Craft.sheet(Craft.HEARTH)
	for i in range(1,count):
		var s := a.lerp(b,float(i)/count)
		draw_texture_rect_region(sheet,Rect2(s.x-7,s.y-h,14,h+1),Rect2(430,564,38,104),Color("e1c6a9"))
	Craft.beam(self,a+rise,b+rise,8,Color(1.31,1.18,1.05))
	draw_line(a+rise+Vector2.UP*2,b+rise+Vector2.UP*2,Color("ffe699a6"),1.25,true)
	for p in [a,b]:
		if not major and p==a: continue
		draw_texture_rect_region(sheet,Rect2(p.x-11,p.y-h-15,22,h+16),Rect2(45,677,76,307))


func _stairs() -> void:
	const START := Vector2(-110,-39)
	const WIDTH := Vector2(69,47)
	const RUN := Vector2(14,-7)
	const RISE := Vector2(0,-11)
	const COUNT := 10
	const LANDING := Vector2(50,-25)
	var top := START+(RUN+RISE)*COUNT
	var toe := START+WIDTH
	var nose := top+WIDTH
	var wall := nose+LANDING
	var heel := toe+RUN*COUNT
	# 墙内楼板有承重柱、斜撑和暗面。侧向投影顺地板落到右墙。
	halo(Vector2(33,-35),Vector2(166,102),Color("221628ae"))
	draw_polygon([START+Vector2(-17,2),top-RISE*COUNT,wall-RISE*COUNT,toe+Vector2(7,8)],
		[Color("42232a35"),Color("331b2890"),Color("29182bd0"),Color("3e212b59")])
	Craft.beam(self,wall+Vector2.DOWN*110,wall,17)
	Craft.beam(self,heel,nose,18)
	Craft.beam(self,wall+Vector2.DOWN*53,nose+Vector2.DOWN*5,12)
	Craft.beam(self,heel,wall+Vector2.DOWN*110,10)
	_board(nose,LANDING,Vector2.DOWN*18,3,.79)
	_board(top,WIDTH,LANDING,5,1.29)
	Craft.beam(self,top+LANDING,wall,10)
	# 半层的平台伸到墙内，后侧留出通向回折段的开口。
	_rail(nose,wall,2,37.,false)
	_rail(START,top,COUNT,36.)
	draw_polygon([toe,nose,heel],[Color("46261a"),Color("80442a"),Color("341c1c")],
		[Vector2(.51,.52),Vector2(.97,.6),Vector2(.97,.97)],Craft.sheet(Craft.SURFACES))
	# 由远及近逐块铺设，木纹沿横向走，前唇略压住踢面。
	for i in range(COUNT-1,-1,-1):
		var p := START+(RUN+RISE)*i
		_board(p,WIDTH,RISE,i+2,.94)
		_board(p+RISE,WIDTH,RUN,i,1.52-.027*i)
		draw_line(p+RISE+Vector2.DOWN*2,p+RISE+WIDTH+Vector2.DOWN*2,Color("3b1c1cac"),2.,true)
		draw_line(p+RISE,p+RISE+WIDTH,Color("ffd387cc"),1.8,true)
	var beam := toe+Vector2.UP*5
	Craft.beam(self,beam,nose,13)
	Craft.beam(self,toe,heel,10)
	Craft.beam(self,heel,nose,10)
	Craft.beam(self,toe.lerp(heel,.52),toe.lerp(nose,.52),6)
	# 雕花与梯下三角侧板共面，用倾斜的纹理坐标贴合侧面的进深。
	var ornament := Rect2(337,852,96,75)
	var tex := Craft.sheet(Craft.HEARTH)
	var uv := ornament.position/tex.get_size()
	var uv_end := ornament.end/tex.get_size()
	draw_polygon([Vector2(48,-112),Vector2(87,-132),Vector2(87,-70),Vector2(48,-50)],
		[Color("dbc0a6")],[uv,Vector2(uv_end.x,uv.y),uv_end,Vector2(uv.x,uv_end.y)],tex)
	_rail(beam,nose,COUNT,37.)


func _stairwell() -> void:
	# 楼上从左侧平台向右下行。每向下一级，远边再下沉一级的高度，
	# 近边被本层楼板截住。楼洞外缘围三面护栏，左侧踏入口始终敞开。
	const LEFT := -94.
	const RIGHT := 133.
	const FAR := -102.
	const NEAR := 6.
	const RUN := 23.
	const DROP := 12.
	var back := Vector2(LEFT,FAR)
	var front := Vector2(LEFT,NEAR)
	var width := Vector2(RIGHT-LEFT,0)
	var depth := Vector2(0,NEAR-FAR)
	halo(Vector2(18,-37),Vector2(168,114),Color("28152096"))
	_rail(back,back+width,10,36.)
	wash(Rect2(back,width+depth),Color("532d21"),Color("160f19"))
	for j in 4:
		_board(back+Vector2.DOWN*(j*25),width,Vector2.DOWN*25,5+j,.57-j*.11)
	for i in 8:
		var a := back+Vector2(i*RUN,(i+1)*DROP)
		var tread := Vector2(0,NEAR-a.y)
		_board(a,tread,Vector2(RUN,0),7-i,1.53-i*.166)
		draw_line(a+Vector2(3,0),a+tread+Vector2(3,0),Color("2b172573"),3.,true)
	draw_polygon([back,back+width,front+width,front],
		[Color("42212a09"),Color("141021d4"),Color("0d0b1cca"),Color("2a172a1a")])
	for p in [back,front]: Craft.beam(self,p,p+width,10)
	Craft.beam(self,back,front,15,Color(1.29,1.18,1.12))
	Craft.beam(self,back+width,front+width,15)
	_rail(back+width,front+width,4,36.,false)
	_rail(front,front+width,10,36.)


func _wheel() -> void:
	var on: bool = flags.get("mill_on",false)
	# 水槽的前沿压住水轮下缘。水帘从后方落入槽内，木轮沿原来的轴心转。
	halo(Vector2(-17,-69),Vector2(146,101),Color("27192abb"))
	for x in [-104,6]:
		Craft.beam(self,Vector2(x,-151),Vector2(x,-16),13)
	Craft.beam(self,Vector2(-107,-94),Vector2(-43,-149),10)
	Craft.beam(self,Vector2(-114,-37),Vector2(111,-37),19)
	wash(Rect2(-113,-36,224,29),Color("153743"),Color("418f89"))
	for i in 26:
		var x := -100+posmod(i*31,195)
		var y := -20+9*sin(i+time*(4 if on else 1))
		line(Vector2(x,y),Vector2(x+6+i%7,y-1),Color("9cf8dd68"),1.2)
	timber(Vector2(-112,-150),Vector2(11,-150),15)
	Craft.beam(self,Vector2(-115,-143),Vector2(12,-143),5)
	for x in [-104,6]: tack(x,-149)
	if on:
		draw_polygon([Vector2(-13,-141),Vector2(13,-141),Vector2(-7,-24),Vector2(-49,-24)],
			[Color("a5e2c5"),Color("71adb9"),Color("28838bb0"),Color("235a68dc")])
		for i in 17:
			var f := fposmod(time*1.75+i*.28,1.)
			var p := Vector2(-12+i*1.5-f*29,-138+f*108)
			line(p,p+Vector2(-2,7+i%5),Color("c8f9e685"),1.+i%3*.6)
	halo(Vector2(-20,-67),Vector2(113,92),Color("170f1abb"))
	draw_set_transform(Vector2(-25,-80),time*1.5 if on else 0)
	Craft.part(self,Craft.WHEEL,Rect2(-75,-75,150,150))
	draw_set_transform(Vector2.ZERO)
	if on:
		halo(Vector2(-25,-15),Vector2(86,18),Color("93ece8ca"))
		for i in 22:
			var f := fposmod(time*2.4+i*.38,1.)
			oval(-26+sin(2.4*i)*(35+f*24),-12-55*f*(1.-f)*absf(cos(i)),2.5-f,1.5,Color("d9fff4b6"))
	Craft.beam(self,Vector2(-115,-6),Vector2(113,-6),14)
	for x in [-109,106]:
		Craft.beam(self,Vector2(x,-42),Vector2(x,0),11)
		tack(x,-10)
	Craft.beam(self,Vector2(83,-67),Vector2(83,-2),31)
	for y in [-61,-12]:
		wash(Rect2(66,y,34,7),Color("deb477"),Color("6c4028"))
		for x in [71,95]: tack(x,y+3)
	var p := Vector2(83,-49)
	var h := p+Vector2(28,-18) if on else p+Vector2(-8,-72)
	oval(p.x,p.y,12,12,Color("855434"),1.6,DARK)
	oval(p.x,p.y,10,10,Color("412e2e"),1.4,GOLD)
	timber(p,h,9)
	tack(p.x,p.y)
	oval(h.x,h.y,11,11,Color("60222a"),1.5,DARK)
	halo(h-Vector2(2,2),Vector2(14,14),Color("f65e27"))
	oval(h.x-4,h.y-4,2.6,2.2,CREAM)


func _gear(at: Vector2,r: float,angle: float,n: int) -> void:
	halo(at+Vector2(4,5),Vector2(r*1.6,r*1.4),Color("180d16ae"))
	draw_arc(at,r*.89,0,TAU,64,Color("503127"),11,true)
	for j in n:
		var d := Vector2.from_angle(TAU*j/n+angle)
		timber(at,at+d*(r-4),8)
		timber(at+d*r-d.orthogonal()*r*0.17,at+d*r+d.orthogonal()*r*0.17,12)
	for i in 3:
		draw_arc(at,r*.89-i*2.,0,TAU,64,[Color("a05d34"),Color("77452f"),Color("492623")][i],2.5,true)
	draw_arc(at,r*.89+1,PI*.78,PI*1.82,36,Color("f1c583"),1.8,true)
	for j in n:
		var pin := at+Vector2.from_angle(TAU*j/n+angle)*(r*.89-1)
		oval(pin.x,pin.y,1.6,1.6,Etch.BRASS,.8,DARK)
	oval(at.x,at.y,r*.37,r*.37,Color("573b2b"),1.6,DARK)
	oval(at.x,at.y,r*.27,r*.27,Color("825336"),1.4,Etch.BRASS)
	tack(at.x,at.y)


func _millstone(y: float,angle: float) -> void:
	# 每块磨盘的侧壁从同一块石料连续取样，环向转动的錾槽投影在椭圆盘面上。
	var mid := Vector2(0,y)
	var axis := Vector2(76,17)
	var height := Vector2(0,22)
	var top := Art._oval(0,y,axis.x,axis.y)
	var uv := PackedVector2Array()
	for v in top: uv.append(Vector2(.24,.74)+(v-mid)/axis*.21)
	oval(0,y+22,76,17,Color("352325"),2.,Color("472d28"))
	for i in 16:
		var a := mid+Vector2.from_angle(PI*i/16.)*axis
		var b := mid+Vector2.from_angle(PI*(i+1)/16.)*axis
		var c := Color("cdc3b8").darkened(.51-.45*sin(PI*i/16.-.42))
		var d := Color("cdc3b8").darkened(.51-.45*sin(PI*(i+1)/16.-.42))
		Craft.surface(self,[a,b,b+height,a+height],Rect2(530-i*32,801,32,71),[c,d,d.darkened(.38),c.darkened(.38)])
		draw_line(a+height*.78,b+height*.78,Color("48352dce"),2.,true)
		draw_line(a+height*.7,b+height*.7,Color("eac58085"),1.,true)
	draw_polygon(top,[Color("fff7e9")],uv,Craft.sheet(Craft.SURFACES))
	oval(0,y,75,16,Color.TRANSPARENT,1.3,Color("f2d8b2"))
	for i in 14:
		var t := TAU*i/14.+angle
		var a := mid+Vector2.from_angle(t)*axis*.34
		var b := mid+Vector2.from_angle(t+.38)*axis*.94
		draw_line(a+Vector2.DOWN,b+Vector2.DOWN,Color("fff6cfcc"),1.3,true)
		draw_line(a,b,Color("67544ad9"),1.5,true)
	oval(0,y,23,6,Color("52382b"),1.1,Color("805135"))


func _mill() -> void:
	_table(OAK)
	halo(Vector2(0,-46),Vector2(104,24),Color("211321ec"))
	_millstone(-74,0.)
	_millstone(-99,time*1.55 if flags.get("mill_on") else 0.)
	halo(Vector2(4,-101),Vector2(62,14),Color("29131bd6"))
	Craft.beam(self,Vector2(0,-148),Vector2(0,-98),25)
	# 木斗由六片有明暗的斜板组成，底部的铜箍压在磨眼上。
	for j in 6:
		var a := Vector2(-52+j*104./6.,-168)
		var b := a+Vector2(104./6.,0)
		var c := Color(1.51,1.32,1.12).darkened(.39*pow((j-2.)/3.,2))
		Craft.surface(self,[a,b,Vector2(b.x*.32,-109),Vector2(a.x*.32,-109)],Rect2(733,638+j*77,126,57),
			[c,c.darkened(.21),c.darkened(.38),c.darkened(.23)])
	for y in [-140,-112]:
		var r: float = 17.+(-109-y)*.57
		wash(Rect2(-r,y-3,2*r,6),Color("efc67a"),Color("623720"))
		for x in [-r+4,r-4]: tack(x,y)
	oval(0,-168,54,11,Color("45231c"),2,Etch.BRASS)
	for i in 28:
		oval(38*sin(i*3.71),-168+5*cos(i*2.2),3,2,SUN if i%2 else HONEY)
	if flags.get("flour"):
		oval(64,-24,38,8,CREAM,1)
		for i in 20:
			oval(57+7*sin(i*3.7),-61+fposmod(i*5.1+time*50,39),2,1.5,CREAM)


func _cargo() -> void:
	if key == "cases":
		for i in 4:
			var x := -92+88*(i%2)+i*6
			var y := -46-48*floori(i/2.0)
			var dye: Color = [SEA,RUST,HONEY,BLUE][i]
			halo(Vector2(x+45,y+48),Vector2(59,9),Color("261320df"))
			box(Rect2(x+25,y-11,28,17),DARK,6)
			box(Rect2(x+29,y-7,20,12),Color("9b6a45"),4)
			box(Rect2(x,y,78,47),dye.darkened(.32),6,2,DARK)
			var body := Rect2(x+2,y+2,74,43)
			wash(body,dye.lightened(.13),dye.darkened(.43))
			draw_texture_rect_region(Craft.sheet(Craft.SURFACES),body,Craft.LIME,Color("d6b58034"))
			Etch.outline(self,body.grow(-2),4,Color("f2d9a36b"))
			wash(Rect2(x+2,y+13,74,5),Color("3d2026be"),Color("2512150a"))
			draw_dashed_line(Vector2(x+4,y+11),Vector2(x+74,y+11),Color("efd49bb2"),1.,2.)
			for u in [x+13,x+57]:
				wash(Rect2(u,y,9,47),Color("97522c"),Color("382121"))
				draw_line(Vector2(u+1,y),Vector2(u+1,y+46),Color("eab47597"),1.)
				wash(Rect2(u-1,y+10,11,8),Color("ffe3a3"),Color("97522c"))
				draw_rect(Rect2(u+1,y+12,7,4),DARK)
				tack(u+4,y+27)
			for u in [x+4,x+74]:
				for v in [y+4,y+43]:
					oval(u,v,3.6,3.6,Etch.BRASS,1.,DARK)
					oval(u-1,v-1,1.6,1.4,CREAM)
		line(Vector2(49,-101),Vector2(86,-82),Etch.BRASS,1.8)
		oval(87,-79,12,12,Etch.BRASS,1.4,DARK)
		oval(87,-79,10,10,Color("78412c"),1.,SUN)
		Etch.glint(self,Vector2(87,-79),8.)
		return
	if key == "hoist":
		var y := -36-41*(0.5+0.5*cos(time*1.5)) if flags.get("hoisted") else -24.0
		for x in [-76,76]: timber(Vector2(x,-154),Vector2(x,0),18,OAK)
		timber(Vector2(-95,-154),Vector2(95,-154),15)
		_gear(Vector2(0,-139),21,time*1.5,6)
		line(Vector2(0,-139),Vector2(0,y),Color("74422b"),6)
		line(Vector2(-1,-139),Vector2(-1,y),Etch.BRASS,3)
		for j in range(-133,floori(y),6): draw_line(Vector2(-2,j+2),Vector2(2,j-1),Color("82512cba"),1.5,true)
		bag(0,y)
		return
	if key == "grain":
		_table()
		_person(-65,-70,GOLD)
		bag(31,-42)
		bag(88,-23)
	else:
		for i in 3: bag(-56+56*i,-53)
		for i in 4: bag(-85+56*i,0)


func _swing() -> float:
	return 0.19*sin(time*6)*exp(-time*0.74) if key=="spring" and flags.get("spring_bell") else 0.0


func ring() -> Vector2:
	return Vector2(0,-155)+Vector2(0,160*0.77).rotated(_swing())


func _tower() -> void:
	var small := key=="spring"
	var c := GOLD if small else JADE if key=="ice" else HONEY
	var size := 0.77 if small else 1.0
	Craft.beam(self,Vector2(-102,-158),Vector2(102,-158),16)
	for x in [-89,89]:
		Craft.beam(self,Vector2(x,-158),Vector2(x,0),16)
		tack(x,-137)
	draw_set_transform(Vector2(0,-155),_swing(),Vector2.ONE*size)
	Craft.part(self,Craft.BELL,Rect2(-60,-3,120,127),Color.WHITE.lerp(c,.26))
	line(Vector2(0,110),Vector2(0,156),GOLD,5)
	oval(0,160,11,12,Color.TRANSPARENT,4,HONEY)
	draw_set_transform(Vector2.ZERO)
	if small and flags.get("delivered"):
		line(Vector2(-67,-155),Vector2(-67,-91),RUST,4)
		bell(-67,-78)


func _bread(x: float,y: float) -> void:
	halo(Vector2(x+2,y+5),Vector2(37,10),Color("321321c0"))
	var w := 44.+5.*cos(x*.15)
	var h := 25.+4.*sin(x*.27)
	draw_set_transform(Vector2(x,y),.1*sin(x))
	Craft.part(self,Craft.LOAF,Rect2(-w*.5,10-h,w,h),Color.WHITE.lerp(Color("cb926c"),.23+.21*sin(x)),x<0)
	draw_set_transform(Vector2.ZERO)


func _camera() -> void:
	_table(RUST)
	timber(Vector2(-32,-103),Vector2(-62,-48),7)
	timber(Vector2(-32,-103),Vector2(-2,-48),7)
	box(Rect2(-62,-157,51,30),OAK,5,2)
	oval(5,-148,8,6,RUST,1.5)
	box(Rect2(-92,-147,119,66),Color("281c24"),5,1.5)
	Craft.beam(self,Vector2(-90,-114),Vector2(25,-114),62)
	wash(Rect2(-90,-142,115,54),Color("1c4550c9"),Color("0e1923d0"))
	for y in [-143,-88]:
		wash(Rect2(-91,y,116,5),Color("fcda92"),Color("865031"))
		for x in [-84,18]: tack(x,y+2)
	for i in 8: line(Vector2(-80,-126+i*4),Vector2(-70,-126+i*4),Color("d1ae755e"),1.3)
	halo(Vector2(-29,-104),Vector2(49,49),Color("140d1ae3"))
	for i in 4:
		var radius := [32,27,24,21][i] as int
		oval(-34,-111,radius,radius,[Color("a87340"),DARK,Color("89623d"),Color("142634")][i],1.8)
		draw_arc(Vector2(-34,-111),radius-1,3.16,5.4,24,Color("ffe4a6d1"),1.2,true)
	halo(Vector2(-31,-107),Vector2(21,21),Color("318d90c4"))
	oval(-41,-119,4.5,4.5,CREAM)
	oval(-27,-106,2,2,JADE)
	box(Rect2(45,-131,60,82),CREAM,4,1.4)
	Etch.grain(self,Rect2(45,-131,60,82))
	slab(51,-124,47,55,JADE)
	if flags.get("registered"):
		for i in 5:
			var x := 59+15*(i%3)+7*floori(i/3.0)
			var y := -105+20*floori(i/3.0)
			if i<3: oval(x,y-5,6,6,CREAM,1)
			oval(x,y,7,7,[CREAM,CREAM,CREAM,STONE,GOLD][i],1)
			for k in [-1,1]: oval(x+k*2.5,y,1,1,DARK)
	else: shape(Art.star(Vector2(74,-96),16,5,0.5),SUN,2)


func _oven() -> void:
	halo(Vector2(0,-51),Vector2(170,112),Color("311828c1"))
	Craft.part(self,Craft.OVEN,Rect2(-115,-129,230,133))
	# 火苗从炉膛内的炭床升起，石拱与后面的墙面只接到橘色反光。
	halo(Vector2(0,-35),Vector2(100,74),Color("ff8323aa"))
	for i in 9:
		var x := -31+i*8
		var flame := 11+(25-absf(x)*.52)*(.64+.34*sin(time*5.8+i*2.4))
		var lean := 4*sin(4.1*time+i)
		var y := -24-flame
		halo(Vector2(x,-25),Vector2(19,10),Color("ff5214db"))
		var mid := Vector2(x+lean*.36,-24-flame*.43)
		draw_polygon([Vector2(x-6,-24),mid-Vector2(5,0),Vector2(x+lean,y),mid+Vector2(5,0),Vector2(x+6,-24)],
			[Color("ff672dd6"),Color("ff8821e4"),Color("ff72164d"),Color("ff9927ee"),Color("ff672dd6")])
		oval(x,-27,4.4,flame*.28,Color("ffe683dd"))
		halo(Vector2(x,-24),Vector2(11,13),Color("fff2bcbd"))
	if key == "soup":
		oval(0,-140,54,25,BLUE,2)
		oval(0,-153,52,12,HONEY,2)
		for i in 5: oval(-37+i*16,-150+4*sin(i+time*3),7,4,GRASS if i%2 else CREAM)
		timber(Vector2(20,-145),Vector2(52,-186),6)
	else:
		Craft.beam(self,Vector2(-101,-125),Vector2(99,-125),7)
		_bread(-58,-135)
		_bread(-13,-137)
		_bread(23,-133)
		if flags.get("breakfast"): _bread(73,-11)
		else:
			halo(Vector2(73,-7),Vector2(40,13),Color("291423bc"))
			oval(73,-14,24,9,Color("915439"))
			oval(73,-17,25,9,Color("f3d39b"))
			oval(73,-17,20,6,Color("b78454"))


func _bed() -> void:
	for x in [-54,54]:
		var shade := Color("ab4d3a") if x<0 else Color("326b69")
		Craft.beam(self,Vector2(x-47,-137),Vector2(x+47,-137),23)
		for u in [x-47,x+47]:
			Craft.beam(self,Vector2(u,-149),Vector2(u,-3),10)
			tack(u,-140)
		wash(Rect2(x-43,-131,86,115),Color("c3a479"),Color("fff0cb"))
		Dressing.pillow(self,Vector2(x,-110),36.,16.,Color("ffedc7"))
		wash(Rect2(x-44,-90,88,74),shade.lightened(.1),shade.darkened(.32))
		for i in range(-3,4):
			halo(Vector2(x+i*12,-56),Vector2(9,54),Color("230f2036") if i%2 else Color("ffcf8640"))
		Etch.grain(self,Rect2(x-44,-90,88,74))
		Dressing.pillow(self,Vector2(x,-84),44.,6.,shade.lightened(.17))
		for i in 3: Etch.glint(self,Vector2(x-24+i*24,-51),6.+3*(i%2),Etch.BRASS)
		Craft.beam(self,Vector2(x-50,-16),Vector2(x+50,-16),15)
		for u in [x-47,x+47]: tack(u,-16)


func _basket() -> void:
	for i in 4:
		draw_arc(Vector2(0,-45),82-i*3,PI,TAU,64,Color("7b492a") if i%2==0 else Color("c9904b"),3.6,true)
	oval(0,-54,99,27,Color("64361e"),4,Color("b47843"))
	halo(Vector2(0,-47),Vector2(108,30),Color("220f14df"))
	if flags.get("basket"):
		box(Rect2(-74,-75,148,43),JADE,14,2)
	if flags.get("attic_reply"):
		box(Rect2(-24,-86,63,32),CREAM,9,2)
		shape(Art.star(Vector2(8,-70),9,4,0.4),GOLD,0)
	for j in 9:
		var w := 98.-j*2.5
		for i in 16:
			var t := -1.+i*.125
			var c := Color("bb8042").lightened(.17 if (i+j)%2==0 else .0).darkened(.35*t*t)
			var a := Vector2(t*w,-55+j*5.4+10*(1.-t*t))
			var b := Vector2((t+.125)*w,-55+j*5.4+10*(1.-pow(t+.125,2)))
			draw_line(a,b,Color("5b301c"),6.,true)
			draw_line(a,b,c,4.8,true)
			draw_line(a-Vector2.DOWN,b-Vector2.DOWN,c.lightened(.18),1.,true)
	arc_line([-98,-55,-36,-37,36,-37,98,-55],Color("734122"),6.)
	arc_line([-98,-56,-36,-38,36,-38,98,-56],Color("deb474"),2.)


# 居民只有两只贴着身子的豆豆手。
func _person(x: float,y: float,c: Color) -> void:
	draw_set_transform(Vector2(x,y))
	var hair := Color({"guild":"71474c","dinner":"5a3f3c","grain":"9e623e","keeper":"beb0a2","wage":"704134"}.get(key,"ad6139"))
	var skin := Color({"guild":"ffc59f","dinner":"f4bd90","grain":"efa875","keeper":"f1c896"}.get(key,"ffdfbd"))
	box(Rect2(-34,-51,68,63),c,19,3)
	if key in ["taste","grain","dinner"]:
		poly([-17,-34,17,-34,20,7,-20,7],CREAM,1.8)
		box(Rect2(-10,-19,20,12),SUN,4,1)
	if key in ["dinner","keeper"]:
		oval(-29,-102,19,20,hair,2)
		oval(-27,-113,13,4,hair.lightened(0.24))
	if key=="guild":
		for side in [-1,1]:
			draw_set_transform(Vector2(x,y),0,Vector2(side,1))
			curve([31,-83,42,-79,52,-81,59,-92,62,-70,53,-55,33,-56],skin,2)
			oval(48,-58,4,5,GOLD,1)
		draw_set_transform(Vector2(x,y))
	oval(0,-68,43,39,skin,3)
	oval(0,-94,46,20,hair,3)
	curve([-44,-84,-32,-127,31,-120,42,-87,28,-75,13,-77,5,-86,-6,-75,-29,-74,-44,-84],hair,1.8)
	for side in [-1,1]:
		oval(side*38,-78,8,16,hair,2)
		oval(side*14,-66,3.8,5,DARK)
		oval(side*14-1,-68,1.1,1.6,CREAM)
		oval(side*26,-55,7,4,Color("ed81678a"))
		oval(side*31,-16,10,10,skin,2)
		oval(side*31-3,-19,2,2,Color("fff0dab0"))
		if key in ["keeper","wage"]: oval(side*15,-65,12,11,Color("fcffff1d"),2,DARK)
	if key in ["keeper","wage"]: line(Vector2(-3,-65),Vector2(3,-65),DARK,2)
	arc_line([-6,-55,-3,-48,3,-48,6,-55],WOOD,2)
	if key=="taste":
		box(Rect2(-37,-119,74,20),CREAM,7,2)
		for i in 3: oval(-26+i*26,-119-9*(i%2),21,14,CREAM,1.5)
	elif key=="dinner":
		arc_line([-42,-92,-20,-110,14,-103,40,-91],RUST,11)
		oval(32,-95,9,9,GOLD,2)
	elif key=="keeper":
		arc_line([-26,-118,-41,-109,-14,-94,-9,-104],CREAM,4)
	else:
		box(Rect2(-39,-116,78,21),c,10,2)
		line(Vector2(-30,-103),Vector2(30,-103),SUN,3)
		shape(Art.star(Vector2(1,-106),8,5,0.57),GOLD,1)
	draw_set_transform(Vector2.ZERO)


func _counter() -> void:
	if key in ["bench","seat"]:
		for x in [-96,96]: timber(Vector2(x,-88),Vector2(x,1),16)
		for y in [-83,-59,-27]: timber(Vector2(-104,y),Vector2(104,y),22)
		if key == "bench":
			bag(42,-31)
		else:
			oval(0,-37,24,10,JADE,2)
		return
	if key!="mix": _person(-47,-62,{"keeper":BLUE,"wage":RUST,"guild":SEA,"taste":RUST}.get(key,JADE))
	_table(RUST if key in ["taste","dinner"] else SEA)
	match key:
		"mix":
			bag(-78,-58)
			halo(Vector2(-5,-45),Vector2(54,14),Color("20152bdc"))
			oval(-8,-63,38,21,Color("285454"))
			oval(-8,-65,37,19,Color("487468"))
			oval(-12,-68,31,16,Color("729884"))
			oval(-8,-75,38,13,CREAM,1,Color("4c5745"))
			oval(-8,-75,25,8,SUN)
			Craft.beam(self,Vector2(2,-78),Vector2(26,-137),8)
			for i in 2:
				var x := 58+i*34
				var y := -70+i*10
				halo(Vector2(x+3,y+4),Vector2(28,10),Color("221524cd"))
				box(Rect2(x-17,y-48,34,53),Color("d7b48a"),6,1,Color("6d4531"))
				box(Rect2(x-15,y-45,26,48),Color("f1dbb4"),5)
				Craft.beam(self,Vector2(x-18,y-47),Vector2(x+18,y-47),10)
				caption("盐" if i==0 else "糖",x,y-13,17,DARK)
			if flags.get("jar"):
				box(Rect2(-30,-163,41,61),Color("fff5bacc"),9,2)
				box(Rect2(-31,-169,43,11),HONEY,4,2)
				arc_line([-21,-149,-25,-139,-22,-125,-21,-119],Color.WHITE,4)
				shape(Art.star(Vector2(-5,-127),12,5,0.55),GOLD,1)
		"taste":
			_chalkboard()
			_bread(-86,-60)
			_bread(-7,-64)
			_bread(-49,-51)
			fruit(95,-55)
		"dinner":
			for i in 5:
				var x := -85+i*42
				oval(x,-58,19,11,CREAM,2)
				oval(x,-60,16,8,GOLD)
				oval(x+4,-62,5,3,GRASS)
		"keeper": bell(45,-82)
		"wage","guild":
			_ledger(30,-82)
			tack(81,-64)
			if (key=="guild" and flags.get("stool")) or (key=="wage" and flags.get("spokesperson")=="stand"):
				for x in [-106,-76]: timber(Vector2(x,-24),Vector2(x,2),8)
				oval(-91,-26,28,10,GOLD,2)
			if flags.get("wages") and key=="wage":
				for i in 4: oval(79,-50-5*i,11,5,GOLD,2)


func _chalkboard() -> void:
	# 黑板立在桌面上。名字最长十二字，超过六字再分行。
	halo(Vector2(63,-57),Vector2(74,13),Color("331528d7"))
	for x in [22,98]: Craft.beam(self,Vector2(x,-89),Vector2(x,-56),8)
	var board := Rect2(12,-130,96,57)
	wash(board,Color("2c342c"),Color("4d574d"))
	Etch.grain(self,board)
	for x in [12,108]:
		Craft.beam(self,Vector2(x,-131),Vector2(x,-67),7)
	for y in [-131,-71]:
		Craft.beam(self,Vector2(7,y),Vector2(113,y),8,Color(1.24,1.18,1.12))
		for x in [12,108]: tack(x,y)
	line(Vector2(25,-76),Vector2(36,-76),Color("fff1ccd9"),2.6)
	var text: String = flags.get("bread_name","")
	if text.is_empty(): text = "今日试吃" if flags.get("apron",true) else "请勿叫醒"
	caption(text.left(6),60,-105 if text.length()>6 else -96,14)
	if text.length()>6: caption(text.substr(6),60,-87,14)


func _ledger(x: float,y: float) -> void:
	halo(Vector2(x+4,y+34),Vector2(104,19),Color("361623cf"))
	box(Rect2(x-65,y-34,130,73),Color("6c3926"),6,2)
	for i in [-1,1]:
		var left: float = x+i*30-30
		box(Rect2(left,y-33,60,69),Color("c19254"),3,.9)
		var page := Rect2(left,y-36,60,69)
		wash(page,Color("fff0c2"),Color("e9ce97"))
		Etch.grain(self,page)
		draw_polygon([Vector2(x,y-36),Vector2(x+15*i,y-36),Vector2(x+15*i,y+33),Vector2(x,y+33)],
			[Color("794029a1"),Color("93614500"),Color("93614500"),Color("79402998")])
		for j in 5:
			var start:=Vector2(left+8,y-26+j*10)
			line(start,start+Vector2(41,0),Color("a47e5145"),.8)
			for k in 3:
				var a:=start+Vector2(k*14,-1.2)
				line(a,a+Vector2(7+4*sin(j*7+k*3+i),.4),Color("785332bd"),1.1)
	oval(x+36,y+20,9,9,Color("7a3327"))
	oval(x+35,y+18,9,9,RUST,1.,Color("a4402f"))
	draw_arc(Vector2(x+35,y+18),7,3.1,5.3,16,Color("ffa06c"),1.1,true)
	shape(Art.star(Vector2(x+35,y+18),6,5,0.51),SUN,0)


func _bud(x: float,y: float,c: Color) -> void:
	line(Vector2(x,y-24),Vector2(x,y+18),c,4)
	for i in [-1,1]: curve([x,y-9,x+i*7,y-28,x+i*28,y-32,x+i*29,y-29,x+i*27,y-7,x+i*7,y-4,x,y-9],c,0)
	arc_line([x-22,y+20,x-13,y+11,x+13,y+11,x+22,y+20],c,4)


func _workbench() -> void:
	_table(BLUE)
	match key:
		"book":
			_ledger(0,-91)
			if flags.get("attic_reply"):
				for x in [-53,-28]:
					box(Rect2(x,-114,21,39),RUST if x< -30 else SEA,4,1)
					box(Rect2(x+2,-111,17,9),CREAM,3,1)
					shape(Art.star(Vector2(x+10,-89),6,4,0.45),GOLD,0)
				if flags.get("lamp_letter"):
					box(Rect2(14,-112,28,39),SUN,6,1)
					box(Rect2(13,-116,30,8),HONEY,3,1)
					shape(Art.star(Vector2(28,-89),12,5,0.48),CREAM,1)
				else:
					draw_arc(Vector2(30,-96),17,PI,TAU,24,OAK,3,true)
					oval(30,-94,20,11,HONEY,2)
					box(Rect2(20,-107,19,11),CREAM,3,1)
			oval(87,-65,15,8,BLUE,2)
			line(Vector2(88,-69),Vector2(102,-130),WOOD,3)
			oval(102,-125,6,16,CREAM,1)
		"receipts":
			for i in 4:
				var x := -95+i*49
				var y := -141+10*(i%2)
				var page := Rect2(x,y,43,75)
				box(page.grow(2),Color("49222abc"),2)
				wash(page,CREAM,Color("d4ac72"))
				Etch.grain(self,page)
				draw_rect(page.grow(-3),Color("87462170"),false,1.)
				wash(Rect2(x+12,y-6,19,11),Etch.GLEAM,Color("845026"))
				tack(x+21,y-2)
				for j in 4: line(Vector2(x+7,y+17+j*8),Vector2(x+35-(j*5+i)%11,y+17+j*8),Color("825938b6"),1.2)
				oval(x+26,y+58,8,8,Color("7a3327"))
				oval(x+26,y+57,8,8,RUST,1.,Color("934026"))
				shape(Art.star(Vector2(x+26,y+57),5,5,0.55),SUN,0)
			for i in 3:
				var x := -30+i*31
				oval(x,-52,14,6,Color("a55f31"),1.,DARK)
				oval(x,-55,14,6,Etch.BRASS,1.,SUN)
				oval(x,-55,10,4,Color.TRANSPARENT,1.,Color("986333"))
		"list","market_list":
			_ledger(-38,-90)
			Craft.beam(self,Vector2(34,-87),Vector2(105,-87),56)
			for i in 12:
				var x := 45+i%4*17
				var y := -105+floori(i/4.0)*18
				var yes: bool = i < int(flags.get("travelers",0)) if key=="list" else flags.get("market_checked",false)
				oval(x,y,7.3,7.3,Color("362329"),1.,Etch.BRASS)
				if yes:
					oval(x,y,6,6,Color("9b5226"))
					Etch.glint(self,Vector2(x,y),5.3)
				else: oval(x,y+1,5,5,Color("94866e"))
		"dye":
			for i in 3:
				var x := -68+i*70
				var paint: Color = [RUST,JADE,GOLD][i]
				halo(Vector2(x+4,-52),Vector2(46,14),Color("211423df"))
				oval(x,-57,29,9,paint.darkened(.56))
				Dressing.glaze_surface(self,Rect2(x-29,-101,58,44),paint.darkened(.19))
				oval(x,-101,30,11,Color("39222a"),2.,Etch.BRASS)
				oval(x,-99,27,8,paint)
				oval(x-8,-101,10,2.2,paint.lightened(.44))
				arc_line([x-28,-61,x-17,-54,x+17,-54,x+28,-61],Color("efc280ac"),1.6)
				line(Vector2(x-19,-89),Vector2(x-19,-79),Color("fff4c69e"),2.1)
				shape(Art.star(Vector2(x,-75),11,4+i,0.61),SUN,1)
			for i in 2:
				var end := Vector2(-38-i*44,-164+i*8)
				timber(Vector2(-64-i*7,-105),end,8)
				oval(-64-i*7,-106,5,6,RUST)
		"carve","paper":
			var panel := Rect2(-72,-149,114,95)
			halo(Vector2(-13,-51),Vector2(89,16),Color("210e1acf"))
			box(panel.grow(3),Color("5d2f23"),5,1)
			if key=="paper":
				wash(panel,CREAM,Color("e6c486"))
				draw_texture_rect_region(Craft.sheet(Craft.SURFACES),panel,Craft.LIME,Color("ffffff83"))
			else:
				draw_texture_rect_region(Craft.sheet(Craft.SURFACES),panel,Rect2(687,873,222,63),Color(1.46,1.28,1.08))
			Etch.outline(self,panel.grow(-5),5,Color("8e471eaf") if key=="paper" else Color("f8cd8396"))
			if key=="carve" or flags.get("print_step",0)>2:
				_bud(-16,-96,RUST if flags.get("print_step",0)>1 else SUN)
			box(Rect2(51,-73,43,26),Color("552328"),5,2)
			wash(Rect2(54,-70,37,18),Color("f18a58"),Color("8e362a"))
			Etch.grain(self,Rect2(54,-70,37,18))
			timber(Vector2(70,-78),Vector2(97,-144),9)
			if key=="paper": timber(Vector2(82,-136),Vector2(114,-122),20)
		"repair":
			_gear(Vector2(-33,-95),47,0.42,10)
			_gear(Vector2(48,-85),31,0.18,8)


func _rack() -> void:
	if key=="requests":
		for x in [-89,89]: timber(Vector2(x,-98),Vector2(x,0),14,OAK)
		Craft.part(self,Craft.NOTICE,Rect2(-118,-159,236,147))
		return
	wash(Rect2(-109,-151,218,133),Color("302430"),Color("335451"))
	draw_texture_rect_region(Craft.sheet(Craft.SURFACES),Rect2(-109,-151,218,133),Craft.OAK_BOARDS,Color("8e747856"))
	for x in [-108,108]: timber(Vector2(x,-155),Vector2(x,0),14)
	for y in [-148,-15]:
		timber(Vector2(-115,y),Vector2(115,y),13)
		for x in [-108,108]: tack(x,y)
	match key:
		"rope","knot":
			var loops := 5 if key=="rope" else 3
			for i in loops:
				var x := -78+i*39 if loops==5 else -61+i*61
				var y := -60+8*sin(time*2+i)
				line(Vector2(x,-137),Vector2(x,y-18),Color("784b2a"),6)
				line(Vector2(x-1,-137),Vector2(x-1,y-18),Color("d6a970"),3.5)
				for j in range(-133,floori(y)-21,6):
					draw_line(Vector2(x-2,j+2),Vector2(x+2,j-1),Color("82512cba"),1.5,true)
				var r := 13 if loops==5 else 19
				oval(x+2,y+3,r,23,Color.TRANSPARENT,6,Color("170d1880"))
				oval(x,y,r,23,Color.TRANSPARENT,6,Color("925a31"))
				oval(x-1,y-1,r,23,Color.TRANSPARENT,3,Color("e9be79"))
				for j in 3: line(Vector2(x-7,y-24+j*3),Vector2(x+7,y-24+j*3),Etch.BRASS if j%2==0 else OAK,3.)
				tack(x,-137)
				if flags.get("knot") and key=="knot": line(Vector2(x-18,y+14),Vector2(x+18,y-18),CREAM,5)
		"vista":
			for i in 6:
				var x := -83+i*32
				var y := -68+18*cos(i*4)
				draw_texture_rect_region(Craft.sheet(Craft.SURFACES),Rect2(x-15,y,31,-y-21),Craft.LIME,Color("e5c79d"))
				Craft.part(self,Craft.DORMER,Rect2(x-19,y-23,38,25))
				for j in 2:
					var glow: bool = flags.get("spring_bell",false) and time > 0.11*(i+j*6)
					Craft.part(self,Craft.WINDOW,Rect2(x-12+j*12,y+5,11,14))
					if glow: halo(Vector2(x-6+j*12,y+12),Vector2(13,18),Color("ffdf7dea"))
		"post":
			for i in 12:
				var x := -94+i%4*48
				var y := -137+floori(i/4.0)*37
				slab(x,y,44,34,OAK)
				slab(x+5,y+9,34,20,CREAM,WOOD,1)
				draw_polyline([Vector2(x+5,y+9),Vector2(x+22,y+22),Vector2(x+39,y+9)],HONEY,2,true)
				oval(x+22,y+19,4,4,RUST)
		"map","watch":
			var page := Rect2(-91,-132,182,103)
			wash(page,Color("ebd3a0"),Color("c29760"))
			draw_texture_rect_region(Craft.sheet(Craft.SURFACES),page,Craft.LIME,Color("ffffef90"))
			draw_rect(page.grow(-4),Color("72391f98"),false,1.)
			for x in [-31,30]:
				line(Vector2(x,-131),Vector2(x,-30),Color("77422647"),1.6)
				line(Vector2(x+2,-131),Vector2(x+2,-30),Color("fff4c890"),1.)
			for i in 12:
				var x := -77+i*7
				var y := -50-6*sin(i*1.3)
				draw_polyline([Vector2(x,y),Vector2(x+5,y-8),Vector2(x+9,y)],Color("75552d98"),1.,true)
			arc_line([-86,-115,-31,-41,11,-116,86,-44],Color("795939"),8)
			arc_line([-86,-115,-31,-41,11,-116,86,-44],Color("678f88"),6)
			arc_line([-86,-115,-31,-41,11,-116,86,-44],Color("a7cbc0"),1.2)
			shape(Art.star(Vector2(67,-109),11,8,.39),Color("88572c"),.8)
			shape(Art.star(Vector2(67,-109),16,4,.2),SUN,.8)
			for i in 6:
				var p := Vector2(-67+i*26,-78+29*cos(i*3.5))
				halo(p+Vector2(2,2),Vector2(10,8),Color("47202cdd"))
				oval(p.x,p.y,4.2,4.2,RUST,1.3)
				oval(p.x-1,p.y-1,1.4,1.4,SUN)
			if flags.get("map_mark"): _bud(15,-67,GRASS)
		"score":
			for j in 4: line(Vector2(-90,-107+j*16),Vector2(90,-107+j*16),JADE,1)
			for i in 5:
				var x := -71+i*35
				var y := -65-14*(i%3)
				oval(x,y,9,6,SUN)
				line(Vector2(x+8,y),Vector2(x+8,y-30),SUN,3)
		_:
			for i in 3:
				var x := -61+i*61
				var y: float = -120+9*sin(i+time*2) if key=="dry" else -120+3*i
				box(Rect2(x-25,y,50,70),CREAM,3,2)
				tack(x,y+3)
				if key=="dry":
					if flags.get("print_step",0)==4: _bud(x,y+38,RUST)
					else: shape(Art.star(Vector2(x,y+36),17,4+i,0.45),[HONEY,JADE,RUST][i],1)
				else:
					for j in 4: line(Vector2(x-15,y+14+j*7),Vector2(x+15,y+14+j*7),HONEY,2)
					oval(x+10,y+54,8,8,RUST)
