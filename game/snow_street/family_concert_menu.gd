extends RefCounted
## 主菜单持有一个实例。page(ui) 挂到生活页，active() 时暂停生活推进和环境乐。
## 切页/切档可先 leave()，后台与返回键可 pause()。不接管队伍、机台或相册。
const Concert = preload("res://snow_street/family_concert.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const Portraits = preload("res://snow_street/friend_habits_menu.gd")
const Icon = preload("res://snow_street/daily_icons.gd")
const TITLE := "《木勺和锅盖》"
const SEATS := [.12, .43, .70, .88]
const PASS_TIME := .55
const RESPONSE_TIME := .38
var performance := preload("res://snow_street/family_concert_stage.gd").new()

# 只借合做案板的空木勺。以勺头为轴把柄递给对面，不引入厨房的触控和配方状态。
class Spoon extends "res://snow_street/kitchen_mat.gd":
	func _draw() -> void:
		_ladle(pivot_offset, false)

class Sheet extends VBoxContainer:
	signal frame(delta: float)
	signal interrupted

	func _process(delta: float) -> void:
		frame.emit(delta)

	func _notification(what: int) -> void:
		if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
			interrupted.emit()

var _ui
var _sheet: Sheet
var _page := ""
var _concert: Concert
var _player := -1
var _picks: Array = []
var _owns := false
var _epoch := 0
var _track: AudioStreamPlayer
var _strike: AudioStreamPlayer
var _latency := 0.
var _ended := false
var _pad: Button
var _pause_button: Button
var _resume_button: Button
var _meter: ProgressBar
var _turn: Label
var _reply: Label
var _band: Control
var _faces: Array[TextureRect] = []
var _names: Array[Label] = []
var _notes: Array[Icon] = []
var _cheers: Array[Icon] = []
var _drum: Icon
var _pot: Icon
var _spoon: Spoon
var _reduced := false
var _strikes: Array[float] = []
var _intro_notes: Array[float] = []
var _listeners: Array = []


func page(ui) -> void:
	leave()
	_ui = ui
	_page = ui.page
	_player = ui.game.sim.selected
	_concert = ui.game.sim.days.games.concert
	_picks = []
	_sheet = Sheet.new()
	_sheet.name = "FamilyConcert"
	_sheet.add_theme_constant_override("separation", 9)
	ui.content.add_child(_sheet)
	_sheet.frame.connect(_frame)
	_sheet.interrupted.connect(pause)
	_sheet.tree_exiting.connect(_unmount.bind(_sheet), CONNECT_ONE_SHOT)
	_track = AudioStreamPlayer.new()
	_strike = AudioStreamPlayer.new()
	_sheet.add_child(_track)
	_sheet.add_child(_strike)
	_track.volume_db = -5.
	_track.process_priority = _sheet.process_priority - 1
	_track.finished.connect(_on_end.bind(_track))
	_strike.volume_db = -9.
	_lobby()


func _unmount(sheet: Sheet) -> void:
	if _sheet == sheet:
		leave()


func _live() -> bool:
	return is_instance_valid(_sheet) and _sheet.is_inside_tree() and is_instance_valid(_ui) \
			and _ui.page == _page and _ui.game.sim == _ui.sim and _ui.sim.selected == _player \
			and _ui.sim.days.games.concert == _concert


func active() -> bool:
	return _owns and _concert.running and _live()


func _stop() -> void:
	performance.finish()
	if _owns:
		_concert.stop()
		_owns = false
	if is_instance_valid(_track):
		_track.stop()
		_strike.stop()
		_track.stream = null
		_strike.stream = null


func leave() -> void:
	_stop()
	_epoch += 1
	if is_instance_valid(_sheet):
		_sheet.set_process(false)
		_sheet.hide()
	_sheet = null
	_ui = null
	_concert = null


func _clear() -> void:
	_epoch += 1
	_faces.clear()
	_names.clear()
	_notes.clear()
	_cheers.clear()
	for node in _sheet.get_children():
		if node is Control:
			_sheet.remove_child(node)
			node.queue_free()
	var scroll = _ui.content.get_parent()
	if scroll is ScrollContainer:
		scroll.scroll_vertical = 0


func _line(words: String, heading := false) -> Label:
	var l: Label = _ui.label(_sheet, words, 21 if heading else 17, "255c49" if heading else "704530")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", Folio.Marker if heading else Folio.RoundFace)
	return l


func _button(parent: Control, words: String, key: String, main := false) -> Button:
	var b: Button = _ui.button(parent, words, _act.bind(_epoch, key), main)
	Folio.dress(b, main, _ui.phone, 18)
	return b


func _lobby(message := "") -> void:
	_clear()
	_sheet.add_theme_constant_override("separation", 9)
	var sim = _ui.sim
	_line(TITLE + "  ·  小家音乐会", true)
	_line(message if message != "" else "按顺序点两位伙伴领奏，再点头像可以换人。")
	var row: HBoxContainer = _ui.bar(_sheet)
	for who in 5:
		if who == _player:
			continue
		var number := _picks.find(who)
		var name: String = (["一 · ", "二 · "][number] if number >= 0 else "") + sim.HEROES[who]
		Portraits.portrait(_ui, row, who, name, _act.bind(_epoch, "pick", who), number >= 0)
	_line("各领奏四小节，最后一起敲。两段各跟上一拍，演完留节目单。")
	var actions: HBoxContainer = _ui.bar(_sheet)
	_button(actions, "先排练", "practice").disabled = _picks.size() != 2
	_button(actions, "开演 · 40 秒", "play", true).disabled = _picks.size() != 2
	var last := _concert.program
	if not last.is_empty():
		_line("第 %d 场节目单  ·  %s 跟拍" % [last.shows, sim.HEROES[last.player]], true)
		_line("%s 敲木勺 %d/8  →  %s 敲锅盖 %d/8  ·  合奏 %d/12" % [
				sim.HEROES[last.leads[0]], last.hits[0], sim.HEROES[last.leads[1]], last.hits[1], last.hits[2]])
		_button(_sheet, "回到屋里拍合照", "photo", true)
	_button(_sheet, "离开", "exit")


func _act(epoch: int, key: String, who := -1) -> void:
	if epoch != _epoch or not _live():
		return
	match key:
		"pick":
			if who in _picks:
				_picks.erase(who)
			elif _picks.size() < 2:
				_picks.append(who)
			else:
				_picks[1] = who
			_lobby()
		"practice", "play", "restart":
			_start(_concert.practice if key == "restart" else key == "practice")
		"pause":
			pause()
		"resume":
			if active() and _concert.paused and _concert.current(_ui.sim):
				_concert.paused = false
				_track.stream_paused = false
				_stage()
		"exit", "photo":
			var ui = _ui
			var last := _concert.program
			leave()
			ui.show_page("")
			if key == "photo" and not last.is_empty():
				var framed: int = ui.game.photo_subjects()
				var mask: int = (1 << last.player) | (1 << last.leads[0]) | (1 << last.leads[1])
				if (framed & mask) == mask:
					ui.game.take_photo()
				else:
					ui.notice("把领奏的两位和跟拍的伙伴都框进来，再点菜单里的拍照。")


func _start(rehearsal: bool) -> void:
	_stop()
	var game = _ui.game
	var reason := Concert.available(game.sim)
	if not reason.is_empty():
		_lobby(reason)
		return
	# 双鼓预听可能正在写同一份合成缓存，不并行写入。
	if game.arcade.active or game.arcade.worker.is_alive() or game.eve.active or game.snapping:
		_lobby("等这一段结束再来敲吧。")
		return
	if not _concert.begin(game.sim, _picks, rehearsal):
		_lobby("请先选两位不同的伙伴。")
		return
	_owns = true
	game.music.silence()
	_ended = false
	if game.music.enabled:
		var tune := Concert.Drum.new()
		tune.start(1, false, Concert.PIECE)
		_track.stream = tune.track
		_latency = AudioServer.get_output_latency() + clampi(game.sim.arcade.get("delay", 0), -200, 200) * .001
		_track.stream_paused = false
		_track.play()
	_stage()


func pause() -> void:
	if not active() or _concert.paused:
		return
	_concert.paused = true
	_track.stream_paused = true
	_strike.stop()
	# 系统暂停通知会遍历整棵子树，此时不能拆建 Sheet 的子节点。
	# 立即冻结拍点，原地换键，回前台后仍需玩家点继续。
	_pad.disabled = true
	_pause_button.hide()
	_resume_button.show()
	_paint()


func _stage() -> void:
	_clear()
	_sheet.add_theme_constant_override("separation", 5)
	_reduced = "motion_off" in _ui and _ui.motion_off
	var sim = _ui.sim
	_line(TITLE + ("  ·  排练" if _concert.practice else "  ·  演出"), true)
	_listeners = []
	for who in 5:
		if who != _player and who not in _picks:
			_listeners.append(who)
	performance.begin(_ui.game, _picks + _listeners)
	_turn = _line("", true)
	_seating(sim)
	_meter = ProgressBar.new()
	_meter.show_percentage = false
	_meter.max_value = 1.
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.custom_minimum_size.y = 26 if _ui.phone else 20
	# 只留鼓在细线上报拍。没有会越积越长的得分色块。
	var line := StyleBoxLine.new()
	line.color = Color("abcbba")
	line.thickness = 2
	_meter.add_theme_stylebox_override("background", line)
	_meter.add_theme_stylebox_override("fill", StyleBoxEmpty.new())
	_sheet.add_child(_meter)
	_drum = Icon.new()
	_drum.attach(_meter, "鼓", 26. if _ui.phone else 20., 0.)
	_pad = _button(_sheet, "跟拍", "beat", true)
	_pad.custom_minimum_size.y = 104 if _ui.phone else 78
	_pad.mouse_filter = Control.MOUSE_FILTER_STOP
	_pad.gui_input.connect(_input.bind(_epoch))
	_pad.disabled = _concert.paused
	_reply = _line("")
	var actions: HBoxContainer = _ui.bar(_sheet)
	_pause_button = _button(actions, "暂停", "pause")
	_resume_button = _button(actions, "继续", "resume", true)
	_resume_button.hide()
	_button(actions, "重来", "restart")
	_button(actions, "离开", "exit")
	_paint()


# 开演后不再沿用选人按钮。名字在上沿，下面的合奏和拍条连成一幅，原拍区不动。
func _seating(sim) -> void:
	var seats := Control.new()
	seats.custom_minimum_size.y = 150 if _ui.phone else 112
	seats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(seats)
	_band = Control.new()
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seats.add_child(_band)
	_band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band.offset_top = 30. if _ui.phone else 22.
	var group := _picks + _listeners
	for i in 4:
		var who: int = group[i]
		var caption: Label = _ui.label(seats, sim.HEROES[who], 16, "255c49" if i < 2 else "704530")
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 19 if _ui.phone else 14)
		caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		caption.anchor_left = SEATS[i]
		caption.anchor_right = SEATS[i]
		caption.offset_left = -48.
		caption.offset_right = 48.
		_names.append(caption)
		var badge := AtlasTexture.new()
		badge.atlas = Portraits.Faces
		badge.region = Rect2(who * 192, 0, 192, 192)
		badge.filter_clip = true
		var face := TextureRect.new()
		face.texture = badge
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_band.add_child(face)
		face.size = Vector2.ONE * (82. if i < 2 else 62.) * (1. if _ui.phone else .75)
		face.pivot_offset = face.size * .5
		_faces.append(face)
		var sign := Icon.new()
		var unit := 1. if _ui.phone else .75
		if i < 2:
			sign.attach(_band, "音乐", 28. * unit, 0.)
			_notes.append(sign)
		else:
			# 肩边跟出领奏的同款音符。蓝笑脸缩在下方，整组只随观众显隐。
			sign.attach(_band, "说话", 22. * unit, 0.)
			var response := Icon.new()
			response.attach(sign, "音乐", 38. * unit, 0.)
			response.name = "EchoNote"
			response.position = sign.pivot_offset - response.pivot_offset + Vector2(-4., -35.) * unit
			_cheers.append(sign)
	var echo := Icon.new()
	echo.attach(_band, "音乐", 21. if _ui.phone else 16., 0.)
	_notes.append(echo)
	_pot = Icon.new()
	_pot.attach(_band, "家庭厨房", 56. if _ui.phone else 42., 0.)
	_spoon = Spoon.new()
	_spoon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spoon.size = Vector2(72., 48.)
	_spoon.pivot_offset = Vector2(16., 30.)
	_band.add_child(_spoon)
	# 听原谱的两声部，连敲和切分也跟着落勺。前奏留给举勺，玩家判定仍由 Concert 管。
	_strikes.clear()
	_intro_notes.clear()
	var bars := Concert.Songs.bars(Concert.PIECE)
	for bar in bars.size():
		if bar < Concert.Audio.INTRO_BARS:
			for event: Array in bars[bar][1]:
				_intro_notes.append(bar * Concert.Audio.BAR + event[0] * Concert.Audio.BEAT / 4.)
		for voice in [2, 3]:
			var rhythm: String = bars[bar][voice].replace(" ", "")
			for slot in rhythm.length():
				if rhythm[slot] != ".":
					_strikes.append(bar * Concert.Audio.BAR + slot * Concert.Audio.BEAT / 4.)
	_strikes.sort()


func _pose(item: Control, x: float, y: float, angle: float, zoom: float) -> void:
	item.anchor_left = x
	item.anchor_right = x
	item.anchor_top = y
	item.anchor_bottom = y
	item.position = _band.size * Vector2(x, y) - item.pivot_offset
	item.rotation_degrees = angle
	item.scale = Vector2.ONE * zoom


func _pulse(t: float, beats: Array[float]) -> float:
	var next := beats.bsearch(t)
	var since := t - beats[next - 1] if next else INF
	var until := beats[next] - t if next < beats.size() else INF
	return 1. - minf(smoothstep(.045, .20, since), smoothstep(0., .08, until))


func _play_phrase(t: float, turn: int, clap: bool) -> void:
	var passing := turn == 1 and t < Concert.Audio.RESPONSE_START
	var transfer := smoothstep(Concert.Audio.RESPONSE_START - PASS_TIME, Concert.Audio.RESPONSE_START, t)
	var strike := _pulse(t, _strikes)
	if t < Concert.Audio.INTRO_END:
		strike = maxf(strike, _pulse(t, _intro_notes))
	performance.paint(transfer, strike, t - _concert.applause if clap else -1., _reduced, turn == 2)
	if _reduced:
		transfer = 1. if turn > 0 else 0.
		strike = 1. if t >= Concert.Audio.INTRO_END else 0.
	# 左右手都在原座位内侧。勺头落在同一只锅的盖上，柄从左爪转向右爪。
	var unit := 1. if _ui.phone else .75
	var seat := lerpf(SEATS[0], SEATS[1], transfer)
	var reach := lerpf(72., -72., transfer) * unit
	var lift := 1. - strike
	var arc := sin(PI * transfer)
	var angle := lerpf(-128. - 42. * lift, 42. * lift, transfer)
	# 和头像共用锚点，首次排版或暂停中变更画幅也能对齐。
	_pose(_pot, seat, (90. - 6. * arc) / 120., 0., 1.)
	_pose(_spoon, seat, (69. - 25. * lift * (1. - arc)) / 120., angle, .76 * unit)
	_pot.position.x += reach
	_spoon.position.x += reach
	# 只跟命中时钟一起落座，谱面上的切分、连敲不能替玩家触发回应。
	var hop := 0.
	if clap and not _reduced:
		hop = 1. - smoothstep(.08, RESPONSE_TIME, t - _concert.applause)
	# 两位观众都坐在右侧。随勺柄交接收回侧倾，休止时仍朝向领奏席。
	var listening := lerpf(-12., -5., transfer)
	for i in 4:
		var on: bool = (i == turn or turn == 2) if i < 2 else clap
		var face := _faces[i]
		face.modulate = Color.WHITE if on else Color("fff0db")
		if i < 2:
			var lean := 10. if passing else (lerpf(-7., 12., strike) if on else 0.)
			_pose(face, SEATS[i], .45 + .07 * strike if on else .51,
					lean if i == 0 else -lean, 1. if on or passing else .80)
			var note := _notes[i]
			note.visible = on or passing
			if passing:
				_pose(note, .21 if i == 0 else .34, .15, -10., .65 if i == 0 else 1.)
			else:
				_pose(note, SEATS[i] + .1, .16, -8., 1.1 if strike > .8 else .8)
		else:
			var zoom := 1.05 + .10 * hop if clap else 1.
			_pose(face, SEATS[i], .66 - .19 * hop, listening - 8. * hop, zoom)
			_cheers[i - 2].visible = clap
			_pose(_cheers[i - 2], SEATS[i] + .083, .61 - .11 * hop, 0., 1.)
	_notes[2].visible = turn != 2
	# 前奏按旋律示范，跟拍仍从原曲的第一个鼓点开始。
	var echo := 0. if _reduced else strike
	if not _reduced and t < Concert.Audio.INTRO_END:
		echo = _pulse(t, _intro_notes)
	_pose(_notes[2], .275 if passing or turn == 0 else .59, .14 - .015 * echo, 8., 1. + .1 * echo)
	var position := _meter.value
	if _reduced:
		position = 1. if _concert.target() - t <= Concert.WINDOW else 0.
	_drum.position.x = maxf(0., _meter.size.x - _drum.size.x - 8.) * position + 4.


func _input(event: InputEvent, epoch: int) -> void:
	if epoch != _epoch or not active() or _concert.paused or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			return
	elif event is InputEventMouseButton:
		if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
			return
	else:
		return
	_pad.accept_event()
	if _concert.tap(_ui.sim, _time(0.)):
		if _ui.game.eve.audio:
			_strike.stream = Concert.Audio.strike(_concert.clock >= Concert.Audio.RESPONSE_START)
			_strike.play()
		_paint()


func _time(delta: float) -> float:
	if _track.stream == null:
		return _concert.clock + delta
	if _ended:
		return _concert.end_time()
	# 校准只修正拍点。尾声由音轨自然结束信号封口，主动 stop 不会补完。
	var heard := _track.get_playback_position() + AudioServer.get_time_since_last_mix() - _latency
	return maxf(_concert.clock, minf(heard, Concert.Audio.DURATION - .001))


func _on_end(source: AudioStreamPlayer) -> void:
	if source == _track and active() and not _concert.paused:
		_ended = true


func _frame(delta: float) -> void:
	if not _live():
		leave()
		return
	if not _owns:
		return
	if not _sheet.is_visible_in_tree() or not _concert.current(_ui.sim):
		_stop()
		_lobby("合奏先停在这里，等大家再聚。")
		return
	if _concert.paused:
		return
	if _track.stream != null and not _track.playing and not _ended:
		_stop()
		_lobby("曲子停下来了，可以重新开始。")
		return
	_concert.advance(_ui.sim, _time(delta))
	if not _concert.running:
		_stop()
		_lobby(_concert.reply)
		return
	_paint()


func _paint() -> void:
	var t := _concert.clock
	var remaining := _concert.target() - t
	var done := _concert.cursor >= _concert.total()
	var turn := 0 if t < Concert.Audio.RESPONSE_START - PASS_TIME else (1 if t < Concert.Audio.TUTTI_START - PASS_TIME else 2)
	var live := not _concert.paused
	var clap := live and t - _concert.applause < RESPONSE_TIME
	var lead: String = ["%s 领奏 · 木勺" % _names[0].text, "%s 接手 · 锅盖" % _names[1].text, "大家一起敲"][turn]
	_turn.text = "%s    %d / %d" % [lead, _concert.hits[turn], [8, 8, 12][turn]]
	_meter.value = 1. - clampf(remaining / (Concert.Audio.BAR * .5), 0., 1.) if not done else 1.
	_play_phrase(t, turn, clap)
	_pad.text = "暂停中" if not live else ("听尾声" if done else ("敲！" if remaining <= Concert.WINDOW else "等小鼓到右边"))
	if t < Concert.Audio.INTRO_END - Concert.Audio.BAR * .5 and live:
		_pad.text = "预备  %d" % ceili(remaining / Concert.Audio.BEAT)
	_reply.text = _concert.reply
	if _concert.cursor == 0:
		_reply.text = "小鼓到右边，点绿色拍区。"
	if clap:
		_reply.text = "%s 和 %s 跟着你拍手！" % [_names[2].text, _names[3].text]
