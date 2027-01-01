extends "res://old_boat/story_trim.gd"

## 饰件跟随父控件的尺寸；输入、悬停和无障碍文本由原控件处理。
const Etch = preload("res://mill_3d/town/etching.gd")
const HAZEL := Color("785036")
const CELADON := Color("7bd5bb")
var minute := 540
var music := false


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var host := get_parent() as Control
	host.resized.connect(queue_redraw)
	if host is Button:
		host.mouse_entered.connect(_hover.bind(true))
		host.mouse_exited.connect(_hover.bind(false))
		host.button_down.connect(_press.bind(true))
		host.button_up.connect(_press.bind(false))


func _hover(on: bool) -> void:
	hot = on
	queue_redraw()


func _press(on: bool) -> void:
	active = on
	queue_redraw()


func _divider(x: float,y: float,height: float) -> void:
	line(Vector2(x,y-height),Vector2(x,y+height),Color("c6975d91"),1)
	Etch.glint(self,Vector2(x,y),3.8)


func _watch() -> void:
	Etch.plate(self,Rect2(22,2,138,57),Etch.ENAMEL,11.,hot)
	draw_set_transform(Vector2(0,1),0,Vector2.ONE*.70)
	var center := Vector2(44,42)
	var moon := minute<360 or minute>=1080
	var sky := Color("20344f") if moon else Color("1d565c")
	draw_circle(center+Vector2(0,3),46,Color("21192766"),true,-1,true)
	for ring in [[46,Color("422d23")],[44,Etch.BRASS],[41,HAZEL],[40,Etch.DEEP],[31,Etch.BRASS],[30,sky]]:
		draw_circle(center,ring[0],ring[1],true,-1,true)
	draw_arc(center,43,PI*.83,TAU-.38,86,Color("fff4c3"),1.6,true)
	draw_arc(center,42,0,PI-.4,74,Color("906036"),1.5,true)
	for j in 48:
		var d := Vector2.from_angle(j*PI/24.)
		var rad := 32 if j%6==0 else 34 if j%2==0 else 37
		draw_line(center+d*39,center+d*rad,GILT if j%6==0 else Color("cfb67eb0"),1.6 if j%6==0 else 1.,true)
	var angle:=minute*TAU/1440.0+PI*.5
	var at:=center+Vector2.from_angle(angle)*35
	draw_circle(at,5,COCOA,true,-1,true)
	draw_circle(at,4,IVORY,true,-1,true)
	draw_circle(at,2.8,CORAL,true,-1,true)
	for i in 12:
		var theta := i*TAU/12.
		var u := Vector2.from_angle(theta)
		var mark := center+u*26.
		if i%3==0: Etch.glint(self,mark,3.1)
		else: draw_circle(mark,.92,Etch.GLEAM,true,-1,true)
	if moon:
		draw_circle(center,16,GILT,true,-1,true)
		draw_circle(center+Vector2(6,-6),15,sky,true,-1,true)
		Etch.glint(self,center+Vector2(9,1),5.)
		Etch.glint(self,center+Vector2(2,-10),3.,IVORY)
	else:
		for i in 16:
			var d := Vector2.from_angle(i*TAU/16.)
			var edge := center+d*12
			var n := d.orthogonal()*2.1
			draw_polygon([edge-n,center+d*(22 if i%2==0 else 17),edge+n],[HAZEL,IVORY,GOLD])
		draw_circle(center,10.8,GOLD,true,-1,true)
		draw_arc(center,10.8,0,TAU,48,GILT,1.2,true)
		draw_arc(center,8.,PI,PI*1.5,16,IVORY,1.7,true)
		Etch.glint(self,center,6.,IVORY)


func _tools() -> void:
	Etch.plate(self,Rect2(0,0,150,46))
	for x in [51,97]: _divider(x,23,10)
	for x in [28,74]:
		var p:=Vector2(x-2,21)
		draw_arc(p,7.7,0,TAU,32,Etch.GLEAM,1.65,true)
		line(p+Vector2(5,6),p+Vector2(11,12),Etch.BRASS,3)
		line(p+Vector2(-3.5,0),p+Vector2(3.5,0),IVORY,1.55)
		if x==74: line(p+Vector2(0,-3.5),p+Vector2(0,3.5),IVORY,1.55)
	poly([109,20,114,20,120,14,120,32,114,26,109,26],Etch.GLEAM,0)
	if music:
		for r in [6,10]: draw_arc(Vector2(121,23),r,-1,1,12,CELADON,1.8,true)
	else:
		line(Vector2(125,20),Vector2(132,27),GILT)
		line(Vector2(132,20),Vector2(125,27),GILT)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO,get_parent().size)
	match motif:
		"watch": _watch()
		"rim":
			Etch.plate(self,r,Etch.ENAMEL,12.)
		"disc","chat":
			var mid := r.get_center()
			var radius := minf(mid.x,mid.y)-2
			draw_circle(mid+Vector2(0,2),radius+1,Color("19132170"),true,-1,true)
			draw_circle(mid,radius,Etch.DEEP if not hot else Color("305665"),true,-1,true)
			draw_arc(mid,radius-1,0,TAU,48,Etch.GLEAM if hot else Etch.BRASS,1.45,true)
			if motif=="chat":
				var q := mid+Vector2(13,-13)
				box(Rect2(q-Vector2(8,6),Vector2(18,13)),Etch.IVORY,5,1,HAZEL)
				poly([q.x-5,q.y+4,q.x-1,q.y+4,q.x-6,q.y+10],Etch.IVORY,0)
				for j in 3: draw_circle(q+Vector2(j*4-3,0),1,HAZEL)
		"tools": _tools()
		"option","action","help":
			var gold := motif=="action"
			var kind:="primary" if gold else "pine"
			var state:="pressed" if active else "hover" if hot else "normal"
			draw_style_box(UI.Warm.button_style(kind,state,24),r)
			var dye := HAZEL if gold else Etch.BRASS
			for x in [14.,r.size.x-14.]:
				Etch.glint(self,Vector2(x,r.size.y*.5),4.2,dye)
		"key":
			Etch.outline(self,r,4.,Etch.BRASS)
