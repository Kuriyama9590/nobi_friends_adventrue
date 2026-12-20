extends Node2D

## 服饰随头、颈和身体骨骼，绘图只在换款或转身时更新。
const COLORS = ["原色","海盐","莓果","可可"]
const SWATCH = [
	["d8404d","24685b","4880ac","6d7db1","e99035"],
	["2d8e9e","4586bd","74b7c9","41649b","519aad"],
	["ae3556","c05265","e0869c","8c4973","c14061"],
	["875346","955e3c","b97646","8b6058","e69d49"]]
const LABELS = ["帽子","领饰","上衣","发饰"]
const STYLES = [
	["不戴","圣诞帽","小鹿角","松果帽","冬青冠","雪绒帽","茶会礼帽","星月冠"],
	["取下","红围巾","蝴蝶结","松针围巾","金铃铛","海盐披肩"],
	["原样","浆果袄","雪松衫","水手服","蜂蜜背带","雪花斗篷"],
	["摘下","小雏菊","草莓夹","流星","双叶结"]]
const INK = "452f38"
const CREAM = "fff6db"
const RED = "d8404d"
const GOLD = "ffbe49"
const FIR = "24685b"
const BLUE = "4880ac"
var slot := 0
var style := 0
var back := false
var dye := 0

func fit(value: int, rear: bool, tone: int) -> void:
	if style==value and back==rear and dye==tone: return
	dye = tone
	style = value
	back = rear
	visible = style>0
	queue_redraw()

func tint(c: String) -> Color:
	var i: int = SWATCH[0].find(c)
	return Color(SWATCH[dye][i] if i>=0 else c)

func dot(x,y,r,c,w=0.) -> void:
	if w: draw_circle(Vector2(x,y),r+w,Color(INK),true,-1,true)
	draw_circle(Vector2(x,y),r,tint(c),true,-1,true)

func line(x,y,u,v,c,w) -> void:
	draw_line(Vector2(x,y),Vector2(u,v),tint(c),w,true)
	dot(x,y,w*.5,c)
	dot(u,v,w*.5,c)

func cloth(coords: Array, c: String, width:=4.) -> void:
	var points := PackedVector2Array()
	for k in range(0,coords.size(),2): points.append(Vector2(coords[k],coords[k+1]))
	points.append(points[0])
	draw_colored_polygon(points,tint(c))
	if width>0: draw_polyline(points,Color(INK),width,true)

func star(x,y,r,c=GOLD) -> void:
	var poly := []
	for i in 10:
		var p: Vector2 = Vector2.UP.rotated(i*PI/5)*r*(1. if i%2==0 else .53)
		poly.append(x+p.x)
		poly.append(y+p.y)
	cloth(poly,c,2.)

func bow(x,y,c) -> void:
	for s in [-1,1]:
		cloth([x,y-4,x+s*18,y-14,x+s*25,y-12,x+s*27,y-2,x+s*23,y+12,x+s*17,y+14,x,y+5],c,3.)
		line(x+s*9,y,x+s*16,y-2,CREAM,2.6)
	dot(x,y,7,GOLD,2.6)

func _draw() -> void:
	if not style: return
	match slot:
		0: _cap()
		1: _collar()
		2: _coat()
		3: _pin()

func _cap() -> void:
	match style:
		2:
			for c in [INK,"b97141"]:
				var w := 16 if c==INK else 9
				for s in [-1,1]:
					line(s*35,-5,s*55,-39,c,w)
					line(s*55,-39,s*52,-64,c,w)
					line(s*45,-23,s*31,-43,c,w)
					line(s*54,-34,s*73,-46,c,w)
			for s in [-1,1]: dot(s*36,-5,11,RED,3)
			bow(36,-4,FIR)
		3,5:
			var c := FIR if style==3 else BLUE
			var dome := []
			for k in 25:
				var a := PI*k/24.
				dome.append(-49*cos(a))
				dome.append(-58*sin(a))
			cloth(dome,c,4.)
			for j in range(-2,3):
				var x := 16*j
				cloth([x-7,-24,x,-33,x+7,-24,x,-15],CREAM,0.)
			dot(0,-64,15,CREAM,3)
			line(-46,0,46,0,INK,27)
			line(-46,0,46,0,CREAM,19)
			for j in range(-5,6): line(j*9,-6,j*9,6,"dfbda2",2.5)
		4:
			for i in 11:
				var a := (i-5)*.212
				dot(74*sin(a),-33+32*cos(a),14,"36906a" if i%2 else FIR,2.7)
				if not i%3: dot(74*sin(a),-32+32*cos(a),7,RED,1.8)
			bow(0,3,RED)
		6:
			cloth([-38,-65,38,-65,30,0,-30,0],"37445d")
			cloth([-32,-25,32,-25,30,-7,-30,-7],RED,2.)
			line(-47,0,47,0,INK,18)
			line(-47,0,47,0,"415473",11)
			star(23,-17,13)
		7:
			cloth([-45,-40,-19,-21,0,-60,19,-21,45,-40,35,1,-35,1],GOLD)
			for x in [-45,0,45]: dot(x,-42 if x else -59,6,CREAM,2.8)
			dot(0,-15,9,RED,2)
			line(-30,-5,30,-5,"fff1a2",4)

func _collar() -> void:
	match style:
		1:
			cloth([-36,3,-57,24,-47,31,-33,31,-20,12],RED)
			cloth([-48,-9,0,-2,47,-9,47,8,11,16,-28,14,-48,7],RED)
			dot(30,4,6,GOLD,2)
			line(-49,20,-39,26,CREAM,3)
		2: bow(0,7,RED)
		3:
			cloth([-33,3,-55,26,-46,33,-31,31,-16,10],FIR)
			line(-41,19,-33,25,CREAM,4)
			cloth([-49,-9,-14,-3,12,-3,48,-9,48,6,25,14,0,16,-25,14,-49,7],FIR)
			for x in [-36,-18,0,18,36]: line(x,1,x-3,8 if abs(x)<35 else 5,CREAM,3)
		4:
			line(-39,0,38,0,INK,13)
			line(-39,0,38,0,RED,8)
			dot(0,11,12,GOLD,2.7)
			line(-6,12,6,12,INK,2.5)
			dot(0,17,2.9,INK)
		5:
			cloth([-46,-7,0,0,46,-7,38,14,15,21,0,11,-15,21,-38,14],CREAM)
			line(-31,11,-15,16,BLUE,3)
			line(31,11,15,16,BLUE,3)
			star(0,8,10)

func _coat() -> void:
	var c: String = ["",RED,FIR,BLUE,"e99035","6d7db1"][style]
	var hem := 50 if style==5 else 41
	cloth([-34,-14,34,-14,hem,17,hem-2,25,hem-9,28,0,31,-hem+9,28,-hem+2,25,-hem,17],c,3.4)
	line(-hem+8,23,hem-8,23,CREAM,6)
	if back: return
	match style:
		1:
			line(0,-3,0,22,CREAM,6)
			for y in [4,15]: dot(0,y,3,GOLD,1)
		2,5:
			for i in range(-2,3):
				var x := i*13
				cloth([x-5,11,x,5,x+5,11,x,17],CREAM,0.)
		3:
			cloth([-32,-6,0,10,32,-6,23,8,0,18,-23,8],CREAM,2.)
			bow(0,6,RED)
		4:
			for s in [-1,1]:
				line(22*s,-8,15*s,13,"804831",7)
				dot(15*s,11,4,GOLD,1.)

func _pin() -> void:
	match style:
		1:
			for j in 6:
				var a := TAU*j/6.
				dot(cos(a)*12,sin(a)*12,8,CREAM,2)
			dot(0,0,8,GOLD,2)
		2:
			cloth([-16,-9,-9,-16,1,-14,13,-16,18,-5,14,7,0,19,-13,8],RED)
			for x in [-7,0,7]: dot(x,5 if x==0 else -3,2,CREAM)
			star(0,-14,10,FIR)
		3:
			line(-23,12,2,3,INK,12)
			line(-23,12,2,3,"fa9052",7)
			star(3,0,18)
		4: bow(0,0,"d05a68")
