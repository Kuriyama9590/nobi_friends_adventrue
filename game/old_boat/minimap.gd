extends Control

## 北向固定的河岸小地图，只读取位置和标记。点击交给河岸图。
signal requested
const Trim = preload("res://old_boat/story_trim.gd")
const Chart = preload("res://old_boat/river_map.gd")
const Paths = Chart.Paths
const Bank = Paths.Bank
const RADIUS := 91.0
const SCALE := 0.0625
const CENTER := Vector2(103,103)
const CORNER := Vector2(1048,101)

class Ink extends Trim:
	func _draw() -> void:
		pass

var folded := false
var toggle := Button.new()
var _glass := Ink.new()
var _atlas := Ink.new()
var _places := Ink.new()
var _needle := Ink.new()
var _rim := Ink.new()
var _knob := Ink.new()
var _foot := Vector2.INF
var _facing := Vector2.DOWN
var _marker := Vector2.INF
var _spots: Dictionary
var _seen: Dictionary
var _searching := false
var _boat := Vector2.ZERO
var _count := -1


func _ready() -> void:
	position = CORNER
	size = CENTER*2
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "打开河岸图（Tab）"
	accessibility_name = tooltip_text
	_glass.position = CENTER
	_glass.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_glass.draw.connect(func(): _glass.draw_circle(Vector2.ZERO,RADIUS,Color("e6e9bd"),true,-1,true))
	add_child(_glass)
	_glass.add_child(_atlas)
	_atlas.add_child(_places)
	_glass.add_child(_needle)
	_rim.position = CENTER
	add_child(_rim)
	_atlas.draw.connect(_draw_land)
	_places.draw.connect(_draw_places)
	_needle.draw.connect(_draw_needle)
	_rim.draw.connect(_draw_rim)
	mouse_entered.connect(func(): _rim.hot = true; _rim.queue_redraw())
	mouse_exited.connect(func(): _rim.hot = false; _rim.queue_redraw())
	toggle.position = Vector2(162,0)
	toggle.size = Vector2(44,44)
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","focus","disabled"]:
		toggle.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	add_child(toggle)
	toggle.add_child(_knob)
	_knob.position = toggle.size*0.5
	_knob.draw.connect(_draw_toggle)
	toggle.mouse_entered.connect(func(): _knob.hot = true; _knob.queue_redraw())
	toggle.mouse_exited.connect(func(): _knob.hot = false; _knob.queue_redraw())
	toggle.pressed.connect(_fold)
	_update_fold()


func _has_point(p: Vector2) -> bool:
	return not folded and p.distance_squared_to(CENTER) <= 103*103


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		requested.emit()


func _fold() -> void:
	folded = not folded
	_update_fold()


func _update_fold() -> void:
	_glass.visible = not folded
	_rim.visible = not folded
	toggle.tooltip_text = "展开小地图" if folded else "收起小地图"
	toggle.accessibility_name = toggle.tooltip_text
	_knob.queue_redraw()


func update_view(world,spots: Dictionary,seen: Dictionary,destination: String,marker: Vector2) -> void:
	if folded: return
	var foot: Vector2 = world.party.leader.position
	var facing: Vector2 = world.party.leader.facing
	var goal := Vector2.INF if destination.is_empty() else marker
	if _count != seen.size() or _searching != world.searching or _spots.is_empty():
		_spots = spots
		_seen = seen
		_count = seen.size()
		_searching = world.searching
		_boat = world.RIVER_SKIFF
		_places.queue_redraw()
	if _foot == foot and _facing == facing and _marker == goal: return
	_foot = foot
	_facing = facing
	_marker = goal
	var edge := Vector2.ONE*(RADIUS-13)/SCALE
	var offset := foot.clamp(Bank.ORIGIN+edge,Bank.END-edge)-foot
	_atlas.position = -(foot+offset.limit_length(edge.x))*SCALE
	_needle.queue_redraw()


func _draw_land() -> void:
	var p := _atlas
	p.draw_rect(Rect2(Bank.ORIGIN*SCALE,Bank.SIZE*SCALE),Color("d1df9c"))
	for i in 55:
		var patch := Bank.ORIGIN*SCALE+Vector2(fmod(i*73.33,502.0),fmod(i*31.7,192.0))
		p.oval(patch.x,patch.y,12+i%17,6+i%10,Color("83bf7854"))
	# 同一套小路曲线只绘制一次。队伍移动时平移整张底图。
	var roads: Array[PackedVector2Array] = []
	for route in Bank.ROUTES:
		var path := PackedVector2Array()
		for at in Trim.Art._curve(route[1]): path.append(at*SCALE)
		roads.append(path)
		p.draw_polyline(path,Color("c69f5b"),5.4,true)
	for path in roads: p.draw_polyline(path,Color("fff0ba"),3.5,true)
	var near := PackedVector2Array()
	var far := PackedVector2Array()
	for y in range(0,int(Bank.SIZE.y)+1,32):
		near.append(Vector2(Bank.bank_x(y),y)*SCALE)
		far.append(Vector2(Bank.east_x(y),y)*SCALE)
	far.reverse()
	near.append_array(far)
	var lake := Bank.LAKE*SCALE
	var radius := Bank.RADII*SCALE
	p.shape(near,Color("65b7bf"),3.5,Trim.IVORY)
	p.oval(lake.x,lake.y,radius.x,radius.y,Color("85cfbd"),2.4,Trim.IVORY)
	p.oval(lake.x,lake.y,radius.x-4,radius.y-4,Color("5db1bd"))
	for i in 22:
		var at := Vector2(115+fmod(21.75*i,42),fmod(i*17.4,192.0))
		if i < 6: at = lake+Vector2(-24+fmod(23.0*i,45),-13+fmod(15.4*i,27))
		p.draw_polyline([at,at+Vector2(2,1),at+Vector2(5,-0.5),at+Vector2(8,0.5)],Color("e5ffebb8"),1.2,true)
	for bridge in [Paths.NORTH,Paths.SOUTH]:
		var r := Rect2(bridge.position*SCALE,bridge.size*SCALE).grow(0.5)
		p.box(r,Color("d99c64"),2,1.3,Trim.COCOA)
		for i in 13:
			var at := r.position+Vector2((i+1)*r.size.x/14,0)
			p.draw_line(at,at+Vector2(0,r.size.y),Color("a96843"),1,true)
		for y in [r.position.y+1.5,r.end.y-1.5]:
			p.line(Vector2(r.position.x,y),Vector2(r.end.x,y),Trim.GILT,1.8)
	for at in [Vector2(-2190,586),Vector2(-910,352),Vector2(-120,1372),Vector2(-2320,2410),
			Vector2(-1582,2820),Vector2(-515,2530),Vector2(261,242),Vector2(283,1162),
			Vector2(906,1860),Vector2(1172,2672),Vector2(2956,1230),Vector2(3780,2221),
			Vector2(4500,955),Vector2(5009,1753),Vector2(4490,2720)]:
		for offset in [Vector2(-6,3),Vector2(3,4),Vector2.ZERO]:
			p.draw_set_transform(at*SCALE+offset)
			p.poly([-4,3,0,-6,4,3],Color("619e68"),0.9,Color("498660"))
			p.poly([-2.8,0,0,-6,0,0],Color("a8cf79"),0)
	p.draw_set_transform(Vector2.ZERO)


func _draw_places() -> void:
	if _spots.is_empty(): return
	var p := _places
	for id in Chart.LANDMARKS:
		if id == "enter" or not _spots.has(id): continue
		var at: Vector2 = _spots[id]*SCALE
		p.draw_set_transform(at)
		match id:
			"mill","bakery","press":
				p.poly([-6,4,-6,-3,6,-3,6,4],Trim.IVORY,1.2,Trim.COCOA)
				p.poly([-8,-2,0,-9,8,-2],Trim.TEAL if id=="press" else Trim.CORAL,1.3,Trim.COCOA)
				p.draw_line(Vector2(-2,0),Vector2(-2,4),Trim.BRASS,2.7)
				if id == "mill": p.jewel(Vector2(6,2),3,Trim.GOLD)
			"willow","orchard":
				p.line(Vector2(0,-4),Vector2(0,4),Trim.BRASS,3)
				p.oval(0,-3,6,5.5,Color("6fa967"),1.5,Color("42664c"))
				p.oval(-2,-5,2.3,1.6,Color("badd77"))
				if id == "orchard":
					for v in [Vector2(2,-5),Vector2(-2,0)]:
						p.draw_circle(v,1.9,Color("ef5849"),true,-1,true)
			"camp":
				p.poly([-8,4,-1,-7,3,-7,9,4],Trim.GOLD,1.2,Trim.COCOA)
				p.poly([-8,4,-1,-7,4,4],Trim.CORAL,1.2,Trim.COCOA)
				p.poly([-5,4,-2,-2,0,4],Trim.COCOA,0)
			"lookout":
				p.oval(0,0,6,6,Trim.TEAL,1.4,Trim.IVORY)
				p.sparkle(0,0,5,Trim.GILT)
			"spring":
				p.curve([0,-8,0,-5,5,-1,5,1,5,8,-5,8,-5,1,-5,-2,0,-6,0,-8],Color("62b9db"),1.4,Trim.TEAL)
				p.oval(-1.6,0,1,2,Trim.IVORY)
			"chime","sluice":
				for x in [-5,5]: p.line(Vector2(x,-4),Vector2(x,4),Trim.COCOA,2)
				p.line(Vector2(-7,-5),Vector2(7,-5),Trim.BRASS,3)
				if id == "chime":
					for j in 3: p.oval(3*j-3,-1+j,1.6,2,[Trim.CORAL,Trim.GOLD,Trim.TEAL][j])
				else:
					for y in [-1,2]: p.line(Vector2(-5,y),Vector2(5,y),Trim.BRASS,2)
			_:
				p.oval(0,0,4,4,Trim.IVORY,1.3,Trim.TEAL)
				p.oval(0,0,2.2,2.2,Trim.SEA)
		if _seen.has(id): p.oval(4,4,2.5,2.5,Trim.TEAL,1.2,Trim.IVORY)
	var boat := _boat*SCALE
	p.draw_set_transform(boat)
	p.line(_spots.enter*SCALE-boat,Vector2(-5,1),Trim.BRASS,3.4)
	p.poly([-11,0,12,0,6,6,-6,6],Color("bc6740"),1.3,Trim.COCOA)
	p.poly([-7,0,-5,-7,4,-7,7,0],Trim.GILT,1.2,Trim.COCOA)
	p.line(Vector2(-1,-3),Vector2(-1,0),Trim.TEAL,3)
	if _seen.has("enter"): p.oval(6,4,2.5,2.5,Trim.TEAL,1.2,Trim.IVORY)
	if _searching:
		for id in Chart.SHOALS:
			if _seen.has(id) or not _spots.has(id): continue
			p.draw_set_transform(_spots[id]*SCALE)
			p.oval(0,0,5,5,Trim.TEAL,1.3,Trim.IVORY)
			p.sparkle(0,0,5,Trim.GILT)
	p.draw_set_transform(Vector2.ZERO)


func _draw_needle() -> void:
	if not _foot.is_finite(): return
	var p := _needle
	var at := _atlas.position+_foot*SCALE
	if _marker.is_finite():
		var goal := _atlas.position+_marker*SCALE
		var pin := goal.limit_length(RADIUS-9)
		p.draw_set_transform(pin)
		p.oval(0,0,7,7,Trim.CORAL,1.7,Trim.COCOA)
		p.sparkle(0,0,6,Trim.IVORY)
		if goal != pin:
			p.draw_set_transform(pin,goal.angle())
			p.poly([6,-4,11,0,6,4],Trim.CORAL,1.2,Trim.COCOA)
	p.draw_set_transform(at,_facing.angle())
	p.oval(0,0,9,9,Color("203a4763"))
	p.poly([12,0,-6,-7,-3,0,-6,7],Trim.IVORY,2.4,Trim.COCOA)
	p.poly([9,0,-4,-5,-2,0,-4,5],Color("e6503a"),0)
	p.draw_set_transform(Vector2.ZERO)


func _draw_rim() -> void:
	var p := _rim
	p.draw_arc(Vector2(0,3),98,0,TAU,96,Trim.SHADOW,12,true)
	for ring in [[96,12,Trim.COCOA],[96,9,Trim.GOLD],[96,6,Trim.SEA if p.hot else Trim.TEAL],[91,1.5,Trim.GILT],[100,1.4,Trim.IVORY]]:
		p.draw_arc(Vector2.ZERO,ring[0],0,TAU,96,ring[2],ring[1],true)
	for i in 32:
		var axis := Vector2.from_angle(TAU*i/32)
		p.draw_line(axis*93,axis*(99 if i%4 == 0 else 96),Trim.GILT,1.5,true)
	for point in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
		p.jewel(point*96,3.1)
	p.oval(0,-94,12,12,Trim.TEAL,1.8,Trim.GILT)
	p.poly([-5,-75,0,-82,5,-75],Trim.CORAL,1.4,Trim.COCOA)
	p.draw_string(get_theme_default_font(),Vector2(-11,-89),"北",HORIZONTAL_ALIGNMENT_CENTER,22,15,Trim.IVORY)


func _draw_toggle() -> void:
	var p := _knob
	p._medal(20)
	if folded:
		p.poly([-10,-7,-3,-10,4,-7,10,-10,10,5,4,8,-3,5,-10,8],Trim.IVORY,1.3,Trim.COCOA)
		for x in [-3,4]: p.draw_line(Vector2(x,-8),Vector2(x,6),Trim.BRASS,1.3,true)
		p.sparkle(1,0,5,Trim.CORAL)
	else:
		p.draw_polyline([Vector2(-8,4),Vector2(0,-4),Vector2(8,4)],Trim.IVORY,3.4,true)
