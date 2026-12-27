extends RefCounted
## 双鼓原创曲目与鼓声音效，全部在运行时按采样合成。
## 不读外部文件、不联网、不开线程。曲目与音效都放进静态缓存复用。
## 曲式：2 小节雪地轻铃前奏 → 1P 领奏 4 小节 → 同伴 / 2P 领奏 4 小节 → 6 小节合奏。

const Repertoire = preload("res://snow_street/drum_repertoire.gd")
const RATE := 22050
const BPM := 100.0
const BEAT := 0.6
const BAR := 2.4
const INTRO_BARS := 2
const LEAD_BARS := 4
const TUTTI_BARS := 6
const TOTAL_BARS := 16
const DURATION := 40.0
const FRAMES := 882000
const INTRO_END := 4.8
const RESPONSE_START := 14.4
const TUTTI_START := 24.0
const LAST_BAR := 38.4
const VARIANT_COUNT := 4
const CACHE_LIMIT := 12
const TRACK_PEAK := 0.82
const STRIKE_PEAK := 0.58
const SINE_SIZE := 1024
const SINE_MASK := 1023
const NOISE_SIZE := 8192
const NOISE_MASK := 8191
const TRACK_FADE_IN := 0.025
const TRACK_FADE_OUT := 0.45
const STRIKE_FADE_IN := 0.0025
const STRIKE_FADE_OUT := 0.05
const PAD_SPAN := 2.75

## D 大调。pad 为暖色铺底，bass 为每小节根音，rim 音高也落在同一调里。
const CHORDS := {
	"D": {"bass": 38, "pad": [57, 62, 66, 69]},
	"G": {"bass": 43, "pad": [55, 59, 62, 67]},
	"Bm": {"bass": 47, "pad": [54, 59, 62, 66]},
	"A": {"bass": 45, "pad": [57, 61, 64, 69]},
}

## 四套和声走向：前奏 2 小节、领奏 4 小节、回应 4 小节、合奏 6 小节。
const PROGRESSIONS := [
	["D", "A", "D", "Bm", "G", "A", "Bm", "G", "D", "A", "D", "G", "Bm", "A", "G", "D"],
	["D", "G", "D", "G", "Bm", "A", "G", "D", "A", "Bm", "D", "Bm", "G", "A", "G", "D"],
	["D", "A", "Bm", "G", "D", "A", "D", "A", "Bm", "G", "D", "A", "Bm", "G", "A", "D"],
	["D", "Bm", "D", "A", "D", "G", "Bm", "A", "G", "D", "D", "G", "A", "Bm", "G", "D"],
]

## [拍, MIDI, 力度]。都是自己写的短句：前奏轻铃、领奏主题、同伴回应、副歌合奏。
const INTRO_MELODY := [
	[[0.0, 78, .8], [0.75, 81, .65], [1.5, 86, .8], [2.5, 81, .65], [3.25, 78, .6],
		[4.0, 83, .75], [4.75, 81, .65], [5.5, 78, .7], [6.5, 74, .65], [7.25, 76, .6]],
	[[0.0, 81, .8], [0.5, 86, .7], [1.5, 83, .7], [2.25, 81, .6], [3.0, 79, .7],
		[4.0, 78, .8], [5.0, 83, .7], [5.5, 86, .75], [6.5, 81, .65], [7.0, 79, .6], [7.5, 78, .65]],
	[[0.0, 74, .75], [0.75, 78, .7], [1.5, 81, .8], [2.5, 86, .75], [3.25, 81, .6],
		[4.0, 83, .75], [4.75, 86, .7], [5.5, 81, .65], [6.5, 78, .7], [7.25, 76, .65]],
	[[0.0, 86, .75], [0.75, 81, .65], [1.5, 78, .75], [2.0, 81, .65], [3.0, 86, .7],
		[4.0, 83, .75], [4.5, 86, .65], [5.5, 90, .7], [6.25, 86, .6], [7.0, 81, .65]],
]

const LEAD_MELODY := [
	[[0.0, 78, .9], [0.75, 81, .7], [1.5, 86, .85], [2.0, 83, .75], [3.0, 81, .75],
		[4.0, 83, .85], [4.75, 81, .7], [5.5, 78, .8], [6.0, 74, .7], [7.0, 78, .75],
		[8.0, 79, .85], [9.0, 83, .75], [9.5, 86, .8], [10.5, 83, .7], [11.0, 79, .75],
		[12.0, 81, .85], [13.0, 85, .75], [14.0, 88, .85], [15.0, 85, .7], [15.5, 81, .7]],
	[[0.0, 81, .85], [0.5, 86, .75], [1.5, 83, .75], [2.0, 81, .7], [3.0, 78, .8],
		[4.0, 79, .85], [5.0, 83, .75], [5.5, 86, .8], [6.5, 83, .7], [7.0, 79, .75],
		[8.0, 78, .85], [8.75, 81, .7], [9.5, 86, .8], [10.0, 83, .75], [11.0, 81, .7],
		[12.0, 81, .85], [12.5, 85, .75], [13.5, 88, .8], [14.5, 85, .75], [15.0, 81, .7]],
	[[0.0, 83, .85], [0.75, 86, .75], [1.5, 83, .75], [2.0, 78, .8], [3.0, 81, .7],
		[4.0, 79, .85], [4.5, 83, .75], [5.5, 86, .8], [6.0, 83, .75], [7.0, 79, .7],
		[8.0, 78, .85], [9.0, 81, .75], [9.5, 86, .8], [10.5, 90, .75], [11.0, 86, .75],
		[12.0, 85, .85], [13.0, 81, .75], [13.5, 85, .8], [14.5, 88, .8], [15.5, 81, .75]],
	[[0.0, 86, .85], [0.5, 81, .7], [1.0, 78, .75], [1.5, 81, .7], [2.5, 83, .8], [3.5, 86, .75],
		[4.0, 85, .85], [5.0, 81, .75], [5.5, 85, .75], [6.5, 88, .8], [7.0, 85, .7],
		[8.0, 83, .85], [9.0, 86, .75], [9.5, 83, .75], [10.5, 78, .75], [11.0, 81, .7],
		[12.0, 79, .85], [13.0, 83, .75], [13.5, 86, .8], [14.5, 83, .75], [15.0, 79, .75]],
]

const RESPONSE_MELODY := [
	[[0.0, 74, .8], [0.75, 78, .7], [1.5, 81, .75], [2.5, 78, .7], [3.0, 74, .7],
		[4.0, 79, .8], [4.5, 83, .7], [5.5, 86, .75], [6.5, 83, .7], [7.0, 79, .7],
		[8.0, 78, .8], [9.0, 81, .7], [9.5, 86, .75], [10.5, 81, .7], [11.5, 78, .7],
		[12.0, 76, .75], [13.0, 81, .75], [13.5, 85, .8], [14.5, 81, .7], [15.0, 76, .7]],
	[[0.0, 79, .8], [0.75, 83, .7], [1.5, 86, .75], [2.5, 83, .7], [3.0, 79, .7],
		[4.0, 78, .8], [4.75, 81, .7], [5.5, 86, .75], [6.5, 81, .7], [7.0, 78, .7],
		[8.0, 81, .8], [9.0, 85, .7], [9.5, 88, .75], [10.5, 85, .7], [11.5, 81, .7],
		[12.0, 83, .8], [13.0, 86, .7], [13.5, 81, .75], [14.5, 78, .7], [15.0, 74, .7]],
	[[0.0, 78, .8], [0.5, 81, .7], [1.5, 86, .75], [2.0, 83, .7], [3.0, 78, .7],
		[4.0, 76, .8], [5.0, 81, .7], [5.5, 85, .75], [6.5, 88, .7], [7.5, 85, .7],
		[8.0, 83, .8], [8.5, 86, .7], [9.5, 83, .75], [10.5, 78, .7], [11.0, 81, .7],
		[12.0, 79, .8], [13.0, 83, .7], [13.5, 86, .75], [14.5, 83, .7], [15.0, 79, .7]],
	[[0.0, 79, .8], [1.0, 83, .7], [1.5, 86, .75], [2.5, 83, .7], [3.0, 79, .7],
		[4.0, 78, .8], [4.5, 81, .7], [5.5, 83, .75], [6.5, 86, .7], [7.0, 83, .7],
		[8.0, 81, .8], [9.0, 85, .7], [9.5, 88, .75], [10.5, 85, .7], [11.5, 81, .7],
		[12.0, 78, .8], [13.0, 86, .75], [14.0, 83, .7], [14.5, 81, .7], [15.5, 78, .75]],
]

const TUTTI_MELODY := [
	[[0.0, 86, .95], [0.5, 81, .75], [1.0, 78, .8], [1.5, 81, .75], [2.0, 83, .8], [2.5, 86, .8], [3.5, 90, .85],
		[4.0, 91, .9], [4.5, 86, .75], [5.0, 83, .8], [5.5, 86, .75], [6.0, 91, .8], [6.5, 86, .8], [7.5, 83, .8],
		[8.0, 90, .9], [8.5, 86, .75], [9.0, 83, .8], [9.5, 86, .75], [10.0, 90, .8], [10.5, 86, .8], [11.5, 83, .8],
		[12.0, 88, .9], [12.5, 85, .75], [13.0, 81, .8], [13.5, 85, .75], [14.0, 88, .8], [14.5, 85, .8], [15.0, 81, .8],
		[16.0, 83, .85], [17.0, 86, .8], [17.5, 91, .85], [18.5, 86, .8], [19.0, 83, .8],
		[20.0, 86, .95], [21.0, 90, .85], [22.0, 86, .85], [22.5, 81, .75], [23.0, 74, .9]],
	[[0.0, 81, .9], [0.5, 86, .8], [1.0, 90, .85], [2.0, 86, .8], [2.5, 83, .75], [3.0, 81, .75], [3.5, 86, .8],
		[4.0, 83, .9], [4.5, 78, .75], [5.0, 83, .8], [5.5, 86, .8], [6.5, 83, .8], [7.5, 78, .75],
		[8.0, 79, .9], [8.5, 83, .75], [9.0, 86, .8], [9.5, 91, .85], [10.5, 86, .8], [11.0, 83, .75], [11.5, 79, .75],
		[12.0, 88, .9], [13.0, 85, .8], [13.5, 81, .75], [14.0, 85, .8], [14.5, 88, .8], [15.5, 81, .8],
		[16.0, 79, .85], [16.5, 83, .8], [17.0, 86, .85], [18.0, 91, .85], [18.5, 86, .8], [19.5, 83, .8],
		[20.0, 90, .9], [20.5, 86, .8], [21.5, 81, .8], [22.0, 86, .85], [23.0, 90, .9], [23.5, 86, .85]],
	[[0.0, 86, .9], [0.5, 81, .8], [1.0, 85, .8], [1.5, 88, .85], [2.5, 85, .8], [3.0, 81, .75], [3.5, 78, .75],
		[4.0, 88, .9], [4.5, 85, .75], [5.0, 81, .8], [5.5, 85, .8], [6.5, 88, .8], [7.0, 85, .75], [7.5, 81, .75],
		[8.0, 83, .9], [8.5, 86, .8], [9.0, 90, .85], [10.0, 86, .8], [10.5, 83, .75], [11.0, 78, .75], [11.5, 83, .8],
		[12.0, 86, .9], [12.5, 83, .8], [13.0, 79, .8], [13.5, 83, .8], [14.0, 86, .8], [14.5, 91, .85], [15.5, 86, .8],
		[16.0, 88, .85], [16.5, 85, .8], [17.0, 81, .8], [18.0, 85, .85], [18.5, 88, .8], [19.0, 85, .75], [19.5, 81, .75],
		[20.0, 86, .95], [21.0, 90, .85], [21.5, 86, .8], [22.0, 83, .8], [22.5, 86, .8], [23.0, 90, .9], [23.5, 86, .85]],
	[[0.0, 86, .9], [0.75, 90, .8], [1.5, 86, .8], [2.0, 83, .8], [2.5, 86, .8], [3.0, 91, .85],
		[4.0, 91, .9], [4.5, 86, .8], [5.5, 83, .8], [6.0, 86, .8], [6.5, 91, .85], [7.5, 86, .8],
		[8.0, 88, .9], [8.5, 85, .8], [9.5, 81, .8], [10.0, 85, .8], [10.5, 88, .85], [11.5, 85, .8],
		[12.0, 90, .9], [12.5, 86, .8], [13.5, 83, .8], [14.0, 86, .8], [14.5, 90, .85], [15.5, 86, .8],
		[16.0, 91, .85], [17.0, 86, .8], [17.5, 83, .8], [18.5, 86, .8], [19.0, 91, .85], [19.5, 86, .8],
		[20.0, 90, .95], [21.0, 86, .85], [21.5, 83, .8], [22.0, 81, .8], [22.5, 83, .8], [23.0, 86, .9], [23.5, 90, .9]],
]

## 热饮机的“咔哒”与蒸汽位置（拍），只在第二段 4 小节出现。
const MACHINE_CLACKS := [[0.0, 2.0], [0.0, 1.5, 2.5], [0.0, 2.0, 3.0], [0.0, 1.5, 2.75]]
const MACHINE_STEAMS := [[0.06, 2.55], [0.08, 2.55], [0.05, 2.05], [0.05, 1.55]]

# 静态缓存：波形表、音色样本（峰值归一到 1）、和弦铺底、成品曲目与鼓声。
static var _sine := PackedFloat32Array()
static var _noise := PackedFloat32Array()
static var _samples := {}
static var _pads := {}
static var _tracks := {}
static var _track_order: Array[String] = []
static var _strikes := {}
# 点歌换难度只重铺鼓声。原始伴奏只留最近一首，成品共用同一个 LRU。
static var _backing_id := -1
static var _backing := PackedFloat32Array()


# ───────────────────────── 对外接口 ─────────────────────────

## 原四参数调用和缓存键保留。作品号不参与雪夜四套轮换的取模。
static func track(variant: int, mode: int, easy: bool, notes: Array, piece: int = Repertoire.SNOW) -> AudioStreamWAV:
	var v := ((variant % VARIANT_COUNT) + VARIANT_COUNT) % VARIANT_COUNT
	var picked := piece == Repertoire.KITCHEN or piece == Repertoire.RIVER
	var key := "%d:%d:%s" % [v if not picked else 0, clampi(mode, 0, 2), "1" if easy else "0"]
	if picked:
		key = "piece%d/" % piece + key
	if _tracks.has(key):
		_track_order.erase(key)
		_track_order.append(key)
		return _tracks[key]
	var mix := _render_piece(piece, notes) if picked else _render(v, clampi(mode, 0, 2), easy, notes)
	var stream := _encode(mix, TRACK_PEAK, TRACK_FADE_IN, TRACK_FADE_OUT)
	_tracks[key] = stream
	_track_order.append(key)
	while _track_order.size() > CACHE_LIMIT:
		var old: String = _track_order.pop_front()
		_tracks.erase(old)
	return stream


## 取一声实时鼓响。鼓心与鼓边各自只合成一次，之后复用。
static func strike(rim: bool) -> AudioStreamWAV:
	var key := "rim" if rim else "center"
	if _strikes.has(key):
		return _strikes[key]
	var sample := _strike_rim() if rim else _strike_center()
	var stream := _encode(sample, STRIKE_PEAK, STRIKE_FADE_IN, STRIKE_FADE_OUT)
	_strikes[key] = stream
	return stream


## 供自测查看缓存规模，不参与玩法。
static func cache_sizes() -> Dictionary:
	return {"tracks": _tracks.size(), "strikes": _strikes.size(), "samples": _samples.size(), "pads": _pads.size()}


# ───────────────────────── 整曲混音 ─────────────────────────

static func _render(v: int, mode: int, easy: bool, notes: Array) -> PackedFloat32Array:
	var mix := PackedFloat32Array()
	mix.resize(FRAMES)
	var progression: Array = PROGRESSIONS[v]
	var intro_melody: Array = INTRO_MELODY[v]
	var lead_melody: Array = LEAD_MELODY[v]
	var response_melody: Array = RESPONSE_MELODY[v]
	var tutti_melody: Array = TUTTI_MELODY[v]
	var clacks: Array = MACHINE_CLACKS[v]
	var steam_row: Array = MACHINE_STEAMS[v]

	# 16 小节的和弦铺底与低音。
	for bar in TOTAL_BARS:
		var chord_name: String = progression[bar]
		var chord: Dictionary = CHORDS[chord_name]
		var at := float(bar) * BAR
		var intro := bar < INTRO_BARS
		var tutti := bar >= INTRO_BARS + LEAD_BARS * 2
		_place(mix, at - 0.10, _pad(chord_name), 0.12 if intro else (0.145 if tutti else 0.13))
		var bass_midi := int(chord["bass"])
		_place(mix, at, _bass(bass_midi), 0.22 if intro else 0.30)
		if not intro:
			_place(mix, at + BEAT * 2.0, _bass(bass_midi + (12 if tutti else 0)), 0.17 if tutti else 0.19)

	# 前奏：踩雪、轻铃与八音盒短句。
	for i in 16:
		_place(mix, float(i) * BEAT * 0.5, _fx("crunch"), 0.125 if i % 2 == 0 else 0.075)
	for i in 4:
		_place(mix, float(i) * BEAT * 2.0, _fx("jingle"), 0.15)
	for row in intro_melody:
		_place(mix, float(row[0]) * BEAT, _chime(int(row[1])), 0.27 * float(row[2]))

	# 领奏：八音盒主题，小节头一点轻铃。
	var lead0 := float(INTRO_BARS * 4)
	for row in lead_melody:
		_place(mix, (lead0 + float(row[0])) * BEAT, _glock(int(row[1])), 0.30 * float(row[2]))
	for i in LEAD_BARS:
		_place(mix, (lead0 + float(i) * 4.0) * BEAT, _fx("jingle"), 0.11)

	# 回应：暖笛旋律，小节头用八音盒点一下，第二、四小节加暖饮机。
	var resp0 := float((INTRO_BARS + LEAD_BARS) * 4)
	for row in response_melody:
		var beat := float(row[0])
		var vel := float(row[2])
		var midi := int(row[1])
		_place(mix, (resp0 + beat) * BEAT, _flute(midi), 0.27 * vel)
		if fmod(beat, 4.0) < 0.001:
			_place(mix, (resp0 + beat) * BEAT, _glock(midi), 0.11 * vel)
	for local_bar in [1, 3]:
		var base_beat := resp0 + float(local_bar) * 4.0
		for offset in clacks:
			_place(mix, (base_beat + float(offset)) * BEAT, _fx("clack"), 0.32)
	var steam_start := float(steam_row[0])
	var steam_span := maxf(0.30, (float(steam_row[1]) - steam_start) * BEAT)
	_place(mix, (resp0 + 4.0 + steam_start) * BEAT, _fx("steam", steam_span), 0.085)

	# 合奏：听雪亭钟声开副歌，八音盒与轻铃齐响，加雪花沙锤和响指。
	var tutti0 := float((INTRO_BARS + LEAD_BARS * 2) * 4)
	for row in tutti_melody:
		var beat := float(row[0])
		var vel := float(row[2])
		var midi := int(row[1])
		_place(mix, (tutti0 + beat) * BEAT, _glock(midi), 0.30 * vel)
		_place(mix, (tutti0 + beat) * BEAT, _chime(midi), 0.085 * vel)
	for local_bar in TUTTI_BARS:
		var bar := INTRO_BARS + LEAD_BARS * 2 + local_bar
		var chord_name: String = progression[bar]
		var chord: Dictionary = CHORDS[chord_name]
		var pad_notes: Array = chord["pad"]
		var base_beat := tutti0 + float(local_bar) * 4.0
		_place(mix, base_beat * BEAT, _chime(int(pad_notes[pad_notes.size() - 1]) + 12), 0.13)
		_place(mix, base_beat * BEAT, _fx("jingle"), 0.12)
		_place(mix, (base_beat + 1.0) * BEAT, _fx("snap"), 0.21)
		_place(mix, (base_beat + 3.0) * BEAT, _fx("snap"), 0.18)
		if local_bar % 2 == 0:
			_big_bell(mix, base_beat * BEAT, chord_name, 1.0 if local_bar == 0 else 0.72)

	# 终和弦：钟声余韵落在 D 大调主和弦上，尾段随淡出收束。
	_place(mix, LAST_BAR - 0.12, _pad("D"), 0.10)
	_place(mix, LAST_BAR, _chime(86), 0.15)
	_place(mix, LAST_BAR, _glock(74), 0.13)
	_place(mix, LAST_BAR, _bass(38), 0.22)
	_big_bell(mix, LAST_BAR, "D", 0.52)
	_drums(mix, notes)
	return mix


static func _render_piece(piece: int, notes: Array) -> PackedFloat32Array:
	if _backing_id != piece:
		_backing = _arrange(piece)
		_backing_id = piece
	var mix := _backing.duplicate()
	_drums(mix, notes)
	return mix


static func _arrange(piece: int) -> PackedFloat32Array:
	var mix := PackedFloat32Array()
	mix.resize(FRAMES)
	var bars := Repertoire.bars(piece)
	var cooking := piece == Repertoire.KITCHEN
	for bar: int in bars.size():
		var section: Array = bars[bar]
		var chord_name: String = section[0]
		var bass: int = CHORDS[chord_name].bass
		var at := bar * BAR
		var response := bar >= INTRO_BARS + LEAD_BARS and bar < INTRO_BARS + LEAD_BARS * 2
		var together := bar >= INTRO_BARS + LEAD_BARS * 2
		_place(mix, at - .10, _pad(chord_name), .11 if cooking else .16)
		_place(mix, at, _bass(bass), .26 if cooking else .21)
		if cooking:
			# 木勺敲砧板，锅盖提前应声。蒸汽只在开锅和收尾时冒出来。
			_place(mix, at + 2. * BEAT, _bass(bass + 12), .16)
			_place(mix, at, _fx("clack"), .21)
			_place(mix, at + .5 * BEAT, _fx("clack"), .15)
			_place(mix, at + (2.5 if response else 3.) * BEAT, _fx("snap"), .14)
			if bar in [1, 14]:
				_place(mix, at + 2. * BEAT, _fx("steam", 1.2), .08)
		else:
			# 脚步仍走整拍，笛声跨过第二拍，在水面留出回声。
			_place(mix, at, _fx("crunch"), .12)
			_place(mix, at + 2. * BEAT, _fx("crunch"), .09)
			_place(mix, at + 1.5 * BEAT, _bass(bass + 12), .11)
		for event: Array in section[1]:
			var onset := at + float(event[0]) * BEAT * .25
			var pitch: int = event[1]
			var velocity: float = event[2]
			if cooking:
				_place(mix, onset, _chime(pitch) if response else _glock(pitch), .31 * velocity)
				if together and event[0] in [0, 8]:
					_place(mix, onset, _flute(pitch - 12), .13 * velocity)
			else:
				_place(mix, onset, _chime(pitch) if response else _flute(pitch), .30 * velocity)
				if event[0] == 0 or (together and event[0] == 6):
					_place(mix, onset + BEAT * .5, _chime(pitch + 12), .10 * velocity)
	_place(mix, LAST_BAR, _bass(38), .18)
	_place(mix, LAST_BAR, _chime(86 if cooking else 74), .18)
	return mix


static func _drums(mix: PackedFloat32Array, notes: Array) -> void:

	# 谱面上的鼓点全部烘进曲目：CPU 声部稍突出，玩家声部轻一点，留给实时击打叠加。
	for n in notes:
		var nt := float(n["t"])
		var lane := int(n["lane"])
		var rim := bool(n["rim"])
		var cpu := bool(n["cpu"])
		if rim:
			_place(mix, nt, _rim_note(lane), 0.30 if cpu else 0.22)
		else:
			_place(mix, nt, _tom_note(lane), 0.42 if cpu else 0.31)


static func _big_bell(mix: PackedFloat32Array, at: float, chord_name: String, gain: float) -> void:
	var root := int(CHORDS[chord_name]["bass"]) + 12
	_place(mix, at, _bell(root), 0.32 * gain)
	_place(mix, at + 0.03, _bell(root + 7), 0.20 * gain)
	_place(mix, at + 0.06, _bell(root + 12), 0.16 * gain)


static func _place(dst: PackedFloat32Array, at: float, src: PackedFloat32Array, gain: float) -> void:
	_mix_at(dst, roundi(at * RATE), src, gain)


static func _mix_at(dst: PackedFloat32Array, start: int, src: PackedFloat32Array, gain: float) -> void:
	var m := src.size()
	if m <= 0:
		return
	var from := 0
	if start < 0:
		from = -start
		start = 0
	var n := dst.size()
	if start >= n or from >= m:
		return
	var count := mini(m - from, n - start)
	for i in count:
		dst[start + i] += src[from + i] * gain


# ───────────────────────── 基础波形 ─────────────────────────

static func _sine_table() -> PackedFloat32Array:
	if _sine.is_empty():
		_sine.resize(SINE_SIZE)
		for i in SINE_SIZE:
			_sine[i] = sin(TAU * float(i) / float(SINE_SIZE))
	return _sine


static func _noise_table() -> PackedFloat32Array:
	if _noise.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261221
		_noise.resize(NOISE_SIZE)
		for i in NOISE_SIZE:
			_noise[i] = rng.randf_range(-1.0, 1.0)
	return _noise


static func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


static func _normalize(buf: PackedFloat32Array) -> PackedFloat32Array:
	var peak := 0.0
	for v in buf:
		var a := absf(v)
		if a > peak:
			peak = a
	if peak > 0.000001:
		var k := 1.0 / peak
		for i in buf.size():
			buf[i] *= k
	return buf


## 打击/拨弦类音色：每个分音独立指数衰减，整体有极短起音和收尾，可带一点起音噪声。
static func _decay_tone(hz: float, span: float, decay: float, attack: float, partials: Array,
		release: float = 0.04, noise_amt: float = 0.0, noise_decay: float = 0.006,
		noise_alpha: float = 0.6, seed: int = 0) -> PackedFloat32Array:
	var n := maxi(4, roundi(span * RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var sin_tab := _sine_table()
	var count := partials.size()
	var phases := PackedFloat32Array()
	var incs := PackedFloat32Array()
	var amps := PackedFloat32Array()
	var losses := PackedFloat32Array()
	for p in partials:
		phases.append(0.0)
		incs.append(hz * float(p[0]) * float(SINE_SIZE) / float(RATE))
		amps.append(float(p[1]))
		losses.append(exp(-1.0 / (maxf(decay * float(p[2]), 0.002) * RATE)))
	var att := clampi(roundi(attack * RATE), 1, n - 1)
	var rel := clampi(roundi(release * RATE), 1, n - 1)
	var rel_start := n - rel
	var noise_tab := _noise_table() if noise_amt > 0.0 else PackedFloat32Array()
	var nidx := ((seed + 1) * 131) & NOISE_MASK
	var nlp := 0.0
	var namp := noise_amt
	var nloss := exp(-1.0 / (maxf(noise_decay, 0.0005) * RATE))
	for i in n:
		var env := 1.0
		if i < att:
			env = float(i) / float(att)
		elif i >= rel_start:
			env = float(n - 1 - i) / float(rel)
		var s := 0.0
		for k in count:
			var ph: float = phases[k]
			var whole := int(ph)
			var frac := ph - float(whole)
			var base := whole & SINE_MASK
			var lo := sin_tab[base]
			var hi := sin_tab[(base + 1) & SINE_MASK]
			s += amps[k] * (lo + (hi - lo) * frac)
			phases[k] = ph + incs[k]
			amps[k] *= losses[k]
		if noise_amt > 0.0:
			nlp += noise_alpha * (noise_tab[nidx] - nlp)
			nidx = (nidx + 1) & NOISE_MASK
			s += nlp * namp
			namp *= nloss
		buf[i] = s * env
	return buf


## 带通软化噪声：慢起或快起、指数衰减，再经低频滤过的噪声。
static func _noise_sample(span: float, decay: float, alpha: float, seed: int,
		attack: float = 0.002, release: float = 0.02) -> PackedFloat32Array:
	var n := maxi(4, roundi(span * RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var noise_tab := _noise_table()
	var idx := (seed * 37 + 11) & NOISE_MASK
	var lp := 0.0
	var amp := 1.0
	var loss := exp(-1.0 / (maxf(decay, 0.001) * RATE))
	var att := clampi(roundi(attack * RATE), 1, n - 1)
	var rel := clampi(roundi(release * RATE), 1, n - 1)
	for i in n:
		lp += alpha * (noise_tab[idx] - lp)
		idx = (idx + 1) & NOISE_MASK
		var v := lp * amp
		amp *= loss
		if i < att:
			v *= float(i) / float(att)
		var rem := n - 1 - i
		if rem < rel:
			v *= float(rem) / float(rel)
		buf[i] = v
	return _normalize(buf)


# ───────────────────────── 乐器音色 ─────────────────────────

static func _glock(midi: int) -> PackedFloat32Array:
	var key := "glock:%d" % midi
	if _samples.has(key):
		return _samples[key]
	var hz := _hz(float(midi))
	var decay := clampf(0.20 * sqrt(659.25 / hz), 0.10, 0.22)
	var span := clampf(decay * 3.3, 0.32, 0.72)
	var buf := _decay_tone(hz, span, decay, 0.002,
		[[1.0, 1.0, 1.0], [2.0, 0.20, 0.42], [3.0, 0.07, 0.24], [5.4, 0.07, 0.10]], 0.045)
	_normalize(buf)
	_samples[key] = buf
	return buf


static func _chime(midi: int) -> PackedFloat32Array:
	var key := "chime:%d" % midi
	if _samples.has(key):
		return _samples[key]
	var hz := _hz(float(midi))
	var decay := clampf(0.32 * sqrt(587.33 / hz), 0.17, 0.34)
	var span := clampf(decay * 3.8, 0.55, 1.25)
	var buf := _decay_tone(hz, span, decay, 0.002,
		[[1.0, 1.0, 1.0], [2.0, 0.30, 0.55], [2.76, 0.16, 0.30], [5.4, 0.05, 0.12]],
		0.08, 0.035, 0.004, 0.7, midi)
	_normalize(buf)
	_samples[key] = buf
	return buf


static func _flute(midi: int) -> PackedFloat32Array:
	var key := "flute:%d" % midi
	if _samples.has(key):
		return _samples[key]
	var hz := _hz(float(midi))
	var buf := _decay_tone(hz, 0.52, 1.35, 0.035,
		[[1.0, 1.0, 1.0], [1.003, 0.55, 1.0], [2.0, 0.16, 0.8], [3.0, 0.05, 0.55]], 0.11)
	_normalize(buf)
	_samples[key] = buf
	return buf


static func _bass(midi: int) -> PackedFloat32Array:
	var key := "bass:%d" % midi
	if _samples.has(key):
		return _samples[key]
	var buf := _decay_tone(_hz(float(midi)), 0.98, 0.36, 0.010,
		[[1.0, 1.0, 1.0], [2.0, 0.35, 0.65], [3.0, 0.10, 0.40]], 0.14)
	_normalize(buf)
	_samples[key] = buf
	return buf


static func _bell(midi: int) -> PackedFloat32Array:
	var key := "bell:%d" % midi
	if _samples.has(key):
		return _samples[key]
	var hz := _hz(float(midi))
	var buf := _decay_tone(hz, 2.40, 0.65, 0.004,
		[[0.5, 0.45, 1.2], [1.0, 1.0, 1.0], [1.19, 0.30, 0.75], [2.0, 0.40, 0.55],
		[2.76, 0.18, 0.32], [4.1, 0.08, 0.18]], 0.25)
	_normalize(buf)
	_samples[key] = buf
	return buf


## 小鼓/通鼓：音高先高后落，带一点噪声鼓皮与二次泛音。
static func _drum_sample(center_hz: float, drop: float, decay: float, span: float,
		noise_amt: float, seed: int) -> PackedFloat32Array:
	var n := maxi(4, roundi(span * RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var sin_tab := _sine_table()
	var noise_tab := _noise_table()
	var phase := 0.0
	var phase2 := 0.0
	var idx := (seed * 53 + 19) & NOISE_MASK
	var lp := 0.0
	var att := clampi(roundi(0.0015 * RATE), 1, n - 1)
	var rel := clampi(roundi(0.035 * RATE), 1, n - 1)
	var env := 1.0
	var env_loss := exp(-1.0 / (decay * RATE))
	var namp := 1.0
	var nloss := exp(-1.0 / (0.018 * RATE))
	for i in n:
		var t := float(i) / float(RATE)
		var f := center_hz * (1.0 + drop * exp(-t / 0.045))
		phase += f * float(SINE_SIZE) / float(RATE)
		phase2 += f * 2.02 * float(SINE_SIZE) / float(RATE)
		var whole := int(phase)
		var frac := phase - float(whole)
		var base := whole & SINE_MASK
		var lo := sin_tab[base]
		var v := lo + (sin_tab[(base + 1) & SINE_MASK] - lo) * frac
		var whole2 := int(phase2)
		var frac2 := phase2 - float(whole2)
		var base2 := whole2 & SINE_MASK
		var lo2 := sin_tab[base2]
		v += 0.14 * (lo2 + (sin_tab[(base2 + 1) & SINE_MASK] - lo2) * frac2)
		lp += 0.45 * (noise_tab[idx] - lp)
		idx = (idx + 1) & NOISE_MASK
		v = v * env + lp * noise_amt * namp
		env *= env_loss
		namp *= nloss
		if i < att:
			v *= float(i) / float(att)
		var rem := n - 1 - i
		if rem < rel:
			v *= float(rem) / float(rel)
		buf[i] = v
	return _normalize(buf)


static func _tom_note(lane: int) -> PackedFloat32Array:
	var key := "tom:%d" % lane
	if _samples.has(key):
		return _samples[key]
	var buf: PackedFloat32Array
	if lane == 0:
		buf = _drum_sample(78.0, 0.95, 0.095, 0.30, 0.42, 131)
	else:
		buf = _drum_sample(98.0, 0.85, 0.085, 0.28, 0.38, 277)
	_samples[key] = buf
	return buf


static func _rim_note(lane: int) -> PackedFloat32Array:
	var key := "rim:%d" % lane
	if _samples.has(key):
		return _samples[key]
	var hz := 1174.66 if lane == 0 else 1760.0
	var decay := 0.105 if lane == 0 else 0.085
	var buf := _decay_tone(hz, 0.40, decay, 0.0012,
		[[1.0, 1.0, 1.0], [2.0, 0.25, 0.50], [3.0, 0.08, 0.30]], 0.07, 0.30, 0.005, 0.65, 17 + lane * 37)
	_normalize(buf)
	_samples[key] = buf
	return buf


static func _strike_center() -> PackedFloat32Array:
	return _drum_sample(84.0, 1.20, 0.11, 0.36, 0.65, 911)


static func _strike_rim() -> PackedFloat32Array:
	var buf := _decay_tone(1567.98, 0.42, 0.125, 0.001,
		[[1.0, 1.0, 1.0], [1.5, 0.16, 0.42], [2.0, 0.26, 0.50], [3.0, 0.10, 0.30]],
		0.08, 0.42, 0.006, 0.72, 733)
	return _normalize(buf)


## 暖色和弦铺底：每个和弦预先合成为 2.75 秒，小节之间自然交叠。
static func _pad(chord_name: String) -> PackedFloat32Array:
	if _pads.has(chord_name):
		return _pads[chord_name]
	var notes: Array = CHORDS[chord_name]["pad"]
	var n := roundi(PAD_SPAN * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var sin_tab := _sine_table()
	var phases := PackedFloat32Array()
	var incs := PackedFloat32Array()
	var amps := PackedFloat32Array()
	for midi in notes:
		var hz := _hz(float(midi))
		phases.append(0.0)
		incs.append(hz * float(SINE_SIZE) / float(RATE))
		amps.append(1.0)
		phases.append(0.31)
		incs.append(hz * 2.0 * float(SINE_SIZE) / float(RATE))
		amps.append(0.20)
	var att := roundi(0.45 * RATE)
	var rel := roundi(0.55 * RATE)
	var hold_end := n - rel
	var count := phases.size()
	for i in n:
		var env := 1.0
		if i < att:
			env = float(i) / float(att)
		elif i >= hold_end:
			env = float(n - 1 - i) / float(rel)
		var s := 0.0
		for k in count:
			var ph: float = phases[k]
			var whole := int(ph)
			var base := whole & SINE_MASK
			var lo := sin_tab[base]
			s += amps[k] * (lo + (sin_tab[(base + 1) & SINE_MASK] - lo) * (ph - float(whole)))
			phases[k] = ph + incs[k]
		buf[i] = s * env
	_normalize(buf)
	_pads[chord_name] = buf
	return buf


# ───────────────────────── 环境音效 ─────────────────────────

static func _fx(name: String, span: float = 0.0) -> PackedFloat32Array:
	match name:
		"crunch":
			return _fx_crunch()
		"jingle":
			return _fx_jingle()
		"snap":
			return _fx_snap()
		"clack":
			return _fx_clack()
		"steam":
			return _fx_steam(span)
	return PackedFloat32Array()


static func _fx_crunch() -> PackedFloat32Array:
	if _samples.has("fx:crunch"):
		return _samples["fx:crunch"]
	var buf := _noise_sample(0.15, 0.050, 0.16, 307, 0.003, 0.03)
	_samples["fx:crunch"] = buf
	return buf


static func _fx_jingle() -> PackedFloat32Array:
	if _samples.has("fx:jingle"):
		return _samples["fx:jingle"]
	var buf := PackedFloat32Array()
	buf.resize(roundi(0.46 * RATE))
	_mix_at(buf, 0, _decay_tone(2093.0, 0.34, 0.10, 0.001, [[1.0, 1.0, 1.0], [2.02, 0.5, 0.6]], 0.06), 0.65)
	_mix_at(buf, roundi(0.045 * RATE), _decay_tone(2637.0, 0.34, 0.11, 0.001, [[1.0, 1.0, 1.0], [2.01, 0.4, 0.5]], 0.06), 0.60)
	_mix_at(buf, roundi(0.095 * RATE), _decay_tone(3520.0, 0.34, 0.09, 0.001, [[1.0, 1.0, 1.0], [2.0, 0.3, 0.5]], 0.06), 0.50)
	_mix_at(buf, 0, _noise_sample(0.22, 0.055, 0.55, 71, 0.004, 0.03), 0.32)
	_normalize(buf)
	_samples["fx:jingle"] = buf
	return buf


static func _fx_snap() -> PackedFloat32Array:
	if _samples.has("fx:snap"):
		return _samples["fx:snap"]
	var buf := PackedFloat32Array()
	buf.resize(roundi(0.10 * RATE))
	_mix_at(buf, 0, _noise_sample(0.10, 0.016, 0.62, 211, 0.0008, 0.01), 1.0)
	_mix_at(buf, 0, _decay_tone(1480.0, 0.07, 0.012, 0.0006, [[1.0, 1.0, 1.0], [2.1, 0.4, 0.5]], 0.03), 0.35)
	_normalize(buf)
	_samples["fx:snap"] = buf
	return buf


static func _fx_clack() -> PackedFloat32Array:
	if _samples.has("fx:clack"):
		return _samples["fx:clack"]
	var buf := PackedFloat32Array()
	buf.resize(roundi(0.12 * RATE))
	_mix_at(buf, 0, _noise_sample(0.08, 0.004, 0.75, 509, 0.0005, 0.008), 0.80)
	_mix_at(buf, 0, _decay_tone(760.0, 0.10, 0.010, 0.0008, [[1.0, 1.0, 1.0], [2.15, 0.55, 0.60]], 0.04), 0.90)
	_mix_at(buf, roundi(0.035 * RATE), _decay_tone(1240.0, 0.07, 0.008, 0.0008, [[1.0, 1.0, 1.0]], 0.03), 0.45)
	_normalize(buf)
	_samples["fx:clack"] = buf
	return buf


static func _fx_steam(span: float) -> PackedFloat32Array:
	var key := "fx:steam:%.2f" % span
	if _samples.has(key):
		return _samples[key]
	var buf := _noise_sample(span, maxf(span * 0.65, 0.20), 0.24, 907, 0.09, minf(0.35, span * 0.30))
	_samples[key] = buf
	return buf


# ───────────────────────── 写成 PCM ─────────────────────────

## 扫描峰值后整体缩放到目标峰值，首尾各做一次淡变，写成 16 位单声道。
static func _encode(mix: PackedFloat32Array, peak_target: float, fade_in: float, fade_out: float) -> AudioStreamWAV:
	var n := mix.size()
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	if n <= 0:
		stream.data = PackedByteArray()
		return stream
	var peak := 0.0
	for v in mix:
		var a := absf(v)
		if a > peak:
			peak = a
	var scale := peak_target * 32767.0 / maxf(peak, 0.000001)
	var pcm := PackedByteArray()
	pcm.resize(n * 2)
	var ein := clampi(roundi(fade_in * RATE), 0, n)
	var eout := clampi(roundi(fade_out * RATE), 0, n)
	var inner_end := maxi(ein, n - eout)
	for i in ein:
		var g := smoothstep(0.0, float(maxi(ein, 1)), float(i))
		pcm.encode_s16(i * 2, roundi(mix[i] * scale * g))
	for i in range(ein, inner_end):
		pcm.encode_s16(i * 2, roundi(mix[i] * scale))
	for i in range(inner_end, n):
		var g := smoothstep(0.0, float(maxi(eout, 1)), float(n - 1 - i))
		pcm.encode_s16(i * 2, roundi(mix[i] * scale * g))
	stream.data = pcm
	return stream
