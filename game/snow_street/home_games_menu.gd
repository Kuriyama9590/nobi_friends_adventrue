extends RefCounted
## 家庭游戏共用近身按钮。客厅保留原来的 F 读绘本，搭帐篷由玩家主动点击。
const Games = preload("res://snow_street/home_games.gd")
const Folio = preload("res://snow_street/journal_folio.gd")
const Warm = preload("res://snow_street/ui/warm_ui.gd")
const WarmIcon = preload("res://snow_street/ui/warm_icons.gd")
const TentMenu = preload("res://snow_street/home_tent_menu.gd")
var tent_menu := TentMenu.new()
var shortcut: Button
var _revision: int = -1
var _owner: int = -1
var _ui
var _ride := Games.Ride.NONE
var _page_ride := Games.Ride.NONE
var puzzles:=preload("res://snow_street/family_puzzle_menu.gd").new()


func _line(text: String, heading: bool = false) -> Label:
	var label: Label = _ui.label(_ui.content, text, 24 if heading else 19, "2A513B" if heading else "5A4334")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", Folio.Marker if heading else Folio.RoundFace)
	if heading:
		label.add_theme_stylebox_override("normal", Warm.make_box(Warm.PINE_SOFT, Color(0, 0, 0, 0), 18, 0, 52, 10))
		label.custom_minimum_size.y = 52 if not _ui.phone else 60
		WarmIcon.attach_overlay(label, "tent" if _ui.daily.game_tab == "帐篷" else "heart", 40.0 if not _ui.phone else 44.0, 8.0, Warm.APRICOT).position = Vector2(8, 8)
		var wi := label.get_child(label.get_child_count() - 1) as Control
		wi.anchor_top = 0.0
		wi.anchor_bottom = 0.0
		wi.offset_left = 8.0
		wi.offset_right = 48.0 if not _ui.phone else 52.0
		wi.offset_top = 6.0
		wi.offset_bottom = 46.0 if not _ui.phone else 50.0
	return label


func _button(parent: Control, text: String, action: Callable, main: bool = false) -> void:
	var button: Button = _ui.button(parent, text, action, main)
	Warm.dress_button(button, "primary" if main else Warm.infer_kind(text, false), 25 if _ui.phone else 20, 68 if _ui.phone else 50, _ui.phone)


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


func _use_train(ui, action: Games.Ride) -> bool:
	var game = ui.game
	if game.eve.active or game.tale.visible() or game.snapping or game.art.moments.petting or game.contact.rubbing:
		return false
	if not game.sim.days.games.ride(game.sim, action):
		return false
	if action == Games.Ride.START and ui.phone:
		ui.touch.first.disabled = true
	if ui.page != "":
		ui.show_page("")
	ui.notice("呜——小火车出发啦！" if action == Games.Ride.START else "去二楼游戏室，到轨道旁点「发车」。")
	return true


func _train_page(ui, games: Games) -> void:
	var sim = ui.game.sim
	_line("二楼游戏室", true)
	if sim.bag.quantity(sim.selected, Games.TOY) > 0:
		_line("把木质小火车托在手心，和轨道上的车一起跑吧。")
	else:
		_line("家里的小火车随时能开。咔嗒玩具屋还卖能拿在手里的木质小火车。")
	_line("走到轨道旁发车。小火车在另一头停一会儿，再开回你身边。")
	_page_ride = games.ride_action(sim, false)
	match _page_ride:
		Games.Ride.WALK:
			_button(ui.content, "去二楼游戏室", _use_train.bind(ui, _page_ride), true)
		Games.Ride.START:
			_button(ui.content, "小火车发车", _use_train.bind(ui, _page_ride), true)
		_:
			_line("圣诞午饭后，等手头的事做完再来开车吧。")


func _more(ui, label: Label) -> void:
	var sim = ui.game.sim
	var games: Games = sim.days.games
	if games.active() and games.session.ready:
		label.text = games.clue(sim, true)


func page(ui) -> void:
	_ui = ui
	var sim = ui.game.sim
	var games: Games = sim.days.games
	_owner = games.get_instance_id()
	_revision = games.revision
	if not games.active():
		ui.daily._start(ui)
		if not games.tent.active() or ui.daily.game_tab!=Games.Tent.TAB:
			ui.daily._tabs("game_tab", ["躲猫猫", "家庭拼图", "小火车", Games.Tent.TAB])
		if ui.daily.game_tab==Games.Tent.TAB:
			tent_menu.page(self)
			return
		if ui.daily.game_tab == "家庭拼图":
			puzzles.page(ui)
			return
		if ui.daily.game_tab == "小火车":
			_train_page(ui, games)
			return
	_line("在家躲猫猫", true)
	if not games.active():
		_line("你来找，另外四只藏在一楼和二楼。走近后" + ("点「找人」。" if ui.phone else "按 F，或点「找人」。"))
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
		var clue := _line(games.clue(sim))
		if games.session.ready:
			_button(ui.content, "再给个提示", _more.bind(ui, clue))
			var row: HBoxContainer = ui.bar(ui.content)
			for who: int in games.session.order:
				var text: String = sim.HEROES[who] if who in games.session.found else "？"
				var name: Label = ui.label(row, text, 16, "285844")
				name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_line("从楼梯换层，走近后再找。换人或离开屋子会结束这一轮。")
		_button(ui.content, "继续找", ui.show_page.bind(""), true)
		_button(ui.content, "结束这轮", _stop)
	if not games.message.is_empty():
		_line("藏好了！走近可疑的地方，再点「找人」。" if ui.phone and games.message == Games.READY_MESSAGE else games.message)


func local(ui) -> bool:
	var sim = ui.game.sim
	var games: Games = sim.days.games
	if ui.page != "" or ui.game.eve.active or ui.game.tale.visible() or ui.game.snapping:
		return false
	if not games.active():
		if games.tent.active():
			TentMenu.open(ui)
			return true
		return games.ride_action(sim, true) == Games.Ride.START and _use_train(ui, Games.Ride.START)
	if not games.discover(sim):
		return false
	ui.notice(games.message)
	return true


func _open(ui) -> void:
	if ui.page != "":
		return
	if _ride != Games.Ride.NONE:
		if ui.game.sim.days.games.ride_action(ui.game.sim, true) == _ride:
			_use_train(ui, _ride)
		return
	if TentMenu.local(ui.game):
		TentMenu.open(ui)
		return
	if not local(ui):
		ui.show_page(Games.PAGE)


func hud(ui) -> void:
	var game = ui.game
	var sim = game.sim
	var games: Games = sim.days.games
	if TentMenu.opened(game) and (tent_menu.owner!=games.tent.get_instance_id() or tent_menu.revision!=games.tent.revision):
		ui.rebuild()
	if ui.page == Games.PAGE and (_owner != games.get_instance_id() or _revision != games.revision \
			or (not games.active() and ui.daily.game_tab == "小火车" and _page_ride != games.ride_action(sim, false))):
		ui.rebuild()
	if not is_instance_valid(shortcut):
		shortcut = ui.button(ui, "", _open.bind(ui), true, 16)
		shortcut.name = "HomeGames"
		shortcut.hide()
	if shortcut != null:
		Warm.dress_button(shortcut, "hud", 23 if ui.phone else 19, 58 if ui.phone else 42, ui.phone)
	# 轨道旁的发车键优先于周期邀请。发车后保留按钮位置，避免连按打开生活页。
	var driving: bool = sim.actor().busy == Games.TRAIN and Games.train_driver(sim) == sim.selected
	if ui.phone:
		ui.touch.first.disabled = driving
		if driving:
			ui.touch.first.text = "行驶中"
	if ui.phone and ui.invite_button.visible and not ui.fold_goal.visible and games.ride_action(sim, true) == Games.Ride.START:
		ui.invite_button.hide()
	var show: bool = ui.visible and ui.page == "" and not ui.expanded \
			and not ui.invite_button.visible and not game.tale.visible() and not game.eve.active \
			and not game.snapping and not game.confirming_save() and not game.fitting.active \
			and not game.arcade.active and not game.workshop.active and not game.outing.active \
			and not game.yard.active and not game.art.moments.petting and not game.contact.rubbing \
			and sim.actor().zone in [0, 1, 2, Games.TOY_SHOP] and sim.story <= 0. and not sim.meeting and sim.days.night.active < 0
	_ride = Games.Ride.NONE
	if not show:
		shortcut.hide()
		return
	var text: String
	var tip: String
	var action := ""
	var running := false
	if games.active():
		if sim.actor().zone not in [1, 2]:
			shortcut.hide()
			return
		if games.target(sim) >= 0:
			action = "找人"
		else:
			text = "线索 · %d / 4" % games.session.found.size() if games.session.ready else "正在藏好"
		tip = games.clue(sim)
	elif TentMenu.local(game):
		text = "帐篷" if games.tent.built() else "搭帐篷"
		tip = "客厅 · 家庭游戏"
	elif driving:
		var phase := Games.train_progress(sim.actor())
		text = "小火车 · 出发"
		if phase >= Games.PARKED:
			text = "小火车 · 到家啦"
		elif phase >= Games.STOP_END:
			text = "小火车 · 返程"
		elif phase >= Games.STOP_BEGIN:
			var friend := Games.train_friend(sim, sim.selected)
			text = "%s：到站啦！" % sim.HEROES[friend] if friend >= 0 else "小火车 · 到站啦"
		running = true
	else:
		_ride = games.ride_action(sim, true)
		if _ride == Games.Ride.NONE:
			shortcut.hide()
			return
		if _ride == Games.Ride.START:
			action = "小火车发车"
		else:
			text = "小火车 · 去二楼游戏室"
			tip = "带上木质小火车，到家里的轨道旁发车。"
	if not action.is_empty():
		text = action if ui.phone else "F " + action
	shortcut.disabled = running
	shortcut.show()
	if text != shortcut.text:
		shortcut.text = text
		shortcut.reset_size()
	shortcut.tooltip_text = tip
	shortcut.position = ui.compact.position + Vector2(0., ui.compact.size.y + 9.)
	if not action.is_empty() and ui.phone:
		ui.touch.first.text = "发车" if _ride == Games.Ride.START else action
		ui.touch.first.show()
		ui.touch.place_actions(ui)
