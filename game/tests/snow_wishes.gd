extends SceneTree
## 后院雪人长期玩法规则组件 snow_wishes.gd 的后台无头自测。
## 纯内存、不读写玩家存档、不联网、不开窗口、不播放声音。
## 运行示例（仓库根 PowerShell，APPDATA 与日志隔离到临时目录）：
##   $work="$env:TEMP\snow_wishes_iso"
##   New-Item -ItemType Directory -Force "$work" | Out-Null
##   $env:APPDATA="$work"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_wishes.log" --script res://tests/snow_wishes.gd

const Wishes := preload("res://snow_street/snow_wishes.gd")
const Purse := preload("res://snow_street/carrot_purse.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", msg)

func run() -> void:
	_test_reads_and_records()
	_test_wishes()
	_test_roll_stack_flow()
	_test_story_and_remake()
	_test_rewards_cap_and_progress()
	_test_bad_purse_and_graduation()
	_test_duplicate_cancel_and_stale()
	_test_bare_and_daily()
	_test_keepsake()
	_test_purse_object_integration()
	print("snow_wishes_check ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)

# ---------------------------------------------------------------------------
# 测试辅助
# ---------------------------------------------------------------------------

func _clone(value: Variant) -> Variant:
	if value is Dictionary or value is Array:
		return value.duplicate(true)
	return value

func _base_sim(graduated: bool = false, unlocked: bool = true, coins: int = 0, with_purse: bool = true) -> Dictionary:
	var done: Dictionary = {"keep": {"nested": [1, 2, 3]}}
	var days: Dictionary = {"tale": {"key": "end" if graduated else "quilt"}, "note": "keep"}
	if with_purse:
		days["purse"] = {"unlocked": unlocked, "coins": coins}
	return {"done": done, "days": days, "name": "sim"}

func _record(scarf: int, face: int, hat: int, memo: int, rounds_n: int) -> Dictionary:
	return {"v": Wishes.VERSION, "scarf": scarf, "face": face, "hat": hat, "memory": memo, "rounds": rounds_n}

func _valid_record(rounds_n: int, scarf: int = 0, face: int = 0, hat: int = 0, memo: int = -1) -> Dictionary:
	return _record(scarf, face, hat, memo, rounds_n)

func _sim_with(record: Variant, graduated: bool = true, unlocked: bool = true, coins: int = 0, with_purse: bool = true) -> Dictionary:
	var sim := _base_sim(graduated, unlocked, coins, with_purse)
	sim["done"]["yard_snow"] = _clone(record)
	return sim

func _purse_coins(sim: Dictionary) -> int:
	return int(sim["days"]["purse"]["coins"])

func _available_for(rounds_n: int) -> int:
	if rounds_n < 2:
		return 2
	if rounds_n < 5:
		return 3
	return 4

func _match_look(sim: Dictionary) -> Array:
	var target: Dictionary = Wishes.wish(sim)
	var available: int = Wishes.hats(sim)
	var scarf: int = int(target["scarf"])
	if scarf < 0:
		scarf = 1
	var face: int = int(target["face"])
	if face < 0:
		face = 2
	var hat: int = int(target["hat"])
	if hat < 0:
		hat = 1
		if hat >= available:
			hat = 0
	return [scarf, face, hat]

func _mismatch_look(sim: Dictionary) -> Array:
	var target: Dictionary = Wishes.wish(sim)
	var look: Array = _match_look(sim)
	var available: int = Wishes.hats(sim)
	if int(target["scarf"]) >= 0:
		look[0] = (int(look[0]) + 1) % 4
	elif int(target["face"]) >= 0:
		look[1] = (int(look[1]) + 1) % 3
	else:
		look[2] = (int(look[2]) + 1) % available
	return look

func _matches_look(sim: Dictionary, look: Array) -> bool:
	var target: Dictionary = Wishes.wish(sim)
	var keys := ["scarf", "face", "hat"]
	for i in 3:
		var need: int = int(target[keys[i]])
		if need >= 0 and need != int(look[i]):
			return false
	return true

func _wish_ok(wsh: Variant, expected_rounds: int, available: int) -> bool:
	if not wsh is Dictionary:
		return false
	var d: Dictionary = wsh
	if d.size() != 4 or not d.has_all(["who", "scarf", "face", "hat"]):
		return false
	for key in ["who", "scarf", "face", "hat"]:
		if typeof(d[key]) != TYPE_INT:
			return false
	var who: int = int(d["who"])
	var sc: int = int(d["scarf"])
	var fa: int = int(d["face"])
	var ha: int = int(d["hat"])
	if who != expected_rounds % 5:
		return false
	if sc < -1 or sc > 3:
		return false
	if fa < -1 or fa > 2:
		return false
	if ha < -1 or ha >= available:
		return false
	var required: int = 0
	if sc >= 0:
		required += 1
	if fa >= 0:
		required += 1
	if ha >= 0:
		required += 1
	if expected_rounds < 2:
		return required == 1
	return required == 2

func _run_full(sim: Dictionary, story: bool, g1: float, g2: float, look: Array, remake: bool = false) -> Dictionary:
	var w = Wishes.new()
	w.begin(sim, story, remake)
	if not remake:
		w.roll(g1)
		w.roll(g2)
		w.stack()
	return w.commit(sim, int(look[0]), int(look[1]), int(look[2]))

func _primed(sim: Dictionary, story: bool = false, remake: bool = false):
	var w = Wishes.new()
	w.begin(sim, story, remake)
	if not remake:
		w.roll(0.9)
		w.roll(0.9)
		w.stack()
	return w

func _check_result(result: Variant, ok: bool, matched: bool, coins: int, unlocked: int, label: String) -> void:
	var is_dict: bool = result is Dictionary
	check(is_dict, label + " 返回字典")
	if not is_dict:
		return
	var r: Dictionary = result
	check(r.size() == 4 and r.has_all(["ok", "matched", "coins", "unlocked"]), label + " 四字段齐全")
	check(typeof(r.get("ok")) == TYPE_BOOL, label + " ok 为 bool")
	check(typeof(r.get("matched")) == TYPE_BOOL, label + " matched 为 bool")
	check(typeof(r.get("coins")) == TYPE_INT, label + " coins 为 int")
	check(typeof(r.get("unlocked")) == TYPE_INT, label + " unlocked 为 int")
	check(bool(r.get("ok")) == ok, label + " ok==" + str(ok))
	check(bool(r.get("matched")) == matched, label + " matched==" + str(matched))
	check(int(r.get("coins")) == coins, label + " coins==" + str(coins) + " (got " + str(r.get("coins")) + ")")
	check(int(r.get("unlocked")) == unlocked, label + " unlocked==" + str(unlocked) + " (got " + str(r.get("unlocked")) + ")")

func _fail_result(result: Variant, label: String) -> void:
	_check_result(result, false, false, 0, -1, label)

func _check_record(sim: Dictionary, scarf: int, face: int, hat: int, memo: int, rounds_n: int, label: String, keepsake: Array = []) -> void:
	check(sim.has("done") and sim["done"] is Dictionary, label + " done 字典")
	if not sim.has("done") or not sim["done"] is Dictionary:
		return
	check(sim["done"].has("yard_snow"), label + " 写入 yard_snow")
	var rec: Variant = sim["done"].get("yard_snow")
	check(rec is Dictionary, label + " 记录为字典")
	if not rec is Dictionary:
		return
	var d: Dictionary = rec
	var fields := ["v", "scarf", "face", "hat", "memory", "rounds"]
	check(d.size() == fields.size() + (1 if not keepsake.is_empty() else 0) and d.has_all(fields),
			label + " 字段完整")
	if d.has_all(fields):
		check(int(d["v"]) == Wishes.VERSION, label + " 版本")
		check(int(d["scarf"]) == scarf, label + " 围巾")
		check(int(d["face"]) == face, label + " 表情")
		check(int(d["hat"]) == hat, label + " 帽子")
		check(int(d["memory"]) == memo, label + " memory")
		check(int(d["rounds"]) == rounds_n, label + " rounds")
	if not keepsake.is_empty():
		check(d.get("keepsake", []) == keepsake, label + " keepsake 一致 " + str(d.get("keepsake", [])))
	check(Wishes.current(sim) == [scarf, face, hat], label + " current 一致")
	check(Wishes.memory(sim) == memo, label + " memory 读取一致")
	check(Wishes.rounds(sim) == rounds_n, label + " rounds 读取一致")

# ---------------------------------------------------------------------------
# 只读查询、坏值防御
# ---------------------------------------------------------------------------

func _test_reads_and_records() -> void:
	var fresh := _base_sim(true, true, 7, true)
	var before_fresh := fresh.duplicate(true)
	check(Wishes.current(fresh).is_empty(), "未堆过 current=[]")
	check(Wishes.memory(fresh) == -1, "未堆过 memory=-1")
	check(Wishes.rounds(fresh) == 0, "未堆过 rounds=0")
	check(Wishes.hats(fresh) == 2, "初始可选帽子 2")
	var fw: Dictionary = Wishes.wish(fresh)
	check(_wish_ok(fw, 0, 2), "未堆过 wish 契约")
	check(fresh == before_fresh, "空档查询不改数据")

	var bad_sims: Array = [null, {}, {"days": {}}, {"done": null}, {"done": []}, {"done": "bad"}, {"done": 5}, [], 17, "sim"]
	for idx in bad_sims.size():
		var s: Variant = bad_sims[idx]
		var before_s: Variant = _clone(s)
		check(Wishes.current(s).is_empty(), "坏 sim[%d] current=[]" % idx)
		check(Wishes.memory(s) == -1, "坏 sim[%d] memory=-1" % idx)
		check(Wishes.rounds(s) == 0, "坏 sim[%d] rounds=0" % idx)
		check(Wishes.hats(s) == 2, "坏 sim[%d] hats=2" % idx)
		check(_wish_ok(Wishes.wish(s), 0, 2), "坏 sim[%d] wish 安全" % idx)
		if s is Dictionary:
			check(s == before_s, "坏 sim[%d] 只读不改" % idx)

	var valid_cases := [
		[_record(0, 0, 1, 0, 0), 0, 2],
		[_record(3, 2, 1, 3, 1), 1, 2],
		[_record(1, 1, 2, 2, 2), 2, 3],
		[_record(2, 0, 2, -1, 4), 4, 3],
		[_record(3, 2, 3, 0, 5), 5, 4],
		[_record(1, 2, 2, 1, 60), 60, 4],
	]
	for idx in valid_cases.size():
		var rec: Dictionary = valid_cases[idx][0]
		var expected_rounds: int = valid_cases[idx][1]
		var expected_hats: int = valid_cases[idx][2]
		var sim := _sim_with(rec, true, true, 12)
		var before_sim := sim.duplicate(true)
		check(Wishes.current(sim) == [int(rec["scarf"]), int(rec["face"]), int(rec["hat"])], "合法记录 current[%d]" % idx)
		check(Wishes.memory(sim) == int(rec["memory"]), "合法记录 memory[%d]" % idx)
		check(Wishes.rounds(sim) == expected_rounds, "合法记录 rounds[%d]" % idx)
		check(Wishes.hats(sim) == expected_hats, "合法记录 hats[%d]" % idx)
		check(_wish_ok(Wishes.wish(sim), expected_rounds, expected_hats), "合法记录 wish[%d]" % idx)
		check(sim == before_sim, "合法记录只读[%d]" % idx)

	# 返回的数组/字典可被调用方修改而不污染记录。
	var iso := _sim_with(_record(2, 1, 1, 3, 7), true, true, 0)
	var iso_before := iso.duplicate(true)
	var got := Wishes.current(iso)
	got[0] = 99
	got.append(99)
	check(Wishes.current(iso) == [2, 1, 1], "current 返回副本可改")
	var wd: Dictionary = Wishes.wish(iso)
	var wd_orig := wd.duplicate(true)
	wd["who"] = 88
	wd["scarf"] = 88
	check(Wishes.wish(iso) == wd_orig, "wish 返回副本可改且后续一致")
	check(iso == iso_before, "改返回副本不改档")

	# 坏记录整条拒绝、不覆盖、不暴露未解锁帽。
	var bad_records: Array = []
	bad_records.append(["字符串", "oops"])
	bad_records.append(["数组", [1, 2]])
	bad_records.append(["空值", null])
	bad_records.append(["整数", 9])
	var good := _record(1, 2, 2, 1, 2)
	for field in ["v", "scarf", "face", "hat", "memory", "rounds"]:
		var d: Dictionary = good.duplicate(true)
		d.erase(field)
		bad_records.append(["缺 " + field, d])
	var extra: Dictionary = good.duplicate(true)
	extra["extra"] = 1
	bad_records.append(["多余字段", extra])
	for v in [0, 2, "1", true, 1.0, null]:
		var d: Dictionary = good.duplicate(true)
		d["v"] = v
		bad_records.append(["坏版本 " + str(v), d])
	for field in ["scarf", "face", "hat", "memory", "rounds"]:
		for v in [1.0, "1", true, null]:
			var d: Dictionary = good.duplicate(true)
			d[field] = v
			bad_records.append(["坏类型 %s=%s" % [field, str(v)], d])
	for pair in [["scarf", -1], ["scarf", 4], ["face", -1], ["face", 3], ["hat", -1], ["hat", 4], ["memory", -2], ["memory", 4], ["rounds", -1]]:
		var d: Dictionary = good.duplicate(true)
		d[pair[0]] = pair[1]
		bad_records.append(["越界 %s=%s" % [pair[0], str(pair[1])], d])
	for pair in [[0, 2], [1, 2], [2, 3], [3, 3], [4, 3], [0, 3]]:
		bad_records.append(["未解锁帽 rounds=%d hat=%d" % [pair[0], pair[1]], _record(0, 0, pair[1], -1, pair[0])])
	for case in bad_records:
		var label: String = case[0]
		var rec_val: Variant = case[1]
		var sim := _base_sim(true, true, 25)
		sim["done"]["yard_snow"] = _clone(rec_val)
		var before_bad := sim.duplicate(true)
		check(Wishes.current(sim).is_empty(), "坏记录[" + label + "] current=[]")
		check(Wishes.memory(sim) == -1, "坏记录[" + label + "] memory=-1")
		check(Wishes.rounds(sim) == 0, "坏记录[" + label + "] rounds=0")
		check(Wishes.hats(sim) == 2, "坏记录[" + label + "] hats=2")
		check(_wish_ok(Wishes.wish(sim), 0, 2), "坏记录[" + label + "] wish 安全")
		check(sim == before_bad, "坏记录[" + label + "] 只读不改")

	# 坏记录中的大轮次不能借查询或开局暴露高编号帽子或被覆盖。
	var corrupt := _record(0, 0, 0, -1, 60)
	corrupt["scarf"] = 4
	var csim := _base_sim(true, true, 50)
	csim["done"]["yard_snow"] = corrupt.duplicate(true)
	var c_before := csim.duplicate(true)
	check(Wishes.current(csim).is_empty() and Wishes.rounds(csim) == 0 and Wishes.hats(csim) == 2 and Wishes.memory(csim) == -1, "坏记录不暴露 60 轮进度/帽子")
	var cw = Wishes.new()
	cw.begin(csim, true, false)
	check(not cw.roll(0.9), "坏记录不能主线开局")
	cw.begin(csim, false, true)
	_fail_result(cw.commit(csim, 0, 0, 0), "坏记录不能改装开局")
	check(csim == c_before, "坏记录开局不覆盖")

func _test_wishes() -> void:
	var whos: Dictionary = {}
	var looks: Dictionary = {}
	var early_masks: Dictionary = {}
	var double_masks: Dictionary = {}
	var chosen_scarves: Dictionary = {}
	var chosen_faces: Dictionary = {}
	var chosen_hats: Dictionary = {}
	var history: Dictionary = {}
	for r in 131:
		var available: int = _available_for(r)
		var sim := _sim_with(_valid_record(r, r % 4, r % 3, 0, r % 4), true, true, 0)
		var before := sim.duplicate(true)
		var w1: Dictionary = Wishes.wish(sim)
		var w2: Dictionary = Wishes.wish(sim)
		check(w1 == w2, "wish[%d] 重复调用确定" % r)
		check(_wish_ok(w1, r, available), "wish[%d] 契约与帽子可选" % r)
		check(sim == before, "wish[%d] 只读" % r)
		var who: int = int(w1["who"])
		var sc: int = int(w1["scarf"])
		var fa: int = int(w1["face"])
		var ha: int = int(w1["hat"])
		whos[who] = true
		var mask := ("1" if sc >= 0 else "0") + ("1" if fa >= 0 else "0") + ("1" if ha >= 0 else "0")
		if r < 2:
			early_masks[mask] = true
		else:
			double_masks[mask] = true
		looks["%d:%d:%d" % [sc, fa, ha]] = true
		if sc >= 0:
			chosen_scarves[sc] = true
		if fa >= 0:
			chosen_faces[fa] = true
		if ha >= 0:
			chosen_hats[ha] = true
		history[r] = w1
		if r - 60 >= 5:
			check(w1 == history[r - 60], "wish[%d] 与 60 轮前一致（循环）" % r)
		if r == 1:
			check(history[0] != history[1], "前两轮心愿有变化")
	check(whos.size() == 5, "wish 按序覆盖 5 位伙伴")
	check(looks.size() >= 12, "wish 随轮次产生多组装扮组合（%d）" % looks.size())
	check(double_masks.size() == 3 and double_masks.has("110") and double_masks.has("011") and double_masks.has("101"), "双要求轮三种配对都出现")
	check(early_masks.size() == 2, "前两轮单要求位不同")
	check(chosen_scarves.size() == 4, "wish 覆盖 4 种围巾")
	check(chosen_faces.size() == 3, "wish 覆盖 3 种表情")
	check(chosen_hats.size() == 4, "wish 解锁后覆盖 4 种帽子")

	# 同一轮次不受旧造型、余额、旧档副本影响：读档不会刷出另一道题。
	var sa := _sim_with(_valid_record(8, 0, 0, 0, 0), true, true, 0)
	var sb := _sim_with(_valid_record(8, 3, 2, 3, 3), true, true, 9999)
	check(Wishes.wish(sa) == Wishes.wish(sb), "wish 只由轮次决定，不随造型/余额/读档变化")
	check(Wishes.wish(sa.duplicate(true)) == Wishes.wish(sa), "读档副本同题")

# ---------------------------------------------------------------------------
# 滚球、叠球、越界与取消
# ---------------------------------------------------------------------------

func _test_roll_stack_flow() -> void:
	var pre = Wishes.new()
	check(pre is RefCounted, "组件为 RefCounted")
	check(not pre.roll(0.9), "未开局 roll 拒绝")
	check(not pre.stack(), "未开局 stack 拒绝")
	_fail_result(pre.commit({}, 0, 0, 0), "未开局 commit 拒绝")

	var sim := _base_sim(false, true, 3, true)
	var before := sim.duplicate(true)
	var w = Wishes.new()
	w.begin(sim, true, false)
	check(sim == before, "begin 不改 sim")
	check(not w.roll(-0.0001), "roll(-) 越界拒绝")
	check(not w.roll(1.0001), "roll(>1) 越界拒绝")
	check(not w.roll(NAN), "roll(NaN) 拒绝")
	check(not w.roll(INF), "roll(+Inf) 拒绝")
	check(not w.roll(-INF), "roll(-Inf) 拒绝")
	check(not w.stack(), "0 球不能叠")
	check(w.roll(0.0), "roll(0.0) 合法坏球")
	check(not w.stack(), "1 球不能叠")
	check(not w.roll(1.5), "1 球后越界仍拒绝且不计数")
	check(not w.roll(NAN), "1 球后 NaN 仍拒绝且不计数")
	check(w.roll(0.749999), "roll(0.749999) 合法坏球")
	check(not w.roll(0.9), "第 3 次 roll 拒绝")
	check(w.stack(), "两球后叠一次")
	check(not w.stack(), "同一局不能叠两次")
	check(not w.roll(0.9), "叠后 roll 拒绝")
	check(sim == before, "roll/stack 不改 sim")
	var wlook := _match_look(sim)
	var wm: bool = _matches_look(sim, wlook)
	var wres: Dictionary = w.commit(sim, int(wlook[0]), int(wlook[1]), int(wlook[2]))
	_check_result(wres, true, wm, 0, -1, "主线提交成功且零奖励")
	_check_record(sim, int(wlook[0]), int(wlook[1]), int(wlook[2]), int(wlook[0]), 0, "主线提交记录", [int(wlook[1]), int(wlook[2])])
	check(_purse_coins(sim) == 3, "主线提交不动钱包")
	var after := sim.duplicate(true)
	check(not w.roll(0.9), "提交后 roll 拒绝")
	check(not w.stack(), "提交后 stack 拒绝")
	_fail_result(w.commit(sim, int(wlook[0]), int(wlook[1]), int(wlook[2])), "提交后二次提交拒绝")
	check(sim == after, "提交后二次拒绝不改档")

	# 两球未叠不能提交。
	var unstacked := _base_sim(true, true, 10, true)
	var un_before := unstacked.duplicate(true)
	var uw = Wishes.new()
	uw.begin(unstacked, false, false)
	check(uw.roll(0.9) and uw.roll(0.9), "未叠提交测试两球合法")
	_fail_result(uw.commit(unstacked, 0, 2, 1), "两球未叠不能提交")
	check(unstacked == un_before, "未叠提交不改档")

	# 越界/非法装扮提交拒绝且不改档（含未解锁帽）。
	var invalid_looks: Array = [[-1, 0, 0], [4, 0, 0], [0, -1, 0], [0, 3, 0], [0, 0, -1], [0, 0, 2]]
	for idx in invalid_looks.size():
		var s := _base_sim(false, true, 5, true)
		s["done"]["yard_snow"] = _valid_record(0, 1, 1, 0, 1)
		var snap := s.duplicate(true)
		var look_inv: Array = invalid_looks[idx]
		var badw = _primed(s, false, false)
		_fail_result(badw.commit(s, int(look_inv[0]), int(look_inv[1]), int(look_inv[2])), "非法装扮拒绝[%d]" % idx)
		check(s == snap, "非法装扮不改档[%d]" % idx)

	# 帽子边界：1 轮未开 2 号帽，2 轮才可选 2 号帽。
	var edge := _base_sim(true, true, 5, true)
	edge["done"]["yard_snow"] = _valid_record(1, 1, 0, 1, 1)
	var edge_before := edge.duplicate(true)
	var ew = _primed(edge, false, false)
	_fail_result(ew.commit(edge, 0, 0, 2), "完成 1 轮仍不能选 2 号帽")
	check(edge == edge_before, "未解锁帽提交不改档")

# ---------------------------------------------------------------------------
# 主线 memory 与单纯改装
# ---------------------------------------------------------------------------

func _test_story_and_remake() -> void:
	# 主线首堆：未通关、造型不匹配也保存并写 memory，零奖励不推进。
	var sim := _base_sim(false, true, 5, true)
	var look1 := _mismatch_look(sim)
	var res1 := _run_full(sim, true, 0.9, 0.5, look1)
	_check_result(res1, true, false, 0, -1, "主线首堆未通关零奖励")
	_check_record(sim, int(look1[0]), int(look1[1]), int(look1[2]), int(look1[0]), 0, "主线首堆记录", [int(look1[1]), int(look1[2])])
	check(Wishes.memory(sim) == int(look1[0]), "主线首堆 memory=围巾")
	check(Wishes.rounds(sim) == 0 and _purse_coins(sim) == 5, "主线不推进任务/钱包")
	check(sim["done"]["keep"] == {"nested": [1, 2, 3]} and sim["days"]["note"] == "keep" and sim["name"] == "sim", "主线成功只写约定字段")

	# 通关后走主线仍零奖励、不推进、不覆盖已有 memory。
	var sim_g := _base_sim(true, true, 10, true)
	var look_g := _match_look(sim_g)
	var exp_g := _matches_look(sim_g, look_g)
	var res_g := _run_full(sim_g, true, 0.8, 0.2, look_g)
	_check_result(res_g, true, exp_g, 0, -1, "通关后主线仍零奖励")
	_check_record(sim_g, int(look_g[0]), int(look_g[1]), int(look_g[2]), int(look_g[0]), 0, "通关后主线记录", [int(look_g[1]), int(look_g[2])])
	check(Wishes.rounds(sim_g) == 0 and _purse_coins(sim_g) == 10, "通关后主线不推进/不入账")

	var first_mem := Wishes.memory(sim)
	var look2 := [((first_mem + 1) % 4), 1, 1]
	look2[1] = int(look2[1]) % 3
	var exp2 := _matches_look(sim, look2)
	var res2 := _run_full(sim, true, 0.9, 0.9, look2)
	_check_result(res2, true, exp2, 0, -1, "再次主线零奖励")
	_check_record(sim, int(look2[0]), int(look2[1]), int(look2[2]), first_mem, 0, "再次主线记录", [int(look1[1]), int(look1[2])])
	check(Wishes.memory(sim) == first_mem, "再次主线不覆盖 memory")

	# 通关后的旧档没有雪人记录：自由完整重堆可完成第 0 轮心愿但不写 memory。
	var old_save := _base_sim(true, true, 0, true)
	var old_look := _match_look(old_save)
	var old_exp := _matches_look(old_save, old_look)
	var old_res := _run_full(old_save, false, 0.9, 0.9, old_look)
	_check_result(old_res, true, old_exp, 4, -1, "通关旧档首轮自由重堆奖励")
	_check_record(old_save, int(old_look[0]), int(old_look[1]), int(old_look[2]), -1, 1, "通关旧档自由记录")
	check(Wishes.memory(old_save) == -1, "未走主线自由游玩不写 memory")
	check(Wishes.rounds(old_save) == 1 and _purse_coins(old_save) == 4, "通关旧档自由推进/入账")

	# 改造与自由游玩绝不覆盖已有 memory。
	var keep := _sim_with(_valid_record(0, 1, 0, 0, 2), true, true, 10)
	var lk := _match_look(keep)
	var lk_exp := _matches_look(keep, lk)
	var rk := _run_full(keep, false, 0.9, 0.9, lk)
	_check_result(rk, true, lk_exp, 4, -1, "自由重堆通关奖 4")
	check(Wishes.memory(keep) == 2 and Wishes.rounds(keep) == 1 and _purse_coins(keep) == 14, "自由重堆保留 memory 并推进")

	var rem_look := [3, 0, 1]
	var rem_exp := _matches_look(keep, rem_look)
	var rw = Wishes.new()
	rw.begin(keep, false, true)
	_check_result(rw.commit(keep, 3, 0, 1), true, rem_exp, 0, -1, "单纯改装零奖励")
	_check_record(keep, 3, 0, 1, 2, 1, "单纯改装保存记录")
	check(Wishes.rounds(keep) == 1 and _purse_coins(keep) == 14 and Wishes.memory(keep) == 2, "单纯改装不推进/不发币/不改 memory")
	_fail_result(rw.commit(keep, 0, 0, 0), "改装提交后二次提交拒绝")

	var restory_look := [3, 2, 1]
	var restory_exp := _matches_look(keep, restory_look)
	var rstory := _run_full(keep, true, 0.9, 0.9, restory_look)
	_check_result(rstory, true, restory_exp, 0, -1, "再走主线不覆盖 memory 且零奖励")
	_check_record(keep, 3, 2, 1, 2, 1, "再走主线记录")
	check(Wishes.memory(keep) == 2 and Wishes.rounds(keep) == 1 and _purse_coins(keep) == 14, "再走主线不改旧记忆/进度/钱包")

	# 无旧作不能单纯改装。
	var empty_sim := _base_sim(true, true, 20, true)
	var empty_before := empty_sim.duplicate(true)
	var wr0 = Wishes.new()
	wr0.begin(empty_sim, false, true)
	check(not wr0.roll(0.9), "无旧作改装不能 roll")
	check(not wr0.stack(), "无旧作改装不能 stack")
	_fail_result(wr0.commit(empty_sim, 0, 0, 0), "无旧作不能单纯改装")
	check(empty_sim == empty_before, "无旧作改装不留记录")

	# 有旧作时改装直接提交，无需滚叠；roll/stack/非法参数不收钱不改档。
	var rsim := _sim_with(_valid_record(0, 1, 2, 1, 3), true, true, 20)
	var rlook := _match_look(rsim)
	var rexp := _matches_look(rsim, rlook)
	var w1 = Wishes.new()
	w1.begin(rsim, false, true)
	check(not w1.roll(0.9), "单纯改装不允许 roll")
	check(not w1.stack(), "单纯改装不允许 stack")
	var rr: Dictionary = w1.commit(rsim, int(rlook[0]), int(rlook[1]), int(rlook[2]))
	_check_result(rr, true, rexp, 0, -1, "单纯改装直接提交成功")
	_check_record(rsim, int(rlook[0]), int(rlook[1]), int(rlook[2]), 3, 0, "单纯改装直接记录")
	check(_purse_coins(rsim) == 20, "单纯改装不动钱包")
	check(not w1.roll(0.9), "改装提交后 roll 拒绝")

	var ri := _sim_with(_valid_record(0, 1, 1, 1, 2), true, true, 30)
	var ri_snap := ri.duplicate(true)
	var wi = Wishes.new()
	wi.begin(ri, false, true)
	_fail_result(wi.commit(ri, 4, 0, 0), "改装非法围巾拒绝")
	check(ri == ri_snap, "改装非法围巾不改档")
	var wi2 = Wishes.new()
	wi2.begin(ri, false, true)
	_fail_result(wi2.commit(ri, 0, 0, 2), "改装不能选未解锁帽")
	check(ri == ri_snap, "改装未解锁帽不改档")
	var wrc = Wishes.new()
	wrc.begin(ri, false, true)
	wrc.cancel()
	_fail_result(wrc.commit(ri, 0, 0, 0), "改装取消后提交拒绝")
	check(ri == ri_snap, "改装取消保留原作")

	# 完成 4 轮时候选帽 3 顶，改装不能触发 5 轮解锁。
	var r4 := _sim_with(_valid_record(4, 1, 1, 2, -1), true, true, 100)
	var r4look := _match_look(r4)
	var r4exp := _matches_look(r4, r4look)
	var rr4 := _run_full(r4, false, 0.9, 0.9, r4look, true)
	_check_result(rr4, true, r4exp, 0, -1, "改装不推进也不解锁")
	check(Wishes.rounds(r4) == 4 and Wishes.hats(r4) == 3 and _purse_coins(r4) == 100, "改满轮次仍不触发解锁")
	_check_record(r4, int(r4look[0]), int(r4look[1]), int(r4look[2]), -1, 4, "改装阈值记录")

	# story 与 remake 不得同时为真；且新 begin 失败会关闭旧局。
	var both_sim := _sim_with(_valid_record(0, 1, 1, 1, 2), true, true, 10)
	var both_before := both_sim.duplicate(true)
	var wb = Wishes.new()
	wb.begin(both_sim, false, false)
	wb.roll(0.9)
	wb.roll(0.9)
	wb.stack()
	wb.begin(both_sim, true, true)
	_fail_result(wb.commit(both_sim, 0, 2, 1), "story 与 remake 同时为真拒绝并关闭旧局")
	check(both_sim == both_before, "story/remake 同时为真不改档")
	check(not wb.roll(0.9) and not wb.stack(), "同时为真后旧局动作均拒绝")
	var fresh_both := _base_sim(true, true, 0, true)
	var fb_before := fresh_both.duplicate(true)
	var wb2 = Wishes.new()
	wb2.begin(fresh_both, true, true)
	_fail_result(wb2.commit(fresh_both, 0, 2, 1), "新档直接 story/remake 同时为真拒绝")
	check(fresh_both == fb_before, "新档同时为真不留记录")

# ---------------------------------------------------------------------------
# 奖励、好球、溢出、推进、解锁
# ---------------------------------------------------------------------------

func _test_rewards_cap_and_progress() -> void:
	# 好球阈值：0.75 与 1.0 好球，0.749999/0.0 等坏球；1 或 0 个坏球都只拿基础 3。
	var roll_cases: Array = [[0.75, 0.75, 4], [1.0, 0.8, 4], [0.75, 0.749999, 3], [0.749999, 1.0, 3], [0.0, 0.5, 3], [0.0, 0.0, 3]]
	for idx in roll_cases.size():
		var g1: float = roll_cases[idx][0]
		var g2: float = roll_cases[idx][1]
		var exp_added: int = roll_cases[idx][2]
		var sim := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 10)
		var look := _match_look(sim)
		var expected_match := _matches_look(sim, look)
		var res := _run_full(sim, false, g1, g2, look)
		_check_result(res, true, expected_match, exp_added, -1, "好球判定[%d]" % idx)
		check(_purse_coins(sim) == 10 + exp_added, "好球入账[%d]" % idx)
		check(Wishes.rounds(sim) == 1, "好球推进[%d]" % idx)
		_check_record(sim, int(look[0]), int(look[1]), int(look[2]), 1, 1, "好球记录[%d]" % idx)

	# 不匹配：保存造型但不领钱、不推进、不换题。
	var usim := _sim_with(_valid_record(2, 0, 0, 0, 2), true, true, 30)
	var u_target := Wishes.wish(usim)
	var ulook := _mismatch_look(usim)
	check(not _matches_look(usim, ulook), "不匹配测试造型确实不匹配")
	var ures := _run_full(usim, false, 0.9, 0.9, ulook)
	_check_result(ures, true, false, 0, -1, "不匹配可保存但不领钱")
	check(_purse_coins(usim) == 30 and Wishes.rounds(usim) == 2, "不匹配不领钱不推进")
	check(Wishes.wish(usim) == u_target, "不匹配不换题")
	_check_record(usim, int(ulook[0]), int(ulook[1]), int(ulook[2]), 2, 2, "不匹配保存造型")

	# 未通关完整重堆：即使匹配也零奖励不推进。
	var nsim := _sim_with(_valid_record(0, 1, 0, 0, -1), false, true, 40)
	var nlook := _match_look(nsim)
	var nres := _run_full(nsim, false, 0.9, 0.9, nlook)
	_check_result(nres, true, true, 0, -1, "未通关完整重堆零奖励")
	check(_purse_coins(nsim) == 40 and Wishes.rounds(nsim) == 0, "未通关不入账不推进")
	_check_record(nsim, int(nlook[0]), int(nlook[1]), int(nlook[2]), -1, 0, "未通关仍保存造型")

	# 解锁阈值：完成 2 个心愿开 2 号帽，完成 5 个开 3 号帽，其余 -1。
	var threshold_cases: Array = [[0, -1, 2], [1, 2, 3], [2, -1, 3], [3, -1, 3], [4, 3, 4], [5, -1, 4]]
	for idx in threshold_cases.size():
		var r0: int = threshold_cases[idx][0]
		var exp_unlock: int = threshold_cases[idx][1]
		var exp_hats_after: int = threshold_cases[idx][2]
		var sim := _sim_with(_valid_record(r0, 1, 1, 0, 2), true, true, 0)
		var look := _match_look(sim)
		var res := _run_full(sim, false, 0.9, 0.9, look)
		_check_result(res, true, true, 4, exp_unlock, "解锁阈值[%d]" % r0)
		check(Wishes.rounds(sim) == r0 + 1, "阈值推进[%d]" % r0)
		check(Wishes.hats(sim) == exp_hats_after, "阈值后候选帽数[%d]" % r0)
		check(_purse_coins(sim) == 4, "阈值入账[%d]" % r0)
		_check_record(sim, int(look[0]), int(look[1]), int(look[2]), 2, r0 + 1, "阈值记录[%d]" % r0)
		check(_wish_ok(Wishes.wish(sim), r0 + 1, exp_hats_after), "阈值后 wish 不用未解锁帽[%d]" % r0)

	# 跨过旧版上限后仍足额结算，恰好填满 int64 也应成功。
	var cap_cases: Array = [
		[9997, 0.9, 4, 0, -1], [9998, 0.9, 4, 0, -1], [9998, 0.2, 3, 0, -1],
		[9999, 0.9, 4, 0, -1], [9999, 0.9, 4, 1, 2], [9999, 0.9, 4, 4, 3],
		[10050, 0.9, 4, 0, -1], [Purse.MAX_COINS - 4, 0.9, 4, 1, 2],
		[Purse.MAX_COINS - 3, 0.2, 3, 4, 3],
	]
	check(Purse.MAX_COINS == 9223372036854775807, "共用钱包上限")
	for idx in cap_cases.size():
		var start_coins: int = cap_cases[idx][0]
		var g2: float = cap_cases[idx][1]
		var reward: int = cap_cases[idx][2]
		var start_round: int = cap_cases[idx][3]
		var exp_unlock: int = cap_cases[idx][4]
		var sim := _sim_with(_valid_record(start_round, 1, 1, 0, 1), true, true, start_coins)
		var look := _match_look(sim)
		var res := _run_full(sim, false, 0.9, g2, look)
		check(reward == (4 if g2 >= 0.75 else 3), "边界用例奖励基数")
		_check_result(res, true, true, reward, exp_unlock, "足额结算[%d]" % idx)
		check(_purse_coins(sim) == start_coins + reward, "足额余额[%d]" % idx)
		check(Wishes.rounds(sim) == start_round + 1, "结算推进[%d]" % idx)
		check(Wishes.hats(sim) == _available_for(start_round + 1), "结算解锁帽数[%d]" % idx)
		_check_record(sim, int(look[0]), int(look[1]), int(look[2]), 1, start_round + 1, "结算记录[%d]" % idx)

	for edge in [[0, 0.9, 0], [3, 0.9, 1], [2, 0.2, 4]]:
		var start_round: int = edge[2]
		var sim := _sim_with(_valid_record(start_round, 1, 1, 0, 1), true, true, Purse.MAX_COINS - int(edge[0]))
		var before_overflow := sim.duplicate(true)
		var look := _match_look(sim)
		var res := _run_full(sim, false, 0.9, edge[1], look)
		_check_result(res, false, false, 0, -1, "溢出整笔拒绝")
		check(sim == before_overflow and Wishes.rounds(sim) == start_round and Wishes.hats(sim) == _available_for(start_round), "溢出不写造型、余额、轮次或解锁")

	_test_progress_loop()

func _test_progress_loop() -> void:
	# 连续 70 轮：验证心愿轮换、阈值解锁、入账、防二次提交、防取消后提交与旧局重放。
	var sim := _sim_with(_valid_record(0, 1, 1, 0, 2), true, true, 0)
	var expected_coins := 0
	for r in 70:
		check(Wishes.rounds(sim) == r, "循环起始轮 %d" % r)
		var available: int = Wishes.hats(sim)
		check(available == _available_for(r), "循环候选帽数 %d" % r)
		var target: Dictionary = Wishes.wish(sim)
		check(_wish_ok(target, r, available), "循环 wish 契约 %d" % r)
		var look := _match_look(sim)
		var sibling: Variant = null
		if r % 5 == 0:
			var sib = Wishes.new()
			sib.begin(sim, false, false)
			check(sib.roll(0.8) and sib.roll(0.8), "旧局准备双球 %d" % r)
			check(sib.stack(), "旧局准备叠球 %d" % r)
			sibling = sib
		var w = Wishes.new()
		w.begin(sim, false, false)
		var g2: float = 0.8 if r % 2 == 0 else 0.3
		check(w.roll(0.9), "循环 roll1 %d" % r)
		if r % 3 == 0:
			check(not w.roll(2.0), "循环越界 roll 不计数 %d" % r)
		check(w.roll(g2), "循环 roll2 %d" % r)
		check(w.stack(), "循环 stack %d" % r)
		var res: Dictionary = w.commit(sim, int(look[0]), int(look[1]), int(look[2]))
		var reward: int = 4 if g2 >= 0.75 else 3
		var added: int = reward
		expected_coins += added
		var exp_unlock: int = 2 if r + 1 == 2 else (3 if r + 1 == 5 else -1)
		_check_result(res, true, true, added, exp_unlock, "循环结算 %d" % r)
		check(_purse_coins(sim) == expected_coins, "循环余额 %d" % r)
		check(Wishes.rounds(sim) == r + 1, "循环推进 %d" % r)
		check(Wishes.current(sim) == look, "循环造型 %d" % r)
		check(Wishes.memory(sim) == 2, "循环保留 memory %d" % r)
		_check_record(sim, int(look[0]), int(look[1]), int(look[2]), 2, r + 1, "循环记录 %d" % r)
		var snap := sim.duplicate(true)
		_fail_result(w.commit(sim, int(look[0]), int(look[1]), int(look[2])), "循环同局二次提交拒绝 %d" % r)
		w.cancel()
		_fail_result(w.commit(sim, int(look[0]), int(look[1]), int(look[2])), "循环取消后提交拒绝 %d" % r)
		check(sim == snap, "循环拒绝不改档 %d" % r)
		if sibling != null:
			_fail_result(sibling.commit(sim, int(look[0]), int(look[1]), int(look[2])), "循环旧局重放拒绝 %d" % r)
			check(sim == snap, "循环旧局重放不改档 %d" % r)
	check(Wishes.rounds(sim) == 70, "循环完成 70 轮")
	check(Wishes.hats(sim) == 4, "循环结束候选帽 4")
	check(_purse_coins(sim) == expected_coins and expected_coins > 200, "循环累计萝卜币 %d" % expected_coins)

# ---------------------------------------------------------------------------
# 钱包/通关坏值与不发放条件
# ---------------------------------------------------------------------------

func _test_bad_purse_and_graduation() -> void:
	# 通关但钱包未解锁。
	var s := _sim_with(_valid_record(0, 1, 1, 0, 1), true, false, 10)
	var lk := _match_look(s)
	var res := _run_full(s, false, 0.9, 0.9, lk)
	_check_result(res, true, true, 0, -1, "钱包未解锁零奖励")
	check(_purse_coins(s) == 10 and Wishes.rounds(s) == 0, "钱包未解锁不推进/不改币")
	_check_record(s, int(lk[0]), int(lk[1]), int(lk[2]), 1, 0, "钱包未解锁仍保存")

	# 余额坏值越界：负数、非 int。
	for bad_case in [["负数", -5], ["整值浮点", 10050.0], ["浮点", 12.5], ["字符串", "12"], ["布尔", true], ["空值", null]]:
		var label: String = bad_case[0]
		var bad_val: Variant = bad_case[1]
		var sb := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 20)
		sb["days"]["purse"]["coins"] = bad_val
		var lb := _match_look(sb)
		var exp_b := _matches_look(sb, lb)
		var before_val: Variant = sb["days"]["purse"]["coins"]
		var rb := _run_full(sb, false, 0.9, 0.9, lb)
		_check_result(rb, true, exp_b, 0, -1, "坏余额零奖励[" + label + "]")
		check(sb["days"]["purse"]["coins"] == before_val, "坏余额不被改写[" + label + "]")
		check(Wishes.rounds(sb) == 0, "坏余额不推进[" + label + "]")
		_check_record(sb, int(lb[0]), int(lb[1]), int(lb[2]), 1, 0, "坏余额仍保存[" + label + "]")

	# unlocked 不是 bool 或为 false。
	for bad_unlock in [false, 1, "true", null, 0]:
		var su := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 20)
		su["days"]["purse"]["unlocked"] = bad_unlock
		var lu := _match_look(su)
		var exp_u := _matches_look(su, lu)
		var ru := _run_full(su, false, 0.9, 0.9, lu)
		_check_result(ru, true, exp_u, 0, -1, "坏 unlocked 零奖励[" + str(bad_unlock) + "]")
		check(su["days"]["purse"]["unlocked"] == bad_unlock, "坏 unlocked 不被改写[" + str(bad_unlock) + "]")
		check(_purse_coins(su) == 20 and Wishes.rounds(su) == 0, "坏 unlocked 不推进[" + str(bad_unlock) + "]")

	# 通关标记缺失/尚未到 end。
	for bad_key in ["walk", "quilt", "", null]:
		var sk := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 30)
		sk["days"]["tale"]["key"] = bad_key
		var lkk := _match_look(sk)
		var exp_k := _matches_look(sk, lkk)
		var rk := _run_full(sk, false, 0.9, 0.9, lkk)
		_check_result(rk, true, exp_k, 0, -1, "未通关标记零奖励[" + str(bad_key) + "]")
		check(_purse_coins(sk) == 30 and Wishes.rounds(sk) == 0, "未通关标记不推进[" + str(bad_key) + "]")
		_check_record(sk, int(lkk[0]), int(lkk[1]), int(lkk[2]), 1, 0, "未通关标记仍保存[" + str(bad_key) + "]")

	# 缺钱包/缺 days/坏 days/坏 tale。
	var nopurse := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 0, false)
	nopurse["done"]["yard_snow"] = _valid_record(0, 1, 1, 0, 1)
	var np_days_before: Variant = nopurse["days"].duplicate(true)
	var np_look := _match_look(nopurse)
	var np_res := _run_full(nopurse, false, 0.9, 0.9, np_look)
	_check_result(np_res, true, true, 0, -1, "缺钱包零奖励")
	check(nopurse["days"] == np_days_before and not nopurse["days"].has("purse"), "缺钱包不创建钱包")
	check(Wishes.rounds(nopurse) == 0, "缺钱包不推进")
	_check_record(nopurse, int(np_look[0]), int(np_look[1]), int(np_look[2]), 1, 0, "缺钱包仍保存")

	var nodays: Dictionary = {"done": {"keep": {"nested": [1, 2, 3]}, "yard_snow": _valid_record(0, 1, 1, 0, 1)}, "name": "sim"}
	var nd_look := _match_look(nodays)
	var nd_res := _run_full(nodays, false, 0.9, 0.9, nd_look)
	_check_result(nd_res, true, true, 0, -1, "缺 days 零奖励")
	check(not nodays.has("days") and Wishes.rounds(nodays) == 0, "缺 days 不推进且不新建 days")
	_check_record(nodays, int(nd_look[0]), int(nd_look[1]), int(nd_look[2]), 1, 0, "缺 days 仍保存")

	for bad_days in ["bad", null, 5]:
		var sd := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 15)
		sd["days"] = bad_days
		var ld := _match_look(sd)
		var exp_d := _matches_look(sd, ld)
		var rd := _run_full(sd, false, 0.9, 0.9, ld)
		_check_result(rd, true, exp_d, 0, -1, "坏 days 零奖励[" + str(bad_days) + "]")
		check(sd["days"] == bad_days and Wishes.rounds(sd) == 0, "坏 days 不改动不推进[" + str(bad_days) + "]")
		_check_record(sd, int(ld[0]), int(ld[1]), int(ld[2]), 1, 0, "坏 days 仍保存[" + str(bad_days) + "]")

	var st := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 15)
	st["days"]["tale"] = "bad"
	var st_look := _match_look(st)
	var st_exp := _matches_look(st, st_look)
	var st_res := _run_full(st, false, 0.9, 0.9, st_look)
	_check_result(st_res, true, st_exp, 0, -1, "坏 tale 零奖励")
	check(st["days"]["tale"] == "bad" and _purse_coins(st) == 15 and Wishes.rounds(st) == 0, "坏 tale 不改动不推进")
	_check_record(st, int(st_look[0]), int(st_look[1]), int(st_look[2]), 1, 0, "坏 tale 仍保存")

	var stm := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 15)
	stm["days"].erase("tale")
	var stm_look := _match_look(stm)
	var stm_res := _run_full(stm, false, 0.9, 0.9, stm_look)
	_check_result(stm_res, true, _matches_look(stm, stm_look), 0, -1, "缺 tale 零奖励")
	check(not stm["days"].has("tale") and _purse_coins(stm) == 15 and Wishes.rounds(stm) == 0, "缺 tale 不改动不推进")

# ---------------------------------------------------------------------------
# 防重、取消、旧局失效
# ---------------------------------------------------------------------------

func _stale_external(mutator: Callable, label: String) -> void:
	var sim := _sim_with(_valid_record(2, 0, 0, 0, 1), true, true, 25)
	var w = _primed(sim, false, false)
	mutator.call(sim)
	var snap := sim.duplicate(true)
	var look := _match_look(sim)
	_fail_result(w.commit(sim, int(look[0]), int(look[1]), int(look[2])), "会话中途外部改动失效：" + label)
	check(sim == snap, "会话失效不改外部新档：" + label)
	_fail_result(w.commit(sim, 0, 0, 0), "失效会话再次提交仍拒绝：" + label)
	check(sim == snap, "失效再次拒绝不改档：" + label)

func _test_duplicate_cancel_and_stale() -> void:
	# 取消保留原作，取消后任何提交/滚叠都拒绝。
	var sim := _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 10)
	var before := sim.duplicate(true)
	var w = _primed(sim, false, false)
	check(sim == before, "roll/stack 不改档")
	w.cancel()
	check(sim == before, "取消保留原作")
	check(not w.roll(0.9) and not w.stack(), "取消后 roll/stack 拒绝")
	var look := _match_look(sim)
	_fail_result(w.commit(sim, int(look[0]), int(look[1]), int(look[2])), "取消后提交拒绝")
	check(sim == before, "取消后提交不改档")
	w.cancel()
	check(sim == before, "重复取消安全")

	# 同局成功提交后二次提交/取消再提交都不得发奖。
	sim = _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 10)
	w = _primed(sim, false, false)
	look = _match_look(sim)
	var exp := _matches_look(sim, look)
	var res: Dictionary = w.commit(sim, int(look[0]), int(look[1]), int(look[2]))
	_check_result(res, true, exp, 4, -1, "首次提交通关后奖 4")
	var snap := sim.duplicate(true)
	_fail_result(w.commit(sim, int(look[0]), int(look[1]), int(look[2])), "提交后二次提交拒绝")
	check(sim == snap, "二次提交不改档")
	w.cancel()
	_fail_result(w.commit(sim, int(look[0]), int(look[1]), int(look[2])), "提交后取消再提交拒绝")
	check(sim == snap, "取消再提交不改档")
	check(not w.roll(0.9) and not w.stack(), "提交后 roll/stack 拒绝")

	# 同时开两局：A 结算后 B 失效；新开一局可正常结算下一轮。
	sim = _sim_with(_valid_record(2, 0, 0, 0, 1), true, true, 20)
	var la := _match_look(sim)
	var ga: float = 0.9 if int(la[0]) < 2 else 0.3
	var sa = Wishes.new()
	sa.begin(sim, false, false)
	check(sa.roll(ga) and sa.roll(0.9) and sa.stack(), "双开 A 完整两球叠球")
	var sb = Wishes.new()
	sb.begin(sim, false, false)
	check(sb.roll(0.9) and sb.roll(0.9) and sb.stack(), "双开 B 完整两球叠球")
	var exp_a: int = 4 if ga >= 0.75 else 3
	var ra: Dictionary = sa.commit(sim, int(la[0]), int(la[1]), int(la[2]))
	_check_result(ra, true, true, exp_a, -1, "双开 A 结算")
	var after_a := sim.duplicate(true)
	_fail_result(sb.commit(sim, int(la[0]), int(la[1]), int(la[2])), "双开 B 旧局失效拒绝")
	check(sim == after_a, "旧局 B 不改档")
	_fail_result(sb.commit(sim, int(la[0]), int(la[1]), int(la[2])), "失效旧局 B 再次提交拒绝")
	check(sim == after_a and _purse_coins(sim) == 20 + exp_a and Wishes.rounds(sim) == 3, "旧局 B 不发奖")
	var sc = _primed(sim)
	var lc := _match_look(sim)
	var ce := _matches_look(sim, lc)
	var rc: Dictionary = sc.commit(sim, int(lc[0]), int(lc[1]), int(lc[2]))
	_check_result(rc, true, ce, 4, -1, "新开一局结算下一轮")
	check(_purse_coins(sim) == 20 + exp_a + 4 and Wishes.rounds(sim) == 4, "新一轮正常入账推进")

	# A 不匹配保存改变旧档后，先前开的 B 也失效，不得借旧局发奖。
	sim = _sim_with(_valid_record(0, 1, 1, 0, 1), true, true, 15)
	sa = Wishes.new()
	sa.begin(sim, false, false)
	check(sa.roll(0.9) and sa.roll(0.9) and sa.stack(), "A 改写旧档前完整两球叠球")
	sb = Wishes.new()
	sb.begin(sim, false, false)
	check(sb.roll(0.9) and sb.roll(0.9) and sb.stack(), "B 改写旧档前完整两球叠球")
	var ulook := _mismatch_look(sim)
	var ura: Dictionary = sa.commit(sim, int(ulook[0]), int(ulook[1]), int(ulook[2]))
	_check_result(ura, true, false, 0, -1, "双开 A 不匹配保存")
	var after_u := sim.duplicate(true)
	var lb := _match_look(sim)
	_fail_result(sb.commit(sim, int(lb[0]), int(lb[1]), int(lb[2])), "A 改写旧档后 B 旧局失效")
	check(sim == after_u and _purse_coins(sim) == 15 and Wishes.rounds(sim) == 0, "B 旧局不覆盖不领奖")

	# 开局后外部改动记录、删记录、写坏记录、换 done：旧局全部失效且不覆盖。
	_stale_external(func(s): s["done"]["yard_snow"]["rounds"] = 3, "轮次推进")
	_stale_external(func(s): s["done"]["yard_snow"]["scarf"] = 3, "围巾外部改写")
	_stale_external(func(s): s["done"]["yard_snow"]["face"] = 2, "表情外部改写")
	_stale_external(func(s): s["done"]["yard_snow"]["hat"] = 1, "帽子外部改写")
	_stale_external(func(s): s["done"]["yard_snow"]["memory"] = 3, "memory 外部改写")
	_stale_external(func(s): s["done"]["yard_snow"]["extra"] = true, "记录多余字段")
	_stale_external(func(s): s["done"]["yard_snow"]["v"] = 2, "记录版本改写")
	_stale_external(func(s): s["done"].erase("yard_snow"), "记录被删除")
	_stale_external(func(s): s["done"] = {"keep": {"nested": [1, 2, 3]}}, "done 被替换")

# ---------------------------------------------------------------------------
# 真实 Purse 对象路径
# ---------------------------------------------------------------------------

func _test_purse_object_integration() -> void:
	var purse = Purse.new()
	purse.unlock()
	purse.coins = 9997
	var sim := _base_sim(true, false, 0, false)
	sim["days"]["purse"] = purse
	sim["done"]["yard_snow"] = _valid_record(1, 0, 0, 0, 1)
	var look := _match_look(sim)
	var exp := _matches_look(sim, look)
	var res := _run_full(sim, false, 0.9, 0.9, look)
	_check_result(res, true, exp, 4, 2, "真实 Purse 足额结算并解锁 2 号帽")
	check(purse.unlocked == true, "真实 Purse unlocked 保持")
	check(purse.coins == 10001, "真实 Purse 越过旧上限")
	check(Wishes.rounds(sim) == 2 and Wishes.hats(sim) == 3, "真实 Purse 推进并解锁候选帽")
	check(Wishes.current(sim) == look and Wishes.memory(sim) == 1, "真实 Purse 造型/memory 一致")
	check(sim["days"]["note"] == "keep" and sim["done"]["keep"] == {"nested": [1, 2, 3]}, "真实 Purse 档其他字段保留")

	var look2 := _match_look(sim)
	var exp2 := _matches_look(sim, look2)
	var res2 := _run_full(sim, false, 0.9, 0.9, look2)
	_check_result(res2, true, exp2, 4, -1, "真实 Purse 下一轮足额结算")
	check(purse.coins == 10005 and Wishes.rounds(sim) == 3, "真实 Purse 余额和轮次同步推进")
	check(Wishes.hats(sim) == 3, "真实 Purse 3 轮候选帽仍为 3")

	var locked = Purse.new()
	locked.coins = 15
	var sim_l := _base_sim(true, false, 0, false)
	sim_l["days"]["purse"] = locked
	sim_l["done"]["yard_snow"] = _valid_record(0, 1, 1, 0, 1)
	var ll := _match_look(sim_l)
	var lexp := _matches_look(sim_l, ll)
	var lres := _run_full(sim_l, false, 0.9, 0.9, ll)
	_check_result(lres, true, lexp, 0, -1, "真实 Purse 未 unlock 零奖励")
	check(locked.unlocked == false and locked.coins == 15 and Wishes.rounds(sim_l) == 0, "真实 Purse 未解锁不推进")
	_check_record(sim_l, int(ll[0]), int(ll[1]), int(ll[2]), 1, 0, "真实 Purse 未解锁仍保存")


func _test_bare_and_daily() -> void:
	# 裸头提交：无帽子要求的心愿可正常匹配发币，记录写 bare=true 且帽位固定 0。
	var sim := _sim_with(_valid_record(2, 1, 0, 1, 1), true, true, 0)
	var target := Wishes.wish(sim)
	check(int(target["scarf"]) == 2 and int(target["face"]) == 0 and int(target["hat"]) < 0,
			"第 2 轮心愿为围巾+表情 无帽子要求 " + str(target))
	var w := Wishes.new()
	w.begin(sim, false, false)
	w.roll(0.9)
	w.roll(0.9)
	w.stack()
	var res := w.commit(sim, 2, 0, 0, true)
	_check_result(res, true, true, 4, -1, "裸头匹配发币 4 枚")
	var rec: Dictionary = sim["done"]["yard_snow"]
	check(bool(rec.get("bare", false)) == true and int(rec["hat"]) == 0,
			"裸头记录写 bare=true 帽位 0 " + str(rec))
	check(Wishes.current(sim) == [2, 0, -1],
			"裸头作品读回帽位 -1 " + str(Wishes.current(sim)))
	check(Wishes.rounds(sim) == 3, "裸头匹配推进轮次")
	# 第 3 轮心愿含帽子要求，裸头不可能匹配：保存但不发币不换题。
	var target3 := Wishes.wish(sim)
	check(int(target3["hat"]) >= 0, "第 3 轮心愿含帽子要求 " + str(target3))
	var w3 := Wishes.new()
	w3.begin(sim, false, false)
	w3.roll(0.9)
	w3.roll(0.9)
	w3.stack()
	var res3 := w3.commit(sim, int(target3["face"]), int(target3["face"]), 0, true)
	_check_result(res3, true, false, 0, -1, "裸头遇帽子心愿只保存")
	check(Wishes.rounds(sim) == 3, "帽子心愿未匹配不推进")
	check(Wishes.current(sim) == [int(target3["face"]), int(target3["face"]), -1],
			"帽子心愿裸头仍保存新造型")
	# 裸头但帽位非 0：拒绝且会话仍在。
	var wbad := Wishes.new()
	wbad.begin(sim, false, false)
	wbad.roll(0.9)
	wbad.roll(0.9)
	wbad.stack()
	_fail_result(wbad.commit(sim, 0, 0, 2, true), "裸头帽位非 0 拒绝")
	var wretry := wbad.commit(sim, int(target3["face"]), int(target3["face"]), 0, true)
	_check_result(wretry, true, false, 0, -1, "裸头拒绝后原会话仍可正常提交")
	check(Wishes.rounds(sim) == 3, "拒绝后重提仍不匹配不推进")
	# bare=true 且 hat 非 0 的记录是坏档：只读不覆盖。
	var broken := _record(0, 0, 0, -1, 0)
	broken["bare"] = true
	broken["hat"] = 2
	var bsim := _base_sim(true, true, 5)
	bsim["done"]["yard_snow"] = _clone(broken)
	check(Wishes.current(bsim).is_empty() and Wishes.rounds(bsim) == 0, "坏 bare 记录按空档只读")
	var bw := Wishes.new()
	bw.begin(bsim, false, false)
	bw.roll(0.9)
	bw.roll(0.9)
	bw.stack()
	_fail_result(bw.commit(bsim, 0, 0, 0, true), "坏 bare 记录会话提交拒绝")
	check(bsim["done"]["yard_snow"] == broken, "坏 bare 记录不被覆盖")
	check(_purse_coins(bsim) == 5, "坏 bare 记录不发币")
	# daily 通关键同样视为毕业后可发币；未通关键零奖励。
	var dsim := _base_sim(false, true, 0)
	dsim["days"]["tale"] = {"key": "daily"}
	dsim["done"]["yard_snow"] = _valid_record(2, 0, 1, 0, -1)
	var dtarget := Wishes.wish(dsim)
	var dw := Wishes.new()
	dw.begin(dsim, false, false)
	dw.roll(0.9)
	dw.roll(0.9)
	dw.stack()
	var d_scarf := int(dtarget["scarf"]) if int(dtarget["scarf"]) >= 0 else 0
	var d_face := int(dtarget["face"]) if int(dtarget["face"]) >= 0 else 0
	var dres := dw.commit(dsim, d_scarf, d_face, 0)
	_check_result(dres, true, true, 4, -1, "daily 键裸头缺省提交发币")
	check(Wishes.rounds(dsim) == 3, "daily 键推进轮次")
	check(Wishes.current(dsim) == [d_scarf, d_face, 0], "daily 键作品读回帽位 0")
	var qsim := _base_sim(false, true, 0)
	qsim["done"]["yard_snow"] = _valid_record(2, 0, 1, 0, -1)
	var qtarget := Wishes.wish(qsim)
	var qw := Wishes.new()
	qw.begin(qsim, false, false)
	qw.roll(0.9)
	qw.roll(0.9)
	qw.stack()
	var qres := qw.commit(qsim, int(qtarget["scarf"]) if int(qtarget["scarf"]) >= 0 else 0,
			int(qtarget["face"]) if int(qtarget["face"]) >= 0 else 0, 0)
	_check_result(qres, true, true, 0, -1, "未通关匹配仍零奖励")
	check(Wishes.rounds(qsim) == 2, "未通关不推进")
	# 裸头旧档只换装：不发币、轮次不变、帽位保持 -1。
	var rsim := _sim_with(_valid_record(2, 0, 0, 0, 1), true, true, 3)
	rsim["done"]["yard_snow"]["bare"] = true
	var rw := Wishes.new()
	rw.begin(rsim, false, true)
	var rres := rw.commit(rsim, 3, 1, 0, true)
	_check_result(rres, true, false, 0, -1, "裸头只换装零奖励")
	check(Wishes.rounds(rsim) == 2, "只换装不推进")
	check(_purse_coins(rsim) == 3, "只换装不动钱包")
	check(Wishes.current(rsim) == [3, 1, -1], "裸头只换装读回 -1")
	check(bool(rsim["done"]["yard_snow"].get("bare", false)) == true, "只换装保持 bare")

func _test_keepsake() -> void:
	# memory_look：无主线、memory<0、旧档无 keepsake、有 keepsake、裸头 keepsake。
	check(Wishes.memory_look(_base_sim(true)) == [0, 0, 0], "无记录 memory_look 默认款")
	check(Wishes.memory_look(_sim_with(_valid_record(1, 2, 1, 0, -1))) == [0, 0, 0], "memory<0 默认款")
	check(Wishes.memory_look(_sim_with(_valid_record(1, 2, 1, 0, 2))) == [2, 0, 0], "旧档无 keepsake 用眯眼绒帽")
	var with_keep := _record(1, 2, 1, 2, 2)
	with_keep["keepsake"] = [2, 1]
	check(Wishes.memory_look(_sim_with(with_keep)) == [2, 2, 1], "keepsake 读回表情帽子")
	var bare_keep := _record(0, 0, 0, 3, 1)
	bare_keep["bare"] = true
	bare_keep["keepsake"] = [1, -1]
	check(Wishes.memory_look(_sim_with(bare_keep)) == [3, 1, -1], "裸头 keepsake 帽位 -1")
	# 坏 keepsake 整条拒绝，不覆盖坏值。
	var bad_size := _record(0, 0, 0, 2, 1)
	bad_size["keepsake"] = [1]
	check(Wishes.current(_sim_with(bad_size)).is_empty(), "keepsake 长度 1 整条拒绝")
	var bad_type := _record(0, 0, 0, 2, 1)
	bad_type["keepsake"] = "1,1"
	check(Wishes.current(_sim_with(bad_type)).is_empty(), "keepsake 非数组整条拒绝")
	var bad_face := _record(0, 0, 0, 2, 1)
	bad_face["keepsake"] = [3, 0]
	check(Wishes.current(_sim_with(bad_face)).is_empty(), "keepsake 表情越界整条拒绝")
	var bad_hat := _record(0, 0, 0, 2, 1)
	bad_hat["keepsake"] = [0, 2]
	check(Wishes.current(_sim_with(bad_hat)).is_empty(), "keepsake 帽子超出旧轮可选整条拒绝")
	var bad_memo := _record(0, 0, 0, -1, 0)
	bad_memo["keepsake"] = [0, 0]
	check(Wishes.current(_sim_with(bad_memo)).is_empty(), "无主线不得带 keepsake")
	var extra_key := _record(0, 0, 0, 2, 1)
	extra_key["keepsake"] = [0, 0]
	extra_key["junk"] = 1
	check(Wishes.current(_sim_with(extra_key)).is_empty(), "未知字段整条拒绝")
	var bad_snap := _sim_with(bad_hat)
	check(bad_snap["done"]["yard_snow"] == bad_hat, "坏 keepsake 原样保留")
	# 首个主线写入 keepsake；重走主线/重堆/只换装均不覆盖。
	var sim := _base_sim(false, true, 5, true)
	var look1 := _mismatch_look(sim)
	var res1 := _run_full(sim, true, 0.9, 0.5, look1)
	_check_result(res1, true, false, 0, -1, "keepsake 主线首堆")
	check(sim["done"]["yard_snow"].get("keepsake", []) == [int(look1[1]), int(look1[2])], "首堆 keepsake=表情帽子")
	check(Wishes.memory_look(sim) == [int(look1[0]), int(look1[1]), int(look1[2])], "memory_look 首晚留影")
	var look2 := [(int(look1[0]) + 1) % 4, (int(look1[1]) + 1) % 3, int(look1[2])]
	var res2 := _run_full(sim, true, 0.9, 0.9, look2)
	_check_result(res2, true, false, 0, -1, "重走主线提交")
	check(sim["done"]["yard_snow"].get("keepsake", []) == [int(look1[1]), int(look1[2])], "重走主线不覆盖 keepsake")
	check(Wishes.memory_look(sim) == [int(look1[0]), int(look1[1]), int(look1[2])], "重走主线 memory_look 不变")
	var w_remake = Wishes.new()
	w_remake.begin(sim, false, true)
	var rem_look := [(int(look2[0]) + 1) % 4, int(look2[1]), int(look2[2])]
	_check_result(w_remake.commit(sim, rem_look[0], rem_look[1], rem_look[2]), true, false, 0, -1, "改装提交")
	check(sim["done"]["yard_snow"].get("keepsake", []) == [int(look1[1]), int(look1[2])], "改装不覆盖 keepsake")
	check(Wishes.memory_look(sim) == [int(look1[0]), int(look1[1]), int(look1[2])], "改装后 memory_look 不变")
