extends "res://old_boat/ink.gd"

## 一张连续的可走地图。世界、角色、灯和互动位置采用同一套坐标。
const Paths = preload("res://old_boat/footpaths.gd")
const Party = preload("res://old_boat/party.gd")
const Mill = preload("res://world/mill.gd")
const Scenery = preload("res://old_boat/trail_props.gd")
const Skiff = preload("res://old_boat/skiff.gd")
const Hideout = preload("res://old_boat/hideout.gd")
const Child = preload("res://old_boat/child.gd")
const Props = preload("res://old_boat/props.gd")
const Lamp = preload("res://old_boat/lamp_pose.gd")
const BOAT := Paths.BOAT
const ROOM := Paths.ROOM
const EXTERIOR_LIGHT := BOAT+Skiff.HOOK+Vector2(0,43)
const LAMP_SIZE := Party.SIZE*Lamp.JAR_SCALE
const CABIN_LAMP_SIZE := LAMP_SIZE*Party.CABIN_FACTOR
const HOOK := ROOM+Hideout.HOOK-Props.GRIP*CABIN_LAMP_SIZE
const GAP := BOAT+Skiff.GAP
const KID := ROOM+Vector2(933,435)
const KIT := Vector2(1508,926)
const WILLOW := Vector2(1310,425)
const BASKET := Vector2(1024,1200)
const SIGN := Vector2(1242,985)
const MILL := Vector2(393,581)
const BLANKET := Vector2(480,1418)
const PIER := Vector2(1585,1545)
const VIEW := Vector2(1280,800)
const MIN_ZOOM := 0.49
const MAX_ZOOM := 2.16
var cover := Skiff.new("cover")
var inside_art := Hideout.new("base")
var outside_zoom := 0.8
var room_zoom := 0.8
var threshold := 0.0
var fishing := -1.0
var paths := Paths.new()
var party := Party.new(paths)
var mill := Mill.new()
var kid := Child.new()
var magic := Lamp.new()
var lantern: Props
var carrying := false
var _swing := 0.0
var chip := Props.new("token")
var tray := Props.new("tray")
var letter := Props.new("letter")
var strap := Props.new("cord")
var bag := Props.new("bag")
var night := 0.0
var evening := 0.0
var zoom := 0.8
var zoom_goal := 0.8
var focus := Party.START+Vector2(160,-42)
var lighting := ShaderMaterial.new()
var time := 0.0
var _intro := true
var _sorted: Array[Node2D] = []
var _foliage: Array[Node2D] = []
var _effects := Node2D.new()
var _feet := Node2D.new()
var _wind := 0.0
var _trees := PackedVector3Array()


func _ready() -> void:
	lighting.shader = preload("res://old_boat/daylight.gdshader")
	lighting.set_shader_parameter("mill",MILL+Vector2(243,-103))
	_ground_cache()
	_feet.draw.connect(_ground)
	add_child(_feet)
	_decorate()
	_place(Skiff.new("base"),BOAT)
	_place(cover,BOAT)
	_place(inside_art,ROOM)
	_place(Hideout.new("front"),ROOM).z_index = 3100
	var ramp := Node2D.new()
	ramp.draw.connect(_plank.bind(ramp))
	add_child(ramp)
	_place(Skiff.new("front"),BOAT).z_index = 3100
	add_child(party)
	for actor in party.actors:
		_sorted.append(actor)
	_place(kid,KID,0.82,true)
	_place(tray,KID+Vector2(-26,-35),0.72)
	_place(chip,KID+Vector2(79,-35),0.77)
	_place(letter,KID+Vector2(-89,36),0.84,true)
	letter.hide()
	_place(bag,KIT-Vector2(0,19),0.78,true)
	_place(strap,KIT+Vector2(-75,-13),0.69,true)
	strap.hide()
	_place(magic,KIT+Vector2(-100,-38),Party.SIZE,true)
	lantern = magic.jar
	magic.hide()
	_effects.draw.connect(_ambient)
	add_child(_effects)
	_effects.z_index = 3200
	frame(0)
	update_light()


# 河床和道路由代码绘制一次。水面波光、风、角色和夜色继续实时更新。
func _ground_cache() -> void:
	var bank := Paths.Bank.new()
	if DisplayServer.get_name() == "headless":
		add_child(bank)
		return
	var buffer := SubViewport.new()
	buffer.size = Vector2i(3840,2560)
	buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
	buffer.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(buffer)
	buffer.add_child(bank)
	bank.scale = Vector2.ONE*(4.0/3.0)
	var terrain := Sprite2D.new()
	terrain.centered = false
	terrain.texture = buffer.get_texture()
	terrain.scale = Vector2.ONE*0.75
	add_child(terrain)
	bank.shimmer.reparent(self,false)


func _place(node: Node2D,at: Vector2,s := 1.0,sort_it := false) -> Node2D:
	node.position = at
	node.scale = Vector2.ONE*s
	add_child(node)
	if sort_it:
		_sorted.append(node)
	return node


func _decoration(kind: String,at: Vector2,s := 1.0) -> void:
	var plant := _place(Scenery.new(kind),at,s,true)
	var bounds := Rect2()
	match kind:
		"tree": bounds = Rect2(-62,-33,124,55)
		"fir": bounds = Rect2(-42,-27,84,43)
		"bush": bounds = Rect2(-48,-24,96,32)
		"rock": bounds = Rect2(-61,-39,122,45)
		"basket","rod": bounds = Rect2(-63,-48,123,55)
		"sign": bounds = Rect2(-27,-27,54,32)
	if bounds.has_area() and at.x < 1870:
		paths.obstacles.append(Rect2(at+bounds.position*s,bounds.size*s))
	if kind in ["tree","fir","bush"]:
		var wind := ShaderMaterial.new()
		wind.shader = preload("res://old_boat/wind.gdshader")
		wind.set_shader_parameter("phase",at.x*0.012+at.y*0.003)
		wind.set_shader_parameter("height",290 if kind == "tree" else 230 if kind == "fir" else 80)
		plant.material = wind
		if kind != "bush":
			_foliage.append(plant)
			_trees.append(Vector3(at.x,at.y,s*(1.3 if kind == "tree" else 0.83)))


func _decorate() -> void:
	_place(mill,MILL,0.88,true)
	paths.obstacles.append(Rect2(330,363,478,223))
	_decoration("tree",WILLOW)
	_decoration("sign",SIGN)
	_decoration("basket",BASKET)
	_decoration("picnic",BLANKET)
	_decoration("rod",PIER)
	paths.obstacles.append(Rect2(KIT-Vector2(40,33),Vector2(80,41)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5022
	for p in [Vector2(186,304),Vector2(78,438),Vector2(204,581),Vector2(315,245),Vector2(538,183),
			Vector2(743,200),Vector2(962,247),Vector2(1089,160),Vector2(1520,274),Vector2(1624,315),
			Vector2(1492,638),Vector2(1599,738),Vector2(983,703),Vector2(885,621),Vector2(74,1104),
			Vector2(160,1240),Vector2(620,1082),Vector2(515,1041),Vector2(247,1472),Vector2(80,1642),
			Vector2(667,1778),Vector2(794,1825),Vector2(901,1495),Vector2(1548,1372),Vector2(1448,1316),
			Vector2(1265,1757),Vector2(1447,1853),Vector2(1605,1806),Vector2(1195,1910),
			Vector2(2774,383),Vector2(2850,719),Vector2(2780,1234),Vector2(2860,1360),Vector2(2791,1778)]:
		_decoration("fir",p,rng.randf_range(0.69,1.24))
	for p in [Vector2(104,658),Vector2(324,944),Vector2(652,248),Vector2(965,550),Vector2(1073,798),
			Vector2(1409,377),Vector2(1584,520),Vector2(505,1131),Vector2(136,1372),Vector2(886,1367),
			Vector2(358,1713),Vector2(1113,1764),Vector2(1501,1712),Vector2(1334,1331),Vector2(1592,1231),
			Vector2(131,229),Vector2(1195,294),Vector2(945,1446),Vector2(646,1166),Vector2(885,1819),
			Vector2(1647,873),Vector2(1158,919),Vector2(1559,1341),Vector2(1454,1267),Vector2(1101,1542)]:
		_decoration("bush" if rng.randf() < 0.61 else "rock",p,rng.randf_range(0.76,1.14))


func _ground() -> void:
	for t in _trees:
		for i in 4:
			_feet.draw_colored_polygon(Art._oval(t.x+(38+12*i)*t.z,t.y+21*t.z,
				(90-i*7)*t.z,(38-i*4)*t.z),Color("1c38271b"))
	_feet.draw_colored_polygon(Art._oval(MILL.x+212,MILL.y-23,243,67),Color("352a323c"))
	_feet.draw_colored_polygon(Art._oval(KIT.x,KIT.y+7,56,14),Color("50373657"))


func _plank(ramp: Node2D) -> void:
	ramp.draw_rect(Rect2(1609,1029,259,99),Color("352d406a"))
	for i in 8:
		var x := 1610+32*i
		var y := 1017+2*sin(i*7)
		var color := Color("c8874c") if i%2 else Color("dca060")
		ramp.draw_rect(Rect2(x,y,33,98),color)
		ramp.draw_rect(Rect2(x,y,33,98),WOOD,false,2.5,true)
		ramp.draw_line(Vector2(x+4,y+5),Vector2(x+5,y+94),Color("fcd885"),2.2,true)
		ramp.draw_line(Vector2(x+21,y+25),Vector2(x+18,y+62),Color("97453188"),1.7,true)
		for edge in [11,87]:
			ramp.draw_circle(Vector2(x+16,y+edge),2.7,WOOD,true,-1,true)
	for x in [1623,1848]:
		for y in [1019,1114]:
			ramp.draw_line(Vector2(x,y),Vector2(x,y-25),WOOD,20,true)
			ramp.draw_line(Vector2(x,y-1),Vector2(x,y-25),Color("ae6240"),15,true)
			ramp.draw_colored_polygon(Art._oval(x,y-25,10,4),Color("f6bc72"))
			for k in 2:
				ramp.draw_line(Vector2(x-10,y-18+5*k),Vector2(x+10,y-16+5*k),Color("ffdf91"),3,true)


func frame(delta: float) -> void:
	if party.walking: _intro = false
	var target := party.leader.position+Vector2(0,-36)
	if party.indoor:
		var table := 1.0-smoothstep(145,380,party.leader.position.distance_to(KID))
		target.y -= table*minf(143,245/zoom_goal)
	if _intro: target.x += 160
	var z := zoom_goal
	var origin := ROOM if party.indoor else Vector2.ZERO
	var bounds := Paths.CABIN_SIZE if party.indoor else Paths.SIZE
	if threshold > 0:
		z = lerpf(z,1.78,threshold)
		target = target.lerp(ROOM+Vector2(239,561) if party.indoor else BOAT+Vector2(-55,-92),threshold)
	if party.posing:
		target = ROOM+Vector2(832,443)
		z = 1.0
	zoom = lerpf(zoom,z,1-exp(-delta*10))
	var size := VIEW/zoom
	focus = focus.lerp(target,1-exp(-delta*9)).clamp(origin+size*0.5,origin+bounds-size*0.5)
	scale = Vector2.ONE*zoom
	position = VIEW*0.5-focus*zoom
	lighting.set_shader_parameter("frame",Vector4(focus.x-size.x/2,focus.y-size.y/2,size.x,size.y))


func magnify(multiplier: float) -> void:
	_intro = false
	zoom_goal = clampf(zoom_goal*multiplier,0.8 if party.indoor else MIN_ZOOM,MAX_ZOOM)


func through_door() -> void:
	_intro = false
	if party.indoor:
		room_zoom = zoom_goal
		zoom_goal = outside_zoom
	else:
		outside_zoom = zoom_goal
		zoom_goal = room_zoom
	party.enter_room(not party.indoor)
	zoom = 1.78
	focus = party.leader.position
	frame(0)


func detach_lamp() -> void:
	if lantern.get_parent() == magic:
		lantern.reparent(self)
		lantern.scale = Vector2.ONE*LAMP_SIZE
		lantern.z_index = 3050
	magic.hide()
	party.actors[2].show()


func carry_lamp(delta: float) -> void:
	carrying = true
	var grip := party.hold_lamp()
	var sway := sin(party.steps[0]*TAU)*0.18 if party.walking else 0.0
	_swing = lerpf(_swing,sway,1.0-exp(-delta*18))
	lantern.rotation = _swing
	lantern.scale = party.leader.scale*Lamp.JAR_SCALE
	lantern.position = grip-lantern.transform.basis_xform(Props.GRIP)


func set_down(at: Vector2) -> void:
	carrying = false
	_swing = 0
	lantern.rotation = 0
	lantern.scale = party.leader.scale*Lamp.JAR_SCALE
	lantern.position = at
	lantern.z_index = 3050


func update_light() -> void:
	lighting.set_shader_parameter("dusk",night)
	lighting.set_shader_parameter("burning",lantern.lit and lantern.is_visible_in_tree())
	var source := to_local(lantern.global_position)
	if cover.lit and not party.indoor:
		source = EXTERIOR_LIGHT
	lighting.set_shader_parameter("indoors",party.indoor)
	lighting.set_shader_parameter("lamp",source)
	party.light_at = source if lantern.lit else Vector2.INF


func advance(delta: float) -> void:
	time += delta
	night = move_toward(night,evening,delta*0.21)
	if inside_art.night != (night >= 0.59):
		inside_art.night = night >= 0.59
	_wind += delta
	if _wind > 0.04:
		_wind = 0
		_effects.queue_redraw()
	for plant in _foliage:
		var d := party.leader.position-plant.position
		var behind := d.y < -6 and d.y > -250*plant.scale.y and absf(d.x) < 104*plant.scale.x
		plant.modulate.a = move_toward(plant.modulate.a,0.32 if behind else 1.0,delta*4)
	_sorted.sort_custom(func(a: Node2D,b: Node2D) -> bool: return a.position.y < b.position.y)
	for i in _sorted.size():
		_sorted[i].z_index = (i+1)*14
	if carrying:
		lantern.z_index = party.leader.z_index+6
	tray.z_index = kid.z_index+1
	chip.z_index = kid.z_index+2
	lighting.set_shader_parameter("portrait",1.0 if party.posing else 0.0)
	frame(delta)
	update_light()


func _ambient() -> void:
	if party.indoor:
		for i in 31:
			var dust := ROOM+Vector2(403+fposmod(i*149.1+time*6,795),116+fposmod(71.7*i-time*5,643))
			_effects.draw_circle(dust,1.9,Color(1,0.94,0.67,0.39+0.32*sin(time*1.5+i)),true,-1,true)
		return
	if fishing >= 0:
		var bobber := PIER+Vector2(99,-11)
		for i in 2:
			var cycle := fposmod(fishing*1.4+0.5*i,1)
			var ripple := Art._oval(bobber.x,bobber.y,12+cycle*46,5+cycle*15)
			_effects.draw_polyline(ripple,Color(1,1,0.92,0.85-cycle*0.83),2,true)
		if fishing > 1.9:
			_effects.draw_colored_polygon(Art.star(bobber-Vector2(0,31+6*sin(time*15)),13,4,0.34),Color("ffe187"))
	# 白日被风卷起的嫩叶，入夜换成芦苇边的萤光。
	for i in 42:
		var x := fposmod(i*421.32+time*24,1760)
		var y := fposmod(i*91.7+time*10,1920)+22*sin(time+i)
		var a := (0.5+0.4*sin(time*1.41+i))*(1-night)
		_effects.draw_colored_polygon(Art._oval(x,y,1.8+3.4*absf(sin(time+i)),1.9),Color(1,0.92,0.53,a))
	for i in 25:
		var x := 1580+146*sin(i*47.1)+21*sin(time*0.44+i)
		var y := i*78.0+29*cos(time*0.77+i*5)
		var v := night*(0.65+0.34*sin(time*2.3+i))
		_effects.draw_circle(Vector2(x,y),9,Color(0.94,1,0.52,0.22*v),true,-1,true)
		_effects.draw_circle(Vector2(x,y),3,Color(1,0.99,0.58,v),true,-1,true)
	if lantern.lit and lantern.get_parent() == self:
		for i in 9:
			var p := Vector2(EXTERIOR_LIGHT.x if cover.lit else lantern.position.x,1203+i*9)
			if p.x < 1890 or p.x > 2340: continue
			var offset := Vector2(15+8*sin(time*2.5+i*5),0)
			p.x += 17*sin(time*1.9+i*4.1)
			_effects.draw_line(p-offset,p+offset,Color("ffe993bb"),3,true)
