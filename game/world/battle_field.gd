extends Control

## 场地坐标与窗口大小分开。站位记录的是脚底，绘制、点选和拖动共用同一个变换。
signal picked(index: int)
signal targeted(index: int)
signal layout_changed
signal repositioning
const Motion = preload("res://world/battle_motion.gd")
const RiverField = preload("res://world/river_field.gd")
const Art = preload("res://actor/art.gd")
const Yard = preload("res://world/yard.gd")
const Show = preload("res://actor/showcase.gd")
const Doll = preload("res://world/practice_doll.gd")
const SIZE := Vector2(1220,480)
const TEAM := [Vector2(406,213),Vector2(447,433),Vector2(161,212),Vector2(171,409)]
const RIVALS := [Vector2(958,165),Vector2(988,313),Vector2(959,449)]
const SINGLE := Vector2(938,364)
const GREEN := Color("207a70")
const ORANGE := Color("cb5d35")
const WHITE := Color("fffcdf")
var world := Node2D.new()
var scenery := Node2D.new()
var ink := Node2D.new()
var fighters: Array[Node2D] = []
var dolls: Array[Node2D] = []
var homes := TEAM.duplicate()
var active := 0
var _away := false
var target := 1
var single := false
var guides := false
var angled := true
var clean := false
var _drag: Node2D
var _grab := Vector2.ZERO
var _saved := RIVALS.duplicate()
var _single_pos := SINGLE


func _ready() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	add_child(scenery)
	scenery.add_child(RiverField.new())
	scenery.add_child(Yard.Fence.new())
	add_child(world)
	world.add_child(ink)
	ink.draw.connect(_draw_marks)
	for i in TEAM.size():
		var player := Show.new()
		world.add_child(player)
		fighters.append(player)
		player.scale = Vector2.ONE * 0.8 * Yard.RATIO[i]
	for i in RIVALS.size():
		var friend := Doll.new()
		friend.variant = i
		world.add_child(friend)
		dolls.append(friend)
	resized.connect(_frame_in)
	_frame_in()
	reset_positions()


func _frame_in() -> void:
	var ratio := minf(size.x / SIZE.x, size.y / SIZE.y)
	world.scale = Vector2.ONE * ratio
	world.position = (size - SIZE*ratio) * 0.5
	var cover := maxf(size.x/Yard.SIZE.x,size.y/Yard.SIZE.y)
	scenery.scale = Vector2.ONE * cover
	scenery.position = (size - Yard.SIZE*cover) * Vector2(0.5,0.48)


func reset_positions() -> void:
	cancel_drag()
	for i in fighters.size():
		homes[i] = TEAM[i]
		fighters[i].position = homes[i]
	_saved = RIVALS.duplicate()
	_single_pos = SINGLE
	_layout_dolls()
	layout_changed.emit()


func set_single(value: bool) -> void:
	if single == value:
		return
	cancel_drag()
	if single:
		_single_pos = dolls[1].position
	else:
		for i in dolls.size():
			_saved[i] = dolls[i].position
	single = value
	target = 1
	_layout_dolls()


func _layout_dolls() -> void:
	for i in dolls.size():
		dolls[i].visible = not single or i == 1
		dolls[i].position = _single_pos if single else _saved[i]
		dolls[i].scale = Vector2.ONE * (1.46 if single else (0.84 if i == 1 else 0.69))
		dolls[i].sample(0)
	_sort()


func _sort() -> void:
	var pieces := fighters + dolls
	pieces.sort_custom(func(a,b): return a.position.y < b.position.y)
	for i in pieces.size():
		pieces[i].z_index = 12 * (1 + i)
	ink.queue_redraw()


func sample(motion: Motion, tick: int, idle: float, outfits: Array) -> void:
	var was_away := _away
	var previous := active
	active = motion.hero
	for i in fighters.size():
		var f = fighters[i]
		if i == active:
			motion.sample(f,homes[i],dolls[target],tick,outfits)
		else:
			f.position = homes[i]
			f.sample("hold",fposmod(idle + 0.23*i,1.0),i,(i+1)%4,outfits)
		var running: bool = f.lead.facing == Vector2.RIGHT
		if angled != running:
			for part in ["Fruit","Face"]:
				f.lead.head.get_node(part).set_view(Vector2.RIGHT if angled else Vector2.DOWN,false)
			f.lead.head.position.x = 3 if angled else 0
			if i == 2:
				f.lead.head.rotation = 0
	for i in dolls.size():
		dolls[i].sample(motion.rebound(tick) if i == target else 0.0)
	_away = not fighters[active].position.is_equal_approx(homes[active])
	if _away or was_away or active != previous:
		_sort()
	if _away:
		# 多目标时让当前两位保持可见，穿过其他排的角色只在演出期间换层。
		dolls[target].z_index = 96
		fighters[active].z_index = 108


func _ring(p: Vector2, radius: float, color: Color) -> void:
	var path := Art._oval(p.x,p.y+1,radius,radius*0.235)
	ink.draw_colored_polygon(path,Color("60472638"))
	path.append(path[0])
	ink.draw_polyline(path,WHITE,6.2,true)
	ink.draw_polyline(path,color,3.0,true)


func _draw_marks() -> void:
	if clean:
		return
	if guides:
		for i in range(1,10):
			var x := SIZE.x * i / 10.0
			ink.draw_dashed_line(Vector2(x,12),Vector2(x,468),Color("fffdeb80"),1.5,7)
		for y in [100,200,310,420]:
			ink.draw_dashed_line(Vector2(12,y),Vector2(1208,y),Color("fffdebab"),1.8,8)
		for p in homes + (dolls.map(func(d): return d.position) if not single else [dolls[1].position]):
			ink.draw_circle(p,10,WHITE,false,2,true)
			ink.draw_circle(p,3,WHITE)
	var center := SIZE * 0.5
	var chalk := Color("fffde4a2")
	for sign_y in [-1,1]:
		var d := Vector2(0,sign_y)
		ink.draw_dashed_line(center+d*60,center+d*208,chalk,3,12)
		ink.draw_circle(center+d*48,3,chalk)
	ink.draw_set_transform(center,0,Vector2(1,0.55))
	ink.draw_circle(Vector2.ZERO,62,chalk,false,3,true)
	ink.draw_colored_polygon(Art.star(Vector2.ZERO,40,4,0.34),chalk)
	ink.draw_set_transform(Vector2.ZERO)
	if _away:
		var origin: Vector2 = homes[active]
		ink.draw_arc(origin,9,0,TAU,24,Color("207a7088"),2,true)
	_ring(fighters[active].position,108 * fighters[active].scale.x,GREEN)
	_ring(dolls[target].position,89 * dolls[target].scale.x,ORANGE)


func cancel_drag() -> void:
	_drag = null
	mouse_default_cursor_shape = CURSOR_ARROW


func _pick(p: Vector2) -> Node2D:
	var top: Node2D
	for unit in fighters + dolls:
		if not unit.visible:
			continue
		var local: Vector2 = unit.transform.affine_inverse() * p
		var hit := Rect2(-96,-209,192,228) if unit in fighters else Rect2(-93,-166,186,183)
		if hit.has_point(local) and (top == null or top.z_index < unit.z_index):
			top = unit
	return top


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var p: Vector2 = world.transform.affine_inverse() * event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		cancel_drag()
		if event.pressed:
			_drag = _pick(p)
			if _drag:
				_grab = p - _drag.position
				mouse_default_cursor_shape = CURSOR_DRAG
				if _drag in fighters:
					picked.emit(fighters.find(_drag))
				else:
					target = dolls.find(_drag)
					targeted.emit(target)
					ink.queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion:
		if not _drag:
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if _pick(p) else CURSOR_ARROW
			return
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			cancel_drag()
			return
		var s := _drag.scale.x
		var team := _drag in fighters
		var lo := Vector2(122*s,250*s) if team else Vector2(615+96*s,maxf(165,185*s))
		var hi := Vector2(602-182*s,450) if team else Vector2(1210-95*s,449)
		if team and _away and _drag == fighters[active]:
			repositioning.emit()
		_drag.position = (p - _grab).clamp(lo,hi)
		if team:
			homes[fighters.find(_drag)] = _drag.position
		_sort()
		layout_changed.emit()
