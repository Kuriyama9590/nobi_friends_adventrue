extends Control
## 平安夜小物旁的暖金纸签：0,0 为纸签左上，细小尖角指向 size 底边中点。
## 外部负责可见、位置、尺寸与输入；本控件纯自绘、鼠标穿透。
const PAPER := Color("fff3d5")
const EDGE := Color("c9934e")
const PINE := Color("21594e")
const STAR_FILL := Color("ffdc78")
const STAR_SEEN := Color("efb856")
const STAR_EDGE := Color("995439")
const PLUM := Color("a22e41")
var _font := SystemFont.new()
var _sb := StyleBoxFlat.new()
var _caption := ""
var _seen := false
var _phone := false
var _reduced := false
var _styled := false
var _breath := 0.0
var _acc := 0.0
var _tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _poly := PackedVector2Array()
var _ring := PackedVector2Array()
# 最近一次排版的几何结果（原点相对本控件左上，供自检核对）。
var _paper_h := 0.0
var _tip_base_w := 0.0
var _font_size := 0
var _star_pos := Vector2.ZERO
var _text_x := 0.0

func _init() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	focus_mode=Control.FOCUS_NONE
	_font.font_names=PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","PingFang SC","SimHei","sans-serif"])
	_font.fallbacks=[preload("res://snow_street/diary/ChillRoundF.res"),preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")]
	_font.font_weight=700
	_sb.bg_color=PAPER; _sb.border_color=EDGE; _sb.set_border_width_all(1); _sb.set_corner_radius_all(9)
	_sb.shadow_size=5; _sb.shadow_offset=Vector2(0,2); _sb.shadow_color=Color("3d1f1430"); _sb.anti_aliasing=true
	_poly.resize(10); _ring.resize(11)
	set_process(false)
func style(caption: String, seen: bool, phone: bool, reduced: bool) -> void:
	if _styled and caption==_caption and seen==_seen and phone==_phone and reduced==_reduced:
		_sync_process()
		return
	_caption=caption; _seen=seen; _phone=phone; _reduced=reduced; _styled=true
	_sync_process()
	if is_visible_in_tree():queue_redraw()
func _sync_process() -> void:
	set_process(is_inside_tree() and is_visible_in_tree() and not _reduced)
func _notification(what: int) -> void:
	if what==NOTIFICATION_RESIZED or what==NOTIFICATION_VISIBILITY_CHANGED or what==NOTIFICATION_ENTER_TREE:
		_sync_process()
		if is_visible_in_tree():queue_redraw()
func _process(delta: float) -> void:
	if _reduced or not is_visible_in_tree():
		_sync_process()
		return
	_acc+=delta
	if _acc>=1.0/30.0:
		_breath=fmod(_breath+_acc,TAU*10.0); _acc=0.0
		queue_redraw()
func _compute() -> void:
	var w:=size.x; var h:=size.y
	var tip_h:=minf(10.0 if _phone else 8.5,h*0.24)
	var hb:=minf(6.2 if _phone else 5.2,w*0.06)
	_paper_h=maxf(4.0,h-tip_h); _tip_base_w=hb*2.0
	var cy:=_paper_h*0.5
	var fs:=20 if _phone else 17
	var sr:=7.0 if _phone else 5.8
	var tw:=_measure(_caption,fs)
	var slot:=sr*3.0
	var gap_s:=6.0 if _phone else 5.0
	while fs>11 and slot+gap_s+tw>w-20.0:
		fs-=1; tw=_measure(_caption,fs)
	_font_size=fs
	var gx:=maxf(6.0,(w-(slot+gap_s+tw))*0.5)
	_star_pos=Vector2(gx+slot*0.5,cy); _text_x=gx+slot+gap_s
func _draw() -> void:
	if size.x<12.0 or size.y<12.0: return
	_compute()
	var w:=size.x; var h:=size.y
	var hb:=_tip_base_w*0.5; var cx:=w*0.5
	# 纸身与无接缝的小尖角（含同色柔影），0,0 即纸身左上，尖角顶点在 (w/2, h)。
	_tri[0]=Vector2(cx-hb,_paper_h); _tri[1]=Vector2(cx+hb,_paper_h); _tri[2]=Vector2(cx,h-0.5)
	draw_colored_polygon(_tri,Color("3d1f1424"))
	draw_style_box(_sb,Rect2(Vector2.ZERO,Vector2(w,_paper_h)))
	_tri[0]=Vector2(cx-hb,_paper_h-1.5); _tri[1]=Vector2(cx+hb,_paper_h-1.5); _tri[2]=Vector2(cx,h)
	draw_colored_polygon(_tri,PAPER)
	draw_line(Vector2(cx-hb+0.8,_paper_h),Vector2(cx+hb-0.8,_paper_h),PAPER,2.2,true)
	draw_line(Vector2(cx-hb,_paper_h),Vector2(cx,h-0.6),EDGE,1.2,true)
	draw_line(Vector2(cx+hb,_paper_h),Vector2(cx,h-0.6),EDGE,1.2,true)
	# 轻微呼吸只作用于小星，尖角始终钉在原处；精简动效时静止。
	var sr:=7.0 if _phone else 5.8
	var b:=0.0 if _reduced else sin(_breath*2.2)
	if _seen:
		draw_arc(_star_pos,sr*1.42,0.0,TAU,20,Color(PLUM.r,PLUM.g,PLUM.b,0.62),1.2,true)
		_draw_star(_star_pos,sr*0.9*(1.0+0.03*b),STAR_SEEN,1.1)
	else:
		draw_circle(_star_pos,sr*1.85,Color(1.0,0.82,0.36,0.14+0.08*b),true,-1.0,true)
		_draw_star(_star_pos,sr*(1.0+0.06*b),STAR_FILL,1.15)
	var baseline:=_star_pos.y+(_font.get_ascent(_font_size)-_font.get_descent(_font_size))*0.5
	draw_string(_font,Vector2(_text_x,baseline),_caption,HORIZONTAL_ALIGNMENT_LEFT,-1,_font_size,PINE)
func _measure(text: String, fs: int) -> float:
	var w:=_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	return w if w>0.0 and is_finite(w) else float(text.length())*float(fs)
func _draw_star(center: Vector2, r: float, fill: Color, lw: float) -> void:
	for i in 10:
		var ang:=-PI*0.5+float(i)*PI/5.0-0.08
		var p:=center+Vector2(cos(ang),sin(ang))*(r if i%2==0 else r*0.48)
		_poly[i]=p; _ring[i]=p
	_ring[10]=_poly[0]
	draw_colored_polygon(_poly,fill)
	draw_polyline(_ring,STAR_EDGE,lw,true)
