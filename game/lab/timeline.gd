extends Control

## 外部传入和回传的帧从 0 开始，刻度从 1 开始。鼠标和触屏模拟鼠标共用拖动逻辑。
signal scrubbed(frame: int)

const PAD := 17.0
const Warm = preload("res://snow_street/ui/warm_ui.gd")
const GREEN := Warm.PINE
const CORAL := Warm.APRICOT_PRESS
const LABEL := Warm.EXIT_INK
const TICK := Color("b5c9c3")

var _current_index := 0
var _frame_count := 1
var _cel_starts: Array = []
var _scrubbing := false
var _last_request := -1


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_filter = Control.MOUSE_FILTER_STOP


func refresh(frame: int, total: int, changes: Array) -> void:
	var count := maxi(1, total)
	var index := clampi(frame, 0, count - 1)
	if _current_index == index and _frame_count == count and _cel_starts == changes:
		return
	_frame_count = count
	_current_index = index
	_cel_starts = changes.duplicate()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_scrubbing = event.pressed
		if _scrubbing:
			_last_request = -1
			_seek_x(event.position.x)
		accept_event()
	elif event is InputEventMouseMotion and _scrubbing:
		_seek_x(event.position.x)
		accept_event()


func _seek_x(x: float) -> void:
	var ratio := clampf((x - PAD) / maxf(1, size.x - 2 * PAD), 0, 1)
	var index := roundi(ratio * (_frame_count - 1))
	if index != _last_request:
		_last_request = index
		scrubbed.emit(index)


func _draw() -> void:
	var span := maxf(1, size.x - 2 * PAD)
	var spacing := span / maxi(1, _frame_count - 1)
	var center := roundf(size.y * 0.62)
	var start := Vector2(PAD, center)
	var finish := Vector2(PAD + span, center)
	var playhead := Vector2(PAD + spacing * _current_index, center)
	_round_line(start, finish, Color("dbe7e3"), 5.0)
	_round_line(start, playhead, GREEN, 5.0)

	# 等距主刻度。帧较密时少标几个数字，末端给最后一格保留空间。
	var stride := maxi(1, ceili(52.0 / spacing))
	var font := get_theme_default_font()
	for i in _frame_count:
		var point := Vector2(PAD + spacing * i, center)
		var last := i == _frame_count - 1
		var major := last or (i % stride == 0 and finish.x - point.x > 30)
		var height := 7.0 if major else 3.7
		var shade := GREEN if i <= _current_index else TICK
		_round_line(point + Vector2.UP * height, point + Vector2.DOWN * height, shade, 2.0)
		if major:
			var text := str(i + 1)
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			var pos := Vector2(roundf(point.x - width * 0.5), center - 20)
			draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, LABEL)

	_round_line(playhead + Vector2.UP * 12, playhead + Vector2.DOWN * 16, CORAL, 3.0)
	var tip := playhead + Vector2.UP * 9
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-6,-5),
		tip + Vector2(-6,-8), tip + Vector2(6,-8), tip + Vector2(6,-5)]), CORAL)
	for change in _cel_starts:
		if change < 0 or change >= _frame_count:
			continue
		var center_x := PAD + spacing * float(change)
		var diamond := PackedVector2Array([Vector2(center_x, center - 6),
			Vector2(center_x + 6, center), Vector2(center_x, center + 6),
			Vector2(center_x - 6, center)])
		draw_colored_polygon(diamond, Color("ffdf74"))
		diamond.append(diamond[0])
		draw_polyline(diamond, Color("be8126"), 1.9, true)


func _round_line(a: Vector2, b: Vector2, shade: Color, weight: float) -> void:
	if a != b:
		draw_line(a, b, shade, weight, true)
	draw_circle(a, weight * 0.5, shade)
	draw_circle(b, weight * 0.5, shade)
