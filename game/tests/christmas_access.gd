extends SceneTree

## 家园摆设通行检查的无窗口回归，覆盖 res://christmas/access.gd。
## 坐标同客厅：西北内墙角为原点，X 向东、Y 向南，单位米。玩家半径 0.24，入口在南墙向北约 0.5 米。
## 不读写任何存档，不打开窗口。在仓库根目录运行：
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/christmas_access.gd

const ACCESS_PATH := "res://christmas/access.gd"
const ENTER := Vector2(4, 5.5)
const BIG := Vector2(14, 10)
const BIG_ENTER := Vector2(7, 9.5)
const DEMO_BLOCKS := [Rect2(.50,.50,2.80,1.),Rect2(6.10,.32,1.4,1.40),Rect2(0,3.45,.70,1.80),Rect2(7.2,3.1,.8,2.15)]
const DEMO_SPOTS := [Vector2(1.88,1.95),Vector2(6.30,2.01),Vector2(1.1,4.5),Vector2(6.66,4.45),Vector2(4,3.85)]
const LIMIT_MS := 40.

var checks := 0
var failed := 0
var Access: Script
var access: RefCounted


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func run(solids: Array, goals: Array = [], size := Vector2(8, 6), entrance := ENTER) -> String:
	return access.validate(size, solids, goals, entrance)


func fine(tag: String, solids: Array, goals: Array = [], size := Vector2(8, 6), entrance := ENTER) -> void:
	var reason := run(solids, goals, size, entrance)
	check(reason == "", "%s：应可用，实际返回「%s」" % [tag, reason])


func blocked(tag: String, words: String, solids: Array, goals: Array = [], size := Vector2(8, 6), entrance := ENTER) -> void:
	var reason := run(solids, goals, size, entrance)
	check(reason != "" and reason.contains(words), "%s：应提示「%s」，实际返回「%s」" % [tag, words, reason])


func _initialize() -> void:
	if not ResourceLoader.exists(ACCESS_PATH):
		check(false, "缺少 %s，等待实现" % ACCESS_PATH)
		_finish()
		return
	Access = load(ACCESS_PATH)
	if Access == null or not Access.can_instantiate():
		check(false, "%s 无法加载或不可实例化" % ACCESS_PATH)
		_finish()
		return
	access = Access.new()
	_check_contract()
	_check_size()
	_check_walls()
	_check_entrance()
	_check_furniture()
	_check_goals()
	_check_float()
	_check_data()
	_check_speed()
	_finish()


func _finish() -> void:
	print("Christmas access: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func _check_contract() -> void:
	check(access is RefCounted, "access.gd 应为 RefCounted")
	check(access.has_method("validate"), "应有 validate 方法")
	var reason: String = run([])
	check(reason.is_empty(), "空房间返回空串，实际「%s」" % reason)
	var signatures := Access.get_script_method_list().filter(func(m): return m.name == "validate")
	check(signatures.size() == 1 and signatures[0].args.size() == 4, "validate 应只有一个，带 4 个参数")


func _small_row(count: int) -> Array:
	var many: Array = []
	for i in count:
		many.append(Rect2(.3 + .33 * i, .3, .2, .2))
	return many


func _check_size() -> void:
	fine("8×6 空房间", [])
	fine("14×10 空房间", [], [], BIG, BIG_ENTER)
	fine("9×7 空房间", [], [], Vector2(9, 7), Vector2(4.5, 6.5))
	fine("12×8.5 空房间", [], [], Vector2(12, 8.5), Vector2(6, 8))
	fine("尺寸带浮点误差", [], [], Vector2(8. + 1e-6, 6. + 1e-6))
	fine("现有客厅布局", DEMO_BLOCKS)
	fine("现有客厅布局和交互点", DEMO_BLOCKS, DEMO_SPOTS)
	blocked("宽 7.999", "宽", [], [], Vector2(7.999, 6))
	blocked("宽 14.001", "宽", [], [], Vector2(14.001, 6), Vector2(7, 5.5))
	blocked("深 5.999", "深", [], [], Vector2(8, 5.999))
	blocked("深 10.001", "深", [], [], Vector2(8, 10.001))
	blocked("41 件家具", "40", _small_row(41), [], BIG, BIG_ENTER)
	fine("40 件小家具", _small_row(40), [], BIG, BIG_ENTER)


func _check_walls() -> void:
	fine("四面贴墙", [Rect2(0, 0, 3, .6), Rect2(7.4, 0, .6, 4), Rect2(5.2, 5.5, 2.8, .5), Rect2(0, 2, .5, 3)])
	fine("贴墙带浮点误差", [Rect2(0, 0, 3, .6 + 1e-12), Rect2(7.4 - 1e-12, 0, .6 + 1e-12, 4),
		Rect2(5.2, 5.5 - 1e-12, 2.8, .5 + 1e-12), Rect2(-1e-12, 2, .5, 3)])
	fine("角落一件", [Rect2(0, 0, 1, 1)])
	fine("角落 L 形", [Rect2(0, 0, 2, .6), Rect2(0, .6, .6, 2)])
	fine("并排相接", [Rect2(0, 0, 1, .5), Rect2(1, 0, 1, .5)])
	fine("离墙 0.3 的小凹位", [Rect2(.3, .3, 1, 1)])
	fine("算出来的位置", [Rect2(.1 + .2, .1 + .2, 1.5, .7), Rect2(.3 + 1.5 + .5, .3, 1, 1)])
	fine("斜角错开 0.5", [Rect2(1, 1, 1, 1), Rect2(2.5, 2.5, 1, 1)])
	fine("大衣柜两侧被接住", [Rect2(2, 0, 1, .6), Rect2(1, 0, 1, .6), Rect2(3, 0, 1, .6)])
	fine("一面被挡一半", [Rect2(2, 2, 2, 1), Rect2(4.3, 2, .5, .5)])
	fine("一面整面被挡", [Rect2(2, 2, 2, 1), Rect2(4.3, 1.9, .5, 1.2)])
	fine("窄条家具也能走近", [Rect2(3, 3, 2, .05)])
	fine("零高的退化家具不崩溃", [Rect2(3, 3, 1, 0)])
	fine("零尺寸的点状家具不崩溃", [Rect2(3, 3, 0, 0)])
	fine("超出屋外的家具不崩溃", [Rect2(7.5, 2, 1, 1)])
	fine("大地毯四周留 0.5", [Rect2(.5, .5, 7, 4.5)])
	fine("大地毯三面留 0.5 以内、南面敞开", [Rect2(.4, .4, 7.2, 4)])


func _check_entrance() -> void:
	blocked("家具压在入口上", "入口", [Rect2(3.8, 5.3, .4, .4)])
	blocked("家具离入口 0.21", "入口", [Rect2(3, 5.71, 2, .29)])
	blocked("家具离入口恰好 0.24", "入口", [Rect2(3, 5.74, 2, .26)])
	blocked("家具离入口 0.24 加浮点误差", "入口", [Rect2(3, 5.74 + 1e-9, 2, .26)])
	fine("家具离入口 0.25", [Rect2(3, 5.75, 2, .25)])
	fine("侧面离入口 0.25", [Rect2(4.25, 5, .5, 1)])
	blocked("侧面离入口 0.23", "入口", [Rect2(4.23, 5, .5, 1)])
	blocked("入口在墙上", "入口", [], [], Vector2(8, 6), Vector2(4, 6))
	blocked("入口离南墙 0.1", "入口", [], [], Vector2(8, 6), Vector2(4, 5.9))
	fine("入口贴南墙 0.24", [], [], Vector2(8, 6), Vector2(4, 5.76))
	blocked("入口在屋外", "入口", [], [], Vector2(8, 6), Vector2(9, 5.5))
	fine("入口贴西墙 0.24", [], [], Vector2(8, 6), Vector2(.24, 5.5))
	var door_box := [Rect2(2.8, 4.2, 2.4, .3), Rect2(2.8, 4.5, .3, 1.5), Rect2(4.9, 4.5, .3, 1.5)]
	blocked("门口被围住时提示入口", "入口", door_box, [Vector2(1, 1)])
	fine("门口被围住但没有要走到的东西", door_box)
	var far_wall := [Rect2(0, 1.5, 8, .5)]
	blocked("远离门口的隔断提示落脚点", "落脚点", far_wall, [Vector2(4, 1)])
	check(not run(far_wall, [Vector2(4, 1)]).contains("围住"), "隔断不在门口时不应说入口被围住")


func _boxed_table() -> Array:
	return [Rect2(3.7, 2.7, .6, .6), Rect2(3.2, 2.2, 1.6, .4), Rect2(3.2, 3.4, 1.6, .4),
		Rect2(3.2, 2.6, .4, .8), Rect2(4.4, 2.6, .4, .8)]


func _flanked_table() -> Array:
	return [Rect2(3.7, 2.7, .6, .6), Rect2(3.2, 2.7, .4, .6), Rect2(4.4, 2.7, .4, .6), Rect2(3.2, 3.4, 1.6, .4)]


func _check_furniture() -> void:
	var boxed := _boxed_table()
	blocked("桌子四面被围", "第1件家具", boxed)
	blocked("被围的桌子排在最后", "第5件家具",
		[boxed[1], boxed[2], boxed[3], boxed[4], boxed[0]])
	fine("桌子北面敞开", [boxed[0], boxed[2], boxed[3], boxed[4]])
	var flanked := _flanked_table()
	fine("北面留 0.5 通道能走近", flanked + [Rect2(3.2, 1.8, 1.6, .4)])
	fine("北面留 0.49 通道能走近", flanked + [Rect2(3.2, 1.81, 1.6, .4)])
	blocked("北面只留 0.48 走不近", "第1件家具", flanked + [Rect2(3.2, 1.82, 1.6, .4)])
	blocked("北面只留 0.48 加浮点误差", "第1件家具", flanked + [Rect2(3.2, 1.82 + 1e-9, 1.6, .4)])
	blocked("北面留 0.3 走不近", "第1件家具", flanked + [Rect2(3.2, 2.0, 1.6, .4)])
	blocked("角落凳子被两面夹住", "第1件家具",
		[Rect2(0, 0, .5, .5), Rect2(0, .8, .8, .3), Rect2(.8, 0, .3, .8)])
	blocked("四面各留 0.3 走不近", "第1件家具", [Rect2(2, 2, 2, 1), Rect2(1.5, 1.4, 3, .3),
		Rect2(1.5, 3.3, 3, .3), Rect2(1.4, 1.7, .3, 1.6), Rect2(4.3, 1.7, .3, 1.6)])
	fine("四面各留 0.5 且角上有口能走近", [Rect2(2, 2, 2, 1), Rect2(1.5, 1.2, 3, .3),
		Rect2(1.5, 3.5, 3, .3), Rect2(1.2, 2.0, .3, 1), Rect2(4.5, 2.0, .3, 1)])


func _check_goals() -> void:
	fine("空房间一个落脚点", [], [Vector2(1, 1)])
	blocked("落脚点在家具里", "挡住", DEMO_BLOCKS, [Vector2(2, 1)])
	blocked("落脚点离墙 0.1", "落脚点", [], [Vector2(.1, 3)])
	fine("落脚点离墙 0.25", [], [Vector2(.25, 3)])
	var sealed := [Rect2(1, 1, 3, .3), Rect2(1, 1.3, .3, 2), Rect2(3.7, 1.3, .3, 2), Rect2(1, 3.3, 3, .3)]
	blocked("落脚点被围在盒子里", "落脚点", sealed, [Vector2(2.5, 2.3)])
	fine("隔断留 3 米口", [Rect2(0, 3, 5, .5)], [Vector2(2, 1.5)])
	fine("隔断留 0.5 口", [Rect2(0, 3, 7.5, .5)], [Vector2(2, 1.5)])
	fine("隔断留 0.49 口", [Rect2(0, 3, 7.51, .5)], [Vector2(2, 1.5)])
	blocked("隔断只留 0.48", "落脚点", [Rect2(0, 3, 7.52, .5)], [Vector2(2, 1.5)])
	blocked("隔断只留 0.3", "落脚点", [Rect2(0, 3, 7.7, .5)], [Vector2(2, 1.5)])
	blocked("第二个落脚点走不到", "第2个落脚点", [Rect2(0, 3, 7.52, .5)], [Vector2(2, 4.5), Vector2(2, 1.5)])
	fine("两个落脚点都走得到", [Rect2(0, 3, 7.51, .5)], [Vector2(2, 4.5), Vector2(2, 1.5)])
	fine("贴墙通道里的落脚点", [Rect2(0, 0, 7.5, 5)], [Vector2(7.75, 2.5)])
	fine("同一面墙两件之间 0.48 不通但都走得到", [Rect2(0, 0, 1, 1), Rect2(1.48, 0, 1, 1)])
	fine("夹在两件之间 0.5 缝里的落脚点", [Rect2(0, 0, 1, 1), Rect2(1.5, 0, 1, 1)], [Vector2(1.25, .3)])
	blocked("夹在两件之间 0.48 缝里的落脚点站不住", "挡住", [Rect2(0, 0, 1, 1), Rect2(1.48, 0, 1, 1)], [Vector2(1.25, .3)])
	# 斜角与客厅 grow(.24) 一致：外扩后的方角恰好相接算过不去，相距 0.5 才有路。
	var slant := Rect2(3.76, 0, .48, 4)
	blocked("斜角恰好相接视为过不去", "落脚点", [slant, Rect2(4.72, 4.48, 3.28, 1.52)], [Vector2(6, 1)])
	fine("斜角相距 0.5 能过", [slant, Rect2(4.74, 4.5, 3.26, 1.5)], [Vector2(6, 1)])


func _check_float() -> void:
	fine("算出来的位置不会误判", [Rect2(.1 + .2, .1 + .2, 1.5, .7), Rect2(2.5, 2.5, .5, .5), Rect2(5.1, 1.2, 1.2, .6)])
	blocked("0.48 口多 1e-9 仍过不去", "落脚点", [Rect2(0, 3, 7.52 + 1e-9, .5)], [Vector2(2, 1.5)])
	blocked("0.48 口少 1e-9 仍过不去", "落脚点", [Rect2(0, 3, 7.52 - 1e-9, .5)], [Vector2(2, 1.5)])
	fine("0.49 口多 1e-9 能过", [Rect2(0, 3, 7.51 + 1e-9, .5)], [Vector2(2, 1.5)])
	fine("0.49 口少 1e-9 能过", [Rect2(0, 3, 7.51 - 1e-9, .5)], [Vector2(2, 1.5)])
	fine("房间尺寸带误差", [], [], Vector2(8. + 1e-12, 6. - 1e-12))
	var negative: Array = [Rect2(3, 3, -1, -.5)]
	var before: Rect2 = negative[0]
	fine("负尺寸的家具按位置大小处理", negative)
	check(negative[0] == before, "检查不能改动传入的家具数据")
	var order_a := run([Rect2(3.8, 5.3, .4, .4)])
	var order_b := run(DEMO_BLOCKS, DEMO_SPOTS)
	check(order_a.contains("入口") and order_b == "", "同一实例先后检查不串结果：%s / %s" % [order_a, order_b])
	check(run([Rect2(3.8, 5.3, .4, .4)]) == order_a, "重复检查结果一致")


func _check_data() -> void:
	blocked("家具数据无效", "数据无效", [Rect2(1, 1, 1, 1), 5])
	blocked("null 家具不崩溃", "数据无效", [null])
	blocked("落脚点数据无效", "数据无效", [Rect2(1, 1, 1, 1)], [Vector2(1, 3), "x"])
	blocked("落脚点是 Vector3", "数据无效", [], [Vector3(1, 3, 0)])


## 40 件斜排，横纵各有 80 条不同网格线，是最密的 83×83 格局面。
func _stairs() -> Array:
	var pieces: Array = []
	for i in 40:
		var y := .3 + .1 * i if i % 2 == 0 else 4.1 + .1 * i
		pieces.append(Rect2(.3 + .32 * i, y, .5, .5))
	return pieces


## 大房间四面靠墙 40 件。
func _lined_walls() -> Array:
	var pieces: Array = []
	for i in 10:
		pieces.append(Rect2(.4 + 1.35 * i, 0, .9, .5))
	for i in 8:
		pieces.append(Rect2(1.3 + 1.5 * i, 9.5, .9, .5))
	pieces.append(Rect2(0, 9.5, 1, .5))
	pieces.append(Rect2(13, 9.5, 1, .5))
	for j in 6:
		pieces.append(Rect2(0, .8 + 1.4 * j, .5, .9))
		pieces.append(Rect2(13.5, .8 + 1.4 * j, .5, .9))
	for j in 4:
		pieces.append(Rect2(1, .8 + 1.4 * j, .5, .9))
		pieces.append(Rect2(12.5, .8 + 1.4 * j, .5, .9))
	return pieces


func _count_overlaps(pieces: Array) -> int:
	var overlaps := 0
	for i in pieces.size():
		for j in i:
			if (pieces[i] as Rect2).intersects(pieces[j], false):
				overlaps += 1
	return overlaps


func _time(tag: String, solids: Array, goals: Array, size: Vector2, entrance: Vector2) -> void:
	var reason := run(solids, goals, size, entrance)
	check(reason == "", "%s：应可用，实际「%s」" % [tag, reason])
	var total := 0
	var worst := 0
	for n in 30:
		var t := Time.get_ticks_usec()
		var again := run(solids, goals, size, entrance)
		var spent := Time.get_ticks_usec() - t
		total += spent
		worst = maxi(worst, spent)
		check(again == reason, "%s：重复检查结果一致" % tag)
	print("  %s：平均 %.2f ms，最慢 %.2f ms" % [tag, total / 30. / 1000., worst / 1000.])
	check(worst < LIMIT_MS * 1000, "%s：最慢 %.2f ms 超过 %.0f ms" % [tag, worst / 1000., LIMIT_MS])


func _check_speed() -> void:
	var pieces := _stairs()
	check(pieces.size() == 40 and _count_overlaps(pieces) == 0, "斜排应有 40 件且互不重叠")
	var walls := _lined_walls()
	check(walls.size() == 40 and _count_overlaps(walls) == 0, "靠墙应有 40 件且互不重叠")
	_time("现有客厅 4 件", DEMO_BLOCKS, DEMO_SPOTS, Vector2(8, 6), ENTER)
	_time("大房间靠墙 40 件", walls, [Vector2(7, 5)], BIG, BIG_ENTER)
	_time("大房间斜排 40 件", pieces, [Vector2(13.5, 9.5), Vector2(.5, 9.5)], BIG, BIG_ENTER)
	var t := Time.get_ticks_usec()
	var reason := run(_small_row(41), [], BIG, BIG_ENTER)
	check(reason.contains("40"), "第 41 件应在建网格前拒绝")
	print("  41 件拒绝用时 %.3f ms" % ((Time.get_ticks_usec() - t) / 1000.))
