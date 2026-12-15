extends "res://old_boat/trail_props.gd"

## 竿、线、浮子以及鱼始终是同一组图元。握住时画在躯干之前、豆豆手之后。
const GRIP:=Vector2(-36,-41)
const FLOAT_AT:=Vector2(133,-12)
var action: Node
var detail:=0.0
var t:=0.0
var handle:=GRIP
var angle:=0.
var raised:=0.


func _init() -> void:
	super("rod")


func set_grip(lift: float) -> void:
	raised=lift
	handle=GRIP+Vector2(13*lift,-1.7*lift-1.1*sin(lift*PI))
	var tension: float=action.force if action and action.mode=="reel" else 0.
	var bite:=smoothstep(0,.14,action.age) if action and action.mode=="bite" else 0.
	var pull:=_pull()
	angle=detail*(.086*lift+lift*(.022*bite-.13*tension-.19*pull+.009*tension*sin(t*13)))
	queue_redraw()


func _pull() -> float:
	if not action or action.mode not in ["fish","weed"]: return 0.
	return smoothstep(0,.62,action.age)*(1.-smoothstep(1.46,2.24,action.age))


func grasp(distance: float) -> Vector2:
	return handle+Vector2(distance,-distance*.54).rotated(angle)


func _draw() -> void:
	var mode: String=action.mode if action else ""
	var age: float=action.age if action else 0.
	var bite:=smoothstep(0,.14,age) if mode=="bite" else 0.
	var tension: float=action.force if mode=="reel" else 0.
	var pull:=_pull()
	pull*=raised
	var wobble:=.8*sin(t*3)+raised*(bite*(9+1.8*sin(t*19))+tension*(4+3*sin(t*15)))
	var at:=FLOAT_AT+Vector2(4*sin(t*2)+4*tension*sin(t*8),wobble)*detail
	at+=Vector2(-2,-36)*pull*detail
	if detail>0:
		_water(at,pull,mode,age)
	draw_set_transform(handle-GRIP.rotated(angle),angle)
	_pole()
	if detail>0:
		_reel()
		for f in [.34,.57,.77,.95]:
			var pt:=GRIP.bezier_interpolate(Vector2(-4,-57),Vector2(68,-105),Vector2(102,-87),f)
			line(pt+Vector2(-.5,-2),pt+Vector2(.5,2),Color(DEEP,detail),1.7)
			oval(pt.x+.7,pt.y+2.7,1.25,1.25,Color.TRANSPARENT,.72,Color(LIGHT,detail))
	draw_set_transform(Vector2.ZERO)
	var tip:=handle+(Vector2(101,-87)-GRIP).rotated(angle)
	var sag:=5*(1.-tension)
	arc_line([tip.x,tip.y,tip.x-sag*.2,tip.y+19,at.x-sag,at.y-22,at.x,at.y],DEEP,1.35-.57*detail)
	if detail>0:
		arc_line([tip.x+.4,tip.y,tip.x+.4-sag*.2,tip.y+19,at.x+.4-sag,at.y-22,at.x+.4,at.y],Color(SNOW,.8*detail),.31)
	draw_set_transform(at-Vector2(99,-12))
	_bobber()
	if detail>0:
		oval(97,-16,1.5,1,Color(SNOW,detail))
		line(Vector2(95,-11),Vector2(103,-11),Color(GOLD,detail),.8)
		arc_line([103,-17,105,-13,103,-7,100,-7],Color(BARK,.58*detail),1.34)
		arc_line([96,-9,97,-8,99,-8,100,-8],Color(SNOW,detail),1.47)
	draw_set_transform(Vector2.ZERO)
	if mode=="fish" and age<2.35 and raised>0:
		var release:=smoothstep(1.34,2.32,age)
		var fish:=at+Vector2(21*release,17-19*sin(PI*release))
		if release<.3:
			line(at+Vector2(0,6),fish+Vector2(-8,1),Color(DEEP,raised*detail*(1.-smoothstep(.0,.3,release))),.48)
		_swimmer(fish,Color("d7f0d9",raised*detail*(1.-smoothstep(1.87,2.35,age))))
	elif mode=="weed" and pull>0:
		for i in 4:
			arc_line([at.x,at.y+6,at.x+8,at.y+14,at.x-7,at.y+19,at.x+5*sin(i*3+t*3),at.y+18+i*3],Color(SAGE if i%2 else MOSS,pull*detail),1.8)


func _reel() -> void:
	# 把手下面的铜轮随收线转动，轮缘及过线环共用黄铜。
	var center:=Vector2(-9,-45)
	line(Vector2(-9,-53),center,Color(WOOD,detail),4.)
	oval(-9,-44,8.3,7.6,Color(WOOD,detail))
	oval(-9,-45,7.4,7.4,Color(OAK,detail),.95,Color(WOOD,detail))
	oval(-9,-45,6.6,6.6,Color(DEEP,detail),1.15,Color(LIGHT,detail))
	var spin: float=action.progress*TAU*4.
	for i in 6:
		var pt:=center+Vector2.from_angle(spin+i*TAU/6.)*4.1
		oval(pt.x,pt.y,1.22,1.22,Color(GOLD,detail))
	oval(-9,-45,2.25,2.25,Color(LIGHT,detail))
	var end:=center+Vector2.from_angle(spin+.2)*6.
	line(center,end,Color(PAPER,detail),1.17)
	oval(end.x,end.y,1.31,1.3,Color(BARK,detail),.46,Color(WOOD,detail))
	arc_line([-35,-43,-30,-46,-21,-51,-14,-54],Color(LIGHT,detail*.75),.86)
	for j in 6:
		line(Vector2(-31+j*2.7,-41-j*1.42),Vector2(-30+j*2.7,-39-j*1.42),Color(WOOD,.65*detail),.68)


func _water(at: Vector2,pull: float,mode: String,age: float) -> void:
	var splash:=mode in ["bite","reel"] or (mode=="fish" and age>1.8)
	var surface:=Vector2(at.x,-4)
	if mode in ["cast","bite","reel"]:
		_swimmer(surface+Vector2(18+12*sin(t*2.3),5+4*sin(3*t)),Color(DEEP,.32*detail))
	for i in 3:
		var p:=fposmod(t*(1.4 if splash else .6)+i/3.,1.)
		var size_x:=7+p*18
		oval(surface.x,surface.y+4*p,size_x,size_x*.33,Color.TRANSPARENT,1.-.55*p,Color(SNOW,.84*detail*(1-pull)*(1-p)))
	if splash:
		for i in 6:
			var p:=fposmod(t*2+i*.37,1.)
			oval(at.x+(i-2.5)*9*p,-6-42*p*(1-p),.83,1.3,Color(SNOW,detail*(1-p)))


func _swimmer(at: Vector2,c: Color) -> void:
	var edge:=Color(DEEP,c.a*.86)
	draw_set_transform(at,-.28+.23*sin(t*12))
	poly([8,0,17,-5+2*sin(17*t),15,0,17,5+2*sin(17*t)],c,.8,edge)
	curve([-12,0,-8,-8,6,-6,11,0,4,6,-9,6,-12,0],c,.9,edge)
	arc_line([-10,-1,-4,-5,5,-4,9,0],Color(Color("4398a6"),c.a),1.8)
	oval(-6,0,1.1,1.1,edge)
	poly([0,0,6,1,5,4],Color(Color("80baaf"),c.a),.6,edge)
	draw_set_transform(Vector2.ZERO)
