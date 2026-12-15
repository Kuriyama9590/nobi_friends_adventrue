extends "res://old_boat/ink.gd"

## 原点是台面中心，宽 310，最下沿在原点下 86。
func _draw() -> void:
	for side in [-1,1]:
		var x: int = 113 * side
		box(Rect2(x-13,13,26,72),Color("a16043"),6,3)
		box(Rect2(x-9,28,8,52),Color("d98c56"),3)
		box(Rect2(x-13,65,26,9),Color("696464"),3,2)
	box(Rect2(-155,-8,310,59),Color("b26644"),10,3)
	line(Vector2(-140,40),Vector2(140,40),Color("e59054"),3)
	poly([-133,-35,133,-35,153,25,150,32,-150,32,-153,25],Color("efb774"),3)
	for y in [-14,8]:
		var d: float = 140+y*0.3
		line(Vector2(-d,y),Vector2(d,y),Color("b6794e"),2)
		line(Vector2(-d+4,y+2),Vector2(d-4,y+2),Color("ffda91"),2)
	for x in [-124,124]:
		for y in [-24,21]:
			oval(x,y,3.4,2.5,WOOD)
	line(Vector2(-145,27),Vector2(145,27),Color("ffdc96"),3)
	arc_line([-130,14,-109,10,-88,21,-77,16],Color("d99256"),2.3)
	oval(103,20,17,4,Color("d69152"))
	oval(100,20,10,2,Color("f9c379"))
