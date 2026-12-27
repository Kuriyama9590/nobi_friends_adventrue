extends SceneTree
## GLM 独立 GPU 取景：后院菜园真实走完种、拔、比高、垫书，并用真实 P 键和触屏快门拍照。
## 只允许 glm-days 专用隔离桌面跑器调用；相册标签逐一核对，出画必须没有专属标题。
const LIFE = preload("res://snow_street/life.tscn")
const Garden = preload("res://snow_street/patch_garden.gd")

var game
var sim
var ui
var art
var photos := 0
var album_ok := 0
var failures := 0

func _initialize() -> void:
	var flags := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "--isolated" in flags \
			or not "glm-days" in OS.get_user_data_dir():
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

func click(words: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if words in b.text and not b.disabled and b.visible:
			b.pressed.emit()
			return true
	return false

func key(code: int) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	game._unhandled_input(event)

func step(n: int) -> void:
	for i in n:
		game._process(.05)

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
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 750:
		step(1)
		await process_frame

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
	if ui.phone and is_instance_valid(ui.touch.shutter) and ui.touch.shutter.visible:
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
	key(KEY_P)
	for i in 6:
		await process_frame
	if sim.days.photos.is_empty():
		fail("相册没有收到照片 " + label)
	else:
		var text: String = sim.days.photos[0].label
		check(title_want in text, "相册标签含「%s」：%s" % [title_want, text])
		if title_want in text:
			album_ok += 1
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
	check(click("种胡萝卜"), "第一箱播种")
	step(14)
	check(click("请 Yesbi 浇水"), "请求 Yesbi 照料")
	step(17)
	sim.minutes = 1439.97
	step(4)
	await reopen()
	check(click("1 号") and click("自己浇水"), "第二天自己浇水")
	ui.show_page("")
	sim.minutes = 1439.97
	step(4)
	await reopen()
	check(click("1 号") and sim.days.garden.stage(sim, 0) == Garden.READY, "第三天成熟")
	var before: int = sim.bag.quantity(6, "胡萝卜")
	check(click("一起拔萝卜") and ui.page == "", "大家一起拔")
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
		check(ui.touch.shutter.visible, "比身高触屏快门")
	await aim("哪根更高？", "photo-higher", "比身高拍照")
	game._update_view()
	await snap(dir_tag("follow-distance"), "跟随距离")
	step(200)
	await reopen()
	check(click("垫本书重赛"), "垫书重赛入口")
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
		check(ui.touch.shutter.visible, "垫书触屏快门")
		ui.touch.shutter.pressed.emit()
		for i in 6:
			await process_frame
		if sim.days.photos.is_empty():
			fail("触屏快门没有收到照片")
		else:
			var text: String = sim.days.photos[0].label
			check("给大萝卜垫本书" in text, "触屏快门相册标签：" + text)
			if "给大萝卜垫本书" in text:
				album_ok += 1
	await reopen()
	check(click("1 号"), "选中一箱看提示")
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
	await snap(dir_tag("out-of-frame"), "出画取景")
	key(KEY_P)
	for i in 6:
		await process_frame
	if sim.days.photos.is_empty():
		fail("出画拍照没有收到照片")
	else:
		var text: String = sim.days.photos[0].label
		check(not ("哪根更高" in text or "垫本书" in text), "出画无专属标题：" + text)
		if not ("哪根更高" in text or "垫本书" in text):
			album_ok += 1
	game.camera.global_transform = keep
	game._update_view()
	check(sim.bag.quantity(6, "胡萝卜") == before + 2, "拍照与重赛不多给萝卜")
	print("GARDEN_VIEWS photos=", photos, " album=", album_ok, " failures=", failures)
	quit(1 if failures else 0)
