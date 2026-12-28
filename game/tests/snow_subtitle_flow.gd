extends SceneTree
## 五小只说话字幕逐字浮现 · 长期回归（独立测试员，只测不改产品）。
## 聚焦 game/snow_street/subtitle_flow.gd 公开动效 API 与 tale_ribbon.gd 的
## paint / tick_subtitle / finish_subtitle / subtitle_hit 集成行为。
##
## 检查口径（全部可观察公开行为，不改判据迁就实现）：
##   A  show_line 前须设置完整 label.text；每字渐进、可见字数单调、全文不动、
##      字盒与最小尺寸固定、shader 淡入 alpha 平滑且逐字不回落；
##   B  两行换行位置固定、重绘（repeat paint / 尺寸变化）不重置；
##   C  快速补全 finish()->bool、减少动效 reduced 立刻显示、关闭/切换/失效旧标签不残留；
##   D  同句话不同人、标点与短镜头限时 budget；
##   E  实际 tale_ribbon.gd paint + tick_subtitle / finish_subtitle 复验，
##      含真实两行换行与纸签命中区；
##   F  主剧情真实对话流（参照 snow_player_start / snow_tale_guide）与输入接线核查。
##
## 运行（仓库根 PowerShell，后台静音，隔离 APPDATA 与日志在 game/builds/verify/letters25）：
##   $work="$PWD\game\builds\verify\letters25"
##   New-Item -ItemType Directory -Force "$work\appdata","$work\logs" | Out-Null
##   $env:APPDATA="$work\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\logs\snow_subtitle_flow.log" --script res://tests/snow_subtitle_flow.gd
## 退出码：0 全通过；1 有失败（含产品尚未接入的输入接线）；2 环境不合。

const Flow := preload("res://snow_street/subtitle_flow.gd")
const LIFE := preload("res://snow_street/life.tscn")
const LONG_TWO_LINES := "Bobo，等一下呀，我还没把胡萝卜装好呢！我们一起去河边看看，带好小篮子，还要记得叫上 Banban 和 Yesbi 呀！"

var checks := 0
var faults := 0
var failures: Array[String] = []
var untested: Array[String] = []
var app = null

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	var ud := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	var base := ProjectSettings.globalize_path("res://builds/verify").replace("\\", "/").to_lower().trim_suffix("/")
	if not ud.begins_with(base + "/") or not ud.contains("/letters25/"):
		printerr("ABORT: user:// 未落在 game/builds/verify/letters25 隔离目录，拒绝运行：", OS.get_user_data_dir())
		quit(2)
		return
	print("隔离 user:// = ", ud)
	print("环境: godot=", Engine.get_version_info().string, " pid=", OS.get_process_id())
	go.call_deferred()

func check(ok: bool, title: String, detail: String = "") -> void:
	checks += 1
	if ok:
		return
	faults += 1
	var msg := title + ("" if detail == "" else "  实际: " + detail)
	failures.append(msg)
	printerr("FAIL ", msg)

func section(title: String) -> void:
	print("── ", title)

func make_label(width: float, height: float, font_size: int = 20) -> Label:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "SimHei", "sans-serif"])
	var l := Label.new()
	l.position = Vector2(10, 20)
	l.size = Vector2(width, height)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", font_size)
	root.add_child(l)
	return l

func all_bounds(l: Label, s: String) -> Array:
	var out: Array = []
	for i in s.length():
		out.append(l.get_character_bounds(i))
	return out

func bounds_same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if (a[i] as Rect2) != (b[i] as Rect2):
			return false
	return true

func wrap_y_keys(l: Label, s: String) -> Array:
	## 由逐字包围盒的 y 值读出实际换行位置（不依赖 get_line_count 的单帧缓存）。
	var ys: Array[float] = []
	for i in s.length():
		var y := (l.get_character_bounds(i) as Rect2).position.y
		if not ys.has(y):
			ys.append(y)
	ys.sort()
	return ys

func shader_state(l: Label) -> Dictionary:
	if l.material == null:
		return {"count": 0, "rects": PackedVector4Array(), "alphas": PackedFloat32Array()}
	var raw: Variant = l.material.get_shader_parameter("fade_count")
	var cnt := 0
	match typeof(raw):
		TYPE_INT: cnt = raw
		TYPE_FLOAT: cnt = int(roundf(raw))
		_: cnt = str(raw).to_int()
	return {
		"count": cnt,
		"rects": l.material.get_shader_parameter("fade_rects"),
		"alphas": l.material.get_shader_parameter("fade_alphas"),
	}

func alpha_at(l: Label, idx: int, bounds: Array) -> float:
	## 由 shader 的 fade_rects/fade_alphas 包围盒中心反查对应字的当前透明度。
	var st := shader_state(l)
	var r: Rect2 = bounds[idx]
	var center := r.get_center()
	var a := 1.0
	var rects: PackedVector4Array = st["rects"]
	var alphas: PackedFloat32Array = st["alphas"]
	for k in mini(int(st["count"]), rects.size()):
		var rect: Vector4 = rects[k]
		if rect.z <= 0.01 or rect.w <= 0.01:
			continue
		if center.x >= rect.x and center.x < rect.x + rect.z and center.y >= rect.y and center.y < rect.y + rect.w:
			a = minf(a, float(alphas[k]))
	return a

func reveal_dict(info: Dictionary, l: Label, f) -> Dictionary:
	var out := info.duplicate()
	out["ended_full"] = (l.visible_characters == -1 and l.material == null and not f.is_revealing())
	return out

func observe_reveal(f, l: Label, s: String, dt: float, max_steps: int = 4000) -> Dictionary:
	## 逐帧观察公开状态：可见字数单调、全文与字盒不动、shader alpha 单调不回落。
	var info := {
		"steps": 0, "time": 0.0, "monotonic": true, "text_kept": true,
		"bounds_fixed": true, "alpha_monotonic": true, "saw_partial": false,
		"max_fade_count": 0, "first_vc": l.visible_characters, "max_vc": l.visible_characters,
		"ended_full": false,
	}
	var b0 := all_bounds(l, s)
	var prev_vc := l.visible_characters
	var alpha_hist := PackedFloat32Array()
	alpha_hist.resize(s.length())
	alpha_hist.fill(-1.0)
	var partial_seen := PackedByteArray()
	partial_seen.resize(s.length())
	for step in max_steps:
		if not f.is_revealing():
			break
		f.tick(dt)
		info["steps"] = step + 1
		info["time"] = float(info["time"]) + dt
		var vc := l.visible_characters
		var st := shader_state(l)
		for i in mini(maxi(vc, 0), s.length()):
			var a := alpha_at(l, i, b0)
			if a >= 0.999:
				# 淡入完成退出 fade_rects 后恢复 1.0（全亮），之后不再跟踪。
				partial_seen[i] = 2
			elif a > 0.001 and a < 0.999:
				info["saw_partial"] = true
				if partial_seen[i] == 0:
					partial_seen[i] = 1
			if partial_seen[i] == 1 and alpha_hist[i] >= 0.0 and a < alpha_hist[i] - 0.0005:
				info["alpha_monotonic"] = false
			if partial_seen[i] == 1:
				alpha_hist[i] = a
		if vc == -1:
			info["ended_full"] = true
		else:
			if vc < prev_vc:
				info["monotonic"] = false
			prev_vc = vc
			info["max_vc"] = maxi(int(info["max_vc"]), vc)
		if l.text != s:
			info["text_kept"] = false
		if not bounds_same(b0, all_bounds(l, s)):
			info["bounds_fixed"] = false
		info["max_fade_count"] = maxi(int(info["max_fade_count"]), int(st["count"]))
	return info

func measure_reveal(s: String, role: String, dt: float = 1.0 / 240.0, budget: float = 0.0) -> Dictionary:
	var l := make_label(420.0, 160.0)
	l.text = s
	var f := Flow.new()
	f.show_line(l, s, role, false, budget)
	var info := reveal_dict(observe_reveal(f, l, s, dt), l, f)
	l.free()
	return info

func go() -> void:
	section("A · 逐字渐进与完整文字不动")
	api_progressive()
	section("B · 两行换行位置与重绘不重置")
	api_wrap_and_redraw()
	section("C · 快速补全、减少动效、关闭与切换旧标签")
	api_finish_and_cleanup()
	section("D · 同句话不同人、标点与短镜头限时")
	api_role_punct_budget()
	section("E · tale_ribbon paint / tick_subtitle / finish_subtitle 复验")
	ribbon_integration()
	section("F · 主剧情一次点读完整句与输入接线核查")
	await tale_input_wiring()
	summary()
	quit(1 if faults else 0)

# ---------------------------------------------------------------------------
# A 逐字渐进
# ---------------------------------------------------------------------------
func api_progressive() -> void:
	var orig := ShaderMaterial.new()
	orig.shader = load("res://snow_street/subtitle_ink.gdshader")
	var l := make_label(260.0, 160.0)
	l.material = orig
	var s := "Bobo，你看见Yesbi了吗？我们一起去河边看看吧，带好小篮子！"
	# 前置条件：show_line 之前必须设置完整 label.text。
	l.text = s
	var f := Flow.new()
	check(not f.is_revealing() and f.finish() == false, "新实例未启动时不处于 reveal，finish()=false")
	f.show_line(l, s, "Bibi", false)
	check(l.text == s, "show_line 前完整 label.text 保留全文")
	check(f.is_revealing(), "show_line 后进入 reveal")
	check(l.visible_characters_behavior == TextServer.VC_CHARS_AFTER_SHAPING, "使用 VC_CHARS_AFTER_SHAPING 保证折行固定")
	check(l.material != orig and l.material != null and l.material.shader != null, "挂上逐字淡入 shader 材质")
	check(l.visible_characters >= 1 and l.visible_characters < s.length(), "首帧只放行部分字（%d/%d）" % [l.visible_characters, s.length()])

	var b0 := all_bounds(l, s)
	var size0 := l.size
	var info := observe_reveal(f, l, s, 1.0 / 60.0)
	check(bool(info["monotonic"]) and int(info["first_vc"]) < s.length() and int(info["max_vc"]) > int(info["first_vc"]) and bool(info["ended_full"]), "每字渐进：可见字数单调增加 %d→%d→全文" % [int(info["first_vc"]), int(info["max_vc"])])
	check(bool(info["text_kept"]) and l.size == size0, "渐进全程 label.text 全文不动、控件尺寸不变")
	check(bool(info["bounds_fixed"]), "渐进全程逐字包围盒原位不动")
	check(bool(info["saw_partial"]) and bool(info["alpha_monotonic"]), "逐字淡入 alpha 平滑且从不回落")
	check(int(info["max_fade_count"]) <= 32, "shader 淡入槽位不超过 32（实测 %d）" % int(info["max_fade_count"]))
	check(bool(info["ended_full"]) and l.material == orig and f.finish() == false, "自然完成恢复全文、还原原材质，finish()=false")
	check(bounds_same(b0, all_bounds(l, s)) and l.size == size0, "完成后排版仍然不变")
	l.free()

	# 单个汉字淡入时长 0.13~0.17s，alpha 从 0 平滑升到 1。
	var l1 := make_label(80.0, 60.0)
	l1.text = "你"
	var f1 := Flow.new()
	f1.show_line(l1, "你", "Nobi", false)
	var first_seen := -1.0
	var full_seen := -1.0
	var t := 0.0
	var dt := 1.0 / 240.0
	var b1 := all_bounds(l1, "你")
	while t < 1.0 and f1.is_revealing():
		f1.tick(dt)
		t += dt
		var a := alpha_at(l1, 0, b1)
		if a > 0.001 and first_seen < 0.0:
			first_seen = t
		if a >= 0.999 and full_seen < 0.0:
			full_seen = t
		if l1.material == null:
			break
	check(first_seen >= 0.0 and full_seen > first_seen and 0.12 <= full_seen - first_seen and full_seen - first_seen <= 0.17, "单字淡入时长在 0.13~0.17s（实测 %.3fs）" % (full_seen - first_seen))
	l1.free()

# ---------------------------------------------------------------------------
# B 两行换行与重绘
# ---------------------------------------------------------------------------
func api_wrap_and_redraw() -> void:
	var l := make_label(560.0, 160.0)
	l.text = LONG_TWO_LINES
	await process_frame # 等 Label 完成一次真实折行度量
	var ys0 := wrap_y_keys(l, LONG_TWO_LINES)
	check(ys0.size() == 2, "长句在固定宽度下排成两行（实测 %d 行）" % ys0.size())
	var b0 := all_bounds(l, LONG_TWO_LINES)
	var first_row := 0
	for i in LONG_TWO_LINES.length():
		if (b0[i] as Rect2).position.y > ys0[0] + 1.0:
			first_row = i
			break
	check(first_row > 0 and first_row < LONG_TWO_LINES.length(), "两行换行位置固定（第 %d 字起换到第二行）" % first_row)
	var f := Flow.new()
	f.show_line(l, LONG_TWO_LINES, "Bobo", false)
	var info := observe_reveal(f, l, LONG_TWO_LINES, 1.0 / 60.0)
	check(bool(info["monotonic"]) and bool(info["text_kept"]) and bool(info["bounds_fixed"]) and bool(info["ended_full"]), "两行逐字渐进不回退、换行位置不动、全文保留")
	check(wrap_y_keys(l, LONG_TWO_LINES) == ys0, "两行渐进完成后换行位置与首帧一致")
	# 同一句同角色重复 paint（重绘）不重置进度：直接使用干净的标签与 Flow 实例。
	var lr := make_label(560.0, 160.0)
	await process_frame
	lr.text = LONG_TWO_LINES
	var fr := Flow.new()
	fr.show_line(lr, LONG_TWO_LINES, "Bobo", false)
	fr.tick(0.04)
	var vc_mid := lr.visible_characters
	check(vc_mid > 1, "重绘前已进入渐进（vc=%d）" % vc_mid)
	fr.show_line(lr, LONG_TWO_LINES, "Bobo", false)
	check(fr.is_revealing() and lr.visible_characters >= vc_mid and lr.visible_characters < LONG_TWO_LINES.length(), "同句同角色重复 show_line（重绘）不重置 %d→%d" % [vc_mid, lr.visible_characters])
	# 正在渐进时改变控件尺寸（重新折行）并继续 tick，不回退。
	lr.size = Vector2(600.0, 160.0)
	fr.show_line(lr, LONG_TWO_LINES, "Bobo", false)
	await process_frame
	fr.tick(0.02)
	check(fr.is_revealing() and lr.visible_characters >= vc_mid, "尺寸变化后的重绘不重置进度")
	fr.finish()
	lr.free()
	l.free()

# ---------------------------------------------------------------------------
# C 快速补全 / 减少动效 / 清理
# ---------------------------------------------------------------------------
func api_finish_and_cleanup() -> void:
	var orig := ShaderMaterial.new()
	var l := make_label(300.0, 150.0)
	l.material = orig
	var s := "Nobi，晚饭你那份也归我啦？"
	l.text = s
	var f := Flow.new()
	f.show_line(l, s, "Bibi", false)
	f.tick(0.06)
	check(f.is_revealing() and l.visible_characters < s.length(), "快速补全前确在渐进")
	check(f.finish() == true, "渐进中 finish() 返回 true")
	check(not f.is_revealing() and l.visible_characters == -1 and l.material == orig, "finish() 立刻补全全文并还原材质")
	check(f.finish() == false, "重复 finish() 返回 false")
	f.show_line(l, s, "Bibi", false)
	check(not f.is_revealing() and l.visible_characters == -1, "同句同人完成后重绘不回退")

	# reduced 立刻显示，无临时材质、无 reveal。
	var lr := make_label(300.0, 150.0)
	lr.text = s
	var fr := Flow.new()
	fr.show_line(lr, s, "Nobi", true)
	check(not fr.is_revealing() and lr.visible_characters == -1 and lr.material == null, "reduced=true 首帧立刻显示全文，不挂材质")
	fr.show_line(lr, s, "Nobi", false)
	check(not fr.is_revealing() and lr.visible_characters == -1, "reduced 已全文后同句同人不回退")
	fr.show_line(lr, s, "Bobo", false)
	check(fr.is_revealing() and lr.visible_characters < s.length(), "同句话换人后重新渐进")
	fr.tick(0.05)
	fr.show_line(lr, s, "Bobo", true)
	check(not fr.is_revealing() and lr.visible_characters == -1 and lr.material == null, "渐进中 reduced=true 立刻显示全文并清材质")
	lr.free()

	# 切换旧标签 / 关闭（隐藏或释放）/ 外部替换文本不残留。
	var l1 := make_label(300.0, 150.0)
	var l2 := make_label(300.0, 150.0)
	l1.material = orig
	l1.text = "第一句测试内容，Nobi 说给你听。"
	l2.text = "第二句测试内容，Bobo 说给你听。"
	var fc := Flow.new()
	fc.show_line(l1, l1.text, "Nobi", false)
	fc.tick(0.08)
	fc.show_line(l2, l2.text, "Nobi", false)
	check(l1.visible_characters == -1 and l1.material == orig and fc.is_revealing(), "切换标签后旧标签恢复全文与原材质，不残留")
	check(fc.is_revealing() and l2.visible_characters < l2.text.length(), "切换标签后新标签开始渐进")
	l2.hide()
	fc.tick(0.05)
	fc.finish()
	check(l2.visible_characters == -1 and l2.material == null, "关闭（隐藏）后补全并清理临时材质")
	l2.show()
	l1.free()
	l2.free()

	var l3 := make_label(300.0, 150.0)
	l3.text = "外部直接换上的新句子"
	var f3 := Flow.new()
	f3.show_line(l3, l3.text, "Nobi", false)
	f3.tick(0.05)
	l3.text = "另一句被外部改写的台词"
	f3.tick(0.05)
	check(not f3.is_revealing() and l3.visible_characters == -1 and l3.material == null and l3.text == "另一句被外部改写的台词", "外部替换文本时干净退出且不改 label.text")
	l3.free()

	var l4 := make_label(200.0, 120.0)
	l4.text = "标签释放检查"
	var f4 := Flow.new()
	f4.show_line(l4, l4.text, "Bibi", false)
	f4.tick(0.05)
	l4.free()
	f4.tick(0.1)
	check(not f4.is_revealing() and f4.finish() == false, "标签释放后 tick/finish/is_revealing 安全，不残留")
	l.free()

# ---------------------------------------------------------------------------
# D 同句话不同人、标点与短镜头限时
# ---------------------------------------------------------------------------
func api_role_punct_budget() -> void:
	var s := "等我敲完呀，Nobi，别把碗收走！"
	var l := make_label(340.0, 140.0)
	l.text = s
	var f := Flow.new()
	f.show_line(l, s, "Nobi", false)
	f.tick(0.05)
	var vc_a := l.visible_characters
	f.show_line(l, s, "Bobo", false)
	check(f.is_revealing() and l.visible_characters <= vc_a, "同句话不同人重新起句（话 + 角色共同决定）")
	check(l.text == s, "同句话不同人不改全文")
	f.finish()

	var plain := measure_reveal("今天天气很好我们出门散步", "Nobi")
	var comma := measure_reveal("今天天气很好，我们出门散步", "Nobi")
	var stop := measure_reveal("今天天气很好。我们出门散步", "Nobi")
	check(float(comma["time"]) > float(plain["time"]) + 0.12, "逗号带来额外停顿（%.3fs → %.3fs）" % [float(plain["time"]), float(comma["time"])])
	check(float(stop["time"]) > float(comma["time"]) + 0.05, "句末句号停顿长于逗号（%.3fs → %.3fs）" % [float(comma["time"]), float(stop["time"])])
	var latin := measure_reveal("abcdefghij", "Nobi")
	var cjk := measure_reveal("一二三四五六七八九十", "Nobi")
	check(float(latin["time"]) < float(cjk["time"]) * 0.7, "拉丁字母节奏快于汉字（%.3fs vs %.3fs）" % [float(latin["time"]), float(cjk["time"])])

	var shot := "Banban 慢吞吞地说：我们带 Yesbi、Bobo 和 Bibi 去山上看晚霞，好不好呀？顺便买两瓶橘子汽水！"
	for b in [2.5, 1.0, 0.4, 0.2, 0.05]:
		var lb := make_label(240.0, 160.0)
		lb.text = shot
		var fb := Flow.new()
		fb.show_line(lb, shot, "Banban", false, b)
		var t := 0.0
		var dt := 1.0 / 120.0
		var guard := 0
		while fb.is_revealing() and t < b + 2.0 and guard < 4000:
			fb.tick(dt)
			t += dt
			guard += 1
		check(t <= b + dt + 0.0005, "短镜头限时 budget=%.2f 内完成（实测 %.3fs，步长 %.4fs）" % [b, t, dt])
		check(not fb.is_revealing() and lb.text == shot and lb.visible_characters == -1 and lb.material == null, "budget=%.2f 完成后全文可见、无材质残留" % b)
		fb.show_line(lb, shot, "Banban", false, b)
		check(not fb.is_revealing() and lb.visible_characters == -1, "budget=%.2f 同句同人重绘不回退" % b)
		lb.free()

# ---------------------------------------------------------------------------
# E 实际 tale_ribbon 复验
# ---------------------------------------------------------------------------
func ribbon_request(tale_ribbon, speaker: int, text: String, primary: String = "下一句", mode: String = "talk", soft: bool = false) -> void:
	tale_ribbon.paint({
		"speaker": speaker, "text": text, "primary": primary, "mode": mode,
		"soft": soft, "chapter": "和大家商量晚饭", "date": "12 月 24 日", "badge": "轮到你啦",
	})

func ribbon_integration() -> void:
	var ribbon := preload("res://snow_street/tale_ribbon.gd").new()
	ribbon.name = "StoryLetter"
	root.add_child(ribbon)
	ribbon.setup(null)
	ribbon.show()
	await process_frame # 真实一帧排版度量后，长句按纸签宽度折成两行

	ribbon_request(ribbon, 0, LONG_TWO_LINES)
	var lbl: Label = ribbon._text_label
	var ys := wrap_y_keys(lbl, LONG_TWO_LINES)
	check(lbl.text == LONG_TWO_LINES and ys.size() == 2, "paint 后真实纸签正文两行全文保留（实测 %d 行）" % ys.size())
	check(ribbon._subtitle.is_revealing() and lbl.visible_characters > 0 and lbl.visible_characters < LONG_TWO_LINES.length(), "paint 后立刻开始逐字渐进")
	var bounds0 := all_bounds(lbl, LONG_TWO_LINES)
	var mono := true
	var fade_seen := false
	var prev_vc := lbl.visible_characters
	var guard := 0
	while ribbon._subtitle.is_revealing() and guard < 4000:
		ribbon.tick_subtitle(1.0 / 60.0)
		guard += 1
		var vc := lbl.visible_characters
		if vc != -1 and vc < prev_vc:
			mono = false
		prev_vc = vc
		if lbl.material != null and int(lbl.material.get_shader_parameter("fade_count")) > 0:
			fade_seen = true
		if lbl.text != LONG_TWO_LINES or not bounds_same(bounds0, all_bounds(lbl, LONG_TWO_LINES)):
			mono = false
	check(mono and fade_seen and lbl.visible_characters == -1 and not ribbon._subtitle.is_revealing(), "tick_subtitle 驱动两行逐字渐进、全文与换行不动直至完成")
	check(lbl.material == null and lbl.visible_characters == -1 and wrap_y_keys(lbl, LONG_TWO_LINES) == ys, "完成后纸签临时材质已清、全文可见、换行位置未变")

	# 点一次先读完整句：finish_subtitle 在可见时返回 true 并立刻显示全文。
	ribbon_request(ribbon, 1, LONG_TWO_LINES)
	check(ribbon._subtitle.is_revealing() and lbl.visible_characters < LONG_TWO_LINES.length(), "新一句开始渐进")
	check(ribbon.finish_subtitle() == true, "点一次 finish_subtitle() 返回 true")
	check(not ribbon._subtitle.is_revealing() and lbl.visible_characters == -1 and lbl.text == LONG_TWO_LINES, "点一次先读完整句，全文立刻可见")
	check(ribbon.finish_subtitle() == false, "已完成再次 finish_subtitle() 返回 false")
	check(ribbon.subtitle_hit(ribbon.get_global_transform_with_canvas() * (lbl.position + lbl.size * 0.5)), "字幕正文命中区域可用（供点击补全）")

	# 减少动效：paint(soft=true) 立刻显示全文。
	ribbon_request(ribbon, 2, LONG_TWO_LINES, "下一句", "talk", true)
	check(not ribbon._subtitle.is_revealing() and lbl.visible_characters == -1 and lbl.material == null, "soft=true 时 paint 立刻显示全文")
	# 非 talk / 旁白直接显示。
	ribbon_request(ribbon, -1, "跟着大家走", "直接过去", "walk")
	check(not ribbon._subtitle.is_revealing() and lbl.visible_characters == -1, "walk 模式与旁白直接显示全文")
	# 纸签隐藏时不推进、不返回补全。
	ribbon_request(ribbon, 3, "我也去！这回我拿俩袋子，谁也别惦记我的帽子了。")
	check(ribbon._subtitle.is_revealing(), "隐藏前正在渐进")
	ribbon.hide()
	ribbon.tick_subtitle(0.5)
	check(ribbon.finish_subtitle() == false and ribbon._subtitle.is_revealing(), "纸签隐藏时 tick_subtitle 不推进、finish_subtitle 不生效")
	ribbon.show()
	check(ribbon.finish_subtitle() == true and lbl.visible_characters == -1, "重新显示后可完成该句")

	# 重绘：同句同人重复 paint 不重置进度。
	ribbon_request(ribbon, 0, LONG_TWO_LINES)
	ribbon.tick_subtitle(0.08)
	var vc := lbl.visible_characters
	ribbon_request(ribbon, 0, LONG_TWO_LINES)
	check(ribbon._subtitle.is_revealing() and lbl.visible_characters >= vc, "纸签重复 paint 重绘不重置进度")
	ribbon.finish_subtitle()

	# 同句话不同人、切换新句不残留。
	ribbon_request(ribbon, 0, LONG_TWO_LINES)
	ribbon.tick_subtitle(0.06)
	ribbon_request(ribbon, 4, LONG_TWO_LINES)
	check(ribbon._subtitle.is_revealing(), "同句话换说话人重新起句")
	ribbon.finish_subtitle()
	ribbon_request(ribbon, 0, "Nobi，等一下呀，我还没把胡萝卜装好呢……")
	check(ribbon._subtitle.is_revealing() and lbl.text == "Nobi，等一下呀，我还没把胡萝卜装好呢……", "切换新句后重新渐进且全文保留")
	ribbon.finish_subtitle()
	ribbon.free()

# ---------------------------------------------------------------------------
# F 主剧情输入接线核查
# ---------------------------------------------------------------------------
func boot_life() -> void:
	var err: Error = change_scene_to_packed(LIFE)
	if err != OK:
		check(false, "切换 life.tscn 失败", str(err))
		return
	for i in 8:
		await process_frame
		if current_scene != null:
			break
	app = current_scene
	app.set_process(false)
	app.user_save = "user://snow_subtitle_flow_slot_%d.cfg" % OS.get_process_id()
	app.ui.motion_off = false # 真实柔和动效路径（headless 下不自动变精简）
	app.eve.audio = false
	app.tick(0.0)
	app._update_view()
	app.ui.render()
	await process_frame

func tale_input_wiring() -> void:
	await boot_life()
	if app == null or not ("tale" in app) or app.tale.paper == null:
		untested.append("life.tscn 未就绪或 tale.paper 缺失，主剧情接线未测")
		return
	var tale = app.tale
	var paper = tale.paper
	# 若标题层激活，点开始进主线（按 snow_player_start 的正式首启链路）。
	if "title" in app and app.title != null and app.title.active:
		await click_center(app.title.panel.start)
		await process_frame
	# 首启登记卡按正式链路提交，使主界面 HUD 可见、纸签可被点击。
	if "welcome" in app and app.welcome != null and app.welcome.active:
		app.welcome.panel.edit.text = "验收员"
		app.welcome.panel.enter.pressed.emit()
		await process_frame
		await process_frame
	check(app.tale.guiding() and app.ui.visible, "主剧情已接管且主界面可见（tale.guiding()）")
	check(paper.visible and paper._mode == "talk", "开局显示 talk 字幕纸签")
	var lbl: Label = paper._text_label
	var line0: String = tale.current[1]
	check(lbl.text == line0, "主剧情首句完整文字写入 label.text：" + line0)
	check(paper._subtitle.is_revealing() and lbl.visible_characters > 0 and lbl.visible_characters < line0.length(), "主剧情首句逐字渐进中")
	# 输入事件接入核查：点一次先读完整句、再点下一句。
	var wired := false
	for path: String in ["life.gd", "tale.gd", "tale_ribbon.gd", "eve_stage.gd", "life_menu.gd"]:
		var p: String = "res://snow_street/" + path
		if FileAccess.file_exists(p) and FileAccess.get_file_as_string(p).contains("finish_subtitle"):
			wired = true
	check(wired, "输入事件已接入 finish_subtitle（点一次先读完整句）")
	if not wired:
		untested.append("实际键盘/鼠标/触控二次验收：输入事件尚未接入 finish_subtitle，按约定先交回主会话补做")
		print("HANDBACK: 主剧情输入接线未接入，键盘鼠标触控二次验收待补")
	else:
		var at: Vector2 = lbl.get_global_transform_with_canvas() * (lbl.size * 0.5)
		var mv := InputEventMouseMotion.new()
		mv.position = at
		mv.global_position = at
		root.push_input(mv, true)
		var dn := InputEventMouseButton.new()
		dn.button_index = MOUSE_BUTTON_LEFT
		dn.pressed = true
		dn.position = at
		dn.global_position = at
		dn.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(dn, true)
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		up.position = at
		up.global_position = at
		root.push_input(up, true)
		await process_frame
		check(not paper._subtitle.is_revealing() and lbl.visible_characters == -1, "点一次先读完整句")
		check(tale.st.line == 0, "第一次点不翻到下一句")
		await click_center(paper.primary)
		check(tale.st.line == 1, "再点翻到下一句")
		# 翻句后由主剧情时钟驱动渐进（本次测试手动关掉 app.set_process(false)）。
		tale.render(app.ui)
		await process_frame
		tale.step(0.04)
		check(paper._subtitle.is_revealing() and lbl.visible_characters > 0 and lbl.visible_characters < lbl.text.length(), "下一句在剧情时钟下开始渐进")
		# 点正文先补全该句，再点继续翻句。
		await click_center(lbl)
		check(not paper._subtitle.is_revealing() and lbl.visible_characters == -1 and tale.st.line == 1, "第二句点一次先读完整句不翻行")
		await click_center(paper.primary)
		check(tale.st.line == 1, "刚换的新句不响应紧接着的第二次点击")
		tale.step(0.28)
		await click_center(paper.primary)
		tale.render(app.ui)
		await process_frame
		check(tale.st.line == 2 and paper._subtitle.is_revealing(), "再点进入第三句并开始渐进")
	# 剧情时钟驱动 tick_subtitle 的接线核查。
	var clock_wired := false
	for path in ["life.gd", "tale.gd"]:
		var src2 := FileAccess.get_file_as_string("res://snow_street/" + path)
		if src2.contains("tick_subtitle"):
			clock_wired = true
	check(clock_wired, "剧情时钟已接入 tick_subtitle(dt)")
	if not clock_wired:
		untested.append("剧情时钟 tick_subtitle(dt) 未接入，主剧情实时渐进待补")
	app.queue_free()
	await process_frame
	app = null

func click_center(c: Control) -> void:
	var at: Vector2 = c.get_global_transform_with_canvas() * (c.size * 0.5)
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	root.push_input(mv, true)
	var dn := InputEventMouseButton.new()
	dn.button_index = MOUSE_BUTTON_LEFT
	dn.pressed = true
	dn.position = at
	dn.global_position = at
	dn.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(dn, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = at
	up.global_position = at
	root.push_input(up, true)
	await process_frame

func summary() -> void:
	print("SNOW_SUBTITLE_FLOW ", checks, " checks, ", faults, " failures")
	for item in untested:
		print("UNTESTED ", item)
	var f := FileAccess.open("user://snow_subtitle_flow_result.txt", FileAccess.WRITE)
	if f != null:
		f.store_line("SNOW_SUBTITLE_FLOW %d checks, %d failures" % [checks, faults])
		f.store_line("user:// = %s" % OS.get_user_data_dir())
		for item in failures:
			f.store_line("FAIL " + item)
		for item in untested:
			f.store_line("UNTESTED " + item)
		f.close()
