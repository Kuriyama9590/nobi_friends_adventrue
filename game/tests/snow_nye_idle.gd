extends SceneTree
## 后台静音。无头使用独立临时住户和合成照片，隔离实拍走正式快门。
## --touch-preview 另验方形触控，--idle-narrow / --idle-wide 选择横屏尺寸。
var game
var sim
var idle
var dir := ""
var checks := 0
var failed := 0

func _initialize() -> void:
	var path := OS.get_user_data_dir().replace("\\","/").to_lower()
	var args := OS.get_cmdline_user_args()
	var base := ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var isolated := path.contains("/nye31/idle61/") or path.begins_with(base)
	if not isolated or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		var index := args.find("--shot-dir")
		if index < 0 or index+1 >= args.size() or not "--isolated" in args or not "--free-life" in args:
			quit(2)
			return
		dir = args[index+1]
		var output := dir.replace("\\","/").simplify_path().to_lower()+"/"
		if not output.begins_with(base) or not path.begins_with(output+"userdata/"):
			quit(2)
			return
	run.call_deferred()

func check(ok:bool, message:String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ",message)

func fresh() -> void:
	sim = game.Sim.new(game.district.get_meta("paths"))
	game.sim = sim
	game.art.sim = sim
	game.ui.sim = sim
	sim.days.tale.key = "end"
	sim.days.purse.unlock()
	sim.date = 25
	sim.minutes = 750.
	sim.teams = [[0],[1],[2],[3],[4]]
	sim.selected = 4
	idle = sim.days.habits.idle
	for i in 5:
		sim.people[i].auto = true
		sim.people[i].next_idle = 100.
		sim.people[i].zone = 1
		sim.people[i].p = Vector2(9.5,4.5)
	sim.actor().p = Vector2(5.6,5.2)
	game.ui.visible = true
	game.ui.page = ""
	game.ui.expanded = false
	game.ui.motion_off = false
	game.ui.speaker.hide()
	game.art.moments.reset()
	game.photo_wall.invalidate()
	game.reset_camera()
	game.yaw = 1.4
	game._update_view()

func photo(id:String,mask:int,slot:int=0) -> void:
	var path:String = game.photo_path(id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var image := Image.create_empty(64,48,false,Image.FORMAT_RGB8)
	image.fill(Color.CORNFLOWER_BLUE)
	check(image.save_png(path) == OK,"准备合成原图")
	var hash := FileAccess.get_sha256(path)
	sim.days.photos.append({"id":id,"label":"测试","image_sha256":hash})
	sim.days.diary.add_photo(sim,id,mask)
	var pin := {"id":id,"sha256":hash,"family":sim.days.Wall.family(sim.days)}
	check(sim.days.wall.set_frame(sim,slot,pin),"贴放测试原图")
	game.photo_wall.sync(game)

func pair(ids:Array,mask:int=3) -> void:
	fresh()
	if 4 in ids:
		sim.select(3 if not 3 in ids else 2)
	photo("1001",mask)
	var view:Dictionary = game.photo_wall.observe(game)
	sim.actor().p = Vector2(4.15,4.47)
	if root.get_visible_rect().size.y == 960.:
		game.yaw = 1.22
	for j in 2:
		sim.people[ids[j]].p = view.spots[j]
	game._update_view()

func at(t:float) -> void:
	sim.time = t
	game._update_view()

func snapshot() -> Array:
	return [sim.people,sim.teams,sim.days.save(),sim.bag.dump(),sim.done,sim.book,sim.story_log].duplicate(true)

func above(i:int) -> bool:
	var label:Label = game.art.idle_caption
	var center := label.get_global_transform_with_canvas() * (label.size*.5)
	var target:Vector2 = game.camera.unproject_position(game.art.icons[i].position+Vector3.UP*.16)
	return center.distance_to(target) < 2.

# 与角色名、任务及当前屏幕按钮分别核对，按实际画布偏移取框。
func clear_caption(i:int) -> bool:
	var label:Label = game.art.idle_caption
	if not label.is_visible_in_tree() or not above(i) or label.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	var box := label.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,label.size)
	if not root.get_visible_rect().encloses(box):
		return false
	for paper in game.photo_wall.paper:
		if paper.is_visible_in_tree() and box.intersects(idle._paper_bounds(game.camera,paper)):
			return false
	var ui = game.ui
	var controls := [ui.compact,ui.tray,ui.prompt,ui.invite_button,ui.notice_label,ui.current,game.art.moments.bubble]
	if ui.phone:
		controls.append_array([ui.touch.first,ui.touch.door,ui.touch.sit])
	for button in controls:
		if is_instance_valid(button) and button.is_visible_in_tree():
			var rect:Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,button.size)
			if rect.intersects(box):
				return false
	return true

func line_frames(ids:Array,index:int) -> Dictionary:
	var sample := {}
	var start := .45 if index == 0 else 2.5
	var count := 38 if index == 0 else 54
	var text_ok := true
	var clear := true
	for tick in count:
		at(3.78 if index == 1 and tick == 26 else start+tick*.05)
		var label:Label = game.art.idle_caption
		if not label.is_visible_in_tree() or label.text != idle.Lines[ids][index]:
			text_ok = false
		if not clear_caption(ids[index]):
			clear = false
		if index == 0 and tick == 16:
			var lead:Dictionary = idle.pose(game,ids[0])
			sample = lead
			var mate:Dictionary = idle.pose(game,ids[1])
			check(not lead.is_empty() and not mate.is_empty(),"两人均有动作")
			check(label.visible and label.text == idle.Lines[ids][0],"第一句 "+str(ids))
			check(above(ids[0]),"发起者头顶")
		if index == 1 and tick == 26:
			check(label.visible and label.text == idle.Lines[ids][1],"答句 "+str(ids))
			check(above(ids[1]),"回应者头顶")
	check(text_ok,"完整句子 "+str(ids)+" "+str(index))
	check(clear,"每帧头顶、屏内及避让 "+str(ids)+" "+str(index))
	return sample

func pairs() -> void:
	for ids in idle.Lines:
		var mask:int = (1 << ids[0]) | (1 << ids[1])
		pair(ids,mask)
		var state := snapshot()
		check(idle.scene.get("ids") == ids,"真实同框及发起顺序 "+str(ids))
		var lead := line_frames(ids,0)
		line_frames(ids,1)
		check(game.art.icons[sim.selected].text.contains(sim.HEROES[sim.selected]) and game.art.icons[ids[0]].text.is_empty(),"标签原文保留")
		at(7.)
		check(idle.scene.is_empty() and not game.art.idle_caption.visible,"自然收尾")
		at(16.)
		check(idle.scene.is_empty(),"冷却中")
		check(snapshot() == state,"未改五人、任务、钱包、物件、相册、日记或回忆")
		print("PAIR ",ids," first ",lead.get("pose",{}).get("right_hand")," reply ",idle.elapsed)

func guards() -> void:
	for mask in [-1,0,1,2,12]:
		pair([0,1],mask)
		at(1.1)
		check(idle.scene.is_empty() and not game.art.idle_caption.visible,"旧照、空镜和未同框 "+str(mask))
	for mode in ["auto","selected","team","queue","sleep","meeting","story","busy","page","hidden","missing","third","outside","touch","pause","snap","motion","cut","queue_other","greet","depart","manual","bath"]:
		pair([0,1])
		at(1.1)
		check(game.art.idle_caption.visible,"中断前第一句 "+mode)
		match mode:
			"auto": sim.people[0].auto = false
			"selected": sim.select(1)
			"team": sim.join(0)
			"queue": sim.queue(0,1,Vector2(9.52,4.46),"圣诞树")
			"sleep": sim.queue(4,2,Vector2(6.44,5.38),"睡觉","睡觉")
			"meeting": sim.meeting = true
			"story": sim.story = 5.
			"busy": game.photo_wall.interrupted = true
			"page": game.ui.page = "客厅照片墙"
			"hidden":
				game.ui.hide()
				check(not game.art.idle_caption.visible,"关字立即隐藏")
			"missing": sim.days.wall.set_frame(sim,0,{})
			"third": sim.people[3].p = sim.people[0].p
			"outside": sim.people[1].zone = 0
			"touch": game.pointing = true
			"greet": check(game.art.moments.greet(game,0,"head",0),"触碰首位")
			"depart": sim.queue(0,1,Vector2(8.,4.),"客厅")
			"manual": sim.manual = true
			"bath": sim.people[0].bath_wait = true
			"pause": sim.pace = 0.
			"snap": game.snapping = true
			"motion": game.ui.motion_off = true
			"cut": game.yaw = -1.35
			"queue_other":
				sim.queue(2,1,Vector2(6.,4.),"客厅")
				sim.people[2].busy = "客厅"
				sim.people[2].remaining = 5.
		var state := snapshot()
		at(1.2)
		if mode == "queue_other":
			check(not idle.scene.is_empty() and game.art.icons[2].text == sim.current(2),"第三人任务不被覆盖")
		else:
			check(idle.scene.is_empty() and not game.art.idle_caption.visible,"及时停止 "+mode)
		check(snapshot() == state,"中断没有改动游戏状态 "+mode)
		game.photo_wall.interrupted = false
		game.pointing = false
		game.snapping = false

func window_cut() -> void:
	# 只裁掉西墙，北窗留在镜头内。照片墙主动中断仍须让位。
	fresh()
	game.yaw = 0.
	sim.people[0].p = idle.Games.SPOTS[2][1]
	game._update_view()
	game.art.rooms.get_node("Wall1W").hide()
	var view:Dictionary = game.photo_wall.observe(game)
	check(not view.visible and view.busy,"西墙已裁切")
	idle.prepare(game,1,false)
	check(idle.scene.get("ids") == [0] and not idle.scene.has("id"),"西墙裁切时北窗仍可独处")
	game.photo_wall.interrupted = true
	idle.prepare(game,1,false)
	check(idle.scene.is_empty(),"主动中断仍生效")
	game.photo_wall.interrupted = false
	for mode in ["north","hidden","touch","auto","queue","pause","page","motion","manual","bath","player","team","busy"]:
		fresh()
		game.yaw = 0.
		sim.people[0].p = idle.Games.SPOTS[2][1]
		game._update_view()
		game.art.rooms.get_node("Wall1W").hide()
		match mode:
			"north": game.art.rooms.get_node("Wall1N").hide()
			"hidden": game.ui.hide()
			"touch": game.pointing = true
			"auto": sim.people[0].auto = false
			"queue": sim.queue(0,1,Vector2(5.,5.),"客厅")
			"pause": sim.pace = 0.
			"page": game.ui.page = "生活"
			"motion": game.ui.motion_off = true
			"manual": sim.manual = true
			"bath": sim.people[0].bath_wait = true
			"player": sim.select(0)
			"team": sim.join(0)
			"busy": game.snapping = true
		idle.prepare(game,1,false)
		check(idle.scene.is_empty() and not game.art.idle_caption.visible,"裁切不绕过占用 "+mode)
		game.pointing = false
		game.snapping = false

func window_and_return() -> void:
	fresh()
	game.yaw = 0.
	sim.people[0].p = idle.Games.SPOTS[2][1]
	game._update_view()
	at(1.)
	check(idle.scene.get("ids") == [0] and not idle.scene.has("id"),"北窗独处")
	check(not idle.pose(game,0).is_empty() and not game.art.idle_caption.visible,"看窗外只做动作")
	at(5.)
	check(idle.scene.is_empty(),"看窗结束")
	pair([0,1])
	game.art.icons[0].text = sim.HEROES[0]
	sim.time = 1.1
	idle.elapsed = 1.1
	idle.caption(game,game.art.idle_caption)
	check(not game.art.idle_caption.visible,"有标签时让位")
	at(3.)
	check(not game.art.idle_caption.visible,"没有首句就没有答句")
	pair([0,1])
	at(1.)
	var cfg:ConfigFile = sim.snapshot()
	check(sim.read_config(cfg),"读取临时快照")
	idle = sim.days.habits.idle
	check(idle.scene.is_empty(),"读档不续播")
	game._update_view()
	check(not game.art.idle_caption.visible,"读档后不残留旧字")
	pair([0,1])
	at(1.)
	sim.people[0].auto = false
	at(1.2)
	sim.people[0].auto = true
	at(2.)
	check(idle.scene.is_empty(),"中断后不立即重播")
	at(45.)
	check(idle.scene.get("ids") == [0,1],"冷却后自然恢复")

func invites() -> void:
	for choice in ["decline","accept"]:
		pair([0,1])
		at(1.)
		var habits = sim.days.habits
		habits.schedule(sim,0)
		check(not habits.invite.is_empty(),"正常邀约 "+choice)
		at(1.2)
		check(idle.scene.is_empty() and not game.art.idle_caption.visible,"邀约优先")
		check(habits.respond(sim,choice),"回应 "+choice)
		if choice == "accept":
			check(not habits.runs.is_empty(),"接下邀约")
			var row:Dictionary = habits.runs.values().front()
			sim.select(row.lead)
			sim.manual = true
			habits.update(sim,.08)
			check(habits.runs.is_empty(),"手动接管中止邀约")
		else:
			check(habits.runs.is_empty() and habits.invite.is_empty(),"婉拒后释放")

func street() -> void:
	sim = game.Sim.new(game.district.get_meta("paths"))
	game.sim = sim
	game.art.sim = sim
	game.ui.sim = sim
	# 正向路线复现固定的旧演出时序。触碰与占用另在 guards 中逐项中断。
	if dir.is_empty() or ("--idle-nc031" in OS.get_cmdline_user_args() and "--idle-seed" in OS.get_cmdline_user_args()):
		game.art.moments.rng.seed = 1
	if "--idle-nc031" in OS.get_cmdline_user_args() and "--idle-waltz" in OS.get_cmdline_user_args():
		game.art.moments.rng.seed = 5
	game.art.moments.reset()
	game.photo_wall.invalidate()
	game.reset_camera()
	sim.days.tale.key = "daily" if "--idle-nc031" in OS.get_cmdline_user_args() else "end"
	sim.days.purse.unlock()
	sim.date = 25
	sim.minutes = 750.
	sim.select(4)
	idle = sim.days.habits.idle
	for i in 5:
		sim.people[i].auto = true
	game._update_view()
	game.ui.render()

func walk(place:String) -> void:
	sim.detach(1)
	sim.detach(3)
	check(sim.visit(place),"步行到"+place)
	for j in 300:
		game._play_frame(.08)
		if sim.team(4).all(func(i):return sim.people[i].tasks.is_empty()):
			break
	check(sim.actor().zone == 1 and sim.actor().tasks.is_empty(),"正常到家")
	sim.choose_preset(0)
	game._play_frame(.08)

func turn_to_wall() -> void:
	for j in 6:
		game.held[KEY_Q] = true
		game._play_frame(.08)
	game.held.clear()

func routes() -> void:
	for place in ["客厅","沙发"]:
		var seen := 0
		for j in 5:
			street()
			photo("1002",21,3)
			walk(place)
			if place == "沙发" and game.ui.phone and root.size in [Vector2i(1280,800),Vector2i(960,720)]:
				var paper:Sprite3D = game.photo_wall.paper[3]
				var bounds:Rect2 = idle._paper_bounds(game.camera,paper)
				check(root.get_visible_rect().encloses(bounds) and not idle._enough_in_view(game,paper),"照片入画但被界面盖住")
				check(idle.scene.is_empty() and not game.art.idle_caption.visible,"默认触屏静默")
				turn_to_wall()
				check(idle._enough_in_view(game,paper),"轻转后相纸可见")
				print("TOUCH ",j," default ",bounds," after ",idle._paper_bounds(game.camera,paper))
			var first := false
			var answer := false
			var valid := true
			for k in 85:
				game._play_frame(.08)
				var label:Label = game.art.idle_caption
				var active:bool = idle.scene.has("id")
				var in_first:bool = active and idle.elapsed >= .45 and idle.elapsed < 2.35
				var in_answer:bool = active and idle.elapsed >= 2.5 and idle.elapsed < 5.2
				valid = valid and label.is_visible_in_tree() == (in_first or in_answer)
				if label.is_visible_in_tree():
					if label.text == idle.Lines[[0,2]][0]:
						valid = valid and in_first and not answer
						first = true
					elif label.text == idle.Lines[[0,2]][1]:
						answer = true
						valid = valid and first and in_answer
					else:
						valid = false
					valid = valid and clear_caption(2 if answer else 0)
			check(valid,"逐帧顺序、头顶和避让 "+place+" "+str(j))
			if first and answer:
				seen += 1
			print("ROUTE ",place," ",j," first ",first," answer ",answer)
		print("ROUTES ",place," ",seen,"/5")
		if place == "沙发":
			check(seen > 0,"沙发路线可以自然触发")

func projections():
	var cam:Camera3D = game.camera
	var screen := root.get_visible_rect()
	print("VIEW ",screen," current ",cam.position," aim ",cam.global_rotation," yaw ",game.yaw)
	for i in 4:
		var pic:Sprite3D = game.photo_wall.paper[i]
		var size:Vector2 = game.photo_wall.paper[3].texture.get_size()
		var scale := minf(.663/size.x, (.46 if i < 2 else .366)/size.y)
		var corners := Rect2(cam.unproject_position(pic.global_position),Vector2.ZERO)
		for x in [-.5,.5]:
			for y in [-.5,.5]:
				var p:Vector3 = pic.to_global(Vector3(x*size.x*scale,y*size.y*scale,0.))
				corners = corners.expand(cam.unproject_position(p))
		print("PAPER ",i," center ",cam.unproject_position(pic.global_position)," box ",corners," inside ",corners.intersection(screen).get_area()/corners.get_area())
func capture(id:String):
	for j in 2:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(dir.path_join(id+".png")) == OK,id)
	print("FRAME ",id," time ",sim.time," target ",game.camera.position," caption ",game.art.idle_caption.visible)

func film() -> void:
	street()
	print("START ",sim.people.map(func(a):return a.p)," ",sim.actor().zone," photos ",game.photo_subjects())
	for j in 3:
		await RenderingServer.frame_post_draw
	game.take_photo()
	for j in 240:
		if not game.snapping:
			break
		await process_frame
	if sim.days.photos.is_empty():
		print("PHOTO ERROR")
		quit(1)
		return
	var shot:Dictionary = sim.days.photos.front()
	var record:Dictionary = sim.days.Wall.subjects(sim.days,shot.id)
	print("PHOTO ",record)
	if not (0 in record.who and 2 in record.who):
		print("PHOTO NOT IN FRAME")
		quit(1)
		return
	game.ui.show_page("客厅照片墙")
	var attach:Button
	for node in game.ui.content.find_children("*","Button",true,false):
		if node.text == "贴最近一张":
			attach=node
			break
	check(attach!=null and not attach.disabled,"first pin available")
	if attach:
		attach.pressed.emit()
	check(sim.days.wall.position(shot.id) == 3,"initial photo in slot 3")
	game.ui.show_page("")
	for j in 14:
		await process_frame
	game.ui.render()
	if "--idle-nc031" in OS.get_cmdline_user_args() and "--idle-settle" in OS.get_cmdline_user_args():
		for j in 2:
			game._play_frame(.064)
	walk("沙发")
	if "--idle-nc031" in OS.get_cmdline_user_args():
		await timing()
		return
	if game.ui.phone and root.size in [Vector2i(1280,800),Vector2i(960,720)]:
		await capture("blocked")
		check(idle.scene.is_empty() and not game.art.idle_caption.visible,"触屏遮挡时静默")
		turn_to_wall()
	projections()
	print("ARRIVE ",game.photo_wall.observe(game)," scene ",idle.scene," camera ",game.camera.position)
	for j in 17:
		game._play_frame(.08)
	print("NIGHT ",sim.days.night.active," suggest ",sim.days.night.suggest(sim)," tasks ",sim.people.map(func(p):return p.tasks.size())," habits ",sim.days.habits.invite," card ",game.ui.invite_button.text)
	print("first ",game.art.idle_caption.get_global_transform_with_canvas().origin," ",game.art.idle_caption.is_visible_in_tree()," ",idle.scene)
	check(game.art.idle_caption.visible and above(0),"first caption")
	await capture("first")
	game.ui.hide()
	check(not game.art.idle_caption.visible,"隐藏界面立即关字")
	game.story_log.entry.hide()
	for item in game.art.icons:
		item.hide()
	await capture("first-clean")
	game.ui.show()
	game.art.idle_caption.hide()

	for j in 19:
		game._play_frame(.08)
		if idle.scene.is_empty():
			print("CUT ",j," ",sim.time)
			break
	print("answer ",game.art.idle_caption.get_global_transform_with_canvas().origin," ",game.art.idle_caption.is_visible_in_tree()," ",idle.scene)
	check(game.art.idle_caption.visible and above(2),"second caption")
	await capture("answer")
	game.ui.hide()
	check(not game.art.idle_caption.visible,"隐藏界面立即关字")
	game.story_log.entry.hide()
	for item in game.art.icons:
		item.hide()
	await capture("answer-clean")
	game.ui.show()
	for j in 3:
		game.held[KEY_D]=true
		game._play_frame(.08)
	game.held.clear()
	game._play_frame(.08)
	projections()
	await capture("step")
	for j in 4:
		game.held[KEY_Q]=true
		game._play_frame(.08)
	game.held.clear()
	projections()
	await capture("turn")

func square() -> void:
	# 触屏无头默认方形画布保留独立断言，实际菜单触点由视口分发。
	root.size = Vector2i(1280,1280)
	await process_frame
	check(root.get_visible_rect().size == Vector2(1280,1280),"方形画幅")
	pair([0,1])
	game.ui.render()
	var state := snapshot()
	at(1.25)
	check(clear_caption(0) and game.art.idle_caption.text == idle.Lines[[0,1]][0],"方形首句")
	at(3.78)
	var label:Label = game.art.idle_caption
	var button:Button = game.ui.invite_button
	var anchor:Vector2 = game.camera.unproject_position(game.art.icons[1].position+Vector3.UP*.16)
	var box := Rect2(anchor-label.size*.5,label.size)
	var button_rect := button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,button.size)
	check(button.is_visible_in_tree() and box.intersects(button_rect),"方形答句确实碰到按钮")
	check(not label.visible and idle.scene.get("ids") == [0,1] and game.art.models[0].visible and game.art.models[1].visible,"只让出文字，伙伴仍在场")
	check(snapshot() == state,"方形不改人物、任务与物品")
	# 另起独立场景，重新验触摸接管。
	pair([0,1])
	at(1.25)
	check(clear_caption(0),"触控前首句在场")
	var menu:Button = game.ui.compact
	var point := menu.get_global_transform_with_canvas() * (menu.size*.5)
	for down in [true,false]:
		var tap := InputEventScreenTouch.new()
		tap.index = 7
		tap.position = point
		tap.pressed = down
		root.push_input(tap,true)
		await process_frame
	check(game.ui.expanded,"触摸菜单正常打开")
	at(1.3)
	check(idle.scene.is_empty() and not label.visible,"菜单接管")
	game.ui.expanded = false
	game.ui.sync_tray()
	street()
	photo("1002",21,3)
	walk("沙发")
	var view:Dictionary = game.photo_wall.observe(game)
	check(view.occupants[0] == [0,2] and sim.selected == 4,"原队员与玩家都在场")
	var paper:Sprite3D = game.photo_wall.paper[3]
	var bounds:Rect2 = idle._paper_bounds(game.camera,paper)
	check(not bounds.intersects(root.get_visible_rect()) and idle.scene.is_empty() and not label.visible,"默认照片出画静默")
	turn_to_wall()
	check(idle.scene.get("ids") == [0,2],"轻转后自然同看")
	var valid := true
	var seen := [false,false]
	for j in 64:
		game._play_frame(.08)
		var index := 0 if idle.elapsed >= .45 and idle.elapsed < 2.35 else 1 if idle.elapsed >= 2.5 and idle.elapsed < 5.2 else -1
		if index < 0:
			valid = valid and not label.visible
			continue
		seen[index] = true
		valid = valid and clear_caption([0,2][index]) and label.text == idle.Lines[[0,2]][index]
	check(seen == [true,true],"轻转后两句都出现")
	check(valid,"轻转后每帧头顶和避让")
	print("SQUARE ",root.get_visible_rect()," default ",bounds," after ",idle._paper_bounds(game.camera,paper))

func run() -> void:
	var scene = load("res://snow_street/life.tscn")
	if not scene:
		quit(2)
		return
	if dir.is_empty():
		var args := OS.get_cmdline_user_args()
		root.size = Vector2i(1280,800)
		if "--idle-narrow" in args:
			root.size = Vector2i(960,720)
		elif "--idle-wide" in args:
			root.size = Vector2i(1440,648)
	game = scene.instantiate()
	if not "sim" in game or not game.ui:
		quit(2)
		return
	game.set_process(false)
	root.add_child(game)
	game.set_process(false)
	game.chatter.enabled = false
	game.music.enabled = false
	game.eve.audio = false
	if dir.is_empty() and "--idle-nc031" in OS.get_cmdline_user_args():
		await schedule_checks()
		random_checks()
		if game.ui.phone and root.size == Vector2i(1280,800):
			offer_checks()
	elif dir.is_empty():
		fresh()
		print("VIEW ",root.size," ",root.get_visible_rect()," touch ",game.ui.phone)
		pairs()
		guards()
		window_and_return()
		window_cut()
		invites()
		routes()
		if game.ui.phone:
			await square()
	else:
		await film()
		print("SCREEN failures=",failed)
	game.free()
	print("SNOW_NYE_IDLE checks=",checks," failures=",failed)
	quit(1 if failed else 0)

# NC031 单独运行。复用上面的正式快门、贴图和步行，保持原实拍及无头入口不变。
func timing() -> void:
	var early := "--idle-early-offer" in OS.get_cmdline_user_args()
	var turn := "--idle-turn" in OS.get_cmdline_user_args()
	var label:Label = game.art.idle_caption
	var duo := [0,2]
	var due := [sim.people[0].next_idle,sim.people[2].next_idle]
	var paper:Sprite3D = game.photo_wall.paper[3]
	var yaw:float = game.yaw
	var count := [0,0]
	var valid := true
	var ready := true
	var ended := false
	var last := -1
	var start := -1.
	var released := -1.
	var previous := []
	var covers := [0.,0.,0.]
	var early_sent := false
	# 到达后只允许前三个观察步出现遮挡，下一次正常更新必须撤掉同一张照片的预备动作。
	var covered_at := -1
	var withdrawn := false
	var silent := true
	var covered_frames := 0
	var cleared := false
	var answer_offer := false
	var on_start := -1.
	var m = game.art.moments
	var last_kind := ""
	var draws := 0
	var held_rng:int = 0
	var released_draw := -1.
	var random_ok := true
	var log := FileAccess.open(dir.path_join("samples.csv"),FileAccess.WRITE)
	log.store_line("frame,time,elapsed,slot,line,card,existing_view_check,due0,due2,tasks0,tasks2,offer,card_cover,friend_cover")
	check(root.size == Vector2i(1280,800) and game.ui.phone and sim.pace == 1.,"默认触屏")
	check(not label.visible,"抵达时尚未开口")
	check(duo.all(func(i):return sim.people[i].auto and sim.people[i].tasks.is_empty()) and due[0] == due[1],"同行者空闲且同时到点")
	await capture("arrive")
	if turn:
		turn_to_wall()
	for k in (365 if "--idle-waltz" in OS.get_cmdline_user_args() else 265):
		var old_rng:int = m.rng.state
		game._play_frame(.08)
		var kind:String = m.current.get("kind","")
		if last_kind != kind:
			print("NC031_RANDOM t=",sim.time," kind=",kind," ids=",m.current.get("ids",[])," quiet=",m.quiet," delay=",m.delay," wind=",m.run_left)
			last_kind = kind
		if start >= 0. and sim.time-start < 5.2:
			random_ok = random_ok and old_rng == m.rng.state
			if m.quiet >= m.delay or (m.run_left > 0. and m.quiet >= 4.45 and "breath" not in m.recent):
				draws += 1
				held_rng = m.rng.state
		if start >= 0. and sim.time-start >= 5.2 and old_rng != m.rng.state and released_draw < 0.:
			released_draw = sim.time
		var line:int = idle.Lines[duo].find(label.text) if label.is_visible_in_tree() else -1
		var card:bool = game.ui.invite_button.is_visible_in_tree()
		var visible:bool = idle._enough_in_view(game,paper,last >= 0)
		var a:Dictionary = sim.people[0]
		var b:Dictionary = sim.people[2]
		var offer:int = sim.days.habits.invite.get("lead",-1)
		var state := [idle.scene.get("slot",-1),line,card,visible,a.next_idle,b.next_idle,a.tasks.size(),b.tasks.size(),offer]
		var row := [k,sim.time,idle.elapsed]+state
		var shortcut:Control = game.ui.get_node_or_null("FriendHabits")
		var share := paper_cover(paper,shortcut)
		var stage := 0 if last < 0 and line < 0 else 2 if line == 1 or last == 1 else 1
		if (last < 0 or line >= 0) and not ended:
			covers[stage] = maxf(covers[stage],share)
		var card_share := paper_cover(paper,game.ui.invite_button)
		row.append_array([card_share,share])
		log.store_csv_line(PackedStringArray(row))
		if early and not early_sent and not card and visible and idle.scene.has("id"):
			# 构造反例，只提前调用第三人的真实选活动入口，不动卡片、相纸或镜头。
			early_sent = true
			sim.days.habits.schedule(sim,1)
			game.ui.render()
			await capture("early")
			var invite:Dictionary = sim.days.habits.invite
			check(not invite.is_empty() and invite.lead not in duo and invite.mate not in duo,"第三人邀请不占墙前两位")
			# 主动邀约在本步采样后才绘制。保留原 CSV 的更新顺序，另记同一步的绘制结果。
			share = paper_cover(paper,shortcut)
			visible = idle._enough_in_view(game,paper)
			covers[0] = maxf(covers[0],share)
		if not turn and not withdrawn:
			silent = silent and not label.visible and not idle._first_shown and last < 0
			var overlap := share if early else card_share
			var matching := early_sent and not card if early else card and offer < 0
			if covered_at < 0 and k < 3 and matching and overlap > .5 and not visible:
				covered_at = k
				silent = silent and idle.scene.has("id") and idle.scene.slot == 3 and idle.scene.ids == duo
				silent = silent and paper.is_visible_in_tree() and [a.next_idle,b.next_idle] == due
				print("NC031_BLOCK card=", "friend" if early else "goal"," frame=",k," cover=",overlap," time=",sim.time)
			elif covered_at >= 0 or k == 2:
				var cancelled:bool = covered_at >= 0 and k == covered_at + 1 and silent and idle.scene.is_empty()
				cancelled = cancelled and matching and overlap > .5 and not visible and idle.next_at == sim.time
				cancelled = cancelled and [a.next_idle,b.next_idle] == due and a.tasks.is_empty() and b.tasks.is_empty()
				check(cancelled,"卡片遮挡时撤掉预备动作")
				print("NC031_BLOCK withdrawn=",k," cover=",overlap," time=",sim.time," next_at=",idle.next_at," silent=",silent," ok=",cancelled)
				withdrawn = true
		if not turn and withdrawn and not cleared:
			# 从遮挡到卡片退场逐步核对，禁止重启预备、偷跑字幕或把两个卡片的先后倒置。
			if card_share > .5 or share > .5:
				covered_frames += 1
				valid = valid and not visible and idle.scene.is_empty() and not label.visible and not idle._first_shown
				valid = valid and idle.next_at <= sim.time
			else:
				cleared = true
				print("NC031_BLOCK clear=",k," blocked_steps=",covered_frames," time=",sim.time)
		if state != previous:
			print("NC031_EDGE ",row," moments=",game.art.moments.current.get("kind","")," ids=",game.art.moments.current.get("ids",[])," pending=",not game.art.moments.pending.is_empty())
			previous = state
		if not turn:
			valid = valid and game.yaw == yaw and not game.pointing and not game.contact.captured and not game.contact.multiple
		if label.is_visible_in_tree():
			if is_instance_valid(shortcut) and shortcut.is_visible_in_tree():
				var box := label.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,label.size)
				valid = valid and not box.intersects(shortcut.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,shortcut.size))
			valid = valid and line >= 0 and visible and idle.scene.get("slot") == 3 and idle.scene.ids == duo and clear_caption(duo[line])
			if line < 0:
				continue
			if start < 0.:
				start = sim.time-idle.elapsed
				on_start = share
				valid = valid and (turn or not card)
			valid = valid and not ended and (last == line or (last < 0 and line == 0) or (last == 0 and line == 1))
			if line == 1 and share > .5:
				var invite:Dictionary = sim.days.habits.invite
				answer_offer = answer_offer or (not invite.is_empty() and invite.lead not in duo and invite.mate not in duo)
			count[line] += 1
			last = line
			if count[line] == 2:
				await capture("first" if line == 0 else "answer")
			if line == 1 and count[line] == 29:
				await capture("tail")
		elif last == 1:
			ended = true
		if start >= 0.:
			var age:float = sim.time-start
			var expected := 0 if age >= .45 and age < 2.35 else 1 if age >= 2.5 and age < 5.2 else -1
			valid = valid and line == expected
			if [a.next_idle,b.next_idle] != due and released < 0.:
				released = age
			if age < 5.2:
				ready = ready and [a.next_idle,b.next_idle] == due and a.tasks.is_empty() and b.tasks.is_empty()
	log.close()
	print("NC031_COVER early=",early," peak_before_first_answer=",covers," first_onset=",on_start)
	if early:
		check(early_sent and covers[0] > .5,"开口前已有真实邀请遮住相纸过半")
		check(on_start < 0. or on_start <= .5,"相纸过半被挡仍开口")
		check(valid and not cleared and count == [0,0] and idle.next_at < 21. and duo.all(func(i):return sim.people[i].next_idle > due[0]),"撤预备不耗冷却，不推迟任务")
		print("NC031_EARLY_OFFER onset=",on_start," frames=",count," failures=",failed)
		return
	if "--idle-waltz" in OS.get_cmdline_user_args():
		check(draws > 0 and held_rng != 0 and random_ok and released_draw > 0.,"读完前不抽签，读完后恢复")
		print("NC031_WALTZ seed=5 due_frames=",draws," rng_intact=",random_ok," resumed=",released_draw," failures=",failed)
	check(valid and ended and (turn or (cleared and answer_offer)),"逐帧时段、遮挡、先后及无补话")
	check(count[0] == 24 and count[1] in [33,34],"两句完整")
	check(ready and released >= 5.2 and (turn or released <= 5.28) and duo.all(func(i):return sim.people[i].next_idle > due[0]),"读完到期即恢复")
	print("NC031_TIMING turn=",turn," frames=",count," durations=",count[0]*.08,",",count[1]*.08," released=",released," failures=",failed)

# 用相纸四个角的投影交集测量遮挡，独立于运行时的外接矩形判定。
func paper_cover(paper:Sprite3D, button:Control) -> float:
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		return 0.
	var half:Vector2 = paper.texture.get_size()*paper.pixel_size*.5
	var poly := PackedVector2Array()
	var clip := PackedVector2Array()
	for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
		var p:Vector2 = (corner*2.-Vector2.ONE)*half
		poly.append(game.camera.unproject_position(paper.to_global(Vector3(p.x,p.y,0.))))
		clip.append(button.get_global_transform_with_canvas()*(button.size*corner))
	var overlap := 0.
	for piece in Geometry2D.intersect_polygons(poly,clip):
		overlap += projected_area(piece)
	return overlap/projected_area(poly)

func projected_area(poly:PackedVector2Array) -> float:
	var twice := 0.
	for j in poly.size():
		twice += poly[j].cross(poly[(j+1)%poly.size()])
	return absf(twice)*.5

# 只走正式的空闲调度入口。独立计数，不改变原套件三种画幅的断言。
func schedule_checks() -> void:
	var label:Label = game.art.idle_caption
	for who in [[0],[1],[0,1]]:
		pair([0,1])
		at(.6)
		check(clear_caption(0),"到点前确有首句")
		for i in who:
			sim.people[i].next_idle = .7
		var before := snapshot()
		for clock in [.7,2.4,2.51,5.199]:
			sim.time = clock
			for i in who:
				sim.schedule(i)
			game._update_view()
			check(snapshot() == before and label.visible == (clock != 2.4),"不改状态或漏字 "+str([who,clock]))
		sim.time = 5.2
		for i in who:
			sim.schedule(i)
		check(who.all(func(i):return sim.people[i].next_idle > sim.time),"答句截止立即恢复 "+str(who))
	# 首句没显示、时间前跳或回退、同户读档均不能沿用旧的等待。
	for mode in ["before","unshown","forward","back","load","day","home","viewer","team","off","queued","night","tracks","window"]:
		if mode == "window":
			fresh()
			game.yaw = 0.
			sim.people[0].p = idle.Games.SPOTS[2][1]
			game._update_view()
			at(1.)
			check(idle.scene.get("ids") == [0] and not label.visible,"北窗确在场")
		else:
			pair([0,1])
			if mode == "before":
				at(.3)
			elif mode == "unshown":
				at(3.)
			else:
				at(1.)
				check(clear_caption(0),"开口后反例 "+mode)
		match mode:
			"before","unshown": check(not label.visible and idle.scene.has("id"),"准备中或跳过首句")
			"forward": sim.time = 23.
			"back": sim.time = .8
			"load":
				check(sim.read_config(sim.snapshot()),"读本次内存快照")
				idle = sim.days.habits.idle
			"day": sim.date += 1
			"home": sim.days.tale.key = "daily"
			"viewer": sim.select(3)
			"team": sim.join(1)
			"off": sim.people[1].auto = false
			"queued": check(sim.queue(1,1,Vector2(8.,4.),"客厅"),"新任务入队")
			"night": check(sim.days.night.join(sim),"接下现有邀约")
			"tracks": sim.tracks_occupant = 0
		var other:Array = sim.people[1].tasks.duplicate(true)
		if mode == "night":
			check(not other.is_empty() and not sim.people[0].tasks.is_empty(),"接下后原两人都有任务")
			sim.advance(0,.04,true)
			check(sim.people[0].moving or not sim.people[0].path.is_empty(),"赴约立即出发")
		else:
			sim.people[0].next_idle = .2
			sim.schedule(0)
			if mode == "tracks":
				check(sim.people[0].next_idle == .2,"寻迹先占用")
			else:
				check(sim.people[0].next_idle > sim.time,"不误拦调度 "+mode)
		if mode in ["queued","night"]:
			check(sim.people[1].tasks == other and not other.is_empty(),"保留已有任务 "+mode)
		if mode in ["home","day","viewer","team","night","queued","off"]:
			game._update_view()
			check(idle.scene.is_empty() and not label.visible,"立即结束 "+mode)
	# 把第三人放在同屋但不入相格，给它明确的非对话候选。
	pair([0,1])
	at(1.)
	sim.people[2].next_idle = 1.
	sim.people[2].p = Vector2(4.,4.6)
	sim.people[4].auto = false
	sim.schedule(2)
	var offer:Dictionary = sim.days.habits.invite
	check(sim.people[2].next_idle > sim.time and not offer.is_empty() and offer.lead == 2 and offer.mate == 3,"第三人按时邀请空闲伙伴")
	check(sim.days.habits.respond(sim,"accept"),"第三人邀约可接下")
	check(not sim.people[2].tasks.is_empty() and not sim.people[3].tasks.is_empty(),"第三人正常出发")
	for mode in ["page","walk","turn","press","select","pause"]:
		pair([0,1])
		at(.78)
		at(2.8)
		check(clear_caption(1),"答句确实出现 "+mode)
		match mode:
			"page": game.ui.page = "生活"
			"walk": game.held[KEY_D] = true
			"turn": game.yaw = -1.35
			"press": game.pointing = true
			"select": sim.select(0)
			"pause": sim.pace = 0.
		if mode == "walk":
			var pos:Vector2 = sim.actor().p
			game._play_frame(.08)
			check(pos != sim.actor().p,"手动走开")
			game.held.clear()
		else:
			game._update_view()
		check(idle.scene.is_empty() and not label.visible,"中断答句 "+mode)
		sim.pace = 1.
		game.pointing = false
		game.ui.page = ""
		sim.select(4)
		game.yaw = 1.4
		at(3.8)
		check(not label.visible and idle.scene.is_empty(),"不补话 "+mode)
	for speed in [1.,2.,4.]:
		pair([0,1])
		at(.6)
		sim.pace = speed
		sim.people[0].next_idle = .65
		var clean := true
		while sim.time < 5.2:
			game._play_frame(.04)
			if sim.time < 5.2:
				clean = clean and sim.people[0].next_idle == .65 and idle.scene.has("id")
		check(clean and sim.people[0].next_idle > sim.time,"按模拟时钟到点释放 "+str(speed))
	if game.ui.phone:
		pair([0,1])
		at(.8)
		at(3.)
		var pos:Vector2 = label.get_global_transform_with_canvas()*(label.size*.5)
		var state := snapshot()
		check(clear_caption(1),"触控前答句在场")
		for down in [true,false]:
			var tap := InputEventScreenTouch.new()
			tap.index = 6
			tap.position = pos
			tap.pressed = down
			tap.canceled = not down
			root.push_input(tap,true)
			await process_frame
			game._update_view()
		at(3.4)
		check(not label.visible and idle.scene.is_empty() and not game.pointing,"触到答句再取消不补话")
		check(state == snapshot() and not game.ui.expanded and game.ui.page == "","取消触摸不误派任务或开菜单")
	print("NC031_SCHEDULE checks=",checks," failures=",failed)

# 使用合成原片和实际 HUD 控件构造边界，不与实拍混计。
func random_checks() -> void:
	var m = game.art.moments
	var initial := checks
	var bad := failed
	for mode in ["solo","pair","prepare","past","hidden","greet","running","pending"]:
		pair([0,1])
		if mode in ["pair","pending"]:
			sim.teams = [[0],[1],[2],[4,3]]
			sim.people[3].p = sim.actor().p + Vector2(1.2,0.)
		at(.25 if mode == "prepare" else .75)
		check(game.art.idle_caption.visible == (mode != "prepare"),"准备和首句 "+mode)
		if mode == "hidden":
			game.yaw = -1.35
			game._update_view()
			check(idle.scene.is_empty(),"相纸出画")
		elif mode == "past":
			at(5.21)
		elif mode == "greet":
			check(m.greet(game,0,"head",0),"招呼优先")
			m.step(game,.05)
			game._update_view()
			check(m.current.get("kind") == "greet" and idle.scene.is_empty(),"招呼立即生效")
			continue
		elif mode == "running":
			var event:Dictionary = m.Choices.list(game,0.)[0]
			m.start(game,event)
			m.step(game,.06)
			check(m.current == event and m.elapsed > 0.,"已开始的动作继续")
			continue
		elif mode == "pending":
			m.notice_photo(game)
			check(m.pending.get("kind") == "portrait","快门接话已排队")
			for j in 110:
				m.step(game,.05)
				if not m.current.is_empty():
					break
			check(m.current.get("kind") == "portrait","原排队回应正常执行")
			continue
		m.quiet = m.delay
		var rng_state:int = m.rng.state
		var delay:float = m.delay
		if mode in ["solo","pair"]:
			for stamp in [.75,2.4,2.5,5.199]:
				at(stamp)
				m.step(game,.05)
				check(m.current.is_empty() and m.rng.state == rng_state and m.delay == delay and m.quiet >= delay,"保留到期机会 "+mode+str(stamp))
			sim.time = 5.2
		m.step(game,.05)
		check(not m.current.is_empty() and m.rng.state != rng_state and m.current.ids.size() == (2 if mode == "pair" else 1),"正常抽取 "+mode)
		print("NC031_DRAW ",mode," ",m.current.get("kind","")," ",m.current.get("ids",[]))
	print("NC031_MOMENTS checks=",checks-initial," failures=",failed-bad)

func offer_checks() -> void:
	var initial := checks
	var bad := failed
	for alternate in [false,true]:
		street()
		photo("1003",21,3)
		if alternate:
			photo("1004",21,2)
		for j in 2:
			game._play_frame(.064)
		walk("沙发")
		for j in 150:
			game._play_frame(.08)
			if not game.ui.invite_button.visible and idle.scene.has("id"):
				break
		check(not game.art.idle_caption.visible and idle.scene.has("id"),"卡片撤下后开始准备")
		var h = sim.days.habits
		h.schedule(sim,1)
		game.ui.render()
		var button:Button = game.ui.habits_menu.shortcut
		check(button.is_visible_in_tree() and h.invite.get("mate",-1) not in [0,2],"真实第三人邀请")
		var paper:Sprite3D = game.photo_wall.paper[3]
		if not alternate:
			game._play_frame(.08)
			check(paper_cover(paper,button) > .5 and idle.scene.is_empty() and idle.next_at <= sim.time,"主画面被挡，撤预备不计冷却")
			check(h.respond(sim,"decline"),"按原流程婉拒")
			game.ui.render()
			for j in 9:
				game._play_frame(.08)
			check(not button.visible and idle.scene.get("slot") == 3 and clear_caption(0),"遮挡解除后自然开口")
			print("NC031_UNCOVER slot=",idle.scene.get("slot",-1)," at=",sim.time)
		else:
			var left:Sprite3D = game.photo_wall.paper[2]
			for j in 14:
				if not idle._enough_in_view(game,left) and idle._enough_in_view(game,paper):
					break
				game.held[KEY_Q] = true
				game._play_frame(.02)
			game.held.clear()
			var picked:bool = not idle._enough_in_view(game,left) and idle._enough_in_view(game,paper)
			for j in 10:
				game._play_frame(.08)
			print("NC031_ALTERNATE yaw=",game.yaw," left=",paper_cover(left,button)," right=",paper_cover(paper,button)," slot=",idle.scene.get("slot",-1)," visible=",game.art.idle_caption.visible)
			check(picked and paper_cover(left,button) > .3 and button.visible,"同框两格仅右侧可读")
			check(idle.scene.get("slot") == 3 and idle.scene.get("id") == "1003" and clear_caption(0),"放弃被遮的左格，改看右格")
	print("NC031_OFFER checks=",checks-initial," failures=",failed-bad)
