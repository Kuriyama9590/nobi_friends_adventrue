extends Control
## 同一套章面用于地图上的旅行册和店前盖章反馈。
var town
const Warm=preload("res://snow_street/ui/warm_ui.gd")
const INK := Warm.BERRY_DEEP
const PAPER := Color("fff0ca")
const FAINT := Color("b7a587")

func _line(a: Vector2,b: Vector2,ink: Color,w:=2.) -> void:
	draw_line(a,b,ink,w,true)

func _seal(id: String,at: Vector2,r: float,collected: bool) -> void:
	var ink:=INK if collected else FAINT
	draw_set_transform(at,-.11 if collected else 0.,Vector2.ONE*r/24.)
	draw_circle(Vector2.ZERO,24.,PAPER,true,-1.,true)
	draw_arc(Vector2.ZERO,22.,0,TAU,48,ink,2.,true)
	draw_arc(Vector2.ZERO,19.,0,TAU,48,ink,.8,true)
	match id:
		"05":
			_line(Vector2(0,-12),Vector2(0,14),ink)
			for i in 4:
				for s in [-1.,1.]:
					_line(Vector2(0,9-5*i),Vector2(7*s,3-5*i),ink,3.2)
		"L01":
			draw_colored_polygon(PackedVector2Array([Vector2(-11,-4),Vector2(-8,-8),Vector2(8,-8),Vector2(11,-4),Vector2(7,7),Vector2(0,14),Vector2(-7,7)]),ink)
			for x in [-6.,0.,6.]:
				_line(Vector2(0,-7),Vector2(x,-14),ink,2.8)
				draw_circle(Vector2(x,-2),1.45,PAPER)
				draw_circle(Vector2(x*.5,4),1.2,PAPER)
		"L02":
			draw_rect(Rect2(-13,-8,11,12),ink)
			draw_rect(Rect2(-3,-2,15,6),ink)
			draw_rect(Rect2(-10,-6,5,5),PAPER)
			_line(Vector2(8,-2),Vector2(8,-9),ink,4.)
			_line(Vector2(4,-9),Vector2(12,-9),ink,2.6)
			for x in [-8.,7.]:draw_circle(Vector2(x,8),3.6,ink)
		"03":
			for i in 4:
				var v:=Vector2.RIGHT.rotated(i*PI*.5)
				draw_colored_polygon(PackedVector2Array([Vector2.ZERO,14.*v,9.*v+9.*v.orthogonal()]),ink)
			draw_circle(Vector2.ZERO,2.5,PAPER)
		"01":
			draw_arc(Vector2.ZERO,12.,0.,TAU,36,ink,2.,true)
			for i in 8:
				_line(Vector2.ZERO,Vector2.RIGHT.rotated(i*PI*.25)*15.,ink)
			draw_circle(Vector2.ZERO,3.3,ink)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if not town:return
	if town.map_open:
		var box:=Warm.make_box(Warm.PAPER_SOLID,Warm.BORDER,26,2,0,0,.14)
		draw_style_box(box,Rect2(398,606,484,100))
		var i:=0
		for id in town.STAMPS:
			var loc:=Vector2(456+i*92,644)
			_seal(id,loc,26.,town.visited.has(id))
			draw_string(Warm.ROUND,loc+Vector2(-44,47),town.stop_name(id),HORIZONTAL_ALIGNMENT_CENTER,88,20,INK if town.visited.has(id) else Warm.EXIT_INK)
			i+=1
	elif town.focus in town.STAMPS and town.visited.has(town.focus) and town.fader==1.:
		if town.homecoming and town.focus=="05":
			var ids:Array=town.STAMPS.keys()
			for i in ids.size():_seal(ids[i],Vector2(504+68*i,84),31.,true)
		else:_seal(town.focus,Vector2(640,88),43.,true)
