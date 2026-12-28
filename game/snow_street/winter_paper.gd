extends Control
## 雪灯街坊的纸签。图标只在首次打开时栅格化，人物来自定稿模型的离屏头像。
const FACE=preload("res://snow_street/badges.res")
const PLUM="a22e41"
const INK="532f2b"
const PINE="21594e"
const HONEY="f3bc62"
const PAPER="fff3d5"
const ICONS=[
	'<path fill="#85bea4" d="M4 14l12-5 15 5 13-5v29l-13 5-15-5-12 5z"/><path fill="none" stroke="#fff5d6" d="M16 11v26m15-21v24M6 33l9-9 11 7 13-6"/><path fill="#df4851" d="M28 29Q10 12 22 6C37-2 46 16 28 29Z"/><circle cx="28" cy="14" r="4.6" fill="#fff4cc"/>',
	'<path fill="#ebbb74" d="M16 20C4 3 3 16 10 22c-17 17 21 25 21 9S19 18 16 20"/><path fill="#fff7e2" d="M22 20C7-1 26 0 27 17c0-20 17-16 8 3C60 44 4 49 17 26Z"/><path fill="none" stroke-width="3.6" d="M24 29v1m10-1v1"/><path fill="#da4750" d="M30 39c-11-6-4-10 0-6 4-4 11 0 0 6"/>',
	'<rect x="8" y="7" width="32" height="36" rx="5" fill="#d45749"/><rect x="11" y="9" width="26" height="30" rx="3" fill="#fff6dc"/><path fill="#f5bd56" d="M16 6h4a4 4 0 0 1 8 0h4v6H16Z"/><path fill="none" stroke="#3b8871" stroke-width="3" d="M16 21l4 4 10-8M16 31h14"/>',
	'<path d="M22 9a4 4 0 1 1 5 4l-2 2v5" fill="none"/><path fill="#d65352" d="M17 13L5 20l5 9 5-3-2 14q11 5 23 0l-2-14 5 3 5-9-13-7Z"/><path fill="#fff4d6" d="M16 13l8 2 8-2c2 6-4 11-8 6-4 5-10 0-8-6Z"/><path stroke="#ffda84" fill="none" d="M15 34l5 2 4-2 5 2 5-2"/>',
	'<path fill="none" stroke-width="4" d="M18 12V8q6-8 12 0v4"/><rect x="4" y="20" width="40" height="18" rx="5" fill="#b37642"/><rect x="9" y="11" width="30" height="32" rx="7" fill="#e6a04c"/><path fill="#53927a" d="M9 22q15 8 30 0V12q-15-6-30 0Z"/><rect x="15" y="29" width="18" height="10" rx="2" fill="#ffce73"/><rect x="21" y="20" width="6" height="8" rx="2" fill="#ffe5a2"/>',
	'<path fill="none" stroke-width="3" d="M9 25L19 8m20 18L30 8"/><circle fill="#dd5051" cx="19" cy="19" r="8"/><path fill="#5b9d68" d="M24 24Q29 4 42 8q-4 15-18 16Z"/><path fill="#f0b965" d="M5 23h38l-5 17H10Z"/><rect x="3" y="20" width="42" height="6" rx="3" fill="#ffe0a6"/><path d="M16 30l1 6m7-6v6m8-6-1 6"/>',
	'<path fill="#fff3d4" d="M35 19c15-4 12 11-1 11"/><path fill="#ba3a40" d="M6 17h31q0 25-13 25h-6Q6 42 6 17Z"/><ellipse cx="21.5" cy="17" rx="15.5" ry="5" fill="#ffdeb1"/><path stroke="#fffdf6" fill="none" d="M16 13C11 9 20 8 16 4m11 9c-5-4 4-6 0-10"/><path fill="#fff4cd" stroke="none" d="M22 37c-15-10-5-14 0-9 5-5 15-1 0 9"/>',
	'<circle cx="24" cy="25" r="18" fill="#57a086"/><circle cx="24" cy="25" r="14" fill="#fff6d9"/><path fill="#df5151" d="M4 15Q1 4 15 4l3 3-11 10Zm26-8 3-3q14 0 11 11l-3 2Z"/><path stroke-width="3" d="M24 16v10l7 3M14 40l-2 3m22-3 2 3" fill="none"/>',
	'<path fill="#327d57" d="M21 28L9 29l1-6-7-4 4-5-2-8 9 4 5-3 1 8 6 1zm3-2 2-13 5 1 6-9 2 8 6 2-5 7 2 6-10 1Z"/><g fill="#e54e43"><circle cx="18" cy="29" r="6"/><circle cx="29" cy="28" r="6"/><circle cx="25" cy="37" r="6"/></g><path stroke="#ffd5a0" d="M15 28l1-1m11 0 1-1m-6 11 1-1"/>'
]
static var pictures:Array=[]
static var fleece:ImageTexture
var kind:=""
var title_row:Control
var slot:=0
var active:=false
var title:=""
var subtitle:=""
var caption:=""
var costumes:Texture2D
var font:Font
var bold:Font

static func prepare():
	if pictures.size():return
	for art in ICONS:
		var im:=Image.new()
		var xml:String='<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48"><g stroke="#64392e" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'+art+'</g></svg>'
		var err:=im.load_svg_from_string(xml,2.5)
		if err!=OK:push_error("图标无法加载")
		im.generate_mipmaps()
		pictures.append(ImageTexture.create_from_image(im))
	var paper:=Image.create(96,96,false,Image.FORMAT_RGBA8)
	var rng:=RandomNumberGenerator.new()
	rng.seed=241225
	for x in 96:
		for y in 96:
			var grain:=rng.randf()*.067
			paper.set_pixel(x,y,Color(.24,.11,.04,grain) if (x+y)%2 else Color(1.,1.,.91,grain))
	fleece=ImageTexture.create_from_image(paper)

func mount(host:Control,role:String,normal:Font,strong:Font,index:=0):
	kind=role
	if role=="look":costumes=load("res://snow_street/lookbook.res")
	slot=index
	font=normal
	bold=strong
	mouse_filter=MOUSE_FILTER_IGNORE
	host.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return self

func refresh(on:bool,t:="",s:="",c:=""):
	if active==on and title==t and subtitle==s and caption==c:return
	active=on
	title=t
	subtitle=s
	caption=c
	queue_redraw()

func plate(rect:Rect2,tint:String,radius:int,edge:String,width:=2,shade:=true):
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(tint)
	s.set_corner_radius_all(mini(radius,4))
	s.set_border_width_all(0 if width<=2 else 1)
	s.border_color=Color(edge)
	s.anti_aliasing=true
	if shade:
		s.shadow_size=2
		s.shadow_offset=Vector2(0,1)
		s.shadow_color=Color("441e254a")
	draw_style_box(s,rect)
	draw_texture_rect(fleece,rect.grow(-3.),true)

func stitches(box:Rect2,c:String):
	for y in [box.position.y,box.end.y]:
		draw_dashed_line(Vector2(box.position.x,y),Vector2(box.end.x,y),Color(c),1.45,4.4,true,true)

func icon(i:int,x:float,y:float,s:float):
	draw_texture_rect(pictures[i],Rect2(x,y,s,s),false)

func txt(x:float,y:float,t:String,s:int,c:String,heavy:=false,w:=-1.):
	draw_string(bold if heavy else font,Vector2(x,y),t,HORIZONTAL_ALIGNMENT_CENTER if w>0 else HORIZONTAL_ALIGNMENT_LEFT,w,s,Color(c))

func star(x:float,y:float,r:float):
	var pts:=PackedVector2Array()
	for i in 10:pts.append(Vector2(x,y)+Vector2.UP.rotated(i*PI/5.)*r*(1. if i%2==0 else .5))
	draw_colored_polygon(pts,Color("ffdc78"))
	pts.append(pts[0])
	draw_polyline(pts,Color("995439"),1.2,true)

# 与菜单标题行共用版心。触控、桌面以及系统字体的最小行高都可能不同。
func heading_rect()->Rect2:
	var row_height:=title_row.size.y if is_instance_valid(title_row) else 39.
	return Rect2(-27.,-9.,size.x+48.,row_height+18.)

func _draw():
	var rect:=Rect2(Vector2.ZERO,size)
	match kind:
		"cast":
			var color:String=["ed8581","82bac4","e7b257","b99cc8","a1bd73"][slot]
			plate(Rect2(19,3,size.x-19,size.y-6),PLUM if active else PAPER,16,"fff1c7" if active else "bd875a")
			if active:stitches(Rect2(56,9,size.x-70,size.y-18),"f3b7a7")
			var center:=Vector2(30,size.y*.5)
			for pair in [[32.,"8e5542"],[30.4,"fff3d5"],[27.,color]]:
				draw_circle(center,pair[0],Color(pair[1]),true,-1,true)
			draw_texture_rect_region(FACE,Rect2(-3,center.y-33,66,64),Rect2(slot*192,0,192,192))
			draw_circle(Vector2(9,11),10,Color(PINE),true,-1,true)
			txt(-1,16,str(slot+1),12,PAPER,true,20)
			txt(67,28,title,16,"fffbdf" if active else INK,true)
			txt(67,48,subtitle,13,"ffeaba" if active else PINE)
			if active:star(49,55,9.)
			txt(141,27,caption,12,"ffe9bb" if active else "9c583d",true)
		"tab":
			var w:=size.x
			plate(rect,PLUM if active else PAPER,16,"ffe5a6" if active else "c08c53",2)
			icon(slot,w*.5-18,3,36)
			txt(0,56,title,16,"fff6d8" if active else INK,true,w)
			if active:star(w-11,9,8)
		"look":
			plate(rect,"d9ead4" if active else "fff8e5",11,PINE if active else "e5c794",2,false)
			draw_texture_rect_region(costumes,Rect2(-2,4,68,68),Rect2(int(subtitle)*192,slot*192,192,192))
			txt(60,43 if caption=="" else 33,title,14,PINE if active else INK,true)
			if caption!="":txt(62,55,caption,14,PLUM,true)
			if active:star(size.x-10,10,8.)
		"shelf":
			plate(rect,PINE,25,"fac77d",3)
			stitches(rect.grow_individual(-24,-6,-24,-6),"c7d9af")
			icon(8,-12,-7,40)
			icon(8,size.x-25,-7,40)
		"diary":
			# 自绘封面与内页由 JournalBinding 画在面板纸色之上；此处画落在桌面上的暖影、
			# 面板外沿的封壳底色，以及从页块下缘垂出的两条织带书签（鱼嘴剪口）。
			var seam:=302.0 if size.x>980 else 254.0
			var cover:=Rect2(-45,-37,size.x+95,size.y+69)
			var shade:=StyleBoxFlat.new()
			shade.bg_color=Color("1f4d40")
			shade.set_corner_radius_all(18)
			shade.anti_aliasing=true
			shade.shadow_size=26
			shade.shadow_offset=Vector2(5,15)
			shade.shadow_color=Color("3a251a52")
			draw_style_box(shade,cover)
			var compact:=size.x>980
			for spec in [[seam-22.,34. if compact else 60.,Color("bd4b4b"),Color("f2c66d")],[seam+24.,29. if compact else 50.,Color("dca84f"),Color("fff1cf")]]:
				var rx:float=spec[0]
				var top:=size.y+(4.0 if compact else 6.0)
				var ln:float=spec[1]
				var wid:=12.0
				var cut:=4.2 if compact else 7.5
				var tail:=PackedVector2Array([
					Vector2(rx-wid*.5,top),Vector2(rx+wid*.5,top),
					Vector2(rx+wid*.5,top+ln),Vector2(rx,top+ln-cut),Vector2(rx-wid*.5,top+ln)
				])
				draw_colored_polygon(tail,spec[2])
				draw_line(Vector2(rx-wid*.5+2.6,top+2.5),Vector2(rx-wid*.5+2.6,top+ln-cut-.4),Color(spec[3],.52),1.1,true)
				draw_line(Vector2(rx+wid*.5-2.6,top+2.5),Vector2(rx+wid*.5-2.6,top+ln-cut-.4),Color(spec[3],.52),1.1,true)
		"letter":
			draw_texture_rect(fleece,rect,true)
			# 两条细线只画在页头和滚动正文之间。键鼠与触屏的页头高度不同。
			if is_instance_valid(title_row):
				var y:=roundf(title_row.get_global_rect().end.y-global_position.y)+5.
				draw_line(Vector2(0,y),Vector2(size.x,y),Color("85533478"),1.)
				draw_line(Vector2(0,y+3.),Vector2(size.x,y+3.),Color("85533452"),1.)
		"book":
			rect=rect.grow_individual(24.,15.,19.,25.)
			plate(rect,"f0c78a",23,"94513b",2)
			plate(rect.grow_individual(-4,-3,-4,-8),"fff3d8",19,"fff9e3",2,false)
			var band:=heading_rect()
			for y in range(roundi(band.end.y)+24,int(size.y)-26,24):
				draw_line(Vector2(21,y),Vector2(size.x-23,y),Color("c17b522b"))
			for i in 5:
				var y:=lerpf(band.end.y+34.,size.y-36.,i*.25)
				draw_circle(Vector2(-15,y),5.,Color("ae754d"),true,-1,true)
				draw_line(Vector2(-28,y),Vector2(-15,y),Color("573425"),6,true)
				draw_line(Vector2(-28,y-1),Vector2(-15,y-1),Color("efc37a"),3,true)
			plate(band,PLUM,11,"8a3440",1)
			stitches(band.grow_individual(-11.,-5.,-11.,-5.),"fadabb")
			icon(8,-30,-15,44)
			star(size.x+2,size.y+4,10.)
		"ribbon":
			plate(rect,PLUM,14,"fbd395",2)
			stitches(rect.grow_individual(-11,-6,-11,-6),"f7c1ac")
			icon(8,-13,-9,42)
			txt(18,31,"雪灯街坊",20,"fff2d5",true,100)
			star(123,22,8.)
			txt(132,30,title,16,"ffe4ac",true,66)
		"hint":
			plate(rect,"172d2be0",3,"f7d997",0,false)
			star(16,17,6.)
			star(size.x-16,17,6.)
