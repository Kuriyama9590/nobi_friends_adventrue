extends SceneTree

## 把实际骨架采样在同一张图上，独立于训练场和输入。需要图形渲染器。
const Friend = preload("res://actor/actor.tscn")
const Actor = preload("res://actor/actor.gd")
const POSES := [
	["idle", 0.0, Vector2.DOWN], ["cheer", 0.64, Vector2.DOWN],
	["walk", 0.25, Vector2.DOWN], ["walk", 0.25, Vector2.UP],
	["walk", 0.0, Vector2.LEFT], ["walk", 0.0, Vector2.RIGHT],
	["run", 5.0/12, Vector2.DOWN], ["run", 5.0/12, Vector2.UP],
	["run", 5.0/12, Vector2.LEFT], ["run", 5.0/12, Vector2.RIGHT]
]


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var dressed := "--dressed" in OS.get_cmdline_user_args()
	var board := SubViewport.new()
	board.size = Vector2i(1900, 1090)
	board.disable_3d = true
	board.msaa_2d = Viewport.MSAA_4X
	board.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(board)
	var background := ColorRect.new()
	background.color = Color("f3f6ee")
	background.size = board.size
	board.add_child(background)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC"])
	for i in POSES.size():
		var pose: Array = POSES[i]
		var label := Label.new()
		label.add_theme_font_override("font",font)
		label.add_theme_font_size_override("font_size",19)
		label.add_theme_color_override("font_color",Color("20594f"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size = Vector2(190, 40)
		label.position = Vector2(190 * i, 10)
		label.text = ["待机", "欢呼", "走 · 正", "走 · 背", "走 · 左", "走 · 右",
			"跑 · 正", "跑 · 背", "跑 · 左", "跑 · 右"][i]
		board.add_child(label)
		for j in Actor.HEROES.size():
			var actor := Friend.instantiate()
			board.add_child(actor)
			actor.set_hero(Actor.HEROES[j])
			actor.position = Vector2(i * 190 + 95, j * 205 + 239)
			actor.scale = Vector2.ONE * (0.77 if dressed else 0.82)
			actor.sample(pose[0], pose[1], dressed, dressed, false, pose[2])
	await process_frame
	await RenderingServer.frame_post_draw
	var image := board.get_texture().get_image()
	var file := "res://builds/带穿搭.png" if dressed else "res://builds/五小只姿势.png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds"))
	var status := image.save_png(file)
	print("Saved ", file, " ", status)
	quit(status)
