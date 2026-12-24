extends Control
## 手帐的相纸、纸签和字排。章节插画是实机定稿模型的离屏静帧，与玩家相册分开。
const Marker=preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")
const RoundFace=preload("res://snow_street/diary/ChillRoundF.res")
const Album=preload("res://snow_street/diary/winter_album.res")
const Guide=preload("res://snow_street/tale_guide.gd")
const Faces=preload("res://snow_street/badges.res")
const INK="364d43"
const PINE="276054"
const RED="a54039"
const PAPER="fffdf3"

# 按场景选图，不使用进度百分比。买菜、夜市、温泉和拆礼物各有自己的一张。
const PRINTS:={
	"market":1,"milk":1,"poster":1,"kitchen":2,"cook":2,"pot":2,
	"meal":3,"bowl":3,"star":3,"coats":3,"night":4,"octopus":4,"sweet":4,"fish":4,"candy":4,
	"frame":15,"photo":15,"spring":5,"pages":6,"book":10,"sewing":6,"clock":6,"midnight":15,
	"quilt":7,"morning":8,"hearth":9,"parcels":9,"breakfast":11,"stockings":11,
	"prints":11,"parcel":11,"album":11,"mantel":11,"street":12,"answer":13,"encore":13,
	"walk":14,"lunch":14
}
var kind:=""
var shot:=0
var big:=false
var caption:=""
var who:=Vector2i.ZERO

static func box(fill:String,rim:String,r:int,h:int,v:int)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(fill)
	s.set_corner_radius_all(r)
	s.border_color=Color(rim)
	s.set_border_width_all(1)
	s.border_width_bottom=2
	s.content_margin_left=h
	s.content_margin_right=h
	s.content_margin_top=v
	s.content_margin_bottom=v
	return s

static func dress(b:Button,primary:bool,phone:bool,pt:int)->void:
	var bg:="246050" if primary else "fbf0d8"
	var normal:=box(bg,"19463e" if primary else "debf91",11,12,5)
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("hover",box("31725c" if primary else "ffe4b9","224c3f" if primary else "d5a36e",11,12,5))
	b.add_theme_stylebox_override("pressed",box("91433d","682e2e",11,12,5))
	b.add_theme_stylebox_override("disabled",box("f0eada","ded3bd",11,12,5))
	b.add_theme_color_override("font_color",Color(PAPER if primary else "68472f"))
	b.add_theme_color_override("font_hover_color",Color("fff4cd" if primary else "8e3129"))
	b.add_theme_color_override("font_pressed_color",Color(PAPER))
	b.add_theme_color_override("font_disabled_color",Color("948675"))
	b.add_theme_font_size_override("font_size",maxi(pt,25 if phone else 17))
	b.add_theme_font_override("font",Marker if primary else RoundFace)
	b.custom_minimum_size.y=62 if phone else 38

static func typeset(ui,branch:Node)->void:
	# 个别页签、邮票和回信会在公共控件创建后指定加粗。沿用其强调关系。
	for n in branch.get_children():
		if n is Label or n is Button:
			var face:Font=n.get_theme_font("font")
			if face==ui.bold or face==ui.display_font:n.add_theme_font_override("font",Marker)
			elif face==ui.regular:n.add_theme_font_override("font",RoundFace)
		if n.get_child_count():typeset(ui,n)

static func finish_page(ui)->void:
	var head:HBoxContainer=ui.badge.get_parent()
	ui.badge.add_theme_font_override("font",Marker)
	ui.badge.add_theme_font_size_override("font_size",37 if ui.phone else 30)
	ui.badge.add_theme_color_override("font_color",Color("235247"))
	var close:Button=head.get_node("Close")
	dress(close,false,ui.phone,24 if ui.phone else 17)
	close.custom_minimum_size.x=107 if ui.phone else 76
	var reminder:Button=head.get_node("Remind")
	reminder.add_theme_font_override("font",RoundFace)
	typeset(ui,ui.index_page)
	typeset(ui,ui.content)
	# 正文始终在右侧滚动，左页与主标题固定。
	var sc:ScrollContainer=ui.content.get_parent()
	var sb:=sc.get_v_scroll_bar()
	sb.add_theme_stylebox_override("scroll",box("ecdfc54f","ecdfc52a",4,3,1))
	sb.add_theme_stylebox_override("grabber",box("c88b57","be825b",5,4,6))

static func reset_frame(ui)->void:
	var head:HBoxContainer=ui.badge.get_parent()
	var close:Button=head.get_node("Close")
	close.add_theme_font_override("font",ui.regular)
	close.add_theme_font_size_override("font_size",24 if ui.phone else 14)
	close.custom_minimum_size=Vector2(103,78) if ui.phone else Vector2.ZERO
	close.add_theme_color_override("font_color",Color(ui.Paper.INK))
	close.add_theme_color_override("font_hover_color",Color("79292e"))
	close.add_theme_color_override("font_pressed_color",Color(ui.Paper.PAPER))
	close.add_theme_stylebox_override("normal",ui.style("ebdcc385"))
	close.add_theme_stylebox_override("hover",ui.style("e7cda8"))
	close.add_theme_stylebox_override("pressed",ui.style(ui.Paper.PLUM))
	var sb:VScrollBar=ui.content.get_parent().get_v_scroll_bar()
	sb.add_theme_stylebox_override("scroll",ui.style("ffedca",3))
	sb.add_theme_stylebox_override("grabber",ui.style("ce8653",3))

static func story(ui)->void:
	var d=ui.game.tale
	var st=ui.sim.days.tale
	var line:String=d.Book.chapter(st)
	var title:=line.get_slice("·",1).strip_edges()
	var photo:=new()
	photo.kind="photo"
	photo.mouse_filter=Control.MOUSE_FILTER_IGNORE
	photo.shot=PRINTS.get(st.key,0)
	photo.big=ui.phone
	photo.caption=title
	photo.custom_minimum_size.y=335 if ui.phone else 323
	ui.content.add_child(photo)
	var next:String=Guide.objective(d)
	if next!="":
		var call:Label=ui.label(ui.content,"接下来，"+next+"。",26 if ui.phone else 21,INK)
		call.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		call.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		call.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		call.custom_minimum_size.y=57 if ui.phone else 50
	var actions:HBoxContainer=ui.bar(ui.content)
	actions.add_theme_constant_override("separation",14)
	var go:Button=ui.button(actions,"回到刚才的故事",ui.resume_tale,true,21)
	go.custom_minimum_size.y=73 if ui.phone else 52
	ui.button(actions,"看看原来的晚饭计划",ui.section.bind("心愿"),false,18)

static func pair(ui,c:Array)->void:
	var tag:=new()
	tag.kind="pair"
	tag.big=ui.phone
	tag.who=Vector2i(c[0],c[1])
	tag.caption=c[2]
	tag.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tag.custom_minimum_size.y=130 if ui.phone else 113
	ui.content.add_child(tag)

func _tape(pos:Vector2,angle:float,tint:String)->void:
	draw_set_transform(pos,angle)
	var col:=Color(tint)
	draw_rect(Rect2(-43,-10,86,20),col)
	for x in range(-38,40,10):
		draw_line(Vector2(x-3,9),Vector2(x+3,-9),Color("fff4d465"),3.,true)
	draw_set_transform(Vector2.ZERO)

func _draw()->void:
	if kind=="photo":
		var w:=minf(size.x-76.,580. if big else 542.)
		var pic:=Rect2(Vector2((size.x-w)*.5,20),Vector2(w,w*.45))
		var sheet:=pic.grow_individual(12.,11.,12.,51. if big else 44.)
		var stock:=box("fffef9","e5d6ba",4,0,0)
		stock.shadow_color=Color("683a232d")
		stock.shadow_size=6
		stock.shadow_offset=Vector2(0,3)
		draw_style_box(stock,sheet)
		var rect:=Rect2(float(shot%4)*640.,float(shot/4)*288.,640.,288.).grow(-1.)
		draw_texture_rect_region(Album,pic,rect)
		draw_rect(pic,Color("673b2f30"),false,1.5)
		_tape(sheet.position+Vector2(22,15),-.5,"e6b766d3")
		_tape(Vector2(sheet.end.x-20,sheet.position.y+13),.45,"91b8a7d6")
		var pt:=29 if big else 25
		draw_string(Marker,Vector2(sheet.position.x,sheet.end.y-13.),caption,HORIZONTAL_ALIGNMENT_CENTER,sheet.size.x,pt,Color(RED))
	elif kind=="pair":
		var r:=46. if big else 42.
		var box_rect:=Rect2(5.,7.,size.x-10.,size.y-14.)
		draw_style_box(box("f8ead0","ecd7af",14,0,0),box_rect)
		for ix in 2:
			var index:int=who[ix]
			var center:=Vector2(r+21.+ix*r*1.67,size.y*.5)
			draw_circle(center,r,Color("fffdf7"),true,-1.,true)
			draw_circle(center,r-3.,Color("efd29d"),false,2.,true)
			draw_texture_rect_region(Faces,Rect2(center-Vector2.ONE*r,Vector2.ONE*2.*r),Rect2(index*192,0,192,192))
		var start:=r*4.+24.
		var people:=PackedStringArray(["Nobi","Bobo","Bibi","Banban","Yesbi"])
		draw_string(RoundFace,Vector2(start,size.y*.5-6.),people[who.x]+" 和 "+people[who.y],HORIZONTAL_ALIGNMENT_LEFT,size.x-start-14.,24 if big else 19,Color(PINE))
		draw_string(Marker,Vector2(start,size.y*.5+28.),caption,HORIZONTAL_ALIGNMENT_LEFT,size.x-start-14.,27 if big else 23,Color(RED))
