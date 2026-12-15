extends Control

## 24 × 24 线性图标，随界面缩放，不依赖系统的符号字体。
var symbol: String
var ink: Color
const GOLD := Color("ffbf4f")


func _init(id: String, color: Color, side: float) -> void:
	symbol = id
	ink = color
	size = Vector2.ONE * side
	mouse_filter = MOUSE_FILTER_IGNORE


func stroke(coords: Array, width := 1.85) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i], coords[i+1]))
	draw_polyline(points, ink, width, true)
	for p in points:
		draw_circle(p, width * 0.5, ink, true, -1, true)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / 24.0)
	match symbol:
		"search":
			draw_circle(Vector2(10,10), 6.8, ink, false, 2, true)
			stroke([15,15, 21,21], 2.2)
		"expand":
			stroke([6,9, 12,15, 18,9], 2.3)
		"star", "starred":
			var points := PackedVector2Array()
			for i in 10:
				points.append(Vector2(12,12.6) + Vector2.UP.rotated(i*PI/5) * (10 if i%2==0 else 5.2))
			if symbol == "starred":
				draw_colored_polygon(points,GOLD)
			points.append(points[0])
			draw_polyline(points,ink,1.65,true)
		"recent":
			draw_arc(Vector2(12,12),9, -2.8, 2.52, 32, ink, 1.9, true)
			stroke([3,3, 3,9, 9,9])
			stroke([12,7, 12,12, 16,14])
		"bag":
			stroke([3,9, 4,5, 20,5, 21,9, 20,20, 4,20, 3,9])
			stroke([8,5, 9,2, 15,2, 16,5])
			stroke([3,9, 8,12, 16,12, 21,9])
			stroke([12,11, 12,14], 3)
		"list":
			for y in [6,12,18]:
				draw_circle(Vector2(4,y),1.45,ink,true,-1,true)
				stroke([9,y, 21,y])
		"logo":
			var box := StyleBoxFlat.new()
			box.bg_color = ink
			box.set_corner_radius_all(3)
			draw_style_box(box, Rect2(1, 5, 22, 17))
			ink = Color("ffc557")
			draw_set_transform(Vector2(0, 3.7) * size / 24.0, -0.17, size / 24.0)
			stroke([2,1, 21,1], 4)
			ink = Color("2a4847")
			for x in [6, 13]:
				stroke([x,-1, x+2,3], 2.2)
			draw_set_transform(Vector2.ZERO, 0, size / 24.0)
			draw_colored_polygon([Vector2(10,10), Vector2(16,13.5), Vector2(10,17)], Color.WHITE)
		"idle":
			draw_circle(Vector2(12,12), 9.3, ink, false, 1.9, true)
			for x in [8,16]:
				stroke([x,10, x,11])
			stroke([9,15, 11,16.4, 13,16.4, 15,15])
		"walk":
			for i in 2:
				var p := Vector2(6 + i * 11, 11 - i * 5)
				draw_set_transform(p * size / 24.0, (i * 2 - 1) * 0.32, size / 24.0)
				stroke([-3,4, -3.5,0, -3,-2, -1.5,-4, 1,-4, 3,-2, 3,1, 2,4, -3,4])
				stroke([-2.6,7, 1.6,7, 1,9, -1.8,9, -2.6,7])
		"run":
			draw_circle(Vector2(16,4), 2.1, ink)
			stroke([5,10, 10,6.5, 14,8, 18,12, 22,10], 2.1)
			stroke([14,8, 10,14, 15,16, 17,22], 2.3)
			stroke([10,14, 7,18, 2,17], 2.2)
			stroke([2,5, 6,5])
			stroke([1,12, 4,12])
		"sync":
			for x in [4,12,20]:
				draw_circle(Vector2(x,10 if x != 12 else 6), 2.6, ink, false, 1.8, true)
			stroke([6,20, 6,16, 9,12, 15,12, 18,16, 18,20])
			stroke([1,19, 1,16, 3,15])
			stroke([21,15, 23,16, 23,19])
		"wave":
			stroke([5,12, 10,17, 6,6, 8,5, 12,13, 11,3, 13,3, 15,12, 16,5, 18,5, 19,15, 16,21, 10,21, 4,14, 5,12])
			stroke([2,9, 1,6, 2,3])
			stroke([21,4, 23,7, 23,10])
		"find":
			stroke([10,3, 12,9, 19,11, 12,13, 10,20, 8,13, 1,11, 8,9, 10,3])
			stroke([19,3, 19,7])
			stroke([17,5, 21,5])
			stroke([17,16, 22,21], 3)
		"jump":
			stroke([6,9, 12,3, 18,9])
			stroke([12,3, 12,16])
			stroke([4,21, 20,21])
			stroke([6,14, 6,16])
			stroke([18,12, 18,15])
		"cheer":
			stroke([10,3, 12.5,10, 19,12.5, 12.5,15, 10,22, 7.5,15, 1,12.5, 7.5,10, 10,3])
			stroke([19,2, 19,7])
			stroke([16.5,4.5, 21.5,4.5])
			draw_circle(Vector2(20,19), 1.45, ink)
		"hit":
			stroke([2,12, 6,9, 5,4, 10,6, 14,1, 16,7, 22,6, 19,12, 22,17,
				16,17, 13,23, 9,18, 3,20, 6,15, 2,12])
			stroke([10,14, 14,10])
		"cast":
			stroke([5,22, 2,19, 13,8, 16,11, 5,22])
			stroke([10,11, 13,14])
			stroke([17,2, 17,6])
			stroke([15,4, 19,4])
			stroke([20,13, 20,18])
			stroke([17.5,15.5, 22.5,15.5])
			draw_circle(Vector2(6,6), 1.6, ink)
		"nod":
			draw_circle(Vector2(12,12), 9.4, ink, false, 1.8, true)
			stroke([7,12, 10.5,16, 17,8], 2.3)
		"shake":
			draw_circle(Vector2(12,12), 9.4, ink, false, 1.8, true)
			stroke([8.5,8.5, 15.5,15.5], 2.2)
			stroke([8.5,15.5, 15.5,8.5], 2.2)
		"wonder":
			stroke([7,7, 8,4, 11,2.5, 15,3, 17,5, 17,8, 16,10, 12,13, 12,15], 2.6)
			draw_circle(Vector2(12,20), 1.7, ink)
		"clap":
			stroke([2,16, 4,11, 6,8, 9,9, 11,14, 11,18, 7,21, 3,20, 2,16])
			stroke([22,16, 20,11, 18,8, 15,9, 13,14, 13,18, 17,21, 21,20, 22,16])
			stroke([12,2, 12,5])
			stroke([6,3, 8,5])
			stroke([18,3, 16,5])
		"heart":
			stroke([12,7, 9,4, 5,4, 2,7, 2,11, 4,14, 12,21, 20,14, 22,11, 22,7,
				19,4, 15,4, 12,7], 2)
		"yawn":
			draw_circle(Vector2(12,12), 9.8, ink, false, 1.8, true)
			stroke([6,9, 8,10, 10,9])
			stroke([14,9, 16,10, 18,9])
			draw_circle(Vector2(12,15.6), 2.6, ink, false, 1.8, true)
		"doze":
			stroke([2,10, 11,10, 2,21, 11,21], 2.2)
			stroke([14,3, 21,3, 14,12, 21,12], 2.0)
		"nap":
			stroke([2,17, 3,12, 5,9, 9,9, 12,11, 16,10, 19,12, 21,17, 19,20, 4,20, 2,17])
			stroke([5,15, 7,16, 9,15], 1.5)
			stroke([13,15, 15,16, 17,15], 1.5)
			stroke([15,2, 21,2, 16,7, 22,7])
		"eat":
			draw_arc(Vector2(12,12), 9.5, 0, PI * 1.5, 32, ink, 1.9, true)
			stroke([12,2.5, 13,6, 16,7, 17,10, 21.5,12])
			for p in [Vector2(8,8),Vector2(7,14),Vector2(13,16),Vector2(12,11)]:
				draw_circle(p, 1.4, ink)
		"reset":
			draw_arc(Vector2(12,12), 8.2, -2.55, 2.7, 40, ink, 2, true)
			stroke([5,2, 5,8, 11,8])
		"keyboard":
			stroke([2,5, 22,5, 22,19, 2,19, 2,5])
			for i in [6,10,14,18]:
				for j in [9,12]:
					draw_circle(Vector2(i,j), 1, ink)
			stroke([9,15.5, 15,15.5])
		"bones":
			stroke([6,14, 14,6, 14,4, 16,2, 18,2, 19,5, 22,6, 22,8, 20,10,
				18,10, 10,18, 10,20, 8,22, 6,22, 5,19, 2,18, 2,16, 4,14, 6,14])
		"mirror":
			stroke([12,2, 12,22])
			stroke([8,5, 8,19, 2,19, 8,5])
			stroke([16,5, 16,19, 22,19, 16,5])
		"prev", "next":
			if symbol == "prev":
				draw_set_transform(Vector2(size.x, 0), 0, size / Vector2(-24,24))
			stroke([18,5, 18,19], 2.4)
			draw_colored_polygon([Vector2(5,4), Vector2(15,12), Vector2(5,20)], ink)
		"play":
			draw_colored_polygon([Vector2(6,3), Vector2(21,12), Vector2(6,21)], ink)
		"pause":
			for x in [8,16]:
				stroke([x,5, x,19], 4)
		"loop":
			stroke([3,11, 3,8, 5,6, 20,6, 17,3])
			stroke([20,6, 17,9])
			stroke([21,13, 21,16, 19,18, 4,18, 7,21])
			stroke([4,18, 7,15])
		"plus", "minus":
			stroke([5,12, 19,12])
			if symbol == "plus":
				stroke([12,5, 12,19])
