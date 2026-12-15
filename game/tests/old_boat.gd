extends SceneTree

## 无窗口检查旧船素材的状态与采样。构图、表情和音色仍需实机查看、试听。
const Sounds = preload("res://old_boat/sounds.gd")
const Story = preload("res://old_boat/story.gd")
const Props = preload("res://old_boat/props.gd")
const Lamp = preload("res://old_boat/lamp_pose.gd")
const Child = preload("res://old_boat/child.gd")
const Preview = preload("res://old_boat/preview.tscn")
const STEPS := 24
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		failed += 1


func _run() -> void:
	_check_sounds()
	await _check_props()
	_check_lamp()
	_check_child()
	await _check_preview()
	# 等待音频线程完成 stop 后的混音缓冲，避免最后两个播放实例随进程退出。
	await create_timer(0.15).timeout
	print("Old boat: ", checks, " checks, ", failed, " failed")
	quit(1 if failed else 0)


func _check_sounds() -> void:
	for key in ["river", "token", "glass", "creak","bell0","bell1","bell2"]:
		var sound := Sounds.make(key)
		check(sound != null and key in Sounds.KEYS, key + " 音效已登记且可生成")
		if sound == null:
			continue
		var pcm := sound.data
		check(sound.format == AudioStreamWAV.FORMAT_16_BITS and not sound.stereo and sound.mix_rate == 24000,
			key + " 使用 24 kHz、16 位单声道")
		check(not pcm.is_empty() and pcm.size() % 2 == 0, key + " 采样数据完整")
		var peak := 0
		for offset in range(0, pcm.size() - 1, 2):
			peak = maxi(peak, absi(pcm.decode_s16(offset)))
		check(peak > 0 and peak < 32767, key + " 有声音且未削波")
		if key == "river":
			check(sound.loop_mode == AudioStreamWAV.LOOP_FORWARD and sound.loop_begin == 0
				and sound.loop_end * 2 == pcm.size(), "河水从头到尾循环")
			check(is_equal_approx(sound.get_length(),16.0), "河水循环 16 秒")
			_check_river(pcm,sound.mix_rate)
			_check_water_levels(sound)
		else:
			check(sound.loop_mode == AudioStreamWAV.LOOP_DISABLED, key + " 播放一次")


func _check_river(pcm: PackedByteArray, rate: int) -> void:
	# 直接读采样。相邻采样的差分对尖锐高频很敏感，持续沙沙响的旧水声比值约为 0.44。
	var count := pcm.size() >> 1
	if count < rate: return
	var total := 0.0
	var changes := 0.0
	var previous := 0
	var edge_peak := 0
	var window := roundi(rate * 0.25)
	var edge := roundi(rate * 0.01)
	var energy := 0.0
	var sections := PackedFloat64Array()
	for i in count:
		var value := pcm.decode_s16(2 * i)
		var delta := value - previous
		previous = value
		changes += delta * delta
		total += value * value
		energy += value * value
		if i < edge or i >= count - edge: edge_peak = maxi(edge_peak,absi(value))
		if (i + 1) % window == 0:
			sections.append(energy)
			energy = 0.0
	var rms_db := linear_to_db(sqrt(total / count) / 32768.0)
	check(edge_peak < 8,"河水首尾各 10 毫秒平静，接缝不突跳")
	check(rms_db > -45 and rms_db < -34,"河水整体响度适合作为背景")
	check(changes < total * 0.05,"河水高频起伏受控")
	sections.sort()
	var tenth := floori(sections.size() * 0.1)
	check(sections[-1-tenth] > 16 * sections[tenth] and sections[tenth] > 0,
		"拍水与涓流的四分之一秒片段相差至少 12 dB")


func _check_water_levels(sound: AudioStreamWAV) -> void:
	var game := Story.new()
	game.photo_path = "res://builds/音量检查-%d.png" % Time.get_ticks_usec()
	root.add_child(game)
	game.set_process(false)
	var leader := game.party.leader
	var origin := leader.position
	check(not game._river.playing and not game._fx.playing,"河岸试玩默认静音")
	# 同一位置只读目标分贝，确认两岸、湖边和水车都能听见近水声。
	for point in [Story.SPOTS.enter,Story.SPOTS.bend,Vector2(-1270,1076),Story.SPOTS.mill]:
		leader.position = point
		var db := game._water_level()
		check(db >= -3 and db <= -1,"近水处的河声 "+str(point))
	leader.position = Story.SPOTS.orchard
	check(is_equal_approx(game._water_level(),-34.0),"苹果园远离水面")
	leader.position = origin
	var shore := game._water_level()
	check(shore > -10 and shore < -3,"出发点音量介于近岸和内陆之间")
	# 在 Dummy 驱动下检查真实播放器的初始值和逐帧变化，不等待声卡回放。
	game._sounds["river"] = sound
	game._audio()
	check(game._river.playing and is_equal_approx(game._river.volume_db,shore),"打开环境声即用所在地点的音量")
	game.world.board(true)
	check(is_zero_approx(game._water_level()),"甲板上不衰减")
	game._process(0.05)
	check(game._river.volume_db > shore and game._river.volume_db < 0,"登船后水声渐强")
	for i in 36: game._process(0.05)
	check(absf(game._river.volume_db) < 0.1,"甲板水声稳定")
	game.world.through_door()
	check(is_equal_approx(game._water_level(),-15.0),"进舱后隔着门帘听水声")
	game._process(0.05)
	check(game._river.volume_db > -15 and game._river.volume_db < -0.1,"进舱后水声渐弱")
	for i in 36: game._process(0.05)
	check(absf(game._river.volume_db + 15) < 0.1 and is_zero_approx(game._fx.volume_db),
		"舱内水声稳定，剧情音量不变")
	game._audio()
	check(not game._river.playing and not game._fx.playing,"关闭河岸声音")
	game.free()


func _check_props() -> void:
	var group := Node2D.new()
	root.add_child(group)
	for kind in ["jar", "cord", "bag", "letter", "token", "tray", "cake", "note", "book"]:
		var prop := Props.new(kind)
		group.add_child(prop)
		check(prop.kind == kind and prop.is_node_ready(), "道具可挂入场景 " + kind)
	var jar: Props = group.get_child(0)
	var origin := jar.position
	for state in [[false, false], [true, false], [true, true], [true, false]]:
		jar.handled = state[0]
		jar.lit = state[1]
		await process_frame
		check(jar.handled == state[0] and jar.lit == state[1], "提手与亮灯状态可独立切换")
		check(jar.position.is_equal_approx(origin), "组装和点灯不挪动罐身")
	group.free()


func _check_lamp() -> void:
	var lamp := Lamp.new()
	root.add_child(lamp)
	var positions := PackedVector2Array()
	for i in STEPS + 1:
		var t := i / float(STEPS)
		lamp.sample(t)
		check(lamp.jar.handled and lamp.jar.lit == (t >= 0.5), "提灯和点亮时机 %d" % i)
		check(lamp.jar.position.is_finite(), "灯位有效 %d" % i)
		positions.append(lamp.jar.position)
	check(not positions[0].is_equal_approx(positions[STEPS / 2]), "Bibi 捧起罐子")
	for i in range(STEPS, -1, -1):
		var t := i / float(STEPS)
		lamp.sample(t)
		check(lamp.jar.position.is_equal_approx(positions[i]) and lamp.jar.lit == (t >= 0.5),
			"倒拖复现灯位与亮灭 %d" % i)
	lamp.free()


func _check_child() -> void:
	var child := Child.new()
	root.add_child(child)
	# 最后回到站立，检查上一段的物件是否留在画面上。
	for pose in ["stand", "write", "take", "show", "stand"]:
		var item: Node2D = child.token if pose == "take" else child.note
		var limit := 32.0 if pose == "take" else 45.0
		var first := Vector2.ZERO
		var moved := false
		for i in STEPS + 1:
			child.sample(pose, i / float(STEPS))
			var at := "%s 第 %d 次采样" % [pose, i]
			check(child.desk.visible == (pose == "write") and child.book.visible == (pose == "write"),
				at + " 只在写字时显示桌子和账本")
			check(child.token.visible == (pose == "take") and child.note.visible == (pose == "show"),
				at + " 木片和收条显隐正确")
			if pose == "write":
				var tip := child.book.transform.affine_inverse()*child.pen_tip
				check(Rect2(-80,-26,70,53).has_point(tip),at + " 笔尖在账本左页")
				for eye in [Vector2(-28,28),Vector2(28,28)]:
					var gaze := child.head_pose*child.gaze(eye)
					var center: Vector2 = child.head_pose*eye
					check(center.direction_to(gaze).dot(center.direction_to(child.pen_tip)) > 0.999,at + " 视线指向笔尖")
			check(absf(child.hand.x) <= 70 and absf(child._other.x) <= 70,at + " 圆手贴近身体")
			if pose in ["take", "show"]:
				check(item.position.distance_to(child.hand) < limit, at + " 道具贴近手心")
				if i == 0:
					first = item.position
				elif not item.position.is_equal_approx(first):
					moved = true
		if pose in ["take", "show"]:
			check(moved, pose + " 道具随手移动")
	child.free()


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	root.push_input(key,true)


func _move_lamp(point: Vector2) -> void:
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.pressed = pressed
		click.button_index = MOUSE_BUTTON_LEFT
		root.push_input(click,true)


func _check_preview() -> void:
	var panel = Preview.instantiate()
	root.add_child(panel)
	check(not panel._river.playing and not panel._effect.playing,"预览默认静音")
	var stage = panel.stage
	check(stage.valley != null and stage.valley.is_inside_tree(),"代码河岸可用")
	check(stage.page == 4 and stage.jar.lit and stage.child.note.visible,"启动显示六人合影")
	var counter := Vector2.ZERO
	for i in stage.TITLES.size():
		_key(KEY_1+i)
		check(stage.page == i,"数字键切到素材页 %d" % (i+1))
		panel._process(2.5)
		if i == 0:
			counter = stage.stand.position
			check(stage.child.token.visible,"看摊时接木片")
		if i == 1:
			check(not stage.jar.lit and not stage.jar.handled,"伙伴找到空罐")
		if i == 3:
			check(stage.stand.position == counter,"昼夜摊桌位置不变")
			check(stage.lost_token.position == stage.Boat.GAP,"木片落点在同一条板缝")
		if i == 5:
			check(stage.valley.night == 0,"上船时尚有夕阳")
		if i == 6:
			check(not stage.jar.handled and stage.pieces.has("cord"),"工具间罐子未系提手")
		if i == 7:
			check(stage.valley.night == 1 and stage.jar.lit,"离开时从岸边能看见灯")
	_key(KEY_3)
	panel._process(0.6)
	check(not stage.jar.lit,"聚光前保留空罐")
	panel._process(0.65)
	check(stage.jar.lit,"聚光点灯")
	_move_lamp(Vector2(770,471))
	check(stage.jar.global_position.is_equal_approx(Vector2(770,471)),"松手后能挪到桌边")
	_key(KEY_SPACE)
	check(not stage.jar.lit and stage.jar.global_position.x < 500,"重播还原手中罐子")
	_key(KEY_4)
	_move_lamp(Vector2(301,432))
	check(is_zero_approx(stage.lost_token.modulate.a),"灯离开后木片藏进暗处")
	_move_lamp(Vector2(923,498))
	check(is_equal_approx(stage.lost_token.modulate.a,1.0),"灯靠近后照出木片")
	_key(KEY_F2)
	check(not panel._bar.visible,"净屏")
	_key(KEY_ESCAPE)
	check(panel._bar.visible,"恢复选项")
	_key(KEY_M)
	await create_timer(0.1).timeout
	check(panel._river.playing,"启用环境声")
	_key(KEY_M)
	check(not panel._river.playing and not panel._effect.playing,"关闭全部预览声音")
	panel.free()
