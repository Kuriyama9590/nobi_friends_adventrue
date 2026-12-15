extends SceneTree

## 室内动作和近景时序另有专项。这里按玩家输入核对户外到各入口、交互后返回与时钟。
const Town=preload("res://mill_town/town.gd")
const OUT:="res://builds/磨坊镇/"
var town:=Town.new()
var checks:=0
var errors:=0
var render:=false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool,note: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		push_error(note)


func _shot(tag: String) -> void:
	if not render: return
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	_check(image.save_png(OUT+tag+".png")==OK,"截图 "+tag)


func _go(id: String) -> void:
	var p:=town.plan.stop(id)
	# 跳转仅定位领队。伙伴沿用实机停步时的让行规则，以免预设坐标跨进水里。
	town.party._arrive(p,[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
	town.party._park()
	for i in 5: town.party.actors[i].position=town.party._parking[i]
	town._map_time=0.0
	town._update_field(.01)
	for friend in town.party.actors:
		_check(town.plan.allows(friend.position),"可落脚 "+id+" "+friend.hero)
	if id!="flowers": _check(town.nearby==id,"停靠点串台 "+id+" / "+town.nearby)


func _finish_pan() -> void:
	for i in 76:
		if not town.focus_move.running(): return
		town._process(.065)
	_check(false,"推镜超时 "+town.location)


func _key(code: Key,pressed:=true,settle:=true) -> void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=pressed
	town._input(e)
	if settle: _finish_pan()


func _focus_sequence(id: String) -> void:
	_go(id)
	var original:=town.field.transform
	var foot:=town.party.leader.position
	var minute:=town.clock.minute
	_key(KEY_E,true,false)
	_check(town.focus_move.running() and town.field.visible and not town.active.visible,"先看街景 "+id)
	var last:=town.field.scale.x
	for i in 21:
		town._process((1.18 if town.focus_move.site is Town.Land.House else .98)/22)
		if id!="03": _check(town.field.visible and town.sun.visible and not town.active.visible and not town.focus_move._mix.visible,"外景全程保留原场 "+id)
		_check(town.field.scale.x>=last,"推近过程中突然回退 "+id)
		last=town.field.scale.x
		if i in [5,12,15,17,20]: await _shot("推镜-"+id+"-%02d"%i)
	_finish_pan()
	if id=="03":
		_check(town.active.visible and town.ui.panel.visible and not town.field.visible,"进入公会")
	else:
		_check(not town.active.visible and town.field.visible and town.sun.visible and town.field.scale.x>=last,"外景定镜不复位 "+id)
	await _shot("推镜-"+id+"-22")
	_key(KEY_ESCAPE,true,false)
	_check(town.focus_move.direction<0,"退出反向拉远 "+id)
	for i in 7: town._process(.055)
	if id=="03": await _shot("退镜-03")
	_finish_pan()
	_check(town.clock.minute==minute and town.party.leader.position==foot,"推镜暂停时钟和移动 "+id)
	_check(not town.active and town.field.transform.is_equal_approx(original),"退回原场景 "+id)


func _cancel_fishing() -> void:
	# 分别打断入镜、走近、腾空、伸手和提竿，检查临时坐姿与按住状态。
	_go("21")
	var feet:=town.party.actors.map(func(a): return a.position)
	var camera:=town.field.transform
	for where in [-1.,-.18,.35,.85,1.17]:
		_key(KEY_E,true,false)
		town._pan(.51)
		if where> -1.:
			town._pan(.5)
			town._pan(town.fishing.walk+where)
			if where==.35: _check(town.party.leader._lift>0,"跳到半空仍能取消")
		_check(town.active.scene.age==0 and not town.meter.visible,"拿竿前暂停计时")
		_key(KEY_ESCAPE)
		_check(town.field.transform.is_equal_approx(camera) and not town.active and town.party.focus,"中断恢复机位与领队圈")
		_check(town.party.actors.map(func(a): return a.position)==feet and not town.fishing.grasped,"中断恢复站位")
	_key(KEY_E,true,false)
	_key(KEY_E)
	_check(town.fishing.ready() and not town.active.scene.holding and town.active.scene.age==0,"跳过演出不同时提竿")
	for i in 40: town._process(.05)
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	town._input(click)
	_check(town.active.scene.mode=="reel" and town.active.scene.holding,"鼠标按下提竿")
	_key(KEY_E)
	click.pressed=false
	town._input(click)
	_check(town.active.scene.holding,"鼠标松开时仍按住 E")
	_key(KEY_E,false)
	_check(not town.active.scene.holding,"全部松开卸力")
	_key(KEY_E)
	town._release_controls()
	_check(not town.active.scene.holding and town._pulling.is_empty(),"失焦清除按住状态")
	_key(KEY_ESCAPE)
	_check(not town.meter.visible and not town.active and town.party.leader.position==feet[0],"中途收竿后恢复探索")


func _speech_check() -> void:
	var bubble:=town.ui.speech
	_check(bubble.visible and bubble.speaker!=null,"角色说话应有气泡 "+town.location)
	_check(bubble.SAFE.encloses(bubble.bounds),"气泡未超出边界 "+town.location)
	if not bubble.speaker: return
	var head:=bubble.crown(bubble.speaker)
	_check(not bubble.bounds.has_point(head+Vector2.DOWN*18.),"气泡不挡说话者的脸 "+town.location)
	_check(head.distance_to(bubble.tip)<140,"尾尖跟随头顶 "+town.location)


func _guild_speech() -> void:
	_go("03")
	_key(KEY_E)
	var room:=town.active as Town.Rooms
	_check(not town.ui.speech.visible,"自由探索时不把按键说明变成对白")
	room.party.leader.position=room.spots.guild
	room._prompt(true)
	_key(KEY_E)
	_speech_check()
	_check(town.ui.speech.speaker==room._cast[4],"公会柜台先听 Yesbi 说话")
	await _shot("公会-气泡")
	_key(KEY_E)
	_speech_check()
	_check(town.ui.speech.speaker==room._resident,"换到柜台后面的登记员")
	await _shot("公会-登记员")
	_key(KEY_E)
	_check(room.editor.visible and not town.ui.speech.speaker,"起名提示没有冒用角色")
	_check(not room.editor.get_global_rect().intersects(town.ui.speech.bounds),"输入框保持可见")
	await _shot("公会-起名")
	# 输入框获焦时由自己的 gui_input 接收退出键。
	var escape:=InputEventKey.new()
	escape.keycode=KEY_ESCAPE
	escape.pressed=true
	room.editor.gui_input.emit(escape)
	_check(not room.editor.visible and not room.paused,"从起名返回柜台")
	_key(KEY_ESCAPE)
	_check(not town.ui.speech.visible and town.ui.field.visible,"离开室内清理气泡")


func _run() -> void:
	render=DisplayServer.get_name()!="headless"
	if render: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.add_child(town)
	town.set_process(false)
	await process_frame
	await _shot("01-主街")
	_check(town.party.actors.size()==5,"五人出发")
	for i in 5:
		_check(is_equal_approx(town.party.actors[i].scale.x,town.party.leader.scale.x*Town.Party.Yard.RATIO[i]),"比例 "+str(i))
	var foot:=town.party.leader.position
	_key(KEY_TAB)
	_check(town.ui.chart.visible,"展开全图")
	var minute:=town.clock.minute
	town._process(80)
	for i in 4: _key(KEY_DOWN)
	await _shot("02-全镇")
	_key(KEY_E)
	_check(town.clock.minute==minute and not town.ui.chart.visible and town.marker=="09","全图暂停、选点")
	town._process(.01)
	_check(town.party.leader.position==foot and town.ui.arrow.visible,"只有指引，队伍原地")
	_check(town.ui.arrow._caption.text.ends_with("米"),"与镇图同用米")
	_key(KEY_F2)
	_key(KEY_TAB)
	_check(town.ui.chart.is_visible_in_tree(),"收起界面后按 Tab 仍能展开全图")
	_key(KEY_ESCAPE)
	town.ui._fold_map()
	_check(not town.ui.mini.visible,"折叠小地图")
	town.ui._fold_map()
	_key(KEY_D)
	for i in 15: town._process(1.0/60.0)
	_key(KEY_D,false)
	_check(town.party.leader.position.x>foot.x+22,"东行")
	_key(KEY_ESCAPE)
	var gap:=Vector2(36.7,76.6)*Town.Plan.M
	_check(town.plan.allows(gap),"公会与失物接待处之间可通行")
	town.party._arrive(gap,[Vector2.ZERO,Vector2(65,0),Vector2(-65,0),Vector2(40,65),Vector2(-40,65)])
	town.zoom=.62
	town.goal=.62
	_key(KEY_F2)
	town._update_field(0)
	await _shot("公会与失物接待处-正面")
	_key(KEY_F2)
	town.zoom=.87
	town.goal=.87
	_go("03")
	var original:=town.field.transform
	_key(KEY_E,true,false)
	for i in 6: town._process(.065)
	_key(KEY_ESCAPE)
	_check(not town.active and town.field.transform.is_equal_approx(original),"公会推近中途取消")
	for id in ["03","19","21"]: await _focus_sequence(id)
	_go("04")
	_key(KEY_E,true,false)
	_key(KEY_E)
	_check(town.active and not town.flags.get("scarf",false),"加速推镜不顺带选择")
	_key(KEY_ESCAPE)
	for home in town.land.people.homes:
		var path: Curve2D=home.path
		for i in range(0,ceili(path.get_baked_length()),21):
			_check(town.plan.allows(path.sample_baked(i)),"居民路线 "+home.key)
	_go("05")
	_check(not town.land.neighbors().is_empty(),"早上面包房开门")
	await _shot("面包房-早")
	town.clock.set_time(17,58)
	town._update_field(.01)
	await _shot("面包房-暮")
	town.clock.set_time(9,0)
	town._update_field(.01)
	if town.speaker!="":
		_key(KEY_F)
		_check(town._talking,"向身旁住户问好")
		_speech_check()
		_check(town.ui.speech.speaker==town.land.neighbors()[town.speaker].actor,"街头气泡跟着居民")
		await _shot("03-居民")
		_key(KEY_E)
	town.clock.set_time(12,30)
	town.zoom=1.6
	town.goal=1.6
	for sample in [[3780,3990,48],[3696,4010,81]]:
		var origin:=Vector2(sample[0],sample[1])
		town.party._arrive(origin,[Vector2.ZERO,Vector2(-68,0),Vector2(68,0),Vector2(44,74),Vector2(-44,74)])
		town._update_field(0)
		var station: Vector2=town.land.neighbors().H05.point
		_key(KEY_SHIFT)
		_key(KEY_W)
		for i in sample[2]:
			town._process(1.0/60)
			_check(town.land.neighbors().H05.point==station,"送货人被推离岗位")
			for j in 5:
				var actor=town.party.actors[j]
				_check(town.plan.allows(actor.position),"伙伴踩进硬物")
				for person in town.land.neighbors().values():
					_check(actor.position.distance_to(person.point)>40,"居民和队伍重合")
		_key(KEY_SHIFT,false)
		_key(KEY_W,false)
		for i in 50: town._process(1.0/60)
		for friend in town.party.actors:
			var pos:=town.field.to_global(friend.position)
			_check(pos.y>100 and pos.y<715,"面包房放大时整队应在画面中 "+str(pos))
		await _shot("避让-%d"%sample[0])
		for i in 150: town._process(1.0/60)
		_check(town.land.neighbors().H05.point==station,"送货人站定后仍有位移")
		for friend in town.party.actors:
			var dist:=town.party.leader.position.distance_to(friend.position)
			_check(dist<180,"面包房门口停稳后未归队 "+friend.hero+" "+str(dist))
	town.zoom=.87
	town.goal=.87
	town.clock.set_time(9,0)
	for id in town.plan.places:
		if id=="08": continue
		if id=="H01": town.clock.set_time(20,40)
		if id=="F1": town.clock.set_time(11,22)
		_go(id)
		var start:=town.party.leader.position
		if id in ["01","03","04","07","17","19","21","F1","Y1","05","14","20","22","09","11"]: await _shot("街景-"+id)
		_key(KEY_E)
		_check(town.active!=null and (town.meter.visible if id=="21" else town.ui.panel.visible) and town.location==id,"互动 "+id)
		_check(town.field.visible!=town._room and town.active.visible==town._room and town.sun.visible!=town._room,"户外不切换场景 "+id)
		if town.active==null: continue
		if not town._room:
			if id=="04":
				for i in 10: town._process(.07)
			_speech_check()
		_check(town.ui._hours.text.is_empty()!=town._room,"室内时间 "+id)
		if id in ["01","05","19","F1","21","13","11","17","Y3","14"]: await _shot("近景-"+id)
		if not town._room and id not in Town.MOMENTS:
			if id=="14":
				_key(KEY_E)
				_check(not town.flags.get("market",false),"找错可重试")
				_key(KEY_2)
			elif id=="15": _key(KEY_2)
			else:
				_key(KEY_E)
				if id.begins_with("H"): _key(KEY_E)
			if id in ["H01","04","F3","F5","Y1","Y4","15","09","22"]:
				for i in 12: town._process(.05)
				await _shot("交互-"+id)
			if id.begins_with("H"): _check(town.flags.get(id,false),"送饼 "+id)
		_key(KEY_ESCAPE)
		_check(not town.active and town.ui.field.visible and town.party.leader.position==start,"返回 "+id)
		await process_frame
	for key in ["market","chestnuts","toy","scarf","scale","apple","gate","Y1","Y5"]:
		_check(town.flags.get(key,false),"进度 "+key)
	_go("19")
	_key(KEY_E)
	for i in 18: town._process(.06)
	await _shot("04-围坐")
	_key(KEY_E)
	for i in 19: town._process(.06)
	await _shot("05-掰饼")
	_key(KEY_ESCAPE)
	_go("flowers")
	for i in 500: town._process(1.0/60)
	_check(town.bank.on_leaf,"粉蝶停在叶尖")
	await _shot("06-野花坡")
	_key(KEY_A)
	town._process(.05)
	_key(KEY_A,false)
	_check(not town.bank.on_leaf,"迈步惊飞")
	for id in ["boat","blue","red","yellow","boat"]:
		_go(id)
		_key(KEY_E)
		_key(KEY_E)
		_key(KEY_ESCAPE)
	_check(town.flags.get("returned",false),"任意顺序找回三颗玻璃珠")
	_cancel_fishing()
	_go("21")
	_key(KEY_E,true,false)
	for i in 10: town._process(.08)
	_check(town.active.scene.age==0 and town.active.scene.mode=="cast","推镜期间不扣收线时间")
	_finish_pan()
	_key(KEY_ESCAPE)
	_key(KEY_E)
	_key(KEY_W)
	_check(not town.active,"起步收竿")
	_key(KEY_W,false)
	await _guild_speech()
	town._morning(3,50)
	_go("05")
	_check(town.clock.day==2 and town.clock.minute==230,"跨天保留委托")
	await _shot("07-夜间")
	town.clock.set_time(15)
	_go("08")
	await _shot("08-船边")
	_key(KEY_E,true,false)
	for i in 7: town._process(.08)
	_check(not town._on_river and town.field.visible and town.field.scale.x>1.2,"先靠近船身再进剧情")
	_key(KEY_ESCAPE)
	_check(not town._on_river and town.nearby=="08","登船前取消回到原站位")
	_key(KEY_E)
	await process_frame
	_check(town._on_river and town.river.party.aboard,"完整甲板")
	await _shot("09-登船")
	town.river.world.through_door()
	_check(town.river.party.indoor,"船舱")
	await _shot("10-船舱")
	town.river.world.through_door()
	town.river.world.board(false)
	var e:=InputEventKey.new()
	e.keycode=KEY_T
	e.pressed=true
	town.river._unhandled_input(e)
	_finish_pan()
	_check(not town._on_river and town.nearby=="08","回到上船点")
	_key(KEY_E)
	_check(town.river.party.aboard and town.river.town_clock==town.clock,"重进保留时钟")
	town.river.world.board(false)
	town._return_to_town()
	_finish_pan()
	for factor in [.62,1.6]:
		town.zoom=factor
		town.goal=factor
		for corner in [Vector2(1248,30),Vector2(8140,30),Vector2(4480,6498)]:
			if not town.plan.allows(corner): continue
			town.party._arrive(corner,[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
			town._update_field(0.0)
			var f:=town.party.leader.global_position
			_check(f.y>=128+factor*55 and f.y<700,"镇界遮挡 "+str(f))
	town.queue_free()
	await process_frame
	print("Town: ",checks," checks, ",errors," failed")
	quit(int(errors>0))
