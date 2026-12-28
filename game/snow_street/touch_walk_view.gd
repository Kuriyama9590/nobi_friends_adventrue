extends Control
## 雪灯街坊触屏行走视图。纯视觉，不处理输入；暴露的圆心与半径使用 InputEvent.position 坐标。

const CREAM := Color("fff6e2")
const KNOB_PRESS := Color("ffe7b5")
const GOLD := Color("f2c45a")
const GOLD_DARK := Color("b57a28")
const PINE := Color("285f52")
const PINE_DARK := Color("173f36")
const BERRY := Color("b8323c")
const BERRY_LIGHT := Color("d4494e")
const BERRY_DARK := Color("7f202b")
const SHADOW := Color(0.07, 0.11, 0.10, 0.32)
const FONT_A := preload("res://snow_street/diary/ChillRoundF.res")
const FONT_B := preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")

var stick_center := Vector2.ZERO
var stick_radius := 88.0
var run_center := Vector2.ZERO
var run_radius := 58.0

var _ui = null
var _axis := Vector2.ZERO
var _running := false
var _enabled := false
var _font_cache: Font = null
var _layout_ready := false
var _last_vs := Vector2.ZERO
var _last_safe := Rect2()
var _last_blocks: Array[Rect2] = []
var _button_cache: Array = []
var _buttons_scan_ms := 0
var _ui_layout_sig := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


## 挂到 ui（CanvasLayer）后调用一次。
func setup(ui) -> void:
	_ui = ui
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	position = Vector2.ZERO
	size = _viewport_size(ui)
	_layout_ready = false
	queue_redraw()


## enabled 为 false 时整体隐藏；axis 驱动摇杆方向与按下态，running 驱动跑步键按住态。
func refresh(ui, axis: Vector2, running: bool, enabled: bool) -> void:
	if ui != null and is_instance_valid(ui):
		_ui = ui
	var vs := _viewport_size(ui)
	if position != Vector2.ZERO:
		position = Vector2.ZERO
	if size != vs:
		size = vs

	var short_side := minf(vs.x, vs.y)
	var next_stick_r := clampf(short_side * 0.108, 68.0, 104.0)
	var next_run_r := clampf(short_side * 0.072, 48.0, 70.0)
	var safe := _safe_rect(vs)
	var blocks := _collect_blockers(vs)
	var layout_changed := not _layout_ready or vs != _last_vs or safe != _last_safe or blocks != _last_blocks or next_stick_r != stick_radius or next_run_r != run_radius
	stick_radius = next_stick_r
	run_radius = next_run_r
	if layout_changed:
		_place_controls(safe, blocks)
		_last_vs = vs
		_last_safe = safe
		_last_blocks = blocks.duplicate()
		_layout_ready = true

	var clean_axis := axis if axis.is_finite() else Vector2.ZERO
	clean_axis = clean_axis.limit_length(1.0)
	var needs_redraw := layout_changed or clean_axis != _axis or running != _running or enabled != _enabled
	_axis = clean_axis
	_running = running
	_enabled = enabled
	if visible != enabled:
		visible = enabled
	if needs_redraw:
		queue_redraw()


func _viewport_size(ui) -> Vector2:
	if ui != null and is_instance_valid(ui) and ui.get_viewport() != null:
		var r: Rect2 = ui.get_viewport().get_visible_rect()
		if r.size.is_finite() and r.size.x >= 32.0 and r.size.y >= 32.0:
			return r.size
	if is_inside_tree():
		var own_rect := get_viewport_rect()
		if own_rect.size.x >= 32.0 and own_rect.size.y >= 32.0:
			return own_rect.size
	return Vector2(1280.0, 800.0)


func _safe_rect(vs: Vector2) -> Rect2:
	var pad := 24.0
	var top := 0.0
	var bottom := 0.0
	if _ui != null and is_instance_valid(_ui) and "touch" in _ui and _ui.touch != null:
		var t = _ui.touch
		if "pad" in t:
			pad = maxf(pad, float(t.pad))
		if "safe_top" in t:
			top = maxf(0.0, float(t.safe_top))
		if "safe_bottom" in t:
			bottom = maxf(0.0, float(t.safe_bottom))
	elif OS.has_feature("mobile"):
		var safe_area := DisplayServer.get_display_safe_area()
		var screen_size := DisplayServer.screen_get_size()
		if safe_area.has_area() and screen_size.x > 0 and screen_size.y > 0:
			pad = maxf(pad, maxf(safe_area.position.x, screen_size.x - safe_area.end.x) * vs.x / screen_size.x + 12.0)
			top = safe_area.position.y * vs.y / screen_size.y
			bottom = (screen_size.y - safe_area.end.y) * vs.y / screen_size.y
	pad = minf(pad, vs.x * 0.2)
	top = clampf(top, 0.0, vs.y * 0.2)
	bottom = clampf(bottom, 0.0, vs.y * 0.22)
	return Rect2(pad, top, maxf(16.0, vs.x - pad * 2.0), maxf(16.0, vs.y - top - bottom))


func _append_blocker(value, out: Array[Rect2], vs: Vector2) -> void:
	if value == null or not (value is Control):
		return
	var c: Control = value
	if c == self or is_ancestor_of(c) or not c.is_visible_in_tree():
		return
	var r: Rect2 = c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
	if r.size.x <= 2.0 or r.size.y <= 2.0 or not r.size.is_finite():
		return
	if r.size.x >= vs.x * 0.94 and r.size.y >= vs.y * 0.88:
		return
	out.append(r.grow(12.0))


func _collect_blockers(vs: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _ui == null or not is_instance_valid(_ui):
		return out
	for prop_name in ["compact", "invite_button", "prompt", "speaker", "notice_label", "current", "panel"]:
		if prop_name in _ui:
			_append_blocker(_ui.get(prop_name), out, vs)
	if "touch" in _ui and _ui.touch != null:
		var t = _ui.touch
		for touch_prop in ["actions", "drawer", "hours_label"]:
			if touch_prop in t:
				_append_blocker(t.get(touch_prop), out, vs)
	if "game" in _ui and _ui.game != null and is_instance_valid(_ui.game):
		var g = _ui.game
		if "story_log" in g and g.story_log != null and "entry" in g.story_log:
			_append_blocker(g.story_log.entry, out, vs)
	var actions_count := -1
	if "touch" in _ui and _ui.touch != null and "actions" in _ui.touch and _ui.touch.actions is Node:
		actions_count = (_ui.touch.actions as Node).get_child_count()
	var page_value = _ui.get("page") if "page" in _ui else null
	var expanded_value = _ui.get("expanded") if "expanded" in _ui else null
	var state_sig := str([page_value, expanded_value, actions_count])
	var now_ms := Time.get_ticks_msec()
	if now_ms >= _buttons_scan_ms or state_sig != _ui_layout_sig:
		_button_cache = _ui.find_children("*", "BaseButton", true, false)
		_buttons_scan_ms = now_ms + 400
		_ui_layout_sig = state_sig
	for item in _button_cache:
		_append_blocker(item, out, vs)
	return out


func _action_screen_rect() -> Rect2:
	if _ui == null or not is_instance_valid(_ui) or not ("touch" in _ui) or _ui.touch == null:
		return Rect2()
	if not ("actions" in _ui.touch) or not (_ui.touch.actions is Control):
		return Rect2()
	var c: Control = _ui.touch.actions
	if not c.is_visible_in_tree() or c.size.x <= 2.0 or c.size.y <= 2.0:
		return Rect2()
	return c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)


func _circle_in_safe(center: Vector2, radius: float, safe: Rect2) -> bool:
	var box := Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
	return safe.encloses(box)


func _place_controls(safe: Rect2, blocks: Array[Rect2]) -> void:
	var stick_ideal := Vector2(safe.position.x + stick_radius + 16.0, safe.end.y - stick_radius - 18.0)
	var stick_pts: Array[Vector2] = [stick_ideal]
	for dy_mult in [0.0, -0.2, -0.42, -0.7, -1.0, -1.35, 0.18]:
		for dx_mult in [0.0, 0.2, -0.14, 0.45, 0.75, 1.1, -0.3, 1.5]:
			stick_pts.append(stick_ideal + Vector2(float(dx_mult), float(dy_mult)) * stick_radius)
	stick_center = _best_center(stick_ideal, stick_radius, safe, blocks, Vector2.ZERO, 0.0, false, stick_pts)

	var bottom_ideal := Vector2(safe.end.x - run_radius - 14.0, safe.end.y - run_radius - 18.0)
	var preferred := bottom_ideal
	var action_rect := _action_screen_rect()
	var origins: Array[Vector2] = [bottom_ideal]
	if action_rect.has_area():
		preferred = Vector2(action_rect.end.x - run_radius, action_rect.position.y - run_radius - 16.0)
		origins.append(preferred)
		origins.append(Vector2(action_rect.position.x - run_radius - 16.0, action_rect.end.y - run_radius))
		origins.append(Vector2(action_rect.end.x - run_radius, action_rect.position.y - run_radius * 3.1 - 16.0))
		origins.append(Vector2(action_rect.position.x + (action_rect.size.x - run_radius * 2.0) * 0.5, action_rect.position.y - run_radius - 16.0))

	var run_pts: Array[Vector2] = [preferred, bottom_ideal]
	for origin in origins:
		for delta in [Vector2.ZERO, Vector2(-24, 0), Vector2(24, 0), Vector2(0, -24), Vector2(-42, -36), Vector2(42, -36), Vector2(-70, -68), Vector2(70, -68)]:
			run_pts.append(origin + delta)
	var left_x: float = maxf(safe.position.x + run_radius, safe.end.x - maxf(safe.size.x * 0.64, run_radius * 7.0))
	var right_x: float = safe.end.x - run_radius - 8.0
	var top_y: float = maxf(safe.position.y + run_radius + 4.0, safe.position.y + safe.size.y * 0.34)
	var bottom_y: float = safe.end.y - run_radius - 8.0
	for iy in 11:
		var y := lerpf(bottom_y, top_y, float(iy) / 10.0)
		for ix in 14:
			var x := lerpf(right_x, left_x, float(ix) / 13.0)
			run_pts.append(Vector2(x, y))
	run_center = _best_center(preferred, run_radius, safe, blocks, stick_center, stick_radius, true, run_pts)


func _best_center(preferred: Vector2, radius: float, safe: Rect2, blocks: Array[Rect2], other_center: Vector2, other_radius: float, has_other: bool, candidates: Array[Vector2]) -> Vector2:
	var best := preferred
	var best_penalty := INF
	for p in candidates:
		var penalty := p.distance_squared_to(preferred)
		if not _circle_in_safe(p, radius, safe):
			var clamped := Vector2(clampf(p.x, safe.position.x + radius, safe.end.x - radius), clampf(p.y, safe.position.y + radius, safe.end.y - radius))
			penalty += 1000000000000.0 + p.distance_squared_to(clamped)
		for b in blocks:
			var nearest := Vector2(clampf(p.x, b.position.x, b.end.x), clampf(p.y, b.position.y, b.end.y))
			var overlap := radius + 2.0 - p.distance_to(nearest)
			if overlap > 0.0:
				penalty += 1000000000.0 + overlap * overlap * 10000.0
		if has_other:
			var other_overlap := radius + other_radius + 24.0 - p.distance_to(other_center)
			if other_overlap > 0.0:
				penalty += 1000000000.0 + other_overlap * other_overlap * 10000.0
		if penalty < best_penalty:
			best_penalty = penalty
			best = p
	return best


func _font() -> Font:
	if _ui != null and is_instance_valid(_ui) and "bold" in _ui and _ui.get("bold") is Font:
		return _ui.get("bold")
	if _font_cache == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC"])
		f.font_weight = 700
		f.fallbacks = [FONT_A, FONT_B]
		_font_cache = f
	return _font_cache


func _draw() -> void:
	if not _enabled:
		return
	var inverse := get_global_transform_with_canvas().affine_inverse()
	_draw_stick(inverse * stick_center)
	_draw_run(inverse * run_center)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_stick(center: Vector2) -> void:
	var r := stick_radius
	var u := r / 88.0
	var strength := clampf(_axis.length(), 0.0, 1.0)
	var active := strength > 0.045
	draw_set_transform(center, 0.0, Vector2.ONE)

	draw_circle(Vector2(0.0, 5.0 * u), r * 0.97, SHADOW, true, -1.0, true)
	draw_circle(Vector2.ZERO, r * 0.98, Color(CREAM, 0.98 if active else 0.92), true, -1.0, true)
	draw_arc(Vector2.ZERO, r * 0.965, 0.0, TAU, 96, GOLD_DARK, 3.0 * u, true)
	draw_circle(Vector2.ZERO, r * 0.78, Color(PINE_DARK, 0.91), true, -1.0, true)
	draw_arc(Vector2.ZERO, r * 0.78, 0.0, TAU, 80, Color(PINE, 0.85), 2.0 * u, true)

	for i in 8:
		var a := float(i) * TAU / 8.0
		draw_circle(Vector2(cos(a), sin(a)) * r * 0.89, 2.2 * u, Color(PINE, 0.46), true, -1.0, true)
	if active:
		var angle := _axis.angle()
		var half_span := lerpf(0.24, 0.52, strength)
		draw_arc(Vector2.ZERO, r * 0.89, angle - half_span, angle + half_span, 28, Color(BERRY, 0.94), 5.2 * u, true)
		draw_arc(Vector2.ZERO, r * 0.78, angle - half_span, angle + half_span, 24, Color(GOLD, 0.85), 3.0 * u, true)

	var knob := _axis * (r * 0.36)
	var kr := r * 0.285 * (0.94 if active else 1.0)
	draw_circle(knob + Vector2(0.0, (2.5 if active else 4.5) * u), kr + 3.0 * u, Color(0.05, 0.09, 0.08, 0.4), true, -1.0, true)
	draw_circle(knob, kr + 3.0 * u, GOLD if active else PINE, true, -1.0, true)
	draw_circle(knob, kr, KNOB_PRESS if active else CREAM, true, -1.0, true)
	draw_arc(knob, kr * 0.73, 0.0, TAU, 48, Color(BERRY, 0.88 if active else 0.48), 2.4 * u, true)
	if active:
		_draw_chevron(knob, _axis, u * 1.05, BERRY_DARK, 4.0 * u)
	else:
		for i in 3:
			var d := Vector2.RIGHT.rotated(PI * float(i) / 3.0)
			draw_line(knob - d * (5.5 * u), knob + d * (5.5 * u), Color(PINE, 0.58), 2.1 * u, true)
	draw_arc(knob, kr * 0.84, -2.55, -1.35, 14, Color(1.0, 1.0, 1.0, 0.78), 2.0 * u, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_run(center: Vector2) -> void:
	var r := run_radius
	var u := r / 56.0
	var body_r := r * 0.86 * (0.96 if _running else 1.0)
	draw_set_transform(center, 0.0, Vector2.ONE)

	draw_circle(Vector2(0.0, (2.5 if _running else 5.0) * u), r * 0.96, SHADOW, true, -1.0, true)
	draw_circle(Vector2.ZERO, r, Color(CREAM, 0.98 if _running else 0.94), true, -1.0, true)
	draw_arc(Vector2.ZERO, r - 2.5 * u, 0.0, TAU, 80, GOLD_DARK, 3.0 * u, true)
	if _running:
		draw_arc(Vector2.ZERO, r - 5.5 * u, 0.0, TAU, 80, GOLD, 5.0 * u, true)

	draw_circle(Vector2(0.0, 2.0 * u), body_r + 2.0 * u, BERRY_DARK, true, -1.0, true)
	draw_circle(Vector2.ZERO, body_r, BERRY_LIGHT if _running else BERRY, true, -1.0, true)
	draw_arc(Vector2.ZERO, body_r * 0.88, 0.0, TAU, 64, Color(CREAM, 0.24), 1.4 * u, true)
	for i in 12:
		var a := float(i) * TAU / 12.0
		draw_circle(Vector2(cos(a), sin(a)) * r * 0.935, 1.35 * u, GOLD if _running else Color(GOLD_DARK, 0.55), true, -1.0, true)

	if _running:
		for i in 3:
			var yy := (-22.0 + float(i) * 5.0) * u
			draw_line(Vector2(-34.0 * u, yy), Vector2(-25.0 * u, yy), GOLD, 2.4 * u, true)
	var shift_x := 2.5 * u if _running else 0.0
	_draw_chevron(Vector2(-8.0 * u + shift_x, -17.0 * u), Vector2.RIGHT, u, GOLD if _running else CREAM, 4.0 * u)
	_draw_chevron(Vector2(8.0 * u + shift_x, -17.0 * u), Vector2.RIGHT, u, GOLD if _running else CREAM, 4.0 * u)

	var font := _font()
	_draw_centered(font, "跑步", 16.0 * u, maxi(15, roundi(20.0 * u)), CREAM)
	_draw_centered(font, "按住", 33.0 * u, maxi(11, roundi(13.0 * u)), Color(CREAM, 0.9))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_chevron(center: Vector2, direction: Vector2, unit: float, color: Color, width: float) -> void:
	var d := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.RIGHT
	var side := Vector2(-d.y, d.x)
	var tip := center + d * (5.5 * unit)
	var upper := center - d * (4.0 * unit) - side * (7.0 * unit)
	var lower := center - d * (4.0 * unit) + side * (7.0 * unit)
	draw_line(upper, tip, color, width, true)
	draw_line(tip, lower, color, width, true)
	for p in [upper, tip, lower]:
		draw_circle(p, width * 0.5, color, true, -1.0, true)


func _draw_centered(font: Font, text: String, baseline: float, font_size: int, color: Color) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2(-text_size.x * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
