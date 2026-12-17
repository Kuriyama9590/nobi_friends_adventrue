extends "res://mill_3d/town/moments_stage.gd"

## 果园和饼铺提供动作时序，原地图负责演出。野餐的五只演员借给地图上的餐布。
const Pen = preload("res://old_boat/ink.gd")
const PARCHMENT := Color("fff5ce")
const SIZE := 1.15
const SEATS := [Vector2(746,302),Vector2(513,302),Vector2(342,465),Vector2(896,442),Vector2(632,531)]
const LOOK := [Vector2.DOWN,Vector2.DOWN,Vector2(1,-1),Vector2(-1,-1),Vector2.UP]
const DISH := Vector2(635,324)
const CUPS := [Vector2(512,429),Vector2(735,449)]
const MAT_AT:=Vector2(-17,34)
const MAT_SCALE:=.20
static var _weave: ImageTexture
static var _crust: ImageTexture
static var _glaze: ImageTexture
var _outdoors:=false
var _meal: Node
var _seated := 0.0
var _contact: Pen
var rear: Pen
var prop: Pen
var sheen: Pen
var small := Vector2.ZERO
var large := Vector2.ZERO
var apple := Vector2.ZERO
var part := 0.0
var give := 0.0
var bite := 0.0
var catch_time := -1.0


func lay_outside() -> void:
	# 远处和近景共用同一张餐布、杯盘、食篮。把餐盘中心作为推镜对位点。
	_outdoors=true
	id="19"
	scale=Vector2.ONE*MAT_SCALE
	position=MAT_AT-DISH*MAT_SCALE
	if not _weave: _materials()
	rear = Pen.new()
	prop = Pen.new()
	sheen = Pen.new()
	rear.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	prop.texture_filter = rear.texture_filter
	_contact = Pen.new()
	add_child(rear)
	add_child(_contact)
	add_child(sheen)
	add_child(prop)
	rear.draw.connect(_cloth)
	_contact.draw.connect(_shadows.bind(_contact))
	prop.draw.connect(_plate)
	sheen.draw.connect(_steam)


func filling(apple_roll: bool) -> void:
	if flags.get("roll",false)==apple_roll: return
	flags.roll=apple_roll
	rear.queue_redraw()
	prop.queue_redraw()


# 餐布、提篮和杯盘一直在地图上。只借用交互中那五个演员，保留各自的风巾、
# 骨骼和动作进度。逻辑仍在 action.tick 里推进，地图镜头不再套一层局部缩放。
func interact_local(action: Node,amount: float,t: float) -> void:
	if not _outdoors: return
	if action != _meal or amount <= 0.34:
		if _meal: _stand_up()
		if not action or amount <= 0.34 or action.id != "19": return
		_meal = action
		_meal.tree_exiting.connect(_stand_up.bind(false),CONNECT_ONE_SHOT)
		cast = action.cast
		for actor in cast.values(): actor.reparent(self,false)
		# 圆爪的层号为 22，风巾为 21。同层时保持食物盖住风巾。
		prop.z_index = 21
		sheen.z_index = 30
		move_child(prop,-1)
		filling(action.flags.get("roll",false))
	if not _meal: return
	time = t
	_seated = smoothstep(0.34,0.67,amount)
	_contact.modulate.a = _seated
	sheen.modulate.a = _seated
	for actor in cast.values(): actor.modulate.a = _seated
	_contact.queue_redraw()
	prop.queue_redraw()
	sheen.queue_redraw()


func _stand_up(restore := true) -> void:
	if restore:
		_meal.tree_exiting.disconnect(_stand_up.bind(false))
	for actor in cast.values():
		if restore:
			actor.modulate.a = 1.0
			actor.reparent(_meal,false)
		else:
			actor.hide()
			actor.queue_free()
	cast = {}
	_meal = null
	_seated = 0.0
	_contact.modulate.a = 1.0
	sheen.modulate.a = 1.0
	prop.z_index = 0
	sheen.z_index = 0
	_contact.queue_redraw()
	prop.queue_redraw()
	sheen.queue_redraw()


func start() -> void:
	match id:
		"19":
			for i in 5: friend(i,SEATS[i],SIZE,15 if i<2 else 23)
			_lay()
		"F1": _tree()
		"11": _stove()


func _lay() -> void:
	var hint := "苹果切得薄薄的，趁热掰开吧。" if flags.get("roll") else "篮子里还有春饼。来，这张还热着呢。"
	show_line("lay","松荫野餐地 · Bobo",hint,["掰开春饼","起身"])


func _tree() -> void:
	catch_time = -1.0
	show_line("tree","苹果树 · Yesbi","最下面那颗红透了。你摇树枝，我把篮子放在下面接！",["摇摇树枝","返回"])


func _stove() -> void:
	var hint := "苹果带来啦。先把面糊摊得薄薄的。" if flags.get("apple") else "先烤张原味的吧。果园的苹果也可以拿来卷饼。"
	show_line("stove","春饼铺 · Bobo",hint,["摊一张饼","返回"])


func _serve() -> void:
	show_line("served","松荫野餐地 · Nobi","咦？Bobo，你那半张怎么这么小？",["一起吃","再分一次","起身"])


func _baked() -> void:
	if flags.get("apple"): flags.roll = true
	sound.emit("token")
	var line_text := "苹果春饼卷好了！放进食篮，去松荫下分着吃吧。" if flags.get("roll") else "烤好了！下回带颗红苹果来，卷进饼里也好吃。"
	show_line("baked","春饼铺 · Bobo",line_text,["再烤一张","带走"])


func take(index: int) -> void:
	match mode:
		"lay":
			show_line("split","松荫野餐地 · Bobo","别急，掰开一点儿，热气就散了。",["跳到分好","起身"])
		"split": _serve()
		"served":
			if index == 1: _lay()
			else: show_line("eat","松荫野餐地 · Bobo","我尝过啦。快吃吧，外面这圈最香。",["跳过","起身"])
		"eat": _after()
		"after": _lay()
		"tree":
			sound.emit("creak")
			show_line("drop","苹果树 · Yesbi","晃起来啦……快，把篮子举起来！",["举篮接","返回"])
		"drop":
			catch_time = age
			show_line("catch","苹果树 · Yesbi","稳住，别让它滚下去。",["收好苹果","返回"])
		"catch": _caught()
		"miss","caught": _tree()
		"stove":
			sound.emit("creak")
			show_line("pour","春饼铺 · Bobo","边缘冒泡了。轻轻把饼铲起来，翻到另一面。",["翻个面","返回"])
		"pour":
			sound.emit("creak")
			var hint := "铺上苹果片，顺着卷起来。" if flags.get("apple") else "两面都焦黄啦。把热饼卷好。"
			show_line("flip","春饼铺 · Bobo",hint,["卷进苹果" if flags.get("apple") else "卷起来","返回"])
		"flip": show_line("roll","春饼铺 · Bobo","压住这条边，慢慢往前卷……",["跳过","返回"])
		"roll": _baked()
		"baked": _stove()


func _caught() -> void:
	flags.apple = true
	sound.emit("token")
	show_line("caught","苹果树 · Yesbi","接住啦！带到北桥东边的春饼铺去，好不好？",["再接一次","带走"])


func _after() -> void:
	show_line("after","松荫野餐地 · Yesbi","盘子里只剩下香香的小碎屑了。",["再吃一张","起身"])


func animate(delta: float) -> void:
	match id:
		"19": _picnic(delta)
		"F1": _orchard()
		"11":
			if mode == "roll" and age >= 1.75: _baked()


func _grasp(i: int,side: int,p: Vector2) -> void:
	var actor := cast[i]
	var local := (actor.transform*actor.body.transform).affine_inverse()*p
	paw(i,side,local.clamp(Vector2(-65,-42),Vector2(65,25)))


func _picnic(delta: float) -> void:
	if mode == "split" and age >= 3.45: _serve()
	if mode == "eat" and age >= 2.9: _after()
	var t := age if mode == "split" else 0.0 if mode == "lay" else 3.45
	var approach := smoothstep(0.0,0.52,t)
	part = smoothstep(0.51,0.94,t)
	give = smoothstep(1.36,2.45,t)
	bite = clampf(age/2.9,0,1) if mode == "eat" else 1.0 if mode == "after" else 0.0
	if mode == "split" and age-delta < 0.63 and age >= 0.63: sound.emit("token")
	var slide := sin(PI*give)
	cast[1].position = SEATS[1]+Vector2(8*part+7*slide,4*slide)
	cast[0].position = SEATS[0]-Vector2(4*slide,0)
	for i in [0,1]:
		if mode == "eat":
			pose(i,"eat",bite)
			cast[i].prop.hide()
		_sit(i)
	if mode == "split":
		cast[1].head.rotation_degrees = 4+3*part
		if t > 1.85:
			var up := smoothstep(2.25,2.9,t)
			cast[0].head.position.y += 5-11*up
			cast[0].head.rotation_degrees = -6*up
			if up > 0.35: cast[0].head.get_node("Face").set_cel("wow")
	if mode == "served":
		cast[0].head.rotation_degrees = -6
		cast[0].head.get_node("Face").set_cel("wow" if age < 1.5 else "smile")
		cast[1].head.get_node("Face").set_cel("beam")
	for i in [2,3,4]:
		# 靠近镜头的同伴始终背向或斜向盘心。换成正面的吃饼姿势会突然转身。
		var actor := cast[i]
		actor.sample("idle",fposmod(time*0.41+i*0.19,1.0),false,false,false,LOOK[i])
		_sit(i)
		var nibble := clampf(bite*1.25-(i-2)*0.08,0,1)
		var bow := pow(sin(nibble*PI*2),2) if mode == "eat" else 0.0
		actor.head.position += Vector2(0 if i == 4 else 5,6)*bow
		if i == 4:
			var cheer := sin(PI*part)*13+sin(PI*give)*12
			for side in [-1,1]: paw(4,side,Vector2(side*58,-18-cheer-7*bow))
		else:
			actor.body.get_node("RightHand").position += Vector2(6,-13)*bow
	var center := Vector2(531,278-16*approach)
	small = center+Vector2(-10,10)*part
	large = center+Vector2(18,4)*part+Vector2(165,5)*give
	large.y += 28*sin(PI*give)
	if mode == "eat":
		var near := smoothstep(0.04,0.23,bite)*(1-smoothstep(0.26,0.38,bite))
		near += smoothstep(0.48,0.61,bite)*(1-smoothstep(0.65,0.81,bite))
		small = small.lerp(cast[1].position+Vector2(33,-68),near)
		large = large.lerp(cast[0].position+Vector2(-23,-68),near)
	if bite < 0.80:
		_grasp(1,-1,small+Vector2(-47,7))
		var push := smoothstep(0.04,0.5,give)
		var hand := (large+Vector2(52,7)).lerp(small+Vector2(-3,8),push)
		_grasp(1,1,hand)
		if give > 0.39:
			_grasp(0,-1,large+Vector2(-3,7))
			_grasp(0,1,large+Vector2(58,8))


func _sit(i: int) -> void:
	if i == 4: return
	var body := cast[i].body
	body.position.y += 8
	if cast[i].diagonal:
		body.get_node("Tail").position = Vector2(-27,-5 if i==3 else 1)
	for side in [-1,1]:
		var foot := body.get_node("LeftFoot" if side < 0 else "RightFoot")
		if cast[i].diagonal:
			# 脚尖从身体两侧露出，消除原斜向站姿一前一后的步幅。
			foot.position = Vector2(side*41,29)
			foot.rotation_degrees = side*1.5
			foot.get_node("Shoe").set_layer(3)
		else:
			foot.position += Vector2(side*4,-7)
			foot.rotation_degrees += side*11


func _orchard() -> void:
	if mode == "drop" and age >= 1.75:
		show_line("miss","苹果树 · Yesbi","哎呀，滚到草丛里去了。上一根枝头还有一颗！",["再试一次","返回"])
	if mode == "catch" and age+catch_time >= 1.75: _caught()
	var t := age if mode == "drop" else age+catch_time if mode == "catch" else 0.0
	var leap := clampf((t-0.36)/1.39,0.0,1.0)
	apple = Vector2(718+14*sin(t*20)*(1-leap),117+320*leap*leap)
	if mode == "miss":
		var f := minf(1,age/0.85)
		apple = Vector2(718+296*f,437+80*f-91*absf(sin(f*PI*2))*(1-f))
	if mode == "caught":
		apple = Vector2(719,438+10*exp(-age*5)*sin(age*14))


# 餐布远近共用同一份经纬纹。烤面和釉面共享半球法线，前者留气孔，后者收窄高光。
# 缩小时采样更低分辨率，镜头推进过程中细线不会来回闪动。
func _materials() -> void:
	const N := 128
	var cloth := Image.create(N,N,false,Image.FORMAT_RGBA8)
	var bread := Image.create(N,N,false,Image.FORMAT_RGBA8)
	var ceramic := Image.create(N,N,false,Image.FORMAT_RGBA8)
	var noise := RandomNumberGenerator.new()
	noise.seed = 19645
	var lamp := Vector3(-0.52,-0.64,0.57).normalized()
	var half_vector := (lamp+Vector3.BACK).normalized()
	for y in N:
		for x in N:
			var warp := ((x>>2)+(y>>2))%2 == 0
			var fibre := (x if warp else y)%4
			var fleck := noise.randf()
			var thread := Color("fffbe5") if fibre<2 else Color("8e4229")
			thread.a = (0.09 if fibre in [0,3] else 0.03)*fleck
			cloth.set_pixel(x,y,thread)
			var uv := (Vector2(x,y)+Vector2(.5,.5))*(2.0/N)-Vector2.ONE
			if uv.length_squared() >= 1.0: continue
			var normal := Vector3(uv.x,uv.y,sqrt(1.0-uv.length_squared()))
			var diffuse := normal.dot(lamp)
			var specular := pow(maxf(0.0,normal.dot(half_vector)),32.0)
			var glow := diffuse*.42-.15+(fleck-.5)*.16
			if fleck < .035: glow -= .17
			var edge := smoothstep(0.0,.18,normal.z)
			var toast := Color("fff1a3") if glow>0 else Color("7b2d11")
			toast.a = absf(glow)*edge
			bread.set_pixel(x,y,toast)
			var value := diffuse*.29-.13+specular*.54
			var china := Color("ffffe9") if value>0 else Color("15333a")
			china.a = absf(value)*edge
			ceramic.set_pixel(x,y,china)
	cloth.generate_mipmaps()
	bread.generate_mipmaps()
	ceramic.generate_mipmaps()
	_weave = ImageTexture.create_from_image(cloth)
	_crust = ImageTexture.create_from_image(bread)
	_glaze = ImageTexture.create_from_image(ceramic)


func _basket(p: Pen,at: Vector2) -> void:
	p.draw_set_transform(at)
	p.oval(11,11,95,24,Color("35232924"))
	p.oval(6,8,93,21,Color("35232930"))
	p.oval(0,8,72,12,Color("35232957"))
	p.arc_line([-70,-65,-70,-187,64,-188,72,-63],WOOD,13)
	p.arc_line([-70,-65,-70,-187,64,-188,72,-63],Color("dca957"),7)
	p.arc_line([-68,-93,-59,-160,7,-176,48,-135],Color("ffe99d"),2)
	p.curve([-94,-68,-99,39,95,40,94,-68,87,-115,-75,-108,-94,-68],Color("bd7439"),4,WOOD)
	p.oval(0,-66,96,31,Color("69392e"),6,Color("f1bd6b"))
	for i in 2:
		var slot := at+Vector2(i*65-33,-66)
		if flags.get("roll"): _fruit(p,slot,0.72)
		else: _bun(p,slot,-0.46)
	p.draw_set_transform(at)
	for j in 4:
		p.arc_line([-86+j*6,-48+j*15,-30,-19+j*14,28,-17+j*14,87-j*6,-49+j*15],Color("75371eba"),6)
		p.arc_line([-86+j*6,-51+j*15,-30,-22+j*14,28,-20+j*14,87-j*6,-52+j*15],Color("f4b856"),6)
	for i in 11:
		var t := sin(i*PI/10)
		var top := Vector2(i*16-80,-47+12*t)
		var bottom := Vector2(i*13-65,-8+17*t)
		p.line(top,bottom,Color("7542298a"),6)
		for j in 3:
			var u := (j+(i%2)*.44)/3
			var a := top.lerp(bottom,u)
			p.line(a,top.lerp(bottom,u+.15),Color("edaf52"),4)
			p.line(a-Vector2(1,0),a+Vector2(-1,3),Color("ffe9a2"),1)
	# 篮口绕藤，弧线两头的针脚更密。
	p.arc_line([-95,-66,-82,-24,84,-24,95,-66],WOOD,8)
	p.arc_line([-95,-66,-82,-24,84,-24,95,-66],Color("e5a755"),5)
	for i in 23:
		var theta := (i+0.5)*PI/23.0
		var x := cos(theta)*95
		var y := sin(theta)*31-66
		p.line(Vector2(x-2,y-2),Vector2(x+2,y+3),Color("925730b0"),2.5)
		p.line(Vector2(x-4,y-2),Vector2(x,y+3),Color("ffe59e"),1.4)
	p.draw_set_transform(Vector2.ZERO)


func _fruit(p: Pen,at: Vector2,k: float,tint := Color("e54331")) -> void:
	p.draw_set_transform(at,0,Vector2.ONE*k)
	p.arc_line([0,-24,-6,-42,0,-46,8,-57],WOOD,5)
	p.curve([3,-48,11,-72,31,-70,47,-70,36,-49,17,-40,3,-48],Color("82b94a"),3,Color("396140"))
	p.curve([0,-31,-48,-60,-58,12,-26,38,-14,50,0,39,12,43,
		45,53,62,-26,31,-35,20,-39,10,-33,0,-31],tint.darkened(0.24),3,WOOD)
	p.oval(-4,-1,37,35,tint)
	p.draw_texture_rect(_glaze,Rect2(-39,-33,77,72),false)
	p.oval(-17,-15,12,8,Color("ffedb497"))
	p.oval(-28,0,3,3,PARCHMENT)
	p.draw_set_transform(Vector2.ZERO)


func _cloth() -> void:
	rear.draw_set_transform(Vector2(626,282),0,Vector2(1,1.15))
	rear.box(Rect2(-491,-135,1001,423),Color("4634264a"),57)
	rear.box(Rect2(-496,-145,1001,414),Color("f6dda4"),43,5,Color("af6544"))
	for j in 16: rear.draw_rect(Rect2(-467+j*61,-141,30,407),Color("db4a3d5a"))
	for j in 9: rear.draw_rect(Rect2(-492,-108+j*42,994,21),Color("d84f405c"))
	_linen()
	rear.draw_set_transform(Vector2.ZERO)
	_basket(rear,Vector2(248,217))
	_breakfast()


func _linen() -> void:
	# 织线、包边和两角的绣花跟着原餐布一起放大，地图上的静物只在换馅时重画。
	rear.draw_texture_rect(_weave,Rect2(-483,-132,975,388),true)
	rear.draw_polyline(Art._curve([-487,91,-488,235,-511,266,-361,261]),Color("97432552"),8,true)
	rear.draw_polyline(Art._curve([318,261,493,261,498,281,497,164]),Color("97432552"),8,true)
	rear.arc_line([-480,-105,-475,-140,-462,-138,-354,-138],Color("fffae6aa"),4)
	for side in [-1,1]:
		for j in 3:
			var x: float = (480-j*7)*side
			var y := 223-j*127
			var dx: float = (117+35*cos(j+side))*side
			var dy := 35+j*(-27)
			rear.curve([x,y,x-dx*.2,y-dy*.24,x-dx*.7,y-dy*.8,x-dx,y-dy,
				x-dx*.7,y-dy*.8+4,x-dx*.2,y-dy*.24+12,x,y],Color("8c462521"),0)
			rear.arc_line([x,y-3,x-dx*.2,y-dy*.24-3,x-dx*.7,y-dy*.8,x-dx,y-dy],Color("fff6c33d"),5)
	for j in 16:
		var x := -465+j*61
		rear.draw_line(Vector2(x,-136),Vector2(x,259),Color("fff4cb55"),1.6)
		rear.draw_line(Vector2(x+30,-136),Vector2(x+30,259),Color("98443838"),1.3)
	for j in 9:
		var y := -106+j*42
		rear.draw_line(Vector2(-488,y),Vector2(497,y),Color("fff7d65f"),1.3)
		rear.draw_line(Vector2(-488,y+21),Vector2(497,y+21),Color("9844383b"),1.3)
	for y in [-130,252]:
		rear.draw_dashed_line(Vector2(-457,y+2),Vector2(464,y+2),Color("9950296e"),3,10)
		rear.draw_dashed_line(Vector2(-457,y),Vector2(464,y),PARCHMENT,3,10)
	for x in [-481,490]:
		rear.draw_dashed_line(Vector2(x,-105),Vector2(x,228),PARCHMENT,2.5,8)
	for side in [-1,1]:
		rear.draw_set_transform(Vector2(626+side*424,487),-side*0.25)
		rear.arc_line([-18,21,4,22,16,-2,13,-24],Color("68865b"),3)
		for i in 4:
			var x := 12-i*4
			var y := -9+i*7
			var dx := 15 if i%2 else -14
			rear.arc_line([x,y,x+dx/2,y-10,x+dx,y-9,x+dx,y-9],Color("7e935b"),4)
		for i in 6:
			var v := Vector2.from_angle(PI*i/3)
			rear.line(Vector2(12,-25)+v*4,Vector2(12,-25)+v*10,PARCHMENT,5)
		rear.oval(12,-25,4,4,Color("ce6825"))


func _shadows(p: Pen) -> void:
	for i in cast:
		var actor := cast[i]
		var at := actor.position
		var k := actor.scale.x
		for j in 4:
			p.oval(at.x+7,at.y+1,(85-j*9)*k,(24-j*4)*k,Color("40213622"))
		for joint in ["LeftFoot","RightFoot"]:
			var toe := to_local(actor.body.get_node(joint).global_position)
			p.oval(toe.x,at.y+4*k,23*k,6*k,Color("47231955"))


func _breakfast() -> void:
	# 把茶杯放在盘沿以外，留出 Bobo 朝 Nobi 递饼的地方。
	for q in CUPS:
		rear.draw_set_transform(q)
		rear.oval(9,25,53,16,Color("6f392527"))
		rear.oval(5,26,46,14,Color("6f392561"))
		rear.oval(0,22,45,13,Color("8cb198"),2,WOOD)
		rear.oval(0,19,45,12,PARCHMENT,1.5,WOOD)
		rear.oval(2,18,35,10,Color("80633a75"),1.5,Color("be893b"))
		rear.oval(0,21,19,5,Color("fbd988"),2,WOOD)
		rear.oval(37,1,19,17,PARCHMENT,3,WOOD)
		rear.oval(37,1,11,9,Color("ba6b44"),2,WOOD)
		rear.curve([-37,-15,-36,47,36,47,37,-15,32,-28,-28,-28,-37,-15],Color("62a398"),3,WOOD)
		rear.draw_texture_rect(_glaze,Rect2(-34,-21,68,51),false)
		rear.arc_line([-23,13,-9,28,21,28,29,-1],Color("2652545a"),6)
		rear.arc_line([-30,-5,-30,3,-26,9,-23,11],Color("eaf9d397"),4)
		rear.arc_line([44,-10,51,-9,54,-1,51,4],Color("fffaf0"),2)
		rear.arc_line([-32,-2,-19,6,20,7,32,-2],Color("fada81"),1.6)
		rear.oval(0,-14,38,15,Color("ffeabd"),3,WOOD)
		rear.oval(0,-13,32,11,Color("a76435"))
		rear.oval(0,-12,31,9,Color("733426"))
		rear.oval(1,-10,28,7,Color("ae5834"))
		rear.arc_line([-20,-10,-11,-18,14,-15,18,-13],Color("efad55"),2)
		rear.arc_line([-17,-6,-11,-4,8,-3,16,-7],Color("ffcd6b"),1.6)
		rear.oval(-11,-10,6,1.4,Color("fff3bead"))
		rear.arc_line([-29,-20,-20,-27,4,-27,13,-26],Color("fffdee"),2)
		for i in 3: rear.oval(17+i*3,-9-sin(i*2)*2,1.5,1,Color("ffe0a1"))
		rear.shape(Art.star(Vector2(0,13),9,5,0.5),PARCHMENT,0)
	rear.draw_set_transform(Vector2(1008,192),-0.11)
	rear.oval(7,10,85,31,Color("75352131"))
	rear.oval(1,7,84,28,Color("8d402c5d"))
	rear.oval(0,6,82,29,Color("83ad9c"),2.5,WOOD)
	rear.oval(0,1,84,29,PARCHMENT,3,WOOD)
	rear.oval(0,1,73,22,Color("ebd2a0"),1.7,Color("618982"))
	rear.arc_line([-66,15,-42,25,0,30,34,24],Color("fffff4"),3)
	if flags.get("roll"):
		for i in 4:
			var x := i*27-39
			rear.oval(x+4,6,20,8,Color("90412255"))
			rear.arc_line([x-16,-16,x-9,13,x+12,18,x+20,-6],Color("cb4229"),13)
			rear.arc_line([x-16,-19,x-9,10,x+12,15,x+20,-9],Color("ffcc69"),9)
			rear.arc_line([x-18,-19,x-10,9,x+12,10,x+18,-10],Color("fff0a9"),5)
			rear.line(Vector2(x+9,4),Vector2(x+13,1),Color("fffee5"),2)
	else:
		for i in 3:
			var x := i*41-40
			rear.oval(x+3,2,25,14,Color("75412868"))
			rear.oval(x,-1,24,14,Color("b76332"),2,WOOD)
			rear.oval(x,-6,24,14,Color("ffc269"),2,WOOD)
			rear.draw_texture_rect(_crust,Rect2(x-23,-19,46,26),false)
			for j in 5:
				var a := x+12*sin(j*2+i)
				var b := -7+7*cos(j*2+i)
				rear.oval(a,b,3,2,Color("984828"))
				rear.oval(a-1,b-1,1.5,0.7,Color("ffcc97"))
	rear.draw_set_transform(Vector2.ZERO)


func _bun(p: Pen,at: Vector2,angle: float,k := 1.0) -> void:
	p.draw_set_transform(at,angle,Vector2.ONE*k)
	p.oval(0,1,43,26,Color("e79c42"),3,WOOD)
	p.draw_texture_rect(_crust,Rect2(-42,-24,84,50),false)
	p.arc_line([-31,14,-15,26,17,24,32,12],Color("8e381c80"),3)
	for j in 20:
		var a := Vector2.from_angle(j*2.4)*Vector2(36,20)*sqrt(j/20.0)
		p.oval(a.x,a.y,.9+j%2,.9,Color("9b481c6a"))
	for j in 3:
		var x := j*20-24
		p.arc_line([x-2,-15,x+4,-9,x+10,-3,x+9,6],Color("a04d22"),6)
		p.arc_line([x-2,-17,x+4,-11,x+10,-5,x+9,4],Color("ffd191"),6)
		p.arc_line([x-3,-18,x+2,-14,x+8,-8,x+8,-3],PARCHMENT,3)
	p.draw_set_transform(Vector2.ZERO)


func _plate() -> void:
	prop.draw_set_transform(DISH)
	prop.oval(6,20,174,55,Color("52302526"))
	prop.oval(2,17,170,52,Color("52302563"))
	prop.oval(0,9,167,54,Color("51776e"),3,WOOD)
	prop.oval(0,6,169,54,Color("92b8a2"),2,WOOD)
	prop.draw_texture_rect(_glaze,Rect2(-168,-47,336,106),false)
	prop.oval(0,0,167,53,Color("fff2cd"),3,WOOD)
	prop.oval(0,0,163,49,Color.TRANSPARENT,1.5,Color("c69a55"))
	prop.oval(0,0,147,40,Color("dcc18f"),3,Color("54867c"))
	prop.oval(1,3,140,35,Color("edd8ac"))
	prop.arc_line([46,33,83,30,110,23,128,13],Color("ffeec4"),4)
	prop.arc_line([-132,26,-95,43,-19,53,35,48],Color("ffffed"),3)
	prop.arc_line([-138,-9,-103,-43,64,-47,113,-23],Color("9b642c40"),4)
	for side in [-1,1]:
		for i in 3: prop.oval(155*side,(i-1)*8,2,2,Color("638d78"))
	prop.draw_set_transform(Vector2.ZERO)
	# 绘制这一帧时读取握饼点，避免地图早于角色处理输入造成的单帧错位。
	var torn: float = _meal.part if _meal else 0.0
	var eaten: float = _meal.bite if _meal else 0.0
	if _meal and torn == 0.0:
		_whole(_meal.small)
	elif _meal and eaten < 0.68:
		_piece(_meal.small,false,torn,eaten)
		_piece(_meal.large,true,torn,eaten)
	if torn > 0:
		for i in 11:
			var p := Vector2(524+sin(7*i)*47*torn,270+(54+17*cos(i))*torn*torn)
			prop.oval(p.x,p.y,3+i%3,2+i%2,Color("b65e2b"))
	# 给前排三人各留一份，吃饭时依次拿走，原画后脑自然遮住送到嘴边的部分。
	for i in [2,3,4]:
		var pick := smoothstep(0.03,0.25,eaten-(i-2)*0.08)
		var start_at := DISH+Vector2([-77,77,0][i-2],22)
		if pick >= 1:
			if _seated < 1: _bun(prop,start_at,0.22*(i-3),0.56*(1-_seated))
			continue
		var target: Vector2 = SEATS[i]+Vector2([80,-63,0][i-2],-85)
		var at := start_at.lerp(target,pick)-Vector2(0,15*sin(pick*PI))
		prop.oval(start_at.x+3,start_at.y+7,25,9,Color(.34,.15,.05,.31*(1-pick)))
		_bun(prop,at,0.22*(i-3),0.56)


func _whole(at: Vector2) -> void:
	prop.draw_set_transform(at,0,Vector2.ONE*_seated)
	prop.curve([-11,-30,45,-32,77,-8,58,14,49,29,13,33,-10,29,
		-31,28,-58,19,-60,2,-64,-17,-38,-29,-11,-30],Color("e7a04e"),3,Color("88412a"))
	prop.draw_texture_rect(_crust,Rect2(-59,-28,120,56),false)
	_toast(false)
	_toast(true)
	prop.arc_line([-19,-19,-6,-25,6,-20,18,-23],Color("ffedb7"),2)
	prop.draw_set_transform(Vector2.ZERO)


func _piece(at: Vector2,big: bool,torn: float,eaten: float) -> void:
	var k := 1.0-0.25*smoothstep(0.24,0.31,eaten)-0.65*smoothstep(0.61,0.69,eaten)
	k *= _seated
	prop.draw_set_transform(at,(-0.11 if big else 0.16)*torn,Vector2.ONE*k)
	var rim := [-11,-30,45,-32,77,-8,58,14,49,29,13,33,-10,29] if big else [-11,-30,-38,-29,-64,-17,-60,2,-58,19,-31,28,-10,29]
	var path := Art._curve(rim)
	path.append_array(PackedVector2Array([Vector2(-14,16),Vector2(-7,9),Vector2(-16,4),Vector2(-8,-8),Vector2(-13,-16)]))
	prop.shape(path,Color("e7a04e"),3,Color("88412a"))
	_toast(big)
	var side := 1 if big else -1
	var crumb := PackedVector2Array([Vector2(-10,25),Vector2(-14,16),Vector2(-7,9),
		Vector2(-16,4),Vector2(-8,-8),Vector2(-13,-16),Vector2(-11,-26)])
	for i in crumb.size(): crumb[i].x += 2.8*side
	prop.draw_polyline(crumb,Color("ffe5a6"),4,true)
	for i in range(1,6): prop.oval(crumb[i].x+side,crumb[i].y+2,1.1,1.4,Color("b56b29"))
	prop.draw_set_transform(Vector2.ZERO)


func _toast(big: bool) -> void:
	var x := 23 if big else -35
	var w := 31 if big else 20
	prop.oval(x,-3,w,21,Color("ffce75"))
	prop.draw_texture_rect(_crust,Rect2(x-w,-24,2*w,42),false)
	for i in 9:
		prop.oval(x+17*sin(i*7),-3+13*cos(i*7),3+i%3,2,Color("c57632"))
	for i in 7:
		var p := Vector2(x+sin(i*4)*15,cos(i*2)*12-4)
		prop.line(p,p+Vector2.from_angle(i)*3,Color("fff1ba"),1.8)
	if flags.get("roll"):
		prop.arc_line([x-13,11,x-10,25,x+4,26,x+16,10],Color("d64529"),7)
		prop.arc_line([x-13,10,x-10,21,x+4,22,x+16,9],PARCHMENT,4)


func _steam() -> void:
	if not _meal: return
	_tea_steam()
	if _meal.bite > 0.08 or _meal.part < 0.26: return
	# 掰开时蒸汽在 Bobo 的下巴前散开，递过去后从靠近缺口的一侧升起。
	var p: Vector2 = _meal.large+Vector2(18-23*_meal.give,-34)
	for i in 4:
		var t := fposmod(time*0.6+i*0.31,1.0)
		var x := p.x+sin(time*3+i)*6+(i-1.5)*12+10*t
		var y := p.y-12*t
		sheen.arc_line([x,y,x+9,y-7,x-4,y-13,x+7,y-17],Color(1,0.97,0.82,0.42*(1-t)),2.6)


func _tea_steam() -> void:
	var world: Vector2 = get_parent().position + MAT_AT
	var wind := sin(time*1.2-0.006*world.x-0.002*world.y)
	for cup in CUPS:
		for i in 2:
			var t := fposmod(time*0.53+cup.x*0.02+i*0.5,1.0)
			var x: float = cup.x-6+i*10+t*t*(12+wind*8)
			var y: float = cup.y-14-t*38
			var drift := sin(time*2.8+t+i)*6
			sheen.arc_line([x,y,x+drift,y-9,x-drift+2,y-17,x+7,y-26],
				Color(1,0.98,0.9,0.38*sin(t*PI)),2.7+t)
