extends Control

const Battle = preload("res://lab/battle_preview.gd")
const UI = preload("res://lab/ui.gd")
const Timeline = preload("res://lab/timeline.gd")
const Art = preload("res://actor/art.gd")
const Actor = preload("res://actor/actor.gd")
const Gait = preload("res://actor/gait.gd")
const Showcase = preload("res://actor/showcase.gd")
const Yard = preload("res://world/yard.gd")
const FPS := 24.0
const ZOOMS := [0.8, 1.0, 1.25, 1.5]
const FIELD_ZOOMS := [1.0, 1.25, 1.65, 2.1]
const SPEEDS := [0.25, 0.5, 1.0, 2.0]
const ORIGIN := Vector2(425, 382)
const STAGE := Rect2(30,86,850,508)
# 顺序对应数字快捷键。跑步在界面上紧挨走路，仍用 7 键。
const BASIC := ["idle","walk","jump","cheer","hit","cast","run"]
const BASIC_ORDER := [0,1,6,2,3,4,5]
const DAILY := ["nod","shake","wonder","clap","heart","yawn","doze","eat","nap"]

@onready var stage := $Stage
@onready var pivot := $Stage/Pivot
@onready var actor := $Stage/Pivot/Actor
var battle: Battle
var in_battle := false
var navigation := Control.new()
var modes: Array[Button] = []
var help_rows := []
var lab_keys := []
var yard := Yard.new()
var timeline := Timeline.new()
var clip_buttons: Array[Button] = []
var daily_buttons: Array[Button] = []
var category_buttons: Array[Button] = []
var showcase := Showcase.new()
var extra_controls := Control.new()
var turn_controls := Control.new()
var extra_buttons := {}
var partner_buttons: Array[Button] = []
var partner_index := 1
var gear_title: Label
var extra_page := false
var daily_sync: Button
var daily_page := false
var hero_buttons: Array[Button] = []
var speed_buttons: Array[Button] = []
var direction_buttons: Array[Button] = []
var toggles := {}
var transport: Button
var pose: Label
var counter: Label
var zoom_text: Label
var help: Control
var view_button: Button
var center_button: Button
var hint: Label
var floor_grid := Control.new()
var overlay := Control.new()

var clip := "idle"
var frame := 0
var clock_frames := 0.0
var changes := []
var playing := true
var speed := 2
var zoom := 2
var field_zoom := 0
var flags := {"bones": false, "loop": true, "sync": false}
var outfits: Array[Dictionary] = []
var directions: Array[Vector2] = []
var offset := Vector2.ZERO
var moving := false
var dragging := false
var close_up := false
var fullscreen_preview := false
var pending := ""
var run_to_point := false
var idle_clock := 0.0
var choices := {}
var selected := 0


func _ready() -> void:
	theme = Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])
	theme.default_font = font
	var strong := font.duplicate() as SystemFont
	strong.font_weight = 700
	theme.set_font("bold", "Label", strong)
	floor_grid.size = stage.size
	floor_grid.mouse_filter = MOUSE_FILTER_IGNORE
	stage.add_child(floor_grid)
	stage.move_child(floor_grid, 0)
	floor_grid.draw.connect(_draw_stage)
	stage.add_child(yard)
	stage.add_child(showcase)
	stage.gui_input.connect(_stage_input)
	overlay.size = size
	overlay.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(overlay)
	_build_navigation()
	_build_header()
	_build_stage()
	_build_inspector()
	_build_player()
	_build_help()
	reset()


func _build_navigation() -> void:
	navigation.size = Vector2(380,80)
	navigation.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(navigation)
	UI.icon(navigation,"logo",Vector2(49,42),36)
	UI.label(navigation,"训练场",Rect2(76,15,90,54),24,UI.INK,true)
	for i in 2:
		modes.append(UI.button(navigation,Rect2(165+103*i,20,98,46),["动作训练","战斗预演"][i],
			"",_switch_mode.bind(i==1),"speed","切换训练模式  F3"))
	UI.select(modes[0],true)


func _switch_mode(value: bool) -> void:
	if value == in_battle:
		return
	dragging = false
	in_battle = value
	if battle == null:
		battle = Battle.new()
		battle.outfits = outfits
		battle.help_requested.connect(_help_toggle)
		battle.clean_changed.connect(func(clean: bool): navigation.visible = not clean)
		add_child(battle)
		move_child(battle,navigation.get_index())
	battle.field.cancel_drag()
	stage.visible = not value
	stage.process_mode = PROCESS_MODE_DISABLED if value else PROCESS_MODE_INHERIT
	battle.process_mode = PROCESS_MODE_INHERIT if value else PROCESS_MODE_DISABLED
	battle.visible = value
	overlay.visible = not value and not fullscreen_preview
	navigation.visible = not (battle.field.clean if value else fullscreen_preview)
	UI.select(modes[0],not value)
	UI.select(modes[1],value)
	if value:
		battle.refresh()
	else:
		_refresh_view()
		_show_frame()


func _build_header() -> void:
	for i in Actor.HEROES.size():
		var hero: String = Actor.HEROES[i]
		var button := UI.button(overlay, Rect2(388 + i * 119,19,112,48), hero,"",
			select_hero.bind(i),"friend","切换到 " + hero)
		hero_buttons.append(button)
		UI.portrait(button,hero)
	UI.button(overlay, Rect2(985,21,128,44), "快捷键", "keyboard", _help_toggle,"outlined","快捷键  F1")
	UI.button(overlay, Rect2(1126,21,124,44), "重置", "reset", reset, "outlined", "恢复初始状态  R")


func _draw() -> void:
	draw_rect(Rect2(0,0,1280,800), Color("f5f4ed"))


func _draw_stage() -> void:
	floor_grid.draw_rect(Rect2(Vector2.ZERO,stage.size), Color("eaf3ed"))
	var origin: Vector2 = ORIGIN + (stage.size - STAGE.size) * 0.5
	for i in range(-23, 24):
		for j in range(-19, 10):
			floor_grid.draw_circle(origin + Vector2(i, j) * 27, 1.15, Color("bccfc5"), true, -1, true)
	floor_grid.draw_dashed_line(Vector2(20, origin.y), Vector2(stage.size.x-20, origin.y), Color("a5bfb4"), 1, 6)


func _build_stage() -> void:
	var info := UI.card(overlay,Rect2(45,100,260,42),Color("fffefaeb"),11)
	pose = UI.label(info, "", Rect2(10,0,240,42), 17, UI.TEAL, true,HORIZONTAL_ALIGNMENT_CENTER)
	var zoom_bar := UI.card(overlay,Rect2(709,100,156,42),Color("fffefaed"),11)
	UI.button(zoom_bar, Rect2(1,1,40,40), "", "minus", _zoom_by.bind(-1),"plain","缩小")
	zoom_text = UI.label(zoom_bar, "", Rect2(41,1,74,40), 16, UI.INK, true, HORIZONTAL_ALIGNMENT_CENTER)
	UI.button(zoom_bar, Rect2(115,1,40,40), "", "plus", _zoom_by.bind(1),"plain","放大")
	view_button = UI.button(overlay,Rect2(45,536,128,42),"单人近看","",_toggle_view,"outlined","切换场地和单人预览  V")
	var strip := UI.card(overlay,Rect2(184,536,386,42),Color("fffefaeb"),11)
	hint = UI.label(strip,"",Rect2(0,0,386,42),15,UI.INK,true,HORIZONTAL_ALIGNMENT_CENTER)
	center_button = UI.button(overlay,Rect2(736,536,129,42),"回到中心","",_center,"outlined")


func _build_inspector() -> void:
	var panel := UI.card(overlay, Rect2(900,86,350,508))
	for i in 3:
		category_buttons.append(UI.button(panel,Rect2(19 + 106*i,11,100,36),
			["基础动作","日常动作","互动装备"][i],"",_show_category.bind(i==1,i==2),
			"speed",["数字键 1 – 7","Shift + 1 – 9","双人互动和新手装备"][i]))
	_build_showcase(panel)
	for i in 8:
		var rect := Rect2(19 + i % 4 * 80,57 + 81 * floori(i / 4.0),72,72)
		if i == 7:
			toggles.sync = UI.button(panel,rect,"一起","sync",_toggle.bind("sync"),
				"clip","全员一起预览动作  G")
		else:
			clip_buttons.append(UI.button(panel,rect,"动作","idle",_choose_number.bind(BASIC_ORDER[i]),"clip"))
	daily_sync = UI.button(overlay, Rect2(582,536,142,42), "一起", "sync", _toggle.bind("sync"),
		"outlined", "全员一起预览动作  G")
	for i in DAILY.size():
		var rect := Rect2(19 + i % 3 * 106, 57 + 54 * floori(i / 3.0), 100, 45)
		var key: String = DAILY[i]
		var title: String = Actor.Daily.CLIPS[key].title
		daily_buttons.append(UI.button(panel, rect, title, key, choose.bind(key), "daily",
			"%s  Shift + %d" % [title, i + 1]))
	turn_controls.size = panel.size
	turn_controls.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(turn_controls)
	UI.label(turn_controls, "朝向", Rect2(21,222,125,38), 20, UI.INK,true)
	UI.label(turn_controls,"走路、跑步、跳跃",Rect2(134,224,194,36),14,UI.MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in Actor.DIRECTIONS.size():
		var b := UI.button(turn_controls,Rect2(19 + i * 80,268,72,42),Actor.DIRECTIONS_TEXT[i],"",
			turn.bind(Actor.DIRECTIONS[i]),"speed")
		direction_buttons.append(b)
	UI.label(panel,"穿搭",Rect2(21,327,130,34),20,UI.INK,true)
	toggles.hat = UI.button(panel, Rect2(19,369,312,53), "星星贝雷帽", "", _toggle.bind("hat"), "switch","戴帽子  H")
	toggles.scarf = UI.button(panel, Rect2(19,433,312,53), "小红围巾", "", _toggle.bind("scarf"), "switch","系围巾  F")
	for key in ["hat","scarf"]:
		var item := Art.new()
		item.part = "leaves" if key == "hat" else "scarf"
		item.set_cel(key)
		item.position = Vector2(23,31 if key == "hat" else 24)
		item.scale = Vector2.ONE * (0.21 if key == "hat" else 0.28)
		toggles[key].add_child(item)


func _build_showcase(panel: Control) -> void:
	extra_controls.size = panel.size
	extra_controls.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(extra_controls)
	UI.label(extra_controls, "双人互动", Rect2(21,55,148,33), 19,UI.INK,true)
	UI.label(extra_controls,"顶部选择发起人", Rect2(169,55,160,33),14,UI.MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in Showcase.PAIRS.size():
		var key: String = Showcase.PAIRS[i]
		extra_buttons[key] = UI.button(extra_controls, Rect2(19 + i*106,94,100,41),
			Showcase.CLIPS[key].title, "", choose.bind(key), "speed")
	UI.label(extra_controls, "和谁一起", Rect2(21,143,160,33), 19,UI.INK,true)
	for i in Actor.HEROES.size():
		var b := UI.button(extra_controls, Rect2(19,181,74,41), Actor.HEROES[i], "",
			_select_partner.bind(i), "outlined")
		b.get_node("Text").add_theme_font_size_override("font_size",15)
		partner_buttons.append(b)
	gear_title = UI.label(extra_controls, "", Rect2(21,233,310,33), 19,UI.INK,true)
	for key in Showcase.SOLO + [Showcase.SHIELD_MOVE]:
		extra_buttons[key] = UI.button(extra_controls, Rect2(19,271,56,41), Showcase.CLIPS[key].title,
			"", choose.bind(key), "speed")


func _select_partner(index: int) -> void:
	if index == selected:
		return
	partner_index = index
	if clip in Showcase.PAIRS:
		_refresh_buttons()
		_show_frame()
	else:
		choose("five")


func _update_showcase() -> void:
	gear_title.text = "%s 的%s" % [actor.hero, Showcase.GEAR[selected]]
	var gesture: Button = extra_buttons.gesture
	gesture.get_node("Text").text = Showcase.MOVES[selected]
	gesture.accessibility_name = Showcase.MOVES[selected]
	var shield := selected == 1
	extra_buttons.bump.visible = shield
	var row := ["equip","hold","gesture","bump","pack"] if shield else Showcase.SOLO
	for i in row.size():
		var button: Button = extra_buttons[row[i]]
		button.position.x = 19 + i * 64 if shield else [19,95,171,262][i]
		button.size.x = 56 if shield else [69,69,84,69][i]
		button.get_node("Text").size.x = button.size.x
	var column := 0
	for i in partner_buttons.size():
		var b := partner_buttons[i]
		b.visible = i != selected
		if b.visible:
			b.position.x = 19 + column * 79
			column += 1


func _build_player() -> void:
	var bar := UI.card(overlay, Rect2(30, 614, 1220, 158))
	UI.button(bar, Rect2(20, 16, 48, 54), "", "prev", step_by.bind(-1), "plain", "上一帧  ←")
	transport = UI.button(bar, Rect2(75, 15, 56, 56), "", "pause", toggle_play, "transport", "播放或暂停  空格")
	UI.button(bar, Rect2(138, 16, 48, 54), "", "next", step_by.bind(1), "plain", "下一帧  →")
	toggles.loop = UI.button(bar, Rect2(203, 21, 108, 44), "循环", "loop", _toggle.bind("loop"), "outlined", "循环播放  L")
	counter = UI.label(bar, "", Rect2(337, 20, 140, 46), 20, UI.INK, true)
	UI.label(bar, "24 帧/秒", Rect2(461, 20, 110, 46), 16, UI.MUTED)
	toggles.bones = UI.button(bar, Rect2(600,21,112,44), "骨骼", "bones",
		_toggle.bind("bones"), "outlined", "显示或隐藏骨骼  B")
	toggles.mirror = UI.button(bar, Rect2(724,21,112,44), "镜像", "mirror",
		_toggle.bind("mirror"), "outlined", "左右翻转  M")
	for i in SPEEDS.size():
		var b := UI.button(bar, Rect2(865 + 85 * i, 22, 75, 42), "%s×" % str(SPEEDS[i]).trim_suffix(".0"),
			"", _set_speed.bind(i), "speed")
		speed_buttons.append(b)
	timeline.position = Vector2(30, 83)
	timeline.size = Vector2(1160, 58)
	timeline.scrubbed.connect(seek)
	bar.add_child(timeline)


func _build_help() -> void:
	help = ColorRect.new()
	help.color = Color("153a4077")
	help.size = size
	help.z_index = 150
	add_child(help)
	help.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			_help_toggle())
	var box := UI.card(help, Rect2(320, 76, 640, 648))
	box.mouse_filter = MOUSE_FILTER_STOP
	UI.label(box, "快捷键", Rect2(40, 24, 300, 55), 26, UI.INK, true)
	lab_keys = [
		["Tab", "换伙伴，也可以直接点击名字或角色"],
		["1 / 2 / 3 / 4", "待机、走路、跳跃、欢呼"],
		["5 / 6 / 7", "受击、施法、跑步。Yesbi 用招手和找星星"],
		["Shift + 1 – 9", "日常动作，按面板顺序从点头到趴睡"],
		["W A S D", "走路，按住 Shift 跑步。点击地面也能移动"],
		["E", "走近并使用水车或练习靶，也可点击它们"],
		["G / V", "全员一起预览，或切换单人近看"],
		["空格 / ← →", "暂停或继续，逐帧查看。可拖动时间轴"],
		["B / M", "骨骼、镜像。朝向按钮可直接切换侧面"],
		["H / F", "为当前角色换帽子或围巾"],
		["L / R", "切换循环或重置训练场"],
		["滚轮 / F2 / F3", "缩放、隐藏面板、切换战斗预演"]]
	for i in lab_keys.size():
		help_rows.append([UI.label(box,"",Rect2(42,86+40*i,145,36),17,UI.TEAL,true),
			UI.label(box,"",Rect2(194,86+40*i,425,36),17)])
	UI.button(box, Rect2(406, 575, 194, 45), "关闭    Esc", "", _help_toggle, "outlined")
	help.hide()


func _help_toggle() -> void:
	help.visible = not help.visible
	dragging = false
	if help.visible:
		var rows := Battle.HELP if in_battle else lab_keys
		for i in help_rows.size():
			help_rows[i][0].text = rows[i][0]
			help_rows[i][1].text = rows[i][1]
		if in_battle:
			battle.field.cancel_drag()


func reset() -> void:
	_cancel_route()
	outfits.clear()
	directions.clear()
	for i in Actor.HEROES.size():
		outfits.append({"hat": false, "scarf": false, "mirror": false})
		directions.append(Vector2.DOWN)
	flags = {"bones": false, "loop": true, "sync": false}
	UI.select(daily_sync, false)
	_show_category(false)
	for key in flags:
		UI.select(toggles[key], flags[key])
	zoom = 2
	field_zoom = 0
	offset = Vector2.ZERO
	idle_clock = 0.0
	close_up = false
	fullscreen_preview = false
	yard.reset()
	_set_speed(2)
	clip = "idle"
	showcase.hide()
	partner_index = 1
	select_hero(0)
	_refresh_view()
	choose("cheer")


func select_hero(index: int) -> void:
	var travelling := moving
	_cancel_route()
	if index == partner_index:
		partner_index = selected
	selected = index
	yard.selected = index
	yard.sort_feet()
	actor.set_hero(Actor.HEROES[index])
	choices = actor.clips()
	choices.merge(Showcase.clips(index))
	_update_showcase()
	for i in daily_buttons.size():
		var b := daily_buttons[i]
		var title: String = choices[DAILY[i]].title
		b.get_node("Text").text = title
		b.accessibility_name = title
		b.tooltip_text = "%s  Shift + %d" % [title, i+1]
	for i in Actor.HEROES.size():
		UI.select(hero_buttons[i], i == index)
	for key in outfits[selected]:
		UI.select(toggles[key], outfits[selected][key])
	for i in BASIC_ORDER.size():
		var key := _basic_key(BASIC_ORDER[i])
		var b := clip_buttons[i]
		b.get_node("Text").text = choices[key].title
		b.get_node("Icon").symbol = key
		b.accessibility_name = choices[key].title
		b.tooltip_text = "%s  %d" % [choices[key].title, BASIC_ORDER[i]+1]
	if clip == "bump" and index != 1:
		choose("gesture")
	elif travelling or not choices.has(clip):
		choose("idle")
	else:
		_refresh_buttons()
		_show_frame()


func _set_speed(index: int) -> void:
	speed = index
	for i in speed_buttons.size():
		UI.select(speed_buttons[i], i == speed)


func _toggle(key: String) -> void:
	if key == "sync" and showcase.visible and extra_page:
		return
	var values: Dictionary = flags if flags.has(key) else outfits[selected]
	values[key] = not values[key]
	UI.select(toggles[key],values[key])
	if key == "sync":
		UI.select(daily_sync, values[key])
		if values[key] and close_up and not showcase.visible:
			_toggle_view()
	_show_frame()


func _toggle_view() -> void:
	_cancel_route()
	if clip in Showcase.CLIPS:
		close_up = false
		choose("idle")
		return
	close_up = not close_up
	if close_up:
		fullscreen_preview = false
	_refresh_view()
	_show_frame()


func _refresh_view() -> void:
	navigation.visible = not fullscreen_preview
	overlay.visible = not fullscreen_preview
	stage.position = Vector2.ZERO if fullscreen_preview else STAGE.position
	stage.size = size if fullscreen_preview else STAGE.size
	showcase.visible = clip in Showcase.CLIPS
	floor_grid.visible = close_up or showcase.visible
	pivot.visible = close_up and not showcase.visible
	yard.visible = not floor_grid.visible
	yard.process_mode = PROCESS_MODE_INHERIT if yard.visible else PROCESS_MODE_DISABLED
	floor_grid.size = stage.size
	floor_grid.position = Vector2.ZERO
	floor_grid.queue_redraw()
	view_button.get_node("Text").text = "回训练场" if floor_grid.visible else "单人近看"
	view_button.tooltip_text = "回训练场  V" if floor_grid.visible else "单人近看  V"
	hint.text = "拖动调整位置　·　滚轮缩放　·　方向键逐帧" if floor_grid.visible else "WASD 移动　·　Shift 跑步　·　E 互动"
	daily_sync.visible = daily_page
	_position_actor()


func _zoom_by(delta: int) -> void:
	if floor_grid.visible:
		zoom = clampi(zoom + delta,0,ZOOMS.size()-1)
	else:
		field_zoom = clampi(field_zoom + delta,0,FIELD_ZOOMS.size()-1)
	_position_actor()


func _center() -> void:
	offset = Vector2.ZERO
	_position_actor()


func _position_actor() -> void:
	var factor: float = ZOOMS[zoom] if floor_grid.visible else FIELD_ZOOMS[field_zoom]
	if showcase.visible:
		var center: Vector2 = ORIGIN + (stage.size - STAGE.size) * 0.5
		var reach: float = stage.size.x * 0.5 - 218 * factor
		offset = offset.clamp(Vector2(-reach,276 * factor - center.y),Vector2(reach,stage.size.y - center.y - 14))
		showcase.position = center + offset
		showcase.scale = Vector2(-factor if outfits[selected].mirror else factor,factor)
	elif close_up:
		if clip == "jump":
			factor = minf(factor, 1.42)
		var reach := 418.0 - (183 if clip in ["cast", "heart"] else 134) * factor
		var height := 322 if clip == "jump" else 257
		offset = offset.clamp(Vector2(-reach, height * factor + 6 - ORIGIN.y),Vector2(reach,114))
		pivot.position = ORIGIN + offset
		pivot.scale = Vector2(-factor if outfits[selected].mirror else factor, factor)
	else:
		yard.frame_in(stage.size, factor)
	zoom_text.text = "%d%%" % roundi(factor*100)
	center_button.visible = floor_grid.visible and offset.length() > 0.1


func turn(direction: Vector2) -> void:
	_cancel_route()
	directions[selected] = direction
	if clip not in ["idle","walk","run","jump"]:
		choose("idle")
	else:
		_refresh_buttons()
		_show_frame()


func _show_category(daily: bool, extra := false) -> void:
	daily_page = daily
	extra_page = extra
	extra_controls.visible = extra
	turn_controls.visible = not extra
	var basic := not daily and not extra
	UI.select(category_buttons[0], basic)
	UI.select(category_buttons[1], daily)
	UI.select(category_buttons[2], extra)
	for b in clip_buttons:
		b.visible = basic
	toggles.sync.visible = basic
	for b in daily_buttons:
		b.visible = daily
	daily_sync.visible = daily


func _basic_key(index: int) -> String:
	var key: String = BASIC[index]
	if actor.hero == "Yesbi":
		if key == "hit":
			return "wave"
		if key == "cast":
			return "find"
	return key


func _choose_number(index: int) -> void:
	choose(_basic_key(index))


func choose(key: String) -> void:
	_cancel_route()
	_start(key)


func _start(key: String, phase := 0.0) -> void:
	clip = key if choices.has(key) else "idle"
	changes.clear()
	var extra := clip in Showcase.CLIPS
	if daily_page != (clip in DAILY) or extra_page != extra:
		_show_category(clip in DAILY,extra)
	if extra != showcase.visible:
		offset = Vector2.ZERO
		_refresh_view()
	var marks: Array = choices[clip].marks if extra else Actor.cels(clip)
	for cel in marks:
		changes.append(ceili(cel[0] * total()))
	clock_frames = phase * total()
	frame = floori(clock_frames)
	_set_playing(true)
	_refresh_buttons()
	_show_frame()


func _facing() -> Vector2:
	return directions[selected] if clip in ["idle","walk","run","jump"] else Vector2.DOWN


func _refresh_buttons() -> void:
	for key in extra_buttons:
		UI.select(extra_buttons[key],clip == key)
	for i in partner_buttons.size():
		UI.select(partner_buttons[i], partner_index == i)
	for i in clip_buttons.size():
		UI.select(clip_buttons[i], _basic_key(BASIC_ORDER[i]) == clip)
	for i in daily_buttons.size():
		UI.select(daily_buttons[i], DAILY[i] == clip)
	for i in direction_buttons.size():
		UI.select(direction_buttons[i],Actor.DIRECTIONS[i] == _facing())


func total() -> int:
	return choices[clip].frames


func _set_playing(value: bool) -> void:
	playing = value
	var icon := transport.get_node("Icon")
	icon.symbol = "pause" if playing else "play"
	icon.queue_redraw()


func toggle_play() -> void:
	if not playing and frame == total() - 1 and not flags.loop:
		clock_frames = 0.0
		frame = 0
		_show_frame()
	_set_playing(not playing)


func step_by(direction: int) -> void:
	var next := frame + direction
	seek(posmod(next,total()) if flags.loop else next)


func seek(index: int) -> void:
	_cancel_route()
	_set_playing(false)
	frame = clampi(index,0,total()-1)
	clock_frames = frame
	_show_frame()


func _show_frame() -> void:
	_position_actor()
	var phase := float(frame) / total()
	var active := yard.actors[selected]
	if showcase.visible:
		showcase.sample(clip,phase,selected,partner_index,outfits,flags.bones)
	elif close_up:
		active = actor
		actor.sample(clip,phase,outfits[selected].hat,outfits[selected].scarf,flags.bones,_facing())
	else:
		for i in yard.actors.size():
			var friend := yard.actors[i]
			var clothes := outfits[i]
			var participating: bool = i == selected or (flags.sync and not moving)
			var action := clip if participating else "idle"
			# 特有动作不跨角色套用，Yesbi 始终使用非战斗动作。
			if action in ["hit","cast"] and friend.hero == "Yesbi":
				action = "wave" if action == "hit" else "find"
			elif action in ["wave","find"] and friend.hero != "Yesbi":
				action = "cheer" if action == "wave" else "idle"
			var time := phase if participating else fposmod((idle_clock + i*9) / 48.0,1.0)
			var scale_factor: float = Yard.BASE_SCALE * Yard.RATIO[i]
			friend.scale = Vector2(-scale_factor if clothes.mirror else scale_factor,scale_factor)
			friend.sample(action,time,clothes.hat,clothes.scarf,flags.bones and selected==i,
				_facing() if participating else directions[i])
	var view: String = Actor.DIRECTIONS_TEXT[Actor.DIRECTIONS.find(_facing())]
	if showcase.visible:
		pose.text = "%s · %s" % [choices[clip].title,showcase.pose_name]
	else:
		pose.text = "%s · %s · %s" % [choices[clip].title,view,active.get_pose_name()]
	counter.text = "%02d  /  %02d 帧" % [frame+1,total()]
	timeline.refresh(frame,total(),changes)


func _cancel_route() -> void:
	moving = false
	dragging = false
	pending = ""
	run_to_point = false
	if yard.destination != Vector2.INF:
		yard.destination = Vector2.INF
		yard.marker.queue_redraw()


func route(point: Vector2, what := "", run := false) -> void:
	if floor_grid.visible:
		_toggle_view()
	pending = what
	run_to_point = run
	yard.route(point,what)
	_set_playing(true)


func _arrive() -> void:
	var object := pending
	_cancel_route()
	if object == "mill":
		yard.mill.interact()
	elif object == "target":
		yard.target.interact()
	choose("cheer" if object else "idle")


func _walk(direction: Vector2, run: bool, dt: float, distance: float) -> float:
	var where := Vector2(signf(direction.x),0) if absf(direction.x) >= absf(direction.y) else Vector2(0,signf(direction.y))
	var dirty := where != directions[selected]
	directions[selected] = where
	if outfits[selected].mirror:
		outfits[selected].mirror = false
		UI.select(toggles.mirror,false)
		dirty = true
	var action := "run" if run else "walk"
	if not moving or clip != action:
		var phase := clock_frames / total() if moving else 0.0
		moving = true
		_start(action,phase)
	elif dirty:
		_refresh_buttons()
		_show_frame()
	if not playing:
		return 0.0
	if close_up:
		offset += direction * (312.0 if run else 160.0) * dt
		_position_actor()
		return dt
	# 场地速度由步幅和周期导出。小个子的步子更密，纵向位移按斜视角缩短。
	var cadence := pow(Yard.RATIO[selected], -0.65)
	var cycle := Gait.length_per_cycle(Actor.HEROES[selected],run) * Yard.BASE_SCALE * float(Yard.RATIO[selected])
	var moved := cycle * dt * FPS * cadence / total() / Vector2(direction.x,direction.y / 0.72).length()
	yard.move_by(direction * minf(moved,distance))
	_position_actor()
	if moved >= distance:
		_arrive()
		return 0.0
	return dt * cadence


func _process(delta: float) -> void:
	if help.visible:
		return
	if in_battle:
		battle.advance(delta)
		return
	var direction := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	var dt: float = delta * SPEEDS[speed]
	if not direction.is_zero_approx():
		if yard.destination != Vector2.INF:
			_cancel_route()
		dt = _walk(direction.normalized(),Input.is_key_pressed(KEY_SHIFT),dt,INF)
	elif yard.destination != Vector2.INF:
		if not playing:
			return
		var remaining := yard.destination - yard.actors[selected].position
		if remaining.length() < 0.01:
			_arrive()
			return
		dt = _walk(remaining.normalized(),run_to_point,dt,remaining.length())
	elif moving:
		if playing:
			choose("idle")
		else:
			_cancel_route()
	if not playing:
		return
	idle_clock = fposmod(idle_clock + dt*FPS,48.0)
	clock_frames += dt * FPS
	if clock_frames >= total():
		if not flags.loop and not moving:
			seek(total()-1)
			return
		clock_frames = fmod(clock_frames,float(total()))
	var next := floori(clock_frames)
	if frame != next:
		frame = next
		_show_frame()


func _stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if floor_grid.visible:
					dragging = event.pressed
				elif event.pressed:
					var at: Vector2 = yard.transform.affine_inverse() * event.position
					var index := yard.pick(at)
					if index >= 0:
						select_hero(index)
					else:
						route(at,yard.object_at(at),event.shift_pressed)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_zoom_by(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	elif dragging and event is InputEventMouseMotion:
		offset += event.relative
		_position_actor()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or (event.echo and event.keycode not in [KEY_LEFT, KEY_RIGHT]):
		return
	if help.visible:
		if event.keycode in [KEY_ESCAPE, KEY_F1]:
			_help_toggle()
		return
	if event.keycode == KEY_F3:
		_switch_mode(not in_battle)
		return
	if in_battle:
		if event.keycode == KEY_F1:
			_help_toggle()
		elif event.keycode == KEY_ESCAPE:
			if battle.field.clean:
				battle.toggle_clean()
			else:
				_switch_mode(false)
		else:
			battle.handle_key(event)
		return
	var digit: int = event.keycode - KEY_1
	if event.shift_pressed and digit >= 0 and digit < DAILY.size():
		choose(DAILY[digit])
		return
	if digit >= 0 and digit < BASIC.size():
		_choose_number(digit)
		return
	match event.keycode:
		KEY_SPACE: toggle_play()
		KEY_LEFT: step_by(-1)
		KEY_RIGHT: step_by(1)
		KEY_TAB: select_hero(posmod(selected + (-1 if event.shift_pressed else 1), Actor.HEROES.size()))
		KEY_G: _toggle("sync")
		KEY_V: _toggle_view()
		KEY_E: route(Vector2.ZERO,yard.closest())
		KEY_B: _toggle("bones")
		KEY_M: _toggle("mirror")
		KEY_H: _toggle("hat")
		KEY_F: _toggle("scarf")
		KEY_L: _toggle("loop")
		KEY_R: reset()
		KEY_F1: _help_toggle()
		KEY_F2:
			close_up = false
			fullscreen_preview = not fullscreen_preview
			_refresh_view()
			_show_frame()
