extends "res://old_boat/ink.gd"

## 会动的细节单独重画。岸边和船外看同一片水，船舱里水珠落入窗边的小盆。
var scene: String
var _time := 0.0
var _tick := 0.0


func _init(where: String) -> void:
	scene = where


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 1.0/24.0:
		return
	_time += _tick
	_tick = 0
	queue_redraw()


func _draw() -> void:
	if scene == "room":
		var t := fposmod(_time*0.31,1.0)
		if t < 0.34:
			var v := t/0.34
			oval(54,221+255*v*v,4,6+4*v,Color("bceced"),1.5,WOOD)
		elif t < 0.63:
			var v := (t-0.34)/0.29
			var circle := Art._oval(59,477,7+v*22,3+v*4)
			draw_polyline(circle,Color(0.9,1,1,1-v),2,true)
		return
	if scene == "home":
		for i in 12:
			var x := 664+sin(i*3.4+_time*1.4)*17
			var y := 614+i*11
			var r := 22+cos(i*3+_time*3)*13
			line(Vector2(x-r,y),Vector2(x+r,y),Color("ffca6cc4"),3)
	for i in 32:
		var p := Vector2(667+fmod(i*93.71,620),637+fmod(i*43.5,160))
		if scene == "deck":
			p = Vector2(400+fmod(i*93.71,880),261+fmod(i*43.5,57))
		var weight := 0.5+0.5*sin(_time*1.6+i*3.7)
		p.x += 8*sin(_time+i)
		line(p,p+Vector2(6+11*weight,0),Color(1,0.92,0.67,0.8*weight),1.6)
		if i%5 == 1:
			draw_colored_polygon(Art.star(p,2+weight*5,4,0.28),Color(1,0.98,0.84,weight))
