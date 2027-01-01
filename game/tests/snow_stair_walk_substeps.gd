extends SceneTree
## 住宅楼梯帧内子步专项：保留原 snow_home_stairs.gd 213 项判据不改。
## 用真实 life.tscn 的 _play_frame(delta)，对照同初始状态的逐子步推进，证明落点时刻。
## 运行（必须使用独立最小工程副本和独立用户目录）：
##   Godot --headless --audio-driver Dummy --path <isolated_project> \
##     --script res://tests/snow_stair_walk_substeps.gd -- --mode=normal
## mode: normal（固定 60fps）、low（固定 0.08 秒帧）、variable（波动帧长）。
## 原 213 项不改判据；确定性复跑加 --fixed-fps 60 --delta-smoothing disable：
## 每帧 delta=1/60<0.06，_play_frame 每帧仅一个 sim.update，不会在过门同帧再走第二个子步。
## 退出码：0=全部断言通过；1=存在失败。

const Sim=preload("res://snow_street/life_state.gd")
const Plan=preload("res://snow_street/home_plan.gd")
const Routes=preload("res://snow_street/tale_routes.gd")
const OUT_DIR:="res://builds/verify/evening23/deer24/stairWalk"
const CAP:=16000
const STALL:=500
const LANDING_TOL:=0.000001
const OLD_DOOR_TOL:=0.02

var checks:=0
var errors:=0
var lines:=PackedStringArray()
var game:Node
var sim
var mode:="normal"
var rendered_frames:=0
var subticks:=0

func _initialize()->void:
	_run.call_deferred()

func _expect(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		errors+=1
		var msg:String="FAIL "+label
		print(msg)
		lines.append(msg)
	return ok

func _section(title:String)->void:
	var msg:String="== "+title+" =="
	print(msg)
	lines.append(msg)

func _note(text:String)->void:
	print(text)
	lines.append(text)

func _parse_mode()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode=arg.get_slice("=",1)
	if mode not in ["normal","low","variable"]:
		mode="invalid"

func _run()->void:
	_parse_mode()
	_expect(DisplayServer.get_name()=="headless","必须无头运行，实际 %s"%DisplayServer.get_name())
	_expect(AudioServer.get_driver_name()=="Dummy","必须 Dummy 音频，实际 %s"%AudioServer.get_driver_name())
	var appdata:=OS.get_environment("APPDATA").replace("\\","/")
	_expect(appdata.contains("stairWalk"),"APPDATA 指向本任务隔离目录（实际 %s）"%appdata)
	_expect(mode in ["normal","low","variable"],"模式合法（%s）"%mode)
	var made:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_expect(made==OK,"报告目录就绪 %s"%OUT_DIR)
	if errors:
		_finish()
		return
	_section("加载真实 life.tscn（模式 %s）"%mode)
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	for n in 6:await process_frame
	game.set_process(false)
	sim=game.sim
	_expect(game!=null and sim!=null,"life 场景与 sim 就绪")
	if errors:
		_finish()
		return
	_expect(sim.pace==1.,"初始 pace=1")
	_expect(game.held.is_empty(),"初始无按键输入")
	_note("ORIGINAL_213 保持原文件不改；确定性复跑参数 --fixed-fps 60 --delta-smoothing disable（delta=0.016667<0.06，每帧单子步）")
	_note("CONTROL 仅单只过门反例用于复现旧帧末采样；下方 full walk 五只连续实走，无停帧/停步处理。")
	_controlled_failure(1,0.08)
	_controlled_failure(2,0.08)
	_fixed_delta_matrix()
	_full_walks()
	_finish()

func _delta(index:int)->float:
	match mode:
		"normal":
			return 1./60.
		"low":
			return .08
		_:
			return [1./60.,1./30.,.075,.02,1./15.,.08,.012,.05][index%8]

func _prime_follower(from_zone:int,stair_value:float)->void:
	sim.story=0.
	sim.meeting=false
	sim.manual=false
	sim.history.clear()
	sim.select(3)
	var to_zone:=2 if from_zone==1 else 1
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.auto=false
		a.zone=to_zone
		a.p=Plan.door(2,to_zone)
		a.stair=-1.
		a.path=PackedVector2Array()
	var follower:Dictionary=sim.people[4]
	follower.zone=from_zone
	follower.p=Plan.door(2,from_zone)
	follower.stair=stair_value
	follower.moving=false
	follower.waiting=false
	follower.busy=""
	follower.remaining=0.
	var goal:=Vector2(6.,5.) if to_zone==2 else Vector2(9.46,5.32)
	sim.queue(4,to_zone,goal,"跨层子步核验")

func _controlled_failure(from_zone:int,delta:float)->void:
	_section("受控单帧：从区%d过门，delta=%.6f 秒"%[from_zone,delta])
	var to_zone:=2 if from_zone==1 else 1
	var door:Vector2=Plan.door(2,to_zone)
	_prime_follower(from_zone,2.988)
	var before_stair:=float(sim.people[4].stair)
	game._play_frame(delta)
	var actual_p:Vector2=sim.people[4].p
	var actual_zone:=int(sim.people[4].zone)
	var actual_dist:=actual_p.distance_to(door)
	var expected_step:=3.35*.02
	_note("CONTROL zone=%d→%d pre_stair=%.3f delta=%.6f actual=%s door=%s frame_end_dist=%.9f expected_second_tick=%.9f"%[
		from_zone,actual_zone,before_stair,delta,str(actual_p),str(door),actual_dist,expected_step])
	_expect(actual_zone==to_zone,"受控帧完成换层 %d→%d"%[from_zone,actual_zone])
	_expect(absf(actual_dist-expected_step)<.0002,"受控帧末偏移等于余下 0.02 秒步长 %.6f（实际 %.9f）"%[expected_step,actual_dist])
	if from_zone==1:
		_expect(actual_p.distance_to(Vector2(18.73301,8.84865))<.0002,
			"精确复现旧失败落点 (18.73301,8.84865)，实际 %s"%str(actual_p))
	# 同一初始状态按 life.gd 原有 .06 + .02 拆分逐步推进。
	_prime_follower(from_zone,2.988)
	game.tick(.06)
	sim.update(.06,Vector2.ZERO,game.state.walk)
	var mid:Dictionary=sim.people[4]
	var mid_p:Vector2=mid.p
	var mid_dist:=mid_p.distance_to(door)
	_note("SUBSTEP zone=%d→%d step=1 dt=0.060000 stair=%.3f p=%s landing_dist=%.9f"%[
		from_zone,int(mid.zone),float(mid.stair),str(mid.p),mid_dist])
	_expect(int(mid.zone)==to_zone and float(mid.stair)<0.,"首子步完成换层")
	_expect(mid_dist<=LANDING_TOL,"首子步实际过门落点贴合 ±0.02 标准（实际 %.9f 米）"%mid_dist)
	game.tick(.02)
	sim.update(.02,Vector2.ZERO,game.state.walk)
	var end_p:Vector2=sim.people[4].p
	var replay_dist:=end_p.distance_to(door)
	_note("SUBSTEP zone=%d step=2 dt=0.020000 p=%s frame_end_dist=%.9f%s"%[
		from_zone,str(end_p),replay_dist,("（旧帧末采样会误判 >0.02）" if replay_dist>OLD_DOOR_TOL else "")])
	_expect(end_p.distance_to(actual_p)<.000001,"逐子步终态与真实 _play_frame 帧末一致")
	_expect(replay_dist<=.02 or actual_dist>.02,"两子步终态与旧帧末分类一致")
	subticks+=4

func _fixed_delta_matrix()->void:
	_section("固定帧长边界矩阵（同一受控过门状态）")
	for delta in [1./60.,1./30.,1./15.,.08]:
		var spans:=_spans(delta)
		_prime_follower(1,2.988)
		game._play_frame(delta)
		var actual_p:Vector2=sim.people[4].p
		var end_dist:=actual_p.distance_to(Plan.door(2,2))
		_prime_follower(1,2.988)
		var landing_dist:=INF
		for k in spans.size():
			game.tick(spans[k])
			sim.update(spans[k],Vector2.ZERO,game.state.walk)
			var a:Dictionary=sim.people[4]
			if landing_dist==INF and a.stair<0. and a.zone==2:
				var landed_p:Vector2=a.p
				landing_dist=landed_p.distance_to(Plan.door(2,2))
			subticks+=1
		rendered_frames+=1
		_note("FIXED fps~%.3f delta=%.6f subticks=%d landing_dist=%.9f frame_end_dist=%.9f old_sample=%s"%[
			1./delta,delta,spans.size(),landing_dist,end_dist,("PASS" if end_dist<=OLD_DOOR_TOL else "WOULD_FAIL")])
		_expect(spans.size()==(2 if delta>.06 else 1),"帧长 %.6f 拆分数为 %d" % [delta,spans.size()])
		_expect(landing_dist<=LANDING_TOL,"帧长 %.6f 首触地子步落点 %.9f" % [delta,landing_dist])
		_expect(absf(end_dist-(3.35*(spans.back() if spans.size()>1 else 0.)))<.0005 if spans.size()>1 else end_dist<LANDING_TOL,
			"帧长 %.6f 帧末偏移与余下子步移动相符（%.9f）" % [delta,end_dist])
		var replay_p:Vector2=sim.people[4].p
		_expect(replay_p.distance_to(actual_p)<.000001,"帧长 %.6f 子步复算与真实帧一致"%delta)

func _spans(delta:float)->Array[float]:
	var result:Array[float]=[]
	var pace_value:float=sim.pace
	var left:float=minf(delta,.08)*pace_value
	while left>.00001:
		var span:float=minf(.06,left/pace_value)
		result.append(span)
		left-=span*pace_value
	return result

func _sync_shadow(shadow)->void:
	shadow.people=sim.people.duplicate(true)
	shadow.teams=sim.teams.duplicate(true)
	shadow.selected=sim.selected
	shadow.manual=sim.manual
	shadow.history=sim.history.duplicate(true)
	shadow.story=sim.story
	shadow.meeting=sim.meeting
	shadow.pace=sim.pace
	shadow.time=sim.time
	shadow.minutes=sim.minutes
	shadow.nav=sim.nav

func _people_drift(a,b)->float:
	var worst:=0.
	for i in 5:
		var pa:Dictionary=a.people[i]
		var pb:Dictionary=b.people[i]
		if int(pa.zone)!=int(pb.zone) or absf(float(pa.stair)-float(pb.stair))>.00001:
			return INF
		if pa.tasks.size()!=pb.tasks.size() or pa.path.size()!=pb.path.size():
			return INF
		var pos_a:Vector2=pa.p
		var pos_b:Vector2=pb.p
		worst=maxf(worst,pos_a.distance_to(pos_b))
	return worst

func _reset_walk_start(direction:String)->void:
	sim.story=0.
	sim.meeting=false
	sim.manual=false
	sim.history.clear()
	for i in 5:sim.clear(i)
	if direction=="down":
		sim.select(0)
		var quilt:Array=Routes.POS["quilt"]
		for i in 5:
			var a:Dictionary=sim.people[i]
			a.auto=false
			a.zone=2
			a.p=Vector2(quilt[2][i][0],quilt[2][i][1])
			a.face=PI
		var hearth:Array=Routes.POS["hearth"]
		sim.order(1,Vector2(hearth[2][0][0],hearth[2][0][1]),"围炉看火",false,"围炉","",0.)
	else:
		sim.select(3)
		sim.visit("卧室")
	for a in sim.people:a.auto=false

func _all_settled()->bool:
	for a in sim.people:
		if not a.tasks.is_empty() or a.busy!="" or a.stair>=0. or a.remaining>0. or a.waiting:return false
	return true

func _signature()->String:
	var parts:=PackedStringArray()
	for a in sim.people:
		parts.append("%d|%.3f|%.3f|%.2f|%d" % [a.zone,a.p.x,a.p.y,a.stair,a.tasks.size()])
	return " ".join(parts)

func _drive_walk(tag:String,from_zone:int,to_zone:int)->void:
	var shadow=Sim.new(game.district.get_meta("paths"))
	_sync_shadow(shadow)
	var seen:=[false,false,false,false,false]
	var landed:=[false,false,false,false,false]
	var frames:=0
	var settled:=0
	var stalled:=0
	var last_sig:=""
	var max_substep_move:=0.
	var worst_landing:=0.
	var old_sample_bad:=0
	var crossings:=0
	var sub_count:=0
	while frames<CAP:
		var delta:=_delta(frames)
		var spans:=_spans(delta)
		var before_at:=[]
		var before_stair:=[]
		for i in 5:
			before_at.append(shadow.at(i))
			before_stair.append(float(shadow.people[i].stair))
		var frame_crossings:Array=[]
		for k in spans.size():
			shadow.update(spans[k],Vector2.ZERO,game.state.walk)
			sub_count+=1
			subticks+=1
			for i in 5:
				var a:Dictionary=shadow.people[i]
				if a.stair>=0.:seen[i]=true
				var now_at:Vector3=shadow.at(i)
				max_substep_move=maxf(max_substep_move,(before_at[i] as Vector3).distance_to(now_at))
				if before_stair[i]>=0. and a.stair<0.:
					var d:Vector2=Plan.door(2,int(a.zone))
					var ap:Vector2=a.p
					var err:=ap.distance_to(d)
					worst_landing=maxf(worst_landing,err)
					frame_crossings.append({"i":i,"step":k+1,"total":spans.size(),"zone":int(a.zone),
						"p":ap,"door":d,"err":err,"after":0.})
					crossings+=1
				before_at[i]=now_at
				before_stair[i]=float(a.stair)
		game._play_frame(delta)
		frames+=1
		rendered_frames+=1
		var drift:=_people_drift(shadow,sim)
		if not _expect(drift<.00001,"%s 帧%d 真实 _play_frame 与逐子步复算一致（漂移 %s）"%[tag,frames,str(drift)]):
			break
		for c in frame_crossings:
			var a:Dictionary=sim.people[c.i]
			var end_p:Vector2=a.p
			var c_door:Vector2=c.door
			var end_err:=end_p.distance_to(c_door)
			c.after=end_err
			landed[c.i]=true
			if end_err>OLD_DOOR_TOL:old_sample_bad+=1
			var notes:Array=spans.slice(c.step)
			var remain:=0.
			for span in notes:remain+=span
			_expect(c.err<=LANDING_TOL,"%s 帧%d 第%d只子步%d/%d 过门瞬态落点 %.9f 米 ≤ 0.02"%[
				tag,frames,c.i,c.step,c.total,c.err])
			if end_err>OLD_DOOR_TOL:
				_expect(c.step<c.total and remain>0.,"%s 帧%d 第%d只帧末超0.02仅因帧内后续子步"%[tag,frames,c.i])
				_expect(end_err<=3.35*remain+.0002,"%s 帧%d 第%d只帧末位移不超过余下子步步程（%.6f≤%.6f）"%[
					tag,frames,c.i,end_err,3.35*remain])
		var sig:=_signature()
		if sig==last_sig:stalled+=1
		else:stalled=0
		last_sig=sig
		if stalled>STALL:
			_expect(false,"%s 停滞超过 %d 帧（消息 %s）"%[tag,STALL,sim.message])
			break
		if _all_settled():settled+=1
		else:settled=0
		if settled>=12:break
	_expect(frames<CAP,"%s 在帧数上限内完成（%d 帧）"%[tag,frames])
	for i in 5:
		_expect(seen[i],"%s 第%d只有楼梯过程"%[tag,i])
		_expect(landed[i],"%s 第%d只至少完成一次过门"%[tag,i])
		_expect(int(sim.people[i].zone)==to_zone,"%s 第%d只抵达区%d"%[tag,i,to_zone])
		_expect(sim.people[i].stair<0.,"%s 第%d只已离开楼梯状态"%[tag,i])
	_note("WALK mode=%s %s %d→%d frames=%d subticks=%d crossings=%d worst_landing=%.9f max_substep_move=%.4f old_frame_end_over_0.02=%d"%[
		mode,tag,from_zone,to_zone,frames,sub_count,crossings,worst_landing,max_substep_move,old_sample_bad])
	_note("NOTE %s 帧末超0.02的 %d 次均发生在帧内先过门、后续子步继续移动；过门子步落点最大 %.9f 米。"%[
		tag,old_sample_bad,worst_landing])

func _full_walks()->void:
	_section("真实生活路径：五人上下楼（%s）"%mode)
	sim.month=12
	sim.date=25
	sim.minutes=8.*60.+6.
	_reset_walk_start("down")
	var team_order:Array=sim.team(sim.selected).duplicate()
	var queue_order:Array=team_order.duplicate()
	queue_order.erase(sim.selected)
	queue_order.push_front(sim.selected)
	_note("TEAM selected=%d team=%s queue_order=%s" % [
		sim.selected,str(team_order),str(queue_order)])
	_expect(sim.people.all(func(a):return a.tasks.size()==1),"下楼五只均领到同行任务")
	_drive_walk("下楼",2,1)
	_reset_walk_start("up")
	team_order=sim.team(sim.selected).duplicate()
	queue_order=team_order.duplicate()
	queue_order.erase(sim.selected)
	queue_order.push_front(sim.selected)
	_note("TEAM selected=%d team=%s queue_order=%s" % [
		sim.selected,str(team_order),str(queue_order)])
	_expect(team_order==[0,1,2,3,4],"跟队内部顺序未被重排（%s）"%str(team_order))
	_expect(queue_order==[3,0,1,2,4],"任务派发把主控置前，第4只仍为末位同行者（%s）"%str(queue_order))
	_expect(sim.people[4].tasks.size()==1 and sim.people[4].tasks[0].label.begins_with("同行"),
		"第4只领取末位同行任务")
	_expect(sim.people.all(func(a):return a.tasks.size()==1),"上楼五只均领到同行任务")
	_drive_walk("上楼",1,2)

func _finish()->void:
	lines.append("SUMMARY mode=%s checks=%d errors=%d rendered_frames=%d subticks=%d" % [
		mode,checks,errors,rendered_frames,subticks])
	var report:=OUT_DIR+"/report_%s.txt"%mode
	var f:=FileAccess.open(ProjectSettings.globalize_path(report),FileAccess.WRITE)
	if f:
		for line in lines:f.store_line(line+"\n")
		f.close()
		print("REPORT ",ProjectSettings.globalize_path(report))
	print("SUMMARY mode=%s checks=%d errors=%d rendered_frames=%d subticks=%d" % [
		mode,checks,errors,rendered_frames,subticks])
	if game:
		root.remove_child(game)
		game.free()
	quit(1 if errors>0 else 0)
