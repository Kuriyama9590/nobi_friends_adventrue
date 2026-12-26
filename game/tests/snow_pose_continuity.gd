extends SceneTree
# 专项几何复核：圣诞小屋 life.tscn「coats」近景（试帽 → 换装选择 → 收尾）。
# 无头静音运行；退出码 0=通过，1=几何/状态失败，2=环境不合。
# 只写本测试脚本，不改产品代码。

const LIFE = preload("res://snow_street/life.tscn")

# 阈值运行前固定，不因结果调整。
const GRIP_MAX := 0.07        # 手爪到道具握点的残差上限；既有已握定态基线约 0.032-0.042
const PAW_PROP_MAX := 0.26    # 手爪到帽/叠衣中心的直接距离上限；按 IK 目标与固定偏置估算
const HEAD_AXIS_MAX := 0.12   # 头关节相对模型竖轴偏移上限，沿用同骨架既有几何测试
const HEAD_DRIFT_MAX := 0.06  # 同页内头相对身体局部位置分量波动上限
const HEAD_STEP_MAX := 0.06   # 相邻采样间头局部位置跳变上限
const AGES := [0.0, 0.016, 0.066, 0.2, 0.5, 0.9, 1.4, 2.2]

# 道具局部握持锚点/偏置，由 tale_coats 的握持关系反推。
const HAT_SINGLE_ANCHOR := Vector3(-0.18, 0.01, -0.03)
const HAT_DOUBLE_OFFSET := Vector3(0.0, 0.015, 0.0)
const STACK_OFFSET := Vector3(0.0, -0.06, 0.0)

var g
var d
var sim
var failures := 0
var checks := 0

var worst_axis := 0.0
var worst_axis_at := ""
var worst_drift := 0.0
var worst_drift_at := ""
var worst_step := 0.0
var worst_step_at := ""
var worst_grip := 0.0
var worst_grip_at := ""
var worst_paw := 0.0
var worst_paw_at := ""
var max_turn_deg := 0.0
var max_turn_at := ""
var prev_page_heads := {}
var prev_page_paw := {}
var worst_cross := 0.0
var worst_cross_at := ""


func _initialize() -> void:
	var user_path := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	var verify_path := ProjectSettings.globalize_path("res://builds/verify/").replace("\\", "/").to_lower()
	if user_path == "" or verify_path == "" or not user_path.begins_with(verify_path) \
			or AudioServer.get_driver_name() != "Dummy" \
			or DisplayServer.get_name() != "headless":
		printerr("ENV_FAIL user=%s verify=%s audio=%s display=%s" % [
			user_path, verify_path, AudioServer.get_driver_name(), DisplayServer.get_name()])
		quit(2)
		return
	print("ENV user=%s audio=%s display=%s" % [
		ProjectSettings.globalize_path("user://"), AudioServer.get_driver_name(), DisplayServer.get_name()])
	run.call_deferred()


func run() -> void:
	g = LIFE.instantiate()
	root.add_child(g)
	g.set_process(false)
	d = g.tale
	sim = g.sim
	d.begin()
	g.eve.audio = false
	g.tick(0.)
	await process_frame
	d.reset()
	d.st.auto_read = false
	d.st.away = false
	d.st.key = "coats"
	d.st.line = 0
	sim.done.erase("tale_cue")
	for i in 5:
		sim.clear(i)
	sim.story = 0.0
	sim.meeting = false
	g.ui.motion_off = false
	d.go_to(true)
	paint_at(0.0)

	_expect(d.st.key == "coats" and d.st.line == 0 and d.action == "" and d.talking,
		"直接落到 coats:0 失败 key=%s line=%d action=%s talking=%s" % [
			str(d.st.key), int(d.st.line), str(d.action), str(d.talking)])
	_sample_page("line0_try_hat", 0, "single", "none", false)

	for ln in [1, 2, 3]:
		d.choose()
		paint_at(0.0)
		_expect(d.st.key == "coats" and d.st.line == ln and d.action == "" and d.talking,
			"翻页到 coats:%d 失败 key=%s line=%d action=%s talking=%s" % [
				ln, str(d.st.key), int(d.st.line), str(d.action), str(d.talking)])
		_sample_page("line%d_try_hat" % ln, ln, "single", "none", false)

	d.choose()
	paint_at(0.0)
	_expect(d.st.key == "coats" and d.st.line == 4 and d.action == "clothes" and not d.talking,
		"进入 coats:4 clothes 选择失败 key=%s line=%d action=%s talking=%s" % [
			str(d.st.key), int(d.st.line), str(d.action), str(d.talking)])
	_sample_page("line4_choose_clothes", 4, "double", "double", false)

	d.choose()
	paint_at(0.0)
	_expect(d.st.key == "coats" and d.action == "" and d.talking,
		"执行 clothes 选择失败 key=%s line=%d action=%s talking=%s" % [
			str(d.st.key), int(d.st.line), str(d.action), str(d.talking)])
	_expect(sim.people.all(func(a): return a.look == 11), "clothes 选择后并非所有人 look==11")
	_expect(bool(sim.done.get("tale_wore_gala", false)), "clothes 选择后 tale_wore_gala 应为 true")
	_expect(str(sim.done.get("tale_cue", "")) == "coats:4",
		"clothes cue 记录应为 coats:4，实为 %s" % str(sim.done.get("tale_cue", "")))
	var after_ln: int = int(d.st.line)
	_expect(after_ln == 4 or after_ln == 5, "clothes 选择后行号应为 4 或 5，实为 %d" % after_ln)
	if after_ln == 4 or after_ln == 5:
		_sample_page("after_clothes", after_ln, "none", "none", true)
	if after_ln == 4:
		if d.talking:
			d.choose()
			paint_at(0.0)
		_expect(d.st.key == "coats" and d.st.line == 5,
			"推进到 coats:5 失败 key=%s line=%d" % [str(d.st.key), int(d.st.line)])
		if d.st.key == "coats" and d.st.line == 5:
			_sample_page("line5_end", 5, "none", "none", true)

	print("SUMMARY checks=%d failures=%d head_axis=%.4f(%s) head_drift=%.4f(%s) head_step=%.4f(%s) cross=%.4f(%s) max_turn=%.2fdeg(%s) grip=%.4f(%s) paw_prop=%.4f(%s)" % [
		checks, failures, worst_axis, worst_axis_at, worst_drift, worst_drift_at,
		worst_step, worst_step_at, worst_cross, worst_cross_at, max_turn_deg, max_turn_at,
		worst_grip, worst_grip_at, worst_paw, worst_paw_at])
	print("RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	g.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)


func paint_at(age: float) -> void:
	d.age = age
	g._update_view()
	g.ui.render()


func _expect(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 40:
			printerr("FAIL ", msg)


func _head_node(i: int):
	var m = g.art.models[i]
	if i == 4:
		var rj = m.get("root_joint")
		if rj is Node3D:
			return rj
	return m.parts.head


func _head_local(m: Node3D, head: Node3D) -> Vector3:
	var off: Vector3 = head.global_position - m.global_position
	var frame: Basis = m.global_transform.basis.orthonormalized()
	return frame.inverse() * off


func _visible(n) -> bool:
	return is_instance_valid(n) and n is Node3D and n.is_visible_in_tree()


func _prop(handle: String):
	var props = d.stage.props
	if props == null:
		return null
	var cached = props.cached
	if cached == null or not (cached is Dictionary):
		return null
	return cached.get(handle)


func _record_contact(value: float, limit: float, is_grip: bool, what: String, label: String, age: float) -> void:
	var where := "%s age=%.3f %s" % [label, age, what]
	if is_grip:
		if value > worst_grip or not is_finite(value):
			worst_grip = value
			worst_grip_at = where
	else:
		if value > worst_paw or not is_finite(value):
			worst_paw = value
			worst_paw_at = where
	_expect(is_finite(value) and value <= limit, "%s 距离=%.4f 上限=%.3f" % [where, value, limit])


func _measure_props(label: String, age: float, hat_mode: String, stack_mode: String, hidden: bool) -> Dictionary:
	var gmax := 0.0
	var pmax := 0.0
	var hat = _prop("tale_coats_hat")
	var stack = _prop("tale_coats_stack")

	if hidden:
		_expect(not _visible(hat), "%s age=%.3f 收尾帽子应隐藏但仍可见" % [label, age])
		_expect(not _visible(stack), "%s age=%.3f 收尾叠衣应隐藏但仍可见" % [label, age])
		return {"grip": gmax, "paw": pmax}

	if hat_mode == "single":
		var ok := _visible(hat)
		_expect(ok, "%s age=%.3f 单爪试帽阶段帽子应可见" % [label, age])
		if ok:
			var paw: Vector3 = g.art.models[1].parts.right_hand.global_position
			var grip: float = paw.distance_to(hat.to_global(HAT_SINGLE_ANCHOR))
			var dist: float = paw.distance_to(hat.global_position)
			gmax = maxf(gmax, grip)
			pmax = maxf(pmax, dist)
			_record_contact(grip, GRIP_MAX, true, "Bobo右爪-帽握点", label, age)
			_record_contact(dist, PAW_PROP_MAX, false, "Bobo右爪-帽心", label, age)
	elif hat_mode == "double":
		var ok := _visible(hat)
		_expect(ok, "%s age=%.3f 双爪捧帽阶段帽子应可见" % [label, age])
		if ok:
			var m1 = g.art.models[1]
			var pl: Vector3 = m1.parts.left_hand.global_position
			var pr: Vector3 = m1.parts.right_hand.global_position
			var pmid := (pl + pr) * 0.5
			var grip: float = hat.global_position.distance_to(pmid + HAT_DOUBLE_OFFSET)
			var dl: float = pl.distance_to(hat.global_position)
			var dr: float = pr.distance_to(hat.global_position)
			gmax = maxf(gmax, grip)
			pmax = maxf(pmax, maxf(dl, dr))
			_record_contact(grip, GRIP_MAX, true, "Bobo双爪中点-帽心", label, age)
			_record_contact(dl, PAW_PROP_MAX, false, "Bobo左爪-帽心", label, age)
			_record_contact(dr, PAW_PROP_MAX, false, "Bobo右爪-帽心", label, age)

	if stack_mode == "double":
		var ok := _visible(stack)
		_expect(ok, "%s age=%.3f 托叠衣阶段叠衣应可见" % [label, age])
		if ok:
			var m2 = g.art.models[2]
			var pl: Vector3 = m2.parts.left_hand.global_position
			var pr: Vector3 = m2.parts.right_hand.global_position
			var pmid := (pl + pr) * 0.5
			var grip: float = stack.global_position.distance_to(pmid + STACK_OFFSET)
			var dl: float = pl.distance_to(stack.global_position)
			var dr: float = pr.distance_to(stack.global_position)
			gmax = maxf(gmax, grip)
			pmax = maxf(pmax, maxf(dl, dr))
			_record_contact(grip, GRIP_MAX, true, "Bibi双爪中点-叠衣握点", label, age)
			_record_contact(dl, PAW_PROP_MAX, false, "Bibi左爪-叠衣心", label, age)
			_record_contact(dr, PAW_PROP_MAX, false, "Bibi右爪-叠衣心", label, age)

	return {"grip": gmax, "paw": pmax}


func _sample_page(label: String, ln: int, hat_mode: String, stack_mode: String, hidden: bool) -> void:
	var page_min := {}
	var page_max := {}
	var page_prev := {}
	var page_prev_q := {}
	var page_axis := 0.0
	var page_drift := 0.0
	var page_step := 0.0
	var page_turn := 0.0
	var page_grip := 0.0
	var page_paw := 0.0
	var vis_ids: Array = []
	var head_base := Vector3.ZERO
	var hat_rel_seen := false

	for k in AGES.size():
		var age: float = AGES[k]
		paint_at(age)
		if d.st.key != "coats" or d.st.line != ln:
			_expect(false, "%s age=%.3f 舞台页错位 key=%s line=%d 期望 line=%d" % [
				label, age, str(d.st.key), int(d.st.line), ln])
			break

		var pr: Dictionary = _measure_props(label, age, hat_mode, stack_mode, hidden)
		page_grip = maxf(page_grip, float(pr["grip"]))
		page_paw = maxf(page_paw, float(pr["paw"]))

		# 跨页连续性：头在模型局部坐标中的位置、帽相对 Bobo 右爪的偏移不应在翻页/选择瞬间跳开。
		if k == 0:
			if not prev_page_heads.is_empty():
				for i in 5:
					var pm: Node3D = g.art.models[i]
					if not pm.visible or not prev_page_heads.has(i):
						continue
					var phead = _head_node(i)
					if phead == null or not (phead is Node3D):
						continue
					var jump: float = _head_local(pm, phead).distance_to(prev_page_heads[i])
					page_step = maxf(page_step, jump)
					if jump > worst_cross or not is_finite(jump):
						worst_cross = jump
						worst_cross_at = "%s 角色%d 头" % [label, i]
					_expect(is_finite(jump) and jump <= HEAD_STEP_MAX,
						"%s 跨页头局部跳变 角色%d=%.4f 上限=%.3f" % [label, i, jump, HEAD_STEP_MAX])
			if hat_mode == "single" and prev_page_paw.has("hat") and _visible(_prop("tale_coats_hat")):
				var hnow = _prop("tale_coats_hat")
				var rnow: Vector3 = hnow.global_position - g.art.models[1].parts.right_hand.global_position
				var rjump: float = rnow.distance_to(prev_page_paw["hat"])
				hat_rel_seen = true
				if rjump > worst_cross or not is_finite(rjump):
					worst_cross = rjump
					worst_cross_at = "%s 帽-右爪相对跳变" % label
				_expect(is_finite(rjump) and rjump <= GRIP_MAX,
					"%s 跨页帽相对右爪跳变=%.4f 上限=%.3f" % [label, rjump, GRIP_MAX])
			if hidden:
				prev_page_paw.erase("hat")
				prev_page_paw.erase("stack")

		for i in 5:
			var m: Node3D = g.art.models[i]
			if not m.visible:
				continue
			var head = _head_node(i)
			if head == null or not (head is Node3D):
				continue
			if k == 0:
				vis_ids.append(i)
			var local: Vector3 = _head_local(m, head)
			var axis: float = Vector2(local.x, local.z).length()
			page_axis = maxf(page_axis, axis)
			if axis > worst_axis or not is_finite(axis):
				worst_axis = axis
				worst_axis_at = "%s age=%.3f 角色%d" % [label, age, i]
			_expect(is_finite(axis) and axis <= HEAD_AXIS_MAX,
				"%s age=%.3f 角色%d 头轴偏移=%.4f 上限=%.3f" % [label, age, i, axis, HEAD_AXIS_MAX])

			if not page_min.has(i):
				page_min[i] = local
				page_max[i] = local
			else:
				var mn: Vector3 = page_min[i]
				var mx: Vector3 = page_max[i]
				page_min[i] = Vector3(minf(mn.x, local.x), minf(mn.y, local.y), minf(mn.z, local.z))
				page_max[i] = Vector3(maxf(mx.x, local.x), maxf(mx.y, local.y), maxf(mx.z, local.z))

			if page_prev.has(i):
				var st: float = local.distance_to(page_prev[i])
				page_step = maxf(page_step, st)
				if st > worst_step or not is_finite(st):
					worst_step = st
					worst_step_at = "%s age=%.3f 角色%d" % [label, age, i]
				_expect(is_finite(st) and st <= HEAD_STEP_MAX,
					"%s age=%.3f 角色%d 头局部跳变=%.4f 上限=%.3f" % [label, age, i, st, HEAD_STEP_MAX])

			var q: Quaternion = head.global_transform.basis.orthonormalized().get_rotation_quaternion()
			if page_prev_q.has(i):
				var q0: Quaternion = page_prev_q[i]
				var dotv: float = clampf(absf(q0.dot(q)), 0.0, 1.0)
				var deg: float = rad_to_deg(2.0 * acos(dotv))
				page_turn = maxf(page_turn, deg)
			page_prev[i] = local
			page_prev_q[i] = q

	for i in page_min:
		var span: Vector3 = page_max[i] - page_min[i]
		var drift: float = maxf(span.x, maxf(span.y, span.z))
		page_drift = maxf(page_drift, drift)
		if drift > worst_drift or not is_finite(drift):
			worst_drift = drift
			worst_drift_at = "%s 角色%d" % [label, i]
		_expect(is_finite(drift) and drift <= HEAD_DRIFT_MAX,
			"%s 角色%d 头局部漂移=%.4f 上限=%.3f" % [label, i, drift, HEAD_DRIFT_MAX])

	# 保存本页末帧快照，供下一页/下一阶段做跨页跳变检查。
	for i in 5:
		var pm2: Node3D = g.art.models[i]
		var phead2 = _head_node(i)
		if pm2.visible and phead2 != null and phead2 is Node3D:
			prev_page_heads[i] = _head_local(pm2, phead2)
		elif prev_page_heads.has(i):
			prev_page_heads.erase(i)
	if hidden:
		prev_page_paw.erase("hat")
		prev_page_paw.erase("stack")
	else:
		var h = _prop("tale_coats_hat")
		if _visible(h):
			if hat_mode == "single":
				prev_page_paw["hat"] = h.global_position - g.art.models[1].parts.right_hand.global_position
			elif hat_mode == "double":
				var m1b: Node3D = g.art.models[1]
				var mid1: Vector3 = (m1b.parts.left_hand.global_position + m1b.parts.right_hand.global_position) * 0.5
				prev_page_paw["hat"] = h.global_position - mid1
		var stk = _prop("tale_coats_stack")
		if _visible(stk):
			var m2b: Node3D = g.art.models[2]
			var mid2: Vector3 = (m2b.parts.left_hand.global_position + m2b.parts.right_hand.global_position) * 0.5
			prev_page_paw["stack"] = stk.global_position - mid2

	if page_turn > max_turn_deg:
		max_turn_deg = page_turn
		max_turn_at = label
	print("PAGE %s line=%d actors=%s axis=%.4f drift=%.4f step=%.4f turn=%.2fdeg grip=%.4f paw=%.4f" % [
		label, ln, str(vis_ids), page_axis, page_drift, page_step, page_turn, page_grip, page_paw])
