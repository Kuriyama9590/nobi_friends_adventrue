extends SceneTree
## 雪灯街坊院墙/自家栅栏/桥栏牌柱/便利店招牌墙 · 五人从路上斜挤墙再沿墙拐弯的实机取证脚本。
## 只读取景：实例化 res://snow_street/life.tscn，用游戏真实键盘 held + app._process 驱动 sim.update 与跟随，
## 不修改任何生产代码，不调用存档/拍照接口，不重生烘焙。
##
## 运行约束：只能在 Nobi.RenderTest 新建的非交互隔离桌面运行（非 --headless），--audio-driver Dummy，
## 且 APPDATA 指向 game/builds/verify/yard-view/appdata/... 下的隔离目录（脚本启动自检 user:// 路径）。
## 命名参数（-- 之后）：
##   --before            文件名前缀 before（默认）
##   --after             文件名前缀 after
##   --tag <自定义名>     覆盖文件名前缀（仅保留字母数字、_、-、中文，防止路径越界）
## 输出（均在 res://builds/verify/yard-view/）：
##   <tag>__<scenario>__<moment>__top.png     俯视（透视高位近垂直，固定机位）
##   <tag>__<scenario>__<moment>__close.png   近景（透视贴墙斜看，固定机位，从步道一侧看墙不挡人）
##   <tag>__coords.json                      各机位五人坐标/屏幕像素/两两间距/墙距/碰撞盒包含 + 每段全程留空统计
##   <tag>__overview.png                     6 行(场景) × 6 列(3 时刻 × [俯视, 近景]) 缩略总表

const OUT_DIR := "res://builds/verify/yard-view"
const DT := 1.0 / 60.0 # 实机 60fps 逐帧步长（对齐生活模式每帧 sim.update 的真实节奏）
const HERO_NAMES := ["Nobi", "Bobo", "Bibi", "Banban", "Yesbi"]

var app
var tag := "before"
var records: Array = []
var leg_reports: Array = []
var scenario_meta: Array = []
var sheet := Image.create(2400, 1500, false, Image.FORMAT_RGBA8)
var fatal_errors: Array = []


func _initialize() -> void:
	run.call_deferred()


func v2a(p: Vector2) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001)]


func v3a(p: Vector3) -> Array:
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]


func box_at(cx: float, cz: float, w: float, d: float, kind: String, label: String) -> Dictionary:
	return {"rect": [snappedf(cx - w * .5, 0.001), snappedf(cz - d * .5, 0.001),
		snappedf(cx + w * .5, 0.001), snappedf(cz + d * .5, 0.001)], "kind": kind, "label": label}


func in_box(p: Vector2, r: Array) -> bool:
	return p.x >= r[0] and p.x <= r[2] and p.y >= r[1] and p.y <= r[3]


func box_dist(p: Vector2, r: Array) -> float:
	var dx := maxf(maxf(r[0] - p.x, 0.), p.x - r[2])
	var dz := maxf(maxf(r[1] - p.y, 0.), p.y - r[3])
	return Vector2(dx, dz).length()


func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(.000001, ab.length_squared()), 0., 1.)
	return p.distance_to(a + ab * t)


func parse_tag() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--after"):
		tag = "after"
	if args.has("--before"):
		tag = "before"
	for i in args.size():
		if args[i] == "--tag" and i + 1 < args.size():
			tag = String(args[i + 1]).strip_edges()
	var clean := ""
	for i in tag.length():
		var ch := tag.substr(i, 1)
		var code := ch.unicode_at(0)
		var ok := (code >= 48 and code <= 57) or (code >= 65 and code <= 90) \
			or (code >= 97 and code <= 122) or ch == "_" or ch == "-" or (code >= 0x4e00 and code <= 0x9fff)
		clean += ch if ok else "_"
	tag = clean if clean != "" else "before"


# 六户 yard() 的 hedge 段（w=20, yard=7 -> run=9.05, 绿篱宽 run-0.12=8.93、厚 0.14）与门柱/方帽。
func yard_wall_boxes(bx: float, edge: float, label_prefix: String) -> Array:
	return [
		box_at(bx, edge, 8.93, 0.14, "wall", label_prefix + "蓝绿薄墙(HEDGE #2f5a54)"),
		box_at(bx, edge, 9.05, 0.18, "wall", label_prefix + "墙基座/雪沿(.18厚)"),
	]


func yard_post_boxes(px: float, edge: float, label_prefix: String) -> Array:
	return [
		box_at(px, edge, 0.18, 0.18, "post", label_prefix + "木门柱身"),
		box_at(px, edge, 0.26, 0.26, "post", label_prefix + "门柱方帽(0.26)"),
	]


func build_scenarios() -> Array:
	# ---------- 1. A 户院墙 z=-39（对照用户参考图：方帽木柱、蓝绿薄墙、雪帽红果灌木、暗红信箱） ----------
	# 街坊.js H.A: x=-3, z=-32, f=-1, yard=7 -> edge=-39, bx=-8.475/2.475；门柱 x=-4.05/-1.95；
	# 信箱 mx=-3+8.6=5.6, mz=-32-6.55=-38.55；garden 北端绿篱 x=8.45, z=-38.91, 2.94×0.23；
	# laneways07 n=0 (a=PI): 灌木世界 z=-32-5.829=-37.829，q=-1 世界 x=-3+(3.437+j*.916)。
	var a_boxes := []
	a_boxes.append_array(yard_wall_boxes(2.475, -39., "A东段"))
	a_boxes.append_array(yard_wall_boxes(-8.475, -39., "A西段"))
	for px in [-4.05, -1.95]:
		a_boxes.append_array(yard_post_boxes(px, -39., "A门柱"))
	a_boxes.append(box_at(8.45, -38.91, 2.94, 0.23, "wall", "A庭院角绿篱(#2f5a54)"))
	a_boxes.append(box_at(5.6, -38.55, 0.42, 0.32, "prop", "A信箱暗红箱体(#b65b5b)"))
	for j in 6:
		a_boxes.append(box_at(-3. + 3.437 + j * .916, -37.829, 1.533, 1.19, "bush",
			"A雪帽灌木%d(含红果侧)" % j))

	# ---------- 2. E 户院墙 z=21 东段 ----------
	# 街坊.js H.E: x=-16, z=14, f=1 -> edge=21, 东段 bx=-10.525；门柱 -14.95/-17.05；信箱 (-7.4,20.55)；
	# laneways07 n=4 (a=0): 灌木 z=14+5.829=19.829，q=1 世界 x=-16+(3.437+j*.916)。
	var e_boxes := []
	e_boxes.append_array(yard_wall_boxes(-10.525, 21., "E东段"))
	for px in [-14.95, -17.05]:
		e_boxes.append_array(yard_post_boxes(px, 21., "E门柱"))
	e_boxes.append(box_at(-7.4, 20.55, 0.42, 0.32, "prop", "E信箱暗红箱体"))
	for j in 6:
		e_boxes.append(box_at(-16. + 3.437 + j * .916, 19.829, 1.533, 1.19, "bush", "E雪帽灌木%d" % j))

	# ---------- 3. C 户平移后 z=32.6 院墙 ----------
	# 邻里庭院.js surroundings06 把 S 组 z+6：edge 26.6+6=32.6；C cx=-13 -> bx=-18.475/-7.525，门柱 -14.05/-11.95；
	# laneways07 n=2 (x=-13, z=39.6, a=PI): q=1 世界 x=-13-(3.437+j*.916)，灌木 z=39.6-5.829=33.771。
	var c_boxes := []
	c_boxes.append_array(yard_wall_boxes(-18.475, 32.6, "C西段"))
	c_boxes.append_array(yard_wall_boxes(-7.525, 32.6, "C东段"))
	for px in [-14.05, -11.95]:
		c_boxes.append_array(yard_post_boxes(px, 32.6, "C门柱"))
	for j in 6:
		c_boxes.append(box_at(-13. - 3.437 - j * .916, 33.771, 1.533, 1.19, "bush", "C雪帽灌木%d" % j))

	# ---------- 4. 自家栅栏 z=21 ----------
	# 雪街.js buildFences: fenceRun('x',21,-2.90,12.6) seg=15.5/6=2.5833 内柱 x=-0.3167..10.0167，
	# 柱 0.16、石座 0.22、横栏雪顶厚 0.14；buildGates 门柱 x=12.7/15.3, z=21 木身 0.20、方帽 0.34(#343a52)。
	var home_boxes := [
		box_at(4.85, 21., 15.5, 0.07, "wall", "自家栅栏左段横栏/竖条"),
		box_at(19.15, 21., 7.5, 0.07, "wall", "自家栅栏右段横栏/竖条"),
		box_at(4.85, 21., 15.5, 0.14, "wall", "自家栅栏左段雪顶宽(0.14)"),
		box_at(19.15, 21., 7.5, 0.14, "wall", "自家栅栏右段雪顶宽(0.14)"),
	]
	for k in range(1, 6):
		home_boxes.append(box_at(-2.9 + k * (15.5 / 6.), 21., 0.22, 0.22, "post", "自家栅栏内柱%d" % k))
	for px in [12.7, 15.3]:
		home_boxes.append(box_at(px, 21., 0.20, 0.20, "post", "自家院门木柱"))
		home_boxes.append(box_at(px, 21., 0.34, 0.34, "post", "自家院门方帽(#343a52)"))

	# ---------- 5. 雪灯桥北栏杆与桥头灯柱/桥名牌 ----------
	# 邻里庭院.js riverBridge06: z=26.8-5.65=21.15；横栏厚 .156；j%9==0 大柱 x=74.5+3k (0.248×0.241)；
	# 桥头灯座 x=74.24/92.76 (0.678×0.675)；桥头牌 board06 在 (73.89,21.15) 厚 .123、宽 .592。
	# walk.gd: x∈(73.7,93.3) 时 z∈[21.78,31.82]；x<=73.7 时 z>=21 可走，形成 (73.7,21.78) 台阶口。
	var bridge_boxes := [
		box_at(83.5, 21.15, 18.1, 0.156, "wall", "雪灯桥北栏杆红横杆"),
		box_at(74.24, 21.15, 0.678, 0.675, "post", "雪灯桥桥头灯柱座(西)"),
		box_at(73.89, 21.15, 0.123, 0.592, "wall", "雪灯桥桥头牌墙(board06 #28)"),
	]
	for k in range(6):
		bridge_boxes.append(box_at(74.5 + 3. * k, 21.15, 0.248, 0.241, "post", "桥栏杆立柱%d" % k))

	# ---------- 6. 类似牌墙：便利店立面招牌墙裙、红售货机与门前灯柱 ----------
	# 雪灯商店街.js konbini: frame(g,-51,35,PI) -> 世界 x=-51-u, z=35-v。
	# 售货机 local u=5.193,v=1.116,w=1.487,d=.93 -> (-56.193,33.884)；门前灯柱 local u=±1.837,v=.875 -> z=34.125；
	# 窗下墙裙 local v=.034 (厚 .17 -> z=34.966) 与门侧灯箱座 v=.154 (z=34.846)。walkable [-56.6,32,-45.5,34.13] 压进售货机与灯柱。
	var sign_boxes := [
		box_at(-56.193, 33.884, 1.487, 0.93, "prop", "便利店旁红售货机主体"),
		box_at(-52.837, 34.125, 0.154, 0.154, "post", "便利店前灯柱西(帽径.154)"),
		box_at(-49.163, 34.125, 0.154, 0.154, "post", "便利店前灯柱东(帽径.154)"),
		box_at(-54.373, 34.966, 4.319, 0.17, "wall", "便利店左窗下墙裙"),
		box_at(-47.627, 34.966, 4.319, 0.17, "wall", "便利店右窗下墙裙"),
		box_at(-56.692, 35.0, 0.583, 0.457, "wall", "便利店西角门柱墙"),
	]

	return [
		{
			"id": "yard_zm39_A",
			"title": "A户院墙z=-39(方帽木柱/蓝绿薄墙/雪帽红果灌木/信箱)",
			"source": "街坊.js yard() H.A edge=-39; laneways07 n=0",
			"wall": {"a": Vector2(-13.0, -39.0), "b": Vector2(7.0, -39.0), "open_normal": Vector2(0, -1)},
			"start": Vector2(-5.8, -41.8),
			"follow_dir": Vector2(-1, 0.05),
			"legs": [
				{"name": "squeeze_斜挤墙", "frames": 78, "dir": Vector2(0.35, 0.94)},
				{"name": "along_沿墙拐弯向东", "frames": 165, "dir": Vector2(1, 0.06)},
				{"name": "settle_松键停步", "frames": 48, "dir": Vector2.ZERO},
			],
			"moments": [
				{"after_leg": 0, "moment": "01_squeeze", "top_target": Vector3(-5.0, 0.35, -40.0),
					"close_pos": Vector3(-12.5, 3.6, -44.6), "close_look": Vector3(-5.0, 0.45, -40.0)},
				{"after_leg": 1, "moment": "02_along_move", "top_target": Vector3(1.8, 0.35, -39.0),
					"close_pos": Vector3(-5.5, 3.6, -44.5), "close_look": Vector3(1.8, 0.45, -39.0)},
				{"after_leg": 2, "moment": "03_settle", "top_target": Vector3(1.8, 0.35, -39.0),
					"close_pos": Vector3(-5.5, 3.6, -44.5), "close_look": Vector3(1.8, 0.45, -39.0)},
			],
			"aabbs": a_boxes,
		},
		{
			"id": "yard_z21_E",
			"title": "E户院墙z=21东段(方帽木柱/蓝绿薄墙/信箱/红果灌木)",
			"source": "街坊.js yard() H.E edge=21; laneways07 n=4",
			"wall": {"a": Vector2(-16.95, 21.0), "b": Vector2(-6.0, 21.0), "open_normal": Vector2(0, 1)},
			"start": Vector2(-6.2, 22.8),
			"follow_dir": Vector2(1, 0),
			"legs": [
				{"name": "squeeze_斜挤墙", "frames": 78, "dir": Vector2(-0.42, -0.91)},
				{"name": "along_沿墙拐弯向西", "frames": 150, "dir": Vector2(-1, -0.06)},
				{"name": "settle_松键停步", "frames": 48, "dir": Vector2.ZERO},
			],
			"moments": [
				{"after_leg": 0, "moment": "01_squeeze", "top_target": Vector3(-6.8, 0.35, 21.4),
					"close_pos": Vector3(1.0, 3.6, 26.2), "close_look": Vector3(-6.8, 0.45, 21.4)},
				{"after_leg": 1, "moment": "02_along_move", "top_target": Vector3(-11.2, 0.35, 21.3),
					"close_pos": Vector3(-4.4, 3.6, 26.0), "close_look": Vector3(-11.2, 0.45, 21.2)},
				{"after_leg": 2, "moment": "03_settle", "top_target": Vector3(-11.2, 0.35, 21.3),
					"close_pos": Vector3(-4.4, 3.6, 26.0), "close_look": Vector3(-11.2, 0.45, 21.2)},
			],
			"aabbs": e_boxes,
		},
		{
			"id": "yard_z32_6_C",
			"title": "C户平移院墙z=32.6(门柱-14.05/蓝绿薄墙/红果灌木)",
			"source": "邻里庭院.js surroundings06 z+6 (edge=32.6); 街坊.js yard() H.C",
			"wall": {"a": Vector2(-22.94, 32.6), "b": Vector2(-3.06, 32.6), "open_normal": Vector2(0, -1)},
			"start": Vector2(-11.4, 30.5),
			"follow_dir": Vector2(1, 0),
			"legs": [
				{"name": "squeeze_斜挤墙", "frames": 78, "dir": Vector2(-0.32, 0.95)},
				{"name": "along_沿墙拐弯向西", "frames": 120, "dir": Vector2(-1, 0.08)},
				{"name": "settle_松键停步", "frames": 48, "dir": Vector2.ZERO},
			],
			"moments": [
				{"after_leg": 0, "moment": "01_squeeze", "top_target": Vector3(-11.8, 0.35, 32.0),
					"close_pos": Vector3(-4.5, 4.0, 27.8), "close_look": Vector3(-11.8, 0.45, 32.0)},
				{"after_leg": 1, "moment": "02_along_move", "top_target": Vector3(-15.2, 0.35, 32.3),
					"close_pos": Vector3(-7.8, 4.0, 28.2), "close_look": Vector3(-15.2, 0.45, 32.4)},
				{"after_leg": 2, "moment": "03_settle", "top_target": Vector3(-15.2, 0.35, 32.3),
					"close_pos": Vector3(-7.8, 4.0, 28.2), "close_look": Vector3(-15.2, 0.45, 32.4)},
			],
			"aabbs": c_boxes,
		},
		{
			"id": "home_fence_z21",
			"title": "自家栅栏z=21与院门窄口(方帽门柱12.7/15.3/进院拐弯)",
			"source": "雪街.js buildFences/buildGates; home_plan.gd 门径 [13.14,15.41,14.86,21.35]",
			"wall": {"a": Vector2(-2.9, 21.0), "b": Vector2(22.9, 21.0), "open_normal": Vector2(0, 1)},
			"start": Vector2(9.6, 22.8),
			"follow_dir": Vector2(-1, 0),
			"legs": [
				{"name": "squeeze_斜挤栅栏", "frames": 78, "dir": Vector2(0.62, -0.78)},
				{"name": "along_沿栅栏向院门", "frames": 72, "dir": Vector2(0.75, -0.66)},
				{"name": "gate_turn_拐入窄门径", "frames": 84, "dir": Vector2(0.05, -1)},
				{"name": "settle_松键停步", "frames": 60, "dir": Vector2.ZERO},
			],
			"moments": [
				{"after_leg": 0, "moment": "01_squeeze", "top_target": Vector3(9.6, 0.35, 21.5),
					"close_pos": Vector3(16.8, 3.8, 26.8), "close_look": Vector3(9.8, 0.45, 21.3)},
				{"after_leg": 2, "moment": "02_along_move", "top_target": Vector3(13.8, 0.35, 19.2),
					"close_pos": Vector3(8.5, 4.6, 13.8), "close_look": Vector3(13.8, 0.45, 19.3), "top_h": 13.5},
				{"after_leg": 3, "moment": "03_settle", "top_target": Vector3(13.8, 0.35, 19.2),
					"close_pos": Vector3(8.5, 4.6, 13.8), "close_look": Vector3(13.8, 0.45, 19.3), "top_h": 13.5},
			],
			"aabbs": home_boxes,
		},
		{
			"id": "bridge_xuelamp",
			"title": "雪灯桥桥头牌柱/台阶口/北栏杆(挤墙拐弯上桥)",
			"source": "邻里庭院.js riverBridge06 z=21.15; walk.gd x∈(73.7,93.3) z∈[21.78,31.82]",
			"wall": {"a": Vector2(74.5, 21.15), "b": Vector2(92.5, 21.15), "open_normal": Vector2(0, 1)},
			"start": Vector2(70.8, 21.35),
			"follow_dir": Vector2(-1, 0),
			"legs": [
				{"name": "squeeze_斜挤桥头牌柱", "frames": 84, "dir": Vector2(0.95, -0.31)},
				{"name": "clear_绕出台阶口", "frames": 48, "dir": Vector2(0.7, 1)},
				{"name": "along_沿桥栏拐弯向东", "frames": 120, "dir": Vector2(1, -0.18)},
				{"name": "settle_松键停步", "frames": 48, "dir": Vector2.ZERO},
			],
			"moments": [
				{"after_leg": 0, "moment": "01_squeeze", "top_target": Vector3(71.6, 0.35, 21.5),
					"close_pos": Vector3(80.5, 3.8, 27.8), "close_look": Vector3(71.8, 0.5, 21.3)},
				{"after_leg": 2, "moment": "02_along_move", "top_target": Vector3(77.6, 0.35, 22.0),
					"close_pos": Vector3(88.0, 3.8, 27.8), "close_look": Vector3(77.8, 0.5, 22.0)},
				{"after_leg": 3, "moment": "03_settle", "top_target": Vector3(77.6, 0.35, 22.0),
					"close_pos": Vector3(88.0, 3.8, 27.8), "close_look": Vector3(77.8, 0.5, 22.0)},
			],
			"aabbs": bridge_boxes,
		},
		{
			"id": "sign_wall_konbini",
			"title": "便利店招牌墙裙/红售货机/门前灯柱(类似牌墙)",
			"source": "雪灯商店街.js konbini; footPaths06 [-56.6,32,-45.5,34.13]",
			"wall": {"a": Vector2(-56.5, 34.95), "b": Vector2(-45.5, 34.95), "open_normal": Vector2(0, -1)},
			"start": Vector2(-55.6, 31.2),
			"follow_dir": Vector2(1, 0),
			"legs": [
				{"name": "squeeze_斜挤售货机与牌墙", "frames": 96, "dir": Vector2(-0.15, 0.99)},
				{"name": "along_沿牌墙拐弯向东", "frames": 126, "dir": Vector2(1, 0.08)},
				{"name": "settle_松键停步", "frames": 48, "dir": Vector2.ZERO},
			],
			"moments": [
				{"after_leg": 0, "moment": "01_squeeze", "top_target": Vector3(-54.2, 0.35, 32.7),
					"close_pos": Vector3(-47.0, 3.8, 27.8), "close_look": Vector3(-54.2, 0.5, 32.9)},
				{"after_leg": 1, "moment": "02_along_move", "top_target": Vector3(-51.5, 0.35, 33.6),
					"close_pos": Vector3(-43.8, 3.8, 28.0), "close_look": Vector3(-51.5, 0.5, 33.8)},
				{"after_leg": 2, "moment": "03_settle", "top_target": Vector3(-51.5, 0.35, 33.6),
					"close_pos": Vector3(-43.8, 3.8, 28.0), "close_look": Vector3(-51.5, 0.5, 33.8)},
			],
			"aabbs": sign_boxes,
		},
	]


func group_positions() -> Array:
	var out := []
	for i in 5:
		out.append(app.sim.people[i].p)
	return out


func pair_stats(ps: Array) -> Dictionary:
	var min_pair := INF
	var max_pair := 0.0
	for i in 5:
		for j in range(i + 1, 5):
			var d: float = ps[i].distance_to(ps[j])
			min_pair = minf(min_pair, d)
			max_pair = maxf(max_pair, d)
	var group: Array = app.sim.team(app.sim.selected)
	var gaps := []
	var min_adj := INF
	for k in range(group.size() - 1):
		var d: float = ps[group[k]].distance_to(ps[group[k + 1]])
		gaps.append(snappedf(d, 0.001))
		min_adj = minf(min_adj, d)
	return {"min_pair": min_pair, "max_pair": max_pair, "min_adj": min_adj, "team_gaps": gaps}


func step_one(dir: Vector2) -> void:
	# 与 life.gd _process 中 WASD 分支一致：held(KEY_D) + yaw 使世界速度方向精确等于 dir，步速为非 Shift 的 2.75m/s。
	app.held.clear()
	if dir.length_squared() > 0.000001:
		var unit := dir.normalized()
		app.yaw = atan2(-unit.y, unit.x)
		app.held[KEY_D] = true
	app.ui.page = ""
	app.sim.story = 0.
	app._process(DT)


func run_leg(s: Dictionary, leg: Dictionary, scenario_index: int) -> Dictionary:
	var frames: int = leg["frames"]
	var dir: Vector2 = leg["dir"]
	var aabbs: Array = s["aabbs"]
	var min_pair := INF
	var min_adj := INF
	var peak_inside_hard := 0
	var peak_inside_any := 0
	var inside_hard_frames := [0, 0, 0, 0, 0]
	var inside_any_frames := [0, 0, 0, 0, 0]
	var non_allows_frames := 0
	var total_members := 0
	for f in frames:
		step_one(dir)
		var ps := group_positions()
		var st := pair_stats(ps)
		min_pair = minf(min_pair, st["min_pair"])
		min_adj = minf(min_adj, st["min_adj"])
		var hard_now := 0
		var any_now := 0
		for i in 5:
			var p: Vector2 = ps[i]
			total_members += 1
			if not app.sim.nav.allows(0, p):
				non_allows_frames += 1
			var in_hard := false
			var in_any := false
			for box in aabbs:
				if in_box(p, box["rect"]):
					in_any = true
					if box["kind"] != "bush":
						in_hard = true
			if in_hard:
				hard_now += 1
				inside_hard_frames[i] += 1
			if in_any:
				any_now += 1
				inside_any_frames[i] += 1
		peak_inside_hard = maxi(peak_inside_hard, hard_now)
		peak_inside_any = maxi(peak_inside_any, any_now)
	var end_p := []
	for i in 5:
		end_p.append(v2a(app.sim.people[i].p))
	var summary := {
		"scenario": s["id"], "scenario_index": scenario_index,
		"leg": leg["name"], "frames": frames, "dir": v2a(dir),
		"end_p": end_p,
		"min_pair_dist": snappedf(min_pair, 0.001),
		"min_adjacent_dist": snappedf(min_adj, 0.001),
		"max_members_inside_hard_aabb_same_frame": peak_inside_hard,
		"max_members_inside_any_aabb_same_frame": peak_inside_any,
		"member_inside_hard_aabb_frames": inside_hard_frames,
		"member_inside_any_aabb_frames": inside_any_frames,
		"non_allows_member_frames": non_allows_frames,
		"member_frames_total": total_members,
		"sim_waiting_members": app.sim.people.filter(func(a): return a["waiting"]).size(),
	}
	leg_reports.append(summary)
	return summary


func place_team(s: Dictionary) -> void:
	var sim = app.sim
	sim.cancel()
	sim.teams = [[0, 1, 2, 3, 4]]
	sim.selected = 0
	sim.manual = false
	sim.history.clear()
	sim.story = 0.
	sim.meeting = false
	sim.pace = 1.
	sim.days.using = ""
	app.stop_motion = false
	app.ui.page = ""
	app.held.clear()
	app.reset_camera()
	var start: Vector2 = s["start"]
	var fdir: Vector2 = s["follow_dir"].normalized()
	var pts: Array = [start]
	for k in range(1, 5):
		pts.append(start + fdir * (0.98 * k))
	var allows_ok := true
	for i in 5:
		sim.clear(i)
		var a: Dictionary = sim.people[i]
		a.zone = 0
		a.p = pts[i]
		a.face = atan2(-fdir.x, -fdir.y)
		a.auto = false
		a.moving = false
		a.waiting = false
		if not sim.nav.allows(0, pts[i]):
			allows_ok = false
	if not allows_ok:
		fatal_errors.append("起点不在步行层 " + s["id"] + " " + str(pts))
	app.set_hero(0)
	app.sim.minutes = 19.5 * 60. # 19:30 入夜蓝雪光，贴近用户截图观感
	app.ui.show_page("")
	app.ui.hide()


func capture_shot(s: Dictionary, m: Dictionary, view_name: String, si: int, mi: int) -> void:
	var on: Vector2 = s["wall"]["open_normal"]
	var cam_pos: Vector3
	var look_at: Vector3
	var fov := 45.0
	if view_name == "top":
		var target: Vector3 = m["top_target"]
		cam_pos = Vector3(target.x + on.x * 1.8, m.get("top_h", 12.5), target.z + on.y * 1.8)
		look_at = target
		fov = m.get("top_fov", 45.0)
	else:
		cam_pos = m["close_pos"]
		look_at = m["close_look"]
		fov = m.get("close_fov", 50.0)
	app.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	app.camera.fov = fov
	app.camera.h_offset = 0.0
	app.camera.position = cam_pos
	app.camera.look_at(look_at, Vector3.UP)
	app.snowfall(cam_pos)
	app.ui.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		fatal_errors.append("空帧 " + s["id"] + " " + m["moment"] + " " + view_name)
		return
	var file_name := "%s__%s__%s__%s.png" % [tag, s["id"], m["moment"], view_name]
	var full_path := OUT_DIR + "/" + file_name
	if img.save_png(full_path) != OK:
		fatal_errors.append("PNG 保存失败 " + full_path)
		return
	var thumb := img.duplicate() as Image
	thumb.convert(Image.FORMAT_RGBA8)
	thumb.resize(400, 250, Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(thumb, Rect2i(0, 0, 400, 250), Vector2i((mi * 2 + (0 if view_name == "top" else 1)) * 400, si * 250))

	var wa: Vector2 = s["wall"]["a"]
	var wb: Vector2 = s["wall"]["b"]
	var ps := group_positions()
	var st := pair_stats(ps)
	var team: Array = app.sim.team(app.sim.selected)
	var members := []
	var inside_hard_names := []
	var inside_any_names := []
	var in_frustum_count := 0
	var prev_in_team: Dictionary = {}
	for k in team.size():
		prev_in_team[team[k]] = -1 if k == 0 else team[k - 1]
	for i in 5:
		var p: Vector2 = ps[i]
		var model_pos: Vector3 = app.art.models[i].position
		var torso := model_pos + Vector3.UP * (0.5 * float(app.art.RATIO[i]))
		var in_frustum: bool = (not app.camera.is_position_behind(torso)) and app.camera.is_position_in_frustum(torso)
		if in_frustum:
			in_frustum_count += 1
		var sp: Vector2 = app.camera.unproject_position(torso)
		var my_boxes := []
		var my_hard := []
		var nearest_box := INF
		var nearest_label := ""
		for box in s["aabbs"]:
			if in_box(p, box["rect"]):
				my_boxes.append(box["label"])
				if box["kind"] != "bush":
					my_hard.append(box["label"])
			var bd := box_dist(p, box["rect"])
			if bd < nearest_box:
				nearest_box = bd
				nearest_label = box["label"]
		for bname in my_hard:
			if not inside_hard_names.has(bname):
				inside_hard_names.append(bname)
		for bname in my_boxes:
			if not inside_any_names.has(bname):
				inside_any_names.append(bname)
		var prev_i: int = prev_in_team[i]
		members.append({
			"i": i, "hero": HERO_NAMES[i], "zone": app.sim.people[i].zone,
			"p": v2a(p), "model_pos": v3a(model_pos), "face": snappedf(app.sim.people[i].face, 0.01),
			"moving": app.sim.people[i].moving, "waiting": app.sim.people[i].waiting,
			"busy": app.sim.people[i].busy, "tasks": app.sim.people[i].tasks.size(),
			"allows": app.sim.nav.allows(0, p),
			"wall_line_dist_m": snappedf(seg_dist(p, wa, wb), 0.001),
			"wall_center_signed_open_offset_m": snappedf((p - wa).dot(on), 0.001),
			"inside_hard_aabbs": my_hard, "inside_any_aabbs": my_boxes,
			"nearest_aabb_dist_m": snappedf(nearest_box, 0.001), "nearest_aabb": nearest_label,
			"dist_to_prev_in_team_m": (snappedf(p.distance_to(ps[prev_i]), 0.001) if prev_i >= 0 else null),
			"in_frustum": in_frustum,
			"torso_screen_px": [snappedf(sp.x, 0.1), snappedf(sp.y, 0.1)],
		})
	records.append({
		"tag": tag, "scenario": s["id"], "scenario_title": s["title"], "moment": m["moment"],
		"view": view_name, "png": file_name,
		"sim_time": snappedf(app.sim.time, 0.01), "minutes": snappedf(app.sim.minutes, 0.01),
		"camera": {"position": v3a(app.camera.position), "look_at": v3a(look_at), "fov": fov,
			"projection": app.camera.projection, "viewport_size": v2a(Vector2(root.size))},
		"team_order": team,
		"min_pair_dist_m": snappedf(st["min_pair"], 0.001),
		"max_pair_dist_m": snappedf(st["max_pair"], 0.001),
		"min_adjacent_dist_m": (snappedf(st["min_adj"], 0.001) if st["min_adj"] != INF else null),
		"team_adjacent_gaps_m": st["team_gaps"],
		"any_member_inside_hard_aabb": not inside_hard_names.is_empty(),
		"inside_hard_aabb_members": members.filter(func(mm): return not mm["inside_hard_aabbs"].is_empty()).size(),
		"members_inside_hard_aabb_names": members.filter(func(mm): return not mm["inside_hard_aabbs"].is_empty()).map(func(mm): return mm["hero"]),
		"distinct_hard_aabb_labels_hit": inside_hard_names,
		"members_inside_any_aabb_count": members.filter(func(mm): return not mm["inside_any_aabbs"].is_empty()).size(),
		"all_in_frustum": in_frustum_count == 5,
		"in_frustum_count": in_frustum_count,
		"members": members,
	})
	print("SHOT ", file_name, " min_pair=", snappedf(st["min_pair"], 0.001),
		" in_hard=", records[-1]["inside_hard_aabb_members"],
		" frustum=", in_frustum_count, "/5")


func save_json() -> bool:
	var meta := []
	for s in scenario_meta:
		var leg_defs := []
		for l in s["legs"]:
			leg_defs.append({"name": l["name"], "frames": l["frames"], "dir": v2a(l["dir"])})
		meta.append({"id": s["id"], "title": s["title"], "source": s["source"],
			"wall": {"a": v2a(s["wall"]["a"]), "b": v2a(s["wall"]["b"]), "open_normal": v2a(s["wall"]["open_normal"])},
			"start": v2a(s["start"]), "follow_dir": v2a(s["follow_dir"]),
			"legs": leg_defs, "aabbs": s["aabbs"]})
	var data := {
		"tool": "res://tests/snow_yard_view.gd",
		"tag": tag,
		"dt": DT,
		"speed_mps": 2.75,
		"input_method": "app.held[KEY_D] + yaw 定向，逐帧 app._process(1/60) -> sim.update；松键停步段 dir=ZERO",
		"user_data_dir": OS.get_user_data_dir(),
		"display_server": DisplayServer.get_name(),
		"out_dir": ProjectSettings.globalize_path(OUT_DIR),
		"scenarios": meta,
		"leg_reports": leg_reports,
		"shots": records,
		"fatal_errors": fatal_errors,
	}
	var path := OUT_DIR + "/" + tag + "__coords.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("无法写坐标 JSON " + path)
		return false
	f.store_string(JSON.stringify(data, "  ", true))
	f.close()
	return true


func run() -> void:
	parse_tag()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	if DisplayServer.get_name() == "headless":
		push_error("本脚本需要 Nobi.RenderTest 隔离桌面真实渲染，不能 --headless")
		quit(2)
		return
	var user_dir := OS.get_user_data_dir().replace("\\", "/").to_lower()
	if not user_dir.contains("yard-view"):
		push_error("user:// 不在 yard-view 隔离 APPDATA 下，拒绝运行: " + user_dir)
		quit(3)
		return
	sheet.fill(Color("101826"))

	app = load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await process_frame
	await process_frame
	app.ui.show_page("")
	app.ui.hide()
	app.sim.minutes = 19.5 * 60.

	scenario_meta = build_scenarios()
	for si in scenario_meta.size():
		var s: Dictionary = scenario_meta[si]
		place_team(s)
		# 先跑几步基础画面与动画（warm-up 在起步点附近原地停步 2 帧，不计入移动段）
		for f in 2:
			step_one(Vector2.ZERO)
		var next_shot := 0
		for li in s["legs"].size():
			run_leg(s, s["legs"][li], si)
			while next_shot < s["moments"].size() and int(s["moments"][next_shot]["after_leg"]) == li:
				var m: Dictionary = s["moments"][next_shot]
				# 切机位仅改相机与雪粒分布，不再推进模拟，保证同组俯视/近景完全同一队形。
				await capture_shot(s, m, "top", si, next_shot)
				await capture_shot(s, m, "close", si, next_shot)
				next_shot += 1

	if sheet.save_png(OUT_DIR + "/" + tag + "__overview.png") != OK:
		fatal_errors.append("overview 保存失败")
	var ok_json := save_json()
	var expected_shots: int = scenario_meta.size() * 3 * 2
	print("Yard views tag=", tag, " shots=", records.size(), " expected=", expected_shots,
		" legs=", leg_reports.size(), " user_dir=", OS.get_user_data_dir())
	if not fatal_errors.is_empty() or not ok_json or records.size() != expected_shots:
		print("Yard view FAILED errors=", fatal_errors)
		quit(4)
		return
	print("Yard views saved tag=%s shots=%d" % [tag, records.size()])
	quit(0)
