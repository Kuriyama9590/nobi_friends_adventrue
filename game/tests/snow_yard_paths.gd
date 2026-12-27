extends SceneTree
## 前院雪人 / 后院长凳通行与旧档落点回退独立回归（无头静音、只读游戏代码）。
## 隔离运行（仓库根目录 PowerShell）：
##   $base="$PWD\game\builds\verify\agent-front-yard\pathsT"
##   New-Item -ItemType Directory -Force "$base\appdata","$base\logs" | Out-Null
##   $env:APPDATA="$base\appdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$base\logs\snow_yard_paths.log" --script res://tests/snow_yard_paths.gd
## 退出码：0=全部通过，1=存在失败。

const Sim=preload("res://snow_street/life_state.gd")
const Plan=preload("res://snow_street/home_plan.gd")
const Yard=preload("res://snow_street/front_yard.gd")
const OLD_BANK:=[7.66,-6.91,9.50,-5.14]
const SAVE="user://snow_yard_paths_base.cfg"
const FRONT:=Vector2(8.58,-4.54)
const SIDE_L:=Vector2(7.02,-4.54)
const SIDE_R:=Vector2(10.14,-4.54)
const BENCH_L:=Vector2(6.4,-6.79)
const BENCH_R:=Vector2(10.8,-6.79)
const BACK_DOOR:=Vector2(6.,-1.5)
const SPRING:=Vector2(13.75,-4.9)
const STAIR_FOOT:=Vector2(-37.5,-58.9)
const STAIR_TOP:=Vector2(-35.4,-58.9)
const LIFT:=Vector2(-38.,-53.6)
const ARCADE_2F:={
	"选曲台":Vector2(-60.,-58.05),"双鼓舞台":Vector2(-49.,-64.6),
	"练习鼓":Vector2(-59.55,-66.4),"观景窗":Vector2(-48.,-53.4),
	"下楼":STAIR_TOP,"二楼电梯":LIFT}

var app
var arcade
var sim:Sim
var checks:=0
var failures:=0
var report:PackedStringArray=[]
var phase:=""

func _initialize()->void:
	_run.call_deferred()

func fail(name:String)->void:
	failures+=1
	report.append("FAIL "+name)
	if failures<=120:printerr("FAIL ",name)

func expect(ok:bool,name:String)->void:
	checks+=1
	if not ok:fail(name)

func note(line:String)->void:
	report.append(line)
	print(line)

func check_rect(p:Vector2,r:Array)->bool:
	return p.x>=r[0] and p.x<=r[2] and p.y>=r[1] and p.y<=r[3]

func zone_blocks(zone:int)->Array:
	if zone>=Plan.Shops.FIRST:return Plan.Shops.obstacles(zone)
	return Plan.BLOCKS[zone]

func in_obstacle(zone:int,p:Vector2)->bool:
	for r in zone_blocks(zone):
		if check_rect(p,r):return true
	return false

func legal(zone:int,p:Vector2)->bool:
	return sim.nav.allows(zone,p) and not in_obstacle(zone,p)

func check_path(zone:int,a:Vector2,b:Vector2,tag:String)->bool:
	var path:PackedVector2Array=sim.nav.solve(zone,a,b)
	expect(not path.is_empty(),tag+" 寻路非空")
	if path.is_empty():return false
	expect(legal(zone,a) and legal(zone,b),tag+" 起终点可走")
	var prev:=a
	for p in path:
		expect(sim.nav.clear(zone,prev,p),tag+" 逐段无遮挡")
		expect(legal(zone,p),tag+" 路径点不穿障碍")
		prev=p
	return true

func all_done(goal_zone:int)->bool:
	for a:Dictionary in sim.people:
		if a.zone!=goal_zone or not a.tasks.is_empty() or a.stair>=0.:return false
	return true

func march(goal_zone:int,label:String,max_frames:=1600)->bool:
	var stuck:=0
	for n in max_frames:
		if all_done(goal_zone):return true
		if "去不了这里" in sim.message or "没有落脚处" in sim.message:
			note("BLOCK "+label+" n="+str(n)+" msg="+sim.message)
			return false
		sim.update(.08,Vector2.ZERO,true)
		var bad:=0
		for a:Dictionary in sim.people:
			if a.stair<0. and not legal(a.zone,a.p):bad+=1
		if bad>0:
			expect(false,label+" 第"+str(n)+"帧有"+str(bad)+"只落入障碍")
			return false
		if n>40:
			var moving:=false
			for a:Dictionary in sim.people:
				if a.tasks.size() or a.moving or a.stair>=0.:moving=true;break
			if not moving:stuck+=1
			else:stuck=0
			if stuck>40:
				note("STUCK "+label+" n="+str(n))
				return false
	var left:=0
	for a:Dictionary in sim.people:
		if a.zone!=goal_zone or not a.tasks.is_empty():left+=1
	note("TIMEOUT "+label+" 余"+str(left)+"只未到位")
	return false

func check_team_spread(tag:String)->void:
	var min_gap:=INF
	for i in 5:
		var a:Dictionary=sim.people[i]
		expect(legal(a.zone,a.p),tag+" 第"+str(i)+"只可走且不穿障碍")
		for j in range(i+1,5):
			var b:Dictionary=sim.people[j]
			min_gap=minf(min_gap,a.p.distance_to(b.p))
	expect(min_gap>.35,tag+" 五只落点分散 最小距%.2f"%min_gap)

func go_to(zone:int,goal:Vector2,tag:String)->void:
	sim.select(0)
	sim.order(zone,goal,tag)
	expect(march(zone,tag),"全队实走 "+tag)
	check_team_spread(tag)

func seat_team(zone:int,goal:Vector2)->void:
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.zone=zone
		a.p=sim.position_for(zone,goal,i)
	sim.selected=0
	app._update_view()

func press(code:int)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	app._input(event)
	if not arcade.active and code==KEY_F:app._unhandled_input(event)
	event.pressed=false
	app._input(event)

func env_checks()->void:
	phase="环境"
	expect(DisplayServer.get_name()=="headless","无头渲染后端 headless")
	expect(AudioServer.get_driver_name()=="Dummy","静音驱动 Dummy")
	var appdata:String=OS.get_environment("APPDATA")
	expect(appdata.find("pathsT")>=0,"APPDATA 指向 pathsT 隔离目录 实得="+appdata)
	var district:Node=load("res://snow_street/district.scn").instantiate()
	var paths:Array=district.get_meta("paths")
	district.free()
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	sim=app.sim
	arcade=app.arcade
	note("ENV godot="+Engine.get_version_info()["string"]+" appdata="+appdata+" paths="+str(paths.size()))

func plan_checks()->void:
	phase="导航常量"
	expect(Plan.BOUNDS[3]==[.65,-8.25,22.1,-.5],"后院边界常量")
	expect(Plan.BENCH==[5.18,-8.25,11.99,-6.90],"长凳阻挡矩形")
	expect(OLD_BANK not in Plan.BLOCKS[3],"原雪堆退出后院碰撞")
	expect(Plan.DOORS[3]==[BACK_DOOR,Vector2(6.,1.18)],"后门两端落点")
	expect(Plan.PLACES["后院"]==[3,6,-4.1] and Plan.PLACES["温泉"]==[3,13.75,-4.9],"后院/温泉地点契约")
	var bench:Array=Plan.BENCH
	var bank:Array=OLD_BANK
	for r in [bench,bank]:
		expect(legal(3,Vector2((r[0]+r[2])*.5,(r[1]+r[3])*.5))==(r==bank),"长凳阻挡，原雪堆中心可走 "+str(r))
		# 用矩形内侧 1cm 的四个点确认阻挡；精确坐标闭角受 Vector2 单精度与常量双精度比较影响，不作产品判定。
		var north:float=maxf(r[1],bench[3])+.01 if r==bank else r[1]+.01
		for corner in [[r[0]+.01,north],[r[2]-.01,north],[r[0]+.01,r[3]-.01],[r[2]-.01,r[3]-.01]]:
			expect(legal(3,Vector2(corner[0],corner[1]))==(r==bank),"长凳阻挡，原雪堆内角可走 "+str(r)+" "+str(corner))
	expect(legal(3,FRONT),"原雪堆前 (8.58,-4.54) 可走")
	expect(legal(3,SIDE_L) and legal(3,SIDE_R),"原雪堆左右两侧通道可走")
	expect(legal(3,BENCH_L) and legal(3,BENCH_R),"长凳前左右回退点可走")
	# 新障碍外侧紧邻处可走（长凳北侧贴后边界、雪堆北侧与长凳相接，均不测死缝）。
	for p in [Vector2(5.15,-7.5),Vector2(12.02,-7.5),Vector2(5.5,-6.88),Vector2(11.5,-6.88)]:
		expect(legal(3,p),"长凳外侧可走 "+str(p))
	for p in [Vector2(7.64,-6.0),Vector2(7.64,-5.5),Vector2(9.52,-6.0),Vector2(9.52,-5.5),Vector2(7.5,-5.12),Vector2(8.58,-5.12),Vector2(9.6,-5.12)]:
		expect(legal(3,p),"原雪堆外侧可走 "+str(p))
	# 旧可走区除长凳外未丢点。
	expect(all_old_walkable(),"旧可走区全量恢复")
	note("NAV 后院可走格="+str(count_free(3))+" 旧区恢复逐格通过")

func count_free(zone:int)->int:
	var b:Array=Plan.BOUNDS[zone]
	var n:=0
	for x in range(ceili(b[0]*4),floori(b[2]*4)+1):
		for y in range(ceili(b[1]*4),floori(b[3]*4)+1):
			if legal(zone,Vector2(x*.25,y*.25)):n+=1
	return n

func all_old_walkable()->bool:
	var b:Array=Plan.BOUNDS[3]
	var old_blocks:Array=Plan.BLOCKS[3].slice(0,4)
	old_blocks.append(Plan.BENCH)
	for x in range(ceili(b[0]*4),floori(b[2]*4)+1):
		for y in range(ceili(b[1]*4),floori(b[3]*4)+1):
			var p:=Vector2(x*.25,y*.25)
			var blocked:=false
			for r in old_blocks:
				if check_rect(p,r):blocked=true;break
			if not blocked and not sim.nav.allows(3,p):return false
	for key in ["后院","温泉"]:
		var loc:Array=Plan.PLACES[key]
		if not legal(loc[0],Vector2(loc[1],loc[2])):return false
	return true

func route_checks()->void:
	phase="寻路"
	var pairs:Array=[
		[BACK_DOOR,FRONT,"后门→原雪堆前"],[FRONT,BACK_DOOR,"原雪堆前→后门"],
		[FRONT,SIDE_L,"原雪堆前→左侧"],[FRONT,SIDE_R,"原雪堆前→右侧"],
		[FRONT,BENCH_L,"原雪堆前→长凳前左"],[FRONT,BENCH_R,"原雪堆前→长凳前右"],
		[SIDE_L,SPRING,"左侧→温泉"],[SIDE_R,SPRING,"右侧→温泉"],
		[SPRING,FRONT,"温泉→原雪堆前"],[SPRING,BACK_DOOR,"温泉→后门"]]
	for pair in pairs:
		check_path(3,pair[0],pair[1],str(pair[2]))
	for side in [BENCH_L,BENCH_R]:
		expect(sim.nav.clear(3,FRONT,side),"原雪堆到长凳前恢复直行")
		var path:PackedVector2Array=sim.nav.solve(3,FRONT,side)
		expect(path.size()==1 and path[0]==side,"直达长凳前 "+str(side))
	note("ROUTE 10 组寻路逐段 clear 且不穿障碍，后院长凳前恢复直行")

func front_checks()->void:
	phase="前院"
	var door:Vector2=Plan.DOORS[0][0]
	var gate:=Vector2(14.,21.85)
	var side:=Vector2(14.,18.15)
	expect(not legal(0,Yard.CENTER),"雪人占位不可走")
	for p in [Vector2(3.9,17.5),Vector2(4.35,18.),Vector2(8.,14.2),Vector2(8.,19.82),Vector2(8.,21.),Vector2(12.7,21.),Vector2(15.3,21.),Vector2(16.,18.)]+Yard.WEST_LAMPS:
		expect(not legal(0,p),"保留花坛、门灯、栅栏和墙体 "+str(p))
	for p in [door,gate,side,Vector2(13.4,18.15),Vector2(12.5,18.15)]:
		expect(legal(0,p),"主路与侧向开口 "+str(p))
	for i in 5:
		var p:Vector2=Yard.LANDING[i]
		expect(Yard.allows(p) and legal(0,p),"站位在前院新增区 "+str(i))
		check_path(0,door,p,"玄关→前院 "+str(i))
		check_path(0,p,door,"前院→玄关 "+str(i))
		check_path(0,gate,p,"院门→前院 "+str(i))
		check_path(0,p,gate,"前院→院门 "+str(i))
		for j in range(i):
			expect(p.distance_to(Yard.LANDING[j])>1.2,"合影站位间距 "+str([i,j]))
	var left:=Vector2(6.5,16.5)
	var right:=Vector2(9.5,16.5)
	expect(not sim.nav.clear(0,left,right),"直线穿雪人被阻挡")
	check_path(0,left,right,"绕过雪人向东")
	check_path(0,right,left,"绕过雪人向西")
	seat_team(1,Vector2(14.,12.9))
	for i in 5:
		sim.queue(i,0,Yard.LANDING[i],"去前院堆雪人")
	expect(march(0,"玄关→前院"),"五只走出玄关")
	check_team_spread("前院集合")
	for i in 5:
		expect(sim.people[i].p.distance_to(Yard.LANDING[i])<.01,"前院集合第%d只落点"%i)
	go_to(3,SPRING,"前院→温泉")
	go_to(0,gate,"温泉→院门")
	go_to(1,Vector2(14.,12.9),"院门→玄关")

func yard_walk()->void:
	phase="后院实走"
	seat_team(1,Vector2(6.,1.18))
	go_to(3,FRONT,"后门→原雪堆前")
	go_to(3,SIDE_L,"原雪堆左侧")
	go_to(3,BENCH_L,"长凳前左")
	go_to(3,SPRING,"温泉")
	go_to(3,SIDE_R,"原雪堆右侧")
	go_to(3,BENCH_R,"长凳前右")
	go_to(3,FRONT,"原雪堆前复走")
	sim.visit("客厅")
	expect(march(1,"温泉/后院→回家"),"后院回家进客厅完成")
	check_team_spread("回家进客厅")
	note("WALK 一楼后门→原雪堆前→两侧/长凳前→温泉→回家 五只逐帧 0 越界")

func before_bench_checks()->void:
	phase="旧点回退"
	# 只回退长凳内部的旧点，原雪堆里的合法人物和待办保持原坐标。
	var probes:Array=[
		[Plan.BENCH,Vector2(8.58,-7.59),Vector2(8.58,-6.79),"长凳中央"],
		[Plan.BENCH,Vector2(5.5,-7.5),Vector2(5.5,-6.79),"长凳左侧内部"],
		[Plan.BENCH,Vector2(11.5,-7.2),Vector2(11.5,-6.79),"长凳右侧内部"],
		[OLD_BANK,Vector2(8.58,-6.02),Vector2(8.58,-6.02),"雪堆中央"],
		[OLD_BANK,Vector2(7.8,-6.5),Vector2(7.8,-6.5),"原雪堆左侧内部"],
		[OLD_BANK,Vector2(9.3,-5.4),Vector2(9.3,-5.4),"原雪堆右侧内部"]]
	for item in probes:
		var r:Array=item[0]
		var p:Vector2=item[1]
		var want:Vector2=item[2]
		expect(check_rect(p,r),"待回退点确实在障碍内 "+str(item[3]))
		expect(legal(3,p)==(r==OLD_BANK),"旧雪堆位置可走，长凳内仍阻挡 "+str(item[3]))
		var q:Vector2=Plan.before_bench(p)
		expect(q.is_equal_approx(want),str(item[3])+" 回退期望 "+str(want)+" 实得 "+str(q))
		expect(legal(3,q),"回退点可走 "+str(item[3]))
		check_path(3,q,FRONT,str(item[3])+" 回退后到原雪堆前")
	# 回退对无关点保持原样。
	for p in [FRONT,SIDE_L,SPRING,Vector2(6.,-4.1),Vector2(100.,100.),Vector2(-99.,-4.54)]:
		var q:Vector2=Plan.before_bench(p)
		expect(q==p,"无关点不被回退 "+str(p))
	note("MIGRATE 3 组长凳内点回退到 b[3]+.11，3 组旧雪堆点原地可续走")

func fresh_people() -> Array:
	return sim.snapshot().get_value("life","people").duplicate(true)

func write_cfg(path:String,cfg:ConfigFile)->bool:
	var tmp:=path+".part"
	if cfg.save(tmp)!=OK:return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(path))==OK

func try_save_case(path:String,people:Array)->bool:
	var cfg:=sim.snapshot()
	cfg.set_value("life","version",2)
	cfg.set_value("life","shop_plan",2)
	cfg.set_value("life","people",people)
	if not write_cfg(path,cfg):return false
	return sim.read_at(path)

func check_old_save()->void:
	phase="旧档"
	expect(sim.save_at(SAVE),"基线存档写入成功")
	# 情形 1：人物在长凳/雪堆内，待办目标在雪堆内（旧档落点）。
	var people:=fresh_people()
	var tasks:Array=people[0]["tasks"]
	tasks.append({"z":3,"goal":Vector2(8.58,-6.02),"label":"去看雪堆","kind":"","item":"","duration":0.})
	people[0]["zone"]=3
	people[0]["p"]=Vector2(8.58,-7.59)
	people[1]["zone"]=3
	people[1]["p"]=Vector2(7.8,-6.5)
	people[2]["zone"]=3
	people[2]["p"]=Vector2(11.5,-7.2)
	var ok_bench:=try_save_case("user://snow_yard_paths_old.cfg",people)
	expect(ok_bench,"旧档长凳/雪堆内人物与待办读回被接受")
	if ok_bench:
		expect(sim.people[0].p.is_equal_approx(Vector2(8.58,-6.79)),"旧档长凳中央人物回退到长凳前")
		expect(sim.people[1].p.is_equal_approx(Vector2(7.8,-6.5)),"旧档雪堆内人物保留原位置")
		expect(sim.people[2].p.is_equal_approx(Vector2(11.5,-6.79)),"旧档长凳右侧人物回退到长凳前")
		expect(sim.people[0].tasks[0].goal.is_equal_approx(Vector2(8.58,-6.02)),"旧档待办保留原雪堆位置")
		expect(legal(3,sim.people[0].p) and legal(3,sim.people[1].p)
			and legal(3,sim.people[2].p) and legal(3,sim.people[0].tasks[0].goal),"旧档迁移后落点均合法")
	# 情形 2：无关非法点（越界 / 普通障碍内）仍必须拒绝。
	var bad_points:Array=[
		[Vector2(99.,-4.54),"越界"],
		[Vector2(17.5,-5.),"东侧温泉障碍"],
		[Vector2(1.5,-6.),"西北花坛"],
		[Vector2(8.58,-8.3),"后院边界外"]]
	for idx in bad_points.size():
		var c:Array=bad_points[idx]
		var pl:=fresh_people()
		pl[0]["zone"]=3
		pl[0]["p"]=c[0]
		expect(not try_save_case("user://snow_yard_paths_bad_p%d.cfg"%idx,pl),"无关非法人物点仍被拒 "+str(c[1]))
		expect(sim.read_at(SAVE),"拒绝坏档后恢复基线")
		var pl2:=fresh_people()
		var ts:Array=pl2[0]["tasks"]
		ts.append({"z":3,"goal":c[0],"label":"非法待办","kind":"","item":"","duration":0.})
		expect(not try_save_case("user://snow_yard_paths_bad_t%d.cfg"%idx,pl2),"无关非法待办仍被拒 "+str(c[1]))
		expect(sim.read_at(SAVE),"拒绝坏待办档后恢复基线")
	expect(sim.read_at(SAVE),"基线存档仍可读")
	var frozen:=fresh_people()
	frozen[0].zone=3
	frozen[0].p=Vector2(8.58,-7.59)
	frozen[0].busy="休息一下"
	frozen[0].remaining=2.5
	frozen[0].tasks.append({"z":3,"goal":frozen[0].p,"label":"休息一下","kind":"日常","item":"","duration":5.})
	expect(try_save_case("user://snow_yard_paths_frozen.cfg",frozen),"旧档长凳上正在休息的伙伴可读")
	var resting:Dictionary=sim.people[0]
	expect(resting.p.is_equal_approx(Vector2(8.58,-6.79)) and resting.tasks[0].goal==resting.p,"冻结中的人物和目标移到凳前")
	expect(resting.busy=="休息一下" and resting.remaining==2.5,"保留原任务和剩余时间")
	expect(sim.read_at(SAVE),"恢复基线后继续电玩城验证")
	note("SAVE 旧档凳/雪堆内人物与待办迁移通过；4 类无关非法人物点与待办均拒绝")

func arcade_checks()->void:
	phase="电玩城二楼"
	expect(arcade.TOYS.size()==13,"13 台机台仍在")
	seat_team(4,STAIR_FOOT)
	sim.select(0)
	sim.visit("上楼")
	expect(march(5,"电玩城楼梯上二楼",900),"楼梯上二楼完成")
	check_team_spread("楼梯上二楼")
	for key in ARCADE_2F:
		var goal:Vector2=ARCADE_2F[key]
		expect(legal(5,goal),key+" 落点可走")
		check_path(5,STAIR_TOP,goal,"二楼楼梯口→"+key)
		go_to(5,goal,"二楼·"+key)
	seat_team(4,LIFT)
	expect(app.near_name=="一楼电梯","一楼电梯提示")
	press(KEY_F)
	var moved:=0
	for a:Dictionary in sim.people:
		if a.zone==5 and legal(5,a.p):moved+=1
	expect(moved==5,"电梯上行五只落点合法")
	expect(march(5,"电梯上二楼",900),"电梯上二楼完成")
	check_team_spread("电梯上二楼")
	app._update_view()
	expect(app.near_name=="二楼电梯","二楼电梯提示")
	press(KEY_F)
	moved=0
	for a:Dictionary in sim.people:
		if a.zone==4 and legal(4,a.p):moved+=1
	expect(moved==5,"电梯下行五只落点合法")
	expect(march(4,"电梯下一楼",900),"电梯下一楼完成")
	check_team_spread("电梯下一楼")
	seat_team(5,STAIR_TOP)
	sim.select(0)
	sim.visit("下楼")
	expect(march(4,"电玩城楼梯下一楼",900),"楼梯下一楼完成")
	check_team_spread("楼梯下一楼")
	note("ARCADE 二楼选曲台/双鼓舞台/练习鼓/观景窗、楼梯与电梯往返全通过")

func finish()->void:
	report.append("SUMMARY checks="+str(checks)+" failures="+str(failures)+" phase="+phase)
	print("SUMMARY checks=",checks," failures=",failures," phase=",phase)
	var out:=ProjectSettings.globalize_path("res://builds/verify/agent-front-yard/pathsT/logs/snow_yard_paths_report.txt")
	var f:=FileAccess.open(out,FileAccess.WRITE)
	if f:
		f.store_string("原雪堆前坐标 (8.58,-4.54) 与后院/电玩城独立回归\n")
		for line in report:f.store_line(line)
		f.close()
	app.queue_free()
	await process_frame
	await create_timer(.21).timeout
	quit(1 if failures>0 else 0)

func _run()->void:
	env_checks()
	plan_checks()
	route_checks()
	front_checks()
	yard_walk()
	before_bench_checks()
	check_old_save()
	arcade_checks()
	finish()
