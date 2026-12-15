extends "res://old_boat/ink.gd"

## 船板以 1280 × 800 为绘图范围。窗、船舷和甲板分层，均不包含人物或灯光。
const OAK := Color("ab6645")
const PINE := Color("e3a35e")
const LIGHT := Color("ffda88")
const PAINT := Color("297076")
const ROPE := Color("eab66d")
const GAP := Vector2(942,601)
var part: String


func _init(layer: String) -> void:
	part = layer


func _draw() -> void:
	match part:
		"deck": _deck()
		"stall": _stall_wall()
		"rail": _rail()
		"gap": _gap()
		"bow": _bow()


func _deck() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 337
	var top := 383.0
	var pitch := 48.0
	var palette := ["d1925a","dc9f67","d89659","e4a166","d59862","e7aa6f"]
	draw_rect(Rect2(0,top,1280,800-top),WOOD)
	for row in 8:
		var x := -50.0 - (row%3)*158
		while x < 1280:
			var w := random.randf_range(370,540)
			var r := Rect2(x,top,w-2,pitch-2)
			var timber := Color(palette[random.randi_range(0,palette.size()-1)])
			box(r,timber,5)
			line(Vector2(x+6,top+3),Vector2(r.end.x-8,top+3),timber.lightened(0.21),3)
			line(Vector2(x+5,r.end.y-3),r.end-Vector2(6,3),timber.darkened(0.16),4)
			for k in 6:
				var y := top+random.randf_range(9,pitch-12)
				var u := x+random.randf_range(10,w-126)
				var v := u+random.randf_range(27,112)
				arc_line([u,y,u+24,y-3,v-23,y+2,v,y],Color("82412840"),random.randf_range(1.0,2.2))
			if random.randf() < 0.58:
				oval(x+105,top+22,17,4,Color("9b513552"))
				oval(x+106,top+22,11,2,timber)
			for end in [x+12,r.end.x-12]:
				for y in [top+12,r.end.y-12]:
					oval(end,y,3,2.2,Color("7a4336"))
			x += w
		top += pitch
		pitch += 5.0
	draw_rect(Rect2(0,382,1280,48),Color("50233a46"))
	draw_rect(Rect2(0,430,1280,12),Color("50233a20"))


func _gap() -> void:
	draw_set_transform(GAP)
	poly([-107,-6,-72,-9,-45,-6,-33,-14,60,-15,98,-4,68,1,76,9,-51,13,-75,6],
		Color("281d2c"),3)
	line(Vector2(-55,15),Vector2(67,11),LIGHT,3)
	line(Vector2(-97,-4),Vector2(-70,-4),OAK,3)


func _timber(r: Rect2, c: Color) -> void:
	box(r,c,6,3)
	var flat := r.size.x > r.size.y
	var end := r.end-Vector2(8,8)
	var a := r.position+Vector2(6,6)
	line(a,Vector2(end.x,a.y) if flat else Vector2(a.x,end.y),c.lightened(0.32),3)
	line(end,Vector2(a.x,end.y) if flat else Vector2(end.x,a.y),c.darkened(0.28),4)
	for v in [0.13,0.44,0.75]:
		var b := r.position + r.size*Vector2(v,0.52) if flat else r.position + r.size*Vector2(0.55,v)
		line(b,b+Vector2(r.size.x*0.11,1) if flat else b+Vector2(1,r.size.y*0.13),c.darkened(0.19),2)


func _rail() -> void:
	_timber(Rect2(-8,331,1296,77),PAINT)
	_timber(Rect2(-8,322,1296,33),OAK)
	line(Vector2(0,361),Vector2(1280,361),LIGHT,3)
	for x in [85,353,928,1195]:
		_timber(Rect2(x-22,295,44,120),OAK)
		oval(x,296,22,8,PINE,3,WOOD)
		oval(x,296,13,4,OAK)
		for y in [310,317,324]:
			line(Vector2(x-20,y+2),Vector2(x+20,y-1),WOOD,10)
			line(Vector2(x-20,y+2),Vector2(x+20,y-1),ROPE,6)
	for x in [85,928]:
		arc_line([x,316,x+77,363,x+190,363,x+267,316],WOOD,12)
		arc_line([x,316,x+77,363,x+190,363,x+267,316],ROPE,7)


func _flags(a: Vector2,b: Vector2,drop: float,count: int) -> void:
	var middle := (a+b)*0.5+Vector2(0,drop)
	var rope := [a.x,a.y,middle.x,middle.y,middle.x,middle.y,b.x,b.y]
	arc_line(rope,WOOD,5)
	arc_line(rope,LIGHT,2)
	for i in count:
		var u := (i+1.0)/(count+1)
		var p := a.bezier_interpolate(middle,middle,b,u)
		var d := p.direction_to(a.bezier_interpolate(middle,middle,b,u+0.01))
		var col := Color(["df6852","ffe195","57ae9f"][i%3])
		shape(PackedVector2Array([p-d*14,p+d*14,p+Vector2(0,28)]),col,2,WOOD)
		oval(p.x,p.y+9,2.8,2.8,Color("fff5d4"))


func _porthole(p: Vector2,r: float) -> void:
	oval(p.x,p.y,r,r,PINE,3,WOOD)
	oval(p.x,p.y,r*0.76,r*0.76,Color("35687b"),3,WOOD)
	oval(p.x,p.y+3,r*0.66,r*0.56,Color("68b6bd"))
	line(p+Vector2(-0.36,0.16)*r,p+Vector2(0.05,-0.34)*r,Color("dcf7e2"),r*0.12)
	line(p+Vector2(-0.02,0.17)*r,p+Vector2(0.26,-0.16)*r,Color("dcf7e2"),r*0.07)
	for i in 8:
		var a := p+Vector2.from_angle(i*PI/4)*r*0.88
		oval(a.x,a.y,r*0.05,r*0.05,WOOD)


func _door() -> void:
	box(Rect2(-100,-314,200,317),Color("7f4435"),34,5)
	box(Rect2(-89,-302,178,296),PINE,26,3)
	box(Rect2(-80,-292,160,286),PAINT,22,5)
	for i in range(-2,3):
		var x := i*28
		line(Vector2(x,-283),Vector2(x,-19),Color("1e5057"),3)
		line(Vector2(x+3,-284),Vector2(x+3,-18),Color("498f86"),2)
		line(Vector2(x+9,-123+i*6),Vector2(x+9,-90+i*4),Color("205863"),2)
	_porthole(Vector2(0,-204),53)
	for y in [-93,-250]:
		box(Rect2(-91,y,41,14),Color("49515a"),4,2)
		oval(-61,y+7,3,3,LIGHT)
	oval(54,-117,13,20,WOOD)
	oval(54,-122,10,10,LIGHT,3,WOOD)
	draw_arc(Vector2(54,-107),12,0,TAU,28,WOOD,9,true)
	draw_arc(Vector2(54,-107),12,0,TAU,28,PINE,4,true)
	_timber(Rect2(-109,-15,219,26),PINE)


# 摊棚从岸上和船上看保持同样的条纹和麦芽标记。
func _awning() -> void:
	for x in [28,510]:
		_timber(Rect2(x,2,17,368),OAK)
		oval(x+9,2,12,10,PINE,2,WOOD)
		for y in [109,117,125]:
			line(Vector2(x-3,y),Vector2(x+20,y-2),WOOD,10)
			line(Vector2(x-3,y),Vector2(x+20,y-2),ROPE,6)
	for i in 9:
		var col := Color("dc6249") if i%2 == 0 else Color("fff0b9")
		var x := 17.0+58*i
		var a := 53.0+50*i
		poly([a,0,a+50,0,x+58,62,x,62],col,2.6)
		line(Vector2(a+5,6),Vector2(a+43,6),col.lightened(0.32),4)
		curve([x,61,x+16,61,x+42,61,x+58,61,x+63,107,x-5,107,x,61],col.darkened(0.07),2.6,WOOD)
		arc_line([x+6,75,x+14,91,x+46,91,x+52,75],col.lightened(0.34),3)
	var x := 278
	oval(x,54,52,43,PINE,3,WOOD)
	oval(x,52,45,36,Color("ffe09b"),2,WOOD)
	arc_line([x,73,x-1,49,x+5,46,x+13,38],WOOD,4)
	curve([279,63,263,64,254,53,254,43,271,44,280,49,279,63],Color("619461"),2,WOOD)
	curve([281,52,281,39,293,29,302,31,300,48,293,51,281,52],PAINT,2,WOOD)


func _crate() -> void:
	oval(1,4,81,16,Color("51253854"))
	poly([-70,-72,-56,-91,56,-91,70,-72,58,0,-58,0],Color("6d433b"),3)
	for k in 3:
		var x := -42.0+k*39
		poly([x-9,-68,x-19,-111-k*8,x+5,-117-k*8,x+16,-68],PINE,2.4)
		line(Vector2(x-10,-106-k*8),Vector2(x-4,-80),OAK,2)
	for y in [-71,-46,-21]:
		_timber(Rect2(-70,y,140,26),Color("bc7547"))
	for x in [-62,44]:
		_timber(Rect2(x,-74,18,80),PINE)
		for y in [-60,-9]:
			oval(x+9,y,3,3,WOOD)


func _stall_wall() -> void:
	for i in 8:
		_timber(Rect2(-8,i*52,359,54),Color("b46d47") if i%2 else Color("c88150"))
	_timber(Rect2(306,5,51,413),PAINT)
	_timber(Rect2(-12,-12,401,66),PAINT)
	_timber(Rect2(-9,45,379,27),PINE)
	poly([353,67,364,67,364,398,353,410],WOOD,2)
	draw_set_transform(Vector2(192,395))
	_door()
	draw_set_transform(Vector2.ZERO)
	_flags(Vector2(343,36),Vector2(475,54),66,3)
	_flags(Vector2(902,65),Vector2(1320,-18),126,8)
	draw_set_transform(Vector2(377,28))
	_awning()
	draw_set_transform(Vector2(1127,437),0,Vector2.ONE*0.82)
	_crate()
	draw_set_transform(Vector2(41,450),0,Vector2.ONE*0.76)
	_crate()
	draw_set_transform(Vector2.ZERO)
	poly([403,407,907,407,1015,472,470,475],Color("59353d30"),0)


func _bow() -> void:
	# 前景船舷，单独隐藏可检查脚底。
	for side in [0,1]:
		draw_set_transform(Vector2(1280*side,0),0,Vector2(1-2*side,1))
		poly([-8,389,26,388,139,812,-8,812],Color("793f36"),4)
		poly([-8,387,34,379,158,810,86,810],PINE,3.5)
		line(Vector2(30,394),Vector2(146,798),LIGHT,4)
		for y in [440,563,696]:
			oval(24+(y-440)*0.255,y,6,5,WOOD)
		oval(88,725,59,16,Color("41203845"))
		_timber(Rect2(43,551,72,180),OAK)
		oval(79,552,36,13,PINE,3,WOOD)
		oval(79,552,24,8,OAK)
		oval(79,552,18,5,PINE)
		for i in 4:
			var y := 578+i*12
			arc_line([44,y,53,y+8,106,y+8,114,y],WOOD,15)
			arc_line([44,y,53,y+8,106,y+8,114,y],ROPE,10)
			arc_line([46,y-2,56,y+6,104,y+6,112,y-2],LIGHT,2)
	draw_set_transform(Vector2.ZERO)
	oval(1145,723,88,28,Color("48233442"))
	for i in 4:
		var x := 1140+i*5
		var y := 711-i*8
		var loop := Art._oval(x,y,76-i*6,29-i*3)
		loop.append(loop[0])
		draw_polyline(loop,WOOD,14,true)
		draw_polyline(loop,ROPE,10,true)
		draw_polyline(loop,LIGHT,2,true)
