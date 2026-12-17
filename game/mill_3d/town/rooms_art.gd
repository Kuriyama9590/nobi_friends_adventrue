extends "res://mill_3d/town/landscape_paint.gd"

## 木梁与地板共用一套透视，门窗、墙面、挂织按房间更换。
const Etch = preload("res://mill_3d/town/etching.gd")
const Dressing = preload("res://mill_3d/town/room_dressing.gd")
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
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	# 留在场景上下缘的暗部沿用橡木，不把空白处做成常驻提示栏。
	wash(Rect2(0,-66,1280,866),Color("142a30"),Color("0f1a24"))
	for y in [-66,600]:
		var edge := Rect2(0,y,1280,136 if y>0 else 66)
		draw_texture_rect_region(Craft.sheet(Craft.SURFACES),edge,Rect2(643,636,590,218),Color("90766a41"))
		wash(edge,Color("0c141ace"),Color("1b222900"))
	var stonework := house in ["02","17"] and not upper
	var pillars := [54,421,859,1226]
	# 石屋保留错缝，其余的店铺在柱间抹灰。冷暖仍随各家原有的墙色。
	wash(Rect2(52,0,1176,204),wall.darkened(.23),wall.lightened(.36))
	if stonework:
		for i in 6:
			for j in 12:
				box(Rect2(12+j*108+(i%2)*43,33*i-7,106,32),wall.lerp(STONE,rng.randf()*.65).lightened(.16),4,1,Color("6f6460"))
	for i in 3:
		var a: int = pillars[i]
		var b: int = pillars[i+1]
		var tint := Color.WHITE.lerp(wall,.34)
		tint.a = .26 if stonework else .76
		Craft.surface(self,[Vector2(a,0),Vector2(b,0),Vector2(b,186),Vector2(a,186)],
			Craft.LIME,[tint.darkened(.2),tint.darkened(.29),tint,tint],i%2==1)
	wash(Rect2(52,26,1176,71),Color("321c2366"),Color("60372b00"))
	# 每条地板只取一块木料的内侧，降低纹理反差，避开自带板缝。
	for i in 12:
		var x := -50 if i%2 == 0 else -194
		var y := 185 + i*35
		while x < 1280:
			var w := rng.randi_range(220,404)
			var c := Color("cb9864").lerp(Color("efc892"),rng.randf_range(.18,.91))
			if house in ["02","17"]: c = c.lerp(STONE,0.49)
			if upper: c = c.lightened(0.08)
			var plank := Rect2(x,y,w,35)
			draw_rect(plank,c)
			var src := Rect2(643+rng.randi_range(0,83),638+78*rng.randi_range(0,7),501,56)
			draw_texture_rect_region(Craft.sheet(Craft.SURFACES),plank,src,Color("ffffff65"))
			draw_rect(plank,Color("573522ae"),false,1.4)
			draw_line(Vector2(x+1,y+2),Vector2(x+w-2,y+2),Color("ffe5ad6a"),1.2)
			for edge in [x+9,x+w-9]: oval(edge,y+17,2.1,1.6,Color("533625a0"))
			x += w
	wash(Rect2(0,186,1280,51),Color("45213599"),Color("55263400"))
	for y in [14,178]: Craft.beam(self,Vector2(19,y),Vector2(1261,y),24)
	for x in pillars:
		Craft.beam(self,Vector2(x,-5),Vector2(x,194),35)
		for y in [17,176]:
			wash(Rect2(x-18,y-4,36,9),Color("c39a59"),Color("64412d"))
			tack(x,y)
		tack(x,166)
		if upper or house=="02":
			Craft.beam(self,Vector2(x,104),Vector2(x+95*signf(640-x),9),23)
			tack(x,109)
	for x in [37,1243]:
		Craft.beam(self,Vector2(x,0),Vector2(x,584),44)
		for y in [67,155,420,534]: tack(x,y)
	_window(theme)
	if not close:
		Dressing.draw_room(self,house,upper,lit)
	for x in [457,823]:
		_lamp(x,87)
		pot(x,199,1 if upper else 0)
	# 毛毯边缘的织带、菱纹和短流苏。
	var rx := 414 if not close else 196
	if close and house=="02": rx=122
	var ry := 277 if not close else 243
	var w := 1280-2*rx
	var h := 182 if not close else 324
	var rug_area := Rect2(rx-22,ry-4,w+44,h+8)
	Craft.part(self,Craft.RUG,Rect2(rug_area.position+Vector2(3,5),rug_area.size),Color("311f29a5"))
	if house in ["05","01","12"]:
		Craft.part(self,Craft.RUG,rug_area,Color.WHITE.lerp(rug,.16))
	else:
		box(Rect2(rx,ry,w,h),rug.darkened(.19),4,3,trim)
		Craft.part(self,Craft.RUG,rug_area,Color("ffffff63"))
		Etch.outline(self,Rect2(rx+9,ry+8,w-18,h-16),6,Color(trim,.59))
	if lit:
		draw_rect(Rect2(0,187,1280,407),Color("161b4048"))
		for x in [457,823]:
			halo(Vector2(x,214),Vector2(184,92),Color("ffc67391"))
	else:
		halo(Vector2(565,239),Vector2(364,254),Color("ffda9555"))
		for j in 3:
			var x := 527+j*78
			draw_polygon([Vector2(x,190),Vector2(x+70,190),Vector2(x-106,560),Vector2(x-199,560)],
				[Color("ffefb033"),Color("ffefb02d"),Color("ffeab500"),Color("ffedc600")])
		for i in 27:
			oval(rng.randf_range(369,758),rng.randf_range(164,428),1.6,1.6,Color("ffffb995"))
	if close:
		wash(Rect2(0,0,1280,320),Color("33213993"),Color("3321390a"))
	elif not upper:
		halo(Vector2(640,573),Vector2(156,34),Color("321721ab"))
		for i in 3:
			var half := 89+i*8
			var y := 560+i*10
			Craft.beam(self,Vector2(640-half,y),Vector2(640+half,y),12,Color(1.42,1.34,1.25))
			for side in [-1,1]: tack(640+side*(half-10),y)
	# 室内地板与边梁有厚度，中央门槛的地板仍通到出口。
	Craft.beam(self,Vector2(0,599),Vector2(1280,599),16,Color("897c79"))
	if not close and not upper:
		Craft.beam(self,Vector2(523,594),Vector2(757,594),13,Color(1.14,1.09,1.04))
	wash(Rect2(0,607,1280,52),Color("080c16ae"),Color("080c1600"))


func _window(theme: Color) -> void:
	var pane := Rect2(515,29,250,136)
	wash(pane,Color("132947" if lit else "86bad0"),Color("956e80" if lit else "ffe9b1"))
	halo(Vector2(711,58),Vector2(79,65),Color("cedafa85") if lit else Color("fff6bfc2"))
	if lit:
		oval(711,58,10,10,Color("fff8caeb"))
		oval(715,55,9,9,Color("435474"))
		for i in 21:
			oval(524+posmod(i*37,228),35+posmod(i*23,42),.83,.83,Color("fff4ceb2"))
	else:
		for i in 9:
			halo(Vector2(549+16*i,53+7*sin(i*.8)),Vector2(44,14),Color("fff6e5a0"))
	# 远坡、山脊薄雾、近处的斜屋顶逐层加深。最外层玻璃统一反光。
	for j in 2:
		var ridge := PackedVector2Array([Vector2(515,165)])
		for i in 51:
			var y := 81+j*22+8*sin(i*.16+j*3.)+5*sin(i*.31)+2*sin(i*1.8)
			ridge.append(Vector2(515+i*5,y))
		ridge.append(Vector2(765,165))
		draw_colored_polygon(ridge,Color("2e4460") if lit else Color("87a5a3").darkened(.12*j))
		halo(Vector2(640,101+j*17),Vector2(178,37),Color("aea8bd45") if lit else Color("fff6cbaa"))
	for i in 4:
		var x := 514+i*63
		var y := 136+8*sin(i*4.7)
		var c := Color("827b9b") if lit else Color("eee1ca")
		draw_texture_rect_region(Craft.sheet(Craft.SURFACES),Rect2(x,y,64,166-y),Craft.LIME,c)
		if i%2==0: Craft.part(self,Craft.CHIMNEY,Rect2(x+9,y-45,13,26),c)
		Craft.surface(self,[Vector2(x,y-28),Vector2(x+64,y-28),Vector2(x+64,y),Vector2(x,y)],
			Craft.CLAY if i%2==0 else Craft.SLATE,[c,c,c.darkened(.21),c.darkened(.17)])
		Craft.part(self,Craft.DORMER,Rect2(x+18,y-35,39,30),c)
		for u in [x+8,x+42]:
			Craft.part(self,Craft.WINDOW,Rect2(u,y+5,16,14),c)
			if lit: halo(Vector2(u+8,y+12),Vector2(13,13),Color("ffcf74dc"))
	wash(pane,Color("6a889038" if lit else "fcf6e441"),Color("25406465" if lit else "fce3aa5c"))
	for x in [570,646,731]:
		draw_polygon([Vector2(x,30),Vector2(x+16,30),Vector2(x-36,163),Vector2(x-51,163)],
			[Color("fffcdf38"),Color("fffcdf22"),Color("fffcdf00"),Color("fffcdf05")])
	for x in [516,596,684,764]: Craft.beam(self,Vector2(x,29),Vector2(x,166),9)
	Craft.beam(self,Vector2(514,88),Vector2(766,88),8)
	Craft.beam(self,Vector2(494,171),Vector2(786,171),16)
	for side in [-1,1]:
		draw_set_transform(Vector2(640,0),0,Vector2(side,1))
		halo(Vector2(145,91),Vector2(53,111),Color("21172bc1"))
		# 束带处收紧，上半部斜垂，下摆呈扇状散开。
		for j in 12:
			var a := 112+j*4.
			var b := 125+j*2.
			var d := 118+j*3.7
			var c := theme.lightened(.19) if j%3==0 else theme if j%3==1 else theme.darkened(.33)
			draw_polygon([Vector2(a,25),Vector2(a+4.4,25),Vector2(b+2.4,110),Vector2(b,110)],
				[c.darkened(.35),c.darkened(.33),c,c.lightened(.06)])
			draw_polygon([Vector2(b,110),Vector2(b+2.4,110),Vector2(d+4,153+3*sin(j+1)),Vector2(d,153+3*sin(j))],
				[c.darkened(.38),c.darkened(.4),c,c])
		arc_line([124,109,131,113,140,113,149,109],Color("613320"),6)
		arc_line([124,108,131,112,140,112,149,108],Etch.BRASS,3.5)
		Etch.glint(self,Vector2(137,111),5.)
		draw_set_transform(Vector2.ZERO)


func _lamp(x: float, y: float) -> void:
	var lamp := Rect2(x-21,y-48,42,84)
	halo(Vector2(x,y),Vector2(99,117),Color("ffcf6ace") if lit else Color("ffdb8b7c"))
	line(Vector2(x,15),Vector2(x,lamp.position.y+3),DARK,3)
	tack(x,15)
	Craft.part(self,Craft.LAMP,lamp)
	halo(Vector2(x,y+1),Vector2(27,36),Color("ffe89fbb") if lit else Color("fff0bc51"))


func _tag(x: float,y: float,text: String) -> void:
	var lit_tag := focus == text
	var w := maxi(86,text.length()*19+42)
	Etch.plate(self,Rect2(x-w*.5,y-18,w,36),Etch.AMBER if lit_tag else Etch.ENAMEL,7.)
	caption(text,x,y+6,18,Etch.DEEP if lit_tag else Etch.IVORY)
	for edge in [-1,1]:
		Etch.glint(self,Vector2(x+edge*(w*.5-12),y),3.7,Etch.WARM if lit_tag else Etch.GLEAM)
