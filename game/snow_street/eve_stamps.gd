extends Control
## 冬日手帐行标题右侧的 2–3 颗小五角星（蜂蜜金已见、浅色空心未见、最新一颗小红记）。
## 静态调用：const Stamps = preload("res://snow_street/eve_stamps.gd") 后 Stamps.add_to(row, seen, latest, phone)。
## 纯自绘、鼠标穿透，不改 row 及原有子控件的布局、样式或输入。

const HONEY := Color("f3bc62")
const HONEY_EDGE := Color("995439")
const HOLLOW_FILL := Color("f7efe0")
const HOLLOW_EDGE := Color("c9b28e")
const SEAL_RED := Color("c8372d")
const INNER_RATIOS := [0.49, 0.45, 0.5, 0.46, 0.48]

class StampStrip extends Control:
	var _seen: Array = []
	var _latest := -1
	var _phone := false
	var _strip_w := 80.0
	var _strip_h := 26.0
	var _sr := 8.2
	var _step := 22.0
	var _r_dot := 2.3

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2.ZERO
		set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		anchor_left = 1.0
		anchor_right = 1.0

	func setup(seen: Array, latest: int, phone: bool) -> void:
		_seen.clear()
		for v in seen:
			if _seen.size() >= 3:
				break
			_seen.append(bool(v))
		_latest = latest
		_phone = phone
		_refresh_layout()
		queue_redraw()

	func _ready() -> void:
		var p := get_parent() as Control
		if p != null and not p.resized.is_connected(_on_parent_resized):
			p.resized.connect(_on_parent_resized)
		_refresh_layout()

	func _exit_tree() -> void:
		var p := get_parent() as Control
		if p != null and p.resized.is_connected(_on_parent_resized):
			p.resized.disconnect(_on_parent_resized)

	func _on_parent_resized() -> void:
		_refresh_layout()
		_refresh_layout.call_deferred()

	func _arrow_label(b: Button) -> Label:
		for ch in b.get_children():
			if ch is Label and (ch as Label).text == "›":
				return ch as Label
		return null

	func _title_mid_y(b: Button, row_h: float) -> float:
		var top_m := 0.0
		var bot_m := 0.0
		var sb := b.get_theme_stylebox("normal")
		if sb != null:
			top_m = maxf(0.0, sb.get_margin(SIDE_TOP))
			bot_m = maxf(0.0, sb.get_margin(SIDE_BOTTOM))
		var mid := (top_m + maxf(top_m, row_h - bot_m)) * 0.5
		return clampf(mid, 6.0, row_h * 0.45)

	func _refresh_layout() -> void:
		var b := get_parent() as Button
		if b == null:
			return
		_sr = 9.8 if _phone else 8.2
		_step = _sr * 2.72
		_r_dot = 2.9 if _phone else 2.3
		var n := _seen.size()
		_strip_w = maxf(_sr * 2.0 + 12.0, float(maxi(n - 1, 0)) * _step + _sr * 2.0 + 16.0)
		_strip_h = _sr * 2.4 + 8.0

		var row_w := b.size.x
		if row_w < 10.0:
			row_w = maxf(b.custom_minimum_size.x, 320.0)
		var right_from_edge := -(34.0 if _phone else 28.0)
		var ar := _arrow_label(b)
		if ar != null and row_w >= 10.0 and b.size.x >= 10.0:
			right_from_edge = (ar.position.x - b.size.x) - 3.0
		# 若标题较长或行较窄，适度收紧星间距以避开标题文字。
		var left_m := 0.0
		var sb := b.get_theme_stylebox("normal")
		if sb != null:
			left_m = maxf(0.0, sb.get_margin(SIDE_LEFT))
		var fnt := b.get_theme_font("font")
		var fsz := b.get_theme_font_size("font_size")
		var title_end := left_m
		if fnt != null:
			title_end += fnt.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var avail_w := (row_w + right_from_edge) - title_end - 10.0
		while _sr > 5.5 and _strip_w > avail_w and avail_w > 24.0:
			_sr -= 0.5
			_step = _sr * 2.72
			_strip_w = float(maxi(n - 1, 0)) * _step + _sr * 2.0 + 16.0

		anchor_left = 1.0
		anchor_right = 1.0
		anchor_top = 0.0
		anchor_bottom = 0.0
		offset_right = right_from_edge
		offset_left = right_from_edge - _strip_w
		var mid_y := _title_mid_y(b, b.size.y if b.size.y >= 10.0 else b.custom_minimum_size.y)
		offset_top = mid_y - _strip_h * 0.5
		offset_bottom = mid_y + _strip_h * 0.5
		queue_redraw()

	func _star_centers() -> PackedVector2Array:
		var out := PackedVector2Array()
		var n := _seen.size()
		if n == 0:
			return out
		var span := float(n - 1) * _step
		var x0 := (size.x - span) * 0.5
		var cy := size.y * 0.5
		for i in n:
			out.append(Vector2(x0 + float(i) * _step, cy))
		return out

	func _has_red_mark() -> bool:
		return _latest >= 0 and _latest < _seen.size()

	func _red_mark_center() -> Vector2:
		var cs := _star_centers()
		if not _has_red_mark() or cs.size() <= _latest:
			return Vector2(-1000.0, -1000.0)
		return cs[_latest] + Vector2(_sr * 0.88, -_sr * 0.92)

	func _draw() -> void:
		var n := _seen.size()
		if n == 0 or size.x < 4.0:
			return
		var cs := _star_centers()
		for i in n:
			var c := cs[i]
			var on: bool = bool(_seen[i])
			var rot := -0.08 + float(i) * 0.07
			if on:
				# 印章轻压痕 + 蜂蜜金填色 + 细边 + 一点纸面高光。
				_star(c + Vector2(0.7, 0.8), _sr, rot, Color("b87e3e38"), Color(0, 0, 0, 0), 0.0)
				_star(c, _sr, rot, HONEY, HONEY_EDGE, 1.2 if not _phone else 1.4)
				draw_circle(c + Vector2(-_sr * 0.16, -_sr * 0.18), _sr * 0.14, Color("fff4d2b8"), true, -1.0, true)
			else:
				# 未见：浅色空心。
				_star(c, _sr * 0.94, rot, HOLLOW_FILL, HOLLOW_EDGE, 1.1)
		if _has_red_mark():
			draw_circle(_red_mark_center(), _r_dot, SEAL_RED, true, -1.0, true)

	func _star(center: Vector2, r: float, rot: float, fill: Color, edge: Color, lw: float) -> void:
		var pts := PackedVector2Array()
		pts.resize(10)
		var closed := PackedVector2Array()
		closed.resize(11)
		for i in 10:
			var ang := -PI * 0.5 + float(i) * PI / 5.0 + rot
			var p := center + Vector2(cos(ang), sin(ang)) * (r if i % 2 == 0 else r * float(INNER_RATIOS[i / 2]))
			pts[i] = p
			closed[i] = p
		closed[10] = closed[0]
		draw_colored_polygon(pts, fill)
		if lw > 0.0:
			draw_polyline(closed, edge, lw, true)


static func add_to(row: Button, seen: Array, latest: int, phone: bool) -> void:
	if row == null:
		return
	var strip: StampStrip = null
	for ch in row.get_children():
		if ch is StampStrip:
			strip = ch as StampStrip
			break
	if strip == null:
		strip = StampStrip.new()
		strip.name = "EveStampStrip"
		row.add_child(strip)
		strip.setup(seen, latest, phone)
		strip._refresh_layout.call_deferred()
	else:
		strip.setup(seen, latest, phone)
