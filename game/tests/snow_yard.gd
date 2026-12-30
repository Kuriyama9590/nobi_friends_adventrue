extends SceneTree
## 前院雪人《围巾借你一晚》独立后台回归：只读取 res://snow_street/life.tscn 的真实实现，
## 覆盖新版分步堆雪（滚球拍实、叠球、左右树枝、石眼、鼻子、石扣、围巾、装扮、合影入口）、
## 真实按键与触控拖动、多指/模拟事件去重、焦点丢失、阶段回退、裸头与旧档兼容、坏档不吞、
## daily 与 end 心愿发币和存档往返。通过故事纸签、前院纸签、手帐按钮和真实按键入口驱动；
## 不修改任何游戏代码。运行：--headless --audio-driver Dummy --path game --script res://tests/snow_yard.gd -- --free-life
## 隔离：APPDATA 指向 game/builds/verify/agent-front-yard/yardT/appdata；测试档仅写入该 user:// 目录。

const Wishes = preload("res://snow_street/snow_wishes.gd")
const Ribbon = preload("res://snow_street/snow_ribbon.gd")
const Stage = preload("res://snow_street/yard_stage.gd")
const Front = preload("res://snow_street/front_yard.gd")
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
	render()

func key(code: int, target: Node = null) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	if target and target.has_method("keypress"):
		target.call("keypress", e)
		return
	var handled: bool = y.active
	g._input(e)
	if not handled:
		g._unhandled_input(e)

func press_key(code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	g._input(e)

func release_key(code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = false
	g._input(e)

func tap_key(code: int) -> void:
	press_key(code)
	step(.03)
	release_key(code)
	step(.03)

func touch_at(index: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = down
	g._input(e)

func drag_index(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	g._input(e)

func mouse_click(button: Button) -> void:
	var pos: Vector2 = button.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	g._input(down)
	step(.03)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	g._input(up)
	step(.03)

func hold_roll(target: float, label: String) -> void:
	var ball: int = 0 if y.phase == y.Step.BODY else 1
	var start_phase = y.phase
	press_key(KEY_SPACE)
	var guard := 0
	while y.phase == start_phase and y.meter < target and guard < 800:
		step(.05)
		guard += 1
	release_key(KEY_SPACE)
	step(.05)
	check(y._sizes[ball] >= target - .05, "长按推雪到刻度 " + label)

func wait_real(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		pass


func mouse_press(pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = pos
	g._input(e)


func mouse_release(pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	e.position = pos
	g._input(e)


func mouse_move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.position = pos
	g._input(e)


## 从全新邀请推到左枝装配步，供试摆各分支复用。
func reach_placing(label: String) -> void:
	at_yard()
	y.begin(false)
	check(y.active, "试摆开局进入前院 " + label)
	if not y.active:
		return
	tap_key(KEY_SPACE)
	roll_gold("试摆大球 " + label)
	roll_gold("试摆小球 " + label)
	check(y.phase == y.Step.STACK, "试摆两球就绪 " + label)
	if y.phase == y.Step.STACK:
		check(yard_button(y.paper.primary, "放上去"), "试摆放上去 " + label)
	if y.phase == y.Step.LIFT:
		for _i in 200:
			step(.08)
			if y.phase != y.Step.LIFT:
				break
	check(y.phase == y.Step.LEFT_BRANCH, "试摆到达左枝 " + label)

func roll_gold(label: String) -> void:
	hold_roll(.885, label)
	check(y.phase in [y.Step.HEAD, y.Step.STACK], "金色区松手自动拍实 " + label)

func stack_and_assemble(label: String) -> void:
	check(y.phase == y.Step.STACK, "两球就绪等待叠球 " + label)
	yard_button(y.paper.primary, "放上去")
	if y.phase == y.Step.LIFT:
		for _i in 200:
			step(.08)
			if y.phase != y.Step.LIFT:
				break
	check(y.phase == y.Step.LEFT_BRANCH, "叠球进入左手步骤 " + label)
	var sm: Node3D = y.stage.snowman
	check(not sm._left.visible and not sm._right.visible and not sm._smile.visible
			and not sm._nose.visible and not sm._body_trim.visible, "装配开始各部件隐藏 " + label)
	check(yard_button(y.paper.primary, "插左树枝"), "按 插左树枝 " + label)
	step(.03)
	check(sm._left.visible and not sm._right.visible, "左枝点后现、右枝仍隐 " + label)
	check(yard_button(y.paper.primary, "插右树枝"), "按 插右树枝 " + label)
	step(.03)
	check(sm._right.visible and not sm._smile.visible, "右枝点后现、石脸仍隐 " + label)
	check(yard_button(y.paper.primary, "嵌石子"), "按 嵌石子 " + label)
	step(.03)
	check(sm._smile.visible and not sm._nose.visible, "石脸点后现、鼻仍隐 " + label)
	check(yard_button(y.paper.primary, "插胡萝卜"), "按 插胡萝卜 " + label)
	step(.03)
	check(sm._nose.visible and not sm._body_trim.visible, "鼻点后现、扣仍隐 " + label)
	check(yard_button(y.paper.primary, "按上石扣"), "按 按上石扣 " + label)
	step(.03)
	check(sm._body_trim.visible and sm._scarf_nodes.size() > 0 and not sm._scarf_nodes[0].visible,
				"扣点后现、巾仍隐 " + label)
	check(yard_button(y.paper.primary, "系上围巾"), "按 系上围巾 " + label)
	step(.03)
	check(sm._scarf_nodes.size() > 0 and sm._scarf_nodes[0].visible, "围巾点后可见 " + label)
	check(y.phase == y.Step.DRESS, "六步装完进入装扮 " + label)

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
	if shown != label and label not in shown and not (shown.begins_with("#") and SCARF_COLS.has(shown.trim_prefix("#")) and SCARVES[SCARF_COLS.find(shown.trim_prefix("#"))] == label):
		return false
	b.pressed.emit()
	return true

func fresh_save() -> String:
	var path := "user://verify_yard_%s_%d.cfg" % [str(Time.get_ticks_usec()), checks]
	save_paths.append(path)
	return path

func snow_diary() -> Array:
	var page: Dictionary = sim.days.diary.pages.get(sim.days.diary.day(sim), {})
	var lines: Array = page.get("lines", [])
	return lines.filter(func(line): return line.kind == "玩雪")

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
	for i in 5:
		sim.clear(i)
		var a: Dictionary = sim.people[i]
		a.zone = 0
		a.p = Front.LANDING[i]


func setup_spring() -> void:
	g.tale.begin()
	g.tale.reset()
	# 重置衣橱与支线时仍用这份生活档的钱包，保留已有购物余额。
	var balance:int=sim.bag.money
	check(sim.days.purse.restore(preload("res://snow_street/carrot_purse.gd").new().save()),"重置春夜衣橱")
	sim.bag.money=balance
	check(sim.days.purse.coins==balance and not sim.days.purse.unlocked,"主线保留共用余额，奖励仍锁定")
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
	check(g.tale.Routes.arrived(sim, "front_yard"), "主线先到前院，五只均已落位")
	check(g.camera.position.z > Stage.CENTER.z and g.camera.position.y > 2., "邀请镜头从院门一侧越过栅栏")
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
	check(not y.active, "标准泡汤不打开前院纸签")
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
	check(y.active and y.story and y.phase == y.Step.INVITE, "进入主线前院邀请")
	check(y.paper.primary.text == "一起滚雪球", "主线邀请按钮正确")
	check(y.stage.snowman.get_parent() == g.district.get_node("House") and y.stage.snowman.position == Stage.CENTER, "雪人挂在主宅外景前院")
	check(y.stage.snowman.is_visible_in_tree(), "邀请中雪人可见")
	check(yard_button(y.paper.primary, "一起滚雪球"), "点一起滚雪球")
	check(y.phase == y.Step.BODY and y.rules._open and y.rules._story, "开始滚大雪球")
	roll_gold("大雪球-取消前")
	check(y.phase == y.Step.HEAD, "进入滚小雪球")
	roll_gold("小雪球-取消前")
	check(y.phase == y.Step.STACK and y.rules._rolls.size() == 2, "两球完成进入叠球")
	check(yard_button(y.paper.leave, "先回去"), "取消不写雪人记录")
	check(not y.active and Wishes.current(sim).is_empty(), "取消不写雪人记录")
	check(snow_diary().is_empty(), "取消不写玩雪日记")
	render()
	check(g.tale.action == "bath" and g.tale.st.key == "spring", "取消后仍在 spring:0 可重选")
	render()
	check(g.tale.paper.visible and g.tale.paper.secondary.text == "先堆个雪人", "取消后分支按钮恢复")
	check(story_button("先堆个雪人"), "取消后可再次进入")
	check(y.active and y.phase == y.Step.INVITE and not y.rules._open, "第二次前院是新局")
	check(yard_button(y.paper.primary, "一起滚雪球"), "第二次开始滚球")
	roll_gold("大雪球-完整")
	roll_gold("小雪球-完整")
	stack_and_assemble("主线完整")
	check(Wishes.current(sim).is_empty(), "提交前尚无作品")


func spring_dress_and_reload() -> void:
	if y.phase != y.Step.DRESS:
		check(false, "主线已进入装扮阶段，实际=" + str(y.phase))
		return
	var old: Array = y.outfit.duplicate()
	var old_hat_label: String = "不戴帽子" if int(old[2]) < 0 else str(HATS[int(old[2])])
	check(yard_button(y.paper.scarf, SCARVES[int(old[0])]), "围巾换色按钮：" + SCARVES[int(old[0])])
	check(int(y.outfit[0]) == (int(old[0]) + 1) % 4, "围巾色已切换")
	check(yard_button(y.paper.face, FACES[int(old[1])]), "表情换色按钮：" + FACES[int(old[1])])
	check(int(y.outfit[1]) == (int(old[1]) + 1) % 3, "表情已切换")
	check(yard_button(y.paper.hat, old_hat_label), "帽子换色按钮：" + old_hat_label)
	var chosen: Array = y.outfit.duplicate()
	check(yard_button(y.paper.primary, "就这样啦"), "提交雪人")
	check(y.phase == y.Step.FINISH and Wishes.current(sim) == chosen, "提交后记录新作品")
	var notes := snow_diary()
	var face_words := ["眯着眼睛", "圆圆的眼睛", "眨了一下眼"]
	var hat_words := ["没戴帽子", "绒线帽", "小鹿角", "小橘子", "小黄桶"]
	check(notes.size() == 1 and notes[0].who == [0,1,2,3,4]
			and SCARVES[chosen[0]] in notes[0].detail
			and face_words[chosen[1]] in notes[0].detail
			and hat_words[chosen[2] + 1] in notes[0].detail,
			"五只、围巾、表情和帽子写入平安夜日记")
	var photo_count: int = sim.days.photos.size()
	check(yard_button(y.paper.secondary, "拍张合影"), "合影入口可用")
	check(y.active and y.layer.visible and not g.snapping and sim.days.photos.size() == photo_count, "无头拍照回到纸签，未生成空白相片")
	check(y.stage.focus == 1. and g.camera.position.z > 21., "拍照前已切到正面合影机位")
	for i in 5:
		var model: Node3D = g.art.models[i]
		var face: Vector3 = model.position + Vector3.UP * .75
		check(model.visible and g.camera.is_position_in_frustum(face), "合影第%d只在画面内" % i)
		check(model.global_basis.z.dot(g.camera.position - face) > 0., "合影第%d只朝向镜头" % i)
	check(g.camera.is_position_in_frustum(Stage.CENTER + Vector3.UP * 1.2), "雪人头部在合影范围内")
	check(Wishes.memory(sim) == int(chosen[0]), "首个主线围巾色写入 memory")
	var rec: Dictionary = sim.done.get("yard_snow", {})
	check(rec.get("keepsake", []) == [int(chosen[1]), int(chosen[2])],
			"首个主线 keepsake 记录表情帽子 " + str(rec.get("keepsake", [])))
	check(Wishes.memory_look(sim) == [int(chosen[0]), int(chosen[1]), int(chosen[2])],
			"memory_look 返回首晚留影")
	if y.phase != y.Step.FINISH:
		return
	check(yard_button(y.paper.primary, "一起去泡温泉"), "FINISH 回到温泉")
	check(not y.active and g.tale.wait_for == "bath" and sim.message == "已安排本队泡温泉", "主线回填泡汤队列")
	check(sim.done.get("tale_cue", "") == "spring:0", "spring 分支已标记")
	var memo := Wishes.memory(sim)
	var outfit := Wishes.current(sim)
	var path := fresh_save()
	check(sim.save_at(path), "保存主线后的状态")
	check(sim.done.has("yard_snow") and Wishes.current(sim) == outfit, "存档含前院作品")
	g.tale.reset()
	sim.days.tale.key = "hearth"
	sim.days.tale.line = 0
	sim.days.tale.away = false
	sim.done.erase("tale_cue")
	g.tale.go_to(true)
	check(g.tale.st.key == "hearth" and g.tale.st.line == 0, "进入 hearth 早晨")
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
	var sman: Node3D = globe._snowman
	check(is_instance_valid(sman) and sman.get_node("Belly/Scarf%d" % memo).visible,
			"球内围巾节点与昨晚一致")
	check(sman.get_node("Head/Face%d" % int(chosen[1])).visible, "球内表情为首晚表情")
	if int(chosen[2]) >= 0:
		check(sman.get_node("Head/Hat%d" % int(chosen[2])).visible, "球内帽子为首晚帽子")
	else:
		var any_hat := false
		for i in 4:
			any_hat = any_hat or sman.get_node("Head/Hat%d" % i).visible
		check(not any_hat, "球内保持裸头")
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
	check(snow_diary() == notes, "读档不重复写入日记")
	g.tale.loaded()
	step(.08)
	check(g.tale.st.key == "spring" and not g.tale.dawn.hearth.box.visible, "重载回到 spring 后不显示 hearth 雪景球")
	check(g.tale.wait_for == "bath" and not g.tale.moving and sim.people.all(func(a): return a.tasks[0].get("tale_pose","") == "spring"), "已选泡汤的旧档继续入池")
	reset_people()
	at_yard()
	y.begin(false)
	check(y.active and y.phase == y.Step.INVITE, "第二次重新打开前院")
	check(y.outfit == outfit, "旧档装扮带入前院")
	check(y.paper.primary.text == "重新堆一个" and y.paper.secondary.text == "只换装扮", "有作品的邀请按钮正确")
	check(yard_button(y.paper.leave, "先回去"), "退出保留原作品")
	check(not y.active and Wishes.current(sim) == outfit, "退出保留原作品")

func old_save_spring_continue() -> void:
	setup_spring()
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
		for _step in int(sizes[slot]) + 1:
			if int(y.outfit[slot]) == want:
				break
			var shown: String = SCARVES[int(y.outfit[slot])] if slot == 0 else names[slot][int(y.outfit[slot])]
			if int(y.outfit[slot]) < 0:
				shown = "不戴帽子"
			check(yard_button(btns[slot], shown), "调整" + slots[slot])
		check(int(y.outfit[slot]) == want, slots[slot] + "匹配心愿")


func switch_clock(label: String) -> void:
	# 暂停键在存档与设置内。先点开可见入口，不能用退场控件直接发信号改变时间。
	check(not g.ui.expanded and g.ui.visible and g.ui.page == "", label + "：探索界面")
	g.ui.toggle_menu()
	check(g.ui.drawer.change.is_visible_in_tree(), label + "：设置入口可见")
	g.ui.drawer.change.pressed.emit()
	check(g.ui.pause_button.is_visible_in_tree(), label + "：暂停或继续可见")
	g.ui.pause_button.pressed.emit()
	g.ui.toggle_menu()
	check(not g.ui.expanded and not g.ui.pause_button.is_visible_in_tree(), label + "：设置收起")

func free_reward_flow(want_bonus: bool, label: String) -> void:
	check(y.label() == "陪雪人玩" and y.nearby(), label + "：靠近前院入口")
	switch_clock(label)
	check(sim.pace == 0., label + "：进入前暂停")
	key(KEY_F)
	check(y.active and y.phase == y.Step.INVITE and not y.story, label + "：从前院邀请开始")
	check(yard_button(y.paper.primary, "重新堆一个"), label + "：开始重堆")
	if want_bonus:
		hold_roll(.885, label + "-球1")
	else:
		hold_roll(.74, label + "-球1")
		tap_key(KEY_2)
	check(y.phase == y.Step.HEAD, label + "：进入小雪球")
	if want_bonus:
		hold_roll(.885, label + "-球2")
	else:
		hold_roll(.74, label + "-球2")
		tap_key(KEY_2)
	check(y.phase == y.Step.STACK, label + "：两球完成叠球")
	stack_and_assemble(label)
	var wish: Dictionary = y.target
	dress_to(wish)
	var coins_before := int(sim.days.purse.coins)
	var rounds_before := Wishes.rounds(sim)
	check(yard_button(y.paper.primary, "就这样啦"), label + "：提交心愿")
	var expect := 4 if want_bonus else 3
	check(sim.days.purse.coins == coins_before + expect, label + "：发币 " + str(expect) + " 实际 " + str(sim.days.purse.coins - coins_before))
	check(Wishes.rounds(sim) == rounds_before + 1, label + "：心愿轮次推进")
	check("心愿达成" in y.result, label + "：提示心愿达成")
	check(not g.ui.pause_button.is_visible_in_tree() and sim.pace == 0., label + "：纸签不露设置键")
	g.ui.pause_button.pressed.emit()
	check(sim.pace == 0., label + "：隐藏键不穿透恢复时间")
	y.paper.primary.pressed.emit()
	y.paper.primary.pressed.emit()
	check(not y.active and sim.pace == 0., label + "：暂停时点完成离开纸签且仍暂停")
	check(sim.days.purse.coins == coins_before + expect, label + "：暂停或连点不重复给钱")
	switch_clock(label)
	check(sim.pace == 1., label + "：恢复时间")
	key(KEY_F)
	check(y.active and sim.days.purse.coins == coins_before + expect, label + "：退出后按 F 只打开入口不结算")
	key(KEY_ESCAPE)
	check(not y.active and sim.days.purse.coins == coins_before + expect, label + "：退出新局不重复给钱")
	var path := fresh_save()
	check(sim.save_at(path), label + "：保存奖励进度")
	check(sim.read_at(path), label + "：重载奖励进度")
	g.tale.loaded()
	render()
	check(sim.days.purse.coins == coins_before + expect and Wishes.rounds(sim) == rounds_before + 1, label + "：重载不补发")

func afterword_wish_pause() -> void:
	setup_graduated()
	check(g.ui.pause_button != null, "暂停按钮存在")
	switch_clock("手帐入口")
	check(sim.pace == 0., "手帐入口前暂停")
	switch_clock("手帐入口")
	check(sim.pace == 1., "恢复时间")
	g.ui.show_page("手帐")
	check(g.ui.page == "手帐" and g.ui.section_name == "约好了", "手帐打开在约好了")
	check(menu_button("去前院"), "手帐里的去前院按钮可点")
	check(y.walking and not y.active, "手帐入口先派五人去前院")
	g.ui.motion_off = false
	for _i in 1200:
		step(.08)
		if y.active:
			break
	check(y.active and not y.story and y.phase == y.Step.INVITE, "手帐入口到达前院并开局")
	check(g.tale.Routes.arrived(sim, "front_yard"), "分队伙伴到齐后才开局")
	check(y.paper.primary.text == "一起滚雪球" and not y.paper.secondary.visible, "没有旧作品时只显示重新堆")
	check(yard_button(y.paper.primary, "一起滚雪球"), "先堆一个基础雪人")
	roll_gold("大雪球-手帐")
	roll_gold("小雪球-手帐")
	stack_and_assemble("手帐首次")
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
	check(y.active and y.phase == y.Step.INVITE, "按 F 进入前院")
	check(y.paper.primary.text == "重新堆一个" and y.paper.secondary.text == "只换装扮", "第二次入口不消失")
	check(yard_button(y.paper.secondary, "只换装扮"), "选择只换装扮")
	check(y.phase == y.Step.DRESS and y.remake and y.rules._remake, "只改装进入装扮")
	var before_only: Array = y.outfit.duplicate()
	var diary_before := snow_diary()
	check(yard_button(y.paper.scarf, SCARVES[int(before_only[0])]), "只改装换围巾色")
	check(yard_button(y.paper.primary, "就这样啦"), "提交只改装")
	check(sim.days.purse.coins == coins0 and Wishes.rounds(sim) == rounds0, "只改装不发币、不推进轮次")
	check(Wishes.current(sim) == y.outfit and Wishes.current(sim) != before_only, "只改装仍保存新外观")
	check(snow_diary() == diary_before, "只换衣服不重复记录堆雪人")
	check(yard_button(y.paper.primary, "回院子里"), "只改装后回院子")
	check(not y.active, "已退出前院")
	free_reward_flow(true, "心愿一")
	free_reward_flow(false, "心愿二")
	at_yard()
	y.begin(false)
	check(y.active and y.phase == y.Step.INVITE, "两次心愿后入口仍在")
	check(Wishes.hats(sim) == 3, "完成两轮后开放橘子帽")
	key(KEY_ESCAPE)
	check(not y.active, "退出前院")


func input_gesture_checks() -> void:
	setup_graduated()
	g.ui.motion_off = true
	at_yard()
	y.begin(false)
	check(y.active and y.phase == y.Step.INVITE, "手势回归进入邀请")
	tap_key(KEY_SPACE)
	check(y.phase == y.Step.BODY, "空格开始滚大雪球")
	var idle0: float = y.meter
	step(1.)
	check(y.meter == idle0, "空闲不涨")
	tap_key(KEY_SPACE)
	check(absf(y.meter - .12) < .021, "短推一次幅度 " + str(y.meter))
	var after_tap: float = y.meter
	step(1.)
	check(y.meter == after_tap, "短推松手停手")
	press_key(KEY_SPACE)
	for _i in 20:
		step(.05)
	release_key(KEY_SPACE)
	step(.05)
	check(y.meter > after_tap + .1, "长按持续增长 " + str(y.meter))
	var after_hold: float = y.meter
	step(1.)
	check(y.meter == after_hold, "长按松手停手")
	var mark: Vector2 = y._mark
	touch_at(0, mark, true)
	step(.03)
	check(y._gesture == y.Gesture.ROLL, "触点进入滚动")
	drag_index(0, mark + Vector2(40., 0.))
	step(.03)
	check(y.meter > after_hold, "拖动滚动增长")
	touch_at(0, mark + Vector2(40., 0.), false)
	step(.03)
	check(y.phase == y.Step.BODY, "滚动未到拍实线不结球")
	press_key(KEY_SPACE)
	var guard := 0
	while y.meter < .74 and guard < 800:
		step(.05)
		guard += 1
	release_key(KEY_SPACE)
	step(.05)
	check(y.meter >= .7, "长按超过拍实线 " + str(y.meter))
	tap_key(KEY_2)
	check(y.phase == y.Step.HEAD and y.rules.good_count() == 0, "拍实键结球且中段不算好球")
	check(absf(y.meter) < .001, "换球后刻度清零")
	# 触控后接鼠标：按真实时间等过 350ms 防串触窗口。
	var wait0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wait0 < 420:
		pass
	mouse_click(y.paper.primary)
	check(absf(y.meter - .14) < .03, "鼠标点主按钮短推 " + str(y.meter))
	hold_roll(.885, "手势回归-球2")
	check(y.phase == y.Step.STACK and y.rules.good_count() == 1, "金区球计数")
	var mark_head: Vector2 = y._mark
	touch_at(1, mark_head, true)
	step(.03)
	check(y._gesture == y.Gesture.STACK, "触点进入叠球")
	touch_at(2, mark_head + Vector2(120., 40.), true)
	step(.03)
	check(y._pointer == 1 and y._gesture == y.Gesture.STACK, "第二指不接管手势")
	drag_index(2, mark_head + Vector2(300., 80.))
	step(.03)
	check(y.phase == y.Step.STACK and y._gesture == y.Gesture.STACK, "非活动指拖动被忽略")
	touch_at(2, mark_head + Vector2(300., 80.), false)
	step(.03)
	check(y.phase == y.Step.STACK, "非活动指抬起被忽略")
	touch_at(1, mark_head + Vector2(700., 500.), false)
	step(.03)
	check(y.phase == y.Step.STACK, "错误落点不叠球")
	tap_key(KEY_SPACE)
	check(y.phase == y.Step.LIFT or y.phase == y.Step.LEFT_BRANCH, "键盘放上去进入抬起或左手")
	if y.phase == y.Step.LIFT:
		for _i in 200:
			step(.08)
			if y.phase != y.Step.LIFT:
				break
	check(y.phase == y.Step.LEFT_BRANCH, "抬起完成进入左手")
	touch_at(3, y._mark, true)
	step(.03)
	check(y._gesture == y.Gesture.PLACE, "触点进入安放")
	g.get_window().focus_exited.emit()
	step(.03)
	check(y._touches.is_empty() and y._gesture == y.Gesture.NONE, "焦点丢失清空触点手势")
	touch_at(3, y._mark, false)
	step(.03)
	check(y.phase == y.Step.LEFT_BRANCH, "焦点丢失后残键不误安放")
	touch_at(4, y._mark, true)
	step(.03)
	touch_at(4, y._mark, false)
	step(.03)
	check(y.phase == y.Step.RIGHT_BRANCH, "触控正确落点插左枝")
	check(y.stage.snowman._left.visible, "左枝插后可见")
	touch_at(5, y._mark, true)
	step(.03)
	touch_at(5, y._mark + Vector2(600., 0.), false)
	step(.03)
	check(y.phase == y.Step.RIGHT_BRANCH, "触控错误落点不安放")
	touch_at(6, y._mark, true)
	step(.03)
	touch_at(6, y._mark, false)
	step(.03)
	check(y.phase == y.Step.EYES and y.stage.snowman._right.visible, "右枝插后进入石眼")
	check(not y.stage.snowman._smile.visible, "石眼步骤石脸未现")
	var emu := InputEventScreenTouch.new()
	emu.device = InputEvent.DEVICE_ID_EMULATION
	emu.index = 1
	emu.position = y._mark
	emu.pressed = true
	g._input(emu)
	step(.03)
	check(y._touches.is_empty() and y._pointer == y.NO_POINTER, "模拟事件被忽略")
	tap_key(KEY_Z)
	check(y.phase == y.Step.RIGHT_BRANCH, "回退到右枝")
	check(y.stage.snowman._left.visible and not y.stage.snowman._right.visible,
			"回退后左枝仍在、右枝未现")
	check(not y.stage.snowman._smile.visible, "石眼前石脸未现")
	tap_key(KEY_SPACE)
	tap_key(KEY_SPACE)
	check(y.phase == y.Step.NOSE, "石眼确认进入鼻子")
	check(y.stage.snowman._smile.visible and not y.stage.snowman._nose.visible, "石脸已现鼻子未插")
	tap_key(KEY_SPACE)
	check(y.phase == y.Step.STONES and y.stage.snowman._nose.visible
			and not y.stage.snowman._body_trim.visible, "鼻插后可见、扣点前仍隐")
	tap_key(KEY_Z)
	check(y.phase == y.Step.NOSE and not y.stage.snowman._nose.visible, "回退后鼻隐")
	tap_key(KEY_SPACE)
	tap_key(KEY_SPACE)
	check(y.phase == y.Step.SCARF, "石扣确认进入围巾")
	check(y.stage.snowman._body_trim.visible and not y.stage.snowman._scarf_nodes[0].visible, "石扣已现围巾未系")
	tap_key(KEY_SPACE)
	check(y.phase == y.Step.DRESS and y.outfit == [0, 1, -1], "完整步骤进入装扮默认裸头")
	check(y.stage.snowman._scarf_nodes.size() > 0 and y.stage.snowman._scarf_nodes[0].visible,
			"围巾系上后可见")
	for part: String in ["TwigLeft", "TwigRight"]:
		var twig: Node3D = y.stage.snowman.belly.get_node(part)
		check(is_instance_valid(twig) and twig.global_position.distance_to(y.stage.snowman.belly.global_position) > .001, "挂点偏移 " + part)
	var carrot: Node3D = y.stage.snowman.head.get_node("Carrot")
	check(carrot.global_position.distance_to(y.stage.snowman.head.global_position) > .001, "鼻子挂点偏移")
	tap_key(KEY_ESCAPE)
	check(not y.active, "手势回归退出前院")


## 试摆回归：按住金圈或主按钮 0.12 秒只预览零件，不写档不推进，圈外松手收回。
func try_piece_checks() -> void:
	setup_graduated()
	sim.done["yard_snow"] = {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": -1, "rounds": 1, "bare": true}
	var record_txt := str(sim.done.get("yard_snow", {}))
	var diary_before := snow_diary().size()
	g.ui.motion_off = true
	reach_placing("触屏按住")
	if not y.active:
		return
	var sm: Node3D = y.stage.snowman
	step(.05)
	var mark0: Vector2 = y._mark
	var belly0: Vector3 = sm.belly.global_position
	var head0: Vector3 = sm.head.global_position
	check(not sm._left.visible, "左枝试摆前隐藏")
	touch_at(10, mark0, true)
	step(.04)
	check(y._gesture == y.Gesture.PLACE and y._pointer == 10, "触屏主指进入安放手势")
	check(y._hold < y.TRY_DELAY and not sm._left.visible, "按住不足 0.12 秒不试摆")
	check(y.phase == y.Step.LEFT_BRANCH, "试摆等待期不推进步骤")
	for _i in 3:
		step(.05)
	check(y._hold >= y.TRY_DELAY, "握持时长累计到阈值")
	check(sm._left.visible, "试摆左枝预览出现")
	check(y.phase == y.Step.LEFT_BRANCH, "试摆不推进步骤")
	check(not sm._right.visible and not sm._smile.visible and not sm._nose.visible,
			"试摆只出现本步零件")
	check(sm.belly.global_position.distance_to(belly0) < .001
			and sm.head.global_position.distance_to(head0) < .001, "试摆不挪雪人挂点")
	check(not y.paper._guide.is_finite(), "试摆中金圈隐藏（当前行为）")
	check(y._mark.distance_to(mark0) < .5, "试摆中目标锁定最初触点")
	check(y.paper._held == null, "金圈试摆不点亮按钮")
	drag_index(10, mark0 + Vector2(18., 10.))
	step(.05)
	check(sm._left.visible and y._gesture == y.Gesture.PLACE, "圈内小幅移动保持试摆")
	check(y._mark.distance_to(mark0) < .5, "圈内小幅移动目标不漂移")
	drag_index(10, mark0 + Vector2(240., 0.))
	step(.05)
	check(not sm._left.visible, "移出金圈试摆收回")
	check(y.phase == y.Step.LEFT_BRANCH and y._gesture == y.Gesture.PLACE, "移出不推进仍按住")
	drag_index(10, mark0)
	step(.05)
	check(sm._left.visible, "移回金圈试摆恢复")
	tap_key(KEY_Z)
	check(y.phase == y.Step.LEFT_BRANCH, "按住期间回退键被忽略")
	touch_at(11, mark0 + Vector2(320., 220.), true)
	step(.03)
	check(y._pointer == 10 and y._gesture == y.Gesture.PLACE and sm._left.visible, "副指不接管试摆")
	touch_at(11, mark0 + Vector2(320., 220.), false)
	step(.03)
	check(y._pointer == 10, "副指抬起被忽略")
	touch_at(10, mark0, false)
	step(.05)
	check(y.phase == y.Step.RIGHT_BRANCH, "圈内松手提交进入右枝")
	check(sm._left.visible and not sm._right.visible, "提交后左枝保留右枝未现")
	check(y._gesture == y.Gesture.NONE and y.paper._held == null, "提交后手势与高亮清空")
	var mark1: Vector2 = y._mark
	touch_at(12, mark1, true)
	for _i in 3:
		step(.05)
	check(sm._right.visible, "右枝步骤试摆预览双枝")
	g.get_window().focus_exited.emit()
	step(.03)
	check(y._touches.is_empty() and y._gesture == y.Gesture.NONE, "焦点丢失清空触点")
	check(not sm._right.visible, "焦点丢失试摆收回")
	check(y.phase == y.Step.RIGHT_BRANCH, "焦点丢失不推进步骤")
	touch_at(12, mark1, false)
	step(.03)
	check(y.phase == y.Step.RIGHT_BRANCH, "焦点丢失后残键不误提交")
	wait_real(420)
	var mark2: Vector2 = y._mark
	mouse_press(mark2)
	step(.04)
	check(y._pointer == y.MOUSE and y._gesture == y.Gesture.PLACE, "鼠标进入安放手势")
	for _i in 3:
		step(.05)
	check(sm._right.visible, "鼠标按住试摆右枝")
	mouse_move(mark2 + Vector2(520., 0.))
	step(.05)
	check(not sm._right.visible, "鼠标移出试摆收回")
	mouse_move(mark2)
	step(.05)
	check(sm._right.visible, "鼠标移回试摆恢复")
	mouse_release(mark2 + Vector2(520., 0.))
	step(.05)
	check(y.phase == y.Step.RIGHT_BRANCH and y._gesture == y.Gesture.NONE, "鼠标圈外松手不提交")
	mouse_press(mark2)
	for _i in 3:
		step(.05)
	check(sm._right.visible, "鼠标再次按住试摆")
	g.get_window().mouse_exited.emit()
	step(.03)
	check(y._gesture == y.Gesture.NONE and not sm._right.visible, "鼠标离开窗口收回")
	mouse_release(mark2)
	step(.03)
	check(y.phase == y.Step.RIGHT_BRANCH, "鼠标离开窗口后不提交")
	mouse_press(mark2)
	for _i in 3:
		step(.05)
	mouse_release(mark2)
	step(.05)
	check(y.phase == y.Step.EYES and sm._left.visible and sm._right.visible, "鼠标圈内松手提交进入石眼")
	var btn: Vector2 = y.paper.primary.get_global_rect().get_center()
	check(not sm._smile.visible, "石眼阶段石脸仍隐")
	mouse_press(btn)
	step(.04)
	check(y._gesture == y.Gesture.BUTTON and y._button == y.paper.primary, "主按钮进入按钮手势")
	check(y.paper._held == y.paper.primary, "按钮按下点亮主按钮")
	check(not sm._smile.visible, "按钮按住不足时长不试摆")
	for _i in 3:
		step(.05)
	check(sm._smile.visible and not sm._nose.visible, "主按钮按住试摆石脸")
	check(y.phase == y.Step.EYES, "按钮试摆不推进步骤")
	mouse_move(btn + Vector2(180., 0.))
	step(.05)
	check(not sm._smile.visible, "按钮试摆移出按钮收回")
	mouse_move(btn)
	step(.05)
	check(sm._smile.visible, "按钮试摆移回按钮恢复")
	mouse_release(btn + Vector2(180., 0.))
	step(.05)
	check(y.phase == y.Step.EYES and y.paper._held == null, "按钮外松手不提交")
	if y.paper.secondary.visible:
		var sb: Vector2 = y.paper.secondary.get_global_rect().get_center()
		mouse_press(sb)
		for _i in 3:
			step(.05)
		check(y._button == y.paper.secondary and not sm._nose.visible, "副按钮按住不试摆")
		mouse_release(sb)
		step(.05)
		check(y.phase == y.Step.EYES, "副按钮松手不推进")
	mouse_press(btn)
	for _i in 3:
		step(.05)
	mouse_release(btn)
	step(.05)
	check(y.phase == y.Step.NOSE and sm._smile.visible, "按钮圈内松手提交进入鼻子")
	var mark3: Vector2 = y._mark
	touch_at(13, mark3, true)
	for _i in 3:
		step(.05)
	check(sm._nose.visible and not sm._body_trim.visible, "鼻子试摆预览胡萝卜")
	check(y.phase == y.Step.NOSE and y.paper._held == null, "鼻子试摆不推进且不点亮按钮")
	touch_at(13, mark3, false)
	step(.05)
	check(y.phase == y.Step.STONES and sm._nose.visible, "鼻子松手提交")
	tap_key(KEY_Z)
	check(y.phase == y.Step.NOSE and not sm._nose.visible, "回退撤销鼻子")
	press_key(KEY_SPACE)
	step(.05)
	check(y.phase == y.Step.STONES, "键盘空格直接提交进入石扣")
	for _i in 4:
		step(.05)
	check(y.phase == y.Step.STONES, "键盘长按不重复推进也不试摆")
	release_key(KEY_SPACE)
	step(.05)
	tap_key(KEY_Z)
	check(y.phase == y.Step.NOSE, "再次回退到鼻子")
	touch_at(14, y._mark, true)
	for _i in 3:
		step(.05)
	touch_at(14, y._mark, false)
	step(.05)
	check(y.phase == y.Step.STONES and sm._nose.visible, "回退后触屏试摆提交正常")
	var mark4: Vector2 = y._mark
	touch_at(15, mark4, true)
	for _i in 3:
		step(.05)
	check(sm._body_trim.visible and not sm._scarf_nodes[y.outfit[0]].visible, "石扣试摆预览")
	touch_at(15, mark4 + Vector2(340., 0.), false)
	step(.05)
	check(y.phase == y.Step.STONES and not sm._body_trim.visible, "石扣圈外松手取消")
	touch_at(16, y._mark, true)
	for _i in 3:
		step(.05)
	touch_at(16, y._mark, false)
	step(.05)
	check(y.phase == y.Step.SCARF and sm._body_trim.visible, "石扣圈内松手提交")
	var scarf_i: int = y.outfit[0]
	touch_at(17, y._mark, true)
	for _i in 3:
		step(.05)
	check(sm._scarf_nodes[scarf_i].visible, "围巾试摆预览旧作品围巾")
	check(y.phase == y.Step.SCARF, "围巾试摆不推进步骤")
	touch_at(17, y._mark + Vector2(300., 260.), false)
	step(.05)
	check(y.phase == y.Step.SCARF and not sm._scarf_nodes[scarf_i].visible, "围巾圈外松手取消")
	tap_key(KEY_ESCAPE)
	check(not y.active, "试摆局中退出前院")
	check(str(sim.done.get("yard_snow", {})) == record_txt, "试摆全程不写雪人记录")
	check(snow_diary().size() == diary_before, "试摆全程不写日记")
	check(Wishes.current(sim) == [2, 1, -1], "旧作品读回不变")
	g.ui.motion_off = false
	reach_placing("普通动效重进")
	if y.active and y.phase == y.Step.LEFT_BRANCH:
		var sm2: Node3D = y.stage.snowman
		check(y.stage.low == false, "重进后恢复普通动效")
		var mark6: Vector2 = y._mark
		touch_at(18, mark6, true)
		for _i in 3:
			step(.05)
		check(sm2._left.visible, "普通动效试摆有效")
		touch_at(18, mark6, false)
		step(.05)
		check(y.phase == y.Step.RIGHT_BRANCH, "普通动效松手提交")
		tap_key(KEY_ESCAPE)
		check(not y.active, "普通动效局退出")
	g.ui.motion_off = true

func bare_and_old_save() -> void:
	setup_graduated()
	sim.done["yard_snow"] = {"v": 1, "scarf": 2, "face": 1, "hat": 0, "memory": -1, "rounds": 1, "bare": true}
	check(Wishes.current(sim) == [2, 1, -1], "裸头旧档读回帽位 -1")
	check(Wishes.rounds(sim) == 1 and Wishes.hats(sim) == 2, "裸头旧档轮次与帽子数")
	at_yard()
	key(KEY_F)
	check(y.active and y.phase == y.Step.INVITE, "裸头旧档进入邀请")
	check(y.paper.primary.text == "重新堆一个" and y.paper.secondary.text == "只换装扮", "裸头旧档按钮正确")
	check(yard_button(y.paper.secondary, "只换装扮"), "裸头旧档只换装")
	check(y.phase == y.Step.DRESS and y.outfit == [2, 1, -1], "只换装带入裸头装扮")
	var bare_coins := int(sim.days.purse.coins)
	check(yard_button(y.paper.primary, "就这样啦"), "裸头只换装提交")
	check(Wishes.current(sim) == [2, 1, -1] and bool(sim.done["yard_snow"].get("bare", false)), "裸头提交保持 bare")
	check(int(sim.done["yard_snow"]["hat"]) == 0, "裸头落盘帽位固定 0")
	check(sim.days.purse.coins == bare_coins and Wishes.rounds(sim) == 1, "只换装不发币不推进")
	check(yard_button(y.paper.primary, "回院子里"), "裸头只换装退出")
	check(not y.active, "裸头只换装关闭")
	setup_graduated()
	sim.done["yard_snow"] = {"v": 1, "scarf": 1, "face": 0, "hat": 1, "memory": 1, "rounds": 0}
	check(Wishes.current(sim) == [1, 0, 1], "五字段旧档读回")
	at_yard()
	key(KEY_F)
	check(yard_button(y.paper.primary, "重新堆一个"), "五字段旧档重堆")
	roll_gold("大雪球-旧档")
	roll_gold("小雪球-旧档")
	stack_and_assemble("旧档重堆")
	tap_key(KEY_E)
	check(y.outfit == [0, 1, 0], "换上绒线帽 " + str(y.outfit))
	check(yard_button(y.paper.primary, "就这样啦"), "旧档重堆提交")
	check(Wishes.current(sim) == [0, 1, 0] and not sim.done["yard_snow"].has("bare"), "普通帽位写入无 bare")
	check(Wishes.memory(sim) == 1, "非主线不覆盖旧 memory")
	check(sim.done["yard_snow"].get("keepsake", []).is_empty(), "非主线不写 keepsake")
	check(yard_button(y.paper.primary, "回院子里"), "旧档重堆退出")

func keepsake_guard() -> void:
	var rec: Dictionary = sim.done.get("yard_snow", {})
	var memo := int(rec.get("memory", -1))
	var keep: Array = rec.get("keepsake", [])
	check(memo >= 0 and keep.size() == 2, "守卫前提：首晚留影已写 " + str(keep))
	if memo < 0 or keep.size() != 2:
		return
	var look: Array = Wishes.memory_look(sim)
	check(look == [memo, int(keep[0]), int(keep[1])], "守卫读取 memory_look " + str(look))
	# 院子重堆：换个装扮提交，留影不变。
	at_yard()
	y.begin(false)
	check(y.active and y.phase == y.Step.INVITE, "守卫重堆进入邀请")
	check(yard_button(y.paper.primary, "重新堆一个"), "守卫重堆开始")
	roll_gold("大雪球-守卫")
	roll_gold("小雪球-守卫")
	stack_and_assemble("守卫重堆")
	var cur: Array = Wishes.current(sim)
	var rebuild_look: Array = [(int(cur[0]) + 1) % 4, (int(cur[1]) + 1) % 3, -1]
	dress_to({"scarf": rebuild_look[0], "face": rebuild_look[1], "hat": -1})
	check(yard_button(y.paper.primary, "就这样啦"), "守卫重堆提交")
	check(Wishes.current(sim) == rebuild_look, "守卫重堆保存新外观")
	check(Wishes.memory(sim) == memo and Wishes.memory_look(sim) == look, "重堆不覆盖首晚留影")
	check(yard_button(y.paper.primary, "回院子里"), "守卫重堆回院子")
	check(not y.active, "守卫重堆退出")
	# 只换装扮。
	at_yard()
	y.begin(false)
	check(y.active and y.phase == y.Step.INVITE, "守卫只换装进入邀请")
	check(yard_button(y.paper.secondary, "只换装扮"), "守卫进入只换装")
	var only_look: Array = [(int(rebuild_look[0]) + 1) % 4, int(rebuild_look[1]), -1]
	dress_to({"scarf": only_look[0], "face": -1, "hat": -1})
	check(yard_button(y.paper.primary, "就这样啦"), "守卫只换装提交")
	check(Wishes.current(sim) == only_look and Wishes.memory_look(sim) == look, "只换装不覆盖首晚留影")
	check(yard_button(y.paper.primary, "回院子里"), "守卫只换装回院子")
	check(not y.active, "守卫只换装退出")
	# 主线交过雪人后不得重开主线前院；不重触发本身也要测。
	var saved: Dictionary = sim.done.get("yard_snow", {}).duplicate(true)
	sim.done.erase("yard_snow")
	setup_spring()
	sim.done["yard_snow"] = saved
	check(Wishes.memory_look(sim) == look, "重走前留影仍在")
	var branch: bool = story_button("先堆个雪人")
	check(not branch or not y.active, "主线已交作品不再重开主线前院")
	check(not y.active, "主线不重触发不启动前院会话")
	check(Wishes.memory(sim) == memo and Wishes.memory_look(sim) == look, "主线不重触发留影不变")
	check(sim.done["yard_snow"] == saved, "主线不重触发记录不变")


func bad_record_kept() -> void:
	setup_graduated()
	var broken := {"v": 2, "scarf": 0, "face": 0, "hat": 0, "memory": -1, "rounds": 0}
	sim.done["yard_snow"] = broken.duplicate()
	var diary_before := snow_diary()
	check(Wishes.current(sim).is_empty() and Wishes.rounds(sim) == 0, "坏档按空档只读")
	check(Wishes.hats(sim) == 2, "坏档帽子数仍安全")
	at_yard()
	key(KEY_F)
	check(y.active and y.phase == y.Step.INVITE, "坏档仍可开局")
	check(y.paper.primary.text == "一起滚雪球", "坏档按无作品入口")
	check(yard_button(y.paper.primary, "一起滚雪球"), "坏档开局滚球")
	tap_key(KEY_ESCAPE)
	check(not y.active, "坏档取消退出")
	check(sim.done["yard_snow"] == broken, "取消不覆盖坏档")
	check(snow_diary() == diary_before, "坏档会话不写日记")
	at_yard()
	key(KEY_F)
	check(y.active and y.phase == y.Step.INVITE, "坏档会话可再开局")
	check(y.label() == "堆个雪人", "坏档入口文案按无作品")
	tap_key(KEY_ESCAPE)
	check(not y.active, "坏档再开局可退出")

func daily_key_wish() -> void:
	setup_graduated()
	sim.days.tale.key = "daily"
	at_yard()
	key(KEY_F)
	check(y.active and y.phase == y.Step.INVITE, "daily 档进入邀请")
	check(yard_button(y.paper.primary, "一起滚雪球"), "daily 档开始")
	roll_gold("大雪球-daily")
	roll_gold("小雪球-daily")
	stack_and_assemble("daily")
	var wish: Dictionary = y.target
	check(not wish.is_empty(), "daily 档带心愿目标")
	dress_to(wish)
	var coins_before := int(sim.days.purse.coins)
	check(yard_button(y.paper.primary, "就这样啦"), "daily 档提交")
	check(sim.days.purse.coins == coins_before + 4 and Wishes.rounds(sim) == 1, "daily 档匹配发币并推进")
	check("心愿达成" in y.result, "daily 档提示达成")
	check(yard_button(y.paper.primary, "回院子里"), "daily 档退出")
	check(not y.active, "daily 档关闭")

func transition_checks() -> void:
	setup_spring()
	g.ui.motion_off = false
	g.tale.reset()
	check(g.tale.Routes.go(sim, "photo", true), "从合影站位出发")
	g.tale.go_to(false)
	check(g.tale.moving and g.tale.station() == "front_yard", "合影后走向前院")
	for _i in 600:
		step(.08)
		if not g.tale.moving:
			break
	check(g.tale.action == "bath" and g.tale.Routes.arrived(sim, "front_yard"), "五只实走穿过玄关到前院")
	check(story_button("先堆个雪人"), "实走后开始堆雪人")
	y.advance()
	y.advance()
	g.tale.leave()
	check(not y.active and not y.rules._open and not y.layer.visible and g.ui.visible, "中断故事还原互动和界面")
	check(Wishes.current(sim).is_empty(), "中断不提交半成品")
	g.tale.resume()
	render()
	check(g.tale.action == "bath" and not y.active, "继续故事回到前院选择")
	check(story_button("直接泡温泉"), "直接泡汤入队")
	var visited: Array = []
	for _i in 900:
		step(.08)
		var zone: int = sim.actor().zone
		if zone not in visited:
			visited.append(zone)
		if g.tale.talking:
			break
	check(visited == [0, 1, 3], "前院经客厅去后院温泉 " + str(visited))
	check(g.tale.talking and sim.people.all(func(a): return a.busy.begins_with("泡澡")), "等五只入水再开始对白")
	for _i in 6:
		if g.tale.talking:
			g.tale.line_done()
	for _i in 900:
		step(.08)
		if g.tale.st.key == "pages" and g.tale.talking:
			break
	check(g.tale.st.key == "pages" and sim.people.all(func(a): return a.zone == 1 and a.busy == ""), "泡完上岸回客厅读绘本")

func legacy_arrival() -> void:
	setup_spring()
	g.ui.motion_off = false
	check(g.tale.Routes.go(sim, "spring", true), "模拟旧档停在后院温泉边")
	var path := fresh_save()
	check(sim.save_at(path), "写入旧版 spring:0")
	check(sim.read_at(path), "读回旧版 spring:0")
	g.tale.loaded()
	check(g.tale.moving and g.tale.station() == "front_yard", "旧档未选分支时改走前院")
	for _i in 600:
		step(.08)
		if not g.tale.moving:
			break
	check(g.tale.action == "bath" and g.tale.Routes.arrived(sim, "front_yard"), "旧档可在前院再次选择")
	check(story_button("先堆个雪人"), "旧档可开始堆雪人")
	y.advance()
	key(KEY_ESCAPE)
	check(not y.active and g.tale.action == "bath", "Esc 取消后可继续泡汤")
	g.tale.reset()
	check(g.tale.Routes.go(sim, "photo", true) and g.tale.Routes.go(sim, "spring", false), "模拟旧版合影后在途")
	sim.update(.08, Vector2.ZERO, true)
	check(sim.save_at(path) and sim.read_at(path), "读回旧版在途任务")
	g.tale.loaded()
	check(g.tale.moving and sim.people.all(func(a): return a.tasks[0].get("tale_route", "") == "front_yard"), "原温泉集合改为前院集合")
	for _i in 600:
		step(.08)
		if not g.tale.moving:
			break
	check(g.tale.action == "bath" and g.tale.Routes.arrived(sim, "front_yard"), "旧版在途档到达前院选择")
	setup_graduated()
	for i in 5:
		sim.queue(i, 3, Vector2(8., -4.5), "去后院堆雪人")
	check(sim.save_at(path) and sim.read_at(path), "读回旧版自由活动邀约")
	g.tale.loaded()
	check(y.walking and sim.people.all(func(a): return a.tasks[0].z == 0 and a.tasks[0].label == y.JOB), "旧邀约迁移到前院")
	for _i in 1200:
		step(.08)
		if y.active:
			break
	check(y.active and not y.story and g.tale.Routes.arrived(sim, "front_yard"), "旧邀约抵达前院开局")
	y.close()

func finish() -> void:
	for p in save_paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("NOTE 未测：headless 中 take_photo 不生成相册图形；实际合影画面由隔离渲染批 views-5426abba2a954fa7bb029e6e9a83a71d 覆盖。")
	print("NOTE 未测：morning 分场的围巾颜色显示（当前实现未读取 Snow.memory；仅验证 memory 跨存档保持与 hearth 雪景球/对白颜色）。")
	print("NOTE 未测：试摆的真机触摸、手指抖动与多指同时试摆；画面构图与金圈遮挡由隔离 GPU 批覆盖。")
	print("SNOW_YARD ", checks, " checks ", failed, " failures")
	if g:
		g.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)

func run() -> void:
	var ud := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or not ("--free-life" in flags) or not ud.contains("builds/verify/agent-front-yard/yardt/"):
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
	keepsake_guard()
	old_save_spring_continue()
	input_gesture_checks()
	try_piece_checks()
	bare_and_old_save()
	bad_record_kept()
	afterword_wish_pause()
	daily_key_wish()
	transition_checks()
	legacy_arrival()
	finish()
