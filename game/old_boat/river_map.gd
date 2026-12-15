extends Control

## 纸面只标方位。抵达哪座桥、走哪条岔路都由玩家决定。
signal closed
signal selected(id: String,point: Vector2)

const Trim = preload("res://old_boat/story_trim.gd")
const Paths = preload("res://old_boat/footpaths.gd")
const Bank = Paths.Bank
const Trail = preload("res://old_boat/trail_props.gd")
const Props = preload("res://old_boat/props.gd")
const Illustration = preload("res://old_boat/journal_art.gd")
const LANDMARKS := {
	"camp": "松林营地", "spring": "泉眼", "lookout": "观星台",
	"mill": "磨坊", "willow": "老柳树", "enter": "小船",
	"bag": "布包", "box": "木料箱", "picnic": "野餐", "fish": "钓鱼",
	"sluice": "水闸", "net": "芦苇湾", "bakery": "春饼铺",
	"chime": "风铃架", "orchard": "苹果园", "press": "木刻摊",
}
const PAPER := Rect2(58,130,1164,528)
const SHOALS := {"drift":"上游浅滩","rushes":"芦苇丛","bend":"东岸浅滩"}
# 岸边落脚点很近。图标向两侧错开，保留落脚点与图标之间的引线。
const OFFSETS := {
	"enter":(Paths.RIVER_SKIFF-Paths.LANDING)/Bank.SIZE*PAPER.size,
	"bag":Vector2(-50,2),"box":Vector2(-55,0),"picnic":Vector2(-53,0),
	"drift":Vector2(76,-14),"rushes":Vector2(157,30),"bend":Vector2(42,15),
	"sluice":Vector2(-45,10),"net":Vector2(-16,9),"press":Vector2(12,-10),
}

# 只借用手记的画笔，不绘制默认圆扣。
class MapInk extends Trim:
	func _draw() -> void:
		pass


var spots: Dictionary
var _buttons := {}
var _indoor := false
var _pin := MapInk.new()
var _hint: Label
var _count: Label
var _cursor := ""
var _trail := MapInk.new()
var _target := Vector2.INF
var _marked := ""


static func project(point: Vector2) -> Vector2:
	return PAPER.position+(point-Bank.ORIGIN)/Bank.SIZE*PAPER.size


func _ready() -> void:
	hide()
	size = Vector2(1280,800)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var ink := SystemFont.new()
	ink.font_names = PackedStringArray(["STKaiti","KaiTi","Kaiti SC","Microsoft YaHei","Noto Sans CJK SC"])
	ink.font_weight = 700
	var sheet := MapInk.new()
	sheet.draw.connect(_paint.bind(sheet))
	add_child(sheet)
	_trail.draw.connect(_paint_trail)
	add_child(_trail)
	var title := Trim.UI.label(self,"磨坊镇 · 河岸图",Rect2(410,48,460,67),37,Trim.TEAL,false,HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_font_override("font",ink)
	_count = Trim.UI.label(self,"",Rect2(115,57,262,50),20,Trim.TEAL,true)
	Trim.button(self,Rect2(1020,56,178,54),"primary","收起地图",close)
	_hint = Trim.UI.label(self,"",Rect2(340,682,576,58),21,Trim.COCOA,false,HORIZONTAL_ALIGNMENT_CENTER)
	Trim.UI.label(self,"我们在这里",Rect2(124,686,191,50),19,Trim.TEAL)
	Trim.UI.label(self,"来过的地方",Rect2(1060,686,148,50),19,Trim.TEAL)
	for item in [["北桥",Paths.NORTH,-28],["南桥",Paths.SOUTH,30]]:
		var anchor := project(item[1].get_center())+Vector2(-40,item[2]-15)
		var label := Trim.UI.label(self,item[0],Rect2(anchor,Vector2(80,30)),18,Trim.TEAL,false,HORIZONTAL_ALIGNMENT_CENTER)
		label.add_theme_font_override("font",ink)
	_pin.draw.connect(_here.bind(_pin,Vector2.ZERO))
	add_child(_pin)


func open(foot: Vector2, indoor: bool, visited: Dictionary, searching: bool, marked: String, point: Vector2) -> void:
	_indoor = indoor
	var seen := 0
	_cursor = ""
	_marked = marked
	_target = point
	for id in LANDMARKS.keys()+SHOALS.keys():
		if SHOALS.has(id) and (not searching or visited.has(id)):
			if _buttons.has(id): _buttons[id].hide()
			continue
		if not _buttons.has(id): _place(id)
		var b: Button = _buttons[id]
		b.show()
		b.position = project(spots[id])-Vector2(b.size.x*0.5,37)+Vector2(OFFSETS.get(id,Vector2.ZERO))
		b.disabled = indoor
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW if indoor else Control.CURSOR_POINTING_HAND
		var tag: Trim = b.get_node("Tag")
		tag.active = visited.has(id)
		if tag.active and LANDMARKS.has(id): seen += 1
		_hover(id,false)
	_count.text = "沿途足迹   %d / %d" % [seen,LANDMARKS.size()]
	_pin.position = project(spots["enter"] if indoor else foot)
	_pin.move_to_front()
	_trail.queue_redraw()
	show()


func _paint_trail() -> void:
	if _target.is_finite():
		var mark := project(_target)
		_trail.draw_circle(mark,36,Color("ed8a2e77"),true,-1,true)
		_trail.draw_arc(mark,37,0,TAU,50,Trim.BRASS,4,true)
		_trail.draw_arc(mark,37,0,TAU,50,Trim.GILT,2,true)
		if _marked == "pin": _trail.sparkle(mark.x,mark.y,17,Trim.CORAL)
	for id in OFFSETS:
		if not _buttons.has(id) or not _buttons[id].visible: continue
		var at := project(spots[id])
		if id == "enter":
			# 岸边只有一块搭到船尾的短木板，南北两座桥才横跨整条河。
			_trail.draw_set_transform(at,-0.08)
			_trail.box(Rect2(0,-3.5,19,7),Color("e4ac67"),1,1.1,Trim.COCOA)
			for x in [4,9,14]:
				_trail.draw_line(Vector2(x,-3),Vector2(x,3),Trim.BRASS,1,true)
			_trail.draw_set_transform(Vector2.ZERO)
		else:
			_trail.line(at,at+OFFSETS[id],Trim.BRASS,1.8)
		_trail.oval(at.x,at.y,3,3,Trim.IVORY,1.3,Trim.BRASS)


func _gui_input(event: InputEvent) -> void:
	if _indoor or not event is InputEventMouseButton: return
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and PAPER.has_point(event.position):
		accept_event()
		var p: Vector2 = Bank.ORIGIN+(event.position-PAPER.position)/PAPER.size*Bank.SIZE
		close()
		selected.emit("pin",p)


func key(code: Key) -> void:
	if code in [KEY_ESCAPE,KEY_TAB]:
		close()
		return
	if _indoor: return
	if code in [KEY_DELETE,KEY_BACKSPACE]:
		close()
		selected.emit("",Vector2.INF)
		return
	if code in [KEY_E,KEY_SPACE,KEY_ENTER] and not _cursor.is_empty():
		_select(_cursor)
		return
	var dirs := {KEY_A:Vector2.LEFT,KEY_LEFT:Vector2.LEFT,KEY_D:Vector2.RIGHT,KEY_RIGHT:Vector2.RIGHT,
		KEY_W:Vector2.UP,KEY_UP:Vector2.UP,KEY_S:Vector2.DOWN,KEY_DOWN:Vector2.DOWN}
	if not dirs.has(code): return
	var from := _pin.position if _cursor.is_empty() else _center(_cursor)
	var best := ""
	var cost := INF
	for id in _buttons:
		if not _buttons[id].visible or id == _cursor: continue
		var d := _center(id)-from
		var along := d.dot(dirs[code])
		if along <= 0: continue
		var score := d.length_squared()/along
		if score < cost:
			best = id
			cost = score
	if best != "": _hover(best,true)


func _center(id: String) -> Vector2:
	var b: Button = _buttons[id]
	return b.position+b.size*0.5


func close() -> void:
	if not visible: return
	hide()
	closed.emit()


func _select(id: String) -> void:
	if _indoor or not visible: return
	close()
	selected.emit(id,spots[id])


func _place(id: String) -> void:
	var b := Button.new()
	_buttons[id] = b
	b.name = id
	var title: String = LANDMARKS.get(id,SHOALS.get(id))
	b.size = Vector2(20+18*title.length(),75)
	b.focus_mode = Control.FOCUS_NONE
	b.accessibility_name = "标记"+title
	for state in ["normal","pressed","hover","disabled"]:
		b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	b.pressed.connect(_select.bind(id))
	b.mouse_entered.connect(_hover.bind(id,true))
	b.mouse_exited.connect(_hover.bind(id,false))
	add_child(b)
	var tag := MapInk.new()
	tag.name = "Tag"
	tag.position = Vector2(b.size.x/2,37)
	tag.draw.connect(_tag.bind(tag,id,b.size.x))
	b.add_child(tag)
	match id:
		"enter": _miniature(tag,Illustration.new("boat"),0.17,-3)
		"willow": _miniature(tag,Trail.new("tree"),0.16,8)
		"picnic": _miniature(tag,Trail.new("picnic"),0.28,-6)
		"box": _miniature(tag,Trail.new("basket"),0.44,7)
		"bag": _miniature(tag,Props.new("bag"),0.36,-9)
		"fish": _miniature(tag,Trail.new("rod"),0.39,5,-8)
	var label := Trim.UI.label(b,title,Rect2(0,45,b.size.x,29),17,Trim.COCOA,true,HORIZONTAL_ALIGNMENT_CENTER)
	label.name = "Caption"


func _miniature(tag: Trim,art: Node2D,factor: float,y: float,x := 0.0) -> void:
	art.position = Vector2(x,y)
	art.scale = Vector2.ONE*factor
	tag.add_child(art)


func _hover(id: String, over: bool) -> void:
	if over and not _indoor:
		if _cursor != "" and _cursor != id: _hover(_cursor,false)
		_cursor = id
	elif id == _cursor:
		_cursor = ""
	var b: Button = _buttons[id]
	var tag: Trim = b.get_node("Tag")
	tag.hot = over and not _indoor
	tag.queue_redraw()
	b.get_node("Caption").add_theme_color_override("font_color",Trim.IVORY if tag.hot else Trim.COCOA)
	if _indoor: _hint.text = "大家还在船上，下船后再做标记吧。"
	elif over: _hint.text = "E  取消标记" if id == _marked else "E  "+b.accessibility_name
	elif _cursor.is_empty():
		_hint.text = "选择新位置，或按 Delete 清除标记。" if _target.is_finite() else "点击地图做标记，或用方向键选择、E 标记。"


func _here(p: Trim,at: Vector2) -> void:
	p.draw_circle(at,15,Color("ba453344"),true,-1,true)
	p.draw_circle(at,10,Trim.COCOA,true,-1,true)
	p.draw_circle(at,9,Trim.IVORY,true,-1,true)
	p.draw_circle(at,6,Color("e64a37"),true,-1,true)
	p.draw_circle(at-Vector2(1.5,2),1.8,Trim.IVORY,true,-1,true)


func _footprint(p: Trim,at: Vector2) -> void:
	p.draw_set_transform(at,-0.26)
	p.oval(0,0,11,11,Trim.TEAL,1.5,Trim.IVORY)
	p.oval(0,3,5,3.7,Trim.IVORY)
	for i in [-1,0,1]: p.oval(i*4.8,-4.4+absf(i)*1.8,1.8,2.4,Trim.IVORY)
	p.draw_set_transform(Vector2.ZERO)


func _paint(p: Trim) -> void:
	p.draw_rect(Rect2(Vector2.ZERO,size),Color("171930bd"))
	p.box(Rect2(33,42,1214,734),Trim.SHADOW,38)
	p.box(Rect2(31,27,1218,738),Trim.TEAL,34,3,Trim.COCOA)
	p.box(Rect2(38,34,1204,724),Trim.IVORY,29,3,Trim.GOLD)
	for x in [55,1225]:
		for y in [52,740]: p.jewel(Vector2(x,y),7)
	for x in [469,811]: p.sparkle(x,82,12)
	for x in [322,844]: p.draw_dashed_line(Vector2(x,82),Vector2(x+114,82),Color("d5a464"),1.6,6)
	p.box(PAPER.grow(6),Trim.GILT,7,2,Trim.BRASS)
	p.draw_rect(PAPER,Color("ecedbd"))
	for meadow in [[235,367,167,228],[411,535,194,113],[1119,473,94,153],[954,251,125,99]]:
		p.oval(meadow[0],meadow[1],meadow[2],meadow[3],Color("a3c78454"))
	for i in 400:
		var v := Vector2(72+fmod(89.7*i,1138),144+fmod(37.6*i+0.239*i*i,500))
		p.line(v,v+Vector2(3,-2),Color("83a66c5c"),1.8)
		if i%6 == 0: p.oval(v.x-4,v.y-3,2,2,Trim.IVORY)
	_roads(p)
	_water(p)
	for bridge in [Paths.NORTH,Paths.SOUTH]:
		_bridge(p,project(bridge.get_center()),roundi(bridge.size.x*PAPER.size.x/Bank.SIZE.x))
	for grove in [[120,200],[267,219],[340,288],[401,399],[353,569],[128,552],
			[422,200],[532,574],[575,494],[941,361],[983,580],[1140,607],[1154,375]]:
		for i in 5:
			var pos := Vector2(grove[0]+(i-2)*17,grove[1]+sin(7*i+grove[0])*18)
			_tree(p,pos,0.6+fmod(i*0.41,0.58))
	p.draw_set_transform(Vector2.ZERO)
	p.draw_rect(PAPER,Color("ad804e"),false,1.8)
	_here(p,Vector2(97,711))
	_footprint(p,Vector2(1034,711))
	_footprint(p,Vector2(87,82))


func _roads(p: Trim) -> void:
	var roads: Array[PackedVector2Array] = []
	for route in Bank.ROUTES:
		var points := PackedVector2Array()
		for v in Trim.Art._curve(route[1]):
			points.append(project(v).clamp(PAPER.position+Vector2.ONE*5,PAPER.end-Vector2.ONE*5))
		roads.append(points)
		p.draw_polyline(points,Color("ddb67c"),10,true)
	for points in roads: p.draw_polyline(points,Color("ffe5aa"),7,true)


func _water(p: Trim) -> void:
	var lake := project(Bank.LAKE)
	var radius := Bank.RADII*PAPER.size/Bank.SIZE
	var river := PackedVector2Array()
	var east := PackedVector2Array()
	for i in 97:
		var y := Bank.SIZE.y*i/96.0
		river.append(project(Vector2(Bank.bank_x(y),y)))
		east.append(project(Vector2(Bank.east_x(y),y)))
	for weight in [13,8,4]:
		var ink: Color = {13:Color("d7c182"),8:Trim.IVORY,4:Color("a1e2c7")}[weight]
		p.oval(lake.x,lake.y,radius.x,radius.y,Color("7bc8c6"),weight,ink)
		p.draw_polyline(river,ink,weight,true)
		p.draw_polyline(east,ink,weight,true)
	east.reverse()
	river.append_array(east)
	p.shape(river,Color("82cebd"),0)
	p.oval(lake.x,lake.y,radius.x-9,radius.y-8,Color("6baec7"))
	for i in 56:
		var x := 694+fmod(i*43.5,93)
		var y := 145+fmod(i*27.8,501)
		if i < 11:
			x = lake.x-58+fmod(i*35.2,93)
			y = lake.y-41+fmod(i*43.7,81)
		p.arc_line([x,y,x+8,y+5,x+17,y-5,x+26,y],Color("e1ffdcac"),1.8)


func _bridge(p: Trim,at: Vector2,width: int) -> void:
	p.draw_set_transform(at,0)
	var side := width*0.5
	p.box(Rect2(-side,-8,width,20),Color("e2a864"),3,2,Trim.COCOA)
	for x in range(8,width,9): p.line(Vector2(x-side,-7),Vector2(x-side,10),Trim.BRASS,1.2)
	for y in [-9,10]:
		p.line(Vector2(-side,y),Vector2(side,y),Trim.COCOA,4)
		p.line(Vector2(-side,y),Vector2(side,y-1),Trim.GOLD,2)
		for x in [-side,side]: p.oval(x,y,4,4,Trim.GILT,1.7,Trim.BRASS)
	p.draw_set_transform(Vector2.ZERO)


func _tree(p: Trim,at: Vector2,factor: float) -> void:
	p.draw_set_transform(at,0,Vector2.ONE*factor)
	p.oval(1,1,14,4,Color("729a6f54"))
	p.line(Vector2.ZERO,Vector2(0,-11),Color("a2794e"),5)
	p.poly([-11,-7,-5,-16,-8,-16,0,-32,8,-16,5,-16,11,-7],Color("84b780"),1.4,Color("4a8564"))
	p.poly([0,-30,7,-17,4,-17,10,-8,0,-8],Color("619f77"),0)
	p.line(Vector2(-4,-17),Vector2(-1,-24),Color("bfdb8a"),2)


func _tag(p: Trim,id: String,width: float) -> void:
	if p.hot: p.oval(0,-7,34,27,Color("fff9c4da"),2,Trim.GOLD)
	p.oval(0,4,24,6,Color("79553341"))
	p.box(Rect2(-width/2,10,width,29),Color("543f2a46"),13)
	p.box(Rect2(-width/2,8,width,29),Trim.TEAL if p.hot else Trim.IVORY,13,2,Trim.GOLD if p.hot else Color("c28a50"))
	if p.active: _footprint(p,Vector2(-width/2+2,-20))
	match id:
		"drift","rushes","bend":
			p.oval(0,-6,18,9,Trim.SEA,2,Trim.IVORY)
			p.sparkle(0,-15,15,Trim.GOLD)
			p.sparkle(0,-15,9,Trim.IVORY)
		"camp":
			p.poly([-22,5,-5,-28,12,-27,27,4,9,6],Trim.GOLD,2)
			p.poly([-22,5,-5,-28,9,5],Trim.CORAL,2)
			p.poly([-13,4,-6,-12,0,4],Trim.COCOA,0)
			p.line(Vector2(-5,-27),Vector2(-5,-39),Trim.COCOA)
			p.poly([-5,-39,9,-35,-5,-31],Trim.CORAL,1.4)
		"spring":
			p.oval(0,-1,22,7,Trim.SEA,2,Trim.TEAL)
			p.oval(0,-1,15,3,Trim.JADE,1.5,Trim.IVORY)
			p.curve([0,-34,1,-25,12,-18,10,-12,8,0,-9,0,-10,-12,-12,-18,-2,-24,0,-34],Color("6cbfdf"),2,Trim.TEAL)
			p.arc_line([-6,-12,-7,-14,-5,-17,-4,-18],Trim.IVORY,3)
		"lookout":
			for x in [-14,0,14]: p.line(Vector2(x,4),Vector2(0,-13),Trim.COCOA,3)
			p.poly([-18,-14,13,-31,19,-19,-15,-6],Trim.GOLD,2)
			p.line(Vector2(13,-31),Vector2(19,-19),Trim.TEAL,6)
			p.line(Vector2(-18,-14),Vector2(-15,-6),Trim.TEAL,5)
			p.sparkle(24,-33,7)
		"mill","bakery","press":
			p.box(Rect2(-19,-19,38,25),Trim.GILT,2,2)
			p.box(Rect2(-14,-12,11,17),Trim.BRASS,2,2)
			p.box(Rect2(2,-11,12,10),Trim.TEAL,2,2)
			p.poly([-24,-17,-14,-32,14,-32,24,-17],Trim.SEA if id=="press" else Trim.CORAL)
			for x in [-12,-4,4,12]: p.line(Vector2(x*0.77,-29),Vector2(x,-20),Trim.GILT,3)
			if id=="mill":
				p.oval(13,-6,13,13,Trim.GOLD,2,Trim.COCOA)
				for i in 8: p.line(Vector2(13,-6),Vector2(13,-6)+Vector2.from_angle(i*PI/4)*12,Trim.BRASS)
				p.oval(13,-6,4,4,Trim.GILT,1.5,Trim.COCOA)
			elif id=="bakery":
				p.oval(0,-24,12,8,Trim.GOLD,2,Trim.COCOA)
				for x in [-5,0,5]: p.line(Vector2(x,-27),Vector2(x+2,-24),Trim.IVORY)
			else:
				p.box(Rect2(-1,-8,26,14),Color("d69958"),2,2)
				p.sparkle(12,-1,6,Trim.IVORY)
		"sluice","chime":
			for x in [-19,19]: p.box(Rect2(x-3,-25,6,31),Trim.GOLD,2,2)
			p.box(Rect2(-26,-28,52,7),Trim.GOLD,2,2)
			if id=="chime":
				for i in 3:
					var x := (i-1)*11
					p.line(Vector2(x,-21),Vector2(x,1),Trim.BRASS,1.5)
					p.oval(x,-12,5,6,[Trim.CORAL,Trim.GOLD,Trim.SEA][i],1.5,Trim.COCOA)
					p.line(Vector2(x,-3),Vector2(x+2,3),Trim.CORAL,3)
			else:
				for y in [-21,-15,-9]: p.box(Rect2(-16,y,32,6),Color("c8824c"),0,1)
				for x in [-12,0,12]: p.arc_line([x,-2,x+2,0,x+2,3,x,5],Trim.SEA,4)
		"net":
			p.oval(0,1,24,6,Trim.SEA,1.5,Trim.TEAL)
			for i in 5:
				var tip := Vector2((i-2)*9,-26+sin(i*5)*6)
				p.line(Vector2(tip.x*0.5,0),tip,Color("597541"),2)
				p.line(tip*0.68,tip,Trim.BRASS,6)
				p.line(tip*0.70,tip,Trim.GOLD,3)
		"orchard":
			p.line(Vector2(0,-16),Vector2.ZERO,Trim.COCOA,8)
			for x in [-11,11,0]: p.oval(x,-24+absf(x)*0.8,14,14,Color("8bb75f"),1.7,Color("486342"))
			for pt in [Vector2(-13,-15),Vector2(12,-21),Vector2(-3,-29),Vector2(4,-10)]:
				p.oval(pt.x,pt.y,4,4,Trim.CORAL,1.4,Trim.COCOA)
				p.oval(pt.x-1,pt.y-1,1,1,Trim.IVORY)
