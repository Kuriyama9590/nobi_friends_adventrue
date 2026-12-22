extends SceneTree

## 北巷桥下左行双车道车辆轨迹验证：核对 res://snow_street/north_cars.gd 的 sample(t)。
## 覆盖字段契约、几何/车道/切向、24 s 信号同步、停止线与起步、斑马线净空、平顺与界外循环、
## 同车道间距、相对车道间距、刹车灯语义、周期性与返回值隔离。
## 运行：Godot --headless --audio-driver Dummy --path game --script res://tests/north_cars.gd

const Cars = preload("res://snow_street/north_cars.gd")
const Cycle = preload("res://snow_street/cycle.gd")
const CARS_PATH := "res://snow_street/north_cars.gd"

const CAR_COUNT := 6
const CAR_LENGTH := 4.6
const CAR_HALF_LEN := 2.3
const CAR_HALF_WIDTH := 0.965
const EAST_Z := -63.5
const WEST_Z := -60.5
const CURVE_X := 21.0
const CURVE_Z := -122.0
const EAST_R := 58.5
const WEST_R := 61.5
const EAST_ARC := EAST_R * PI * 0.5
const WEST_ARC := WEST_R * PI * 0.5
const STRAIGHT_START := 21.0
const STRAIGHT_END := 126.0
const CROSS_X := 38.5
const CROSS_HALF := 1.8
const CROSS_MIN_X := CROSS_X - CROSS_HALF
const CROSS_MAX_X := CROSS_X + CROSS_HALF
const ROAD_MIN_Z := -65.46
const ROAD_MAX_Z := -58.54
const STOP_EAST := 34.0
const STOP_WEST := 43.0
const STOP_MARGIN := 0.25
const EAST_STOP_CENTER := 31.45
const WEST_STOP_CENTER := 45.55
const CRUISE := 10.0
const LAUNCH_ACCEL := 3.0
const BRAKE_DECEL := 2.0
const PERIOD := 24.0
const LOOP := 72.0
const EXT := 24.0
const CAR_KEYS := ["id", "x", "z", "yaw", "brake"]

const T_FROM := -72.0
const T_TO := 168.0
const DT := 1.0 / 30.0
const MAX_STEP := CRUISE * DT + 0.01
const MAX_YAW_STEP := 0.02
const WRAP_MIN_MARGIN := 23.6
const MIN_LANE_GAP := 50.0
const MIN_SAME_VISIBLE := 20.0
const MIN_CROSS_LANE := 2.99

var checks := 0
var failed := 0
var printed_failures := 0

# 扫描统计，用于交付说明。
var sweep_samples := 0
var min_non_green_gap := INF
var cat_min_gap := [INF, INF, INF, INF]
var cat_samples := [0, 0, 0, 0]
var occ_min := [INF, INF]
var occ_max := [-INF, -INF]
var cross_events := [0, 0]
var wrap_counts := [0, 0, 0, 0, 0, 0]
var wrap_intervals := 0
var min_wrap_margin := INF
var max_normal_step := 0.0
var max_visible_step := 0.0
var max_normal_yaw := 0.0
var max_visible_yaw := 0.0
var min_same_lane_gap := INF
var min_same_visible := INF
var min_cross_lane_distance := INF
var region_counts := [0, 0, 0, 0, 0, 0]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	_check_contract()
	_check_timing()
	_check_periodicity()
	_check_freshness()
	_check_sweep()
	print("North cars timing: east stop x=%.2f front=%.2f gap_line=%.2f gap_cross=%.2f; "
		% [EAST_STOP_CENTER, EAST_STOP_CENTER + CAR_HALF_LEN,
			STOP_EAST - (EAST_STOP_CENTER + CAR_HALF_LEN), CROSS_MIN_X - (EAST_STOP_CENTER + CAR_HALF_LEN)]
		+ "west stop x=%.2f front=%.2f gap_line=%.2f gap_cross=%.2f"
		% [WEST_STOP_CENTER, WEST_STOP_CENTER - CAR_HALF_LEN,
			(WEST_STOP_CENTER - CAR_HALF_LEN) - STOP_WEST, (WEST_STOP_CENTER - CAR_HALF_LEN) - CROSS_MAX_X])
	print("North cars sweep: samples=%d regions=%s min_non_green_gap=%.4f "
		% [sweep_samples, str(region_counts), min_non_green_gap]
		+ "before=%.4f walk=%.4f after=%.4f other=%.4f"
		% [cat_min_gap[0], cat_min_gap[1], cat_min_gap[2], cat_min_gap[3]])
	print("North cars crossing: east occ=[%.4f,%.4f] events=%d; west occ=[%.4f,%.4f] events=%d"
		% [occ_min[0], occ_max[0], cross_events[0], occ_min[1], occ_max[1], cross_events[1]])
	print("North cars continuity: wraps=%s wrap_intervals=%d min_wrap_margin=%.3f "
		% [str(wrap_counts), wrap_intervals, min_wrap_margin]
		+ "max_step=%.4f visible_step=%.4f max_yaw=%.5f visible_yaw=%.5f"
		% [max_normal_step, max_visible_step, max_normal_yaw, max_visible_yaw])
	print("North cars spacing: min_same_lane=%.3f min_same_visible=%.3f min_cross_lane=%.4f"
		% [min_same_lane_gap, min_same_visible, min_cross_lane_distance])
	print("North cars: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if printed_failures < 25:
			printed_failures += 1
			push_error(message)


func _finite(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT and is_finite(float(value))


func _visible(x: float, z: float) -> bool:
	# 与 stage.gd 的可见条件一致。
	return x < STRAIGHT_END and z > CURVE_Z


func _outside_margin(x: float, z: float) -> float:
	# 0 为可见边界；正值表示已越出可见区（向东越过 X=126 或向北越过 Z=-122）的米数。
	return maxf(x - STRAIGHT_END, CURVE_Z - z)


func _shape_ok(cars: Array) -> bool:
	if cars.size() != CAR_COUNT:
		return false
	var seen := [false, false, false, false, false, false]
	for item in cars:
		if not (item is Dictionary):
			return false
		var car: Dictionary = item
		if car.keys() != CAR_KEYS:
			return false
		if typeof(car["id"]) != TYPE_INT:
			return false
		var id: int = int(car["id"])
		if id < 0 or id >= CAR_COUNT or seen[id]:
			return false
		seen[id] = true
		if not _finite(car["x"]) or not _finite(car["z"]) or not _finite(car["yaw"]):
			return false
		if typeof(car["brake"]) != TYPE_BOOL:
			return false
	return true


func _pose_ok(id: int, x: float, z: float, yaw: float) -> bool:
	var lane: int = id % 2
	if lane == 0:
		if x >= STRAIGHT_START - 1e-4 and absf(z - EAST_Z) < 1e-4:
			return absf(wrapf(yaw, -PI, PI)) < 1e-4
		if absf(x - (CURVE_X - EAST_R)) < 2e-3 and z <= CURVE_Z + 1e-3:
			return absf(wrapf(yaw + PI * 0.5, -PI, PI)) < 1e-4
		if x > STRAIGHT_START + 1e-3 or z < CURVE_Z - 1e-3:
			return false
		var rx: float = x - CURVE_X
		var rz: float = z - CURVE_Z
		if absf(sqrt(rx * rx + rz * rz) - EAST_R) > 2e-3:
			return false
		var phi: float = atan2(CURVE_X - x, z - CURVE_Z)
		return absf(wrapf(yaw + phi, -PI, PI)) < 1e-4
	if x >= STRAIGHT_START - 1e-4 and absf(z - WEST_Z) < 1e-4:
		return absf(wrapf(yaw - PI, -PI, PI)) < 1e-4
	if absf(x - (CURVE_X - WEST_R)) < 2e-3 and z <= CURVE_Z + 1e-3:
		return absf(wrapf(yaw - PI * 0.5, -PI, PI)) < 1e-4
	if x > STRAIGHT_START + 1e-3 or z < CURVE_Z - 1e-3:
		return false
	var wx: float = x - CURVE_X
	var wz: float = z - CURVE_Z
	if absf(sqrt(wx * wx + wz * wz) - WEST_R) > 2e-3:
		return false
	var wphi: float = atan2(CURVE_X - x, z - CURVE_Z)
	return absf(wrapf(yaw - (PI - wphi), -PI, PI)) < 1e-4


func _pose_region(id: int, x: float, z: float) -> int:
	# 0 直线，1 圆弧，2 弧端界外延长线。
	var lane: int = id % 2
	if lane == 0:
		if x >= STRAIGHT_START - 1e-4 and absf(z - EAST_Z) < 1e-3:
			return 0
		if absf(x - (CURVE_X - EAST_R)) < 2e-3 and z <= CURVE_Z + 1e-3:
			return 2
		return 1
	if x >= STRAIGHT_START - 1e-4 and absf(z - WEST_Z) < 1e-3:
		return 0
	if absf(x - (CURVE_X - WEST_R)) < 2e-3 and z <= CURVE_Z + 1e-3:
		return 2
	return 1


func _route_q(lane: int, x: float, z: float) -> float:
	if lane == 0:
		if x >= STRAIGHT_START - 1e-4 and absf(z - EAST_Z) < 1e-3:
			return x - STRAIGHT_START
		if absf(x - (CURVE_X - EAST_R)) < 2e-3 and z <= CURVE_Z + 1e-3:
			return (z - CURVE_Z) - EAST_ARC
		var phi: float = atan2(CURVE_X - x, z - CURVE_Z)
		return -EAST_R * phi
	if x >= STRAIGHT_START - 1e-4 and absf(z - WEST_Z) < 1e-3:
		return STRAIGHT_START - x
	if absf(x - (CURVE_X - WEST_R)) < 2e-3 and z <= CURVE_Z + 1e-3:
		return WEST_ARC - (z - CURVE_Z)
	var wphi: float = atan2(CURVE_X - x, z - CURVE_Z)
	return WEST_R * wphi


func _footprint(car: Dictionary) -> Dictionary:
	var yaw: float = float(car["yaw"])
	var c: float = absf(cos(yaw))
	var s: float = absf(sin(yaw))
	var ex: float = c * CAR_HALF_LEN + s * CAR_HALF_WIDTH
	var ez: float = s * CAR_HALF_LEN + c * CAR_HALF_WIDTH
	var x: float = float(car["x"])
	var z: float = float(car["z"])
	return {
		"min_x": x - ex,
		"max_x": x + ex,
		"min_z": z - ez,
		"max_z": z + ez,
	}


func _overlaps_crosswalk(car: Dictionary) -> bool:
	var f: Dictionary = _footprint(car)
	return float(f["max_x"]) > CROSS_MIN_X and float(f["min_x"]) < CROSS_MAX_X \
		and float(f["max_z"]) > ROAD_MIN_Z and float(f["min_z"]) < ROAD_MAX_Z


func _visible_lane_cars(cars: Array, lane: int) -> Array:
	var out: Array = []
	for item in cars:
		var car: Dictionary = item
		if int(car["id"]) % 2 == lane and _visible(float(car["x"]), float(car["z"])):
			out.append(car)
	return out


func _check_contract() -> void:
	var text: String = FileAccess.get_file_as_string(CARS_PATH)
	check(not text.is_empty(), "读得到 snow_street/north_cars.gd")
	var declares_class_name := false
	for line in text.split("\n"):
		if line.strip_edges().begins_with("class_name "):
			declares_class_name = true
	check(not declares_class_name, "north_cars.gd 不声明 class_name")
	check(text.find("extends RefCounted") != -1, "north_cars.gd 继承 RefCounted")
	check(text.find("static func sample(t: float) -> Array") != -1,
		"north_cars.gd 提供 static func sample(t: float) -> Array")
	var probe = Cars.new()
	check(probe is RefCounted and not (probe is Node), "north_cars.gd 是纯对象脚本，不继承节点")
	var sample_method := false
	for method in probe.get_method_list():
		if method["name"] == "sample":
			sample_method = true
	check(sample_method, "sample 注册为静态方法")


func _check_timing() -> void:
	var enter_phase: float = 9.0 + sqrt(2.0 * 2.95 / LAUNCH_ACCEL)
	var exit_phase: float = 9.0 + sqrt(2.0 * 11.15 / LAUNCH_ACCEL)
	var side_phase: float = 9.0 + sqrt(14.1 / LAUNCH_ACCEL)
	print("North cars target phases: enter=%.6f exit=%.6f side=%.6f" % [enter_phase, exit_phase, side_phase])

	var brake_table := [
		[0.1, 1], [0.5, 1], [1.0, 2], [4.5, 2], [6.0, 2], [8.5, 2], [8.999, 2],
		[9.1, 0], [12.0, 0], [20.5, 0], [21.5, 0], [22.5, 0], [23.2, 1], [23.9, 1],
	]
	for k in range(-1, 5):
		var base: float = PERIOD * float(k)

		# 东行停止线与停稳位置。
		var t_east: float = base + 4.0
		var cars_e: Array = Cars.sample(t_east)
		var east_vis: Array = _visible_lane_cars(cars_e, 0)
		check(east_vis.size() == 1, "东行停稳时应有 1 辆可见车 (t=%.3f)，实际 %d" % [t_east, east_vis.size()])
		if east_vis.size() == 1:
			var e: Dictionary = east_vis[0]
			var ef: Dictionary = _footprint(e)
			check(absf(float(e["x"]) - EAST_STOP_CENTER) < 1e-4 and absf(float(e["z"]) - EAST_Z) < 1e-6
				and absf(wrapf(float(e["yaw"]), -PI, PI)) < 1e-6,
				"东行 p=4 停车中心应为 (%.2f, %.1f, 0) (t=%.3f)，实际 %s" % [EAST_STOP_CENTER, EAST_Z, t_east, e])
			check(bool(e["brake"]), "东行 p=4 停稳时应亮刹车灯 (t=%.3f)" % t_east)
			check(absf(float(ef["max_x"]) - (STOP_EAST - STOP_MARGIN)) < 1e-4,
				"东行 p=4 车头应停在 X=%.2f (t=%.3f)，实际 max_x=%.6f"
					% [STOP_EAST - STOP_MARGIN, t_east, float(ef["max_x"])])
			check(absf((CROSS_MIN_X - float(ef["max_x"])) - 2.95) < 1e-4,
				"东行 p=4 车头距斑马线近缘应为 2.95 m (t=%.3f)" % t_east)
		var east_before: Array = _visible_lane_cars(Cars.sample(base + 3.5), 0)
		var east_after: Array = _visible_lane_cars(Cars.sample(base + 4.5), 0)
		check(east_before.size() == 1 and east_after.size() == 1
			and float(east_before[0]["x"]) < EAST_STOP_CENTER - 0.2
			and absf(float(east_after[0]["x"]) - EAST_STOP_CENTER) < 1e-4,
			"东行 p=3.5 仍减速接近，p=4.5 已停稳 (t=%.3f)" % t_east)

		# 西行停止线与停稳位置。
		var t_west: float = base + 5.75
		var cars_w: Array = Cars.sample(t_west)
		var west_vis: Array = _visible_lane_cars(cars_w, 1)
		check(west_vis.size() == 1, "西行停稳时应有 1 辆可见车 (t=%.3f)，实际 %d" % [t_west, west_vis.size()])
		if west_vis.size() == 1:
			var w: Dictionary = west_vis[0]
			var wf: Dictionary = _footprint(w)
			check(absf(float(w["x"]) - WEST_STOP_CENTER) < 1e-4 and absf(float(w["z"]) - WEST_Z) < 1e-6
				and absf(wrapf(float(w["yaw"]) - PI, -PI, PI)) < 1e-6,
				"西行 p=5.75 停车中心应为 (%.2f, %.1f, PI) (t=%.3f)，实际 %s" % [WEST_STOP_CENTER, WEST_Z, t_west, w])
			check(bool(w["brake"]), "西行 p=5.75 停稳时应亮刹车灯 (t=%.3f)" % t_west)
			check(absf(float(wf["min_x"]) - (STOP_WEST + STOP_MARGIN)) < 1e-4,
				"西行 p=5.75 车头应停在 X=%.2f (t=%.3f)，实际 min_x=%.6f"
					% [STOP_WEST + STOP_MARGIN, t_west, float(wf["min_x"])])
			check(absf((float(wf["min_x"]) - CROSS_MAX_X) - 2.95) < 1e-4,
				"西行 p=5.75 车头距斑马线近缘应为 2.95 m (t=%.3f)" % t_west)
		var west_before: Array = _visible_lane_cars(Cars.sample(base + 5.5), 1)
		var west_after: Array = _visible_lane_cars(Cars.sample(base + 6.0), 1)
		check(west_before.size() == 1 and west_after.size() == 1
			and float(west_before[0]["x"]) > WEST_STOP_CENTER + 0.03
			and absf(float(west_after[0]["x"]) - WEST_STOP_CENTER) < 1e-4,
			"西行 p=5.5 仍减速接近，p=5.75 后已停稳 (t=%.3f)" % t_west)

		# 两车道都在 p=9 才起步。
		var t_go: float = base + 9.0
		var go_e: Array = _visible_lane_cars(Cars.sample(t_go), 0)
		var go_w: Array = _visible_lane_cars(Cars.sample(t_go), 1)
		check(go_e.size() == 1 and go_w.size() == 1, "p=9 两车道各应有 1 辆可见车 (t=%.3f)" % t_go)
		if go_e.size() == 1 and go_w.size() == 1:
			check(absf(float(go_e[0]["x"]) - EAST_STOP_CENTER) < 1e-4 and not bool(go_e[0]["brake"]),
				"东行 p=9 应从停止位、灭刹车灯起步 (t=%.3f)" % t_go)
			check(absf(float(go_w[0]["x"]) - WEST_STOP_CENTER) < 1e-4 and not bool(go_w[0]["brake"]),
				"西行 p=9 应从停止位、灭刹车灯起步 (t=%.3f)" % t_go)
		var hold_e: Array = _visible_lane_cars(Cars.sample(base + 8.999), 0)
		var hold_w: Array = _visible_lane_cars(Cars.sample(base + 8.999), 1)
		check(hold_e.size() == 1 and hold_w.size() == 1 and bool(hold_e[0]["brake"]) and bool(hold_w[0]["brake"])
			and absf(float(hold_e[0]["x"]) - EAST_STOP_CENTER) < 1e-4
			and absf(float(hold_w[0]["x"]) - WEST_STOP_CENTER) < 1e-4,
			"p=8.999 两车仍停稳并保持刹车灯 (t=%.3f)" % base)
		var move_e: Array = _visible_lane_cars(Cars.sample(base + 9.1), 0)
		var move_w: Array = _visible_lane_cars(Cars.sample(base + 9.1), 1)
		check(move_e.size() == 1 and move_w.size() == 1
			and float(move_e[0]["x"]) > EAST_STOP_CENTER + 0.01
			and float(move_w[0]["x"]) < WEST_STOP_CENTER - 0.01,
			"p=9.1 两车均已按加速方向前移 (t=%.3f)" % base)
		# stage.gd 在行人过街时把相位保持在 7.95：两车应停稳、亮刹车灯，且此时确为行人放行。
		var hold_cross: Array = Cars.sample(base + 7.95)
		var hold_ce: Array = _visible_lane_cars(hold_cross, 0)
		var hold_cw: Array = _visible_lane_cars(hold_cross, 1)
		var cross_state: Dictionary = Cycle.sample(base + 7.95)
		check(hold_ce.size() == 1 and hold_cw.size() == 1
			and bool(hold_ce[0]["brake"]) and bool(hold_cw[0]["brake"])
			and absf(float(hold_ce[0]["x"]) - EAST_STOP_CENTER) < 1e-4
			and absf(float(hold_cw[0]["x"]) - WEST_STOP_CENTER) < 1e-4
			and bool(cross_state["walk"]) and cross_state["light"] != "green",
			"p=7.95 两车应停稳亮灯且行人放行 (t=%.3f)" % (base + 7.95))

		# 刹车灯计数与运动阶段。
		for row in brake_table:
			var p: float = float(row[0])
			var want: int = int(row[1])
			var got := 0
			for car in Cars.sample(base + p):
				if bool(car["brake"]):
					got += 1
			check(got == want, "p=%.3f 刹车灯数应为 %d，实际 %d (t=%.3f)" % [p, want, got, base + p])

		# 东行 p=23 开始制动、西行 p=0.75 开始制动。
		var eb: Array = _visible_lane_cars(Cars.sample(base + 23.0 - 1e-3), 0)
		var ea: Array = _visible_lane_cars(Cars.sample(base + 23.0 + 1e-3), 0)
		check(eb.size() == 1 and ea.size() == 1 and not bool(eb[0]["brake"]) and bool(ea[0]["brake"]),
			"东行应在 p=23 开始亮刹车灯 (t=%.3f)" % base)
		var wb: Array = _visible_lane_cars(Cars.sample(base + 0.75 - 1e-3), 1)
		var wa: Array = _visible_lane_cars(Cars.sample(base + 0.75 + 1e-3), 1)
		check(wb.size() == 1 and wa.size() == 1 and not bool(wb[0]["brake"]) and bool(wa[0]["brake"]),
			"西行应在 p=0.75 开始亮刹车灯 (t=%.3f)" % base)

		# 斑马线进出边界（两侧对称）及黄/红/行人缓冲期净空。
		for lane in range(2):
			for mark in [[enter_phase, false, true], [exit_phase, true, false]]:
				var p_edge: float = float(mark[0])
				var inside_before: bool = bool(mark[1])
				var inside_after: bool = bool(mark[2])
				var c0: Array = _visible_lane_cars(Cars.sample(base + p_edge - 5e-4), lane)
				var c1: Array = _visible_lane_cars(Cars.sample(base + p_edge + 5e-4), lane)
				check(c0.size() == 1 and c1.size() == 1,
					"车道 %d p=%.5f 边界两侧应各有 1 辆可见车 (t=%.3f)" % [lane, p_edge, base])
				if c0.size() == 1 and c1.size() == 1:
					check(_overlaps_crosswalk(c0[0]) == inside_before
						and _overlaps_crosswalk(c1[0]) == inside_after,
						"车道 %d p=%.5f 斑马线占用边界应为 %s→%s (t=%.3f)"
							% [lane, p_edge, inside_before, inside_after, base])
			for p_case in [0.5, 1.0, 4.0, 7.9, 8.5, 20.5, 21.5, 22.5, 23.5]:
				var car_c: Array = _visible_lane_cars(Cars.sample(base + p_case), lane)
				var overlap_found := false
				for car in Cars.sample(base + p_case):
					if int(car["id"]) % 2 == lane and _overlaps_crosswalk(car):
						overlap_found = true
				check(not overlap_found, "车道 %d p=%.2f 不得侵入斑马线 (t=%.3f)" % [lane, p_case, base])
				if p_case in [1.0, 4.0, 7.9] and car_c.size() == 1:
					var cf: Dictionary = _footprint(car_c[0])
					var gap: float = CROSS_MIN_X - float(cf["max_x"]) if lane == 0 \
						else float(cf["min_x"]) - CROSS_MAX_X
					check(gap >= 2.95 - 1e-4, "车道 %d 行人期 p=%.2f 距斑马线应≥2.95 m，实际 %.4f"
						% [lane, p_case, gap])

		# 绿灯内两车道并行通过斑马线，横向净距 1.07 m。
		var t_side: float = base + side_phase
		var side_cars: Array = Cars.sample(t_side)
		var se: Array = _visible_lane_cars(side_cars, 0)
		var sw: Array = _visible_lane_cars(side_cars, 1)
		check(se.size() == 1 and sw.size() == 1, "绿灯并行通过时两车道应各 1 辆可见车 (t=%.3f)" % t_side)
		if se.size() == 1 and sw.size() == 1:
			var ex: float = float(se[0]["x"])
			var wx: float = float(sw[0]["x"])
			var dz: float = absf(float(se[0]["z"]) - float(sw[0]["z"]))
			var dist: float = sqrt((ex - wx) * (ex - wx) + dz * dz)
			check(absf(ex - CROSS_X) < 0.05 and absf(wx - CROSS_X) < 0.05,
				"p=%.4f 两车在斑马线中央交会，实际 x=%.3f/%.3f (t=%.3f)" % [side_phase, ex, wx, t_side])
			check(absf(dz - 3.0) < 1e-6 and absf(dist - 3.0) < 0.005,
				"p=%.4f 对向车道中心距应约 3.0 m，实际 %.4f (t=%.3f)" % [side_phase, dist, t_side])
			check(dist - 2.0 * CAR_HALF_WIDTH > 1.0, "并行通过横向净距应大于 1.0 m")
			check(_overlaps_crosswalk(se[0]) and _overlaps_crosswalk(sw[0]),
				"p=%.4f 两车均应正在斑马线上 (t=%.3f)" % [side_phase, t_side])
			check(not bool(se[0]["brake"]) and not bool(sw[0]["brake"]), "绿灯通过时刹车灯应熄灭")
			check(Cycle.sample(t_side)["light"] == "green" and not bool(Cycle.sample(t_side)["walk"]),
				"p=%.4f 应为车行绿灯且无行人放行 (t=%.3f)" % [side_phase, t_side])


func _check_periodicity() -> void:
	var times := [-95.4, -71.3, -24.0, -0.1, 0.0, 3.7, 12.5, 23.4, 47.9, 64.81, 100.25, 143.9, 168.0]
	for t in times:
		var a: Array = Cars.sample(t)
		var b: Array = Cars.sample(t + LOOP)
		var c: Array = Cars.sample(t - LOOP)
		var ok: bool = _shape_ok(a) and _shape_ok(b) and _shape_ok(c)
		if ok:
			for id in range(CAR_COUNT):
				var ca: Dictionary = a[id]
				for other in [b[id], c[id]]:
					var co: Dictionary = other
					if absf(float(ca["x"]) - float(co["x"])) > 1e-6 \
							or absf(float(ca["z"]) - float(co["z"])) > 1e-6 \
							or absf(wrapf(float(ca["yaw"]) - float(co["yaw"]), -PI, PI)) > 1e-6 \
							or bool(ca["brake"]) != bool(co["brake"]):
						ok = false
		check(ok, "t=%.4f 的 ±72 s 快照应按 id 一致" % t)

	var src := [4, 5, 0, 1, 2, 3]
	for t in [-10.0, 2.3, 13.3, 50.2]:
		var a24: Array = Cars.sample(t)
		var b24: Array = Cars.sample(t + PERIOD)
		var ok24: bool = _shape_ok(a24) and _shape_ok(b24)
		if ok24:
			for id in range(CAR_COUNT):
				var ca24: Dictionary = a24[int(src[id])]
				var cb24: Dictionary = b24[id]
				if absf(float(ca24["x"]) - float(cb24["x"])) > 1e-6 \
						or absf(float(ca24["z"]) - float(cb24["z"])) > 1e-6 \
						or absf(wrapf(float(ca24["yaw"]) - float(cb24["yaw"]), -PI, PI)) > 1e-6 \
						or bool(ca24["brake"]) != bool(cb24["brake"]):
					ok24 = false
		check(ok24, "t=%.4f 到 +24 s 应按槽位轮转保持一致" % t)


func _check_freshness() -> void:
	var baseline: Array = Cars.sample(13.25)
	var repeat: Array = Cars.sample(13.25)
	check(_shape_ok(baseline) and str(baseline) == str(repeat), "同一时刻重复采样结果一致")
	var other: Array = Cars.sample(13.25)
	check(other.size() == 6, "隔离检查快照应有 6 辆车，实际 %d" % other.size())
	if other.size() == 6:
		other[0]["x"] = 999.0
		other[0]["brake"] = not bool(other[0]["brake"])
		other[1]["z"] = -999.0
		other.clear()
	var fresh: Array = Cars.sample(13.25)
	check(fresh.size() == 6 and str(fresh) == str(baseline), "返回数组与字典每次新建，不受外部改动影响")


func _check_sweep() -> void:
	var prev: Array = []
	for i in range(CAR_COUNT):
		prev.append({})
	var prev_valid := false
	var prev_crossing := [false, false]
	var last_wrap := [-INF, -INF, -INF, -INF, -INF, -INF]
	var steps: int = int(round((T_TO - T_FROM) / DT)) + 1
	for n in range(steps):
		var t: float = T_FROM + float(n) * DT
		var cars: Array = Cars.sample(t)
		var state: Dictionary = Cycle.sample(t)
		var light: String = state["light"]
		var walk: bool = bool(state["walk"])
		var phase: float = float(state["phase"])
		var is_green: bool = light == "green" and not walk
		if not _shape_ok(cars):
			check(false, "扫描 t=%.4f 返回值字段/类型/id 不符合契约" % t)
			prev_valid = false
			continue
		sweep_samples += 1
		var reasons: Array = []
		var lane_q: Array = [[], []]
		var visible_list: Array = []
		var crossing_lane := [false, false]
		var brake_count := 0
		var next_prev: Array = []
		next_prev.resize(CAR_COUNT)
		var sample_min_gap := INF

		for item in cars:
			var car: Dictionary = item
			var id: int = int(car["id"])
			var lane: int = id % 2
			var x: float = float(car["x"])
			var z: float = float(car["z"])
			var yaw: float = float(car["yaw"])
			var brake: bool = bool(car["brake"])
			next_prev[id] = car
			if not _pose_ok(id, x, z, yaw):
				reasons.append("轨道/朝向 id%d" % id)
			else:
				region_counts[lane * 3 + _pose_region(id, x, z)] += 1
			var f: Dictionary = _footprint(car)
			var min_x: float = float(f["min_x"])
			var max_x: float = float(f["max_x"])
			var min_z: float = float(f["min_z"])
			var max_z: float = float(f["max_z"])
			var in_road_z: bool = max_z > ROAD_MIN_Z and min_z < ROAD_MAX_Z
			var overlap := false
			var xgap := INF
			if in_road_z:
				var west_gap: float = CROSS_MIN_X - max_x
				var east_gap: float = min_x - CROSS_MAX_X
				xgap = maxf(west_gap, east_gap)
				overlap = west_gap < 0.0 and east_gap < 0.0
			if is_green:
				if overlap:
					crossing_lane[lane] = true
					occ_min[lane] = minf(float(occ_min[lane]), phase)
					occ_max[lane] = maxf(float(occ_max[lane]), phase)
			else:
				if overlap:
					reasons.append("非绿侵入斑马线 id%d" % id)
				if in_road_z:
					sample_min_gap = minf(sample_min_gap, xgap)
					min_non_green_gap = minf(min_non_green_gap, xgap)
					var cat: int = 1
					if phase < 1.0:
						cat = 0
					elif phase < 8.0:
						cat = 1
					elif phase < 9.0:
						cat = 2
					else:
						cat = 3
					cat_min_gap[cat] = minf(float(cat_min_gap[cat]), xgap)
			if light == "red" and _visible(x, z):
				if lane == 0 and max_x > STOP_EAST + 1e-4:
					reasons.append("东行红灯越停止线 id%d max_x=%.4f" % [id, max_x])
				if lane == 1 and min_x < STOP_WEST - 1e-4:
					reasons.append("西行红灯越停止线 id%d min_x=%.4f" % [id, min_x])
			if brake:
				brake_count += 1
				if is_green:
					reasons.append("绿灯亮刹车灯 id%d" % id)
				elif lane == 0:
					if not (phase <= 9.0 + 1e-4 or phase >= 23.0 - 1e-4):
						reasons.append("东行绿相位亮刹车灯 id%d p=%.3f" % [id, phase])
				else:
					if not (phase >= 0.75 - 1e-4 and phase <= 9.0 + 1e-4):
						reasons.append("西行非制动相位亮刹车灯 id%d p=%.3f" % [id, phase])
			if light == "red":
				if lane == 0 and absf(x - EAST_STOP_CENTER) < 0.02 and absf(z - EAST_Z) < 1e-3 and not brake:
					reasons.append("东行停车未亮刹车灯 id%d" % id)
				if lane == 1 and absf(x - WEST_STOP_CENTER) < 0.02 and absf(z - WEST_Z) < 1e-3 and not brake:
					reasons.append("西行停车未亮刹车灯 id%d" % id)
			lane_q[lane].append(_route_q(lane, x, z))
			if _visible(x, z):
				visible_list.append({"id": id, "lane": lane, "x": x, "z": z})

			if prev_valid:
				var pcar: Dictionary = prev[id]
				var px: float = float(pcar["x"])
				var pz: float = float(pcar["z"])
				var pyaw: float = float(pcar["yaw"])
				var dx: float = x - px
				var dz: float = z - pz
				var step: float = sqrt(dx * dx + dz * dz)
				var dyaw: float = absf(wrapf(yaw - pyaw, -PI, PI))
				if step > 1.0:
					var m_prev: float = _outside_margin(px, pz)
					var m_cur: float = _outside_margin(x, z)
					min_wrap_margin = minf(min_wrap_margin, minf(m_prev, m_cur))
					if step < 400.0:
						reasons.append("异常跳变 id%d step=%.2f" % [id, step])
					if m_prev < WRAP_MIN_MARGIN or m_cur < WRAP_MIN_MARGIN:
						reasons.append("近区循环 id%d 余量=%.2f/%.2f" % [id, m_prev, m_cur])
					if absf(dyaw - PI * 0.5) > 0.01:
						reasons.append("循环朝向差 id%d=%.4f" % [id, dyaw])
					wrap_counts[id] += 1
					if float(last_wrap[id]) > -INF:
						wrap_intervals += 1
						if absf((t - float(last_wrap[id])) - LOOP) > 0.05:
							reasons.append("循环间隔 id%d=%.4f" % [id, t - float(last_wrap[id])])
					last_wrap[id] = t
				else:
					max_normal_step = maxf(max_normal_step, step)
					max_normal_yaw = maxf(max_normal_yaw, dyaw)
					if step > MAX_STEP:
						reasons.append("位移跳变 id%d step=%.4f" % [id, step])
					if dyaw > MAX_YAW_STEP:
						reasons.append("朝向跳变 id%d dyaw=%.5f" % [id, dyaw])
					if _visible(x, z) and _visible(px, pz):
						max_visible_step = maxf(max_visible_step, step)
						max_visible_yaw = maxf(max_visible_yaw, dyaw)

		if not is_green:
			if brake_count > 2:
				reasons.append("非绿同帧刹车灯数=%d" % brake_count)
			var cat_sample: int = 1
			if phase < 1.0:
				cat_sample = 0
			elif phase < 8.0:
				cat_sample = 1
			elif phase < 9.0:
				cat_sample = 2
			else:
				cat_sample = 3
			cat_samples[cat_sample] += 1
		elif brake_count != 0:
			reasons.append("绿灯同帧刹车灯数=%d" % brake_count)

		for lane in range(2):
			var qs: Array = lane_q[lane]
			qs.sort()
			for j in range(1, qs.size()):
				var gap: float = float(qs[j]) - float(qs[j - 1])
				min_same_lane_gap = minf(min_same_lane_gap, gap)
				if gap < MIN_LANE_GAP:
					reasons.append("同车道间距过小 lane%d gap=%.3f" % [lane, gap])
			if crossing_lane[lane] and not bool(prev_crossing[lane]):
				cross_events[lane] += 1
			prev_crossing[lane] = bool(crossing_lane[lane])

		for i in range(visible_list.size()):
			var a: Dictionary = visible_list[i]
			for j in range(i + 1, visible_list.size()):
				var b: Dictionary = visible_list[j]
				var ddx: float = float(a["x"]) - float(b["x"])
				var ddz: float = float(a["z"]) - float(b["z"])
				var dist: float = sqrt(ddx * ddx + ddz * ddz)
				if int(a["lane"]) == int(b["lane"]):
					min_same_visible = minf(min_same_visible, dist)
					if dist < MIN_SAME_VISIBLE:
						reasons.append("同车道可见车过近 id%d/%d %.2f"
							% [int(a["id"]), int(b["id"]), dist])
				else:
					min_cross_lane_distance = minf(min_cross_lane_distance, dist)
					if dist < MIN_CROSS_LANE:
						reasons.append("对向车道过近 id%d/%d %.3f"
							% [int(a["id"]), int(b["id"]), dist])

		prev = next_prev
		prev_valid = true
		if reasons.is_empty():
			check(true, "")
		else:
			check(false, "扫描 t=%.4f: %s" % [t, ", ".join(reasons)])

	check(sweep_samples == steps, "扫描样本数应为 %d，实际 %d" % [steps, sweep_samples])
	for cat in range(4):
		check(int(cat_samples[cat]) > 0, "扫描类别 %d 应有样本" % cat)
	for cat in range(4):
		var gap_val: float = float(cat_min_gap[cat])
		if cat == 0:
			# 过街前缓冲 [0,1)：西行 p=0.75 才开始制动，仍在停止线后远处接近。
			check(gap_val >= 2.95 - 1e-4 and gap_val <= 13.0,
				"过街前缓冲最小净空应≥2.95 m，实际 %.5f" % gap_val)
		elif cat < 3:
			# 行人期 [1,8) 与过街后缓冲 [8,9)：两车均在停止线后 0.25 m，净空 2.95 m。
			check(gap_val >= 2.95 - 1e-4 and gap_val <= 2.9501,
				"行人/缓冲类别 %d 最小净空应约 2.95 m，实际 %.5f" % [cat, gap_val])
		else:
			check(gap_val >= 2.95 - 1e-4,
				"其余非绿时段最小净空应≥2.95 m，实际 %.5f" % gap_val)
	# 停稳后（东行 4≤p≤9，西行 5.75≤p≤9）两车都在停止线后 0.25 m，斑马线净空 2.95 m；
	# 其余非绿相位可见车只要求净空 ≥2.95 m 且不侵入。注意每车道 3 辆轮转，
	# 同一相位下可见的是该车道的某一辆，但停稳几何相同。
	for lane in range(2):
		for p_case in [1.0, 4.0, 5.75, 7.99, 8.5, 9.0]:
			var visible_cars: Array = _visible_lane_cars(Cars.sample(p_case), lane)
			check(visible_cars.size() >= 1 and visible_cars.size() <= 2,
				"车道 %d p=%.2f 应可见 1–2 辆，实际 %d" % [lane, p_case, visible_cars.size()])
			for item in visible_cars:
				var vc: Dictionary = item
				var vf: Dictionary = _footprint(vc)
				var gap_w: float = CROSS_MIN_X - float(vf["max_x"]) if lane == 0 \
					else float(vf["min_x"]) - CROSS_MAX_X
				check(gap_w >= 2.95 - 1e-4, "车道 %d p=%.2f 斑马线净空应≥2.95 m，实际 %.5f"
					% [lane, p_case, gap_w])
				if lane == 0 and p_case >= 4.0:
					check(absf(gap_w - 2.95) < 1e-4, "东行停稳后 p=%.2f 净空应为 2.95 m，实际 %.5f" % [p_case, gap_w])
				if lane == 1 and p_case >= 5.75:
					check(absf(gap_w - 2.95) < 1e-4, "西行停稳后 p=%.2f 净空应为 2.95 m，实际 %.5f" % [p_case, gap_w])
	# 西行在过街前缓冲 p=0.75 才开始制动，p=0.74 尚未制动且在停止线后，净空大于 2.95。
	var pre_car: Array = _visible_lane_cars(Cars.sample(0.74), 1)
	check(pre_car.size() >= 1, "西行 p=0.74 应有可见车")
	for item in pre_car:
		var pc: Dictionary = item
		check(not bool(pc["brake"]) and float(_footprint(pc)["min_x"]) - CROSS_MAX_X > 2.95,
			"西行 p=0.74 仍在停止线后且尚未制动，实际 x=%.3f" % float(pc["x"]))
	for lane in range(2):
		check(cross_events[lane] == 10, "车道 %d 在 240 s 内应有 10 次斑马线通行事件，实际 %d"
			% [lane, cross_events[lane]])
		check(float(occ_min[lane]) >= 9.0 and float(occ_min[lane]) <= 10.5,
			"车道 %d 斑马线占用最早相位应落在绿灯初段，实际 %.4f" % [lane, float(occ_min[lane])])
		check(float(occ_max[lane]) >= 11.5 and float(occ_max[lane]) <= 21.0,
			"车道 %d 斑马线占用最晚相位应早于绿灯结束，实际 %.4f" % [lane, float(occ_max[lane])])
		var span: float = float(occ_max[lane]) - float(occ_min[lane])
		check(span >= 1.2 and span <= 1.4, "车道 %d 斑马线占用时长应约 1.32 s，实际 %.4f" % [lane, span])
	for region in range(6):
		check(int(region_counts[region]) > 50, "轨道区域覆盖 %d 样本不足：%d" % [region, int(region_counts[region])])
	var total_wraps := 0
	for id in range(CAR_COUNT):
		total_wraps += int(wrap_counts[id])
		check(int(wrap_counts[id]) == 3 or int(wrap_counts[id]) == 4,
			"id%d 在 240 s 内应循环 3–4 次，实际 %d" % [id, int(wrap_counts[id])])
	check(total_wraps == 20, "240 s 内总循环跳转应为 20 次，实际 %d" % total_wraps)
	check(wrap_intervals >= 14, "应至少有 14 个完整 72 s 循环间隔样本，实际 %d" % wrap_intervals)
	check(min_wrap_margin >= WRAP_MIN_MARGIN - 1e-3,
		"循环端点最小越界余量应≥%.1f m，实际 %.3f" % [WRAP_MIN_MARGIN, min_wrap_margin])
	check(min_same_lane_gap >= MIN_LANE_GAP,
		"同车道最小间距应≥%.1f m，实际 %.3f" % [MIN_LANE_GAP, min_same_lane_gap])
	check(min_same_visible >= MIN_SAME_VISIBLE,
		"同车道可见车辆最小中心距应≥%.1f m，实际 %.3f" % [MIN_SAME_VISIBLE, min_same_visible])
	check(min_cross_lane_distance >= MIN_CROSS_LANE,
		"对向车道最小中心距应≥%.2f m，实际 %.4f" % [MIN_CROSS_LANE, min_cross_lane_distance])
