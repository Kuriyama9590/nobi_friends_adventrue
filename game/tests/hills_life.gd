extends SceneTree
## town.life 生命系统集成测试（只读运行，不改游戏）。
## 无头自测：godot --headless --audio-driver Dummy --path . --script res://tests/hills_life.gd
## 隔离画面：verify_render.ps1 -Test hills_life，真实渲染帧间隔只在隔离模式补测。
## 契约：town.life 为 RefCounted；lake.ducks 三只、lake.fish 至少四只（fish[3] 为第7站主体）、
## birds、pets 为 Array[Node3D]；town.flock 原六羊八蝶保留；near_ticks/far_ticks 只增不减，开图冻结。
## J 十站：站位可站、机位读俯角/幅宽、站名上屏；第6/7站为跟拍——
## 第6站镜头目标＝三只鸭的中心加站点高度（容差 .35m，三鸭全程入镜），
## 第7站＝fish[3] 位置加站点高度（容差 .15m，入镜）；其余八站看点固定为 xyz(看点,高)。
## 另验：Shift+J 上一站；退出（拖镜/走动/C/滚轮）回跟随且 J 按序续站；N/B/F4 回归；
## 开图冻结各组并恢复；昼夜与远近更新；鱼鸭留水域；宠物与落地鸟避开主路（宽≥4）和门口。
## 时间只报实测 CPU 毫秒与隔离模式真实墙钟帧间隔，不折算帧率。

var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0
const DT:=1./60.
const FOLLOW_TOL:=[.35,.15]
var life:Variant=null
var ducks:Array=[]
var fishes:Array=[]
var birds:Array=[]
var pets:Array=[]
var _prev_near:=-1
var _prev_far:=-1
var duck_seen:=PackedVector2Array()
var fish_seen:=PackedVector2Array()
var bird_ground:=PackedVector2Array()
var pet_seen:=PackedVector2Array()
var bird_air:=0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> void:
	if ok:return
	push_error(msg)
	failed+=1

func press(code:Key) -> void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	town._input(e)
	town._process(0.)

func press_shift(code:Key) -> void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.shift_pressed=true
	e.pressed=true
	town._input(e)
	town._process(0.)

func hold(code:Key,down:bool) -> void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func frames(n:int) -> void:
	for i in n:town._process(DT)

func _poses(nodes:Array) -> Array[Transform3D]:
	var out:Array[Transform3D]=[]
	for node:Node3D in nodes:out.append(node.global_transform)
	return out

func _life_poses() -> Array[Transform3D]:
	return _poses(ducks)+_poses(fishes)+_poses(birds)+_poses(pets)

func _track(tag:String) -> void:
	var near:int=life.near_ticks
	var far:int=life.far_ticks
	check(near>=_prev_near and far>=_prev_far,"%s后 ticks 回退 near %d→%d far %d→%d"%[tag,_prev_near,near,_prev_far,far])
	_prev_near=near
	_prev_far=far

func _array(v:Variant) -> Array:
	return v if v is Array else []

# 与 hills.gd 的站序契约一致：仅第6/7站（下标 5/6）为跟拍，其余看点固定。
func _target(k:int) -> Vector3:
	var stop:Array=town.LIFE_STOPS[k]
	if k==5:
		var c:=Vector3.ZERO
		for d:Node3D in ducks:c+=d.global_position
		return c/ducks.size()+Vector3.UP*stop[2]
	if k==6:
		return (fishes[3] as Node3D).global_position+Vector3.UP*stop[2]
	return town.xyz(stop[1],stop[2])

func _gate() -> bool:
	if life==null:
		check(false,"接口缺失 town.life")
		return false
	var lake:Variant=life.get("lake")
	var stops:Variant=town.get("LIFE_STOPS")
	var missing:PackedStringArray=[]
	if not (lake is Object):missing.append("life.lake")
	if not (stops is Array):missing.append("town.LIFE_STOPS")
	for key:String in ["birds","pets","near_ticks","far_ticks"]:
		if life.get(key)==null:missing.append("life."+key)
	check(missing.is_empty(),"接口缺失：%s"%[", ".join(missing)])
	ducks=_array(lake.get("ducks") if lake is Object else null)
	fishes=_array(lake.get("fish") if lake is Object else null)
	birds=_array(life.get("birds"))
	pets=_array(life.get("pets"))
	check(ducks.size()==3,"lake.ducks 应为 3 只（第6站主体），实得 %d"%ducks.size())
	check(fishes.size()>=4,"lake.fish 应至少四只（第7站以 fish[3] 为主体），实得 %d"%fishes.size())
	check(birds.size()>=1,"birds 应至少一只")
	check(pets.size()>=1,"pets 应至少一只")
	for pair:Array in [[ducks,"ducks"],[fishes,"fish"],[birds,"birds"],[pets,"pets"]]:
		for node in pair[0]:
			check(node is Node3D,"%s 元素不是 Node3D"%pair[1])
	for key:String in ["near_ticks","far_ticks"]:
		var v:Variant=life.get(key)
		check(typeof(v)==TYPE_INT and v>=0,"%s 应为非负整数"%key)
	check(stops is Array and stops.size()==10,"J 巡览应十站，实得 %s"%[stops.size() if stops is Array else -1])
	var names:={}
	if stops is Array:
		for i in stops.size():
			var row:Variant=stops[i]
			check(row is Array and row.size()==6,"第%d站行应为[站位,看点,高,俯角,幅宽,名字]"%i)
			if not (row is Array) or row.size()!=6:continue
			check(row[0] is Vector2 and row[1] is Vector2,"第%d站前两列应为 Vector2"%i)
			for c in [2,3,4]:check(typeof(row[c])==TYPE_FLOAT,"第%d站第%d列应为数值"%[i,c])
			check(row[5] is String and not (row[5] as String).is_empty(),"第%d站缺站名"%i)
			if row[5] is String:
				check(not names.has(row[5]),"站名重复 "+row[5])
				names[row[5]]=true
			if row[0] is Vector2:check(town.walkable(row[0]),"第%d站站位不可站 %s"%[i,row[0]])
			if typeof(row[2])==TYPE_FLOAT:check(row[2]>=0. and row[2]<30.,"第%d站看点高度越界"%i)
			if typeof(row[3])==TYPE_FLOAT:check(row[3]>=0. and row[3]<=1.45,"第%d站俯角越界"%i)
			if typeof(row[4])==TYPE_FLOAT:check(row[4]>0. and row[4]<=40.,"第%d站幅宽越界"%i)
	print("LIFE stops=%d ducks=%d fish=%d birds=%d pets=%d"%[stops.size() if stops is Array else -1,ducks.size(),fishes.size(),birds.size(),pets.size()])
	return failed==0

func _flock_kept() -> void:
	var flock:Variant=town.flock
	check(flock.heads.size()==6,"羊应保留六只，实得 %d"%flock.heads.size())
	check(flock.butterflies.size()==8,"粉蝶应保留八只，实得 %d"%flock.butterflies.size())
	check(flock.wings.size()==16,"粉蝶翅应 16 片，实得 %d"%flock.wings.size())
	print("LIFE flock sheep=%d butterflies=%d"%[flock.heads.size(),flock.butterflies.size()])

# 走动模拟依赖 Input 缓冲事件，先在起点自证可用，后续走动退出才可信。
func _input_check() -> void:
	town.reset_at(town.START)
	hold(KEY_A,true)
	var ok:bool=Input.is_key_pressed(KEY_A)
	frames(10)
	hold(KEY_A,false)
	check(ok,"Input 走动模拟未生效（按键缓冲不可用）")
	check(town.scenic_offset==Vector3.ZERO and town.walkable(town.pos),"自检走动后状态异常")
	town.reset_at(town.START)

# 跟拍站：镜头目标落在容差内，主体全程入镜；行进 1 秒复验三次。
func _follow_assert(k:int,subjects:Array) -> void:
	var tol:float=FOLLOW_TOL[0] if k==5 else FOLLOW_TOL[1]
	var want:Vector3=_target(k)
	check(town.look.distance_to(want)<=tol,"第%d站镜头目标偏离主体 %.3fm（容差 %.2f）"%[k,town.look.distance_to(want),tol])
	for s:Node3D in subjects:
		check(town.view.is_position_in_frustum(s.global_position),"第%d站主体 %s 不在画面内"%[k,s.name])

func _tour(stops:Array) -> void:
	for k in stops.size():
		press(KEY_J)
		var row:Array=stops[k]
		var at:Vector2=row[0]
		check(town.pos==at,"第%d站落点 %s≠%s"%[k,town.pos,at])
		for foot:Vector3 in town.party.soles:
			check(town.walkable(Vector2(foot.x,foot.z)),"第%d站伙伴落点受阻"%k)
		check(town.view.projection==Camera3D.PROJECTION_PERSPECTIVE,"第%d站未进近景透视"%k)
		check(is_equal_approx(town.view.size,row[4]),"第%d站幅宽 %s≠%s"%[k,town.view.size,row[4]])
		check(absf(town.view.position.distance_to(town.look)-row[4]*1.26)<.02,"第%d站机距异常"%k)
		check(absf(wrapf(town.view.rotation.x+row[3],-PI,PI))<.01,"第%d站俯角 %s 未生效"%[k,row[3]])
		var hud:String=town.info.text+" | "+town.prompt.text+" | "+town.guide.text
		check(hud.contains(row[5]),"第%d站站名未上屏：%s"%[k,row[5]])
		if k==5 or k==6:
			var subjects:Array=ducks if k==5 else [fishes[3]]
			_follow_assert(k,subjects)
			for i in 60:
				town._process(DT)
				if i%20==19:_follow_assert(k,subjects)
			check(town.pos==at,"第%d站跟拍期间站位漂移"%k)
		else:
			var want:Vector3=town.xyz(row[1],row[2])
			check(town.look.is_equal_approx(want),"第%d站看点 %s≠%s"%[k,town.look,want])
			town._process(DT)
			check(town.look.is_equal_approx(want),"第%d站推进一帧后机位漂移"%k)
	press(KEY_J)
	check(town.pos==stops[0][0],"十站后未循环回第一站")
	press_shift(KEY_J)
	check(town.pos==stops[9][0],"Shift+J 未回上一站")
	press(KEY_J)
	check(town.pos==stops[0][0],"往返后 J 续站失败")

func _exits(stops:Array) -> void:
	# 右键拖镜退出站点回跟随，站位不动。
	town.rotating=true
	town._input(InputEventMouseMotion.new())
	town.rotating=false
	town._process(.04)
	check(town.scenic_offset==Vector3.ZERO and town.pos==stops[0][0],"拖镜未退出站点回跟随")
	press(KEY_J)
	check(town.pos==stops[1][0],"退出后 J 未按顺序续站")
	# 走动退出：移动键一按就清偏移。
	hold(KEY_W,true)
	frames(10)
	hold(KEY_W,false)
	check(town.scenic_offset==Vector3.ZERO,"走动未退出站点")
	check(town.walkable(town.pos),"走动退出后落点不可站")
	press(KEY_J)
	check(town.pos==stops[2][0],"走动退出后 J 续站失败")
	# C 退出并再按恢复街景。
	press(KEY_C)
	check(town.scenic_offset==Vector3.ZERO and not town.street_view,"C 未退出站点")
	press(KEY_C)
	check(town.street_view,"C 二次未恢复街景")
	press(KEY_J)
	check(town.pos==stops[3][0],"C 退出后 J 续站失败")
	# 滚轮缩放同样退出。
	var wheel:=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed=true
	town._input(wheel)
	town._process(0.)
	check(town.scenic_offset==Vector3.ZERO,"滚轮未退出站点")
	press(KEY_J)
	check(town.pos==stops[4][0],"滚轮退出后 J 续站失败")

func _regress() -> void:
	press(KEY_N)
	check(town.pos==town.MEADOWS[0][0] and town.view.projection==Camera3D.PROJECTION_PERSPECTIVE,"N 花草巡览受影响")
	press(KEY_B)
	check(town.pos==town.GROVES[0][0],"B 树木巡览受影响")
	press(KEY_F4)
	check(town.pos==town.FIELD_PATH,"F4 田园巡览受影响")
	press(KEY_F4)
	check(town.pos==town.FOLD_PATH,"F4 羊圈巡览受影响")
	press(KEY_J)
	check(town.pos==town.LIFE_STOPS[5][0],"其他巡览打乱了 J 站序")

# 只统计 _process 的 CPU 用时；真实渲染帧间隔只在隔离模式补测，均不折算帧率。
func _measure(tag:String,steps:int) -> void:
	var usec:=PackedInt64Array()
	for i in steps:
		var t:=Time.get_ticks_usec()
		town._process(DT)
		usec.append(Time.get_ticks_usec()-t)
		if i%8==0:_sample_life()
	usec.sort()
	var total:=0
	for x in usec:total+=x
	print("%s cpu_ms mean=%.3f p95=%.3f max=%.3f steps=%d dt=%.4f mode=%s"%[
		tag,total*.001/usec.size(),usec[mini(int(usec.size()*.95),usec.size()-1)]*.001,usec[-1]*.001,steps,DT,DisplayServer.get_name()])

func _sample_life() -> void:
	for d:Node3D in ducks:duck_seen.append(Vector2(d.global_position.x,d.global_position.z))
	for f:Node3D in fishes:fish_seen.append(Vector2(f.global_position.x,f.global_position.z))
	for b:Node3D in birds:
		var p:Vector3=b.global_position
		if p.y-town.ground_y(Vector2(p.x,p.z))<1.5:bird_ground.append(Vector2(p.x,p.z))
		else:bird_air+=1
	for pet:Node3D in pets:pet_seen.append(Vector2(pet.global_position.x,pet.global_position.z))

func _near_run() -> void:
	var base_near:int=life.near_ticks
	var base_far:int=life.far_ticks
	_measure("LIFE near",240)
	_track("近观")
	check(life.near_ticks>base_near,"近观 4 秒 near_ticks 未累计")
	print("LIFE near 近观增量 near=+%d far=+%d"%[life.near_ticks-base_near,life.far_ticks-base_far])

# 冻结检设在第6站（跟拍）：鸭子冻结则镜头目标也应冻结。
func _freeze(stops:Array) -> void:
	var at:Vector2=town.pos
	var base_near:int=life.near_ticks
	var base_far:int=life.far_ticks
	var water:float=town.water_time
	var held:Array[Transform3D]=_life_poses()
	var wings:Array[Transform3D]=_poses(town.flock.butterflies)
	press(KEY_TAB)
	check(town.map_open,"Tab 未展开大地图")
	for i in 4:town._process(.125)
	check(town.water_time==water,"开图未停水面时钟")
	check(life.near_ticks==base_near and life.far_ticks==base_far,"开图未冻结 near/far ticks")
	check(town.look.distance_to(_target(5))<=FOLLOW_TOL[0],"开图期间跟拍镜头偏离冻结目标")
	var now:Array[Transform3D]=_life_poses()
	for i in held.size():
		check(now[i]==held[i],"开图期间生命体 %d 未冻结"%i)
	var wings_now:Array[Transform3D]=_poses(town.flock.butterflies)
	for i in wings.size():
		check(wings_now[i]==wings[i],"开图期间粉蝶 %d 未冻结"%i)
	press(KEY_J)
	check(town.pos==at,"开图时 J 误跳站")
	press(KEY_TAB)
	check(not town.map_open,"Tab 未收起地图")
	town._process(.3)
	_track("关图")
	check(life.near_ticks>base_near or life.far_ticks>base_far,"关图后生命更新未恢复")
	var resumed:=false
	var after:Array[Transform3D]=_life_poses()
	for i in after.size():
		if after[i]!=held[i]:resumed=true
	check(resumed,"关图后生命组无一恢复活动")

func _daynight() -> void:
	press(KEY_T)
	check(town.minutes==1200.,"T 未切到夜晚 minutes=%s"%town.minutes)
	var base_near:int=life.near_ticks
	var base_far:int=life.far_ticks
	frames(30)
	_track("夜晚")
	check(life.near_ticks>base_near or life.far_ticks>base_far,"夜晚生命更新停滞")
	# 夜里猫狗鸡鸭可以入睡不动，是否位移只记录不判失败；ticks 持续才是硬契约。
	var held:Array[Transform3D]=_life_poses()
	frames(30)
	var moved:=false
	var now:Array[Transform3D]=_life_poses()
	for i in now.size():
		if now[i]!=held[i]:moved=true
	print("LIFE night 夜晚生命体位移=%s"%["有" if moved else "无（休眠姿态也算更新）"])
	press(KEY_T)
	check(town.minutes==540.,"T 未切回白天")

func _far_run() -> void:
	# 钟楼岗离五组中心与蝶群落点都远，不会落进近景半径。
	town.reset_at(town.CLOCK_HILL)
	check(town.pos==town.CLOCK_HILL,"复位钟楼岗失败")
	var base_far:int=life.far_ticks
	_measure("LIFE far",240)
	_track("远观")
	check(life.far_ticks>base_far,"远离各组 4 秒 far_ticks 未累计")
	print("LIFE ticks near=%d far=%d"%[life.near_ticks,life.far_ticks])

func _in_water(q:Vector2) -> bool:
	for poly:PackedVector2Array in town.layout.water:
		if Geometry2D.is_point_in_polygon(q,poly):return true
	return false

# 主路取图纸宽度≥4 的路（邮路、集会廻、驿道、柳堤等），留 0.3 米路缘。
func _on_main_road(q:Vector2) -> bool:
	for road:Dictionary in town.layout.roads:
		var w:float=road.width
		if w<4.:continue
		var pts:PackedVector2Array=road.xy
		for i in range(1,pts.size()):
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q,pts[i-1],pts[i]))<=w*.5+.3:return true
	return false

func _by_door(q:Vector2) -> bool:
	for h:Dictionary in town.houses:
		if q.distance_to(h.door)<=1.:return true
	return false

func _habitat() -> void:
	var bad_duck:=0
	for q:Vector2 in duck_seen:
		if not _in_water(q):bad_duck+=1
	var bad_fish:=0
	for q:Vector2 in fish_seen:
		if not _in_water(q):bad_fish+=1
	var bad_pet:=0
	for q:Vector2 in pet_seen:
		if _on_main_road(q) or _by_door(q):bad_pet+=1
	var bad_bird:=0
	for q:Vector2 in bird_ground:
		if _on_main_road(q) or _by_door(q):bad_bird+=1
	print("LIFE habitat 采样 鸭=%d 鱼=%d 宠=%d 落地鸟=%d 空中鸟=%d"%[duck_seen.size(),fish_seen.size(),pet_seen.size(),bird_ground.size(),bird_air])
	check(duck_seen.size()>0 and fish_seen.size()>0 and pet_seen.size()>0,"生命组采样为空")
	check(bad_duck==0,"鸭 %d 个采样点离开水域"%bad_duck)
	check(bad_fish==0,"鱼 %d 个采样点离开水域"%bad_fish)
	check(bad_pet==0,"宠物 %d 个采样点压主路或门口"%bad_pet)
	check(bad_bird==0,"落地鸟 %d 个采样点压主路或门口"%bad_bird)
	if bird_ground.is_empty():print("LIFE note 鸟全程未落地，地面避让未采样（不判失败）")

# 隔离模式补充真实渲染帧间隔（含垂直同步与调度，与 CPU 负载分开看）。
func _render_sample(tag:String) -> void:
	if DisplayServer.get_name()=="headless":return
	var elapsed:=PackedInt64Array()
	var last:=Time.get_ticks_usec()
	for i in 32:
		town._process(DT)
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if i>=8:elapsed.append(now-last)
		last=now
	elapsed.sort()
	print("%s 隔离渲染帧间隔 median=%.3f ms（真实墙钟，非帧率）"%[tag,elapsed[elapsed.size()/2]*.001])

func _run() -> void:
	var start:=Time.get_ticks_msec()
	root.add_child(town)
	await process_frame
	town.set_process(false)
	print("LIFE mode=%s 载入加首帧 ms=%d"%[DisplayServer.get_name(),Time.get_ticks_msec()-start])
	_flock_kept()
	_input_check()
	life=town.get("life")
	if not _gate():
		print("LIFE failures=",failed)
		quit(1)
		return
	var stops:Array=town.LIFE_STOPS
	_tour(stops)
	_near_run()
	await _render_sample("LIFE near")
	_exits(stops)
	_regress()
	_freeze(stops)
	_daynight()
	_far_run()
	await _render_sample("LIFE far")
	_habitat()
	print("LIFE failures=",failed)
	quit(int(failed>0))
