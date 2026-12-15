extends SceneTree

## 导出实机布局对照。用同一帧比较站位和朝向。
const Lab = preload("res://lab/lab.tscn")


func _initialize() -> void:
	_capture.call_deferred()


func _save(title: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://builds/训练场-%s.png" % title
	if root.get_texture().get_image().save_png(path) != OK:
		push_error("保存失败 " + path)


func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds"))
	root.size = Vector2i(1280,800)
	var lab = Lab.instantiate()
	lab.picker.settings_path = ""
	root.add_child(lab)
	lab.set_process(false)
	await process_frame
	lab.seek(22)
	await _save("动作训练")
	lab.modes[1].pressed.emit()
	var test = lab.battle
	await process_frame
	if "--approach" in OS.get_cmdline_user_args():
		await _approach(test)
		quit()
		return
	if "--movie" in OS.get_cmdline_user_args():
		await _movie(test)
		quit()
		return
	test.seek(4)
	await _save("战斗预演")
	test.headings[0].pressed.emit()
	await _save("正面对照")
	test.headings[1].pressed.emit()
	test.heroes[1].pressed.emit()
	test.amounts[0].pressed.emit()
	test.choose("bump")
	var bump = test._segments[0]
	test.seek(bump.travel + bump.beat)
	await _save("近身盾击")
	test.action_button.pressed.emit()
	lab.picker.filter_buttons["战斗动作"].pressed.emit()
	await _save("战斗动作菜单")
	lab.picker.close()
	test.guides.pressed.emit()
	await _save("站位线")
	test.toggle_clean()
	await _save("净屏")
	test.toggle_clean()
	test.guides.pressed.emit()
	test.amounts[1].pressed.emit()
	test.choose("relay")
	test.seek(test._segments[3].start+21)
	await _save("轮流演示")
	quit()


func _movie(test) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://builds/训练场-预演帧"))
	var n := 0
	for shot in ["compare","relay","single","clean"]:
		var duration := 72
		match shot:
			"compare":
				test.headings[0].pressed.emit()
				test.seek(4)
			"relay":
				test.choose("relay")
				duration = test.count
			"single":
				test.select_hero(1)
				test.amounts[0].pressed.emit()
				test.guides.pressed.emit()
				test.choose("bump")
				duration = test.count * 2
				test._set_speed(1)
			"clean":
				test.toggle_clean()
				test._set_speed(2)
				test.choose("relay")
				duration = test.count
		for j in duration:
			if shot == "compare":
				if j == 36:
					test.headings[1].pressed.emit()
			else:
				test.frame = floori(j * test.SPEEDS[test.speed])
				test.refresh()
			await _save("预演帧/%04d" % n)
			n += 1
	print("Frames: ",n)


func _approach(test) -> void:
	# 先看单体盾击，再慢放三只中的指定目标，最后净屏看完整轮播。
	var folder := "res://builds/训练场-接近帧/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var number := 0
	test.select_hero(1)
	test._set_single(true)
	for i in 3:
		if i == 1:
			test._set_single(false)
			test.field.target = 0
		elif i == 2:
			test.field.target = 1
			test.toggle_clean()
		test._set_speed(1 if i==1 else 2)
		test.choose("relay" if i==2 else "bump")
		for j in range(test.count * (2 if i==1 else 1)):
			test.frame = floori(j * test.SPEEDS[test.speed])
			test.refresh()
			await process_frame
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_jpg(folder+"%04d.jpg"%number,0.98) != OK:
				push_error("预演帧导出失败")
				return
			number += 1
	print("Frames: ",number)
