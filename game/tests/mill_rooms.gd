extends SceneTree

## 不直接挪动角色，按实际步速走近所有点。无图形驱动时只做逻辑验证。
const Rooms = preload("res://mill_3d/town/rooms.gd")
const OUT := "res://builds/磨坊镇室内/"
var rooms := Rooms.new()
var stage := SubViewport.new()
var state := {}
var checks := 0
var failures := 0
var shots := 0
var exits := 0
var points := 0
var floors := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool,why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("%s-%d %s：%s"%[rooms.room_id,rooms.level,rooms.mode,why])


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := stage.get_texture().get_image().get_region(Rect2i(0,0,1280,588))
	_check(picture.save_png(OUT+file+".png")==OK,"无法保存 "+file)
	shots += 1


func _verify() -> void:
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	stage.size = Vector2i(1280,800)
	stage.disable_3d = true
	stage.msaa_2d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	stage.add_child(rooms)
	rooms.changed.connect(func(title: String,line: String,choices: Array):
		_check(title != "" and line != "" and choices.size() in [1,2,3,4],"缺少提示或选项过多")
		_check_talker())
	rooms.set_hour.connect(func(hour: int,minute: int):
		state.day += 1
		state.minute = hour*60+minute)
	rooms.finished.connect(func(): exits += 1)
	await _tour()
	await _bakery(true)
	await _bakery(false)
	await _tasks()
	print("磨坊镇室内  %d 层 · %d 处含门与楼梯 · %d 项检查 · %d 张截图 · %d 失败"%[floors,points,checks,shots,failures])
	quit(1 if failures else 0)


func _check_talker() -> void:
	var voice := rooms.talker()
	if not rooms.paused:
		_check(voice == rooms.party.leader,"行走提示没有跟随领队")
		return
	if voice:
		_check(voice.is_visible_in_tree() and rooms._inspect.is_ancestor_of(voice),"气泡指向了隐藏的场景")
		if voice is Marker2D:
			_check(voice.get_parent()==rooms._piece and rooms._piece.key in ["taste","keeper","guild","dinner","grain"],"柜台没有可见居民")
	match rooms.mode:
		"plan","name","team","list","count","lamp","reply_bed","write":
			_check(voice == null,"操作提示或画外文字不该由在场人物说出")
		"keeper","deliver","stool","enrol","salt","apron":
			_check(voice is Marker2D,"居民的台词没有指向柜台")
		"taste","seat","speak": _check(voice == rooms._cast[0],"没有指向 Nobi")
		"guild":
			if not state.get("registered"): _check(voice == rooms._cast[4],"抱住柜台铃的 Yesbi 要说话")
		"counter":
			if rooms._piece.key=="mix": _check(voice == rooms._cast[2],"收到空罐子后应由 Bibi 提议去旧船")


func _start(id: String) -> void:
	state = {"minute":540,"day":1}
	rooms.begin(id,state)
	_check(rooms.level==1 and not rooms.paused and rooms.nearby=="","进门应能自由活动")


func _move(to: Vector2) -> void:
	for frame in 120:
		var offset := to-rooms.party.leader.position
		if offset.length()<0.1: break
		rooms.walk(offset.normalized(),true,minf(1.0/30.0,offset.length()/rooms.party.travel_speed(true)))
	_check(rooms.party.leader.position.distance_to(to)<0.1,"走不到 "+str(to))


func _use(key: String) -> void:
	_check(rooms.spots.has(key),"当前楼层找不到 "+key)
	if not rooms.spots.has(key): return
	_move(Vector2(640,320))
	_move(rooms.spots[key])
	for i in 15: rooms.walk(Vector2.ZERO,false,0.05)
	_check(rooms.nearby == key,"应该靠近 "+key+"，实际是 "+rooms.nearby)
	for actor in rooms.party.actors:
		_check(rooms.party.paths.allows(actor.position),"伙伴卡入家具")
	rooms.choose(0)
	if key in ["up","down"]:
		_finish_stairs()
		return
	if key=="exit": return
	_check(rooms.paused and rooms.mode!="","未打开 "+key)
	var start := rooms.party.leader.position
	rooms.walk(Vector2.RIGHT,true,0.1)
	_check(rooms.party.leader.position==start,"特写时仍能走路")


func _finish_stairs() -> void:
	var src := rooms.level
	var where := rooms.party.leader.position
	var original := state.duplicate(true)
	_check(rooms.crossing_stairs() and rooms.paused and rooms._stair_cover.visible,"开始切层即暂停探索")
	rooms.walk(Vector2.RIGHT,true,Rooms.STAIR_TIME*.35)
	rooms.choose(0)
	_check(rooms.level==src and rooms.party.leader.position==where and rooms.crossing_stairs(),"楼板遮住前不切层，按键不连跳")
	rooms.walk(Vector2.ZERO,false,Rooms.STAIR_TIME*.17)
	_check(rooms.level==3-src and rooms.crossing_stairs() and rooms.paused,"只在遮挡期间更换楼层")
	rooms.walk(Vector2.LEFT,true,Rooms.STAIR_TIME*.5)
	_check(not rooms.crossing_stairs() and not rooms.paused and not rooms._stair_cover.visible,"落脚后恢复探索")
	_check(rooms.party.leader.position==Rooms.PADS[3] and rooms.nearby==("up" if src==2 else "down"),"楼梯口落点和方向一致")
	_check(rooms._props[3].key==rooms.nearby and rooms._room.upper==(src==1),"楼梯、楼洞和楼板对应")
	_check(state==original,"切层保留步行前的随身物品、时钟与委托")


func _stair_interruptions() -> void:
	_start("05")
	_move(Vector2(1110,354))
	_check(rooms._stair_group.self_modulate.a<.5 and not rooms.crossing_stairs(),"从楼梯后方路过时让出角色，不能触发上楼")
	await _shot("05-楼梯背后")
	_move(Vector2(640,320))
	_move(rooms.spots.up)
	_check(is_equal_approx(rooms._stair_group.self_modulate.a,1.),"离开楼梯背后，扶手与踏板同时恢复")
	rooms.choose(0)
	rooms.walk(Vector2.ZERO,false,Rooms.STAIR_TIME*.22)
	await _shot("05-上楼-过梁前")
	rooms.cancel()
	_check(not rooms.paused and rooms.level==1 and rooms.nearby=="up","过梁前可回原层")
	rooms.choose(0)
	rooms.walk(Vector2.ZERO,false,Rooms.STAIR_TIME*.77)
	await _shot("05-上楼-过梁后")
	rooms.cancel()
	_check(not rooms.paused and rooms.level==2 and rooms.nearby=="down","过梁后不重复切层")
	rooms.cancel()
	_finish_stairs()


func _tour() -> void:
	await _stair_interruptions()
	for id in Rooms.HOUSES:
		_start(id)
		var house: Array = Rooms.HOUSES[id]
		rooms.choose(0)
		_check(rooms.mode=="plan","房间中央可以看布局")
		if id=="07": await _shot("07-2-看布局")
		rooms.cancel()
		for level in range(1,house.size()):
			_check(rooms.level==level,"楼层错误")
			var has_clock: bool = (id=="02" and level==1) or (id=="06" and level==2) or id=="17"
			_check((rooms._clock_minute>=0)==has_clock,"挂钟与房间用途不对应")
			if has_clock:
				var before: int = state.minute
				state.minute=1145
				rooms.walk(Vector2.ZERO,false,.016)
				_check(rooms._room.lit and rooms._clock_minute==1145,"天黑时挂钟与游戏时间不一致")
				if id=="06": await _shot("06-阁楼-晚间")
				state.minute=before
				rooms.walk(Vector2.ZERO,false,.016)
				_check(not rooms._room.lit and rooms._clock_minute==before,"白天恢复房间与挂钟")
			for i in 5:
				var ratio: float = Rooms.Party.Yard.RATIO[i]
				_check(is_equal_approx(rooms.party.actors[i].scale.x,rooms.party.leader.scale.x*ratio),"走动时角色比例不一致")
				_check(is_equal_approx(rooms._cast[i].scale.x,rooms._cast[0].scale.x*ratio),"特写时角色比例不一致")
			floors += 1
			await _shot("%s-%d-%s"%[id,level,house[0]])
			_move(Vector2(640,230))
			_check(rooms.nearby.is_empty(),"北窗附近不应出现出门提示")
			_move(Vector2(640,535))
			if level==1:
				_check(rooms.nearby=="exit" and rooms.spots.exit==Vector2(640,535),"一楼出口应在正下方")
			else:
				_check(rooms.nearby.is_empty() and not rooms.spots.has("exit"),"二楼只能从楼梯返回")
			for key in house[level]:
				points += 1
				_use(key)
				if key in ["up","down"]: continue
				rooms.cancel()
				_check(not rooms.paused and not rooms.editor.visible,"返回时仍在对话")
		_check(rooms.level==1,"不能返回底层")
		points += 1
		var before := exits
		_use("exit")
		_check(exits==before+1,"门口不能离开")


func _bakery(early: bool) -> void:
	_start("05")
	_use("taste")
	rooms.choose(0)
	rooms.choose(0 if early else 1)
	_check(state.apron==early,"试吃与睡懒觉分支错误")
	rooms.cancel()
	_use("up")
	state.minute = 1305
	_use("book")
	rooms.choose(0)
	rooms.choose(0)
	_check(state.attic_reply and state.basket,"回信遗漏枕头")
	if early: await _shot("05-3-阁楼回信")
	rooms.cancel()
	_use("bed")
	rooms.choose(0)
	_check(state.day==2 and state.minute==(420 if early else 600),"次日时间错误")
	rooms.cancel()
	_use("down")
	_use("taste")
	if early:
		_check(rooms.editor.visible and rooms.mode=="name","未打开起名框")
		rooms.editor.text = "河岸蜜苹果"
		await _shot("05-4-给面包起名")
		rooms.editor.text_submitted.emit(rooms.editor.text)
		_check(state.bread_name=="河岸蜜苹果" and not rooms.editor.visible,"名字未写上黑板")
		await _shot("05-5-小黑板")
		rooms.cancel()
		rooms.begin("05",state)
		_use("taste")
		_check(rooms.mode=="counter" and state.bread_name=="河岸蜜苹果","重进房间丢了名字")
		_check(rooms.talker() == null,"画外客人点单不能算作面包师的对白")
	else:
		_check(state.get("breakfast",false) and not state.has("bread_name"),"炉边没有留早餐")
	rooms.cancel()


func _tasks() -> void:
	_start("01")
	for key in ["grain","wheel","mill"]:
		_use(key)
		if key=="wheel": await _shot("01-3-开轮")
		if key=="mill": rooms.choose(0)
		rooms.cancel()
	_check(state.get("sack",false),"接粮后应能开磨装袋")
	_start("02")
	_use("up")
	_use("ice")
	_check(not state.get("spring_bell",false),"融冰钟不能替代迎春钟")
	rooms.cancel()
	_use("spring")
	rooms.choose(0)
	var held := true
	for frame in 72:
		rooms.walk(Vector2.ZERO,false,1.0/30.0)
		var paw := rooms._inspect.to_local(rooms._cast[4].body.get_node("LeftHand").global_position)
		var ring := rooms._piece.transform*rooms._piece.ring()
		held = held and is_equal_approx(paw.distance_to(ring),154.0)
		if frame==20: await _shot("02-3-拉响小钟")
	_check(state.get("spring_bell",false) and held,"迎春钟未响或绳端脱手")
	rooms.choose(0)
	rooms.cancel()
	rooms.cancel()
	_finish_stairs()
	_check(rooms.level==1 and not rooms.paused,"二层退回错误")
	_start("03")
	state.scarf = true
	_use("guild")
	_check(rooms._wardrobe.worn and rooms._cloth[4].visible,"围巾在室内丢失")
	rooms.choose(0)
	rooms.choose(0)
	_check(rooms.editor.visible,"公会未打开队名输入")
	rooms.cancel()
	_check(not rooms.editor.visible and not state.has("team_name"),"取消取名仍保存")
	_use("guild")
	rooms.choose(0)
	rooms.choose(0)
	rooms.editor.text = "河风"
	rooms.choose(0)
	rooms.cancel()
	_use("photo")
	rooms.choose(1)
	rooms.choose(0)
	_check(state.get("registered",false) and state.get("team_name")=="河风" and state.get("group_pose")==1,"五人登记未保存")
	await _shot("03-2-公会合影")
	rooms.cancel()
	_use("requests")
	_check(state.get("errand",false),"不能接委托")
	rooms.cancel()
	_commission()
	_start("06")
	_use("list")
	for i in 4: rooms.choose(0)
	_check(state.get("station_checked",false) and not state.get("Y5",false),"点数旅客不应代为回铃")
	rooms.cancel()
	_start("07")
	_use("seat")
	rooms.cancel()
	_use("knot")
	rooms.choose(0)
	rooms.choose(0)
	_check(state.get("knot",false),"船结没系好")
	rooms.cancel()
	_start("12")
	_use("dry")
	_check(not state.has("print_step"),"不能跳到晾纸")
	rooms.cancel()
	for key in ["carve","dye","paper","dry"]:
		_use(key)
		rooms.cancel()
	_check(state.get("print_step")==4,"拓印顺序错误")
	for answer in 2:
		_start("17")
		_use("wage")
		rooms.choose(answer)
		rooms.choose(0)
		_check(state.get("spokesperson")==["speak","stand"][answer] and state.get("wages",false),"工钱遗漏")
		rooms.cancel()
		_use("market_list")
		_check(state.get("market_checked",false) and not state.get("Y1",false),"冰市名册不能代为回铃")
		rooms.cancel()


func _commission() -> void:
	rooms.begin("05",state)
	_use("taste")
	rooms.choose(0)
	rooms.choose(0)
	rooms.cancel()
	_use("taste")
	_check(state.get("copper",false),"面包房小铜铃未领取")
	rooms.cancel()
	rooms.begin("02",state)
	_use("keeper")
	rooms.choose(0)
	_check(state.get("delivered",false),"守钟人没有收到小铜铃")
	rooms.cancel()
	_use("up")
	_use("spring")
	rooms.choose(0)
	rooms.cancel()
	rooms.begin("03",state)
	_use("requests")
	_check(state.get("paid",false),"委托没有报酬")
	rooms.cancel()
	rooms.begin("05",state)
	_use("taste")
	_check(state.get("home_supper",false),"委托后没有春饼")
	rooms.cancel()
	_use("up")
	_use("book")
	rooms.choose(0)
	rooms.choose(0)
	rooms.cancel()
	_use("book")
	rooms.choose(0)
	_check(state.get("lamp_letter",false),"没收到有关船灯的回信")
	rooms.cancel()
	_use("down")
	_use("taste")
	_check(state.get("jar",false),"没有拿到蜜饯罐")
	rooms.cancel()
