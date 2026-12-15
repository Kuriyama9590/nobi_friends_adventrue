extends "res://old_boat/story_trim.gd"

## 书签旁的珐琅表盘。数字单独排版，只有日月交替时重画底板。
var night := false:
	set(value):
		if night == value: return
		night = value
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO,get_parent().size)
	var sky := NIGHT if night else TEAL
	box(Rect2(0,3,rect.size.x,rect.size.y),SHADOW,25)
	box(rect,GOLD,25,2,COCOA)
	box(rect.grow(-3),sky,22,1.5,GILT)
	for y in [8,42]:
		draw_dashed_line(Vector2(46,y),Vector2(115,y),Color(GILT,0.62),1.1,4.0)
	sparkle(127,25,4,GILT)
	draw_set_transform(Vector2(26,25))
	var enamel := Color("1b2644") if night else SEA
	oval(0,1,18,18,COCOA)
	oval(0,0,18,18,enamel,1.6,GOLD)
	draw_arc(Vector2.ZERO,16,PI,1.85*PI,20,Color(IVORY,0.5),1.2,true)
	if night:
		oval(-2,0,10,10,GILT,1,IVORY)
		oval(2,-4,9,9,enamel)
		sparkle(6,-6,4,IVORY)
		sparkle(9,2,2.4,GILT)
	else:
		for i in 8:
			var ray := Vector2.from_angle(i*TAU/8)
			line(ray*10,ray*13,GILT,2.0)
		oval(0,0,7.2,7.2,GOLD,1.6,IVORY)
		oval(-2,-2,3.5,3.5,GILT)
