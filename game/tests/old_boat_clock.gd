extends SceneTree

## 无窗口检查游戏时间和昼夜曲线，直接推进游戏时钟，不等待现实时间。
const Clock = preload("res://old_boat/town_clock.gd")
var checks := 0
var failed := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _initialize() -> void:
	_check_time()
	_check_light()
	print("Old boat clock: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func _check_time() -> void:
	var clock := Clock.new()
	check(clock.day == 1 and clock.minute == 540, "第一天早上 09:00 出发")
	clock.advance(0.99)
	check(clock.minute == 540, "现实未满一秒时不跳分")
	clock.advance(0.01)
	check(clock.minute == 541, "现实一秒等于游戏一分钟")
	clock.advance(59)
	check(clock.minute == 600, "现实一分钟等于游戏一小时")
	clock.set_time(23, 59)
	clock.advance(1)
	check(clock.day == 2 and clock.minute == 0, "午夜从 23:59 进到第二天 00:00")
	clock.advance(3 * 1440 + 382.75)
	check(clock.day == 5 and clock.minute == 382, "一次可跨过多天")
	clock.advance(0.25)
	check(clock.minute == 383, "跨日后保留不足一秒的余量")
	clock.advance(0.9)
	clock.set_time(7)
	clock.advance(0.2)
	check(clock.day == 5 and clock.minute == 420, "指定时刻只重置当天时间和余量")
	for delta in [0.0, -1.0, INF, NAN]: clock.advance(delta)
	check(clock.day == 5 and clock.minute == 420, "无效步长不会让时钟倒走或损坏")
	for fps: int in [30, 60, 144]:
		var running := Clock.new()
		for frame in 24 * 60 * fps: running.advance(1.0 / fps)
		check(running.day == 2 and running.minute == 540, "%d 帧下现实 24 分钟恰好过一天" % fps)


func _check_light() -> void:
	var clock := Clock.new()
	for point in [[0,0,1.0],[4,30,1.0],[6,0,0.5],[7,30,0.0],[12,0,0.0],
			[16,30,0.0],[18,0,0.5],[19,30,1.0],[23,59,1.0]]:
		clock.set_time(point[0],point[1])
		check(is_equal_approx(clock.darkness,point[2]), "%02d:%02d 夜色强度" % [point[0],point[1]])
	clock.set_time(6)
	clock.advance(0.5)
	check(clock.minute == 360 and clock.darkness < 0.5 and clock.darkness > 0.49,
		"日出时显示的分钟未变，光线已经逐帧变亮")
	clock.set_time(0)
	var smooth := true
	for i in 1440:
		var before := clock.darkness
		clock.advance(1)
		var change := clock.darkness - before
		if clock.darkness < 0 or clock.darkness > 1 or absf(change) > 0.009: smooth = false
		if (i < 720 and change > 0) or (i >= 720 and change < 0): smooth = false
	check(smooth, "整天夜色保持在 0 到 1 之间，上午渐亮，下午渐暗，午夜无跳变")
