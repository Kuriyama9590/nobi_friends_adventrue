extends SceneTree
## 家庭拼图画面验收（GLM-5.3 Flash 测试岗）：由 verify_render.ps1 的
## snow_family_puzzle_view 批次在隔离桌面、独立存档和 Dummy 音频下运行。
## 覆盖桌面与触屏形态的选画、打乱、提示、原图与成品，核对裁片、焦点邻接、
## 画面亮度方差、尺寸与帧间隔。结尾输出 PUZZLE_VIEW <n> photos, 0 failures。

const Life = preload("res://snow_street/life.tscn")
const Print = preload("res://snow_street/family_puzzle_print.gd")
const Album = preload("res://snow_street/album_view.gd")

var game
var sim
var ui
var folder := ""
var photos := 0
var errors := 0


func _initialize() -> void:
	var app := OS.get_environment("APPDATA").replace("\\", "/")
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "/builds/verify/" in app or not "/glm-trees/puzzle-view-" in app \
			or not OS.get_user_data_dir().replace("\\", "/").begins_with(app):
		printerr("请使用 verify_render.ps1 -Test snow_family_puzzle_view 运行。")
		quit(2)
		return
	folder = app.get_base_dir() + "/"
	run.call_deferred()


func verify(ok: bool, item: String) -> void:
	if not ok:
		errors += 1
		print("FAIL ", item)


func push(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and word in b.text:
			b.pressed.emit()
			return true
	return false


func has_button(word: String) -> bool:
	for b in ui.content.find_children("*", "Button", true, false):
		if b.visible and not b.disabled and word in b.text:
			return true
	return false


func cells() -> Array:
	var frame: Control = ui.content.find_child("PuzzleBoard", true, false)
	return frame.find_children("Piece*", "Button", true, false) if frame != null else []


func capture(label: String) -> void:
	if ui.visible:
		ui.render()
	for i in 3:
		await RenderingServer.frame_post_draw
	var pic: Image = root.get_texture().get_image()
	if pic == null or pic.is_empty():
		verify(false, label + " 没有画面")
		return
	verify(pic.get_width() == 1280 and pic.get_height() == 800, "画面尺寸 " + label)
	verify(pic.save_png(folder + label + ".png") == OK, "写入 " + label)
	var avg := 0.
	var avg2 := 0.
	for x in 32:
		for y in 20:
			var c: float = pic.get_pixel(x * pic.get_width() / 32, y * pic.get_height() / 20).get_luminance()
			avg += c / 640.
			avg2 += c * c / 640.
	verify(avg > .02 and avg < .985 and avg2 - avg * avg > .0005, "画面亮度方差 " + label)
	print("SHOT ", label, " ", pic.get_size(), " mean=", snappedf(avg, .01))
	photos += 1


func open_tab() -> void:
	ui.show_page("生活")
	ui.render()
	push("小家的日常")
	push("家庭游戏")
	ui.rebuild()
	verify(push("家庭拼图"), "切到家庭拼图页签")


func settle() -> void:
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if sim.people.all(func(a): return a.tasks.is_empty()):
			break
	game._update_view()


func tex_pixels_equal(a: Texture2D, b: Texture2D) -> bool:
	## 缓存找回后是新对象：按尺寸与首层像素比较，不比较旧引用。
	if a == null or b == null:
		return false
	var ia: Image = a.get_image()
	var ib: Image = b.get_image()
	if ia == null or ib == null or ia.get_size() != ib.get_size():
		return false
	var da := ia.get_data()
	var db := ib.get_data()
	var top_a := ia.get_mipmap_offset(1) if ia.has_mipmaps() else da.size()
	var top_b := ib.get_mipmap_offset(1) if ib.has_mipmaps() else db.size()
	return da.slice(0, top_a) == db.slice(0, top_b)


func run() -> void:
	game = Life.instantiate()
	root.add_child(game)
	sim = game.sim
	ui = game.ui
	sim.days.tale.key = "end"
	sim.year = 2026
	sim.month = 12
	sim.date = 25
	sim.minutes = 770.
	game.tale.complete()
	sim.days.purse.unlock()
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
	ui.travel("冰箱")
	await settle()
	sim.people[1].zone = 1
	sim.people[1].p = sim.actor().p + Vector2(-1.2, 0.)
	open_tab()
	await capture("01-tab")
	verify(has_button("6 块　随手拼") and has_button("12 块　慢慢拼"), "选画页两种规格")
	push("6 块　随手拼")
	push("摊开拼图")
	ui.rebuild()
	await capture("02-table-6")
	var pile: Array = cells()
	verify(pile.size() == 6, "桌上六格")
	var piece_print = null
	if pile.size() > 0:
		for n in pile[0].find_children("*", "", true, false):
			if n is Print:
				piece_print = n
	verify(piece_print != null, "裁片挂载")
	if piece_print != null:
		verify(piece_print.across == 3 and piece_print.rows == 2, "六块裁 3x2")
	if pile.size() > 1:
		verify(pile[0].focus_mode == Control.FOCUS_ALL, "格子可聚焦")
		verify(pile[0].get_focus_neighbor(SIDE_RIGHT) == pile[0].get_path_to(pile[1]), "焦点右邻")
	if pile.size() > 1:
		pile[0].pressed.emit()
		pile[1].pressed.emit()
		ui.rebuild()
	await capture("03-swap")
	push("问问伙伴")
	ui.rebuild()
	await capture("04-hint")
	push("看原图")
	ui.rebuild()
	await capture("05-original")
	push("接着拼")
	ui.rebuild()
	var pieces: Array = sim.days.puzzle.board.pieces
	for step in 12:
		if sim.days.puzzle.solved():
			break
		var slot := -1
		for i in pieces.size():
			if pieces[i] != i:
				slot = i
				break
		var source := -1
		for i in pieces.size():
			if pieces[i] == slot:
				source = i
				break
		var now: Array = cells()
		if now.size() != 6 or slot < 0 or source < 0:
			break
		now[slot].pressed.emit()
		now[source].pressed.emit()
		pieces = sim.days.puzzle.board.pieces
		ui.rebuild()
	verify(sim.days.puzzle.solved(), "六块拼完整")
	await capture("06-solved")
	var frames := 0
	var acc := 0
	var last := Time.get_ticks_msec()
	var deadline := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var now_ms := Time.get_ticks_msec()
		acc += now_ms - last
		last = now_ms
		frames += 1
	verify(frames >= 10 and acc / maxi(frames, 1) <= 140., "帧间隔采样")
	print("FPS frames=", frames, " avg_ms=", snappedf(acc / float(maxi(frames, 1)), .1))
	push("再挑一幅")
	push("12 块　慢慢拼")
	push("摊开拼图")
	ui.rebuild()
	await capture("07-table-12")
	verify(cells().size() == 12, "桌上十二格")
	ui.phone = true
	if ui.touch.drawer == null:
		ui.touch.install(ui)
	ui.rebuild()
	open_tab()
	push("换一幅")
	await capture("08-phone-tab")
	verify(has_button("6 块　随手拼"), "触屏选画在")
	push("6 块　随手拼")
	push("摊开拼图")
	push("收走，换一幅")
	ui.rebuild()
	await capture("09-phone-table")
	var album_dir := DirAccess.open("user://")
	if album_dir != null:
		album_dir.make_dir_recursive("winter_album")
	var img := Image.create(480, 300, false, Image.FORMAT_RGBA8)
	img.fill(Color("3a6ea5"))
	img.save_png("user://winter_album/901.png")
	sim.days.add_print("901", "画面验收合影", false)
	ui.phone = false
	ui.touch.restore()
	for c in [ui.touch.actions, ui.touch.drawer, ui.touch.hours_label]:
		if is_instance_valid(c):
			c.hide()
	push("换一幅")
	push("从相册挑一张")
	ui.rebuild()
	verify(has_button("摊开拼图"), "留影选画在")
	push("下一张")
	push("上一张")
	push("12 块　慢慢拼")
	push("摊开拼图")
	push("收走，换一幅")
	ui.rebuild()
	var pile2: Array = cells()
	var got := false
	if pile2.size() == 12:
		for n in pile2[0].find_children("*", "", true, false):
			if n is Print and n.picture != null:
				got = true
	verify(got, "留影裁片带原图纹理")
	await capture("10-photo-table")
	# —— 软装实拍分支：窗帘逐槽配色、床品换装、相框照片，真实渲染后端下核对 ——
	var room_state = sim.days.furniture
	var art = game.furniture_art
	verify(art != null and art.pieces.size() == 4, "软装四件挂载")
	sim.days.purse.coins = 40
	verify(room_state.buy(sim, 3), "买下伙伴相框")
	verify(room_state.try_place(3, 1, 1) and room_state.commit(), "相框摆右侧")
	var img2 := Image.create(300, 300, false, Image.FORMAT_RGBA8)
	img2.fill(Color("2e7d32"))
	verify(img2.save_png("user://winter_album/902.png") == OK, "写入 902 原图")
	sim.days.add_print("902", "炉边合影", false)
	verify(room_state.try_detail(sim, "left", "901") and room_state.commit(), "左框挂 901")
	verify(room_state.try_detail(sim, "right", "902") and room_state.commit(), "右框挂 902")
	game._update_view()
	var frame_piece: Node3D = art.pieces[3]
	var left_face: Sprite3D = frame_piece.get_node("Photo0/Portrait")
	var right_face: Sprite3D = frame_piece.get_node("Photo1/Portrait")
	verify(left_face.texture == Album.cached_photo_texture(game.photo_path("901")),
			"左框挂 901 原图纹理")
	verify(not left_face.region_enabled, "宽幅 901 关闭区域裁剪")
	verify(absf(left_face.pixel_size - .00091 * 192. / 480.) < .000001, "宽幅按最长边缩进相纸")
	verify(right_face.texture == Album.cached_photo_texture(game.photo_path("902")),
			"右框挂 902 原图纹理")
	verify(absf(right_face.pixel_size - .00091 * 192. / 300.) < .000001, "方幅尺寸一致")
	var wipe := DirAccess.open("user://winter_album")
	verify(wipe != null and wipe.remove("901.png") == OK, "删除 901 模拟缺图")
	var face_tex: Texture2D = left_face.texture
	var right_tex: Texture2D = right_face.texture
	var cfg := "user://snow-family-puzzle-view.cfg"
	verify(sim.save_at(cfg) and sim.read_at(cfg), "换机缺图后单独重读状态")
	room_state = sim.days.furniture
	verify(room_state.details.get("left") == "901" and room_state.details.get("right") == "902",
			"重读后两侧编号记录保留")
	game._update_view()
	verify(left_face.texture != face_tex and left_face.texture == art.Faces and left_face.region_enabled,
			"缺图侧回退头像")
	verify(right_face.texture == right_tex, "右侧不受缺图影响")
	verify(img.save_png("user://winter_album/901.png") == OK, "找回 901 写回")
	verify(room_state.try_detail(sim, "left", "902") and room_state.commit(), "找回后重选触发刷新")
	verify(room_state.try_detail(sim, "left", "901") and room_state.commit(), "左框挂回 901")
	game._update_view()
	verify(left_face.texture != null and tex_pixels_equal(left_face.texture, ImageTexture.create_from_image(img)),
			"找回后像素与原图一致")
	var wall1: MultiMeshInstance3D = game.get_node_or_null("Rooms/Wall1N/Batch1")
	var upper: MultiMeshInstance3D = game.get_node_or_null("Rooms/Upper/Batch1")
	verify(wall1 != null and wall1.multimesh != null and wall1.multimesh.use_custom_data,
			"一楼窗帘批可读")
	verify(upper != null and upper.multimesh != null, "楼上窗帘批在")
	var src1: MultiMesh = wall1.multimesh
	var src2: MultiMesh = upper.multimesh
	verify(room_state.try_detail(sim, "curtain", 2) and room_state.commit(), "窗帘选湖蓝")
	game._update_view()
	verify(wall1.multimesh != src1 and upper.multimesh != src2, "两层窗帘都换染色副本")
	var gold := 0
	var tinted := 0
	var keep_same := true
	var keep_count := 0
	for i in wall1.multimesh.instance_count:
		var c: Color = wall1.multimesh.get_instance_custom_data(i)
		if is_equal_approx(c.a, 3.140625):
			gold += 1
			if c.to_html(false) == Color(room_state.DYES[2]).to_html(false):
				tinted += 1
		else:
			keep_count += 1
			if c != src1.get_instance_custom_data(i):
				keep_same = false
	verify(gold > 0 and tinted == gold, "金布逐槽染色 " + str(tinted) + "/" + str(gold))
	verify(keep_count > 0 and keep_same, "铜环束带槽保持原样")
	var gold2 := 0
	var tinted2 := 0
	for i in upper.multimesh.instance_count:
		var c2: Color = upper.multimesh.get_instance_custom_data(i)
		if is_equal_approx(c2.a, 3.140625):
			gold2 += 1
			if c2.to_html(false) == Color(room_state.DYES[2]).to_html(false):
				tinted2 += 1
	verify(gold2 > 0 and tinted2 == gold2, "楼上金布逐槽染色 " + str(tinted2) + "/" + str(gold2))
	var linen: MeshInstance3D = game.get_node("Rooms/Together/Linen")
	var base_mat: Material = linen.material_override
	verify(base_mat != null, "合铺床品原始材质在")
	verify(room_state.try_detail(sim, "quilt", 3) and room_state.commit(), "被套选蜂蜜")
	game._update_view()
	verify(linen.material_override != base_mat, "床品换蜂蜜材质副本")
	verify(room_state.try_detail(sim, "curtain", null) and room_state.commit(), "窗帘回原色")
	verify(room_state.try_detail(sim, "quilt", null) and room_state.commit(), "被套回原色")
	game._update_view()
	verify(wall1.multimesh == src1 and upper.multimesh == src2, "原色恢复原始 multimesh")
	verify(linen.material_override == base_mat, "床品恢复原始材质")
	ui.travel("客厅")
	await settle()
	game._update_view()
	verify(room_state.try_detail(sim, "curtain", 2) and room_state.commit(), "实拍前再染湖蓝")
	verify(room_state.try_detail(sim, "quilt", 3) and room_state.commit(), "实拍前被套蜂蜜")
	game._update_view()
	await capture("11-decor-living")
	verify(room_state.try_detail(sim, "curtain", null) and room_state.commit(), "收尾窗帘回原色")
	verify(room_state.try_detail(sim, "quilt", null) and room_state.commit(), "收尾被套回原色")
	game._update_view()
	print("PUZZLE_VIEW ", photos, " photos, ", errors, " failures")
	quit(1 if errors > 0 else 0)
