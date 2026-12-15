extends "res://old_boat/ink.gd"

## 以旧船方窗为中心展开的剖面。人物、桌子和可以取走的灯由场景摆放。
const HOOK := Vector2(790,148)
const OAK := Color("995235")
const PINE := Color("d99151")
const SUN := Color("ffda8b")
const JADE := Color("448e80")
const BRICK := Color("d76647")
const HEM := Color("93603e")
const SAIL := Color("f9e2ab")
const THREAD := Color("fff2ca")
const SHADE := Color("4a253d52")
const RIM := [72,568, 74,232,389,237,771,244, 1237,241,1522,232,1540,550,
	1576,857,1438,984,1143,1007, 844,1036,458,1016,268,968, 101,925,58,837,72,568]
var part: String
var rng := RandomNumberGenerator.new()
var night := false:
	set(value):
		if value != night:
			night = value
			queue_redraw()


func _init(layer := "base") -> void:
	part = layer


func _draw() -> void:
	rng.seed = 5015
	if part == "front":
		_front()
		return
	_hull()
	_sail()
	_window()
	_exit_flap()
	_rug()
	_drawings()
	_basin()
	_storage()
	_bunk()
	_keepsakes()
	_wash(Rect2(0,0,1600,128),Color("47253d46"),Color("47253d00"))
	_wash(Rect2(0,718,1600,322),Color("48202c00"),Color("48202c40"))


func _wash(rect: Rect2, top: Color, bottom: Color) -> void:
	var a := rect.position
	var b := rect.end
	draw_polygon([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)],[top,top,bottom,bottom])


func _sky(day: String, dark: String) -> Color:
	return Color(dark if night else day)


func _peg(x: float,y: float) -> void:
	oval(x,y,4,3.1,WOOD)
	oval(x-0.7,y-0.7,2,1.3,Color("e6b578"))


func _hull() -> void:
	_wash(Rect2(0,0,1600,1040),_sky("375464","222641"),_sky("213949","17213b"))
	for i in 180:
		var p := Vector2(rng.randf_range(0,1600),rng.randf_range(0,1040))
		line(p,p+Vector2(rng.randf_range(12,72),-1),Color("aae5cd40"),rng.randf_range(1,3))
	for i in 4:
		arc_line(RIM,[Color("1a223057"),INK,OAK,Color("6e3731")][i],[164,116,106,82][i])
	curve(RIM,WOOD,4)
	var deck := Art._curve([147,625, 151,368,265,334,661,330, 1164,322,1413,280,1456,571,
		1494,818,1443,954,1162,981, 871,1008,474,1002,289,952, 166,912,139,826,147,625])
	deck.resize(deck.size()-1)
	shape(deck,Color("774030"),4)
	var y := 298.0
	for row in 12:
		var height := 42.0+row*3.8
		var x := -row%3*158.0
		while x < 1500:
			var w := rng.randf_range(375,582)
			var plank := PackedVector2Array([Vector2(x,y),Vector2(x+w-2,y),
				Vector2(x+w-2,y+height-2.8),Vector2(x,y+height-2.8)])
			for strip in Geometry2D.intersect_polygons(deck,plank):
				var c := Color("c17a45").lerp(Color("ecb36c"),rng.randf_range(0.15,0.8))
				shape(strip,c,0)
				for k in 12:
					var u := rng.randf_range(x+7,x+w-112)
					var v := rng.randf_range(y+7,y+height-7)
					if Geometry2D.is_point_in_polygon(Vector2(u,v),strip) and Geometry2D.is_point_in_polygon(Vector2(u+106,v),strip):
						arc_line([u,v,u+26,v-6,u+57,v+4,u+104,v],Color("82382d43") if k%3 else Color("ffd88188"),rng.randf_range(1,2.1))
				for u in [x+13,x+w-14]:
					for v in [y+11,y+height-13]:
						if Geometry2D.is_point_in_polygon(Vector2(u,v),strip):
							_peg(u,v)
				for i in strip.size():
					var a: Vector2 = strip[i]
					var b: Vector2 = strip[(i+1)%strip.size()]
					if absf(a.y-y)<0.1 and absf(b.y-y)<0.1:
						line(a+Vector2(0,3),b+Vector2(0,3),Color("fac382"),2.7)
			x += w
		y += height
	for p in [Vector2(333,743),Vector2(500,469),Vector2(1120,838),Vector2(1335,555),Vector2(679,932)]:
		oval(p.x,p.y,19,5,Color("813c3299"))
		oval(p.x+2,p.y,13,3,PINE)
		arc_line([p.x-50,p.y,p.x-15,p.y-15,p.x+25,p.y-12,p.x+47,p.y-5],Color("8e462e99"),2)
	for sign_x in [1,-1]:
		draw_set_transform(Vector2(0 if sign_x>0 else 1600,0),0,Vector2(sign_x,1))
		_side_ribs()
	draw_set_transform(Vector2.ZERO)
	curve([155,468,270,255,1295,227,1417,445,1203,361,520,392,155,468],SHADE,0)


func _side_ribs() -> void:
	for i in 3:
		var x := 29+i*42
		var path := [x+210,309, x+30,364,x-48,494,x+19,829]
		arc_line(path,WOOD,46)
		arc_line(path,[PINE,Color("b7663c"),OAK][i],38)
		arc_line(path,Color("85433480"),3)
		arc_line([x+38,441,x+6,507,x-3,579,x,624],Color("fbc57969"),2.3)
	for j in 3:
		var y := 425+j*176
		var x := 22 if j != 0 else 65
		var arch := [x,y-59,x+59,y-71,x+99,y+19,173,y+48]
		arc_line(arch,WOOD,39)
		arc_line(arch,Color("ca7943"),31)
		arc_line(arch,PINE,19)
		_peg(x+18,y-55)
		_peg(164,y+44)


func _sail() -> void:
	# 帆布沿两根树枝撑开，底边没有拉直，向舱底垂出松弛的褶子。
	var cloth := [38,435,79,282,97,77,276,-39, 586,-87,1064,-57,1343,-26,
		1518,91,1523,258,1573,443, 1414,395,1336,325,1190,354,
		994,375,898,326,766,341, 590,369,444,313,323,359, 202,395,149,363,38,435]
	arc_line(cloth,Color("4f253960"),48)
	curve(cloth,SAIL,5,WOOD)
	curve([50,422,104,271,132,97,278,-27, 266,145,357,256,458,340,
		298,354,182,361,50,422],Color("dfb276"),0)
	curve([1117,-11,1260,67,1238,224,1203,353,
		1373,323,1419,393,1567,436,1479,109,1526,-17,1117,-11],Color("e3b679"),0)
	curve([470,5,588,27,701,49,856,19,731,54,626,62,470,5],Color("f1c983"),0)
	curve([384,96,523,135,548,235,615,290,547,266,471,132,384,96],Color("e5b672"),0)
	curve([1394,116,1364,170,1381,277,1256,325,1309,261,1307,176,1394,116],Color("c28c59"),0)
	curve([123,357,230,283,270,222,273,137,281,291,206,320,123,357],Color("f7d394"),0)
	for path in [[93,381,286,364,258,340,408,340],[489,340,701,366,718,311,901,338],
			[985,340,1117,353,1211,329,1295,340],[1281,339,1367,331,1479,404,1560,425]]:
		arc_line(path,HEM,2.5)
	for path in [[352,0,353,102,518,226,534,336],[1009,-8,1012,158,963,212,985,349],
			[1306,0,1322,108,1406,211,1454,389]]:
		arc_line(path,Color("c4915c"),4.5)
		_stitches(path,THREAD,2.5)
	for path in [[264,69,346,164,512,68,654,107],[244,249,300,299,335,320,469,310],
			[947,121,1089,73,1206,141,1249,72],[1353,82,1414,192,1412,217,1480,265]]:
		arc_line(path,Color("fff4c477"),7)
	_patch(Vector2(443,229),-0.16,JADE,1.16)
	_patch(Vector2(1386,162),0.18,BRICK,0.95)
	_patch(Vector2(559,53),0.09,BRICK,0.66)
	for path in [[212,390,249,296,237,69,294,-6],[1380,379,1334,277,1361,168,1303,-9],
			[283,36,620,120,1045,42,1329,49],[516,77,534,45,552,49,572,-9],
			[1351,210,1319,200,1297,179,1283,154]]:
		arc_line(path,WOOD,23)
		arc_line(path,Color("a6603e"),16)
		arc_line(path,Color("df9556"),6)
	for p in [Vector2(281,37),Vector2(1330,52),Vector2(240,296),Vector2(1365,327)]:
		_lash(p,-0.13)
	curve([1285,159,1260,159,1247,145,1242,128,1264,127,1290,137,1285,159],Color("a3b457"),2.3,WOOD)
	arc_line([1284,159,1274,149,1267,146,1256,140],Color("6d7d44"),2.5)
	_garland(284,659,52,74,5)
	_garland(923,1330,68,55,6)


func _stitches(path: Array, color: Color, width: float) -> void:
	var points := Art._curve(path)
	for i in points.size()-1:
		line(points[i],points[i].lerp(points[i+1],0.45),color,width)


func _patch(p: Vector2, angle: float, c: Color, s: float) -> void:
	draw_set_transform(p,angle,Vector2.ONE*s)
	poly([-47,-27,37,-31,45,28,-40,31],c,2.6,WOOD)
	for i in 7:
		line(Vector2(-43+i*12,-32),Vector2(-39+i*12,-23),THREAD,2.5)
		line(Vector2(-37+i*12,25),Vector2(-35+i*12,35),THREAD,2.5)
	for i in 4:
		line(Vector2(-49+i*2,-17+i*12),Vector2(-40+i*2,-14+i*12),THREAD,2.3)
		line(Vector2(34+i*2,-17+i*12),Vector2(44+i*2,-14+i*12),THREAD,2.3)
	shape(Art.star(Vector2.ZERO,20,5,0.54),THREAD,0)
	draw_set_transform(Vector2.ZERO)


func _lash(p: Vector2,angle: float) -> void:
	draw_set_transform(p,angle)
	for i in 4:
		var y := i*7-10
		line(Vector2(-15,y-4),Vector2(15,y+4),WOOD,11)
		line(Vector2(-15,y-4),Vector2(15,y+4),PINE,7)
		line(Vector2(-12,y-5),Vector2(1,y-1),SUN,3)
	draw_set_transform(Vector2.ZERO)


func _garland(x: float,end: float,a: float,b: float,count: int) -> void:
	var mid := Vector2((end+x)/2,146)
	arc_line([x,a,mid.x,mid.y,mid.x,mid.y,end,b],WOOD,4.5)
	for i in count:
		var p := Vector2(x,a).bezier_interpolate(mid,mid,Vector2(end,b),(i+1.0)/(count+1))
		var q := p+Vector2(0,10+7*(i%2))
		line(p,q,HEM,2.6)
		oval(p.x,p.y,4,4,SUN,1.8)
		var c: Color = [JADE,SUN,BRICK][i%3]
		shape(Art.star(q+Vector2(0,14),14+i%2*3,5,0.54),c,2.4,WOOD)
		oval(q.x-2,q.y+10,2.4,2,THREAD)


func _window() -> void:
	poly([630,100,955,106,955,311,626,312],Color("edc27a"),4,HEM)
	poly([654,116,927,121,929,294,651,293],WOOD,4)
	_wash(Rect2(660,126,261,164),_sky("f29871","1d3056"),_sky("fff3b1","867099"))
	if night:
		for i in 15:
			var p := Vector2(715+fmod(i*63.1,139),139+fmod(i*37.9,47))
			shape(Art.star(p,4 if i%4==0 else 1.7,4,0.3),THREAD,0)
		curve([830,148,813,154,817,181,836,181,843,181,848,178,851,172,
			837,180,821,163,830,148],THREAD,0)
	else:
		oval(843,184,24,24,Color("fff1a0"))
		for i in 5:
			var x := 679+i*44
			var y := 151+sin(i*1.4)*14
			oval(x+12,y,26,3,Color("fff5bb97"))
	curve([659,206,734,169,768,222,847,196,883,185,893,174,923,182,922,195,921,218,921,226,
		869,234,773,232,659,229],_sky("91828c","2c3859"),0)
	_wash(Rect2(659,213,263,78),_sky("80c9bf","43557e"),_sky("366978","1a324e"))
	for i in 8:
		var x := 841+10*sin(i*2)
		line(Vector2(x-8-i,217+i*7),Vector2(x+19-i,217+i*7),_sky("ffe8a8","a3bad1"),2.7)
	for i in 19:
		var x := 668+i*13.6
		var y := 211-5*cos(i*0.52)
		oval(x,y,10,4+absf(cos(i))*8,_sky("627a68","1d3447"))
		oval(x,y+3,12,4,_sky("8f9b58","2b5154"))
	for i in 8:
		var x := 664+i*6
		line(Vector2(x,287),Vector2(x-4,265+sin(i*4)*13),Color("35554f"),4)
		oval(x-4,265+sin(i*4)*13,2.6,5,Color("905540"))
	for x in [641,942]:
		for j in 13:
			line(Vector2(x,118+j*14),Vector2(x+2,125+j*14),HEM,2.4)
	for j in 17:
		line(Vector2(649+j*17,111),Vector2(657+j*17,112),HEM,2.5)
	for side in [-1,1]:
		draw_set_transform(Vector2(790,125),0,Vector2(side,1))
		curve([62,0, 67,40,107,56,109,91, 108,121,80,121,90,156,
			103,145,118,155,132,159, 134,111,133,32,134,0],BRICK,3,WOOD)
		arc_line([98,4,94,38,118,50,118,85],Color("ffad73"),6)
		arc_line([123,102,116,117,111,129,114,144],Color("ffa465"),5)
		line(Vector2(105,92),Vector2(135,88),WOOD,13)
		line(Vector2(105,92),Vector2(135,88),SUN,7)
		shape(Art.star(Vector2(114,24),11,5,0.5),THREAD,0)
	draw_set_transform(Vector2.ZERO)
	box(Rect2(615,288,350,20),PINE,7,3.5)
	line(Vector2(622,292),Vector2(950,292),SUN,3.5)
	_peg(638,300)
	_peg(944,300)
	for width in [9,4]:
		arc_line([790,112,790,132,778,149,790,148,798,148,801,143,799,137],WOOD if width==9 else SUN,width)
	oval(790,113,6,6,HEM,2)


func _exit_flap() -> void:
	# 左侧布门掀开，透出浅滩。木板一路接进舱里。
	_wash(Rect2(0,338,239,319),_sky("f9b178","36486e"),_sky("fff1be","504b76"))
	curve([0,390,101,382,107,426,242,413,241,421,244,480,239,509,169,490,83,483,0,470],_sky("648b70","24434e"),0)
	_wash(Rect2(0,425,241,219),_sky("78c9b3","374a69"),_sky("347783","222e45"))
	for i in 17:
		var p := Vector2(rng.randf_range(0,135),rng.randf_range(429,561))
		line(p,p+Vector2(rng.randf_range(12,53),-2),_sky("ffeeb7","94abc1"),2.8)
	for i in 13:
		var x := 9+i*7
		var y := 493+cos(i*3.1)*25
		line(Vector2(x+10,562),Vector2(x,y),Color("496c48"),5)
		line(Vector2(x+2,y+13),Vector2(x,y),Color("914634"),9)
		line(Vector2(x,y+12),Vector2(x,y+1),PINE,4)
	poly([-10,522,248,549,286,647,-8,670],PINE,5)
	for i in 5:
		var x := i*51
		line(Vector2(x,524+x*0.1),Vector2(x+26,667-x*0.08),WOOD,3)
		line(Vector2(x+5,527+x*0.1),Vector2(x+31,657-x*0.08),SUN,3)
		_peg(x+26,549+x*0.08)
	if not night:
		poly([0,548,237,548,532,721,63,660],Color("ffd77932"),0)
	else:
		poly([0,523,249,550,286,647,0,668],Color("192e576d"),0)
	curve([-24,23,99,86,228,209,264,333,285,413,239,456,302,562,
		277,582,240,570,215,582,215,501,171,440,211,375,
		161,364,95,378,35,352,38,434,92,484,62,531,43,553,18,550,-21,538],
		JADE,4,WOOD)
	curve([25,345,104,336,171,363,231,309,164,298,119,251,69,238,120,302,70,324,25,345],
		Color("28655f"),0)
	curve([224,395,202,474,254,505,247,564,296,561,220,481,224,395],Color("28655f"),0)
	arc_line([6,190,18,232,105,294,162,298],Color("5caa8f"),6)
	arc_line([108,151,141,273,239,284,224,371],Color("8dceaa"),9)
	_stitches([6,341,78,316,186,389,214,345],THREAD,3.2)
	_stitches([225,376,198,448,255,530,237,565],THREAD,3)
	arc_line([25,363,37,437,72,460,54,500],Color("8dceaa"),6)
	for i in 3:
		arc_line([204,382+i*9,214,393+i*9,238,400+i*9,271,380+i*9],WOOD,12)
		arc_line([204,382+i*9,214,393+i*9,238,400+i*9,271,380+i*9],SUN,6)
	arc_line([245,400,281,423,245,442,278,462],HEM,5)
	oval(278,464,9,11,BRICK,2)
	_patch(Vector2(79,189),0.32,BRICK,0.77)
	curve([-10,642,52,672,127,678,175,727,121,770,54,817,-5,864],Color("5caa8f"),4,WOOD)
	_stitches([4,669,54,678,95,689,157,727],THREAD,3)


func _rug() -> void:
	draw_set_transform(Vector2(814,652),-0.028)
	oval(6,15,494,198,SHADE)
	for i in 116:
		var a := TAU*i/116
		var p := Vector2.from_angle(a)
		var u := p*Vector2(480,190)
		var v := u+p*Vector2(rng.randf_range(16,40),rng.randf_range(9,25))+Vector2(rng.randf_range(-8,8),2)
		line(u,v,WOOD,8)
		line(u,v,SUN if i%3 else BRICK,5.5)
	for pair in [[0,WOOD],[5,Color("326968")],[18,THREAD],[24,BRICK],[55,Color("eeb976")],
			[64,Color("3e7770")],[76,JADE],[84,Color("69a18b")]]:
		var r: int = pair[0]
		oval(0,0,486-r,195-r*0.66,pair[1])
	for i in 72:
		var a := TAU*i/72
		var p := Vector2.from_angle(a)*Vector2(447,169)
		var w := Vector2(cos(a)*13,sin(a)*7)
		var h := Vector2(-sin(a)*14,cos(a)*6)
		shape([p+w,p+h,p-w,p-h],SAIL if i%3 else SUN,0)
	for i in 46:
		var y := 6*i-135
		var x := 397*sqrt(1.0-pow(y/140.0,2))
		line(Vector2(-x,y),Vector2(x,y),Color("24585836") if i%2 else Color("fff5b91a"),1.8)
	for i in 180:
		var p := Vector2.from_angle(rng.randf()*TAU)*sqrt(rng.randf())*Vector2(424,149)
		line(p,p+Vector2(rng.randf_range(4,24),1), Color("ffe2ab39") if i%2 else Color("26596932"),2)
	draw_set_transform(Vector2.ZERO)
	_patch(Vector2(507,746),0.18,Color("388579"),0.73)
	# 傍晚从小方窗投下的余光。
	if not night:
		draw_polygon([Vector2(640,310),Vector2(939,310),Vector2(1186,665),Vector2(756,652)],
			[Color("ffde885c"),Color("ffef9c38"),Color("ffec9a00"),Color("ffde8b00")])


func _front() -> void:
	var near := [18,754, 37,943,244,985,501,999, 824,1019,1191,1001,1393,932,
		1496,898,1552,796,1562,697]
	for band in [[79,INK],[70,OAK],[46,WOOD],[40,PINE],[15,Color("f4b665")]]:
		arc_line(near,band[1],band[0])
	arc_line([100,874,228,961,364,962,572,975,771,986,1072,981,1227,949],SUN,4)
	for p in [Vector2(139,907),Vector2(370,987),Vector2(698,1004),Vector2(1051,988),Vector2(1459,892)]:
		_peg(p.x,p.y)
	for p in [Vector2(115,893),Vector2(573,1002),Vector2(1478,871)]:
		_lash(p,PI/2)


func _drawings() -> void:
	# 孩子画的冰市，歪歪的纸角用两片旧胶布固定。
	draw_set_transform(Vector2(1130,240),-0.092)
	var paper := [-116,-77,112,-81,119,58,96,81,-111,77]
	poly([-105,-67,123,-73,131,67,98,95,-104,87],SHADE,0)
	poly(paper,Color("ffefca"),3,HEM)
	poly([96,81,96,56,119,58],Color("efc488"),2,HEM)
	poly([-103,5,-68,-37,-43,-18,-15,-49,21,-8,53,-27,99,8],Color("91bdc1"),2.5,Color("497583"))
	poly([-37,-23,-15,-47,11,-17,-8,-23,-16,-16,-24,-27],THREAD,0)
	oval(-3,31,99,29,Color("91d3d1"))
	for i in 6:
		var p := Vector2(-81+i*24,41+i%3*5)
		line(p,p+Vector2(24,-3),Color("e7faf1"),2.4)
	for i in 2:
		var x := -56+i*72
		var y := -12-i*8
		for u in [x-25,x+25]:
			line(Vector2(u,y),Vector2(u+2,y+51),WOOD,3.5)
		line(Vector2(x-29,y+36),Vector2(x+27,y+36),WOOD,5)
		for j in 3:
			oval(x-16+j*15,y+29,7,4,SUN,2,OAK)
		for j in 5:
			var u := x-32+j*13
			box(Rect2(u,y,13,17),BRICK if j%2==0 else THREAD,4,2)
		line(Vector2(x-30,y-3),Vector2(x+30,y-3),OAK,3)
	shape(Art.star(Vector2(70,-44),19,5,0.5),Color("ffc447"),2.5,OAK)
	for i in 6:
		var p := Vector2(-79+i*24,-55+sin(i*2)*7)
		line(p-Vector2(4,0),p+Vector2(4,0),Color("67a5aa"),2.5)
		line(p-Vector2(0,4),p+Vector2(0,4),Color("67a5aa"),2.5)
	for x in [-88,88]:
		poly([x-21,-84,x+22,-91,x+24,-65,x-20,-58],Color("d89851bf"),1.5,HEM)
		line(Vector2(x-17,-77),Vector2(x+13,-82),Color("ffe09c"),2)
	draw_set_transform(Vector2.ZERO)


func _basin() -> void:
	draw_set_transform(Vector2(395,390))
	oval(9,8,98,21,SHADE)
	curve([-86,-51,-72,26,71,26,86,-51],Color("568680"),4,WOOD)
	curve([-62,-29,-30,-21,49,-17,79,-44,60,3,12,18,-51,-2],Color("406564"),0)
	arc_line([-77,-34,-56,-12,34,-3,76,-33],Color("a3b9a0"),3)
	arc_line([-57,-24,-54,-18,-50,-12,-43,-10],Color("f8de94"),4)
	for x in [-84,84]:
		var d := signf(x)
		arc_line([x,-30,x+d*26,-29,x+d*24,-52,x,-49],WOOD,9)
		arc_line([x,-30,x+d*26,-29,x+d*24,-52,x,-49],SUN,4.2)
	oval(0,-51,86,24,Color("b5c9ac"),4,WOOD)
	oval(0,-51,76,18,Color("2d555a"),2,WOOD)
	oval(0,-48,72,14,Color("75bfbb"))
	arc_line([-68,-50,-60,-35,43,-33,66,-46],Color("daefd7"),3)
	oval(-8,-47,24,5,Color("6aaba4"),2,Color("d5efe0"))
	oval(-8,-47,9,2,Color("e1f2cb"))
	curve([-8,-94,-5,-86,3,-78,-7,-76,-18,-78,-11,-88,-8,-94],Color("abe7e0"),2,WOOD)
	draw_set_transform(Vector2.ZERO)


func _storage() -> void:
	draw_set_transform(Vector2(1360,392),0.028)
	oval(3,6,121,23,SHADE)
	poly([-102,-90,-84,-125,83,-125,105,-91,95,0,-94,1],WOOD,3)
	poly([-86,-104,-72,-134,69,-139,79,-106],Color("824430"),3)
	for i in 3:
		var x := -66+i*35
		var y := -152-i%2*27
		poly([x,y,x+32,y-8,x+45,-75,x+10,-74],SAIL,2.8)
		oval(x+15,y-4,16,7,THREAD,2.7,WOOD)
		oval(x+16,y-4,8,3,HEM)
		line(Vector2(x+6,y+24),Vector2(x+32,y+18),BRICK if i%2 else JADE,7)
	for i in 3:
		var y := -99+i*33
		box(Rect2(-104,y,206,34),OAK if i%2 else Color("bd784b"),4,3)
		line(Vector2(-96,y+5),Vector2(96,y+4),PINE,3)
		arc_line([-64,y+19,-33,y+13,-26,y+24,-12,y+18],Color("7b432b"),2)
		for x in [-91,72]:
			box(Rect2(x,y,19,35),PINE,2,2)
			_peg(x+9,y+16)
	box(Rect2(-17,-84,40,14),WOOD,7)
	curve([17,-97,19,-145,61,-132,80,-112,101,-99,74,-49,97,-29,
		80,-16,55,-35,33,-23,19,-42,40,-88,17,-97],JADE,3,WOOD)
	arc_line([29,-39,46,-49,70,-29,87,-43],THREAD,4.6)
	arc_line([27,-98,40,-91,43,-80,41,-67],Color("8bc2a2"),3)
	for i in 5:
		line(Vector2(36+i*12,-27),Vector2(40+i*12,-18),SAIL,3)
	draw_set_transform(Vector2.ZERO)


func _bunk() -> void:
	# 船头卷起的旧被和枕头，铺在地毯外。
	draw_set_transform(Vector2(1292,905),-0.12)
	oval(0,9,210,60,SHADE)
	curve([-188,-20,-150,-75,100,-69,167,-57,195,-54,204,-31,201,-8,
		193,58,-78,85,-170,62,-205,52,-213,2,-188,-20],Color("457574"),4)
	arc_line([-190,29,-174,67,92,27,175,6],Color("78b9a0"),6)
	curve([43,-63,56,-83,93,-66,121,-74,156,-82,186,-90,178,-64,
		193,-23,159,-27,164,-1,123,-12,87,6,49,-5,49,-25,33,-36,43,-63],
		Color("fff0c9"),3.3,WOOD)
	arc_line([52,-47,76,-15,127,-14,155,-32],Color("eab378"),4)
	arc_line([148,-72,166,-76,168,-68,171,-59],Color("eab378"),3)
	curve([-191,-43,-155,-73,-95,-46,-39,-63,7,-74,5,-61,35,-65,
		64,-39,91,20,73,40,8,52,-78,40,-150,62,-209,55,-226,5,-191,-43],BRICK,4,WOOD)
	curve([-191,8,-105,-23,-28,8,79,-12,80,6,82,18,73,31,
		22,43,-108,24,-151,49,-180,54,-197,38,-191,8],Color("b95343"),0)
	arc_line([-196,-21,-128,-45,-52,-22,42,-51],SUN,6)
	arc_line([-197,4,-126,-20,-53,2,58,-27],SAIL,3)
	arc_line([-194,22,-124,-2,-49,20,69,-9],SAIL,3)
	for x in [-155,-99,-44]:
		shape(Art.star(Vector2(x,-10),12,5,0.51),SUN,0)
	curve([8,-67,13,-83,29,-87,45,-77,74,-62,98,-20,91,24,
		84,40,66,44,55,25,58,-13,26,-44,8,-67],Color("ffc474"),3,WOOD)
	_stitches([27,-70,66,-42,83,-5,73,26],THREAD,3.2)
	draw_set_transform(Vector2.ZERO)


func _keepsakes() -> void:
	draw_set_transform(Vector2(323,899),0.11)
	oval(4,19,136,27,SHADE)
	for i in 3:
		var x := -90+i*7
		var y := 8-i*24
		var c: Color = [BRICK,JADE,Color("587486")][i]
		box(Rect2(x,y,157,26),c,6,3)
		box(Rect2(x+18,y+4,134,16),THREAD,3,1)
		line(Vector2(x+25,y+10),Vector2(x+105,y+11),PINE,1.6)
	poly([-76,-38,-56,-69,83,-68,80,-39],Color("638f9b"),3)
	poly([-44,-47,-37,-62,51,-61,47,-47],THREAD,2)
	draw_set_transform(Vector2(463,914),-0.06)
	oval(10,5,83,16,SHADE)
	poly([-70,-34,-37,-29,7,-86,40,-29,74,-33,44,1,-42,1],THREAD,3.2)
	poly([-68,-34,1,-17,69,-31,43,0,-42,0],Color("f7cf8f"),2)
	poly([7,-83,1,-17,40,-27],SAIL,2)
	line(Vector2(6,-17),Vector2(34,-1),HEM,2)
	draw_set_transform(Vector2.ZERO)
