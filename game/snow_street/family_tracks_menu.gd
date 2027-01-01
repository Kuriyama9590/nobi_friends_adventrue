extends RefCounted
## 纸签可随时收起，只有「结束寻找」才散场。沿用生活页触控、快门与返回。
const Diary = preload("res://snow_street/family_diary.gd")
const PHOTO_DAY := "family_tracks_photo_day"

static func _printed(sim) -> bool:
	return sim.done.get(PHOTO_DAY, 0) == Diary.day(sim)

static func _button(ui, tracks, text: String, action: String, id := -1, primary := false) -> void:
	var call := _act.bind(ui, tracks, tracks.serial, ui.sim.days.get_instance_id(), action, id)
	var b: Button = ui.button(ui.content, text, call, primary, 20)
	if ui.phone: b.custom_minimum_size.y = 72.

static func page(ui, tracks) -> void:
	var sim = ui.sim
	if not tracks.active():
		ui.header("一位伙伴先走，另一位跟着雪地上的脚印去找。猜错也没关系。")
		var why: String = tracks.blocked(sim)
		if why == "":
			ui.header("邀请一位空闲的独行伙伴。寻找期间暂缓其自由活动，另排行程时结束寻找。")
			_button(ui, tracks, "听听院门里的脚步声", "start", -1, true)
		else:
			ui.header(why)
			if "编队" in why: _button(ui, tracks, "看看编队", "team")
		_button(ui, tracks, "回到街上", "close")
		return
	var close: bool = tracks.can_confirm(sim)
	ui.header("追上啦，叫一声名字吧。" if close else "顺着雪地上的脚印走，猜错了也可以再找。")
	if tracks.message != "": ui.header(tracks.message)
	if close and tracks.guess == tracks.friend:
		_button(ui, tracks, "找到你啦", "found", -1, true)
		if _printed(sim):
			ui.header("今天的寻路合影已经收进相册啦。想再拍一张，可以用菜单里的拍照。")
		else:
			_button(ui, tracks, "找到啦，一起拍照", "photo")
			_button(ui, tracks, "收起纸签，调调镜头", "close")
	else:
		_button(ui, tracks, "继续跟脚印", "close", -1, true)
		_button(ui, tracks, "问问路", "ask")
		for i in sim.people.size():
			if i != tracks.finder: _button(ui, tracks, "是 " + sim.HEROES[i] + " 吗？", "guess", i)
	_button(ui, tracks, "结束寻找", "stop")

static func _act(ui, tracks, serial: int, days_id: int, action: String, id: int) -> void:
	var sim = ui.sim
	var game = ui.game
	var partner: int = tracks.friend
	var leader: int = tracks.finder
	var path_taken: Array[Transform3D] = []
	if ui.page != tracks.TITLE or serial != tracks.serial or sim.days.get_instance_id() != days_id: return
	if game.snapping or game.confirming_save() or game.managing_saves(): return
	match action:
		"start":
			if not tracks.start(sim):
				ui.rebuild()
				if tracks.blocked(sim) == "": ui.notice("这会儿过不去，先在院门外等一等吧。")
				return
		"close": pass
		"team":
			if not tracks.active(): ui.show_page("编队")
			return
		"stop": tracks.stop()
		"ask":
			tracks.ask(sim)
			ui.rebuild()
			return
		"guess":
			tracks.try_name(sim, id)
			ui.rebuild()
			return
		"found", "photo":
			if not tracks.can_confirm(sim) or tracks.guess != tracks.friend:
				ui.rebuild()
				return
			if action == "photo":
				if _printed(sim): return
				var pair: int = (1 << tracks.finder) | (1 << tracks.friend)
				if DisplayServer.get_name() == "headless":
					ui.notice("无头测试不能拍照，可以直接相认。")
					return
				if (game.photo_subjects() & pair) != pair:
					ui.show_page("")
					ui.notice("让两张脸都露出来，再回来合影吧。")
					return
			if action == "found": path_taken.assign(tracks._landings)
			if not tracks.confirm(sim): return
		_: return
	ui.show_page("")
	if action == "found" and game.art is Node:
		# 用已有的举爪招呼。两人共享一次回应，任一人走动或打开菜单就自然收手。
		tracks.greet_pair(game, partner, leader, path_taken)
	if action == "photo":
		# 快门失败仍可重试。只给同一个家庭实际收进相册的新照片记当天标记。
		var before: String = "" if sim.days.photos.is_empty() else sim.days.photos[0].id
		var today := Diary.day(sim)
		await game.take_photo()
		if sim.days.get_instance_id() == days_id and not sim.days.photos.is_empty() and sim.days.photos[0].id != before:
			sim.done[PHOTO_DAY] = today
