extends "res://old_boat/ink.gd"

## 东岸的店铺与果园。地面原点参加队伍的遮挡排序，风铃、果子单独挂在转轴上。
const Pen = preload("res://old_boat/ink.gd")
const Props = preload("res://old_boat/props.gd")
const BARK := Color("99533b")
const OAK := Color("c77942")
const HONEY := Color("eba760")
const EDGE := Color("ffdb8f")
const CREAM := Color("fff3cd")
const DEEP := Color("304745")
const TEAL := Color("43827a")
const MOSS := Color("617e45")
const LEAF := Color("91b04d")
const TIP := Color("cbd566")
const RED := Color("da503f")
const BELLS := [Color("ee6046"),Color("ffbe38"),Color("559fce")]
const RIPE := Vector2(101,-159)
var kind: String
var active := false:
	set(value):
		if active == value: return
		active = value
		if is_node_ready(): _respond()
var _bells: Array[Pen] = []
var _rings: Array[Tween] = [null,null,null]
var _fruit: Pen
var _fall: Tween


func _init(item: String) -> void:
	kind = item


func _layer(at: Vector2, paint: Callable) -> Pen:
	var part := Pen.new()
	part.position = at
	part.draw.connect(paint.bind(part))
	add_child(part)
	return part


func _ready() -> void:
	match kind:
		"bakery":
			var tray := Props.new("tray")
			tray.position = Vector2(52,-84)
			tray.scale = Vector2.ONE*0.66
			add_child(tray)
		"chime":
			for i in 3:
				var bell := _layer(Vector2(99*(i-1),-228),_bell.bind(i))
				_bells.append(bell)
		"orchard":
			_fruit = _layer(RIPE,_apple.bind(Vector2.ZERO))
			_layer(Vector2(98,-12),_basket_front)
	if active: _respond()


func _respond() -> void:
	match kind:
		"chime":
			if active:
				for i in 3: ring(i,i*0.2)
		"orchard":
			if _fall: _fall.kill()
			_fruit.position = RIPE
			_fruit.rotation = 0
			if active:
				_fall = create_tween()
				_fall.tween_property(_fruit,"rotation",0.34,0.11)
				_fall.tween_property(_fruit,"position",Vector2(99,-40),0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
				_fall.parallel().tween_property(_fruit,"rotation",-0.16,0.36)
		_: queue_redraw()


func ring(index: int,delay := 0.0) -> void:
	if index < 0 or index >= _bells.size(): return
	if _rings[index]: _rings[index].kill()
	var bell := _bells[index]
	var motion := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_rings[index] = motion
	if delay > 0: motion.tween_interval(delay)
	motion.tween_property(bell,"rotation",0.18,0.12)
	motion.parallel().tween_property(bell,"modulate",Color(1.7,1.55,1.27),0.08)
	motion.tween_property(bell,"rotation",-0.15,0.22)
	motion.parallel().tween_property(bell,"modulate",Color.WHITE,0.35)
	for angle in [0.1,-0.06,0.03,0.0]:
		motion.tween_property(bell,"rotation",angle,0.22)


func _draw() -> void:
	match kind:
		"bakery": _bakery()
		"chime": _trellis()
		"orchard": _orchard()
		"press": _workbench()


func _shadow(radius: float) -> void:
	oval(19,-12,radius,41,Color("34433530"))
	oval(3,-10,radius*0.86,27,Color("532f3536"))


func _beam(a: Vector2,b: Vector2,w: float) -> void:
	var n := (b-a).orthogonal().normalized()
	line(a,b,WOOD,w+5)
	line(a,b,OAK,w)
	line(a+n*w*0.21,b+n*w*0.21,HONEY,w*0.48)
	line(a+n*w*0.28,a.lerp(b,0.44)+n*w*0.28,EDGE,2.5)
	line(a.lerp(b,0.41)-n*3,b-n*4,BARK,1.8)
	for p in [a,b]:
		oval(p.x,p.y,w*0.18,w*0.18,BARK,1.5,WOOD)
		oval(p.x-1,p.y-1,w*0.085,w*0.085,EDGE)


func _flower(at: Vector2,size: float,petal: Color) -> void:
	for i in 5:
		var p := at+Vector2.from_angle(i*TAU/5)*size*0.56
		draw_circle(p,size*0.5,petal,true,-1,true)
	draw_circle(at,size*0.41,Color("ea8a2a"),true,-1,true)
	draw_circle(at-Vector2.ONE,size*0.23,EDGE,true,-1,true)


func _spray(at: Vector2,size: float) -> void:
	for i in 5:
		draw_set_transform(at,(i-2)*0.68,Vector2.ONE*size*(0.85+0.18*cos(i*3.8)))
		curve([0,0,-12,-4,-10,-16,1,-25, 10,-16,11,-6,0,0],TIP if i%2 else LEAF,1.6,DEEP)
		line(Vector2(0,-2),Vector2(0,-14),MOSS,1.6)
	draw_set_transform(Vector2.ZERO)
	_flower(at-Vector2(4,8)*size,7*size,CREAM)
	_flower(at+Vector2(6,-3)*size,5*size,Color("ffad9e"))


func _bakery() -> void:
	_shadow(234)
	# 砖砌面包炉在摊子左侧，炉口与招牌的圆面包呼应。
	box(Rect2(-192,-225,381,217),Color("fff0cd"),19,4)
	box(Rect2(-162,-204,318,144),Color("733f35"),15,4)
	for y in [-186,-158,-130,-102]:
		line(Vector2(-142,y),Vector2(148,y),Color("99563d"),24)
		line(Vector2(-133,y-9),Vector2(124,y-9),Color("bd7253"),2)
	box(Rect2(-176,-323,49,112),Color("d79768"),4,3)
	for i in 3:
		var y := -300+i*14
		line(Vector2(-174,y),Vector2(-129,y),BARK,2)
		var joint := -160+i%2*14
		line(Vector2(joint,y),Vector2(joint,y-12),BARK,2)
	box(Rect2(-184,-334,65,23),RED,5,3)
	line(Vector2(-177,-328),Vector2(-132,-328),Color("ffad75"),3)
	for x in [-174,174]:
		_beam(Vector2(x,-14),Vector2(x,-214),21)
		_beam(Vector2(x,-140),Vector2(x*0.72,-196),13)
	# 炉膛的火光和一排出炉的小面包。
	for i in 2:
		var r := 60-i*17
		curve([-76-r,-93,-76-r,-188+i*24,-76+r,-188+i*24,-76+r,-93],Color("c4865a") if not i else WOOD,3,WOOD)
	for i in 7:
		var a := -PI*(i+1)/8
		var v := Vector2.from_angle(a)*Vector2(1,1.17)
		line(Vector2(-76,-93)+v*45,Vector2(-76,-93)+v*58,BARK,2)
	oval(-76,-106,35,14,Color("df5a27") if active else BARK)
	for i in 3:
		var x := -95+i*20
		var y := -106-i%2*7
		oval(x,y,14,10,HONEY if active else OAK,1.8,WOOD)
		line(Vector2(x-5,y-3),Vector2(x-1,y-7),CREAM,2)
	if active:
		oval(-76,-116,51,37,Color("ff9f3536"))
		for x in [-96,-74,-57]:
			arc_line([x,-123,x-7,-130,x+10,-134,x+1,-142],Color("fff9e4ae"),2.3)
	for x in [28,70,112]:
		draw_set_transform(Vector2(x,-125),0.09*sin(x))
		curve([-14,-32,-8,-36,9,-36,14,-32, 14,-20,25,4,13,17, 9,22,-10,21,-14,17, -21,6,-13,-17,-14,-32],Color("ffdea3"),2.5,WOOD)
		box(Rect2(-16,-37,32,12),TEAL,4,2)
		box(Rect2(-14,-14,28,25),CREAM,3,2)
		shape(Art.star(Vector2(0,-2),9,5,0.52),RED,1.3,WOOD)
	draw_set_transform(Vector2.ZERO)
	for i in 9:
		box(Rect2(-175+i*39,-71,40,66),OAK if i%2 else HONEY,3,2)
		line(Vector2(-170+i*39,-59),Vector2(-170+i*39,-14),EDGE,2.2)
	_beam(Vector2(-180,-10),Vector2(183,-10),14)
	box(Rect2(-196,-73,393,16),BARK,4,3)
	poly([-194,-72,-165,-104,170,-104,196,-72],HONEY,2.7)
	line(Vector2(-190,-70),Vector2(190,-70),EDGE,3)
	# 桌沿挂着的格子餐巾。春饼托盘复用船舱里的绘制。
	for i in 10:
		var x := -21+i*15
		var a := Color("f48971") if i%2 else CREAM
		var b := RED if i%2 else Color("f48971")
		draw_rect(Rect2(x,-99,15,64),a)
		for y in [-93,-76,-47]: draw_rect(Rect2(x,y,15,8),b)
		line(Vector2(x+2,-35),Vector2(x+3,-29),a,3)
	line(Vector2(-21,-71),Vector2(128,-71),Color("86362f66"),3)
	# 布篷的各片有独立弧度，篷顶的木牌用麦穗夹着面包。
	for i in 9:
		var left := -216+i*48
		var top := -171+i*38
		var shade := RED if i%2 == 0 else CREAM
		poly([left,-202,top,-281,top+38,-281,left+48,-202],shade,2.5)
		line(Vector2(left+5,-208),Vector2(top+5,-275),shade.lightened(0.3),3)
		draw_set_transform(Vector2(left,-204))
		curve([0,0,0,41,47,40,48,0],shade.darkened(0.08),2.6,WOOD)
		arc_line([4,7,8,29,39,30,44,7],shade.lightened(0.24),2.3)
		draw_set_transform(Vector2.ZERO)
	_beam(Vector2(-172,-281),Vector2(172,-281),10)
	box(Rect2(-107,-300,214,71),TEAL,24,4)
	box(Rect2(-99,-293,198,57),Color("34605b"),19,2,EDGE)
	for side in [-1,1]:
		draw_set_transform(Vector2(0,-262),0,Vector2(side,1))
		arc_line([43,14,60,12,76,3,80,-17],EDGE,2)
		for j in 4:
			var p := Vector2(58+j*6,11-j*6)
			line(p,p-Vector2(4,8),HONEY,5)
			line(p,p+Vector2(9,-3),EDGE,5)
	draw_set_transform(Vector2(0,-264),-0.08)
	oval(0,0,41,21,OAK,3,WOOD)
	oval(-1,-3,38,16,HONEY)
	for x in [-17,0,17]:
		arc_line([x-5,-8,x-3,-3,x,0,x+6,3],CREAM,4)
	draw_set_transform(Vector2.ZERO)
	_spray(Vector2(-189,0),1.55)
	_spray(Vector2(190,-3),1.26)


func _trellis() -> void:
	_shadow(196)
	for side in [-1,1]:
		var x: int = side*158
		_beam(Vector2(x,-13),Vector2(x,-261),24)
		_beam(Vector2(x,-183),Vector2(x*0.67,-244),16)
		box(Rect2(x-24,-38,48,43),Color("948478"),8,3)
		box(Rect2(x-26,-39,52,11),Color("e2c5a2"),5,2)
		for y in [-77,-141,-200]:
			draw_set_transform(Vector2(x,y),side*0.07)
			arc_line([-14,18,-34,8,29,-14,13,-31],DEEP,5)
			arc_line([-14,18,-34,8,29,-14,13,-31],LEAF,2.3)
			draw_set_transform(Vector2.ZERO)
			_spray(Vector2(x+15*side,y-7),0.9)
		_spray(Vector2(x-13,-3),1.47)
		_spray(Vector2(x+15,1),1.09)
	_beam(Vector2(-191,-244),Vector2(191,-244),27)
	arc_line([-185,-249,-125,-272,-65,-243,0,-295, 66,-242,126,-272,185,-249],WOOD,19)
	arc_line([-185,-249,-125,-272,-65,-243,0,-295, 66,-242,126,-272,185,-249],TEAL,13)
	for i in 15:
		var x := (i-7)*26
		var y := -248-26*exp(-absf(x)*0.024)+3*sin(i*2)
		_spray(Vector2(x,y),1.1+0.31*cos(i*4.4))
		if i%3 == 1: _flower(Vector2(x-6,y-11),11,Color("ff9d84"))
	shape(Art.star(Vector2(0,-278),26,5,0.56),EDGE,3,WOOD)
	shape(Art.star(Vector2(0,-278),17,5,0.52),HONEY,0)
	oval(-4,-283,4,3,CREAM)


func _bell(p: Pen,i: int) -> void:
	var tint: Color = BELLS[i]
	p.line(Vector2(0,-8),Vector2(0,48),WOOD,5)
	p.line(Vector2(0,-7),Vector2(0,47),EDGE,1.7)
	p.oval(0,-7,6,6,HONEY,2,WOOD)
	p.draw_set_transform(Vector2(0,66+i%2*21))
	p.oval(0,-34,8,8,tint,3,WOOD)
	p.curve([-32,12,-31,-44,31,-44,32,12, 18,22,-18,22,-32,12],tint,3,WOOD)
	p.arc_line([-24,-1,-22,-16,-8,-22,2,-22],tint.lightened(0.55),5)
	p.oval(-24,6,2.7,3.1,CREAM)
	p.oval(0,13,32,9,tint.darkened(0.38),2.8,WOOD)
	p.oval(0,14,26,5,WOOD)
	p.line(Vector2(0,14),Vector2(0,80),WOOD,3.5)
	p.oval(0,21,6,7,EDGE,2,WOOD)
	p.poly([-11,40,11,40,10,99,0,93,-10,99],CREAM,2)
	p.poly([-9,78,9,67,9,96,0,91,-9,95],tint,0)
	p.shape(Art.star(Vector2(0,56),7,5,0.5),tint,1.5,WOOD)
	for j in 3:
		p.oval(-13+j*13,-6+absf(j-1)*3,3,3,CREAM)


func _orchard() -> void:
	_shadow(167)
	curve([-80,-1,-43,-20,-33,-59,-44,-103, -49,-132,-93,-118,-108,-186,
		-87,-144,-62,-158,-33,-143, -53,-178,-20,-198,-37,-236,
		-7,-212,-24,-177,-1,-162, 13,-201,46,-195,64,-233,
		57,-192,30,-177,36,-149, 62,-153,88,-165,120,-192,
		113,-143,68,-149,39,-123, 3,-83,11,-23,65,-3,
		53,9,29,-6,19,0, 12,16,-5,4,-14,-4, -30,-18,-45,9,-80,-1],BARK,4,WOOD)
	curve([-71,-2,-29,-24,-37,-75,-38,-100, -32,-130,-67,-128,-79,-145,
		-38,-135,-51,-155,-38,-173, -29,-155,-8,-142,1,-151,
		33,-188,10,-107,-14,-67, -23,-42,-22,-19,7,2,
		-28,-18,-42,0,-71,-2],OAK,0)
	for grain in [[-50,-12,-20,-44,-42,-82,-33,-111],[-7,-7,-33,-47,3,-80,-9,-108],
		[14,-103,-4,-70,-4,-30,24,-13],[8,-125,55,-140,66,-160,84,-158]]:
		arc_line(grain,Color("854231"),3)
	arc_line([-58,-9,-21,-42,-47,-91,-37,-109],HONEY,3.6)
	oval(-15,-88,8,13,HONEY,2.6,WOOD)
	oval(-14,-89,5,9,BARK)
	_spray(Vector2(-63,-1),1.14)
	_spray(Vector2(-23,0),0.9)
	for crown in [[-95,-175,1.16],[88,-193,-1.32],[-11,-169,1.13],
			[-64,-227,-1.25],[48,-242,1.24],[-11,-264,1.08],[11,-205,-1.02]]:
		draw_set_transform(Vector2(crown[0],crown[1]),0,Vector2(crown[2],absf(crown[2])))
		curve([-63,8,-80,-20,-54,-31,-42,-30, -41,-54,-11,-50,1,-43,
			11,-53,39,-44,36,-26, 58,-28,69,-11,64,4, 75,23,56,40,38,31,
			31,50,9,46,0,40, -10,58,-42,50,-39,32, -63,41,-76,24,-63,8],MOSS,2.7,DEEP)
		curve([-62,4,-75,-25,-52,-30,-39,-25, -39,-49,-18,-49,1,-38,
			18,-52,34,-40,32,-21, 56,-26,68,-7,54,10, 43,23,30,22,22,13,
			13,37,-23,38,-22,18, -46,28,-55,21,-62,4],LEAF,0)
		curve([-60,-10,-57,-27,-46,-23,-36,-21, -32,-46,-15,-46,2,-32,
			20,-45,31,-32,28,-22, 10,-30,3,-4,-7,-17, -23,-3,-35,-16,-60,-10],TIP,0)
		for v in [Vector2(-41,3),Vector2(-21,-11),Vector2(4,9),Vector2(22,-6),Vector2(41,8)]:
			line(v-Vector2(5,4),v,TIP,3)
			line(v,v+Vector2(5,-4),TIP,3)
		for v in [Vector2(12,-29),Vector2(-33,-21),Vector2(-22,-28)]:
			oval(v.x,v.y,3,2,EDGE)
	draw_set_transform(Vector2.ZERO)
	for p in [Vector2(-108,-166),Vector2(-45,-205),Vector2(31,-164),Vector2(131,-203),
			Vector2(61,-239),Vector2(-21,-271),Vector2(-91,-233),Vector2(-52,-143)]:
		_apple(self,p)
	# 采果筐以筐沿分层，果子落在提手前、藤编筐身后。
	oval(98,-2,61,13,Color("48262e55"))
	arc_line([58,-43,49,-113,145,-108,138,-43],WOOD,10)
	arc_line([58,-43,49,-113,145,-108,138,-43],HONEY,5)
	oval(98,-41,50,17,BARK,3,WOOD)
	_apple(self,Vector2(75,-42))
	_apple(self,Vector2(121,-44))


func _apple(p: Pen,at: Vector2) -> void:
	p.draw_set_transform(at)
	p.curve([0,-13,-25,-24,-22,16,-6,16, 0,14,0,14,6,16,
		22,16,24,-24,0,-13],RED,2.4,WOOD)
	p.arc_line([11,0,12,8,5,14,2,11],Color("b63d36"),4)
	p.line(Vector2(1,-10),Vector2(-3,-21),WOOD,3.4)
	p.curve([0,-15,1,-25,9,-24,15,-23, 13,-18,9,-12,0,-15],TIP,1.7,DEEP)
	p.oval(-9,-6,3.5,3.2,CREAM)
	p.draw_set_transform(Vector2.ZERO)


func _basket_front(p: Pen) -> void:
	p.curve([-50,-30,-28,-10,25,-10,50,-30, 45,0,43,12,0,12,
		-39,12,-49,0,-50,-30],OAK,3,WOOD)
	for i in range(-5,6):
		var x := i*8
		var shift := -0.006*x*x
		p.line(Vector2(x,-15+shift),Vector2(x*0.86,9+shift),HONEY,4.5)
	for i in 3:
		var x := 49-i*4
		var y := -29+i*9
		p.arc_line([-x,y,-x*0.5,y+19,x*0.5,y+19,x,y],BARK,2.5)
		p.arc_line([-x,y+2,-x*0.5,y+21,x*0.5,y+21,x,y+2],EDGE,2.4)


func _workbench() -> void:
	_shadow(193)
	# 木样挂在后板。木片轮廓旁的同色刻线让星、芽、月在夜里也能区分。
	for x in [-132,132]:
		_beam(Vector2(x,-12),Vector2(x,-245),24)
	_beam(Vector2(-148,-40),Vector2(148,-40),17)
	box(Rect2(-160,-235,320,111),TEAL,16,4)
	box(Rect2(-150,-227,300,94),Color("34605b"),10,2,EDGE)
	_beam(Vector2(-172,-243),Vector2(172,-243),19)
	for i in 3:
		var x := (i-1)*97
		arc_line([x-23,-193,x-23,-204,x,-223,x,-224, x+14,-210,x+22,-196,x+22,-193],HONEY,3)
		oval(x,-219,4,4,EDGE,1.8,WOOD)
		oval(x,-175,36,32,OAK,2.8,WOOD)
		oval(x,-179,36,32,EDGE,2.8,WOOD)
		oval(x,-179,30,27,HONEY,1.6,BARK)
		arc_line([x-26,-192,x-19,-205,x+3,-208,x+17,-201],CREAM,2.2)
	shape(Art.star(Vector2(-97,-178),21,5,0.49),WOOD,0)
	draw_set_transform(Vector2(0,-177))
	_bud(WOOD)
	draw_set_transform(Vector2.ZERO)
	curve([105,-200,71,-201,69,-156,100,-158, 108,-158,116,-162,119,-170,
		98,-164,83,-188,105,-200],WOOD,0)
	for x in [-149,149]:
		_beam(Vector2(x,0),Vector2(x,-76),24)
		line(Vector2(x-10,-8),Vector2(x+10,-8),BARK,3)
	box(Rect2(-178,-74,356,20),BARK,4,3)
	poly([-178,-73,-150,-133,150,-133,178,-73],HONEY,3)
	line(Vector2(-170,-69),Vector2(170,-69),EDGE,3)
	for i in 2:
		var y := -113+i*20
		line(Vector2(-157-i*8,y),Vector2(157+i*8,y),BARK,1.8)
		line(Vector2(-157-i*8,y+2),Vector2(157+i*8,y+2),EDGE,1.4)
	# 台面靠左是一摞木坯，右方放印泥和滚轮，中央压着空白拓纸。
	for at in [Vector2(-124,-90),Vector2(-124,-98),Vector2(-120,-106),Vector2(-83,-86)]:
		oval(at.x,at.y,23,10,OAK,2.3,WOOD)
		oval(at.x,at.y-4,23,10,EDGE,2.3,WOOD)
		oval(at.x,at.y-4,15,6,HONEY,1.3,BARK)
	box(Rect2(104,-117,43,32),TEAL,7,2)
	oval(126,-108,20,10,CREAM,2,WOOD)
	oval(126,-107,15,7,RED,1.5,WOOD)
	line(Vector2(78,-98),Vector2(96,-73),WOOD,9)
	line(Vector2(78,-98),Vector2(96,-73),HONEY,4)
	line(Vector2(66,-98),Vector2(94,-114),WOOD,22)
	line(Vector2(66,-98),Vector2(94,-114),RED,17)
	arc_line([62,-104,66,-103,73,-96,69,-92],Color("ff9466"),2.5)
	draw_set_transform(Vector2(1,-98),-0.064)
	poly([-47,-28,47,-27,55,27,28,26,23,30,-36,28,-56,29],CREAM,2)
	box(Rect2(-39,-23,78,47),Color("fff8de"),5,1,HONEY)
	if active:
		oval(0,0,25,21,CREAM,2,RED)
		_bud(RED)
		for x in [-33,33]: shape(Art.star(Vector2(x,0),5,4,0.38),RED,0)
	draw_set_transform(Vector2.ZERO)
	_spray(Vector2(-166,3),1.35)
	_spray(Vector2(171,-5),0.99)


func _bud(tint: Color) -> void:
	arc_line([0,15,-2,6,0,-2,7,-10],tint,4)
	curve([-1,6,-14,8,-19,3,-19,-8, -11,-8,-3,-5,-1,6],tint,0)
	curve([0,-1,1,-13,10,-17,19,-16, 19,-8,15,-2,0,-1],tint,0)
