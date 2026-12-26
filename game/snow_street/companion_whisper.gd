extends Control
## 一次只显示一句。坐标来自角色的实际头顶，尾巴避开屏幕边缘，所有输入穿透。
const INK:=Color("49312b")
const CREAM:=Color("fffbec")
const EDGE:=Color("b56d4b")
const COLORS:=["e36673","408bb2","df903e","9565b4","70a149"]
const HELLO:=[
	["哎呀，戳到我啦！","有好吃的才回头哦。","再点我可要跑啦！"],
	["在呢。","我听着呢。","要不要牵着走？"],
	["怎么啦？","我猜你还会点一下。","果然。"],
	["咔嚓！","这回换你摆个姿势！","别笑……我先笑了！"],
	["到！","包包我看着呢。","我在这里！再低一点！"]
]
const PET:={
	"ear":["耳朵也想暖一暖。","嗯……这边也好。","轻点，会垂下来的。","嘿！耳朵比我先动了。","叶子歪啦？"],
	"belly":["哈哈，等等！","别闹……噗。","笑出声就算我输。","抓不到我……哎呀！","萝卜也怕痒！"],
	"face":["脸都要让你揉扁啦。","手好暖，再靠一下。","唔，耳朵别蹭歪了。","胡子也跟着动了！","圆乎乎的，对吧？"],
	"paw":["拉钩！","手给你。","轻轻碰一下。","击掌！","我来带路！"],
	"leaves":["","","","","三片都要照顾到！"]
}
var _subtitle:=preload("res://snow_street/subtitle_flow.gd").new()
var _words:Label
var _elapsed:=0.
var line:=""
var tint:=Color.WHITE
var tip:=0.
var font:Font
var font_size:=21
var panel:=StyleBoxFlat.new()
var speaker:=-1
var star:=0.

func setup(game)->void:
	game.ui.add_child(self)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	font=game.ui.regular
	_words=Label.new()
	add_child(_words)
	_words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_words.add_theme_font_override("font",font)
	_words.add_theme_color_override("font_color",INK)
	_words.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_words.position=Vector2(30,0)
	panel.bg_color=CREAM
	panel.border_color=Color("78492eca")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(20)
	panel.shadow_size=5
	panel.shadow_offset=Vector2(0,3)
	panel.shadow_color=Color("36243735")
	hide()

func _draw()->void:
	var x:=tip
	draw_style_box(panel,Rect2(Vector2.ZERO,size))
	draw_colored_polygon(PackedVector2Array([Vector2(x-9,size.y-2),Vector2(x+7,size.y-2),Vector2(x-3,size.y+8)]),panel.border_color)
	draw_colored_polygon(PackedVector2Array([Vector2(x-9,size.y-4),Vector2(x+7,size.y-4),Vector2(x-3,size.y+5)]),CREAM)
	var c:=Vector2(18,size.y*.5)
	draw_circle(c+Vector2(-2.9,-4.1),2.3,tint,true,-1.,true)
	draw_circle(c+Vector2(3.1,-4.4),2.3,tint,true,-1.,true)
	draw_circle(c+Vector2(.1,2.3),4.1,tint,true,-1.,true)
	if star>.02:
		var p:=Vector2(size.x-6,4)
		for a in [Vector2.DOWN,Vector2.RIGHT]:
			draw_line(p-6.*a*star,p+6.*a*star,Color("e3a037"),2.4,true)

func update_bubble(game,cue:Array,t:float)->void:
	var previous:=speaker
	hide()
	speaker=-1
	if cue.is_empty() or not game.ui.visible or game.ui.page!="" or game.snapping:return
	var who:int=cue[0]
	if who<0 or t<cue[1] or t>=cue[2] or cue[3]=="":return
	var m:Node3D=game.art.models[who]
	var world:Vector3=m.global_position+Vector3.UP*(1.17 if who<4 else 1.1)*game.art.RATIO[who]
	var camera:Camera3D=game.camera
	if not m.is_visible_in_tree() or camera.is_position_behind(world):return
	var point:=camera.unproject_position(world)
	var view:=get_viewport_rect().size
	if not Rect2(Vector2.ZERO,view).has_point(point):return
	speaker=who
	line=cue[3]
	font_size=25 if game.ui.phone else 20
	tint=Color(COLORS[who])
	size=Vector2(ceilf(font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)+49.,font_size+23.)
	var light:=smoothstep(0.,.17,t-cue[1])*(1.-smoothstep(cue[2]-.19,cue[2],t))
	if game.ui.motion_off:light=1.
	var x:=clampf(roundf(point.x-size.x*.5),10.,view.x-size.x-10.)
	var y:=roundf(point.y-size.y-18.+6.*(1.-light))
	if y<9. or y>view.y-size.y-19.:return
	position=Vector2(x,y)
	tip=clampf(point.x-x,24.,size.x-24.)
	modulate.a=light
	var age:float=t-cue[1]
	if previous!=who or _words.text!=line or age<_elapsed:
		_elapsed=0.
		_subtitle=preload("res://snow_street/subtitle_flow.gd").new()
	if _words.text!=line:_words.text=line
	if _words.get_theme_font_size("font_size")!=font_size:_words.add_theme_font_size_override("font_size",font_size)
	_words.size=Vector2(size.x-37.,size.y)
	_subtitle.show_line(_words,line,str(who),game.ui.motion_off,(cue[2]-cue[1])*.6)
	_subtitle.tick(maxf(0.,age-_elapsed))
	_elapsed=age
	star=0. if game.ui.motion_off else sin(PI*clampf((t-cue[1])/.6,0.,1.))
	queue_redraw()
	show()

static func at(s:Dictionary,t:float)->Array:
	if s.is_empty():return []
	var l:int=s.lead
	var f:int=s.friend
	var two:=f>=0
	var ids:Array=s.ids
	var cues:=[]
	match s.kind:
		"greet":cues=[[l,.16,1.83,HELLO[l][s.index]]]
		"pet":cues=[[l,.27,2.48,PET[s.part][l]]]
		"sneak":
			cues=[[0,1.05,2.67,"就一小口。"],[1,2.78,4.87,"那嘴角的奶油呢？"],[0,5.,7.24,"……这块最大的给你！" if 4 not in ids else "最大的这块给 Yesbi！"]]
		"cake","chestnut":
			cues=[[l,.65,2.64,"数数，一人一块。" if two else "先尝尝边上的奶油。" if s.kind=="cake" else "栗子藏在里面呢。"]]
			if 4 in ids and l!=4:cues.append([4,3.04,5.53,"你的那块也留好啦！"])
		"cocoa":cues=[[l,.62,2.88,"趁热喝，凉了就不甜了。"],[f,3.1,5.2,"呼……有点烫嘴！"]]
		"train":cues=[[l,.55,2.68,"下一站，谁家门口？" if two else "呜——出发！"],[f,2.91,4.9,"先绕一圈再回家！"]]
		"card":cues=[[l,.52,2.6,"这里还空着一小块呢。"],[f,2.86,5.04,"留给我画只圆滚滚的小雪人！"]]
		"portrait":cues=[[l,.36,2.15,"都别笑哦。"],[f,2.45,4.74,"先笑的那位，重拍。" if f==2 else "你也进来呀！"]]
		"carrot":cues=[[l,.7,2.69,"不许把叶子也算上！" if l==4 else "这根长得好精神。"],[f,2.85,4.72,"好，你赢了。" if l==4 else "也有小叶子。"]]
		"flowers":cues=[[l,.69,2.5,"闻闻，花瓣上还有雪水呢。"],[f,2.7,4.81,"阿……嚏！"]]
		"milk","berry":cues=[[l,.83,2.86,"最后一颗……跑去哪里了？" if s.kind=="milk" else "草莓沉到底下了。"],[f,3.07,5.12,"转一下杯子试试。"]]
		"snow":cues=[[l,.63,2.76,"别动，顶着一小堆雪呢。" if two else "落在鼻子上了！"],[f,2.9,4.89,"你也有！"]]
		"shadow":cues=[[l,.47,2.25,"不许学我。"],[f,2.44,4.68,"不许学我。"]]
		"wink":cues=[[l,.51,2.29,"谁先眨眼谁就……"],[f,2.5,4.57,"你刚刚就眨了！"]]
		"yawn":cues=[[l,.71,2.35,"我才不……困……"],[f,3.25,5.31,"别冲着我打，要传染啦。"]]
		"breath":cues=[[l,.55,2.36,"呼……刚才真快。"],[f,2.63,4.85,"再歇两口气。"]]
		"waltz":cues=[[l,.8,2.69,"哒哒，哒！"]]
		"read":cues=[[2,.66,2.84,"等一下，这页有只小猫。" if two else "原来藏在这里呀。"],[f,3.1,5.42,"尾巴从下一页露出来了！"]]
		"lean":cues=[[0,.75,2.78,"就靠一下嘛，爪子走酸了。"],[1,3.33,5.24,"嗯，靠着吧，耳朵别压弯啦。"]]
		"look":cues=[[l,.74,2.94,"听，脚步声停了。" if two else "咦？"]]
		"signal":cues=[[l,.62,2.21,"看我这边！"],[f,2.45,4.92,"听见啦，走哪边？"]]
	for cue in cues:
		if cue[0] in ids and t>=cue[1] and t<cue[2]:return cue
	return []
