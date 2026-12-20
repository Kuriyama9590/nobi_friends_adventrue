extends RefCounted

## 点击家具后进入短活动。随时离开，不消耗道具、不重置已完成的回忆。
const H = preload("res://christmas/hearth.gd")
const NAMES = ["Nobi","Bobo","Bibi","Banban","Yesbi"]
const NOTES = ["哆","咪","嗦","啦"]
const TOPPINGS = ["杏仁","草莓","巧克力"]
const FOOD = ["原味","可可","莓果"]
const GIFT = ["松果帽","鹿角","草莓夹","小雏菊","蝴蝶结"]
const ACTIONS = {
	5:["添柴","把火盖好","松木噼啪响，两双脚又靠近了一点。","暖乎乎的余温留到了明天。","clap"],
	6:["放唱片","收唱片","踩着拍子，左右摇一摇。","最后一个音还在转。","cheer"],
	7:["盖被子","起床","被窝里还留着一个小小的位置。","伸个懒腰，再去找朋友吧。","doze"],
	8:["翻一页","往前翻","书签藏在了最后一页。","再读一遍，还是会笑出声。","wonder"],
	10:["加棉花糖","换杯热可可","漂着的棉花糖像一只小兔子！","给你留了最大的一杯。","eat"],
	11:["浇水","剪花","窗台上多开了一朵花。","剪下来的这一枝，送给你。","heart"],
	12:["开灯","关灯","蘑菇灯点亮了一圈蜂蜜色。","闭上眼，听雪落下来。","nod"],
	13:["拆开","扎好缎带","礼盒里掉出来一颗星。","等下一个人发现它。","cheer"],
	15:["堆雪人","换围巾","差点把鼻子吃掉了。","今年给雪人也织了一条。","wave"],
	16:["开饭","收拾餐桌","碟子排好队。小小的一份要给谁？","把饼干屑悄悄吃光。","eat"],
	17:["坐一坐","站起来","把靠背留给你。","换个伙伴坐坐看。","nod"],
	18:["打个盹","揉揉眼睛","刚好容得下一小团。","星星印到脸上啦。","doze"],
	19:["喂鱼","看鱼","四条鱼挤过来抢一粒面包屑。","水泡把窗外的星星托起来。","wonder"],
	20:["发车","到站","咔嗒咔嗒，下一站是圣诞树。","旅客请带好随身的胡萝卜。","wave"],
	21:["抱抱小熊","摸摸头","毛绒绒的，还有一点松木香。","小熊说，轮到你了。","heart"],
	22:["拼图","翻面","两块拼起来，正好是一颗心。","另一面画着小兔的脚印。","nod"],
	23:["翻开日记","夹好书签","记下今天一起回家的人。","把翘起的书角按平。","wonder"],
	24:["摇糖罐","分一颗","猜猜里面藏着什么味道。","最甜的那颗留给了你。","eat"],
	25:["挂星星","许愿","小小的松树也有了树顶星。","嘘，愿望留在心里。","clap"],
	26:["踩雪花","跳开","脚底好像真的沾了雪。","雪花都化成了小水珠。","cheer"],
	27:["跳格子","再跳回来","一、二、三，跳到红格子！","差一点点就跳出去了。","cheer"],
	28:["摇一摇","慢慢停下","摇过雪山，摇到了月亮。","小马也要休息啦。","wave"],
	29:["敲钟","轻轻报时","咚，屋子里的人都抬起了头。","再晚一点也没关系。","wonder"],
	30:["画一笔","换画纸","雪山顶上多了一道晚霞。","下一幅画，画我们吧。","clap"],
	31:["煮茶","倒茶","橘皮香从壶嘴钻了出来。","小心烫，吹一吹再喝。","nod"],
	32:["选萝卜","分一根","这根的叶子最精神！","两个人，各拿一半。","eat"],
	33:["摇铃","闻花","叮铃，叮铃，开花啦。","花里藏了一点甜甜的香味。","heart"],
	34:["包礼物","换缎带","把蝴蝶结再系紧一点。","丝带的另一头，一直牵到你手里。","clap"]}
const STORIES = ["第一夜，小松鼠在门口放下一粒松子。","第二夜，门缝里多了一条迷你围巾。","第三夜，门开了。原来里面住着一棵怕冷的小松树。"]
const SOCIAL = ["击掌","送颗心","一起跳","猜拳"]
const MOVES = ["剪刀","石头","布"]
var game: Node3D
var center := Vector3.ZERO
var index := -1
var kind := -1
var obj: Dictionary
var result := ""
var act := -1
var step := 0
var flavor := 0
var order := -1
var recipe := 0
var pastry: Node3D
var phrase := []
var played := -1
var round_no := 0
var meter := 0.
var progress_bar: Control
var notes := []
var music_box: AudioStreamPlayer
var last_note := -1
var elapsed := 0.
var subject := Vector3.ZERO

func start(i: int) -> void:
	index = i
	order = -1
	kind = -1
	result = ""
	act = -1
	step = 0
	game.note_left = 0
	game.timer = 0.
	if i>=0:
		obj = game.house.area().items[i]
		kind = obj.kind
		var span: Vector2 = game.span
		var p: Vector2 = obj.at.clamp(Vector2(2.13,1.04),span-Vector2(2.13,1.36))
		center = Vector3(p.x,.69,p.y+.29)
		game.room.spotlight(index)
		subject = center-Vector3(0,.69,.29)
		focus_piece()
		if kind==14:
			make_notes()
			round_no = 0
		if kind==9:
			progress_bar = Control.new()
			game.hud.add_child(progress_bar)
			progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			progress_bar.position = Vector2(390,103)
			progress_bar.draw.connect(draw_meter)
	else:
		var p: Vector2 = game.span*.5
		if game.house.current==0: p = game.house.area().items[4].at
		p = p.clamp(Vector2(2.1,1.3),game.span-Vector2(2.1,1.35))
		center = Vector3(p.x,.55,p.y)
		game.room.spotlight(4 if game.house.current==0 else -2)
	arrange()

func focus_piece() -> void:
	var node: Node3D = game.room.fixtures[index]
	node.rotation.y = 0.
	node.position = subject
	for j in game.room.fixtures.size():
		if j==index: continue
		var other: Dictionary = game.room.data.items[j]
		game.room.fixtures[j].visible = other.kind in H.SOFT or other.at.y<subject.z-2.4

func arrange() -> void:
	for i in [game.selected,game.partner]:
		var side := -1. if i==game.selected else 1.
		var pt := Vector3(center.x+side*.37,.026,center.z)
		if kind>=0:
			var extent: float = H.CATALOG[kind][1]
			pt.x = center.x+side*(extent*.5+.381)
			pt.z = center.z+.36
			if kind in [7,17,18,26,27,28] and obj.on:
				pt.x = center.x+side*.294
				pt.z = center.z+.12
				pt.y = {7:.67,17:.561,18:.24,26:.032,27:.032,28:.72}[kind]
				if i!=game.selected and kind in [17,18,28]: pt = Vector3(center.x+.79,.025,center.z+.44)
		game.poses[i] = pt

func button(text: String, callable: Callable, chosen:=false) -> void:
	game._button(game.row,text,callable,chosen)

func menu() -> void:
	if kind==-1:
		game._button(game.strip,"换成 "+NAMES[game.partner]+" 操作",switch_friend)
		game._button(game.strip,"换个伙伴",rotate_partner)
		game._button(game.strip,"翻礼物",game.play_cards)
		if step==1:
			for i in 3: button(MOVES[i],guess.bind(i))
			button("其他动作",reset)
		else:
			for i in 4: button(SOCIAL[i],together.bind(i),act==i)
	elif kind==9:
		if step in [0,4]:
			game._button(game.strip,"点单簿  ·  %d / 5" % orders_done(),show_orders)
		if step in [0,1] and order>=0:
			game._button(game.strip,NAMES[order]+" 想吃 "+order_name(order)+"   ×",reset,true)
		match step:
			0:
				for i in 3: button(FOOD[i]+"面团",mix.bind(i))
				button("配方册",recipe_book)
			1:
				for i in 3: button(TOPPINGS[i],bake.bind(i))
			2: button("现在出炉",serve,true)
			3:
				button("分给 "+NAMES[game.partner],feed,true)
				if order<0: button("换个伙伴",rotate_partner)
				button("再烤一盘",reset)
			4: button("再烤一盘",reset,true)
			5: button("挑面团",reset,true)
			6:
				for i in 5:
					if i!=game.selected:
						button("给 "+NAMES[i]+" 烤",order_for.bind(i),not game.house.stamps.has("order"+str(i)))
				button("自由烘焙",reset)
	elif kind==14:
		if step==0:
			button("接旋律",new_phrase,true)
			button("自由弹奏",free_play)
		elif step==1:
			button("再听一遍",replay)
		elif step in [2,3]:
			for i in 4: button(NOTES[i],key.bind(i),i==played)
			if step==2: button("再听一遍",replay)
			else: button("接旋律",new_phrase)
		else:
			button("下一段" if round_no<3 else "再来一轮",new_phrase,true)
			button("自由弹奏",free_play)
	else:
		button(ACTIONS[kind][int(obj.on)],activate,true)
		button("换个伙伴",rotate_partner)
		if kind==13 and obj.on: button("试戴礼物",gift)

func switch_friend() -> void:
	var who: int = game.partner
	game.leave()
	game.select_friend(who)

func rotate_partner() -> void:
	game.partner = (game.partner+1)%5
	if game.partner==game.selected: game.partner = (game.partner+1)%5
	result = ""
	act = -1
	arrange()
	game._refresh()

func remember(key_name: String) -> void:
	game.mark(key_name)
	game.persist()

func reset() -> void:
	order = -1
	if is_instance_valid(pastry): pastry.queue_free()
	step = 0
	act = -1
	result = ""
	game._refresh()

func together(which: int) -> void:
	act = which
	game.timer = 0.
	if act==3:
		step = 1
		result = "一、二、三，一起出！"
	else:
		result = ["啪！手心也跟着热起来。","这颗心，刚好够两个人捧。","再跳高一点，就能碰到星星。"][act]
		remember("pal"+str(game.selected))
		game.cue("invite")
	game._refresh()

func guess(pick: int) -> void:
	var other := randi_range(0,2)
	result = "%s 出%s，%s 出%s。%s" % [NAMES[game.selected],MOVES[pick],NAMES[game.partner],MOVES[other],["一样！再来一次？","你赢啦！","这回让你先选点心。"][posmod(pick-other,3)]]
	remember("pal"+str(game.selected))
	step = 0
	game.cue("select")
	game._refresh()

func activate() -> void:
	obj.on = not obj.on
	if kind in [15,22,30,34]: obj.tone = (obj.tone+1)%4
	game.room.refresh(index)
	focus_piece()
	game.timer = 0.
	act = 0
	result = ACTIONS[kind][2 if obj.on else 3]
	if kind==8: result = STORIES[game.house.stamps.get("use8",0)%3]
	if kind==6: game.audio_option(true,obj.on)
	if kind in [5,12]: game.cue("light_on" if obj.on else "light_off")
	else: game.cue("invite")
	remember("use"+str(kind))
	arrange()
	game._refresh()

func gift() -> void:
	var friend: int = game.selected
	var slot := 0 if friend<2 else 3
	game.house.wear[friend][slot] = [3,2,2,1,4][friend]
	var look: Array = game.house.wear[friend]
	game.memory.wear(friend,look[0]!=0,look[1]!=0)
	remember("wear"+str(friend))
	result = "给 "+NAMES[friend]+" 的"+GIFT[friend]+"，戴上刚刚好。"
	game.cue("coat")

func order_name(i: int) -> String:
	var code: int = H.ORDERS[i]
	return FOOD[floori(code/3.)]+" · "+TOPPINGS[code%3]

func orders_done() -> int:
	var amount := 0
	for i in 5: amount += int(game.house.stamps.has("order"+str(i)))
	return amount

func show_orders() -> void:
	reset()
	step = 6
	game._refresh()

func order_for(i: int) -> void:
	if i==game.selected: return
	game.partner = i
	order = i
	step = 0
	arrange()
	game._refresh()

func orders() -> String:
	var text := "   窗边的饼干串    ·    %d / 5   \n\n" % orders_done()
	for i in 5:
		var mark := "★" if game.house.stamps.has("order"+str(i)) else "☆"
		text += "   "+mark+"  "+NAMES[i]+"    "+order_name(i)+("   ·  主厨" if i==game.selected else "")+"   \n"
	return text+"\n   换位主厨，可以给原来的主厨烤一份。   "

func recipe_book() -> void:
	step = 5
	game._refresh()

func recipes() -> String:
	var text := "   雪夜饼干店    ·    出炉记录  \n\n"
	for i in 3:
		var row := ""
		for j in 3:
			var code := str(i*3+j)
			var glyph := "★" if game.house.stamps.has("perfect"+code) else ("●" if game.house.stamps.has("recipe"+code) else "○")
			row += "    "+glyph+" "+TOPPINGS[j]
		text += "   "+FOOD[i]+"   "+row+"   \n"
	return text+"\n   ○ 待尝试       ● 做过啦       ★ 金黄酥脆   "

func mix(which: int) -> void:
	flavor = which
	step = 1
	game.cue("select")
	game._refresh()

func bake(which: int) -> void:
	recipe = flavor*3+which
	step = 2
	game.timer = 0.
	meter = 0.
	obj.on = true
	game.room.refresh(index)
	focus_piece()
	game.cue("light_on")
	game._refresh()

func serve() -> void:
	var perfect := absf(meter-.5)<=.15
	step = 3
	obj.on = false
	game.room.refresh(index)
	focus_piece()
	result = FOOD[flavor]+TOPPINGS[recipe%3]+"小饼干  ·  "+("金黄酥脆！" if perfect else "松松软软的。")
	if perfect:
		game.mark("golden")
		game.mark("perfect"+str(recipe))
	if is_instance_valid(pastry): pastry.queue_free()
	pastry = game.room.biscuit(flavor,recipe%3,perfect)
	pastry.rotation.x = -.37
	remember("recipe"+str(recipe))
	game.cue("light_off")
	game._refresh()

func feed() -> void:
	step = 4
	game.timer = 0.
	result = NAMES[game.partner]+" 接住热饼干，把另一半塞了回来。"
	if recipe==H.ORDERS[game.partner]:
		var key_name := "order"+str(game.partner)
		var done: bool = game.house.stamps.has(key_name)
		if not done:
			game.mark(key_name)
			game.room.hang_biscuits()
			result = "窗边多了一块饼干挂饰！   ·   %d / 5" % orders_done()
			if orders_done()==5: result = "五份都送到啦！窗边的饼干串挂满了。"
		else: result = "又是最喜欢的味道！"+NAMES[game.partner]+" 眯起了眼。"
	elif order>=0: result = "这份也很好吃。下次试试"+order_name(game.partner)+"吧。"
	game.cue("bite")
	remember("pal"+str(game.selected))
	game._refresh()

func draw_meter() -> void:
	if step!=2: return
	progress_bar.draw_rect(Rect2(-4,-4,508,32),Color("19383d"))
	progress_bar.draw_rect(Rect2(0,0,500,24),Color("f49b62"))
	progress_bar.draw_rect(Rect2(175,0,150,24),Color("6bc894"))
	progress_bar.draw_circle(Vector2(500*meter,12),15,Color("fff2b2"))

func make_notes() -> void:
	if music_box: return
	music_box = AudioStreamPlayer.new()
	game.add_child(music_box)
	for hz in [523.25,659.25,783.99,880.]:
		var samples := PackedByteArray()
		samples.resize(22050)
		for i in 11025:
			var t := i/22050.
			var phi: float = t*TAU*hz
			var envelope := minf(1.,t*120.)*exp(-8.*t)*(1.-2.*t)
			samples.encode_s16(i*2,int(9700*envelope*(sin(phi)+.19*sin(2.*phi))))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = 22050
		wav.data = samples
		notes.append(wav)

func tone(note: int) -> void:
	played = note
	if not game.house.sound: return
	music_box.stream = notes[note]
	music_box.play()

func free_play() -> void:
	result = ""
	step = 3
	played = -1
	game._refresh()

func new_phrase() -> void:
	if round_no>=3: round_no = 0
	phrase.clear()
	for i in 3+round_no: phrase.append(randi_range(0,3))
	replay()

func replay() -> void:
	step = 1
	played = -1
	last_note = -1
	elapsed = 0.
	result = ""
	game._refresh()

func key(note: int) -> void:
	tone(note)
	if step==2:
		if note!=phrase[last_note]:
			result = "差一点！从第一拍再试一次。"
			last_note = 0
		else:
			result = ""
			last_note += 1
			if last_note==phrase.size():
				step = 4
				round_no += 1
				result = "接上啦！  "+str(round_no)+" / 3" if round_no<3 else "合奏完成，大家鼓起了掌！"
				remember("melody")
	game._refresh()

func tick(delta: float) -> void:
	if kind==9:
		meter = .5-.5*cos(game.timer*2.88)
		progress_bar.queue_redraw()
		game.room.sweet.hide()
		if is_instance_valid(pastry):
			pastry.visible = step==3 or (step==4 and game.timer<1.07)
			var u := smoothstep(.02,.84,game.timer) if step==4 else 0.
			var goal: Vector3 = game.poses[game.partner]+Vector3(-.066,.31*game.Cast.RATIO[game.partner],.161)
			pastry.position = (subject+Vector3(0,1.282,.316)).lerp(goal,u)+Vector3.UP*.23*sin(u*PI)
			pastry.rotation.z = .306*sin(game.timer*2.)
			pastry.scale = Vector3.ONE*(1.-.51*u)
	elif kind==14 and step==1:
		elapsed += delta
		var n := int(elapsed/.83)
		if n>=phrase.size():
			step = 2
			played = -1
			last_note = 0
			game._refresh()
		elif n!=last_note:
			tone(phrase[n])
			last_note = n
	elif kind==-1 and act in [0,1,2]:
		arrange()
		for i in [game.selected,game.partner]:
			if act==2: game.poses[i].y += .19*abs(sin(game.timer*4.))
			else: game.poses[i].x += (.13 if i==game.selected else -.13)*sin(game.timer*3.)
	elif kind>=0 and obj.on:
		var model: Node3D = game.room.fixtures[index]
		if kind in [6,21,28,29]: model.rotation.z = .048*sin(game.timer*4.)
		if kind==20: model.position.x = subject.x+.22*sin(game.timer*2.)

func clip(who: int) -> String:
	if kind==-1: return "idle" if act<0 else ["clap","heart","cheer","wonder"][act]
	if kind==9: return "eat" if step==4 and game.timer<1.6 else ("clap" if step==3 else "wonder")
	if kind==14: return "cheer" if step==4 else ("nod" if who==game.selected else "clap")
	if act<0 or (not obj.on and kind in [7,17,18,28]): return "idle"
	return ACTIONS[kind][4]

func hint() -> String:
	if result: return result
	var pair: String = NAMES[game.selected]+" 和 "+NAMES[game.partner]
	if kind==-1: return pair+"   ·   想一起做什么？"
	if kind==9 and step==6: return "给朋友烤出喜欢的口味，窗边会多一块饼干挂饰。"
	if kind==9: return ["先选一种面团。","再挑一样配料。","圆点进入绿色时出炉，烤出金黄色！","和身边的朋友分一块吧。","","九种搭配都可以试试。"][step]
	if kind==14:
		if step==1: return NAMES[game.partner]+" 在弹第 %d 拍   ·   %s" % [last_note+1,NOTES[maxi(0,played)]]
		if step==2: return "轮到你啦，按刚才的顺序弹。   %d / %d" % [last_note,phrase.size()]
		if step==3: return "慢慢弹，朋友们会跟着打拍子。"
		return "听一段，再把旋律接下去。"
	return H.CATALOG[kind][0]+"   ·   "+pair

func end() -> void:
	if is_instance_valid(pastry): pastry.queue_free()
	if kind==9:
		progress_bar.queue_free()
		if obj.on:
			obj.on = false
			game.room.refresh(index)
	if music_box: music_box.stop()
	if index>=0:
		game.room.fixtures[index].rotation.z = 0.
		game.room.place(index)

func page_text(id: int) -> String:
	var marks: Dictionary = game.house.stamps
	if id==5:
		var count := 0
		for i in 9: count += int(marks.has("recipe"+str(i)))
		var pairs := 0
		for i in 5:
			for k in 2: pairs += int(marks.has("share%d%d" % [i,k]))
		return "  平安夜  /  我们的家    ★  %d  \n\n  房间  %d / 6       烘焙配方  %d / 9  \n  分食  %d / 10     接住旋律  %d 次  \n  金黄饼干  %d 盘     合影  %d 次  \n  翻礼物  %d 次     最佳  %d 轮  \n\n  寻星  %d 次     全猜对  %d 次  " % [game.house.complete_count(),game.house.rooms.size(),count,pairs,marks.get("melody",0),marks.get("golden",0),marks.get("photo",0),marks.get("cards",0),marks.get("best",0),marks.get("hunt",0),marks.get("perfect_hunt",0)]
	var text: String = "  "+NAMES[id]+"  /  今晚想做的事   " + str(game.house.stars(id)) + "/4  \n\n"
	var tasks := ["挑一身喜欢的搭配","和 "+NAMES[(id+1)%5]+" 分星星饼干","把草莓递给 "+NAMES[(id+2)%5],"找个朋友一起玩"]
	for j in 4:
		var done := marks.has(game.house.wishes(id)[j])
		text += ("  ★  " if done else "  ☆  ")+tasks[j]+"   \n"
	return text+"\n  "+["想给 Bobo 留下最暖和的位置。","悄悄地，把最大的那一角留给你。","再等一等，我要看完最后一页。","这次记得把我也拍进去哦。","草莓尖尖，甜的。"][id]+"  "
