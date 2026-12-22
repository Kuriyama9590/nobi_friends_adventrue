extends SceneTree
## 独立测试新一轮电玩城的楼层与机台通行：大厅 13 台娃娃机的机前落点、进入与退出，
## 两层电梯新位置 (-38,-53.6) 的对走、楼梯上下实走和电梯往返五人落点。
## 布局依据 tools/snow_arcade.js 与 arcade.gd 的 cabinet/facing；不修改任何实现。
##
## 运行（隔离存档，不碰玩家进度）：
##   PowerShell 里把 APPDATA 指向 game/builds/verify/arc-floor-qa 后再启动 Godot：
##     $env:APPDATA=(Resolve-Path .).Path + "\game\builds\verify\arc-floor-qa"
##     godot --headless --audio-driver Dummy --path game --script res://tests/snow_arcade_floor.gd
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
	print("ArcadeFloor ",checks," checks, ",failures," failures")
	app.queue_free()
	await process_frame
	await create_timer(.21).timeout
	quit(1 if failures else 0)
