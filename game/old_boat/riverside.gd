extends "res://old_boat/ink.gd"

## 河岸自由探索。登船才切入甲板近景，船体、灯光、水面共用当前船的变换。
const Paths = preload("res://old_boat/footpaths.gd")
const Party = preload("res://old_boat/party.gd")
const TrailOutfit = preload("res://old_boat/trail_outfit.gd")
const Meadow = preload("res://old_boat/meadow.gd")
const Motion = preload("res://old_boat/river_motion.gd")
const LakeFish = preload("res://old_boat/lake_fish.gd")
const FlowerBank = preload("res://old_boat/flower_bank.gd")
const Mill = preload("res://world/mill.gd")
const Scenery = preload("res://old_boat/trail_props.gd")
const East = preload("res://old_boat/east_bank.gd")
const Crossing = preload("res://old_boat/crossings.gd")
const Highlands = preload("res://old_boat/highlands.gd")
const Skiff = preload("res://old_boat/skiff.gd")
const Hideout = preload("res://old_boat/hideout.gd")
const Child = preload("res://old_boat/child.gd")
const Props = preload("res://old_boat/props.gd")
const Lamp = preload("res://old_boat/lamp_pose.gd")
const BOAT := Paths.BOAT
const ROOM := Paths.ROOM
const RIVER_SKIFF := Paths.RIVER_SKIFF
const RIVER_SCALE := Paths.RIVER_SCALE
const DECK_FOCUS := BOAT+Vector2(-15,-18)
const DECK_ZOOM := 1.42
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
# 各地标原点、脚底障碍、画面热区。站位避开树根与门槛。
const PLACES := {
	"bakery":[Vector2(3390,620),Rect2(-200,-118,400,126),Vector2(0,-135),195],
	"chime":[Vector2(4680,520),Rect2(-178,-56,356,65),Vector2(0,-160),175],
	"orchard":[Vector2(4680,2010),Rect2(-98,-48,240,56),Vector2(0,-133),160],
	"press":[Vector2(3310,1680),Rect2(-175,-98,350,106),Vector2(0,-120),170],
	"sluice":[Vector2(1720,1970),Rect2(-130,-64,235,75),Vector2(-24,-80),141],
	"net":[Vector2(1835,2700),Rect2(-54,-52,155,65),Vector2(15,-38),108],
	"camp":[Vector2(-1730,580),Rect2(-167,-108,334,119),Vector2(0,-97),179],
	"spring":[Vector2(-2070,1530),Rect2(-167,-108,334,119),Vector2(0,-89),178],
	"lookout":[Vector2(-1400,2350),Rect2(-167,-108,334,119),Vector2(0,-119),183],
}
const POOLS := {"drift":Vector2(1761,1790),"rushes":Vector2(1744,2530),"bend":Vector2(2730,2110)}
const BEADS := {"drift":Color("ffbf26"),"rushes":Color("f04b39"),"bend":Color("379ff1")}
var pearls := {}
var sites := {}
var searching := false
var inspected := {}
const VIEW := Vector2(1280,800)
const MIN_ZOOM := 0.36
const MAX_ZOOM := 2.16
var cover := Skiff.new("cover")
var _base := Skiff.new("base")
var _bow := Skiff.new("front")
var _ramp := Skiff.new("ramp")
var inside_art := Hideout.new("base")
var outside_zoom := 0.6
var deck_zoom := DECK_ZOOM
var room_zoom := 0.8
var threshold := 0.0
var fishing := -1.0
var paths := Paths.new()
var party := Party.new(paths)
var outfit := TrailOutfit.new()
var meadow := Meadow.new()
var motion := Motion.new()
var fish := LakeFish.new()
var flowers := FlowerBank.new()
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
var zoom := 0.6
var zoom_goal := 0.6
var focus := Party.START+Vector2(160,-42)
var lighting := ShaderMaterial.new()
var time := 0.0
var _intro := true
var _sorted: Array[Node2D] = []
var _foliage: Array[Node2D] = []
var _effects := Node2D.new()
var _feet := Node2D.new()
var _wind := 0.0
var _finishes := {}


func _ready() -> void:
	lighting.shader = preload("res://old_boat/daylight.gdshader")
	lighting.set_shader_parameter("room",ROOM)
	lighting.set_shader_parameter("mill",MILL+Vector2(243,-103))
	_ground_cache()
	add_child(meadow)
	add_child(flowers)
	flowers.seed_patch(meadow)
	add_child(motion)
	add_child(fish)
	_feet.draw.connect(_ground)
	add_child(_feet)
	_districts()
	_decorate()
	motion.setup(_foliage)
	_place(_base,BOAT).material = _finishes.get("deck")
	cover.material = _finishes.get("linen")
	_place(cover,BOAT)
	_place(inside_art,ROOM)
	_place(Hideout.new("front"),ROOM).z_index = 3100
	_ramp.material = _finishes.get("board")
	add_child(_ramp)
	_place(_bow,BOAT).material = _finishes.get("board")
	_bow.z_index = 3100
	_fit_skiff()
	add_child(party)
	outfit.attach(party)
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
	outfit.attach_cast(magic.actor)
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
	buffer.size = Vector2i(Paths.SIZE)
	buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
	buffer.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(buffer)
	buffer.add_child(bank)
	bank.position = -Paths.ORIGIN
	var terrain := Sprite2D.new()
	terrain.centered = false
	terrain.texture = buffer.get_texture()
	terrain.position = Paths.ORIGIN
	add_child(terrain)
	bank.shimmer.reparent(self,false)
	motion.water = bank.shimmer.material
	for finish in ["board","vertical","deck","linen"]:
		var surface := ShaderMaterial.new()
		surface.shader = preload("res://old_boat/timber.gdshader")
		surface.set_shader_parameter("grain",motion.water.get_shader_parameter("grain"))
		if finish != "board": surface.set_shader_parameter(finish,true)
		_finishes[finish] = surface
	_water_mirror()


# 只渲染一次倒影所需的外轮廓。镜头靠近时，屏幕外的桥梁仍能映在水面上。
func _water_mirror() -> void:
	var mirror := SubViewport.new()
	mirror.size = Vector2i(1280,1440)
	mirror.transparent_bg = true
	mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(mirror)
	for layer in ["base","cover","front"]:
		var hull := Skiff.new(layer)
		hull.position = Vector2(640,290)
		mirror.add_child(hull)
	for name_id in ["north","south"]:
		for suffix in ["","_front"]:
			var crossing := Crossing.new(name_id+suffix)
			crossing.position = Vector2(640,758 if name_id == "north" else 1242)
			mirror.add_child(crossing)
			crossing.set_process(false)
	motion.water.set_shader_parameter("reflection",mirror.get_texture())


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
	if bounds.has_area():
		paths.block(Rect2(at+bounds.position*s,bounds.size*s))
	if kind in ["tree","fir","bush"]:
		var wind := ShaderMaterial.new()
		wind.shader = preload("res://old_boat/wind.gdshader")
		wind.set_shader_parameter("phase",at.x*0.012+at.y*0.003)
		wind.set_shader_parameter("height",290 if kind == "tree" else 230 if kind == "fir" else 80)
		plant.material = wind
		if kind != "bush":
			_foliage.append(plant)


func _districts() -> void:
	for bridge in ["north","south"]:
		var center := Paths.NORTH.get_center() if bridge == "north" else Paths.SOUTH.get_center()
		_place(Crossing.new(bridge),center).material = _finishes.get("vertical")
		var rails := _place(Crossing.new(bridge+"_front"),center)
		rails.material = _finishes.get("board")
		rails.z_index = 3100
	for key in PLACES:
		var place: Array = PLACES[key]
		var site: Node2D
		match key:
			"camp","spring","lookout": site = Highlands.new(key)
			"net","sluice": site = Crossing.new(key)
			_: site = East.new(key)
		sites[key] = _place(site,place[0],1.0,true)
		site.material = _finishes.get("linen" if key == "camp" else "board")
		var bounds: Rect2 = place[1]
		paths.block(Rect2(place[0]+bounds.position,bounds.size))
		paths.cover(place[0])
	for id in POOLS:
		var stones := Node2D.new()
		stones.draw.connect(_pool.bind(stones))
		_place(stones,POOLS[id])
		var bead := Node2D.new()
		bead.draw.connect(_bead.bind(bead,BEADS[id]))
		stones.add_child(bead)
		pearls[id] = bead
	# 林缘、湖边和集市之间保留大片开阔地，画面里能看见下一处路口。
	var rng := RandomNumberGenerator.new()
	rng.seed = 703
	for group in [
		[-2310,370],[-1390,268],[-1150,401],[-768,311],[-234,555],[-352,195],
		[-2309,992],[-1520,1015],[-861,1110],[-121,1234],[-248,1630],[-2345,1855],
		[-1087,2010],[-367,2414],[-2170,2677],[-1782,2834],[-748,2880],[-253,2904],
		[250,2314],[523,2635],[717,2953],[915,2100],[1233,2551],[1494,2960],
		[3032,1712],[2965,1170],[3226,2962],[3610,2213],[3830,1878],[3620,1040],
		[4059,339],[4512,1000],[4260,1885],[4490,2740],[5064,2793],[5240,2247],
		[5042,1704],[5240,463],[3843,3030],[5237,1060],[3983,2400],[3040,2737]]:
		for i in 4:
			var at := Vector2(group[0],group[1])+Vector2(rng.randf_range(-145,145),rng.randf_range(-80,80))
			if not paths.allows(at) or ((at-Paths.Bank.LAKE)/Paths.Bank.RADII).length() < 1.13: continue
			var kind := "fir" if i == 0 or (at.x < 0 and i == 1) else "bush" if i%2 else "rock"
			_decoration(kind,at,rng.randf_range(0.81,1.36))


func _pool(stones: Node2D) -> void:
	for i in 13:
		var p := Vector2(49*sin(i*2.5),32*cos(i*1.6))
		var r := 5.0+i%4*2.7
		stones.draw_colored_polygon(Art._oval(p.x,p.y,r*1.37,r*0.78),Color("375663"))
		stones.draw_colored_polygon(Art._oval(p.x,p.y-3,r*1.29,r*0.69),Color("b79474") if i%2 else Color("759383"))
		stones.draw_line(p+Vector2(-r/2,-6),p+Vector2(2,-8),Color("ffe7a3"),2,true)


func _bead(bead: Node2D,tint: Color) -> void:
	bead.draw_colored_polygon(Art._oval(3,5,13,6),Color("203c4c75"))
	bead.draw_circle(Vector2.ZERO,11,tint.darkened(0.57),true,-1,true)
	bead.draw_circle(Vector2(-0.5,-0.5),9,tint,true,-1,true)
	bead.draw_arc(Vector2.ZERO,7,0.26,1.81,14,tint.lightened(0.56),2.4,true)
	bead.draw_circle(Vector2(-3,-4),3,Color("fffde5"),true,-1,true)


func _decorate() -> void:
	_place(mill,MILL,0.88,true)
	paths.block(Rect2(330,363,478,223))
	_decoration("tree",WILLOW)
	_decoration("sign",SIGN)
	_decoration("basket",BASKET)
	_decoration("picnic",BLANKET)
	_decoration("rod",PIER)
	paths.block(Rect2(KIT-Vector2(40,33),Vector2(80,41)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5022
	for p in [Vector2(186,304),Vector2(78,438),Vector2(204,581),Vector2(315,245),Vector2(538,183),
			Vector2(743,200),Vector2(962,247),Vector2(1089,160),Vector2(1520,274),Vector2(1624,315),
			Vector2(1492,638),Vector2(1599,738),Vector2(983,703),Vector2(885,621),Vector2(74,1104),
			Vector2(160,1240),Vector2(620,1082),Vector2(515,1041),Vector2(247,1472),Vector2(80,1642),
			Vector2(667,1778),Vector2(794,1825),Vector2(901,1495),Vector2(1548,1415),Vector2(1448,1376),
			Vector2(1265,1757),Vector2(1447,1853),Vector2(1605,1806),Vector2(1195,1910),
			Vector2(2985,352),Vector2(3004,864),Vector2(2780,1234),Vector2(2860,1360),Vector2(2791,1778)]:
		_decoration("fir",p,rng.randf_range(0.69,1.24))
	for p in [Vector2(104,658),Vector2(324,944),Vector2(652,248),Vector2(965,550),Vector2(1073,798),
			Vector2(1409,377),Vector2(1550,331),Vector2(505,1131),Vector2(136,1372),Vector2(886,1367),
			Vector2(358,1713),Vector2(1113,1764),Vector2(1501,1712),Vector2(1334,1331),Vector2(1592,1231),
			Vector2(131,229),Vector2(1195,294),Vector2(945,1446),Vector2(646,1166),Vector2(885,1819),
			Vector2(1647,873),Vector2(1158,919),Vector2(1559,1341),Vector2(1454,1267),Vector2(1101,1542)]:
		_decoration("bush" if rng.randf() < 0.61 else "rock",p,rng.randf_range(0.76,1.14))


func _ground() -> void:
	_feet.draw_colored_polygon(Art._oval(MILL.x+212,MILL.y-23,243,67),Color("352a323c"))
	_feet.draw_colored_polygon(Art._oval(KIT.x,KIT.y+7,56,14),Color("50373657"))


func frame(delta: float) -> void:
	if party.walking: _intro = false
	var target := party.leader.position+Vector2(0,-36)
	if party.indoor:
		var table := 1.0-smoothstep(145,380,party.leader.position.distance_to(KID))
		target.y -= table*minf(143,245/zoom_goal)
	if _intro: target += Vector2(140,35)
	var z := zoom_goal
	if party.aboard and not party.indoor:
		# 默认镜头从船尾到船头一次看全。主动拉近后再跟随脚步。
		target = DECK_FOCUS.lerp(target,smoothstep(DECK_ZOOM,MAX_ZOOM,zoom_goal))
	var origin := ROOM if party.indoor else Paths.ORIGIN
	var bounds := Paths.CABIN_SIZE if party.indoor else Paths.SIZE
	if threshold > 0:
		z = lerpf(z,1.78,threshold)
		var entrance := BOAT+Vector2(-55,-92) if party.aboard else RIVER_SKIFF
		target = target.lerp(ROOM+Vector2(239,561) if party.indoor else entrance,threshold)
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
	var minimum := 0.8 if party.indoor else 1.4 if party.aboard else MIN_ZOOM
	zoom_goal = clampf(zoom_goal*multiplier,minimum,MAX_ZOOM)


func _fit_skiff() -> void:
	var at := BOAT if party.aboard else RIVER_SKIFF
	var ratio := Vector2.ONE if party.aboard else RIVER_SCALE
	for part in [_base,cover,_bow,_ramp]:
		part.position = at
		part.scale = ratio
	motion.hull = cover.transform
	if motion.water:
		motion.water.set_shader_parameter("skiff",Vector4(at.x,at.y,ratio.x,ratio.y))


func board(on_deck: bool) -> void:
	_intro = false
	if on_deck:
		outside_zoom = zoom_goal
		zoom_goal = deck_zoom
	else:
		deck_zoom = zoom_goal
		zoom_goal = outside_zoom
	party.board(on_deck)
	_fit_skiff()
	zoom = zoom_goal
	focus = DECK_FOCUS if on_deck else party.leader.position+Vector2(0,-36)
	frame(0)


func through_door() -> void:
	_intro = false
	if party.indoor:
		room_zoom = zoom_goal
		zoom_goal = deck_zoom
	else:
		deck_zoom = zoom_goal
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
	lighting.set_shader_parameter("campfire",sites["camp"].active)
	lighting.set_shader_parameter("burning",lantern.lit and lantern.is_visible_in_tree())
	var source := to_local(lantern.global_position)
	if cover.lit and not party.indoor:
		source = cover.transform*(Skiff.HOOK+Vector2(0,43))
	lighting.set_shader_parameter("indoors",party.indoor)
	lighting.set_shader_parameter("lamp",source)
	party.light_at = source if lantern.lit else Vector2.INF


func advance(delta: float) -> void:
	time += delta
	meadow.advance(delta,party.actors,party.indoor)
	_wind += delta
	if _wind > 0.04:
		_wind = 0
		_effects.queue_redraw()
	for key in sites:
		var site: Node2D = sites[key]
		var offset := party.leader.position-site.position
		var hidden := offset.y < -14 and offset.y > -300 and absf(offset.x) < 225
		site.modulate.a = move_toward(site.modulate.a,0.34 if hidden else 1.0,delta*5)
	for plant in _foliage:
		var d := party.leader.position-plant.position
		var behind := d.y < -6 and d.y > -250*plant.scale.y and absf(d.x) < 104*plant.scale.x
		plant.modulate.a = move_toward(plant.modulate.a,0.32 if behind else 1.0,delta*4)
	_sorted.sort_custom(func(a: Node2D,b: Node2D) -> bool: return a.position.y < b.position.y)
	for i in _sorted.size():
		_sorted[i].z_index = (i+1)*9
	if carrying:
		lantern.z_index = party.leader.z_index+6
	tray.z_index = kid.z_index+1
	chip.z_index = kid.z_index+2
	lighting.set_shader_parameter("portrait",1.0 if party.posing else 0.0)
	frame(delta)
	var span := VIEW/zoom
	var area := Rect2(focus-span*0.5,span)
	motion.advance(delta,party,area,sites["sluice"].active)
	fish.advance(delta,party,motion,area)
	flowers.advance(delta,party,area)
	update_light()
	outfit.advance(delta,night,sites["camp"].active)


func _ambient() -> void:
	if party.indoor:
		for i in 31:
			var dust := ROOM+Vector2(403+fposmod(i*149.1+time*6,795),116+fposmod(71.7*i-time*5,643))
			_effects.draw_circle(dust,1.9,Color(1,0.94,0.67,0.39+0.32*sin(time*1.5+i)),true,-1,true)
		return
	if searching:
		for id in POOLS:
			if inspected.has(id): continue
			var at: Vector2 = POOLS[id]
			var light := 1.0-smoothstep(100,450,lantern.position.distance_to(at))
			for j in 3:
				var pt := at+Vector2(29*sin(j*13.3),21*cos(j*8.4))
				var flash := pow(0.5+0.5*sin(time*3+j*2.0),4.0)
				var r := (3+light*10)*flash+1
				_effects.draw_colored_polygon(Art.star(pt,r,4,0.29),Color(1,0.94,0.61,0.42+light*0.56))
	if fishing >= 0:
		var bobber := PIER+Vector2(99,-11)
		for i in 2:
			var cycle := fposmod(fishing*1.4+0.5*i,1)
			var ripple := Art._oval(bobber.x,bobber.y,12+cycle*46,5+cycle*15)
			_effects.draw_polyline(ripple,Color(1,1,0.92,0.85-cycle*0.83),2,true)
		if fishing > 1.9:
			_effects.draw_colored_polygon(Art.star(bobber-Vector2(0,31+6*sin(time*15)),13,4,0.34),Color("ffe187"))
	# 夜间芦苇边的萤光。
	for i in 65:
		var x := (1580 if i<40 else 2820)+146*sin(i*47.1)+21*sin(time*0.44+i)
		var y := fposmod(i*78.0,Paths.SIZE.y)+29*cos(time*0.77+i*5)
		var v := night*(0.65+0.34*sin(time*2.3+i))
		_effects.draw_circle(Vector2(x,y),9,Color(0.94,1,0.52,0.22*v),true,-1,true)
		_effects.draw_circle(Vector2(x,y),3,Color(1,0.99,0.58,v),true,-1,true)
	if lantern.lit and lantern.get_parent() == self and (cover.lit or (party.aboard and carrying)):
		var local_x := Skiff.HOOK.x if cover.lit else lantern.position.x-BOAT.x
		for i in 9:
			var p := cover.transform*Vector2(local_x+17*sin(time*1.9+i*4.1),165+i*9)
			var offset := Vector2((15+8*sin(time*2.5+i*5))*cover.scale.x,0)
			_effects.draw_line(p-offset,p+offset,Color("ffe993bb"),3*cover.scale.y,true)
