extends RefCounted

## 一个周期走两步。落地段匀速向后送脚，摆动段抬起、超过、再落下。
## 步长使用未缩放的角色坐标，场地移动与逐帧预览共用这份节奏。
const WALK_FRAMES := 16
const RUN_FRAMES := 12
# 半步幅系数、上下起伏、摆臂幅度、头部摆角。短腿角色用更快的小步。
const STYLE := {
	"Nobi": [1.00, 1.00, 1.00, 4.0],
	"Bobo": [0.93, 0.83, 0.90, 5.0],
	"Bibi": [0.95, 1.10, 0.84, 3.3],
	"Banban": [1.08, 0.75, 1.14, 3.0],
	"Yesbi": [0.72, 1.17, 1.00, 7.0]
}

var lift := 0.0
var height := 1.0
var shift := 0.0
var tilt := 0.0
var lean := 0.0
var sway := 0.0
var trail := 0.0
var running := false
var facing := Vector2.DOWN
var _phase := 0.0
var _span := 0.0
var _strength := 1.0
var _amplitude := 1.0


static func length_per_cycle(hero: String, run: bool) -> float:
	return (264.0 if run else 124.0) * STYLE[hero][0]


func sample(hero: String, direction: Vector2, run: bool, t: float) -> void:
	running = run
	facing = direction
	_phase = fposmod(t, 1.0)
	var style: Array = STYLE[hero]
	_strength = style[2]
	_amplitude = style[1]
	_span = length_per_cycle(hero, run) * (1.0/6.0 if run else 0.25)
	var step := fposmod(_phase * 2, 1.0)
	var load := sin(PI * clampf(step * 1.5, 0.0, 1.0)) if run else cos(TAU * step)
	var flight := clampf(3.0 * step - 2, 0.0, 1.0)
	lift = 18.0 * _amplitude * 4.0 * flight * (1.0 - flight) if run else 0.0
	height = 1.0 - (0.048 if run else 0.017) * _amplitude * load
	sway = cos(TAU * (_phase - (0.40 if run else 0.48)))
	trail = sin(TAU * (step - 0.14))
	if direction.x != 0 and direction.y != 0:
		# 斜身看得见肩膀前后交替。重心横移一小段，跑动时头向前探。
		shift = (3.6 if run else 2.4) * sin(TAU * _phase)
		tilt = (5.0 if run else 1.5) + 0.58 * style[3] * sway * direction.y + 1.4 * trail
		lean = 9.0 if run else 4.0
	elif direction.x != 0:
		shift = 0.0
		tilt = (8.0 if run else 2.5) + trail * (2.8 if run else 1.6)
		lean = 13.0 if run else 3.0
	else:
		shift = (6.0 if run else 4.0) * sin(TAU * _phase)
		tilt = style[3] * sway * direction.y
		lean = 0.0


func foot(side: float, small: bool) -> Vector2:
	var phase := fposmod(_phase + (0.5 if side > 0 else 0.0), 1.0)
	var contact := 1.0/3.0 if running else 0.5
	var swing := clampf((phase - contact) / (1.0 - contact), 0.0, 1.0)
	var reach := 1.0 - 2.0 * phase / contact
	if phase > contact:
		reach = -1.0 + 2.0 * smoothstep(0.0, 1.0, swing)
	var raised := sin(PI * swing) * (23.0 if running else 13.0)
	if small:
		raised *= 0.54
	# 消除躯干呼吸和重心平移对支撑脚的影响。
	var ground := 33.0 + 1.5 / height
	if facing.x != 0 and facing.y != 0:
		# 支撑脚沿斜向送回，纵深在画面上缩短。朝远处跑时左右脚的前后关系反转。
		var stride := _span * reach * sqrt(0.5)
		var stance := side * (10.0 if small else 18.0) + (7.0 if small else 0.0)
		var x := (stance + stride - shift) / (1.0 + (1.0 - height) * 0.57)
		var depth := facing.y * (stride * 0.21 - side * (2.5 if small else 4.0))
		if facing.y < 0: depth -= 2.5
		return Vector2(x, ground + (depth - raised * 0.85) / height)
	if facing.x != 0:
		var depth := -3.0 if side > 0 else 0.0
		var x := (_span * reach) / (1.0 + (1.0 - height) * 0.57)
		return Vector2(x, ground + depth - raised)
	var width := 26.0 if small else 39.0
	var x := side * (width + 4 * absf(reach)) - shift
	var depth := facing.y * reach * (3.0 if small else 5.0)
	return Vector2(x, ground + depth - raised * 0.85)


func hand(side: float, small: bool) -> Vector2:
	# 与同侧脚反相。侧面时左侧骨骼画在前，另一只手从身后伸出。
	var wave := side * cos(TAU * (_phase + (0.08 if running else 0.0)))
	var power := _strength * (1.0 if running else 0.62)
	if facing.x != 0 and facing.y != 0:
		var shoulder := side * (39.0 if small else 37.0)
		var reach := wave * power
		var depth := facing.y * (reach * 8.0 - side * 4.0)
		return Vector2(shoulder + reach * (23.0 if small else 29.0),depth - 11.0 * absf(reach))
	if facing.x != 0:
		var distance := (33.0 if small else 54.0) * power
		var anchor := 7.0 if small else 3.0
		return Vector2(anchor + wave * distance, (2 if small else 4) - absf(wave) * 11 * power)
	var toward := wave * facing.y
	var radius := 55.0 if small else 58.0
	var arc := absf(toward) * power
	return Vector2(side * (radius - maxf(0,toward) * 18 * power + maxf(0,-toward) * (3 if small else 13) * power),
		(0 if small else -2) - arc * (14 if toward > 0 else 8))
