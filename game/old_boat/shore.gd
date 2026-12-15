extends "res://old_boat/boat.gd"

## 河道里露出的沙洲、左岸汇合的两条路和跨上船的跳板。
const GRASS := Color("9ea95d")
const SNOW := Color("fff6e2")
const STONE := Color("857171")
const DEEP := Color("3b5353")
var rng := RandomNumberGenerator.new()


func _draw() -> void:
	rng.seed = 114
	match part:
		"bank": _bank()
		"hull": _hull()
		"rushes": _near()
		"home": _lit_window()


func _stone(x: float,y: float,r: float) -> void:
	oval(x,y+2,r*1.3,r*0.29,Color("472f4140"))
	curve([x-r,y,x-r,y-r*0.96,x+r*0.84,y-r*0.86,x+r,y,
		x+r*0.59,y+r*0.31,x-r*0.82,y+r*0.23,x-r,y],STONE,1.6,DEEP)
	oval(x-r*0.14,y-r*0.39,r*0.63,r*0.22,Color("c8a688"))


func _reeds(x: float,y: float,s: float) -> void:
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*s)
	for i in 11:
		var a := rng.randf_range(-46,46)
		var h := rng.randf_range(23,64)
		var base := a*0.4
		var c := Color("67834e") if i%2 else Color("bcad57")
		curve([base,1,base-5,-h*0.45,a-6,-h*0.91,a,-h,a+4,-h*0.91,base+10,-h*0.45,base+7,0],c,1.3,DEEP)
	for i in 4:
		var a := (i-1.5)*20
		var h := rng.randf_range(62,103)
		line(Vector2(a*0.24,0),Vector2(a,-h),Color("6f5931"),3)
		for pair in [[WOOD,10],[Color("cb7c49"),6]]:
			line(Vector2(a,-h),Vector2(a*0.86,-h+21),pair[0],pair[1])
		line(Vector2(a-1,-h),Vector2(a*0.95-1,-h+6),LIGHT,2)
	draw_set_transform(Vector2.ZERO)


func _bank() -> void:
	oval(810,554,387,68,Color("d8e3bc"))
	oval(810,549,382,63,Color("d2ab74"))
	oval(736,543,255,64,Color("998361"))
	for i in 76:
		var x := rng.randf_range(513,1116)
		var y := rng.randf_range(570,588)+10*sin(i)
		oval(x,y,5+i%7,3,Color("9a654e") if i%2 else SNOW)
	for j in 8:
		_stone(1065+29*j,540+sin(j)*13,15+j%4*8)
	for j in 4:
		_reeds(1186+38*j,531+sin(j)*34,1.2)
	curve([-14,234,135,240,418,263,367,346,340,397,476,424,379,511,
		331,576,578,574,598,682,637,761,531,757,621,822,470,830,176,842,-14,822],Color("99634e"),4,DEEP)
	curve([-14,234,135,240,418,263,367,340,340,385,476,416,373,491,
		322,556,577,562,597,673,613,723,543,729,579,815,486,825,84,829,-14,818],GRASS,2,DEEP)
	for i in 83:
		var x := rng.randf_range(0,345)
		var y := rng.randf_range(289,785)
		oval(x,y,14+i%21,5+i%8,Color("70864978"))
		for j in 4:
			line(Vector2(x+j*5,y),Vector2(x+j*6-4,y-5-j%3*2),Color("e4d472"),2)
	var trail := Color("ecbc77")
	curve([-12,436,112,423,215,400,204,330,223,314,274,326,275,329,
		259,440,177,436,297,545,360,593,340,709,244,830,166,836,96,834,41,813,
		289,541,155,469,-12,524],trail,0)
	arc_line([-20,453,86,452,239,415,224,338],Color("ffe09f"),6)
	arc_line([19,496,182,459,331,524,166,772],Color("ffdb95"),7)
	for i in 32:
		var p := Vector2(252+sin(i)*30,493+i*6)
		oval(p.x,p.y,i%5+4,2.5,Color("b9764d84"))
	for p in [Vector2(40,399),Vector2(318,403),Vector2(448,639),Vector2(85,624),Vector2(395,740)]:
		oval(p.x,p.y,51,13,SNOW)
		oval(p.x+32,p.y+9,35,10,SNOW)
		for j in 5:
			_stone(p.x-50+j*16,p.y+15+4*sin(j),rng.randf_range(7,19))
	for p in [Vector2(374,376),Vector2(416,461),Vector2(469,575),Vector2(560,640)]:
		_reeds(p.x,p.y,0.86)
	_stone(424,501,24)
	_stone(426,516,13)
	for x in [850,927,1065]:
		_reeds(x,599,0.67)
	for i in 10:
		_stone(810+i*29,599+6*sin(i),11+i%4*4)


func _hull() -> void:
	oval(804,550,315,34,Color("3a2539aa"))
	curve([426,378,512,406,985,435,1213,327,1173,460,1101,540,997,557,
		848,577,681,567,569,546,494,506,464,466,426,378],Color("814436"),4)
	curve([424,376,591,330,1034,306,1212,332,999,467,522,487,424,376],PINE,4)
	for y in [389,412,436,460,484]:
		arc_line([441+(y-389)*0.52,y,641,y+96,1034,y+66,1201-(y-389)*0.54,y-42],Color("572f34"),3)
		arc_line([451+(y-389)*0.52,y+3,641,y+99,1034,y+69,1194-(y-389)*0.54,y-39],Color("c98151"),2)
	curve([472,421,627,477,1055,443,1207,341,1182,405,1176,417,1154,444,
		994,552,630,537,510,490,494,469,480,441,472,421],PAINT,3)
	arc_line([510,479,688,535,1020,514,1167,420],LIGHT,6)
	for i in 42:
		var x := 569+i*13
		var y := 459+12*sin(i*2.71)-0.00049*(x-731)*(x-731)
		line(Vector2(x,y),Vector2(x+15,y-2),Color("1240496b"),2)
	for p in [Vector2(604,471),Vector2(752,479),Vector2(946,467),Vector2(1053,448)]:
		_porthole(p,21)
	# 船尾的木舱和修过两次的青色屋顶。
	for i in 7:
		_timber(Rect2(532,193+i*30,325,32),Color("be7647") if i%2 else OAK)
	for x in [529,719,838]:
		_timber(Rect2(x,188,21,224),PINE)
	draw_set_transform(Vector2(788,395),0,Vector2.ONE*0.56)
	_door()
	draw_set_transform(Vector2.ZERO)
	box(Rect2(566,238,138,112),PINE,15,4)
	box(Rect2(575,248,120,90),Color("253b47"),7,3)
	for x in [588,658]:
		box(Rect2(x,252,30,82),Color("396074"),4)
	line(Vector2(635,249),Vector2(635,335),PINE,9)
	_timber(Rect2(553,337,168,19),PINE)
	curve([503,203,521,116,842,101,884,196,775,172,634,193,503,203],PAINT,4)
	for j in 8:
		var x := 536+j*43
		var y := 195-48*sin((j+0.5)*PI/8)
		line(Vector2(x,y),Vector2(x+8,195),Color("245258"),3)
	arc_line([504,202,610,186,792,171,886,195],WOOD,21)
	arc_line([504,199,610,183,792,168,886,192],PINE,13)
	poly([622,150,693,136,711,172,638,179],Color("609b8a"),2)
	for x in [638,652,666,680,694]:
		line(Vector2(x,172-(x-638)*0.11),Vector2(x+6,171-(x-638)*0.11),LIGHT,2)
	_timber(Rect2(725,59,12,81),OAK)
	curve([732,64,774,41,786,86,828,63,811,90,780,88,807,101,
		779,118,750,82,732,105],Color("d95740"),2.6)
	draw_colored_polygon(Art.star(Vector2(757,82),13,5,0.52),LIGHT)
	draw_set_transform(Vector2(848,212),0,Vector2.ONE*0.48)
	_awning()
	draw_set_transform(Vector2.ZERO)
	_timber(Rect2(907,346,106,19),PINE)
	for x in [914,989]:
		_timber(Rect2(x,364,11,32),OAK)
	_flags(Vector2(731,97),Vector2(1097,214),-11,8)
	_timber(Rect2(1100,297,21,91),OAK)
	draw_set_transform(Vector2(1050,380),0,Vector2.ONE*0.42)
	_crate()
	draw_set_transform(Vector2.ZERO)
	arc_line([427,381,549,454,1069,435,1214,330],WOOD,25)
	arc_line([427,378,549,451,1069,432,1214,327],OAK,18)
	arc_line([427,372,549,445,1069,426,1214,321],LIGHT,5)
	for x in [553,864,1120]:
		var y: float = 401-0.00033*(x-731)*(x-731)
		arc_line([x,y,x+9,y+133,x+85,y+94,x+81,y-20],WOOD,11)
		arc_line([x,y,x+9,y+133,x+85,y+94,x+81,y-20],ROPE,6)
	# 跳板逐段变宽，端点和上船路线共用同一组坐标。
	poly([258,575,476,378,568,389,393,601,261,591],WOOD,3)
	for i in 10:
		var a := i*0.1
		var b := a+0.1
		shape(PackedVector2Array([left(a),right(a),right(b),left(b)]),PINE if i%2 else Color("cb8251"),2,WOOD)
		line(left(b)+Vector2(5,3),right(b)+Vector2(-5,1),LIGHT,2)
		for p in [left(a).lerp(right(a),0.13),right(a).lerp(left(a),0.13)]:
			oval(p.x+6,p.y-5,3,2,WOOD)
	for p in [left(0),left(1),right(0),right(1)]:
		_timber(Rect2(p.x-9,p.y-54,18,58),OAK)
		oval(p.x,p.y-55,10,4,PINE,2,WOOD)
		for k in 3:
			line(p+Vector2(-9,-46+k*5),p+Vector2(9,-44+k*5),ROPE,4)


static func left(t: float) -> Vector2:
	return Vector2(258,575).lerp(Vector2(476,378),t)


static func right(t: float) -> Vector2:
	return Vector2(393,594).lerp(Vector2(568,389),t)


func _lit_window() -> void:
	for r in [136,105,81,65]:
		oval(635,297,r,r,Color("ffac3420"))
	box(Rect2(576,249,118,87),Color("ffc355"),7)
	for x in [586,644]:
		box(Rect2(x,254,41,78),Color("ffe492"),5)
	line(Vector2(635,248),Vector2(635,276),WOOD,3)
	oval(635,302,25,26,Color("fff5a6"))


func _near() -> void:
	for p in [Vector2(12,629),Vector2(36,716),Vector2(395,801),Vector2(509,790),Vector2(1185,807),Vector2(1254,752)]:
		_reeds(p.x,p.y,1.6)
		_stone(p.x,p.y,42)
		_stone(p.x-41,p.y+6,28)
	# 河岸边低矮的木篱。
	for i in 3:
		var a := Vector2(16+i*55,320+i*13)
		if i < 2:
			for j in [22,54]:
				line(a+Vector2(0,j),a+Vector2(55,j+13),WOOD,15)
				line(a+Vector2(0,j),a+Vector2(55,j+13),PINE,10)
		line(a,a+Vector2(0,80),WOOD,22)
		line(a,a+Vector2(0,80),OAK,15)
		line(a,a+Vector2(0,80),PINE,3)
