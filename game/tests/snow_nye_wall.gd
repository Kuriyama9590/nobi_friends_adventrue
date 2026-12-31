extends "res://tests/snow_nye_integrity.gd"
## --headless --audio-driver Dummy -- --free-life --isolated，继承全新隔离目录守卫。
## PNG 为同号/失图测试夹具，不作游戏素材。真快门和实按见 snow_nye_wall_views.gd。
const Wall = State.Days.Wall
const View = preload("res://snow_street/photo_wall_view.gd")
const OTHER := "user://legacy38.cfg"

func visit_wall() -> bool:
	var view = game.photo_wall
	for i in 2:
		var p: Vector2 = View.SPOTS[i]
		check(sim.nav.allows(1,p) and sim.nav.clear(1,p,p+Vector2(.45,0.)), "观察点和离开方向可走 " + str(p))
		check(p.distance_to(Vector2(2.84,4.6)) > 1.1 and p.distance_to(Vector2(6,1.18)) > 2.5, "避开沙发交互与后门")
		sim.select(i)
		at(i, "玄关")
		if not check(sim.order(1,p,Wall.PAGE,true,"","",0.,true), "从玄关出发"): return false
		if not until(resting,"一楼实走到达"): return false
		game._update_view()
		print("ARRIVE ",i," p=",sim.actor().p," name=",game.near_name," ",view.observe(game))
		if not check(sim.actor().p.distance_to(p)<.2 and game.near_name == Wall.PAGE, "到达墙边"): return false
		game.interact()
		if not check(game.ui.page == Wall.PAGE and view.observe(game).busy,"近看接管"): return false
		game.ui.system_back()
	sim.select(0)
	game._update_view()
	var info: Dictionary = view.observe(game)
	check(info.occupants == [[0],[1]] and not info.visible and not info.busy,"两处独立站位，空墙不发起同看")
	info.spots.clear()
	info.occupants[1].clear()
	check(view.observe(game).spots.size() == 2 and view.observe(game).occupants == [[0],[1]],"只读副本")
	return true

func fixture(id: String, color: Color) -> String:
	var png := Image.create(12, 9, false, Image.FORMAT_RGB8)
	png.fill(color)
	var path: String = game.photo_path(id)
	if FileAccess.file_exists(path) or png.save_png(path) != OK: return ""
	return FileAccess.get_sha256(path)

func samples() -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://winter_album")) != OK: return false
	var d := sim.days
	for n in 5:
		var id := str(701+n)
		var digest := fixture(id, Color.from_hsv(.17*n,.8,.9))
		if not check(Wall.valid_hash(digest),"独立 PNG " + id): return false
		d.add_print(id,"旧照",false)
		if n >= 2: d.photos.front().image_sha256 = digest
		var mask: int = [-1,0,3,12,17][n]
		d.diary.add_photo(sim,id,mask)
		if mask > 0: d.bonds.photo(sim,id,mask)
	var legacy := d.save()
	legacy.erase("wall")
	for pic in legacy.photos: pic.erase("image_sha256")
	var test := State.Days.new()
	check(test.restore(legacy) and test.wall.save().is_empty(), "旧档无墙、无摘要、四空格")
	check(not Wall.subjects(test,"701").known and Wall.subjects(test,"701").who.is_empty(), "旧照无证据不补人")
	check(Wall.subjects(test,"702").known and Wall.subjects(test,"702").who.is_empty(), "空镜保留零掩码")
	var bag := sim.bag.dump(true).duplicate(true)
	var before := d.save()
	var state = d.wall
	game.ui.show_page(Wall.PAGE)
	check(game.ui.wall_menu.slot == 3 and state.save().is_empty(), "全空只预选右下")
	if not press("左上"): return false
	game.ui.system_back()
	game.interact()
	check(game.ui.wall_menu.slot == 0 and state.save().is_empty(), "手选左上关页重进不改位、不贴图")
	if not press("贴最近一张"): return false
	if not check(state.frames[0].get("id") == "705", "最近一张上墙"): return false
	for i in 3:
		var data := View.source(game,str(701+i))
		if not check(not data.is_empty() and state.set_frame(sim,i+1,data.ref),"装入各格"): return false
	check(not state.frames[1].has("framed") and state.frames[2].framed == 0, "未知和空镜不混")
	check(not state.set_frame(sim,1,View.source(game,"705").ref), "同一原照不能重复贴")
	check(state.set_frame(sim,0,View.source(game,"704").ref), "满墙直接换照")
	check(state.set_toy(sim,0,0) and not state.set_toy(sim,1,0) and state.set_toy(sim,1,3), "两件独立，不复用同一件")
	check(state.set_toy(sim,0,-1) and state.set_toy(sim,0,2) and state.toys == [2,3], "独立收起换摆")
	var after := d.save()
	after.erase("wall")
	before.erase("wall")
	check(before == after and sim.bag.dump(true) == bag, "相册、库存、回忆、奖励和其他玩法未变")
	game.ui.show_page("")
	game._update_view()
	var view = game.photo_wall
	var result: Dictionary = view.observe(game)
	print("FULL ",result)
	if not check(result.photos.size()==4 and result.photos[0].who==[2,3] and not result.busy, "四格原照和真实人物"): return false
	result.photos[0].who.clear()
	check(view.observe(game).photos[0].who == [2,3], "外部读者不能改写参与者")
	var texture = view.paper[0].texture
	for n in 300:
		view.sync(game)
		view.observe(game)
	check(view.paper[0].texture == texture,"连续 300 帧复用同一贴图")
	sim.minutes = 1439.98
	sim.update(.05,Vector2.ZERO,true)
	if not check(Diary.day(sim)==NEXT,"跨年换日"): return false
	return checkpoint("满墙跨年")

func has_words(words: String) -> bool:
	for label in game.ui.content.find_children("*","Label",true,false):
		if words in label.text: return true
	return false

func diary_trip() -> bool:
	var ui = game.ui
	var d := sim.days
	var leaf: Dictionary = d.diary.pages[TODAY]
	var before := d.save().duplicate(true)
	var wave := d.wave
	var jobs := routes()
	var other: Dictionary = d.bonds.events.filter(func(e): return e.photo=="703").front()
	ui.show_page("小家的日常")
	ui.show_page(Wall.PAGE)
	if not press("左上"): return false
	check(not has_words(other.detail) and Wall.subjects(d,"704").who==[2,3], "照片详情不混进同日其他合影")
	var old := button("翻到那天")
	if not press("翻到那天"): return false
	old.pressed.emit()
	check(ui.page=="家庭日记" and ui.family_pages.key==TODAY and ui.family_pages.photo=="704" and leaf.cover!="704", "跨年定位真日期、非封面原照，旧按钮不重复跳转")
	check(has_words(other.detail) and has_words("墙上这张") and button("设为封面")==null and button("贴张贴纸")==null and button("用这张照片")==null, "同日他人只在日记，读页无写入口")
	if not press("下一张"): return false
	check(ui.family_pages.photo=="705" and has_words("当天的其他照片"),"日记内另翻有独立标识")
	ui.system_back()
	check(ui.page==Wall.PAGE and ui.wall_menu.slot==0 and d.wall.frames[0].id=="704", "读完仍回原格")
	if not press("右上"): return false
	check(has_words("旧照未记录入镜伙伴") and button("翻到那天")!=null,"有确切日期无入镜记录，保留未知")
	if not press("从相册选"): return false
	check(button("翻到那天")==null,"选照页不加入口")
	ui.system_back()
	if not press("翻到那天"): return false
	check(ui.family_pages.photo=="701" and ui.family_pages.key==TODAY, "旧照从日记编号定位")
	ui.daily.back.pressed.emit()
	check(ui.page==Wall.PAGE and ui.wall_menu.slot==1, "页眉返回旧照原格")
	ui.system_back()
	check(ui.page=="小家的日常","原目录未丢失")
	ui.system_back()
	check(ui.page=="" and before==d.save() and wave==d.wave and jobs==routes(),"合页不改整户存档、队伍或行程")
	ui.show_page(Wall.PAGE)
	if not press("左上"): return false
	var stale := button("翻到那天")
	d.diary.pages.erase(TODAY)
	stale.pressed.emit()
	check(ui.page==Wall.PAGE and button("翻到那天")==null, "按下后日记页消失不跳今天")
	d.diary.pages[TODAY]={"photos":[],"lines":[],"cover":"","sticker":0}
	ui.rebuild()
	check(button("翻到那天")==null, "空白页不跳")
	d.diary.pages[TODAY]=leaf.duplicate(true)
	d.diary.pages[TODAY].photos.erase("704")
	d.diary.pages[TODAY].framed.erase("704")
	d.bonds.events=d.bonds.events.filter(func(e): return e.photo!="704")
	ui.rebuild()
	if not press("翻到那天"): return false
	check(ui.family_pages.photo=="" and has_words(other.detail) and not has_words("墙上这张"),"双索引轮换只读确切日期，不借封面")
	if not press("看当天的其他照片"): return false
	check(ui.family_pages.photo=="701" and has_words("当天的其他照片"),"主动翻同日其他照片")
	ui.system_back()
	if not press("右上"): return false
	var current: Dictionary = d.diary.pages[TODAY]
	current.photos.erase("701")
	current.cover=current.photos.front()
	var prior_label: String = Wall.unique(d.photos,"701").label
	Wall.unique(d.photos,"701").label=Diary.calendar(TODAY)
	ui.rebuild()
	check(button("翻到那天")==null and not Wall.subjects(d,"701").known, "无日期旧照不从标题猜测")
	Wall.unique(d.photos,"701").label=prior_label
	d.diary.pages[TODAY]=leaf
	if not check(d.bonds.restore(before.bonds), "复原隔离索引夹具"): return false
	d.diary.pages[NEXT]={"photos":["701"],"lines":[],"cover":"701","sticker":0}
	ui.rebuild()
	check(button("翻到那天")==null,"同号两天日期冲突拒绝跳转")
	d.diary.pages.erase(NEXT)
	ui.rebuild()
	stale=button("翻到那天")
	ui.show_page("")
	stale.pressed.emit()
	return check(ui.page=="" and before==d.save(), "离场按钮不重开，隔离夹具已复原")

func change_home() -> bool:
	var story := State.new(transfer.world_paths)
	story.days.tale.key = "end"
	story.days.purse.unlock()
	story.days.add_print("704","旧照",false)
	story.days.diary.add_photo(story,"704")
	story.done.tale_print = "704"
	story.days.add_print("705","同号",false)
	story.days.photos[0].image_sha256 = FileAccess.get_sha256(game.photo_path("701"))
	if not check(story.save_at(OTHER), "另一户旧照同编号与新照摘要不符"): return false
	var ui = game.ui
	ui.show_page(Wall.PAGE)
	if not press("左上"): return false
	var stale := button("取下")
	var stale_day := button("翻到那天")
	var saved := sim.days.wall.save()
	if not press("翻到那天"): return false
	game.user_save = OTHER
	game.autosave.bind(OTHER,false)
	game.load_game(true)
	if not check(game.autosave.loaded==OTHER and not sim.days.daily_home(), "续读圣诞小家"): return false
	check(ui.page=="" and ui.daily.trail.is_empty(),"读档换户清空日记来路")
	ui.show_page(Wall.PAGE)
	stale.pressed.emit()
	stale_day.pressed.emit()
	check(ui.page==Wall.PAGE and sim.days.wall.save().is_empty() and not game.photo_wall.observe(game).visible,"切签过期输入失效")
	check(View.source(game,"704").is_empty() and View.source(game,"705").is_empty(), "另一户无权借原图")
	var board = ui.games_menu.puzzles
	board.ui = ui
	board.sim = sim
	check(board._texture("704") == null, "拼图不借同号原片")
	check(game.craft_art._photo_data(game,"704").is_empty(), "手工底图不借同号原片")
	var art = game.furniture_art
	art._show_photo(game,0,"704")
	var face = art.pieces[art.Furniture.FRAME].get_node("Photo0/Portrait")
	check(face.region_enabled and face.texture == art.Faces, "旧相框同号使用缺图回退")
	var paper: Texture2D = game.keepsake.portrait()
	check(paper.get_image().get_pixel(8,8).to_html(false) == "f8e2ac", "剧情小相册同号使用原画回退")
	ui.show_page("家庭日记")
	var count: int = ui.content.find_children("*","TextureRect",true,false).size()
	ui.family_pages._image(ui,sim.days.diary.pages[Diary.day(sim)])
	check(ui.content.find_children("*","TextureRect",true,false).size() == count, "日记不借同号原片")
	ui.section_name = "留影"
	ui.show_page("手帐")
	ui.open_album_view(0)
	var viewer = ui.album_viewer
	check(viewer.missing_card.visible and viewer.picture.texture == null, "相册大图拒绝摘要不符")
	viewer.step(1)
	check(viewer.missing_card.visible and viewer.picture.texture == null, "旧照重号不借另一户原片")
	ui.close_album_view()
	game.user_save = SLOT
	game.autosave.bind(SLOT,true)
	if not reload_slot(false,"切回日常"): return false
	check(sim.days.wall.save()==saved and game.photo_wall.observe(game).photos.size()==4, "四格和两件小物未串写")
	ui.open_album_view(1)
	check(viewer.picture.texture!=null and not viewer.missing_card.visible,"本户同号原片仍能放大")
	viewer.step(3)
	check(viewer.picture.texture!=null and sim.days.photos[viewer.index].id=="701", "无摘要的正常旧照切换可回看")
	check(not game.craft_art._photo_data(game,"701").is_empty() and board._texture("701") != null, "旧照用于手工和拼图")
	ui.close_album_view()
	return true

func lost_print() -> bool:
	var cfg := sim.snapshot()
	var data: Dictionary = cfg.get_value("life","days")
	# 迁入本机的同户备份只有相册索引；另一个测试目录未提供这张 PNG。
	var f: Dictionary = data.wall.frames[0]
	var prior: String = f.id
	var id := "879312"
	for pic in data.photos:
		if pic.id == prior: pic.id = id
	for page in data.diary.get("pages",{}).values():
		if prior in page.photos:
			page.photos[page.photos.find(prior)] = id
			if page.cover == prior: page.cover = id
			if page.get("framed",{}).has(prior):
				page.framed[id] = page.framed[prior]
				page.framed.erase(prior)
	for event in data.bonds.get("events",[]):
		if event.photo == prior: event.photo = id
	f.id = id
	cfg.set_value("life","days",data)
	var raw := cfg.encode_to_text().to_utf8_buffer()
	var preview := transfer.decode_and_validate(raw,"daily")
	if not check(preview.get("ok",false) and not FileAccess.file_exists(game.photo_path(id)), "原图不在，备份全量校验仍可读"): return false
	if not check(cfg.save(SLOT) == OK and reload_slot(true,"本户缺图"), "缺图整档可续读"): return false
	var view = game.photo_wall
	var before := sim.days.photos.duplicate(true)
	check(view.observe(game).photos.size() == 3 and view.paper[0].texture == null, "失图槽不参与同看")
	game.ui.show_page(Wall.PAGE)
	if not press("左上") or not press("翻到那天"): return false
	check(game.ui.family_pages.photo==id and has_words("这台设备上还没有这张照片"), "失图保留正确日期的文字，不借其他图")
	game.ui.system_back()
	if not press("取下"): return false
	check(sim.days.wall.frames[0].is_empty() and sim.days.photos==before,"缺图取下不删原照")
	game.ui.system_back()
	return checkpoint("缺图摘下后重读")

func restore_legacy() -> bool:
	var cfg := sim.snapshot()
	var data: Dictionary = cfg.get_value("life","days")
	data.erase("wall")
	for pic in data.photos: pic.erase("image_sha256")
	cfg.set_value("life","days",data)
	var bytes := cfg.encode_to_text().to_utf8_buffer()
	var before := FileAccess.get_sha256(game.photo_path("701"))
	if not check(transfer.decode_and_validate(bytes,"daily").get("ok",false) and cfg.save(SLOT) == OK,"旧照备份可整档导入"): return false
	if not reload_slot(true, "无墙无摘要旧版本"): return false
	check(sim.days.wall.save().is_empty() and sim.days.photos == data.photos,"旧墙为空、相册及顺序不变")
	var ui = game.ui
	ui.open_album_view(4)
	var viewer = ui.album_viewer
	check(viewer.picture.texture != null and not viewer.missing_card.visible, "旧档原片可看")
	viewer.step(1)
	check(viewer.index == 0 and viewer.picture.texture != null, "另一户同号摘要明确不同，合法旧照仍可看")
	viewer.step(-1)
	check(viewer.picture.texture != null and viewer.index == 4, "往返翻页不会复用异户失图卡")
	ui.close_album_view()
	return check(sim.days.photos == data.photos and FileAccess.get_sha256(game.photo_path("701")) == before,"未补写旧索引，未修改原片")

func run() -> void:
	var ok := prepare() and reload_slot(true,"日常开局") and visit_wall() and samples() and diary_trip() and change_home() and lost_print() and restore_legacy()
	game.free()
	await process_frame
	print("SNOW_NYE_WALL checks=", checks, " failures=", failures, " complete=",ok)
	quit(int(not ok or failures>0))
