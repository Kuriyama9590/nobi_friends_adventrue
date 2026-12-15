extends "res://mill_town/landscape_paint.gd"

## 木梁与地板共用一套透视，门窗、墙面、挂织按房间更换。
const PALETTES := {
	"01":["b78052","8b4c32","dbb476","715643"],"02":["7d8b95","744036","e9bd66","4b6475"],
	"03":["c7955a","37736e","f0d38c","477776"],"05":["edbc83","c76344","fff0aa","aa5940"],
	"06":["87a6aa","4e728c","ece9be","53748b"],"07":["b67e5e","3e807f","f6bf63","3a726d"],
	"12":["d59068","a74436","dfc590","9a503e"],"17":["81a3aa","356675","e2dfbe","355c6a"]
}
var house := "05"
var upper := false
var lit := false
var close := false
var labels := []
var focus := ""
var flags: Dictionary
var font := SystemFont.new()


func _init() -> void:
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 700


func caption(text: String,x: float,y: float,size: int,c := CREAM) -> void:
	var start := roundf(x-font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*0.5)
	draw_string(font,Vector2(start,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)


func _draw() -> void:
	var palette: Array = PALETTES[house]
	var wall := Color(palette[0])
	var theme := Color(palette[1])
	var trim := Color(palette[2])
	var rug := Color(palette[3])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(house)*231+int(upper)
	draw_rect(Rect2(0,-66,1280,866),Color("382934"))
	wash(Rect2(52,0,1176,204),wall.darkened(0.34),wall.lightened(0.24))
	for i in 33:
		var x := 59+i*36
		draw_line(Vector2(x,0),Vector2(x,200),Color("58383535"),2)
		draw_line(Vector2(x+2,0),Vector2(x+2,200),Color("ffeabc45"),2)
	if house in ["02","17"] and not upper:
		for i in 6:
			for j in 12:
				box(Rect2(12+j*108+(i%2)*43,33*i-7,105,32),wall.lerp(STONE,rng.randf()),5,2,Color("665357"))
	for i in 12:
		var x := -50 if i%2 == 0 else -194
		var y := 185 + i*35
		while x < 1280:
			var w := rng.randi_range(220,404)
			var c := Color("a56341").lerp(Color("d8995c"),rng.randf_range(0.32,0.94))
			if house in ["02","17"]: c = c.lerp(STONE,0.49)
			if upper: c = c.lightened(0.08)
			slab(x,y,w,35,c,Color("754834"),1.6)
			draw_line(Vector2(x+1,y+2),Vector2(x+w-2,y+2),Color("ffdc8eaa"),1.7)
			for j in 6:
				var a := x+rng.randi_range(12,106)
				var b := y+rng.randi_range(6,32)
				arc_line([a,b,a+22,b-4,a+66,b+2,a+rng.randi_range(74,w-111),b],Color("63322529"),1.4)
			for edge in [x+9,x+w-9]: oval(edge,y+17,2.6,2,Color("673536b0"))
			x += w
	wash(Rect2(0,186,1280,51),Color("45213599"),Color("55263400"))
	for y in [14,178]: timber(Vector2(19,y),Vector2(1261,y),24,OAK)
	for x in [54,421,859,1226]:
		timber(Vector2(x,-5),Vector2(x,194),35,OAK)
		tack(x,166)
		if upper or house=="02":
			timber(Vector2(x,104),Vector2(x+95*signf(640-x),9),23,OAK)
			tack(x,109)
	for x in [37,1243]:
		timber(Vector2(x,0),Vector2(x,584),44,Color("764233"))
		for y in [67,155,420,534]: tack(x,y)
	_window(theme)
	if not close:
		for x in [103,1177]: _wall_detail(x,54,theme,trim)
	for x in [457,823]:
		_lamp(x,87)
		pot(x,199,1 if upper else 0)
	# 毛毯边缘的织带、菱纹和短流苏。
	var rx := 414 if not close else 196
	if close and house=="02": rx=122
	var ry := 277 if not close else 243
	var w := 1280-2*rx
	var h := 182 if not close else 324
	for i in range(12,w-4,12):
		for y in [ry,ry+h]:
			draw_line(Vector2(rx+i,y-9),Vector2(rx+i,y+9),trim,4,true)
	box(Rect2(rx,ry,w,h),rug,10,4,DARK)
	box(Rect2(rx+8,ry+7,w-16,h-14),rug,6,2,trim)
	for j in range(26,w-16,32):
		for y in [ry+19,ry+h-19]:
			var x := rx+j
			poly([x-9,y,x,y-5,x+9,y,x,y+5],trim,0)
	for j in [1,-1]:
		var side: float = 640+j*(w*0.5-23)
		for y in range(ry+39,ry+h-34,17): oval(side,y,3,2,trim)
	for i in 3:
		var r := 57 - 16*i
		poly([640-r,ry+h/2,640,ry+h/2-r*0.7,640+r,ry+h/2,640,ry+h/2+r*0.7],rug,2,Color(trim,0.72))
	if not close:
		for x in [505,775]:
			for dir in [-1,1]:
				arc_line([x-41,369,x-24,369+dir*23,x+24,369+dir*23,x+41,369],Color(trim,0.38),2)
			shape(Art.star(Vector2(x,369),13,4,0.31),Color(trim,0.70),0)
	if lit:
		draw_rect(Rect2(0,187,1280,407),Color("161b4048"))
		for x in [457,823]:
			for i in 11: oval(x,214,121-i*9,58-i*4,Color("ffb14d08"))
	else:
		draw_polygon([Vector2(538,190),Vector2(749,190),Vector2(572,582),Vector2(248,582)],
			[Color("ffefb05c"),Color("ffefb04a"),Color("ffeab500"),Color("ffedc600")])
		for i in 27:
			oval(rng.randf_range(369,758),rng.randf_range(164,428),1.6,1.6,Color("ffffb995"))
	if close:
		wash(Rect2(0,0,1280,320),Color("33213993"),Color("3321390a"))
		_tag(640,41,focus)
	else:
		if not upper:
			stair(640,554,181)
			_tag(640,555,"出门")
		for i in labels.size():
			_tag([260,1020,210,1070][i],226 if i<2 else 511,labels[i])


func _wall_detail(x: float,y: float,theme: Color,trim: Color) -> void:
	# 后窗两侧各留半扇窄墙，挂本行当的用具。
	draw_set_transform(Vector2(x,y))
	for i in 4: oval(1,39,31-i*3,57-i*4,Color("4e2a2b0f"))
	match house:
		"01","05":
			# 晒麦与香草倒挂在木钉上。
			for i in range(-2,3):
				var p := Vector2(i*10,67+18*cos(i*0.82))
				line(Vector2(0,0),p,OAK,3)
				for j in 5:
					var q := p+Vector2((6 if j%2 else -6),-j*6)
					oval(q.x,q.y,6,9,SUN if house=="01" else GRASS,1.2)
			arc_line([-15,20,-5,25,5,25,15,20],RUST,5)
			tack(0,0)
		"07":
			line(Vector2(0,-8),Vector2(0,91),GOLD,5)
			for i in 6:
				oval(0,30,24-i*2,28-i*2,Color.TRANSPARENT,3,HONEY if i%2 else SUN)
			oval(0,82,7,14,JADE,2)
			tack(0,-6)
		"12":
			for i in 2:
				var h := -5+48*i
				slab(-22,h,44,44,CREAM)
				shape(Art.star(Vector2(0,h+22),17,4+i,0.44),RUST,1.2)
				tack(0,h+3)
		_:
			poly([-22,-7,22,-7,22,78,0,98,-22,78],theme,2)
			draw_polyline([Vector2(-17,3),Vector2(-17,74),Vector2(0,89),Vector2(17,74),Vector2(17,3)],trim,2,true)
			timber(Vector2(-28,-6),Vector2(28,-6),8)
			match house:
				"06":
					slab(-15,27,30,22,CREAM)
					poly([-15,27,15,27,0,41],SUN,1.2)
					oval(0,41,4,4,RUST)
				"17":
					for i in 6:
						var axis := Vector2.from_angle(i*PI/3+PI/6)
						line(Vector2(0,37),Vector2(0,37)+axis*15,CREAM,3)
						oval(axis.x*15,37+axis.y*15,2,2,CREAM)
				"02":
					oval(0,50,4,6,SUN,1.2)
					curve([-14,45,-7,36,-13,21,0,21,13,21,7,36,14,45,9,49,-9,49,-14,45],GOLD,1.8)
				_: shape(Art.star(Vector2(0,36),16,5,0.6),trim,1.4)
	draw_set_transform(Vector2.ZERO)


func _window(theme: Color) -> void:
	box(Rect2(505,23,270,151),OAK,15,4)
	wash(Rect2(515,32,250,132),Color("19294b" if lit else "78bfcd"),Color("775475" if lit else "fff0ac"))
	oval(700,62,18,18,CREAM)
	if lit: oval(708,58,15,15,Color("303558"))
	for i in 5:
		var x := 515+i*50
		var y := 118+14*sin(i*4.7)
		poly([x,y,x+25,y-33,x+50,y,x+50,164,x,164],Color("365870" if lit else "8eac87"),0)
		slab(x+5,y,40,164-y,Color("42384d" if lit else "f6cb94"),WOOD,0)
		poly([x,y,x+24,y-22,x+50,y],theme,2)
		slab(x+20,y+9,12,19,SUN if lit else BLUE)
	for x in [516,596,684,764]: timber(Vector2(x,29),Vector2(x,166),8)
	timber(Vector2(514,88),Vector2(766,88),7)
	timber(Vector2(494,171),Vector2(786,171),15)
	for side in [-1,1]:
		draw_set_transform(Vector2(640,0),0,Vector2(side,1))
		curve([137,24,121,52,104,102,119,156,142,164,162,151,154,139,142,81,156,49,147,24],theme,2)
		arc_line([111,110,123,114,141,117,151,110],SUN,5)
		draw_set_transform(Vector2.ZERO)


func _lamp(x: float, y: float) -> void:
	for i in 6: oval(x,y,72-i*8,81-i*9,Color("ffdc6e13"))
	line(Vector2(x,9),Vector2(x,y-15),DARK,4)
	box(Rect2(x-13,y-17,26,38),SUN,6,2)
	oval(x,y,9,15,Color("fffcc6"))
	for offset in [-17,20]: box(Rect2(x-18,y+offset-4,36,8),GOLD,3,2)


func _tag(x: float,y: float,text: String) -> void:
	var lit_tag := focus == text
	var w := maxi(86,text.length()*19+42)
	box(Rect2(x-w*0.5,y-17,w,35),GOLD if lit_tag else BLUE,13,2,DARK)
	caption(text,x,y+6,18,DARK if lit_tag else CREAM)
	for edge in [-1,1]: oval(x+edge*(w*0.5-11),y,2,2,SUN)
