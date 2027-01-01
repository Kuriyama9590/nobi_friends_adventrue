extends CanvasLayer

## 翻书时收起整组场景控件，对话、选项和互动提示保留原状。
const Trim = preload("res://old_boat/story_trim.gd")
const UI = Trim.UI
const Folio = preload("res://old_boat/folio.gd")
const RiverMap = preload("res://old_boat/river_map.gd")
const Minimap = preload("res://old_boat/minimap.gd")
const ClockFace = preload("res://old_boat/river_clock_face.gd")
const TownClock = preload("res://old_boat/town_clock.gd")
const Bearing = preload("res://old_boat/bearing.gd")
const Child = preload("res://old_boat/child.gd")
const Props = preload("res://old_boat/props.gd")
const Trail = preload("res://old_boat/trail_props.gd")
signal chose(index: int)
signal audio_requested
signal journal_requested
signal album_requested
signal map_requested
signal acted
signal zoom_changed(amount: float)
var controls := Control.new()
var folio := Folio.new()
var chart := RiverMap.new()
var bearing := Bearing.new()
var minimap := Minimap.new()
var compass: Button
var panel: Control
var message: Label
var speaker: Label
var hint: Label
var buttons: Array[Button] = []
var sound: Button
var memories: Button
var journal: Button
var clock: Label
var objective: Label
var help: Control
var action: Button
var _place: Label
var _dial := ClockFace.new()
var _minute := -1
var _guide: Control
var _portrait := Control.new()


func _ready() -> void:
	add_child(controls)
	controls.size = Vector2(1280,800)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font:=UI.Warm.MARKER
	controls.theme = Theme.new()
	controls.theme.default_font = UI.Warm.ROUND
	controls.theme.set_font("bold","Label",font)
	controls.add_child(bearing)
	controls.add_child(minimap)
	minimap.hide()
	minimap.requested.connect(map_requested.emit)
	_header()
	_hints()
	_dialogue()
	folio.theme = controls.theme
	add_child(folio)
	folio.visibility_changed.connect(func(): controls.visible = not folio.visible)
	chart.theme = controls.theme
	add_child(chart)
	chart.visibility_changed.connect(func(): controls.visible = not chart.visible)


func update_minimap(world,spots: Dictionary,footprints: Dictionary,destination: String,marker: Vector2) -> void:
	minimap.visible = not (world.party.aboard or world.party.posing or panel.visible)
	bearing.reserved = Rect2()
	if minimap.is_visible_in_tree():
		bearing.reserved = minimap.toggle.get_global_rect() if minimap.folded else minimap.get_rect()
		minimap.update_view(world,spots,footprints,destination,marker)


func _header() -> void:
	journal = Trim.button(controls,Rect2(28,24,312,60),"title","",journal_requested.emit,"打开启示之书，查看手记与当前任务（B）")
	UI.label(journal,"启示之书",Rect2(64,0,108,58),22,Trim.TEAL,true,HORIZONTAL_ALIGNMENT_CENTER)
	_place = UI.label(journal,"",Rect2(184,0,114,58),18,Trim.BRASS,false,HORIZONTAL_ALIGNMENT_CENTER)
	var plate := Control.new()
	plate.name = "Clock"
	plate.position = Vector2(354,29)
	plate.size = Vector2(140,50)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(plate)
	plate.add_child(_dial)
	clock = UI.label(plate,"",Rect2(46,0,80,48),23,Trim.IVORY,true,HORIZONTAL_ALIGNMENT_CENTER)
	set_clock(0)
	compass = Trim.button(controls,Rect2(934,26,56,56),"compass","",map_requested.emit,"打开河岸图，标记想去的地方（Tab）")
	Trim.button(controls,Rect2(1000,26,56,56),"minus","",zoom_changed.emit.bind(0.82),"拉远镜头，查看周围的路（－ 或滚轮向下）")
	Trim.button(controls,Rect2(1066,26,56,56),"plus","",zoom_changed.emit.bind(1.22),"拉近镜头，看看身边的细节（＋ 或滚轮向上）")
	memories = Trim.button(controls,Rect2(1132,26,56,56),"album","",album_requested.emit,"打开回忆收藏册，查看合影与羁绊卡（C）")
	sound = Trim.button(controls,Rect2(1198,26,56,56),"sound","",audio_requested.emit)
	set_sound(false)


## 时间由场景传入，暂停、跨日和剧情跳时均只刷新显示。
func set_clock(minutes: int) -> void:
	var tick := posmod(minutes,TownClock.MINUTES_PER_DAY)
	if tick == _minute: return
	_minute = tick
	var hour := floori(tick/60.0)
	clock.text = "%02d:%02d" % [hour,tick%60]
	clock.accessibility_name = "河岸时间 "+clock.text
	_dial.night = tick < TownClock.SUNRISE or tick >= TownClock.SUNSET


func set_sound(enabled: bool) -> void:
	var art := sound.get_node("Trim") as Trim
	art.active = enabled
	art.queue_redraw()
	sound.tooltip_text = ("关闭" if enabled else "开启")+"河岸环境声和互动音效（M）"
	sound.accessibility_name = sound.tooltip_text


func unread(value: bool) -> void:
	var art := journal.get_node("Trim") as Trim
	if art.active == value: return
	art.active = value
	art.queue_redraw()
	journal.tooltip_text = "收到新回信，打开启示之书阅读（B）" if value else "打开启示之书，查看手记与当前任务（B）"
	journal.accessibility_name = journal.tooltip_text


func _surface(rect: Rect2,motif: String) -> Control:
	var area := Control.new()
	area.position = rect.position
	area.size = rect.size
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(area)
	Trim.decorate(area,motif)
	return area


func _hints() -> void:
	_guide = _surface(Rect2(28,98,0,40),"task")
	objective = UI.label(_guide,"",Rect2(37,0,0,40),19,Trim.IVORY)
	_guide.hide()
	help = _surface(Rect2(28,740,0,38),"help")
	var keys := UI.label(help,"WASD 移动    Shift 跑    滚轮 缩放    E 互动    Tab 地图    B 书    C 收藏    M 声音    F2 净屏",Rect2(18,0,0,38),16,Trim.IVORY)
	help.size.x = keys.get_minimum_size().x+49
	action = Trim.button(controls,Rect2(499,665,282,58),"action"," ",acted.emit)
	UI.label(action,"E",Rect2(12,0,34,56),20,Trim.GILT,true,HORIZONTAL_ALIGNMENT_CENTER)
	action.get_node("Text").size.x = 217
	action.hide()


func _dialogue() -> void:
	panel = _surface(Rect2(68,650,1144,123),"talk")
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_portrait)
	speaker = UI.label(panel,"",Rect2(24,76,116,33),19,Trim.IVORY,true,HORIZONTAL_ALIGNMENT_CENTER)
	message = UI.label(panel,"",Rect2(178,20,914,42),24,UI.Warm.INK)
	hint = UI.label(panel,"",Rect2(178,65,914,34),19,UI.Warm.PINE)
	# 找到材料后，剧情可直接补写 hint.text。
	hint.minimum_size_changed.connect(_align_line)
	for i in 3:
		var button := Trim.button(panel,Rect2(0,34,128,54),"primary"," ",chose.emit.bind(i))
		buttons.append(button)
	panel.hide()


func _align_line() -> void:
	message.position.y = 40 if hint.text.is_empty() else 20


func prompt(task: String,interaction: String) -> void:
	if task != objective.text:
		objective.text = task
		objective.size.x = objective.get_minimum_size().x
		_guide.size.x = objective.size.x+66
		_guide.visible = not task.is_empty()
	help.visible = not panel.visible
	action.visible = not panel.visible and not interaction.is_empty()
	if action.accessibility_name != interaction:
		action.get_node("Text").text = interaction
		action.accessibility_name = interaction


func location(place: String) -> void:
	_place.text = place


func say(who: String,line: String,task := "",options: Array = []) -> void:
	if speaker.text != who:
		_show_portrait(who)
		speaker.text = who
	message.text = line
	hint.text = task
	_align_line()
	panel.show()
	action.hide()
	help.hide()
	var count := mini(options.size(),buttons.size())
	var span:=914-138*count
	for label in [message,hint]:
		var px:=24 if label==message else 19
		while px>17 and UI.Warm.ROUND.get_string_size(label.text,0,-1,px).x>span:px-=1
		label.add_theme_font_size_override("font_size",px)
		label.size.x=span
	for i in buttons.size():
		var b := buttons[i]
		b.visible = i < count
		if b.visible:
			b.position.x = 1118-(count-i)*138
			b.get_node("Text").text = "%d  %s" % [i+1,options[i]]
			b.accessibility_name = options[i]


func _show_portrait(who: String) -> void:
	for old in _portrait.get_children():
		old.queue_free()
	if UI.Art.FUR.has(who):
		# 复用训练场的分层贴纸。胡萝卜有长叶子，下巴也低一些。
		var sticker := Control.new()
		sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sticker.scale = Vector2.ONE*(1.68 if who == "Yesbi" else 1.92)
		sticker.position = Vector2(82,42 if who == "Yesbi" else 51)-Vector2(25,25 if who == "Yesbi" else 28)*sticker.scale
		_portrait.add_child(sticker)
		UI.portrait(sticker,who)
		return
	var icon: Node2D
	match who:
		"孩子":
			var kid := Child.new()
			kid.portrait_only = true
			icon = kid
			icon.position = Vector2(82,49)
			icon.scale = Vector2.ONE*0.4
		"木路标":
			icon = Trail.new("sign")
			icon.position = Vector2(82,70)
			icon.scale = Vector2.ONE*0.49
		"回信","树洞邮局":
			icon = Props.new("letter")
			icon.position = Vector2(82,43)
			icon.scale = Vector2.ONE*0.59
		_:
			icon = Props.new("note")
			icon.position = Vector2(82,42)
			icon.scale = Vector2.ONE*0.73
	_portrait.add_child(icon)
