extends RefCounted

## 按需合成。河水逐簇起落，三只风铃共用相同的分音比例。
const KEYS := ["river", "token", "glass", "creak","bell0","bell1","bell2"]
const RATE := 24000


static func make(key: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12015
	var samples := PackedFloat32Array()
	var peak := 0.0
	match key:
		"river":
			_river(samples, rng)
			peak = 0.13
		"token":
			_token(samples, rng)
			peak = 0.62
		"glass":
			_glass(samples)
			peak = 0.36
		"creak":
			_creak(samples, rng)
			peak = 0.34
		"bell0","bell1","bell2":
			samples.resize(roundi(1.5*RATE))
			var hz: float = [880.0,587.33,739.99][int(key.right(1))]
			_tone(samples,0,hz,0.36,0.65)
			_tone(samples,0,hz*2.003,0.18,0.24)
			_tone(samples,0,hz*2.72,0.08,0.09)
			_tone(samples,0.016,hz*0.997,0.29,0.3)
			peak = 0.28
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


# 物体共振的一个分音。木片、罐口和风铃的高频分音先消散。
static func _tone(buffer: PackedFloat32Array, at: float, hz: float, decay: float, level: float) -> void:
	var start := roundi(at * RATE)
	var count := mini(buffer.size() - start, ceili(8.0 * decay * RATE))
	for i in count:
		var t := i / float(RATE)
		var wave := sin(TAU * t * hz)
		buffer[start + i] += level * wave * exp(-t / decay) * minf(1.0, t * 1400)


static func _river(buffer: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	buffer.resize(16 * RATE)
	# 相邻的波浪有时成对拍岸。留出较长的回落间隔，循环点放在最后一股水退尽之后。
	for at: float in [0.12, 1.07, 2.84, 4.24, 4.98, 7.08, 8.23, 9.63, 11.85, 12.54, 14.51]:
		var level := rng.randf_range(0.57, 1.0)
		var duration := rng.randf_range(0.56, 0.94)
		# 水涌上浅滩，由一群短促的低频共振叠出波头，随后逐渐散开。
		for i in 86:
			var u := rng.randf()
			var swell := smoothstep(0.0, 0.32, u) * (1.0 - u * u)
			var hz := rng.randf_range(108, 405) + 130 * u
			var t := at + duration * u * (0.35 + 0.65 * u)
			_bubble(buffer, t, hz, rng.randf_range(1.2, 2.8), level * swell)
		# 薄水退回石缝，略迟一点才听见几小簇较轻的水珠。
		for i in 6:
			var start := at + duration * rng.randf_range(0.15, 0.95)
			var pitch := rng.randf_range(390, 995)
			for j in rng.randi_range(7, 12):
				var t := rng.randf()
				var hz := pitch * rng.randf_range(0.82, 1.55)
				_bubble(buffer, start + t * t * 0.24, hz, rng.randf_range(3, 6), level * (0.56 - t * 0.39))
	# 两波之间只剩零星涓流。水珠有各自的起止，不铺持续的噪声底。
	for i in 560:
		var at := rng.randf_range(0.03, 15.78)
		var hz := 245 + 1180 * pow(rng.randf(), 2)
		_bubble(buffer, at, hz, rng.randf_range(3, 6), rng.randf_range(0.04, 0.21))


static func _bubble(buffer: PackedFloat32Array, at: float, hz: float, cycles: float, level: float) -> void:
	# 越小的气泡音高越高，散得也越快。振幅先柔和升起，气泡收缩时频率略微上扬。
	var start := roundi(at * RATE)
	var life := cycles * RATE / hz
	var loss := exp(-1.0 / life)
	var phase := 0.0
	var step := TAU * hz / RATE
	var rise := 0.085 * step / life
	var envelope := 1.0
	for i in mini(ceili(6 * life), buffer.size() - start):
		buffer[start + i] += level * envelope * (1.0 - envelope * envelope) * sin(phase)
		phase += step
		step += rise
		envelope *= loss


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
