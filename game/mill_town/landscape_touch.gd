extends "res://mill_town/landscape_paint.gd"

## 只画落在当前街景上的小动作。主体仍是沿路看见的那一个物件。
const NOTES := [Color("ed6349"),Color("ffc748"),Color("67bffa")]
const TUNE := [1,2,0]
const STONES := [Vector2(-69,-42),Vector2(4,-59),Vector2(81,-35)]
var key := ""
var elapsed := 0.0
var age := 0.0
var done := false
var mode := ""
var fade := 0.0
var hit := 10.0
var note := -1
var count := 0
var _previous := 0
var _start := 0
var _notes: Array = []
var _apple := Vector2(718,117)
var _site: Node2D
var _shake := 0.0
var _held := 0.0
var _token_at := Vector2.ZERO
var _opening := 0.0
var _night := false
var _leaf_alpha := 1.0


func advance(action: Node,amount: float,t: float) -> void:
	_site = get_parent()
	elapsed = t
	var entering := fade<=0
	fade = clampf(amount,0,1)
	modulate.a = fade
	visible = fade>0
	if is_instance_valid(action):
		age = action.age
		if key in ["13","20","F1"]:
			mode = action.mode
			if key=="F1":
				_apple = action.apple
				_shake = age+(float(action.catch_time) if mode=="catch" else 0.0)
				_held = age+(1.75-float(action.catch_time) if mode=="caught" else 0.0)
			else:
				note = action.last
				hit = action.time-action.hit
				_notes = action.notes
		else:
			done = action.done
			count = action.count
			_night = action.flags.get("minute",720)>=1260 or action.flags.get("minute",720)<300
			if entering:
				_previous = count
				_start = count
			if count!=_previous:
				_start = _previous
				_previous = count
	_opening = smoothstep(0.0,0.53,age) if done else 0.0
	match key:
		"13","Y1","Y5": _ring()
		"14","15","16": _market()
		"23":
			if entering: _leaf_alpha = _site._prop.modulate.a
			_site._prop.modulate.a = lerpf(_leaf_alpha,1,fade)
			var spread := _opening*fade
			if _site._spread!=spread:
				_site._spread = spread
				_site._twigs.queue_redraw()
			if _site._prop.get_child_count()>0:
				var letter: Node2D = _site._prop.get_child(0)
				letter.position = Vector2(74,-106)+Vector2(18,-9)*spread
				letter.rotation = 0.13-0.25*spread
				letter.scale = Vector2.ONE*(0.45+0.11*spread)
		"F1": _branch()
		"F3":
			_site._twigs.rotation = sin(age*18)*exp(-age*3.8)*0.55*fade if done else 0.0
		"F4":
			_site.moving.rotation = (0.57+sin(t*1.4)*0.12)*(1-fade*0.88)
			_site._knob.position = Vector2(43*_opening,-41*_opening-sin(PI*_opening)*24)*fade
			_site._knob.rotation = _opening*fade*1.27
			var unroll := smoothstep(0.29,0.78,age)*fade if done else 0.0
			var lift := smoothstep(0.11,0.48,age)*fade if done else 0.0
			_site._slip.position = Vector2(-0.5-9.5*unroll,3-54*lift)
			_site._slip.rotation = -0.21*unroll
			_site._slip.scale = Vector2(1+2.84*unroll,1+0.23*unroll)
		"F5": _site._prop.scale.x = 0.82*cos(PI*_opening*fade)
		"Y3": _site._prop.rotation = sin(age*19)*exp(-age*4)*0.17*fade if done else 0.0
	if visible: queue_redraw()


func _ring() -> void:
	if key!="13":
		note = 0 if done else -1
		hit = age
	for i in _site._swing.size():
		var bell_node: Node2D = _site._swing[i]
		var idle := 0.08*sin(elapsed*2.4+0.8*i)+0.035*sin(elapsed*4.7+i)
		var swing := 0.52*sin(17*hit)*exp(-3.7*hit) if i==note else 0.0
		bell_node.rotation = idle+swing*fade
		if i==note: _token_at = bell_node.transform*Vector2(0,56 if i==1 else 40)


func _market() -> void:
	for i in _site._goods.size():
		var prop: Node2D = _site._goods[i]
		var start: Vector2 = prop.get_meta("start")
		var dest := start
		var turn := 0.0
		var alpha := 1.0
		match key:
			"14":
				var travel := smoothstep(0.13*i,0.51+0.13*i,age) if done else 0.0
				dest = start.lerp(Vector2(8+i*33,54),travel)
				dest.y -= 13*sin(travel*PI)
			"15":
				var bag_no := floori(i/3.0)
				if bag_no<count:
					var delay: float = 0.075*(bag_no-_start)+0.04*(i%3)
					var f := 1.0 if bag_no<_start else smoothstep(delay,0.32+delay,age)
					dest = start.lerp(_slot(bag_no)+Vector2(0,-15),f)
					dest.y -= 24*sin(f*PI)
					turn = f*PI*2
					alpha = 1-smoothstep(0.84,1.0,f)
			"16":
				if done:
					dest = start.lerp(Vector2(46,-33),_opening)
					turn = 0.45*sin(age*18)*exp(-age*1.8)
					dest += Vector2(sin(age*18)*12,-12*absf(sin(age*18)))*exp(-age*1.6)
		prop.position = start.lerp(dest,fade)
		prop.rotation = turn*fade
		prop.modulate.a = lerpf(1,alpha,fade)


func _branch() -> void:
	# 树枝、果柄和果子是果园里的原节点，掉落距离由接果进度映射到树下。
	var stem: Node2D = _site._drop
	var trunk := stem.get_parent() as Node2D
	var shake := 0.0
	if mode in ["drop","catch"]: shake = sin(_shake*20)*exp(-_shake*3.9)*0.048
	trunk.rotation = fade*shake
	var born := Vector2(41,-65)
	var falling := (_apple-Vector2(718,117))*Vector2(0.27,0.26)
	var pos := born+falling
	if mode=="tree": pos = born
	var lift := 0.0
	if mode=="catch":
		lift = smoothstep(0,0.2,_held)
	elif mode=="caught":
		lift = (1-smoothstep(0.01,0.36,age))*smoothstep(0,0.2,_held)
	_site._basket.position.y = -13*fade*lift
	_site._weave.position = _site._basket.position
	if mode in ["catch","caught"]: pos.y = minf(pos.y,18.4-13*lift)
	stem.position = pos if _site._taken else born.lerp(pos,fade)
	stem.rotation = fade*(falling.x*0.08+0.005*falling.y)
	stem.visible = not _site._taken or fade>0
	stem.modulate.a = fade if _site._taken else 1.0
	_token_at = trunk.transform*stem.position


func _slot(i: int) -> Vector2:
	return Vector2(-79+40*i,58)


func _draw() -> void:
	match key:
		"13","Y1","Y5": _echo()
		"20": _spring()
		"F1":
			if mode=="caught" or mode=="tree": _gleam(_token_at+Vector2(11,-11),0.61+0.39*sin(elapsed*4))
		"14":
			for i in 2:
				oval(-84+i*30,54,11,6,GOLD,1.4,WOOD)
				oval(-84+i*30,53,7,3,SUN,1,OAK)
			if done and age<1.1: _gleam(Vector2(62,43),sin(PI*age/1.1))
		"15":
			for i in count:
				var f := 1.0 if i<_start else smoothstep(0.075*(i-_start),0.36+0.075*(i-_start),age)
				if f>0: _packet(_slot(i),f)
		"16":
			if done:
				_packet(Vector2(-52,38),_opening)
				if age<1: _gleam(_site._goods[0].position+Vector2(17,1),sin(PI*age))
		"22": _stream()
		"23": _willow()
		"F2": _mail()
		"F3": _mint()
		"F4": _scroll()
		"F5": _guide()
		"F6": _prints()
		"Y2": _poster()
		"Y3": _lost()
		"Y4": _shade()


func _gleam(at: Vector2,pulse: float) -> void:
	if pulse<0.01: return
	shape(Art.star(at,pulse*6,4,0.30),CREAM,0.7,GOLD)


func _echo() -> void:
	if note>=0 and hit<0.84:
		var f := hit/0.84
		var tint: Color = NOTES[note] if key=="13" else GOLD
		halo(_token_at,Vector2(53,56),Color(tint,(1-f)*0.74))
		for side in [-1,1]:
			for j in 2:
				draw_arc(_token_at,24+19*f+7*j,side*PI/2-2.03,side*PI/2-1.13,14,Color(CREAM,1-f),2,true)
		_gleam(_token_at+Vector2(17,-18),sin(PI*f))
	if key=="13":
		for i in _notes.size():
			var at := Vector2((i-1)*18,-93)
			oval(at.x,at.y,5.7,5.7,NOTES[_notes[i]],1.2,WOOD)
			oval(at.x-1,at.y-2,1.7,1.1,CREAM)
	else:
		var x := -64 if key=="Y1" else 64
		draw_set_transform(Vector2(x,4),-0.12)
		slab(-21,-30,42,48,CREAM,WOOD,1.8)
		slab(-8,-32,16,6,SEA if key=="Y1" else BLUE)
		for i in 3:
			var y := -19+i*12
			line(Vector2(-15,y),Vector2(4,y),HONEY,1.5)
			if done and age>0.1*i:
				draw_polyline([Vector2(7,y),Vector2(10,y+3),Vector2(16,y-4)],SEA,1.7,true)


func _spring() -> void:
	for i in 3:
		var stone: Vector2 = STONES[i]
		var tint: Color = NOTES[TUNE[i]]
		var impact := age-0.55-i*0.74 if mode=="listen" else 5.0
		if impact>=-0.55 and impact<0:
			var f := 1+impact/0.55
			var p := stone+Vector2(0,-46*(1-f*f))
			line(p-Vector2(0,3+9*f),p,Color("f1ffffab"),1.5)
			oval(p.x,p.y,4,5,tint,1,CREAM)
		if impact>=0 and impact<0.72:
			var f := impact/0.72
			halo(stone,Vector2(43,37),Color(tint,1-f))
			oval(stone.x,stone.y+23,8+f*31,3+f*11,Color.TRANSPARENT,2,Color(CREAM,1-f))
			for s in [-1,1]:
				var p := stone+Vector2(25*s*f,24*f-sin(PI*f)*22)
				oval(p.x,p.y,2,3,Color("e3ffff"))
			_gleam(stone-Vector2(0,8),sin(PI*f))
		if impact>=0:
			oval(stone.x,stone.y,6.4,3.8,tint,1.2,CREAM)
			oval(stone.x-2,stone.y-1,2,1,CREAM)


func _packet(at: Vector2,f: float) -> void:
	if f<=0.004: return
	draw_set_transform(at,0,Vector2.ONE*f)
	poly([-16,-24,14,-24,17,-4,11,0,-11,0,-17,-4],Color("cd874d"),1.4)
	poly([-14,-22,-8,-22,-11,-6,-4,-1,-12,-2,-16,-5],Color("f6c785"),0)
	poly([13,-20,16,-5,11,-1,4,-1,10,-6,8,-15],OAK,0)
	poly([-15,-24,-11,-31,-2,-28,7,-32,14,-25,9,-19,-10,-19],SUN,1.2)
	arc_line([-13,-21,-7,-19,8,-18,13,-21],WOOD,3.1)
	arc_line([-13,-22,-7,-20,8,-19,13,-22],RUST,2.1)
	oval(5,-20,3.3,2.3,RUST,0.9,WOOD)
	line(Vector2(5,-20),Vector2(11,-16),RUST,1.6)
	oval(0,-9,5.3,4.9,OAK,0.9,WOOD)
	oval(0,-6,3.8,1.7,SUN)
	oval(-1,-11,1.6,1,CREAM)
	draw_set_transform(Vector2.ZERO)


func _stream() -> void:
	var gap := clampf(-_site._gate_y,0,45)
	if gap>0.5:
		wash(Rect2(-69,-10-gap,138,gap),Color("1e5062"),Color("72c9b1"))
		for i in 15:
			var f := fposmod(elapsed*(0.65+(i%4)*0.12)+i*0.297,1)
			var p := Vector2(-65+113*f,-10-gap*(0.09+0.086*(i%10)))
			line(p,p+Vector2(8+2*(i%5),0.5),Color(CREAM,0.74*sin(f*PI)),1.6)
		for i in 2:
			var f := fposmod(elapsed*0.57+i*0.51,1)
			var p := Vector2(-49+101*f,-10-gap*(0.27+0.41*i)+2*sin(TAU*f))
			_leaf(p,0.28*sin(f*TAU),smoothstep(11,32,gap)*sin(f*PI),i==0)
	# 木廊和闸顶右侧相接，叶子顺着廊下露出的一小段水面漂走。
	var flow := smoothstep(0.12,1.42,age) if done else 0.0
	var at := Vector2(137+84*flow+8*cos(elapsed*3),-139+7*flow+3*sin(elapsed*3))
	_leaf(at,sin(elapsed*3)*0.4,(1-smoothstep(0.84,1,flow))*0.88,true)


func _leaf(at: Vector2,turn: float,s: float,golden: bool) -> void:
	if s<0.04: return
	draw_set_transform(at,turn,Vector2.ONE*s)
	oval(1,2,9,4,Color("18516377"))
	curve([-8,0,-5,-9,4,-5,10,0,5,5,-4,7,-8,0],GOLD if golden else GRASS,1,WOOD)
	line(Vector2(-11,0),Vector2(4,0),SUN,1)
	line(Vector2(1,0),Vector2(3,-2),SUN,0.9)
	if done: line(Vector2(-14,1),Vector2(-21,1),Color("e2fff2ad"),1.6)
	draw_set_transform(Vector2.ZERO)


func _willow() -> void:
	if not done: return
	var p := Vector2(88,-29)+Vector2(19,-13)*_opening
	_gleam(p+Vector2(14,-17),0.61+0.39*sin(elapsed*3))
	oval(p.x-15,p.y+11,4,2.6,HONEY,1.3,WOOD)
	oval(p.x-11,p.y+9,4,1.6,GRASS)


func _mail() -> void:
	var f := _opening
	timber(Vector2(23,-55),Vector2(23,-91),3,OAK)
	poly([23,-91,44,-91,39,-85,43,-78,23,-78],RUST,1.5)
	if f<0.02: return
	draw_set_transform(Vector2(0,-57-22*f),0.09*f,Vector2(0.52+0.48*f,f))
	slab(-32,-22,64,43,CREAM,OAK,1.3)
	for x in [-20,-4]:
		slab(x,-13,13,17,SUN,OAK,1)
		slab(x+1,-11,11,5,Color.WHITE,OAK,0.7)
		slab(x,0,13,9,JADE,OAK,0.7)
	oval(20,4,7,5,HONEY,1.2)
	arc_line([13,4,13,-7,26,-7,27,4],OAK,1.2)


func _mint() -> void:
	for i in 4:
		var f := clampf((age-0.05*i)/0.7,0,1) if done else 0.0
		var p := Vector2(-25+i*15,-36+6*(i%2))+Vector2(i*8-14,37*f-16*sin(f*PI))*f
		oval(p.x,p.y,2.7,3.1,Color("b5f2eb"),0.8,SEA)
		oval(p.x-0.8,p.y-1,1,0.9,Color.WHITE)
		if done and age<1.4:
			var q := Vector2(-23+13*i+5*sin(age*7+i),-30-age*39)
			_gleam(q,sin(PI*age/1.4)*0.65)


func _scroll() -> void:
	if not done or age<0.29: return
	var slip: Node2D = _site._slip
	var at: Vector2 = _site.moving.transform*slip.position
	draw_set_transform(at,_site.moving.rotation+slip.rotation,slip.scale/Vector2(3.84,1.23))
	for i in 2: line(Vector2(-18,-8+i*5),Vector2(0,-8+i*5),OAK,1)
	poly([0,4,17,3,11,9,5,9],RUST,1)
	poly([7,2,8,-9,16,1],JADE,1)


func _guide() -> void:
	if _site._prop.scale.x>=-0.01: return
	# 对齐路牌的原木板，转到背面后露出旧刻痕。
	draw_set_transform_matrix(_site._prop.transform*Transform2D(0.072,Vector2(0,-88))*Transform2D.FLIP_X)
	poly([-31,-15,31,-16,46,-1,31,11,-31,11],Color("e9a866"),0)
	line(Vector2(-32,-12),Vector2(31,-13),Color("ffdb94"),2)
	var points := PackedVector2Array([Vector2(-26,5),Vector2(-16,-1),Vector2(-8,5),Vector2(5,-5),Vector2(12,3)])
	draw_polyline(points,WOOD,3.2,true)
	draw_polyline(points,SUN,1.1,true)
	oval(-26,5,2.5,2.5,SEA,1,WOOD)
	for x in [17,24]:
		slab(x-2.8,-3,5.6,10,CREAM,WOOD,1)
		poly([x-4,-3,x,-10,x+4,-3],RUST,1)
		oval(x,0,1.4,1.8,SEA)


func _prints() -> void:
	if not done: return
	for i in 4:
		var f := clampf(3.6*age-i,0,1)
		draw_arc(Vector2(-2,-19),8+7*i,0,TAU*f,28,Color("fff1ae99"),1.5,true)
		if f>0.8:
			var x := -17+10*i
			var y := -18-5*(i%2)
			oval(x,y,2.7,2,OAK)
			for j in 3: oval(x-2.5+j*2.5,y-3.5,0.95,1.2,OAK)


func _poster() -> void:
	var f := _opening
	var x := -23.0
	var y := -30.0-58*f
	if y<-33:
		slab(x+2,y,42,-31-y,CREAM,HONEY,1)
		for i in 4:
			var row := -40-i*10
			if row<y+5: break
			oval(x+8,row,2,2,SEA)
			line(Vector2(x+15,row),Vector2(x+37-i%2*5,row),OAK,1.3)
	poly([x,y-5,x+42,y-10,x+42,y,x+10,y+7],SUN,1.1)
	line(Vector2(x+3,y-3),Vector2(x+39,y-8),CREAM,2)


func _lost() -> void:
	halo(Vector2(17,-17),Vector2(21,13),Color("31172b9a"))
	for i in 12:
		var q := Vector2(17,-25)+Vector2.from_angle(i*TAU/12)*10.3
		oval(q.x,q.y,4,4,RUST,1,WOOD)
	oval(17,-25,12,12,RUST)
	for i in 5:
		var q := Vector2(17,-25)+Vector2.from_angle(i*0.31-2.7)*8.2
		oval(q.x,q.y,2,2,Color("ff996e"))
	if done:
		draw_set_transform(Vector2(-14,-24-_opening*46),-0.33)
		box(Rect2(-11,-16,23,31),JADE,10,2,WOOD)
		oval(-11,1,6,7,JADE,1.2)
		arc_line([7,-10,11,-7,8,6,6,10],SEA,2.2)
		for i in 5:
			var q := Vector2.from_angle(i*TAU/5)*4
			oval(q.x,q.y,2.5,2.5,CREAM)
		oval(0,0,2.4,2.4,GOLD)
		slab(-10,11,21,6,CREAM,WOOD,1.2)
		for x in range(-8,11,4): line(Vector2(x,12),Vector2(x,16),HONEY,1)
		draw_set_transform(Vector2.ZERO)
	var y := -20.0+_opening*24
	var path := [-34,y-18,-7,y+1,9,y-22,31,y-6]
	arc_line(path,WOOD,14)
	arc_line(path,RUST,11.5)
	arc_line([-34,y-21,-7,y-2,9,y-25,31,y-9],Color("ff8053"),1.8)
	for i in 3:
		line(Vector2(19+i*4,y-5+i*1.4),Vector2(22+i*4,y-14+i*1.4),CREAM,1.8)
		line(Vector2(29+i*2,y-2-i*3),Vector2(34+i*2,y+4-i*4),RUST,2.6)


func _shade() -> void:
	if not done: return
	for i in 16:
		var x := -91+12*i+sin(elapsed*1.36+0.6*i)*8
		var y := -48+i*17%67+sin(elapsed*1.69+i)*4
		halo(Vector2(x,y),Vector2(32,15),Color("24303454"))
	if _night:
		oval(61,32,5,4,OAK,1)
		oval(70,33,4,2.6,HONEY,1)
