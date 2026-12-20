extends SceneTree
## 从地面投影、触点到真实角色移动。覆盖空房间、多人、反复撤销、六套自由摆设与重开。
const Home = preload("res://christmas/home.gd")
var game := Home.new()
var checks := 0
var failures := 0
var render := false
var base := "user://test-touch-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func tick(sec: float) -> void:
	for i in ceili(30*sec): game._process(1./30.)

func snap(id: String) -> void:
	if not render: return
	for i in 3: await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	expect(img.save_png("res://builds/verify/eve-"+id+".png")==OK,id)
	for bar in [game.editor.actions,game.editor.palette,game.editor.modes,game.rail,game.row]:
		if not bar.is_visible_in_tree(): continue
		for b in bar.get_children():
			expect(Rect2(0,0,1281,801).encloses(b.get_global_rect()),id+" 超出屏幕 "+b.text)

func mouse(p: Vector2, down:=true) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	game._unhandled_input(e)

func screen(p: Vector2) -> Vector2:
	return game.camera.unproject_position(Vector3(p.x,0,p.y))

func check_floor(id: int) -> void:
	# 从门口走到各个可站的半米采样点，检查的是逐帧踩到的位置。
	var entrance: Vector2 = game.house.entry(game.house.area())
	var visited := 0
	for y in range(1,int(game.span.y*2)):
		for x in range(1,int(game.span.x*2)):
			var goal := Vector2(x,y)*.5
			if not game._clear(goal) or entrance==goal: continue
			game.points[0] = entrance
			game.trail = game.route_to(goal)
			# 站在小于半步的死角时允许吸到最近的空处。
			var valid := true
			for k in 240:
				if game.trail.is_empty(): break
				var at: Vector2 = game.trail[0]-game.points[0]
				if at.length()<.025:
					game.move_friend(0,at)
					game.trail.remove_at(0)
					continue
				game.move_friend(0,at.limit_length(.115))
				if not game._clear(game.points[0]): valid = false
			visited += 1
			expect(valid and game.points[0].distance_to(goal)<.081,
				"房间 %d 从门口到 %s 实际 %s" % [id,goal,game.points[0]])
	print("Room %d floor samples %d" % [id,visited])
	game.stop_walk()
	game.points[0] = entrance
	game.move_friend(0,Vector2.ZERO)

func run() -> void:
	render = DisplayServer.get_name()!="headless"
	game.save_path = base+".cfg"
	game.photo_path = base+".png"
	root.add_child(game)
	game.set_process(false)
	# 此用例在同步循环里推进数分钟的输入，声音另由 christmas_chimes 独立验证。
	game.audio.sound_enabled(false)
	tick(.4)
	var ed := game.editor
	var home := game.house
	game.first_evening()
	tick(.35)
	await snap("welcome")
	game.move_in(2)
	expect(game.mode=="decorate" and ed.draft.size==2 and ed.draft.items.size()==15,"宽敞客厅预览")
	ed.cancel()
	tick(.35)
	await snap("arrival")
	for pt in [Vector2(4,1.3),Vector2(1.13,2.7),Vector2(4,5.1),Vector2(5.74,3.14)]:
		expect(game.ground(screen(pt)).distance_to(pt)<.01,"地面坐标互逆")
		mouse(screen(pt))
		tick(3.)
		expect(game.points[0].distance_to(pt)<.07,"触屏落点 %s → %s" % [pt,game.points[0]])
	game.panel("settings")
	game.instructions(true)
	tick(.2)
	await snap("help")
	expect(game.journal.visible and game.journal.text.contains("点单簿"),"操作说明")
	game.leave()
	game.start(5)
	game.confirm()
	game.come_home()
	game._process(1./60.)
	expect(game.poses[0].distance_to(Vector3(4,.022,5.5))<.01,"不按键，回家首帧已在门口")
	for i in [0,1,2,3]:
		mouse(screen(home.area().items[i].at))
		tick(6.)
		expect(game.station==i and game.mode=="choose","点家具进入 "+str(i))
		game.leave()
		tick(.75)
	game.expand_room()
	tick(.1)
	await snap("dimensions")
	ed.resize_to(2)
	ed.toggle_sizes()
	tick(.1)
	ed.add_piece(12)
	mouse(screen(Vector2(6,2)))
	mouse(screen(Vector2(6,2)),false)
	expect(ed.settle(),"点地摆好台灯")
	expect(ed.draft.items[-1].at.is_equal_approx(Vector2(6,2)),"点地坐标")
	mouse(screen(Vector2(6,2)))
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = screen(Vector2(7,2))
	game._unhandled_input(move)
	mouse(move.position,false)
	expect(ed.index==5 and ed.draft.items[-1].at.is_equal_approx(Vector2(7,2)),"拖动台灯")
	ed.cancel()
	expect(ed.draft.items[-1].at.is_equal_approx(Vector2(6,2)),"撤销拖动")
	ed.undo(false)
	expect(ed.draft.items.size()==5,"撤销新家具")
	for id in 6:
		if id:
			game.panel("rooms")
			game.change_room(id)
		var before: Dictionary = ed.draft.duplicate(true)
		var start := Time.get_ticks_usec()
		ed.bundle()
		print("Bundle %d, %d pieces, %.2f ms" % [id,ed.draft.items.size(),(Time.get_ticks_usec()-start)/1000.])
		expect(ed.draft.items.size()-before.items.size()>=6,"套装 "+str(id))
		expect(game.layout_problem(ed.draft)=="","不堵门 "+str(id))
		ed.undo(false)
		expect(ed.draft==before,"撤销套装")
		ed.undo(true)
		if id==0:
			tick(.1)
			await snap("furnished")
		ed.save()
		expect(game.mode=="free","保存房间 "+str(id))
		if game.mode!="free":
			quit(1)
			return
		tick(.35)
		await snap("area%d"%id)
		check_floor(id)
		for j in game.room.fixtures.size():
			game.walk_to_item(j)
			tick(8.)
			expect(game.mode in ["visit","choose"],"点地使用 %d / %d，停在 %s" % [id,j,game.points[0]])
			game.leave()
			tick(.66)
	game.start(2)
	game.leave()
	tick(.8)
	var copy := Home.Memory.new()
	expect(copy.load_from(game.save_path) and copy.home.current==0,"跨房间返回客厅后持久化")
	expect(copy.home.rooms.size()==6,"重开保留六间房间")
	game.queue_free()
	await process_frame
	for ext in [".cfg",".png",".cfg.tmp"]:
		if FileAccess.file_exists(base+ext): DirAccess.remove_absolute(base+ext)
	# Dummy 音频线程在节点释放后还需一轮混音来归还最后的采样。
	await create_timer(.15).timeout
	print("Christmas touch: %d checks, %d failed" % [checks,failures])
	quit(1 if failures else 0)
