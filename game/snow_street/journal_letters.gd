extends RefCounted
## 「约好了」右页的自绘纸品素材：邮票、和纸胶带、定稿头像圆贴与纸纹。
## 只做视觉装饰与排版容器，全部装饰忽略鼠标，不改数据与交互。

const FACE:Texture2D = preload("res://snow_street/badges.res")
const WHO_ACCENT:Array = [Color("ed8581"),Color("82bac4"),Color("e7b257"),Color("b99cc8"),Color("a1bd73")]
const HERO_ID:Dictionary = {"Nobi":0,"Bobo":1,"Bibi":2,"Banban":3,"Yesbi":4}

const K_STAMP:=0
const K_TAPE:=1
const K_PAPER:=2
const K_FACE:=3
const K_RIBBON:=4
const K_ICON:=5
const K_VIGNETTE:=6
const K_STICKER:=7

static func speaker_of(s:String)->int:
	for key in HERO_ID:
		if s.begins_with(key):return HERO_ID[key]
	return 0

static func label(parent:Node,ui,text:String,pt:int,color:String,heavy:=false)->Label:
	var l:Label=ui.label(parent,text,pt,color)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing",2)
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if heavy:l.add_theme_font_override("font",ui.bold)
	return l

static func stamp(parent:Node,motif:int,dim:Vector2=Vector2(80,92),angle:float=-0.05)->Control:
	var d:=Doodle.new()
	d.kind=K_STAMP
	d.variant=motif
	d.tilt=angle
	d.custom_minimum_size=dim
	d.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	if parent!=null:parent.add_child(d)
	return d

static func face(parent:Node,hero:int,diam:float=34.0)->Control:
	var d:=Doodle.new()
	d.kind=K_FACE
	d.who=clampi(hero,0,4)
	d.custom_minimum_size=Vector2(diam,diam)
	d.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	d.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if parent!=null:parent.add_child(d)
	return d

static func ribbon(parent:Node,col:Color,seal:=false)->Control:
	var d:=Doodle.new()
	d.kind=K_RIBBON
	d.variant=1 if seal else 0
	d.tint=col
	d.custom_minimum_size=Vector2(20,24) if seal else Vector2(14,24)
	d.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	d.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if parent!=null:parent.add_child(d)
	return d

static func icon(parent:Node,icon_kind:int,dim:Vector2=Vector2(22,22))->Control:
	var d:=Doodle.new()
	d.kind=K_ICON
	d.variant=icon_kind
	d.custom_minimum_size=dim
	d.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	d.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if parent!=null:parent.add_child(d)
	return d

static func vignette(parent:Control,motif:String,phone:bool)->void:
	if parent==null:return
	var d:=Doodle.new()
	d.kind=K_VIGNETTE
	d.variant=0 if motif=="mail" else 1
	d.custom_minimum_size=Vector2(320.0,202.0 if phone else 188.0)
	d.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	d.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	d.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(d)

static func sticker(parent:Control,key:String,phone:bool)->void:
	if parent==null:return
	var d:=Doodle.new()
	d.kind=K_STICKER
	d.sticker_key=key
	var dim:=96.0 if phone else 80.0
	d.custom_minimum_size=Vector2(dim,dim)
	d.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	d.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	d.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(d)

static func paper_card(parent:Node,bg:String,border:String,margins:Vector4,paper_variant:int=0)->PanelContainer:
	var p:=PanelContainer.new()
	p.mouse_filter=Control.MOUSE_FILTER_PASS
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(bg)
	s.set_corner_radius_all(3)
	s.set_border_width_all(1)
	s.border_color=Color(border)
	s.anti_aliasing=true
	s.shadow_size=5
	s.shadow_offset=Vector2(1.2,2.6)
	s.shadow_color=Color(0.22,0.14,0.07,0.17)
	s.content_margin_left=margins.x
	s.content_margin_top=margins.y
	s.content_margin_right=margins.z
	s.content_margin_bottom=margins.w
	p.add_theme_stylebox_override("panel",s)
	var grain:=Doodle.new()
	grain.kind=K_PAPER
	grain.variant=paper_variant
	grain.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	grain.size_flags_vertical=Control.SIZE_EXPAND_FILL
	p.add_child(grain)
	if parent!=null:parent.add_child(p)
	return p

static func add_tape(card:PanelContainer,tape_variant:int)->void:
	var d:=Doodle.new()
	d.kind=K_TAPE
	d.variant=tape_variant
	card.add_child(d)


class Doodle extends Control:
	const DailyIcons=preload("res://snow_street/daily_icons.gd")
	const FACE_TEX:Texture2D=preload("res://snow_street/badges.res")
	const ACCENTS:Array=[Color("ed8581"),Color("82bac4"),Color("e7b257"),Color("b99cc8"),Color("a1bd73")]
	const COCOA:=Color("4d3528")
	const SNOW:=Color("fffdf9")
	const SNOW_LINE:=Color("a9c9d8")
	var kind:int=0
	var variant:int=0
	var who:int=0
	var tilt:float=0.0
	var tint:Color=Color("d89b3d")
	var sticker_key:String=""

	func _init()->void:
		mouse_filter=Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _rrect(r:Rect2,fill:Color,line_col:Color=Color(0,0,0,0),w:float=0.0,rad:float=6.0)->void:
		var b:=StyleBoxFlat.new()
		b.bg_color=fill
		b.set_corner_radius_all(int(rad))
		b.anti_aliasing=true
		if w>0.0:
			b.set_border_width_all(maxi(1,roundi(w)))
			b.border_color=line_col
		draw_style_box(b,r)

	func _ellipse_pts(c:Vector2,rx:float,ry:float,n:int=26)->PackedVector2Array:
		var pts:=PackedVector2Array()
		for i in n:
			var a:=TAU*float(i)/float(n)
			pts.append(c+Vector2(cos(a)*rx,sin(a)*ry))
		return pts

	func _ellipse(c:Vector2,rx:float,ry:float,fill:Color,line_col:Color=Color(0,0,0,0),w:float=1.3)->void:
		var pts:=_ellipse_pts(c,rx,ry)
		draw_colored_polygon(pts,fill)
		if w>0.0:
			pts.append(pts[0])
			draw_polyline(pts,line_col,w,true)

	func _star(c:Vector2,r:float,col:Color)->void:
		var pts:=PackedVector2Array()
		for i in 10:
			var rr:=r if i%2==0 else r*0.45
			pts.append(c+Vector2.UP.rotated(i*PI/5.0)*rr)
		draw_colored_polygon(pts,col)

	func _heart(c:Vector2,r:float,col:Color)->void:
		var pts:=PackedVector2Array()
		for i in 28:
			var t:=TAU*float(i)/28.0
			var x:=16.0*pow(sin(t),3)
			var y:=-(13.0*cos(t)-5.0*cos(2.0*t)-2.0*cos(3.0*t)-cos(4.0*t))
			pts.append(c+Vector2(x,y)*(r/16.0))
		draw_colored_polygon(pts,col)

	func _wave(c:Vector2,w:float,h:float,col:Color,width:float=1.5)->void:
		var pts:=PackedVector2Array()
		for i in 17:
			var f:=float(i)/16.0
			pts.append(Vector2(c.x+f*w,c.y+sin(f*TAU*0.85)*h))
		draw_polyline(pts,col,width,true)

	func _tape(c:Vector2,w:float,h:float,ang:float,col:Color,style:int)->void:
		draw_set_transform(c,ang,Vector2.ONE)
		var teeth:=6
		var poly:=PackedVector2Array()
		for i in range(teeth+1):
			poly.append(Vector2(-w*0.5+(2.2 if i%2==1 else 0.0),-h*0.5+h*float(i)/float(teeth)))
		for i in range(teeth,-1,-1):
			poly.append(Vector2(w*0.5-(2.2 if i%2==1 else 0.0),-h*0.5+h*float(i)/float(teeth)))
		var sh:=PackedVector2Array()
		for p in poly:sh.append(p+Vector2(0.8,1.6))
		draw_colored_polygon(sh,Color(0.22,0.14,0.06,0.13))
		draw_colored_polygon(poly,Color(col.r,col.g,col.b,0.74))
		if style==0:
			var x:float=-w*0.5+5.0
			while x<w*0.5-8.0:
				draw_line(Vector2(x,-h*0.5+2.0),Vector2(x+4.5,h*0.5-2.0),Color(1,0.99,0.94,0.32),2.2,true)
				x+=8.0
		elif style==1:
			var yy:float=-h*0.5+4.5
			while yy<h*0.5-2.0:
				var xx:float=-w*0.5+6.0
				while xx<w*0.5-4.0:
					draw_circle(Vector2(xx,yy),1.45,Color(1,0.99,0.95,0.42),true,-1.0,true)
					xx+=9.0
				yy+=6.5
		draw_line(Vector2(-w*0.5+3.5,-h*0.5+1.4),Vector2(w*0.5-3.5,-h*0.5+1.4),Color(1,1,1,0.22),1.0,true)
		draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)

	func _draw()->void:
		match kind:
			0:_draw_stamp()
			1:_draw_tape_layer()
			2:_draw_paper()
			3:_draw_face()
			4:_draw_ribbon()
			5:_draw_icon()
			6:_draw_vignette()
			7:_draw_sticker()

	func _draw_tape_layer()->void:
		var sx:=maxf(size.x,80.0)
		match variant:
			0:_tape(Vector2(clampf(sx*0.24,58.0,145.0),-13.0),88.0,20.0,-0.08,Color("e5b34e"),0)
			1:_tape(Vector2(clampf(sx*0.72,maxf(40.0,sx-168.0),maxf(60.0,sx-52.0)),-13.0),84.0,20.0,0.07,Color("d97a7c"),1)
			2:_tape(Vector2(sx*0.5,-12.5),74.0,18.0,-0.065,Color("d97a7c"),1)
			3:_tape(Vector2(sx*0.5,-12.5),74.0,18.0,0.075,Color("70a9ba"),0)
			_:pass

	func _draw_paper()->void:
		var w:=size.x
		var h:=size.y
		if w<4.0 or h<4.0:return
		var yy:=26.0
		while yy<h-2.0:
			draw_line(Vector2(2.0,yy),Vector2(w-2.0,yy),Color(0.30,0.47,0.40,0.075),1.0,true)
			yy+=23.0
		for i in 24:
			var px:=fmod(float(i*73+variant*29+11),w-4.0)+2.0
			var py:=fmod(float(i*41+variant*17+7),h-4.0)+2.0
			draw_circle(Vector2(px,py),0.85,Color(0.42,0.30,0.16,0.05),true,-1.0,true)
		if variant==1 and w>90.0 and h>70.0:
			_heart(Vector2(w-16.0,h-13.0),9.0,Color(0.76,0.33,0.35,0.09))

	func _draw_face()->void:
		var c:=size*0.5
		var r:=minf(size.x,size.y)*0.5
		if r<4.0:return
		var accent:Color=ACCENTS[clampi(who,0,4)]
		draw_circle(c+Vector2(0.0,2.0),r+0.6,Color(0.22,0.14,0.08,0.16),true,-1.0,true)
		draw_circle(c,r,Color("fffdf8"),true,-1.0,true)
		draw_arc(c,r-0.9,0.0,TAU,44,accent.lerp(Color("8a5a3c"),0.2),1.4,true)
		draw_circle(c,r*0.86,accent.lerp(Color("fff8ea"),0.62),true,-1.0,true)
		var side:=r*2.04
		draw_texture_rect_region(FACE_TEX,Rect2(c.x-side*0.5,c.y-side*0.55,side,side),Rect2(who*192,0,192,192))
		# 右下角一枚小小的蜂蜜星贴纸点
		draw_circle(c+Vector2(r*0.64,r*0.64),r*0.23,Color("fffaf0"),true,-1.0,true)
		_star(c+Vector2(r*0.64,r*0.64),r*0.18,Color("d99b3d"))

	func _draw_ribbon()->void:
		var c:=size*0.5
		if variant==1:
			draw_circle(c+Vector2(0,1.4),9.2,Color(0.22,0.12,0.08,0.18),true,-1.0,true)
			draw_circle(c,9.0,Color("b54148"),true,-1.0,true)
			draw_circle(c,7.0,Color("c9575d"),true,-1.0,true)
			draw_arc(c,7.0,0.0,TAU,28,Color("e59a98"),0.9,true)
			_heart(c+Vector2(0,0.5),4.4,Color("fff4df"))
		else:
			var pts:=PackedVector2Array([c+Vector2(-5,-11),c+Vector2(5,-11),c+Vector2(5,9),c+Vector2(0,4.5),c+Vector2(-5,9)])
			var sh:=PackedVector2Array()
			for p in pts:sh.append(p+Vector2(0.8,1.4))
			draw_colored_polygon(sh,Color(0.22,0.14,0.08,0.15))
			draw_colored_polygon(pts,tint)
			pts.append(pts[0])
			draw_polyline(pts,tint.darkened(0.25),1.0,true)
			draw_circle(c+Vector2(0,-5.5),1.7,Color("ffe8ad"))

	func _draw_icon()->void:
		var c:=size*0.5
		var s:=minf(size.x,size.y)/22.0
		draw_set_transform(c,0.0,Vector2.ONE*s)
		match variant:
			0:# 胡萝卜币小图标
				var body:=PackedVector2Array([Vector2(-5.5,-2.5),Vector2(5.5,-2.5),Vector2(1.2,9.5),Vector2(-1.5,9.5)])
				draw_colored_polygon(body,Color("e58b3c"))
				draw_polyline(PackedVector2Array([body[0],body[3],body[2],body[1]]),Color("9d5324"),1.2,true)
				draw_line(Vector2(-2,-1),Vector2(1.5,6),Color("f8be73"),1.2,true)
				draw_line(Vector2(-2.5,0.8),Vector2(0.5,0.8),Color("b8622a"),1.0,true)
				draw_line(Vector2(-1.2,4.0),Vector2(1.6,4.0),Color("b8622a"),1.0,true)
				draw_colored_polygon(PackedVector2Array([Vector2(0,-2),Vector2(-6,-8),Vector2(-1,-7)]),Color("4e8c5a"))
				draw_colored_polygon(PackedVector2Array([Vector2(0,-2),Vector2(6,-9),Vector2(2,-6)]),Color("65a46c"))
				draw_colored_polygon(PackedVector2Array([Vector2(0,-2),Vector2(-1,-10),Vector2(1.5,-7)]),Color("3d7a4b"))
			1:# 新芽小提示
				draw_line(Vector2(0,8),Vector2(0,-3),Color("3f7359"),1.6,true)
				_ellipse(Vector2(-4.5,-3.5),4.5,2.6,Color("77ab7b"),Color("3f7359"),1.0)
				_ellipse(Vector2(4.5,-5.0),4.5,2.6,Color("5e9768"),Color("3f7359"),1.0)
				draw_circle(Vector2(0,8.5),2.0,Color("d99b3d"))
			2:# 南街购物袋贴纸
				draw_circle(Vector2.ZERO,11.0,Color("fff5dc"),true,-1.0,true)
				draw_arc(Vector2.ZERO,10.2,0.0,TAU,32,Color("d9a24b"),1.1,true)
				_rrect(Rect2(-6.5,-4.5,13,12),Color("e3b464"),Color("8d5b2c"),1.1,1.5)
				draw_arc(Vector2(0,-4.5),3.4,PI,TAU,14,Color("6c4527"),1.5,true)
				_star(Vector2(0,1.5),3.2,Color("b54449"))
				_heart(Vector2(6.8,-6.5),3.2,Color("d26b6e"))
			3:# 四角星
				_star(Vector2.ZERO,8.5,Color("e0a33f"))
				draw_circle(Vector2.ZERO,2.0,Color("fff1c9"))
			4:# 已完成的小勾圆章
				draw_circle(Vector2(0,1.0),9.2,Color(0.2,0.25,0.15,0.12),true,-1.0,true)
				draw_circle(Vector2.ZERO,9.0,Color("4f8a68"),true,-1.0,true)
				draw_arc(Vector2.ZERO,7.2,0.0,TAU,28,Color("cde8cf"),1.0,true)
				draw_polyline(PackedVector2Array([Vector2(-4,0.2),Vector2(-1.2,3.2),Vector2(4.2,-3.0)]),Color("fffaf0"),2.2,true)
		draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)

	func _draw_stamp()->void:
		var field_bg:Color=[Color("f8e6be"),Color("dceef2"),Color("fae4d8"),Color("e3eedf")][clampi(variant,0,3)]
		var edge_col:Color=[Color("b57a33"),Color("3d7c98"),Color("b54845"),Color("507b5d")][clampi(variant,0,3)]
		var w:=minf(size.x-8.0,82.0)
		var h:=minf(size.y-8.0,92.0)
		var sc:=minf(w/78.0,h/90.0)
		draw_set_transform(size*0.5,tilt,Vector2.ONE*sc)
		# 在 80x88 的票面坐标内绘制，先画齿孔阴影与底纸
		var base:=Rect2(-36,-42,72,84)
		_rrect(Rect2(base.position+Vector2(1.8,2.6),base.size),Color(0.22,0.14,0.07,0.15),Color(0,0,0,0),0.0,1.0)
		_rrect(base,Color("fffdf7"),Color("e3d5bc"),0.8,1.0)
		for i in range(10):
			var px:float=-32.4+float(i)*7.2
			draw_circle(Vector2(px,-41.5),3.1,Color("fffdf7"),true,-1.0,true)
			draw_circle(Vector2(px,41.5),3.1,Color("fffdf7"),true,-1.0,true)
		for i in range(11):
			var py:float=-38.5+float(i)*7.6
			draw_circle(Vector2(-35.5,py),3.1,Color("fffdf7"),true,-1.0,true)
			draw_circle(Vector2(35.5,py),3.1,Color("fffdf7"),true,-1.0,true)
		# 票面内框与细齿线
		_rrect(Rect2(-29.5,-35.5,59,71),field_bg,edge_col,1.2,2.0)
		for i in range(12):
			var dx:float=-25.0+float(i)*4.5
			draw_line(Vector2(dx,-32.5),Vector2(dx+2.0,-32.5),Color(edge_col,0.45),0.9,true)
		# 左上角三颗小星代替面值字样
		_star(Vector2(-23.5,-29.5),2.3,Color(edge_col,0.85))
		_star(Vector2(-17.5,-29.5),1.7,Color(edge_col,0.65))
		match clampi(variant,0,3):
			0:_motif_bear()
			1:_motif_hockey()
			2:_motif_drums()
			3:_motif_spoon()
		# 右上角淡淡的邮戳与波浪销票线
		var pm:=Color(0.55,0.25,0.24,0.36)
		draw_arc(Vector2(21,-22),10.5,0.2,TAU-0.7,32,pm,1.1,true)
		draw_arc(Vector2(21,-22),7.6,0.4,TAU-0.4,28,pm,0.9,true)
		_wave(Vector2(14,-10),18,1.0,pm,1.0)
		_wave(Vector2(15,-6.5),18,1.0,pm,1.0)
		draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)

	func _motif_bear()->void:
		var line:=Color("6b4425")
		draw_circle(Vector2(0,3),23.0,Color("b7d8cf"),true,-1.0,true)
		# 耳朵
		for ex in [-11.5,11.5]:
			draw_circle(Vector2(ex,-13.5),7.6,Color("d99b4f"),true,-1.0,true)
			draw_arc(Vector2(ex,-13.5),7.6,0,TAU,28,line,1.5,true)
			draw_circle(Vector2(ex,-13.5),4.0,Color("f4cf94"),true,-1.0,true)
		# 身体与小脚
		_ellipse(Vector2(0,15),14.5,11.5,Color("d19046"),line,1.5)
		_ellipse(Vector2(-10,24),5.5,4.2,Color("e2a557"),line,1.4)
		_ellipse(Vector2(10,24),5.5,4.2,Color("e2a557"),line,1.4)
		_ellipse(Vector2(10,24),2.8,1.8,Color("5b96bd"),Color(0,0,0,0),0.0)
		# 头
		draw_circle(Vector2(0,-4),16.5,Color("e5ab5c"),true,-1.0,true)
		draw_arc(Vector2(0,-4),16.5,0,TAU,36,line,1.6,true)
		draw_arc(Vector2(-4,-7),11.0,3.6,4.9,14,Color("f6cb8b"),2.0,true)
		# 腮红、口鼻
		draw_circle(Vector2(-10.5,0),3.0,Color(0.93,0.53,0.47,0.45),true,-1.0,true)
		draw_circle(Vector2(10.5,0),3.0,Color(0.93,0.53,0.47,0.45),true,-1.0,true)
		draw_circle(Vector2(0,0.5),7.0,Color("fbe7c1"),true,-1.0,true)
		draw_arc(Vector2(0,0.5),7.0,0,TAU,24,Color("9c6938"),0.9,true)
		draw_circle(Vector2(-5.6,-4.5),1.85,Color("3e2718"),true,-1.0,true)
		draw_circle(Vector2(5.6,-4.5),1.85,Color("3e2718"),true,-1.0,true)
		draw_circle(Vector2(-6.2,-5.1),0.6,Color("fffaf0"),true,-1.0,true)
		draw_circle(Vector2(5.0,-5.1),0.6,Color("fffaf0"),true,-1.0,true)
		_ellipse(Vector2(0,-1.2),2.8,2.0,Color("4b2e1d"))
		draw_arc(Vector2(-2.2,2.6),2.2,0.2,1.6,8,line,1.0,true)
		draw_arc(Vector2(2.2,2.6),2.2,1.5,2.9,8,line,1.0,true)
		# 小爪子与旁边的小蓝拖鞋彩蛋
		_ellipse(Vector2(-15,13),4.5,5.5,Color("e2a557"),line,1.3)
		_ellipse(Vector2(15,13),4.5,5.5,Color("e2a557"),line,1.3)
		_rrect(Rect2(-27,16,10,5.5),Color("5b96bd"),Color("2f5b7a"),1.0,2.5)
		_star(Vector2(-23,-18),3.0,Color("e0a43a"))

	func _motif_hockey()->void:
		# 冰场桌面与红蓝中线
		_rrect(Rect2(-20,-29,40,58),Color("fcfdfb"),Color("3b6e80"),2.2,7.0)
		draw_line(Vector2(-18,0),Vector2(18,0),Color("c9534f"),1.6,true)
		draw_arc(Vector2.ZERO,8.0,0,TAU,32,Color("3c80a6"),1.4,true)
		draw_circle(Vector2.ZERO,2.0,Color("3c80a6"))
		draw_arc(Vector2(0,-27),8.5,0,PI,20,Color("c9534f"),1.4,true)
		draw_arc(Vector2(0,27),8.5,PI,TAU,20,Color("3c80a6"),1.4,true)
		# 球轨迹虚线
		for i in 5:
			var f:=float(i)/5.0
			draw_circle(Vector2(-11+f*22,-15+f*22),1.0,Color(0.85,0.62,0.2,0.6),true,-1.0,true)
		# 两枚击球手与球
		_striker(Vector2(-9,15),Color("3f88b5"),Color("24506b"))
		_striker(Vector2(10,-14),Color("d4514c"),Color("7d2928"))
		draw_circle(Vector2(2.5,4.5),4.4,Color(0.1,0.15,0.18,0.16),true,-1.0,true)
		draw_circle(Vector2(2,3.5),4.0,Color("364048"),true,-1.0,true)
		draw_arc(Vector2(2,3.5),4.0,0,TAU,20,Color("1e262b"),1.0,true)
		draw_circle(Vector2(1.2,2.7),1.6,Color("d9e4e8"),true,-1.0,true)
		_star(Vector2(-13,-21),2.6,Color("e3ab43"))

	func _striker(c:Vector2,col:Color,line:Color)->void:
		draw_circle(c+Vector2(0,1.5),7.6,Color(0.1,0.15,0.2,0.14),true,-1.0,true)
		draw_circle(c,7.4,col,true,-1.0,true)
		draw_arc(c,7.4,0,TAU,28,line,1.4,true)
		draw_arc(c,5.4,3.4,5.2,12,col.lightened(0.35),1.4,true)
		draw_circle(c,3.4,Color("f4fafc"),true,-1.0,true)
		draw_arc(c,3.4,0,TAU,20,line,1.1,true)
		draw_circle(c,1.5,col.darkened(0.12),true,-1.0,true)

	func _motif_drums()->void:
		# 纸屑与小音符星
		_star(Vector2(-21,-22),3.2,Color("d99b3d"))
		_star(Vector2(21,-25),2.8,Color("c9534f"))
		draw_circle(Vector2(0,-26),1.8,Color("4e8c78"))
		draw_circle(Vector2(-24,6),1.5,Color("4e8c78"))
		# 鼓槌（先画棒身后画鼓面更显层次）
		draw_line(Vector2(-22,-24),Vector2(-5,-4),Color("6e472a"),3.4,true)
		draw_line(Vector2(-22,-24),Vector2(-5,-4),Color("e3b671"),2.2,true)
		draw_line(Vector2(22,-26),Vector2(9,-2),Color("6e472a"),3.4,true)
		draw_line(Vector2(22,-26),Vector2(9,-2),Color("e3b671"),2.2,true)
		_drum(Vector2(11,8),Color("3c7cae"),Color("2b5e8a"),11.5)
		_drum(Vector2(-10,11),Color("c94745"),Color("9c2f30"),12.0)
		# 鼓槌圆头露在鼓面上方
		draw_circle(Vector2(-5,-4),2.8,Color("f2cf8a"),true,-1.0,true)
		draw_arc(Vector2(-5,-4),2.8,0,TAU,16,Color("8a5b30"),1.0,true)
		draw_circle(Vector2(9,-2),2.8,Color("f2cf8a"),true,-1.0,true)
		draw_arc(Vector2(9,-2),2.8,0,TAU,16,Color("8a5b30"),1.0,true)
		# 敲响的小弧线
		draw_arc(Vector2(-10,-2),14.0,3.5,4.35,12,Color("c9534f"),1.3,true)
		draw_arc(Vector2(12,-6),13.0,4.5,5.3,12,Color("3c7cae"),1.3,true)

	func _drum(c:Vector2,col:Color,dark:Color,rw:float)->void:
		var top:=c.y-6.0
		var bot:=c.y+10.0
		var body:=PackedVector2Array([
			Vector2(c.x-rw,top),Vector2(c.x+rw,top),Vector2(c.x+rw,bot),Vector2(c.x-rw,bot)
		])
		draw_colored_polygon(body,col)
		draw_colored_polygon(PackedVector2Array([Vector2(c.x+rw*0.35,top),Vector2(c.x+rw,top),Vector2(c.x+rw,bot),Vector2(c.x+rw*0.35,bot)]),dark)
		draw_polyline(PackedVector2Array([body[0],body[1],body[2],body[3],body[0]]),dark.darkened(0.28),1.3,true)
		for fx in [-0.62,0.0,0.62]:
			var x:float=c.x+rw*fx
			draw_line(Vector2(x,top+1.5),Vector2(x,bot-1.0),Color("f4d488"),1.2,true)
			draw_circle(Vector2(x,top+2.0),1.4,Color("d99b3d"))
		_ellipse(Vector2(c.x,bot),rw,4.4,col.darkened(0.08),dark.darkened(0.3),1.2)
		_ellipse(Vector2(c.x,top),rw,4.8,Color("fff4dc"),dark.darkened(0.3),1.4)
		draw_arc(Vector2(c.x,top),rw*0.72,PI+0.3,TAU-0.3,16,Color("ffffff"),1.1,true)

	func _motif_spoon()->void:
		# 热气与节奏小音符
		_wave(Vector2(-19,-19),8,1.8,Color(0.45,0.56,0.49,0.48),1.4)
		draw_polyline(PackedVector2Array([Vector2(-19,-21),Vector2(-20,-26),Vector2(-16,-28),Vector2(-15,-23)]),Color(0.45,0.56,0.49,0.45),1.4,true)
		draw_circle(Vector2(12,-21),2.2,Color("b84a47"))
		draw_line(Vector2(13.8,-22),Vector2(13.8,-29),Color("b84a47"),1.5,true)
		draw_line(Vector2(13.8,-29),Vector2(19,-27),Color("b84a47"),1.5,true)
		draw_circle(Vector2(17.2,-19.2),2.2,Color("b84a47"))
		draw_line(Vector2(19,-20.5),Vector2(19,-27),Color("b84a47"),1.5,true)
		# 木勺斜倚碗边
		draw_line(Vector2(23,-14),Vector2(10,10),Color("6c4527"),7.4,true)
		draw_line(Vector2(23,-14),Vector2(10,10),Color("bd854a"),5.6,true)
		draw_line(Vector2(21.5,-12.5),Vector2(11.5,6),Color("e3b87d"),1.3,true)
		# 碗足与碗身
		_rrect(Rect2(-8,23,16,5),Color("c56d4c"),Color("74422c"),1.1,2.0)
		var bowl:=PackedVector2Array()
		for i in 25:
			var a:=PI*float(i)/24.0
			bowl.append(Vector2(cos(a)*22.0,12.0+sin(a)*14.5))
		draw_colored_polygon(bowl,Color("f7ecd5"))
		bowl.append(bowl[0])
		draw_polyline(bowl,Color("744a30"),1.6,true)
		# 碗身红条纹
		var stripe:=PackedVector2Array([Vector2(-18.5,17),Vector2(18.5,17),Vector2(16.8,20.5),Vector2(-16.8,20.5)])
		draw_colored_polygon(stripe,Color("c94f48"))
		# 汤面与碗沿
		_ellipse(Vector2(0,12),22.0,6.4,Color("d99a3d"),Color("744a30"),1.4)
		_ellipse(Vector2(0,12),19.2,4.8,Color("f0b95c"),Color(0,0,0,0),0.0)
		_ellipse(Vector2(-5,11.5),7.0,1.7,Color("f8d58a"),Color(0,0,0,0),0.0)
		# 勺头搭在汤面上
		draw_set_transform(Vector2(9,7),-0.35,Vector2.ONE)
		_ellipse(Vector2.ZERO,6.2,7.6,Color("c48d52"),Color("6c4527"),1.3)
		_ellipse(Vector2(-1,-0.5),3.8,4.8,Color("a8733b"),Color(0,0,0,0),0.0)
		draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)

	# ── 手帐小景插画（纯展示） ─────────────────────────────

	func _vig_sc()->float:
		return minf(size.x/320.0,size.y/174.0)

	func _vig_origin()->Vector2:
		return size*0.5+Vector2(0.0,2.0)

	func _rp(p:Vector2,o:Vector2,a:float)->Vector2:
		return o+p.rotated(a)

	func _tp(pts:PackedVector2Array,o:Vector2,a:float)->PackedVector2Array:
		var out:=PackedVector2Array()
		for p in pts:out.append(o+p.rotated(a))
		return out

	func _rr_local(r:Rect2,rad:float)->PackedVector2Array:
		var pts:=PackedVector2Array()
		var centers:Array=[
			[Vector2(r.position.x+r.size.x-rad,r.position.y+rad),-PI*0.5],
			[Vector2(r.position.x+r.size.x-rad,r.position.y+r.size.y-rad),0.0],
			[Vector2(r.position.x+rad,r.position.y+r.size.y-rad),PI*0.5],
			[Vector2(r.position.x+rad,r.position.y+rad),PI]
		]
		for c in centers:
			var cc:Vector2=c[0]
			var a0:float=c[1]
			for j in 5:
				var a:=a0+PI*0.5*float(j)/4.0
				pts.append(cc+Vector2(cos(a),sin(a))*rad)
		return pts

	func _poly(pts:PackedVector2Array,fill:Color,line:Color,w:float)->void:
		if fill.a>0.0:draw_colored_polygon(pts,fill)
		if w>0.0 and pts.size()>1:
			var closed:=pts.duplicate()
			closed.append(pts[0])
			draw_polyline(closed,line,w,true)

	func _bez(p0:Vector2,p1:Vector2,p2:Vector2,p3:Vector2,steps:int=32)->PackedVector2Array:
		var pts:=PackedVector2Array()
		for i in range(steps+1):
			var t:=float(i)/float(steps)
			var u:=1.0-t
			pts.append(p0*(u*u*u)+p1*(3.0*u*u*t)+p2*(3.0*u*t*t)+p3*(t*t*t))
		return pts

	func _burst(c:Vector2,r:float,ir:float,tips:int,fill:Color,line:Color,w:float)->void:
		var pts:=PackedVector2Array()
		for i in tips*2:
			var rr:=r if i%2==0 else ir
			var a:=-PI*0.5+PI*float(i)/float(tips)
			pts.append(c+Vector2(cos(a),sin(a))*rr)
		_poly(pts,fill,line,w)

	func _arch(cx:float,bottom:float,r:float,shoulder:float,arch_h:float)->PackedVector2Array:
		var pts:=PackedVector2Array()
		pts.append(Vector2(cx-r,bottom))
		for i in 21:
			var a:=PI+PI*float(i)/20.0
			pts.append(Vector2(cx+cos(a)*r,bottom-shoulder+sin(a)*arch_h))
		pts.append(Vector2(cx+r,bottom))
		return pts

	func _snow_bank(c:Vector2,rx:float,ry:float)->void:
		_ellipse(c+Vector2(0.0,1.6),rx,ry,Color(0.38,0.55,0.64,0.13),Color(0,0,0,0),0.0)
		_ellipse(c,rx,ry,SNOW,SNOW_LINE,1.4)
		var shade:=PackedVector2Array()
		for i in 15:
			var a:=PI*0.18+PI*0.64*float(i)/14.0
			shade.append(c+Vector2(cos(a)*rx*0.82,sin(a)*ry*0.80))
		draw_polyline(shade,Color(0.78,0.88,0.93,0.85),2.0,true)

	func _footprints(start:Vector2,dir:Vector2,count:int)->void:
		var d:=dir.normalized()
		var n:=Vector2(-d.y,d.x)
		var ang:=atan2(d.y,d.x)
		var print_local:=_rr_local(Rect2(-1.7,-2.9,3.4,5.8),1.7)
		for i in count:
			var p:=start+d*(float(i)*11.0)
			for side in [-1.0,1.0]:
				var sf:=float(side)
				var foot:Vector2=p+n*(sf*4.0)+d*(sf*1.6)
				_poly(_tp(print_local,foot,ang),Color(0.66,0.80,0.87,0.82),Color(0,0,0,0),0.0)

	func _draw_vignette()->void:
		var sc:=_vig_sc()
		if sc<=0.01:return
		draw_set_transform(_vig_origin(),0.0,Vector2.ONE*sc)
		if variant==0:_vignette_mail()
		else:_vignette_camera()
		draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)

	func _vignette_mail()->void:
		var sc:=_vig_sc()
		# 雪地软丘与三串小脚印
		_snow_bank(Vector2(-32,55),98,16)
		_snow_bank(Vector2(62,58),82,14)
		_footprints(Vector2(-126,65),Vector2(1.0,-0.14),4)
		_footprints(Vector2(50,61),Vector2(1.0,0.18),3)
		_footprints(Vector2(-66,73),Vector2(1.0,-0.08),2)
		# 信箱本地坐标：木桩、隧道箱身与前门、斜露的爱心信、弧形箱盖雪
		var m_origin:=_vig_origin()+Vector2(-4.0,-7.0)*sc
		draw_set_transform(m_origin,-0.03,Vector2.ONE*sc)
		_rrect(Rect2(-7,4,14,54),Color("aa7141"),COCOA,2.0,2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(2,6),Vector2(5.5,6),Vector2(5.5,56),Vector2(2,56)]),Color(0.33,0.19,0.08,0.22))
		draw_line(Vector2(-2.5,20),Vector2(-2.5,52),Color(0.33,0.19,0.08,0.28),1.1,true)
		_rrect(Rect2(-20,1,40,8),Color("bd814c"),COCOA,1.8,2.0)
		# 侧向延伸的箱身（比前门略高略右，形成 3/4 体积）
		_poly(_arch(10,12,28,13,24),Color("a83239"),COCOA,2.2)
		draw_line(Vector2(25,-14),Vector2(25,7),Color(0.88,0.36,0.36,0.38),3.0,true)
		# 前门与细高光圈
		var front:=_arch(-10,12,27,12,23)
		_poly(front,Color("cc4147"),COCOA,2.2)
		var rim:=PackedVector2Array()
		for i in 21:
			var a:=PI+0.16+(PI-0.32)*float(i)/20.0
			rim.append(Vector2(-10+cos(a)*23.5,-11+sin(a)*19.5))
		draw_polyline(rim,Color("e87d79"),1.6,true)
		draw_line(Vector2(-30,7),Vector2(10,7),Color(0.45,0.1,0.12,0.35),1.2,true)
		# 斜插出的信封（先投信口阴影，再信纸与蜡封，最后压一点门口红边）
		var ea:=-0.36
		var ec:=Vector2(-11,-8)
		var slot_c:=ec+Vector2(0,11).rotated(ea)
		_poly(_tp(_rr_local(Rect2(-21,-4,42,8),3),slot_c,ea),Color("692029"),COCOA,1.3)
		_poly(_tp(_rr_local(Rect2(-19,-13,38,26),2),ec,ea),Color("fff6df"),Color("7d5b3b"),1.6)
		draw_line(ec+Vector2(-17.5,-11.5).rotated(ea),ec+Vector2(0,2.5).rotated(ea),Color("c7ab83"),1.2,true)
		draw_line(ec+Vector2(17.5,-11.5).rotated(ea),ec+Vector2(0,2.5).rotated(ea),Color("c7ab83"),1.2,true)
		draw_line(ec+Vector2(-17.5,11.5).rotated(ea),ec+Vector2(-4,3).rotated(ea),Color("dcc7a5"),1.0,true)
		draw_line(ec+Vector2(17.5,11.5).rotated(ea),ec+Vector2(4,3).rotated(ea),Color("dcc7a5"),1.0,true)
		var seal:=ec+Vector2(0,-2.0).rotated(ea)
		draw_circle(seal+Vector2(0.6,1.0),5.8,Color(0.25,0.1,0.08,0.2),true,-1.0,true)
		draw_circle(seal,5.6,Color("b93740"),true,-1.0,true)
		draw_arc(seal,4.2,0,TAU,20,Color("d7686b"),0.9,true)
		_heart(seal,2.8,Color("fff1da"))
		draw_line(slot_c+Vector2(-20,3.2).rotated(ea),slot_c+Vector2(20,3.2).rotated(ea),Color("b1353c"),2.8,true)
		# 小巧蜂蜜色信号旗与黄铜小圆钮
		draw_line(Vector2(31,-6),Vector2(31,-38),COCOA,4.2,true)
		draw_line(Vector2(31,-6),Vector2(31,-38),Color("e9c278"),2.2,true)
		_rrect(Rect2(29,-46,20,13),Color("e8ad42"),COCOA,1.7,2.5)
		draw_line(Vector2(32,-42.5),Vector2(45,-42.5),Color("f9d57f"),1.4,true)
		draw_circle(Vector2(4,1),3.2,Color("e8b34d"),true,-1.0,true)
		draw_arc(Vector2(4,1),3.2,0,TAU,18,COCOA,1.1,true)
		# 弧形箱盖落雪：贴合椭圆顶的厚雪毯，底边微波浪
		var snow_cap:=PackedVector2Array()
		for i in 29:
			var x:float=-31.0+70.0*float(i)/28.0
			var roof_y:float=_roof_y(x)
			snow_cap.append(Vector2(x,roof_y-2.6))
		for i in range(28,-1,-1):
			var x:float=-31.0+70.0*float(i)/28.0
			snow_cap.append(Vector2(x,_roof_y(x)+5.6+sin(x*0.42)*1.5))
		_poly(snow_cap,SNOW,COCOA,1.6)
		var snow_shade:=PackedVector2Array()
		for i in 25:
			var x:float=-27.0+62.0*float(i)/24.0
			snow_shade.append(Vector2(x,_roof_y(x)+3.6+sin(x*0.42)*1.3))
		draw_polyline(snow_shade,Color("c4dfea"),1.8,true)
		# 箱前小雪堆盖住桩脚
		_snow_bank(Vector2(-1,14),34,9)
		# 切回手帐虚拟坐标：画桩脚旁的冬青与飘雪
		draw_set_transform(_vig_origin(),0.0,Vector2.ONE*sc)
		_holly(Vector2(-23,52),0.25)
		_holly(Vector2(17,54),2.75)
		for p in [Vector2(-104,-38),Vector2(-78,-62),Vector2(-52,-52),Vector2(64,-64),Vector2(98,-44),Vector2(122,-14),Vector2(-124,-4),Vector2(80,8),Vector2(110,32),Vector2(-96,20)]:
			draw_circle(p,2.4,SNOW,true,-1.0,true)
			draw_arc(p,2.4,0,TAU,14,SNOW_LINE,0.9,true)
		_star(Vector2(58,-34),4.5,Color("e5ae45"))
		_star(Vector2(-66,-30),3.6,Color("e5ae45"))

	func _roof_y(x:float)->float:
		var u:=clampf((x-6.0)/34.0,-1.0,1.0)
		return -1.5-27.0*sqrt(maxf(0.0,1.0-u*u))

	func _holly(c:Vector2,rot:float)->void:
		var leaf:=PackedVector2Array([Vector2(-12,0),Vector2(-8,-4.5),Vector2(-4,-3.5),Vector2(0,-5.5),Vector2(5,-3.2),Vector2(11,0),Vector2(5,3.2),Vector2(0,5.2),Vector2(-4,3.2),Vector2(-8,4.2)])
		_poly(_tp(leaf,c,rot),Color("3f7a58"),COCOA,1.2)
		draw_line(c+Vector2(cos(rot),sin(rot))*-8,c+Vector2(cos(rot),sin(rot))*8,Color("9dc49b"),1.0,true)
		_poly(_tp(leaf,c+Vector2(3,-3),rot+2.35),Color("4c8b63"),COCOA,1.2)
		for b in [Vector2(0,0),Vector2(6,-2),Vector2(3,5),Vector2(-4,3)]:
			var bp:Vector2=c+b
			draw_circle(bp+Vector2(0.5,1.0),4.0,Color(0.2,0.1,0.05,0.18),true,-1.0,true)
			draw_circle(bp,3.8,Color("c93f45"),true,-1.0,true)
			draw_arc(bp,3.8,0,TAU,16,COCOA,1.0,true)
			draw_circle(bp+Vector2(-1.2,-1.3),1.1,Color("f6a09c"),true,-1.0,true)

	func _vignette_camera()->void:
		var sc:=_vig_sc()
		_snow_bank(Vector2(20,55),128,15)
		# 米黄肩带在相机后方绕出一道柔和弧线
		var cam_o:=_vig_origin()+Vector2(34.0,-6.0)*sc
		var ca:=-0.045
		var cam_l:=cam_o+Vector2(-50,-20).rotated(ca)*sc
		var cam_r:=cam_o+Vector2(50,-20).rotated(ca)*sc
		var c0:=_bez(cam_l,cam_l+Vector2(-22,-52)*sc,cam_r+Vector2(24,-56)*sc,cam_r,36)
		draw_polyline(c0,COCOA,10.0*sc,true)
		draw_polyline(c0,Color("ecd3a4"),7.2*sc,true)
		for i in range(0,34,2):
			draw_line(c0[i],c0[i+1],Color("b98d52"),1.1*sc,true)
		var bi:=10
		var tang:Vector2=(c0[bi+1]-c0[bi-1]).normalized()
		var ba:=atan2(tang.y,tang.x)
		var buckle:=_rr_local(Rect2(-7,-7,14,14),2.5)
		_poly(_tp(buckle,c0[bi],ba),Color("d9a344"),COCOA,1.4*sc)
		_poly(_tp(_rr_local(Rect2(-3.6,-4.6,7.2,9.2),1.2),c0[bi],ba),Color("ecd3a4"),Color(0,0,0,0),0.0)
		draw_line(c0[bi]-tang*5.0,c0[bi]+tang*5.0,COCOA,1.5*sc,true)
		# 松绿复古机身（本地坐标）
		draw_set_transform(cam_o,ca,Vector2.ONE*sc)
		_rrect(Rect2(-56,-36,112,72),Color("265c4e"),COCOA,2.2,10)
		_rrect(Rect2(-52,-12,104,43),Color("235349"),Color(0,0,0,0),0.0,6)
		for gx in range(-46,47,7):
			for gy in range(-7,29,6):
				if Vector2(float(gx)-4.0,float(gy)-5.0).length()<29.5:continue
				draw_circle(Vector2(float(gx),float(gy)),1.0,Color(0.75,0.9,0.82,0.10),true,-1.0,true)
		draw_line(Vector2(-46,30),Vector2(46,30),Color(0.06,0.18,0.14,0.5),1.3,true)
		# 顶盖（上圆角、下平直）
		var top:=PackedVector2Array()
		top.append(Vector2(-56,-12))
		for i in 6:
			var a:=PI+PI*0.5*float(i)/5.0
			top.append(Vector2(-48+cos(a)*8.0,-28+sin(a)*8.0))
		for i in 6:
			var a:=-PI*0.5+PI*0.5*float(i)/5.0
			top.append(Vector2(48+cos(a)*8.0,-28+sin(a)*8.0))
		top.append(Vector2(56,-12))
		_poly(top,Color("f0e6d0"),COCOA,2.0)
		draw_line(Vector2(-45,-32.5),Vector2(43,-32.5),Color("fffaf0"),2.0,true)
		# 取景窗、测距窗、闪光灯窗与卷片杆
		_poly(_tp(_rr_local(Rect2(-68,-36,12,6),2),Vector2.ZERO,0.0),Color("e6dac2"),COCOA,1.4)
		_rrect(Rect2(-42,-31,21,12),Color("fbf5e8"),COCOA,1.3,2.5)
		_rrect(Rect2(-38.5,-28,14,6.5),Color("2d545b"),Color(0,0,0,0),0.0,1.5)
		draw_line(Vector2(-36,-27),Vector2(-32,-23.5),Color("dff4f0"),1.3,true)
		_rrect(Rect2(-16,-30,11,10),Color("3d686d"),COCOA,1.2,2.0)
		draw_circle(Vector2(-12.5,-27),1.3,Color("e6f7f3"),true,-1.0,true)
		_rrect(Rect2(32,-31,17,12),Color("e8dcc3"),COCOA,1.3,2.0)
		draw_line(Vector2(37.5,-29),Vector2(37.5,-21),Color("b5a486"),1.0,true)
		draw_line(Vector2(43.5,-29),Vector2(43.5,-21),Color("b5a486"),1.0,true)
		draw_line(Vector2(34,-25),Vector2(47,-25),Color("b5a486"),1.0,true)
		_rrect(Rect2(15,-41,12,6),Color("dfa948"),COCOA,1.4,2.0)
		draw_circle(Vector2(21,-38.5),2.0,Color("c44343"),true,-1.0,true)
		_star(Vector2(-37,8),4.4,Color("e4ae45"))
		draw_arc(Vector2(-37,8),4.4,0,TAU,16,COCOA,0.9,true)
		draw_circle(Vector2(-37,20),2.2,Color("d14c49"),true,-1.0,true)
		_rrect(Rect2(39,4,7,13),Color("efe5cf"),COCOA,1.2,2.5)
		# 镜头：奶油外环、松绿滚花对焦环、镜片高光与镀膜反光
		var lc:=Vector2(4,5)
		draw_circle(lc+Vector2(0,2.5),28.0,Color(0.05,0.12,0.1,0.22),true,-1.0,true)
		draw_circle(lc,27.0,Color("f0e5ce"),true,-1.0,true)
		draw_arc(lc,27.0,0,TAU,48,COCOA,2.2,true)
		draw_circle(lc,22.5,Color("1d473c"),true,-1.0,true)
		draw_arc(lc,22.5,0,TAU,40,Color("122b24"),1.3,true)
		for i in 28:
			var a:=TAU*float(i)/28.0
			draw_line(lc+Vector2(cos(a),sin(a))*19.7,lc+Vector2(cos(a),sin(a))*22.0,Color("4d8c78"),1.15,true)
		draw_circle(lc,18.0,Color("132b27"),true,-1.0,true)
		draw_arc(lc,18.0,0,TAU,36,Color("c7b794"),1.1,true)
		draw_circle(lc,14.5,Color("1b525b"),true,-1.0,true)
		draw_circle(lc+Vector2(1.5,1.5),11.5,Color("28717d"),true,-1.0,true)
		draw_circle(lc+Vector2(3.5,3.5),8.0,Color("19444d"),true,-1.0,true)
		draw_arc(lc,10.8,PI*1.06,PI*1.42,18,Color("dcf8f2"),2.8,true)
		draw_line(lc+Vector2(-7.8,-2.8),lc+Vector2(-4.8,-6.8),Color("ffffff"),1.6,true)
		draw_circle(lc+Vector2(-5.6,-6.6),1.5,Color("ffffff"),true,-1.0,true)
		draw_circle(lc+Vector2(7.0,7.0),1.4,Color("9ad8dc"),true,-1.0,true)
		# 快门星光与周围小闪星
		draw_set_transform(_vig_origin(),0.0,Vector2.ONE*sc)
		var flash_pos:=Vector2(34,-6)+Vector2(40.5,-25).rotated(ca)
		var burst_c:=flash_pos+Vector2(27,-17)
		_burst(burst_c,20.0,7.2,8,Color("f6c54f"),COCOA,1.7)
		_burst(burst_c,11.0,4.2,8,Color("fff6da"),Color(0,0,0,0),0.0)
		for i in 8:
			var a:=TAU*float(i)/8.0+0.2
			draw_line(burst_c+Vector2(cos(a),sin(a))*23.0,burst_c+Vector2(cos(a),sin(a))*27.5,Color("e0a338"),1.5,true)
		_burst(Vector2(130,-36),6.0,2.0,4,Color("f4c85c"),COCOA,1.0)
		_burst(Vector2(78,-80),5.0,1.8,4,Color("f4c85c"),COCOA,1.0)
		# 两张叠起来的空相纸，手绘雪松
		_photo(Vector2(-101,25),-0.14,0)
		_photo(Vector2(-60,33),-0.04,1)

	func _photo(o:Vector2,ang:float,kind_photo:int)->void:
		_poly(_tp(_rr_local(Rect2(-28.5,-33,62,74),2.0),o,ang),Color(0.24,0.16,0.08,0.15),Color(0,0,0,0),0.0)
		_poly(_tp(_rr_local(Rect2(-31,-37,62,74),2.0),o,ang),Color("fffdf8"),COCOA,1.6)
		_poly(_tp(_rr_local(Rect2(-24,-30,48,48),1.5),o,ang),Color("e4efe9"),Color("d5c6ad"),1.0)
		# 相纸内的小雪地
		_poly(_tp(PackedVector2Array([Vector2(-23,9),Vector2(-12,5),Vector2(2,7),Vector2(14,4),Vector2(23,8),Vector2(23,17),Vector2(-23,17)]),o,ang),SNOW,Color("b9d4e1"),1.0)
		if kind_photo==0:
			_cedar(o,ang,Vector2(-7,10),0.82,false)
			_cedar(o,ang,Vector2(10,12),0.58,true)
		else:
			_cedar(o,ang,Vector2(0,11),1.0,true)
			_star(o+Vector2(0,-21.2).rotated(ang),3.4,Color("e4ae45"))
		for sp in [Vector2(-16,-21),Vector2(14,-22),Vector2(-11,-14)]:
			draw_circle(o+sp.rotated(ang),1.3,Color("ffffff"),true,-1.0,true)
		# 底部留白就是相纸白边，不加文字

	func _cedar(o:Vector2,ang:float,base:Vector2,s:float,cool:bool)->void:
		_poly(_tp(_rr_local(Rect2(-2.6*s+base.x,-5*s+base.y,5.2*s,9*s),1.0),o,ang),Color("8d5b37"),COCOA,1.0)
		var greens:Array=[Color("2f6753") if cool else Color("36705a"),Color("3f7e66") if cool else Color("488268"),Color("569475") if cool else Color("5c977b")]
		var tiers:Array=[
			[base.y,19.0*s,16.0*s],
			[base.y-9.5*s,15.0*s,14.5*s],
			[base.y-18.0*s,10.5*s,13.0*s]
		]
		for i in 3:
			var yb:float=tiers[i][0]
			var w:float=tiers[i][1]
			var h:float=tiers[i][2]
			var bough:=PackedVector2Array([
				Vector2(base.x,yb-h),Vector2(base.x+w*0.42,yb-h*0.52),Vector2(base.x+w*0.72,yb-h*0.36),Vector2(base.x+w,yb),
				Vector2(base.x+w*0.66,yb-1.6*s),Vector2(base.x+w*0.34,yb+1.0*s),Vector2(base.x,yb-1.2*s),
				Vector2(base.x-w*0.34,yb+1.0*s),Vector2(base.x-w*0.66,yb-1.6*s),Vector2(base.x-w,yb),
				Vector2(base.x-w*0.72,yb-h*0.36),Vector2(base.x-w*0.42,yb-h*0.52)
			])
			_poly(_tp(bough,o,ang),greens[i],COCOA,1.25)
			# 每层枝头积雪
			var cap:=PackedVector2Array([
				Vector2(base.x,yb-h+0.8),Vector2(base.x+w*0.46,yb-h*0.50),Vector2(base.x+w*0.24,yb-h*0.44),Vector2(base.x,yb-h*0.58),Vector2(base.x-w*0.24,yb-h*0.44),Vector2(base.x-w*0.46,yb-h*0.50)
			])
			_poly(_tp(cap,o,ang),Color("fffdf9"),Color("c2dce8"),0.7)

	# ── 信纸左侧九枚蜡笔风小贴纸（纯展示、透明底） ─────────────

	func _draw_sticker()->void:
		var sc:=minf(size.x,size.y)/80.0
		if sc<=0.01:return
		draw_set_transform(size*0.5,0.0,Vector2.ONE*sc)
		match sticker_key:
			"栗色小熊":_pet_bear()
			"赤狐":_pet_fox()
			"三花猫":_pet_cat()
			"大熊猫":_pet_panda()
			"垂耳犬":_pet_dog()
			"花栗鼠":_pet_chipmunk()
			"globe":_item_globe()
			"lamps":_item_lamps()
			"tea":_item_tea()
		draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)

	func _mx(pts:PackedVector2Array)->PackedVector2Array:
		var out:=PackedVector2Array()
		for p in pts:out.append(Vector2(-p.x,p.y))
		return out

	func _star_poly(c:Vector2,r:float,ir:float)->PackedVector2Array:
		var pts:=PackedVector2Array()
		for i in 10:
			var rr:=r if i%2==0 else ir
			pts.append(c+Vector2.UP.rotated(i*PI/5.0)*rr)
		return pts

	func _eye(c:Vector2,r:float)->void:
		draw_circle(c,r,Color("35231b"),true,-1.0,true)
		draw_circle(c+Vector2(-r*0.32,-r*0.34),r*0.34,Color("fffaf2"),true,-1.0,true)
		draw_circle(c+Vector2(r*0.30,r*0.28),r*0.16,Color("fffaf2"),true,-1.0,true)

	func _iris_eye(c:Vector2,r:float,iris:Color)->void:
		draw_circle(c,r+1.1,iris,true,-1.0,true)
		draw_circle(c,r,Color("2f211b"),true,-1.0,true)
		draw_circle(c+Vector2(-r*0.30,-r*0.34),r*0.34,Color("fffaf2"),true,-1.0,true)
		draw_circle(c+Vector2(r*0.28,r*0.28),r*0.15,Color("fffaf2"),true,-1.0,true)

	func _blush(c:Vector2,rx:float,alpha:float=0.5)->void:
		_ellipse(c,rx,rx*0.62,Color(0.95,0.56,0.56,alpha),Color(0,0,0,0),0.0)

	func _mouth_w(c:Vector2,w:float)->void:
		draw_line(c+Vector2(0,-2.2),c,Color(COCOA,0.85),1.3,true)
		var l:=_bez(c,c+Vector2(-w*0.12,w*0.65),c+Vector2(-w*0.62,w*0.80),c+Vector2(-w*0.95,w*0.18),8)
		var r:=_bez(c,c+Vector2(w*0.12,w*0.65),c+Vector2(w*0.62,w*0.80),c+Vector2(w*0.95,w*0.18),8)
		draw_polyline(l,COCOA,1.45,true)
		draw_polyline(r,COCOA,1.45,true)

	func _pet_bear()->void:
		for ex in [-21.0,21.0]:
			var ec:=Vector2(ex,-20)
			draw_circle(ec,10.2,Color("a66838"),true,-1.0,true)
			draw_arc(ec,10.2,0,TAU,32,COCOA,2.0,true)
			draw_circle(ec,5.8,Color("e6b883"),true,-1.0,true)
		_ellipse(Vector2(0,-1),27.0,25.0,Color("b97643"),COCOA,2.2)
		draw_arc(Vector2(0,-3),22.0,PI*1.12,PI*1.88,24,Color("d3935d"),3.0,true)
		# 蜡笔感毛色短笔触
		draw_polyline(_bez(Vector2(-20,-2),Vector2(-18,2),Vector2(-16,5),Vector2(-12,7),8),Color(0.45,0.24,0.11,0.26),1.5,true)
		draw_polyline(_bez(Vector2(20,-2),Vector2(18,2),Vector2(16,5),Vector2(12,7),8),Color(0.45,0.24,0.11,0.26),1.5,true)
		_blush(Vector2(-16.5,3),4.8)
		_blush(Vector2(16.5,3),4.8)
		_ellipse(Vector2(0,7),11.2,8.6,Color("f7e2bc"),Color("9b6539"),1.2)
		_ellipse(Vector2(0,4.2),3.7,2.7,Color("432a1b"))
		draw_circle(Vector2(-1.1,3.5),0.85,Color("fff7ea"),true,-1.0,true)
		_eye(Vector2(-10.2,-5),3.7)
		_eye(Vector2(10.2,-5),3.7)
		_mouth_w(Vector2(0,10.2),3.5)
		# 蜂蜜金小围巾配莓果细条
		_rrect(Rect2(-20,20,40,9.5),Color("e4a843"),COCOA,1.8,4.5)
		_rrect(Rect2(1,26,9,9.5),Color("e4a843"),COCOA,1.5,2.5)
		draw_line(Vector2(3.2,26.5),Vector2(3.2,34),Color("b84247"),1.8,true)
		draw_circle(Vector2(-1,24.8),4.8,Color("ecb656"),true,-1.0,true)
		draw_arc(Vector2(-1,24.8),4.8,0,TAU,24,COCOA,1.5,true)

	func _pet_fox()->void:
		var ear_l:=PackedVector2Array([Vector2(-24,-13),Vector2(-29,-33),Vector2(-9.5,-23)])
		_poly(ear_l,Color("df6930"),COCOA,2.0)
		_poly(_mx(ear_l),Color("df6930"),COCOA,2.0)
		_poly(PackedVector2Array([Vector2(-23.5,-18),Vector2(-26.5,-28.5),Vector2(-15.5,-22.5)]),Color("f8d8b6"),Color(0,0,0,0),0.0)
		_poly(_mx(PackedVector2Array([Vector2(-23.5,-18),Vector2(-26.5,-28.5),Vector2(-15.5,-22.5)])),Color("f8d8b6"),Color(0,0,0,0),0.0)
		_poly(PackedVector2Array([Vector2(-27.2,-26.5),Vector2(-29,-33),Vector2(-20.2,-28.4)]),Color("4d3026"),Color(0,0,0,0),0.0)
		_poly(_mx(PackedVector2Array([Vector2(-27.2,-26.5),Vector2(-29,-33),Vector2(-20.2,-28.4)])),Color("4d3026"),Color(0,0,0,0),0.0)
		var face:=PackedVector2Array([
			Vector2(-16,-24),Vector2(-6,-27),Vector2(6,-27),Vector2(16,-24),Vector2(23,-17),Vector2(26,-6),Vector2(28,2),
			Vector2(23,9),Vector2(17,16),Vector2(8,22),Vector2(0,25),Vector2(-8,22),Vector2(-17,16),Vector2(-23,9),Vector2(-28,2),Vector2(-26,-6),Vector2(-23,-17)
		])
		_poly(face,Color("e46f33"),Color(0,0,0,0),0.0)
		# 奶白脸颊大围兜
		draw_circle(Vector2(-12,9),12.8,Color("fff1dc"),true,-1.0,true)
		draw_circle(Vector2(12,9),12.8,Color("fff1dc"),true,-1.0,true)
		_ellipse(Vector2(0,14.5),10.5,8.2,Color("fff1dc"),Color(0,0,0,0),0.0)
		_poly(face,Color(0,0,0,0),COCOA,2.2)
		# 额头细橙毛纹
		draw_line(Vector2(0,-23),Vector2(0,-17),Color(0.62,0.26,0.1,0.45),1.6,true)
		draw_line(Vector2(-4,-22),Vector2(-4.5,-18),Color(0.62,0.26,0.1,0.35),1.4,true)
		draw_line(Vector2(4,-22),Vector2(4.5,-18),Color(0.62,0.26,0.1,0.35),1.4,true)
		_iris_eye(Vector2(-10,-5),3.8,Color("d88a2e"))
		_iris_eye(Vector2(10,-5),3.8,Color("d88a2e"))
		_blush(Vector2(-17,3),3.8,0.35)
		_blush(Vector2(17,3),3.8,0.35)
		_poly(PackedVector2Array([Vector2(-3.6,10.5),Vector2(3.6,10.5),Vector2(0,14)]),Color("3f271c"),COCOA,0.8)
		draw_circle(Vector2(-1,11.4),0.8,Color("fff6e8"),true,-1.0,true)
		_mouth_w(Vector2(0,16.5),3.2)
		# 松绿小领巾
		_poly(PackedVector2Array([Vector2(-13,20.5),Vector2(13,20.5),Vector2(9,27),Vector2(0,30.5),Vector2(-9,27)]),Color("36705a"),COCOA,1.6)
		draw_circle(Vector2(0,25),3.4,Color("438165"),true,-1.0,true)
		draw_arc(Vector2(0,25),3.4,0,TAU,16,COCOA,1.2,true)

	func _pet_cat()->void:
		var ear_l:=PackedVector2Array([Vector2(-25,-10),Vector2(-25,-31),Vector2(-7,-21)])
		_poly(ear_l,Color("e59c42"),COCOA,2.0)
		_poly(_mx(ear_l),Color("4b464b"),COCOA,2.0)
		_ellipse(Vector2(0,1),27.0,24.5,Color("fff5e6"),Color(0,0,0,0),0.0)
		# 三花斑块：左橘、右墨、脸颊一点橘
		for cc in [Vector3(-16,-15,12),Vector3(-10,-18,9),Vector3(-19,-7,8)]:
			draw_circle(Vector2(cc.x,cc.y),cc.z,Color("e59c42"),true,-1.0,true)
		for cc in [Vector3(17,-14,11.5),Vector3(12,-18,8.5),Vector3(21,-6,7)]:
			draw_circle(Vector2(cc.x,cc.y),cc.z,Color("4b464b"),true,-1.0,true)
		draw_circle(Vector2(19,13),4.6,Color("e59c42"),true,-1.0,true)
		_ellipse(Vector2(0,1),27.0,24.5,Color(0,0,0,0),COCOA,2.2)
		_poly(PackedVector2Array([Vector2(-23.5,-24.5),Vector2(-23,-14.5),Vector2(-14.5,-20.5)]),Color("f2a7ad"),Color(0,0,0,0),0.0)
		_poly(PackedVector2Array([Vector2(23.5,-24.5),Vector2(23,-14.5),Vector2(14.5,-20.5)]),Color("f2a7ad"),Color(0,0,0,0),0.0)
		_blush(Vector2(-17,8),4.2,0.38)
		_blush(Vector2(17,8),4.2,0.38)
		_iris_eye(Vector2(-10.5,-4),4.0,Color("74ad70"))
		_iris_eye(Vector2(10.5,-4),4.0,Color("74ad70"))
		_poly(PackedVector2Array([Vector2(-3,5.5),Vector2(3,5.5),Vector2(0,8.5)]),Color("ee8f97"),COCOA,1.0)
		_mouth_w(Vector2(0,10.5),3.4)
		for side in [-1.0,1.0]:
			var s:float=side
			draw_line(Vector2(s*17,7),Vector2(s*29.5,4.8),Color(COCOA,0.82),1.25,true)
			draw_line(Vector2(s*17,10.5),Vector2(s*30.5,10.5),Color(COCOA,0.82),1.25,true)
			draw_line(Vector2(s*16,14),Vector2(s*28.5,16.8),Color(COCOA,0.82),1.25,true)
		# 莓果项圈与小金铃
		_rrect(Rect2(-16.5,21.5,33,6),Color("c94a4c"),COCOA,1.5,3.0)
		draw_circle(Vector2(0,29),5.0,Color("efc04f"),true,-1.0,true)
		draw_arc(Vector2(0,29),5.0,0,TAU,24,COCOA,1.4,true)
		draw_line(Vector2(-3,30.5),Vector2(3,30.5),Color("8a5b22"),1.1,true)
		draw_circle(Vector2(-1.5,27.5),1.1,Color("fff4cf"),true,-1.0,true)

	func _pet_panda()->void:
		# 耳后一截小竹枝
		draw_line(Vector2(17,-18),Vector2(30,-32),Color("4d8a56"),2.4,true)
		var leaf:=PackedVector2Array([Vector2(0,0),Vector2(5,-4),Vector2(11,-3),Vector2(6,2)])
		_poly(_tp(leaf,Vector2(27,-28),-0.55),Color("65a968"),COCOA,1.1)
		_poly(_tp(leaf,Vector2(25,-24),0.35),Color("4f9259"),COCOA,1.1)
		_poly(_tp(leaf,Vector2(23,-30),-1.25),Color("75b578"),COCOA,1.1)
		for ex in [-20.0,20.0]:
			var ec:=Vector2(ex,-20.5)
			draw_circle(ec,10.5,Color("3b3a40"),true,-1.0,true)
			draw_arc(ec,10.5,0,TAU,32,COCOA,2.0,true)
			draw_arc(ec,6.5,PI*1.1,PI*1.8,12,Color("5b5a63"),1.5,true)
		_ellipse(Vector2(0,2),28.5,25.5,Color("fcf9f2"),COCOA,2.2)
		# 经典八字黑眼圈
		for pair in [[-11.0,0.32],[11.0,-0.32]]:
			var cc:=Vector2(pair[0],-2.0)
			var pts:=_tp(_ellipse_pts(Vector2.ZERO,7.4,9.8),cc,float(pair[1]))
			draw_colored_polygon(pts,Color("3b3a40"))
			var eye_c:=Vector2(cc.x*0.94,cc.y-0.6)
			draw_circle(eye_c,3.3,Color("1f1e22"),true,-1.0,true)
			draw_arc(eye_c,3.3,0,TAU,20,Color("6f6c78"),0.8,true)
			draw_circle(eye_c+Vector2(-1,1),1.15,Color("fffaf2"),true,-1.0,true)
			draw_circle(eye_c+Vector2(1.1,1.2),0.55,Color("fffaf2"),true,-1.0,true)
		_blush(Vector2(-19,9),4.6,0.55)
		_blush(Vector2(19,9),4.6,0.55)
		_ellipse(Vector2(0,8.5),4.3,3.0,Color("2f2b2b"))
		draw_circle(Vector2(-1.2,7.7),0.9,Color("ffffff"),true,-1.0,true)
		_mouth_w(Vector2(0,12.5),3.6)

	func _pet_dog()->void:
		# 两只长垂耳先画在头后，自然从脸颊旁垂下来
		for side in [-1.0,1.0]:
			var s:float=side
			var pts:=_tp(_ellipse_pts(Vector2.ZERO,9.4,19.0),Vector2(s*25.5,-1.0),-s*0.18)
			_poly(pts,Color("a56838"),COCOA,2.0)
			draw_polyline(_tp(_ellipse_pts(Vector2.ZERO,4.5,13.0,18).slice(0,10),Vector2(s*26.5,0),-s*0.18),Color("c88f58"),1.5,true)
		_ellipse(Vector2(0,-2),24.5,23.0,Color("f1d4a5"),COCOA,2.2)
		_ellipse(Vector2(-10,-5),8.6,9.6,Color("d59c5e"),Color(0,0,0,0),0.0)
		_eye(Vector2(-10,-5),4.0)
		_eye(Vector2(10,-5),4.0)
		_blush(Vector2(-16,4),3.8,0.42)
		_blush(Vector2(16,4),3.8,0.42)
		_ellipse(Vector2(0,8),11.0,8.5,Color("fff1d6"),Color(0,0,0,0),0.0)
		# 微微吐出的粉舌头
		_rrect(Rect2(-3.6,11.5,7.2,7.8),Color("ef8f98"),Color("b85c66"),1.2,3.4)
		draw_line(Vector2(0,13),Vector2(0,17.5),Color("d2707b"),1.0,true)
		_ellipse(Vector2(0,5.2),4.5,3.1,Color("3d2a20"))
		draw_circle(Vector2(-1.3,4.4),1.0,Color("ffffff"),true,-1.0,true)
		draw_polyline(_bez(Vector2(-4.5,11),Vector2(-2.5,14),Vector2(2.5,14),Vector2(4.5,11),10),COCOA,1.4,true)
		_rrect(Rect2(-17,19.5,34,6.2),Color("c8474c"),COCOA,1.5,3.0)
		draw_circle(Vector2(0,28.5),4.5,Color("f0c14e"),true,-1.0,true)
		draw_arc(Vector2(0,28.5),4.5,0,TAU,20,COCOA,1.3,true)
		_heart(Vector2(0,28.5),2.2,Color("b84345"))

	func _pet_chipmunk()->void:
		for ex in [-20.0,20.0]:
			var ec:=Vector2(ex,-21.5)
			_ellipse(ec,7.6,8.8,Color("b6733a"),COCOA,1.8)
			_ellipse(ec,3.8,4.6,Color("f0d2a4"),Color(0,0,0,0),0.0)
		_ellipse(Vector2(0,1),26.0,23.0,Color("c58244"),Color(0,0,0,0),0.0)
		# 额头三道深栗纹
		_poly(PackedVector2Array([Vector2(-1.8,-20.5),Vector2(1.8,-20.5),Vector2(1.2,-12.5),Vector2(-1.2,-12.5)]),Color("553521"),Color(0,0,0,0),0.0)
		_poly(PackedVector2Array([Vector2(-9.2,-19.5),Vector2(-6.4,-20.5),Vector2(-4.8,-12.5),Vector2(-6.8,-12)]),Color("553521"),Color(0,0,0,0),0.0)
		_poly(_mx(PackedVector2Array([Vector2(-9.2,-19.5),Vector2(-6.4,-20.5),Vector2(-4.8,-12.5),Vector2(-6.8,-12)])),Color("553521"),Color(0,0,0,0),0.0)
		# 鼓鼓的奶白腮帮子
		_ellipse(Vector2(-11.5,9.5),11.2,9.8,Color("f8e1ba"),Color(0,0,0,0),0.0)
		_ellipse(Vector2(11.5,9.5),11.2,9.8,Color("f8e1ba"),Color(0,0,0,0),0.0)
		_ellipse(Vector2(0,11),9.5,8.5,Color("f8e1ba"),Color(0,0,0,0),0.0)
		_ellipse(Vector2(0,1),26.0,23.0,Color(0,0,0,0),COCOA,2.2)
		_eye(Vector2(-10.8,-3),4.2)
		_eye(Vector2(10.8,-3),4.2)
		_blush(Vector2(-18,7),3.4,0.4)
		_blush(Vector2(18,7),3.4,0.4)
		_ellipse(Vector2(0,4.8),3.0,2.2,Color("6b3b2a"))
		draw_circle(Vector2(-0.9,4.2),0.7,Color("fff4e6"),true,-1.0,true)
		# 两颗小门牙
		_rrect(Rect2(-3.0,10.2,6.0,4.6),Color("fffdf7"),COCOA,1.0,1.2)
		draw_line(Vector2(0,10.4),Vector2(0,14.5),Color("9c7654"),0.9,true)
		draw_polyline(_bez(Vector2(-4,9),Vector2(-2,11),Vector2(2,11),Vector2(4,9),8),COCOA,1.2,true)
		# 小爪子捧一颗橡果
		_ellipse(Vector2(0,27.5),5.4,6.2,Color("b97a3f"),COCOA,1.4)
		_ellipse(Vector2(-1.5,27.5),2.0,3.8,Color("d29555"),Color(0,0,0,0),0.0)
		_ellipse(Vector2(0,22.5),6.5,3.4,Color("6f4526"),COCOA,1.3)
		draw_line(Vector2(0,19.2),Vector2(1.2,16.8),COCOA,2.0,true)
		draw_circle(Vector2(-2,22),0.7,Color("a57447"),true,-1.0,true)
		draw_circle(Vector2(1.5,21.8),0.7,Color("a57447"),true,-1.0,true)
		_ellipse(Vector2(-7.5,26.5),3.2,4.2,Color("d9a167"),COCOA,1.2)
		_ellipse(Vector2(7.5,26.5),3.2,4.2,Color("d9a167"),COCOA,1.2)

	func _item_globe()->void:
		var gc:=Vector2(0,-5)
		draw_circle(gc,28.5,Color("d9eef8"),true,-1.0,true)
		draw_circle(gc,26.0,Color(0.78,0.91,0.97,0.55),true,-1.0,true)
		_ellipse(Vector2(0,11.5),23.5,6.8,SNOW,Color("b4d5e6"),1.0)
		_cedar(Vector2.ZERO,0.0,Vector2(-8.5,8),.77,true)
		_star(Vector2(-8.5,-16.5),3.,Color("f0b941"))
		for p in [Vector2(-17,-19),Vector2(-9,-25),Vector2(9,-23),Vector2(18,-15),Vector2(-19,-5),Vector2(20,-3),Vector2(-15,5),Vector2(15,6),Vector2(5,-13),Vector2(-6,-8)]:
			draw_circle(p,1.5,Color("ffffff"),true,-1.0,true)
		DailyIcons.snow_ink(self,Vector2(7.5,.4),.65)
		# 玻璃高光与外圈玻璃边
		draw_arc(gc,23.6,PI*1.08,PI*1.36,20,Color(1,1,1,0.92),3.0,true)
		draw_circle(Vector2(-19,-18),1.9,Color("ffffff"),true,-1.0,true)
		_burst(Vector2(17,-24),4.0,1.3,4,Color("ffffff"),Color(0,0,0,0),0.0)
		draw_arc(gc,28.5,0.0,TAU,56,Color("7daec7"),2.2,true)
		# 木质车削底座与莓果金饰带
		_poly(PackedVector2Array([Vector2(-23,18),Vector2(23,18),Vector2(26,30),Vector2(-26,30)]),Color("945c37"),COCOA,2.0)
		draw_line(Vector2(-22,21),Vector2(22,21),Color("b98253"),1.4,true)
		_rrect(Rect2(-26,28,52,8),Color("7f4c2c"),COCOA,1.8,2.5)
		_poly(PackedVector2Array([Vector2(-23.5,23),Vector2(23.5,23),Vector2(24,26),Vector2(-24,26)]),Color("b94348"),Color(0,0,0,0),0.0)
		_rrect(Rect2(-7,21.5,14,6.5),Color("e8b44d"),COCOA,1.1,2.0)
		_heart(Vector2(0,24.8),2.3,Color("b94348"))

	func _item_lamps()->void:
		var cord:=_bez(Vector2(-36,-25),Vector2(-22,20),Vector2(22,20),Vector2(36,-25),40)
		draw_polyline(cord,Color("345b4d"),2.2,true)
		var idxs:Array=[5,13,20,27,35]
		for k in idxs.size():
			var i:int=idxs[k]
			var p:Vector2=cord[i]
			draw_line(p,p+Vector2(0,6),Color("345b4d"),1.8,true)
			var sc_p:=p+Vector2(0,18)
			draw_circle(sc_p,14.0,Color(1.0,0.83,0.40,0.17),true,-1.0,true)
			var cap_col:=Color("b94449") if k%2==0 else Color("36705a")
			_rrect(Rect2(p.x-3.0,p.y+4.5,6.0,5.0),cap_col,COCOA,1.1,1.5)
			_poly(_star_poly(sc_p,10.0,5.0),Color("ffd36b"),COCOA,1.6)
			_poly(_star_poly(sc_p,5.4,2.5),Color("fff4c8"),Color(0,0,0,0),0.0)
		_burst(Vector2(-13,-23),4.2,1.3,4,Color("f2c14e"),Color(0,0,0,0),0.0)
		_burst(Vector2(14,-24),3.8,1.2,4,Color("f2c14e"),Color(0,0,0,0),0.0)
		_burst(Vector2(0,-16),3.2,1.0,4,Color("f2c14e"),Color(0,0,0,0),0.0)
		draw_circle(Vector2(-35,-4),1.8,Color("f7d57a"),true,-1.0,true)
		draw_circle(Vector2(35,-4),1.8,Color("f7d57a"),true,-1.0,true)

	func _item_tea()->void:
		# 壶口与杯口的小热气
		_wave(Vector2(-11,-34),8,2.0,Color(0.56,0.68,0.63,0.55),1.8)
		_wave(Vector2(15,-12),7,1.8,Color(0.56,0.68,0.63,0.48),1.5)
		# 壶把（右后 C 形）
		draw_arc(Vector2(15,-3),10.5,-1.15,1.15,24,COCOA,7.5,true)
		draw_arc(Vector2(15,-3),10.5,-1.15,1.15,24,Color("2f6954"),4.2,true)
		# 弯壶嘴
		_poly(PackedVector2Array([Vector2(-22,11),Vector2(-31,0),Vector2(-32,-11),Vector2(-27,-13),Vector2(-23,-3),Vector2(-16,-2)]),Color("2d6852"),COCOA,2.0)
		draw_line(Vector2(-28.5,-9),Vector2(-26,-1),Color("69a98b"),1.6,true)
		# 壶足与圆润松绿壶身
		_rrect(Rect2(-16,18,23,5),Color("1f4d3d"),COCOA,1.5,2.0)
		_ellipse(Vector2(-5,2),22.0,19.0,Color("2d6852"),COCOA,2.2)
		draw_arc(Vector2(-5,2),18.0,PI*1.05,PI*1.48,20,Color("62a488"),2.6,true)
		draw_arc(Vector2(-5,-2),20.5,3.45,5.95,28,Color("e8b856"),1.4,true)
		# 壶身冬青瓷贴画
		draw_circle(Vector2(-5,4),9.8,Color("fff4dc"),true,-1.0,true)
		draw_arc(Vector2(-5,4),9.8,0,TAU,28,Color("d8a64a"),1.1,true)
		var hleaf:=PackedVector2Array([Vector2(-6,0),Vector2(-2,-2.8),Vector2(4,-1.8),Vector2(0,1.8)])
		_poly(_tp(hleaf,Vector2(-6,2),-0.35),Color("3f7d58"),Color(0,0,0,0),0.0)
		_poly(_tp(hleaf,Vector2(-4,5),0.65),Color("4f9168"),Color(0,0,0,0),0.0)
		for b in [Vector2(-4,2.5),Vector2(-1,4.2),Vector2(-4.5,5.2)]:
			draw_circle(Vector2(-5,4)+b,2.2,Color("c93e45"),true,-1.0,true)
		# 壶盖与莓果珠钮
		_ellipse(Vector2(-5,-16),14.5,5.6,Color("3c7d64"),COCOA,1.8)
		draw_line(Vector2(-15,-15),Vector2(5,-15),Color("e8b856"),1.2,true)
		draw_circle(Vector2(-5,-22),4.6,Color("c9444a"),true,-1.0,true)
		draw_arc(Vector2(-5,-22),4.6,0,TAU,20,COCOA,1.5,true)
		draw_circle(Vector2(-6.4,-23.5),1.2,Color("f7a5a2"),true,-1.0,true)
		# 小茶杯（奶油瓷、莓果红条纹、红茶汤与小碟）
		_ellipse(Vector2(20,29.5),15.5,4.2,Color("fff6e2"),COCOA,1.4)
		draw_arc(Vector2(20,29.5),11.5,0.15,PI-0.15,16,Color("e3b04b"),1.0,true)
		draw_arc(Vector2(30,20),4.2,-1.2,1.2,16,COCOA,4.4,true)
		draw_arc(Vector2(30,20),4.2,-1.2,1.2,16,Color("fff8e8"),2.0,true)
		_poly(PackedVector2Array([Vector2(9,14),Vector2(31,14),Vector2(28.2,28.2),Vector2(26.5,29),Vector2(13.5,29),Vector2(11.8,28.2)]),Color("fff8e8"),COCOA,1.8)
		draw_colored_polygon(PackedVector2Array([Vector2(10.6,19.5),Vector2(29.4,19.5),Vector2(28.6,23.2),Vector2(11.4,23.2)]),Color("c94a4f"))
		_ellipse(Vector2(20,14),11.0,3.3,Color("d99238"),COCOA,1.4)
		draw_arc(Vector2(20,14),8.5,PI+0.3,TAU-0.3,12,Color("f3c168"),1.2,true)
		_heart(Vector2(20,21.4),2.4,Color("fff5df"))
