extends Control
## 暖光手作小图标：纯二维矢量绘制，mouse_filter 恒为 IGNORE，不拦截点击或滚动。
## 复用现有配色与圆角语言，不新造三维模型。

const Warm = preload("res://snow_street/ui/warm_ui.gd")

var motif := "tent"
var accent := Color("E88846")


static func mount(host: Control, kind: String, icon_size: float = 44.0, tint: Color = Color("E88846")) -> Control:
	var n := new()
	n.motif = kind
	n.accent = tint
	n.name = "WarmIcon"
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.custom_minimum_size = Vector2(icon_size, icon_size)
	n.size = Vector2(icon_size, icon_size)
	host.add_child(n)
	return n


static func attach_overlay(host: Control, kind: String, icon_size: float = 44.0, left: float = 14.0, tint: Color = Color("E88846")) -> Control:
	var n := new()
	n.motif = kind
	n.accent = tint
	n.name = "WarmIconOverlay"
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.anchor_top = 0.5
	n.anchor_bottom = 0.5
	n.offset_left = left
	n.offset_right = left + icon_size
	n.offset_top = -icon_size * 0.5
	n.offset_bottom = icon_size * 0.5
	n.size = Vector2(icon_size, icon_size)
	host.add_child(n)
	return n


func _box(r: Rect2, radius: int, bg: Color, edge: Color = Color("5A3B28"), bw: int = 2) -> void:
	var s := Warm.make_box(bg, edge, radius, bw, 0, 0)
	draw_style_box(s, r)


func _stroke(points: Array, col: Color = Color("5A3B28"), width: float = 2.4) -> void:
	var pts := PackedVector2Array()
	for p in points:
		pts.append(Vector2(p[0], p[1]))
	draw_polyline(pts, col, width, true)
	for p in [pts[0], pts[pts.size() - 1]]:
		draw_circle(p, width * 0.5, col, true, -1.0, true)


func _circle(c: Vector2, r: float, col: Color, edge: Color = Color("5A3B28"), bw: float = 1.8) -> void:
	draw_circle(c, r, col, true, -1.0, true)
	if bw > 0.0:
		draw_arc(c, r, 0.0, TAU, 28, edge, bw, true)


func _draw() -> void:
	var u := minf(size.x, size.y) / 56.0
	draw_set_transform(size * 0.5 - Vector2(28, 28) * u, 0.0, Vector2.ONE * u)
	var ink := Color("5A3B28")
	match motif:
		"tent":
			draw_colored_polygon(PackedVector2Array([Vector2(8, 45), Vector2(28, 10), Vector2(48, 45)]), Color("F6C977"))
			draw_polyline(PackedVector2Array([Vector2(8, 45), Vector2(28, 10), Vector2(48, 45)]), ink, 2.5, true)
			draw_colored_polygon(PackedVector2Array([Vector2(28, 10), Vector2(48, 45), Vector2(35, 45)]), accent)
			draw_polyline(PackedVector2Array([Vector2(28, 10), Vector2(35, 45), Vector2(21, 45), Vector2(28, 10)]), Color("FFF7E6"), 2.0, true)
			_stroke([[4, 45], [52, 45]], ink, 2.8)
			_circle(Vector2(28, 6), 2.6, Color("E88846"), ink, 1.2)
		"book":
			_box(Rect2(7, 13, 20, 32), 6, Color("FFF9EF"), ink, 2)
			_box(Rect2(29, 13, 20, 32), 6, Color("FFF9EF"), ink, 2)
			_stroke([[28, 15], [28, 45]], ink, 2.2)
			_stroke([[12, 22], [22, 22]], Color("B7D6C2"), 2.2)
			_stroke([[34, 22], [44, 22]], Color("F0B27A"), 2.2)
			_stroke([[12, 29], [21, 29]], Color("B7D6C2"), 2.0)
			_stroke([[34, 29], [43, 29]], Color("F0B27A"), 2.0)
		"view", "curtain":
			_box(Rect2(8, 10, 40, 36), 12, Color("D9EAF4"), ink, 2.2)
			draw_colored_polygon(PackedVector2Array([Vector2(10, 12), Vector2(23, 12), Vector2(17, 44), Vector2(10, 44)]), Color("E88846"))
			draw_colored_polygon(PackedVector2Array([Vector2(46, 12), Vector2(33, 12), Vector2(39, 44), Vector2(46, 44)]), Color("E88846"))
			_circle(Vector2(35, 21), 4.2, Color("FFF1C9"), Color(0, 0, 0, 0), 0)
			_stroke([[26, 13], [26, 43]], Color("B8D6E4"), 1.6)
		"sleep", "moon":
			draw_arc(Vector2(28, 28), 18, -1.1, 3.6, 32, Color("F2C14E"), 9.0, true)
			_circle(Vector2(41, 15), 3.0, Color("E88846"), ink, 1.2)
			_stroke([[38, 26], [46, 26], [39, 34], [47, 34]], ink, 2.0)
		"leave", "door":
			_box(Rect2(12, 9, 24, 39), 8, Color("EAE0D0"), ink, 2.2)
			_circle(Vector2(30, 29), 2.0, accent, Color(0, 0, 0, 0), 0)
			_stroke([[34, 28], [49, 28]], BERRY_COLOR(), 2.6)
			_stroke([[44, 22], [50, 28], [44, 34]], BERRY_COLOR(), 2.6)
		"people", "partners":
			_circle(Vector2(20, 22), 8.5, Color("D9EAF4"), ink, 2.0)
			_box(Rect2(8, 32, 24, 15), 7, Color("D9EAF4"), ink, 2.0)
			_circle(Vector2(37, 21), 8.5, Color("FCE0C2"), ink, 2.0)
			_box(Rect2(25, 32, 23, 15), 7, Color("FCE0C2"), ink, 2.0)
			_circle(Vector2(20, 22), 2.2, ink, Color(0, 0, 0, 0), 0)
			_circle(Vector2(37, 21), 2.2, ink, Color(0, 0, 0, 0), 0)
		"heart", "partner":
			var pts := PackedVector2Array()
			for i in 33:
				var t := TAU * float(i) / 32.0
				pts.append(Vector2(28 + 1.25 * pow(sin(t), 3) * 14, 28 - 1.2 * (13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)) * 14 / 16))
			draw_colored_polygon(pts, Color("F08A7E"))
			pts.append(pts[0])
			draw_polyline(pts, ink, 2.0, true)
		"bag":
			_box(Rect2(12, 19, 32, 29), 11, Color("F5C96B"), ink, 2.2)
			draw_arc(Vector2(28, 19), 9, PI, TAU, 16, ink, 3.0, true)
			_box(Rect2(19, 29, 18, 11), 5, Color("FFF3D6"), ink, 1.6)
		"mug":
			_box(Rect2(12, 19, 26, 27), 9, Color("FFF7E6"), ink, 2.2)
			draw_arc(Vector2(38, 32), 8, -PI * 0.5, PI * 0.5, 14, ink, 3.2, true)
			_stroke([[20, 14], [18, 10], [20, 6]], Color("A98B6B"), 2.0)
			_stroke([[28, 14], [26, 10], [28, 6]], Color("A98B6B"), 2.0)
		_:
			_circle(Vector2(28, 28), 18, Color("FCE9D7"), ink, 2.2)
			_stroke([[28, 18], [28, 38]], accent, 3.2)
			_stroke([[18, 28], [38, 28]], accent, 3.2)


static func BERRY_COLOR() -> Color:
	return Color("B94A48")
