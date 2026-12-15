extends "res://old_boat/story_trim.gd"

## 收藏时的星盘在纸面下方转动，星屑不压到照片和文字。
var phase := 0.0
var wheel := Node2D.new()
var dust := Node2D.new()
var deep := false


func _ready() -> void:
	position = Vector2(640,374)
	add_child(wheel)
	wheel.draw.connect(_ring)
	add_child(dust)
	dust.draw.connect(_sparkles)


func _draw() -> void:
	draw_rect(Rect2(-640,-374,1280,800),Color("111432ec") if deep else Color("12132cc9"))
	for i in 26:
		oval(0,0,760-19*i,551-13*i,Color("6c619f09"))
	for i in 116:
		var p := Vector2(fmod(89.27*i,1280)-640,fmod(i*i*0.713+47*i,800)-374)
		oval(p.x,p.y,1.1,1.1,Color("fff1c18c"))
		if i%13 == 0: sparkle(p.x,p.y,6,Color("ffdd9bbb"))


func _ring() -> void:
	var gold := Color("ffe39475")
	for r in [253,262,302,309,325,369,374]:
		wheel.draw_arc(Vector2.ZERO,r,0,TAU,240,gold,1.6 if r==325 else 1.0,true)
	for i in 24:
		var v := Vector2.from_angle(i*PI/12)
		var q := v*311
		wheel.draw_circle(q,5,GOLD if i%3==0 else gold,true,-1,true)
		var petals := PackedVector2Array([v*322,v.rotated(0.097)*344,v*399,v.rotated(-0.097)*344,v*322])
		wheel.draw_polyline(petals,gold,1.4,true)
		wheel.draw_arc(v*294,73,v.angle()-PI*0.64,v.angle()+PI*0.64,42,gold,1.1,true)
		wheel.draw_colored_polygon(Art.star(v*369,11,4,0.3),GILT)
		for j in 4:
			var dir := v.rotated(j*PI/48)
			wheel.draw_line(dir*262,dir*(281 if j==0 else 270),gold,1.6,true)


func _sparkles() -> void:
	for i in 44:
		var p := Vector2(fmod(101.71*i,1240)-620,fposmod(79.3*i-phase*(13+i%10),800)-374)
		var pulse := 0.5+0.5*sin(i*7.54+phase*1.8)
		dust.draw_colored_polygon(Art.star(p,2+6*pulse,4,0.28),Color(1,0.92,0.64,pulse))


func _process(delta: float) -> void:
	phase += delta
	wheel.visible = deep
	wheel.rotation = phase*0.038
	dust.queue_redraw()
