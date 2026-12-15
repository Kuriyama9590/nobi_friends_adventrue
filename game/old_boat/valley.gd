extends "res://old_boat/ink.gd"

## 同一条河谷从岸边、摊位、窗内看出去。保留远处屋灯的颜色。
var night: float
var rng := RandomNumberGenerator.new()


func _init(time: float) -> void:
	night = time


func tint(day: String, dark: String) -> Color:
	return Color(day).lerp(Color(dark),night)


func _wash(y: int,end: int,a: Color,b: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(0,y),Vector2(1280,y),Vector2(1280,end),Vector2(0,end)]),
		PackedColorArray([a,a,b,b]))


func _draw() -> void:
	rng.seed = 8114
	_wash(0,115,tint("8ec8db","202655"),tint("ffc19a","575689"))
	_wash(115,258,tint("ffc19a","575689"),tint("fff5b7","ed9596"))
	for x in [18,310,705,1116]:
		var y := rng.randf_range(54,112)
		var haze := tint("ffedc9ac","bfcaf218")
		oval(x,y,90,7,haze)
		oval(x+44,y-5,29,9,haze)
		oval(x+6,y-8,24,15,haze)
		line(Vector2(x+93,y+8),Vector2(x+133,y+8),haze,3)
	for i in 122:
		var p := Vector2(rng.randf_range(0,1280),rng.randf_range(0,160))
		draw_colored_polygon(Art.star(p,4.4 if i%11 == 0 else 1.8,4,0.34),Color(1,0.96,0.81,night))
	var sun := Vector2(525,lerpf(113,64,night))
	for r in [94,68,49]:
		oval(sun.x,sun.y,r,r,tint("fff18125","fce1bc11"))
	oval(sun.x,sun.y,34,34,tint("fffac6","ffedc5"))
	if night > 0.5:
		oval(538,sun.y-11,29,29,tint("ffc19a","3f4177"))
	for i in 3:
		var x := 385+28*i
		var y := 72-14*(i%2)
		arc_line([x,y,x+4,y,x+7,y+2,x+9,y+6,x+11,y,x+17,y-2,x+21,y-2],tint("8e5961","3d3054"),2)
	for i in 9:
		var x := 168*i-44
		var y := 62.0+38*sin(1.65*i+1.8)+42
		var mountain := tint("ba9fac","444575") if i%2 else tint("d3aab1","534f80")
		poly([x-190,215,x-45,y+33,x,y,x+87,y+61,x+180,215],mountain,0)
		poly([x-61,y+44,x,y,x+71,y+50,x+32,y+37,x+13,y+42,x-7,y+25,x-33,y+40],tint("ffe6cd","9993bb"),0)
	for i in 12:
		oval(134*i,223+sin(i*1.7)*16,169,69,tint("8697a5","343869"))
	for i in 100:
		var x := rng.randf_range(0,1280)
		var y := 224.0+18*sin(x*0.013)
		_pine(x,y,rng.randf_range(28,75),tint("708592","303661"))
	for i in 18:
		draw_set_transform(Vector2(77*i-8,226+sin(i*1.2)*14),0,Vector2.ONE*rng.randf_range(0.48,0.89))
		_house(i)
	draw_set_transform(Vector2.ZERO)
	_wash(215,800,tint("92cfc4","545d8a"),tint("367b86","152b50"))
	for i in 35:
		var x := 39*i-10
		var y := 225+8*sin(0.042*x)
		for k in 4:
			oval(x+k*11,y,23,12+rng.randf_range(0,16),tint("547e69","253757"))
		oval(x,y+6,32,11,tint("a9ad61","465466"))
		oval(x+13,y+2,20,5,tint("f3ebd5","9298b9"))
		oval(x,y+18,22,9,tint("6d6769","282d51"))
		oval(x-4,y+15,16,6,tint("b39782","5b6282"))
	for i in 19:
		var x := 76*i
		var y := 248+7*sin(0.042*x)
		var h := 53+i%4*19
		_pine(x,y-18,h,tint("316265","243152"))
		_pine(x+23,y-13,h*0.7,tint("527e6a","293e5a"))
	for i in 285:
		var x := rng.randf_range(0,1280)
		var y := rng.randf_range(252,800)
		line(Vector2(x,y),Vector2(x+rng.randf_range(6,76),y),tint("e9f9d668","80b5cb4e"),rng.randf_range(1,3))
	for x in [103,383,524,772,986,1107,1235]:
		for i in 15:
			var y := 257+i*7
			var w := rng.randf_range(3,21)
			var u: float = x+rng.randf_range(-16,16)
			line(Vector2(u-w,y),Vector2(u+w,y),tint("ffe89d","ffd181b8"),rng.randf_range(1,4))


func _pine(x: float,y: float,h: float,c: Color) -> void:
	line(Vector2(x,y-h),Vector2(x,y),c.darkened(0.14),3.3)
	for k in 3:
		var w := h*(0.11+k*0.045)
		var v := y-h+h*k*0.23
		poly([x,v,x+w,v+h*0.42,x,v+h*0.38,x-w,v+h*0.42],c,0)
		poly([x,v,x-w,v+h*0.42,x-w*0.3,v+h*0.32],c.lightened(0.14),0)


func _house(i: int) -> void:
	var wall := tint("ffe9c7","65618a")
	var edge := tint("825362","302948")
	var tiles := tint("cd6654","414272") if i%3 else tint("4c858b","343859")
	box(Rect2(-27,-77,13,34),wall,2,2,edge)
	arc_line([-21,-78,-31,-97,-5,-89,-10,-110],tint("ffecd595","cab9e151"),7)
	poly([-49,0,-49,-49,16,-94,54,-47,54,0],wall,2,edge)
	poly([-59,-45,-25,-91,19,-94,-10,-45],tiles,3,edge)
	line(Vector2(-9,-45),Vector2(18,-93),edge,8)
	line(Vector2(18,-93),Vector2(60,-44),edge,8)
	line(Vector2(18,-93),Vector2(60,-44),tiles,5)
	line(Vector2(-48,-38),Vector2(54,-38),edge,4)
	line(Vector2(-7,-45),Vector2(-7,0),edge,5)
	for p in [Vector2(-27,-23),Vector2(24,-23),Vector2(20,-56)]:
		oval(p.x,p.y,19,19,Color("ffc66932"))
		box(Rect2(p.x-10,p.y-12,20,24),tint("ffca6c","ffdf83"),4,3,edge)
		line(p-Vector2(0,11),p+Vector2(0,11),edge,2)
		line(p-Vector2(9,2),p+Vector2(9,-2),edge,2)
