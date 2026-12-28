extends SceneTree
## 平安夜五幕近景纸签 1~3 个选项自检（无头、Dummy、隔离 user://）。
## 运行：godot --headless --audio-driver Dummy --path game --script res://tests/snow_eve_three_choices.gd
## 需先把 APPDATA、LOCALAPPDATA、TEMP、TMP 指向 game/builds/verify/night-ribbon/ 下独立目录。

const Story = preload("res://snow_street/eve_story.gd")
const Ribbon = preload("res://snow_street/eve_ribbon.gd")
const Controls = preload("res://snow_street/eve_controls.gd")

const RESOLUTIONS := [
	Vector2i(1440, 648),
	Vector2i(1280, 720),
	Vector2i(2340, 1080),
	Vector2i(960, 720),
]
const BRANCH_WAITS := {
	"scarf/wait": 2,
	"star/choose": 2,
	"book/listen": 2,
	"photo/pick": 3,
	"midnight/ready": 3,
}

class FakeCam extends RefCounted:
	var size := 3.0

class FakeContact extends RefCounted:
	var last_screen := -1

class FakeGame extends RefCounted:
	var camera := FakeCam.new()
	var contact := FakeContact.new()

class FakeHud extends RefCounted:
	var ribbon
	var areas: Dictionary:
		get:
			return ribbon.areas

class FakeStage extends RefCounted:
	var story
	var hud := FakeHud.new()
	var game := FakeGame.new()
	var hot: Dictionary = {}
	var hud_hidden := false
	var paused := false
	var capturing := false
	var leaves := 0
	var redraws := 0
	var phone := true
	var tree: SceneTree
	func _init(ribbon_inst, tree_root: SceneTree) -> void:
		story = Story.new()
		hud.ribbon = ribbon_inst
		tree = tree_root
	func get_viewport() -> Viewport:
		return tree.root
	func redraw() -> void:
		redraws += 1
		if hud.ribbon != null and hud.ribbon.visible:
			hud.ribbon.paint({
				"title": "自检", "number": 4, "speaker": story.line()[0], "line": story.line()[1],
				"choices": story.choices(), "anchors": hot, "phone": phone,
				"paused": paused, "reduced": true,
			})
	func leave() -> void:
		leaves += 1
	func freeze(value: bool) -> void:
		paused = value

var checks := 0
var failures := 0
var ribbon
var controls
var stage
var choice_sets: Array = []


func _initialize() -> void:
	var user := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not user.contains("/game/builds/verify/"):
		printerr("请使用 --headless --audio-driver Dummy 并将隔离目录放在 game/builds/verify/ 下，当前 user://=", user)
		quit(2)
		return
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		return
	failures += 1
	printerr("FAIL ", label)


func drive(st, phase: String, limit := 3000) -> bool:
	for i in limit:
		if st.finished:
			return false
		if st.phase == phase:
			return true
		if st.phase == "hold":
			st.holding = false
		st.step(0.05)
	return st.phase == phase and not st.finished


func collect_real_choice_sets() -> void:
	for branch_key in BRANCH_WAITS:
		var parts: PackedStringArray = branch_key.split("/")
		var st = Story.new()
		st.begin(parts[0])
		check(drive(st, parts[1]), "真实状态机到达 " + branch_key)
		choice_sets.append({"label": branch_key, "choices": st.choices(), "speaker": st.line()[0], "line": st.line()[1], "num": Story.ORDER.find(parts[0]) + 1})
	# 采样五幕所有非空 choices() 阶段（含 1 项、2 项动作签）。
	var seen := {}
	for entry in choice_sets:
		seen[entry["label"]] = true
	for scene_name in Story.ORDER:
		for branch_index in 3:
			var st = Story.new()
			st.begin(scene_name)
			var guard := 0
			while not st.finished and guard < 6000:
				guard += 1
				var opts: Array = st.choices()
				if not opts.is_empty():
					var key: String = scene_name + "/" + st.phase
					if not seen.has(key):
						seen[key] = true
						choice_sets.append({"label": key, "choices": opts.duplicate(true), "speaker": st.line()[0], "line": st.line()[1], "num": Story.ORDER.find(scene_name) + 1})
					st.step(0.05)
					if st.waiting_for_choice():
						st.choose(opts[mini(branch_index, opts.size() - 1)][0])
				else:
					if st.phase == "hold":
						st.holding = false
					st.step(0.05)
	print("COLLECTED choice phase sets=", choice_sets.size())


func expected_map(raw: Array) -> Dictionary:
	var out := {}
	for item in raw:
		if item is Array and item.size() >= 2 and str(item[0]) != "" and not out.has(str(item[0])):
			out[str(item[0])] = str(item[1])
	return out


func paint_state(entry: Dictionary, choices_override, phone: bool, paused := false) -> void:
	ribbon.present(true)
	ribbon.paint({
		"title": "平安夜的标题", "number": entry.get("num", 4), "speaker": entry.get("speaker", "Banban"),
		"line": entry.get("line", "那谁按快门啊？"), "choices": choices_override, "anchors": {},
		"phone": phone, "paused": paused, "reduced": true, "remaining": 0.4, "time": 2.0, "seq": false,
	})


func find_matching_btn(cid: String, text: String) -> Button:
	if not ribbon.areas.has(cid):
		return null
	var r: Rect2 = ribbon.areas[cid]
	for btn in ribbon._choice_btns:
		if btn.visible and btn.text == text and r.position.distance_to(btn.position) < 0.05 and r.size.distance_to(btn.size) < 0.05:
			return btn
	return null


func check_layout(label: String, vs: Vector2, want: Dictionary, phone: bool, check_touch_h: bool) -> void:
	var screen_rect := Rect2(Vector2.ZERO, vs)
	var choice_rects: Array = []
	for cid in want:
		check(ribbon.areas.has(cid), label + " areas 包含选项 " + cid)
		var b: Button = find_matching_btn(cid, want[cid])
		check(b != null, label + " 存在可见且文案/命中框一致的按钮 " + cid + " text=" + str(want[cid]))
		if ribbon.areas.has(cid):
			var r: Rect2 = ribbon.areas[cid]
			check(screen_rect.encloses(r), label + " 按钮在画布内 " + cid + " " + str(r))
			choice_rects.append({"cid": cid, "rect": r})
			stage.hud_hidden = false
			stage.paused = false
			var picked: String = controls.pick(stage, r.get_center())
			check(picked == cid, label + " controls.pick 中心命中 " + cid + " 实得 " + picked)
			for corner in [r.position + Vector2(2, 2), Vector2(r.end.x - 2, r.position.y + 2), Vector2(r.position.x + 2, r.end.y - 2), r.end - Vector2(2, 2)]:
				check(controls.pick(stage, corner) == cid, label + " 边缘内点命中 " + cid)
	var visible_count := 0
	for btn in ribbon._choice_btns:
		if btn.visible:
			visible_count += 1
	check(visible_count == want.size() and choice_rects.size() == want.size(), label + " 可见按钮数一致 want=" + str(want.size()) + " got=" + str(visible_count))
	for i in choice_rects.size():
		var r1: Rect2 = choice_rects[i].rect
		check(not r1.intersects(ribbon._slip_rect), label + " 按钮不压正文纸签 " + choice_rects[i].cid)
		if ribbon._chapter_bg_rect.size.x > 0.0:
			check(not r1.intersects(ribbon._chapter_bg_rect), label + " 按钮不压章节签 " + choice_rects[i].cid)
		for j in range(i + 1, choice_rects.size()):
			var r2: Rect2 = choice_rects[j].rect
			check(not r1.intersects(r2), label + " 按钮互不重叠 %s/%s %s %s" % [choice_rects[i].cid, choice_rects[j].cid, str(r1), str(r2)])
		for top_key in ["return", "pause"]:
			if ribbon.areas.has(top_key):
				check(not r1.intersects(ribbon.areas[top_key]), label + " 按钮不压 " + top_key + " " + choice_rects[i].cid)
		if check_touch_h:
			var min_h := 46.0 if phone else 40.0
			check(r1.size.y >= min_h, label + " 触屏热区高度达标 %s h=%.2f want>=%.1f" % [choice_rects[i].cid, r1.size.y, min_h])
	for btn in ribbon._choice_btns:
		if not btn.visible:
			continue
		var fnt: Font = btn.get_theme_font("font")
		var fsz: int = btn.get_theme_font_size("font_size")
		var tw: float = fnt.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var sb: StyleBox = btn.get_theme_stylebox("normal")
		var avail_w: float = btn.size.x - float(sb.content_margin_left) - float(sb.content_margin_right) - float(sb.border_width_left) - float(sb.border_width_right)
		check(tw <= avail_w + 1.0, "按钮文字不裁切 text=%s tw=%.1f avail=%.1f btn_w=%.1f fs=%d" % [btn.text, tw, avail_w, btn.size.x, fsz])
	var allowed := {"return": true, "pause": true}
	for cid in want:
		allowed[cid] = true
	for k in ribbon.areas:
		check(allowed.has(k), label + " areas 无残留键 " + str(k))
	check(ribbon._root.mouse_filter == Control.MOUSE_FILTER_IGNORE, label + " 根控件不抢输入")
	for btn in ribbon._choice_btns:
		check(btn.mouse_filter == Control.MOUSE_FILTER_IGNORE, label + " 按钮控件不抢输入")


func expected_result(branch_key: String, cid: String) -> String:
	match branch_key + "/" + cid:
		"photo/pick/gap": return "center"
		"photo/pick/yesbi": return "catch"
		"photo/pick/banban": return "sit"
		"midnight/ready/bobo": return "hug"
		"midnight/ready/nobi": return "run"
		"midnight/ready/cheek": return "cheek"
	return ""


func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	ribbon = Ribbon.new()
	root.add_child(ribbon)
	controls = Controls.new()
	stage = FakeStage.new(ribbon, self)
	collect_real_choice_sets()

	for entry in choice_sets:
		var want := expected_map(entry["choices"])
		for res in RESOLUTIONS:
			root.size = res
			DisplayServer.window_set_size(res)
			await process_frame
			for phone in [false, true]:
				paint_state(entry, entry["choices"], phone)
				var label := "%s %dx%d phone=%s" % [entry["label"], res.x, res.y, str(phone)]
				check_layout(label, Vector2(res), want, phone, true)
				if entry["label"] in ["photo/pick", "midnight/ready"]:
					var info := []
					for cid in want:
						var rr: Rect2 = ribbon.areas.get(cid, Rect2())
						info.append("%s=%s fs=%d" % [cid, str(rr), ribbon._choice_btns[0].get_theme_font_size("font_size")])
					print("EVIDENCE ", label, " slip=", str(ribbon._slip_rect), " ", " | ".join(info))

	# 同一画面下切换 0/1/2/3 个选项，正文纸签与文字框位置尺寸完全不动。
	for res in RESOLUTIONS:
		root.size = res
		DisplayServer.window_set_size(res)
		await process_frame
		for phone in [false, true]:
			var base_entry := {"num": 4, "speaker": "Banban", "line": "那谁按快门啊？"}
			paint_state(base_entry, [], phone)
			var slip0: Rect2 = ribbon._slip_rect
			var line0 := Rect2(ribbon._line_label.position, ribbon._line_label.size)
			var speaker0: Rect2 = ribbon._speaker_bg_rect
			for sample in choice_sets:
				paint_state(base_entry, sample["choices"], phone)
				var n := expected_map(sample["choices"]).size()
				check(ribbon._slip_rect.is_equal_approx(slip0), "正文纸签 rect 不随选项数跳动 %s n=%d %s -> %s" % [str(res), n, str(slip0), str(ribbon._slip_rect)])
				check(Rect2(ribbon._line_label.position, ribbon._line_label.size).is_equal_approx(line0), "正文 Label 不跳 %s n=%d" % [str(res), n])
				check(ribbon._speaker_bg_rect.is_equal_approx(speaker0), "名字牌不跳 %s n=%d" % [str(res), n])
			paint_state(base_entry, [], phone)
			check(ribbon._slip_rect.is_equal_approx(slip0), "选项消失后正文纸签复位 " + str(res))

	# 极端/兜底输入：4 项截断为 3、重复 id 去重、空文字回退、长文案不重叠。
	var synthetic := [
		["a", "第一个选项文字稍长一些"],
		["b", "第二个选项文字也要放得下"],
		["c", "第三个选项文字绝不省略或裁切"],
		["d", "第四项不进 areas"],
		["a", "重复 id"],
		["", "空 id 忽略"],
	]
	for res in RESOLUTIONS:
		root.size = res
		DisplayServer.window_set_size(res)
		await process_frame
		paint_state({"num": 2, "speaker": "", "line": "测试"}, synthetic, true)
		check_layout("长文案合成", Vector2(res), {"a": "第一个选项文字稍长一些", "b": "第二个选项文字也要放得下", "c": "第三个选项文字绝不省略或裁切"}, true, true)
		check(not ribbon.areas.has("d"), "第 4 项不写入 areas")
		paint_state({"num": 2, "speaker": "", "line": "测试"}, [["solo", ""]], true)
		check(ribbon.areas.has("solo") and ribbon._choice_btns[0].text == "solo", "空文案回退为 id 可见")
		ribbon.present(false)
		check(ribbon.areas.is_empty(), "present(false) 清空 areas")
		ribbon.present(true)
		check(not ribbon.areas.has("solo"), "present(true) 不恢复旧 areas 直到下次 paint")

	# 真实输入链路：对 3 项分支的每个按钮做鼠标与触屏点按（按中心松手），确认提交到对应分支。
	for branch_key in ["photo/pick", "midnight/ready"]:
		var parts: PackedStringArray = branch_key.split("/")
		var probe = Story.new()
		probe.begin(parts[0])
		drive(probe, parts[1])
		for item in probe.choices():
			var cid: String = item[0]
			for use_touch in [false, true]:
				root.size = Vector2i(1440, 648)
				DisplayServer.window_set_size(Vector2i(1440, 648))
				await process_frame
				stage.story.begin(parts[0])
				drive(stage.story, parts[1])
				stage.paused = false
				stage.hud_hidden = false
				stage.phone = true
				stage.redraw()
				var at: Vector2 = (ribbon.areas[cid] as Rect2).get_center()
				if use_touch:
					var down_t := InputEventScreenTouch.new()
					down_t.index = 0
					down_t.position = at
					down_t.pressed = true
					controls.command(stage, down_t)
					check(stage.story.result == "", "按下未提前提交 " + branch_key + "/" + cid)
					var up_t := InputEventScreenTouch.new()
					up_t.index = 0
					up_t.position = at
					up_t.pressed = false
					controls.command(stage, up_t)
				else:
					var down_m := InputEventMouseButton.new()
					down_m.button_index = MOUSE_BUTTON_LEFT
					down_m.position = at
					down_m.pressed = true
					controls.command(stage, down_m)
					check(stage.story.result == "", "鼠标按下未提前提交 " + branch_key + "/" + cid)
					var up_m := InputEventMouseButton.new()
					up_m.button_index = MOUSE_BUTTON_LEFT
					up_m.position = at
					up_m.pressed = false
					controls.command(stage, up_m)
				check(stage.story.result == expected_result(branch_key, cid), "按钮松手提交分支 %s 点击 %s 得 %s 期望 %s" % [branch_key, cid, stage.story.result, expected_result(branch_key, cid)])
				check(not ribbon.areas.has(cid), "选择提交后按钮 areas 立即清除 " + cid)

	# 画布缩放模式 canvas_items + EXPAND 的宽屏画布（如 1777.78×800）也检查一遍。
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	for res in RESOLUTIONS:
		root.size = res
		DisplayServer.window_set_size(res)
		await process_frame
		await process_frame
		var vs := root.get_visible_rect().size
		for entry in choice_sets:
			paint_state(entry, entry["choices"], true)
			check_layout("canvas_items " + str(res) + " vs=" + str(vs) + " " + entry["label"], vs, expected_map(entry["choices"]), true, false)

	print("SNOW_EVE_THREE_CHOICES checks=", checks, " failures=", failures)
	ribbon.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
