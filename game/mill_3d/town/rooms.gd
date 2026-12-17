extends Node2D

## 入口方向、四处分区和楼梯与《关键建筑与船舱》一致。状态随同一趟旅行保留。
const Party = preload("res://old_boat/party.gd")
const Paper = preload("res://mill_3d/town/landscape_paint.gd")
const Outfit = preload("res://old_boat/trail_outfit.gd")
const Interior = preload("res://mill_3d/town/rooms_art.gd")
const Prop = preload("res://mill_3d/town/rooms_props.gd")
const HOUSES := {
	"01":["水磨坊",["wheel","mill","grain","up"],["hoist","wheat","repair","down"]],
	"02":["双钟楼",["rope","score","keeper","up"],["spring","ice","vista","down"]],
	"03":["冒险者公会",["requests","map","guild","photo"]],
	"05":["面包房",["oven","mix","taste","up"],["bed","book","basket","down"]],
	"06":["河谷驿站",["post","list","bench","up"],["watch","guest","cases","down"]],
	"07":["船娘家",["soup","knot","dinner","seat"]],
	"12":["木刻坊",["carve","dye","paper","dry"]],
	"17":["冰市管事房",["wage","market_list","receipts","reply"]]
}
const NAMES := {
	"wheel":"进水柄","mill":"磨盘","grain":"接粮台","up":"上楼","hoist":"吊粮口","wheat":"储麦间","repair":"检修台","down":"下楼",
	"rope":"绳环","score":"钟谱","keeper":"守钟人","spring":"迎春钟","ice":"融冰钟","vista":"瞭望窗",
	"requests":"委托墙","map":"冒险地图","guild":"登记柜台","photo":"合影桌",
	"oven":"烤炉","mix":"备料台","taste":"试吃桌","bed":"两张窄床","book":"写回信","basket":"面包篮",
	"post":"邮件柜","list":"旅客名册","bench":"候车长凳","watch":"值班室","guest":"旅客房","cases":"行李架",
	"soup":"灶台","knot":"绳结架","dinner":"饭桌","seat":"长凳",
	"carve":"刻板架","dye":"上色台","paper":"拓印桌","dry":"晾纸架",
	"wage":"工钱簿","market_list":"冰市名册","receipts":"收条夹","reply":"冰市回铃","exit":"出门"
}
const PADS := [Vector2(260,277),Vector2(1020,277),Vector2(368,476),Vector2(912,476)]
const ANCHORS := [Vector2(260,205),Vector2(1020,205),Vector2(210,483),Vector2(1070,483)]
const FOOT_LINE := 220

class RoomPaths extends Party.Paths:
	func allows(p: Vector2) -> bool:
		if not Rect2(86,224,1108,329).has_point(p): return false
		return p.y < 370 or p.y > 507 or (p.x > 341 and p.x < 939)

signal changed(title: String,line: String,choices: Array)
signal finished()
signal sound(key: String)
signal set_hour(hour: int,minute: int)
var paused := false
var room_id := ""
var level := 1
var mode := ""
var nearby := ""
var spots := {}
var flags: Dictionary
var party := Party.new(RoomPaths.new())
var editor := LineEdit.new()
var _room := Interior.new()
var _scene := Node2D.new()
var _inspect := Interior.new()
var _piece := Prop.new()
# 柜台里的人物直接画在道具上。锚点随柜台一起缩放，坐标取自 rooms_props._person。
var _resident := Marker2D.new()
var _voice: Node2D
var _contact := Paper.new()
var _props: Array[Prop] = []
var _cast: Array[Party.Actor] = []
var _wardrobe := Outfit.new()
var _cloth: Array[Outfit.Kerchief] = []
var _choices := {}
var _clip := "idle"
var _time := 0.0
const STAIR_TIME := .76
var _stair_target := 0
var _stair_time := 0.
var _stair_cover := Paper.new()
var _stair_group := CanvasGroup.new()
var _clock_minute := -1


func _ready() -> void:
	add_child(_scene)
	_scene.add_child(_room)
	_scene.add_child(party)
	party._factor = 1.16
	party.indoor = true
	_wardrobe.attach(party)
	# 只在楼梯挡到背后的队伍时淡化整个构件，避免栏杆和踏板逐层叠出重影。
	_stair_group.z_index = (roundi(ANCHORS[3].y)-FOOT_LINE)*10
	_scene.add_child(_stair_group)
	for i in 4:
		var prop := Prop.new()
		prop.position = ANCHORS[i]
		prop.z_index = 10 if i < 2 else (roundi(prop.position.y)-FOOT_LINE)*10
		_scene.add_child(prop)
		_props.append(prop)
	_stair_cover.z_index = 3990
	_stair_cover.draw.connect(_draw_crossing)
	add_child(_stair_cover)
	_stair_cover.hide()
	add_child(_inspect)
	_inspect.close = true
	_inspect.z_index = 110
	_inspect.add_child(_piece)
	_piece.add_child(_resident)
	_piece.position = Vector2(640,345)
	_piece.scale = Vector2.ONE * 1.55
	_inspect.add_child(_contact)
	_contact.draw.connect(_shadows)
	for i in 5:
		var actor: Party.Actor = Party.Friend.instantiate()
		actor.set_hero(Party.Actor.HEROES[i])
		actor.scale = Vector2.ONE * 0.75 * Party.Yard.RATIO[i]
		_inspect.add_child(actor)
		_cast.append(actor)
		var cloth := Outfit.Kerchief.new()
		actor.neck.add_child(cloth)
		cloth.setup(i,Vector2.ZERO)
		_cloth.append(cloth)
	_inspect.hide()
	editor.position = Vector2(649,158)
	editor.size = Vector2(426,62)
	editor.z_index = 200
	editor.max_length = 12
	editor.alignment = HORIZONTAL_ALIGNMENT_CENTER
	editor.add_theme_font_override("font",_room.font)
	editor.add_theme_font_size_override("font_size",27)
	editor.add_theme_color_override("font_color",Color("473137"))
	editor.add_theme_color_override("font_placeholder_color",Color("856457"))
	editor.add_theme_color_override("caret_color",Color("b75431"))
	var field := StyleBoxFlat.new()
	field.bg_color = Color("fffbe2")
	field.set_corner_radius_all(15)
	field.set_border_width_all(3)
	field.border_color = Color("d7934a")
	editor.add_theme_stylebox_override("normal",field)
	var focus := field.duplicate() as StyleBoxFlat
	focus.border_color = Color("ffc453")
	editor.add_theme_stylebox_override("focus",focus)
	editor.text_submitted.connect(func(_name: String): choose(0))
	editor.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			editor.accept_event()
			cancel())
	add_child(editor)
	editor.hide()


func begin(id: String, progress: Dictionary) -> void:
	_stair_target = 0
	_stair_cover.hide()
	room_id = id
	var stairs: bool = HOUSES[id].size()==3
	var holder := _stair_group as Node2D if stairs else _scene
	if _props[3].get_parent()!=holder: _props[3].reparent(holder,false)
	_props[3].z_index=0 if stairs else _stair_group.z_index
	_stair_group.self_modulate.a=1.
	_stair_group.visible=stairs
	flags = progress
	_room.flags = flags
	_inspect.flags = flags
	_piece.flags = flags
	for prop in _props: prop.flags = flags
	_enter(1,false)


func talker() -> Node2D:
	# 自由行走时提示跟随领队。特写中的布局、输入、书信和旁白不冒充角色对白。
	if not paused: return party.leader
	match mode:
		"keeper","deliver","stool","enrol","salt","apron","sack": return _resident
		"guild": return _resident if flags.get("registered") else _cast[4]
		"grain": return _resident if flags.get("scale") else null
		"taste","seat","speak": return _cast[0]
		"knot": return null if flags.get("together") else _cast[0]
		"wheel": return _cast[3] if flags.get("mill_on") else null
		"spring": return _cast[1]
		"vista": return _cast[4] if flags.get("spring_bell") else null
		"mix": return _cast[2] if flags.get("sack") else null
	return _voice


func _enter(next: int,stairs: bool) -> void:
	level = next
	spots.clear()
	var keys: Array = HOUSES[room_id][level]
	for i in 4:
		spots[keys[i]] = PADS[i]
		_props[i].key = keys[i]
		_props[i].queue_redraw()
	if level == 1: spots.exit = Vector2(640,535)
	_room.house = room_id
	_room.upper = level == 2
	_clock_minute=flags.get("minute",540) if Interior.Dressing.has_clock(room_id,_room.upper) else -1
	_room.labels = keys.map(func(key): return NAMES[key])
	_room_light(flags.get("minute",540) >= 1080 or flags.get("minute",540) < 360)
	_room.queue_redraw()
	if stairs:
		party._arrive(PADS[3], [Vector2.ZERO,Vector2(-119,-15),Vector2(-236,24),Vector2(-346,0),Vector2(-419,46)])
	else:
		party._arrive(Vector2(640,355), [Vector2.ZERO, Vector2(-119,-28), Vector2(119,-28),
			Vector2(-222,-4), Vector2(220,-5)])
	if crossing_stairs(): _dress()
	else: _resume()


func _resume() -> void:
	mode = ""
	_voice = null
	paused = false
	_inspect.hide()
	_scene.show()
	_dress()
	editor.release_focus()
	editor.hide()
	for prop in _props: prop.queue_redraw()
	_prompt(true)


func _prompt(force: bool) -> void:
	var key := ""
	var reach := 125.0
	for k in spots:
		var d := party.leader.position.distance_to(spots[k])
		if k=="exit" and d>79.0: continue
		if d < reach:
			reach = d
			key = k
	if not force and nearby == key: return
	nearby = key
	_room.focus = NAMES.get(key,"")
	_room.queue_redraw()
	var title := str(HOUSES[room_id][0]) + (" · 二楼" if level == 2 else " · 一楼")
	var text := "用方向键或 WASD 走近想看的东西，按 E 互动。"
	if key in ["exit","up","down"]: text = "按 E " + NAMES[key] + "。"
	elif key != "": text = "按 E 查看「" + NAMES[key] + "」。"
	changed.emit(title,text,[NAMES.get(key,"看布局")])


func _room_light(night: bool) -> void:
	# 白天窗外的暖光和夜晚室内的冷影也落在人物、家具上。保留灯芯及炉火的暖色。
	_room.lit = night
	var light := Color("c3bdce") if night else Color("fff6e8")
	party.modulate = light
	for actor in _cast: actor.modulate = light
	for prop in _props:
		prop.modulate = light.lerp(Color("ffdaaa"),.41) if night and prop.key in ["oven","soup"] else light


func _dress(delta := 0.0) -> void:
	if _wardrobe.worn != flags.get("scarf",false): _wardrobe.toggle()
	_wardrobe.advance(delta,0.52 if _room.lit else 0.0)
	# 头、手、耳朵各有局部绘制层。按脚底深度给整只角色留足十层。
	for actor in party.actors:
		actor.z_index = (roundi(actor.position.y)-FOOT_LINE)*10
	if _stair_group.visible:
		var fade := 0.
		for actor in party.actors:
			var p := actor.position
			if p.y>=370: continue
			var overlap := smoothstep(955,1030,p.x)*smoothstep(220 if level==1 else 325,370,p.y)
			fade = maxf(fade,overlap)
		_stair_group.self_modulate.a = 1.-fade*.74


func crossing_stairs() -> bool:
	return _stair_target!=0


func _start_crossing(next: int) -> void:
	_stair_time = 0.
	_stair_target = next
	paused = true
	_stair_cover.show()
	_stair_cover.queue_redraw()
	sound.emit("creak")


func _draw_crossing() -> void:
	# 同一机位从楼板暗面下穿过。两层都在中间一小段完全遮住，再反向透光。
	var t := _stair_time/STAIR_TIME
	var y := lerpf(-170.,965.,t if _stair_target==2 else 1.-t)
	var shade := smoothstep(0.,.44,t)*(1.-smoothstep(.56,1.,t))
	_stair_cover.draw_rect(Rect2(0,-66,1280,800),Color("130f18",shade))
	var band := Color("0b0711",shade*.69)
	for sign_y in [-1,1]:
		var far_y: float = y + sign_y*269.
		_stair_cover.wash(Rect2(0,minf(y,far_y),1280,269),band if sign_y==1 else Color(band,0),
			Color(band,0) if sign_y==1 else band)


func _cross_floor(delta: float) -> void:
	_stair_time += delta
	if _stair_time>=STAIR_TIME*.5 and level!=_stair_target:
		_enter(_stair_target,true)
	_stair_cover.queue_redraw()
	if _stair_time>=STAIR_TIME:
		_stair_target=0
		_stair_cover.hide()
		_resume()


func walk(direction: Vector2,run: bool,delta: float) -> void:
	if crossing_stairs():
		_cross_floor(delta)
		return
	if paused:
		_time += delta
		_piece.advance(delta)
		_perform(delta)
		return
	party.advance(direction,minf(delta,0.08),run)
	_dress(delta)
	if _clock_minute>=0 and _clock_minute!=flags.get("minute",540):
		_clock_minute=flags.get("minute",540)
		_room.queue_redraw()
	var night: bool = flags.get("minute",540) >= 1080 or flags.get("minute",540) < 360
	if _room.lit != night:
		_room_light(night)
		_room.queue_redraw()
	for prop in _props: prop.advance(delta)
	_prompt(false)


func cancel() -> void:
	if crossing_stairs():
		# 过梁前取消仍留在原层，过梁后从已抵达的楼梯口恢复。
		_stair_target=0
		_stair_cover.hide()
		_resume()
	elif paused: _resume()
	elif level == 2: _start_crossing(1)
	else: finished.emit()


func choose(index: int) -> void:
	if crossing_stairs(): return
	if index < 0 or index >= (_choices.size() if paused else 1): return
	var key: String = _choices.values()[index] if paused else nearby
	match key:
		"exit": finished.emit()
		"up","down": _start_crossing(2 if key == "up" else 1)
		"close": _resume()
		"": _page("plan","左上是%s，右上是%s。左下是%s，右下是%s。"%_room.labels,{"继续走":"close"},"idle","plan")
		_: _act(key)


func _page(key: String,line: String,choices := {"继续走":"close"},clip := "idle",art := "",voice: Node2D = null) -> void:
	mode = key
	paused = true
	_time = 0
	_clip = clip
	_choices = choices
	editor.hide()
	_scene.hide()
	_inspect.show()
	_inspect.house = room_id
	_inspect.lit = _room.lit
	_inspect.focus = NAMES.get(nearby,HOUSES[room_id][0])
	_inspect.queue_redraw()
	_piece.key = nearby if art.is_empty() else art
	_piece.modulate = party.modulate.lerp(Color("ffe8c4"),.3) if _room.lit else party.modulate
	_voice = voice
	_resident.position = Vector2(-47,-181)
	match _piece.key:
		"grain": _resident.position = Vector2(-65,-189)
		"taste": _resident.position.y = -207
		"keeper","dinner": _resident.position.y = -186
	_piece.labels = _room.labels
	_piece.position = Vector2(437,345) if key in ["name","team"] else Vector2(640,345)
	_piece.scale = Vector2.ONE * (1.40 if _piece.key in ["soup","taste","grain","guild","wage","keeper","dinner"] else 1.55)
	_piece.time = 0
	_piece.queue_redraw()
	_perform()
	if key in ["name","team"]:
		editor.placeholder_text = "给面包起名" if key == "name" else "小队的名字"
		editor.text = flags.get("bread_name" if key == "name" else "team_name","")
		editor.show()
		editor.grab_focus()
		editor.select_all()
	changed.emit(_inspect.focus,line,choices.keys())


func _shadows() -> void:
	for i in 5:
		var actor := _cast[i]
		var p := actor.position
		if mode == "swing" and i == 4:
			var pivot := _piece.transform*_piece.ring()
			var grip := _contact.to_local(actor.body.get_node("LeftHand").global_position)
			_contact.line(pivot,grip,Paper.DARK,8)
			_contact.line(pivot,grip,Paper.GOLD,4.5)
			for j in 5:
				var loop := pivot.lerp(grip,0.22+j*0.19)
				_contact.oval(loop.x,loop.y,9,10,Color.TRANSPARENT,5,Paper.HONEY)
				_contact.oval(loop.x,loop.y,9,10,Color.TRANSPARENT,2,Paper.SUN)
			p.y = 507
		_contact.halo(p+Vector2(9,6),Vector2(152,33)*actor.scale,Color("271526a6"))
		_contact.halo(p,Vector2(86,10)*actor.scale,Color("301529d1"))


func _perform(delta := 0.0) -> void:
	for i in 5:
		var actor := _cast[i]
		var action := _clip
		var t := _time*0.64 + i*0.086
		var place := Vector2(308+166*i,531+15*sin(PI*i/4))
		var angle := 0.0
		if mode == "swing" and i == 4:
			# 绳端沿圆弧摆动，第一次在窗外稍停，再缓缓荡回。
			angle = 1.33*(smoothstep(0,0.62,_time)-smoothstep(1.10,1.80,_time))
			angle -= 0.42*sin(maxf(0,_time-1.8)*4.1)*exp(-maxf(0,_time-1.8)*1.3)
			action = "cheer"
		elif mode == "swing":
			place = Vector2([207,369,956,1112][i],525)
		elif mode == "taste" and i == 0: action = "wonder"
		elif mode == "sleep" and i == 1: action = "yawn"
		elif mode == "reply_draw" and i == 4: action = "heart"
		elif mode.begins_with("photo"):
			action = ["wave","cheer","heart"][int(flags.get("group_pose",0))]
			if action == "wave" and i != 4: action = "clap"
			t = 0.57
		actor.position = place
		actor.sample(action,fposmod(t,1.0),false,false,false)
		if mode == "swing" and i==4:
			var grip := _inspect.to_local(actor.body.get_node("LeftHand").global_position)
			actor.position += _piece.transform*_piece.ring()+Vector2(0,154).rotated(-angle)-grip
		_cloth[i].visible = flags.get("scarf",false)
		if _cloth[i].visible: _cloth[i].advance(actor,actor.position,delta,_time,true)
	_contact.queue_redraw()


func _act(key: String) -> void:
	match room_id:
		"01": _mill(key)
		"02": _tower(key)
		"03": _guild(key)
		"05": _bakery(key)
		"06": _post(key)
		"07": _supper(key)
		"12": _print_shop(key)
		"17": _office(key)


func _mill(key: String) -> void:
	match key:
		"wheel":
			flags.mill_on = not flags.get("mill_on",false)
			sound.emit("creak")
			_page(key,"水顺着木槽淌下来。看，磨盘也跟着转了！" if flags.mill_on else "水柄抬回去，木轮慢慢停住了。")
		"grain":
			flags.grain = true
			_page(key,"地秤上称过的麦子到了，去开水轮吧。" if flags.get("scale") else "Bobo 接住一袋麦子。左手边的水柄能让轮子转起来。")
		"mill":
			if not flags.get("mill_on"): _page(key,"磨盘停着。先去水轮房扳下进水柄吧。")
			elif not flags.get("grain"): _page(key,"磨盘空着呢。去接粮台取一袋麦子吧。")
			else:
				flags.flour = true
				sound.emit("token")
				_page(key,"面粉从磨盘边上落下来，Bobo 把袋口撑得圆圆的。",{"装好面粉":"sack","再看一会儿":"close"})
		"sack":
			flags.sack = true
			_page(key,"系好袋子，等面包房的车来取。",{"继续走":"close"},"nod","grain")
		"hoist":
			flags.hoisted = true
			sound.emit("creak")
			_page(key,"绳子一点点绕上去，一楼的麦袋升到了吊粮口。")
		"wheat": _page(key,"把新麦子放在旧麦子后头，先用上个月收下的。")
		"repair": _page(key,"齿轮上的红记号转到一起时，楼下的石磨刚好转完一圈。")


func _tower(key: String) -> void:
	match key:
		"rope":
			flags.loops = true
			_page(key,"Bobo 把绳子打成五个小环，最底下那个留给 Yesbi。")
		"score": _page(key,"小钟叫醒土地，大钟叫醒河流。送春人带来的是迎春钟声。")
		"keeper":
			if flags.get("copper") and not flags.get("delivered"):
				_page(key,"面包师一家都好？说好送上山的小铜铃也带来了吧？",{"交给守钟人":"deliver","先收好":"close"})
			else: _page(key,"只拉小钟那一根。大钟呀，得等下游报平安。")
		"deliver":
			flags.delivered = true
			sound.emit("bell0")
			_page(key,"小铜铃挂好了！上楼听听，两声差多远？")
		"spring":
			_page(key,"五个小环，刚好一人抓一个。" if flags.get("loops") else "我把绳子绕成五个小环了。大家一起拉吗？",{"拉响小钟":"swing","先等等":"close"})
		"swing":
			flags.loops = true
			flags.spring_bell = true
			if flags.get("copper"): flags.delivered = true
			sound.emit("bell1")
			_page(key,"钟声飘到山下。Yesbi 荡出去了……等一等，又荡回来了！",{"看看窗灯":"vista","继续走":"close"},"cheer","spring")
		"ice": _page(key,"等冰上的摊子撤完，船都系牢，下游报了平安，守钟人才能敲这口大钟。")
		"vista": _page(key,"一扇，两扇……整条街都开窗啦！" if flags.get("spring_bell") else "从这里能数清面包房门口的台阶。",{"继续走":"close"},"idle","vista")


func _guild(key: String) -> void:
	match key:
		"requests":
			if flags.get("delivered") and flags.get("spring_bell"):
				flags.paid = true
				_page(key,"登记员把报酬放在木牌上。背面的第一行是面包师写的。「回来吃饭」。",{"把木牌收好":"close"},"heart")
			elif flags.get("registered"):
				flags.errand = true
				_page(key,"面包师托你们送一只小铜铃上山。Yesbi，带大家回面包房吧！")
			else: _page(key,"先在柜台登记五个名字，就能一起接活了。")
		"map":
			flags.map_mark = true
			_page(key,"Yesbi 在那块空白上画了一小片叶子。登记员说，下次记得画大些。")
		"guild":
			if flags.get("registered"):
				_page(key,"%s，五位都在！第一份委托挂在左边墙上。"%flags.team_name,{"改队名":"team","继续走":"close"})
			else:
				_page(key,"我在下面！再下面一点！",{"搬凳子":"stool","先逛逛":"close"})
		"stool":
			flags.stool = true
			sound.emit("bell0")
			_page(key,"坐好啦。五位都要登记，名字写得一样大。",{"给小队起名":"team"})
		"team": _page(key,"给登记表写个名字，等会儿再挑一张封面照。",{"写好了":"enrol","稍后再写":"close"})
		"enrol":
			var text := editor.text.strip_edges()
			if text.is_empty(): text = "五小只"
			flags.team_name = text
			flags.stool = true
			_page(key,"「%s」共五位，四位参加战斗。Yesbi，地图给你。去右边拍张合影吧！"%text)
		"photo","photo_next":
			if not flags.has("team_name"):
				_page(key,"登记表上还没有小队的名字。先到左边找登记员。")
				return
			if key == "photo_next": flags.group_pose = (int(flags.get("group_pose",0))+1)%3
			_page(key,"五个都看镜头，Banban 别偷偷做鬼脸！",{"用这张":"photo_done","换个姿势":"photo_next","稍后再拍":"close"})
		"photo_done":
			flags.registered = true
			sound.emit("token")
			_page(key,"合影贴在了「%s」的登记表上。去委托墙看看吧。"%flags.team_name)


func _bakery(key: String) -> void:
	match key:
		"taste":
			if flags.has("apron"): _act("counter")
			else: _page(key,"你们都觉得好吃吗？我……我有点想吐。",{"尝一尝糖霜":"salt","放下勺子":"close"},"eat")
		"salt":
			_page(key,"哎呀，我把昨天磨的盐撒上去了！多亏你肯说实话，今晚的房钱就免啦。",{"明早来试吃":"apron","想睡懒觉":"late"})
		"apron","late":
			flags.apron = key == "apron"
			flags.bread_day = flags.get("day",1)
			_page(key,"小围裙刚好围住半边肚子。明早来给新品起个名字吧。" if flags.apron else "明早请勿叫醒。Bobo 说会把你那份早餐留好。",{"上楼准备休息":"close"},"nod")
		"counter":
			if flags.get("errand") and not flags.get("copper"):
				flags.copper = true
				_page(key,"面包师去给女儿登记名字了。这只小铜铃，能帮忙送到山上的双钟楼吗？",{"继续走":"close"},"idle","taste",_resident)
			elif flags.get("lamp_letter") and not flags.get("jar"):
				flags.jar = true
				_page(key,"蜜饯分完了。瞧，这只空罐子洗得真干净。去旧船试试看吧！",{"收好罐子":"close"},"nod","mix",_cast[2])
			elif flags.get("paid") and not flags.get("home_supper"):
				flags.home_supper = true
				_page(key,"一、二、三、四、五……都回来啦！炉边给你们留了五张春饼，还热乎呢。",{"趁热吃":"close"},"eat","dinner",_resident)
			elif flags.get("bread_name","") != "":
				_page(key,"“来一份%s！”客人照小黑板上的名字点单了。"%flags.bread_name,{"换个名字":"name","继续走":"close"})
			elif not _morning():
				_page(key,"阁楼给你们留了两张床。睡一觉，明天再来吃早餐。",{"继续走":"close"},"idle","taste",_resident)
			elif flags.get("apron"): _act("name")
			else: _act("breakfast")
		"name": _page(key,"把新口味写上小黑板。下一位客人就能照着点单了。",{"写上黑板":"write","稍后再写":"close"})
		"write":
			var text := editor.text.strip_edges()
			if text.is_empty(): text = "五朵云面包"
			flags.bread_name = text
			sound.emit("token")
			_page(key,"“要一份%s，趁热！” Nobi 把围裙又系紧了一点。"%text,{"继续走":"close"},"cheer","taste")
		"oven":
			if flags.has("apron") and not flags.apron and _morning(): _act("breakfast")
			else: _page(key,"炉壁还烫着，刚出炉的面包在架子上慢慢裂开脆皮。")
		"breakfast":
			flags.breakfast = true
			_page(key,"揭开炉边倒扣的小碗，Bobo 给 Nobi 留的那一份还热乎着。",{"继续走":"close"},"eat","oven")
		"mix":
			if flags.get("apron") and _morning(): _act("name")
			else: _page(key,"面粉到了！把糖罐和盐罐分开，明早再来试一口。" if flags.get("sack") else "Bibi 把盐罐挪到最远的架子上，又贴了一张红纸。")
		"bed":
			if not flags.has("apron"): _page(key,"两张窄床推到一起刚好。先下楼尝尝面包，商量今晚的房钱。")
			else: _page(key,"窗下有新晒过的被子。睡醒后再逛镇子吗？",{"睡到明早":"sleep","晚点再睡":"close"})
		"sleep":
			var shift: bool = flags.apron
			set_hour.emit(7 if shift else 10,0)
			flags.rested = true
			_page(key,"早班开始啦！去一楼给新品起名字吧。" if shift else "一觉睡到十点。楼下传来面包香，炉边还扣着一只碗。",{"伸个懒腰":"close"},"nap","bed")
		"basket":
			flags.basket = true
			_page(key,"Yesbi 还是喜欢这个面包篮。Bobo 在里面铺了一层软软的布。",{"继续走":"close"},"heart")
		"book":
			if flags.get("attic_reply") and flags.get("spring_bell"):
				_page(key,"书页上还留着那个小枕头。Bibi 惦记起旧船上摸黑算账的孩子。",{"请教船灯":"lamp","翻到小枕头":"reply_draw","合上书":"close"})
			elif flags.get("attic_reply"): _act("reply_draw")
			else: _page(key,"床头的书自己写出一行字。“请问，找到住处了吗？”",{"写「找到了」":"reply_bed","合上书":"close"})
		"reply_bed": _page(key,"“五个都有地方睡吗？” Nobi 在纸上画了两张床，Yesbi 指了指篮子。",{"把篮子也画上":"reply_draw","先合上书":"close"})
		"reply_draw":
			flags.attic_reply = true
			flags.basket = true
			sound.emit("glass")
			_page(key,"书那头的姐姐在篮子里添了一只小枕头。Yesbi 把那一角压在了脸下面。",{"合上书":"close"},"idle","book")
		"lamp":
			flags.lamp_letter = true
			_page(key,"姐姐问了漏雨的位置和窗框的厚度，画了一只蜜饯罐。“把光关在里面，就不怕水啦。”",{"去找面包师":"close"},"nod","book")


func _morning() -> bool:
	return flags.get("rested",false) or int(flags.get("day",1)) > int(flags.get("bread_day",1))


func _post(key: String) -> void:
	match key:
		"post":
			flags.mailed = true
			_page(key,"邮差在信封上画了一小段路。认得阳台和被子的人，在下一站等着呢。")
		"list","count":
			if key == "count": flags.travelers = mini(12,int(flags.get("travelers",0))+4)
			var count := int(flags.get("travelers",0))
			if count == 12:
				_page(key,"驿站旅客已登船　12 / 12。最后一位的绒球帽有点歪。",{"盖驿站印":"stamp","稍后再来":"close"})
			else: _page(key,"驿站旅客已登船　%d / 12。四个一排，再看下一排。"%count,{"核对下一排":"count","稍后再来":"close"})
		"stamp":
			flags.station_checked = true
			_page(key,"只在驿站这一页落印。出门往东，到院子里的回铃报平安。")
		"bench": _page(key,"车夫给空位留了一只包裹，绳子上系着一张去旧港的车票。")
		"watch": _page(key,"值班簿上记着换班的时刻。下一趟邮车过桥后就到磨坊镇了。")
		"guest": _page(key,"铺好床，窗帘掀起一角，天一亮就能看见上游的邮车。")
		"cases": _page(key,"最后一只皮箱的搭扣上，挂着一团刚织好的毛线球。")


func _supper(key: String) -> void:
	match key:
		"soup": _page(key,"汤都凉啦！妹妹拿锅铲敲了一下桌子，两个人同时给她添了饭。")
		"dinner":
			flags.dinner = true
			_page(key,"船娘和骑士长争起了哪条船先下水。汤喝完了，去看看绳结吧。",{"再添一碗":"dinner","吃好啦":"close"},"eat")
		"seat":
			flags.together = true
			_page(key,"坐在对面，看着是反的呀。大家挤一挤，给骑士长腾个位置！")
		"knot":
			if not flags.get("together"): _page(key,"这张图好像反了。先到右边长凳坐在一起试试。")
			else: _page(key,"骑士长坐到你们这边。看清绳头了吗？",{"绕成环":"loop","松开":"close"})
		"loop": _page(key,"Bobo 按住绳环。Yesbi 展开那张沾了油汤的图。",{"把绳头穿过环":"pull","重来":"knot"})
		"pull":
			flags.knot = true
			_page(key,"最后一扣收好了。Nobi 把画着绳结的纸放回 Yesbi 的背包。",{"继续走":"close"},"nod")


func _print_shop(key: String) -> void:
	var n := ["carve","dye","paper","dry"].find(key)
	if n < 0: return
	var progress := int(flags.get("print_step",0))
	if n > progress:
		_page(key,["先去刻板架选一块木板。","还没上色呢。先把印泥刷匀。","先到拓印桌把芽纹印下来。"][progress])
		return
	flags.print_step = maxi(n+1,progress)
	sound.emit("token")
	_page(key,["挑一块顺着木纹刻好的芽纹板。","刷薄薄一层红印泥，边角也别漏。","纸从一边揭起来，一颗红色的小芽！","夹在晾架上，等晚风把印泥吹干。"][n])


func _office(key: String) -> void:
	match key:
		"receipts":
			flags.bills = true
			_page(key,"收条从早到晚都有。夹子底下还压着最后一笔找零。")
		"wage":
			if flags.get("wages"):
				_page(key,"孩子学着 Nobi 的腔调喊道，“我有一句话想说！”" if flags.spokesperson=="speak" else "孩子踩上昨天那只凳子，背挺得直直的。“今天第一锅栗子快出炉啦！”")
			else: _page(key,"名册写着「试摆」。孩子忙了一整天，怎么没有工钱？",{"Nobi 念收条":"speak","让孩子站上凳子":"stand"})
		"speak","stand":
			flags.spokesperson = key
			_page(key,"我有一句话想说！你们看，试摆后面明明还写着「半日」。" if key == "speak" else "孩子站在凳子上，自己念出今天的账。原来试摆只算半天。",{"补上工钱":"pay"})
		"pay":
			flags.wages = true
			sound.emit("token")
			_page(key,"补齐啦！下次来听孩子怎么招呼客人吧。",{"继续走":"close"},"cheer")
		"market_list":
			flags.market_checked = true
			_page(key,"摊主们都签了名。这是冰市自己的名册，往东的高地路还通着。")
		"reply":
			_page(key,"冰市这边的铃响过了。" if flags.get("Y1") else "出门向西，到河边的铃架核对冰市名册。驿站还有它自己的一声。")
