extends Control

## 依据玩家当前布置出题，同款家具都算。只有伸手求助才会标位置。
const H = preload("res://christmas/hearth.gd")
const RIDDLES = [
	"靠垫挤一挤，还能坐下两个朋友。","冬天也绿着，树尖有颗最亮的星。",
	"我眨眼，里面的朋友也眨眼。","冰箱上留着一张大家的照片。","拍全家福时，大家都站在我身上。",
	"一截木头喂下去，满屋子暖烘烘。","黑圆盘转起来，屋里就有了歌声。","钻进松松的被子，做个甜甜的梦。",
	"一排排故事，等你抽一本下来。","把面团放进去，等一阵饼干香。","推着热可可，还带了一包棉花糖。",
	"往土里浇点水，等我开一朵花。","一朵不会吃的蘑菇，天黑了会发光。","拆开蝴蝶结，里面有惊喜。",
	"黑键白键排排坐，等你弹一首歌。","萝卜当鼻子，暖气别开太大。","开饭啦，大家围着我坐。","一个人坐刚刚好，背后还有靠背。",
	"坐到一颗软软的星星上。","泡泡往上跑，小鱼绕着游。","没有铁轨的小列车，车厢里装着积木。",
	"圆耳朵，软肚皮，抱一抱这只熊。","矮矮的桌子，桌面拼着花。","睡前把日记收在床边的小柜子里。",
	"摇晃一下，里面的糖就会唱歌。","小小的松树，住在花盆里。","把鞋底踩在不会化的雪花上。","长长的条纹，铺在脚下跳格子。",
	"跨上木头小马，摇摇晃晃不出发。","站在地上数时间，钟摆来回摇。",
	"拿起画笔，在支架上添一抹晚霞。","茶壶坐在小炉上，壶嘴冒白气。",
	"橙色的根，绿色的叶，装了满满一篮。","一盆花，一串铃，轻轻一碰就响。","礼物要包好，哪只箱子里有彩带？"]
var game: Node3D
var targets := []
var cursor := 0
var mistakes := 0
var help := false
var gentle := false
var spark := Vector2.ZERO
var age := 1.
var line := Label.new()
var found := ""

func _ready() -> void:
	size = Vector2(1280,800)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(line)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("font_size",25)
	line.add_theme_color_override("font_color",Color("fff4cd"))
	line.add_theme_stylebox_override("normal",game._panel("16363df8",20,21))
	hide()

func begin() -> void:
	targets.clear()
	for obj in game.house.area().items:
		if not obj.kind in targets: targets.append(obj.kind)
	if targets.size()<3:
		game._notify("这间屋子再摆几样吧，有三种家具就能寻星。")
		return
	targets.shuffle()
	targets.resize(mini(5,targets.size()))
	cursor = 0
	mistakes = 0
	help = false
	gentle = false
	age = 1.
	found = ""
	game.stop_walk()
	game.mode = "hunt"
	game.note_left = 0.
	game.follow_blend = 0.
	show()
	refresh()

func refresh() -> void:
	var text := ""
	if cursor==targets.size():
		text = "一颗也没落下！" if mistakes or gentle else "全猜对了！"
		text += "  ·  收到「星河」合影相框"
	else:
		text = "  %d / %d    %s  " % [cursor+1,targets.size(),RIDDLES[targets[cursor]]]
	line.text = text
	line.reset_size()
	line.position = Vector2(640-line.size.x*.5,16)
	queue_redraw()
	game._refresh()

func menu() -> void:
	if cursor==targets.size():
		game._button(game.row,"用新相框拍照",take_photo,true)
		game._button(game.row,"再找一轮",begin)
	else:
		game._button(game.row,"给个提示",hint,help)
	game._button(game.row,"返回",game.leave)

func hint() -> void:
	help = true
	gentle = true
	game.note_left = 0.
	queue_redraw()

func take_photo() -> void:
	game.leave()
	game.start(4)
	game.frame_style(4)

func find(screen: Vector2) -> void:
	if cursor>=targets.size(): return
	var match_id: int = game.pick(screen,targets[cursor])
	if match_id<0:
		mistakes += 1
		game._notify("再看看，星星藏在别的地方。")
		game.note_left = 1.4
		return
	var key: int = targets[cursor]
	found = H.CATALOG[key][0]
	help = false
	spark = screen-game.hud.offset
	cursor += 1
	age = 0.
	game.note_left = 0.
	game.cue("invite" if cursor==targets.size() else "light_on")
	if cursor==targets.size():
		game.mark("hunt")
		game.mark("found_in"+str(game.house.current))
		if not mistakes and not gentle: game.mark("perfect_hunt")
		game.persist()
	refresh()

func message() -> String:
	if cursor==targets.size(): return "今晚找到了 %d 颗星，猜错 %d 次。" % [cursor,mistakes]
	if help: return "找一找"+H.CATALOG[targets[cursor]][0]+"，星星正在闪。"
	if age<.8: return "找到了！刚才的星星在"+found+"。"
	return "点一下谜底对应的家具，就能找到星星。"

func tick(delta: float) -> void:
	age += delta
	if help or age<1.: queue_redraw()

func _draw() -> void:
	if help and cursor<targets.size():
		for o in game.house.area().items:
			if o.kind!=targets[cursor]: continue
			var at: Vector2 = game.camera.unproject_position(Vector3(o.at.x,H.CATALOG[o.kind][3]*.4,o.at.y))-game.hud.offset
			var r := 26.+sin(game.clock*6.)*5.
			draw_arc(at,r,0,TAU,36,Color("825032"),7.,true)
			draw_arc(at,r,0,TAU,36,Color("fff6a4"),4.,true)
			game.keepsake._star_on(self,at,17.,Color("ffce4d"))
	if age<.74:
		for i in 13:
			var pos := spark+Vector2.RIGHT.rotated(TAU*i/13.)*(21+age*135.)+Vector2.DOWN*age*age*80.
			game.keepsake._star_on(self,pos,16.*(1.-age/.8),Color("fff9ac") if i%2 else Color("ffab44"))
