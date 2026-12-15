extends SceneTree

## Godot 实机渲染预览，运行时需要图形设备。图片只保存到本地 builds。
const Lab = preload("res://lab/lab.tscn")


func _initialize() -> void:
	_capture.call_deferred()


func _save(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var filename := "res://builds/%s.png" % label
	var status := root.get_texture().get_image().save_png(filename)
	if status != OK:
		push_error("无法保存 " + filename)


func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds"))
	root.size = Vector2i(1280,800)
	var lab := Lab.instantiate()
	lab.picker.settings_path = ""
	root.add_child(lab)
	lab.set_process(false)
	await process_frame
	await process_frame
	lab.seek(23)
	await _save("训练场")
	lab.action_button.pressed.emit()
	await _save("训练场动作菜单")
	var input := InputEventKey.new()
	input.pressed = true
	input.unicode = "睡".unicode_at(0)
	root.push_input(input,true)
	await process_frame
	await _save("训练场搜索")
	lab.picker.close()
	lab.turn(Vector2.RIGHT)
	lab.choose("run")
	lab._toggle("sync")
	lab.seek(5)
	await _save("斜侧跑步")
	lab._toggle_view()
	lab.choose("cheer")
	lab.seek(23)
	await _save("欢呼")
	lab.select_hero(2)
	lab.turn(Vector2.LEFT)
	lab.choose("walk")
	lab.seek(2)
	await _save("垂耳近看")
	lab._toggle_view()
	lab.select_hero(4)
	await _save("Yesbi")
	lab.reset()
	lab.toggles.sync.pressed.emit()
	lab.choose("eat")
	lab.seek(14)
	await _save("训练场日常")
	lab._toggle_view()
	lab.seek(28)
	lab._zoom_by(1)
	await _save("饼干近看")
	lab.select_hero(4)
	lab.choose("wonder")
	lab.seek(22)
	await _save("Yesbi歪头")
	lab.choose("nap")
	lab.seek(44)
	await _save("Yesbi倒头睡")
	lab._toggle_view()
	await _save("训练场午睡")
	quit()
