extends Node2D

## 仅供检查图层、姿势与光源。不会写入训练场设置或游戏存档。
const Stage = preload("res://old_boat/stage.gd")
const Sounds = preload("res://old_boat/sounds.gd")
const UI = preload("res://lab/ui.gd")
const HINTS := ["空格重看接木片","空格重看写字","空格点灯 · 拖动照纸","拖动灯照板缝","空格重看举收条","磨坊后的浅滩","准备提手和空罐","灯还亮着"]
var stage := Stage.new()
var _bar := CanvasLayer.new()
var _tabs: Array[Button] = []
var _hint: Label
var _audio: Button
var _river := AudioStreamPlayer.new()
var _effect := AudioStreamPlayer.new()
var _streams := {}
var _phase := 1.0
var _drag := false
var _sounding := false


func _ready() -> void:
	add_child(stage)
	add_child(_river)
	add_child(_effect)
	add_child(_bar)
	var controls := Control.new()
	controls.size = Vector2(1280,800)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","PingFang SC"])
	controls.theme = Theme.new()
	controls.theme.default_font = font
	controls.theme.set_font("bold","Label",font)
	_bar.add_child(controls)
	var bar := UI.card(controls,Rect2(26,713,1228,69),Color("fffdf5f9"),17)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	for i in Stage.TITLES.size():
		_tabs.append(UI.button(bar,Rect2(9+i*105,12,103,45),
			"%d  %s" % [i+1,Stage.TITLES[i]],"",_change.bind(i),"speed"))
	_hint = UI.label(bar,"",Rect2(850,10,161,48),15,UI.MUTED,false,HORIZONTAL_ALIGNMENT_CENTER)
	_audio = UI.button(bar,Rect2(1016,12,94,45),"声音  M","",_toggle_audio,"outlined")
	UI.button(bar,Rect2(1119,12,96,45),"净屏  F2","",_clean,"outlined")
	_select()


func _clean() -> void:
	_bar.visible = not _bar.visible


func _select() -> void:
	for i in _tabs.size():
		UI.select(_tabs[i],i == stage.page)
	_hint.text = HINTS[stage.page]


func _change(index: int) -> void:
	_drag = false
	stage.arrange(index)
	_select()
	_replay()


func _play(key: String) -> void:
	if not _sounding:
		return
	if key not in _streams:
		_streams[key] = Sounds.make(key)
	_effect.stream = _streams[key]
	_effect.play()


func _toggle_audio() -> void:
	_sounding = not _sounding
	UI.select(_audio,_sounding)
	if _sounding:
		if not _river.stream:
			_river.stream = Sounds.make("river")
		_river.play()
		_play(["token","creak","glass","creak","glass","creak","glass","creak"][stage.page])
	else:
		_river.stop()
		_effect.stop()


func _replay() -> void:
	if stage.page == 3:
		stage.carry(Vector2(440,385))
		_play("creak")
		return
	_phase = 0.0
	stage.sample(_phase)
	if stage.page == 0:
		_play("token")
	if stage.page == 1:
		_play("creak")


func _process(delta: float) -> void:
	if _phase >= 1.0 or _drag or stage.page == 3:
		return
	var previous := _phase
	_phase = minf(1.0,_phase+delta/2.2)
	stage.sample(_phase)
	if stage.page == 2 and previous < Stage.Lamp.LIGHT_AT and _phase >= Stage.Lamp.LIGHT_AT:
		_play("glass")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_8:
			_change(event.keycode-KEY_1)
		match event.keycode:
			KEY_SPACE: _replay()
			KEY_LEFT: _change(posmod(stage.page-1,Stage.TITLES.size()))
			KEY_RIGHT: _change(posmod(stage.page+1,Stage.TITLES.size()))
			KEY_M: _toggle_audio()
			KEY_F2: _clean()
			KEY_ESCAPE: _bar.show()
	if stage.page not in [2,3]:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
		if _drag:
			_phase = 1.0
			stage.carry(event.position)
	elif event is InputEventMouseMotion and _drag:
		_drag = bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT)
		if _drag:
			stage.carry(event.position)
