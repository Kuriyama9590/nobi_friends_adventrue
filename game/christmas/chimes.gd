extends Node

## 圣诞小屋的声音：八段短音效、两段原创八音盒旋律和暖色弦音，全部在运行时合成。
##
## 接入（由主会话负责，本模块不碰存档）：
##   var chimes := Chimes.new()
##   add_child(chimes)              # 默认开声音和音乐，不需要额外调用
##   chimes.cue("light_on")         # select light_on light_off coat bite shutter door invite
##   chimes.sound_enabled(false)    # 静音，含音乐
##   chimes.music_enabled(false)    # 只关音乐，音效照常
##   chimes.sound_on / chimes.music_on / chimes.is_music_playing() / chimes.busy()  # 只读
##
## 不读外部文件、不联网、不写存档、不开线程。合成按帧分片，每帧约 2 毫秒，启动不卡顿；
## 音效若在轮到它之前被触发，会当场补完这一段再播放。
## 旋律是自己写的两小句（D 大调，I–IV–V–I），不是现成歌曲；两段之间留 18 秒空白，不循环铺满。

## 待合成的队列清空时发出。开局八段音效和第一段音乐合成完会发一次。
signal warmed

const RATE := 22050
const CUES: Array[String] = ["select", "light_on", "light_off", "coat", "bite", "shutter", "door", "invite"]
const MUSIC: Array[String] = ["music_a", "music_b"]
## 每段归一化到的峰值（满刻度为 1）。四路音效同时响到最响，再叠上音乐，也不会削波。
const PEAK := {
	"select": 0.10, "light_on": 0.16, "light_off": 0.13, "coat": 0.10, "bite": 0.11,
	"shutter": 0.15, "door": 0.17, "invite": 0.14, "music_a": 0.14, "music_b": 0.14,
}
const VOICES := 4            # 同时可响的音效路数；都占满时新的音效不抢占，避免截断爆音
const SLICE_USEC := 2000     # 每帧合成预算
const CHUNK := 8192          # 一步最多合成的采样数
const EDGE := 33             # 首尾各 1.5 毫秒的保险淡入淡出
const FADE := 0.2            # 关闭声音时音效的淡出（秒）
const MUSIC_FADE := 0.3      # 关闭音乐时的淡出（秒）
const START_DELAY := 1.0     # 入场到第一段音乐
const REST := 18.0           # 两段音乐之间的留白
const RESUME_DELAY := 0.8    # 重新打开音乐到下一段
const RETRIGGER_MS := 45     # 同一音效的最小间隔
const BEAT := 0.8            # 一拍（秒）
const PAD := 0.2             # 弦音相对八音盒的音量
const NOISE_SIZE := 8192
const NOISE_MASK := 8191
const WAVE_SIZE := 2048
const WAVE_MASK := 2047

## [MIDI 音高, 起始拍, 力度]。第一句落在主音上，第二句停在属音上等下一句。
const MELODY_A := [[81, 0.0, 0.9], [86, 0.5, 1.0], [83, 1.5, 0.85], [78, 2.0, 0.9], [76, 3.0, 0.8],
	[81, 3.5, 0.85], [79, 4.0, 0.8], [78, 4.5, 0.8], [76, 5.0, 0.85], [74, 6.0, 1.0]]
const MELODY_B := [[78, 0.0, 0.85], [81, 0.5, 0.9], [76, 1.0, 0.85], [74, 2.0, 0.8], [78, 2.5, 0.85],
	[83, 3.0, 0.95], [81, 4.0, 0.85], [79, 4.5, 0.8], [76, 5.0, 0.85], [78, 5.5, 0.85], [81, 6.0, 1.0]]
## [起拍, 止拍, 和弦音]。D–G–A–D，根音在前。
const CHORDS := [[0.0, 2.0, [50, 57, 66]], [2.0, 4.0, [55, 62, 59]], [4.0, 6.0, [57, 64]], [6.0, 8.4, [50, 57, 66]]]

var sound_on := true
var music_on := true

var _entries := {}            # key → {buf, jobs, stream, peak, played}
var _queue: Array[String] = []
var _voices: Array = []       # 每项：{player, key, gain, target}
var _music := AudioStreamPlayer.new()
var _music_playing := false
var _music_gain := 1.0         # 当前线性音量
var _music_target := 1.0       # 要去到的音量；开关只改它，音量自己平滑过去
var _music_idle := 0.0
var _music_index := 0
var _rest := START_DELAY
var _last := {}               # key → 上次触发的毫秒
var _jobs: Array = []
var _length := 0
var _noise := PackedFloat32Array()
var _wave := PackedFloat32Array()


func _ready() -> void:
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_voices.append({"player": player, "key": "", "gain": 1.0, "target": 1.0})
	add_child(_music)
	_music.finished.connect(_on_music_finished)
	_fill_queue()


func _exit_tree() -> void:
	for voice in _voices:
		voice["player"].stop()
	_music.stop()


func _process(delta: float) -> void:
	_advance_fades(delta)
	_warm()
	_tick_music(delta)


## 触发一段音效。键见 CUES；未登记的键只记一条警告。
func cue(key: String) -> void:
	if not key in CUES:
		push_warning("chimes：未登记的音效 " + key)
		return
	if not sound_on or not is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(key, -10000)) < RETRIGGER_MS:
		return
	_last[key] = now
	var stream := _stream_for(key)
	for voice in _voices:
		var player: AudioStreamPlayer = voice["player"]
		if player.playing:
			continue
		voice["key"] = key
		voice["gain"] = 1.0
		voice["target"] = 1.0
		player.stream = stream
		player.volume_db = 0.0
		player.play()
		_entries[key]["played"] = true
		return


## 静音开关。关闭时连音乐一起淡出；重新打开后音乐按自己的开关恢复。
func sound_enabled(value: bool) -> void:
	if sound_on == value:
		return
	sound_on = value
	for voice in _voices:
		if voice["player"].playing:
			voice["target"] = 1.0 if value else 0.0
	_sync_music_gain()
	if value:
		_fill_queue()
		_rest = RESUME_DELAY
	else:
		for key in _queue.duplicate():
			_drop_unplayed(key)


## 音乐开关。只管音乐，音效照常；重新打开后从下一段开始。
func music_enabled(value: bool) -> void:
	if music_on == value:
		return
	music_on = value
	_sync_music_gain()
	if value:
		_rest = RESUME_DELAY
		_fill_queue()
	elif not _music_playing:
		for key in MUSIC:
			_drop_unplayed(key)


func is_music_playing() -> bool:
	return _music_playing


## 还有素材在排队合成。
func busy() -> bool:
	return not _queue.is_empty()


## 已合成好的音频流；还没轮到时返回 null，不触发合成。
func stream_of(key: String) -> AudioStreamWAV:
	var entry: Dictionary = _entries.get(key, {})
	return entry.get("stream")


# ───────────────────────── 播放调度 ─────────────────────────

func _fill_queue() -> void:
	if not sound_on:
		return
	for key in CUES:
		_request(key)
	if music_on:
		_request(MUSIC[_music_index % MUSIC.size()])


func _request(key: String) -> void:
	var entry: Dictionary = _entries.get(key, {})
	if entry.is_empty():
		_entries[key] = {"buf": PackedFloat32Array(), "jobs": [], "stream": null,
			"peak": float(PEAK[key]), "played": false}
	elif entry["stream"] != null or key in _queue:
		return
	_queue.append(key)


func _drop_unplayed(key: String) -> void:
	var entry: Dictionary = _entries.get(key, {})
	if entry.is_empty() or entry["played"]:
		return
	_queue.erase(key)
	if entry["stream"] == null:
		_entries.erase(key)


# 两个开关决定音乐要去到的音量；音量自己平滑过去，中途改回来也不会断。
func _sync_music_gain() -> void:
	_music_target = 1.0 if (sound_on and music_on) else 0.0


func _advance_fades(delta: float) -> void:
	for voice in _voices:
		if voice["gain"] == voice["target"]:
			continue
		var gain: float = move_toward(voice["gain"], voice["target"], delta / FADE)
		voice["gain"] = gain
		if gain <= 0.0:
			voice["player"].stop()
			voice["gain"] = 1.0
			voice["target"] = 1.0
		else:
			voice["player"].volume_db = linear_to_db(gain)
	if _music_gain == _music_target:
		return
	_music_gain = move_toward(_music_gain, _music_target, delta / MUSIC_FADE)
	if _music_gain <= 0.0:
		_music.stop()
		if _music_playing:
			_music_playing = false
			_music_index += 1
			_rest = REST
	else:
		_music.volume_db = linear_to_db(_music_gain)


func _tick_music(delta: float) -> void:
	if _music_playing:
		# 正常结束时由 finished 信号接手；这里只兜底信号没来的情况。
		if _music.playing:
			_music_idle = 0.0
		else:
			_music_idle += delta
			if _music_idle > 0.5:
				_on_music_finished()
		return
	if not sound_on or not music_on:
		return
	_rest -= delta
	if _rest > 0.0:
		return
	var key := MUSIC[_music_index % MUSIC.size()]
	var entry: Dictionary = _entries.get(key, {})
	if entry.is_empty() or entry["stream"] == null:
		_request(key)
		return
	entry["played"] = true
	_music.stream = entry["stream"]
	_music.volume_db = linear_to_db(maxf(_music_gain, 0.001))
	_music.play()
	_music_playing = true
	_music_idle = 0.0


func _on_music_finished() -> void:
	if not _music_playing:
		return
	_music_playing = false
	_music_index += 1
	_rest = REST
	if sound_on and music_on:
		_request(MUSIC[_music_index % MUSIC.size()])


# ───────────────────────── 分片合成 ─────────────────────────

func _warm() -> void:
	if _queue.is_empty():
		return
	var deadline := Time.get_ticks_usec() + SLICE_USEC
	while true:
		var key: String = _queue[0]
		var entry: Dictionary = _entries.get(key, {})
		if entry.is_empty():
			_queue.pop_front()
		else:
			if entry["stream"] == null and entry["jobs"].is_empty():
				_plan(key)
			if _step(entry, entry["jobs"][0]):
				entry["jobs"].pop_front()
			if entry["stream"] != null:
				_queue.pop_front()
		if _queue.is_empty():
			warmed.emit()
			return
		if Time.get_ticks_usec() >= deadline:
			return


func _stream_for(key: String) -> AudioStreamWAV:
	var entry: Dictionary = _entries.get(key, {})
	if entry.is_empty():
		_request(key)
		entry = _entries[key]
	if entry["stream"] == null:
		_queue.erase(key)
		if entry["jobs"].is_empty():
			_plan(key)
		while not entry["jobs"].is_empty():
			if _step(entry, entry["jobs"][0]):
				entry["jobs"].pop_front()
	return entry["stream"]


func _step(entry: Dictionary, job: Dictionary) -> bool:
	match job["kind"]:
		"tone":
			return _step_tone(entry, job)
		"noise":
			return _step_noise(entry, job)
		"wave":
			return _step_wave(entry, job)
	return _step_finish(entry, job)


# 一段声音分三段走：线性起音、指数衰减（或保持）、线性收尾。同一段可以分多帧接着算。
func _advance(job: Dictionary, stop: int, lv: float) -> bool:
	job["pos"] = stop
	job["lv"] = lv
	if stop < int(job["end"]):
		return false
	var stage: int = job["stage"] + 1
	job["stage"] = stage
	if stage == 1:
		job["end"] = int(job["a"]) + int(job["d"])
		job["m"] = job["loss"]
		job["c"] = 0.0
		job["lv"] = job["level"]
	elif stage == 2:
		job["end"] = int(job["a"]) + int(job["d"]) + int(job["r"])
		job["m"] = 1.0
		job["c"] = -lv / job["r"]
	else:
		return true
	return false


func _step_tone(entry: Dictionary, job: Dictionary) -> bool:
	var buf: PackedFloat32Array = entry["buf"]
	var pos: int = job["pos"]
	var stop: int = mini(job["end"], pos + CHUNK)
	var y1: float = job["y1"]
	var y2: float = job["y2"]
	var lv: float = job["lv"]
	var k: float = job["k"]
	var m: float = job["m"]
	var c: float = job["c"]
	var base: int = job["start"]
	for i in range(pos, stop):
		buf[base + i] += lv * y1
		var y := k * y1 - y2
		y2 = y1
		y1 = y
		lv = lv * m + c
	entry["buf"] = buf
	job["y1"] = y1
	job["y2"] = y2
	return _advance(job, stop, lv)


func _step_noise(entry: Dictionary, job: Dictionary) -> bool:
	var buf: PackedFloat32Array = entry["buf"]
	var table := _noise_table()
	var pos: int = job["pos"]
	var stop: int = mini(job["end"], pos + CHUNK)
	var idx: int = job["idx"]
	var s1: float = job["s1"]
	var s2: float = job["s2"]
	var lp: float = job["lp"]
	var hp: float = job["hp"]
	var lv: float = job["lv"]
	var m: float = job["m"]
	var c: float = job["c"]
	var base: int = job["start"]
	for i in range(pos, stop):
		s1 += lp * (table[idx] - s1)
		s2 += hp * (s1 - s2)
		buf[base + i] += lv * (s1 - s2)
		idx = (idx + 1) & NOISE_MASK
		lv = lv * m + c
	entry["buf"] = buf
	job["idx"] = idx
	job["s1"] = s1
	job["s2"] = s2
	return _advance(job, stop, lv)


func _step_wave(entry: Dictionary, job: Dictionary) -> bool:
	var buf: PackedFloat32Array = entry["buf"]
	var table := _wave_table()
	var pos: int = job["pos"]
	var stop: int = mini(job["end"], pos + CHUNK)
	var p1: float = job["p1"]
	var p2: float = job["p2"]
	var inc1: float = job["inc1"]
	var inc2: float = job["inc2"]
	var lv: float = job["lv"]
	var m: float = job["m"]
	var c: float = job["c"]
	var base: int = job["start"]
	for i in range(pos, stop):
		var i1 := int(p1)
		var i2 := int(p2)
		var a1 := table[i1 & WAVE_MASK]
		var a2 := table[i2 & WAVE_MASK]
		buf[base + i] += lv * (0.6 * (a1 + (table[(i1 + 1) & WAVE_MASK] - a1) * (p1 - i1))
			+ 0.4 * (a2 + (table[(i2 + 1) & WAVE_MASK] - a2) * (p2 - i2)))
		p1 += inc1
		p2 += inc2
		if p1 >= WAVE_SIZE:
			p1 -= WAVE_SIZE
		if p2 >= WAVE_SIZE:
			p2 -= WAVE_SIZE
		lv = lv * m + c
	entry["buf"] = buf
	job["p1"] = p1
	job["p2"] = p2
	return _advance(job, stop, lv)


# 先扫峰值定比例，再分片写成 16 位；首尾各留 1.5 毫秒的保险淡变。
func _step_finish(entry: Dictionary, job: Dictionary) -> bool:
	var buf: PackedFloat32Array = entry["buf"]
	var count := buf.size()
	var pos: int = job["pos"]
	var stop: int = mini(count, pos + CHUNK)
	if job["stage"] == 0:
		var peak: float = job["peak"]
		for i in range(pos, stop):
			peak = maxf(peak, absf(buf[i]))
		job["peak"] = peak
		if stop < count:
			job["pos"] = stop
			return false
		job["stage"] = 1
		job["pos"] = 0
		job["scale"] = float(entry["peak"]) * 32767.0 / maxf(peak, 0.000001)
		var fresh := PackedByteArray()
		fresh.resize(count * 2)
		entry["pcm"] = fresh
		return false
	var pcm: PackedByteArray = entry["pcm"]
	var scale: float = job["scale"]
	var inner_start := maxi(pos, EDGE)
	var inner_end := mini(stop, count - EDGE)
	for i in range(pos, inner_start):
		pcm.encode_s16(i * 2, roundi(buf[i] * scale * smoothstep(0.0, float(EDGE), float(i))))
	for i in range(inner_start, inner_end):
		pcm.encode_s16(i * 2, roundi(buf[i] * scale))
	for i in range(maxi(inner_end, pos), stop):
		pcm.encode_s16(i * 2, roundi(buf[i] * scale * smoothstep(0.0, float(EDGE), float(count - 1 - i))))
	entry["pcm"] = pcm
	if stop < count:
		job["pos"] = stop
		return false
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = pcm
	entry["stream"] = stream
	entry["pcm"] = PackedByteArray()
	entry["buf"] = PackedFloat32Array()
	return true


func _noise_table() -> PackedFloat32Array:
	if _noise.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261218
		_noise.resize(NOISE_SIZE)
		for i in NOISE_SIZE:
			_noise[i] = rng.randf_range(-1.0, 1.0)
	return _noise


# 弦音的一个周期：基音加两个泛音，泛音越往上越弱，听起来暖而不亮。
func _wave_table() -> PackedFloat32Array:
	if _wave.is_empty():
		_wave.resize(WAVE_SIZE)
		for i in WAVE_SIZE:
			var w := TAU * i / WAVE_SIZE
			_wave[i] = sin(w) + 0.36 * sin(2.0 * w) + 0.18 * sin(3.0 * w)
	return _wave


# ───────────────────────── 音色配方 ─────────────────────────

func _plan(key: String) -> void:
	_jobs = []
	match key:
		"select":
			_plan_select()
		"light_on":
			_plan_light_on()
		"light_off":
			_plan_light_off()
		"coat":
			_plan_coat()
		"bite":
			_plan_bite()
		"shutter":
			_plan_shutter()
		"door":
			_plan_door()
		"invite":
			_plan_invite()
		"music_a":
			_plan_music(MELODY_A)
		"music_b":
			_plan_music(MELODY_B)
	var entry: Dictionary = _entries[key]
	var buf := PackedFloat32Array()
	buf.resize(_length)
	entry["buf"] = buf
	entry["jobs"] = _jobs
	_jobs = []
	entry["jobs"].append({"kind": "finish", "stage": 0, "pos": 0, "peak": 0.0, "scale": 0.0})


func _add(job: Dictionary) -> void:
	if not job.is_empty():
		_jobs.append(job)


func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


func _voice(kind: String, at: float, hz: float, level: float, decay: float,
		attack: float, hold: float, release: float, low: float, high: float) -> Dictionary:
	var start := maxi(0, roundi(at * RATE))
	var room := _length - start
	var a := maxi(1, roundi(attack * RATE))
	var r := maxi(1, roundi(release * RATE))
	var d := roundi((hold if hold > 0.0 else decay * 6.0) * RATE)
	if room < a + r + 8:
		return {}
	d = mini(d, room - a - r)
	var job := {"kind": kind, "start": start, "a": a, "d": d, "r": r, "stage": 0, "pos": 0, "end": a,
		"level": level, "lv": level / a, "m": 1.0, "c": level / a,
		"loss": exp(-1.0 / (decay * RATE)) if decay > 0.0 else 1.0}
	if kind == "tone":
		var w := TAU * hz / RATE
		job["k"] = 2.0 * cos(w)
		job["y1"] = 0.0
		job["y2"] = -sin(w)
	elif kind == "noise":
		job["idx"] = (start * 7 + 13) & NOISE_MASK
		job["s1"] = 0.0
		job["s2"] = 0.0
		job["lp"] = 1.0 - exp(-TAU * high / RATE)
		job["hp"] = 1.0 - exp(-TAU * low / RATE)
	else:
		job["p1"] = 0.0
		job["p2"] = WAVE_SIZE * 0.3
		job["inc1"] = hz * 1.0011 * WAVE_SIZE / RATE
		job["inc2"] = hz * 0.9989 * WAVE_SIZE / RATE
	return job


## 敲击类的一个分音：起音 1.5 毫秒，指数衰减，约 -52 dB 处收尾。
func _tone(at: float, hz: float, level: float, decay: float, attack := 0.0015, release := 0.006) -> Dictionary:
	return _voice("tone", at, hz, level, decay, attack, 0.0, release, 0.0, 0.0)


## 一段带通噪声：先低通再减去更低的低通，边缘是缓坡，不刺耳。
func _hush(at: float, level: float, decay: float, low: float, high: float, attack := 0.0005) -> Dictionary:
	return _voice("noise", at, 0.0, level, decay, attack, 0.0, 0.006, low, high)


## 慢起慢收的持续音（暖音托底）。
func _pad(at: float, hz: float, level: float, attack: float, hold: float, release: float) -> Dictionary:
	return _voice("tone", at, hz, level, 0.0, attack, hold, release, 0.0, 0.0)


## 弦音的一个音：两个略微失谐的周期波叠出缓慢的起伏。
func _string(at: float, hz: float, level: float, attack: float, hold: float, release: float) -> void:
	_add(_voice("wave", at, hz, level, 0.0, attack, hold, release, 0.0, 0.0))


## 八音盒的一颗音：基音、两个泛音、很短的金属「叮」，外加拨片的一点摩擦声。
func _box(at: float, hz: float, level: float, decay: float) -> void:
	_add(_tone(at, hz, level, decay))
	_add(_tone(at, hz * 2.0, level * 0.2, decay * 0.35))
	_add(_tone(at, hz * 3.0, level * 0.07, decay * 0.2))
	_add(_tone(at, hz * 6.27, level * 0.09, 0.014, 0.0008))
	_add(_hush(at, level * 0.08, 0.002, 1800.0, 5200.0, 0.0004))


func _plan_select() -> void:
	## 轻点一下：木质的「嗒」，带一点铃音。
	_length = roundi(0.18 * RATE)
	_add(_tone(0.0, 880.0, 1.0, 0.028))
	_add(_tone(0.0, 440.0, 0.5, 0.022))
	_add(_tone(0.0, 1760.0, 0.16, 0.012))


func _plan_light_on() -> void:
	## 星星亮了：开关一响，五颗音依次亮起，底下一层暖音托住。
	_length = roundi(1.3 * RATE)
	_add(_hush(0.0, 0.22, 0.004, 1500.0, 5000.0))
	_add(_tone(0.0, 700.0, 0.3, 0.008))
	for row in [[74, 0.05, 0.7, 0.15], [78, 0.105, 0.8, 0.15], [81, 0.16, 0.9, 0.16], [86, 0.215, 1.0, 0.17], [90, 0.27, 0.8, 0.16]]:
		_box(row[1], _hz(row[0]), row[2], row[3])
	_add(_pad(0.03, 220.0, 0.5, 0.12, 0.22, 0.5))
	_add(_pad(0.03, 293.66, 0.4, 0.14, 0.22, 0.5))


func _plan_light_off() -> void:
	## 熄灯：开关一响，三颗音依次暗下去，暖音跟着收。
	_length = roundi(1.25 * RATE)
	_add(_hush(0.0, 0.28, 0.004, 1200.0, 4000.0))
	_add(_tone(0.0, 520.0, 0.35, 0.009))
	for row in [[81, 0.05, 0.8, 0.13], [78, 0.13, 0.7, 0.13], [74, 0.21, 0.8, 0.16]]:
		_add(_tone(row[1], _hz(row[0]), row[2], row[3]))
		_add(_tone(row[1], _hz(row[0]) * 2.0, row[2] * 0.12, row[3] * 0.4))
	_add(_pad(0.02, 146.83, 0.6, 0.06, 0.12, 0.55))


func _plan_coat() -> void:
	## 穿戴：布料两下摩挲，落定时一声轻拍。
	_length = roundi(0.46 * RATE)
	_add(_hush(0.0, 1.0, 0.055, 700.0, 3200.0, 0.035))
	_add(_hush(0.11, 0.7, 0.05, 500.0, 2600.0, 0.03))
	_add(_tone(0.13, 170.0, 0.3, 0.03, 0.004))


func _plan_bite() -> void:
	## 分食：三下越来越轻的酥脆声。
	_length = roundi(0.2 * RATE)
	_add(_hush(0.0, 1.0, 0.010, 1400.0, 4800.0, 0.001))
	_add(_hush(0.038, 0.6, 0.009, 1100.0, 4200.0, 0.001))
	_add(_hush(0.07, 0.35, 0.012, 900.0, 3600.0, 0.001))
	_add(_tone(0.0, 330.0, 0.3, 0.012, 0.001))
	_add(_tone(0.04, 290.0, 0.2, 0.012, 0.001))


func _plan_shutter() -> void:
	## 合影：快门两响，后一响带一点清脆的铃音。
	_length = roundi(0.5 * RATE)
	_add(_hush(0.0, 0.8, 0.0035, 1800.0, 6000.0, 0.0004))
	_add(_tone(0.0, 2300.0, 0.5, 0.005, 0.0006))
	_add(_tone(0.0, 1050.0, 0.5, 0.010, 0.0008))
	_add(_tone(0.0, 210.0, 0.6, 0.018, 0.001))
	_add(_hush(0.07, 0.7, 0.004, 1400.0, 5200.0, 0.0004))
	_add(_tone(0.07, 1850.0, 0.45, 0.006, 0.0006))
	_add(_tone(0.07, 820.0, 0.5, 0.012, 0.0008))
	_add(_tone(0.07, 160.0, 0.7, 0.024, 0.001))
	_add(_tone(0.085, 1760.0, 0.12, 0.06))


func _plan_door() -> void:
	## 出门：门闩一响，随后是门扇合上的闷响。
	_length = roundi(0.64 * RATE)
	_add(_hush(0.0, 0.5, 0.005, 900.0, 3800.0, 0.0005))
	_add(_tone(0.0, 640.0, 0.4, 0.010, 0.0008))
	_add(_tone(0.0, 1450.0, 0.2, 0.006, 0.0006))
	_add(_tone(0.12, 110.0, 1.0, 0.075, 0.003))
	_add(_tone(0.12, 165.0, 0.5, 0.05, 0.003))
	_add(_tone(0.12, 275.0, 0.22, 0.03, 0.002))
	_add(_hush(0.12, 0.35, 0.018, 90.0, 420.0, 0.001))


func _plan_invite() -> void:
	## 应邀：两颗音轻轻叫一声，上行四度。
	_length = roundi(1.1 * RATE)
	_box(0.0, 880.0, 0.8, 0.15)
	_box(0.17, 1174.66, 1.0, 0.15)
	_add(_tone(0.0, 440.0, 0.3, 0.11, 0.004))
	_add(_tone(0.17, 587.33, 0.3, 0.12, 0.004))


func _plan_music(melody: Array) -> void:
	## 八音盒旋律在弦音上面走；起音有几毫秒的浮动，免得每个音都卡在同一格。
	_length = roundi(8.8 * RATE)
	var index := 0
	for row in melody:
		var hz := _hz(row[0])
		var at: float = row[1] * BEAT + 0.006 * sin(index * 2.3)
		_box(at, hz, row[2], 0.36 * sqrt(880.0 / hz))
		index += 1
	var chord := 0
	for row in CHORDS:
		var last := chord == CHORDS.size() - 1
		var from: float = row[0] * BEAT - (0.0 if chord == 0 else 0.15)
		var hold: float = row[1] * BEAT - from - (0.0 if last else 0.15)
		var notes: Array = row[2]
		for j in notes.size():
			_string(from, _hz(notes[j]), [1.0, 0.8, 0.62][j] * PAD, 0.55, hold, 1.3 if last else 0.7)
		chord += 1
