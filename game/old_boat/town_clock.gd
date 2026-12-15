extends RefCounted

## 现实每秒走过游戏里的一分钟，一天共 24 现实分钟。暂停时由场景停止调用 advance。
const MINUTES_PER_DAY := 24 * 60
const SUNRISE := 6 * 60
const SUNSET := 18 * 60
const TWILIGHT := 90

var day := 1
var minute := 9 * 60
var _fraction := 0.0
var darkness: float:
	get:
		# 显示时间只取整分，光照保留帧间变化。日出和日落各在过渡的中点。
		var now := minute + _fraction
		if now < 12 * 60:
			return 1.0 - smoothstep(SUNRISE - TWILIGHT, SUNRISE + TWILIGHT, now)
		return smoothstep(SUNSET - TWILIGHT, SUNSET + TWILIGHT, now)


func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta): return
	_fraction += delta
	# 如 30 个 1/30 秒累加后可能比 1 小一点，避免整分钟迟一帧才跳字。
	var elapsed := floori(_fraction + 1e-9)
	if elapsed == 0: return
	_fraction = maxf(0.0, _fraction - elapsed)
	var total := minute + elapsed
	day += floori(total / float(MINUTES_PER_DAY))
	minute = total % MINUTES_PER_DAY


func set_time(hour: int, minutes: int = 0) -> void:
	# 跳到当天指定时刻，清掉未满一分钟的余量。
	minute = posmod(hour * 60 + minutes, MINUTES_PER_DAY)
	_fraction = 0.0
