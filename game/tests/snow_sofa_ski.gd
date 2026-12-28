extends SceneTree

const Run = preload("res://snow_street/sofa_ski_run.gd")
const EPS := 1e-5
const DT := 1.0 / 120.0

var checks := 0
var failed := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", message)


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		printerr("FAIL 自测只允许在 --headless --audio-driver Dummy 下运行")
		quit(2)
		return
	_check_reset_and_catalog()
	_check_invalid_steps_and_motion()
	_check_jump_and_flip()
	_check_rock_hit_and_recovery()
	_check_log_hit()
	_check_wave_loss_and_terminal()
	_check_full_runs()
	check(checks > 0, "至少执行一项断言")
	print("Snow sofa ski: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func _check_reset_and_catalog() -> void:
	var run = Run.new()
	check(run is RefCounted, "继承 RefCounted")
	check(run.state == "playing", "新实例直接进入 playing")
	check(is_zero_approx(run.distance), "起点为 0 米")
	check(is_zero_approx(run.height), "起点高度为 0")
	check(absf(run.angle - 0.3312201037958506) < EPS, "起点角度贴合原版坡面")
	check(run.flips == 0 and is_zero_approx(run.hit), "起点无空翻、无受击")
	check(run.danger >= 0.0 and run.danger <= 1.0, "起点危险值在 0 到 1")
	check(is_equal_approx(run.danger, 0.125), "28 米间距映射为 0.125 危险值")
	check(run.obstacles.size() == 24, "共 24 个原版障碍")
	var expected := [
		78.0, 119.0, 163.0, 201.0, 242.0, 283.0, 321.0, 352.0,
		389.0, 424.0, 454.0, 493.0, 529.0, 561.0, 597.0, 626.0,
		659.0, 696.0, 725.0, 757.0, 786.0, 817.0, 845.0, 875.0,
	]
	var logs := 0
	var rocks := 0
	var catalog_ok := true
	for index in run.obstacles.size():
		var item: Dictionary = run.obstacles[index]
		if item.size() != 2 or not item.has("x") or not item.has("kind"):
			catalog_ok = false
			continue
		if absf(float(item["x"]) - expected[index]) > EPS:
			catalog_ok = false
		var expected_kind: String = "log" if index % 3 == 2 or index == 15 else "rock"
		if item["kind"] != expected_kind:
			catalog_ok = false
		if item["kind"] == "log":
			logs += 1
		elif item["kind"] == "rock":
			rocks += 1
		else:
			catalog_ok = false
	check(catalog_ok, "障碍位置与 rock/log 类型逐一对应原版")
	check(rocks == 15 and logs == 9, "15 块岩石、9 根木头")

	run.step(1.5, false)
	run.press()
	run.step(0.3, true)
	run.flips = 99
	run.distance = 123.0
	run.obstacles.clear()
	run.reset()
	check(run.state == "playing" and is_zero_approx(run.distance), "reset 恢复起点与状态")
	check(is_zero_approx(run.height) and is_zero_approx(run.hit), "reset 清除高度与受击")
	check(run.flips == 0 and run.obstacles.size() == 24, "reset 恢复空翻与障碍表")
	check(run.press(), "reset 后可正常起跳")


func _check_invalid_steps_and_motion() -> void:
	var run = Run.new()
	run.step(2.0, false)
	var before_distance: float = run.distance
	var before_angle: float = run.angle
	var before_danger: float = run.danger
	for bad in [0.0, -0.1, NAN, INF, -INF]:
		run.step(bad, true)
	check(is_equal_approx(run.distance, before_distance), "零、负数和非有限步长不推进")
	check(is_equal_approx(run.angle, before_angle), "无效步长不改变角度")
	check(is_equal_approx(run.danger, before_danger), "无效步长不改变雪浪距离")
	check(is_zero_approx(run.height) and run.state == "playing", "无效步长保持地面滑行")

	var coarse = Run.new()
	var fine = Run.new()
	var large = Run.new()
	for index in 180:
		coarse.step(1.0 / 60.0, false)
	for index in 360:
		fine.step(DT, false)
	for index in 12:
		large.step(0.25, false)
	check(coarse.distance > 30.0 and coarse.distance < 45.0, "3 秒滑行距离合理")
	check(absf(coarse.distance - fine.distance) < EPS, "60 Hz 与 120 Hz 结果一致")
	check(absf(fine.distance - large.distance) < EPS, "不同分帧仍按 1/120 秒推进")
	check(is_zero_approx(fine.height), "未按起跳时贴地")


func _check_jump_and_flip() -> void:
	var run = Run.new()
	var start_angle: float = run.angle
	check(run.press(), "落地按 press 起跳")
	check(not run.press(), "按住期间重复 press 不重跳")
	var peak := 0.0
	var stayed_above := true
	var landed_step := -1
	for index in 180:
		run.step(DT, false)
		peak = maxf(peak, run.height)
		if run.height < -EPS:
			stayed_above = false
		if index > 2 and is_zero_approx(run.height):
			landed_step = index
			break
	check(landed_step >= 125 and landed_step <= 130, "跳跃约 1.06 秒落地")
	check(peak > 3.2 and peak < 4.0, "最高点符合原版约 3.4 米跳高")
	check(stayed_above, "空中高度始终向上为正")
	check(run.flips == 0, "不按住只完成普通跳跃")
	check(is_zero_approx(run.height) and absf(run.angle - start_angle) < 0.5, "落地回正并回到雪面")

	var full = Run.new()
	full.press()
	full.step(1.0, true)
	check(full.flips == 0 and full.height > 0.0, "空翻只在实际落地时结算")
	check(full.angle > TAU, "按住时角度持续增加")
	full.release()
	full.step(0.2, false)
	check(full.flips == 1 and is_zero_approx(full.height), "按住一整跳成功结算 1 次空翻")

	var auto_complete = Run.new()
	auto_complete.press()
	auto_complete.step(0.55, true)
	auto_complete.release()
	auto_complete.step(0.6, false)
	check(auto_complete.flips == 1, "越过自动续转阈值后松手仍完成空翻")

	var early = Run.new()
	early.press()
	early.step(0.2, true)
	early.release()
	early.step(0.9, false)
	check(early.flips == 0, "过早松手会回正且不计空翻")
	check(is_zero_approx(early.height), "回正后正常落地")

	var midair = Run.new()
	midair.press()
	midair.step(0.4, true)
	midair.release()
	check(not midair.press(), "空中再次 press 不重开跳跃")
	midair.step(0.7, false)
	check(midair.flips == 0 and is_zero_approx(midair.height), "空中误触不改变本次空翻结果")


func _check_rock_hit_and_recovery() -> void:
	var run = Run.new()
	var steps := 0
	while run.state == "playing" and run.hit <= 0.0 and steps < 2000:
		run.step(DT, false)
		steps += 1
	check(run.state == "playing" and run.hit > 0.44 and run.hit <= 0.45, "撞到首块岩石进入受击")
	check(absf(run.distance - 78.0) < 0.6, "岩石在 78 米处以 0.6 米半径判定")
	check(is_zero_approx(run.height) and run.flips == 0, "受击落地并取消未结算空翻")
	check(run.danger > 0.18, "碰撞扣除雪浪间距并反映到 danger")
	var hit_distance: float = run.distance
	check(not run.press(), "受击期间禁止起跳")
	run.step(0.2, false)
	check(absf(run.distance - hit_distance) < EPS and run.hit > 0.24, "受击硬直期间不前进")
	run.step(0.25, false)
	check(run.hit <= 0.01 and absf(run.distance - hit_distance) < 0.1, "0.45 秒受击结束后才恢复")
	run.step(0.25, false)
	check(run.hit <= 0.01 and run.distance > hit_distance + 0.5, "硬直结束恢复低速滑行")
	run.step(0.5, false)
	check(run.hit <= 0.01 and run.distance > hit_distance + 1.5, "同一障碍只碰撞一次")


func _check_log_hit() -> void:
	var run = Run.new()
	var next_obstacle := 0
	var jumps := 0
	var hit_distance := -1.0
	var steps := 0
	while run.state == "playing" and run.hit <= 0.0 and steps < 4000:
		if next_obstacle < run.obstacles.size():
			var current_x := float(run.obstacles[next_obstacle]["x"])
			if run.distance > current_x + 2.0:
				next_obstacle += 1
		if jumps < 2 and next_obstacle < run.obstacles.size() and is_zero_approx(run.height):
			var next_x := float(run.obstacles[next_obstacle]["x"])
			var gap_to_obstacle: float = next_x - float(run.distance)
			if gap_to_obstacle > 0.0 and gap_to_obstacle <= 5.0 and run.press():
				jumps += 1
		run.step(DT, false)
		steps += 1
		if run.hit > 0.0:
			hit_distance = run.distance
	check(jumps == 2, "前两次起跳分别越过 78 米岩石和 119 米岩石")
	check(hit_distance > 130.0, "跳过前两块障碍后才撞上木头")
	check(absf(hit_distance - 163.0) < 0.85, "不跳时在 163 米处以 0.85 米半径撞上木头（实际 %.3f 米）" % hit_distance)
	check(run.hit > 0.44 and is_zero_approx(run.height), "木头碰撞同样触发受击")


func _check_wave_loss_and_terminal() -> void:
	var run = Run.new()
	var steps := 0
	var range_ok := true
	while run.state == "playing" and steps < 12000:
		run.step(DT, false)
		if run.danger < 0.0 or run.danger > 1.0:
			range_ok = false
		steps += 1
	check(range_ok, "整局 danger 始终保持在 0 到 1")
	check(run.state == "lost", "不操作最终被雪浪追上")
	check(run.distance > 0.0 and run.distance < 900.0, "落败时停在终点之前")
	check(is_equal_approx(run.danger, 1.0), "被追上时 danger 为 1")
	var snapshot := [run.distance, run.height, run.angle, run.danger, run.flips, run.hit]
	check(not run.press(), "落败后 press 无效")
	run.release()
	run.step(1.0, true)
	check(run.state == "lost", "落败后状态保持 lost")
	check(is_equal_approx(run.distance, snapshot[0]), "落败后不再推进距离")
	check(is_equal_approx(run.height, snapshot[1]), "落败后不再改变高度")
	check(is_equal_approx(run.angle, snapshot[2]), "落败后不再改变角度")
	check(is_equal_approx(run.danger, snapshot[3]), "落败后 danger 保持 1")
	check(run.flips == snapshot[4] and is_equal_approx(run.hit, snapshot[5]), "落败后空翻与受击冻结")


func _check_full_runs() -> void:
	for do_flips in [false, true]:
		var run = Run.new()
		var next_obstacle := 0
		var jumps := 0
		var hits := 0
		var previous_hit := 0.0
		var holding := false
		var steps := 0
		var heights_ok := true
		var danger_ok := true
		while run.state == "playing" and steps < 7000:
			if next_obstacle < run.obstacles.size():
				var current_x := float(run.obstacles[next_obstacle]["x"])
				if run.distance > current_x + 2.0:
					next_obstacle += 1
			if holding and is_zero_approx(run.height) and run.hit <= 0.0:
				holding = false
				run.release()
			if next_obstacle < run.obstacles.size() and run.hit <= 0.0 and is_zero_approx(run.height):
				var next_x := float(run.obstacles[next_obstacle]["x"])
				var gap_to_obstacle: float = next_x - float(run.distance)
				if gap_to_obstacle > 0.0 and gap_to_obstacle <= 5.0:
					if run.press():
						jumps += 1
						holding = do_flips
			run.step(DT, holding)
			if run.hit > previous_hit + EPS:
				hits += 1
			previous_hit = run.hit
			if run.height < -EPS:
				heights_ok = false
			if run.danger < 0.0 or run.danger > 1.0:
				danger_ok = false
			steps += 1
		var label := "空翻通关" if do_flips else "普通通关"
		check(run.state == "won", label + "：提前 5 米起跳可顺利到家")
		check(is_equal_approx(run.distance, 900.0), label + "：终点精确为 900 米")
		check(jumps == 24 and hits == 0, label + "：24 次起跳、零碰撞")
		check(run.flips == (24 if do_flips else 0), label + "：空翻累计符合操作")
		check(is_zero_approx(run.height) and is_zero_approx(run.hit), label + "：终点落地且无受击")
		check(heights_ok and danger_ok, label + "：过程数值始终合法")
		check(
			steps < (5600 if do_flips else 6400),
			label + "：通关耗时处于可玩范围（实际 %d 步，距离 %.1f，起跳 %d，碰撞 %d）"
				% [steps, run.distance, jumps, hits]
		)
		if not do_flips:
			var won_distance: float = run.distance
			var won_angle: float = run.angle
			check(not run.press(), "通关后 press 无效")
			run.step(1.0, true)
			check(run.state == "won" and is_equal_approx(run.distance, won_distance), "通关后冻结状态")
			check(is_equal_approx(run.angle, won_angle) and run.danger >= 0.0 and run.danger <= 1.0, "通关后角度与危险值稳定")
