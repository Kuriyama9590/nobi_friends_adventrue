extends "res://old_boat/ink.gd"

## 羁绊卡背面。五枚小像沿星盘排开，中心是旧船罐灯里的星光。
const BRASS := Color("95532b")
const GOLD := Color("f4b955")
const LEMON := Color("ffedab")
const IVORY := Color("fff9d9")
const NAVY := Color("111837")
const JADE := Color("157575")
const PEARL := Color("b7eee3")
const AQUA := Color("1dd1be")
const GARNET := Color("f25163")
const AZURE := Color("55a5f6")
const AMETHYST := Color("bc70df")
const FRIENDS := ["Nobi","Bobo","Banban","Yesbi","Bibi"]
const STONES := [AZURE,GARNET,Color("97d061"),Color("ff932d"),AMETHYST]


func _portrait_center(i: int) -> Vector2:
	return Vector2.from_angle(-PI/2 + TAU*i/5)*91


func _ready() -> void:
	# 用训练场的正面部件做珐琅小像。Yesbi 的叶子与果实分层。
	for i in FRIENDS.size():
		var carrot: bool = FRIENDS[i] == "Yesbi"
		for part in ["fruit","face","leaves"] if carrot else ["fruit","face"]:
			var layer := Art.new()
			layer.part = part
			layer.set_hero(FRIENDS[i])
			layer.position = _portrait_center(i) + Vector2(0,1 if carrot else 2.5)
			layer.scale = Vector2.ONE*(0.139 if carrot else 0.144)
			if part == "leaves":
				layer.position.y -= 8
			add_child(layer)


func _draw() -> void:
	_velvet()
	_border()
	for v in [-1,1]:
		for h in [-1,1]:
			draw_set_transform(Vector2.ZERO,0,Vector2(h,v))
			_filigree()
		draw_set_transform(Vector2.ZERO,0,Vector2(1,v))
		_crown()
	draw_set_transform(Vector2.ZERO)
	_star_dial()


func _velvet() -> void:
	var face := Rect2(-154,-320,308,640)
	# 给圆角边框的抗锯齿留半个像素。
	box(face.grow(-0.5),BRASS,19,2,WOOD)
	box(face.grow(-3),GOLD,16,2,LEMON)
	box(face.grow(-7),JADE,13,2,BRASS)
	box(face.grow(-12),NAVY,10,1,LEMON)
	box(face.grow(-17),Color("232154"),7,1,PEARL)
	var palette := ["151734","322658","203563","164669","203563","322658","151734"]
	for i in 6:
		var y := -300+100*i
		var a := Color(palette[i])
		var b := Color(palette[i+1])
		draw_polygon([Vector2(-135,y),Vector2(135,y),Vector2(135,y+100),Vector2(-135,y+100)],[a,a,b,b])
	for x in range(-120,121,30):
		for y in range(-272,273,34):
			var p := Vector2(x,y)
			shape([p+Vector2(-15,0),p+Vector2(0,-17),p+Vector2(15,0),p+Vector2(0,17)],
				Color("a578d308"),0.8,Color("84cadb38"))
			shape(Art.star(p,3.6,4,0.3),Color("acdfdf65"),0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 517
	for i in 312:
		var p := Vector2(rng.randf_range(-132,132),rng.randf_range(-294,294))
		draw_circle(p,rng.randf_range(0.38,1.1),Color("ffe8ba99"),true,-1,true)


func _border() -> void:
	for s in [-1,1]:
		for y in range(-285,286,10):
			oval(s*144,y,1.2,2.5,GOLD)
		for x in range(-120,121,10):
			oval(x,s*310,2.1,1.2,GOLD)
		for y in [-212,-92,0,92,212]:
			var x: int = 144*s
			poly([x,y-29,x+7,y,x,y+29,x-7,y],NAVY,1.6,GOLD)
			_gem(x,y,5.4,AQUA if y else GARNET)
		for x in [-70,0,70]:
			var y: int = 310*s
			poly([x-28,y,x,y-7,x+28,y,x,y+7],NAVY,1.4,GOLD)
			_gem(x,y,4.7,GARNET if x else AQUA)


func _wire(path: Array, w := 3.8) -> void:
	arc_line(path,BRASS,w+1.8)
	arc_line(path,GOLD,w)
	arc_line(path,LEMON,w*0.38)


func _gem(x: float, y: float, r: float, c: Color) -> void:
	var p := Vector2(x,y)
	var a := Vector2(r,0)
	var b := Vector2(0,1.28*r)
	var q := p-Vector2(r*0.23,r*0.28)
	shape([p-b,p+a,p+b,p-a],c.darkened(0.58),3.4,BRASS)
	shape([p-a,p-b,q],c.lightened(0.65),0)
	shape([q,p-b,p+a],c,0)
	shape([q,p+a,p+b],c.darkened(0.19),0)
	draw_polyline([p-b,p+a,p+b,p-a,p-b],LEMON,1.35,true)
	oval(q.x,q.y,r*0.18,r*0.25,IVORY)


func _petal(x: float,y: float,dx: float,dy: float,c: Color) -> void:
	var p := Vector2(x,y)
	var d := Vector2(dx,dy)
	var n := d.orthogonal()*0.34
	var mid := p+d*0.5
	var path := PackedVector2Array()
	for i in 13:
		path.append(p.bezier_interpolate(mid+n,mid+n,p+d,i/12.0))
	for i in range(1,12):
		path.append((p+d).bezier_interpolate(mid-n,mid-n,p,i/12.0))
	shape(path,c,1.25,BRASS)
	line(p,p+d*0.72,JADE if c == PEARL else BRASS,1.1)


func _spark(x: float,y: float,r: float,c := LEMON) -> void:
	shape(Art.star(Vector2(x,y),r,4,0.31),c,0)
	oval(x,y,r*0.19,r*0.19,IVORY)


func _filigree() -> void:
	# 每一角的长藤从镶宝石的端点盘回中央。细枝、叶脉和珍珠分三层。
	_wire([132,291, 76,301,29,262,61,239, 79,227,98,250,83,258, 76,262,68,251,77,249])
	_wire([130,291, 130,256,91,248,104,220, 114,201,135,220,123,228, 118,232,112,227,116,223],2.4)
	_wire([131,292, 95,294,77,266,94,252, 119,235,138,275,116,276, 108,277,105,265,114,267],2.65)
	arc_line([129,295,97,314,56,278,45,257,32,230,66,215,78,220],PEARL,1.4)
	_arc_beads([129,286, 109,235,45,217,42,262],1.7)
	_petal(72,287,-20,-3,GOLD)
	_petal(64,281,-6,-18,PEARL)
	_petal(91,277,-14,-11,GOLD)
	_petal(108,246,-17,-12,PEARL)
	_petal(92,224,-13,7,GOLD)
	_spark(78,251,5)
	_spark(121,247,7)
	_spark(36,278,6)
	# 两股卷草之间留出一小片星空。
	_wire([35,209, 85,222,119,197,119,160, 119,127,75,131,82,153,
		87,171,111,161,101,150,98,147,91,149,93,153],3)
	_wire([129,36, 128,96,50,113,67,169, 78,201,110,184,102,172],3.1)
	arc_line([127,74,147,123,93,102,110,81],PEARL,1.8)
	arc_line([124,212,94,189,143,181,126,131],PEARL,1.6)
	_arc_beads([49,208,93,204,118,184,116,151],1.5)
	_petal(119,169,11,-19,GOLD)
	_petal(70,169,-18,-16,PEARL)
	_petal(77,180,-20,-5,GOLD)
	_petal(100,105,21,2,PEARL)
	_petal(88,112,-4,-15,GOLD)
	_petal(85,120,19,4,GOLD)
	_gem(98,153,6.5,AQUA)
	_gem(128,115,5.6,AMETHYST)
	_spark(46,131,6.2)
	_spark(119,191,7)
	_spark(65,109,5,PEARL)
	_spark(120,65,5)
	var pin := Vector2(133,297)
	shape(Art.star(pin,18,8,0.58),GOLD,1.4,BRASS)
	oval(pin.x,pin.y,11,11,NAVY,1.5,LEMON)
	_gem(pin.x,pin.y,7.5,GARNET)


func _arc_beads(path: Array, radius: float) -> void:
	var points := Art._curve(path)
	for p in points:
		oval(p.x,p.y,radius,radius,LEMON)


func _crown() -> void:
	# 镂空的水滴冠，蓝绿珐琅沿着金丝的方向展开。
	curve([0,293, -8,251,-39,218,-65,207, -31,172,-16,151,0,103,
		16,151,31,172,65,207, 39,218,8,251,0,293],Color("173354"),4,BRASS)
	for s in [-1,1]:
		_wire([0,293,8*s,251,39*s,218,65*s,207,31*s,172,16*s,151,0,103],2.9)
		_wire([0,114, 2*s,146,64*s,193,25*s,208, 6*s,217,2*s,190,16*s,189,
			23*s,188,25*s,199,19*s,199],2.7)
		_wire([0,262, 8*s,241,48*s,213,28*s,221, 17*s,226,13*s,241,24*s,239],2)
		_arc_beads([0,271,18*s,223,58*s,211,83*s,211],1.5)
		_petal(0,175,12*s,-16,PEARL)
		_petal(0,190,18*s,-15,GOLD)
		_petal(26*s,202,9*s,-17,PEARL)
		_petal(0,241,8*s,-19,PEARL)
		_spark(24*s,261,5.6)
		_spark(43*s,146,3.7)
		_gem(47*s,207,5.7,GARNET)
	shape(Art.star(Vector2(0,210),24,8,0.44),GOLD,1.5,BRASS)
	_gem(0,211,13,AQUA)
	_gem(0,146,6,AZURE)
	_gem(0,289,9,AQUA)


func _star_dial() -> void:
	oval(0,0,124,124,NAVY,3,BRASS)
	oval(0,0,122,122,Color("153e54"),2,LEMON)
	for i in 90:
		var d := Vector2.from_angle(TAU*i/90)
		line(d*113,d*(120 if i%3==0 else 116.5),LEMON if i%3==0 else GOLD,1.4)
	oval(0,0,111,111,NAVY,2,GOLD)
	for i in 5:
		var a := -PI/2+TAU*(i+0.5)/5
		draw_set_transform(Vector2.ZERO,a+PI/2)
		curve([0,-111,-16,-91,-29,-70,-56,-67,-42,-48,-15,-63,0,-36,
			15,-63,42,-48,56,-67,29,-70,16,-91,0,-111],JADE,1.7,GOLD)
		for s in [-1,1]:
			_wire([0,-106,13*s,-86,37*s,-61,13*s,-65,6*s,-66,8*s,-75,15*s,-73],1.8)
			_petal(13*s,-77,11*s,-14,PEARL)
		_gem(0,-84,7,STONES[i])
		_spark(0,-66,4)
	draw_set_transform(Vector2.ZERO)
	oval(0,0,65,65,Color("291f4c"),3.7,GOLD)
	oval(0,0,60,60,NAVY,1.2,PEARL)
	for i in 5:
		var p := _portrait_center(i)
		oval(p.x,p.y,22,22,BRASS,1.4,LEMON)
		oval(p.x,p.y,20,20,NAVY,1.5,GOLD)
		oval(p.x,p.y,17.6,17.6,STONES[i].lightened(0.54),1.4,LEMON)
		for j in 8:
			var q := p+Vector2.from_angle(TAU*j/8)*20
			oval(q.x,q.y,1.65,1.65,LEMON)
	for i in 32:
		var d := Vector2.from_angle(i*TAU/32)
		line(d*51,d*(59 if i%2==0 else 55),LEMON,1.2)
	for s in [-1,1]:
		_gem(126*s,0,8.7,AQUA)
		_gem(0,123*s,8.1,GARNET)
	_wick()


func _wick() -> void:
	for i in 14:
		var r := 53-i*2.65
		oval(0,2,r,r,Color("ffb13220"))
	shape(Art.star(Vector2.ZERO,48,5,0.56),Color("d16a24"),2.6,BRASS)
	shape(Art.star(Vector2.ZERO,45,5,0.54),GOLD,2.3,LEMON)
	shape(Art.star(Vector2.ZERO,40,5,0.5),Color("ffe16f"),0)
	for s in [-1,1]:
		oval(9*s,0,2.8,4.1,WOOD)
		oval(9*s-0.5,-1.7,0.9,1.1,IVORY)
		oval(15*s,5,4.8,2.5,Color("fc956a"))
		_spark(30*s,-26,7)
		_spark(42*s,9,5)
	arc_line([-4,4, -3,10,3,10,4,4],WOOD,2)
	_spark(0,31,7)
	_spark(-5,-19,4,IVORY)
