extends RefCounted
## 一楼二楼共用的游戏页。F 只在有可发现的伙伴时接手，其他互动交还生活场景。
const Games = preload("res://snow_street/home_games.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
var shortcut: Button
var _revision: int = -1
var _owner: int = -1
var _ui
var puzzles:=preload("res://snow_street/family_puzzle_menu.gd").new()


func _line(text: String, heading: bool = false) -> void:
	var label: Label = _ui.label(_ui.content, text, 21 if heading else 17, "255c49" if heading else "6f4633")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", Folio.Marker if heading else Folio.RoundFace)


func _button(parent: Control, text: String, action: Callable, main: bool = false) -> void:
	var button: Button = _ui.button(parent, text, action, main)
	Folio.dress(button, main, _ui.phone, 17)


func _begin() -> void:
	var sim = _ui.game.sim
	var game = _ui.game
	if game.eve.active or game.tale.visible() or game.art.moments.petting or game.contact.rubbing:
		_ui.notice("等这一段结束再玩吧。")
		return
	if sim.days.games.start(sim):
		_ui.show_page("")
	else:
		_ui.rebuild()


func _stop() -> void:
	var sim = _ui.game.sim
	if sim.days.games.cancel(sim):
		_ui.show_page("")


func page(ui) -> void:
	_ui = ui
	var sim = ui.game.sim
	var games: Games = sim.days.games
	_owner = games.get_instance_id()
	_revision = games.revision
	if not games.active():
		ui.daily._start(ui)
		ui.daily._tabs("game_tab", ["躲猫猫", "家庭拼图"])
		if ui.daily.game_tab == "家庭拼图":
			puzzles.page(ui)
			return
	_line("在家躲猫猫", true)
	if not games.active():
		_line("你来找，另外四只藏在一楼和二楼。走近后按 F，或点「找人」。")
		if not sim.days.purse.unlocked or sim.days.tale.active():
			_line("圣诞午饭后再来玩吧。")
		else:
			_button(ui.content, "开始躲猫猫", _begin, true)
			if sim.people.any(func(person: Dictionary) -> bool: return person.zone not in [1, 2]):
				_line("先让五只都回到屋里。")
		if games.wins > 0:
			_line("找齐过 %d 次" % games.wins, true)
			_line(games.last)
			_button(ui.content, "翻翻家庭日记", ui.show_page.bind("家庭日记"))
	else:
		_line("已找到 %d / 4" % games.session.found.size(), true)
		_line(games.clue(sim))
		if games.session.ready:
			var row: HBoxContainer = ui.bar(ui.content)
			for who: int in games.session.order:
				var text: String = sim.HEROES[who] if who in games.session.found else "？"
				var name: Label = ui.label(row, text, 16, "285844")
				name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_line("从楼梯换层，走近后再找。离开屋子会结束这一轮。")
		_button(ui.content, "继续找", ui.show_page.bind(""), true)
		_button(ui.content, "结束这轮", _stop)
	if not games.message.is_empty():
		_line(games.message)


func local(ui) -> bool:
	var sim = ui.game.sim
	var games: Games = sim.days.games
	if not games.active() or ui.page != "" or ui.game.eve.active or ui.game.tale.visible() or ui.game.snapping:
		return false
	if not games.discover(sim):
		return false
	ui.notice(games.message)
	return true


func _open(ui) -> void:
	if ui.page != "":
		return
	if not local(ui):
		ui.show_page(Games.PAGE)


func hud(ui) -> void:
	var game = ui.game
	var sim = game.sim
	var games: Games = sim.days.games
	if ui.page == Games.PAGE and (_owner != games.get_instance_id() or _revision != games.revision):
		ui.rebuild()
	if not is_instance_valid(shortcut):
		shortcut = ui.button(ui, "", _open.bind(ui), true, 16)
		shortcut.name = "HomeGames"
		shortcut.hide()
	var show: bool = games.active() and ui.visible and ui.page == "" and not ui.expanded \
			and not ui.invite_button.visible and not game.tale.visible() and not game.eve.active \
			and not game.snapping and not game.confirming_save() and not game.fitting.active \
			and not game.arcade.active and not game.workshop.active and not game.outing.active \
			and not game.yard.active and not game.art.moments.petting and not game.contact.rubbing \
			and sim.actor().zone in [1, 2] and sim.story <= 0. and not sim.meeting and sim.days.night.active < 0
	shortcut.visible = show
	if not show:
		return
	var nearby: bool = games.target(sim) >= 0
	var text: String = "找人" if ui.phone else "F 找人"
	if not nearby:
		text = "躲猫猫 · %d / 4" % games.session.found.size() if games.session.ready else "正在藏好"
	if text != shortcut.text:
		shortcut.text = text
		shortcut.reset_size()
	shortcut.tooltip_text = games.clue(sim)
	shortcut.position = ui.compact.position + Vector2(0., ui.compact.size.y + 9.)
	if nearby and ui.phone:
		ui.touch.first.text = "找人"
		ui.touch.first.show()
		ui.touch.actions.reset_size()
		ui.touch.actions.position.x = ui.touch.right - ui.touch.actions.size.x
