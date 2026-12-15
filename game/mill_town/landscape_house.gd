extends "res://mill_town/landscape_base.gd"

## 东边石板、山坡瓦片和北巷木墙共用一个木架，屋面、门廊、工坊陈设单独布置。
const ROOFS := ["ab4d37","42777a","456482","978259","a5754e","60885f","83576b","b75b37","53718a","457b75","bb7846","527386"]
const Visit = preload("res://mill_town/house_visit.gd")
const TILES := {"01":"af583d","02":"44638a","03":"416869","04":"729166","05":"be5033","06":"4e7595",
	"07":"488783","09":"957148","10":"7b5046","11":"ce7539","12":"638066","17":"3c7388","18":"8b8840"}
var roof: Color
var trim: Color
var half: float
var floor_y: float
var ridge: float
var eave: float
var home: bool
var style: int
var panes: Array[Rect2] = []
var _vapor: Array[Node2D] = []
var _chimney: Vector2
var _lintel: float
var _lamp_x: float
var _clock := 0.0
var _angle := 0.0
var _foam: Node2D
var _upstairs := false
var _detail: Paper
var _visit: Visit
static var _shop_font: SystemFont


func focus_point() -> Vector2:
	return position+Vector2(29,floor_y-32)


func _stall_x() -> float:
	return (half-13+_lamp_x+18)*.5


func interaction_point() -> Vector2:
	var x:=0.0
	match key:
		"04": x=-_stall_x()*.56
		"09": x=-_stall_x()*.16
		"10","11","18": x=_stall_x()*.61
	return position+Vector2(x,floor_y-55)


func _in_use() -> bool:
	return _visit!=null and _visit.visible


func interact_local(action: Node,amount: float,t: float) -> void:
	if not home and key not in ["04","09","10","11","18"]: return
	var was_active:=_in_use()
	if amount<=0:
		if not was_active: return
		_visit.hide()
	elif is_instance_valid(action):
		if not _visit:
			_visit=Visit.new()
			_visit.material=material
			_visit.position.y=floor_y
			add_child(_visit)
			_visit.setup(key,_stall_x(),half-13-(_lamp_x+18),_moving_leaf)
		_visit.update_action(action,amount,t)
	elif was_active: _visit.withdraw(amount)
	if was_active!=_in_use():
		# 物件从立面的静态绘制交到运动层，只在交接时重画建筑。
		queue_redraw()
		if _detail: _detail.queue_redraw()


func set_detail(amount: float) -> void:
	var fade := clampf(amount,0,1)
	if not _detail:
		if fade<=0: return
		_detail = Paper.new()
		_detail.name = "Joinery"
		_detail.material = material
		_detail.draw.connect(_joinery)
		add_child(_detail)
		# 雕花和木纹压在构件上，夜灯与转动的水轮仍处在它们上方。
		move_child(_detail,0)
	_detail.visible = fade>0
	_detail.modulate.a = fade


func _joinery() -> void:
	var p := _detail
	var rng := RandomNumberGenerator.new()
	rng.seed = 718*style+int(home)
	p.draw_set_transform(Vector2(0,floor_y))
	_threshold(p,rng)
	_casing(p)
	if not (_in_use() and (home or key=="04")): _ironwork(p)
	_letters(p,rng)
	_bracket(p)
	p.draw_set_transform(Vector2.ZERO)
	for pane in panes: _glass(p,pane)
	_trade(p,rng)


func _casing(p: Paper) -> void:
	# 两侧抱框保留在原位，门扇打开时露出背光的一边。
	for s in [-1,1]:
		var x: float=s*47
		p.wash(Rect2(x-3,-93,6,75),Color("4f1c234f"),Color("ed974935"))
		p.line(Vector2(x-2,-88),Vector2(x-2,-20),Color("ffd88a99"),1)
		p.line(Vector2(x+2,-88),Vector2(x+2,-20),Color("521b219f"),1.3)
		p.arc_line([x+1,-22,x+1,-41,x-2,-61,x,-79],Color("662c2460"),.9)
		p.draw_arc(Vector2(s*33,-20),14,0 if s>0 else PI/2,PI/2 if s>0 else PI,14,Color("f9c27e80"),1.1,true)
		for y in [-92,-16]: _rivet(p,Vector2(x,y),2.5)
	p.wash(Rect2(-39,-104,78,10),Color("34232e89"),Color("34232e00"))
	p.halo(Vector2(0,0),Vector2(66,8),Color("48292a68"))


func _rivet(p: Paper,at: Vector2,r: float) -> void:
	p.draw_circle(at+Vector2(.2,.45)*r,r*1.06,Color("3023379b"),true,-1,true)
	p.draw_circle(at,r,Color("7c3f29"),true,-1,true)
	p.draw_circle(at-Vector2(.04,.16)*r,r*.8,GOLD,true,-1,true)
	p.draw_arc(at,r*.77,.1,1.85,12,Color("bd632a"),r*.25,true)
	p.draw_circle(at-Vector2(.29,.36)*r,r*.25,CREAM,true,-1,true)


func _threshold(p: Paper,rng: RandomNumberGenerator) -> void:
	# 石阶中间最常被踩，前沿磨白。两侧石缝留下碎屑和苔点。
	for i in 3:
		var edge := 52+i*7
		var y := -3+i*9
		p.wash(Rect2(-edge,y,2*edge,6),Color("56302b80"),Color("fcd19000"))
		p.draw_line(Vector2(-edge+2,y+6),Vector2(edge-2,y+6),Color("ffedc297"),1.1,true)
		for j in 11:
			var x := rng.randf_range(-32,22)
			var d := rng.randf_range(1,6)
			p.draw_line(Vector2(x,y+d),Vector2(x+rng.randf_range(2,10),y+d-0.4),Color("fff4be88"),0.8,true)
		for s in [-1,1]:
			var u: float = s*(edge-rng.randf_range(5,17))
			if s*(i-1)>0:
				p.draw_polyline([Vector2(u,y),Vector2(u-3,y+3),Vector2(u+1,y+4),Vector2(u-1,y+7)],Color("5a342f71"),0.86,true)
			for j in 5:
				var at := Vector2(s*(edge-rng.randf_range(2,13)),y+rng.randf_range(0,6))
				p.draw_circle(at,rng.randf_range(0.4,1.2),Color("887044a9"),true,-1,true)
	for i in 6:
		var v := rng.randf_range(-36,32)
		p.draw_line(Vector2(v,0),Vector2(v+10,0),SUN,1,true)


func _ironwork(p: Paper) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=718*style+int(home)
	var grain := trim.darkened(0.55)
	grain.a = 0.37
	for i in 62:
		var x := rng.randf_range(-39,39)
		var y := rng.randf_range(-40,-12)
		var h := minf(-y-7,rng.randf_range(3,21))
		p.arc_line([x,y,x-0.75,y+h*0.46,x+1.2,y+h*0.67,x,y+h],grain if i%4 else Color("ffe39b53"),0.7)
	p.wash(Rect2(-38,-41,76,12),Color("351b296e"),Color("351b2900"))
	p.wash(Rect2(-38,-14,76,9),Color("53292a00"),Color("45242b72"))
	p.wash(Rect2(-36,-98,72,16),Color("361b267c"),Color("361b2600"))
	for x in range(-34,40,14):
		p.draw_line(Vector2(x+1,-39),Vector2(x+1,-11),Color("fff5a85c"),1,true)
		p.draw_line(Vector2(x-1,-39),Vector2(x-1,-11),Color("361b2659"),1,true)
	for s in [-1,1]:
		var x: float = s*18
		p.wash(Rect2(x-13,-84,26,29),Color("1928399f"),Color("83d3c061"))
		p.draw_rect(Rect2(x-15,-86,30,33),DARK,false,1,true)
		p.draw_polyline([Vector2(x-15,-86),Vector2(x-15,-53),Vector2(x+15,-53)],Color("ffdb937c"),1.4,true)
		p.draw_line(Vector2(x-12,-83),Vector2(x+10,-83),Color("fff7cba0"),1.1,true)
		p.draw_line(Vector2(x+1,-58),Vector2(x+10,-68),Color("defff28b"),2.1,true)
		p.poly([x-4,-70,x,-76,x+4,-70,x,-64],Color("ffe3ab4f"),1,SUN)
		p.draw_line(Vector2(s*40,-87),Vector2(s*40,-14),Color("36131eac"),1.5,true)
	for y in [-91,-21]:
		p.poly([-47,y-1,-33,y-1,-26,y+2,-33,y+5,-47,y+5],Color("29132386"),0)
		p.poly([-47,y-3,-33,y-3,-26,y,-33,y+3,-47,y+3],BLUE,1,DARK)
		p.slab(-49,y-5,4,10,HONEY,DARK,1)
		p.line(Vector2(-43,y-2),Vector2(-33,y-2),Color("9fb7b5"),.85)
		p.line(Vector2(-48,y-4),Vector2(-48,y+4),CREAM,.9)
		_rivet(p,Vector2(-35,y),1.85)
	# 黄铜锁板和把手相对门板有独立的阴影与边缘高光。
	p.box(Rect2(26,-36,11,25),Color("261a268e"),5)
	p.box(Rect2(24,-38,11,25),HONEY,5,1,DARK)
	p.wash(Rect2(25,-30,9,13),Color("8c442e"),Color("ffca58"))
	p.line(Vector2(25,-29),Vector2(25,-18),CREAM,.9)
	p.line(Vector2(34,-29),Vector2(34,-18),OAK,1.2)
	p.oval(29,-21,1.85,2.0,INK)
	p.draw_line(Vector2(29,-21),Vector2(29,-17),INK,1.6,true)
	p.oval(30.6,-30,7.3,6.6,Color("40233176"))
	p.oval(29,-32,6.3,6.3,OAK,1.4,DARK)
	p.oval(28.3,-32.7,5,4.6,GOLD)
	p.oval(26.8,-34.2,2,1.4,CREAM)
	p.draw_arc(Vector2(29,-32),5.0,0.5,1.72,12,SUN,0.8,true)
	p.draw_arc(Vector2(29,-32),4.4,.13,2.6,16,HONEY,1.15,true)
	p.draw_arc(Vector2(29,-32),3.1,4.25,5.6,12,CREAM,.8,true)
	var motif := posmod(style,4)
	if motif==0 or key in ["01","05"]:
		p.line(Vector2(-11,-11),Vector2(-11,-31),SUN,1.0)
		for i in 3:
			for s in [-1,1]:
				p.line(Vector2(-11,-17-i*5),Vector2(-11+s*4,-20-i*5),GOLD,1.8)
	elif motif==1:
		p.shape(Art.star(Vector2(-10,-23),8,5,0.46),SUN,0.9,OAK)
	elif motif==2:
		p.slab(-19,-28,17,12,CREAM,OAK,1)
		p.poly([-19,-28,-10,-21,-2,-28],GOLD,1,OAK)
	else:
		p.arc_line([-16,-16,-17,-22,-14,-27,-5,-30],GOLD,1.2)
		p.arc_line([-16,-16,-8,-16,-5,-22,-5,-30],GOLD,1.2)
		p.line(Vector2(-16,-16),Vector2(-10,-23),SUN,0.9)


func _letters(p: Paper,rng: RandomNumberGenerator) -> void:
	var size_pt := _font_size()
	var w: float = (info.title.length()*size_pt+42)*0.5
	var h := (size_pt+18)*0.5
	p.wash(Rect2(-w+3,-125-h+2,w*2-6,h),Color("3e182256"),Color("48212c00"))
	p.wash(Rect2(-w+3,-125,w*2-6,h-2),Color("ffd18f00"),Color("ffd18f40"))
	p.draw_line(Vector2(-w+7,-125-h+2),Vector2(w-7,-125-h+2),Color("401828ac"),1.3,true)
	p.draw_line(Vector2(-w+7,-125+h-2),Vector2(w-7,-125+h-2),Color("ffe9acbd"),1.1,true)
	# 字面保留原字距。向右下投影，再压一层琥珀色刻边。
	if _shop_font:
		p.draw_set_transform(Vector2(0,floor_y-125),0,Vector2.ONE/3.)
		var base:=Vector2(-w*3,size_pt*1.08)
		p.draw_string(_shop_font,base+Vector2(3,6),info.title,HORIZONTAL_ALIGNMENT_CENTER,w*6,size_pt*3,Color("341a24d4"))
		p.draw_string(_shop_font,base+Vector2(1,3),info.title,HORIZONTAL_ALIGNMENT_CENTER,w*6,size_pt*3,HONEY)
		p.draw_string(_shop_font,base,info.title,HORIZONTAL_ALIGNMENT_CENTER,w*6,size_pt*3,CREAM)
		p.draw_set_transform(Vector2(0,floor_y))
	for s in [-1,1]:
		var v: float = -125+s*(h+1.7)
		for i in 28:
			var start := rng.randf_range(-w+5,w-11)
			p.draw_line(Vector2(start,v),Vector2(start+6,v+0.6),Color("ffe7b16c"),1.0,true)
		var bolt := Vector2((w-11)*s,-125)
		p.draw_arc(bolt,5,0,TAU,20,SUN,0.9,true)
		_rivet(p,bolt,3.6)
		p.draw_line(bolt-Vector2(1.4,1.4),bolt+Vector2(1.4,1.4),OAK,1.1,true)
		for dy in [-1,1]:
			var x: float = s*(w-11)
			var y: float = -125+dy*(h-5.5)
			p.draw_polyline([Vector2(x-6,y),Vector2(x,y-dy*2.3),Vector2(x+5,y)],SUN,1.2,true)
	p.wash(Rect2(-w+4,-125+h+5,w*2-8,6),Color("34232e76"),Color("34232e00"))


func _bracket(p: Paper) -> void:
	var x := _lamp_x
	p.oval(x,-98,3.8,3.8,OAK,1.6,DARK)
	_rivet(p,Vector2(x,-98),3.1)
	p.oval(x,-92,2.8,4.1,Color.TRANSPARENT,1.1,GOLD)
	p.poly([x-13,-74,x,-85,x-2,-74],Color("ffd8916c"),0)
	p.poly([x+13,-74,x,-85,x-2,-74],Color("3d1a297a"),0)
	p.wash(Rect2(x-9,-72,18,23),Color("a3402474"),Color("ffefa082"))
	p.line(Vector2(x-8,-72),Vector2(x-8,-48),GOLD,1.5)
	p.draw_line(Vector2(x-4,-70),Vector2(x-4,-51),Color("fffbd6b9"),1.9,true)
	p.draw_line(Vector2(x+7,-71),Vector2(x+7,-49),OAK,1.0,true)
	p.line(Vector2(x-10,-45),Vector2(x+10,-45),GOLD,1.3)
	p.oval(x,-39,2.4,2.8,GOLD,1.0,WOOD)


func _glass(p: Paper,r: Rect2) -> void:
	p.wash(Rect2(r.position+Vector2(1,1),Vector2(r.size.x-2,10)),Color("241f3675"),Color("241f3600"))
	for side in [-1,1]:
		var x: float = r.get_center().x+side*r.size.x*0.25
		var y := r.position.y
		p.draw_line(Vector2(x-4,y+16),Vector2(x+4,y+8),Color("eff9da91"),1.5,true)
		p.draw_line(Vector2(x-2,y+19),Vector2(x+2,y+15),Color("eff9da78"),0.9,true)
		p.oval(r.get_center().x+side*(r.size.x*0.5+3.5),y-3,1.35,1.35,GOLD,0.6,DARK)


func _trade(p: Paper,rng: RandomNumberGenerator) -> void:
	for side in [-1,1]:
		var width := half-13-(_lamp_x+18)
		var x: float = side*(half-13-width/2)
		var y := floor_y
		if key in ["05","11","18"]:
			var w := minf(width,213)
			_canvas(p,x,y-101,w)
			p.wash(Rect2(x-w/2+6,y-38,w-12,23),Color("61302681"),Color("8b392600"))
			for i in 35:
				var at := Vector2(x+rng.randf_range(-w/2+7,w/2-16),y-rng.randf_range(13,35))
				if key=="11" and x>0 and absf(at.x-x)<55: continue
				p.draw_line(at,at+Vector2(10,0.5),Color("7435385c"),1,true)
			for s in [-1,1]:
				for h in [-6,-43]: _rivet(p,Vector2(x+s*(w/2-11),y+h),3.5)
				if key=="11":
					var stack: float=x+s*w*.22
					for j in 15:
						var point:=Vector2.from_angle(j*2.4)*sqrt(j/16.)*Vector2(w*.14,7)
						p.oval(stack+point.x,y-71+point.y,1.45,.74,Color("be7836b2"))
					for j in 3:
						var base:=Vector2(stack,y-61+j*5)
						p.draw_arc(base,w*.17,-.23,.22,10,Color("84242870"),1,true)
			for i in 15:
				p.draw_circle(Vector2(x+rng.randf_range(-w/2+5,w/2-5),y-51+rng.randf_range(-2,3)),rng.randf_range(0.5,1.7),CREAM,true,-1,true)
		elif key=="09" and side<0:
			var center:=Vector2(x,y-102)
			p.draw_arc(center,25,0,TAU,60,HONEY,1.8,true)
			p.draw_arc(center,28,-2.99,-.68,32,CREAM,1.25,true)
			p.draw_arc(center,24,.1,1.88,24,Color("b47e536c"),1.3,true)
			p.draw_arc(center,17,-1.91,-.77,24,Color("f7c556be"),1.5,true)
			p.wash(Rect2(x-63,y-35,126,10),CREAM,Color("9c4e2ca5"))
			p.wash(Rect2(x-57,y-23,114,15),Color("5d292cc1"),Color("77232200"))
			for s in [-1,1]: _rivet(p,Vector2(x+s*52,y-16),2.7)
		elif key in ["06","10"] and side>0:
			var factor:=minf(1,width/218)
			p.draw_set_transform(Vector2(x,y-54*factor),0,Vector2.ONE*factor)
			p.wash(Rect2(-94,-82,188,29),Color("46122293"),Color("51212d00"))
			p.draw_line(Vector2(-100,-95),Vector2(100,-95),SUN,2,true)
			p.draw_line(Vector2(-99,-84),Vector2(99,-84),OAK,2,true)
			p.draw_line(Vector2(-37,-75),Vector2(36,-75),CREAM,1.2,true)
			_rivet(p,Vector2(0,-53),4)
			for s in [-1,1]:
				var hub:=Vector2(s*66,17)
				for i in 9:
					var tick:=Vector2.from_angle(TAU*i/9.)
					_rivet(p,hub+tick*36,1.9)
				p.draw_arc(hub,42,-2.97,-.58,36,SUN,1.6,true)
				_rivet(p,hub,6.2)
				_rivet(p,Vector2(s*89,-90),3.4)
			p.draw_set_transform(Vector2.ZERO)
		elif key in ["03","17"] and side<0:
			for i in 3:
				var u := x+(i-1)*(minf(162,width)-21)/3
				var v := y-114+i%2*9
				p.oval(u+6,v+43,3.7,3.7,RUST,1,OAK)
				p.oval(u+6,v+43,2,2,Color.TRANSPARENT,0.7,SUN)
		elif home:
			for i in 5:
				var v := y-14-i%2*17
				var u := x+rng.randf_range(-24,16)
				p.line(Vector2(u,v),Vector2(u+6,v-0.5),Color("6a483966"),0.9)


func _canvas(p: Paper,x: float,y: float,w: float) -> void:
	# 随原帆布分片缝线，檐边圆弧和遮篷布瓣共用跨度。
	var count:=2*floori(w/74)+1
	for i in count:
		var a:=x+w*(float(i)/count-.5)
		var b:=a+w/count
		var u:=x+(a-x)*.88
		var v:=x+(b-x)*.88
		p.draw_polygon([Vector2(u,y-45),Vector2(v,y-45),Vector2(b,y-2),Vector2(a,y-2)],
			[Color("48233256"),Color("68302536"),Color("59243b4a"),Color("fff9bd45")])
		p.draw_dashed_line(Vector2(u+2,y-44),Vector2(a+2,y-3),Color("fff4cbba"),1,3)
		p.arc_line([a+2,y+2,a+4,y+20,b-3,y+23,b-2,y+2],Color("75372369"),1.8)
		p.arc_line([a+5,y+4,a+8,y+16,b-7,y+16,b-5,y+4],Color("fffcdc9f"),1.15)


func _prepare() -> void:
	home = key.begins_with("H")
	style = int(key.trim_prefix("H"))
	roof = Color(ROOFS[style-1]) if home else Color(TILES[key])
	trim = [SEA,BLUE,OAK,RUST][style%4] if home else roof.darkened(0.14)
	half = size.x/2-31
	floor_y = size.y/2-34
	ridge = -size.y/2+(47 if home or key in ["05","11"] else 16)
	_upstairs = info.levels==2
	_lintel = floor_y-(152 if home else 168)
	eave = _lintel-(105 if home else 121) if _upstairs else _lintel
	_lamp_x = 67 if half<200 else 78
	_chimney = Vector2(half*(0.67 if style%2==0 else -0.67),ridge-20)
	_lamps.z_index = 0
	bulbs.append(Vector2(_lamp_x,floor_y-61))
	if key=="01":
		moving = Paper.new()
		moving.draw.connect(_millwheel)
		moving.position = Vector2(half+44,12)
		add_child(moving)
		_foam = Paper.new()
		_foam.position = moving.position+Vector2(2,138)
		_foam.draw.connect(_splash)
		add_child(_foam)
	elif key in ["05","11"] or home:
		for i in 6:
			var puff := Paper.new()
			puff.draw.connect(func(): puff.oval(0,0,24,17,Color("fff6d8")))
			add_child(puff)
			_vapor.append(puff)


func sync(foot: Vector2,minute: int,dark: float,t: float,flags: Dictionary) -> void:
	super.sync(foot,minute,dark,t,flags)
	if moving:
		var active: bool = flags.get("mill_on",false)
		_angle += clampf(t-_clock,0,0.1)*(0.38 if active else 0.058)
		_clock = t
		moving.rotation = _angle
		_foam.visible = active
		if active:
			_foam.scale = Vector2(1+sin(t*7)*0.15,1+sin(t*11)*0.18)
			_foam.modulate.a = 0.85+0.12*sin(t*5)
	for i in _vapor.size():
		var p := _vapor[i]
		p.visible = lit if home else minute>=260 and minute<=1270
		if not p.visible: continue
		var f := fposmod(t*0.23+i/6.0+position.x*0.07,1.0)
		p.position = _chimney+Vector2(48*f*f+sin(t*2-f*6)*7,-89*f)
		p.scale = Vector2.ONE*(0.33+f*1.14)
		p.modulate.a = sin(PI*f)*0.34


func _draw() -> void:
	panes.clear()
	var plaster := [Color("f4d099"),Color("f0dfb3"),Color("e8bb82"),Color("efd6af")][style%4] as Color
	for i in 12:
		var sh := Rect2(-half-5,ridge+26,2*half+29,floor_y-ridge+1)
		box(sh.grow(i*1.6),Color("3523320b"),21+i*2)
	slab(-half,eave,2*half,floor_y-eave,plaster,DARK,5)
	wash(Rect2(-half,eave,2*half,floor_y-eave),plaster.darkened(0.3),plaster.lightened(0.13))
	_stones()
	_facade()
	_tiles()
	if key!="02":
		var peak := minf(133 if key in ["03","05"] else 98,eave-ridge-9)
		_gable(0,eave+5,minf(137 if key in ["03","05"] else 110,peak*1.49),peak)
	if home or key in ["05","11"]: _flue()
	if key=="02": _tower()
	if key=="01":
		_axle()
	if home and _upstairs: _balcony()
	for side in [-1,1]: _shopfront(side)
	_door(floor_y)


func _stones() -> void:
	for i in 2:
		var x := -half
		var rng := RandomNumberGenerator.new()
		rng.seed = style*14+i
		while x<half:
			var w := minf(half-x,rng.randf_range(45,88))
			var c := STONE.lerp(Color("d9b485"),rng.randf())
			slab(x,floor_y-37+18*i,w,18,c,Color("745149"),1.8)
			draw_line(Vector2(x+2,floor_y-34+18*i),Vector2(x+w-3,floor_y-34+18*i),c.lightened(0.32),2)
			x += w
	timber(Vector2(-half-2,floor_y-39),Vector2(half+2,floor_y-39),9,OAK)


func _facade() -> void:
	if key in ["09","10","12","18"]:
		for i in range(0,int(2*half),23):
			var x := -half+i
			slab(x,eave,minf(23,half-x),floor_y-eave-41,HONEY.lerp(OAK,absf(sin(3.7*i))),WOOD,1.7)
	for s in [-1,1]:
		for post in [half-8,_lamp_x]:
			var x: float = post*s
			timber(Vector2(x,eave),Vector2(x,floor_y-40),15,OAK)
			timber(Vector2(x,eave+55),Vector2(x-s*39,eave),10,OAK)
	if _upstairs:
		timber(Vector2(-half,_lintel),Vector2(half,_lintel),17,OAK)
		if key!="02": _window(0,eave+53,68,60,false)
		for s in [-1,1]:
			if key=="01" and s==1: continue
			var x: float = s*(half-42 if key=="02" else half*0.67)
			_window(x,eave+53 if home else eave+58,55 if home or key=="02" else 78,58 if home else 63,key=="05")
	for level in [eave,_lintel] if _upstairs else [eave]:
		wash(Rect2(-half,level,2*half,46),Color("41223989"),Color("41223900"))


func _shopfront(side: int) -> void:
	# 门框、灯和台阶在正中。窗与摊位各占左右木柱之间的一格。
	var inner := _lamp_x+18
	var outer := half-13
	var width := outer-inner
	var x := side*_stall_x()
	var y := floor_y
	match key:
		"03","17":
			if side<0: _panel(x,y-86,minf(162,width))
			else: _window(x,y-92,minf(136,width-22),73,true)
			if key=="03": pot(side*(half-25),y+2,style)
		"05","11","18":
			_counter(x,y,minf(width,213))
		"04":
			if side<0: _scarf(x,y-110,width)
			else: _window(x,y-90,width-18,63,false)
		"07":
			if side<0: _laundry(x,y-118,width,4)
			else:
				_window(x,y-99,93,69,false)
				for i in 4:
					oval(x+46,y-37,30-i*6,29-i*6,Color.TRANSPARENT,4.2,HONEY)
				arc_line([x+15,y-36,x+20,y+8,x-48,y-31,x-57,y-2],HONEY,4)
		"09":
			if side>0:
				for i in 4:
					if i!=2 or not _in_use(): bag(x-29+i%2*58,y-32+floori(i/2.0)*34)
			else: _scales(x,y-5)
		"06","10":
			if side>0:
				var factor := minf(1,width/218)
				draw_set_transform(Vector2(x,y-54*factor),0,Vector2.ONE*factor)
				_coach(0,0)
				draw_set_transform(Vector2.ZERO)
			elif key=="06": _window(x,y-88,127,72,true)
			else:
				bag(x-28,y)
				bag(x+21,y+1)
		"12":
			if side<0:
				for i in 5: timber(Vector2(x-57+i*16,y),Vector2(x-12+i*16,y-112-i%3*14),13,HONEY)
			else: _window(x,y-91,96,68,false)
		"01":
			if side<0:
				_window(x,y-112,98,54,false)
				for i in 3: bag(x-54+i*56,y+4-(i%2)*16)
		_:
			_window(x,y-87,minf(85,width-21),70,width>77)
			if width>64: pot(side*(half-27),y+3,style)


func _window(x: float,y: float,w: float,h: float,flowers: bool) -> void:
	var r := Rect2(x-w/2,y-h/2,w,h)
	slab(r.position.x-7,r.position.y-6,w+14,h+14,HONEY,DARK,2.8)
	slab(r.position.x,r.position.y,w,h,BLUE)
	wash(r.grow(-2),Color("305264"),Color("8bc4af"))
	for i in 2:
		var at := r.position+Vector2(7+i*w/2,h-9)
		draw_line(at,at+Vector2(w*0.3,-h+19),Color("fffcd146"),5,true)
		timber(at-Vector2(15,0),at-Vector2(15,h-18),4,OAK)
	timber(Vector2(x,y-h/2),Vector2(x,y+h/2),5,OAK)
	timber(Vector2(x-w/2,y-4),Vector2(x+w/2,y-4),4,HONEY)
	timber(Vector2(x-w/2-14,y+h/2+6),Vector2(x+w/2+14,y+h/2+6),9,HONEY)
	# 只在外露的玻璃内着光，避开晒衣、花箱、雨棚和车厢。
	var clip := 25 if flowers else 0
	if home and _upstairs and y<_lintel: clip = 20
	panes.append(Rect2(r.position,r.size-Vector2(0,clip)))
	if flowers:
		slab(x-w/2-4,y+h/2-2,w+8,15,OAK)
		for j in 3: sprig(Vector2(x+(j-1)*w*0.34,y+h/2),style+j)


func _tiles() -> void:
	# 上明下暗的瓦唇、隔行错缝和屋脊下两侧收坡。
	var over := half+24
	var inset := minf(77,half*0.3) if style%3!=0 else 15.0
	var rows := maxi(3,roundi((eave-ridge)/24.0))
	var h := (eave-ridge)/rows
	var rng := RandomNumberGenerator.new()
	rng.seed = 900+style
	for i in rows:
		var y := ridge+i*h
		var lower := over-inset*(1.0-float(i+1)/rows)
		var top := lower-inset/rows
		var x := -lower
		var step := 43.0
		while x<lower-0.2:
			var next := minf(lower,x+(step*0.5 if i%2 and x==-lower else step))
			var a := Vector2(x*top/lower,y)
			var b := Vector2(next*top/lower,y)
			var c := Vector2(next,y+h)
			var d := Vector2(x,y+h)
			var shade := roof.lightened(rng.randf_range(0,0.14)).darkened(rng.randf_range(0,0.13))
			draw_polygon([a,b,c,d],[shade.darkened(0.25),shade.darkened(0.32),shade,shade.lightened(0.2)])
			draw_line(a,d,Color("44233a9c"),1.7,true)
			draw_line(c,d,Color("452236a6"),2,true)
			draw_line(d+Vector2(1,-3),c+Vector2(-2,-3),Color("ffeba64c"),2,true)
			x = next
	timber(Vector2(-over,eave),Vector2(over,eave),15,OAK)
	timber(Vector2(-over+inset-10,ridge),Vector2(over-inset+10,ridge),15,roof.lightened(0.1))
	for s in [-1,1]:
		var x: float = s*over
		timber(Vector2(x,eave+6),Vector2(s*(over-inset),ridge-5),13,roof.lightened(0.1))
		tack(x,eave+1)
		if eave-ridge>145 and half>235:
			_gable(s*half*0.67,eave-17,51,61)


func _gable(x: float,y: float,w: float,h: float) -> void:
	poly([x-w,y,x,y-h,x+w,y],Color("ffdf9d"),4)
	timber(Vector2(x-w-11,y+6),Vector2(x,y-h-5),14,OAK)
	timber(Vector2(x+w+11,y+6),Vector2(x,y-h-5),14,OAK)
	timber(Vector2(x-w,y),Vector2(x+w,y),9,HONEY)
	if x==0 and key=="05":
		loaf(0,y-47,-0.11)
		for s in [-1,1]:
			arc_line([s*19,y-21,s*38,y-26,s*45,y-42,s*48,y-57],OAK,2.5)
			for i in 4:
				oval(s*(33+i*5),y-36-i*7,4,6,GOLD,1.6,OAK)
				oval(s*(44+i*4),y-28-i*7,6,4,GOLD,1.6,OAK)
		return
	if x==0 and key=="03":
		oval(0,y-51,34,34,BLUE,4,WOOD)
		shape(Art.star(Vector2(0,y-51),30,8,0.42),GOLD,1.5,OAK)
		poly([-14,y-34,0,y-56,15,y-68,0,y-46],CREAM,1.5)
		tack(0,y-51)
		return
	oval(x,y-h*0.35,h*0.19,h*0.19,BLUE,3.7,WOOD)
	for u in [Vector2.UP,Vector2.RIGHT]:
		timber(Vector2(x,y-h*0.35)-u*h*0.19,Vector2(x,y-h*0.35)+u*h*0.19,3,GOLD)


func _flue() -> void:
	var x := _chimney.x
	var y := _chimney.y
	var brick := minf(16,(eave-y-13)/5)
	slab(x-23,y,46,5*brick,OAK)
	for i in 5:
		for j in 2:
			slab(x-22+j*22,y+i*brick,21,brick-1,HONEY if (i+j)%3==0 else RUST,Color("fbc07c"),1)
	slab(x-30,y-4,60,15,HONEY)
	oval(x,y-3,30,9,HONEY,2)
	oval(x,y-3,23,5,DARK)


func _panel(x: float,y: float,w: float) -> void:
	slab(x-w/2,y-44,w,87,HONEY)
	slab(x-w/2+6,y-38,w-12,75,OAK)
	for i in 3:
		var u := x+(i-1)*(w-21)/3
		var v := y-28+i%2*9
		slab(u-15,v,31,50,CREAM if i!=1 else SUN)
		for j in 4: draw_line(Vector2(u-11,v+13+j*8),Vector2(u+10-j%2*7,v+13+j*8),OAK,2)
		tack(u,v+3)


func _font_size() -> int:
	return 18 if home else 20 if half<200 else 23


func _plaque(y: float) -> void:
	# 以推镜末端的分辨率排字，镜头放大时仍能分清汉字的笔画。
	if _shop_font==null:
		_shop_font = SystemFont.new()
		_shop_font.font_names = ["Microsoft YaHei","PingFang SC","Noto Sans CJK SC"]
		_shop_font.font_weight = 700
	var pt := _font_size()
	var w: float = info.title.length()*pt+42.0
	var h := pt+18.0
	var plaque := Rect2(-w/2,y-h/2,w,h)
	box(plaque.grow(4),HONEY,10,3,DARK)
	box(plaque,trim,7,1,SUN)
	for side in [-1,1]: tack(side*(w/2-11),y)
	draw_set_transform(Vector2(0,y),0,Vector2.ONE/3.0)
	draw_string(_shop_font,Vector2(-w*1.5,pt*1.08),info.title,HORIZONTAL_ALIGNMENT_CENTER,w*3,pt*3,CREAM)
	draw_set_transform(Vector2.ZERO)


func _door(y: float) -> void:
	stair(0,y-3,104)
	box(Rect2(-52,y-111,104,110),OAK,19,4,DARK)
	if not (_in_use() and (home or key=="04")): _leaf(self,y)
	_lantern(_lamp_x,y-61)
	_plaque(y-125)
	if key in ["03","05","06","07","12"]: pot(-79,y+3,style)


func _moving_leaf(p: Paper) -> void:
	_leaf(p,0)
	_ironwork(p)


func _leaf(p: Paper,y: float) -> void:
	p.box(Rect2(-43,y-105,86,102),trim,17,2,DARK)
	for x in range(-34,44,14): p.draw_line(Vector2(x,y-91),Vector2(x,y-6),Color("371c274d"),2,true)
	for x in [-18,18]:
		p.slab(x-14,y-85,28,31,BLUE,SUN,2)
		p.draw_line(Vector2(x-14,y-54),Vector2(x+13,y-83),JADE,2,true)
	p.timber(Vector2(-38,y-44),Vector2(38,y-44),6,OAK)
	p.oval(29,y-32,6,6,GOLD,2)
	p.oval(27,y-34,2.5,2.5,CREAM)


func _lantern(x: float,y: float) -> void:
	line(Vector2(x,y-37),Vector2(x,y-9),DARK,3)
	poly([x-15,y-12,x,y-25,x+15,y-12],trim)
	slab(x-10,y-12,20,27,GOLD)
	slab(x-12,y+14,24,5,OAK)
	oval(x,y,5,10,SUN)


func _burn() -> void:
	for r in panes:
		var panel := r.grow(-3)
		_lamps.wash(Rect2(panel.position,panel.size-Vector2(0,10)),Color("ff995894"),Color("fff1aaa8"))
		_lamps.wash(Rect2(Vector2(panel.position.x,panel.end.y-10),Vector2(panel.size.x,10)),Color("fff1aaa8"),Color("ffcd6600"))
		var at := r.get_center()
		_lamps.halo(at,Vector2(r.size.x*1.2,r.size.y*1.43),Color("ffa23c75"))
		var bar := r.position.y+29
		_lamps.draw_line(Vector2(r.position.x,bar),Vector2(r.end.x,bar),WOOD,4)
		_lamps.draw_line(Vector2(at.x,r.end.y),Vector2(at.x,r.position.y),WOOD,4)
	super._burn()


func _axle() -> void:
	# 支架向右挑到渠上。固定榫头和斜撑都落在旋转轮毂的后面。
	var foot := Vector2(half-50,floor_y-40)
	var joint := Vector2(half-127,12)
	timber(foot,joint,23,OAK)
	timber(foot,moving.position,25,OAK)
	timber(Vector2(half-12,eave),joint,21,OAK)
	timber(joint,moving.position,32,OAK)
	oval(joint.x,joint.y,26,26,DARK,3)
	oval(joint.x,joint.y,19,19,HONEY,2)
	oval(joint.x,joint.y,9,9,BLUE,2)
	tack(joint.x,joint.y)
	tack(foot.x,foot.y-11)
	timber(Vector2(half-186,floor_y-12),Vector2(half-94,floor_y-12),14,HONEY)
	for x in [half-174,half-108]:
		timber(Vector2(x,floor_y-10),Vector2(x,floor_y+2),8,OAK)
	bag(half-142,floor_y-18)


func _millwheel() -> void:
	var p: Paper = moving
	p.wheel(0,0,126,14)
	p.draw_arc(Vector2.ZERO,100,0,TAU,96,WOOD,11,true)
	p.draw_arc(Vector2.ZERO,100,0,TAU,96,GOLD,6,true)
	for i in 14:
		p.draw_set_transform(Vector2.ZERO,i*TAU/14)
		p.slab(-21,-151,42,26,OAK,DARK,4)
		p.slab(-20,-151,40,10,HONEY,WOOD,1)
		p.tack(0,-125)
	p.draw_set_transform(Vector2.ZERO)


func _splash() -> void:
	var p: Paper = _foam
	for i in 17:
		var at := Vector2.from_angle(i*2.51)*Vector2(68,18)
		p.oval(at.x,at.y,7+i%4*3,6,Color("eaffed9f"))


func _tower() -> void:
	var beam := -size.y/2+146
	slab(-115,beam+24,230,116,BLUE,DARK,4)
	for x in [-108,0,108]:
		timber(Vector2(x,beam+19),Vector2(x,beam+142),21,OAK)
	for s in [-1,1]:
		var x: float = s*55
		var y := beam+77
		line(Vector2(x,y-62),Vector2(x,y-33),GOLD,5)
		oval(x,y+39,10,14,OAK,3)
		draw_set_transform(Vector2(x,y),0,Vector2.ONE*1.74)
		curve([-23,18,-7,8,-23,-19,0,-20,23,-19,7,8,23,18,15,25,-14,25,-23,18],GOLD if s==1 else HONEY,2)
		arc_line([-10,7,-9,2,-12,-8,-5,-12],CREAM,3)
		arc_line([-20,16,-7,13,8,13,20,16],OAK,3)
		draw_set_transform(Vector2.ZERO)
	_gable(0,beam+27,144,98)
	timber(Vector2(-132,beam+139),Vector2(132,beam+139),15,HONEY)
	timber(Vector2(0,beam-123),Vector2(0,beam-78),7,HONEY)
	shape(Art.star(Vector2(0,beam-123),19,6,0.45),GOLD,2)


func _balcony() -> void:
	var y := _lintel
	timber(Vector2(-half-12,y),Vector2(half+12,y),15,OAK)
	for i in range(-int(half),int(half),34):
		timber(Vector2(i,y-36),Vector2(i,y-7),7,HONEY)
	timber(Vector2(-half-9,y-37),Vector2(half+9,y-37),9,HONEY)
	if key in ["H05","H09","H02"]: _laundry(0,y-43,minf(half,188),4)


func _scarf(x: float,y: float,w: float) -> void:
	timber(Vector2(x-w*0.46,y-11),Vector2(x+w*0.46,y-11),10,HONEY)
	oval(x,y-11,7,7,GOLD,2)
	if not _in_use(): Visit.scarf(self,Vector2(x,y),0)


func _laundry(x: float,y: float,w: float,count: int) -> void:
	var d := w/count
	arc_line([x-w*0.5,y,x-w*0.28,y+12,x+w*0.3,y+9,x+w*0.5,y],DARK,3)
	for i in count:
		var u := x-w*0.5+d*(i+0.5)
		var v := y+4+3*(i%2)
		var c: Color = [CREAM,JADE,RUST,SUN][i]
		var h := 31.0 if home else 45.0
		var r := minf(18,d*0.38)
		poly([u-r,v,u+r,v,u+r+2,v+h,u-r+1,v+h-1],c)
		draw_line(Vector2(u-r+2,v+h-7),Vector2(u+r,v+h-7),OAK,2)
		tack(u-r+4,v)
		tack(u+r-4,v)


func _counter(x: float,y: float,w: float) -> void:
	var r := w/2
	slab(x-r+6,y-133,w-12,115,BLUE)
	wash(Rect2(x-r+10,y-124,w-20,70),BLUE,SEA)
	slab(x-r+3,y-49,w-6,47,HONEY)
	for j in 2: timber(Vector2(x-r,y-6-j*37),Vector2(x+r,y-6-j*37),10,OAK)
	if key=="05":
		for j in 5: loaf(x-72+j*36,y-71,-0.81 if x<0 else -0.18)
		timber(Vector2(x-r,y-53),Vector2(x+r,y-53),10,HONEY)
	elif key=="11":
		for i in 2:
			var cx := x+(i-0.5)*w*0.44
			for j in 4:
				oval(cx,y-56-j*5,w*0.17,9,CREAM,1.8,OAK)
			oval(cx,y-73,6,3,GOLD)
		if x>0: _griddle(x,y)
	elif x>0:
		# 右边的样果架上恰好各放一只，选过之后空位留给玩家看。
		slab(x-r+10,y-62,w-20,15,OAK)
		timber(Vector2(x-r+7,y-60),Vector2(x+r-7,y-60),6,HONEY)
		if not _in_use():
			Visit.apple(self,Vector2(x-w*.18,y-72),false)
			Visit.apple(self,Vector2(x+w*.18,y-72),true)
	else:
		# 左侧是已摘下叶梗的库存。嫩叶只保留在右侧待挑的那只。
		for i in 5:
			var u:=x+(i-2)*w*.18
			var v:=y-59-i%2*13
			oval(u+1,v+2,11,10,RUST.darkened(.24),1.6,WOOD)
			oval(u-1,v,9,9,RUST)
			oval(u-4,v-3,3,2,Color("fff2a6c0"))
			line(Vector2(u,v-6),Vector2(u+1,v-10),WOOD,2)
	awning(x,y-101,w,roof)


func _griddle(x: float,y: float) -> void:
	# 柜台上一直摆着这口锅。玩家操作时在原锅上生火、摊饼和翻面。
	draw_set_transform(Vector2(x,y))
	halo(Vector2(0,1),Vector2(61,11),Color("251e31bb"))
	box(Rect2(-42,-31,84,32),OAK,8,2)
	box(Rect2(-21,-20,42,16),DARK,5,1)
	wash(Rect2(-40,-23,80,14),Color("3b21269d"),Color("3e282c00"))
	for side in [-32,32]: tack(side,-9)
	timber(Vector2(18,-28),Vector2(66,-19),8,HONEY)
	oval(0,-28,48,15,BLUE,2)
	oval(0,-31,45,13,DARK,1.6,STONE)
	arc_line([-45,-31,-35,-47,22,-48,35,-39],Color("e9efdeca"),1.4)
	arc_line([-46,-28,-36,-14,29,-11,42,-24],Color("f6bc85a0"),1.4)
	arc_line([-42,-31,-26,-44,18,-44,40,-32],Color("d186694d"),1)
	oval(58,-20,2.3,2.3,OAK,.8,DARK)
	draw_set_transform(Vector2.ZERO)


func _coach(x: float,y: float) -> void:
	box(Rect2(x-97,y-101,194,121),Color("994030"),18,4,DARK)
	slab(x-102,y-97,204,15,HONEY)
	for s in [-1,1]:
		wheel(x+s*66,y+17,37,9)
	slab(x-38,y-77,76,50,CREAM)
	poly([x-37,y-76,x,y-52,x+37,y-76],SUN)
	oval(x,y-53,8,8,RUST,2)
	if key=="10": _rivet(self,Vector2(x+67,y-67),5.8)


func _scales(x: float,y: float) -> void:
	slab(x-59,y-24,118,24,OAK)
	slab(x-65,y-31,130,13,GOLD)
	timber(Vector2(x,y-31),Vector2(x,y-89),9)
	oval(x,y-97,27,27,CREAM,4)
	if not _in_use(): Visit.needle(self,Vector2(x,y-97),0)
