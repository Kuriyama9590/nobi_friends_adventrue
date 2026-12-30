extends RefCounted
## 复用母版的整件家具、床品和窗帘。颜色只给当前房间的材质副本，照片放进原挂点。
const Furniture = preload("res://snow_street/family_furniture.gd")
const Album = preload("res://snow_street/album_view.gd")
const Library = preload("res://snow_street/winter_library.gd")
const Assets = preload("res://snow_street/library/furniture.res")
const MODELS := ["双人沙发软垫", "雪花小地毯", "金边桌饰", "伙伴相框"]
const Faces: Texture2D = preload("res://snow_street/badges.res")
const ROOT_NAME := "FamilyFurniture"
const ANCHORS := [
	[Vector3(2.42, .937, 10.002), Vector3(2.42, .937, 10.002)],
	[Vector3(5.11, .528, 4.19), Vector3(5.12, .528, 5.82)],
	[Vector3(7.72, .865, 6.46), Vector3(2.535, 1.209, 3.773)],
	[Vector3(2.02, 1.66, 8.75), Vector3(3.81, 1.66, 8.75)],
]
var root: Node3D
var pieces: Array[Node3D] = []
var owner: int = -1
var revision: int = -1
var _holiday := false
var _last_details: Dictionary = {}
var _missing_prints := 0
var _curtains: Dictionary = {}
var _linen: Dictionary = {}


func install(game) -> void:
	var lounge: Node3D = game.get_node("Rooms/Lounge")
	if is_instance_valid(root) and root.get_parent() == lounge:
		return
	root = Node3D.new()
	root.name = ROOT_NAME
	lounge.add_child(root)
	pieces.clear()
	_last_details.clear()
	_missing_prints = 0
	_curtains.clear()
	_linen.clear()
	# 电视区双人沙发及三张软凳已在 rooms.scn。母版保留同源的可复用件，现场只加软装。
	for i: int in Furniture.ITEMS.size():
		var piece := Library.make(Assets, MODELS[i], {"town": game.interior})
		assert(piece != null, "缺少家具模型 " + MODELS[i])
		root.add_child(piece)
		pieces.append(piece)
		if i == Furniture.FRAME:
			_bind_photos(piece)
	owner = -1
	revision = -1
	update(game)


func _bind_photos(piece: Node3D) -> void:
	# 摆位取自母版的两个原相片挂点。头像继续使用原图集，随相框一起移动、转向和收回。
	for i: int in 2:
		var mount: Node3D = piece.get_node("Photo%d" % i)
		var photo := Sprite3D.new()
		photo.name = "Portrait"
		photo.texture = Faces
		photo.region_enabled = true
		photo.region_rect = Rect2(192 * i, 0, 192, 192)
		photo.pixel_size = .00091
		photo.shaded = true
		photo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mount.add_child(photo)


func _show_photo(game, side: int, id: String) -> void:
	var sprite: Sprite3D = pieces[Furniture.FRAME].get_node("Photo%d/Portrait" % side)
	var print_image: Texture2D = null
	_missing_prints &= ~(1 << side)
	if id != "" and game.has_method("photo_path"):
		print_image = Album.cached_photo_texture(game.photo_path(id))
	if print_image == null:
		if id != "":
			_missing_prints |= 1 << side
		sprite.texture = Faces
		sprite.region_enabled = true
		sprite.region_rect = Rect2(192 * side, 0, 192, 192)
		sprite.pixel_size = .00091
	else:
		# 宽幅合影保留画面两侧的伙伴，按最长边缩进原正方形相纸。
		sprite.texture = print_image
		sprite.region_enabled = false
		sprite.pixel_size = .00091 * 192. / maxf(print_image.get_width(), print_image.get_height())


func _curtain_color(game, shade: int) -> void:
	# house_top 的窗帘 003～006 及一楼北窗。仅替换金色布幅，铜环和绿色束带保留。
	for layer in ["Wall1N", "Upper"]:
		var node := game.get_node_or_null("Rooms/%s/Batch1" % layer) as MultiMeshInstance3D
		if not node or not node.multimesh or not node.multimesh.use_custom_data:
			continue
		if not _curtains.has(layer):
			_curtains[layer] = node.multimesh
		var source: MultiMesh = _curtains[layer]
		if shade < 0:
			node.multimesh = source
			continue
		var cloth := source.duplicate() as MultiMesh
		var tint := Color(Furniture.DYES[shade])
		for index in source.instance_count:
			var color := source.get_instance_custom_data(index)
			if not is_equal_approx(color.a, 3.140625) or color.to_html(false) != "e7ae58":
				continue
			tint.a = color.a
			cloth.set_instance_custom_data(index, tint)
		node.multimesh = cloth


func _quilt_color(game, shade: int) -> void:
	# 双人以上合盖的被子共用一套布，其余床位继续沿用各自床头的配色。
	for layer in ["Together", "Bundle", "Sleeping"]:
		var node := game.get_node_or_null("Rooms/%s/Linen" % layer) as MeshInstance3D
		if not node or not node.material_override is ShaderMaterial:
			continue
		if not _linen.has(layer):
			_linen[layer] = node.material_override
		var original: ShaderMaterial = _linen[layer]
		if shade < 0:
			node.material_override = original
			continue
		var dye := Color(Furniture.DYES[shade])
		var tones := PackedVector4Array()
		for i in 5:
			tones.append(Vector4(dye.r, dye.g, dye.b, 1.))
		var cloth := original.duplicate() as ShaderMaterial
		cloth.set_shader_parameter("bed_tones", tones)
		node.material_override = cloth


func _soft_goods(game, choices: Dictionary, changed_family: bool) -> void:
	if _last_details.get("curtain") != choices.get("curtain"):
		_curtain_color(game, choices.get("curtain", -1))
	if _last_details.get("quilt") != choices.get("quilt"):
		_quilt_color(game, choices.get("quilt", -1))
	for i in Furniture.PRINTS.size():
		var key: String = Furniture.PRINTS[i]
		var reselected: bool = game.sim.days.furniture.photo_revisions.get(key, -1) > revision
		if changed_family or reselected or _last_details.get(key) != choices.get(key) or (_missing_prints & (1 << i)) != 0:
			_show_photo(game, i, choices.get(key, ""))
	_last_details = choices


func _layout(state: Furniture) -> void:
	var layout := state.visible_layout()
	for item: int in pieces.size():
		var piece: Node3D = pieces[item]
		piece.visible = layout.has(item)
		if not piece.visible:
			continue
		var choice: Vector2i = layout[item]
		piece.position = ANCHORS[item][choice.x]
		piece.rotation.y = choice.y * TAU / float(Furniture.ITEMS[item][3])
		if item == Furniture.TRIM:
			var size: float = 1.0 if choice.x == 0 else .748
			piece.scale = Vector3(size, 1., size)
		if item == Furniture.FRAME:
			piece.rotation.y = -.24 if choice.y == 0 else .24


func _sit(game, who: int, slot: int) -> void:
	var sim = game.sim
	var person: Dictionary = sim.people[who]
	var model: Node3D = game.art.models[who]
	if not model.visible:
		return
	var elapsed: float = Furniture.REST - person.remaining
	var blend := smoothstep(0., Furniture.SETTLE, elapsed) * smoothstep(0., Furniture.SETTLE, float(person.remaining))
	var point: Vector3 = Furniture.SEATS[slot]
	if slot < 2 and sim.days.furniture.placed.has(Furniture.SOFA):
		point.y += .048
	var foot: Vector3 = sim.at(who)
	model.position = foot.lerp(point, blend) + Vector3.UP * (.09 * sin(PI * blend))
	model.rotation.y = lerp_angle(person.face, Furniture.YAW[slot], blend)
	var t: float = 0. if game.ui.motion_off else sim.time * 1.7 + who
	var pose: Dictionary = {}
	for side: String in ["left", "right"]:
		pose[side + "_foot"] = Transform3D(Basis(Vector3.RIGHT, -.55 * blend), Vector3(0., 6., 22.) * blend)
		pose[side + "_hand"] = Transform3D(Basis.IDENTITY, Vector3(0., 8. + sin(t), 19.) * blend)
	pose.head = Transform3D(Basis(Vector3.BACK, .055 * sin(t) * blend), Vector3.UP * (1.5 * sin(t) * blend))
	var reading = sim.days.furniture.reading
	if who in reading.readers and reading.step != Furniture.Reading.Step.WALK:
		var inward := (1. if slot == 0 else -1.) if reading.partner() >= 0 else 0.
		var turn := 0.
		if who == sim.selected and reading.turned_at >= 0. and not game.ui.motion_off:
			turn = sin(PI * clampf((sim.time - reading.turned_at) / .75, 0., 1.))
		pose.head = Transform3D(Basis(Vector3.UP, inward * .135 * blend) * Basis(Vector3.RIGHT, .125 * blend), Vector3.DOWN * blend)
		pose.left_hand = Transform3D(Basis.IDENTITY, Vector3(5., 13., 23.) * blend)
		pose.right_hand = Transform3D(Basis.IDENTITY, Vector3(-5. - 8. * turn, 13. + 9. * turn, 23.) * blend)
	var cel := "smile"
	if game.ui.page == "电视机":
		cel = game.lounge.film_menu.seated_pose(game, who, pose)
	model.animate(pose, cel, sim.time, false)
	game.art.shadows[who].hide()
	game.art.bags[who].hide()
	game.art.icons[who].position += model.position - foot
	if who == sim.selected:
		game.art.ring.hide()


func update(game) -> void:
	if not is_instance_valid(root):
		return
	var state: Furniture = game.sim.days.furniture
	var page: String = game.ui.page
	if page != Furniture.PAGE or game.eve.active:
		state.reading.close(game.sim)
		state.reading.refresh = false
		state.section = ""
		state.cancel_preview()
	elif state.reading.refresh:
		# 家具页不像手帐那样逐帧比较待办。只在到座或中断时换一次内容。
		state.reading.refresh = false
		game.ui.rebuild.call_deferred()
	var holiday: bool = game.sim.days.tale.active() or game.sim.story > 0. or game.eve.active
	var in_lounge: bool = game.sim.actor().zone == 1 and not holiday
	if owner != state.get_instance_id() or revision != state.revision or holiday != _holiday:
		_soft_goods(game, {} if holiday else state.visible_details(), owner != state.get_instance_id())
		_holiday = holiday
		owner = state.get_instance_id()
		revision = state.revision
		_layout(state)
	elif _missing_prints != 0 and in_lounge and not root.visible:
		# 存档和原图可能分批搬回。只在重新进屋或布置变化时补读缺图的那一侧。
		_soft_goods(game, state.visible_details(), false)
	root.visible = in_lounge
	if not root.visible or page == "衣橱" or game.eve.active or game.sim.days.duet.action != "":
		return
	for who: int in game.sim.people.size():
		var slot := state.seated(game.sim, who)
		if slot >= 0:
			_sit(game, who, slot)
