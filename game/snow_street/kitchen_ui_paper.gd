extends Control
## 纸页上的二维小插画。图与纸签都让出手势，滑动仍由外层手帐接收。
const Folio=preload("res://snow_street/journal_folio.gd")
const Warm=preload("res://snow_street/ui/warm_ui.gd")
const Plate=preload("res://snow_street/kitchen_print.gd")
const Ingredients=preload("res://snow_street/kitchen_ingredients.gd")
const Icons=preload("res://snow_street/daily_icons.gd")
var motif:="汤锅"

## 选食材和选摊货沿用上手时的食物图。整行仍是原按钮，图案不截获点按或滚动。
static func stock_line(b:Button,phone:bool,item:String,plan:Dictionary={},cut:=false,compact:=false,selected:=false)->void:
	var d:float=(54. if phone else 41.) if compact else (71. if phone else 56.)
	var inset:=9. if compact else 13.
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text=true
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y=d+(13. if phone else 9.)
	b.add_theme_font_size_override("font_size",(23 if phone else 16) if compact else (25 if phone else 18))
	b.add_theme_color_override("font_color",Color(Folio.PINE if selected else "573d32"))
	b.add_theme_color_override("font_hover_color",Color(Folio.PINE))
	b.add_theme_color_override("font_pressed_color",Color("fff9e6"))
	for mode in ["normal","hover","pressed","disabled"]:
		var fill:String={"normal":"DCEEE3" if selected else "FFF9F1","hover":"FCE9D7","pressed":"E88846","disabled":"EDE6DA"}[mode]
		var style:=Folio.box(fill,"B5D6C2" if selected else "DEC9AE",18,6,1)
		style.set_border_width_all(2)
		style.border_width_bottom=3
		style.content_margin_left=d+inset*2.
		b.add_theme_stylebox_override(mode,style)
	b.add_theme_color_override("font_pressed_color",Color("3A2415"))
	b.add_theme_color_override("font_color",Color(Folio.PINE if selected else "4A3525"))
	var stamp:Control
	if not plan.is_empty():
		var dish:=Plate.new()
		dish.setup(plan,cut,phone,true)
		stamp=dish
	elif item!="":
		var food:=Ingredients.new()
		food.icon_item=item
		stamp=food
	else:
		Icons.new().attach(b,"手作",d,inset)
		return
	stamp.name="StockIcon"
	stamp.mouse_filter=Control.MOUSE_FILTER_IGNORE
	b.add_child(stamp)
	stamp.anchor_top=.5
	stamp.anchor_bottom=.5
	stamp.position=Vector2(inset,b.size.y*.5-d*.5)
	stamp.size=Vector2.ONE*d

static func gap(ui,height:=9)->void:
	var pad:=Control.new()
	pad.mouse_filter=Control.MOUSE_FILTER_IGNORE
	pad.custom_minimum_size.y=height*(1.25 if ui.phone else 1.)
	ui.content.add_child(pad)

static func link(ui,parent:Control,caption:String,fn:Callable)->Button:
	var b:Button=ui.button(parent,caption,fn,false)
	Folio.dress(b,false,ui.phone,17)
	b.mouse_filter=Control.MOUSE_FILTER_PASS
	b.add_theme_stylebox_override("normal",Folio.box("00000000","00000000",18,12,5))
	b.add_theme_stylebox_override("hover",Folio.box("F3E7D4","DEC9AE",18,12,5))
	b.add_theme_color_override("font_color",Color("3B6E52"))
	b.add_theme_font_size_override("font_size",22 if ui.phone else 18)
	b.custom_minimum_size.y=64 if ui.phone else 44
	return b

func tile(ui,parent:Control,kind:String,caption:String,fn:Callable)->void:
	motif=kind
	var b:Button=ui.button(parent,caption,fn,false)
	Folio.dress(b,false,ui.phone,18)
	b.mouse_filter=Control.MOUSE_FILTER_PASS
	b.custom_minimum_size.y=103 if ui.phone else 78
	var offset:int=100 if ui.phone else 68
	var warm:=kind=="蛋糕"
	for mode in ["normal","hover","pressed"]:
		var style:=Folio.box(("f9e6d9" if warm else "e2eee1") if mode=="normal" else ("ffe7ba" if mode=="hover" else "794938"),"dcbfa1" if warm else "aac7af",12,8,6)
		style.content_margin_left=offset
		b.add_theme_stylebox_override(mode,style)
	b.add_theme_font_override("font",Folio.Marker)
	b.add_theme_color_override("font_color",Color("883e35" if warm else Folio.PINE))
	b.add_child(self)
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	offset_left=6
	offset_right=offset-2

# 小萝卜磁贴和标签共用第一行，配方图标与整个纸面都不抢滚动手势。
static func _magnet(ui,row:Control,caption:String,fn:Callable)->void:
	var b:Button=ui.button(row,caption,fn,false)
	b.name="FridgeMagnet"
	b.size_flags_horizontal=Control.SIZE_SHRINK_END
	b.mouse_filter=MOUSE_FILTER_PASS
	Folio.dress(b,false,ui.phone,16)
	b.add_theme_font_size_override("font_size",22 if ui.phone else 16)
	var edge:=40. if ui.phone else 27.
	for mode in ["normal","hover","pressed","disabled"]:
		var fill:String={"normal":"f6e3bc","hover":"ffdc9e","pressed":"8d4539","disabled":"eee8da"}[mode]
		var border:=Folio.box(fill,"dcb37b",13,9,2)
		border.content_margin_left=edge+9.
		b.add_theme_stylebox_override(mode,border)
	Icons.new().attach(b,"菜园",edge,4.)

func note(ui,kind:String,tag:String,title:String,body:String,meal:Dictionary={},magnet:="",press:=Callable())->void:
	motif=kind
	var paper:=PanelContainer.new()
	var bg:=Warm.make_box(Warm.GOLD_SOFT,Color("E9C87E"),20,2,19 if ui.phone else 16,15 if ui.phone else 12)
	bg.border_width_left=6
	bg.border_color=Color("E88846")
	paper.add_theme_stylebox_override("panel",bg)
	paper.mouse_filter=MOUSE_FILTER_PASS
	ui.content.add_child(paper)
	var row:=HBoxContainer.new()
	row.mouse_filter=MOUSE_FILTER_PASS
	paper.add_child(row)
	var copy:=VBoxContainer.new()
	copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	copy.alignment=BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation",7 if ui.phone else 5)
	row.add_child(copy)
	if magnet!="" and press.is_valid():
		var head:=HBoxContainer.new()
		head.mouse_filter=MOUSE_FILTER_PASS
		copy.add_child(head)
		var where:Label=ui.label(head,tag,22 if ui.phone else 16,"a15039")
		where.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		where.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		where.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		where.mouse_filter=MOUSE_FILTER_IGNORE
		_magnet(ui,head,magnet,press)
		tag=""
	for line in [[tag,22 if ui.phone else 16,"a15039"],[title,33 if ui.phone else 25,Folio.PINE],[body,23 if ui.phone else 17,"694b37"]]:
		if line[0]=="":continue
		var l:Label=ui.label(copy,line[0],line[1],line[2])
		l.add_theme_font_override("font",Folio.RoundFace if line[0]==body else Folio.Marker)
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter=MOUSE_FILTER_IGNORE
	custom_minimum_size=Vector2(184,158) if ui.phone else Vector2(127,116)
	mouse_filter=MOUSE_FILTER_IGNORE
	row.add_child(self)
	if not meal.is_empty():
		motif="成品"
		var dish:=Plate.new()
		dish.setup(meal,false,ui.phone)
		dish.custom_minimum_size=Vector2.ZERO
		add_child(dish)
		dish.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _oval(p:Vector2,rx:float,ry:float,paint:String)->void:
	var pts:=PackedVector2Array()
	for i in 40:pts.append(p+Vector2(cos(TAU*i/40.)*rx,sin(TAU*i/40.)*ry))
	draw_colored_polygon(pts,Color(paint))

func _line(a:Vector2,b:Vector2,paint:String,width:=3.)->void:
	draw_line(a,b,Color(paint),width,true)

func _fruit(p:Vector2)->void:
	_oval(p,10,11,"c94b40")
	_oval(p+Vector2(-3,-3),5,5,"eb7560")
	_oval(p+Vector2(-4,-10),6,2.8,"507956")
	_line(p+Vector2(0,-8),p+Vector2(4,-14),"477555",3.)
	for v in [Vector2(-5,-4),Vector2(2,1),Vector2(-3,5),Vector2(5,-5)]:_oval(p+v,1,1.3,"ffdf8d")

func _carrot(p:Vector2)->void:
	for x in [-9,1,10]:_line(p,p+Vector2(x,-13+abs(x)*.4),"438164",5.)
	draw_colored_polygon(PackedVector2Array([p+Vector2(-10,1),p+Vector2(10,1),p+Vector2(-12,32)]),Color("e57b36"))
	_oval(p+Vector2(0,1),10,6,"fa9d48")
	_line(p+Vector2(-9,6),p+Vector2(-3,8),"bc5a29",2.)
	_line(p+Vector2(-9,13),p+Vector2(-6,14),"bc5a29",2.)

func _draw()->void:
	if motif=="成品" or size.x<=0. or size.y<=0.:return
	var scale_by:=minf(size.x/138.,size.y/112.)
	draw_set_transform(size*.5,0,Vector2.ONE*scale_by)
	_oval(Vector2(1,36),57,9,"d7b988")
	if motif=="蛋糕":
		for layer in [[23,"b9633b"],[18,"f0b95c"],[12,"fffbeb"],[7,"d46761"],[1,"f4c36d"],[-7,"fffced"]]:
			_oval(Vector2(0,layer[0]),47,17,layer[1])
		for i in 6:_oval(Vector2(-35+i*14,2+6*sin(i*PI/5)),7,7,"fffced")
		for x in [-24,2,27]:_fruit(Vector2(x,-18+abs(x)*.29))
		_line(Vector2(-11,-10),Vector2(-11,-43),"58a79c",5.)
		_oval(Vector2(-11,-48),4,6,"ed9d3a")
	elif motif=="摊车" or motif=="顾客":
		for x in [-39,39]:
			_line(Vector2(x,-32),Vector2(x,24),"885334",5.)
			_oval(Vector2(x,34),10,10,"795035")
			_oval(Vector2(x,34),5,5,"f1be71")
		for i in 7:
			var col:="cb5545" if i%2==0 else "fffbdf"
			draw_rect(Rect2(-52.5+15*i,-39,15,20),Color(col))
			_oval(Vector2(-45+i*15,-19),7.5,7,col)
		_carrot(Vector2(-21,1))
		_fruit(Vector2(1,4))
		_fruit(Vector2(19,3))
		draw_rect(Rect2(-45,6,90,23),Color("377564"))
		_line(Vector2(-49,6),Vector2(49,6),"9e603c",6.)
		for x in range(-36,43,12):_line(Vector2(x,10),Vector2(x,28),"63967d",3.)
		_line(Vector2(-45,19),Vector2(45,19),"63967d",3.)
	elif motif=="纸包":
		draw_rect(Rect2(-39,-20,78,52),Color("c78b50"))
		draw_rect(Rect2(-43,-26,86,17),Color("e4aa69"))
		_line(Vector2(0,-26),Vector2(0,32),"b64442",10.)
		for x in [-12,12]:
			_oval(Vector2(x,-34),14,9,"b64442")
			_oval(Vector2(x,-34),8,4,"fcf0d8")
		_oval(Vector2(0,-26),7,7,"de6554")
	else:
		_line(Vector2(-57,1),Vector2(47,1),"804d3b",8.)
		_oval(Vector2(-5,4),42,34,"a24638")
		_oval(Vector2(-5,0),42,33,"cf5743")
		_oval(Vector2(-5,-5),44,16,"fff9e9")
		_oval(Vector2(-5,-4),40,12,"ea993a")
		_line(Vector2(7,-4),Vector2(39,-40),"814a30",7.)
		_oval(Vector2(39,-40),8,10,"a16137")
		for x in [-26,-14,-5]:_oval(Vector2(x,-4+sin(x)*4),5,3,"66814b" if x==-14 else "fff1b0")
		for x in [-24,-8,8]:
			draw_arc(Vector2(x,-31),8,-1.2,1.28,14,Color("cf9c69"),2.,true)
		_carrot(Vector2(46,3))
		_oval(Vector2(-28,17),3,3,"ffd0a5")
		_line(Vector2(-23,20),Vector2(-16,23),"ffd0a5",3.)
