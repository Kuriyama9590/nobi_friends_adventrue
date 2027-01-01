extends RefCounted
## 双联底板保留原挂点和木托。每格复用合影的小相纸整件，木火车沿用原车节。
const Wall = preload("res://snow_street/photo_wall.gd")
const Library = preload("res://snow_street/winter_library.gd")
const Furniture = preload("res://snow_street/library/furniture.res")
const Snapshot = preload("res://snow_street/library/fair_food.res")
const PRINT_AREA := Vector2(.636, .338)
const Train = preload("res://snow_street/outing_train.gd")
const Album = preload("res://snow_street/album_view.gd")
const SPOTS := [Vector2(3.65, 3.45), Vector2(3.65, 5.65)]
const WATCH_DEPTH := 6.8
const CENTER := Vector3(.57, 2.78, 4.82)
const SCALE := Vector3(4.24, 1.8, 6.6)
var root: Node3D
var paper: Array[Sprite3D] = []
var mounts: Array[Node3D] = []
var cars: Array[Node3D] = []
var _owner := 0
var _revision := -1
var _room := false
var _valid := []
var _loaded := []
var _spin := -1
var _start := 0.
var interrupted := false

func install(game) -> void:
	root = Node3D.new()
	root.name = "PhotoWall"
	game.get_node("Rooms/Wall1W").add_child(root)
	root.hide()
	var colors := {}
	for row in 2:
		var frame := Library.make(Furniture, "伙伴相框", {"town":game.interior})
		root.add_child(frame)
		frame.show()
		frame.rotation.y = PI / 2.
		frame.scale = SCALE
		frame.position = Vector3(.38, 2.77 - row * .695, CENTER.z)
		for i in 2:
			var anchor := frame.get_node("Photo%d" % i) as Node3D
			var mount := Library.colored(Snapshot, "小相纸", colors, {
				"ad6338": Library.swatch(colors, "99552f"),
				"fff2c8": Library.swatch(colors, "f6e3bf"),
				"bd8771": Library.swatch(colors, "d8c8ae")
			})
			anchor.add_child(mount)
			mount.scale = Vector3.ONE / SCALE
			mount.position.y = .03 if row == 1 else 0.
			mount.hide()
			mounts.append(mount)
			# 原件手持时有倾角。挂墙时摆正整件，原照片面在本地 z=.017。
			var snapshot := mount.get_node("Part01") as Node3D
			snapshot.rotation = Vector3.ZERO
			snapshot.scale = Vector3(1.63, 1.43, 1.3)
			snapshot.position.z = -.006
			# 卡纸和原照片面在手持版中偏上，挂墙时居中露出四条木边。
			var mat := snapshot.get_node("Part03") as Node3D
			mat.position.y = 0.
			var blank := snapshot.get_node("Part04") as Node3D
			blank.position.y = 0.
			var pic := Sprite3D.new()
			pic.name = "Print"
			# 快门相纸是实心矩形。桌面景深从不透明阶段取色，透明精灵会被整屏后处理盖掉。
			pic.transparent = false
			pic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pic.position.z = .019
			pic.hide()
			mount.add_child(pic)
			paper.append(pic)
	var train := Node3D.new()
	root.add_child(train)
	Train.build(train)
	for car in train.get_children():
		car.hide()
		car.rotation.y = PI / 2.
		car.scale = Vector3.ONE * .43
		cars.append(car)

static func nearby(sim) -> bool:
	var a: Dictionary = sim.actor()
	if a.zone != 1 or a.stair >= 0. or not Wall.available(sim): return false
	return a.p.distance_to(SPOTS[0]) < .78 or a.p.distance_to(SPOTS[1]) < .78

## 读图与相册共用住户、原片和摘要判定，解码同一份字节。
static func source(game, id: String) -> Dictionary:
	var d = game.sim.days
	var original: Dictionary = game.photo_library.read(game,id)
	if original.is_empty(): return {}
	var bytes: PackedByteArray = original.bytes
	var digest: String = original.sha256
	if bytes.size() < 45 or bytes.slice(0,16).hex_encode() != Album.PNG_IHDR or bytes.slice(-12).hex_encode() != Album.PNG_END: return {}
	# 验证和解码同一份字节。墙上仅保留缩略图，原件仍归相册。
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.is_empty(): return {}
	var ratio := 768. / maxf(image.get_width(), image.get_height())
	if ratio < 1.: image.resize(maxi(1, roundi(image.get_width()*ratio)), maxi(1, roundi(image.get_height()*ratio)), Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	return {"texture":ImageTexture.create_from_image(image), "ref":{"id":id, "sha256":digest, "family":Wall.family(d)}}

func invalidate() -> void:
	_revision = -1
	_valid.clear()
	_loaded.clear()
	for mount in mounts:
		mount.hide()
	for sprite in paper:
		sprite.texture = null
		sprite.hide()

func _refresh(game, state: Wall) -> void:
	_valid.clear()
	for slot in 4:
		var f: Dictionary = state.frames[slot]
		var sprite := paper[slot]
		mounts[slot].visible = not f.is_empty()
		if not _room or _loaded.is_empty() or _loaded[slot] != f:
			sprite.texture = source(game, f.id).get("texture") if not f.is_empty() else null
		sprite.visible = sprite.texture != null
		mounts[slot].get_node("Part01/Part04").visible = not sprite.visible
		# 换层首帧，paint 尚未恢复父墙的 visible。此时也必须先定好相纸尺寸。
		if not sprite.visible: continue
		var size := sprite.texture.get_size()
		sprite.pixel_size = minf(PRINT_AREA.x / size.x, PRINT_AREA.y / size.y)
		var row := Wall.subjects(game.sim.days, f.id)
		row.merge({"id":f.id, "slot":slot})
		_valid.append(row)
	_loaded = state.frames.duplicate(true)
	_revision = state.revision
	_spin = -1
	for i in cars.size():
		var slot := state.toys.find(i)
		var car := cars[i]
		car.visible = slot >= 0
		if car.visible:
			# 下排相框的底托顶面在本地 y=.036，车轮底面在原车节的 y=0。
			car.position = Vector3(.716, 2.075 + .036 * SCALE.y, CENTER.z + (.35 if slot == 0 else -.35))
			car.rotation.y = PI / 2.

func turn(game, slot: int) -> void:
	var id: int = game.sim.days.wall.toys[slot]
	if id < 0 or game.ui.motion_off or not root.is_visible_in_tree(): return
	if _spin >= 0: cars[_spin].rotation.y = PI / 2.
	_spin = id
	_start = game.sim.time

func sync(game) -> void:
	var s = game.sim
	var state: Wall = s.days.wall
	var here: bool = s.actor().zone == 1 and Wall.available(s) and not game.title.active
	var owner := state.get_instance_id()
	if owner != _owner:
		invalidate()
		_owner = owner
	root.visible = here
	if here and (not _room or _revision != state.revision): _refresh(game, state)
	_room = here
	if _spin >= 0:
		var t := clampf((s.time - _start) / 1.1, 0., 1.)
		cars[_spin].rotation.y = PI / 2. + .43 * sin(t * TAU) * sin(t * PI)
		if t == 1. or not here or game.ui.motion_off or game.ui.page != Wall.PAGE:
			cars[_spin].rotation.y = PI / 2.
			_spin = -1

func close_up(game) -> void:
	if game.ui.page != Wall.PAGE or not _room or game.snapping or game.sim.story > 0. or game.sim.is_bedtime(): return
	var cam: Camera3D = game.camera
	var screen: Vector2 = game.get_viewport().get_visible_rect().size
	var edge: float = game.ui.panel.get_global_transform_with_canvas().origin.x
	var aspect := clampf(edge / screen.y, .45, 2.)
	cam.fov = 41.
	var reach := maxf(2.5, 3.04 / aspect)
	cam.position = CENTER + Vector3(reach, reach * .092, .0)
	cam.look_at(CENTER)
	cam.h_offset = game._sidebar_shift(CENTER, 0.)

## 第六批只读接口。每次返回新数组，不占用角色、不排队，不读文件或计算摘要。
## spots 是一楼(zone=1)地面 (x,z)，与 people[i].p 同坐标。occupants 同序，收集固定站位半径 1.05
## 内及西墙前观看区域内的同层角色，按距两处站位较近者归组，[] 为空；玩家只在固定站位时计入。
## fixed_occupants 保留原固定站位半径 1.05 的结果，菜单占用仍只认它。调用方须排除第三人并再查
## 实际路线、双方空闲与中断，不得传送或清队。
## visible 表示当前楼层西墙显示且至少一张原图有效，不要求玩家镜头正对墙。photos 仅列当前住户、当前实例已校验且在墙上
## 的相片，slot 为 0..3，空位、失图和异户不返回。who 为 Array[int]，0..4 对应 HEROES；
## known=false 时 who=[] 表示未知，known=true 且 who=[] 是已知空镜。day=0 为拍摄日未知。
## busy 表示页面、近景、后台、离场、睡眠、故事或其他占用，必须中断；不可用时也须检查 visible。
static func _fixed_occupants(sim) -> Array:
	var fixed := [[], []]
	for i in sim.people.size():
		var a: Dictionary = sim.people[i]
		if a.zone != 1: continue
		for j in 2:
			if a.p.distance_to(SPOTS[j]) < 1.05: fixed[j].append(i)
	return fixed

static func _at_wall(p: Vector2) -> bool:
	return p.x > CENTER.x and p.x <= CENTER.x + WATCH_DEPTH \
			and absf(p.y - CENTER.z) <= SCALE.z * .5

func observe(game) -> Dictionary:
	var s = game.sim
	var shown: bool = is_instance_valid(root) and _owner == s.days.wall.get_instance_id() \
			and _revision == s.days.wall.revision and s.actor().zone == 1 and root.is_visible_in_tree() and Wall.available(s)
	var busy: bool = not shown or interrupted or game.ui.page != "" or game.ui.expanded or not game.ui.visible \
			or game.routes.visible or game.title.active or game.welcome.active or game.eve.active or game.arcade.active \
			or game.snapping or game.managing_saves() or game.confirming_save() or game.story_log.opened or game.album_viewing() \
			or game.workshop.active or game.fitting.active or game.yard.active or game.outing.active \
			or game.after.echo.active or game.tale.sleigh.active or game.skiing.visible or game.ui.concert_menu.active() \
			or s.meeting or s.story > 0. or s.days.night.active >= 0 or s.days.night.ending or s.is_bedtime() or s.pace <= 0. \
			or s.manual or s.days.furniture.reading.active() or s.days.games.active() or s.days.duet.action != "" or not s.days.bonds.action.is_empty()
	var fixed := _fixed_occupants(s)
	var occupants: Array = fixed.duplicate(true)
	var placed := {}
	for group in fixed:
		for i in group: placed[i] = true
	for i in s.people.size():
		if i == s.selected or placed.has(i): continue
		var a: Dictionary = s.people[i]
		# 扩展区只收独立行动的伙伴；与玩家同队或已关自动的同伴是随行状态，
		# 不占共看席位，也不能压掉固定站位两人的原演出。
		if a.zone != 1 or not a.auto or s.team(i).size() != 1: continue
		if not _at_wall(a.p): continue
		var d0: float = a.p.distance_to(SPOTS[0])
		var d1: float = a.p.distance_to(SPOTS[1])
		occupants[0 if d0 <= d1 else 1].append(i)
	var photos := []
	if shown:
		for entry in _valid:
			var pic := paper[entry.slot]
			if pic.texture and pic.is_visible_in_tree(): photos.append(entry.duplicate(true))
	return {"visible":not photos.is_empty(), "busy":busy, "zone":1, "spots":SPOTS.duplicate(),
			"occupants":occupants, "fixed_occupants":fixed, "photos":photos}
