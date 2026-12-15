extends Control

## 来信与今天的手记跟随委托；收藏册只取玩家自己留下的照片。
const Trim = preload("res://old_boat/story_trim.gd")
const UI = Trim.UI
const Binding = preload("res://old_boat/binding.gd")
const Starlight = preload("res://old_boat/starlight.gd")
const Illustration = preload("res://old_boat/journal_art.gd")
const Album = preload("res://old_boat/album.gd")
const Back = preload("res://old_boat/card_back.gd")
signal closed
signal received
var page := ""
var _sky := Starlight.new()
var _sheet: Control
var _photo: Texture2D
var _task := ""
var _log := ""
var _letters := false
var _unread := false
var _ink := SystemFont.new()
var _turn: Tween
var _previous: Control


func _ready() -> void:
	size = Vector2(1280,800)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ink.font_names = PackedStringArray(["STKaiti","KaiTi","Kaiti SC","Microsoft YaHei","Noto Sans CJK SC"])
	_ink.font_weight = 700
	add_child(_sky)
	hide()


func open(kind: String,image: Texture2D,task: String,log_text: String,mail: bool,unread: bool) -> void:
	_photo = image
	_task = task
	_log = log_text
	_letters = mail
	_unread = unread
	show()
	_display(kind)


func close() -> void:
	if _turn: _turn.kill()
	if is_instance_valid(_previous): _previous.queue_free()
	if _sheet:
		remove_child(_sheet)
		_sheet.queue_free()
		_sheet = null
	page = ""
	hide()
	closed.emit()


func _collect() -> void:
	close()
	received.emit()


func _primary() -> void:
	match page:
		"album": _display("card")
		"collection":
			if _photo: _display("card")
			else: close()
		"letter":
			if _unread: _collect()
			else: close()
		"journal":
			if _unread: _display("letter")
			else: close()
		_: close()


func key(code: Key) -> void:
	match code:
		KEY_ESCAPE,KEY_B,KEY_C: close()
		KEY_ENTER,KEY_SPACE,KEY_E: _primary()
		KEY_RIGHT,KEY_D,KEY_LEFT,KEY_A:
			match page:
				"journal","letter":
					if _letters: _display("letter" if page == "journal" else "journal")
				"card","back": _flip()
				"album": _display("card")
				"collection":
					if _photo: _display("album" if code in [KEY_LEFT,KEY_A] else "card")


func _flip() -> void:
	_display("back" if page == "card" else "card")


func _display(kind: String) -> void:
	var flip := (page == "card" and kind == "back") or (page == "back" and kind == "card")
	var turning := (page == "journal" and kind == "letter") or (page == "letter" and kind == "journal")
	if _turn: _turn.kill()
	if is_instance_valid(_previous): _previous.queue_free()
	var old := _sheet
	if old:
		old.hide()
		if not (turning or flip): old.queue_free()
	page = kind
	_sky.deep = page in ["card","back","album"]
	_sky.queue_redraw()
	_sheet = Control.new()
	_sheet.size = size
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sheet)
	_sheet.pivot_offset = Vector2(640,374)
	match page:
		"collection": _collection()
		"journal","letter": _journal()
		"album","card","back": _enlarge()
	_turn = create_tween()
	if turning or flip:
		# 以书脊为轴，旧页收至侧面，新页再从侧面展开。
		var width := 0.02 if flip else 0.35
		var duration := 0.13 if flip else 0.16
		_previous = old
		old.show()
		old.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		old.move_to_front()
		_sheet.modulate.a = 0.0
		_turn.tween_property(old,"scale:x",width,duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_turn.tween_callback(old.queue_free)
		_turn.tween_property(_sheet,"modulate:a",1.0,0.0)
		_turn.tween_property(_sheet,"scale:x",1.0,duration).from(width).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_turn.tween_property(_sheet,"scale",Vector2.ONE,0.24).from(Vector2.ONE*0.91).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_turn.parallel().tween_property(_sheet,"modulate:a",1.0,0.16).from(0.0)


func _label(x: float,y: float,w: float,h: float,caption: String,font_size: int,color: Color,script := false) -> Label:
	var label := UI.label(_sheet,caption,Rect2(x,y,w,h),font_size,color,false,HORIZONTAL_ALIGNMENT_CENTER)
	if script: label.add_theme_font_override("font",_ink)
	label.add_theme_constant_override("line_spacing",7)
	return label


func _add(node: Node2D,x: float,y: float,factor := 1.0) -> void:
	node.position = Vector2(x,y)
	node.scale = Vector2.ONE*factor
	_sheet.add_child(node)


func _tab(x: float,caption: String,callback: Callable,primary := false) -> void:
	Trim.button(_sheet,Rect2(x-91,719,182,54),"primary" if primary else "paper",caption,callback)


func _hotspot(rect: Rect2,tip: String,action: Callable) -> void:
	var area := Button.new()
	area.size = rect.size
	area.position = rect.position
	area.accessibility_name = tip
	area.tooltip_text = tip
	area.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	area.focus_mode = Control.FOCUS_NONE
	area.pressed.connect(action)
	for state in ["normal","pressed","hover","focus"]:
		area.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	_sheet.add_child(area)


func _journal() -> void:
	_add(Binding.new(),640,374)
	var letter := page == "letter"
	_label(225,161,320,37,"✦    启 示 之 书    ✦",22,Trim.BRASS,true)
	_label(222,203,326,60,"写给姐姐" if letter else "旧船的灯",40,Trim.TEAL,true)
	_add(Illustration.new("boat"),385,355)
	_label(202,447,366,112,"姐姐，船篷会漏雨，天又黑了。\n有什么灯，能让他看清最后一行？\n——  Bibi" if letter else "磨坊镇   ·   旧河道\n水车还在转。沿着河岸往东走，\n跳板那头有一间小小的屋子。",19,Trim.COCOA)
	_label(728,161,332,37,"书那头的姐姐" if letter else "五小只的手记",22,Trim.BRASS,true)
	_label(725,202,338,60,"有光就够了" if letter else "今天的足迹",34,Trim.TEAL,true)
	if letter:
		_label(698,264,392,142,"先躲开漏雨的地方。找个空蜜饯罐，\n看看罐口有没有缺角，再系上绳圈。\nBibi，放一点点不会烫手的光进去。\n试试看，能不能提着它走？",19,Trim.COCOA)
		_add(Illustration.new("lamp"),890,494)
	else:
		_label(704,270,380,149,_log,19,Trim.COCOA)
		_label(725,431,338,36,"✦   眼下的小事   ✦",22,Trim.BRASS,true)
		_label(700,471,390,84,_task.replace("  ·  ","\n"),19,Trim.TEAL)
	if _letters:
		_tab(383,"看手记" if letter else "读回信",_display.bind("journal" if letter else "letter"))
		_tab(897,"收好回信   E" if letter and _unread else "合上书",_collect if letter and _unread else close,true)
	else:
		_tab(640,"合上书   B",close,true)


func _collection() -> void:
	_add(Binding.new(true),640,374)
	_label(232,158,306,48,"回忆收藏册",34,Trim.GILT,true)
	if _photo:
		_add(Album.new(_photo),385,365,0.63)
		_hotspot(Rect2(205,226,359,268),"放大合影",_display.bind("album"))
		_label(205,497,360,44,"旧船的灯",28,Trim.GILT,true)
		_label(205,541,360,38,"磨坊镇   ·   我们六个的合影",17,Trim.IVORY)
		_add(Album.new(_photo,true),892,372,0.69)
		_hotspot(Rect2(785,151,214,442),"查看羁绊卡",_display.bind("card"))
		_tab(385,"放大合影",_display.bind("album"))
		_tab(890,"查看羁绊卡",_display.bind("card"),true)
	else:
		_add(Illustration.new("boat"),385,349,0.95)
		_label(209,462,352,80,"等大家都到齐了，\n在这里贴一张照片吧。",20,Trim.IVORY)
		_label(726,318,335,88,"给我们的故事\n留一页空白",27,Trim.GILT,true)
	_tab(640,"合上收藏册",close)


func _enlarge() -> void:
	var album := page == "album"
	if album:
		_add(Album.new(_photo),640,368,1.52)
		_tab(640,"翻到羁绊卡",_display.bind("card"),true)
	else:
		_add(Back.new() if page=="back" else Album.new(_photo,true),640,374)
		_hotspot(Rect2(486,54,308,640),"翻面",_flip)
		_tab(640,"翻回正面" if page=="back" else "翻看牌背",_flip,true)
	_tab(410,"回到收藏册",_display.bind("collection"))
	_tab(870,"收好",close)
