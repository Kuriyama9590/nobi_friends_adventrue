extends "res://old_boat/story_trim.gd"

## 两册共用弧形书口和书脊。启示之书用暖纸，收藏册用靛蓝烫金绒面。
var collection := false
const BLUE := Color("1b2c4c")
const VELVET := Color("39355c")
const BERRY := Color("984762")


func _init(velvet := false) -> void:
	collection = velvet


func _draw() -> void:
	var cover := VELVET if collection else TEAL
	for i in 7:
		box(Rect2(-542-i*2,-290+i*3,1084+i*4,600),Color("110d271c"),32)
	box(Rect2(-540,-304,1080,608),cover,26,5,COCOA)
	box(Rect2(-535,-299,1070,598),cover,23,2,GOLD)
	box(Rect2(-528,-293,1056,586),cover,18,1,GILT)
	box(Rect2(-33,-305,66,619),cover.darkened(0.28),11,3,BRASS)
	for side in [-1,1]:
		draw_set_transform(Vector2.ZERO,0,Vector2(side,1))
		_page(side)
	draw_set_transform(Vector2.ZERO)
	for y in [-244,-153,0,153,244]:
		arc_line([-9,y-12,-2,y-16,2,y-16,9,y-12],BRASS,4)
		arc_line([-9,y-12,-2,y-16,2,y-16,9,y-12],GILT,2)
	poly([-14,-298,14,-298,14,-215,0,-227,-14,-215],BERRY,2,BRASS)
	for x in [-10,10]:
		draw_dashed_line(Vector2(x,-296),Vector2(x,-226),GOLD,1,4)
	shape(Art.star(Vector2(0,-249),10,5,0.54),GILT,1.4,BRASS)
	# 丝带垂下的星坠
	for i in 7:
		oval(0,288+5*i,2.7,3,GOLD,1,BRASS)
	shape(Art.star(Vector2(0,324),18,8,0.62),GILT,2,BRASS)
	jewel(Vector2(0,324),9,JADE)


func _page(side: int) -> void:
	var paper := Art._curve([0,-260,112,-300,336,-263,493,-279,
		509,-280,511,-274,511,-261, 513,-75,503,116,511,249,
		512,265,504,265,486,265, 324,279,150,236,0,279, 3,119,-2,-77,0,-260])
	for j in range(5,0,-1):
		draw_set_transform(Vector2(side*j*2,j*4),0,Vector2(side,1))
		shape(paper,Color("eaba6d") if j%2 else Color("fff1b0"),2.1,BRASS)
	draw_set_transform(Vector2.ZERO,0,Vector2(side,1))
	shape(paper,BLUE if collection else IVORY,2,GOLD)
	if collection:
		for i in 15:
			oval(254,-31,244-i*10,226-i*10,Color("7866a00a"))
		for i in 110:
			var p := Vector2(20+fmod(77.51*i,461),-240+fmod(i*57.82,472))
			oval(p.x,p.y,1.2 if i%2 else 0.8,1.0,Color("ffe5986a"))
			if i%11 == 0: sparkle(p.x,p.y,5,GILT)
		for radius in [183,191,207,224]:
			draw_arc(Vector2(250,-6),radius,0,TAU,140,Color("fcca6930"),1.2,true)
		for i in 60:
			var v := Vector2.from_angle(i*TAU/60)
			line(Vector2(250,-6)+v*191,Vector2(250,-6)+v*(203 if i%5 else 219),Color("fac77564"),1.3)
	else:
		for i in 18:
			box(Rect2(14+i,-245+i,468-i*2,479-i*2),Color("fffefd08"),44)
	for j in 18:
		var a := 0.054*(1-j/18.0)
		box(Rect2(0,-258,3+j*2.5,531),Color(0.22,0.07,0.08,a),0)
	for inset in [0,6]:
		var ink := GILT if collection else Color("dda673")
		arc_line([25,-239+inset,162,-266+inset,333,-234+inset,487,-251+inset,482-inset,-87,
			482-inset,118,487-inset,238,351,253-inset,186,216-inset,26,250-inset],ink,1.7 if inset==0 else 1.0)
		line(Vector2(26+inset,-239),Vector2(26+inset,247),ink,1.6)
	for v in [-1,1]:
		draw_set_transform(Vector2(485*side,-247 if v==1 else 236),0,Vector2(-side,v))
		_corner()
		draw_set_transform(Vector2(28*side,-239 if v==1 else 246),0,Vector2(side*0.60,v*0.60))
		_corner()
	draw_set_transform(Vector2(484*side,-5),0,Vector2(side,1))
	for y in [-22,22]: sparkle(0,y,6,GOLD)
	poly([0,-20,12,0,0,20,-12,0],GOLD,1.5,BRASS)
	jewel(Vector2.ZERO,9,BERRY if collection else JADE)


func _corner() -> void:
	var path := [0,111,8,90,1,63,23,49,47,34,48,79,29,66,15,54,48,25,64,25,101,24,75,2,112,1]
	arc_line(path,BRASS,4.6)
	arc_line(path,GILT,2.1)
	for i in 2:
		# 两道花枝各沿一条书边生长。
		for n in 4:
			var x := 19+n*20
			var y := 12+4*sin(n*2.4)
			var p := Vector2(y,x) if i else Vector2(x,y)
			var tip := Vector2(14,13) if i else Vector2(13,14)
			var normal := Vector2(-tip.y,tip.x)*0.4
			var leaf := PackedVector2Array([p,p+tip/2+normal,p+tip,p+tip/2-normal])
			shape(leaf,SEA if n%2 else GOLD,1.4,BRASS)
			line(p,p+tip,GILT,1.4)
			oval(p.x-3,p.y-3,2.4,2.4,IVORY,1,BRASS)
	for i in 8:
		var p := Vector2(10,10)+Vector2.from_angle(i*PI/4)*13
		oval(p.x,p.y,6,6,JADE if i%2 else GOLD,1.3,BRASS)
	jewel(Vector2(10,10),10,BERRY if collection else SEA)
	sparkle(56,55,12,GOLD)
	if collection:
		for d in [0,5]:
			arc_line([13+d,150,7+d,124,46,116,26+d,94,15,80,12,111,30,110],GOLD,1.6)
			arc_line([147,12+d,109,6+d,134,55,89,38,75,31,93,22,95,34],GILT,1.5)
		for j in 7:
			var angle := j*0.18+0.21
			var p := Vector2.from_angle(angle)*73
			oval(p.x,p.y,2.5,2.5,GILT,1,BRASS)
		jewel(Vector2(21,107),6,JADE)
		jewel(Vector2(108,20),6,JADE)
