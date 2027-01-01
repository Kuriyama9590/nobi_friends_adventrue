extends SceneTree
## 第二批 08 专属隔离自检：花园访客与观景窗人气。
## 只读真实 life.tscn 的导航、角色、机台和存档接口；不改共享入口。
const Life=preload("res://snow_street/life.tscn")
const Garden=preload("res://snow_street/garden_visitor.gd")
const Upper=preload("res://snow_street/upper_street.gd")
const Spacing=preload("res://snow_street/party_spacing.gd")
const SLOT:="user://visitor_roundtrip.cfg"
const VIEW_ORIGIN:=Vector3(-49.,7.15,-50.33)
const VIEW_FOV:=110.

var game
var sim
var garden
var checks:=0
var failed:=0
var section_checks:=0
var section_failed:=0
var section_results:Array=[]
var metrics:Dictionary={}
var source_baseline:Dictionary={}

func _initialize()->void:
	var marker:="/.asset-local/tonight-0101/08-garden-window-visitors/"
	var app:=OS.get_environment("APPDATA").replace("\\","/").to_lower()
	var local:=OS.get_environment("LOCALAPPDATA").replace("\\","/").to_lower()
	var temp:=OS.get_environment("TEMP").replace("\\","/").to_lower()
	var tmp:=OS.get_environment("TMP").replace("\\","/").to_lower()
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").to_lower()
	var user_dir:=OS.get_user_data_dir().replace("\\","/").to_lower()
	var own:=marker in app and marker in local and marker in temp and marker in tmp
	own=own and marker in project and marker in user_dir and user_dir.begins_with(app+"/")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not own:
		printerr("VISITOR_TEST_ABORT 需 headless、Dummy 与独立临时目录 ",[DisplayServer.get_name(),AudioServer.get_driver_name(),app,user_dir,project])
		quit(2)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800)
	_run.call_deferred()

func check(ok:bool,item:String,detail="")->bool:
	checks+=1
	section_checks+=1
	if not ok:
		failed+=1
		section_failed+=1
		if failed<=80:print("FAIL ",item," ",detail)
	return ok

func begin_section(name:String)->void:
	section_checks=0
	section_failed=0
	print("VISITOR_SECTION_BEGIN ",name)

func end_section(name:String,extra:String="")->void:
	section_results.append({"name":name,"checks":section_checks,"failures":section_failed})
	print("VISITOR_SECTION ",name," checks=",section_checks," failures=",section_failed," ",extra)

func _run()->void:
	game=Life.instantiate()
	root.add_child(game)
	for i in 8:await process_frame
	game.set_process(false)
	game.title.active=false
	game.welcome.active=false
	sim=game.sim
	garden=game.night_crowd.garden
	begin_section("environment")
	check(game!=null and sim!=null and game.strollers.size()==10,"真实生活场景与完整街坊列表",game.strollers.size() if game!=null else -1)
	check(garden.INDEX==9 and game.strollers[9].has_meta(&"winter_kind"),"东端街坊槽位与冬装元数据",garden.INDEX)
	check(sim.bag!=null and sim.bag.money is int,"真实钱包接口可读",sim.bag.money)
	end_section("environment","user_dir="+OS.get_user_data_dir())
	await _garden_boundaries()
	await _garden_continuous()
	await _garden_low_pause()
	await _garden_yield_photo()
	await _garden_save_switch()
	await _window_contract()
	await _window_schedule()
	await _window_motion()
	await _window_pause_cleanup()
	_finish()

func _reset_garden(minute:float,clock:=100.,indoors:=true)->void:
	sim.minutes=minute
	game.clock=clock
	sim.pace=1.
	game.arcade.active=false
	game.snapping=false
	game.north.active=""
	game.quiet_neighbors=false
	game.ui.motion_off=false
	game.camera.position=Vector3(180.,8.,180.)
	if indoors:
		for i in 5:
			sim.clear(i)
			sim.people[i].zone=1
			sim.people[i].p=sim.PARTY[i]
	game.night_crowd.previous=PackedVector2Array()
	garden.last_clock=-INF
	garden.last_minute=-INF
	garden.elapsed=0.
	garden.p=Vector2.INF
	garden.phase=0.
	garden.pace=0.
	garden.glance=0.
	garden.state=""

func _garden_step(dt:float)->void:
	game.clock+=dt
	sim.minutes+=dt
	game.night_crowd.update(game,dt)

func _garden_boundaries()->void:
	begin_section("garden_boundaries")
	_reset_garden(399.5,10.)
	game.night_crowd.update(game,0.)
	var guest:Node3D=game.strollers[9]
	var origin3:Vector3=game.stroller_origins[9]
	var origin:=Vector2(origin3.x,origin3.z)
	check(garden.state=="" and not garden.p.is_finite(),"06:40 前不启动访客",garden.state)
	check(Vector2(guest.position.x,guest.position.z).distance_to(origin)<.001,"未开始时留在北街起点")
	sim.minutes=400.
	game.clock=11.
	game.night_crowd.update(game,0.)
	check(garden.state=="arrive" and garden.p.distance_to(origin)<.001,"06:40 从北街出发",[garden.state,garden.p])
	sim.minutes=459.5
	game.clock=20.5
	game.night_crowd.update(game,0.)
	check(garden.state=="arrive" and garden.p.distance_to(Garden.EAST)<.65 and garden.p!=Garden.EAST,"07:39.5 已接近花园东口但尚未瞬移到达",garden.p.distance_to(Garden.EAST))
	sim.minutes=460.
	game.clock=21.
	game.night_crowd.update(game,0.)
	check(garden.state=="east_wait" and garden.p.distance_to(Garden.EAST)<.001,"07:40 无缝接入园路计划",[garden.state,garden.p])
	sim.minutes=1359.5
	game.clock=30.
	game.night_crowd.update(game,0.)
	check(garden.state=="river_return" and garden.p.distance_to(Garden.EAST)<1.2,"22:39.5 远河轮正回到东口",[garden.state,garden.p.distance_to(Garden.EAST)])
	sim.minutes=1360.
	game.clock=31.
	game.night_crowd.update(game,0.)
	check(garden.state=="leave" and garden.p.distance_to(Garden.EAST)<.001,"22:40 离场首点与园路末端重合",[garden.state,garden.p])
	sim.minutes=1419.5
	game.clock=100.
	game.night_crowd.update(game,0.)
	check(garden.state=="leave" and garden.p.distance_to(origin)<.15,"23:19.5 即将回到北街起点",[garden.state,garden.p.distance_to(origin)])
	sim.minutes=1420.
	game.clock=100.1
	game.night_crowd.update(game,.1)
	check(garden.state=="","23:40 退出花园计划交还普通街坊",garden.state)
	check(Vector2(guest.position.x,guest.position.z).distance_to(origin)<.02,"退场后街坊回到北街起点",[guest.position,origin3])
	check(not garden.update(game,guest,origin,Vector2(guest.position.x,guest.position.z),game.night_crowd),"窗外时段 update 明确返回 false")
	end_section("garden_boundaries")

func _plan_states(e0:float,e1:float)->Dictionary:
	var seen:Dictionary={}
	var all_valid:=true
	var steps:=int(round((e1-e0)/.05))
	for i in steps+1:
		var plan:Dictionary=garden._schedule_plan(e0+i*.05)
		seen[String(plan.state)]=true
		all_valid=all_valid and sim.nav.allows(0,plan.p)
	metrics["plan_valid_%.0f_%.0f"%[e0,e1]]=all_valid
	check(all_valid,"计划全程在可行走地面 %.0f..%.0f"%[e0,e1])
	return seen

func _garden_continuous()->void:
	begin_section("garden_continuous_routes")
	var near0:=_plan_states(0.,100.)
	var near1:=_plan_states(100.,200.)
	var far:=_plan_states(200.,300.)
	var near3:=_plan_states(300.,400.)
	check(near0.has("tree_pause") and near0.has("bench_pause") and not near0.has("river_pause"),"近园轮进入树和长椅",near0.keys())
	check(near1==near0 and near3==near0,"连续两轮近园与远河后恢复近园",[near1.keys(),near3.keys()])
	check(far.has("river_pause") and not far.has("tree_pause") and not far.has("bench_pause") and not far.has("to_gate"),"每三轮一轮只去远河，不重复刷近园",far.keys())
	_reset_garden(399.5,10.)
	game.night_crowd.update(game,0.)
	var prev:=Vector2.INF
	var prev_phase:=0.
	var max_step:=0.
	var max_speed:=0.
	var nav_bad:=0
	var all_clear:=true
	var finite_bad:=0
	var first_bad_state:String=""
	var first_bad_minute:=0.
	var phase_exact:=true
	var pace_bound:=true
	var count:=12755
	var durations:Dictionary={}
	for i in count:
		_garden_step(.08)
		if sim.minutes<Garden.START:continue
		var p:Vector2=garden.p
		var finite_here:bool=p.is_finite() and is_finite(garden.phase) and is_finite(garden.pace)
		var valid_here:bool=sim.nav.allows(0,p)
		if not finite_here:finite_bad+=1
		if not valid_here:nav_bad+=1
		if (not finite_here or not valid_here) and first_bad_state=="":
			first_bad_state=garden.state
			first_bad_minute=sim.minutes
		pace_bound=pace_bound and garden.pace<=1.0001 and garden.pace>=-.0001
		durations[garden.state]=float(durations.get(garden.state,0.))+.08
		if prev.is_finite():
			var dist:float=p.distance_to(prev)
			max_step=maxf(max_step,dist)
			max_speed=maxf(max_speed,dist/.08)
			all_clear=all_clear and sim.nav.clear(0,prev,p)
			phase_exact=phase_exact and absf((garden.phase-prev_phase)-dist*8.51)<.0002
			pace_bound=pace_bound and dist<=2.36*.08+.0001
		prev=p
		prev_phase=garden.phase
	check(absf(sim.minutes-1419.9)<.001,"连续帧数覆盖 06:40 至 23:40 前",sim.minutes)
	check(finite_bad==0,"每一帧位置/相位/步速均为有限数",[finite_bad,first_bad_state,first_bad_minute])
	check(nav_bad==0,"每一帧落点都在 sim.nav 可通行地面",[nav_bad,first_bad_state,first_bad_minute])
	check(all_clear,"相邻帧全部通过 nav.clear，路线不穿楼不跳墙")
	check(phase_exact,"步态相位按实际位移累计，重置后计划相位正确")
	check(pace_bound and max_step<=2.36*.08+.0001,"连续帧步幅不超过 2.35m/s",max_step)
	check(durations.has("arrive") and absf(float(durations.arrive)-60.02)<.2,"清晨沿河行进约 60 秒",durations.get("arrive",0.))
	check(absf(float(durations.get("tree_pause",0.))-54.)<.25,"六个近园轮各在树边驻足 9 秒",durations.get("tree_pause",0.))
	check(absf(float(durations.get("bench_pause",0.))-54.)<.25,"六个近园轮各在长椅边驻足 9 秒",durations.get("bench_pause",0.))
	check(absf(float(durations.get("river_pause",0.))-12.)<.25,"三个远河轮各在河阶远眺 4 秒",durations.get("river_pause",0.))
	check(absf(float(durations.get("to_gate",0.))-36.)<.25 and not durations.has("far_to_gate"),"只有近园轮进入花园",durations.get("to_gate",0.))
	check(durations.has("leave") and absf(float(durations.leave)-60.)<.25,"深夜沿河回北街约 60 秒",durations.get("leave",0.))
	metrics["garden_frames"]=count
	metrics["garden_max_step"]=snappedf(max_step,.0001)
	metrics["garden_max_speed"]=snappedf(max_speed,.0001)
	end_section("garden_continuous_routes","frames=%d max_speed=%.3f"%[count,max_speed])

func _garden_low_pause()->void:
	begin_section("garden_low_frame_pause")
	_reset_garden(491.5,100.)
	game.night_crowd.update(game,0.)
	_garden_step(.08)
	var previous:Vector2=garden.p
	var max_step:=0.
	var valid:=true
	var clear:=true
	for i in 90:
		_garden_step(.24)
		var p:Vector2=garden.p
		var step:float=p.distance_to(previous)
		max_step=maxf(max_step,step)
		valid=valid and sim.nav.allows(0,p)
		clear=clear and sim.nav.clear(0,previous,p)
		previous=p
	check(max_step<=2.36*.24+.0001,"4fps 大步长仍按位移上限行走",max_step)
	check(valid and clear,"低帧路径合法且连续")
	metrics["garden_low_frame_max_step"]=snappedf(max_step,.0001)
	_reset_garden(491.5,100.)
	game.night_crowd.update(game,0.)
	_garden_step(.08)
	_garden_step(.08)
	var held_p:Vector2=garden.p
	var held_phase:float=garden.phase
	var held_pace:float=garden.pace
	var held_elapsed:float=garden.elapsed
	var held_transform:Transform3D=game.strollers[9].transform
	check(held_pace>.01 and held_elapsed>31.,"暂停前处于正常行进",[held_pace,held_elapsed])
	sim.pace=0.
	game.paused=true
	var clock_before:float=game.clock
	var minute_before:float=sim.minutes
	for i in 24:
		game.tick(0.)
		game.night_crowd.update(game,0.)
	check(game.clock==clock_before and sim.minutes==minute_before,"暂停时生活时钟与日历均不动")
	check(garden.p==held_p and garden.phase==held_phase and garden.pace==held_pace and garden.elapsed==held_elapsed,"暂停 24 次更新位置/相位/步速完全冻结")
	check(game.strollers[9].transform==held_transform,"暂停时访客节点变换不动")
	sim.pace=1.
	game.paused=false
	_garden_step(.08)
	check(garden.elapsed>held_elapsed and (garden.p.distance_to(held_p)>.0001 or garden.phase>held_phase+.0001),"恢复后从原位置继续迈步",[garden.p-held_p,garden.phase-held_phase])
	_reset_garden(480.,100.)
	game.night_crowd.update(game,0.)
	for i in 40:_garden_step(.05)
	check(absf(garden.glance)>.05,"树旁驻足会自然转头",garden.glance)
	game.quiet_neighbors=true
	game.ui.motion_off=true
	game.clock+=.016
	sim.minutes+=.016
	game.night_crowd.update(game,.016)
	var head:Node3D=game.strollers[9].get_node("Head")
	check(absf(head.rotation.y)<.0001,"减少动态时转头与摆动归零",head.rotation.y)
	check(game.paused==false,"安静模式不伪报暂停")
	game.quiet_neighbors=false
	game.ui.motion_off=false
	end_section("garden_low_frame_pause","low_frame_max_step=%.4f"%max_step)

func _garden_yield_photo()->void:
	begin_section("garden_yield_collision_photo")
	var saved_zone:int=int(sim.people[0].zone)
	var saved_p:Vector2=sim.people[0].p
	_reset_garden(480.,100.)
	var stable_clock:float=game.clock
	var stable_minute:float=sim.minutes
	var stable_money:int=sim.bag.money
	game.night_crowd.update(game,0.)
	check(game.clock==stable_clock and sim.minutes==stable_minute and sim.bag.money==stable_money,"花园访客更新不改生活时钟、日历或钱包")
	var blocked:Vector2=garden.p
	check(garden.state=="tree_pause" and blocked.distance_to(Garden.TREE)<.001,"树旁驻足落点确定",garden.p)
	sim.people[0].zone=0
	sim.people[0].p=blocked
	var gap:float=Spacing.RADIUS[0]+.397
	_garden_step(.16)
	var escaped:Vector2=garden.p
	var emergency_step:float=escaped.distance_to(blocked)
	check(game.night_crowd._safe(escaped,sim.people),"队伍走到站立点时访客立即退出个人空间",[escaped,blocked])
	check(escaped.distance_to(blocked)>=gap-.001,"退让后的中心距不小于角色间距",[escaped.distance_to(blocked),gap])
	check(sim.nav.allows(0,escaped) and sim.nav.clear(0,blocked,escaped),"应急退让仍走合法连线")
	check(emergency_step<=1.02,"应急退让仅移到最近安全圈，不横扫整条路线",emergency_step)
	sim.people[0].zone=1
	sim.people[0].p=saved_p
	_garden_step(.48)
	check(garden.p.distance_to(blocked)<.001 and game.night_crowd._safe(garden.p,sim.people),"队伍离开后回到原驻足点",garden.p)
	_reset_garden(477.,100.)
	game.night_crowd.update(game,0.)
	sim.people[0].zone=0
	sim.people[0].p=Garden.TREE
	var previous:Vector2=garden.p
	var safe_every_frame:=true
	var max_yield_step:=0.
	var yielded=false
	var returned_to_route:=false
	for i in 34:
		_garden_step(.08)
		var p:Vector2=garden.p
		var dist:float=p.distance_to(previous)
		max_yield_step=maxf(max_yield_step,dist)
		safe_every_frame=safe_every_frame and game.night_crowd._safe(p,sim.people) and sim.nav.allows(0,p) and sim.nav.clear(0,previous,p)
		var route:Vector2=garden._schedule_plan(garden.elapsed).p
		if route.distance_to(Garden.TREE)<gap and p.distance_to(route)>.02:yielded=true
		previous=p
	check(safe_every_frame,"迎面有人占住树旁时逐帧保持安全合法")
	check(max_yield_step<=2.36*.08+.0001,"提前择位时每帧仍受步速上限约束",max_yield_step)
	check(yielded,"目标点被占时偏移到最近合法空位")
	sim.people[0].zone=saved_zone
	sim.people[0].p=saved_p
	for i in 8:
		_garden_step(.08)
		var route_back:Vector2=garden._schedule_plan(garden.elapsed).p
		if garden.p.distance_to(route_back)<.05:returned_to_route=true
	check(returned_to_route,"让路结束后恢复在线上行走",garden.p)
	# 合影站位、镜头视角与主角遮挡。
	game.arcade.cast=[0,1,2,3,4]
	var spots:Array[Vector3]=[]
	for i in 5:spots.append(game.arcade._garden_spot(i))
	game.arcade.cast=[]
	var min_gap:=INF
	var sample_river:=true
	var sample_route:=true
	for i in 121:
		var rp:Vector2=garden._river(i*.5,Vector2(game.stroller_origins[9].x,game.stroller_origins[9].z))
		sample_river=sample_river and sim.nav.allows(0,rp)
		for spot:Vector3 in spots:min_gap=minf(min_gap,Vector2(spot.x,spot.z).distance_to(rp))
	for e in 300:
		var pp:Vector2=garden._schedule_plan(e*.1).p
		sample_route=sample_route and sim.nav.allows(0,pp)
		for spot:Vector3 in spots:min_gap=minf(min_gap,Vector2(spot.x,spot.z).distance_to(pp))
	check(sample_river and sample_route,"清晨河路与全天计划可走")
	check(min_gap>=3.,"访客路线与五个花园合影位保持净距",min_gap)
	metrics["garden_photo_min_gap"]=snappedf(min_gap,.001)
	_reset_garden(480.,100.)
	game.night_crowd.update(game,0.)
	var guest:Node3D=game.strollers[9]
	check(guest.visible,"无遮挡时访客可见")
	game.arcade.active=true
	game.night_crowd.update(game,0.)
	check(not guest.visible,"机台/花园拍照期间访客流隐藏")
	game.arcade.active=false
	game.snapping=true
	game.night_crowd.update(game,0.)
	check(not guest.visible,"快门期间访客流隐藏")
	game.snapping=false
	game.camera.position=guest.position+Vector3(0.,1.,0.)
	game.night_crowd.update(game,0.)
	check(not guest.visible,"镜头贴近访客时自动避让")
	game.camera.position=guest.position+Vector3(0.,0.,2.)
	game.north.active="雪灯夜市"
	game.night_crowd.update(game,0.)
	check(not guest.visible,"北口近景焦点内访客让镜")
	game.north.active=""
	game.camera.position=Vector3(180.,8.,180.)
	game.night_crowd.update(game,0.)
	check(guest.visible,"离开拍照与近镜后自然恢复可见")
	var eye:=Vector3(40.,8.,-50.)
	var a:=Vector2(guest.position.x,guest.position.z)
	var c:=Vector2(eye.x,eye.z)
	var cover_point:=a+(a-c)*.7
	game.camera.position=eye
	sim.people[0].zone=0
	sim.people[0].p=cover_point
	game.night_crowd.update(game,0.)
	check(garden._covers_party(game,guest.position) and not guest.visible,"访客落在主角与镜头连线时隐藏")
	sim.people[0].p=cover_point+Vector2(0.,6.)
	game.night_crowd.update(game,0.)
	check(not garden._covers_party(game,guest.position) and guest.visible,"移出主角视线后恢复可见")
	sim.people[0].zone=saved_zone
	sim.people[0].p=saved_p
	game.camera.position=Vector3(180.,8.,180.)
	game.night_crowd.update(game,0.)
	check(game.strollers.size()==10,"避让与隐藏不复制街坊节点",game.strollers.size())
	end_section("garden_yield_collision_photo","photo_min_gap=%.3f emergency_step=%.3f"%[min_gap,emergency_step])

func _garden_save_switch()->void:
	begin_section("garden_save_scene_switch")
	var slot_abs:=ProjectSettings.globalize_path(SLOT)
	if FileAccess.file_exists(SLOT):DirAccess.remove_absolute(slot_abs)
	_reset_garden(780.,350.)
	game.night_crowd.update(game,0.)
	var saved_p:Vector2=garden.p
	var saved_state:String=garden.state
	var saved_elapsed:float=garden.elapsed
	check(saved_state=="tree_pause","读档基准落在可见驻足段",[saved_state,saved_p])
	check(sim.save_at(SLOT),"隔离 user:// 真实整档保存成功",sim.last_save_result)
	check(FileAccess.file_exists(SLOT),"存档文件位于独立用户目录")
	sim.minutes=900.
	game.clock=900.
	game.night_crowd.update(game,.08)
	check(garden.p.distance_to(saved_p)>2.,"读档前已推进到别处",garden.p)
	check(sim.read_at(SLOT),"真实整档重读成功")
	game.resume_loaded()
	check(absf(sim.minutes-780.)<.001,"resume_loaded 恢复原分钟",sim.minutes)
	game.night_crowd.update(game,0.)
	var expected:Dictionary=garden._schedule_plan(780.-Garden.ARRIVE)
	check(math_same(garden.p,saved_p),"重读后访客回到同一计划落点",[garden.p,saved_p])
	check(garden.state==saved_state and absf(garden.elapsed-saved_elapsed)<.001,"重读后状态与计划时间一致",[garden.state,garden.elapsed])
	check(absf(garden.phase-float(expected.stride)*8.51)<.001,"重读重置相位采用与出发时刻一致的计划步序",[garden.phase,expected.stride*8.51])
	check(sim.nav.allows(0,garden.p) and game.night_crowd._safe(garden.p,sim.people),"读档后落点合法安全")
	# 模拟在室内停留两分钟：期间不调用窗外街坊更新，回来应直接按新时刻重新落位。
	var before_indoor:Vector2=garden.p
	game.clock=1020.
	sim.minutes=900.
	check(garden.p.distance_to(before_indoor)<.001,"室内切场阶段不继续更新外景访客")
	game.night_crowd.update(game,.08)
	check(garden.state=="bench_pause" and garden.p.distance_to(Garden.BENCH)<.001,"室外切回后按 15:00 计划在长椅驻足",[garden.state,garden.p])
	check(sim.nav.allows(0,garden.p) and game.night_crowd._safe(garden.p,sim.people),"切场重落位仍安全合法")
	check(game.strollers.size()==10 and game.night_crowd.previous.size()==10,"切场和读档不增长或复制访客实例",[game.strollers.size(),game.night_crowd.previous.size()])
	if FileAccess.file_exists(SLOT):DirAccess.remove_absolute(slot_abs)
	end_section("garden_save_scene_switch")

func math_same(a:Vector2,b:Vector2)->bool:
	return a.distance_to(b)<.001

func _snapshot_sources()->Dictionary:
	var snap:Dictionary={}
	for id:int in Upper.SOURCE_IDS:
		var s:Node3D=game.strollers[id]
		var item:Dictionary={
			"transform":s.transform,"visible":s.visible,
			"kind":s.get_meta(&"winter_kind"),"unit":s.get_meta(&"winter_unit"),
			"contact":s.get_node("Shade/Contact").material_override,
			"contact_transform":s.get_node("Shade/Contact").transform,
		}
		var mat:ShaderMaterial=item.contact
		item["steps"]=mat.get_shader_parameter("steps")
		item["lift"]=mat.get_shader_parameter("lift")
		for bone:String in ["Head","Torso","PawL","PawR","Tail","Left","Right"]:
			item[bone]=s.get_node(bone).transform
		var parts:Array=[]
		for part:MultiMeshInstance3D in s.find_children("*","MultiMeshInstance3D",true,false):
			parts.append(part.material_override)
		item["parts"]=parts
		snap[id]=item
	return snap

func _sources_intact(snap:Dictionary,item_name:String)->void:
	var intact:=true
	var first_bad:Variant=""
	for id:int in Upper.SOURCE_IDS:
		var s:Node3D=game.strollers[id]
		var old:Dictionary=snap[id]
		var mat:ShaderMaterial=s.get_node("Shade/Contact").material_override
		var ok:bool=s.transform==old.transform and s.visible==old.visible
		ok=ok and s.get_meta(&"winter_kind")==old.kind and s.get_meta(&"winter_unit")==old.unit
		ok=ok and mat==old.contact and s.get_node("Shade/Contact").transform==old.contact_transform
		ok=ok and mat.get_shader_parameter("steps")==old.steps and mat.get_shader_parameter("lift")==old.lift
		for bone:String in ["Head","Torso","PawL","PawR","Tail","Left","Right"]:
			ok=ok and s.get_node(bone).transform==old[bone]
		var now_parts:Array=[]
		for part:MultiMeshInstance3D in s.find_children("*","MultiMeshInstance3D",true,false):
			now_parts.append(part.material_override)
		ok=ok and now_parts==old.parts
		if not ok and first_bad=="":first_bad=id
		intact=intact and ok
	check(intact,item_name+"：源街坊变换/关节/接触材质/布料引用完全未改",first_bad)

func _open_upper(minute:float,light:=false,dusk:=.35,quiet:=false):
	game.mobile_budget.active=light
	game.mobile_budget.quality=0 if light else 1
	game.ui.motion_off=quiet
	sim.minutes=minute
	game.dusk=dusk
	var u=Upper.new()
	u.open(game,VIEW_ORIGIN,VIEW_FOV)
	return u

func _window_contract()->void:
	begin_section("window_contract_material_isolation")
	var saved_active:bool=game.mobile_budget.active
	var saved_quality:int=game.mobile_budget.quality
	var saved_motion:bool=game.ui.motion_off
	var sources:=_snapshot_sources()
	source_baseline=sources
	var surface_ref=game.surface
	var surf_values=[game.surface.get_shader_parameter("night"),game.surface.get_shader_parameter("visitor_zone"),game.surface.get_shader_parameter("sun_ray"),game.surface.get_shader_parameter("seconds")]
	var money0:int=sim.bag.money
	var party0:Array=[]
	for person:Dictionary in sim.people:party0.append([person.zone,person.p])
	var photos0:int=sim.days.photos.size()
	var u=_open_upper(720.,false,.8,false)
	var clock0:float=game.clock
	var minute0:float=sim.minutes
	check(u.get_parent()==game and u.name=="UpperStreet","观景窗子视口挂到真实生活场景",u.get_parent())
	check(u.own_world_3d and u.transparent_bg and u.gui_disable_input,"独立透明世界且不接管界面输入")
	check(u.size==Vector2i(792,405) and absf(u.interval-1./24.)<.00001,"高档 792x405@24fps",[u.size,u.interval])
	check(u.render_target_update_mode==SubViewport.UPDATE_ONCE,"首帧仅请求 UPDATE_ONCE",u.render_target_update_mode)
	check(u.people.size()==5,"复制五名窗外居民（两摊主+三人）",u.people.size())
	var roles:Array=[]
	var kinds:Array=[]
	var ids:Dictionary={}
	var clones_unique:=true
	var contacts_unique:Dictionary={}
	var cloth_ok:=true
	var source_ids:Array=[]
	for id:int in Upper.SOURCE_IDS:source_ids.append(game.strollers[id].get_instance_id())
	for i in u.people.size():
		var n:Node3D=u.people[i]
		roles.append(String(n.get_meta(&"upper_role","")))
		kinds.append(int(n.get_meta(&"winter_kind",-1)))
		ids[n.get_instance_id()]=true
		clones_unique=clones_unique and not (n.get_instance_id() in source_ids)
		var contact:MeshInstance3D=n.get_node("Shade/Contact")
		contacts_unique[contact.material_override.get_instance_id()]=true
		check(contact.material_override!=game.surface and contact.material_override!=null,"复制角色脚影材质独立 "+str(i))
		for part:MultiMeshInstance3D in n.find_children("*","MultiMeshInstance3D",true,false):
			cloth_ok=cloth_ok and part.material_override==u.cloth
	check(roles==["owner_left","owner_right","walker_left","walker_left","walker_right"],"左/右摊主与左对右独角色顺序",roles)
	check(ids.size()==5 and clones_unique,"五个克隆实例互不重复且不占用源街坊节点")
	check(contacts_unique.size()==5,"五份接触阴影材质互不共享")
	check(cloth_ok and u.cloth!=null and u.cloth!=game.surface,"所有窗外克隆共用一份隔离布料而非公共 game.surface",u.cloth)
	check(is_equal_approx(float(u.cloth.get_shader_parameter("night")),lerpf(.29,.64,.8)),"布料夜色按晨昏独立调光",u.cloth.get_shader_parameter("night"))
	check(Vector4(u.cloth.get_shader_parameter("sun_ray")).is_equal_approx(Vector4(-.65,.72,.24,.8)),"布料日光方向独立设置",u.cloth.get_shader_parameter("sun_ray"))
	var unique_kinds:Dictionary={}
	for k in kinds:unique_kinds[k]=true
	check(kinds.size()==5 and unique_kinds.size()==5,"五套既有冬装各用一次，无重复角色",kinds)
	check(game.surface==surface_ref and game.surface.get_shader_parameter("night")==surf_values[0] and game.surface.get_shader_parameter("visitor_zone")==surf_values[1] and game.surface.get_shader_parameter("sun_ray")==surf_values[2] and game.surface.get_shader_parameter("seconds")==surf_values[3],"公共 surface 参数未被改写")
	u.advance(1.37)
	check(game.clock==clock0 and sim.minutes==minute0,"窗外动画只读不推进游戏时钟",[game.clock,sim.minutes])
	check(sim.bag.money==money0 and sim.days.photos.size()==photos0,"窗外人气不交易、不写相册",[sim.bag.money,photos0])
	var party_same:=true
	for i in 5:party_same=party_same and int(sim.people[i].zone)==int(party0[i][0]) and sim.people[i].p==party0[i][1]
	check(party_same,"窗外居民不改队伍位置与归属")
	check(sim.people.size()==5 and game.art.models.size()==5,"窗外克隆不加入五小只或合影模型列表")
	_sources_intact(sources,"观景窗首轮推进后")
	var old_active:bool=game.mobile_budget.active
	var old_quality:int=game.mobile_budget.quality
	u.free()
	game.mobile_budget.active=true
	game.mobile_budget.quality=0
	game.ui.motion_off=false
	sim.minutes=720.
	var low=Upper.new()
	low.open(game,VIEW_ORIGIN,VIEW_FOV)
	check(low.size==Vector2i(528,270) and absf(low.interval-1./15.)<.00001,"低档 528x270@15fps",[low.size,low.interval])
	var updates:=0
	for i in range(1,37):
		low.render_target_update_mode=SubViewport.UPDATE_DISABLED
		low.advance(i*(1./15.+.0002))
		if low.render_target_update_mode==SubViewport.UPDATE_ONCE:updates+=1
	check(updates==36,"低档每次到帧间隔只提交一次更新",updates)
	low.free()
	game.mobile_budget.active=old_active
	game.mobile_budget.quality=old_quality
	game.mobile_budget.active=saved_active
	game.mobile_budget.quality=saved_quality
	game.ui.motion_off=saved_motion
	_sources_intact(sources,"高低档反复创建并推进后")
	metrics["window_source_snapshot"]=true
	end_section("window_contract_material_isolation","roles="+str(roles)+" kinds="+str(kinds))

func _window_schedule()->void:
	begin_section("window_schedule_day_night")
	var saved_active:bool=game.mobile_budget.active
	var saved_quality:int=game.mobile_budget.quality
	var saved_motion:bool=game.ui.motion_off
	var cases:Array=[
		[389.,0],[390.,2],[409.,2],[410.,4],[419.,4],[420.,5],
		[720.,5],[1140.,5],[1320.,5],[1379.9,5],
		[1380.,4],[1394.9,4],[1395.,2],[1409.9,2],[1410.,0],
		[15.,0],[359.,0]
	]
	var all_counts:=true
	var all_roles:=true
	var count_table:Array=[]
	for row:Array in cases:
		var u=_open_upper(float(row[0]),false,.5,false)
		var visible_count:=0
		var flags:Array=[]
		for i in 5:
			flags.append(u.people[i].visible)
			if u.people[i].visible:visible_count+=1
		count_table.append(visible_count)
		all_counts=all_counts and visible_count==int(row[1])
		all_roles=all_roles and flags[0]==(visible_count>0) and flags[1]==(visible_count>0)
		all_roles=all_roles and flags[2]==(visible_count>=4) and flags[3]==(visible_count>=4)
		all_roles=all_roles and flags[4]==(visible_count==5)
		check(u.render_target_update_mode==SubViewport.UPDATE_ONCE,"时段开窗也提交一次刷新 "+str(row[0]))
		u.free()
	check(all_counts,"分时进退人数 0→2→4→5→4→2→0 覆盖午间与深夜",count_table)
	check(all_roles,"摊主先到后走、结伴与独行错峰",count_table)
	game.mobile_budget.active=false
	game.mobile_budget.quality=1
	game.ui.motion_off=false
	sim.minutes=720.
	game.dusk=.5
	var frozen=Upper.new()
	frozen.open(game,VIEW_ORIGIN,VIEW_FOV)
	var before_minute:float=sim.minutes
	for i in 60:frozen.advance(i*.5)
	var count_end:=0
	for p:Node3D in frozen.people:
		if p.visible:count_end+=1
	check(count_end==5 and sim.minutes==before_minute,"长窗停留 30 秒保持满员且不推进生活分钟",[count_end,sim.minutes])
	frozen.free()
	game.mobile_budget.active=saved_active
	game.mobile_budget.quality=saved_quality
	game.ui.motion_off=saved_motion
	end_section("window_schedule_day_night","counts="+str(count_table))

func _mesh_count(node:Node)->int:
	return node.find_children("*","MeshInstance3D",true,false).size()

func _window_motion()->void:
	begin_section("window_motion_30s")
	var saved_active:bool=game.mobile_budget.active
	var saved_quality:int=game.mobile_budget.quality
	var saved_motion:bool=game.ui.motion_off
	game.mobile_budget.active=false
	game.mobile_budget.quality=1
	game.ui.motion_off=false
	sim.minutes=1140.
	game.dusk=.72
	var u=Upper.new()
	u.open(game,VIEW_ORIGIN,VIEW_FOV)
	var lens:Camera3D=u.get_child(0)
	var step:float=u.interval+.0001
	var prev_pos:Array[Vector2]=[]
	var prev_yaw:Array[float]=[]
	for n:Node3D in u.people:
		prev_pos.append(Vector2(n.position.x,n.position.z))
		prev_yaw.append(n.rotation.y)
	var owner_left0:Transform3D=u.people[0].get_node("PawR").transform
	var owner_right0:Transform3D=u.people[1].get_node("PawL").transform
	var owner_left_delta:=0.
	var owner_right_delta:=0.
	var owner_fixed:=true
	var all_visible:=true
	var all_valid:=true
	var all_clear:=true
	var all_once:=true
	var pose_meshes:=_mesh_count(u)
	var mesh_count_same:=true
	var max_walk_speed:=0.
	var min_pair:=INF
	var min_center_gap:=INF
	var max_yaw_step:=0.
	var five_frames:=0
	var in_frame_frames:Array[int]=[0,0,0,0,0]
	var stop_max:Dictionary={}
	var stop_run:Dictionary={}
	var stop_label:Array[String]=["","","","",""]
	var layer_ok:=true
	var frames:=720
	for frame in range(1,frames+1):
		var time:=frame*step
		u.render_target_update_mode=SubViewport.UPDATE_DISABLED
		u.advance(time)
		all_once=all_once and u.render_target_update_mode==SubViewport.UPDATE_ONCE
		var here:Array[Vector2]=[]
		var visible_here:=0
		var frustum_here:=0
		for i in 5:
			var n:Node3D=u.people[i]
			all_visible=all_visible and n.visible
			var p:=Vector2(n.position.x,n.position.z)
			here.append(p)
			all_valid=all_valid and sim.nav.allows(0,p)
			all_clear=all_clear and sim.nav.clear(0,prev_pos[i],p)
			var moved:=p.distance_to(prev_pos[i])
			if i>=2:
				max_walk_speed=maxf(max_walk_speed,moved/step)
				min_center_gap=minf(min_center_gap,absf(p.x+49.))
				layer_ok=layer_ok and p.y<-39.
				var yaw_delta:=absf(angle_difference(prev_yaw[i],n.rotation.y))
				var in_frustum:=lens.is_position_in_frustum(Vector3(p.x,.62,p.y))
				if in_frustum:
					max_yaw_step=maxf(max_yaw_step,yaw_delta)
			else:
				layer_ok=layer_ok and p.y>-37.4
				owner_fixed=owner_fixed and p.distance_to(prev_pos[i])<.00001
			var foot_in:=lens.is_position_in_frustum(Vector3(p.x,.62,p.y))
			if foot_in:
				visible_here+=1
				in_frame_frames[i]+=1
				var px2:=lens.unproject_position(Vector3(p.x,.62,p.y))
				all_valid=all_valid and Rect2(Vector2(-.5,-.5),Vector2(u.size)+Vector2(1.,1.)).has_point(px2)
			if i>=2:
				var label:=""
				if i<4:
					var off:Vector2=Vector2.ZERO if i==2 else Upper.PAIR_LANE
					if p.distance_to(Upper.LEFT_A+off)<.015:label="A"
					elif p.distance_to(Upper.LEFT_B+off)<.015:label="B"
				else:
					if p.distance_to(Upper.RIGHT_A)<.015:label="A"
					elif p.distance_to(Upper.RIGHT_B)<.015:label="B"
				var still:=moved<.00001
				if still and label!="":
					if stop_label[i]==label:
						stop_run[i]=float(stop_run.get(i,0.))+step
					else:
						stop_label[i]=label
						stop_run[i]=step
					var key:="%d:%s"%[i,label]
					stop_max[key]=maxf(float(stop_max.get(key,0.)),float(stop_run[i]))
				else:
					stop_label[i]=""
					stop_run[i]=0.
		if visible_here==5:frustum_here=1
		five_frames+=frustum_here*(1 if visible_here==5 else 0)
		for i in 5:
			for j in range(i+1,5):
				min_pair=minf(min_pair,here[i].distance_to(here[j]))
		prev_pos=here
		for i in 5:prev_yaw[i]=u.people[i].rotation.y
		owner_left_delta=maxf(owner_left_delta,_basis_delta(owner_left0.basis,u.people[0].get_node("PawR").transform.basis))
		owner_right_delta=maxf(owner_right_delta,_basis_delta(owner_right0.basis,u.people[1].get_node("PawL").transform.basis))
		mesh_count_same=mesh_count_same and _mesh_count(u)==pose_meshes
		if not Rect2(Vector2.ZERO,Vector2(u.size)).has_point(lens.unproject_position(u.people[0].position)):
			all_valid=false
	check(all_visible,"19:00 后三十秒五名角色活动标记始终开启")
	check(all_once,"24fps 每个到帧调用只提交 UPDATE_ONCE")
	check(all_valid and all_clear,"五名窗外居民每帧在可行走地面且连线畅通")
	check(owner_fixed and layer_ok,"两摊主脚步固定，行人处于更近一层的街面前带")
	check(max_walk_speed<1.6 and max_walk_speed>1.0,"行人步速平滑且低于角色奔跑",max_walk_speed)
	check(min_pair>=.78,"五名居民全时段不过近扎堆",min_pair)
	check(min_center_gap>=.90,"三名行人始终离商店街中轴至少 0.90 米",min_center_gap)
	check(max_yaw_step<.24,"镜头内转身连续，无停止后反向瞬跳",max_yaw_step)
	check(five_frames>=int(frames*.78),"30 秒中至少约八成帧五人同时落在画内",five_frames)
	check(in_frame_frames[0]>=frames-2 and in_frame_frames[1]>=frames-2 and in_frame_frames[4]>=frames*.62 and in_frame_frames[2]>=frames*.62 and in_frame_frames[3]>=frames*.62,"摊主常驻画内，结伴与独行均有明显入画时长",in_frame_frames)
	check(owner_left_delta>.001 and owner_right_delta>.001,"左摊主拂雪理灯穗、右摊主整玩偶的关节动作可见",[owner_left_delta,owner_right_delta])
	check(mesh_count_same,"摊主动作仅复用原关节，不新增网格或道具",pose_meshes)
	var expected_stops:=["2:A","2:B","3:A","3:B","4:A","4:B"]
	var stops_ok:=true
	var stop_evidence:Array=[]
	for key:String in expected_stops:
		var duration:=float(stop_max.get(key,0.))
		stop_evidence.append([key,snappedf(duration,.01)])
		stops_ok=stops_ok and duration>=2.55 and duration<=3.30
	check(stops_ok,"每名行人两次驻足的实测时长均在 2 至 4 秒设计带内",stop_evidence)
	metrics["window_frames"]=frames
	metrics["window_five_in_frame_frames"]=five_frames
	metrics["window_in_frame_owner_lr"]=[in_frame_frames[0],in_frame_frames[1]]
	metrics["window_in_frame_walkers"]=[in_frame_frames[2],in_frame_frames[3],in_frame_frames[4]]
	metrics["window_min_pair_gap"]=snappedf(min_pair,.001)
	metrics["window_min_center_gap"]=snappedf(min_center_gap,.001)
	metrics["window_max_walk_speed"]=snappedf(max_walk_speed,.001)
	metrics["window_max_yaw_step"]=snappedf(max_yaw_step,.001)
	metrics["window_owner_deltas"]=[snappedf(owner_left_delta,.001),snappedf(owner_right_delta,.001)]
	metrics["window_stop_runs"]=stop_evidence
	u.free()
	game.mobile_budget.active=saved_active
	game.mobile_budget.quality=saved_quality
	game.ui.motion_off=saved_motion
	end_section("window_motion_30s","five_in_frame=%d/%d min_pair=%.3f center=%.3f"%[five_frames,frames,min_pair,min_center_gap])

func _basis_delta(a:Basis,b:Basis)->float:
	return (a.x-b.x).length()+(a.y-b.y).length()+(a.z-b.z).length()

func _window_pause_cleanup()->void:
	begin_section("window_pause_quiet_cleanup")
	var saved_active:bool=game.mobile_budget.active
	var saved_quality:int=game.mobile_budget.quality
	var saved_motion:bool=game.ui.motion_off
	game.mobile_budget.active=false
	game.mobile_budget.quality=1
	game.ui.motion_off=false
	sim.minutes=720.
	game.dusk=.5
	var u=Upper.new()
	u.open(game,VIEW_ORIGIN,VIEW_FOV)
	var transforms:Array[Transform3D]=[]
	for n:Node3D in u.people:transforms.append(n.transform)
	u.render_target_update_mode=SubViewport.UPDATE_DISABLED
	u.advance(0.)
	check(u.render_target_update_mode==SubViewport.UPDATE_DISABLED,"相同 elapsed 不重复提交更新")
	var same:=true
	for i in 5:same=same and u.people[i].transform==transforms[i]
	check(same,"相同 elapsed 姿态完全冻结")
	u.advance(u.interval*.45)
	check(u.last_time==0. and u.render_target_update_mode==SubViewport.UPDATE_DISABLED,"未到档位间隔被节流")
	u.advance(u.interval+.001)
	check(u.last_time>0. and u.render_target_update_mode==SubViewport.UPDATE_ONCE,"到间隔才提交一次 UPDATE_ONCE")
	var after_forward:Array[Transform3D]=[]
	for n:Node3D in u.people:after_forward.append(n.transform)
	u.render_target_update_mode=SubViewport.UPDATE_DISABLED
	u.advance(u.interval+.001)
	check(u.render_target_update_mode==SubViewport.UPDATE_DISABLED,"同一时间重复调用保持跳过")
	var old_arcade=[game.arcade.active,game.arcade.paused,game.arcade.station,game.arcade.elapsed,game.art.windows.pedestrians]
	game.art.windows.pedestrians=u
	game.arcade.active=true
	game.arcade.paused=true
	game.arcade.station="观景窗"
	game.arcade.elapsed=1.25
	game.arcade.update_game(.5)
	var arcade_held:bool=game.arcade.elapsed==1.25
	for i in 5:arcade_held=arcade_held and u.people[i].transform==after_forward[i]
	check(arcade_held and u.last_time==u.interval+.001,"arcade.update_game 暂停早退，elapsed 与窗外姿态冻结")
	game.arcade.active=old_arcade[0]
	game.arcade.paused=old_arcade[1]
	game.arcade.station=old_arcade[2]
	game.arcade.elapsed=old_arcade[3]
	game.art.windows.pedestrians=old_arcade[4]
	u.render_target_update_mode=SubViewport.UPDATE_DISABLED
	u.advance(.02)
	check(is_equal_approx(u.last_time,.02) and u.render_target_update_mode==SubViewport.UPDATE_ONCE,"elapsed 回退时能重同步并只刷新一次")
	u.free()
	# 安静模式：首帧画静态站姿，不因时间推进持续请求重绘。
	game.mobile_budget.active=false
	game.mobile_budget.quality=1
	game.ui.motion_off=true
	var still=Upper.new()
	still.open(game,VIEW_ORIGIN,VIEW_FOV)
	var still_trans:Array[Transform3D]=[]
	for n:Node3D in still.people:still_trans.append(n.transform)
	still.render_target_update_mode=SubViewport.UPDATE_DISABLED
	still.advance(3.0)
	check(still.render_target_update_mode==SubViewport.UPDATE_DISABLED and still.render_target_update_mode!=SubViewport.UPDATE_ALWAYS,"安静模式不持续请求渲染")
	var still_same:=true
	for i in 5:still_same=still_same and still.people[i].transform==still_trans[i]
	check(still_same,"安静模式关节保持静态站姿")
	still.free()
	game.ui.motion_off=saved_motion
	# 共享机台文案只说明纯风景，窗外居民从不进入入镜名单接口。
	var station_before:String=game.arcade.station
	game.arcade.station="观景窗"
	var desc:String=game.arcade._scenic_desc()
	check(desc=="只拍窗外风景" and not ("伙伴" in desc or "合影" in desc),"观景窗仍只拍窗外风景",desc)
	game.arcade.station=station_before
	# 反复开关释放，核对子节点与孤儿数不增长。
	var origin_node_count:int=game.get_child_count()
	var orphan_before:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var cleanup_ok:=true
	for i in 20:
		var cycle=Upper.new()
		cycle.open(game,VIEW_ORIGIN,VIEW_FOV)
		cycle.advance(.5)
		cycle.queue_free()
		await process_frame
		await process_frame
		cleanup_ok=cleanup_ok and game.get_child_count()==origin_node_count
		cleanup_ok=cleanup_ok and game.find_children("UpperStreet","SubViewport",true,false).is_empty()
	var orphan_after:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(cleanup_ok,"open→queue_free 二十轮均恢复原节点数且无残留 UpperStreet")
	check(orphan_after-orphan_before<=1,"反复开关未增长孤儿节点",[orphan_before,orphan_after])
	game.mobile_budget.active=saved_active
	game.mobile_budget.quality=saved_quality
	metrics["window_cleanup_cycles"]=20
	metrics["window_orphans_before_after"]=[orphan_before,orphan_after]
	end_section("window_pause_quiet_cleanup","orphans=%d→%d"%[orphan_before,orphan_after])

func _finish()->void:
	begin_section("source_after_all")
	check(not source_baseline.is_empty(),"收尾具备开窗前的源角色快照")
	_sources_intact(source_baseline,"收尾对照开窗前：源街坊未被窗外逻辑改写")
	end_section("source_after_all")
	var report:Dictionary={
		"checks":checks,"failures":failed,"sections":section_results,"metrics":metrics,
		"display":DisplayServer.get_name(),"audio":AudioServer.get_driver_name(),
		"user_data_dir":OS.get_user_data_dir(),"project":ProjectSettings.globalize_path("res://"),
	}
	var out:=OS.get_environment("VISITOR_EVIDENCE")
	if out!="":
		var report_path:=out.path_join("visitor_test_report.json")
		var file:=FileAccess.open(report_path,FileAccess.WRITE)
		if file:file.store_string(JSON.stringify(report,"  "))
	print("VISITOR_TEST_RESULT checks=",checks," failures=",failed," metrics=",JSON.stringify(metrics))
	if is_instance_valid(game):game.free()
	quit(1 if failed>0 else 0)
