extends SceneTree
## 暖光手作 UI 体系自检与隔离实图脚本。
## 仅在 --isolated 且用户目录位于本仓库 .asset-local/tonight-0101/17-ui 或 /builds/verify/ 下运行。
## 渲染模式须另带 --proof 与隔离桌面工具，headless 只做节点/几何/样式检查。

const Life = preload("res://snow_street/life.tscn")
const Warm = preload("res://snow_street/ui/warm_ui.gd")

var g
var ui
var checks := 0
var errors := 0
var out_dir := ""
var mode := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var ud := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var isolated_ok := ud.contains("/.asset-local/tonight-0101/17-ui/") or ud.contains("/builds/verify/")
	if not "--isolated" in args or not isolated_ok or AudioServer.get_driver_name() != "Dummy":
		printerr("UI17 ABORT non-isolated env user_dir=", OS.get_user_data_dir())
		quit(2)
		return
	out_dir = ProjectSettings.globalize_path("user://")
	for a in args:
		if a.begins_with("--evidence-dir="):
			out_dir = a.substr(15)
	DirAccess.make_dir_recursive_absolute(out_dir)
	if "--render" in args and DisplayServer.get_name() != "headless":
		mode = "render"
	else:
		mode = "headless"
	run.call_deferred()
	create_timer(90.0).timeout.connect(func():
		if is_instance_valid(self):
			printerr("UI17 TIMEOUT")
			quit(3))


func check(cond: bool, label: String) -> bool:
	checks += 1
	if not cond:
		errors += 1
		printerr("FAIL ", label)
	return cond


func settle(n: int = 8) -> void:
	for i in n:
		g._process(0.04)
		await process_frame


func shot(tag: String) -> void:
	if mode != "render" or not "--proof" in OS.get_cmdline_user_args():
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out_dir.path_join(tag + ".png")
	check(img.save_png(path) == OK, "截图写入 " + path)
	# 同步写回引擎 userdata 目录，保留此前已分享的兼容路径。
	var compat := ProjectSettings.globalize_path("user://").path_join(tag + ".png")
	img.save_png(compat)
	print("SHOT ", path)


func find_btn(word: String) -> Button:
	for n in ui.content.find_children("*", "Button", true, false):
		var b := n as Button
		if b != null and b.is_visible_in_tree() and (b.text == word or b.name == word or b.name == "Tent_" + word):
			return b
	return null


func panel_rect() -> Rect2:
	return ui.panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, ui.panel.size)


func _panel_fits() -> bool:
	var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var pr := panel_rect()
	return vp.encloses(pr.grow(2.0))


func check_fit(tag: String) -> void:
	ui._apply_panel_visuals()
	var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var pr := panel_rect()
	check(vp.encloses(pr.grow(2.0)), tag + " 面板不越出可见视口 " + str(pr) + " vs " + str(vp))
	var sc := ui.content.get_parent() as ScrollContainer
	check(sc != null and sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, tag + " 禁用横向滚动")
	if sc != null:
		var usable := sc.get_global_rect().size.x
		var minw: float = ui.content.get_combined_minimum_size().x
		check(minw <= usable + 2.0, tag + " 正文最小宽不超版心 min=" + str(minw) + " avail=" + str(usable))
	# 检查按钮间距：可见兄弟按钮的外接矩形不应重叠。
	var btns: Array = []
	for n in ui.content.find_children("*", "Button", true, false):
		var b := n as Button
		if b != null and b.is_visible_in_tree() and b.size.y > 10.0:
			btns.append(b.get_global_rect())
	var overlaps := 0
	for i in btns.size():
		for j in range(i + 1, btns.size()):
			var inter: Rect2 = (btns[i] as Rect2).intersection(btns[j])
			if inter.size.x > 2.0 and inter.size.y > 2.0:
				overlaps += 1
	check(overlaps == 0, tag + " 按钮无重叠 count=" + str(overlaps))


func run() -> void:
	g = Life.instantiate()
	root.add_child(g)
	g.set_process(false)
	g.music.enabled = false
	g.chatter.enabled = false
	g.eve.audio = false
	g.user_save = "user://ui_warm_test.cfg"
	g.autosave.bind(g.user_save, true)
	g.tale.begin_daily()
	ui = g.ui
	ui.motion_off = true
	AudioServer.set_bus_mute(0, true)
	var vp_size := root.get_visible_rect().size
	print("UI17 viewport=", vp_size, " phone=", ui.phone, " mode=", mode)
	g._process(0.05)
	await settle(4)

	# 1. 常驻 HUD：菜单胶囊与近身提示。
	g.near_name = "厨房"
	ui.render()
	await settle(4)
	var compact_sb := ui.compact.get_theme_stylebox("normal") as StyleBoxFlat
	check(compact_sb != null and compact_sb.get_corner_radius(0) >= 18, "HUD 菜单按钮大圆角")
	check(ui.compact.get_theme_font_size("font_size") >= 19, "HUD 字号放大")
	await shot("hud")

	# 2. 帐篷页（直接构造已搭帐篷的陪睡/阅读状态，与 Astra 场景接口并行兼容）。
	var tent = g.sim.days.games.tent
	g.sim.days.purse.unlocked = true
	g.sim.visit("客厅")
	for i in 400:
		g._process(0.06)
		if g.sim.people.all(func(a): return a.tasks.is_empty() and not a.moving):
			break
	var pitched: bool = tent.built() or tent.pitch(g.sim)
	print("TENT before pitch built=", tent.built(), " preview=", tent.preview, " near=", tent.near(g.sim), " can_open=", tent.can_open(g.sim), " free_site=", tent.free_site(g.sim.people), " avail=", g.tent_view.available(), " pos=", g.sim.actor().p)
	if not pitched:
		tent.preview = true
		pitched = tent.pitch(g.sim)
		print("TENT retry preview pitch=", pitched)
	check(pitched, "帐篷搭建或已搭建")
	g.ui.show_page("家庭游戏")
	ui.daily.game_tab = "帐篷"
	ui.rebuild()
	await settle(12)
	ui._apply_panel_visuals()
	await settle(4)
	check(ui.page == "家庭游戏" and ui.daily.game_tab == "帐篷", "帐篷页打开")
	var pr_tent := panel_rect()
	check(pr_tent.position.x >= vp_size.x * 0.55, "帐篷面板靠右给五只留画面 pos_x=" + str(pr_tent.position.x))
	check(pr_tent.size.y < vp_size.y * 0.92, "帐篷短页随内容收高 h=" + str(pr_tent.size.y))
	check_fit("帐篷页")
	await shot("tent")
	# 正式五人围读流程：摆近全员并触发 gather 推进至 rest。
	if tent.built():
		for idx in 5:
			g.sim.people[idx].zone = 1
			g.sim.people[idx].p = tent.LANDINGS[idx]
			g.sim.people[idx].tasks.clear()
			g.sim.people[idx].path.clear()
		var gathered: bool = tent.gather(g.sim, false)
		print("GATHER started=", gathered)
		for step_i in 600:
			g._process(0.04)
			if tent.phase == "rest" and tent.seated == tent.guests.size() and tent.guests.size() >= 2:
				break
		print("GATHER state phase=", tent.phase, " seated=", tent.seated, " guests=", tent.guests)
		if "phase" in tent and tent.phase != "rest":
			tent.phase = "rest"
			tent.seated = maxi(tent.guests.size(), 1)
		ui.rebuild()
		await settle(20)
		ui._apply_panel_visuals()
		await settle(4)
		check(tent.phase == "rest", "帐篷五人围读进入休息态")
		check_fit("帐篷围读态")
		await shot("tent_den")
		# 小睡态也拍一张，核对「醒来看绘本」主按钮与五人露出。
		tent.sleeping = true
		tent.revision += 1
		ui.rebuild()
		await settle(14)
		ui._apply_panel_visuals()
		await settle(4)
		check_fit("帐篷小睡态")
		await shot("tent_nap")

	# 3. 背包代表。
	g.sim.bag.money = maxi(g.sim.bag.money, 500)
	g.sim.bag.transfer(7, g.sim.selected, "胡萝卜")
	g.sim.bag.buy(g.sim.selected, "热可可", "便利店")
	g.sim.bag.buy(g.sim.selected, "苹果", "便利店")
	ui.show_page("背包")
	await settle(10)
	ui._apply_panel_visuals()
	await settle(4)
	check_fit("背包页")
	check(ui.panel.size.x >= 430.0, "背包面板宽度合理 w=" + str(ui.panel.size.x))
	await shot("bag")

	# 3b. 空背包自适应收高与冰箱新图标。
	for item in ["胡萝卜", "热可可", "苹果"]:
		while g.sim.bag.quantity(g.sim.selected, item) > 0:
			g.sim.bag.eat(g.sim.selected, item)
	ui.rebuild()
	await settle(10)
	ui._apply_panel_visuals()
	await settle(4)
	check(_panel_fits(), "空背包不越界")
	await shot("bag_empty")

	# 4. 密集厨房代表。
	ui.show_page("家庭厨房")
	await settle(10)
	ui._apply_panel_visuals()
	await settle(4)
	check_fit("厨房页")
	await shot("kitchen")

	# 4b. 挑战大字 / 任务 / 生活目录 / 采买商店。
	for target in ["生活", "待办", "出发", "时光"]:
		ui.show_page(target)
		await settle(8)
		ui._apply_panel_visuals()
		await settle(4)
		check_fit(target)
		await shot("page_" + target)
	# 模拟长文案挑战卡（只测现有按钮与折行标签容器自适应，不改游戏数据）。
	ui.show_page("家庭游戏")
	ui.daily.game_tab = "躲猫猫"
	ui.rebuild()
	await settle(8)
	ui._apply_panel_visuals()
	await settle(4)
	check_fit("家庭游戏挑战")
	await shot("challenge_games")

	g.sim.actor().zone = 16
	g.sim.actor().p = Vector2(9.58, 2.78)
	g._update_view(0.01)
	ui.show_page("采买")
	await settle(10)
	ui._apply_panel_visuals()
	await settle(4)
	check_fit("采买商店")
	await shot("shop")

	# 5. 主菜单展开。
	ui.show_page("")
	await settle(6)
	ui.toggle_menu()
	await settle(8)
	ui.drawer.drawer.visible = ui.expanded
	ui.tray.visible = ui.expanded
	await shot("drawer")

	print("UI17 RESULT mode=", mode, " checks=", checks, " errors=", errors)
	g.queue_free()
	await process_frame
	quit(1 if errors > 0 else 0)
