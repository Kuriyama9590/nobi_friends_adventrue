extends RefCounted
## 冬日手帐共用的轻量色板、字阶与按钮状态。样式集中缓存，绘制帧不新建资源。

const Marker=preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")
const RoundFace=preload("res://snow_street/diary/ChillRoundF.res")

const PINE_DEEP:=Color("1f4d40")
const PINE:=Color("246050")
const PINE_HOVER:=Color("31725c")
const CREAM:=Color("fbf0d8")
const PAPER:=Color("fffdf3")
const CREAM_PRESS:=Color("efe0c2")
const INK:=Color("4f3b2f")
const GOLD:=Color("e8c983")
const GOLD_DEEP:=Color("c99b4e")
const BERRY:=Color("a54039")
const BERRY_PRESS:=Color("84312b")
const MUTED_BG:=Color("e5dfd1")
const MUTED_EDGE:=Color("aba292")
const MUTED_INK:=Color("7b7266")

static var _cache:Dictionary={}

static func _box(bg:Color,edge:Color,radius:int,border_width:int,bottom_extra:=0)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=bg
	s.set_corner_radius_all(radius)
	s.border_color=edge
	s.set_border_width_all(border_width)
	s.border_width_bottom=border_width+bottom_extra
	s.corner_detail=12
	s.anti_aliasing=true
	s.anti_aliasing_size=.8
	return s

static func style(key:String)->StyleBoxFlat:
	if _cache.has(key):return _cache[key]
	var s:StyleBoxFlat
	match key:
		"tag":
			s=_box(Color("1f4d40ed"),Color("e8c9838c"),24,1)
			s.shadow_color=Color(0.04,.13,.11,.22)
			s.shadow_size=10
			s.shadow_offset=Vector2(0,4)
		"paper":
			s=_box(CREAM,Color("2b5c4f"),37,2,2)
			s.border_color=PINE
			s.shadow_color=Color(.07,.16,.13,.2)
			s.shadow_size=9
			s.shadow_offset=Vector2(0,4)
		"paper_hover":
			s=_box(Color("fff7e5"),GOLD_DEEP,37,2,2)
			s.shadow_color=Color(.07,.16,.13,.22)
			s.shadow_size=10
			s.shadow_offset=Vector2(0,4)
		"shutter":
			s=_box(CREAM,PINE,44,2,2)
			s.shadow_color=Color(.07,.16,.13,.22)
			s.shadow_size=10
			s.shadow_offset=Vector2(0,4)
		"shutter_hover":
			s=_box(Color("fff8e8"),GOLD_DEEP,44,2,2)
			s.shadow_color=Color(.07,.16,.13,.24)
			s.shadow_size=12
			s.shadow_offset=Vector2(0,4)
		"press":
			s=_box(CREAM_PRESS,PINE_DEEP,37,2,0)
			s.shadow_color=Color(.07,.16,.13,.14)
			s.shadow_size=3
			s.shadow_offset=Vector2(0,1)
		"shutter_press":
			s=_box(Color("f4dfc2"),BERRY,44,2,0)
			s.shadow_color=Color(.2,.07,.05,.16)
			s.shadow_size=3
			s.shadow_offset=Vector2(0,1)
		"cancel":
			s=_box(MUTED_BG,MUTED_EDGE,37,2,1)
			s.shadow_color=Color(.1,.12,.11,.12)
			s.shadow_size=4
			s.shadow_offset=Vector2(0,2)
		"receipt":
			s=_box(Color("1f4d40f0"),Color("e8c983b8"),22,1)
			s.shadow_color=Color(0.,.1,.08,.2)
			s.shadow_size=8
			s.shadow_offset=Vector2(0,3)
		_:
			s=_box(CREAM,PINE,20,2)
	_cache[key]=s
	return s

static func fit_pt(font:Font,value:String,pt:int,width:float,min_pt:=14)->int:
	var size_pt:=pt
	while size_pt>min_pt and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size_pt).x>width:
		size_pt-=1
	return size_pt

static func text(ci:CanvasItem,font:Font,value:String,rect:Rect2,pt:int,col:Color,align:=HORIZONTAL_ALIGNMENT_LEFT,min_pt:=14)->void:
	var size_pt:=fit_pt(font,value,pt,rect.size.x,min_pt)
	var ascent:=font.get_ascent(size_pt)
	var descent:=font.get_descent(size_pt)
	var baseline:=rect.position.y+(rect.size.y+ascent-descent)*.5
	ci.draw_string(font,Vector2(rect.position.x,baseline),value,align,rect.size.x,size_pt,col)
