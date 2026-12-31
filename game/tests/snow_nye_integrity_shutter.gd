extends "res://tests/snow_shutter_pause.gd"
## 仅限 verify_render.ps1 的不可切换隔离桌面。复用手机菜单实按与关卡夹具。
## 快门在时钟推进前按下，写盘等到 frame_post_draw。相片标签、日记与同框经历必须同日。
func boundary() -> bool:
	if not await start_home(): return false
	game.user_save = SLOT
	game.autosave.bind(SLOT, true)
	game.autosave.begin(game, true)
	await _arrange()
	sim.year = 2026
	sim.month = 12
	sim.date = 31
	sim.minutes = 1439.975
	if not check(game.autosave.flush(game), "午夜前保存基线"): return false
	if not await click_control(ui.compact, "菜单"): return false
	var point := point_of(ui.drawer.photo_button)
	send_pointer(point, true, 4)
	await settle(1)
	send_pointer(point, false, 4)
	if not check(game.snapping and sim.days.photos.is_empty() and Diary.day(sim) == 20261231, "本夜按下快门"): return false
	game.save_game()
	# 与输入先于 _process、渲染在后的帧序相同。固定步长使 23:59 的边界可复现。
	game._process(.05)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not check(not game.snapping and sim.days.photos.size() == 1 and FileAccess.file_exists(SLOT), "成片后只写一张和一次手动档"): return false
	var pic: Dictionary = sim.days.photos[0]
	var png := Image.load_from_file(ProjectSettings.globalize_path(game.photo_path(pic.id)))
	if not check(png != null and png.get_size() == root.size, "真实 PNG 解码"): return false
	game.load_game(true)
	if not check(game.autosave.loaded == SLOT and sim.days.photos == [pic], "手动重读同一张"): return false
	var pages: Dictionary = sim.days.diary.pages
	var days := []
	for key in pages:
		if pic.id in pages[key].photos: days.append(key)
	var dates := []
	for event in sim.days.bonds.events:
		if event.photo == pic.id: dates.append(event.date)
	print("SHUTTER_DAY label=", pic.label, " pages=", days, " events=", dates, " clock=", Diary.day(sim))
	check("12/31" in pic.label and days == [20261231], "日记按快门日期归档")
	check(dates == [20261231], "合影回忆与相片同日")
	game._process(.05)
	return check(Diary.day(sim) == 20270101 and sim.days.photos.size() == 1, "快门后正常换日，不重复冲印")

func run() -> void:
	if not rendered or not touch or "--mobile-budget" not in OS.get_cmdline_user_args() \
			or not output.replace("\\", "/").get_base_dir().get_file().begins_with("lounge-"):
		quit(2)
		return
	var ok := await boundary()
	await end_home()
	print("SNOW_NYE_INTEGRITY_SHUTTER checks=", checks, " failures=", failed, " complete=", ok)
	quit(int(not ok or failed > 0))
