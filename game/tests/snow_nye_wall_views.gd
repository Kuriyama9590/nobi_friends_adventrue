extends "res://tests/snow_shutter_pause.gd"
## 只在 verify_render 的不可切换桌面运行。目录名含 -roll 时用真实快门滚过两套索引。
const View = preload("res://snow_street/photo_wall_view.gd")
const Wall = preload("res://snow_street/photo_wall.gd")

func expose() -> String:
	var n: int = sim.days.photos.size()
	game.take_photo()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not check(sim.days.photos.size() == n + 1, "游戏快门成片"): return ""
	var entry: Dictionary = sim.days.photos.front()
	check(FileAccess.get_sha256(game.photo_path(entry.id)) == entry.image_sha256, "原片字节摘要")
	return entry.id

func read_day(id: String, day: int, rolled: bool) -> bool:
	var d = sim.days
	var before: Dictionary = d.save().duplicate(true)
	var link := find_exact("翻到那天")
	if not check(link!=null and await scroll_to(link,"翻到那天"),"手机可见当天入口"): return false
	print("DAY_LINK ",id," day=",day," rolled=",rolled," screen=",root.size," viewport=",root.get_visible_rect()," bounds=",canvas_rect(link)," visible=",visible_rect(link))
	check(visible_rect(link).size.is_equal_approx(canvas_rect(link).size) and link.size.y>=60., "整个日记按钮可触达")
	if not await tap(link,"翻到那天"): return false
	if not check(ui.page=="家庭日记" and ui.family_pages.key==day and Diary.calendar(day).replace(" ","") in ui.badge.text, "确切拍摄日"): return false
	print("DAY_PAGE ",canvas_rect(ui.panel)," back=",canvas_rect(ui.daily.back))
	check(root.get_visible_rect().encloses(canvas_rect(ui.panel)) and ui.daily.back.is_visible_in_tree(),"标题、返回和收起不挤出屏幕")
	var pictures := ui.content.find_children("*","TextureRect",true,false) as Array
	var other := false
	for child in ui.content.get_children():
		if child.has_meta("diary_entry") and child.get_meta("diary_entry").who.has(4): other=true
	if rolled:
		check(ui.family_pages.photo=="" and pictures.is_empty() and find_prefix("看当天的其他照片")!=null, "轮换后不误显示另张原片")
		await shot("diary-roll")
	else:
		if not check(ui.family_pages.photo==id and pictures.size()==1 and other,"同日其他伙伴合影另列，当前双人照单独回看"): return false
		var original:=Image.load_from_file(ProjectSettings.globalize_path(game.photo_path(id)))
		var visible: Image = pictures[0].texture.get_image()
		visible.clear_mipmaps()
		original.convert(visible.get_format())
		check(visible.get_size()==original.get_size() and visible.get_data()==original.get_data(),"日记显示的像素逐字节一致")
		print("DAY_PHOTO ",id," sha256=",FileAccess.get_sha256(game.photo_path(id))," size=",visible.get_size())
		await shot("diary")
	if rolled:
		# 手指还按着页眉时系统退一级，迟来的抬起不能再退一层。
		var point:=point_of(ui.daily.back)
		send_pointer(point,true,7)
		await settle(2)
		game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await settle(2)
		send_pointer(point,false,7)
		await settle(4)
	elif not await click_control(ui.daily.back,"日记回原格"): return false
	await stage_view()
	check(ui.page==Wall.PAGE and ui.wall_menu.slot==3 and d.wall.frames[3].id==id and d.save()==before,"读罢原户原格，墙面与家庭账本未写")
	return true

## 只在隔离测试中用街景视口另存三份测试图。原快门文件始终由游戏自己管理。
func check_formats(scene: Image) -> bool:
	var wall = sim.days.wall
	var view = game.photo_wall
	var sizes := [Vector2i(360, 540), Vector2i(480, 480), Vector2i(900, 300)]
	for i in sizes.size():
		var id := str(9001 + i)
		var path: String = game.photo_path(id)
		var image := scene.get_region(Rect2i((scene.get_size() - sizes[i]) / 2, sizes[i]))
		if not check(not FileAccess.file_exists(path) and image.save_png(path) == OK, "独立测试图 " + id): return false
		sim.days.add_print(id, "测试图", false)
		sim.days.photos.front().image_sha256 = FileAccess.get_sha256(path)
		if not check(wall.set_frame(sim, i, View.source(game, id).ref), "满墙换图 " + id): return false
	ui.rebuild()
	await stage_view()
	for i in 4:
		var pic: Sprite3D = view.paper[i]
		var size := pic.texture.get_size()
		var extent := size * pic.pixel_size
		print("FRAME ", i, " source=", size, " paper=", extent, " center=", pic.global_position)
		check(pic.is_visible_in_tree() and pic.global_basis.is_conformal() and not pic.region_enabled, "全幅等比 " + str(i))
		check(extent.x <= View.PRINT_AREA.x + .001 and extent.y <= View.PRINT_AREA.y + .001, "卡纸内留边")
		check(is_equal_approx(extent.x, View.PRINT_AREA.x) or is_equal_approx(extent.y, View.PRINT_AREA.y), "长边填满")
		if i < sizes.size():
			check(absf(size.aspect() - Vector2(sizes[i]).aspect()) < .005, "原图比例")
	await shot("formats")
	# 模拟另一台设备只有相册索引。只添加一条新记录，保留全部测试原片。
	var missing := {"id":"9010", "sha256":"a".repeat(64), "family":Wall.family(sim.days)}
	sim.days.add_print(missing.id, "缺图测试", false)
	sim.days.photos.front().image_sha256 = missing.sha256
	if not check(wall.set_frame(sim, 0, missing), "缺图槽"): return false
	ui.rebuild()
	await stage_view()
	if not await tap_exact("左上"): return false
	await stage_view()
	check(view.mounts[0].is_visible_in_tree() and view.paper[0].texture == null and view.observe(game).photos.size() == 3, "缺图保留实体框，不借用别张")
	await shot("missing")
	if not await tap_exact("取下"): return false
	await stage_view()
	check(not view.mounts[0].visible and not view.paper[0].visible and wall.frames[0].is_empty(), "取下后露出布板")
	await shot("removed")
	return true

func inspect_wall() -> bool:
	if not await start_home(): return false
	game.user_save = SLOT
	game.autosave.bind(SLOT, true)
	game.autosave.begin(game, true)
	sim.minutes = 720.
	sim.actor().zone = 1
	sim.actor().p = View.SPOTS[0]
	await stage_view()
	game.interact()
	await stage_view()
	check(ui.page == Wall.PAGE and not game.photo_wall.observe(game).visible, "空墙可看，无有效相片")
	check(ui.wall_menu.slot == 3 and sim.days.wall.save().is_empty(), "只推荐右下，不自动贴")
	await shot("empty")
	ui.show_page("")
	await _arrange()
	var scene: Image
	if "-formats" in output:
		await RenderingServer.frame_post_draw
		scene = root.get_texture().get_image()
	var d = sim.days
	var wall = d.wall
	var first := await expose()
	if first.is_empty(): return false
	for i in [2,3,4]:
		sim.people[i].zone = 2
		sim.people[i].p = Vector2(3. + 1.5 * i, 4.98)
	sim.teams = [[0],[1],[2],[3],[4]]
	await stage_view()
	var id := await expose()
	if id.is_empty(): return false
	var original := Wall.subjects(d, id)
	print("SHUTTER ", id, " ", original, " first=", first)
	check(original.who == [0,1], "真实双人合影")
	ui.show_page("小家的日常")
	await stage_view()
	if not await tap_prefix("客厅照片墙"): return false
	if not await tap_exact("贴最近一张"): return false
	check(wall.frames[3].get("id") == id and wall.frames.count({}) == 3, "第二张单独贴在右下")
	if not await read_day(id,original.day,false): return false
	if not await tap_exact("从相册选") or not await click_control(ui.daily.back,"选照返回"): return false
	check(ui.page == Wall.PAGE and ui.wall_menu.mode == "照片","选照退一层")
	if not await click_control(ui.daily.back,"返回小家的日常"): return false
	check(ui.page == "小家的日常","日常返回不穿透")
	ui.system_back()
	await stage_view()
	if "-roll" in output:
		for n in 97:
			if (await expose()).is_empty(): return false
			if n in [25,96]:
				print("ROLL ", n + 1, " ", Wall.subjects(d,id), " events=", d.bonds.events.size(), " diary=", d.diary.pages[original.day].photos.size())
		check(id not in d.diary.pages[original.day].photos and not d.bonds.events.any(func(e): return e.photo == id), "两套索引确已轮换")
		check(sim.save_at(SLOT), "轮换后手动存档")
		var story = game.Sim.new(game.district.get_meta("paths"))
		story.days.tale.key = "end"
		story.days.purse.unlock()
		story.days.add_print(id,"旧照",false)
		var other := SLOT.trim_suffix(".daily.cfg") + ".cfg"
		if not check(story.save_at(other), "同编号另一户旧档"): return false
		game.user_save = other
		game.autosave.bind(other,false)
		game.load_game(true)
		check(game.autosave.loaded == other and not sim.days.daily_home() and View.source(game,id).is_empty() and game.photo_wall.observe(game).photos.is_empty(), "换户同号不借图")
		game.user_save = SLOT
		game.autosave.bind(SLOT,true)
		game.load_game(true)
		if not check(game.autosave.loaded == SLOT and d != sim.days, "从手动档恢复"): return false
		d = sim.days
		wall = d.wall
		check(Wall.subjects(d, id) == original, "轮换及整档重读后保留同一对参与者")
		print("RELOAD ",Wall.subjects(d,id)," slots=",wall.frames)
	game.yaw = -.56
	await stage_view()
	var third := await expose()
	game.yaw = .61
	await stage_view()
	var fourth := await expose()
	if third.is_empty() or fourth.is_empty(): return false
	for i in 2:
		sim.people[i].zone = 1
		sim.people[i].p = View.SPOTS[i]
		sim.people[i].face = -PI / 2.
	game.reset_camera()
	await stage_view()
	sim.flash_until = 0.
	ui.render()
	print("WALL ",game.photo_wall.observe(game)," near=",game.near_name," cam=",game.camera.position)
	check(game.photo_wall.observe(game).visible, "由户外回客厅后首帧照片可见")
	if not await click_control(ui.touch.first, "照片墙"): return false
	await stage_view()
	check(ui.page == Wall.PAGE, "走近可交互", ui.page)
	if not await tap_exact("右下"): return false
	await stage_view()
	await shot("pin")
	if "-roll" in output and not await read_day(id,original.day,true): return false
	if not await tap_exact("右上"): return false
	ui.system_back()
	await stage_view()
	if not await click_control(ui.touch.first,"关页后再进照片墙"): return false
	await stage_view()
	check(ui.wall_menu.slot == 1 and wall.frames[3].get("id") == id and wall.frames.count({}) == 3, "手选右上保留、单张仍在右下")
	if not await tap_exact("右上") or not await tap_exact("从相册选"): return false
	if not await tap_exact("上一张") or not await tap_exact("贴到右上"): return false
	if not await tap_exact("左上") or not await tap_exact("贴最近一张"): return false
	if not await tap_exact("左下") or not await tap_exact("从相册选"): return false
	if not await tap_exact("下一张") or not await tap_exact("贴到左下"): return false
	check(wall.frames.map(func(f): return f.get("id")) == [fourth, first, third, id], "四格与原片逐一对应")
	if not await tap_exact("小摆件") or not await tap_exact("木火车头"): return false
	if not await tap_prefix("右边") or not await tap_exact("积木小屋"): return false
	await stage_view()
	await shot("toys")
	for car in game.photo_wall.cars:
		if not car.visible: continue
		var low := INF
		for part in car.find_children("*","MeshInstance3D", true, false):
			low = minf(low, (part.global_transform * part.get_aabb()).position.y)
		print("WHEELS ", car.name, " low=",low, " cap=",2.075 + .036 * View.SCALE.y)
		check(absf(low - (2.075 + .036 * View.SCALE.y)) < .001,"车轮接触层板")
	print("DISPLAY ", game.photo_wall.observe(game), " panel=",canvas_rect(ui.panel)," camera=",game.camera.get_camera_transform())
	ui.motion_off = false
	ui.rebuild()
	await stage_view()
	if not await tap_exact("轻轻转一转"): return false
	var toy = game.photo_wall.cars[wall.toys[1]]
	for i in 6: game._process(.05)
	check(absf(toy.rotation.y-PI/2.) > .05, "轻转可见")
	for i in 20: game._process(.05)
	check(absf(toy.rotation.y-PI/2.) < .001, "轻转自动复位")
	ui.motion_off = true
	if not await tap_exact("墙上照片") or not await tap_exact("从相册选"): return false
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await stage_view()
	check(ui.page == Wall.PAGE and ui.wall_menu.mode == "照片","系统返回先退出相册选择")
	ui.system_back()
	await stage_view()
	await shot("living")
	game.yaw = 1.68
	game.tilt = .16
	await stage_view()
	await shot("side")
	if scene:
		ui.show_page(Wall.PAGE)
		await stage_view()
		if not await check_formats(scene): return false
	# 跟随镜头会在沙发前自动缩臂。单独给正式切墙逻辑一个墙外机位。
	game.camera.position = Vector3(-.7, 3.2, 4.8)
	game.camera.look_at(Vector3(4.,1.5,4.8))
	game.art.paint(game.camera.position,1,false)
	print("CUT ",game.camera.position,game.photo_wall.root.is_visible_in_tree())
	check(not game.photo_wall.root.is_visible_in_tree() and not game.photo_wall.observe(game).visible, "西墙切掉时整组隐藏")
	await shot("cut")
	return true

func run() -> void:
	if not rendered or not touch or not output.replace("\\", "/").get_base_dir().get_file().begins_with("lounge-wall-"):
		quit(2)
		return
	var ok := await inspect_wall()
	await end_home()
	print("SNOW_NYE_WALL_VIEWS checks=", checks, " failures=", failed, " complete=", ok)
	quit(int(not ok or failed > 0))
