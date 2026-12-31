extends SceneTree
## 家居布艺独立验收（GLM-5.3 Flash 测试岗）：details 的窗帘/被套配色与相册两侧照片、
## 相框门槛、预览/取消/收起/撤销/存读、坏档与旧档、生活页三种布置入口，以及
## 真实 Rooms 的上下楼窗帘、铜环束带保留、合铺床品 bed_tones、单只床头个人色、
## 故事镜头恢复。隔离无声运行，磁盘存档与测试 PNG 全落在隔离 user://。

const Life = preload("res://snow_street/life.tscn")
const Furniture = preload("res://snow_street/family_furniture.gd")
const Album = preload("res://snow_street/album_view.gd")
const Sim = preload("res://snow_street/life_state.gd")
const DAY := 20261225
const FILE := "user://snow-family-decor.cfg"

var game
var sim
var ui
var art
var count := 0
var errors := 0


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "/builds/verify/" in OS.get_user_data_dir().replace("\\", "/"):
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, item: String) -> void:
	count += 1
	if not ok:
		errors += 1
		if errors <= 25:
			print("FAIL ", item)


func bail(item: String) -> void:
	errors += 1
	print("ABORT ", item)
	print("SNOW_FAMILY_DECOR ", count, " checks ", errors, " failures")
	if game != null:
		game.free()
	quit(1)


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


func labels() -> String:
	var words := ""
	for l in ui.content.find_children("*", "Label", true, false):
		words += l.text + "\n"
	return words


func state() -> Furniture:
	return sim.days.furniture


func walk(place: String) -> void:
	ui.travel(place)
	for i in 2100:
		sim.update(.075, Vector2.ZERO, true)
		if sim.people.all(func(a): return a.tasks.is_empty()):
			break
	for i in 3:
		sim.update(.05, Vector2.ZERO, true)


func open_home_page() -> void:
	ui.show_page("小家的日常")
	ui.rebuild()


func run() -> void:
	game = Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	sim = game.sim
	ui = game.ui
	art = game.furniture_art
	sim.days.tale.key = "end"
	sim.year = 2026
	sim.month = 12
	sim.date = 25
	sim.minutes = 770.
	game.tale.complete()
	sim.days.purse.unlock()
	sim.days.purse.coins = 40
	for i in 5:
		sim.clear(i)
		sim.people[i].auto = false
	walk("冰箱")
	if errors > 0:
		bail("开场准备未通过")
		return

	# —— 生活页三种布置入口 ——
	open_home_page()
	check(push("家居布置") and ui.page == "家居布置", "客厅在家页进入家居布置")
	check(has_button("布置客厅"), "一楼入口指向客厅布置")
	check(push("布置客厅") and labels().contains("客厅布置"), "布置段列表在")
	check(push("窗帘与大被子"), "布艺段入口在")
	check(labels().contains("窗帘上下楼一起换"), "布艺页说明在")
	ui.show_page("小家的日常")
	ui.rebuild()
	walk("游戏室")
	check(sim.actor().zone == 2, "上楼到二楼")
	open_home_page()
	check(labels().contains("窗帘与被套"), "二楼在家页显示窗帘与被套入口")
	check(push("家居布置") and ui.page == "家居布置", "二楼进家居布置")
	check(has_button("各自的床头") and has_button("去布置客厅"), "二楼布艺页出口在")
	walk("后院菜园")
	check(sim.actor().zone == 3, "走到后院离家")
	open_home_page()
	check(has_button("回客厅布置"), "离家时提示回客厅布置")
	walk("冰箱")
	check(sim.actor().zone == 1, "回到一楼")
	if errors > 0:
		bail("入口检查未通过")
		return

	# —— 数据核心：details 校验 ——
	var fresh := Furniture.new()
	check(fresh.save()["owned"] == 1 and fresh.restore(fresh.save()) and fresh.owned == 1,
			"默认档往返")
	check(state().details.is_empty(), "开局无布艺选择")
	check(not state().try_detail(sim, "door", 2), "未知布置项拒绝")
	check(not state().try_detail(sim, "curtain", 5), "窗帘色号越界拒绝")
	check(not state().try_detail(sim, "curtain", -2), "负色号拒绝")
	check(not state().try_detail(sim, "curtain", "湖蓝"), "非整数色号拒绝")
	check(state().try_detail(sim, "curtain", 2), "预览窗帘湖蓝")
	check(state().samples.get("curtain") == 2 and state().details.is_empty(),
			"预览不直接入库")
	check(state().visible_details().get("curtain") == 2, "可见布置带预览")
	check(state().commit() and state().details.get("curtain") == 2 and state().samples.is_empty(),
			"确认后入库")
	check(state().undo_stack.size() == 1, "入库记一次撤销")
	check(state().undo() and state().details.is_empty(), "撤销回原色")
	check(state().try_detail(sim, "curtain", 2) and state().commit(), "重新选湖蓝")

	# —— 相框门槛与照片两侧 ——
	var photo_ok := DirAccess.open("user://")
	check(photo_ok != null and photo_ok.make_dir_recursive("winter_album") == OK, "相册目录")
	var img := Image.create(360, 220, false, Image.FORMAT_RGBA8)
	img.fill(Color("3a6ea5"))
	check(img.save_png("user://winter_album/801.png") == OK, "测试照片写入隔离相册")
	var img2 := Image.create(220, 220, false, Image.FORMAT_RGBA8)
	img2.fill(Color("6a4a8a"))
	check(img2.save_png("user://winter_album/802.png") == OK, "第二张照片写入")
	sim.days.add_print("801", "窗边合影", false)
	sim.days.add_print("802", "炉边合影", false)
	var photos_before: int = sim.days.photos.size()
	sim.days.add_print("805", "没有原图的编号", false)
	# add_print 是存档元数据层：跨机/缺 PNG 时仍须接受合法编号，缺图由画面回退处理。
	check(sim.days.photos.size() == photos_before + 1, "元数据层接受合法编号")
	check(not state().try_detail(sim, "left", "801"), "未摆相框时换照片被拒")
	check(state().message.contains("相框"), "提示先摆相框")
	var coins: int = sim.days.purse.coins
	check(state().buy(sim, Furniture.FRAME) and sim.days.purse.coins == coins - 4, "买相框扣 4 币")
	check(state().try_place(Furniture.FRAME, 1, 1) and state().commit(), "相框摆右侧")
	check(not state().try_detail(sim, "left", "803"), "相册缺号拒绝")
	check(state().message.contains("相册里找不到"), "缺号提示在")
	check(not state().try_detail(sim, "left", "九"), "非数字编号拒绝")
	check(not state().try_detail(sim, "left", 5), "照片值类型拒绝")
	check(state().try_detail(sim, "left", "801") and state().commit(), "左侧放进 801")
	check(state().details.get("left") == "801", "左侧照片入库")
	check(state().try_detail(sim, "right", "802") and state().commit(), "右侧放进 802")
	var undo_top: int = state().undo_stack.size()
	check(state().try_detail(sim, "left", "802") and state().commit(), "左侧换成 802")
	check(state().undo_stack.size() == undo_top + 1, "换照再记一次撤销")
	check(state().undo() and state().details.get("left") == "801", "撤销换照")
	check(state().try_detail(sim, "left", null) and state().commit(), "取下左侧入库")
	check(not state().details.has("left"), "取下后键移除")
	check(state().undo() and state().details.get("left") == "801", "撤销取下")
	check(state().try_detail(sim, "quilt", 3) and state().commit(), "被套选蜂蜜")
	check(state().try_detail(sim, "curtain", 1), "再预览窗帘莓红")
	state().cancel_preview()
	check(state().samples.is_empty() and state().details.get("curtain") == 2, "取消预览不动已入库")

	# —— 坏档与旧档 ——
	var good_save: Dictionary = state().save()
	check(good_save["details"].get("curtain") == 2 and good_save["details"].get("quilt") == 3
			and good_save["details"].get("left") == "801" and good_save["details"].get("right") == "802",
			"存档带全部布艺")
	var bads: Array = [
		{"door": 1},
		{"curtain": "红"},
		{"curtain": 9},
		{"curtain": 2.5},
		{"left": "九"},
		{"left": 801},
		{"right": "802", "curtain": "x"},
	]
	for i in bads.size():
		var probe := Furniture.new()
		check(not probe.restore({"version": 1, "owned": good_save["owned"],
				"placed": good_save["placed"], "details": bads[i]}), "坏 details %d 拒绝" % i)
	var no_frame := Furniture.new()
	check(not no_frame.restore({"version": 1, "owned": 1, "placed": {},
			"details": {"left": "801"}}), "未持相框时照片档拒绝")
	var stale := Furniture.new()
	check(stale.restore({"version": 1, "owned": good_save["owned"],
			"placed": good_save["placed"], "details": {"left": "803"}}),
			"缺记录照片档可读回")
	check(stale.details.get("left") == "803", "缺记录编号保留")
	var probe2 := Furniture.new()
	check(probe2.restore({"version": 1, "owned": 1, "placed": {}}), "无 details 旧档可读")
	check(probe2.details.is_empty(), "旧档布艺回默认")
	check(not probe2.restore({"version": 1, "owned": 1, "placed": {}, "details": {}, "extra": 1}),
			"多余键拒绝")
	var mix: Dictionary = sim.days.save()
	mix["photos"] = []
	mix["furniture"]["details"]["left"] = "801"
	var mixed_days := Sim.Days.new()
	var mixed_ok: bool = mixed_days.restore(mix)
	check(not mixed_ok or not mixed_days.furniture.details.has("left"),
			"未登记 ID 不得经 restore 混入相框")
	check(sim.save_at(FILE) and sim.read_at(FILE), "生活档存读")
	check(state().details.get("curtain") == 2 and state().details.get("left") == "801"
			and state().details.get("right") == "802" and state().details.get("quilt") == 3,
			"存读后布艺一致")
	check(state().try_detail(sim, "curtain", null) and state().commit(), "读档后窗帘先回原色")
	check(state().try_detail(sim, "quilt", null) and state().commit(), "读档后被套先回原色")
	game._update_view()
	if errors > 0:
		bail("数据核心未通过")
		return

	# —— 真实 Rooms：窗帘上下楼、铜环束带保留 ——
	var wall: MultiMeshInstance3D = game.get_node("Rooms/Wall1N/Batch1")
	var upper: MultiMeshInstance3D = game.get_node("Rooms/Upper/Batch1")
	var src_wall: MultiMesh = wall.multimesh
	var src_upper: MultiMesh = upper.multimesh
	# headless 的 dummy 渲染后端读不出 MultiMesh 实例数据。基线已在上文原色刷新后取，
	# 金色布幅逐槽染色与铜环束带保留由 snow_family_puzzle_view 的 GPU 分支覆盖。
	check(state().try_detail(sim, "curtain", 2) and state().commit(), "窗帘改湖蓝")
	game._update_view()
	var now_wall: MultiMesh = wall.multimesh
	var now_upper: MultiMesh = upper.multimesh
	check(now_wall != src_wall and now_upper != src_upper, "两层窗帘换成副本")
	check(state().try_detail(sim, "curtain", null) and state().commit(), "窗帘收回原色")
	game._update_view()
	check(wall.multimesh == src_wall and upper.multimesh == src_upper, "原色恢复原始 MultiMesh")

	# —— 真实 Rooms：合铺床品 bed_tones 与单只床头个人色 ——
	var bed_linen := {}
	for layer in ["Together", "Bundle", "Sleeping"]:
		var linen: MeshInstance3D = game.get_node("Rooms/%s/Linen" % layer)
		bed_linen[layer] = linen.material_override
	var others := []
	_collect_linen(game.get_node("Rooms"), others)
	var others_snap := []
	for node: MeshInstance3D in others:
		others_snap.append([node, node.material_override])
	check(state().try_detail(sim, "quilt", 1) and state().commit(), "被套改莓红")
	game._update_view()
	var berry := Color(Furniture.DYES[1])
	for layer in ["Together", "Bundle", "Sleeping"]:
		var linen: MeshInstance3D = game.get_node("Rooms/%s/Linen" % layer)
		var mat: ShaderMaterial = linen.material_override
		check(mat != bed_linen[layer], layer + " 床品换成材质副本")
		var tones: PackedVector4Array = mat.get_shader_parameter("bed_tones")
		check(tones.size() == 5, layer + " bed_tones 五位")
		var same := true
		for t in tones:
			if not (is_equal_approx(t.x, berry.r) and is_equal_approx(t.y, berry.g)
					and is_equal_approx(t.z, berry.b) and is_equal_approx(t.w, 1.)):
				same = false
		check(same, layer + " 合铺布染莓红")
		var src: ShaderMaterial = bed_linen[layer]
		var src_tones: PackedVector4Array = src.get_shader_parameter("bed_tones")
		check(src_tones.size() != 5 or not (is_equal_approx(src_tones[0].x, berry.r)
				and is_equal_approx(src_tones[0].y, berry.g)), "原始床品材质未被改写")
	for pair: Array in others_snap:
		check(pair[0].material_override == pair[1], "单只床头个人色不变")
	check(state().try_detail(sim, "quilt", null) and state().commit(), "被套收回原色")
	game._update_view()
	for layer in ["Together", "Bundle", "Sleeping"]:
		var linen: MeshInstance3D = game.get_node("Rooms/%s/Linen" % layer)
		check(linen.material_override == bed_linen[layer], layer + " 原色恢复原始材质")

	# —— 真实 Rooms：相框两侧照片与故事镜头恢复 ——
	var frame_piece: Node3D = art.pieces[Furniture.FRAME]
	var left_face: Sprite3D = frame_piece.get_node("Photo0/Portrait")
	var right_face: Sprite3D = frame_piece.get_node("Photo1/Portrait")
	check(left_face.texture == Album.cached_photo_texture(game.photo_path("801")),
			"左侧挂 801 原图")
	check(not left_face.region_enabled, "宽幅合影关闭区域裁剪")
	check(right_face.texture == Album.cached_photo_texture(game.photo_path("802")),
			"右侧挂 802 原图")
	var face_pixels: float = left_face.pixel_size
	check(face_pixels < .00091 + .000001 and face_pixels > .00091 * 192. / 360. - .00001,
			"宽幅按最长边缩进相纸")
	var face_tex: Texture2D = left_face.texture
	var right_tex: Texture2D = right_face.texture
	# —— 换机缺原图：保留编号记录，删除隔离目录里的 PNG 后单独重读状态 ——
	var album_dir := DirAccess.open("user://winter_album")
	check(album_dir != null and album_dir.remove("801.png") == OK, "删除隔离 PNG 模拟换机")
	check(not FileAccess.file_exists("user://winter_album/801.png"), "801 原图已不在")
	check(sim.save_at(FILE) and sim.read_at(FILE), "缺图后单独重读状态")
	check(state().details.get("left") == "801", "重读后编号记录保留")
	game._update_view()
	check(left_face.texture != face_tex and left_face.region_enabled, "缺原图回退头像")
	check(right_face.texture == right_tex, "右侧不受缺图影响")
	check(img.save_png("user://winter_album/801.png") == OK, "找回原图写回")
	check(state().try_detail(sim, "curtain", 1) and state().commit(), "找回后布艺改动确认")
	game._update_view()
	check(tex_pixels_equal(left_face.texture, face_tex), "照片找回后回到原图")
	check(state().try_detail(sim, "curtain", null) and state().commit(), "还原窗帘原色")
	# —— 同编号换不同的图：重新选一次照片后，相框跟随新文件 ——
	var img3 := Image.create(360, 220, false, Image.FORMAT_RGBA8)
	img3.fill(Color("2e7d32"))
	check(img3.save_png("user://winter_album/801.png") == OK, "改写 801 为不同的图")
	var want := ImageTexture.create_from_image(img3)
	check(state().try_detail(sim, "left", "802") and state().commit(), "改图后先挂 802")
	game._update_view()
	check(state().try_detail(sim, "left", "801") and state().commit(), "重新选回 801")
	game._update_view()
	check(tex_pixels_equal(left_face.texture, want), "相框显示新图像素")
	check(left_face.texture != null and left_face.texture.get_image().get_size() == Vector2i(360, 220),
			"新图尺寸正确")
	check(state().try_detail(sim, "left", "802") and state().commit(), "挪回 802 待换原文件")
	check(img.save_png("user://winter_album/801.png") == OK, "换回原始 801 文件")
	check(state().try_detail(sim, "left", "801") and state().commit(), "再选回 801")
	game._update_view()
	check(tex_pixels_equal(left_face.texture, face_tex), "换回后像素与原图一致")
	check(state().try_detail(sim, "curtain", 2) and state().commit(), "故事前窗帘选湖蓝")
	check(state().try_detail(sim, "quilt", 3) and state().commit(), "故事前被套选蜂蜜")
	game._update_view()
	check(wall.multimesh != src_wall, "故事前窗帘已染色")
	sim.story = 1.
	game._update_view()
	check(not art.root.visible, "故事镜头藏家具根")
	check(left_face.texture != face_tex, "故事中左侧退回头像")
	check(left_face.region_enabled, "头像恢复区域裁剪")
	check(wall.multimesh == src_wall, "故事中窗帘恢复原样")
	check(game.get_node("Rooms/Together/Linen").material_override == bed_linen["Together"],
			"故事中床品恢复原样")
	sim.story = 0.
	game._update_view()
	check(tex_pixels_equal(left_face.texture, face_tex) and right_face.texture == right_tex,
			"故事结束照片回到两侧")
	check(wall.multimesh != src_wall, "故事结束后窗帘重新染色")
	check(game.get_node("Rooms/Together/Linen").material_override != bed_linen["Together"],
			"故事结束后床品重新染色")
	check(not state().try_detail(sim, "left", "803"), "收尾缺号仍拒绝")
	check(state().visible_details().get("left") == "801" and state().visible_details().get("curtain") == 2,
			"收尾可见布置一致")

	print("SNOW_FAMILY_DECOR ", count, " checks ", errors, " failures")
	game.free()
	quit(1 if errors else 0)


func _collect_linen(node: Node, found: Array) -> void:
	if node is MeshInstance3D and node.name == "Linen" \
			and not node.get_parent().name in ["Together", "Bundle", "Sleeping"]:
		found.append(node)
	for child in node.get_children():
		_collect_linen(child, found)
