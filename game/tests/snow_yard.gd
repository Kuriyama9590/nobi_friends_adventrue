extends SceneTree
## 后院雪人《围巾借你一晚》独立后台回归：只读取 res://snow_street/life.tscn 的真实实现，
## 通过故事纸签、后院纸签、手帐按钮和真实按键入口驱动；不修改任何游戏代码。
## 运行：--headless --audio-driver Dummy --path game --script res://tests/snow_yard.gd -- --free-life
## 隔离：APPDATA 指向 game/builds/verify/overnight25/yardT/appdata；测试档仅写入该 user:// 目录。

const Wishes = preload("res://snow_street/snow_wishes.gd")
const Ribbon = preload("res://snow_street/snow_ribbon.gd")
const Stage = preload("res://snow_street/yard_stage.gd")
const SCARVES := ["莓果红", "松针绿", "晴空蓝", "葡萄紫"]
const FACES := ["眯眼笑", "圆眼睛", "眨个眼"]
const HATS := ["绒线帽", "小鹿角", "小橘子", "小黄桶"]
const SCARF_COLS := ["d93646", "168075", "427cc7", "a35491"]
const LIMIT_MS := 240000

var g
var sim
var y
var checks := 0
var failed := 0
var started_ms := 0
var save_paths: Array[String] = []
var flags := OS.get_cmdline_user_args()

func _initialize() -> void:
	started_ms = Time.get_ticks_msec()
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ", what, "  sim.message=", sim.message if sim else "")
	if Time.get_ticks_msec() - started_ms > LIMIT_MS:
		print("FAIL 超过测试总时限")
		failed += 1
		finish()

func step(dt: float) -> void:
	g._process(dt)
	if y.active:
		y.frame(dt)
	render()

func key(code: int, target: Node = null) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	if target and target.has_method("keypress"):
		target.call("keypress", e)
		return
	g._input(e)
	g._unhandled_input(e)

func render() -> void:
	g._update_view()
	g.ui.render()

func story_button(text: String) -> bool:
	if not g.tale.paper.visible:
		return false
	for b in g.tale.paper.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and text in b.text:
			b.pressed.emit()
			return true
	return false

func menu_button(text: String) -> bool:
	for b in g.ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and text in b.text:
			b.pressed.emit()
			return true
	return false

func yard_button(b: Button, label: String) -> bool:
	if b == null or not b.visible or b.text == "":
		return false
	var shown := b.text
	if shown != label and not (shown.begins_with("#") and SCARF_COLS.has(shown.trim_prefix("#")) and SCARVES[SCARF_COLS.find(shown.trim_prefix("#"))] == label):
		return false
	b.pressed.emit()
	return true

func fresh_save() -> String:
	var path := "user://verify_yard_%s_%d.cfg" % [str(Time.get_ticks_usec()), checks]
	save_paths.append(path)
	return path

func reset_people() -> void:
	for i in 5:
		sim.clear(i)
		sim.people[i].p = g.tale.Routes.foot(sim, "walk", i)
		sim.people[i].zone = 0
		sim.people[i].busy = ""
		sim.people[i].stair = -1.
	sim.story = 0.
	sim.meeting = false
	sim.pace = 1.
	sim.select(0)
	sim.days.night.active = -1

func at_yard() -> void:
	var a: Dictionary = sim.actor()
	a.zone = 3
	a.p = Vector2(Stage.CENTER.x, Stage.CENTER.z)
	a.busy = ""
	a.tasks.clear()

func setup_spring() -> void:
	g.tale.begin()
	g.tale.reset()
	g.tale.st.away = false
	g.tale.st.auto_read = false
	g.tale.st.key = "spring"
	g.tale.st.line = 0
	sim.done.erase("tale_cue")
	sim.done.erase("yard_snow")
	sim.days.tale.key = "spring"
	sim.days.tale.away = false
	sim.date = 24
	sim.minutes = 1303.
	reset_people()
	g.tale.go_to(true)
	render()
	check(g.tale.st.key == "spring" and g.tale.st.line == 0 and g.tale.action == "bath", "进到 spring:0 的泡汤分支")
	check(g.tale.paper.visible and g.tale.paper.primary.text == "直接泡温泉", "标准按钮为直接泡温泉")
	check(g.tale.paper.secondary.visible and g.tale.paper.secondary.text == "先堆个雪人", "副按钮为先堆个雪人")
	g.tale.dawn.hearth.sync(g, .08)
	check(g.tale.dawn.hearth.box == null or not g.tale.dawn.hearth.box.visible, "故事前壁炉尚未安装雪景球")

func setup_graduated() -> void:
	g.tale.reset()
	sim.done.erase(Wishes.KEY)
	sim.days.tale.key = "end"
	sim.date = 25
	sim.minutes = 727.
	reset_people()
	sim.teams = [[4], [0, 2], [1], [3]]
	g.tale.complete()
	check(sim.days.purse.unlocked == true and g.tale.st.key == "end", "通关后钱包解锁")
	check(g.after.first() == "约好了", "手帐页落到约好了")

func spring_bath() -> void:
	setup_spring()
	var memo_before := Wishes.memory(sim)
	check(story_button("直接泡温泉"), "标准选项按钮可点")
	render()
	check(g.tale.action == "" and g.tale.wait_for == "bath", "标准选项进入泡汤等待")
	check(sim.message == "已安排本队泡温泉", "泡汤台词已出现")
	var seats := []
	for i in 5:
		var a: Dictionary = sim.people[i]
		if a.tasks.is_empty() or not str(a.tasks[0].get("label", "")).begins_with("泡澡 · 温泉"):
			seats.append("空")
			continue
		var t: Dictionary = a.tasks[0]
		seats.append(int(t.get("seat", -1)))
	check(seats == [4, 3, 0, 1, 2], "五人泡温泉任务按序排位 " + str(seats))
	check(Wishes.memory(sim) == memo_before, "标准泡汤不产生雪人记忆")
	check(not y.active, "标准泡汤不打开后院纸签")
	var spots := []
	for i in 5:
		var tasks: Array = sim.people[i].tasks
		var bath_goal: Vector2 = Vector2.ZERO
		for t in tasks:
			if str(t.get("label", "")).begins_with("泡澡 · 温泉"):
				bath_goal = t.get("goal", Vector2.ZERO)
		spots.append(bath_goal)
	var expected_spots := [Vector2(12.82, -2.85), Vector2(12.82, -3.94), Vector2(12.82, -5.03), Vector2(12.82, -6.12), Vector2(12.82, -7.21)]
	check(spots == expected_spots, "温泉站位落在院内坐标 " + str(spots))

func spring_yard_and_cancel() -> void:
	setup_spring()
	check(story_button("先堆个雪人"), "另选堆雪人按钮可点")
	check(y.active and y.story and y.phase == y.Step.INVITE, "进入主线后院邀请")
	check(y.paper.primary.text == "一起滚雪球", "主线邀请按钮正确")
	check(yard_button(y.paper.primary, "一起滚雪球"), "点一起滚雪球")
	check(y.phase == y.Step.BODY and y.rules._open and y.rules._story, "开始滚大雪球")
	check(yard_button(y.paper.primary, "接住大雪球"), "接住大雪球")
	check(y.phase == y.Step.HEAD, "进入滚小雪球")
	check(yard_button(y.paper.primary, "接住小雪球"), "接住小雪球")
	check(y.phase == y.Step.STACK and y.rules._rolls.size() == 2, "两球完成进入叠球")
	check(yard_button(y.paper.leave, "先回去"), "取消不写雪人记录")
	check(not y.active and Wishes.current(sim).is_empty(), "Esc 取消不写雪人记录")
	render()
	check(g.tale.action == "bath" and g.tale.st.key == "spring", "取消后仍在 spring:0 可重选")
	render()
	check(g.tale.paper.visible and g.tale.paper.secondary.text == "先堆个雪人", "取消后分支按钮恢复")
	check(story_button("先堆个雪人"), "取消后可再次进入")
	check(y.active and y.phase == y.Step.INVITE and not y.rules._open, "第二次后院是新局")
	check(yard_button(y.paper.primary, "一起滚雪球"), "第二次开始滚球")
	check(yard_button(y.paper.primary, "接住大雪球"), "第二次接住大雪球")
	check(yard_button(y.paper.primary, "接住小雪球"), "第二次接住小雪球")
	check(yard_button(y.paper.primary, "把脑袋放上去"), "把脑袋放上去（精简动效直达装扮）")
	check(y.phase == y.Step.DRESS and y.rules._stacked, "叠球后进入装扮")
	check(Wishes.current(sim).is_empty(), "提交前尚无作品")

func spring_dress_and_reload() -> void:
	if y.phase != y.Step.DRESS:
		check(false, "主线已进入装扮阶段，实际=" + str(y.phase))
		return
	var old: Array = y.outfit.duplicate()
	check(yard_button(y.paper.scarf, SCARVES[int(old[0])]), "围巾换色按钮：" + SCARVES[int(old[0])])
	check(int(y.outfit[0]) == (int(old[0]) + 1) % 4, "围巾色已切换")
	check(yard_button(y.paper.face, FACES[int(old[1])]), "表情换色按钮：" + FACES[int(old[1])])
	check(yard_button(y.paper.hat, HATS[int(old[2])]), "帽子换色按钮：" + HATS[int(old[2])])
	var chosen: Array = y.outfit.duplicate()
	check(yard_button(y.paper.primary, "就这样啦"), "提交雪人")
	check(y.phase == y.Step.FINISH and Wishes.current(sim) == chosen, "提交后记录新作品")
	check(Wishes.memory(sim) == int(chosen[0]), "首个主线围巾色写入 memory")
	if y.phase != y.Step.FINISH:
		return
	check(yard_button(y.paper.primary, "一起去泡温泉"), "FINISH 回到温泉")
	check(not y.active and g.tale.wait_for == "bath" and sim.message == "已安排本队泡温泉", "主线回填泡汤队列")
	check(sim.done.get("tale_cue", "") == "spring:0", "spring 分支已标记")
	var memo := Wishes.memory(sim)
	var outfit := Wishes.current(sim)
	var path := fresh_save()
	check(sim.save_at(path), "保存主线后的状态")
	check(sim.done.has("yard_snow") and Wishes.current(sim) == outfit, "存档含后院作品")
	# 推进到 hearth 早晨，核对雪景球与台词里的围巾颜色。
	g.tale.reset()
	sim.days.tale.key = "hearth"
	sim.days.tale.line = 0
	sim.days.tale.away = false
	sim.done.erase("tale_cue")
	g.tale.go_to(true)
	check(g.tale.st.key == "hearth" and g.tale.st.line == 0, "进入 hearth 早晨")
	# hearth 的雪景球由 tale_stage.paint 调用 pose 安装；主角须在壁炉旁（zone=1）。
	reset_people()
	var hero: Dictionary = sim.actor()
	hero.zone = 1
	hero.p = Vector2(10.05, 6.69)
	g.tale.wait_for = ""
	g.tale.stage.paint(g.tale, 0.)
	var globe = g.tale.dawn.hearth.box
	check(globe != null, "壁炉雪景球已安装")
	if globe == null:
		return
	check(globe.scarf_index == memo, "hearth 雪景球显示昨晚围巾色 " + SCARVES[memo] + " 实际=" + str(globe.scarf_index))
	# 直接调用真实 read() 对齐 hearth 第 2 句的颜色台词，不推进故事分支。
	g.tale.st.line = 2
	sim.done["tale_cue"] = "hearth:2"
	g.tale.action = ""
	g.tale.talking = false
	g.tale.read()
	check(g.tale.st.line == 2 and g.tale.talking, "翻到 hearth 第 2 句核对颜色台词")
	if g.tale.st.line == 2:
		var text: String = g.tale.current[1] if g.tale.current.size() > 1 else ""
		check(SCARVES[memo] in text, "hearth 对白提到昨晚的" + SCARVES[memo] + "：" + text)
	g.tale.stage.paint(g.tale, 0.)
	check(globe.scarf_index == memo and globe.visible, "hearth 台词播放时雪景球颜色未变")
	check(sim.read_at(path), "重载保存的主线档")
	check(Wishes.current(sim) == outfit and Wishes.memory(sim) == memo, "重载后作品与 memory 保持")
	g.tale.loaded()
	step(.08)
	check(g.tale.st.key == "spring" and not g.tale.dawn.hearth.box.visible, "重载回到 spring 后不显示 hearth 雪景球")
	reset_people()
	at_yard()
	y.begin(false)
	check(y.active and y.phase == y.Step.INVITE, "第二次重新打开后院")
	check(y.outfit == outfit, "旧档装扮带入后院")
	check(y.paper.primary.text == "重新堆一个" and y.paper.secondary.text == "只换装扮", "有作品的邀请按钮正确")
	check(yard_button(y.paper.leave, "先回去"), "退出保留原作品")
	check(not y.active and Wishes.current(sim) == outfit, "退出保留原作品")

func old_save_spring_continue() -> void:
	setup_spring()
	# 旧档：上一个平安夜已经堆过雪人，但不带通关后心愿记录。
	sim.done["yard_snow"] = {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": 2, "rounds": 0}
	var old: Array = Wishes.current(sim)
	var memo := Wishes.memory(sim)
	check(not old.is_empty() and memo >= 0, "旧档带有既有作品与围巾记忆")
	check(story_button("直接泡温泉"), "无作品旧档仍可直接泡温泉")
	check(g.tale.action == "" and g.tale.wait_for == "bath" and sim.message == "已安排本队泡温泉", "跳过雪人也能继续泡汤")
	check(Wishes.memory(sim) == memo and Wishes.current(sim) == old, "直接泡汤不改变已有雪人记录")

func dress_to(wish: Dictionary) -> void:
	var slots := ["scarf", "face", "hat"]
	var btns := [y.paper.scarf, y.paper.face, y.paper.hat]
	var names := [SCARVES, FACES, HATS]
	var sizes := [4, 3, Wishes.hats(sim)]
	for slot in 3:
		var want := int(wish[slots[slot]])
		if want < 0:
			continue
		for _step in int(sizes[slot]):
			if int(y.outfit[slot]) == want:
				break
			var shown: String = SCARVES[int(y.outfit[slot])] if slot == 0 else names[slot][int(y.outfit[slot])]
			check(yard_button(btns[slot], shown), "调整" + slots[slot])
		check(int(y.outfit[slot]) == want, slots[slot] + "匹配心愿")

func free_reward_flow(want_bonus: bool, label: String) -> void:
	check(y.label() == "陪雪人玩" and y.nearby(), label + "：靠近后院入口")
	key(KEY_F)
	check(y.active and y.phase == y.Step.INVITE and not y.story, label + "：从后院邀请开始")
	check(yard_button(y.paper.primary, "重新堆一个"), label + "：开始重堆")
	if want_bonus:
		y.frame(.885)
		check(absf(y.meter - Ribbon.METER_CENTER) < Ribbon.METER_HALF, label + "：第一球落在金色区")
	else:
		y.frame(0.)
	check(yard_button(y.paper.primary, "接住大雪球"), label + "：接住大雪球")
	if want_bonus:
		y.frame(.885)
		check(absf(y.meter - Ribbon.METER_CENTER) < Ribbon.METER_HALF, label + "：第二球落在金色区")
	else:
		y.frame(0.)
	check(yard_button(y.paper.primary, "接住小雪球"), label + "：接住小雪球")
	check(yard_button(y.paper.primary, "把脑袋放上去"), label + "：叠球")
	check(y.phase == y.Step.LIFT, label + "：进入抬起动画")
	y.frame(.96)
	check(y.phase == y.Step.DRESS, label + "：抬起完成进入装扮")
	var wish: Dictionary = y.target
	dress_to(wish)
	var coins_before := int(sim.days.purse.coins)
	var rounds_before := Wishes.rounds(sim)
	check(yard_button(y.paper.primary, "就这样啦"), label + "：提交心愿")
	var expect := 4 if want_bonus else 3
	check(sim.days.purse.coins == coins_before + expect, label + "：发币 " + str(expect) + " 实际 " + str(sim.days.purse.coins - coins_before))
	check(Wishes.rounds(sim) == rounds_before + 1, label + "：心愿轮次推进")
	check("心愿达成" in y.result, label + "：提示心愿达成")
	g.ui.pause_button.pressed.emit()
	check(sim.pace == 0., label + "：暂停成功")
	y.paper.primary.pressed.emit()
	y.paper.primary.pressed.emit()
	check(not y.active and sim.pace == 0., label + "：暂停时点完成离开纸签且仍暂停")
	check(sim.days.purse.coins == coins_before + expect, label + "：暂停或连点不重复给钱")
	g.ui.pause_button.pressed.emit()
	check(sim.pace == 1., label + "：恢复时间")
	key(KEY_F)
	check(y.active and sim.days.purse.coins == coins_before + expect, label + "：退出后按 F 只打开入口不结算")
	key(KEY_ESCAPE)
	check(not y.active and sim.days.purse.coins == coins_before + expect, label + "：退出新局不重复给钱")
	var path := fresh_save()
	check(sim.save_at(path), label + "：保存奖励进度")
	check(sim.read_at(path), label + "：重载奖励进度")
	check(sim.days.purse.coins == coins_before + expect and Wishes.rounds(sim) == rounds_before + 1, label + "：重载不补发")

func afterword_wish_pause() -> void:
	setup_graduated()
	check(g.ui.pause_button != null, "暂停按钮存在")
	g.ui.pause_button.pressed.emit()
	check(sim.pace == 0., "手帐入口前暂停")
	g.ui.pause_button.pressed.emit()
	check(sim.pace == 1., "恢复时间")
	g.ui.show_page("手帐")
	check(g.ui.page == "手帐" and g.ui.section_name == "约好了", "手帐打开在约好了")
	check(menu_button("去后院"), "手帐里的去后院按钮可点")
	check(y.walking and not y.active, "手帐入口先派五人去后院")
	g.ui.motion_off = false
	for _i in 1200:
		step(.08)
		if y.active:
			break
	check(y.active and not y.story and y.phase == y.Step.INVITE, "手帐入口到达后院并开局")
	check(y.paper.primary.text == "一起滚雪球" and not y.paper.secondary.visible, "没有旧作品时只显示重新堆")
	check(yard_button(y.paper.primary, "一起滚雪球"), "先堆一个基础雪人")
	check(yard_button(y.paper.primary, "接住大雪球"), "接住大雪球")
	check(yard_button(y.paper.primary, "接住小雪球"), "接住小雪球")
	check(yard_button(y.paper.primary, "把脑袋放上去"), "把脑袋放上去")
	check(y.phase == y.Step.LIFT, "进入抬起动画")
	y.frame(.96)
	check(y.phase == y.Step.DRESS, "进入装扮")
	var target: Dictionary = Wishes.wish(sim)
	var mismatch := [0, 0, 0]
	if target.scarf >= 0 and target.face >= 0:
		mismatch[0] = (int(target.scarf) + 1) % 4
		mismatch[1] = int(target.face)
	elif target.scarf >= 0:
		mismatch[0] = (int(target.scarf) + 1) % 4
	else:
		mismatch[1] = (int(target.face) + 1) % 3
	dress_to({"scarf": mismatch[0], "face": mismatch[1], "hat": mismatch[2]})
	var coins0 := int(sim.days.purse.coins)
	var rounds0 := Wishes.rounds(sim)
	check(yard_button(y.paper.primary, "就这样啦"), "提交不匹配心愿的雪人")
	check(sim.days.purse.coins == coins0 and Wishes.rounds(sim) == rounds0, "不匹配心愿不发币、不换题")
	check("先留下这个样子吧" in y.result, "提示未匹配心愿")
	check(yard_button(y.paper.primary, "回院子里"), "回到院子")
	check(not y.active and y.label() == "陪雪人玩", "旧作品入口标签正确")
	at_yard()
	render()
	check(g.ui.prompt.visible and "陪雪人玩" in g.ui.prompt.text, "靠近后显示 F 提示：" + g.ui.prompt.text)
	key(KEY_F)
	check(y.active and y.phase == y.Step.INVITE, "按 F 进入后院")
	check(y.paper.primary.text == "重新堆一个" and y.paper.secondary.text == "只换装扮", "第二次入口不消失")
	check(yard_button(y.paper.secondary, "只换装扮"), "选择只换装扮")
	check(y.phase == y.Step.DRESS and y.remake and y.rules._remake, "只改装进入装扮")
	var before_only: Array = y.outfit.duplicate()
	check(yard_button(y.paper.scarf, SCARVES[int(before_only[0])]), "只改装换围巾色")
	check(yard_button(y.paper.primary, "就这样啦"), "提交只改装")
	check(sim.days.purse.coins == coins0 and Wishes.rounds(sim) == rounds0, "只改装不发币、不推进轮次")
	check(Wishes.current(sim) == y.outfit and Wishes.current(sim) != before_only, "只改装仍保存新外观")
	check(yard_button(y.paper.primary, "回院子里"), "只改装后回院子")
	check(not y.active, "已退出后院")
	free_reward_flow(true, "心愿一")
	free_reward_flow(false, "心愿二")
	at_yard()
	y.begin(false)
	check(y.active and y.phase == y.Step.INVITE, "两次心愿后入口仍在")
	check(Wishes.hats(sim) == 3, "完成两轮后开放橘子帽")
	key(KEY_ESCAPE)
	check(not y.active, "退出后院")

func finish() -> void:
	for p in save_paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("NOTE 未测：合影拍照图形与相册画面（headless 中 take_photo 直接提示请在图形试玩中拍照）")
	print("NOTE 未测：morning 分场的围巾颜色显示（当前实现未读取 Snow.memory；仅验证 memory 跨存档保持与 hearth 雪景球/对白颜色）")
	print("SNOW_YARD ", checks, " checks ", failed, " failures")
	if g:
		g.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)

func run() -> void:
	var ud := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not ("--free-life" in flags) or not ud.contains("builds/verify/overnight25/yardt/"):
		print("FAIL 环境隔离不满足 display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(), " user_data=", OS.get_user_data_dir())
		quit(2)
		return
	g = load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save = fresh_save()
	sim = g.sim
	y = g.yard
	g.ui.motion_off = true
	spring_bath()
	spring_yard_and_cancel()
	spring_dress_and_reload()
	old_save_spring_continue()
	afterword_wish_pause()
	finish()
