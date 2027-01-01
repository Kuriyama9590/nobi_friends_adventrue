extends "res://tests/snow_autonomous_daily_05.gd"
## 第二批 05-outdoors 独立专测。只在后台无界面、Dummy 声音、独立用户目录的隔离副本运行。
## 只验证“已在室外且开启独行自由活动的 Bobo 逛橱窗”，并复查与真实任务、存档和旧玩闹的交叉。

const Store = preload("res://snow_street/save_store.gd")
const NEAR_START := Vector2(-49.0, -9.0)
const NEAR_PLAYER := Vector2(-48.5, -13.0)
const NEAR_ALT_START := Vector2(-50.0, -15.0)
const FAR_START := Vector2(14.0, 22.54)
const FAR_PLAYER := Vector2(6.82, 17.61)
const LOW_DT := 0.12

var last_outdoor_seed := 0
var interruption_cases := 0

func reset_outdoor(origin := NEAR_START, player := NEAR_PLAYER) -> void:
	reset_scene()
	var tent = sim.days.games.tent
	tent.stop()
	tent.built_on = 0
	tent.preview = false
	tent.cushion = false
	tent.page = 0
	sim.days.games.concert.stop()
	sim.people[0].zone = 0
	sim.people[0].p = player
	sim.people[0].auto = false
	sim.people[0].face = 0.0
	sim.people[1].zone = 0
	sim.people[1].p = origin
	sim.people[1].auto = true
	sim.people[1].face = 0.0
	sim.teams = [[0], [1], [2, 3, 4]]
	sim.history.clear()
	sim.manual = false
	sim.tracks_occupant = -1
	sim.days.games.concert.running = false

func trigger_outdoor(origin := NEAR_START, player := NEAR_PLAYER, dt := DT) -> bool:
	for candidate in range(1, 4096):
		reset_outdoor(origin, player)
		moments.rng.seed = candidate
		play_frame(dt)
		if daily.active() and daily.route_kind == "bobo_outdoor" and daily.route_phase == "approach":
			last_outdoor_seed = candidate
			return true
	last_outdoor_seed = -1
	return false

## 旧版 89.93 米强制起演能力样本；自然抽池只接受短程，显式 begin_staged 保留慢帧长走能力。
func force_outdoor(origin := FAR_START, player := FAR_PLAYER, _dt := DT) -> bool:
	reset_outdoor(origin, player)
	app._update_view(_dt)
	last_outdoor_seed = -1
	var event := {"kind":"bobo_outdoor","daily":true,"staged":true,"lead":1,"friend":-1,"ids":[1],
		"weight":3.05,"item":"","owner":-1,"length":float(Autonomous.LENGTH[&"bobo_outdoor"]),
		"variant":int(daily.outdoor_turn)%4,"target":Autonomous.BOBO_WINDOW,
		"focus":sim.Plan.Shops.street(Autonomous.BOBO_WINDOW_SHOP),"origin":origin}
	return daily.begin_staged(app, event) and daily.active() and daily.route_kind == "bobo_outdoor"

func path_length(zone: int, from: Vector2, to: Vector2) -> float:
	var route: PackedVector2Array = sim.nav.solve(zone, from, to)
	if route.is_empty():
		return INF
	var total := 0.0
	var here := from
	for raw in route:
		var point: Vector2 = raw
		total += here.distance_to(point)
		here = point
	return total

func saved_own_count(people: Array) -> int:
	var count := 0
	for person in people:
		for task in person.get("tasks", []):
			if task is Dictionary and String(task.get("kind", "")) == "" \
					and String(task.get("item", "")) in Autonomous.OWN_ITEMS:
				count += 1
	return count

func mirrored_invariants(model) -> Dictionary:
	return {
		"bag": model.bag.dump(),
		"purse": model.days.purse.save(),
		"furniture": model.days.furniture.save(),
		"kitchen": model.days.kitchen.save(),
		"photos": model.days.photos.duplicate(true),
		"wall": model.days.wall.save(),
		"done": model.done.duplicate(true),
		"book": model.book.duplicate(true),
		"teams": model.teams.duplicate(true),
		"auto": model.people.map(func(person): return person.auto),
		"selected": model.selected,
		"dirty_dishes": model.dirty_dishes,
		"tree_on": model.tree_on,
	}

func restorable(path: String):
	var district: Node = load("res://snow_street/district.scn").instantiate()
	var nav_paths: Array = district.get_meta("paths")
	district.free()
	var model = Sim.new(nav_paths)
	if not model.read_at(path):
		return null
	return model

func gate_checks() -> void:
	reset_outdoor()
	var pool: Array = daily.list(app, 0.0)
	var event_out: Dictionary = by_kind(pool, "bobo_outdoor")
	check(not event_out.is_empty(), "已室外且独行自由活动的 Bobo 进入真实抽池")
	var near_path := path_length(0, NEAR_START, Autonomous.BOBO_WINDOW)
	check(near_path > 6.5 and near_path <= Autonomous.OUTDOOR_SHORT_WALK * Autonomous.OUTDOOR_WALK_SPEED,
			"原 6.57 米近路在 4 秒可步行的自然触发范围内")
	if not event_out.is_empty():
		var focus: Vector2 = event_out.get("focus", Vector2.INF)
		check(int(event_out.get("lead", -1)) == 1 and int(event_out.get("friend", -2)) == -1
				and event_out.get("ids", []) == [1] and bool(event_out.get("staged", false)),
				"户外候选只由独行 Bobo 一人承担")
		check((event_out.get("target", Vector2.INF) as Vector2).distance_to(Autonomous.BOBO_WINDOW) < 0.01
				and focus.distance_to(sim.Plan.Shops.street(Autonomous.BOBO_WINDOW_SHOP)) < 0.01
				and sim.Plan.Shops.nearby(Autonomous.BOBO_WINDOW) == Autonomous.BOBO_WINDOW_SHOP,
				"橱窗目标在麦穗巷十号可达点并保留店面朝向")
	var stale: Dictionary = event_out.duplicate(true)

	reset_outdoor()
	sim.people[1].auto = false
	check(by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty(), "关闭自由活动后不再生成户外候选")
	check(not daily.begin_staged(app, stale) and not sim.people[1].auto and sim.people[1].tasks.is_empty()
			and sim.people[1].p == NEAR_START, "关闭自由活动不替角色授权、不开门也不移动")

	reset_outdoor()
	sim.teams = [[0, 1, 2, 3, 4]]
	check(by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty(), "Bobo 仍在同行队伍里时不独自离队逛店")

	reset_outdoor()
	sim.select(1)
	check(by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty(), "玩家亲自操控 Bobo 时不抢主控排外出")

	reset_outdoor()
	sim.people[1].zone = 1
	sim.people[1].p = Sim.PARTY[1]
	check(by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty(), "Bobo 在屋内时不会未经带出就跨门外出")

	reset_outdoor()
	sim.people[0].zone = 1
	sim.people[0].p = Sim.PARTY[0]
	check(by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty(), "玩家回到屋内停稳后停止室外独走候选")

	# 无人输入且玩家留在室外的真实 step 抽取。
	reset_outdoor()
	var found := -1
	for candidate in range(1, 4096):
		reset_outdoor()
		moments.rng.seed = candidate
		play_frame()
		if daily.route_kind == "bobo_outdoor" and daily.route_phase == "approach":
			found = candidate
			break
	check(found > 0, "无需任务或玩家输入，真实 moments.step 可自然抽中户外橱窗")
	sample("gate valid_pool=%s seed=%d auto=%s team=%s zone=%d" % [
		str(pool.map(func(row): return String(row.get("kind", "")))), found,
		str(sim.people[1].auto), str(sim.team(1)), sim.people[1].zone])
	var in_flight: Dictionary = daily.route_event.duplicate(true)
	check(by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty() and not daily.begin_staged(app, in_flight)
			and own_tasks_for(1) == 1, "在途独行外出不重复入池，也不能被陈旧候选二次启动")

	reset_outdoor(NEAR_ALT_START, NEAR_PLAYER)
	var alt_pool: Array = daily.list(app, 0.0)
	var alt_path := path_length(0, NEAR_ALT_START, Autonomous.BOBO_WINDOW)
	var alt_found := trigger_outdoor(NEAR_ALT_START, NEAR_PLAYER)
	check(alt_path > 0.8 and alt_path <= Autonomous.OUTDOOR_SHORT_WALK * Autonomous.OUTDOOR_WALK_SPEED
			and not by_kind(alt_pool, "bobo_outdoor").is_empty() and alt_found,
			"麦穗巷橱窗旁另一落脚点也能自然进入短路橱窗路线")
	reset_outdoor(FAR_START, FAR_PLAYER)
	var far_path := path_length(0, FAR_START, Autonomous.BOBO_WINDOW)
	var far_listed := not by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty()
	var far_natural := false
	for candidate in range(1, 65):
		reset_outdoor(FAR_START, FAR_PLAYER)
		moments.rng.seed = candidate
		play_frame(LOW_DT)
		if daily.active() or daily.route_kind == "bobo_outdoor" or own_tasks_for(1) > 0:
			far_natural = true
	check(far_path > 89.0 and far_path / Autonomous.OUTDOOR_WALK_SPEED > Autonomous.OUTDOOR_SHORT_WALK
			and not far_listed and not far_natural, "隔街 89.93 米起点不进入自然抽池或真实 step 起演")
	sample("short_gate near=%.2f/%.2fs alt=%.2f/%.2fs limit=%.2fs far=%.2f/%.2fs far_listed=%s far_natural=%s" % [
		near_path, near_path / Autonomous.OUTDOOR_WALK_SPEED, alt_path, alt_path / Autonomous.OUTDOOR_WALK_SPEED,
		Autonomous.OUTDOOR_SHORT_WALK, far_path, far_path / Autonomous.OUTDOOR_WALK_SPEED,
		str(far_listed), str(far_natural)])
	reset_outdoor()

func occupancy_checks() -> void:
	reset_outdoor()
	var stale: Dictionary = by_kind(daily.list(app, 0.0), "bobo_outdoor").duplicate(true)
	check(not stale.is_empty() and sim.queue(3, 1, Autonomous.KITCHEN_COUNTER, "烹饪 · 胡萝卜浓汤", "烹饪", "胡萝卜浓汤", 30.0),
			"构造灶台真实烹饪任务占用")
	var cook = sim.people[3]
	cook.zone = 1
	cook.p = Autonomous.KITCHEN_COUNTER
	cook.path = PackedVector2Array()
	cook.moving = false
	cook.waiting = false
	cook.busy = "烹饪 · 胡萝卜浓汤"
	cook.remaining = 30.0
	var cook_before: Dictionary = cook.duplicate(true)
	var inv := invariants()
	check(by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty(), "有人在灶台时不生成新室外候选")
	check(not daily.begin_staged(app, stale), "陈旧室外候选遇到灶台占用也不能写入任务")
	check(sim.people[3] == cook_before and invariants() == inv and total_own_tasks() == 0,
			"灶台占用者、钱物和任务完全不受自主层影响")
	reset_outdoor()

	stale = by_kind(daily.list(app, 0.0), "bobo_outdoor").duplicate(true)
	var tent = sim.days.games.tent
	tent.restore({"day": tent.today(sim), "page": 0, "cushion": false, "lead": 0, "inside": 0,
		"outside": 2, "phase": "rest", "elapsed": 0.0, "sleeping": false})
	var tent_before: Dictionary = tent.save().duplicate(true)
	inv = invariants()
	check(tent.active() and by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty(), "帐篷有人时不抢拍室外外出")
	check(not daily.begin_staged(app, stale), "陈旧室外候选遇到帐篷占用不能触发")
	check(tent.save() == tent_before and invariants() == inv and total_own_tasks() == 0,
			"帐篷占用状态、人物与物品保持原样")
	reset_outdoor()

	sim.days.games.concert.running = true
	check(by_kind(daily.list(app, 0.0), "bobo_outdoor").is_empty()
			and not daily.begin_staged(app, stale), "合奏进行中不接受室外自主候选")
	sim.days.games.concert.stop()
	reset_outdoor()
	sample("occupancy kitchen_block=true tent_block=true concert_block=true occupier_unchanged=true")

func outdoor_route_round(label: String, origin: Vector2, player: Vector2, dt: float, forced := false) -> Dictionary:
	var found := force_outdoor(origin, player, dt) if forced else trigger_outdoor(origin, player, dt)
	check(found, "%s：%s户外走位起演" % [label, "显式能力样本进入" if forced else "真实 step 抽中并进入"])
	if not found:
		return {}
	var inv := invariants()
	var observer_before := observer_positions([0, 2, 3, 4])
	var cam := camera_state()
	var start_p: Vector2 = sim.people[1].p
	var length := path_length(0, start_p, Autonomous.BOBO_WINDOW)
	check(start_p == origin and is_finite(length) and length > 0.5, "%s：起点与麦穗巷路线真实可走" % label)
	check(sim.team(1) == [1] and sim.people[1].auto and sim.people[1].zone == 0,
			"%s：出发时保持室外、独行与已开自由活动" % label)
	check(sim.people[1].tasks.size() == 1 and String(sim.people[1].tasks[0].get("kind", "x")) == ""
			and String(sim.people[1].tasks[0].get("item", "")) == Autonomous.OUTDOOR_ITEM
			and (sim.people[1].tasks[0].goal as Vector2).distance_to(Autonomous.BOBO_WINDOW) < 0.01
			and String(sim.people[1].tasks[0].get("label", "")) == "麦穗巷 · 看橱窗",
			"%s：只给 Bobo 一件内部走位任务，不占用其他伙伴" % label)
	var walk_start: float = sim.time
	var walk_frames := 0
	var saw_moving := false
	var visible_ok := true
	var shadow_ok := true
	var camera_ok := true
	var observers_ok := true
	var quiet_ok := true
	while moments.current.is_empty() and walk_frames < 1200:
		play_frame(dt)
		walk_frames += 1
		saw_moving = saw_moving or bool(sim.people[1].moving)
		visible_ok = visible_ok and models_and_shadows_visible([1])
		shadow_ok = shadow_ok and shadows_follow([1])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observer_before)
		quiet_ok = quiet_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		if not daily.active():
			break
	var walk_time: float = sim.time - walk_start
	var expected_walk := length / 3.35
	var speed_tol := maxf(dt * 3.5, 0.25)
	var arrived: bool = String(moments.current.get("kind", "")) == "bobo_outdoor" and daily.route_phase == "live"
	check(arrived, "%s：实际步行到麦穗巷后切入橱窗姿态" % label)
	check(saw_moving and visible_ok and shadow_ok, "%s：到达前真实移动且模型影子全程可见贴地" % label)
	check(approx(walk_time, expected_walk, speed_tol),
			"%s：到达用时 %.2f 秒与 %.2f 米路径相符" % [label, walk_time, length])
	check(walk_time < Autonomous.OUTDOOR_ROUTE_WAIT - dt * 2.0,
			"%s：48 秒内正常到达，无早退或误超时" % label)
	check(sim.people[1].p.distance_to(Autonomous.BOBO_WINDOW) <= 0.13 and sim.people[1].zone == 0,
			"%s：落在可达橱窗点且保持室外" % label)
	check(camera_ok and observers_ok and quiet_ok, "%s：走位不吸队尾、不强制转镜、不抢对白" % label)
	if not arrived:
		return {}
	var live_start: float = sim.time
	var live_frames := 0
	var first_pose := ""
	var pose_changed := false
	var props_empty := true
	var max_visual_offset := 0.0
	var min_focus_angle := PI
	var focus: Vector2 = daily.route_event.get("focus", Vector2.INF)
	var aim := atan2(focus.x - sim.people[1].p.x, focus.y - sim.people[1].p.y)
	while not moments.current.is_empty() and live_frames < 600:
		play_frame(dt)
		live_frames += 1
		visible_ok = visible_ok and models_and_shadows_visible([1])
		shadow_ok = shadow_ok and shadows_follow([1])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observer_before)
		quiet_ok = quiet_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		if moments.current.is_empty():
			break
		var fr: Dictionary = moments.frame(app, 1)
		if not fr.is_empty():
			props_empty = props_empty and String(fr.get("prop", "")) == "" and float(fr.get("reveal", 0.0)) == 0.0
			max_visual_offset = maxf(max_visual_offset, (app.art.models[1].position - sim.at(1)).length())
			var rotation: Vector3 = fr.get("rot", Vector3.ZERO)
			min_focus_angle = minf(min_focus_angle, absf(wrapf(float(rotation.y) - aim, -PI, PI)))
			var pose_text := str(fr.get("pose", {}))
			if first_pose == "":
				first_pose = pose_text
			elif pose_text != first_pose:
				pose_changed = true
	var live_duration: float = sim.time - live_start
	check(approx(live_duration, float(Autonomous.LENGTH[&"bobo_outdoor"]), dt * 2.2),
			"%s：橱窗驻足持续 %.2f 秒" % [label, live_duration])
	check(pose_changed and props_empty and max_visual_offset > 0.01,
			"%s：只用既有显示关节张望与轻抬重心，无假道具" % label)
	check(min_focus_angle < 0.24, "%s：身体朝向店面而非强制转镜" % label)
	check(moments.current.is_empty() and daily.active() and daily.route_phase == "return",
			"%s：看完自然切入真实回程" % label)
	check(sim.people[1].tasks.size() == 1
			and String(sim.people[1].tasks[0].get("item", "")) == Autonomous.ROUTE_RETURN_ITEM
			and String(sim.people[1].tasks[0].get("label", "")) == "回街坊 · 陪伙伴",
			"%s：回程任务替换为普通回程标记" % label)
	var back_target: Vector2 = daily.route_event.get("return_target", Vector2.INF)
	check(back_target.is_finite() and back_target.distance_to(Autonomous.BOBO_WINDOW) > 1.0
			and back_target.distance_to(start_p) <= 0.01 and sim.nav.allows(0, back_target),
			"%s：回程目标回到原落脚点" % label)
	var return_start: float = sim.time
	var return_frames := 0
	var return_moved := false
	while daily.active() and return_frames < 1200:
		play_frame(dt)
		return_frames += 1
		return_moved = return_moved or bool(sim.people[1].moving)
		visible_ok = visible_ok and models_and_shadows_visible([1])
		shadow_ok = shadow_ok and shadows_follow([1])
		camera_ok = camera_ok and camera_still(cam)
		observers_ok = observers_ok and observers_still(observer_before)
	var return_time: float = sim.time - return_start
	check(not daily.active() and moments.current.is_empty() and all_tasks_empty() and total_own_tasks() == 0,
			"%s：回程结束清空全部自主标记与任务" % label)
	check(return_moved and sim.people[1].p.distance_to(back_target) <= 0.13
			and sim.people[1].p.distance_to(start_p) <= 0.26,
			"%s：实际走回原站位附近" % label)
	check(approx(return_time, expected_walk, speed_tol),
			"%s：回程用时 %.2f 秒符合真实路线" % [label, return_time])
	check(visible_ok and shadow_ok and camera_ok and observers_ok and quiet_ok,
			"%s：往返全程可见贴地、无对白、不吸队尾不转镜" % label)
	check(invariants() == inv and sim.people[1].auto and sim.team(1) == [1] and sim.selected == 0,
			"%s：钱包、队伍、厨房家具照片和自由活动开关均未改" % label)
	check(int(daily.outdoor_turn) == 1 and not daily.active() and daily.route_event.is_empty(),
			"%s：轮次推进且无在途路线残留" % label)
	var result := {"label": label, "dt": dt, "forced": forced, "walk_frames": walk_frames, "walk_time": walk_time,
		"live_frames": live_frames, "live_time": live_duration, "return_frames": return_frames,
		"return_time": return_time, "path": length, "back_delta": sim.people[1].p.distance_to(start_p),
		"seed": last_outdoor_seed}
	sample("outdoor %s dt=%.2f forced=%s path=%.2f walk_frames=%d walk=%.2f live_frames=%d live=%.2f return_frames=%d return=%.2f back_delta=%.3f camera_fixed=true props=0" % [
		label, dt, str(forced), length, walk_frames, walk_time, live_frames, live_duration, return_frames, return_time,
		float(result.back_delta)])
	return result

func prepare_walk(frames := 4) -> bool:
	if not trigger_outdoor():
		return false
	for step in frames:
		play_frame()
	return daily.active() and daily.route_phase == "approach" and own_tasks_for(1) == 1

func prepare_live() -> bool:
	if not trigger_outdoor():
		return false
	for step in 520:
		if not daily.active():
			return false
		play_frame()
		if not moments.current.is_empty() and daily.route_phase == "live":
			return true
	return false

func walkaway_case(label: String, phase: String) -> void:
	reset_outdoor()
	check(trigger_outdoor(), label + "：准备自然抽中独行橱窗")
	if phase == "live":
		var prep := 0
		while daily.active() and moments.current.is_empty() and prep < 600:
			play_frame()
			prep += 1
	elif phase == "return":
		var back_prep := 0
		while daily.active() and daily.route_phase != "return" and back_prep < 800:
			play_frame()
			back_prep += 1
	else:
		for step in 4:
			play_frame()
	check(daily.active() and daily.route_kind == "bobo_outdoor" and own_tasks_for(1) == 1,
			label + "：主控走开前路线与内部任务仍在途")
	var inv := invariants()
	var cam := camera_state()
	var actor_before := observer_positions([0])
	var observers := observer_positions([2, 3, 4])
	var origin: Vector2 = daily.route_event.get("origin", Vector2.INF)
	var player_start: Vector2 = sim.people[0].p
	var selected_before: int = sim.selected
	var team_before: Array = sim.team(1).duplicate()
	var auto_before: bool = sim.people[1].auto
	var last_bobo: Vector2 = sim.people[1].p
	var max_sim_step := 0.0
	var main_moved := 0.0
	var main_moving_frames := 0
	var manual_seen := false
	var continued := true
	var visible_ok := true
	var shadow_ok := true
	var bubble_ok := true
	var yaw_ok := true
	for step in 2:
		var before_main: Vector2 = sim.people[0].p
		play_frame(DT, Vector2(1.0, 0.0))
		main_moved += sim.people[0].p.distance_to(before_main)
		if sim.people[0].moving:
			main_moving_frames += 1
		manual_seen = manual_seen or bool(sim.manual)
		continued = continued and daily.active() and daily.route_kind == "bobo_outdoor" and own_tasks_for(1) == 1
		if phase == "live":
			continued = continued and String(moments.current.get("kind", "")) == "bobo_outdoor"
		var sim_now: Vector2 = sim.people[1].p
		max_sim_step = maxf(max_sim_step, sim_now.distance_to(last_bobo))
		last_bobo = sim_now
		visible_ok = visible_ok and models_and_shadows_visible([1])
		shadow_ok = shadow_ok and shadows_follow([1])
		bubble_ok = bubble_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		yaw_ok = yaw_ok and absf(float(cam.yaw) - app.yaw) < 0.0001
	var player_stop: Vector2 = sim.people[0].p
	var kept_after_walk := continued
	var aborted_at: Vector2 = sim.people[1].p
	var frames_after := 0
	var return_target := Vector2.INF
	var bob_moved := false
	var camera_ok := true
	var cam_settled := false
	var cam_after := camera_state()
	var max_frames := 0 if not kept_after_walk else 1800
	while frames_after < max_frames:
		if not daily.active():break
		play_frame()
		frames_after += 1
		if frames_after == 12:
			cam_after = camera_state()
			cam_settled = true
		if cam_settled:
			camera_ok = camera_ok and camera_still(cam_after)
		var sim_now: Vector2 = sim.people[1].p
		max_sim_step = maxf(max_sim_step, sim_now.distance_to(last_bobo))
		last_bobo = sim_now
		bob_moved = bob_moved or bool(sim.people[1].moving)
		visible_ok = visible_ok and models_and_shadows_visible([1])
		shadow_ok = shadow_ok and shadows_follow([1])
		bubble_ok = bubble_ok and moments.bubble.speaker == -1 and not moments.bubble.visible
		yaw_ok = yaw_ok and absf(float(cam.yaw) - app.yaw) < 0.0001
		if return_target == Vector2.INF and daily.route_phase == "return":
			return_target = daily.route_event.get("return_target", Vector2.INF)
	var main_after: Vector2 = sim.people[0].p
	var back_delta: float = sim.people[1].p.distance_to(origin)
	var near_main: float = sim.people[1].p.distance_to(main_after)
	var returned_ok: bool = return_target.is_finite() and sim.people[1].p.distance_to(return_target) <= 0.13
	sample("walkaway %s continued=%s main_moved=%.3f main_frames=%d manual=%s aborted_at=%.3f back_origin=%.3f near_main=%.3f frames_after=%d max_step=%.3f tasks=%d" % [
		label, str(kept_after_walk), main_moved, main_moving_frames, str(manual_seen), aborted_at.distance_to(origin), back_delta,
		near_main, frames_after, max_sim_step, total_own_tasks()])
	check(main_moved > 0.10 and main_moving_frames == 2 and manual_seen,
			label + "：主控真实走开两步且未切人、未派任务、未转场")
	check(sim.selected == selected_before and sim.team(1) == team_before and sim.people[1].auto == auto_before,
			label + "：走开期间主控、独行队伍与自由活动授权不变")
	check(kept_after_walk, label + "：走开后 Bobo 不在出发途中或窗边被清空遗留")
	check(not daily.active() and moments.current.is_empty() and total_own_tasks() == 0 and all_tasks_empty(),
			label + "：Bobo 自行结束并清空全部临时任务与姿态")
	check(returned_ok and back_delta < 2.0 and bob_moved,
			label + "：沿真实路线走回安全落点，未停在新地点")
	check(max_sim_step <= 0.32, label + "：全程逐帧步行，无逻辑瞬移")
	check(sim.people[0].p.distance_to(player_stop) <= 0.001 and absf(float(cam.yaw) - app.yaw) < 0.0001
			and yaw_ok, label + "：Bobo 返程不拖动主控、不强转镜头")
	check(visible_ok and shadow_ok and bubble_ok and camera_ok, label + "：全程可见贴地、无对白、停步后镜头不追拍")
	check(invariants() == inv and not app.ui.expanded and app.ui.page == "" and not moments.bubble.visible,
			label + "：无新购物、钱物队伍不变、不弹菜单")

func walkaway_checks() -> void:
	for raw in [["approach", "approach"], ["window", "live"], ["return", "return"]]:
		walkaway_case(String(raw[0]), String(raw[1]))

func exclusivity_checks() -> void:
	reset_outdoor(FAR_START, FAR_PLAYER)
	var found := force_outdoor(FAR_START, FAR_PLAYER, LOW_DT)
	check(found and daily.active() and daily.route_phase == "approach", "远路反例：显式起演保留 89.93 米慢帧长走能力")
	if not found:
		return
	var path := path_length(0, FAR_START, Autonomous.BOBO_WINDOW)
	var inv := invariants()
	var cam := camera_state()
	var route_start: float = sim.time
	var frames := 0
	var approach_frames := 0
	var live_frames := 0
	var return_frames := 0
	var active_frames := 0
	var idle_windows := 0
	var other_pool_frames := 0
	var other_started := 0
	var other_kinds := {}
	var camera_ok := true
	var visible_ok := true
	moments.delay = 0.0
	moments.quiet = 100.0
	while daily.active() and frames < 1600:
		var pool: Array = Choices.list(app, moments.run_left)
		pool.append_array(daily.list(app, moments.run_left))
		var other_available := false
		for option in pool:
			var kind := String(option.get("kind", ""))
			if kind == "bobo_outdoor":
				continue
			other_available = true
			other_kinds[kind] = true
		if other_available:
			other_pool_frames += 1
		play_frame(LOW_DT)
		frames += 1
		camera_ok = camera_ok and camera_still(cam)
		visible_ok = visible_ok and models_and_shadows_visible([1]) and shadows_follow([1])
		if not moments.current.is_empty():
			var active_kind := String(moments.current.get("kind", ""))
			if active_kind != "bobo_outdoor":
				other_started += 1
		if daily.active():
			active_frames += 1
			match String(daily.route_phase):
				"approach":approach_frames += 1
				"live":live_frames += 1
				"return":return_frames += 1
			if moments.current.is_empty():
				idle_windows += 1
	var duration: float = sim.time - route_start
	sample("exclusive_far_forced path=%.2f duration=%.2f frames=%d approach=%d live=%d return=%d active_empty_windows=%d other_pool_frames=%d other_started=%d forced_delay=0 pool=%s camera_fixed=%s visible=%s invariants=%s" % [
		path, duration, frames, approach_frames, live_frames, return_frames, idle_windows, other_pool_frames,
		other_started, str(other_kinds.keys()), str(camera_ok), str(visible_ok), str(invariants() == inv)])
	check(frames > 0 and active_frames == frames - 1 and other_pool_frames > 0,
			"远路：实测全程处于独行路线，期间其他待机候选实际可选")
	check(not daily.active() and moments.current.is_empty() and all_tasks_empty() and invariants() == inv
			and camera_ok and visible_ok, "远路：自然返回后清空标记，无钱物镜头角色可见变化")
	reset_outdoor()

func cleared_after(label: String, real_tasks: int, active_zone_visible := true) -> void:
	interruption_cases += 1
	var kept := 0
	for task in sim.people[1].tasks:
		if not daily._ours(task):
			kept += 1
	check(moments.current.is_empty() and not daily.active() and total_own_tasks() == 0,
			label + "：立即收回演出与全部内部任务")
	check(kept == real_tasks and sim.people[1].tasks.size() == real_tasks,
			label + "：只保留玩家真实待办")
	if active_zone_visible:
		check(models_and_shadows_visible([1]) and shadows_follow([1]), label + "：接手后角色与影子仍可见贴地")

func interruption_checks() -> void:
	reset_outdoor()
	check(prepare_walk(), "准备步行中摇杆接管")
	check(sim.queue(1, 0, NEAR_START, "玩家真实任务"), "步行中追加玩家真实任务")
	var player_before: Vector2 = sim.people[0].p
	play_frame(DT, Vector2(1.0, 0.0))
	check(sim.manual and sim.people[0].p != player_before, "摇杆真实移动玩家")
	cleared_after("步行摇杆", 1)

	reset_outdoor()
	check(prepare_walk(), "准备步行中打开菜单")
	app.ui.expanded = true
	play_frame()
	cleared_after("步行菜单", 0)

	reset_outdoor()
	check(prepare_walk(), "准备步行中切人")
	sim.select(2)
	play_frame()
	# 切到屋内角色后画面按当前分区裁剪室外角色，此处只核对自主层退出和玩家选择保留。
	cleared_after("步行切人", 0, false)
	check(sim.selected == 2 and sim.teams == [[0], [1], [2, 3, 4]], "切人后的主控和队伍保持玩家选择")

	reset_outdoor()
	check(prepare_walk(), "准备步行中关闭自由活动")
	sim.people[1].auto = false
	play_frame()
	cleared_after("步行关自由活动", 0)
	check(not sim.people[1].auto, "关闭自由活动后不会被自主层重新打开")

	reset_outdoor()
	check(prepare_walk(), "准备步行中拉回队伍")
	sim.join(1)
	play_frame()
	cleared_after("步行换队", 1)
	check(sim.team(1) == [0, 1] and String(sim.people[1].tasks[0].label) == "集合",
			"重新组队保持玩家编队并保留集合任务")

	for scenario in ["story", "pause", "arcade", "using"]:
		reset_outdoor()
		check(prepare_walk(3), "准备 %s 打断户外走位" % scenario)
		match scenario:
			"story": sim.story = 0.4
			"pause": sim.pace = 0.0
			"arcade": app.arcade.active = true
			"using":
				sim.days.using = "专属小事"
				sim.days.until = sim.time + 2.0
		play_frame()
		cleared_after("步行" + scenario, 0)

	reset_outdoor()
	check(prepare_live(), "准备即时橱窗演出被菜单打断")
	app.ui.expanded = true
	play_frame()
	cleared_after("橱窗菜单", 0)

	reset_outdoor()
	check(prepare_live(), "准备即时橱窗演出被切人打断")
	sim.select(2)
	play_frame()
	cleared_after("橱窗切人", 0, false)

	reset_outdoor()
	check(prepare_live(), "准备即时橱窗演出被关闭自由活动打断")
	sim.people[1].auto = false
	play_frame()
	cleared_after("橱窗关自由活动", 0)
	check(not sim.people[1].auto, "演出中止后自由活动保持关闭")

	reset_outdoor()
	check(prepare_live(), "准备即时橱窗演出被玩家任务打断")
	check(sim.queue(1, 0, NEAR_START, "玩家真实任务"), "橱窗演出中追加玩家真实任务")
	play_frame()
	cleared_after("橱窗追加任务", 1)
	check(String(sim.people[1].tasks[0].label) == "玩家真实任务"
			and String(sim.people[1].tasks[0].get("kind", "x")) == "", "橱窗追加的真实任务字段完整")

	reset_outdoor()
	check(prepare_live(), "准备即时橱窗演出被取消任务打断")
	sim.clear(1)
	play_frame()
	cleared_after("橱窗取消任务", 0)

	reset_outdoor()
	check(prepare_live(), "准备即时橱窗演出被换队打断")
	sim.join(1)
	play_frame()
	cleared_after("橱窗换队", 1)
	check(sim.team(1) == [0, 1] and String(sim.people[1].tasks[0].label) == "集合",
			"橱窗演出中换队保留真实集合任务")

	# 自然看完后回程半途被打断，也只撤自主任务。
	reset_outdoor()
	check(trigger_outdoor(), "准备自然回程半途打断")
	var frames := 0
	while daily.route_phase != "return" and frames < 1200:
		play_frame()
		frames += 1
	check(daily.route_phase == "return" and moments.current.is_empty(), "真实看完后进入回程再介入")
	check(sim.queue(1, 0, NEAR_START, "玩家返程任务"), "回程中追加玩家真实任务")
	app.ui.expanded = true
	play_frame()
	cleared_after("回程菜单", 1)
	check(String(sim.people[1].tasks[0].label) == "玩家返程任务", "回程中止保留玩家返程任务")
	reset_outdoor()
	sample("interruptions cases=%d walk_live_return_all_clear=true real_tasks_kept=true visible=true" % interruption_cases)

func restore_matches(model, inv: Dictionary) -> bool:
	return mirrored_invariants(model) == inv

func manual_save_checks() -> void:
	reset_outdoor()
	check(trigger_outdoor(), "准备手动档在途审计")
	for step in 3:
		play_frame()
	var moved_to: Vector2 = sim.people[1].p
	var inv := invariants()
	var live_people: Array = sim.people.duplicate(true)
	check(total_own_tasks() == 1 and moved_to.distance_to(NEAR_START) > 0.08, "写盘前确在真实移动并持有内部任务")
	check(sim.save_at(SLOT, 0, false, null, 0, Callable(app.autosave, "prepare_save")), "户外在途手动档可写")
	check(sim.people == live_people and daily.active() and total_own_tasks() == 1, "手动快照不改变现场在途状态")
	var path := ProjectSettings.globalize_path(SLOT)
	var cfg := ConfigFile.new()
	check(cfg.load(path) == OK, "户外手动档能回读")
	var disk_people: Array = cfg.get_value("life", "people", [])
	check(saved_own_count(disk_people) == 0 and disk_people[1].tasks.is_empty(), "手动档磁盘不泄漏空 kind 自主任务")
	var restored = restorable(SLOT)
	check(restored != null and restored.people[1].tasks.is_empty() and saved_own_count(restored.people) == 0,
			"正式读回后无内部任务")
	check(restored.people[1].zone == 0 and restored.people[1].p.distance_to(moved_to) < 0.01
			and restored.people[1].auto and restored.team(1) == [1] and restored.selected == 0,
			"读回保持室外原位、独行自由活动与主控")
	check(restore_matches(restored, inv), "读回钱物厨房家具照片和队伍不变")
	var probe := Autonomous.new()
	probe.sanitize(restored)
	var again: Dictionary = by_kind(probe.list({"sim": restored}, 0.0), "bobo_outdoor")
	check(not probe.active() and not again.is_empty(), "读回不恢复旧在途标志，但可重新自然抽中户外")
	var proxy := {"sim": restored, "autosave": app.autosave}
	check(probe.begin_staged(proxy, again) and restored.people[1].tasks.size() == 1
			and String(restored.people[1].tasks[0].item) == Autonomous.OUTDOOR_ITEM,
			"读回后的角色可重新领到真实橱窗任务")
	probe.stand_down(restored)

	reset_outdoor()
	check(trigger_outdoor(), "准备混排真实行动的手动档")
	for step in 2:
		play_frame()
	var pos_before: Vector2 = sim.people[1].p
	check(sim.queue(1, 0, NEAR_START, "玩家真实任务"), "混排追加空 kind 玩家步行")
	check(sim.queue(1, 0, NEAR_START, "玩家整理", "整理", Autonomous.OUTDOOR_ITEM), "混排追加同物品但不同 kind 的真实行动")
	var mixed_people: Array = sim.people.duplicate(true)
	check(mixed_people[1].tasks.size() == 3 and sim.save_at(SLOT), "混排三任务可写盘")
	var mixed_cfg := ConfigFile.new()
	check(mixed_cfg.load(path) == OK, "混排档可打开")
	var saved_people: Array = mixed_cfg.get_value("life", "people", [])
	check(saved_own_count(saved_people) == 0 and saved_people[1].tasks.size() == 2,
			"混排盘面只滤掉自主户外项，保留两条真实任务与顺序")
	check(String(saved_people[1].tasks[0].label) == "玩家真实任务"
			and String(saved_people[1].tasks[1].kind) == "整理"
			and String(saved_people[1].tasks[1].item) == Autonomous.OUTDOOR_ITEM,
			"真实空 kind 步行与同物品非空 kind 反例均未被误删")
	var mixed_restore = restorable(SLOT)
	check(mixed_restore != null and mixed_restore.people[1].tasks.size() == 2
			and saved_own_count(mixed_restore.people) == 0 and mixed_restore.people[1].zone == 0
			and mixed_restore.people[1].p.distance_to(pos_before) < 0.01 and mixed_restore.people[1].auto,
			"混排读回保留真实任务、原位与自由活动授权")
	check(sim.people == mixed_people and total_own_tasks() == 1, "混排写盘不逆向修改内存现场")
	reset_outdoor()
	cleanup_test_slots()
	sample("manual_outdoor phase=approach disk_own=0 live_own=1 restored_retrigger=true mixed_kept=2")

func autosave_checks_outdoor() -> void:
	reset_outdoor()
	check(trigger_outdoor(), "准备户外自动档暂离")
	for step in 3:
		play_frame()
	check(sim.queue(1, 0, NEAR_START, "玩家真实任务"), "暂离前追加玩家任务")
	var before := invariants()
	var live_people: Array = sim.people.duplicate(true)
	var title_was: bool = app.title.active
	var welcome_was: bool = app.welcome.active
	app.title.active = false
	app.welcome.active = false
	app.user_save = AUTO_SLOT
	app.autosave.bind(AUTO_SLOT, true)
	app.autosave.begin(app, false)
	var lock := Store.new()
	check(lock.acquire(AUTO_SLOT), "隔离自动槽上锁")
	var failed: bool = app.autosave.flush(app)
	lock.release()
	check(not failed and sim.people == live_people and daily.active() and total_own_tasks() == 1,
			"自动档写失败保留户外现场与内部任务")
	check(app.autosave.flush(app), "解锁后自动档成功")
	check(not daily.active() and moments.current.is_empty() and total_own_tasks() == 0
			and sim.people[1].tasks.size() == 1
			and String(sim.people[1].tasks[0].label) == "玩家真实任务",
			"自动档成功后撤自主任务并保留玩家任务")
	var written_path := String(app.autosave._last_path)
	var cfg := ConfigFile.new()
	check(FileAccess.file_exists(ProjectSettings.globalize_path(written_path))
			and cfg.load(ProjectSettings.globalize_path(written_path)) == OK, "户外自动档真实存在可读")
	var saved_people: Array = cfg.get_value("life", "people", [])
	check(saved_own_count(saved_people) == 0 and saved_people[1].tasks.size() == 1
			and String(saved_people[1].tasks[0].label) == "玩家真实任务", "自动档磁盘无内部标记且保留真实待办")
	var restored = restorable(written_path)
	check(restored != null and saved_own_count(restored.people) == 0 and restored.people[1].zone == 0
			and restored.people[1].auto and restored.team(1) == [1]
			and restored.people[1].tasks.size() == 1 and restore_matches(restored, before),
			"暂离读回保持室外原位、自由活动、队伍、钱物与真实任务")
	var probe := Autonomous.new()
	probe.sanitize(restored)
	check(not probe.active() and by_kind(probe.list({"sim": restored}, 0.0), "bobo_outdoor").is_empty(),
			"暂离读回不恢复在途路线，且真实待办未清时不会重复排户外")
	restored.clear(1)
	check(not by_kind(probe.list({"sim": restored}, 0.0), "bobo_outdoor").is_empty(),
			"玩家清掉真实待办后，读回角色可自然再次入池")
	sample("autosave_outdoor failed_keeps_live=true success_own=0 saved_real=1 restored_zone=0 retrigger_after_clear=true")
	app.user_save = SLOT
	app.autosave.bind(SLOT, true)
	app.title.active = title_was
	app.welcome.active = welcome_was
	reset_outdoor()
	cleanup_test_slots()

func find_cross_pair(center: Vector2) -> Array:
	var candidates: Array = []
	for radius: float in [1.42, 1.52, 1.62]:
		for spoke in 40:
			var point: Vector2 = center + Vector2.RIGHT.rotated(float(spoke) * TAU / 40.0) * radius
			if not sim.nav.allows(0, point) or sim.nav.solve(0, center, point).is_empty():
				continue
			if not candidates.has(point):
				candidates.append(point)
	for left in candidates:
		for right in candidates:
			var a: Vector2 = left
			var b: Vector2 = right
			if a == b or a.distance_to(b) < 0.90 or a.distance_to(b) > 1.22:
				continue
			if sim.nav.clear(0, a, b):
				return [a, b]
	return []

func seed_for(pool: Array, kind: String, recent: Array, previous: int) -> int:
	for candidate in range(1, 8193):
		var probe_rng := RandomNumberGenerator.new()
		probe_rng.seed = candidate
		var picked: Dictionary = Choices.choose(pool, recent, previous, probe_rng)
		if String(picked.get("kind", "")) == kind:
			return candidate
	return -1

func cross_checks() -> void:
	reset_outdoor(Vector2(-50.0, -15.0), Vector2(-49.0, -9.0))
	var center := Vector2(-49.0, -9.0)
	var pair := find_cross_pair(center)
	check(pair.size() == 2, "找到可同时进行旧玩闹与户外候选的室外站位")
	if pair.size() != 2:
		return
	sim.teams = [[0, 2, 4], [1], [3]]
	sim.selected = 2
	sim.people[2].zone = 0
	sim.people[2].p = center
	sim.people[2].auto = false
	sim.people[0].zone = 0
	sim.people[0].p = pair[0]
	sim.people[0].auto = false
	sim.people[4].zone = 0
	sim.people[4].p = pair[1]
	sim.people[4].auto = false
	sim.people[1].zone = 0
	sim.people[1].p = Vector2(-50.0, -15.0)
	sim.people[1].auto = true
	sim.history.clear()
	var inv := invariants()
	var pool: Array = Choices.list(app, moments.run_left)
	pool.append_array(daily.list(app, moments.run_left))
	var play: Dictionary = by_kind(pool, "nobi_play")
	var out: Dictionary = by_kind(pool, "bobo_outdoor")
	check(not play.is_empty() and int(play.get("lead", -1)) == 0 and int(play.get("friend", -1)) == 4,
			"室外同池保留 Nobi 与 Yesbi 的旧式新玩闹")
	check(not out.is_empty(), "同池同时保留 Bobo 独行橱窗候选")
	var play_seed := seed_for(pool, "nobi_play", moments.recent, moments.previous)
	var out_seed_first := seed_for(pool, "bobo_outdoor", moments.recent, moments.previous)
	check(play_seed > 0, "真实 step 可先抽中旧玩闹")
	if play_seed > 0:
		moments.rng.seed = play_seed
		play_frame()
		check(String(moments.current.get("kind", "")) == "nobi_play" and not daily.active(),
				"先演旧玩闹时不会同时占用 Bobo 路线")
		var bobo_p: Vector2 = sim.people[1].p
		var frames := 0
		while not moments.current.is_empty() and frames < 320:
			play_frame()
			frames += 1
		check(moments.current.is_empty() and sim.people[1].tasks.is_empty() and sim.people[1].p == bobo_p,
				"旧玩闹自然结束后 Bobo 原地未被打扰")
		check(invariants() == inv, "旧玩闹交叉前后钱物队伍与自由活动均未改")
		moments.delay = 0.0
		moments.quiet = 0.0
		var next_pool: Array = Choices.list(app, moments.run_left)
		next_pool.append_array(daily.list(app, moments.run_left))
		var out_seed := seed_for(next_pool, "bobo_outdoor", moments.recent, moments.previous)
		check(out_seed > 0, "旧玩闹之后仍能自然抽中户外橱窗")
		if out_seed > 0:
			moments.rng.seed = out_seed
			play_frame()
			check(daily.active() and daily.route_kind == "bobo_outdoor" and own_tasks_for(1) == 1,
					"旧事件结束后无缝轮到独立户外路线")
			moments.halt()
		check(not daily.active() and total_own_tasks() == 0 and invariants() == inv,
				"交叉验证收尾清尽任务且无物品队伍变化")
	sample("cross pool=%s play_seed=%d out_seed=%d bobo_untouched_during_play=true" % [
		str(pool.map(func(row): return String(row.get("kind", "")))), play_seed, out_seed_first])
	reset_outdoor()

func run() -> void:
	setup_game()
	gate_checks()
	occupancy_checks()
	var near := outdoor_route_round("near-normal", NEAR_START, NEAR_PLAYER, DT)
	var far := outdoor_route_round("far-lowfps", FAR_START, FAR_PLAYER, LOW_DT, true)
	if not near.is_empty() and not far.is_empty():
		check(float(near.walk_time) < 4.0 and float(far.walk_time) > 20.0
				and float(far.walk_time) - float(near.walk_time) > 20.0
				and float(far.walk_time) < Autonomous.OUTDOOR_ROUTE_WAIT,
				"近距离早到与低帧远距离晚到均在真实限时内完成")
		check(float(far.dt) >= 0.12 and int(far.live_frames) <= 92
				and int(far.walk_frames) <= int(ceil(float(far.path) / 3.35 / 0.12)) + 4,
				"低帧样本实际按 0.12 秒步进并走完全程")
	walkaway_checks()
	exclusivity_checks()
	interruption_checks()
	manual_save_checks()
	autosave_checks_outdoor()
	cross_checks()
	print("HY_AUTONOMOUS_DAILY_OUTDOORS checks=%d failures=%d samples=%d" % [checks, failures, samples.size()])
	app.queue_free()
	cleanup_test_slots()
	quit(1 if failures > 0 else 0)
