extends SceneTree
## HY4 独立复查：采购演出爪子几何（后台断言，不渲染、不截图、不写文件）。
##
## 借用 game/builds/verify/evening23/deer24/grasp.gd 的场景准备与坐标探针，
## 去掉 res://builds 依赖，改成可重复使用的断言脚本；参考 tale_errands.gd 中
## _milk / _poster / _market 的爪子几何，只读不改动。
##
## 运行（仓库根目录 PowerShell，APPDATA 子路径含 snow_shop_errands）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/snow_shop_errands/appdata' | Out-Null
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/snow_shop_errands/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path (Resolve-Path 'game').Path `
##     --script res://tests/snow_shop_errands.gd -- --free-life
##
## 判据：
## - --free-life 正式入口；life.tscn 挂真场景；断言 headless + Dummy + APPDATA 隔离。
## - milk-4/5：Bibi 拉 Banban 的两爪距离明显收窄，最后贴到袖边。
## - poster-7：小票笔尖落在纸面内，笔杆沿铅笔轴经过 Bibi 爪子。
## - market-7：Nobi 与 Bobo 手靠拢，并随 draw 收得更近。
## - poster-1：Yesbi 站在 Bobo 头冠锚点上（附加）。
## - 全部循环有界，无 while、无长等待；退出码 0 通过，2 环境，1 断言失败。

const P = preload("res://snow_street/tale_presents.gd")

const OUT := "res://builds/verify/snow_shop_errands"
const AGES := [0.12, 0.28, 0.46, 0.64, 0.82, 1.0, 1.25, 1.6, 2.0]
const MILK_LIMIT := 0.12
const POSTER_SHAFT_LIMIT := 0.015
const MARKET_LIMIT := 0.22
const HEAD_ANCHOR_LIMIT := 0.002

var g: Node
var sim
var d
var checks := 0
var failed := 0
var fatal := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String, detail: String = "") -> void:
	checks += 1
	if ok:
		return
	failed += 1
	printerr("FAIL ", label, " ", detail)


func quit_code() -> int:
	if fatal:
		return 2
	return 1 if failed else 0


func environment_ok() -> bool:
	var flags: Array = OS.get_cmdline_user_args()
	var uid: String = OS.get_user_data_dir().replace("\\", "/").to_lower()
	var headless: bool = DisplayServer.get_name() == "headless"
	var dummy: bool = AudioServer.get_driver_name() == "Dummy"
	var free_life: bool = "--free-life" in flags
	var user_dir: String = ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	var base: String = ProjectSettings.globalize_path(OUT).replace("\\", "/").to_lower()
	if base.ends_with("/"):
		base = base.substr(0, base.length() - 1)
	var isolated: bool = user_dir.begins_with(base + "/") and "snow_shop_errands" in uid
	print("ENV display=", DisplayServer.get_name(), " audio=", AudioServer.get_driver_name(),
		" free_life=", free_life, " user=", user_dir, " appdata=", uid)
	if not headless or not dummy or not free_life or not isolated:
		print("FATAL 需 --headless --audio-driver Dummy --free-life，且 APPDATA 子路径含 snow_shop_errands")
		return false
	return true


## 仿 grasp.gd 的 scene()：直设故事节点与行号，清掉任务/会面/过场后走真 go_to / tick / stage.paint。
func scene(id: String, age: float) -> void:
	var parts: Array = id.split("-")
	var key: String = String(parts[0])
	d.reset()
	sim.done.erase("tale_flight")
	sim.done.erase("tale_melody")
	sim.done.erase("tale_visit")
	sim.done.erase("tale_album")
	sim.done.erase("tale_cue")
	sim.done.tale_red_thread = false
	g.ui.motion_off = false
	for j in 5:
		sim.clear(j)
	sim.meeting = false
	sim.story = 0.0
	g.art.leave_table()
	g.last_zone = -1
	d.st.key = key
	d.st.line = parts[1].to_int() if parts.size() > 1 else 0
	d.st.away = false
	sim.time = 19.1
	sim.tree_on = true
	sim.dirt = false
	if key in ["meal", "bowl"]:
		sim.done.tale_served = true
	d.go_to(true)
	# 保留 go_to 读出的对白或互动，不能在镜头出现前统一 mark。
	d.age = age
	g.dusk = -1.0
	g._update_view()
	g.ui.render()
	d.frame(0.0)
	check(d.stage.current == key and d.stage.line == d.st.line and d.stage.hot == d.action
		and is_equal_approx(d.stage.age, age) and (d.talking or d.action != ""), "镜头已绘制 " + id)


func paw(m: Node3D, side: int) -> Vector3:
	return P._paw(m, side)


func _pair_distance(a: Vector3, b: Vector3) -> float:
	return a.distance_to(b)


func _grip_milk() -> bool:
	var bi: Node3D = g.art.models[2]
	var ban: Node3D = g.art.models[3]
	var early: Array = []
	var late: Array = []
	for line in [4, 5]:
		for age in AGES:
			scene("milk-%d" % line, age)
			var hand: Vector3 = paw(bi, -1)
			var other: Vector3 = paw(ban, 1)
			var sleeve: Vector3 = hand + Vector3(0.085, -0.007, 0.007)
			var dist: float = _pair_distance(hand, other)
			var sleeve_dist: float = _pair_distance(sleeve, other)
			var to_elbow: float = hand.distance_to(ban.to_global(Vector3(58.0, 41.0, 4.0)))
			print("milk ",line," ",age," dist=",dist," sleeve=",sleeve_dist)
			if line == 4 and age <= 0.28:
				early.append(dist)
			if line == 5 or age >= 0.615:
				late.append(dist)
			check(is_finite(dist) and is_finite(sleeve_dist) and is_finite(to_elbow),
				"milk-%d age=%.2f finite" % [line, age], "dist=%s" % str(dist))
			if line == 5 or age >= 0.615:
				check(dist <= MILK_LIMIT, "milk-%d 两爪应靠拢" % line,
					"age=%.2f dist=%.4f sleeve=%.4f" % [age, dist, sleeve_dist])
				check(sleeve_dist <= 0.01, "milk-%d Banban 爪应贴到 Bibi 袖边" % line,
					"age=%.2f sleeve=%.4f dist=%.4f" % [age, sleeve_dist, dist])
	var early_min: float = INF
	for v in early:
		early_min = minf(early_min, float(v))
	var late_max: float = 0.0
	for v in late:
		late_max = maxf(late_max, float(v))
	check(late_max < early_min - 0.05, "milk-4/5 两爪距离应随拉手明显收窄",
		"early_min=%.4f late_max=%.4f" % [early_min, late_max])
	return true


func _grip_poster() -> bool:
	var bi: Node3D = g.art.models[2]
	for age in AGES:
		scene("poster-7", age)
		var note: Node3D = d.stage.props.cached.get("shopping_list")
		var pen: Node3D = d.stage.props.cached.get("brass_pencil")
		check(note != null and pen != null and note.is_visible_in_tree() and pen.is_visible_in_tree(), "poster-7 age=%.2f 小票与铅笔应显示" % age)
		if note == null or pen == null:
			continue
		var nib: Vector3 = pen.global_position
		var local_nib: Vector3 = note.to_local(nib)
		# 小票纸面以 note 原点为中心，宽约 0.61、高约 0.46（见 close_note 与 sheet）。
		var in_paper: bool = absf(local_nib.x) <= 0.345 and absf(local_nib.y) <= 0.27 and absf(local_nib.z) <= 0.05
		var hand: Vector3 = paw(bi, -1)
		# 铅笔有动态缩放。木杆中心 y=.151，长 .214，排除锥形笔尖和橡皮。
		var grip := pen.to_local(hand)
		var on_shaft := Vector2(grip.x, grip.z).length()
		print("poster-7 ", age, " grip=", grip, " nib=", local_nib)
		check(in_paper, "poster-7 笔尖应落在小票纸面内",
			"age=%.2f local=%s" % [age, str(local_nib)])
		check(on_shaft <= POSTER_SHAFT_LIMIT, "poster-7 笔杆应经过 Bibi 爪子",
			"age=%.2f gap=%.4f" % [age, on_shaft])
		check(grip.y >= 0.044 and grip.y <= 0.258, "poster-7 爪心投影应落在木杆上",
			"age=%.2f grip=%s" % [age, str(grip)])
		check(paw(g.art.models[0], -1).distance_to(hand) > 0.05,
			"poster-7 握笔爪应是 Bibi 而非 Nobi 的闲爪",
			"age=%.2f gap=%.4f" % [age, paw(g.art.models[0], -1).distance_to(hand)])
	return true


func _grip_market() -> bool:
	scene("market-6", 2.0)
	var root1: Node3D = d.stage.props.cached.get("root1")
	var bag: Node3D = d.stage.props.cached.get("produce_tote")
	check(d.action == "catch" and root1 != null and bag != null, "market-6 等待接菜")
	if not root1 or not bag: return false
	var point := Vector3.UP * 0.294
	var edge := root1.to_global(point)
	check(edge.y > bag.global_position.y + 0.5, "market-6 选择前胡萝卜停在筐边")
	d.choose()
	check(d.action == "" and d.talking and sim.done.get("tale_cue","") == "market:6", "market-6 接菜后回到对白")
	d.age = 0.64
	d.frame(0.0)
	var caught := bag.to_local(root1.to_global(point))
	check(root1.is_visible_in_tree() and bag.is_visible_in_tree() and caught.distance_to(Vector3(-0.078,0.015,0.0)) < 0.01,
		"market-6 胡萝卜落进袋里", str(caught))
	var no: Node3D = g.art.models[0]
	var bo: Node3D = g.art.models[1]
	for age in AGES:
		scene("market-7", age)
		var a: Vector3 = paw(no, 1)
		var b: Vector3 = paw(bo, -1)
		var dist: float = _pair_distance(a, b)
		print("market-7 ", age, " dist=", dist)
		check(is_finite(dist) and dist <= MARKET_LIMIT, "market-7 Nobi 与 Bobo 手应靠拢",
			"age=%.2f dist=%.4f a=%s b=%s" % [age, dist, str(a - d.stage.base), str(b - d.stage.base)])
	scene("market-7", 0.12)
	var early: float = paw(no, 1).distance_to(paw(bo, -1))
	scene("market-7", 2.0)
	var late: float = paw(no, 1).distance_to(paw(bo, -1))
	check(late <= 0.14 and late < early - 0.05, "market-7 两手应随动作再收近",
		"early=%.4f late=%.4f" % [early, late])
	return true


func _grip_poster_head() -> bool:
	for age in AGES:
		scene("poster-1", age)
		var bo: Node3D = g.art.models[1]
		var yes: Node3D = g.art.models[4]
		var slip := smoothstep(0.13, 0.534, age) * (1.0 - smoothstep(0.818, 1.33, age))
		var cap: Vector3 = bo.parts.head.to_global(Vector3(0.0, 83.1, 2.0 + 18.0 * slip))
		var feet: Vector3 = yes.to_global(Vector3(0.0, 0.0, 0.0))
		var gap: float = _pair_distance(feet, cap)
		check(gap <= HEAD_ANCHOR_LIMIT, "poster-1 Yesbi 应站在 Bobo 头冠锚点",
			"age=%.2f gap=%.4f" % [age, gap])
	return true


func run() -> void:
	if not environment_ok():
		fatal = true
		quit(2)
		return
	g = load("res://snow_street/life.tscn").instantiate()
	if g == null:
		print("FATAL life.tscn 无法实例化")
		fatal = true
		quit(2)
		return
	root.add_child(g)
	current_scene = g
	g.set_process(false)
	g.eve.audio = false
	g.set_physics_process(false)
	sim = g.sim
	d = g.tale
	d.begin()
	await process_frame

	check(_grip_milk(), "milk 采样完成")

	check(_grip_poster(), "poster 采样完成")

	check(_grip_market(), "market 采样完成")

	check(_grip_poster_head(), "poster_head 采样完成")
	print("snow_shop_errands ", checks, " checks, ", failed, " failures")
	g.queue_free()
	await process_frame
	quit(quit_code())
