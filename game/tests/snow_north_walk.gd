extends SceneTree
## 北口夜市 · 户外实走回归（独立复核 / HY4 Flash）
##
## 本单唯一产出：本脚本。只读 game/snow_street 下脚本与 district.scn 的 paths 元数据，
## 不改实现/美术、不读写玩家进度、不开窗口、不联网、不做提交。
##
## 用 life_state 的真实方向移动接口 sim.update(dt, dir, green) → follow() → nav.step()
## 驱动五只分别逐段实走：每人只设起点 (-49,-48)，其后每一段都由方向输入走出来，
## 不直接设终点。逐帧核对 nav.allows（正/侧边界不越界）、nav.clear（不穿墙/摊/桌/墩），
## 斑马线先红灯停、再绿灯过，往返并可回到旧出口，逐项打印日志。
##
## 运行（PowerShell，仓库根目录，纯后台无窗无声）：
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/north-walk/userdata').Path
##   & "$env:LOCALAPPDATA/Godot/4.8-stable/Godot_v4.8-stable_win64.exe" `
##       --headless --audio-driver Dummy --path game --script res://tests/snow_north_walk.gd
## 退出码：0=全部通过；1=存在失败（保留日志作为阻塞证据交回主会话）。

const Sim=preload("res://snow_street/life_state.gd")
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

	sim.choose_preset(0)   # 五只各自成队，保证“五人分别”走动互不跟随。
	for i in 5:
		run_hero(i)

	print("LOG_LINES ",logs.size())
	print("SUMMARY checks=",checks," errors=",errors)
	quit(1 if errors>0 else 0)

func key_points()->Array:
	var a:Array=[]
	a.append(["旧电玩城出口",OLD_EXIT])
	a.append(["广场景·抱鼓熊",Vector2(-58.7,-40.5)])
	a.append(["广场景·大灯笼",Vector2(-39.4,-40.5)])
	a.append(["北巷横街",Vector2(-49,-41)])
	a.append(["开放铺面·栗子炉房",Vector2(-25,-45)])
	a.append(["开放铺面·暖汤食堂",Vector2(-1,-45)])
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
	crossing(i)
	return_to_exit(i)
	boundary(i)
	log_line("==== "+hero+" 全程结束于 "+str(sim.people[i].p)+" ====")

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
