extends Control
## 逐店手绘账单与小笺的纸面、纹样、印章与行间笔墨。全部鼠标穿透，只画在页边、分栏与角落。
const Paper = preload("res://snow_street/winter_paper.gd")

var mode := "page"
var theme_data := {}
var label_font: Font
var watch_ui = null
var row_kind := ""
var row_selected := false
var row_index := 0
var row_accent := Color("8a436c")
var row_ink := Color("463630")
var pad_min := Vector2(12, 10)
var pad_max := Vector2(12, 10)
var wash := 0.0:
	set(v):
		wash = v
		queue_redraw()
var fx_tweens: Array = []
var fx_targets: Array = []
var stopped := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	if mode != "page" or watch_ui == null or not is_instance_valid(watch_ui):
		return
	var want: bool = watch_ui.get("page") == "采买"
	if visible != want:
		visible = want
	var mo := bool(watch_ui.get("motion_off"))
	if mo and not stopped:
		stop_fx()
	elif not mo:
		stopped = false


func stop_fx() -> void:
	for tw in fx_tweens:
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
	fx_tweens.clear()
	for ref in fx_targets:
		var node: Node = (ref as WeakRef).get_ref() if ref is WeakRef else null
		if node is Control and is_instance_valid(node):
			(node as Control).scale = Vector2.ONE
			(node as Control).modulate = Color.WHITE
	fx_targets.clear()
	if wash != 0.0:
		wash = 0.0
	if watch_ui != null and is_instance_valid(watch_ui):
		var c: Control = watch_ui.get("content")
		if is_instance_valid(c) and c.modulate != Color.WHITE:
			c.modulate = Color.WHITE
	if not stopped:
		stopped = true


func track_tween(tw: Tween) -> void:
	if tw != null:
		fx_tweens.append(tw)


func track_target(node: Node) -> void:
	if node != null:
		fx_targets.append(weakref(node))


static func theme(shop: String) -> Dictionary:
	var spec: Dictionary = {}
	match shop:
		"小椿花舍":
			spec = {"kind": "florist", "paper": "fcf7ef", "ink": "4b363d", "soft": "735b62", "accent": "a83c56", "seal": "椿", "font": "kai", "row": "card"}
		"琉璃花房":
			spec = {"kind": "garden", "paper": "f4f8ee", "ink": "2e4a38", "soft": "5b735f", "accent": "3b7a57", "seal": "芳", "font": "kai", "row": "card"}
		"青岚茶行":
			spec = {"kind": "tea", "paper": "f5f1e3", "ink": "2d4135", "soft": "5b6c5e", "accent": "38684e", "seal": "茶", "font": "kai", "row": "ledger"}
		"松风茶屋":
			spec = {"kind": "pine", "paper": "f6f3e7", "ink": "2b4034", "soft": "586b5c", "accent": "31644a", "seal": "松", "font": "kai", "row": "card"}
		"半刻咖啡":
			spec = {"kind": "coffee", "paper": "faf4e9", "ink": "473023", "soft": "765e4d", "accent": "774829", "seal": "啡", "font": "sans", "row": "ledger"}
		"鹿角奶茶", "奶茶店":
			spec = {"kind": "milktea", "paper": "fdf7ec", "ink": "513626", "soft": "7e634f", "accent": "985731", "seal": "酪", "font": "sans", "row": "receipt"}
		"月兔堂":
			spec = {"kind": "wagashi", "paper": "fdf6f0", "ink": "50373e", "soft": "7f666d", "accent": "ad4c62", "seal": "菓", "font": "kai", "row": "card"}
		"麦穗巷":
			spec = {"kind": "bakery", "paper": "f7ebd3", "ink": "4a311d", "soft": "785b3d", "accent": "8c5727", "seal": "麦", "font": "bold", "row": "card"}
		"栗香记":
			spec = {"kind": "chestnut", "paper": "f6ead6", "ink": "472c1c", "soft": "75553e", "accent": "874824", "seal": "栗", "font": "kai", "row": "card"}
		"糖燕子":
			spec = {"kind": "candy", "paper": "fdf2e4", "ink": "63271c", "soft": "8b5140", "accent": "be3e2a", "seal": "糖", "font": "kai", "row": "card"}
		"灯下大排档":
			spec = {"kind": "diner", "paper": "fbf1dd", "ink": "4a2319", "soft": "785040", "accent": "ae3624", "seal": "食", "font": "bold", "row": "market"}
		"福满家":
			spec = {"kind": "braise", "paper": "faf0e0", "ink": "4c221a", "soft": "7d5146", "accent": "a13225", "seal": "卤", "font": "bold", "row": "market"}
		"石磨小院":
			spec = {"kind": "tofu", "paper": "f4f2e8", "ink": "313a42", "soft": "5f6971", "accent": "3a5875", "seal": "腐", "font": "kai", "row": "card"}
		"海鸥鲜铺":
			spec = {"kind": "fish", "paper": "eff7f6", "ink": "23444e", "soft": "52747c", "accent": "2b6d80", "seal": "鲜", "font": "bold", "row": "market"}
		"田野集":
			spec = {"kind": "produce", "paper": "f6f8eb", "ink": "364927", "soft": "62764d", "accent": "567b34", "seal": "蔬", "font": "bold", "row": "market"}
		"红果篮":
			spec = {"kind": "fruit", "paper": "fdf2ed", "ink": "572929", "soft": "855652", "accent": "bc3f39", "seal": "果", "font": "bold", "row": "market"}
		"松子仓":
			spec = {"kind": "nuts", "paper": "f3e8d5", "ink": "483421", "soft": "766048", "accent": "76542f", "seal": "松", "font": "bold", "row": "tag"}
		"七宝杂货":
			spec = {"kind": "goods", "paper": "fbf5e9", "ink": "463648", "soft": "726372", "accent": "84466a", "seal": "宝", "font": "sans", "row": "tag"}
		"千羽纸铺":
			spec = {"kind": "paper", "paper": "f8f4ec", "ink": "2a314b", "soft": "5c637e", "accent": "304877", "seal": "纸", "font": "kai", "row": "card"}
		"拾光写真":
			spec = {"kind": "photo", "paper": "f6f1e7", "ink": "322e2a", "soft": "68615a", "accent": "544336", "seal": "光", "font": "sans", "row": "tag"}
		"咔嗒玩具屋":
			spec = {"kind": "ticket", "paper": "f7f3e5", "ink": "283a4b", "soft": "5c6b7a", "accent": "285575", "seal": "铁", "font": "sans", "row": "tag"}
		"白鲸洗衣":
			spec = {"kind": "laundry", "paper": "f1f8fa", "ink": "244452", "soft": "587684", "accent": "35799b", "seal": "净", "font": "sans", "row": "tag"}
		"雪灯便利店", "便利店":
			spec = {"kind": "convenience", "paper": "fbfaf4", "ink": "294034", "soft": "5c7064", "accent": "2a7856", "seal": "便", "font": "sans", "row": "receipt"}
		"商店街":
			spec = {"kind": "convenience", "paper": "faf7ee", "ink": "3d4a2c", "soft": "6a7457", "accent": "4b7337", "seal": "街", "font": "sans", "row": "ledger"}
		"自动贩卖机":
			spec = {"kind": "vending", "paper": "eef8f7", "ink": "1c4748", "soft": "4f7676", "accent": "177a74", "seal": "饮", "font": "sans", "row": "receipt"}
		"阿炭串烧":
			spec = _stall("b03c28", "串", "fbf0de")
		"丸吉烧":
			spec = _stall("b3542a", "丸", "fdf3e2")
		"栗栗薯":
			spec = _stall("965024", "薯", "f9ecd8")
		"金鲷屋":
			spec = _stall("bc552d", "鲷", "fdf1e4")
		"暖冬煮":
			spec = _stall("ad3c28", "煮", "fbf0e1")
		"千里拉面":
			spec = _stall("a43222", "面", "fbf1de")
		"福记锅贴":
			spec = _stall("a15d22", "锅", "faf0db")
		"小春团子":
			spec = _stall("bc4f68", "团", "fdf3ee")
		"莓好大福":
			spec = _stall("b43b57", "莓", "fdf2f0")
		"林檎糖":
			spec = _stall("be382d", "糖", "fdf2e5")
		"柚子婆婆":
			spec = _stall("a17e1e", "柚", "fbf6e1")
	if spec.is_empty():
		spec = {"kind": "letter", "paper": "fbf6ec", "ink": "43322b", "soft": "6f5d50", "accent": "3c685b", "seal": "笺", "font": "kai", "row": "card"}
	var out: Dictionary = spec.duplicate()
	out["c_paper"] = Color(spec["paper"])
	out["c_ink"] = Color(spec["ink"])
	out["c_soft"] = Color(spec["soft"])
	out["c_accent"] = Color(spec["accent"])
	return out


static func _stall(accent: String, seal: String, paper: String) -> Dictionary:
	return {"kind": "stall", "paper": paper, "ink": "4a291f", "soft": "7a5645", "accent": accent, "seal": seal, "font": "bold", "row": "poster"}


func _draw() -> void:
	if theme_data.is_empty():
		return
	match mode:
		"page":
			_draw_page()
		"row":
			_draw_row()
		"mark":
			_draw_mark()
		"seal":
			_draw_seal_mode()
		"line":
			var col: Color = theme_data["c_accent"]
			col.a = 0.45
			_wline(Vector2(0, size.y * 0.5), Vector2(maxf(2.0, size.x - 6), size.y * 0.5), col, 1.1, 0.35)
			draw_circle(Vector2(maxf(2.0, size.x - 3), size.y * 0.5), 1.6, col, true, -1.0, true)


func _c(key: String, alpha := -1.0) -> Color:
	var c: Color = theme_data.get(key, Color("463630"))
	if alpha >= 0.0:
		c.a = alpha
	return c


func _hash(n: float) -> float:
	return fposmod(sin(n * 12.9898 + 4.1414) * 43758.5453, 1.0)


func _wline(a: Vector2, b: Vector2, col: Color, w := 1.2, amp := 0.55) -> void:
	var pts := PackedVector2Array()
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x)
	var seed_n := a.x * 0.71 + a.y * 1.13 + b.x * 0.37
	for i in 6:
		var t := i / 5.0
		var jitter: float = (_hash(seed_n + i * 3.7) - 0.5) * 2.0 * amp * sin(t * PI)
		pts.append(a.lerp(b, t) + side * jitter)
	draw_polyline(pts, col, w, true)


func _wrect(r: Rect2, col: Color, w := 1.2) -> void:
	_wline(r.position, Vector2(r.end.x, r.position.y), col, w)
	_wline(Vector2(r.end.x, r.position.y), r.end, col, w)
	_wline(r.end, Vector2(r.position.x, r.end.y), col, w)
	_wline(Vector2(r.position.x, r.end.y), r.position, col, w)


func _circle(c: Vector2, rad: float, col: Color, w := 1.3, fill := false) -> void:
	if fill:
		draw_circle(c, rad, col, true, -1.0, true)
	else:
		draw_arc(c, rad, 0.25, TAU + 0.05, 36, col, w, true)


func _leaf(base: Vector2, angle: float, length: float, col: Color, fill := true) -> void:
	var dir := Vector2.RIGHT.rotated(angle)
	var side := Vector2(-dir.y, dir.x)
	var tip := base + dir * length
	var mid := base + dir * length * 0.48
	var l1 := mid + side * length * 0.28
	var l2 := mid - side * length * 0.28
	if fill:
		draw_colored_polygon(PackedVector2Array([base, base.lerp(l1, 0.8), l1, l1.lerp(tip, 0.65), tip, l2.lerp(tip, 0.65), l2, base.lerp(l2, 0.8)]), Color(col, 0.12))
	var left := PackedVector2Array([base, base.lerp(l1, 0.55), l1, l1.lerp(tip, 0.5), tip])
	var right := PackedVector2Array([tip, tip.lerp(l2, 0.5), l2, l2.lerp(base, 0.45), base])
	draw_polyline(left, col, 1.1, true)
	draw_polyline(right, col, 1.1, true)
	draw_line(base, tip, Color(col, col.a * 0.7), 0.9, true)


func _flower(c: Vector2, rad: float, n: int, col: Color, heart: Color) -> void:
	for i in n:
		var a := i * TAU / float(n) - PI * 0.5
		var pc := c + Vector2.RIGHT.rotated(a) * rad * 0.62
		_circle(pc, rad * 0.46, col, 1.15, false)
		draw_circle(pc, rad * 0.36, Color(col, 0.08), true, -1.0, true)
	_circle(c, rad * 0.26, heart, 1.0, true)
	for i in 5:
		var a := i * TAU / 5.0
		draw_circle(c + Vector2.RIGHT.rotated(a) * rad * 0.36, 0.9, heart, true, -1.0, true)


func _sprig(base: Vector2, angle: float, length: float, col: Color) -> void:
	var tip := base + Vector2.RIGHT.rotated(angle) * length
	_wline(base, tip, col, 1.3, 0.8)
	for i in range(1, 5):
		var p := base.lerp(tip, i / 4.6)
		_leaf(p, angle - 0.85, length * 0.24, col)
		_leaf(p, angle + 0.85, length * 0.22, col)
	_flower(tip, length * 0.11, 5, col, Color(col, 0.8))


func _seal(r: Rect2, ch: String, col: Color) -> void:
	_wrect(r, col, 1.6)
	_wrect(r.grow(-2.4), Color(col, col.a * 0.75), 0.9)
	var f: Font = label_font if label_font != null else ThemeDB.fallback_font
	var fs := int(r.size.y * 0.62)
	var txt_h := f.get_height(fs)
	var baseline := r.position.y + (r.size.y - txt_h) * 0.5 + f.get_ascent(fs) + 1.0
	draw_string(f, Vector2(r.position.x, baseline), ch, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _draw_seal_mode() -> void:
	var accent := _c("c_accent")
	var seal_col := Color("b23a2e", 0.88) if str(theme_data.get("kind", "")) not in ["coffee", "milktea", "convenience", "vending", "photo", "ticket", "laundry", "fish", "laundry"] else Color(accent, 0.88)
	var s := minf(size.x, size.y) - 2.0
	var r := Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s))
	draw_rect(r.grow(-1.0), Color(seal_col, 0.1), true)
	_seal(r, str(theme_data.get("seal", "笺")), seal_col)


func _spiral(c: Vector2, rad: float, col: Color, w := 1.4) -> void:
	var pts := PackedVector2Array()
	for i in 42:
		var t := i / 41.0
		var a := t * TAU * 2.4
		pts.append(c + Vector2.RIGHT.rotated(a) * (rad * t))
	draw_polyline(pts, col, w, true)


func _wheat(base: Vector2, h: float, col: Color) -> void:
	_wline(base, base + Vector2(0, -h), col, 1.2, 0.6)
	for i in range(1, 7):
		var p := base + Vector2(0, -h * (0.2 + i * 0.11))
		for side in [-1.0, 1.0]:
			_leaf(p, -PI * 0.5 + side * 0.85, h * 0.15, col, false)
	_wline(base + Vector2(0, -h), base + Vector2(-4, -h - 8), Color(col, col.a * 0.8), 0.8)
	_wline(base + Vector2(0, -h), base + Vector2(4, -h - 8), Color(col, col.a * 0.8), 0.8)


func _waves(r: Rect2, col: Color) -> void:
	var step := 22.0
	var y := r.position.y + 9.0
	var row_i := 0
	while y < r.end.y:
		var x := r.position.x - (step * 0.5 if row_i % 2 else 0.0)
		while x < r.end.x + step:
			for k in 3:
				draw_arc(Vector2(x, y), 8.0 - k * 2.6, PI, TAU, 18, col, 0.9, true)
			x += step
		y += 8.5
		row_i += 1


func _bubbles(origin: Vector2, col: Color) -> void:
	var offsets := [Vector2(0, 0), Vector2(26, -18), Vector2(-16, -28), Vector2(38, 10), Vector2(10, -46), Vector2(52, -24), Vector2(-8, 18)]
	var rads := [10.0, 7.0, 6.0, 5.0, 4.5, 3.5, 4.0]
	for i in offsets.size():
		var c := origin + (offsets[i] as Vector2)
		var rad: float = rads[i]
		_circle(c, rad, col, 1.15)
		draw_arc(c, rad * 0.68, -2.4, -1.3, 8, Color(col, col.a * 0.85), 1.1, true)


func _rabbit(c: Vector2, s: float, col: Color) -> void:
	draw_circle(c + Vector2(0, s * 0.16), s * 0.32, Color(col, 0.12), true, -1.0, true)
	_circle(c + Vector2(0, s * 0.16), s * 0.32, col, 1.2)
	_circle(c + Vector2(0, -s * 0.22), s * 0.23, col, 1.2)
	for side in [-1.0, 1.0]:
		var ec := c + Vector2(side * s * 0.12, -s * 0.62)
		var ear := PackedVector2Array()
		for i in 16:
			var a := i * TAU / 16.0
			ear.append(ec + Vector2(cos(a) * s * 0.075, sin(a) * s * 0.26).rotated(side * 0.22))
		ear.append(ear[0])
		draw_polyline(ear, col, 1.2, true)


func _crane(o: Vector2, s: float, col: Color) -> void:
	var pts := [
		Vector2(0.0, 0.5), Vector2(0.35, 0.2), Vector2(0.7, 0.05), Vector2(0.56, 0.42), Vector2(0.78, 0.75),
		Vector2(0.42, 0.58), Vector2(0.18, 0.92), Vector2(0.24, 0.52), Vector2(0.0, 0.5)
	]
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(o + (p as Vector2) * s)
	draw_polyline(poly, col, 1.25, true)
	draw_line(o + Vector2(0.35, 0.2) * s, o + Vector2(0.24, 0.52) * s, col, 1.1, true)
	draw_line(o + Vector2(0.24, 0.52) * s, o + Vector2(0.56, 0.42) * s, col, 1.1, true)


func _lantern(c: Vector2, s: float, col: Color) -> void:
	_circle(c, s * 0.5, col, 1.25)
	draw_line(c + Vector2(-s * 0.22, -s * 0.5), c + Vector2(s * 0.22, -s * 0.5), col, 2.0, true)
	draw_line(c + Vector2(-s * 0.22, s * 0.5), c + Vector2(s * 0.22, s * 0.5), col, 2.0, true)
	draw_line(c + Vector2(0, s * 0.52), c + Vector2(0, s * 0.86), col, 1.1, true)
	draw_line(c + Vector2(-2.5, s * 0.64), c + Vector2(-3.5, s * 0.88), Color(col, col.a * 0.7), 0.9, true)
	draw_line(c + Vector2(2.5, s * 0.64), c + Vector2(3.5, s * 0.88), Color(col, col.a * 0.7), 0.9, true)


func _cup(c: Vector2, s: float, col: Color, boba := false) -> void:
	var body := PackedVector2Array([
		c + Vector2(-s * 0.38, -s * 0.36), c + Vector2(s * 0.38, -s * 0.36),
		c + Vector2(s * 0.28, s * 0.46), c + Vector2(-s * 0.28, s * 0.46), c + Vector2(-s * 0.38, -s * 0.36)
	])
	draw_polyline(body, col, 1.4, true)
	draw_line(c + Vector2(-s * 0.44, -s * 0.38), c + Vector2(s * 0.44, -s * 0.38), col, 1.8, true)
	draw_line(c + Vector2(s * 0.08, -s * 0.36), c + Vector2(s * 0.22, -s * 0.78), col, 2.2, true)
	if boba:
		for p in [Vector2(-0.16, 0.28), Vector2(0.12, 0.3), Vector2(0.0, 0.14), Vector2(-0.2, 0.08), Vector2(0.2, 0.12)]:
			draw_circle(c + p * s, s * 0.055, col, true, -1.0, true)
	else:
		for dx in [-0.16, 0.06]:
			var sx: float = c.x + s * (float(dx) + 0.08)
			var pts := PackedVector2Array([Vector2(sx, c.y - s * 0.48), Vector2(sx - 3.0, c.y - s * 0.62), Vector2(sx + 2.5, c.y - s * 0.76), Vector2(sx, c.y - s * 0.9)])
			draw_polyline(pts, Color(col, col.a * 0.7), 1.1, true)


func _fish(c: Vector2, s: float, col: Color) -> void:
	var body := PackedVector2Array()
	for i in 24:
		var a := i * TAU / 24.0
		body.append(c + Vector2(cos(a) * s * 0.52, sin(a) * s * 0.26))
	body.append(body[0])
	draw_polyline(body, col, 1.25, true)
	var tail := PackedVector2Array([c + Vector2(s * 0.44, 0), c + Vector2(s * 0.82, -s * 0.3), c + Vector2(s * 0.76, 0), c + Vector2(s * 0.82, s * 0.3), c + Vector2(s * 0.44, 0)])
	draw_polyline(tail, col, 1.2, true)
	draw_circle(c + Vector2(-s * 0.3, -s * 0.04), 1.6, col, true, -1.0, true)


func _chestnut(c: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := i * TAU / 24.0
		var rx := s * 0.48 * (0.78 + 0.22 * (1.0 - sin(a)) * 0.5)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * s * 0.44 + s * 0.06))
	pts.append(pts[0])
	draw_polyline(pts, col, 1.3, true)
	_wline(c + Vector2(-s * 0.3, -s * 0.24), c + Vector2(s * 0.3, -s * 0.24), col, 1.4)


func _coffee_bean(c: Vector2, s: float, col: Color) -> void:
	draw_arc(c, s * 0.5, -0.9, 2.2, 20, col, 1.2, true)
	draw_arc(c, s * 0.5, 2.2, 5.4, 20, col, 1.2, true)
	var pts := PackedVector2Array()
	for i in 9:
		var t := i / 8.0 - 0.5
		pts.append(c + Vector2(sin(t * 5.0) * s * 0.1, t * s * 0.8))
	draw_polyline(pts, col, 1.1, true)


func _train(base: Vector2, s: float, col: Color) -> void:
	var body := Rect2(base.x - s * 0.5, base.y - s * 0.36, s * 0.7, s * 0.42)
	_wrect(body, col, 1.3)
	_wrect(Rect2(base.x + s * 0.2, base.y - s * 0.62, s * 0.34, s * 0.68), col, 1.3)
	draw_line(base + Vector2(-s * 0.36, -s * 0.36), base + Vector2(-s * 0.36, -s * 0.56), col, 2.2, true)
	for dx in [-0.32, -0.05, 0.32]:
		_circle(base + Vector2(s * dx, s * 0.12), s * 0.11, col, 1.3)
	_circle(base + Vector2(-s * 0.36, -s * 0.72), s * 0.07, Color(col, col.a * 0.65), 1.0)
	_circle(base + Vector2(-s * 0.46, -s * 0.9), s * 0.1, Color(col, col.a * 0.5), 1.0)


func _carrot(c: Vector2, s: float, col: Color, leaf_col: Color) -> void:
	var body := PackedVector2Array([c + Vector2(-s * 0.24, -s * 0.2), c + Vector2(s * 0.24, -s * 0.2), c + Vector2(0, s * 0.55), c + Vector2(-s * 0.24, -s * 0.2)])
	draw_polyline(body, col, 1.3, true)
	for dx in [-0.5, 0.0, 0.5]:
		draw_line(c + Vector2(0, -s * 0.2), c + Vector2(dx * s * 0.5, -s * 0.62), leaf_col, 1.4, true)


func _citrus(c: Vector2, s: float, col: Color) -> void:
	_circle(c, s * 0.5, col, 1.25)
	_circle(c, s * 0.4, Color(col, col.a * 0.65), 0.9)
	for i in 7:
		var a := i * TAU / 7.0
		draw_line(c, c + Vector2.RIGHT.rotated(a) * s * 0.38, Color(col, col.a * 0.8), 1.0, true)


func _gingham(r: Rect2, col: Color, cell := 6.0) -> void:
	var nx := maxi(1, int(r.size.x / cell))
	var ny := maxi(1, int(r.size.y / cell))
	for x in nx:
		for y in ny:
			if (x + y) % 2 == 0:
				draw_rect(Rect2(r.position + Vector2(x * cell, y * cell), Vector2(cell, cell)), Color(col, 0.08))


func _draw_page() -> void:
	var kind: String = theme_data.get("kind", "letter")
	var host_size: Vector2 = (get_parent() as Control).size if get_parent() is Control else size
	var full := Rect2(-position, host_size)
	var r := Rect2(Vector2.ZERO, size)
	if Paper.fleece != null:
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		draw_texture_rect(Paper.fleece, full, true, Color(1, 1, 1, 0.7))
	var paper: Color = theme_data["c_paper"]
	var ink: Color = _c("c_ink")
	var accent: Color = _c("c_accent")
	# 纸面双墨外框：落在 20px 页边内，不碰按钮与正文。
	_wrect(full.grow(-5.0), Color(ink, 0.24), 1.15)
	_wrect(full.grow(-8.5), Color(ink, 0.13), 0.85)
	# 页眉与页签之间的双墨线（head 高 88，box 间距 13，线位于 94.5）
	var head_line_y := 94.5
	_wline(Vector2(r.position.x, head_line_y), Vector2(r.end.x, head_line_y), Color(ink, 0.34), 1.1)
	_wline(Vector2(r.position.x, head_line_y + 2.8), Vector2(r.end.x, head_line_y + 2.8), Color(ink, 0.16), 0.8)
	# 页脚上方分栏空隙的结账单分隔线（footer 与 sc 之间的 13px 间距中）
	var foot_h := 86.0 if watch_ui != null and bool(watch_ui.get("phone")) else 52.0
	var foot_line_y := size.y - foot_h - 6.5
	if kind in ["milktea", "convenience", "vending", "photo", "ticket"]:
		draw_dashed_line(Vector2(r.position.x, foot_line_y), Vector2(r.end.x, foot_line_y), Color(ink, 0.3), 1.0, 4.5, true, true)
	else:
		_wline(Vector2(r.position.x, foot_line_y), Vector2(r.end.x, foot_line_y), Color(ink, 0.25), 1.0)
		_wline(Vector2(r.position.x, foot_line_y + 2.5), Vector2(r.end.x, foot_line_y + 2.5), Color(ink, 0.12), 0.8)

	# 页脚下方 14px 底边装饰带（footer 底 = 本地 size.y，panel 底 = size.y + 14）
	var bottom_band := Rect2(Vector2(6.0, size.y + 1.0), Vector2(size.x - 12.0, 12.0))
	match kind:
		"tea":
			for band in 2:
				var pts := PackedVector2Array()
				for i in 21:
					var x := bottom_band.position.x + i * bottom_band.size.x / 20.0
					pts.append(Vector2(x, bottom_band.position.y + 10.0 - band * 4.0 - absf(sin(i * 0.9 + band)) * (4.0 - band)))
				draw_polyline(pts, Color(accent, 0.24 - band * 0.06), 1.0, true)
		"fish":
			_waves(Rect2(bottom_band.position.x, bottom_band.position.y - 2.0, bottom_band.size.x, 10.0), Color(accent, 0.32))
		"ticket":
			draw_line(Vector2(bottom_band.position.x, size.y + 4.0), Vector2(bottom_band.end.x, size.y + 4.0), Color(ink, 0.26), 1.1, true)
			draw_line(Vector2(bottom_band.position.x, size.y + 10.0), Vector2(bottom_band.end.x, size.y + 10.0), Color(ink, 0.26), 1.1, true)
			for x in range(int(bottom_band.position.x), int(bottom_band.end.x), 14):
				draw_line(Vector2(x, size.y + 3.0), Vector2(x, size.y + 11.0), Color(ink, 0.2), 1.1, true)
		"diner":
			_draw_lantern_frieze(size)
		"milktea", "convenience":
			var pts := PackedVector2Array()
			var x := bottom_band.position.x
			var up := true
			while x <= bottom_band.end.x:
				pts.append(Vector2(x, size.y + 7.0 + (2.6 if up else -2.6)))
				up = not up
				x += 7.0
			draw_polyline(pts, Color(accent, 0.3), 1.0, true)

	# 左右页边色带与逐店纹样（主体收在 20px 页边内，低透明度细线勾勒）
	var left_strip := Rect2(full.position + Vector2(9.0, 106.0), Vector2(8.0, maxf(20.0, size.y - foot_h - 120.0)))
	var right_strip := Rect2(Vector2(full.end.x - 17.0, 106.0), Vector2(8.0, maxf(20.0, size.y - foot_h - 120.0)))
	match kind:
		"florist":
			draw_dashed_line(Vector2(left_strip.end.x, left_strip.position.y), Vector2(left_strip.end.x, left_strip.end.y), Color(accent, 0.25), 1.0, 4.0, true, true)
			for y in range(int(left_strip.position.y) + 16, int(left_strip.end.y) - 8, 56):
				_flower(Vector2(left_strip.position.x + 4, y), 8.5, 5, Color(accent, 0.4), Color("d6a34c", 0.55))
			_sprig(Vector2(right_strip.position.x + 3, right_strip.end.y - 24), -PI * 0.5, 44.0, Color("4d8a68", 0.36))
		"garden":
			_gingham(left_strip, Color("5b8a67"))
			_gingham(right_strip, Color("5b8a67"))
			for y in range(int(left_strip.position.y) + 18, int(left_strip.end.y) - 10, 56):
				_leaf(Vector2(left_strip.position.x + 4, y), -PI * 0.5 - 0.5, 12.0, Color("4d8a63", 0.38))
				_leaf(Vector2(right_strip.position.x + 4, y + 18), -PI * 0.5 + 0.5, 12.0, Color("4d8a63", 0.38))
		"tea":
			for y in range(int(left_strip.position.y) + 12, int(left_strip.end.y) - 12, 48):
				_leaf(Vector2(left_strip.position.x + 4, y), -PI * 0.5 - 0.25, 16.0, Color(accent, 0.34))
				draw_line(Vector2(right_strip.position.x + 4, y - 10), Vector2(right_strip.position.x + 4, y + 16), Color(accent, 0.18), 1.0, true)
		"pine":
			for y in range(int(left_strip.position.y), int(left_strip.end.y) - 8, 34):
				draw_line(Vector2(full.position.x + 10, y), Vector2(full.position.x + 17, y), Color("9c7a4c", 0.3), 1.3, true)
				draw_line(Vector2(full.end.x - 17, y + 12), Vector2(full.end.x - 10, y + 12), Color("9c7a4c", 0.26), 1.3, true)
			for corner in [Vector2(left_strip.position.x + 4, left_strip.position.y + 18), Vector2(right_strip.position.x + 4, left_strip.position.y + 18)]:
				for k in 5:
					var a := -PI * 0.5 + (k - 2) * 0.3
					draw_line(corner, corner + Vector2.RIGHT.rotated(a) * 11.0, Color(accent, 0.32), 1.0, true)
		"coffee":
			draw_line(Vector2(left_strip.end.x, 102), Vector2(left_strip.end.x, size.y - foot_h - 16), Color("b5563f", 0.16), 1.0, true)
			draw_arc(Vector2(right_strip.position.x + 4, 126), 11.0, 0.2, TAU - 0.4, 28, Color("9c6a42", 0.2), 2.0, true)
			draw_arc(Vector2(right_strip.position.x + 4, 126), 8.5, 1.1, TAU + 0.6, 28, Color("9c6a42", 0.14), 1.2, true)
			_coffee_bean(Vector2(left_strip.position.x + 4, 132), 10.0, Color("6e4528", 0.4))
			_coffee_bean(Vector2(left_strip.position.x + 4, 154), 9.0, Color("6e4528", 0.3))
		"milktea":
			for y in range(int(left_strip.position.y) + 6, int(left_strip.end.y) - 6, 26):
				_circle(Vector2(left_strip.position.x + 4, y), 2.8, Color("6b4430", 0.28), 1.0, true)
			_cup(Vector2(right_strip.position.x + 4, 128), 18.0, Color(accent, 0.32), true)
		"wagashi":
			_circle(Vector2(right_strip.position.x + 4, 126), 9.0, Color("e7b65b", 0.2), 1.0, true)
			_rabbit(Vector2(left_strip.position.x + 4, 138), 16.0, Color(accent, 0.36))
			for y in range(int(left_strip.position.y) + 70, int(left_strip.end.y) - 10, 54):
				_flower(Vector2(left_strip.position.x + 4, y), 5.5, 5, Color(accent, 0.28), Color("e4a94b", 0.35))
				_flower(Vector2(right_strip.position.x + 4, y + 22), 5.5, 5, Color(accent, 0.24), Color("e4a94b", 0.3))
		"bakery":
			for y in range(int(left_strip.position.y) + 40, int(left_strip.end.y) - 16, 78):
				_wheat(Vector2(left_strip.position.x + 4, y), 28.0, Color("a47435", 0.42))
			draw_line(Vector2(right_strip.position.x + 4, right_strip.position.y), Vector2(right_strip.position.x + 4, right_strip.end.y), Color("b98b52", 0.28), 1.6, true)
		"chestnut":
			for y in range(int(left_strip.position.y), int(left_strip.end.y) - 8, 12):
				draw_line(Vector2(left_strip.position.x, y), Vector2(left_strip.end.x, y + 6), Color("8d5b34", 0.16), 1.1, true)
			_chestnut(Vector2(right_strip.position.x + 4, 128), 13.0, Color("7c4624", 0.44))
			_chestnut(Vector2(right_strip.position.x + 4, 152), 11.0, Color("7c4624", 0.32))
		"candy":
			_spiral(Vector2(left_strip.position.x + 4, 128), 10.0, Color("c9572b", 0.36), 1.2)
			_spiral(Vector2(right_strip.position.x + 4, right_strip.end.y - 24), 9.0, Color("d29a2e", 0.36), 1.2)
			var skew_x := right_strip.position.x + 4
			draw_line(Vector2(skew_x, 150), Vector2(skew_x, 214), Color("8a5a34", 0.34), 1.2, true)
			for k in 3:
				_circle(Vector2(skew_x, 160 + k * 17), 5.0, Color("b33225", 0.4), 1.0)
		"diner":
			_draw_awning(full, accent)
		"stall":
			_draw_awning(full, accent)
			_lantern(Vector2(left_strip.position.x + 4, 124), 12.0, Color(accent, 0.44))
			_lantern(Vector2(right_strip.position.x + 4, right_strip.end.y - 24), 12.0, Color(accent, 0.38))
		"braise":
			_draw_awning(full, accent)
			for y in range(int(left_strip.position.y) + 8, int(left_strip.end.y) - 8, 34):
				_circle(Vector2(left_strip.position.x + 4, y), 4.0, Color(accent, 0.28), 1.0)
		"tofu":
			for y in range(int(left_strip.position.y), int(left_strip.end.y) - 16, 20):
				_wline(Vector2(left_strip.position.x + 2, y), Vector2(left_strip.position.x + 5, y + 14), Color("7c664c", 0.2), 1.0)
			draw_arc(Vector2(right_strip.position.x + 3, 126), 7.0, -1.1, 1.1, 14, Color(accent, 0.38), 1.1, true)
			draw_arc(Vector2(right_strip.position.x + 6, 126), 7.0, PI - 1.1, PI + 1.1, 14, Color(accent, 0.38), 1.1, true)
		"fish":
			_fish(Vector2(right_strip.position.x + 3, 126), 14.0, Color(accent, 0.42))
			_fish(Vector2(left_strip.position.x + 5, 148), 12.0, Color(accent, 0.34))
		"produce":
			_gingham(left_strip, Color("6b8f43"))
			_gingham(right_strip, Color("6b8f43"))
			_carrot(Vector2(left_strip.position.x + 4, 128), 13.0, Color("c96c2e", 0.44), Color("578738", 0.44))
			_leaf(Vector2(right_strip.position.x + 4, 132), -PI * 0.5, 16.0, Color("4e7d36", 0.36))
		"fruit":
			for y in range(int(left_strip.position.y), int(left_strip.end.y), 16):
				draw_circle(Vector2(left_strip.position.x + 4, y), 1.8, Color(accent, 0.24), true, -1.0, true)
				draw_circle(Vector2(right_strip.position.x + 4, y + 8), 1.8, Color("5f8a3e", 0.26), true, -1.0, true)
			_citrus(Vector2(right_strip.position.x + 4, 128), 14.0, Color(accent, 0.42))
			_citrus(Vector2(left_strip.position.x + 4, 132), 12.0, Color("d47b2a", 0.36))
		"nuts":
			for y in range(int(left_strip.position.y), int(left_strip.end.y), 9):
				draw_line(Vector2(left_strip.position.x, y), Vector2(left_strip.end.x, y), Color("7d5c38", 0.15), 1.0, true)
				draw_line(Vector2(right_strip.position.x, y + 4), Vector2(right_strip.end.x, y + 4), Color("7d5c38", 0.15), 1.0, true)
		"goods":
			for y in range(int(left_strip.position.y) + 8, int(left_strip.end.y) - 8, 32):
				_circle(Vector2(left_strip.position.x + 4, y), 4.2, Color(accent, 0.34), 1.0)
				draw_circle(Vector2(left_strip.position.x + 2.8, y), 0.9, Color(accent, 0.4), true, -1.0, true)
				draw_circle(Vector2(left_strip.position.x + 5.2, y), 0.9, Color(accent, 0.4), true, -1.0, true)
			var chime := Vector2(right_strip.position.x + 4, 116)
			draw_line(chime, chime + Vector2(0, 10), Color(accent, 0.36), 1.0, true)
			_wrect(Rect2(chime.x - 3.5, chime.y + 10, 7, 6), Color(accent, 0.36), 1.0)
			draw_line(chime + Vector2(0, 16), chime + Vector2(0, 26), Color(accent, 0.36), 1.0, true)
		"paper":
			_crane(Vector2(left_strip.position.x - 2, 118), 19.0, Color(accent, 0.42))
			_crane(Vector2(right_strip.position.x - 6, 118), 19.0, Color("b84438", 0.34))
		"photo":
			draw_rect(Rect2(full.position.x + 10, 106, 7, left_strip.size.y), Color("3d342c", 0.16))
			var sy := 111.0
			while sy < left_strip.end.y - 4:
				draw_rect(Rect2(full.position.x + 11.5, sy, 4, 4.5), paper, true)
				sy += 11.0
		"ticket":
			for y in range(int(left_strip.position.y) + 8, int(left_strip.end.y) - 8, 20):
				_circle(Vector2(left_strip.position.x + 4, y), 2.2, Color(ink, 0.3), 1.0)
			_train(Vector2(right_strip.position.x + 4, 126), 14.0, Color(accent, 0.42))
		"laundry":
			_circle(Vector2(left_strip.position.x + 4, 120), 4.2, Color(accent, 0.4), 1.2)
			_bubbles(Vector2(right_strip.position.x + 2, 128), Color(accent, 0.32))
			_bubbles(Vector2(left_strip.position.x + 2, left_strip.end.y - 32), Color(accent, 0.26))
		"convenience":
			_draw_awning(full, accent)
			for i in 3:
				draw_rect(Rect2(full.position.x + 10, full.position.y + 12 + i * 3.0, full.size.x - 20, 1.4), [Color("2a7856", 0.5), Color("d88c32", 0.5), Color("b94136", 0.45)][i], true)
		"vending":
			draw_rect(Rect2(full.position.x + 11, 106, 5, left_strip.size.y), Color("52cfc2", 0.2))
			for y in range(112, int(left_strip.end.y) - 10, 24):
				_wrect(Rect2(full.position.x + 12, y, 3, 12), Color("1b9c91", 0.34), 0.9)
			_wrect(Rect2(right_strip.position.x + 2.5, 116, 3, 22), Color(accent, 0.42), 1.0)
			_circle(Vector2(right_strip.position.x + 4, 154), 4.5, Color(accent, 0.38), 1.0)
		_:
			_sprig(Vector2(left_strip.position.x + 4, 150), -PI * 0.5, 36.0, Color(accent, 0.3))
			_sprig(Vector2(right_strip.position.x + 4, 170), -PI * 0.5, 32.0, Color(accent, 0.28))


func _draw_lantern_frieze(inner: Vector2) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		pts.append(Vector2(10.0 + t * (inner.x - 20.0), inner.y + 3.0 + sin(t * PI) * 1.2))
	draw_polyline(pts, Color("6d3b26", 0.3), 1.0, true)
	for i in 9:
		var t := (i + 0.5) / 9.0
		var c := Vector2(10.0 + t * (inner.x - 20.0), inner.y + 7.5 + sin(t * PI) * 1.2)
		draw_rect(Rect2(c.x - 3.0, c.y - 3.4, 6.0, 6.8), Color("b83726", 0.38), true)
		draw_line(Vector2(c.x - 3.5, c.y - 3.4), Vector2(c.x + 3.5, c.y - 3.4), Color("7a2b1d", 0.4), 1.1, true)
		draw_line(Vector2(c.x - 3.5, c.y + 3.4), Vector2(c.x + 3.5, c.y + 3.4), Color("7a2b1d", 0.4), 1.1, true)


func _draw_awning(full: Rect2, accent: Color) -> void:
	# 顶边窄幅条纹招牌棚（仅画在 panel 最上缘 8px 内）
	var stripe_w := 18.0
	var x := full.position.x + 8.0
	var idx := 0
	while x < full.end.x - 8.0:
		var w := minf(stripe_w, full.end.x - 8.0 - x)
		draw_rect(Rect2(x, full.position.y + 1.0, w, 7.0), Color(accent, 0.34 if idx % 2 == 0 else 0.12), true)
		x += stripe_w
		idx += 1


func _draw_tape(r: Rect2, col: Color, rot: float) -> void:
	var pts := PackedVector2Array()
	var c := r.get_center()
	for p in [Vector2(-r.size.x * 0.5, -r.size.y * 0.5), Vector2(r.size.x * 0.5, -r.size.y * 0.5), Vector2(r.size.x * 0.5, r.size.y * 0.5), Vector2(-r.size.x * 0.5, r.size.y * 0.5)]:
		pts.append(c + (p as Vector2).rotated(rot))
	draw_colored_polygon(pts, col)


func _rounded_card(r: Rect2, bg: Color, edge: Color, rad := 20) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1 if edge.a > 0.01 else 0)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(rad)
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.shadow_color = Color(0.25, 0.14, 0.06, 0.07)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	draw_style_box(sb, r)

func _draw_row() -> void:
	var full := Rect2(-pad_min, size + pad_min + pad_max)
	var base_ink := row_ink
	var accent := row_accent
	var cr := Rect2(Vector2(0, -pad_min.y + 2.0), Vector2(size.x, size.y + pad_min.y + pad_max.y - 4.0))
	var card_bg := Color("FFFBF4") if row_kind != "receipt" else Color("FFFDF8")
	if row_selected:
		card_bg = card_bg.lerp(accent, 0.12)
	elif row_index % 2 == 1:
		card_bg = card_bg.darkened(0.02)
	_rounded_card(cr, card_bg, Color(accent, 0.34 if row_selected else 0.2), 20)
	if wash > 0.001:
		draw_rect(full, Color(accent, 0.16 * wash), true)
	match row_kind:
		"ledger":
			if row_index % 2 == 1:
				draw_rect(full, Color(base_ink, 0.028), true)
			if row_selected:
				draw_rect(full.grow(-0.5), Color(accent, 0.065), true)
			_wline(Vector2(full.position.x + 6, full.end.y - 1), Vector2(full.end.x - 6, full.end.y - 1), Color(base_ink, 0.22), 0.95)
			draw_line(Vector2(full.position.x + 2, full.position.y + 2), Vector2(full.position.x + 2, full.end.y - 2), Color("b4513e", 0.18), 1.0, true)
		"receipt":
			if row_selected:
				draw_rect(full, Color(accent, 0.075), true)
			draw_dashed_line(Vector2(full.position.x + 6, full.end.y - 1), Vector2(full.end.x - 6, full.end.y - 1), Color(base_ink, 0.2), 0.9, 3.5, true, true)
		"tag":
			if row_selected:
				draw_rect(full, Color(accent, 0.085), true)
			_wrect(full.grow(-0.8), Color(base_ink, 0.16 if not row_selected else 0.34), 1.0)
			# 票据左缘打孔圆与分隔虚线
			_circle(Vector2(full.position.x + 3.5, full.position.y + 11), 2.4, Color(base_ink, 0.32), 1.0)
			_circle(Vector2(full.position.x + 3.5, full.end.y - 11), 2.4, Color(base_ink, 0.32), 1.0)
			draw_line(Vector2(full.position.x + 12, full.position.y + 6), Vector2(full.position.x + 12, full.end.y - 6), Color(accent, 0.5 if row_selected else 0.22), 1.4, true)
		"market":
			if row_selected:
				draw_rect(full, Color(accent, 0.08), true)
			draw_rect(Rect2(full.position.x + 1.0, full.position.y + 4.0, 3.4, full.size.y - 8.0), Color(accent, 0.85 if row_selected else 0.36), true)
			draw_line(Vector2(full.position.x + 8, full.end.y - 1), Vector2(full.end.x - 6, full.end.y - 1), Color(base_ink, 0.24), 1.1, true)
			draw_line(Vector2(full.position.x + 8, full.end.y - 3), Vector2(full.end.x - 6, full.end.y - 3), Color(base_ink, 0.1), 0.8, true)
		"poster":
			draw_rect(full, Color(accent, 0.07 if not row_selected else 0.12), true)
			_wrect(full.grow(-0.5), Color(accent, 0.5), 1.3)
			_wrect(full.grow(-4.0), Color(accent, 0.22), 0.8)
		_:
			# 文具角括号与细底线（无塑料圆框感）
			if row_selected:
				draw_rect(full, Color(accent, 0.065), true)
			_wline(Vector2(full.position.x + 6, full.end.y - 1), Vector2(full.end.x - 6, full.end.y - 1), Color(base_ink, 0.18), 0.95)
			var bc := Color(accent, 0.45 if row_selected else 0.24)
			for corner in [full.position + Vector2(1, 1), Vector2(full.end.x - 1, full.position.y + 1), Vector2(full.position.x + 1, full.end.y - 1), full.end - Vector2(1, 1)]:
				var sx := 1.0 if corner.x < full.get_center().x else -1.0
				var sy := 1.0 if corner.y < full.get_center().y else -1.0
				draw_line(corner, corner + Vector2(sx * 8, 0), bc, 1.2, true)
				draw_line(corner, corner + Vector2(0, sy * 8), bc, 1.2, true)
	if row_selected and row_kind != "poster":
		# 手写勾选小勾，落在页边内
		var ck := Vector2(full.position.x + 1.5, full.get_center().y)
		draw_polyline(PackedVector2Array([ck, ck + Vector2(2.4, 3.0), ck + Vector2(6.0, -3.4)]), Color(accent, 0.85), 1.5, true)


func _draw_mark() -> void:
	var kind: String = theme_data.get("kind", "letter")
	var accent: Color = _c("c_accent", 0.85)
	var c := size * 0.5
	match kind:
		"florist", "garden":
			_flower(c, minf(size.x, size.y) * 0.44, 5, accent, Color("d6a34c", 0.85))
		"tea":
			_leaf(c + Vector2(-3, 7), -1.05, 15.0, accent)
		"pine":
			for k in 5:
				draw_line(c + Vector2(0, 7), c + Vector2((k - 2) * 3.4, -7.0 + absf(k - 2) * 2.0), accent, 1.2, true)
		"coffee":
			_coffee_bean(c, minf(size.x, size.y) * 0.85, accent)
		"milktea":
			_cup(c, minf(size.x, size.y) * 0.9, accent, true)
		"wagashi":
			_circle(c, minf(size.x, size.y) * 0.38, accent, 1.3)
			draw_circle(c + Vector2(4, -4), 5.5, theme_data["c_paper"], true, -1.0, true)
		"bakery":
			_wheat(c + Vector2(0, 9), 18.0, accent)
		"chestnut":
			_chestnut(c, minf(size.x, size.y) * 0.9, accent)
		"candy":
			_spiral(c, minf(size.x, size.y) * 0.44, accent, 1.3)
		"diner", "stall", "braise":
			_lantern(c, minf(size.x, size.y) * 0.75, accent)
		"tofu":
			draw_rect(Rect2(c - Vector2(7, 5), Vector2(14, 11)), Color(accent, 0.14), true)
			_wrect(Rect2(c - Vector2(7, 5), Vector2(14, 11)), accent, 1.2)
		"fish":
			_fish(c, minf(size.x, size.y) * 0.9, accent)
		"produce":
			_carrot(c, minf(size.x, size.y) * 0.95, accent, Color("568238", 0.85))
		"fruit":
			_citrus(c, minf(size.x, size.y) * 0.92, accent)
		"nuts":
			_chestnut(c, minf(size.x, size.y) * 0.88, accent)
		"goods":
			_circle(c, minf(size.x, size.y) * 0.4, accent, 1.3)
			for p in [Vector2(-2.4, -2.4), Vector2(2.4, -2.4), Vector2(-2.4, 2.4), Vector2(2.4, 2.4)]:
				draw_circle(c + p, 1.0, accent, true, -1.0, true)
		"paper":
			_crane(c - Vector2(9, 9), 18.0, accent)
		"photo":
			_wrect(Rect2(c - Vector2(8, 6), Vector2(16, 12)), accent, 1.2)
			_circle(c, 3.5, accent, 1.1)
		"ticket":
			_wrect(Rect2(c - Vector2(9, 5.5), Vector2(18, 11)), accent, 1.2)
			draw_dashed_line(Vector2(c.x + 3, c.y - 5), Vector2(c.x + 3, c.y + 5), accent, 1.0, 2.0, true, true)
		"laundry":
			_circle(c, minf(size.x, size.y) * 0.38, accent, 1.2)
			draw_arc(c, minf(size.x, size.y) * 0.24, -2.4, -1.2, 8, accent, 1.1, true)
		"vending":
			_cup(c, minf(size.x, size.y) * 0.88, accent, false)
		_:
			_leaf(c + Vector2(-3, 7), -1.05, 15.0, accent)
