extends "res://old_boat/ink.gd"

## 河道小径的独立景物。原点在树根、物件底部或野餐布中央，方便与伙伴按脚底排序。
const Props = preload("res://old_boat/props.gd")
const BARK := Color("985939")
const OAK := Color("c77a46")
const GOLD := Color("e9a866")
const LIGHT := Color("ffdb94")
const ROPE := Color("f5c576")
const RED := Color("d45039")
const PAPER := Color("fff1cb")
const DEEP := Color("304745")
const MOSS := Color("658246")
const SAGE := Color("91ac51")
const BUD := Color("cbcf65")
const SNOW := Color("fff6e0")
var kind: String


func _init(item := "tree") -> void:
	kind = item


func _ready() -> void:
	# 近看时仍和船上的信、春饼、提手使用同一份原画。
	match kind:
		"tree": _place("letter",Vector2(74,-106),0.45,0.13)
		"picnic":
			_place("cake",Vector2(28,5),0.55,-0.11)
			_place("cake",Vector2(40,-3),0.54,0.05)
		"basket": _place("cord",Vector2(-17,-26),0.48,-0.09)


func _place(item: String, at: Vector2, factor: float, tilt: float) -> void:
	var prop := Props.new(item)
	prop.position = at
	prop.scale = Vector2.ONE * factor
	prop.rotation = tilt
	add_child(prop)


func _draw() -> void:
	match kind:
		"tree": _tree()
		"fir": _fir()
		"bush": _bush()
		"rock": _rock()
		"sign": _signpost()
		"picnic": _picnic()
		"rod": _fishing()
		"basket": _crate()


func _shadow(rx: float, ry: float) -> void:
	oval(rx*0.11,-4,rx,ry,Color("34433534"))
	oval(0,-2,rx*0.71,ry*0.68,Color("42333839"))


func _leaf(at: Vector2, angle: float, size: float, fill: Color) -> void:
	draw_set_transform(at,angle,Vector2.ONE*size)
	curve([0,0,-8,-4,-7,-12,1,-18, 6,-11,8,-4,0,0],fill,1.5,DEEP)
	line(Vector2(0,-1),Vector2(0,-9),Color("f7eaa2"),1.3)
	draw_set_transform(Vector2.ZERO)


func _sprig(p: Vector2, size: float) -> void:
	_leaf(p,-0.97,size*0.82,SAGE)
	_leaf(p,0.89,size*0.92,BUD)
	_leaf(p,-0.12,size,Color("b1c75a"))


func _tree() -> void:
	_shadow(99,30)
	# 老干分成三股。深色背光面沿树根弯到右边。
	curve([-60,1,-44,-13,-21,-22,-30,-73, -40,-120,-89,-115,-98,-191,
		-77,-154,-67,-152,-44,-145, -62,-175,-27,-213,-47,-251,
		-6,-228,-36,-180,-9,-161, 8,-172,21,-197,20,-249,
		50,-216,24,-178,22,-159, 60,-161,80,-169,86,-213,
		108,-159,65,-142,39,-123, 15,-101,3,-46,47,-13,
		71,-2,64,8,22,-3, 16,7,13,14,4,9, -17,-9,-38,10,-60,1],BARK,4,WOOD)
	curve([-54,0,-14,-26,-15,-78,-50,-120, -12,-92,-41,-147,-31,-174,
		-8,-114,31,-164,67,-156, 14,-123,2,-141,0,-81,
		4,-33,-9,-36,10,5, -21,-14,-33,4,-54,0],OAK,0)
	for path in [[-43,-9,-19,-20,-26,-42,-24,-50],[-11,-27,-9,-15,-4,-7,3,3],
			[21,-88,11,-54,22,-25,41,-10],[-53,-137,-34,-127,-34,-119,-23,-114],
			[6,-108,9,-122,17,-127,37,-140],[-12,-146,-9,-131,-5,-128,-5,-120]]:
		arc_line(path,Color("754031"),2.6)
	arc_line([-42,-7,-8,-26,-34,-82,-30,-90],GOLD,3.5)
	arc_line([10,-101,10,-124,27,-128,49,-145],GOLD,3)
	arc_line([15,-59,20,-27,45,-22,46,-14],Color("5b38404f"),5)
	arc_line([-55,-149,-28,-125,-43,-126,-24,-118],Color("e9ab688e"),3)
	arc_line([14,-35,8,-44,8,-24,16,-17],Color("d896585e"),2)
	for p in [Vector2(-14,-115),Vector2(-10,-111),Vector2(-17,-33),Vector2(26,-18),Vector2(12,-81)]:
		line(p,p+Vector2(1,4),Color("fce0958e"),1.9)
	# 树洞下缘留一圈浅色年轮。
	curve([-24,-54,-29,-93,-4,-106,6,-88, 21,-65,-6,-32,-24,-54],GOLD,2.6,WOOD)
	curve([-19,-60,-23,-91,-4,-97,2,-84, 11,-67,-9,-47,-19,-60],Color("432b32"),2.2,WOOD)
	arc_line([-16,-59,-11,-62,-5,-62,-1,-64],BARK,3)
	_sprig(Vector2(-38,-3),1.16)
	_sprig(Vector2(35,1),0.88)
	# 萌芽的细枝沿树冠两侧垂下，给信留出空隙。
	for strand in [[-112,-182,76],[-91,-169,92],[-67,-179,59],[50,-184,50],[97,-190,70],[117,-197,93]]:
		var base := Vector2(strand[0],strand[1])
		var h: int = strand[2]
		var path := Art._curve([0,0,10,20,-13,h-18,-6,h],base)
		draw_polyline(path,MOSS,2,true)
		for k in range(2,13,2):
			_leaf(path[k],2.45 if k%4 else -2.65,0.84,BUD if k%4 else SAGE)
	arc_line([67,-158,66,-138,75,-130,75,-118],WOOD,4)
	arc_line([67,-158,66,-138,75,-130,75,-118],ROPE,2)
	poly([70,-135,60,-122,69,-125,77,-132,86,-122,85,-134,75,-139],RED,1.6)
	oval(73,-134,5,4,RED,1.5,WOOD)
	for crown in [[-72,-200,1.03,0.03],[62,-220,-1.13,0.17],[-17,-245,1.16,-0.08],
			[-33,-202,-0.76,-0.16],[38,-196,0.73,0.09]]:
		draw_set_transform(Vector2(crown[0],crown[1]),crown[3],Vector2(crown[2],absf(crown[2])))
		_crown()
	draw_set_transform(Vector2.ZERO)
	_sprig(Vector2(-45,-269),1.25)
	_sprig(Vector2(72,-239),1.08)
	_leaf(Vector2(-99,-220),-0.85,1.08,BUD)
	_leaf(Vector2(-95,-222),0.2,1.36,SAGE)
	_leaf(Vector2(37,-214),0.9,0.92,BUD)


func _crown() -> void:
	curve([-55,18,-69,-2,-49,-17,-39,-17, -36,-31,-22,-35,-9,-31,
		1,-47,30,-37,30,-23, 47,-26,55,-14,51,-6, 72,8,55,30,39,25,
		32,45,14,39,9,33, 1,47,-26,44,-26,29, -42,38,-54,29,-55,18],MOSS,2.6,DEEP)
	curve([-56,6,-58,-12,-40,-16,-37,-14, -32,-29,-21,-33,-8,-28,
		2,-45,32,-31,28,-19, 44,-24,56,-8,44,6, 35,24,19,16,13,12,
		4,29,-18,21,-21,9, -28,23,-52,19,-56,6],SAGE,0)
	curve([-46,-8,-24,-14,-38,-29,-8,-24, 0,-38,23,-35,24,-21,
		6,-28,7,-3,-10,-14, -19,-2,-34,-10,-46,-8],BUD,0)
	for p in [Vector2(-35,2),Vector2(-11,9),Vector2(9,-5),Vector2(38,0)]:
		line(p-Vector2(4,3),p,BUD,2.5)
		line(p,p+Vector2(4,-4),BUD,2.5)
	for p in [Vector2(-44,19),Vector2(-33,22),Vector2(-5,30),Vector2(24,22),Vector2(35,18)]:
		arc_line([p.x-4,p.y,p.x-1,p.y+1,p.x-1,p.y+6,p.x+4,p.y-1],Color("445b395e"),2.2)
	for p in [Vector2(-27,-15),Vector2(-17,-18),Vector2(13,-27),Vector2(-48,11)]:
		oval(p.x,p.y,3,2,Color("f4e689"))


func _fir() -> void:
	_shadow(64,19)
	poly([-11,-92,11,-89,15,-7,25,0,8,-2,2,5,-19,-1,-10,-20],BARK,3)
	arc_line([-4,-47,-5,-24,-2,-8,-10,-5],GOLD,2.4)
	for tier in 4:
		var s := 1.0 - tier * 0.15
		draw_set_transform(Vector2(3*sin(tier*3.8),-32-tier*48),0,Vector2(s,1.0-0.085*tier))
		var base := Color("34635c").lerp(Color("679359"),tier/4.0)
		curve([0,-90,-13,-63,-41,-39,-76,-23, -74,-16,-64,-17,-57,-16,
			-55,-13,-62,-7,-67,-4, -56,1,-35,-7,-32,-9, -32,-4,-32,-1,-36,5,
			-26,4,-16,1,-11,-5, -12,0,-11,4,-8,9, 3,6,10,0,14,-4,
			19,-2,22,3,22,6, 31,3,38,-5,39,-10, 46,-2,59,0,68,-4,
			58,-12,56,-14,56,-18, 63,-16,70,-15,75,-20, 45,-36,21,-51,0,-90],base,2.7,DEEP)
		curve([-65,-21,-55,-29,-20,-53,0,-88, -1,-50,27,-29,51,-20,
			36,-16,24,-23,20,-27, 18,-20,10,-15,-2,-13, 1,-21,-6,-23,-8,-23,
			-10,-18,-30,-13,-43,-14, -36,-19,-34,-22,-34,-25],base.lightened(0.18),0)
		for x in [-43,-21,2,22,40]:
			line(Vector2(x,-21),Vector2(x+x*0.24-4,-14),Color("add080"),2)
			line(Vector2(x+3,-24),Vector2(x+x*0.12+5,-20),Color("add080"),1.6)
			line(Vector2(x-1,-12),Vector2(x+x*0.11-3,-8),Color("253b414f"),2.2)
		if tier == 0 or tier == 2:
			draw_set_transform(Vector2(-29+tier*11,-57-tier*48),0,Vector2(s,0.86))
			curve([-26,4,-24,-3,-15,1,-10,-6, -2,-13,14,-10,16,-6,
				22,-6,27,-3,28,3, 15,0,13,12,3,5, -4,11,-18,3,-26,4],SNOW,1.8,DEEP)
	draw_set_transform(Vector2.ZERO)
	curve([-23,-204,-18,-211,-12,-217,-7,-237, -5,-246,2,-246,6,-236,
		11,-218,15,-213,23,-208, 18,-205,12,-208,10,-206, 9,-199,1,-196,-4,-203,
		-9,-201,-13,-205,-23,-204],SNOW,2.1,DEEP)
	arc_line([1,-237,6,-227,4,-218,12,-212],Color("cddcc9"),3.2)
	oval(30,-97,10,3.8,SNOW,1.5,DEEP)
	oval(44,-94,3,2.3,SNOW)


func _bush() -> void:
	_shadow(49,14)
	draw_set_transform(Vector2(0,-30),0,Vector2(0.82,0.73))
	_crown()
	draw_set_transform(Vector2.ZERO)
	for p in [Vector2(-32,-2),Vector2(24,-36),Vector2(-13,-48),Vector2(10,2)]:
		_sprig(p,1)
	for p in [Vector2(-15,-24),Vector2(26,-13),Vector2(-7,-17)]:
		oval(p.x,p.y,4,4,Color("ffd16c"),1.6,WOOD)
		oval(p.x-1,p.y-1,1.5,1.5,SNOW)


func _rock() -> void:
	_shadow(51,15)
	for block in [[-12,-5,1.0],[29,-1,0.58],[-39,4,0.37]]:
		draw_set_transform(Vector2(block[0],block[1]),0,Vector2.ONE*block[2])
		poly([-32,-28,-20,-44,0,-50,22,-45,34,-26,33,-7,10,3,-23,0,-36,-9],Color("756967"),2.8,DEEP)
		poly([-30,-28,-12,-23,7,-23,9,1,-22,-2,-34,-10],Color("ac9180"),0)
		poly([-30,-30,-20,-43,0,-48,21,-44,28,-35,5,-25,-13,-25],Color("e1bb92"),0)
		line(Vector2(-28,-29),Vector2(-15,-26),PAPER,2.2)
		poly([7,-23,20,-31,17,-19,12,-15,11,-9],Color("867d74"),0)
		curve([-28,-35,-28,-49,-17,-48,-11,-48, -9,-58,4,-56,9,-51,
			20,-53,32,-45,28,-36, 24,-31,13,-38,9,-31, 0,-26,0,-39,-7,-36,
			-11,-27,-16,-40,-28,-35],MOSS,2,DEEP)
		arc_line([-20,-43,-16,-45,-9,-40,-5,-46, 1,-52,2,-46,10,-46],BUD,4)
		oval(19,-22,4,3,SAGE)
		oval(25,-18,2,1.6,BUD)
	draw_set_transform(Vector2.ZERO)
	_sprig(Vector2(12,3),0.92)


func _signpost() -> void:
	_shadow(41,12)
	poly([-11,-110,5,-115,9,-1,-7,3],OAK,2.6)
	line(Vector2(-5,-31),Vector2(-3,-6),GOLD,3)
	_sprig(Vector2(-15,1),0.93)
	# 孩子用两种颜色画了回磨坊和去旧船的方向。
	for side in [-1,1]:
		draw_set_transform(Vector2(0,-88 if side == -1 else -48),-0.072*side,Vector2(side,1))
		poly([-44,-17,35,-18,57,-1,34,18,-44,17,-42,8,-46,4],OAK,3)
		poly([-43,-16,34,-17,53,-1,33,12,-42,12,-40,7,-44,2],GOLD,0)
		line(Vector2(-38,-12),Vector2(31,-13),LIGHT,2)
		for x in [-36,34]:
			oval(x,0,2.6,2.6,WOOD)
			oval(x-1,-1,1,1,PAPER)
		if side < 0:
			poly([-21,10,-20,-2,-9,-12,4,-1,4,10],PAPER,1.8)
			arc_line([-24,-2,-19,-6,-13,-10,-9,-13, -7,-9,1,-6,5,-2],RED,4)
			box(Rect2(-16,2,7,8),BARK,1)
			oval(9,1,10,10,Color("56948b"),2,WOOD)
			for i in 3:
				var v := Vector2.from_angle(i*PI/3)*9
				line(Vector2(9,1)-v,Vector2(9,1)+v,PAPER,1.8)
			oval(9,1,3,3,BARK)
		else:
			poly([-23,0,21,-2,14,8,-15,9],Color("40777c"),2)
			poly([-16,0,-15,-7,2,-7,6,-1],PAPER,1.7)
			line(Vector2(-18,-8),Vector2(2,-8),DEEP,2.6)
			line(Vector2(8,-3),Vector2(8,-14),WOOD,1.8)
			poly([9,-14,22,-12,10,-7],RED,1.2)
			arc_line([-22,10,-16,16,-11,7,-2,11, 5,15,13,9,20,10],PAPER,2.3)


func _picnic() -> void:
	# 沿布边两根轴铺格纹，流苏跟着短边走。
	var across := Vector2(16,2.8)
	var down := Vector2(-6,11)
	var start := -(10*across+7*down)*0.5
	var corners := PackedVector2Array([start,start+10*across,-start,start+7*down])
	shape(corners,Color("f6b088"),6,Color("52373273"))
	for i in 10:
		for j in 7:
			var p := start+across*i+down*j
			var tint: Color = [PAPER,Color("efab84"),Color("cd5c43")][i%2+j%2]
			draw_colored_polygon([p,p+across,p+across+down,p+down],tint)
	for i in 19:
		for d in [-1,1]:
			var p: Vector2 = (start+across*(0.24+i*0.52))*d
			line(p,p-down*d*0.33,RED if i%2 else PAPER,2)
	# 柳条篮和篮里露出来的两只红果。
	oval(-29,-7,43,14,Color("62433958"))
	arc_line([-57,-30,-64,-79,-4,-74,-7,-26],WOOD,8)
	arc_line([-57,-30,-64,-79,-4,-74,-7,-26],GOLD,4)
	oval(-31,-34,34,14,BARK,3,WOOD)
	for p in [Vector2(-42,-38),Vector2(-22,-39)]:
		oval(p.x,p.y,11,11,RED,2,WOOD)
		oval(p.x-3,p.y-5,3,2,PAPER)
		_leaf(p-Vector2(0,9),0.8,0.65,MOSS)
	curve([-65,-33,-54,-19,-9,-17,3,-33, 0,-26,-2,-16,-6,-10,
		-16,0,-48,-2,-56,-11],OAK,2.6,WOOD)
	for i in 7:
		var x := -57+i*8
		var y := -22-absf(x+31)*0.21
		line(Vector2(x,y),Vector2(x*0.83-5,y+15),GOLD,2.8)
	for i in 3:
		var y := -32+i*6
		arc_line([-63+i*2,y,-49,y+13,-16,y+15,1-i*2,y+1],LIGHT if i==0 else BARK,2.5)
	oval(33,8,43,21,Color("673d385a"))
	oval(32,4,40,19,PAPER,2.4,DEEP)
	oval(32,4,34,15,Color("b5d5b3"),1.6,DEEP)
	oval(-1,29,6,5,RED,1.5,WOOD)
	_leaf(Vector2(-1,25),-1.3,0.55,MOSS)


func _fishing() -> void:
	_shadow(49,13)
	# 木凳、搪瓷桶和伸出岸边的细竿。
	for x in [-32,0]:
		for y in [-8,4]:
			var top := Vector2(x,-37+y)
			var foot := Vector2(x*1.22+4,y-4)
			line(top,foot,WOOD,10)
			line(top,foot,GOLD,5)
	oval(-16,-35,29,13,BARK,2.5,WOOD)
	oval(-16,-40,29,12,GOLD,2.5,WOOD)
	arc_line([-36,-45,-24,-49,-7,-50,4,-44],LIGHT,2.5)
	oval(-15,-39,10,4,OAK,1.6,BARK)
	arc_line([2,-30,-1,-62,46,-62,43,-31],WOOD,3)
	curve([1,-30,7,-31,28,-31,43,-30, 42,-19,40,-11,38,-4,
		34,5,13,5,6,-4],Color("56898c"),2.6,DEEP)
	line(Vector2(10,-25),Vector2(13,-7),Color("9cc9b3"),4)
	oval(22,-31,22,9,PAPER,2.8,DEEP)
	oval(22,-31,18,6,Color("386370"))
	oval(22,-29,16,4,Color("8dd4ca"))
	line(Vector2(18,-29),Vector2(26,-30),SNOW,2.2)
	arc_line([-36,-41,-4,-57,68,-105,102,-87],WOOD,5)
	arc_line([-35,-42,-4,-58,68,-106,102,-88],GOLD,2.4)
	line(Vector2(-36,-41),Vector2(-12,-54),WOOD,8)
	line(Vector2(-36,-41),Vector2(-12,-54),RED,4)
	for i in 4:
		line(Vector2(-15+i*3,-55-i*1.55),Vector2(-12+i*3,-50-i*1.55),PAPER,1.7)
	arc_line([101,-87,100,-68,94,-34,99,-12],DEEP,1.4)
	oval(99,-12,6,8,PAPER,2,DEEP)
	oval(99,-15,5.5,4.5,RED)
	line(Vector2(99,-18),Vector2(99,-24),RED,2)


func _crate() -> void:
	_shadow(51,15)
	poly([-52,-45,-28,-61,49,-54,46,-9,25,4,-47,-2],BARK,2.8)
	poly([-52,-45,-28,-61,49,-54,29,-37],GOLD,2.6)
	poly([-42,-46,-26,-56,39,-51,26,-42],WOOD,1.5)
	poly([-37,-47,-44,-75,-32,-80,-21,-45],OAK,2.5)
	poly([-23,-48,-21,-84,-2,-82,-5,-45],GOLD,2.3)
	line(Vector2(-16,-79),Vector2(-17,-55),LIGHT,3)
	line(Vector2(-37,-70),Vector2(-31,-50),LIGHT,2.4)
	# 孩子插在木料间的小风车。
	line(Vector2(14,-36),Vector2(23,-73),WOOD,4)
	for i in 4:
		draw_set_transform(Vector2(23,-69),i*PI*0.5+0.24)
		poly([0,0,-14,-15,2,-17,5,-10],PAPER if i%2 else RED,1.8)
		poly([0,0,2,-17,5,-10],Color("963c3550"),0)
	draw_set_transform(Vector2.ZERO)
	oval(23,-69,4,4,LIGHT,1.6,WOOD)
	poly([-52,-45,29,-37,25,4,-47,-2],OAK,2.6)
	line(Vector2(-45,-40),Vector2(23,-34),GOLD,3)
	line(Vector2(-48,-22),Vector2(26,-16),WOOD,2.4)
	line(Vector2(-45,-20),Vector2(24,-14),GOLD,2)
	line(Vector2(29,-17),Vector2(45,-27),WOOD,1.8)
	for p in [Vector2(-45,-36),Vector2(21,-29),Vector2(-41,-8),Vector2(19,-3)]:
		oval(p.x,p.y,2,2,WOOD)
	shape(Art.star(Vector2(9,-22),9,5,0.52),LIGHT,1.4,WOOD)
	_sprig(Vector2(42,0),0.8)
