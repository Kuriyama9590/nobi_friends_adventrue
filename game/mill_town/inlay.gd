extends "res://old_boat/story_trim.gd"

## 探索和交谈各占一层。纸面、黄铜压边和时辰盘用矢量重画。
const PINE := Color("163b40")
const HAZEL := Color("895837")
const WHEAT := Color("edc27a")
var minute := 540
var music := false
var emblem := "mill"


func _plate(r: Rect2,paper := false,radius := 22) -> void:
	box(r.grow(1.5),Color("23182162"),radius+2)
	box(Rect2(r.position+Vector2(0,4),r.size),Color("3926328a"),radius)
	box(r,HAZEL,radius,1.5,Color("593739"))
	box(r.grow(-2),WHEAT,radius-2)
	box(r.grow(-4),Color("f7e4bb") if paper else PINE,radius-4)
	box(r.grow(-7),Color("fff4d9") if paper else Color("214950"),radius-6,1,Color("dfa858") if paper else Color("73918b"))
	line(r.position+Vector2(radius,3),Vector2(r.end.x-radius,r.position.y+3),Color("fff7c882"),1.6)


func _watch() -> void:
	_plate(Rect2(29,5,314,76),false,25)
	line(Vector2(207,21),Vector2(207,64),Color("d7b78590"),1.2)
	oval(44,46,45,45,Color("26182666"))
	oval(44,42,44,44,WHEAT,2,HAZEL)
	oval(44,42,40,40,PINE,2,GILT)
	oval(44,42,33,33,Color("2a5364") if minute<360 or minute>=1080 else Color("4c948e"),1,WHEAT)
	for j in 24:
		var d:=Vector2.from_angle(j*PI/12)
		var at:=Vector2(44,42)
		line(at+d*36,at+d*(31 if j%6==0 else 34),GILT,1.4)
	var angle:=minute*TAU/1440.0+PI*.5
	var at:=Vector2(44,42)+Vector2.from_angle(angle)*29
	oval(at.x,at.y,4.7,4.7,CORAL,1.6,IVORY)
	if minute<360 or minute>=1080:
		oval(42,42,16,16,GILT)
		oval(49,36,14,14,Color("2a5364"))
		sparkle(56,49,5,GILT)
		sparkle(52,33,3,IVORY)
	else:
		for j in 8:
			var d:=Vector2.from_angle(j*PI/4)
			line(Vector2(44,42)+d*16,Vector2(44,42)+d*21,WHEAT,2.3)
		oval(44,42,12,12,GOLD,1.5,GILT)
		oval(40,38,5,4,Color("fffac4"))
	sparkle(204,41,4,GILT)


func _crest() -> void:
	oval(75,87,51,51,Color("eed09a"),2,HAZEL)
	oval(75,87,46,46,Color("225e61"),2,IVORY)
	oval(75,87,41,41,Color("337576"),1,Color("a8c99f"))
	for side in [-1,1]:
		draw_set_transform(Vector2(75+side*34,120),0,Vector2(side,1))
		arc_line([0,0,10,-6,17,-19,16,-32],WHEAT,2)
		for i in 3:
			var p:=Vector2(9+i*4,-8-i*9)
			curve([p.x,p.y,p.x+1,p.y-9,p.x+7,p.y-10,p.x+13,p.y-10,p.x+9,p.y-5,p.x+8,p.y,p.x,p.y],JADE,1,PINE)
	draw_set_transform(Vector2(75,87))
	match emblem:
		"bread":
			draw_set_transform(Vector2(75,87),-.37)
			oval(0,2,32,19,BRASS,2,COCOA)
			oval(0,-1,31,17,GOLD,1.5,GILT)
			for i in [-13,0,13]: arc_line([i-3,-13,i-8,-9,i-5,-3,i+1,2],IVORY,3.6)
		"letter":
			box(Rect2(-29,-20,58,41),IVORY,5,2,HAZEL)
			line(Vector2(-27,-17),Vector2(0,2),BRASS)
			line(Vector2(0,2),Vector2(27,-17),BRASS)
			oval(0,3,7,7,CORAL,1.3,HAZEL)
		"leaf":
			curve([-23,20,-19,-15,1,-28,25,-24,26,1,12,20,-23,20],JADE,2,GILT)
			line(Vector2(-24,24),Vector2(13,-12),IVORY,2)
		"water":
			curve([0,-30,3,-23,23,-8,21,9,17,34,-18,34,-21,9,-26,-7,-6,-22,0,-30],Color("72c8d2"),2,GILT)
			arc_line([-12,-3,-15,5,-12,9,-7,11],IVORY,3)
		_:
			draw_arc(Vector2.ZERO,26,0,TAU,48,WHEAT,4,true)
			for j in 8:
				var v:=Vector2.from_angle(j*PI/4)
				line(v*7,v*28,GILT,3)
			jewel(Vector2.ZERO,8)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	match motif:
		"watch": _watch()
		"story":
			_plate(Rect2(0,0,1170,190),true,26)
			_crest()
			draw_dashed_line(Vector2(149,25),Vector2(149,165),Color("b98a5880"),1.5,5)
			line(Vector2(175,58),Vector2(994,58),Color("c994564c"),1)
			sparkle(177,36,6,BRASS)
			sparkle(1139,161,6,Color("cf9d62"))
		"rim":
			_plate(Rect2(0,0,238,226))
			for dx in [12,226]: sparkle(dx,15,4,GILT)
		"tools":
			_plate(Rect2(0,0,150,46),false,18)
			for dx in [53,96]: line(Vector2(dx,12),Vector2(dx,34),Color("a7c9ad6e"),1)
			line(Vector2(19,23),Vector2(35,23),IVORY,2.6)
			line(Vector2(67,23),Vector2(82,23),IVORY,2.6)
			line(Vector2(74.5,15.5),Vector2(74.5,30.5),IVORY,2.6)
			poly([110,20,115,20,121,14,121,32,115,26,110,26],IVORY,0)
			if music:
				for r in [6,10]: draw_arc(Vector2(122,23),r,-1,1,12,GILT,1.8,true)
			else:
				line(Vector2(125,20),Vector2(133,27),GOLD)
				line(Vector2(133,20),Vector2(125,27),GOLD)
