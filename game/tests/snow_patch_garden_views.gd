extends SceneTree
## 独立 GPU 取景：后院菜园种、拔、比高、垫书。三次菜单拍照，另测一次 P 键。
## 只允许独立隔离桌面跑器调用；相册标签逐一核对，出画必须没有专属标题。
const LIFE = preload("res://snow_street/life.tscn")
const Garden = preload("res://snow_street/patch_garden.gd")

var game
var sim
var ui
var art
var photos := 0
var album_ok := 0
var failures := 0

func normalized_dir(path: String) -> String:
	var value := path.replace("\\", "/")
	if not value.is_absolute_path() or ".." in value.split("/"):
		return ""
	value = value.simplify_path().trim_suffix("/")
	return value.to_lower() if OS.get_name() == "Windows" else value

func inside_verify(path: String, base: String) -> bool:
	if base.is_empty() or not path.begins_with(base + "/") or not DirAccess.dir_exists_absolute(path):
		return false
	# 不跟随验证目录内指向其他位置的目录链接。
	var current := path
	while current == base or current.begins_with(base + "/"):
		var parent := DirAccess.open(current.get_base_dir())
		if parent == null or parent.is_link(current.get_file()):
			return false
		if current == base:
			return true
		current = current.get_base_dir()
	return false

func isolated_dirs() -> bool:
	var base := normalized_dir(ProjectSettings.globalize_path("res://builds/verify/"))
	var app := normalized_dir(OS.get_environment("APPDATA"))
	var local := normalized_dir(OS.get_environment("LOCALAPPDATA"))
	var user := normalized_dir(OS.get_user_data_dir())
	return inside_verify(app, base) and inside_verify(local, base) \
			and user.begins_with(app + "/") and inside_verify(user, base) \
			and normalized_dir(ProjectSettings.globalize_path("user://")) == user

func _initialize() -> void:
	var flags := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() != "Dummy" \
			or "--isolated" not in flags or not isolated_dirs():
		printerr("GARDEN_VIEWS_ABORT 需要隔离图形环境、Dummy、--isolated 和独立验证目录")
		quit(2)
		return
	run.call_deferred()

func fail(context: String) -> void:
	failures += 1
	printerr("FAIL ", context)

func check(ok: bool, context: String) -> void:
	if not ok:
		fail(context)

func out_dir() -> String:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--shot-dir" and i + 1 < args.size():
			return args[i + 1] + "/"
	return "res://builds/verify/glm-days/shots/garden-views/"

func snap(path: String, tag: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im == null or im.is_empty():
		fail("空图 " + tag)
		return
	if im.save_png(path) != OK:
		fail("保存 " + tag)
		return
	photos += 1
	print("SNAP ", tag, " ", im.get_width(), "x", im.get_height())

func canvas_rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

func tap(button: Button) -> bool:
	if not is_instance_valid(button) or button.disabled or not button.is_visible_in_tree():
		return false
	var area := canvas_rect(button).intersection(root.get_visible_rect())
	if ui.content.is_ancestor_of(button):
		area = area.intersection(canvas_rect(ui.content.get_parent()))
	if not area.has_area():
		return false
	var point := area.get_center()
	var hit := [false]
	var observe := func(): hit[0] = true
	button.pressed.connect(observe, CONNECT_ONE_SHOT)
	if not ui.phone:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		root.push_input(motion, true)
		await process_frame
	for down in [true, false]:
		if ui.phone:
			var touch := InputEventScreenTouch.new()
			touch.index = 1
			touch.position = point
			touch.pressed = down
			root.push_input(touch, true)
		else:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			mouse.position = point
			mouse.global_position = point
			mouse.pressed = down
			root.push_input(mouse, true)
		await process_frame
		await process_frame
	if is_instance_valid(button) and button.pressed.is_connected(observe):
		button.pressed.disconnect(observe)
	return hit[0]

func click(words: String) -> bool:
	for i in 3:
		await process_frame
	for b: Button in ui.content.find_children("*", "Button", true, false):
		if words in b.text and not b.disabled and b.is_visible_in_tree():
			var scroll := ui.content.get_parent() as ScrollContainer
			scroll.ensure_control_visible(b)
			await process_frame
			return await tap(b)
	return false

func key(code: int) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)

func step(n: int) -> void:
	for i in n:
		game._process(.05)

func framing() -> Array:
	var camera: Camera3D = game.camera
	return [camera.get_camera_transform(), camera.get_camera_projection()]

func check_framing(before: Array, label: String) -> void:
	var after := framing()
	check(before[0].is_equal_approx(after[0]), label + " 相机位置和朝向不变")
	for column in 4:
		check(before[1][column].is_equal_approx(after[1][column]), label + " 投影矩阵不变")

func photo_ids() -> Array[String]:
	var ids: Array[String] = []
	for photo in sim.days.photos:
		ids.append(photo.id)
	return ids

func check_album(before: Array[String], title_want: String, label: String) -> void:
	for i in 40:
		if not game.snapping and sim.days.photos.size() > before.size():
			break
		await process_frame
	if game.snapping or sim.days.photos.size() != before.size() + 1:
		fail(label + " 相册应恰好新增一张")
		return
	var photo: Dictionary = sim.days.photos[0]
	var text: String = photo.label
	if photo.id in before or not FileAccess.file_exists(game.photo_path(photo.id)):
		fail(label + " 未生成独立照片文件")
		return
	if title_want.is_empty():
		check(not text.is_empty() and not ("哪根更高" in text or "垫本书" in text), "出画不记专属标题：" + text)
	else:
		check(text.ends_with(" · " + title_want), "相册标签应为「%s」：%s" % [title_want, text])

## 打开日常菜单点击「拍照」，验证快门别名、菜单收起和真实相片标题。
func menu_photo(title_want: String, label: String) -> void:
	var prior := failures
	var album_before := photo_ids()
	var before := framing()
	ui.render()
	if ui.expanded:
		ui.toggle_menu()
		for i in 3:
			await process_frame
	check(not ui.expanded and not ui.drawer.drawer.is_visible_in_tree(), "未开菜单时入口收起 " + label)
	if ui.phone:
		check(not ui.touch.shutter.is_visible_in_tree(), "未开菜单不透出日常快门 " + label)
	check(ui.compact.is_visible_in_tree(), "菜单入口可见 " + label)
	if not await tap(ui.compact):
		fail("菜单入口未收到点按 " + label)
		return
	for i in 3:
		await process_frame
	check(ui.expanded and ui.drawer.drawer.is_visible_in_tree(), "日常菜单已展开 " + label)
	check(ui.drawer.photo_button.is_visible_in_tree(), "拍照键在菜单内可见 " + label)
	check(ui.drawer.photo_button.get_global_rect().intersects(
			ui.drawer.drawer.get_global_rect()), "拍照键随菜单遮挡 " + label)
	if ui.phone:
		check(ui.touch.shutter == ui.drawer.photo_button, "快门别名指向菜单拍照 " + label)
		check(ui.touch.shutter.is_visible_in_tree(), "快门随菜单可见 " + label)
	check_framing(before, label + " 开菜单后")
	if not await tap(ui.drawer.photo_button):
		fail("拍照键未收到点按 " + label)
		return
	for i in 4:
		await process_frame
	check(not ui.expanded and not ui.drawer.drawer.is_visible_in_tree(), "菜单拍照后自动收起 " + label)
	if ui.phone:
		check(not ui.touch.shutter.is_visible_in_tree(), "收起后不残留日常快门 " + label)
	await check_album(album_before, title_want, label)
	check_framing(before, label + " 菜单拍照后")
	if failures == prior:
		album_ok += 1

func keyboard_photo(title_want: String) -> void:
	var before := framing()
	var ids := photo_ids()
	check(not ui.expanded and ui.page == "" and not game.snapping, "P 键单独拍照前菜单已收起")
	key(KEY_P)
	await check_album(ids, title_want, "P 键拍照")
	check_framing(before, "P 键拍照后")
	check(not ui.expanded and ui.page == "", "P 键拍照后没有打开菜单")

## 面板收起后等淡出结束再取图，避免半透明残影。
func close_panel() -> void:
	ui.show_page("")
	await create_timer(.5).timeout
	for i in 3:
		await process_frame

## 重赛立稳：面板淡出完成并保持至少 0.75 秒实景后才允许取图。
func rematch_settle() -> void:
	for i in 80:
		if ui.page == "" and not ui.panel.is_visible_in_tree():
			break
		step(1)
		await process_frame
	check(not ui.panel.is_visible_in_tree(), "重赛取图前面板已淡出")
	# 每帧只手动推进 .05 秒，慢速渲染时墙钟已经过了 .75 秒，动作可能才到半程。
	# 等真实画面和动作时钟都走满，超时后仍由角度断言判定，不能无限等待。
	var t0: int = Time.get_ticks_msec()
	var start: float = art.get("_time")
	for i in 120:
		if Time.get_ticks_msec() - t0 >= 750 and float(art.get("_time")) - start >= .75:
			break
		step(1)
		await process_frame
	check(float(art.get("_time")) - start >= .75, "重赛动作时钟确实走满 0.75 秒")

## 道具底应贴在 _top 实测表面上。
func grounded(m: MeshInstance3D, label: String) -> void:
	var box: AABB = m.get_aabb()
	var a: Vector3 = m.to_global(box.position)
	var b: Vector3 = m.to_global(box.end)
	var bottom: float = minf(a.y, b.y)
	var floor_y: float = art._top(Rect2(minf(a.x, b.x), minf(a.z, b.z),
			absf(b.x - a.x), absf(b.z - a.z)))
	check(absf(bottom - floor_y) < .01, "%s 底 %.3f 贴表面 %.3f" % [label, bottom, floor_y])

## 收获提示、快门、对话按钮都不得压在 Yesbi 的屏幕投影上。
func unblocked(tag: String) -> void:
	var screen: Vector2 = game.camera.unproject_position(
			game.art.models[4].global_position + Vector3.UP * .55)
	var areas: Array = []
	if is_instance_valid(ui.current) and ui.current.visible:
		areas.append(["收了N份", ui.current.get_global_rect()])
	if ui.phone and is_instance_valid(ui.touch.shutter) and ui.touch.shutter.is_visible_in_tree():
		areas.append(["快门", ui.touch.shutter.get_global_rect()])
	if is_instance_valid(ui.prompt) and ui.prompt.visible:
		areas.append(["对话提示", ui.prompt.get_global_rect()])
	for a in areas:
		check(not a[1].has_point(screen), "%s 的%s 不挡 Yesbi 投影 %s" % [tag, a[0], screen])

func walk() -> bool:
	for j in 2500:
		sim.update(.07, Vector2.ZERO, true)
		game._update_view()
		if sim.people.all(func(a): return a.tasks.is_empty() and not a.moving):
			return true
	return false

func reopen() -> void:
	key(KEY_F)
	for i in 3:
		await process_frame

func aim(title_want: String, tag: String, label: String) -> void:
	var ruler: MeshInstance3D = art.props.get("尺子")
	var carrot: MeshInstance3D = art.props.get("萝卜")
	if ruler == null or carrot == null or not ruler.is_visible_in_tree() or not carrot.is_visible_in_tree():
		fail(label + " 道具不在场")
		return
	var center: Vector3 = (ruler.to_global(ruler.get_aabb().get_center())
			+ carrot.to_global(carrot.get_aabb().get_center())) * .5
	var keep: Transform3D = game.camera.global_transform
	game.camera.global_transform = Transform3D(Basis.IDENTITY, center + Vector3(1., .6, 1.2))
	game.camera.look_at(center, Vector3.UP)
	await snap(dir_tag(tag), label)
	await menu_photo(title_want, label)
	if tag == "photo-higher":
		await keyboard_photo(title_want)
	game.camera.global_transform = keep
	game._update_view()

func dir_tag(tag: String) -> String:
	return out_dir() + tag + ".png"

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir()))
	game = LIFE.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio = false
	sim = game.sim
	var initial_photos: int = sim.days.photos.size()
	ui = game.ui
	art = game.garden_art
	sim.days.tale.key = "end"
	sim.date = 25
	sim.minutes = 760.
	game.tale.complete()
	for i in 5:
		sim.clear(i)
		sim.people[i].zone = 1
		sim.people[i].p = sim.PARTY[i]
	sim.visit(Garden.PLACE)
	check(walk() and sim.people.all(func(a): return a.zone == 3), "五只从厨房走到田埂")
	key(KEY_F)
	for i in 3:
		await process_frame
	check(ui.page == Garden.PLACE, "F 键打开看菜园")
	check(not ui.prompt.is_visible_in_tree(), "面板打开时 prompt 让位")
	check(not ui.bottom.is_visible_in_tree(), "面板打开时 bottom 让位")
	if ui.phone and is_instance_valid(ui.touch.actions):
		check(not ui.touch.actions.is_visible_in_tree(), "面板打开时触屏操作钮让位")
	await snap(dir_tag("garden-lids"), "暖盖菜园")
	check(await click("种胡萝卜"), "第一箱播种")
	step(14)
	check(await click("请 Yesbi 浇水"), "请求 Yesbi 照料")
	step(17)
	sim.minutes = 1439.97
	step(4)
	await reopen()
	check(await click("1 号"), "第二天选中一箱")
	check(await click("自己浇水"), "第二天自己浇水")
	ui.show_page("")
	sim.minutes = 1439.97
	step(4)
	await reopen()
	check(await click("1 号") and sim.days.garden.stage(sim, 0) == Garden.READY, "第三天成熟")
	var before: int = sim.bag.quantity(6, "胡萝卜")
	check(await click("一起拔萝卜") and ui.page == "", "大家一起拔")
	await close_panel()
	check(ui.current.visible, "收获提示在场")
	unblocked("拔萝卜提示")
	await snap(dir_tag("toast-yesbi"), "提示与Yesbi")
	step(22)
	check(art.props.has("萝卜") and art.props["萝卜"].visible and game.art.models[0].rotation.x > .01, "拔萝卜发力")
	await snap(dir_tag("pull-carrot"), "拔萝卜")
	step(50)
	check(art.props.has("尺子") and art.props["尺子"].visible, "Yesbi 举尺")
	check(game.art.models[4].parts.left_foot.rotation.x > .4, "Yesbi 踮脚")
	check(not art.props.has("书"), "第一趟不垫书")
	grounded(art.props["尺子"], "第一趟尺子落地")
	await snap(dir_tag("ruler-yesbi"), "举尺踮脚")
	var yes: Node3D = game.art.models[4]
	var feet: Vector3 = yes.global_position
	var keep_cam: Transform3D = game.camera.global_transform
	game.camera.global_transform = Transform3D(Basis.IDENTITY, feet + Vector3(.9, .45, 1.25))
	game.camera.look_at(feet + Vector3(0., .55, 0.), Vector3.UP)
	await snap(dir_tag("low-angle-yesbi"), "低角度")
	game.camera.global_transform = keep_cam
	game._update_view()
	if ui.phone:
		ui.render()
		check(not ui.touch.shutter.is_visible_in_tree(), "未开菜单不透出比身高快门")
	await aim("哪根更高？", "photo-higher", "比身高拍照")
	game._update_view()
	await snap(dir_tag("follow-distance"), "跟随距离")
	step(200)
	await reopen()
	check(await click("垫本书重赛"), "垫书重赛入口")
	var shown := false
	for j in 40:
		step(1)
		if art.props.has("书") and art.props["书"].visible:
			shown = true
			break
	check(shown, "书垫在大萝卜下")
	grounded(art.props["书"], "垫书落地")
	var btop: float = art.props["书"].to_global(art.props["书"].get_aabb().end).y
	var cbot: float = art.props["萝卜"].to_global(art.props["萝卜"].get_aabb().position).y
	check(absf(cbot - btop) < .01, "书顶 %.3f 接触萝卜尖 %.3f" % [btop, cbot])
	grounded(art.props["尺子"], "垫书尺子落地")
	print("垫书帧 书顶=", btop, " 萝卜底=", cbot)
	await rematch_settle()
	var watching: Array = art.get("_watching")
	if watching is Array and not watching.is_empty():
		var target: Vector3 = art.props["萝卜"].global_position
		var turned := 0
		var lines: PackedStringArray = []
		for i: int in watching:
			if i == Garden.YESBI:
				continue
			var friend: Node3D = game.art.models[i]
			var to_carrot: Vector3 = target - friend.global_position
			to_carrot.y = 0.
			if to_carrot.length() < .25:
				continue
			var facing := Vector3(sin(friend.rotation.y), 0., cos(friend.rotation.y))
			var dot: float = facing.normalized().dot(to_carrot.normalized())
			lines.append("%d 偏差%.2frad" % [i, acos(clampf(dot, -1., 1.))])
			if dot > .4:
				turned += 1
		print("围观=", watching, " ", " ".join(lines))
		check(turned >= 2, "立稳后至少 2 位伙伴转头围观")
	if ui.current.visible:
		unblocked("垫书提示")
	var book: MeshInstance3D = art.props.get("书")
	var big: MeshInstance3D = art.props.get("萝卜")
	if shown and book != null and big != null:
		var box: AABB = big.get_aabb()
		var foot: Vector3 = big.to_global(Vector3((box.position.x + box.end.x) * .5,
				box.position.y, (box.position.z + box.end.z) * .5))
		var keep_low: Transform3D = game.camera.global_transform
		game.camera.global_transform = Transform3D(Basis.IDENTITY, foot + Vector3(.3, 1.15, .62))
		game.camera.look_at(foot + Vector3(0., .02, 0.), Vector3.UP)
		await snap(dir_tag("book-under-low"), "垫书低机位")
		game.camera.global_transform = keep_low
		game._update_view()
		game.camera.global_transform = Transform3D(Basis.IDENTITY, foot + Vector3(.85, .07, .35))
		game.camera.look_at(foot + Vector3(0., .045, 0.), Vector3.UP)
		await snap(dir_tag("book-side-low"), "垫书侧面")
		game.camera.global_transform = keep_low
		game._update_view()
		print("----垫书帧坐标诊断----")
		var ruler2: MeshInstance3D = art.props.get("尺子")
		for row in [["萝卜", big], ["书", book], ["尺子", ruler2]]:
			var m: MeshInstance3D = row[1]
			if m == null:
				print(row[0], " 不在场")
				continue
			var bbox: AABB = m.get_aabb()
			print(row[0], " origin=", m.global_position,
					" 角min=", m.to_global(bbox.position), " 角max=", m.to_global(bbox.end),
					" 尺寸=", bbox.size)
		var yes2: Node3D = game.art.models[4]
		print("Yesbi origin=", yes2.global_position,
				" 左脚=", yes2.parts.left_foot.global_position)
		var xz: Array = [
			["萝卜XZ", Vector2(big.global_position.x, big.global_position.z)],
			["书XZ", Vector2(book.global_position.x, book.global_position.z)],
			["尺子XZ", Vector2(ruler2.global_position.x, ruler2.global_position.z)],
			["YesbiXZ", Vector2(yes2.global_position.x, yes2.global_position.z)]]
		for item in xz:
			print(item[0], " nav.ground(3)=", sim.nav.ground(3, item[1]),
					" nav.allows(3)=", sim.nav.allows(3, item[1]))
		print("相机=", game.camera.global_position,
				" 前向=", -game.camera.global_transform.basis.z)
	await snap(dir_tag("book-big-carrot"), "垫书")
	await aim("给大萝卜垫本书", "photo-book", "垫书拍照")
	if ui.phone:
		ui.render()
		check(not ui.touch.shutter.is_visible_in_tree(), "垫书菜单拍照后不残留快门")
	await reopen()
	check(await click("1 号"), "选中一箱看提示")
	await snap(dir_tag("hint-panel"), "提示面板")
	await close_panel()
	game._update_view()
	ui.render()
	if not ui.phone:
		check(ui.prompt.is_visible_in_tree(), "收起后 prompt 恢复可拍")
	check(ui.bottom.is_visible_in_tree(), "收起后 bottom 恢复可拍")
	if ui.phone and is_instance_valid(ui.touch.actions):
		check(ui.touch.actions.is_visible_in_tree(), "收起后触屏操作钮恢复可拍")
	var keep: Transform3D = game.camera.global_transform
	var ruler: MeshInstance3D = art.props["尺子"]
	var p: Vector3 = ruler.to_global(ruler.get_aabb().get_center())
	game.camera.global_transform = Transform3D(Basis.IDENTITY, p + Vector3(2.4, .9, .4))
	game.camera.look_at(p + Vector3(2.6, .1, -2.2), Vector3.UP)
	check(art.posing(sim) and not game.camera.is_position_in_frustum(p), "仍在举尺且尺子中心已出画")
	await snap(dir_tag("out-of-frame"), "出画取景")
	await menu_photo("", "出画日常拍照")
	game.camera.global_transform = keep
	game._update_view()
	check(sim.bag.quantity(6, "胡萝卜") == before + 2, "拍照与重赛不多给萝卜")
	check(album_ok == 3, "两张专属照和一张出画照均经菜单收进相册")
	check(sim.days.photos.size() == initial_photos + 4, "三次菜单拍照和一次独立 P 键拍照共新增四张")
	print("GARDEN_VIEWS photos=", photos, " album=", album_ok, " failures=", failures)
	quit(1 if failures else 0)
