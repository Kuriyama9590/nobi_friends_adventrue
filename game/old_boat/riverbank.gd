extends "res://old_boat/ink.gd"

## 磨坊镇的春汛河滩。地表只在首次绘制时生成，水光另用一层。
const ORIGIN := Vector2(-2528,0)
const SIZE := Vector2(8032,3072)
const END := ORIGIN+SIZE
const LAKE := Vector2(-1320,1510)
const RADII := Vector2(630,390)
const WATERLINE := Color("dbf1cb")
const PATH := Color("d4b17f")
enum Ground { PLAIN, GRASS, TRAIL, SHOAL }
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
var _water_meshes: Array[ArrayMesh] = []
var _rushes: Node2D
var _clumps: Array[Transform2D] = []
var _stems: Array[ArrayMesh] = []


static func bank_x(y: float) -> float:
	# 跳板两侧保留平直岸段，绘制和行走判定读同一条曲线。
	var bend := smoothstep(0, 172, maxf(940 - y, y - 1190))
	return 1680 + bend * (75 + 71*sin(0.008*y-1.1) + 35*cos(0.018*y+1.9)
		+ 12*sin(0.041*y) + 5*sin(0.078*y))


static func east_x(y: float) -> float:
	return 2700 + 67*sin(y*0.007) + 41*cos(y*0.016) + 14*sin(y*0.043)


func _ready() -> void:
	add_child(shimmer)
	if DisplayServer.get_name() == "headless":
		return
	# 只烘焙一次的底色与每帧移动的水面共用一张无缝灰度图。
	var noise := FastNoiseLite.new()
	noise.seed = 6341
	noise.frequency = 0.092
	noise.fractal_octaves = 3
	var grain := ImageTexture.create_from_image(noise.get_seamless_image(512,512))
	var earth := ShaderMaterial.new()
	earth.shader = preload("res://old_boat/terrain.gdshader")
	earth.set_shader_parameter("grain",grain)
	material = earth
	# riverside 将 shimmer 迁到场景中。直接采样地表缓存，避免折射角色和 UI。
	if get_viewport() is SubViewport:
		var water := ShaderMaterial.new()
		water.shader = preload("res://old_boat/current.gdshader")
		water.set_shader_parameter("grain",grain)
		water.set_shader_parameter("riverbed",get_viewport().get_texture())
		water.set_shader_parameter("origin",ORIGIN)
		water.set_shader_parameter("extent",SIZE)
		shimmer.material = water
		shimmer.draw.connect(_surface)
		# 只有根部的倒影留在缓存里。水面上方的芦苇单独受风，不受折射。
		var wind := ShaderMaterial.new()
		wind.shader = preload("res://old_boat/wind.gdshader")
		wind.set_shader_parameter("height",80.0)
		_rushes = Node2D.new()
		_rushes.material = wind
		shimmer.add_child(_rushes)
		_rushes.draw.connect(_sway)
		for i in 6:
			_stems.append(_reed_mesh(781+i))


func _draw() -> void:
	_meshes.clear()
	_water_meshes.clear()
	_clumps.clear()
	rng.seed = 6341
	_meadow()
	_paths()
	_water()
	_lake()
	_shoal()
	_banks()
	shimmer.queue_redraw()
	if not _stems.is_empty(): _rushes.queue_redraw()


# 将一整片渐变色带合为一次绘制。每行的采样点可以沿岸线或小路弯曲。
func _mesh(points: PackedVector2Array, colors: PackedColorArray, uv: PackedVector2Array, columns: int) -> ArrayMesh:
	var indices := PackedInt32Array()
	for i in points.size() - columns:
		if i % columns != columns - 1:
			indices.append_array([i, i+1, i+columns, i+columns, i+1, i+columns+1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _sheet(points: PackedVector2Array, colors: PackedColorArray, columns: int, material_id := Ground.SHOAL) -> void:
	var uv := PackedVector2Array()
	for i in points.size():
		uv.append(Vector2(material_id,float(i%columns)/(columns-1)))
	var mesh := _mesh(points, colors, uv, columns)
	_meshes.append(mesh)
	draw_mesh(mesh, null)


func _stream(points: PackedVector2Array, depths: Array, lake: bool) -> void:
	if not shimmer.material: return
	var uv := PackedVector2Array()
	for i in points.size():
		uv.append(Vector2(depths[i%depths.size()],float(lake)))
	_water_meshes.append(_mesh(points,PackedColorArray(),uv,depths.size()))


func _surface() -> void:
	for mesh in _water_meshes:
		shimmer.draw_mesh(mesh,null)


func _meadow() -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var noise := FastNoiseLite.new()
	noise.seed = 71
	noise.frequency = 0.0038
	for y in range(0,int(END.y)+1,32):
		for x in range(int(ORIGIN.x),int(END.x)+1,32):
			var n := noise.get_noise_2d(x,y*1.42)
			var light := clampf(0.52 + 0.67*n + 0.13*sin(x*0.006+y*0.004),0.0,1.0)
			var shade := 1 - smoothstep(0,240,minf(minf(x-ORIGIN.x,y),minf(END.x-x,END.y-y)))
			points.append(Vector2(x,y))
			var grass := Color("4d7b53").lerp(Color("c6d47d"),light)
			grass = grass.lerp(Color("315e53").lerp(Color("a4c789"),light),smoothstep(0,1020,-x))
			grass = grass.lerp(Color("637f44").lerp(Color("d4d578"),light),smoothstep(3000,4700,x))
			colors.append(grass.lerp(Color("477a63"),shade*0.56))
	_sheet(points, colors, int(SIZE.x/32)+1,Ground.GRASS)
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
		for j in 4:
			var u := x + rng.randf_range(-45,45)*s
			var v := y + rng.randf_range(-21,21)*s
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
	var green := Color("345f42a5") if dark else Color("657e3a99")
	oval(x+3*s,y+1,12*s,2.6*s,Color("223e322e"))
	for j in 3:
		var a := x + (j-1)*5*s
		var b := a + (j-1.4)*6*s
		var h := rng.randf_range(5,14)*s
		poly([a-2*s,y, b,y-h, a+2*s,y-1],green,0)
		draw_line(Vector2(a+1*s,y-2),Vector2(b+0.5,y-h+1),Color("dbea90ae"),s,true)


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
			var light := PATH.lerp(Color("f5d59b"),0.42+0.24*sin(i*0.78))
			# 支路汇入主路时让边线渐隐，避免接缝横穿路口。
			var distance := minf(path[i].distance_to(path[0]),path[i].distance_to(path[-1]))
			var blend := smoothstep(0,83,distance)
			for color: Color in [Color("7a823d00"),Color("9f834d77"),Color("bc965fda"),PATH,light,
					PATH,Color("c7a36beb"),Color("96734885"),Color("95834400")]:
				colors.append(Color(color,color.a*blend))
		_sheet(points, colors, 9,Ground.TRAIL)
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


# 细碎的湿泥边沿在岸线内外几步的范围里起伏。行走边界仍用 bank_x。
func _mud_edge(y: float) -> float:
	var near := smoothstep(854,950,y)*(1.0-smoothstep(1190,1290,y))
	var cut := 5.7*sin(y*0.061)+3.3*cos(y*0.131)+2.9*sin(y*0.025)
	return bank_x(y)+near*cut


# 船尾截下来的沙从上游伸入水底，在下游一侧渐渐散开。
func _silt(y: float) -> float:
	var bar := smoothstep(892,1030,y)*(1.0-smoothstep(1116,1252,y))
	return bar*(0.89+0.09*sin(y*0.051)+0.04*cos(y*0.129))


func _water() -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for y in range(0,int(SIZE.y)+1,8):
		var x := _mud_edge(y)
		var silt := _silt(y)
		var far := east_x(y)
		var beach := 120 + 43*sin(y*0.026) + 24*cos(y*0.007) + 7*sin(y*0.091)
		var shallow := 123 + 35*sin(y*0.031) + 19*cos(y*0.009) + 96*silt
		var center := (x+far)*0.5 + 30*cos(y*0.013)
		for u in [x-beach-38,x-beach,x-beach*0.61,x-19-5*sin(y*0.09),x-4,x,x+5+3*cos(y*0.07),x+31+26*silt,x+shallow,
				center-115,center+73,far-113,far-27,far-4,far,far+12,far+54,far+79]:
			points.append(Vector2(u,y))
		var deep := Color("285b75").lerp(Color("388a8f"),0.45+0.35*sin(y*0.007))
		colors.append_array([Color("c6a46800"),Color("d6b67cce"),Color("edd199"),Color("c29c70"),
			Color("996751"),Color("c29f73"),WATERLINE,Color("a6d3b2"),Color("60bcaa"),
			deep,deep,Color("4fa49e"),Color("82bca4"),WATERLINE,Color("625b4a"),
			Color("906b4c"),Color("b69c59"),Color("b69c5900")])
	_sheet(points, colors, 18)
	_stream(points,[-1,-1,-1,-1,-0.3,0,0.05,0.23,0.64,1,1,0.64,0.23,0.04,0,-1,-1,-1],false)
	for i in 102:
		var y := rng.randf_range(0,SIZE.y)
		var x := bank_x(y) if i%2 else east_x(y)
		_gravel(Vector2(x,y),Vector2.RIGHT if i%2 else Vector2.LEFT)


# 在浅水里铺几簇卵石。颜色随水深变淡，水面只折射缓存中的河床。
func _gravel(p: Vector2, direction: Vector2) -> void:
	var spread := rng.randf_range(40,123)
	for i in 19:
		var depth := rng.randf()
		var stone := p + direction*(7+depth*spread) + direction.orthogonal()*rng.randf_range(-29,29)
		var r := rng.randf_range(2,11)*(1.15-0.43*depth)
		var fade := 0.63-0.49*depth
		oval(stone.x+1,stone.y+1,r,r*0.47,Color(0.15,0.3,0.29,fade))
		oval(stone.x-1,stone.y-1,r*0.82,r*0.38,Color(0.77,0.78,0.59,fade))


func _lake() -> void:
	# 湖岸内圈与脚底碰撞共用椭圆；外侧的卵石滩只做轻微扰动。
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 161:
		var angle := TAU*i/160.0
		var ray := Vector2.from_angle(angle)*RADII
		var ripple := 0.023*sin(angle*13)+0.018*sin(angle*29)
		var edge := 0.995+ripple*0.57+0.01*cos(angle*7)
		for ratio in [0.0,0.56,0.82+ripple,edge-0.057,edge,edge+0.01,edge+0.028,edge+0.065+ripple*0.5,edge+0.15+ripple]:
			points.append(LAKE+ray*ratio)
		colors.append_array([Color("194b68"),Color("286d81"),Color("389c99"),Color("80c5a6"),
			WATERLINE,Color("785d4b"),Color("c39f71"),Color("beaa70ad"),Color("68855800")])
	_sheet(points,colors,9)
	_stream(points,[1,0.89,0.53,0.2,0,-0.2,-1,-1,-1],true)
	for i in 40:
		var ray := RADII*Vector2.from_angle(i*2.4)
		var p := LAKE+ray
		_gravel(p,-ray.normalized())
		for j in rng.randi_range(3,9):
			var at := p + Vector2(rng.randf_range(-42,42),rng.randf_range(-21,21))
			_stone(at.x,at.y,rng.randf_range(4,22))
		if i%3 == 1:
			_reeds(p.x,p.y,rng.randf_range(0.66,1.12))


func _shoal() -> void:
	# 干沙、潮痕和水下的泥沙连续相接。透明边缘融入河床，波纹仍由上层水面折射。
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for y in range(892,1253,4):
		var x := _mud_edge(y)
		var silt := _silt(y)
		var wet := 21.0+5.2*sin(y*0.117)+7.0*cos(y*0.042)
		var taper := 31.0+126*silt
		for dx in [-116,-73,-46,-wet,-wet*0.49,-4,1,7,0.23*taper,0.49*taper,0.86*taper,1.35*taper]:
			points.append(Vector2(x+dx,y))
		for tint: Color in [Color("e8c99e00"),Color("f1d69d8e"),Color("d2ae79a3"),
				Color("b78a64be"),Color("92674dbb"),Color("7a543cc8"),Color("ba986eab"),
				Color("eed7a3bd"),Color("dabc83da"),Color("c6c697ce"),Color("91c5a986"),Color("66bfa800")]:
			colors.append(Color(tint,tint.a*silt))
	_sheet(points,colors,12)
	# 水流在芦苇根背面留下碎砾。独立的种子保证其他岸段的草石不随这里的细节改变。
	var shore := RandomNumberGenerator.new()
	shore.seed = 9127
	for i in 180:
		var y := shore.randf_range(920,1230)
		var x := _mud_edge(y)
		var dx := shore.randf_range(-65,21+116*_silt(y))
		var fade := 1.0-smoothstep(18,142,dx)
		var r := shore.randf_range(0.9,4.2)
		var at := Vector2(x+dx,y)
		var body := Color("9f7455").lerp(Color("44736b"),smoothstep(-4,42,dx))
		oval(at.x+1,at.y+1,r*1.35,r*0.63,Color(body,0.62*fade))
		oval(at.x,at.y,r,r*0.49,Color(0.95,0.87,0.64,0.67*fade))
	# 两侧各有几丛香蒲，中央留出上船的木板、岸边绳结与五人的落脚处。
	var piles := [Vector2(1650,972),Vector2(1706,1001),Vector2(1680,1154),Vector2(1735,1182)]
	for pile: Vector2 in piles:
		for i in 6:
			_stone(pile.x+(i-2.5)*11,pile.y+rng.randf_range(-9,7),rng.randf_range(3,12))
	for patch in [Vector3(1643,960,0.67),Vector3(1681,982,0.89),Vector3(1715,993,0.46),
			Vector3(1650,1169,0.43),Vector3(1688,1178,0.72),Vector3(1724,1184,0.64),Vector3(1749,1196,0.39)]:
		_reeds(patch.x,patch.y,patch.z)


func _stone(x: float,y: float,r: float) -> void:
	var h := r*rng.randf_range(0.46,0.94)
	var rock := Color("8c6a56").lerp(Color("536969"),rng.randf())
	oval(x+0.21*r,y+0.1*h,r*1.24,h*0.44,Color("372e3956"))
	draw_polygon([Vector2(x-r,y),Vector2(x-r*0.78,y-h*0.61),Vector2(x-r*0.25,y-h),
			Vector2(x+r*0.62,y-h*0.79),Vector2(x+r,y-h*0.24),Vector2(x+r*0.67,y+h*0.18),Vector2(x-r*0.59,y+h*0.19)],
			[rock,rock.lightened(0.32),rock.lightened(0.52),rock.lightened(0.16),rock.darkened(0.15),rock.darkened(0.28),rock])
	draw_line(Vector2(x-r*0.63,y-h*0.7),Vector2(x-r*0.23,y-h*0.88),Color("fff6c797"),minf(2,r*0.16),true)


func _reeds(x: float,y: float,s: float) -> void:
	var at := Vector2(x,y)
	_clumps.append(Transform2D(0,Vector2.ONE*s,0,at))
	oval(x,y+3,42*s,7*s,Color("153d385b"))
	for i in 5:
		var p := at+Vector2(sin(4.4*i)*22,2+i*4)*s
		draw_line(p,p+Vector2(16*s,-1),Color("54734e7d"),2.3*s,true)
		draw_line(p+Vector2(-13,2),p,Color("e6f9ce7d"),1.3*s,true)


func _sway() -> void:
	for i in _clumps.size():
		_rushes.draw_set_transform_matrix(_clumps[i])
		_rushes.draw_mesh(_stems[i%_stems.size()],null)


func _reed_mesh(seed_value: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var deep := Color("485434")
	var straw := Color("d2c467")
	for i in 28:
		var a := random.randf_range(-23,23)
		var h := random.randf_range(16,62)
		var b := a*1.97+random.randf_range(-10,10)
		var foot := Vector2(a,random.randf_range(-3,4))
		var joint := Vector2(lerpf(a,b,0.3),-h*0.58)
		var tip := Vector2(b,-h)
		var w := Vector2(random.randf_range(1.6,4.1),0)
		var middle := Color("7e8836").lerp(straw,random.randf_range(0.04,0.73))
		vertices.append_array([foot-w,joint-w,joint+w,foot-w,joint+w,foot+w,joint-w,tip,joint+w])
		colors.append_array([deep,middle,deep,deep,deep,deep,middle,straw,middle.darkened(0.19)])
	for i in 3:
		var tip := Vector2((i-1)*22+random.randf_range(-9,9),-random.randf_range(54,84))
		var foot := Vector2(tip.x*0.33,1)
		var w := Vector2(1.4,0)
		var axis := (tip-foot).normalized()
		vertices.append_array([foot-w,tip-w,tip+w,foot-w,tip+w,foot+w])
		colors.append_array([deep,deep,straw,deep,straw,deep])
		var head := tip-axis*9
		for j in 12:
			var p := Vector2.from_angle(TAU*j/12)
			var q := Vector2.from_angle(TAU*(j+1)/12)
			var edge := Color("723c28").lerp(Color("df9952"),maxf(0.0,p.dot(Vector2(0.72,0.69))))
			vertices.append_array([head,head+axis.orthogonal()*p.x*4+axis*p.y*10,
					head+axis.orthogonal()*q.x*4+axis*q.y*10])
			colors.append_array([Color("b76436"),edge,edge])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


func _banks() -> void:
	for i in 570:
		var y := rng.randf_range(0,SIZE.y)
		var x := _mud_edge(y) + rng.randf_range(-99,51)
		oval(x,y,rng.randf_range(2,8),rng.randf_range(1,3),
			Color("a2714566") if i%3 == 0 else Color("fff0b878"))
	for i in 110:
		var y := rng.randf_range(0,SIZE.y)
		var x := _mud_edge(y) + rng.randf_range(4,18)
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
