extends SceneTree
## 切片次序、同种怪味的旧手记与换档回调、跨日和换人推荐。仅在隔离目录写合成档。
const Sim = preload("res://snow_street/life_state.gd")
const Book = preload("res://snow_street/kitchen_book.gd")
const Menu = preload("res://snow_street/kitchen_menu.gd")
const Finds = preload("res://snow_street/kitchen_finds.gd")
const R = Book.Recipes
const Diary = Book.Diary

var checks := 0
var failed := 0
const SAVE_PATH := "user://kitchen_collections.cfg"

class UiStub:
	var game: Dictionary = {}
	var content: Control = Control.new()
	var phone := false
	func rebuild() -> void: pass
	func render() -> void: pass

func check(ok: bool, title: String, detail = null) -> bool:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", title, "" if detail == null else " | " + str(detail))
	else:
		print("PASS ", title)
	return ok

func home() -> Sim:
	var sim := Sim.new([])
	sim.year = 2026
	sim.month = 12
	sim.date = 27
	sim.minutes = 13 * 60
	for i in 5:
		var actor: Dictionary = sim.people[i]
		sim.clear(i)
		actor.zone = 1
		actor.p = Vector2(14.55, 2.05) + Vector2(i * .31, 0)
		actor.stair = -1.
		actor.busy = ""
	return sim

func make_plan(dish: String) -> Dictionary:
	var plan: Dictionary = R.recipe(dish)
	check(R.valid(plan) and R.resolve(plan).dish == dish, "配方有效 " + dish, plan)
	return plan

func slice_case() -> int:
	var sim := home()
	var book: Book = sim.days.kitchen
	var plan := make_plan("基础蛋糕胚")
	check(sim.bag.receive_parcel(R.needs(plan)), "蛋糕备料入隔离包")
	var id: int = book.cook(sim, plan)
	if not check(id >= 0, "真实烤出蛋糕", book.error): return 1
	check(book.cut(id) and book.left(id) == 5, "真实切开且有五片")
	var choices: Array = [
		{"id": id, "slot": 0, "piece": 3},
		{"id": id, "slot": 2, "piece": 1},
	]
	check(book.pack_meal(sim, choices, 0, "竹编盒"), "给自己选定 3 号与 1 号装盒", book.error)
	check(book.entries[id].slice_order == [3, 1, 0, 2, 4], "切块次序记录选定片", book.entries[id].slice_order)
	check(book.box_pieces(0, "竹编盒") == {0: 3, 2: 1}, "盒位对应实际切块", book.box_pieces(0, "竹编盒"))
	check(book.left(id) == 3 and book.plate_pieces(id) == [0, 2, 4], "盘面只余未装片", book.plate_pieces(id))
	check(book.packs.size() == 2 and int(book.packs[0].slot) == 0 and int(book.packs[1].slot) == 2, "装盒顺序独立于格位")

	var days_snapshot: Dictionary = sim.days.save()
	check(sim.save_at(SAVE_PATH), "写入隔离完整存档 " + SAVE_PATH)
	var serialized: Dictionary = str_to_var(var_to_str(book.save()))
	var restored: Book = Book.new()
	check(restored.restore(serialized), "账本序列化读回")
	check(restored.entries[id].slice_order == [3, 1, 0, 2, 4], "读回保留切块次序", restored.entries[id].slice_order)
	check(restored.box_pieces(0, "竹编盒") == {0: 3, 2: 1}, "读回盒位仍对应实际切块")
	sim = home()
	if not check(sim.read_at(SAVE_PATH), "另一实例从完整存档读回"): return 1
	book = sim.days.kitchen
	check(sim.days.save() == days_snapshot, "完整档恢复厨房与饭盒状态")

	check(book.reclaim(sim, 0), "先取回较早装入的 0 格")
	check(book.box_pieces(0, "竹编盒") == {2: 1}, "取回后另一格仍指 1 号片", book.box_pieces(0, "竹编盒"))
	check(book.plate_pieces(id) == [3, 0, 2, 4], "取回 3 号回到盘前", book.plate_pieces(id))
	check(book.left(id) == 4, "取回不消耗份数")
	check(book.reclaim(sim, 0), "再取回剩余 2 格")
	check(book.left(id) == 5 and book.packs.is_empty(), "两片全部还原")
	check(book.entries[id].slice_order == [1, 3, 0, 2, 4], "旧档兼容层仍保留完整次序", book.entries[id].slice_order)
	var after_reclaim: Dictionary = str_to_var(var_to_str(book.save()))
	var reclaim_restored: Book = Book.new()
	check(reclaim_restored.restore(after_reclaim), "取回后账本再次存读")
	check(reclaim_restored.packs.is_empty() and reclaim_restored.left(id) == 5, "取回状态读回不重复扣片")
	check(reclaim_restored.entries[id].slice_order == [1, 3, 0, 2, 4], "取回状态读回保留切片次序")
	return 0

func curio_case() -> int:
	var sim := home()
	var book: Book = sim.days.kitchen
	var dark_plan: Dictionary = R.plan("煎炒", {"鲜鱼": 1, "草莓": 1})
	check(R.valid(dark_plan) and R.resolve(dark_plan).dish == R.DARK, "黑暗配方有效", dark_plan)
	check(sim.bag.receive_parcel(R.needs(dark_plan)), "第一锅备料")
	var old_id: int = book.cook(sim, dark_plan)
	if not check(old_id >= 0, "第一锅黑暗料理入账", book.error): return 1
	var old_kind: String = R.resolve(book.entries[old_id].plan).mishap
	check(sim.bag.receive_parcel(R.needs(dark_plan)), "第二锅备料")
	var new_id: int = book.cook(sim, dark_plan)
	if not check(new_id >= 0, "第二锅黑暗料理入账", book.error): return 1
	check(R.resolve(book.entries[new_id].plan).mishap == old_kind, "两锅同种怪味", old_kind)
	var picked: Dictionary = Finds.curios(book)
	check(picked.size() == 1 and int(picked[old_kind]) == new_id, "无画片时选最近一锅", picked)
	check(book.photograph(old_id), "旧锅收藏画片")
	picked = Finds.curios(book)
	check(int(picked[old_kind]) == old_id, "旧画片优先于新锅", picked)
	check(book.photograph(new_id), "新锅收藏画片")
	picked = Finds.curios(book)
	check(int(picked[old_kind]) == new_id, "都收画片时仍选最近一锅", picked)

	var saved: Dictionary = str_to_var(var_to_str(book.save()))
	var restored: Book = Book.new()
	check(restored.restore(saved), "怪味账本读回")
	picked = Finds.curios(restored)
	check(int(picked[old_kind]) == new_id, "读回后同种多锅仍指向新画片", picked)

	var ui := UiStub.new()
	ui.game = {"sim": sim}
	var menu := Menu.new()
	menu._bind(ui)
	menu.screen = "怪味画册"
	var entry: Dictionary = sim.days.kitchen.entries[new_id]
	var callable: Callable = menu._open_curio.bind(sim.days.kitchen, entry, new_id)
	callable.call()
	check(menu.selected == new_id, "旧手记打开对应那锅", menu.selected)
	menu.screen = "怪味画册"
	menu.selected = -1
	var fresh: Book = Book.new()
	check(fresh.restore(saved), "换到另一份有同号条目的档")
	sim.days.kitchen = fresh
	callable.call()
	check(menu.screen == "怪味画册" and menu.selected == -1, "换档后旧手记不打开新档", menu.selected)
	sim.days.kitchen = book
	menu.screen = "怪味画册"
	menu.selected = -1
	var after: Dictionary = str_to_var(var_to_str(book.save()))
	check(book.restore(after), "原账本重载")
	callable.call()
	check(menu.screen == "怪味画册" and menu.selected == -1, "同号条目重载后旧引用不误开", menu.selected)
	menu._open_curio(book, book.entries[old_id], old_id)
	check(menu.screen == "出锅" and menu.selected == old_id, "当前页新回调仍能打开指定的旧锅")
	ui.content.free()
	return 0

func reset_inventory(sim: Sim, person_zero: Dictionary, person_one: Dictionary) -> void:
	var data: Dictionary = sim.bag.dump()
	data.money = 150
	var boxes: Array = []
	for i in 8:
		if i == 0:
			boxes.append(person_zero.duplicate(true))
		elif i == 1:
			boxes.append(person_one.duplicate(true))
		else:
			boxes.append({})
	data.boxes = boxes
	data.erase("harvest")
	data.erase("cooler")
	check(sim.bag.restore(data), "重置隔离背包")

func recommendation_case() -> int:
	var sim := home()
	sim.days.tale.key = "end"
	sim.days.kitchen.restore({})
	reset_inventory(sim, {"胡萝卜": 2, "牛奶": 1, "鸡蛋": 1}, {"鸡蛋": 1})
	var ui := UiStub.new()
	ui.game = {"sim": sim}
	var menu := Menu.new()
	menu._bind(ui)
	menu.screen = "首页"
	menu.drawer = ""
	menu.pending = false
	menu._paper_day = Diary.day(sim)
	var card_day1_a := {}
	var card_day1_b := {}
	sim.date = 27
	var day1_a: String = menu._recommend(card_day1_a)
	var day1_b: String = menu._recommend(card_day1_b)
	check(day1_a == "胡萝卜浓汤", "27 日按 Nobi 库存推荐", day1_a)
	check(day1_a == day1_b and card_day1_a == card_day1_b, "同日反复打开不换推荐", [day1_a, day1_b])
	check(menu.next_morning() == false, "同日不提示跨夜刷新")
	sim.date = 28
	var day2: String = menu._recommend({})
	var day2_again: String = menu._recommend({})
	check(day2 != "", "28 日仍有推荐", day2)
	check(day2 != day1_a, "跨天推荐确实变化", day1_a + " → " + day2)
	check(day2 == day2_again, "新的一天重复打开不换推荐", [day2, day2_again])
	check(menu.next_morning(), "跨夜后提示刷新", menu.next_morning())
	menu._paper_day = Diary.day(sim)
	check(menu.next_morning() == false, "记录当日后刷新提示消失")
	sim.date = 27
	sim.select(1)
	var bobo_day: String = menu._recommend({})
	check(bobo_day == "煎蛋", "换人后按 Bobo 库存重算", bobo_day)
	sim.select(0)
	var nobi_day: String = menu._recommend({})
	check(nobi_day == "胡萝卜浓汤", "换回后按 Nobi 库存重算", nobi_day)
	ui.content.free()
	return 0

func _run() -> void:
	var slice_error := slice_case()
	var curio_error := curio_case()
	var recommend_error := recommendation_case()
	var probe_errors := slice_error + curio_error + recommend_error
	print("KITCHEN_COLLECTIONS checks=%d failures=%d" % [checks, failed + probe_errors])
	quit(int(failed + probe_errors > 0))

func _initialize() -> void:
	var user := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	var base := ProjectSettings.globalize_path("res://builds/verify/").replace("\\", "/").simplify_path().to_lower() + "/"
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "--isolated" not in OS.get_cmdline_user_args() or not user.begins_with(base):
		quit(2)
		return
	_run.call_deferred()
