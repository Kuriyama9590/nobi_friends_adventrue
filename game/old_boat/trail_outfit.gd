extends RefCounted

## 营地的风巾只挂在河岸队伍的骨骼上。时间由河岸驱动，翻书时一起暂停。
const Party = preload("res://old_boat/party.gd")
const Pen = preload("res://old_boat/ink.gd")
const DYES := [Color("227e80"),Color("c75039"),Color("a34f79"),Color("c48a29"),Color("426bab")]
const HEARTH := Vector2(-1639,533)
var worn := false
var _party: Party
var _cast: Party.Actor
var _scarves: Array[Kerchief] = []
var _materials: Array[ShaderMaterial] = []
var _gift: Pen
var _item := ""
var _age := 0.0
var _turn := 0.0
var _time := 0.0


func attach(party: Party) -> void:
	_party = party
	for i in party.actors.size():
		_materials.append(ShaderMaterial.new())
		_materials[i].shader = preload("res://old_boat/trail_light.gdshader")
		_add_light(party.actors[i],_materials[i])
		var cloth := Kerchief.new()
		party.actors[i].neck.add_child(cloth)
		cloth.setup(i,party.actors[i].position)
		_scarves.append(cloth)
	_gift = Pen.new()
	_party.actors[4].add_child(_gift)
	_gift.z_index = 6
	_gift.hide()
	_gift.draw.connect(_draw_gift)


# 点灯时 Bibi 切到双爪捧灯的骨架，仍使用同一件风巾和材质。
func attach_cast(actor: Party.Actor) -> void:
	_cast = actor
	_add_light(_cast,_materials[2])


# 只给河岸队伍的填色图层挂材质，训练场和羁绊卡各自独立。
func _add_light(actor: Party.Actor,material: ShaderMaterial) -> void:
	var small := actor.hero == "Yesbi"
	for piece in actor.find_children("*","Node2D",true,false):
		if not piece is Pen.Art: continue
		var oval: Vector4
		var part := 0
		match piece.part:
			"fruit":
				oval = Vector4(0,18,68,80) if small else Vector4(0,-18,94,73)
				part = 0 if small else 1
			"face":
				if actor.hero != "Bibi": continue
				# Bibi 的垂耳与表情在同一层，着色器只处理耳朵的杏色。
				oval = Vector4(22,17,45,57)
				part = 3
			"belly":
				oval = Vector4(0,1,62,42)
				part = 2
			"leaves": oval = Vector4(-22,-19,56,40)
			"tail": oval = Vector4(27,-5,37,25) if actor.hero == "Banban" else Vector4(4,0,20,18)
			"paw": oval = Vector4(0,0,11,10) if small else Vector4(4,0,18,16)
			"foot": oval = Vector4(0,0,12,10) if small else Vector4(0,0,19,12)
			_: continue
		piece.material = material
		piece.set_instance_shader_parameter("oval",oval)
		piece.set_instance_shader_parameter("part",part)


func _shade(i: int,at: Vector2,night: float,campfire: bool) -> void:
	var sky := Vector2(-0.51,-0.72)
	if _party.indoor:
		sky = at.direction_to(Party.Paths.ROOM+Vector2(750,282))*0.72
	var bulb := _party.light_at
	if campfire and not _party.indoor and at.distance_squared_to(HEARTH) < at.distance_squared_to(bulb):
		bulb = HEARTH
	var bounce := Vector3.ZERO
	if bulb.is_finite():
		var direction := at.direction_to(bulb)
		var radius := 350.0 if _party.indoor else 230.0
		bounce = Vector3(direction.x,direction.y,1.0-smoothstep(16,radius,at.distance_to(bulb)))
	_materials[i].set_shader_parameter("skylight",Vector3(sky.x,sky.y,night))
	_materials[i].set_shader_parameter("lantern",bounce)


func toggle() -> bool:
	worn = not worn
	for i in _scarves.size():
		_scarves[i].visible = worn
		_scarves[i].previous = _party.actors[i].position
	return worn


func celebrate(place: String) -> void:
	_item = place if place in ["press","orchard"] else ""
	_age = 0
	_turn = 0
	_gift.hide()
	_gift.queue_redraw()


func advance(delta: float,night := 0.0,campfire := false) -> void:
	_time += delta
	if not _item.is_empty(): _present(delta)
	for i in _scarves.size():
		var actor := _party.actors[i]
		if i == 2 and _cast and not actor.visible: actor = _cast
		_shade(i,_party.to_local(actor.to_global(Vector2(0,-102))),night,campfire)
		if not worn: continue
		if _scarves[i].get_parent() != actor.neck: _scarves[i].reparent(actor.neck,false)
		var foot := actor.position if actor != _cast else _party.to_local(actor.global_position)
		_scarves[i].advance(actor,foot,delta,_time,_party.indoor)


func _present(delta: float) -> void:
	if _party.indoor or _party.walking or _party.posing or _age >= 2.2:
		_item = ""
		_gift.hide()
		return
	if _party.still < 0.5: return
	_age += delta
	var actor := _party.actors[4]
	var t := clampf(_age/2.2,0.0,1.0)
	var up := smoothstep(0.10,0.32,t)*(1.0-smoothstep(0.79,0.96,t))
	# 先等 Yesbi 举起来，才轮到身旁的伙伴回应。
	if t >= 0.28:
		var reply := (t-0.28)/0.72
		if _item == "press":
			_party.actors[2].sample("nod",reply,false,false,false)
		else:
			_party.actors[1].sample("clap",reply,false,false,false)
	actor.sample("wave",t,false,false,false)
	var hand: Bone2D = actor.body.get_node("RightHand")
	var lift := Vector2(59,44).lerp(Vector2(61,-2+4*sin(t*TAU*3)),up)
	hand.position = actor.head.transform*lift
	_gift.position = actor.body.transform*hand.position
	_gift.rotation = lerpf(0.52,0.04,up)+0.09*sin(t*TAU*3)
	if _item == "orchard":
		# 顺着对白转一转苹果，露出没晒红的半面。
		var angle := smoothstep(0.38,0.58,t)*(1.0-smoothstep(0.74,0.88,t))
		if not is_equal_approx(_turn,angle):
			_turn = angle
			_gift.queue_redraw()
	var amount := smoothstep(0.05,0.19,t)*(1.0-smoothstep(0.87,0.99,t))
	_gift.visible = amount > 0.001
	_gift.scale = Vector2.ONE*maxf(amount,0.001)


func _draw_gift() -> void:
	if _item == "orchard":
		_gift.draw_set_transform(Vector2(-11,7))
		var peel := Pen.Art._curve([39,-51,-3,-69,-4,-2,24,-2, 37,-5,39,-5,47,-2,
			78,0,85,-72,39,-51])
		var colors := PackedColorArray()
		peel.remove_at(peel.size()-1)
		for p in peel:
			var green := smoothstep(-0.39,0.48,(p.x-39)/32.0-1.21+2.02*_turn)
			var c := Color("ef4832").lerp(Color("bdd549"),green)
			colors.append(c.darkened(clampf((p.y+35+p.x*0.38)*0.006,0,0.34)))
		_gift.draw_polygon(peel,colors)
		peel.append(peel[0])
		_gift.draw_polyline(peel,Pen.INK,4,true)
		_gift.arc_line([63,-30,67,-19,54,-4,45,-8],Color("61263255"),5)
		_gift.oval(19,-36,10,12,Color("ffefa837"))
		_gift.oval(17,-38,5,6,Color("fff5cc"))
		_gift.oval(25,-44,2,2,Color("fff5cc"))
		var lean := cos(_turn*PI)
		_gift.line(Vector2(38,-46),Vector2(38-9*lean,-70),Pen.WOOD,6)
		_gift.draw_set_transform(Vector2(26,-50),-0.16,Vector2(lean,1))
		_gift.curve([0,0,2,-18,20,-17,31,-18, 27,-7,16,4,0,0],Color("afd55c"),3)
		_gift.line(Vector2(3,-1),Vector2(20,-11),Color("56723d"),2)
	elif _item == "press":
		_gift.poly([-4,-54,72,-58,84,-46,87,7,2,9],Color("fff0cb"),4)
		_gift.poly([72,-57,74,-44,84,-46],Color("eac48a"),2)
		_gift.arc_line([3,-49,29,-48,40,-51,65,-52],Color("fffdfa"),3)
		_gift.line(Vector2(6,4),Vector2(81,1),Color("d5a56d"),2)
		_gift.oval(41,-24,25,24,Color("fff6e0"),3,Color("bd4932"))
		for x in [8,74]: _gift.shape(Pen.Art.star(Vector2(x,-24),5,4,0.38),Color("bd4932"),0)
		_gift.arc_line([41,-8,39,-19,41,-25,48,-32],Color("bd4932"),4)
		_gift.curve([41,-18,29,-17,24,-20,23,-31, 35,-30,41,-26,41,-18],Color("bd4932"),0)
		_gift.curve([40,-23,41,-35,49,-40,59,-40, 59,-31,55,-24,40,-23],Color("bd4932"),0)


class Kerchief extends Pen:
	# 巾尾用六段定长的缎带。水平投影穿过零时，飘带从身体后方换边。
	const SECTIONS := 6
	const TRIM := Color("ffe4a4")
	const SHADE := Color("382938")
	var badge: int
	var dye: Color
	var previous: Vector2
	var _tail := Pen.new()
	var _facing := Vector2.DOWN
	var _spread := 0.88
	var _sway := 0.0
	var _bend := PackedFloat32Array()
	var _spin := PackedFloat32Array()

	func setup(i: int,foot: Vector2) -> void:
		dye = DYES[i]
		badge = i
		z_index = 6
		previous = foot
		_bend.resize(SECTIONS)
		_bend.fill(0.25)
		_spin.resize(SECTIONS)
		add_child(_tail)
		_tail.z_index = -5
		_tail.draw.connect(_ribbon)
		hide()

	func advance(actor: Party.Actor,foot: Vector2,delta: float,time: float,indoor: bool) -> void:
		if _facing != actor.facing:
			_facing = actor.facing
			# 斜背时巾尾掠过后肩，仍在头和领口下面。
			_tail.z_index = -3 if actor.diagonal and _facing.y < 0 else -5
			queue_redraw()
		# 趴下时退到脸后；转身时抵消骨架镜像，风的方向保持在地图坐标。
		z_index = actor.neck.get_node("Scarf").z_index
		_tail.visible = z_index == 6
		_tail.scale.x = actor.rig.scale.x
		var shift := foot-previous
		previous = foot
		if delta <= 0.0: return
		var motion := shift/delta if shift.length() < 60 else Vector2.ZERO
		var wave := time*1.2 - 0.006*previous.x - 0.002*previous.y
		var wind := 0.0 if indoor else 77.0+36.0*sin(wave)
		var flow := Vector2(wind,wind*0.13)-motion
		var side := tanh(flow.x*0.019) if not indoor or motion.length() > 1 else 0.77
		var pull := clampf(flow.length()/285,0.0,1.0)
		var drift := 0.36-0.47*pull+clampf(flow.y*0.001,-0.19,0.15)
		# 对突然起步、刹车和逆风转身分小步积分。靠后的缎带受前一节牵引，稍迟才回落。
		var count := maxi(1,ceili(delta*100))
		var dt := delta/count
		for k in count:
			_sway += (156*(side-_spread)-20*_sway)*dt
			_spread = clampf(_spread+_sway*dt,-1.0,1.0)
			for j in SECTIONS:
				var gust := sin(wave*4+time*2.3-j*1.23)*sqrt(pull)
				var pitch := drift+0.61*gust
				if j > 0: pitch = lerpf(pitch,_bend[j-1],0.39)
				_spin[j] += (218*(pitch-_bend[j])-15*_spin[j])*dt
				_bend[j] = clampf(_bend[j]+_spin[j]*dt,-0.64,0.39)
		_tail.queue_redraw()

	func _ribbon() -> void:
		if absf(_spread) < 0.32: return
		var path := PackedVector2Array([Vector2(_spread*31,-6)])
		for pitch in _bend:
			path.append(path[-1]+Vector2(cos(pitch)*_spread,sin(pitch))*14.5)
		var edge := PackedVector2Array()
		var trim := PackedVector2Array()
		var colors := PackedColorArray()
		for i in path.size():
			edge.append(path[i]-Vector2(0,10))
			trim.append(path[i]-Vector2(0,4))
			colors.append(dye.lightened(0.20+0.13*cos(i*1.71)))
		edge.append(path[-1].lerp(path[-2],0.77))
		colors.append(dye)
		for i in range(path.size()-1,-1,-1):
			edge.append(path[i]+Vector2(0,10))
			colors.append(dye.darkened(0.15+0.11*sin(i*1.71)))
		_tail.draw_polygon(edge,colors)
		_tail.draw_polyline(edge,SHADE,2.7,true)
		_tail.draw_polyline(trim.slice(0,-1),dye.lightened(0.34),2.4,true)
		var hem := path[-2].lerp(path[-3],0.28)
		_tail.line(hem-Vector2(0,8),hem+Vector2(0,8),TRIM,3)

	func _draw() -> void:
		# 下巴压住折痕，缝线沿着斜裁的下摆走。
		curve([-46,0,-24,10,32,6,46,1, 54,7,51,12,45,14,
			20,25,14,26,1,33, -22,25,-57,13,-46,0],Color("341f304a"),0)
		curve([-46,-11,-28,-4,25,-3,46,-11, 54,-11,54,5,46,9,
			28,18,17,22,0,28, -18,23,-41,13,-47,8, -54,2,-54,-10,-46,-11],dye.darkened(0.32),3,SHADE)
		curve([-46,-6,-13,2,15,0,46,-7, 50,-2,49,5,44,7,
			23,15,9,19,0,25, -17,19,-47,6,-46,-6],dye,0)
		arc_line([-46,-4,-25,3,5,7,29,4],dye.lightened(0.29),3.5)
		arc_line([-13,16,-4,8,29,7,48,-4],dye.darkened(0.26),3.0)
		arc_line([-32,9,-28,10,-10,18,0,22, 10,17,22,13,33,8],TRIM,1.7)
		if _facing.y < 0: return
		var knot := 27 if _facing.x != 0 else 0
		if _facing.x != 0 and _facing.y > 0: knot = 17
		draw_set_transform(Vector2(knot,9))
		oval(1,3,13,12,Color("39242f6e"))
		oval(0,0,12,12,Color("c5883c"),2.2,SHADE)
		oval(0,-1,10.5,10.5,TRIM)
		oval(0,0,8.5,8.5,dye.darkened(0.45))
		match badge:
			0: shape(Art.star(Vector2.ZERO,7.8,5,0.51),TRIM,0)
			1: curve([0,6,-14,-4,-4,-9,0,-4, 6,-10,13,-3,0,6],TRIM,0)
			2: curve([-4,5,-7,-2,-3,-5,6,-6, 5,1,4,6,-4,5],TRIM,0)
			3: poly([0,-7,5,0,0,7,-5,0],TRIM,0)
			4: shape(Art.star(Vector2.ZERO,7.8,4,0.46),TRIM,0)
		oval(-6,-7,2.5,1.5,Color.WHITE)
