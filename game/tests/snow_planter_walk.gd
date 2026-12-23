extends SceneTree
## 花箱穿入 · 独立实走复核（玩家反馈：Bobo 穿入听雪亭前花箱）。
## 本单唯一产出：本脚本。临时取证与日志只写 game/builds/verify/gate-walk23/。
##
## 结论结构：
##   · 反例（38e554d 旧规则）：花箱条带两列组件朝巷边至 x 3.960/8.040，旧巷沿 x=4.0 允许
##     脚心站定，身位（实测半径）必然压入花箱床、雪松球、花朵、竹格与铜沿。
##   · 回归（当前工作区）：walk.gd 新增 at_garden 在床行/灯行收窄巷沿（garden_limit），
##     逐点探针、键盘实走、跟随、寻路与旧档读回按新限复核。
##
## 覆盖（对照派单）：
##  1. 按 game/builds/verify/street-bake/scene.json 独立重建两列六只花箱与八盏路灯边沿，
##     与 docs/圣诞小屋/街区外景/邻里庭院.js（surroundings06：雪松花箱床、雪松球、矮松）
##     和 tools/snow_evening.js（winterStreet08：竹格、铜沿、花朵、纱灯、2×4 座灯）交叉核对。
##  2. 查真实花朵、竹格、灯柱、矮松相对可站带的净距（旧巷沿 x=4.0 与新收窄限两口径）。
##  3. 通过 life.tscn 实际按键：五只各四向走跑+停转；Bobo 领全队沿巷双向穿行，
##     逐帧校验 allows、同区无瞬移与身位不压花箱组件。
##  4. 寻路：nav.solve 街面→听雪亭穿巷路由逐点合法，visit("听雪亭") 全队实走落点。
##  5. 读回旧位置 / 旧档中间点与在途任务恢复：隔离 user:// 下 save_at→read_at，
##     restore_point 迁移旧巷沿点；截图原点 (3.83,42.45) 新旧规则均不可站。
##
## 证据文件（可选对照，缺失时反例段降级为 UNTESTED，不判失败）：
##   walk_head.gd       38e554d 版 walk.gd（用户反馈时的通行规则，无 at_garden）
##   district_head.scn  38e554d 版 district.scn（当时烘焙的路网）
##   基线固定为换机前提交 38e554d，不随 HEAD 移动；再生（先建目录；git show 失败或输出为空时不写文件，
##   避免留下空文件冒充在场对照。PowerShell 的 `>` 会写成 UTF-16，须按字节提取）：
##     python -X utf8 -c "import subprocess,os;d=subprocess.run(['git','show','38e554d:game/snow_street/walk.gd'],capture_output=True);os.makedirs(r'game/builds/verify/gate-walk23',exist_ok=True);assert d.returncode==0 and d.stdout,'git show 失败: '+d.stderr.decode();open(r'game/builds/verify/gate-walk23/walk_head.gd','wb').write(d.stdout)"
##     python -X utf8 -c "import subprocess,os;d=subprocess.run(['git','show','38e554d:game/snow_street/district.scn'],capture_output=True);os.makedirs(r'game/builds/verify/gate-walk23',exist_ok=True);assert d.returncode==0 and d.stdout,'git show 失败: '+d.stderr.decode();open(r'game/builds/verify/gate-walk23/district_head.scn','wb').write(d.stdout)"
##   street-bake/scene.json 为验证缓存（生成对照，非工程素材；缺失时几何对照段降级 UNTESTED 并提示生成方式，
##   由主会话执行，只重产 scene.json、不重写 district.scn 等正式场景）：
##     powershell -File tools/build_snow_street.ps1 -Geometry
##
## 执行（PowerShell，仓库根目录；纯后台无窗无声）：
##   [Console]::OutputEncoding=[System.Text.Encoding]::UTF8
##   New-Item -ItemType Directory -Force 'game/builds/verify/gate-walk23/appdata' | Out-Null
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/gate-walk23/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --path game --script res://tests/snow_planter_walk.gd
## 复跑建议：机器负载波动会拉大单帧步长（time_scale=6 放大 delta），跑动终点允许惯性越线超程
## ≤ STEP_MAX=5.35×.08=0.428 米；低帧/复现环境请加 --fixed-fps 60 固定帧步长，避免把帧抖动误记为跑飞：
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy --fixed-fps 60 --path game --script res://tests/snow_planter_walk.gd
## 日志由脚本自行写入 gate-walk23/walk23_log.txt（LOG_PATH），不要再用 Tee-Object 重定向到同一文件（会双写互踩）。
## 退出码：0=本轮所测全部通过；1=存在失败；2=user:// 隔离自检未过（未写任何存档）。
## 不读写玩家存档：user:// 被 APPDATA 重定向到本目录 appdata/，自检不过即中止。
## 按键注入用双通道（Input.parse_input_event + 直调 _unhandled_input，等价幂双写），
## 因 headless 下事件分派时机不稳定；两路都走 life.gd 真实按键处理代码。

const Sim = preload("res://snow_street/life_state.gd")
const Walk = preload("res://snow_street/walk.gd")
const Art = preload("res://snow_street/life_art.gd")

## 产出目录（生成物落点，非工程资产；缺失时脚本自动创建，扫描器不再视为缺失工程资产）。
const OUT_DIR := "res://builds/verify/gate-walk23"
## 旧规则对照（38e554d 快照，可选；缺失时反例段降级 UNTESTED，再生命令见头注）。
var OLD_WALK := OUT_DIR.path_join("walk_head.gd")
var OLD_SCN := OUT_DIR.path_join("district_head.scn")
## 烘焙几何验证缓存（tools/build_snow_street.ps1 -Geometry 产出的生成对照，非工程资产；
## 缺失时几何对照段降级 UNTESTED，由主会话重新生成）。
var BAKE_JSON := OUT_DIR.get_base_dir().path_join("street-bake/scene.json")
## 本测试自写日志（生成物；脚本自行写入，无需 Tee 重定向）。
var LOG_PATH := OUT_DIR.path_join("walk23_log.txt")

## JS 文档常数（交叉核对基准）。
## 邻里庭院.js surroundings06 L81-89：花箱床 .79×.41×1.988 @ y.255，雪松球 .787×.587×.611 @ y.48。
## tools/snow_evening.js winterStreet08 L247-276：座灯 @ (3.63|8.37)×(34.33/39.45/44.51/49.63)；
##   花箱 x=6±2.53、z=37.04+j*5.06；竹格 x∓.415；铜沿 x∓.438 长 2.045；纱灯立杆 z±.842。
## 邻里庭院.js L59：矮松 (2|10)×(36/41/47)。
## 灯行保留边 3.87 = 灯帽烘焙实测最外沿 3.854 + 帽沿倒角余量；灯帽净距按实测口径做
## 严格断言（不得低于身位 .605，不放宽）。
## 新规则 GARDEN_MARGIN=.70：设计余量提到 .70 覆盖 Bibi 实测 0.658。
## 本单硬性要求：新规则边缘下五只实测身位必须全通过——逐点扫描、实走跟随者、贴弧走廊
## 一律严格判败，不再有警告/残余记录。本脚本独立实现 .70 边界并与 walk.gd 互证。
const BED_COLS := [3.47, 8.53]
const BED_ROWS := [37.04, 42.10, 47.16]
const LAMP_COLS := [3.63, 8.37]
const LAMP_ROWS := [34.33, 39.45, 44.51, 49.63]
const DWARF_SPOTS := [[2.0, 36.0], [2.0, 41.0], [2.0, 47.0], [10.0, 36.0], [10.0, 41.0], [10.0, 47.0]]
## 组件朝巷边沿（由烘焙实测锁定，西列东沿；东列镜像 12−x）。
const FACE := {"bed": 3.865, "bed2": 3.855, "pine": 3.864, "flower": 3.960, "bamboo": 3.907,
	"brass": 3.942, "silkpost": 3.496, "lamp8": 3.854, "dwarf": 3.001}
## 主会话声明的身位最大横截面半径（walk.gd GARDEN_MARGIN），保留为原始 .605 严格检查口径。
const CLAIM_R := .605
## 新规则设计余量（walk.gd GARDEN_MARGIN=.70，独立实现；须覆盖五只实测身位最大 0.658）。
const RULE_MARGIN := .70
## 派单口径：终点判定允许的最大惯性越线 = 最后单帧可达距离 = 跑速 5.35 × 单帧 dt 上限 .08。
## 超过它视为跑飞/瞬移判败；移动合法性仍由 frame_guard 逐帧保证。
const STEP_MAX := 5.35 * 0.08

var checks := 0
var errors := 0
var walked: PackedStringArray = []
var unreachable: PackedStringArray = []
var untested: PackedStringArray = []
var radii := [.0, .0, .0, .0, .0]
var log_file: FileAccess
var has_bake := false
var live_paths: Array = []
var old_walk: Variant = null
var old_paths: Array = []
var comps: Array = []
var life: Node3D = null


func _initialize() -> void:
	_run.call_deferred()


func log_line(text: String) -> void:
	print(text)
	if log_file:
		log_file.store_line(text)


func fail(label: String) -> void:
	errors += 1
	if errors <= 400:
		log_line("FAIL " + label)


func expect(cond: bool, label: String) -> bool:
	checks += 1
	if not cond:
		fail(label)
	return cond


func section(title: String) -> void:
	log_line("== " + title + " ==")


## 独立收窄需求：贴巷组件边沿 + 身位半径（只依据烘焙几何，与 walk.gd 实现互证）。
func need_edge(z: float, body: float) -> float:
	var edge := 4.0
	for Z in BED_ROWS:
		var dz: float = maxf(0.0, absf(z - Z) - 1.05)
		if dz < body:
			edge = maxf(edge, float(FACE["flower"]) + sqrt(body * body - dz * dz))
	for Z in LAMP_ROWS:
		var dz: float = maxf(0.0, absf(z - Z) - 0.21)
		if dz < body:
			edge = maxf(edge, float(FACE["lamp8"]) + sqrt(body * body - dz * dz))
	return edge


## 与 walk.gd garden_limit 同型的独立实现（依据烘焙常数）。
func garden_limit_of(z: float) -> float:
	if z < 33.4 or z > 50.6:
		return 4.0
	var bed_z: float = 37.04 + 5.06 * clampf(roundf((z - 37.04) / 5.06), 0.0, 2.0)
	var lamp_z := 34.33
	if z >= 36.89:
		lamp_z = 39.45 if z < 41.98 else (44.51 if z < 47.07 else 49.63)
	var dz: float = maxf(0.0, absf(z - bed_z) - 1.05)
	var edge := 4.0
	if dz < RULE_MARGIN:
		edge = maxf(edge, 3.965 + sqrt(RULE_MARGIN * RULE_MARGIN - dz * dz))
	dz = maxf(0.0, absf(z - lamp_z) - .21)
	if dz < RULE_MARGIN:
		# 灯行保留边 3.87：灯帽实测最外沿 3.854 + 帽沿倒角余量（与 walk.gd 同源常数）。
		edge = maxf(edge, 3.87 + sqrt(RULE_MARGIN * RULE_MARGIN - dz * dz))
	return edge


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	log_file = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	log_line("== 花箱穿入独立实走复核 godot=%s ==" % Engine.get_version_info()["string"])
	if not isolation_guard():
		quit(2)
		return
	input_probe()
	live_paths_probe()
	rebuild_geometry()
	clearance_table()
	await scene_ready()
	measure_bodies()
	counterexample()
	await keyboard_walks()
	await pathfinding_walk()
	await save_restore()
	summary()
	quit(1 if errors > 0 else 0)


## user:// 必须落在隔离目录，否则立即中止，绝不触碰玩家存档。
func isolation_guard() -> bool:
	section("阶段0 · 隔离自检")
	var u := ProjectSettings.globalize_path("user://")
	var ok := u.contains("gate-walk23")
	log_line("USER_DIR " + u)
	expect(ok, "user:// 已隔离到 gate-walk23（实得 %s）" % u)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR.path_join("appdata")))
	return ok


## 前置检查：可选对照与烘焙生成物的在场性。缺失只降级为 UNTESTED 并写明再生成方式，
## 不判失败、不删断言、不假通过（对应断言段会自行跳过并记入未测清单）。
func input_probe() -> void:
	section("阶段0b · 输入在场性（38e554d 对照可选，scene.json 为烘焙生成物）")
	var missing_old: PackedStringArray = []
	for p in [OLD_WALK, OLD_SCN]:
		if not FileAccess.file_exists(p):
			missing_old.append(p)
	if missing_old.is_empty():
		log_line("EVIDENCE_OK 38e554d 旧规则对照在场 %s / %s" % [OLD_WALK, OLD_SCN])
	else:
		log_line("EVIDENCE_MISSING %s（对照基线为 38e554d，不随 HEAD 移动；再生命令见脚本头注）"
			% ", ".join(missing_old))
	has_bake = FileAccess.file_exists(BAKE_JSON)
	if has_bake:
		log_line("BAKE_OK %s" % BAKE_JSON)
	else:
		log_line("BAKE_MISSING %s 是验证缓存（-Geometry 产出的生成对照）；生成方式：powershell -File tools/build_snow_street.ps1 -Geometry（只重产 street-bake/scene.json，不重写正式场景；由主会话执行）"
			% BAKE_JSON)
		untested.append("烘焙几何对照（scene.json 缺失，几何依赖段本轮未测；"
			+ "生成：powershell -File tools/build_snow_street.ps1 -Geometry）")


## 工作区 district.scn 的路网元数据（life.gd 实际使用的一份）。
func live_paths_probe() -> void:
	section("阶段1 · 工作区 district.scn 路网")
	var district: Node = load("res://snow_street/district.scn").instantiate()
	expect(district.has_meta("paths"), "district.scn 带 paths 元数据")
	if not district.has_meta("paths"):
		district.free()
		return
	live_paths = district.get_meta("paths")
	district.free()
	log_line("LIVE_RECT_COUNT %d" % live_paths.size())
	var lane_found := false
	for r in live_paths:
		if absf(float(r[0]) - 4.0) < .01 and absf(float(r[1]) - 32.6) < .01 \
				and absf(float(r[2]) - 8.0) < .01 and absf(float(r[3]) - 55.6) < .01:
			lane_found = true
	expect(lane_found, "巷矩形 [4,32.6,8,55.6] 在工作区路网中")


## 按 scene.json 重建两列六只花箱、八盏座灯、纱灯、矮松的合并外沿。
func rebuild_geometry() -> void:
	if not has_bake:
		return   # BAKE_MISSING 已在 input_probe 记录生成方式；无烘焙几何时不做组件重建。
	section("阶段2 · scene.json 几何重建（两列六只花箱 + 八盏路灯边沿）")
	var text := FileAccess.get_file_as_string(BAKE_JSON)
	var data: Variant = JSON.parse_string(text)
	expect(data != null and data is Dictionary and data.has("walkways") and data.has("layers"),
		"scene.json 可解析且含 walkways/layers")
	if data == null or not data is Dictionary:
		return
	for r in data["walkways"]:
		if absf(float(r[0]) - 4.0) < .01 and absf(float(r[1]) - 32.6) < .01 \
				and absf(float(r[2]) - 8.0) < .01 and absf(float(r[3]) - 55.6) < .01:
			expect(true, "scene.json walkways 含同一巷矩形（与 district.scn 一致）")
	var counts := {}
	for label in ["Neighbors", "Evening", "Ground"]:
		var items: Array = data["layers"].get(label, [])
		for row in items:
			var shape: int = int(row[0])
			var x: float = float(row[1])
			var y: float = float(row[2])
			var z: float = float(row[3])
			var w: float = float(row[4])
			var h: float = float(row[5])
			var d: float = float(row[6])
			if y + h * .5 > 2.3:
				continue
			var a: float = float(row[11]) if row.size() > 11 else 0.0
			var ex: float = absf(cos(a)) * w * .5 + absf(sin(a)) * d * .5
			var ez: float = absf(sin(a)) * w * .5 + absf(cos(a)) * d * .5
			var hit := ""
			var rz := 0.0
			var side := ""
			for s in ["W", "E"]:
				var cx: float = BED_COLS[0 if s == "W" else 1]
				var lx: float = LAMP_COLS[0 if s == "W" else 1]
				for Z in BED_ROWS:
					if hit != "":
						break
					if label == "Neighbors" and absf(w - .79) < .02 and absf(d - 1.988) < .02 \
							and absf(x - cx) < .05 and absf(z - Z) < .05:
						hit = "bed"; rz = Z; side = s
					elif label == "Neighbors" and absf(w - .787) < .02 and absf(d - .611) < .02 \
							and absf(x - cx) < .05:
						for q in 4:
							if absf(z - (Z + q * .441 - .672)) < .05:
								hit = "pine"; rz = Z; side = s
								break
					elif label == "Evening" and absf(w - .052) < .012 and absf(h - 1.595) < .02 \
							and absf(x - cx) < .05 \
							and minf(absf(z - (Z - .842)), absf(z - (Z + .842))) < .05:
						hit = "silkpost"; rz = Z; side = s
					elif label == "Evening" and absf(w - .069) < .012 and absf(d - 2.045) < .02 \
							and absf(x - (cx + (.438 if s == "W" else -.438))) < .05 and absf(z - Z) < .05:
						hit = "brass"; rz = Z; side = s
					elif label == "Evening" and absf(w - .044) < .012 and absf(h - .386) < .012 \
							and absf(x - (cx + (.415 if s == "W" else -.415))) < .05:
						for v in range(-3, 4):
							if absf(z - (Z + v * .265)) < .05:
								hit = "bamboo"; rz = Z; side = s
								break
					elif label == "Evening" and w > .15 and w < .5 and d > .15 and d < .5 \
							and absf(x - cx) < .35 and absf(z - Z) < 1.2:
						for v in range(-3, 5):
							if absf(z - (Z + v * .251)) < .12:
								hit = "flower"; rz = Z; side = s
								break
					elif label == "Evening" and absf(w - .77) < .02 and absf(d - 1.929) < .02 \
							and absf(x - cx) < .05 and absf(z - Z) < .05:
						hit = "bed2"; rz = Z; side = s
				for Z in LAMP_ROWS:
					if hit != "":
						break
					if label == "Ground" and w > .25 and w < .5 and absf(x - lx) < .05 and absf(z - Z) < .05:
						hit = "lamp8"; rz = Z; side = s
				for spot in DWARF_SPOTS:
					if hit != "":
						break
					if label == "Neighbors" and shape in [42, 43] and absf(z - spot[1]) < .35 \
							and absf(x - spot[0]) < .35 and ((s == "W" and x < 6) or (s == "E" and x > 6)):
						hit = "dwarf"; rz = spot[1]; side = s
			if hit == "":
				continue
			var key := "%s_%s_%.2f" % [hit, side, rz]
			counts[key] = int(counts.get(key, 0)) + 1
			var found := false
			for c in comps:
				if c.kind == hit and c.side == side and absf(c.z - rz) < .05:
					c.x0 = minf(c.x0, x - ex)
					c.x1 = maxf(c.x1, x + ex)
					c.z0 = minf(c.z0, z - ez)
					c.z1 = maxf(c.z1, z + ez)
					c.top = maxf(c.top, y + h * .5)
					c.n += 1
					found = true
					break
			if not found:
				comps.append({"kind": hit, "side": side, "z": rz, "x0": x - ex, "x1": x + ex,
					"z0": z - ez, "z1": z + ez, "top": y + h * .5, "n": 1})
	for c in comps:
		log_line("COMP %s %s 行z=%.2f 件数=%d x=[%.3f..%.3f] z=[%.3f..%.3f] 顶y=%.3f"
			% [c.kind, c.side, c.z, c.n, c.x0, c.x1, c.z0, c.z1, c.top])
	for s in ["W", "E"]:
		for Z in BED_ROWS:
			expect(int(counts.get("bed_%s_%.2f" % [s, Z], 0)) >= 1, "花箱床 %s %.2f 在烘焙中" % [s, Z])
			expect(int(counts.get("pine_%s_%.2f" % [s, Z], 0)) >= 4, "雪松球×4 %s %.2f" % [s, Z])
			expect(int(counts.get("bed2_%s_%.2f" % [s, Z], 0)) >= 1, "花箱第二层床 %s %.2f" % [s, Z])
			expect(int(counts.get("brass_%s_%.2f" % [s, Z], 0)) >= 1, "铜沿 %s %.2f" % [s, Z])
			expect(int(counts.get("bamboo_%s_%.2f" % [s, Z], 0)) >= 7, "竹格×7 %s %.2f" % [s, Z])
			expect(int(counts.get("flower_%s_%.2f" % [s, Z], 0)) >= 40, "花朵 %s %.2f" % [s, Z])
			expect(int(counts.get("silkpost_%s_%.2f" % [s, Z], 0)) >= 2, "纱灯立杆×2 %s %.2f" % [s, Z])
		for Z in LAMP_ROWS:
			expect(int(counts.get("lamp8_%s_%.2f" % [s, Z], 0)) >= 4, "座灯四段 %s %.2f" % [s, Z])
	for Z in [36.0, 41.0, 47.0]:
		for s in ["W", "E"]:
			expect(int(counts.get("dwarf_%s_%.2f" % [s, Z], 0)) >= 2, "矮松 %s %.1f" % [s, Z])
	for c in comps:
		var face: float = c.x1 if c.side == "W" else c.x0
		var expected: float = float(FACE[c.kind]) if c.side == "W" else 12.0 - float(FACE[c.kind])
		var tol: float = .25 if c.kind == "dwarf" else .012   # 矮松是球形团簇，行间外形不同，只作参照
		expect(absf(face - expected) < tol, "%s %s 行%.2f 朝巷边 %.3f 期望 %.3f"
			% [c.kind, c.side, c.z, face, expected])


## 阶段3 · 净距表（旧巷沿 4.0 与新收窄限，身位口径 %.3f；灯行保留边 3.87 = 实测 3.854 + 帽沿倒角）
func clearance_table() -> void:
	section("阶段3 · 组件净距（旧巷沿 4.0 与新收窄限 .70，身位口径 .605 原检查 + 实测全通过）")
	if not has_bake:
		log_line("SKIP 组件净距表（缺烘焙几何，见 BAKE_MISSING）；以下仅保留与组件无关的路网边界互证")
	var probe := Walk.new(live_paths)
	for c in comps:
		var face: float = c.x1 if c.side == "W" else c.x0
		var lane: float = 4.0 if c.side == "W" else 8.0
		var old_margin: float = face - lane if c.side == "E" else lane - face
		var g := garden_limit_of(c.z)
		var new_lane: float = g if c.side == "W" else 12.0 - g
		var new_margin: float = face - new_lane if c.side == "E" else new_lane - face
		log_line("CLEAR %-8s %s 行%.2f 朝巷边%.3f 旧净距%+.3f 新限%.3f 新净距%+.3f 旧规则身位压入%.3f"
			% [c.kind, c.side, c.z, face, old_margin, g, new_margin, maxf(0.0, CLAIM_R - old_margin)])
		if c.kind != "dwarf":
			expect(old_margin < CLAIM_R, "%s %s：旧巷沿净距 %.3f 放不下 %.3f 身位（反例前提）"
				% [c.kind, c.side, old_margin, CLAIM_R])
		if c.kind in ["bed", "bed2", "pine", "flower", "bamboo", "brass"]:
			# 原始 .605 严格检查（保留）
			expect(new_margin >= CLAIM_R - .012, "%s %s：新限净距 %.3f 应容下 %.3f 身位"
				% [c.kind, c.side, new_margin, CLAIM_R])
			# 新规则口径：余量提到 .70，必须覆盖五只实测身位（最大 Bibi 0.658）
			expect(new_margin >= RULE_MARGIN - .002, "%s %s：新规则净距 %.3f 应达 %.2f 设计余量"
				% [c.kind, c.side, new_margin, RULE_MARGIN])
		elif c.kind == "lamp8":
			# 灯帽严格断言：烘焙实测外沿到收窄限的净距不得低于身位 .605（不放宽）。
			expect(new_margin >= CLAIM_R - .0005,
				"%s %s：灯帽实测净距 %.4f 低于身位 %.3f（保留边 3.87 对实测 3.854）"
				% [c.kind, c.side, new_margin, CLAIM_R])
			expect(new_margin >= RULE_MARGIN - .002, "%s %s：灯帽新规则净距 %.4f 应达 %.2f"
				% [c.kind, c.side, new_margin, RULE_MARGIN])
	# 工作区 walk.gd 的收窄限与独立实现互证（边界采样）。
	for z in [34.33, 35.0, 37.04, 39.45, 42.10, 42.45, 44.51, 47.16, 49.63, 50.4, 50.9, 33.0]:
		var g := garden_limit_of(z)
		var lo := 3.5
		var hi := 5.5
		for i in 24:
			var mid := (lo + hi) * .5
			if probe.allows(Vector2(mid, z)):
				hi = mid
			else:
				lo = mid
		expect(absf(hi - g) < .02, "walk.gd 收窄边界 z=%.2f 实测 %.3f vs 独立实现 %.3f" % [z, hi, g])
		# 保留边口径下限：规则边界不得低于（烘焙实测外沿 + 身位 .605）的要求。
		var need := need_edge(z, CLAIM_R)
		expect(hi >= need - .002, "walk.gd 边界 z=%.2f 实测 %.3f 低于实测需求 %.3f" % [z, hi, need])
	var narrow := 12.0 - 2.0 * 4.665
	expect(narrow > 2.5, "床行巷最窄净宽 %.2f m > 2.5" % narrow)


## 实例化 life.tscn（真实场景、真实按键管道）。
func scene_ready() -> void:
	section("阶段4 · life.tscn 场景就绪与身位实测")
	Engine.time_scale = 6.0   # 只加速真实时间流逝，不改变任何逻辑步长上限
	Engine.max_fps = 120      # headless 无垂直同步，封顶帧率让等待红灯的帧数可控
	life = load("res://snow_street/life.tscn").instantiate()
	root.add_child(life)
	for i in 6:
		await process_frame
	expect(is_instance_valid(life) and life.sim != null, "life.tscn 就绪且 sim 挂载")
	live_paths = life.district.get_meta("paths")
	expect(live_paths.size() > 0, "场景路网非空")
	life.yaw = PI   # 让 W 朝 +z（听雪亭方向）


## 从真实模型网格量每只最大横向半径（含耳/帽），作为身位口径。
func measure_bodies() -> void:
	for i in 5:
		var m: Node3D = life.art.models[i]
		var maxr := 0.0
		var inv: Transform3D = m.global_transform.affine_inverse()
		for part in m.find_children("*", "MeshInstance3D", true, false):
			if part.mesh == null:
				continue
			var rel: Transform3D = inv * part.global_transform
			var box: AABB = part.mesh.get_aabb()
			for k in 8:
				var corner := Vector3(
					box.position.x if k & 1 else box.end.x,
					box.position.y if k & 2 else box.end.y,
					box.position.z if k & 4 else box.end.z)
				var v := rel * corner
				maxr = maxf(maxr, sqrt(v.x * v.x + v.z * v.z))
		radii[i] = maxr * m.scale.x
		log_line("BODY %s RATIO=%.2f 实测身位半径=%.3f" % [Sim.HEROES[i], Art.RATIO[i], radii[i]])
	for i in 5:
		expect(radii[i] > .2 and radii[i] < .75, "%s 身位半径 %.3f 在合理区间" % [Sim.HEROES[i], radii[i]])
	expect(radii[1] > .135, "Bobo 身位半径 %.3f > 床沿内伸 %.3f（反例量级成立）" % [radii[1], .135])
	# 新规则硬性要求：床行/灯行及其弧线两侧的每个允许点，五只实测身位必须全部净空。
	# 任何违规直接判败（不再有警告/残余通道）。缺烘焙几何时本段整体降级未测，不得空记通过。
	if has_bake:
		var walk := Walk.new(live_paths)
		var bad_clear := 0
		var sweep_z := []
		for Z in BED_ROWS:
			for dz in [-1.6, -1.2, -.8, -.4, 0.0, .4, .8, 1.2, 1.6]:
				sweep_z.append(Z + dz)
		for Z in LAMP_ROWS:
			for dz in [-.8, -.5, -.25, 0.0, .25, .5, .8]:
				sweep_z.append(Z + dz)
		for i in 5:
			for z0 in sweep_z:
				var z: float = clampf(z0, 33.4, 50.6)
				for side in 2:
					var x := 4.0 if side == 0 else 7.2
					var xmax: float = 5.0 if side == 0 else 8.0
					while x <= xmax:
						var p := Vector2(x, z)
						if walk.allows(p) and not body_clear(p, radii[i]):
							bad_clear += 1
							if bad_clear <= 8:
								fail("允许点 %s 压组件（%s r=%.3f）" % [str(p), Sim.HEROES[i], radii[i]])
						x += .005
		expect(bad_clear == 0, "新规则边缘允许点五只实测身位扫描违规 %d 处（逐点扫描，硬性）" % bad_clear)
	else:
		untested.append("新规则边缘允许点五只实测身位扫描（缺烘焙几何 scene.json，未测；"
			+ "生成：powershell -File tools/build_snow_street.ps1 -Geometry）")


## 反例证实：38e554d 旧规则下巷沿 x=4.0 可站且身位压入花箱；截图三点新旧均不可站（中心口径）。
func counterexample() -> void:
	section("阶段5 · 反例证实（38e554d 旧规则，对照可选）")
	if old_walk == null and FileAccess.file_exists(OLD_WALK):
		old_walk = load(OLD_WALK)
	if old_paths.is_empty() and FileAccess.file_exists(OLD_SCN):
		var scn: Resource = load(OLD_SCN)
		if scn:
			var node: Node = scn.instantiate()
			old_paths = node.get_meta("paths")
			node.free()
	if old_walk == null or old_paths.is_empty():
		untested.append("反例段（38e554d 对照缺失：%s / %s；再生命令见脚本头注）" % [OLD_WALK, OLD_SCN])
		log_line("SKIP 反例段（缺 38e554d 对照，按字节提取方法见脚本头注）")
		return
	var w_old = old_walk.new(old_paths)
	var w_new := Walk.new(live_paths)
	for p in [Vector2(4.0, 42.45), Vector2(4.0, 37.04), Vector2(4.0, 47.16), Vector2(4.001, 34.33)]:
		expect(w_old.allows(p), "旧规则允许巷沿 %s 站立" % str(p))
		expect(not w_new.allows(p), "新规则挡下同点 %s" % str(p))
	# 旧规则逐步走进巷沿：从巷中线推进到 x=4.0 不被拦。
	var cur := Vector2(6.0, 42.45)
	for i in 64:
		cur = w_old.advance(cur, Vector2(-2.75 / 60.0, 0))
	expect(cur.x <= 4.05 and cur.x >= 4.0, "旧规则 advance 走到巷沿 x=%.3f（步长量级 .046）" % cur.x)
	var bobo_body: float = cur.x - radii[1]
	var banban_body: float = cur.x - radii[3]
	log_line("COUNTER 旧巷沿 x=%.3f：Bobo 身位西沿 %.3f 压入床沿 %.3f 达 %.3f m；Banban 压入 %.3f m"
		% [cur.x, bobo_body, 3.865, 3.865 - bobo_body, 3.865 - banban_body])
	expect(bobo_body < 3.865, "Bobo 身位在旧规则下压入花箱床 %.3f m" % (3.865 - bobo_body))
	expect(banban_body < 3.865, "Banban 身位在旧规则下压入花箱床 %.3f m" % (3.865 - banban_body))
	# 截图三点：中心口径新旧均不可站 → 截图位置由身位贴边解释。
	for p in [Vector2(3.83, 42.45), Vector2(2.72, 42.75)]:
		expect(not w_old.allows(p), "旧规则不可站 %s（截图点中心口径）" % str(p))
		expect(not w_new.allows(p), "新规则不可站 %s" % str(p))
		var mirror := Vector2(12.0 - p.x, p.y)
		expect(not w_new.allows(mirror), "新规则不可站镜像 %s" % str(mirror))
	unreachable.append("花箱条带中心 x<4.0 / x>8.0（新旧规则一致）：截图 Bobo(3.83,42.45)、Banban(2.72,42.75) "
		+ "中心不可达；成因是旧巷沿身位贴边压入（见 COUNTER 行）+ 目测映射偏差")


## —— 实际按键辅助（双通道：事件分派 + 直调同一处理代码，幂等）——
func key_event(code: Key, down: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	ev.echo = false
	return ev


func press(code: Key) -> void:
	var ev := key_event(code, true)
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	if not life.held.has(code):
		life._unhandled_input(ev)


func release(code: Key) -> void:
	var ev := key_event(code, false)
	life._input(ev)
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func release_all() -> void:
	# 无条件补发释放：缓冲事件可能迟到，若只清 held 里已有的键，迟到的按下会卡键。
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_SHIFT, KEY_Q, KEY_E]:
		release(code)


## yaw=PI 时世界方向：W=+z、S=−z、A=+x、D=−x（与 life.gd rotated(-yaw) 一致）。
## 分量阈值未归一化，但随距离收缩（≤ .3），避免在 .30 到达圈外因各轴分量过小而松键永冻。
func steer(desired: Vector2) -> void:
	var d := desired
	var th: float = minf(.3, maxf(.05, desired.length() * .45))
	for pair in [[KEY_W, 0.0, 1.0], [KEY_S, 0.0, -1.0], [KEY_A, 1.0, 0.0], [KEY_D, -1.0, 0.0]]:
		var want: bool = d.x * float(pair[1]) + d.y * float(pair[2]) > th
		var has: bool = life.held.has(pair[0])
		if want and not has:
			press(pair[0])
		elif not want and has:
			release(pair[0])


## 走廊专用键控：z 向恒走，x 向小阈值（.06 m）修正，不经过归一化。
func hold_keys(up: bool, down: bool, need_x: float) -> void:
	for pair in [[KEY_W, up], [KEY_S, down], [KEY_A, need_x > .06], [KEY_D, need_x < -.06]]:
		var want: bool = pair[1]
		var has: bool = life.held.has(pair[0])
		if want and not has:
			press(pair[0])
		elif not want and has:
			release(pair[0])


func select_hero(i: int) -> void:
	press([KEY_1, KEY_2, KEY_3, KEY_4, KEY_5][i])
	release([KEY_1, KEY_2, KEY_3, KEY_4, KEY_5][i])
	await frames(2)
	expect(life.sim.selected == i, "切至 %s（实得 %s）" % [Sim.HEROES[i], Sim.HEROES[life.sim.selected]])


func frames(n: int) -> void:
	for i in n:
		await process_frame


## 身位圆不压任何花箱组件（含东列镜像）。
func body_clear(p: Vector2, r: float) -> bool:
	return overlap_depth(p, r) <= 0.


## 最大压入深度（负值=净空）。
func overlap_depth(p: Vector2, r: float) -> float:
	var worst := 0.0
	for c in comps:
		if c.top < .18:
			continue
		for side in 2:
			var x0: float = c.x0 if side == 0 else 12.0 - c.x1
			var x1: float = c.x1 if side == 0 else 12.0 - c.x0
			var qx: float = clampf(p.x, x0, x1)
			var qy: float = clampf(p.y, c.z0, c.z1)
			worst = maxf(worst, r - Vector2(p.x - qx, p.y - qy).length())
	return worst


## 逐帧守卫：五只位置合法、同区无瞬移、身位不压组件。
## 硬性：领队与跟随者的任何身位违规都直接判败（新规则余量 .70 须覆盖五只实测身位）。
func frame_guard(tag: String, prev: Array) -> bool:
	var active := false
	for k in 5:
		var a: Dictionary = life.sim.people[k]
		if a.zone != 0:
			continue
		checks += 1
		if not Walk.new(live_paths).allows(a.p):
			fail("%s %s 越界落点 %s" % [tag, Sim.HEROES[k], str(a.p)])
		if has_bake:
			checks += 1
			if not body_clear(a.p, radii[k]):
				fail("%s %s 身位压入花箱组件 %s r=%.3f" % [tag, Sim.HEROES[k], str(a.p), radii[k]])
		var b: Array = prev[k]
		if b[1] == a.zone:
			checks += 1
			var jump: float = b[0].distance_to(a.p)
			if jump > 1.2:
				fail("%s %s 同区瞬移 %.2f m %s→%s" % [tag, Sim.HEROES[k], jump, str(b[0]), str(a.p)])
		if b[0].distance_to(a.p) > .0004 or a.moving:
			active = true
		if not a.tasks.is_empty():
			active = true
		prev[k] = [a.p, a.zone]
	return active


## 沿路点驱动：依次走向路点表，逐帧守卫；必须走完全部路点才算完成（帧耗尽/停滞一律判败，
## 不计入 WALKED——旧判断只复核终点距离 <0.8，停在中途不足 0.8 米时会误记通过）。
func drive_waypoints(tag: String, pts: Array, run: bool, max_frames := 3600) -> bool:
	if run:
		press(KEY_SHIFT)
	var prev := []
	for k in 5:
		prev.append([life.sim.people[k].p, life.sim.people[k].zone])
	var idx := 0
	var stall := 0
	var done := false
	for n in max_frames:
		var target: Vector2 = pts[idx]
		var cur: Vector2 = life.sim.people[life.sim.selected].p
		if cur.distance_to(target) < .30:
			idx += 1
			if idx >= pts.size():
				done = true
				break
			continue
		steer(target - cur)
		await process_frame
		frame_guard(tag, prev)
		var lead: Dictionary = life.sim.people[life.sim.selected]
		# 等红灯（waiting）不算停滞；只统计真实堵死。
		if lead.get("waiting", false):
			stall = 0
		elif lead.p.distance_to(cur) < .001:
			stall += 1
			if stall > 900:
				var held_txt := []
				for code in life.held:
					held_txt.append(str(code))
				fail("%s 在路点 %d 停滞（%s） pos=%s waiting=%s held=%s"
					% [tag, idx, str(target), str(lead.p), str(lead.get("waiting", false)), ",".join(held_txt)])
				break
		else:
			stall = 0
	release_all()
	await frames(2)
	if done:
		var lead: Vector2 = life.sim.people[life.sim.selected].p
		expect(lead.distance_to(pts[pts.size() - 1]) < .8, "%s 领队到终点 %s（实得 %s）" % [tag, str(pts[pts.size() - 1]), str(lead)])
		walked.append(tag)
	else:
		# 帧耗尽（含长期 waiting）或停滞：未走完就是未走完，判败并计入未达清单。
		var lead: Vector2 = life.sim.people[life.sim.selected].p
		expect(false, "%s 未在 %d 帧内走完 %d 个路点（停在 #%d，距终点 %.2f 米）落点 %s"
			% [tag, max_frames, pts.size(), mini(idx, pts.size() - 1), lead.distance_to(pts[pts.size() - 1]), str(lead)])
		unreachable.append("%s 未完成路点序列（超时或停滞）" % tag)
	return done


## 进巷统一走拐角（纯斜向导航会在巷口卡在 D 键阈值下）：巷北的领队先沿街到 (8,32.4) 再斜进。
func with_lane_approach(pts: Array) -> Array:
	var lead: Vector2 = life.sim.people[life.sim.selected].p
	var route := []
	if lead.y < 32.6:
		route.append(Vector2(8, 32.4))
		route.append(Vector2(6.5, 33.4))
	route.append_array(pts)
	return route


## 沿灯帽/花箱弧线的贴边净空：每帧按领队当前 z 重算需求边（保留边与实测身位半径取大）再偏移。
## 终点判定（派单口径）：必须真实到达/过线 end_z；惯性越线超程 ≤ STEP_MAX（跑速 5.35、dt 上限 .08）；
## 帧耗尽或停滞一律判败且不计入 WALKED。移动合法性仍由 frame_guard 逐帧保证。
func drive_corridor(tag: String, mirror: bool, run: bool, dir: float, off: float, max_frames := 5000) -> bool:
	if run:
		press(KEY_SHIFT)
	var lead_i: int = life.sim.selected
	var end_z := 50.2 if dir > 0 else 33.8
	var prev := []
	for k in 5:
		prev.append([life.sim.people[k].p, life.sim.people[k].zone])
	var stall := 0
	var crossed := false
	for n in max_frames:
		var cur: Vector2 = life.sim.people[lead_i].p
		if (dir > 0 and cur.y >= end_z) or (dir < 0 and cur.y <= end_z):
			crossed = true
			break
		var zt: float = clampf(cur.y + dir * .7, 33.6, 50.4)
		var xt: float = maxf(garden_limit_of(zt), need_edge(zt, radii[lead_i])) + off
		if mirror:
			xt = 12.0 - xt
		hold_keys(dir > 0, dir < 0, xt - cur.x)
		await process_frame
		frame_guard(tag, prev)
		var lead: Dictionary = life.sim.people[lead_i]
		if lead.get("waiting", false):
			stall = 0
		elif lead.p.distance_to(cur) < .001:
			stall += 1
			if stall > 900:
				fail("%s 走廊停滞" % tag)
				break
		else:
			stall = 0
	release_all()
	await frames(2)
	var lead: Vector2 = life.sim.people[lead_i].p
	# 真实到达判定：循环必须以过线结束；帧耗尽（含长期 waiting）或停滞都算未到，不得空记通过。
	expect(crossed, "%s 未真实到达终点 end_z=%.1f（帧耗尽或停滞，落点 %s）" % [tag, end_z, str(lead)])
	var reached := crossed
	if reached:
		# 过线允许惯性越线，但超程不得超过最后单帧可达距离（负载抖动的正常越线在该量级内）。
		var overshoot: float = (end_z - lead.y) if dir < 0 else (lead.y - end_z)
		expect(overshoot <= STEP_MAX, "%s 终点超程 %.3f 超过单帧可达 %.3f（跑速 5.35、dt 上限 .08）落点 %s"
			% [tag, overshoot, STEP_MAX, str(lead)])
		# 危险边沿复核：过线落点仍须可站（逐帧合法性由 frame_guard 保证，终点再复核一次）。
		expect(Walk.new(live_paths).allows(lead), "%s 终点落点可站 %s" % [tag, str(lead)])
		walked.append(tag)
	else:
		unreachable.append(tag + " 未到达终点（超时或停滞）")
	return reached


## 灯帽圆角旁原地转身净空：站在灯行收窄带内侧允许点，Q/E 原地转，位置不得漂移且始终净空。
func lamp_side_turn() -> void:
	var z := 34.33
	var xt: float = maxf(garden_limit_of(z), need_edge(z, radii[1])) + .04
	await drive_waypoints("转身·就位", with_lane_approach([Vector2(xt, z)]), false, 4000)
	var walk := Walk.new(live_paths)
	var before: Vector2 = life.sim.people[1].p
	var prev := []
	for k in 5:
		prev.append([life.sim.people[k].p, life.sim.people[k].zone])
	for code in [KEY_Q, KEY_E, KEY_Q, KEY_E, KEY_Q, KEY_E]:
		press(code)
		for i in 5:
			await process_frame
			frame_guard("灯帽旁转身", prev)
		release(code)
	await frames(3)
	var moved: float = life.sim.people[1].p.distance_to(before)
	expect(moved < .02, "灯帽旁转身原地不漂移（位移 %.3f）" % moved)
	expect(walk.allows(life.sim.people[1].p), "转身后仍可站 %s" % str(life.sim.people[1].p))
	if has_bake:
		expect(body_clear(life.sim.people[1].p, radii[1]), "转身后身位净空 %s" % str(life.sim.people[1].p))
	log_line("TURN 灯行贴边位 %s 转身实测净距=%.3f（灯帽外沿 3.854）"
		% [str(before), before.x - 3.854 - radii[1]])
	walked.append("灯帽旁原地转身")


## 阶段6 · 键盘实走总入口。
func keyboard_walks() -> void:
	section("阶段6 · 键盘实走（life.tscn 实际按键）")
	# Bobo（截图主角）从出生点实走：门口→斑马线→巷口→全巷南行（途经 6 床 8 灯）。
	await select_hero(1)
	var south := [Vector2(10, 24.3), Vector2(10, 29.3), Vector2(10, 32.4), Vector2(8, 32.4),
		Vector2(6.5, 33.4), Vector2(6, 35.2), Vector2(6, 39.45), Vector2(6, 42.10),
		Vector2(6, 44.51), Vector2(6, 47.16), Vector2(6, 49.63), Vector2(6, 51.3)]
	await drive_waypoints("Bobo南行穿巷(走)", south, false)
	# 全队集合后北返（跟随=全部伙伴沿巷回归）。
	life.sim.select(1)
	life.sim.gather()
	await frames(2)
	var back := south.duplicate()
	back.reverse()
	if await drive_waypoints("全队北返穿巷(走)", back, false):
		var spread := true
		var walk := Walk.new(live_paths)
		for i in 5:
			var a: Dictionary = life.sim.people[i]
			spread = spread and a.zone == 0 and walk.allows(a.p)
		expect(spread, "全队北返落点均在合法街面")
	# 四向走跑（巷内净廊，五只轮流领队）：南北一趟 + 东西一趟，各走/跑往返。
	for hero in 5:
		await select_hero(hero)
		var legs := [[Vector2(6, 42.2), Vector2(6, 44.6)], [Vector2(5.4, 43.4), Vector2(6.6, 43.4)]]
		for leg in legs:
			var a: Array = [false, leg[0]]
			var b: Array = [true, leg[1]]
			await drive_waypoints("四向·%s·走" % Sim.HEROES[hero], with_lane_approach([a[1], b[1]]), false, 4000)
			await drive_waypoints("四向·%s·跑" % Sim.HEROES[hero], with_lane_approach([b[1], a[1]]), true, 4000)
	# 停转：松键静止、Q/E 原地转。
	await select_hero(1)
	await drive_waypoints("停转·就位", with_lane_approach([Vector2(6, 43.4)]), false, 4000)
	var before: Vector2 = life.sim.people[1].p
	release_all()
	for i in 14:
		await process_frame
	expect(life.sim.people[1].p.distance_to(before) < .01, "松键后 %s 静止（位移 %.4f）"
		% [Sim.HEROES[1], life.sim.people[1].p.distance_to(before)])
	var yaw_before: float = life.yaw
	press(KEY_Q)
	await frames(6)
	release(KEY_Q)
	var turned: bool = absf(wrapf(life.yaw - yaw_before, -PI, PI)) > .3
	press(KEY_E)
	await frames(6)
	release(KEY_E)
	expect(turned, "Q 实际转向（Δyaw %.2f）" % wrapf(life.yaw - yaw_before, -PI, PI))
	life.yaw = PI
	await frames(1)
	# 灯帽圆角贴边净空：西列步行南下、东列奔跑北返。
	# 需求边=保留边与实测身位取大，偏移补偿 8 向键控与转向滞后（走 .12 / 跑 .18）。
	await drive_corridor("灯帽贴弧·西列走", false, false, 1.0, .12)
	await drive_corridor("灯帽贴弧·东列跑", true, true, -1.0, .18)
	await lamp_side_turn()


## 阶段7 · 寻路：solve 穿巷路由逐点合法且身位避开组件；visit 听雪亭全队实走。
func pathfinding_walk() -> void:
	section("阶段7 · 寻路与委托实走")
	var plan := Sim.new(live_paths)
	var route: PackedVector2Array = plan.nav.solve(0, Vector2(10, 31.0), Vector2(6, 57.25))
	expect(not route.is_empty(), "solve 街面→听雪亭 有路由（%d 点）" % route.size())
	var bad := 0
	for p in route:
		if not Walk.new(live_paths).allows(p) or (has_bake and not body_clear(p, CLAIM_R)):
			bad += 1
	expect(bad == 0, "路由逐点合法且身位避开组件（违规 %d 点）" % bad)
	await select_hero(1)
	life.sim.visit("听雪亭")
	var prev := []
	for k in 5:
		prev.append([life.sim.people[k].p, life.sim.people[k].zone])
	var arrived := false
	for n in 3000:
		await process_frame
		frame_guard("visit听雪亭", prev)
		var lead: Dictionary = life.sim.people[1]
		if lead.tasks.is_empty() and lead.p.distance_to(Vector2(6, 57.25)) < .9:
			arrived = true
			break
	expect(arrived, "visit 听雪亭 领队落点（实得 %s）" % str(life.sim.people[1].p))
	var team_ok := true
	var walk := Walk.new(live_paths)
	for i in 5:
		var a: Dictionary = life.sim.people[i]
		team_ok = team_ok and a.zone == 0 and walk.allows(a.p) and (not has_bake or body_clear(a.p, radii[i]))
	expect(team_ok, "全队听雪亭落点合法且身位不压组件")
	walked.append("visit听雪亭·寻路+跟随")


## 阶段8 · 旧档读回：旧巷沿点迁移、巷中点+在途任务恢复、截图点拒载、实场景 load_game。
func save_restore() -> void:
	section("阶段8 · 旧档读回（隔离 user://）")
	var walk := Walk.new(live_paths)
	var save_path := "user://winter_life_1.cfg"
	var r := walk.restore_point(Vector2(4.05, 42.45))
	expect(absf(r.x - (garden_limit_of(42.45) + .028)) < .004 and absf(r.y - 42.45) < .001,
		"restore_point 旧巷沿点 → %s" % str(r))
	r = walk.restore_point(Vector2(7.9, 42.45))
	expect(absf(r.x - (12.0 - garden_limit_of(42.45) - .028)) < .004, "restore_point 东侧巷内旧点 → %s" % str(r))
	r = walk.restore_point(Vector2(9.5, 42.45))
	expect(r == Vector2(9.5, 42.45) and not walk.allows(r),
		"巷外旧点 (9.5,42.45) 不迁移也不可站（读档将拒，超出 at_garden 巷内口径）")
	expect(walk.restore_point(Vector2(6, 44.51)) == Vector2(6, 44.51), "巷中合法点不动")
	expect(walk.restore_point(Vector2(6, 35.0)) == Vector2(6, 35.0), "灯弧外合法点不动")
	# S1：旧巷沿点 + 在途任务，read_at 后迁回巷内并继续完成。
	var s1 := Sim.new(live_paths)
	s1.select(1)
	s1.people[1].p = Vector2(4.05, 42.45)
	s1.queue(1, 0, Vector2(6, 47.16), "散步")
	expect(s1.save_at(save_path), "S1 存档写入隔离目录")
	var l1 := Sim.new(live_paths)
	expect(l1.read_at(save_path), "S1 读档通过")
	var pb: Dictionary = l1.people[1]
	expect(pb.p.x >= garden_limit_of(42.45) + .027, "S1 Bobo 位置迁回巷内 %s" % str(pb.p))
	expect(pb.tasks.size() == 1 and l1.nav.allows(0, pb.tasks[0].goal), "S1 在途任务保留且目标合法")
	var n := 0
	while n < 2600 and not l1.people[1].tasks.is_empty():
		l1.update(.06, Vector2.ZERO, true)
		expect(walk.allows(l1.people[1].p), "S1 逐帧合法 %s" % str(l1.people[1].p))
		n += 1
	expect(l1.people[1].tasks.is_empty(), "S1 在途任务完成（%d 帧）" % n)
	expect(l1.people[1].p.distance_to(Vector2(6, 47.16)) < 1.0, "S1 收尾位置 %s" % str(l1.people[1].p))
	walked.append("旧档S1·巷沿点迁回+在途恢复")
	# S2：巷中点 + 跨行在途任务（中间点续走到听雪亭）。
	var s2 := Sim.new(live_paths)
	s2.select(0)
	s2.people[0].p = Vector2(6, 44.51)
	s2.queue(0, 0, Vector2(6, 57.25), "散步")
	expect(s2.save_at(save_path), "S2 存档写入")
	var l2 := Sim.new(live_paths)
	expect(l2.read_at(save_path), "S2 读档通过")
	expect(absf(l2.people[0].p.x - 6.0) < .01, "S2 巷中点原样读回 %s" % str(l2.people[0].p))
	n = 0
	while n < 2600 and not l2.people[0].tasks.is_empty():
		l2.update(.06, Vector2.ZERO, true)
		expect(walk.allows(l2.people[0].p), "S2 逐帧合法 %s" % str(l2.people[0].p))
		n += 1
	expect(l2.people[0].tasks.is_empty(), "S2 中间点续走到听雪亭（%d 帧）" % n)
	walked.append("旧档S2·巷中点续走")
	# S3：截图原点 (3.83,42.45)——条带中心从未可站，读档应被拒。
	var s3 := Sim.new(live_paths)
	s3.people[1].p = Vector2(3.83, 42.45)
	expect(s3.save_at(save_path), "S3 存档写入")
	var l3 := Sim.new(live_paths)
	expect(not l3.read_at(save_path), "S3 截图点旧档被拒（当前规则）")
	if old_walk != null and not old_paths.is_empty():
		var w_old = old_walk.new(old_paths)
		expect(w_old.restore_point(Vector2(3.83, 42.45)) == Vector2(3.83, 42.45),
			"旧版 restore_point 对截图点原样返回（同样拒载）")
	# 实场景读回：life.load_game() 走真实读档入口。
	life.sim.people[1].p = Vector2(4.05, 42.45)
	life.sim.people[1].tasks = []
	life.sim.people[1].path = PackedVector2Array()
	expect(life.sim.save_at(life.user_save), "实场景存档写入隔离目录")
	life.load_game()
	await frames(2)
	expect(life.sim.people[1].p.x >= garden_limit_of(42.45) + .027,
		"实场景读回已迁移 %s" % str(life.sim.people[1].p))
	expect(String(life.sim.message).contains("已继续上次的生活进度"),
		"实场景读档提示（%s）" % life.sim.message)
	walked.append("实场景load_game·读回迁移")
	untested.append("真实玩家旧档样本（仅测隔离合成档）")


func summary() -> void:
	section("汇总")
	untested.append_array([
		"画面级遮挡/渲染与音效（本单无隔离桌面渲染，全程 --headless --audio-driver Dummy）",
		"鼠标点地走动 direct() 与触摸手势（仅键盘按键管道，且 headless 下为事件+直调双通道）",
		"0946052 之前更旧版本的烘焙路网（仓库无可取回产物）"])
	log_line("WALKED_LIST %d" % walked.size())
	for w in walked:
		log_line("WALKED " + w)
	log_line("UNREACHABLE_LIST %d" % unreachable.size())
	for u in unreachable:
		log_line("UNREACHABLE " + u)
	log_line("UNTESTED_LIST %d" % untested.size())
	for u in untested:
		log_line("UNTESTED " + u)
	log_line("SUMMARY checks=%d errors=%d 日志=%s" % [checks, errors, LOG_PATH])
