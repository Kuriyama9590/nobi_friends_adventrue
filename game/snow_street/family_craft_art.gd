extends RefCounted
## 预览与展架共用一张纸。只在作品或照片变化时重新绘制，存档保留笔迹和相册编号。
const Craft := preload("res://snow_street/family_craft.gd")
const Library := preload("res://snow_street/winter_library.gd")
const Assets := preload("res://snow_street/library/craft.res")
const MARGIN := 16
# 一枚彩印只算一笔。纸上、指尖和章盒用同一套笔画，颜色来自落章时的装扮。
const SnowFriend := preload("res://snow_street/snow_friend.gd")
const STAMP_RADIUS := [24., 36., 50.]
var root: Node3D
var cards: Array[MeshInstance3D] = []
var _owner := -1
var _revision := -1


static func _dot(image: Image, point: Vector2, radius: float, ink: Color) -> void:
	var center := Vector2i(point.round())
	var r := ceili(radius)
	for row in range(maxi(0, center.y - r), mini(image.get_height(), center.y + r + 1)):
		var dy := row - center.y
		var width := floori(sqrt(maxf(0.0, radius * radius - dy * dy)))
		var left := maxi(0, center.x - width)
		var right := mini(image.get_width(), center.x + width + 1)
		if left < right:
			image.fill_rect(Rect2i(left, row, right - left, 1), ink)


static func _line(image: Image, a: Vector2, b: Vector2, radius: float, ink: Color) -> void:
	var count := maxi(1, ceili(a.distance_to(b) / maxf(1.0, radius * 0.6)))
	for i in range(count + 1):
		_dot(image, a.lerp(b, float(i) / count), radius, ink)


static func _snow_stamp(surface: Variant, mark: Dictionary, ink: Color, icon: bool) -> void:
	var look: Array = mark.snow
	var scale: float = 15. if icon else STAMP_RADIUS[mark.size]
	var spin := Transform2D(mark.turn * PI / 4., Vector2(mark.points[0])).scaled_local(Vector2.ONE * scale)
	var pen := func(x: float, y: float, r: float, color: Color) -> void:
		var p: Vector2 = spin * Vector2(x, y)
		var width := maxf(r * scale, .85)
		if surface is CanvasItem:
			surface.draw_circle(p, width, Color(color, ink.a), true, -1., true)
		else:
			_dot(surface, p, width, color)
	var stroke := func(x: float, y: float, u: float, v: float, r: float, color: Color) -> void:
		var p: Vector2 = spin * Vector2(x, y)
		var q: Vector2 = spin * Vector2(u, v)
		var width := maxf(r * scale, .82)
		if surface is CanvasItem:
			var dye := Color(color, ink.a)
			surface.draw_line(p, q, dye, width * 2., true)
			surface.draw_circle(p, width, dye, true, -1., true)
			surface.draw_circle(q, width, dye, true, -1., true)
		else:
			_line(surface, p, q, width, color)
	var scarf := Color(SnowFriend.SCARF_COLS[look[0]])
	var coal := Color("433848")
	var twig := Color("875942")
	var snow := Color("fffdf7")
	var shadow := Color("d5e8ef")
	var edge := Color(ink, 1.) if ink.get_luminance() < .76 else Color("9bbcc9")
	# 左长右短。细枝的位置和角度也分别留出一点差别。
	stroke.call(-.31, .3, -.93, -.13, .047, twig)
	stroke.call(-.7, .03, -.73, -.2, .042, twig)
	stroke.call(-.74, .005, -.95, .054, .039, twig)
	stroke.call(.33, .27, .87, -.018, .05, twig)
	stroke.call(.7, .07, .78, -.13, .042, twig)
	stroke.call(.7, .07, .92, .1, .04, twig)
	pen.call(.02, .4, .51, edge)
	pen.call(.02, .4, .459, shadow)
	pen.call(-.005, .355, .423, snow)
	for y in [.36, .59]:
		pen.call(.01, y, .057, coal)
	pen.call(-.038, -.299, .422, edge)
	pen.call(-.038, -.299, .373, snow)
	for side: float in [-1., 1.]:
		var x := -.028 + .169 * side
		stroke.call(x + .027 * side, -.205, x + .081 * side, -.207, .045, Color("ffafaa"))
		if look[1] == 0 or (look[1] == 2 and side > 0.):
			stroke.call(x - .064, -.316, x, -.377, .032, coal)
			stroke.call(x, -.377, x + .058, -.332, .032, coal)
		else:
			pen.call(x, -.347, .052, coal)
	for k in range(5):
		pen.call(-.026 + (k - 2) * .079, -.087 - .013 * (k - 2) * (k - 2), .024, coal)
	stroke.call(-.023, -.242, .098, -.263, .036, Color("f37b24"))
	pen.call(-.022, -.239, .062, Color("ff9540"))
	# 围巾结和两道细穗。
	stroke.call(.203, .076, .366, .43, .096, scarf.darkened(.13))
	stroke.call(.292, .428, .408, .377, .022, Color("ffe8ab"))
	stroke.call(-.323, .031, -.037, .1, .089, scarf)
	stroke.call(-.037, .1, .309, .031, .089, scarf)
	pen.call(.241, .078, .093, scarf.lightened(.13))
	match look[2]:
		0:
			pen.call(-.076, -.625, .292, scarf)
			stroke.call(-.36, -.57, .244, -.642, .075, scarf.lightened(.38))
			pen.call(-.201, -.917, .097, edge)
			pen.call(-.201, -.917, .068, snow)
		1:
			for side: float in [-1., 1.]:
				stroke.call(-.04 + side * .225, -.59, -.04 + side * .34, -.948, .049, twig)
				stroke.call(-.04 + side * .282, -.76, -.04 + side * .489, -.827, .045, twig)
		2:
			pen.call(-.075, -.815, .158, Color("f89727"))
			pen.call(-.13, -.86, .033, Color("ffe5aa"))
			stroke.call(-.073, -.947, .054, -.982, .052, Color("4b9665"))
		3:
			var pail := Color("edaa2f")
			for step in 6:
				var t := step / 5.
				var w := .159 + .065 * t
				stroke.call(-.11 - w + .043 * t, -.875 + .248 * t, -.11 + w + .043 * t, -.925 + .248 * t, .04, pail)
			stroke.call(-.344, -.592, .213, -.664, .051, Color("cb7135"))


# 盖章、选章和落笔前的预览走同一套笔画。工具栏直接画矢量，成品仍印在原相纸上。
static func _motif(surface: Variant, mark: Dictionary, ink: Color, icon := false) -> void:
	if mark.motif == Craft.SNOW:
		_snow_stamp(surface, mark, ink, icon)
		return
	var center := Vector2(mark.points[0])
	var radius: float = [14.0, 22.0, 33.0][mark.size]
	var turn: float = mark.turn * PI / 4.0
	var point := func(x: float, y: float) -> Vector2:
		return center + Vector2(x, y).rotated(turn) * radius
	var line := func(a: Vector2, b: Vector2, width: float = 0.08) -> void:
		if surface is CanvasItem:
			surface.draw_line(a, b, ink, radius * width * 2.0, true)
			surface.draw_circle(b, radius * width, ink, true, -1.0, true)
		else:
			_line(surface, a, b, radius * width, ink)
	var dot := func(p: Vector2, r: float) -> void:
		if surface is CanvasItem:
			surface.draw_circle(p, r, ink, true, -1.0, true)
		else:
			_dot(surface, p, r, ink)
	match mark.motif:
		0:
			for i in range(6):
				var arm := Vector2.UP.rotated(turn + i * TAU / 6.0) * radius
				line.call(center, center + arm)
				for side in [-1, 1]:
					line.call(center + arm * 0.56, center + arm * 0.56 + arm.rotated(side * 0.8) * 0.35)
		1:
			for side in [-1, 1]:
				dot.call(point.call(side * 0.34, -0.26), radius * 0.43)
			for i in range(16):
				var t := i / 15.0
				line.call(point.call(-0.64 * (1.0 - t), 0.08 + t * 0.69), point.call(0.64 * (1.0 - t), 0.08 + t * 0.69))
		2:
			var previous := center + Vector2.UP.rotated(turn) * radius
			for i in range(1, 11):
				var next := center + Vector2.UP.rotated(turn + i * PI / 5.0) * radius * (1.0 if i % 2 == 0 else 0.46)
				line.call(previous, next, 0.10)
				line.call(center, next, 0.10)
				previous = next
		3:
			line.call(point.call(-0.64, 0.73), point.call(0.54, -0.68))
			for i in range(5):
				var b: Vector2 = point.call(-0.48 + i * 0.23, 0.53 - i * 0.27)
				for side in [-1, 1]:
					line.call(b, b + Vector2(0.2 + side * 0.37, -0.32 + side * 0.3).rotated(turn) * radius, 0.1)
		4:
			for i in range(9):
				var t := i / 8.0
				dot.call(point.call(0.18 - t * 0.62, -0.26 + t), radius * (0.34 - 0.27 * t))
			for i in [-1, 0, 1]:
				line.call(point.call(0.22, -0.43), point.call(0.2 + i * 0.36, -0.9), 0.11)
		5:
			var a: Vector2 = point.call(-0.62, -0.04)
			var b: Vector2 = point.call(0.62, -0.04)
			line.call(a, point.call(0.0, -0.85), 0.14)
			line.call(b, point.call(0.0, -0.85), 0.14)
			line.call(a, point.call(-0.62, 0.68), 0.11)
			line.call(b, point.call(0.62, 0.68), 0.11)
			line.call(point.call(-0.62, 0.68), point.call(0.62, 0.68), 0.11)
			line.call(point.call(0.0, 0.68), point.call(0.0, 0.22), 0.17)


static func _photo_data(game, id: String) -> PackedByteArray:
	if "photo_library" in game:
		return game.photo_library.read(game,id).get("bytes",PackedByteArray())
	if id.is_empty() or not game.sim.days.photos.any(func(p): return p.id == id):
		return PackedByteArray()
	var path: String = game.photo_path(id)
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


static func _photo(game, id: String) -> Image:
	return _fit_photo(_photo_data(game, id))


static func _fit_photo(data: PackedByteArray) -> Image:
	if data.is_empty():
		return null
	var image := Image.new()
	if image.load_png_from_buffer(data) != OK or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGBA8)
	var box := Craft.SIZE - Vector2i.ONE * (MARGIN * 2)
	var ratio := minf(float(box.x) / image.get_width(), float(box.y) / image.get_height())
	image.resize(maxi(1, roundi(image.get_width() * ratio)), maxi(1, roundi(image.get_height() * ratio)), Image.INTERPOLATE_BILINEAR)
	return image


static func render(design: Dictionary, photo: Image = null) -> Image:
	var image := Image.create_empty(Craft.SIZE.x, Craft.SIZE.y, false, Image.FORMAT_RGBA8)
	var paper := Color(Craft.PAPERS[design.paper])
	image.fill(paper)
	if photo != null:
		var area := Rect2i(Vector2i.ZERO, photo.get_size())
		image.blit_rect(photo, area, (Craft.SIZE - area.size) / 2)
	elif design.photo != "":
		# 换机缺图时保留原作品笔迹，底图位置用空白相纸占位。
		image.fill_rect(Rect2i(Vector2i.ONE * MARGIN, Craft.SIZE - Vector2i.ONE * (2 * MARGIN)), paper.darkened(0.07))
	apply_marks(image, design, 0)
	return image


static func apply_marks(image: Image, design: Dictionary, first: int) -> void:
	for index in range(first, design.marks.size()):
		var mark: Dictionary = design.marks[index]
		var ink := Color(Craft.INKS[mark.ink])
		if mark.motif != -1:
			_motif(image, mark, ink)
			continue
		var radius: float = [1.6, 3.1, 5.2][mark.size]
		var previous := Vector2(mark.points.front())
		for p: Vector2i in mark.points:
			_line(image, previous, Vector2(p), radius, ink)
			previous = Vector2(p)
	var width := 12 if design.kind == 1 else 3
	var rim := Color(Craft.FRAMES[design.frame])
	for i in range(2):
		var color := rim if i == 0 else rim.lightened(0.34)
		var inset := i * width
		var band := width if i == 0 else 2
		var w := Craft.SIZE.x - 2 * inset
		var h := Craft.SIZE.y - 2 * inset
		image.fill_rect(Rect2i(inset, inset, w, band), color)
		image.fill_rect(Rect2i(inset, inset + h - band, w, band), color)
		image.fill_rect(Rect2i(inset, inset, band, h), color)
		image.fill_rect(Rect2i(inset + w - band, inset, band, h), color)


static func preview(game, design: Dictionary) -> ImageTexture:
	return ImageTexture.create_from_image(render(design, _photo(game, design.photo)))


static func _paint(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func install(game) -> void:
	if is_instance_valid(root):
		return
	var materials := {
		"ShelfWood": _paint(Color("946144")),
		"EdgeWood": _paint(Color("6a4232")),
		"SupportWood": _paint(Color("714a36")),
	}
	# 每个挂点有独立的画纸材质，避免换画时覆盖其他格子或别的家园。
	for slot in 3:
		var paper := _paint(Color.WHITE)
		paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		materials["Paper%d" % slot] = paper
	root = Library.make(Assets, "FamilyCraftShelf", materials)
	if root == null:
		push_error("无法加载手工台展架")
		return
	game.get_node("Rooms/Upper").add_child(root)
	cards.clear()
	for slot in 3:
		cards.append(root.get_node("Card%d" % slot) as MeshInstance3D)
	_owner = -1
	update(game)


func update(game) -> void:
	if not is_instance_valid(root):
		return
	var book: Craft = game.sim.days.craft
	if _owner == book.get_instance_id() and _revision == book.revision:
		return
	_owner = book.get_instance_id()
	_revision = book.revision
	for slot in cards.size():
		var id := book.displayed(slot)
		var card := cards[slot]
		card.visible = id >= 0
		var mat := card.material_override as StandardMaterial3D
		if id < 0:
			mat.albedo_texture = null
			continue
		var design: Dictionary = book.entry(id).design
		var image := render(design, _photo(game, design.photo))
		image.generate_mipmaps()
		mat.albedo_texture = ImageTexture.create_from_image(image)
