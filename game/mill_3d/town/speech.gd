extends Control

## 计算实际头顶在界面上的投影。气泡画在界面层，字号不随世界缩放。
const Actor=preload("res://actor/actor.gd")
const Resident=preload("res://mill_3d/town/landscape_neighbor.gd")
const Etch=preload("res://mill_3d/town/etching.gd")
const IVORY:=Color("fff5db")
const EDGE:=Color("795536")
const TEXT:=Color("1b343c")
const SIZE:=21
const SAFE:=Rect2(16,13,1248,689)
var speaker: Node2D
var font: Font
var text:=""
var bounds:=Rect2()
var tip:=Vector2.ZERO
var _lines:=PackedStringArray()
var _shape:=StyleBoxFlat.new()
var _fillet:=StyleBoxFlat.new()
var _side:=0
var _mark:=false
var _offset:=Vector2.ZERO
var _last:=Vector2.INF


func _ready() -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	z_index=3000
	_shape.bg_color=IVORY
	_shape.border_color=EDGE
	_shape.set_border_width_all(2)
	_shape.set_corner_radius_all(16)
	_shape.shadow_color=Color("21182b55")
	_shape.shadow_size=7
	_shape.shadow_offset=Vector2(0,4)
	_fillet.draw_center=false
	_fillet.set_corner_radius_all(12)
	_fillet.set_border_width_all(1)
	_fillet.border_color=Color("c393547d")
	hide()


func _measure(s: String) -> float:
	return font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,SIZE).x


func _wrap(s: String) -> void:
	text=s
	_lines.clear()
	var width:=0.
	# 在句读处优先断行，避免最后剩一个字，英文名字保留在同一行。
	for row in s.split("\n",false):
		var rest:=row
		while _measure(rest)>362.:
			var ideal:=_measure(rest)/ceilf(_measure(rest)/362.)
			var best:=INF
			var split:=1
			for i in range(1,rest.length()):
				var w:=_measure(rest.left(i))
				if w>362.: break
				if rest[i] in "，。！？、：；）’”」…": continue
				if rest[i].is_valid_identifier() and rest[i-1].is_valid_identifier() and rest.unicode_at(i)<128 and rest.unicode_at(i-1)<128: continue
				var cost:=absf(ideal-w)-(54. if rest[i-1] in "，。！？、… " else 0.)
				if cost<best:
					best=cost
					split=i
			_lines.append(rest.left(split).strip_edges())
			rest=rest.substr(split).strip_edges()
		if not rest.is_empty(): _lines.append(rest)
	for row in _lines: width=maxf(width,_measure(row))
	bounds.size=Vector2(maxf(86.,ceilf(width)+40.),_lines.size()*30.+22.)


static func crown(actor: Node2D) -> Vector2:
	if actor.has_meta("projected_height"):
		return actor.get_global_transform_with_canvas().origin-Vector2(0,actor.get_meta("projected_height"))
	if actor is Actor:
		var head: Transform2D=actor.head.get_global_transform_with_canvas()
		# 取世界竖直方向，歪头不会把尾尖甩到另一侧。
		return head.origin-Vector2(0,head.y.length()*(119 if actor.hero=="Yesbi" else 96))
	if actor is Resident:
		return actor._body.get_global_transform_with_canvas()*Vector2(0,-96)
	return actor.get_global_transform_with_canvas().origin


func clear() -> void:
	speaker=null
	hide()


func follow(actor: Node2D,s: String,faces: Array,avoid:=Rect2(),note:=false) -> void:
	if s.is_empty():
		clear()
		return
	if text!=s or actor!=speaker: _last=Vector2.INF
	if text!=s: _wrap(s)
	speaker=actor
	_mark=note or actor==null
	_side=0
	if _mark:
		bounds.position=Vector2(640-bounds.size.x*.5,83)
	else:
		tip=crown(actor).round()-Vector2(0,4)
		var w:=bounds.size.x
		var h:=bounds.size.y
		var preferred:=tip-Vector2(w*.5,h+17)
		# 呼吸和眨眼时跟随原落点，只有切换角色、换句或移动一段后才重选方向。
		if _last.distance_squared_to(tip)>26.*26.:
			_last=tip
			_offset=_placement(preferred,faces,avoid)
		bounds.position=(preferred+_offset).clamp(SAFE.position,SAFE.end-bounds.size)
		tip.y+=_offset.y*.38
		if tip.y<SAFE.position.y+h+9.:
			# 贴近上边界时把尾尖移向耳侧，保留眼睛和嘴的空间。
			_side=1 if tip.x<640 else -1
			var radius:=clampf((actor.get_global_transform_with_canvas().origin.y-tip.y)*.41,24,109)
			tip+=Vector2(_side*radius,radius*.42)
			bounds.position=Vector2(tip.x+20 if _side==1 else tip.x-20-w,tip.y-h*.67).clamp(SAFE.position,SAFE.end-bounds.size)
	bounds.position=bounds.position.round()
	show()
	queue_redraw()


func _placement(preferred: Vector2,faces: Array,avoid: Rect2) -> Vector2:
	var obstacles: Array[Rect2]=[]
	for f in faces:
		if f==speaker or not f.is_visible_in_tree(): continue
		var at:=crown(f)
		var height:=clampf(f.get_global_transform_with_canvas().origin.y-at.y,42,238)
		obstacles.append(Rect2(at-Vector2(.46*height,0),Vector2(.92*height,.84*height)).grow(4))
	var penalty:=INF
	var best:=Vector2.ZERO
	for dy in [0.,-24.,-43.,-61.,-104.]:
		for x in [0.,-.30,.30,-.41,.41,-.51,.51]:
			var shift:=Vector2(x*bounds.size.x,dy)
			var pos:=(preferred+shift).clamp(SAFE.position,SAFE.end-bounds.size)
			var r:=Rect2(pos,bounds.size)
			var cost:=absf(x)*1200.+absf(dy)*28.+r.intersection(avoid).get_area()*.55
			for face in obstacles: cost+=r.intersection(face).get_area()*16.
			if cost<penalty:
				best=shift
				penalty=cost
	return best


func _draw() -> void:
	draw_style_box(_shape,bounds)
	draw_style_box(_fillet,bounds.grow(-5))
	for x in [bounds.position.x+14,bounds.end.x-14]:
		Etch.glint(self,Vector2(x,bounds.position.y+12),3.6,Color("bf8e54"))
	if not _mark:
		var base: Vector2
		var edge: Vector2
		if _side==0:
			base=Vector2(clampf(tip.x,bounds.position.x+30,bounds.end.x-30),bounds.end.y-2)
			edge=Vector2(10,0)
		else:
			base=Vector2(bounds.position.x+2 if _side==1 else bounds.end.x-2,clampf(tip.y,bounds.position.y+22,bounds.end.y-22))
			edge=Vector2(0,9)
		draw_colored_polygon([base-edge,tip,base+edge],IVORY)
		draw_polyline([base-edge,tip,base+edge],EDGE,2.1,true)
	var y:=bounds.position.y+26+(font.get_ascent(SIZE)-font.get_descent(SIZE))*.5
	for row in _lines:
		draw_string(font,Vector2(bounds.position.x,roundf(y)),row,HORIZONTAL_ALIGNMENT_CENTER,bounds.size.x,SIZE,TEXT)
		y+=30.
