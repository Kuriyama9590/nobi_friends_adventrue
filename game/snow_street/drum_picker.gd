extends RefCounted
## 仅在原机台的准备页或结算页展开。试听、浏览都不启动合成或消耗轮换。
const Songs = preload("res://snow_street/drum_repertoire.gd")
const Icon = preload("res://snow_street/daily_icons.gd")
const STAGE := "双鼓舞台"
const BOOTH := "选曲台"
const SYMBOLS := ["鼓", "家庭厨房", "出发"]
var selected: int = Songs.SNOW
var opened: bool = false
var _draft: int = Songs.SNOW
var _easy: bool = false
var _request: Dictionary = {}
var _voice: String = ""
var _recap: String = ""
var _icon: Icon


func mount(machine: Control) -> void:
	_icon = Icon.new()
	_icon.attach(machine, "鼓", 32., 0., 0.)
	_icon.hide()


func enter(machine) -> void:
	opened = false
	selected = Songs.SNOW
	if _request.is_empty():
		return
	var sim = machine.sim
	if _request.home != sim.days.duet.get_instance_id() or _request.day != sim.days.duet.date_of(sim):
		_request = {}
		return
	if machine.station in [BOOTH, STAGE]:
		selected = _request.piece
		machine.easy = _request.easy
		if machine.station == STAGE:
			_request = {}


func _describe(machine) -> void:
	var who: int = machine.cast[0]
	var mate: int = -1
	if machine.mode > 0 and machine.partner > 0 and machine.partner < machine.cast.size():
		mate = machine.cast[machine.partner]
	var speaker := mate if mate >= 0 else who
	_voice = "%s　「%s」" % [machine.sim.HEROES[speaker], Songs.VOICES[speaker][_draft]]
	_recap = "独奏　·　第二段听鼓声回应"
	if mate < 0:
		return
	_recap = "同屏双人　·　两只鼓各敲一边" if machine.mode == 2 else "同伴轮奏　·　右边交给搭档"
	var memory = machine.sim.days.duet
	var prior: Dictionary = memory.previous(who, mate, _draft)
	if not prior.is_empty():
		_recap = "%s　你们一起敲过　·　%s" % [memory.stamp(prior.date), Songs.difficulty(prior.easy)]


func command(machine, key: int) -> bool:
	if machine.station not in [BOOTH, STAGE] or machine.phase not in ["choose", "end"]:
		return false
	if not opened:
		if key != KEY_Q:
			return false
		opened = true
		_draft = selected
		_easy = machine.easy
		_describe(machine)
	elif key == KEY_ESCAPE:
		opened = false
	elif key in [KEY_LEFT, KEY_RIGHT]:
		_draft = posmod(_draft + (1 if key == KEY_RIGHT else -1), Songs.TITLES.size())
		_describe(machine)
	elif key == KEY_E:
		_easy = not _easy
	elif key in [KEY_Q, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		selected = _draft
		machine.easy = _easy
		opened = false
		if machine.station == BOOTH:
			_request = {}
			if key == KEY_Q and selected != Songs.SNOW:
				var memory = machine.sim.days.duet
				_request = {"home": memory.get_instance_id(), "day": memory.date_of(machine.sim),
						"piece": selected, "easy": _easy}
		if key == KEY_Q:
			machine.phase = "choose"
		else:
			machine.start()
	else:
		return true
	machine.buttons.clear()
	machine.queue_redraw()
	return true


func _button(machine, x: float, y: float, width: float, label: String, key: int, primary: bool = false) -> void:
	if machine.app.ui.phone:
		machine.machine_button(x, y, width, label, key, primary)
	else:
		machine.tag(x, y, width, label, key, primary)


func _symbol(id: int, at: Vector2, diameter: float) -> void:
	if not is_instance_valid(_icon):
		return
	if _icon.kind != SYMBOLS[id] or _icon.size.x != diameter:
		_icon.kind = SYMBOLS[id]
		_icon.size = Vector2.ONE * diameter
		_icon.queue_redraw()
	_icon.position = at - Vector2.ONE * diameter * .5
	_icon.show()


func draw(machine) -> bool:
	var enabled: bool = machine.station in [BOOTH, STAGE] and machine.phase in ["choose", "end"]
	if not enabled:
		if is_instance_valid(_icon):
			_icon.hide()
		return false
	var phone: bool = machine.app.ui.phone
	if not opened:
		var caption := "换曲和难度" if machine.phase == "end" else "点歌"
		if machine.station == BOOTH and not _request.is_empty():
			caption = "已留给双鼓"
		if selected != Songs.SNOW:
			caption += "　·　" + Songs.title(selected)
		if not phone:
			caption = "Q　" + caption
		var y := 61. if phone else 47.
		var h := 68. if phone else 44.
		var size := 24 if phone else 18
		var font: Font = machine.app.ui.bold
		var width := ceilf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + h + 22.
		var rect := Rect2(28., y - h * .5, width, h)
		machine.buttons[rect] = KEY_Q
		machine.box(28., rect.position.y, width, h, machine.PAPER, 10.)
		_symbol(selected, Vector2(28. + h * .5, y), h * .78)
		machine.ink(28. + (width + h) * .5, y, caption, size, machine.INK, true)
		return false

	# 展开时只有这一张点歌单接收触点。方向键在收起后继续用于原来的延时校准。
	machine.box(166., 113., 948., 567., machine.INK, 20.)
	_symbol(_draft, Vector2(640., 174.), 72.)
	_button(machine, 999., 170., 174., "取消" if phone else "Esc   取消", KEY_ESCAPE)
	_button(machine, 310., 255., 188., "上一首" if phone else "←   上一首", KEY_LEFT)
	_button(machine, 970., 255., 188., "下一首" if phone else "下一首   →", KEY_RIGHT)
	machine.ink(640., 255., "《%s》" % Songs.title(_draft), 36, machine.PAPER, true)
	machine.ink(640., 318., Songs.PARTS[_draft], 24, machine.GOLD, true)
	machine.ink(640., 370., Songs.HINTS[_draft], 23 if phone else 21, machine.PAPER)
	machine.ink(640., 436., _voice, 25 if phone else 22, machine.ICE, true)
	machine.ink(640., 491., _recap, 22 if phone else 19, machine.PAPER)
	var confirm := "回去选搭档" if machine.partner else "选好了"
	if machine.station == BOOTH and _draft != Songs.SNOW:
		confirm = "留给下场双鼓"
	_button(machine, 338., 586., 254., ("" if phone else "E   ") + Songs.difficulty(_easy), KEY_E)
	_button(machine, 640., 586., 284., ("" if phone else "Q   ") + confirm, KEY_Q)
	_button(machine, 942., 586., 254., "直接开演" if phone else "空格   直接开演", KEY_SPACE, true)
	return true
