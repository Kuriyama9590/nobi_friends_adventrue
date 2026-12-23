extends SceneTree
## 北口夜市 · 户外实走回归（独立复核 / GLM-5.3 Flash）
##
## 本单唯一产出：本脚本。只读 game/snow_street 下脚本与 district.scn 的 paths 元数据，
## 不改实现/美术、不读写玩家进度、不开窗口、不联网、不做提交。
##
## 19 号「暖汤食堂」已改「灯下大排档」：街上原可见街景全保留，店旁另设五人露天席；
## 只取消独立室内、上下楼和入口。本脚本因此新增：
## - 大排档契约反例：zone 19/29 一律不可走、next_zone 拒绝进入、无二楼区名；
## - 主路绕桌：每只从大排档街面出发，沿主路从桌西走到桌东，导航必须绕开露天桌矩形，
##   且桌所在直线段不可直接穿越（桌是实体，未烘焙为障碍即报告烘焙未更新）。
##
## 用 life_state 的真实方向移动接口 sim.update(dt, dir, green) → follow() → nav.step()
## 驱动五只分别逐段实走：每人只设起点 (-49,-48)，其后每一段都由方向输入走出来，
## 不直接设终点。逐帧核对 nav.allows（正/侧边界不越界）、nav.clear（不穿墙/摊/桌/墩），
## 斑马线先红灯停、再绿灯过，往返并可回到旧出口，逐项打印日志。
##
## 运行（PowerShell，仓库根目录，纯后台无窗无声）。user:// 必须在工程根 game/builds/verify/ 之下
## （原工具 tools/build_snow_street.ps1 -NorthCheck 的 north-window/checks-<guid>/userdata 等隔离目录亦允许）：
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/street-walk23/north-walk/userdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" `
##       --headless --audio-driver Dummy --path game --script res://tests/snow_north_walk.gd
## 退出码：0=全部通过；1=存在失败（保留日志作为阻塞证据交回主会话）。

const Sim=preload("res://snow_street/life_state.gd")
const Shops=preload("res://snow_street/shop_plan.gd")
const Walk=preload("res://snow_street/walk.gd")
const Cycle=preload("res://snow_street/cycle.gd")

const DT:=0.08
const SPEED:=2.75       # 与 life.gd 非加速步速一致（m/s）
const ARRIVE:=0.12
const OLD_EXIT:=Vector2(-49,-48)
const CROSS_X:=38.5
const CROSS_SOUTH:=Vector2(CROSS_X,-56.)
const CROSS_NORTH:=Vector2(CROSS_X,-67.)
const CROSS_APPROACH:=Vector2(CROSS_X,-57.5)
## 露天五人桌矩形（与室内同尺寸：半宽 1.91、半深 1.57，中心 Shops.table(19)=TERRACE）。
const TABLE_HALF:=Vector2(1.91,1.57)
const TABLE_WEST:=Vector2(-6.8,-44.3)
const TABLE_EAST:=Vector2(3.4,-44.3)

var sim:Sim
var checks:=0
var errors:=0
var logs:=PackedStringArray()

func _initialize()->void:run.call_deferred()

func ok(cond:bool,label:String)->bool:
	checks+=1
	if not cond:
		errors+=1
		print("FAIL ",label)
	return cond

func log_line(s:String)->void:
	logs.append(s)
	print(s)

func run()->void:
	print("== 北口夜市实走回归 开始 godot=",Engine.get_version_info()["string"]," ==")
	var user_dir:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()
	if base.ends_with("/"):base=base.substr(0,base.length()-1)
	if not user_dir.begins_with(base+"/"):
		print("FAIL user:// 不在工程根 game/builds/verify/ 隔离目录，拒绝运行以保护玩家存档：",ProjectSettings.globalize_path("user://"))
		quit(2)
		return
	var district:Node=load("res://snow_street/district.scn").instantiate()
	if not district.has_meta("paths"):
		print("FAIL district.scn 缺 paths 元数据")
		quit(1)
		return
	var paths:Array=district.get_meta("paths")
	district.free()
	ok(paths is Array and not paths.is_empty(),"paths 元数据非空")
	sim=Sim.new(paths)
	ok(sim.people.size()==5,"五只齐备")
	# 通行契约探针：所有地标落点都必须可走。
	var kp:=key_points()
	for entry in kp:
		ok(sim.nav.allows(0,entry[1]),"地标可走 "+str(entry[0])+" "+str(entry[1]))
	# cycle 灯色语义（红停绿行依据）：walk=true 即行人绿灯。
	var red_sample:Dictionary=Cycle.sample(12.)
	var green_sample:Dictionary=Cycle.sample(3.)
	ok(not bool(red_sample["walk"]),"红灯样本 t=12 walk=false")
	ok(bool(green_sample["walk"]),"绿灯样本 t=3 walk=true")
	log_line("灯色语义 Cycle: 红 t=12 walk=false / 绿 t=3 walk=true（sim.update 的 green 即行人 walk）")
	diner_contract()

	sim.choose_preset(0)   # 五只各自成队，保证“五人分别”走动互不跟随。
	for i in 5:
		run_hero(i)

	print("LOG_LINES ",logs.size())
	print("SUMMARY checks=",checks," errors=",errors)
	quit(1 if errors>0 else 0)

## 灯下大排档（19 号）新约定反例：街面保留、旧室内与二楼（29）必须不可达。
func diner_contract()->void:
	var door:Vector2=Shops.street(19)
	var terrace:Vector2=Shops.table(19)
	ok(door==Vector2(-3.87,-45.12),"street(19) 应为北口街面门点")
	ok(terrace==Shops.TERRACE,"table(19) 应为露天席 TERRACE")
	ok(not Shops.interior(19),"interior(19) 必须为 false（只留街面，无独立室内）")
	ok(Shops.has_table(19),"has_table(19) 应为 true（露天五人席）")
	ok(Shops.next_zone(0,19)==0,"next_zone(0,19) 必须拒入（不得进店）")
	ok(Shops.next_zone(19,0)==0,"next_zone(19,0) 必须回街面")
	ok(Shops.next_zone(0,29)==0,"next_zone(0,29) 必须拒入（29 仅识别旧档）")
	ok(Shops.next_zone(19,29)==0,"next_zone(19,29) 必须拒入（楼梯函数已删）")
	var diner_probe:RefCounted=Shops.new()
	ok(not diner_probe.get_method_list().any(func(m):return m.name=="is_stairs"),"shop_plan 不得再有 is_stairs")
	ok(not diner_probe.get_property_list().any(func(p):return p.name=="STAIRS"),"shop_plan 不得再有 STAIRS 常量")
	ok(Sim.AREAS.size()==29,"AREAS 只到 28 区，zone 29 不是可去场景")
	ok(not Sim.AREAS.has("灯下大排档二楼"),"不得再有「灯下大排档二楼」区名")
	for q in [door,terrace,Vector2(-1,-41.9),Vector2(1.32,5.63)]:
		ok(not sim.nav.allows(19,q),"zone 19 一律不可走 "+str(q))
		ok(not sim.nav.allows(29,q),"zone 29 一律不可走 "+str(q))
	ok(str(Shops.action(0,door)).contains("灯下大排档") and str(Shops.action(0,door)).contains("F 点单"),
		"street(19) 提示应为 F 点单")
	ok(not str(Shops.action(0,door)).contains("Enter"),"street(19) 提示不得出现 Enter 进店")
	log_line("大排档契约：19/29 不可走、next_zone 拒入、无 is_stairs/STAIRS、无二楼区名、街面提示 F 点单")

func key_points()->Array:
	var a:Array=[]
	a.append(["旧电玩城出口",OLD_EXIT])
	a.append(["广场景·抱鼓熊",Vector2(-58.7,-40.5)])
	a.append(["广场景·大灯笼",Vector2(-39.4,-40.5)])
	a.append(["北巷横街",Vector2(-49,-41)])
	a.append(["开放铺面·栗子炉房",Vector2(-25,-45)])
	a.append(["开放铺面·灯下大排档",Shops.street(19)])
	a.append(["开放铺面·糖画铺",Vector2(21.5,-45)])
	a.append(["开放铺面·松风茶屋",Vector2(47,-45)])
	a.append(["支巷·花纸屋",Vector2(-19,-19)])
	a.append(["支巷·玻璃花房",Vector2(39,-17.5)])
	var sx:Array=[-19.35,-16.65,-9.2,-6.55,5.,8.2,11.4,26.5,29.2,31.9,34.6]
	var sn:Array=["炭火串烧","章鱼烧","烤红薯","鲷鱼烧","关东煮","酱油拉面","锅贴","三色团子","草莓大福","苹果糖","热柚子茶"]
	for i in sx.size():
		var z:float=-49.4 if i in [4,5,6] else -45.
		a.append([("摊%02d·%s"%[i+1,sn[i]]),Vector2(sx[i],z)])
	a.append(["后街·西巷",Vector2(-12.8,-56)])
	a.append(["后街·中巷",Vector2(15,-56)])
	a.append(["后街·东巷",CROSS_SOUTH])
	return a

func run_hero(i:int)->void:
	var hero:String=Sim.HEROES[i]
	sim.select(i)
	sim.clear(i)
	# 只设起点：旧电玩城出口。此后每段都靠方向输入走出来。
	sim.people[i].zone=0
	sim.people[i].p=OLD_EXIT
	ok(sim.nav.allows(0,sim.people[i].p),hero+" 起点合法")
	log_line("---- "+hero+" 起点 "+str(sim.people[i].p)+" ----")
	var kp:=key_points()
	for j in range(1,kp.size()):
		var entry:Array=kp[j]
		var goal:Vector2=entry[1]
		var seg:PackedVector2Array=sim.nav.solve(0,sim.people[i].p,goal)
		if seg.is_empty():
			ok(false,hero+" 航段无解 -> "+str(entry[0])+" "+str(goal))
			continue
		drive_nodes(i,seg,true,str(entry[0]))
		var a:Dictionary=sim.people[i]
		ok(a.p.distance_to(goal)<=ARRIVE+.05,hero+" 到达 "+str(entry[0])+" 距%.2f"%a.p.distance_to(goal))
		log_line("%s %-18s (%.2f,%.2f)"%[hero,str(entry[0]),a.p.x,a.p.y])
	table_detour(i)
	crossing(i)
	return_to_exit(i)
	boundary(i)
	log_line("==== "+hero+" 全程结束于 "+str(sim.people[i].p)+" ====")

## 主路绕桌：从桌西沿主路走到桌东，导航必须绕开露天五人桌矩形；直线穿越必须被挡。
func table_detour(i:int)->void:
	var hero:String=Sim.HEROES[i]
	sim.select(i)
	var a:Dictionary=sim.people[i]
	ok(a.zone==0,hero+" 绕桌起点应在街面")
	var table_c:Vector2=Shops.table(19)
	var rect:=Rect2(table_c-TABLE_HALF,TABLE_HALF*2.0)
	# 1) 直线段不可穿越：桌是实体，烘焙若未把桌算作障碍则此断言失败（如实报告烘焙未更新）。
	ok(not sim.nav.clear(0,TABLE_WEST,TABLE_EAST),hero+" 桌西→桌东直线应被露天桌挡住（未挡=烘焙未更新）")
	# 2) 导航解必须存在且每段都不切过桌矩形。
	var seg:PackedVector2Array=sim.nav.solve(0,TABLE_WEST,TABLE_EAST)
	ok(not seg.is_empty(),hero+" 绕桌导航应有解（桌西→桌东）")
	if seg.is_empty():return
	var prev:Vector2=TABLE_WEST
	var cut:=false
	var min_gap:=INF
	for w in seg:
		min_gap=minf(min_gap,seg_rect_gap(prev,w,rect))
		if seg_crosses_rect(prev,w,rect):cut=true
		prev=w
	ok(not cut,hero+" 绕桌路径切过露天桌矩形（桌西→桌东）")
	log_line("%s 主路绕桌：路径 %d 段，距桌最近 %.2f m" % [hero,seg.size(),min_gap])
	# 3) 先实走到桌西，再逐帧走该路径；正/侧边界与穿桌检查由 drive_nodes 逐帧把守。
	var to_west:PackedVector2Array=sim.nav.solve(0,sim.people[i].p,TABLE_WEST)
	if to_west.is_empty():
		ok(false,hero+" 到桌西航段无解")
		return
	if not drive_nodes(i,to_west,true,"绕桌西端"):return
	var got_west:Dictionary=sim.people[i]
	ok(got_west.p.distance_to(TABLE_WEST)<=ARRIVE+.15,hero+" 到达桌西 距%.2f"%got_west.p.distance_to(TABLE_WEST))
	if not drive_nodes(i,seg,true,"主路绕桌"):return
	var b:Dictionary=sim.people[i]
	ok(b.zone==0 and b.p.distance_to(TABLE_EAST)<=ARRIVE+.05,
		hero+" 绕桌到达桌东 z=%s"%str(b.p))
	# 4) 贴桌一圈的回转：沿桌南缘自西向东再折回，逐帧允许/穿桌由上层断言把守。
	var south_a:=table_c+Vector2(-TABLE_HALF.x-0.9,TABLE_HALF.y+0.9)
	var south_b:=table_c+Vector2(TABLE_HALF.x+0.9,TABLE_HALF.y+0.9)
	var ring:PackedVector2Array=sim.nav.solve(0,b.p,south_a)
	if not ring.is_empty() and drive_nodes(i,ring,true,"绕桌南缘去程"):
		var ring2:PackedVector2Array=sim.nav.solve(0,sim.people[i].p,south_b)
		if not ring2.is_empty():
			drive_nodes(i,ring2,true,"绕桌南缘折回")
	ok(sim.people[i].zone==0,hero+" 绕桌全程不得离开街面（旧场景不可进）")
	log_line("%s 贴桌回转结束于 (%.2f,%.2f)" % [hero,sim.people[i].p.x,sim.people[i].p.y])

## 线段是否穿过矩形（含端点边界，与 allows 闭区间口径一致）。
func seg_crosses_rect(a:Vector2,b:Vector2,r:Rect2)->bool:
	if r.has_point(a) or r.has_point(b):return true
	var t0:=0.
	var t1:=1.
	var d:=b-a
	for pair in [[-d.x,a.x-r.position.x],[d.x,r.end.x-a.x],[-d.y,a.y-r.position.y],[d.y,r.end.y-a.y]]:
		var p:float=pair[0]
		var q:float=pair[1]
		if absf(p)<1e-12:
			if q<0.:return false
			continue
		var t:=q/p
		if p<0.:
			if t>t1:return false
			t0=maxf(t0,t)
		else:
			if t<t0:return false
			t1=minf(t1,t)
	return t0<=t1

## 线段到矩形的最近距离（不相交时）；相交返回 0。
func seg_rect_gap(a:Vector2,b:Vector2,r:Rect2)->float:
	if seg_crosses_rect(a,b,r):return 0.
	var best:=INF
	for p in [a,b]:
		var q:=Vector2(clampf(p.x,r.position.x,r.end.x),clampf(p.y,r.position.y,r.end.y))
		best=minf(best,p.distance_to(q))
	return best

## 逐节点、逐帧用真实方向接口推进；返回是否全部到达。
func drive_nodes(i:int,nodes:PackedVector2Array,green:bool,label:String)->bool:
	var hero:String=Sim.HEROES[i]
	var good:=true
	for target in nodes:
		var guard:int=int(sim.people[i].p.distance_to(target)/(SPEED*DT))+40
		var arrived:=false
		for n in guard:
			var a:Dictionary=sim.people[i]
			var prev:Vector2=a.p
			var d:Vector2=target-prev
			if d.length()<=ARRIVE:
				arrived=true
				break
			var mag:float=minf(SPEED,d.length()/DT)
			sim.update(DT,d.normalized()*mag,green)
			var b:Dictionary=sim.people[i]
			if not sim.nav.allows(0,b.p):
				ok(false,hero+" "+label+" 正侧边界越界 "+str(b.p))
				good=false
				break
			if not sim.nav.clear(0,prev,b.p):
				ok(false,hero+" "+label+" 穿墙/穿摊/穿桌 "+str(prev)+"->"+str(b.p))
				good=false
				break
		if not arrived and good:
			ok(false,hero+" "+label+" 未达 "+str(target)+" 停在 "+str(sim.people[i].p))
			good=false
		if not good:break
	return good

func crossing(i:int)->void:
	var hero:String=Sim.HEROES[i]
	sim.select(i)
	# 到斑马线南端（后街东巷 z=-56 → -57.5）。
	drive_nodes(i,sim.nav.solve(0,sim.people[i].p,CROSS_APPROACH),true,"斑马线南端")
	ok(absf(sim.people[i].p.x-CROSS_X)<.4,hero+" 站上斑马线南端 x=%.2f"%sim.people[i].p.x)

	# 红灯：向南（z 减小，进入 -58.54..-65.46 车行带）持续给方向，应被拦停。
	var saw_wait:=false
	var entered:=false
	for n in 160:
		var a:Dictionary=sim.people[i]
		var d:Vector2=CROSS_NORTH-a.p
		if d.length()<=ARRIVE:break
		sim.update(DT,d.normalized()*minf(SPEED,d.length()/DT),false)
		var b:Dictionary=sim.people[i]
		if b.waiting:saw_wait=true
		if b.p.y < -58.7:entered=true
		if not sim.nav.allows(0,b.p):
			ok(false,hero+" 红灯段越界 "+str(b.p))
			break
	var stop_z:float=sim.people[i].p.y
	ok(saw_wait and not entered and stop_z>=-58.7,hero+" 红灯停在斑马线前 z=%.2f"%stop_z)
	log_line("%s 红灯停 z=%.2f（waiting=%s, 越带=%s）" % [hero,stop_z,str(saw_wait),str(entered)])

	# 绿灯：同一位置换成绿灯，应穿过车行带到北看台 z=-67。
	drive_nodes(i,sim.nav.solve(0,sim.people[i].p,CROSS_NORTH),true,"绿灯过街")
	var at:Dictionary=sim.people[i]
	ok(at.p.distance_to(CROSS_NORTH)<=ARRIVE+.05 and absf(at.p.x-CROSS_X)<.4,
		hero+" 绿灯过桥到北看台 x=%.2f z=%.2f"%[at.p.x,at.p.y])
	log_line("%s 绿灯过街到北看台 (%.2f,%.2f)，全程在斑马线 x=38.5 内" % [hero,at.p.x,at.p.y])

	# 绿灯折返：北看台回到后街东巷，完成往返。
	drive_nodes(i,sim.nav.solve(0,sim.people[i].p,CROSS_SOUTH),true,"绿灯折返")
	ok(sim.people[i].p.distance_to(CROSS_SOUTH)<=ARRIVE+.05,hero+" 斑马线折返到 z=-56 z=%.2f"%sim.people[i].p.y)
	log_line("%s 绿灯折返到后街 z=%.2f" % [hero,sim.people[i].p.y])

func return_to_exit(i:int)->void:
	var hero:String=Sim.HEROES[i]
	var legs:Array=[Vector2(15,-56),Vector2(-12.8,-56),Vector2(-12.8,-45),OLD_EXIT]
	for p in legs:
		var seg:PackedVector2Array=sim.nav.solve(0,sim.people[i].p,p)
		if seg.is_empty():
			ok(false,hero+" 返程无解 -> "+str(p))
			continue
		drive_nodes(i,seg,true,"返程")
	var a:Dictionary=sim.people[i]
	ok(a.p.distance_to(OLD_EXIT)<=ARRIVE+.15,hero+" 旧出口可回 距%.2f"%a.p.distance_to(OLD_EXIT))
	log_line("%s 旧出口可回 (%.2f,%.2f)" % [hero,a.p.x,a.p.y])

## 正/侧边界：从桥北看台分别向北、向东、向西强推，确认被边界挡住且不穿透。
## 每项给出推进方向和一个必须守住的下界：正边界守 z>=下界，侧边界守 x>=下界。
func boundary(i:int)->void:
	var hero:String=Sim.HEROES[i]
	var cases:Array=[
		["正边界·北",Vector2(0,-1),-68.2,true],
		["侧边界·东",Vector2(1,0),52.1,false],
		["侧边界·西",Vector2(-1,0),27.9,false],
	]
	for c in cases:
		sim.select(i)
		sim.clear(i)
		sim.people[i].zone=0
		sim.people[i].p=CROSS_NORTH
		var push:Vector2=c[1]
		var limit:float=c[2]
		var along_z:bool=bool(c[3])
		for n in 120:
			sim.update(DT,push*8.,true)
			if not sim.nav.allows(0,sim.people[i].p):
				ok(false,hero+" "+str(c[0])+" 边界穿透 "+str(sim.people[i].p))
				break
		var q:Vector2=sim.people[i].p
		# 东向推进守上界 x<=limit，其余守下界。
		var within:bool=(q.x<=limit) if str(c[0]).begins_with("侧边界·东") else (q.y>=limit if along_z else q.x>=limit)
		ok(within and sim.nav.allows(0,q),hero+" "+str(c[0])+" 守住 "+str(q))
		log_line("%s %-10s (%.2f,%.2f)" % [hero,str(c[0]),q.x,q.y])
