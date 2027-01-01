extends Control
## 统一入口。编辑器 F5 仍然直达训练场。
const GROUPS=[
	["圣诞街坊","a23c42",[
		["五小只过圣诞","snow_street/life","分队生活 · 泡汤 · 一起睡"],
		["雪灯电玩城","snow_street/life","北口广场直达双鼓舞台"],
		["漫步雪灯街坊","snow_street/street","自由镜头看外景"]]],
	["小镇","286253",[
		["试玩山镇","mill_hills/hills","第五版 · 沿山路去集章"],
		["试玩磨坊镇","mill_3d/street","第二版 · 居民与委托"],
		["试玩立体小镇","mill_3d/study","水磨坊与织工家"]]],
	["冒险","345574",[
		["启动训练场","lab/lab","动作与战斗预演"],
		["试玩旧船的灯","old_boat/story","去河岸读信拍照"],
		["预览旧船素材","old_boat/preview","翻看八页素材"]]],
	["角色","875126",[
		["预览五小只","nobi_study/friends","五只同框 · 两两互动"],
		["动作排练","nobi_study/rehearsal","单人、双人和全员连播"],
		["预览诺比样角","nobi_study/studio","定稿转台 · 正面与背面"]]]
]
const FACE=preload("res://snow_street/badges.res")
var buttons:Array[Button]=[]
var notice:=Label.new()

func launch(b:Button):
	if b.text=="雪灯电玩城":get_tree().set_meta("arcade_fast",true)
	var result:=get_tree().change_scene_to_file(b.get_meta("scene"))
	if result!=OK:
		if get_tree().has_meta("arcade_fast"):get_tree().remove_meta("arcade_fast")
		notice.text="暂时无法打开「"+b.text+"」  ·  "+error_string(result)

const Warm = preload("res://snow_street/ui/warm_ui.gd")
const Icons = preload("res://snow_street/ui/warm_icons.gd")
const TINT := [Warm.BERRY_SOFT, Warm.MINT, Warm.SKY, Warm.GOLD_SOFT]
const MOTIF := ["mug","view","book","people"]

func _ready():
	for j in GROUPS.size():
		var g:Array=GROUPS[j]
		var ink:=Color(g[1])
		var x:=42.+303.*j
		var motif:=Icons.mount(self,MOTIF[j],46.,ink)
		motif.position=Vector2(x+11,181)
		for i in g[2].size():
			var entry:Array=g[2][i]
			var b:=Button.new()
			b.text=entry[0]
			b.set_meta("scene","res://"+entry[1]+".tscn")
			b.position=Vector2(x,257+133*i)
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
			Warm.dress_button(b,"secondary",25,115)
			b.add_theme_font_override("font",Warm.MARKER)
			b.add_theme_color_override("font_color",ink)
			for state in ["normal","hover","pressed"]:
				var sb:=b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
				sb.set_corner_radius_all(Warm.R_CARD)
				sb.content_margin_top=0.
				sb.content_margin_bottom=38.
				if state=="normal":sb.border_color=TINT[j].darkened(.09)
				b.add_theme_stylebox_override(state,sb)
			b.size=Vector2(285,115)
			var sub:=Label.new()
			sub.text=entry[2]
			sub.add_theme_font_override("font",Warm.ROUND)
			sub.add_theme_color_override("font_color",Warm.EXIT_INK)
			sub.add_theme_font_size_override("font_size",18)
			sub.position=Vector2(22,65)
			sub.mouse_filter=MOUSE_FILTER_IGNORE
			b.add_child(sub)
			b.pressed.connect(launch.bind(b))
			add_child(b)
			buttons.append(b)
	notice.position=Vector2(42,699)
	notice.add_theme_font_override("font",Warm.ROUND)
	notice.add_theme_font_size_override("font_size",20)
	notice.add_theme_stylebox_override("normal",Warm.make_box(Warm.SAND,Color.TRANSPARENT,24,0,24,10))
	notice.add_theme_color_override("font_color",Warm.INK)
	notice.text="选一个地方出发     ·     方向键选择，回车进入"
	add_child(notice)
	buttons[0].grab_focus()

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Warm.PAPER)
	draw_texture_rect(Warm.paper_texture(),Rect2(Vector2.ZERO,size),true)
	draw_string(Warm.MARKER,Vector2(48,111),"诺比小兔和朋友们的冒险",0,-1,48,Warm.PINE_DEEP)
	for i in 5:
		var at:=Vector2(775+i*94,42+(i%2)*9)
		draw_circle(at+Vector2(41,41),45,TINT[(i+1)%4])
		draw_texture_rect_region(FACE,Rect2(at,Vector2(82,82)),Rect2(i*192,0,192,192))
	for j in GROUPS.size():
		var ink:=Color(GROUPS[j][1])
		var x:=42+j*303
		draw_style_box(Warm.make_box(TINT[j],Color.TRANSPARENT,30,0,0,0),Rect2(x,171,285,66))
		draw_string(Warm.MARKER,Vector2(x+66,214),GROUPS[j][0],0,-1,29,ink)
		draw_string(Warm.ROUND,Vector2(x+234,212),"0"+str(j+1),0,-1,21,ink)
