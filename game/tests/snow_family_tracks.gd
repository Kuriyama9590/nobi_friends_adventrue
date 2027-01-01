extends SceneTree
## 串行无头样片。只在隔离工程的测试用户目录写模拟档，绝不读生活槽位。
const Sim = preload("res://snow_street/life_state.gd")
const Tracks = preload("res://snow_street/family_tracks.gd")
const SLOT := "user://test_family_tracks.cfg"
var sim: Sim
var tracks: Tracks
var paths: Array
var checks := 0
var failures := 0

## 复用模块纸签按钮和回调。容器只承接信号，不打开窗口或伪造快门。
class Sheet extends RefCounted:
	var sim
	var tracks
	var phone := true
	var page := Tracks.TITLE
	var content := VBoxContainer.new()
	var game:
		get: return self
	var ui:
		get: return self
	var snapping := false
	var art := {"dots": []}
	var yard := {"active": false}
	var words := ""

	func confirming_save() -> bool: return false
	func managing_saves() -> bool: return false
	func show_page(target: String) -> void: page = target
	func header(text: String) -> void: words += text
	func notice(text: String) -> void: words = text
	func button(parent, text: String, fn: Callable, _active: bool, _size: int) -> Button:
		var b := Button.new()
		parent.add_child(b)
		b.text = text
		b.pressed.connect(fn)
		return b

	func rebuild() -> void:
		page = Tracks.TITLE
		words = ""
		for child in content.get_children():
			content.remove_child(child)
			child.queue_free()
		tracks.page(self)

	func press(text: String) -> bool:
		for b in content.get_children():
			if b.text == text and b.custom_minimum_size.y >= 72.:
				b.pressed.emit()
				return true
		return false

func _initialize() -> void:
	var user := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "/builds/verify/" in user or "--isolated" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", reason)

func fresh() -> void:
	sim = Sim.new(paths)
	sim.days.tale.key = "daily"
	sim.days.purse.unlock()
	sim.teams = [[0], [1], [2, 3], [4]]
	sim.people[0].p = Tracks.GATE
	sim.people[1].p = Vector2(15.2, 22.5)
	for i in range(2, 5): sim.people[i].p = Vector2(6. + i, 23.)
	tracks = Tracks.new()

func tick(dir := Vector2.ZERO, dt := .05) -> void:
	sim.tracks_occupant = tracks.occupant(sim)
	sim.update(dt, dir, true)
	sim.tracks_occupant = -1
	tracks.step(sim)

func walk(to: Vector2) -> bool:
	for i in 240:
		var d: Vector2 = to - sim.actor().p
		if d.length() < .04:
			tick()
			return true
		tick(d.limit_length(.1375) / .05)
	return false

func reveal(dt := .05) -> void:
	var steps := PackedVector2Array()
	var valid := true
	var before: Vector2 = sim.people[1].p
	var stand: Vector2 = sim.actor().p
	for i in 600:
		tick(Vector2.ZERO, dt)
		var p: Vector2 = sim.people[1].p
		if before != p:
			steps.append(p)
			valid = valid and sim.nav.clear(0, before, p) and before.distance_to(p) <= dt * Tracks.STEP + .0002
		before = p
		if p == Tracks.HIDE or not tracks.active(): break
	tick()
	check(valid and steps.size() > 35 and before == Tracks.HIDE, "真实导航逐步抵达，不跃过墙角，步数 %d" % steps.size())
	check(sim.actor().p == stand and not sim.manual and sim.actor().tasks.is_empty(), "留印不代玩家走")
	var legal := true
	var largest := 0.
	for k in tracks.prints.size():
		var p := tracks.prints[k]
		legal = legal and p in steps and Tracks.on_snow(sim, p)
		if k > 0:
			largest = maxf(largest, p.distance_to(tracks.prints[k - 1]))
			legal = legal and sim.nav.clear(0, tracks.prints[k - 1], p)
	check(legal and Tracks.FORK in tracks.prints and tracks.prints.size() >= 16 and largest < .75, "只取实走脚心，连续过灯间岔路，%d 印最大间隔 %.3f" % [tracks.prints.size(), largest])

func arrive() -> void:
	check(walk(Tracks.FORK), "玩家用方向输入走到岔口")
	check("石灯" in tracks.ask(sim) and "街坊" in tracks.message, "岔路询问")
	check(walk(Vector2(14, 16.2)) and not tracks.can_confirm(sim) and "石灯" in tracks.hint(sim), "走错到玄关仍提示回岔路")
	check(walk(Tracks.FORK) and walk(Vector2(11.2, 18.12)), "玩家返回灯间通道")
	check(walk(Vector2(9.3, 18.12)) and not tracks.can_confirm(sim), "隔雪堆不能相认")
	check(walk(Vector2(6.4, 18.12)) and walk(Vector2(6.4, 17.46)) and tracks.can_confirm(sim), "亲自绕到伙伴身边停稳")

func journey() -> void:
	fresh()
	var before := sim.days.purse.save().duplicate(true)
	var teams := sim.teams.duplicate(true)
	check(sim.queue(4, 0, Vector2(-10., 23.), "原有散步", "", "", 30.), "先给其他队排行程")
	var job: Array = sim.people[4].tasks.duplicate(true)
	check(tracks.start(sim) and tracks.friend == 1 and tracks.prints.is_empty(), "只从门口另一队挑空闲伙伴，计划点不算脚印")
	check(not tracks.start(sim) and not tracks.confirm(sim), "防双击开局与提前相认")
	check(not tracks.try_name(sim, 0) and not tracks.try_name(sim, -1) and not tracks.try_name(sim, 5), "不猜自己或越界编号")
	check(tracks.try_name(sim, 3) and tracks.active() and "没答应" in tracks.message, "猜错仍可继续")
	check(tracks.try_name(sim, 1) and not tracks.confirm(sim), "猜中也不能远程结算")
	reveal()
	check(not tracks.can_confirm(sim) and sim.days.diary.pages.is_empty(), "伙伴到达时没有自动结算")
	var start: Vector2 = sim.actor().p
	sim.actor().p = Tracks.HIDE
	tick()
	check(not tracks.confirm(sim), "跳到终点不能跳过实走")
	sim.actor().p = start
	arrive()
	check(tracks.try_name(sim, 4) and not tracks.confirm(sim), "到身边叫错仍可改口")
	check(tracks.try_name(sim, 1) and tracks.confirm(sim) and not tracks.confirm(sim), "亲手确认只成功一次")
	check(not tracks.active() and tracks.prints.is_empty() and sim.teams == teams and sim.people[4].tasks == job, "散场保留队伍和别队行程")
	check(sim.days.purse.save() == before and sim.days.photos.is_empty(), "不碰钱包和照片")
	var day := Tracks.Diary.day(sim)
	var book: Dictionary = sim.days.diary.pages.get(day, {})
	check(book.get("lines", []).size() == 1 and book.lines[0].who == [0, 1] and book.photos.is_empty(), "日记只写一条两人相认，无伪合照")
	check(sim.save_at(SLOT) and sim.read_at(SLOT) and sim.done.get(Tracks.STAMP) == day, "完成标记走生活档往返")
	sim.people[0].p = Tracks.GATE
	sim.people[1].p = Vector2(14, 20.65)
	check(tracks.start(sim), "读档后同日可以再玩")
	reveal(.03)
	arrive()
	var diary := sim.days.diary.save()
	check(tracks.try_name(sim, 1) and tracks.confirm(sim) and sim.days.diary.save() == diary and sim.days.photos.is_empty(), "同日重玩不再记日记或照片")

func last_step() -> void:
	fresh()
	check(tracks.start(sim) and tracks.try_name(sim, 1), "先猜中，再走雪堆南缘")
	reveal()
	for goal in [Tracks.FORK, Vector2(11.2, 18.12), Vector2(9.3, 18.12), Vector2(7.55, 18.25), Vector2(7.27, 17.65)]:
		check(walk(goal), "沿脚印实走到 " + str(goal))
	var gap: float = sim.actor().p.distance_to(Tracks.HIDE)
	check(gap > Tracks.REACH and gap < 1.72 and sim.nav.clear(0, sim.actor().p, Tracks.HIDE)
			and not tracks.confirm(sim), "相隔一步无遮挡，叫对名字也不能提前结算")
	for i in 2: tick(Vector2(-.13, -.28).normalized() * Tracks.STEP)
	check(sim.actor().moving and tracks.followed == tracks.prints.size() and not tracks.confirm(sim),
			"最后一印已跟完，尚未停步不能相认")
	tick()
	check(tracks.can_confirm(sim) and walk(Vector2(7.55, 18.25)) and not tracks.confirm(sim)
			and sim.days.diary.pages.is_empty(), "已经停稳再走开，不能沿用先前可确认状态")
	check(walk(Vector2(6.4, 17.49)), "从南侧重新靠近")
	var delta: Vector2 = sim.actor().p - sim.people[1].p
	var facing := atan2(delta.x, delta.y)
	check(tracks.confirm(sim) and absf(angle_difference(sim.people[1].face, facing)) < .01
			and absf(angle_difference(sim.actor().face, facing + PI)) < .01,
			"换一侧走近后按新站位相认，不沿用第一次朝向")

func safety() -> void:
	fresh()
	check(not Tracks.on_snow(sim, Tracks.Front.CENTER) and not Tracks.on_snow(sim, Tracks.Front.WEST_LAMPS[0]) \
			and not Tracks.on_snow(sim, Vector2(14, 22.6)) and not Tracks.on_snow(sim, Vector2.INF), "雪堆、石灯、街道、非法坐标不留印")
	check(not sim.nav.clear(0, Vector2(9.3, 16.2), Tracks.HIDE) and not sim.nav.clear(0, Tracks.GATE, Tracks.HIDE), "真实反例，雪堆和宅墙阻断直线")
	sim.teams = [[0, 1], [2, 3], [4]]
	check(not tracks.start(sim) and "分开" in tracks.blocked(sim), "同队不抢跟随、不擅自拆队")
	sim.teams = [[0], [1], [2, 3], [4]]
	sim.days.tale.key = "lunch"
	check(not tracks.start(sim), "不介入主线")
	sim.days.tale.key = "daily"
	sim.queue(1, 0, Tracks.GATE, "去集合")
	var jobs: Array = sim.people[1].tasks.duplicate(true)
	check(not tracks.start(sim) and sim.people[1].tasks == jobs, "伙伴有行程不替换")
	fresh()
	sim.queue(0, 0, Tracks.FORK, "去岔口")
	jobs = sim.actor().tasks.duplicate(true)
	check(not tracks.start(sim) and sim.actor().tasks == jobs, "玩家有行程不替换")
	fresh()
	check(tracks.start(sim), "重新开局")
	for i in 23: tick()
	var p: Vector2 = sim.people[1].p
	var count := tracks.prints.size()
	sim.pace = 0.
	tick()
	check(count > 0 and count == tracks.prints.size() and p == sim.people[1].p and not tracks.try_name(sim, 1), "暂停不移动、不推进")
	sim.pace = 1.
	check(sim.save_at(SLOT) and sim.read_at(SLOT), "半途存读")
	check(not tracks.try_name(sim, 1) and not tracks.confirm(sim), "旧档回调失效")
	tick()
	check(not tracks.active() and tracks.prints.is_empty() and sim.people[1].tasks.is_empty() and sim.people[1].p.distance_to(p) < .001 and not sim.done.has(Tracks.STAMP), "原地恢复没有残留任务、虚假完成或旧脚印")
	for reason in ["换人", "重编队", "另排任务", "伙伴位置突变", "跨日", "离开街区", "手动退出"]:
		fresh()
		tracks.start(sim)
		for i in 28: tick()
		match reason:
			"换人": sim.select(1)
			"重编队": sim.teams = [[0, 1], [2, 3], [4]]
			"另排任务": sim.queue(1, 0, Tracks.GATE, "另排行程")
			"伙伴位置突变": sim.people[1].p = Tracks.HIDE
			"跨日": sim.date += 1
			"离开街区": sim.actor().zone = 1
			"手动退出": tracks.stop()
		var state := sim.people.duplicate(true)
		tracks.step(sim)
		check(not tracks.active() and tracks.prints.is_empty() and sim.people == state and sim.days.diary.pages.is_empty(), reason + "只清追踪")

func invitation() -> void:
	fresh()
	sim.teams = [[0], [1, 2], [3, 4]]
	sim.people[2].p = Tracks.GATE
	check(not tracks.start(sim) and "独行" in tracks.blocked(sim), "另一队两人同在门口仍不能拆队")
	for reason in ["已受邀", "河畔活动", "排队", "已有路径", "还在走"]:
		fresh()
		match reason:
			"已受邀": sim.days.habits.invite = sim.days.habits._new(sim, 4, 1, 0)
			"河畔活动": sim.days.river.party = [1]
			"排队": sim.people[1].bath_wait = true
			"已有路径": sim.people[1].path = PackedVector2Array([Tracks.GATE])
			"还在走": sim.people[1].moving = true
		var state := sim.people.duplicate(true)
		check(not tracks.start(sim) and "家门口" in tracks.blocked(sim) and sim.people == state,
			reason + "不可邀请，保留原安排")
	fresh()
	var partner: Dictionary = sim.people[1]
	partner.auto = true
	partner.next_idle = .1
	var teams := sim.teams.duplicate(true)
	var prefs := sim.people.map(func(a): return a.auto)
	check(tracks.start(sim) and tracks.occupant(sim) == 1, "已开启自由活动的伙伴可自愿参加")
	for i in 140: tick()
	check(tracks.active() and partner.p == Tracks.HIDE and partner.tasks.is_empty()
		and partner.next_idle == .1 and sim.days.habits.invite.is_empty() and sim.days.habits.runs.is_empty()
		and sim.selected == 0 and sim.teams == teams and sim.people.map(func(a): return a.auto) == prefs,
		"跨原排期到终点，队形、偏好和调度时刻不变")
	var cfg := sim.snapshot()
	check(not cfg.has_section_key("life", "tracks_occupant") and cfg.get_value("life", "people")[1].next_idle == .1,
		"存档仅保留原排期")
	tracks.stop()
	tick()
	check(partner.next_idle > sim.time and partner.auto and not sim.days.habits.runs.is_empty(),
		"散场后原排期已到，下一更新照常派出自由活动")
	fresh()
	sim.people[1].auto = true
	sim.people[1].next_idle = .1
	check(tracks.start(sim), "独行邀请后另一位到点")
	sim.people[4].auto = true
	sim.people[4].next_idle = .01
	check(sim.days.habits._mate(sim, 4) == 1, "对照：无临时占用时另一只会选择该伙伴")
	sim.tracks_occupant = tracks.occupant(sim)
	check(sim.days.habits._mate(sim, 4) == -1, "临时占用期间另一只不能顺带邀走寻迹伙伴")
	tick()
	check(tracks.active() and sim.people[4].next_idle > sim.time and sim.days.habits._listed(4)
		and not sim.days.habits._listed(1) and sim.people[1].auto and sim.people[4].auto,
		"另一只照常发起自主活动，寻迹独行继续")
	fresh()
	check(tracks.start(sim) and sim.order(0, Tracks.FORK, "路标"), "玩家自己点地走向岔口")
	tick()
	check(tracks.active() and sim.actor().moving and not sim.actor().tasks.is_empty(),
		"玩家的路标行程照常，寻迹只占用队外伙伴")
	sim.detach(2)
	sim.join(2)
	tick()
	check(not tracks.active() and sim.team(0) == [0, 2] and not sim.actor().tasks.is_empty(),
		"玩家队形变化立即释放，保留玩家行程")
	for reason in ["插单", "接管", "切队", "改偏好", "跨日", "读档", "换户"]:
		fresh()
		sim.people[1].auto = true
		sim.people[1].next_idle = 1.
		check(tracks.start(sim), reason + "前开始寻迹")
		for i in 6: tick()
		var before: Vector2 = sim.people[1].p
		match reason:
			"插单": sim.queue(1, 0, Tracks.GATE, "另排行程")
			"接管": sim.select(1)
			"切队": sim.join(1)
			"改偏好": sim.people[1].auto = false
			"跨日": sim.minutes = 1439.98
			"读档":
				sim.pace = 0.
				tick()
				check(tracks.active() and sim.people[1].p == before and sim.people[1].next_idle == 1., "暂停保留原排期")
				check(sim.save_at(SLOT) and sim.read_at(SLOT), "暂停存读")
				check(sim.people[1].next_idle == 1. and sim.people[1].auto, "读回原偏好与排期")
				sim.pace = 1.
			"换户": sim = Sim.new(paths)
		if reason != "跨日": check(tracks.occupant(sim) == -1, reason + "后立即释放占用")
		tick()
		check(not tracks.active() and tracks.prints.is_empty() and sim.tracks_occupant == -1
			and not sim.done.has(Tracks.STAMP), reason + "无残印、无误结算")
		if reason == "插单":
			check(sim.people[1].tasks[0].label == "另排行程" and sim.people[1].auto
				and sim.people[1].p != before, "新任务原地接手并实际移动")
		elif reason == "接管":
			check(sim.selected == 1 and sim.people[1].auto, "玩家换人优先")
		elif reason == "切队":
			check(sim.team(0) == [0, 1] and sim.people[1].auto, "保留新队形")
		elif reason == "改偏好":
			check(not sim.people[1].auto, "玩家新偏好不被恢复覆盖")
		elif reason == "换户":
			check(sim.teams == [[0, 1, 2, 3, 4]] and not sim.people[1].auto, "新户不继承旧户占用或偏好")

func stride_samples() -> void:
	for id in [1, 3, 4]:
		fresh()
		sim.teams = [[0], [id]]
		for i in range(1, 5):
			if i != id: sim.teams.append([i])
		sim.people[1].p = Vector2(7., 23.)
		sim.people[id].p = Tracks.GATE
		check(tracks.start(sim) and tracks.friend == id, "同门道步幅样本 " + str(id))
		var valid := true
		var gap := 0.
		for i in 180:
			var count := tracks.prints.size()
			var before: Vector2 = sim.people[id].p
			tick()
			var after: Vector2 = sim.people[id].p
			valid = valid and sim.nav.clear(0, before, after) and before.distance_to(after) <= .138
			if tracks.prints.size() > count:
				valid = valid and tracks.prints[count] == after and Tracks.on_snow(sim, after)
				if count > 0: gap = maxf(gap, after.distance_to(tracks.prints[count - 1]))
			if after == Tracks.HIDE: break
		check(not tracks.prints.is_empty() and tracks.prints[0].is_equal_approx(Tracks.START)
			and Tracks.START == Vector2(14., 20.45), "首印来自门内起步点 " + str(id))
		print("STRIDE id=", id, " count=", tracks.prints.size(), " max_gap=", gap)
		check(valid and tracks.prints.size() >= 16 and gap < .75 and Tracks.FORK in tracks.prints
			and tracks.prints[-1] == Tracks.HIDE, "同一路实落印含石灯转折和终点")
		arrive()
		check(tracks.try_name(sim, id) and tracks.confirm(sim), "短步幅仍可完整寻找和相认")

func _stamps() -> bool:
	var visible := tracks.snow.visible_landings()
	var start := maxi(0, tracks.followed - 3)
	if visible.is_empty() or visible != tracks._landings.slice(start) or visible.size() != tracks.prints.size() - start: return false
	for local_index in visible.size():
		var i := start + local_index
		var t := visible[local_index]
		var foot := Vector2(t.origin.x, t.origin.z)
		if not t.is_finite() or not Tracks.on_snow(sim, foot) or tracks.prints[i].distance_to(foot) > .106 \
				or not is_equal_approx(t.origin.y, sim.nav.ground(0, foot)): return false
		if i > start:
			var gap := tracks._landings[i - 1].origin.distance_to(t.origin)
			if gap < .18 or gap > .79: return false
	return true

# 纸签夹具没有街区批次，只能走备用印模。真实雪面由 snow_tracks_walk 验证。
func _fallback(sheet: Sheet) -> bool:
	var snow := tracks.snow
	var visible := snow.visible_landings()
	if snow.mode != "fallback" or visible.is_empty() or snow._fallback.size() != visible.size(): return false
	var ink: StandardMaterial3D = snow._ink
	if not ink or ink == sheet.art.dots[0].material_override or ink.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA: return false
	for i in visible.size():
		var piece: MeshInstance3D = snow._fallback[i]
		if not is_instance_valid(piece) or not piece.is_visible_in_tree() or piece.get_parent() != sheet.art.ring \
				or not piece.mesh or piece.mesh == sheet.art.dots[0].mesh or piece.material_override != ink: return false
		var t := visible[i]
		var placement := t.scaled_local(Vector3(2.7, 1., 2.3))
		placement.origin.y = .098 if t.origin.z > 20.78 else .073 if t.origin.x > 12.88 else .033
		if not piece.global_transform.is_equal_approx(placement): return false
	return true

func _hidden() -> bool:
	return tracks.snow.mode == "" and tracks.snow.visible_landings().is_empty() and tracks.snow._fallback.is_empty()

func callbacks() -> void:
	fresh()
	var sheet := Sheet.new()
	sheet.sim = sim
	sheet.tracks = tracks
	sheet.rebuild()
	check(sheet.press("听听院门里的脚步声") and tracks.active() and sheet.page == "", "纸签开局后回到街面")
	for i in 41: tick()
	var props := load("res://snow_street/library/home_props.res")
	var ring := Tracks.Library.single(props, "脚下光圈", {})
	sheet.art.ring = ring
	root.add_child(ring)
	var spark := Tracks.Library.single(props, "带路光点", {})
	var normal := spark.material_override
	var color: Color = normal.albedo_color
	for i in 50:
		var dot: MeshInstance3D = spark if i == 0 else spark.duplicate()
		dot.visible = i == 0
		sheet.art.dots.append(dot)
		root.add_child(dot)
	tracks.paint(sheet)
	check(_fallback(sheet), "备用印模与可见落点逐一对应")
	check(_stamps() and spark.position == Vector3.ZERO and spark.is_visible_in_tree()
			and sheet.art.dots.slice(1).all(func(d): return not d.visible), "实物蹄印贴地，普通光点不增不减")
	var old_marks := tracks.snow._fallback.duplicate()
	sheet.snapping = true
	tracks.paint(sheet)
	check(_hidden(), "快门解绑备用印模")
	check(old_marks.all(func(m): return not m.visible) and spark.visible, "快门只收寻踪印，保留原导航")
	sheet.snapping = false
	ring.position = Vector3(14, .088, 21.85)
	tracks.paint(sheet)
	check(_fallback(sheet), "备用印模与可见落点逐一对应")
	check(_stamps(), "快门返回，脚下圈走动不带走雪印")
	old_marks = tracks.snow._fallback.duplicate()
	ring.hide()
	check(_hidden() and old_marks.all(func(m): return not m.is_visible_in_tree()), "快门同帧收圈时没有悬浮印")
	ring.show()
	sheet.rebuild()
	tracks.paint(sheet)
	check(_hidden(), "菜单解绑备用印模")
	check(old_marks.all(func(m): return not m.visible), "菜单隐藏实物印")
	check(sheet.press("结束寻找") and not tracks.active() and sheet.art.dots.filter(func(d): return d.visible) == [spark]
			and tracks._landings.is_empty() and _hidden() and old_marks.all(func(m): return not m.visible and m.is_queued_for_deletion())
			and sheet.art.dots.all(func(d): return d.position == Vector3.ZERO and d.material_override == normal \
				and d.material_override.albedo_color == color and d.mesh == spark.mesh and d.get_child_count() == 0),
			"退出回收印，普通导航的指针、色值、坐标和显隐全保留")
	fresh()
	sheet.sim = sim
	sheet.tracks = tracks
	sim.people[3].p = sim.people[1].p
	sim.people[1].p = Vector2(7., 23.)
	sim.detach(3)
	check(tracks.start(sim) and tracks.friend == 3, "另一位伙伴走同一路")
	sheet.page = ""
	for i in 41: tick()
	tracks.paint(sheet)
	check(_fallback(sheet), "备用印模与可见落点逐一对应")
	check(_stamps() and tracks.guess == -1, "猜前换伙伴仍按同一规则留印")
	sim.join(3)
	tracks.paint(sheet)
	check(_hidden(), "并队解绑备用印模")
	check(not tracks.active() and tracks._landings.is_empty() and spark.visible and spark.material_override == normal,
			"中途并队即使未走下一帧也收印，普通光点仍在")
	ring.free()
	for dot in sheet.art.dots: dot.free()
	fresh()
	sheet.sim = sim
	sheet.tracks = tracks
	sheet.rebuild()
	check(sheet.press("听听院门里的脚步声"), "退出后新局")
	for i in 120: tick()
	sheet.rebuild()
	check(sheet.press("问问路") and "院门" in sheet.words, "纸签走丢问路")
	check(sheet.press("是 Bibi 吗？") and "没答应" in sheet.words, "纸签猜错保留线索")
	check(sheet.press("继续跟脚印") and sheet.page == "" and tracks.active(), "收起未散场")
	arrive()
	sheet.rebuild()
	check(sheet.press("是 " + sim.HEROES[1] + " 吗？") and tracks.guess == 1, "纸签改口猜中")
	check(sheet.press("找到啦，一起拍照") and tracks.active() and sim.days.photos.is_empty() and sim.days.diary.pages.is_empty(), "无头快门不记照、不代确认")
	var old: Button = sheet.content.get_child(0)
	check(sheet.press("找到你啦") and not tracks.active() and sheet.page == "", "单独确认回街面")
	var before := sim.days.diary.save()
	sheet.rebuild()
	old.pressed.emit()
	check(sim.days.diary.save() == before and sheet.page == Tracks.TITLE, "旧按钮延迟松开不能重复相认")
	sheet.content.free()

func party_entry() -> void:
	sim = Sim.new(paths)
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	tracks = Tracks.new()
	check(sim.visit("家门口", true), "通关后五只从街道用普通出发入口步行")
	for i in 300:
		tick()
		if not sim.has_route(range(5)): break
	tick()
	check(not sim.has_route(range(5)) and sim.actor().p.distance_to(Tracks.GATE) < .01, "整队实际抵达家门口")
	sim.detach(1)
	check(tracks.start(sim) and tracks.friend == 1, "玩家在编队中让一位伙伴离队后可开局")
	for i in 140: tick()
	for p in [Tracks.FORK, Vector2(11.2, 18.12), Vector2(6.4, 18.12), Vector2(6.4, 17.42)]:
		check(sim.order(0, p, "路标", true), "玩家主动点地选路 " + str(p))
		for i in 250:
			tick()
			if sim.actor().tasks.is_empty(): break
		tick()
	check(tracks.can_confirm(sim) and tracks.try_name(sim, 1) and tracks.confirm(sim), "玩家带三名跟随者，点地走完整条线并相认")
	check(sim.teams == [[0, 2, 3, 4], [1]], "保留玩家原先的四加一编队")

func run() -> void:
	var district: Node = load("res://snow_street/district.scn").instantiate()
	paths = district.get_meta("paths")
	district.free()
	check(not paths.is_empty(), "载入实际街区导航")
	safety()
	invitation()
	stride_samples()
	journey()
	last_step()
	callbacks()
	party_entry()
	print("SNOW_FAMILY_TRACKS checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
