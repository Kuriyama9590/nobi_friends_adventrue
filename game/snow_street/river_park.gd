extends RefCounted
## 雪灯街坊西岸。Vector2 的第二分量是世界 Z，所有高度均为世界 Y。
## allows 只提供公园与接驳段的角色中心范围，旧街交给 Walk。

const WATER_Y := -2.81
const LAWN_Y := -2.30
const MAX_DEPTH := 0.32
const FLOAT_START := 0.12
const FLOAT_FULL := 0.26
const FLOAT_DRAFT := 0.15
const PLACES := {
	"河畔野餐亭": [0, 58.0, -4.0],
	"浅水湾": [0, 81.9, 13.5],
	"河边钓鱼": [0, 77.6, 9.5],
	"夜市河阶": [0, 65.25, -41.0],
	"花园小径": [0, 60.0, -26.75],
	"北端观景点": [0, 69.33, -54.0],
	"河畔草地": [0, 73.0, 12.0],
}

const STAIR_X := 61.5
const STAIR_Z := -41.0
const TREAD := 0.35
const FLIGHT := 8.0 * TREAD
const LANDING := 1.95
const GARDEN_Z := -26.75
const WEST_HOUSES := [-32.0, -21.5]
const BRIDGE_START := Vector2(54.0, 20.0)
const BRIDGE_END := Vector2(71.0, 16.0)
const BRIDGE_SPAN := BRIDGE_END - BRIDGE_START
const TURN_RADIUS := 0.70
const PATH_HALF := 1.2 - TURN_RADIUS
const WIDE_HALF := 1.5 - TURN_RADIUS


# 与邻里庭院.js 的 riverCurve06 和水面着色器的 riverCurveW 共用桥位与河宽。
static func _river(z: float) -> Vector2:
	var road := (z - 26.8) / 11.5
	var rail := (z + 4.0) / 10.0
	var bend := 1.0 - maxf(exp(-road * road), exp(-rail * rail))
	var center := 83.2 + bend * (4.4 * sin(z * 0.049 + 0.6) \
			+ 2.2 * sin(z * 0.108 - 1.1) + 1.2 * sin(z * 0.019))
	var half_width := 7.8
	if z < -4.0:
		half_width -= 4.6 * smoothstep(0.0, 112.0, -4.0 - z)
		half_width += bend * 0.4 * sin(z * 0.11)
	elif z > 26.8:
		half_width -= 3.8 * smoothstep(0.0, 108.0, z - 26.8)
		half_width += bend * 0.4 * sin(z * 0.11 + 2.0)
	return Vector2(center - half_width, center + half_width)


static func shore_x(z: float) -> float:
	return _river(z).x


## 低处步道从西岸门廊前通过，在草地北端转向内侧。
static func path_x(z: float) -> float:
	return lerpf(shore_x(z) - 1.6, 73.0, smoothstep(4.0, 7.0, z))


## 砂地西缘。南侧草坪的东边线固定在 X 75。
static func sand_x(z: float) -> float:
	return lerpf(shore_x(z) - 0.4, 75.0, smoothstep(4.0, 7.0, z))


## 可下水的水平距离。北面留给岸钓，沙湾两端收窄到水线。
static func wade_width(z: float) -> float:
	return 3.0 * smoothstep(11.0, 12.0, z) * (1.0 - smoothstep(15.5, 17.0, z))


static func allows(p: Vector2) -> bool:
	if not p.is_finite() or p.x < 46.5 or p.x > 83.0 or p.y < -54.5 or p.y > 21.8:
		return false
	var x := p.x
	var z := p.y
	if absf(z - STAIR_Z) <= WIDE_HALF and x >= 52.0 and x <= 70.8:
		return true
	if absf(z - GARDEN_Z) <= PATH_HALF and x <= 73.0:
		return true
	if x >= 68.0 and z <= 7.0 and absf(x - path_x(z)) <= PATH_HALF:
		return true
	if z >= 7.0 and z <= 17.0 and x >= 71.0:
		# Vector2 以单精度存坐标，允许水湾边线在一次坐标转换中的舍入误差。
		var width := wade_width(z)
		var limit := shore_x(z) + width
		return x <= limit + (0.00001 if width > 0.0 else 0.0)
	if absf(z - 12.0) <= WIDE_HALF and x >= 52.0 and x <= 71.0:
		return true
	# 亭子朝南。沿街支路在灯柱 (53.55, 0) 南面转入等候区。
	if x >= 54.7 and x <= 61.3 and z >= -6.3 and z <= 1.4:
		return true
	if x >= 51.5 and x <= 58.5 and z >= 0.75 and z <= 1.75:
		return true
	if z >= 20.0 and absf(x - BRIDGE_START.x) <= PATH_HALF:
		return true
	if z >= 15.0 and x >= 53.5 and x <= 71.5:
		return p.distance_to(Geometry2D.get_closest_point_to_segment(p, BRIDGE_START, BRIDGE_END)) <= PATH_HALF
	return false


# 两端各用一段抛物线接水平地面，中段保持匀坡。
static func _slope(distance: float, length: float) -> float:
	const ROUNDING := 1.5
	var d := clampf(distance, 0.0, length)
	if d < ROUNDING:
		return d * d / (2.0 * ROUNDING * (length - ROUNDING))
	if d > length - ROUNDING:
		var rest := length - d
		return 1.0 - rest * rest / (2.0 * ROUNDING * (length - ROUNDING))
	return (d - ROUNDING * 0.5) / (length - ROUNDING)


# 每级在踏面内圆滑过渡，保留两个梯段之间的平台。
static func _stairs(x: float) -> float:
	var d := x - STAIR_X
	var steps := clampf(d, 0.0, FLIGHT) + clampf(d - FLIGHT - LANDING, 0.0, FLIGHT)
	var index := steps / TREAD
	var whole := floorf(index)
	return (whole + smoothstep(0.0, 1.0, index - whole)) / 16.0


static func _grass_drop(p: Vector2, shore: float) -> float:
	var x := p.x
	var z := p.y
	# 两栋住宅之间的坡道接到低处，门廊以下留出挡土坡。
	var bottom := lerpf(shore - 2.1, 71.0, smoothstep(-12.0, 4.0, z))
	var drop := _slope(x - 53.0, bottom - 53.0)
	if z < -36.0:
		var stair_weight := 1.0 - smoothstep(1.5, 5.0, absf(z - STAIR_Z))
		drop = lerpf(drop, _stairs(x), stair_weight)
	elif z < -16.0:
		for house_z: float in WEST_HOUSES:
			var terrace := 1.0 - smoothstep(3.25, 4.0, absf(z - house_z))
			var edge := shore_x(house_z) - 3.0
			drop *= lerpf(1.0, smoothstep(edge, shore - 2.1, x), terrace)
	elif z < 7.0:
		var terrace := smoothstep(-10.0, -7.0, z) * (1.0 - smoothstep(1.8, 7.0, z))
		drop *= lerpf(1.0, smoothstep(62.0, 72.0, x), terrace)
	elif z > 13.5:
		# 斜径以东西投影计坡长，整个东端与草地齐平。
		var diagonal := _slope(x - BRIDGE_START.x, BRIDGE_SPAN.x)
		drop = lerpf(drop, diagonal, smoothstep(13.5, 15.5, z))
	return drop


## 网格和脚底共用同一剖面。水线内外在零深处相切，浅滩外才向河心下沉。
static func height_at(p: Vector2) -> float:
	if not p.is_finite() or p.x <= 53.0 or p.x >= 96.0 or p.y <= -58.0 or p.y >= 21.0:
		return 0.0
	var z := p.y
	var river := _river(z)
	var offset := p.x - river.x
	if offset >= 0.0:
		var bay := smoothstep(8.0, 10.0, z) * (1.0 - smoothstep(17.8, 19.0, z))
		var shallow := MAX_DEPTH * smoothstep(0.0, 3.0, offset)
		shallow += (0.41 - MAX_DEPTH) * smoothstep(3.7, 6.0, offset)
		var bed := lerpf(0.41 * smoothstep(0.0, 2.0, offset), shallow, bay)
		return lerpf(WATER_Y - bed, 0.0, smoothstep(river.y - 0.15, river.y + 2.4, p.x))
	var sand := lerpf(river.x - 0.4, 75.0, smoothstep(4.0, 7.0, z))
	var ground := LAWN_Y * _grass_drop(p, river.x)
	# 在游玩区外收回原岸坡，桥北人行道与桥面都取街面标高。
	var shoulder := 17.7
	if z > shoulder:
		# 从斜径南侧路肩起抬高路堤，避免横向收坡改变径内的纵坡。
		var trail_z := BRIDGE_START.y + (p.x - BRIDGE_START.x) * BRIDGE_SPAN.y / BRIDGE_SPAN.x
		shoulder = clampf(trail_z + 1.25, 17.7, 20.4)
	var park := smoothstep(-58.0, -54.7, z) * (1.0 - smoothstep(shoulder, 21.0, z))
	var original := WATER_Y * smoothstep(-2.46, 0.0, offset)
	return lerpf(original, lerpf(ground, WATER_Y, smoothstep(sand, river.x, p.x)), park)


static func depth(p: Vector2) -> float:
	return maxf(0.0, WATER_Y - height_at(p))


## 可玩区内的漂浮动作权重。岸上、禁入水域和浅水边缘返回零。
static func float_blend(p: Vector2) -> float:
	if not allows(p):
		return 0.0
	return smoothstep(FLOAT_START, FLOAT_FULL, depth(p))


## 角色根节点基准高度。浅处踩底，往湾内逐渐浮起，回岸时沿相同曲线落脚。
static func support_y(p: Vector2) -> float:
	var ground := height_at(p)
	if ground >= WATER_Y or not allows(p):
		return ground
	# 起泳动作先于离底，水浅于吃水线时仍由河床支撑。
	var buoyancy := smoothstep(FLOAT_DRAFT, FLOAT_FULL, WATER_Y - ground)
	return lerpf(ground, WATER_Y - FLOAT_DRAFT, buoyancy)
