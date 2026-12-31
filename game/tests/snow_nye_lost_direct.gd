extends "res://tests/snow_lost_walk.gd"
## 补走无证人的餐桌、冰箱两条路线。沿用原场景的触点、行走、连拍和交还检查。
var direct := false
var tickets: Dictionary

func _state(step: int, tag: String) -> bool:
	if not direct or step < Lost.FRIDGE:
		return super._state(step, tag)
	var lost = sim.days.habits.lost
	var records := []
	for page in sim.days.diary.pages.values():
		for line in page.lines:
			if line.kind == "失物招领":
				records.append(line)
	return check(lost.step == step and lost.witness == -1 and lost.finder == 0
			and _inventory() == stock and sim.arcade == tickets
			and (records.size() == 1 and records[0].who == [0, 2] if step == Lost.DONE else records.is_empty()),
			tag + " 无证人，归还只记一次，物资和奖券不变", lost.save())

func _search() -> bool:
	tickets = sim.arcade.duplicate(true)
	if not await _mood() or not await tap_exact(START): return false
	if not check(find_prefix("查看") == null, "远处不显示家具答案"): return false
	if not await _close() or not await _open("编队") or not await tap_exact("各自行动") or not await _close(): return false
	if not await _walk("餐桌") or not await _mood(): return false
	if not check(find_exact("查看餐桌") != null and find_exact("查看冰箱") == null,
			"未询问，桌旁只可查看餐桌"): return false
	var stale: Callable = ui.habits_menu._search.bind(ui, ui.habits_menu.generation, "餐桌")
	if not await _close() or not await _walk("沙发") or not await _mood(): return false
	stale.call()
	if not check(find_exact("查看沙发") != null and find_exact("查看餐桌") == null
			and not sim.days.habits.lost.act(sim, "餐桌") and sim.days.habits.lost.step == Lost.ASK,
			"同一轮换位置，过期回调和异地查桌均无效"): return false
	if not await tap_exact("查看沙发") or not check(_line_has("毯子"), "沙发误查可继续"): return false
	if not await _close() or not await _walk("餐桌") or not await _mood(): return false
	if not await tap_exact("查看餐桌") or not await _close(): return false
	if not await _reload(Lost.FRIDGE, "无证人查桌重读") or not await _mood(): return false
	if not await tap_exact("放弃寻物") or not await tap_exact("确认放弃"): return false
	if not await tap_exact(START) or not await _close() or not await _walk("冰箱"): return false
	if not await _view(-.17, 2.2, 1.98) or not await _mood(): return false
	stale.call()
	if not check(sim.days.habits.lost.step == Lost.ASK and find_exact("查看冰箱") != null
			and find_exact("查看餐桌") == null, "位置变化后旧桌面按钮无效，冰箱可直达"): return false
	if not await tap_exact("查看冰箱"): return false
	if not await _frame(Lost.FOUND, "磁贴", .55, false) or not await _frame(Lost.FOUND, "找到", 1.2): return false
	if not await _close() or not await _reload(Lost.FOUND, "无证人取回重读"): return false
	return true

func run() -> void:
	direct = true
	clipping = true
	AudioServer.set_bus_mute(0, true)
	check(await _journey(), "无证人查桌与直达、归还重读")
	await end_home()
	check(walks == 6 and reloads == 3 and marks == 4 and samples == CLIP_LENGTH and clip_steps == CLIP_LENGTH - 1
			and clip_swaps == 1 and clip_frames == (CLIP_LENGTH if rendered else 0), "六趟实走、三次重读、四个时点、48 次采样仅一次换手")
	print("LOST_DIRECT checks=", checks, " failed=", failed, " walks=", walks, " reloads=", reloads,
			" taps=", taps, " samples=", samples, " swaps=", clip_swaps)
	quit(int(failed > 0))
