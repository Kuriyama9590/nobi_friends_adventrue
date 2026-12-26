extends SceneTree
## 独立测试新一轮电玩城的楼层与机台通行：大厅 13 台娃娃机的机前落点、进入与退出，
## 两层电梯新位置 (-38,-53.6) 的对走、楼梯上下实走和电梯往返五人落点。
## 布局依据 tools/snow_arcade.js 与 arcade.gd 的 cabinet/facing；不修改任何实现。
##
## 运行（隔离存档，不碰玩家进度）：
##   PowerShell 里把 APPDATA 指向 game/builds/verify/arc-floor-qa 后再启动 Godot：
##     $env:APPDATA=(Resolve-Path .).Path + "\game\builds\verify\arc-floor-qa"
##     godot --headless --audio-driver Dummy --path game --script res://tests/snow_arcade_floor.gd -- --free-life --isolated
## user:// 读写只落在该目录内的 Godot\app_userdata\ 下。

var app
var sim
var arcade
var checks:=0
var failures:=0
const HALL=Vector2(-49,-63)          # 大厅中心空地
const HALL_DOOR=Vector2(-49,-52.6)   # 大厅北门内侧
const STAIR_FOOT=Vector2(-37.5,-58.9)# 一层楼梯口（上楼）
const STAIR_TOP=Vector2(-35.4,-58.9) # 二层楼梯口（下楼）
const LIFT=Vector2(-38,-53.6)        # 电梯新位置（定案）

func _initialize()->void:run.call_deferred()

func expect(ok:bool,name:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",name)

func press(code:int)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	app._input(event)
	if not arcade.active and code==KEY_F:app._unhandled_input(event)
	event.pressed=false
	app._input(event)

## 只把领队放到 p（默认电玩城一层），其余四人放到街面远处，避免并入合影名单。
func seat(p:Vector2,zone:=4)->void:
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=zone if i==0 else 0
		a.p=p if i==0 else Vector2(10.+i,23.)
	app._update_view()

## 五人同一层按集合间距铺开，用于楼梯与电梯的队伍通行。
func seat_team(zone:int,goal:Vector2)->void:
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=zone
		a.p=sim.position_for(zone,goal,i)
	app._update_view()

## 让五人走完当前队列：全员到达 goal_zone 且无在途任务时提前结束。
func march(goal_zone:int)->bool:
	for k in 900:
		var ok:=true
		for a:Dictionary in sim.people:
			if a.zone!=goal_zone or not a.tasks.is_empty() or a.stair>=0.:ok=false;break
		if ok:return true
		if "去不了" in sim.message:return false
		sim.update(.08,Vector2.ZERO,true)
	return false

func stand_of(i:int)->Vector2:
	var cab:Vector3=arcade.cabinet(i)
	var face:Vector3=arcade.facing(i)
	return Vector2(cab.x,cab.z)+Vector2(face.x,face.z)*1.74

func check_layout()->void:
	expect(arcade.TOYS.size()==13,"大厅共 13 台娃娃机")
	var bad:=0
	for i in 13:
		var cab:Vector3=arcade.cabinet(i)
		var face:Vector3=arcade.facing(i)
		var want:Vector3
		if i<5:want=Vector3(-62.58,0,-66.09+i*1.922)
		elif i<10:want=Vector3(-57.74,0,-66.09+(i-5)*1.922)
		else:want=Vector3(-44.29+(i-10)*1.795,0,-52.9)
		if cab.distance_to(want)>.001:bad+=1
		var side:=Vector3.RIGHT if i<5 else (Vector3.LEFT if i<10 else Vector3.FORWARD)
		if face!=side:bad+=1
	expect(bad==0,"机台坐标与朝向符合布局源（左 0..4 / 右 5..9 / 窗边 10..12）")

func check_machines()->void:
	var ok_api:bool=arcade.has_method("machine_at") and arcade.has_method("cabinet") and arcade.has_method("facing")
	if not ok_api:
		expect(false,"arcade 缺少 machine_at/cabinet/facing 接口，机台用例未执行")
		return
	var door_routes:=0
	for i in 13:
		var stand:=stand_of(i)
		var tag:="机台%02d"%i
		expect(sim.nav.allows(4,stand),tag+" 机前 1.74 米落点在可走范围")
		if sim.nav.solve(4,HALL_DOOR,stand).size()>0:door_routes+=1
		if sim.nav.solve(4,stand,HALL_DOOR).size()>0:door_routes+=1
		seat(stand)
		expect(app.near_name=="抓娃娃",tag+" 机前 F 提示")
		press(KEY_F)
		expect(arcade.active and not app.ui.visible,tag+" F 进入抓娃娃")
		expect(arcade.station=="抓娃娃" and arcade.machine_id==i,tag+" machine_id=%d 映射正确"%i)
		press(KEY_ESCAPE)
		expect(not arcade.active and app.ui.visible,tag+" Esc 退出并还原界面")
	expect(door_routes==26,"每台机前与大厅门口双向可走")

func check_lift_place()->void:
	var lift1:Array=sim.Plan.PLACES["一楼电梯"]
	var lift2:Array=sim.Plan.PLACES["二楼电梯"]
	# 定案新位置：两层同轴，都在 (-38,-53.6)。并行开发未落地时这两条记为基线失败。
	expect(lift1==[4,-38,-53.6],"一楼电梯新位置 (-38,-53.6)")
	expect(lift2==[5,-38,-53.6],"二楼电梯新位置 (-38,-53.6)")
	expect(sim.nav.allows(4,LIFT) and sim.nav.allows(5,LIFT),"电梯位两层都不夹墙")
	# 对走：楼梯口、大厅门口、大厅中心与电梯位之间逐对双向寻路。
	var pairs:=[[STAIR_FOOT,HALL],[HALL_DOOR,HALL],[STAIR_FOOT,LIFT],[LIFT,HALL]]
	var missed:=0
	for pair:Array in pairs:
		if sim.nav.solve(4,pair[0],pair[1]).is_empty():missed+=1
		if sim.nav.solve(4,pair[1],pair[0]).is_empty():missed+=1
	# 二层同样要能从电梯位走到二层楼梯口并返回。
	if sim.nav.solve(5,LIFT,STAIR_TOP).is_empty():missed+=1
	if sim.nav.solve(5,STAIR_TOP,LIFT).is_empty():missed+=1
	expect(missed==0,"楼梯口/大厅/电梯位双向寻路全部可达")

func check_stairs()->void:
	var arc:Array=sim.STAIRS_ARCADE
	var feet:Vector2=Vector2(arc[0].x,arc[0].z)
	var top:Vector2=Vector2(arc[3].x,arc[3].z)
	expect(feet.is_equal_approx(STAIR_FOOT) and top.is_equal_approx(STAIR_TOP),"楼梯端点与上下楼梯口一致")
	seat_team(4,STAIR_FOOT)
	sim.visit("上楼")
	expect(march(5),"五人走楼梯上到二层")
	var bad:=0
	for a:Dictionary in sim.people:
		if not sim.nav.allows(5,a.p):bad+=1
	expect(bad==0,"上楼后五人落点不夹墙")
	seat_team(5,STAIR_TOP)
	sim.visit("下楼")
	expect(march(4),"五人走楼梯下到一层")
	bad=0
	for a:Dictionary in sim.people:
		if not sim.nav.allows(4,a.p):bad+=1
	expect(bad==0,"下楼后五人落点不夹墙")

func check_elevator()->void:
	var goal1:=Vector2(sim.Plan.PLACES["一楼电梯"][1],sim.Plan.PLACES["一楼电梯"][2])
	seat_team(4,goal1)
	expect(app.near_name=="一楼电梯","一层电梯交互名")
	press(KEY_F)
	var moved:=0
	for a:Dictionary in sim.people:
		if a.zone==5 and sim.nav.allows(5,a.p):moved+=1
	expect(moved==5,"电梯上行即时落点：五人都在二层且不夹墙")
	expect(march(5),"电梯上行后五人集合完成")
	var bad:=0
	for a:Dictionary in sim.people:
		if not sim.nav.allows(5,a.p):bad+=1
	expect(bad==0,"上行集合后五人落点不夹墙")
	app._update_view()
	expect(app.near_name=="二楼电梯","二层电梯交互名")
	press(KEY_F)
	moved=0
	for a:Dictionary in sim.people:
		if a.zone==4 and sim.nav.allows(4,a.p):moved+=1
	expect(moved==5,"电梯下行即时落点：五人都在一层且不夹墙")
	expect(march(4),"电梯下行后五人集合完成")
	bad=0
	for a:Dictionary in sim.people:
		if not sim.nav.allows(4,a.p):bad+=1
	expect(bad==0,"下行集合后五人落点不夹墙")

## 沿正常时钟推进一段 sim.queue + _process，采样人物高度与楼板/踏板可见性。
## 检查：楼梯段 Stairs 始终可见；脚高低于楼板时 Music 隐藏且 Hall 可见；
## 上段还能看到踏板（Stairs）与下方 Hall；人物确实由一层走到二层再走回一层。
func walk_timed(up:bool)->void:
	var start_zone:=4 if up else 5
	var goal_zone:=5 if up else 4
	var foot:=STAIR_FOOT if up else STAIR_TOP
	var top:=STAIR_TOP if up else STAIR_FOOT
	seat_team(start_zone,foot)
	app.set_process(true)
	sim.queue(sim.selected,goal_zone,sim.position_for(goal_zone,top,0),"上楼" if up else "下楼")
	var district:Node3D=app.district
	var saw_stairs:=0
	var saw_solo:=0
	var saw_upper:=0
	var saw_mid:=0
	var y_min:=INF
	var y_max:=-INF
	var first_y:float=(sim.at(sim.selected) as Vector3).y
	var last_y:=first_y
	var started:=false
	# 正常时钟实走：高帧率无头运行下总帧数不等于实际时长，改按到达或 20 秒墙钟上限。
	var deadline:=Time.get_ticks_msec()+20000
	var k:=0
	while Time.get_ticks_msec()<deadline:
		await process_frame
		k+=1
		var a:Dictionary=sim.actor()
		var pos:Vector3=sim.at(sim.selected)
		last_y=pos.y
		if started and a.stair>=0. and pos.y>2.4 and pos.y<3.7:saw_mid+=1
		y_min=minf(y_min,pos.y)
		y_max=maxf(y_max,pos.y)
		if a.stair>=0.:started=true
		var music:bool=district.get_node("Music").visible
		var hall:bool=district.get_node("Hall").visible
		var stairs:bool=district.get_node("Stairs").visible
		if not stairs:
			expect(false,"%s 第 %d 帧 Stairs 隐藏" % ["上楼" if up else "下楼",k])
			break
		saw_stairs+=1
		if started and pos.y<3.5:
			saw_solo+=1
			if music or not hall:
				expect(false,"%s 第 %d 帧脚高 %.2f 但 Music=%s Hall=%s" % ["上楼" if up else "下楼",k,pos.y,str(music),str(hall)])
				break
		if started and pos.y>3.5:
			saw_upper+=1
			if not (music and hall and stairs):
				expect(false,"%s 第 %d 帧上段 Music=%s Hall=%s Stairs=%s，应同时可见" % ["上楼" if up else "下楼",k,str(music),str(hall),str(stairs)])
				break
		if started and a.stair<0. and a.zone==goal_zone:break
	app.set_process(false)
	var tag:="楼梯上楼短回归" if up else "楼梯下楼短回归"
	expect(started,tag+" 实际进入楼梯段")
	expect(saw_stairs>4,tag+" Stairs 全程可见（%d 帧）"%saw_stairs)
	expect(saw_solo>0,tag+" 脚高远低于楼板时 Music 隐藏且 Hall 可见（%d 帧）"%saw_solo)
	expect(saw_mid>0,tag+" 经过中段折返平台（%d 帧）"%saw_mid)
	expect(saw_upper>0,tag+" 上段可见 Music 以及下方 Hall 和踏板（%d 帧）"%saw_upper)
	expect(sim.actor().zone==goal_zone,tag+" 到达目标楼层 %d（实为 %d）"%[goal_zone,sim.actor().zone])
	expect(y_max-y_min>4.2,tag+" 人物高度跨越两层（%.2f -> %.2f，峰值 %.2f）"%[first_y,last_y,y_max])
	expect(up==(last_y>first_y),tag+" 行进方向高度正确（%.2f -> %.2f）"%[first_y,last_y])

## 独立场景数据：四组出发点 × 五位领队共用一份 district paths，不反复创建 3D 场景。
var crowd_sim

func init_crowd_sim()->void:
	if crowd_sim!=null:return
	const Sim=preload("res://snow_street/life_state.gd")
	crowd_sim=Sim.new(app.district.get_meta("paths"))

## 每个起点分别测上楼和下楼，四个出发点与五位领队合计 40 种组合。
## 领队站 point，其余四只按领队顺序用 position_for(zone,point,rank) 铺开；
## 用 visit 公共入口入队，以 1/60 固定步长推进直到五人到达或卡死。
## 任意一只处在楼梯段时，检查任意两人 3D 间距 >= .40*(Ri+Rj)，半径比例 1,1,1,.75,.58。
func check_crowd_case(s:Object,point_idx:int,zone:int,point:Vector2,leader:int)->void:
	var goal_zone:int=5 if zone==4 else 4
	var radii:Array[float]=[1.,1.,1.,.75,.58]
	var order:Array=[leader]
	for m in 5:
		if m!=leader:order.append(m)
	s.selected=leader
	s.teams=[[0,1,2,3,4]]
	s.pace=1.
	s.message=""
	for rank in 5:
		var who:int=order[rank]
		s.clear(who)
		var a:Dictionary=s.people[who]
		a.zone=zone
		var spot:Vector2=s.position_for(zone,point,rank)
		a.p=spot
	s.visit("上楼" if zone==4 else "下楼")
	var min_gap:=INF
	var fail_frame:=-1
	var fail_pair:=""
	var fail_ratio:=0.
	var stair_frames:=0
	var frames:=0
	var stuck:=false
	var finished:=false
	for k in 2400:
		frames=k+1
		s.update(1./60.,Vector2.ZERO,true)
		var on_stair:=false
		for i in 5:
			var ai:Dictionary=s.people[i]
			if ai.stair>=0.:on_stair=true;break
		if on_stair:
			stair_frames+=1
			for i in 5:
				var ai:Dictionary=s.people[i]
				for j in range(i+1,5):
					var aj:Dictionary=s.people[j]
					if ai.stair<0. and aj.stair<0.:continue
					var pi:Vector3=s.at(i)
					var pj:Vector3=s.at(j)
					var d:float=pi.distance_to(pj)
					if d<min_gap:min_gap=d
					var need:float=.40*(radii[i]+radii[j])
					if d<need and fail_frame<0.:
						fail_frame=frames
						fail_pair="%d-%d"%[i,j]
						fail_ratio=d/need
		var done:=true
		for a:Dictionary in s.people:
			if a.zone!=goal_zone or not a.tasks.is_empty() or a.stair>=0.:
				done=false
				break
		if done:
			finished=true
			break
		if "去不了" in s.message or "没有落脚" in s.message:
			stuck=true
			break
	if not finished and not stuck:stuck=true
	var arrived:=0
	for a:Dictionary in s.people:
		if a.zone==goal_zone and a.tasks.is_empty() and a.stair<0.:arrived+=1
	var gap_txt:="INF" if min_gap==INF else "%.3f"%min_gap
	var fail_txt:="none" if fail_frame<0 else "%d(%s r=%.2f)"%[fail_frame,fail_pair,fail_ratio]
	print("CROWD p%d z%d L%d min_gap=%s first_fail=%s stair_frames=%d frames=%d arrived=%d/5" % [point_idx,zone,leader,gap_txt,fail_txt,stair_frames,frames,arrived])
	expect(not stuck,"多人间距 p%d z%d L%d 无卡死"%[point_idx,zone,leader])
	expect(arrived==5,"多人间距 p%d z%d L%d 五人到达 %d 层（%d/5）"%[point_idx,zone,leader,goal_zone,arrived])
	expect(stair_frames>0 and fail_frame<0,"多人间距 p%d z%d L%d 楼梯段间距合格（最小 %.3f，首次失败帧 %d）"%[point_idx,zone,leader,min_gap if min_gap!=INF else -1.,fail_frame])

func check_crowd_spacing()->void:
	init_crowd_sim()
	var points:Array[Vector2]=[Vector2(-42.,-57.35),Vector2(-49.,-63.),Vector2(-41.2,-60.),Vector2(-37.45,-56.23)]
	for p_idx in points.size():
		for zone in [4,5]:
			for leader in 5:
				check_crowd_case(crowd_sim,p_idx,zone,points[p_idx],leader)

func run()->void:
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	arcade=app.arcade
	print("== 电玩城楼层与机台独立测试 ==")
	print("[1] 机台布局常量")
	check_layout()
	print("[2] 13 台机台进入与退出")
	check_machines()
	print("[3] 电梯新位置与对走")
	check_lift_place()
	print("[4] 楼梯上下实走")
	check_stairs()
	print("[5] 电梯往返五人落点")
	check_elevator()
	print("[6] 折返梯正常时钟上楼短回归")
	await walk_timed(true)
	print("[7] 折返梯正常时钟下楼短回归")
	await walk_timed(false)
	print("[8] 多人同行楼梯间距回归")
	check_crowd_spacing()
	print("ArcadeFloor ",checks," checks, ",failures," failures")
	app.queue_free()
	await process_frame
	await create_timer(.21).timeout
	quit(1 if failures else 0)
