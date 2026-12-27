extends RefCounted
## 同一张明信片可在信袋里翻看，也可裁成六片和十二片。景物跨过拼缝，角落留下不同的轮廓。
const SKY:=["4a517c","eb9a93","83c8df","75b6b5","f4b27d","a8cfd8"]
const HILL:=["646b99","bc787e","70aaba","58918b","d88458","87a7bc"]
const INK:=Color("583c38")
const PAPER:=Color("fffae9")
const LIGHT:=Color("ffda80")
const MINT:=Color("95ceb3")
const RED:=Color("da5950")

static func _sky(c,route:int)->void:
	var sun_x:float=[95,365,310,215,104,346][route]
	c.draw_rect(Rect2(0,0,480,300),Color(SKY[route]))
	c._dot(sun_x,64,48,Color("fff3b62c"))
	c._dot(sun_x,64,33,LIGHT if route!=0 else PAPER)
	if route==0:c._dot(sun_x+12,53,29,Color(SKY[route]))
	for i in 22:
		var x:=float((i*83+route*19)%473)
		var y:=float((i*37+route*17)%146)
		if i%4==0:c._spark(x,y,4.+i%3,PAPER)
		else:c._dot(x,y,1.6+(i%5)*.23,PAPER)
	for i in 4:
		var y:=157.+24.*sin(i*1.57+route*1.9)
		c._oval(i*153,207,129,y*.68,Color(HILL[route]),false)
	c._oval(312,289,395,142,Color("d5e6ea"),false)
	c._oval(26,310,338,155,PAPER,false)

static func _slope(c)->void:
	c._oval(358,249,224,95,Color("879abc"),false)
	for i in range(4):c._stamp(117+i*74,83+(i%2)*13,89,"小屋")
	c._oval(138,279,257,81,Color("f1e7dd"),false)
	c._stamp(0,76,158,"灯树")
	c._stamp(264,54,169,"小屋")
	c._stamp(160,155,119,"雪人")
	c._stamp(33,202,95,"茶杯")
	c._stamp(362,184,114,"灯树")
	for x in [136,311,354]:
		c._dot(x,262,18,Color("ffaf5a55"))
		c._dot(x,262,7,LIGHT,true)

static func _tower(c)->void:
	c._round(187,74,91,136,5,Color("fbdaac"),INK,4)
	c._shape([172,76,232,12,295,76],RED,4.)
	c._stroke([175,76,292,76],PAPER,7.)
	c._dot(232,110,27,PAPER,true)
	for i in 12:
		var p:=Vector2(232,110)+Vector2.UP.rotated(i*PI/6.)*21.
		c._dot(p.x,p.y,2.,INK)
	c._stroke([220,101,232,110,244,97],INK,4.)
	c._round(209,153,47,58,16,RED,INK,3)
	c._stamp(39,98,135,"小屋")
	c._stamp(304,99,137,"小屋")
	c._oval(256,278,297,76,Color("e8a89c"),false)
	c._stamp(176,158,127,"点心")
	c._stamp(3,171,115,"礼盒")
	c._stamp(350,190,96,"茶杯")

static func _coast(c)->void:
	c.draw_rect(Rect2(0,142,480,158),Color("4089a6"))
	for i in 22:
		var x:=float((i*78+3)%467)
		var y:=float(164+(i*53+6)%137)
		c._stroke([x,y,x+16.+i%18,y],Color("a1dfdc") if i%3 else PAPER,3.)
	for x in [52,192,327,453]:
		c._stroke([x,116,x-9,194],Color("69554c"),10.)
		c._oval(x-9,196,17,4,Color("83bfc8"),false)
	c._stroke([-5,140,488,109],INK,14.)
	c._stroke([-5,132,488,101],PAPER,6.)
	c._stamp(136,17,121,"电车")
	c._stamp(355,20,90,"灯树")
	c._stamp(115,188,93,"游鱼")
	c._stamp(304,143,133,"游鱼")
	c._stamp(-3,87,104,"小屋")

static func _trail(c)->void:
	c._oval(404,281,273,111,MINT,false)
	c._shape([246,139,267,146,223,186,318,226,339,302,129,302,149,261,212,217,170,183],PAPER,1.,PAPER)
	for i in 7:
		c._stamp(6+i*68,36+(i%3)*20,98,"灯树")
	c._stamp(0,96,165,"灯树")
	c._stamp(308,106,177,"灯树")
	c._stamp(131,165,68,"礼盒")
	c._stamp(234,197,103,"便当")
	c._stamp(79,195,104,"萝卜")
	for i in 4:c._oval(213-i*11,246+i*14,5,3,Color("b9d2dd"),false)

static func _orchard(c)->void:
	for x in [46,171,298,430]:
		c._stroke([x,129,x,205],INK,10.)
		for i in 4:
			c._dot(x+(i-2)*20,137-30*sin(i*.94),37,Color("639477"),true)
		for i in 7:
			var a:=Vector2.UP.rotated(i*2.4)
			c._dot(x-8+a.x*44,128+a.y*24,10,Color("ff9d37"),true)
			c._dot(x-11+a.x*44,124+a.y*24,3.4,LIGHT)
	c._oval(183,284,294,92,Color("ebb77c"),false)
	c._stamp(183,124,178,"茶杯")
	c._stamp(59,156,106,"小屋")
	c._stamp(352,177,104,"花束")
	c._stamp(-9,201,97,"便当")

static func _mill(c)->void:
	c._stamp(306,87,139,"小屋")
	c._shape([189,85,232,85,262,222,164,222],Color("f5deb1"),4.)
	c._shape([169,86,210,39,255,86],RED,3.)
	c._round(199,173,29,48,12,Color("a76550"),INK,3)
	c._round(204,133,16,22,4,LIGHT,INK,2)
	for i in 4:
		var dir:=Vector2.UP.rotated(.7+i*PI/2.)
		var origin:=Vector2(210,91)
		var fin:=origin+dir*103.
		var edge:=dir.orthogonal()*22.
		var start:=origin+dir*33.
		c._shape([start.x,start.y,fin.x,fin.y,fin.x+edge.x,fin.y+edge.y,start.x+edge.x,start.y+edge.y],PAPER,3.)
		c._stroke([origin.x,origin.y,fin.x,fin.y],INK,4.)
	c._dot(210,91,10,LIGHT,true)
	c._oval(275,307,265,99,MINT,false)
	c._stamp(-2,125,145,"灯树")
	c._stamp(293,160,140,"便当")
	c._stamp(115,212,89,"花束")
	c._stamp(224,197,77,"茶杯")

static func illustrate(c,route:int)->void:
	_sky(c,route)
	match route:
		0:_slope(c)
		1:_tower(c)
		2:_coast(c)
		3:_trail(c)
		4:_orchard(c)
		5:_mill(c)
	var seal:=Color("8f4939e6")
	for r in [18.,22.]:c.draw_arc(Vector2(446,34),r,0.,TAU,30,seal,1.7,true)
	c._spark(446,34,12,seal)
	for i in 3:c._stroke([390,28+i*6,403,26+i*6,416,29+i*6,431,27+i*6],seal,1.7)
