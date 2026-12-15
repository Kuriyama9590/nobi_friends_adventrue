extends "res://old_boat/boat.gd"

## 舱壁、织物和孩子的收藏。窗口留空，可透出村子和晚霞。
const PAPER := Color("ffedbf")
const BLUE := Color("427e80")
const RED := Color("cb6046")


func _draw() -> void:
	match part:
		"room": _walls(false)
		"workshop": _walls(true)
		"front": _foreground()


func _walls(tools: bool) -> void:
	for i in 8:
		var y := i*53-10
		var c := Color("ad6446") if i%2 else Color("bc7650")
		if i in range(1,6) and not tools:
			_timber(Rect2(-10,y,464,55),c)
			_timber(Rect2(830,y,460,55),c)
		else:
			_timber(Rect2(-10,y,1300,55),c)
		for x in [136,410,863,1135]:
			oval(x,y+24,4,4,WOOD)
			line(Vector2(x+13,y+30),Vector2(x+50,y+28),c.darkened(0.18),2)
	_timber(Rect2(-5,372,1290,49),Color("754137"))
	_timber(Rect2(-5,364,1290,17),PINE)
	for side in [0,1]:
		draw_set_transform(Vector2(1280*side,0),0,Vector2(1-side*2,1))
		poly([-12,0,126,26,127,413,-12,617],Color("80473e"),3)
		for i in 8:
			line(Vector2(-4,74*i),Vector2(127,52*i),WOOD,3)
			line(Vector2(1,74*i+4),Vector2(126,52*i+4),OAK,3)
		poly([0,548,129,376,129,416,0,628],Color("623438"),3)
		_timber(Rect2(92,17,47,412),Color("814235"))
		_timber(Rect2(70,14,22,448),PINE)
		poly([131,47,292,47,131,155],OAK,4)
		poly([139,57,237,57,139,128],WOOD,0)
		oval(161,99,5,5,PINE)
		poly([0,0,240,0,65,75,0,232],Color("5e3734"),4)
		line(Vector2(87,72),Vector2(-4,238),PINE,7)
	draw_set_transform(Vector2.ZERO)
	_timber(Rect2(-6,-8,1292,63),Color("774035"))
	_timber(Rect2(114,43,1052,23),PAINT)
	line(Vector2(145,70),Vector2(1130,70),Color("6c392c"),5)
	for x in [156,455,640,825,1124]:
		oval(x,23,6,6,PINE,2,WOOD)
	draw_set_transform(Vector2(239,411),0,Vector2.ONE*0.94)
	_door()
	draw_set_transform(Vector2.ZERO)
	if not tools:
		_rug()
	if tools:
		_tool_wall()
	else:
		_window()
		_map()
		_draw_shelves()
	_flags(Vector2(104,27),Vector2(449,53),60,7)
	_flags(Vector2(829,53),Vector2(1176,27),61,7)
	if not tools:
		_patch()
		_basin()
	else:
		draw_set_transform(Vector2(94,538),0,Vector2.ONE*1.18)
		_crate()
		draw_set_transform(Vector2(1080,432))
		_crate()
		draw_set_transform(Vector2.ZERO)
		for i in 5:
			draw_arc(Vector2(1002,339),56-6*i,0,TAU,80,ROPE,5,true)
		_timber(Rect2(883,390,175,24),PINE)


func _rug() -> void:
	var center := Vector2(648,584)
	for pair in [[0,Color("522f3655")],[9,WOOD],[13,BLUE],[28,PAPER],[34,RED],[43,BLUE],[48,Color("619d8b")]]:
		var r: int = pair[0]
		oval(center.x,center.y+int(r==0)*11,492-r,175-r*0.68,pair[1])
	for i in 48:
		var t := PI*2*i/48
		var p := center+Vector2.from_angle(t)*Vector2(440,138)
		var a := Vector2(10*cos(t),5*sin(t))
		var b := Vector2(-13*sin(t),6*cos(t))
		shape(PackedVector2Array([p-a,p-b,p+a,p+b]),Color("f4c780"),0)
	for i in 24:
		var y := 480+i*9
		var w := 344.0*sqrt(1.0-pow((y-584)/114.0,2))
		line(Vector2(648-w,y),Vector2(648+w,y),Color("26656038"),1.5)


func _window() -> void:
	for x in [431,819]:
		_timber(Rect2(x,49,31,269),PINE)
		_timber(Rect2(x+25,67,12,250),WOOD)
	for x in [531,731]:
		_timber(Rect2(x,71,16,234),OAK)
	_timber(Rect2(431,54,419,33),PINE)
	_timber(Rect2(444,270,391,27),OAK)
	_timber(Rect2(408,290,464,36),PINE)
	for x in [456,528,749]:
		poly([x+9,117,x+30,89,x+44,89,x+9,141],Color("f2fff128"),0)
	# 打结的旧帆布窗帘。
	for side in [0,1]:
		draw_set_transform(Vector2(1280*side,0),0,Vector2(1-side*2,1))
		curve([421,62,427,82,399,202,443,218,442,232,422,250,423,287,
			457,308,462,262,501,281,501,250,469,227,471,212,500,164,546,142,561,62],Color("c55643"),3,WOOD)
		for k in 3:
			var x := 444+k*43
			arc_line([x,67,x-7,148,438+k*9,172,450+k*6,210],Color("f49261"),7)
			arc_line([448+k*8,221,450+k*4,253,439+k*19,252,435+k*27,280-k*5],Color("f49261"),5)
		for y in [206,214]:
			line(Vector2(434,y),Vector2(477,y-2),WOOD,11)
			line(Vector2(434,y),Vector2(477,y-2),LIGHT,6)
	draw_set_transform(Vector2.ZERO)
	line(Vector2(640,66),Vector2(640,82),WOOD,7)
	draw_arc(Vector2(640,85),7,-0.8,4.8,20,LIGHT,4,true)


func _map() -> void:
	# 摊棚、湖冰和三块小小的春饼，沿用摊棚的红白条。
	draw_set_transform(Vector2(961,174),-0.09)
	poly([-80,-57,76,-59,82,56,-78,61],PAPER,3)
	oval(0,16,65,30,Color("a1d3cd"))
	arc_line([-65,0,-52,-18,-31,-6,-21,-26,1,-54,11,-7,62,-20],BLUE,2)
	for x in [-42,12]:
		line(Vector2(x,-12),Vector2(x,32),WOOD,3)
	for i in 5:
		var x := -51+i*14
		box(Rect2(x,-17,15,16),RED if i%2 == 0 else PAPER,4,1)
	line(Vector2(-49,20),Vector2(17,20),WOOD,5)
	for i in 3:
		oval(-36+i*18,14,8,4,LIGHT,1.7,RED)
	for x in [-66,66]:
		oval(x,-46,5,5,RED,2,WOOD)
	draw_colored_polygon(Art.star(Vector2(47,-32),13,5,0.48),Color("f5a336"))
	draw_set_transform(Vector2.ZERO)


func _tool_wall() -> void:
	box(Rect2(367,88,485,248),Color("784134"),21,7)
	box(Rect2(380,100,459,226),Color("3e6663"),18,3)
	for i in 11:
		for j in 5:
			oval(407+i*40,122+j*44,3.5,3.5,Color("21424b"))
	for x in [420,514,699]:
		for i in 4:
			draw_arc(Vector2(x,176),34-i*5,0,TAU,64,ROPE,4,true)
		line(Vector2(x,121),Vector2(x,149),WOOD,9)
		oval(x,148,6,6,LIGHT,2,WOOD)
		arc_line([x+28,182,x+28,240,x+44,233,x+30,261],ROPE,5)
	_timber(Rect2(568,126,74,17),PINE)
	for x in [580,603,626]:
		line(Vector2(x,147),Vector2(x+7,247),Color("cf8950"),12)
		line(Vector2(x,147),Vector2(x+7,247),PINE,6)
		box(Rect2(x,227,15,25),Color("b4bdab"),3,2)
		poly([x,252,x+15,252,x+13,283,x-3,276],PAPER,2)
	_porthole(Vector2(967,171),76)
	_timber(Rect2(362,304,516,23),PINE)
	for i in 3:
		var x := 740+i*36
		box(Rect2(x,252,32,54),Color("bf7755") if i%2 else PAINT,5,3)
		for k in 6:
			line(Vector2(x+3,262+k*6),Vector2(x+28,259+k*6),ROPE,2)


func _draw_shelves() -> void:
	for y in [291,384]:
		_timber(Rect2(888,y,250,17),PINE)
		for x in [904,1086]:
			poly([x,y+17,x+35,y+17,x,y+51],OAK,2)
	for i in 6:
		var x := 926+i*24
		var y := 317+i%3*7
		box(Rect2(x,y,24,384-y),[RED,BLUE,PAPER][i%3],4,2)
		line(Vector2(x+5,y+10),Vector2(x+18,y+10),PINE,3)
	for i in 3:
		box(Rect2(892+i*7,277-i*14,98,14),[BLUE,RED,PAPER][i],4,2)
		line(Vector2(912+i*7,284-i*14),Vector2(977+i*7,284-i*14),PAPER,4)
	# 水培的第一粒麦芽。
	for i in range(-2,3):
		var x := 1081+i*16
		var y := 160+absi(i)*25
		arc_line([1080,254,1081,213,x+8,y+12,x,y],Color("455f45"),4)
		curve([x,y+8,x-20,y+4,x-12,y-22,x+9,y-25,x+12,y-10,x+12,y+4,x,y+8],Color("a9bd55"),2,WOOD)
	poly([1046,232,1116,232,1103,289,1057,289],RED,3)
	box(Rect2(1039,228,84,18),PINE,5,3)
	draw_colored_polygon(Art.star(Vector2(1080,264),15,5,0.53),PAPER)


func _patch() -> void:
	poly([21,92,79,68,88,162,27,190],Color("829d8f"),3)
	for i in 6:
		var a := Vector2(24+i*10,111-i*4)
		line(a,a+Vector2(4,-8),PAPER,2)
	for i in 4:
		line(Vector2(37+i*12,174-i*5),Vector2(39+i*12,182-i*5),PAPER,2)
	arc_line([60,182,67,195,43,214,54,226],Color("422e335c"),9)


func _basin() -> void:
	oval(80,534,74,15,Color("56273859"))
	curve([11,478,26,557,134,555,148,478],Color("738983"),3,WOOD)
	oval(80,477,69,19,Color("b5c9ac"),3,WOOD)
	oval(80,477,58,13,Color("6ca7a5"),2,WOOD)
	arc_line([84,468,101,468,112,470,117,473],Color("9bc8bd"),2.4)


func _foreground() -> void:
	draw_set_transform(Vector2(1216,717),-0.12,Vector2.ONE*1.08)
	_crate()
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		var x := 13+i*7
		var y := 711-i*36
		box(Rect2(x,y,174-i*7,38),[RED,BLUE,OAK][i],8,3)
		box(Rect2(x+16,y+5,150-i*8,26),PAPER,6,2)
		line(Vector2(x+37,y+14),Vector2(x+108,y+14),PINE,2)
	for side in [0,1]:
		draw_set_transform(Vector2(1280*side,0),0,Vector2(1-side*2,1))
		poly([0,538,22,569,67,800,0,800],Color("5d3835"),4)
		poly([0,703,221,800,0,800],OAK,4)
		line(Vector2(0,708),Vector2(213,800),PINE,7)
