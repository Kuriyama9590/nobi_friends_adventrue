extends Control
## 手帐的俯视便当插画。0 是中间的主格，1 和 2 为左右格。图、标签和触控范围共用这一套坐标。
const Dish=preload("res://snow_street/kitchen_print.gd")
const Icon=preload("res://snow_street/daily_icons.gd")
const Folio=preload("res://snow_street/journal_folio.gd")
const PAPER:=Vector2(480,224)
const SLOTS:=[Rect2(163,37,154,151),Rect2(38,37,116,151),Rect2(326,37,116,151)]
const TRAY:=Rect2(20,19,440,187)
const WICKER:="竹编盒"
const RABBIT:="兔耳盒"
const HOME:="留饭"
const DARK:="774329"
const CREAM:="fff4d6"
const PINE:="24765d"
var _kind:=WICKER
var _active:=-1
var _over:=-1
var _phone:=false
var _picking:=false
var _filled:={}
var _locked:={}
var _cells:Array[Control]=[]
var _pictures:Array[Control]=[]
var _labels:Array[Label]=[]
var _flight:Tween

func mount(k,kind:String,items:Dictionary,locked:Dictionary={},active:=-1,move:=Callable(),pieces:Dictionary={})->void:
	_kind=kind
	_phone=k._ui.phone
	_picking=move.is_valid()
	_active=active
	_filled=items.duplicate()
	_locked=locked.duplicate()
	name="LunchBox"
	mouse_filter=MOUSE_FILTER_PASS
	custom_minimum_size.y=270. if _phone else 244.
	k._ui.content.add_child(self)
	for i in 3:
		var slot:String=k.Book.SLOT_NAMES[i]
		var item:int=items.get(i,-1)
		var cell:Control
		if _picking:
			var button:Button=k._button(self,slot+(" · 已装" if locked.has(i) else ""),move.bind(k,i))
			button.disabled=locked.has(i)
			button.custom_minimum_size=Vector2.ZERO
			button.clip_text=true
			# 按钮承担键鼠、触摸和无障碍名称。可见的文字在盒外，由同一条基线排版。
			button.self_modulate=Color.TRANSPARENT
			button.mouse_filter=MOUSE_FILTER_PASS
			if not button.disabled:
				button.mouse_entered.connect(_hover.bind(i))
				button.mouse_exited.connect(_leave.bind(i))
				button.focus_entered.connect(queue_redraw)
				button.focus_exited.connect(queue_redraw)
			cell=button
		else:
			cell=Control.new()
			cell.mouse_filter=MOUSE_FILTER_IGNORE
			add_child(cell)
		_cells.append(cell)
		var title:=slot+"空着"
		var art:Control=null
		if item>=0:
			var entry:Dictionary=k._book.entries[item]
			var food:=Dish.new()
			food.in_box=true
			food.slice_id=pieces.get(i,-1)
			food.setup(entry.plan,entry.cut,_phone,true)
			cell.add_child(food)
			title=k.Recipes.resolve(entry.plan).dish
			cell.tooltip_text=slot+"　"+k._caption(entry)
			art=food
		elif _picking:
			var hint:=Icon.new()
			hint.attach(cell,"餐点",36.,0.)
			hint.modulate=Color("ae805e67")
			hint.set_anchors_preset(Control.PRESET_TOP_LEFT)
			art=hint
			cell.tooltip_text="把选中的菜移到"+slot
		if _picking:
			cell.accessibility_name=slot+"，"+(title if item>=0 else "空位")+("，已装好" if locked.has(i) else "")
		_pictures.append(art)
		var label:Label=k._ui.label(self,title,21 if _phone else 16,PINE if item>=0 else "9a7354")
		label.mouse_filter=MOUSE_FILTER_IGNORE
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font",Folio.RoundFace)
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text=true
		_labels.append(label)
	resized.connect(_place)
	_place()

func _hover(i:int)->void:
	_over=i
	queue_redraw()

func _leave(i:int)->void:
	if _over==i:
		_over=-1
		queue_redraw()

func _caption_height()->float:
	return 34. if _phone else 26.

func _zoom()->float:
	return maxf(0.,minf(size.x/PAPER.x,(size.y-_caption_height())/PAPER.y))

func _origin(zoom:float)->Vector2:
	return Vector2(roundf((size.x-PAPER.x*zoom)*.5),roundf((size.y-_caption_height()-PAPER.y*zoom)*.5))

func _place()->void:
	var z:=_zoom()
	if z<=0. or _cells.size()!=3:return
	var origin:=_origin(z)
	for i in 3:
		var rect:Rect2=SLOTS[i]
		var cell:=_cells[i]
		cell.position=(origin+rect.position*z).round()
		cell.size=(rect.size*z).round()
		var art:=_pictures[i]
		if art:
			var extent:=minf(cell.size.x,cell.size.y)
			var d:=roundf(extent*(1.02 if _filled.has(i) else .36))
			art.size=Vector2.ONE*d
			art.position=((cell.size-art.size)*.5).round()
		var caption:=_labels[i]
		var w:=minf(size.x/3.,146.*z)
		caption.size=Vector2(w,_caption_height())
		caption.position=Vector2(roundf(origin.x+rect.get_center().x*z-w*.5),size.y-_caption_height())
	queue_redraw()

func glide_from(source:int)->void:
	if source==_active or _active not in range(3) or source not in range(3):return
	if not is_inside_tree():return
	# 只移动摆盘图，热区始终是最终格位。换两份菜时一高一低地错开。
	_flight=create_tween()
	_flight.tween_method(_glide.bind(source),0.,1.,.27).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _glide(t:float,source:int)->void:
	for index:int in [_active,source]:
		if not _filled.has(index):continue
		var picture:=_pictures[index]
		var previous:=source if index==_active else _active
		var from:=_cells[previous].get_rect().get_center()
		var to:=_cells[index].get_rect().get_center()
		var rise:=sin(PI*t)
		var path:=from.lerp(to,t)+Vector2(0.,rise*(-23. if index==_active else 15.))
		picture.position=(path-_cells[index].position-picture.size*.5).round()
		picture.pivot_offset=picture.size*.5
		picture.scale=Vector2.ONE*(1.+rise*(.055 if index==_active else -.08))
		picture.rotation=rise*signf(to.x-from.x)*.06

func _round(rect:Rect2,r:int,fill:String,edge:="",width:=0)->void:
	var skin:=StyleBoxFlat.new()
	skin.bg_color=Color(fill)
	skin.set_corner_radius_all(r)
	skin.corner_detail=14
	if width>0:
		skin.border_color=Color(edge)
		skin.set_border_width_all(width)
	draw_style_box(skin,rect)

func _line(a:Vector2,b:Vector2,paint:String,width:=1.)->void:
	draw_line(a,b,Color(paint),width,true)

func _dot(p:Vector2,r:float,paint:String)->void:
	draw_circle(p,r,Color(paint),true,-1.,true)

func _oval(p:Vector2,rx:float,ry:float,tilt:float,paint:String)->void:
	var pts:=PackedVector2Array()
	for i in 28:
		var a:=TAU*float(i)/28.
		pts.append(p+Vector2(rx*cos(a),ry*sin(a)).rotated(tilt))
	draw_colored_polygon(pts,Color(paint))
	pts.append(pts[0])
	draw_polyline(pts,Color(paint),.7,true)

func _arc(p:Vector2,r:float,start:float,end:float,color:String,width:=2.)->void:
	draw_arc(p,r,start,end,20,Color(color),width,true)

func _heart(p:Vector2,r:float,paint:String)->void:
	var pts:=PackedVector2Array()
	for i in 36:
		var a:=TAU*float(i)/36.
		var s:=sin(a)
		pts.append(p+r*Vector2(s*s*s,-(13*cos(a)-5*cos(2*a)-2*cos(3*a)-cos(4*a))/16.))
	draw_colored_polygon(pts,Color(paint))

# 斜放的棉布巾只在篮边露出一截，色块叠加形成经纬格。
func _napkin(z:float,origin:Vector2)->void:
	var color:="cf514c" if _kind==WICKER else ("7cb49b" if _kind==RABBIT else "6487b3")
	draw_set_transform(origin+Vector2(240,114)*z,-.074,Vector2.ONE*z)
	_round(Rect2(-225,-91,451,188),18,"81513722")
	_round(Rect2(-226,-94,452,188),17,"fff4d9","dfb47c",1)
	for x in range(-211,221,18):_line(Vector2(x,-93),Vector2(x,93),color+"50",9.)
	for y in range(-78,90,18):_line(Vector2(-225,y),Vector2(225,y),color+"50",9.)
	_round(Rect2(-221,-89,442,178),14,"00000000",color+"9e",1)
	draw_set_transform(origin,0.,Vector2.ONE*z)

func _base()->void:
	for n in 4:
		var shadow:=TRAY.grow(float(7-2*n))
		shadow.position+=Vector2(1.2,5.)
		_round(shadow,49-n*2,"5a311011")
	if _kind==RABBIT:
		for side in [-1.,1.]:
			var p:=Vector2(240.+side*29.,19.)
			_oval(p,12.5,18.,side*.43,"803633")
			_oval(p,10.,15.5,side*.43,"ffb2a8")
			_oval(p,5.5,12.,side*.43,"fff3dc")
	var rim:String={WICKER:"e6a952",RABBIT:"ef8b8a",HOME:"65b6a3"}[_kind]
	var dark:String={WICKER:"814529",RABBIT:"9d4348",HOME:"285d56"}[_kind]
	var bright:String={WICKER:"ffdc8c",RABBIT:"ffd6c7",HOME:"c2edd6"}[_kind]
	_round(Rect2(20,24,440,188),45,dark,"603627",2)
	_round(TRAY,44,rim,dark,2)
	_round(TRAY.grow(-3),41,"00000000",bright,2)
	_round(TRAY.grow(-13),31,dark,dark,2)
	_round(TRAY.grow(-16),28,"c17a39" if _kind==WICKER else dark)
	if _kind==WICKER:_braid()
	else:
		for x in range(75,417,16):
			_dot(Vector2(x,28),1.8,bright)
			if abs(x-240)>33:_dot(Vector2(x,197),1.8,bright)
		for x in [28,452]:
			for y in range(68,169,16):_dot(Vector2(x,y),1.8,bright)
		_arc(Vector2(66,65),38,3.45,4.53,"fff4d6ca",3.)
		_arc(Vector2(415,66),39,4.89,5.87,"fff4d6ca",2.)

# 篾条沿着篮沿绕一圈。转角的交错压线和直边同宽。
func _weave(p:Vector2,t:Vector2,n:int)->void:
	var across:=Vector2(-t.y,t.x)
	var a:=p-t*3.6-across*4.5
	var b:=p+t*3.6+across*4.5
	_line(a,b,"ae622d",5.3)
	_line(a-t*1.2,b-t*1.2,"ffce74" if n%2 else "f8b756",3.65)
	_line(a-t*2.2,b-t*2.2,"ffe49d",1.18)

func _braid()->void:
	for signum in [-1,1]:
		var y:=28. if signum==1 else 197.
		for i in 36:
			_weave(Vector2(70+i*9.7,y),Vector2(signum,0),i)
		var x:=451. if signum==1 else 29.
		for i in 10:
			_weave(Vector2(x,68+i*9.9),Vector2(0,signum),i)
	for j in 4:
		var center:Vector2=[Vector2(65,64),Vector2(415,64),Vector2(415,161),Vector2(65,161)][j]
		for k in 6:
			var rad:=PI+PI*.5*(j+(k+.5)/6.)
			var dir:=Vector2(cos(rad),sin(rad))
			_weave(center+dir*36.,Vector2(-dir.y,dir.x),k)
	for x in [104,374]:
		for y in [28,197]:
			_round(Rect2(x-7,y-8,14,16),3,"ba6b2c","7d4229",1)
			for s in [-4,0,4]:
				_line(Vector2(x+s,y-7),Vector2(x+s,y+7),"ffe19b",2.4)

func _divider(x:float)->void:
	if _kind==WICKER:
		_round(Rect2(x-5.,36,10,153),4,"b67434","9f582c",1)
		_round(Rect2(x-4.,36,8,152),4,"f3bb63")
		_line(Vector2(x-2.,39),Vector2(x-2.,185),"ffe398",1.7)
		for y in [48.,166.]:
			_round(Rect2(x-6.,y,12,10),2,"c3813d","844227",1)
			for s in [2,5,8]:_line(Vector2(x-5.,y+s),Vector2(x+5.,y+s),"ffdf8c",1.6)
	else:
		_round(Rect2(x-4.,36,8,153),3,"ffcabc" if _kind==RABBIT else "a6e0ca")
		_line(Vector2(x-2.,40),Vector2(x-2.,185),CREAM,1.4)

func _leaf(p:Vector2,r:float,angle:float)->void:
	var end:=Vector2.RIGHT.rotated(angle)*r
	var tint:="81af6c" if _kind!=HOME else "549983"
	_oval(p+end*.46,end.length()*.54,r*.235,angle,"42694b")
	_oval(p+end*.46,end.length()*.51,r*.204,angle,tint)
	_line(p,p+end*.86,"d9e89a",1.2)

func _lining(i:int)->void:
	var hole:Rect2=SLOTS[i]
	var selected:=_active==i
	var edge:="a56932" if _kind==WICKER else ("bf6560" if _kind==RABBIT else "498579")
	var field:="fff1cd" if _kind==WICKER else ("fff4e6" if _kind==RABBIT else "f1f4de")
	var r:=19 if i==0 else 25
	_round(hole,r,"71371145")
	var well:=hole.grow(-1)
	well.position.y+=2.
	well.size.y-=2.
	_round(well,r,field,edge,1)
	_round(well.grow(-3),r-2,"00000000","fffff1ac",2)
	var center:=hole.get_center()
	# 空篮格保留垫纸纹路，取走成品后不会还留一块菜影。
	for j in range(-3,4):
		for n in range(-2,3):
			var p:=center+Vector2(16*n+4*(j%2),17*j)
			if _filled.has(i) and p.distance_to(center)<41:continue
			if _kind==RABBIT:
				_heart(p,2.1,"e7968233")
			elif _kind==HOME:
				_dot(p,1.7,"639d9045")
			else:
				_line(p-Vector2(2,2),p+Vector2(2,2),"be803333",1.2)
				_line(p+Vector2(-2,2),p+Vector2(2,-2),"be803333",1.2)
	if _filled.has(i):
		var side:=1. if i==2 else -1.
		var sprig:=center+Vector2((hole.size.x*.5-17.)*side,54.)
		_leaf(sprig,26.,-PI*.5-side*.1)
		_leaf(sprig,23.,-PI*.5-side*.86)
		_leaf(sprig,21.,-PI*.5-side*1.43)
		_dot(sprig,4.,"c5523e")
		_dot(sprig-Vector2(1,1),1.3,"ffc8a3")
	elif _picking:
		for j in 18:
			_arc(center,33.,TAU*j/18.,TAU*(j+.58)/18.,"ac7e4f94",1.8)
		var add:=center+Vector2(21,22)
		_dot(add,10.,"fdf6e5")
		_dot(add,8.5,"87ac8a")
		_line(add+Vector2(-4,0),add+Vector2(4,0),CREAM,1.9)
		_line(add+Vector2(0,-4),add+Vector2(0,4),CREAM,1.9)
	if selected or _over==i or (_picking and _cells[i].has_focus()):
		_round(well.grow(-2.),r-1,"00000000",PINE if selected else "d88940",3 if selected else 2)
	if selected or _locked.has(i):
		var mark:=hole.position+Vector2(17,17)
		_dot(mark,12.,"fff8e5")
		_dot(mark,10.,PINE if selected else "996540")
		if selected:
			draw_polyline(PackedVector2Array([mark+Vector2(-5,0),mark+Vector2(-1,4),mark+Vector2(5,-4)]),Color(CREAM),2.6,true)
		else:
			_arc(mark+Vector2(0,-1),3.6,PI,TAU,CREAM,1.6)
			_round(Rect2(mark-Vector2(5,1),Vector2(10,7)),2,CREAM)
			_dot(mark+Vector2(0,2),1.4,"986540")

func _clasp()->void:
	var p:=Vector2(240,201)
	if _kind==RABBIT:
		_round(Rect2(211,189,58,27),12,"9f5050")
		_round(Rect2(212,188,56,26),12,"fff3d6","b55a57",2)
		for signum in [-1,1]:
			_dot(p+Vector2(10*signum,-1),2.4,"613f36")
			_oval(p+Vector2(16*signum,3),3.5,2.,0.,"ef9a98")
			_arc(p+Vector2(3*signum,1),3.,0.,PI,"794035",1.6)
		_heart(p-Vector2(0,2),2.6,"ca554b")
	else:
		var trim:="af5837" if _kind==WICKER else "2f7267"
		_round(Rect2(220,189,40,28),10,"693518")
		_round(Rect2(220,187,40,28),10,trim,"642f20",1)
		_round(Rect2(222,189,36,24),8,"00000000","ffe6a9",1)
		for side in [-1,1]:_dot(p+Vector2(side*13.,0.),1.65,"ffdea2")
		_heart(p-Vector2(0,1),6.5,"fff3ce")

func _draw()->void:
	var z:=_zoom()
	if z<=0.:return
	var origin:=_origin(z)
	_napkin(z,origin)
	_base()
	for i in 3:_lining(i)
	for x in [158.5,321.5]:_divider(x)
	_clasp()
