extends "res://old_boat/ink.gd"

## 磨坊镇的春汛河滩。地表只在首次绘制时生成，水光另用一层。
const ORIGIN := Vector2(-2528,0)
const SIZE := Vector2(8032,3072)
const END := ORIGIN+SIZE
const LAKE := Vector2(-1320,1510)
const RADII := Vector2(630,390)
const WATERLINE := Color("f5f2c8")
const PATH := Color("edcc92")
const ROUTES := [
	# 路宽是横向半径。西行主路、老树和野餐地各有一个岔口。
	[84, [-80,782, 218,878,351,581,605,632, 792,655,751,883,948,930,
		1115,969,1169,1099,1390,1080, 1506,1070,1570,1061,1694,1065]],
	[55, [605,632, 738,478,782,361,956,393, 1072,418,1196,501,1310,460,
		1533,380,1442,123,1246,-72]],
	[58, [1310,460, 1198,582,1218,712,1356,809, 1440,868,1472,1001,1390,1080]],
	[64, [948,930, 959,1129,747,1087,665,1239, 620,1325,588,1388,490,1440,
		285,1540,222,1778,95,1996]],
	[46, [605,632, 552,854,278,877,275,1060, 270,1214,520,1210,490,1440]],
	[57, [490,1440, 732,1423,774,1634,1004,1624, 1175,1617,1198,1483,1410,1525,
		1517,1544,1577,1518,1660,1502]],
	[55, [1390,1080, 1308,1162,1166,1199,1196,1332, 1217,1426,1399,1418,1410,1525]],
	# 松林的南北两条路都能绕湖一周。
	[93, [-2070,1590, -2200,1140,-1970,648,-1730,640, -1190,615,-654,835,-25,794]],
	[83, [-2070,1590, -2060,2010,-1840,2355,-1400,2410, -921,2470,-249,2258,152,1837]],
	[63, [-822,730, -380,926,-430,1088,-399,1441, -362,1894,-631,2098,-838,2338]],
	[70, [152,1837, 384,1921,541,2284,790,2340, 1041,2398,1193,2298,1660,2340]],
	[60, [1410,1525, 1483,1759,1640,1782,1606,2035, 1576,2220,1488,2494,1710,2750]],
	[54, [790,2340, 980,2795,1132,2858,1710,2750]],
	[77, [1310,460, 1447,487,1462,552,1634,530]],
	# 东岸两条纵路，一条通往木刻摊，另一条穿过果园。
	[104, [2772,530, 3074,516,3224,701,3390,680, 3739,642,4132,508,4680,630,
		4966,711,5158,930,4943,1196, 4749,1429,4527,1759,4680,2120]],
	[89, [2770,2340, 2994,2326,3226,2143,3310,1740, 3371,1457,3264,1203,3390,680]],
	[72, [3309,1740, 3746,1619,3924,1330,4145,1341, 4450,1349,4480,1588,4702,1515]],
	[79, [2964,2310, 3312,2541,3486,2734,3992,2669, 4346,2626,4524,2214,4680,2120]],
	[58, [4145,1341, 3932,1082,4028,896,3857,603]],
]

var rng := RandomNumberGenerator.new()
var shimmer := Node2D.new()
var _meshes: Array[ArrayMesh] = []
var _tick := 0.0


static func bank_x(y: float) -> float:
	# 跳板两侧保留平直岸段，绘制和行走判定读同一条曲线。
	var bend := smoothstep(0, 172, maxf(940 - y, y - 1190))
	return 1680 + bend * (75 + 71*sin(0.008*y-1.1) + 35*cos(0.018*y+1.9)
		+ 12*sin(0.041*y) + 5*sin(0.078*y))


static func east_x(y: float) -> float:
	return 2700 + 67*sin(y*0.007) + 41*cos(y*0.016) + 14*sin(y*0.043)


func _ready() -> void:
	shimmer.draw.connect(_sparkle)
	add_child(shimmer)


func _draw() -> void:
	_meshes.clear()
	rng.seed = 6341
	_meadow()
	_paths()
	_water()
	_lake()
	_shoal()
	_banks()


# 将一整片渐变色带合为一次绘制。每行的采样点可以沿岸线或小路弯曲。
func _sheet(points: PackedVector2Array, colors: PackedColorArray, columns: int) -> void:
	var indices := PackedInt32Array()
	for i in points.size() - columns:
		if i % columns != columns - 1:
			indices.append_array([i, i+1, i+columns, i+columns, i+1, i+columns+1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes.append(mesh)
	draw_mesh(mesh, null)


func _meadow() -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var noise := FastNoiseLite.new()
	noise.seed = 71
	noise.frequency = 0.0038
	for y in range(0,int(END.y)+1,32):
		for x in range(int(ORIGIN.x),int(END.x)+1,32):
			var n := noise.get_noise_2d(x,y*1.42)
			var light := 0.52 + 0.55*n + 0.12*sin(x*0.006+y*0.004)
			var shade := 1 - smoothstep(0,240,minf(minf(x-ORIGIN.x,y),minf(END.x-x,END.y-y)))
			points.append(Vector2(x,y))
			var grass := Color("73945b").lerp(Color("d3ce76"),light)
			grass = grass.lerp(Color("4c856f").lerp(Color("99bf7c"),light),smoothstep(0,1020,-x))
			grass = grass.lerp(Color("93a84d").lerp(Color("edd279"),light),smoothstep(3000,4700,x))
			colors.append(grass.lerp(Color("477a63"),shade*0.56))
	_sheet(points, colors, int(SIZE.x/32)+1)
	for i in 1850:
		var x := rng.randf_range(ORIGIN.x, END.x)
		var y := rng.randf_range(0, SIZE.y)
		var s := rng.randf_range(3,10)
		if x < bank_x(y)-70 or x > east_x(y)+30:
			draw_polyline([Vector2(x-s,y-s*0.42),Vector2(x,y),Vector2(x+s*0.6,y-s*0.5)],
				Color("4b70435a") if i%2 else Color("faf0a68d"),1.6,true)
			draw_line(Vector2(x+s,y+3),Vector2(x+1.95*s,y),Color("4b704340"),1.8,true)
	# 草叶按小片聚集，留出大片安静的底色。
	for i in 1470:
		var x := rng.randf_range(ORIGIN.x, END.x)
		var y := rng.randf_range(0, SIZE.y)
		if x > bank_x(y)-56 and x < east_x(y)+20:
			continue
		var s := rng.randf_range(0.53,1.4)
		var dark := i%3 == 0
		var tint := Color("457b593c") if dark else Color("f6e88b38")
		for j in 4:
			var u := x + rng.randf_range(-45,45)*s
			var v := y + rng.randf_range(-21,21)*s
			oval(u,v,rng.randf_range(10,52)*s,rng.randf_range(2,12)*s,tint)
			_grass(u,v,s,dark)
		if i%7 == 0:
			for j in 5:
				_flower(x+rng.randf_range(-48,48),y+rng.randf_range(-19,19),s,i%3)
		if i%11 == 0:
			_stone(x,y,s*9)
			_stone(x+13*s,y+4*s,s*5)
	for p in [Vector2(142,238),Vector2(711,157),Vector2(1076,688),Vector2(1678,321),
			Vector2(413,1031),Vector2(816,1300),Vector2(164,1762),Vector2(917,1820),
			Vector2(1517,1742),Vector2(2841,803),Vector2(2752,1380)]:
		_snow(p, rng.randf_range(0.8,1.65))


func _grass(x: float, y: float, s: float, dark: bool) -> void:
	var green := Color("52764c") if dark else Color("7d9441")
	for j in 3:
		var a := x + (j-1)*5*s
		var b := a + (j-1.4)*6*s
		var h := rng.randf_range(5,14)*s
		poly([a-2*s,y, b,y-h, a+2*s,y-1],green,0)
		draw_line(Vector2(a+3*s,y-1),Vector2(b+1,y-h+1),Color("f7e789b0"),s,true)


func _flower(x: float,y: float,s: float,kind: int) -> void:
	var petal: Color = [Color("fff8d7"),Color("ffca46"),Color("ffa094")][kind]
	draw_line(Vector2(x-2,y+8*s),Vector2(x,y),Color("518654"),2*s)
	for j in 5:
		var p := Vector2(x,y) + Vector2.from_angle(TAU*j/5)*2.7*s
		draw_circle(p,2.3*s,petal,true,-1,true)
	draw_circle(Vector2(x,y),2.15*s,Color("d77a39"))


func _snow(p: Vector2, s: float) -> void:
	var spread := Vector2(s, s*rng.randf_range(0.7,1.3))
	var angle := rng.randf_range(-0.18,0.18)
	var rim := [-86,4, -112,-6,-70,-8,-58,-8, -50,-28,-12,-22,4,-13,
		21,-18,37,-19,48,-9, 93,-14,108,2,73,5, 86,14,42,21,19,13,
		-3,29,-60,22,-53,10, -65,10,-78,10,-86,4]
	for i in 3:
		draw_set_transform(p+Vector2(0,7-i*3.5),angle,spread)
		curve(rim,[Color("68856c88"),Color("c3d9d2"),Color("fff8e9")][i],0)
	for i in 6:
		oval(rng.randf_range(-100,100),rng.randf_range(-20,21),rng.randf_range(4,16),3,Color("fff8e9"))
	arc_line([-48,-12,-41,-18,-23,-17,-18,-15],Color.WHITE,2)
	for i in 4:
		_stone(-36+i*17,15+sin(i)*4,6+i%3*5)
	_grass(57,14,1,true)
	draw_set_transform(Vector2.ZERO)


func _paths() -> void:
	var paths: Array[PackedVector2Array] = []
	for route in ROUTES:
		paths.append(Art._curve(route[1]))
	# 外侧混入草色，内侧踩实的土更浅。两边单独改变宽度。
	for j in paths.size():
		var path := paths[j]
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in path.size():
			var v := (path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
			var w := float(ROUTES[j][0])*(1+0.105*sin(i*0.44+j)+0.04*cos(i*1.74))
			var n := Vector2(-v.y, v.x*0.72)*w
			var a := 1+0.085*sin(i*0.91+j)
			var b := 1+0.09*cos(i*1.23-j)
			for f in [-1.32*a,-a,-0.87*a,-0.62*a,0,0.66*b,0.85*b,b,1.26*b]:
				points.append(path[i]+n*f)
			var light := PATH.lerp(Color("ffe2a7"),0.31+0.25*sin(i*0.78))
			# 支路汇入主路时让边线渐隐，避免接缝横穿路口。
			var distance := minf(path[i].distance_to(path[0]),path[i].distance_to(path[-1]))
			var blend := smoothstep(0,83,distance) if j > 0 else 1.0
			for color: Color in [Color("b3945500"),Color("ca984f94"),Color("dfb477ea"),PATH,light,
					PATH,Color("e4bf84ed"),Color("c2985ca2"),Color("c2a35900")]:
				colors.append(Color(color,color.a*blend))
		_sheet(points, colors, 9)
	for j in paths.size():
		var path := paths[j]
		for i in path.size()-1:
			var dir := (path[i+1]-path[i]).normalized()
			var normal := Vector2(-dir.y,dir.x*0.72)*float(ROUTES[j][0])
			for k in 5:
				var p := path[i].lerp(path[i+1],rng.randf())+normal*rng.randf_range(-1.11,1.11)
				var c := Color("fbe4aa9c") if k%2 else Color("b8794c67")
				oval(p.x,p.y,rng.randf_range(2,8),rng.randf_range(1,2.6),c)
				if k == 1:
					var stroke := dir*rng.randf_range(9,29)
					draw_line(p,p+stroke,Color("fff0bc46"),rng.randf_range(1.5,3.5),true)
			if i%2 == 0:
				var side := -1 if rng.randf()<0.5 else 1
				var point := path[i]+normal*side
				_grass(point.x, point.y, rng.randf_range(0.52,1.1), false)
				_stone(point.x+13,point.y+3,rng.randf_range(3,8))


func _water() -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for y in range(0,int(SIZE.y)+1,8):
		var x := bank_x(y)
		var far := east_x(y)
		var beach := 120 + 43*sin(y*0.026) + 24*cos(y*0.007) + 7*sin(y*0.091)
		var shallow := 123 + 35*sin(y*0.031) + 19*cos(y*0.009)
		var center := (x+far)*0.5 + 30*cos(y*0.013)
		for u in [x-beach-38,x-beach,x-beach*0.61,x-19-5*sin(y*0.09),x-4,x,x+5+3*cos(y*0.07),x+31,x+shallow,
				center-115,center+73,far-113,far-27,far-4,far,far+12,far+54,far+79]:
			points.append(Vector2(u,y))
		var deep := Color("378599").lerp(Color("53a7a0"),0.45+0.35*sin(y*0.007))
		colors.append_array([Color("ddbe7500"),Color("e7bf7cce"),Color("fad89a"),Color("e4b679"),
			Color("bd8956"),Color("e5c383"),WATERLINE,Color("b2dabe"),Color("70beb7"),
			deep,deep,Color("65b3aa"),Color("aad6b8"),WATERLINE,Color("795c4e"),
			Color("a57952"),Color("cdb16f"),Color("cdb16f00")])
	_sheet(points, colors, 18)
	for i in 1100:
		var y := rng.randf_range(0,SIZE.y)
		var x := rng.randf_range(bank_x(y)+20,east_x(y)-72)
		var w := rng.randf_range(9,70)
		var c := Color("367b8939") if i%3 == 0 else Color("e0fff251")
		poly([x,y, x+w*0.76,y-2, x+w,y-1, x+w*0.24,y+rng.randf_range(1,4)],c,0)
		if i%5 == 0:
			arc_line([x,y+3,x+8,y+8,x+13,y-1,x+20,y+4,x+28,y+7,x+31,y+2,x+40,y+5],Color("daf8d990"),1.6)


func _lake() -> void:
	# 湖岸内圈与脚底碰撞共用椭圆；外侧的卵石滩只做轻微扰动。
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 161:
		var angle := TAU*i/160.0
		var ray := Vector2.from_angle(angle)*RADII
		var ripple := 0.025*sin(angle*13)+0.018*sin(angle*29)
		for ratio in [0.0,0.58,0.84+ripple,0.952+ripple*0.6,0.996,1.006,1.02,1.061+ripple,1.11+ripple]:
			points.append(LAKE+ray*ratio)
		colors.append_array([Color("276780"),Color("317f90"),Color("49afa9"),Color("8cd2b6"),
			WATERLINE,Color("b48d65"),Color("f7d492"),Color("d6b97aa5"),Color("64865400")])
		if i%7 == 0:
			var shore := LAKE+ray*1.04
			_stone(shore.x,shore.y,rng.randf_range(6,21))
	_sheet(points,colors,9)
	for i in 184:
		var p := LAKE+Vector2.from_angle(rng.randf()*TAU)*RADII*sqrt(rng.randf())*0.94
		line(p,p+Vector2(rng.randf_range(6,67),-2),Color("baffe451"),rng.randf_range(1,4))
	for i in 17:
		var p := LAKE+RADII*Vector2.from_angle(i*2.4)
		_reeds(p.x,p.y,0.89)


func _shoal() -> void:
	# 船下有浅水，河沙只在靠船尾的一角露出水面。
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 73:
		var a := TAU*i/72.0
		var extent := 1+0.064*sin(4*a)+0.042*cos(7*a)+0.022*sin(17*a)
		var ray := Vector2(cos(a)*372,sin(a)*148)*extent
		for d in [0.0,0.55,0.76,0.93,1.16]:
			points.append(Vector2(2135,1085)+ray*d)
		colors.append_array([Color("eee4a6cb"), Color("eddba2c5"), Color("c1d8a790"),
			Color("88d9c179"),Color("8bd0bf00")])
	_sheet(points,colors,5)
	curve([1841,1129,1990,1175,2281,1137,2431,1098,2399,1217,2009,1234,1841,1129],
		Color("c9d4a6"),2,WATERLINE)
	curve([2036,1169,2215,1164,2290,1105,2423,1101,2385,1193,2170,1196,2036,1169],
		Color("e6bd7b"),0)
	for i in 24:
		var x := 2120+i*13
		_stone(x,1176-0.00076*(x-2200)*(x-2200)+rng.randf_range(-9,7),rng.randf_range(3,12))
	_reeds(2385,1138,0.76)


func _stone(x: float,y: float,r: float) -> void:
	oval(x+2,y+2,r*1.3,r*0.32,Color("42263e44"))
	curve([x-r,y,x-r,y-r*0.86,x+r*0.7,y-r*1.08,x+r,y,x+r*0.7,y+r*0.31,x-r*0.76,y+r*0.29,x-r,y],
		Color("947972"),minf(1.8,r*0.22),Color("534646"))
	oval(x-r*0.13,y-r*0.44,r*0.62,r*0.21,Color("d7b699"))


func _reeds(x: float,y: float,s: float) -> void:
	draw_set_transform(Vector2(x,y),0,Vector2.ONE*s)
	oval(0,2,43,7,Color("396d6655"))
	for i in 12:
		var a := rng.randf_range(-43,43)
		var h := rng.randf_range(21,54)
		var b := a*0.42
		var c := Color("8d994c") if i%2 else Color("c9b55c")
		curve([b,1,b-5,-h*0.48,a-3,-h*0.93,a,-h,a+4,-h*0.85,b+8,-h*0.5,b+6,1],c,1.3,Color("555c38"))
	for i in 3:
		var a := (i-1)*21+rng.randf_range(-8,8)
		var h := rng.randf_range(54,84)
		line(Vector2(a*0.42,0),Vector2(a,-h),Color("68552f"),3)
		line(Vector2(a,-h),Vector2(a*0.87,-h+17),WOOD,9)
		line(Vector2(a,-h),Vector2(a*0.87,-h+17),Color("c67a45"),5)
		line(Vector2(a-1,-h),Vector2(a*0.95-1,-h+5),Color("ffda95"),1.6)
	draw_set_transform(Vector2.ZERO)


func _banks() -> void:
	for i in 570:
		var y := rng.randf_range(0,SIZE.y)
		var x := bank_x(y) + rng.randf_range(-99,51)
		oval(x,y,rng.randf_range(2,8),rng.randf_range(1,3),
			Color("a2714566") if i%3 == 0 else Color("fff0b878"))
	for i in 110:
		var y := rng.randf_range(0,SIZE.y)
		var x := bank_x(y) + rng.randf_range(4,18)
		line(Vector2(x-7,y),Vector2(x+9,y-1),Color("fffdcfad"),2)
	for y in [88,272,535,797,909,1236,1355,1612,1805,1920,2136,2485,2590,2662,2850,2944,3015]:
		for i in 7:
			var v: float = y+rng.randf_range(-38,38)
			_stone(bank_x(v)+rng.randf_range(-48,29),v,rng.randf_range(5,21))
		for i in 2:
			_reeds(bank_x(y)+i*45-18,y+i*10,rng.randf_range(0.46,0.92))
	for i in 26:
		var y := 45 + i*121 + rng.randf_range(-67,67)
		for j in 4:
			var v := y+rng.randf_range(-39,39)
			_stone(east_x(v)+rng.randf_range(-26,28),v,rng.randf_range(9,31))
		if i % 3 != 1:
			_reeds(east_x(y)+18,y,rng.randf_range(0.61,1.18))


func _process(delta: float) -> void:
	_tick += delta
	if _tick >= 1.0/16:
		_tick = 0.0
		shimmer.queue_redraw()


func _sparkle() -> void:
	var t := Time.get_ticks_msec()*0.001
	for i in 134:
		var y := fmod(87.31*i, SIZE.y)
		var x := bank_x(y)+57+fmod(233.4*i,584)+11*sin(t+2.73*i)
		var p := Vector2(x,y)
		if i%4 == 0: p = LAKE+RADII*Vector2.from_angle(i*1.84)*(0.15+fmod(i*0.231,0.78))
		var glow := 0.5+0.5*sin(t*1.7+1.9*i)
		shimmer.draw_line(p,p+Vector2(7+31*glow,0),Color(1,1,0.85,glow*0.7),2.4,true)
		if i%4 == 0 and glow > 0.3:
			shimmer.draw_colored_polygon(Art.star(p,8*glow,4,0.23),Color(1,1,0.83,glow))
