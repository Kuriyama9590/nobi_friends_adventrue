extends RefCounted

## 北巷桥下左行双车道车辆轨迹（纯算法，无节点、无物理）。
##
## 时间 t 与 Cycle.sample(t) 同源，令 p = t mod 24：
##   Cycle 信号：红灯 p∈[23,24)∪[0,9)，绿灯 p∈[9,21)，黄灯 p∈[21,23)。
##   行人放行 p∈[1,8)；[0,1) 与 [8,9) 是过街前后缓冲，都落在红灯/非绿时段。
##   本项目把整个非绿相位 p∉[9,21) 都视为斑马线禁入时段：两车道只在绿灯 p=9
##   起步，并在 p≈11.73 前完全驶离斑马线。
##
## 坐标与几何（X 向东、Z 向南；车头为模型 +X，yaw 即 rotation.y）：
##   道路中心线 Z=-62；东行道中心 Z=-63.5，西行道中心 Z=-60.5（左行）。
##   X∈[21,126] 为直线；X<21 接圆心 (21,-122) 的圆弧，再向西北接界外延长线。
##   东行内圈半径 58.5，西行外圈半径 61.5（沿程相差 3 m，大于车宽 1.93 m）。
##   唯一斑马线 X=38.5、净宽 3.6（X∈[36.7,40.3]）；东行停止线 X=34，
##   西行停止线 X=43。车长 4.6、宽 1.93、半长 2.3。
##
## 时序（每个 24 s 信号周期每车道放行一辆；同车道 3 辆相差 24 s，各车 72 s 一圈）：
##   东行 id 0/2/4：p=23 红灯亮起时以 2 m/s² 从 10 m/s 制动 5 s，p=4 停稳，
##     车头停在 X=34 前 0.25 m（中心 X=31.45）；等待至 p=9 绿灯，以 3 m/s² 起步。
##   西行 id 1/3/5：比东行晚 1.75 s，在 p=0.75 开始同样制动 5 s，p=5.75 停稳，
##     车头停在 X=43 前 0.25 m（中心 X=45.55）；同样 p=9 绿灯以 3 m/s² 起步。
##   两车道都在 p=9.00 起步，3.33 s 加速到 10 m/s；斑马线占用仅约
##     p∈[10.40,11.73]（绿灯内），行人时段 [1,8) 与前后缓冲均不侵入斑马线。
##   停稳时车头距停止线 0.25 m，距斑马线近缘 2.95 m。
##   车辆沿直线/圆弧/界外延长线连续推进；仅在 72 s 取模处从出口远端
##     （越出可见区至少 24 m）循环到入口远端（同样越出可见区至少 24 m），
##     两处都在 stage 可见条件（x<126 且 z>-122）之外。

const Cycle = preload("res://snow_street/cycle.gd")

const CAR_COUNT := 6
const CAR_LENGTH := 4.6
const CAR_WIDTH := 1.93
const CAR_HALF := 2.3

const ROAD_CENTER_Z := -62.0
const EAST_Z := -63.5
const WEST_Z := -60.5
const CURVE_CENTER_X := 21.0
const CURVE_CENTER_Z := -122.0
const CENTER_RADIUS := 60.0
const LANE_OFFSET := 1.5
const EAST_RADIUS := CENTER_RADIUS - LANE_OFFSET
const WEST_RADIUS := CENTER_RADIUS + LANE_OFFSET
const ARC_ANGLE := PI * 0.5
const EAST_ARC := EAST_RADIUS * ARC_ANGLE
const WEST_ARC := WEST_RADIUS * ARC_ANGLE
const STRAIGHT_START_X := 21.0
const STRAIGHT_END_X := 126.0
const STRAIGHT_LEN := STRAIGHT_END_X - STRAIGHT_START_X
## 循环用的越界延长线：两端各超出可见区 24 m，循环跳转只在界外发生。
const EXT := 24.0

const CROSS_X := 38.5
const CROSS_HALF := 1.8
const CROSS_MIN_X := CROSS_X - CROSS_HALF
const CROSS_MAX_X := CROSS_X + CROSS_HALF
const STOP_LINE_EAST := 34.0
const STOP_LINE_WEST := 43.0
const STOP_MARGIN := 0.25

const SIGNAL_PERIOD := 24.0
const RED_START := 23.0
const GREEN_START := 9.0
const LOOP_PERIOD := 72.0
const SLOT := 24.0
## 西行相对红灯起点晚 1.75 s 制动（23+1.75=24.75，即下一周期 p=0.75）。
const WEST_BRAKE_OFFSET := 1.75

const CRUISE := 10.0
const BRAKE_DECEL := 2.0
const LAUNCH_ACCEL := 3.0
const DECEL_TIME := CRUISE / BRAKE_DECEL
const DECEL_DIST := CRUISE * DECEL_TIME * 0.5
const ACCEL_TIME := CRUISE / LAUNCH_ACCEL
const ACCEL_DIST := CRUISE * ACCEL_TIME * 0.5


## 每帧返回 6 辆车：{id:int 0..5, x:float, z:float, yaw:float, brake:bool}。
static func sample(t: float) -> Array:
	var state: Dictionary = Cycle.sample(t)
	var signal_green: bool = state["light"] == "green" and not bool(state["walk"])
	var result: Array = []
	for car_id in range(CAR_COUNT):
		var lane: int = car_id % 2
		var slot: int = car_id >> 1
		var cfg: Dictionary = _lane_config(lane)
		var motion: Dictionary = _route_motion(t, cfg, slot)
		var pose: Dictionary = _lane_pose(lane, motion["q"])
		result.append({
			"id": car_id,
			"x": float(pose["x"]),
			"z": float(pose["z"]),
			"yaw": float(pose["yaw"]),
			"brake": bool(motion["brake"]) and not signal_green,
		})
	return result


## lane 0 东行（+X，内圈，Z=-63.5）；lane 1 西行（-X，外圈，Z=-60.5）。
static func _lane_config(lane: int) -> Dictionary:
	var arc: float = EAST_ARC if lane == 0 else WEST_ARC
	var brake_phase: float = RED_START if lane == 0 else fposmod(RED_START + WEST_BRAKE_OFFSET, SIGNAL_PERIOD)
	var arrival_phase: float = fposmod(brake_phase + DECEL_TIME, SIGNAL_PERIOD)
	var wait_time: float = fposmod(GREEN_START - arrival_phase, SIGNAL_PERIOD)
	var q_start: float
	var q_exit: float
	var q_stop: float
	if lane == 0:
		q_start = -(arc + EXT)
		q_exit = STRAIGHT_LEN + EXT
		## 车头朝 +X：车中心比停止线小 2.3 m，再留 0.25 m 安全余量。
		q_stop = STOP_LINE_EAST - STOP_MARGIN - CAR_HALF - STRAIGHT_START_X
	else:
		q_start = -(STRAIGHT_LEN + EXT)
		q_exit = arc + EXT
		## 车头朝 -X：q 沿西行增大，停止线在 X=43。
		q_stop = STRAIGHT_START_X - STOP_LINE_WEST - STOP_MARGIN - CAR_HALF
	return {
		"lane": lane,
		"arc": arc,
		"q_start": q_start,
		"q_exit": q_exit,
		"q_stop": q_stop,
		"brake_phase": brake_phase,
		"wait": wait_time,
	}


## 沿行进方向的路程坐标 q（负值在入口延长线或圆弧段，正值在出口段），
## 返回 {"q":float, "brake":bool}。位置和速度在 72 s 内连续；出口外侧继续
## 匀速越过延长线，到 u=72 s 的界外循环点才回到入口，跳转两点都在可见区外。
static func _route_motion(t: float, cfg: Dictionary, slot: int) -> Dictionary:
	var q_start: float = cfg["q_start"]
	var q_stop: float = cfg["q_stop"]
	var q_brake: float = q_stop - DECEL_DIST
	var to_brake_time: float = (q_brake - q_start) / CRUISE
	var stop_arrive: float = to_brake_time + DECEL_TIME
	var depart: float = stop_arrive + float(cfg["wait"])
	var accel_end: float = depart + ACCEL_TIME
	var brake_start_phase: float = float(cfg["brake_phase"]) + SLOT * float(slot)
	## 本车从入口越界点出发的 72 s 循环相位；t 与 Cycle.sample 同源。
	var spawn_phase: float = brake_start_phase - to_brake_time
	var u: float = fposmod(t - spawn_phase, LOOP_PERIOD)
	var q: float
	var braking: bool = false
	if u < to_brake_time:
		q = q_start + CRUISE * u
	elif u < stop_arrive:
		var dt: float = u - to_brake_time
		q = q_brake + CRUISE * dt - 0.5 * BRAKE_DECEL * dt * dt
		braking = true
	elif u < depart:
		q = q_stop
		braking = true
	elif u < accel_end:
		var dt: float = u - depart
		q = q_stop + 0.5 * LAUNCH_ACCEL * dt * dt
	else:
		var q_accel_end: float = q_stop + ACCEL_DIST
		q = q_accel_end + CRUISE * (u - accel_end)
	return {"q": q, "brake": braking}


## 把路程坐标 q 映到世界坐标与车头朝向。直线、圆弧、界外延长线位置和切向连续。
static func _lane_pose(lane: int, q: float) -> Dictionary:
	if lane == 0:
		if q >= 0.0:
			return {
				"x": STRAIGHT_START_X + q,
				"z": EAST_Z,
				"yaw": 0.0,
			}
		if q >= -EAST_ARC:
			var a: float = -q
			var phi: float = a / EAST_RADIUS
			return {
				"x": CURVE_CENTER_X - EAST_RADIUS * sin(phi),
				"z": CURVE_CENTER_Z + EAST_RADIUS * cos(phi),
				## Godot rotation.y 正向把 +X 转向 -Z；东行弧上 yaw=-a/R。
				"yaw": -phi,
			}
		## 弧入口越界延长线：从西端切点沿北向直线。
		return {
			"x": CURVE_CENTER_X - EAST_RADIUS,
			"z": CURVE_CENTER_Z + (q + EAST_ARC),
			"yaw": -PI * 0.5,
		}
	if q <= 0.0:
		return {
			"x": STRAIGHT_START_X - q,
			"z": WEST_Z,
			"yaw": PI,
		}
	if q <= WEST_ARC:
		var phi: float = q / WEST_RADIUS
		return {
			"x": CURVE_CENTER_X - WEST_RADIUS * sin(phi),
			"z": CURVE_CENTER_Z + WEST_RADIUS * cos(phi),
			"yaw": PI - phi,
		}
	## 弧出口越界延长线：从西端切点沿北向直线。
	return {
		"x": CURVE_CENTER_X - WEST_RADIUS,
		"z": CURVE_CENTER_Z - (q - WEST_ARC),
		"yaw": PI * 0.5,
	}
