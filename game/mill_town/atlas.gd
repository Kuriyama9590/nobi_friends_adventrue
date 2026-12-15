extends Control

## 同一张北向街图。小图裁切脚下街区，大图可以逐点翻看、标记，不发移动指令。
const Plan = preload("res://mill_town/plan.gd")
const PAPER := Color("fcf2d3")
const DARK := Color("1b424b")
const INK := Color("25434a")
const HONEY := Color("ffd171")
const FIELD := Rect2(58,98,842,636.18)
const LEGEND := Rect2(928,107,316,619)
const DYES := {"入":Color("367388"),"门":Color("5b7d45"),"近":Color("b45932"),"物":Color("a04155")}
const KEY_NAMES := ["可以进屋","近看互动","敲门拜访","野外小物","沿河发现","你在这里"]
signal marked(id: String)
signal dismissed
var plan: Plan
var flags := {}
var foot := Vector2.ZERO
var marker := ""
var selected := ""
var full := false
var page := 0
var seen := {}
var ids := []
var dots := {}
var woods:=PackedVector2Array()
var _button := Rect2(947,659,279,53)
var _previous := Rect2(947,590,75,45)
var _next := Rect2(1151,590,75,45)


func _ready() -> void:
	size = Vector2(1280,800) if full else Vector2(216,175)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true
	if not full: tooltip_text = "打开磨坊镇全图 · Tab"


func refresh(p: Vector2,goal: String) -> void:
	foot = p
	marker = goal
	ids = plan.available(flags)
	if full:
		selected = goal if goal in ids else "05"
		page = maxi(0,ids.find(selected))/10
	queue_redraw()


func _label(t: String,p: Vector2,px: int,c: Color,width: float,align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string(get_theme_default_font(),p,t,align,width,px,c)


func _box(r: Rect2,c: Color,radius := 9) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	draw_style_box(s,r)


func _forest(anchor: Vector2,scale_px: float) -> void:
	var bounds:=FIELD.grow(-7) if full else Rect2(Vector2.ZERO,size)
	for at in woods:
		var p:=anchor+at*scale_px
		if not bounds.has_point(p): continue
		var r:=4.0 if full else 6.0
		draw_circle(p+Vector2(1,2),r,Color("73945570"))
		draw_colored_polygon(PackedVector2Array([p+Vector2(-r,r*.6),p+Vector2(0,-r*1.55),p+Vector2(r,r*.6)]),Color("527e5dc7"))


func _bridge(r: Rect2) -> void:
	var horizontal:=r.size.x>r.size.y
	var across:=Vector2(r.size.x,0) if horizontal else Vector2(0,r.size.y)
	var along:=r.size-across
	draw_rect(r.grow(1),Color("805538"))
	draw_rect(r,Color("cb9356"))
	var n:=maxi(2,roundi(across.length()/(7 if full else 13)))
	for i in range(1,n):
		var p:=r.position+across*i/n
		draw_line(p,p+along,Color("935c3aaa"),1.0)
	draw_line(r.position,r.position+across,Color("ffe09a"),2)
	draw_line(r.end-across,r.end,Color("905837"),2)


func _symbol(pos: Vector2,dye: Color,r: float) -> void:
	draw_circle(pos,r+1.3,INK,true,-1,true)
	draw_circle(pos,r,dye,true,-1,true)
	draw_circle(pos+Vector2(-r*.28,-r*.3),r*.26,Color("fff8e8c0"))


func _key() -> void:
	var colors:=[DYES["入"],DYES["近"],DYES["门"],DYES["物"],HONEY,Color("be3731")]
	for i in KEY_NAMES.size():
		var x:=77+i*139
		if i<3: _box(Rect2(x,749,16,13),colors[i],3)
		else: _symbol(Vector2(x+8,756),colors[i],5)
		_label(KEY_NAMES[i],Vector2(x+25,762),16,INK,110,HORIZONTAL_ALIGNMENT_LEFT)


func _draw() -> void:
	if not plan: return
	var scale_px := FIELD.size.x/Plan.EXTENT.x if full else 0.069
	var anchor := FIELD.position if full else size/2-foot*scale_px
	if full:
		draw_rect(Rect2(Vector2.ZERO,size),Color("102936df"))
		_box(Rect2(26,22,1228,756),PAPER,24)
		draw_rect(FIELD,Color("b1c996"))
	else:
		draw_rect(Rect2(Vector2.ZERO,size),Color("a4c286"))
	_forest(anchor,scale_px)
	for layer in 2:
		var routes:=plan.waters if layer==0 else plan.roads
		var lines: Array[PackedVector2Array]=[]
		for path in routes:
			var line := PackedVector2Array()
			for point in path.points:
				var v: Vector2=anchor+point*scale_px
				if full and layer==0 and not FIELD.grow_individual(12,26,14,19).has_point(v): continue
				line.append(v)
			draw_polyline(line,Color("62927e") if layer==0 else Color("cbaf78"),path.width*scale_px+3,true)
			lines.append(line)
		for i in lines.size():
			var width: float=routes[i].width*scale_px
			draw_polyline(lines[i],Color("6bbcc0") if layer==0 else Color("ffedbc"),width,true)
			if layer==0: draw_polyline(lines[i],Color("539fac"),width*.65,true)
	if full:
		draw_rect(Rect2(45,30,874,68),PAPER)
		draw_rect(Rect2(45,FIELD.end.y,874,43),PAPER)
		draw_rect(Rect2(900,98,21,636),PAPER)
		draw_rect(FIELD.grow(3),Color("ad8545"),false,1.6)
		_label("磨坊镇",Vector2(58,73),32,INK,155,HORIZONTAL_ALIGNMENT_LEFT)
		draw_line(Vector2(176,48),Vector2(176,74),Color("ad8545"),2)
		_label("街巷与河岸",Vector2(201,70),21,INK,220,HORIZONTAL_ALIGNMENT_LEFT)
		var bar:=Vector2(665,65)
		for i in 2: draw_rect(Rect2(bar+Vector2(i*10*Plan.M*scale_px,0),Vector2(10*Plan.M*scale_px,4)),INK if i==0 else Color("ad8545"))
		_label("20 米",Vector2(763,74),17,INK,55)
		_label("北",Vector2(845,72),21,INK,25)
		draw_colored_polygon(PackedVector2Array([Vector2(875,74),Vector2(885,41),Vector2(895,74),Vector2(885,65)]),INK)
		draw_colored_polygon(PackedVector2Array([Vector2(885,41),Vector2(895,74),Vector2(885,65)]),Color("bc653d"))
		_label("关闭   Esc",Vector2(1100,72),21,INK,125)
	for b in plan.bridges: _bridge(Rect2(anchor+b.position*scale_px,b.size*scale_px))
	dots.clear()
	for id in ids:
		var pos := anchor+plan.stop(id)*scale_px
		if plan.places.has(id):
			var s: Dictionary = plan.places[id]
			var r := Rect2(anchor+s.rect.position*scale_px,s.rect.size*scale_px)
			pos = r.get_center()
			var dye: Color = DYES[s.kind]
			if not full and not Rect2(Vector2.ZERO,size).grow(8).intersects(r): continue
			if s.kind == "物": _symbol(pos,dye,5)
			else:
				_box(Rect2(r.position+Vector2(1,2),r.size).grow(1),Color("38554580"),4)
				_box(r.grow(1.2),PAPER,4)
				_box(r,dye,3)
				draw_line(r.position+Vector2(3,2),Vector2(r.end.x-3,r.position.y+2),dye.lightened(.35),2)
				draw_line(r.end-Vector2(3,2),Vector2(r.position.x+3,r.end.y-2),dye.darkened(.24),2)
				if full:
					var px:=12 if r.size.x<23 or r.size.y<19 else 13 if id.begins_with("H") else 15
					_label(id,Vector2(r.position.x,pos.y+px*.34),px,PAPER,r.size.x)
			if s.kind!="物":
				draw_circle(anchor+s.door*scale_px,3.6,INK)
				draw_circle(anchor+s.door*scale_px,2.3,HONEY if seen.has(id) else PAPER)
		else:
			_symbol(pos,HONEY,5)
		dots[id]=pos
		if full and id == selected:
			draw_arc(pos,18,0,TAU,48,INK,5,true)
			draw_arc(pos,18,0,TAU,48,HONEY,2.8,true)
	if marker in ids:
		var pin := anchor+plan.stop(marker)*scale_px
		if not full: pin = pin.clamp(Vector2(10,10),size-Vector2(10,10))
		draw_circle(pin,9,INK)
		draw_circle(pin,6,HONEY)
	var here := anchor+foot*scale_px
	draw_circle(here,8,Color("fff7df"))
	draw_circle(here,5.5,Color("be3731"))
	if not full:
		draw_rect(Rect2(Vector2.ZERO,size),DARK,false,7)
		draw_rect(Rect2(Vector2(5,5),size-Vector2(10,10)),HONEY,false,2)
		_box(Rect2(162,10,43,28),DARK)
		_label("北",Vector2(162,31),16,PAPER,43)
		return
	_key()
	_box(LEGEND,DARK,18)
	for i in 10:
		var idx := i+page*10
		if idx >= ids.size(): break
		var id: String=ids[idx]
		var y := 122+i*46
		if id == selected: _box(Rect2(941,y,289,41),Color("397477"))
		var caption := (id+"   " if plan.places.has(id) else "·   ")+plan.title(id)
		_label(caption,Vector2(953,y+28),19,HONEY if id == selected else PAPER,226,HORIZONTAL_ALIGNMENT_LEFT)
		_label("%d 米"%roundi(plan.stop(id).distance_to(foot)/Plan.M),Vector2(1136,y+27),16,PAPER,81,HORIZONTAL_ALIGNMENT_RIGHT)
	_label("上页",_previous.position+Vector2(0,31),18,PAPER,75)
	_label("%d  /  %d"%[page+1,ceili(ids.size()/10.0)],Vector2(1035,621),20,HONEY,106)
	_label("下页",_next.position+Vector2(0,31),18,PAPER,75)
	_box(_button,HONEY,18)
	_label("标记  "+plan.title(selected),Vector2(947,693),21,DARK,279)


func key(code: Key) -> void:
	if code in [KEY_ESCAPE,KEY_TAB]: dismissed.emit()
	elif code in [KEY_ENTER,KEY_SPACE,KEY_E]: marked.emit(selected)
	elif code in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:
		var by := int(code==KEY_DOWN)-int(code==KEY_UP)+10*(int(code==KEY_RIGHT)-int(code==KEY_LEFT))
		var index := posmod(ids.find(selected)+by,ids.size())
		selected = ids[index]
		page = index/10
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed: return
	accept_event()
	if not full or event.button_index==MOUSE_BUTTON_RIGHT:
		dismissed.emit()
		return
	var p: Vector2 = event.position
	if p.x>1100 and p.y<93:
		dismissed.emit()
	elif _button.has_point(p):
		marked.emit(selected)
	elif _previous.has_point(p) or _next.has_point(p) or event.button_index in [4,5]:
		page = posmod(page+(-1 if _previous.has_point(p) or event.button_index==4 else 1),ceili(ids.size()/10.0))
		selected = ids[page*10]
	elif p.x>938 and p.y>=122 and p.y<582:
		var i := page*10+floori((p.y-122)/46)
		if i<ids.size(): selected = ids[i]
	elif FIELD.has_point(p):
		var best := 38.0
		for id in dots:
			var d := p.distance_to(dots[id])
			if d<best:
				best=d
				selected=id
		page = maxi(0,ids.find(selected))/10
	queue_redraw()
