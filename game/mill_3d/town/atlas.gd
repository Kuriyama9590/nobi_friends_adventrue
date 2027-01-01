extends Control

## 同一张北向街图。小图裁切脚下街区，大图可以逐点翻看、标记，不发移动指令。
const Plan = preload("res://mill_3d/town/plan.gd")
const Etch = preload("res://mill_3d/town/etching.gd")
const Warm=preload("res://snow_street/ui/warm_ui.gd")
const PAPER := Warm.PAPER_SOLID
const DARK := Etch.DEEP
const INK := Color("253e40")
const HONEY := Etch.GLEAM
const FIELD := Rect2(58,98,842,636.18)
const LEGEND := Rect2(928,107,316,619)
const DYES := {"入":Color("285e71"),"门":Color("4b6949"),"近":Color("9f522e"),"物":Color("983e54")}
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
var _seen_hash := 0
var _routes := []
var _button := Rect2(947,659,279,53)
var _previous := Rect2(947,590,75,45)
var _next := Rect2(1151,590,75,45)


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	size = Vector2(1280,800) if full else Vector2(216,175)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true
	if not full: tooltip_text = "打开磨坊镇全图 · Tab"


func refresh(p: Vector2,goal: String) -> void:
	var available := plan.available(flags)
	var visits := seen.hash()
	# 脚下位置按每次传入的原值更新。即使没走动，标记、访客记录或寻珠进度变化也要重画。
	if not full and foot==p and marker==goal and ids==available and _seen_hash==visits: return
	foot = p
	marker = goal
	ids = available
	_seen_hash = visits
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
		draw_circle(p+Vector2(1,2),r,Color("7d834347"),true,-1,true)
		draw_line(p,p+Vector2(0,r),Color("61552a"),1.2)
		for y in [0.,-.55]:
			var q := p+Vector2(0,r*y)
			draw_polygon([q+Vector2(-r,r*.6),q+Vector2(0,-r*1.1),q+Vector2(r,r*.6)],
				[Color("5c8149dc"),Color("527959ed"),Color("285345e1")])


func _roof(r: Rect2,dye: Color) -> void:
	# 对折的墨面和中央屋脊比纯色点更容易同道路、门前落脚点区分。
	_box(Rect2(r.position+Vector2(1,2),r.size).grow(1),Color("38554580"),3)
	_box(r.grow(1.3),PAPER,3)
	_box(r,dye.darkened(.16),2)
	var mid := r.get_center()
	var inset := minf(r.size.x,r.size.y)*.27
	var a := Vector2(r.position.x+inset,mid.y)
	var b := Vector2(r.end.x-inset,mid.y)
	var upper := Vector2(r.end.x,r.position.y)
	var lower := Vector2(r.position.x,r.end.y)
	draw_polygon([r.position,upper,b,a],[dye.lightened(.21),dye.lightened(.09),dye,dye])
	draw_colored_polygon([r.position,a,lower],dye.lightened(.06))
	draw_colored_polygon([upper,r.end,b],dye.darkened(.27))
	if not full:
		draw_line(a,b,Color("fbe3b785"),1.4,true)
		for p in [r.position,lower,upper,r.end]:
			draw_line(p,a if p.x<mid.x else b,Color("482c2573"),1.,true)


func _sheet() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("071722e6"))
	Etch.plate(self,Rect2(26,22,1228,756),Etch.VELLUM,18.)
	Etch.plate(self,Rect2(49,89,860,654),Etch.ENAMEL,6.)


func _paper_margin() -> void:
	# 河口越过边缘时局部补画纸张，材质位置和明暗都沿用整张纸的纹理坐标。
	for r in [Rect2(47,52,869,40),Rect2(47,739,869,32),Rect2(900,91,19,648)]:
		var dye := PackedColorArray()
		var pts := PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)])
		var uv := PackedVector2Array()
		for pt in pts:
			var t := (pt.y-24.)/376.
			var i := 0 if t<1. else 1
			dye.append(Etch.VELLUM[i].lerp(Etch.VELLUM[i+1],t-i)*Color(1.12,1.12,1.12))
			uv.append(pt/128.)
		draw_polygon(pts,dye,uv,Etch._fibres())
	draw_rect(FIELD.grow(3),DARK,false,5.)
	draw_rect(FIELD.grow(5),Etch.BRASS,false,1.5)
	for x in [54.,904.]:
		for y in [94.,738.]:
			draw_circle(Vector2(x,y),5.,DARK,true,-1,true)
			Etch.glint(self,Vector2(x,y),5.)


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


func _prepare_routes(scale_px: float) -> void:
	# 地图比例固定，移动时只挪动纸面原点，不再逐个投影河道采样点。
	var mouth := FIELD.grow_individual(12,26,14,19)
	for layer in 2:
		var paths := []
		var routes := plan.waters if layer==0 else plan.roads
		for path in routes:
			var line := PackedVector2Array()
			var bounds := Rect2(path.points[0]*scale_px,Vector2.ZERO)
			for point in path.points:
				var v: Vector2 = point*scale_px
				if full and layer==0 and not mouth.has_point(v+FIELD.position): continue
				line.append(v)
				bounds=bounds.expand(v)
			var width: float = path.width*scale_px
			paths.append({"points":line,"width":width,"bounds":bounds.grow(width+4)})
		_routes.append(paths)


func _draw_routes(anchor: Vector2,scale_px: float) -> void:
	if _routes.is_empty(): _prepare_routes(scale_px)
	var window := Rect2(-anchor,size)
	draw_set_transform(anchor)
	for layer in 2:
		# 先把相交的外缘连成一片，再铺路面、水面，保持岔路处没有接缝。
		var visible_paths := []
		for path in _routes[layer]:
			if not full and not window.intersects(path.bounds): continue
			draw_polyline(path.points,Color("5a7f77") if layer==0 else Color("b2956a"),path.width+3,true)
			visible_paths.append(path)
		for path in visible_paths:
			draw_polyline(path.points,Color("9cc4b5") if layer==0 else Color("f8e7b7"),path.width,true)
			if layer==0: draw_polyline(path.points,Color("649fa3"),path.width*.74,true)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if not plan: return
	var scale_px := FIELD.size.x/Plan.EXTENT.x if full else 0.069
	var anchor := FIELD.position if full else size/2-foot*scale_px
	if full: _sheet()
	var map_area := FIELD if full else Rect2(Vector2.ZERO,size)
	draw_rect(map_area,Color("bbbf91"))
	# 淡淡的测绘方格，间距二十米。缩略图与街图共用同一原点。
	var pitch:=20.*Plan.M*scale_px
	for i in range(-1,12):
		var x := anchor.x+pitch*i
		var y := anchor.y+pitch*i
		if x>map_area.position.x and x<map_area.end.x:
			draw_line(Vector2(x,map_area.position.y),Vector2(x,map_area.end.y),Color("524f3726"),1.)
		if y>map_area.position.y and y<map_area.end.y:
			draw_line(Vector2(map_area.position.x,y),Vector2(map_area.end.x,y),Color("524f3726"),1.)
	_forest(anchor,scale_px)
	_draw_routes(anchor,scale_px)
	Etch.grain(self,map_area,map_area.position-anchor)
	if full:
		_paper_margin()
		draw_string(get_theme_font("bold","Label"),Vector2(58,73),"磨坊镇",HORIZONTAL_ALIGNMENT_LEFT,155,31,INK)
		draw_line(Vector2(176,48),Vector2(176,74),Color("ad8545"),2)
		_label("街巷与河岸",Vector2(201,70),21,INK,220,HORIZONTAL_ALIGNMENT_LEFT)
		var bar:=Vector2(665,65)
		for i in 2: draw_rect(Rect2(bar+Vector2(i*10*Plan.M*scale_px,0),Vector2(10*Plan.M*scale_px,4)),INK if i==0 else Color("ad8545"))
		_label("20 米",Vector2(763,74),17,INK,55)
		_label("北",Vector2(833,71),19,INK,25)
		Etch.compass(self,Vector2(888,62),21.)
		Etch.plate(self,Rect2(1100,41,127,44))
		_label("关闭   Esc",Vector2(1100,70),18,PAPER,127)
	var padded := map_area.grow(8)
	for b in plan.bridges:
		var bridge := Rect2(anchor+b.position*scale_px,b.size*scale_px)
		if full or padded.intersects(bridge): _bridge(bridge)
	dots.clear()
	for id in ids:
		var pos := anchor+plan.stop(id)*scale_px
		if plan.places.has(id):
			var s: Dictionary = plan.places[id]
			var r := Rect2(anchor+s.rect.position*scale_px,s.rect.size*scale_px)
			pos = r.get_center()
			var dye: Color = DYES[s.kind]
			if not full and not padded.intersects(r): continue
			if s.kind == "物": _symbol(pos,dye,5)
			else:
				_roof(r,dye)
				if full:
					var px:=12 if r.size.x<23 or r.size.y<19 else 13 if id.begins_with("H") else 15
					_label(id,Vector2(r.position.x,pos.y+px*.34),px,PAPER,r.size.x)
			if s.kind!="物":
				draw_circle(anchor+s.door*scale_px,3.6,INK)
				draw_circle(anchor+s.door*scale_px,2.3,HONEY if seen.has(id) else PAPER)
		elif full or padded.has_point(pos):
			_symbol(pos,HONEY,5)
		dots[id]=pos
		if full and id == selected:
			for i in 4:
				var a:=i*PI*.5
				draw_arc(pos,21,a+.1,a+1.47,16,INK,5,true)
				draw_arc(pos,21,a+.1,a+1.47,16,HONEY,2.8,true)
				Etch.glint(self,pos+Vector2.from_angle(a)*22,4.)
	if marker in ids:
		var pin := anchor+plan.stop(marker)*scale_px
		if not full: pin = pin.clamp(Vector2(10,10),size-Vector2(10,10))
		draw_circle(pin,9,INK)
		draw_circle(pin,6,HONEY)
	var here := anchor+foot*scale_px
	_symbol(here,Color("be3731"),6.5)
	draw_arc(here,8.3,0,TAU,48,PAPER,1.8,true)
	if not full:
		draw_rect(map_area,DARK,false,5)
		draw_rect(map_area.grow(-3),Etch.BRASS,false,1.5)
		_box(Rect2(153,15,43,23),DARK,4)
		_label("北",Vector2(153,32),14,PAPER,22)
		Etch.compass(self,Vector2(192,26),16.)
		return
	_key()
	draw_style_box(Warm.make_box(DARK,Warm.BORDER,26,2,0,0,.12),LEGEND)
	for i in 10:
		var idx := i+page*10
		if idx >= ids.size(): break
		var id: String=ids[idx]
		var y := 122+i*46
		if id == selected:
			draw_style_box(Warm.make_box(Warm.PINE,Warm.GOLD,19,2,0,0),Rect2(941,y,289,41))
		elif i>0:
			draw_line(Vector2(951,y-3),Vector2(1218,y-3),Color("c9b57e33"))
		var caption := (id+"   " if plan.places.has(id) else "·   ")+plan.title(id)
		_label(caption,Vector2(953,y+28),19,HONEY if id == selected else PAPER,226,HORIZONTAL_ALIGNMENT_LEFT)
		_label("%d 米"%roundi(plan.stop(id).distance_to(foot)/Plan.M),Vector2(1136,y+27),16,PAPER,81,HORIZONTAL_ALIGNMENT_RIGHT)
	for button in [_previous,_next]:
		draw_style_box(Warm.button_style("pine","normal",21),button)
	_label("上页",_previous.position+Vector2(0,31),18,PAPER,75)
	_label("%d  /  %d"%[page+1,ceili(ids.size()/10.0)],Vector2(1035,621),20,HONEY,106)
	_label("下页",_next.position+Vector2(0,31),18,PAPER,75)
	draw_style_box(Warm.button_style("primary","normal",26),_button)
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
