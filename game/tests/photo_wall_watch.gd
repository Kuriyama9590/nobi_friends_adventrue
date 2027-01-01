extends SceneTree
## 04 照片墙自然共看专属回归。后台静音，只读正式源码；原 snow_nye_idle 断言不在此修改。
## 正例沿用客厅实走到达后的普通站位，并分别核对轻转镜头后的首句、答句、释放和冷却。
const Wall = preload("res://snow_street/photo_wall.gd")
const View = preload("res://snow_street/photo_wall_view.gd")
var game
var sim
var idle
var checks := 0
var failed := 0

func _initialize() -> void:
	var path := OS.get_user_data_dir().replace("\\","/").to_lower()
	var base := ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	if not (path.contains("/nye31/idle61/") or path.begins_with(base)) or AudioServer.get_driver_name() != "Dummy" or DisplayServer.get_name() != "headless":
		quit(2)
		return
	run.call_deferred()

func check(ok:bool, message:String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ",message)

func fresh() -> void:
	sim = game.Sim.new(game.district.get_meta("paths"))
	game.sim = sim
	game.art.sim = sim
	game.ui.sim = sim
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.date = 25
	sim.minutes = 750.
	sim.teams = [[0],[1],[2],[3],[4]]
	sim.selected = 4
	sim.time = 10.
	idle = sim.days.habits.idle
	for i in 5:
		sim.people[i].auto = true
		sim.people[i].next_idle = 100.
		sim.people[i].zone = 1
		sim.people[i].p = Vector2(9.5,4.5)
	sim.actor().p = Vector2(5.6,5.2)
	game.photo_wall.interrupted = false
	game.pointing = false
	game.snapping = false
	game.art.hearth_seat = -1
	game.ui.visible = true
	game.ui.page = ""
	game.ui.expanded = false
	game.ui.motion_off = false
	game.ui.speaker.hide()
	game.art.moments.reset()
	game.photo_wall.invalidate()
	game.reset_camera()
	game.yaw = 0.
	game._update_view()

func photo(id:String,mask:int,slot:int=0) -> void:
	var path:String = game.photo_path(id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var image := Image.create_empty(64,48,false,Image.FORMAT_RGB8)
	image.fill(Color.CORNFLOWER_BLUE)
	check(image.save_png(path) == OK,"准备合成原图")
	var hash := FileAccess.get_sha256(path)
	sim.days.photos.append({"id":id,"label":"测试","image_sha256":hash})
	sim.days.diary.add_photo(sim,id,mask)
	var pin := {"id":id,"sha256":hash,"family":sim.days.Wall.family(sim.days)}
	check(sim.days.wall.set_frame(sim,slot,pin),"贴放测试原图")
	game.photo_wall.sync(game)

func natural(id:String="9001",mask:int=21) -> void:
	fresh()
	photo(id,mask,3)
	sim.people[0].p = Vector2(4.33,4.96)
	sim.people[2].p = Vector2(6.87,4.96)
	game.yaw = .768
	game._update_view()

func at(t:float) -> void:
	sim.time = t
	game._update_view()

func silent(message:String) -> void:
	at(10.5)
	check(idle.scene.is_empty() and not game.art.idle_caption.visible,message)

func geometry() -> void:
	fresh()
	photo("9001",21,3)
	sim.people[0].p = Vector2(4.33,4.96)
	sim.people[2].p = Vector2(6.87,4.96)
	game._update_view()
	var view:Dictionary = game.photo_wall.observe(game)
	check(view.fixed_occupants == [[],[0]],"原固定圈仍只收伙伴 0")
	check(view.occupants == [[],[0,2]],"两位墙前伙伴按距离归组")
	view.occupants[1].clear()
	view.fixed_occupants[0].append(3)
	check(game.photo_wall.observe(game).occupants == [[],[0,2]],"occupants 返回只读副本")
	check(game.photo_wall.observe(game).fixed_occupants == [[],[0]],"fixed_occupants 返回只读副本")
	check(idle.scene.is_empty() and not game.art.idle_caption.visible,"默认客厅镜头相纸出画时静默")
	game.yaw = .768
	game._update_view()
	view = game.photo_wall.observe(game)
	check(idle._photo(game,view).get("ids",[]) == [0,2],"轻转后自然站位可出 photos")
	check(idle.scene.get("ids") == [0,2],"轻转后自然站位开始预备")
	at(10.44)
	check(not game.art.idle_caption.is_visible_in_tree() and not idle._first_shown,"首句前保留预备静默")
	at(10.50)
	check(game.art.idle_caption.is_visible_in_tree() and game.art.idle_caption.text == idle.Lines[[0,2]][0],"自然站位首句")
	at(12.49)
	check(game.art.idle_caption.text == idle.Lines[[0,2]][0],"首句保持到原时限")
	at(12.51)
	check(game.art.idle_caption.is_visible_in_tree() and game.art.idle_caption.text == idle.Lines[[0,2]][1],"自然站位接答")
	at(15.19)
	check(game.art.idle_caption.text == idle.Lines[[0,2]][1],"答句保持到原时限")
	at(15.21)
	check(not game.art.idle_caption.visible and not idle.scene.is_empty(),"5.2 秒后答句先撤，预备动作保持到原时限")
	at(16.81)
	check(idle.scene.is_empty(),"6.8 秒后共看场景释放")
	at(51.99)
	check(idle.scene.is_empty(),"42 秒冷却内不重开")
	at(52.00)
	check(idle.scene.get("ids") == [0,2],"42 秒冷却后自然恢复")
	at(52.50)
	check(game.art.idle_caption.text == idle.Lines[[0,2]][0],"恢复后仍用原首句")
	print("WATCH_TIMING start=10.00 prep=10.44 first=10.50 reply=12.51 text_end=15.21 scene_end=16.81 cold=51.99 resume=52.00 ids=[0,2]")

func geometry_guards() -> void:
	# 玩家不能凑成第二位；墙前第三人、异层、矩形外、距离越界和遮挡照均由原判据静默。
	fresh()
	photo("9001",21,3)
	sim.people[0].p = View.SPOTS[0]
	sim.actor().p = Vector2(5.3,4.0)
	game.yaw = .768
	game._update_view()
	check(game.photo_wall.observe(game).occupants == [[0],[]],"玩家在墙前观看区不计入候选")
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"玩家不补足共看人数")
	silent("只有玩家与一位伙伴时静默")

	natural()
	sim.people[1].p = Vector2(5.5,4.3)
	check(game.photo_wall.observe(game).occupants[1].size() + game.photo_wall.observe(game).occupants[0].size() == 3,"第三人确实在观看区")
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"墙前第三人使整段静默")
	silent("不绕过第三人在场")

	natural()
	sim.teams = [[0],[1],[2],[4,3]]
	sim.people[3].p = sim.actor().p + Vector2(1.2,0.)
	check(game.photo_wall.observe(game).occupants == [[],[0,2]],"随玩家同队的伙伴不占扩展观看区")
	check(idle._photo(game,game.photo_wall.observe(game)).get("ids",[]) == [0,2],"原固定双人不受随行伙伴干扰")

	natural()
	sim.people[2].zone = 0
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"异层伙伴不参与")
	silent("异层只有一位时静默")

	natural()
	sim.people[0].p = Vector2(7.38,4.96)
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"观看深度外伙伴不参与")
	silent("远于墙前观察区时静默")

	natural()
	sim.people[0].p = Vector2(1.,5.)
	check(game.photo_wall.observe(game).occupants[1].size() == 2,"远距两位都进入同侧候选")
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"两位候选距离超过原上限")
	silent("扩大候选后仍检查两人距离")

	natural()
	sim.people[2].p = Vector2(4.80,4.96)
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"两位候选距离低于原下限")
	silent("自然墙位过近时静默")

	natural("9002",3)
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"照片必须原样含两人")
	silent("非同框旧照静默")

	natural("9003",-1)
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"未知入镜不按猜测开口")
	silent("未知入镜旧照静默")

	natural()
	sim.days.wall.frames[3] = {}
	sim.days.wall.revision += 1
	sim.days.wave += 1
	game.photo_wall.sync(game)
	check(idle._photo(game,game.photo_wall.observe(game)).is_empty(),"空墙不发起共看")
	silent("无有效相片静默")

func state_guards() -> void:
	for mode in ["auto","selected","team","queue","manual","page","motion","bath"]:
		natural()
		at(10.5)
		check(game.art.idle_caption.is_visible_in_tree(),"状态中断前自然首句 "+mode)
		match mode:
			"auto": sim.people[0].auto = false
			"selected": sim.select(1)
			"team": sim.join(0)
			"queue": sim.queue(0,1,Vector2(8.,4.),"客厅")
			"manual": sim.manual = true
			"page": game.ui.page = Wall.PAGE
			"motion": game.ui.motion_off = true
			"bath": sim.people[0].bath_wait = true
		at(10.51)
		check(idle.scene.is_empty() and not game.art.idle_caption.visible and not game.art.idle_caption.is_visible_in_tree(),"自然共看及时中断 "+mode)

	natural()
	at(10.5)
	check(game.art.idle_caption.is_visible_in_tree(),"触屏接管前首句")
	game.pointing = true
	at(10.51)
	check(idle.scene.is_empty() and not game.art.idle_caption.visible,"触控立即中断")

	natural()
	at(10.5)
	game.ui.hide()
	check(not game.art.idle_caption.is_visible_in_tree(),"隐藏界面立即撤字")
	at(10.51)
	check(idle.scene.is_empty(),"隐藏界面后不继续共看")

	natural()
	at(10.5)
	game.yaw = -1.35
	game._update_view()
	check(idle.scene.is_empty() and not game.art.idle_caption.visible,"转离相纸立即中断")

func lifecycle_guards() -> void:
	# 接管中断沿用原冷却，恢复后仍按时限自然触发。
	natural()
	at(10.5)
	sim.people[0].auto = false
	at(10.52)
	check(idle.scene.is_empty() and not game.art.idle_caption.visible,"接管中断首句")
	var due:float = idle.next_at
	sim.people[0].auto = true
	at(11.)
	check(idle.scene.is_empty(),"接管后不立即重播")
	at(due - .01)
	check(idle.scene.is_empty(),"接管后原冷却未缩短")
	at(due)
	check(idle.scene.get("ids") == [0,2],"接管后冷却到点恢复")

	# 更换当前照片后旧话立即让出，不串到下一张。
	natural("9004",21)
	at(10.5)
	check(game.art.idle_caption.is_visible_in_tree(),"换片前正在读第一张")
	photo("9005",1,3)
	at(10.51)
	check(idle.scene.is_empty() and not game.art.idle_caption.visible,"换片立即停止旧共看")
	at(10.9)
	check(idle.scene.is_empty(),"换片后的非同框照片不接答")

	# 读档只恢复游戏状态，不续播旧的半句或冷却中的预备。
	natural("9006",21)
	at(10.5)
	check(game.art.idle_caption.is_visible_in_tree(),"读档前正在共看")
	var cfg:ConfigFile = sim.snapshot()
	check(sim.read_config(cfg),"读取临时快照")
	idle = sim.days.habits.idle
	check(idle.scene.is_empty(),"读档后共看场景为空")
	game._update_view()
	check(not game.art.idle_caption.is_visible_in_tree(),"读档后无旧字幕")

func menu_contract() -> void:
	# 菜单“去墙边”仍只看原固定圈；自然观看区的站位不能把玩家拦在页内。
	natural()
	sim.people[4].zone = 0
	sim.people[4].p = Vector2(8.,4.5)
	game.photo_wall.sync(game)
	game._update_view()
	game.ui.show_page(Wall.PAGE)
	check(game.ui.page == Wall.PAGE and game.ui.wall_menu._actor == 4,"墙页已重建")
	game.ui.wall_menu._act(game.ui,game.ui.wall_menu._epoch,"walk",null)
	check(game.ui.page == "" and not sim.people[4].tasks.is_empty(),"自然观看区伙伴不阻塞去墙边")

	fresh()
	sim.people[0].p = View.SPOTS[0]
	sim.people[1].p = View.SPOTS[1]
	sim.people[4].zone = 0
	sim.people[4].p = Vector2(8.,4.5)
	game.photo_wall.sync(game)
	game._update_view()
	game.ui.show_page(Wall.PAGE)
	game.ui.wall_menu._act(game.ui,game.ui.wall_menu._epoch,"walk",null)
	check(game.ui.page == Wall.PAGE and game.ui.wall_menu.message == "墙前有人，稍后再去。" and sim.people[4].tasks.is_empty(),"原固定圈两人占用仍拦步")

func run() -> void:
	var scene = load("res://snow_street/life.tscn")
	if not scene:
		quit(2)
		return
	root.size = Vector2i(1280,800)
	game = scene.instantiate()
	if not "sim" in game or not game.ui:
		quit(2)
		return
	game.set_process(false)
	root.add_child(game)
	game.set_process(false)
	game.chatter.enabled = false
	game.music.enabled = false
	game.eve.audio = false
	geometry()
	geometry_guards()
	state_guards()
	lifecycle_guards()
	menu_contract()
	game.free()
	print("PHOTO_WALL_WATCH checks=",checks," failures=",failed)
	quit(1 if failed else 0)
