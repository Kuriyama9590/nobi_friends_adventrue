extends "res://world/meadow.gd"

## 同一条溪流的上游。水车留在自由移动场地，预演区两侧都要留出站位。
func _river_y(x: float, bank := 0.0) -> float:
	return 132.0 - x * 0.214 + 7.0 * sin(x * 0.017) + bank * (42 + 5 * cos(x * 0.034))


func _paint_meadow() -> void:
	_rng.seed = 12427
	_paint_grass()
	_grove()
	_path()
	for p in [Vector2(22,282),Vector2(235,133),Vector2(0,592),
			Vector2(1235,181),Vector2(1280,540),Vector2(1006,700)]:
		_tree_shadow(p,96)
	for i in 104:
		var p := Vector2(_rand(0,1280),_rand(85,755))
		if p.x > 85 and p.x < 1150 and p.y > 192 and p.y < 550 and i > 27:
			continue
		_tuft(p,_rand(0.43,0.94),Color("94b239a0"))
	var colors := [Color("829748"),Color("907761"),Color("226f72"),
		Color("42bab4"),Color("56d0c6"),Color("75e4cf")]
	var widths := [1.17,1.08,1.0,0.91,0.79,0.58]
	for band in widths.size():
		var path := PackedVector2Array()
		for x in range(-6,912,6):
			path.append(Vector2(x,_river_y(x,-widths[band])+_rand(-1,1)))
		for x in range(906,-12,-6):
			path.append(Vector2(x,_river_y(x,widths[band])+_rand(-1,1)))
		_pen.draw_colored_polygon(path,colors[band])
	for i in 168:
		var x := _rand(0,747)
		_oval(Vector2(x,_river_y(x,_rand(-0.93,0.93))),_rand(3,14),_rand(0.6,2.5),
			Color("ecfffb77") if i%3 else Color("1da89c69"),_rand(-0.4,-0.05))
	for side in [-1,1]:
		for i in 40:
			var x := i*20.0
			var center := Vector2(x,_river_y(x,side))
			var r := _rand(11,20)
			_oval(center + Vector2(0,-side*4),r+2,r*0.4,Color("d7fff8"))
			_stone(center,r,r*_rand(0.5,0.74))
	for x in range(0,532,31):
		_bush(Vector2(x,_river_y(x,-1)-7),_rand(31,52))
	for p in [Vector2(300,134),Vector2(336,125),Vector2(582,83),Vector2(610,73),
			Vector2(48,204),Vector2(5,225),Vector2(9,269),Vector2(-15,307),
			Vector2(12,562),Vector2(50,606),Vector2(3,620),Vector2(94,640),
			Vector2(1262,551),Vector2(1218,602),Vector2(1272,634),Vector2(1173,641)]:
		var r := _rand(32,54)
		_bush(p,r)
		_flower(p-Vector2(10,0.8*r),9,DAISY)
		_flower(p-Vector2(-7,0.56*r),7,BUTTERCUP)
	for point in [Vector2(73,424),Vector2(235,574),Vector2(520,143),Vector2(1194,496),
			Vector2(1072,578),Vector2(547,625),Vector2(725,180),Vector2(50,697)]:
		_flower(point,6,DAISY)
		_flower(point+Vector2(10,6),4,BUTTERCUP)
