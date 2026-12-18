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
var room := Room.new()
var cast := Cast.new()
var camera := Camera3D.new()
var save_path := "user://christmas-eve.cfg"
var photo_path := "user://christmas-eve.png"
var hud := CanvasLayer.new()
var row := HBoxContainer.new()
var tabs := HBoxContainer.new()
var caption := Label.new()
var bubble := Label.new()
var marker := Label.new()
var title := Label.new()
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
	add_child(room)
	add_child(cast)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(camera)
	camera.make_current()
	memory.load_from(save_path)
	light = memory.lit
	if FileAccess.file_exists(photo_path):
		var img := Image.new()
		var bytes := FileAccess.get_file_as_bytes(photo_path)
		if not bytes.is_empty() and img.load_png_from_buffer(bytes)==OK:
			picture = ImageTexture.create_from_image(img)
			room.set_photo(picture)
	_build_ui()
	for i in 5:
		poses.append(Vector3(points[i].x,.022,points[i].y))
	select_friend(0)
	_process(0.)

func _panel(fill: String, r: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(fill)
	s.set_corner_radius_all(r)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.shadow_color = Color("120c2638")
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
	hud.add_child(album)
	album.position = Vector2(160,55)
	album.size = Vector2(960,600)
	album.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	album.hide()
	_label(title,24,"ffedbe","193c3dec")
	title.text = "  今晚，挤一挤  "
	title.position = Vector2(22,18)
	_label(marker,20,"fff7bd")
	marker.add_theme_constant_override("outline_size",5)
	marker.add_theme_color_override("font_outline_color",Color("70442a"))
	marker.text = "▼"
	_label(bubble,18,"473635","fff3dff5")
	_label(caption,19,"fff4d4","183333ed")
	for bar in [tabs,row]:
		hud.add_child(bar)
		bar.add_theme_constant_override("separation",9)
		bar.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.position = Vector2(617,18)
	tabs.size = Vector2(646,48)
	row.position = Vector2(0,724)
	row.size = Vector2(1280,54)

func _button(bar: HBoxContainer, words: String, action: Callable, chosen := false) -> void:
	var b := Button.new()
	b.text = words
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",18 if bar==tabs else 20)
	var ink := Color("fff8df") if chosen else Color("343539")
	b.add_theme_color_override("font_color",ink)
	b.add_theme_color_override("font_hover_color",Color("4e291f"))
	b.add_theme_color_override("font_pressed_color",Color("fff8df"))
	b.add_theme_stylebox_override("normal",_panel("ac3540" if chosen else "fff1d8f5",15,19))
	b.add_theme_stylebox_override("hover",_panel("ffd189",15,19))
	b.add_theme_stylebox_override("pressed",_panel("28605b",15,19))
	b.pressed.connect(action)
	bar.add_child(b)

func _refresh() -> void:
	for bar in [tabs,row]:
		for c in bar.get_children():
			bar.remove_child(c)
			c.queue_free()
	tabs.visible = mode=="free"
	title.visible = mode in ["free","title"]
	album.visible = mode=="album"
	match mode:
		"free":
			for i in 5: _button(tabs,str(i+1)+"  "+NAMES[i],select_friend.bind(i),i==selected)
			_button(row,"跟去看看",invite,true)
			for i in 5: _button(row,STATIONS[i],start.bind(i))
			if picture: _button(row,"冰箱相册",show_album)
		"choose":
			match station:
				0: _button(row,"靠在一起",confirm,true)
				1: _button(row,"熄灯" if light else "亮灯",toggle.bind(0))
				2:
					_button(row,"圣诞帽",toggle.bind(1),bool(preview&1))
					_button(row,"红围巾",toggle.bind(2),bool(preview&2))
				3:
					_button(row,"星星饼干",toggle.bind(0),preview==0)
					_button(row,"草莓",toggle.bind(1),preview==1)
				4:
					_button(row,"挤一挤",toggle.bind(0),preview==0)
					_button(row,"各摆各的",toggle.bind(1),preview==1)
				5: _button(row,"回到门外",confirm,true)
			if station in [1,2,3,4]:
				_button(row,["","就这样","穿好了" if preview else "都脱下","分一口","拍照并保存"][station],confirm,true)
			_button(row,"取消  Esc",leave)
		"play": _button(row,"回客厅",leave)
		"album":
			album.texture = picture
			_button(row,"返回",leave)
		"title": _button(row,"再回家",come_home,true)

func select_friend(i: int) -> void:
	if mode!="free": return
	selected = i
	elapsed = 0.
	note_left = 0.
	_refresh()

func show_album() -> void:
	if mode!="free" or picture==null: return
	mode = "album"
	_refresh()

func invite() -> void:
	start(SUGGEST[selected])
	if selected==0 and not (preview&2): toggle(2)
	if selected==4: toggle(1)
	if selected==2 and light: toggle(0)

func start(place: int) -> void:
	if mode!="free": return
	mode = "choose"
	station = place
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
	partner = -1
	if station==0: partner = [1,0,3,2,2][selected]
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
		# 没有参与的伙伴在镜头两侧等候，退出时按快照回到原处。
		if station<4 and i not in [selected,partner] and arrival[i].distance_to(CLOSE[station])<2.45:
			arrival[i] = Vector3(3.05+.46*i,.022,2.68 if station>=2 else 4.66)

func toggle(value: int) -> void:
	if mode!="choose": return
	if station==1: light = not light
	elif station==2: preview ^= value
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
	if station==1: memory.lit = light
	if station==2: memory.wear(selected,bool(preview&1),bool(preview&2))
	if station==3: partner = memory.share(selected,preview)
	if station in [1,2,3] and not memory.save_to(save_path):
		_notify("本次选择未写入存档，请检查可用空间。")
	_stage()
	_refresh()

func come_home() -> void:
	mode = "free"
	points[selected] = Vector2(4,5.5)
	select_friend(selected)

func leave() -> void:
	if mode=="album":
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
	if mode=="free":
		if key>=KEY_1 and key<=KEY_5: select_friend(key-KEY_1)
		if key==KEY_TAB: select_friend((selected+1)%5)
		if key==KEY_E:
			if near>=0: start(near)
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

func _clear(p: Vector2) -> bool:
	for block in BLOCKS:
		if block.grow(.24).has_point(p): return false
	return true

func move_friend(i: int, motion: Vector2) -> void:
	var old: Vector2 = points[i]
	var p := old
	for axis in 2:
		var next := p
		next[axis] += motion[axis]
		next = next.clamp(Vector2(.24,.24),Vector2(7.76,5.76))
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
	if input.length()>0.: elapsed = 0.
	for i in 5:
		if i==selected:
			move_friend(i,input.limit_length()*minf(.12,delta*2.32))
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
	var dist := .88
	for i in SPOTS.size():
		var d: float = points[selected].distance_to(SPOTS[i])
		if d<dist:
			near = i
			dist = d

func _process(delta: float) -> void:
	clock += delta
	timer += delta
	note_left -= delta
	if mode=="free":
		elapsed += delta
		_walk(delta)
	elif mode=="return":
		progress = maxf(0.,progress-delta/RETURN_TIME)
		for i in 5: poses[i] = arrival[i].lerp(origin[i],smoothstep(0.,RETURN_TIME,timer))
		if timer>=RETURN_TIME:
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
	var center := WIDE
	camera.size = WIDTH
	if station in [0,1,2,3,4]:
		tilt = lerpf(TILT,PITCH[station],zoom)
		center = WIDE.lerp(CLOSE[station],zoom)
		camera.size = lerpf(WIDTH,ZOOM[station],zoom)
	camera.rotation.x = -tilt
	camera.position = center+camera.basis.z*10.
	room.tick(clock,delta,light)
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
		var dress := memory.outfit(i)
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
				dress = preview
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
				phase = .44 if mode=="shoot" else fmod(clock*.42+i*.09,1.)
		cast.pose(i,poses[i],tilt,clip,phase,facing,dress)
	cast.reflection.visible = active and station==2
	if cast.reflection.visible: cast.reflection.texture = cast.sprites[selected].texture
	room.sweet.hide()
	room.berry.hide()
	if active and station==3:
		var food := room.sweet if preview==0 else room.berry
		var u := smoothstep(.75,1.83,timer) if mode=="play" else 0.
		var lift := .30*lerpf(Cast.RATIO[selected],Cast.RATIO[partner],u)
		food.visible = mode!="play" or timer<2.53
		food.position = poses[selected].lerp(poses[partner],u)+Vector3(0,lift+.12*sin(u*PI),.128)
		food.scale = Vector3.ONE*(.76 if mode=="play" and timer>.52 else 1.)
		food.rotation.x = -tilt

func _hints() -> void:
	hud.visible = mode!="shoot"
	marker.visible = mode=="free"
	bubble.visible = mode=="free" and elapsed<6.
	var above := camera.unproject_position(poses[selected])+Vector2(0,-112.*Cast.RATIO[selected])
	marker.position = above-Vector2(11,17)+Vector2(0,3*sin(clock*3.))
	if bubble.visible:
		var greeting := memory.greeting(selected)
		bubble.text = greeting if greeting and elapsed<2.8 else INVITE[selected]
		bubble.reset_size()
		bubble.position = Vector2(clampf(above.x-bubble.size.x*.5,10.,1270.-bubble.size.x),maxf(78.,above.y-67.))
	var msg := ""
	match mode:
		"free":
			msg = "WASD 走动     1–5 换伙伴     E "+(STATIONS[near] if near>=0 else "应邀")+"     P 合影     Esc 出门"
		"choose":
			msg = ["靠近一点，还能坐下一只。","喜欢哪一种灯光？","先试试看，帽子和围巾可以一起穿。","",
				"快门响的时候，大家都看这里！","要到门外去吗？"][station]
			if station==3: msg = NAMES[selected]+" 想和 "+NAMES[partner]+" 分一份"+["星星饼干","草莓"][preview]+"。"
		"play":
			match station:
				0: msg = SOFA[selected]
				1: msg = "星星亮了。" if light else "窗外的雪，忽然看得清了。"
				2: msg = NAMES[selected]+" 对着镜子点了点头。"
				3: msg = SHARE[selected][preview]
		"title": msg = "平安夜  ·  门里亮着灯。"
		"album": msg = "冰箱上的合影   ·   "+ProjectSettings.globalize_path(photo_path).get_file()
	if note_left>0.: msg = note
	caption.visible = not msg.is_empty()
	caption.text = msg
	caption.reset_size()
	caption.position = Vector2(640-caption.size.x/2.,22 if station==1 else 667)

func _capture() -> void:
	is_saving = true
	hud.hide()
	var ok := false
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image and image.save_png(photo_path+".tmp")==OK:
			ok = DirAccess.rename_absolute(photo_path+".tmp",photo_path)==OK
			if ok:
				picture = ImageTexture.create_from_image(image)
				room.set_photo(picture)
	is_saving = false
	hud.show()
	mode = "play"
	leave()
	_notify("合影已贴在冰箱上，也保存到了本机。" if ok else "没能保存新照片，请检查可用空间。")
