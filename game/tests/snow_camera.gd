extends SceneTree
## 生活（life.tscn）室外默认跟随镜头回归。只读镜头世界位置，只靠模拟 _process(dt) 驱动，不改实现。
## 判据：
## 1. 室外默认：起步时是默认跟拍距离与高度；灯笼广场两向、电玩城广场朝广场（yaw=0）均不收近，
##    镜头脚下与镜头到玩家一路都在街面通行范围内（无楼体），各朝向机位同高。
## 2. 朝高楼收近：电玩城广场 yaw=PI（镜头在朝楼一侧）后退到广场，后方电玩城楼体挡住时自动收近，
##    全程不越过电玩城临街门线，收近后仍站在玩家与楼体之间、处在玩家身后。
## 3. 平滑恢复：从广场退回开阔地，逐帧机位位移无跳变，站回原处后机位与出发前基线一致
##    （水平距离、机位高度与朝向都保留），恢复用时记入报告。
## 4. 玩家手调高度（3.50 m）后同样自动收近并恢复到同一手调基线，手调值本身不被改掉。
## 5. 电玩城临街一线多处站位反向朝楼都收在门线外，正向朝广场均按默认距离跟拍。
## 用法：Godot --headless --audio-driver Dummy --path game --script res://tests/snow_camera.gd
## 追加 -- --probe 打印楼前地面通行与附近网格包围盒；-- --quick 跳过手调高度段。
const STEP := 1.0 / 60.0
const SPEED := 2.75
const PLAZA := Vector2(-49, -48)      # 电玩城广场，电玩城临街门外
const LANE := Vector2(-49, -9)        # 灯笼广场，四周无高楼
const START := Vector2(-49, -42)      # 广场南侧开阔地，往返起点
const ARCADE_FRONT := -50.35          # 电玩城临街门线（home_plan DOORS[4] 街侧落点），镜头不得越过
const ARCADE_FACADE := -50.99         # 电玩城临街立面（district 外景网格实测 z=-50.99），机位越过即入楼
const ARCADE_SIDE := Vector2(-64., -34.)  # 同一立面的左右范围
const NOMINAL_REACH := 6.2*cos(.20)           # 室外默认跟拍距离
const NOMINAL_HEIGHT := 1.35+6.2*sin(.20)          # 室外默认机位高度
const MAX_STEP := 1.5                 # 恢复途中单帧机位位移上限（米），防瞬移
const RECOVER_LIMIT := 108            # 站回原位后恢复到基线的帧数上限（1.8 秒）

var app
var sim
var frames := 0
var fails := 0
var counts := {}
var shown := {}
var probe := false
var quick := false

func _initialize() -> void:
	_run.call_deferred()

func fail(kind: String, note: String) -> void:
	fails += 1
	counts[kind] = int(counts.get(kind, 0)) + 1
	if not shown.has(kind): shown[kind] = []
	if (shown[kind] as Array).size() < 8: (shown[kind] as Array).append(note)

func check(ok: bool, kind: String, note: String) -> void:
	if not ok: fail(kind, note)

func hdist(cam: Vector3, at: Vector2) -> float:
	return Vector2(cam.x, cam.z).distance_to(at)

# 站到街面点上并清掉所有待办，队尾不再移动也不会挤进镜头。
func stand(at: Vector2) -> bool:
	if not bool(sim.nav.allows(0, at)): return false
	for i in 5: sim.clear(i)
	var a: Dictionary = sim.actor()
	a.zone = 0
	a.stair = -1.
	a.p = at
	a.busy = ""
	a.moving = false
	return true

func view(yaw: float, steps: int) -> Vector3:
	app.yaw = yaw
	for i in steps: app._process(STEP)
	frames += steps
	return app.camera.position

func pose(at: Vector2, yaw: float, steps: int) -> Vector3:
	stand(at)
	return view(yaw, steps)

# 镜头与玩家之间的地面是否全程在街面通行范围内：有一个采样落进楼体或障碍即不算无遮挡。
func clear_line(cam: Vector3, at: Vector2) -> bool:
	var a := Vector2(cam.x, cam.z)
	for i in range(41):
		if not bool(sim.nav.allows(0, at.lerp(a, i / 40.))): return false
	return true

func _probe_geometry() -> void:
	print("PROBE | 地面通行 x=-49 沿 z：")
	var line := ""
	for z in range(-54, -41):
		line += "%d:%s " % [z, "可" if bool(sim.nav.allows(0, Vector2(-49, z))) else "否"]
	print("  ", line)
	print("PROBE | 电玩城楼前附近网格世界包围盒：")
	var n := 0
	for node in app.get_node("District").find_children("*", "GeometryInstance3D", true, false):
		if not (node is MeshInstance3D or node is MultiMeshInstance3D): continue
		var box: AABB = (node as GeometryInstance3D).global_transform * (node as GeometryInstance3D).get_aabb()
		if box.size.length() < 1.5: continue
		if box.end.x < -74 or box.position.x > -24 or box.end.z < -86 or box.position.z > -34: continue
		if box.position.y > 9 or box.end.y < 0.2: continue
		print("  %s [%s] x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f" % [String(node.name), node.get_class(), box.position.x, box.end.x, box.position.y, box.end.y, box.position.z, box.end.z])
		n += 1
		if n >= 40: break
	print("PROBE | 站电玩城广场 yaw=PI 机位=", pose(PLAZA, PI, 2), " yaw=0 机位=", pose(PLAZA, 0., 2))

# 室外默认与无障碍：开阔处按玩家跟拍距离摆放，不误收近；广场反向确实落在楼内。
func _open_checks() -> void:
	check(absf(float(app.distance) - NOMINAL_REACH) < .001 and absf(float(app.height_m) - NOMINAL_HEIGHT) < .001 and not bool(app.bird), "起步不是室外默认跟拍", "距离 %.3f 高度 %.3f 鸟瞰 %s" % [float(app.distance), float(app.height_m), str(app.bird)])
	var heights: Array = []
	for yaw in [0., PI]:
		if not stand(LANE):
			fail("灯笼广场不可站", str(LANE))
			continue
		var cam := view(yaw, 30)
		var tag := "灯笼广场 yaw=%.2f" % yaw
		check(absf(hdist(cam, LANE) - NOMINAL_REACH) < .03, "无障碍处镜头被收近", "%s 水平距离 %.3f 期望 %.2f 机位 %s" % [tag, hdist(cam, LANE), NOMINAL_REACH, str(cam)])
		check(clear_line(cam, LANE), "无障碍处镜头到玩家之间有楼体", "%s 机位 %s" % [tag, str(cam)])
		heights.append(cam.y)
	if heights.size() == 2 and absf(float(heights[0]) - float(heights[1])) > .02:
		fail("开阔处不同朝向机位高度不同", "灯笼广场 %.3f / %.3f" % [float(heights[0]), float(heights[1])])
	if not stand(PLAZA):
		fail("电玩城广场不可站", str(PLAZA))
		return
	# 朝广场：镜头在玩家南侧开阔地，不应收近。
	var south := view(0., 30)
	check(absf(hdist(south, PLAZA) - NOMINAL_REACH) < .03, "广场朝开阔处镜头被收近", "水平距离 %.3f 期望 %.2f 机位 %s" % [hdist(south, PLAZA), NOMINAL_REACH, str(south)])
	check(clear_line(south, PLAZA), "广场朝开阔处镜头后方有遮挡", "机位 %s" % str(south))
	check(south.z > ARCADE_FRONT + 1., "广场朝开阔处机位不在玩家南侧", "机位 %s" % str(south))
	# 同一站位的反向名义机位（由 yaw=0 基线关于玩家镜像得到）应落在电玩城楼内：此时收近才算被楼挡住。
	var nominal_north := Vector2(2. * PLAZA.x - south.x, 2. * PLAZA.y - south.z)
	check(nominal_north.y < ARCADE_FACADE, "广场反向名义机位并未被楼体挡住，用例失效", "名义镜像点 %s（立面 %.2f）" % [str(nominal_north), ARCADE_FACADE])
	print("OPEN | 灯笼广场 yaw0/yawPI 高度 %.3f/%.3f | 电玩城广场 yaw0 机位 %s 水平%.2f | 反向名义镜像点 %s 通行=%s（应为否）" % [float(heights[0]) if heights.size() > 0 else -1., float(heights[1]) if heights.size() > 1 else -1., str(south), hdist(south, PLAZA), str(nominal_north), str(bool(sim.nav.allows(0, nominal_north)))])

# 楼前一线多处站位：反向朝楼（yaw=PI）收近且不越过门线，正向朝广场（yaw=0）保持默认跟拍距离。
func _front_checks() -> void:
	var used := 0
	var blocked_count := 0
	var worst_z := INF
	var most := 0.
	for x in [-58., -55., -52., -46., -43., -40.]:
		for z in [-48., -46.5, -44.]:
			var at := Vector2(x, z)
			if not stand(at): continue
			var south := view(0., 33)
			if hdist(south, at) < NOMINAL_REACH - .03: continue
			var tag := "楼前 (%.1f,%.1f)" % [x, z]
			used += 1
			check(absf(hdist(south, at) - NOMINAL_REACH) < .03, "楼前朝广场时镜头被误收近", "%s yaw=0 水平 %.3f 机位 %s" % [tag, hdist(south, at), str(south)])
			check(clear_line(south, at), "楼前朝广场时镜头到玩家之间有遮挡", "%s 机位 %s" % [tag, str(south)])
			# 反向名义机位（yaw=0 基线关于玩家镜像）越过电玩城临街立面即被楼体挡住。
			var mirror := Vector2(2. * at.x - south.x, 2. * at.y - south.z)
			var blocked := mirror.x > ARCADE_SIDE.x and mirror.x < ARCADE_SIDE.y and mirror.y < ARCADE_FACADE
			var north := view(PI, 99)
			var reach := hdist(north, at)
			worst_z = minf(worst_z, north.z)
			check(north.z >= ARCADE_FRONT - .02, "楼前朝楼时镜头越过电玩城门线", "%s 机位 %s" % [tag, str(north)])
			if blocked:
				blocked_count += 1
				most = maxf(most, reach)
				check(reach < NOMINAL_REACH - .5, "楼前朝楼时未自动收近", "%s 水平 %.3f 机位 %s" % [tag, reach, str(north)])
			elif mirror.y > ARCADE_FACADE + .4:
				check(absf(reach - NOMINAL_REACH) < .03, "楼前未受遮挡处反向镜头被误收近", "%s 水平 %.3f 机位 %s" % [tag, reach, str(north)])
	check(used >= 6, "电玩城楼前可用站位样本不足", "只有 %d 处" % used)
	check(blocked_count >= 4, "电玩城楼前受遮挡样本不足", "只有 %d 处" % blocked_count)
	print("FRONT | 楼前 %d 处站位（受楼体遮挡 %d 处）| 朝楼机位最近 z=%.3f（门线 %.2f）受挡时最大水平 %.3f | 朝广场均 %.2f" % [used, blocked_count, worst_z, ARCADE_FRONT, most, NOMINAL_REACH])

# 后退到电玩城广场（镜头退入楼体一侧）再退回开阔地：收近、不穿楼、平滑恢复。
func _approach_and_recover(label: String, custom_height: float) -> void:
	var want_height := custom_height if custom_height > 0. else NOMINAL_HEIGHT
	app.height_m = want_height
	app.distance = NOMINAL_REACH
	app.bird = false
	app.yaw = PI
	if not stand(START):
		fail("往返起点不可站", str(START))
		return
	var base := view(PI, 40)
	var base_reach := hdist(base, START)
	check(absf(base_reach - NOMINAL_REACH) < .03, "起步开阔处跟拍距离不符", "%s 水平距离 %.3f 期望 %.2f 机位 %s" % [label, base_reach, NOMINAL_REACH, str(base)])
	check(clear_line(base, START), "起步开阔处镜头到玩家之间有遮挡", "%s 机位 %s" % [label, str(base)])
	# 第一阶段：按住 S 朝镜头一侧（北，电玩城）走到广场。
	var at := START
	var prev: Vector3 = app.camera.position
	var north_step := 0.
	var north_floor := INF
	var blocked_reach := base_reach
	for i in 600:
		var next := at + Vector2(0., -SPEED * STEP)
		if next.y < PLAZA.y or not bool(sim.nav.allows(0, next)): break
		sim.actor().p = next
		at = next
		app._process(STEP)
		frames += 1
		var c: Vector3 = app.camera.position
		north_step = maxf(north_step, c.distance_to(prev))
		prev = c
		north_floor = minf(north_floor, c.z)
		blocked_reach = hdist(c, at)
	check(at.distance_to(PLAZA) < .05, "未能走到电玩城广场", "%s 停在 %s" % [label, str(at)])
	# 站定后继续观察：收近到位且全程不越过临街门线。
	for i in 75:
		app._process(STEP)
		frames += 1
		var c: Vector3 = app.camera.position
		north_step = maxf(north_step, c.distance_to(prev))
		prev = c
		north_floor = minf(north_floor, c.z)
		blocked_reach = hdist(c, at)
	var held: Vector3 = app.camera.position
	print("BLOCK | %s | 广场机位 %s 水平%.2f 高%.3f | 基线 水平%.2f 高%.3f | 后退全程最近 z=%.3f（门线 %.2f）最大帧位移 %.2f" % [label, str(held), blocked_reach, held.y, base_reach, base.y, north_floor, ARCADE_FRONT, north_step])
	check(north_floor >= ARCADE_FRONT - .02, "收近途中镜头越进电玩城楼体", "%s 最近 z=%.3f（门线 %.2f）" % [label, north_floor, ARCADE_FRONT])
	check(held.z >= ARCADE_FRONT - .02, "收近后镜头仍在电玩城楼体内", "%s 机位 %s" % [label, str(held)])
	check(blocked_reach < base_reach - .5, "后方被高楼挡住时未自动收近", "%s 收近后水平距离 %.3f 基线 %.3f" % [label, blocked_reach, base_reach])
	check(blocked_reach > .7, "收近过头贴到玩家身上", "%s 收近后水平距离 %.3f" % [label, blocked_reach])
	check(held.z < at.y - .4, "收近后镜头不在玩家靠楼一侧（不再是身后跟拍）", "%s 机位 %s 玩家 %s" % [label, str(held), str(at)])
	check(held.y > .35 and held.y < 8., "收近后机位高度异常", "%s 机位 %s" % [label, str(held)])
	# 第二阶段：按住 W 离开楼前，退回起点并等镜头稳定。
	var back_step := 0.
	var back_floor := INF
	var arrived := -1
	var settle := -1
	prev = app.camera.position
	for i in 700:
		if at.y < START.y:
			var next := at + Vector2(0., SPEED * STEP)
			if next.y >= START.y: next = START
			sim.actor().p = next
			at = next
		app._process(STEP)
		frames += 1
		var c: Vector3 = app.camera.position
		back_step = maxf(back_step, c.distance_to(prev))
		prev = c
		back_floor = minf(back_floor, c.z)
		if at.distance_to(START) < .001:
			if arrived < 0: arrived = 0
			arrived += 1
			if arrived > RECOVER_LIMIT + 30: break
			if settle < 0 and c.distance_to(base) < .03: settle = arrived
			# 到达上限前多留 30 帧确认不再漂移。
			if settle >= 0 and arrived - settle >= 30: break
	var done: Vector3 = app.camera.position
	var miss := done.distance_to(base)
	print("RECOVER | %s | 回位机位 %s | 基线 %s 误差 %.3f | 水平%.3f 高%.3f（基线 %.2f / %.3f）| 恢复用时 %.2f s | 回程最近 z=%.3f 最大帧位移 %.2f | 手调高度 %.2f" % [label, str(done), str(base), miss, hdist(done, START), done.y, base_reach, base.y, (maxf(0., settle) * STEP), back_floor, back_step, float(app.height_m)])
	check(back_floor >= ARCADE_FRONT - .02, "离开途中镜头越进电玩城楼体", "%s 最近 z=%.3f" % [label, back_floor])
	check(settle >= 0 and settle <= RECOVER_LIMIT, "离开后未及时平滑恢复到基线", "%s 恢复用时 %s 帧，机位误差 %.3f" % [label, str(settle), miss])
	check(miss < .03, "离开后未回到原机位（距离、高度或朝向未保留）", "%s 机位 %s 基线 %s 误差 %.3f" % [label, str(done), str(base), miss])
	check(absf(hdist(done, START) - base_reach) < .02, "离开后跟拍距离未保留", "%s 水平 %.3f 基线 %.3f" % [label, hdist(done, START), base_reach])
	check(absf(done.y - base.y) < .02, "离开后机位高度未保留", "%s 高 %.3f 基线 %.3f" % [label, done.y, base.y])
	check(done.z < START.y - .4, "离开后镜头不在玩家身后", "%s 机位 %s" % [label, str(done)])
	check(back_step <= MAX_STEP, "离开时镜头跳变", "%s 单帧最大位移 %.3f 超过 %.2f" % [label, back_step, MAX_STEP])
	check(north_step <= MAX_STEP, "收近过程中镜头跳变", "%s 单帧最大位移 %.3f 超过 %.2f" % [label, north_step, MAX_STEP])
	check(absf(float(app.height_m) - want_height) < .001, "自动收近改掉了玩家的机位高度设置", "%s height_m %.3f 期望 %.2f" % [label, float(app.height_m), want_height])
	check(absf(float(app.distance) - NOMINAL_REACH) < .001, "自动收近改掉了玩家的跟拍距离设置", "%s distance %.3f" % [label, float(app.distance)])

func _report() -> void:
	var kinds := counts.keys()
	kinds.sort()
	for kind in kinds:
		print("FAIL | %s: %d" % [str(kind), int(counts[kind])])
		for note in (shown[kind] as Array): print("  - ", note)
	print("RESULT: %s | failures=%d | frames=%d" % ["FAIL" if fails > 0 else "PASS", fails, frames])

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--probe": probe = true
		elif arg == "--quick": quick = true
	app = load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.ui.hide()
	sim = app.sim
	sim.pace = 1.
	# 等价于玩家按 R：清掉可能保存过的镜头检查点，保证从室外默认跟拍开始。
	app.checkpoint = []
	app.reset_camera()
	await process_frame
	print("=== snow_camera | life.tscn 室外默认跟拍（步长 1/60 s，%s）===" % ["精简" if quick else "全量"])
	if probe: _probe_geometry()
	_open_checks()
	_front_checks()
	_approach_and_recover("默认跟拍", 0.)
	if not quick: _approach_and_recover("手调高度", 3.5)
	_report()
	app.queue_free()
	await process_frame
	await create_timer(.2).timeout
	quit(1 if fails > 0 else 0)
