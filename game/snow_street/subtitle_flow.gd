extends RefCounted
## 字幕逐字柔和淡入（纯 UI 动效、RefCounted、无节点与计时器，不自跑）。
## 调用方先把完整句子写进 label.text，再调用 show_line(...)；每帧由场景外部调用 tick(dt)。
## label.text 始终保留全文：visible_characters_behavior 用 VC_CHARS_AFTER_SHAPING，
## visible_characters 只放行已经开始出现的字，再借小范围透明度 shader 给正在淡入的几个字
## 按 get_character_bounds 的包围盒单独调透明度，首帧起折行、位置与控件尺寸即固定。

const InkShader: Shader = preload("res://snow_street/subtitle_ink.gdshader")

# 与 subtitle_ink.gdshader 中数组长度一致。
const MAX_FADE := 32

const CJK_STEP := 0.06
const LATIN_STEP := 0.034
const DIGIT_STEP := 0.038
const SPACE_STEP := 0.018
const PUNCT_STEP := 0.045
const FADE_TIME := 0.15 # 每个字淡入过渡 0.15 秒（在 0.13~0.17 内）

# 标点后额外停顿（叠加在字间隔上）。
const PAUSE_COMMA := 0.14
const PAUSE_STOP := 0.22
const PAUSE_ASCII_STOP := 0.12
const PAUSE_LINE := 0.10

var _label: Label = null
var _mat: ShaderMaterial = null
var _prev_material: Material = null
var _prev_vc_behavior: int = TextServer.VC_CHARS_BEFORE_SHAPING
var _attached := false
var _revealing := false

var _sentence := ""
var _role := ""
var _elapsed := 0.0
var _total_time := 0.0
var _fade_time := FADE_TIME
var _starts := PackedFloat32Array()
var _prefix := 0
var _started_count := 0
var _done_count := 0
var _rects := PackedVector4Array()
var _alphas := PackedFloat32Array()


func _init() -> void:
	_rects.resize(MAX_FADE)
	_alphas.resize(MAX_FADE)


func show_line(label: Label, sentence: String, role: String, reduced: bool, budget: float = 0.0) -> void:
	if not is_instance_valid(label):
		_release_display()
		_label = null
		_sentence = sentence
		_role = role
		return

	var same := is_instance_valid(_label) and label == _label and sentence == _sentence and role == _role
	if same:
		if reduced and _attached:
			_release_display()
		return

	# 文本、角色或 Label 实例变化才重新起句；先把上一个 Label 的临时显示状态释放干净。
	_release_display()
	_label = label
	_sentence = sentence
	_role = role

	if reduced or sentence.is_empty():
		label.visible_characters = -1
		return

	_build_timing(budget)
	if _starts.is_empty() or _total_time <= 0.0:
		label.visible_characters = -1
		return

	_prev_material = label.material
	_prev_vc_behavior = label.visible_characters_behavior
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = InkShader
	label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	label.material = _mat
	_attached = true
	_revealing = true
	_elapsed = 0.0
	_started_count = _prefix
	_done_count = _prefix
	_apply()


func tick(dt: float) -> void:
	if not _revealing:
		return
	if not is_instance_valid(_label):
		_attached = false
		_revealing = false
		return
	# Label 被外部直接改作新文本时，不强改它的 text，干净退出并显示当前全文。
	if _label.text != _sentence:
		_release_display()
		return
	if is_nan(dt) or is_inf(dt):
		return
	_elapsed += maxf(0.0, dt)
	if _elapsed >= _total_time:
		_release_display()
		return
	_apply()


func finish() -> bool:
	var was := is_revealing()
	if _attached:
		_release_display()
	return was


func is_revealing() -> bool:
	return _revealing and is_instance_valid(_label)


func _release_display() -> void:
	if _attached and is_instance_valid(_label):
		if _label.material == _mat:
			_label.material = _prev_material
		_label.visible_characters_behavior = _prev_vc_behavior
		_label.visible_characters = -1
	_attached = false
	_revealing = false
	_started_count = 0
	_done_count = 0
	_elapsed = 0.0
	if _mat != null:
		_mat.set_shader_parameter("fade_count", 0)


func _apply() -> void:
	if not is_instance_valid(_label):
		return
	var n := _starts.size()
	var t_now := _elapsed
	# _starts 单调不减，游标只向前推进，每帧不做全句扫描。
	while _started_count < n and _starts[_started_count] <= t_now + 0.000001:
		_started_count += 1
	while _done_count < _started_count and t_now >= _starts[_done_count] + _fade_time - 0.000001:
		_done_count += 1

	if _label.visible_characters != _started_count:
		_label.visible_characters = _started_count

	var pad := _bounds_pad()
	var slot := 0
	for i in range(_done_count, _started_count):
		if slot >= MAX_FADE:
			break
		var r := _label.get_character_bounds(i)
		if r.size.x <= 0.01 or r.size.y <= 0.01:
			continue
		var u := clampf((t_now - _starts[i]) / maxf(_fade_time, 0.0001), 0.0, 1.0)
		var alpha := u * u * (3.0 - 2.0 * u)
		if alpha >= 0.999:
			continue
		_rects[slot] = Vector4(r.position.x - pad, r.position.y - pad, r.size.x + pad * 2.0, r.size.y + pad * 2.0)
		_alphas[slot] = alpha
		slot += 1

	if _mat != null:
		_mat.set_shader_parameter("fade_count", slot)
		_mat.set_shader_parameter("fade_rects", _rects)
		_mat.set_shader_parameter("fade_alphas", _alphas)


# 仅在有描边/阴影时外扩包围盒，默认无描边阴影时相邻字符盒严格无缝拼接、不互相压暗边缘。
func _bounds_pad() -> float:
	var pad := 0.0
	if _label.get_theme_constant("outline_size") > 0:
		pad += float(_label.get_theme_constant("outline_size"))
	if _label.get_theme_color("font_shadow_color").a > 0.001:
		pad += maxf(absf(float(_label.get_theme_constant("shadow_offset_x"))), absf(float(_label.get_theme_constant("shadow_offset_y"))))
	return pad


func _build_timing(budget: float) -> void:
	# 头顶对白和厨房邀约把名字写在正文前。名字与提示同时出现。
	_prefix = 0
	if not _role.is_empty() and (_sentence.begins_with(_role + "　") or _sentence.begins_with(_role + "   ")):
		_prefix = _role.length()
		while _prefix < _sentence.length() and _sentence[_prefix] in [" ", "　"]:
			_prefix += 1
	var n := _sentence.length()
	_starts.resize(n)
	_total_time = 0.0
	if _prefix >= n:
		return
	var pace := 1.10 if _role == "Nobi" else 1.0
	var cursor := 0.0
	var shortest := FADE_TIME
	for i in range(_prefix, n):
		_starts[i] = cursor
		if i + 1 < n:
			var gap := _step_after(i) * pace
			shortest = minf(shortest, gap)
			cursor += gap

	# 同一镜头中的短促接话也要在下句前读完。
	_fade_time = FADE_TIME
	if budget > 0.0 and is_finite(budget) and cursor + _fade_time > budget:
		_fade_time = minf(FADE_TIME, budget * 0.5)
		if cursor > 0.0:
			var factor := (budget - _fade_time) / cursor
			for i in range(_prefix, n):
				_starts[i] *= factor
			shortest *= factor
			cursor *= factor
	_fade_time = minf(_fade_time, shortest * float(MAX_FADE - 1))
	_total_time = cursor + _fade_time


func _step_after(idx: int) -> float:
	var c := _sentence.unicode_at(idx)
	var base := PUNCT_STEP
	if c == 0x20 or c == 0x09:
		base = SPACE_STEP
	elif (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
		base = LATIN_STEP
	elif c >= 48 and c <= 57:
		base = DIGIT_STEP
	elif (c >= 0x4E00 and c <= 0x9FFF) or (c >= 0x3400 and c <= 0x4DBF) or (c >= 0x3040 and c <= 0x30FF) or (c >= 0xAC00 and c <= 0xD7AF):
		base = CJK_STEP
	elif c >= 0x2E80:
		base = 0.05

	# 省略号、破折号与连续标点连着出现，停顿只放在最后。
	if idx + 1 < _sentence.length() and _sentence[idx] in ["…", "—", "！", "？"] and _sentence[idx + 1] in ["…", "—", "！", "？"]:
		return PUNCT_STEP
	if c == 0x0A:
		return base + PAUSE_LINE
	if c == 0x2C or c == 0x3B or c == 0x3A or c == 0x3001 or c == 0xFF0C or c == 0xFF1B or c == 0xFF1A:
		return base + PAUSE_COMMA
	if c == 0x3002 or c == 0xFF01 or c == 0xFF1F or c == 0x2026 or c == 0xFF5E or c == 0x2014 or c == 0x301C:
		return base + PAUSE_STOP
	if c == 0x21 or c == 0x3F:
		return base + PAUSE_STOP
	if c == 0x2E:
		# 英文省略号 "..." 不把每个点都按整句停顿拉长。
		if (idx > 0 and _sentence.unicode_at(idx - 1) == 0x2E) or (idx + 1 < _sentence.length() and _sentence.unicode_at(idx + 1) == 0x2E):
			return base + 0.04
		return base + PAUSE_ASCII_STOP
	if c == 0x7E:
		return base + PAUSE_ASCII_STOP
	return base
