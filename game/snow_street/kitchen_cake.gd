extends Control
## 蛋糕以自身坐标记录落点，整数千分比跨尺寸重绘。画布只接管从蛋糕上开始的一根手指。
const Recipes = preload("res://snow_street/kitchen_recipes.gd")
const CraftArt = preload("res://snow_street/family_craft_art.gd")
const Face = preload("res://snow_street/diary/ChillRoundF.res")
const FILL := {"草莓":"d9495e","苹果":"f4b442","浓可可":"723d34","奶油":"fff5d5","胡萝卜":"f28731"}
const FLOWERS := ["奶油花","可可花"]
signal before_stroke
signal edited
var plan:Dictionary
var cut := false
var interactive := false
var tool := "奶油花"
var sign_text := "生日快乐"
var snow_look:Array=[]
var _finger := -2
var _last := Vector2.ZERO
var _hover := Vector2.ZERO
var _begun := false
var _inside := false
const PIECES := 5
var on_plate := -1
var _pass:Button
var _caption_button:SliceCaption
var _caption_height:=38.

# 小碟和下面的字都能点。小碟的焦点和悬停底色不延伸到题字上。
class SliceCaption extends Button:
	var words:=""
	func _draw()->void:
		var zoom:=size.x/144.
		draw_set_transform(size*.5,0.,Vector2.ONE*zoom)
		var tone:="9b4f35" if is_hovered() or is_pressed() else "296456"
		draw_string(Face,Vector2(-70.,9.),words,HORIZONTAL_ALIGNMENT_CENTER,140,22,Color(tone))

var _swatch:=false

class SnowIcon extends Control:
	var look:Array

	func _draw()->void:
		var ratio:=minf(size.x,size.y)/68.
		draw_set_transform(size*.5,0.,Vector2.ONE*ratio)
		draw_circle(Vector2.ZERO,29.,Color("d6ede8"),true,-1.,true)
		draw_arc(Vector2.ZERO,29.,0.,TAU,48,Color("dcad6b"),1.5,true)
		CraftArt._snow_stamp(self,{"points":[Vector2.ZERO],"size":0,"turn":0,"snow":look},Color("477773"),false)

static func decorate_button(button:Button,look:Array,phone:bool)->void:
	var icon:Control
	if button.text==Recipes.SNOW_SIGN:
		var sign:=SnowIcon.new()
		sign.look=look
		icon=sign
	else:
		var piece=new()
		piece._swatch=true
		piece.tool=button.text
		icon=piece
	icon.name="ToolIcon"
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	icon.anchor_bottom=1.
	icon.offset_left=3.
	icon.offset_right=54. if phone else 36.
	button.add_child(icon)
	for state in ["normal","hover","pressed"]:
		var box:=button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		box.content_margin_left=icon.offset_right+3.
		button.add_theme_stylebox_override(state,box)

func setup(p:Dictionary,sliced:bool,phone:bool,edit:=false) -> void:
	_caption_height=64. if phone else 38.
	interactive=edit
	plan=p if edit else p.duplicate(true)
	cut=sliced
	custom_minimum_size.y=(338 if phone else 284) if edit else (254 if phone else 194)
	mouse_filter=Control.MOUSE_FILTER_PASS if edit else Control.MOUSE_FILTER_IGNORE
	if interactive:mouse_default_cursor_shape=Control.CURSOR_CROSS

func _angle() -> float:
	return float(plan.get("art",{}).get("turn",0))*TAU/24.

func _scale_factor() -> float:
	return minf(size.x/(430. if cut else 304.),size.y/282.)

func _center() -> Vector2:
	return size*.5+Vector2(-85. if cut else 0.,-4.)*_scale_factor()

# 空白手势仍交给页面滚动。扇面与长条只接住自己的形状，纸牌本身也能点。
class CakePiece extends Button:
	var shape:PackedVector2Array
	var carries_sign:=false
	var sign_center:=Vector2.ZERO
	var sign_radius:=0.
	var picked:=false

	func _has_point(where:Vector2)->bool:
		if sign_radius>0. and where.distance_squared_to(sign_center)<sign_radius*sign_radius:
			return carries_sign
		return Geometry2D.is_point_in_polygon(where,shape)

	func _draw()->void:
		if shape.is_empty() or not (picked or is_hovered() or has_focus()):return
		var edge:=shape.duplicate()
		edge.append(edge[0])
		draw_polyline(edge,Color("f7ffea"),4.5,true)
		draw_polyline(edge,Color("287167" if picked or has_focus() else "bf772a"),2.5,true)

var available:Array=[]
var chosen:=-1
var _faces:Array[CakePiece]=[]

func _pickable(pick:Callable)->void:
	for i:int in available:
		var face:=CakePiece.new()
		face.name="CakePiece%d"%i
		face.carries_sign=i==snow_serving(plan)
		face.accessibility_name="挑有雪人牌的这块" if face.carries_sign else "第 %d 块蛋糕"%(i+1)
		face.tooltip_text=face.accessibility_name
		face.picked=i==chosen
		face.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		face.mouse_filter=Control.MOUSE_FILTER_PASS
		for state:String in ["normal","hover","pressed","hover_pressed","focus"]:
			face.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		add_child(face)
		face.pressed.connect(pick.bind(i))
		_faces.append(face)

func _shape_buttons(zoom:float)->void:
	var angle:=_angle()
	var at:=sign_index(plan)
	var offset:=Vector2.ZERO
	var paper:=at>=0 and snow_serving(plan) in available
	if paper:
		var mark:Dictionary=plan.art.marks[at]
		offset=_sign_head((Vector2(mark.x,mark.y)*.1+_spread(snow_serving(plan))).rotated(angle))
	for j in _faces.size():
		var face:=_faces[j]
		var points:=_piece(available[j])
		for i in points.size():points[i]=_center()+points[i].rotated(angle)*zoom
		# 看得见的几何也是鼠标、触摸和键盘共用的焦点框。
		var bounds:=Rect2(points[0],Vector2.ZERO)
		for point in points:bounds=bounds.expand(point)
		var center:=_center()+offset*zoom
		if face.carries_sign:
			bounds=bounds.merge(Rect2(center-Vector2.ONE*30.*zoom,Vector2.ONE*60.*zoom))
		face.position=bounds.position
		face.size=bounds.size
		for i in points.size():points[i]-=face.position
		face.shape=points
		face.sign_center=center-face.position
		face.sign_radius=30.*zoom if paper else 0.
		face.queue_redraw()

# 只有料理台上的现盘可以分。旧画片、装饰台和日记都沿用原图。
func present(amount:int,offer:Callable,pieces:Array=[],pick:=Callable(),selected:=-1) -> void:
	on_plate=clampi(amount,0,PIECES)
	available=pieces.duplicate() if pieces.size()==on_plate else range(PIECES-on_plate,PIECES)
	chosen=selected if selected in available else -1
	if on_plate==0 or not offer.is_valid():return
	if pick.is_valid():_pickable(pick)
	_pass=Button.new()
	_pass.name="PassSlice"
	_pass.accessibility_name="挑一位伙伴分蛋糕"
	_pass.tooltip_text="分一块给身边的伙伴"
	if snow_serving(plan)==(chosen if chosen>=0 else available[0]):
		_pass.tooltip_text="把有雪人牌的这块分给谁？"
		_pass.accessibility_name=_pass.tooltip_text
	_pass.mouse_filter=Control.MOUSE_FILTER_PASS
	_pass.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for state:String in ["normal","hover","pressed","hover_pressed","focus"]:
		var style:=StyleBoxFlat.new()
		style.set_corner_radius_all(14)
		style.bg_color=Color("00000000") if state=="normal" else Color("ffcb6436")
		if state=="focus":
			style.set_border_width_all(2)
			style.border_color=Color("346352")
		_pass.add_theme_stylebox_override(state,style)
	add_child(_pass)
	_pass.pressed.connect(offer)
	_caption_button=SliceCaption.new()
	_caption_button.name="SliceCaption"
	_caption_button.words="分雪人这块" if snow_serving(plan)==(chosen if chosen>=0 else available[0]) else "分一块"
	_caption_button.accessibility_name=_caption_button.words
	_caption_button.mouse_filter=Control.MOUSE_FILTER_PASS
	_caption_button.focus_mode=Control.FOCUS_NONE
	_caption_button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for key:String in ["normal","hover","pressed","hover_pressed","focus"]:
		_caption_button.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	add_child(_caption_button)
	_caption_button.pressed.connect(offer)
	resized.connect(_position_dish)
	_position_dish()

func _position_dish() -> void:
	var zoom:=_scale_factor()
	_shape_buttons(zoom)
	_pass.position=_center()+Vector2(156.,-93.)*zoom
	_pass.size=Vector2(144.,144.)*zoom
	_caption_button.position=_center()+Vector2(156.,55.)*zoom
	# 题字和小碟都能送出蛋糕。小屏保留整行的手指落点，避开上方小碟。
	_caption_button.size=Vector2(144.*zoom,maxf(_caption_height,56.*zoom))

func local_point(where:Vector2) -> Vector2:
	return (where-_center()).rotated(-_angle())*10./_scale_factor()

func _can_place(p:Vector2) -> bool:
	return Recipes.inside(plan.mold,roundi(p.x),roundi(p.y))

static func sign_index(p:Dictionary)->int:
	var marks:Array=p.get("art",{}).get("marks",[])
	for i in marks.size():
		if marks[i].kind==Recipes.SNOW_SIGN:return i
	return -1

func _put(p:Vector2) -> void:
	if not _can_place(p):return
	var snow:=tool==Recipes.SNOW_SIGN
	if snow and not Recipes.Wishes.valid_look(snow_look):return
	if not plan.has("art"):plan.art={"turn":0,"marks":[]}
	var marks:Array=plan.art.marks
	var index:=sign_index(plan) if snow else -1
	if marks.size()>=Recipes.MARK_LIMIT and index<0:
		edited.emit()
		return
	var mark:={"kind":tool,"x":roundi(p.x),"y":roundi(p.y),"text":sign_text if tool=="小牌" else ""}
	if snow:mark.snow=snow_look.duplicate()
	if index>=0 and marks[index]==mark:return
	if not _begun:
		before_stroke.emit()
		_begun=true
	if index>=0:marks.remove_at(index)
	marks.append(mark)
	_last=p
	queue_redraw()
	edited.emit()

func _move(p:Vector2) -> void:
	_hover=p
	_inside=_can_place(p)
	if tool in FLOWERS and _inside:
		if not _begun:_put(p)
		else:
			var from:=_last
			var steps:=floori(from.distance_to(p)/89.)
			for i in steps:_put(from+from.direction_to(p)*(i+1)*89.)
	queue_redraw()

func _gui_input(event:InputEvent) -> void:
	if not interactive or not is_visible_in_tree() or size.y<=0.:return
	var id:=-1
	var press:=false
	var release:=false
	var cancelled:=false
	var where:Vector2
	if event is InputEventScreenTouch:
		id=event.index
		press=event.pressed
		release=not press
		cancelled=event.canceled
		where=event.position
	elif event is InputEventScreenDrag:
		id=event.index
		where=event.position
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.device==InputEvent.DEVICE_ID_EMULATION:
			if _finger>=0 or _can_place(local_point(event.position)):accept_event()
			return
		press=event.pressed
		release=not press
		cancelled=event.canceled
		where=event.position
	elif event is InputEventMouseMotion:
		if event.device==InputEvent.DEVICE_ID_EMULATION:
			if _finger>=0:accept_event()
			return
		where=event.position
	else:return
	var p:=local_point(where)
	if press:
		if _finger!=-2:
			accept_event()
			return
		if not _can_place(p):return
		_finger=id
		_begun=false
	if id!=_finger:
		if _finger!=-2:accept_event()
		return
	accept_event()
	if release:
		if not cancelled:
			if tool not in FLOWERS:_put(p)
			else:_move(p)
		_finger=-2
		_inside=false
		queue_redraw()
	else:_move(p)

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT or what==NOTIFICATION_EXIT_TREE:
		_finger=-2
		_inside=false

func _dot(p:Vector2,r:float,tint:String) -> void:
	draw_circle(p,r,Color(tint),true,-1.,true)

func _outline(p:Vector2,r:float,tint:String) -> void:
	if plan.mold=="圆形":
		_dot(p,r,tint)
		return
	var points:=PackedVector2Array()
	for corner in 4:
		var a:=corner*PI*.5
		var pivot:=Vector2(.72,.72).rotated(a)*r
		for j in 9:points.append(p+pivot+Vector2.RIGHT.rotated(a+j*PI/16.)*r*.15)
	draw_colored_polygon(points,Color(tint))

func _star(p:Vector2,r:float,color:String) -> void:
	var pts:=PackedVector2Array()
	for i in 10:pts.append(p+Vector2.UP.rotated(i*PI/5.)*r*(1. if i%2==0 else .48))
	draw_colored_polygon(pts,Color(color))

func _flower(p:Vector2,cocoa:bool,r:float) -> void:
	_dot(p+Vector2(0,1.8),r,"a86d4145")
	for i in 7:
		var axis:=Vector2.UP.rotated(i*TAU/7.)
		_dot(p+axis*(r*.54),r*.46,"985548" if cocoa else "f3d4ab")
		_dot(p+axis.rotated(.23)*(r*.48),r*.38,"be7c60" if cocoa else "fffdf1")
	_dot(p,r*.44,"915341" if cocoa else "f7eacf")
	_dot(p-Vector2.ONE*r*.13,r*.28,"de9c7a" if cocoa else "fffef7")

# 牌脚记落点，纸面始终正对玩家。与明信片共用印章，换装不会改旧画片。
func _sign_head(at:Vector2)->Vector2:
	return Vector2(clampf(at.x,-91.,91.),clampf(at.y-39.,-102.,62.))

func _snow_sign(at:Vector2,look:Array)->void:
	if not Recipes.Wishes.valid_look(look):return
	var head:=_sign_head(at)
	_dot(at+Vector2(1.,1.),4.1,"aa622c44")
	draw_line(at,head,Color("885438"),4.,true)
	draw_line(at+Vector2(-.75,0),head+Vector2(-.75,0),Color("ffcd85"),1.6,true)
	_dot(head+Vector2(1.6,2.5),30.,"a7653e4c")
	_dot(head,30.,"b0693e")
	_dot(head,28.6,"fff5d4")
	_dot(head,25.8,"bedfdc")
	draw_arc(head,26.,0.,TAU,72,Color("65948b"),.95,true)
	for offset in [Vector2(-17,-14),Vector2(16,13),Vector2(14,-15)]:
		_dot(head+offset,1.3,"fff9d5")
	CraftArt._snow_stamp(self,{"points":[head],"size":0,"turn":0,"snow":look},Color("477773"),false)

func _mark(kind:String,p:Vector2,words:="",look:Array=[]) -> void:
	match kind:
		Recipes.SNOW_SIGN:_snow_sign(p,look)
		"奶油","奶油花","可可花":_flower(p,kind=="可可花",7.7)
		"草莓":
			_dot(p+Vector2(1,2),10,"ab612a42")
			_dot(p,10,"b42c48")
			_dot(p-Vector2(.7,1.5),9,"ed4457")
			for d in [Vector2(-4,-1),Vector2(4,-1),Vector2(0,3),Vector2(4,5),Vector2(-3,5)]:
				_dot(p+d,.94,"fee796")
			_star(p-Vector2(0,8),6,"4a8c4c")
			_dot(p+Vector2(-5,-4),1.8,"ffb1a6")
		"苹果":
			draw_arc(p-Vector2(0,6),12,.25,PI-.25,21,Color("bf3e43"),6.,true)
			draw_arc(p-Vector2(0,6),10,.2,PI-.2,21,Color("ffe7a2"),6.,true)
			_dot(p+Vector2(1,2),1.3,"8c5139")
		"核桃仁":
			for i in 4:
				var q:=p+Vector2(3,3).rotated(i*PI*.5)
				_dot(q,5,"9d6040")
				_dot(q-Vector2(1,1),3.7,"d99b5d")
		"浓可可":
			_star(p,12,"633323")
			_star(p-Vector2(1,1),9,"93553e")
		"小牌":
			var x:=clampf(p.x,-82.,82.)
			var y:=maxf(-117.,p.y-24.)
			draw_line(p,Vector2(x,y),Color("a76945"),2.,true)
			var w:=words.length()*10.+12.
			draw_rect(Rect2(x-w*.5-1,y-8,w+2,18),Color("9e543e"))
			draw_rect(Rect2(x-w*.5,y-7,w,15),Color("ffe9b4"))
			draw_string(Face,Vector2(x-w*.5,y+4.),words,HORIZONTAL_ALIGNMENT_CENTER,w,10,Color("8a3a2f"))

func _slice() -> void:
	var fill:String=FILL.get(plan.filling,"edb564")
	draw_rect(Rect2(-52,-34,104,80),Color("9f6442"))
	draw_rect(Rect2(-50,-33,100,76),Color("f5c981"))
	if plan.filling!="":
		for y in [-20,12]:
			draw_rect(Rect2(-51,y,102,13),Color("fff4d5"))
			for j in 6:
				var p:=Vector2(-40+j*16,y+6)
				if plan.filling=="浓可可":_star(p,7,fill)
				else:_dot(p,6,fill)
		draw_rect(Rect2(-53,-44,106,14),Color("fff9ec"))
		for i in 7:_flower(Vector2(-44+i*14,-44),false,7.)
	else:
		draw_rect(Rect2(-52,-38,104,7),Color("e3994c"))
	var whipped:bool=plan.get("bake",{}).get("mix","")=="蛋白打发"
	for i in (22 if whipped else 12):
		_dot(Vector2(-45+(i*47)%92,-1+(i*7)%10),1.7 if whipped else 1.2,"d79e58")

# 圆模沿半径切五片，方模等宽分五条。以裱花那刻的盘面坐标认出每一块上的装饰。
static func snow_serving(p:Dictionary)->int:
	var index:=sign_index(p)
	if index<0:return -1
	var sign_mark:Dictionary=p.art.marks[index]
	return _portion_for(p.mold,Vector2(sign_mark.x,sign_mark.y)*.1)

func _portion(at:Vector2) -> int:
	return _portion_for(plan.mold,at)

static func _portion_for(mold:String,at:Vector2)->int:
	if mold=="方形":return clampi(floori((87.5-at.x)/35.),0,PIECES-1)
	return posmod(roundi(at.angle()*PIECES/TAU),PIECES)

func _spread(index:int) -> Vector2:
	if plan.mold=="方形":return Vector2((2-index)*3.,0.)
	return Vector2.RIGHT.rotated(index*TAU/PIECES)*4.8

func _piece(index:int) -> PackedVector2Array:
	var shift:=_spread(index)
	var shape:=PackedVector2Array()
	if plan.mold=="方形":
		var mid:=shift+Vector2((2-index)*35.,0.)
		for j in 4:
			var edge:=Vector2(1.,1.).rotated(j*PI*.5)
			var radius:=12. if (edge.x>0. and index==0) or (edge.x<0. and index==4) else 2.
			var pivot:=mid+edge*(Vector2(17.,87.)-Vector2.ONE*radius)
			for k in 6:
				shape.append(pivot+Vector2.RIGHT.rotated((j+k/5.)*PI*.5)*radius)
	else:
		shape.append(shift)
		for j in 25:
			shape.append(shift+Vector2.RIGHT.rotated((index-.5+j/24.)*TAU/PIECES)*99.)
	return shape

func _on_piece(kind:String,p:Vector2,words:="",look:Array=[]) -> void:
	var i:=_portion(p)
	if i in available:
		_mark(kind,(p+_spread(i)).rotated(_angle()),words,look)

func _marks(angle:float,pieces:bool)->void:
	# 纸牌在奶油花和水果上方。切开后按牌脚所在的切块决定是否还在盘上。
	var topper:Dictionary={}
	for mark in plan.get("art",{}).get("marks",[]):
		var p:=Vector2(mark.x,mark.y)*.1
		if mark.kind==Recipes.SNOW_SIGN:topper=mark
		elif pieces:_on_piece(mark.kind,p,mark.text)
		else:_mark(mark.kind,p.rotated(angle),mark.text)
	if topper.is_empty():return
	var foot:=Vector2(topper.x,topper.y)*.1
	if pieces:_on_piece(topper.kind,foot,"",topper.snow)
	else:_snow_sign(foot.rotated(angle),topper.snow)

func _platter(zoom:float,angle:float) -> void:
	var shade:=Vector2.DOWN.rotated(-angle)
	var whipped:bool=plan.get("bake",{}).get("mix","")=="蛋白打发"
	var height:=13. if whipped else 10.
	var parts:Array[PackedVector2Array]=[]
	for i:int in available:parts.append(_piece(i))
	# 先画所有切面的海绵和夹层，最后才铺糖霜，邻片不会盖住顶面。
	for layer:int in range(5):
		var shift:=shade*(height*(4-layer)/4.)
		draw_set_transform(_center()+shift.rotated(angle)*zoom,angle,Vector2.ONE*zoom)
		var color:String=["9e5c3c","e6a054","ffdb8c","e9a452","ffd98a"][layer]
		if not plan.filling.is_empty():
			if layer==2:color=FILL[plan.filling]
			if layer==4:color="fff7df"
		for shape:PackedVector2Array in parts:
			draw_colored_polygon(shape,Color(color))
			if layer==4:
				draw_polyline(shape+PackedVector2Array([shape[0]]),Color("be8357"),1.25,true)
	for i in 36:
		var edge:=Vector2.UP.rotated(i*TAU/36.)
		if plan.mold=="方形":edge*=.834/maxf(absf(edge.x),absf(edge.y))
		var p:=edge*(71. if plan.filling=="" else 94.)
		var idx:=_portion(p)
		if idx not in available:continue
		if plan.filling=="":
			_dot(p+_spread(idx),1.7,"e9a452")
		else:_flower(p+_spread(idx),false,4.3)
	draw_set_transform(_center(),0.,Vector2.ONE*zoom)
	for i in plan.decor.size():_on_piece(plan.decor[i],Vector2.UP.rotated(i*TAU/6.)*67.)
	_marks(angle,true)
	for i in PIECES:
		if i in available:continue
		var p:=Vector2((2-i)*38.,-32.+i*14.) if plan.mold=="方形" else Vector2.RIGHT.rotated(i*TAU/PIECES)*68.
		p=p.rotated(angle)
		_dot(p,2.3,"d99a52")
		_dot(p+Vector2(-6,3),1.4,"e8bd76")
	if on_plate==0:
		draw_string(Face,Vector2(-82,9),"分完啦",HORIZONTAL_ALIGNMENT_CENTER,164,22,Color("927052"))
	# 小碟只展示切面，点它可以照原顺序分，或分出刚挑中的一块。
	draw_set_transform(_center()+Vector2(228.,-21.)*zoom,0.,Vector2.ONE*zoom)
	_dot(Vector2(0,4),71.,"b5926955")
	_dot(Vector2.ZERO,70.,"fffef4")
	draw_arc(Vector2.ZERO,66.,0.,TAU,64,Color("659d88"),1.8,true)
	_slice()
	if _pass==null:draw_string(Face,Vector2(-70.,104.),"切面留影",HORIZONTAL_ALIGNMENT_CENTER,140,22,Color("296456"))

func _draw_swatch()->void:
	# 同一种装饰在盘里和工具格里共用画笔。中心点按装饰的重心校正。
	var span:float={"奶油花":22.,"可可花":22.,"草莓":30.,"苹果":35.,
			"核桃仁":23.,"浓可可":30.,"小牌":40.}.get(tool,30.)
	var ratio:=minf(size.x,size.y)/span
	draw_set_transform(size*.5,0.,Vector2.ONE*ratio)
	match tool:
		"小牌":_mark(tool,Vector2(0,16),"福")
		"草莓":_mark(tool,Vector2(0,1.5))
		_:_mark(tool,Vector2.ZERO)

func _draw() -> void:
	if _swatch:
		_draw_swatch()
		return
	if plan.is_empty() or size.x<=0.:return
	var zoom:=_scale_factor()
	var angle:=_angle()
	draw_set_transform(_center(),0.,Vector2.ONE*zoom)
	_dot(Vector2(2,8),126,"b5926940")
	_dot(Vector2(0,5),125,"a2b9ac")
	_dot(Vector2.ZERO,125,"fffdf3")
	draw_arc(Vector2.ZERO,117,0,TAU,96,Color("619d8e"),2.,true)
	for i in 40:_dot(Vector2.UP.rotated(i*TAU/40.)*121.,1.2,"cf9d64")
	if cut and on_plate>=0:
		_platter(zoom,angle)
		return
	draw_set_transform(_center(),angle,Vector2.ONE*zoom)
	var shade:=Vector2.DOWN.rotated(-angle)
	var whipped:bool=plan.get("bake",{}).get("mix","")=="蛋白打发"
	_outline(shade*(14. if whipped else 9.),101.,"a86946")
	if whipped:_outline(shade*10.,101.,"fff0c5")
	_outline(shade*5.,101.,"de9451")
	_outline(Vector2.ZERO,101.,"f3b966" if plan.filling=="" else "ead3ac")
	_outline(Vector2.ZERO,98.,"ffd98a" if plan.filling=="" else "fffae5")
	if plan.filling=="":
		for i in 68:
			var p:=Vector2.UP.rotated(i*2.4)*sqrt(float(i))*8.9
			_dot(p,2. if whipped else 1.45,"e9a452")
			_dot(p+Vector2(1,2),1.1,"ffebaa")
	else:
		for i in 36:
			var at:=Vector2.UP.rotated(i*TAU/36.)
			if plan.mold=="方形":at*=.85/maxf(absf(at.x),absf(at.y))
			_flower(at*94.,false,4.8)
	draw_set_transform(_center(),0.,Vector2.ONE*zoom)
	for i in plan.decor.size():_mark(plan.decor[i],Vector2.UP.rotated(i*TAU/6.+angle)*67.)
	_marks(angle,false)
	if cut:
		draw_set_transform(_center()+Vector2(228.,0.)*zoom,0.,Vector2.ONE*zoom)
		_slice()
	if interactive and _inside:
		var p:=_hover.rotated(angle)*.1
		draw_arc(p,13,0,TAU,24,Color("2a7066"),1.8,true)
		if tool==Recipes.SNOW_SIGN:_snow_sign(p,snow_look)
		elif tool not in FLOWERS:_mark(tool,Vector2(clampf(p.x,-65.,65.),maxf(-106.,p.y-34.)),sign_text)
