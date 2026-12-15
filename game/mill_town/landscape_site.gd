extends "res://mill_town/landscape_base.gd"

## 临街小摊、船和没有屋顶的地点。小物件的原点仍是图纸占地中心。
const Trail = preload("res://old_boat/trail_props.gd")
const Skiff = preload("res://old_boat/skiff.gd")
const Meals = preload("res://mill_town/moments_meals.gd")
const Touch = preload("res://mill_town/landscape_touch.gd")
var picnic: Meals
var fishing: Node2D
const APPLES := [Vector2(-84,-130),Vector2(-38,-101),Vector2(28,-87),Vector2(9,-153),Vector2(56,-142),Vector2(84,-104)]
var _boat: Array[Skiff] = []
var _swing: Array[Node2D] = []
var _reflection: Node2D
var _drop: Node2D
var _basket: Node2D
var _weave: Node2D
var _gate_y := 0.0
var _leaf_meshes: Array[ArrayMesh] = []
var _trunks: Array[Vector2] = []
var _touch: Touch
var _goods: Array[Node2D] = []
var _twigs: Node2D
var _prop: Node2D
var _knob: Node2D
var _slip: Node2D
var _taken := false
var _spread := 0.0
static var _placard: SystemFont


func local_focus() -> Vector2:
	var offsets := {"13":-31,"20":-13,"14":-12,"15":-8,"16":-8,"22":-92,"F2":-40,"F3":-16,
		"F4":-15,"F5":-31,"F6":-7,"Y1":-58,"Y2":-54,"Y3":-25,"Y4":-20,"Y5":-58}
	if key=="23": return position+Vector2(27,-32)
	if key=="F1": return position+Vector2(15,-48)
	return position+Vector2(0,offsets.get(key,0))


func interact_local(action: Node,amount: float,t: float) -> void:
	if not _touch:
		if amount<=0: return
		_touch = Touch.new()
		_touch.key = key
		add_child(_touch)
	_touch.advance(action,amount,t)


func solid_feet(plan: RefCounted) -> void:
	for at in _trunks:
		plan.call("block",Rect2(position+at-Vector2(48,40),Vector2(96,79)))
	var extents := {"Y1":144,"Y5":144,"Y4":92,"Y2":130,"Y3":74,"F2":83,
		"F5":65,"F6":45,"20":158,"22":159,"13":108,"14":142,"15":121,"16":121}
	if extents.has(key):
		var up: float = extents[key]
		plan.call("block",Rect2(position-Vector2(size.x/2+16,up+15),Vector2(size.x+32,up+15)))
	if key=="21":
		plan.call("block",Rect2(position+Vector2(-37,-77),Vector2(142,118)))
	if key=="19":
		plan.call("block",Rect2(position+Vector2(-120,-57),Vector2(119,110)))


func _prepare() -> void:
	match key:
		"08":
			moving = Node2D.new()
			add_child(moving)
			moving.scale = Vector2.ONE*0.64
			for layer in ["base","ramp","cover","front"]:
				var ship := Skiff.new(layer)
				moving.add_child(ship)
				_boat.append(ship)
			_reflection = Paper.new()
			_reflection.draw.connect(_wake)
			add_child(_reflection)
		"13","Y1","Y5":
			for i in (3 if key=="13" else 1):
				var chime := Paper.new()
				chime.position = Vector2(75*(i-1) if key=="13" else 0,-81)
				chime.draw.connect(_clapper.bind(chime,i))
				add_child(chime)
				_swing.append(chime)
		"14","15","16":
			bulbs.append(Vector2(size.x/2-28,8))
			_stock()
		"19":
			_green("fir",Vector2(-178,116),1.4)
			_green("fir",Vector2(203,133),1.23)
			picnic=Meals.new()
			add_child(picnic)
			picnic.lay_outside()
		"20":
			_green("rock",Vector2(-70,-33),1.23)
			_green("rock",Vector2(4,-47),1.48)
			_green("rock",Vector2(81,-28),0.96)
			moving = Paper.new()
			moving.draw.connect(_spring)
			add_child(moving)
		"21":
			fishing = preload("res://mill_town/fishing_rod.gd").new()
			fishing.position = Vector2(41,6)
			fishing.scale = Vector2.ONE*1.15
			add_child(fishing)
		"22":
			moving = Paper.new()
			moving.draw.connect(_lever)
			moving.position = Vector2(0,-53)
			add_child(moving)
			_knob = Paper.new()
			_knob.draw.connect(_handle)
			_knob.position.y = 4
			moving.add_child(_knob)
		"23":
			_green("tree",Vector2(0,96),1.19)
			var vines := Paper.new()
			_twigs = vines
			add_child(vines)
			vines.draw.connect(_willow.bind(vines))
			_wind(vines,207)
		"F1": _orchard()
		"F3":
			for x in [-18,15]:
				var stem := Paper.new()
				stem.position = Vector2(x,7)
				stem.draw.connect(_mint_stem.bind(stem))
				add_child(stem)
				_twigs = stem
		"F4":
			moving = Paper.new()
			add_child(moving)
			moving.draw.connect(_bottle)
			_slip = Paper.new()
			_slip.position = Vector2(-0.5,3)
			_slip.draw.connect(func():
				_slip.slab(-6.5,-11,13,22,CREAM,OAK,0.8)
				_slip.slab(4.9,-10,1.4,20,SUN,WOOD,0)
			)
			moving.add_child(_slip)
			_knob = Paper.new()
			_knob.draw.connect(func():
				_knob.slab(-7,-26,14,7,HONEY,WOOD,1.2)
				_knob.oval(0,-26,7,2,Color("f2c48a"),0.8,OAK)
				for i in 4: _knob.oval(-4+i*3,-22-i%2,0.8,0.5,OAK)
			)
			moving.add_child(_knob)
		"F5": _green("sign",Vector2(0,38),0.82)
		"Y3": _green("basket",Vector2(0,19),1.0)
		"Y4":
			_green("fir",Vector2(-38,-12),1.22)
			var seat := Paper.new()
			add_child(seat)
			seat.draw.connect(_bench.bind(seat))


func _wind(what: Node2D,h: float) -> void:
	var wind := ShaderMaterial.new()
	wind.shader = preload("res://old_boat/wind.gdshader")
	wind.set_shader_parameter("height",h)
	wind.set_shader_parameter("phase",what.position.x/73.0)
	what.material = wind


func _green(what: String,at: Vector2,factor: float) -> void:
	if what=="fir": _trunks.append(at)
	var prop := Trail.new(what)
	if key in ["23","F5","Y3"]: _prop = prop
	prop.position = at
	prop.scale = Vector2.ONE*factor
	add_child(prop)
	if what=="tree" or what=="fir": _wind(prop,273)


func sync(foot: Vector2,minute: int,dark: float,t: float,flags: Dictionary) -> void:
	super.sync(foot,minute,dark,t,flags)
	match key:
		"19": picnic.filling(flags.get("roll",false))
		"08":
			var lamp: bool = flags.get("lamp",false) or dark>0.35
			for part in _boat: part.lit = lamp
			moving.position.y = 1.8*sin(t*1.82)
			moving.rotation = 0.007*sin(t*1.84+1.2)
			_reflection.position = Vector2(-100,97+4*sin(t*4))
			_reflection.scale.x = 1+0.1*sin(t*3)
			_reflection.visible = lamp
		"13","Y1","Y5":
			for i in _swing.size(): _swing[i].rotation = 0.08*sin(t*2.4+0.8*i)+0.035*sin(t*4.7+i)
		"20":
			moving.scale = Vector2.ONE*(0.55+fposmod(t*0.84,1))
			moving.modulate.a = 1-fposmod(t*0.84,1)
		"22":
			_gate_y = lerpf(_gate_y,-45.0 if flags.get("gate",false) else 0.0,0.12)
			moving.position.y = -53+_gate_y
			_knob.rotation = _gate_y*0.042
		"F1":
			_taken = flags.get("apple",false)
			_drop.visible = not _taken
		"F4":
			moving.position.y = sin(t*2)*4
			moving.rotation = 0.57+sin(t*1.4)*0.12


func _draw() -> void:
	match key:
		"08":
			oval(1,85,187,33,Color("14324547"))
			for i in 13:
				var x := -171+i*28
				var y := 106+i%3*9
				draw_line(Vector2(x,y),Vector2(x+17,y),Color("fff6c669"),2.5)
		"13","Y1","Y5": _stand()
		"14","15","16": _stall()
		"19":
			oval(21,68,207,99,Color("40734649"))
			sprig(Vector2(-115,84),2)
			sprig(Vector2(125,70),1)
		"20":
			halo(Vector2(8,18),Vector2(188,103),Color("223e32a5"))
			oval(4,9,143,83,Color("51654d"))
			oval(1,6,141,79,JADE)
			oval(0,0,114,61,SEA)
			oval(-4,4,89,42,Color("417793"))
			halo(Vector2(-14,4),Vector2(125,65),Color("193054dc"))
			for i in 43:
				var at := Vector2.from_angle(i*2.4)*Vector2(113,52)*sqrt((i+1)/43.0)
				oval(at.x,at.y,4+i%7,3+i%4,Color("30587088"))
				oval(at.x-1,at.y-1,3+i%7,2+i%4,Color("abe1bb52"))
				if i%3==0:
					line(at+Vector2(-11,0),at+Vector2(9,0),Color("defffc99"),1.5)
			for i in 30:
				var a := TAU*i/30
				var at := Vector2.from_angle(a)*Vector2(132,75)
				var r := 12+i%4*3
				oval(at.x,at.y,r,11,STONE,1.6,WOOD)
				oval(at.x-1,at.y-4,r*0.93,7,Color("e4cb9c"))
				line(at+Vector2(-r*0.59,-7),at+Vector2(1,-9),CREAM,1.7)
				oval(at.x+r*0.4,at.y-3,2.7,1.4,Color("c1a679"))
				if i%5==1: sprig(at,2)
		"21":
			box(Rect2(-99,-93,242,190),SHADE,43)
			for i in 3:
				var y := -91+i*56
				box(Rect2(-96,y,233,67),STONE,28,2,WOOD)
				box(Rect2(-94,y,227,56),Color("cdb39d"),24)
				line(Vector2(-71,y+5),Vector2(79,y+5),Color("f7ddad"),4)
			sprig(Vector2(-74,44),0)
		"22": _gate()
		"F2": _letterbox()
		"F3":
			oval(3,18,52,19,SHADE)
			for i in 8:
				var at := Vector2.from_angle(TAU*i/8)*Vector2(33,23)
				sprig(at,-1)
		"F4": oval(4,16,21,7,SHADE)
		"F6":
			halo(Vector2(6,24),Vector2(69,22),Color("312432aa"))
			poly([-35,-17,35,-17,41,22,49,31,-41,27],OAK)
			for i in 7:
				var x := -31+i*10
				arc_line([x,-13,x-3,7,x+5,13,x-2+i,23],HONEY,3.6)
				arc_line([x+3,5,x+1,12,x+7,17,x+2+i,24],Color("793634"),1.2)
			oval(0,-18,38,21,HONEY,2)
			for i in 4: oval(-2,-19,32-i*8,17-i*4,SUN,1.6,Color("b96f43"))
			draw_polyline([Vector2(-35,-11),Vector2(-23,-13),Vector2(-27,-16),Vector2(-16,-15)],OAK,1.3,true)
			arc_line([12,-35,20,-32,30,-24,34,-28],Color("b6733b"),1.1)
			sprig(Vector2(35,34),0)
		"Y2":
			for s in [-1,1]: timber(Vector2(s*63,15),Vector2(s*63,-114),15,OAK)
			slab(-88,-111,176,95,HONEY)
			timber(Vector2(-96,-116),Vector2(96,-116),14,OAK)
			for i in 3:
				var x := -77+i*53
				slab(x,-99+i*4,45,65,CREAM if i%2==0 else SUN)
				tack(x+22,-95+i*4)
				for j in 5: draw_line(Vector2(x+7,-83+i*4+j*8),Vector2(x+33-j%2*6,-83+i*4+j*8),OAK,2)


func _wake() -> void:
	var p: Paper = _reflection
	for i in 8:
		p.oval(8*sin(i*2),i*5,23-i*2,1.8,Color("ffe48e99"))


func _stand() -> void:
	var w := 127 if key=="13" else 55
	halo(Vector2(7,23),Vector2(w*1.47,24),Color("422d378c"))
	for s in [-1,1]:
		timber(Vector2(w*s,22),Vector2(w*s,-99),16,OAK)
		slab(w*s-14,6,28,23,STONE)
		slab(w*s-15,2,30,7,Color("c2a782"),WOOD,1.5)
		halo(Vector2(w*s+3,27),Vector2(31,9),Color("38233895"))
		timber(Vector2(s*w,-66),Vector2(s*(w-21),-92),7,OAK)
	timber(Vector2(-w-16,-92),Vector2(w+16,-92),18,HONEY)
	arc_line([-w+5,-93,-w/2,-90,-w/3,-97,w-4,-91],Color("75392078"),1.2)
	arc_line([-w+5,-92,-w/2,-89,-w/3,-96,w-4,-90],Color("ffda7f88"),1.1)
	oval(-w*0.41,-93,6,2,HONEY,1,OAK)
	oval(-w*0.41,-93,3,0.8,OAK)
	for chime in _swing:
		var cx := chime.position.x
		slab(cx-6,-102,12,21,BLUE,DARK,1.4)
		slab(cx-5,-101,2,18,Color("9bb2b0"),WOOD,0.0)
		tack(cx,-92)
	for s in [-1,1]: tack(w*s,-92)
	if key!="13": _plaque(-119,SEA if key=="Y1" else BLUE,17)


func _plaque(y: float,c: Color,pt: int) -> void:
	if not _placard:
		_placard = SystemFont.new()
		_placard.font_names = ["Microsoft YaHei","PingFang SC","Noto Sans CJK SC"]
		_placard.font_weight = 700
	var w: float = info.title.length()*pt+42
	var r := Rect2(-w/2,y-(pt+18)*0.5,w,pt+18)
	box(r.grow(4),HONEY,10,3,DARK)
	box(r,c,7,1,SUN)
	wash(r.grow(-4),Color("190b2500"),Color("190b2533"))
	line(r.position+Vector2(6,-1),r.position+Vector2(w-6,-1),SUN,1)
	for s in [-1,1]: tack(s*(w/2-11),y)
	draw_set_transform(Vector2(0,y),0,Vector2.ONE/3)
	draw_string(_placard,Vector2(-w*1.5,pt*1.08),info.title,HORIZONTAL_ALIGNMENT_CENTER,w*3,pt*3,CREAM)
	draw_set_transform(Vector2.ZERO)


func _clapper(p: Paper,i: int) -> void:
	var y := 40 if i!=1 else 56
	var tint: Color = [RUST,GOLD,Color("599cca")][i] if key=="13" else GOLD
	p.line(Vector2.ZERO,Vector2(0,y),WOOD,3)
	p.oval(0,3,4,3,GOLD,1.4,WOOD)
	p.oval(0,y-20,4,5,HONEY,1.7,WOOD)
	p.bell(0,y,tint)
	p.curve([4,y-18,18,y-16,9,y+4,20,y+15,11,y+12,9,y+12,3,y+11,
		11,y+4,11,y-10,4,y-18],tint.darkened(0.25),0)
	p.halo(Vector2(-6,y-3),Vector2(13,16),Color("ffedab74"))
	p.arc_line([-14,y+9,-4,y+6,4,y+6,14,y+9],Color("ffea9ab8"),1.6)
	for x in [-8,0,8]:
		p.oval(x,y+11,1.4,1.4,SUN,0.6,OAK)
	p.oval(0,y+19,16,2.4,tint.darkened(0.31))
	p.oval(0,y+22,3.1,3.8,SUN,1.3,WOOD)
	if key=="13":
		p.poly([-6,y+26,6,y+26,10,y+60,-6,y+64],CREAM)
		p.poly([5,y+28,9,y+59,-5,y+63,-3,y+57,6,y+56],Color("e9c786"),0)
		p.line(Vector2(-3,y+30),Vector2(3,y+30),tint,1.6)
		p.shape(Art.star(Vector2(0,y+42),5,5,0.48),tint,0.8,OAK)
		p.line(Vector2(-2,y+54),Vector2(5,y+53),HONEY,1.1)


func _stall() -> void:
	var w := size.x/2-9
	var y := size.y/2-15
	var c := SEA if key=="14" else RUST if key=="15" else Color("5c699f")
	box(Rect2(-w+10,-y+9,2*w,2*y+12),SHADE,22)
	slab(-w+8,-y,w*2-16,y+40,Color("79513c"))
	wash(Rect2(-w+9,-y+46,w*2-18,48),Color("311729dd"),Color("58273200"))
	for s in [-1,1]:
		timber(Vector2(s*(w-12),-y-14),Vector2(s*(w-12),y),15,OAK)
		timber(Vector2(s*(w-12),-y+50),Vector2(s*(w-12),-y+77),18,BLUE)
		tack(s*(w-12),-y+72)
	slab(-w+4,y-63,2*w-8,63,HONEY)
	for i in 3:
		var h := y-i*24
		timber(Vector2(-w,h),Vector2(w,h),15,HONEY)
		for s in [-1,1]: tack(s*(w-12),h)
		var knot := -45+i*67
		arc_line([knot-50,h+1,knot-5,h+1,knot-15,h-8,knot+41,h+1],Color("71302b66"),1)
		oval(knot,h,7,2.6,OAK,0.9,HONEY)
		oval(knot-1,h-1,4,1.4,HONEY)
	slab(-w,y-73,2*w,32,SUN)
	wash(Rect2(-w+1,y-72,w*2-2,30),Color("883e338b"),Color("f6dda300"))
	if key=="14":
		_springcakes()
		slab(-w+13,y-98,2*w-42,53,OAK)
		for i in 8:
			var x := -w+29+i*26
			var h := y-88-(i%2)*13
			if i%3:
				_bright_apple(self,x,h)
			else:
				fruit(x,h,GRASS)
				halo(Vector2(x-3,h-4),Vector2(11,9),Color("e5ec69a4"))
		timber(Vector2(-w+12,y-66),Vector2(w-29,y-66),12,HONEY)
		wash(Rect2(-w+15,y-59,2*w-48,14),Color("51202bb3"),Color("77311f00"))
	elif key=="15":
		halo(Vector2(-18,y-63),Vector2(82,34),Color("3c1727bf"))
		oval(-23,y-75,65,32,DARK)
		oval(-23,y-81,63,21,STONE,2.6)
		oval(-23,y-80,59,17,Color("5a3833"),1.5,Color("d6aa76"))
		for i in 64:
			var p := Vector2(-23,y-80)+Vector2.from_angle(i*2.39)*Vector2(54,14)*sqrt(i/64.0)
			oval(p.x,p.y,1.6,1.2,Color("85534a") if i%4 else Color("331f26"))
		arc_line([-82,y-67,-60,y-55,10,y-55,34,y-67],Color("d68850"),1.5)
		for s in [-1,1]:
			var x: int = -23+61*s
			oval(x,y-74,5,4,OAK,1,WOOD)
			tack(x,y-74)
		bag(70,y-54)
	else:
		for i in 5:
			var x := -78+i*39
			if i!=2: bell(x,y-95+i%2*14,[SEA,RUST,GOLD][i%3])
			line(Vector2(x-19,y-61),Vector2(x+13,y-58),HONEY,7)
			oval(x+15,y-58,8,8,JADE,1.6)
	awning(0,-y+49,w*2+8,c)
	_plaque(-y+7,c,19)
	line(Vector2(w-19,-y+63),Vector2(w-19,-5),WOOD,2)
	oval(w-19,8,10,14,GOLD,2)
	oval(w-20,8,6,13,SUN,1,OAK)
	oval(w-20,6,3.5,10,CREAM)
	for h in [-6,22]:
		slab(w-25,h-1.5,12,3,OAK,WOOD,1.2)


func _springcakes() -> void:
	timber(Vector2(-103,-10),Vector2(103,-10),7,HONEY)
	for i in 2:
		var x := -50+i*100
		halo(Vector2(x,-10),Vector2(42,9),Color("351526b7"))
		oval(x,-15,36,6,SEA,1.3,DARK)
		oval(x,-17,35,5,CREAM,1.2,WOOD)
		if i==0:
			for j in 4:
				var h := -18-j*3
				oval(x,h,23+j%2,6,GOLD,1,OAK)
				oval(x-1,h-1,21,4,SUN)
			for j in 11:
				oval(x-16+j*3,-28+2*sin(j*4.4),1.6,0.9,HONEY)
		else:
			for j in 3:
				draw_set_transform(Vector2(x+j*5-6,-19-j*4),0.11)
				box(Rect2(-22,-5,44,10),SUN,4,1,OAK)
				line(Vector2(-19,-3),Vector2(15,-3),CREAM,1.4)
				for k in 5: oval(-15+k*6,-1+sin(3*k+j),1.5,0.8,HONEY)
				oval(18,0,4,4.6,HONEY,1,OAK)
				oval(18,0,2,3,GRASS,0.8,WOOD)
			draw_set_transform(Vector2.ZERO)


func _spring() -> void:
	var p: Paper = moving
	for i in 3: p.oval(0,0,19+i*19,10+i*12,Color("a5f6e72b"),2.2,Color("fff7d8"))


func _gate() -> void:
	for i in 7: timber(Vector2(-107+i*35,-115),Vector2(-107+i*35,62),31,HONEY)
	slab(-71,-57,142,49,BLUE)
	wash(Rect2(-69,-55,138,45),Color("1e5062"),Color("72c9b1"))
	for i in 13:
		var at := Vector2(-62+i*9,-51+i*17%37)
		line(at,at+Vector2(10+i%4,0),Color("bcf0e1aa"),1.7)
	for s in [-1,1]:
		timber(Vector2(s*85,48),Vector2(s*85,-137),21,OAK)
		slab(s*85-11,-117,22,22,BLUE,WOOD,1.6)
		slab(s*85-10,-115,19,4,Color("8196a2"),WOOD,0)
		tack(s*85,-105)
		for i in 3:
			slab(s*85-23,22+i*17,46,17,STONE)
			line(Vector2(s*85-21,25+i*17),Vector2(s*85+20,25+i*17),Color("e4c49e"),2)
	timber(Vector2(-106,-135),Vector2(106,-135),20,HONEY)
	for s in [-1,1]: tack(s*85,-135)
	_plaque(42,SEA,17)


func _lever() -> void:
	var p: Paper = moving
	p.slab(-71,-35,142,78,BLUE)
	for i in 4: p.timber(Vector2(-64,-27+i*20),Vector2(64,-27+i*20),16,Color("86503a"))
	for s in [-1,1]:
		p.slab(s*60-5,-33,10,73,Color("344452"),DARK,1.3)
		p.line(Vector2(s*60-3,-32),Vector2(s*60-3,39),Color("78929a"),1.5)
		for y in [-26,1,33]: p.tack(s*60,y)
	p.halo(Vector2(5,7),Vector2(73,55),Color("220f1edf"))


func _handle() -> void:
	var p: Paper = _knob
	p.wheel(0,0,39,8)
	p.line(Vector2.ZERO,Vector2(59,-19),DARK,7)
	p.line(Vector2(1,-1),Vector2(58,-20),Color("98694d"),2.7)
	p.tack(0,0)
	p.oval(59,-19,11,10,RUST,2)
	p.arc_line([51,-16,54,-10,67,-11,68,-19],Color("942e2b"),2.3)
	p.oval(56,-23,3,2,SUN)


func _stock() -> void:
	for i in (15 if key=="15" else 3 if key=="14" else 1):
		var piece := Paper.new()
		match key:
			"14": piece.position = Vector2(119,49-i*5)
			"15": piece.position = Vector2.from_angle(i*2.4)*Vector2(10+3*i,6+0.83*i)+Vector2(-23,-2)
			"16": piece.position = Vector2(0,-14)
		piece.set_meta("start",piece.position)
		piece.draw.connect(_item.bind(piece))
		add_child(piece)
		_goods.append(piece)


func _item(p: Paper) -> void:
	match key:
		"14":
			p.halo(Vector2(2,3),Vector2(16,9),Color("432029a2"))
			p.oval(0,0,11,6,GOLD,1.5)
			p.oval(-1,-1,7,3,SUN,1.1,OAK)
			p.line(Vector2(-6,2),Vector2(-4,3),CREAM,1)
			p.oval(0,-1,2.1,1.2,HONEY)
		"15":
			p.halo(Vector2(3,4),Vector2(13,10),Color("29121aad"))
			p.oval(0,0,10,9,OAK,1.5)
			p.arc_line([6,-6,10,0,6,6,4,6],Color("773c28"),2.5)
			p.oval(-2,4,7,4,GOLD)
			p.arc_line([-6,3,-4,5,0,4,2,6],HONEY,1.1)
			p.line(Vector2(0,-7),Vector2(0,-10),WOOD,1.5)
			p.oval(-4,-3,2,1.6,SUN)
		"16":
			p.bell(0,0,GOLD)
			p.oval(0,18,15,2.2,OAK)
			p.arc_line([12,8,8,9,-9,9,-14,8],OAK,1.5)
			p.oval(2,0,3.3,4.3,WOOD)
			p.line(Vector2(2,0),Vector2(2,9),WOOD,1.9)
			for i in 9:
				var at := Vector2.from_angle(TAU*i/9)*8
				p.oval(at.x,at.y-20,5,5,RUST,1.2,WOOD)
			p.oval(0,-20,9,9,Color("ed7352"))
			for i in 8:
				var at := Vector2.from_angle(TAU*i/8)*7
				p.oval(at.x-2,at.y-21,2,1.4,Color("ff9e75"))


func _letterbox() -> void:
	halo(Vector2(2,15),Vector2(40,12),Color("38233ba9"))
	timber(Vector2(0,-43),Vector2(0,16),16,OAK)
	box(Rect2(-28,-75,56,54),RUST,11,3,DARK)
	arc_line([-23,-55,-23,-69,-19,-70,-11,-70],Color("ff9671"),2.6)
	arc_line([22,-63,22,-35,26,-27,10,-27],Color("922f27"),4)
	box(Rect2(-21,-62,42,12),HONEY,3,1,WOOD)
	slab(-18,-59,36,7,INK)
	slab(-11,-47,22,16,CREAM)
	poly([-11,-47,0,-39,11,-47],SUN,1)
	oval(0,-39,2.7,2.7,RUST,0.9,WOOD)
	for x in [-18,18]: tack(x,-36)


func _bench(p: Paper) -> void:
	p.halo(Vector2(6,24),Vector2(132,24),Color("35293596"))
	for s in [-1,1]: p.timber(Vector2(s*75,-63),Vector2(s*75,27),13,OAK)
	for y in [-53,-33,-8,9]:
		p.timber(Vector2(-94,y),Vector2(94,y),16,HONEY)
		var x: int = 13+y
		p.arc_line([-65,y+2,x,y,x+5,y-4,67,y],Color("87372186"),1)
		p.arc_line([-65,y+3,x,y+1,x+5,y-3,67,y+1],Color("ffe18899"),0.8)
		p.oval(x,y,7,2.3,OAK,0.8,HONEY)
		p.oval(x,y,4,1.2,HONEY)
		for s in [-1,1]: p.tack(s*75,y)


func _bottle() -> void:
	var p: Paper = moving
	p.box(Rect2(-13,-14,26,34),Color("90e1cccc"),7,2,BLUE)
	p.oval(0,14,10,3,Color("459a99aa"))
	p.arc_line([11,-6,11,6,11,14,4,16],SEA,2)
	p.slab(-6,-24,12,13,JADE)
	p.slab(-8,-19,16,4,Color("bff7e6"),BLUE,1.2)
	p.line(Vector2(-8,-11),Vector2(-8,13),Color.WHITE,2)
	p.oval(9,-9,1.8,2.1,Color.WHITE)


func _mint_stem(p: Paper) -> void:
	for i in 4:
		var y := -47+i*12
		for s in [-1,1]:
			p.draw_set_transform(Vector2(0,y+4),0,Vector2(s*(0.83+i*0.08),1))
			p.poly([0,0,1,-5,5,-8,6,-7,8,-10,10,-9,15,-10,14,-5,15,-4,12,-2,12,0,8,1,7,3,2,2],SEA if s>0 else JADE,0.8,Color("345e49"))
			p.line(Vector2(1,0),Vector2(12,-7),Color("c8dc97"),0.9)
			p.line(Vector2(6,-3),Vector2(10,-2),Color("a9d582"),0.8)
			p.line(Vector2(5,-3),Vector2(5,-6),Color("a9d582"),0.8)
	p.draw_set_transform(Vector2.ZERO)
	p.line(Vector2(0,-50),Vector2.ZERO,SUN,1.4)


func _willow(p: Paper) -> void:
	for i in 17:
		var x := -146+i*18
		x += _spread*signf(x-62)*49*exp(-absf(x-62)*0.024)
		var h := 94.0+absf(x)*0.52+27*sin(1.72*i)
		var y := -177+absf(x)*0.37
		p.arc_line([x,y,x+5,y+32,x-10,y+h*0.7,x,y+h],Color("53743d"),2.4)
		for j in 11:
			var v := Vector2(x+sin(j*0.52)*3,y+h*j/11)
			var d := -1 if j%2 else 1
			p.draw_polygon([v,v+Vector2(d*11,9),v+Vector2(d*7,22),v+Vector2(0,8)],[GRASS,Color("b6cf59"),GRASS,Color("547745")])


func _orchard() -> void:
	bounds = Rect2(Vector2(125,114)*48,Vector2(32,22)*48)
	for i in 8: _leaf_meshes.append(Trail.Foliage.new(i+148).crown())
	for j in 3:
		for i in 5:
			var p := Paper.new()
			var important := j==0 and i==1
			p.position = Vector2.ZERO if important else Vector2(128+i*5.85+j*0.5,120.8+j*5.5+i%2)*48-position
			_trunks.append(p.position)
			p.scale = Vector2.ONE*(1.15 if important else 0.83+sin(i*6.3+j)*0.11)
			p.draw.connect(_apple_tree.bind(p,important))
			_wind(p,237)
			add_child(p)
			if important:
				_basket = Paper.new()
				_basket.draw.connect(_apple_basket.bind(_basket))
				p.add_child(_basket)
				_drop = Paper.new()
				_drop.position = Vector2(41,-65)
				_drop.draw.connect(_bright_apple.bind(_drop,0,0))
				p.add_child(_drop)
				_weave = Paper.new()
				_weave.draw.connect(_basket_front.bind(_weave))
				p.add_child(_weave)


func _apple_tree(p: Paper,important: bool) -> void:
	p.halo(Vector2(35,12),Vector2(151,43),Color("283a31b0"))
	p.curve([-28,15,-9,-14,-8,-58,-20,-118,-1,-146,30,-107,19,-88,2,-52,15,-12,30,13,
		8,11,-12,16,-28,15],OAK,2,WOOD)
	p.arc_line([-16,9,2,-13,-9,-68,-3,-93],HONEY,5)
	for s in [-1,1]:
		p.timber(Vector2(0,-46),Vector2(s*66,-108),18,OAK)
		p.timber(Vector2(s*34,-74),Vector2(s*29,-160),10,OAK)
	if important:
		p.arc_line([20,10,9,-6,3,-38,14,-56],Color("793e32"),4)
		p.arc_line([8,8,-4,-12,8,-25,1,-44],Color("784633"),1.9)
		p.arc_line([-8,10,-2,1,-1,-7,-1,-14],Color("ed9f58"),2.1)
		for s in [-1,1]:
			p.arc_line([s*3,-37,s*11,-62,s*33,-59,s*48,-91],Color("804633"),2.0)
			p.arc_line([s*4,-40,s*11,-61,s*33,-63,s*47,-90],Color("eb9653"),1.3)
		p.oval(-2,-26,5,8,Color("be7846"),1.6,Color("85462d"))
		p.oval(-2,-27,2.4,5,Color("713c2e"))
		p.halo(Vector2(2,-53),Vector2(52,27),Color("261f22a2"))
	for i in 8:
		var at := Vector2.from_angle(i*2.17)*Vector2(51,37)+Vector2(0,-135)
		p.draw_set_transform(at,0,Vector2(0.93,1.03))
		p.draw_mesh(_leaf_meshes[i],null)
	p.draw_set_transform(Vector2.ZERO)
	for i in APPLES.size():
		if important or i%2==0:
			var at: Vector2 = APPLES[i]
			if important: _bright_apple(p,at.x,at.y)
			else: p.fruit(at.x,at.y,RUST)
	p.sprig(Vector2(-22,15),-1)
	if important:
		p.halo(Vector2(44,31),Vector2(51,15),Color("38262292"))


func _bright_apple(p: Paper,x: float,y: float) -> void:
	p.draw_set_transform(Vector2(x,y))
	p.halo(Vector2(4,6),Vector2(20,16),Color("2a1a18a3"))
	p.fruit(0,0,RUST)
	p.arc_line([8,-2,10,4,5,9,0,9],Color("9d2f25"),2.4)
	p.halo(Vector2(-4,-1),Vector2(10,9),Color("ff9455af"))
	p.oval(-5,-4,2.1,1.5,CREAM)
	p.oval(-2,-5,0.9,0.8,CREAM)
	p.arc_line([-2,-7,0,-5,2,-6,3,-7],Color("8f3d2a"),1)
	p.poly([1,-9,4,-13,11,-13,8,-9,4,-8],GRASS,0.9,Color("45603d"))
	p.line(Vector2(3,-9),Vector2(8,-12),Color("d5de7b"),0.7)
	p.draw_set_transform(Vector2.ZERO)


func _apple_basket(p: Paper) -> void:
	p.arc_line([14,16,15,-12,64,-15,68,16],WOOD,4.7)
	p.arc_line([14,16,15,-12,64,-15,68,16],GOLD,2.8)
	p.oval(41,15,32,10,Color("87452c"),1.7,WOOD)
	p.arc_line([10,14,17,2,63,2,72,14],SUN,2)
	for i in 10:
		var x := 13+5.65*i
		p.line(Vector2(x,16),Vector2(x+4,9+i%3*2),Color("eccc79"),1.3)


func _basket_front(p: Paper) -> void:
	# 实心前壁与提手分别在果子的前后，抬篮时仍保留原来的编织纹路。
	p.curve([10,16,14,27,67,27,72,16,69,34,62,37,42,37,19,37,12,33,10,16],HONEY,1.7,WOOD)
	for i in 10:
		var x := 14+6*i
		p.line(Vector2(x,21+3*sin(PI*i/9)),Vector2(x+5-i,33),OAK,1.3)
	for i in 3:
		var y := 19+i*4
		p.arc_line([11+i*2,y,26,y+9,56,y+9,71-i*2,y],SUN,1.7)
	p.halo(Vector2(64,24),Vector2(18,18),Color("72372c7b"))
	p.arc_line([10,16,14,27,67,27,72,16],WOOD,4.1)
	p.arc_line([10,15,14,26,67,26,72,15],GOLD,2.8)
	p.arc_line([13,17,17,20,22,21,31,22],CREAM,1.1)
