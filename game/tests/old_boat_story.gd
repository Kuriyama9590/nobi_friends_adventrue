extends SceneTree

## 真实键鼠事件和 Vulkan 出图。测试用的合影只写入构建目录。
const Story = preload("res://old_boat/story.gd")
const Art = preload("res://actor/art.gd")
const Step = Story.Step
const OUT := "res://builds/旧船的灯-河岸探索/"
var game: Story
var checks := 0
var failed := 0
var receipts := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool,description: String) -> void:
	checks += 1
	if not ok:
		push_error(description+"，当前处于 "+Step.keys()[game.step]+"，位置 "+str(game.party.leader.position))
		failed += 1


func _key(code: Key,pressed := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	root.push_input(event,true)


func _tap(code: Key) -> void:
	_key(code)
	_key(code,false)


func _click(at: Vector2,button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = button
		event.pressed = down
		root.push_input(event,true)


func _walk(key: Key,ticks: int) -> void:
	_key(key)
	_tick(ticks)
	_key(key,false)


func _tick(count: int) -> void:
	for i in count: game._process(1.0/30)


func _go(key: String) -> void:
	var goal: Vector2 = Story.SPOTS[key]
	game.party.walk_to(goal)
	for i in 600:
		if game.party.route.is_empty(): break
		game._process(1.0/30)
	_tick(19)
	_check(game.party.leader.position.distance_to(goal) < 3,"可走到 "+key)


func _interact(state: int) -> void:
	_tap(KEY_E)
	_check(game.step == state,"互动后应到 "+Step.keys()[state])


func _door(inside: bool) -> void:
	_go("enter" if inside else "exit")
	var previous := game.step
	_tap(KEY_E)
	_tick(62)
	_check(game.transition < 0 and game.party.indoor == inside,"走过门帘")
	_check(game.step == previous,"过门不跳过步骤")
	for member in game.party.actors:
		_check(game.world.paths.allows(member.position),"进出舱脚底合法")


func _save(title: String,clean := false) -> void:
	var was_visible := game.ui.visible
	if clean:
		game.party.focus = false
		game.party.queue_redraw()
		game.ui.hide()
	elif game.ui.folio.visible:
		# 手动推进剧情不会播放 Tween。让书页和翻牌走完整段真实帧。
		await create_timer(0.36).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image != null and image.save_png(OUT+title+".png") == OK,"导出 "+title)
	game.ui.visible = was_visible
	game.party.focus = true


func _start(reload_photo := false) -> void:
	game = Story.new()
	# 旧的导出图可以保留。只有第二次启动才读本轮保存的那一张。
	game.photo_path = OUT+"合影.png" if reload_photo else OUT+"未拍摄-%d.png" % Time.get_ticks_usec()
	root.add_child(game)
	game.photo_path = OUT+"合影.png"
	game.ui.folio.received.connect(func(): receipts += 1)
	game.set_process(false)
	_tick(16)
	await process_frame


func _page(expected: String) -> void:
	var book := game.ui.folio
	_check(book.visible == (expected != "") and book.page == expected,
		"应显示 "+(expected if expected else "场景")+"，当前书页 "+book.page)
	_check(game.ui.controls.visible == expected.is_empty(),"书页和场景控件互斥")


func _first_pages() -> void:
	var book := game.ui.folio
	_tap(KEY_B)
	_page("journal")
	_check(not book._letters and not book._unread,"遇到孩子前还没有回信")
	_check(book._task == game._task() and not book._log.contains("回信") and not book._log.contains("蜜饯罐")
		and not book._log.contains("照片"),"手记只写已发生的事")
	_tap(KEY_RIGHT)
	_page("journal")
	await _save("01-启示之书")
	_tap(KEY_ESCAPE)
	_page("")
	_click(Vector2(184,54))
	_page("journal")
	_tap(KEY_B)
	_page("")
	_tap(KEY_C)
	_page("collection")
	_check(book._photo == null and not game._saved,"未拍照也能查看空收藏册")
	_click(Vector2(385,365))
	_click(Vector2(892,372))
	_tap(KEY_RIGHT)
	_page("collection")
	_tap(KEY_E)
	_page("")
	_check(game.step == Step.MEET and game.party.route.is_empty(),"查看空册不会触发委托或点地移动")


func _pause_fall() -> void:
	_tick(7)
	var time := game.clock
	var chip := game.world.chip.position
	var foot := game.party.leader.position
	_tap(KEY_B)
	_page("journal")
	_walk(KEY_S,45)
	_check(game.step == Step.FALL and game.clock == time and game.world.chip.position == chip,
		"翻书时木片暂停滚落，回信尚未到达")
	_check(game.party.leader.position == foot,"翻书时方向键不带动领队")
	_tap(KEY_ESCAPE)
	_page("")
	_tick(1)
	_check(game.clock > time and game.party.leader.position == foot,"合书后剧情继续且不残留移动")


func _read_letter() -> void:
	var w := game.world
	_interact(Step.LETTER)
	_page("letter")
	_check(w.letter.visible and receipts == 0,"拆开回信后可以稍后再收")
	await _save("07-回信")
	_tap(KEY_ESCAPE)
	_page("")
	_tap(KEY_B)
	_page("letter")
	_tap(KEY_ESCAPE)
	_check(game.step == Step.LETTER and w.letter.visible and receipts == 0,"合书不算收好回信")
	_click(w.letter.global_position)
	_page("letter")
	_check(game.step == Step.LETTER and game.ui.folio._unread,"点击桌边的信直接打开未读页")
	_interact(Step.GATHER)
	_page("")
	_check(not w.letter.visible and receipts == 1,"第二次按 E 才收起桌上的回信")
	_tap(KEY_B)
	_page("journal")
	_tap(KEY_RIGHT)
	_page("letter")
	_check(not game.ui.folio._unread,"收好的信可以回看")
	_interact(Step.GATHER)
	_page("")
	_check(receipts == 1,"回看时不重复收信")


# 直接取当前原画的世界轮廓，不调用 hold_lamp，以免重新对齐后掩盖错位。
func _bounds(part: Art) -> Rect2:
	var points := part._silhouette()
	var bounds := Rect2(part.to_global(points[0]),Vector2.ZERO)
	for p in points:
		bounds = bounds.expand(part.to_global(p))
	return bounds


func _held(direction: Vector2,moving: bool) -> void:
	var w := game.world
	var actor := game.party.leader
	var lamp := w.lantern
	var place := "舱内" if game.party.indoor else "河岸"
	var pose := place+str(direction)+("走动" if moving else "站立")
	_check(w.carrying and lamp.lit and actor.facing == direction and game.party.walking == moving,pose+"提灯")
	var paw := actor.body.get_node("LeftHand/Paw" if direction.x != 0 else "RightHand/Paw") as Art
	var grip := lamp.to_global(w.Props.GRIP)
	_check(grip.distance_to(_bounds(paw).get_center()) < 0.1,pose+"提环在爪心")
	var wanted := w.CABIN_LAMP_SIZE if game.party.indoor else w.LAMP_SIZE
	_check(lamp.scale.is_equal_approx(Vector2.ONE*wanted),pose+"罐灯和领队同步缩放")
	# 蜜饯罐轮廓横向从 -39 到 39，玻璃描边宽 3.6。
	var width := lamp.global_transform.basis_xform(Vector2(81.6,0)).length()
	var ratio := width/_bounds(actor.head.get_node("Fruit") as Art).size.x
	_check(absf(ratio-0.2)<0.03,pose+"灯宽约为头宽两成，实测 %.3f" % ratio)


func _carry_in_four_directions() -> void:
	var keys := [KEY_LEFT,KEY_UP,KEY_RIGHT,KEY_DOWN]
	var directions := [Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN]
	for i in keys.size():
		_walk(keys[i],3)
		_held(directions[i],true)
		_tick(9)
		_held(directions[i],false)


func _album_pages() -> void:
	_page("album")
	_check(game.step == Step.DONE and game._saved and game._photo != null,"合影已落盘并翻开相册")
	await _save("12-相册")
	_tap(KEY_E)
	_page("card")
	await _save("12-羁绊卡")
	_tap(KEY_RIGHT)
	_page("back")
	await _save("12-牌背")
	_tap(KEY_LEFT)
	_page("card")
	_tap(KEY_E)
	_page("")
	_check(game.step == Step.DONE and not game.party.posing,"收起羁绊卡后结束合影")


func _reopen_collection(saved: Image) -> void:
	_check(game.ui.memories.visible and game._photo != null and game._saved,"重开后能看上次的合影")
	if game._photo != null and saved != null:
		var loaded := game._photo.get_image()
		loaded.convert(Image.FORMAT_RGBA8)
		saved.convert(Image.FORMAT_RGBA8)
		_check(loaded.get_size() == saved.get_size() and loaded.get_data() == saved.get_data(),"重开后合影逐像素一致")
	_click(Vector2(1160,54))
	_page("collection")
	await _save("12-收藏册")
	_click(Vector2(385,365))
	_page("album")
	await create_timer(0.36).timeout
	_click(Vector2(410,746))
	_page("collection")
	await create_timer(0.36).timeout
	_click(Vector2(892,372))
	_page("card")
	_click(Vector2(640,374))
	_page("back")
	_tap(KEY_ESCAPE)
	_page("")
	_tap(KEY_B)
	_page("journal")
	_check(not game.ui.folio._letters and not game.ui.folio._log.contains("照片"),"旧照不提前解锁新一轮手记和回信")
	_tap(KEY_ESCAPE)
	_check(game.step == Step.MEET and not game.world.lantern.is_visible_in_tree(),"相册不改变今日进度")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _start()
	var w := game.world
	var party := game.party
	await _save("01-河岸")
	await _first_pages()
	var initial := party.leader.position
	_walk(KEY_UP,10)
	_check(party.leader.position.y < initial.y,"向上")
	_walk(KEY_S,10)
	_walk(KEY_A,13)
	_check(party.leader.position.x < initial.x,"向左")
	_walk(KEY_RIGHT,13)
	_check(party.leader.position.distance_to(initial) < 0.5,"四向原路返回")
	_click(Vector2(634,230),MOUSE_BUTTON_WHEEL_DOWN)
	_tick(14)
	_check(w.zoom < 0.79,"滚轮拉远")
	_click(w.to_global(w.KIT))
	_tick(48)
	_check(game.has_jar and game.step == Step.MEET,"接委托前能翻布包")
	_interact(Step.MEET)
	_check(game.checked,"提前请 Banban 检查")
	_go("willow")
	_interact(Step.MEET)
	await _save("02-老柳树")
	_go("mill")
	_interact(Step.MEET)
	_check(w.mill.fast,"可拨动水车")
	await _save("03-磨坊")
	_go("picnic")
	_interact(Step.MEET)
	_tick(8)
	_check(game._resting,"自由野餐")
	await _save("04-野餐")
	_go("fish")
	_interact(Step.MEET)
	_tick(67)
	_interact(Step.MEET)
	_check(game.visits.has("caught"),"钓鱼收线")
	_go("sign")
	_interact(Step.MEET)
	_check(game.visits.size() >= 6,"可先逛多个地点")
	_click(w.to_global(Vector2(1490,1067)))
	_tick(60)
	_check(party.leader.position.distance_to(Vector2(1490,1067)) < 10,"鼠标点地")
	_walk(KEY_D,45)
	_check(w.Paths.PLANK.has_point(party.leader.position),"手动走到跳板中段")
	await _save("05-跳板",true)
	_walk(KEY_RIGHT,46)
	_check(game.step == Step.MEET and party.leader.position.x > 1930,"上船不触发剧情")
	_go("enter")
	_tick(18)
	await _save("06-小船",true)
	_door(true)
	_check(w.zoom_goal == 0.8,"初次展开整个小窝")
	await _save("06-内舱",true)
	for spot in ["basin","paper","tools","books","blanket"]:
		_go(spot)
		_interact(Step.MEET)
		_check(game.visits.has(spot),"可查看 "+spot)
	_go("kid")
	for i in 5: _click(Vector2(532,356),MOUSE_BUTTON_WHEEL_UP)
	_tick(32)
	_check(w.zoom > 1.4,"滚轮拉近")
	await _save("06-桌边",true)
	_interact(Step.ORDER)
	_interact(Step.CHANGE)
	_tap(KEY_1)
	_check(game.step == Step.CHANGE,"找零可重试")
	_door(false)
	_go("sign")
	_check(game.step == Step.CHANGE and not game.ui.panel.visible,"中途能离船")
	_door(true)
	_check(w.zoom_goal > 1.4,"回舱保留近看缩放")
	_go("kid")
	_interact(Step.CHANGE)
	await _save("07-找零")
	_tap(KEY_2)
	_check(game.step == Step.FALL,"找零正确")
	_pause_fall()
	_tick(59)
	_check(game.step == Step.LETTER,"掉落木片")
	await _read_letter()
	_check(game.has_jar and game.checked and not game.has_cord,"预先收集的道具保留")
	w.magnify(0.5)
	_door(false)
	_go("box")
	_interact(Step.TIE)
	_go("bag")
	_interact(Step.MAGIC)
	var jar := w.lantern
	_check(jar.handled and not jar.lit,"提手已固定")
	_interact(Step.CAST)
	_tick(34)
	_check(jar.lit,"施法点亮")
	await _save("08-聚光")
	_tick(32)
	_check(game.step == Step.READ,"可提灯走动")
	var origin := jar.position
	_go("picnic")
	_check(jar.position.distance_to(origin) > 500 and jar.position.distance_to(party.leader.position)<65,"允许提灯绕行")
	_carry_in_four_directions()
	_door(true)
	_carry_in_four_directions()
	var previous_zoom := w.zoom_goal
	w.magnify(w.MAX_ZOOM/previous_zoom)
	_tick(30)
	_held(Vector2.DOWN,false)
	await _save("08-提灯近看",true)
	w.magnify(previous_zoom/w.zoom_goal)
	_go("kid")
	_check(w.lantern == jar and jar.lit,"提着同一盏灯回船")
	_interact(Step.FIND)
	w.magnify(1.5)
	_tick(30)
	_check(not w.carrying and jar.rotation == 0 and jar.position == w.KID+Vector2(-98,-31)
		and jar.scale.is_equal_approx(Vector2.ONE*w.CABIN_LAMP_SIZE),"放稳在账本旁，保持舱内比例")
	await _save("09-照账本")
	_check(w.chip.modulate.a < 0.2,"离远看不清木片")
	_door(false)
	w.magnify(2)
	_go("gap")
	_check(w.chip.modulate.a > 0.9,"发光照出木片")
	await _save("10-寻物")
	_interact(Step.RECEIPT)
	_door(true)
	_go("kid")
	_interact(Step.HANG)
	_go("window")
	_interact(Step.PHOTO)
	_check(w.lantern == jar and jar.position == w.HOOK,"挂在篷下")
	_check(not w.carrying and jar.to_global(w.Props.GRIP).distance_to(w.inside_art.to_global(w.Hideout.HOOK)) < 0.1,
		"挂灯后提环正好对上舱内挂钩")
	_go("kid")
	_interact(Step.PHOTO)
	_check(party.posing,"可合影")
	_tap(KEY_1)
	_tap(KEY_2)
	_tap(KEY_ESCAPE)
	_check(not party.posing,"能取消合影")
	_interact(Step.PHOTO)
	_tap(KEY_2)
	_tick(24)
	await _save("11-排站位")
	_tap(KEY_3)
	for i in 5: await process_frame
	await _album_pages()
	var saved: Image = game._photo.get_image() if game._photo != null else null
	_door(false)
	_check(w.cover.lit,"外面可以看见窗里的光")
	w.magnify(0.45)
	_go("bag")
	_check(game.step == Step.DONE and w.lantern == jar and jar.position == w.HOOK,"散场后自由离船，灯留在窗前")
	await _save("13-夜归",true)
	_door(true)
	_go("kid")
	_check(jar.lit and jar.position == w.HOOK,"回来看灯")
	game.free()
	await _start(true)
	await _reopen_collection(saved)
	game.free()
	print("Old boat story: ",checks," checks, ",failed," failed")
	quit(1 if failed else 0)
