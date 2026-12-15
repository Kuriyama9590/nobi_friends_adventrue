extends "res://mill_town/landscape_paint.gd"

## 局部动作都以原屋门槛为原点。地景不换层，门板、地秤和橱窗使用同一组构件。
const Paper=preload("res://mill_town/landscape_paint.gd")
const Resident=preload("res://mill_town/landscape_neighbor.gd")
var _id: String
var _x: float
var _width: float
var _panel: Paper
var _ribbon: Paper
var _resident: Resident
var _front:=Paper.new()
var _time:=0.0
var _age:=0.0
var _started:=-1.0
var _open:=0.0
var _lift:=0.0
var _fade:=0.0
var _away:=false
var _done:=false
var _knock:=false
var _fruit:=false
var _mode: String
var _sack:=Vector2.ZERO
var _wrong:=false
var _revisit:=false
static var _font: SystemFont


func setup(id: String,x: float,w: float,leaf: Callable) -> void:
	_id=id
	_x=x
	_width=minf(w,213)
	if id.begins_with("H") or id=="04":
		# 门板的雕花和五金只绘制一次。只改变以左边铰链为轴的投影。
		_panel=Paper.new()
		add_child(_panel)
		_panel.material=material
		_panel.draw.connect(leaf.bind(_panel))
		if id=="04":
			_ribbon=Paper.new()
			add_child(_ribbon)
			_ribbon.material=material
			_ribbon.draw.connect(_unfold)
		_resident=Resident.new()
		_resident.index=7 if id=="04" else int(id.substr(1))-1
		add_child(_resident)
		_resident.scale=Vector2.ONE*.89
		_resident.hide()
		# 托盘时两只手要压在盘沿上，改由前层绘制。
		if id.begins_with("H"):
			for hand in _resident._hands: hand.hide()
	add_child(_front)
	_front.draw.connect(_foreground)
	hide()


func update_action(action: Node,amount: float,t: float) -> void:
	if not visible:
		_started=-1
		_age=0
		_wrong=false
		_revisit=_id!="11" and action.done
		show()
	_time=t
	if _id=="18" and action.age<_age: _wrong=not action.done
	_age=action.age
	_fruit=action.flags.get("apple",false)
	if _id=="11":
		_mode=action.mode
	else:
		_done=action.done
		_away=action.flags.get("away",false) and _id.begins_with("H")
		_knock=_id=="04" or action.stage>0 or _done
		if _knock and _started<0: _started=t-_age
	withdraw(amount)


func withdraw(amount: float) -> void:
	_fade=smoothstep(.27,.72,amount)
	_lift=1.0 if _revisit else smoothstep(0,.73,_age) if _done else 0.0
	if _resident:
		var fraction:=smoothstep(.16,.65,_time-_started) if _knock and not _away else 0.0
		_open=fraction*_fade
		var angle:=_open*1.42
		var edge:=Vector2(cos(angle),-.079*sin(angle))
		_panel.transform=Transform2D(edge,Vector2.DOWN,Vector2(-43,0)+edge*43)
		_panel.self_modulate=Color.WHITE.darkened(_open*.19)
		if _ribbon: _ribbon.queue_redraw()
		_resident.visible=_open>.69
		if _resident.visible:
			_resident.modulate.a=smoothstep(.69,.95,_open)
			_resident.position=Vector2(6,-9+10*_open)
			_resident.pose(_time,false,Vector2.DOWN)
			if _id=="04":
				_resident._hands[0].position=Vector2(-17,-24).lerp(Vector2(-27,-31),_lift)
				_resident._hands[1].position=Vector2(17,-24+sin(_time*2))
	_front.modulate.a=_fade
	queue_redraw()
	_front.queue_redraw()


func _draw() -> void:
	match _id:
		"09": _weigh()
		"18": _pick()
		_:
			if _resident: _door()


func _unfold() -> void:
	var give:=_lift*_fade
	var pos:=Vector2(-_x,-110).lerp(Vector2(-37,-39),give)
	pos.y-=23*sin(PI*give)
	scarf(_ribbon,pos,give)


func _foreground() -> void:
	match _id:
		"10": _coach()
		"11": _cook()
		"04":
			if _lift>.8: _shine(Vector2(-45,-12),1.0)
		"09":
			if _done and _lift<.99:
				for s in [-1,1]: _paw(_sack+Vector2(s*23,-24),Color("fff7ef"))
			if _lift>.94: _ticket(Vector2(-_x-48,-63),"十斤",.08)
		"18": _pouch()
		_:
			if _resident: _serve()


func _door() -> void:
	if _open>0:
		box(Rect2(-43,-105,86,102),Color("5c392c"),16,2)
		wash(Rect2(-33,-100,66,94),Color("995938"),Color("ffd979"))
		for side in [-1,1]:
			var x: float=side*36
			draw_polygon([Vector2(x,-98),Vector2(x,-7),Vector2(x-side*8,-14),Vector2(x-side*8,-90)],
				[Color("412338ac"),Color("5228444f"),Color("d9823d40"),Color("9d65362e")])
			draw_line(Vector2(x,-98),Vector2(x,-11),Color("ffcb6963"),1,true)
		wash(Rect2(-34,-98,68,37),Color("412336a1"),Color("55273600"))
		halo(Vector2(10,-55),Vector2(50,56),Color("fff991c8"))
		for i in 4:
			timber(Vector2(-35,-33+i*8),Vector2(36,-33+i*8),7,OAK)
		halo(Vector2(2,-5),Vector2(53,13),Color("4c2428c3"))


func _serve() -> void:
	var p:=_front
	var age:=_time-_started
	if _knock and age<.38 and not _done:
		var tap:=absf(sin(age*TAU/.38))
		var at:=Vector2(25+tap*5,-40+tap*8)
		_paw(at,Color("fffdf0"))
		for j in 3:
			var v:=Vector2.from_angle(-2.1+j)
			p.line(at+v*10,at+v*(11+tap*7),SUN,2)
	var lift:=_open if not _away else 0.0
	var plate:=Vector2(6,15-29*lift)
	p.halo(Vector2(9,17),Vector2(43,11),Color("301529a8"))
	p.oval(plate.x,plate.y+3,29,8,OAK,1.5)
	p.oval(plate.x,plate.y,30,8,HONEY,1.7)
	p.oval(plate.x,plate.y,25,5,Color("d79256"),1,SUN)
	p.arc_line([plate.x-26,plate.y+5,plate.x-10,plate.y+10,plate.x+11,plate.y+10,plate.x+26,plate.y+5],GOLD,1.1)
	for i in 16:
		var d:=Vector2.from_angle(i*TAU/16)
		p.draw_line(plate+d*Vector2(26,6),plate+d*Vector2(29,7),Color("7f3525c4"),1,true)
	if _knock and _away:
		_ticket(Vector2(32,-40),"放在这里",-.11)
	if _done:
		var point:=plate+Vector2(-48*(1-_lift),-3-17*sin(_lift*PI))
		_pancake(point,21,6)
		if _away and _lift>.68:
			p.arc_line([point.x-21,point.y-3,point.x-13,point.y+6,point.x+11,point.y+8,point.x+21,point.y-3],RUST,3)
			p.oval(point.x,point.y+4,4,3,GOLD,1)
		else:
			_steam(point)
		if _lift<.83:
			for s in [-1,1]: _paw(point+Vector2(s*18,6+4*_lift),Color("fffaf2"))
	if lift>.9:
		for s in [-1,1]: _paw(plate+Vector2(s*24,2),Color(Resident.SKIN[_resident.index]))


func _paw(at: Vector2,c: Color) -> void:
	_front.oval(at.x,at.y,6.8,6.5,c,1.6,DARK)
	_front.oval(at.x-2,at.y-2,2.2,1.5,Color("fffae589"))


func _ticket(at: Vector2,text: String,tilt: float) -> void:
	if not _font:
		_font=SystemFont.new()
		_font.font_names=["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"]
		_font.font_weight=700
	var p:=_front
	var w:=text.length()*9+14
	p.draw_set_transform(at,tilt)
	p.box(Rect2(-w*.5,-11,w,26),CREAM,2,1.4,OAK)
	p.draw_dashed_line(Vector2(-w*.5+3,10),Vector2(w*.5-3,10),HONEY,1,2)
	p.tack(0,-10)
	p.draw_set_transform(at,tilt,Vector2.ONE*.25)
	p.draw_string(_font,Vector2(-w*2,17),text,HORIZONTAL_ALIGNMENT_CENTER,w*4,36,DARK)
	p.draw_set_transform(Vector2.ZERO)


func _shine(at: Vector2,magnitude: float) -> void:
	var q:=magnitude*(.82+.16*sin(_time*6.2))
	for i in 2:
		_front.shape(Art.star(at+Vector2((14-i*26)*q,-12+6*i),q*(6-2*i),4,.32),Color("fffba6"),.8,OAK)


func _steam(at: Vector2) -> void:
	for j in 3:
		var f:=fposmod(_time*.67+j/3.0,1.0)
		var x:=at.x-12+j*11
		var y:=at.y-8-f*14
		_front.arc_line([x,y,x+5,y-6,x-6,y-11,x+1,y-17],Color(1,.97,.84,.48*sin(PI*f)),1.5)


func _pancake(at: Vector2,r: float,h: float) -> void:
	var p:=_front
	p.oval(at.x,at.y+1,r,h,HONEY,1.4,OAK)
	p.oval(at.x,at.y,r-.5,h,Color("ffce73"),.9,HONEY)
	if h>3:
		p.arc_line([at.x-r*.9,at.y,at.x-r*.78,at.y-h,at.x-r*.08,at.y-h,at.x+r*.44,at.y-h*.78],Color("fff4bed1"),1.2)
	for j in 22:
		var a:=Vector2.from_angle(j*2.4)*sqrt(j/23.0)*Vector2(r*.9,h*.84)
		p.oval(at.x+a.x,at.y+a.y,1.4,.6,Color("b26430a8"))


static func scarf(p: Paper,at: Vector2,give: float) -> void:
	p.draw_set_transform(at,-.25*give,Vector2(1+.22*give,1-.31*give))
	p.poly([-11,-8,6,-6,19,42,1,46],RUST.darkened(0.18),2.2)
	p.curve([-10,-5,-21,9,-9,34,-22,58,-15,62,-8,64,1,62,11,35,4,11,11,3,24,-13,-3,-17,-10,-5],RUST,2.2,WOOD)
	p.arc_line([-15,49,-9,53,-3,53,4,53],SUN,4)
	p.arc_line([-12,11,0,9,4,0,-3,-8],Color("f2805a"),3.5)
	p.arc_line([-13,9,-18,26,-10,30,-19,56],Color("ffb671ae"),1.3)
	p.arc_line([-8,13,-2,24,-5,44,-9,46],Color("842e2c91"),2)
	for i in 9:
		var x: float=-10+2.8*sin(i*.54)
		var y:=16+i*3.4
		p.draw_polyline([Vector2(x-1,y-1),Vector2(x,y+1),Vector2(x+1.2,y-1)],Color("ffb477af"),.85,true)
	for i in 5: p.line(Vector2(-19+i*4.6,62),Vector2(-23+i*4.8,71+i%2*2),RUST,2.6)
	if give>.35:
		for j in 5:
			var petal:=Vector2(-7,41)+Vector2.from_angle(j*TAU/5)*4
			p.oval(petal.x,petal.y,3,4,CREAM,1,OAK)
		p.oval(-7,41,3,3,GOLD)
	p.draw_set_transform(Vector2.ZERO)


static func apple(p: Paper,at: Vector2,leaf: bool) -> void:
	if leaf:
		p.fruit(at.x,at.y)
		p.draw_arc(at,9.2,.16,1.3,12,Color("a83327"),1.25,true)
		p.line(at+Vector2(2,-10),at+Vector2(9,-10),Color("b8d167"),.9)
		p.draw_circle(at+Vector2(-4,-3),1.3,CREAM,true,-1,true)
	else:
		p.oval(at.x,at.y,11,10,HONEY,1.8,WOOD)
		p.line(at+Vector2(1,-6),at+Vector2(-1,-12),WOOD,2)
		p.draw_arc(at,8.4,.27,1.64,12,Color("b5663f"),2,true)
		p.oval(at.x-4,at.y-4,2.5,1.4,SUN)
		p.draw_polyline([at+Vector2(4,-8),at+Vector2(1,-3),at+Vector2(5,0),at+Vector2(1,4)],WOOD,1.7,true)


static func needle(p: Paper,at: Vector2,load_fraction: float) -> void:
	var tip:=Vector2.from_angle(-2.44+load_fraction*1.77)
	for i in 11:
		var dir:=Vector2.from_angle(-2.44+i*.177)
		p.line(at+dir*18,at+dir*22,OAK,1.3)
	p.line(at+Vector2(1,1),at+tip*17+Vector2(1,1),Color("613b354d"),3)
	p.shape([at+tip.orthogonal()*2,at+tip*18,at-tip.orthogonal()*2],RUST,.8,OAK)
	p.tack(at.x,at.y)


func _weigh() -> void:
	var q:=_lift*_fade
	var press:=smoothstep(.7,1.0,q)
	var swing:=maxf(0,_age-.6)
	needle(self,Vector2(-_x,-102),press*(1+.18*exp(-swing*6)*sin(swing*22)))
	_sack=Vector2(_x-29,2).lerp(Vector2(-_x+25,-36),q)
	_sack.y-=33*sin(q*PI)
	bag(_sack.x,_sack.y)
	draw_set_transform(_sack)
	arc_line([-26,-4,-10,3,12,-2,27,-5],Color("9c502c9f"),2.4)
	arc_line([-16,-61,-8,-59,4,-64,11,-61],CREAM,1.2)
	arc_line([-15,-51,-12,-48,6,-48,13,-51],GOLD,1.3)
	arc_line([5,-48,23,-56,24,-39,10,-46],OAK,1.5)
	arc_line([9,-48,11,-43,10,-38,17,-37],OAK,1.5)
	for i in 8:
		var a:=Vector2.from_angle(i*.8)*Vector2(16,9)+Vector2(0,-20)
		draw_line(a,a+Vector2(2,1),Color("b46d4199"),1,true)
	draw_set_transform(Vector2.ZERO)


func _pick() -> void:
	var shake:=sin(_age*32)*maxf(0,1-_age*2.4) if _wrong else 0.0
	apple(self,Vector2(_x-_width*.18+4*shake,-72-3*absf(shake)),false)
	var q:=_lift*_fade
	var at:=Vector2(_x+_width*.18,-72).lerp(Vector2(_x+27,-14),q)
	at+=Vector2(26,-17)*sin(q*PI)
	apple(self,at,true)


func _pouch() -> void:
	var p:=_front
	var x:=_x+27
	p.halo(Vector2(x,9),Vector2(29,7),Color("4b292988"))
	p.draw_arc(Vector2(x,-12),18,PI,TAU,32,OAK,2.8,true)
	p.poly([x-19,-13,x+19,-13,x+16,8,x-14,8],SEA,2)
	p.box(Rect2(x-22,-14,44,7),HONEY,3,1.5)
	p.wash(Rect2(x-14,-7,28,12),Color("19353d90"),Color("00303f00"))
	p.draw_dashed_line(Vector2(x-13,5),Vector2(x+14,5),CREAM,.8,2.3)
	p.shape(Art.star(Vector2(x,0),6,5,.58),GOLD,1)
	if _done and _lift>.78: _shine(Vector2(x,-16),1.1)
	elif _done:
		var point:=Vector2(_x+_width*.18,-72).lerp(Vector2(x,-14),_lift)
		_paw(point+Vector2(26,-17)*sin(_lift*PI)+Vector2(8,3),Color(Resident.SKIN[10]))


func _coach() -> void:
	var p:=_front
	var s:=minf(1,_width/218)
	var peg:=Vector2(_x+67*s,-121*s)
	var q:=_lift
	var at:=peg+Vector2(46*(1-q),51*(1-q)-15*sin(q*PI))
	p.draw_set_transform(at,-.14*(1-q)+.06*sin(_age*14)*exp(-_age*2))
	p.draw_arc(Vector2(0,12),11,PI,TAU,24,OAK,4,true)
	p.draw_arc(Vector2(0,12),11,PI,TAU,24,GOLD,1.4,true)
	p.box(Rect2(-17,11,34,34),SEA,7,1.9)
	p.wash(Rect2(-15,20,30,15),Color("193542ab"),Color("102d4200"))
	p.draw_dashed_line(Vector2(-11,41),Vector2(11,41),CREAM,.8,2)
	p.box(Rect2(-18,11,36,14),JADE,5,1.5)
	p.line(Vector2(-14,13),Vector2(12,13),Color("fffac896"),1)
	for x in [-14,14]: p.oval(x,19,1.65,1.65,GOLD,.85,OAK)
	p.slab(-9,24,18,12,CREAM,OAK,1)
	p.poly([-9,24,0,31,9,24],GOLD,1,OAK)
	p.oval(0,30,2.6,2.6,RUST)
	p.draw_set_transform(Vector2.ZERO)
	if _done and q<.95: _paw(at+Vector2(17,26),Color("fffdf0"))
	elif _done: _shine(peg,1)


func _cook() -> void:
	# 直接翻动铺面右边的饼铛，仍看得见后面的雨棚和两摞春饼。
	var p:=_front
	var pan:=Vector2(_x,-28)
	for j in 5:
		var ember:=_x+j*6-12
		var wave:=sin(_time*6+j)
		p.oval(ember,-11,4,4.2+wave,RUST)
		p.oval(ember,-11,2.3,2.4+wave,GOLD)
	p.halo(Vector2(_x,-11),Vector2(37,11),Color("ff963aaf"))
	var q:=smoothstep(0,.7,_age)
	var spread:=q if _mode=="pour" else 0.0 if _mode=="stove" else 1.0
	var flip:=clampf(_age/.74,0,1) if _mode=="flip" else 0.0
	var rolled:=smoothstep(.14,1.58,_age) if _mode=="roll" else 1.0 if _mode=="baked" else 0.0
	var fling:=sin(flip*PI)
	var center:=pan+Vector2(0,-5-33*fling)
	if spread>.01 and rolled<.98:
		# 饼铲由左边托起，离锅的一瞬有倾角，轮廓不与橱窗饼堆的横边重合。
		if fling>.03:
			p.halo(pan,Vector2(41,12),Color("100e26d4"))
			p.halo(center+Vector2(2,3),Vector2(59,17),Color("512326b5"))
		p.draw_set_transform(center,-.19*fling)
		_pancake(Vector2.ZERO,38*spread,10*spread*maxf(.17,absf(cos(flip*PI)))*(1-rolled))
		p.draw_set_transform(Vector2.ZERO)
		if _fruit and (_mode=="roll" or (_mode=="flip" and flip>.88)):
			for i in 4:
				var x:=_x+i*13-20
				p.oval(x,-36,9,4,RUST,1)
				p.oval(x,-37,7,3,CREAM)
	if _mode in ["stove","pour"]:
		var spoon:=Vector2(_x-24+22*q,-57-9*q)
		p.timber(spoon,spoon+Vector2(-33,-23),5,HONEY)
		if _mode=="pour" and q<1: p.line(spoon,pan+Vector2(0,-8),CREAM,4*(1-q))
		p.oval(spoon.x,spoon.y,14,6,BLUE,1.4)
		p.oval(spoon.x,spoon.y-2,12,4,CREAM)
	elif _mode!="baked":
		var turner:=Vector2(_x-28,-26-16*fling-rolled*9)
		p.timber(turner+Vector2(-39,-7),turner,5,OAK)
		p.box(Rect2(turner.x-6,turner.y-3,18,7),STONE,3,1)
	if rolled>.01:
		# 从贴近锅沿的一边往里卷，先带起一条薄边，再包住苹果片。
		var depth:=2+6*rolled
		var seam:=-25-11*rolled
		p.box(Rect2(_x-34,seam-depth,68,depth*2),GOLD,depth,1.4)
		p.oval(_x+30,seam,6,depth,CREAM,1.3,OAK)
		p.oval(_x+31,seam,3,depth*.63,RUST if _fruit else HONEY)
		p.arc_line([_x-29,seam-1,_x-23,seam-depth,_x+6,seam-1,_x+19,seam-depth*.72],SUN,1.6)
		if _mode=="baked":
			p.box(Rect2(_x-7,-47,14,22),SEA,3,1.2)
			p.shape(Art.star(center,6,5,.5),SUN,1)
			_shine(center,1.2)
	if spread>.75: _steam(center)
