extends RefCounted

## 旧船的四种原声音效。按需生成一次，多个播放器可以共用同一条音频。
const KEYS := ["river", "token", "glass", "creak"]
const RATE := 24000


static func make(key: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12015
	var samples := PackedFloat32Array()
	var peak := 0.0
	match key:
		"river":
			_river(samples, rng)
			peak = 0.14
		"token":
			_token(samples, rng)
			peak = 0.62
		"glass":
			_glass(samples)
			peak = 0.36
		"creak":
			_creak(samples, rng)
			peak = 0.34
		_:
			push_error("未知的旧船音效 " + key)
			return null

	var maximum := 0.0
	for value in samples:
		maximum = maxf(maximum, absf(value))
	var scale := 32767.0 * peak / maxf(maximum, 0.0001)
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	# 抹平首尾各 1 毫秒，首次播放从零开始，截断极小的尾音时也没有台阶。
	for i in samples.size():
		var edge := mini(i, samples.size() - 1 - i)
		var gain := smoothstep(0.0, RATE * 0.001, edge)
		pcm.encode_s16(i * 2, roundi(samples[i] * scale * gain))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = pcm
	if key == "river":
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size()
	return stream


# 物体共振的一个分音。频率可随时间滑动，用于水泡破裂时短促的上扬。
static func _tone(buffer: PackedFloat32Array, at: float, hz: float, decay: float,
		level: float, slide := 0.0) -> void:
	var start := roundi(at * RATE)
	var count := mini(buffer.size() - start, ceili(8.0 * decay * RATE))
	for i in count:
		var t := i / float(RATE)
		var wave := sin(TAU * t * (hz + 0.5 * slide * t))
		buffer[start + i] += level * wave * exp(-t / decay) * minf(1.0, t * 1400)


static func _river(buffer: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var length := 7 * RATE
	var overlap := roundi(0.6 * RATE)
	buffer.resize(length + overlap)
	# 同一股水流分成低处的涌动和拍过船帮的细碎水声，响度各自起伏。
	var bass := 0.0
	var mid := 0.0
	var high := 0.0
	for i in buffer.size():
		var t := i / float(RATE)
		var noise := rng.randf_range(-1.0, 1.0)
		bass += (noise - bass) * 0.023
		mid += (noise - mid) * 0.105
		high += (noise - high) * 0.42
		var swell := 0.83 + 0.17 * sin(t * 3.6) + 0.11 * sin(t * 5.7)
		var ripple := 0.16 + 0.04 * sin(t * 6.7) + 0.04 * sin(t * 9.4)
		buffer[i] = (mid - bass) * swell + (high - mid) * ripple
	# 水泡大小不同，大泡偏低且余音稍长。
	for i in 540:
		var at := rng.randf_range(0.0, buffer.size() / float(RATE))
		var hz := 310.0 + 1630.0 * pow(rng.randf(), 2.0)
		var decay := 7.0 / hz
		var level := rng.randf_range(0.025, 0.16) * (1.0 + 0.35 * sin(4.5 * at))
		_tone(buffer, at, hz, decay, level, 0.08 * hz / decay)
	# 用额外生成的尾段与开头等功率交叉淡化，循环点的前后取自连续的采样。
	for i in overlap:
		var angle := PI * 0.5 * i / overlap
		buffer[i] = buffer[length + i] * cos(angle) + buffer[i] * sin(angle)
	buffer.resize(length)


static func _token(buffer: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	buffer.resize(roundi(0.86 * RATE))
	# 木片先弹跳，再沿边缘滚动，掉进缝里时只剩船板的闷响。
	var at := 0.01
	var gap := 0.175
	var level := 1.0
	while at < 0.56:
		var pitch := rng.randf_range(0.94, 1.06)
		_tone(buffer, at, 284.0, 0.026, level * 0.44)
		_tone(buffer, at, 836.0 * pitch, 0.016, level)
		_tone(buffer, at, 2010.0 * pitch, 0.008, level * 0.62)
		_tone(buffer, at, 3520.0 * pitch, 0.003, level * 0.32)
		at += gap
		gap = maxf(0.013, gap * 0.67)
		level *= 0.8
	_tone(buffer, 0.64, 196.0, 0.029, 0.35)
	_tone(buffer, 0.64, 516.0, 0.014, 0.23)


static func _glass(buffer: PackedFloat32Array) -> void:
	buffer.resize(roundi(1.12 * RATE))
	# 罐口两处接近的共振频率让尾音轻轻起伏，碰撞瞬间的高频先消散。
	_tone(buffer, 0.006, 522, 0.028, 0.48)
	_tone(buffer, 0.006, 1242, 0.142, 0.73)
	_tone(buffer, 0.006, 1246, 0.116, 0.25)
	_tone(buffer, 0.006, 2378, 0.076, 0.36)
	_tone(buffer, 0.006, 3640, 0.032, 0.24)
	_tone(buffer, 0.006, 5316, 0.005, 0.19)


static func _creak(buffer: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	buffer.resize(roundi(0.96 * RATE))
	# 两块船板受力时反复咬住、滑开。间隔随压力变化，松开时再响一小声。
	for part in 2:
		var start := 0.01 if part == 0 else 0.56
		var duration := 0.48 if part == 0 else 0.23
		var at := start
		while at < start + duration:
			var phase := (at - start) / duration
			var bend := sin(PI * phase)
			var rate := 62.0 + 118.0 * bend - 41.0 * phase if part == 0 else 92.0 - 49.0 * phase
			var level := bend * rng.randf_range(0.52, 1.0) * (1.0 if part == 0 else 0.56)
			_tone(buffer, at, 182, 0.021, level)
			_tone(buffer, at, 468, 0.011, level * 0.74)
			_tone(buffer, at, 913, 0.007, level * 0.5)
			_tone(buffer, at, 1740, 0.003, level * 0.19)
			at += rng.randf_range(0.87, 1.13) / rate
