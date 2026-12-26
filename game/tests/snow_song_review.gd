extends SceneTree

## 雪夜合奏 snow_street/drum_song.gd 音频与判定独立数值复测（无头、不播放、无声）：
## 不打开窗口、不播放声音、不联网、不读写玩家进度，除本脚本外不写任何文件。
## 被测脚本由作者并行开发；其未交付时本脚本阻塞并以退出码 2 结束，等待回交代跑。
## 运行（纯后台）：
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/userdata').Path
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/snow_song_review.gd
## 退出码：0 通过（可含 [DIFF] 差异提醒）／1 存在 [FAIL] 违约项／2 阻塞（被测缺失或 API 不符）。
## 行首标记：[PASS] 符合约定 · [FAIL] 违反约定 · [DIFF] 与派单描述的差异，交主会话裁定 · ·· 为实测证据。
## 覆盖：PCM 非静音与时长一致性、谱面字段合法与密度、挂机三种模式、理想命中六种配置、
## 判定窗口与重复击打/错槽/错鼓边、重复开局与重置、开局前与越界输入不崩溃。
## 不测（主会话职责）：播放时钟、用户输入映射、打击即时反馈音效的播放、HUD 与一切视觉。

const SONG_PATH := "res://snow_street/drum_song.gd"
const STEP := 0.05
const END_GRACE := 2.5
const MODE_NAMES := {0: "单人", 1: "同伴轮奏", 2: "同屏双人"}

var checks := 0
var failed := 0
var warned := 0
var song_script: GDScript = null
var mode_cpu := {}


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	print("== 雪夜合奏 drum_song.gd 独立数值复测（无头，不播放） ==")
	song_script = load(SONG_PATH)
	if song_script == null or not (song_script is GDScript) or not song_script.can_instantiate():
		print("BLOCK 被测脚本不可读或未通过编译：%s（作者尚未交付？）" % SONG_PATH)
		print("snow_song_review blocked")
		quit(2)
		return
	var missing := _api_shape()
	if not missing.is_empty():
		for m in missing:
			print("BLOCK API 不符：" + m)
		print("snow_song_review blocked")
		quit(2)
		return
	print("·· API 齐全：start/advance/hit/strike + track/duration/notes/score/combo/best/ended/tickets")
	_test_charts()
	_test_idle()
	_test_ideal()
	_test_windows()
	_test_interactions()
	_test_restarts()
	_test_edges()
	print("snow_song_review ", checks, " checks, ", failed, " failures, ", warned, " diffs")
	quit(1 if failed else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("[PASS] " + message)
	else:
		failed += 1
		print("[FAIL] " + message)


func diff(ok: bool, message: String) -> void:
	if not ok:
		warned += 1
		print("[DIFF] " + message)


func evidence(message: String) -> void:
	print("·· " + message)


func _api_shape() -> PackedStringArray:
	var missing := PackedStringArray()
	var probe = song_script.new()
	if probe == null:
		missing.append("new() 无法创建实例")
		return missing
	for m in ["start", "advance", "hit", "strike"]:
		if not probe.has_method(m):
			missing.append("缺少 func %s" % m)
	for p in ["track", "duration", "notes", "score", "combo", "best", "ended", "tickets"]:
		if not (p in probe):
			missing.append("缺少 var %s" % p)
	return missing


func _prob(st: Dictionary, key: String) -> void:
	st.problems[key] = int(st.problems.get(key, 0)) + 1


func _has_cjk(text: String) -> bool:
	for i in text.length():
		var code := text.unicode_at(i)
		if code >= 0x4E00 and code <= 0x9FFF:
			return true
	return false


func _sgn(v: float) -> String:
	return ("+" if v >= 0.0 else "") + String.num(v, 2)


func _gap_s(v: float) -> String:
	return "%.3f" % v if v < INF else "无同键连打"


func _last_note_t(notes: Array) -> float:
	var last := -INF
	for n in notes:
		var t: float = float(n.t)
		if t > last:
			last = t
	return last


func _notes_fp(notes: Array) -> int:
	var ts := PackedFloat32Array()
	for n in notes:
		ts.append(float(n.t))
	return hash([notes.size(), ts])


## 解码 AudioStreamWAV 的 PCM（8bit/16bit），隔帧抽样统计峰值、RMS、有声占比与最长静音段。
func _pcm_stats(stream: AudioStreamWAV) -> Dictionary:
	var st := {
		fmt = -1, rate = 0, stereo = false, bytes = 0, pcm_s = 0.0,
		peak = 0.0, rms = 0.0, nonzero_ratio = 0.0, max_silence_s = 0.0,
		decoded = false,
	}
	if stream == null:
		return st
	st.fmt = int(stream.format)
	st.rate = int(stream.mix_rate)
	st.stereo = bool(stream.stereo)
	var data: PackedByteArray = stream.data
	st.bytes = data.size()
	if st.bytes == 0:
		return st
	var bps := 0
	if st.fmt == AudioStreamWAV.FORMAT_8_BITS:
		bps = 1
	elif st.fmt == AudioStreamWAV.FORMAT_16_BITS:
		bps = 2
	else:
		# IMA_ADPCM/QOA 无法在 GDScript 内直接解码，仅按 4bit/样本估算时长
		var chans_c := 2 if st.stereo else 1
		if st.fmt == AudioStreamWAV.FORMAT_IMA_ADPCM and st.rate > 0:
			st.pcm_s = float(st.bytes * 2 / chans_c) / float(st.rate)
		return st
	var chans := 2 if st.stereo else 1
	var frames: int = int(st.bytes) / (bps * chans)
	if frames <= 0 or st.rate <= 0:
		return st
	st.pcm_s = float(frames) / float(st.rate)
	var stride := 1
	while frames / stride > 200000:
		stride *= 2
	var examined := 0
	var silent_run := 0
	var max_run := 0
	var sum_sq := 0.0
	var peak := 0.0
	var nz := 0
	var i := 0
	while i < frames:
		var base := i * bps * chans
		var v := 0.0
		if bps == 1:
			v = (int(data[base]) - 128) / 128.0
		else:
			var s16 := int(data[base]) | (int(data[base + 1]) << 8)
			if s16 >= 32768:
				s16 -= 65536
			v = float(s16) / 32768.0
		if chans == 2:
			var v2 := 0.0
			if bps == 1:
				v2 = (int(data[base + 1]) - 128) / 128.0
			else:
				var s16b := int(data[base + 2]) | (int(data[base + 3]) << 8)
				if s16b >= 32768:
					s16b -= 65536
				v2 = float(s16b) / 32768.0
			if absf(v2) > absf(v):
				v = v2
		var av := absf(v)
		if av > peak:
			peak = av
		sum_sq += v * v
		if av > 0.0005:
			nz += 1
			silent_run = 0
		else:
			silent_run += 1
			if silent_run > max_run:
				max_run = silent_run
		examined += 1
		i += stride
	st.decoded = true
	st.peak = peak
	st.rms = sqrt(sum_sq / float(examined))
	st.nonzero_ratio = float(nz) / float(examined)
	st.max_silence_s = float(max_run * stride) / float(st.rate)
	return st


## 开局后的谱面体检：字段、类型、排序、范围、初始 state、密度与分布统计。
func _chart_stats(song, fresh: bool) -> Dictionary:
	var st := {
		problems = {}, count = 0, player = 0, cpu = 0, lane0 = 0, lane1 = 0,
		player_lane0 = 0, player_lane1 = 0, player_rim = 0, rim_all = 0,
		first_t = INF, last_t = -INF, min_gap = INF, min_key_gap = INF,
	}
	var notes = song.notes
	var dur: float = song.duration
	if not (notes is Array) or notes.is_empty():
		_prob(st, "notes 应为非空 Array")
		return st
	st.count = notes.size()
	var prev_t := -INF
	var have_prev := false
	var prev_key := ""
	for i in notes.size():
		var n = notes[i]
		if not (n is Dictionary):
			_prob(st, "notes 元素不是 Dictionary")
			continue
		var ok_shape := true
		for k in ["t", "lane", "rim", "state", "cpu"]:
			if not n.has(k):
				_prob(st, "缺键 %s" % k)
				ok_shape = false
		if not ok_shape:
			continue
		if typeof(n.t) != TYPE_FLOAT and typeof(n.t) != TYPE_INT:
			_prob(st, "t 不是数值")
			continue
		if typeof(n.lane) != TYPE_INT:
			_prob(st, "lane 不是 int")
			continue
		if typeof(n.rim) != TYPE_BOOL:
			_prob(st, "rim 不是 bool")
			continue
		if typeof(n.state) != TYPE_INT:
			_prob(st, "state 不是 int")
			continue
		if typeof(n.cpu) != TYPE_BOOL:
			_prob(st, "cpu 不是 bool")
			continue
		var t: float = float(n.t)
		var lane: int = int(n.lane)
		var rim: bool = bool(n.rim)
		var state: int = int(n.state)
		var cpu: bool = bool(n.cpu)
		if lane != 0 and lane != 1:
			_prob(st, "lane 越界（非 0/1）")
		if fresh and state != 0:
			_prob(st, "新谱 state 应为 0")
		elif not fresh and state != 0 and state != 1 and state != -1:
			_prob(st, "state 越界（非 0/1/-1）")
		if t < 0.0 or t > dur + 0.000001:
			_prob(st, "t 超出曲长范围")
		if have_prev and t < prev_t - 0.000001:
			_prob(st, "未按 t 排序")
		if t < st.first_t:
			st.first_t = t
		if t > st.last_t:
			st.last_t = t
		if have_prev:
			var gap: float = t - prev_t
			if gap < st.min_gap:
				st.min_gap = gap
			var key := "%d|%s" % [lane, rim]
			if key == prev_key and gap < st.min_key_gap:
				st.min_key_gap = gap
			prev_key = key
		prev_t = t
		have_prev = true
		if lane == 0:
			st.lane0 += 1
		else:
			st.lane1 += 1
		if rim:
			st.rim_all += 1
		if cpu:
			st.cpu += 1
		else:
			st.player += 1
			if lane == 0:
				st.player_lane0 += 1
			else:
				st.player_lane1 += 1
			if rim:
				st.player_rim += 1
	return st


func _test_charts() -> void:
	print("-- [1] 谱面与音频体检（3 模式 × 普通/简易） --")
	for mode in [0, 1, 2]:
		for easy in [false, true]:
			var song = song_script.new()
			song.start(mode, easy)
			_audit_chart(song, mode, easy)
	var song2 = song_script.new()
	song2.start(0, false)
	_audit_strike(song2, "strike")


func _audit_chart(song, mode: int, easy: bool) -> void:
	var tag := "谱面 %s easy=%s" % [MODE_NAMES[mode], str(easy)]
	var stats := _chart_stats(song, true)
	mode_cpu[mode] = int(mode_cpu.get(mode, 0)) + int(stats.cpu)
	for p in stats.problems:
		check(false, tag + " 谱面问题：%s（×%d）" % [p, stats.problems[p]])
	if stats.count == 0:
		return
	check(
		typeof(song.score) == TYPE_INT and typeof(song.combo) == TYPE_INT
		and typeof(song.best) == TYPE_INT and typeof(song.tickets) == TYPE_INT
		and typeof(song.ended) == TYPE_BOOL,
		tag + " score/combo/best/tickets 为 int，ended 为 bool")
	var dur: float = song.duration
	check(dur >= 20.0 and dur <= 90.0, tag + " 曲长 %.1fs 在 20..90 内" % dur)
	diff(dur >= 30.0 and dur <= 55.0, tag + " 曲长 %.1fs 偏离建议的 40s 左右（30..55）" % dur)
	if mode == 0:
		# 单人由玩家领奏，第二轨是同伴的轻量回应，不能占用玩家按键或得分。
		check(stats.player_lane1 == 0 and stats.player_lane0 == stats.lane0,
			tag + " 单人玩家只操作第一轨")
		check(stats.cpu > 0 and stats.cpu == stats.lane1 and stats.cpu < stats.lane0,
			tag + " 轻量回应只在第二轨且少于主声部（%d 个）" % stats.cpu)
	elif mode == 1:
		diff(stats.cpu > 0, tag + " 同伴轮奏应有 CPU 声部（CPU 音符=%d）" % stats.cpu)
		diff(stats.player_lane1 == 0, tag + " 1P 键位无 lane1 映射（玩家 lane1=%d）" % stats.player_lane1)
	else:
		diff(stats.player_lane0 > 0 and stats.player_lane1 > 0, tag + " 同屏双人两侧都应有谱（lane0=%d lane1=%d）" % [stats.player_lane0, stats.player_lane1])
		diff(stats.cpu == 0, tag + " 同屏双人不应有 CPU 音符（%d 个）" % stats.cpu)
	if easy:
		diff(stats.player_rim == 0, tag + " 简易单鼓心：玩家不应有鼓边谱（玩家 rim=%d）" % stats.player_rim)
		if mode == 0:
			diff(stats.rim_all == 0, tag + " 单人简易应全谱无鼓边（rim=%d）" % stats.rim_all)
	diff(stats.first_t >= 1.0, tag + " 前奏预留 %.2fs（偏短？）" % stats.first_t)
	diff(stats.count >= 20, tag + " 全曲仅 %d 个音符，偏稀" % stats.count)
	diff(stats.min_key_gap >= 0.06, tag + " 同键最小间隔 %.3fs 偏密" % stats.min_key_gap)
	evidence("%s 曲长=%.2fs 谱=%d（玩家=%d CPU=%d）lane0=%d lane1=%d 首个=%.2fs 末个=%.2fs 最疏间隔=%s 同键最密=%s"
		% [tag, dur, stats.count, stats.player, stats.cpu, stats.lane0, stats.lane1, stats.first_t, stats.last_t, _gap_s(stats.min_gap), _gap_s(stats.min_key_gap)])
	var ps := _pcm_stats(song.track)
	var fmt_name: String = ["8bit", "16bit", "IMA_ADPCM", "QOA"][clampi(ps.fmt, 0, 3)]
	if ps.decoded:
		check(ps.peak >= 0.02 and ps.rms >= 0.004 and ps.nonzero_ratio >= 0.01,
			tag + " PCM 非静音 peak=%.3f rms=%.3f 有声占比=%.1f%%" % [ps.peak, ps.rms, ps.nonzero_ratio * 100.0])
		var pcm_err: float = absf(ps.pcm_s - dur)
		check(pcm_err <= 1.5, tag + " PCM 时长与 duration 失配 %.2fs（%.2f vs %.2f）" % [pcm_err, ps.pcm_s, dur])
		diff(pcm_err <= 0.2, tag + " PCM 时长 %.2fs 与 duration %.2fs 差 %.2fs" % [ps.pcm_s, dur, pcm_err])
		diff(ps.max_silence_s <= 6.0, tag + " 最长静音段 %.2fs" % ps.max_silence_s)
		diff(ps.rate >= 22050, tag + " 采样率 %dHz 偏低" % ps.rate)
		evidence("%s PCM %s/%dHz %s 实长 %.2fs peak=%.3f rms=%.3f 最长静音=%.2fs"
			% [tag, fmt_name, ps.rate, ("stereo" if ps.stereo else "mono"), ps.pcm_s, ps.peak, ps.rms, ps.max_silence_s])
	else:
		check(ps.bytes > 1000, tag + " 压缩格式 %s 无法直接解码，数据 %d 字节仅查规模" % [fmt_name, ps.bytes])


func _audit_strike(song, tag: String) -> void:
	for rim in [false, true]:
		var s = song.strike(rim)
		check(s != null and (s is AudioStreamWAV), tag + "(鼓边=%s) 应返回 AudioStreamWAV" % str(rim))
		if s == null or not (s is AudioStreamWAV):
			continue
		var ps := _pcm_stats(s)
		check(ps.decoded and ps.peak >= 0.02 and ps.rms >= 0.004,
			tag + "(鼓边=%s) PCM 非静音 peak=%.3f rms=%.3f" % [str(rim), ps.peak, ps.rms])
		diff(ps.pcm_s >= 0.02 and ps.pcm_s <= 3.0, tag + "(鼓边=%s) 时长 %.2fs 偏常" % [str(rim), ps.pcm_s])
		evidence("%s(鼓边=%s) 时长=%.2fs 采样率=%dHz peak=%.3f rms=%.3f"
			% [tag, str(rim), ps.pcm_s, ps.rate, ps.peak, ps.rms])


func _test_idle() -> void:
	print("-- [2] 挂机（只推进 advance，不输入） --")
	for mode in [0, 1, 2]:
		_run_idle(mode)


func _run_idle(mode: int) -> void:
	var song = song_script.new()
	song.start(mode, false)
	var notes = song.notes
	var dur: float = song.duration
	var last_t := _last_note_t(notes)
	var tag := "挂机 %s" % MODE_NAMES[mode]
	var t := 0.0
	var end_at := -1.0
	var prev_score := 0
	var stable := true
	while t <= dur + END_GRACE + STEP and not song.ended:
		song.advance(t)
		if song.ended and end_at < 0.0:
			end_at = t
		if song.score < prev_score:
			stable = false
		prev_score = song.score
		t += STEP
	check(song.ended, tag + " 到曲末应自动结束（推进至 %.2fs）" % t)
	if end_at >= 0.0:
		check(end_at >= last_t - 0.000001, tag + " 自动结束不早于最后音符（结束 %.2f / 末音 %.2f）" % [end_at, last_t])
		check(end_at <= dur + END_GRACE, tag + " 自动结束不拖过曲长+%.1fs（结束 %.2f / 曲长 %.2f）" % [END_GRACE, end_at, dur])
	check(song.tickets == 0, tag + " 挂机票券应为 0（实际 %d）" % song.tickets)
	check(stable, tag + " 挂机分数不回退（终局 %d）" % song.score)
	var player := 0
	var missed := 0
	var open_player := 0
	var cpu_open := 0
	var cpu_hit := 0
	for n in notes:
		if bool(n.cpu):
			if int(n.state) == 1:
				cpu_hit += 1
			elif int(n.state) == 0:
				cpu_open += 1
		else:
			player += 1
			if int(n.state) == -1:
				missed += 1
			elif int(n.state) == 0:
				open_player += 1
	check(open_player == 0 and missed == player, tag + " 挂机所有玩家音符判漏（%d/%d 漏，%d 未标）" % [missed, player, open_player])
	if mode == 0:
		check(song.combo == 0 and song.best == 0 and song.score == 0, tag + " 单人轻量回应不代玩家得分或累计连击")
	check(mode == 2 or (cpu_open == 0 and cpu_hit > 0 and cpu_hit + player == notes.size()), tag + " CPU 声部应全部自动演奏（%d 未结算，%d 已打）" % [cpu_open, cpu_hit])
	var s0: int = song.score
	var tk0: int = song.tickets
	song.advance(dur + END_GRACE + 1.0)
	song.advance(dur + END_GRACE + 2.0)
	check(song.ended and song.score == s0 and song.tickets == tk0,
		tag + " 结束后继续 advance 分数票号不变（%d/%d）" % [s0, tk0])
	evidence("%s 自动结束=%s 曲长=%.2fs 终局 score=%d combo=%d best=%d tickets=%d CPU已打=%d"
		% [tag, (("%.2f" % end_at) if end_at >= 0.0 else "未触发"), dur, song.score, song.combo, song.best, song.tickets, cpu_hit])


func _test_ideal() -> void:
	print("-- [3] 理想命中（每个玩家音符在其时刻精确击打） --")
	for mode in [0, 1, 2]:
		for easy in [false, true]:
			_run_ideal(mode, easy)


func _run_ideal(mode: int, easy: bool) -> void:
	var song = song_script.new()
	song.start(mode, easy)
	var notes = song.notes
	var tag := "理想 %s easy=%s" % [MODE_NAMES[mode], str(easy)]
	var judgments := {}
	var player_total := 0
	var hits := 0
	var early_missed := 0
	var already_one := 0
	var prev_score := 0
	var stable := true
	var max_combo := 0
	for n in notes:
		if song.ended:
			break
		song.advance(float(n.t))
		if song.score < prev_score:
			stable = false
		prev_score = song.score
		if song.combo > max_combo:
			max_combo = song.combo
		if bool(n.cpu):
			continue
		player_total += 1
		if int(n.state) == -1:
			early_missed += 1
			continue
		if int(n.state) == 1:
			already_one += 1
			continue
		var j = song.hit(float(n.t), int(n.lane), bool(n.rim))
		var js := "<null>" if j == null else String(j)
		judgments[js] = int(judgments.get(js, 0)) + 1
		if song.score < prev_score:
			stable = false
		prev_score = song.score
		if song.combo > max_combo:
			max_combo = song.combo
		if int(n.state) == 1:
			hits += 1
	song.advance(song.duration + END_GRACE + 1.0)
	check(song.ended, tag + " 理想打完后自动结束")
	check(early_missed == 0, tag + " advance 不应把音符抢判为漏（抢判 %d 个）" % early_missed)
	check(already_one == 0, tag + " 玩家音符击打前不应已是 state=1（%d 个）" % already_one)
	check(hits == player_total, tag + " 精确击打全部生效（%d/%d）" % [hits, player_total])
	check(judgments.size() == 1, tag + " 精确命中判定唯一稳定：%s" % str(judgments))
	var cjk := judgments.size() >= 1
	for k in judgments:
		if not _has_cjk(k):
			cjk = false
	check(cjk, tag + " 判定为中文：%s" % str(judgments.keys()))
	check(song.score > 0 and stable, tag + " 得分为正且不回退（score=%d）" % song.score)
	check(song.tickets >= 1 and song.tickets <= 8, tag + " 票号 1..8（实际 %d）" % song.tickets)
	var open_player := 0
	var cpu_open := 0
	var cpu_hit := 0
	for n in notes:
		if bool(n.cpu):
			if int(n.state) == 1:
				cpu_hit += 1
			elif int(n.state) == 0:
				cpu_open += 1
		elif int(n.state) != 1:
			open_player += 1
	check(open_player == 0, tag + " 打完后玩家音符全部 state=1（异常 %d 个）" % open_player)
	if int(mode_cpu.get(mode, 0)) == 0:
		check(song.combo == hits, tag + " 无 CPU 声部时应全连：combo=%d（命中 %d）" % [song.combo, hits])
		check(song.best == max_combo and song.best == song.combo, tag + " best=%d 与最高连击 %d 一致" % [song.best, max_combo])
	else:
		check(song.best >= song.combo and song.combo >= 0, tag + " best=%d ≥ combo=%d" % [song.best, song.combo])
		diff(cpu_open == 0, tag + " CPU 声部应全部自动演奏（%d 未结算，%d 已打）" % [cpu_open, cpu_hit])
	evidence("%s score=%d combo=%d best=%d tickets=%d CPU结算=%d/%d 判定=%s"
		% [tag, song.score, song.combo, song.best, song.tickets, cpu_hit, cpu_hit + cpu_open, str(judgments.keys())])


## 每个偏移量重新开局，在前 5 个玩家音符建立相同连击语境后，对第 6 个音符按偏移试探。
func _test_windows() -> void:
	print("-- [4] 判定窗口（逐偏移独立开局试探） --")
	var offs := [0.0, 0.04, 0.09, 0.15, 0.25, 0.4, -0.04, -0.09, -0.15, -0.25]
	var rows := []
	var exact_gain := -1
	var max_gain := -1
	var probe_index := 5
	for off in offs:
		var song = song_script.new()
		song.start(0, false)
		var player := []
		for n in song.notes:
			if not bool(n.cpu):
				player.append(n)
		if player.size() <= probe_index:
			evidence("窗口试探中止：玩家音符过少（%d）" % player.size())
			break
		for i in probe_index:
			var n = player[i]
			song.advance(float(n.t))
			if int(n.state) == 0:
				song.hit(float(n.t), int(n.lane), bool(n.rim))
		var n2 = player[probe_index]
		var t: float = float(n2.t) + float(off)
		if t < 0.0:
			t = 0.0
		song.advance(t)
		var state_before: int = int(n2.state)
		var before: int = song.score
		var j = song.hit(t, int(n2.lane), bool(n2.rim))
		var js := "<null>" if j == null else String(j)
		var gain: int = song.score - before
		rows.append({off = float(off), j = js, gain = gain, pre = state_before, post = int(n2.state), combo = int(song.combo)})
		if float(off) == 0.0:
			exact_gain = gain
		if gain > max_gain:
			max_gain = gain
	if rows.is_empty():
		check(false, "窗口试探未产生任何样本")
		return
	var tiers := {}
	for r in rows:
		evidence("  偏移 %ss 试前状态=%d 判定=%s 得分增量=%d 试后状态=%d 之后 combo=%d"
			% [_sgn(float(r.off)), int(r.pre), str(r.j), int(r.gain), int(r.post), int(r.combo)])
		tiers[r.j] = maxi(int(tiers.get(r.j, 0)), int(r.gain))
	var tier_lines := []
	for t_key in tiers:
		tier_lines.append("%s→增益%d" % [t_key, int(tiers[t_key])])
	evidence("判定分档（按得分增益）：%s" % "  ".join(tier_lines))
	check(exact_gain > 0, "窗口：精确命中得分增量为正（%d）" % exact_gain)
	check(exact_gain >= max_gain, "窗口：精确命中增益不低于任何偏移（精确=%d / 最高=%d）" % [exact_gain, max_gain])
	var miss_combo_ok := true
	for r in rows:
		if int(r.gain) == 0 and absf(float(r.off)) >= 0.25 and int(r.combo) != 0:
			miss_combo_ok = false
	diff(miss_combo_ok, "窗口：漏级击打后 combo 应清零")


func _test_interactions() -> void:
	print("-- [5] 重复击打 / 错槽 / 错鼓边 --")
	var song = song_script.new()
	song.start(0, false)
	var player := []
	for n in song.notes:
		if not bool(n.cpu):
			player.append(n)
	if player.size() < 4:
		check(false, "交互试探中止：玩家音符过少（%d）" % player.size())
		return
	var n0 = player[0]
	song.advance(float(n0.t))
	var before: int = song.score
	song.hit(float(n0.t), int(n0.lane), bool(n0.rim))
	var gain1: int = song.score - before
	song.hit(float(n0.t), int(n0.lane), bool(n0.rim))
	var gain2: int = song.score - before - gain1
	check(gain1 > 0 and gain2 == 0, "重复击打：首次增益 %d，重打不再计分（实际 %d）" % [gain1, gain2])
	check(int(n0.state) == 1, "重复击打：音符保持 state=1")
	var n1 = player[1]
	song.advance(float(n1.t))
	before = song.score
	song.hit(float(n1.t), 1 - int(n1.lane), bool(n1.rim))
	diff(int(n1.state) == 0 and song.score == before,
		"错槽：不应命中该音符（state=%d 分差=%d）" % [int(n1.state), song.score - before])
	var n2 = player[2]
	song.advance(float(n2.t))
	before = song.score
	song.hit(float(n2.t), int(n2.lane), not bool(n2.rim))
	diff(int(n2.state) == 0 and song.score == before,
		"错鼓边：不应命中该音符（state=%d 分差=%d）" % [int(n2.state), song.score - before])
	song.advance(song.duration + END_GRACE + 1.0)
	check(song.ended, "交互试探后正常自动结束")
	evidence("交互试探（仅击中 1 个音符）后 score=%d combo=%d best=%d tickets=%d"
		% [song.score, song.combo, song.best, song.tickets])


func _test_restarts() -> void:
	print("-- [6] 重复开局与重置 --")
	var song = song_script.new()
	var track_hashes := []
	var track_sizes := []
	var note_fps := []
	var cfgs := [[0, false], [1, false], [2, true]]
	for c in cfgs:
		song.start(int(c[0]), bool(c[1]))
		var zero_ok := true
		for n in song.notes:
			if int(n.state) != 0:
				zero_ok = false
				break
		var reset_ok: bool = song.score == 0 and song.combo == 0 and song.best == 0 \
			and song.tickets == 0 and not song.ended
		check(reset_ok and zero_ok and (song.track is AudioStreamWAV),
			"重复开局 %s easy=%s：分数票号连击与谱面状态全部重置" % [MODE_NAMES[int(c[0])], str(c[1])])
		track_hashes.append(int(hash(song.track.data)))
		track_sizes.append(int(song.track.data.size()))
		note_fps.append(_notes_fp(song.notes))
	var same_track: bool = track_hashes[0] == track_hashes[1] and track_hashes[1] == track_hashes[2]
	var same_fp: bool = note_fps[0] == note_fps[1] and note_fps[1] == note_fps[2]
	if track_sizes[0] > 0 and track_sizes[1] > 0 and track_sizes[2] > 0:
		diff(not same_track, "重复开局应生成新曲：三次 track 哈希相同 %s" % str(track_hashes))
	else:
		evidence("track 数据为空（渲染疑似失败），新曲随机性本次无法判定，待作者修复后复看")
	diff(not same_fp, "重复开局应生成新谱：三次谱面指纹相同")
	var fresh = song_script.new()
	fresh.start(0, false)
	if fresh.track != null and fresh.track.data.size() > 0:
		var fh := int(hash(fresh.track.data))
		diff(fh != int(track_hashes[0]), "新实例同配置开局 track 哈希与旧实例相同（随机性存疑：%d）" % fh)
	evidence("重复开局三次 track 哈希：%s（数据字节数 %s）" % [str(track_hashes), str(track_sizes)])


func _test_edges() -> void:
	print("-- [7] 边界试探（只要求不崩溃，行为仅记录） --")
	var song = song_script.new()
	var r1 = song.advance(1.0)
	var j1 = song.hit(1.0, 0, false)
	var s1 = song.strike(false)
	evidence("开局前试探：advance=%s hit=%s strike=%s"
		% [str(r1), str(j1), ("null" if s1 == null else "OK")])
	check(s1 != null, "开局前 strike 仍应返回音效")
	song.start(0, false)
	var j2 = song.hit(0.5, -1, false)
	var j3 = song.hit(0.5, 7, true)
	evidence("越界 lane 试探：lane=-1 → %s / lane=7 → %s" % [str(j2), str(j3)])
	var song2 = song_script.new()
	song2.start(5, false)
	var n_cnt := -1
	if song2.notes is Array:
		n_cnt = song2.notes.size()
	evidence("start(mode=5) 不崩溃：notes=%d duration=%s" % [n_cnt, str(song2.duration)])
	var song3 = song_script.new()
	song3.start(0, false)
	song3.advance(5.0)
	song3.advance(2.0)
	evidence("advance 时间回退（5.0 → 2.0）不崩溃，ended=%s score=%s" % [str(song3.ended), str(song3.score)])
