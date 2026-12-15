extends "res://mill_town/rooms_art.gd"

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
	oval(5,-2,121,16,SHADE)
	oval(4,-4,108,12,Color("33172a42"))
	match key:
		"plan":
			box(Rect2(-145,-153,290,148),HONEY,9,4)
			box(Rect2(-139,-147,278,136),CREAM,5,2)
			for i in labels.size():
				_tag(-69+138*(i%2),-114+69*floori(i/2.0),labels[i])
			shape(Art.star(Vector2(0,-80),16,5,0.62),GOLD,2)
		"up","down": _stairs()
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
		timber(Vector2(x,-50),Vector2(x,0),17,OAK)
		tack(x,-9)
	box(Rect2(-112,-64,224,49),OAK,6,2)
	box(Rect2(-116,-69,232,34),HONEY,9,2)
	line(Vector2(-110,-40),Vector2(110,-40),SUN,2)
	box(Rect2(-65,-68,130,50),cloth,4,2)
	draw_dashed_line(Vector2(-61,-24),Vector2(61,-24),SUN,1.5,6)
	for x in [-94,94]: tack(x,-28)


func _stairs() -> void:
	var up := key=="up"
	slab(-104,-117,205,110,DARK)
	for i in 8:
		var x := -98+i*24
		var y := -9-i*14 if up else -107+i*14
		slab(x,y,25,-y+4,OAK)
		box(Rect2(x-3,y-3,31,11),HONEY,3,1)
		line(Vector2(x-2,y),Vector2(x+23,y),SUN,1.7)
		if i%2 == 0: timber(Vector2(x+7,y+5),Vector2(x+7,y-41),10)
	var a := Vector2(-96,-44 if up else -147)
	var b := Vector2(92,-151 if up else -40)
	timber(a,b,14,HONEY)
	for p in [a,b]:
		timber(p,p+Vector2(0,51),16)
		oval(p.x,p.y-3,12,11,GOLD,2)
		oval(p.x-3,p.y-5,4,4,CREAM)


func _wheel() -> void:
	var on: bool = flags.get("mill_on",false)
	box(Rect2(-115,-43,228,43),BLUE,7,3)
	for i in 9:
		var x := -100+i*22
		oval(x,-20+7*sin(i+time*(4 if on else 0)),14,3,JADE)
	timber(Vector2(-112,-150),Vector2(11,-150),15)
	if on:
		for i in 7:
			var x := -18+i*6
			line(Vector2(x,-146),Vector2(x-29,-20),JADE if i%2 else SEA,8)
			oval(x-9,-140+fposmod(time*170+i*34,110),3,8,CREAM)
	_gear(Vector2(-25,-80),75,time*1.5 if on else 0,10)
	box(Rect2(67,-68,31,66),OAK,6,2)
	var p := Vector2(83,-49)
	var h := p+Vector2(28,-18) if on else p+Vector2(-8,-72)
	timber(p,h,9)
	oval(h.x,h.y,11,11,RUST,2)
	oval(h.x-3,h.y-4,4,4,CREAM)


func _gear(at: Vector2,r: float,angle: float,n: int) -> void:
	oval(at.x,at.y,r*0.89,r*0.89,Color("70342733"),11,DARK)
	for j in n:
		var d := Vector2.from_angle(TAU*j/n+angle)
		timber(at,at+d*(r-4),8)
		timber(at+d*r-d.orthogonal()*r*0.17,at+d*r+d.orthogonal()*r*0.17,12)
	draw_arc(at,r*0.89,0,TAU,64,HONEY,7,true)
	oval(at.x,at.y,15,15,GOLD,2)
	tack(at.x,at.y)


func _mill() -> void:
	_table(OAK)
	poly([-52,-168,52,-168,17,-107,-16,-107],HONEY,3)
	oval(0,-168,54,11,OAK,2)
	for i in 28:
		oval(40*sin(i*4.7),-168+6*cos(i*2.2),3,2,SUN)
	timber(Vector2(0,-113),Vector2(0,-85),22)
	for j in 2:
		var y := -62-j*25
		box(Rect2(-76,y-12,152,25),STONE,9,2)
		oval(0,y+7,76,17,STONE,2)
		oval(0,y-12,76,17,Color("dbc2a2"),2)
		for i in 13:
			var t := TAU*i/13+(time*1.55 if flags.get("mill_on") and j==1 else 0.0)
			line(Vector2(36*cos(t),y-12+8*sin(t)),Vector2(70*cos(t),y-12+16*sin(t)),STONE,2)
	if flags.get("flour"):
		oval(64,-24,38,8,CREAM,1)
		for i in 20:
			oval(57+7*sin(i*3.7),-61+fposmod(i*5.1+time*50,39),2,1.5,CREAM)


func _cargo() -> void:
	if key == "cases":
		for i in 4:
			var x := -92+88*(i%2)+i*6
			var y := -46-48*floori(i/2.0)
			box(Rect2(x+29,y-11,28,18),DARK,6)
			box(Rect2(x,y,78,47),[SEA,RUST,HONEY,BLUE][i],6,3)
			for u in [x+13,x+62]:
				slab(u,y,7,46,OAK)
				tack(u+4,y+23)
		oval(87,-79,14,13,SUN,2)
		return
	if key == "hoist":
		var y := -36-41*(0.5+0.5*cos(time*1.5)) if flags.get("hoisted") else -24.0
		for x in [-76,76]: timber(Vector2(x,-154),Vector2(x,0),18,OAK)
		timber(Vector2(-95,-154),Vector2(95,-154),15)
		_gear(Vector2(0,-139),21,time*1.5,6)
		line(Vector2(0,-139),Vector2(0,y),GOLD,5)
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
	timber(Vector2(-102,-158),Vector2(102,-158),15)
	for x in [-89,89]:
		timber(Vector2(x,-158),Vector2(x,0),16,OAK)
		tack(x,-137)
	draw_set_transform(Vector2(0,-155),_swing(),Vector2.ONE*size)
	oval(0,102,13,23,HONEY,3)
	curve([-65,93,-32,71,-61,13,0,12,61,13,32,71,65,93,58,105,-56,105,-65,93],c,3)
	arc_line([-53,82,-18,91,19,91,53,82],DARK,4)
	arc_line([-30,61,-29,29,-16,23,-8,22],CREAM,5)
	shape(Art.star(Vector2(0,55),19,5,0.48),SUN,2)
	line(Vector2(0,110),Vector2(0,156),GOLD,5)
	oval(0,160,11,12,Color.TRANSPARENT,4,HONEY)
	draw_set_transform(Vector2.ZERO)
	if small and flags.get("delivered"):
		line(Vector2(-67,-155),Vector2(-67,-91),RUST,4)
		bell(-67,-78)


func _bread(x: float,y: float) -> void:
	oval(x+2,y+4,26,8,SHADE)
	oval(x,y-2,24,13,HONEY,2)
	oval(x,y-6,22,10,GOLD)
	for i in 3: line(Vector2(x-16+i*10,y-8),Vector2(x-11+i*10,y-2),CREAM,3)


func _camera() -> void:
	_table(RUST)
	timber(Vector2(-32,-103),Vector2(-62,-48),7)
	timber(Vector2(-32,-103),Vector2(-2,-48),7)
	box(Rect2(-62,-157,51,30),OAK,5,2)
	oval(5,-148,8,6,RUST,1.5)
	box(Rect2(-92,-147,119,66),BLUE,8,3)
	slab(-91,-134,116,9,HONEY)
	oval(-34,-111,32,32,GOLD,3)
	oval(-34,-111,25,25,DARK,2)
	oval(-34,-111,20,20,SEA,2)
	oval(-40,-117,7,7,CREAM)
	oval(-27,-106,3,3,JADE)
	box(Rect2(45,-131,60,82),CREAM,4,2)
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
	for i in 4:
		for j in 4:
			box(Rect2(-101+50*j,-117+i*28,51,29),RUST.lerp(OAK,0.25*((i+j)%3)),5,2)
	box(Rect2(-73,-107,146,103),DARK,36,4)
	oval(0,-20,56,11,RUST)
	for i in 6:
		var x := -37+i*15
		var y := -61+15*sin(time*6.4+i*2.4)
		curve([x-14,-17,x-25,-28,x+4,-39,x+5,y,x+15,-30,x+24,-19,x-14,-17],GOLD,0)
		oval(x,-26,5,10,SUN)
	timber(Vector2(-111,-119),Vector2(111,-119),12)
	if key == "soup":
		oval(0,-140,54,25,BLUE,2)
		oval(0,-153,52,12,HONEY,2)
		for i in 5: oval(-37+i*16,-150+4*sin(i+time*3),7,4,GRASS if i%2 else CREAM)
		timber(Vector2(20,-145),Vector2(52,-186),6)
	else:
		for i in 3: _bread(-65+i*55,-137)
		if flags.get("breakfast"): _bread(73,-11)
		else: box(Rect2(47,-33,51,30),CREAM,13,2)


func _bed() -> void:
	for x in [-54,54]:
		timber(Vector2(x-47,-135),Vector2(x-47,-6),10,OAK)
		timber(Vector2(x+47,-135),Vector2(x+47,-6),10,OAK)
		box(Rect2(x-45,-132,90,116),CREAM,8,2)
		box(Rect2(x-33,-126,66,36),Color("fffdeb"),11,2)
		box(Rect2(x-46,-89,92,79),RUST if x<0 else SEA,6,2)
		draw_dashed_line(Vector2(x-38,-81),Vector2(x+38,-81),SUN,2,4)
		for i in 3: shape(Art.star(Vector2(x-26+i*26,-52),8,4,0.4),SUN,0)
		timber(Vector2(x-50,-16),Vector2(x+50,-16),13)


func _basket() -> void:
	draw_arc(Vector2(0,-45),78,PI,TAU,36,OAK,11,true)
	draw_arc(Vector2(0,-45),78,PI,TAU,36,GOLD,5,true)
	oval(0,-54,99,27,OAK,3)
	if flags.get("basket"):
		box(Rect2(-74,-75,148,43),JADE,14,2)
	if flags.get("attic_reply"):
		box(Rect2(-24,-86,63,32),CREAM,9,2)
		shape(Art.star(Vector2(8,-70),9,4,0.4),GOLD,0)
	poly([-95,-54,95,-54,73,0,-73,0],HONEY,3)
	for i in 5:
		var x := 94-i*4
		arc_line([-x,-54+10*i,-32,-42+10*i,32,-42+10*i,x,-54+10*i],SUN,3)
	for i in 11:
		var x := -80+i*16
		line(Vector2(x,-51),Vector2(x*0.8,-5),OAK,3)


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
			oval(-8,-63,38,21,JADE,2)
			oval(-8,-75,38,13,CREAM,2)
			oval(-8,-75,25,8,SUN)
			timber(Vector2(2,-78),Vector2(26,-137),8)
			for i in 2:
				var x := 58+i*34
				var y := -70+i*10
				box(Rect2(x-17,y-48,34,53),CREAM,6,2)
				box(Rect2(x-19,y-54,38,13),RUST if i==0 else JADE,3,2)
				caption("盐" if i==0 else "糖",x,y-13,17,DARK)
			if flags.get("jar"):
				box(Rect2(-30,-163,41,61),Color("fff5bacc"),9,2)
				box(Rect2(-31,-169,43,11),HONEY,4,2)
				arc_line([-21,-149,-25,-139,-22,-125,-21,-119],Color.WHITE,4)
				shape(Art.star(Vector2(-5,-127),12,5,0.55),GOLD,1)
		"taste":
			for i in 3: _bread(-83+i*42,-59+8*(i%2))
			box(Rect2(10,-141,105,80),BLUE,7,4)
			var text: String = flags.get("bread_name","")
			if text.is_empty(): text = "今日试吃" if flags.get("apron",true) else "请勿叫醒"
			caption(text.left(6),62,-104 if text.length()>6 else -94,14)
			if text.length()>6: caption(text.substr(6),62,-82,14)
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


func _ledger(x: float,y: float) -> void:
	box(Rect2(x-65,y-34,130,73),OAK,6,2)
	for i in [-1,1]:
		box(Rect2(x+i*30-30,y-36,60,70),CREAM,4,1)
		for j in 5:
			draw_line(Vector2(x+i*30-21,y-22+j*10),Vector2(x+i*30+18,y-22+j*10),Color("ca956b"),1.5)
	oval(x+35,y+18,9,9,RUST)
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
				box(Rect2(x,y,43,75),CREAM,3,1.7)
				box(Rect2(x+12,y-6,19,12),RUST,3,1.5)
				for j in 4: line(Vector2(x+7,y+17+j*9),Vector2(x+35,y+17+j*9),HONEY,1.6)
				oval(x+26,y+57,8,8,RUST,1)
				shape(Art.star(Vector2(x+26,y+57),5,5,0.55),SUN,0)
			for i in 3: oval(-30+i*31,-54,15,6,GOLD,1.7)
		"list","market_list":
			_ledger(-38,-90)
			for i in 12:
				var x := 45+i%4*17
				var y := -105+floori(i/4.0)*18
				var yes: bool = i < int(flags.get("travelers",0)) if key=="list" else flags.get("market_checked",false)
				oval(x,y,7,7,GOLD if yes else CREAM,1.5)
		"dye":
			for i in 3:
				var x := -68+i*70
				var paint: Color = [RUST,JADE,GOLD][i]
				box(Rect2(x-30,-102,60,50),paint.darkened(0.21),10,2)
				oval(x,-102,30,10,paint,2)
				oval(x-8,-104,11,3,paint.lightened(0.40))
				shape(Art.star(Vector2(x,-77),11,4+i,0.61),SUN,1)
			for i in 2:
				var end := Vector2(-38-i*44,-164+i*8)
				timber(Vector2(-64-i*7,-105),end,8)
				oval(-64-i*7,-106,5,6,RUST)
		"carve","paper":
			box(Rect2(-74,-151,118,99),CREAM if key=="paper" else OAK,7,3)
			for i in 9:
				var y := -141+i*10
				arc_line([-68,y,-21,y-7,22,y+5,40,y],Color("b9846555"),2)
			if key=="carve" or flags.get("print_step",0)>2:
				_bud(-16,-96,RUST if flags.get("print_step",0)>1 else SUN)
			box(Rect2(51,-73,43,26),RUST,5,2)
			timber(Vector2(70,-78),Vector2(97,-144),9)
			if key=="paper": timber(Vector2(82,-136),Vector2(114,-122),20)
		"repair":
			_gear(Vector2(-33,-95),47,0.42,10)
			_gear(Vector2(48,-85),31,0.18,8)


func _rack() -> void:
	box(Rect2(-115,-154,230,143),BLUE,9,3)
	for x in [-108,108]: timber(Vector2(x,-155),Vector2(x,0),14)
	for y in [-148,-15]: timber(Vector2(-115,y),Vector2(115,y),13)
	match key:
		"rope","knot":
			var loops := 5 if key=="rope" else 3
			for i in loops:
				var x := -78+i*39 if loops==5 else -61+i*61
				var y := -60+8*sin(time*2+i)
				line(Vector2(x,-137),Vector2(x,y-18),GOLD,5)
				oval(x,y,14 if loops==5 else 19,23,Color.TRANSPARENT,5,GOLD)
				line(Vector2(x-10,y-20),Vector2(x+10,y-20),SUN,6)
				if flags.get("knot") and key=="knot": line(Vector2(x-18,y+14),Vector2(x+18,y-18),CREAM,5)
		"vista":
			for i in 6:
				var x := -83+i*32
				var y := -68+18*cos(i*4)
				slab(x-14,y,29,-y-21,HONEY)
				poly([x-18,y,x,y-18,x+18,y],RUST,1.7)
				for j in 2:
					var glow: bool = flags.get("spring_bell",false) and time > 0.11*(i+j*6)
					slab(x-10+j*12,y+6,8,13,SUN if glow else DARK,WOOD,1)
		"post":
			for i in 12:
				var x := -94+i%4*48
				var y := -137+floori(i/4.0)*37
				slab(x,y,44,34,OAK)
				slab(x+5,y+9,34,20,CREAM,WOOD,1)
				draw_polyline([Vector2(x+5,y+9),Vector2(x+22,y+22),Vector2(x+39,y+9)],HONEY,2,true)
				oval(x+22,y+19,4,4,RUST)
		"map","watch":
			slab(-91,-132,182,103,CREAM)
			arc_line([-78,-110,-31,-41,11,-116,87,-44],JADE,12)
			for i in 6:
				var p := Vector2(-67+i*26,-78+29*cos(i*3.5))
				oval(p.x,p.y,6,6,RUST,2)
				tack(p.x,p.y)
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
