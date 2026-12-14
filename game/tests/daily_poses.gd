extends SceneTree

## 渲染训练场实际角色，输出日常动作的五人对照图。可带 --dressed 检查穿搭。
const Friend = preload("res://actor/actor.tscn")
const Actor = preload("res://actor/actor.gd")
const SAMPLES := {"nod": 7, "shake": 14, "wonder": 22, "clap": 16,
	"heart": 20, "yawn": 27, "doze": 35, "eat": 28, "nap": 41}
const OUT := "res://builds/"
var board := SubViewport.new()
var font := SystemFont.new()


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var dressed := "--dressed" in OS.get_cmdline_user_args()
	var eating := "--eat" in OS.get_cmdline_user_args()
	var napping := "--nap" in OS.get_cmdline_user_args()
	var revised := "--revised" in OS.get_cmdline_user_args()
	var actions := ["shake", "wonder", "clap", "heart", "nap"] if revised else SAMPLES.keys()
	var samples := [0, 11, 17, 29, 34, 52, 63] if eating else actions.map(func(k): return SAMPLES[k])
	var labels := ["待机", "捧好", "咬一口", "鼓腮", "嚼一嚼", "吃完", "好吃"]
	if napping:
		samples = [0, 11, 18, 25, 43, 79, 88]
		labels = ["准备", "犯困", "闭眼", "入睡", "熟睡", "睡醒", "起身"]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	board.size = Vector2i(samples.size() * 260, 1350)
	board.msaa_2d = Viewport.MSAA_4X
	board.disable_3d = true
	board.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(board)
	var bg := ColorRect.new()
	bg.color = Color("f6f8f1")
	bg.size = board.size
	board.add_child(bg)
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC"])
	font.font_weight = 700
	for col in samples.size():
		var key: String = "nap" if napping else ("eat" if eating else actions[col])
		if eating and col == 0:
			key = "idle"
		var entry: Dictionary = Actor.CLIPS[key] if key == "idle" else Actor.Daily.CLIPS[key]
		var title := Label.new()
		title.text = labels[col] if eating or napping else entry.title
		if not napping and key == "nap":
			title.text = "趴睡 / 倒头睡"
		title.position = Vector2(260 * col, 16)
		title.size = Vector2(260, 40)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_override("font", font)
		title.add_theme_font_size_override("font_size", 25)
		title.add_theme_color_override("font_color", Color("265a53"))
		board.add_child(title)
		for i in Actor.HEROES.size():
			var f := Friend.instantiate()
			board.add_child(f)
			f.set_hero(Actor.HEROES[i])
			f.position = Vector2(130 + col*260, 301 + i*257)
			f.scale = Vector2.ONE * (0.92 if dressed else 0.99)
			f.sample(key, float(samples[col]) / entry.frames, dressed, dressed, false)
	await process_frame
	await RenderingServer.frame_post_draw
	var file := OUT + ("日常动作穿搭.png" if dressed else "日常动作.png")
	if eating:
		file = OUT + "吃东西.png"
	elif napping:
		file = OUT + "趴睡分解.png"
	elif revised:
		file = OUT + "五个动作调整.png"
	var result := board.get_texture().get_image().save_png(file)
	if result == OK and eating:
		result = await _compare_cheeks()
	quit(result)


func _compare_cheeks() -> Error:
	for child in board.get_children():
		child.queue_free()
	await process_frame
	board.size = Vector2i(1650, 698)
	var bg := ColorRect.new()
	bg.color = Color("f6f8f1")
	bg.size = board.size
	board.add_child(bg)
	for row in 2:
		var title := Label.new()
		title.text = "待机" if row == 0 else "鼓腮"
		title.position = Vector2(26, row * 340 + 145)
		title.add_theme_font_override("font", font)
		title.add_theme_font_size_override("font_size", 26)
		title.add_theme_color_override("font_color", Color("265a53"))
		board.add_child(title)
		for i in Actor.HEROES.size():
			var f := Friend.instantiate()
			board.add_child(f)
			f.set_hero(Actor.HEROES[i])
			f.position = Vector2(251 + 309*i, 305 + row*340)
			f.scale = Vector2.ONE * 1.24
			if row == 0:
				f.sample("idle", 0, false, false, false)
			else:
				f.sample("eat", 30.0 / Actor.Daily.CLIPS.eat.frames, false, false, false)
	await process_frame
	await RenderingServer.frame_post_draw
	return board.get_texture().get_image().save_png(OUT + "轻微鼓腮对照.png")
