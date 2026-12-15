extends "res://old_boat/ink.gd"

## 《启示之书》的页心插图。以纸面中心为原点，图案外沿保留透明。
const PEN := Color("794834")
const OCHRE := Color("d78544")
const HONEY := Color("ffcd65")
const PAPER := Color("fff8dc")
const SAIL := Color("ffe7ad")
const TEAL := Color("438d83")
const MINT := Color("86d1b3")
const RED := Color("e07451")
var subject: String


func _init(kind: String) -> void:
	subject = kind


func _draw() -> void:
	match subject:
		"boat": _boat()
		"lamp": _lamp()


func _wash(p: Vector2, w: float, h: float, color: Color) -> void:
	# 几道深浅不同的湿边叠在一起，色块轮廓不完全重合。
	for k in 5:
		var path := PackedVector2Array()
		for i in 56:
			var t := i*TAU/56
			var r := 0.93 - 0.073*k + 0.045*sin(t*6+k) + 0.035*cos(t*11-k)
			path.append(p+Vector2.from_angle(t)*Vector2(w,h)*r)
		shape(path,color,0)


func _spark(x: float, y: float, r: float) -> void:
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*r/10)
	curve([0,-12, 1,-3,3,-2,9,0, 3,1,1,3,0,12, -1,4,-3,1,-9,0,
		-3,-2,-1,-4,0,-12],HONEY,1.4,Color("c57838"))
	line(Vector2(0,-4),Vector2(0,3),PAPER,1.8)
	draw_set_transform(Vector2.ZERO)


func _leaf(p: Vector2, angle: float, s: float, color: Color) -> void:
	draw_set_transform(p,angle,Vector2.ONE*s)
	curve([0,0, 4,-10,14,-11,24,-8, 20,1,10,6,0,0],color,1.35,Color("61734b"))
	arc_line([0,0,6,-2,12,-3,18,-6],Color("526e50"),1.1)
	arc_line([6,-5,10,-8,14,-8,17,-8],Color("fff7bdac"),1.6)
	draw_set_transform(Vector2.ZERO)


func _flower(p: Vector2, r: float, color: Color) -> void:
	for i in 5:
		var petal := p+Vector2.from_angle(i*TAU/5+0.28)*r*0.56
		oval(petal.x,petal.y,0.48*r,0.5*r,color,1.05,Color("b26c3e"))
	oval(p.x,p.y,r*0.36,r*0.36,HONEY,1.1,PEN)
	oval(p.x-1,p.y-1,1.2,1.2,PAPER)


func _boat() -> void:
	_wash(Vector2(-6,32),165,34,Color("66beae38"))
	_wash(Vector2(6,46),111,24,Color("318f9a26"))
	_wash(Vector2(2,-11),121,54,Color("f5bd6020"))
	_wash(Vector2(-117,41),55,14,Color("d2b15b60"))
	for j in 3:
		var x := -136.0+j*12
		var y := -15.0+sin(j*4)*14
		arc_line([x+10,39,x+11,9,x-1,2,x,y],Color("727d48"),2.3)
		var tip := Vector2(x-3,y-11)
		line(Vector2(x,y+4),tip,PEN,7)
		line(Vector2(x,y+4),tip,OCHRE,4)
		line(tip,tip+Vector2(0,5),HONEY,1.4)
	for i in 5:
		_leaf(Vector2(-131+i*6,36),-2.49+i*0.49,1.12,Color("94b560") if i%2 else TEAL)
	# 小划船的旧漆和两层船舷，远舷上缚着桨。
	oval(3,46,87,9,Color("45625e4b"))
	curve([-107,6,-65,-35,70,-27,119,-5, 100,37,58,55,-23,52,
		-77,49,-99,41,-107,6],Color("b9623a"),2.4,PEN)
	curve([-104,7,-61,-24,68,-26,118,-5, 77,20,-15,31,-104,7],Color("824335"),1.7,PEN)
	arc_line([-91,5,-51,-15,49,-26,113,-5],Color("f0b262"),4.2)
	curve([-98,19,-28,37,75,20,114,-1, 77,32,-31,45,-98,19],OCHRE,0)
	arc_line([-94,29,-51,53,80,38,107,12],PEN,1.4)
	arc_line([-88,35,-30,62,72,42,94,24],TEAL,5.5)
	arc_line([-66,40,-34,49,30,47,49,41],MINT,1.6)
	for i in 9:
		var p := Vector2(-85+i*3.5,26+i*1.1)
		line(p,p+Vector2(3,-3),Color("72382473"),1.1)
	arc_line([-20,40,5,43,33,39,48,35],Color("ffbf728b"),1.25)
	arc_line([54,30,66,31,70,27,79,25],Color("8e432ccc"),1.15)
	for p in [Vector2(-63,13),Vector2(5,19),Vector2(55,10)]:
		arc_line([p.x,p.y,p.x+6,p.y-2,p.x+18,p.y,p.x+24,p.y-2],Color("f8b969"),1.6)
	draw_set_transform(Vector2(26,-24),0.25)
	line(Vector2.ZERO,Vector2(62,0),PEN,5.8)
	line(Vector2.ZERO,Vector2(62,0),Color("e8a257"),3.2)
	curve([38,-1,50,-1,55,-9,78,-6, 84,-5,84,5,77,6,
		57,8,49,2,38,2],Color("f2ad59"),1.6,PEN)
	line(Vector2(49,-1),Vector2(71,-3),PAPER,1.55)
	line(Vector2(74,-5),Vector2(74,5),TEAL,4.3)
	draw_set_transform(Vector2.ZERO)
	_cover()
	var rim := [-106,6,-75,33,66,32,118,-6]
	arc_line(rim,PEN,8.4)
	arc_line(rim,Color("eda75e"),5.1)
	arc_line([-104,5,-73,30,66,28,117,-7],Color("ffdf97"),1.7)
	for i in 3:
		line(Vector2(71+i*4,9),Vector2(74+i*4,18),PEN,4.3)
		line(Vector2(71+i*4,9),Vector2(74+i*4,18),HONEY,2.2)
	for p in [Vector2(-79,21),Vector2(-6,27),Vector2(51,23),Vector2(106,5)]:
		oval(p.x,p.y,1.5,1.3,PEN)
	draw_set_transform(Vector2(-36,40),0.07)
	box(Rect2(-12,-4,24,8),Color("efb15f"),2,1,PEN)
	for x in [-8,8]:
		oval(x,0,1.3,1.2,PEN)
	draw_set_transform(Vector2.ZERO)
	# 纸白留在水面上，几道青色短线让倒影延伸到贴纸边缘。
	for p in [Vector2(-162,51),Vector2(-112,56),Vector2(-53,58),
			Vector2(17,62),Vector2(70,47),Vector2(110,29),Vector2(85,55)]:
		var x: float = p.x
		var y: float = p.y
		arc_line([x,y,x+10,y+2,x+21,y-3,x+32,y,x+36,y+1,x+40,y,x+43,y-1],TEAL,1.55)
		line(p+Vector2(8,-4),p+Vector2(27,-5),PAPER,2)
	for p in [Vector2(-149,37),Vector2(-111,45),Vector2(-94,41)]:
		oval(p.x,p.y,9,4,Color("bc8f6f"),1.4,PEN)
		oval(p.x-2,p.y-1,4,1.5,SAIL)
	_flower(Vector2(-132,32),7,PAPER)
	_spark(-107,-34,7)
	_spark(75,-43,11)
	_spark(92,-31,4)
	_spark(135,18,6)
	for p in [Vector2(-95,-43),Vector2(-115,-47),Vector2(62,-31),Vector2(102,-42),Vector2(162,37)]:
		oval(p.x,p.y,2,2,HONEY,0.8,OCHRE)


func _cover() -> void:
	curve([-76,-40,-57,-54,5,-52,29,-38, 29,-27,32,-4,31,9,
		10,14,-57,15,-78,9, -76,-3,-78,-29,-76,-40],Color("efbe75"),2.1,PEN)
	arc_line([-73,-36,-49,-40,8,-41,29,-36],Color("ba7849"),6)
	for i in 5:
		var p := Vector2(-69+i*4,-32)
		line(p,p+Vector2(4,-4),Color("92512c66"),1)
	for x in [-76,30]:
		line(Vector2(x,-43),Vector2(x+1,11),PEN,5.6)
		line(Vector2(x,-43),Vector2(x+1,11),OCHRE,2.9)
		for y in [2,5]:
			line(Vector2(x-3,y),Vector2(x+4,y-1),HONEY,2)
	arc_line([30,-17,36,-20,35,-28,42,-32],PEN,2.2)
	_leaf(Vector2(39,-29),-0.2,0.87,Color("8bb55c"))
	box(Rect2(-68,-29,30,29),SAIL,2,1.6,PEN)
	box(Rect2(-65,-26,24,23),HONEY,1,1.2,PEN)
	oval(-53,-16,6,8,Color("ffffba"))
	for x in [-63,-43]:
		line(Vector2(x,-24),Vector2(x,-6),RED,4.5)
		line(Vector2(x-2,-13),Vector2(x+2,-13),PEN,1.4)
	line(Vector2(-69,1),Vector2(-37,1),PEN,3.4)
	curve([-29,10,-28,-10,-31,-29,-13,-30, 6,-31,5,-7,6,10],TEAL,2.6,PEN)
	curve([-11,-28,4,-28,2,-7,4,9, -1,10,-7,10,-11,11],Color("75bfa2"),0)
	line(Vector2(-12,-27),Vector2(-13,10),PEN,1.8)
	line(Vector2(-17,-7),Vector2(-9,-8),HONEY,2.8)
	for i in 5:
		line(Vector2(-9,-23+6*i),Vector2(-9,-21+6*i),PAPER,1.2)
	arc_line([-23,-13,-24,-9,-21,-4,-23,6],MINT,1.6)
	arc_line([-7,-25,-1,-18,-4,-17,-2,-12],Color("abebc8"),1.6)
	line(Vector2(19,-36),Vector2(19,-14),PEN,1.6)
	poly([19,-13,15,-19,22,-20],RED,1,PEN)
	oval(19,-9,4,5,RED,1.2,PEN)
	oval(18,-7,1,1,PEN)
	# 补丁、门帘和方窗都落在原来那一面。
	curve([-84,-38,-79,-54,-67,-66,-60,-65, -19,-59,18,-73,37,-41,
		12,-34,-3,-42,-24,-38, -43,-35,-67,-44,-84,-38],Color("64b198"),2.1,PEN)
	curve([-82,-39,-75,-51,-68,-59,-60,-63, -61,-55,-45,-47,-43,-41],Color("43877e"),0)
	arc_line([-60,-62,-46,-57,4,-66,18,-55],Color("bde0ad"),2)
	arc_line([-79,-44,-60,-48,-39,-38,-19,-43],Color("32756d"),1.6)
	arc_line([-59,-62,-58,-57,-50,-50,-48,-42],PEN,1.1)
	for i in 6:
		var p := Vector2(7+3*i,-44+sin(i))
		line(p,p+Vector2(3,-4),Color("28746c8c"),1.05)
	draw_set_transform(Vector2(-22,-51),-0.12)
	poly([-14,-7,12,-8,15,7,-12,8],RED,1.1,PEN)
	for x in [-9,-4,2,8]:
		line(Vector2(x,-9),Vector2(x,-6),PAPER,1)
		line(Vector2(x+2,6),Vector2(x+2,9),PAPER,1)
	shape(Art.star(Vector2.ZERO,6,5,0.53),PAPER,0)
	draw_set_transform(Vector2.ZERO)


func _lamp() -> void:
	_wash(Vector2(0,2),117,68,Color("ffc74423"))
	_wash(Vector2(0,14),70,56,Color("ffad4226"))
	_wash(Vector2(1,53),129,17,Color("cc804629"))
	for side in [-1,1]:
		draw_set_transform(Vector2.ZERO,0,Vector2(side,1))
		arc_line([23,46,83,56,95,6,118,-4],Color("748a55"),2)
		arc_line([59,42,90,33,122,41,148,18],Color("748a55"),1.7)
		draw_set_transform(Vector2.ZERO)
		for i in 4:
			var p := Vector2(side*(69+i*16),40-i*14)
			var angle: float = [-1.36,-0.08,-0.95,0.16][i]
			_leaf(p,angle if side>0 else PI-angle,1.1-i*0.08,MINT if i%2 else Color("88a657"))
		_leaf(Vector2(side*115,33),0.22 if side>0 else PI-0.22,1.28,TEAL)
		_leaf(Vector2(side*133,28),-0.53 if side>0 else PI+0.53,0.94,Color("a8bd64"))
		_flower(Vector2(side*119,-4),8,PAPER if side>0 else RED)
		_flower(Vector2(side*109,24),6.6,RED if side>0 else PAPER)
		_flower(Vector2(side*148,18),5.7,HONEY)
	_cord([-29,41,-61,78,-109,56,-98,37, -87,18,-48,38,-73,50,
		-89,59,-113,45,-135,58])
	_cord([21,48,42,58,96,65,96,34, 94,16,60,27,65,42,73,60,118,40,137,54])
	for s in [-1,1]:
		for i in 3:
			var p := Vector2(136*s,56)
			line(p,Vector2((142+3*i)*s,53+i*4),Color("c28151"),1.35)
	oval(0,55,49,7,Color("8c553846"))
	var handle := [-31,-6,-47,-78,43,-85,32,-7]
	arc_line(handle,PEN,6.5)
	arc_line(handle,Color("f7bf60"),3.2)
	arc_line([-15,-56,-9,-61,8,-61,14,-57],PEN,10)
	arc_line([-15,-56,-9,-61,8,-61,14,-57],OCHRE,6)
	arc_line([-13,-58,-8,-61,-4,-60,2,-60],HONEY,2.1)
	var body := [-27,-14,-26,-3,-40,-7,-40,16, -40,50,-32,56,0,56,
		32,56,40,49,40,15, 40,-5,24,-2,27,-14, 7,-18,-12,-18,-27,-14]
	curve(body,Color("a6dfc7"),2.5,PEN)
	oval(0,44,34,9,TEAL)
	oval(0,43,31,6,Color("f9c05d"))
	oval(0,21,37,29,Color("ffce72"))
	_wash(Vector2(0,18),36,34,Color("ffeb7f84"))
	arc_line([-36,28,-34,45,-25,50,-11,50],Color("e9fff3"),3)
	arc_line([30,-1,39,10,34,16,36,26],Color("68bca9"),2.7)
	arc_line([-32,16,-33,9,-32,6,-28,2],PAPER,4.5)
	oval(-31,23,2.6,3,PAPER)
	arc_line([34,30,33,38,29,43,26,45],PAPER,2.5)
	curve([-31,-17,-31,-13,-35,-8,-27,-6, -14,-2,15,-2,29,-6,
		34,-9,31,-12,31,-18],MINT,2,PEN)
	oval(0,-18,31,6,Color("b2f0d5"),2,PEN)
	oval(0,-18,25,3.7,TEAL)
	oval(0,-17,22,2.5,HONEY)
	arc_line([-25,-20,-21,-22,-13,-22,-6,-22],PAPER,2.3)
	_cord([-30,-8,-23,-1,23,-1,30,-8])
	for x in [-30,30]:
		oval(x,-8,4,4.4,OCHRE,1.9,PEN)
		oval(x-1,-9,1.7,1.5,PAPER)
	curve([0,0,5,0,5,10,10,11, 15,12,23,10,23,15, 23,19,14,22,14,27,
		14,31,20,39,14,41, 11,43,5,36,0,36, -5,36,-10,43,-15,41,
		-20,38,-14,30,-14,26, -15,21,-23,20,-23,15, -23,10,-15,12,-9,11,
		-5,10,-5,0,0,0],Color("fffbc5"),2.2,Color("e69432"))
	oval(0,22,9,8,Color("ffffed"))
	for i in 6:
		var ray := Vector2.from_angle((i-2.5)*0.44-PI/2)
		line(Vector2(0,-16)+ray*9,Vector2(0,-16)+ray*(15+3*(i%2)),Color("ffbf369c"),1.6)
	for p in [Vector2(-30,-36),Vector2(-44,-47),Vector2(-70,4),Vector2(59,-43),Vector2(112,-28),Vector2(54,22)]:
		oval(p.x,p.y,2.1,2.1,HONEY,0.9,OCHRE)
	for p in [Vector3(-96,-24,9),Vector3(-56,-11,13),Vector3(-52,19,5),Vector3(-10,-35,5),
			Vector3(53,-23,7),Vector3(82,-9,12),Vector3(95,-36,5),Vector3(47,6,5)]:
		_spark(p.x,p.y,p.z)


func _cord(coords: Array) -> void:
	var path := Art._curve(coords)
	arc_line(coords,PEN,5.8)
	arc_line(coords,Color("edb668"),3.5)
	for i in range(0,path.size()-1,2):
		var v := (path[i+1]-path[i]).normalized().rotated(0.85)
		line(path[i]-v*1.8,path[i]+v*1.8,Color("ab6639"),1.1)
