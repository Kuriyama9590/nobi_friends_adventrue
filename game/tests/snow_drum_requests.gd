extends SceneTree
## D3 双鼓新增两曲与点歌独立复核（GLM-5.3 Flash 测试岗，只测不改生产）。
## 覆盖：四版轮换不变、新曲谱面节拍、判定计分、奖券分档、合成缓存键与峰值、
## 键盘与触屏点歌、选曲台当日留曲/同日换歌/跨日过期、重玩与校准、多次结算不刷、
## 零券达成、首张票根与邀约各自曲名、次日接拍/延期/婉拒、旧票根、整档存读与坏档。
## 证据只写 game/builds/verify/glm-days/drum-*；必须 --headless --audio-driver Dummy
## 且用户目录隔离在 drum-* 下，否则退出码 2。

const Sim := preload("res://snow_street/life_state.gd")
const Songs := preload("res://snow_street/drum_repertoire.gd")
const Drum := preload("res://snow_street/drum_song.gd")
const DrumAudio := preload("res://snow_street/drum_audio.gd")
const Duet := preload("res://snow_street/duet_memory.gd")
const Life := preload("res://snow_street/life.tscn")

var mode := ""
var checks := 0
var failures := 0
var failures_log: Array = []
var key_count := 0
var mouse_count := 0
var touch_count := 0
var metrics := {}
var game: Node
var sim: Sim
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.get_slice("=", 1)
	if mode not in ["logic", "ui", "ui-touch"]:
		printerr("drum mode invalid: " + mode)
		quit(2)
		return
	var user := OS.get_user_data_dir().replace("\\", "/").to_lower()
	var root_dir := ProjectSettings.globalize_path("res://builds/verify/glm-days").replace("\\", "/").to_lower()
	var isolated := user.contains(root_dir + "/drum-") and DisplayServer.get_name() == "headless" \
			and AudioServer.get_driver_name() == "Dummy"
	if not isolated:
		printerr("drum isolation failed: user=%s display=%s audio=%s" % [
			OS.get_user_data_dir(), DisplayServer.get_name(), AudioServer.get_driver_name()])
		quit(2)
		return
	var started := Time.get_ticks_msec()
	report = {
		"mode": mode,
		"godot_user_dir": OS.get_user_data_dir(),
		"display": DisplayServer.get_name(),
		"audio_driver": AudioServer.get_driver_name(),
		"prod_files": prod_inputs(),
		"metrics": metrics,
		"failures_detail": failures_log,
	}
	if mode == "logic":
		await logic_suite()
	elif mode == "ui":
		await ui_suite()
	else:
		await ui_touch_suite()
	report["checks"] = checks
	report["failures"] = failures
	report["failures_detail"] = failures_log
	report["inputs"] = {"keys": key_count, "mouse": mouse_count, "touch": touch_count}
	report["elapsed_ms"] = Time.get_ticks_msec() - started
	var out := root_dir + "/drum-requests/" + mode + ".json"
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	print("DRUM_REQUESTS mode=%s checks=%d failures=%d keys=%d mouse=%d touch=%d report=%s" % [
		mode, checks, failures, key_count, mouse_count, touch_count, out])
	quit(1 if failures > 0 else 0)


func prod_inputs() -> Array:
	var names := ["drum_repertoire.gd", "drum_picker.gd", "drum_song.gd", "drum_audio.gd",
		"duet_memory.gd", "arcade.gd", "afterword.gd", "life_menu.gd", "life.gd"]
	var rows: Array = []
	for name: String in names:
		var path := "res://snow_street/" + name
		var info := FileAccess.open(path, FileAccess.READ)
		if info == null:
			rows.append({"file": name, "error": "missing"})
			continue
		var buf := info.get_buffer(info.get_length())
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(buf)
		rows.append({"file": name, "sha256": hash.finish().hex_encode(), "bytes": buf.size()})
	return rows


func check(ok: bool, label: String, data: Variant = null) -> bool:
	checks += 1
	if ok:
		return true
	failures += 1
	failures_log.append({"n": checks, "fail": label, "data": data})
	printerr("FAIL ", label, " ", data)
	return false


func frames(count: int = 2) -> void:
	for i in count:
		await process_frame


func fresh_sim() -> Sim:
	var district: Node = load("res://snow_street/district.scn").instantiate()
	var result: Sim = Sim.new(district.get_meta("paths"))
	district.free()
	return result


func unlock(stage: Sim) -> void:
	stage.days.tale.key = "end"
	stage.days.purse.unlock()
	stage.story_seen = true
	stage.story = 0.0
	stage.meeting = false


func pair_home(stage: Sim) -> void:
	for i in 5:
		stage.clear(i)
		var a: Dictionary = stage.people[i]
		if i == 3 or i == 4:
			a.zone = 1
			a.auto = true
			a.p = stage.position_for(1, Vector2(5.4, 6.1), i - 3)
	stage.select(3)


func invite_pending(stage: Sim, label: String) -> void:
	var guard := 0
	while stage.days.duet.state in ["waiting", "later"] and guard < 300:
		stage.days.duet.update(stage, 0.1)
		guard += 1
	check(stage.days.duet.state == "invited", label, stage.days.duet.state)


func mutate(base: Dictionary, edit: Callable) -> Dictionary:
	var copy: Dictionary = base.duplicate(true)
	edit.call(copy)
	return copy


func stream_peak(stream: AudioStreamWAV) -> float:
	var data := stream.data
	var peak := 0
	var i := 0
	while i + 1 < data.size():
		var v := absi(data.decode_s16(i))
		if v > peak:
			peak = v
		i += 2
	return float(peak) / 32767.0


func diary_has(fragment: String) -> bool:
	var found := false
	for key: int in sim.days.diary.pages:
		for line: Dictionary in sim.days.diary.pages[key]["lines"]:
			if fragment in String(line["detail"]):
				found = true
	return found


## ───────────────────────── logic 模式 ─────────────────────────

func logic_suite() -> void:
	logic_library()
	logic_rotation()
	logic_notes()
	logic_judge()
	logic_tickets()
	logic_cache()
	logic_duet_flows()
	logic_save_matrix()


func logic_library() -> void:
	check(Songs.valid(Songs.SNOW) and Songs.valid(Songs.KITCHEN) and Songs.valid(Songs.RIVER)
			and not Songs.valid(3), "曲号仅三首有效")
	check(Songs.TITLES == ["雪夜合奏", "木勺和锅盖", "河边的脚印"], "曲名表", Songs.TITLES)
	check(Songs.title(Songs.KITCHEN) == "木勺和锅盖" and Songs.title(Songs.RIVER) == "河边的脚印"
			and Songs.title(9) == "雪夜合奏", "无效曲号标题回落雪夜")
	check(Songs.bars(Songs.KITCHEN).size() == 16 and Songs.bars(Songs.RIVER).size() == 16
			and Songs.bars(Songs.SNOW).is_empty(), "新曲 16 小节谱、雪夜走旧轮换")
	check(Songs.difficulty(true) == "只敲鼓心" and Songs.difficulty(false) == "鼓心和鼓边", "难度文案")


func logic_rotation() -> void:
	Drum._variant_cursor = 0
	for i in 4:
		var song := Drum.new()
		song.start(1, false)
		check(song.song_id == Songs.SNOW and song._variant == i,
				"雪夜第 %d 次开演按四版轮换" % (i + 1), {"variant": song._variant})
	check(Drum._variant_cursor == 0, "四版轮换回绕")
	var before: int = Drum._variant_cursor
	for piece: int in [Songs.KITCHEN, Songs.RIVER, Songs.KITCHEN]:
		var song := Drum.new()
		song.start(0, false, piece)
		check(song.song_id == piece and song._variant == 0, "点播新曲 variant 恒 0")
	check(Drum._variant_cursor == before, "点播不推进雪夜轮换")
	var fallback := Drum.new()
	fallback.start(1, false, 7)
	check(fallback.song_id == Songs.SNOW, "无效曲号回落雪夜合奏")


func logic_notes() -> void:
	var kitchen := Drum.new()
	kitchen.start(1, false, Songs.KITCHEN)
	var lane0: Array = kitchen.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 0 and not bool(n.cpu))
	var lane1: Array = kitchen.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 1)
	check(not lane0.is_empty() and not lane1.is_empty(), "厨房曲两条鼓轨都有音")
	check(absf(float(lane0[0].t) - 4.8) < 0.001, "一鼓首音在领奏 4.8 秒", {"t": lane0[0].t})
	check(absf(float(lane1[0].t) - 14.4) < 0.001, "二鼓首音在回应段 14.4 秒", {"t": lane1[0].t})
	var river := Drum.new()
	river.start(1, false, Songs.RIVER)
	var bar3: Array = river.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 0 and not bool(n.cpu) and float(n.t) > 4.7 and float(n.t) < 7.0)
	var ts: Array = bar3.map(func(n: Dictionary) -> float: return snappedf(float(n.t), 0.001))
	var ts_ok := bar3.size() == 3
	for k in bar3.size():
		if absf(float(bar3[k].t) - (4.8 + 0.9 * k)) > 0.0011:
			ts_ok = false
	check(ts_ok, "河畔三连八分音步点", {"ts": ts})
	var in_range := true
	for n: Dictionary in kitchen.notes:
		if float(n.t) < 0.0 or float(n.t) >= DrumAudio.DURATION:
			in_range = false
	check(in_range, "厨房曲全部音落在 40 秒内")
	var easy := Drum.new()
	easy.start(1, true, Songs.KITCHEN)
	var easy_notes: Array = easy.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 0 and not bool(n.cpu))
	var easy_rim := false
	var easy_odd := false
	for n: Dictionary in easy_notes:
		if bool(n.rim):
			easy_rim = true
		if absf(snappedf(float(n.t), 0.3) - float(n.t)) > 0.0011:
			easy_odd = true
	check(not easy_rim and not easy_odd, "轻松谱只有八分位鼓心", {"rim": easy_rim, "odd": easy_odd})
	var has_sixteenth := false
	for n: Dictionary in lane0:
		if absf(snappedf(float(n.t), 0.3) - float(n.t)) > 0.0011:
			has_sixteenth = true
	check(has_sixteenth, "进阶谱含十六分音")
	check(easy_notes.size() < lane0.size(), "轻松谱音符少于进阶",
			{"easy": easy_notes.size(), "normal": lane0.size()})


func logic_judge() -> void:
	var s := Drum.new()
	s.start(1, false, Songs.KITCHEN)
	var notes: Array = s.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 0 and not bool(n.cpu))
	notes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	check(s.hit(float(notes[0].t), 0, bool(notes[0].rim)) == "完美" and s.score == 1000,
			"完美 +1000", {"score": s.score})
	check(s.hit(float(notes[1].t) - 0.10, 0, bool(notes[1].rim)) == "很好" and s.score == 1700,
			"很好 +700", {"score": s.score})
	check(s.hit(float(notes[2].t) - 0.17, 0, bool(notes[2].rim)) == "不错" and s.score == 2100,
			"不错 +400", {"score": s.score})
	var score_before: int = s.score
	check(s.hit(float(notes[3].t) - 0.30, 0, bool(notes[3].rim)) == "太早" and s.score == score_before
			and s.combo == 0, "太早不扣分且断连")
	check(int(notes[3].state) == 0, "太早不消耗音符")
	# 太晚：只在没有更近的待打音时才成立，取第一个与后一音隔 3 步以上的音位验证。
	var late := Drum.new()
	late.start(1, false, Songs.KITCHEN)
	var lnotes: Array = late.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 0 and not bool(n.cpu))
	lnotes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	var li := -1
	for k in lnotes.size() - 1:
		if float(lnotes[k + 1].t) - float(lnotes[k].t) >= 0.44:
			li = k
			break
	check(li >= 0, "存在可验太晚的远间隔音位")
	if li > 0:
		for k in li:
			late.hit(float(lnotes[k].t), 0, bool(lnotes[k].rim))
		check(late.hit(float(lnotes[li].t) + 0.19, 0, bool(lnotes[li].rim)) == "太晚",
				"太晚判漏", {"i": li, "t": lnotes[li].t})
		check(int(lnotes[li].state) == -1 and late.combo == 0, "太晚直接记漏并断连")
	score_before = s.score
	check(s.hit(float(notes[5].t), 0, not bool(notes[5].rim)) == "鼓面不对" and s.score == score_before,
			"鼓面不对不消耗音符")
	check(s.hit(float(notes[5].t), 0, bool(notes[5].rim)) == "完美", "改对鼓面仍命中同一音")
	check(s.hit(float(notes[5].t), 2, false) == "无效鼓面", "无效鼓面拒绝")
	check(s.hit(float(notes[5].t), 1, false) == "同伴在打", "同伴轨不接受抢打")
	var tt := float(notes[5].t) + 0.3
	var last := ""
	var guard := 0
	while guard < 400:
		tt += 0.5
		last = s.hit(tt, 0, false)
		if last == "空拍":
			break
		guard += 1
	check(last == "空拍", "轨上无待打音报空拍", {"late_hits": guard})
	check(s.combo == 0, "空拍断连")
	var idle := Drum.new()
	check(idle.hit(0.0, 0, false) == "尚未开始", "未开始不接受击打")


func logic_tickets() -> void:
	var full := Drum.new()
	full.start(1, false, Songs.KITCHEN)
	var human: Array = full.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 0 and not bool(n.cpu))
	check(full._human_total == human.size(), "人奏音总数", {"total": full._human_total})
	for n: Dictionary in human:
		full.hit(float(n.t), 0, bool(n.rim))
	full.advance(DrumAudio.DURATION + 0.1)
	check(full.ended and full.score == human.size() * 1000 and full.tickets == 8,
			"全完美 8 张券", {"score": full.score, "tickets": full.tickets})
	var half := Drum.new()
	half.start(1, false, Songs.KITCHEN)
	var half_notes: Array = half.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 0 and not bool(n.cpu))
	var k := half_notes.size() / 2
	for i in k:
		half.hit(float(half_notes[i].t), 0, bool(half_notes[i].rim))
	half.advance(DrumAudio.DURATION + 0.1)
	var ratio := float(half.score) / float(half._human_total * 1000)
	var expect := 1
	for cut: float in Drum.TICKET_CUTS:
		if ratio + Drum.EPS >= cut:
			expect += 1
	expect = mini(expect, 8)
	check(half.tickets == expect, "半打按真实比例分档",
			{"ratio": ratio, "tickets": half.tickets, "expect": expect})
	var zero := Drum.new()
	zero.start(1, false, Songs.KITCHEN)
	zero.advance(DrumAudio.DURATION + 0.1)
	check(zero.ended and zero.tickets == 0 and zero.score == 0, "挂机完曲 0 张券 0 分")


func logic_cache() -> void:
	var kitchen_ref := Drum.new()
	kitchen_ref.start(1, false, Songs.KITCHEN)
	var river_ref := Drum.new()
	river_ref.start(1, false, Songs.RIVER)
	var snow_ref := Drum.new()
	snow_ref.start(1, false)
	var t0 := Time.get_ticks_msec()
	var first_kitchen: AudioStreamWAV = DrumAudio.track(0, 1, false, kitchen_ref.notes, Songs.KITCHEN)
	metrics["synth_ms_piece1_m1"] = Time.get_ticks_msec() - t0
	t0 = Time.get_ticks_msec()
	var river_track: AudioStreamWAV = DrumAudio.track(0, 2, true, river_ref.notes, Songs.RIVER)
	metrics["synth_ms_piece2_m2_easy"] = Time.get_ticks_msec() - t0
	var rim_strike: AudioStreamWAV = DrumAudio.strike(true)
	var center_strike: AudioStreamWAV = DrumAudio.strike(false)
	check(DrumAudio.strike(true) == rim_strike and DrumAudio.strike(false) == center_strike
			and rim_strike != center_strike, "实时鼓响缓存复用")
	check(DrumAudio.cache_sizes().strikes >= 2, "实时鼓响缓存两声", DrumAudio.cache_sizes())
	check(absf(stream_peak(center_strike) - DrumAudio.STRIKE_PEAK) < 0.02, "鼓响峰值 0.58",
			{"peak": stream_peak(center_strike)})
	check(DrumAudio.track(0, 1, false, kitchen_ref.notes, Songs.KITCHEN) == first_kitchen,
			"新曲同键复用同一音轨实例")
	var snow_a: AudioStreamWAV = DrumAudio.track(0, 1, false, snow_ref.notes, Songs.SNOW)
	check(DrumAudio.track(0, 1, false, snow_ref.notes, Songs.SNOW) == snow_a, "雪夜同键复用")
	check(snow_a != first_kitchen, "新曲与雪夜是不同缓存键")
	check(DrumAudio.track(0, 2, true, river_ref.notes, Songs.RIVER) == river_track,
			"河畔键复用")
	check(absf(stream_peak(first_kitchen) - DrumAudio.TRACK_PEAK) < 0.02, "木勺音轨峰值 0.82",
			{"peak": stream_peak(first_kitchen)})
	check(absf(stream_peak(river_track) - DrumAudio.TRACK_PEAK) < 0.02, "河畔音轨峰值 0.82",
			{"peak": stream_peak(river_track)})
	check(absf(stream_peak(snow_a) - DrumAudio.TRACK_PEAK) < 0.02, "雪夜音轨峰值 0.82",
			{"peak": stream_peak(snow_a)})
	for piece: int in [Songs.KITCHEN, Songs.RIVER]:
		for m in 3:
			for e in [false, true]:
				DrumAudio.track(0, m, e,
						kitchen_ref.notes if piece == Songs.KITCHEN else river_ref.notes, piece)
	check(DrumAudio.cache_sizes().tracks == 12, "12 支新曲缓存齐全", DrumAudio.cache_sizes())
	DrumAudio.track(1, 0, false, snow_ref.notes, Songs.SNOW)
	check(DrumAudio.cache_sizes().tracks == 12, "缓存上限 12 触发淘汰", DrumAudio.cache_sizes())
	var snow_again: AudioStreamWAV = DrumAudio.track(0, 1, false, snow_ref.notes, Songs.SNOW)
	check(snow_again != snow_a, "被淘汰的最旧键重新合成", DrumAudio.cache_sizes())
	metrics["cache_final"] = DrumAudio.cache_sizes()


func logic_duet_flows() -> void:
	# A. 首张票根与邀约各自取对曲名
	var a1 := fresh_sim()
	unlock(a1)
	pair_home(a1)
	check(a1.days.duet.state == "" and a1.days.duet.pairs.is_empty(), "新档无合奏记忆")
	check(a1.days.duet.remember(a1, 3, 4, "双鼓舞台", 1, 0, false, Songs.SNOW, false),
			"雪夜完曲入账")
	check(a1.days.duet.state == "waiting" and a1.days.duet.day == Duet.date_of(a1), "完曲当晚生成邀约")
	check(a1.days.duet.invitation_title() == "雪夜合奏", "邀约曲名=雪夜")
	var saved_v1: Dictionary = a1.days.duet.save()
	check(saved_v1.version == 1, "仅雪夜保持旧档形状 v1", saved_v1.keys())
	check(a1.days.duet.remember(a1, 3, 4, "双鼓舞台", 1, 0, true, Songs.KITCHEN, true),
			"木勺完曲入账")
	check(a1.days.duet._ticket.get("song_id", -1) == Songs.KITCHEN, "首张票根记当次曲名")
	check(a1.days.duet.stub_title() == "木勺和锅盖", "票根曲名取自票根")
	check(a1.days.duet.invitation_title() == "雪夜合奏", "等待中邀约不被新曲覆盖")
	var row: Dictionary = a1.days.duet.pairs["3:4"]
	check(int(row.count) == 2 and row.new_songs.has(Songs.KITCHEN), "新曲单独记账", row.keys())
	check(a1.days.duet.previous(3, 4, Songs.KITCHEN).get("song_id", -1) == Songs.KITCHEN,
			"previous 给出新曲重玩建议")
	check(a1.days.duet.previous(3, 4, Songs.RIVER).is_empty(), "未敲过的新曲无建议")
	check(a1.days.duet.save().version == 2, "点播后档案升级 v2")
	var copy := Duet.new()
	check(copy.restore(saved_v1) and copy.state == "waiting"
			and copy.invitation_title() == "雪夜合奏", "v1 旧档可读")
	# B. 零券完曲也有达成、无票根
	var b1 := fresh_sim()
	unlock(b1)
	pair_home(b1)
	check(b1.days.duet.remember(b1, 3, 4, "双鼓舞台", 1, 0, true, Songs.KITCHEN, false),
			"零券完曲仍入账")
	check(b1.days.duet.state == "waiting" and b1.days.duet._ticket.is_empty(),
			"零券有达成、无票根")
	# C. 次日接拍、延期、打招呼
	var c1 := fresh_sim()
	unlock(c1)
	pair_home(c1)
	c1.days.duet.remember(c1, 3, 4, "双鼓舞台", 1, 0, false, Songs.SNOW, false)
	c1.date = 25
	invite_pending(c1, "次日到点发出邀约")
	check(c1.message.contains("约好了"), "邀约呼喊提示", c1.message)
	check(c1.days.duet.respond(c1, "later"), "当日可改明天")
	check(c1.days.duet.state == "later", "延期状态")
	c1.days.duet.update(c1, 0.1)
	check(c1.days.duet.state == "later", "同一天不再自动重发")
	c1.date = 26
	invite_pending(c1, "延期次日再邀")
	check(c1.days.duet.respond(c1, "answered"), "在家接上最后一拍")
	check(c1.days.duet.state == "answered" and c1.days.duet.day == Duet.date_of(c1), "接拍入档")
	var diary_ok := false
	for key: int in c1.days.diary.pages:
		for line: Dictionary in c1.days.diary.pages[key]["lines"]:
			if "合奏" == String(line["kind"]) and "雪夜合奏" in String(line["detail"]):
				diary_ok = true
	check(diary_ok, "接拍写进日记")
	c1.people[4].busy = "摆餐具"
	c1.days.duet.update(c1, 0.1)
	check(c1.people[3].busy == "" and c1.days.duet.greeted == 0, "忙时不算招呼过")
	c1.people[4].busy = ""
	var greet_guard := 0
	while c1.days.duet.greeted == 0 and greet_guard < 80:
		c1.days.duet.update(c1, 0.1)
		greet_guard += 1
	check(c1.days.duet.greeted == Duet.date_of(c1), "当天真闲下来才打招呼", c1.days.duet.greeted)
	# D. 婉拒后同日换歌重邀
	var d1 := fresh_sim()
	unlock(d1)
	pair_home(d1)
	d1.days.duet.remember(d1, 3, 4, "双鼓舞台", 1, 0, false, Songs.SNOW, false)
	d1.date = 25
	invite_pending(d1, "婉拒前先来邀约")
	check(d1.days.duet.respond(d1, "declined"), "可以婉拒")
	check(d1.days.duet.state == "declined", "婉拒状态")
	d1.days.duet.remember(d1, 3, 4, "双鼓舞台", 2, 0, true, Songs.RIVER, false)
	check(d1.days.duet.state == "waiting" and d1.days.duet.invitation_title() == "河边的脚印",
			"婉拒后同日新曲重新邀约")
	check(int(d1.days.duet.pairs["3:4"].count) == 2, "婉拒场仍计数")
	# E. 等待中第二曲不覆盖邀约
	var e0 := fresh_sim()
	unlock(e0)
	pair_home(e0)
	e0.days.duet.remember(e0, 3, 4, "双鼓舞台", 1, 0, false, Songs.SNOW, false)
	e0.days.duet.remember(e0, 3, 4, "双鼓舞台", 2, 0, true, Songs.RIVER, false)
	check(e0.days.duet.invitation_title() == "雪夜合奏", "等待中邀约保持首曲")
	check(e0.days.duet.pairs["3:4"].new_songs.has(Songs.RIVER), "第二曲照常记账")
	# F. 旧票根恢复
	var f1 := fresh_sim()
	unlock(f1)
	pair_home(f1)
	f1.arcade["stub"] = "12/25  %s × %s" % [f1.HEROES[3], f1.HEROES[4]]
	f1.days.duet.recover_stub(f1)
	var legacy_row: Dictionary = f1.days.duet.pairs.get("3:4", {})
	check(int(legacy_row.get("count", 0)) == 1 and legacy_row.has("first")
			and int(legacy_row.first.date) == 1225, "旧票根转共同经历", legacy_row.keys())
	check(String(legacy_row.first.station) == "" and int(legacy_row.first.mode) == -1
			and legacy_row.first.easy == null, "旧票根无模式与难度")
	check(f1.days.duet.previous(3, 4, Songs.SNOW).is_empty()
			and f1.days.duet.previous(3, 4, Songs.KITCHEN).is_empty(),
			"无模式难度的旧票根不给重玩建议")
	var f2 := fresh_sim()
	unlock(f2)
	pair_home(f2)
	f2.arcade["stub"] = "12/25  小雪 × 诺比"
	f2.days.duet.recover_stub(f2)
	check(f2.days.duet.pairs.is_empty(), "陌生姓名不猜票根")
	var f3 := fresh_sim()
	unlock(f3)
	pair_home(f3)
	f3.arcade["stub"] = "13/45  %s × %s" % [f3.HEROES[3], f3.HEROES[4]]
	f3.days.duet.recover_stub(f3)
	check(f3.days.duet.pairs.is_empty(), "坏日期票根拒绝")
	var f4 := fresh_sim()
	unlock(f4)
	pair_home(f4)
	f4.days.duet._ticket = {"date": 20261226, "who": 3, "mate": 4, "station": "双鼓舞台",
			"mode": 1, "variant": 0, "easy": false, "song_id": Songs.KITCHEN}
	f4.arcade["stub"] = "12/26  %s × %s" % [f4.HEROES[3], f4.HEROES[4]]
	f4.days.duet.recover_stub(f4)
	check(f4.days.duet.pairs["3:4"].new_songs.has(Songs.KITCHEN), "新票根月日姓名相符才转正")


func logic_save_matrix() -> void:
	var m1 := fresh_sim()
	unlock(m1)
	pair_home(m1)
	m1.days.duet.remember(m1, 3, 4, "双鼓舞台", 1, 0, false, Songs.SNOW, false)
	m1.days.duet.remember(m1, 3, 4, "双鼓舞台", 1, 0, true, Songs.KITCHEN, true)
	var good: Dictionary = m1.days.duet.save()
	var guard: Dictionary = m1.days.duet.save()
	check(good.version == 2 and good.has_all(["invitation", "ticket"]), "v2 档含邀约与票根", good.keys())
	var bads: Array = [
		mutate(good, func(d: Dictionary) -> void: d["version"] = 3),
		mutate(good, func(d: Dictionary) -> void: d.erase("lead")),
		mutate(good, func(d: Dictionary) -> void: d["extra"] = 1),
		mutate(good, func(d: Dictionary) -> void: d["pairs"] = {}),
		mutate(good, func(d: Dictionary) -> void: d["state"] = "bogus"),
		mutate(good, func(d: Dictionary) -> void: d["day"] = 12.5),
		mutate(good, func(d: Dictionary) -> void: d["lead"] = 9),
		mutate(good, func(d: Dictionary) -> void: d["greeted"] = -3),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].count = 0),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].count = "3"),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].first.station = 5),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].first.mode = 0),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].first.variant = 4),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].first.easy = "yes"),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].first.date = 20260230),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].first.bonus = 1),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].new_songs[Songs.KITCHEN].song_id = Songs.SNOW),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].erase("new_songs")),
		mutate(good, func(d: Dictionary) -> void: d.ticket.erase("song_id")),
		mutate(good, func(d: Dictionary) -> void: d.ticket.mode = 0),
		mutate(good, func(d: Dictionary) -> void: d.ticket.who = 2),
		mutate(good, func(d: Dictionary) -> void: d.invitation.song_id = Songs.RIVER),
		mutate(good, func(d: Dictionary) -> void: d.erase("invitation")),
		mutate(good, func(d: Dictionary) -> void: d.pairs["3:4"].new_songs[Songs.KITCHEN].variant = 3),
	]
	for i in bads.size():
		check(not m1.days.duet.restore(bads[i]), "坏档拒绝 #%d" % (i + 1), bads[i].keys())
	check(m1.days.duet.save() == guard, "拒绝后档案不变")
	check(m1.days.duet.restore(good) and m1.days.duet.save() == good, "好档恢复一致")
	check(m1.days.duet.restore({}) and m1.days.duet.state == ""
			and m1.days.duet.pairs.is_empty(), "空档恢复为空白")
	var legacy_song := {"date": 1225, "who": 3, "mate": 4, "station": "", "mode": -1,
			"variant": -1, "easy": null}
	var waiting_legacy := {"version": 1, "pairs": {"3:4": {"count": 1, "first": legacy_song,
			"last": legacy_song}}, "state": "waiting", "day": 1225, "lead": -1, "greeted": 0}
	var waiting_copy := Duet.new()
	check(waiting_copy.restore(waiting_legacy.duplicate(true)) and waiting_copy.state == "waiting",
			"旧档等回应可读")
	# 整档存读
	var m2 := fresh_sim()
	unlock(m2)
	pair_home(m2)
	m2.days.duet.remember(m2, 3, 4, "双鼓舞台", 1, 0, false, Songs.SNOW, false)
	m2.days.duet.remember(m2, 3, 4, "双鼓舞台", 1, 0, true, Songs.KITCHEN, true)
	m2.arcade["stub"] = "12/26  %s × %s" % [m2.HEROES[3], m2.HEROES[4]]
	var path := "user://drum_full_roundtrip.cfg"
	check(m2.save_at(path), "双鼓记忆整档保存")
	var resumed := fresh_sim()
	check(resumed.read_at(path), "双鼓记忆整档读取")
	check(resumed.days.duet.save() == m2.days.duet.save(), "双鼓记忆整档恢复")
	check(String(resumed.arcade.get("stub", "")) == String(m2.arcade.get("stub", "")), "票根整档恢复")


## ───────────────────────── ui 模式 ─────────────────────────

func boot_game(touch: bool) -> bool:
	game = Life.instantiate()
	game.set_process(false)
	game.eve.audio = false
	game.music.enabled = false
	game.chatter.enabled = false
	root.add_child(game)
	await frames(4)
	game.ui.motion_off = true
	sim = game.sim
	unlock(sim)
	sim.arcade = {}
	check(game.ui.phone == touch, "触摸预览开关生效", {"phone": game.ui.phone, "want": touch})
	return game.ui.phone == touch


func seat(place: String) -> void:
	var spot: Array = Sim.Plan.PLACES[place]
	for i in 5:
		sim.clear(i)
		var a: Dictionary = sim.people[i]
		if i == 3 or i == 4:
			a.zone = spot[0]
			a.p = sim.position_for(spot[0], Vector2(spot[1], spot[2]), i - 3)
		else:
			a.zone = 0
			a.p = Vector2(-14.0 + i * 4.0, 28.0)
	sim.select(3)
	game._update_view()
	game.ui.render()
	await frames(3)


func press_key(key: Key, label: String) -> void:
	key_count += 1
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.pressed = true
	root.push_input(ev, true)
	await frames(2)


func present(key: Key) -> bool:
	for rect: Rect2 in game.arcade.buttons:
		if int(game.arcade.buttons[rect]) == key:
			return rect.size.x >= 68.0 and rect.size.y >= 68.0
	return false


func tap_key(key: Key, label: String) -> void:
	game.arcade.queue_redraw()
	await frames(2)
	var at := Vector2.INF
	for rect: Rect2 in game.arcade.buttons:
		if int(game.arcade.buttons[rect]) == key:
			at = game.arcade.get_global_transform_with_canvas() * rect.get_center()
			break
	if not check(is_finite(at.x), label + " 找到触区 %d" % key):
		return
	touch_count += 1
	for down: bool in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.position = at
		ev.pressed = down
		root.push_input(ev, true)
		await frames(1)
	await frames(2)


func tap_node(btn: Control, label: String) -> void:
	touch_count += 1
	var at: Vector2 = btn.get_global_transform_with_canvas() * (btn.size * 0.5)
	for down: bool in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.position = at
		ev.pressed = down
		root.push_input(ev, true)
		await frames(1)
	await frames(2)


func wait_play(label: String) -> bool:
	var guard := 0
	while game.arcade.phase != "play" and guard < 900:
		game.arcade.update_game(1.0 / 60.0)
		await frames(1)
		guard += 1
	if not check(game.arcade.phase == "play" and game.arcade.song != null, label,
			{"phase": game.arcade.phase}):
		return false
	game.arcade.track.stop()
	await frames(1)
	return true


func fast_forward(label: String) -> void:
	var guard := 0
	while game.arcade.phase == "play" and guard < 600:
		game.arcade.update_game(0.25)
		guard += 1
	check(game.arcade.phase == "end", label + " 完曲结算", {"phase": game.arcade.phase})


func play_perfect(label: String) -> void:
	var human: Array = game.arcade.song.notes.filter(func(n: Dictionary) -> bool:
		return int(n.lane) == 0 and not bool(n.cpu))
	human.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	var idx := 0
	var misses := 0
	var guard := 0
	while game.arcade.phase == "play" and guard < 4000:
		guard += 1
		if idx < human.size():
			var n: Dictionary = human[idx]
			if game.arcade.t + 0.2 >= float(n.t):
				game.arcade.t = float(n.t) - 0.001
				game.arcade.update_game(0.001)
				key_count += 1
				var ev := InputEventKey.new()
				ev.keycode = KEY_F if bool(n.rim) else KEY_D
				ev.pressed = true
				root.push_input(ev, true)
				if game.arcade.reports[0] != "完美":
					misses += 1
				idx += 1
				continue
		game.arcade.update_game(0.2)
	check(game.arcade.phase == "end", label + " 完曲结算", {"phase": game.arcade.phase})
	check(idx == human.size() and misses == 0, label + " 全部人奏音完美",
			{"idx": idx, "total": human.size(), "misses": misses})


func ui_suite() -> void:
	if not await boot_game(false):
		return
	seat("双鼓舞台")
	check(game.near_name == "双鼓舞台", "F 目标为双鼓舞台", game.near_name)
	await press_key(KEY_F, "进双鼓舞台")
	check(game.arcade.active and game.arcade.station == "双鼓舞台"
			and game.arcade.phase == "choose", "进入双鼓舞台")
	check(game.arcade.mode == 1 and game.arcade.easy == false, "默认同伴轮奏进阶")
	check(game.arcade.cast[0] == 3 and game.arcade.cast[game.arcade.partner] == 4,
			"台上是班班和依西比", game.arcade.cast)
	# 默认雪夜零券完曲
	await press_key(KEY_SPACE, "默认开演")
	if not await wait_play("默认曲就绪"):
		return
	check(game.arcade.song.song_id == Songs.SNOW, "未点歌默认雪夜合奏")
	check(game.arcade.song._variant in range(4), "雪夜四版之一", game.arcade.song._variant)
	await fast_forward("雪夜挂机")
	check(game.arcade.reward == 0, "挂机 0 券", {"reward": game.arcade.reward})
	check(sim.days.duet.state == "waiting" and sim.days.duet.invitation_title() == "雪夜合奏",
			"完曲生成邀约")
	check(not sim.arcade.has("stub"), "零券无票根")
	check(int(sim.days.duet.pairs["3:4"].count) == 1, "合奏计数 1")
	check(diary_has("一起敲完了《雪夜合奏》"), "日记记雪夜合奏")
	# 重进不刷
	await press_key(KEY_ESCAPE, "离开")
	check(not game.arcade.active and game.ui.visible, "离场恢复界面")
	await press_key(KEY_F, "再进双鼓舞台")
	check(game.arcade.active, "重进")
	await press_key(KEY_ESCAPE, "再离开")
	check(int(sim.days.duet.pairs["3:4"].count) == 1, "重进未结算不刷计数")
	# 点歌键盘
	await press_key(KEY_F, "三进双鼓舞台")
	await press_key(KEY_Q, "展开点歌")
	check(game.arcade.picker.opened and game.arcade.picker._draft == Songs.SNOW, "点歌单展开")
	await press_key(KEY_RIGHT, "下一首")
	check(game.arcade.picker._draft == Songs.KITCHEN, "切到木勺和锅盖")
	await press_key(KEY_E, "切轻松")
	check(game.arcade.picker._easy == true, "点歌单内切轻松")
	await press_key(KEY_Q, "确认点歌")
	check(game.arcade.picker.selected == Songs.KITCHEN and game.arcade.easy
			and not game.arcade.picker.opened, "确认生效")
	var cursor_before: int = Drum._variant_cursor
	await press_key(KEY_SPACE, "直接开演")
	if not await wait_play("点播曲就绪"):
		return
	check(game.arcade.song.song_id == Songs.KITCHEN and game.arcade.song._easy, "点播木勺轻松版")
	await play_perfect("木勺全完美")
	check(game.arcade.song.tickets == 8, "全完美 8 券", {"tickets": game.arcade.song.tickets})
	check(String(game.arcade.grade).begins_with("《木勺和锅盖》"), "结算标题带曲名", game.arcade.grade)
	check(int(sim.days.duet.pairs["3:4"].count) == 2, "第二曲计数")
	check(sim.days.duet.pairs["3:4"].new_songs.has(Songs.KITCHEN), "新曲记账")
	check(sim.days.duet.invitation_title() == "雪夜合奏", "等待邀约不被第二曲覆盖")
	check(sim.arcade.has("stub"), "首张票根已写")
	check(sim.days.duet._ticket.get("song_id", -1) == Songs.KITCHEN, "票根曲名=木勺")
	check(diary_has("只敲鼓心"), "日记含轻松难度")
	check(Drum._variant_cursor == cursor_before, "点播不推进雪夜轮换")
	var stub_before: String = String(sim.arcade.stub)
	# 结算页重玩
	var tickets_before: int = int(sim.arcade.get("tickets", 0))
	await press_key(KEY_SPACE, "结算页重玩")
	if not await wait_play("重玩就绪"):
		return
	check(game.arcade.song.song_id == Songs.KITCHEN, "重玩同一首")
	await play_perfect("重玩全完美")
	check(game.arcade.song.tickets == 8, "重玩再得 8 券")
	check(int(sim.days.duet.pairs["3:4"].count) == 3, "多次结算计数 3")
	check(sim.days.duet.invitation_title() == "雪夜合奏", "重玩不重发邀约")
	check(int(sim.arcade.get("tickets", 0)) == tickets_before + 8, "奖券累计")
	check(String(sim.arcade.stub) == stub_before, "票根不被重玩改写")
	# 校准
	await press_key(KEY_RIGHT, "校准 +10ms")
	check(game.arcade.offset == 10 and int(sim.arcade.get("delay", 0)) == 10, "校准入档",
			{"offset": game.arcade.offset})
	await press_key(KEY_LEFT, "校准 −10ms")
	check(game.arcade.offset == 0, "校准可减回")
	await press_key(KEY_ESCAPE, "离开")
	await press_key(KEY_F, "重进还原校准")
	check(game.arcade.offset == 0, "重进按档还原校准")
	await press_key(KEY_ESCAPE, "离开")
	# 练习鼓默认
	seat("练习鼓")
	await press_key(KEY_F, "进练习鼓")
	check(game.arcade.active and game.arcade.station == "练习鼓", "进入练习鼓")
	check(game.arcade.mode == 0 and game.arcade.easy == true, "练习鼓默认独奏轻松")
	await press_key(KEY_ESCAPE, "离开练习鼓")
	# 选曲台留曲（键盘）
	seat("选曲台")
	await press_key(KEY_F, "进选曲台")
	check(game.arcade.station == "选曲台" and game.arcade.phase == "choose", "进入选曲台")
	await press_key(KEY_Q, "选曲台展开")
	await press_key(KEY_RIGHT, "右一")
	await press_key(KEY_RIGHT, "右二")
	check(game.arcade.picker._draft == Songs.RIVER, "选曲台切到河边的脚印")
	await press_key(KEY_Q, "留给双鼓")
	check(not game.arcade.picker._request.is_empty()
			and int(game.arcade.picker._request.piece) == Songs.RIVER, "当日留曲请求",
			game.arcade.picker._request)
	check(game.arcade.phase == "choose", "留曲后停在准备页")
	await press_key(KEY_ESCAPE, "离开选曲台")
	# 同日换歌
	await press_key(KEY_F, "再进选曲台")
	check(game.arcade.picker.selected == Songs.RIVER, "留曲带回选曲台")
	await press_key(KEY_Q, "展开")
	check(game.arcade.picker._draft == Songs.RIVER, "草稿接当前留曲")
	await press_key(KEY_RIGHT, "右到雪夜")
	check(game.arcade.picker._draft == Songs.SNOW, "同日可切回默认")
	await press_key(KEY_Q, "改留木勺")
	check(game.arcade.picker._request.is_empty(), "选回雪夜取消留曲")
	await press_key(KEY_Q, "再展开")
	await press_key(KEY_RIGHT, "右到木勺")
	check(game.arcade.picker._draft == Songs.KITCHEN, "同日换到木勺")
	await press_key(KEY_Q, "改留木勺")
	check(not game.arcade.picker._request.is_empty()
			and int(game.arcade.picker._request.piece) == Songs.KITCHEN, "同日换歌只留一首",
			game.arcade.picker._request)
	await press_key(KEY_ESCAPE, "离开")
	# 留曲消费
	seat("双鼓舞台")
	await press_key(KEY_F, "带留曲进双鼓舞台")
	check(game.arcade.picker.selected == Songs.KITCHEN and game.arcade.picker._request.is_empty(),
			"留曲进台消费")
	await press_key(KEY_ESCAPE, "离开")
	# 跨日过期
	seat("选曲台")
	await press_key(KEY_F, "再留一首")
	await press_key(KEY_Q, "展开")
	await press_key(KEY_RIGHT, "右一")
	await press_key(KEY_RIGHT, "右二")
	await press_key(KEY_Q, "留河边的脚印")
	await press_key(KEY_ESCAPE, "离开")
	sim.date = 27
	seat("双鼓舞台")
	await press_key(KEY_F, "次日进双鼓舞台")
	check(game.arcade.picker._request.is_empty() and game.arcade.picker.selected == Songs.SNOW,
			"跨日留曲过期")
	check(game.arcade.easy == false, "过期不带难度")
	await press_key(KEY_ESCAPE, "离开")
	# 独奏/同屏/轮奏切换
	await press_key(KEY_F, "再进双鼓舞台")
	await press_key(KEY_1, "独奏")
	check(game.arcade.mode == 0, "切独奏")
	await press_key(KEY_3, "同屏双人")
	check(game.arcade.mode == 2, "切同屏")
	await press_key(KEY_2, "同伴轮奏")
	check(game.arcade.mode == 1, "切轮奏")
	await press_key(KEY_E, "切轻松")
	check(game.arcade.easy == true, "准备页切轻松")
	await press_key(KEY_E, "还原进阶")
	check(game.arcade.easy == false, "还原进阶")
	await press_key(KEY_ESCAPE, "离开")
	metrics["duet_count"] = int(sim.days.duet.pairs["3:4"].count)
	metrics["tickets_total"] = int(sim.arcade.get("tickets", 0))


func ui_touch_suite() -> void:
	if not await boot_game(true):
		return
	seat("双鼓舞台")
	check(game.near_name == "双鼓舞台", "触屏目标为双鼓舞台", game.near_name)
	var interact_btn: Control = game.ui.touch.first
	check(interact_btn.is_visible_in_tree(), "触屏互动键可见")
	await tap_node(interact_btn, "触屏进入双鼓舞台")
	check(game.arcade.active and game.arcade.station == "双鼓舞台", "触屏进入")
	# 全触屏点歌
	await tap_key(KEY_Q, "展开点歌")
	check(game.arcade.picker.opened, "触屏点歌单展开")
	await tap_key(KEY_RIGHT, "右一")
	await tap_key(KEY_RIGHT, "右二")
	check(game.arcade.picker._draft == Songs.RIVER, "触屏切到河边的脚印")
	await tap_key(KEY_E, "切轻松")
	check(game.arcade.picker._easy == true, "触屏切轻松")
	await tap_key(KEY_E, "还原进阶")
	check(game.arcade.picker._easy == false, "触屏还原进阶")
	await tap_key(KEY_Q, "确认")
	check(game.arcade.picker.selected == Songs.RIVER and not game.arcade.easy, "触屏确认生效")
	await tap_key(KEY_SPACE, "直接开演")
	if not await wait_play("触屏点播就绪"):
		return
	check(game.arcade.song.song_id == Songs.RIVER and not game.arcade.song._easy,
			"触屏点播河畔进阶版")
	await frames(3)
	check(present(KEY_D) and present(KEY_F) and present(KEY_SPACE), "演奏触区与暂停键")
	await fast_forward("河畔挂机")
	check(game.arcade.reward == 0, "触屏场零券", {"reward": game.arcade.reward})
	check(int(sim.days.duet.pairs["3:4"].count) == 1
			and sim.days.duet.pairs["3:4"].new_songs.has(Songs.RIVER), "零券也有达成")
	check(sim.days.duet.invitation_title() == "河边的脚印", "触屏首曲邀约曲名")
	check(not sim.arcade.has("stub"), "零券无票根")
	# 校准只在准备页，先离场再进
	await tap_key(KEY_ESCAPE, "完曲后离开")
	check(not game.arcade.active and game.ui.visible, "完曲离场恢复界面")
	await tap_node(game.ui.touch.first, "再进双鼓舞台")
	check(game.arcade.active and game.arcade.phase == "choose", "回到准备页")
	check(present(KEY_LEFT) and present(KEY_RIGHT), "校准触区存在")
	await tap_key(KEY_LEFT, "校准 −")
	await tap_key(KEY_RIGHT, "校准 +")
	check(game.arcade.offset == 0 and int(sim.arcade.get("delay", 0)) == 0, "触屏校准生效")
	await tap_key(KEY_ESCAPE, "触屏离开")
	check(not game.arcade.active and game.ui.visible, "触屏离场恢复界面")
	check(touch_count >= 8 and mouse_count == 0 and key_count == 0, "全程触点无键鼠",
			{"touch": touch_count, "mouse": mouse_count, "keys": key_count})
	metrics["duet_count"] = int(sim.days.duet.pairs["3:4"].count)
