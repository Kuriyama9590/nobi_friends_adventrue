extends Node2D

## 船上各层沿用训练场的贝塞尔曲线与椭圆。所有路径都在部件自身坐标系中绘制。
const Art = preload("res://actor/art.gd")
const INK := Color("32232b")
const WOOD := Color("573439")


func shape(path: PackedVector2Array, fill: Color, w := 3.5, edge := INK) -> void:
	if path[0].is_equal_approx(path[-1]):
		path.remove_at(path.size()-1)
	draw_colored_polygon(path,fill)
	if w > 0:
		path.append(path[0])
		draw_polyline(path,edge,w,true)


func curve(coords: Array, fill: Color, w := 3.5, edge := INK) -> void:
	shape(Art._curve(coords),fill,w,edge)


func oval(x: float,y: float,w: float,h: float,fill: Color,line := 0.0,edge := INK) -> void:
	shape(Art._oval(x,y,w,h),fill,line,edge)


func line(a: Vector2,b: Vector2,c: Color,w := 2.0) -> void:
	draw_line(a,b,c,w,true)
	draw_circle(a,w*0.5,c,true,-1,true)
	draw_circle(b,w*0.5,c,true,-1,true)


func arc_line(coords: Array,c: Color,w := 2.0) -> void:
	var path := Art._curve(coords)
	draw_polyline(path,c,w,true)
	draw_circle(path[0],w*0.5,c,true,-1,true)
	draw_circle(path[-1],w*0.5,c,true,-1,true)


func box(r: Rect2, c: Color, radius: int, border := 0, edge := WOOD) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = c
	style.set_corner_radius_all(radius)
	style.border_color = edge
	style.set_border_width_all(border)
	draw_style_box(style,r)


func poly(coords: Array, fill: Color, w := 2.0, edge := WOOD) -> void:
	var path := PackedVector2Array()
	for i in range(0,coords.size(),2):
		path.append(Vector2(coords[i],coords[i+1]))
	shape(path,fill,w,edge)
