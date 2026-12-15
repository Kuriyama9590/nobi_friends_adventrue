extends "res://old_boat/ink.gd"

## 旧船的道具。原点在物件中心，装提手时保持罐身位置，提手握点在 (0, -90)。
const CARAMEL := Color("b4693d")
const HONEY := Color("ecaf60")
const MILK := Color("fff7d6")
const PAPER := Color("fff5d7")
const QUILL := Color("436369")
const SEAL := Color("d56548")
const GLASS := Color("305956")
const MINT := Color("adf6e0")
const SHINE := Color("f6fffb")
const GRIP := Vector2(0,-90)

var kind: String:
	set(value):
		if kind == value:
			return
		kind = value
		queue_redraw()
var handled := false:
	set(value):
		if handled == value:
			return
		handled = value
		queue_redraw()
var lit := false:
	set(value):
		if lit == value:
			return
		lit = value
		queue_redraw()


func _init(item := "jar") -> void:
	kind = item


func _draw() -> void:
	match kind:
		"jar": _jar()
		"cord": _cord()
		"cake": _cake()
		"tray": _tray()
		"token": _token()
		"book": _book()
		"note": _note()
		"letter": _letter()
		"bag": _bag()


func _handle() -> void:
	var arch := [-30,-24, -40,-47,-39,-90,0,-90, 39,-90,40,-47,30,-24]
	arc_line(arch,INK,6.4)
	arc_line(arch,HONEY,3.2)
	arc_line([-13,-87, -6,-91,6,-91,13,-87],INK,10)
	arc_line([-13,-87, -6,-91,6,-91,13,-87],CARAMEL,6)
	arc_line([-11,-90, -7,-91,-4,-91,2,-91],Color("ffcf87"),2)
	for s in [-1,1]:
		arc_line([s*34,-36, s*35,-34,s*36,-31,s*36,-29],INK,4.6)
		arc_line([s*34,-36, s*35,-34,s*36,-31,s*36,-29],HONEY,2)


func _cord() -> void:
	draw_set_transform(Vector2(-5,44),0,Vector2(0.93,0.77))
	_handle()
	draw_set_transform(Vector2(20,12),-0.22)
	arc_line([-20,-2, -35,-13,-34,8,-47,2],INK,5)
	arc_line([-20,-2, -35,-13,-34,8,-47,2],HONEY,2.6)
	for i in 3:
		var ring := Art._oval(0,4-i*4,17,8)
		ring.append(ring[0])
		draw_polyline(ring,INK,6,true)
		draw_polyline(ring,HONEY,3,true)
	arc_line([1,3, -1,6,-2,11,-2,13],INK,9)
	arc_line([1,3, -1,6,-2,11,-2,13],Color("97bc88"),5)


func _jar() -> void:
	if handled:
		_handle()
	var body := Art._curve([-27,-31, -28,-16,-39,-23,-39,0,
		-39,29,-38,40,0,40, 38,40,39,29,39,0,
		39,-23,28,-16,27,-31, 14,-36,-14,-36,-27,-31])
	shape(body,Color("a2f6de55"),3.6,GLASS)
	# 玻璃厚底和背面的折光。前面的亮边最后盖在星光上。
	oval(0,28,34,9,Color("418e8275"))
	oval(0,28,31,6,Color("ffda7e") if lit else Color("d6fff392"))
	arc_line([-34,17, -34,33,-23,35,-10,35],MINT,3.5)
	arc_line([26,-18, 37,-14,35,-6,35,9],Color("70c3b7bd"),5)
	arc_line([-23,-18, -13,-14,13,-14,23,-18],Color("4a9a9188"),2)
	if lit:
		_star_light()
	# 广口的内沿和外沿。
	curve([-31,-34, -31,-31,-32,-27,-29,-26, -16,-19,16,-19,29,-26,
		32,-27,31,-31,31,-34, 18,-39,-18,-39,-31,-34],Color("70bcb1"),2.8,GLASS)
	oval(0,-34,31,6.3,MINT,3,GLASS)
	oval(0,-34,24.5,3.4,Color("477c73"))
	oval(1,-33,21.5,2,Color("ffdc83") if lit else Color("71b9ad"))
	arc_line([-25,-36, -20,-38,-13,-38,-7,-38],SHINE,2.4)
	arc_line([-24,-28, -20,-27,-13,-26,-9,-26],MINT,2)
	if handled:
		var tie := [-30,-25, -23,-18,23,-18,30,-25]
		arc_line(tie,INK,5.2)
		arc_line(tie,HONEY,2.6)
		for s in [-1,1]:
			oval(s*30,-25,4.4,5.4,CARAMEL,2)
			oval(s*30-1,-26,1.6,2,MILK)
	arc_line([-31,4, -32,-7,-31,-11,-26,-14],SHINE,4.8)
	oval(-31,12,2.4,3.2,SHINE)
	arc_line([32,10, 32,17,32,23,27,26],MILK if lit else MINT,3.6)
	arc_line([-8,36, -4,37,6,37,12,35],SHINE,2.4)
	oval(31,-7,1.7,3,SHINE)


func _star_light() -> void:
	# 只画罐内的光。照亮桌面、人物和倒影由场景处理。
	oval(0,6,36,27,Color("ffb43473"))
	oval(0,6,29,23,Color("ffdc606b"))
	oval(0,6,23,20,Color("ffef7ea1"))
	curve([0,-14, 4,-14,6,-4,9,-3, 13,-2,21,-3,21,1,
		21,5,13,8,13,11, 13,15,17,22,13,23, 10,25,3,19,0,19,
		-3,19,-10,25,-13,23, -17,22,-13,15,-13,11, -13,8,-21,5,-21,1,
		-21,-3,-13,-2,-9,-3, -6,-4,-4,-14,0,-14],Color("fff4a7"),2,Color("f3b740"))
	oval(0,6,11,10,Color("fffddc"))
	for p in [Vector2(-19,-9),Vector2(22,17),Vector2(25,-6)]:
		draw_colored_polygon(Art.star(p,4.3,4,0.35),MILK)


func _cake() -> void:
	oval(0,3,41,17,Color("da8434"),3)
	oval(0,-2,41,18,Color("ffcf5f"),2.6)
	oval(-1,-4,36,13,Color("ffe790"))
	arc_line([-33,-7, -27,-15,-8,-16,-3,-16],MILK,2.5)
	arc_line([-17,6, -2,11,23,8,26,0],Color("f4b340"),2.4)
	for p in [Vector2(-28,1),Vector2(-6,-9),Vector2(4,3),Vector2(27,-5)]:
		oval(p.x,p.y,5,2.6,Color("e89634"))
	for p in [Vector2(-22,-7),Vector2(-11,4),Vector2(10,-9),Vector2(21,3)]:
		oval(p.x,p.y,3.8,2.7,Color("5b913b"))
		oval(p.x,p.y,1.8,1.1,Color("e5eb88"))
	arc_line([-3,-1, 0,-2,0,-3,2,-4],Color("729a32"),3.2)
	for p in [Vector2(-19,4),Vector2(15,-2),Vector2(31,1),Vector2(-12,-5)]:
		oval(p.x,p.y,1.9,1.2,MILK)


func _tray() -> void:
	oval(0,6,97,37,CARAMEL,3)
	oval(0,-5,98,38,HONEY,3)
	oval(0,-5,88,30,Color("ba713b"),2,Color("814126"))
	for i in 36:
		var t := TAU * i / 36.0
		var v := Vector2.from_angle(t)
		var a := v * Vector2(89,31) - Vector2(0,5)
		var b := Vector2.from_angle(t+0.04) * Vector2(96,36) - Vector2(0,5)
		draw_line(a,b,Color("ffe3a0") if i%2 else CARAMEL,3,true)
	for i in range(1,18):
		var v := Vector2.from_angle(i*PI/18)
		draw_line(v*Vector2(95,37)-Vector2(0,1),v*Vector2(94,36)+Vector2(-4,5),HONEY,2.5,true)
	for p in [Vector2(-33,-21),Vector2(30,-17),Vector2(-34,3),Vector2(26,9)]:
		draw_set_transform(p,0.08 if p.x < 0 else -0.05,Vector2.ONE*0.81)
		_cake()


func _token() -> void:
	oval(0,1,20.4,14.4,CARAMEL,2.6)
	oval(0,-2,20.4,13.5,Color("f5bd72"),2.3)
	arc_line([-16,-3, -14,-10,-5,-13,4,-12],Color("ffe5ad"),2)
	arc_line([9,7, 14,5,16,3,17,1],Color("cd8542"),1.7)
	arc_line([0,6, -1,1,0,-3,4,-6],Color("884329"),2.6)
	curve([-1,2, -8,3,-11,0,-11,-5, -6,-6,-2,-4,-1,2],Color("884329"),0)
	curve([0,-2, 1,-9,7,-11,11,-10, 11,-5,8,-1,0,-2],Color("884329"),0)


func _book() -> void:
	# 左右书页沿装订线对称，纸上的图案单独画，数字不跟着翻转。
	for side in [-1,1]:
		draw_set_transform(Vector2.ZERO,0,Vector2(side,1))
		curve([0,-32, 25,-39,72,-40,95,-34, 101,-33,103,24,103,34,
			103,42,25,37,0,42],Color("508478"),3)
		curve([0,-30, 23,-37,74,-37,94,-33, 97,-24,98,26,97,32,
			69,35,33,31,0,38],Color("e2b983"),2)
		curve([0,-32, 22,-44,66,-43,92,-37, 95,-16,95,7,95,28,
			61,25,29,25,0,33],PAPER,2.2)
		arc_line([5,-31, 5,-9,6,10,5,28],Color("eddaaf"),5.5)
		for y in [-9,8,24]:
			arc_line([13,y, 36,y-5,66,y-5,87,y-4],Color("c7cba7"),1.5)
		arc_line([51,-15, 52,-5,52,5,52,19],Color("e8ba98"),1.6)
	draw_set_transform(Vector2(-71,-25),-0.03,Vector2.ONE*0.32)
	_cake()
	draw_set_transform(Vector2(31,-25),-0.03,Vector2.ONE*0.52)
	_token()
	for x in [-70,31]:
		draw_set_transform(Vector2(x,0))
		arc_line([16,-25, 24,-26,38,-26,46,-25],QUILL,2.6)
		for i in 3:
			var y := i*16-21
			for j in range(i+1):
				arc_line([j*6-4,y, j*6-4,y+2,j*6-6,y+6,j*6-5,y+8],QUILL,2.2)
		draw_set_transform(Vector2(x+37,-18),-0.05)
		arc_line([-4,-2, -3,-3,-1,-5,1,-5, 2,-2,1,1,1,4],QUILL,2.5)
		draw_set_transform(Vector2(x+37,-2),0.04)
		arc_line([-5,-2, -4,-8,6,-8,3,-2, 1,1,-1,2,-5,5, -1,5,3,4,5,5],QUILL,2.5)
		draw_set_transform(Vector2(x+37,14),-0.08)
		arc_line([-4,-5, 5,-8,6,-2,-1,0, 8,-1,4,8,-5,5],QUILL,2.5)
	draw_set_transform(Vector2.ZERO)
	poly([68,28,79,28,80,42,74,38,68,42],SEAL,1.6,INK)


func _note() -> void:
	# 留下不齐的纸边和歪斜的笔画。
	poly([-29,-37,24,-40,29,36,21,35,
		16,39,6,37,-3,40,-12,38,-24,40],PAPER,2.8,INK)
	arc_line([-20,-30, -14,-29,5,-33,16,-32],SEAL,2.6)
	for y in [-7,12]:
		arc_line([-19,y, -10,y+2,12,y-1,20,y-2],Color("d1cca6"),1.6)
	for y in [-22,-3]:
		arc_line([8,y+2, 9,y,11,y-2,13,y-2, 14,y,12,y+5,14,y+9],QUILL,3)
	arc_line([-17,26, -14,16,-9,30,-5,21, -5,26,-4,26,0,24],QUILL,2)
	oval(14,24,10,10,Color("f8b285"),2.4,SEAL)
	arc_line([9,24, 11,25,12,26,13,28, 16,25,16,23,19,20],SEAL,2.8)
	draw_set_transform(Vector2(-9,-18),-0.08,Vector2.ONE*0.29)
	_cake()
	draw_set_transform(Vector2(-8,1),0.12,Vector2.ONE*0.46)
	_token()


func _letter() -> void:
	curve([-52,-12, -38,-19,-8,-36,0,-36, 8,-36,40,-18,52,-12,
		52,7,52,21,52,32, 16,36,-11,36,-52,32],Color("c67947"),2.8)
	poly([-43,-30,38,-35,42,19,-39,23],PAPER,2.4,INK)
	arc_line([-31,-20, -20,-23,-2,-21,5,-23],QUILL,2.8)
	arc_line([-29,-10, -13,-14,-4,-9,26,-14],QUILL,2.4)
	draw_colored_polygon(Art.star(Vector2(26,-24),7,5,0.55),SEAL)
	curve([-52,-12, -36,-6,-8,9,0,10, 10,8,32,-5,52,-12,
		52,1,52,21,52,31, 52,36,49,36,42,36, 18,36,-19,36,-44,36,
		-50,36,-52,35,-52,30],Color("ffcf86"),2.8)
	arc_line([-47,30, -36,22,-20,16,-10,11],CARAMEL,2)
	arc_line([47,30, 36,22,20,16,10,11],CARAMEL,2)
	oval(0,13,12,11,SEAL,2.6)
	draw_colored_polygon(Art.star(Vector2(0,12),7,5,0.54),MILK)


func _bag() -> void:
	# 沿用训练场 Yesbi 的嫩绿翻盖和单扣，近看时加上缝线。
	curve([-20,-27, -22,-51,22,-51,20,-27,
		18,-21,10,-20,9,-27, 10,-38,-10,-38,-9,-27,
		-11,-21,-19,-21,-20,-27],Color("a2613e"),3.8)
	curve([-47,32, -54,15,-53,-15,-44,-23,
		-28,-34,32,-34,44,-23, 53,-14,54,16,47,32,
		42,49,-42,49,-47,32],Color("92b784"),3.8)
	arc_line([-40,18, -37,37,20,34,36,27],Color("739c67"),5)
	curve([-46,-21, -42,-36,40,-36,46,-21, 50,-12,50,-2,45,3,
		33,16,-32,16,-45,3, -50,-3,-50,-13,-46,-21],Color("c8d798"),3.4)
	arc_line([-39,-19, -35,-24,-16,-26,-9,-25],Color("e7edb2"),3.8)
	for side in [-1,1]:
		for j in 3:
			var x: int = side*(17+j*9)
			var y := 6-j*j
			draw_line(Vector2(x,y),Vector2(x+side*5,y-1-j),Color("759657"),2,true)
	curve([-10,4, -10,-2,10,-2,10,4, 12,9,12,18,9,23,
		5,28,-6,28,-10,23, -12,18,-12,9,-10,4],Color("edbd80"),3)
	oval(0,17,3.5,3.5,INK)
	arc_line([-5,5, -2,4,2,4,5,5],MILK,1.8)
