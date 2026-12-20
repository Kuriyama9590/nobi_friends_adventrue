extends Node3D

const Room = preload("res://christmas/room.gd")
const Cast = preload("res://christmas/cast.gd")
const Memory = preload("res://christmas/memory.gd")
const NAMES = ["Nobi","Bobo","Bibi","Banban","Yesbi"]
const STATIONS = ["沙发","树灯","试穿","点心","合影","出门"]
const SPOTS = [Vector2(1.88,1.95),Vector2(6.30,2.01),Vector2(1.1,4.5),Vector2(6.66,4.45),Vector2(4,3.85),Vector2(4,5.73)]
const BLOCKS = [Rect2(.50,.50,2.80,1.),Rect2(6.10,.32,1.4,1.40),Rect2(0,3.45,.70,1.80),Rect2(7.2,3.1,.8,2.15)]
const SUGGEST = [2,3,1,4,3]
const INVITE = ["这条围巾，够不够裹两只？","这颗星星，分你一角。","把灯关一下。玻璃里还有一棵树！","都往中间挤一挤！","这颗草莓，尖尖给 Bobo。"]
const SHARE = [
	["Bobo 只咬掉一角。Nobi 又往它嘴边送了送。","Nobi 和 Bibi 同时拿出了最大的一颗。"],
	["Bibi 读完这一行，抬头咬下一颗星角。","Banban 按完快门，才探头咬了一口。"],
	["Banban 咬出一个小孔，隔着星星偷看 Bibi。","Yesbi 转了半圈，挑了一颗长得像自己的。"],
	["Yesbi 把碎角拼成了一条彗星尾巴。","Banban 从头上取下草莓，递给笑个不停的 Nobi。"],
	["Yesbi 先尝了一口，才举给身边的 Nobi。","Yesbi 点点头，把更甜的尖尖递给 Bobo。"]]
const SOFA = ["一个靠垫就够了。","Nobi 挪过来了一点。","书给你留一半。","我也能倒着看！","这片亮纸，给你当书签。"]
const WIDE = Vector3(4,.57,2.35)
const TILT = .70
const WIDTH = 10.8
const CLOSE = [Vector3(1.9,.86,1.19),Vector3(6.32,1.13,1.55),Vector3(.97,.7,4.69),Vector3(6.55,.57,4.39),Vector3(4,.55,3.89)]
const ZOOM = [3.08,5.32,3.1,3.24,3.82]
const PITCH = [.30,.34,.31,.30,.245]
const RETURN_TIME = .55

var memory := Memory.new()
const Hearth = preload("res://christmas/hearth.gd")
const Tailor = preload("res://christmas/tailor.gd")
const HOME_POINTS = [Vector2(4,5.5),Vector2(2.24,2.18),Vector2(5.88,2.14),Vector2(2.28,4.32),Vector2(6.34,4.13)]
var house := memory.home
var audio := preload("res://christmas/chimes.gd").new()
var postcard := preload("res://christmas/postcard.gd").new()
var hunt := preload("res://christmas/star_hunt.gd").new()
var cards := preload("res://christmas/pairs.gd").new()
var editor := preload("res://christmas/atelier.gd").new()
var fun := preload("res://christmas/festivities.gd").new()
var blocks := []
var span := Vector2(8,6)
var trail := PackedVector2Array()
var destination := -1
var strip := HBoxContainer.new()
var rail := VBoxContainer.new()
var slot := 0
var dye := 0
var accents := Hearth.SAME.duplicate()
var closet := false
var trial := [0,0,0,0]
var set_id := 0
var page := 0
var previous_room := 0
var postcard_pose := 0
var following := false
var follow_blend := 0.
var follow_center := Vector3.ZERO
var focus_at := Vector3.ZERO
var center_piece := Vector3.ZERO
var walk_ring := Label.new()
var journal := Label.new()
var access := preload("res://christmas/access.gd").new()
var clearance := preload("res://christmas/clearance.gd").new()
var nav := preload("res://christmas/floor_walk.gd").new()
var room := Room.new()
var cast := Cast.new()
var camera := Camera3D.new()
var backdrop := preload("res://christmas/snowfall.gd").new()
var badges := preload("res://christmas/badges.gd").new()
var save_path := "user://christmas-eve.cfg"
var photo_path := "user://christmas-eve.png"
var hud := CanvasLayer.new()
var camera_overlay := CanvasLayer.new()
var keepsake := preload("res://christmas/keepsake.gd").new()
var row := HBoxContainer.new()
var tabs := HBoxContainer.new()
var caption := Label.new()
var bubble := Label.new()
var marker := Label.new()
var title := Label.new()
var welcome := Label.new()
var matting := Panel.new()
var album := TextureRect.new()
var selected := 0
var station := -1
var mode := "free"
var timer := 0.
var clock := 0.
var elapsed := 0.
var preview := 0
var partner := -1
var light := true
var points := [Vector2(4,5.5),Vector2(2.24,2.18),Vector2(5.88,2.14),Vector2(2.28,4.32),Vector2(6.34,4.13)]
var looks := [Vector2.UP,Vector2.DOWN,Vector2.DOWN,Vector2.DOWN,Vector2.DOWN]
var walking := [false,false,false,false,false]
var poses := []
var note := ""
var note_left := 0.
var near := -1
var picture: ImageTexture
var progress := 0.
var origin := []
var arrival := []
var is_saving := false

func _ready() -> void:
	memory.load_from(save_path)
	room.house = memory.home
	room.data = memory.home.area()
	add_child(room)
	add_child(audio)
	audio.sound_enabled(house.sound)
	audio.music_enabled(house.music)
	add_child(cast)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(camera)
	camera.make_current()
	camera.add_child(backdrop)
	light = memory.lit
	add_child(camera_overlay)
	camera_overlay.add_child(keepsake)
	keepsake.path = photo_path
	picture = keepsake.read_photo(photo_path)
	if picture: room.set_photo(picture)
	_build_ui()
	for i in 5:
		poses.append(Vector3(points[i].x,.022,points[i].y))
	editor.game = self
	hud.add_child(editor)
	get_viewport().size_changed.connect(_fit_screen)
	_fit_screen()
	fun.game = self
	reset_points()
	select_friend(0)
	if save_path=="user://christmas-eve.cfg" and not FileAccess.file_exists(save_path):
		first_evening()
	_process(0.)

func _fit_screen() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	hud.offset = (viewport_size-Vector2(1280,800))*.5
	camera_overlay.offset = hud.offset
	if mode=="decorate": editor.display()

func width_ratio() -> float:
	return get_viewport().get_visible_rect().size.x/1280.

func _panel(fill: String, r: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(fill)
	s.set_corner_radius_all(r)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.border_color = Color("fbdc9885")
	s.set_border_width_all(1)
	s.shadow_color = Color("0c182759")
	s.shadow_size = 4
	s.shadow_offset = Vector2(0,3)
	return s

func _label(l: Label, size: int, ink: String, fill := "") -> void:
	hud.add_child(l)
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",Color(ink))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if fill: l.add_theme_stylebox_override("normal",_panel(fill,17,16))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _build_ui() -> void:
	add_child(hud)
	hud.add_child(matting)
	matting.add_theme_stylebox_override("panel",_panel("15343af5",0,0))
	matting.position = Vector2(-4096,-4096)
	matting.size = Vector2(10240,10240)
	matting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := Panel.new()
	matting.add_child(border)
	border.add_theme_stylebox_override("panel",_panel("fff4d7",8,0))
	border.position = Vector2(146,28)-matting.position
	border.size = Vector2(988,628)
	hud.add_child(album)
	album.position = Vector2(160,42)
	album.size = Vector2(960,600)
	album.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	album.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	album.hide()
	_label(welcome,35,"fff1c9","153944f4")
	welcome.text = "  ✦   今晚，挤一挤   ✦  "
	welcome.reset_size()
	welcome.position = Vector2(640.-welcome.size.x/2.,18.)
	_label(title,24,"ffedbe","193c3dec")
	title.text = "  今晚，挤一挤  "
	title.position = Vector2(22,18)
	_label(marker,20,"fff7bd")
	marker.add_theme_constant_override("outline_size",5)
	marker.add_theme_color_override("font_outline_color",Color("70442a"))
	marker.text = "▼"
	_label(bubble,18,"473635","fff3dff5")
	_label(caption,19,"fff4d4","183333ed")
	_label(walk_ring,25,"ffed96")
	walk_ring.text = "◎"
	_label(journal,24,"fff1cf","163739fa")
	journal.add_theme_constant_override("line_spacing",12)
	journal.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	journal.hide()
	hunt.game = self
	hud.add_child(hunt)
	cards.game = self
	hud.add_child(cards)
	hud.move_child(caption,-1)
	for bar in [tabs,row,rail,strip]:
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(bar)
		bar.add_theme_constant_override("separation",9)
		bar.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.position = Vector2(617,18)
	tabs.size = Vector2(646,48)
	row.position = Vector2(0,724)
	row.size = Vector2(1280,56)
	strip.size = Vector2(1280,55)
	rail.position = Vector2(1147,145)
	rail.size = Vector2(116,450)

func _button(bar: Container, words: String, action: Callable, chosen := false) -> Button:
	var b := Button.new()
	b.text = words
	var icon := badges.get_icon(words)
	if bar==tabs:
		var portrait := AtlasTexture.new()
		portrait.atlas = cast.sprites[bar.get_child_count()].texture
		portrait.region = Rect2(86,106,220,231)
		icon = portrait
	if icon:
		b.icon = icon
		b.add_theme_constant_override("icon_max_width",37 if bar==tabs else 28)
		b.add_theme_constant_override("h_separation",6)
	b.custom_minimum_size = Vector2(112 if bar==tabs else 0,59 if bar==rail else 53)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",18 if bar==tabs else 20)
	var ink := Color("fff8df") if chosen else Color("343539")
	b.add_theme_color_override("font_color",ink)
	b.add_theme_color_override("font_hover_color",Color("4e291f"))
	b.add_theme_color_override("font_pressed_color",Color("fff8df"))
	var margin := 10 if bar==tabs else 17
	b.add_theme_stylebox_override("normal",_panel("b33845" if chosen else "fff1d8fc",18,margin))
	b.add_theme_stylebox_override("hover",_panel("ffd189",18,margin))
	b.add_theme_stylebox_override("pressed",_panel("28605b",18,margin))
	b.pressed.connect(action)
	bar.add_child(b)
	return b

func _refresh() -> void:
	for bar in [tabs,row,strip,rail]:
		for c in bar.get_children():
			bar.remove_child(c)
			c.queue_free()
	welcome.visible = mode=="welcome"
	tabs.visible = mode=="free"
	title.visible = mode in ["free","title","rooms","journal","settings","help"]
	album.visible = mode=="album"
	matting.visible = album.visible
	keepsake.visible = mode in ["portrait","shoot"] or (station==4 and mode=="choose")
	rail.visible = mode=="free" or (mode=="choose" and station==2)
	title.text = "  "+Hearth.NAMES[house.current]+"   ·   今晚，挤一挤  "
	strip.position = Vector2(0,18)
	match mode:
		"welcome":
			_button(row,"宽敞客厅  ·  12 × 9 米",move_in.bind(2),true)
			_button(row,"小客厅  ·  8 × 6 米",move_in.bind(0))
			_button(row,"自己布置",move_in.bind(-1))
		"free":
			for i in 5: _button(tabs,NAMES[i],select_friend.bind(i),i==selected)
			_button(rail,"房间",panel.bind("rooms"))
			_button(rail,"布置",decorate,true)
			_button(rail,"扩建",expand_room)
			_button(rail,"手帐",panel.bind("journal"))
			_button(rail,"全景" if following else "跟随",toggle_follow,following)
			_button(rail,"拍小屋",room_photo)
			_button(rail,"设置",panel.bind("settings"))
			_button(row,"赴约",invite,true)
			_button(row,"找伙伴",social)
			_button(row,"翻礼物",play_cards)
			_button(row,"寻星",hunt.begin)
			_button(row,"换装",start.bind(2))
			_button(row,"点心",start.bind(3))
			_button(row,"合影",start.bind(4))
			if picture: _button(row,"相册",show_album)
		"portrait":
			photo_filters()
			for k in 4: _button(row,["自然","挥手","比心","只拍房间"][k],room_pose.bind(k),postcard_pose==k)
			if postcard_pose!=3: _button(row,"拍全景" if following else "拍近景",toggle_follow)
			_button(row,"拍照并保存",snap_room,true)
			_button(row,"取消",leave)
		"hunt": hunt.menu()
		"cards":
			_button(row,"再来一局" if cards.found.size()==12 else "洗牌",cards.begin,cards.found.size()==12)
			_button(row,"返回",leave)
		"settings":
			_button(row,"音乐 "+("开" if house.music else "关"),audio_option.bind(true))
			_button(row,"总声音 "+("开" if house.sound else "关"),audio_option.bind(false))
			_button(row,"怎么玩",instructions.bind(true))
			_button(row,"门外",start_exit)
			_button(row,"返回",leave,true)
		"help":
			_button(row,"回到设置",instructions.bind(false))
			_button(row,"继续玩",leave,true)
		"rooms":
			for i in Hearth.NAMES.size():
				_button(row,("" if house.rooms.has(i) else "＋ ")+Hearth.NAMES[i],change_room.bind(i),i==house.current)
			_button(row,"返回",leave)
		"journal":
			for i in 5: _button(row,NAMES[i],read_page.bind(i),page==i)
			_button(row,"全屋记录",read_page.bind(5),page==5)
			if page<5 and house.stars(page)<4: _button(row,"去完成",wish,true)
			_button(row,"返回",leave)
		"choose":
			match station:
				0:
					_button(row,"换个伙伴",next_partner)
					_button(row,"靠在一起",confirm,true)
				1: _button(row,"熄灯" if light else "亮灯",toggle.bind(0))
				2:
					for k in 4: _button(strip,Tailor.LABELS[k],select_slot.bind(k),slot==k)
					_button(strip,"配色 · "+Tailor.COLORS[dye],change_tint)
					_button(strip,"搭一套",outfit_set)
					_button(strip,"全脱下",undress)
					_button(strip,"收起衣橱" if closet else "我的衣橱",show_closet,closet)
					if closet:
						for j in house.favorites.size():
							_button(rail,"搭配 %d" % (j+1),recall.bind(j),favorite_index()==j)
					else:
						_button(rail,Tailor.LABELS[slot]+"换色",tint_part)
						_button(rail,"统一配色",unify_parts)
						_button(rail,"取消收藏" if favorite_index()>=0 else "收藏这套",favorite,favorite_index()>=0)
					for k in Tailor.STYLES[slot].size():
						_button(row,Tailor.STYLES[slot][k],try_style.bind(k),trial[slot]==k)
				3:
					_button(row,"星星饼干",toggle.bind(0),preview==0)
					_button(row,"草莓",toggle.bind(1),preview==1)
				4:
					photo_filters()
					for k in 4: _button(row,["挤一挤","各摆各的","比心","一起欢呼"][k],toggle.bind(k),preview==k)
				5: _button(row,"回到门外",confirm,true)
			if station in [1,2,3,4]:
				_button(row,["","就这样","穿好了","分一口","拍照并保存"][station],confirm,true)
			_button(row,"取消",leave)
		"play":
			if station==2: _button(row,"下一位",next_model)
			_button(row,"回房间",leave)
		"album":
			album.texture = keepsake.viewed
			if keepsake.pages.size()>1:
				_button(row,"上一张",flip_photo.bind(-1))
				_button(row,"下一张",flip_photo.bind(1))
			_button(row,"导出照片",export_photo,true)
			_button(row,"返回",leave)
		"title": _button(row,"再回家",come_home,true)
		"visit","social":
			fun.menu()
			_button(row,"返回",leave)

func first_evening() -> void:
	mode = "welcome"
	_refresh()

func move_in(which: int) -> void:
	if mode!="welcome": return
	mode = "free"
	if which==0:
		_refresh()
		persist()
		cue("door")
		return
	decorate()
	if which<0:
		editor.toggle_sizes()
	else:
		editor.resize_to(which)
		editor.bundle()
		editor.hint = "可自由挪动  ·  喜欢就点「住进来」"
		editor.update_ui()

func photo_filters() -> void:
	for k in 4+int(house.stamps.has("hunt")): _button(strip,keepsake.STYLES[k],frame_style.bind(k),keepsake.kind==k)

func room_photo() -> void:
	if mode!="free": return
	postcard_pose = 0
	panel("portrait")

func room_pose(which: int) -> void:
	postcard_pose = which
	_refresh()

func snap_room() -> void:
	if mode!="portrait": return
	mode = "shoot"
	timer = 0.
	_refresh()

func toggle_follow() -> void:
	if mode not in ["free","portrait"]: return
	following = not following
	cue("select")
	_refresh()

func play_cards() -> void:
	stop_walk()
	cards.begin()

func wish() -> void:
	var id := page
	leave()
	select_friend(id)
	for key in house.wishes(id):
		if house.stamps.has(key): continue
		if key.begins_with("wear"):
			start(2)
			outfit_set()
		elif key.begins_with("share"):
			start(3)
			toggle(1 if key.ends_with("1") else 0)
		else: social()
		return

func read_page(value: int) -> void:
	page = value
	_refresh()

func panel(which: String) -> void:
	if mode!="free": return
	stop_walk()
	mode = which
	note_left = 0
	page = selected
	_refresh()

func instructions(show_help: bool) -> void:
	mode = "help" if show_help else "settings"
	_refresh()

func tips() -> String:
	return "\n   今晚先玩什么？\n\n   ①  打开手帐，挑一位伙伴的愿望，点「去完成」。   \n   ②  点「房间」添厨房，用「添一套」摆好烤箱。\n   ③  看点单簿，搭配面团和配料，指针到绿色就出炉。\n   ④  点「寻星」猜家具，找齐一轮可拿星河相框。\n   ⑤  给五位伙伴搭衣服，换色后收藏，去地毯合影。\n\n   布置好也能点「拍小屋」，把房间留在相册里。   \n"

func start_exit() -> void:
	leave()
	start(5)

func select_slot(which: int) -> void:
	slot = which
	_refresh()

func sync_trial() -> void:
	preview = int(trial[0]!=0)+2*int(trial[1]!=0)
	_refresh()

func show_closet() -> void:
	closet = not closet
	if closet and house.favorites.is_empty():
		closet = false
		_notify("试穿后点「收藏这套」，五位伙伴都能穿。")
	_refresh()

func tint_part() -> void:
	if trial[slot]==0:
		_notify("先挑一件"+Tailor.LABELS[slot]+"吧。")
		return
	var c: int = dye if accents[slot]<0 else accents[slot]
	accents[slot] = (c+1)%4
	if accents[slot]==dye: accents[slot] = -1
	_notify(Tailor.LABELS[slot]+"  ·  "+Tailor.COLORS[(c+1)%4])
	cue("coat")
	_refresh()

func unify_parts() -> void:
	accents = Hearth.SAME.duplicate()
	cue("coat")
	_refresh()

func favorite_index() -> int:
	return house.favorites.find([trial,dye,accents])

func favorite() -> void:
	var index := favorite_index()
	if index>=0:
		house.favorites.remove_at(index)
		_notify("已从衣橱移除，身上的衣服会保留。")
	elif trial==Hearth.EMPTY:
		_notify("先挑一件喜欢的衣服吧。")
		return
	elif house.favorites.size()>=6:
		_notify("衣橱已满，点一套旧搭配后取消收藏，就能腾出空位。")
		return
	else:
		house.favorites.append([trial.duplicate(),dye,accents.duplicate()])
		_notify("已存进我的衣橱，换个伙伴也能试穿。")
	persist()
	cue("coat")
	_refresh()

func recall(index: int) -> void:
	var look: Array = house.favorites[index]
	trial = look[0].duplicate()
	dye = look[1]
	accents = look[2].duplicate()
	closet = false
	note_left = 0.
	cue("coat")
	sync_trial()

func change_tint() -> void:
	dye = (dye+1)%4
	cue("coat")
	_refresh()

func try_style(which: int) -> void:
	trial[slot] = which
	cue("coat")
	sync_trial()

func undress() -> void:
	accents = Hearth.SAME.duplicate()
	trial = Hearth.EMPTY.duplicate()
	sync_trial()

func outfit_set() -> void:
	var presets := [[1,1,1,0],[2,4,2,0],[5,5,3,3],[3,3,4,0],[4,0,2,1],[6,2,1,0],[7,0,5,3],[0,2,4,2]]
	trial = presets[set_id%presets.size()].duplicate()
	set_id += 1
	cue("coat")
	sync_trial()

func next_model() -> void:
	selected = (selected+1)%5
	mode = "choose"
	trial = house.wear[selected].duplicate()
	dye = house.dyes[selected]
	accents = house.accents[selected].duplicate()
	closet = false
	sync_trial()
	_stage()

func next_partner() -> void:
	partner = (partner+1)%5
	if partner==selected: partner = (partner+1)%5
	_stage()

func change_room(id: int) -> void:
	if mode!="rooms": return
	previous_room = house.current
	var fresh := not house.rooms.has(id)
	if fresh: house.rooms[id] = house.create(id)
	house.current = id
	if fresh:
		editor.begin(true)
	else:
		_enter_room()
		persist()

func expand_room() -> void:
	decorate()
	editor.toggle_sizes()

func decorate() -> void:
	if mode!="free": return
	stop_walk()
	editor.begin(false)

func _rebuild(data: Dictionary) -> void:
	remove_child(room)
	room.queue_free()
	room = Room.new()
	room.house = house
	room.data = data
	add_child(room)
	if picture: room.set_photo(picture)

func _enter_room() -> void:
	follow_blend = 0.
	stop_walk()
	_rebuild(house.area())
	mode = "free"
	station = -1
	progress = 0.
	note_left = 0.
	near = -1
	reset_points()
	select_friend(selected)
	cue("door")

func reset_points() -> void:
	blocks = house.blocks(house.area())
	span = house.bounds(house.area())
	clearance.prepare(blocks,span)
	points[selected] = house.entry(house.area())
	var taken := [points[selected]]
	for i in 5:
		if i!=selected:
			var pos := safe_spot(HOME_POINTS[(i-selected+5)%5]*span/Vector2(8,6),taken)
			points[i] = pos
			taken.append(pos)
		poses[i] = vec(points[i])
		looks[i] = Vector2.DOWN
		walking[i] = false

func vec(p: Vector2) -> Vector3:
	return Vector3(p.x,.025,p.y)

func safe_spot(p: Vector2, taken:=[]) -> Vector2:
	for ring in 35:
		for j in maxi(1,ring*6):
			var goal := p+.29*ring*Vector2.RIGHT.rotated(TAU*j/maxi(1,ring*6))
			if not _clear(goal): continue
			var ok := true
			for other in taken:
				if goal.distance_to(other)<.67: ok = false
			if ok: return goal
	return house.entry(house.area())

func layout_problem(data: Dictionary) -> String:
	if not house.valid(data,house.current): return "还有家具叠在一起或伸出了房间"
	var goals := []
	if house.current==0: goals.append(data.items[4].at)
	return access.validate(house.bounds(data),house.blocks(data),goals,house.entry(data))

func mark(key: String) -> void:
	var before := house.complete_count()
	house.stamps[key] = house.stamps.get(key,0)+1
	if house.complete_count()>before:
		room.hang_charms()
		_notify(NAMES[selected]+" 的愿望都实现啦，窗边多了一颗星！")
		cue("invite")

func persist() -> void:
	if not memory.save_to(save_path): _notify("没能保存，请检查可用空间。")

func social(who: int=-1) -> void:
	if mode!="free": return
	stop_walk()
	origin = poses.duplicate()
	partner = who if who>=0 and who!=selected else (selected+1)%5
	mode = "social"
	station = -1
	fun.start(-1)
	_refresh()

func visit(index: int) -> void:
	if mode!="free": return
	var o: Dictionary = house.area().items[index]
	if o.kind<5:
		start(o.kind)
		return
	stop_walk()
	mode = "visit"
	origin = poses.duplicate()
	station = -1
	partner = (selected+1)%5
	fun.start(index)
	_refresh()

func flip_photo(direction: int) -> void:
	if not keepsake.flip(direction):
		_notify("这张照片读不出来了。")
	else:
		note_left = 0.
		_refresh()

func frame_style(value: int) -> void:
	keepsake.choose(value)
	_refresh()

func export_photo() -> void:
	if mode=="album" and picture:
		_notify(postcard.export_picture(keepsake.viewed.get_image()))

func cue(key: String) -> void:
	audio.cue(key)

func audio_option(music: bool, value: Variant=null) -> void:
	if music:
		house.music = not house.music if value==null else value
		audio.music_enabled(house.music)
	else:
		house.sound = not house.sound
		audio.sound_enabled(house.sound)
		cue("select")
	if value==null:
		persist()
		_refresh()

func select_friend(i: int) -> void:
	if mode!="free": return
	stop_walk()
	selected = i
	elapsed = 0.
	note_left = 0.
	_refresh()

func show_album() -> void:
	if mode!="free" or picture==null: return
	stop_walk()
	mode = "album"
	keepsake.browse(picture)
	note_left = 0.
	_refresh()

func invite() -> void:
	start(SUGGEST[selected])
	if selected==0 and not (preview&2): toggle(2)
	if selected==4: toggle(1)
	if selected==2 and light: toggle(0)

func start(place: int) -> void:
	if mode!="free": return
	stop_walk()
	if place<5 and house.current!=0:
		house.current = 0
		_enter_room()
		persist()
	mode = "choose"
	station = place
	if station<5:
		var anchor: Vector2 = house.area().items[station].at
		var edge: Vector2 = [Vector2(1.65,.72),Vector2(1.44,.84),Vector2(.43,1.28),Vector2(2.68,1.31),Vector2(2.03,1.32)][station]
		var right: Vector2 = [Vector2(1.65,1.55),Vector2(2.,2.2),Vector2(2.32,1.31),Vector2(.45,1.34),Vector2(2.03,1.32)][station]
		var next := anchor.clamp(edge,span-right)
		center_piece = Vector3(next.x,0,next.y)
		var offset: Vector2 = next-Hearth.BASE[station]
		focus_at = Vector3(offset.x,0,offset.y)
	if station==2:
		slot = 0
		trial = house.wear[selected].duplicate()
		dye = house.dyes[selected]
		accents = house.accents[selected].duplicate()
		closet = false
	partner = [1,0,3,2,2][selected] if station==0 else -1
	origin = poses.duplicate()
	arrival = origin.duplicate()
	preview = memory.outfit(selected) if station==2 else 0
	light = memory.lit
	timer = 0.
	note_left = 0.
	_stage()
	_refresh()

func _stage() -> void:
	arrival = origin.duplicate()
	if station==3: partner = Memory.PAIRS[selected][preview]
	for i in 5:
		match station:
			0:
				if i in [selected,partner]:
					arrival[i] = Vector3(1.9+(-1 if i==selected else 1)*(.245 if mode=="play" else .344),.508,1.29)
			1:
				if i==selected: arrival[i] = Vector3(6.28,.022,2.05)
			2:
				if i==selected: arrival[i] = Vector3(1.32,.022,4.54)
			3:
				if i in [selected,partner]:
					arrival[i] = Vector3(6.41+(-.355 if i==selected else .355),.022,4.46)
			4:
				var gap := .786 if preview else .623
				if i<3: arrival[i] = Vector3(4+(i-1)*gap,.022,3.48)
				else: arrival[i] = Vector3(4+(i-3.5)*gap,.022,4.37)
		if station<5 and (station==4 or i in [selected,partner]):
			arrival[i] += focus_at

func toggle(value: int) -> void:
	if mode!="choose": return
	if station==1: light = not light
	elif station==2:
		var k := 0 if value==1 else 1
		trial[k] = 1 if trial[k]==0 else 0
		sync_trial()
	else: preview = value
	_stage()
	_refresh()

func confirm() -> void:
	if mode!="choose": return
	if station==5:
		mode = "title"
		station = -1
		_refresh()
		return
	mode = "shoot" if station==4 else "play"
	timer = 0.
	if station==0: mark("sofa")
	if station==1:
		memory.lit = light
		mark("lights")
		cue("light_on" if light else "light_off")
	if station==2:
		memory.wear(selected,bool(preview&1),bool(preview&2))
		house.wear[selected] = trial.duplicate()
		house.dyes[selected] = dye
		house.accents[selected] = accents.duplicate()
		if trial!=Hearth.EMPTY: mark("wear"+str(selected))
		cue("coat")
	if station==3:
		partner = memory.share(selected,preview)
		mark("share%d%d" % [selected,preview])
		cue("bite")
	if station<4: persist()
	_stage()
	_refresh()

func come_home() -> void:
	mode = "free"
	points[selected] = house.entry(house.area())
	select_friend(selected)

func leave() -> void:
	if mode=="hunt":
		hunt.hide()
		mode = "free"
		note_left = 0.
		_refresh()
		return
	if mode=="cards":
		cards.back()
		return
	if mode=="decorate":
		editor.cancel()
		return
	if mode in ["album","settings","rooms","journal","portrait","help"]:
		mode = "free"
	elif mode in ["social","visit"]:
		fun.end()
		room.spotlight(-1)
		poses = origin.duplicate()
		progress = 0.
		mode = "free"
	elif mode in ["play","choose"]:
		mode = "return"
		light = memory.lit
		timer = 0.
		arrival = poses.duplicate()
	else:
		return
	_refresh()

func _notify(words: String) -> void:
	note = words
	note_left = 4.

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	var key: int = event.keycode
	if mode=="welcome":
		if key in [KEY_E,KEY_ENTER,KEY_SPACE]: move_in(2)
		elif key==KEY_ESCAPE: move_in(0)
		return
	if mode=="decorate":
		editor.keyboard(key)
		return
	if mode=="free":
		if key==KEY_C: toggle_follow()
		if key==KEY_B: decorate()
		if key==KEY_M: panel("rooms")
		if key>= KEY_1 and key<=KEY_5: select_friend(key-KEY_1)
		if key==KEY_TAB: select_friend((selected+1)%5)
		if key==KEY_E:
			if near==-2: start(5)
			elif near>=0: visit(near)
			else: invite()
		if key==KEY_P: start(4)
		if key==KEY_ESCAPE: start(5)
	elif key==KEY_ESCAPE:
		leave()
	elif key in [KEY_E,KEY_ENTER,KEY_SPACE]:
		if mode=="title": come_home()
		elif mode=="choose": confirm()
		else: leave()
	elif mode=="choose" and key in [KEY_LEFT,KEY_RIGHT]:
		if station==2: toggle(1 if key==KEY_LEFT else 2)
		elif station in [1,3,4]: toggle(0 if key==KEY_LEFT else 1)

func stop_walk() -> void:
	trail.clear()
	destination = -1
	walking[selected] = false

func ground(screen: Vector2) -> Vector2:
	return nav.ground(camera,screen)

func pick(screen: Vector2, only_kind := -1) -> int:
	# 以朝向镜头的包围盒选取，前排优先，地毯放在家具后面。
	var best := -INF
	var index := -1
	var p := ground(screen)
	for i in room.data.items.size():
		var o: Dictionary = room.data.items[i]
		if only_kind>=0 and o.kind!=only_kind: continue
		var box := house.footprint(o)
		var height: float = Hearth.CATALOG[o.kind][3]
		var depth := box.end.y
		if o.kind in Hearth.SOFT: depth -= 20.
		box.position.y -= height/tan(-camera.rotation.x)
		box.size.y += height/tan(-camera.rotation.x)
		if box.has_point(p) and depth>best:
			index = i
			best = depth
	return index

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		if mode=="free": start(5)
		elif mode=="decorate": editor.cancel()
		elif mode in ["title","welcome"]: get_tree().quit()
		else: leave()

func _unhandled_input(event: InputEvent) -> void:
	if mode=="hunt":
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			hunt.find(event.position)
		return
	if mode=="decorate":
		editor.pointer(event)
		return
	if mode!="free" or not event is InputEventMouseButton or not event.pressed: return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if following!=(event.button_index==MOUSE_BUTTON_WHEEL_UP): toggle_follow()
		return
	if event.button_index!=MOUSE_BUTTON_LEFT: return
	var screen: Vector2 = event.position
	for i in 5:
		var scale_m: float = 1280.*width_ratio()/camera.size*Cast.RATIO[i]
		var spot := camera.unproject_position(poses[i])-Vector2(0,.386*scale_m)
		if screen.distance_to(spot)<maxf(29.,scale_m*.374):
			if i!=selected: social(i)
			else: invite()
			return
	var idx := pick(screen)
	if idx>=0 and room.data.items[idx].kind!=4:
		walk_to_item(idx)
		return
	var p := ground(screen)
	if idx==4 and house.current==0 and p.distance_to(room.data.items[4].at)<.48:
		start(4)
		return
	if Rect2(Vector2.ZERO,span).has_point(p):
		stop_walk()
		elapsed = 9.
		trail = route_to(safe_spot(p))
		if trail.is_empty(): _notify("这里走不到，换个落脚点吧。")

func route_to(goal: Vector2) -> PackedVector2Array:
	var start: Vector2 = points[selected]
	if not _clear(goal): return PackedVector2Array()
	return nav.route_exact(start,goal,blocks,span)

func walk_to_item(idx: int) -> void:
	stop_walk()
	elapsed = 9.
	var rect := house.footprint(room.data.items[idx])
	var mid := rect.get_center()
	var candidates := []
	for side in [Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
		var q: Vector2 = mid+side*(rect.size*.5+Vector2(.39,.39))
		for d in [0.,-.33,.33]: candidates.append(q+side.orthogonal()*d)
	for p in candidates:
		if not _clear(p): continue
		if points[selected].distance_to(p)<.16:
			visit(idx)
			return
		trail = route_to(p)
		if trail.size()>0:
			destination = idx
			return
	# 狭小空隙有可能容不下中心落脚点，仍允许从菜单近看。
	visit(idx)

func _clear(p: Vector2) -> bool:
	if not Rect2(Vector2(.2399,.2399),span-Vector2(.4798,.4798)).has_point(p): return false
	for block in blocks:
		if block.grow(.24).has_point(p): return false
	return true

func move_friend(i: int, motion: Vector2) -> void:
	var old: Vector2 = points[i]
	var p := old
	var direct := old+motion
	if motion!=Vector2.ZERO and _clear(direct) and clearance.clear_segment(old,direct):
		p = direct
	elif motion!=Vector2.ZERO:
		for axis in 2:
			var next := p
			next[axis] += motion[axis]
			next = next.clamp(Vector2(.24,.24),span-Vector2(.24,.24))
			if _clear(next): p = next
	points[i] = p
	walking[i] = not old.is_equal_approx(p)
	if walking[i]:
		looks[i] = (p-old).normalized().snapped(Vector2(.75,.75)).sign()
	poses[i] = Vector3(p.x,.022,p.y)

func _walk(delta: float) -> void:
	var input := Vector2(Input.get_axis("ui_left","ui_right"),Input.get_axis("ui_up","ui_down"))
	input += Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	if input.length()>0.:
		stop_walk()
		elapsed = 8.
	if not trail.is_empty():
		var distance: Vector2 = trail[0]-points[selected]
		if distance.length()<.025:
			if clearance.clear_segment(points[selected],trail[0]): points[selected] = trail[0]
			trail.remove_at(0)
			if trail.is_empty() and destination>=0:
				visit(destination)
				return
		else:
			input = distance/maxf(.001,minf(.12,delta*2.32))
	for i in 5:
		if i==selected:
			move_friend(i,input.limit_length()*minf(.12,delta*2.32))
			if not walking[i] and not trail.is_empty() and input and delta>0.: stop_walk()
		else:
			var time := fmod(clock+i*2.31,12.)
			var dir := Vector2.ZERO
			if time<1.25 or (time>=6. and time<7.25):
				dir = Vector2(.52 if time<6. else -.52,0)
			for j in 5:
				if i==j: continue
				var gap: Vector2 = points[i]-points[j]
				if gap.length()<.62:
					dir += (gap.normalized() if gap.length()>.001 else Vector2.RIGHT)*(.62-gap.length())*5.
			move_friend(i,dir.limit_length()*minf(.12,delta))
			if not walking[i]: looks[i] = Vector2.DOWN
	near = -1
	var dist := .79
	var here: Vector2 = points[selected]
	for i in room.data.items.size():
		var box := house.footprint(room.data.items[i])
		var closest := here.clamp(box.position,box.end)
		var d := here.distance_to(box.get_center() if room.data.items[i].kind in Hearth.SOFT else closest)
		if d<dist:
			near = i
			dist = d
	if near<0 and here.distance_to(house.entry(house.area()))<.41: near = -2

func _process(delta: float) -> void:
	clock += delta
	timer += delta
	note_left -= delta
	if mode=="hunt": hunt.tick(delta)
	if mode=="decorate":
		backdrop.update_size()
		room.tick(clock,delta,light)
		_hints()
		return
	if mode in ["social","visit"]:
		progress = minf(1.,progress+delta/.45)
		fun.tick(delta)
	if mode=="free":
		elapsed += delta
		_walk(delta)
	elif mode=="return":
		progress = maxf(0.,progress-delta/RETURN_TIME)
		for i in 5: poses[i] = arrival[i].lerp(origin[i],smoothstep(0.,RETURN_TIME,timer))
		if timer>=RETURN_TIME:
			room.spotlight(-1)
			station = -1
			mode = "free"
			elapsed = 0.
			_refresh()
	elif station in [0,1,2,3,4]:
		progress = minf(1.,progress+delta/.72)
		for i in 5:
			poses[i] = poses[i].lerp(arrival[i],1.-exp(-delta*9.))
	var zoom := smoothstep(0.,1.,progress)
	var tilt := TILT
	var center := Vector3(span.x*.5,.57,span.y*.5-.51)
	camera.size = maxf(span.x*1.35,(span.y*sin(TILT)+2.1)*2.04)
	if mode=="welcome": camera.size *= 1.095
	# 从房间全景平滑推近，不随家具碰撞改变俯角。互动时锁在原跟随点，返回后再跟人。
	if mode in ["free","portrait"] or (mode=="shoot" and station<0):
		var target: Vector2 = points[selected].clamp(Vector2(2.5,1.17),span-Vector2(2.5,1.69))
		var goal := Vector3(target.x,.47,target.y)
		follow_center = goal if follow_blend<=0. else follow_center.lerp(goal,1.-exp(-delta*7.))
		follow_blend = move_toward(follow_blend,float(following and (mode=="free" or postcard_pose!=3)),delta*2.)
	if follow_blend>0. and mode not in ["welcome","title"]:
		var weight := smoothstep(0.,1.,follow_blend)
		center = center.lerp(follow_center,weight)
		camera.size = lerpf(camera.size,6.85,weight)
		tilt = lerpf(tilt,.60,weight)
	if station in [0,1,2,3,4]:
		tilt = lerpf(tilt,PITCH[station],zoom)
		center = center.lerp(CLOSE[station]+focus_at,zoom)
		camera.size = lerpf(camera.size,ZOOM[station],zoom)
		room.spotlight(station if progress>.24 else -1)
		if progress>.24:
			room.fixtures[station].position = center_piece
	elif mode in ["visit","social"]:
		tilt = lerpf(tilt,.37,zoom)
		center = center.lerp(fun.center,zoom)
		camera.size = lerpf(camera.size,4.2,zoom)
	camera.size *= width_ratio()
	camera.rotation.x = -tilt
	camera.position = center+camera.basis.z*16.
	backdrop.update_size()
	room.tick(clock,delta,light)
	room.sightlines(points,mode=="free" or (mode in ["portrait","shoot"] and station<0 and postcard_pose!=3))
	_perform(tilt)
	_hints()
	if mode=="shoot" and timer>=1.1 and not is_saving:
		_capture()

func _perform(tilt: float) -> void:
	var active := mode in ["choose","play","shoot"]
	for i in 5:
		var clip := "idle"
		var phase := fmod(clock*.52+i*.32,1.)
		var facing := Vector2.DOWN
		var dress: Array = memory.home.wear[i]
		if mode=="welcome":
			clip = ["wave","nod","heart","clap","cheer"][i]
		if mode=="free":
			facing = looks[i]
			if walking[i]:
				clip = "walk"
				phase = fmod(clock*1.95,1.)
			elif i!=selected and fmod(clock+i*2.31,12.)>8.:
				clip = ["heart","yawn","wonder","clap","wave"][i]
				phase = fmod(clock+i*2.31,12.)/4.-2.
		elif active:
			if station==2 and i==selected:
				dress = trial
				if mode=="play": clip = "nod"
			if station==0 and i in [selected,partner]:
				clip = "doze" if mode=="play" else "yawn"
				phase = fmod(clock*.21+.03*i,1.)
			if station==3 and i in [selected,partner] and mode=="play":
				var u := (timer-(.0 if i==selected else 1.25))/1.55
				if u>=0. and u<1.:
					clip = "eat"
					phase = u
			if station==4:
				clip = (["heart","nod","clap","cheer","wave"] if preview else ["nod","nod","nod","clap","wave"])[i]
				if preview in [2,3]: clip = "heart" if preview==2 else "cheer"
				phase = .44 if mode=="shoot" else fmod(clock*.42+i*.09,1.)
		var visible_friend := mode!="hunt"
		if mode in ["portrait","shoot"] and station<0:
			visible_friend = postcard_pose!=3
			if postcard_pose==0: facing = looks[i]
			clip = ["idle","wave","heart","idle"][postcard_pose]
			if mode=="shoot": phase = .44
		if station in [0,1,2,3] and progress>.24: visible_friend = i in [selected,partner]
		if mode in ["visit","social"]:
			visible_friend = i in [selected,partner]
			clip = fun.clip(i)
			phase = fmod(timer*.63+.06*i,1.)
		cast.sprites[i].visible = visible_friend
		if not visible_friend:
			cast.shades[i].hide()
			continue
		var fitting := station==2 and i==selected and active
		cast.pose(i,poses[i],tilt,clip,phase,facing,dress,dye if fitting else house.dyes[i],accents if fitting else house.accents[i])
	cast.reflection.visible = active and station==2
	if cast.reflection.visible:
		cast.reflection.position = Vector3(.54,.92,4.958)+focus_at
		cast.reflection.texture = cast.sprites[selected].texture
	if mode=="visit" and fun.kind==9:
		room.sweet.scale = Vector3.ONE
		room.berry.hide()
		return
	room.sweet.hide()
	room.berry.hide()
	if active and station==3:
		var food := room.sweet if preview==0 else room.berry
		# 递出去、停在两人中间、接住。每一对的节奏和递出的高度有区别。
		var handoff := [.96,.81,.91,.68,.78]
		var u := smoothstep(handoff[selected],1.84,timer) if mode=="play" else 0.
		if mode=="play" and timer>1.77 and timer<2.19:
			u = lerpf(u,.94,.29*sin((timer-1.77)*PI/.42))
		var lift := .30*lerpf(Cast.RATIO[selected],Cast.RATIO[partner],u)
		food.visible = mode!="play" or timer<2.53
		var reach := .135*(1.-2.*u)
		var rise: float = [.101,.142,.214,.32,.082][selected]
		if mode=="play":
			reach *= 1.-.82*maxf(sin(PI*clampf((timer-.14)/.89,0.,1.)),sin(PI*clampf((timer-1.59)/.94,0.,1.)))
		food.position = poses[selected].lerp(poses[partner],u)+Vector3(reach,lift+rise*sin(u*PI),.172)
		food.rotation.z = sin(u*PI)*(.53 if preview else 1.26)
		food.scale = Vector3.ONE*(.76 if mode=="play" and timer>.52 else 1.)
		food.rotation.x = -tilt

func _hints() -> void:
	hud.visible = mode!="shoot"
	walk_ring.visible = mode=="free" and not trail.is_empty()
	if walk_ring.visible:
		walk_ring.position = camera.unproject_position(vec(trail[-1]))-hud.offset-Vector2(13,18)
	journal.visible = mode in ["journal","help"] or (mode=="visit" and fun.kind==9 and fun.step in [5,6])
	if journal.visible:
		if mode=="help": journal.text = tips()
		elif mode=="journal": journal.text = fun.page_text(page)
		else: journal.text = fun.orders() if fun.step==6 else fun.recipes()
		journal.reset_size()
		journal.position = (Vector2(1280,780)-journal.size)*.5
	marker.visible = mode=="free"
	bubble.visible = mode=="free" and elapsed<6.
	var above := camera.unproject_position(poses[selected])-hud.offset+Vector2(0,-1170.*width_ratio()/camera.size*Cast.RATIO[selected])
	marker.position = above-Vector2(11,17)+Vector2(0,3*sin(clock*3.))
	if bubble.visible:
		var greeting := memory.greeting(selected)
		bubble.text = greeting if greeting and elapsed<2.8 else INVITE[selected]
		bubble.reset_size()
		bubble.position = Vector2(clampf(above.x-bubble.size.x*.5,10.,1270.-bubble.size.x),maxf(78.,above.y-67.))
	var msg := ""
	match mode:
		"free":
			if elapsed<5.:
				msg = "点地走动  ·  点家具互动"
			elif elapsed<9. and house.complete_count()<5:
				msg = "打开手帐  ·  和朋友一起许愿"
			elif near>=0:
				msg = Hearth.CATALOG[room.data.items[near].kind][0]+"  ·  点一下互动"
		"welcome": msg = "选一间客厅过平安夜吧。住下后也可以随时扩建、添房间。"
		"hunt": msg = hunt.message()
		"portrait": msg = "留一张"+Hearth.NAMES[house.current]+"的照片吧。拍下时会收起按钮。"
		"cards":
			if cards.found.size()<12: msg = "翻开两份一样的礼物，把它们凑成一对。"
		"rooms": msg = "＋ 添一间空房，自由布置。换装、点心和合影会带大家回到客厅。"
		"settings": msg = "WASD 走动     1–5 换伙伴     E 互动     C 跟随     B 布置     M 房间     P 合影"
		"visit","social": msg = fun.hint()
		"choose":
			msg = ["靠近一点，还能坐下一只。","喜欢哪一种灯光？","四种饰物可以叠穿，确认后为这位伙伴保留。","",
				"快门响的时候，大家都看这里！","要到门外去吗？"][station]
			if station==3: msg = NAMES[selected]+" 想和 "+NAMES[partner]+" 分一份"+["星星饼干","草莓"][preview]+"。"
		"play":
			match station:
				0: msg = SOFA[selected]
				1: msg = "星星亮了。" if light else "窗外的雪，忽然看得清了。"
				2: msg = NAMES[selected]+" 对着镜子点了点头。"
				3: msg = SHARE[selected][preview]
		"title": msg = "平安夜  ·  门里亮着灯。"
		"album": msg = "冰箱相册   %d / %d   ·   保留最近六张" % [keepsake.index+1,keepsake.pages.size()]
	if note_left>0. and mode!="decorate": msg = note
	if mode=="journal": msg = "完成一位伙伴的四个愿望，窗边就会多一颗星。" if house.complete_count()<5 else "五颗星都亮啦！圣诞快乐。"
	caption.visible = not msg.is_empty()
	caption.text = msg
	caption.reset_size()
	caption.position = Vector2(640-caption.size.x/2.,22 if station==1 else (20 if mode=="free" else 661))
	if mode=="hunt": caption.position = Vector2(640-caption.size.x*.5,674)
	if mode=="free":
		caption.position.x = 470-caption.size.x*.5
		if caption.size.x>322.:
			caption.position = Vector2(640-caption.size.x*.5,84.)

func _capture() -> void:
	is_saving = true
	hud.hide()
	var ok := false
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image:
			var w := image.get_width()
			var h := image.get_height()
			var crop := Vector2i(mini(w,roundi(h*1.6)),mini(h,roundi(w/1.6)))
			if crop!=image.get_size():
				image = image.get_region(Rect2i((image.get_size()-crop)/2,crop))
			ok = keepsake.save_image(image)
			if ok:
				picture = ImageTexture.create_from_image(image)
				room.set_photo(picture)
				mark("photo")
				persist()
				cue("shutter")
	is_saving = false
	hud.show()
	mode = "portrait" if station<0 else "play"
	leave()
	_notify("照片已贴在冰箱上，也保存到了本机。" if ok else "没能保存新照片，请检查可用空间。")
