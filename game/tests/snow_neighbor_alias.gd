extends SceneTree
## snow_neighbor_alias —— 雪镇六位街坊小名独立回归（只测不改产品）。
##
## 判据（玩家所见全部只用小名，旧物种键仍有效）：
## - 旧键→小名：栗色小熊/阿栗、赤狐/小枫、三花猫/花卷、大熊猫/阿竹、垂耳犬/布丁、花栗鼠/松果；
##   旧键仍可在账本、存档、委托进度、邀请和回礼中作为主键使用。
## - 真实界面：从 life.tscn 的按钮和 Label 逐屏采集文本，覆盖街坊来信、朋友页、
##   晚饭计划、待办、今天的小事、HUD 提示、回信与感谢；玩家可见文本不得出现旧物种键。
## - 买食材送货、接受/感谢/回信、邀请做客 HUD、旧档记录等流程全部走真实按钮与 game._process。
## - 做客实际可见模型：从 life_art.visitors 的 MultiMesh 缓冲读取 16 浮点/实例的
##   custom_data.a(=buf[i+15])，floor 64..69 对应物种 0..5，与 REGULARS[旧键] 一一核对；
##   不靠断言常量。并核对客人模型与同号街坊原型同种（含颜色一致）。
##
## 运行（仓库根目录 PowerShell，后台无头静音，APPDATA 与日志限 neighbor26）：
##   New-Item -ItemType Directory -Force 'game/builds/verify/neighbor26/appdata' | Out-Null
##   $env:APPDATA = (Resolve-Path 'game/builds/verify/neighbor26/appdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64_console.exe" --headless `
##     --audio-driver Dummy --path (Resolve-Path 'game').Path `
##     --script res://tests/snow_neighbor_alias.gd `
##     --log-file (Join-Path (Resolve-Path 'game/builds/verify/neighbor26').Path 'run.log') `
##     -- --free-life --isolated

const OUT := "res://builds/verify/neighbor26"
const Ledger := preload("res://snow_street/errands.gd")
const Winter := preload("res://snow_street/winter_neighbors.gd")
const Days := preload("res://snow_street/winter_days.gd")

const PAIRS := [
	["栗色小熊", "阿栗"],
	["赤狐", "小枫"],
	["三花猫", "花卷"],
	["大熊猫", "阿竹"],
	["垂耳犬", "布丁"],
	["花栗鼠", "松果"],
]
const OLD_KEYS := ["栗色小熊", "赤狐", "三花猫", "大熊猫", "垂耳犬", "花栗鼠"]
const NICKNAMES := ["阿栗", "小枫", "花卷", "阿竹", "布丁", "松果"]
const DISHES := {
	"栗色小熊": "胡萝卜浓汤", "赤狐": "热可可", "三花猫": "草莓牛奶",
	"大熊猫": "姜饼", "垂耳犬": "胡萝卜浓汤", "花栗鼠": "姜饼",
}

var game: Node
var ui: Node
var s: RefCounted
var checks := 0
var errors := 0
var lines: PackedStringArray = []
var phase := "init"
var save_tag := "%d_%d" % [OS.get_process_id(), int(Time.get_unix_time_from_system() * 1000000.0)]

func say(text: String) -> void:
	lines.append(text)
	print("OBS ", text)

func ck(ok: bool, label: String, detail: Variant = null) -> void:
	checks += 1
	if ok:
		return
	errors += 1
	var line := "FAIL [%s] %s%s" % [phase, label, (" | " + str(detail)) if detail != null else ""]
	lines.append(line)
	printerr(line)

func texts_in(node: Node) -> Array[String]:
	var out: Array[String] = []
	if node == null or not is_instance_valid(node):
		return out
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label or n is Button or n is Label3D:
			var t := ""
			if n is Button: t = (n as Button).text
			elif n is Label: t = (n as Label).text
			else: t = (n as Label3D).text
			if t != "": out.append(t)
		for c in n.get_children():
			stack.append(c)
	return out

func visible_texts(node: Node) -> Array[String]:
	return texts_in(node).filter(func(t): return t.strip_edges() != "")

func old_key_hits(texts: Array) -> Array[String]:
	var hits: Array[String] = []
	for t in texts:
		for old in OLD_KEYS:
			if old in String(t) and old not in hits:
				hits.append(old)
	return hits

func check_no_old(where: String, texts: Array, expect_nick: Array = []) -> void:
	var hits := old_key_hits(texts)
	ck(hits.is_empty(), "可见文本无旧物种键@" + where, hits)
	var joined := "\n".join(PackedStringArray(texts.map(func(t): return String(t))))
	for nick in expect_nick:
		ck(nick in joined, "可见文本含小名 %s@%s" % [nick, where])

func find_button(txt: String) -> Button:
	var buttons := ui.content.find_children("*", "Button", true, false) as Array[Node]
	if ui.page == "手帐":
		buttons.append_array(ui.index_page.find_children("*", "Button", true, false))
	for b in buttons:
		if b is Button and not (b as Button).is_queued_for_deletion() and txt in (b as Button).text:
			return b as Button
	return null

func tap(word: String) -> bool:
	var b := find_button(word)
	if b == null:
		ck(false, "缺少按钮 " + word, "page=%s section=%s" % [ui.page, ui.section_name])
		return false
	b.pressed.emit()
	return true

func key(which: int) -> void:
	var e := InputEventKey.new()
	e.keycode = which
	e.pressed = true
	game._unhandled_input(e)
	e.pressed = false
	game._input(e)

func hero(i: int) -> void:
	ui.show_page("")
	key(KEY_1 + i)

func frame(n := 1) -> void:
	for _i in n:
		game._process(0.05)

func finish(limit := 2600) -> void:
	for j in limit:
		s.update(0.1, Vector2.ZERO, j % 240 < 70)
		if s.people.all(func(a): return a.tasks.is_empty()):
			return
	ck(false, "等候队伍空闲超时", "phase=%s" % phase)

func scan_head(buf: PackedFloat32Array, count: int) -> Dictionary:
	var out := {"species": -1, "color": ""}
	for n in count:
		var i := 16 * n
		var tag := roundi(buf[i + 15])
		var fl := floori(tag)
		if fl < 64 or fl > 69:
			continue
		out["species"] = fl - 64
		out["color"] = Color(buf[i + 12], buf[i + 13], buf[i + 14]).to_html(false)
		break
	return out

func visible_head(node: Node) -> Dictionary:
	if node == null or not is_instance_valid(node):
		return {}
	for mmi in node.find_children("*", "MultiMeshInstance3D", true, false):
		if not mmi.visible or not mmi.is_visible_in_tree():
			continue
		if mmi.get_parent().name == &"Shade":
			continue
		var mm: MultiMesh = mmi.multimesh
		if mm == null or mm.instance_count <= 0:
			continue
		var rec := scan_head(mm.get_buffer(), mm.instance_count)
		if rec["species"] >= 0:
			return rec
	return {}

func check_guest_model(who: String, expected_index: int, where: String, visible: bool) -> void:
	var visitor: Node = game.art.visitors.get(who)
	ck(visitor != null and is_instance_valid(visitor) and (not visible or visitor.visible),
		"做客模型存在@" + where, who)
	if visitor == null or not is_instance_valid(visitor):
		return
	# 只扫描可见头部（客人和街坊原型都可能在远端或镜头外藏起部分子网格）
	var rec := visible_head(visitor)
	if rec.is_empty():
		rec = head_signature(visitor)
	var proto: Node = game.folk.get(int(Winter.REGULARS[who]))
	var pref := visible_head(proto)
	if pref.is_empty():
		pref = head_signature(proto)
	ck(int(rec.get("species", -1)) == expected_index, "做客模型原型匹配@" + where,
		"%s 期望物种=%d 实际=%s (REGULARS=%d)" % [who, expected_index, str(rec), int(Winter.REGULARS[who])])
	ck(not pref.is_empty() and pref["species"] == rec.get("species") and pref["color"] == rec.get("color"),
		"做客模型与街坊原型同种同色@" + where, "客人=%s 原型=%s" % [str(rec), str(pref)])

func head_signature(node: Node) -> Dictionary:
	if node == null or not is_instance_valid(node):
		return {}
	for mmi in node.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = mmi.multimesh
		if mm == null or mm.instance_count <= 0:
			continue
		var rec := scan_head(mm.get_buffer(), mm.instance_count)
		if rec["species"] >= 0:
			return rec
	return {}

func check_screen(where: String, expect_nick: Array = []) -> void:
	ui.render()
	var texts := visible_texts(ui)
	var hits := old_key_hits(texts)
	ck(hits.is_empty(), "当前 UI 无旧物种键@" + where, hits)
	var joined := "\n".join(texts)
	for nick in expect_nick:
		ck(nick in joined, "当前 UI 含小名 %s@%s" % [nick, where])
	say("UI@%s  page=%s section=%s  keys=%s" % [where, ui.page, ui.section_name, str(hits)])

func check_ledger_contract() -> void:
	phase = "ledger"
	ck(Ledger.NEIGHBORS == OLD_KEYS, "旧键表仍为六个物种键", str(Ledger.NEIGHBORS))
	ck(Ledger.NAMES.size() == 6 and Ledger.NAMES == {
		"栗色小熊": "阿栗", "赤狐": "小枫", "三花猫": "花卷",
		"大熊猫": "阿竹", "垂耳犬": "布丁", "花栗鼠": "松果",
	}, "六个旧键小名映射", str(Ledger.NAMES))
	ck(Winter.REGULARS.size() == 6 and Winter.REGULARS == {
		"栗色小熊": 0, "赤狐": 7, "三花猫": 8, "大熊猫": 9, "垂耳犬": 10, "花栗鼠": 17,
	}, "六个常客原型键", str(Winter.REGULARS))
	for i in 6:
		ck(Ledger.name_of(OLD_KEYS[i]) == NICKNAMES[i], "name_of " + OLD_KEYS[i])
		var sample: String = "帮" + OLD_KEYS[i] + "扫净亭前积雪"
		ck(Ledger.caption(sample) == "帮" + NICKNAMES[i] + "扫净亭前积雪", "caption " + OLD_KEYS[i])
	var all_labels: Array[String] = []
	for row in Ledger.TASKS:
		for job in row:
			all_labels.append(String(job["label"]))
			ck(String(job["who"]) in OLD_KEYS, "委托内部仍用旧键", String(job["who"]))
	check_no_old("TASKS 全部委托标题经 caption", all_labels.map(Ledger.caption), NICKNAMES)
	for who in Days.TASTES:
		ck(who in OLD_KEYS, "TASTES 旧键", who)
	for who in Days.REPLIES:
		ck(who in OLD_KEYS, "REPLIES 旧键", who)
		ck(not (who in Ledger.caption(Days.REPLIES[who])), "回信正文无旧键", Days.REPLIES[who])

func setup_save() -> void:
	game.user_save = "user://winter_neighbor_alias_%s.cfg" % save_tag
	# 旧档账本：用六个物种键记录历史、邀请和回礼；旧委托进度 token 仍有效。
	var data: Dictionary = s.days.save()
	data["ledger"]["history"] = {
		"栗色小熊": 1, "赤狐": 1, "三花猫": 1,
		"大熊猫": 1, "垂耳犬": 1, "花栗鼠": 1,
	}
	data["ledger"]["total"] = 6
	data["ledger"]["progress"] = [2, 2, 2]
	data["guest"] = "栗色小熊"
	data["treats"] = {"赤狐": 1}
	data["visits"] = 1
	data["last_moment"] = "赤狐把杯沿的可可胡子舔干净了。  公共包 +牛奶"
	ck(s.days.restore(data), "旧档物种键账本恢复成功", s.days.ledger.error)
	ck(s.days.ledger.history.size() == 6 and s.days.guest == "栗色小熊", "旧档主键与邀请不变")

func tap_job(label_part: String) -> bool:
	# 街坊来信页每封委托的按钮文字是 caption(job.label)，按标题子串点真实按钮
	for b in ui.content.find_children("*", "Button", true, false):
		if b is Button and label_part in (b as Button).text and not (b as Button).is_queued_for_deletion():
			(b as Button).pressed.emit()
			return true
	ck(false, "找不到委托按钮 " + label_part, str(visible_texts(ui.content)))
	return false

func run_job(label_part: String, expected_tok: String, old_key: String, nick: String, buy_first: bool) -> void:
	ui.open_mail("委托")
	ui.rebuild()
	check_no_old("街坊来信 " + nick, visible_texts(ui.content), [nick])
	ck(tap_job(label_part), "接下 " + nick + " 的委托")
	var tasks: Array = s.actor().tasks
	ck(tasks.size() >= 1 and String((tasks.back() as Dictionary)["item"]) == expected_tok,
		"委托仍用 token " + expected_tok, str(tasks.map(func(t): return t.item)))
	if buy_first:
		ck(tasks.size() >= 2 and String((tasks[0] as Dictionary)["item"]) != "",
			"买食材送货自动排程 " + nick, str(tasks.map(func(t): return t.item)))
	check_no_old("接单消息 " + nick, [s.message], [nick])
	ui.show_page("待办")
	ck(ui.page == "待办", "显式进入新版待办宽页")
	check_no_old("待办 " + nick, visible_texts(ui.content), [nick])
	ui.render()
	check_no_old("HUD 当前任务 " + nick, [ui.current.text], [nick])
	finish()
	ck(int(s.days.ledger.history.get(old_key, 0)) == 2, "结算仍记旧键 " + old_key,
		str(s.days.ledger.history))
	var note_text: String = s.book[0] if not s.book.is_empty() else ""
	check_no_old("感谢消息 " + nick, [s.message, note_text], [nick])
	ui.show_page("时光")
	ck(tap("小记"), "显式进入时光小记")
	ui.rebuild()
	ck(ui.daily.clock_tab == "小记", "时光小记页签生效")
	check_no_old("今天的小事 " + nick, visible_texts(ui.content), [nick])
	ui.show_page("")

func check_letters_and_todo() -> void:
	phase = "letters"
	ui.open_mail("委托")
	ck(ui.page == "手帐" and ui.section_name == "委托", "打开街坊来信")
	ui.rebuild()
	check_no_old("第一轮街坊来信", visible_texts(ui.content), ["花卷", "阿竹", "布丁"])
	# 旧档 progress=[2,2,2]，三个槽位各自独立轮换：
	# 第 2 轮：槽2 花卷(免费)、槽1 阿竹(买茶叶送货)、槽0 布丁(免费)
	# 第 3 轮：槽0 阿栗(免费)、槽1 小枫(买热可可送货)
	# 第 4 轮：槽1 松果(买苹果送货)
	hero(0)
	run_job("帮花卷布置灯笼广场", "slot2:2", "三花猫", "花卷", false)
	hero(1)
	run_job("给阿竹送茶叶", "slot1:2", "大熊猫", "阿竹", true)
	hero(2)
	run_job("帮布丁照看雪场入口", "slot0:2", "垂耳犬", "布丁", false)
	hero(3)
	run_job("帮阿栗扫净亭前积雪", "slot0:3", "栗色小熊", "阿栗", false)
	hero(4)
	run_job("给小枫送热可可", "slot1:3", "赤狐", "小枫", true)
	hero(0)
	run_job("给松果送苹果", "slot1:4", "花栗鼠", "松果", true)
	ck(s.days.ledger.history.size() == 6, "六位街坊都经真实委托结算", str(s.days.ledger.history))
	# 回信与朋友页：六位小名都出现，且可见文本不带旧物种键
	ui.open_mail("朋友")
	check_no_old("六位街坊回信", visible_texts(ui.content), NICKNAMES)
	ck(visible_texts(ui.content).any(func(t): return "帮忙 2 次" in t), "帮忙次数显示")
	ck(visible_texts(ui.content).any(func(t): return "招待 1 次" in t), "旧档招待次数显示")

func serve_guest(i: int) -> void:
	var old_key: String = OLD_KEYS[i]
	var nick: String = NICKNAMES[i]
	var dish: String = DISHES[old_key]
	var plan: Dictionary = s.days.supper_plan(s)
	ui.open_mail("朋友")
	check_no_old("朋友页 " + nick, visible_texts(ui.content), [nick])
	check_no_old("晚饭计划 " + nick, visible_texts(ui.content), [nick])
	ui.render()
	check_no_old("HUD 等客人 " + nick, [ui.current.text, ui.post.text + ui.compact.text], [nick])
	# 先按真实按钮备餐（含买食材），再走真实团聚流程
	while not plan.is_empty() and not plan.ready and plan.cook < 0:
		var action := "买齐再做" if plan.cost > 0 else "准备" + dish
		if dish == "热可可":
			action = "带回热可可" if plan.cost > 0 else "把热可可端上桌"
		var before_errors := errors
		tap(action)
		if errors > before_errors:
			say("备餐按钮未找到 plan=" + str(plan) + " buttons=" + str(visible_texts(ui.content)))
			break
		finish()
		plan = s.days.supper_plan(s)
	ck(bool(plan.get("ready", false)), "晚餐已就绪 " + nick, str(plan))
	ui.open_mail("朋友")
	ck(tap("一起开饭"), "点击一起开饭 " + nick)
	finish()
	# 真实 game._process 驱动集合结束与 reunion()
	for _k in 80:
		frame(1)
		if not s.meeting:
			break
	ck(not s.meeting, "集合结束 " + nick)
	ck(s.days.visiting == old_key, "做客旧键匹配 " + nick, s.days.visiting)
	check_guest_model(old_key, i, nick, true)
	check_no_old("团聚提示 " + nick, [str(s.days.last_moment), s.message], [nick])
	ui.open_mail("心愿")
	check_no_old("团聚后晚饭计划 " + nick, visible_texts(ui.content), [nick])
	ui.render()
	check_no_old("HUD 团聚时刻 " + nick, [ui.current.text], [nick])
	key(KEY_ESCAPE)
	# 存档读回：旧键照常恢复，界面仍显示小名
	game.save_game()
	game.load_game()
	ui.open_mail("朋友")
	check_no_old("读档后朋友页 " + nick, visible_texts(ui.content), [nick])
	key(KEY_ESCAPE)

func check_friends_and_guest() -> void:
	phase = "friends"
	var visits0: int = s.days.visits
	var treats0 := 0
	for who in s.days.treats:
		treats0 += int(s.days.treats[who])
	for i in 6:
		if i == 0:
			# setup_save 预置 guest=栗色小熊，朋友页对该街坊不显示邀请按钮，先取消邀请
			ui.open_mail("朋友")
			ck(tap("取消邀请"), "取消旧档预置邀请")
		ui.open_mail("朋友")
		ck(ui.section_name == "朋友", "朋友页打开", ui.section_name)
		ck(tap("邀请" + NICKNAMES[i]), "点击邀请" + NICKNAMES[i])
		ck(s.days.guest == OLD_KEYS[i], "邀请内部仍用旧键", s.days.guest)
		check_no_old("邀请成功提示", [s.message], [NICKNAMES[i]])
		serve_guest(i)
	var treat_count := 0
	for who in s.days.treats:
		ck(who in OLD_KEYS, "招待记录用旧键", who)
		treat_count += int(s.days.treats[who])
	ck(treat_count - treats0 == s.days.visits - visits0, "本轮招待次数与团聚次数一致",
		"treats+%d visits+%d" % [treat_count - treats0, s.days.visits - visits0])

func check_hud_status() -> void:
	phase = "hud"
	ui.show_page("")
	ui.expanded = true
	ui.rebuild()
	ui.render()
	check_no_old("展开菜单 HUD", visible_texts(ui), [])
	ui.expanded = false
	ui.rebuild()
	# 街坊感谢时出现在街景的可见模型也来自同一原型：先回街面，避免被室内墙挡住
	for person in s.people:
		person.zone = 0
		person.tasks.clear()
		person.p = s.people[0].p
	s.days.thanks[0] = {"name": "栗色小熊", "p": s.people[0].p, "end": s.time + 300.0}
	game._update_view()
	check_guest_model("栗色小熊", 0, "感谢街坊", false)
	s.days.thanks.clear()

func _flush(code: int) -> void:
	say("判定：checks=%d errors=%d → %s" % [checks, errors, "PASS" if errors == 0 else "FAIL"])
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT + "/neighbor_alias_report.log"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	quit(code)

func _initialize() -> void:
	var flags := OS.get_cmdline_user_args()
	var ud := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var base := ProjectSettings.globalize_path(OUT).replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not "--free-life" in flags or not "--isolated" in flags \
			or not ud.begins_with(base + "/"):
		printerr("拒绝非隔离运行：需 --headless --audio-driver Dummy -- --free-life --isolated 且 APPDATA 限 neighbor26")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	run.call_deferred()

func run() -> void:
	say("== snow_neighbor_alias start godot=%s pid=%d user=%s ==" % [
		Engine.get_version_info().get("string"), OS.get_process_id(), OS.get_user_data_dir()])
	game = load("res://snow_street/life.tscn").instantiate()
	if game == null:
		ck(false, "life.tscn 实例化失败")
		_flush(1)
		return
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	for _i in 12:
		await process_frame
	ui = game.ui
	s = game.sim
	ui.motion_off = true
	check_ledger_contract()
	setup_save()
	check_letters_and_todo()
	check_friends_and_guest()
	check_hud_status()
	_flush(1 if errors > 0 else 0)
