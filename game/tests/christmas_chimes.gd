extends SceneTree

## 圣诞小屋声音模块的无窗口核验，覆盖 res://christmas/chimes.gd。
## 只读合成出来的采样，并用 Dummy 驱动抓总线混音；不出声、不出图、不写存档。
## 运行：Godot --headless --audio-driver Dummy --path game --script res://tests/christmas_chimes.gd

const SOURCE := "res://christmas/chimes.gd"
const KEYS := ["select", "light_on", "light_off", "coat", "bite", "shutter", "door", "invite"]
## 源码里出现这些字样就等于读了外部文件、联网或开了线程。
const FORBIDDEN := ["res://", "user://", "load(", "preload(", "ResourceLoader", "FileAccess",
	"DirAccess", "HTTP", "StreamPeer", "Thread", "OS.", "AudioStreamGenerator"]
const SILENCE := 0.002   # 混音峰值低于它算无声
const STEP := 0.05       # 轮询间隔（秒）
const SETTLE := 0.3      # 切换开关后等淡变和混音缓冲走完

var checks := 0
var failed := 0
var chimes
var capture: AudioEffectCapture
var warmed_count := 0
var rate := 0
var edge := 0
var voices := 0
var rest := 0.0
var start_delay := 0.0
var resume_delay := 0.0
var cues: Array = []
var peaks := {}


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)


func _run() -> void:
	var script := load(SOURCE) as Script if ResourceLoader.exists(SOURCE) else null
	check(script != null and script.can_instantiate(), "chimes.gd 可加载且可实例化")
	if script == null or not script.can_instantiate():
		await _finish()
		return
	_read_constants(script)
	_check_api(script)
	_check_source()
	await _check_runtime(script)
	await _finish()


func _finish() -> void:
	if is_instance_valid(chimes):
		chimes.queue_free()
	if capture != null:
		AudioServer.remove_bus_effect(0, 0)
	# 等音频线程收完停止后的混音缓冲，避免播放实例随进程退出。
	await create_timer(0.15).timeout
	print("Christmas chimes: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


# ───────────────────────── 静态部分 ─────────────────────────

func _read_constants(script: Script) -> void:
	var map := script.get_script_constant_map()
	rate = int(map.get("RATE", 0))
	edge = int(map.get("EDGE", 0))
	voices = int(map.get("VOICES", 0))
	rest = float(map.get("REST", 0.0))
	start_delay = float(map.get("START_DELAY", 0.0))
	resume_delay = float(map.get("RESUME_DELAY", 0.0))
	cues = map.get("CUES", [])
	peaks = map.get("PEAK", {})
	check(rate >= 16000 and rate <= 48000, "采样率 %d Hz 适合手机" % rate)
	check(edge >= 16, "首尾保险淡变 %d 个采样" % edge)
	check(cues == KEYS, "登记的音效正好是约定的八段")
	check(voices >= 2, "同时可响的音效路数 %d" % voices)
	check(rest >= 5.0, "两段音乐之间留白 %.0f 秒" % rest)
	for key in KEYS + ["music_a", "music_b"]:
		check(peaks.has(key) and float(peaks[key]) > 0.0 and float(peaks[key]) <= 0.2,
			"%s 的目标峰值 %.2f，音量克制" % [key, float(peaks.get(key, 0.0))])


func _check_api(script: Script) -> void:
	var probe = script.new()
	for method in ["cue", "sound_enabled", "music_enabled", "is_music_playing", "busy", "stream_of"]:
		check(probe.has_method(method), "模块提供 %s()" % method)
	check(probe.has_signal("warmed"), "模块提供 warmed 信号")
	check(probe.sound_on and probe.music_on, "声音和音乐默认开启")
	check(not probe.is_inside_tree() and not probe.is_music_playing(), "未加入场景前不播放")
	probe.cue("select")
	check(probe.stream_of("select") == null, "未加入场景前触发音效不合成、不报错")
	# 模块在 _ready 之前就建好了音乐播放器。没进过场景树的实例直接释放，这个播放器不是子节点，
	# 会漏在内存里（退出时报 2 个 ObjectDB 实例）。收尾先挂进场景树让 _ready 收编它，再整体释放。
	root.add_child(probe)
	probe.free()


func _check_source() -> void:
	var text := FileAccess.get_file_as_string(SOURCE)
	check(not text.is_empty(), "读得到 chimes.gd 源码")
	for word in FORBIDDEN:
		check(text.find(word) == -1, "源码不含 %s，不读外部文件、不联网、不开线程" % word)


# ───────────────────────── 运行部分 ─────────────────────────

func _check_runtime(script: Script) -> void:
	check(AudioServer.get_driver_name() == "Dummy", "音频驱动为 Dummy，全程不出声")
	capture = AudioEffectCapture.new()
	capture.buffer_length = 1.5
	AudioServer.add_bus_effect(0, capture)

	chimes = script.new()
	chimes.warmed.connect(func() -> void: warmed_count += 1)
	var t0 := Time.get_ticks_usec()
	root.add_child(chimes)
	var add_ms := (Time.get_ticks_usec() - t0) / 1000.0
	check(add_ms < 50.0, "add_child 立即返回（%.1f 毫秒），合成不占启动" % add_ms)
	check(chimes.sound_on and chimes.music_on, "加入场景后声音和音乐默认开启")
	check(chimes.busy(), "开局素材排队分片合成，没有一次算完")
	check(not chimes.is_music_playing(), "音乐按入场延迟稍后才开始")

	# 还没轮到 invite：当场补完这一段再播放。
	t0 = Time.get_ticks_usec()
	chimes.cue("invite")
	var demand_ms := (Time.get_ticks_usec() - t0) / 1000.0
	check(chimes.stream_of("invite") != null, "排在后面的音效被提前触发时当场合成")
	check(demand_ms < 250.0, "当场合成一段音效 %.1f 毫秒" % demand_ms)

	# 等队列清空，记下合成期间最慢的一帧。
	var worst := 0
	var last := Time.get_ticks_usec()
	var deadline := Time.get_ticks_msec() + 20000
	while chimes.busy() and Time.get_ticks_msec() < deadline:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
	check(not chimes.busy(), "分片合成在 20 秒内清空队列")
	check(worst < 100000, "合成期间最慢一帧 %.1f 毫秒" % (worst / 1000.0))
	check(warmed_count >= 1, "队列清空时发出 warmed")

	for key in KEYS:
		_check_stream(key, chimes.stream_of(key), 0.1, 2.0)
	_check_stream("music_a", chimes.stream_of("music_a"), 8.0, 9.5)

	# 先让开场的音效放完，再听音乐。
	await _settle(1.6)
	var started := await _wait_until(func() -> bool: return chimes.is_music_playing(), start_delay + 3.0)
	check(started, "音乐在入场延迟后自己开始")
	var music_peak := await _listen(1.5)
	check(music_peak > 0.05 and music_peak < 0.3, "音乐在混音里可闻且不响（峰值 %.3f）" % music_peak)
	var ended := await _wait_until(func() -> bool: return not chimes.is_music_playing(), 12.0)
	check(ended, "第一段音乐自然结束")
	await _settle(SETTLE)
	_clear()
	check(capture.get_frames_available() == 0, "量留白前清空抓取缓存")
	var gap_peak := await _listen(3.5)
	check(gap_peak < SILENCE, "两段之间留白无声（峰值 %.4f）" % gap_peak)
	check(not chimes.is_music_playing(), "留白期间音乐没有接着响")
	var second := await _wait_until(func() -> bool: return chimes.stream_of("music_b") != null, 5.0)
	check(second, "第一段放完才备第二段，不是连续循环")
	_check_stream("music_b", chimes.stream_of("music_b"), 8.0, 9.5)

	# 只关音乐：音效照常。
	chimes.music_enabled(false)
	check(not chimes.music_on and chimes.sound_on, "music_enabled(false) 只关音乐")
	await _settle(SETTLE)
	_clear()
	check(await _listen(0.4) < SILENCE, "关音乐后混音无声")
	chimes.cue("select")
	var sfx_peak := await _listen(0.3)
	check(sfx_peak > 0.03 and sfx_peak < 0.3, "关音乐后音效照常响（峰值 %.3f）" % sfx_peak)
	await _settle(0.6)
	chimes.music_enabled(true)
	check(await _wait_until(func() -> bool: return chimes.is_music_playing(), resume_delay + 3.0),
		"重新打开音乐后从下一段继续")

	# 静音：音乐跟着收，音效不再响。
	chimes.sound_enabled(false)
	check(not chimes.sound_on and chimes.music_on, "sound_enabled(false) 只动总开关")
	check(await _wait_until(func() -> bool: return not chimes.is_music_playing(), 2.0),
		"静音时音乐跟着淡出")
	await _settle(SETTLE)
	_clear()
	chimes.cue("door")
	check(await _listen(0.4) < SILENCE, "静音时触发音效没有声音")
	chimes.sound_enabled(true)
	check(chimes.sound_on and chimes.music_on, "取消静音后两个开关都回到开")
	check(await _wait_until(func() -> bool: return chimes.is_music_playing(), resume_delay + 3.0),
		"取消静音后音乐恢复")

	# 八段连发叠在音乐上：四路占满后新的不抢占，混音不削波。
	await _settle(0.2)
	_clear()
	for key in ["door", "light_on", "shutter", "invite", "light_off", "coat", "bite", "select"]:
		chimes.cue(key)
	var burst := await _listen(1.5)
	check(burst > 0.15 and burst < 0.9, "八段连发叠在音乐上不削波（峰值 %.3f）" % burst)

	# 运行时合成：没有外部资源，只有播放器子节点。
	check(chimes.get_child_count() == voices + 1, "子节点只有 %d 路音效和一路音乐" % voices)
	for child in chimes.get_children():
		check(child is AudioStreamPlayer, "子节点是 AudioStreamPlayer")
		if child.stream != null:
			check(child.stream.resource_path.is_empty(), "播放的音频没有外部资源路径")


# ───────────────────────── 采样检查 ─────────────────────────

func _check_stream(key: String, stream, min_seconds: float, max_seconds: float) -> void:
	check(stream is AudioStreamWAV, "%s 已合成为 AudioStreamWAV" % key)
	if not (stream is AudioStreamWAV):
		return
	check(stream.format == AudioStreamWAV.FORMAT_16_BITS and not stream.stereo and stream.mix_rate == rate,
		"%s 为 %d Hz、16 位单声道" % [key, rate])
	check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s 只播放一次，不循环" % key)
	check(stream.resource_path.is_empty(), "%s 是运行时合成，没有外部资源路径" % key)
	var pcm: PackedByteArray = stream.data
	var count := pcm.size() >> 1
	check(pcm.size() > 0 and pcm.size() % 2 == 0, "%s 采样数据完整" % key)
	if count < edge * 4:
		return
	var seconds := float(count) / rate
	check(seconds >= min_seconds and seconds <= max_seconds, "%s 时长 %.2f 秒" % [key, seconds])

	var peak := 0
	var total := 0.0
	for i in count:
		var v := pcm.decode_s16(i * 2)
		peak = maxi(peak, absi(v))
		total += float(v) * float(v)
	check(peak > 0 and peak < 32767, "%s 有声音且未削波" % key)
	var peak_f := peak / 32767.0
	var rms := sqrt(total / count) / 32767.0
	var target := float(peaks.get(key, 0.0))
	check(peak_f <= target + 0.005, "%s 不超过设定峰值 %.3f（实际 %.3f）" % [key, target, peak_f])
	check(peak_f >= target * 0.5, "%s 达到设定音量的一半以上（实际 %.3f）" % [key, peak_f])
	check(rms >= 0.003, "%s 听得出声音（均方根 %.4f）" % [key, rms])
	var crest := linear_to_db(peak_f / maxf(rms, 0.000001))
	check(crest >= 3.0 and crest <= 30.0, "%s 动态范围 %.1f dB" % [key, crest])

	# 首尾各有保险淡变：采样不得超过「设定峰值 × 淡变曲线」。
	var limit := roundi(target * 32767.0)
	var over := 0
	for i in edge:
		var bound := roundi(limit * smoothstep(0.0, float(edge), float(i))) + 3
		if absi(pcm.decode_s16(i * 2)) > bound:
			over += 1
	check(over == 0, "%s 起音从零淡入，没有爆音" % key)
	over = 0
	for i in range(count - edge, count):
		var bound := roundi(limit * smoothstep(0.0, float(edge), float(count - 1 - i))) + 3
		if absi(pcm.decode_s16(i * 2)) > bound:
			over += 1
	check(over == 0, "%s 收尾淡出到零，没有爆音" % key)
	check(absi(pcm.decode_s16(0)) <= 2 and absi(pcm.decode_s16((count - 1) * 2)) <= 2,
		"%s 首尾采样落在零附近" % key)

	# 尾音平滑收掉：最后 20 毫秒已经衰减，最后 5 毫秒不比前 5 毫秒响。
	var window := roundi(0.02 * rate)
	var tail_peak := 0
	for i in range(count - window, count):
		tail_peak = maxi(tail_peak, absi(pcm.decode_s16(i * 2)))
	check(tail_peak <= peak * 0.25, "%s 最后 20 毫秒已衰减到峰值的 %.0f%%" % [key, 100.0 * tail_peak / peak])
	var half := roundi(0.005 * rate)
	var last_rms := _window_rms(pcm, count - half, count)
	var before_rms := _window_rms(pcm, count - half * 2, count - half)
	check(last_rms <= before_rms * 1.05 + 0.0005, "%s 尾音逐段收小，没有回弹" % key)
	print("  %s：%.2f 秒，峰值 %.3f，均方根 %.4f，动态 %.1f dB，尾峰 %.0f%%"
		% [key, seconds, peak_f, rms, crest, 100.0 * tail_peak / peak])


func _window_rms(pcm: PackedByteArray, from: int, to: int) -> float:
	var total := 0.0
	for i in range(from, to):
		var v := pcm.decode_s16(i * 2)
		total += float(v) * float(v)
	return sqrt(total / maxf(to - from, 1)) / 32767.0


# ───────────────────────── 听混音 ─────────────────────────

## AudioEffectCapture 的环形缓冲满了只会丢掉新帧，旧帧一直留着。
## 所以等待期间要随手抓走，量「应该无声」的窗口之前要先清空。
func _clear() -> void:
	capture.clear_buffer()


func _drain() -> float:
	var frames := capture.get_frames_available()
	if frames <= 0:
		return 0.0
	var peak := 0.0
	for frame in capture.get_buffer(frames):
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	return peak


func _listen(seconds: float) -> float:
	var peak := 0.0
	var deadline := Time.get_ticks_msec() + roundi(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		peak = maxf(peak, _drain())
		await create_timer(STEP).timeout
	return maxf(peak, _drain())


func _settle(seconds: float) -> void:
	await create_timer(seconds).timeout
	_drain()


func _wait_until(condition: Callable, limit: float) -> bool:
	var deadline := Time.get_ticks_msec() + roundi(limit * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		_drain()
		await create_timer(STEP).timeout
	return condition.call()
