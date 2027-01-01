extends RefCounted
## 试映沿用四张画片、客厅电视和随身餐具。落座与合照仍由生活场景管理。
const Film = preload("res://snow_street/family_film.gd")
const Tray = preload("res://snow_street/meal_tray.gd")
const CARDS = preload("res://snow_street/memory_cards.res")
const FACES = preload("res://snow_street/badges.res")
const MenuArt = preload("res://snow_street/menu_art.gd")
const Library = preload("res://snow_street/winter_library.gd")
const Props = preload("res://snow_street/library/eve_props.res")
# rooms.scn 一楼电视的黑色内屏，中心 (2.533, 1.951, 12.830)，厚 .066。
# 在朝向沙发的一面留 6 mm 间隔，原 16:9 画片完整留在内框里。
const TV := Vector3(2.533, 1.951, 12.791)
const WIDTH := 1.49
const CAPTIONS := [
	"一根胡萝卜，两个模特。快门还没按，左边的模特已经咬了一口。",
	"咔嚓！右边那半根也上镜了。是谁碰了快门？",
	"小手刚缩回来，锅里开出了一朵花。「快，趁它还没散！」",
	"照片里只剩一把勺子。两张底片一拼，胡萝卜倒是又长好了。下次，花开的时候就开饭吧。"
]
var _revision := 0
var _available: Array[int] = []
var screen: Sprite3D
var tray: Tray
var _on_tray := ""
var tuck: Node3D
var pillow: Node3D
var _reaction_at := INF
var _nap_at := INF
var _tuck_line: Label
const TUCK_SECONDS := 1.15


func shot(game) -> Array[Vector3]:
	# 用实际座号取左右两端，借用软凳时也给第三位留位置。
	var room = game.sim.days.furniture
	var left := INF
	var right := -INF
	var front := 0.
	for who in game.lounge.film.viewers:
		var point: Vector3 = room.SEATS[room.seated(game.sim, who)]
		left = minf(left, point.x)
		right = maxf(right, point.x)
		front = maxf(front, point.z)
	var middle := (left + right) * .5
	# 锅里的花、片尾的勺子先和沙发同框，再沿用递接的固定反拍看两人的反应。
	# 只切静帧，不锁按钮。中途退出没有待执行的镜头回调。
	var reaction: bool = game.lounge.film.step in [Film.Step.NAP, Film.Step.END] and game.sim.time >= _reaction_at
	if is_instance_valid(tray) or reaction:
		# 从电视柜前反拍。两拍锁同一机位，碟子在画面里从一双手移到另一双手。
		# 按正常菜单左边的可用宽度取景。生活镜头已用 _sidebar_shift 居中。
		var viewport: Vector2 = game.get_viewport().get_visible_rect().size
		var edge: float = game.ui.panel.get_global_transform_with_canvas().origin.x
		var aspect := clampf(edge / viewport.y, .65, 2.)
		var eye := Vector3(middle, 1.89, 12.32)
		var aim := Vector3(middle, 1.47, 10.22)
		if front > 10.5:
			eye.y += (front - 10.) * .87
			aim.y -= .12
			aim.z += (front - 10.) * .55
		var height := maxf(1.55, (right - left + 1.13) / aspect)
		if front < 10.5:
			# 递接与打盹共用同一机位，给沙发外侧的靠枕留出位置。
			height = maxf(height, (right - left + 1.46) / aspect)
		if reaction and front > 10.5:
			# 近处软凳比沙发低 25 厘米。两张插镜一起放宽下沿，避免裁掉膝盖。
			height = maxf(height, 1.66 + (front - 10.))
		game.camera.fov = rad_to_deg(2. * atan(.5 * height / eye.distance_to(aim)))
		return [eye, aim]
	var x_mid := clampf(middle, 2.12, 2.72)
	var behind := Vector3(x_mid, 3.76, 9.43)
	game.camera.fov = 72. if game.lounge.film.viewers.size() == 3 else 68.
	return [behind, behind + Vector3(0., -2.09, 1.635)]


func seated_pose(game, who: int, pose: Dictionary) -> String:
	var film: Film = game.lounge.film
	var care := film.step in [Film.Step.NAP, Film.Step.END]
	if (not care and not is_instance_valid(tray)) or film.viewers.size() < 2 or who not in [film.viewers[0], film.viewers[1]]:
		return "smile"
	var room = game.sim.days.furniture
	var a: int = room.seated(game.sim, film.viewers[0])
	var b: int = room.seated(game.sim, film.viewers[1])
	if a < 0 or b < 0:
		return "smile"
	var side := signf(room.SEATS[b].x - room.SEATS[a].x)
	if who == film.viewers[1]:
		side = -side
	if care:
		if who == film.viewers[1] and (film.step == Film.Step.NAP or film.blanket):
			# 外爪靠稳后不再随普通坐姿起伏。盖毯不重启落手，醒来再渐回当前呼吸相位。
			var outer := "left_hand" if side > 0. else "right_hand"
			var paw: Transform3D = pose[outer]
			var rest := smoothstep(0., .35, game.sim.time - _nap_at)
			if film.step == Film.Step.END:
				rest *= 1. - smoothstep(0., .35, game.sim.time - _reaction_at - TUCK_SECONDS)
			paw.origin.y = lerpf(paw.origin.y, 8., rest)
			pose[outer] = paw
		return _rest_pose(film, who, pose, side, a < 2 and b < 2, _tucked(game.sim, film))
	# 只改坐姿已有的关节输入，仍经过角色自己的伸手限位。
	var passing := film.step == Film.Step.PASS
	var holding := who == film.viewers[0] if passing else who == film.viewers[1]
	var turn := side * (.21 if passing else .12)
	pose.head = Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, .08 if passing else .15), Vector3.ZERO)
	if holding:
		# 递者把碟子托向靠近同伴的一侧，接住后收回到接者胸前。
		for q in [-1., 1.]:
			var hand := "left_hand" if q < 0. else "right_hand"
			var reach := Vector3(-q * 37., 14., 122. if who == 4 else 48.)
			if passing:
				reach.x += side * 34.
				reach.y += 5.
			pose[hand] = Transform3D(Basis.IDENTITY, reach)
	elif passing:
		var hand := "right_hand" if side > 0. else "left_hand"
		pose[hand] = Transform3D(Basis.IDENTITY, Vector3(side * 7., 13., 38.))
	return "smile"


# 沿用电视画片和反拍的时钟。只换静姿，不另排回调，也不重建按键。
func _tucked(sim, film: Film) -> bool:
	return film.step == Film.Step.END and film.blanket and sim.time < _reaction_at + TUCK_SECONDS


func _rest_pose(film: Film, who: int, pose: Dictionary, side: float, together: bool, tucked: bool) -> String:
	var mate := who == film.viewers[1]
	var hand := "right_hand" if side > 0. else "left_hand"
	if film.step == Film.Step.NAP or tucked:
		if mate:
			# 只在同一张沙发上向邻座歪头。隔着软凳时在自己座位上低头打盹。
			var lean := side if together else 0.
			pose.head = Transform3D(Basis(Vector3.BACK, -.32 * lean) * Basis(Vector3.RIGHT, .19),
					Vector3(6. * lean, -10., 3.))
			return "sleep"
		pose.head = Transform3D(Basis(Vector3.UP, .3 * side) * Basis(Vector3.RIGHT, .12), Vector3.ZERO)
		if tucked and together:
			pose[hand] = Transform3D(Basis.IDENTITY, Vector3(side * 8., 18., 106. if who == 4 else 46.))
	elif film.blanket:
		# 醒来回望，邻座的手才一起搭到毯边。
		pose.head = Transform3D(Basis(Vector3.UP, .33 * side) * Basis(Vector3.RIGHT, -.06), Vector3.ZERO)
		if together or mate:
			pose[hand] = Transform3D(Basis.IDENTITY, Vector3(side * 8., 18., 106. if who == 4 else 46.))
	elif mate:
		# 不盖时看回电视，外侧手指向画片，避开邻座的脸。
		pose.head = Transform3D(Basis(Vector3.RIGHT, -.14), Vector3.ZERO)
		var outer := "left_hand" if side > 0. else "right_hand"
		pose[outer] = Transform3D(Basis.IDENTITY, Vector3(side * 26., 18., 112. if who == 4 else 52.))
	return "smile"


func _share_sofa(sim, film: Film) -> bool:
	var room = sim.days.furniture
	return room.seated(sim, film.viewers[0]) in [0, 1] and room.seated(sim, film.viewers[1]) in [0, 1]


func hold(game) -> void:
	var film: Film = game.lounge.film
	if is_instance_valid(pillow):
		var mate: Node3D = game.art.models[film.viewers[1]]
		var lead: Node3D = game.art.models[film.viewers[0]]
		var side := signf(mate.position.x - lead.position.x)
		# 靠在邻座外侧的扶手上，向内斜靠。盖腿、醒来时仍留在同一处。
		var sideways := .30 if film.viewers.size() == 3 else .35
		pillow.global_position = mate.global_position + Vector3(sideways * side, .245, .24)
		pillow.rotation = Vector3(-.14, -.24 * side, .23 * side)
		pillow.visible = mate.visible and lead.visible
	if is_instance_valid(tuck):
		var mate: Node3D = game.art.models[film.viewers[1]]
		var lead: Node3D = game.art.models[film.viewers[0]]
		var size: float = game.art.RATIO[film.viewers[1]]
		# 只在同一张沙发上合盖。用实际坐高跟随软垫，软凳上的小毯单独朝向伙伴膝前。
		if _share_sofa(game.sim, film):
			var toward := signf(mate.position.x - lead.position.x)
			tuck.rotation = Vector3(.16, -.045 * toward, .071 * toward)
			tuck.scale = Vector3.ONE * 1.49
			tuck.global_position = lead.global_position.lerp(mate.global_position, .5) + Vector3(0., .18, .35)
		else:
			tuck.rotation = Vector3(.42, mate.rotation.y, .065)
			tuck.scale = Vector3.ONE * (.83 * size)
			tuck.global_position = mate.global_position + Vector3(0., .155, .29).rotated(Vector3.UP, mate.rotation.y) * size
		tuck.visible = mate.visible
		return
	if not is_instance_valid(tray):
		return
	var who := film.viewers[0 if film.step == Film.Step.PASS else 1]
	var holder: Node3D = game.art.models[who]
	var size: float = game.art.RATIO[who]
	var grip: Vector3 = (holder.parts.left_hand.global_position + holder.parts.right_hand.global_position) * .5
	tray.global_position = grip + Vector3(0., .03, .105).rotated(Vector3.UP, holder.rotation.y) * size
	tray.rotation = Vector3(0. if tray.drinking else .24, holder.rotation.y, 0.)
	tray.scale = Vector3.ONE * size
	tray.show()


func _choices(sim, film: Film) -> Array[int]:
	var ids: Array[int] = []
	for who: int in sim.people.size():
		if film.available(sim, who):
			ids.append(who)
	return ids


func _live(ui, film: Film) -> bool:
	if ui.page != Film.PAGE or not film.valid(ui.sim):
		return false
	return film.step >= Film.Step.WALK or ui.game.lounge.spot(ui.sim.actor()) == Film.PAGE


func sync(ui, film: Film) -> void:
	if not _live(ui, film):
		film.close(ui.sim)
		if ui.page == Film.PAGE:
			ui.show_page("")
			ui.sim.say("先回沙发，下次再一起看吧。")
		return
	if film.step in [Film.Step.TV, Film.Step.INVITE]:
		if _available != _choices(ui.sim, film):
			ui.rebuild()
	elif film.step >= Film.Step.WALK:
		var before := film.step
		film.settle(ui.sim)
		if film.step != before:
			ui.rebuild()
		elif is_instance_valid(_tuck_line) and not _tucked(ui.sim, film):
			_tuck_line.text = _awake_line(ui.sim, film)
			_tuck_line = null


func _button(ui, text: String, action: String, value: Variant = null, active := false, enabled := true) -> Button:
	var b: Button = ui.button(ui.content, text, _press.bind(ui, _revision, action, value), active, 19)
	b.custom_minimum_size.y = 74 if ui.phone else 60
	b.disabled = not enabled
	return b


func _face(who: int) -> AtlasTexture:
	var face := AtlasTexture.new()
	face.atlas = FACES
	face.region = Rect2(who * 192, 0, 192, 192)
	face.filter_clip = true
	return face


func _icon(b: Button, icon: Texture2D) -> void:
	b.icon = icon
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 48)


func _handoff(ui, film: Film) -> void:
	# 借座时纸签也跟着反打镜头的左右顺序，不用邀请顺序猜座号。
	var room = ui.sim.days.furniture
	var a: int = room.seated(ui.sim, film.viewers[0])
	var b: int = room.seated(ui.sim, film.viewers[1])
	if a < 0 or b < 0: return
	var mirrored: bool = room.SEATS[a].x > room.SEATS[b].x
	var row: HBoxContainer = ui.bar(ui.content)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in 5:
		var cell := TextureRect.new()
		cell.custom_minimum_size = Vector2(44, 44)
		cell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var slot := 4 - i if mirrored else i
		if slot == 0 or slot == 4:
			cell.texture = _face(film.viewers[0 if slot == 0 else 1])
		elif slot == (2 if film.step == Film.Step.PASS else 3):
			cell.texture = MenuArt.image(film.item)
		row.add_child(cell)


func _line(ui, text: String) -> Label:
	var line: Label = ui.label(ui.content, text, 18)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line


func _put_away() -> void:
	if is_instance_valid(tray):
		tray.hide()
		tray.queue_free()
	tray = null
	_on_tray = ""


func _clear_show() -> void:
	_put_away()
	_reaction_at = INF
	_nap_at = INF
	_tuck_line = null
	if is_instance_valid(tuck):
		tuck.hide()
		tuck.queue_free()
	tuck = null
	if is_instance_valid(pillow):
		pillow.hide()
		pillow.queue_free()
	pillow = null
	if is_instance_valid(screen):
		screen.hide()
		screen.queue_free()
	screen = null


func _frame(ui, i: int) -> void:
	var film: Film = ui.game.lounge.film
	if not is_instance_valid(screen):
		screen = Sprite3D.new()
		screen.name = "FilmScreen"
		screen.texture = CARDS
		screen.region_enabled = true
		screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		screen.rotation.y = PI
		screen.position = TV
		screen.pixel_size = WIDTH / 512.
		ui.game.get_node("Rooms/Lounge").add_child(screen)
		film.closed.connect(_clear_show, CONNECT_ONE_SHOT)
	screen.region_rect = Rect2(512 * (i % 2), 288 * (i / 2), 512, 288)
	var food := film.item if film.step in [Film.Step.PASS, Film.Step.CAUGHT] else ""
	if food != _on_tray:
		_put_away()
	if food != "" and not is_instance_valid(tray):
		_on_tray = food
		tray = Tray.new()
		tray.name = "FilmTray"
		tray.hide()
		screen.get_parent().add_child(tray)
		tray.set_table(ui.game.art, film.item, [film.viewers[1]], ui.sim.time)
	if film.step in [Film.Step.NAP, Film.Step.END] and _share_sofa(ui.sim, film) and not is_instance_valid(pillow):
		# 借用整只软枕，保留原件的包边与四角缝线，只在本场换白色枕面。
		var colors := {}
		pillow = Library.colored(Props, "零点软枕", colors, {"dd7863": Library.swatch(colors, "fff6e6")})
		pillow.name = "FilmPillow"
		pillow.scale = Vector3.ONE * (.84 if film.viewers.size() == 3 else .64)
		pillow.hide()
		screen.get_parent().add_child(pillow)
	if film.step == Film.Step.END and film.blanket and not is_instance_valid(tuck):
		tuck = Node3D.new()
		tuck.name = "FilmQuiltTuck"
		tuck.hide()
		# 分镜借用整件茶巾，保留原布面、两条织边及餐具色板。
		var cloth: Node3D = ui.game.art.supper.piece("餐桌茶巾")
		cloth.position = -Vector3(.61, .012, .036)
		tuck.add_child(cloth)
		screen.get_parent().add_child(tuck)
	_line(ui, CAPTIONS[i])


func _awake_line(sim, film: Film) -> String:
	var mate: String = sim.HEROES[film.viewers[1]]
	if _share_sofa(sim, film):
		return mate + " 醒了，和 " + sim.HEROES[film.viewers[0]] + " 相视一笑。两人腿上盖着同一条毯子。"
	return mate + " 醒了，腿上还盖着毯子。"


func page(ui, film: Film) -> void:
	_revision += 1
	var sim = ui.sim
	ui.badge.text = "电视机" if film.step == Film.Step.TV else "沙发电影夜"
	if film.step == Film.Step.CLOSED:
		_button(ui, "回到客厅", "leave")
		return
	var lead: String = sim.HEROES[film.viewers[0]]
	var mate: String = sim.HEROES[film.viewers[1]] if film.viewers.size() > 1 else ""
	if film.step in [Film.Step.TV, Film.Step.INVITE]:
		_available = _choices(sim, film)
	elif film.step >= Film.Step.PICK:
		# 让出电视和左右座位。保留原滚动容器、按钮尺寸及右上角收起键。
		ui.panel.size.x = 420.
		ui.panel.position.x = (ui.touch.right if ui.phone else 1256.) - ui.panel.size.x
	if film.message != "":
		_line(ui, film.message)
	match film.step:
		Film.Step.TV:
			_line(ui, "今晚想一起看短片，还是来滑一趟？")
			_button(ui, "选片 · " + Film.TITLE, "invite", null, true, sim.selected in _available)
			if sim.selected not in _available:
				ui.header("等手头的事忙完再选片吧。")
			_button(ui, "滑雪 · 雪夜下山", "ski")
			_button(ui, "关电视", "leave")
			return
		Film.Step.INVITE:
			_line(ui, lead + " 邀一两位伙伴同看，点名字可换人。")
			for who: int in sim.people.size():
				if who == sim.selected:
					continue
				var picked := who in film.viewers
				var free := who in _available
				var suffix := " · 已选" if picked else ""
				if not free:
					suffix = " · 取消邀请" if picked else " · 未到或正忙"
				var b := _button(ui, sim.HEROES[who] + suffix, "toggle", who, picked, picked or (free and film.viewers.size() < 3))
				_icon(b, _face(who))
			_button(ui, "一起入座", "begin", null, true, film.viewers.size() >= 2 and film.viewers.all(func(id): return id in _available))
			_button(ui, "返回电视", "back")
		Film.Step.WALK:
			_line(ui, "等大家在沙发边坐稳，就放" + Film.TITLE + "。")
		Film.Step.PICK:
			_frame(ui, 0)
			var snacks := film.treats(sim)
			ui.header("下次可以从小冰箱带瓶饮料。" if snacks.is_empty() else lead + " 的随身包 · 递给 " + mate + "，接住才吃一份。")
			for food: String in snacks:
				_icon(_button(ui, "递出 " + food + " × 1", "offer", food), MenuArt.image(food))
			_button(ui, "先不吃，接着看", "skip")
		Film.Step.PASS:
			_frame(ui, 1)
			_handoff(ui, film)
			_line(ui, lead + " 把" + film.item + "捧起来，递向 " + mate + "。")
			_button(ui, mate + " 接住了", "catch", null, true)
			_button(ui, "收回，重新挑", "return")
		Film.Step.CAUGHT:
			_frame(ui, 1)
			if film.item != "":
				_handoff(ui, film)
			_line(ui, mate + " 两只手捧住了" + film.item + "，朝 " + lead + " 点点头。" if film.item != "" else "大家都盯着屏幕上的小手。")
			_button(ui, "看看锅里", "next", null, true)
		Film.Step.NAP:
			_frame(ui, 2)
			_line(ui, mate + " 靠着软垫睡着了。")
			_button(ui, "把毯子盖在伙伴腿上", "blanket", true, true)
			_button(ui, "让伙伴靠着睡", "blanket", false)
		Film.Step.END:
			_frame(ui, 3)
			if not film.blanket:
				_line(ui, mate + " 揉揉眼睛，指了指那把勺子。")
			elif _tucked(sim, film):
				var shared := _share_sofa(sim, film)
				_tuck_line = _line(ui, lead + " 轻轻把毯子搭在两人腿上。" if shared else mate + " 的腿上盖好了小毯子。")
			else:
				_line(ui, _awake_line(sim, film))
			_button(ui, "一起拍张照", "photo")
			_button(ui, "散场，回到沙发", "finish", null, true)
			return
	_button(ui, "提前离开", "leave")


func _photo(ui, film: Film, revision: int) -> void:
	# 普通沙发镜头可能隔着电视柜。只在快门这一帧移到柜前，生活镜头的参数不变。
	# 等跟拍完成后再借相机，防止同帧的 _update_view 覆盖合照。无头没有绘制帧。
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_pre_draw
	if not is_instance_valid(ui) or revision != _revision or not _live(ui, film) \
			or film.step != Film.Step.END or not ui.visible or ui.game.snapping or ui.game.eve.active:
		return
	var camera: Camera3D = ui.game.camera
	var original := camera.transform
	var offset := camera.h_offset
	var fov := camera.fov
	camera.h_offset = 0.
	camera.fov = 68.
	camera.position = Vector3(2.43, 2.9, 12.4)
	camera.look_at(Vector3(2.43, 1.47, 10.18))
	var framed: int = ui.game.photo_subjects()
	if film.viewers.all(func(who): return (framed & (1 << who)) != 0):
		await ui.game.take_photo()
	else:
		ui.notice("还有伙伴没入镜，等大家坐好再试试。")
	if is_instance_valid(camera):
		camera.transform = original
		camera.h_offset = offset
		camera.fov = fov


func _press(ui, revision: int, action: String, value: Variant) -> void:
	var film: Film = ui.game.lounge.film
	# 上一页排队的触摸、回退再开的旧按钮都不能驱动新的一场。
	if revision != _revision or ui.page != Film.PAGE or ui.game.snapping or not ui.visible:
		return
	if action == "leave":
		film.close(ui.sim)
		ui.show_page("")
		return
	if not _live(ui, film):
		sync(ui, film)
		return
	var sim = ui.sim
	film.message = ""
	match action:
		"ski":
			film.close(sim)
			ui.game.skiing.open(ui.game)
			return
		"invite":
			if film.available(sim, sim.selected):
				film.step = Film.Step.INVITE
		"toggle": film.toggle(sim, value)
		"begin": film.begin(sim)
		"back":
			# 只收回邀请，电视页仍持有控制权。真正离场时才通知关闭。
			film.viewers.resize(1)
			film.step = Film.Step.TV
		"offer": film.offer(sim, value)
		"return":
			film.item = ""
			film.step = Film.Step.PICK
		"catch": film.catch_food(sim)
		"skip": film.step = Film.Step.CAUGHT
		"next":
			_nap_at = sim.time
			film.step = Film.Step.NAP
		"blanket":
			film.blanket = value
			film.step = Film.Step.END
		"photo":
			_photo(ui, film, revision)
			return
		"finish":
			var viewers := film.viewers.duplicate()
			if film.finish(sim):
				# 正常散场才转身面向客厅。借来的座位和后来排的任务仍由原行程控制。
				for who in viewers:
					var person: Dictionary = sim.people[who]
					if person.tasks.is_empty():
						person.face = clampf((person.p.x - TV.x) * 1.25, -.72, .72)
				ui.show_page("")
				sim.say("电影散场啦，今晚的故事写进了家庭日记。")
				return
	if action in ["next", "blanket"]:
		_reaction_at = sim.time + .9
	ui.content.get_parent().scroll_vertical = 0
	ui.rebuild()
