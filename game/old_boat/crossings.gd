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
var windows := false:
	set(value):
		windows = value
		if _boat: _boat.queue_redraw()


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
			for x in [-468,0,468]:
				_wheels.append(_layer(Vector2(x,_arch(x)-120),_wheel))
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


# 可走宽度包含两端的桥台。石台托住木梁，最后几块铺石逐渐收进岸上的土路。
func _landings(north: bool) -> void:
	var r := 115.0 if north else 100.0
	var start := 480.0 if north else 504.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 578 if north else 138
	for side: int in [-1,1]:
		draw_set_transform(Vector2(start*side,0),0,Vector2(side,1))
		# 台基伸入浅水，背面留出栏杆的脚座。
		var wall := 76.0 if north else 51.0
		oval(32,r+wall*0.68,113,21,Color("23353144"))
		for row in 3:
			var h := wall/3
			for j in 3:
				var x := -45+j*42+(row%2)*9
				var y := r+row*h-(j*row*3)
				box(Rect2(x,y,43,h+1),Color("887562") if (row+j)%2 else Color("746558"),4,1,DEEP)
				draw_line(Vector2(x+4,y+3),Vector2(x+35,y+3),Color("d9c495a4"),2,true)
		# 砂土盖住最外侧的铺石，桥面到两岸都能沿直线走过。
		draw_polygon([Vector2(-14,-r-8),Vector2(75,-r),Vector2(209,-35),Vector2(214,42),
			Vector2(73,r+8),Vector2(-14,r+10)],
			[Color("746452"),Color("b89874d4"),Color("cdad7700"),Color("e0bd8300"),Color("9f825cd2"),Color("6a5749")])
		for row in range(-4,5):
			var h := r/4.4
			var y := row*h
			var end := 4-floori(absi(row)*0.5)
			for j in end:
				var x := j*39-10+9*(row%2)
				var rise := rng.randf_range(-1,1)
				var color := Color("988572").lerp(Color("c9b38c"),rng.randf())
				var fade := 1.0-0.13*j-0.12*maxf(0,j-1)
				box(Rect2(x,y-h/2+rise,40,h+1),Color(color,fade),4,1,Color("534b4177"))
				draw_line(Vector2(x+3,y-h/2+2),Vector2(x+35,y-h/2+2+rise),Color("fff2c271"),1.8,true)
		for edge: int in [-1,1]:
			for i in 3:
				var p := Vector2(4+i*35,edge*(r+4-i*i*4))
				box(Rect2(p.x-18,p.y-2,36,18),Color("6c625a"),4,1,DEEP)
				box(Rect2(p.x-18,p.y-9,36,15),Color("bdad90"),4,1,Color("6e6053"))
				draw_line(p+Vector2(-13,-7),p+Vector2(11,-7),Color("ffe3a4"),2,true)
			for i in 14:
				var x := rng.randf_range(74,169)
				var y := edge*(r+33-0.45*(x-66)+rng.randf_range(-16,12))
				oval(x,y,6,3,Color("39312763"))
				if i%3 == 0:
					oval(x-1,y-2,5,3,Color("ae9d79"))
				else:
					poly([x-4,y,x-10,y-10,x,y-4,x+2,y-18,x+4,y-6,x+10,y-10,x+5,y],Color("778744"),0)
		draw_set_transform(Vector2.ZERO)


func _shadow(y: float) -> void:
	# 靠梁的暗带沿水面渐淡，透出原来的波纹与倒影。
	for i in 6:
		oval(8,y-84-i*3,495-i*9,139-i*11,Color("132e411e"))
	for i in 24:
		var p := Vector2(412*sin(i*3.1),y+sin(i*1.5)*18+9)
		draw_line(p,p+Vector2(10+i%7*6,0),Color("dfefdd50") if i%3 == 0 else Color("193d515c"),1.5,true)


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


# 木桥的离地高度画在侧梁上，脚底始终落在可走的 230 宽桥面内。
func _arch(x: float) -> float:
	return -116.0-17.0*(1.0-x*x/(480*480))


func _north() -> void:
	_shadow(177)
	_landings(true)
	# 两座石墩托三跨拱梁。水线下的暗边和墩脚的水花留在桥身下方。
	for x: int in [-168,168]:
		oval(x,200,61,14,Color("172e4389"))
		for row in 3:
			for j in 3:
				var p := Vector2(x-46+29*j+row%2*5,150+row*17)
				box(Rect2(p,Vector2(30,19)),Color("82796d") if (row+j)%2 else Color("a99477"),3,1,DEEP)
				draw_line(p+Vector2(4,3),p+Vector2(25,3),Color("d7c99d"),2,true)
		box(Rect2(x-52,145,104,19),Color("62544a"),3,2,WOOD)
		draw_line(Vector2(x-50,160),Vector2(x+50,160),Color("bc956c"),3,true)
		arc_line([x-55,202,x-21,196,x-9,208,x+19,202],FOAM,2)
		draw_line(Vector2(x+25,200),Vector2(x+60,201),FOAM,2,true)
	for start: int in [-480,-168,168]:
		var end := start+(336 if start == -168 else 312)
		var arc := [start,183,start+52,111,end-52,111,end,183]
		curve(arc+[end,164,end,137,end,112,start,108,start,108,start,112],Color("553b34"),2,WOOD)
		arc_line(arc,Color("352e2b"),13)
		arc_line(arc,Color("996344"),9)
		arc_line(arc,Color("e3ab69"),3)
		for j in [0,1]:
			var x := start+21 if j==0 else end-21
			poly([x-5,127,x+5,127,x+5,158,x-5,158],Color("925935"),1.5)
	# 同一排的木板随拱背轻抬。深色边梁与扶手投影把脚下常走的浅色部分围起来。
	for i in 30:
		var x := i*32-480
		var a := _arch(x)
		var b := _arch(x+32)
		var toned := Color("ad754c").lerp(Color("cb9f6a"),0.48+0.31*sin(i*5.2))
		poly([x,a,x+32,b,x+32,118,x,118],toned,1.8,Color("6d4833"))
		draw_line(Vector2(x+2,a+3),Vector2(x+2,114),Color("ffdaa67c"),1.8,true)
		for y in [a+15,104]: _peg(x+16,y)
		if i%4 == 1:
			oval(x+16,58*cos(i),3,9,Color("a164435c"),1.2,Color("805639"))
	poly([-482,115,482,115,482,130,-482,130],Color("74412e"),2)
	draw_line(Vector2(-480,118),Vector2(480,118),Color("cd8d50"),3,true)
	_balustrade(false)
	# 风车之间的细绳自然垂下，留出河面背景。
	for start: int in [-468,0]:
		var a := _arch(start)-110
		var b := _arch(start+468)-110
		var chord := [start,a,start+146,a+53,start+308,b+53,start+468,b]
		arc_line(chord,WOOD,3)
		arc_line(chord,PAPER,1.3)
		var cord := Art._curve(chord)
		for j in range(1,12,2):
			draw_set_transform(cord[j],(cord[j+1]-cord[j-1]).angle())
			poly([-14,1,14,1,2,27],FLAGS[(j+int(start==0))%5],1.6)
			draw_line(Vector2(-10,6),Vector2(10,6),PAPER,2,true)
		draw_set_transform(Vector2.ZERO)


func _balustrade(front: bool) -> void:
	var h := 18 if front else 51
	for i in 8:
		var x := -468+i*117
		var left := Vector2(x,(119 if front else _arch(x))-h)
		var right := Vector2(x+117,(119 if front else _arch(x+117))-h)
		if not front:
			var a := left+Vector2(0,h)
			var b := right+Vector2(0,h)
			var cast := Vector2(34,25)
			draw_line(a+cast,b+cast,Color("3e342661"),10,true)
			for j in 4:
				var p := a.lerp(b,j/4.0)
				draw_line(p,p+cast,Color("372b2755"),12 if j==0 else 6,true)
				if j!=0: _rail(p-Vector2(0,48),p,7,OAK)
			_rail(a-Vector2(0,9),b-Vector2(0,9),9,GOLD)
		_rail(left,right,10,Color("a45036"))
	for i in 9:
		var x := -468+i*117
		var base := 124.0 if front else _arch(x)+5
		var high := i%4 == 0 and not front
		_post(x,base,128 if high else h+16,10,OAK)
		if high:
			oval(x,base-74,14,13,TEAL,2,WOOD)
			shape(Art.star(Vector2(x,base-74),9,5,0.54),EDGE,1.3,WOOD)


func _rail(a: Vector2,b: Vector2,w: float,paint: Color) -> void:
	draw_line(a,b,WOOD,w+4,true)
	draw_line(a,b,paint,w,true)
	var rim := (b-a).orthogonal().normalized()*(w*0.35)
	draw_line(a+rim,b+rim,EDGE,1.7,true)


func _wheel(node: Ink) -> void:
	for i in 4:
		node.draw_set_transform(Vector2.ZERO,PI*0.5*i)
		node.poly([0,0,-24,-29,4,-34,10,-19],FLAGS[i],2)
		node.poly([0,0,4,-34,10,-19],PAPER,1.6)
		node.line(Vector2(-17,-26),Vector2(-4,-28),PAPER,1.6)
	node.oval(0,0,6,6,GOLD,2,WOOD)
	node.oval(-1,-2,2,2,PAPER)


func _south() -> void:
	_shadow(149)
	_landings(false)
	# 两端由石台承重，六条系在横梁上的平底船都留在河道内。
	for j in 6:
		var x := -355+142*j
		oval(x+6,135,53,25,Color("16354267"))
		for side: int in [-1,1]:
			draw_set_transform(Vector2(x,0),0,Vector2(0.82,0.95*side))
			curve([-66,90,-54,122,-60,137,-9,161, -1,164,4,162,9,161,
				60,137,54,122,66,90],Color("336874"),3,DEEP)
			curve([-66,90,-54,117,-60,127,-7,144, 1,147,5,145,9,144,
				60,127,54,117,66,90],TEAL,3,DEEP)
			arc_line([-55,120,-28,132,-9,137,0,139, 15,135,36,131,55,120],PAPER,4)
			box(Rect2(-6,111,12,51),GOLD,4,2)
			arc_line([-23,163,3,172,10,162,29,163],FOAM,2)
		draw_set_transform(Vector2.ZERO)
	for side: int in [-1,1]:
		_rail(Vector2(-504,102*side),Vector2(504,102*side),14,OAK)
	draw_rect(Rect2(-504,-102,1008,204),Color("553e30"))
	for i in 28:
		var x := 36*i-504
		var y := 102+1.8*cos(i*4.1)
		var c := Color("ad7b52").lerp(Color("cfa273"),0.46+0.38*sin(i*4.3))
		poly([x,-y,x+35,-y+1,x+36,y-2,x+1,y],c,1.8,Color("704736"))
		draw_line(Vector2(x+3,-y+3),Vector2(x+4,y-5),Color("fbe1a08c"),2,true)
		for n in 2:
			var p := Vector2(x+9+12*fposmod(i+n*5.3,1.4),-56+n*60+15*sin(i+n))
			draw_line(p,p+Vector2(0.8,20+sin(n+i)*15),Color("7a4c3c81"),1.7,true)
		for side: int in [-1,1]:
			_peg(x+18,side*85)
	for i in 7:
		var x := -486+162*i
		for side: int in [-1,1]:
			for j in 3:
				var p := Vector2(x-8+8*j,side*74)
				line(p,p+Vector2(-2,side*33),WOOD,8)
				line(p,p+Vector2(-2,side*33),EDGE,4)
	_lifeline(false)


func _lifeline(front: bool) -> void:
	var y := 85 if front else -143
	for i in 6:
		var x := -486+162*i
		var rope := [x,y,x+38,y+23,x+118,y+26,x+162,y]
		if not front:
			arc_line([x+22,-78,x+70,-87,x+126,-85,x+184,-78],Color("31282056"),5)
			draw_line(Vector2(x,-98),Vector2(x+22,-78),Color("31282056"),13,true)
		arc_line(rope,WOOD,7)
		arc_line(rope,EDGE,3.5)
		if not front and i%2 == 0:
			var p := Vector2(x+81,y+23)
			oval(p.x,p.y,18,18,RED,2,WOOD)
			for j in 4:
				var a := j*PI*0.5+0.41
				draw_arc(p,14,a,a+0.65,8,PAPER,8,true)
			oval(p.x,p.y,9,9,Color("437c80"),2,WOOD)
	for i in 7:
		_post(-486+162*i,108 if front else -97,34 if front else 60,10,OAK)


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
	if windows:
		for i in 3:
			var x := (i-1)*14
			var y := -7-absf(x)*0.12
			var tint: Color = [Color("ffc332"),Color("217dce"),Color("e54830")][i]
			node.oval(x,y,8,8,Color(tint,0.25))
			node.oval(x,y,4.9,4.9,tint,1.4,WOOD)
			node.oval(x-1.5,y-1.6,1.7,1.4,PAPER)
