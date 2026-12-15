extends "res://old_boat/ink.gd"

## 旧船各处的素材摆位，切换时可独立重建。挂灯和寻物共用一盏灯的绘制方式。
const Friend = preload("res://actor/actor.tscn")
const Actor = preload("res://actor/actor.gd")
const Yard = preload("res://world/yard.gd")
const Child = preload("res://old_boat/child.gd")
const Props = preload("res://old_boat/props.gd")
const Boat = preload("res://old_boat/boat.gd")
const Table = preload("res://old_boat/table.gd")
const Lamp = preload("res://old_boat/lamp_pose.gd")
const Ambient = preload("res://old_boat/ambient.gd")
const Valley = preload("res://old_boat/valley.gd")
const Cabin = preload("res://old_boat/cabin.gd")
const Shore = preload("res://old_boat/shore.gd")
const Mill = preload("res://world/mill.gd")
const TITLES := ["练习看摊","伙伴协作","点亮罐灯","提灯寻物","六人合影","旧河道","工具间","晚归"]
const STAND := Vector2(644,513)
const STALL := 0
const GATHER := 1
const LIGHT := 2
const SEEK := 3
const PHOTO := 4
const SHORE := 5
const BENCH := 6
const HOME := 7
const HOOK := Vector2(640,76)
var page := 4
var child: Child
var bibi: Lamp
var jar: Props
var lost_token: Props
var friends := {}
var stand: Table
var pieces := {}
var valley: Valley
var shade := ShaderMaterial.new()

var _shadows := PackedVector3Array()


func _ready() -> void:
	shade.shader = preload("res://old_boat/lantern.gdshader")
	arrange(page)


func arrange(index: int) -> void:
	page = index
	lost_token = null
	child = null
	bibi = null
	jar = null
	stand = null
	friends.clear()
	pieces.clear()
	for part in get_children():
		part.free()
	_shadows.clear()
	var shore := page in [SHORE,HOME]
	var cabin := page in [GATHER,LIGHT,PHOTO,BENCH]
	var night := 0.0 if page in [SHORE,STALL] else 0.62 if page in [GATHER,BENCH] else 1.0
	valley = Valley.new(night)
	add_child(valley)
	if shore:
		_scenery(Shore.new("bank"),night)
	if not cabin:
		var mill := Mill.new()
		mill.modulate = Color.WHITE.lerp(Color("8787ad"),night)
		_put(mill,Vector2(75,365) if shore else Vector2(995,235),0.73 if shore else 0.495)
	if shore:
		_scenery(Shore.new("hull"),night)
		add_child(Ambient.new("home" if page == HOME else "shore"))
		if page == SHORE:
			_at_window()
		else:
			add_child(Shore.new("home"))
			jar = _item("jar",Vector2(635,302),0.37)
			jar.lit = true
			jar.handled = true
	else:
		add_child(Boat.new("deck"))
		if cabin:
			add_child(Cabin.new("workshop" if page == BENCH else "room"))
			if page != BENCH:
				add_child(Ambient.new("room"))
		else:
			add_child(Ambient.new("deck"))
			add_child(Boat.new("rail"))
			add_child(Boat.new("stall"))
			add_child(Boat.new("gap"))
	var shadow := Node2D.new()
	shadow.draw.connect(_draw_shadows.bind(shadow))
	add_child(shadow)
	match page:
		STALL: _stall()
		GATHER: _gather()
		LIGHT: _light()
		SEEK: _seek()
		PHOTO: _photo()
		BENCH: _bench()
	var bow: Node2D
	if shore:
		bow = Shore.new("rushes")
		bow.modulate = Color.WHITE.lerp(Color("676791"),night)
	elif cabin:
		bow = Cabin.new("front")
	else:
		bow = Boat.new("bow")
	bow.z_index = 15
	add_child(bow)
	var filter := ColorRect.new()
	filter.size = Vector2(1280,800)
	filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	filter.material = shade
	filter.z_index = 16
	add_child(filter)
	shade.set_shader_parameter("darkness",[0.01,0.18,0.39,0.67,0.12,0.0,0.21,0.04][page])
	shade.set_shader_parameter("reach",[0.0,0.0,558.0,288.0,492.0,0.0,0.0,184.0][page])
	sample(0.56 if page == 2 else 0.93)


# 切换镜位时沿用玩家组装的罐子，缩放和挂点由目标镜头提供。
func bring_lamp(index: int) -> void:
	var carried := jar
	carried.get_parent().remove_child(carried)
	arrange(index)
	var anchor := jar.get_parent()
	carried.transform = jar.transform
	carried.z_index = jar.z_index
	jar.free()
	anchor.add_child(carried)
	jar = carried
	if bibi:
		bibi.jar = carried
	else:
		pieces.jar = carried
	sync_light()


func _scenery(layer: Node2D,night: float) -> void:
	layer.modulate = Color.WHITE.lerp(Color("666795"),night)
	add_child(layer)


func _draw_shadows(layer: Node2D) -> void:
	for p in _shadows:
		layer.draw_colored_polygon(Art._oval(p.x,p.y,p.z,p.z*0.255),Color("4c283344"))
		layer.draw_colored_polygon(Art._oval(p.x,p.y,p.z*0.73,p.z*0.18),Color("62353a30"))
	if page == 4:
		layer.draw_line(HOOK,Vector2(640,100),WOOD,6,true)
		layer.draw_line(HOOK,Vector2(640,100),Color("ffd67d"),2,true)


func _put(item: Node2D, at: Vector2, factor := 1.0, shadow_size := 0.0) -> void:
	item.position = at
	item.scale = Vector2.ONE*factor
	if shadow_size > 0:
		_shadows.append(Vector3(at.x,at.y,shadow_size*factor))
	add_child(item)


func _friend(index: int, at: Vector2, factor: float, action := "idle", t := 0.0) -> void:
	var friend: Actor = Friend.instantiate()
	friends[index] = friend
	friend.set_hero(Actor.HEROES[index])
	_put(friend,at,factor*Yard.RATIO[index],85)
	friend.sample(action,t,false,false,false)


func _item(kind: String,at: Vector2,factor := 1.0) -> Props:
	var art := Props.new(kind)
	pieces[kind] = art
	art.z_index = 10
	_put(art,at,factor)
	return art


func _kid(at: Vector2,factor: float,pose: String) -> void:
	child = Child.new()
	_put(child,at,factor,74)
	child.sample(pose,0.86)


func _at_window() -> void:
	var opening := Control.new()
	opening.position = Vector2(576,249)
	opening.size = Vector2(118,87)
	opening.clip_contents = true
	opening.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(opening)
	var host := Child.new()
	host.position = Vector2(59,111)
	host.scale = Vector2.ONE*0.41
	opening.add_child(host)


func _stall() -> void:
	_kid(Vector2(724,492),1.07,"take")
	_friend(0,Vector2(438,526),1.06,"wonder",0.41)
	_friend(1,Vector2(220,571),0.91)
	_friend(4,Vector2(1048,541),1.06,"wave",0.5)
	_table()
	_item("tray",Vector2(573,509),1.02)
	_item("token",Vector2(734,496),0.86)
	_item("token",Vector2(775,522),0.86)
	_item("token",Vector2(714,530),0.86)


func _table() -> void:
	stand = Table.new()
	stand.z_index = 8
	_put(stand,STAND,1.33,139)


func _bench() -> void:
	_friend(1,Vector2(289,570),1.04)
	_friend(3,Vector2(960,578),1.08,"nod",0.5)
	_friend(4,Vector2(822,489),1.15,"find",0.65)
	stand = Table.new()
	_put(stand,Vector2(625,533),1.78,140)
	_item("cord",Vector2(451,500),1.38)
	_item("bag",Vector2(781,539),1.27)
	jar = _item("jar",Vector2(622,499),1.38)


func _gather() -> void:
	_kid(Vector2(665,490),1.08,"write")
	_friend(1,Vector2(246,538),0.91)
	_friend(0,Vector2(449,568),0.98)
	_friend(2,Vector2(896,535),1.04,"nod",0.6)
	_friend(3,Vector2(1042,591),0.93)
	_friend(4,Vector2(665,646),1.05,"find",0.68)
	_item("cord",Vector2(265,572),0.94)
	_item("letter",Vector2(445,613),0.81).rotation = -0.13
	_item("bag",Vector2(783,640),0.94)
	jar = _item("jar",Vector2(909,615),0.96)


func _light() -> void:
	_kid(Vector2(834,547),1.34,"write")
	bibi = Lamp.new()
	_put(bibi,Vector2(455,564),1.52,85)
	jar = bibi.jar
	_item("letter",Vector2(905,647),0.9).rotation = -0.24


func _seek() -> void:
	_friend(0,Vector2(325,567),1.05,"wonder",0.48)
	_friend(2,Vector2(502,469),0.94)
	_table()
	_item("cake",Vector2(571,516),0.91)
	lost_token = _item("token",Boat.GAP,0.77)
	lost_token.rotation = -0.21
	jar = _item("jar",Vector2(881,475),1.0)
	jar.handled = true
	jar.lit = true


func _photo() -> void:
	jar = _item("jar",Vector2(640,198),1.09)
	jar.handled = true
	jar.lit = true
	_kid(Vector2(635,557),1.04,"show")
	_friend(1,Vector2(247,565),0.98,"heart",0.56)
	_friend(0,Vector2(442,558),0.99,"cheer",0.64)
	_friend(2,Vector2(895,556),0.98,"cheer",0.64)
	_friend(3,Vector2(1054,607),1.01,"clap",0.41)
	_friend(4,Vector2(752,656),1.02,"wave",0.47)


func sample(t: float) -> void:
	if child:
		child.sample(["take","write","write","","show"][page],t)
	if bibi:
		bibi.sample(t)
	sync_light()


func sync_light() -> void:
	shade.set_shader_parameter("lit",jar != null and jar.lit)
	if jar:
		shade.set_shader_parameter("source",to_local(jar.to_global(Vector2(0,6))))
		if lost_token:
			lost_token.modulate.a = 1.0-smoothstep(134.0,225.0,jar.position.distance_to(Boat.GAP))


func carry(at: Vector2) -> void:
	if page == 3:
		jar.position = at.clamp(Vector2(106,185),Vector2(1174,658))
		sample(0.0)
	elif page == 2:
		sample(1.0)
		jar.global_position = to_global(at.clamp(Vector2(238,407),Vector2(1060,653)))
		sync_light()
