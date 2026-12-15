extends "res://old_boat/ink.gd"

## 湖边的三处歇脚点。主体只绘制一次，泉水、火苗和星光共用各自的透明动层。
const Pen = preload("res://old_boat/ink.gd")
const BARK := Color("93533b")
const OAK := Color("c47a44")
const GOLD := Color("e9ac5f")
const EDGE := Color("ffdb8b")
const PAPER := Color("fff4d3")
const DEEP := Color("2c4948")
const TEAL := Color("468a79")
const MOSS := Color("708a42")
const TIP := Color("cfd963")
const RED := Color("e45740")
const NIGHT := Color("334877")
const FOAM := Color("ebffed")
const STONES := [Color("ffbf26"),Color("379ff1"),Color("f04b39")]
const STARS := [Vector2(-138,-217),Vector2(-94,-254),Vector2(-42,-229),
	Vector2(7,-243),Vector2(37,-217),Vector2(75,-235),Vector2(118,-253)]
var kind: String
var active := false:
	set(value):
		active = value
		_time = 0.0
		if is_node_ready():
			_animation.queue_redraw()
			set_process(active or kind == "spring")
var _animation := Pen.new()
var _time := 0.0
var _elapsed := 0.0


func _init(item: String) -> void:
	kind = item


func _ready() -> void:
	match kind:
		"camp": _animation.draw.connect(_fire)
		"spring": _animation.draw.connect(_current)
		"lookout": _animation.draw.connect(_sky)
	add_child(_animation)
	set_process(active or kind == "spring")


func _process(delta: float) -> void:
	_time += delta
	_elapsed += delta
	if _elapsed < 0.05: return
	_elapsed = 0
	var bounds := get_global_transform_with_canvas()*Rect2(-206,-280,412,310)
	if bounds.intersects(get_viewport_rect()): _animation.queue_redraw()


func _draw() -> void:
	oval(0,-17,193,38,Color("31453638"))
	oval(0,-20,165,25,Color("45303b4d"))
	match kind:
		"camp": _camp()
		"spring": _spring()
		"lookout": _lookout()


func _beam(a: Vector2,b: Vector2,thick:float,paint := OAK) -> void:
	line(a,b,WOOD,thick+5)
	line(a,b,paint,thick)
	var border := (b-a).normalized().orthogonal()*thick*0.29
	line(a+border,b+border,EDGE,thick*0.18)


func _camp() -> void:
	# 帐门朝向火塘，远侧有拉绳，小毯子从门里一直铺到门外。
	_beam(Vector2(-181,-53),Vector2(-174,-74),8)
	arc_line([-177,-66,-161,-91,-134,-126,-98,-206],WOOD,5)
	arc_line([-177,-66,-161,-91,-134,-126,-98,-206],PAPER,2)
	poly([-153,-38,-102,-202,23,-215,120,-79,18,-21],Color("316866"),3,DEEP)
	curve([-94,-205,-82,-163,-56,-81,-12,-24, 16,-26,77,-62,119,-77,
		80,-118,55,-163,22,-216, -10,-208,-70,-204,-94,-205],TEAL,3,DEEP)
	arc_line([-59,-197,-28,-143,-9,-106,31,-47],Color("326864"),3)
	arc_line([-54,-196,-23,-142,-3,-108,35,-51],Color("82b780"),2.5)
	arc_line([7,-202,19,-177,38,-156,52,-140],Color("90c385"),3)
	shape(Art.star(Vector2(19,-135),24,5,0.56),EDGE,2.4,WOOD)
	shape(Art.star(Vector2(19,-135),14,5,0.56),RED,1.8,WOOD)
	poly([-161,-41,-97,-204,-13,-25],Color("82b785"),3,DEEP)
	poly([-146,-39,-96,-172,-29,-29],Color("3d3643"),2)
	poly([-133,-38,-62,-57,-6,-18,-91,3],Color("cf6146"),2.5)
	for i in 5:
		var x := -88+i*15
		line(Vector2(x,-4-i*3.8),Vector2(x+7,2-i*3.8),EDGE,3)
	curve([-96,-174,-86,-105,-113,-93,-103,-33, -128,-33,-139,-36,-149,-39,
		-129,-79,-117,-146,-96,-174],PAPER,2.5,WOOD)
	curve([-96,-174,-87,-105,-53,-108,-60,-39, -48,-35,-33,-32,-24,-32,
		-58,-70,-79,-160,-96,-174],GOLD,2.5,WOOD)
	_beam(Vector2(-161,-40),Vector2(-89,-222),8)
	_beam(Vector2(-19,-29),Vector2(-105,-222),8)
	for i in 3:
		line(Vector2(-107,-207+i*5),Vector2(-85,-203+i*5),WOOD,6)
		line(Vector2(-107,-207+i*5),Vector2(-85,-203+i*5),EDGE,3)
	poly([-94,-218,-95,-248,-44,-241,-60,-232,-48,-222],RED,2.6)
	shape(Art.star(Vector2(-80,-233),8,5,0.58),PAPER,0)
	# 备用木柴、卵石与叉形烤架。
	for p in [Vector2(-3,-2),Vector2(19,-2),Vector2(8,-21)]:
		_beam(p,p+Vector2(-38,-17),18,BARK)
		oval(p.x,p.y,10,9,GOLD,2.5,WOOD)
		oval(p.x,p.y,5,4,EDGE,1.5,OAK)
	oval(91,-21,68,24,Color("493739"),3,WOOD)
	for j in 12:
		var a := j*TAU/12
		var p := Vector2(91+64*cos(a),-21+22*sin(a))
		oval(p.x,p.y,15,10,Color("94796e"),2,DEEP)
		oval(p.x-2,p.y-4,10,5,Color("dcc2a2"))
	for j in [-1,1]:
		var p := Vector2(91+55*j,-19)
		_beam(p,p+Vector2(j*6,-86),7)
		_beam(p+Vector2(j*4,-63),p+Vector2(-j*12,-78),6)
		_beam(Vector2(91+31*j,-29),Vector2(91-31*j,-14),10,BARK)
	_beam(Vector2(16,-92),Vector2(174,-92),6,GOLD)


func _fire() -> void:
	if not active: return
	var p := _animation
	var size := 8*sin(_time*9)
	p.oval(91,-47,103+size,86,Color("ffae3026"))
	p.oval(91,-47,68+size,59,Color("ffc23853"))
	for j in 3:
		var h := 41+15*sin(_time*7+j*3.4)+22*(j%2)
		p.draw_set_transform(Vector2(72+j*19,-24),0.14*sin(_time*5+j))
		p.curve([-17,0,-28,-16,-5,-h+21,0,-h, 3,-h*0.55,30,-15,16,0,
			7,8,-10,9,-17,0],Color("ff9031"),2,RED)
		p.oval(0,-9,11,16,Color("ffe357"))
		p.oval(-2,-4,6,10,PAPER)
	p.draw_set_transform(Vector2.ZERO)
	for i in 7:
		var t := fposmod(_time*0.73+i*0.37,1.0)
		p.oval(81+36*sin(i*3.7+t*3.1)+31*t,-39-t*104,2,3,Color(1,0.91,0.47,1-t))
	for x in [65,115]:
		p.draw_set_transform(Vector2(x,-93),0.1*sin(_time*1.4))
		p.curve([0,-14,-25,-25,-23,22,-4,17, 19,25,28,-20,0,-14],RED,2.6,WOOD)
		p.line(Vector2(0,-12),Vector2(-4,-23),WOOD,3.6)
		p.oval(-8,-6,4,6,PAPER)
		for j in 3:
			p.line(Vector2(1+j*4,5),Vector2(4+j*4,-2),BARK,1.8)
	p.draw_set_transform(Vector2.ZERO)


func _boulder(at: Vector2,s: Vector2) -> void:
	draw_set_transform(at,0,s)
	poly([-49,-8,-46,-52,-18,-74,14,-83,43,-59,49,-12,21,2,-21,5],Color("877775"),2.8,DEEP)
	poly([-47,-10,-44,-51,-26,-52,11,-43,13,-16,0,1,-19,2],Color("b6a08a"),0)
	poly([-45,-51,-21,-72,13,-81,36,-60,10,-44,-20,-51],Color("e7bf8e"),0)
	poly([9,-43,36,-59,26,-44,27,-32,19,-20,20,-37],Color("705f61"),0)
	line(Vector2(-39,-42),Vector2(-29,-41),Color("ead5a3"),2)
	curve([-44,-54,-42,-70,-27,-77,-17,-77, -5,-96,34,-87,39,-69,
		48,-66,50,-54,25,-56, 13,-45,14,-57,-3,-54, -22,-43,-14,-59,-27,-53,
		-41,-46,-45,-48,-44,-54],MOSS,2.2,DEEP)
	arc_line([-35,-67,-19,-68,-19,-80,-5,-79, 9,-85,12,-79,24,-79],TIP,5)
	oval(31,-69,4,3,TIP)
	oval(-29,-61,2.5,2,TIP)
	draw_set_transform(Vector2.ZERO)


func _spring() -> void:
	_boulder(Vector2(-55,-112),Vector2(1.43,1.56))
	_boulder(Vector2(43,-108),Vector2(1.48,1.22))
	_boulder(Vector2(104,-79),Vector2(1.08,0.98))
	_boulder(Vector2(-107,-65),Vector2(1.30,1.08))
	oval(-2,-56,166,58,Color("3f776b"),3,DEEP)
	oval(0,-55,157,49,Color("74c8bb"),2,FOAM)
	oval(-3,-62,134,32,Color("45a6ae"))
	# 泉口外沿先露一截深蓝，再落入浅水。
	oval(-12,-162,36,27,Color("465568"),3,DEEP)
	oval(-12,-160,28,19,Color("21415c"))
	curve([-40,-160,-7,-150,-62,-97,-58,-77, -53,-59,26,-63,38,-83,
		30,-115,24,-149,14,-161],Color("6ac8d9"),2.5,DEEP)
	arc_line([-26,-158,-10,-140,-39,-115,-37,-83],FOAM,5)
	arc_line([7,-154,25,-131,13,-106,25,-82],FOAM,3)
	_boulder(Vector2(-148,-31),Vector2(0.7,0.72))
	_boulder(Vector2(143,-38),Vector2(0.8,0.97))
	for i in 10:
		var a := PI*(0.09+i*0.093)
		var x := cos(a)*155
		var y := -48+50*sin(a)
		oval(x,y,24,11,Color("aa9078"),2.4,DEEP)
		oval(x-4,y-3,15,6,Color("e2c499"))
	for j in 3:
		var x := (j-1)*69
		var c: Color = STONES[j]
		oval(x,-40,35,10,Color("224f6780"))
		oval(x,-55,29,23,c.darkened(0.32),3,DEEP)
		oval(x-1,-59,27,20,c,1.8,DEEP)
		shape(Art.star(Vector2(x,-58),13,5,0.57),PAPER,1.9,WOOD)
		arc_line([x-20,-65,x-18,-69,x-15,-72,x-9,-72],PAPER,3.5)
		oval(x+17,-54,2.7,2.7,PAPER)


func _current() -> void:
	var p := _animation
	for i in 12:
		var t := fposmod(_time*1.26+i*0.77,1.0)
		var x := -10+sin(i*4.6)*(22+t*12)
		var y := -153+56*t
		p.line(Vector2(x,y),Vector2(x+1.8*sin(i),y+4+i%8),FOAM,1.6)
		p.oval(-54+i*7.1,-84+3*sin(_time*5+i),5.7,4,FOAM)
	if not active: return
	# 每轮从左向右，最后留半拍，保证从任意时刻看都找得到开头。
	var phase := fposmod(_time/0.68,4.0)
	var j := floori(phase)
	if j >= 3: return
	var x := (j-1)*69
	var pulse := sin((phase-j)*PI)
	p.oval(x,-58,47,41,Color(STONES[j],0.42*pulse))
	p.oval(x,-58,32,26,Color(1,1,0.81,0.22*pulse),3,Color(PAPER,pulse))
	p.shape(Art.star(Vector2(x,-58),14+5*pulse,5,0.57),PAPER,1.5,EDGE)
	for k in [-1,1]:
		p.shape(Art.star(Vector2(x+20*k,-80-14*pulse),1+8*pulse,4,0.31),PAPER,0)


func _lookout() -> void:
	# 圆台前缘分段包铜，阶梯留在中间。
	oval(0,-38,179,42,BARK,3,WOOD)
	box(Rect2(-179,-58,358,26),BARK,8,2)
	for i in 13:
		var a := i*PI/12
		var p := Vector2(177*cos(a),-58+42*sin(a))
		line(p,p+Vector2(0,17),WOOD,2)
		oval(p.x-6,p.y+9,2.7,2.7,GOLD)
	oval(0,-58,180,44,GOLD,3,WOOD)
	oval(0,-58,169,38,OAK,2.2,EDGE)
	for j in range(-3,4):
		var w := 168*sqrt(1-j*j/16.0)
		line(Vector2(-w,-58+j*9),Vector2(w,-58+j*9),Color("995038"),1.7)
	for i in 3:
		box(Rect2(-55-7*i,-30+i*14,110+14*i,17),GOLD,3,2)
		line(Vector2(-51-7*i,-25+i*14),Vector2(50+7*i,-25+i*14),EDGE,4)
	_beam(Vector2(-97,-109),Vector2(-127,-45),9)
	_beam(Vector2(-97,-109),Vector2(-66,-45),9)
	draw_set_transform(Vector2(-94,-116),-0.11)
	box(Rect2(-60,-51,120,102),GOLD,8,3)
	box(Rect2(-53,-45,106,90),NIGHT,5,2)
	oval(0,0,39,39,NIGHT,1.7,EDGE)
	oval(0,0,29,29,NIGHT,1.3,Color("82b8bb"))
	line(Vector2(-47,0),Vector2(47,0),TEAL,1.6)
	line(Vector2(0,-41),Vector2(0,41),TEAL,1.6)
	for i in STARS.size():
		var p: Vector2 = (STARS[i]+Vector2(10,230))*Vector2(0.28,0.61)
		if i > 0:
			line((STARS[i-1]+Vector2(10,230))*Vector2(0.28,0.61),p,PAPER,1.5)
		shape(Art.star(p,4.8,4,0.5),EDGE,0)
	draw_set_transform(Vector2.ZERO)
	# 望远镜的物镜和目镜沿同一条轴，倾角与图上的最后两颗星呼应。
	for foot in [Vector2(80,-73),Vector2(11,-49),Vector2(128,-43)]:
		_beam(Vector2(64,-138),foot,10)
		oval(foot.x,foot.y,10,5,DEEP,2,WOOD)
	_beam(Vector2(64,-141),Vector2(64,-170),18)
	draw_set_transform(Vector2(64,-153),-0.43)
	box(Rect2(-104,-9,64,18),GOLD,4,3)
	box(Rect2(-111,-13,15,26),DEEP,4,2)
	box(Rect2(-66,-18,105,36),TEAL,4,3)
	box(Rect2(-15,-27,101,54),NIGHT,5,3)
	line(Vector2(-58,-12),Vector2(-15,-12),Color("86c2a5"),4)
	line(Vector2(-6,-18),Vector2(71,-18),Color("7ba5cf"),5)
	for size in [[-68,20],[-20,30],[66,30],[80,35]]:
		var h: int = size[1]
		box(Rect2(size[0],-h,12,2*h),GOLD,4,2)
		line(Vector2(size[0]+4,-h+5),Vector2(size[0]+4,-5),EDGE,3)
	oval(91,0,13,35,EDGE,3,WOOD)
	oval(92,0,9,29,Color("479cb9"),2,DEEP)
	oval(90,-7,4,13,PAPER)
	shape(Art.star(Vector2(37,2),13,5,0.52),EDGE,1.6,WOOD)
	draw_set_transform(Vector2.ZERO)
	oval(64,-133,20,20,GOLD,3,WOOD)
	oval(64,-133,12,12,TEAL,2,DEEP)
	oval(61,-136,4,4,EDGE)


func _sky() -> void:
	if not active: return
	var p := _animation
	for i in range(1,STARS.size()):
		p.line(STARS[i-1],STARS[i],Color("273878a0"),6)
		p.line(STARS[i-1],STARS[i],PAPER,2.4)
	for i in STARS.size():
		var at: Vector2 = STARS[i]
		var r := 10+3*sin(_time*3+i)
		p.oval(at.x,at.y,r*1.7,r*1.7,Color("ffdd7348"))
		p.shape(Art.star(at,r,4,0.42),EDGE,2,NIGHT)
		p.shape(Art.star(at,r*0.71,4,0.31),PAPER,0)
