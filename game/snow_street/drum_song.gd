extends RefCounted
## 双鼓的无画面玩法核心。两参数 start 仍按原顺序轮换《雪夜合奏》。
##
## 接入（由主会话负责，本模块不碰存档、不创建播放器）：
##   var song = load("res://snow_street/drum_song.gd").new()
##   song.start(mode, easy)       # mode 0 单人 / 1 与同伴合奏 / 2 双人同玩
##   player.stream = song.track   # track 是 40 秒原创曲，从 0 秒播起
##   song.advance(t)              # 每帧把当前播放时间传入，处理同伴与漏击
##   song.hit(t, lane, rim)       # 1P：D 鼓心 / F 鼓边（lane 0）；2P：J 鼓心 / K 鼓边（lane 1）
##   player.stream = song.strike(rim)  # 每次击打叠一声即时鼓响
##   song.ended / song.score / song.best / song.tickets
##
## 曲式：2 小节踩雪轻铃前奏（4.8 秒）→ 4 小节领奏 → 4 小节回应 → 6 小节合奏，共 40 秒。
## 同伴与玩家轮流领奏四小节后齐奏；简易模式只打鼓心。打错也能演完，挂机 0 张奖券。

const DrumAudio = preload("res://snow_street/drum_audio.gd")
const Repertoire = preload("res://snow_street/drum_repertoire.gd")

const BEAT := 0.6
const INTRO_BARS := 2
const LEAD_BARS := 4
const RESPONSE_BARS := 4
const TUTTI_BARS := 6
const LEAD_START_BEAT := 8.0
const RESPONSE_START_BEAT := 24.0
const TUTTI_START_BEAT := 40.0
const STEP_BEATS := 0.25

## 判定窗口（秒）：完美 / 很好 / 不错。
const NORMAL_WINDOWS := [0.06, 0.12, 0.18]
const EASY_WINDOWS := [0.08, 0.15, 0.22]
const POINTS := [1000, 700, 400]
## 奖券分档：得分占人类满分（音符数 × 1000）的比例。
const TICKET_CUTS := [0.93, 0.85, 0.76, 0.66, 0.54, 0.40, 0.22]
const EPS := 0.000001

const MSG_IDLE := "尚未开始"
const MSG_BAD_LANE := "无效鼓面"
const MSG_ENDED := "乐曲已结束"
const MSG_PARTNER := "同伴在打"
const MSG_RIM := "鼓面不对"
const MSG_EARLY := "太早"
const MSG_LATE := "太晚"
const MSG_AIR := "空拍"
const MSG_PERFECT := "完美"
const MSG_GOOD := "很好"
const MSG_OK := "不错"

## 鼓谱用 16 分音符网格书写：X 鼓心、R 鼓边、. 休止，每个 4 字符是一拍。
## 每小节 16 步。简易模式丢掉非八分位置并把 R 变成 X，所以只打鼓心、不出现十六分。
## 领奏四小节（1P 主奏），回应四小节（同伴 / 2P 主奏），合奏六小节。
## C 是完整伴奏，S 是单人时同伴的轻量回应。
const LEAD_PATTERNS := [
	"X.X. R.X. R.X. X.R.  X.R. X.R. X.X. X.XX  R.X. R.X. X.X. X.R.  X.X. R.XX X.R. X.X.",
	"X.R. X.X. X.R. X.X.  X.X. R.XX X.X. R.X.  R.X. X.R. R.X. X.X.  X.X. X.R. X.XX R.X.",
	"X.X. R.X. X.R. X.X.  R.X. X.X. R.XX X.X.  X.R. X.X. X.R. R.X.  X.X. R.X. X.R. X.XX",
	"R.X. X.X. X.X. R.X.  X.R. X.XX R.X. X.X.  X.X. R.X. R.X. X.R.  R.X. X.X. X.XX X.R.",
]

const RESPONSE_PATTERNS := [
	"X.R. X.XX R.X. X.R.  X.X. R.X. X.X. X.XX  R.X. X.R. R.X. X.XX  X.R. X.X. R.XX X.R.",
	"X.X. R.XX X.R. R.X.  R.X. X.X. X.XX R.X.  X.R. R.X. X.R. X.XX  X.X. R.X. R.XX X.X.",
	"R.X. X.R. X.XX R.X.  X.X. R.X. X.R. X.XX  X.R. X.XX R.X. X.R.  R.X. X.X. R.X. X.XX",
	"X.R. X.X. R.XX X.R.  R.X. X.R. X.X. R.XX  X.X. R.XX X.X. R.X.  R.X. X.X. X.XX X.R.",
]

const RESPONSE_LIGHT_PATTERNS := [
	"X... X... X... R...  X... R.X. X... X...  X... R... X... X...  X... X... R... X...",
	"X... X... R... X...  X... X... X.X. X...  X... R... X... R...  X... X.X. R... X...",
	"X... X.X. X... X...  R... X... X... R...  X... X... R.X. X...  X... X... X... R...",
	"R... X... X... X...  X... X.X. X... X...  X... R... X... X...  X... X... R.X. R...",
]

const TUTTI_LEAD_PATTERNS := [
	"X.X. R.X. R.X. X.R.  X.R. X.R. X.X. X.XX  R.X. R.X. X.X. X.R.  X.X. R.XX X.R. X.X.  R.X. X.R. X.X. X.XX  X.R. X.X. R.XX R.X.",
	"X.R. X.X. X.R. X.X.  X.X. R.XX X.X. R.X.  R.X. X.R. R.X. X.X.  X.X. X.R. X.XX R.X.  X.R. R.X. X.X. R.XX  X.X. R.X. X.R. X.XX",
	"X.X. R.X. X.R. X.X.  R.X. X.X. R.XX X.X.  X.R. X.X. X.R. R.X.  X.X. R.X. X.R. X.XX  R.X. X.R. X.XX R.X.  X.R. X.X. X.R. X.XX",
	"R.X. X.X. X.X. R.X.  X.R. X.XX R.X. X.X.  X.X. R.X. R.X. X.R.  R.X. X.X. X.XX X.R.  X.R. R.XX X.X. R.X.  X.X. R.X. X.XX X.R.",
]

const TUTTI_COMPANION_PATTERNS := [
	"X.R. X.XX R.X. X.R.  X.X. R.X. X.R. X.XX  R.X. X.R. R.X. X.XX  X.R. X.X. R.XX X.R.  X.XX R.X. X.R. R.X.  R.X. X.XX X.R. X.XX",
	"X.X. R.XX X.R. R.X.  R.X. X.X. X.XX R.X.  X.R. R.X. X.R. X.XX  X.X. R.X. R.XX X.X.  R.X. X.XX X.R. R.X.  X.R. X.XX R.X. X.XX",
	"R.X. X.R. X.XX R.X.  X.X. R.X. X.R. X.XX  X.R. X.XX R.X. X.R.  R.X. X.X. R.X. X.XX  X.R. R.XX X.R. R.XX  X.X. R.X. X.XX X.R.",
	"X.R. X.X. R.XX X.R.  R.X. X.X. X.X. R.XX  X.X. R.XX X.R. R.X.  X.R. X.X. X.XX X.R.  R.X. X.XX R.X. X.R.  X.R. R.X. X.XX R.X.",
]

const TUTTI_LIGHT_PATTERNS := [
	"X... X... X... R...  X... R.X. X... X...  X... R... X... X...  X... X... R... X...  X.X. X... R... X.X.  X... X... X.X. R...",
	"R... X... R... X...  X... X... X.X. X...  X... R... X... R...  X... X.X. R... X...  X... X... X... X.X.  R... X... X.X. R...",
	"X... X.X. X... X...  R... X... X... R...  X... X... R.X. X...  X... X... X... R...  X.X. X... R... X...  X... R... X... R...",
	"R... X... X... X...  X... X.X. X... X...  X... R... X... X...  X... X... R.X. R...  X... X.X. R... X...  X... X... R... X...",
]

var track: AudioStreamWAV = null
var duration: float = DrumAudio.DURATION
var notes: Array = []
var score: int = 0
var combo: int = 0
var best: int = 0
var ended: bool = false
var tickets: int = 0
var song_id: int = Repertoire.SNOW

static var _variant_cursor := 0

var _started := false
var _clock := 0.0
var _miss_cursor := 0
var _cpu_cursor := 0
var _mode := 0
var _easy := false
var _variant := 0
var _human_total := 0
var _human_hits := 0


## 点播独立作品不占用雪夜轮换。音轨和鼓谱取自同一次选择。
func start(mode: int, easy: bool, piece: int = Repertoire.SNOW) -> void:
	_mode = clampi(mode, 0, 2)
	_easy = easy
	song_id = piece if Repertoire.valid(piece) else Repertoire.SNOW
	_variant = 0
	if song_id == Repertoire.SNOW:
		_variant = _variant_cursor % DrumAudio.VARIANT_COUNT
		_variant_cursor = (_variant_cursor + 1) % DrumAudio.VARIANT_COUNT
	duration = DrumAudio.DURATION
	notes = _build_notes(_variant, _mode, _easy, song_id)
	_clock = 0.0
	_miss_cursor = 0
	_cpu_cursor = 0
	score = 0
	combo = 0
	best = 0
	tickets = 0
	ended = false
	_started = true
	_human_total = 0
	_human_hits = 0
	for n in notes:
		if not bool(n["cpu"]):
			_human_total += 1
	track = DrumAudio.track(_variant, _mode, _easy, notes, song_id)


## 推进到曲目时间 t（秒）。时间只前进不后退；到点时同伴自动演奏、超时玩家音符判漏。
func advance(t: float) -> void:
	if not _started or ended or not is_finite(t):
		return
	_sync(t)
	if _clock >= duration - EPS:
		_finish()


## 玩家击打。lane 0 为 1P（D / F），lane 1 为 2P（J / K）；rim 为 true 表示鼓边。
## 同一鼓面按“离当前时间最近的待打音符”匹配：密集十六分句里漏掉前一音后，下一击仍落在
## 它自己的音符上，不会错位吞掉后面的音。临近窗口外按距离报太早或太晚，不转嫁给更远的音。
## 返回中文判定；错鼓面不消耗音符，空拍、太早、太晚、错鼓面、漏击与错轨都会断连击。
func hit(t: float, lane: int, rim: bool) -> String:
	if not _started:
		return MSG_IDLE
	if ended:
		return MSG_ENDED
	if lane != 0 and lane != 1:
		return MSG_BAD_LANE
	if not is_finite(t):
		t = _clock
	var now := maxf(t, _clock)
	var reach := float(_windows()[2])

	# 同伴声部不接受人类抢打，但仍要把时间推进到 now，让漏击与同伴演奏及时结算。
	if _mode != 2 and lane == 1:
		_sync(now)
		if _clock >= duration - EPS:
			_finish()
			return MSG_ENDED
		combo = 0
		return MSG_PARTNER

	var target := _nearest_human(now, lane)
	var delta := 0.0
	if not target.is_empty():
		delta = now - float(target["t"])
		if delta > reach + EPS:
			# 越过窗口的这一击按太晚结算，直接把该音符记为漏击。
			target["state"] = -1
	_sync(now)
	if _clock >= duration - EPS:
		_finish()
		return MSG_ENDED
	if target.is_empty():
		combo = 0
		return MSG_AIR
	if delta > reach + EPS:
		combo = 0
		return MSG_LATE
	if delta < -reach - EPS:
		combo = 0
		return MSG_EARLY
	if bool(target["rim"]) != rim:
		combo = 0
		return MSG_RIM
	var offset := absf(delta)
	var windows := _windows()
	var tier := 2
	if offset <= float(windows[0]) + EPS:
		tier = 0
	elif offset <= float(windows[1]) + EPS:
		tier = 1
	target["state"] = 1
	score += int(POINTS[tier])
	combo += 1
	if combo > best:
		best = combo
	_human_hits += 1
	return [MSG_PERFECT, MSG_GOOD, MSG_OK][tier]


## 即时鼓响：鼓心低音、鼓边清音；与曲目里的鼓声是两套资源，可直接叠加播放。
func strike(rim: bool) -> AudioStreamWAV:
	return DrumAudio.strike(rim)


func _windows() -> Array:
	return EASY_WINDOWS if _easy else NORMAL_WINDOWS


## 同一鼓面里挑离 now 最近的待打音符；距离相同取谱面上靠前的那个。
func _nearest_human(now: float, lane: int) -> Dictionary:
	var best := {}
	var best_gap := INF
	for n in notes:
		if bool(n["cpu"]) or int(n["lane"]) != lane or int(n["state"]) != 0:
			continue
		var gap := absf(now - float(n["t"]))
		if gap < best_gap:
			best_gap = gap
			best = n
	return best


func _sync(t: float) -> void:
	if not is_finite(t):
		return
	if t > _clock:
		_clock = t
	var now := _clock
	var count := notes.size()
	while _cpu_cursor < count:
		var note: Dictionary = notes[_cpu_cursor]
		if not bool(note["cpu"]):
			_cpu_cursor += 1
			continue
		if float(note["t"]) <= now + EPS:
			note["state"] = 1
			_cpu_cursor += 1
		else:
			break
	var late := float(_windows()[2])
	while _miss_cursor < count:
		var note: Dictionary = notes[_miss_cursor]
		if bool(note["cpu"]) or int(note["state"]) != 0:
			_miss_cursor += 1
			continue
		if now > float(note["t"]) + late + EPS:
			note["state"] = -1
			_miss_cursor += 1
			combo = 0
		else:
			break


## 曲终结算：未决玩家音符改判漏击，同伴音符补记命中，再按命中率发 1–8 张奖券。
func _finish() -> void:
	if ended:
		return
	for n in notes:
		if int(n["state"]) != 0:
			continue
		if bool(n["cpu"]):
			n["state"] = 1
		else:
			n["state"] = -1
			combo = 0
	ended = true
	if _human_hits <= 0 or _human_total <= 0:
		tickets = 0
		return
	var ratio := float(score) / float(_human_total * int(POINTS[0]))
	var ticket := 1
	for cut in TICKET_CUTS:
		if ratio + EPS >= float(cut):
			ticket += 1
	tickets = mini(ticket, 8)


# ───────────────────────── 谱面生成 ─────────────────────────

static func _build_notes(variant: int, mode: int, easy: bool, piece: int = Repertoire.SNOW) -> Array:
	var companion_is_cpu := mode != 2
	var raw: Array = []
	var bars := Repertoire.bars(piece)
	if bars.is_empty():
		_add_part(raw, LEAD_PATTERNS[variant], 16.0, LEAD_START_BEAT, 0, false, easy)
		var reply_pattern: String = RESPONSE_LIGHT_PATTERNS[variant] if mode == 0 else RESPONSE_PATTERNS[variant]
		_add_part(raw, reply_pattern, 16.0, RESPONSE_START_BEAT, 1, companion_is_cpu, easy)
		_add_part(raw, TUTTI_LEAD_PATTERNS[variant], 24.0, TUTTI_START_BEAT, 0, false, easy)
		var tutti_reply: String = TUTTI_LIGHT_PATTERNS[variant] if mode == 0 else TUTTI_COMPANION_PATTERNS[variant]
		_add_part(raw, tutti_reply, 24.0, TUTTI_START_BEAT, 1, companion_is_cpu, easy)
	else:
		for bar: int in bars.size():
			var parts: Array = bars[bar]
			var first: String = parts[2]
			var second: String = parts[4 if mode == 0 else 3]
			if not first.is_empty():
				_add_part(raw, first, 4., 4. * bar, 0, false, easy)
			if not second.is_empty():
				_add_part(raw, second, 4., 4. * bar, 1, companion_is_cpu, easy)
	var built: Array = []
	for row in raw:
		built.append({
			"t": snappedf(float(row["beat"]) * BEAT, 0.001),
			"lane": int(row["lane"]),
			"rim": bool(row["rim"]),
			"state": 0,
			"cpu": bool(row["cpu"]),
		})
	built.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["t"] == b["t"]:
			return a["lane"] < b["lane"]
		return a["t"] < b["t"]
	)
	return built


static func _add_part(raw: Array, pattern: String, beats: float, offset: float, lane: int, cpu: bool, easy: bool) -> void:
	for event in _parse_pattern(pattern, beats, easy):
		raw.append({"beat": offset + float(event[0]), "lane": lane, "rim": bool(event[1]), "cpu": cpu})


static func _parse_pattern(pattern: String, beats: float, easy: bool) -> Array:
	var events: Array = []
	var step := 0
	for i in pattern.length():
		var code := pattern.unicode_at(i)
		if code == 88 or code == 120:       # X / x：鼓心
			if not (easy and (step & 1) == 1):
				events.append([float(step) * STEP_BEATS, false])
			step += 1
		elif code == 82 or code == 114:     # R / r：鼓边
			if not (easy and (step & 1) == 1):
				events.append([float(step) * STEP_BEATS, not easy])
			step += 1
		elif code == 46:                    # .：休止
			step += 1
	assert(step == roundi(beats * 4.0), "鼓谱格子数不对：%s" % pattern)
	return events
