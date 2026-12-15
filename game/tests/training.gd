extends SceneTree

## 无窗口回归检查。通过训练场的实际按钮、键盘事件和动作采样验证切换。
const Lab = preload("res://lab/lab.tscn")
const Actor = preload("res://actor/actor.gd")
const Gait = preload("res://actor/gait.gd")
const Yard = preload("res://world/yard.gd")
var lab = Lab.instantiate()
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error(message)
		failed += 1


func _key(code: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.shift_pressed = shift
	event.pressed = true
	lab._unhandled_key_input(event)


func _click(at: Vector2, run := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = lab.yard.transform * at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.shift_pressed = run
	lab._stage_input(event)


func _run() -> void:
	lab.picker.settings_path = ""
	root.add_child(lab)
	lab.set_process(false)
	await process_frame
	check(lab.yard.actors.size() == 5, "缺少伙伴")
	# 节点缩放由 Vector2 以单精度保存，0.705 / 0.94 的结果会略小于 0.75。
	check(is_equal_approx(lab.yard.actors[3].scale.y / lab.yard.actors[0].scale.y, 0.75), "Banban 身高")
	for i in Actor.HEROES.size():
		lab.hero_buttons[i].pressed.emit()
		var friend = lab.yard.actors[i]
		check(friend.hero == Actor.HEROES[i] and lab.actor.hero == friend.hero, "角色选择")
		check(lab.choices.has("cast") == (i != 4) and lab.choices.has("find") == (i==4), "动作列表")
		_key(KEY_H)
		_key(KEY_F)
		for d in Actor.DIRECTIONS.size():
			var direction: Vector2 = Actor.DIRECTIONS[d]
			lab.direction_buttons[d].pressed.emit()
			for key in ["walk","run","idle","jump"]:
				lab.choose(key)
				for j in lab.total():
					lab.seek(j)
					if i == 2 and direction.x != 0:
						check(is_zero_approx(friend.head.rotation), "Bibi 斜侧眉眼保持水平")
					check(friend.facing == direction and friend.body.transform.is_finite(), "骨架与朝向")
					check(friend.rig.transform.x.x == (-1.0 if d == 1 else 1.0),"朝向镜像累积")
					check(friend.crown.get_node("Headwear").cel == "hat" and friend.neck.get_node("Scarf").visible,"换装保持")
					if key == "run":
						check((friend._lift > 0.01) == (j in [5,11]),"跑步腾空时机")
					if key == "walk":
						check(friend._lift == 0.0,"走路不整体腾空")
					if key == "jump" and j == 20:
						check(friend.get_pose_name()=="落地","跳跃落地时机")
				var end: Transform2D = friend.body.transform
				lab.seek(0)
				lab.seek(lab.total()-1)
				check(friend.body.transform.is_equal_approx(end),"倒放再次定位")
		_key(KEY_4)
		for j in lab.total():
			lab.seek(j)
			check(friend.head.get_node("Face").cel != "spark","欢呼不替换眼睛")
		lab.seek(23)
		check(friend.head.get_node("Face").cel=="joy", "欢呼睁眼")
		_key(KEY_5)
		check(lab.clip == ("wave" if i==4 else "hit"),"动作 5")
		_key(KEY_6)
		check(lab.clip == ("find" if i==4 else "cast"),"动作 6")
		lab.seek(23 if i == 4 else 14)
		check(friend.head.get_node("Face").cel == "joy", "施法或找星星沿用欢呼眼神")
		_key(KEY_7)
		check(lab.clip == "run" and lab.total()==12, "跑步键")
		_key(KEY_V)
		lab.seek(5)
		check(lab.actor._lift > 0 and lab.close_up,"单人预览")
		_key(KEY_V)
	for i in 5:
		lab.select_hero(i)
		check(lab.outfits[i].hat and lab.outfits[i].scarf,"切换保持穿搭")
	lab.reset()
	_key(KEY_G)
	_key(KEY_2)
	lab.turn(Vector2.LEFT)
	lab.seek(4)
	for f in lab.yard.actors:
		check(f._clip=="walk" and f.facing==Vector2.LEFT,"一起走路")
	_key(KEY_6)
	check(lab.yard.actors[4]._clip == "find","Yesbi 不参与战斗")
	_key(KEY_G)
	_key(KEY_L)
	lab._process(2.0)
	check(not lab.playing and lab.frame==lab.total()-1,"单次播放结束")
	_key(KEY_SPACE)
	check(lab.playing and lab.frame==0,"从头播放")
	_key(KEY_F2)
	check(not lab.overlay.visible and lab.stage.size == lab.size,"隐藏控制面板")
	_key(KEY_F2)
	_key(KEY_TAB)
	check(lab.selected==1,"Tab 切换")
	lab.reset()
	_click(lab.yard.actors[2].position - Vector2(0,60))
	check(lab.selected==2,"点选 Bibi")
	lab._zoom_by(1)
	var end_point := Vector2(900,550)
	_click(end_point,true)
	lab._process(0.03)
	check(lab.clip=="run" and lab.directions[2]==Vector2.RIGHT, "Shift 点击跑步")
	var before: Vector2 = lab.yard.actors[2].position
	_key(KEY_SPACE)
	lab._process(0.25)
	check(lab.yard.actors[2].position==before,"移动暂停")
	_key(KEY_SPACE)
	_finish_route()
	check(lab.yard.actors[2].position.distance_to(end_point)<0.1 and lab.clip=="idle","点击地面抵达")
	lab._zoom_by(-1)
	_click(lab.yard.mill.position + Yard.Mill.FRONT)
	_finish_route()
	check(lab.yard.mill.fast and lab.clip=="cheer","水车互动")
	_key(KEY_E)
	_finish_route()
	check(not lab.yard.mill.fast,"就近再次互动")
	_click(lab.yard.target.position + Yard.Target.CENTER)
	_finish_route()
	check(lab.yard.target.is_processing(),"练习靶回弹")
	lab.yard.target._process(1.0)
	check(not lab.yard.target.is_processing(),"练习靶归位")
	for d in Actor.DIRECTIONS:
		lab.reset()
		var start: Vector2 = lab.yard.actors[0].position
		lab._walk(d,false,0.05,INF)
		var first: Vector2 = lab.yard.actors[0].position
		lab._walk(d,true,0.05,INF)
		var last: Vector2 = lab.yard.actors[0].position
		check((first-start).normalized().is_equal_approx(d) and (last-first).length() > (first-start).length(), "四向和速度")
		check(lab.yard.actors[0].facing == d and lab.clip=="run","切换跑步")
		lab._process(0.016)
		check(lab.clip=="idle" and lab.yard.actors[0].facing==d,"停步保留朝向")
	_check_stride()
	_check_daily()
	_check_showcase()
	_check_battle()
	await _check_picker()
	print("Training lab: ",checks," checks, ",failed," failed")
	quit(1 if failed else 0)


# 走视口的输入分发，覆盖文本框、菜单和训练场对同一按键的处理顺序。
func _input_key(code: Key, unicode := 0, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.unicode = unicode
	event.pressed = true
	event.ctrl_pressed = ctrl
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)


func _click_control(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	_press_at(point,true)
	_press_at(point,false)


func _check_picker() -> void:
	var menu = lab.picker
	lab.reset()
	menu.recent.clear()
	for i in Actor.HEROES.size():
		lab.select_hero(i)
		for key in lab.choices:
			var entry: Dictionary = menu.catalog.lookup(key,i,false)
			check(entry.get("title") == lab.choices[key].title,"菜单与角色实际动作名称一致 " + key)
		for key in ["hold","gesture","bump","relay"]:
			var allowed: bool = i != 4 and (key != "bump" or i == 1)
			check(menu.catalog.lookup(key,i,true).is_empty() != allowed,"战斗动作适用伙伴 " + key)
	check(menu.catalog.search("DTS")[0].title == "倒头睡","拼音首字母忽略大小写")
	check(menu.catalog.search("战斗 盾击").size() == 1,"多词限定动作类别")
	check(menu.catalog.search("打欠")[0].key == "yawn","动作名可跳字检索")
	lab.reset()
	lab.seek(12)
	_input_key(KEY_K,0,true)
	check(menu.visible and menu.search_box.has_focus(),"快捷键打开并聚焦搜索框")
	_input_key(KEY_F3)
	_input_key(KEY_H,"h".unicode_at(0))
	_input_key(KEY_1,"1".unicode_at(0))
	_input_key(KEY_ENTER)
	check(menu.search_box.text == "h1" and menu.rows.is_empty() and not lab.outfits[0].hat,"输入不触发换装和快捷键")
	_input_key(KEY_ENTER)
	check(menu.visible and not lab.in_battle and lab.clip == "cheer" and lab.frame == 12,"空结果不播放，搜索时不可切换模式")
	_input_key(KEY_ESCAPE)
	check(not menu.visible and not menu.search_box.has_focus() and not lab.playing,"关闭菜单保留暂停帧")
	_click_control(lab.action_button)
	_input_key(KEY_NONE,"睡".unicode_at(0))
	await process_frame
	check(menu.rows.size() == 3 and menu.rows.has("doze") and menu.rows.has("nap"),"搜睡可见打盹和两种睡姿")
	if not menu.rows.has("nap"):
		menu.close()
		return
	var side: String = menu.catalog.lookup("nap",4,false).id
	check(menu.rows[side].disabled and not menu.rows.nap.disabled,"禁用其他角色专属睡姿")
	_click_control(menu.rows[side])
	check(menu.visible and lab.clip == "cheer","点击不可用动作不会播放")
	_input_key(KEY_DOWN)
	check(menu.rows.doze.get_meta("selected"),"方向键跳过不可用结果")
	_input_key(KEY_UP)
	_input_key(KEY_ENTER)
	check(not menu.visible and lab.clip == "nap" and lab.playing and lab.frame == 0,"回车播放高亮动作")
	_click_control(lab.action_button)
	await process_frame
	lab._process(0.5)
	check(lab.frame == 0 and lab.playing,"菜单打开时冻结正在播放的动作")
	for i in 10:
		_input_key(KEY_DOWN)
	check(menu._scroll.scroll_vertical > 0,"键盘选中列表下方时自动滚动")
	_press_at(Vector2(441,510),true)
	_press_at(Vector2(441,510),false)
	check(not menu.visible and lab.yard.destination == Vector2.INF,"点空白收起，不穿透场地")
	lab._process(0.1)
	check(lab.frame > 0,"取消选择后继续播放")
	lab.select_hero(4)
	_input_key(KEY_K,0,true)
	_click_control(menu.filter_buttons["战斗动作"])
	_input_key(KEY_ENTER)
	check(menu.visible and not lab.in_battle and menu.rows.values().all(func(b): return b.disabled),"Yesbi 不可从菜单进入战斗")
	_click_control(menu.filter_buttons["全部动作"])
	for letter in "dts":
		_input_key(OS.find_keycode_from_string(letter),letter.unicode_at(0))
	_input_key(KEY_ENTER)
	check(menu.rows.keys() == [side] and not menu.rows[side].disabled,"输入拼音首字母后立即回车")
	check(menu.current.id == side and menu.recent == [side,"nap"],"两种睡姿分别记入历史")
	_key(KEY_9,true)
	check(menu.recent == [side,"nap"],"最近使用去重")
	lab.reset()
	lab.select_hero(1)
	var temp := FileAccess.create_temp(FileAccess.READ_WRITE,"training-picker","cfg")
	menu.settings_path = temp.get_path_absolute()
	_click_control(lab.action_button)
	_click_control(menu.filter_buttons["战斗动作"])
	await process_frame
	var battle_id: String = menu.catalog.lookup("bump",1,true).id
	check(menu.rows[battle_id].get_node("Info").text == "转到战斗预演","跨模式动作标明去向")
	var favorite: Button = menu.rows[battle_id].get_parent().get_node("Star")
	_click_control(favorite)
	check(menu.visible and menu.favorites == [battle_id] and menu.rows.keys()[0] == battle_id,"收藏置顶且不触发播放")
	_click_control(menu.rows[battle_id])
	check(lab.in_battle and lab.battle.selected == 1 and lab.battle.action == "bump","跨到战斗预演沿用 Bobo")
	lab.battle.seek(29)
	_click_control(lab.battle.action_button)
	lab._process(1.0)
	_click_control(menu.filter_buttons["我的收藏"])
	check(menu.rows.keys() == [battle_id] and lab.battle.frame == 29,"收藏区分两种盾击且不改变预演")
	_input_key(KEY_ESCAPE)
	check(lab.in_battle and not menu.visible and lab.battle.frame == 29,"Esc 仅关闭菜单")
	_click_control(lab.battle.action_button)
	_click_control(menu.filter_buttons["装备动作"])
	menu.rows.bump.pressed.emit()
	check(not lab.in_battle and lab.clip == "bump" and menu.current.id != battle_id,"装备动作返回近看")
	var copy = lab.Picker.new()
	copy.settings_path = menu.settings_path
	lab.add_child(copy)
	check(copy.favorites == [battle_id] and copy.recent == menu.recent,"重开后保留收藏和最近使用")
	copy.free()
	menu.settings_path = ""
	_click_control(lab.action_button)
	_click_control(menu.filter_buttons["最近使用"])
	check(menu.rows.keys() == ["bump",battle_id,side,"nap"],"最新在前，重置不插入历史")
	menu.rows[battle_id].get_parent().get_node("Star").pressed.emit()
	check(menu.favorites.is_empty(),"取消收藏")
	menu.close()
	_click_control(lab.action_button.get_meta("star"))
	check(menu.favorites == ["bump"],"直接收藏当前装备动作")
	_click_control(lab.action_button.get_meta("star"))
	check(menu.favorites.is_empty(),"直接取消收藏")
	for i in 9:
		_key(KEY_1+i,true)
	_key(KEY_1)
	check(menu.recent.size() == menu.LIMIT and menu.recent[0] == "idle" and menu.recent[-1] == "nod","最近使用只保留十个不同动作")
	_key(KEY_F2)
	_key(KEY_3)
	check(not lab.overlay.visible and lab.clip == "jump","动作快捷键保留净屏")
	_key(KEY_F2)
	_key(KEY_F3)
	_key(KEY_F2)
	_key(KEY_4)
	check(lab.battle.field.clean and lab.battle.action == "relay","轮流演示保留净屏")
	_key(KEY_F2)
	_key(KEY_F3)
	lab.reset()


func _finish_route() -> void:
	for i in 300:
		if lab.yard.destination == Vector2.INF:
			break
		lab._process(1.0/30.0)
	check(lab.yard.destination==Vector2.INF,"寻路未结束")


func _check_stride() -> void:
	# 侧向支撑期，脚相对躯干的后移量与整只向前的位移相抵。
	for i in 4:
		var friend = lab.yard.actors[i]
		for run in [true,false]:
			var frames := Gait.RUN_FRAMES if run else Gait.WALK_FRAMES
			var baseline := 0.0
			for j in range(5 if run else 9):
				var t := float(j)/frames
				friend.sample("run" if run else "walk",t,false,false,false,Vector2.RIGHT)
				var toe: Vector2 = friend.body.transform * friend.body.get_node("LeftFoot").position
				var x := toe.x + t * Gait.length_per_cycle(friend.hero,run)
				if j==0:
					baseline = x
				check(absf(x - baseline) < 0.01,"支撑脚滑动")


func _pick(key: String) -> void:
	lab.action_button.pressed.emit()
	var entry: Dictionary = lab.picker.catalog.lookup(key, lab.selected, false)
	var button: Button = lab.picker.rows.get(entry.get("id", ""))
	if button == null or button.disabled:
		check(false, "动作菜单缺少可用项 " + key)
		lab.picker.close()
		return
	button.pressed.emit()
	check(not lab.picker.visible and lab.clip == key and lab.action_button.get_node("Text").text == entry.title,
		"从菜单选择动作 " + key)


func _check_daily() -> void:
	lab.reset()
	lab.seek(15)
	lab.action_button.pressed.emit()
	lab.picker.filter_buttons["日常动作"].pressed.emit()
	check(lab.picker.visible and lab.toggles.sync.visible, "日常动作菜单")
	check(lab.clip == "cheer" and lab.frame == 15 and not lab.playing, "切换分类保留预览")
	var available := 0
	for button in lab.picker.rows.values():
		if not button.disabled:
			available += 1
	check(available == Actor.Daily.CLIPS.size(), "当前伙伴可用的日常动作数量")
	lab.picker.close()
	check(lab.DAILY == ["nod","shake","wonder","clap","heart","yawn","doze","eat","nap"], "日常快捷键顺序")
	for i in Actor.HEROES.size():
		lab.select_hero(i)
		_key(KEY_H)
		_key(KEY_F)
		var f = lab.yard.actors[i]
		var face = f.head.get_node("Face")
		var fruit = f.head.get_node("Fruit")
		for j in lab.DAILY.size():
			var action: String = lab.DAILY[j]
			_pick(action)
			check(lab.total() == Actor.Daily.CLIPS[action].frames, "日常帧数")
			var hands := []
			for n in lab.total():
				lab.seek(n)
				check(f._clip == action and f.facing == Vector2.DOWN and f.head.transform.is_finite(), "日常姿势")
				check(f.prop.visible == (action == "eat"), "饼干道具显隐")
				check(fruit._puff == 0 or action == "eat", "鼓腮仅限吃东西")
				check(f.crown.get_node("Headwear").cel == "hat" and f.neck.get_node("Scarf").visible, "日常穿搭")
				hands.append(f.body.get_node("RightHand").transform)
				if n in lab.changes:
					check(f.get_pose_name() == Actor.cels(action)[lab.changes.find(n)][2], "时间轴姿势标记")
				if action == "eat" and n == 29:
					check(fruit._puff > 0.4 and face.cel == "munch", "咀嚼鼓腮")
				if action == "shake":
					var scale: Vector2 = f.body.scale
					check(maxf(absf(scale.x-1), absf(scale.y-1)) <= 0.01001, "摇头时身体缩放不超过 1%")
				if action == "clap" and n % 4 == 0:
					_check_clap(f, n)
				if n == lab.total() - 1:
					check(is_zero_approx(fruit._puff) and face.cel == "smile", "收势")
			for n in range(lab.total()-1,-1,-1):
				lab.seek(n)
				check(f.body.get_node("RightHand").transform.is_equal_approx(hands[n]), "反向拖动复现")
	lab.toggles.sync.pressed.emit()
	check(lab.flags.sync and lab.toggles.sync.get_meta("selected"), "全员按钮同步")
	for j in lab.DAILY.size():
		_key(KEY_1)
		_key(KEY_1 + j, true)
		lab.seek(lab.total()/2)
		check(lab.picker.current.category == "日常动作" and lab.clip == lab.DAILY[j], "Shift 数字键")
		for f in lab.yard.actors:
			check(f._clip == lab.clip and f.facing == Vector2.DOWN, "Yesbi 发起日常动作")
	_check_nap()
	_key(KEY_8, true)
	lab.select_hero(0)
	_key(KEY_V)
	lab.seek(29)
	check(lab.actor.prop.visible and lab.actor.head.get_node("Fruit")._puff > 0, "单人吃东西")
	_key(KEY_V)
	_key(KEY_8)
	check(lab.clip == "eat" and lab.frame == 29, "普通数字键不越界")
	_key(KEY_6)
	check(lab.picker.current.category == "基础动作" and lab.clip == "cast" and lab.yard.actors[4]._clip == "find", "基础快捷键和场外支援")
	for f in lab.yard.actors:
		check(not f.prop.visible and is_zero_approx(f.head.get_node("Fruit")._puff), "切换清除食物和鼓腮")
	lab.route(Vector2.ZERO, "mill")
	lab.choose("eat")
	check(lab.yard.destination == Vector2.INF and lab.pending == "", "日常动作取消寻路")
	lab._walk(Vector2.RIGHT, true, 0.02, INF)
	check(lab.clip == "run" and not lab.yard.actors[0].prop.visible, "跑步打断吃东西")
	lab.choose("doze")
	_key(KEY_L)
	lab._process(4)
	check(not lab.playing and lab.frame == 71, "打盹单次播放")
	lab.reset()
	check(lab.picker.current.key == "cheer" and not lab.flags.sync and not lab.toggles.sync.get_meta("selected"), "重置动作选择")


func _paw_center(f, hand: String) -> Vector2:
	# 从实际爪心换算到以脚底为原点的坐标，消除场地缩放与角色身高差。
	var paw: Node2D = f.body.get_node(hand + "/Paw")
	var center := Vector2.ZERO if f.hero == "Yesbi" else Vector2(7, 1)
	return f.to_local(paw.to_global(center))


func _check_clap(f, n: int) -> void:
	var gap := _paw_center(f, "LeftHand").distance_to(_paw_center(f, "RightHand"))
	var beat := [8, 16, 24, 32].find(n)
	if beat < 0:
		check(gap > 40, "鼓掌拍间分爪")
	else:
		check(lab.total() == 40 and gap <= (23 if f.hero == "Yesbi" else 32), "鼓掌双爪接触")
		check(n in lab.changes and f.get_pose_name() == ["第一拍","第二拍","第三拍","第四拍"][beat], "鼓掌拍点")


func _check_nap() -> void:
	_key(KEY_1)
	var standing := {}
	for f in lab.yard.actors:
		for part in [f.head, f.body.get_node("LeftHand"), f.body.get_node("RightHand")]:
			standing[part] = part.global_transform
	_key(KEY_9, true)
	check(lab.picker.current.key == "nap" and lab.clip == "nap" and lab.total() == 96, "Shift+9 趴睡")
	lab.seek(48)
	var resting := {}
	for part in standing:
		resting[part] = part.global_transform
	for f in lab.yard.actors:
		var head_y: float = f.to_local(f.head.global_position).y
		check(f.head.global_position.y > standing[f.head].origin.y and absf(head_y + 60) < 24, "趴睡时头部降低")
		if f.hero == "Yesbi":
			check(absf(f.head.rotation_degrees + 86) < 4, "Yesbi 侧卧")
			check(lab.choices.nap.title == "倒头睡" and lab.action_button.get_node("Text").text == "倒头睡", "Yesbi 专属动作名")
			for hand in ["LeftHand","RightHand"]:
				var p: Vector2 = f.head.to_local(f.to_global(_paw_center(f, hand)))
				check(absf(p.x) <= 24 and p.y > 36 and p.y < 64, "Yesbi 侧卧时双爪收在胸前")
		else:
			for hand in ["LeftHand","RightHand"]:
				check(absf(_paw_center(f, hand).y + 12) < 8, "趴睡时双爪贴地")
		check(f.crown.get_node("Headwear").cel == "hat" and f.neck.get_node("Scarf").visible, "全员趴睡保持穿搭")
	lab.action_button.pressed.emit()
	lab.picker.filter_buttons["基础动作"].pressed.emit()
	check(not lab.picker.rows.has(lab.picker.current.id) and lab.clip == "nap" and lab.frame == 48 and not lab.playing,
		"趴睡切换分类不跳帧")
	lab.picker.filter_buttons["日常动作"].pressed.emit()
	check(lab.picker.rows.has(lab.picker.current.id) and lab.picker.current.title == "倒头睡" and lab.toggles.sync.get_meta("selected"),
		"返回日常保留动作与同步选择")
	lab.picker.close()
	_key(KEY_9)
	check(lab.clip == "nap" and lab.frame == 48, "普通 9 不重播趴睡")
	var yesbi = lab.yard.actors[4]
	for n in lab.total():
		lab.seek(n)
		var fruit = yesbi.head.get_node("Fruit")
		var bottom: float = yesbi.body.position.y + yesbi.head.position.y + fruit.bottom_edge(yesbi.head.transform) + 2.4
		for shoe in ["LeftFoot","RightFoot"]:
			bottom = maxf(bottom, yesbi.body.position.y + yesbi.body.get_node(shoe).position.y + 12)
		check(absf(bottom) < 0.01, "Yesbi 倒下和起身全程有支撑")
	lab.seek(95)
	lab.seek(48)
	for part in resting:
		check(part.global_transform.is_equal_approx(resting[part]), "倒拖复现趴睡姿势")
	_key(KEY_1)
	for part in standing:
		check(part.global_transform.is_equal_approx(standing[part]), "退出趴睡恢复站姿")


func _check_showcase() -> void:
	lab.reset()
	var show = lab.showcase
	for i in Actor.HEROES.size():
		lab.hero_buttons[i].pressed.emit()
		_key(KEY_H)
		_key(KEY_F)
		lab.action_button.pressed.emit()
		lab.picker.filter_buttons["装备动作"].pressed.emit()
		check(lab.picker.rows["bump"].disabled == (i != 1) and lab.choices.has("bump") == (i == 1), "盾击专属")
		lab.picker.close()
		_pick("five")
		check(lab.extra_controls.visible and not lab.turn_controls.visible, "双人动作显示伙伴选择")
		check(not lab.partner_buttons[i].visible, "不可与自己配对")
		for j in Actor.HEROES.size():
			if i == j:
				continue
			lab.partner_buttons[j].pressed.emit()
			for key in show.PAIRS:
				_pick(key)
				check(show.visible and show.partner.visible and not lab.yard.visible and not lab.pivot.visible, "双人舞台")
				check(show.lead.hero == Actor.HEROES[i] and show.partner.hero == Actor.HEROES[j], "双人角色")
				check(is_equal_approx(show.lead.scale.y,Yard.RATIO[i]) and is_equal_approx(show.partner.scale.y,Yard.RATIO[j]), "保持身高")
				lab.seek(21 if key == "five" else 39)
				var a: Vector2 = show.lead.transform * _paw_center(show.lead,"RightHand")
				var b: Vector2 = show.partner.transform * _paw_center(show.partner,"LeftHand")
				var items: Array = show.props.items.duplicate(true)
				if key == "five":
					var span: float = (10.5 if i == 4 else 15) * Yard.RATIO[i] + (10.5 if j == 4 else 15) * Yard.RATIO[j]
					check(absf(a.y - b.y) < 0.01 and absf(b.x - a.x - span) < 0.01, "高矮不同也能碰掌")
				elif key == "give":
					check(items.size() == 1 and items[0].kind == "biscuit" and a.x < items[0].at.x and b.x > items[0].at.x, "接力时两爪之间仅有一块饼干")
				else:
					check(items.size() == (1 if i+j==1 else 0), "只有 Nobi 和 Bobo 贴贴有小爱心")
				lab.seek(0)
				lab.seek(21 if key == "five" else 39)
				check(items == show.props.items and a.is_equal_approx(show.lead.transform * _paw_center(show.lead,"RightHand")), "倒拖同一帧")
		for key in show.SOLO + (["bump"] if i == 1 else []):
			_pick(key)
			check(not lab.extra_controls.visible and not show.partner.visible and lab.clip == key, "独立装备预览")
			for n in lab.total():
				lab.seek(n)
				check(show.lead.head.global_transform.is_finite() and show.lead.neck.get_node("Scarf").visible and
					show.lead.crown.get_node("Headwear").cel == "hat", "装备动作保留穿搭")
				var parts: Array = show.props.items.map(func(p): return p.kind)
				if i == 4:
					check(parts.all(func(p): return p in ["bag","biscuit"]), "Yesbi 只带布包和点心")
				elif i == 1:
					check(parts.is_empty() or parts == ["shield"], "Bobo 只带盾牌")
					for hand in ["LeftHand","RightHand"]:
						check(show.lead.body.get_node(hand + "/Paw").z_index < show.props.z_index, "两爪留在大盾后")
				elif i == 0 and key == "hold":
					check(parts == ["buckler","long"] and show.lead.body.get_node("LeftHand/Paw").z_index < show.props.z_index, "Nobi 木剑配小圆盾")
			if key == "pack":
				check(show.props.items.is_empty(), "收好后不留残影")
	lab.select_hero(1)
	lab.choose("bump")
	lab.select_hero(4)
	check(lab.clip == "gesture" and lab.choices.gesture.title == "找饼干", "盾击切换到 Yesbi 的支援")
	lab.choose("five")
	lab.select_hero(lab.partner_index)
	check(lab.partner_index == 4 and lab.selected != lab.partner_index, "互换发起人")
	_key(KEY_M)
	check(show.scale.x < 0 and show.partner.visible, "双人镜像")
	_key(KEY_V)
	check(lab.yard.visible and not show.visible and lab.clip == "idle", "回训练场")
	lab.choose("give")
	_key(KEY_9,true)
	check(lab.turn_controls.visible and lab.clip == "nap" and not show.visible, "还原日常动作")
	lab.choose("snuggle")
	lab.reset()
	check(not lab.extra_controls.visible and not show.visible and lab.partner_index == 1 and lab.yard.visible, "重置互动")


func _press_at(point: Vector2, pressed: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = point
	mouse.global_position = point
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = pressed
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(mouse,true)


func _drag_at(start: Vector2, end: Vector2) -> void:
	_press_at(start,true)
	var motion := InputEventMouseMotion.new()
	motion.position = end
	motion.global_position = end
	motion.relative = end-start
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	_press_at(end,false)


func _check_battle() -> void:
	lab.reset()
	lab._toggle("hat")
	lab._toggle("scarf")
	lab.select_hero(4)
	lab.choose("give")
	lab.seek(33)
	var old: Vector2 = lab.yard.actors[4].position
	var nav: Vector2 = lab.modes[1].get_global_rect().get_center()
	_press_at(nav,true)
	_press_at(nav,false)
	check(lab.in_battle and not lab.stage.visible,"从动作页点进战斗预演")
	if not lab.in_battle:
		return
	var test = lab.battle
	var arena = test.field
	check(test.heroes.size()==4 and arena.fighters.size()==4 and arena.dolls.size()==3,"四位战斗伙伴和三个练习偶")
	check(arena.fighters[0].lead.crown.get_node("Headwear").cel=="hat" and
		arena.fighters[0].lead.neck.get_node("Scarf").visible,"两种模式共享穿搭")
	check(is_equal_approx(arena.fighters[3].scale.y / arena.fighters[0].scale.y,0.75),"预演保留 Banban 身高")
	for i in 4:
		var fighter = arena.fighters[i]
		check(fighter.lead.hero == Actor.HEROES[i] and fighter.position.x < 610,"四位伙伴站在左侧")
		check(fighter.lead.head.get_node("Face")._view == Vector2.RIGHT,"开场朝右")
	_key(KEY_F1)
	var paused: int = test.frame
	lab._process(0.3)
	check(lab.help.visible and test.frame == paused and lab.help_rows[0][0].text == "点选 / 拖动","预演帮助冻结播放")
	_key(KEY_ESCAPE)
	var start: Vector2 = arena.world.to_global(arena.fighters[1].position - Vector2(0,68))
	_drag_at(start,start+Vector2(-55,5))
	check(test.selected == 1 and arena.fighters[1].position.is_equal_approx(arena.TEAM[1]+Vector2(-55,5)),"点选并拖动 Bobo")
	var ruby: Vector2 = arena.world.to_global(arena.dolls[0].position - Vector2(0,55))
	_drag_at(ruby,ruby+Vector2(30,25))
	check(arena.target == 0 and arena.dolls[0].position.is_equal_approx(arena.RIVALS[0]+Vector2(30,25)),"点选与移动练习偶")
	_key(KEY_3)
	var home: Vector2 = arena.fighters[1].position
	test.seek(28)
	check(arena.dolls[0].doll.transform.is_equal_approx(Transform2D.IDENTITY),"接触前不回弹")
	test.seek(29)
	var contact: Vector2 = arena.fighters[1].position
	check(contact.x > 610 and contact.x < arena.dolls[0].position.x,"盾击跨半场接近选中目标")
	var original: Transform2D = arena.dolls[0].doll.transform
	check(test.action == "bump" and not original.is_equal_approx(Transform2D.IDENTITY),"选中的练习偶跟随时间轴")
	test.seek(0)
	check(arena.dolls[0].doll.transform.is_equal_approx(Transform2D.IDENTITY),"倒回起点取消回弹")
	check(arena.fighters[1].position == home,"盾击保留手动站位")
	test.seek(29)
	check(arena.fighters[1].position == contact,"倒拖复现接触位置")
	check(arena.dolls[0].doll.transform.is_equal_approx(original),"同一帧回弹可复现")
	var pose: Array = arena.fighters[1].props.items.duplicate(true)
	_key(KEY_V)
	check(test.frame==29 and not test.playing and arena.fighters[1].lead.head.get_node("Face")._view==Vector2.DOWN
		and pose == arena.fighters[1].props.items,"正面与右斜面对照保留姿势")
	_key(KEY_V)
	_key(KEY_T)
	check(arena.target==1 and arena.single and not arena.dolls[2].visible and not arena.dolls[0].visible,"单体对照")
	_key(KEY_F2)
	check(arena.clean and not lab.navigation.visible and not test.hud.visible,"净屏隐藏控制面板和标记")
	var p: Vector2 = arena.world.to_global(arena.dolls[1].position - Vector2(0,80))
	_drag_at(p,Vector2(135,364))
	check(arena.dolls[1].position.x > 610 and arena.dolls[1].position != arena.SINGLE,"净屏拖动和半场约束")
	var saved: Vector2 = arena.dolls[1].position
	_key(KEY_ESCAPE)
	check(lab.in_battle and not arena.clean and lab.navigation.visible,"退出净屏保留预演")
	_key(KEY_T)
	check(arena.dolls[0].position.is_equal_approx(arena.RIVALS[0]+Vector2(30,25)),"还原三人站位")
	_key(KEY_T)
	check(arena.dolls[1].position == saved,"保留单体站位")
	test.seek(test.count-1)
	check(arena.fighters[1].position==home,"单体预演回到手动站位")
	_key(KEY_R)
	_key(KEY_T)
	check(arena.dolls[0].position == arena.RIVALS[0] and arena.fighters[1].position == arena.TEAM[1],"归位双方")
	_check_approach(test)
	_key(KEY_G)
	check(arena.guides,"开启站位线")
	_key(KEY_4)
	check(test.count == 344 and test.playing,"四人连续演示")
	for n in test.count:
		test.seek(n)
		var index := 0 if n<84 else (1 if n<200 else (2 if n<248 else 3))
		check(test.selected == index and arena.active == index,"演示顺序不含 Yesbi")
		for f in arena.fighters:
			check(f.lead.body.global_transform.is_finite() and f.props.items.size() > 0,"保持装备和站位")
	_key(KEY_L)
	_key(KEY_SPACE)
	lab._process(16)
	check(test.frame == test.count-1 and not test.playing,"非循环停止在最后一帧")
	_key(KEY_TAB)
	check(test.selected == 0 and test.action == "gesture","Tab 回到首位")
	_key(KEY_3)
	check(test.action == "gesture","盾击仅限 Bobo")
	test.seek(7)
	nav = lab.modes[0].get_global_rect().get_center()
	_press_at(nav,true)
	_press_at(nav,false)
	check(not lab.in_battle and lab.stage.visible and lab.clip=="give" and lab.frame==33 and not lab.playing,
		"返回动作训练恢复暂停帧")
	check(lab.selected==4 and old==lab.yard.actors[4].position,"预演不改探索位置")
	_key(KEY_F3)
	check(test.frame==7 and lab.in_battle,"再次预演恢复播放位置")
	_key(KEY_ESCAPE)
	lab.reset()


func _check_approach(test) -> void:
	var arena = test.field
	for who in [0,1,2,3]:
		test.select_hero(who)
		test.choose("gesture")
		if who == 1 or who == 2:
			for n in test.count:
				test.seek(n)
				check(arena.fighters[who].position == arena.homes[who],"举盾和念咒留在原地")
			if who == 2:
				continue
			test.choose("bump")
		var motion = test._segments[0]
		var at: int = motion.travel+motion.beat
		var player = arena.fighters[who]
		for dummy in [0,1,2,3]:
			test._set_single(dummy==3)
			arena.target = 1 if dummy==3 else dummy
			var prop = arena.dolls[arena.target]
			var home: Vector2 = arena.homes[who]
			test.seek(0)
			check(player.position==home,"从原站位开始")
			test.seek(motion.travel/2)
			check(player.position.x > home.x and player.lead._clip=="run","接近时有跑步动作")
			test.seek(at-1)
			check(prop.doll.transform.is_equal_approx(Transform2D.IDENTITY),"接触前练习偶静止")
			test.seek(at)
			var pos: Vector2 = player.position
			var near: Vector2 = prop.position - pos
			check(near.x>0 and near.x<275 and absf(near.y)<77,"角色移动到选中练习偶的左侧")
			check(not prop.doll.transform.is_equal_approx(Transform2D.IDENTITY),"接触帧触发回弹")
			for friend in arena.fighters:
				if friend != player:
					check(friend.position == arena.homes[arena.fighters.find(friend)],"其他人站位不变")
			for other in arena.dolls:
				if other != prop:
					check(other.doll.transform.is_equal_approx(Transform2D.IDENTITY),"未选中练习偶静止")
			test.seek(test.count-1-motion.travel/2)
			check(player.position.x > home.x and player.position.x < pos.x and player.lead._clip=="run","返回途中")
			test.seek(test.count-1)
			check(player.position == home and player.props.transform.is_equal_approx(Transform2D.IDENTITY),"归位不累积偏移")
			test.seek(at)
			check(player.position == pos,"重定位接触帧")
		test._set_single(false)
