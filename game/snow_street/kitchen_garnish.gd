extends Control
## 手帐的摆盘笔触。各道菜共用盘心和 96 格的绘制范围，食谱小图与出锅特写用同一份配方。
const CRUST:="aa5a37"
const TOAST:="e79743"
const GOLD:="ffcd52"
const CREAM:="fff5d8"
const RICE:="fffdfa"
const LEAF:="5e954d"
const GREEN:="9dc863"
const BROWN:="794332"
const RED:="d84943"
const INK:="493837"
const CAST_SHADOW:="61351e2a"
var in_box:=false

func _disc(p:Vector2,r:float,paint:String)->void:
	draw_circle(p,r,Color(paint),true,-1.,true)

func _oval(p:Vector2,x:float,y:float,paint:String,tilt:=0.)->void:
	var pts:=PackedVector2Array()
	for i in 24:
		var a:=TAU*i/24.
		pts.append(p+Vector2(cos(a)*x,sin(a)*y).rotated(tilt))
	draw_colored_polygon(pts,Color(paint))
	pts.append(pts[0])
	draw_polyline(pts,Color(paint),.65,true)

func _bar(a:Vector2,b:Vector2,paint:String,width:=3.)->void:
	draw_line(a,b,Color(paint),width,true)
	_disc(a,width*.5,paint)
	_disc(b,width*.5,paint)

func _path(coords:Array,paint:String,width:=3.,fill:=false)->void:
	var points:=PackedVector2Array()
	for i in range(0,coords.size(),2):points.append(Vector2(coords[i],coords[i+1]))
	if fill:draw_colored_polygon(points,Color(paint))
	else:
		draw_polyline(points,Color(paint),width,true)
		_disc(points[0],width*.5,paint)
		_disc(points[-1],width*.5,paint)

func _leaves(p:Vector2,s:=1.)->void:
	_oval(p+Vector2(-7,-3)*s,10*s,5*s,LEAF,.56)
	_oval(p+Vector2(6,-5)*s,10*s,5*s,GREEN,-.76)
	_bar(p,p+Vector2(-10,-5)*s,"bad76d",1.6*s)
	_bar(p,p+Vector2(9,-8)*s,LEAF,1.6*s)

func _tomato(p:Vector2,s:=1.)->void:
	_disc(p,10*s,"b63935")
	_disc(p-Vector2(0,1)*s,8.8*s,"f3674a")
	for i in 3:
		var dir:=Vector2.UP.rotated(i*TAU/3.+.4)
		_oval(p+dir*4.4*s,1.55*s,2.3*s,"ffe394",dir.angle())
	_disc(p,2*s,"ffe0a0")

func _berry(p:Vector2,s:=1.)->void:
	_oval(p+Vector2(0,1)*s,8.5*s,10*s,RED)
	_oval(p-Vector2(2,2)*s,5*s,6*s,"f96964")
	for offset:Vector2 in [Vector2(-4,-3),Vector2(3,0),Vector2(-1,5)]:
		_oval(p+offset*s,1.*s,1.45*s,"fff2bc")
	_leaves(p-Vector2(0,7)*s,.58*s)

func _flower(p:Vector2,s:=1.,on_paper:=false)->void:
	if on_paper:
		for i in 5:_disc(p+Vector2(1,2)+Vector2.UP.rotated(TAU*i/5.)*7.*s,5.6*s,CAST_SHADOW)
	for i in 5:
		var dir:=Vector2.UP.rotated(TAU*i/5.)
		_disc(p+dir*7.*s,5.6*s,"d6632d")
		_disc(p+dir*6.4*s-Vector2(0,1)*s,5.*s,"ff9342")
	_disc(p,4*s,"ffe692")

func _mushroom(p:Vector2,s:=1.)->void:
	_bar(p,p+Vector2(0,8)*s,"bf855c",7.*s)
	_bar(p,p+Vector2(0,7)*s,CREAM,5.*s)
	_oval(p,11*s,7.5*s,"905238")
	_oval(p-Vector2(0,1)*s,10*s,6.*s,"c77c49")
	for x in [-1,1]:
		_bar(p+Vector2(-4*x,-4)*s,p+Vector2(4*x,2)*s,"ffe7b5",1.9*s)

func _face(p:Vector2,s:=1.)->void:
	for signum in [-1,1]:
		_oval(p+Vector2(signum*5,-1)*s,1.4*s,1.9*s,INK)
		_oval(p+Vector2(signum*7,2)*s,1.9*s,1.1*s,"f18b76")
	draw_arc(p,2.25*s,.22,PI-.22,9,Color(INK),1.35*s,true)

func _toast_colors(finish:String)->Array:
	match finish:
		"浅烤","嫩煎":return ["c47643","f8b857","ffdb76"]
		"焦边","酥脆":return ["88452e","d3803a","efab44"]
	return [CRUST,TOAST,GOLD]

func _yolk(p:Vector2,s:=1.)->void:
	_disc(p,12*s,"da802b")
	_disc(p-Vector2(0,1)*s,11*s,"fcb533")
	_oval(p+Vector2(-3,-5)*s,4*s,2.35*s,"fff3ab",-.5)

func _egg(p:Vector2,s:=1.)->void:
	for layer in 2:
		var shade:="ddb371" if layer==0 else RICE
		for i in 6:
			var dir:=Vector2.UP.rotated(i*PI/3.)
			_disc(p+dir*12.*s,([10,12,11,12,10,14][i]+(1.8 if not layer else 0.))*s,shade)
		_disc(p,15*s,shade)
	_yolk(p,s)

func _omelet()->void:
	_oval(Vector2(0,6),38,24,CRUST)
	_oval(Vector2(0,3),38,24,"f89828")
	_oval(Vector2(-1,0),36,22,GOLD)
	_oval(Vector2(-8,-7),22,9,"ffe689",-.2)
	_path([-26,0,-21,-6,-14,0,-7,-6,1,0,9,-6,17,0,24,-6],RED,4.8)
	_face(Vector2(0,10),1.13)
	_leaves(Vector2(18,26),.9)
	_tomato(Vector2(28,20),.71)
