extends SceneTree
## 手工册容量与旧档迁移验收。只在个人隔离副本和 APPDATA 内生成旧档、备份与日志。
const Craft := preload("res://snow_street/family_craft.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Mail := preload("res://snow_street/family_mail.gd")
const Menu := preload("res://snow_street/family_craft_menu.gd")
const Puzzle := preload("res://snow_street/family_puzzle.gd")
const PuzzleMenu := preload("res://snow_street/family_puzzle_menu.gd")
const Life := preload("res://snow_street/life_state.gd")
const MarketMenu := preload("res://snow_street/weekend_market_menu.gd")


class Quiet:
	func remember(_sim, _kind: String, _who: Array, _detail: String) -> void:
		pass


class Tale:
	func active() -> bool:
		return false


class IdleGames:
	func active() -> bool:
		return false


class Days:
	var diary := Diary.new()
	var craft := Craft.new()
	var puzzle := Puzzle.new()
	var mail := Mail.new()
	var games := IdleGames.new()
	var habits := Quiet.new()
	var bonds := Quiet.new()
	var tale := Tale.new()
	var purse := {"unlocked": true}
	var photos: Array = []
	var wave := 0


class Sim:
	const HEROES := Craft.Cast.HEROES
	var days := Days.new()
	var year := 2026
	var month := 12
	var date := 26
	var minutes := 750
	var selected := 0
	var people := [{"busy": ""}, {"busy": ""}, {"busy": "睡觉"}, {"busy": ""}, {"busy": ""}]
	var notes: Array = []
	var dirt := false

	func nearby(_a: int, b: int) -> bool:
		return b != 3

	func note(text: String) -> void:
		notes.append(text)

	func say(text: String) -> void:
		notes.append(text)


class Game extends Node3D:
	var sim := Sim.new()


class TestPanel:
	var game: Game
	var menu := Menu.new()
	var page := "手工台"
	var phone := false
	var regular := FontFile.new()
	var badge := Label.new()
	var scroll := ScrollContainer.new()
	var content := VBoxContainer.new()

	func _init(source: Game) -> void:
		game = source
		scroll.add_child(content)

	func dress_page(_tint: String) -> void:
		pass

	func bar(parent: Node) -> HBoxContainer:
		var line := HBoxContainer.new()
		parent.add_child(line)
		return line

	func label(parent: Node, text: String, _size: int, _color: String) -> Label:
		var line := Label.new()
		line.text = text
		parent.add_child(line)
		return line

	func button(parent: Node, text: String, fn: Callable, _active: bool, _size: int) -> Button:
		var button_node := Button.new()
		button_node.text = text
		button_node.pressed.connect(fn)
		parent.add_child(button_node)
		return button_node

	func rebuild() -> void:
		for child: Node in content.get_children():
			content.remove_child(child)
			child.queue_free()
		menu.page(self)

	func press(text: String) -> bool:
		for button_node: Button in content.find_children("*", "Button", true, false):
			if button_node.text == text and not button_node.disabled:
				button_node.pressed.emit()
				return true
		return false

	func has_button(text: String) -> bool:
		for button_node: Button in content.find_children("*", "Button", true, false):
			if button_node.text == text and not button_node.disabled:
				return true
		return false

	func has_text(part: String) -> bool:
		for label_node: Label in content.find_children("*", "Label", true, false):
			if part in label_node.text:
				return true
		return false


class PuzzleDaily:
	var game_tab := ""


class PuzzleNavPanel:
	var game: Game
	var page := "生活"
	var rebuilt := 0
	var notices: Array = []
	var daily := PuzzleDaily.new()

	func _init(source: Game) -> void:
		game = source

	func show_page(where: String) -> void:
		page = where

	func notice(text: String) -> void:
		notices.append(text)

	func rebuild() -> void:
		rebuilt += 1


class CraftNav:
	var calls := 0
	var last_page := ""

	func prepare_for_market(ui) -> void:
		calls += 1
		last_page = ui.page


class MarketUI:
	var content := VBoxContainer.new()
	var phone := false
	var page := "周末集市"
	var shown: Array = []
	var craft_menu := CraftNav.new()

	func label(parent: Node, text: String, _size: int, _color: String) -> Label:
		var line := Label.new()
		line.text = text
		parent.add_child(line)
		return line

	func button(parent: Node, text: String, fn: Callable, _primary: bool) -> Button:
		var node := Button.new()
		node.text = text
		node.pressed.connect(fn)
		parent.add_child(node)
		return node

	func show_page(where: String) -> void:
		page = where
		shown.append(where)


var checks := 0
var errors := 0
var original_path := ""
var backup_path := ""
var migrated_path := ""
var puzzle_life_path := ""
var puzzle_continued_path := ""


func check(ok: bool, label: String, detail: Variant = null) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ", label, "" if detail == null else " " + str(detail))


func write_variant(path: String, value: Variant) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(value, true)
	file.close()
	return true


func read_variant(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var value: Variant = file.get_var(true)
	file.close()
	return value


func legacy_full() -> Dictionary:
	var entries: Array = []
	for id in Craft.MAX_WORKS:
		var design := {
			"title": "旧作", "kind": 0, "paper": 0, "frame": 0, "photo": "",
			"marks": [{"motif": 0, "ink": id % Craft.INKS.size(), "size": 1, "turn": 0,
				"points": [Vector2i(40 + id % 360, 30 + (id * 7) % 240)]}],
		}
		var history: Array = [[Craft.MADE, 0, -1, 20261225]]
		var owner := 0
		var state := Craft.HOME
		var slot := -1
		if id == 0:
			history.append([Craft.GIFT, 0, 1, 20261226])
			owner = 1
		elif id == 1:
			history.append([Craft.SHELF, 0, 0, 20261225])
			state = Craft.SHELF
			slot = 0
		elif id == 2:
			history.append([Craft.MARKET, 0, -1, 20261226])
			state = Craft.MARKET
		entries.append({"id": id, "design": design, "owner": owner, "state": state, "slot": slot, "history": history})
	return {"version": 1, "draft": Craft.blank(), "entries": entries}


func restore_wire(source: Dictionary) -> Craft:
	var book := Craft.new()
	var wire: Variant = bytes_to_var(var_to_bytes(source))
	check(wire is Dictionary and book.restore(wire), "存读往返", [source.get("version"), source.get("next_id")])
	return book


func check_menu(source: Craft) -> void:
	var game := Game.new()
	game.sim.days.craft = source
	var ui := TestPanel.new(game)
	ui.menu.page(ui)
	ui.menu._go(2)
	check(ui.menu._selected == 96 and ui.has_text("新作 97号"), "作品册默认选到第 97 件",
			[ui.menu._selected, ui.menu._message, ui.menu._tab, source.entries.size()])
	check(ui.has_button("上一件") and ui.has_button("下一件") and ui.has_button("做成拼图"), "第 97 件菜单入口齐全",
			[ui.has_button("上一件"), ui.has_button("下一件"), ui.has_button("做成拼图")])
	check(ui.press("上一件") and ui.menu._selected == 95 and ui.has_text("旧作 96号"),
			"上一件按稳定编号回到 96 号")
	check(ui.press("下一件") and ui.menu._selected == 96 and ui.has_text("新作 97号"),
			"下一件回到新增的 97 号")
	ui.scroll.free()
	ui.badge.free()
	game.free()


func check_puzzle_menu(guard: Craft) -> void:
	# 用稀疏条目直接盯住稳定编号导航，避免数组下标与作品编号碰巧相等而漏测。
	var sparse := Craft.new()
	sparse.entries = [guard.entry(40).duplicate(true), guard.entry(10).duplicate(true),
			guard.entry(96).duplicate(true)]
	sparse.next_id = 97
	var game := Game.new()
	var host := Sim.new()
	host.days.craft = sparse
	host.days.photos = [{"id": "901", "label": "合影"}]
	game.sim = host
	var ui := PuzzleNavPanel.new(game)
	var nav := PuzzleMenu.new()
	nav.ui = ui
	nav.sim = host
	nav.puzzle = host.days.puzzle
	nav.from_work(ui, 96)
	check(nav.mode == "选画" and nav.work == 96 and ui.page == "家庭游戏"
			and ui.daily.game_tab == "家庭拼图", "拼图作品册入口按稳定编号选中 97 号")
	nav._turn(1)
	check(nav.work == 40, "97 号下一张按真实编号回绕到首件", nav.work)
	nav._turn(-1)
	check(nav.work == 96, "上一张按真实编号回到 97 号", nav.work)
	nav._art_source("雪景小画")
	check(nav.work == -1 and nav.photo == "", "雪景小画分支保持原样")
	nav._art_source("作品册")
	check(nav.work == 96, "作品册按真实末条编号选中 97 号", nav.work)
	nav._art_source("相册")
	check(nav.work == -1 and nav.photo == "901", "相册分支保持原样")
	nav._turn(1)
	check(nav.photo == "901", "相册单张翻页保持原样")
	game.free()


func market_tip(book: Craft, who: int, unlocked := true) -> Array:
	var sim := Sim.new()
	sim.selected = who
	sim.days.craft = book
	sim.days.purse["unlocked"] = unlocked
	var ui := MarketUI.new()
	var menu := MarketMenu.new()
	menu._ui = ui
	menu._sim = sim
	menu._stock_tip()
	var texts: Array = []
	for label_node: Label in ui.content.find_children("*", "Label", true, false):
		texts.append(label_node.text)
	var buttons: Array = []
	for button_node: Button in ui.content.find_children("*", "Button", true, false):
		buttons.append(button_node.text)
	return [ui, texts, buttons]


func tip_press(ui: MarketUI, caption: String) -> bool:
	for button_node: Button in ui.content.find_children("*", "Button", true, false):
		if button_node.text == caption:
			button_node.pressed.emit()
			return true
	return false


func check_market_entry(sold_snapshot: Dictionary, legacy: Dictionary) -> void:
	var blank_data := sold_snapshot.duplicate(true)
	blank_data.draft = Craft.blank()
	var sold_blank := restore_wire(blank_data)
	check(sold_blank.unsold_count() == 95 and sold_blank.for_market(2) == -1 and sold_blank.can_make(),
			"售后 96 条档案仍有余量")
	var tip := market_tip(sold_blank, 2)
	var ui: MarketUI = tip[0]
	var texts: Array = tip[1]
	var buttons: Array = tip[2]
	check("还没备货。画一笔或盖个章" in "\n".join(texts) and "去手工台画张明信片" in buttons
			and not ("看看家庭厨房" in buttons), "售后空草稿给出再去做手工的入口", buttons)
	check(tip_press(ui, "去手工台画张明信片") and ui.craft_menu.calls == 1 and ui.shown.is_empty(),
			"售后手工入口进入手工台")
	ui.content.free()

	var sold_draft := restore_wire(sold_snapshot)
	tip = market_tip(sold_draft, 2)
	ui = tip[0]
	texts = tip[1]
	buttons = tip[2]
	check("还没备货。画一笔或盖个章" in "\n".join(texts) and "接着做手上的作品" in buttons,
			"售后保留草稿仍在市集接手", buttons)
	check(tip_press(ui, "接着做手上的作品") and ui.craft_menu.calls == 1 and ui.shown.is_empty(),
			"售后草稿入口进入手工台")
	ui.content.free()

	check(sold_draft.for_market(0) == 95, "售后仍有当前收藏可交摊")
	tip = market_tip(sold_draft, 0)
	ui = tip[0]
	buttons = tip[2]
	check("从作品册挑一件" in buttons and not ("去手工台画张明信片" in buttons),
			"售后作品册备货分支保持原样", buttons)
	check(tip_press(ui, "从作品册挑一件") and ui.craft_menu.calls == 1,
			"作品册备货入口仍进手工台")
	ui.content.free()

	var full := Craft.new()
	check(full.restore(legacy), "重读未售出的旧满载档用于市集满册分支")
	check(full.unsold_count() == 96 and not full.can_make() and full.for_market(2) == -1,
			"96 件全未售出确实满册")
	tip = market_tip(full, 2)
	ui = tip[0]
	texts = tip[1]
	buttons = tip[2]
	check("还没备货。可以做份家常菜" in "\n".join(texts) and "看看家庭厨房" in buttons
			and not ("去手工台画张明信片" in buttons) and not ("接着做手上的作品" in buttons),
			"真正满册仍保留厨房备选", buttons)
	check(tip_press(ui, "看看家庭厨房") and ui.shown == ["家庭厨房"] and ui.craft_menu.calls == 0,
			"满册厨房备选入口保持原样")
	ui.content.free()

	tip = market_tip(sold_blank, 2, false)
	ui = tip[0]
	buttons = tip[2]
	check("看看家庭厨房" in buttons and not ("去手工台画张明信片" in buttons),
			"未解锁钱包时仍走厨房备选", buttons)
	check(tip_press(ui, "看看家庭厨房") and ui.shown == ["家庭厨房"] and ui.craft_menu.calls == 0,
			"未解锁钱包入口保持原样")
	ui.content.free()


func check_archive_limit() -> void:
	var entries: Array = []
	for id in Craft.MAX_ARCHIVE:
		var design := {
			"title": "边界旧作", "kind": 0, "paper": 0, "frame": 0, "photo": "",
			"marks": [{"motif": 0, "ink": id % Craft.INKS.size(), "size": 1, "turn": 0,
				"points": [Vector2i(24 + id % 400, 24 + (id * 5) % 250)]}],
		}
		var history: Array = [[Craft.MADE, 0, -1, 20261225]]
		var owner := 0
		var state := Craft.HOME
		if id >= Craft.MAX_WORKS - 1:
			history.append([Craft.MARKET, 0, -1, 20261225])
			history.append([Craft.SOLD, 0, -1, 0])
			owner = -1
			state = Craft.SOLD
		entries.append({"id": id, "design": design, "owner": owner, "state": state,
				"slot": -1, "history": history})
	var boundary := Craft.new()
	check(boundary.restore({"version": Craft.VERSION, "next_id": Craft.MAX_ARCHIVE,
			"draft": Craft.blank(), "entries": entries}), "4096 条归档边界档可读", boundary.error)
	check(boundary.entries.size() == Craft.MAX_ARCHIVE and boundary.next_id == Craft.MAX_ARCHIVE
			and boundary.unsold_count() == 95 and not boundary.can_make(),
			"仅剩 95 件未售出但编号用尽仍不能做新作",
			[boundary.entries.size(), boundary.next_id, boundary.unsold_count(), boundary.can_make()])
	var sim := Sim.new()
	sim.days.craft = boundary
	check(boundary.set_option("title", "边界新作") and boundary.stamp(0, Vector2i(70, 70), 0),
			"预写编号用尽时的草稿")
	var before := boundary.save()
	var refused := boundary.finish(sim)
	check(refused == -1 and boundary.error == "留给新作品的编号已经用完了。",
			"归档编号上限拒绝新作", [refused, boundary.error])
	check(boundary.save() == before, "归档编号上限拒绝不改条目、计数或草稿")


func check_full_archive(guard: Craft, folder: String) -> void:
	var district: Node = load("res://snow_street/district.scn").instantiate()
	var paths: Array = district.get_meta("paths")
	district.free()
	var whole := Life.new(paths)
	whole.days.craft = guard
	whole.days.tale.key = "end"
	whole.days.purse.unlock()
	whole.date = 26
	whole.minutes = 12.0 * 60.0
	whole.selected = 0
	whole.actor().zone = 1
	whole.actor().p = Vector2(5.6, 5.2)
	check(whole.nav.allows(1, whole.actor().p), "整档试验角色位置可走")
	var pz := whole.days.puzzle
	check(pz.start(whole, 6, 0, "", false, 96), "97 号作品可摊开六块拼图", pz.message)
	check(pz.board.get("work", -1) == 96 and pz.title(whole) == "新作 97号"
			and pz.board.pieces.size() == 6, "97 号拼图指向实际作品题签",
			[pz.board.get("work", -1), pz.title(whole)])
	check(pz.swap(whole, 0, 1) and pz.board.moves == 1 and pz.board.who == [0] and not pz.solved(),
			"97 号留下未完成半盘")
	var half := pz.save()
	puzzle_life_path = folder.path_join("puzzle97_life.cfg")
	var whole_snapshot := whole.snapshot()
	check(whole_snapshot.save(puzzle_life_path) == OK, "97 号半盘写入隔离整档", puzzle_life_path)
	var disk := ConfigFile.new()
	check(disk.load(puzzle_life_path) == OK, "97 号半盘整档可从磁盘读回")
	var reread := Life.new(paths)
	check(reread.read_config(disk), "97 号半盘另实例重读整档成功")
	var reread_pz := reread.days.puzzle
	check(reread_pz.save() == half and reread_pz.board.get("work", -1) == 96
			and reread_pz.title(reread) == "新作 97号" and reread_pz.board.moves == 1
			and reread_pz.board.who == [0] and reread_pz.board.pieces == half.board.pieces,
			"重读后 97 号半盘、题签与进度一致")
	var kept_craft := reread.days.craft
	check(kept_craft.save() == guard.save() and kept_craft.next_id == 97
			and kept_craft.entries.size() == 97 and kept_craft.displayed(0) == 1,
			"整档保留 97 件作品与旧展架")
	check(kept_craft.entry(10).state == Craft.SOLD and kept_craft.entry(10).owner == -1
			and kept_craft.entry(10).history == guard.entry(10).history
			and kept_craft.entry(96).state == Craft.HOME and kept_craft.entry(96).owner == 1
			and kept_craft.entry(96).history == guard.entry(96).history,
			"整档保留售出历史、97 号归属与赠送流水")
	var pieces_before: Array = reread_pz.board.pieces.duplicate()
	check(reread_pz.swap(reread, 2, 3) and reread_pz.board.moves == 2
			and reread_pz.board.who == [0] and not reread_pz.solved()
			and reread_pz.board.pieces != pieces_before and reread_pz.title(reread) == "新作 97号",
			"另实例重读后可继续拼 97 号")
	var continued := reread_pz.save()
	puzzle_continued_path = folder.path_join("puzzle97_continued.cfg")
	var continued_snapshot := reread.snapshot()
	check(continued_snapshot.save(puzzle_continued_path) == OK, "续拼后的整档再次落盘")
	var disk2 := ConfigFile.new()
	check(disk2.load(puzzle_continued_path) == OK, "续拼整档可读")
	var third := Life.new(paths)
	check(third.read_config(disk2) and third.days.puzzle.save() == continued
			and third.days.puzzle.board.work == 96 and third.days.puzzle.board.moves == 2
			and third.days.puzzle.title(third) == "新作 97号"
			and third.days.craft.entry(96).owner == 1 and third.days.craft.entry(10).state == Craft.SOLD,
			"续拼后的 97 号整档再次重读一致")

	var probe := Puzzle.new()
	var max_board := half.duplicate(true)
	max_board.board.work = Craft.MAX_ARCHIVE - 1
	check(probe.restore(max_board) and probe.board.work == 4095 and probe.save() == max_board,
			"拼图格式接受归档末号 4095")
	var over_board := half.duplicate(true)
	over_board.board.work = Craft.MAX_ARCHIVE
	var invalid := not probe.restore(over_board)
	for bad_work: Variant in [-1, "96"]:
		var bad_board := half.duplicate(true)
		bad_board.board.work = bad_work
		invalid = invalid and not probe.restore(bad_board)
	check(invalid and probe.board.work == 4095 and probe.save() == max_board,
			"拼图格式拒绝越界编号且不污染原盘")

	var forged := whole.snapshot()
	var poisoned: Dictionary = forged.get_value("life", "days")
	poisoned = poisoned.duplicate(true)
	poisoned.puzzle.board.work = 97
	forged.set_value("life", "days", poisoned)
	var target := Life.new(paths)
	target.days.tale.key = "end"
	target.days.purse.unlock()
	target.date = 27
	target.minutes = 13.0 * 60.0
	var target_before := target.snapshot().encode_to_text()
	check(not target.read_config(forged), "整档拒绝指向不存在 97 号作品的拼图引用")
	check(target.snapshot().encode_to_text() == target_before and target.days.puzzle.board.is_empty()
			and target.days.craft.entries.is_empty() and target.date == 27 and target.minutes == 780.0,
			"坏拼图引用被整档拒绝后目标状态不部分覆盖")


func _initialize() -> void:
	var data := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var base := ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "--isolated" not in OS.get_cmdline_user_args() or not data.begins_with(base):
		printerr("仅允许在独立工程 builds/verify 下无头、静音、隔离运行")
		quit(2)
		return
	print("ENV ", Engine.get_version_info().string, " ", DisplayServer.get_name(), " ", AudioServer.get_driver_name(),
			" user=", OS.get_user_data_dir())
	var folder := ProjectSettings.globalize_path("user://").path_join("craft_capacity")
	check(DirAccess.make_dir_recursive_absolute(folder) == OK, "隔离目录可写", folder)
	original_path = folder.path_join("legacy96_v1.sav")
	backup_path = folder.path_join("legacy96_v1.backup.sav")
	migrated_path = folder.path_join("migrated97_v2.sav")

	var legacy := legacy_full()
	check(legacy.size() == 3 and legacy.version == 1 and legacy.entries.size() == 96, "生成旧满载 v1 样本")
	check(legacy.entries.front().id == 0 and legacy.entries.back().id == 95, "旧样本编号 0–95")
	check(write_variant(original_path, legacy), "写旧满载原样本", original_path)
	var original_digest := FileAccess.get_sha256(original_path)
	check(write_variant(backup_path, legacy) and FileAccess.get_sha256(backup_path) == original_digest,
			"旧满载备份字节一致", backup_path)

	var from_backup: Variant = read_variant(backup_path)
	check(from_backup is Dictionary and from_backup == legacy, "从备份取回旧档")
	var book := Craft.new()
	check(book.restore(from_backup), "旧满载 v1 迁移", book.error)
	var migrated := book.save()
	check(migrated.version == Craft.VERSION and migrated.next_id == 96 and migrated.entries.size() == 96,
			"迁成 v2 且编号计数为 96", [migrated.version, migrated.next_id, migrated.entries.size()])
	check(migrated.entries == legacy.entries, "旧 96 件设计、归属、展架与流水原样保留")
	check(write_variant(migrated_path, migrated), "落盘迁移结果", migrated_path)
	var before_migration: Variant = read_variant(migrated_path)
	check(before_migration is Dictionary, "迁后存档可读")
	book = restore_wire(before_migration)
	check(book.save() == migrated, "迁后存读完全一致")
	check(FileAccess.get_sha256(original_path) == original_digest
			and FileAccess.get_sha256(backup_path) == original_digest, "迁移未改旧满载原件与备份")

	check(book.unsold_count() == 96 and not book.can_make(), "96 件未售出占满容量")
	check(book.displayed(0) == 1 and book.displayed(1) == -1 and book.displayed(2) == -1, "旧档展架仍指 1 号")
	check(book.market_items().size() == 1 and book.market_items()[0].id == 2, "旧档寄卖仍指 2 号")
	check(Craft.notes(book.entry(0), 20261227) == [1], "旧档赠送流水可作留言")
	var made_line := {"time": 600, "kind": "手工", "who": [0], "detail": "做了「旧作 1号」。"}
	var old_gift_line := {"time": 601, "kind": "手工", "who": [0, 1], "detail": book.gift_text(0, 1)}
	var old_letter := {"id": 1, "date": 20261226, "type": "buddy", "sender": 1, "owner": 0,
			"detail": book.gift_text(0, 1), "opened": true, "reply": -1, "favourite": false}
	check(book.diary_note(made_line, 20261225, 20261227) == Vector2i(0, -1), "旧日记制作链接 1 号")
	check(book.diary_note(old_gift_line, 20261226, 20261227) == Vector2i(0, 1), "旧日记赠送链接 1 号")
	check(book.letter_note(old_letter, 20261227) == Vector2i(0, 1), "旧伙伴信链接 1 号")
	var all_old := book.directory(Craft.ShelfView.ALL, 0, 20261227)
	var owned_old := book.directory(Craft.ShelfView.OWNED, 0, 20261227)
	var letters_old := book.directory(Craft.ShelfView.LETTERS, 0, 20261227)
	check(all_old.size() == 96 and all_old.front() == 95 and all_old.back() == 0, "旧目录倒序稳定编号")
	check(owned_old.size() == 95 and owned_old.front() == 95 and not owned_old.has(0)
			and owned_old.has(1) and owned_old.has(2), "旧持有筛选按归属")
	check(letters_old == [0], "旧留言筛选按赠送日期和编号")

	var sim := Sim.new()
	sim.days.craft = book
	check(book.set_option("title", "新作") and book.stamp(0, Vector2i(80, 80), 0), "预写第 97 件草稿")
	var full_before := book.save()
	check(book.finish(sim) == -1 and book.error == "手工册放满了。", "满 96 件仍拒第 97 件", book.error)
	check(book.save() == full_before, "满册拒绝不改条目、编号或草稿")
	check(not book.sell(10, 1) and book.entry(10).state == Craft.HOME, "未寄卖不能售出")
	check(book.consign(sim, 10) and book.entry(10).state == Craft.MARKET, "旧 10 号交寄卖")
	check(book.sell(10, 1) and book.entry(10).state == Craft.SOLD and book.entry(10).owner == -1,
			"售出旧 10 号")
	var sold_event: Array = book.entry(10).history.back()
	check(sold_event == [Craft.SOLD, 0, -1, 0] and book.entry(10).slot == -1, "售出流水与归属正确")
	var sold_snapshot := book.save()
	check(not book.sell(10, 1) and book.save() == sold_snapshot, "不可重复售出")
	check(book.unsold_count() == 95 and book.can_make() and book.next_id == 96 and book.entries.size() == 96,
			"售出 1 件释放容量但保留旧号")
	check(book.label(10) == "旧作 11号" and book.entry(95).id == 95 and book.entry(11).id == 11,
			"售出后旧编号不位移")
	for id in 96:
		if id == 10:
			continue
		if book.entries[id] != legacy.entries[id]:
			check(false, "未涉及旧作保持原样", id)
			break
	check(true, "其余 95 件旧作未变")

	var after_sale := restore_wire(sold_snapshot)
	check(after_sale.save() == sold_snapshot and after_sale.entry(10).state == Craft.SOLD
			and after_sale.entry(10).owner == -1 and after_sale.next_id == 96,
			"售出与已释放容量存读")
	check(FileAccess.get_sha256(original_path) == original_digest
			and FileAccess.get_sha256(backup_path) == original_digest, "售出后旧满载原件与备份未改写")
	book = after_sale
	sim.days.craft = book
	var new_id := book.finish(sim)
	check(new_id == 96 and book.error == "", "售出后可做第 97 件且编号 96", [new_id, book.error])
	check(book.entries.size() == 97 and book.next_id == 97 and book.entries.back().id == 96,
			"第 97 件追加，不覆盖旧条目")
	check(book.unsold_count() == 96 and not book.can_make(), "第 97 件后容量再次占满")
	check(book.draft == Craft.blank(), "成功制作清空草稿")
	check(book.label(96) == "新作 97号" and book.label(95) == "旧作 96号" and book.label(10) == "旧作 11号",
			"新作品显示 97 号且旧题签不变")
	var new_work := book.entry(96)
	check(new_work.id == 96 and new_work.owner == 0 and new_work.state == Craft.HOME
			and new_work.history == [[Craft.MADE, 0, -1, 20261226]], "新作品独立编号、归属与制作流水")
	var all_new := book.directory(Craft.ShelfView.ALL, 0, 20261227)
	var owned_new := book.directory(Craft.ShelfView.OWNED, 0, 20261227)
	check(all_new.size() == 97 and all_new.front() == 96 and all_new.back() == 0, "新目录首项为 96")
	check(owned_new.size() == 95 and owned_new.front() == 96 and owned_new.has(95)
			and not owned_new.has(10) and not owned_new.has(0), "新持有筛选不把售出 10 号算入")
	check(book.for_market(0) == 96 and book.for_market(1) == 0, "备货翻页返回稳定作品编号")

	check(not book.display(sim, 96, 0) and book.displayed(0) == 1, "旧展架 0 号位不可占")
	check(book.display(sim, 96, 1) and book.displayed(0) == 1 and book.displayed(1) == 96
			and book.displayed(2) == -1, "新 96 号可陈列在第 2 格")
	var shelf_snapshot := book.save()
	var shelf_copy := restore_wire(shelf_snapshot)
	check(shelf_copy.save() == shelf_snapshot and shelf_copy.displayed(0) == 1
			and shelf_copy.displayed(1) == 96 and shelf_copy.entry(96).slot == 1, "新旧展架引用存读")
	book = shelf_copy
	sim.days.craft = book
	check(book.take_back(sim, 96) and book.displayed(1) == -1 and book.displayed(0) == 1,
			"只收回新 96 号，旧展架仍在")
	check(book.gift(sim, 96, 1) and book.entry(96).owner == 1 and book.entry(96).state == Craft.HOME,
			"新 96 号转赠 Bobo，只改归属")
	var gift_event: Array = book.entry(96).history.back()
	check(gift_event == [Craft.GIFT, 0, 1, 20261226] and book.unsold_count() == 96 and not book.can_make(),
			"赠送不复制作品也不释放容量")
	var gift_text := book.gift_text(96, 1)
	check(book.for_market(0) == 95 and book.for_market(1) == 96, "赠送后按新归属重找备货编号")
	check(sim.days.diary.pages[20261226].lines.any(func(line: Dictionary): return line.detail == gift_text),
			"赠送写入家庭日记原文")
	check(sim.days.mail.letters.size() == 1 and sim.days.mail.letters[0].type == "buddy"
			and sim.days.mail.letters[0].detail == gift_text, "赠送生成伙伴回信")
	check(Craft.notes(book.entry(96), 20261226).is_empty(), "赠送当日不提前出现留言")

	check(book.set_option("title", "停笔") and book.stamp(0, Vector2i(90, 90), 1), "预写第 98 件草稿")
	var full97 := book.save()
	check(book.finish(sim) == -1 and book.error == "手工册放满了。" and book.save() == full97,
			"再做第 98 件被拒且无部分写入")
	check(FileAccess.get_sha256(original_path) == original_digest
			and FileAccess.get_sha256(backup_path) == original_digest, "制作与满册拒绝后旧档原件与备份未改写")
	sim.date = 27
	var reply_index: int = book.entry(96).history.size() - 1
	check(Craft.notes(book.entry(96), 20261227) == [reply_index], "次日新 96 号出现可翻留言")
	var row: Dictionary = sim.days.mail.letters[0]
	check(book.letter_note(row, 20261227) == Vector2i(-1, -1), "未拆伙伴信不提前链接")
	row.opened = true
	check(book.letter_note(row, 20261227) == Vector2i(96, reply_index), "回信按新编号 96 链回 97 号")
	var new_gift_line := {"time": 750, "kind": "手工", "who": [0, 1], "detail": gift_text}
	check(book.diary_note(new_gift_line, 20261226, 20261227) == Vector2i(96, reply_index),
			"新赠送日记链回 97 号留言")
	check(book.diary_note(new_gift_line, 20261226, 20261226) == Vector2i(96, -1),
			"当日日记仍可看正面原作")
	check(book.letter_note(old_letter, 20261227) == Vector2i(0, 1)
			and book.directory(Craft.ShelfView.LETTERS, 0, 20261227) == [96, 0],
			"新旧回信各自指向原编号")
	var before_reply := book.save()
	check(sim.days.mail.respond(sim, row.id, 0) and row.reply == 0, "实际回信写回原伙伴信")
	check(not sim.days.mail.respond(sim, row.id, 1) and book.save() == before_reply,
			"回信只写一次且不扰动手工册")

	var final_wire := restore_wire(book.save())
	check(final_wire.save() == book.save() and final_wire.entry(96).owner == 1
			and final_wire.entry(96).history.back() == gift_event and final_wire.next_id == 97,
			"最终 97 件与归属、回信引用存读一致")
	check(final_wire.letter_note(row, 20261227) == Vector2i(96, reply_index)
			and final_wire.diary_note(old_gift_line, 20261226, 20261227) == Vector2i(0, 1),
			"重读后新旧编号仍不错指")

	var guard := final_wire
	var guard_before := guard.save()
	var bad_cases := {}
	var v1_97 := guard_before.duplicate(true)
	v1_97.version = 1
	v1_97.erase("next_id")
	bad_cases["v1_超96"] = v1_97
	var missing_counter := guard_before.duplicate(true)
	missing_counter.erase("next_id")
	bad_cases["v2_缺计数"] = missing_counter
	var low_counter := guard_before.duplicate(true)
	low_counter.next_id = 96
	bad_cases["v2_计数落后"] = low_counter
	var high_counter := guard_before.duplicate(true)
	high_counter.next_id = 98
	bad_cases["v2_计数超前"] = high_counter
	var duplicate_id := guard_before.duplicate(true)
	duplicate_id.entries[96].id = 95
	bad_cases["重复编号"] = duplicate_id
	var swapped := guard_before.duplicate(true)
	var swap: Variant = swapped.entries[95]
	swapped.entries[95] = swapped.entries[96]
	swapped.entries[96] = swap
	bad_cases["乱序错指"] = swapped
	var extra_key := guard_before.duplicate(true)
	extra_key["extra"] = true
	bad_cases["多余字段"] = extra_key
	var bad_draft := guard_before.duplicate(true)
	bad_draft.draft.title = "两\n行"
	bad_cases["坏草稿"] = bad_draft
	var owner_drift := guard_before.duplicate(true)
	owner_drift.entries[96].owner = 0
	bad_cases["归属不符"] = owner_drift
	var slot_bad := guard_before.duplicate(true)
	slot_bad.entries[3].history.append([Craft.SHELF, 0, 0, 20261226])
	slot_bad.entries[3].state = Craft.SHELF
	slot_bad.entries[3].slot = 0
	bad_cases["展架重复"] = slot_bad
	var sold_owner := guard_before.duplicate(true)
	sold_owner.entries[10].owner = 0
	bad_cases["售出归属漂移"] = sold_owner
	for label: String in bad_cases:
		var rejected: bool = not guard.restore(bad_cases[label])
		check(rejected and guard.save() == guard_before, "坏档原子拒绝 " + label, guard.error)
	check(guard.restore(guard_before) and guard.save() == guard_before, "拒绝坏档后仍可正常重读")
	check(FileAccess.get_sha256(original_path) == original_digest
			and FileAccess.get_sha256(backup_path) == original_digest, "坏档拒绝后旧档原件与备份未改写")
	var fresh := Craft.new()
	check(fresh.restore({}) and fresh.entries.is_empty() and fresh.next_id == 0 and fresh.draft == Craft.blank(),
			"缺手工册旧档仍从空白开始")
	var legacy_empty := Craft.new()
	check(legacy_empty.restore({"version": 1, "draft": Craft.blank(), "entries": []})
			and legacy_empty.save().version == Craft.VERSION and legacy_empty.next_id == 0,
			"空 v1 存档也可迁移")
	check_menu(guard)
	check_puzzle_menu(guard)
	check_full_archive(guard, folder)
	check(FileAccess.get_sha256(original_path) == original_digest
			and FileAccess.get_sha256(backup_path) == original_digest, "整档存读与坏引用拒绝后旧档未改写")
	check_market_entry(sold_snapshot, legacy)
	check_archive_limit()

	var recovered: Variant = read_variant(backup_path)
	var restored_backup := Craft.new()
	check(recovered is Dictionary and restored_backup.restore(recovered)
			and restored_backup.save().next_id == 96 and restored_backup.entries.size() == 96,
			"满载旧档备份可再次恢复")
	check(FileAccess.get_sha256(original_path) == original_digest
			and FileAccess.get_sha256(backup_path) == original_digest, "收尾原件与备份仍与原始字节一致")
	print("FILES original=", original_path, " backup=", backup_path, " migrated=", migrated_path,
			" puzzle_life=", puzzle_life_path, " puzzle_continued=", puzzle_continued_path)
	print("SNOW_CRAFT_CAPACITY checks=", checks, " failed=", errors)
	quit(1 if errors else 0)
