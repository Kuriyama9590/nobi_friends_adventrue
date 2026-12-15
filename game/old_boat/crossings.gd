extends "res://old_boat/ink.gd"

## 桥面中心为原点。两岸横跨 1240，栏杆独立画在队伍前面，风车只转动自己的叶片。
const Ink = preload("res://old_boat/ink.gd")
const OAK := Color("b46a43")
const GOLD := Color("e8a964")
const EDGE := Color("ffda91")
const PAPER := Color("fff3cf")
const RED := Color("e45e42")
const TEAL := Color("398781")
const DEEP := Color("304a4a")
const FOAM := Color("e6fff2")
const FLAGS := [RED,Color("ffbf4c"),TEAL,Color("6dabcf"),Color("f48279")]

var kind: String
var active := false
var _time := 0.0
var _lift := 0.0
var _wheels: Array[Ink] = []
var _gate: Ink
var _handle: Ink
var _spray: Ink
var _boat: Ink


func _init(item: String) -> void:
	kind = item


func _layer(at: Vector2, paint: Callable) -> Ink:
	var layer := Ink.new()
	layer.position = at
	layer.draw.connect(paint.bind(layer))
	add_child(layer)
	return layer


func _ready() -> void:
	_lift = 1.0 if active else 0.0
	match kind:
		"north":
			for x in [-580,0,580]:
				_wheels.append(_layer(Vector2(x,_arch(x)-134),_wheel))
		"sluice":
			_gate = _layer(Vector2.ZERO,_shutter)
			_layer(Vector2.ZERO,_frame)
			_handle = _layer(Vector2(-62,-98),_lever)
			_spray = _layer(Vector2.ZERO,_splash)
		"net": _boat = _layer(Vector2.ZERO,_paper_boat)
		_:
			set_process(false)
			return
	_process(0)


func _process(delta: float) -> void:
	_time += delta
	match kind:
		"north":
			for i in _wheels.size():
				_wheels[i].rotation = _time*(0.7+i*0.13)+sin(_time*1.6+i)*0.36
		"sluice":
			if not active and _lift == 0 and not _spray.visible: return
			_lift = move_toward(_lift,float(active),delta*1.65)
			_gate.position.y = -56*smoothstep(0,1,_lift)
			_handle.rotation = lerpf(-0.82,0.82,_lift)
			_spray.visible = _lift > 0
			_spray.modulate.a = _lift
			_spray.queue_redraw()
		"net":
			_lift = move_toward(_lift,float(active),delta*0.63)
			_boat.position = Vector2(88,-46).lerp(Vector2(-22,-26),smoothstep(0,1,_lift))
			_boat.position += Vector2(sin(_time*1.4)*3,sin(_time*2.4)*2-8*sin(PI*_lift))
			_boat.rotation = 0.07*sin(_time*1.9)


func _draw() -> void:
	match kind:
		"north": _north()
		"north_front": _balustrade(true)
		"south": _south()
		"south_front": _lifeline(true)
		"sluice": _sluice()
		"net": _net()


func _shadow(y: float) -> void:
	oval(6,y-58,598,82,Color("27464f4d"))
	oval(11,y-21,511,48,Color("23526349"))
	for i in 45:
		var p := Vector2(451*sin(i*3.1),y+sin(i*1.5)*18+9)
		line(p,p+Vector2(10+i%7*6,0),Color("e9edbc92") if i%3 == 0 else Color("23576c5c"),1.6+i%3)


func _peg(x: float,y: float) -> void:
	oval(x,y,3.4,3.0,WOOD)
	oval(x-0.6,y-0.8,1.9,1.5,EDGE)


func _post(x: float,y: float,h: float,r: float,paint: Color) -> void:
	box(Rect2(x-r,y-h,r*2,h),paint,3,2)
	line(Vector2(x-r+4,y-h+1),Vector2(x-r+4,y-4),EDGE,2)
	oval(x,y-h,r,0.42*r,EDGE,2,WOOD)
	oval(x+1,y-h,0.52*r,0.19*r,GOLD,1.2,OAK)
	for j in 2:
		var p := Vector2(x-r,y-h+7+j*5)
		line(p,p+Vector2(r*2,2),WOOD,6)
		line(p,p+Vector2(r*2,2),PAPER,3)


# 远沿顺拱背抬高，近沿在正中仍给可走的脚底留一截余地。
func _arch(x: float) -> float:
	return -132-24*(1.0-x*x/(620*620))


func _north() -> void:
	_shadow(186)
	for side in [-1,1]:
		var x: int = side*409
		oval(x,193,81,15,Color("21384852"))
		for row in 3:
			for j in 3:
				var left: int = x-59+j*39+(row%2)*9
				var y := 141+17*row
				box(Rect2(left,y,40,19),Color("ac8c74") if (j+row)%2 else Color("cfaf8c"),4,2)
				line(Vector2(left+5,y+4),Vector2(left+30,y+4),Color("ead5ab"),2)
		arc_line([x-69,196,x-47,192,x-17,199,x+12,195],FOAM,2)
		line(Vector2(x+30,193),Vector2(x+70,194),FOAM,2)
	# 桥侧的三道弧形承梁。
	curve([-620,116,-335,78,335,78,620,116, 620,143,620,171,620,177,
		550,155,490,160,409,184, 242,127,-242,127,-409,184,
		-490,160,-550,155,-620,177],Color("94533c"),3,WOOD)
	arc_line([-616,170,-548,149,-493,152,-409,177, -241,120,241,120,409,177,
		493,152,548,149,616,170],GOLD,5)
	for i in 31:
		var x := i*40-620
		var left := _arch(x)
		var right := _arch(x+40)
		var c: Color = [Color("e6a462"),Color("efb971"),Color("e9ab66"),Color("eeb16e")][i%4]
		poly([x,left,x+40,right,x+40,right+276,x,left+276],c,2,Color("86503c"))
		line(Vector2(x+3,left+9),Vector2(x+3,left+272),EDGE,2)
		for j in 4:
			var p := Vector2(x+9+fposmod(j*7.5+i*13,23),left+24+j*57+sin(i+j)*14)
			line(p,p+Vector2(1.5,19+sin(j+i*0.3)*13),Color("aa5e3680"),1.6)
		if i%4 == 1:
			oval(x+23,left+93,4,12,Color("ba693e66"),1.5,OAK)
			oval(x+23,left+93,1.8,6,OAK)
		for dy in [19,255]: _peg(x+20,left+dy)
	_balustrade(false)
	# 旗线按弧长附近的点取切向，旗角随下垂的绳子倾斜。
	for start in [-580,0]:
		var a := _arch(start)-124
		var b := _arch(start+580)-124
		var chord := [start,a,start+186,a+68,start+398,b+68,start+580,b]
		arc_line(chord,WOOD,4)
		arc_line(chord,PAPER,1.6)
		var cord := Art._curve(chord)
		for j in range(1,12):
			draw_set_transform(cord[j],(cord[j+1]-cord[j-1]).angle())
			poly([-15,1,16,1,2,30],FLAGS[(j+int(start==0))%5],2)
			line(Vector2(-10,6),Vector2(10,6),PAPER,2)
			if j%3 == 0:
				shape(Art.star(Vector2(1,13),5,5,0.55),PAPER,0)
		draw_set_transform(Vector2.ZERO)


func _balustrade(front: bool) -> void:
	var offset := 277 if front else 0
	var h := 19 if front else 53
	for i in 8:
		var x := -580+i*145
		var left := Vector2(x,_arch(x)+offset-h)
		var right := Vector2(x+145,_arch(x+145)+offset-h)
		line(left,right,WOOD,14)
		line(left,right,RED,10)
		line(left-Vector2(0,3),right-Vector2(0,3),EDGE,2.5)
		if not front:
			for j in range(1,5):
				var p := left.lerp(right,j/5.0)+Vector2(0,7)
				line(p,p+Vector2(0,45),WOOD,11)
				line(p,p+Vector2(0,45),OAK,7)
			line(left+Vector2(0,40),right+Vector2(0,40),WOOD,12)
			line(left+Vector2(0,40),right+Vector2(0,40),GOLD,8)
	for i in 9:
		var x := -580+i*145
		var base := _arch(x)+offset+5
		_post(x,base,144 if i%4 == 0 and not front else h+17,12,OAK)
		if not front and i%4 == 0:
			oval(x,base-77,16,15,TEAL,2,WOOD)
			shape(Art.star(Vector2(x,base-77),11,5,0.54),EDGE,1.6,WOOD)


func _wheel(node: Ink) -> void:
	for i in 4:
		node.draw_set_transform(Vector2.ZERO,PI*0.5*i)
		node.poly([0,0,-24,-29,4,-34,10,-19],FLAGS[i],2)
		node.poly([0,0,4,-34,10,-19],PAPER,1.6)
		node.line(Vector2(-17,-26),Vector2(-4,-28),PAPER,1.6)
	node.oval(0,0,6,6,GOLD,2,WOOD)
	node.oval(-1,-2,2,2,PAPER)


func _south() -> void:
	_shadow(157)
	for j in 6:
		var x := -500+200*j
		draw_set_transform(Vector2(x,0))
		# 六条平底船托住跳板，前后各露出一截船头。
		for side in [-1,1]:
			draw_set_transform(Vector2(x,0),0,Vector2(1,side))
			curve([-66,90,-54,122,-60,137,-9,161, -1,164,4,162,9,161,
				60,137,54,122,66,90],Color("336874"),3,DEEP)
			curve([-66,90,-54,117,-60,127,-7,144, 1,147,5,145,9,144,
				60,127,54,117,66,90],TEAL,3,DEEP)
			arc_line([-55,120,-28,132,-9,137,0,139, 15,135,36,131,55,120],PAPER,4)
			box(Rect2(-6,111,12,51),GOLD,4,2)
			arc_line([-23,163,3,172,10,162,29,163],FOAM,2)
		draw_set_transform(Vector2.ZERO)
	for side in [-1,1]:
		var y: int = 106*side
		line(Vector2(-614,y),Vector2(614,y),WOOD,19)
		line(Vector2(-614,y),Vector2(614,y),OAK,14)
	for i in 31:
		var x := 40*i-619
		var y := 108+3*cos(i*4.1)
		var c: Color = [Color("b98156"),Color("cb9565"),Color("d8a774"),Color("c78f61")][i%4]
		poly([x,-y,x+37,-y+1,x+38,y-2,x+2,y],c,2.5)
		line(Vector2(x+4,-y+3),Vector2(x+5,y-5),Color("fbe1a08c"),2.5)
		for n in 3:
			var p := Vector2(x+11+13*fposmod(i+n*5.3,1.4),-72+n*55+15*sin(i+n))
			line(p,p+Vector2(0.8,20+sin(n+i)*16),Color("7a4c3c81"),1.8)
		for side in [-1,1]:
			var v: int = side*89
			if i%5 == 0:
				for j in 3:
					var p := Vector2(x+11+8*j,v-17)
					line(p,p+Vector2(-2,36),WOOD,9)
					line(p,p+Vector2(-2,36),EDGE,5)
			else: _peg(x+19,v)
	_lifeline(false)


func _lifeline(front: bool) -> void:
	var y := 90 if front else -150
	for i in 6:
		var x := -600+200*i
		var rope := [x,y,x+38,y+27,x+145,y+31,x+200,y]
		arc_line(rope,WOOD,7)
		arc_line(rope,EDGE,3.5)
		if not front and i%2 == 0:
			oval(x+102,y+27,20,20,RED,2,WOOD)
			for j in 4:
				var a := j*PI*0.5+0.41
				draw_arc(Vector2(x+102,y+27),15,a,a+0.65,8,PAPER,8,true)
			oval(x+102,y+27,10,10,Color("437c80"),2,WOOD)
	for i in 7:
		_post(-600+200*i,114 if front else -100,34 if front else 64,10,OAK)


func _sluice() -> void:
	oval(5,0,146,30,Color("26323c47"))
	# 青石台、横槽与闸板后的积水。
	for row in 3:
		for j in 5:
			var x := -134+j*43+row%2*6
			var y := -57+row*19
			box(Rect2(x,y,44,23),Color("897570") if j%2 else Color("a58979"),5,2,DEEP)
			line(Vector2(x+5,y+4),Vector2(x+31,y+4),Color("d2c19f"),2)
	poly([-126,-66,98,-75,149,-33,-89,-25],OAK,3)
	poly([-111,-63,93,-69,126,-42,-83,-36],Color("65c3bc"),2,DEEP)
	line(Vector2(-99,-57),Vector2(-7,-59),FOAM,2)
	poly([-97,-34,150,-43,150,-23,-98,-13],GOLD,2.5)
	line(Vector2(-87,-30),Vector2(145,-39),EDGE,3)
	_post(54,-56,106,12,OAK)
	_post(-55,-55,107,12,OAK)
	box(Rect2(-66,-151,133,17),GOLD,3,2)


func _shutter(node: Ink) -> void:
	for j in 3:
		var y := -103+j*22
		node.box(Rect2(13,y,98,22),TEAL,2,2,DEEP)
		node.line(Vector2(18,y+4),Vector2(104,y+4),Color("94d5be"),2)
	node.box(Rect2(56,-122,12,80),GOLD,3,2)
	node.oval(62,-79,14,14,EDGE,2,WOOD)
	node.curve([62,-90,58,-83,49,-74,62,-70, 75,-74,64,-83,62,-90],TEAL,1.6,DEEP)


func _frame(node: Ink) -> void:
	for x in [10,112]:
		node.box(Rect2(x-11,-171,22,151),OAK,4,2)
		node.line(Vector2(x-6,-166),Vector2(x-6,-26),GOLD,4)
		node.oval(x,-171,12,5,EDGE,2,WOOD)
	node.box(Rect2(-16,-137,154,23),GOLD,3,3)
	node.line(Vector2(-10,-133),Vector2(131,-133),EDGE,3)
	for x in [10,112]:
		node.oval(x,-126,4,4,WOOD)
	node.poly([-29,-179,41,-207,134,-184,147,-165,12,-161],TEAL,3,DEEP)
	node.line(Vector2(-17,-176),Vector2(41,-201),Color("8fcdae"),4)
	node.line(Vector2(41,-201),Vector2(14,-166),DEEP,2)
	node.line(Vector2(49,-198),Vector2(26,-167),Color("8fcdae"),2.6)
	node.line(Vector2(-62,-102),Vector2(4,-126),WOOD,14)
	node.line(Vector2(-62,-102),Vector2(4,-126),GOLD,9)
	node.box(Rect2(-80,-98,36,104),OAK,4,3)
	node.box(Rect2(-74,-81,24,75),GOLD,3)
	node.oval(-62,-98,36,36,GOLD,3,WOOD)
	node.oval(-62,-98,29,29,TEAL,2,DEEP)
	for i in 5:
		var p := Vector2(-62,-98)+Vector2.from_angle(-2.43+0.43*i)*23
		node.oval(p.x,p.y,2.6,2.6,EDGE)


func _lever(node: Ink) -> void:
	node.box(Rect2(-6,-54,12,54),EDGE,4,2)
	node.oval(0,-54,16,16,RED,3,WOOD)
	node.oval(-5,-60,6,4,PAPER)
	node.oval(0,0,10,10,OAK,2,WOOD)
	node.oval(0,0,5,5,EDGE)


func _splash(node: Ink) -> void:
	node.curve([27,-43,47,-61,130,-56,148,-40, 153,-21,140,-17,170,3,
		156,23,103,16,110,-3, 115,-32,53,-39,27,-43],Color("70d6dc"),2,FOAM)
	for i in 19:
		var t := fposmod(1.47*_time+i*0.624,1.0)
		var x := 115+53*t+sin(i*4.32)*11
		var y := 9-89*t*(1-t)+sin(i*3.1)*10
		node.oval(x,y,1.8+i%4,2.6+i%4,FOAM)
		node.oval(109+i*3.4,6+sin(_time*7+i)*3,7,4.2,FOAM)
	for i in 4:
		var x := 64+i*14+sin(_time*8+i)*5
		node.arc_line([x,-46,x+28,-46,x+50,-34,x+56,-3],FOAM,2)


func _net() -> void:
	oval(37,3,107,17,Color("33454345"))
	# 拦网沿水流略斜。网沿后方的纸船可以随闸水向左漂近。
	for i in 9:
		var x := -42+i*20
		var y := -24-i*5
		if i < 8:
			line(Vector2(x,y),Vector2(x+20,y+39),DEEP,2)
			line(Vector2(x+20,y-5),Vector2(x,y+44),DEEP,2)
			line(Vector2(x,y),Vector2(x+20,y+39),EDGE,1)
			line(Vector2(x+20,y-5),Vector2(x,y+44),EDGE,1)
	for dy in [0,43]:
		line(Vector2(-42,-24+dy),Vector2(118,-64+dy),WOOD,6)
		line(Vector2(-42,-24+dy),Vector2(118,-64+dy),EDGE,3)
	for i in 7:
		var p := Vector2(-21+i*20,15-i*5)
		oval(p.x,p.y,6,6,RED if i%2 else PAPER,1.7,WOOD)
		oval(p.x-2,p.y-2,2,2,PAPER)
	_post(-43,16,64,10,OAK)
	_post(118,-20,74,11,OAK)
	for j in 3:
		var y := 14+j*6
		arc_line([-11+j*36,y,1+j*36,y+5,10+j*36,y-3,26+j*36,y],FOAM,2)
	for i in 12:
		var x := -88+8*cos(i*2.86)
		var end := -124+i*6.8
		var h := -48-45*absf(sin(i*1.44))
		curve([x,4,x-4,h*0.4,end-1,h*0.84,end,h, end+7,h*0.66,x+6,h*0.39,x+7,4],
			Color("93ae52") if i%2 else Color("c2c965"),1.6,DEEP)
	for i in 3:
		var tip := Vector2(-115+22*i,-121+i%2*21)
		line(Vector2(-86,4),tip,DEEP,3)
		var end := tip.lerp(Vector2(-86,4),0.21)
		line(tip,end,WOOD,11)
		line(tip,end,OAK,7)
		line(tip-Vector2(1,0),tip.lerp(end,0.36),EDGE,2)


func _paper_boat(node: Ink) -> void:
	node.oval(1,2,35,9,Color("2b574f80"))
	node.poly([-38,-23,-10,-14,38,-23,22,0,-19,2],Color("efb377"),2.5)
	node.poly([-19,-12,1,-44,21,-13],PAPER,2.4)
	node.poly([1,-44,21,-13,2,-9],Color("ffce7d"),1.8)
	node.poly([-38,-23,-19,2,22,0,38,-23,0,-10],PAPER,2.5)
	node.shape(Art.star(Vector2(-10,-21),5,5,0.52),RED,1.3,WOOD)
	node.line(Vector2(-19,-2),Vector2(18,-4),RED,2.5)
