extends Control
## 统一入口。编辑器 F5 仍然直达训练场。
const GROUPS=[
	["圣诞街坊","a23c42",[
		["五小只过圣诞","snow_street/life","分队生活 · 泡汤 · 一起睡"],
		["雪灯电玩城","snow_street/life","北口广场直达双鼓舞台"],
		["漫步雪灯街坊","snow_street/street","自由镜头看外景"],
		["试玩圣诞小屋","christmas/home","圣诞夜的协作小故事"]]],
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
		["预览诺比样角","nobi_study/studio","对比侧脸和尾球"]]]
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

func paper(c:Color)->StyleBoxFlat:
	var bg:=StyleBoxFlat.new()
	bg.bg_color=c
	bg.set_corner_radius_all(13)
	bg.content_margin_left=18.
	bg.content_margin_top=3.
	bg.content_margin_bottom=34.
	bg.shadow_offset=Vector2(0,3)
	bg.shadow_color=Color("704f391e")
	bg.shadow_size=2
	return bg

func _ready():
	for j in GROUPS.size():
		var g:Array=GROUPS[j]
		var ink:=Color(g[1])
		for i in g[2].size():
			var entry:Array=g[2][i]
			var b:=Button.new()
			b.text=entry[0]
			b.set_meta("scene","res://"+entry[1]+".tscn")
			b.position=Vector2(56+296*j,254+109*i)
			b.size=Vector2(278,95)
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size",23)
			for state in ["","hover_","pressed_","focus_"]:b.add_theme_color_override("font_"+state+"color",ink)
			b.add_theme_stylebox_override("normal",paper(Color("fffdf7")))
			b.add_theme_stylebox_override("hover",paper(Color("fff1d2")))
			b.add_theme_stylebox_override("pressed",paper(Color("ebdcbf")))
			var focus:=paper(Color.TRANSPARENT)
			focus.set_border_width_all(2)
			focus.border_color=ink
			b.add_theme_stylebox_override("focus",focus)
			var sub:=Label.new()
			sub.text=entry[2]
			sub.add_theme_color_override("font_color",Color("6c635a"))
			sub.add_theme_font_size_override("font_size",16)
			sub.position=Vector2(19,53)
			sub.mouse_filter=MOUSE_FILTER_IGNORE
			b.add_child(sub)
			b.pressed.connect(launch.bind(b))
			add_child(b)
			buttons.append(b)
	notice.position=Vector2(56,722)
	notice.add_theme_color_override("font_color",Color("786352"))
	notice.text="选一个地方出发     ·     方向键选择，回车进入"
	add_child(notice)
	buttons[0].grab_focus()

func _draw():
	draw_rect(Rect2(0,0,1280,800),Color("f6eedf"))
	for i in 41:
		draw_line(Vector2(i*32,0),Vector2(i*32,800),Color("c4905a12"))
		draw_line(Vector2(0,i*32),Vector2(1280,i*32),Color("c4905a12"))
	var f:=ThemeDB.fallback_font
	draw_string(f,Vector2(56,108),"诺比小兔和朋友们的冒险",0,-1,43,Color("3d392f"))
	for i in 5:
		draw_texture_rect_region(FACE,Rect2(793+i*88,48+(i%2)*7,82,82),Rect2(i*192,0,192,192))
	for j in 4:
		var c:=Color(GROUPS[j][1])
		var x:=56+j*296
		draw_line(Vector2(x,167),Vector2(x+275,167),c,3.)
		draw_string(f,Vector2(x+4,222),GROUPS[j][0],0,-1,28,c)
		draw_string(f,Vector2(x+238,219),"0"+str(j+1),0,-1,19,c)
